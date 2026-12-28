"""The cockpit's own forearms (the Developer 2026-10-15: the mech arms looked insanely bulky from inside the
cockpit): a streamlined forearm seen only from the seat (FpArms), slimmer than the machine's real one,
tapering from a rounded elbow cap to a cuffed wrist, chamfered (eight-sided sections), a navy armour plate
along its top. Built along +z (Godot axes) from the elbow at -LEN/2 to the wrist at +LEN/2, centred on the
origin, so FpArms._limb stretches it between the elbow and the wrist (its "len0" is LEN).

Run: blender -b --python tools/blender/fp_forearm.py [-- --shots=<dir>]
Out: assets/tsf/fp/fp_forearm.glb (objects "fp_<colour>": lt white armour, dk navy plate, fr dark frame).
"""
import bmesh
import bpy
import math
import os
import sys
from mathutils import Vector

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, "assets", "tsf", "fp", "fp_forearm.glb")
LEN = 5.8
H = LEN * 0.5
COL = {"lt": (0.84, 0.83, 0.78), "dk": (0.17, 0.2, 0.28), "fr": (0.12, 0.13, 0.16)}
CH = 0.32  # (the chamfer: this share of each half-width cut off the corners)

bpy.ops.wm.read_factory_settings(use_empty=True)
tris_out = {}


def add(bm, col):
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    out = tris_out.setdefault(col, [])
    for f in bm.faces:
        out += [v.co.copy() for v in f.verts]
    bm.free()


def octa(w, h, y0=0.0):
    """An eight-sided section, half width w, half height h (x, y), its corners chamfered."""
    cw, chh = w * CH, h * CH
    return [(w, y0 + h - chh), (w - cw, y0 + h), (-w + cw, y0 + h), (-w, y0 + h - chh),
            (-w, y0 - h + chh), (-w + cw, y0 - h), (w - cw, y0 - h), (w, y0 - h + chh)]


def loft(sections, col, cap0=True, cap1=True):
    """sections: [(z, [(x, y) ...]), ...] all the same count: one closed skin, capped at both ends."""
    bm = bmesh.new()
    rings = [[bm.verts.new((x, y, z)) for (x, y) in pts] for (z, pts) in sections]
    n = len(rings[0])
    for r0, r1 in zip(rings, rings[1:]):
        for k in range(n):
            bm.faces.new([r0[k], r0[(k + 1) % n], r1[(k + 1) % n], r1[k]])
    if cap0:
        bm.faces.new(rings[0][::-1])
    if cap1:
        bm.faces.new(rings[-1])
    add(bm, col)


# The forearm's shell: a little swell below the elbow, then a long taper to the wrist (the old box was
# 2.4 x 2.2 the whole way: here ~1.8 at its fullest, ~1.05 at the wrist).
SHELL = [(-H + 0.05, 0.78, 0.72), (-H + 0.7, 0.92, 0.84), (-0.6, 0.86, 0.78), (1.2, 0.72, 0.64), (H - 0.35, 0.56, 0.5), (H - 0.02, 0.52, 0.47)]
loft([(z, octa(w, h)) for (z, w, h) in SHELL], "lt")
# The navy plate along the top, standing proud of the shell, narrowing with it.
PLATE = [(-H + 0.6, 0.5), (-0.6, 0.48), (1.2, 0.4), (H - 0.5, 0.3)]
loft([(z, [(w, top + 0.07), (-w, top + 0.07), (-w * 0.85, top - 0.03), (w * 0.85, top - 0.03)])
      for (z, w), top in zip(PLATE, (0.84, 0.78, 0.64, 0.51))], "dk")
# A seam line round the shell a third of the way down (a band of frame showing).
loft([(z, octa(w + 0.015, h + 0.015)) for (z, w, h) in ((-0.95, 0.865, 0.785), (-0.85, 0.86, 0.78))], "fr")
# The wrist cuff: a ring of frame, a touch proud of the shell.
loft([(z, octa(w, h)) for (z, w, h) in ((H - 0.42, 0.6, 0.54), (H, 0.6, 0.54))], "fr")
# The elbow: a rounded cap behind the shell and the joint's drum across it (frame).
loft([(z, octa(w, h)) for (z, w, h) in ((-H - 0.35, 0.55, 0.5), (-H - 0.1, 0.74, 0.68), (-H + 0.1, 0.76, 0.7))], "fr")
bm = bmesh.new()
n = 10
ring = []
for k in range(n):
    a = 2 * math.pi * (k + 0.5) / n
    for x in (-0.82, 0.82):
        ring.append(bm.verts.new((x, 0.5 * math.sin(a) - 0.05, -H + 0.05 + 0.5 * math.cos(a))))
bmesh.ops.convex_hull(bm, input=bm.verts[:])
add(bm, "fr")


# --- Out (Godot (x, y, z) -> Blender (x, -z, y)) ----------------------------------------------------
sc = bpy.context.scene
tris = 0
for col, t in tris_out.items():
    me = bpy.data.meshes.new("fp_%s" % col)
    vs = [(p.x, -p.z, p.y) for p in t]
    me.from_pydata(vs, [], [(i, i + 1, i + 2) for i in range(0, len(vs), 3)])
    me.validate()
    for poly in me.polygons:
        poly.use_smooth = False
    m = bpy.data.materials.new(col)
    m.diffuse_color = COL[col] + (1.0,)
    me.materials.append(m)
    o = bpy.data.objects.new(me.name, me)
    o.color = COL[col] + (1.0,)
    sc.collection.objects.link(o)
    tris += len(vs) // 3
os.makedirs(os.path.dirname(OUT), exist_ok=True)
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", export_apply=True, export_normals=True, export_materials="EXPORT")
print("FP FOREARM: %s (%d triangles)" % (OUT, tris))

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
    sc.render.resolution_x, sc.render.resolution_y = 900, 500
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    sc.collection.objects.link(cam)
    sc.camera = cam
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = 8.0
    os.makedirs(shots, exist_ok=True)
    for view, loc in (("q34", (5.0, 6.0, 4.0)), ("side", (9.0, 0.0, 0.0)), ("top", (0.0, 0.0, 9.0))):
        cam.location = loc
        cam.rotation_euler = (Vector((0, 0, 0)) - Vector(loc)).to_track_quat("-Z", "Y" if view != "top" else "Y").to_euler()
        sc.render.filepath = os.path.join(shots, "fpfore_%s.png" % view)
        bpy.ops.render.render(write_still=True)
