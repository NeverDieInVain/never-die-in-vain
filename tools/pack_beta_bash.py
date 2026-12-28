"""Pack the BETA-BASH creature atlas (assets/lounge/beta_bash.png, 6 x 7 cells of 192 x 170).

Cells 0-11: the original 4 x 3 sheet; 12-41: the reward cards' sheets (GPT art room, styled on
the original sheet). Missing sheets get placeholder cells (an element-coloured disc + initial).
Usage (from the project root):
  python tools/pack_beta_bash.py orig.png [sheet1.png 4x3] [sheet2.png 4x3] [sheet3.png 3x2]
"""
import json
import sys

from PIL import Image, ImageDraw, ImageFont

CW, CH, COLS, ROWS = 192, 170, 6, 7
BG = (239, 235, 228)
LINE = (28, 34, 58)


def cells(path, cols, rows, n, trim=0.025):
    im = Image.open(path).convert("RGB")
    w, h = im.size
    out = []
    for i in range(n):
        c, r = i % cols, i // cols
        x0, y0 = w * c / cols, h * r / rows
        x1, y1 = w * (c + 1) / cols, h * (r + 1) / rows
        # trim the grid lines, then fit to the cell's aspect (centre crop)
        m = max(3, int((x1 - x0) * trim))  # (the GPT sheets' cells are a little uneven: trim more)
        box = [x0 + m, y0 + m, x1 - m, y1 - m]
        bw, bh = box[2] - box[0], box[3] - box[1]
        want = (CW - 4) / (CH - 4)
        if bw / bh > want:
            d = (bw - bh * want) / 2
            box[0] += d
            box[2] -= d
        else:
            d = (bh - bw / want) / 2
            box[1] += d
            box[3] -= d
        crop = im.crop(tuple(int(v) for v in box))
        out.append((clean_edges(crop) if trim > 0.02 else crop).resize((CW - 4, CH - 4), Image.LANCZOS))
    return out


def clean_edges(im, band=0.14):
    """The GPT sheets' grid lines wander: blank any dark line near a cell edge (and beyond it)."""
    px = im.load()
    w, h = im.size

    def dark(x, y):
        r, g, b = px[x, y]
        return r + g + b < 600  # (darker than the cream: navy, or a faint grey rule)

    def row_dark(y):
        return sum(dark(x, y) for x in range(w)) > w * 0.8

    def col_dark(x):
        return sum(dark(x, y) for y in range(h)) > h * 0.8

    d = ImageDraw.Draw(im)
    for y in range(int(h * band)):  # top
        if row_dark(y):
            d.rectangle([0, 0, w, y + 1], fill=BG)
    for y in range(h - 1, int(h * (1 - band)), -1):  # bottom
        if row_dark(y):
            d.rectangle([0, y - 1, w, h], fill=BG)
    for x in range(int(w * band)):
        if col_dark(x):
            d.rectangle([0, 0, x + 1, h], fill=BG)
    for x in range(w - 1, int(w * (1 - band)), -1):
        if col_dark(x):
            d.rectangle([x - 1, 0, w, h], fill=BG)
    return im


def placeholder(card, els):
    im = Image.new("RGB", (CW - 4, CH - 4), BG)
    d = ImageDraw.Draw(im)
    col = els.get(card["element"], "#888888")
    d.ellipse([CW / 2 - 52, CH / 2 - 52, CW / 2 + 48, CH / 2 + 44], fill=col, outline=LINE, width=3)
    try:
        f = ImageFont.truetype("arialbd.ttf", 54)
    except OSError:
        f = ImageFont.load_default()
    d.text((CW / 2 - 2, CH / 2 - 4), card["name"][0], fill=(255, 255, 255), font=f, anchor="mm")
    return im


def main():
    data = json.load(open("data/beta_bash.json", encoding="utf-8"))
    cards = sorted(data["cards"], key=lambda c: c["art"])
    args = sys.argv[1:] + [None] * 4
    got = {}
    if args[0]:
        for i, im in enumerate(cells(args[0], 4, 3, 12, 0.02)):
            got[i] = im
    for a, (cols, rows, n, base) in zip(args[1:4], [(4, 3, 12, 12), (4, 3, 12, 24), (3, 2, 6, 36)]):
        if a:
            for i, im in enumerate(cells(a, cols, rows, n)):
                got[base + i] = im
    atlas = Image.new("RGB", (CW * COLS, CH * ROWS), LINE)
    for c in cards:
        i = c["art"]
        im = got.get(i) or placeholder(c, data["elements"])
        atlas.paste(im, ((i % COLS) * CW + 2, (i // COLS) * CH + 2))
    atlas.save("assets/lounge/beta_bash.png", optimize=True)
    print("packed", len(cards), "cells,", len(got), "from art,", atlas.size)


main()
