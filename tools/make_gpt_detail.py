"""The GPT surface tiles (the Developer 2026-11-09: "do everything that is crude and untextured"): each of GPT's neutral
tiles made exactly seamless, grey and 512 px, for scripts/prop_detail.gd's kinds and shaders/building.gdshaderinc.

  python tools/make_gpt_detail.py

Prints each tile's linear mean (PropDetail.MEAN and the shaders divide by it, so a model keeps its own tone).
Sources: assets/props/src/gpt/ (GPT's originals). Out: assets/props/detail_<kind>.png.
"""
import os

import numpy as np
from PIL import Image

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
SRC = os.path.join(ROOT, "assets", "props", "src", "gpt")
OUT = os.path.join(ROOT, "assets", "props")
TILES = {"vehicle": "detail-vehicle-steel.png", "hull": "detail-ship-hull.png", "aircraft": "detail-aircraft-skin.png",
         "plaster": "town-wall-plaster.png", "blades": "grass-blades-near.png"}
PX = 512
CONTRAST = {"vehicle": 3.0, "hull": 2.6, "aircraft": 1.25, "plaster": 1.0, "blades": 1.0}  # (GPT keeps these tiles quiet: at game distance they read as nothing)
EDGE = 24


def seamless(a):
    for axis in (0, 1):
        b = np.moveaxis(a, axis, 0)
        d = b[0] - b[-1]
        for i in range(EDGE):
            w = 0.5 * (1.0 - i / EDGE) ** 2
            b[i] -= d * w
            b[-1 - i] += d * w
    return a


for kind, name in TILES.items():
    im = Image.open(os.path.join(SRC, name)).convert("L").resize((PX, PX), Image.LANCZOS)
    a = seamless(np.asarray(im).astype(np.float32) / 255.0)
    a = np.clip(a.mean() + (a - a.mean()) * CONTRAST[kind], 0.0, 1.0)
    out = Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8), "L").convert("RGB")
    out.save(os.path.join(OUT, "detail_%s.png" % kind), optimize=True)
    lin = np.where(a <= 0.04045, a / 12.92, ((a + 0.055) / 1.055) ** 2.4)
    print(kind, "mean %.3f raw %.3f" % (lin.mean(), a.mean()))
