"""Right-hand HOLD and SIP clips on the Quaternius UAL skeleton (2026-11-02, the Developer: "whip up some croaka cola and
cigarette / cigar models for smoking drinking etc"): the pack has no hand-to-mouth (its Consume is two hands at a
bowl), so these are authored here: the right arm reaches by IK for a target (in front of the belly to hold; the mouth
for a sip or a drag), the fingers curled round the thing, baked to keys on the right arm and hand alone.

  Hold_R   the thing held loosely in front of the belly (one pose, looped)
  Sip_R_f / _m    from the hold up to the mouth, a moment there, back down (once), per body
  Drag_R_f / _m   the same for a smoke, the hand nearer the lips

Set4Pilot.pack_clip("hand/Hold_R") reads them from assets/quaternius/hand/UAL_Hand.glb (Set4Hold plays them over the
upper body only). Run:
  blender --background --python tools/blender/hand_hold_anims.py
"""
import math
import os

import bpy
from mathutils import Vector

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
SRC = os.path.join(ROOT, "assets", "quaternius", "ual", "UAL1_Standard.glb")
OUT = os.path.join(ROOT, "assets", "quaternius", "hand", "UAL_Hand.glb")
FPS = 30
# Targets for the hand bone's head, the figure's own frame (Blender: front -Y, right -X, up Z; Head at z 1.57)
HOLD = Vector((-0.20, -0.24, 1.06))
# Per body (their arms and heads differ): the hand's target at the top of a sip / a drag, measured in game
# 2026-11-02 (scenes/set4_hold_test.tscn's GRIP lines) so the grip comes a little right of the lips, in front, a drink
# lower; the game then turns the thing to the lips (Set4Hold._aim)
MOUTH = {"f": Vector((-0.249, -0.225, 1.428)), "m": Vector((-0.218, -0.249, 1.446))}
LIPS_NEAR = {"f": Vector((-0.235, -0.203, 1.481)), "m": Vector((-0.203, -0.228, 1.497))}
POLE = Vector((-0.65, 0.35, 0.85))  # the elbow points out, back and down
# THE RESTING WRIST (the Developer 2026-11-03, GPT's advice in the room: palm towards the body, thumb up, the can
# upright with the hand round its side): the hand turned about its own length this far at the hold, eased out as it
# goes up to the mouth (the game turns the wrist there itself, Set4Reach)
HOLD_TWIST = float(os.environ.get("HOLD_TWIST", "60"))
ARM = ["clavicle_r", "upperarm_r", "lowerarm_r", "hand_r"]
CURL = {"index": 35.0, "middle": 45.0, "ring": 55.0, "pinky": 60.0, "thumb": 20.0}  # degrees per joint
# THE GRIPS (the Developer 2026-11-02: "try mitten thumb"): the set 4 hands are mittens (tools/blender/pilot_fingers.py:
# the four fingers one block, the thumb free), so the four curl alike; [joint 1, 2, 3] degrees towards the palm, the
# fingers alone (Grip_<name>: Set4Pilot.ap_grip plays it over the arm's clip)
def _m(f, t):
    return {"index": f, "middle": f, "ring": f, "pinky": f, "thumb": t}
GRIPS = {
    "open": _m([0, 0, 0], [0, 0, 0]),
    "fist": _m([85, 95, 70], [45, 40, 30]),
    "can": _m([55, 60, 40], [40, 25, 15]),
    "mug": _m([45, 55, 40], [35, 20, 10]),
    "pinch": _m([30, 40, 30], [45, 40, 30]),  # (a cigarette or a cigar between the thumb and the fingers' sides)
}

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


def curl_axis(name):
    """The bone's local axis (and sign) that swings its tip towards the palm (down, -Z, in the T-pose)."""
    pb = arm.pose.bones[name]
    best = None
    for ax in range(3):
        for sg in (1, -1):
            e = [0.0, 0.0, 0.0]
            e[ax] = math.radians(30) * sg
            pb.rotation_mode = 'XYZ'
            pb.rotation_euler = e
            bpy.context.view_layer.update()
            z = (arm.matrix_world @ pb.tail).z
            if best is None or z < best[0]:
                best = (z, ax, sg)
            pb.rotation_euler = (0, 0, 0)
    bpy.context.view_layer.update()
    return best[1], best[2]


def fingers():
    out = []
    for f, deg in CURL.items():
        for j in (1, 2, 3):
            n = "%s_0%d_r" % (f, j)
            if n in arm.pose.bones:
                out.append((n, deg))
    return out


FING = fingers()
AXES = {n: curl_axis(n) for n, _ in FING}

tgt = bpy.data.objects.new("ik_target", None)
pole = bpy.data.objects.new("ik_pole", None)
for o in (tgt, pole):
    bpy.context.scene.collection.objects.link(o)
