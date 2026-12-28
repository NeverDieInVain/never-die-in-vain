"""Split the painting into a clean shell, the props' own pixels (alpha) and the props' shadows.

Inputs: src/target.png (T: the hub as painted), src/shell_gpt.png (G: GPT's paint-out of the furniture and its
shadows inside the holes), src/shell_holes.png (H), the layout (props' solids: which prop is in front where).

  * Each prop's ALPHA: inside its own outline (where it is the front-most prop), the pixels that are not just the
    floor / wall under it, i.e. not explained by G darkened by the local shadow: |T - G*k| > 24 levels.
  * The SHADOW multiplier k (linear light, per channel): T / G, smoothed (Gaussian, sigma 3) over the ring of floor
    and wall round the props, extrapolated under them (their contact shadow), eased to exactly 1 at the hole's edge.
    Each ring pixel belongs to its nearest prop; each prop's shadow lies on the shell planes under it: the floor or a
    frontal wall face (a separate decal quad per plane, 3 mm proud, parented to the prop). Elsewhere k = 1.
  * The SHELL: T outside the holes; T / k (the painting with the prop's shadow taken out, its own detail kept) in
    the ring; G (GPT's bare floor / wall) where a prop's own pixels were.
So with every prop in place: shell * k = T in the ring, the prop's texture = T on the prop: the original picture.
Moving a prop takes its pixels and its shadow with it; it leaves bare floor.

Outputs (src/): shell.png, prop_alpha.png (white = a prop's own pixel), shadow_k.png (k, raw 8-bit linear),
shadow_owner.png (debug), leftovers.png (ring pixels a shadow can't explain: painted bits of props outside their
solids, or GPT drift), shadows.json (the decal quads), shadows_report.json.
"""
import json, os, sys
import numpy as np
import cv2
from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import hubcam as C
import quads as Q
import raster


def lin(a):
    a = a / 255.0
    return np.where(a <= 0.04045, a / 12.92, ((a + 0.055) / 1.055) ** 2.4)


def srgb(l):
    l = np.clip(l, 0, 1)
    return np.where(l <= 0.0031308, l * 12.92, 1.055 * l ** (1 / 2.4) - 0.055) * 255.0


def nconv(val, w, sigma):
    """Normalized Gaussian convolution: the weighted local mean of val (H x W x c) with weights w."""
    num = cv2.GaussianBlur(val * w[..., None], (0, 0), sigma)
    den = cv2.GaussianBlur(w, (0, 0), sigma)
    return num / np.maximum(den[..., None], 1e-6), den


