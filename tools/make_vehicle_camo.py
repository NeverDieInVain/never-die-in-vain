"""The army vehicles' camouflage paint (the Developer 2026-11-20: "too brown, try a more camo"): GPT's JGSDF two-tone
tile (assets/allies/src/gpt/jgsdf-vehicle-camo.png) kept for its patch shapes and paint grain, its brown cut back to
BROWN_SHARE of the area and recoloured to tools/blender/army_vehicles.py's OLIVE / BROWN, so the hull keeps the colours
it had. Seamless (blurs wrap). shaders/ally_vehicle.gdshader projects it on the faces whose UV2.y is 1.

  python tools/make_vehicle_camo.py        -> assets/allies/vehicle_camo.png (512 px, ~6 m a tile)
"""
import os

import numpy as np
from PIL import Image

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
SRC = os.path.join(ROOT, "assets", "allies", "src", "gpt", "jgsdf-vehicle-camo.png")
OUT = os.path.join(ROOT, "assets", "allies", "vehicle_camo.png")
PX = 512
BROWN_SHARE = 0.33
OLIVE = np.array([0.33, 0.36, 0.22]) * 255
BROWN = np.array([0.27, 0.22, 0.145]) * 255


def wrap_blur(a, r):
    """A Gaussian blur that wraps (np.roll), so the tile stays seamless."""
    k = int(r * 3) + 1
    w = np.exp(-0.5 * (np.arange(-k, k + 1) / r) ** 2)
    w /= w.sum()
    for axis in (0, 1):
        a = sum(wi * np.roll(a, i - k, axis) for i, wi in enumerate(w))
    return a


src = np.asarray(Image.open(SRC).convert("RGB").resize((PX, PX), Image.LANCZOS)).astype(np.float32)
greenness = src[..., 1] - src[..., 0]  # (olive: green over red; brown: red over green)
g = wrap_blur(greenness, 3.0)
cut = np.percentile(g, BROWN_SHARE * 100)
m = np.clip((cut - g) / 2.5 + 0.5, 0, 1)  # brown amount, a few px of feathered edge
m = wrap_blur(m, 1.2)
lum = src.mean(2)
# GPT's paint grain, dust and scuffs, colour-free: luminance over what its own olive / brown would give (its own split,
# so its lighter feathered patch edges don't come through as outlines), the finest detail only, kept gentle.
m0 = np.clip((np.median(g) - g) / 2.5 + 0.5, 0, 1)
ol, br = lum[m0 < 0.2].mean(), lum[m0 > 0.8].mean()
pred = wrap_blur(ol * (1 - m0) + br * m0, 1.5)
grain = lum / pred - 1.0
grain = np.clip(grain - wrap_blur(grain, 4.0), -0.12, 0.12)
col = OLIVE * (1 - m[..., None]) + BROWN * m[..., None]
col = col * (1.0 + grain[..., None])
Image.fromarray(np.clip(col, 0, 255).astype(np.uint8), "RGB").save(OUT)
print("CAMO wrote", OUT, "brown %.0f%%" % (100 * (m > 0.5).mean()))
