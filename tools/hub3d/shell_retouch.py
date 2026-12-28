"""Shell retouch from the room's OWN painted floor (no GPT): for floor round and under the props where GPT's paint-out
left ghosts (a lighter rectangle where it filled under a desk, its own tile size, soft outlines of the props in the
shadow ring). Configured per room in tools/hub3d/rooms/<room>.json "retouch" (opt-in; a room without it is untouched):

  {"name": "...", "rect": [x0, y0, x1, y1], "exclude": [[x0, y0, x1, y1], ...],
   "cols": [x, ...], "rows": [y, ...], "src": [[x0, y0, x1, y1], ...], "hp": 6}

  R, the pixels rewritten: inside `rect`, the room's floor (the shell's floor faces from the solved camera), inside
  the props' shadow region (their holes plus the shadow ring, computed as shadows.py does), less `exclude` (lanes,
  mats: what must stay painted).
  The floor there is rebuilt as a tile grid: the seams at `cols` x `rows` (measured on the painting, so they meet the
  painted seams round R); each grid cell takes one of the clean painted cells `src` (whole tiles of plain floor, seam
  to seam, picked in turn), resized nearest. Only its fine detail is kept (the cell texture less its Gaussian blur,
  sigma `hp`): the light comes from a membrane (Laplace) solve over R from the paint just outside it, so neither GPT's
  lighter fill nor the props' soft shadows stay. Where R borders a "shell_neumann" mat it takes no edge values from it.

Writes src/shell_gpt.png (R's pixels) and src/shell_spots_mask.png (R: shadows.py treats it as painted holes, so its
Poisson solve follows this paint's detail there); src/shell_retouch_report.json. Run after layout.py, before
build_all.py's shadows.py (build_all.py itself doesn't run it: the result lives in shell_gpt.png, like GPT's).
usage: HUB3D_ROOM=<room> python tools/hub3d/shell_retouch.py
"""
import json, os, sys
import numpy as np
import cv2
from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import hubcam as C
import quads as Q
import raster


def shadow_region(lay, qs):
    """The props' shadow region H, as shadows.py builds it (holes + the ring round the props' outlines)."""
    HG = np.asarray(Image.open(os.path.join(C.SRC, "shell_holes.png"))) > 0
    props = sorted({q["prop"] for q in qs if q["prop"]})
    pidx = {p: i for i, p in enumerate(props)}
    tp = Q.tris(qs, lambda q: q["kind"] == "prop")
    tri_p, _, _ = raster.rasterize(tp)
    O = np.where(tri_p >= 0, np.array([pidx.get(qs[f]["prop"], -1) for f in tp["face"]])[np.maximum(tri_p, 0)], -1)
    sil8 = (O >= 0).astype(np.uint8)
    rr, rd = C.CFG.get("shadow_ring", [12, 12])
    wall_props = {s["prop"] for s in lay["solids"] if s.get("wall")}
    wl = np.array([pidx[p] for p in props if p in wall_props], int)
    stand8 = (sil8.astype(bool) & ~np.isin(O, wl)).astype(np.uint8)
    g1 = cv2.dilate(stand8, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (2 * rr + 1, 2 * rr + 1)))
    g1 |= cv2.dilate(sil8 - stand8, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (25, 25)))
    dn = np.zeros_like(g1)
    dn[rd:] = g1[:-rd]
    H = (g1 | dn).astype(bool) | HG
    for x0, y0, x1, y1 in C.CFG.get("shell_neumann", []):
        H[y0:y1, x0:x1] &= HG[y0:y1, x0:x1]
    return H


