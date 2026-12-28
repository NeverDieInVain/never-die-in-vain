"""TREES (graphics): before / after sheets from tools/style/tree_all.sh's grabs.
python tools/style/tree_sheet.py OUT_DIR
-> OUT_DIR/sheet_<scene>.png (CLASSIC trees | PAINTERLY trees, the same frozen moment),
   OUT_DIR/sheet_all.png (every scene, a row each) and OUT_DIR/sheet_reference.png (the painterly
   reference beside PAINTERLY at 15 m hover and NOE)."""
import glob
import os
import sys
from PIL import Image, ImageDraw, ImageFont

out = sys.argv[1]
here = os.path.dirname(os.path.abspath(__file__))
ref = os.path.join(here, "..", "..", "docs", "art", "style", "painterly_concept_option3.png")
NAMES = {"t_noe": "NOE OVER A FORESTED SLOPE (500 km/h)", "t_edge": "STANDING AT A FOREST EDGE",
    "t_hover": "15 M HOVER", "t_high": "HIGH UP (300 M)"}
try:
    font = ImageFont.truetype("arial.ttf", 26)
except OSError:
    font = ImageFont.load_default()


def grab(scene, cfg):
    f = sorted(glob.glob(os.path.join(out, scene, "mstyle_*_trees_%s.png" % cfg)))
    return Image.open(f[0]).convert("RGB") if f else None


def label(im, text):
    d = ImageDraw.Draw(im)
    d.rectangle((0, 0, d.textlength(text, font=font) + 20, 40), fill=(0, 0, 0))
    d.text((10, 6), text, fill=(255, 255, 255), font=font)


W = 960
rows = []
for scene in NAMES:
    a, b = grab(scene, "classic"), grab(scene, "painterly")
    if a is None or b is None:
        continue
    a = a.resize((W, W * a.height // a.width), Image.LANCZOS)
    b = b.resize((W, W * b.height // b.width), Image.LANCZOS)
    label(a, NAMES[scene] + ": TREES CLASSIC")
    label(b, "TREES PAINTERLY")
    row = Image.new("RGB", (W * 2 + 8, a.height), (20, 20, 20))
    row.paste(a, (0, 0))
    row.paste(b, (W + 8, 0))
    row.save(os.path.join(out, "sheet_%s.png" % scene))
    rows.append(row)
if rows:
    sheet = Image.new("RGB", (rows[0].width, sum(r.height + 8 for r in rows)), (20, 20, 20))
    y = 0
    for r in rows:
        sheet.paste(r, (0, y))
        y += r.height + 8
    sheet.save(os.path.join(out, "sheet_all.png"))
pl = [grab(s, "painterly") for s in ("t_hover", "t_noe")]
if all(p is not None for p in pl) and os.path.exists(ref):
    r = Image.open(ref).convert("RGB")
    r = r.resize((W, W * r.height // r.width), Image.LANCZOS)
    label(r, "THE REFERENCE")
    ims = [r]
    for p, n in zip(pl, ("15 M HOVER", "NOE")):
        p = p.resize((W, W * p.height // p.width), Image.LANCZOS)
        label(p, "TREES PAINTERLY: " + n)
        ims.append(p)
    sheet = Image.new("RGB", (W * 2 + 8, ims[0].height + ims[1].height + 8), (20, 20, 20))
    sheet.paste(ims[0], (0, 0))
    sheet.paste(ims[1], (W + 8, 0))
    sheet.paste(ims[2], (W // 2 + 4, ims[0].height + 8))
    sheet.save(os.path.join(out, "sheet_reference.png"))
print("sheets in", out)
