"""The COMMISSARY's pictures of the clothing (2026-12-17): each data/wardrobe.json item's model on the store's grey, 128 x 128.
  blender -b --python tools/blender/wardrobe_thumbs.py [-- id ...]      (no ids = all)
Writes assets/wardrobe/thumbs/<id>.png. Headless (Cycles on the CPU: no window).
"""
import json, math, os, sys
import bpy
from mathutils import Vector

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
ids = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
items = json.load(open(os.path.join(ROOT, "data", "wardrobe.json"), encoding="utf-8"))["items"]
out = os.path.join(ROOT, "assets", "wardrobe", "thumbs")
os.makedirs(out, exist_ok=True)

for it in items:
    if ids and it["id"] not in ids:
        continue
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"
    sc.cycles.samples = 64
    sc.render.resolution_x = sc.render.resolution_y = 128
    sc.view_settings.view_transform = "Standard"
    bpy.ops.import_scene.gltf(filepath=os.path.join(ROOT, it["model"].replace("res://", "")))
    pts = [o.matrix_world @ Vector(c) for o in sc.objects if o.type == "MESH" for c in o.bound_box]
    lo = Vector([min(p[i] for p in pts) for i in range(3)])
    hi = Vector([max(p[i] for p in pts) for i in range(3)])
    mid, size = (lo + hi) / 2, (hi - lo).length
    w = bpy.data.worlds.new("w")
    sc.world = w
    w.use_nodes = True
    w.node_tree.nodes["Background"].inputs[0].default_value = (0.62, 0.64, 0.66, 1)
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
    sun.data.energy = 2.2
    sun.rotation_euler = (math.radians(40), math.radians(-20), math.radians(-25))
    sc.collection.objects.link(sun)
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    cam.data.type = "ORTHO"
    cam.data.clip_start, cam.data.clip_end = size * 0.01, size * 20
    # from the front (glTF's +Z = Blender's -Y), a little to the side and above
    yaw, up = math.radians(24), math.radians(22 if it["slot"] == "head" else 10)
    d = Vector((math.sin(yaw) * math.cos(up), -math.cos(yaw) * math.cos(up), math.sin(up)))
    cam.location = mid + d * size * 3
    cam.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()
    sc.collection.objects.link(cam)
    sc.camera = cam
    bpy.context.view_layer.update()
    inv = cam.matrix_world.inverted()
    vs = [inv @ (o.matrix_world @ v.co) for o in sc.objects if o.type == "MESH" for v in o.data.vertices]
    x0, x1 = min(v.x for v in vs), max(v.x for v in vs)
    y0, y1 = min(v.y for v in vs), max(v.y for v in vs)
    cam.location = cam.matrix_world @ Vector(((x0 + x1) / 2, (y0 + y1) / 2, 0))
    cam.data.ortho_scale = max(x1 - x0, y1 - y0) * 1.12
    sc.render.filepath = os.path.join(out, it["id"] + ".png")
    sc.render.image_settings.file_format = "PNG"
    sc.render.image_settings.color_mode = "RGB"
    bpy.ops.render.render(write_still=True)
    print("THUMB", it["id"], "%.3f" % size)
