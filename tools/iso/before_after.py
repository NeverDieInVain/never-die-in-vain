"""BEFORE AND AFTER, A ROOM A PICTURE (the Developer 2026-11-30: "you best do a before and after for each room because
some rooms were mostly fine"). Pairs the audit's pictures (docs/lobby_audit/rooms, close: the base as it was) with the
same cameras after the remodel (rooms_after, close3), cropped to the room, side by side with a label.

  python tools/iso/before_after.py   -> docs/lobby_audit/before_after/<room>.png, and _all_<n>.png sheets
"""
import glob, os
from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
A = os.path.join(ROOT, "docs", "lobby_audit")
OUT = os.path.join(A, "before_after")
os.makedirs(OUT, exist_ok=True)
F = ImageFont.truetype("C:/Windows/Fonts/arialbd.ttf", 26)
W = 1000  # a panel's width


def lit(im):
    """The picture's box that isn't black (the room), the hint line at the top left out."""
    g = im.convert("L").point(lambda v: 255 if v > 14 else 0)
    g.paste(0, (0, 0, im.width, 44))
    return g.getbbox() or (0, 0, im.width, im.height)


def pair(name, before, after, label):
    a, b = Image.open(before).convert("RGB"), Image.open(after).convert("RGB")
    ba, bb = lit(a), lit(b)
    box = (max(0, min(ba[0], bb[0]) - 20), max(0, min(ba[1], bb[1]) - 20), min(a.width, max(ba[2], bb[2]) + 20), min(a.height, max(ba[3], bb[3]) + 20))
    a, b = a.crop(box), b.crop(box)
    h = int(round(a.height * W / a.width))
    a, b = a.resize((W, h), Image.LANCZOS), b.resize((W, h), Image.LANCZOS)
    sh = Image.new("RGB", (W * 2 + 12, h + 44), (16, 16, 20))
    sh.paste(a, (0, 44))
    sh.paste(b, (W + 12, 44))
    d = ImageDraw.Draw(sh)
    d.text((10, 8), "%s  -  BEFORE" % label, font=F, fill=(240, 200, 110))
    d.text((W + 22, 8), "AFTER", font=F, fill=(140, 230, 160))
    p = os.path.join(OUT, name + ".png")
    sh.save(p)
    return p


made = []
for f in sorted(glob.glob(os.path.join(A, "rooms", "*.png"))):
    r = os.path.splitext(os.path.basename(f))[0]
    g = os.path.join(A, "rooms_after", r + ".png")
    if r.startswith("heroes") or not os.path.exists(g):
        continue
    made.append(pair(r, f, g, r.upper()))
# the hangar's overview is small (the room is 18 x 14 m): its close-ups too; and the rooms' busiest close-up each
for r, n in (("hangar", 3), ("hangar", 6), ("hangar", 1), ("washroom", 0), ("rec", 0), ("rec", 3), ("office", 0), ("classroom", 0),
             ("hangar_way", 0), ("lobby", 0)):
    f, g = os.path.join(A, "close", "%s_%d.png" % (r, n)), os.path.join(A, "close3", "%s_%d.png" % (r, n))
    if os.path.exists(f) and os.path.exists(g):
        made.append(pair("%s_close_%d" % (r, n), f, g, "%s (close %d)" % (r.upper(), n)))
print(len(made), "pairs ->", OUT)
