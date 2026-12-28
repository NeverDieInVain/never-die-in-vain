"""GROUND WASH / SPEED FX comparison sheets from tools/style/wash_shots.sh grabs.
  python tools/style/wash_sheets.py <grab_dir> <out_dir>
grab_dir holds <scene>/mstyle_<T>_<cfg>.png (gwash_off / gwash_on). Writes, each cell 960x540, labelled:
  sheet_hover_<scene>.png   rows 3 m / 8 m / 15 m (T 5, 12, 19), columns off | on
  sheet_noe.png             NOE ~700 km/h at 8 s: cockpit and chase, off | on
  strip_noe_<scene>.png     four consecutive frames (60 fps) with the wash on
"""
import os
import sys
from PIL import Image, ImageDraw, ImageFont

CW, CH = 960, 540


def cell(path, label):
    if not os.path.exists(path):
        im = Image.new("RGB", (CW, CH), (40, 0, 0))
    else:
        im = Image.open(path).convert("RGB").resize((CW, CH), Image.LANCZOS)
    d = ImageDraw.Draw(im)
    try:
        f = ImageFont.truetype("arial.ttf", 22)
    except OSError:
        f = ImageFont.load_default()
    d.rectangle((0, 0, 12 + 12 * len(label), 34), fill=(0, 0, 0))
    d.text((6, 5), label, fill=(255, 220, 120), font=f)
    return im


def grid(cells, cols, out):
    rows = (len(cells) + cols - 1) // cols
    W = Image.new("RGB", (CW * cols, CH * rows), (0, 0, 0))
    for i, c in enumerate(cells):
        W.paste(c, ((i % cols) * CW, (i // cols) * CH))
    W.save(out)
    print(out)


def main():
    src, out = sys.argv[1], sys.argv[2]
    os.makedirs(out, exist_ok=True)
    for sc in ["w_earth", "w_grass", "w_river", "w_earth_chase", "w_river_chase"]:
        if not os.path.isdir(os.path.join(src, sc)):
            continue
        cells = []
        for t, h in [("005.0", "3 m"), ("012.0", "8 m"), ("019.0", "15 m")]:
            for cfg, lab in [("gwash_off", "OFF"), ("gwash_on", "ON")]:
                cells.append(cell(os.path.join(src, sc, "mstyle_%s_%s.png" % (t, cfg)), "%s  hover %s  wash %s" % (sc, h, lab)))
        grid(cells, 2, os.path.join(out, "sheet_hover_%s.png" % sc))
    cells = []
    for sc in ["w_noe", "w_noe_chase"]:
        for cfg, lab in [("gwash_off", "OFF"), ("gwash_on", "ON")]:
            cells.append(cell(os.path.join(src, sc, "mstyle_008.0_%s.png" % cfg), "%s  ~700 km/h  wash %s" % (sc, lab)))
    grid(cells, 2, os.path.join(out, "sheet_noe.png"))
    for sc in ["w_noe", "w_noe_chase"]:
        # (mstyle_008.0, 008.017, 008.034, 008.050: four consecutive frames, in time order)
        d = os.path.join(src, sc)
        names = sorted((n for n in os.listdir(d) if n.endswith("_gwash_on.png")), key=lambda n: float(n.split("_")[1])) if os.path.isdir(d) else []
        cells = [cell(os.path.join(d, n), "%s  frame %d  %s" % (sc, i, n.split("_")[1])) for i, n in enumerate(names[:4])]
        grid(cells, 2, os.path.join(out, "strip_noe_%s.png" % sc))


if __name__ == "__main__":
    main()
