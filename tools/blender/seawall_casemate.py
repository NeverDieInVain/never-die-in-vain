"""THE SEAWALL's bluff casemates (the Developer 2026-11-03: "the mountains either side ... gun emplacements and fortifications
etc D day style"): a heavy concrete gun casemate at TSF scale, the army's own guns (scripts/defences.gd) are infantry
scale and vanish on the bluffs. A squat bunker 26 x 20 m, 9 m high, its front (Godot -z, Blender +y) chamfered with a wide
embrasure and a long barrel out of it, a thick overhanging roof slab, side wing walls, a rear door. Flat concrete
colours (the town's look). Origin: the ground at its centre; it's sunk 2 m (sits into a slope).

    blender -b -P tools/blender/seawall_casemate.py

Writes assets/seawall/casemate.glb. scripts/seawall_site.gd sets one on each fortification position of the zone's
"defences" (bigger guns: bigger scale).
"""
import bpy
import bmesh
import os

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, "assets", "seawall", "casemate.glb")
bpy.ops.wm.read_factory_settings(use_empty=True)
mats = {}


def mat(name, rgb, rough=0.95):
    if name not in mats:
        m = bpy.data.materials.new(name)
        m.use_nodes = True
        b = m.node_tree.nodes["Principled BSDF"]
        b.inputs["Base Color"].default_value = (*rgb, 1.0)
        b.inputs["Roughness"].default_value = rough
        mats[name] = m
    return mats[name]


def box(name, lo, hi, m, front_in=0.0):
    """An axis box lo..hi (Blender coords); front_in > 0 pulls the top front (+y) edge back (a chamfered face)."""
    bm = bmesh.new()
    (x0, y0, z0), (x1, y1, z1) = lo, hi
    v = [bm.verts.new(p) for p in [(x0, y0, z0), (x1, y0, z0), (x1, y1, z0), (x0, y1, z0),
                                   (x0, y0, z1), (x1, y0, z1), (x1, y1 - front_in, z1), (x0, y1 - front_in, z1)]]
    for f in [(0, 1, 2, 3), (4, 7, 6, 5), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)]:
        bm.faces.new([v[i] for i in f])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    me.materials.append(m)
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)


def cyl(name, r, length, at, m):
    bpy.ops.mesh.primitive_cylinder_add(vertices=10, radius=r, depth=length, location=at, rotation=(1.5708, 0, 0))
    ob = bpy.context.active_object
    ob.name = name
    ob.data.materials.append(m)


conc = mat("concrete", (0.50, 0.49, 0.46))
dark = mat("shadow", (0.08, 0.08, 0.08))
steel = mat("gun", (0.22, 0.24, 0.22), 0.6)
# The body: sunk 2 m, the front chamfered back 4 m at the top.
box("body", (-13, -10, -2), (13, 10, 7.5), conc, front_in=4.0)
# The roof slab, overhanging the front.
box("roof", (-14.5, -11, 7.5), (14.5, 8.5, 9.0), conc)
# The embrasure: a dark slot in the face, and the wing walls either side of it.
box("slot", (-5.5, 7.6, 2.0), (5.5, 8.6, 5.2), dark)
for sx in (-1, 1):
    box("wing_%d" % sx, (sx * 13 - (1.2 if sx > 0 else 0), 6, -2), (sx * 13 + (0 if sx > 0 else 1.2), 14, 4.5), conc)
# The gun: a long barrel out of the slot, its mantlet.
box("mantlet", (-2.2, 7.0, 2.4), (2.2, 9.0, 4.8), steel)
cyl("barrel", 0.55, 14.0, (0, 15.5, 3.6), steel)
# The rear door.
box("door", (-2.5, -10.6, -2), (2.5, -9.9, 2.6), dark)
for ob in bpy.context.scene.collection.objects:
    for p in ob.data.polygons:
        p.use_smooth = False
os.makedirs(os.path.dirname(OUT), exist_ok=True)
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", export_apply=True)
print("wrote", OUT)
