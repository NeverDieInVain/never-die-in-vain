"""The contractor pack's pictures (deliverables/tsf_rig_contractor_pack/pictures) from tools/contractor_pack.gd's renders and joints:
metre grids, the game's skeleton over the machine, and the current skeleton against the target one.
Run: python tools/contractor_pack_sheets.py <dir of raw_*.png>
"""
import json
import os
import shutil
import sys

from PIL import Image, ImageDraw, ImageFont

RAW = sys.argv[1]
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PACK = os.path.join(ROOT, "deliverables", "tsf_rig_contractor_pack")
PIC = os.path.join(PACK, "pictures")
os.makedirs(PIC, exist_ok=True)
J = json.load(open(os.path.join(PACK, "data", "current_kagerou_joints.json")))["standing"]
L = json.load(open(os.path.join(ROOT, "assets", "tsf", "lore", "lore_rig.json")))
W, H, ORTHO, LOOK = 2000, 2400, 26.0, 11.0
PPM = H / ORTHO
try:
    FONT = ImageFont.truetype("arial.ttf", 30)
    BIG = ImageFont.truetype("arialbd.ttf", 44)
    SM = ImageFont.truetype("arial.ttf", 24)
except OSError:
    FONT = BIG = SM = ImageFont.load_default()

U = {"front": lambda p: -p[0], "back": lambda p: p[0], "left": lambda p: p[2], "right": lambda p: -p[2]}
# (a, b) drawn as a bone
BONES = [("hips", "torso"), ("torso", "head")]
for s in "lr":
    BONES += [("torso", "arm" + s), ("arm" + s, "fore" + s), ("fore" + s, "hand" + s), ("hips", "thigh" + s), ("thigh" + s, "shin" + s), ("shin" + s, "foot" + s), ("hips", "unit" + s)]


def px(view, p):
    return (W / 2 + U[view](p) * PPM, H / 2 - (p[1] - LOOK) * PPM)


def grid(d, view_w=W):
    y0 = H / 2 + LOOK * PPM
    for m in range(-2, 25):
        y = y0 - m * PPM
        d.line([(0, y), (view_w, y)], fill=(255, 255, 255, 110 if m % 5 == 0 else 38), width=3 if m % 5 == 0 else 1)
        if m % 5 == 0:
            d.text((14, y - 36), "%d m" % m, font=FONT, fill=(20, 20, 30, 255))
    for m in range(-12, 13):
        x = view_w / 2 + m * PPM
        d.line([(x, 0), (x, H)], fill=(255, 255, 255, 110 if m % 5 == 0 else 38), width=3 if m % 5 == 0 else 1)
    d.line([(0, y0), (view_w, y0)], fill=(200, 40, 40, 255), width=4)


def title(d, s):
    d.rectangle([(0, 0), (W, 66)], fill=(20, 22, 30, 255))
    d.text((18, 8), s, font=BIG, fill=(255, 255, 255, 255))


def sheet(view, name, label, bones):
    im = Image.open(os.path.join(RAW, "raw_%s.png" % view)).convert("RGBA")
    ov = Image.new("RGBA", im.size, (0, 0, 0, 0))
    d = ImageDraw.Draw(ov)
    grid(d)
    if bones:
        for a, b in BONES:
            d.line([px(view, J[a]["model"]), px(view, J[b]["model"])], fill=(255, 40, 40, 255), width=7)
        for k in J:
            if k.startswith(("hipf", "hipb", "hatch", "door", "pad", "tas", "bdoor")):
                continue
            x, y = px(view, J[k]["model"])
            d.ellipse([x - 12, y - 12, x + 12, y + 12], fill=(255, 225, 0, 255), outline=(0, 0, 0, 255), width=3)
            if view in ("left", "front") and not k.endswith("l" if view == "left" else "r"):
                d.text((x + 16, y - 14), k, font=SM, fill=(255, 255, 255, 255), stroke_width=3, stroke_fill=(0, 0, 0, 255))
    title(d, label)
    Image.alpha_composite(im, ov).convert("RGB").save(os.path.join(PIC, name + ".png"))


