"""Hat hair (2026-11-02, the Developer: "a hairstyle that is hat-hair, just smooth colored scalp basically ... that any hat
uses"): a thin smooth shell of the scalp itself, in one flat hair colour, so a hat fitted to it fits every pilot.
The body's head faces above a hairline (high at the forehead, lower over the ears, lowest at the nape) are copied with
their skin weights, eased a few times so Meshy's lumps go, and pushed out along their normals (the rim tucked in close).

    blender -b -P tools/blender/pilot_cap_hair.py -- <rigged pilot .glb> <out .glb> [hex sRGB colour, default 3b2a21]
"""
import sys
import bmesh
import numpy as np
import bpy

LIFT = 0.005    # m (pack scale) the shell sits off the scalp
RIM_LIFT = 0.0012
# the hairline in the 1.10 m frame (head top 1.10, the master's chin 0.885): at the forehead, over the ears, at the nape
FRONT, SIDE, BACK = 1.040, 0.990, 0.925

a = sys.argv[sys.argv.index("--") + 1:]
src, out = a[0], a[1]
hx = a[2] if len(a) > 2 else "3b2a21"
srgb = np.array([int(hx[i:i + 2], 16) / 255 for i in (0, 2, 4)])
col = np.where(srgb <= 0.04045, srgb / 12.92, ((srgb + 0.055) / 1.055) ** 2.4)

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=src)
arm = next(o for o in bpy.data.objects if o.type == "ARMATURE")
body = next(o for o in bpy.data.objects if o.type == "MESH" and o.parent is arm and "hair" not in o.name)
S = arm.matrix_world.to_scale().z
mw = body.matrix_world
hb = next(b for b in arm.data.bones if b.name.lower() == "head")
hg = body.vertex_groups[hb.name]
vs = body.data.vertices
head = np.array([any(e.group == hg.index and e.weight > 0.5 for e in v.groups) for v in vs])
wp = np.array([tuple(mw @ v.co) for v in vs])
hp = wp[head]
ctr = hp.mean(0)
top = wp[:, 2].max()
k = top / 1.10  # the 1.10 m frame into this file's

# the hairline round the head: t = 1 straight in front (her front is -Y), 0 at the sides, -1 behind
d = wp[:, :2] - ctr[:2]
t = -d[:, 1] / np.maximum(np.linalg.norm(d, axis=1), 1e-6)
line = (SIDE + (FRONT - BACK) / 2 * t + ((FRONT + BACK) / 2 - SIDE) * t * t) * k
cap = head & (wp[:, 2] > line)

shell = body.copy()
shell.data = body.data.copy()
shell.name = shell.data.name = "hair_cap"
bpy.context.scene.collection.objects.link(shell)
bm = bmesh.new()
bm.from_mesh(shell.data)
bm.verts.ensure_lookup_table()
bmesh.ops.delete(bm, geom=[f for f in bm.faces if not all(cap[v.index] for v in f.verts)], context="FACES")
bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
rim = [v for v in bm.verts if v.is_boundary]
inner = [v for v in bm.verts if not v.is_boundary]
orig = {v: v.co.copy() for v in bm.verts}
for _ in range(6):
    bmesh.ops.smooth_vert(bm, verts=inner, factor=0.5, use_axis_x=True, use_axis_y=True, use_axis_z=True)
# out from the head's centre: never under the scalp it came from (easing shrinks a dome, and the scalp showed through in
# patches), always LIFT clear of it
cl = mw.inverted() @ __import__("mathutils").Vector(ctr)
sc = S / shell.matrix_world.to_scale().z
for v in bm.verts:
    dv = v.co - cl
    r = max(dv.length, (orig[v] - cl).length) + (RIM_LIFT if v.is_boundary else LIFT) * sc
    v.co = cl + dv.normalized() * r
bm.to_mesh(shell.data)
bm.free()
for p in shell.data.polygons:
    p.use_smooth = True

mat = bpy.data.materials.new("hair_cap")
mat.use_nodes = True
bsdf = mat.node_tree.nodes["Principled BSDF"]
bsdf.inputs["Base Color"].default_value = (*col, 1.0)
bsdf.inputs["Roughness"].default_value = 0.75
shell.data.materials.clear()
shell.data.materials.append(mat)
print("CAP tris", sum(len(p.vertices) - 2 for p in shell.data.polygons), "rim verts", len(rim))
for o in bpy.data.objects:
    o.select_set(o.type in ("ARMATURE", "MESH"))
bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", export_animations=False, use_selection=True)
print("saved", out)
