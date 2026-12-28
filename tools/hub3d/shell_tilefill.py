"""Shell paint-out from the room's OWN pixels (no GPT): for holes where GPT invents structures (a long row of props
along a wall: the QUARTERS' south wall gave ramps and steps in every take). Configured per room in
tools/hub3d/rooms/<room>.json "tilefill": a list of regions

  {"rect": [x0, y0, x1, y1], "mode": "tile", "lanes": [[x0, y0, x1, y1], ...]}
      floor: each hole pixel takes the pixel a whole number of floor tiles along its own row (a row of the floor is one
      depth, so the tiles' period there is the same along it: (y - cy) / H px per metre, times tile_m), the nearest
      such pixel that is not in a hole; a pixel in a painted lane (a "lanes" rect) only takes lane pixels, and the floor
      only floor, so the lane lines run straight on; optional "src": [xa, xb], the columns sources may come from;
  {"rect": [...], "mode": "row", "src": [xa, xb]}
      a horizontally uniform band (a wall's cap and face seen front-on): each hole pixel's row is copied from the same
      row's clean span xa..xb, ping-ponged so no seam repeats at a fixed step;
  {"rect": [...], "mode": "shift", "d": [dx, dy], "left_of": [[x, y], [x, y]], "from"?: "gpt"}
      a leaning wall face: each hole pixel from k steps of d away on the face's side of the line; "from": "gpt" copies
      the current paint-out from outside the rect instead (a band GPT drew wrong).

Only hole pixels (src/shell_holes.png) inside the rects are written, into src/shell_gpt.png (the paint-out shadows.py
reads); shadows.py then Poisson-blends them like GPT's paint, so the edges are seamless. The windows these rects
cover are marked done ("tilefill") in src/shell_gpt_report.json.
usage: python tools/hub3d/shell_tilefill.py
"""
import json, os, sys
import numpy as np
import cv2
from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import hubcam as C


