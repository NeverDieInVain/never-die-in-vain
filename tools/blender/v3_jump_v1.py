"""V3's jump engine VERSION 1 (rounds 1-3: the round-casing engine with the long thin fins; version 2,
the pod after art-inbox/v3/jumpunit.webp, is v3_jump_v2.py), modelled in Blender as its own object (the Developer 2026-10-14: a new design,
not the lore's look). A hybrid rocket / jet that can thrust out of either end: a long cylindrical core
(a TSF thigh long plus 10%: 4.84 m) in a blockier faceted casing, an attachment hardpoint on its back,
two swept wings with trailing-edge flaps as control surfaces. (Round 1's gimbal harness removed, the
Developer: just an attachment point on the body.)

Frame: metres, Godot's axes (x right, y up, -z the engine's front: its intake / reverse nozzle; +z
its main nozzle). Parts:
  engine        the core, casing, nozzles, the dorsal hardpoint (the ball socket at (0, 1.28, 0)), the wings
  flapl / flapr the wings' trailing-edge flaps (each on its hinge line, noted where it's built)
Colours as V3's (lt white, dk navy, fr frame grey, groove dark, glow the exhaust); no markings.

Run: blender -b --python tools/blender/v3_jump_v1.py [-- --shots=<dir>]
Out: assets/tsf/v3/src/v3_jump_v1.blend, assets/tsf/v3/v3_jump_v1.glb (objects "<part>_<colour>").
"""
import bmesh
import bpy
import math
import os
import sys
from mathutils import Vector

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, "assets", "tsf", "v3", "v3_jump_v1.glb")
L = 4.4  # the length (a thigh)

bpy.ops.wm.read_factory_settings(use_empty=True)
parts = {"engine": [], "flapl": [], "flapr": []}
ZS = 1.1  # the length 10% up from the thigh's (the Developer): every z scaled at the end


def add(bm, col, part):
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    out = []
    for f in bm.faces:
        a, b, c = (v.co for v in f.verts)
        for p in (a, c, b):  # (Godot's winding)
            out += [p.x, p.y, p.z * ZS]
    parts[part].append((col, out))


def hull(pts, col, part, bevel=0.04):
    bm = bmesh.new()
    vs = [bm.verts.new(p) for p in pts]
    res = bmesh.ops.convex_hull(bm, input=vs)
    bmesh.ops.delete(bm, geom=list({e for e in res["geom_interior"] + res["geom_unused"] if isinstance(e, bmesh.types.BMVert)}), context="VERTS")
    bmesh.ops.dissolve_limit(bm, angle_limit=0.01, verts=bm.verts[:], edges=bm.edges[:])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    if bevel > 0.0:
        bmesh.ops.bevel(bm, geom=bm.edges[:], offset=bevel, segments=1, affect="EDGES", clamp_overlap=True)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    add(bm, col, part)
    bm.free()


def prism(c, r, h, axis, col, part, sides=12, bevel=0.03, rot=0.5):
    pts = []
    for k in range(sides):
        t = 2.0 * math.pi * (k + rot) / sides
        a, b = r * math.cos(t), r * math.sin(t)
        for e in (-h * 0.5, h * 0.5):
            pts.append({"x": (c[0] + e, c[1] + a, c[2] + b), "y": (c[0] + a, c[1] + e, c[2] + b), "z": (c[0] + a, c[1] + b, c[2] + e)}[axis])
    hull(pts, col, part, bevel)


def lathe(profile, col, part, sides=16, inward=False):
    """A surface of revolution about the z axis: profile [(r, z), ...]; faces out (or in: a nozzle's
    inner wall)."""
    bm = bmesh.new()
    rings = []
    for (r, z) in profile:
        rings.append([bm.verts.new((r * math.cos(2 * math.pi * k / sides), r * math.sin(2 * math.pi * k / sides), z)) for k in range(sides)])
    for a, b in zip(rings, rings[1:]):
        for k in range(sides):
            q = [a[k], a[(k + 1) % sides], b[(k + 1) % sides], b[k]]
            f = bm.faces.new(q)
            f.normal_update()
            mid = sum((v.co for v in q), Vector()) / 4.0
            radial = Vector((mid.x, mid.y, 0.0))
            if (f.normal.dot(radial) < 0.0) != inward:
                f.normal_flip()
    add(bm, col, part)
    bm.free()


def disc(r, z, col, part, sides=16, facing=1.0):
    bm = bmesh.new()
    vs = [bm.verts.new((r * math.cos(2 * math.pi * k / sides), r * math.sin(2 * math.pi * k / sides), z)) for k in range(sides)]
    f = bm.faces.new(vs)
    f.normal_update()
    if f.normal.z * facing < 0.0:
        f.normal_flip()
    add(bm, col, part)
    bm.free()


