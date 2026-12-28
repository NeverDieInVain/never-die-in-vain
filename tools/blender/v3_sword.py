"""V3's sword (the Developer 2026-10-14), modelled in Blender: a simplified, unmarked take on
art-inbox/sword-conceptartGPT.png (the long curved CQB blade), carried on a pintle mount and drawn by
the hand as art-inbox/v3/mountpylon.webp's Type-74 sword pylon sequence shows.

Frame: metres, Godot's axes, the guard's front face at the origin: the blade along -z (its tip at
-z, curving up), its edge down (-y), its spine up (+y), its flat across x; the grip behind along +z
(the hand holds it about GRIP_AT); the pylon bracket under the blade's root (its pin holes at
z BRACKET_Z +- 0.4, its underside y -0.82). One part, "sword".
Colours: steel (the blade), fr (the guard housing), dk (the grip), groove (the fuller and the spine
line); no markings.

Run: blender -b --python tools/blender/v3_sword.py [-- --shots=<dir>]
Out: assets/tsf/v3/src/v3_sword.blend, assets/tsf/v3/v3_sword.glb (objects "sword_<colour>").
"""
import bmesh
import bpy
import math
import os
import sys
from mathutils import Vector

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, "assets", "tsf", "v3", "v3_sword.glb")
BLADE_L = 7.0
GRIP_AT = 0.85  # (z: the middle of the grip, where the hand closes)
bpy.ops.wm.read_factory_settings(use_empty=True)
items = []  # (colour, triangles)


def add(bm, col):
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    out = []
    for f in bm.faces:
        a, b, c = (v.co for v in f.verts)
        for p in (a, c, b):
            out += [p.x, p.y, p.z]
    items.append((col, out))


def hull(pts, col, bevel=0.0):
    bm = bmesh.new()
    vs = [bm.verts.new(p) for p in pts]
    res = bmesh.ops.convex_hull(bm, input=vs)
    bmesh.ops.delete(bm, geom=list({e for e in res["geom_interior"] + res["geom_unused"] if isinstance(e, bmesh.types.BMVert)}), context="VERTS")
    bmesh.ops.dissolve_limit(bm, angle_limit=0.01, verts=bm.verts[:], edges=bm.edges[:])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    if bevel > 0.0:
        sharp = [e for e in bm.edges if len(e.link_faces) == 2 and e.calc_face_angle(0.0) > math.radians(25.0)]
        bmesh.ops.bevel(bm, geom=sharp, offset=bevel, segments=1, affect="EDGES", clamp_overlap=True)
    add(bm, col)
    bm.free()


def spine(t):
    """The blade's spine at t (0 the guard .. 1 the tip): along -z, curving up."""
    return Vector((0.0, 0.55 * t * t, -BLADE_L * t))


def width(t):
    return 0.62 * (1.0 - 0.3 * t)  # (spine to edge)


# --- The blade: in segments (the curve), a thick spine tapering to the edge; a clipped tip ------------
N = 12
for k in range(N):
    t0, t1 = k / N, (k + 1) / N
    pts = []
    for t in (t0, t1):
        s = spine(t)
        w = width(t)
        th = 0.08 * (1.0 - 0.4 * t)
        pts += [(-th, s.y, s.z), (th, s.y, s.z), (-th * 0.7, s.y - w * 0.45, s.z), (th * 0.7, s.y - w * 0.45, s.z), (0.0, s.y - w, s.z)]
    hull(pts, "steel")
# the tip: the spine dropping to the edge in a clipped point (the concept's)
s, w = spine(1.0), width(1.0)
hull([(-0.05, s.y, s.z), (0.05, s.y, s.z), (0.0, s.y - w, s.z), (0.0, s.y - w * 0.35, s.z - 0.75)], "steel")
# the fuller: a dark groove down each flat, near the spine
for sx in (-1, 1):
    for k in range(N - 2):
        t0, t1 = k / N + 0.02, (k + 1) / N + 0.02
        pts = []
        for t in (t0, t1):
            sp = spine(t)
            th = 0.08 * (1.0 - 0.4 * t)
            pts += [(sx * (th * 0.92 + d), sp.y - a, sp.z) for d in (0.0, 0.012) for a in (0.08, 0.16)]
        hull(pts, "groove")

