# A humanoid sword clip (Mixamo FBX, or a Quaternius UAL glb action) -> SwordMoves-style keys (the Developer 2026-11-21:
# "show our TSF with a 2h sword" off Mixamo's Great Sword Slash; "try the quaternius slashes"; "follow the feet because
# otherwise its tippytoeing a lot"). Per key, in the CHEST's frame (x right, y up, -z forward, Godot's way):
#   "o": the upper hand on the grip (the TSF's holder, "f") from the shoulders' middle, in arm lengths (shoulder to wrist)
#   "d": the blade's direction (signed by the right fist's knuckles), "e": the edge (the holding fist's knuckles' way)
#   "left": 1 the left hand on the grip too, 0 one-handed
#   "hy": the hips' turn from the clip's first facing (deg, + left, unwrapped: the whole machine turns with it)
#   "tw": the chest's turn on the hips (deg, + left), "ln": its lean (deg, + forward), "cr": the crouch 0..1
# and in the HIPS' frame (their turn only: x right, y up, -z forward), in leg lengths (hip joint to ankle):
#   "fl" / "fr": each ankle from its own hip joint; "yl" / "yr": each foot's turn on the hips (deg, + left, from rest);
#   "pl" / "pr": each foot's pitch (deg, + toe up, from rest)
#   "rt": the hips' travel from the start [right, forward] in the clip's first facing, in leg lengths
# blender -b -P tools/blender/mocap_sword_keys.py -- <clip.fbx|.glb|.blend> <out.json> [action] [fps]
import bpy, sys, json, math
from mathutils import Vector
a = sys.argv[sys.argv.index("--") + 1:]
src, out = a[0], a[1]
act_name = a[2] if len(a) > 2 and a[2] != "-" else ""
rate = float(a[3]) if len(a) > 3 else 30.0
bpy.ops.wm.read_factory_settings(use_empty=True)
if src.lower().endswith(".blend"):  # (the ground sword style's authored moves: tools/blender/ground_sword_author.py)
    bpy.ops.wm.open_mainfile(filepath=src)
elif src.lower().endswith((".glb", ".gltf")):
    bpy.ops.import_scene.gltf(filepath=src)
else:
    bpy.ops.import_scene.fbx(filepath=src)
arm = next(o for o in bpy.data.objects if o.type == 'ARMATURE')
if act_name:
    act = bpy.data.actions[act_name]
    arm.animation_data_create()
    arm.animation_data.action = act
    if hasattr(arm.animation_data, "action_slot") and act.slots:
        arm.animation_data.action_slot = act.slots[0]
act = arm.animation_data.action
f0, f1 = act.frame_range
sc = bpy.context.scene
fps = sc.render.fps / sc.render.fps_base
B = arm.data.bones
UE = "thigh_l" in B
ROLE = {  # (role -> Mixamo suffix, UE / Quaternius name)
    "Hips": ("Hips", "pelvis"), "Spine": ("Spine", "spine_01"), "Neck": ("Neck", "neck_01"),
    "RArm": ("RightArm", "upperarm_r"), "LArm": ("LeftArm", "upperarm_l"), "RFore": ("RightForeArm", "lowerarm_r"),
    "RHand": ("RightHand", "hand_r"), "LHand": ("LeftHand", "hand_l"),
    "RIdx": ("RightHandIndex1", "index_01_r"), "RPinky": ("RightHandPinky1", "pinky_01_r"),
    "RMid": ("RightHandMiddle1", "middle_01_r"), "LMid": ("LeftHandMiddle1", "middle_01_l"),
    "RUpLeg": ("RightUpLeg", "thigh_r"), "LUpLeg": ("LeftUpLeg", "thigh_l"), "RLeg": ("RightLeg", "calf_r"),
    "RFoot": ("RightFoot", "foot_r"), "LFoot": ("LeftFoot", "foot_l"), "RToe": ("RightToeBase", "ball_r"), "LToe": ("LeftToeBase", "ball_l"),
}
def bn(r):
    m, u = ROLE[r]
    return u if UE else next(b.name for b in B if b.name.endswith(m))
def P(r): return arm.matrix_world @ arm.pose.bones[bn(r)].head
def R(r): return arm.matrix_world @ B[bn(r)].head_local  # (rest)
up = Vector((0, 0, 1))
def flat(v):
    v = Vector((v.x, v.y, 0.0))
    return v.normalized() if v.length > 1e-6 else Vector((0, 1, 0))