def box(x0, x1, y0, y1, z0, z1, col, part, bevel=0.04):
    hull([(x, y, z) for x in (x0, x1) for y in (y0, y1) for z in (z0, z1)], col, part, bevel)


def oct_sec(z, hw, hh, ch, oy=0.0):
    """An octagonal section of the casing at z: half width hw, half height hh, corners cut by ch."""
    return [(-hw + ch, oy - hh, z), (hw - ch, oy - hh, z), (hw, oy - hh + ch, z), (hw, oy + hh - ch, z),
            (hw - ch, oy + hh, z), (-hw + ch, oy + hh, z), (-hw, oy + hh - ch, z), (-hw, oy - hh + ch, z)]


# --- Engine ------------------------------------------------------------------------------------
H = L * 0.5
# The core: a long cylinder (frame grey) running the full length inside the casing.
prism((0.0, 0.0, 0.0), 0.56, L - 0.5, "z", "fr", "engine", sides=16, bevel=0.02)
# The casing: blockier, faceted, in three segments with seams between (white, a navy belly); it tapers
# toward both ends, flatter on top, a spine along its back.
segs = ((-1.7, -0.62), (-0.52, 0.62), (0.72, 1.6))
for i, (z0, z1) in enumerate(segs):
    t0 = 1.0 - 0.12 * (abs(z0) / 1.7) ** 2
    t1 = 1.0 - 0.12 * (abs(z1) / 1.7) ** 2
    hull(oct_sec(z0, 0.86 * t0, 0.74 * t0, 0.28, 0.04) + oct_sec(z1, 0.86 * t1, 0.74 * t1, 0.28, 0.04), "lt", "engine", bevel=0.035)
    hull(oct_sec(z0 + 0.06, 0.62 * t0, 0.12, 0.08, -0.72 * t0) + oct_sec(z1 - 0.06, 0.62 * t1, 0.12, 0.08, -0.72 * t1), "dk", "engine", bevel=0.03)  # belly
    # side vents: three slats recessed into each flank (dark slots)
    for sx in (-1.0, 1.0):
        for v in range(3):
            zc = z0 + (z1 - z0) * (0.25 + 0.25 * v)
            box(sx * 0.8 * min(t0, t1) - 0.04, sx * 0.8 * min(t0, t1) + 0.04, -0.12, 0.3, zc - 0.07, zc + 0.07, "groove", "engine", bevel=0.0)
box(-0.14, 0.14, 0.7, 0.86, -1.5, 1.45, "dk", "engine", bevel=0.03)  # the spine
# Main nozzle (+z): a bell, its frame-grey outer wall, the dark inner wall, the glowing throat.
lathe([(0.5, H - 0.32), (0.46, H - 0.12), (0.56, H + 0.1), (0.72, H + 0.38)], "fr", "engine")
lathe([(0.66, H + 0.38), (0.5, H + 0.1), (0.4, H - 0.12), (0.36, H - 0.25)], "groove", "engine", inward=True)
lathe([(0.66, H + 0.38), (0.74, H + 0.38)], "fr", "engine")
disc(0.36, H - 0.25, "glow", "engine", facing=1.0)
# Front (-z): the jet's annular intake and reverse nozzle: a cowl lip, the dark duct, a centre spike
# (the reverse-thrust cone) with a glow ring round its base.
lathe([(0.6, -H + 0.3), (0.62, -H + 0.08), (0.58, -H - 0.12)], "fr", "engine")
lathe([(0.58, -H - 0.12), (0.5, -H - 0.12)], "fr", "engine")
lathe([(0.5, -H - 0.12), (0.46, -H + 0.2)], "groove", "engine", inward=True)
disc(0.46, -H + 0.2, "groove", "engine", facing=-1.0)
lathe([(0.24, -H + 0.2), (0.22, -H - 0.05), (0.12, -H - 0.3), (0.02, -H - 0.42)], "dk", "engine", sides=12)
lathe([(0.3, -H + 0.19), (0.25, -H + 0.19)], "glow", "engine", sides=12)

# The attachment point (the Developer: no harness, just a hardpoint on the body): a squat dorsal
# pylon on the spine with a dark ball socket on top, where the TSF's mount will meet it.
hull(oct_sec(-0.55, 0.42, 0.14, 0.1, 0.92) + oct_sec(0.55, 0.42, 0.14, 0.1, 0.92) + oct_sec(-0.35, 0.3, 0.1, 0.08, 1.12) + oct_sec(0.35, 0.3, 0.1, 0.08, 1.12), "dk", "engine", bevel=0.03)
prism((0.0, 1.28, 0.0), 0.22, 0.2, "y", "fr", "engine", sides=12)
prism((0.0, 1.4, 0.0), 0.15, 0.06, "y", "groove", "engine", sides=12, bevel=0.0)

