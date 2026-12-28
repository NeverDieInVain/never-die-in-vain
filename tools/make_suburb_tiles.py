"""THE CITY PLANNER's suburb ground tiles (shaders/city_plot.gdshader; the Developer 2026-11-19: "looks very low quality and
untextured" of the procedural first go): GPT's four painterly tiles (tools/gpt-room/art.mjs, the painterly swatches as the
style reference) made exactly seamless, 1024 px, broad lighting drift taken out.

  python tools/make_suburb_tiles.py

Source: assets/terrain/src/suburb-lawn-tile.png. Out: assets/terrain/suburb_lawn.png: a mown garden lawn (~4 m a tile;
sampled at two scales); suburb_drive.png: a house drive's broom-finished poured concrete (~2 m a tile, its brush lines along x:
shaders/city_drive.gdshader lays them across the drive). (The field tiles, veg/rice/till, mothballed 2026-11-19: "you dont have farm ground in a city".)
"""
import os

import numpy as np
from PIL import Image, ImageFilter

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
SRC = os.path.join(ROOT, "assets", "terrain", "src")
OUT = os.path.join(ROOT, "assets", "terrain")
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


def flatten(a, r=128):
    im = Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8))
    big = np.asarray(im.filter(ImageFilter.GaussianBlur(r))).astype(np.float32) / 255.0
    return np.clip(a - (big - big.mean(axis=(0, 1))), 0.0, 1.0)


for k in ("lawn", "drive"):
    im = Image.open(os.path.join(SRC, "suburb-%s-tile.png" % k)).convert("RGB").resize((PX, PX), Image.LANCZOS)
    a = seamless(flatten(np.asarray(im).astype(np.float32) / 255.0))
    Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8), "RGB").save(os.path.join(OUT, "suburb_%s.png" % k), optimize=True)
    print("suburb_%s" % k, "mean rgb %.3f %.3f %.3f" % tuple(a.reshape(-1, 3).mean(axis=0)))