pole.location = POLE
ik = arm.pose.bones["lowerarm_r"].constraints.new('IK')
ik.target = tgt
ik.pole_target = pole
ik.pole_angle = math.radians(-90)
ik.chain_count = 2


def make(name, keys, length):
    tgt.animation_data_clear()
    for f, p in keys:
        tgt.location = p
        tgt.keyframe_insert("location", frame=f)
    act = bpy.data.actions.new(name + "_ik")
    arm.animation_data.action = idle  # (the spine as the idle has it while the arm is solved)
    for n, deg in FING:  # the grip, held throughout
        pb = arm.pose.bones[n]
        pb.rotation_mode = 'XYZ'
        ax, sg = AXES[n]
        e = [0.0, 0.0, 0.0]
        e[ax] = math.radians(deg) * sg
        pb.rotation_euler = e
    for pb in arm.pose.bones:  # (Blender 5: selection is the pose bone's)
        pb.select = pb.name in ARM or pb.name in [n for n, _ in FING]
    bpy.ops.nla.bake(frame_start=1, frame_end=length, only_selected=True, visual_keying=True,
                     clear_constraints=False, use_current_action=False, bake_types={'POSE'})
    act = arm.animation_data.action
    act.name = name
    act.use_fake_user = True
    _twist(act, keys, length)
    return act


def _fcurves(act):
    if hasattr(act, "fcurves") and len(act.fcurves):
        return act.fcurves
    out = []
    for ly in getattr(act, "layers", []):
        for st in ly.strips:
            for cb in st.channelbags:
                out.extend(cb.fcurves)
    return out


def _twist(act, keys, length):
    """The hand turned about its length by HOLD_TWIST, wholly at the hold point, none at the mouth."""
    from mathutils import Quaternion
    fc = {c.array_index: c for c in _fcurves(act) if c.data_path == 'pose.bones["hand_r"].rotation_quaternion'}
    if len(fc) < 4 or abs(HOLD_TWIST) < 0.01:
        return
    far = max((p - HOLD).length for _f, p in keys) or 1.0
    for f in range(1, length + 1):
        prev = max([k for k in keys if k[0] <= f], key=lambda k: k[0], default=keys[0])
        nxt = min([k for k in keys if k[0] >= f], key=lambda k: k[0], default=keys[-1])
        t = 0.0 if nxt[0] == prev[0] else (f - prev[0]) / (nxt[0] - prev[0])
        pos = prev[1].lerp(nxt[1], t)
        w = 1.0 - min(1.0, (pos - HOLD).length / far) if far > 1e-6 else 1.0
        q = Quaternion([fc[i].evaluate(f) for i in range(4)])
        q = q @ Quaternion(Vector((0, 1, 0)), math.radians(HOLD_TWIST) * w)
        for i in range(4):
            fc[i].keyframe_points.insert(f, q[i], options={"FAST", "REPLACE"})


hold = make("Hold_R", [(1, HOLD), (10, HOLD)], 10)
made = [hold]


def grip(kind):
    for f, js in GRIPS[kind].items():
        for j, deg in enumerate(js):
            n = "%s_0%d_r" % (f, j + 1)
            if n not in arm.pose.bones:
                continue
            pb = arm.pose.bones[n]
            pb.rotation_mode = 'XYZ'
            ax, sg = AXES[n]
            e = [0.0, 0.0, 0.0]
            e[ax] = math.radians(deg) * sg
            pb.rotation_euler = e
    for pb in arm.pose.bones:
        pb.select = pb.name in AXES
    bpy.ops.nla.bake(frame_start=1, frame_end=4, only_selected=True, visual_keying=True,
                     clear_constraints=False, use_current_action=False, bake_types={'POSE'})
    act = arm.animation_data.action
    act.name = "Grip_" + kind
    act.use_fake_user = True
    return act


for k in GRIPS:
    arm.animation_data.action = idle
    made.append(grip(k))

for b in ("f", "m"):
    made.append(make("Sip_R_" + b, [(1, HOLD), (16, MOUTH[b]), (34, MOUTH[b]), (50, HOLD)], 50))
    made.append(make("Drag_R_" + b, [(1, HOLD), (16, LIPS_NEAR[b]), (34, LIPS_NEAR[b]), (50, HOLD)], 50))
bpy.ops.object.mode_set(mode='OBJECT')
for a in list(bpy.data.actions):
    if a not in made:
        bpy.data.actions.remove(a)
for o in (tgt, pole):
    bpy.data.objects.remove(o, do_unlink=True)
arm.animation_data.action = None
os.makedirs(os.path.dirname(OUT), exist_ok=True)
bpy.ops.export_scene.gltf(filepath=OUT, export_format='GLB', export_animations=True, export_animation_mode='ACTIONS',
                          export_skins=True, export_morph=False)
print("HAND ANIMS", OUT, [a.name for a in bpy.data.actions], "curl axes", AXES)
