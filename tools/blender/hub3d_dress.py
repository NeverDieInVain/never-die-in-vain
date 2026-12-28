"""New props for a lounge room, modelled in Blender and rendered from the room's game camera (tools/hub3d/dress.py
drives this; docs/hub3d_room_pipeline.md "Dressing a room").

In : the room's camera.json (+ room3d.json near/far), <room>/src/dress/placements.json (written by dress.py: each
     new prop's model, world foot point (Godot axes), turn, params), the room's models module
     (tools/hub3d/rooms/<room>_dress_models.py or the dress config's "models": MODELS = {name: build(params) -> [parts]},
     built with tools/blender/dresslib.py round the origin, standing on Z = 0, facing south (-Y))
Out: <room>/src/dress/clay.png          RGBA, the new props alone, flat-lit clay (workbench) from the painting camera
     <room>/src/dress/clay_tris.json    each prop's triangles in world space (Godot axes) - dress.py rasterizes them
                                        for depth against the room
     <room>/src/dress/new_solids.json   each prop's oriented bounding box (8 corners, Godot axes, bottom then top:
                                        NW NE SE SW in its own turned frame) - its layout solid
     <room>/src/dress/dress.blend       the models, placed (Blender is authoritative: edit them here or in the module)

Axes: Godot (X east, Y up, Z south) <-> Blender (X, -Z, Y), as in hub3d_build.py.
Run: HUB3D_ROOM=<room> blender -b --python tools/blender/hub3d_dress.py
"""
import json
import math
import os
import runpy
import sys

import bpy
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, HERE)
ROOM = os.environ.get("HUB3D_ROOM", "hub")
CFG = json.load(open(os.path.join(ROOT, "tools", "hub3d", "rooms", ROOM + ".json")))
D = os.path.join(ROOT, CFG["out"])
DD = os.path.join(D, "src", "dress")
cam = json.load(open(os.path.join(D, "camera.json")))
meta_p = os.path.join(D, "room3d.json")
meta = json.load(open(meta_p)) if os.path.exists(meta_p) else {}
place = json.load(open(os.path.join(DD, "placements.json")))

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.preferences.filepaths.save_version = 0
scene = bpy.context.scene
import dresslib  # noqa: E402  (after the factory reset: its materials live in this file)

MODELS = runpy.run_path(os.path.join(ROOT, "tools", "hub3d", place["models"]))["MODELS"]


def bl(p):
    return Vector((p[0], -p[2], p[1]))


def gd(v):
    return [v.x, v.z, -v.y]


out_tris, out_solids = {}, {}
for it in place["items"]:
    parts = MODELS[it["model"]](it.get("params", {}))
    ob = dresslib.group("dress_" + it["name"], parts)
    # its own frame: the foot point, turned about the vertical (positive = counter-clockwise seen from above)
    # (the painted rooms draw furniture bigger than life: the dress config's "scale" sizes the model to them)
    ob.matrix_world = (Matrix.Translation(bl(it["foot"])) @ Matrix.Rotation(math.radians(it.get("rot", 0.0)), 4, "Z")
                       @ Matrix.Scale(float(it.get("scale", 1.0)), 4))
    ob["dress"] = it["name"]
    bpy.context.view_layer.update()
    me = ob.data
    me.calc_loop_triangles()
    mw = ob.matrix_world
    V = [mw @ v.co for v in me.vertices]
    out_tris[it["name"]] = [[gd(V[i]) for i in lt.vertices] for lt in me.loop_triangles]
    lo = Vector((min(v.co.x for v in me.vertices), min(v.co.y for v in me.vertices), min(v.co.z for v in me.vertices)))
    hi = Vector((max(v.co.x for v in me.vertices), max(v.co.y for v in me.vertices), max(v.co.z for v in me.vertices)))
    lo.z = min(lo.z, 0.0) if not it.get("wall") else lo.z
    # Godot corner order: bottom NW (x0, z0=north) NE SE SW, then top; north is Blender +Y
    cs = []
    for zz in (lo.z, hi.z):
        for xx, yy in ((lo.x, hi.y), (hi.x, hi.y), (hi.x, lo.y), (lo.x, lo.y)):
            cs.append(gd(mw @ Vector((xx, yy, zz))))
    out_solids[it["name"]] = cs

# ------------------------------------------------------------------ the painting's camera (as hub3d_build.py)
W, Hh = cam["image"]
cd = bpy.data.cameras.new("hub_painting_camera")
cd.sensor_fit = "HORIZONTAL"
cd.sensor_width = 36.0
cd.lens = cam["f"] * 36.0 / W
cd.shift_x = (W / 2 - cam["cx"]) / W
cd.shift_y = -(Hh / 2 - cam["cy"]) / W
cd.clip_start = max(0.01, float(meta.get("near", cam.get("near", 100.0))) * 0.9)
cd.clip_end = float(meta.get("far", cam.get("far", 1000.0))) * 1.1
co = bpy.data.objects.new("hub_painting_camera", cd)
co.location = bl(cam["C"])
co.rotation_euler = (math.radians(90), 0, 0)
scene.collection.objects.link(co)
scene.camera = co
scene.render.resolution_x, scene.render.resolution_y = W, Hh
scene.render.resolution_percentage = 100
scene.render.film_transparent = True
scene.render.engine = "BLENDER_WORKBENCH"
sh = scene.display.shading
sh.light = "STUDIO"
sh.color_type = "MATERIAL"
sh.show_shadows = True
sh.shadow_intensity = 0.35
sh.show_cavity = True
sh.cavity_type = "WORLD"
sh.show_object_outline = False
scene.display.light_direction = (-0.45, -0.35, 0.82)  # (the rooms' light: from above, a little from the south-west)
scene.view_settings.view_transform = "Standard"
scene.render.filepath = os.path.join(DD, "clay.png")
scene.render.image_settings.file_format = "PNG"
scene.render.image_settings.color_mode = "RGBA"
bpy.ops.render.render(write_still=True)

json.dump(out_tris, open(os.path.join(DD, "clay_tris.json"), "w"))
json.dump(out_solids, open(os.path.join(DD, "new_solids.json"), "w"), indent=1)
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(DD, "dress.blend"))
print("dress: %d props rendered" % len(out_tris))
