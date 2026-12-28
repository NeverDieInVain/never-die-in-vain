"""THE LORE ACCURATE TSF SKELETON (the Developer 2026-11-09: new TSF models on "our lore accurate TSF skeleton", "very unusual side
profile depth / dimension to it, its not just a box on legs"). Round 5, skeleton only: no mesh, nothing in the game reads it yet.

18 m to the top of the head (the wiki's F-15 height). Every front and rear position (X, Y) is read off metre grids over the OFFICIAL art only:
art-inbox/lore-skeleton (the Integral Works sheet, the wiki's line art and anime model, the Kotobukiya kit photos). The figures are turned, so
a width is the half-span between the two sides, mostly from the rear view. No GPT image is ever measured: not art-inbox/shiranui/concept_4view.webp,
not art-inbox/f15-stripped-frame-*.png. That last one (GPT's edit with the pauldrons and hip girdle off) only showed how the frame goes together
under the armour (the Developer: "just to show you an idea of it without the bulky armor in the way"); its proportions are wrong.
No official side view exists. Depth (Z): the legs' from the two Meshy models of the official art (models-inbox/t89n, art-inbox/kagerou/F15_rigged);
the arms' midway between those two models, which disagree (0.1 and 1.4 m behind the hips); the torso's and the pylon's unconfirmed.

How the frame goes together:
  a cross-beam through the pelvis to a bearing each side, each thigh hung from its bearing; a thin exposed spine with a ring on it;
  a chest block; a drum each side of the chest, and the arm hung straight off the drum (ONE shoulder joint).
The pauldrons and hip armour are plates on this frame: a pauldron rides on the drum (parented so the arm doesn't move it),
the skirts on the pelvis, and neither has a joint of the frame's own.

Round 5 (the Developer 2026-11-09, their own bones drawn on the F-15's rear view on a metre grid, art-inbox/kagerou/my skelly.png): widths and
heights from those marks, the two sides averaged (the art is turned and the near leg is enlarged by perspective); a two-joint spine, as they drew it.
Moved from the marks on purpose: the hips 0.3 m lower (the marks sit on the pelvis's top corners), the knees 0.3 m lower (on the top edge of the black
knee pocket), the head's pivot kept at the neck, and the ankle's height measured to that foot's own sole (the feet stand at different heights in the art).
Depth (Z) is round 4's.

Joints are Godot's model frame (X right of centre, mirrored; Y up; -Z forward), the same as MechModel's RIG tables.
Run: blender -b -P tools/blender/lore_skeleton.py
Out: assets/tsf/lore/src/lore_skeleton.blend (the armature), assets/tsf/lore/lore_rig.json
"""
import json
import math
import os

import bpy

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, "assets", "tsf", "lore")

# centre line
CENTRE = {
    "pelvis": (0.0, 12.3, 0.0),
    "hip_beam": (0.0, 11.3, 0.0),  # the cross-beam's middle, level with the hips
    "chest": (0.0, 13.5, -0.45),  # the chest block's underside: the spine's one bend, up from the pelvis
    "collar": (0.0, 15.8, -0.45),  # on the chest's centre line, level with the drums
    "neck": (0.0, 16.5, -0.4),
    "head_top": (0.0, 18.0, -0.6),
}
# one side (+X; the other is mirrored)
SIDE = {
    "shoulder": (2.25, 15.75, 0.75),  # the drum's centre: the arm's one joint
    "pauldron_end": (5.2, 17.0, 0.75),  # the pauldron's hollow outer end (no sweep back: its depth is unknown)
    "elbow": (3.5, 12.75, 0.75),
    "wrist": (4.3, 10.25, 0.65),
    "fist": (4.35, 9.6, 0.3),
    "hip": (1.67, 11.3, 0.0),  # the bearing on the end of the cross-beam
    "knee": (2.05, 6.7, 0.1),
    "ankle": (3.4, 1.7, 0.7),
    "ball": (3.4, 0.6, -1.0),  # where the toes bend
    "toe": (3.4, 0.0, -2.5),
    "heel": (3.4, 0.0, 2.2),
    "jump_mount": (2.4, 11.8, 1.0),  # the jump unit's gimbal, on the hip armour
    "pylon_mount": (1.0, 15.6, 1.4),  # the weapon pylon, on the chest's back
}
# (bone, head joint, tail joint, parent): "_" is the side's own joint, mirrored for the other side
CENTRE_BONES = [("spine", "pelvis", "chest", None), ("chest", "chest", "neck", "spine"), ("head", "neck", "head_top", "chest")]
SIDE_BONES = [
    ("clavicle", "collar", "_shoulder", "chest"), ("pauldron", "_shoulder", "_pauldron_end", "clavicle"),
    ("upper_arm", "_shoulder", "_elbow", "clavicle"), ("forearm", "_elbow", "_wrist", "upper_arm"), ("hand", "_wrist", "_fist", "forearm"),
    ("hip_link", "hip_beam", "_hip", None), ("thigh", "_hip", "_knee", "hip_link"), ("shin", "_knee", "_ankle", "thigh"),
    ("foot", "_ankle", "_ball", "shin"), ("toes", "_ball", "_toe", "foot"), ("heel", "_ankle", "_heel", "shin"),
    ("jump_mount", "pelvis", "_jump_mount", None), ("pylon_mount", "collar", "_pylon_mount", "chest"),
]
CENTRE_NAMES = [b[0] for b in CENTRE_BONES]


def joint(name, side):
    if name.startswith("_"):
        x, y, z = SIDE[name[1:]]
        return (x * side, y, z)
    return CENTRE[name]


def to_blender(p):
    return (p[0], -p[2], p[1])  # (Godot's -Z forward is Blender's +Y, as the glTF exporter maps it)


def dist(a, b):
    return math.dist(a, b)


bpy.ops.wm.read_factory_settings(use_empty=True)
arm = bpy.data.armatures.new("lore_skeleton")
ob = bpy.data.objects.new("lore_skeleton", arm)
bpy.context.collection.objects.link(ob)
bpy.context.view_layer.objects.active = ob
bpy.ops.object.mode_set(mode="EDIT")
made = {}
lengths = {}


def add(name, a, b, parent):
    e = arm.edit_bones.new(name)
    e.head, e.tail = to_blender(a), to_blender(b)
    if parent:
        e.parent = made[parent]
    made[name] = e
    lengths[name] = round(dist(a, b), 3)


for n, a, b, p in CENTRE_BONES:
    add(n, joint(a, 1), joint(b, 1), p)
for side, tag in ((1, ".R"), (-1, ".L")):
    for n, a, b, p in SIDE_BONES:
        add(n + tag, joint(a, side), joint(b, side), None if p is None else (p if p in CENTRE_NAMES else p + tag))
bpy.ops.object.mode_set(mode="OBJECT")

os.makedirs(os.path.join(OUT, "src"), exist_ok=True)
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, "src", "lore_skeleton.blend"))
with open(os.path.join(OUT, "lore_rig.json"), "w") as f:
    json.dump({"height": 18.0, "centre": CENTRE, "side": SIDE,
               "bones": [[n, a, b] for n, a, b, _ in CENTRE_BONES], "side_bones": [[n, a, b] for n, a, b, _ in SIDE_BONES],
               "lengths": {k: v for k, v in lengths.items() if not k.endswith(".L")}}, f, indent=1)
print("LORE SKELETON: %d bones" % len(arm.bones))
for k in ("spine", "chest", "upper_arm.R", "forearm.R", "thigh.R", "shin.R"):
    print("  %-12s %.2f m" % (k, lengths[k]))
