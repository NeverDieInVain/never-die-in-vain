"""The Grappler v5's baked texture matched to the retexture it was baked from (the Developer 2026-11-14: in game "these
are coming out of the oven, cooked"): v3's bake onto the build's UVs comes out darker and redder (pale mean 0.55 against
the retexture's 0.68), and the game's sun and tonemapping darken it again. The pale texels (the flesh) are scaled per
channel so their mean matches the reference's, then eased toward grey a little (DESAT) and lifted (LIFT); the dark ones
(claws, spikes, hooves, teeth's gaps) are left as baked. Alpha (wetness) kept.

  python tools/grappler_v5_match.py <baked.png> <reference.png> <out.png> [lift] [desat]
"""
import sys

import numpy as np
from PIL import Image

B, R, OUT = sys.argv[1], sys.argv[2], sys.argv[3]
LIFT = float(sys.argv[4]) if len(sys.argv) > 4 else 1.08
DESAT = float(sys.argv[5]) if len(sys.argv) > 5 else 0.15


def pale_mean(a):
    l = a[..., :3] @ np.array([0.3, 0.59, 0.11], np.float32)
    m = l > 0.25
    return a[m][:, :3].mean(0)


b = np.asarray(Image.open(B).convert("RGBA"), np.float32) / 255.0
r = np.asarray(Image.open(R).convert("RGB").resize((1024, 1024)), np.float32) / 255.0
small = np.asarray(Image.open(B).convert("RGB").resize((1024, 1024)), np.float32) / 255.0
gain = pale_mean(r) / np.maximum(pale_mean(small), 1e-3) * LIFT
lum = b[..., :3] @ np.array([0.3, 0.59, 0.11], np.float32)
w = np.clip((lum - 0.12) / (0.28 - 0.12), 0, 1)[..., None]  # (pale: the flesh; the dark kept)
w = w * w * (3 - 2 * w)
c = b[..., :3] * gain
g = (c @ np.array([0.3, 0.59, 0.11], np.float32))[..., None]
c = c + (g - c) * DESAT
out = b[..., :3] * (1 - w) + np.clip(c, 0, 1) * w
Image.fromarray((np.dstack([out, b[..., 3]]) * 255 + 0.5).astype(np.uint8), "RGBA").save(OUT)
print("gain", gain.round(3), "pale mean now", pale_mean(np.dstack([out, b[..., 3]])).round(3), "->", OUT)
