"""THE NEW KAGEROU SKELETON (the Developer 2026-11-09): Meshy's rigged skeleton as the basis (art-inbox/kagerou/Kagerou_Meshy_Skeleton.zip), its layout: the spine up
the middle, the shoulders out from the top of it, a hand and a foot; the extra spine bones, neck, fingers and toes removed. "Keep our hip position etc": heights and
widths are the Developer's own marks (art-inbox/kagerou/my skelly.png), mirrored; the depth (Z) and the joints they did not mark (collar, hand, foot) are from Meshy's, measured from its hip joint.
19 bones. Nothing in the game reads it yet.
Run: blender -b -P tools/blender/kagerou_skeleton.py
Out: assets/tsf/lore/src/kagerou_skeleton.blend, assets/tsf/lore/kagerou_skeleton.json
Joints are Godot's model frame (X right of centre, mirrored; Y up; -Z forward).
"""
import json
import os

import math

import bpy

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, "assets", "tsf", "lore")

# (the Developer 2026-11-09: the real kit sets the leg proportions, its thigh longer than its shin: the knee down 0.4 m as a first try, the hip stays.)
# (the Developer 2026-11-09: "adjust the hip where you think is right": hip and pelvis down 0.6 m to the Meshy reference, 0.5 m of it out of the shin and 0.1 m out of the thigh; the waist and everything above stay, so the spine is longer.)
# (the Developer 2026-11-09: the whole foot 25% smaller. The foot shrinks about the ankle, so everything above came down 0.415 m to keep the soles on the ground; legs, torso and arms keep their lengths.)
CENTRE = {"pelvis": (0.0, 11.275, -0.45), "waist": (0.0, 13.065, 0.26), "collar": (0.0, 15.765, 0.88), "head_top": (0.0, 17.585, 0.88)}
# (the Developer 2026-11-09: "the shoulder needs to be wider, the ball socket wants to be in line with the outer edge of the hip girdle piece": x 3.25, the arm moved out with it)
# (the Developer 2026-11-10: "bring the shoulder ball joint back in, overlay it where that circle in the pauldron is": x 2.57, the arm moved in with it)
# (the Developer 2026-11-10: the shoulder beam "goes into the body at a downwards slope", "like 30 degree angle" with 0 horizontal: clav_root is where it starts inside the chest; the ball stays put)
SIDE = {"clav_root": (0.9, 14.561, 0.98), "shoulder": (2.57, 15.525, 0.98), "arm_root": (2.97, 15.525, 0.98), "elbow": (4.2, 12.385, 0.83), "wrist": (5.03, 9.995, 0.29), "hand_tip": (5.3, 9.215, 0.11),  # (the Developer 2026-11-10: the arm joins the ball further out, so it comes down the middle of the pauldron; the ball, beam and pauldron stay)
       
        "hip": (1.67, 10.635, 0.0), "knee": (2.25, 5.695, 0.35), "ankle": (2.78, 1.245, 0.75), "ball": (2.78, 0.3525, -0.0675)}
# the foot's underside (the Developer 2026-11-09: "make the foot longer, and create distinct profile with the heel and ball of the foot"): (forward of the ankle, height off the ground)
# heel pad, arch, ball pad, toe lift; and how far the forefoot was lengthened past the ankle's front
# "scale": the foot is drawn at full size then shrunk about the ground under the ankle; "ankle": the black ankle block and yoke shrunk a little more, so the casing shows round them
# "knee_k", "knee_v": the knee and shin section brought back to the kit (the Developer 2026-11-09: "the shin and knee area is massively oversized so scale it back and try to match it with traces"): width and depth, and the length of the knee parts
FOOT_SHAPE = {"knee_k": 0.8, "knee_v": 0.85, "scale": 0.75, "ankle": 0.7, "from": 1.0, "stretch": 1.3, "sole": [(-2.2, 0.12), (-1.95, 0.0), (-1.0, 0.0), (-0.55, 0.22), (0.1, 0.55), (0.7, 0.55), (1.35, 0.2), (1.7, 0.0), (3.2, 0.0), (3.75, 0.1), (4.45, 0.26)]}
# (bone, from joint, to joint, parent): "_" a joint of that side
CENTRE_BONES = [("spine", "pelvis", "waist", None), ("chest", "waist", "collar", "spine"), ("head", "collar", "head_top", "chest")]
SIDE_BONES = [("clavicle", "_clav_root", "_shoulder", "chest"), ("upper_arm", "_shoulder", "_elbow", "clavicle"), ("forearm", "_elbow", "_wrist", "upper_arm"), ("hand", "_wrist", "_hand_tip", "forearm"),
              ("hip", "pelvis", "_hip", None), ("thigh", "_hip", "_knee", "hip"), ("shin", "_knee", "_ankle", "thigh"), ("foot", "_ankle", "_ball", "shin")]


# the standing pose (the Developer 2026-11-10, "as its standing pose"): the machine leans forward from the ankles, 3.6 degrees. The joint tables stay upright for the build scripts; the armature leans, and so do their exports.
STAND = {"deg": 3.6, "y": 1.245, "z": 0.75}


def lean(p):
    a = math.radians(STAND["deg"])
    dy, dz = p[1] - STAND["y"], p[2] - STAND["z"]
    return (p[0], STAND["y"] + dy * math.cos(a) + dz * math.sin(a), STAND["z"] + dz * math.cos(a) - dy * math.sin(a))


def joint(name, side):
    if name.startswith("_"):
        x, y, z = SIDE[name[1:]]
        return (x * side, y, z) if name in ("_ankle", "_ball") else lean((x * side, y, z))
    return lean(CENTRE[name])


def to_blender(p):
    return (p[0], -p[2], p[1])


bpy.ops.wm.read_factory_settings(use_empty=True)
arm = bpy.data.armatures.new("kagerou_skeleton")
ob = bpy.data.objects.new("kagerou_skeleton", arm)
bpy.context.collection.objects.link(ob)
bpy.context.view_layer.objects.active = ob
bpy.ops.object.mode_set(mode="EDIT")
made = {}


def add(name, a, b, parent):
    e = arm.edit_bones.new(name)
    e.head, e.tail = to_blender(a), to_blender(b)
    if parent:
        e.parent = made[parent]
    made[name] = e


for n, a, b, p in CENTRE_BONES:
    add(n, joint(a, 1), joint(b, 1), p)
for side, tag in ((1, ".R"), (-1, ".L")):
    for n, a, b, p in SIDE_BONES:
        add(n + tag, joint(a, side), joint(b, side), None if p is None else (p if p in ("spine", "chest") else p + tag))
bpy.ops.object.mode_set(mode="OBJECT")
os.makedirs(os.path.join(OUT, "src"), exist_ok=True)
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, "src", "kagerou_skeleton.blend"))
with open(os.path.join(OUT, "kagerou_skeleton.json"), "w") as f:
    json.dump({"stand": STAND, "centre": CENTRE, "side": SIDE, "bones": [[n, a, b] for n, a, b, _ in CENTRE_BONES], "side_bones": [[n, a, b] for n, a, b, _ in SIDE_BONES],
               "foot_shape": FOOT_SHAPE,
               "lengths": {b.name: round(b.length, 2) for b in arm.bones if not b.name.endswith(".L")}}, f, indent=1)
print("KAGEROU SKELETON: %d bones" % len(arm.bones))
for b in arm.bones:
    if not b.name.endswith(".L"):
        print("  %-14s %.2f m" % (b.name, b.length))
