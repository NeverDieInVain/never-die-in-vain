"""Floor markings in the shell paint-out (opt-in per room: tools/hub3d/rooms/<room>.json "marks"): the painted markings
(lane lines, zone outlines, arrows, ticks, hazard stripes) that GPT's paint-out lost where they ran under or beside the
loose props, restored from the painting's own pixels. Only hole pixels (src/shell_holes.png) are written, and never a
pixel a prop's solid covers in the picture unless a step says so ("under": true), into src/shell_gpt.png; shadows.py
then takes them like GPT's paint.

The first run keeps GPT's paint-out as src/shell_gpt_premarks.png; every run starts from that, so the steps can be
re-tuned and re-run (python tools/hub3d/shell_marks.py, then build_all.py). Steps, in order:

  {"mode": "keep", "rect": [x0, y0, x1, y1], "hue": "yellow" | "any", "r": 7, "k"?: 1.0, "groups"?: ["gantry"]}
      the painted markings visible in the props' shadow ring stay the shell's: each marking pixel (yellow paint, or
      every pixel of the rect for "any") takes the painting divided by the local shadow (the painting / paint-out
      ratio of the plain floor round it, radius r; or a fixed "k"), so the prop's shadow decal still darkens it as
      painted; "groups": only where the shell's front surface is of those groups (a gantry's rail GPT painted over);
  {"mode": "copy", "rect": [...], "d": [dx, dy], "under": false}
      a line running on: each hole pixel of the rect takes the painting's pixel k steps of d away (k = 1, 2 ...), the
      first that is not in a hole (a lane line continued straight under a prop: d along the line), scaled by the
      floor's brightness ratio between the two places (the lighting runs on, the marking keeps its paint);
  {"mode": "fill", "rect": [...], "src": [x0, y0, x1, y1], "relight": true}
      plain floor: each hole pixel of the rect from the painting's floor whole tiles away along its row (the floor's
      own period there), only from the "src" rect's non-hole pixels (no markings): GPT's tints and ghost shadows go;
      "relight" scales it by the painting's local floor brightness ratio (off: the bare floor under a lamp's glow);
      "dir": "depth" takes it whole tiles north / south along its own N-S line instead ("prefer": "north" first);
      "src_holes": sources may be hole pixels as restored by the steps before (a kept zone), "only_under": only the
      pixels a prop's solid covers;
  ("keep" with "k": "zone": a painted floor zone (a dark storage bay) kept with its props' shadows divided out by
   its own brightest level round each pixel)
  (copy / fill write hole pixels under a prop's solid only with "under": true: the floor a moved prop shows)
  {"mode": "paint", "poly": [[x, y], ...], "from": [x0, y0, x1, y1]}
      a marking with no visible piece left to copy (its corner under a crate): the median colour of the painting's
      marking pixels in "from", with the paint-out's own grain, inside the polygon.
usage: python tools/hub3d/shell_marks.py
"""
import json, os, shutil, sys
import numpy as np
import cv2
from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import hubcam as C


def lin(a):
    a = a / 255.0
    return np.where(a <= 0.04045, a / 12.92, ((a + 0.055) / 1.055) ** 2.4)


def srgb(l):
    l = np.clip(l, 0, 1)
    return np.where(l <= 0.0031308, l * 12.92, 1.055 * l ** (1 / 2.4) - 0.055) * 255.0


def yellow(T):
    t = T.astype(int)
    return (t[..., 0] > t[..., 2] + 45) & (t[..., 1] > t[..., 2] + 20) & (t[..., 0] > 110)


def prop_cover():
    """Where a prop's solid is in the picture (its own pixels: never a shell marking)."""
    import quads as Q
    import raster
    qs = Q.quads()
    tp = Q.tris(qs, lambda q: q["kind"] == "prop")
    tri, _, _ = raster.rasterize(tp)
    return tri >= 0


_SG = None


