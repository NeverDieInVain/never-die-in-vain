"""THE MATURE HEAD ATLAS (the Developer 2026-11-02: "rig onto the body in game"): the PixelLab heads
(docs/art/pilots/pixellab/mature_cute: base_<v>.png the bald face, cute_<style>_<v>.png each hairstyle, v = front, 3/4
front, side, 3/4 back, back, 64x64, facing screen-left) -> assets/sprites/pilot_heads_pl.png, the c-atlas layout
chibi.gd reads (per row 5 directions x base / blink / talk / back layer, L = palette index x 8).

Colours -> palette slots: a pixel close to one of the bald base's colours takes that colour's role (outline, skin
shades, eye, brows); anything else on a hairstyle is hair, its four tones by brightness. The art is mirrored (the
atlas faces screen-right), the drawn neck cut a few rows under the chin (the 3D neck carries on), each view shifted so
its neck sits on the anchor column. Hair under the chin in the front views goes to the back layer (behind the body).
No blink / talk frames yet: those cells repeat the base.

  python tools/pixel_heads/pixellab_atlas.py [--anime]
"""
from PIL import Image

import sys

SRC = "docs/art/pilots/pixellab/mature_cute/"
OUT = "assets/sprites/pilot_heads_pl.png"
STYLES = ["bob", "long", "lowpony", "pixie", "bun"]  # (= chibi.gd PL_HAIR)
PREFIX = "cute_"
S = 64  # (the PixelLab images' size)
CW, CH = 64, 80
ANCHOR = (32, 44)  # (the chin's bottom row; chibi.gd PL_ANCHOR)
NECK_KEEP = 2  # (rows of drawn neck kept under the chin)
if "--anime" in sys.argv:  # THE ANIME HEAD (the Developer 2026-11-02: "attractive 2d anime woman style", finer, 80 px
    # images; "youve got a thick neck which will clash": no drawn neck, the 3D neck from the chin down)
    SRC = "docs/art/pilots/pixellab/anime/"
    OUT = "assets/sprites/pilot_heads_aw.png"
    STYLES = ["wolf", "long", "lowpony", "buns", "bob"]  # (= chibi.gd AW_HAIR: the refined set)
    PREFIX = "hair_"
    S = 80
    CW, CH = 80, 112
    ANCHOR = (40, 74)  # (the chin; room above for buns)
    NECK_KEEP = 0
LINE, OUTER, SKIN_HI, SKIN, SKIN_SH, SKIN_DEEP = 1, 2, 3, 4, 5, 6
EYE_W, IRIS_D, IRIS, IRIS_L, SHINE = 8, 9, 10, 11, 12
HAIR = [16, 17, 18, 19]  # (hi, mid, shade, deep)
LIP_D = 29


def lum(c):
    return 0.3 * c[0] + 0.59 * c[1] + 0.11 * c[2]


def role(c):
    """A bald-base colour's slot."""
    r, g, b = c
    L = lum(c)
    if L < 45:
        return LINE
    if b > r + 10:  # (the irises)
        return IRIS_D if L < 90 else (IRIS if L < 160 else IRIS_L)
    if min(c) > 235:
        return EYE_W
    if L < 75 or (r > g + 50 and L < 100):  # (brows, lashes, the lip line: dark red-browns)
        return LIP_D
    if L > 220:
        return SKIN
    if L > 175:
        return SKIN_SH if L < 200 else SKIN
    if L > 140:
        return SKIN_SH
    return SKIN_DEEP


def load(p):
    return Image.open(p).convert("RGBA").transpose(Image.FLIP_LEFT_RIGHT)


def dist(a, b):
    return sum((x - y) ** 2 for x, y in zip(a, b)) ** 0.5


base_cols = {}
for v in range(5):
    for p in load(f"{SRC}base_{v}.png").getdata():
        if p[3] > 128:
            base_cols[p[:3]] = role(p[:3])


def align(im, bald):
    """PixelLab's edit nudges the head a few pixels in some views: the styled view shifted onto the bald one (the
    offset where most face pixels match)."""
    face = [(x, y, bald.getpixel((x, y))[:3]) for y in range(S) for x in range(S)
            if bald.getpixel((x, y))[3] > 128 and lum(bald.getpixel((x, y))) < 200]  # (the features and shading)
    def score(ox, oy):
        n = 0
        for x, y, c in face:
            q = im.getpixel((x + ox, y + oy)) if 0 <= x + ox < S and 0 <= y + oy < S else (0, 0, 0, 0)
            n += q[3] > 128 and dist(q[:3], c) < 30
        return n
    ox, oy = max(((a, b) for a in range(-4, 5) for b in range(-4, 5)), key=lambda o: (score(*o), -abs(o[0]) - abs(o[1])))
    out = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    out.paste(im, (-ox, -oy))
    return out


