"""Check renders for the base kit (tools/blender/base_kit.py -- render <dir>): each model alone, workbench (its
vertex shade and flat colours, cavity for the shape), from the front three-quarter and the back three-quarter."""
import math
import os

import bpy
from mathutils import Vector


def render(objs, out, size=(800, 560)):
    os.makedirs(out, exist_ok=True)
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_WORKBENCH"
    sc.display.shading.light = "STUDIO"
    sc.display.shading.color_type = "VERTEX"
    sc.display.shading.show_cavity = True
    sc.display.shading.show_object_outline = False
    sc.render.resolution_x, sc.render.resolution_y = size
    sc.render.film_transparent = False
    sc.world = sc.world or bpy.data.worlds.new("w")
    cam_d = bpy.data.cameras.new("cam")
    cam = bpy.data.objects.new("cam", cam_d)
    sc.collection.objects.link(cam)
    sc.camera = cam
    for ob in objs:
        if ob.name.endswith("_far") or ob.name.startswith("digit_"):
            continue
        for o in objs:
            o.hide_render = o is not ob
        bb = [ob.matrix_world @ Vector(c) for c in ob.bound_box]
        lo = Vector((min(p.x for p in bb), min(p.y for p in bb), min(p.z for p in bb)))
        hi = Vector((max(p.x for p in bb), max(p.y for p in bb), max(p.z for p in bb)))
        c = (lo + hi) / 2
        r = max((hi - lo).length / 2, 1.0)
        for tag, az in (("front", -35.0), ("back", 145.0)):
            # (Godot's front is -z = Blender +y: the camera out along Blender +y, a little to the side)
            a = math.radians(az)
            d = Vector((math.sin(a), math.cos(a), 0.45)).normalized()
            cam.location = c + d * r * 2.3
            cam.rotation_euler = (c - cam.location).to_track_quat("-Z", "Y").to_euler()
            cam_d.lens = 35
            cam_d.clip_end = 5000
            sc.render.filepath = os.path.join(out, "%s_%s.png" % (ob.name, tag))
            bpy.ops.render.render(write_still=True)
    for o in objs:
        o.hide_render = False
