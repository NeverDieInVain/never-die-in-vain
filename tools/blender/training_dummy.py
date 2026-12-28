"""The CQB training dummy (the Developer 2026-10-15: a tall, TSF-sized dummy to hit that shows where it was
hit): a pell as tall as an 18 m TSF. A heavy concrete footing, two timber leg posts, a hip beam, a steel
mast up the middle, a straw-bound torso pad with a painted target plate, a shoulder crossbar with two
hanging arm pads, and a head block. Faces +z (Godot axes): its front toward whoever stands before it.
TrainingDummy (scripts/training_dummy.gd) keeps the hit regions (capsules) matching these parts.

Run: blender -b --python tools/blender/training_dummy.py [-- --shots=<dir>]
Out: assets/props/training_dummy.glb (objects "dummy_<colour>").
"""
import bmesh
import bpy
import math
import os
import sys
from mathutils import Vector

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, "assets", "props", "training_dummy.glb")
COL = {"wd": (0.42, 0.31, 0.2), "st": (0.7, 0.6, 0.36), "fe": (0.2, 0.2, 0.22), "cn": (0.55, 0.54, 0.5), "rd": (0.62, 0.14, 0.1), "wh": (0.86, 0.84, 0.78)}
CH = 0.3

bpy.ops.wm.read_factory_settings(use_empty=True)
tris_out = {}


def add(bm, col):
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    out = tris_out.setdefault(col, [])
    for f in bm.faces:
        out += [v.co.copy() for v in f.verts]
    bm.free()


def octa(w, d):
    """An eight-sided section in x / z, half width w, half depth d, its corners chamfered."""
    cw, cd = w * CH, d * CH
    return [(w, d - cd), (w - cw, d), (-w + cw, d), (-w, d - cd), (-w, -d + cd), (-w + cw, -d), (w - cw, -d), (w, -d + cd)]


def post(cx, cz, sections, col):
    """A column up y: sections [(y, w, d), ...], each an eight-sided ring round (cx, cz); capped."""
    bm = bmesh.new()
    rings = [[bm.verts.new((cx + x, y, cz + z)) for (x, z) in octa(w, d)] for (y, w, d) in sections]
    n = 8
    for r0, r1 in zip(rings, rings[1:]):
        for k in range(n):
            bm.faces.new([r0[k], r0[(k + 1) % n], r1[(k + 1) % n], r1[k]])
    bm.faces.new(rings[0][::-1])
    bm.faces.new(rings[-1])
    add(bm, col)


def beam_x(y, z, x0, x1, h, d, col):
    """A beam along x at height y (half height h, half depth d), chamfered."""
    bm = bmesh.new()
    sec = [(0, d - d * CH, h), (0, d, h - h * CH), (0, d, -h + h * CH), (0, d - d * CH, -h), (0, -d + d * CH, -h), (0, -d, -h + h * CH), (0, -d, h - h * CH), (0, -d + d * CH, h)]
    rings = [[bm.verts.new((x, y + hy, z + dz)) for (_, dz, hy) in sec] for x in (x0, x1)]
    for k in range(8):
        bm.faces.new([rings[0][k], rings[0][(k + 1) % 8], rings[1][(k + 1) % 8], rings[1][k]])
    bm.faces.new(rings[0][::-1])
    bm.faces.new(rings[1])
    add(bm, col)


def band(cx, cz, y, w, d, col, t=0.18):
    """An iron band round a column at y (a hair proud of it)."""
    post(cx, cz, [(y - t, w + 0.06, d + 0.06), (y + t, w + 0.06, d + 0.06)], col)


# The footing: a wide low concrete slab, stepped.
post(0, 0, [(0.0, 5.2, 3.6), (0.6, 5.2, 3.6), (0.6, 4.4, 3.0), (1.0, 4.4, 3.0)], "cn")
# The legs: two timber posts, bound with iron.
for sx in (-1.0, 1.0):
    post(sx * 1.6, 0.0, [(1.0, 0.62, 0.62), (8.4, 0.55, 0.55)], "wd")
    for y in (1.6, 4.6, 7.4):
        band(sx * 1.6, 0.0, y, 0.55 + 0.03 * (8.4 - y) / 7.4, 0.55 + 0.03 * (8.4 - y) / 7.4, "fe")
