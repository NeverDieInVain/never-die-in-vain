"""MISSION STYLE PAINTERLY's ground texture (assets/terrain/painterly_ground.png): one 1024 x 1024
tile, seamless, four painted channels the terrain shader mixes its palette with (terrain.gdshader
painterly()). Generated once; imported with mipmaps and sampled with anisotropic filtering, so it
stays clean at speed and far off (it averages out instead of shimmering).

  R  grass: overlapping brush dabs (long, soft-edged, mostly one way), light and dark strokes
  G  canopy: round crowns and bush clumps, each a soft dome (its height: the shader lights it from
     the sun by a second tap toward it), dark gaps between
  B  earth: short broad strokes and clods (ploughed land, tracks, rock, yards)
  A  wash: big soft patches (the painter's wash over a whole field or hillside)

python tools/make_painterly_atlas.py   (numpy, Pillow)
"""
import os
import numpy as np
from PIL import Image

N = 1024
rng = np.random.default_rng(1207)


def periodic_noise(scale, octaves=3):
    """Smooth seamless noise 0..1: random spectrum, low-pass filtered (periodic by construction)."""
    out = np.zeros((N, N))
    amp = 1.0
    for o in range(octaves):
        f = np.fft.fftfreq(N)
        fx, fy = np.meshgrid(f, f)
        r = np.sqrt(fx * fx + fy * fy)
        cut = 1.0 / (scale / (2 ** o))
        filt = np.exp(-(r / cut) ** 2)
        spec = np.fft.fft2(rng.standard_normal((N, N))) * filt
        n = np.real(np.fft.ifft2(spec))
        n = (n - n.mean()) / (n.std() + 1e-9)
        out += n * amp
        amp *= 0.5
    out = (out - out.min()) / (out.max() - out.min())
    return out


def stamp(canvas, alpha_canvas, cx, cy, length, width, angle, value, soft=0.35):
    """One soft elliptical dab, painted over (wraps round the tile's edges)."""
    r = int(max(length, width)) + 2
    ys, xs = np.mgrid[-r:r + 1, -r:r + 1]
    c, s = np.cos(angle), np.sin(angle)
    u = (xs * c + ys * s) / (length * 0.5)
    v = (-xs * s + ys * c) / (width * 0.5)
    d = np.sqrt(u * u + v * v)
    a = np.clip((1.0 - d) / soft, 0.0, 1.0)
    a = a * a * (3 - 2 * a)
    yi = (np.arange(-r, r + 1) + int(cy)) % N
    xi = (np.arange(-r, r + 1) + int(cx)) % N
    sub = canvas[np.ix_(yi, xi)]
    canvas[np.ix_(yi, xi)] = sub * (1 - a) + value * a
    if alpha_canvas is not None:
        sa = alpha_canvas[np.ix_(yi, xi)]
        alpha_canvas[np.ix_(yi, xi)] = np.maximum(sa, a)


def dome(canvas, cx, cy, rad, top):
    r = int(rad) + 2
    ys, xs = np.mgrid[-r:r + 1, -r:r + 1]
    # a slightly lumpy crown edge
    ang = np.arctan2(ys, xs)
    lump = 1.0 + 0.07 * np.sin(ang * rng.integers(3, 6) + rng.random() * 6.28) + 0.03 * np.sin(ang * 7 + rng.random() * 6.28)
    d = np.sqrt(xs * xs + ys * ys) / (rad * lump)
    h = np.sqrt(np.clip(1.0 - d * d, 0.0, 1.0)) * top
    edge = np.clip((1.0 - d) / 0.08, 0.0, 1.0)
    h = h * edge
    yi = (np.arange(-r, r + 1) + int(cy)) % N
    xi = (np.arange(-r, r + 1) + int(cx)) % N
    sub = canvas[np.ix_(yi, xi)]
    canvas[np.ix_(yi, xi)] = np.maximum(sub, h)


# R: grass strokes over a mid tone, a few passes from broad to fine.
grass = 0.5 + 0.25 * (periodic_noise(160) - 0.5)
for n, (lo, hi), (wl, wh) in [(900, (70, 140), (18, 34)), (2200, (36, 80), (8, 18)), (1500, (18, 40), (5, 10))]:
    for _ in range(n):
        ang = np.deg2rad(rng.normal(70.0, 18.0))
        val = np.clip(rng.normal(0.5, 0.13), 0.1, 0.9)
        stamp(grass, None, rng.random() * N, rng.random() * N, rng.uniform(lo, hi), rng.uniform(wl, wh), ang, val)
# G: canopy crowns (domes), dense with gaps; bigger ones first.
canopy = np.zeros((N, N))
for n, (lo, hi) in [(220, (34, 52)), (520, (22, 36)), (700, (12, 22))]:
    for _ in range(n):
        dome(canopy, rng.random() * N, rng.random() * N, rng.uniform(lo, hi), rng.uniform(0.55, 1.0))
# B: earth: broad short strokes and clods.
earth = 0.5 + 0.3 * (periodic_noise(90) - 0.5)
for n, (lo, hi), (wl, wh) in [(1400, (40, 90), (16, 30)), (1800, (12, 28), (7, 15))]:
    for _ in range(n):
        ang = np.deg2rad(rng.normal(0.0, 25.0))
        stamp(earth, None, rng.random() * N, rng.random() * N, rng.uniform(lo, hi), rng.uniform(wl, wh), ang, np.clip(rng.normal(0.5, 0.15), 0.1, 0.9))
# A: the wash: big soft patches.
wash = periodic_noise(260, octaves=2)
wash = np.clip((wash - 0.5) * 1.6 + 0.5, 0.0, 1.0)

img = np.stack([grass, canopy, earth, wash], axis=-1)
img = np.clip(img * 255.0 + 0.5, 0, 255).astype(np.uint8)
here = os.path.dirname(os.path.abspath(__file__))
out = os.path.join(here, "..", "assets", "terrain", "painterly_ground.png")
os.makedirs(os.path.dirname(out), exist_ok=True)
Image.fromarray(img, "RGBA").save(out)
print(out)
