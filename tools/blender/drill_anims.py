"""THE DRILL (2026-11-06, the Developer: "funeral scene ported over to our new lobby style ... You have a gun pack for the
soldiers to shoot"): the honour guard's rifle drill and the mourners' attention and salute on the Quaternius UAL skeleton
(the pack has no rifle clips): the old chibi's Chibi.drill poses as clips. Each pose is the RIFLE's place in the figure's
frame; both hands are put on it (the right on the grip, the left under the handguard), both arms solved by IK, baked.

  Drill_Port     port arms, across the chest, muzzle up to his left
  Drill_Present  present arms, upright in front of him
  Drill_Aim      raised for a volley, butt at the right shoulder, muzzle high and forward
  Drill_Fire     a shot from the aim: the kick and back (once)
  Attention      arms by the sides
  Salute         right hand to the brow, left by the side

    blender -b -P tools/blender/drill_anims.py -> assets/quaternius/hand/UAL_Drill.glb,
    assets/iso/props/hand/drill_rifle_fit.json (the rifle on hand_r's bone: Set4Pilot's "drill/<name>" clips, Funeral3D)
"""
import json
import math
import os

import bpy
from mathutils import Matrix, Quaternion, Vector

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
SRC = os.path.join(ROOT, "assets", "quaternius", "ual", "UAL1_Standard.glb")
OUT = os.path.join(ROOT, "assets", "quaternius", "hand", "UAL_Drill.glb")
FIT = os.path.join(ROOT, "assets", "iso", "props", "hand", "drill_rifle_fit.json")
FPS = 30
FORE = float(os.environ.get("FORE", "0.22"))  # m along the rifle, grip to the left hand

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.scene.render.fps = FPS
bpy.ops.import_scene.gltf(filepath=SRC)
arm = [o for o in bpy.data.objects if o.type == 'ARMATURE'][0]
for o in list(bpy.data.objects):
    if o.type == 'MESH':
        bpy.data.objects.remove(o, do_unlink=True)
idle = bpy.data.actions.get("Idle_Loop") or [a for a in bpy.data.actions if a.name.startswith("Idle")][0]
arm.animation_data.action = idle
bpy.context.scene.frame_set(1)
bpy.context.view_layer.objects.active = arm
bpy.ops.object.mode_set(mode='POSE')
bpy.context.view_layer.update()
for side in "lr":
    pb = arm.pose.bones["hand_" + side]
    print("HAND", side, tuple(arm.matrix_world @ pb.head), "shoulder", tuple(arm.matrix_world @ arm.pose.bones["upperarm_" + side].head))
print("HEAD", tuple(arm.matrix_world @ arm.pose.bones["Head"].head))


def rest_frame(side):
    """The hand's own axes at rest in the armature: along (to the fingers), palm (out of the palm: down in the T-pose)."""
    b = arm.data.bones["hand_" + side]
    m = b.matrix_local.to_3x3()
    along = (m @ Vector((0, 1, 0))).normalized()
    best = None
    for ax in (Vector((1, 0, 0)), Vector((-1, 0, 0)), Vector((0, 0, 1)), Vector((0, 0, -1))):
        w = (m @ ax).normalized()
        if best is None or w.z < best.z:
            best = w
    return m, along, best


def hand_world(side, along, palm):
    """The bone's matrix (3x3, armature space) with its fingers along `along` and its palm facing `palm`."""
    m0, a0, p0 = rest_frame(side)
    a = along.normalized()
    p = (palm - a * palm.dot(a)).normalized()
    src = Matrix((a0, p0, a0.cross(p0))).transposed()
    dst = Matrix((a, p, a.cross(p))).transposed()
    return dst @ src.inverted() @ m0


def rifle_axes(d, top):
    d = d.normalized()
    top = (top - d * top.dot(d)).normalized()
    left = top.cross(d).normalized()  # (the rifle's own left, looking along the muzzle)
    return d, top, left