def membrane(val, R, fixed):
    """Laplace solve of val over R (per channel): Dirichlet from val on `fixed` neighbours, Neumann elsewhere."""
    from scipy.sparse import coo_matrix
    from scipy.sparse.linalg import spsolve
    Hh, Ww = R.shape
    out = val.astype(float).copy()
    n, lab = cv2.connectedComponents(R.astype(np.uint8), connectivity=4)
    for c in range(1, n):
        ys, xs = np.nonzero(lab == c)
        idx = -np.ones((Hh, Ww), np.int64)
        idx[ys, xs] = np.arange(len(ys))
        rows, cols, vals = [], [], []
        diag = np.zeros(len(ys))
        b = np.zeros((len(ys), 3))
        for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0)):
            yq, xq = ys + dy, xs + dx
            ok = (yq >= 0) & (yq < Hh) & (xq >= 0) & (xq < Ww)
            p = np.nonzero(ok)[0]
            yq, xq = yq[ok], xq[ok]
            inside = idx[yq, xq] >= 0
            fx = ~inside & fixed[yq, xq]
            diag[p[inside | fx]] += 1
            rows += list(p[inside])
            cols += list(idx[yq, xq][inside])
            vals += [-1.0] * int(inside.sum())
            b[p[fx]] += val[yq[fx], xq[fx]].astype(float)
        diag = np.maximum(diag, 1e-6)
        A = coo_matrix((np.r_[diag, vals], (np.r_[np.arange(len(ys)), rows], np.r_[np.arange(len(ys)), cols])),
                       shape=(len(ys), len(ys))).tocsc()
        for ch in range(3):
            out[ys, xs, ch] = spsolve(A, b[:, ch])
    return out


def cell_index(edges, v):
    """(cell i, fraction across it) of coordinate v in the seam list `edges` (extended by its end spacings)."""
    e = np.asarray(edges, float)
    i = np.searchsorted(e, v, side="right") - 1
    lo_step, hi_step = e[1] - e[0], e[-1] - e[-2]
    below, above = v < e[0], v >= e[-1]
    a = np.where(below, e[0] - np.ceil((e[0] - v) / lo_step) * lo_step, np.where(above, e[-1] + np.floor((v - e[-1]) / hi_step) * hi_step, e[np.clip(i, 0, len(e) - 2)]))
    w = np.where(below, lo_step, np.where(above, hi_step, np.diff(e)[np.clip(i, 0, len(e) - 2)]))
    k = np.where(below, -np.ceil((e[0] - v) / lo_step), np.where(above, len(e) - 1 + np.floor((v - e[-1]) / hi_step), i))
    return k.astype(int), (v - a) / w


