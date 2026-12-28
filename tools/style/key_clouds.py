"""Key GPT's painted cloud sheet (4 x 2 clouds on #00FF00) into assets/sky/painterly_clouds.png:
alpha from how far a pixel leans green over red and blue (the clouds hold none), the soft edges
un-mixed from the green, the clear pixels given the nearest cloud colour (no green fringe in the
mips). python tools/style/key_clouds.py SRC.png [OUT.png]"""
import sys
import numpy as np
from PIL import Image
from scipy import ndimage
src = sys.argv[1]
out = sys.argv[2] if len(sys.argv) > 2 else "assets/sky/painterly_clouds.png"
a = np.asarray(Image.open(src).convert("RGB")).astype(np.float32)
r, g, b = a[..., 0], a[..., 1], a[..., 2]
ge = g - np.maximum(r, b)  # (the green's lean: 255 on the backdrop, <= 0 in a cloud)
alpha = 1.0 - np.clip((ge - 6.0) / 200.0, 0.0, 1.0)
# un-mix the edges: c = alpha * cloud + (1 - alpha) * green -> cloud = (c - (1 - alpha) * G) / alpha
G = np.array([0.0, 255.0, 0.0])
k = np.clip(alpha, 0.2, 1.0)[..., None]
cl = np.clip((a - (1.0 - k) * G) / k, 0, 255)
cl[..., 1] = np.minimum(cl[..., 1], np.maximum(cl[..., 0], cl[..., 2]))  # (no green left in it)
# (a soft margin inside each cell's border: no cloud ends on a straight cut where its card ends)
H, W = alpha.shape[0] // 2, alpha.shape[1] // 4
yy, xx = np.mgrid[0:alpha.shape[0], 0:alpha.shape[1]]
ex = np.minimum(xx % W, W - 1 - xx % W) / (W * 0.06)
ey = np.minimum(yy % H, H - 1 - yy % H) / (H * 0.06)
alpha = alpha * np.clip(np.minimum(ex, ey), 0.0, 1.0)
core = alpha > 0.9
idx = ndimage.distance_transform_edt(~core, return_distances=False, return_indices=True)
fill = cl[idx[0], idx[1]]
rgb = np.where((alpha > 0.9)[..., None], cl, fill)
Image.fromarray(np.dstack([rgb.astype(np.uint8), (alpha * 255).astype(np.uint8)]), "RGBA").save(out)
print(out)
