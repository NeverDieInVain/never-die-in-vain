"""Lounge seats: chibi-sized chairs and the seat "fronts" drawn over seated pilots.

  python tools/lounge_props/seats.py

Reads the room art as it was at commit 38b2568 (before this pass) and writes:
  assets/lounge/briefing.png    the briefing room with its eight big armchairs painted out
  assets/lounge/brief_chair.png one of those armchairs at half size (chibi scale), seen from
                                behind with its shadow: lounge.gd stands one on every briefing seat,
                                y-sorted in front of whoever sits in it
  assets/lounge/hub_fronts.png  the mess table top and the chair backs of its south row, cut out
                                of the hub art (transparent elsewhere): drawn over the pilots
                                seated behind them (the table over the laps of the north and side
                                rows, the chair backs over the backs of the south row)
  assets/lounge/office_fronts.png  the C.O.'s desk, over the captain sitting behind it
Needs Pillow, numpy and scipy.
"""
import io
import os
import subprocess

import numpy as np
from PIL import Image
from scipy import ndimage

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
BASE = "38b2568"
OUT = os.path.join(ROOT, "assets", "lounge")


def original(name: str) -> np.ndarray:
    data = subprocess.run(["git", "show", "%s:assets/lounge/%s" % (BASE, name)], cwd=ROOT, capture_output=True, check=True).stdout
    return np.asarray(Image.open(io.BytesIO(data)).convert("RGB")).astype(np.float64)


def lum(a: np.ndarray) -> np.ndarray:
    return a.mean(2)


def fill(img: np.ndarray, mask: np.ndarray, rng: np.random.Generator) -> np.ndarray:
    """Paint the masked pixels with the floor around them: row/column interpolation, then a
    Laplace relax, then a little grain so it doesn't read as a smear."""
    out = img.copy()
    ys, xs = np.nonzero(mask)
    y0, y1, x0, x1 = ys.min() - 2, ys.max() + 3, xs.min() - 2, xs.max() + 3
    sub = out[y0:y1, x0:x1]
    m = mask[y0:y1, x0:x1]
    h, w = m.shape
    guess = np.zeros_like(sub)
    for y in range(h):
        row = m[y]
        if row.any():
            known = np.nonzero(~row)[0]
            for c in range(3):
                guess[y, :, c] = np.interp(np.arange(w), known, sub[y, known, c])
    gcol = np.zeros_like(sub)
    for x in range(w):
        col = m[:, x]
        if col.any():
            known = np.nonzero(~col)[0]
            for c in range(3):
                gcol[:, x, c] = np.interp(np.arange(h), known, sub[known, x, c])
    # rows that end on the yellow floor paint would smear it sideways: those take the column fill
    # only (which carries the painted lines on through)
    yellow = (sub[..., 0] - sub[..., 2]) > 45
    wh = np.full((h, w), 0.5)
    for y in range(h):
        row = m[y]
        if row.any():
            known = np.nonzero(~row)[0]
            near = np.concatenate([known[:3], known[-3:]]) if known.size else known
            for x in np.nonzero(row)[0]:
                lo = known[known < x]
                hi = known[known > x]
                ends = ([lo[-1]] if lo.size else []) + ([hi[0]] if hi.size else [])
                if any(yellow[y, max(0, e - 2):e + 3].any() for e in ends):
                    wh[y, x] = 0.0
    wm = wh[..., None]
    blend = guess * wm + gcol * (1.0 - wm)
    sub[m] = blend[m]
    grain = rng.normal(0.0, 2.2, (h, w, 1))
    sub[m] += np.repeat(grain, 3, 2)[m]
    out[y0:y1, x0:x1] = sub
    return out


def save(a: np.ndarray, name: str) -> None:
    mode = "RGBA" if a.shape[2] == 4 else "RGB"
    Image.fromarray(np.clip(np.round(a), 0, 255).astype(np.uint8), mode).save(os.path.join(OUT, name), optimize=True)
    print("wrote", name)


# --- the briefing room: paint the eight armchairs out, keep one at half size ---------------

CHAIRS = [(488, 513, 593, 621), (633, 513, 738, 620), (800, 513, 906, 621), (944, 513, 1049, 619),
          (491, 644, 598, 752), (634, 644, 740, 753), (799, 644, 905, 753), (939, 643, 1046, 753)]


