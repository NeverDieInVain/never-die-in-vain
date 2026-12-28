"""SYMMETRIC BASE (the Developer 2026-11-01: "now the cheeks arent symmetrical"): the bald base's FRONT and BACK views
made mirror-symmetric, every frame (base, blink, talk, back layer). The head's left half (screen left) is copied onto
its right; down the middle (the nose and mouth) a pixel keeps a feature only where both sides have it, so an odd-width
mouth or nose loses its stray side square rather than gaining one. Also, the bald base has no hair: hair-coloured
pixels the colour keys gave its ear curves and chin become the skin shade (or outline at the edge); the brows stay.

  python tools/pixel_heads/symmetric.py <bald row png> [--cell=70x92]
"""
import sys
from PIL import Image

CW, CH = 70, 92
for _a in sys.argv:
    if _a.startswith("--cell="):
        CW, CH = (int(v) for v in _a[7:].split("x"))
LINE, SKIN, SKIN_SH = 1, 4, 5
MID = 5  # (columns each side of the axis treated as the middle)
EYE = {8, 9, 10, 11, 12, 13}


def clean(cell):
    """No hair on a bald head: the hair-coloured ear curves and chin edge -> skin shade, outline at the edge. And no
    holes: an empty pixel walled in by the head (the pupils read as background) -> the iris's dark, or skin."""
    h, w = len(cell), len(cell[0])
    out = set()
    todo = [(x, y) for x in range(w) for y in (0, h - 1)] + [(x, y) for y in range(h) for x in (0, w - 1)]
    while todo:
        x, y = todo.pop()
        if 0 <= x < w and 0 <= y < h and (x, y) not in out and not cell[y][x]:
            out.add((x, y))
            todo += [(x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)]
    for y in range(h):
        for x in range(w):
            if not cell[y][x] and (x, y) not in out:
                cell[y][x] = 9 if any(cell[y + dy][x + dx] in EYE for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))
                                      if 0 <= x + dx < w and 0 <= y + dy < h) else SKIN
    for y in range(h):
        for x in range(w):
            if cell[y][x] in (16, 17):
                edge = any(not (0 <= x + dx < w and 0 <= y + dy < h) or not cell[y + dy][x + dx]
                           for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)))
                cell[y][x] = LINE if edge else SKIN_SH


def mirror(cell):
    """The left half onto the right; the middle keeps a feature only where both sides have it."""
    h, w = len(cell), len(cell[0])
    xs = [x for row in cell for x, v in enumerate(row) if v]
    if not xs:
        return
    s = min(xs) + max(xs)  # (the mirror: x -> s - x)
    for y in range(h):
        for x in range(w):
            m = s - x
            if not (x * 2 < s and 0 <= m < w):
                continue
            l, r = cell[y][x], cell[y][m]
            if m - x <= 2 * MID:
                v = l if l == r else (SKIN if SKIN in (l, r) else l)
                cell[y][x] = cell[y][m] = v
            else:
                cell[y][m] = l


def far_eye(cell, keep=0.6):
    """The 3/4 FRONT view's far eye, cut in half by the outline: redrawn whole as the near eye (its lashes, white,
    iris and shine) narrowed to `keep` of its width, ending a skin pixel and the outline past it."""
    h, w = len(cell), len(cell[0])
    eyes = sorted((x, y) for y in range(h) for x in range(w) if cell[y][x] in EYE)
    if not eyes:
        return
    xs = sorted({x for x, _ in eyes})
    gap = max(range(1, len(xs)), key=lambda i: xs[i] - xs[i - 1])  # (the two eyes: split at the widest gap)
    near_x1, far_x0 = xs[gap - 1], xs[gap]
    ey = [y for _, y in eyes]
    y0, y1 = min(ey) - 2, max(ey)  # (with the lash line over it)
    near = [x for y in range(y0, y1 + 1) for x in range(near_x1 + 1) if cell[y][x] in EYE or (cell[y][x] == LINE and x > near_x1 - 16)]
    nx0 = min(near)
    nw = near_x1 - nx0 + 1
    fw = max(3, round(nw * keep))
    edge = max(max(x for x in range(w) if cell[y][x]) for y in range(y0 - 3, y0))  # (the outline above the eyes)
    fx0 = edge - 1 - fw  # (then a skin pixel, then the outline)
    for y in range(y0, y1 + 1):
        for x in range(far_x0 - 2, w):
            if cell[y][x] in EYE or cell[y][x] in (LINE, 2) or (not cell[y][x] and x < edge):
                cell[y][x] = SKIN
        for i in range(fw):
            v = cell[y][nx0 + int(i * nw / fw)]
            if v in EYE or v == LINE:
                cell[y][fx0 + i] = v
        cell[y][edge] = 2


def round_cheek(cell):
    """The 3/4 FRONT view's far cheek (the Developer 2026-11-02: 'the 3/4 side profile has a huge scoop out of the
    eye'): GPT pulls the head's outline in round the far eye. From the brows to under the eyes the outline on the face
    side follows a straight run from above the scoop to below it (the convex hull), skin filled in behind it (the old
    outline too: a little cheek past the far eye, not a double dark edge)."""
    h, w = len(cell), len(cell[0])
    eyes = [(x, y) for y in range(h) for x in range(w) if cell[y][x] in EYE]
    if not eyes:
        return
    y0, y1 = min(e[1] for e in eyes) - 6, max(e[1] for e in eyes) + 5
    edge = {y: max(x for x in range(w) if cell[y][x]) for y in range(y0, y1 + 1) if any(cell[y])}
    ys = sorted(edge)
    hull = []
    for y in ys:  # (the upper hull of the points (y, edge): the outline never bends in)
        while len(hull) >= 2:
            (ya, xa), (yb, xb) = hull[-2], hull[-1]
            if (xb - xa) * (y - ya) <= (edge[y] - xa) * (yb - ya):
                hull.pop()
            else:
                break
        hull.append((y, edge[y]))
    for (ya, xa), (yb, xb) in zip(hull, hull[1:]):
        for y in range(ya + 1, yb):
            nx = int(xa + (xb - xa) * (y - ya) / (yb - ya))
            if nx <= edge[y]:
                continue
            for x in range(edge[y], nx):  # (the old outline and the gap: skin)
                if x < 0 or x >= w:
                    continue
                if not cell[y][x] or cell[y][x] in (LINE, 2):
                    cell[y][x] = SKIN
            cell[y][nx] = 2


def main():
    im = Image.open(sys.argv[1]).convert("LA")
    px = im.load()
    for f in range(im.width // CW):
        ox = f * CW
        cell = [[px[ox + x, y][0] // 8 if px[ox + x, y][1] else 0 for x in range(CW)] for y in range(CH)]
        clean(cell)
        if f in (0, 1, 2, 3, 16, 17, 18, 19):  # (the FRONT and BACK views)
            mirror(cell)
        if f in (4, 5, 6):  # (the 3/4 FRONT view)
            far_eye(cell)
            round_cheek(cell)
        for y in range(CH):
            for x in range(CW):
                px[ox + x, y] = (cell[y][x] * 8, 255 if cell[y][x] else 0)
    im.save(sys.argv[1])
    print("symmetric", sys.argv[1])


if __name__ == "__main__":
    main()
