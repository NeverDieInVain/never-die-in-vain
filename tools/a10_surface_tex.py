"""The A-10's surface textures (the Developer 2026-11-07: "get gpt to do some seamless / borderless textures for the gun parts, the
black/darkblue metal parts of the frame, and the white composite armor pieces"). GPT's tiles in assets/tsf/a10/src/:
  a10_surface.png, for the armour shader (surf_tex; how tools/k89_surface_tex.py packs the Kagerou's), multiplied over the paint so a
  livery still colours it: R the white composite armour, G the frame's metal, B the dark composite (the Kagerou's tile, intakes and vents).
  a10_gunmetal.png, the gun tile in its own colours, for shaders/a10_barrel.gdshader.
Each is made to wrap if it doesn't already (a half-tile offset copy cross-faded in) and printed with its edge mismatch.
Run (PIL + numpy): python tools/a10_surface_tex.py
"""
import os

import numpy as np
from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, "assets", "tsf", "a10", "src")
OUT = os.path.join(ROOT, "assets", "tsf", "a10")
SIZE = 1024
CHANNELS = [("a10-tile-white-composite.png", 0.09), ("a10-tile-frame-metal.png", 0.3), (os.path.join("..", "..", "k89", "src", "k89-tex-composite.png"), 0.08)]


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
    if a.ndim == 3:
        w = w[:, :, None]
    return a * (1.0 - w) + b * w


def wrap(a, name):
    s = seam(a)
    print("A10 SURFACE %-40s edge mismatch %.2f %s" % (name, s, "(cross-faded)" if s > 1.5 else ""))
    return seamless(a) if s > 1.5 else a


chans = []
for name, std in CHANNELS:
    im = Image.open(os.path.join(SRC, name)).convert("L").resize((SIZE, SIZE), Image.LANCZOS)
    a = wrap(np.asarray(im).astype(np.float64) / 255.0, name)
    a = (a - a.mean()) / max(a.std(), 1e-6) * std + 0.5
    chans.append(np.clip(a, 0.0, 1.0))
Image.fromarray((np.dstack(chans) * 255.0 + 0.5).astype(np.uint8), "RGB").save(os.path.join(OUT, "a10_surface.png"))

g = np.asarray(Image.open(os.path.join(SRC, "a10-tile-gunmetal.png")).convert("RGB").resize((SIZE, SIZE), Image.LANCZOS)).astype(np.float64) / 255.0
g = wrap(g, "a10-tile-gunmetal.png")
Image.fromarray((np.clip(g, 0.0, 1.0) * 255.0 + 0.5).astype(np.uint8), "RGB").save(os.path.join(OUT, "a10_gunmetal.png"))
f = np.asarray(Image.open(os.path.join(SRC, "a10-tile-frame-steel-large.png")).convert("RGB").resize((SIZE, SIZE), Image.LANCZOS)).astype(np.float64) / 255.0
f = wrap(f, "a10-tile-frame-steel-large.png")  # (the material itself at a machine's scale, the Developer's pick 2026-11-07: broad machined bands)
Image.fromarray((np.clip(f, 0.0, 1.0) * 255.0 + 0.5).astype(np.uint8), "RGB").save(os.path.join(OUT, "a10_frame.png"))  # (the frame's own colours: mech.gdshader metal_tex)
print("A10 SURFACE done")
