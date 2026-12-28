"""FARM FIELDS: the comparison sheets from tools/style/fields_all.sh's grabs.

  <out>/sheet_<shot>.png            fields OFF | ON, the same frozen moment (1080p MSAA 2X, every PAINTERLY layer)
  <out>/sheet_vs_reference.png      the satellite reference (loose inspiration) next to the district from above,
                                    the painterly concept next to the NOE view

python tools/style/fields_sheets.py [out]   (Pillow)
"""
import os
import sys
from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..", "..")
OUT = sys.argv[1] if len(sys.argv) > 1 else os.path.join(ROOT, "builds", "trailer", "fields")
RAW = os.path.join(OUT, "raw")
REF_TOP = os.path.join(ROOT, "docs", "art", "style", "ref_japan_village_topdown.png")
REF_PL = os.path.join(ROOT, "docs", "art", "style", "painterly_concept_option3.png")
SHOTS = [
    ("high_district", "From altitude (~750 m): a farming district north of Nakamura"),
    ("high_wild", "From altitude: the open country west of the valley (no farming)"),
    ("top_district", "Straight down (1.5 km): the district's patchwork, tracks and farmsteads"),
    ("noe", "NOE (28 m) north through the farmland by Okumura"),
    ("noe_chase", "NOE through the farmland, the chase view"),
    ("farmstead", "A farmstead close up: its yard, its tree belt, its fields"),
    ("items", "Farm items: hasa racks hung with straw, bales, hedgerows, a ditch, a track"),
    ("flyover", "TERRAIN FLYOVER (data/debug_scenes.json terrain_flyover)"),
]


def font(size):
    for f in ["C:/Windows/Fonts/segoeui.ttf", "C:/Windows/Fonts/arial.ttf"]:
        if os.path.exists(f):
            return ImageFont.truetype(f, size)
    return ImageFont.load_default()


def grabs(shot, cfg):
    d = os.path.join(RAW, shot)
    out = []
    for f in sorted(os.listdir(d)) if os.path.isdir(d) else []:
        if f.endswith("_fields_%s.png" % cfg):
            out.append(Image.open(os.path.join(d, f)).convert("RGB"))
    return out


def label(draw, xy, text, size=26):
    x, y = xy
    f = font(size)
    draw.text((x + 2, y + 2), text, fill=(0, 0, 0), font=f)
    draw.text((x, y), text, fill=(240, 240, 235), font=f)


def pair_sheet(shot, title):
    offs, ons = grabs(shot, "off"), grabs(shot, "on")
    if not offs or len(offs) != len(ons):
        print("missing", shot)
        return
    W, H = 960, 540
    sheet = Image.new("RGB", (2 * W + 12, 56 + len(ons) * (H + 8)), (18, 19, 24))
    d = ImageDraw.Draw(sheet)
    label(d, (12, 12), title + "   (left: fields off | right: FARM FIELDS)")
    for k, (a, b) in enumerate(zip(offs, ons)):
        y = 56 + k * (H + 8)
        sheet.paste(a.resize((W, H), Image.LANCZOS), (0, y))
        sheet.paste(b.resize((W, H), Image.LANCZOS), (W + 12, y))
    p = os.path.join(OUT, "sheet_%s.png" % shot)
    sheet.save(p)
    print(p)


def ref_sheet():
    top, noe = grabs("top_district", "on"), grabs("noe", "on")
    if not top or not noe or not os.path.exists(REF_TOP):
        print("missing reference inputs")
        return
    W, H = 960, 540
    sheet = Image.new("RGB", (2 * W + 12, 2 * (H + 56)), (18, 19, 24))
    d = ImageDraw.Draw(sheet)
    rt = Image.open(REF_TOP).convert("RGB")
    rt = rt.crop((0, 0, rt.width, min(rt.height, int(rt.width * H / W))))
    sheet.paste(rt.resize((W, H), Image.LANCZOS), (0, 56))
    sheet.paste(top[0].resize((W, H), Image.LANCZOS), (W + 12, 56))
    label(d, (12, 12), "Reference (satellite, loose inspiration)  |  FARM FIELDS straight down")
    sheet.paste(Image.open(REF_PL).convert("RGB").resize((W, H), Image.LANCZOS), (0, H + 112))
    sheet.paste(noe[0].resize((W, H), Image.LANCZOS), (W + 12, H + 112))
    label(d, (12, H + 68), "The painterly concept  |  FARM FIELDS at NOE")
    p = os.path.join(OUT, "sheet_vs_reference.png")
    sheet.save(p)
    print(p)


os.makedirs(OUT, exist_ok=True)
for s, t in SHOTS:
    pair_sheet(s, t)
ref_sheet()
