"""THE HIVE'S TUNNELS: the detail textures (docs/maps/hive_tunnels.md), one small texture array for the whole stab.

  python tools/gen_hive_tunnel_textures.py

Writes assets/hive/tex/tunnel_detail.png: 512 x 2048, four 512 x 512 slices (a Texture2DArray, imported mipmapped and
VRAM-compressed), all TILEABLE (built from periodic noise), sampled triplanar in world space by
shaders/hive_tunnel.gdshader (the vertex colours carry the hue; these carry the grain):
  slice 0  bored rock     grain, strata bands (horizontal on the walls: the texture's v runs with world y), pits
  slice 1  scored stone   machined: fine tool scoring along one way, a few deep grooves, faint grain
  slice 2  ceramic        grown plates: an irregular cell pattern of plates, chipped dark seams between them, fine grain
  slice 3  dirt           earth and rubble: clods, pebbles, grit
Channels: R the albedo detail (0.5 = no change), G the seams / cavities (1 in a crack, chip or groove: darkened, no
shine), B spare (the plate grain for the mineral shine). Deterministic.
"""
import os

import numpy as np
from PIL import Image

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
N = 512
rng = np.random.default_rng(1616)


def periodic_noise(n, beta, seed):
    """Tileable fractal noise: white noise shaped in frequency space by 1/f^beta (periodic by construction)."""
    r = np.random.default_rng(seed)
    f = np.fft.fftfreq(n)
    fx, fy = np.meshgrid(f, f)
    rad = np.sqrt(fx * fx + fy * fy)
    rad[0, 0] = 1.0
    spec = (r.normal(size=(n, n)) + 1j * r.normal(size=(n, n))) / rad ** beta
    spec[0, 0] = 0
    img = np.real(np.fft.ifft2(spec))
    img -= img.min()
    return img / img.max()


def norm(a):
    a = a - a.min()
    return a / max(1e-9, a.max())


def voronoi(n, cells, seed, aniso=(1.0, 1.0)):
    """Tileable cells: distance to the nearest and second-nearest feature point (wrapped)."""
    r = np.random.default_rng(seed)
    pts = r.random((cells, 2)) * n
    yy, xx = np.mgrid[0:n, 0:n].astype(np.float32)
    d1 = np.full((n, n), 1e9, np.float32)
    d2 = np.full((n, n), 1e9, np.float32)
    idx = np.zeros((n, n), np.int32)
    for i, (px, py) in enumerate(pts):
        dx = np.abs(xx - px)
        dx = np.minimum(dx, n - dx) * aniso[0]
        dy = np.abs(yy - py)
        dy = np.minimum(dy, n - dy) * aniso[1]
        d = np.sqrt(dx * dx + dy * dy)
        closer = d < d1
        d2 = np.where(closer, d1, np.minimum(d2, d))
        idx = np.where(closer, i, idx)
        d1 = np.where(closer, d, d1)
    return d1, d2, idx


def rock():
    g = 0.55 * periodic_noise(N, 1.0, 1) + 0.3 * periodic_noise(N, 1.6, 2) + 0.15 * periodic_noise(N, 0.5, 3)
    y = np.arange(N)[:, None] / N
    warp = periodic_noise(N, 1.8, 4)
    strata = 0.5 + 0.5 * np.sin(2 * np.pi * (y * 7 + warp * 1.6))  # (7 bands a tile, wavy)
    strata2 = 0.5 + 0.5 * np.sin(2 * np.pi * (y * 19 + warp * 3.0))
    d = norm(0.55 * g + 0.3 * strata + 0.15 * strata2)
    pits = periodic_noise(N, 0.2, 5) > 0.93
    cav = np.clip((np.abs(strata - 0.5) < 0.04) * 0.6 + pits * 1.0, 0, 1)
    det = 0.28 + 0.5 * d - 0.18 * cav
    return det, cav, g


def scored():
    g = norm(0.6 * periodic_noise(N, 1.2, 11) + 0.4 * periodic_noise(N, 0.4, 12))
    yy = np.arange(N)[:, None].repeat(N, 1)
    xx = np.arange(N)[None, :].repeat(N, 0)
    jitter = periodic_noise(N, 1.6, 13)
    lines = 0.5 + 0.5 * np.sin(2 * np.pi * (yy / N * 64 + jitter * 3.0))  # (fine scoring, 64 strokes a tile)
    grooves = np.zeros((N, N))
    r = np.random.default_rng(14)
    for _ in range(7):  # a few deep grooves, the cutter's heavier passes
        c = r.random() * N
        w = 1.5 + 2.5 * r.random()
        dist = np.abs(((yy + jitter * 18) - c + N / 2) % N - N / 2)
        grooves = np.maximum(grooves, np.clip(1 - dist / w, 0, 1))
    det = 0.42 + 0.22 * g + 0.12 * lines - 0.3 * grooves
    return det, grooves, g


def ceramic():
    d1, d2, idx = voronoi(N, 46, 21, aniso=(1.0, 1.35))
    edge = d2 - d1
    seam = np.clip(1.0 - edge / 3.2, 0, 1)
    grain = periodic_noise(N, 0.6, 22)
    r = np.random.default_rng(23)
    tone = r.random(idx.max() + 1)[idx] * 0.18  # (each plate its own tone)
    chips = (periodic_noise(N, 1.0, 24) > 0.78) & (edge < 9.0)  # (chipped edges: bites out of the plates' rims)
    cav = np.clip(seam + chips * 0.8, 0, 1)
    det = 0.5 + tone - 0.08 + 0.1 * (grain - 0.5) - 0.38 * cav
    return det, cav, grain


def dirt():
    g = norm(0.5 * periodic_noise(N, 1.1, 31) + 0.5 * periodic_noise(N, 0.3, 32))
    d1, d2, idx = voronoi(N, 140, 33)
    pebble = np.clip(1.0 - d1 / 7.0, 0, 1) ** 1.5
    r = np.random.default_rng(34)
    ptone = (r.random(idx.max() + 1)[idx] - 0.5) * 0.5
    clod = periodic_noise(N, 1.5, 35)
    grit = periodic_noise(N, 0.05, 36)
    cav = np.clip((d1 > 6.5) * (d1 < 8.5) * 0.7 + (clod < 0.25) * 0.4, 0, 1)
    det = 0.38 + 0.25 * g + pebble * (0.12 + ptone) + 0.1 * (grit - 0.5) - 0.12 * cav
    return det, cav, g


def main():
    slices = [rock(), scored(), ceramic(), dirt()]
    rows = []
    for det, cav, b in slices:
        rgb = np.stack([np.clip(det, 0, 1), np.clip(cav, 0, 1), norm(b)], axis=-1)
        rows.append((rgb * 255 + 0.5).astype(np.uint8))
    img = np.concatenate(rows, axis=0)
    out = os.path.join(ROOT, "assets", "hive", "tex")
    os.makedirs(out, exist_ok=True)
    Image.fromarray(img, "RGB").save(os.path.join(out, "tunnel_detail.png"), optimize=True)
    print("tunnel_detail.png: %d x %d, %d slices" % (img.shape[1], img.shape[0], len(slices)))


main()
