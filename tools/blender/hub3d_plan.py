"""A floorplan option's clay blockout rendered from a room's game camera (tools/hub3d/plans.py drives this).

In : the json named by PLAN_JSON: {"camera": camera.json content, "near", "far", "solids": [{"name", "corners": 8 corners
     (Godot axes; bottom NW NE SE SW then top), "col": [r, g, b], "cut": bool (other solids flagged "hole" are cut out
     of it)}], "holes": [{"corners"}], "out": png path, "blend": .blend path}
Out: the clay render (RGBA, workbench, flat-lit like the dressing clay) and the .blend (Blender is authoritative).
Run: PLAN_JSON=<json> blender -b --python tools/blender/hub3d_plan.py
"""
import json
import math
import os

import bmesh
import bpy
from mathutils import Vector

J = json.load(open(os.environ["PLAN_JSON"]))
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
MATS = {}


def bl(p):
    return Vector((p[0], -p[2], p[1]))


def mat(col):
    k = tuple(round(c, 3) for c in col)
    if k not in MATS:
        m = bpy.data.materials.new("clay_%d" % len(MATS))
        m.diffuse_color = (k[0], k[1], k[2], 1.0)
        MATS[k] = m
    return MATS[k]


def hexa(name, cs, col=None):
    bm = bmesh.new()
    v = [bm.verts.new(bl(c)) for c in cs]
    for f in ((0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)):
        bm.faces.new([v[i] for i in f])
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    scene.collection.objects.link(ob)
    if col is not None:
        ob.data.materials.append(mat(col))
    return ob


holes = [hexa("hole_%d" % i, h["corners"]) for i, h in enumerate(J.get("holes", []))]
OBS = []
for s in J["solids"]:
    ob = hexa(s["name"], s["corners"], s.get("col", (0.6, 0.6, 0.6)))
    OBS.append((ob, s))
    if s.get("cut"):
        for h in holes:
            md = ob.modifiers.new("cut", "BOOLEAN")
            md.operation = "DIFFERENCE"
            md.object = h
            md.solver = "EXACT"
for h in holes:
    h.hide_render = True
    h.hide_viewport = True

cam = J["camera"]
W, Hh = cam["image"]
cd = bpy.data.cameras.new("hub_painting_camera")
cd.sensor_fit = "HORIZONTAL"
cd.sensor_width = 36.0
cd.lens = cam["f"] * 36.0 / W
cd.shift_x = (W / 2 - cam["cx"]) / W
cd.shift_y = -(Hh / 2 - cam["cy"]) / W
cd.clip_start = max(0.01, float(J.get("near", 1.0)) * 0.8)
cd.clip_end = float(J.get("far", 1000.0)) * 1.2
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
sh.shadow_intensity = 0.45
sh.show_cavity = True
sh.cavity_type = "WORLD"
scene.display.light_direction = (-0.45, -0.35, 0.82)
scene.view_settings.view_transform = "Standard"
scene.render.filepath = J["out"]
scene.render.image_settings.file_format = "PNG"
scene.render.image_settings.color_mode = "RGBA"
bpy.ops.render.render(write_still=True)
if J.get("id_out"):  # (each solid in its own flat colour, no AA: which solid shows at each pixel)
    for ob, s in OBS:
        m = bpy.data.materials.new("id_" + s["name"])
        c = s["idcol"]
        m.diffuse_color = (c[0], c[1], c[2], 1.0)
        ob.data.materials.clear()
        ob.data.materials.append(m)
    sh.light = "FLAT"
    sh.show_shadows = False
    sh.show_cavity = False
    scene.display.render_aa = "OFF"
    scene.render.dither_intensity = 0.0
    scene.view_settings.view_transform = "Standard"
    scene.render.filepath = J["id_out"]
    bpy.ops.render.render(write_still=True)
if J.get("blend"):
    bpy.ops.wm.save_as_mainfile(filepath=J["blend"])
print("plan rendered:", J["out"])
