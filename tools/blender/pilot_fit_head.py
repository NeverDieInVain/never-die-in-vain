"""A Meshy head (one per hairstyle) fitted onto a rigged headless uniform body's neck stump (2026-10-27, the Developer:
one headless body per uniform, heads made separately "and plonk them on"; the body from
docs/art/pilots/masters/MASTER_body_headless_casual.png, the heads from the hairstyle sheet in docs/art/pilots/heads/).

The seam is the body's own neck stump, so nothing is guessed:
  * the stump: the body's top 1.5 cm (its centre and width);
  * the head's seam: the top of the collar Meshy builds under each head's neck (its near-black texels); everything
    below it is cut away and the seam placed SINK below the stump's top, the neck's centre on the stump's;
  * the head's size: its face's width (skin texels) to FACE_W, the same face on every hairstyle;
  * the whole head is weighted to the body's Head bone;
  * the body's skin is recoloured to the head's (texels near the body's skin colour shifted by the difference).

    blender -b -P tools/blender/pilot_fit_head.py -- <body_rigged.glb> <head.glb (Meshy raw)> <out.glb>
"""
import sys
import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector

FACE_W = 0.135      # m (rigged size): the face's width, every head (from the bob's fit, the Developer's sheet's size)
SINK = 0.035        # m (rigged size) of the head's neck below the stump's top
SLICE = 0.006       # slice thickness, as a share of the head's height
SKIN_TOL = 0.11


def imported(path):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    return [o for o in bpy.data.objects if o not in before]


def texture(me):
    img = next(n.image for n in me.data.materials[0].node_tree.nodes if n.type == "TEX_IMAGE")
    px = np.empty(img.size[0] * img.size[1] * 4, np.float32)
    img.pixels.foreach_get(px)
    return img, px.reshape(img.size[1], img.size[0], 4)


def vertex_colours(me, px):
    h, w = px.shape[:2]
    uv = me.data.uv_layers.active.data
    col = np.zeros((len(me.data.vertices), 3), np.float32)
    for lp in me.data.loops:
        u, v = uv[lp.index].uv
        col[lp.vertex_index] = px[min(h - 1, max(0, int(v * h))), min(w - 1, max(0, int(u * w))), :3]
    return col


def skin(points, col, region):
    picks = [col[i] for i, p in enumerate(points) if region(p) and col[i][0] > col[i][1] > col[i][2] and col[i][0] > 0.35
             and col[i][1] > 0.5 * col[i][0]]  # (skin, not a red hair: its green is over half its red)
    return np.median(np.array(picks), axis=0) if picks else None


args = sys.argv[sys.argv.index("--") + 1:]
body_path, head_path, out = args[:3]
bpy.ops.wm.read_factory_settings(use_empty=True)
for o in [o for o in imported(body_path) if o.type == "MESH" and o.parent is None]:
    bpy.data.objects.remove(o, do_unlink=True)
arm = next(o for o in bpy.data.objects if o.type == "ARMATURE")
body = next(o for o in bpy.data.objects if o.type == "MESH")
bp = [body.matrix_world @ v.co for v in body.data.vertices]
top = max(p.z for p in bp)
ring = [p for p in bp if top - 0.03 < p.z < top - 0.015]  # (just under the stump's top: its cap would read narrow)
st_c = Vector((sum(p.x for p in ring) / len(ring), sum(p.y for p in ring) / len(ring), top))
st_w = max(p.x for p in ring) - min(p.x for p in ring)
print("STUMP top %.3f centre (%.3f, %.3f) width %.3f" % (top, st_c.x, st_c.y, st_w))

# the head, in one object, its transform baked
hs = [o for o in imported(head_path) if o.type == "MESH"]
for o in hs:
    o.select_set(True)
bpy.context.view_layer.objects.active = hs[0]
if len(hs) > 1:
    bpy.ops.object.join()