def briefing() -> None:
    img = original("briefing.png")
    L = lum(img)
    rng = np.random.default_rng(3)
    out = img.copy()
    keep = None
    for i, (x0, y0, x1, y1) in enumerate(CHAIRS):
        box = np.zeros(L.shape, bool)
        box[y0 - 10:y1 + 14, x0 - 12:x1 + 10] = True
        dark = (L < 112) & box  # the chair and its shadow
        lab, n = ndimage.label(dark)
        core = np.zeros_like(dark)
        for k in range(1, n + 1):
            part = lab == k
            ys, xs = np.nonzero(part)
            if part.sum() > 40 or (xs.min() >= x0 - 4 and xs.max() <= x1 + 4):
                core |= part
        core = ndimage.binary_fill_holes(core)
        mask = ndimage.binary_dilation(core, iterations=3) & box
        if i == 1:
            keep = (core, (x0, y0, x1, y1))
        out = fill(out, mask, rng)
    save(out, "briefing.png")

    # the kept chair: its own pixels (dark and blue-ish, not the brown-grey shadow), then halved
    core, (x0, y0, x1, y1) = keep
    floor = out
    rgb = img[y0:y1 + 1, x0:x1 + 1]
    fl = floor[y0:y1 + 1, x0:x1 + 1]
    # the shadow is the chair's own silhouette cast D px down-left (its blue-grey matches the
    # chair's lit metal, so go by shape): a chair pixel has more chair-or-shadow D px down-left
    D = 8
    c = core[y0 - D:y1 + 1 + D, x0 - D:x1 + 1 + D]
    chair = c[D:-D, D:-D] & c[2 * D:, :-2 * D]
    chair = ndimage.binary_fill_holes(ndimage.binary_opening(chair, iterations=1))
    h, w = chair.shape
    rgba = np.zeros((h, w, 4))
    rgba[..., :3] = rgb
    rgba[..., 3] = chair * 255.0
    small = Image.fromarray(rgba.astype(np.uint8), "RGBA").resize((round(w * 0.5), round(h * 0.5)), Image.LANCZOS)
    s = np.asarray(small).astype(np.float64)
    a = s[..., 3] >= 110
    s[..., 3] = a * 255.0
    # a soft drop shadow down-left, like the room's lighting
    sh, sw = a.shape
    pad = 6
    canvas = np.zeros((sh + pad, sw + pad + 1, 4))
    shadow = np.zeros((sh + pad, sw + pad + 1))
    shadow[pad - 1:pad - 1 + sh, 0:sw] = a  # (shifted down and left: canvas x starts pad to the left)
    shadow = ndimage.gaussian_filter(shadow.astype(np.float64), 1.2) * 0.42
    canvas[..., 3] = shadow * 255.0
    body = np.zeros_like(canvas)
    body[0:sh, pad:pad + sw] = s
    ba = body[..., 3:4] / 255.0
    canvas[..., :3] = body[..., :3] * ba + 0.0
    canvas[..., 3:4] = (ba + canvas[..., 3:4] / 255.0 * (1.0 - ba)) * 255.0
    nz = canvas[..., 3:4] > 0
    canvas[..., :3] = np.where(nz, canvas[..., :3] / np.maximum(canvas[..., 3:4] / 255.0, 1e-6), 0.0)
    save(canvas, "brief_chair.png")
    print("brief_chair size", canvas.shape[1], canvas.shape[0], "(chair body at x %d.., %dx%d)" % (pad, sw, sh))


# --- the fronts: pixels cut out of the art to draw over seated pilots ----------------------

def cutout(img: np.ndarray, mask: np.ndarray) -> np.ndarray:
    rgba = np.zeros(img.shape[:2] + (4,))
    rgba[..., :3] = np.where(mask[..., None], img, 0.0)
    rgba[..., 3] = mask * 255.0
    return rgba


HUB_TABLE = (652, 402, 884, 611)  # the table top and its edge (x0, y0, x1, y1 inclusive)
HUB_SOUTH_CHAIRS = [(664, 611, 726, 674), (737, 611, 799, 674), (812, 611, 874, 674)]


def hub() -> None:
    img = original("hub.png")
    L = lum(img)
    mask = np.zeros(L.shape, bool)
    x0, y0, x1, y1 = HUB_TABLE
    mask[y0:y1 + 1, x0:x1 + 1] = True
    for x0, y0, x1, y1 in HUB_SOUTH_CHAIRS:
        box = np.zeros_like(mask)
        box[y0:y1 + 1, x0:x1 + 1] = True
        dark = (L < 92) & box
        dark = ndimage.binary_fill_holes(ndimage.binary_closing(dark, iterations=2)) & box
        lab, n = ndimage.label(dark)
        if n:
            sizes = ndimage.sum(dark, lab, range(1, n + 1))
            dark = lab == (1 + int(np.argmax(sizes)))
        mask |= dark
    save(cutout(img, mask), "hub_fronts.png")


OFFICE_DESK = (553, 308, 919, 503)


def office() -> None:
    img = original("office.png")
    L = lum(img)
    x0, y0, x1, y1 = OFFICE_DESK
    box = np.zeros(L.shape, bool)
    box[y0:y1 + 1, x0:x1 + 1] = True
    floorish = (np.abs(img[..., 0] - img[..., 2]) < 14) & (L > 95)  # the grey floor round the corners
    lab, n = ndimage.label(box & ~floorish)
    sizes = ndimage.sum(box & ~floorish, lab, range(1, n + 1))
    desk = ndimage.binary_fill_holes(lab == (1 + int(np.argmax(sizes))))
    save(cutout(img, desk), "office_fronts.png")


if __name__ == "__main__":
    briefing()
    hub()
    office()
