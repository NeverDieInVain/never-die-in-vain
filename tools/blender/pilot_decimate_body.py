"""A full-detail Meshy pilot (the web app's un-remeshed export, ~1M triangles) cut down to a game budget with the head
kept denser than the body (2026-11-02, the Developer: "you need to downtriangle just the body, I was struggling to do
the whole model at once"). One mesh, so no seam opens at the neck: a vertex group marks the head (above the chin line,
eased over 3 cm below it), and a weighted collapse thins the body to its budget while the head keeps more; the head's
own budget is reached by a second, gentler pass over all of it. Optionally scaled first so her chin sits at a set height
in the 1.10 m frame (a tall bun made kagari_meshy_prep fit hair and all into 1.10 m, so her body came out short).

    blender -b -P tools/blender/pilot_decimate_body.py -- <prepped.glb> <out.glb> <body tris> <head tris>
        [chin_z of this figure in the 1.10 m frame] [chin_z to scale it to]
"""
import sys
import bmesh
import bpy
from mathutils import Matrix

a = sys.argv[sys.argv.index("--") + 1:]
src, out, body_t, head_t = a[0], a[1], int(a[2]), int(a[3])
chin = float(a[4]) if len(a) > 4 else 0.875
chin_to = float(a[5]) if len(a) > 5 else chin
EASE = 0.03  # m below the chin line over which the head's protection fades out

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=src)
ob = next(o for o in bpy.data.objects if o.type == "MESH")
ob.data.transform(ob.matrix_world)
ob.matrix_world = Matrix.Identity(4)
k = chin_to / chin
if abs(k - 1) > 1e-4:
    ob.data.transform(Matrix.Scale(k, 4))  # (feet on the origin, so it scales up from the floor)
    print("SCALED x%.4f: chin %.3f -> %.3f" % (k, chin, chin_to))
chin = chin_to
bpy.context.view_layer.objects.active = ob
ob.select_set(True)

# weld the export's split vertices first (UV seams stay: only exact duplicates go), so the collapse sees one surface
bm = bmesh.new()
bm.from_mesh(ob.data)
bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-6)
bm.to_mesh(ob.data)
bm.free()


def count():
    me = ob.data
    h = sum(len(p.vertices) - 2 for p in me.polygons if p.center.z > chin)
    t = sum(len(p.vertices) - 2 for p in me.polygons)
    return h, t - h


def mark(name, lo):
    """Weight 1 above the chin, easing to 0 by EASE below it (lo: the weight the body keeps)."""
    g = ob.vertex_groups.get(name) or ob.vertex_groups.new(name=name)
    for v in ob.data.vertices:
        f = min(1.0, max(0.0, (v.co.z - (chin - EASE)) / EASE))
        g.add([v.index], lo + (1 - lo) * f, "REPLACE")
    return g


def collapse(ratio, group=None, invert=False):
    md = ob.modifiers.new("dec", "DECIMATE")
    md.decimate_type = "COLLAPSE"
    md.ratio = ratio
    md.use_collapse_triangulate = True
    if group:
        md.vertex_group = group
        md.invert_vertex_group = invert
        md.vertex_group_factor = 1.0
    bpy.ops.object.modifier_apply(modifier="dec")


h, b = count()
print("START head %d body %d" % (h, b))
# 1. the body: a collapse that leaves the head be (the group marks the body; the head is weighted out of it)
for _ in range(6):
    h, b = count()
    if b <= body_t * 1.05:
        break
    mark("head", 0.0)
    collapse((body_t + h) / (h + b), "head", invert=True)  # (the ratio is of the whole mesh; the head is kept)
    h2, b2 = count()
    print("  body pass: head %d -> %d, body %d -> %d" % (h, h2, b, b2))
# 2. the head: an even collapse of the head alone
for _ in range(6):
    h, b = count()
    if h <= head_t * 1.05:
        break
    mark("head", 0.0)
    collapse((head_t + b) / (h + b), "head", invert=False)
    h2, b2 = count()
    print("  head pass: head %d -> %d, body %d -> %d" % (h, h2, b, b2))
h, b = count()
print("END head %d body %d total %d" % (h, b, h + b))
for g in list(ob.vertex_groups):
    ob.vertex_groups.remove(g)
bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", use_selection=True)
print("saved", out)
