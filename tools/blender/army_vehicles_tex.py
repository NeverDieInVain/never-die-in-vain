"""Paint the army vehicles' decal atlas (assets/allies/army_atlas.png, 1024 px; GPT's road wheel and track links
from assets/allies/src/gpt/; its cells: tools/blender/army_atlas_layout.py).

  python tools/blender/army_vehicles_tex.py

1998 Imperial Japanese Army vehicle markings, stencil-plain: white turret / hull numbers, a small red sun disc, a
white unit diamond; the louvres, vision blocks, lamps and wheel faces that the low-poly faces can't carry; the resupply
trucks' plates (火気厳禁 "no naked flames", 弾薬 "ammunition") and the evacuation bus's 臨時 ("special service") board.
RGB is the decal's colour (sRGB), alpha its coverage (0: the vehicle's own paint shows).
"""
import math
import os
import sys

from PIL import Image, ImageDraw, ImageFilter, ImageFont

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import army_atlas_layout as A  # noqa: E402

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "assets", "allies", "army_atlas.png")
FONT_JP = "C:/Windows/Fonts/msgothic.ttc"
FONT_NUM = "C:/Windows/Fonts/arialbd.ttf"

S = 4  # (painted at 4x, downsampled: clean edges)
img = Image.new("RGBA", (A.W * S, A.H * S), (0, 0, 0, 0))
d = ImageDraw.Draw(img)


def R(cell):
    x0, y0, x1, y1 = cell
    return x0 * S, y0 * S, x1 * S, y1 * S


def font(path, px):
    try:
        return ImageFont.truetype(path, int(px))
    except OSError:
        return ImageFont.load_default()


def text(cell, s, fill, path, size, dy=0.0):
    x0, y0, x1, y1 = R(cell)
    f = font(path, size * S)
    bb = d.textbbox((0, 0), s, font=f)
    w, h = bb[2] - bb[0], bb[3] - bb[1]
    d.text(((x0 + x1 - w) / 2 - bb[0], (y0 + y1 - h) / 2 - bb[1] + dy * S), s, font=f, fill=fill)


WHITE = (232, 230, 218, 255)
BLACK = (18, 18, 16, 255)

# SUN: a red disc with a white rim
x0, y0, x1, y1 = R(A.SUN)
m = 3 * S
d.ellipse((x0 + m, y0 + m, x1 - m, y1 - m), fill=WHITE)
d.ellipse((x0 + m + 2 * S, y0 + m + 2 * S, x1 - m - 2 * S, y1 - m - 2 * S), fill=(176, 28, 24, 255))

# UNIT: a white diamond with a bar under it
x0, y0, x1, y1 = R(A.UNIT)
cx, cy = (x0 + x1) / 2, (y0 + y1) / 2 - 3 * S
r = 9 * S
d.polygon([(cx, cy - r), (cx + r, cy), (cx, cy + r), (cx - r, cy)], outline=WHITE, width=2 * S)
d.rectangle((cx - 2 * S, cy - 2 * S, cx + 2 * S, cy + 2 * S), fill=WHITE)
d.rectangle((x0 + 6 * S, y1 - 6 * S, x1 - 6 * S, y1 - 4 * S), fill=WHITE)

# GRILLE: dark louvres across a frame
x0, y0, x1, y1 = R(A.GRILLE)
d.rectangle((x0, y0, x1, y1), fill=(30, 31, 26, 120))
n = 14
for k in range(n):
    yy = y0 + 2 * S + k * (y1 - y0 - 4 * S) / n
    d.rectangle((x0 + 2 * S, yy, x1 - 2 * S, yy + 1.1 * S), fill=(12, 12, 10, 230))
    d.rectangle((x0 + 2 * S, yy + 1.1 * S, x1 - 2 * S, yy + 1.5 * S), fill=(70, 72, 60, 170))
d.rectangle((x0, y0, x1, y0 + S), fill=(20, 20, 18, 200))
d.rectangle((x0, y1 - S, x1, y1), fill=(20, 20, 18, 200))

