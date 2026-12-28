# Renders for the t89n round 3 sheets (docs/tsf_t89_meshy.md): a set of objects from a .blend, four views
# (front, 3/4, side, back), solid grey studio shading so the surface quality shows.
#   blender -b --python tools/blender/t89n_views.py -- FILE.blend OUT_PREFIX OBJ_SUFFIX [views] [size] [colour=object|single|vertex] [zoom=x,y,z,half]
# OBJ_SUFFIX: the objects whose names end with it (".near", ".raw", ...); views: comma list of
# front,q34,side,back,rq34 (default all four); size px (default 900).
import bpy, sys, os, math
from mathutils import Vector

a = sys.argv[sys.argv.index("--") + 1:]
bpy.ops.wm.open_mainfile(filepath=a[0])
out = os.path.abspath(a[1])
suf = a[2]
views = (a[3] if len(a) > 3 else "front,q34,side,back").split(",")
size = int(a[4]) if len(a) > 4 else 900
colour = a[5] if len(a) > 5 else "single"
zoom = [float(x) for x in a[6].split(",")] if len(a) > 6 and a[6] else None
scn = bpy.context.scene
keep = [o for o in bpy.data.objects if o.type == 'MESH' and o.name.endswith(suf)]
for o in list(bpy.data.objects):
    if o.type in ('MESH', 'ARMATURE', 'EMPTY') and o not in keep and not (o.type == 'ARMATURE' and colour == "bones"):
        o.hide_render = True
        o.hide_viewport = True
scn.render.engine = 'BLENDER_WORKBENCH'
sh = scn.display.shading
sh.light = 'STUDIO'
sh.color_type = {'object': 'OBJECT', 'single': 'SINGLE', 'vertex': 'VERTEX', 'attr': 'VERTEX', 'bones': 'VERTEX'}.get(colour, 'SINGLE')
sh.single_color = (0.62, 0.64, 0.68)
sh.show_cavity = False
sh.show_object_outline = False
sh.show_specular_highlight = True
scn.display.render_aa = '16'
scn.render.film_transparent = False
scn.world = scn.world or bpy.data.worlds.new("w")
sh.background_type = 'VIEWPORT'
sh.background_color = (0.16, 0.17, 0.19)
cols = [(0.85, 0.45, 0.45), (0.45, 0.8, 0.5), (0.45, 0.55, 0.9), (0.9, 0.85, 0.45), (0.85, 0.5, 0.85),
        (0.45, 0.85, 0.85), (0.95, 0.65, 0.35), (0.65, 0.65, 0.65), (0.4, 0.7, 0.95)]
for i, o in enumerate(sorted(keep, key=lambda o: o.name)):
    o.color = cols[i % len(cols)] + (1,)
cam = bpy.data.objects.new("cam_v", bpy.data.cameras.new("cam_v"))
scn.collection.objects.link(cam)
cam.data.type = 'ORTHO'
cam.data.clip_end = 1000
scn.camera = cam
scn.render.resolution_x = size
scn.render.resolution_y = size if zoom else int(size * 1.15)
mn = Vector((1e9,) * 3)
mx = Vector((-1e9,) * 3)
for o in keep:
    for c in o.bound_box:
        w = o.matrix_world @ Vector(c)
        mn = Vector(map(min, mn, w))
        mx = Vector(map(max, mx, w))
ctr = (mn + mx) / 2 if not zoom else Vector(zoom[:3])
cam.data.ortho_scale = (zoom[3] * 2) if zoom else (mx.z - mn.z) * 1.12
D = {"front": (0, 1, 0), "back": (0, -1, 0), "side": (1, 0, 0), "lside": (-1, 0, 0), "q34": (0.75, 0.9, 0.12),
     "rq34": (-0.75, -0.9, 0.12), "top": (0, 0.05, 1)}
for v in views:
    d = Vector(D[v]).normalized()
    cam.location = ctr + d * 200
    cam.rotation_euler = (-d).to_track_quat('-Z', 'Y').to_euler()
    scn.render.filepath = out + "_" + v + ".png"
    bpy.ops.render.render(write_still=True)
