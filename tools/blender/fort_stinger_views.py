"""Render the Fort's stinger GLB (tentacle end + stinger alone): front-on (down the axis, from the point), 3/4, side, top.
blender -b --python render_sting.py -- <glb> <out_prefix> [tip_only]"""
import math
import sys

import bpy
from mathutils import Vector

argv = sys.argv[sys.argv.index("--") + 1:]
glb, out = argv[0], argv[1]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=glb)
obs = [o for o in bpy.context.scene.objects if o.type == 'MESH']
sc = bpy.context.scene
# stats
for o in obs:
    me = o.data
    tris = sum(len(p.vertices) - 2 for p in me.polygons)
    ws = [o.matrix_world @ v.co for v in me.vertices]
    lo = Vector((min(w.x for w in ws), min(w.y for w in ws), min(w.z for w in ws)))
    hi = Vector((max(w.x for w in ws), max(w.y for w in ws), max(w.z for w in ws)))
    print("MESH", o.name, len(me.vertices), "verts", tris, "tris bbox", tuple(round(x, 2) for x in lo), tuple(round(x, 2) for x in hi))
    # cross-section widths along the length (glTF import: length along -Y? report per axis)
    L = hi - lo
    ax = max(range(3), key=lambda i: L[i])
    print("  long axis", "xyz"[ax])
    nb = 12
    a0 = lo[ax] + (L[ax]) * 0.80 if len(argv) < 3 else lo[ax]
    for b in range(nb):
        s0 = a0 + (hi[ax] - a0) * b / nb
        s1 = a0 + (hi[ax] - a0) * (b + 1) / nb
        sl = [w for w in ws if s0 <= w[ax] < s1]
        if not sl:
            continue
        o1, o2 = [i for i in range(3) if i != ax]
        print("  slice %.2f..%.2f  w%s %.2f  w%s %.2f  n%d" % (s0, s1, "xyz"[o1], max(w[o1] for w in sl) - min(w[o1] for w in sl),
                                                         "xyz"[o2], max(w[o2] for w in sl) - min(w[o2] for w in sl), len(sl)))
# frame the end of it (the last ~12 m) unless tip_only
ws = [o.matrix_world @ v.co for o in obs for v in o.data.vertices]
lo = Vector((min(w.x for w in ws), min(w.y for w in ws), min(w.z for w in ws)))
hi = Vector((max(w.x for w in ws), max(w.y for w in ws), max(w.z for w in ws)))
L = hi - lo
ax = max(range(3), key=lambda i: L[i])
# the point end: which side? (the stinger is at the far end: the narrower one is hard to know; glTF: Blender +Y -> -Z? import back -> +Y)
far = hi[ax]
near = far - 14.0 if len(argv) < 3 else lo[ax]
focus = lo.copy() * 0.5 + hi.copy() * 0.5
focus[ax] = (far + near) * 0.5
axis = Vector((0, 0, 0))
axis[ax] = 1.0
# lights / world
w = bpy.data.worlds.new("w")
sc.world = w
w.use_nodes = True
w.node_tree.nodes["Background"].inputs[0].default_value = (0.42, 0.44, 0.47, 1)
w.node_tree.nodes["Background"].inputs[1].default_value = 0.8
ld = bpy.data.lights.new("sun", 'SUN')
ld.energy = 3.5
lo_ = bpy.data.objects.new("sun", ld)
sc.collection.objects.link(lo_)
lo_.rotation_euler = (math.radians(50), math.radians(10), math.radians(30))
sc.render.engine = 'BLENDER_EEVEE' if 'BLENDER_EEVEE' in [e.identifier for e in bpy.types.RenderSettings.bl_rna.properties['engine'].enum_items] else 'BLENDER_EEVEE_NEXT'
sc.render.resolution_x = 640
sc.render.resolution_y = 640
for o in obs:
    for m in o.data.materials:
        pass
cam_d = bpy.data.cameras.new("cam")
cam_d.type = 'ORTHO'
cam_d.ortho_scale = 16.0 if len(argv) < 3 else max(L) * 1.15
cam = bpy.data.objects.new("cam", cam_d)
sc.collection.objects.link(cam)
sc.camera = cam
up = Vector((0, 0, 1)) if ax != 2 else Vector((0, 1, 0))
side = axis.cross(up).normalized()
views = {
    "front": axis,            # looking back down the axis from the point
    "q34": (axis + side + up * 0.5).normalized(),
    "side": side,
    "top": up,
}
for name, d in views.items():
    p = focus + d * 60.0
    cam.location = p
    look = (focus - p).normalized()
    cam.rotation_euler = look.to_track_quat('-Z', 'Y' if abs(look.dot(Vector((0, 0, 1)))) > 0.9 else 'Z').to_euler()
    if name == "front":
        cam_d.ortho_scale = 8.0
        cam.location = Vector(focus)
        cam.location[ax] = far + 30
    else:
        cam_d.ortho_scale = 16.0 if len(argv) < 3 else max(L) * 1.15
    sc.render.filepath = out + "_" + name + ".png"
    bpy.ops.render.render(write_still=True)
print("DONE")
