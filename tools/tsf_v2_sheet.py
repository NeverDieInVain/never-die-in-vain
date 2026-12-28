"""TSF v1 vs v2 comparison sheet from tools/preview_tsf_v2.gd renders.

Usage: python tools/tsf_v2_sheet.py out.png title panel.png[=label] ...
Each panel is a v1 | v2 render (v1 on the left); laid out two per row with a label strip.
"""
import sys
from PIL import Image, ImageDraw, ImageFont

out, title = sys.argv[1], sys.argv[2]
panels = []
for a in sys.argv[3:]:
    p, _, lab = a.partition("=")
    panels.append((p, lab or p))
W, H = 960, 540
COLS = 2
rows = (len(panels) + COLS - 1) // COLS
try:
    font = ImageFont.truetype("arialbd.ttf", 22)
    big = ImageFont.truetype("arialbd.ttf", 30)
except OSError:
    font = big = ImageFont.load_default()
S = Image.new("RGB", (W * COLS, 50 + rows * (H + 34)), (24, 26, 30))
d = ImageDraw.Draw(S)
d.text((16, 10), title, fill=(235, 235, 235), font=big)
for i, (p, lab) in enumerate(panels):
    x, y = (i % COLS) * W, 50 + (i // COLS) * (H + 34)
    im = Image.open(p).convert("RGB")
    im = im.resize((W, int(im.height * W / im.width)), Image.LANCZOS).crop((0, 0, W, H))
    S.paste(im, (x, y + 34))
    d.text((x + 12, y + 5), lab, fill=(220, 220, 220), font=font)
    d.text((x + 12, y + 40), "v1", fill=(255, 255, 255), font=big)
    d.text((x + W - 52, y + 40), "v2", fill=(255, 220, 120), font=big)
S.save(out)
print(out, S.size)
