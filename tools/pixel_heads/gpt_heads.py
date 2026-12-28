"""GPT HEADS (the Developer 2026-10-28): a pilot's pixel head drawn by the image model (GPT Image 2.5 Sunburst)
instead of make_heads.py's SDF modelling, then fitted to the head atlas the game already uses.

The model gets a turnaround template (docs/art/pilots/gpt_heads/template_turnaround.png: five panels FRONT,
3/4 FRONT, SIDE, 3/4 BACK, BACK, the turned views facing screen LEFT), the pilot's current sprite views and the
style reference, and paints the head in a fixed key palette (docs/art/pilots/gpt_heads/prompt_*.txt). This script:
  1. splits the five panels, CLASSIFIES every pixel to the nearest key colour = the atlas palette slot
     (hair / skin / iris ramps, line...), so the game still recolours hair, skin and eyes per look;
  2. measures each view: the chin (lowest face pixel row) and the neck's centre just under it;
  3. resamples onto the cell grid with the measured neck point landing on the cell's ANCHOR (the point the
     game pins to the top of the 3D neck), keeping the eyes / lines in each block (weighted mode), mirrors the
     view to face screen right (the atlas convention), cuts the drawn neck just under the anchor (the 3D neck
     carries on from there), marks the art's own outer edge as OUTER;
  4. makes the blink (eyes -> skin + a lash line) and talk (the mouth a pixel taller) frames;
writing one atlas row (5 directions x [base, blink, talk, back layer]) per cell size.

  python tools/pixel_heads/gpt_heads.py <turnaround.png> <out prefix> [--neck-y=<row>] [--preview]
  -> <prefix>48.png (48 x 64 cells, neck at (24, 38), the current atlas's) and <prefix>64.png (64 x 80, (32, 62))
"""
import sys
from collections import defaultdict

from PIL import Image

EMPTY, LINE, OUTER = 0, 1, 2
SKIN_HI, SKIN, SKIN_SH, SKIN_DEEP, BLUSH = 3, 4, 5, 6, 7
EYE_W, IRIS_D, IRIS, IRIS_L, SHINE, LASH = 8, 9, 10, 11, 12, 13
MOUTH = 14
HAIR_HI, HAIR, HAIR_SH, HAIR_DEEP = 16, 17, 18, 19

KEYS = [  # the prompt's key palette -> slot (plus the template's own colours -> EMPTY)
    ((0x14, 0x10, 0x19), LINE),
    ((0xff, 0xec, 0xde), SKIN_HI), ((0xf2, 0xcd, 0xb4), SKIN), ((0xd6, 0xa8, 0x8c), SKIN_SH), ((0xa8, 0x74, 0x60), SKIN_DEEP),
    ((0x8a, 0x5a, 0x46), HAIR_HI), ((0x64, 0x40, 0x34), HAIR), ((0x4a, 0x2e, 0x26), HAIR_SH), ((0x2e, 0x1c, 0x18), HAIR_DEEP),
    ((0x2a, 0x5f, 0xd0), IRIS), ((0x12, 0x28, 0x5a), IRIS_D), ((0x78, 0xa0, 0xf0), IRIS_L),
    ((0xf2, 0xee, 0xf4), EYE_W), ((0xff, 0xff, 0xff), SHINE), ((0x6e, 0x2a, 0x22), MOUTH),
    ((165, 64, 55), MOUTH), ((253, 170, 166), BLUSH),  # (what the model actually painted for the mouth / blush)
    ((74, 80, 91), EMPTY), ((110, 118, 130), EMPTY), ((60, 170, 220), EMPTY), ((220, 40, 40), EMPTY), ((95, 102, 115), EMPTY),
]
# how strongly a slot claims a block when shrinking (small features must survive)
WEIGHT = defaultdict(lambda: 1.0, {LINE: 1.5, IRIS: 2.5, IRIS_D: 2.5, IRIS_L: 2.0, EYE_W: 1.6, SHINE: 1.2, MOUTH: 1.6, BLUSH: 1.6})
FACE = {SKIN_HI, SKIN, SKIN_SH, SKIN_DEEP}
EYE = {EYE_W, IRIS_D, IRIS, IRIS_L, SHINE}