sheet("front", "01_front_metre_grid", "CURRENT KAGEROU: FRONT (1 m grid, as it stands in game)", False)
sheet("left", "02_side_left_metre_grid", "CURRENT KAGEROU: SIDE, facing left (1 m grid)", False)
sheet("right", "03_side_right_metre_grid", "CURRENT KAGEROU: SIDE, facing right (1 m grid)", False)
sheet("back", "04_back_metre_grid", "CURRENT KAGEROU: BACK (1 m grid)", False)
sheet("front", "05_skeleton_over_front", "CURRENT SKELETON OVER THE MODEL: FRONT (joints, standing pose)", True)
sheet("left", "06_skeleton_over_side", "CURRENT SKELETON OVER THE MODEL: SIDE (joints, standing pose)", True)
top = Image.open(os.path.join(RAW, "raw_top.png")).convert("RGB")
top.save(os.path.join(PIC, "07_top.png"))
for raw, name in (("q_front", "08_three_quarter_front"), ("q_back", "09_three_quarter_back"), ("close_hips_side", "10_close_hips_and_thigh"),
                  ("close_shoulder", "11_close_shoulder"), ("close_unit", "12_close_jump_unit"), ("close_foot", "13_close_foot")):
    Image.open(os.path.join(RAW, "raw_%s.png" % raw)).convert("RGB").save(os.path.join(PIC, name + ".png"))
for a, b in (("_rest_front", "14_rest_pose_front"), ("_rest_side", "15_rest_pose_side")):
    shutil.move(os.path.join(PACK, "model", a + ".png"), os.path.join(PIC, b + ".png"))

# ---- the current skeleton against the target, metre grid, front and side, on the same ground
CW, CH = 2200, 1500
S = 68.0
cv = Image.new("RGB", (CW, CH), (246, 246, 248))
d = ImageDraw.Draw(cv)
Y0 = CH - 100
PAN = [(560, "FRONT", lambda p: -p[0]), (1650, "SIDE (facing left)", lambda p: p[2])]
for cx, name, f in PAN:
    for m in range(0, 20):
        y = Y0 - m * S
        d.line([(cx - 500, y), (cx + 500, y)], fill=(170, 170, 180) if m % 5 == 0 else (225, 225, 230), width=2 if m % 5 == 0 else 1)
        if m % 5 == 0:
            d.text((cx - 498, y - 30), "%d m" % m, font=SM, fill=(70, 70, 80))
    for m in range(-7, 8):
        x = cx + m * S
        d.line([(x, Y0 - 19 * S), (x, Y0)], fill=(225, 225, 230), width=1)
    d.line([(cx - 500, Y0), (cx + 500, Y0)], fill=(60, 60, 70), width=4)
    d.text((cx - 80, Y0 + 20), name, font=FONT, fill=(30, 30, 40))
    col = (30, 110, 220)
    for a, b in BONES:
        if a.startswith("hips") and b.startswith("unit"):
            continue
        pa, pb = J[a]["model"], J[b]["model"]
        d.line([(cx + f(pa) * S, Y0 - pa[1] * S), (cx + f(pb) * S, Y0 - pb[1] * S)], fill=col, width=7)
    for k in BONES:
        for q in k:
            p = J[q]["model"]
            x, y = cx + f(p) * S, Y0 - p[1] * S
            d.ellipse([x - 8, y - 8, x + 8, y + 8], fill=col)
    # the target's
    col = (235, 110, 20)

    def side(n, s):
        x, y, z = L["side"][n]
        return (x * s, y, z)

    def pt(n, s):
        return side(n[1:], s) if n.startswith("_") else tuple(L["centre"][n])

    for s in (1, -1):
        for n, a, b in L["bones"] + L["side_bones"]:
            if n in ("jump_mount", "pylon_mount"):
                continue
            pa, pb = pt(a, s), pt(b, s)
            d.line([(cx + f(pa) * S, Y0 - pa[1] * S), (cx + f(pb) * S, Y0 - pb[1] * S)], fill=col, width=5)
d.rectangle([(0, 0), (CW, 70)], fill=(20, 22, 30))
d.text((20, 10), "CURRENT SKELETON (blue, in-game standing pose)  vs  WORK-IN-PROGRESS TARGET (orange)", font=BIG, fill=(255, 255, 255))
cv.save(os.path.join(PIC, "16_current_vs_target_skeleton.png"))
print("sheets done")
