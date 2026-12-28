"""THE A-10 KITBASH traced over the F-4 (the Developer 2026-11-14: "now trace overlay vs F4"): the same orthographic cameras on
the kitbash (shaded) and on the F-4 as it is in game (his fbx with the in-game leg changes: legs 0.15 in, shins +6.7%, thighs
+3%), the F-4 as a flat mask; ffmpeg then draws the mask's outline over the kitbash.

Run: blender -b -P tools/blender/a10k_overlay.py -- <F4-TSF.fbx> <a10k_kitbash.blend> <out dir>
Out: <out>/{kb,f4}_{front,side,rear}.png (then: tools/blender/a10k_overlay.sh-style ffmpeg, see the bottom of this file)
"""
import math
import os
import sys

import bpy
from mathutils import Matrix, Vector

A = sys.argv[sys.argv.index("--") + 1:]
F4, KB, OUT = A[0], A[1], os.path.abspath(A[2])
os.makedirs(OUT, exist_ok=True)
LEG_IN = 0.15
SHIN_K, THIGH_K = 1.0 + 0.20 / 3.0, 1.0 + 0.09 / 3.0
ANKLE_Z, KNEE_Z, HIP_Z0 = 1.41, 6.35, 10.07

bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene
bpy.ops.import_scene.fbx(filepath=F4)
f4 = [o for o in bpy.data.objects if o.type == "MESH"]
for o in [o for o in bpy.data.objects if o.type != "MESH"]:
    bpy.data.objects.remove(o)
w = {o.name: o.matrix_world.copy() for o in f4}
par = {o.name: o.parent for o in f4}
for o in f4:
    if o.data.users > 1:
        o.data = o.data.copy()
    o.data.transform(w[o.name])
for o in f4:
    o.parent = None
    o.matrix_world = Matrix.Identity(4)


def sub(n):
    out = [n]
    for o in f4:
        if par[o.name] is not None and par[o.name].name == n:
            out += sub(o.name)
    return out


def bb(objs):
    vs = [v.co for o in objs for v in o.data.vertices]
    return Vector([min(v[i] for v in vs) for i in range(3)]), Vector([max(v[i] for v in vs) for i in range(3)])


def twin(name):
    lo, hi = bb([bpy.data.objects[name]])
    c = (lo + hi) / 2
    want = Vector((-c.x, c.y, c.z))
    n0 = len(bpy.data.objects[name].data.polygons)
    return min((o for o in f4 if len(o.data.polygons) == n0 and o.name != name), key=lambda o: ((sum(bb([o]), Vector()) / 2) - want).length).name


legs = set()
for thigh, mount, sx in (("Cube.019", "立方体.019", 1.0), (twin("Cube.019"), twin("立方体.019"), -1.0)):
    ms = set(sub(mount))
    for n in sub(thigh):
        if n not in ms:
            bpy.data.objects[n].data.transform(Matrix.Translation((-sx * LEG_IN, 0, 0)))
            legs.add(n)
LEG_ADD = (KNEE_Z - ANKLE_Z) * (SHIN_K - 1) + (HIP_Z0 - KNEE_Z) * (THIGH_K - 1)


def leg_z(z):
    if z <= ANKLE_Z:
        return z
    if z <= KNEE_Z:
        return ANKLE_Z + (z - ANKLE_Z) * SHIN_K
    k = ANKLE_Z + (KNEE_Z - ANKLE_Z) * SHIN_K
    if z <= HIP_Z0:
        return k + (z - KNEE_Z) * THIGH_K
    return z + LEG_ADD


for o in f4:
    for v in o.data.vertices:
        v.co.z = leg_z(v.co.z) if o.name in legs else v.co.z + LEG_ADD
    o.data.update()
col_f4 = bpy.data.collections.new("f4")
sc.collection.children.link(col_f4)
for o in f4:
    for c in list(o.users_collection):
        c.objects.unlink(o)
    col_f4.objects.link(o)
flo, fhi = bb(f4)

with bpy.data.libraries.load(KB) as (src, dst):
    dst.objects = [n for n in src.objects]
col_kb = bpy.data.collections.new("kb")
sc.collection.children.link(col_kb)
kb = [o for o in dst.objects if o is not None and o.type == "MESH"]
for o in kb:
    col_kb.objects.link(o)
klo, khi = bb(kb)
print("A10K OVERLAY: F-4 %.2f m tall, %.2f wide; kitbash %.2f m tall, %.2f wide" % (fhi.z - flo.z, fhi.x - flo.x, khi.z - klo.z, khi.x - klo.x))

PREVIEW = {"基础色": (0.25, 0.29, 0.17), "基础色.002": (0.15, 0.17, 0.11), "关节黑": (0.05, 0.05, 0.05), "高光青": (0.1, 0.85, 0.9), "金属色": (0.3, 0.3, 0.32), "喷口": (0.05, 0.05, 0.06)}
for m in bpy.data.materials:
    base = m.name.split("~", 1)[-1]
    key = next((k for k in PREVIEW if base == k), None) or next((k for k in ("基础色.002", "关节黑", "金属色") if base.startswith(k.split(".")[0])), "基础色")
    m.diffuse_color = PREVIEW[key if key in PREVIEW else "基础色"] + (1.0,)
sc.render.engine = "BLENDER_WORKBENCH"
sh = sc.display.shading
cd = bpy.data.cameras.new("cam")
cam = bpy.data.objects.new("cam", cd)
sc.collection.objects.link(cam)
sc.camera = cam
cd.type, cd.ortho_scale, cd.sensor_fit = "ORTHO", 22.0, "VERTICAL"
sc.render.resolution_x, sc.render.resolution_y = 1100, 1150
MID = 10.2
lc = bpy.context.view_layer.layer_collection.children
for which in ("kb", "f4"):
    lc["kb"].exclude, lc["f4"].exclude = which != "kb", which != "f4"
    if which == "kb":
        sh.light, sh.color_type, sh.show_cavity = "STUDIO", "MATERIAL", True
        sh.background_type, sh.background_color = "VIEWPORT", (0.82, 0.82, 0.8)
    else:
        sh.light, sh.color_type, sh.single_color, sh.show_cavity = "FLAT", "SINGLE", (1, 1, 1), False
        sh.background_type, sh.background_color = "VIEWPORT", (0, 0, 0)
    for view, loc, rot in (("front", (0, -60, MID), (90, 0, 0)), ("side", (60, 0, MID), (90, 0, 90)), ("rear", (0, 60, MID), (90, 0, 180))):
        cam.location, cam.rotation_euler = loc, [math.radians(a) for a in rot]
        sc.render.filepath = os.path.join(OUT, "%s_%s.png" % (which, view))
        bpy.ops.render.render(write_still=True)
print("A10K OVERLAY done:", OUT)
# the outline over the kitbash, per view:
#   ffmpeg -i kb_V.png -i f4_V.png -filter_complex "[1]format=gray,edgedetect=low=0.1:high=0.3,dilation,format=gray[e];
#     color=c=red:s=1100x1150[r];[r][e]alphamerge[o];[0][o]overlay" trace_V.png
