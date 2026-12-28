"""HEAD GRID TEMPLATE (the Developer 2026-10-31: "make a template for GPT to place onto (some kind of pixel grid) with
a master version showing how the neck seam should be, how many pixels etc"). Writes two sheets in the turnaround
layout gpt_heads.py reads (1536 x 1024, five panels FRONT .. BACK, the turned views facing screen LEFT):

  <out>_blank.png   the pixel grid (one square = one head pixel, every 5th line stronger), the NECK SEAM (blue:
                    the chin ends on it, under it only the bare neck the game's 3D neck replaces), the hair limit
                    (red: the cell's bottom, hair below it is cut) and the master head's outline (faint) for size
  <out>_master.png  the same grid with an approved head drawn on it, square for square: the size, chin, neck and
                    pixel count every new head must match

The grid is laid so its squares are exactly the atlas cell's pixels (the neck point on a grid corner), so a take
drawn on it converts without guessing: neck_seam.py build <take> <prefix> --size=<n> --scale=<block> (it still fits
the face to the reference, in case the drawing drifts). Guide colours are the ones gpt_heads.KEYS reads as empty.

TWO SHEETS (size 96, the 62 px head, or --two-sheets): 6 px squares leave room for three columns only, so the
views go on two sheets, <out>_a_* (FRONT, 3/4 FRONT, SIDE) and <out>_b_* (3/4 BACK, BACK), the neck point on row
gpt_heads.NECK_ROW_2S; a two-sheet take converts with gpt_heads.py <A.png> ... --sheet-b=<B.png> (and reads here so).

HAIRSTYLES: run this on the bald base take (--neck-y=565 --scale=6 --grid --fine-face --symmetric): its _master sheet (grid70_bald_master.png) is
the sheet Sunburst adds each new hairstyle onto (prompt_hair_grid70.txt); tools/pixel_heads/build_hair70.sh does the rest.

  python tools/pixel_heads/head_template.py <master take.png> <out prefix> [--size=70] [--block=6] [--ref=bob]
      [--neck-y=<the master take's neck row: else fitted>] [--scale=<the take's px per head pixel>] [--grid]
      [--fine-face --symmetric: the bald base's face as build_hair70.sh makes it]
"""
import os
import sys

from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
_argv, sys.argv = sys.argv, [sys.argv[0]]
import gpt_heads as gh  # noqa: E402
import neck_seam as ns  # noqa: E402
import symmetric  # noqa: E402
sys.argv = _argv

W, H = 1536, 1024
BG = (74, 80, 91)
GRID = (95, 102, 115)     # (gpt_heads.KEYS: empty)
GRID5 = (110, 118, 130)   # every 5th line, and the master's outline in the blank sheet
SEAM = (60, 170, 220)
LIMIT = (220, 40, 40)
TEXT = (200, 205, 215)    # (only outside the panels' read area: y < 150 or y > 984)
NECK_ROW = 565            # the sheet row of the neck point (gpt_heads' default NECK_Y + its panel top)
LABELS = ["FRONT", "3/4 FRONT", "SIDE", "3/4 BACK", "BACK"]
EXTRA = 12                # cell rows kept under the seam in the master (the bare neck stub, as a take draws it)


def arg(name, default=None):
    for a in sys.argv:
        if a.startswith(f"--{name}="):
            return a.split("=", 1)[1]
    return default


def master_cells(take, size, neck_row, f):
    """The master take resampled onto the cell grid, every view, with the neck stub kept EXTRA rows under the seam."""
    cw, ch, (ax, ay), hp = gh.SIZES[size]
    gh.SIZES = dict(gh.SIZES)
    gh.SIZES[size] = (cw, ch + EXTRA, (ax, ay + EXTRA), hp)  # (the cut moves EXTRA rows down)
    gh.NO_BLUSH, gh.OLD_MOUTH = True, "--fine-face" not in sys.argv
    gh.FINE_FACE = "--fine-face" in sys.argv  # (the bald base as build_hair70.sh converts it)
    gh.NECK_Y = round(neck_row + EXTRA * f) - ns.PANEL_TOP  # (shifted with the anchor: the sampling stays put)
    gh.GRID = "--grid" in sys.argv  # (a take drawn on this grid, the bald base: read square for square)
    views, vpanel = take_views(take)
    cells = []
    for d in range(5):
        gh.PANEL = vpanel[d]
        img, lab, w, h = views[d]
        c = gh.shrink(img, lab, w, h, size, True, f)
        if "--symmetric" in sys.argv:  # (the bald base as build_hair70.sh has it: symmetric.py)
            symmetric.clean(c)
            if d in (0, 4):
                symmetric.mirror(c)
            if d == 1:
                symmetric.far_eye(c)
                symmetric.round_cheek(c)
        cells.append(c[:ch])  # (the real cell's rows: the stub runs down from the seam inside them)
    gh.SIZES[size] = (cw, ch, (ax, ay), hp)
    return cells


def take_views(take):
    """The five views of a take: one five-panel sheet, or (--sheet-b=<png>) the two-sheet layout's A and B."""
    gh.SHEET_B = arg("sheet-b")
    sheets = [(take, (0, 1, 2))] + ([(gh.SHEET_B, (3, 4))] if gh.SHEET_B else []) if gh.SHEET_B else [(take, (0, 1, 2, 3, 4))]
    views, vpanel = {}, {}
    for path, dirs in sheets:
        im = Image.open(path).convert("RGB")
        for i, p in gh.panels(im):
            if i < len(dirs):
                px = p.load()
                views[dirs[i]] = (p, [[gh.classify(px[x, y]) for x in range(p.width)] for y in range(p.height)], p.width, p.height)
                vpanel[dirs[i]] = i
    return views, vpanel


