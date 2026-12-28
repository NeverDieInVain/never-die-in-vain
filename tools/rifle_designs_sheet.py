"""The rifle candidates' comparison sheet (docs/art/rifle_designs.png).
Usage: python tools/rifle_designs_sheet.py RENDERS_DIR OUT.png
RENDERS_DIR holds tools/preview_rifle_designs.gd's <type>_<view>.png and, from mission runs,
fp/<type>/firestand_002.5.png (cockpit) and back/<type>/firestand_003.2.png (--armcam=B).
Tri counts are read from RENDERS_DIR/tris.txt ("type light detail" per line) if present.
"""
import os
import sys

from PIL import Image, ImageDraw, ImageFont

src, out = sys.argv[1], sys.argv[2]
DESIGNS = [
    ("type21", "TYPE-21 BATTLE RIFLE", "The classic: long receiver under a carry handle, curved box magazine, vented handguard, long barrel."),
    ("type24", "TYPE-24 BULLPUP", "Action behind the hand riding the forearm, a big drum on top, offset sight, ported brake."),
    ("type19", "TYPE-19 LMG", "Belt-fed: belt can under the inner side, brass belt, finned heavy barrel, carry handle, folded bipod."),
    ("type26", "TYPE-26 CARBINE", "Short and fat: railed handguard over a grenade launcher, square suppressor, holo sight, long mag."),
    ("type28", "TYPE-28 LOOP", "Sculpted slab bullpup: the frame sweeps into a loop round the hand, magazine standing up on top, short heavy barrel."),
    ("type30", "TYPE-30 OPTIC", "Angular black bullpup: tall red-windowed optic, round-vented handguard, curved mag behind the grip, stepped muzzle."),
]
COLS = [
    ("bare", "the gun alone (right side)", None),
    ("q", "held, 3/4", (250, 60, 1100, 591)),
    ("side", "held, side", (300, 150, 1180, 700)),
    ("hand", "hand round the grip", None),
    ("pair", "the pair, from ahead", (240, 100, 1040, 600)),
    ("fp", "cockpit (firing)", (240, 300, 1040, 800)),
    ("back", "firing from behind: cases fly outboard", (190, 90, 1090, 652)),
]
TW, TH = 400, 250
HEAD, LABEL = 70, 92
tris = {}
if os.path.exists(os.path.join(src, "tris.txt")):
    for line in open(os.path.join(src, "tris.txt")):
        p = line.split()
        if len(p) >= 3:
            tris[p[0]] = (p[1], p[2])


def font(size):
    for f in ("arialbd.ttf", "arial.ttf", "DejaVuSans-Bold.ttf"):
        try:
            return ImageFont.truetype(f, size)
        except OSError:
            pass
    return ImageFont.load_default()


big, mid, small = font(30), font(19), font(15)
W = TW * len(COLS)
H = HEAD + 24 + len(DESIGNS) * (TH + LABEL)
sheet = Image.new("RGB", (W, H), (22, 24, 30))
d = ImageDraw.Draw(sheet)
d.text((14, 12), "TSF RIFLE CANDIDATES (Type-18A stays the default until picked)", fill=(255, 210, 120), font=big)
d.text((14, 48), "Each gun is drawn right-handed; the left hand holds the mirror image, so both eject outboard.", fill=(190, 195, 205), font=small)
for c, (_, name, _) in enumerate(COLS):
    d.text((c * TW + 8, HEAD + 2), name, fill=(150, 200, 255), font=small)
for r, (t, title, pitch) in enumerate(DESIGNS):
    y0 = HEAD + 24 + r * (TH + LABEL)
    tl = tris.get(t)
    d.text((10, y0 + 8), title, fill=(255, 255, 255), font=big)
    d.text((10, y0 + 44), pitch, fill=(200, 205, 215), font=mid)
    if tl:
        d.text((10, y0 + 68), "triangles: %s external, %s first-person (+144 per hand)" % tl, fill=(150, 160, 175), font=small)
    for c, (view, _, crop) in enumerate(COLS):
        if view == "fp":
            p = os.path.join(src, "fp", t, "firestand_002.5.png")
        elif view == "back":
            p = os.path.join(src, "back", t, "firestand_003.2.png")
        else:
            p = os.path.join(src, "%s_%s.png" % (t, view))
        if not os.path.exists(p):
            continue
        im = Image.open(p).convert("RGB")
        if crop:
            im = im.crop(crop)
        sheet.paste(im.resize((TW, TH), Image.LANCZOS), (c * TW, y0 + LABEL))
sheet.save(out)
print("saved", out, sheet.size)