def main():
    gp = os.path.join(C.SRC, "shell_gpt.png")
    T = np.asarray(Image.open(os.path.join(C.SRC, "target.png")).convert("RGB"))
    G = np.asarray(Image.open(gp).convert("RGB")).copy() if os.path.exists(gp) else T.copy()
    H = np.asarray(Image.open(os.path.join(C.SRC, "shell_holes.png"))) > 0
    Hh, W = H.shape
    tile_m = float(C.CAM.get("tile_m", 1.0))
    n = 0
    for reg in C.CFG.get("tilefill", []):
        x0, y0, x1, y1 = reg["rect"]
        lanes = np.zeros_like(H)
        for a, b, c, d in reg.get("lanes", []):
            lanes[b:d, a:c] = True
        for y in range(y0, y1):
            xs = [x for x in range(x0, x1) if H[y, x]]
            if not xs:
                continue
            if reg["mode"] == "room":
                # another room's clean shell, pixel for pixel (a bedroom variant: the same painted room as its family's
                # first, other furniture)
                if "room_img" not in reg:
                    reg["room_img"] = np.asarray(Image.open(os.path.join(C.ROOT, "assets", "lounge", "rooms3d", reg["src"], "src", "shell.png")).convert("RGB"))
                for x in xs:
                    G[y, x] = reg["room_img"][y, x]
                    n += 1
                continue
            if reg["mode"] == "vfill":
                # a plain wall band GPT drew wrong: per column, the paint-out's colour blended linearly from the row
                # above the rect to the row below it (the lighting's vertical fall-off; the vertical panel seams run
                # on), with the fine texture (high-pass) of the rows above the rect, mirrored
                if y == y0 or "vf_top" not in reg:
                    Gf = G.astype(float)
                    hp = Gf - cv2.GaussianBlur(Gf, (0, 0), 3.0)
                    hp[np.abs(hp).max(2) > 18] = 0  # (no lamp or trim edges: just the wall's grain)
                    reg["vf_tex"] = hp[y0 - (y1 - y0):y0][::-1]  # (the rows above, mirrored: no repeat)
                    reg["vf_top"], reg["vf_bot"] = Gf[y0 - 1].copy(), Gf[y1].copy()
                t = (y - y0 + 1) / float(y1 - y0 + 1)
                for x in xs:
                    v = reg["vf_top"][x] * (1 - t) + reg["vf_bot"][x] * t + reg["vf_tex"][y - y0, x] * 0.8
                    G[y, x] = np.clip(np.round(v), 0, 255).astype(np.uint8)
                    n += 1
                continue
            if reg["mode"] == "shift":
                # a wall face: copied from k steps of "d" (dx, dy) away (along the face's own lean), only pixels on the
                # wall's side of the "left_of" line (its foot) and from there
                (ax_, ay_), (bx_, by_) = reg["left_of"]

                def side(px, py):
                    return (bx_ - ax_) * (py - ay_) - (by_ - ay_) * (px - ax_) > 0
                dx, dy = reg["d"]
                for x in xs:
                    if not side(x + 0.5, y + 0.5):
                        continue
                    gpt = reg.get("from") == "gpt"  # (copy the paint-out itself, from outside the rect: a band GPT
                    for k in range(1, 30):              #  drew wrong inside its own hole, rebuilt from its rows above)
                        xx, yy = int(round(x + k * dx)), int(round(y + k * dy))
                        if not (0 <= xx < W and 0 <= yy < Hh) or not side(xx + 0.5, yy + 0.5):
                            continue
                        if gpt and not (x0 <= xx < x1 and y0 <= yy < y1):
                            G[y, x] = G[yy, xx]
                            n += 1
                            break
                        if not gpt and not H[yy, xx]:
                            G[y, x] = T[yy, xx]
                            n += 1
                            break
                continue
            if reg["mode"] == "vtile":
                # whole tile rows up (or down) the floor, along the north-south seams (which run to the vanishing
                # point (cx, cy)): the seams run straight on into the hole. rows: the painted east-west seams' rows
                rows = reg["rows"]
                j = max(i for i in range(len(rows)) if rows[i] <= y) if y >= rows[0] else None
                if j is None:
                    continue
                t = (y + 0.5 - rows[j]) / (rows[j + 1] - rows[j]) if j + 1 < len(rows) else None
                for x in xs:
                    if lanes[y, x]:
                        continue
                    for k in list(range(1, j + 1)) + [-1, -2]:
                        jj = j - k
                        if jj < 0 or jj + 1 >= len(rows):
                            continue
                        ys = rows[jj] + (t if t is not None else (y + 0.5 - rows[j]) / (rows[j] - rows[j - 1])) * (rows[jj + 1] - rows[jj])
                        yy = int(ys)
                        xx = int(round(C.CX + (x + 0.5 - C.CX) * (ys - C.CY) / (y + 0.5 - C.CY) - 0.5))
                        if 0 <= yy < Hh and 0 <= xx < W and not H[yy, xx] and not lanes[yy, xx]:
                            G[y, x] = T[yy, xx]
                            n += 1
                            break
                # lane pixels: the lane's own pixels on the same row (ping-pong)
                for a, b, c, d in reg.get("lanes", []):
                    if not (b <= y < d):
                        continue
                    src = [x for x in range(a, c) if not H[y, x]]
                    hx = [x for x in xs if a <= x < c]
                    if not (hx and src):
                        continue
                    # (the lane's few pixels next to the hole, their median: a flat painted line runs straight on)
                    near = sorted(src, key=lambda x: min(abs(x - hx[0]), abs(x - hx[-1])))[:5]
                    col = np.median(T[y, near].astype(float), 0)
                    for x in hx:
                        G[y, x] = np.round(col).astype(np.uint8)
                        n += 1
                continue
            if reg["mode"] == "row":
                xa, xb = reg["src"]
                src = [x for x in range(xa, xb) if not H[y, x]]
                seq = src + src[::-1]
                for k, x in enumerate(xs):
                    G[y, x] = T[y, seq[k % len(seq)]]
                    n += 1
                continue
            per = (y + 0.5 - C.CY) / C.H * tile_m
            sa, sb = reg.get("src", [0, W])
            for x in xs:
                # the nearest whole-tile shift along the row; where the row has no such pixel (a lane row the props
                # cover end to end) the nearest row that has one
                done = False
                for dy in [0] + [s_ * d_ for d_ in range(1, 25) for s_ in (-1, 1)]:
                    yy = y + dy
                    for k in range(1, 60):
                        hit = None
                        for s_ in (k, -k):
                            xx = int(round(x + s_ * per))
                            if sa <= xx < sb and not H[yy, xx] and lanes[yy, xx] == lanes[y, x]:
                                hit = xx
                                break
                        if hit is not None:
                            G[y, x] = T[yy, hit]
                            n += 1
                            done = True
                            break
                    if done:
                        break
    Image.fromarray(G).save(gp)
    # the windows wholly inside the regions are done
    rep_p = os.path.join(C.SRC, "shell_gpt_report.json")
    rep = json.load(open(rep_p)) if os.path.exists(rep_p) else {}
    wins = json.load(open(os.path.join(C.SRC, "shell_gpt", "windows.json")))
    for i, w in enumerate(wins):
        hm = np.asarray(Image.open(os.path.join(C.SRC, "shell_gpt", "w%02d_holes.png" % i))) > 0
        ys, xs_ = np.nonzero(hm)
        if not len(ys):
            continue
        ys, xs_ = ys + w["y"], xs_ + w["x"]
        inside = np.zeros(len(ys), bool)
        for reg in C.CFG.get("tilefill", []):
            a, b, c, d = reg["rect"]
            inside |= (xs_ >= a) & (xs_ < c) & (ys >= b) & (ys < d)
        if inside.all():
            rep["w%02d" % i] = {"accepted": True, "tilefill": True}
    json.dump(rep, open(rep_p, "w"), indent=1)
    print("tile / row fill:", n, "px")


if __name__ == "__main__":
    main()
