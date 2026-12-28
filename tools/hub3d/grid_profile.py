"""Rectified seam profiles: N-S seams through a candidate north vanishing point are collapsed onto u (their x at
y = 500), E-W seams onto y. Prints the peak positions per band so the grid's regularity can be judged."""
import sys, json
import numpy as np
from PIL import Image
from scipy import ndimage as ndi
from scipy.signal import find_peaks

ROOT, OUT = sys.argv[1], sys.argv[2]
XV, YV = float(sys.argv[3]), float(sys.argv[4])
im = np.asarray(Image.open(ROOT + "/assets/lounge/hub.png").convert("RGB")).astype(float)
H, W = im.shape[:2]
g = im @ [0.299, 0.587, 0.114]
r = ndi.gaussian_filter(g, 2.0) - g
R, B = im[..., 0], im[..., 2]
sat = im.max(-1) - im.min(-1)
plain = ((R - B) < 45) & (sat < 40) & (g > 70) & (g < 175)
plain = ndi.binary_erosion(plain, iterations=1)
yy, xx = np.mgrid[0:H, 0:W].astype(float)
u = XV + (xx - XV) * (500 - YV) / (yy - YV)


def prof(mask, coord, lo, hi, step=0.25):
    m = mask & (coord >= lo) & (coord < hi)
    bins = np.arange(lo, hi + step, step)
    s, _ = np.histogram(coord[m], bins, weights=r[m])
    n, _ = np.histogram(coord[m], bins)
    p = s / np.maximum(n, 1)
    p = ndi.gaussian_filter1d(p, 2)
    pk, _ = find_peaks(p, distance=int(20 / step), prominence=1.0)
    return bins[pk] + step / 2, p[pk]


region = (yy > 185) & (yy < 800) & (xx > 120) & (xx < 1425)
bands = [(185, 340), (340, 560), (560, 800)]
print("N-S seams, u at y=500, per y band")
for y0, y1 in bands:
    pk, h = prof(plain & region & (yy >= y0) & (yy < y1), u, 100, 1450)
    print(y0, y1, " ".join("%.1f" % p for p in pk))
print("E-W seams, y, per x band")
for x0, x1 in [(120, 560), (560, 980), (980, 1425)]:
    pk, h = prof(plain & region & (xx >= x0) & (xx < x1), yy, 180, 800)
    print(x0, x1, " ".join("%.1f" % p for p in pk))
