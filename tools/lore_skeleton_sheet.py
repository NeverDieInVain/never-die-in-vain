"""The lore accurate skeleton (tools/blender/lore_skeleton.py -> assets/tsf/lore/lore_rig.json) drawn over the references, and beside the
Kagerou's current skeleton at the same scale. References are third-party, art-inbox only: the sheet goes wherever the argument says, never in git.
Run (PIL): python tools/lore_skeleton_sheet.py <out.png>
"""
import json
import os
import sys

from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
INBOX = os.path.join(ROOT, "art-inbox")
R = json.load(open(os.path.join(ROOT, "assets", "tsf", "lore", "lore_rig.json")))
NEW = (255, 40, 40)
OLD = (40, 120, 255)

# the Kagerou today, MechModel.RIG's numbers in the model frame
K_HIP, K_T, K_S = 10.05, 4.4, 4.6
OLD_C = {"pelvis": (0, 10.35, 0), "chest": (0, 14.85, 0), "head": (0, 16.0, -0.35)}  # (chest: the torso at the arms' height)
OLD_S = {"arm": (3.0, 14.85, 0), "elbow": (3.0, 11.45, 0), "fist": (3.0, 8.15, 0), "hip": (1.4, K_HIP, 0), "knee": (1.4, K_HIP - K_T, 0),
         "ankle": (1.4, K_HIP - K_T - K_S, 0), "toe": (1.4, 0, -1.4), "heel": (1.4, 0, 2.6)}
OLD_BONES = [("pelvis", "chest"), ("chest", "head"), ("chest", "_arm"), ("_arm", "_elbow"), ("_elbow", "_fist"), ("pelvis", "_hip"), ("_hip", "_knee"),
             ("_knee", "_ankle"), ("_ankle", "_toe"), ("_ankle", "_heel")]


def segs(centre, side, bones):
    out = []
    for s in (1, -1):
        for a, b in bones:
            pts = []
            for n in (a, b):
                if n.startswith("_"):
                    x, y, z = side[n[1:]]
                    pts.append((x * s, y, z))
                else:
                    pts.append(tuple(centre[n]))
            out.append(pts)
    return out


NEW_SEGS = segs(R["centre"], R["side"], [(a, b) for _, a, b in R["bones"]] + [(a, b) for _, a, b in R["side_bones"]])
OLD_SEGS = segs(OLD_C, OLD_S, OLD_BONES)


def draw(d, sgs, proj, col, w):
    for a, b in sgs:
        pa, pb = proj(a), proj(b)
        d.line((pa, pb), fill=col, width=w)
    for a, b in sgs:
        for p in (a, b):
            x, y = proj(p)
            r = w + 2
            d.ellipse((x - r, y - r, x + r, y + r), fill=(255, 255, 255), outline=col, width=2)


def panel(im, g, top, cx, side, sgs=NEW_SEGS, sc=1.0, z0=0.0):
    ppm = (g - top) / 18.0 * sc
    o = im.resize((int(im.width * sc), int(im.height * sc)), Image.LANCZOS)
    o = Image.blend(o, Image.new("RGB", o.size, (255, 255, 255)), 0.35)
    d = ImageDraw.Draw(o)
    proj = (lambda p: (cx * sc + (p[2] + z0) * ppm, g * sc - p[1] * ppm)) if side else (lambda p: (cx * sc + p[0] * ppm, g * sc - p[1] * ppm))
    draw(d, sgs, proj, NEW, 4)
    return o


font = ImageFont.load_default(22)
H = 1000
k = Image.open(os.path.join(INBOX, "lore-skeleton", "mls5_02.jpg")).convert("RGB")  # (official only: never the GPT Shiranui sheet)
f = Image.open(os.path.join(INBOX, "lore-skeleton", "F-15_Front.png")).convert("RGB")
b = Image.open(os.path.join(INBOX, "lore-skeleton", "You_just_went_full_eagle.png")).convert("RGB")
ps = [("over the Eagle line art (rear)", panel(b.crop((900, 0, 1730, 1460)), 1350, 92, 462, False, sc=H / 1460.0)),
      ("over the kit (front)", panel(k, 615, 53, 205, False, sc=H / 650.0)),
      ("over the anime model", panel(f, 660, 78, 300, False, sc=H / 740.0))]

# old against new, nothing else: 42 px a metre
ppm = 42.0
W = int(ppm * 13)
for name, proj in (("front: blue today, red lore accurate", lambda p: (W / 2 + p[0] * ppm, H - 120 - p[1] * ppm)),
                   ("side (facing left)", lambda p: (W / 2 + p[2] * ppm, H - 120 - p[1] * ppm))):
    o = Image.new("RGB", (W, H), (245, 245, 245))
    d = ImageDraw.Draw(o)
    for m in range(0, 21, 2):
        y = H - 120 - m * ppm
        d.line((0, y, W, y), fill=(215, 215, 215))
        d.text((4, y - 12), "%d m" % m, fill=(130, 130, 130), font=ImageFont.load_default(14))
    draw(d, OLD_SEGS, proj, OLD, 4)
    draw(d, NEW_SEGS, proj, NEW, 4)
    ps.append((name, o))

sheet = Image.new("RGB", (sum(p.width for _, p in ps) + 10 * (len(ps) - 1), H + 40), (30, 30, 30))
x = 0
d = ImageDraw.Draw(sheet)
for name, p in ps:
    sheet.paste(p, (x, 40))
    d.text((x + 8, 8), name, fill=(255, 255, 255), font=font)
    x += p.width + 10
sheet.save(sys.argv[1])
print(sheet.size)
