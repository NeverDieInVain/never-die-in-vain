"""The hub's seams, fixed in its painting (the Developer: "fix the poor seams"). Config: rooms/hub_seams.json, a list of
seams, each with a fix:

  "gpt"      GPT repaints the seam's mask inside a 384x256 / 256x384 window (sent 4x nearest; the mask blurred soft for GPT
             to clean, the untouched crop as the second image). Its paint is registered (ECC, outside
             the mask), drift-checked outside the mask (mean < 10 levels) and pasted with its brightness drift evened out
             (soft_blend: a Poisson correction against the painting at the mask's edge, kept broad, so the edge has
             no step and no line or colour is dragged in).
  "poisson"  a brightness step at an old repaint's edge: inside the mask the picture keeps its own gradients except
             across its edge, where the painting outside is the boundary value, so the step is spread smoothly over the
             mask (nothing smeared: every texel's detail stays).
  "restore"  the mask takes the undressed painting's own pixels (hub.png) back.

Masks: "rects" (picture px [x0, y0, x1, y1], added) less "cut" rects, less the props of "keep_props" (their layout
solids' outlines grown "keep_grow" px) and less the sprites (the game draws them over).

The picture state: the first run snapshots the pictures (src/seams/orig/): the dressed picture (hub_dressed.png), the
undressed one (hub.png) and the dress tool's dressed.png. `compose` rebuilds all three from the snapshot with every
accepted patch (src/seams/patch_<n>.png: RGB + the mask as alpha), so a re-run is exact. hub.png takes a patch only
outside the dressing's region (it still has the old TV / pool table there); dressed.png outside the sprites.

usage (HUB3D_ROOM=hub): python tools/hub3d/rooms/hub_seams.py make [n ...] | apply n=<png> ... | poisson [n ...] |
       restore [n ...] | compose | crops
"""
import json, os, shutil, sys
import numpy as np
import cv2
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(HERE))
import hubcam as C

CFG = json.load(open(os.path.join(HERE, "hub_seams.json")))
SD = os.path.join(C.SRC, "seams")
SNAP = os.path.join(SD, "orig")
PIC = os.path.join(C.ROOT, "assets", "lounge", "hub_dressed.png")
UND = os.path.join(C.ROOT, "assets", "lounge", "hub.png")
DRS = os.path.join(C.SRC, "dress", "dressed.png")
L = lambda p, m="RGB": np.asarray(Image.open(p).convert(m))


def snapshot():
    if os.path.exists(os.path.join(SNAP, "hub_dressed.png")):
        return
    os.makedirs(SNAP, exist_ok=True)
    for p in (PIC, UND, DRS):
        shutil.copy2(p, os.path.join(SNAP, os.path.basename(p)))
    print("snapshot:", SNAP)


def sprites_mask():
    lay = json.load(open(C.LAYOUT_FILE))
    m = np.zeros((1024, 1536), bool)
    for sp in lay.get("sprites", []):
        tex = L(os.path.join(C.ROOT, sp["tex"].replace("res://", "")), "RGBA")
        h, w = tex.shape[:2]
        left = int(np.ceil(sp["at"][0] - w / 2 - 0.5))
        top = int(round(sp["at"][1] - h))
        m[top:top + h, left:left + w] |= tex[..., 3] > 0
    return m


def prop_outline(props, grow):
    lay = json.load(open(os.path.join(C.SRC, "layout.json")))
    F = [(3, 2, 6, 7), (7, 6, 5, 4), (0, 3, 7, 4), (2, 1, 5, 6), (1, 0, 4, 5), (0, 1, 2, 3)]
    m = np.zeros((1024, 1536), np.uint8)
    for s in lay["solids"]:
        if s.get("prop") in props:
            c = np.array(s["corners"])
            for f in F:
                cv2.fillPoly(m, [np.round(C.project(c[list(f)]) * 16).astype(np.int32)], 1, shift=4)
    if grow:
        m = cv2.dilate(m, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (2 * grow + 1, 2 * grow + 1)))
    return m.astype(bool)


