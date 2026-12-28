"""The scalp under a fitted hairstyle painted in the hair's colour (2026-11-02, the Developer: "can you patch over the gaps in
the long ponytail"). A hairstyle cut off its own figure has small holes (where the cut dropped faces, at the temples, the
crown, behind the fringe) and the bald scalp showed through them as light patches. Every head face of the body that lies
under the hair (a ray out from the head's centre through each of its corners meets the hair within REACH) gets its own
flat material in the hair's colour, so a gap reads as hair. The face (in front of and below the brow) is never touched.

    blender -b -P tools/blender/pilot_scalp_under_hair.py -- <pilot with hair .glb> <out .glb> [brow_z in the 1.10 m frame] [hole tilt] [close radius] [darken]
"""
import sys
import math
import bmesh
import numpy as np
import bpy
from mathutils import Vector
from mathutils.bvhtree import BVHTree

REACH = 0.06     # m (pack scale) the hair may sit outside the scalp and still count as covering it
DARKEN = 0.5     # the scalp darker than the hair's typical colour: it sits in the hair's shadow (0.8 read as a grey wedge between the bob's bangs)

a = sys.argv[sys.argv.index("--") + 1:]
src, out = a[0], a[1]
brow = float(a[2]) if len(a) > 2 else 0.995
HOLE_TILT = float(a[3]) if len(a) > 3 else 0.15  # (tan of ~8.5 degrees: a hole up to about 1.5 cm across on the head; the male side part's parting, 2026-11-02, needed 0.35)
if len(a) > 5:
    DARKEN = float(a[5])  # (the male side part's parting fill read as a light brown blob at 0.5 against near-black hair: 0.25)
CLOSE = float(a[4]) if len(a) > 4 else 0.0  # m in the 1.10 m frame: a scalp vertex with covered scalp all round it
# within this radius counts as covered too (the male side part's parting, 2026-11-02, a slit ~4 cm long the rays missed: 0.03)
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=src)
arm = next(o for o in bpy.data.objects if o.type == "ARMATURE")
hair = next(o for o in bpy.data.objects if o.type == "MESH" and "hair" in o.name)
body = next(o for o in bpy.data.objects if o.type == "MESH" and o.parent is arm and o is not hair)
S = arm.matrix_world.to_scale().z  # (1 for the rig's own frame)

# the hair's colour: its texture under its UVs, the darker 70 % averaged (the highlights left out)
img = next(n.image for n in hair.data.materials[0].node_tree.nodes if n.type == "TEX_IMAGE" and n.image
           and any(l.to_socket.name == "Base Color" for l in n.outputs[0].links))
w, h = img.size
px = np.empty(w * h * 4, np.float32)
img.pixels.foreach_get(px)
px = px.reshape(h, w, 4)
uv = hair.data.uv_layers.active.data
cols = np.array([px[min(h - 1, int(l.uv[1] * h)), min(w - 1, int(l.uv[0] * w)), :3] for l in uv])
lum = cols.mean(1)
col = cols[lum <= np.percentile(lum, 70)].mean(0) * DARKEN
print("HAIR colour (linear)", np.round(col, 3))

# the head: body vertices wholly on the Head bone; its centre, and the brow height in this file's frame
hb = next(b for b in arm.data.bones if b.name.lower() == "head")
g = body.vertex_groups[hb.name]
mw = body.matrix_world
head = [v.index for v in body.data.vertices if any(e.group == g.index and e.weight > 0.99 for e in v.groups)]
hp = np.array([tuple(mw @ body.data.vertices[i].co) for i in head])
ctr = hp.mean(0)
ctr[2] = hp[:, 2].min() + 0.55 * (hp[:, 2].max() - hp[:, 2].min())
zlo, zhi = hp[:, 2].min(), hp[:, 2].max()
# brow: given in the 1.10 m frame (head top 1.10, the figure's feet 0); scaled by the rig's own head top
body_top = max((mw @ v.co).z for v in body.data.vertices)
brow_z = brow / 1.10 * body_top
front_y = ctr[1]  # her front is -Y: in front of the head's centre, below the brow and within face_half of the middle is face
face_half = 0.6 * (hp[:, 0].max() - hp[:, 0].min()) / 2

bmh = bmesh.new()
bmh.from_mesh(hair.data)
bmh.transform(hair.matrix_world)
bvh = BVHTree.FromBMesh(bmh)
cv = Vector(ctr)
covered = set()


def over(d):
    """Whether hair lies over the head point at cv + d (a ray out from the centre meets it at or beyond, within REACH)."""
    hit = bvh.ray_cast(cv + d * 0.5, d.normalized(), d.length * 0.5 + REACH * S)
    return hit[0] is not None and (hit[0] - cv).length >= d.length - 0.004 * S
for i in head:
    p = mw @ body.data.vertices[i].co
    if p.z < brow_z and p.y < front_y and abs(p.x - ctr[0]) < face_half:
        continue  # the face (the ears, out at the sides, are not: the bob's showed through its side, 2026-11-02)
    d = p - cv
    if over(d):
        covered.add(i)
        continue
    # behind a small hole (the bob's ear showed through one, 2026-11-02): covered if hair lies over most of a ring of
    # rays tilted HOLE_TILT round this one
    ax = d.normalized()
    u = ax.orthogonal().normalized()
    v2 = ax.cross(u)
    hits = sum(over((ax + (u * math.cos(t) + v2 * math.sin(t)) * HOLE_TILT) * d.length)
               for t in [k * math.pi / 4 for k in range(8)])
    if hits >= 6:
        covered.add(i)
bmh.free()
if CLOSE > 0:  # close the covered patch over holes bigger than the ring sees: covered on at least 7 of 8 sides within CLOSE
    r = CLOSE / 1.10 * body_top
    cov = np.array(sorted(covered))
    cp = np.array([tuple(mw @ body.data.vertices[i].co) for i in cov])
    add = []
    for i in head:
        if i in covered:
            continue
        p = np.array(tuple(mw @ body.data.vertices[i].co))
        if p[2] < brow_z:
            continue
        near = cp[np.linalg.norm(cp - p, axis=1) < r] - p
        if len(near) < 8:
            continue
        ax = (p - ctr) / np.linalg.norm(p - ctr)
        u = np.cross(ax, [0, 0, 1.0]) if abs(ax[2]) < 0.9 else np.cross(ax, [1.0, 0, 0])
        u /= np.linalg.norm(u)
        v2 = np.cross(ax, u)
        ang = np.arctan2(near @ v2, near @ u)
        if len(set((np.floor((ang + np.pi) / (np.pi / 4)).astype(int) % 8).tolist())) >= 7:
            add.append(i)
    covered.update(add)
    print("CLOSE added", len(add), "scalp vertices")

mat = bpy.data.materials.new("scalp_under_hair")
mat.use_nodes = True
bsdf = mat.node_tree.nodes["Principled BSDF"]
bsdf.inputs["Base Color"].default_value = (*col, 1.0)
bsdf.inputs["Roughness"].default_value = 1.0
body.data.materials.append(mat)
mi = len(body.data.materials) - 1
n = 0
for p in body.data.polygons:
    if all(v in covered for v in p.vertices):
        p.material_index = mi
        n += 1
print("SCALP faces painted under the hair:", n, "of", sum(1 for p in body.data.polygons if all(v in set(head) for v in p.vertices)), "head faces")
for o in bpy.data.objects:
    o.select_set(o.type in ("ARMATURE", "MESH"))
bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", export_animations=False, use_selection=True)
print("saved", out)