# GLASS: a vision block: dark blue-green glass, a sky glint, its frame
x0, y0, x1, y1 = R(A.GLASS)
d.rectangle((x0, y0, x1, y1), fill=(22, 24, 22, 255))
d.rectangle((x0 + 3 * S, y0 + 4 * S, x1 - 3 * S, y1 - 4 * S), fill=(34, 52, 58, 255))
d.polygon([(x0 + 5 * S, y0 + 6 * S), (x0 + 14 * S, y0 + 6 * S), (x0 + 8 * S, y1 - 6 * S), (x0 + 5 * S, y1 - 6 * S)], fill=(110, 140, 150, 255))

# LAMP: a headlight: steel ring, pale glass, a lens's ribs
x0, y0, x1, y1 = R(A.LAMP)
d.ellipse((x0 + 2 * S, y0 + 2 * S, x1 - 2 * S, y1 - 2 * S), fill=(60, 62, 58, 255))
d.ellipse((x0 + 5 * S, y0 + 5 * S, x1 - 5 * S, y1 - 5 * S), fill=(214, 210, 176, 255))
for k in range(3):
    xx = x0 + (10 + 5 * k) * S
    d.line((xx, y0 + 7 * S, xx, y1 - 7 * S), fill=(176, 172, 140, 255), width=S)
d.ellipse((x0 + 9 * S, y0 + 8 * S, x0 + 14 * S, y0 + 12 * S), fill=(250, 250, 236, 255))

# TAIL: a red tail light over an amber one
x0, y0, x1, y1 = R(A.TAIL)
d.rectangle((x0 + 3 * S, y0 + 3 * S, x1 - 3 * S, y1 - 3 * S), fill=(40, 40, 36, 255))
d.rectangle((x0 + 5 * S, y0 + 5 * S, x1 - 5 * S, y0 + 15 * S), fill=(150, 26, 20, 255))
d.rectangle((x0 + 5 * S, y0 + 17 * S, x1 - 5 * S, y1 - 5 * S), fill=(196, 120, 30, 255))

# NUMBERS: white stencil numbers, 8 of them (a company's tanks)
for i, s in enumerate(["11", "12", "13", "21", "22", "23", "31", "32"]):
    text(A.NUMBERS[i], s, WHITE, FONT_NUM, 13)

# PLATE: a white plate, black numerals (the army's: no prefecture)
x0, y0, x1, y1 = R(A.PLATE)
d.rectangle((x0 + 2 * S, y0 + 2 * S, x1 - 2 * S, y1 - 2 * S), fill=WHITE, outline=BLACK, width=S)
text(A.PLATE, "00-6512", BLACK, FONT_NUM, 9)

# ROADWHEEL: tyre (dark rubber), the dished disc left clear (the paint), its rim and hub, six bolts
x0, y0, x1, y1 = R(A.ROADWHEEL)
cx, cy, rr = (x0 + x1) / 2, (y0 + y1) / 2, (x1 - x0) / 2 - S
d.ellipse((cx - rr, cy - rr, cx + rr, cy + rr), fill=(22, 22, 21, 255))
rt = rr * 0.8
d.ellipse((cx - rt, cy - rt, cx + rt, cy + rt), fill=(0, 0, 0, 0))
d.ellipse((cx - rt, cy - rt, cx + rt, cy + rt), outline=(30, 30, 26, 120), width=2 * S)
rd = rr * 0.5
d.ellipse((cx - rd, cy - rd, cx + rd, cy + rd), outline=(20, 20, 18, 110), width=S)
rh = rr * 0.27
d.ellipse((cx - rh, cy - rh, cx + rh, cy + rh), fill=(58, 60, 54, 255))
for k in range(6):
    a = k / 6 * math.tau
    bx, by = cx + math.cos(a) * rr * 0.38, cy + math.sin(a) * rr * 0.38
    d.ellipse((bx - 1.4 * S, by - 1.4 * S, bx + 1.4 * S, by + 1.4 * S), fill=(40, 40, 36, 255))
d.ellipse((cx - rh * 0.45, cy - rh * 0.45, cx + rh * 0.45, cy + rh * 0.45), fill=(24, 24, 22, 255))

# TYRE: a truck wheel: tyre with its tread's shoulder, a steel rim (olive grey), six holes, a hub
x0, y0, x1, y1 = R(A.TYRE)
cx, cy, rr = (x0 + x1) / 2, (y0 + y1) / 2, (x1 - x0) / 2 - S
d.ellipse((cx - rr, cy - rr, cx + rr, cy + rr), fill=(24, 24, 23, 255))
for k in range(28):
    a = k / 28 * math.tau
    d.line((cx + math.cos(a) * rr * 0.93, cy + math.sin(a) * rr * 0.93, cx + math.cos(a) * rr, cy + math.sin(a) * rr), fill=(12, 12, 12, 255), width=S)
