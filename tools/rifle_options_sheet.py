"""The Type-18A design-pass comparison sheet: a row per type (the current gun first), columns side /
3/4 / rear 3/4 / first person / held by a TSF, from tools/blender/render_rifle_options.py's PNGs.

    python tools/rifle_options_sheet.py <png dir> <out.png> [tris.txt] [rows,...] [title]

tris.txt: the TRIS lines tools/rifle_design_dump.gd prints (optional, shown under each title).
"""
import os
import sys

from PIL import Image, ImageDraw, ImageFont

PNG, OUT = sys.argv[1], sys.argv[2]
TRIS = {}
if len(sys.argv) > 3 and os.path.exists(sys.argv[3]):
    for ln in open(sys.argv[3], encoding="utf-8", errors="ignore"):
        if ln.startswith("TRIS "):
            p = ln.split()
            TRIS[p[1]] = " / ".join(p[3::2])

ROWS = [
    ("type18", "CURRENT  Type-18A (for reference)", "Today's in-game gun: straight boxes, square shroud, the rod under the barrel."),
    ("t18r", "A  REFINED", "Same layout, re-cut: chamfered stepped receiver, raked nose, recessed well, round barrel + ported round brake."),
    ("t18s", "B  BRACE STOCK", "A's front, a skeletal folding stock over the forearm: hinge knuckle, two struts, butt pad, saddle on the forearm armour."),
    ("t18b", "C  BULLPUP", "Action rides the forearm, magazine behind the grip (inner flank), long barrel in a slim finned round shroud, no stock."),
    ("t18h", "D  HEAVY", "Fat finned shroud, big drum ahead of the grip, prominent underslung 120 mm with breech lever, buffer tube, big brake."),
    ("t18x", "B2  STOCKED TYPE-18A (full redesign)", "Raked stepped receiver, curved-look mag, long octagonal shroud, exposed barrel + squared ported brake, 120 mm under it; open-triangle folding stock, saddle braced on the forearm."),
]
if len(sys.argv) > 4:  # a subset / order of rows: t18x,t18s,type18
    want = sys.argv[4].split(",")
    ROWS = [r for w in want for r in ROWS if r[0] == w]
COLS = [("side", "side (outer)"), ("34", "3/4 front"), ("rear", "3/4 rear (inner side)"), ("fp", "first person (cockpit)"), ("held", "held by a TSF")]
CW = [520, 420, 420, 470, 380]
RH = 330
HEAD = 64
TITLE = 70


def font(sz, bold=False):
    for f in (["arialbd.ttf", "segoeuib.ttf"] if bold else ["arial.ttf", "segoeui.ttf"]):
        try:
            return ImageFont.truetype(f, sz)
        except OSError:
            pass
    return ImageFont.load_default()


W = sum(CW)
H = TITLE + 26 + len(ROWS) * (RH + HEAD)
sheet = Image.new("RGB", (W, H), (22, 23, 27))
d = ImageDraw.Draw(sheet)
d.text((14, 10), (sys.argv[5] if len(sys.argv) > 5 else "TYPE-18A 36 mm ASSAULT CANNON  -  DESIGN PASS (pick one)"), fill=(250, 205, 120), font=font(30, True))
d.text((14, 46), "Right-hand gun shown (the left hand holds its mirror image). Renders of the in-game meshes (Blender, flat colours: the game adds the gun-metal wear/stencils).", fill=(190, 190, 200), font=font(16))
x = 0
for (k, lab), w in zip(COLS, CW):
    d.text((x + 10, TITLE + 4), lab, fill=(150, 200, 255), font=font(17, True))
    x += w
y = TITLE + 26
for t, name, desc in ROWS:
    d.text((12, y + 6), name, fill=(255, 255, 255), font=font(26, True))
    d.text((12, y + 38), desc + ("     triangles LOD0/1/2: " + TRIS[t] if t in TRIS else ""), fill=(200, 200, 205), font=font(16))
    x = 0
    for (k, _), w in zip(COLS, CW):
        p = os.path.join(PNG, "%s_%s.png" % (t, k))
        if os.path.exists(p):
            im = Image.open(p).convert("RGB")
            sc = min(w / im.width, RH / im.height)
            im = im.resize((int(im.width * sc), int(im.height * sc)), Image.LANCZOS)
            sheet.paste(im, (x + (w - im.width) // 2, y + HEAD + (RH - im.height) // 2))
        x += w
    y += RH + HEAD
os.makedirs(os.path.dirname(OUT), exist_ok=True)
sheet.save(OUT)
print("wrote", OUT, sheet.size)
