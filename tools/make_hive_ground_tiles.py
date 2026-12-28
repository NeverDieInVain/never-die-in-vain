"""BEACHHEAD's slate ground tiles (shaders/hive_ground.gdshaderinc hive_slate; the Developer 2026-11-15: "can you add gpt
proper scale textures where required"): GPT's two top-down tiles, made exactly seamless, 1024 px, colour kept.

  python tools/make_hive_ground_tiles.py

Sources: assets/terrain/src/ (GPT's originals). Out: assets/terrain/hive_slate.png (8 m a tile), hive_dust.png (3 m).
Prints each tile's mean (display terms): the shader divides by it, so a tile adds detail and keeps the ground's own tone.
"""
import os

import numpy as np
from PIL import Image

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
SRC = os.path.join(ROOT, "assets", "terrain", "src")
OUT = os.path.join(ROOT, "assets", "terrain")
TILES = {"hive_slate": "hive-slate-ground-tile.png", "hive_dust": "hive-dust-gravel-tile.png"}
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
    from PIL import ImageFilter
    big = np.asarray(im.filter(ImageFilter.GaussianBlur(r))).astype(np.float32) / 255.0
    return np.clip(a - (big - big.mean(axis=(0, 1))), 0.0, 1.0)


for kind, name in TILES.items():
    im = Image.open(os.path.join(SRC, name)).convert("RGB").resize((PX, PX), Image.LANCZOS)
    a = np.asarray(im).astype(np.float32) / 255.0
    a = seamless(flatten(a))
    Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8), "RGB").save(os.path.join(OUT, kind + ".png"), optimize=True)
    m = a.reshape(-1, 3).mean(axis=0)
    print(kind, "mean rgb %.3f %.3f %.3f" % tuple(m))