SIZES = {  # cell w, h, anchor, the head's height (cowlick top to chin) in cell pixels
    48: (48, 64, (24, 38), 35),   # (the head: cowlick top to the neck point, as the old f4's rows 3..38)
    64: (64, 80, (32, 62), 44),
    # ("c70", the Developer 2026-10-28: "try again at 45 pix": the 48 cell scaled 1.45, the head ~45 px wide, the same
    # size in the world (Chibi.GPT_C70_PPM); with --f=5.514 (7.995 / 1.45) and --only=70)
    70: (70, 92, (35, 55), 51),
    # ("c96", the Developer 2026-10-31: "lets go more pixels": the 48 cell doubled, the head ~62 px wide, the same size
    # in the world; drawn on head_template.py's 4 px grid)
    96: (96, 128, (48, 76), 70),
}


SHEET_B = None     # --sheet-b=<png>: the two-sheet layout (see the flag)
NECK_ROW_2S = 610  # the two-sheet layout's neck point row (head_template.py)
GRID = False  # --grid: a take drawn on head_template.py's grid: the neck point is the grid's, not measured
PANEL = 0     # (the panel shrink() is reading, for GRID)


NO_BLUSH = False
OLD_MOUTH = False
FINE_FACE = False  # --fine-face (the Developer 2026-11-01): one skin tone plus its shading (no light tone: no white
# specks), the drawn nose and mouth kept as drawn (no tone smoothing), the talk frame opening the drawn mouth
FIXED_F = 0.0
NECK_Y = 565 - 150  # the neck point's row in every panel (just under the chin: the template lines the heads up;
# --neck-y=<sheet row> when a take's chins sit elsewhere)
def measure_neck(path):
    """The sheet row where the front view's silhouette narrows into the neck (the chin)."""
    im = Image.open(path).convert("RGB")
    px = im.load()
    fig = lambda c: all(abs(c[0] - g[0]) + abs(c[1] - g[1]) + abs(c[2] - g[2]) > 40 for g in ((74, 80, 91), (95, 102, 115), (110, 118, 130)))         and not c[2] > c[0] + 20  # (not the background, nor head_template.py's grid lines)
    ws = []
    for y in range(200, 600):
        xs = [x for x in range(30, 280) if fig(px[x, y])]
        ws.append((y, (max(xs) - min(xs)) if xs else 0))
    mx = max(w for _, w in ws)
    top = next(y for y, w in ws if w > 0)
    return next(y for y, w in ws if y > top + 150 and 0 < w < 0.4 * mx)


for _a in sys.argv:
    if _a.startswith("--neck-y="):
        NECK_Y = int(_a.split("=")[1]) - 150
    if _a.startswith("--neck-auto="):  # the measured chin row + this offset (women -6, men -2: as approved)
        NECK_Y = measure_neck(sys.argv[1]) + int(_a.split("=")[1]) - 150
    if _a == "--no-blush":  # (the Developer 2026-10-28: the chibi's blush read as a skin rash)
        NO_BLUSH = True
    if _a == "--fine-face":
        FINE_FACE = True
    if _a == "--old-mouth":  # the old chibi mouth: 2 mild brown pixels (talk: the old open mouth)
        OLD_MOUTH = True
    if _a.startswith("--f="):  # a fixed scale (source px per cell px): every hairstyle at the same head size
        FIXED_F = float(_a.split("=")[1])
    if _a == "--grid":  # (a take drawn on head_template.py's grid: the neck point the grid's own, row and column)
        GRID = True
        NECK_Y = 565 - 150
    if _a.startswith("--sheet-b="):  # (the TWO-SHEET layout, the Developer 2026-10-31 "yes, two sheets": the 62 px
        # heads need 6 px squares, too wide for five views on one sheet: sheet A = FRONT, 3/4 FRONT, SIDE, sheet B
        # (this) = 3/4 BACK, BACK; three 512 px columns each, the neck point on NECK_ROW_2S)
        SHEET_B = _a.split("=", 1)[1]
    if _a.startswith("--only="):  # just this cell size
        SIZES = {int(_a.split("=")[1]): SIZES[int(_a.split("=")[1])]}
    if _a.startswith("--head-px="):  # (the head's size in the 48 cell, cowlick top to neck point: match the old head's width)
        SIZES[48] = (48, 64, (24, 38), float(_a.split("=")[1]))


if SHEET_B and GRID:
    NECK_Y = NECK_ROW_2S - 150
