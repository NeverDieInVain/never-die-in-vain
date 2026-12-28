"""Bakes the props' shared surface-detail textures (shaders/prop_detail.gdshader, scripts/prop_detail.gd).

  python tools/bake_prop_detail.py

Every vehicle, emplacement, base building, cockpit panel and loose prop that used to be a flat
vertex colour (or one flat albedo) multiplies one of these over its colour, projected per face in
the mesh's own space (no UVs needed), the way the BETA and the buildings carry their detail maps.
All tiny, seamless, original, one tile = 2 m (the shader's / material's tile size sets it):

  assets/props/detail_metal.png  128x128 greyscale: painted steel. Plate seams on the tile edges
      with rivet rows, a soft mottle, vertical grime runs, chipped paint and bright scratches.
  assets/props/detail_rough.png  128x128 greyscale: concrete, earth, sandbag cloth and canvas.
      Speckle and pits, stains, a faint weave, form-board lines across the tile.
  assets/props/detail_gravel.png 128x128 greyscale: a gravel lane's stones (tile = 1 m).
  assets/props/detail_wood.png   128x128 greyscale: weathered boards (8 a tile, across v), their grain,
      knots, butt joints and nails: wooden targets, crates, sheds, fences.

They are multipliers, light on average (the code divides the colour back up by MEAN_* so a prop
keeps its tone): white is the paint as it was, darker is grime, seams and pits.
Needs Pillow, numpy, scipy.
"""
import os

import numpy as np
from PIL import Image
from scipy import ndimage

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
OUT = os.path.join(ROOT, "assets", "props")
RNG = np.random.default_rng(2604)
N = 128


def norm(a, lo=1.0, hi=99.0):
    a0, a1 = np.percentile(a, lo), np.percentile(a, hi)
    return np.clip((a - a0) / max(a1 - a0, 1e-6), 0.0, 1.0)


def blur(a, sigma):
    return ndimage.gaussian_filter(a, sigma, mode="wrap")


def fbm(octaves):
    return norm(sum(blur(RNG.random((N, N)), s) * w for s, w in octaves))


def strokes(count, lmin, lmax, ang_mu, ang_sd):
    a = np.zeros((N, N))
    for _ in range(count):
        x, y = RNG.random(2) * N
        ang = RNG.normal(ang_mu, ang_sd) + (np.pi if RNG.random() < 0.5 else 0.0)
        length = RNG.uniform(lmin, lmax)
        s = RNG.uniform(0.5, 1.0)
        for t in np.linspace(0, length, int(length * 3)):
            px, py = int(x + np.cos(ang) * t) % N, int(y + np.sin(ang) * t) % N
            a[py, px] = max(a[py, px], s)
    return np.clip(blur(a, 0.45) * 2.2, 0, 1)


def metal():
    m = 1.0 - 0.13 * fbm([(16, 1.0), (8, 0.6), (4, 0.35)])  # plate tone
    m *= 1.0 - 0.07 * fbm([(2, 1.0), (1, 0.6)])  # fine grain
    runs = norm(blur(RNG.random((N, N)), (14, 0.7)) + 0.4 * blur(RNG.random((N, N)), (5, 0.6)), 2, 99.5) ** 1.8
    m *= 1.0 - 0.22 * runs  # grime runs down the faces (v = down)
    chips = norm(blur(RNG.random((N, N)), 1.6) * 0.6 + blur(RNG.random((N, N)), 4.0))
    m *= 1.0 - 0.28 * np.clip((chips - 0.86) / 0.08, 0, 1)  # chipped paint
    m = np.maximum(m, strokes(18, 3, 10, 0.3, 0.6) * m.max() * 0.97)  # bright scuffs through the paint
    # plate seams on the tile edges (every 2 m), a lit lip under each, rivets along them
    y, x = np.mgrid[0:N, 0:N]
    for d, k in ((0, 0.68), (1, 0.8), (2, 0.92), (N - 1, 0.74)):
        m[d, :] *= k
        m[:, d] *= k
    m[3, :] = np.minimum(m[3, :] * 1.08, 1.0)
    for i in range(4, N, 10):
        for (cy, cx) in ((5, i), (i, 5)):
            r2 = (y - cy) ** 2 + (x - cx) ** 2
            m = np.where(r2 <= 1, m * 0.8, m)
            m = np.where((r2 > 1) & (r2 <= 2) & (y < cy), np.minimum(m * 1.12, 1.0), m)
    return np.clip(m, 0, 1)


