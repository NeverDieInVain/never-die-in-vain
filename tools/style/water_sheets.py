"""WATER v2's comparison sheets: before | after pairs from tools/style/water_iter.gd / water_game_shots.sh grabs.

  python tools/style/water_sheets.py <in_dir> <out_dir> name:before.png:after.png [...]

Writes <out_dir>/<name>.png (the pair side by side, 960x540 each, labelled) and <out_dir>/contact_sheet.jpg (every
pair, stacked). Paths in the pairs are relative to <in_dir>.
"""
import os
import sys
from PIL import Image, ImageDraw, ImageFont

W, H = 960, 540


def font(sz):
    for f in ("C:/Windows/Fonts/consola.ttf", "C:/Windows/Fonts/arial.ttf"):
        if os.path.exists(f):
            return ImageFont.truetype(f, sz)
    return ImageFont.load_default()


def tile(path, label):
    im = Image.open(path).convert("RGB").resize((W, H), Image.LANCZOS)
    d = ImageDraw.Draw(im)
    d.rectangle((0, 0, 200, 34), fill=(0, 0, 0))
    d.text((10, 6), label, fill=(255, 255, 255), font=font(22))
    return im


def main():
    src, out = sys.argv[1], sys.argv[2]
    os.makedirs(out, exist_ok=True)
    rows = []
    for spec in sys.argv[3:]:
        name, a, b = spec.split(":")
        pair = Image.new("RGB", (W * 2 + 8, H + 40), (24, 24, 24))
        pair.paste(tile(os.path.join(src, a), "BEFORE"), (0, 40))
        pair.paste(tile(os.path.join(src, b), "AFTER"), (W + 8, 40))
        ImageDraw.Draw(pair).text((10, 8), name.replace("_", " ").upper(), fill=(230, 230, 230), font=font(24))
        pair.save(os.path.join(out, name + ".png"))
        rows.append(pair)
    sheet = Image.new("RGB", (rows[0].width, sum(r.height for r in rows)), (24, 24, 24))
    y = 0
    for r in rows:
        sheet.paste(r, (0, y))
        y += r.height
    sheet = sheet.resize((sheet.width // 2, sheet.height // 2), Image.LANCZOS)
    sheet.save(os.path.join(out, "contact_sheet.jpg"), quality=88)
    print("wrote", len(rows), "pairs and the contact sheet to", out)


main()