for _a in sys.argv:
    if _a.startswith("--lift=") and GRID:  # (a grid take whose chin GPT drew N squares under the template's: the
        # neck point read N squares lower, the head lifted, so the converter's cut 2 rows under it misses the chin;
        # the Developer 2026-11-01, the new 62 px face's chin was chopped off)
        NECK_Y += round(int(_a.split("=")[1]) * (FIXED_F or 6))


def classify(c):
    best, slot = 1e9, EMPTY
    keys = [(k, SKIN if (NO_BLUSH and v == BLUSH) else v) for k, v in KEYS]
    for k, s in keys:
        d = (c[0] - k[0]) ** 2 + (c[1] - k[1]) ** 2 + (c[2] - k[2]) ** 2
        if d < best:
            best, slot = d, s
    return slot


def panel_w():
    return 1536 / (3 if SHEET_B else 5)


def panels(im):
    w, h = im.size
    pw = w / (3 if SHEET_B else 5)
    for i in range(3 if SHEET_B else 5):
        yield i, im.crop((int(pw * i) + 6, 150, int(pw * (i + 1)) - 6, h - 40))





def neck_x(lab, w, h):
    """The neck's centre in a panel: the middle of the skin run a little under the neck point."""
    if GRID:  # (head_template.py: the neck point on the panel's middle column, a grid corner)
        pw = panel_w()
        return float(int(pw * PANEL + pw / 2) - (int(pw * PANEL) + 6))
    y = NECK_Y + 30
    xs = [x for x in range(w) if lab[y][x] in FACE]
    return (xs[0] + xs[-1]) / 2.0 if xs else w / 2.0


def top_y(lab, w, h):
    return next(y for y in range(h) if any(lab[y][x] != EMPTY for x in range(w)))