def mask_of(s):
    m = np.zeros((1024, 1536), bool)
    for x0, y0, x1, y1 in s.get("rects", []):
        m[y0:y1, x0:x1] = True
    for x0, y0, x1, y1 in s.get("cut", []):
        m[y0:y1, x0:x1] = False
    if s.get("keep_props"):
        m &= ~prop_outline(s["keep_props"], int(s.get("keep_grow", 2)))
    if s.get("edit_only"):  # (only where an earlier edit changed the original painting: "hub_vs_orig")
        o, u = L(os.path.join(C.ROOT, CFG["original"])).astype(int), L(os.path.join(SNAP, "hub.png")).astype(int)
        e = (np.abs(o - u).max(2) > 8).astype(np.uint8)
        e = cv2.morphologyEx(e, cv2.MORPH_CLOSE, np.ones((7, 7), np.uint8))
        m &= e.astype(bool)
    m &= ~sprites_mask()
    return m


def target():
    """The picture as the game shows it (the sprites over it): the current patched picture."""
    pic = Image.open(PIC).convert("RGBA")
    lay = json.load(open(C.LAYOUT_FILE))
    for sp in lay.get("sprites", []):
        tex = Image.open(os.path.join(C.ROOT, sp["tex"].replace("res://", ""))).convert("RGBA")
        w, h = tex.size
        pic.alpha_composite(tex, (int(np.ceil(sp["at"][0] - w / 2 - 0.5)), int(round(sp["at"][1] - h))))
    return np.asarray(pic.convert("RGB"))


def poisson_blend(dst, src, m, guide_inside_only=True):
    """Inside m: src's gradients (pairs with both pixels in m); dst's values just outside m (Dirichlet)."""
    from scipy.sparse import coo_matrix
    from scipy.sparse.linalg import spsolve
    out = dst.astype(float).copy()
    s = src.astype(float)
    n, lab = cv2.connectedComponents(m.astype(np.uint8), connectivity=4)
    H, W = m.shape
    for c in range(1, n):
        ys, xs = np.nonzero(lab == c)
        idx = -np.ones((H, W), np.int64)
        idx[ys, xs] = np.arange(len(ys))
        rows, cols, vals = [], [], []
        b = np.zeros((len(ys), 3))
        diag = np.zeros(len(ys))
        for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0)):
            yq, xq = ys + dy, xs + dx
            ok = (yq >= 0) & (yq < H) & (xq >= 0) & (xq < W)
            p = np.nonzero(ok)[0]
            yq, xq = yq[ok], xq[ok]
            diag[p] += 1
            inside = idx[yq, xq] >= 0
            b[p[inside]] += s[ys[p[inside]], xs[p[inside]]] - s[yq[inside], xq[inside]]
            rows += list(p[inside])
            cols += list(idx[yq, xq][inside])
            vals += [-1.0] * int(inside.sum())
            o = ~inside
            b[p[o]] += dst[yq[o], xq[o]].astype(float)
            if not guide_inside_only:
                b[p[o]] += s[ys[p[o]], xs[p[o]]] - s[yq[o], xq[o]]
        A = coo_matrix((np.r_[diag, vals], (np.r_[np.arange(len(ys)), rows], np.r_[np.arange(len(ys)), cols])),
                       shape=(len(ys), len(ys))).tocsc()
        for ch in range(3):
            out[ys, xs, ch] = spsolve(A, b[:, ch])
    return np.clip(np.round(out), 0, 255).astype(np.uint8)