d.ellipse((cx - rr * 0.82, cy - rr * 0.82, cx + rr * 0.82, cy + rr * 0.82), outline=(40, 40, 38, 255), width=S)
rt = rr * 0.6
d.ellipse((cx - rt, cy - rt, cx + rt, cy + rt), fill=(78, 82, 66, 255))
d.ellipse((cx - rt * 0.92, cy - rt * 0.92, cx + rt * 0.92, cy + rt * 0.92), outline=(50, 52, 42, 255), width=S)
for k in range(6):
    a = k / 6 * math.tau + 0.3
    bx, by = cx + math.cos(a) * rt * 0.62, cy + math.sin(a) * rt * 0.62
    d.ellipse((bx - 2.2 * S, by - 2.2 * S, bx + 2.2 * S, by + 2.2 * S), fill=(20, 20, 18, 255))
d.ellipse((cx - rt * 0.33, cy - rt * 0.33, cx + rt * 0.33, cy + rt * 0.33), fill=(58, 60, 50, 255))
for k in range(8):
    a = k / 8 * math.tau
    bx, by = cx + math.cos(a) * rt * 0.24, cy + math.sin(a) * rt * 0.24
    d.ellipse((bx - 0.9 * S, by - 0.9 * S, bx + 0.9 * S, by + 0.9 * S), fill=(30, 30, 28, 255))

# HAZARD: yellow / black diagonals
x0, y0, x1, y1 = R(A.HAZARD)
hz = Image.new("RGBA", (x1 - x0, y1 - y0), (204, 160, 30, 255))  # (its own picture: the stripes clipped to the cell)
hd = ImageDraw.Draw(hz)
w = 8 * S
for k in range(-4, 8):
    xx = k * 2 * w
    hd.polygon([(xx, y1 - y0), (xx + w, y1 - y0), (xx + w + (y1 - y0), 0), (xx + (y1 - y0), 0)], fill=(20, 20, 18, 255))
img.paste(hz, (x0, y0))

# FIRE: the bowser's red plate (火気厳禁) ; AMMO: a yellow band (弾薬) ; DEST: the bus board (臨時)
x0, y0, x1, y1 = R(A.FIRE)
d.rectangle((x0 + S, y0 + S, x1 - S, y1 - S), fill=(168, 30, 22, 255), outline=WHITE, width=S)
text(A.FIRE, "火気厳禁", WHITE, FONT_JP, 13)
x0, y0, x1, y1 = R(A.AMMO)
d.rectangle((x0, y0, x1, y1), fill=(204, 160, 30, 255))
text(A.AMMO, "弾  薬", BLACK, FONT_JP, 12)
x0, y0, x1, y1 = R(A.DEST)
d.rectangle((x0, y0, x1, y1), fill=(16, 16, 14, 255))
text(A.DEST, "臨時", (255, 150, 40, 255), FONT_JP, 12)

# BUSWIN: the bus's side windows: dark glass in rubber, pillars, a light curtain line along the top
x0, y0, x1, y1 = R(A.BUSWIN)
d.rectangle((x0, y0, x1, y1), fill=(28, 30, 30, 255))
n = 8
for k in range(n):
    xa = x0 + k * (x1 - x0) / n + 2 * S
    xb = x0 + (k + 1) * (x1 - x0) / n - 2 * S
    d.rectangle((xa, y0 + 3 * S, xb, y1 - 3 * S), fill=(40, 56, 62, 255))
    d.rectangle((xa, y0 + 3 * S, xb, y0 + 8 * S), fill=(150, 146, 128, 255))  # the curtains, tied up
    d.polygon([(xa + 3 * S, y1 - 4 * S), (xa + 9 * S, y0 + 9 * S), (xa + 12 * S, y0 + 9 * S), (xa + 6 * S, y1 - 4 * S)], fill=(84, 106, 112, 255))

