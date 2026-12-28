"""Group the seam samples (grid_detect.py) into straight lines by sequential RANSAC.

Horizontal (E-W) lines: y = a + b*x, |b| < 0.02.  Vertical (N-S) lines: x = a + b*y, |b| < 0.12.
Only the room's floor zone is used (the south wall's panel seams etc. are excluded).
"""
import sys, json
import numpy as np
from PIL import Image, ImageDraw

ROOT, OUT = sys.argv[1], sys.argv[2]
S = json.load(open(OUT + "/grid_samples.json"))
rng = np.random.default_rng(1)


# The painted mats (darker panels with their own grid phase): the mess-table mat, the sofa mat, the pool mat.
MATS = [(568, 342, 970, 710), (174, 566, 490, 780), (1045, 398, 1422, 797)]
INCLUDE_MATS = len(sys.argv) > 3 and sys.argv[3] == "mats"


def in_floor(x, y):
    if y < 185 or y > 800:
        return False
    if x < 120 or x > 1425:
        return False
    for x0, y0, x1, y1 in MATS:
        if x0 - 6 <= x <= x1 + 6 and y0 - 6 <= y <= y1 + 6:
            return INCLUDE_MATS
    return not INCLUDE_MATS


def ransac_lines(P, along, maxslope, tol=1.2, min_in=8, min_span=150):
    """P: (n,2) of (t, s): s = a + b t, t is the coordinate along the line."""
    P = P.copy()
    lines = []
    while len(P) > min_in:
        best = None
        for _ in range(4000):
            i, j = rng.choice(len(P), 2, replace=False)
            if abs(P[i, 0] - P[j, 0]) < 60:
                continue
            b = (P[j, 1] - P[i, 1]) / (P[j, 0] - P[i, 0])
            if abs(b) > maxslope:
                continue
            a = P[i, 1] - b * P[i, 0]
            res = np.abs(P[:, 1] - (a + b * P[:, 0]))
            inl = res < tol
            n = inl.sum()
            if best is None or n > best[0]:
                best = (n, inl)
        if best is None or best[0] < min_in:
            break
        inl = best[1]
        for _ in range(3):  # refit, re-gather
            A = np.c_[np.ones(inl.sum()), P[inl, 0]]
            a, b = np.linalg.lstsq(A, P[inl, 1], rcond=None)[0]
            res = np.abs(P[:, 1] - (a + b * P[:, 0]))
            inl = res < tol
        span = np.ptp(P[inl, 0])
        if span >= min_span:
            r = P[inl, 1] - (a + b * P[inl, 0])
            lines.append({"a": float(a), "b": float(b), "n": int(inl.sum()), "rms": float(np.sqrt((r ** 2).mean())),
                          "pts": P[inl].tolist()})
        P = P[~inl]
    return lines


H = np.array([(x, y) for x, y, s in S["h"] if in_floor(x, y)])
V = np.array([(y, x) for x, y, s in S["v"] if in_floor(x, y)])
lh = ransac_lines(H, "x", 0.02)
lv = ransac_lines(V, "y", 0.12)
lh.sort(key=lambda l: l["a"] + l["b"] * 768)
lv.sort(key=lambda l: l["a"] + l["b"] * 500)
json.dump({"h": lh, "v": lv}, open(OUT + "/grid_lines%s.json" % ("_mats" if INCLUDE_MATS else ""), "w"))
print("h lines", len(lh), "v lines", len(lv))
for l in lh:
    print("H y@768=%.1f slope=%.4f n=%d rms=%.2f span=%.0f" % (l["a"] + l["b"] * 768, l["b"], l["n"], l["rms"], np.ptp(np.array(l["pts"])[:, 0])))
for l in lv:
    print("V x@500=%.1f slope=%.4f n=%d rms=%.2f span=%.0f" % (l["a"] + l["b"] * 500, l["b"], l["n"], l["rms"], np.ptp(np.array(l["pts"])[:, 0])))
vis = Image.open(ROOT + "/assets/lounge/hub.png").convert("RGB")
d = ImageDraw.Draw(vis)
for l in lh:
    p = np.array(l["pts"])
    x0, x1 = p[:, 0].min(), p[:, 0].max()
    d.line([(x0, l["a"] + l["b"] * x0), (x1, l["a"] + l["b"] * x1)], fill=(255, 40, 40))
for l in lv:
    p = np.array(l["pts"])
    y0, y1 = p[:, 0].min(), p[:, 0].max()
    d.line([(l["a"] + l["b"] * y0, y0), (l["a"] + l["b"] * y1, y1)], fill=(40, 255, 255))
vis.save(OUT + "/grid_lines%s.png" % ("_mats" if INCLUDE_MATS else ""))
