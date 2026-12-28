"""A hairstyle off its own Meshy figure, put on the bald base pilot (set 2, 2026-10-28, the Developer: "start a new set
from scratch, use sunburst, and the new meshy/blender route").

Every figure in the set is a Sunburst EDIT of the same bald sheet (docs/art/pilots/set2/): the hair figures differ
from the bald one ONLY in the hair. The hair is placed in two fits of whole matching surfaces (one uniform scale + a
move each, iterated closest points; the arm-span prep alone left the figures a few % apart and the crown poked through):
  1. the hair figure's BODY (below the bust) onto the prepped bald figure's body: the same outfit, the same shapes;
  2. the prepped bald figure's HEAD onto the pilot's Head-bone surface (the same bald skull; for another uniform's
     pilot, e.g. the suit, that pilot's own bald head).
A face alone fitted onto a skull pulled the hair inwards and shrank it ~10% (tried, 2026-10-28).

The hair is cut out of the textured figure along Meshy's Auto Split (meshy.mjs split(), by_parts with the hair as one
part): every textured vertex goes to the split part nearest it, and only the hair part's faces are kept. The hair is
bound wholly to the Head bone and exported with the bald pilot as one GLB.

    blender -b -P tools/blender/pilot_hair_from_figure.py -- <bald_prepped.glb> <bald_rigged.glb> <hair_prepped.glb>
        <hair_split.glb> <hair part indices, e.g. 0 or 0,2 | auto> <out.glb>
"""
import sys
import bmesh
import numpy as np
import bpy
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree
from mathutils.kdtree import KDTree

SKIN_R, SKIN_G = 0.65, 0.45  # a texel this bright and warm is skin or an eye, not hair (dark hair's highlights are not)
TUCK_GAP = 0.004  # m the tucked scalp sits under the hair's inner surface

args = sys.argv[sys.argv.index("--") + 1:]
bald_prep, bald_rig, hair_prep, split_path, part_arg, out = args[:6]
bpy.ops.wm.read_factory_settings(use_empty=True)


def imported(path):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    return [o for o in bpy.data.objects if o not in before]


def world_pts(o):
    return [o.matrix_world @ v.co for v in o.data.vertices]


def box(ps):
    return (Vector((min(p.x for p in ps), min(p.y for p in ps), min(p.z for p in ps))),
            Vector((max(p.x for p in ps), max(p.y for p in ps), max(p.z for p in ps))))


def icp(src, tgt, M, iters=40, trim=0.03):
    """Uniform scale + move taking points src (N x 3) onto the surface sampled by tgt (a KDTree), from M (4 x 4)."""
    for it in range(iters):
        cur = src @ M[:3, :3].T + M[:3, 3]
        hits = [tgt.find(Vector(p)) for p in cur]
        near = np.array([tuple(h[0]) for h in hits])
        d = np.array([h[2] for h in hits])
        ok = d < (trim if it > 5 else 10.0)
        a0, b0 = src[ok], near[ok]
        cs, cn = a0.mean(0), b0.mean(0)
        a, b = a0 - cs, b0 - cn
        sc = (a * b).sum() / (a * a).sum()
        M = np.eye(4)
        M[:3, :3] *= sc
        M[:3, 3] = cn - sc * cs
    return M, sc, d[ok].mean(), ok.sum()


def kdt(pts):
    kd = KDTree(len(pts))
    for j, p in enumerate(pts):
        kd.insert(Vector(p), j)
    kd.balance()
    return kd


def sample(pts, n=4000):
    pts = np.asarray(pts)
    return pts[np.random.default_rng(1).choice(len(pts), min(n, len(pts)), replace=False)]


def np_pts(o):
    return np.array([tuple(p) for p in world_pts(o)])


# the rig's transform: the prepped bald figure's box onto the rigged one's (one uniform scale, then a move): the start
bp = imported(bald_prep)
bald_pts = np.vstack([np_pts(o) for o in bp if o.type == "MESH"])
p_lo, p_hi = box([Vector(p) for p in bald_pts])
for o in bp:
    bpy.data.objects.remove(o, do_unlink=True)
