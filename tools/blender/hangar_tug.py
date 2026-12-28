"""Hangar Four's floor tug (the Developer 2026-11-09: "the little blocky vehicle in the hangar"): Meshy's model of GPT's
concept (docs/gpt/images/hangar-tow-tractor-concept-*.png), cleaned for the game.

  blender -b --python tools/blender/hangar_tug.py -- models-inbox/hangar-tow-tractor-v2.glb assets/props/hangar_tug.glb

Scaled to 3 m long, its wheels on y 0, centred, the front towards -z (the base kit's "origin on the ground, facing -z");
decimated to TARGET triangles; its texture cut to 1024 px.
"""
import sys

import bpy
from mathutils import Matrix, Vector

TARGET = 3000
LENGTH = 3.0
# Meshy's nose direction in Blender's frame, turned round to the game's -z (Blender +y after the exporter).
YAW_DEG = -90.0

src, dst = sys.argv[sys.argv.index("--") + 1:][:2]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=src)
o = [x for x in bpy.context.scene.objects if x.type == "MESH"][0]
for x in list(bpy.context.scene.objects):
    if x is not o:
        bpy.data.objects.remove(x)
bpy.context.view_layer.objects.active = o
o.select_set(True)
o.parent = None
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)

v = [p.co for p in o.data.vertices]
lo = Vector((min(p.x for p in v), min(p.y for p in v), min(p.z for p in v)))
hi = Vector((max(p.x for p in v), max(p.y for p in v), max(p.z for p in v)))
size = hi - lo
print("TUG raw", len(o.data.polygons), "faces, size", size)
k = LENGTH / max(size.x, size.y)
c = (lo + hi) * 0.5
o.data.transform(Matrix.Rotation(YAW_DEG * 3.14159265 / 180.0, 4, "Z") @ Matrix.Scale(k, 4) @ Matrix.Translation(Vector((-c.x, -c.y, -lo.z))))
o.data.update()

m = o.modifiers.new("dec", "DECIMATE")
m.ratio = min(1.0, TARGET / max(1, sum(len(p.vertices) - 2 for p in o.data.polygons)))
bpy.ops.object.modifier_apply(modifier=m.name)
o.name = "hangar_tug"
print("TUG out", sum(len(p.vertices) - 2 for p in o.data.polygons), "tris")

for im in bpy.data.images:
    if im.size[0] > 1024:
        im.scale(1024, 1024)

bpy.ops.export_scene.gltf(filepath=dst, export_format="GLB", use_selection=True, export_image_format="JPEG",
                          export_jpeg_quality=85, export_apply=True)
