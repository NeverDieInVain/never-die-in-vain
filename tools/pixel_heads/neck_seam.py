"""NECK SEAM (the Developer 2026-10-31: "a tool that attaches a head asset to the same neck seam on a body every time,
rather than doing it per pixel sprite"). The game pins a head cell's ANCHOR to the top of the 3D neck, so a head sits
right when its face lands in the cell exactly where the approved head's does. Until now every Sunburst take needed its
neck row picked by hand (build_gpt_c48.sh's --neck-y=508 / 484 / 520..., --neck-auto offsets -2 / -6 / -14 / -22).
This finds it instead: it lines the take's FACE (skin, eyes, mouth: the hair ignored, it differs per style) up with an
approved reference head's face, cell pixel for cell pixel, and reports the source row that does it.

The reference is a row of the approved c48 atlas (assets/sprites/pilot_heads_gptc48.png), one per face; for a finer
cell (c70) its face is scaled up round the anchor by the cells' ratio, so the head lands at the same place in the world.

  python tools/pixel_heads/neck_seam.py fit <take.png> [--size=48|70|96] [--ref=bob] [--scale=<f>]
      -> the take's neck row (--neck-y) and how well the face matches; then build the row with gpt_heads.py --neck-y=<it>
  python tools/pixel_heads/neck_seam.py build <take.png> <out prefix> [--size=..] [--ref=..] [gpt_heads.py flags...]
      -> fit, then gpt_heads.py with that --neck-y (the row PNG <prefix><size>.png); --grid for a take drawn on
         head_template.py's grid (--scale=<its block>): the grid's own neck point, no fitting
  python tools/pixel_heads/neck_seam.py audit <atlas.png> [--size=48|70|96] [--ref=auto] [--rows=a,b] [--names=a,b,..]
      -> every row's drift from the reference (cell px; 0 = on the seam), and shots/neck_seam_audit.png: each row's
         front / 3/4 / side with the reference's face outline (cyan) and the anchor (red) over it
"""
import os
import subprocess
import sys

from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
_argv, sys.argv = sys.argv, [sys.argv[0]]  # (gpt_heads reads its flags from argv at import: give it none)
import gpt_heads as gh  # noqa: E402
sys.argv = _argv

REF_ATLAS = "assets/sprites/pilot_heads_gptc48.png"
C48_ROWS = ["bob", "long", "lowpony", "wolf", "buns", "m_short", "m_crew", "m_undercut", "m_shaggy", "m_slick",
            "mo_short", "mo_crew", "mo_undercut", "mo_shaggy", "mo_slick", "fo_bob", "fo_long", "fo_lowpony", "fo_wolf",
            "fo_buns", "a2_lowpony", "a3_lowpony", "tachibana", "kurenai"]  # (Chibi.GPT_C48_HAIR)
SCALE = {48: 7.995, 70: 5.514, 96: 4.0}  # source px per cell px (build_gpt_c48.sh's --f, and the c70 trial's)
WORLD_K = {48: 1.0, 70: 1.45, 96: 2.0}  # a cell's pixels per c48 pixel at the same world size (Chibi.GPT_C70_K)
PANEL_TOP = 150  # gpt_heads.panels() crops each panel from this sheet row
SKINLIKE = gh.FACE | gh.EYE | {gh.MOUTH, gh.LASH, gh.BLUSH}
DIRS = (0, 1, 2)  # front, 3/4 front, side (the back views show no face)


def arg(name, default=None):
    for a in sys.argv:
        if a.startswith(f"--{name}="):
            return a.split("=", 1)[1]
    return default


def cell_of(size):
    return gh.SIZES[size][0], gh.SIZES[size][1], gh.SIZES[size][2]