def main():
    ops = C.CFG.get("retouch", [])
    if C.CFG.get("dressed"):  # (a dressed room's paint-out is the undressed build's clean shell, retouch included)
        print("dressed room: the retouch is already in its clean shell")
        return
    if not ops:
        print("no retouch configured")
        return
    lay = Q.load_layout()
    qs = Q.quads(lay)
    T = np.asarray(Image.open(os.path.join(C.SRC, "target.png")).convert("RGB")).astype(float)
    gp = os.path.join(C.SRC, "shell_gpt.png")
    pre = os.path.join(C.SRC, "shell_gpt_pre_retouch.png")  # (the paint-out before any retouch: every run starts from it)
    if not os.path.exists(pre):
        Image.open(gp).save(pre)
    G = np.asarray(Image.open(pre).convert("RGB")).astype(float)
    H = shadow_region(lay, qs)
    ts = Q.tris(qs, lambda q: q["kind"] != "prop")
    tri_s, _, _ = raster.rasterize(ts)
    is_floor = np.array([q["group"] == "floor" for q in qs])
    floor = np.where(tri_s >= 0, is_floor[ts["face"][np.maximum(tri_s, 0)]], False)
    NM = np.zeros(H.shape, bool)
    for x0, y0, x1, y1 in C.CFG.get("shell_neumann", []):
        NM[y0:y1, x0:x1] = True
    ALL = np.zeros(H.shape, bool)
    rep = {}
    for op in ops:
        x0, y0, x1, y1 = op["rect"]
        if op.get("op") == "lean":
            # a leaning wall face (its stripes and tile lines run down at `lean` px of x per px of y): every
            # shadow-region pixel of the rect that isn't floor takes the painting's pixel along its own line, in the
            # clean painted rows `band` [ya, yb) (ping-ponged)
            R = np.zeros(H.shape, bool)
            R[y0:y1, x0:x1] = True
            R &= ~floor if op.get("beyond_h") else (H & ~floor)
            ya, yb = op["band"]
            ys, xs = np.nonzero(R)
            n_ = yb - ya
            k_ = (ys - ya) % (2 * n_)
            sy = np.where(k_ < n_, ya + k_, yb - 1 - (k_ - n_))
            sx = np.clip(np.round(xs - float(op["lean"]) * (ys - sy)).astype(int), 0, G.shape[1] - 1)
            G[ys, xs] = T[sy, sx]
            ALL |= R
            rep[op.get("name", str(op["rect"]))] = {"px": int(R.sum())}
            print(op.get("name"), int(R.sum()), "px")
            continue
        if op.get("op") == "wall":
            # a plain wall panel round wall-hung pieces (a poster, a clock): every shadow-region pixel in the rect takes
            # the painting's pixel in the same row from the clean columns `src_x` [a, b) (ping-ponged); columns in a
            # `vcols` [a, b, dy] range (a pillar's edge) take the pixel dy rows away in the same column instead
            R = np.zeros(H.shape, bool)
            R[y0:y1, x0:x1] = True
            R &= H
            a, b = op["src_x"]
            ys, xs = np.nonzero(R)
            n_ = b - a
            k_ = (xs - a) % (2 * n_)
            sx = np.where(k_ < n_, a + k_, b - 1 - (k_ - n_))
            vy = ys.copy()
            for ca, cb, dy in op.get("vcols", []):
                m = (xs >= ca) & (xs < cb)
                sx[m] = xs[m]
                vy[m] = ys[m] + dy
            G[ys, xs] = T[vy, sx]
            if op.get("median"):  # (flat panel rows: each row's median over src_x, so no seam in it repeats)
                med = np.median(T[:, a:b], axis=1)
                mm = np.ones(len(xs), bool)
                for ca, cb, dy in op.get("vcols", []):
                    mm &= ~((xs >= ca) & (xs < cb))
                G[ys[mm], xs[mm]] = med[ys[mm]]
            ALL |= R
            rep[op.get("name", str(op["rect"]))] = {"px": int(R.sum())}
            print(op.get("name"), int(R.sum()), "px")
            continue
        R = np.zeros(H.shape, bool)
        R[y0:y1, x0:x1] = True
        # ("beyond_h": the rect's floor even outside the shadow region: a painted shadow wider than the ring (the
        #  cabinets' long shadow); those pixels join the nearest prop's shadow decal through the spots mask)
        R &= floor if op.get("beyond_h") else (H & floor)
        EX = np.zeros(H.shape, bool)
        for a, b, c, d in op.get("exclude", []) + op.get("lanes", []):
            EX[b:d, a:c] = True
        R &= ~EX
        if not R.any():
            continue
        # the tile texture over the rect: each grid cell from a clean painted cell
        yy, xx = np.mgrid[y0:y1, x0:x1]
        if op.get("converge"):  # (the N-S seams run to the north vanishing point: `cols` are read at row `converge`)
            yr = float(op["converge"])
            xx = C.CX + (xx + 0.5 - C.CX) * (yr - C.CY) / (yy + 0.5 - C.CY) - 0.5
        ci, fu = cell_index(op["cols"], xx + 0.5)
        cj, fv = cell_index(op["rows"], yy + 0.5)
        src = op["src"]
        pick = (ci * 7 + cj * 3) % len(src)
        syn = np.zeros((y1 - y0, x1 - x0, 3))
        for s, (sx0, sy0, sx1, sy1) in enumerate(src):
            m = pick == s
            sx = np.clip(sx0 + np.floor(fu[m] * (sx1 - sx0)).astype(int), sx0, sx1 - 1)
            sy = np.clip(sy0 + np.floor(fv[m] * (sy1 - sy0)).astype(int), sy0, sy1 - 1)
            syn[m] = T[sy, sx]
        hp = syn - cv2.GaussianBlur(syn, (0, 0), float(op.get("hp", 6)))
        # the light: a membrane over R from the plain floor just outside it (no edge values from mats, lanes, the
        # excluded rects or walls: Neumann there); the edge values smoothed over that floor alone
        fixed = ~H & ~ALL & ~R & ~NM & ~EX & floor  # (outside the shadow region: the painting's own unshadowed floor)
        LN = np.zeros(H.shape, bool)
        for a, b, c, d in op.get("lanes", []):
            LN[b:d, a:c] = True
        fixed &= ~LN
        for a, b, c, d in op.get("anchors", []):  # (trusted paint inside the shadow region: GPT's wall-side floor)
            fixed[b:d, a:c] |= floor[b:d, a:c] & ~R[b:d, a:c] & ~LN[b:d, a:c]
        if op.get("light", "fit") == "envelope":
            # the paint's own light with the shadows lifted out: shadows only darken, so the light is a high percentile
            # of the floor round each pixel (lanes, mats and walls inpainted first), smoothed
            sz, pc = int(op.get("env_size", 41)), float(op.get("env_pct", 75))
            m_ = sz + 20
            a0, b0, a1, b1 = max(0, x0 - m_), max(0, y0 - m_), min(G.shape[1], x1 + m_), min(G.shape[0], y1 + m_)
            sub0 = np.clip(G[b0:b1, a0:a1], 0, 255).astype(np.uint8)
            bad = (~floor | LN | NM | EX)[b0:b1, a0:a1]
            sub0 = cv2.inpaint(np.ascontiguousarray(sub0), bad.astype(np.uint8) * 255, 5, cv2.INPAINT_TELEA).astype(float)
            from scipy.ndimage import percentile_filter
            sm = sub0[::2, ::2]
            env = np.dstack([percentile_filter(sm[..., ch], pc, size=sz // 2) for ch in range(3)])
            env = cv2.resize(env, (a1 - a0, b1 - b0), interpolation=cv2.INTER_LINEAR)
            env = cv2.GaussianBlur(env, (0, 0), sz / 3.0)
            base = np.zeros_like(G)
            base[b0:b1, a0:a1] = env
        elif op.get("light", "fit") == "membrane":
            # (painted lane lines inside the rect are solved through, not written: the light runs on across them)
            dom = R | (LN & ~NM & ~fixed)
            dom[:y0] = dom[y1:] = False
            dom[:, :x0] = dom[:, x1:] = False
            dom |= R
            wf = fixed.astype(float)
            sg = float(op.get("edge_sigma", 2.0))
            Gb = cv2.GaussianBlur(G * wf[..., None], (0, 0), sg) / np.maximum(cv2.GaussianBlur(wf, (0, 0), sg), 1e-6)[..., None]
            base = membrane(Gb, dom, fixed)
        else:
            # "fit" (default): a smooth quadratic in x, y fitted to the plain floor round the rect (grown `fit_grow`
            # px), in linear light: the room's lamp light without the props' shadows or GPT's fills
            g = int(op.get("fit_grow", 160))
            F_ = np.zeros(H.shape, bool)
            F_[max(0, y0 - g):y1 + g, max(0, x0 - g):x1 + g] = True
            F_ &= fixed
            ys, xs = np.nonzero(F_)
            def basis(x, y):
                x, y = (x - (x0 + x1) / 2) / 500.0, (y - (y0 + y1) / 2) / 500.0
                return np.c_[np.ones_like(x), x, y, x * x, x * y, y * y]
            lin = lambda a: np.where(a / 255 <= 0.04045, a / 255 / 12.92, ((a / 255 + 0.055) / 1.055) ** 2.4)
            V = lin(T[ys, xs])
            coef, *_ = np.linalg.lstsq(basis(xs.astype(float), ys.astype(float)), V, rcond=None)
            ry, rx = np.nonzero(R)
            Lr = np.clip(basis(rx.astype(float), ry.astype(float)) @ coef, 0, 1)
            sr = np.where(Lr <= 0.0031308, Lr * 12.92, 1.055 * Lr ** (1 / 2.4) - 0.055) * 255
            base = np.zeros_like(G)
            base[ry, rx] = sr
            rep_fit = {"fit_px": int(len(ys))}
        new = G.copy()
        sub = new[y0:y1, x0:x1]
        r = R[y0:y1, x0:x1]
        sub[r] = base[y0:y1, x0:x1][r] + hp[r]
        G = new
        ALL |= R
        rep[op.get("name", str(op["rect"]))] = {"px": int(R.sum())}
        print(op.get("name"), int(R.sum()), "px")
    Image.fromarray(np.clip(np.round(G), 0, 255).astype(np.uint8)).save(gp)
    Image.fromarray((ALL * 255).astype(np.uint8)).save(os.path.join(C.SRC, "shell_spots_mask.png"))
    json.dump(rep, open(os.path.join(C.SRC, "shell_retouch_report.json"), "w"), indent=1)


if __name__ == "__main__":
    main()
