"""Grappler v5 cycle preview clips: renders named cycles (actions G_<name>) from a blend written by
`grappler_v5.py -- actions` (V5_ACTIONS_OUT), one PNG per frame per view, for ffmpeg to join.

  blender -b <blend> --python tools/blender/grappler_v5_clip.py -- <out_dir> <cycle>[,<cycle>...] [--tsf=<dist>]

--tsf=<d>: a plain grey stand-in TSF (6 x 4 x 18 m) d m in front of the Grappler's middle (the pounce / wrestle).
Views: three-quarter front (q), side (s). Workbench, studio light, the albedo if it's on the material.
"""
import math
import os
import sys

import bpy
from mathutils import Vector

argv = sys.argv[sys.argv.index("--") + 1:]
out = argv[0]
names = argv[1].split(",")
tsf = None
for a in argv[2:]:
    if a.startswith("--tsf="):
        tsf = float(a[6:])
os.makedirs(out, exist_ok=True)

arm = next(o for o in bpy.data.objects if o.type == 'ARMATURE')
sc = bpy.context.scene
sc.render.engine = 'BLENDER_WORKBENCH'
sc.display.shading.light = 'STUDIO'
sc.display.shading.color_type = 'TEXTURE'
sc.display.shading.show_shadows = True
sc.render.resolution_x, sc.render.resolution_y = 640, 480
sc.render.film_transparent = False
sc.world = sc.world or bpy.data.worlds.new("w")

# ground
bpy.ops.mesh.primitive_plane_add(size=200, location=(0, 0, 0))
gp = bpy.context.active_object
gm = bpy.data.materials.new("ground")
gm.diffuse_color = (0.35, 0.33, 0.28, 1)
gp.data.materials.append(gm)
if tsf is not None:
    # (forward is -Y: grappler_v3 foot_at's dz < 0 reaches forward)
    bpy.ops.mesh.primitive_cube_add(size=1, location=(0, -tsf, 9.0))
    b = bpy.context.active_object
    b.scale = (6.0, 4.0, 18.0)
    bm = bpy.data.materials.new("tsf")
    bm.diffuse_color = (0.55, 0.6, 0.65, 1)
    b.data.materials.append(bm)

cam_d = bpy.data.cameras.new("cam")
cam_d.lens = 35
cam = bpy.data.objects.new("cam", cam_d)
sc.collection.objects.link(cam)
sc.camera = cam
VIEWS = {"q": Vector((-38.0, -42.0, 16.0)), "s": Vector((-55.0, -8.0, 10.0))}
aim = Vector((0.0, -6.0 if tsf else 0.0, 7.0))

for name in names:
    act = bpy.data.actions.get("G_" + name)
    if act is None:
        print("CLIP no action G_" + name)
        continue
    ad = arm.animation_data or arm.animation_data_create()
    ad.action = act
    if getattr(act, "slots", None) and len(act.slots) > 0 and hasattr(ad, "action_slot"):
        ad.action_slot = act.slots[0]
    f0, f1 = int(act.frame_range[0]), int(act.frame_range[1])
    for vn, vp in VIEWS.items():
        cam.location = vp
        cam.rotation_euler = (aim - vp).to_track_quat('-Z', 'Y').to_euler()
        for f in range(f0, f1 + 1):
            sc.frame_set(f)
            sc.render.filepath = os.path.join(out, "%s_%s_%03d.png" % (name, vn, f - f0))
            bpy.ops.render.render(write_still=True)
    print("CLIP %s frames %d-%d" % (name, f0, f1))