def poisson(G, T, H, SH, near=None):
    """The bare room under and round the props, U, over the shadow region SH (which contains GPT's holes H):
    a Poisson solve (seamless cloning) that matches the painting T along SH's edge (out where no prop shadow
    reaches) and follows, inside, GPT's detail in H and T's fine detail (T less its blur: no soft shadow ramps)
    elsewhere. So GPT's own brightness drift across a hole goes, and the props' soft shadows are left out."""
    from scipy.sparse import coo_matrix
    from scipy.sparse.linalg import spsolve
    out = T.astype(float).copy()
    g = G.astype(float)
    # (opt-in: "shell_neumann" rects - a dark mat beside a wide shadow ring - give no edge values to the solve, so
    #  the ring's light comes from the plain floor round it, not from the mat)
    NM = np.zeros(H.shape, bool)
    for x0, y0, x1, y1 in C.CFG.get("shell_neumann", []):
        NM[y0:y1, x0:x1] = True
    det = T.astype(float) - cv2.GaussianBlur(T.astype(float), (0, 0), 4.0)
    if near is not None:  # (no detail taken from the painting right beside a prop: that is the prop's edge)
        det[near] = 0.0
    n, lab = cv2.connectedComponents(SH.astype(np.uint8), connectivity=4)
    Hh, Ww = H.shape
    for c in range(1, n):
        ys, xs = np.nonzero(lab == c)
        idx = -np.ones((Hh, Ww), np.int64)
        idx[ys, xs] = np.arange(len(ys))
        rows, cols, vals = [], [], []
        b = np.zeros((len(ys), 3))
        diag = np.zeros(len(ys))
        for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0)):
            yq, xq = ys + dy, xs + dx
            ok = (yq >= 0) & (yq < Hh) & (xq >= 0) & (xq < Ww)
            ok[ok] &= ~(NM[yq[ok], xq[ok]] & (idx[yq[ok], xq[ok]] < 0))
            p = np.nonzero(ok)[0]
            yq, xq = yq[ok], xq[ok]
            diag[p] += 1
            both_h = H[ys[p], xs[p]] & H[yq, xq]
            gg = np.where(both_h[:, None], g[ys[p], xs[p]] - g[yq, xq], det[ys[p], xs[p]] - det[yq, xq])
            b[p] += gg
            inside = idx[yq, xq] >= 0
            rows += list(p[inside])
            cols += list(idx[yq, xq][inside])
            vals += [-1.0] * int(inside.sum())
            outs = ~inside
            b[p[outs]] += T[yq[outs], xq[outs]].astype(float)
        A = coo_matrix((np.r_[diag, vals], (np.r_[np.arange(len(ys)), rows], np.r_[np.arange(len(ys)), cols])),
                       shape=(len(ys), len(ys))).tocsc()
        for ch in range(3):
            out[ys, xs, ch] = spsolve(A, b[:, ch])
    return np.clip(np.round(out), 0, 255).astype(np.uint8)


