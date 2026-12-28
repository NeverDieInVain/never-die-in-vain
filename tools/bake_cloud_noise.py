"""Bake assets/sky/clouds.png: the tileable cloud noise the sky shader (shaders/sky.gdshader), the
cloud shadows on the ground (shaders/weather.gdshaderinc) and Weather's CPU sample all read.

256 x 256 RGBA, every channel tiles:
  R  fbm, 4 cells at the base octave: the cloud masses
  G  fbm, 8 cells: the detail that erodes their edges
  B  inverted Worley (6 cells), fbm'd twice: billowy cauliflower tops
  A  fbm, 3 cells (another seed): slow large-scale coverage variation and the domain warp

python tools/bake_cloud_noise.py
"""
import os
import numpy as np
from PIL import Image

N = 256
rng = np.random.default_rng(1985)


def value_noise(cells, seed):
    """Tileable smooth value noise on an N x N grid with `cells` lattice cells across."""
    r = np.random.default_rng(seed)
    lat = r.random((cells, cells))
    x = np.arange(N) * cells / N
    i0 = np.floor(x).astype(int)
    f = x - i0
    f = f * f * f * (f * (f * 6 - 15) + 10)
    i1 = (i0 + 1) % cells
    a = lat[np.ix_(i0, i0)]
    b = lat[np.ix_(i0, i1)]
    c = lat[np.ix_(i1, i0)]
    d = lat[np.ix_(i1, i1)]
    fy = f[:, None]
    fx = f[None, :]
    return (a * (1 - fx) + b * fx) * (1 - fy) + (c * (1 - fx) + d * fx) * fy


def fbm(cells, seed, octaves=5, gain=0.5):
    out = np.zeros((N, N))
    amp, tot = 1.0, 0.0
    for o in range(octaves):
        c = cells * (2 ** o)
        if c > N:
            break
        out += value_noise(c, seed + o * 17) * amp
        tot += amp
        amp *= gain
    return out / tot


def worley(cells, seed):
    r = np.random.default_rng(seed)
    pts = (np.arange(cells)[:, None, None] + r.random((cells, cells, 2)))  # (cell y, cell x, 2)
    pts = np.stack([np.arange(cells)[:, None].repeat(cells, 1) + r.random((cells, cells)),
                    np.arange(cells)[None, :].repeat(cells, 0) + r.random((cells, cells))], -1)
    yy, xx = np.mgrid[0:N, 0:N] * cells / N
    best = np.full((N, N), 1e9)
    for dy in (-1, 0, 1):
        for dx in (-1, 0, 1):
            cy = (np.floor(yy).astype(int) + dy)
            cx = (np.floor(xx).astype(int) + dx)
            p = pts[cy % cells, cx % cells]
            py = p[..., 0] + (cy - cy % cells)
            px = p[..., 1] + (cx - cx % cells)
            d = np.sqrt((py - yy) ** 2 + (px - xx) ** 2)
            best = np.minimum(best, d)
    return best


def stretch(a):
    lo, hi = np.percentile(a, 1), np.percentile(a, 99)
    return np.clip((a - lo) / (hi - lo), 0, 1)


R = stretch(fbm(4, 11, 6))
G = stretch(fbm(8, 51, 5))
B = stretch(1 - worley(6, 7) * 0.7 - worley(12, 9) * 0.3) * 0.75 + 0.25 * stretch(fbm(16, 77, 3))
B = stretch(B)
A = stretch(fbm(3, 303, 4))
img = (np.stack([R, G, B, A], -1) * 255 + 0.5).astype(np.uint8)
here = os.path.dirname(os.path.abspath(__file__))
dst = os.path.join(here, "..", "assets", "sky", "clouds.png")
os.makedirs(os.path.dirname(dst), exist_ok=True)
Image.fromarray(img, "RGBA").save(dst)
print("wrote", os.path.normpath(dst))
