"""assets/terminal/photos/hotaru.jpg from GPT's picture: Kirishima in his own colours (his portrait file is the template
the game recolours: green hair, blue eyes), cropped 2:1, faded as an old print.   python tools/hotaru_photo.py <in.png> <out.jpg>"""
import sys

import numpy as np
from PIL import Image

im = Image.open(sys.argv[1]).convert("RGB")
a = np.asarray(im).astype(np.float32) / 255
hsv = np.asarray(im.convert("HSV")).astype(np.float32) / 255
H, Sa, V = hsv[..., 0] * 360, hsv[..., 1], hsv[..., 2]
yy, xx = np.mgrid[0:a.shape[0], 0:a.shape[1]]
box = (xx > 205) & (xx < 415) & (yy > 490) & (yy < 725)
excess = a[..., 1] - np.maximum(a[..., 0], a[..., 2])  # (how green)
w = np.clip((excess - 0.004) / 0.025, 0, 1) * box
teal = np.clip((a[..., 1] - a[..., 0] - 0.03) / 0.05, 0, 1) * box * (H > 85) * (H < 185)
w = np.maximum(w, teal)[..., None]
k = (V / 0.31)[..., None]
new = np.clip(np.array([0x3A, 0x2B, 0x22]) / 255 * (0.25 + 0.75 * k) + np.clip(k - 1.35, 0, 1) * np.array([0.16, 0.12, 0.10]), 0, 1)
a = a * (1 - w) + new * w
eye = (xx > 265) & (xx < 375) & (yy > 635) & (yy < 672) & (H > 180) & (H < 250) & (Sa > 0.35)
a[eye] = np.clip(np.array([0x8A, 0x5A, 0x32]) / 255 * (0.25 + V[eye][:, None]), 0, 1)
a = a[14:782]  # 1536 x 768
grey = a.mean(axis=2, keepdims=True)
a = grey + (a - grey) * 0.82  # an old print: paler, warmer, a little grain
a = 0.055 + a * np.array([0.93, 0.905, 0.86])
a += np.random.default_rng(4).normal(0, 0.014, a.shape[:2])[..., None]
Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8)).resize((1280, 640), Image.LANCZOS).save(sys.argv[2], quality=88)
