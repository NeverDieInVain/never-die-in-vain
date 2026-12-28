"""Bake assets/sky/billows3d.png: a 3D noise for the volumetric cumulus' billows (SKY QUALITY HIGH,
shaders/sky.gdshaderinc vol_den), a tileable 96^3 volume stored as 12 x 8 slices of 96 x 96 (imported as a Texture3D).

  R: round lobes (a sphere-cap profile on the Worley F1 distance: 1 at a lobe's heart, 0 in the creases between
     lobes), 5 cells across
  G: the same, 10 cells across (smaller billows on them)
  B: the same, 20 cells across (the finest cauliflower)
  A: 255

Usage: python tools/bake_billow_noise3d.py
"""
import numpy as np
from PIL import Image
from pathlib import Path

N = 96
SX, SY = 12, 8  # 12 x 8 slices = 96


def worley(cells: int, seed: int) -> np.ndarray:
    rng = np.random.default_rng(seed)
    pts = rng.random((cells, cells, cells, 3))  # one feature point per cell, in cell units
    g = (np.arange(N) + 0.5) / N * cells
    x, y, z = np.meshgrid(g, g, g, indexing="ij")
    cx, cy, cz = np.floor(x).astype(int), np.floor(y).astype(int), np.floor(z).astype(int)
    best = np.full(x.shape, 1e9)
    for dx in (-1, 0, 1):
        for dy in (-1, 0, 1):
            for dz in (-1, 0, 1):
                nx, ny, nz = cx + dx, cy + dy, cz + dz
                p = pts[nx % cells, ny % cells, nz % cells]
                d = (nx + p[..., 0] - x) ** 2 + (ny + p[..., 1] - y) ** 2 + (nz + p[..., 2] - z) ** 2
                best = np.minimum(best, d)
    d = np.sqrt(best) / 0.75  # (cell units: the borders between cells lie ~0.5-0.8 from their points)
    return np.sqrt(np.clip(1.0 - d * d, 0.0, 1.0))  # a sphere cap: round lobes, sharp creases


def main() -> None:
    r = worley(5, 11)
    g = worley(10, 23)
    b = worley(20, 37)
    vol = np.stack([r, g, b, np.ones_like(r)], axis=-1)
    vol = (np.clip(vol, 0.0, 1.0) * 255.0 + 0.5).astype(np.uint8)  # [x, y, z, c]
    img = np.zeros((N * SY, N * SX, 4), np.uint8)
    for z in range(N):
        sx, sy = z % SX, z // SX
        img[sy * N:(sy + 1) * N, sx * N:(sx + 1) * N] = vol[:, :, z].transpose(1, 0, 2)  # rows = y, cols = x
    out = Path(__file__).resolve().parent.parent / "assets" / "sky" / "billows3d.png"
    Image.fromarray(img, "RGBA").save(out)
    print("wrote", out)


if __name__ == "__main__":
    main()