# TRACK: the links side on: dark steel, rubber pads, pins
x0, y0, x1, y1 = R(A.TRACK)
d.rectangle((x0, y0, x1, y1), fill=(30, 29, 27, 255))
n = 40
for k in range(n):
    xa = x0 + k * (x1 - x0) / n
    d.rectangle((xa, y0, xa + 0.8 * S, y1), fill=(14, 14, 13, 255))
    d.rectangle((xa + 1.2 * S, y0 + 4 * S, xa + 2.4 * S, y1 - 4 * S), fill=(52, 50, 46, 255))

# CANVAS: folds (soft dark bands, partly clear), the ropes and eyelets along the bottom, the hoops showing through
x0, y0, x1, y1 = R(A.CANVAS)
for k in range(6):
    xa = x0 + (k + 0.5) * (x1 - x0) / 6
    d.rectangle((xa - 2 * S, y0, xa + 2 * S, y1), fill=(30, 28, 18, 70))  # the hoops under it
for k in range(18):
    xa = x0 + (k + 0.3) * (x1 - x0) / 18
    d.line((xa, y0 + 4 * S, xa + 3 * S, y1 - 6 * S), fill=(20, 20, 12, 40), width=3 * S)
d.rectangle((x0, y1 - 6 * S, x1, y1 - 4 * S), fill=(40, 36, 24, 160))
for k in range(16):
    xa = x0 + (k + 0.5) * (x1 - x0) / 16
    d.line((xa, y1 - 5 * S, xa + 2 * S, y1), fill=(60, 54, 36, 220), width=S)
    d.ellipse((xa - S, y1 - 6 * S, xa + S, y1 - 4 * S), fill=(120, 120, 110, 220))

# VENT: a small louvre
x0, y0, x1, y1 = R(A.VENT)
d.rectangle((x0 + S, y0 + S, x1 - S, y1 - S), fill=(26, 26, 22, 200))
for k in range(8):
    yy = y0 + 3 * S + k * (y1 - y0 - 6 * S) / 8
    d.rectangle((x0 + 3 * S, yy, x1 - 3 * S, yy + 1.5 * S), fill=(76, 78, 64, 230))

# WINDSCREEN / BUSFRONT / CAB_SIDE: glass in a dark frame, wipers, the sky's glint
for cell, split in ((A.WINDSCREEN, True), (A.BUSFRONT, False), (A.CAB_SIDE, False)):
    x0, y0, x1, y1 = R(cell)
    d.rectangle((x0, y0, x1, y1), fill=(24, 24, 22, 255))
    if split:
        xm = (x0 + x1) / 2
        d.rectangle((x0 + 2 * S, y0 + 2 * S, xm - S, y1 - 2 * S), fill=(40, 58, 64, 255))
        d.rectangle((xm + S, y0 + 2 * S, x1 - 2 * S, y1 - 2 * S), fill=(40, 58, 64, 255))
    else:
        d.rectangle((x0 + 2 * S, y0 + 2 * S, x1 - 2 * S, y1 - 2 * S), fill=(40, 58, 64, 255))
    d.polygon([(x0 + 6 * S, y1 - 3 * S), (x0 + 16 * S, y0 + 3 * S), (x0 + 22 * S, y0 + 3 * S), (x0 + 12 * S, y1 - 3 * S)], fill=(92, 114, 120, 255))
    d.line((x0 + 10 * S, y1 - 3 * S, x0 + 24 * S, y1 - 9 * S), fill=(14, 14, 12, 255), width=S)
    if split:
        d.line((x1 - 22 * S, y1 - 3 * S, x1 - 8 * S, y1 - 9 * S), fill=(14, 14, 12, 255), width=S)

# Written at OUT_PX (4x the layout's 256: the cells are the same fractions, so no mesh changes; 2026-11-20).
OUT_PX = 1024
K = OUT_PX // A.W
img = img.convert("RGBa").resize((OUT_PX, OUT_PX), Image.LANCZOS).convert("RGBA")  # (premultiplied: no dark fringes)

# GPT's painted road wheel and track links (the Developer 2026-11-20: "give ours textures for the armor, wheels,
# tracks ... from gpt"), over the PIL ones. Sources: assets/allies/src/gpt/.
GPT = os.path.join(ROOT, "assets", "allies", "src", "gpt")


def cell_px(cell):
    return tuple(v * K for v in cell)