def atlas_cells(path, size, row):
    """The base frames (directions 0..4) of one atlas row, as slot grids."""
    cw, ch, _ = cell_of(size)
    im = Image.open(path).convert("LA")
    out = []
    for d in range(5):
        c = im.crop((d * 4 * cw, row * ch, (d * 4 + 1) * cw, (row + 1) * ch))
        px = c.load()
        out.append([[(px[x, y][0] // 8 if px[x, y][1] else gh.EMPTY) for x in range(cw)] for y in range(ch)])
    return out


def face_mask(cell, size):
    """The face's pixels above the anchor (the neck under it is cut in every head)."""
    cw, ch, anchor = cell_of(size)
    # (from the eyes down only: the forehead and scalp are hair or bare skin by style; a bald head is skin all over)
    eyes = [y for y in range(anchor[1] + 1) for x in range(cw) if cell[y][x] in gh.EYE]
    y0 = min(eyes) - 1 if eyes else 0
    return {(x, y) for y in range(max(y0, 0), anchor[1] + 1) for x in range(cw) if cell[y][x] in SKINLIKE}


def ref_masks(size, ref):
    """The reference face per direction, in this cell size's pixels (c48's scaled round the anchor)."""
    row = C48_ROWS.index(ref)
    cells = atlas_cells(REF_ATLAS, 48, row)
    _, _, a48 = cell_of(48)
    cw, ch, a = cell_of(size)
    k = WORLD_K[size]
    out = {}
    for d in DIRS:
        m48 = face_mask(cells[d], 48)
        if size == 48:
            out[d] = m48
            continue
        m = set()
        for y in range(a[1] + 1):
            for x in range(cw):
                sx, sy = a48[0] + (x + 0.5 - a[0]) / k, a48[1] + (y + 0.5 - a[1]) / k
                if (int(sx), int(sy)) in m48 and sy >= 0:
                    m.add((x, y))
        out[d] = m
    return out


def iou(a, b):
    return len(a & b) / max(1, len(a | b))


def best_shift(mask, ref, span=8):
    """The vertical shift (cell px, + = down) that lines the mask up with the reference best, and its overlap."""
    best = (0, -1.0)
    for dy in range(-span, span + 1):
        s = iou({(x, y + dy) for x, y in mask}, ref)
        if s > best[1] + 1e-9 or (abs(s - best[1]) < 1e-9 and abs(dy) < abs(best[0])):
            best = (dy, s)
    return best


def take_views(path):
    im = Image.open(path).convert("RGB")
    views = {}
    for i, p in gh.panels(im):
        w, h = p.size
        px = p.load()
        views[i] = (p, [[gh.classify(px[x, y]) for x in range(w)] for y in range(h)], w, h)
    return views


def fit(path, size, ref, f):
    """The sheet row of the take's neck point that puts its face on the reference's."""
    views = take_views(path)
    refm = ref_masks(size, ref)
    img, lab, w, h = views[0]
    gh.SIZES = dict(gh.SIZES)
    gh.NO_BLUSH, gh.OLD_MOUTH = True, True

    def score(neck_row):
        gh.NECK_Y = neck_row - PANEL_TOP
        cell = gh.shrink(img, lab, w, h, size, True, f)
        return best_shift(face_mask(cell, size), refm[0])

    # the template puts the neck near this row; the face's own drift says how far off it is, a source row a step
    try:
        guess = gh.measure_neck(path) - 4
    except StopIteration:  # (long hair round the chin: no narrowing to find; the template's row)
        guess = 565
    for _ in range(4):
        dy, _s = score(guess)
        if dy == 0:
            break
        guess -= round(dy * f)  # (the face too low in the cell -> the neck point lower on the sheet)
    # then the best source row round it (sub-cell-pixel: a few rows either side)
    cands = []
    for r in range(guess - int(f), guess + int(f) + 1, max(1, int(f) // 4)):
        dy, s = score(r)
        cands.append((dy != 0, -s, abs(r - guess), r, s))
    cands.sort()
    _, _, _, row, s = cands[0]
    # the other views with that row: their own drift (the template should line them up; reported, not fixed)
    side = {}
    for d in DIRS[1:]:
        img2, lab2, w2, h2 = views[d]
        gh.NECK_Y = row - PANEL_TOP
        side[d] = best_shift(face_mask(gh.shrink(img2, lab2, w2, h2, size, True, f), size), refm[d])
    return row, s, side


def family(name):
    """A row's face: the young woman, the young man, the older man, the older woman (C48_ROWS' prefixes)."""
    for pre, ref in (("mo_", "mo_short"), ("m_", "m_short"), ("fo_", "fo_bob")):
        if name.startswith(pre):
            return ref
    return "fo_bob" if name in ("tachibana", "kurenai") else "bob"


def audit(path, size, ref, rows, names):
    refs = {}
    cw, ch, a = cell_of(size)
    im = Image.open(path).convert("LA")
    nrows = im.height // ch
    rows = rows or list(range(nrows))
    sc = 4
    sheet = Image.new("RGB", (len(DIRS) * cw * sc + 260, len(rows) * ch * sc), (74, 80, 91))
    dr = ImageDraw.Draw(sheet)
    pal = {k: c for c, k in gh.KEYS if k}
    pal[gh.OUTER] = pal[gh.LINE]
    pal[gh.LASH] = pal[gh.LINE]
    bad = 0
    for i, r in enumerate(rows):
        cells = atlas_cells(path, size, r)
        name = names[r] if names and r < len(names) else str(r)
        rname = family(name) if ref == "auto" else ref
        if rname not in refs:
            refs[rname] = ref_masks(size, rname)
        refm = refs[rname]
        res = []
        for j, d in enumerate(DIRS):
            dy, s = best_shift(face_mask(cells[d], size), refm[d])
            res.append((dy, s))
            ox, oy = j * cw * sc, i * ch * sc
            for y in range(ch):
                for x in range(cw):
                    v = cells[d][y][x]
                    if v:
                        dr.rectangle((ox + x * sc, oy + y * sc, ox + x * sc + sc - 1, oy + y * sc + sc - 1), fill=pal.get(v, (255, 0, 255)))
            for x, y in refm[d]:  # the reference face's outline
                if any((x + ex, y + ey) not in refm[d] for ex, ey in ((1, 0), (-1, 0), (0, 1), (0, -1))):
                    dr.rectangle((ox + x * sc + 1, oy + y * sc + 1, ox + x * sc + sc - 2, oy + y * sc + sc - 2), fill=(60, 230, 240))
            ax, ay = ox + a[0] * sc, oy + a[1] * sc
            dr.line((ax - 10, ay, ax + 10, ay), fill=(240, 40, 40), width=2)
            dr.line((ax, ay - 10, ax, ay + 10), fill=(240, 40, 40), width=2)
        off = res[0][0] != 0
        bad += off
        txt = f"{name}\nfront {res[0][0]:+d} px ({res[0][1]:.2f})\n3/4 {res[1][0]:+d}  side {res[2][0]:+d}"
        dr.text((len(DIRS) * cw * sc + 10, i * ch * sc + 10), txt, fill=(255, 120, 120) if off else (240, 230, 210))
        print(f"{name:12s} front {res[0][0]:+d} px (match {res[0][1]:.2f})   3/4 {res[1][0]:+d}   side {res[2][0]:+d}"
              + ("   <- OFF THE SEAM" if off else ""))
    os.makedirs("shots", exist_ok=True)
    sheet.save("shots/neck_seam_audit.png")
    print("saved shots/neck_seam_audit.png;", bad, "row(s) off the seam")


def main():
    if len(sys.argv) < 3 or sys.argv[1] not in ("fit", "build", "audit"):
        print(__doc__)
        sys.exit(1)
    cmd, src = sys.argv[1], sys.argv[2]
    size = int(arg("size", 48))
    ref = arg("ref", "auto" if cmd == "audit" else "bob")
    if cmd == "audit":
        rows = [int(v) for v in arg("rows").split(",")] if arg("rows") else None
        names = arg("names").split(",") if arg("names") else (C48_ROWS if size == 48 else None)
        audit(src, size, ref, rows, names)
        return
    f = float(arg("scale", SCALE[size]))
    if "--grid" in sys.argv:  # (drawn on head_template.py's grid: the neck point IS the grid's; nothing to fit)
        row, flag = 565, ["--grid"]
        print("neck row 565 (the grid's)")
    else:
        row, s, side = fit(src, size, ref, f)
        flag = [f"--neck-y={row}"]
        print(f"neck row {row}  (face match {s:.2f} against '{ref}'; 3/4 drift {side[1][0]:+d} px, side {side[2][0]:+d} px)")
    if cmd == "build":
        out = sys.argv[3]
        rest = [a for a in sys.argv[4:] if not a.startswith(("--size=", "--ref=", "--scale=", "--grid"))]
        subprocess.run([sys.executable, os.path.join(HERE, "gpt_heads.py"), src, out, f"--f={f}", f"--only={size}"]
                       + flag + rest, check=True)


if __name__ == "__main__":
    main()
