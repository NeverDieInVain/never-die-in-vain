"""The Hive's rocks' stone (shaders/hive_rock.gdshader; the Developer 2026-12-10: "give them proper textures"): GPT's fractured slate
face, made seamless and evenly lit, 1024 px, and a normal map from its own light and dark.

  python tools/make_hive_rock_tile.py

Source: assets/terrain/src/hive-rock-face-tile.png (GPT's original). Out: assets/terrain/hive_rock.png, hive_rock_n.png.
Prints the tile's mean in linear terms (the shader's TEX_MEAN).
"""
import os

import numpy as np
from PIL import Image, ImageFilter

T = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "assets", "terrain"))
PX = 1024
EDGE = 48


def blur(a, r):
    """A wrapped gaussian blur (the tile repeats)."""
    p = min(r * 3, PX)
    b = np.pad(a, ((p, p), (p, p)) + ((0, 0),) * (a.ndim - 2), mode="wrap")
    im = Image.fromarray((np.clip(b, 0, 1) * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(r))
    return (np.asarray(im).astype(np.float32) / 255.0)[p:-p, p:-p]


a = np.asarray(Image.open(os.path.join(T, "src", "hive-rock-face-tile.png")).convert("RGB").resize((PX, PX), Image.LANCZOS)).astype(np.float32) / 255.0
big = blur(a, 96)
a = np.clip(a - (big - big.mean(axis=(0, 1))), 0.0, 1.0)
for axis in (0, 1):  # (each edge eased to meet the one across)
    b = np.moveaxis(a, axis, 0)
    d = b[0] - b[-1]
    for i in range(EDGE):
        w = 0.5 * (1.0 - i / EDGE) ** 2
        b[i] -= d * w
        b[-1 - i] += d * w
a = np.clip((a - a.mean(axis=(0, 1))) * 2.1 + a.mean(axis=(0, 1)), 0.0, 1.0)
Image.fromarray((a * 255).astype(np.uint8)).save(os.path.join(T, "hive_rock.png"), optimize=True)

# the height: the cracks' dark lines and the broad planes, the fine grain held down
lum = a.mean(axis=2)
h = blur(lum, 2) * 0.5 + blur(lum, 6) * 1.0
h = h - blur(h, 60)
K = 16.0
gx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * K
gy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * K
n = np.dstack([-gx, gy, np.ones_like(gx)])  # (OpenGL's way up, as Godot reads them)
n /= np.linalg.norm(n, axis=2, keepdims=True)
Image.fromarray(((n * 0.5 + 0.5) * 255).astype(np.uint8)).save(os.path.join(T, "hive_rock_n.png"), optimize=True)
lin = np.where(a <= 0.04045, a / 12.92, ((a + 0.055) / 1.055) ** 2.4)
print("hive_rock linear mean %.4f %.4f %.4f; tilt mean %.1f deg" % (*lin.reshape(-1, 3).mean(axis=0), np.degrees(np.arccos(n[..., 2])).mean()))