def gpt_roadwheel():
    """The wheel cut off its magenta key, cropped to its circle and fitted to A.disc()'s radius in the cell."""
    import numpy as np
    src = Image.open(os.path.join(GPT, "tank-roadwheel-face.png")).convert("RGB")
    a = np.asarray(src).astype(np.float32)
    key = (a[..., 0] > 200) & (a[..., 1] < 90) & (a[..., 2] > 200)
    ys, xs = np.where(~key)
    x0, x1, y0, y1 = xs.min(), xs.max() + 1, ys.min(), ys.max() + 1
    cx, cy, r = (x0 + x1) / 2, (y0 + y1) / 2, max(x1 - x0, y1 - y0) / 2
    yy, xx = np.mgrid[0:a.shape[0], 0:a.shape[1]]
    dist = np.sqrt((xx + 0.5 - cx) ** 2 + (yy + 0.5 - cy) ** 2)
    alpha = np.clip((r - 6.0 - dist) / 2.0, 0, 1)  # (a clean circle, no magenta fringe)
    # (GPT's olive is a pale grey-green next to the hull: its disc matched per channel to the hull's OLIVE paint, the
    # tyre's blue cast going with it)
    disc = (dist < r * 0.7) & ~key
    gain = np.array([0.33, 0.36, 0.22]) * 255.0 / a[disc].mean(0)
    a = np.clip(a * gain, 0, 255)
    rgba = np.dstack([a, alpha * 255]).astype(np.uint8)
    w = Image.fromarray(rgba, "RGBA").crop((int(cx - r), int(cy - r), int(cx + r), int(cy + r)))
    c = cell_px(A.ROADWHEEL)
    side = c[2] - c[0]
    d = int(round((side * 0.5 - 0.8 * K) * 2))  # (A.disc's radius)
    w = w.convert("RGBa").resize((d, d), Image.LANCZOS).convert("RGBA")
    out = Image.new("RGBA", (side, side), (0, 0, 0, 0))
    out.alpha_composite(w, ((side - d) // 2, (side - d) // 2))
    return out


def gpt_track(pitch_m=0.55, band_len=7.6):
    """One link of GPT's strip (its pitch found by matching the strip against itself), cut where the wrap shows least,
    repeated so a link is ~pitch_m along army_vehicles.py's band (the cell spans band_len metres), squeezed to the cell."""
    import numpy as np
    a = np.asarray(Image.open(os.path.join(GPT, "tank-track-strip.png")).convert("RGB")).astype(np.float32)
    lum = a.mean(2)
    bgv = lum[5, a.shape[1] // 2]
    rows = np.where((np.abs(lum - bgv) > 10).mean(1) > 0.5)[0]
    y0 = y1 = rows[0]
    for y in rows[1:]:  # (the first strip: its rows, gaps of a few px allowed)
        if y - y1 > 8:
            break
        y1 = y
    s = lum[y0:y1 + 1]
    pitch = min(range(110, 200), key=lambda k: np.abs(s[:, :-k] - s[:, k:]).mean())
    x0 = min(range(0, a.shape[1] - pitch - 1), key=lambda x: np.abs(s[:, x] - s[:, x + pitch]).mean())
    cut = a[y0:y1 + 1, x0:x0 + pitch].copy()
    cut[np.abs(cut.mean(2) - bgv) < 6] = (38, 37, 35)  # (the background between the end connectors: dark gaps)
    link = Image.fromarray(cut.astype(np.uint8), "RGB")
    n = max(1, round(band_len / pitch_m))
    strip = Image.new("RGB", (pitch * n, link.height))
    for i in range(n):
        strip.paste(link, (i * pitch, 0))
    c = cell_px(A.TRACK)
    return strip.resize((c[2] - c[0], c[3] - c[1]), Image.LANCZOS).convert("RGBA")


for cell, tile in ((A.ROADWHEEL, gpt_roadwheel()), (A.TRACK, gpt_track())):
    c = cell_px(cell)
    img.paste((0, 0, 0, 0), c)
    img.alpha_composite(tile, (c[0], c[1]))

# CLEAR stays transparent (no decal): every plain face samples it
img.paste((0, 0, 0, 0), cell_px(A.CLEAR))
os.makedirs(os.path.dirname(OUT), exist_ok=True)
img.save(OUT)
print("ATLAS wrote", OUT)
