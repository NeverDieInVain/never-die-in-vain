#!/usr/bin/env python3
"""The Hall of Heroes' wall of names, cut from assets/lounge/hall.png (scripts/hall_wall.gd draws them).

  python tools/lounge_props/hall_wall.py

Writes:
  assets/lounge/hall_wall_bare.png  the plaque field of the wall with the painted (uneven) plaques
                                    taken off: the art's own stone grain, re-lit by the art's own lamp
                                    light (a heavy blur of the original), drawn back at PATCH_AT.
  assets/lounge/hall_plaque.png     one painted plaque (rim and rivets), drawn as a
                                    nine-patch so every plaque on the wall is the same size and the
                                    rivets stay crisp whatever the size.
The numbers here and HallWall.PATCH / PLAQUE_MARGIN in scripts/hall_wall.gd must agree.
"""
import os

import numpy as np
from PIL import Image, ImageFilter

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
SRC = os.path.join(ROOT, "assets", "lounge", "hall.png")
PATCH = (334, 166, 1204, 394)   # x0, y0, x1, y1 in hall.png pixels (HallWall.PATCH)
PLAQUE = (354, 172, 413, 217)   # the top-left painted plaque, rim to rim (HallWall draws its shadow)
STRIPS = [(333, 349), (1185, 1189), (1192, 1201)]  # plain stone columns (no plaques) for the grain
SEAMS = [334 + 2 + 106 * k + 100 for k in range(0, 8, 2)]  # faint stone joints between every other column


def blur(a, r):
    img = Image.fromarray(np.clip(a, 0, 255).astype(np.uint8))
    return np.asarray(img.filter(ImageFilter.GaussianBlur(r)), dtype=np.float32)


def main():
    im = np.asarray(Image.open(SRC).convert("RGB"), dtype=np.float32)
    x0, y0, x1, y1 = PATCH
    w, h = x1 - x0, y1 - y0
    region = im[y0:y1, x0:x1]
    light = blur(region, 14)  # the lamps' light pools on the wall, plaques blurred away
    # The grain: plain stone columns, flattened (detail = stone / its own blur), tiled across.
    cols = []
    for a, b in STRIPS:
        s = im[y0:y1, a:b]
        cols.append(s / np.maximum(blur(s, 6), 1.0))
    rng = np.random.default_rng(7)
    grain = np.ones((h, w, 3), np.float32)
    x = 0
    while x < w:
        c = cols[rng.integers(len(cols))]
        cw = min(c.shape[1], w - x)
        shift = int(rng.integers(h))
        grain[:, x:x + cw] = np.roll(c, shift, axis=0)[:, :cw]
        x += cw
    grain = 1.0 + (grain - 1.0) * 0.6
    out = light * grain
    for sx in SEAMS:  # a dark joint with a lit edge beside it
        lx = sx - x0
        if 1 <= lx < w - 1:
            out[:, lx] *= 0.82
            out[:, lx + 1] *= 1.06
    # Blend the outermost pixels into the untouched art so no edge shows.
    for i in range(3):
        a = (i + 1) / 4.0
        out[:, i] = out[:, i] * a + region[:, i] * (1 - a)
        out[:, w - 1 - i] = out[:, w - 1 - i] * a + region[:, w - 1 - i] * (1 - a)
        out[i, :] = out[i, :] * a + region[i, :] * (1 - a)
        out[h - 1 - i, :] = out[h - 1 - i, :] * a + region[h - 1 - i, :] * (1 - a)
    Image.fromarray(np.clip(out, 0, 255).astype(np.uint8)).save(os.path.join(ROOT, "assets", "lounge", "hall_wall_bare.png"))
    # The plaque: the painted one, rim to rim.
    px0, py0, px1, py1 = PLAQUE
    p = Image.open(SRC).convert("RGBA").crop((px0, py0, px1, py1))
    Image.Image.save(p, os.path.join(ROOT, "assets", "lounge", "hall_plaque.png"))
    print("wrote hall_wall_bare.png %dx%d, hall_plaque.png %dx%d" % (w, h, px1 - px0, py1 - py0))


if __name__ == "__main__":
    main()