# Figure frame: front -Y, its right -X, up +Z.
def v(*a):
    return Vector(a)


## The rifle's poses: the grip, the muzzle's way, its top's way
## (the pilots' big heads and wide sleeves: the chin about z 1.36 on this skeleton, so the hands stay under it)
PORT = (v(-0.17, -0.30, 1.00), v(0.62, -0.10, 0.78), v(-0.25, -0.9, 0.3))
PRESENT = (v(-0.02, -0.33, 0.98), v(0.0, -0.03, 1.0), v(0.0, 1.0, 0.0))
AIM = (v(-0.24, -0.30, 1.22), v(0.30, -0.50, 0.81), v(0.0, 0.8, 0.5))
ATT_R = v(-0.235, -0.04, 0.84)
ATT_L = v(0.235, -0.04, 0.84)
SALUTE_R = v(-0.30, -0.27, 1.66)
FEET_X = 0.095  # at attention: the feet together (the idle's stand wide)

tgt = {}
pole = {}
for s, px in (("r", -1.0), ("l", 1.0)):
    tgt[s] = bpy.data.objects.new("t_" + s, None)
    pole[s] = bpy.data.objects.new("p_" + s, None)
    bpy.context.scene.collection.objects.link(tgt[s])
    bpy.context.scene.collection.objects.link(pole[s])
    pole[s].location = v(px * 0.9, 0.5, 0.75)
    ik = arm.pose.bones["lowerarm_" + s].constraints.new('IK')
    ik.target = tgt[s]
    ik.pole_target = pole[s]
    ik.pole_angle = math.radians(float(os.environ.get("POLE_" + s.upper(), "-90" if s == "r" else "90")))
    ik.chain_count = 2
    cr = arm.pose.bones["hand_" + s].constraints.new('COPY_ROTATION')
    cr.target = tgt[s]
    cr.owner_space = 'WORLD'
    cr.target_space = 'WORLD'
    tgt[s].rotation_mode = 'QUATERNION'


# The legs: the feet brought in under the hips, flat, the knees forward
for s, px in (("r", -1.0), ("l", 1.0)):
    ft = arm.pose.bones["foot_" + s]
    at = arm.matrix_world @ ft.head
    t = bpy.data.objects.new("ft_" + s, None)
    p = bpy.data.objects.new("kn_" + s, None)
    bpy.context.scene.collection.objects.link(t)
    bpy.context.scene.collection.objects.link(p)
    t.location = v(px * FEET_X, at.y, at.z)
    p.location = v(px * FEET_X, -1.0, 0.55)
    ik = arm.pose.bones["calf_" + s].constraints.new('IK')
    ik.target = t
    ik.pole_target = p
    ik.pole_angle = math.radians(float(os.environ.get("KNEE_" + s.upper(), "-90" if s == "r" else "-90")))
    ik.chain_count = 2
    tgt["ft_" + s] = t
    pole["kn_" + s] = p


def place(s, wrist, m3):
    tgt[s].location = wrist
    tgt[s].rotation_quaternion = m3.to_quaternion()


WRIST_BACK = 0.075  # m: the grip's point in the hand is this far along from the wrist
PALM_OFF = 0.03     # and this far off the palm's side


def on_rifle(g, d, top):
    d, top, left = rifle_axes(d, top)
    # right: on the pistol grip below the barrel line, palm to the rifle's left, fingers forward and down
    ga = g - top * 0.07
    along_r = d * 0.75 - top * 0.65
    a = along_r.normalized()
    wr = ga - a * WRIST_BACK - left * PALM_OFF
    mr = hand_world("r", along_r, left)
    # left: under the handguard, palm up, fingers across to the rifle's right
    fp = g + d * FORE - top * 0.04
    along_l = -left * 0.9 + d * 0.3
    a = along_l.normalized()
    wl = fp - a * WRIST_BACK - top * PALM_OFF
    ml = hand_world("l", along_l, top)
    return (wr, mr), (wl, ml)