def chin_point(im):
    """(--anime) The chin: the jaw's V meeting the neck, the dark pixel lowest down the middle column."""
    xs = [x for x in range(S) if im.getpixel((x, S * 3 // 4))[3] > 128]
    cx = (min(xs) + max(xs)) // 2
    for y in range(S - 4, S // 2, -1):
        if any(lum(im.getpixel((x, y))) < 60 and im.getpixel((x, y))[3] > 128 for x in (cx - 1, cx, cx + 1)):
            return y
    return S * 3 // 4


def chin_row(im):
    if SRC.endswith("anime/"):
        return chin_point(im)
    """The front view's chin: the first row under the eyes where the face narrows to the neck."""
    w = [sum(1 for x in range(S) if im.getpixel((x, y))[3] > 128) for y in range(S)]
    top = max(range(20, 40), key=lambda y: w[y])
    for y in range(top, 60):
        if w[y] <= w[top] * 0.5:
            return y - 1
    return 44


def neck_x(im, y):
    xs = [x for x in range(S) if im.getpixel((x, y))[3] > 128]
    return (min(xs) + max(xs)) // 2


def base_roles(bald):
    g = [[0] * S for _ in range(S)]
    for y in range(S):
        for x in range(S):
            p = bald.getpixel((x, y))
            if p[3] > 128:
                g[y][x] = base_cols[min(base_cols, key=lambda b: dist(b, p[:3]))]
    return g


def slots(im, bald):
    """Pixels -> slot grid (0 = empty). The face is the bald head's: a pixel close to the bald head's colour at that
    spot (within a pixel: the face drifts a little between styles, PixelLab's colours by a few steps) takes its role,
    skin roles only for skin-hued colours (blonde over the forehead is hair); a dark pixel on the silhouette edge is
    outline; everything else is hair."""
    br = base_roles(bald)
    g = [[0] * S for _ in range(S)]
    hair = []

    def empty(x, y):
        return not (0 <= x < S and 0 <= y < S) or im.getpixel((x, y))[3] <= 128

    for y in range(S):
        for x in range(S):
            p = im.getpixel((x, y))
            if p[3] <= 128:
                continue
            c = p[:3]
            best = None
            for dy in (0, -1, 1):
                for dx in (0, -1, 1):
                    q = bald.getpixel((x + dx, y + dy)) if 0 <= x + dx < S and 0 <= y + dy < S else (0, 0, 0, 0)
                    if q[3] > 128 and (best is None or dist(q[:3], c) < best[0]):
                        best = (dist(q[:3], c), br[y + dy][x + dx])
            skinish = c[2] >= 0.72 * c[1]
            if best and best[0] < (12 if best[1] == LINE else 40) and (best[1] not in (SKIN_HI, SKIN, SKIN_SH, SKIN_DEEP) or skinish):
                g[y][x] = best[1]
            elif lum(c) < 45 and (any(empty(x + a, y + b) for a, b in ((1, 0), (-1, 0), (0, 1), (0, -1)))):
                g[y][x] = LINE
            else:
                hair.append((lum(c), x, y))
    if hair:
        ls = sorted(h[0] for h in hair)
        cut = [ls[int(len(ls) * q)] for q in (0.15, 0.55, 0.88)]  # (deep 15 %, shade 40 %, mid 33 %, hi 12 %)
        for L, x, y in hair:
            g[y][x] = HAIR[3 - sum(L >= k for k in cut)]
    for y in range(S):  # (the edge of the outline: OUTER, so the sprite outline pass skips it)
        for x in range(S):
            if g[y][x] == LINE and any(not (0 <= x + dx < S and 0 <= y + dy < S) or not g[y + dy][x + dx]
                                       for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))):
                g[y][x] = OUTER
    return g


def drop_specks(cell, n=5):
    """Loose bits (the cut neck's leftovers): 8-connected groups under n pixels removed."""
    seen = set()
    for y0 in range(CH):
        for x0 in range(CW):
            if cell[y0][x0] and (x0, y0) not in seen:
                grp, todo = [], [(x0, y0)]
                seen.add((x0, y0))
                while todo:
                    x, y = todo.pop()
                    grp.append((x, y))
                    for a in (-1, 0, 1):
                        for b in (-1, 0, 1):
                            q = (x + a, y + b)
                            if 0 <= q[0] < CW and 0 <= q[1] < CH and cell[q[1]][q[0]] and q not in seen:
                                seen.add(q)
                                todo.append(q)
                if len(grp) < n:
                    for x, y in grp:
                        cell[y][x] = 0


def main():
    rows = [("bald", "base")] + [(s, f"{PREFIX}{s}") for s in STYLES]
    atlas = Image.new("LA", (CW * 20, CH * len(rows)), (0, 0))
    chin = chin_row(load(f"{SRC}base_0.png"))
    cut = chin + NECK_KEEP
    for r, (_, stem) in enumerate(rows):
        for v in range(5):
            bald = load(f"{SRC}base_{v}.png")
            dx = ANCHOR[0] - neck_x(bald, cut)
            dy = ANCHOR[1] - chin
            g = slots(align(load(f"{SRC}{stem}_{v}.png"), bald), bald)
            front = [[0] * CW for _ in range(CH)]
            back = [[0] * CW for _ in range(CH)]
            for y in range(S):
                for x in range(S):
                    i = g[y][x]
                    if not i:
                        continue
                    if y > cut and i not in HAIR and not (i in (LINE, OUTER) and any(
                            0 <= x + a < S and 0 <= y + b < S and g[y + b][x + a] in HAIR
                            for a, b in ((1, 0), (-1, 0), (0, 1), (0, -1)))):
                        continue  # (the drawn neck under the cut; the hair's own outline stays)
                    tx, ty = x + dx, y + dy
                    if not (0 <= tx < CW and 0 <= ty < CH):
                        continue
                    if y > cut and v <= 2 and (i in HAIR or i in (LINE, OUTER)):
                        back[ty][tx] = i  # (hair falling past the chin: behind the body)
                    else:
                        front[ty][tx] = i
            drop_specks(front)
            drop_specks(back)
            for f, cell in enumerate((front, front, front, back)):
                ox = (v * 4 + f) * CW
                for y in range(CH):
                    for x in range(CW):
                        if cell[y][x]:
                            atlas.putpixel((ox + x, r * CH + y), (cell[y][x] * 8, 255))
    atlas.save(OUT)
    print("saved", OUT, atlas.size, "chin", chin)


if __name__ == "__main__":
    main()
