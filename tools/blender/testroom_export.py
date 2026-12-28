"""The test room (tools/blender/assets/testroom.blend, built by testroom.py) exported for Godot: everything but the
camera and lights (the game lights it: scenes/testroom.tscn), the door leaves as their own nodes (door_L / door_R,
slid by the game), the beacon domes as their own. Also prints the seats and footprints the game needs.

  blender -b tools/blender/assets/testroom.blend --python tools/blender/testroom_export.py

Out: assets/lounge/testroom/testroom.glb.
"""
import os
import bpy
from mathutils import Vector

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
OUT = os.path.join(ROOT, "assets", "lounge", "testroom", "testroom.glb")
sc = bpy.context.scene
sc.frame_set(1)
for o in list(bpy.data.objects):
    if o.type in ("LIGHT", "CAMERA"):
        bpy.data.objects.remove(o)
for o in bpy.data.objects:
    if o.animation_data:
        o.animation_data_clear()
# name the beacon domes (the cylinders with the beacon material) and their bases
k = 0
for o in bpy.data.objects:
    if o.type == "MESH" and o.data.materials and o.data.materials[0] and o.data.materials[0].name.startswith("beacon"):
        o.name = "beacon_%d" % k
        k += 1


def footprint(name):
    o = bpy.data.objects.get(name)
    if o is None:
        return None
    bb = [o.matrix_world @ Vector(c) for c in o.bound_box]
    return (min(v.x for v in bb), max(v.x for v in bb), min(v.y for v in bb), max(v.y for v in bb), max(v.z for v in bb))


for n in ("testroom-sofa", "testroom-table", "testroom-terminal", "testroom-plant", "testroom-plant.001"):
    print("FOOT", n, footprint(n))
# the sofa's seat height: the highest vertex near the front of its middle cushion
so = bpy.data.objects["testroom-sofa"]
mw = so.matrix_world
vs = [mw @ v.co for v in so.data.vertices]
x0, x1, y0, y1, _ = footprint("testroom-sofa")
cx = (x0 + x1) / 2
front = [v for v in vs if abs(v.x - cx) < 0.25 and v.y < y0 + (y1 - y0) * 0.45]
print("SEAT", "height %.3f" % max(v.z for v in front), "front y %.3f back y %.3f" % (y0, y1))
os.makedirs(os.path.dirname(OUT), exist_ok=True)
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", export_yup=True, export_animations=False, export_lights=False,
                          export_cameras=False, export_image_format="AUTO")
print("EXPORTED", OUT)