def rough():
    m = 1.0 - 0.18 * fbm([(20, 1.0), (10, 0.7), (5, 0.4)])  # stains, damp
    m *= 1.0 - 0.14 * fbm([(1.0, 1.0), (0.6, 0.8)])  # speckle
    pits = RNG.random((N, N))
    m *= np.where(pits > 0.985, 0.62, 1.0)  # pits / aggregate
    m = blur(m, 0.35)
    y, x = np.mgrid[0:N, 0:N]
    weave = 0.5 + 0.5 * np.sin(x * np.pi / 2.0) * np.sin(y * np.pi / 2.0)
    m *= 1.0 - 0.05 * weave  # cloth weave (reads on sandbags and tarps, lost on concrete)
    m[0, :] *= 0.8  # a form-board line every 2 m
    m[N // 2, :] *= 0.9
    runs = norm(blur(RNG.random((N, N)), (18, 1.2)), 2, 99.5) ** 2.2
    m *= 1.0 - 0.16 * runs
    return np.clip(m, 0, 1)


def gravel():
    m = np.full((N, N), 0.93)
    for _ in range(520):
        cx, cy = RNG.random(2) * N
        r = RNG.uniform(1.0, 3.2)
        tone = RNG.uniform(0.62, 1.0)
        y, x = np.mgrid[0:N, 0:N]
        dx = (x - cx + N / 2) % N - N / 2
        dy = (y - cy + N / 2) % N - N / 2
        d = dx * dx + dy * dy
        m = np.where(d < r * r, tone - 0.12 * (dy / r) * (d < r * r), m)  # a stone, lit from above
    m *= 1.0 - 0.15 * fbm([(10, 1.0), (5, 0.6)])
    return np.clip(blur(m, 0.4), 0, 1)


def wood():
    y, x = np.mgrid[0:N, 0:N]
    grain = blur(RNG.random((N, N)), (0.6, 10.0))  # long along x
    m = 0.9 - 0.25 * norm(grain)
    plank = (y // 16)  # 8 boards per tile (0.25 m each)
    tone = RNG.uniform(0.82, 1.0, 8)
    m *= tone[plank % 8]
    m[(y % 16) == 0] *= 0.45  # the gaps between boards
    m[(y % 16) == 1] *= 0.8
    for b in range(8):  # a knot or two per board, and the nails at its butt joint
        for _ in range(RNG.integers(0, 2) + 1):
            cx, cy = RNG.uniform(0, N), b * 16 + RNG.uniform(5, 11)
            d = ((x - cx + N / 2) % N - N / 2) ** 2 / 9.0 + (y - cy) ** 2
            m = np.where(d < 4.0, m * 0.6, np.where(d < 9.0, m * 0.85, m))
        jx = int(RNG.uniform(0, N))
        m[b * 16:(b + 1) * 16, jx] *= 0.55
        for ny in (b * 16 + 4, b * 16 + 11):
            m[ny, (jx + 2) % N] *= 0.4
    m *= 1.0 - 0.12 * fbm([(14, 1.0), (6, 0.5)])
    return np.clip(m, 0, 1)


def save(name, a):
    os.makedirs(OUT, exist_ok=True)
    a = a / np.percentile(a, 97)  # light on average: the detail is in the dark marks
    g = (np.clip(a, 0, 1) * 255).round().astype(np.uint8)
    Image.fromarray(np.dstack([g, g, g]), "RGB").save(os.path.join(OUT, name), optimize=True)
    lin = ((g / 255.0 + 0.055) / 1.055) ** 2.4
    print("%s  mean %.3f (sRGB)  %.3f (linear)" % (name, g.mean() / 255.0, lin.mean()))


if __name__ == "__main__":
    save("detail_metal.png", metal())
    save("detail_rough.png", rough())
    save("detail_gravel.png", gravel())
    save("detail_wood.png", wood())
