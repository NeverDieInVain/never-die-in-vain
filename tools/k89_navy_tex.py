"""The Kagerou's navy armour tile (the Developer 2026-11-08: "the navy blue metal parts need a proper texture"): GPT's seamless navy
paint tile (assets/tsf/k89/src/k89-tile-navy-armour.png) as a colour RATIO to its own mean, 0.5 = no change, for mech.gdshader's
navy_tex: the shader multiplies the paint by twice it, so a livery's own navy (or whatever colour) keeps its hue and gets GPT's
mottling, grain, chips and rivets. CONTRAST scales the detail.
Run (PIL + numpy): python tools/k89_navy_tex.py
"""
import os

import numpy as np
from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, "assets", "tsf", "k89", "src", "k89-tile-navy-armour.png")
OUT = os.path.join(ROOT, "assets", "tsf", "k89", "k89_navy.png")
SIZE = 1024
CONTRAST = 2.6


def seam(a):
    inner = (np.abs(a[1] - a[0]).mean() + np.abs(a[:, 1] - a[:, 0]).mean()) * 0.5
    edge = (np.abs(a[-1] - a[0]).mean() + np.abs(a[:, -1] - a[:, 0]).mean()) * 0.5
    return edge / max(inner, 1e-6)


def seamless(a):
    n = a.shape[0]
    b = np.roll(np.roll(a, n // 2, 0), n // 2, 1)
    t = np.abs(np.linspace(-1.0, 1.0, n))
    w = np.clip((np.maximum.outer(t, t) - 0.7) / 0.28, 0.0, 1.0)
    w = (w * w * (3.0 - 2.0 * w))[:, :, None]
    return a * (1.0 - w) + b * w


a = np.asarray(Image.open(SRC).convert("RGB").resize((SIZE, SIZE), Image.LANCZOS)).astype(np.float64) / 255.0
s = seam(a)
print("K89 NAVY edge mismatch %.2f %s" % (s, "(cross-faded)" if s > 1.5 else ""))
if s > 1.5:
    a = seamless(a)
mean = a.reshape(-1, 3).mean(0)
r = 1.0 + (a / mean - 1.0) * CONTRAST
print("K89 NAVY mean", np.round(mean, 3), "ratio range", np.round(np.percentile(r, [1, 50, 99]), 2))
Image.fromarray((np.clip(r * 0.5, 0.0, 1.0) * 255.0 + 0.5).astype(np.uint8), "RGB").save(OUT)
print("K89 NAVY:", OUT)
