"""The Kagerou's surface textures (the Developer 2026-10-15: "a simple GPT texture for the different areas",
"highly optimised"): three GPT-painted greyscale material tiles packed into ONE small texture, one per
channel, for the armour shader (surf_tex):
  R  painted armour (the white and navy plates)
  G  bare metal (the frame: brushed, horizontal grain)
  B  the dark composite (intakes, vents)
Each is resized to SIZE, made seamless (a half-tile offset copy cross-faded over the middle, so every edge
wraps), centred on 50% grey and scaled to its own contrast (CONTRAST: the shader multiplies them over the
paint, so 0.5 changes nothing). Sources: assets/tsf/k89/src/k89-tex-*.png (GPT, 2026-10-15).

Run (plain Python, PIL + numpy): python tools/k89_surface_tex.py
Out: assets/tsf/k89/k89_surface.png (SIZE x SIZE RGB; Godot: mipmapped, VRAM-compressed)
"""
import os

import numpy as np
from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, "assets", "tsf", "k89", "src")
OUT = os.path.join(ROOT, "assets", "tsf", "k89", "k89_surface.png")
SIZE = 512
CHANNELS = [("k89-tex-paint.png", 0.09), ("k89-tex-metal.png", 0.16), ("k89-tex-composite.png", 0.08)]  # (file, the std dev kept)


def seamless(a):
    """Cross-fade the tile with itself shifted half a tile: the edges then come from the shifted copy's
    middle, which wraps by construction."""
    n = a.shape[0]
    b = np.roll(np.roll(a, n // 2, 0), n // 2, 1)
    t = np.abs(np.linspace(-1.0, 1.0, n))
    w = np.clip((np.maximum.outer(t, t) - 0.55) / 0.4, 0.0, 1.0)  # (0 in the middle .. 1 at the edges)
    w = w * w * (3.0 - 2.0 * w)
    return a * (1.0 - w) + b * w


chans = []
for name, std in CHANNELS:
    im = Image.open(os.path.join(SRC, name)).convert("L").resize((SIZE, SIZE), Image.LANCZOS)
    a = seamless(np.asarray(im).astype(np.float64) / 255.0)
    a = (a - a.mean()) / max(a.std(), 1e-6) * std + 0.5
    chans.append(np.clip(a, 0.0, 1.0))
    print("K89 SURFACE %-24s std %.3f -> %.3f" % (name, np.asarray(im).std() / 255.0, std))
Image.fromarray((np.dstack(chans) * 255.0 + 0.5).astype(np.uint8), "RGB").save(OUT)
print("K89 SURFACE: %s (%d px)" % (OUT, SIZE))