def shell_group():
    """The shell group (floor, north, gantry ...) of the front-most shell surface at each pixel ("" none)."""
    global _SG
    if _SG is None:
        import quads as Q
        import raster
        qs = Q.quads()
        ts = Q.tris(qs, lambda q: q["kind"] == "shell")
        tri, _, _ = raster.rasterize(ts)
        g = np.array([q["group"] for q in qs] + [""], object)
        _SG = g[np.where(tri >= 0, ts["face"][np.maximum(tri, 0)], -1)]
    return _SG


def main():
    picture = "--picture" in sys.argv
    if picture:
        # SEAMS IN THE ROOM'S PAINTING ITSELF (opt-in "picture_marks"): the same steps on the picture, from its
        # pre-fix copy ("picture_preseams", made on the first run), into the room's picture; every pixel may be
        # written (no holes), never a prop's (its solid's cover) unless a step says "under"
        steps = C.CFG.get("picture_marks", [])
        pre = os.path.join(C.ROOT, C.CFG.get("picture_preseams", "assets/lounge/orig/%s_preseams.png" % C.ROOM))
        if not os.path.exists(pre):
            shutil.copy(C.PICTURE, pre)
        T = np.asarray(Image.open(pre).convert("RGB"))
        G = T.copy()
        gp = C.PICTURE
        H = np.ones(T.shape[:2], bool)
    else:
        steps = C.CFG.get("marks", [])
        gp = os.path.join(C.SRC, "shell_gpt.png")
        base = os.path.join(C.SRC, "shell_gpt_premarks.png")
        if not os.path.exists(base):
            shutil.copy(gp, base)
        T = np.asarray(Image.open(os.path.join(C.SRC, "target.png")).convert("RGB"))
        G = np.asarray(Image.open(base).convert("RGB")).copy()
        H = np.asarray(Image.open(os.path.join(C.SRC, "shell_holes.png"))) > 0
        import quads as Q
        for _p, gm in Q.glow_regions(H.shape):  # (a glow decal's rect: the bare floor under the light is painted here too)
            H = H | gm
    G0 = G.copy()
    Hh, W = H.shape
    PC = prop_cover()
    if picture and C.CFG.get("picture_marks_cover") == "alpha":
        # (the props' own painted pixels - the built room's prop alpha - not their solids' whole cover: a seam right
        #  beside a plant's pot is fixed up to its outline)
        PC = cv2.dilate((np.asarray(Image.open(os.path.join(C.SRC, "prop_alpha.png"))) > 0).astype(np.uint8),
                        np.ones((3, 3), np.uint8)).astype(bool)
        PC &= ~yellow(T)  # (a lane line the build counted as a plant's pixel - it ran under the pot - is the floor's)
    Y = yellow(T)
    Tl, Gl = lin(T.astype(float)), lin(G0.astype(float))
    lumT, lumG = Tl @ [0.2126, 0.7152, 0.0722], Gl @ [0.2126, 0.7152, 0.0722]
    # the floor's brightness, smoothed over plain pixels (no markings, no props): the lighting at a place (in the
    # picture mode, not inside the steps' rects: that is the seam being fixed)
    plain = ~Y & ~PC
    if picture:
        for st in steps:
            if "rect" in st:
                a, b, c, d = st["rect"]
                plain[b:d, a:c] = False
    ls = float(C.CFG.get("marks_light_sigma", 6.0 if not picture else 14.0))
    num = cv2.GaussianBlur(np.where(plain, lumT, 0).astype(np.float32), (0, 0), ls)
    den = cv2.GaussianBlur(plain.astype(np.float32), (0, 0), ls)
    light = num / np.maximum(den, 1e-4)
    n = {}
    for st in steps:
        x0, y0, x1, y1 = st.get("rect", [0, 0, 0, 0])
        m = st["mode"]
        if m == "keep":
            r = int(st.get("r", 7))
            sel = np.zeros_like(H)
            sel[y0:y1, x0:x1] = True
            sel &= H & ~PC
            if "groups" in st:  # (only where the shell's front surface is one of these groups: a gantry's rail)
                sel &= np.isin(shell_group(), st["groups"])
            mk = sel & (Y if st.get("hue", "yellow") == "yellow" else True)
            if st.get("k") == "zone":
                # a painted floor ZONE the paint-out lost (a dark storage bay under the crate stacks): its own
                # unshadowed level is the brightest of its pixels round each one (the props' shadows only darken)
                box = np.zeros_like(H)
                box[y0:y1, x0:x1] = True
                zl = np.where(box & ~PC, cv2.GaussianBlur(lumT.astype(np.float32), (0, 0), 1.5), 0).astype(np.float32)
                top = cv2.dilate(zl, np.ones((31, 31), np.uint8))
                kz = np.clip(zl / np.maximum(top, 1e-5), 0.25, 1.0)
                ys, xs = np.nonzero(mk)
                G[ys, xs] = np.clip(np.round(srgb(Tl[ys, xs] / kz[ys, xs, None])), 0, 255).astype(np.uint8)
                continue
            if "k" in st:  # (a fixed local shadow: 1 = none; where the floor round it is all marking)
                ys, xs = np.nonzero(mk)
                G[ys, xs] = np.clip(np.round(srgb(Tl[ys, xs] / float(st["k"]))), 0, 255).astype(np.uint8)
                continue
            # the local shadow: painting / paint-out over the plain (non-marking) ring pixels round it
            ratio = np.clip(lumT / np.maximum(lumG, 1e-4), 0.05, 1.0)
            ok = (H & ~PC & ~Y).astype(np.float32)
            rn = cv2.GaussianBlur((ratio * ok).astype(np.float32), (0, 0), r / 2.0)
            rd = cv2.GaussianBlur(ok, (0, 0), r / 2.0)
            k = np.where(rd > 0.05, rn / np.maximum(rd, 1e-4), 1.0)
            ys, xs = np.nonzero(mk)
            G[ys, xs] = np.clip(np.round(srgb(Tl[ys, xs] / k[ys, xs, None])), 0, 255).astype(np.uint8)
        elif m == "copy":
            dx, dy = st["d"]
            under = st.get("under", False)
            cnt = 0
            for y in range(y0, y1):
                for x in range(x0, x1):
                    if not H[y, x] or (PC[y, x] and not under):
                        continue
                    for kk in range(1, int(st.get("max", 600))):
                        xx, yy = int(round(x + kk * dx)), int(round(y + kk * dy))
                        if not (0 <= xx < W and 0 <= yy < Hh):
                            break
                        if not H[yy, xx]:
                            s = light[y, x] / max(light[yy, xx], 1e-4) if st.get("relight", True) else 1.0
                            G[y, x] = np.clip(np.round(srgb(Tl[yy, xx] * np.clip(s, 0.7, 1.4))), 0, 255).astype(np.uint8)
                            cnt += 1
                            break
            n[str(st.get("name", len(n)))] = cnt
            continue
        elif m == "fill":
            sx0, sy0, sx1, sy1 = st["src"]
            okm = np.zeros_like(H)
            okm[sy0:sy1, sx0:sx1] = True
            okm &= ~PC & (shell_group() == "floor")  # (plain floor only: never a post, a wall, a prop)
            if not st.get("with_marks"):  # (with_marks: the painted markings run on too: lane lines continued)
                okm &= ~Y
            if picture:  # (the picture: sources outside the seam's own rect, from the pre-fix picture)
                okm[y0:y1, x0:x1] = False
                Tsrc = T
            elif st.get("src_holes"):  # (sources from the shell as restored so far, holes too: a zone kept above)
                Tsrc = G.copy()
            else:
                okm &= ~H
                Tsrc = T
            tile_m = float(C.CAM.get("tile_m", 1.0))
            if st.get("dir") == "depth":
                # whole floor tiles north (or south) in depth: the point k tiles away along its own N-S seam line
                # (the floor plane's projection: seams and lighting bands run straight on), nearest first
                for y in range(y0, y1):
                    d = C.F * C.H / (y + 0.5 - C.CY)
                    for x in range(x0, x1):
                        if not H[y, x] or (PC[y, x] and not st.get("under", False)) or (st.get("only_under") and not PC[y, x]):
                            continue
                        ks = list(range(1, 30)) + list(range(-1, -30, -1)) if st.get("prefer") == "north" else \
                            [s_ * k_ for k_ in range(1, 30) for s_ in (1, -1)]
                        for kk in ks:
                            yy_ = C.CY + C.F * C.H / (d + kk * tile_m)
                            xx = int(C.CX + (x + 0.5 - C.CX) * (yy_ - C.CY) / (y + 0.5 - C.CY))
                            yy = int(yy_)
                            if 0 <= yy < Hh and 0 <= xx < W and okm[yy, xx]:
                                if st.get("relight"):  # (the lighting at the place, the paint of the source)
                                    s = np.clip(light[y, x] / max(light[yy, xx], 1e-4), 0.7, 1.4)
                                    G[y, x] = np.clip(np.round(srgb(lin(Tsrc[yy, xx].astype(float)) * s)), 0, 255).astype(np.uint8)
                                else:
                                    G[y, x] = Tsrc[yy, xx]
                                break
                continue
            for y in range(y0, y1):
                per = (y + 0.5 - C.CY) / C.H * tile_m
                for x in range(x0, x1):
                    if not H[y, x] or (PC[y, x] and not st.get("under", False)):
                        continue
                    done = False
                    for ddy in [0] + [s_ * d_ for d_ in range(1, 40) for s_ in (-1, 1)]:
                        yy = y + ddy
                        if not (0 <= yy < Hh):
                            continue
                        # (a different row: the same tile phase there, the seams converge to the vanishing point)
                        xc = C.CX + (x + 0.5 - C.CX) * (yy + 0.5 - C.CY) / (y + 0.5 - C.CY) - 0.5
                        pr = (yy + 0.5 - C.CY) / C.H * tile_m
                        for kk in range(0 if ddy else 1, 40):
                            hit = None
                            for s_ in ((kk, -kk) if kk else (0,)):
                                xx = int(round(xc + s_ * pr))
                                if 0 <= xx < W and okm[yy, xx]:
                                    hit = xx
                                    break
                            if hit is not None:
                                s = light[y, x] / max(light[yy, hit], 1e-4) if st.get("relight", True) else 1.0
                                G[y, x] = np.clip(np.round(srgb(Tl[yy, hit] * np.clip(s, 0.7, 1.4))), 0, 255).astype(np.uint8)
                                done = True
                                break
                        if done:
                            break
            continue
        elif m == "paint":
            fx0, fy0, fx1, fy1 = st["from"]
            fm = np.zeros_like(H)
            fm[fy0:fy1, fx0:fx1] = True
            col = np.median(T[fm & Y].astype(float), 0)
            pm = np.zeros(H.shape, np.uint8)
            cv2.fillPoly(pm, [np.round(np.array(st["poly"], float) * 16).astype(np.int32)], 255, shift=4)
            sel = (pm > 0) & H & (~PC | st.get("under", False))
            Gf = G.astype(float)
            grain = Gf - cv2.GaussianBlur(Gf, (0, 0), 2.0)
            v = col[None, :] + 0.6 * grain[sel]
            G[sel] = np.clip(np.round(v), 0, 255).astype(np.uint8)
    Image.fromarray(G).save(gp)
    if picture and C.CFG.get("picture_repairs"):  # (then the accepted GPT seam patches: tools/hub3d/picture_gpt.py)
        import picture_gpt
        picture_gpt.compose()
    ch = (G != G0).any(2)
    print("marks: %d px changed (%d steps)" % (int(ch.sum()), len(steps)), n)


if __name__ == "__main__":
    main()
