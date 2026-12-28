"""Tile PNG frames into one labelled contact sheet.
Usage: python tools/contact_sheet.py out.png cols scale frame1.png frame2.png ...
"""
import os
import sys

from PIL import Image, ImageDraw

out, cols, scale = sys.argv[1], int(sys.argv[2]), float(sys.argv[3])
frames = sys.argv[4:]
ims = [Image.open(f).convert("RGB") for f in frames]
w, h = int(ims[0].width * scale), int(ims[0].height * scale)
rows = (len(ims) + cols - 1) // cols
sheet = Image.new("RGB", (w * cols, h * rows), (20, 20, 20))
d = ImageDraw.Draw(sheet)
for i, (im, f) in enumerate(zip(ims, frames)):
    x, y = (i % cols) * w, (i // cols) * h
    sheet.paste(im.resize((w, h)), (x, y))
    d.text((x + 6, y + 4), os.path.basename(f)[:-4], fill=(255, 255, 0))
sheet.save(out)
