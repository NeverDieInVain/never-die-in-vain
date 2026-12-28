"""WATER v2's one texture (shaders/water.gdshaderinc: the sea, the rivers, the naval cinematics' ocean).

  assets/terrain/water_v2.png: one seamless 512 px tile, mipmapped, uncompressed:
      R, G  the ripples' surface normal x and z (0.5 + 0.5 n; y rebuilt in the shader): a wind-sea
            spectrum (random phases on the tile's own lattice: seamless by construction), wavelengths a
            1/3 to 1/48 of the tile, spread +-70 degrees about the tile's +v, so layers turned to
            different headings cross like real chop; slopes normalised (rms tan 0.33)
      B     foam lace: a warped cellular pattern (the cells' edges bright), for the surf, whitecaps,
            the wakes
      A     the same spectrum's height (0.5 = the mean): crest shading, and the macro read of the
            tile at a large scale (the wind's slicks and gust patches)

Painterly, not photoreal: no energy in the finest octaves (no pixel noise to shimmer), broad
rounded wavelets.

python tools/style/make_water_textures.py   (numpy, Pillow)
"""
import os
import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..", "..")
OUT = os.path.join(ROOT, "assets", "terrain", "water_v2.png")
T = 512
rng = np.random.default_rng(1998)


def spectrum_height():
    k = np.fft.fftfreq(T, 1.0 / T)  # integer wavenumbers: periodic on the tile
    kx, ky = np.meshgrid(k, k)
    kk = np.sqrt(kx * kx + ky * ky)
    kk[0, 0] = 1.0
    # A band: wavelengths T/3 .. T/48, peaked ~T/9, falling off steeply above (painted, not noisy).
    peak = 9.0
    amp = (kk / peak) ** 1.0 * np.exp(-((kk / peak) ** 1.6)) / kk ** 1.3
    amp[kk < 2.5] = 0.0
    amp[kk > 48.0] *= np.exp(-(kk[kk > 48.0] - 48.0) / 6.0)
    # Directional spread round +v (cos^2 of the angle, both ways: standing chop, no stripe).
    ang = np.arctan2(kx, ky)
    spread = np.abs(np.cos(ang)) ** 1.5 * 0.85 + 0.15
    amp *= spread
    ph = rng.uniform(0, 2 * np.pi, (T, T))
    spec = amp * (rng.normal(size=(T, T)) * 0.35 + 1.0) * np.exp(1j * ph)
    h = np.real(np.fft.ifft2(spec))
    dx = np.real(np.fft.ifft2(spec * 1j * kx * 2 * np.pi / T))
    dy = np.real(np.fft.ifft2(spec * 1j * ky * 2 * np.pi / T))
    return h, dx, dy


def warped_cells(n_cells=10):
    # Worley F2 - F1 on a periodic grid, sampled at domain-warped coordinates (also periodic).
    pts = rng.uniform(0, 1, (n_cells, n_cells, 2))
    y, x = np.mgrid[0:T, 0:T] / T
    # a periodic warp from a few low sines
    wx = 0.035 * np.sin(2 * np.pi * (2 * y + 1 * x) + 1.3) + 0.02 * np.sin(2 * np.pi * (5 * x - 3 * y) + 0.4)
    wy = 0.035 * np.sin(2 * np.pi * (2 * x - 1 * y) + 2.1) + 0.02 * np.sin(2 * np.pi * (4 * y + 3 * x) + 5.0)
    u = (x + wx) % 1.0 * n_cells
    v = (y + wy) % 1.0 * n_cells
    cu = np.floor(u).astype(int)
    cv = np.floor(v).astype(int)
    f1 = np.full((T, T), 9.0)
    f2 = np.full((T, T), 9.0)
    for oy in (-1, 0, 1):
        for ox in (-1, 0, 1):
            gx = (cu + ox) % n_cells
            gy = (cv + oy) % n_cells
            px = cu + ox + pts[gy, gx, 0]
            py = cv + oy + pts[gy, gx, 1]
            d = np.sqrt((u - px) ** 2 + (v - py) ** 2)
            f2 = np.where(d < f1, f1, np.minimum(f2, d))
            f1 = np.minimum(f1, d)
    e = f2 - f1
    lace = np.exp(-e * 7.0)  # bright along the cells' edges
    return lace


h, dx, dy = spectrum_height()
rms = np.sqrt(np.mean(dx * dx + dy * dy))
s = 0.33 / rms
nx, ny = -dx * s, -dy * s
inv = 1.0 / np.sqrt(nx * nx + ny * ny + 1.0)
nx, ny = nx * inv, ny * inv
h = (h - h.mean()) / (h.std() * 4.0) + 0.5

lace = warped_cells(10) * 0.65 + warped_cells(23) * 0.35
lace = (lace - lace.min()) / (lace.max() - lace.min())

img = np.stack([0.5 + 0.5 * nx, 0.5 + 0.5 * ny, lace, np.clip(h, 0, 1)], axis=-1)
img = np.clip(np.round(img * 255.0), 0, 255).astype(np.uint8)
Image.fromarray(img, "RGBA").save(OUT)
print("wrote", OUT, "normal rms tan", 0.33, "height std", float(np.std(img[..., 3])))
