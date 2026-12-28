"""THE DUSTBOWL's ground tiles (shaders/dust_ground.gdshaderinc; the Developer 2026-11-15: "have you added gpt textures
where relevant" -> "Yes, add them"): GPT's four tiles made exactly seamless, 1024 px, broad lighting drift taken out.

  python tools/make_dustbowl_tiles.py

Sources: assets/terrain/src/ (GPT's originals). Out: assets/terrain/dustbowl_{floor,mud,cliff,rock}.png.
The shader divides each by its own mean (its smallest mip), so a tile adds detail and keeps the ground's own colour.
"""
import os

import numpy as np
from PIL import Image, ImageFilter

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
SRC = os.path.join(ROOT, "assets", "terrain", "src")
OUT = os.path.join(ROOT, "assets", "terrain")
TILES = {
    "dustbowl_floor": "dustbowl-dust-floor-tile.png",       # 4 m: dust, grit, pebbles
    "dustbowl_mud": "dustbowl-cracked-mud-tile.png",        # 6 m: dried mud plates
    "dustbowl_cliff": "dustbowl-sandstone-cliff-tile.png",  # 20 m: bedded sandstone, on the cut faces
    "dustbowl_rock": "dustbowl-mountain-rock-tile.png",     # 12 m: fractured mountain rock
}
PX = 1024
EDGE = 48


def seamless(a):
    for axis in (0, 1):
        b = np.moveaxis(a, axis, 0)
        d = b[0] - b[-1]
        for i in range(EDGE):
            w = 0.5 * (1.0 - i / EDGE) ** 2
            b[i] -= d * w
            b[-1 - i] += d * w
    return a


def flatten(a, r=96):
    """Takes out any broad lighting drift (a blurred copy's deviation from the mean), so the tile repeats evenly."""
    im = Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8))
    big = np.asarray(im.filter(ImageFilter.GaussianBlur(r))).astype(np.float32) / 255.0
    return np.clip(a - (big - big.mean(axis=(0, 1))), 0.0, 1.0)


# The sandstone face blurred (the Developer 2026-11-16: "striations still very thin and visible on the mesas": its thin
# ledges read as fine dashes on every face; blurred, only the broad beds are left) and its contrast eased.
SOFT = {"dustbowl_cliff": (7, 0.7)}


def soft(a, spec):
    """Blurs wrap-around (on a 3x3 tiling, the middle kept, so it stays seamless) and scales the contrast about the mean."""
    r, k = spec
    big = np.tile(a, (3, 3, 1))
    im = Image.fromarray((np.clip(big, 0, 1) * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(r))
    b = np.asarray(im).astype(np.float32)[PX:2 * PX, PX:2 * PX] / 255.0
    m = b.mean(axis=(0, 1))
    return np.clip(m + (b - m) * k, 0.0, 1.0)


for kind, name in TILES.items():
    im = Image.open(os.path.join(SRC, name)).convert("RGB").resize((PX, PX), Image.LANCZOS)
    a = np.asarray(im).astype(np.float32) / 255.0
    a = seamless(flatten(a))
    if kind in SOFT:
        a = soft(a, SOFT[kind])
    Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8), "RGB").save(os.path.join(OUT, kind + ".png"), optimize=True)
    m = a.reshape(-1, 3).mean(axis=0)
    print(kind, "mean rgb %.3f %.3f %.3f" % tuple(m))
