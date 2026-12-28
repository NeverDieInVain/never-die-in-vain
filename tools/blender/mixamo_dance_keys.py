# A humanoid Mixamo clip (FBX, T-pose rest) -> full-body keys for a TSF (the Developer 2026-12-08: "record a scene of four
# TSFs ... dancing in a hive map", off the Mixamo dances in C:\Claude Code\Avatar Project\Rick). Read by scripts/dance_clip.gd.
# Per key, in Godot's axes with the dancer facing -Z (x right, y up):
#   "q": {role: [x, y, z, w]} each bone's world turn FROM ITS T-POSE (pose world rotation * rest world rotation^-1)
#   "h": the hips' place from their rest place, in leg lengths (hip joint to ankle)
#   "a": the lower ankle's height over its rest height, in leg lengths (DanceClip keeps the TSF's lower foot there)
# blender -b -P tools/blender/mixamo_dance_keys.py -- <clip.fbx> <out.json> [fps] [start_s] [end_s]
import bpy, sys, json, math
from mathutils import Matrix, Vector
a = sys.argv[sys.argv.index("--") + 1:]
src, out = a[0], a[1]
rate = float(a[2]) if len(a) > 2 else 30.0
t_start = float(a[3]) if len(a) > 3 else 0.0
t_end = float(a[4]) if len(a) > 4 else -1.0
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.fbx(filepath=src)
arm = next(o for o in bpy.data.objects if o.type == 'ARMATURE')
act = arm.animation_data.action
f0, f1 = act.frame_range
sc = bpy.context.scene
fps = sc.render.fps / sc.render.fps_base
B = arm.data.bones
ROLE = {"hips": "Hips", "chest": "Spine2", "head": "Head",
        "arm_l": "LeftArm", "fore_l": "LeftForeArm", "hand_l": "LeftHand",
        "arm_r": "RightArm", "fore_r": "RightForeArm", "hand_r": "RightHand",
        "thigh_l": "LeftUpLeg", "shin_l": "LeftLeg", "foot_l": "LeftFoot",
        "thigh_r": "RightUpLeg", "shin_r": "RightLeg", "foot_r": "RightFoot"}
name = {r: next(b.name for b in B if b.name.endswith(":" + m) or b.name == m) for r, m in ROLE.items()}
MW = arm.matrix_world.to_3x3()
def rest_w(r): return (MW @ B[name[r]].matrix_local.to_3x3()).normalized()
def pose_w(r): return (MW @ arm.pose.bones[name[r]].matrix.to_3x3()).normalized()
def head_w(r): return arm.matrix_world @ arm.pose.bones[name[r]].head
def rest_head(r): return arm.matrix_world @ B[name[r]].head_local
# (the dancer's frame at rest from the hip line (the feet toe out): z up; Godot: right +x, up +y, back +z)
up = Vector((0, 0, 1))
right = rest_head("thigh_r") - rest_head("thigh_l")
right.z = 0.0
right.normalize()
fwd = up.cross(right).normalized()
M = Matrix((right, up, -fwd))  # (rows: Blender -> Godot)
MT = M.transposed()
rest = {r: rest_w(r) for r in ROLE}
rest_inv = {r: rest[r].inverted() for r in ROLE}
leg = (rest_head("thigh_l") - rest_head("shin_l")).length + (rest_head("shin_l") - rest_head("foot_l")).length
hip0 = rest_head("hips")
ank0 = min(rest_head("foot_l").z, rest_head("foot_r").z)
def at(t):
    fr = f0 + t * fps
    sc.frame_set(int(math.floor(fr)), subframe=fr - math.floor(fr))
dur = (f1 - f0) / fps
if t_end <= 0.0 or t_end > dur:
    t_end = dur
n = max(int(round((t_end - t_start) * rate)), 1)
keys = []
prev = {}
for k in range(n + 1):
    at(t_start + k / rate)
    q = {}
    for r in ROLE:
        d = (M @ (pose_w(r) @ rest_inv[r]) @ MT).to_quaternion()  # (M D M^T: Blender's turn in Godot's axes)
        if r in prev and prev[r].dot(d) < 0.0:  # (keep the sign continuous so the slerps between keys go the short way)
            d.negate()
        prev[r] = d
        q[r] = [round(d.x, 5), round(d.y, 5), round(d.z, 5), round(d.w, 5)]
    h = M @ (head_w("hips") - hip0) / leg
    ank = (min(head_w("foot_l").z, head_w("foot_r").z) - ank0) / leg
    keys.append({"q": q, "h": [round(h.x, 4), round(h.y, 4), round(h.z, 4)], "a": round(ank, 4)})
clip = src.replace("\\", "/").split("/")[-1].rsplit(".", 1)[0]
json.dump({"name": clip, "src": src.replace("\\", "/").split("/")[-1], "fps": rate, "leg_m": round(leg, 4),
           "length": round(n / rate, 3), "keys": keys}, open(out, "w"), separators=(",", ":"))
print("DANCE_KEYS", out, len(keys), "keys", round(n / rate, 2), "s, leg", round(leg, 3), "m, fwd", tuple(round(x, 2) for x in fwd))