def soft_blend(dst, src, m):
    """GPT's paint in m, its brightness drift evened out against the painting round it: the Poisson correction
    (dst - src at m's edge, spread harmonically inside), kept broad - median-filtered, blurred and clamped to 14
    levels - so no line or colour of the edge is dragged in (no smear), only the low-frequency step goes."""
    # (the edge's outliers - a lane line or a wall GPT drew a pixel off - give no correction; and the correction is
    #  one brightness offset for all three channels, so it never tints)
    d2 = dst.copy()
    far = np.abs(dst.astype(int) - src.astype(int)).max(2) > 24
    d2[far] = src[far]
    corr = poisson_blend(d2, src, m).astype(np.float32) - src.astype(np.float32)
    corr = corr.mean(2)
    corr[~m] = 0
    for _ in range(3):
        corr = cv2.medianBlur(np.ascontiguousarray(corr), 5)
    corr = np.clip(cv2.GaussianBlur(corr, (0, 0), 4.0), -14, 14)
    out = dst.copy()
    out[m] = np.clip(np.round(src[m].astype(np.float32) + corr[m][:, None]), 0, 255).astype(np.uint8)
    return out


def _save_patch(n, img, m):
    pt = np.zeros((1024, 1536, 4), np.uint8)
    pt[..., :3] = img
    pt[..., 3] = m * 255
    pt[~m, :3] = 0
    Image.fromarray(pt).save(os.path.join(SD, "patch_%02d.png" % n))


def seam(n):
    return [s for s in CFG["seams"] if s["n"] == n][0]


def make(ns):
    snapshot()
    T = target()
    before = L(os.path.join(SNAP, "hub_dressed.png"))
    jobs = {"items": []}
    for s in CFG["seams"]:
        if s["fix"] != "gpt" or (ns and s["n"] not in ns):
            continue
        x0, y0, w, h = s["window"]
        m = mask_of(s)
        sub = T[y0:y0 + h, x0:x0 + w].copy()
        mm = m[y0:y0 + h, x0:x0 + w].astype(np.uint8)
        # (the area smudged for GPT to repaint: the crop's own tones blurred - an inpaint dragged the yellow lane in)
        bl = cv2.GaussianBlur(sub, (0, 0), 3.0)
        sm = np.where(cv2.dilate(mm, np.ones((3, 3), np.uint8))[..., None] > 0, bl, sub)
        up = lambda a: Image.fromarray(a).resize((w * 4, h * 4), Image.NEAREST)
        b = os.path.join(SD, "s%02d" % s["n"])
        up(sm).save(b + "_canvas.png")
        up(sub).save(b + "_ref.png")
        Image.fromarray(mm * 255).save(b + "_mask.png")
        pr = (CFG["prompt"] % s["prompt"])
        open(b + "_prompt.txt", "w").write(pr)
        for t in ("", "b"):
            jobs["items"].append({"name": "seam-hub-%02d%s" % (s["n"], t), "prompt": pr, "size": "%dx%d" % (w * 4, h * 4),
                                  "refs": [os.path.relpath(b + "_canvas.png", C.ROOT).replace("\\", "/"),
                                           os.path.relpath(b + "_ref.png", C.ROOT).replace("\\", "/")]})
    json.dump(jobs, open(os.path.join(SD, "jobs.json"), "w"), indent=1)
    print("%d GPT jobs -> %s" % (len(jobs["items"]), os.path.join(SD, "jobs.json")))


