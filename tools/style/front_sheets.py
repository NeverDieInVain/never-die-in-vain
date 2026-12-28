"""THE FRONT sheets from tools/style/front_all.sh grabs.

python tools/style/front_sheets.py AFTER_DIR BEFORE_DIR OUT_DIR [tag]
  OUT_DIR/front_before_after[_tag].png: per view a row, BEFORE (no front) left, AFTER right, the GPT
  reference (docs/art/style/painterly_frontline_ref.png) at the bottom.
python tools/style/front_sheets.py --pass AFTER_DIR OUT_PNG [title]
  one GPT critique sheet: the views (2 x 3) and the reference.
Each view dir holds mstyle_<T>_front_on.png (the last grab is used, or the one at the given time).
"""
import glob
import os
import sys

from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
REF = os.path.join(HERE, "..", "..", "docs", "art", "style", "painterly_frontline_ref.png")
VIEWS = [("noe", "cockpit, NOE across the line"), ("chase", "chase view, NOE"), ("hover", "cockpit, hovering 12 m in no man's land"),
         ("line", "30 m over the trench line"), ("high", "160 m up over our side: the band fading into green country")]
W, H = 960, 540


def shot(d, pick=-1):
    f = sorted(glob.glob(os.path.join(d, "mstyle_*_front_on.png")))
    return Image.open(f[pick]).convert("RGB").resize((W, H), Image.LANCZOS) if f else None


def ref_img(w):
    r = Image.open(REF).convert("RGB")
    return r.resize((w, int(r.height * w / r.width)), Image.LANCZOS)


def before_after(after, before, out, tag=""):
    rows = [(v, lab, shot(os.path.join(before, v)), shot(os.path.join(after, v))) for v, lab in VIEWS]
    rows = [r for r in rows if r[2] is not None and r[3] is not None]
    ref = ref_img(W)
    img = Image.new("RGB", (2 * W, 40 + len(rows) * (H + 24) + ref.height + 24), (16, 17, 22))
    dr = ImageDraw.Draw(img)
    dr.text((10, 12), "THE FRONT: before (no band) / after (1080p, MSAA 2X, every PAINTERLY layer, GRASS off) %s" % tag, fill=(230, 230, 230))
    y = 40
    for v, lab, a, b in rows:
        dr.text((10, y + 4), "BEFORE: %s" % lab, fill=(200, 200, 200))
        dr.text((W + 10, y + 4), "AFTER: %s" % lab, fill=(200, 200, 200))
        img.paste(a, (0, y + 24))
        img.paste(b, (W, y + 24))
        y += H + 24
    dr.text((10, y + 4), "GPT reference: docs/art/style/painterly_frontline_ref.png", fill=(200, 200, 200))
    img.paste(ref, (W // 2, y + 24))
    os.makedirs(os.path.dirname(out) or ".", exist_ok=True)
    img.save(out)
    print(out, img.size)


def pass_sheet(after, out, title):
    tiles = [(lab, shot(os.path.join(after, v))) for v, lab in VIEWS]
    tiles = [t for t in tiles if t[1] is not None]
    ref = ref_img(W)
    tiles.append(("THE REFERENCE (target look)", ref.resize((W, H), Image.LANCZOS)))
    cols = 2
    rows = (len(tiles) + 1) // 2
    img = Image.new("RGB", (cols * W, 40 + rows * (H + 24)), (16, 17, 22))
    dr = ImageDraw.Draw(img)
    dr.text((10, 12), title, fill=(230, 230, 230))
    for i, (lab, t) in enumerate(tiles):
        x = (i % cols) * W
        y = 40 + (i // cols) * (H + 24)
        dr.text((x + 10, y + 4), lab, fill=(200, 200, 200))
        img.paste(t, (x, y + 24))
    os.makedirs(os.path.dirname(out) or ".", exist_ok=True)
    img.save(out)
    print(out, img.size)


if __name__ == "__main__":
    if sys.argv[1] == "--pass":
        pass_sheet(sys.argv[2], sys.argv[3], sys.argv[4] if len(sys.argv) > 4 else "THE FRONT: in-game")
    else:
        before_after(sys.argv[1], sys.argv[2], os.path.join(sys.argv[3], "front_before_after%s.png" % ("_" + sys.argv[4] if len(sys.argv) > 4 else "")),
                     sys.argv[4] if len(sys.argv) > 4 else "")
