"""Debug: warp hub.png so N-S floor lines through (XV, YV) become vertical; draw a ruler every 10 px of u."""
import sys
import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage as ndi

ROOT, OUT, XV, YV = sys.argv[1], sys.argv[2], float(sys.argv[3]), float(sys.argv[4])
x0, y0, x1, y1, sc = [int(v) for v in sys.argv[5:10]]
im = np.asarray(Image.open(ROOT + "/assets/lounge/hub.png").convert("RGB")).astype(float)
yy, uu = np.mgrid[y0:y1, x0:x1].astype(float)
xx = XV + (uu - XV) * (yy - YV) / (500 - YV)
out = np.stack([ndi.map_coordinates(im[..., c], [yy, xx], order=1) for c in range(3)], -1)
img = Image.fromarray(out.clip(0, 255).astype(np.uint8)).resize(((x1 - x0) * sc, (y1 - y0) * sc), Image.NEAREST)
d = ImageDraw.Draw(img)
for u in range((x0 // 10) * 10, x1, 10):
    X = (u - x0) * sc
    d.line([(X, 0), (X, 12 if u % 50 else 30)], fill=(255, 0, 0) if u % 50 == 0 else (255, 255, 0))
    if u % 50 == 0:
        d.text((X + 2, 30), str(u), fill=(255, 0, 0))
for y in range((y0 // 10) * 10, y1, 10):
    Y = (y - y0) * sc
    d.line([(0, Y), (12 if y % 50 else 30, Y)], fill=(255, 0, 0) if y % 50 == 0 else (255, 255, 0))
    if y % 50 == 0:
        d.text((32, Y + 2), str(y), fill=(255, 0, 0))
img.save(OUT)
