"""ROAD v2 (GROUND PAINTERLY's main road): before / after sheets from the grabs.

python tools/style/road_sheets.py DIR
  DIR/raw/{before,after}/<view>/mstyle_*.png (the views: chase, cockpit, high, close, front) ->
  DIR/road_v2_<view>.png: before over after, full frame at half size, plus a 2x crop of the road;
  DIR/road_v2_all.png: every view, before | after, side by side.
"""
import glob
import os
import sys

from PIL import Image, ImageDraw

out = sys.argv[1]
VIEWS = [  # name, label, crop box (x0, y0, x1, y1) of the 1920 x 1080 frame
    ("chase", "LOW CHASE ON THE ROAD (the Developer's view)", (560, 520, 1520, 1060)),
    ("cockpit", "NOE, IN THE SEAT", (640, 520, 1280, 880)),
    ("high", "30 M ABOVE THE ROAD", (700, 600, 1340, 960)),
    ("close", "CLOSE UP", (480, 420, 1440, 960)),
    ("front", "THE FRONT'S BAND (no man's land)", (420, 560, 1380, 1080)),
]


def grab(look, view):
    f = sorted(glob.glob(os.path.join(out, "raw", look, view, "mstyle_*.png")))
    return Image.open(f[0]).convert("RGB") if f else None


def label(im, text):
    d = ImageDraw.Draw(im)
    d.rectangle((0, 0, 12 + 8 * len(text), 26), fill=(0, 0, 0))
    d.text((6, 7), text, fill=(255, 255, 255))
    return im


rows = []
for view, name, box in VIEWS:
    a, b = grab("before", view), grab("after", view)
    if a is None or b is None:
        continue
    w, h = 960, 540
    cw, ch = (box[2] - box[0]), (box[3] - box[1])
    s = Image.new("RGB", (w + cw, 2 * max(h, ch)), (20, 20, 20))
    for k, (im, tag) in enumerate(((a, "BEFORE"), (b, "AFTER: ROAD v2"))):
        y = k * max(h, ch)
        s.paste(label(im.resize((w, h), Image.LANCZOS), "%s  %s" % (tag, name)), (0, y))
        s.paste(im.crop(box), (w, y))
    s.save(os.path.join(out, "road_v2_%s.png" % view))
    rows.append((a, b, name))
if rows:
    w, h = 960, 540
    s = Image.new("RGB", (2 * w, h * len(rows)), (20, 20, 20))
    for i, (a, b, name) in enumerate(rows):
        s.paste(label(a.resize((w, h), Image.LANCZOS), "BEFORE  " + name), (0, i * h))
        s.paste(label(b.resize((w, h), Image.LANCZOS), "AFTER  " + name), (w, i * h))
    s.save(os.path.join(out, "road_v2_all.png"))
print("sheets:", [r[2] for r in rows])