rig = imported(bald_rig)
arm = next(o for o in rig if o.type == "ARMATURE")
r_lo, r_hi = box([p for o in rig if o.type == "MESH" and o.parent is arm for p in world_pts(o)])  # (not a stray)
k = (r_hi.z - r_lo.z) / (p_hi.z - p_lo.z)
pc = Vector(((p_lo.x + p_hi.x) / 2, (p_lo.y + p_hi.y) / 2, p_lo.z))
rc = Vector(((r_lo.x + r_hi.x) / 2, (r_lo.y + r_hi.y) / 2, r_lo.z))
T = Matrix.Translation(rc) @ Matrix.Scale(k, 4) @ Matrix.Translation(-pc)
print("RIG transform: scale %.4f, prepped box z %.3f..%.3f -> rigged %.3f..%.3f" % (k, p_lo.z, p_hi.z, r_lo.z, r_hi.z))
# fit 2: the bald head onto the pilot's Head-bone surface
body = next(o for o in rig if o.type == "MESH" and o.parent is arm)
hb = next((b.name for b in arm.data.bones if b.name.lower() == "head"), "Head")
hg = body.vertex_groups[hb]
head_t = np.array([tuple(body.matrix_world @ v.co) for v in body.data.vertices
                   if any(g.group == hg.index and g.weight > 0.9 for g in v.groups)])
kt_head = kdt(head_t)
Tn = np.array(T)
bald_in = bald_pts @ Tn[:3, :3].T + Tn[:3, 3]
src = bald_pts[(bald_in[:, 2] > head_t[:, 2].min() + 0.03)]
B, sc, gap, n = icp(sample(src), kt_head, Tn)
print("FIT head: %d bald-head points, scale %.4f (box fit %.4f), mean gap %.4f m" % (n, sc, k, gap))

# the hair figure (prepped like the bald one) and Meshy's split of it
hf = next(o for o in imported(hair_prep) if o.type == "MESH")
# fit 1: the hair figure's body (below the bust: no hair there) onto the bald figure's body
hp = np_pts(hf)
cut = p_lo.z + 0.55 * (p_hi.z - p_lo.z)
A, sa, gap, n = icp(sample(hp[hp[:, 2] < cut]), kdt(sample(bald_pts[bald_pts[:, 2] < cut], 20000)), np.eye(4))
print("FIT body: %d points, scale %.4f, move (%.3f, %.3f, %.3f), mean gap %.4f m" % (n, sa, A[0, 3], A[1, 3], A[2, 3], gap))
parts = [o for o in imported(split_path) if o.type == "MESH"]
# the split comes back in Meshy's own frame: fitted onto the prepped figure by box (both are the same model)
s_lo, s_hi = box([p for o in parts for p in world_pts(o)])
f_lo, f_hi = box(world_pts(hf))
ks = (f_hi.z - f_lo.z) / (s_hi.z - s_lo.z)
Ts = Matrix.Translation((f_lo + f_hi) / 2) @ Matrix.Scale(ks, 4) @ Matrix.Translation(-(s_lo + s_hi) / 2)
pts, owner = [], []
for i, o in enumerate(parts):
    for p in world_pts(o):
        pts.append(Ts @ p)
        owner.append(i)
kd = KDTree(len(pts))
for j, p in enumerate(pts):
    kd.insert(p, j)
kd.balance()
if part_arg == "auto":
    # the hair part: the one with the highest top (it covers the crown)
    tops = [max((Ts @ p).z for p in world_pts(o)) for o in parts]
    hair_i = {max(range(len(parts)), key=lambda i: tops[i])}
else:
    hair_i = {int(x) for x in part_arg.split(",")}
print("SPLIT parts", len(parts), [(o.name, len(o.data.vertices)) for o in parts], "hair part", hair_i)

mw = hf.matrix_world
is_hair = [owner[kd.find(mw @ v.co)[1]] in hair_i for v in hf.data.vertices]
# Meshy's hair part can take the face along (the bob, 2026-10-28): its light texels (skin, eyes) go, the hair is dark
img = next(n.image for n in hf.data.materials[0].node_tree.nodes if n.type == "TEX_IMAGE")
iw, ih = img.size
px = np.empty(iw * ih * 4, np.float32)
img.pixels.foreach_get(px)
px = px.reshape(ih, iw, 4)
uv = hf.data.uv_layers.active.data
light = [False] * len(hf.data.vertices)
loop_c = [px[min(ih - 1, max(0, int(uv[lp.index].uv[1] * ih))), min(iw - 1, max(0, int(uv[lp.index].uv[0] * iw))), :3]
          for lp in hf.data.loops]