def font(px):
    for name in ("arialbd.ttf", "arial.ttf", "DejaVuSans-Bold.ttf"):
        try:
            return ImageFont.truetype(name, px)
        except OSError:
            pass
    return ImageFont.load_default()


def sheet(size, block, cells, filled, dirs=(0, 1, 2, 3, 4), ncols=5, neck_row=NECK_ROW):
    """One sheet: ncols columns, column i showing direction dirs[i] (an empty column past them)."""
    NECK_ROW = neck_row
    cw, ch, (ax, ay), _ = gh.SIZES[size]
    im = Image.new("RGB", (W, H), BG)
    dr = ImageDraw.Draw(im)
    pal = {k: c for c, k in gh.KEYS if k}
    pal[gh.OUTER] = pal[gh.LINE]
    pal[gh.LASH] = pal[gh.LINE]
    pw = W / ncols
    # the seam under the front chin's outline (the Developer 2026-11-01: the line at +2 rows chopped the chin off)
    fc = cells[0]
    chin = next((ty for ty in range(ay, ch) if fc[ty][ax - 1] in (gh.LINE, gh.OUTER)), ay + 1)
    seam_y = NECK_ROW + (chin - ay + 1) * block
    top, bot = NECK_ROW - ay * block, NECK_ROW + (ch - ay) * block
    for i in range(ncols):
        x0, x1 = int(pw * i) + 8, int(pw * (i + 1)) - 8
        nx = int(pw * i + pw / 2)  # the neck point's column: the panel's middle
        if i:
            dr.line((int(pw * i), 40, int(pw * i), H - 30), fill=GRID5)
        if i >= len(dirs):
            continue
        dr.text((pw * i + pw / 2, 60), LABELS[dirs[i]], fill=TEXT, font=font(26), anchor="mm")
        # the grid: squares from the neck point (a corner), every 5th line stronger
        gx0 = nx - ((nx - x0) // block) * block
        for k in range(0, (x1 - gx0) // block + 1):
            x = gx0 + k * block
            dr.line((x, top, x, bot), fill=GRID5 if (x - nx) // block % 5 == 0 else GRID)
        for k in range(0, ch + 1):
            y = top + k * block
            dr.line((gx0, y, gx0 + ((x1 - gx0) // block) * block, y), fill=GRID5 if (k - ay) % 5 == 0 else GRID)
        # the master head: drawn square for square (master), or its outline (blank)
        cell = cells[dirs[i]]
        sx = lambda tx: nx + (ax - tx - 1) * block  # (the cell faces right; the sheet faces left: mirrored)
        sy = lambda ty: NECK_ROW + (ty - ay) * block
        for ty in range(ch):
            for tx in range(cw):
                v = cell[ty][tx]
                if not v:
                    continue
                if filled:
                    dr.rectangle((sx(tx), sy(ty), sx(tx) + block - 1, sy(ty) + block - 1), fill=pal.get(v, (255, 0, 255)))
                elif any(not (0 <= tx + ex < cw and 0 <= ty + ey < ch) or not cell[ty + ey][tx + ex]
                         for ex, ey in ((1, 0), (-1, 0), (0, 1), (0, -1))):
                    dr.rectangle((sx(tx) + 1, sy(ty) + 1, sx(tx) + block - 2, sy(ty) + block - 2), outline=GRID5)
        dr.line((x0, seam_y, x1, seam_y), fill=SEAM, width=2)
        dr.line((nx - 60, bot, nx + 60, bot), fill=LIMIT, width=3)
    # the numbers, under the panels (outside what gpt_heads reads)
    xs = [tx for ty in range(ch) for tx in range(cw) if cells[0][ty][tx]]
    ys = [ty for ty in range(ch) for tx in range(cw) if cells[0][ty][tx]]
    face = [tx for ty in range(ay + 2) for tx in range(cw) if cells[0][ty][tx] in ns.SKINLIKE]
    note = (f"1 SQUARE = 1 PIXEL ({block} px).  HEAD {max(xs) - min(xs) + 1} PX WIDE, {ay + 2 - min(ys)} PX CROWN TO CHIN"
            f" (FACE {max(face) - min(face) + 1} PX).  BLUE = NECK SEAM: THE CHIN ENDS ON IT.  RED = LOWEST HAIR.")
    dr.text((W / 2, H - 14), note, fill=TEXT, font=font(17), anchor="mm")
    return im


def main():
    if len(sys.argv) < 3:
        print(__doc__)
        sys.exit(1)
    take, out = sys.argv[1], sys.argv[2]
    size = int(arg("size", 70))
    block = int(arg("block", {70: 6, 96: 6}.get(size, 8)))
    two = size == 96 or "--two-sheets" in sys.argv  # (96: the 62 px head at 6 px squares only fits three columns)
    ref = arg("ref", "bob")
    f = float(arg("scale", ns.SCALE[size]))  # (a take drawn on this grid: --scale=<its block>)
    neck_row = int(arg("neck-y") or ns.fit(take, size, ref, f)[0])
    cells = master_cells(take, size, neck_row, f)
    layouts = [("a_", (0, 1, 2)), ("b_", (3, 4))] if two else [("", (0, 1, 2, 3, 4))]
    for pre, dirs in layouts:
        for name, filled in (("blank", False), ("master", True)):
            p = f"{out}_{pre}{name}.png"
            sheet(size, block, cells, filled, dirs, 3 if two else 5, gh.NECK_ROW_2S if two else NECK_ROW).save(p)
            print("saved", p)


if __name__ == "__main__":
    main()
