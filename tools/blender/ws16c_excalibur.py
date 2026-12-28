"""The WS-16C assault cannon, EXcaliburK117's model (free with credit, CREDITS.txt, docs/excalibur_models.md), as the
game's "ws16c" (the Developer 2026-12-04: "use excalibur's as the ws16c, rossi's keep under different name"): his
Sketchfab .glb to a game-ready rifle asset in the frame and the material of the game's own Type 87
(tools/blender/t87_v2.py), textured as Giovanni Rossi's guns are (tools/blender/rossi_guns.py: this script borrows
its bake and its preview code). ASSETS ONLY: nothing here puts it in a loadout (WeaponMeshes is untouched).

In:  <src>/muv-luv_ws-16c_assualt_cannon_system.glb (read-only): 6 mesh parts under scaled empties, 3,240
     triangles, 4 flat materials (two greys, a black, a glowing red on the sight's front panel), the muzzle
     along Blender's +Y, Z up, 7.7 units long. <src> defaults to C:/Claude Code/Asset Packs Purchased/excalibur.
Out: assets/tsf/ws16c/ws16c.glb: one mesh "rifle", UV-mapped afresh, one material with the baked albedo and
     roughness/metal maps embedded (1024 px; Godot's import writes them out as ws16c_albedo.png / ws16c_orm.png).
     With --shots=<dir>: ws16c_side / _front34 / _rear34 .png.

His mesh is NOT reduced: every triangle as he made it (the parts joined, their transforms applied, a part whose
faces point inward turned the right way out). Frame: rifle units, Godot's axes, the barrel along -z, +y up, the
grip's top centre on GRIP (0, 0.82, -0.2); K rifle units a unit of his (about 12 units, 7.4 m long on the machine:
the size of Rossi's WS-16 beside it). Colours: the Type 87's palette by where a point lies in the side view
(REGIONS), his red sight panel and his black kept as they are.

Run: blender -b -P tools/blender/ws16c_excalibur.py -- [--src=<dir>] [--shots=recordings/rossi_guns]
     then Godot --headless --import.
"""
import bmesh
import bpy
import math
import os
import sys
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import rossi_guns as R  # noqa: E402

SRC = os.path.join(R.arg("src", "C:/Claude Code/Asset Packs Purchased/excalibur"), "muv-luv_ws-16c_assualt_cannon_system.glb")
OUT = os.path.join(R.ROOT, "assets", "tsf", "ws16c", "ws16c.glb")
K = 1.55
GRIP_SRC = (0.48, -0.24)  # the grip's top centre in his side view (y along the gun to the muzzle, z up)
## What is not "body", in his side view (y, z), the first listed wins (as rossi_guns.py's).
REGIONS = [
    ("furn", [(-2.42, -0.6), (-1.4, -0.6), (-1.4, -1.8), (-2.42, -1.6)]),  # the straight magazine in the stock
    ("furn", [(1.79, -0.62), (2.56, -0.62), (2.6, -1.1), (1.82, -1.3)]),  # the curved magazine under the front (two convex pieces)
    ("furn", [(1.82, -1.3), (2.6, -1.1), (2.74, -1.62), (1.96, -1.93)]),
    ("pad", [(0.22, -0.24), (0.76, -0.24), (0.44, -1.47), (-0.1, -1.27)]),  # the grip
    ("pad", (-3.8, -3.15, -2.1, 1.3)),  # the butt
    ("steel", (2.16, 4.2, 0.03, 0.45)),  # the upper barrel
    ("steel", (3.31, 4.2, -0.52, 0.0)),  # the big muzzle
]
## His materials kept as flat colours: the red panel on the sight's front (his 1.0, 0.003, 0.0, glowing: here the
## Type 87's lens red, not glowing), his black.
KEEP = {"material": (1.0, 0.12, 0.08), "material_2": (0.03, 0.03, 0.035)}

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=SRC)
sc = bpy.context.scene
parts = [o for o in sc.objects if o.type == "MESH"]
tris_in = 0
flipped = 0
for o in parts:
    me = o.data
    mw = o.matrix_world.copy()
    keep = me.color_attributes.new("Keep", "FLOAT_COLOR", "CORNER")
    for p in me.polygons:
        nm = me.materials[p.material_index].name if me.materials else ""
        c = KEEP.get(nm)
        for li in p.loop_indices:
            keep.data[li].color = c + (1.0,) if c else (0.0, 0.0, 0.0, 0.0)
    bm = bmesh.new()
    bm.from_mesh(me)
    bm.transform(mw)
    if mw.determinant() < 0.0:
        bmesh.ops.reverse_faces(bm, faces=bm.faces[:])
    if bm.calc_volume(signed=True) < 0.0:  # (a part with its faces pointing inward, as his mirrored TSF parts)
        bmesh.ops.reverse_faces(bm, faces=bm.faces[:])
        flipped += 1
    tris_in += sum(len(f.verts) - 2 for f in bm.faces)
    bm.to_mesh(me)
    bm.free()
    o.parent = None
    o.matrix_world.identity()
    me.materials.clear()