# Control surfaces (the Developer): two fins, very long and very thin, from the casing's lower flanks
# canted steeply down and out, reaching well below the engine's belly; swept back, slender; each with
# a thin trailing-edge flap on its own hinge (parts flapl / flapr, pivoting about the hinge line from
# the root's trailing edge (+-0.72, -0.5, 1.2) to the tip's (+-1.95, -3.4, 2.0), before the 10% z scale).
ROOT, TIP = Vector((0.72, -0.5)), Vector((1.95, -3.4))  # (x, y): the fin's root on the casing and its tip
D = (TIP - ROOT).normalized()
N = Vector((-D.y, D.x))  # (across the fin: its thickness)
for sx, part in ((1.0, "flapr"), (-1.0, "flapl")):
    def w(pts):
        return [(sx * x, y, z) for (x, y, z) in pts]

    def at(p, off, z):
        q = p + N * off
        return (q.x, q.y, z)

    fin = []
    for p, (zl, zt), t in ((ROOT, (0.3, 1.2), 0.035), (TIP, (1.58, 1.98), 0.014)):
        fin += [at(p, t, zl), at(p, -t, zl), at(p, t * 1.3, (zl + zt) * 0.5), at(p, -t * 1.3, (zl + zt) * 0.5), at(p, t, zt), at(p, -t, zt)]
    hull(w(fin), "lt", "engine", bevel=0.008)
    flap = []
    for p, (z0, z1), t in ((ROOT, (1.22, 1.55), 0.028), (TIP, (2.0, 2.16), 0.012)):
        flap += [at(p, t, z0), at(p, -t, z0), at(p, 0.0, z1)]
    hull(w(flap), "dk", part, bevel=0.006)

# --- Into Blender ------------------------------------------------------------------------------
COL = {"lt": (0.82, 0.8, 0.74), "dk": (0.12, 0.15, 0.24), "fr": (0.2, 0.21, 0.23), "groove": (0.06, 0.06, 0.07),
       "glow": (1.0, 0.55, 0.25), "ghost": (0.5, 0.5, 0.5)}
PIVOT = {}  # (all modelled in place; the flaps' hinges noted with them)
sc = bpy.context.scene
mats = {}
tris = 0
for part, items in parts.items():
    by_col = {}
    for col, t in items:
        by_col.setdefault(col, []).extend(t)
    for col, t in by_col.items():
        me = bpy.data.meshes.new("%s_%s" % (part, col))
        vs = [(t[i], -t[i + 2], t[i + 1]) for i in range(0, len(t), 3)]
        me.from_pydata(vs, [], [(i, i + 2, i + 1) for i in range(0, len(vs), 3)])
        me.validate()
        if col not in mats:
            m = bpy.data.materials.new(col)
            m.diffuse_color = COL[col] + (1.0,)
            mats[col] = m
        me.materials.append(mats[col])
        o = bpy.data.objects.new(me.name, me)
        o.color = COL[col] + (1.0,)
        sc.collection.objects.link(o)
        tris += len(vs) // 3
SRC = os.path.join(os.path.dirname(OUT), "src")
os.makedirs(SRC, exist_ok=True)
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(SRC, "v3_jump_v1.blend"))
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", export_apply=True, export_normals=True, export_materials="EXPORT")
print("V3 JUMP: %s (%d triangles)" % (OUT, tris))

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
shots = next((a.split("=", 1)[1] for a in argv if a.startswith("--shots=")), "")
if shots:
    # a grey stand-in thigh (4.4 m) beside it for scale
    bpy.ops.mesh.primitive_cube_add(location=(0.0, 0.0, -4.3))  # (under it, along the same axis)
    g = bpy.context.active_object
    g.scale = (0.5, 2.2, 0.5)
    g.color = COL["ghost"] + (1.0,)
    sh = sc.display.shading
    sc.render.engine = "BLENDER_WORKBENCH"
    sh.light = "STUDIO"
    sh.color_type = "OBJECT"
    sh.show_cavity = True
    sh.cavity_type = "WORLD"
    sh.show_object_outline = True
    sh.background_type = "VIEWPORT"
    sh.background_color = (0.55, 0.55, 0.55)
    sc.render.resolution_x, sc.render.resolution_y = 900, 700
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    sc.collection.objects.link(cam)
    sc.camera = cam
    cam.data.lens = 50
    os.makedirs(shots, exist_ok=True)
    target = Vector((0.0, 0.0, -1.0))  # (Blender's frame: x, -z, y)
    for view, loc in (("front34", (-8.5, 11.0, 3.5)), ("rear34", (8.0, -11.5, 3.0)), ("side", (-14.0, 0.0, -1.0)), ("front", (0.0, 14.0, -1.0))):
        cam.location = loc
        cam.rotation_euler = (target - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
        g.hide_render = view != "side"
        sc.render.filepath = os.path.join(shots, "jump_%s.png" % view)
        bpy.ops.render.render(write_still=True)
    print("V3 JUMP SHOTS: %s" % shots)