# --- The guard housing (the concept's angular block round the blade's root) and the ricasso ----------
hull([(x, y, z) for x in (-0.2, 0.2) for (y, z) in ((0.32, 0.0), (0.32, -0.5), (-0.5, 0.0), (-0.66, -0.35))]
     + [(x, 0.5, -0.1) for x in (-0.14, 0.14)], "fr", bevel=0.03)
hull([(x, y, z) for x in (-0.24, 0.24) for (y, z) in ((0.26, 0.0), (-0.42, 0.0), (0.2, 0.32), (-0.3, 0.32))], "fr", bevel=0.03)

# --- The pylon bracket (the diagram's): a block under the blade's root (on its edge side), two holes
# for the pylon's locking pins (v3_pintle.py: 0.8 apart), centred at z BRACKET_Z ----------------------
BRACKET_Z = -0.9
hull([(x, y, z) for x in (-0.13, 0.13) for y in (-0.5, -0.82) for z in (BRACKET_Z - 0.62, BRACKET_Z + 0.62)], "dk", bevel=0.02)
for dz in (-0.4, 0.4):
    hull([(x, y, z) for x in (-0.08, 0.08) for y in (-0.8, -0.84) for z in (BRACKET_Z + dz - 0.08, BRACKET_Z + dz + 0.08)], "groove")

# --- The grip: dark, octagonal, a ridged collar, the pommel ------------------------------------------
pts = []
for z, r in ((0.32, 0.14), (1.45, 0.12)):
    for k in range(8):
        a = 2 * math.pi * (k + 0.5) / 8
        pts.append((r * math.cos(a), -0.04 + r * math.sin(a), z))
hull(pts, "dk")
for z in (0.42, 0.55):
    hull([(0.16 * math.cos(2 * math.pi * (k + 0.5) / 8), -0.04 + 0.16 * math.sin(2 * math.pi * (k + 0.5) / 8), z + dz) for k in range(8) for dz in (-0.03, 0.03)], "fr")
hull([(x, y, z) for x in (-0.17, 0.17) for (y, z) in ((0.12, 1.45), (-0.2, 1.45), (0.06, 1.68), (-0.12, 1.68))], "fr", bevel=0.02)

# --- Into Blender ------------------------------------------------------------------------------------
COL = {"steel": (0.5, 0.48, 0.45), "fr": (0.2, 0.21, 0.23), "dk": (0.12, 0.15, 0.24), "groove": (0.06, 0.06, 0.07)}
sc = bpy.context.scene
by = {}
for col, t in items:
    by.setdefault(col, []).extend(t)
tris = 0
for col, t in by.items():
    me = bpy.data.meshes.new("sword_" + col)
    vs = [(t[i], -t[i + 2], t[i + 1]) for i in range(0, len(t), 3)]
    me.from_pydata(vs, [], [(i, i + 2, i + 1) for i in range(0, len(vs), 3)])
    me.validate()
    m = bpy.data.materials.new(col)
    m.diffuse_color = COL[col] + (1.0,)
    me.materials.append(m)
    o = bpy.data.objects.new(me.name, me)
    o.color = COL[col] + (1.0,)
    sc.collection.objects.link(o)
    tris += len(vs) // 3
SRC = os.path.join(os.path.dirname(OUT), "src")
os.makedirs(SRC, exist_ok=True)
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(SRC, "v3_sword.blend"))
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", export_apply=True, export_normals=True, export_materials="EXPORT")
print("V3 SWORD: %s (%d triangles)" % (OUT, tris))

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
shots = next((a.split("=", 1)[1] for a in argv if a.startswith("--shots=")), "")
if shots:
    sh = sc.display.shading
    sc.render.engine = "BLENDER_WORKBENCH"
    sh.light = "STUDIO"
    sh.color_type = "OBJECT"
    sh.show_cavity = True
    sh.cavity_type = "WORLD"
    sh.show_object_outline = True
    sh.background_type = "VIEWPORT"
    sh.background_color = (0.55, 0.55, 0.55)
    sc.render.resolution_x, sc.render.resolution_y = 1600, 500
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    sc.collection.objects.link(cam)
    sc.camera = cam
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = 9.5
    os.makedirs(shots, exist_ok=True)
    for name, loc in (("side", (12.0, 3.0, 0.2)), ("q", (8.0, -2.0, 4.0))):
        cam.location = loc
        cam.rotation_euler = (Vector((0.0, 3.0, 0.0)) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
        sc.render.filepath = os.path.join(shots, "sword_%s.png" % name)
        bpy.ops.render.render(write_still=True)