# The hip beam across the leg tops.
beam_x(8.6, 0.0, -2.5, 2.5, 0.55, 0.85, "wd")
# The steel mast up the middle.
post(0, 0, [(8.6, 0.3, 0.3), (15.6, 0.3, 0.3)], "fe")
# The waist pad and the torso pad: straw bound round the mast, wider at the chest.
post(0, 0, [(9.2, 1.5, 1.1), (11.2, 1.45, 1.05)], "st")
post(0, 0, [(11.2, 1.7, 1.25), (12.6, 2.0, 1.45), (14.0, 1.95, 1.4), (14.4, 1.6, 1.15)], "st")
for y in (9.6, 10.8, 11.6, 13.4):
    band(0, 0, y, 1.5 if y < 11.2 else (1.85 if y < 13 else 1.95), 1.1 if y < 11.2 else (1.35 if y < 13 else 1.4), "fe", 0.12)
# The target plate on the chest: a white disc with a red bull, standing proud of the pad (+z, the front).
bm = bmesh.new()
for (r, z0, col) in ((1.25, 1.42, "wh"), (0.6, 1.5, "rd")):
    bm = bmesh.new()
    n = 16
    top = [bm.verts.new((r * math.cos(2 * math.pi * k / n), 12.7 + r * math.sin(2 * math.pi * k / n), z0 + 0.06)) for k in range(n)]
    bot = [bm.verts.new((r * math.cos(2 * math.pi * k / n), 12.7 + r * math.sin(2 * math.pi * k / n), z0 - 0.06)) for k in range(n)]
    for k in range(n):
        bm.faces.new([bot[k], bot[(k + 1) % n], top[(k + 1) % n], top[k]])
    bm.faces.new(top)
    bm.faces.new(bot[::-1])
    add(bm, col)
# The shoulder crossbar and the arm pads hanging from its ends.
beam_x(14.9, 0.0, -4.6, 4.6, 0.5, 0.6, "wd")
for sx in (-1.0, 1.0):
    post(sx * 4.0, 0.0, [(9.6, 0.6, 0.6), (14.4, 0.75, 0.7)], "st")
    band(sx * 4.0, 0.0, 10.4, 0.66, 0.64, "fe", 0.12)
    band(sx * 4.0, 0.0, 13.2, 0.74, 0.7, "fe", 0.12)
    post(sx * 4.0, 0.0, [(14.4, 0.2, 0.2), (14.9, 0.2, 0.2)], "fe")
# The head: a bound block on the mast, a red slit for the sensor.
post(0, 0, [(15.6, 0.9, 0.95), (16.4, 1.05, 1.1), (17.6, 0.95, 1.0), (17.9, 0.7, 0.75)], "st")
band(0, 0, 16.1, 1.0, 1.05, "fe", 0.1)
beam_x(16.9, 1.08, -0.7, 0.7, 0.12, 0.05, "rd")


# --- Out (Godot (x, y, z) -> Blender (x, -z, y)) ----------------------------------------------------
sc = bpy.context.scene
tris = 0
for col, t in tris_out.items():
    me = bpy.data.meshes.new("dummy_%s" % col)
    vs = [(p.x, -p.z, p.y) for p in t]
    me.from_pydata(vs, [], [(i, i + 1, i + 2) for i in range(0, len(vs), 3)])
    me.validate()
    for poly in me.polygons:
        poly.use_smooth = False
    m = bpy.data.materials.new(col)
    m.diffuse_color = COL[col] + (1.0,)
    m.roughness = 0.85
    me.materials.append(m)
    o = bpy.data.objects.new(me.name, me)
    o.color = COL[col] + (1.0,)
    sc.collection.objects.link(o)
    tris += len(vs) // 3
os.makedirs(os.path.dirname(OUT), exist_ok=True)
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", export_apply=True, export_normals=True, export_materials="EXPORT")
print("TRAINING DUMMY: %s (%d triangles)" % (OUT, tris))

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
shots = next((a.split("=", 1)[1] for a in argv if a.startswith("--shots=")), "")
if shots:
    sh = sc.display.shading
    sc.render.engine = "BLENDER_WORKBENCH"
    sh.light = "STUDIO"
    sh.color_type = "OBJECT"
    sh.show_cavity = True
    sh.show_object_outline = True
    sh.background_type = "VIEWPORT"
    sh.background_color = (0.55, 0.55, 0.55)
    sc.render.resolution_x, sc.render.resolution_y = 600, 900
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    sc.collection.objects.link(cam)
    sc.camera = cam
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = 21.0
    os.makedirs(shots, exist_ok=True)
    for view, loc in (("front", (0.0, -30.0, 9.0)), ("q34", (18.0, -22.0, 12.0)), ("side", (30.0, 0.0, 9.0))):
        cam.location = loc
        cam.rotation_euler = (Vector((0, 0, 9.0)) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
        sc.render.filepath = os.path.join(shots, "dummy_%s.png" % view)
        bpy.ops.render.render(write_still=True)
