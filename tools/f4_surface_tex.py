"""The F-4's surface textures (the Developer 2026-11-11: "a nice shiny borderless composite material for the armor panels"). GPT's
2048 px seamless tiles in assets/tsf/f4/src/:
  f4-tile-light-composite.png  the main armour (shiny light composite)
  f4-tile-dark-composite.png   the darker panels (the v2 tile, no panel lines: the first one's seams didn't meet across its edges)
  f4-tile-frame-metal.png      the joints and frame (dark machined steel)
Out, in assets/tsf/f4/ (MechV3.ASSETS "f4"), all 2048 px:
  f4_surface.png  for mech.gdshader's surf_tex, packed as tools/a10_surface_tex.py packs the A-10's: grey ratios, 0.5 = no change,
                  R the light composite (painted armour), G the frame metal, B the dark composite (the matte composite material)
  f4_frame.png    the frame metal in its own colours (metal_tex)
  f4_dark.png     the dark composite as a colour ratio to its own mean, 0.5 = none (navy_tex), as tools/k89_navy_tex.py
Each is made to wrap if it doesn't already (a half-tile offset copy cross-faded in) and printed with its edge mismatch.
Run (PIL + numpy): python tools/f4_surface_tex.py
"""
import os

import numpy as np
from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, "assets", "tsf", "f4", "src")
OUT = os.path.join(ROOT, "assets", "tsf", "f4")
SIZE = 2048
LIGHT, DARK, FRAME = "f4-tile-light-composite.png", "f4-tile-dark-composite.png", "f4-tile-frame-metal.png"
CHANNELS = [(LIGHT, 0.045), (FRAME, 0.2), (DARK, 0.08)]  # (each channel's spread about 0.5; the light 0.045: GPT 2026-11-11, 0.07 read as grime at range)
DARK_CONTRAST = 2.0


def seam(a):
    """How far the opposite edges are apart, against the tile's own neighbouring rows (near 1: it wraps as well as it runs)."""
    inner = (np.abs(a[1] - a[0]).mean() + np.abs(a[:, 1] - a[:, 0]).mean()) * 0.5
    edge = (np.abs(a[-1] - a[0]).mean() + np.abs(a[:, -1] - a[:, 0]).mean()) * 0.5
    return edge / max(inner, 1e-6)


def seamless(a):
    n = a.shape[0]
    b = np.roll(np.roll(a, n // 2, 0), n // 2, 1)
    t = np.abs(np.linspace(-1.0, 1.0, n))
    w = np.clip((np.maximum.outer(t, t) - 0.7) / 0.28, 0.0, 1.0)
    w = w * w * (3.0 - 2.0 * w)
    if a.ndim == 3:
        w = w[:, :, None]
    return a * (1.0 - w) + b * w


def blur(a, sigma):
    """A wrap-around gaussian blur (FFT), per channel."""
    n = a.shape[0]
    f = np.fft.fftfreq(n)
    g = np.exp(-2.0 * (np.pi * sigma) ** 2 * (f[:, None] ** 2 + f[None, :] ** 2))
    return np.dstack([np.real(np.fft.ifft2(np.fft.fft2(a[:, :, c]) * g)) for c in range(a.shape[2])])


def mend_edges(a, band=96):
    """The step left where opposite edges meet (the row-to-row tone), shared out over a band either side: ramps, smooth along the edge."""
    a = a.copy()
    w = np.linspace(1.0, 0.0, band)[:, None]
    for _ in range(2):
        d = a[0] - a[-1]
        k = np.exp(-0.5 * (np.arange(-24, 25) / 8.0) ** 2)
        k /= k.sum()
        d = np.stack([np.convolve(np.concatenate([d[-24:, c], d[:, c], d[:24, c]]), k, "valid") for c in range(a.shape[2])], 1)
        a[:band] -= 0.5 * w[:, :, None] * d[None]
        a[-band:] += 0.5 * w[::-1][:, :, None] * d[None]
        a = a.transpose(1, 0, 2)  # (then the columns the same way)
    return a


def load(name, fade=True):
    a = np.asarray(Image.open(os.path.join(SRC, name)).convert("RGB").resize((SIZE, SIZE), Image.LANCZOS)).astype(np.float64) / 255.0
    s = seam(a.mean(2))
    print("F4 SURFACE %-30s edge mismatch %.2f %s" % (name, s, "(cross-faded)" if fade is True else ("(its broad tone cross-faded)" if fade else "")))
    if fade == "low":  # (only its broad tone cross-faded: the fine detail and panel lines left as they run across the edges)
        lo = blur(a, 48.0)
        return mend_edges(seamless(lo) + (a - lo))
    return seamless(a) if fade else a  # (always, bar the light tile: a tile under 1.5 still showed its edge 2x2 through the ratio's contrast)


def save(a, name):
    Image.fromarray((np.clip(a, 0.0, 1.0) * 255.0 + 0.5).astype(np.uint8), "RGB").save(os.path.join(OUT, name))
    print("F4 SURFACE", os.path.join(OUT, name))


# (the light tile's panel lines do run on across its edges (checked 2x2), so a full cross-fade would ghost a second set of them in;
# its broad tone didn't wrap (a bright band along the top): that alone is cross-faded)
tiles = {n: load(n, "low" if n == LIGHT else True) for n in (LIGHT, DARK, FRAME)}
chans = []
for name, std in CHANNELS:
    g = tiles[name].mean(2)
    chans.append((g - g.mean()) / max(g.std(), 1e-6) * std + 0.5)
save(np.dstack(chans), "f4_surface.png")
save(tiles[FRAME], "f4_frame.png")
d = tiles[DARK]
mean = d.reshape(-1, 3).mean(0)
save((1.0 + (d / mean - 1.0) * DARK_CONTRAST) * 0.5, "f4_dark.png")
print("F4 SURFACE done")