def shrink(img, lab, w, h, size, flip, f):
    """Resamples one panel onto the cell grid (f source px per cell px) with its neck point on the anchor. A block
    takes the key colour of its MEAN colour (smooth hair and skin, no speckle) unless a small feature (eye, line,
    mouth) claims it by weight."""
    cw, ch, anchor, _ = SIZES[size]
    nx, ny = neck_x(lab, w, h), NECK_Y
    px = img.load()
    cell = [[EMPTY] * cw for _ in range(ch)]
    for ty in range(ch):
        for tx in range(cw):
            ux = (anchor[0] - tx - 0.5) if flip else (tx + 0.5 - anchor[0])
            sx0 = nx + (ux - 0.5) * f
            sy0 = ny + (ty - anchor[1]) * f
            if GRID:  # (drawn on the grid: one flat colour per square: its middle's majority, nothing from its
                # neighbours, so a 1-square line stays one solid square wide, the Developer 2026-10-31)
                votes = defaultdict(int)
                for yy in range(int(sy0 + 1.5), int(sy0 + f - 1.5) + 1):
                    for xx in range(int(sx0 + 1.5), int(sx0 + f - 1.5) + 1):
                        if 0 <= yy < h and 0 <= xx < w:
                            votes[lab[yy][xx]] += 1
                if votes:
                    cell[ty][tx] = max(votes.items(), key=lambda kv: kv[1])[0]
                continue
            score = defaultdict(float)
            acc = [0.0, 0.0, 0.0]
            n = m = 0
            for yy in range(int(sy0), int(sy0 + f) + 1):
                for xx in range(int(sx0), int(sx0 + f) + 1):
                    if 0 <= yy < h and 0 <= xx < w:
                        sl = lab[yy][xx]
                        n += 1
                        if sl == EMPTY:
                            continue
                        score[sl] += WEIGHT[sl]
                        c = px[xx, yy]
                        acc[0] += c[0]; acc[1] += c[1]; acc[2] += c[2]
                        m += 1
            if not n or m < 0.45 * n:
                continue
            feat = max(((k, v) for k, v in score.items() if k in EYE or k in (LINE, MOUTH, BLUSH)), key=lambda kv: kv[1], default=None)
            if feat and feat[1] > 0.3 * m:
                cell[ty][tx] = feat[0]
            else:
                mean = (acc[0] / m, acc[1] / m, acc[2] / m)
                sl = classify(mean)
                cell[ty][tx] = sl if sl not in (EMPTY,) else max(score.items(), key=lambda kv: kv[1])[0]
    # under the neck point only HAIR stays (long hair, a ponytail: the neck itself is the 3D neck's); its edge
    # lines too where they border the hair
    HAIRS = (HAIR_HI, HAIR, HAIR_SH, HAIR_DEEP)
    for ty in range(anchor[1] + 2, ch):
        row = cell[ty]
        cell[ty] = [v if v in HAIRS or (v == LINE and any(
            0 <= tx + dx < cw and 0 <= ty + dy < ch and cell[ty + dy][tx + dx] in HAIRS for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))))
            else EMPTY for tx, v in enumerate(row)]
    # the chin's bottom edge (the Developer 2026-11-01 "all their chins are chopped off"): GPT draws the jaw running
    # straight into the neck with no line under it, so the cut left the chin flat and open: an outline row closes it
    ty = anchor[1] + 2
    if ty < ch:
        for tx in range(cw):
            if cell[ty][tx] == EMPTY and cell[ty - 1][tx] in FACE:
                cell[ty][tx] = LINE
    # skin tones: a 3 x 3 majority among the skin slots (the model's soft shading speckles between two tones)
    tones = (SKIN_HI, SKIN, SKIN_SH)
    src = [r[:] for r in cell]
    if FINE_FACE:  # (the light tone is the base tone; the drawn shading, nose and mouth stay square for square)
        for row in cell:
            row[:] = [SKIN if v == SKIN_HI else v for v in row]
        for ty in range(ch):  # a lone white / eye-white square on the skin (a pale speck misread) is skin
            for tx in range(cw):
                if cell[ty][tx] in (EYE_W, SHINE) and not any(0 <= tx + dx < cw and 0 <= ty + dy < ch and cell[ty + dy][tx + dx] in EYE
                                                             and (dx or dy) for dx in (-1, 0, 1) for dy in (-1, 0, 1)):
                    cell[ty][tx] = SKIN
        # GPT's shine dots in the hair, read as skin or eye white: a small pale island (up to 16 squares) walled in by
        # hair is a hair highlight
        HAIRS4 = (HAIR_HI, HAIR, HAIR_SH, HAIR_DEEP)
        PALE = (SKIN, SKIN_SH, SKIN_DEEP, BLUSH, EYE_W, SHINE)  # (the mouth tone too: shine read as lip colour)
        seen = set()
        for ty in range(ch):
            for tx in range(cw):
                if cell[ty][tx] in PALE and (tx, ty) not in seen:
                    st, comp, wall = [(tx, ty)], [], set()
                    seen.add((tx, ty))
                    while st and len(comp) <= 16:
                        x0, y0 = st.pop()
                        comp.append((x0, y0))
                        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                            q = (x0 + dx, y0 + dy)
                            if not (0 <= q[0] < cw and 0 <= q[1] < ch):
                                wall.add(None)
                            elif cell[q[1]][q[0]] in PALE:
                                if q not in seen:
                                    seen.add(q)
                                    st.append(q)
                            else:
                                wall.add(cell[q[1]][q[0]])
                    if not st and len(comp) <= 16 and wall and wall <= set(HAIRS4):
                        for x0, y0 in comp:
                            cell[y0][x0] = HAIR_HI
        src = None
    for ty in range(1, ch - 1) if src else ():
        for tx in range(1, cw - 1):
            if src[ty][tx] in tones:
                cnt = defaultdict(int)
                for dy in (-1, 0, 1):
                    for dx in (-1, 0, 1):
                        if src[ty + dy][tx + dx] in tones:
                            cnt[src[ty + dy][tx + dx]] += 1
                best = max(cnt.items(), key=lambda kv: kv[1])
                if best[1] >= 5:
                    cell[ty][tx] = best[0]
    for ty in range(anchor[1] - 4, ch):  # (the neck's shading is not blush)
        cell[ty] = [SKIN_SH if v == BLUSH else v for v in cell[ty]]
    # a "mouth" pixel with no skin beside it is a reddish hair pixel misread: hair
    src = [r[:] for r in cell]
    for ty in range(ch):
        for tx in range(cw):
            if src[ty][tx] == MOUTH and not any(0 <= tx + dx < cw and 0 <= ty + dy < ch and src[ty + dy][tx + dx] in FACE
                                                for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))):
                cell[ty][tx] = HAIR_SH
    if OLD_MOUTH:  # the drawn mouth -> the old chibi's 2 mild pixels at its centre (SKIN_DEEP)
        pts = [(tx, ty) for ty in range(ch) for tx in range(cw) if cell[ty][tx] == MOUTH]
        if pts:
            mx = sum(p[0] for p in pts) / len(pts)
            my = round(sum(p[1] for p in pts) / len(pts))
            for tx, ty in pts:
                cell[ty][tx] = SKIN
            for tx in ([int(mx)] if len(pts) <= 2 and abs(mx - cw / 2) > 6 else [int(round(mx - 0.5)), int(round(mx - 0.5)) + 1]):
                cell[my][tx] = SKIN_DEEP
    # stray outline: a line pixel with nothing but empty space and other line pixels round it (an edge cut off from what
    # it outlined: a dark bar beside the long hair, the Developer 2026-10-28) goes; repeated so a whole bar goes
    for _ in range(3):
        src = [r[:] for r in cell]
        for ty in range(ch):
            for tx in range(cw):
                if src[ty][tx] in (LINE, OUTER) and not any(
                        0 <= tx + dx < cw and 0 <= ty + dy < ch and src[ty + dy][tx + dx] not in (EMPTY, LINE, OUTER)
                        for dx in (-1, 0, 1) for dy in (-1, 0, 1)):
                    cell[ty][tx] = EMPTY
    for ty in range(ch):
        for tx in range(cw):
            if cell[ty][tx] == LINE and any(not (0 <= tx + dx < cw and 0 <= ty + dy < ch) or cell[ty + dy][tx + dx] == EMPTY
                                            for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))):
                cell[ty][tx] = OUTER
    return cell


