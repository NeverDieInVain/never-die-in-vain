"""A contact sheet of screenshots: python tools/lounge_props/contact_sheet.py OUT.png COLS a.png b.png ...

Each shot scaled to a cell (640 px wide), its file name under it, on the lounge's navy.
"""
import os
import sys

from PIL import Image, ImageDraw, ImageFont

out, cols = sys.argv[1], int(sys.argv[2])
files = sys.argv[3:]
W = 640
ims = [Image.open(f).convert("RGB") for f in files]
H = max(round(im.height * W / im.width) for im in ims)
rows = (len(ims) + cols - 1) // cols
pad, lab = 12, 22
sheet = Image.new("RGB", (cols * (W + pad) + pad, rows * (H + lab + pad) + pad), (11, 19, 37))
d = ImageDraw.Draw(sheet)
try:
    f = ImageFont.truetype("C:/Windows/Fonts/bahnschrift.ttf", 16)
except OSError:
    f = ImageFont.load_default()
for i, (im, fn) in enumerate(zip(ims, files)):
    x = pad + (i % cols) * (W + pad)
    y = pad + (i // cols) * (H + lab + pad)
    sheet.paste(im.resize((W, round(im.height * W / im.width)), Image.LANCZOS), (x, y))
    name = os.path.splitext(os.path.basename(fn))[0].replace("lounge_lobbyshot_", "").replace("lounge_", "")
    d.text((x + 2, y + H + 3), name, fill=(230, 200, 120), font=f)
sheet.save(out, optimize=True)
print(out, sheet.size)