def main():
    lay = Q.load_layout()
    qs = Q.quads(lay)
    T8 = np.asarray(Image.open(os.path.join(C.SRC, "target.png")).convert("RGB"))
    G8 = np.asarray(Image.open(os.path.join(C.SRC, "shell_gpt.png")).convert("RGB"))
    HG = np.asarray(Image.open(os.path.join(C.SRC, "shell_holes.png"))) > 0  # GPT's holes
    spots = os.path.join(C.SRC, "shell_spots_mask.png")
    if os.path.exists(spots):  # (shell_spots.py: spots cleaned in shell_gpt.png, taken from it like GPT's paint)
        HG = HG | (np.asarray(Image.open(spots)) > 0)
    props = sorted({q["prop"] for q in qs if q["prop"]})
    pidx = {p: i for i, p in enumerate(props)}
    # who's in front where: the props alone, and the shell alone
    tp = Q.tris(qs, lambda q: q["kind"] == "prop")
    tri_p, invd_p, _ = raster.rasterize(tp)
    O = np.where(tri_p >= 0, np.array([pidx.get(qs[f]["prop"], -1) for f in tp["face"]])[np.maximum(tri_p, 0)], -1)
    # the shadow region: the props' outlines grown 12 px round and 24 px down (the soft shadows reach further than
    # GPT's holes), plus the holes
    # (a room whose props cast wider soft shadows: "shadow_ring": [px round, px more downward] in its config)
    # GLOW decals (opt-in: the room's "glows"): where a prop's light brightens the floor in the painting (a candle's
    # reflection, a lantern's pool) above the bare floor's level there (G8: the paint-out / shell_marks.py's bare floor,
    # blurred), that light is the prop's own additive decal. L = the painting's local brightness / the bare floor's
    # (>= 1); the shell is the painting divided by L (its own grain and seams, the light taken out), the glow
    # g = painting - shell (linear light): shell + g = the painting exactly; no shadow decal there
    glows = Q.glow_regions(HG.shape)
    GMp = []
    GM = np.zeros(HG.shape, bool)
    Lg = np.ones(HG.shape + (3,))
    if glows:
        wl = np.array([0.2126, 0.7152, 0.0722])
        sT = float(C.CFG.get("glow_sigma", 1.0))
        # (per channel: a warm light's colour goes with it)
        Lg = cv2.GaussianBlur(lin(T8.astype(float)), (0, 0), sT) / np.maximum(cv2.GaussianBlur(lin(G8.astype(float)), (0, 0), 6.0), 1e-5)
        Lg = np.clip(Lg, 1.0, 8.0)
        for gp_, rm in glows:
            m = rm & (O < 0) & ((Lg @ wl) > float(C.CFG.get("glow_min", 1.04)))
            GMp.append((gp_, m))
            GM |= m
        HG = HG | GM
    sil8 = (O >= 0).astype(np.uint8)
    rr, rd = C.CFG.get("shadow_ring", [12, 12])
    wall_props = {s["prop"] for s in lay["solids"] if s.get("wall")}
    wl = np.array([pidx[p] for p in props if p in wall_props], int)
    stand8 = (sil8.astype(bool) & ~np.isin(O, wl)).astype(np.uint8)  # (wall-hung pieces keep the hub's 12 px ring)
    g1 = cv2.dilate(stand8, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (2 * rr + 1, 2 * rr + 1)))
    g1 |= cv2.dilate(sil8 - stand8, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (25, 25)))
    dn = np.zeros_like(g1)
    dn[rd:] = g1[:-rd]
    H = (g1 | dn).astype(bool) | HG
    for x0, y0, x1, y1 in C.CFG.get("shell_neumann", []):  # (those mats stay the painting's: outside the ring)
        H[y0:y1, x0:x1] &= HG[y0:y1, x0:x1]
    # (opt-in: "shell_keep" rects - architecture right beside a prop, such as a lit pillar edge next to the hub's NE
    #  nook bench - stay the painting's outside every prop's outline: no shadow decal carries them, so a moved prop
    #  takes no strip of the wall with it)
    for x0, y0, x1, y1 in C.CFG.get("shell_keep", []):
        H[y0:y1, x0:x1] &= sil8[y0:y1, x0:x1].astype(bool)
        HG = HG.copy()
        HG[y0:y1, x0:x1] &= sil8[y0:y1, x0:x1].astype(bool)
    near = cv2.dilate(sil8, np.ones((15, 15), np.uint8)).astype(bool)
    mode = C.CFG.get("shell_poisson", not C.CFG.get("dressed", False))  # (a dressed room: its paint-out is the undressed build's exact clean shell)
    if mode == "holes":  # (the hangar: GPT's holes take the props' whole shadows, so only its brightness drift is
        P8 = poisson(G8, T8, HG, HG)  #  evened out, against the painting just outside each hole; the correction is
        corr = P8.astype(np.float32) - G8.astype(np.float32)  # kept broad: median-filtered and clamped, so a thin coloured
        corr = np.dstack([cv2.medianBlur(np.ascontiguousarray(corr[..., c]), 5) for c in range(3)])  # bit of the edge
        for _ in range(3):  # (the old partition's translucent strips) can't streak into the floor)
            corr = np.dstack([cv2.medianBlur(np.ascontiguousarray(corr[..., c]), 5) for c in range(3)])
        corr = np.clip(cv2.GaussianBlur(corr, (0, 0), 6.0), -14, 14)
        G8 = np.where(HG[..., None], np.clip(np.round(G8 + corr), 0, 255), G8).astype(np.uint8)
    elif mode:  # (the hub: the solve also takes the props' soft shadows out round GPT's holes)
        G8 = poisson(G8, T8, HG, H, near)
    Image.fromarray(G8).save(os.path.join(C.SRC, "shell_gpt_blended.png"))
    ts = Q.tris(qs, lambda q: q["kind"] != "prop")
    tri_s, invd_s, _ = raster.rasterize(ts)
    SF = np.where(tri_s >= 0, ts["face"][np.maximum(tri_s, 0)], -1)  # the shell quad shown at each pixel
    Tl, Gl = lin(T8.astype(float)), lin(G8.astype(float))
    ring = H & (O < 0)
    r = np.clip(Tl / np.maximum(Gl, 1e-4), 0, 1.5)
    k_fine, den = nconv(r, ring.astype(float), 3.0)
    k_wide, _ = nconv(r, ring.astype(float), 10.0)
    k = np.where((den > 0.15)[..., None], k_fine, k_wide)
    k = np.clip(k, 0.06, 1.0)
    # the props' own pixels
    pred = srgb(Gl * k)
    diff = np.abs(T8.astype(float) - pred).max(2)
    # A prop's own pixels: its whole outline, less the floor / wall seen round and between its parts: pixels that
    # look like the bare room (|T - G k| <= 14) AND connect to the outline's edge (so a dark cushion or a shadowed
    # gap inside the prop stays the prop's).
    lumT = Tl @ [0.2126, 0.7152, 0.0722]
    lumU = Gl @ [0.2126, 0.7152, 0.0722]
    floorlike = (diff <= 14) & (lumT >= 0.85 * lumU)  # (a shadowed pixel inside a prop's solid stays the prop's)
    A = np.zeros(H.shape, bool)
    for p in props:
        R = O == pidx[p]
        if not R.any():
            continue
        cand = (R & floorlike).astype(np.uint8)
        edge = R & ~cv2.erode(R.astype(np.uint8), np.ones((3, 3), np.uint8)).astype(bool)
        n_, lab_ = cv2.connectedComponents(cand, connectivity=4)
        touch = np.unique(lab_[edge & (cand > 0)])
        bg = np.isin(lab_, touch[touch > 0])
        a = R & ~bg
        a = cv2.morphologyEx(a.astype(np.uint8), cv2.MORPH_OPEN, np.ones((2, 2), np.uint8))
        a = cv2.dilate(a, np.ones((3, 3), np.uint8)).astype(bool) & R  # (its dark outline is the prop's too)
        if p.startswith("plant") and C.CFG.get("plant_rule", True):  # (off where GPT left the walls behind the plants as painted: their leaves' outlines stay theirs)
            # plants stand against walls GPT repainted, so "differs from the bare room" also catches the wall:
            # a plant is its leaves (green) and its pot (the lower part of its outline, the measured width)
            ys_, xs_ = np.nonzero(R)
            y0_, y1_, x0_, x1_ = ys_.min(), ys_.max(), xs_.min(), xs_.max()
            Ti = T8.astype(int)
            green = (Ti[..., 1] > Ti[..., 0] + 6) & (Ti[..., 1] > Ti[..., 2] + 6)
            green = cv2.dilate(green.astype(np.uint8), np.ones((3, 3), np.uint8)).astype(bool)
            pot = np.zeros_like(R)
            ph = int((y1_ - y0_) * 0.42)
            pw = int((x1_ - x0_) * 0.14)
            pot[y1_ - ph:y1_ + 1, x0_ + pw:x1_ - pw + 1] = True
            a &= (green | pot)
            a = cv2.morphologyEx(a.astype(np.uint8), cv2.MORPH_CLOSE, np.ones((3, 3), np.uint8)).astype(bool) & R
        A |= a
    # a prop standing on another (a plant on a chest): where the front prop is see-through, the prop behind it owns
    # the painted pixel (unless that is the bare room). Opt-in per room ("see_through_props": the bedrooms)
    for p in (props if C.CFG.get("see_through_props", False) else []):
        clr = (O == pidx[p]) & ~A
        if not clr.any():
            continue
        tq = Q.tris(qs, lambda q: q["kind"] == "prop" and q["prop"] != p)
        tri2, _, _ = raster.rasterize(tq)
        O2 = np.where(tri2 >= 0, np.array([pidx.get(qs[f]["prop"], -1) for f in tq["face"]])[np.maximum(tri2, 0)], -1)
        A |= clr & (O2 >= 0) & ~floorlike
    left = ring & (diff > 24)
    # each ring pixel's owner: the nearest prop outline
    sil_lab = np.where(O >= 0, O + 1, 0).astype(np.int32)
    _, lab = cv2.distanceTransformWithLabels((sil_lab == 0).astype(np.uint8), cv2.DIST_L2, 5, labelType=cv2.DIST_LABEL_PIXEL)
    # (labels index the zero pixels of the input = the outline pixels; map back to their prop)
    zy, zx = np.nonzero(sil_lab > 0)
    lab_owner = np.zeros(lab.max() + 1, np.int32) - 1
    # OpenCV numbers the zero pixels in raster order
    lab_owner[1:len(zy) + 1] = sil_lab[zy, zx] - 1
    owner = np.where(O >= 0, O, lab_owner[lab])
    owner[~H] = -1
    owner[GM] = -1  # (a glow's pixels: its own decal, no shadow)
    A &= ~GM
    # the decal planes: floor (normal +Y) or frontal walls (normal +Z) under each owned hole pixel
    keyof = {}
    planes = {}
    for i, q in enumerate(qs):
        if q["kind"] == "void":
            continue
        n, off = Q.plane_of(q)
        if abs(n[1]) > 0.999:
            keyof[i] = ("y", round(off, 4), "" if q["group"] == "floor" else q["solid"])  # (one decal per solid's face: two walls' caps at one height are not one plane)
        elif abs(n[2]) > 0.999:
            keyof[i] = ("z", round(off, 4), "" if q["group"] == "floor" else q["solid"])
    decal_px = {}
    ys, xs = np.nonzero(owner >= 0)
    for y, x in zip(ys, xs):
        sf = SF[y, x]
        if sf < 0 or sf not in keyof:
            continue
        decal_px.setdefault((int(owner[y, x]), keyof[sf]), []).append((x, y))
    # feather k to 1 at the hole's edge; k only where a decal is
    # The shadow is the painting's own, pixel for pixel: k = T / U (U: the bare room under it), 0..2 (stored as
    # k * 127 / 255: 127 = 1, no change; the shader doubles it back). Its hard pixel-art edge, the props' contact
    # lines and any painted bit of a prop that lies outside its solid then move with the prop, and the shell is U
    # itself there, so a moved prop leaves nothing behind.
    k = np.clip(Tl / np.maximum(Gl, 1e-5), 0, 255.0 / 127.0)
    dist = cv2.distanceTransform(H.astype(np.uint8), cv2.DIST_L2, 5)
    wgt = np.clip((dist - 0.5) / 5.0, 0, 1)[..., None]
    k = 1 + (k - 1) * wgt
    in_decal = np.zeros(H.shape, bool)
    for (pi, key), px in decal_px.items():
        a = np.array(px)
        in_decal[a[:, 1], a[:, 0]] = True
    k[~in_decal] = 1.0
    # a prop's painted pixel over a shell face no decal can lie on (a battered wall face, neither floor nor frontal): no
    # shadow can carry it, so where the prop is in front there (its outline) and the painting isn't the bare room, the
    # pixel is the prop's own (else it would stay painted in the shell: a plant's leaves on the sloped west wall)
    orphan = H & ~A & ~in_decal & (O >= 0) & (diff > 24)
    A |= orphan
    # A prop's painted pixel that the measured shell geometry would hide (a plant's leaves over the NE nook pillar or
    # the west wall's sloped face: the painting draws them in front): the prop is pulled toward the camera along the
    # camera's rays (a homothety about the camera: its picture doesn't change) just far enough to be in front there.
    pulls = {}
    dp = np.where(invd_p > 0, 1 / np.maximum(invd_p, 1e-12), np.inf)
    ds = np.where(invd_s > 0, 1 / np.maximum(invd_s, 1e-12), np.inf)
    camp = np.array([0.0, C.H, C.D])
    for p in props:
        conf = A & (O == pidx[p]) & (ds < dp - 0.02)  # (the shell genuinely nearer, not the floor it stands on)
        if not conf.any():
            continue
        sc = float(np.min((ds[conf] - 0.03) / dp[conf]))
        pulls[p] = {"scale": sc, "pixels": int(conf.sum()), "pull_m": float(np.max(dp[conf] * (1 - sc)))}
        for so in lay["solids"]:
            if so.get("prop") == p:
                c = np.array(so["corners"])
                so["corners"] = (camp + sc * (c - camp)).tolist()
                so["pulled"] = sc
    if pulls:
        json.dump(lay, open(os.path.join(C.SRC, "layout.json"), "w"), indent=1)
    k8 = np.clip(np.round(k * 127), 1, 255).astype(np.uint8)
    kq = k8 / 127.0  # (what the game will multiply by: the shell is divided by exactly that)
    # the shell
    sh = T8.astype(float).copy()
    ring_d = H & ~A & in_decal
    sh[ring_d] = srgb(Tl[ring_d] / np.maximum(kq[ring_d], 1e-3))
    sh[A] = G8[A]
    sh[GM] = srgb(Tl / Lg)[GM]
    sh8 = np.clip(np.round(sh), 0, 255).astype(np.uint8)
    # the glows' light (stored sRGB-encoded, so the faint end keeps its precision; the game's shader decodes it)
    g_lin = np.where(GM[..., None], np.clip(Tl - lin(sh8.astype(float)), 0, 1), 0.0)
    glow8 = np.clip(np.round(srgb(g_lin)), 0, 255).astype(np.uint8)
    # decal quads
    decals = []
    did = np.zeros(H.shape, np.uint16)  # which decal (1-based, shadows.json order) owns each pixel
    for (pi, (ax, off, _solid)), px in sorted(decal_px.items()):
        a = np.array(px, float)
        ai = a.astype(int)
        did[ai[:, 1], ai[:, 0]] = len(decals) + 1
        # (the decal never overhangs the shell faces it lies on: at a convex edge - a wall's cap meeting its face - an
        #  overhanging margin would be seen in front of the next face and multiply it twice)
        fc = np.concatenate([qs[f_]["corners"] for f_ in np.unique(SF[ai[:, 1], ai[:, 0]]) if f_ >= 0])
        q_lo, q_hi = fc.min(0), fc.max(0)
        corners = np.concatenate([a, a + [1, 0], a + [0, 1], a + [1, 1]])
        if ax == "y":
            x_, y_ = corners[:, 0], corners[:, 1]
            d_ = C.F * (C.H - off) / (y_ - C.CY)  # (every pixel corner, on the plane Y = off)
            W3 = np.c_[(x_ - C.CX) * d_ / C.F, np.full_like(d_, off), C.D - d_]
            lo, hi = np.maximum(W3.min(0) - 0.02, q_lo), np.minimum(W3.max(0) + 0.02, q_hi)
            Y = off + 0.003
            quad = [(lo[0], Y, hi[2]), (hi[0], Y, hi[2]), (hi[0], Y, lo[2]), (lo[0], Y, lo[2])]
        else:
            x_, y_ = corners[:, 0], corners[:, 1]
            d_ = np.full_like(x_, C.D - off)  # (every pixel corner, on the plane Z = off)
            W3 = np.c_[(x_ - C.CX) * d_ / C.F, C.H - (y_ - C.CY) * d_ / C.F, np.full_like(d_, off)]
            lo, hi = np.maximum(W3.min(0) - 0.02, q_lo), np.minimum(W3.max(0) + 0.02, q_hi)
            Z = off + 0.003
            quad = [(lo[0], lo[1], Z), (hi[0], lo[1], Z), (hi[0], hi[1], Z), (lo[0], hi[1], Z)]
        decals.append({"prop": props[pi], "plane": ax, "offset": off, "corners": [list(map(float, p)) for p in quad],
                       "pixels": len(px)})
    # the glow decals: one quad per glow prop and floor plane under its pixels, 3 mm proud (like a shadow decal)
    glow_list = []
    gid = np.zeros(H.shape, np.uint16)
    for gp_, m in GMp:
        byk = {}
        ys_, xs_ = np.nonzero(m)
        for y, x in zip(ys_, xs_):
            sf = SF[y, x]
            if sf >= 0 and sf in keyof and keyof[sf][0] == "y":
                byk.setdefault(keyof[sf], []).append((x, y))
        for (ax, off, _s), px in sorted(byk.items()):
            a = np.array(px, float)
            ai = a.astype(int)
            gid[ai[:, 1], ai[:, 0]] = len(glow_list) + 1
            fc = np.concatenate([qs[f_]["corners"] for f_ in np.unique(SF[ai[:, 1], ai[:, 0]]) if f_ >= 0])
            q_lo, q_hi = fc.min(0), fc.max(0)
            corners = np.concatenate([a, a + [1, 0], a + [0, 1], a + [1, 1]])
            x_, y_ = corners[:, 0], corners[:, 1]
            d_ = C.F * (C.H - off) / (y_ - C.CY)
            W3 = np.c_[(x_ - C.CX) * d_ / C.F, np.full_like(d_, off), C.D - d_]
            lo, hi = np.maximum(W3.min(0) - 0.02, q_lo), np.minimum(W3.max(0) + 0.02, q_hi)
            Y = off + 0.003
            quad = [(lo[0], Y, hi[2]), (hi[0], Y, hi[2]), (hi[0], Y, lo[2]), (lo[0], Y, lo[2])]
            glow_list.append({"prop": gp_, "plane": ax, "offset": off, "corners": [list(map(float, p)) for p in quad],
                              "pixels": len(px)})
    miss = GM & (gid == 0)  # (no floor under it: the painting stays the shell's there)
    sh8[miss] = T8[miss]
    glow8[miss] = 0
    Image.fromarray(sh8).save(os.path.join(C.SRC, "shell.png"))
    Image.fromarray((A * 255).astype(np.uint8)).save(os.path.join(C.SRC, "prop_alpha.png"))
    Image.fromarray(k8).save(os.path.join(C.SRC, "shadow_k.png"))
    cv2.imwrite(os.path.join(C.SRC, "shadow_decal_id.png"), did)
    Image.fromarray((left * 255).astype(np.uint8)).save(os.path.join(C.SRC, "leftovers.png"))
    out_sh = {"decals": decals, "props": props}
    if glows:
        out_sh["glows"] = glow_list
        Image.fromarray(glow8).save(os.path.join(C.SRC, "glow_g.png"))
        cv2.imwrite(os.path.join(C.SRC, "glow_id.png"), gid)
    json.dump(out_sh, open(os.path.join(C.SRC, "shadows.json"), "w"), indent=1)
    # the reconstruction check (what the game computes, in 8 bits): shell * k in linear light (+ the glows), props on top
    rec = srgb(lin(sh8.astype(float)) * kq + lin(glow8.astype(float)) * (gid > 0)[..., None])
    rec[A] = T8[A]
    err = np.abs(np.round(rec) - T8).max(2)
    per = {}
    for p in props:
        m = left & (owner == pidx[p])
        if m.sum():
            per[p] = int(m.sum())
    rep = {"pulls": pulls, "hole_px": int(H.sum()), "prop_alpha_px": int(A.sum()), "decals": len(decals),
           "reconstruction_exact_pct": float(100 * (err == 0).mean()), "reconstruction_within4_pct": float(100 * (err <= 4).mean()),
           "reconstruction_max": int(err.max()), "leftover_px": int(left.sum()), "leftover_by_prop": per}
    json.dump(rep, open(os.path.join(C.SRC, "shadows_report.json"), "w"), indent=1)
    print(json.dumps(rep, indent=1))


if __name__ == "__main__":
    main()