def blink(cell):
    """Eyes shut: each eye (a cluster of eye pixels) and the lash line over it become skin, then one lash line
    is drawn across the eye's lower half."""
    c = [r[:] for r in cell]
    h, w = len(c), len(c[0])
    seen = set()
    for y in range(h):
        for x in range(w):
            if cell[y][x] in EYE and (x, y) not in seen:
                st, pts = [(x, y)], []
                seen.add((x, y))
                while st:
                    a, b = st.pop()
                    pts.append((a, b))
                    for dx in (-1, 0, 1):
                        for dy in (-1, 0, 1):
                            q = (a + dx, b + dy)
                            if 0 <= q[0] < w and 0 <= q[1] < h and q not in seen and cell[q[1]][q[0]] in EYE:
                                seen.add(q)
                                st.append(q)
                x0, x1 = min(p[0] for p in pts), max(p[0] for p in pts)
                y0, y1 = min(p[1] for p in pts), max(p[1] for p in pts)
                for yy in range(max(y0 - 2, 0), y1 + 1):
                    for xx in range(max(x0 - 1, 0), min(x1 + 2, w)):
                        if c[yy][xx] in EYE or c[yy][xx] in (LINE, LASH):
                            c[yy][xx] = SKIN
                ly = y0 + (y1 - y0 + 1) * 2 // 3
                for xx in range(x0, x1 + 1):
                    c[ly][xx] = LASH
    return c


TONGUE = 15


def talk(cell):
    c = [r[:] for r in cell]
    if OLD_MOUTH or FINE_FACE:  # the old talk frame: the 2 mouth pixels open (dark) over a tongue row
        for y in range(len(c) - 1):
            for x, v in enumerate(cell[y]):
                if v == SKIN_DEEP and (cell[y][x - 1] == SKIN_DEEP or cell[y][x + 1] == SKIN_DEEP) and cell[y + 1][x] in FACE:
                    c[y][x] = MOUTH
                    c[y + 1][x] = TONGUE
        return c
    for y in range(len(c) - 2, -1, -1):
        for x, v in enumerate(c[y]):
            if v == MOUTH and cell[y + 1][x] in FACE:
                c[y + 1][x] = MOUTH
    return c