def key_all(f):
    for s in "lr":
        tgt[s].keyframe_insert("location", frame=f)
        tgt[s].keyframe_insert("rotation_quaternion", frame=f)


def clear():
    for s in "lr":
        tgt[s].animation_data_clear()


made = []
fit = {}


def bake(name, length):
    arm.animation_data.action = idle
    for pb in arm.pose.bones:
        pb.select = True
    bpy.ops.nla.bake(frame_start=1, frame_end=length, only_selected=True, visual_keying=True,
                     clear_constraints=False, use_current_action=False, bake_types={'POSE'})
    act = arm.animation_data.action
    act.name = name
    act.use_fake_user = True
    made.append(act)
    arm.animation_data.action = idle
    return act


def rifle_pose(name, pose, length=2):
    clear()
    g, d, top = pose
    (wr, mr), (wl, ml) = on_rifle(g, d, top)
    for f in (1, length):
        place("r", wr, mr)
        place("l", wl, ml)
        key_all(f)
    bake(name, length)
    if "basis" not in fit:  # the rifle on the hand, once: its frame in hand_r's bone frame (Blender bone axes)
        d2, top2, left2 = rifle_axes(d, top)
        # the rifle's own frame (Godot: x its right, y its top, z behind it), in the armature
        rm = Matrix((-left2, top2, -d2)).transposed()
        fit["basis"] = [list(r) for r in (mr.inverted() @ rm)]
        fit["origin"] = list(mr.inverted() @ (g - wr))


def side_hands(rp, rm):
    place("r", rp, rm)
    place("l", ATT_L, hand_world("l", v(0.03, -0.25, -1.0), v(-1.0, 0.0, 0.0)))


rifle_pose("Drill_Port", PORT)
rifle_pose("Drill_Present", PRESENT)
rifle_pose("Drill_Aim", AIM)

# The shot: kicked back along the rifle and the muzzle up, and home
clear()
g, d, top = AIM
LEN = 12
for f, k in ((1, 0.0), (2, 1.0), (4, 0.8), (LEN, 0.0)):
    q = Quaternion(rifle_axes(d, top)[2], math.radians(5.0 * k))
    (wr, mr), (wl, ml) = on_rifle(g - d.normalized() * 0.045 * k, q @ d, q @ top)
    place("r", wr, mr)
    place("l", wl, ml)
    key_all(f)
bake("Drill_Fire", LEN)

## (the people at attention breathe: the idle's trunk and head go on over the hands by their sides; loops as the idle does)
IDLE_LEN = int(idle.frame_range[1])
clear()
for f in (1, IDLE_LEN):
    side_hands(ATT_R, hand_world("r", v(-0.03, -0.25, -1.0), v(1.0, 0.0, 0.0)))
    key_all(f)
bake("Attention", IDLE_LEN)

clear()
for f in (1, IDLE_LEN):
    # the fingertips at the brow, palm down and out
    side_hands(SALUTE_R, hand_world("r", v(0.86, -0.32, 0.25), v(-0.1, -0.55, -0.8)))
    key_all(f)
bake("Salute", IDLE_LEN)

bpy.ops.object.mode_set(mode='OBJECT')
for a in list(bpy.data.actions):
    if a not in made:
        bpy.data.actions.remove(a)
for o in list(tgt.values()) + list(pole.values()):
    bpy.data.objects.remove(o, do_unlink=True)
for pb in arm.pose.bones:
    for c in list(pb.constraints):
        pb.constraints.remove(c)
arm.animation_data.action = None
os.makedirs(os.path.dirname(OUT), exist_ok=True)
bpy.ops.export_scene.gltf(filepath=OUT, export_format='GLB', export_animations=True, export_animation_mode='ACTIONS',
                          export_skins=True, export_morph=False)
with open(FIT, "w") as f:
    json.dump(fit, f, indent=1)
print("DRILL ANIMS", OUT, [a.name for a in bpy.data.actions], fit)