def ang(a_, b_): return math.degrees(math.atan2(a_.cross(b_).z, a_.dot(b_)))  # (a to b, + left)
def pitch(v): return math.degrees(math.atan2(v.z, Vector((v.x, v.y)).length))
# (rest: each foot's turn on the hips and pitch)
rh_r = flat(R("RUpLeg") - R("LUpLeg"))
fh_r = up.cross(rh_r).normalized()
rest = {s: (ang(fh_r, flat(R(s + "Toe") - R(s + "Foot"))), pitch(R(s + "Toe") - R(s + "Foot"))) for s in ("L", "R")}
def at(t):
    fr = f0 + t * fps
    sc.frame_set(int(math.floor(fr)), subframe=fr - math.floor(fr))
at(0.0)
arm_len = (P("RArm") - P("RFore")).length + (P("RFore") - P("RHand")).length
hip0 = P("Hips").z
leg = (R("RUpLeg") - R("RLeg")).length + (R("RLeg") - R("RFoot")).length
r0 = flat(P("RUpLeg") - P("LUpLeg"))
fwd0 = up.cross(r0).normalized()
root0 = P("Hips")
keys = []
hy_prev = None
n = max(int(round((f1 - f0) / fps * rate)), 1)
for k in range(n + 1):
    at(k / rate)
    rc = (P("RArm") - P("LArm")).normalized()
    uc = P("Neck") - P("Spine")
    uc = (uc - rc * uc.dot(rc)).normalized()
    fc = uc.cross(rc).normalized()
    to = lambda v: [round(v.dot(rc), 4), round(v.dot(uc), 4), round(-v.dot(fc), 4)]
    mid = (P("RArm") + P("LArm")) * 0.5
    hr, hl = P("RHand"), P("LHand")
    knr = (P("RIdx") - P("RPinky")).normalized()
    two = (hr - hl).length < 0.3 * arm_len
    d = hr - hl if two else knr.copy()
    if d.length < 0.04:
        d = knr.copy()
    d.normalize()
    if d.dot(knr) < 0:  # (the blade out of the thumb side of the right fist: the left hand's the upper one)
        d = -d
    upper = (hr if (hr - hl).dot(d) >= 0 else hl) if two else hr
    mid_b = "RMid" if upper is hr else "LMid"
    e = P(mid_b) - upper
    e = (e - d * e.dot(d)).normalized()
    fh = flat(fc)
    rh = flat(P("RUpLeg") - P("LUpLeg"))
    fhip = up.cross(rh).normalized()
    hy = ang(fwd0, fhip)
    if hy_prev is not None:
        hy = hy_prev + ((hy - hy_prev + 180.0) % 360.0 - 180.0)
    hy_prev = hy
    tw = ang(fhip, fh)
    ln = math.degrees(math.atan2(uc.dot(fh), uc.z))
    cr = max(0.0, min(1.0, (hip0 - P("Hips").z) / (0.3 * leg)))
    th = lambda v: [round(v.dot(rh) / leg, 4), round(v.z / leg, 4), round(-v.dot(fhip) / leg, 4)]
    kk = {"hy": round(hy, 2), "o": to((upper - mid) / arm_len), "d": to(d), "e": to(e), "left": 1 if two else 0,
          "tw": round(tw, 2), "ln": round(ln, 2), "cr": round(cr, 3)}
    for s, j in (("L", "l"), ("R", "r")):
        kk["f" + j] = th(P(s + "Foot") - P(s + "UpLeg"))
        tv = P(s + "Toe") - P(s + "Foot")
        kk["y" + j] = round(ang(fhip, flat(tv)) - rest[s][0], 2)
        kk["p" + j] = round(pitch(tv) - rest[s][1], 2)
    dv = P("Hips") - root0
    kk["rt"] = [round(dv.dot(r0) / leg, 4), round(dv.dot(fwd0) / leg, 4)]
    keys.append(kk)
two_k = sum(k["left"] for k in keys) / len(keys)  # (the hands come apart now and then: the clip's own grip held throughout)
for k in keys:
    k["left"] = 1 if two_k > 0.5 else 0
json.dump({"src": src.replace("\\", "/").split("/")[-1] + ((":" + act_name) if act_name else ""), "fps": rate, "keys": keys}, open(out, "w"), indent=0)
print("MOCAP %d keys, %.2f s, arm %.2f m, leg %.2f m" % (len(keys), (f1 - f0) / fps, arm_len, leg))
