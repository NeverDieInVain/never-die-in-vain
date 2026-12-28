"""Detect the hub floor's tile-grid seams as lines.

Seam response r = blur(gray) - gray (dark lines positive). In small windows the response is averaged along
the expected line direction and peaks are taken as seam samples; samples are then grouped into lines
(nearly horizontal: y = a + b x;  nearly vertical: x = a + b y) by a greedy Hough-style clustering and each
line is fitted robustly. Output: json of lines with their samples, and a debug overlay.
"""
import sys, json
import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage as ndi
from scipy.signal import find_peaks

ROOT, OUT = sys.argv[1], sys.argv[2]
im = np.asarray(Image.open(ROOT + "/assets/lounge/hub.png").convert("RGB")).astype(float)
H, W = im.shape[:2]
g = im @ [0.299, 0.587, 0.114]
r = ndi.gaussian_filter(g, 2.5) - g
R, G, B = im[..., 0], im[..., 1], im[..., 2]
yellow = (R - B) > 45
sat = im.max(-1) - im.min(-1)
# "plain floor": low local variance of the smoothed image, not yellow, mid grey
sm = ndi.gaussian_filter(g, 4)
var = ndi.gaussian_filter((g - sm) ** 2, 6)
floorish = (~yellow) & (sat < 40) & (g > 70) & (g < 175)
floorish = ndi.binary_opening(floorish, iterations=1)
np.save(OUT + "/floorish.npy", floorish)

WIN = 36
samples_h, samples_v = [], []
# horizontal seams: windows spanning x, profile along y
for x0 in range(0, W - WIN, WIN // 2):
    for y0 in range(0, H - 120, 60):
        sub = r[y0:y0 + 120, x0:x0 + WIN]
        m = floorish[y0:y0 + 120, x0:x0 + WIN]
        if m.mean() < 0.80:
            continue
        prof = (sub * m).sum(1) / np.maximum(m.sum(1), 1)
        pk, pr = find_peaks(prof, height=2.0, distance=12, prominence=2.0)
        for p in pk:
            if 3 < p < 117:
                # sub-pixel parabola
                a, b, c = prof[p - 1], prof[p], prof[p + 1]
                d = 0.5 * (a - c) / (a - 2 * b + c) if (a - 2 * b + c) != 0 else 0
                samples_h.append((x0 + WIN / 2, y0 + p + d, float(prof[p])))
for y0 in range(0, H - WIN, WIN // 2):
    for x0 in range(0, W - 120, 60):
        sub = r[y0:y0 + WIN, x0:x0 + 120]
        m = floorish[y0:y0 + WIN, x0:x0 + 120]
        if m.mean() < 0.80:
            continue
        prof = (sub * m).sum(0) / np.maximum(m.sum(0), 1)
        pk, pr = find_peaks(prof, height=2.0, distance=12, prominence=2.0)
        for p in pk:
            if 3 < p < 117:
                a, b, c = prof[p - 1], prof[p], prof[p + 1]
                d = 0.5 * (a - c) / (a - 2 * b + c) if (a - 2 * b + c) != 0 else 0
                samples_v.append((x0 + p + d, y0 + WIN / 2, float(prof[p])))
# dedupe (windows overlap): round
def dedupe(s, k):
    seen = {}
    for p in s:
        key = (round(p[0] / 3), round(p[1] / 3))
        if key not in seen or seen[key][2] < p[2]:
            seen[key] = p
    return list(seen.values())
samples_h = dedupe(samples_h, 0)
samples_v = dedupe(samples_v, 1)
json.dump({"h": samples_h, "v": samples_v}, open(OUT + "/grid_samples.json", "w"))
vis = Image.open(ROOT + "/assets/lounge/hub.png").convert("RGB")
d = ImageDraw.Draw(vis)
for x, y, s in samples_h:
    d.line([(x - 8, y), (x + 8, y)], fill=(255, 0, 0))
for x, y, s in samples_v:
    d.line([(x, y - 8), (x, y + 8)], fill=(0, 255, 255))
vis.save(OUT + "/grid_samples.png")
print(len(samples_h), len(samples_v))
