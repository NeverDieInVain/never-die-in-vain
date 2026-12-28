# Meshy pilot cleanup (prototype): flat boots (the heel spike cut off and the heel opening extruded
# straight down to the ground as a block heel), the body decimated, the head and neck kept as Meshy made them.
# SUPERSEDED for the game by tools/blender/meshy_pilot.py (docs/pilot_hybrid.md). The standing rule
# (the Developer, 2026-10-13: "just remove the heel entirely, have a normal foot"): every Meshy human
# gets normal flat feet, no heel of any kind (no spike, no block): a heeled Meshy foot is replaced
# whole by a flat armoured boot (meshy_pilot.py grafts the flat-footed Meshy male's boots), never kept.
import bpy, bmesh, sys
from mathutils import Vector
a = sys.argv[sys.argv.index("--") + 1:]
src, dst, body_target, head_frac = a[0], a[1], int(a[2]), float(a[3])
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=src)
o = [o for o in bpy.context.scene.objects if o.type == 'MESH'][0]
mw = o.matrix_world
me = o.data
W = [mw @ v.co for v in me.vertices]
z0 = min(p.z for p in W); z1 = max(p.z for p in W); h = z1 - z0
spike_top = z0 + 0.05 * h
# 1. the heel spike: under the back of each boot
bm = bmesh.new(); bm.from_mesh(me)
bm.verts.ensure_lookup_table()
inv = mw.inverted()
kill = [v for v in bm.verts if (mw @ v.co).z < spike_top and (mw @ v.co).y > 0.015]
nk = len(kill)
bmesh.ops.delete(bm, geom=kill, context='VERTS')
# 2. close the openings left and drop them to the ground as block heels
edges = [e for e in bm.edges if e.is_boundary and all((mw @ v.co).z < z0 + 0.09 * h and (mw @ v.co).y > -0.02 for v in e.verts)]
res = bmesh.ops.holes_fill(bm, edges=edges, sides=0)
newf = [f for f in res["faces"] if (mw @ f.calc_center_median()).z < z0 + 0.09 * h]
ext = bmesh.ops.extrude_face_region(bm, geom=newf)
for v in [g for g in ext["geom"] if isinstance(g, bmesh.types.BMVert)]:
    p = mw @ v.co
    p.z = z0
    v.co = inv @ p
bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
bm.to_mesh(me); bm.free()
print("CLEAN heel verts cut", nk, "holes filled", len(res["faces"]), "heel faces dropped", len(newf))
# 3. decimate the body only
W = [mw @ v.co for v in me.vertices]
cut = z0 + h * head_frac
vg = o.vertex_groups.new(name="body")
vg.add([i for i, p in enumerate(W) if p.z < cut], 1.0, 'REPLACE')
me.calc_loop_triangles()
n = len(me.loop_triangles)
head = sum(1 for t in me.loop_triangles if all(W[i].z >= cut for i in t.vertices))
bpy.context.view_layer.objects.active = o
m = o.modifiers.new("dec", 'DECIMATE'); m.ratio = min(1.0, (head + body_target) / n); m.vertex_group = "body"; m.use_collapse_triangulate = True
bpy.ops.object.modifier_apply(modifier="dec")
me.calc_loop_triangles()
print("CLEAN tris", n, "->", len(me.loop_triangles), "(head + neck kept:", head, ")")
bpy.ops.export_scene.gltf(filepath=dst, export_format='GLB')