def main():
    src, prefix = sys.argv[1], sys.argv[2]
    im = Image.open(src).convert("RGB")
    views, vpanel = {}, {}
    sheets = [(im, (0, 1, 2), 0)] if SHEET_B else [(im, (0, 1, 2, 3, 4), 0)]
    if SHEET_B:
        sheets.append((Image.open(SHEET_B).convert("RGB"), (3, 4), 0))
    for sim, dirs, _ in sheets:
        for i, p in panels(sim):
            if i >= len(dirs):
                continue
            w, h = p.size
            px = p.load()
            views[dirs[i]] = (p, [[classify(px[x, y]) for x in range(w)] for y in range(h)], w, h)
            vpanel[dirs[i]] = i
    top = top_y(*views[0][1:])  # one scale for every view: the front's cowlick-top-to-neck-point
    # sheet panel -> atlas direction (0 front, 1 front-3/4, 2 side, 3 back-3/4, 4 back): the same order
    for size in SIZES:
        cw, ch = SIZES[size][0], SIZES[size][1]
        atlas = Image.new("LA", (cw * 20, ch), (0, 0))
        apx = atlas.load()
        for d in range(5):
            global PANEL
            PANEL = vpanel[d]
            img, lab, w, h = views[d]
            anchor_y, head_px = SIZES[size][2][1], SIZES[size][3]
            f = FIXED_F or (NECK_Y - top) / float(head_px)
            if d == 0:
                print("scale f", round(f, 3))
            base = shrink(img, lab, w, h, size, True, f)  # (the sheet faces left; the atlas faces right)
            back = [[EMPTY] * cw for _ in range(ch)]
            if d <= 2:  # (front-facing views: hair hanging under the chin goes BEHIND the body, as make_heads.py's back layer)
                ay = SIZES[size][2][1]
                ax = SIZES[size][2][0]
                for y in range(ay + 2, ch):
                    if d == 2:  # (the SIDE view, the Developer 2026-10-28 "is her hair being cut off in side profile":
                        # the hair hanging down her BACK lies over the back, in front of the body; only what falls in
                        # front of the neck (over the shoulder) goes behind it; the atlas faces right: back = left)
                        for x in range(cw):
                            if x >= ax - 3:
                                back[y][x] = base[y][x]
                                base[y][x] = EMPTY
                        continue
                    back[y] = base[y][:]
                    base[y] = [EMPTY] * cw
                for g2 in (base, back):  # re-mark the cut edges' outer outline
                    for y in range(ch):
                        for x in range(cw):
                            if g2[y][x] == LINE and any(not (0 <= x + dx < cw and 0 <= y + dy < ch) or g2[y + dy][x + dx] == EMPTY
                                                        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))):
                                g2[y][x] = OUTER
            for g2 in (base, back):  # a lone pixel with nothing round it (a crumb of the cut neck outline) goes
                src2 = [r[:] for r in g2]
                for y in range(ch):
                    for x in range(cw):
                        if src2[y][x] and not any(0 <= x + dx < cw and 0 <= y + dy < ch and src2[y + dy][x + dx]
                                                  for dx in (-1, 0, 1) for dy in (-1, 0, 1) if dx or dy):
                            g2[y][x] = EMPTY
                seen = set()  # and a crumb under the neck cut (a few dark neck-edge squares read as hair): a tiny island
                for y in range(SIZES[size][2][1] + 2, ch):
                    for x in range(cw):
                        if g2[y][x] and (x, y) not in seen:
                            st, comp = [(x, y)], []
                            seen.add((x, y))
                            while st:
                                a, b = st.pop()
                                comp.append((a, b))
                                for dx in (-1, 0, 1):
                                    for dy in (-1, 0, 1):
                                        q = (a + dx, b + dy)
                                        if 0 <= q[0] < cw and 0 <= q[1] < ch and q not in seen and g2[q[1]][q[0]]:
                                            seen.add(q)
                                            st.append(q)
                            if len(comp) <= 4 and min(b for _, b in comp) > SIZES[size][2][1] + 2:
                                for a, b in comp:
                                    g2[b][a] = EMPTY
            for f, g in enumerate([base, blink(base) if d <= 2 else base, talk(base) if d <= 2 else base, back]):
                for y in range(ch):
                    for x in range(cw):
                        v = g[y][x]
                        apx[(d * 4 + f) * cw + x, y] = (v * 8, 255 if v else 0)
        out = f"{prefix}{size}.png"
        atlas.save(out)
        print("saved", out)
        if "--preview" in sys.argv:
            pal = {k: c for c, k in KEYS if k}
            pal[OUTER] = pal[LINE]
            pal[LASH] = pal[LINE]
            pv = Image.new("RGB", atlas.size, (74, 80, 91))
            for y in range(ch):
                for x in range(atlas.width):
                    l, a = atlas.getpixel((x, y))
                    if a:
                        pv.putpixel((x, y), pal.get(l // 8, (255, 0, 255)))
            pv.resize((pv.width * 5, pv.height * 5), Image.NEAREST).save(f"shots/gpt_head_preview_{size}.png")


if __name__ == "__main__":
    main()