head = bpy.context.view_layer.objects.active
mw = head.matrix_world.copy()
head.parent = None
head.data.transform(mw)
head.matrix_world = Matrix.Identity(4)
for o in [o for o in bpy.data.objects if o.type != "MESH" and o is not arm]:
    bpy.data.objects.remove(o, do_unlink=True)
# Landmarks on the head (texel colours of its vertices): the COLLAR (near-black, low on the head) ends where the flesh
# neck begins: that line is the seam. The FACE (skin texels above it) is the same face on every hairstyle, so its
# width sets the scale (FACE_W); hair (red over green) is never measured: long hair round the neck read as a wide neck.
_, h_px0 = texture(head)
c0 = vertex_colours(head, h_px0)
is_skin = lambda c: c[0] > 0.45 and c[0] > c[1] > c[2] and c[1] > 0.5 * c[0]
is_dark = lambda c: c.max() < 0.22
hp = [v.co.copy() for v in head.data.vertices]
lo, hi = min(p.z for p in hp), max(p.z for p in hp)
dark_z = sorted(p.z for i, p in enumerate(hp) if is_dark(c0[i]) and p.z < lo + 0.4 * (hi - lo))
nz = dark_z[int(len(dark_z) * 0.95)] if dark_z else lo
skin_pts = [p for i, p in enumerate(hp) if is_skin(c0[i]) and p.z > nz + 0.06 * (hi - lo)]
xs = sorted(p.x for p in skin_pts)
face_w = xs[int(len(xs) * 0.98)] - xs[int(len(xs) * 0.02)]
neck = [p for i, p in enumerate(hp) if is_skin(c0[i]) and nz < p.z < nz + 0.04 * (hi - lo)] or skin_pts
nc = Vector((sum(p.x for p in neck) / len(neck), sum(p.y for p in neck) / len(neck), nz))
k = FACE_W / face_w
print("SEAM z %.3f  FACE width %.4f -> scale %.3f" % (nz, face_w, k))
# cut the collar (everything below the neck slice), then scale and place the neck on the stump
bm = bmesh.new()
bm.from_mesh(head.data)
bmesh.ops.delete(bm, geom=[v for v in bm.verts if v.co.z < nz], context="VERTS")
bm.to_mesh(head.data)
bm.free()
head.data.transform(Matrix.Translation(Vector((st_c.x, st_c.y, top - SINK))) @ Matrix.Scale(k, 4) @ Matrix.Translation(-nc))
print("HEAD top at %.3f" % max((v.co.z for v in head.data.vertices)))

# skin: the body's arms to the head's face
b_img, b_px = texture(body)
h_img, h_px = texture(head)
b_col, h_col = vertex_colours(body, b_px), vertex_colours(head, h_px)
S = 0.944 / 0.593
b_skin = skin(bp, b_col, lambda p: abs(p.x) > 0.15 * S and 0.47 * S < p.z < 0.66 * S)
hp2 = [v.co for v in head.data.vertices]
ht = max(p.z for p in hp2) - top  # (the face: the head's front, a quarter to a half of the way up from the stump)
h_skin = skin(hp2, h_col, lambda p: abs(p.x - st_c.x) < 0.045 * S and top + 0.25 * ht < p.z < top + 0.5 * ht and p.y < st_c.y - 0.02 * S)
print("SKIN body", b_skin, "head", h_skin)
if b_skin is not None and h_skin is not None:
    d = np.linalg.norm(b_px[:, :, :3] - b_skin, axis=2)
    m = d < SKIN_TOL
    b_px[:, :, :3][m] = np.clip(b_px[:, :, :3][m] + (h_skin - b_skin), 0, 1)
    b_img.pixels.foreach_set(b_px.ravel())
    b_img.update()
    b_img.pack()

# the head on the Head bone
g = head.vertex_groups.new(name="Head")
g.add(list(range(len(head.data.vertices))), 1.0, "REPLACE")
head.parent = arm
md = head.modifiers.new("Armature", "ARMATURE")
md.object = arm
for o in bpy.data.objects:
    o.select_set(o in (arm, body, head))
bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", export_animations=False, use_selection=True)
print("saved", out)
