"""A rigged pilot cut into a HEAD piece (with all its hair) and a BODY piece along Meshy's own Auto Split
(meshy.mjs split(): by_parts "the head with all its hair / the body"), the trial of one body per uniform + one head per
hairstyle (2026-10-27, the Developer: "meshy can generate exploded models ... the head comes off, we can generate a
new head for each hairstyle").

Meshy's split parts come back untextured but in place, so they are the cutting guide: every vertex of the textured,
rigged model goes to the split part nearest it. Where the hair covered the body (the long hair down the back), the
textured model has no surface; Meshy's body part does, so those faces of it are added to the body piece, wearing the
UV and skin weights of the nearest textured body vertex behind them.

    blender -b -P tools/blender/pilot_split_parts.py -- <pilot_rigged.glb> <meshy_split.glb> <out_head.glb> <out_body.glb>
"""
import sys
import bmesh
import bpy
from mathutils import Matrix, Vector
from mathutils.kdtree import KDTree

GAP = 0.008  # m (rigged size): split-body surface further than this from the textured body is new (under the hair)


def imported(path):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    return [o for o in bpy.data.objects if o not in before]


def bbox(points):
    lo = Vector((min(p.x for p in points), min(p.y for p in points), min(p.z for p in points)))
    hi = Vector((max(p.x for p in points), max(p.y for p in points), max(p.z for p in points)))
    return lo, hi


def tree(points):
    kd = KDTree(len(points))
    for i, p in enumerate(points):
        kd.insert(p, i)
    kd.balance()
    return kd


def keep_only(me, keep):
    bm = bmesh.new()
    bm.from_mesh(me.data)
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if v.index not in keep], context="VERTS")
    bm.to_mesh(me.data)
    bm.free()


def export(objs, path):
    for o in bpy.data.objects:
        o.select_set(o in objs)
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", export_animations=False, use_selection=True)
    print("saved", path)


args = sys.argv[sys.argv.index("--") + 1:]
rig_path, split_path, out_head, out_body = args[:4]
bpy.ops.wm.read_factory_settings(use_empty=True)
objs = imported(rig_path)
for o in [o for o in objs if o.type == "MESH" and o.parent is None]:  # (a stray leftover of the pack's import)
    bpy.data.objects.remove(o, do_unlink=True)
arm = next(o for o in bpy.data.objects if o.type == "ARMATURE")
me = next(o for o in bpy.data.objects if o.type == "MESH")
mw = me.matrix_world
verts = [mw @ v.co for v in me.data.vertices]

# Meshy's parts, fitted onto the rigged model (same model: match the bounding boxes, one uniform scale by height)
parts = [o for o in imported(split_path) if o.type == "MESH"]
spts = {o: [o.matrix_world @ v.co for v in o.data.vertices] for o in parts}
slo, shi = bbox([p for ps in spts.values() for p in ps])
rlo, rhi = bbox(verts)
k = (rhi.z - rlo.z) / (shi.z - slo.z)
fit = lambda p: Vector((((p.x - (slo.x + shi.x) / 2) * k) + (rlo.x + rhi.x) / 2,
                        ((p.y - (slo.y + shi.y) / 2) * k) + (rlo.y + rhi.y) / 2, (p.z - slo.z) * k + rlo.z))
for o in parts:
    spts[o] = [fit(p) for p in spts[o]]
head_part = max(parts, key=lambda o: sum(p.z for p in spts[o]) / len(spts[o]))
body_part = next(o for o in parts if o is not head_part)
kd_head, kd_body = tree(spts[head_part]), tree(spts[body_part])
head = {i for i, p in enumerate(verts) if kd_head.find(p)[2] < kd_body.find(p)[2]}
print("HEAD vertices", len(head), "of", len(verts))

# the body piece: the textured body, plus the split body's surface the hair hid
body_me = me.copy()
body_me.data = me.data.copy()
bpy.context.scene.collection.objects.link(body_me)
keep_only(body_me, set(range(len(verts))) - head)
keep_only(me, head)
bverts = [mw @ v.co for v in body_me.data.vertices]
kd_tex = tree(bverts)
bm = bmesh.new()
bm.from_mesh(body_part.data)
bm.transform(Matrix.Identity(4))
bm.verts.ensure_lookup_table()
new_v = [i for i, v in enumerate(bm.verts) if kd_tex.find(fit(body_part.matrix_world @ v.co))[2] > GAP]
new_set = set(new_v)
faces = [f for f in bm.faces if all(v.index in new_set for v in f.verts)]
print("FILL faces", len(faces), "verts", len(new_v))
if faces:
    # the nearest textured body vertex for each new vertex: its UV (first loop) and its weights
    uv = body_me.data.uv_layers.active.data
    first = {}
    for lp in body_me.data.loops:
        first.setdefault(lp.vertex_index, lp.index)
    fb = bmesh.new()
    fb.from_mesh(body_me.data)
    fuv = fb.loops.layers.uv.active
    dl = fb.verts.layers.deform.verify()
    fb.verts.ensure_lookup_table()
    src_def = {i: dict(fb.verts[i][dl]) for i in range(len(fb.verts))}
    inv = mw.inverted()
    made = {}
    for f in faces:
        vs = []
        for v in f.verts:
            if v.index not in made:
                p = fit(body_part.matrix_world @ v.co)
                nv = fb.verts.new(inv @ p)
                j = kd_tex.find(p)[1]
                for g, w in src_def[j].items():
                    nv[dl][g] = w
                made[v.index] = (nv, j)
            vs.append(made[v.index][0])
        try:
            nf = fb.faces.new(vs)
        except ValueError:
            continue
        for lp, v in zip(nf.loops, f.verts):
            j = made[v.index][1]
            lp[fuv].uv = uv[first[j]].uv if j in first else (0.0, 0.0)
        nf.material_index = 0
        nf.smooth = True
    fb.normal_update()
    fb.to_mesh(body_me.data)
    fb.free()
    # (Meshy's custom split normals don't cover the new faces: cleared, smooth shading)
    if body_me.data.has_custom_normals:
        body_me.data.normals_split_custom_set([(0.0, 0.0, 0.0)] * len(body_me.data.loops))
    body_me.data.shade_smooth()
bm.free()
for o in parts:
    bpy.data.objects.remove(o, do_unlink=True)

export([arm, me], out_head)
export([arm, body_me], out_body)
