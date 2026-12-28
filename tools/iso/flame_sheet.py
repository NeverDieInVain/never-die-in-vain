"""The HALL OF HEROES braziers' fire (scripts/iso_flame.gd): a looping sheet of FRAMES pixel-art frames side by side,
W x H px each at the room's 112 px a metre. Tongues cut by noise that scrolls up and repeats every loop, in six flat
colours. Run: python tools/iso/flame_sheet.py  ->  assets/iso/fx/brazier_flame.png
(the Developer 2026-12-13: "the HoH flame looks a bit dodgy too")"""
import os
import sys

import numpy as np
from PIL import Image

W, H, FRAMES = 50, 74, 24
BANDS = [(0.00, (176, 44, 18)), (0.13, (222, 84, 24)), (0.30, (246, 138, 36)), (0.50, (255, 188, 62)),
         (0.72, (255, 224, 116)), (0.93, (255, 244, 190))]


def noise(rng, gx, gy):
    """Smooth noise on a gx x gy lattice, repeating in y: f(x 0..gx-1, y any)."""
    g = rng.random((gy, gx + 1))

    def f(x, y):
        x = np.clip(x, 0, gx - 1e-6)
        x0, y0 = np.floor(x).astype(int), np.floor(y).astype(int)
        a, b = x - x0, y - y0
        a, b = a * a * (3 - 2 * a), b * b * (3 - 2 * b)
        y0 %= gy
        y1 = (y0 + 1) % gy
        return (g[y0, x0] * (1 - a) + g[y0, x0 + 1] * a) * (1 - b) + (g[y1, x0] * (1 - a) + g[y1, x0 + 1] * a) * b
    return f


def main(out):
    rng = np.random.default_rng(1998)
    big, small, sway = noise(rng, 5, 8), noise(rng, 10, 16), noise(rng, 1, 4)
    sheet = np.zeros((H, W * FRAMES, 4), np.uint8)
    xs, ys = np.meshgrid(np.arange(W) + 0.5, np.arange(H) + 0.5)
    v = 1.0 - ys / H  # 0 the bowl, 1 the top
    for k in range(FRAMES):
        t = k / FRAMES
        bend = (sway(np.zeros_like(v), v * 1.6 - t * 4) - 0.5) * 0.75 * v
        u = (xs - W * 0.5) / (W * 0.5) + bend
        wide = 0.86 * np.power(np.clip(1.0 - v, 0, 1), 0.85) * (0.72 + 0.28 * np.clip(v / 0.12, 0, 1)) + 0.02
        core = 1.0 - np.abs(u) / wide
        n = 0.65 * big((u + 1) * 2.5, v * 3.4 - t * 8) + 0.35 * small((u + 1) * 5, v * 6.5 - t * 16)
        tall = v / (0.86 + 0.12 * np.sin(2 * np.pi * t) + 0.06 * np.sin(4 * np.pi * t + 1.3))  # (it rises and sinks)
        heat = core * np.maximum(1.1 - 0.82 * tall, 0.2) + (n - 0.55) * (0.3 + 1.7 * v) - 0.5 * np.clip(tall - 0.62, 0, 1) - 0.5 * np.clip(0.07 - v, 0, 1) / 0.07 * (1 - core)
        heat[(np.abs(u) > 0.98) | (v > 0.985)] = -1
        px = np.zeros((H, W, 4), np.uint8)
        for lo, c in BANDS:
            px[heat > lo] = (*c, 255)
        sheet[:, k * W:(k + 1) * W] = px
    os.makedirs(os.path.dirname(out), exist_ok=True)
    Image.fromarray(sheet).save(out)
    print(out, sheet.shape)


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else "assets/iso/fx/brazier_flame.png")
