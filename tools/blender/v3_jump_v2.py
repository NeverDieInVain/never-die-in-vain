"""V3's jump unit VERSION 2 (version 1, the round-casing engine: v3_jump_v1.py), modelled in Blender as its own object (the Developer 2026-10-14). A hybrid rocket /
jet that can thrust out of either end. Round 4: a simpler, less busy take on
art-inbox/v3/jumpunit.webp (the Muv-Luv style units): a flattened hexagonal pod with a pointed nose
at the mounting end, a forked tail with the main nozzle in its notch (round 5: beefed up, no fin for now),
a navy panel down the outer face, version 1's intake and aerospike on top (dual-ended). (Rounds 1-3, the round-casing
engine with the long thin fins: git history, 399576ee.)

Frame: metres, Godot's axes; the pod along z (-z the nose / mounting end, +z the tail), +x its outer
side (the fin), +y its inner face (the attachment socket at (0, 0.5, SOCK -0.3) before the z scale).
Parts: engine (everything), and unitl / unitr (the game's copies, below).
Colours as V3's (lt white, dk navy, fr frame grey, groove dark, glow the exhaust); no markings.

Run: blender -b --python tools/blender/v3_jump_v2.py [-- --shots=<dir>]
Out: assets/tsf/v3/src/v3_jump_v2.blend, assets/tsf/v3/v3_jump_v2.glb (objects "<part>_<colour>"), with
     two more parts for the game, unitl / unitr: the whole unit in MechModel's unit frame (the
     exhaust along +z, the nozzle at NOZZLE_Z 2.75; local -y toward the body when it hangs: the
     socket there; the fin outward, +x on the right unit, -x on the left).
"""
import bmesh
import bpy
import math
import os
import sys
from mathutils import Vector

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, "assets", "tsf", "v3", "v3_jump_v2.glb")
L = 4.4  # the length (a thigh)

bpy.ops.wm.read_factory_settings(use_empty=True)
parts = {"engine": []}
ZS = 1.2  # the length (the Developer: a thigh +10%, then beefed up): every z scaled at the end; 5.28 m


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


# --- The unit (round 5: beefed up, no fin for now; the Developer: "a bit flat and pancake, and small")
# A deep hexagonal pod after art-inbox/v3/jumpunit.webp, simplified: a nose at the mounting end (-z)
# carrying version 1's intake and aerospike (dual-ended: it thrusts out of the top too), widest a
# little below its middle, ending in a forked tail (+z) with the main nozzle in its notch; a navy panel
# down its outer face (-y); the attachment socket on its inner face (+y) at SOCK, on the unit's pivot.
# Sizes: WK widens, DK deepens (thickness, front to back as it hangs); ZS (above) stretches the length.
WK, DK = 1.2, 1.7


def hexsec(z, hw, hh, ox=0.0, oy=0.0):
    """A hexagon at z: half width hw (the side points), half depth hh (the flat faces)."""
    return [(ox - hw, oy, z), (ox - hw * 0.62, oy - hh, z), (ox + hw * 0.62, oy - hh, z), (ox + hw, oy, z),
            (ox + hw * 0.62, oy + hh, z), (ox - hw * 0.62, oy + hh, z)]


POD = tuple((z, hw * WK, hh * DK) for (z, hw, hh) in
            ((-1.92, 0.36, 0.27), (-1.72, 0.48, 0.28), (-0.85, 0.68, 0.32), (0.55, 0.8, 0.35), (1.45, 0.76, 0.34), (1.85, 0.66, 0.31)))
hull(sum((hexsec(z, hw, hh) for (z, hw, hh) in POD), []), "lt", "engine", bevel=0.04)
# The forked tail: two prongs either side of the notch, the nozzle inside it.
for sx in (-1.0, 1.0):
    prong = hexsec(1.8, 0.24 * WK, 0.28 * DK, sx * 0.44 * WK) + hexsec(2.3, 0.17 * WK, 0.22 * DK, sx * 0.48 * WK) + [(sx * 0.48 * WK, 0.0, 2.42)]
    hull(prong, "lt", "engine", bevel=0.035)
hull(hexsec(1.82, 0.3 * WK, 0.26 * DK) + hexsec(1.95, 0.26 * WK, 0.22 * DK), "groove", "engine", bevel=0.0)  # the notch's back wall
R = 1.35  # (the nozzles and the intake: rounds, scaled between the width and the depth)
lathe([(0.2 * R, 1.92), (0.24 * R, 2.05), (0.3 * R, 2.2)], "fr", "engine", sides=14)
lathe([(0.27 * R, 2.2), (0.2 * R, 2.04), (0.16 * R, 1.95)], "groove", "engine", sides=14, inward=True)
disc(0.16 * R, 1.95, "glow", "engine", sides=14, facing=1.0)


def face_hh(z):
    """The pod's flat face's half depth at z (POD interpolated)."""
    for (z0, _, h0), (z1, _, h1) in zip(POD, POD[1:]):
        if z0 <= z <= z1:
            return h0 + (h1 - h0) * (z - z0) / (z1 - z0)
    return POD[-1][2]


# The navy panel down the outer face: long, pointed at both ends, standing just proud of the face.
panel = []
for z, hw in ((-1.25, 0.03), (-0.7, 0.26), (0.9, 0.33), (1.5, 0.07)):
    h = face_hh(z)
    panel += [(x, y, z) for x in (-hw, hw) for y in (-h - 0.03, -h + 0.05)]
