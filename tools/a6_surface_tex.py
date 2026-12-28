"""The A-6 Intruder's surface tile (the Developer 2026-11-07: "can you give it proper GPT mech scale textures?", "like with the a10"; as
tools/a10_surface_tex.py). GPT's seamless neutral tiles in assets/units/a6/src/ packed into a6_surface.png for shaders/a6_armour.gdshader,
multiplied over the livery's colour: R the armour's weathered sea paint (a tile per 8 m), G the frame's worked steel (a tile per 3 m).
Each is made to wrap if it doesn't already (a half-tile offset copy cross-faded in) and printed with its edge mismatch.
Run (PIL + numpy): python tools/a6_surface_tex.py
"""
import os

import numpy as np
from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, "assets", "units", "a6", "src")
OUT = os.path.join(ROOT, "assets", "units", "a6", "a6_surface.png")
SIZE = 1024
CHANNELS = [("a6-tile-armour.png", 0.2), ("a6-tile-frame.png", 0.24)]  # (file, the contrast it's set to about a mean of 0.5)


def seam(a):
    """How far the opposite edges are apart, against the tile's own neighbouring rows (near 1: it wraps as well as it runs)."""
    inner = (np.abs(a[1] - a[0]).mean() + np.abs(a[:, 1] - a[:, 0]).mean()) * 0.5
    edge = (np.abs(a[-1] - a[0]).mean() + np.abs(a[:, -1] - a[:, 0]).mean()) * 0.5
    return edge / max(inner, 1e-6)


def seamless(a):
    n = a.shape[0]
    b = np.roll(np.roll(a, n // 2, 0), n // 2, 1)
    t = np.abs(np.linspace(-1.0, 1.0, n))
    w = np.clip((np.maximum.outer(t, t) - 0.7) / 0.28, 0.0, 1.0)
    w = w * w * (3.0 - 2.0 * w)
    return a * (1.0 - w) + b * w


chans = []
for name, std in CHANNELS:
    a = np.asarray(Image.open(os.path.join(SRC, name)).convert("L").resize((SIZE, SIZE), Image.LANCZOS)).astype(np.float64) / 255.0
    s = seam(a)
    print("A6 SURFACE %-24s edge mismatch %.2f %s" % (name, s, "(cross-faded)" if s > 1.5 else ""))
    if s > 1.5:
        a = seamless(a)
    a = (a - a.mean()) / max(a.std(), 1e-6) * std + 0.5
    chans.append(np.clip(a, 0.0, 1.0))
chans.append(np.full((SIZE, SIZE), 0.5))
Image.fromarray((np.dstack(chans) * 255.0 + 0.5).astype(np.uint8), "RGB").save(OUT)
print("A6 SURFACE done")
