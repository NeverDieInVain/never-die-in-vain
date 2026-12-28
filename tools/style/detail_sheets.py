"""GROUND PAINTERLY RELIEF / GROUND DETAIL sheets from tools/style/detail_shots.sh grabs.

python tools/style/detail_sheets.py SHOTS_DIR OUT_DIR
SHOTS_DIR/relief/<view>/mstyle_*_relief_off.png, _relief_on.png (views: noe, hover, foot, high) and
SHOTS_DIR/items/<view>/mstyle_*_gdetail_off.png, _gdetail_on.png. Each sheet: per view a row, OFF
left, ON right, the painterly reference (docs/art/style/painterly_concept_option3.png) at the bottom.
"""
import glob
import os
import sys

from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
REF = os.path.join(HERE, "..", "..", "docs", "art", "style", "painterly_concept_option3.png")
W, H = 960, 540


def shot(d, cfg):
    f = sorted(glob.glob(os.path.join(d, "mstyle_*_%s.png" % cfg)))
    return Image.open(f[-1]).convert("RGB").resize((W, H), Image.LANCZOS) if f else None


def sheet(src, views, a, b, title, out):
    rows = [(v, shot(os.path.join(src, v), a), shot(os.path.join(src, v), b)) for v in views]
    rows = [r for r in rows if r[1] is not None and r[2] is not None]
    ref = Image.open(REF).convert("RGB")
    ref = ref.resize((W, int(ref.height * W / ref.width)), Image.LANCZOS)
    img = Image.new("RGB", (2 * W, 40 + len(rows) * (H + 24) + ref.height + 24), (16, 17, 22))
    dr = ImageDraw.Draw(img)
    dr.text((10, 12), title, fill=(230, 230, 230))
    y = 40
    for v, ia, ib in rows:
        dr.text((10, y + 4), "%s: %s" % (v, a), fill=(200, 200, 200))
        dr.text((W + 10, y + 4), "%s: %s" % (v, b), fill=(200, 200, 200))
        img.paste(ia, (0, y + 24))
        img.paste(ib, (W, y + 24))
        y += H + 24
    dr.text((10, y + 4), "reference: docs/art/style/painterly_concept_option3.png", fill=(200, 200, 200))
    img.paste(ref, (W // 2, y + 24))
    img.save(out)
    print(out, img.size)


if __name__ == "__main__":
    src, out = sys.argv[1], sys.argv[2]
    os.makedirs(out, exist_ok=True)
    sheet(os.path.join(src, "relief"), ["noe", "hover", "foot", "high"], "relief_off", "relief_on",
          "GROUND PAINTERLY RELIEF: off / on (1080p, MSAA 2X, every PAINTERLY layer, GRASS off)", os.path.join(out, "relief_before_after.png"))
    sheet(os.path.join(src, "items"), ["hill", "shrine", "wall", "ruin", "flyover"], "gdetail_off", "gdetail_on",
          "GROUND DETAIL: off / on (1080p, MSAA 2X, every PAINTERLY layer, GRASS off)", os.path.join(out, "items_before_after.png"))
