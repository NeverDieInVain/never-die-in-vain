"""Bakes the TSF armour's detail textures (shaders/mech.gdshader).

  python tools/bake_tsf_detail.py

Writes (both tile / sample cleanly, both tiny, both original):
  assets/tsf/armour_noise.png  128x128 RGBA, seamless, one tile = 2 m of armour:
      R  mottling (soft fbm): plate tone, grime amount, scorch shapes
      G  vertical streaks (long in y, thin in x): rain / soot / hydraulic-fluid runs
      B  chip noise (blotchy, mid frequency): where edge wear breaks through the paint
      A  scratches (thin short strokes): bare-metal scuffs
  assets/tsf/stencils.png      256x256 RGBA, 2 x 4 cells of 128x64 (0.48 x 0.24 m on the armour):
      white + alpha maintenance stencils in a home-made 5x7 block font (NO STEP, CAUTION,
      LIFT, the serial plate, RESCUE, FUEL, a hazard band, JET BLAST). The shader colours them
      dark or light against the paint underneath.
  assets/tsf/gun_stencils.png  256x128 RGBA, 2 x 2 cells of 128x64, for the shoulder autocannon
      (shaders/gun_metal.gdshader): AC120 / 120MM, forward chevrons + KEEP CLEAR, the gun's serial
      plate, the drum's HE 120MM ammo band. Same font, same white + alpha.
      (python tools/bake_tsf_detail.py gun   writes only this one)
Panel lines, rivets, edge wear and the bevel catch-light are worked out in the shader per box
face (they need the face's size, which a tiling texture can't know). Needs Pillow, numpy, scipy.
"""
import os
import sys

import numpy as np
from PIL import Image
from scipy import ndimage

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
OUT = os.path.join(ROOT, "assets", "tsf")
RNG = np.random.default_rng(1998)


def norm(a: np.ndarray, lo=1.0, hi=99.0) -> np.ndarray:
    a0, a1 = np.percentile(a, lo), np.percentile(a, hi)
    return np.clip((a - a0) / max(a1 - a0, 1e-6), 0.0, 1.0)


def blur(a: np.ndarray, sigma) -> np.ndarray:
    return ndimage.gaussian_filter(a, sigma, mode="wrap")


def noise_tex(n: int = 128) -> np.ndarray:
    # R: fbm, a few octaves of wrapped blurred white noise
    r = sum(blur(RNG.random((n, n)), s) * w for s, w in [(16, 1.0), (8, 0.6), (4, 0.35), (2, 0.2)])
    r = norm(r)
    # G: streaks, long vertical runs with a soft head
    g = blur(RNG.random((n, n)), (14, 0.7)) + 0.4 * blur(RNG.random((n, n)), (5, 0.6))
    g = norm(g, 2, 99.5) ** 1.6
    # B: chip noise, blotchy
    b = blur(RNG.random((n, n)), 1.6) * 0.6 + blur(RNG.random((n, n)), 4.0) * 1.0
    b = norm(b)
    # A: scratches, thin strokes wrapping round the tile
    a = np.zeros((n, n))
    for _ in range(46):
        x, y = RNG.random(2) * n
        ang = RNG.normal(0.35, 0.5) + (np.pi if RNG.random() < 0.5 else 0.0)
        length = RNG.uniform(4, 18)
        strength = RNG.uniform(0.5, 1.0)
        for t in np.linspace(0, length, int(length * 3)):
            px, py = int(x + np.cos(ang) * t) % n, int(y + np.sin(ang) * t) % n
            a[py, px] = max(a[py, px], strength)
    a = np.clip(blur(a, 0.45) * 2.2, 0, 1)
    return np.dstack([r, g, b, a])


# --- stencils ---------------------------------------------------------------------------------

