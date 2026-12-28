"""TRIAL (2026-11-01): one outfit's head gets another pilot's face texture, the mesh untouched (no neck seam). The
Developer, of the hardsuit's softer face: "even the slightest change and the texture would look all messed up. Try it,
but it wont work". The donor (the casual chibi, whose head got the bigger share of Meshy's budget) is fitted onto the
target's head (one uniform scale + move, closest points), the target's head faces (wholly on the Head bone) get their
own material, a fresh UV unwrap and their own TEX x TEX textures, and Cycles bakes the donor onto them along short rays
(selected to active): the colour and metal/rough as they are, the normal map in the target's own tangent space.

    blender -b -P tools/blender/pilot_face_transfer.py -- <donor rigged .glb> <target rigged .glb> <out .glb>
"""
import sys
import bmesh
import numpy as np
import bpy
from mathutils import Matrix, Vector
from mathutils.kdtree import KDTree

TEX = 1024
RAY = 0.02  # m (pack scale) the bake rays reach either side of the target's surface

donor_p, target_p, out = sys.argv[sys.argv.index("--") + 1:][:3]
bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene
sc.render.engine = "CYCLES"
sc.cycles.device = "CPU"
sc.cycles.samples = 1
sc.render.bake.margin = 16
sc.render.bake.margin_type = "EXTEND"

bpy.ops.import_scene.gltf(filepath=target_p)
tgt_objs = set(bpy.data.objects)
arm = next(o for o in tgt_objs if o.type == "ARMATURE")
tgt = next(o for o in tgt_objs if o.type == "MESH" and o.parent is arm)  # (not the pack's stray Icosphere)
before = set(bpy.data.objects)
bpy.ops.import_scene.gltf(filepath=donor_p)
new = [o for o in bpy.data.objects if o not in before]
don = next(o for o in new if o.type == "MESH" and o.parent is not None and o.parent.type == "ARMATURE")
for m in don.modifiers:
    don.modifiers.remove(m)
don.data.transform(don.matrix_world)
don.parent = None
don.matrix_world = Matrix.Identity(4)
for o in new:
    if o is not don:
        bpy.data.objects.remove(o, do_unlink=True)

hb = next(b.name for b in arm.data.bones if b.name.lower() == "head")


def head_idx(o):
    g = o.vertex_groups[hb]
    return [v.index for v in o.data.vertices if any(e.group == g.index and e.weight > 0.99 for e in v.groups)]


tw = tgt.matrix_world
t_head = head_idx(tgt)
tp = np.array([tuple(tw @ tgt.data.vertices[i].co) for i in t_head])
dp_all = np.array([tuple(v.co) for v in don.data.vertices])
d_head = np.array([tuple(dp_all[i]) for i in head_idx(don)]) if hb in don.vertex_groups else dp_all[dp_all[:, 2] > tp[:, 2].min()]
kd = KDTree(len(tp))
for j, p in enumerate(tp):
    kd.insert(Vector(p), j)
kd.balance()
src = d_head[np.random.default_rng(1).choice(len(d_head), min(3000, len(d_head)), replace=False)]
M = np.eye(4)
for it in range(40):
    cur = src @ M[:3, :3].T + M[:3, 3]
    hits = [kd.find(Vector(q)) for q in cur]
    near = np.array([tuple(h[0]) for h in hits])
    d = np.array([h[2] for h in hits])
    ok = d < (0.02 if it > 5 else 10.0)
    a, b = src[ok], near[ok]
    cs, cn = a.mean(0), b.mean(0)
    s = ((a - cs) * (b - cn)).sum() / ((a - cs) ** 2).sum()
    M = np.eye(4)
    M[:3, :3] *= s
    M[:3, 3] = cn - s * cs
don.data.transform(Matrix(M.tolist()))
print("FIT donor head: scale %.4f move (%.4f %.4f %.4f) mean gap %.4f m over %d points" % (s, M[0, 3], M[1, 3], M[2, 3], d[ok].mean(), ok.sum()))

# the target's head faces: their own material and a fresh unwrap
me = tgt.data
hs = set(t_head)
body_mat = me.materials[0]
head_mat = body_mat.copy()
head_mat.name = "head_face"
me.materials.append(head_mat)
hi = len(me.materials) - 1
nhead = 0
for p in me.polygons:
    if all(v in hs for v in p.vertices):
        p.material_index = hi
        nhead += 1
for o in bpy.data.objects:
    o.select_set(o is tgt)
bpy.context.view_layer.objects.active = tgt
bpy.ops.object.mode_set(mode="EDIT")
bm = bmesh.from_edit_mesh(me)
for f in bm.faces:
    f.select = f.material_index == hi
bmesh.update_edit_mesh(me)
bpy.ops.uv.smart_project(angle_limit=1.15, island_margin=0.01)
bpy.ops.object.mode_set(mode="OBJECT")
print("HEAD faces", nhead)

# body material: a throwaway active image so the bake leaves its textures alone
dummy = bpy.data.images.new("dummy", 8, 8)
bn = body_mat.node_tree.nodes.new("ShaderNodeTexImage")
bn.image = dummy
# donor material: an emission output we can point at each of its textures
dmat = don.data.materials[0]
dnt = dmat.node_tree
dout = next(n for n in dnt.nodes if n.type == "OUTPUT_MATERIAL" and n.is_active_output)
dsurf = dout.inputs["Surface"].links[0].from_socket
dem = dnt.nodes.new("ShaderNodeEmission")


def feeds(n, name):
    """Whether texture node n reaches an input called name (directly or through one node)."""
    for l in n.outputs[0].links:
        if l.to_socket.name == name:
            return True
        for l2 in l.to_node.outputs[0].links if l.to_node.outputs else []:
            if l2.to_socket.name == name:
                return True
    return False


hnt = head_mat.node_tree
for tn in [n for n in hnt.nodes if n.type == "TEX_IMAGE" and n.image is not None]:
    is_normal = feeds(tn, "Normal") or "normal" in tn.image.name.lower()
    img = bpy.data.images.new("head_" + ("normal" if is_normal else tn.image.name), TEX, TEX)
    img.colorspace_settings.name = tn.image.colorspace_settings.name
    if not is_normal:  # the donor's matching texture, emitted
        key = "Base Color" if feeds(tn, "Base Color") else None
        dt = next(n for n in dnt.nodes if n.type == "TEX_IMAGE" and n.image is not None and
                  (feeds(n, "Base Color") if key else (not feeds(n, "Base Color") and not feeds(n, "Normal")
                                                          and "normal" not in n.image.name.lower())))
        dnt.links.new(dt.outputs["Color"], dem.inputs["Color"])
        dnt.links.new(dem.outputs["Emission"], dout.inputs["Surface"])
    else:
        dnt.links.new(dsurf, dout.inputs["Surface"])
    tn.image = img
    hnt.nodes.active = tn
    body_mat.node_tree.nodes.active = bn
    for o in bpy.data.objects:
        o.select_set(o in (tgt, don))
    bpy.context.view_layer.objects.active = tgt
    bpy.ops.object.bake(type="NORMAL" if is_normal else "EMIT", use_selected_to_active=True,
                        cage_extrusion=RAY, max_ray_distance=RAY * 2, margin=16, margin_type="EXTEND")
    img.pack()
    print("BAKED head", img.name)
dnt.links.new(dsurf, dout.inputs["Surface"])
body_mat.node_tree.nodes.remove(bn)
bpy.data.objects.remove(don, do_unlink=True)
for o in bpy.data.objects:
    o.select_set(o.type in ("ARMATURE", "MESH"))
bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", export_animations=False, use_selection=True)
print("saved", out)
