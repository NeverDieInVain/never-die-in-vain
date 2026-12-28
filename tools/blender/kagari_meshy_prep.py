"""The Meshy comparison pass of Kagari (models-inbox/kagari-sheet-v1.glb, from the tall sheet) prepared for the iso test:
scaled to 1.10 m like the hand-built one, feet on the origin, centred, facing -Y. Not decimated (the face stays as Meshy
made it); its ~20k triangles are fine for a side-by-side test, not for the game.

  blender -b -P tools/blender/kagari_meshy_prep.py [-- <src .glb/.fbx> <out .glb>]
Writes assets/pilots/kagari/kagari_meshy.glb (or <out>). The Developer's own Meshy Kagari ("Crimson Sentinel", 2026-10-26,
~595k tris, as made, no cleanup: just to see it in the iso room):
  -- models-inbox/kagari3dmodel/Meshy_AI_Crimson_Sentinel_20261026_texture_fbx/Meshy_AI_Crimson_Sentinel_20261026_texture.fbx assets/pilots/kagari/kagari_crimson.glb
"""
import sys
import os

import bpy
from mathutils import Vector

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
SRC = os.path.join(ROOT, "models-inbox", "kagari-sheet-v1.glb")
OUT = os.path.join(ROOT, "assets", "pilots", "kagari", "kagari_meshy.glb")
HEIGHT = 1.10

_a = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
if len(_a) >= 2:
	SRC, OUT = os.path.join(ROOT, _a[0]), os.path.join(ROOT, _a[1])
SPAN = None
if len(_a) >= 3:  # (a headless body: its own height, the top of its neck stump, e.g. 0.88; or span=<m>: see below)
	if _a[2].startswith("span="):
		SPAN = float(_a[2][5:])
	else:
		HEIGHT = float(_a[2])
bpy.ops.wm.read_factory_settings(use_empty=True)
if SRC.lower().endswith(".fbx"):
	bpy.ops.import_scene.fbx(filepath=SRC)
else:
	bpy.ops.import_scene.gltf(filepath=SRC)
meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
pts = [o.matrix_world @ Vector(c) for o in meshes for c in o.bound_box]
lo = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
hi = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
# span=<m>: scaled by the A-pose's hand-to-hand width instead of the height (a hairstyle changes the height, a cowlick or
# a bun on top, never the arm span; a pilot sheet off the master has Kagari's span: 0.4129 m at her 1.10 m)
k = SPAN / (hi.x - lo.x) if SPAN else HEIGHT / (hi.z - lo.z)
root = bpy.data.objects.new("KagariMeshy", None)
bpy.context.collection.objects.link(root)
for o in bpy.context.scene.objects:
	if o.parent is None and o != root:
		o.parent = root
root.scale = (k, k, k)
root.location = (-(lo.x + hi.x) / 2 * k, -(lo.y + hi.y) / 2 * k, -lo.z * k)
print("MESHY tris:", sum(sum(len(p.vertices) - 2 for p in o.data.polygons) for o in meshes), "scale", k)
bpy.ops.export_scene.gltf(filepath=OUT, export_apply=True)