FONT = {  # 5x7, rows top to bottom
    "A": ["01110", "10001", "10001", "11111", "10001", "10001", "10001"],
    "B": ["11110", "10001", "10001", "11110", "10001", "10001", "11110"],
    "C": ["01111", "10000", "10000", "10000", "10000", "10000", "01111"],
    "D": ["11110", "10001", "10001", "10001", "10001", "10001", "11110"],
    "E": ["11111", "10000", "10000", "11110", "10000", "10000", "11111"],
    "F": ["11111", "10000", "10000", "11110", "10000", "10000", "10000"],
    "G": ["01111", "10000", "10000", "10011", "10001", "10001", "01111"],
    "H": ["10001", "10001", "10001", "11111", "10001", "10001", "10001"],
    "I": ["11111", "00100", "00100", "00100", "00100", "00100", "11111"],
    "J": ["00111", "00010", "00010", "00010", "00010", "10010", "01100"],
    "L": ["10000", "10000", "10000", "10000", "10000", "10000", "11111"],
    "K": ["10001", "10010", "10100", "11000", "10100", "10010", "10001"],
    "M": ["10001", "11011", "10101", "10101", "10001", "10001", "10001"],
    "N": ["10001", "11001", "10101", "10011", "10001", "10001", "10001"],
    "O": ["01110", "10001", "10001", "10001", "10001", "10001", "01110"],
    "P": ["11110", "10001", "10001", "11110", "10000", "10000", "10000"],
    "R": ["11110", "10001", "10001", "11110", "10100", "10010", "10001"],
    "S": ["01111", "10000", "10000", "01110", "00001", "00001", "11110"],
    "T": ["11111", "00100", "00100", "00100", "00100", "00100", "00100"],
    "U": ["10001", "10001", "10001", "10001", "10001", "10001", "01110"],
    "X": ["10001", "01010", "00100", "00100", "00100", "01010", "10001"],
    "Y": ["10001", "10001", "01010", "00100", "00100", "00100", "00100"],
    "0": ["01110", "10011", "10101", "10101", "10101", "11001", "01110"],
    "1": ["00100", "01100", "00100", "00100", "00100", "00100", "01110"],
    "2": ["01110", "10001", "00001", "00110", "01000", "10000", "11111"],
    "3": ["11110", "00001", "00001", "01110", "00001", "00001", "11110"],
    "4": ["00010", "00110", "01010", "10010", "11111", "00010", "00010"],
    "7": ["11111", "00001", "00010", "00100", "01000", "01000", "01000"],
    "8": ["01110", "10001", "10001", "01110", "10001", "10001", "01110"],
    "-": ["00000", "00000", "00000", "11111", "00000", "00000", "00000"],
    ".": ["00000", "00000", "00000", "00000", "00000", "00000", "00100"],
    "!": ["00100", "00100", "00100", "00100", "00100", "00000", "00100"],
    " ": ["00000"] * 7,
}


def text(cell: np.ndarray, s: str, x: int, y: int, px: int) -> int:
    """Stamp s at (x, y) with px-sized font pixels; returns the x after it."""
    for ch in s:
        g = FONT[ch]
        for r in range(7):
            for c in range(5):
                if g[r][c] == "1":
                    cell[y + r * px:y + (r + 1) * px, x + c * px:x + (c + 1) * px] = 1.0
        x += 6 * px
    return x


def text_w(s: str, px: int) -> int:
    return len(s) * 6 * px - px


