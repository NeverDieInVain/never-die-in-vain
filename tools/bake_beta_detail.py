"""Bakes the BETA's shared surface-detail texture (shaders/swarm.gdshader, the global beta_detail).

  python tools/bake_beta_detail.py

Writes assets/beta/beta_detail.png: 256x256 RGBA, seamless, one tile = the kind's detail_m metres
(2 m on a Tank-class). Every channel is a grey around 0.5 that the shader turns into a multiplier
on the vertex colour (so the palettes stay the base):
  R  chitin: fine directional grain, small dark pits, and pale scuffs (worn chitin)
  G  skin: soft mottling, a branching net of faint dark veins, scattered pores
  B  carapace: big cracked plates (cells with dark crack lines between them, each its own tone,
     a little lighter in the middle)
  A  grime: soft fbm (dirt on everything, and the wobble in the Grappler's arm ridges)
Needs Pillow, numpy, scipy. Seeded: the same every run. Original procedural noise only.
"""
import os

import numpy as np
from PIL import Image
from scipy import ndimage

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
OUT = os.path.join(ROOT, "assets", "beta", "beta_detail.png")
N = 256
RNG = np.random.default_rng(2001)


def norm(a, lo=1.0, hi=99.0):
    a0, a1 = np.percentile(a, lo), np.percentile(a, hi)
    return np.clip((a - a0) / max(a1 - a0, 1e-6), 0.0, 1.0)


def blur(a, sigma):
    return ndimage.gaussian_filter(a, sigma, mode="wrap")


def fbm(octaves):
    return sum(blur(RNG.random((N, N)), s) * w for s, w in octaves)


def strokes(count, lmin, lmax, wobble=0.0, ang_mu=0.0, ang_sd=0.4):
    """Thin short strokes, wrapping round the tile."""
    a = np.zeros((N, N))
    for _ in range(count):
        x, y = RNG.random(2) * N
        ang = RNG.normal(ang_mu, ang_sd) + (np.pi if RNG.random() < 0.5 else 0.0)
        length = RNG.uniform(lmin, lmax)
        s = RNG.uniform(0.5, 1.0)
        for t in np.linspace(0, length, int(length * 2.5) + 2):
            ang += RNG.normal(0, wobble)
            a[int(y + np.sin(ang) * t) % N, int(x + np.cos(ang) * t) % N] = max(a[int(y + np.sin(ang) * t) % N, int(x + np.cos(ang) * t) % N], s)
    return a


def dots(count, rmin, rmax):
    a = np.zeros((N, N))
    yy, xx = np.mgrid[0:N, 0:N]
    for _ in range(count):
        x, y = RNG.random(2) * N
        r = RNG.uniform(rmin, rmax)
        dx = (xx - x + N / 2) % N - N / 2
        dy = (yy - y + N / 2) % N - N / 2
        a = np.maximum(a, np.clip(1.0 - np.sqrt(dx * dx + dy * dy) / r, 0.0, 1.0))
    return a


def chitin():
    # Grain: noise stretched along x (the shell's growth lines), plus a little fine speckle.
    grain = blur(RNG.random((N, N)), (0.6, 5.0)) * 1.0 + blur(RNG.random((N, N)), (0.8, 2.0)) * 0.5
    grain = norm(grain)
    tone = norm(fbm([(20, 1.0), (9, 0.6)]))
    pits = dots(70, 0.8, 2.0)
    scuffs = blur(strokes(55, 5, 20, 0.015, 0.2, 0.5), 0.5)
    scuffs = scuffs * (norm(fbm([(12, 1.0)])) > 0.45)  # in patches: worn where it rubs
    v = 0.5 + (grain - 0.5) * 0.32 + (tone - 0.5) * 0.22 - pits * 0.35 + np.clip(scuffs * 1.6, 0, 1) * 0.3
    return np.clip(v, 0.0, 1.0)


def skin():
    mottle = norm(fbm([(18, 1.0), (8, 0.7), (3, 0.3)]))
    # Veins: the zero lines of two band-passed noises (thin, branching), faded in and out.
    vn = np.zeros((N, N))
    for s, w in [(7.0, 1.0), (3.5, 0.55)]:
        b = blur(RNG.random((N, N)), s) - blur(RNG.random((N, N)), s * 2.0) * 0.0
        b = (b - b.mean()) / b.std()
        vn = np.maximum(vn, w * np.clip(1.0 - np.abs(b) / 0.16, 0.0, 1.0))
    vn = blur(vn, 0.6) * norm(fbm([(16, 1.0)]))
    pores = dots(260, 0.6, 1.3)
    fine = norm(blur(RNG.random((N, N)), 0.7))
    v = 0.5 + (mottle - 0.5) * 0.4 + (fine - 0.5) * 0.12 - vn * 0.42 - pores * 0.22
    return np.clip(v, 0.0, 1.0)


def carapace():
    # Periodic Voronoi: points tiled 3 x 3 round the tile.
    k = 14
    pts = RNG.random((k, 2)) * N
    tiles = np.concatenate([pts + np.array([dx, dy]) * N for dx in (-1, 0, 1) for dy in (-1, 0, 1)])
    yy, xx = np.mgrid[0:N, 0:N].astype(float)
    # Wobble the lookup so the cracks aren't ruler-straight.
    wx = (blur(RNG.random((N, N)), 6) - 0.5) * 60
    wy = (blur(RNG.random((N, N)), 6) - 0.5) * 60
    px = xx + wx
    py = yy + wy
    d = np.sqrt((px[..., None] - tiles[:, 0]) ** 2 + (py[..., None] - tiles[:, 1]) ** 2)
    srt = np.sort(d, axis=2)
    f1, f2 = srt[..., 0], srt[..., 1]
    cell = np.argmin(d, axis=2) % k
    edge = f2 - f1
    crack = np.clip(1.0 - edge / 3.0, 0.0, 1.0)
    rim = np.clip(1.0 - edge / 12.0, 0.0, 1.0)  # duller toward the plate's edge
    ctone = RNG.random(k)[cell]
    fine = norm(blur(RNG.random((N, N)), (0.7, 2.5)))
    hair = blur(strokes(30, 4, 12, 0.04, 0.0, 1.5), 0.4)  # hairline fractures
    v = 0.56 + (ctone - 0.5) * 0.2 + (fine - 0.5) * 0.14 - rim * 0.12 - crack * 0.5 - np.clip(hair, 0, 1) * 0.18
    return np.clip(v, 0.0, 1.0)


def grime():
    return norm(fbm([(14, 1.0), (6, 0.6), (2, 0.25)]))


def main():
    img = np.stack([chitin(), skin(), carapace(), grime()], axis=-1)
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    Image.fromarray((img * 255).round().astype(np.uint8), "RGBA").save(OUT)
    print("wrote", OUT)


if __name__ == "__main__":
    main()