def apply(pairs):
    rep_p = os.path.join(SD, "report.json")
    rep = json.load(open(rep_p)) if os.path.exists(rep_p) else {}
    for pr in pairs:
        n, path = pr.split("=", 1)
        s = seam(int(n))
        x0, y0, w, h = s["window"]
        m = mask_of(s)
        mw = m[y0:y0 + h, x0:x0 + w]
        cv4 = np.asarray(Image.open(os.path.join(SD, "s%02d_canvas.png" % s["n"])).convert("RGB")).astype(np.float32)
        t = L(os.path.join(SD, "s%02d_ref.png" % s["n"]))[::4, ::4].astype(int)
        g4 = np.asarray(Image.open(path).convert("RGB")).astype(np.float32)
        assert g4.shape[:2] == (h * 4, w * 4), (g4.shape, w, h)
        far = ~cv2.dilate(mw.astype(np.uint8), np.ones((9, 9), np.uint8)).astype(bool)
        far4 = cv2.resize(far.astype(np.uint8), (w * 4, h * 4), interpolation=cv2.INTER_NEAREST)
        warp = np.eye(2, 3, dtype=np.float32)
        try:
            _, warp = cv2.findTransformECC(cv2.GaussianBlur(cv4.mean(2), (0, 0), 2), cv2.GaussianBlur(g4.mean(2), (0, 0), 2),
                                           warp, cv2.MOTION_AFFINE, (cv2.TERM_CRITERIA_EPS | cv2.TERM_CRITERIA_COUNT, 200, 1e-6), far4, 5)
        except cv2.error:
            pass
        g4w = cv2.warpAffine(g4, warp, (w * 4, h * 4), flags=cv2.INTER_LINEAR + cv2.WARP_INVERSE_MAP, borderMode=cv2.BORDER_REPLICATE)
        small = np.asarray(Image.fromarray(np.clip(g4w, 0, 255).astype(np.uint8)).resize((w, h), Image.BOX)).astype(np.uint8)
        drift = np.abs(small.astype(int) - t).max(2)[far]
        r = {"gpt": os.path.basename(path), "drift_mean": float(drift.mean()), "drift_p95": float(np.percentile(drift, 95)),
             "registration": [[round(float(v), 4) for v in row] for row in warp]}
        r["accepted"] = r["drift_mean"] < 10
        rep["%02d" % s["n"]] = r
        print("seam %02d" % s["n"], {k: v for k, v in r.items() if k != "registration"})
        if r["accepted"]:
            cur = L(PIC).copy()
            src = cur.copy()
            src[y0:y0 + h, x0:x0 + w] = small
            _save_patch(s["n"], soft_blend(cur, src, m), m)
    json.dump(rep, open(rep_p, "w"), indent=1)
    compose()


def poisson(ns):
    snapshot()
    for s in CFG["seams"]:
        if s["fix"] != "poisson" or (ns and s["n"] not in ns):
            continue
        m = mask_of(s)
        cur = L(PIC)
        _save_patch(s["n"], poisson_blend(cur, cur, m), m)
        print("seam %02d: poisson over %d px" % (s["n"], int(m.sum())))
    compose()


def restore(ns):
    snapshot()
    und = L(os.path.join(SNAP, "hub.png"))
    for s in CFG["seams"]:
        if s["fix"] != "restore" or (ns and s["n"] not in ns):
            continue
        m = mask_of(s)
        _save_patch(s["n"], und, m)
        print("seam %02d: %d px restored" % (s["n"], int(m.sum())))
    compose()


def compose():
    """The three pictures from the snapshot, with every patch in seam order."""
    pic = L(os.path.join(SNAP, "hub_dressed.png")).copy()
    und = L(os.path.join(SNAP, "hub.png")).copy()
    drs = L(os.path.join(SNAP, "dressed.png")).copy()
    dressing = np.abs(pic.astype(int) - und.astype(int)).max(2) > 0   # (where the dressing changed the painting)
    spr = sprites_mask()
    for s in sorted(CFG["seams"], key=lambda s: s["n"]):
        p = os.path.join(SD, "patch_%02d.png" % s["n"])
        if s["fix"] == "none" or not os.path.exists(p):
            continue
        pt = L(p, "RGBA")
        m = pt[..., 3] > 0
        pic[m] = pt[m, :3]
        drs[m & ~spr] = pt[m & ~spr, :3]
        mu = m & ~dressing
        und[mu] = pt[mu, :3]
    Image.fromarray(pic).save(PIC)
    Image.fromarray(und).save(UND)
    Image.fromarray(drs).save(DRS)
    print("composed: %s, %s, dress/dressed.png" % (os.path.basename(PIC), os.path.basename(UND)))


if __name__ == "__main__":
    a = sys.argv[1:]
    step = a[0]
    ns = [int(v) for v in a[1:]] if step in ("make", "poisson", "restore") else []
    {"make": lambda: make(ns), "poisson": lambda: poisson(ns), "restore": lambda: restore(ns), "compose": compose,
     "apply": lambda: apply(a[1:])}[step]()