for o in sc.objects:
    o.select_set(o in parts)
bpy.context.view_layer.objects.active = parts[0]
bpy.ops.object.join()
gun = bpy.context.view_layer.objects.active
gun.name = gun.data.name = "rifle"
for o in [x for x in sc.objects if x != gun]:
    bpy.data.objects.remove(o)
gy, gz = GRIP_SRC
for v in gun.data.vertices:
    c = v.co
    v.co = Vector((c.x * K + R.GRIP.x, (c.y - gy) * K - R.GRIP.z, (c.z - gz) * K + R.GRIP.y))
gun.data.update()
R.shade(gun)
bpy.ops.object.mode_set(mode="EDIT")
bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.uv.smart_project(angle_limit=math.radians(60.0), island_margin=0.008, scale_to_bounds=False)
bpy.ops.object.mode_set(mode="OBJECT")
while len(gun.data.uv_layers) > 1:  # (his own UV layers: only the new unwrap goes out)
    gun.data.uv_layers.remove(next(l for l in gun.data.uv_layers if not l.active))
R.bake(gun, "ws16c", R.frame_regions(REGIONS, gy, gz, K))
os.makedirs(os.path.dirname(OUT), exist_ok=True)
for o in sc.objects:
    o.select_set(o == gun)
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", use_selection=True, export_apply=True, export_normals=True,
                          export_materials="EXPORT", export_image_format="AUTO")
tris_out = sum(len(p.vertices) - 2 for p in gun.data.polygons)
cs = [v.co for v in gun.data.vertices]
lo = Vector((min(c.x for c in cs), min(c.y for c in cs), min(c.z for c in cs)))
hi = Vector((max(c.x for c in cs), max(c.y for c in cs), max(c.z for c in cs)))
tip = [c for c in cs if c.y > hi.y - 0.01]
mz = sum(tip, Vector()) / len(tip)
print("WS16C (WS-16C ASSAULT CANNON, EXcaliburK117): %s" % OUT)
print("WS16C triangles: his %d, out %d (not reduced); parts turned the right way out: %d" % (tris_in, tris_out, flipped))
print("WS16C size (Godot axes, rifle units): x %.2f..%.2f, y %.2f..%.2f, z %.2f..%.2f (%.2f long, %.1f m on the machine)"
      % (lo.x, hi.x, lo.z, hi.z, -hi.y, -lo.y, hi.y - lo.y, (hi.y - lo.y) * 0.62))
print("WS16C foremost muzzle: Vector3(%.2f, %.2f, %.2f)" % (mz.x, mz.z, -mz.y))
if R.SHOTS:
    os.makedirs(R.SHOTS, exist_ok=True)
    sun, cam, txt = R.stage()
    target = Vector((0.0, (lo.y + hi.y) * 0.5, (lo.z + hi.z) * 0.5))
    for view in ("side", "front34", "rear34"):
        R.shot(sun, cam, txt, target, view, os.path.join(R.SHOTS, "ws16c_%s.png" % view))
    print("WS16C SHOTS: %s" % R.SHOTS)
