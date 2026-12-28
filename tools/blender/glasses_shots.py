"""SHOTS OF A PAIR on the reference head for checking (GPT's fidelity check, the Developer 2026-11-04: "get GPT to check
it from mulitple angles to fidelity, does it line up ok"): front, three-quarter, side, top, in colour (EEVEE).

    blender -b -P tools/blender/glasses_shots.py -- <id> <out.png>
"""
import os
import sys

import bpy
from mathutils import Vector

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
gid, out = sys.argv[sys.argv.index("--") + 1:][:2]
bpy.ops.wm.open_mainfile(filepath=os.path.join(ROOT, "assets", "wardrobe", "eyes", "src", "glasses_%s.blend" % gid))
sc = bpy.context.scene
sc.render.engine = "BLENDER_EEVEE"
sc.render.resolution_x = sc.render.resolution_y = 480
sc.render.film_transparent = False
w = sc.world or bpy.data.worlds.new("w")
sc.world = w
w.use_nodes = True
w.node_tree.nodes["Background"].inputs["Color"].default_value = (0.35, 0.35, 0.37, 1)
w.node_tree.nodes["Background"].inputs["Strength"].default_value = 1.2
sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
sun.data.energy = 3.0
sun.rotation_euler = (0.6, 0.2, 0.4)
sc.collection.objects.link(sun)
cam = bpy.data.objects.new("c", bpy.data.cameras.new("c"))
sc.collection.objects.link(cam)
sc.camera = cam
cam.data.type = "ORTHO"
cam.data.ortho_scale = 0.34
t = Vector((0, 0.0, 1.6))
shots = []
for v, d in [("front", Vector((0, -1, 0))), ("q", Vector((0.7, -0.7, 0.1))), ("side", Vector((1, 0, 0))), ("top", Vector((0, -0.35, 1)))]:
    cam.location = t + d.normalized() * 3
    cam.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()
    sc.render.filepath = os.path.join(os.path.dirname(out), "_%s_%s.png" % (gid, v))
    bpy.ops.render.render(write_still=True)
    shots.append(sc.render.filepath)
print("SHOTS", shots)