def centred(cell: np.ndarray, s: str, y: int, px: int) -> None:
    text(cell, s, (cell.shape[1] - text_w(s, px)) // 2, y, px)


def rect(cell, x0, y0, x1, y1, t=2):
    cell[y0:y0 + t, x0:x1] = 1
    cell[y1 - t:y1, x0:x1] = 1
    cell[y0:y1, x0:x0 + t] = 1
    cell[y0:y1, x1 - t:x1] = 1


def stencils() -> np.ndarray:
    W, H = 128, 64
    cells = []

    c = np.zeros((H, W))  # 0: NO STEP, boxed
    c[6:10, 2:126] = 1
    c[54:58, 2:126] = 1
    centred(c, "NO STEP", 21, 3)
    cells.append(c)

    c = np.zeros((H, W))  # 1: warning triangle + CAUTION
    yy, xx = np.mgrid[0:H, 0:W]
    tri_out = (yy > 10) & (yy < 54) & (np.abs(xx - 19) < (yy - 10) * 0.42)
    tri_in = (yy > 22) & (yy < 49) & (np.abs(xx - 19) < (yy - 22) * 0.42 - 1)
    c[tri_out & ~tri_in] = 1
    c[28:42, 18:21] = 1
    c[45:48, 18:21] = 1
    text(c, "CAUTION", 41, 18, 2)
    text(c, "HYD 21", 41, 36, 2)
    cells.append(c)

    c = np.zeros((H, W))  # 2: lifting point
    d = np.hypot(yy - 32, xx - 27)
    c[(d > 15) & (d < 20)] = 1
    c[(np.abs(yy - 32) < 2) & (d < 26)] = 1
    c[(np.abs(xx - 27) < 2) & (d < 26)] = 1
    text(c, "LIFT", 57, 14, 3)
    text(c, "20T", 57, 40, 2)
    cells.append(c)

    c = np.zeros((H, W))  # 3: serial plate
    rect(c, 4, 6, 124, 58, 2)
    c[30:32, 4:124] = 1
    centred(c, "TSF-03C", 12, 2)
    centred(c, "NO.0412-8", 38, 2)
    cells.append(c)

    c = np.zeros((H, W))  # 4: RESCUE + arrow
    text(c, "RESCUE", 6, 8, 3)
    c[42:46, 8:96] = 1
    for i in range(10):  # arrow head pointing right
        c[44 - i:44 + i + 2, 96 + (9 - i) * 2:98 + (9 - i) * 2] = 1
    cells.append(c)

    c = np.zeros((H, W))  # 5: FUEL point
    rect(c, 4, 10, 48, 54, 3)
    d = np.hypot(yy - 32, xx - 26)
    c[d < 11] = 1
    c[d < 6] = 0
    text(c, "FUEL", 54, 12, 3)
    text(c, "JP-4", 54, 40, 2)
    cells.append(c)

    c = np.zeros((H, W))  # 6: hazard band with a clear centre label
    band = (((xx + yy) // 10) % 2 == 0) & ((yy < 16) | (yy >= 48))
    c[band] = 1
    centred(c, "DANGER", 21, 3)
    cells.append(c)

    c = np.zeros((H, W))  # 7: JET BLAST with chevrons
    centred(c, "JET BLAST", 8, 2)
    for k in range(4):  # chevrons pointing down
        x0 = 20 + k * 24
        for i in range(10):
            c[30 + i:33 + i, x0 + i:x0 + i + 3] = 1
            c[30 + i:33 + i, x0 + 18 - i:x0 + 21 - i] = 1
    cells.append(c)

    atlas = np.zeros((H * 4, W * 2))
    for i, cell in enumerate(cells):
        cx, cy = i % 2, i // 2
        atlas[cy * H:(cy + 1) * H, cx * W:(cx + 1) * W] = cell
    # A touch of wear: the odd pixel of a stencil missing (spray paint on old armour)
    holes = blur(RNG.random(atlas.shape), 1.0)
    atlas[holes > np.percentile(holes, 93)] *= 0.25
    return atlas


def gun_stencils() -> np.ndarray:
    W, H = 128, 64
    yy, xx = np.mgrid[0:H, 0:W]
    cells = []

    c = np.zeros((H, W))  # 0: the gun's type, and its calibre under a rule
    centred(c, "AC120", 6, 4)
    c[38:41, 10:118] = 1
    centred(c, "120MM", 46, 2)
    cells.append(c)

    c = np.zeros((H, W))  # 1: chevrons pointing UP the cell (on the cover's top: toward the muzzle)
    centred(c, "KEEP CLEAR", 46, 2)
    for k in range(3):
        x0 = 22 + k * 40
        for i in range(17):  # a thick chevron, its point at the top
            c[4 + i:10 + i, max(x0 - i - 3, 0):x0 - i + 3] = 1
            c[4 + i:10 + i, x0 + i - 3:x0 + i + 3] = 1
    cells.append(c)

    c = np.zeros((H, W))  # 2: serial plate
    rect(c, 4, 4, 124, 60, 2)
    c[31:33, 4:124] = 1
    centred(c, "S.0731-48", 12, 2)
    centred(c, "LOT 12", 40, 2)
    cells.append(c)

    c = np.zeros((H, W))  # 3: ammunition band: HE, the calibre, a hazard stripe either side
    band = (((xx + yy) // 8) % 2 == 0) & ((xx < 18) | (xx >= 110))
    c[band] = 1
    centred(c, "HE", 6, 4)
    centred(c, "120MM", 42, 2)
    cells.append(c)

    atlas = np.zeros((H * 2, W * 2))
    for i, cell in enumerate(cells):
        cx, cy = i % 2, i // 2
        atlas[cy * H:(cy + 1) * H, cx * W:(cx + 1) * W] = cell
    rng = np.random.default_rng(120)  # (its own: the armour's textures stay as they are)
    holes = ndimage.gaussian_filter(rng.random(atlas.shape), 1.0, mode="wrap")
    atlas[holes > np.percentile(holes, 94)] *= 0.25
    return atlas


def save_stencil(s: np.ndarray, name: str) -> None:
    a = (s * 255).round().astype(np.uint8)
    rgba = np.dstack([np.full_like(a, 255)] * 3 + [a])
    Image.fromarray(rgba, "RGBA").save(os.path.join(OUT, name))


def main() -> None:
    os.makedirs(OUT, exist_ok=True)
    if "gun" in sys.argv[1:]:
        save_stencil(gun_stencils(), "gun_stencils.png")
        print("wrote", os.path.join(OUT, "gun_stencils.png"))
        return
    n = noise_tex()
    Image.fromarray((n * 255).round().astype(np.uint8), "RGBA").save(os.path.join(OUT, "armour_noise.png"))
    s = stencils()
    a = (s * 255).round().astype(np.uint8)
    rgba = np.dstack([np.full_like(a, 255)] * 3 + [a])
    Image.fromarray(rgba, "RGBA").save(os.path.join(OUT, "stencils.png"))
    save_stencil(gun_stencils(), "gun_stencils.png")
    print("wrote", os.path.join(OUT, "armour_noise.png"), os.path.join(OUT, "stencils.png"), os.path.join(OUT, "gun_stencils.png"))


if __name__ == "__main__":
    main()