hull(panel, "dk", "engine", bevel=0.014)
# The top (version 1's intake, "the aerospike look"): a round cowl on the nose, its lip, the dark duct,
# the centre aerospike cone with a glow ring round its base.
lathe([(0.3 * R, -1.78), (0.34 * R, -1.95), (0.33 * R, -2.12)], "fr", "engine", sides=16)
lathe([(0.33 * R, -2.12), (0.27 * R, -2.12)], "fr", "engine", sides=16)
lathe([(0.27 * R, -2.12), (0.25 * R, -1.92)], "groove", "engine", sides=16, inward=True)
disc(0.25 * R, -1.92, "groove", "engine", sides=16, facing=-1.0)
lathe([(0.14 * R, -1.92), (0.13 * R, -2.06), (0.07 * R, -2.26), (0.01, -2.38)], "dk", "engine", sides=12)
lathe([(0.18 * R, -1.93), (0.14 * R, -1.93)], "glow", "engine", sides=12)
# The attachment socket on the inner face, at SOCK, where the unit's pivot is (it pitches about its
# socket on the hips): a navy plate, the frame-grey boss, its dark cap. SY: the cap's face.
SOCK = -(2.75 - 2.2 * ZS) / ZS
FH = face_hh(SOCK)
hull(hexsec(SOCK - 0.42, 0.34, 0.05, 0.0, FH - 0.02) + hexsec(SOCK + 0.42, 0.38, 0.05, 0.0, FH),  "dk", "engine", bevel=0.02)
prism((0.0, FH + 0.15, SOCK), 0.22, 0.22, "y", "fr", "engine", sides=12)
prism((0.0, FH + 0.27, SOCK), 0.14, 0.05, "y", "groove", "engine", sides=12, bevel=0.0)
SY = FH + 0.29
# (No fin for now: the Developer. Round 4's swept fin with its flap: git history, 3a36046a.)

# --- The game's units: the whole unit in MechModel's unit frame, per side ------------------------
# (x, y, z) -> (s * x, -y, z + NZ): the socket's face to the body (-y), the fin out (s), the nozzle's
# exit at NOZZLE_Z. A mirror (s = 1: y flipped alone) turns the triangles' winding: put back.
NZ = 2.75 - 2.2 * ZS  # (the nozzle's exit, modelled at z 2.2, to MechModel.NOZZLE_Z)
# The socket sits on the unit's pivot (MechV3 puts the pivot on the hips' back, the Developer), with the
# nozzle still at NOZZLE_Z: SOCK is modelled where SOCK * ZS + NZ is 0, and its cap face is moved onto
# the pivot (y 0).
for side, name in ((-1.0, "unitl"), (1.0, "unitr")):
    parts[name] = []
    flip = side > 0.0  # (one axis mirrored)
    for src in ("engine",):
        for col, t in parts[src]:
            out = []
            for i in range(0, len(t), 9):
                tri = [(side * t[i + 3 * j], SY - t[i + 3 * j + 1], t[i + 3 * j + 2] + NZ) for j in range(3)]
                if flip:
                    tri = [tri[0], tri[2], tri[1]]
                for p in tri:
                    out += list(p)
            parts[name].append((col, out))

# --- Into Blender ------------------------------------------------------------------------------
COL = {"lt": (0.82, 0.8, 0.74), "dk": (0.12, 0.15, 0.24), "fr": (0.2, 0.21, 0.23), "groove": (0.06, 0.06, 0.07),
       "glow": (1.0, 0.55, 0.25), "ghost": (0.5, 0.5, 0.5)}
PIVOT = {}  # (all modelled in place)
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
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(SRC, "v3_jump_v2.blend"))
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", export_apply=True, export_normals=True, export_materials="EXPORT")
print("V3 JUMP: %s (%d triangles)" % (OUT, tris))

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
shots = next((a.split("=", 1)[1] for a in argv if a.startswith("--shots=")), "")
if shots:
    # The preview stands the unit up as it hangs on a TSF (nose up, its outer face to the camera, as
    # the reference's), a grey 4.4 m thigh stand-in beside it for scale.
    rig = bpy.data.objects.new("hang", None)
    sc.collection.objects.link(rig)
    for o in list(sc.objects):
        if o.type == "MESH":
            o.parent = rig
            if o.name.startswith("unit"):
                o.hide_render = True  # (the game's copies)
    rig.rotation_euler = (math.pi * 0.5, 0.0, 0.0)
    bpy.ops.mesh.primitive_cube_add(location=(-2.6, 0.0, 0.0))
    g = bpy.context.active_object
    g.scale = (0.5, 0.5, 2.2)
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
    target = Vector((0.4, 0.0, 0.0))
    for view, loc in (("outer", (0.4, 13.0, 0.0)), ("outer34", (7.0, 10.0, 3.0)), ("side", (13.0, 0.0, 0.0)), ("inner34", (-6.0, -10.0, -2.5))):
        cam.location = loc
        cam.rotation_euler = (target - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
        g.hide_render = view not in ("outer", "side")
        sc.render.filepath = os.path.join(shots, "jump_%s.png" % view)
        bpy.ops.render.render(write_still=True)
    print("V3 JUMP SHOTS: %s" % shots)