# light hair (blonde, light brown, strawberry: 2026-11-02, all but 2 % of the braid went as "skin") passes the old
# brightness test, so a texel goes only if it is nearer the figure's skin than its hair: the hair colour from the hair
# part's texels, the skin from the other parts' texels on the head (her face and ears); near-white (eyes) goes too
hz = [(mw @ v.co).z for v in hf.data.vertices]
head_lo = min(hz) + 0.82 * (max(hz) - min(hz))
hair_c = np.median([c for lp, c in zip(hf.data.loops, loop_c) if is_hair[lp.vertex_index]], axis=0)
face = [c for lp, c in zip(hf.data.loops, loop_c) if not is_hair[lp.vertex_index] and hz[lp.vertex_index] > head_lo]
skin_c = np.median(face, axis=0) if face else None
if skin_c is None or not (skin_c[0] > SKIN_R and skin_c[1] > SKIN_G):
    skin_c = np.array([0.98, 0.77, 0.63])  # (the bob's face part is mostly fringe: the master's skin instead)
print("HAIR colour", np.round(hair_c, 2), "SKIN colour", np.round(skin_c, 2))
for lp, c in zip(hf.data.loops, loop_c):
    if np.linalg.norm(c - skin_c) < np.linalg.norm(c - hair_c) or c.min() > 0.8:
        light[lp.vertex_index] = True
is_hair = [h and not l for h, l in zip(is_hair, light)]

bm = bmesh.new()
bm.from_mesh(hf.data)
bm.verts.ensure_lookup_table()
bmesh.ops.delete(bm, geom=[f for f in bm.faces if not all(is_hair[v.index] for v in f.verts)], context="FACES")
bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
# loose slivers off: an island of fewer than ISLAND faces (welded first, so a split UV seam isn't an island) is a stray
# strand or a scrap of brow the cut kept; the male receding style had 19 of them, one hanging before the eyes (2026-11-02)
ISLAND = 60
bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)  # (the export splits vertices at UV seams; UVs live on the loops, so welding keeps them)
seen, drop = set(), []
for f in bm.faces:
    if f in seen:
        continue
    stack, comp = [f], [f]
    seen.add(f)
    while stack:
        g = stack.pop()
        for v in g.verts:
            for k in v.link_faces:
                if k not in seen:
                    seen.add(k)
                    stack.append(k)
                    comp.append(k)
    if len(comp) < ISLAND:
        drop += comp
if drop:
    bmesh.ops.delete(bm, geom=drop, context="FACES")
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
print("ISLANDS dropped:", len(drop), "faces")
bm.to_mesh(hf.data)
bm.free()
hf.data.transform(Matrix(B.tolist()) @ Matrix(A.tolist()) @ mw)
hf.parent = None  # (else its file's root node scales it a second time)
hf.matrix_world = Matrix.Identity(4)
hf.name = hf.data.name = "hair_mesh"
for o in parts:
    bpy.data.objects.remove(o, do_unlink=True)
for o in list(bpy.data.objects):
    if o.type == "MESH" and o is not hf and o.parent is None:
        bpy.data.objects.remove(o, do_unlink=True)

# the scalp tucked under the hair: Meshy draws the bald skull a little bigger than the skull under a hairstyle, so the
# crown poked through (2026-10-28). Seen from the head's centre, every scalp vertex that reaches past the hair (a ray
# cast: the hair is a one-layer shell) is pulled in just under it; the hair keeps its own shape, and scalp under hair never shows.
hair_w = np.array([tuple(v.co) for v in hf.data.vertices])
c = head_t.mean(0)
c[2] = head_t[:, 2].min() + 0.55 * (head_t[:, 2].max() - head_t[:, 2].min())
bmh = bmesh.new()
bmh.from_mesh(hf.data)
bvh = BVHTree.FromBMesh(bmh)
inv = body.matrix_world.inverted()
cv = Vector(c)
moved = 0
for v in body.data.vertices:
    if not any(g.group == hg.index and g.weight > 0.9 for g in v.groups):
        continue
    p = body.matrix_world @ v.co
    d = p - cv
    r = d.length
    hit = bvh.ray_cast(cv, d.normalized(), r + 0.05)  # the hair's surface in this direction (the nearest hit)
    if hit[0] is None:
        continue
    r_in = (hit[0] - cv).length - TUCK_GAP
    if r > r_in:
        v.co = inv @ (cv + d * (r_in / r))
        moved += 1
bmh.free()
print("TUCK scalp vertices pulled under the hair:", moved)

head_bone = next((b.name for b in arm.data.bones if b.name.lower() == "head"), "Head")
g = hf.vertex_groups.new(name=head_bone)
g.add(list(range(len(hf.data.vertices))), 1.0, "REPLACE")
hf.parent = arm
md = hf.modifiers.new("Armature", "ARMATURE")
md.object = arm
print("HAIR tris", sum(len(p.vertices) - 2 for p in hf.data.polygons))
for o in bpy.data.objects:
    o.select_set(o.type in ("ARMATURE", "MESH"))
bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", export_animations=False, use_selection=True)
print("saved", out)
