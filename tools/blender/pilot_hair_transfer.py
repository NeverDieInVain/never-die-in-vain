"""A hairstyle fitted on one pilot moved onto another pilot's head (2026-11-02, the Developer: "the male hardsuit seems to
have some issues with hair, receding is still floating"). Two Meshy builds of the same figure differ a little in head shape
(the male hardsuit's crown and temples sit lower than the casual's), so a style fitted to each from the same hair figure
floated off the second. Here each hair vertex keeps its height over the scalp: seen from the head's centre, it sits as far
outside the target's scalp, in its direction, as it sat outside the source's.

    blender -b -P tools/blender/pilot_hair_transfer.py -- <source pilot with hair .glb> <target rigged body .glb> <out .glb>
Then pilot_scalp_under_hair.py on the result, as for a fitted style.
"""
import sys
import bmesh
import numpy as np
import bpy
from mathutils import Vector
from mathutils.bvhtree import BVHTree

a = sys.argv[sys.argv.index("--") + 1:]
src, tgt, out = a


def load(path):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    new = [o for o in bpy.data.objects if o not in before]
    arm = next(o for o in new if o.type == "ARMATURE")
    hair = next((o for o in new if o.type == "MESH" and "hair" in o.name), None)
    hb = next(b.name for b in arm.data.bones if b.name.lower() == "head")
    body = next(o for o in new if o.type == "MESH" and o is not hair and hb in o.vertex_groups)
    return new, arm, body, hair


def head_bvh(arm, body):
    """The head's centre (as pilot_scalp_under_hair) and a BVH of the body's head faces, in world space."""
    hb = next(b for b in arm.data.bones if b.name.lower() == "head")
    g = body.vertex_groups[hb.name].index
    mw = body.matrix_world
    on = np.array([any(e.group == g and e.weight > 0.99 for e in v.groups) for v in body.data.vertices])
    hp = np.array([tuple(mw @ v.co) for v, h in zip(body.data.vertices, on) if h])
    ctr = hp.mean(0)
    ctr[2] = hp[:, 2].min() + 0.55 * (hp[:, 2].max() - hp[:, 2].min())
    bm = bmesh.new()
    bm.from_mesh(body.data)
    bm.transform(mw)
    bm.verts.ensure_lookup_table()
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if not all(on[v.index] for v in f.verts)], context="FACES")
    return Vector(ctr), BVHTree.FromBMesh(bm)


def scalp_r(ctr, bvh, d):
    """How far the scalp lies from the centre along d: the farthest surface along the ray (the head is one closed shell)."""
    r, o = None, ctr
    for _ in range(4):
        hit = bvh.ray_cast(o, d)
        if hit[0] is None:
            break
        r = (hit[0] - ctr).length
        o = hit[0] + d * 1e-4
    return r


bpy.ops.wm.read_factory_settings(use_empty=True)
s_objs, s_arm, s_body, hair = load(src)
s_ctr, s_bvh = head_bvh(s_arm, s_body)
t_objs, t_arm, t_body, _ = load(tgt)
t_ctr, t_bvh = head_bvh(t_arm, t_body)

hw = hair.matrix_world
moved, kept = 0, 0
new = []
for v in hair.data.vertices:
    p = hw @ v.co
    d = (p - s_ctr).normalized()
    rs, rt = scalp_r(s_ctr, s_bvh, d), scalp_r(t_ctr, t_bvh, d)
    if rs is None or rt is None:
        new.append(t_ctr + (p - s_ctr))  # (no scalp that way: below the head; shifted with the centre only)
        kept += 1
        continue
    new.append(t_ctr + d * ((p - s_ctr).length - rs + rt))
    moved += 1
inv = hw.inverted()
for v, p in zip(hair.data.vertices, new):
    v.co = inv @ p
print("TRANSFER hair vertices moved", moved, "shifted only", kept)

# the hair onto the target's armature (same bone names: every pilot shares the skeleton); the source's other objects go
hair.parent = t_arm
hair.matrix_parent_inverse = t_arm.matrix_world.inverted()
for m in hair.modifiers:
    if m.type == "ARMATURE":
        m.object = t_arm
for o in s_objs:
    if o is not hair:
        bpy.data.objects.remove(o, do_unlink=True)
for o in bpy.data.objects:
    o.select_set(o.type in ("ARMATURE", "MESH"))
bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", export_animations=False, use_selection=True)
print("saved", out)
