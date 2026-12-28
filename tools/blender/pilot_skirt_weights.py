"""A long coat's skirt hung from the hips (2026-11-02, the Developer: Kurenai's coat "kicks out" on the jog). The rig's
automatic weights put every part of the skirt on its nearest thigh / calf, so the panel over a lifted leg went up
with it. Here the coat below the hips (any vertex more than GAP outside the bare master's body there, above the boots
and not a knee guard; the legs themselves stay as they were) is re-weighted: near the waist wholly on the pelvis, and towards the hem a growing share
SWING of the thighs, mostly its own side's, so it sways a little instead of tracking one leg. No calf weight at all.

    blender -b -P tools/blender/pilot_skirt_weights.py -- <rigged pilot .glb> <bare rigged master .glb> <out .glb>
"""
import sys
import bmesh
import bpy
from mathutils.bvhtree import BVHTree

GAP = 0.015    # m (her 1.10 m frame) outside the bare body that counts as coat, not leg
SWING = 0.3    # the thighs' share of the coat at its hem
SIDE = 0.06    # m out from the middle at which a panel follows only its own side's thigh
FLOOR = 0.24   # m (her frame) below which nothing is coat: the boots (to ~0.18) stand out of the bare master's too
KNEE = (0.30, 0.46)  # m (her frame): the knee guards, on the front of the knee, stay on the leg (the coat is open there)
GUARD = 0.035  # m out from the knee's front that is still guard

a = sys.argv[sys.argv.index("--") + 1:]
src, ref, out = a[0], a[1], a[2]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=ref)
bare = next(o for o in bpy.data.objects if o.type == "MESH" and o.parent and o.parent.type == "ARMATURE")
bm = bmesh.new()
bm.from_mesh(bare.data)
bm.transform(bare.matrix_world)
bvh = BVHTree.FromBMesh(bm)
for o in list(bpy.data.objects):
    bpy.data.objects.remove(o, do_unlink=True)

bpy.ops.import_scene.gltf(filepath=src)
arm = next(o for o in bpy.data.objects if o.type == "ARMATURE")
body = next(o for o in bpy.data.objects if o.type == "MESH" and o.parent is arm)
mw = body.matrix_world
S = max((mw @ v.co).z for v in body.data.vertices) / 1.10  # metres of this file per metre of her 1.10 m frame
bones = arm.data.bones
hip_z = (arm.matrix_world @ bones["thigh_l"].head_local).z
left_x = 1.0 if (arm.matrix_world @ bones["thigh_l"].head_local).x > 0 else -1.0  # (which way her left is here)
ft = arm.matrix_world @ bones["ball_l"].tail_local - arm.matrix_world @ bones["foot_l"].head_local
ft.z = 0
fwd = ft.normalized()  # (her front)
vg = body.vertex_groups
gid = {g.name: g.index for g in vg}
coat = []
for v in body.data.vertices:
    p = mw @ v.co
    if p.z >= hip_z + 0.02 * S or p.z < FLOOR * S:
        continue
    hit = bvh.find_nearest(p)
    if hit[0] is None:
        continue
    q, n = hit[0], hit[1]
    d = (p - q).dot(n)
    if d <= GAP * S:
        continue  # (the leg itself)
    if KNEE[0] * S < p.z < KNEE[1] * S and n.dot(fwd) > 0.6 and d < GUARD * S:
        continue  # (a knee guard)
    coat.append((v, p))
if not coat:
    raise SystemExit("no coat found below the hips")
hem = min(p.z for v, p in coat)
print("COAT vertices %d, hips %.3f, hem %.3f (her frame)" % (len(coat), hip_z / S, hem / S))
for g in ("pelvis", "thigh_l", "thigh_r"):
    if g not in gid:
        gid[g] = vg.new(name=g).index
for v, p in coat:
    t = min(1.0, max(0.0, (hip_z - p.z) / (hip_z - hem)))
    s = SWING * t
    left = min(1.0, max(0.0, 0.5 + left_x * p.x / (2 * SIDE * S)))
    for gi in [e.group for e in v.groups]:
        vg[gi].remove([v.index])
    vg[gid["pelvis"]].add([v.index], 1.0 - s, "REPLACE")
    if s * left > 1e-4:
        vg[gid["thigh_l"]].add([v.index], s * left, "REPLACE")
    if s * (1 - left) > 1e-4:
        vg[gid["thigh_r"]].add([v.index], s * (1 - left), "REPLACE")
for o in bpy.data.objects:
    o.select_set(o.type in ("ARMATURE", "MESH"))
bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", export_animations=False, use_selection=True)
print("saved", out)
