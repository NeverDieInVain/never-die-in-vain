"""TYPE-89 / F-15J KAGEROU pylon, DESIGN B (the Developer 2026-10-17: "try another design based off attached", the
kit-style weapon mount arm: a faceted shoulder mount plate with a hinge block, a two-link arm of chunky faceted
links with lightening holes, a clamp head with a hazard-striped grip pad). A trial: renders only, not in the game.

  mount   fixed on the shoulder: a shield-shaped faceted plate, a raised border, a boss, the first hinge's block
  arm1    the lower link: turns on the first hinge (x), carries the second
  arm2    the upper link: turns on the second hinge (x), carries the head
  head    the clamp head on the end of arm2: turns (x) to keep the gun level / on the aim; two jaws, the striped pad

Frame: metres, Godot's axes (x across, y up, -z forward); the first hinge at the origin. Each part's vertices are
relative to its own pivot. Run: blender -b --python tools/blender/k89_pylon_b.py [-- --shots=<dir>]
Out: assets/tsf/k89/src/k89_pylon_b.blend only (a trial).
"""
import bmesh
import bpy
import math
import os
import sys
from mathutils import Vector

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
L1 = 1.7  # the lower link, hinge to hinge
L2 = 1.5  # the upper link, hinge to the head's pivot
T = 0.34  # a link's thickness (x)
PIVOTS = {"mount": Vector(), "arm1": Vector(), "arm2": Vector((0, L1, 0)), "head": Vector((0, L2, 0))}
PARENT = {"arm1": "mount", "arm2": "arm1", "head": "arm2"}
bpy.ops.wm.read_factory_settings(use_empty=True)
parts = {k: [] for k in PIVOTS}
parts["gun"] = []


def add(bm, col, part):
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    out = []
    for f in bm.faces:
        a, b, c = (v.co for v in f.verts)
        for p in (a, c, b):
            out += [p.x, p.y, p.z]
    parts[part].append((col, out))


def hull(pts, col, part, bevel=0.03):
    bm = bmesh.new()
    vs = [bm.verts.new(p) for p in pts]
    res = bmesh.ops.convex_hull(bm, input=vs)
    bmesh.ops.delete(bm, geom=list({e for e in res["geom_interior"] + res["geom_unused"] if isinstance(e, bmesh.types.BMVert)}), context="VERTS")
    bmesh.ops.dissolve_limit(bm, angle_limit=0.01, verts=bm.verts[:], edges=bm.edges[:])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    if bevel > 0.0:
        sharp = [e for e in bm.edges if len(e.link_faces) == 2 and e.calc_face_angle(0.0) > math.radians(25.0)]
        bmesh.ops.bevel(bm, geom=sharp, offset=bevel, segments=1, affect="EDGES", clamp_overlap=True)
    add(bm, col, part)
    bm.free()


def slab(outline, x0, x1, col, part, bevel=0.04):
    """A faceted plate: the (y, z) outline extruded across x0..x1."""
    hull([(x, y, z) for x in (x0, x1) for (y, z) in outline], col, part, bevel)


def box(x0, x1, y0, y1, z0, z1, col, part, bevel=0.03):
    hull([(x, y, z) for x in (x0, x1) for y in (y0, y1) for z in (z0, z1)], col, part, bevel)


def prism(c, r, h, axis, col, part, sides=10, sy=1.0):
    pts = []
    for k in range(sides):
        t = 2.0 * math.pi * (k + 0.5) / sides
        a, b = r * math.cos(t), r * math.sin(t) * sy
        for e in (-h * 0.5, h * 0.5):
            pts.append({"x": (c[0] + e, c[1] + a, c[2] + b), "y": (c[0] + a, c[1] + e, c[2] + b), "z": (c[0] + a, c[1] + b, c[2] + e)}[axis])
    hull(pts, col, part, 0.0)


def holes(part, y0, y1, n, half, z=0.0, r=0.13, stretch=1.6):
    """Lightening holes either face (dark recessed ovals) down a link from y0 to y1."""
    for k in range(n):
        y = y0 + (y1 - y0) * (k + 0.5) / n
        for sx in (-1, 1):
            prism((sx * (half + 0.005), y, z), r, 0.04, "x", "groove", part, sides=10, sy=1.0 / stretch)


# --- Mount: the shield (a pentagon, its point back) lying on the shoulder under the hinge block: flat, or tilted
# MOUNT_TILT degrees down to the outside (the Developer 2026-10-17: "the mounting plate would need to be 45 degrees or
# flat to fit on"); its raised border, the boss ---------------------------------------------------------------------
ARGV = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
MOUNT_TILT = float(next((a.split("=", 1)[1] for a in ARGV if a.startswith("--tilt=")), "0"))
SHIELD = [(0.55, -0.55), (0.55, 0.45), (0.0, 0.85), (-0.55, 0.45), (-0.55, -0.55), (0.0, -0.8)]  # (u across, v along z)
_t = math.radians(MOUNT_TILT)
_U = Vector((math.cos(_t), -math.sin(_t), 0.0))
_N = Vector((math.sin(_t), math.cos(_t), 0.0))
_C = Vector((0.0, -0.42, 0.0)) + _U * 0.35  # (the shield's middle: out to the shoulder's side of the hinge)


def onplate(u, v, w):
    p = _C + _U * u + _N * w
    return (p.x, p.y, p.z + v)


hull([onplate(u, v, w) for (u, v) in SHIELD for w in (-0.12, 0.12)], "lt", "mount", 0.04)
hull([onplate(u * 0.78, v * 0.78, w) for (u, v) in SHIELD for w in (0.12, 0.16)], "lt", "mount", 0.02)  # the raised border's face
_b = onplate(0.15, 0.25, 0.2)
hull([(_b[0] + _N.x * w + r * math.cos(k * math.pi / 6) * _U.x, _b[1] + _N.y * w + r * math.cos(k * math.pi / 6) * _U.y, _b[2] + r * math.sin(k * math.pi / 6))
      for k in range(12) for (r, w) in ((0.2, -0.04), (0.2, 0.04))], "fr", "mount", 0.0)  # the boss
box(-0.4, 0.4, -0.3, 0.2, -0.32, 0.32, "fr", "mount")  # the hinge block
for sx in (-1, 1):
    box(sx * 0.2, sx * 0.4, -0.15, 0.32, -0.24, 0.24, "fr", "mount", bevel=0.0)  # its cheeks
prism((0, 0, 0), 0.2, 0.34, "x", "groove", "mount", sides=12)  # the first hinge's drum

# --- Arm1: the lower link (y up its length at rest): a faceted, waisted slab, lightening holes, a knuckle drum
# at each end -----------------------------------------------------------------------------------------------
LINK1 = [(-0.1, -0.3), (-0.1, 0.3), (0.45, 0.4), (L1 - 0.45, 0.34), (L1 + 0.1, 0.24), (L1 + 0.1, -0.24), (L1 - 0.45, -0.34), (0.45, -0.4)]
slab(LINK1, -T * 0.5, T * 0.5, "lt", "arm1")
slab([(y, z * 0.55) for (y, z) in LINK1[2:4] + LINK1[6:8]], -T * 0.5 - 0.04, T * 0.5 + 0.04, "fr", "arm1", bevel=0.02)  # the spine
holes("arm1", 0.45, L1 - 0.4, 3, T * 0.5 + 0.04)
prism((0, 0, 0), 0.24, T + 0.1, "x", "fr", "arm1", sides=12)
prism((0, L1, 0), 0.22, T + 0.12, "x", "fr", "arm1", sides=12)

# --- Arm2: the upper link, its knuckle and the head's hinge, scalloped edges (notches), holes ------------------
LINK2 = [(-0.1, -0.26), (-0.1, 0.26), (0.4, 0.34), (L2 - 0.3, 0.3), (L2 + 0.08, 0.2), (L2 + 0.08, -0.2), (L2 - 0.3, -0.3), (0.4, -0.34)]
slab(LINK2, -T * 0.5, T * 0.5, "lt", "arm2")
for y in (0.55, 0.9, 1.2):
    for sz in (-1, 1):
        box(-T * 0.5 - 0.01, T * 0.5 + 0.01, y - 0.06, y + 0.06, sz * 0.24, sz * 0.36, "groove", "arm2", bevel=0.0)  # the scallops
holes("arm2", 0.4, L2 - 0.3, 2, T * 0.5, r=0.11)
prism((0, L2, 0), 0.18, T + 0.14, "x", "fr", "arm2", sides=12)

# --- Head: the clamp head (relative to its hinge at the arm's end): a block, two jaws either side, the hazard-
# striped grip pad on top where the gun's bracket sits -------------------------------------------------------
box(-0.3, 0.3, 0.05, 0.45, -0.5, 0.5, "fr", "head")
for sx in (-1, 1):
    hull([(sx * x, y, z) for x in (0.28, 0.4) for (y, z) in ((0.05, -0.45), (0.05, 0.45), (0.7, -0.35), (0.7, 0.35))], "lt", "head")  # the jaws
box(-0.26, 0.26, 0.45, 0.52, -0.45, 0.45, "haz", "head", bevel=0.0)  # the pad
for k in range(6):
    z = -0.45 + 0.9 * (k + 0.25) / 6
    hull([(x, y, zz) for x in (-0.265, 0.265) for (y, zz) in ((0.455, z), (0.525, z + 0.06), (0.525, z + 0.12), (0.455, z + 0.06))], "groove", "head", 0.0)  # its stripes

# --- A stand-in for the gun on the head, for scale only (not exported) ----------------------------------------
box(-0.35, 0.35, 0.55, 1.55, -2.8, 1.0, "dk", "gun", bevel=0.05)
prism((0, 1.2, -3.4), 0.12, 1.3, "z", "groove", "gun", sides=8)

# --- Into Blender ------------------------------------------------------------------------------------------
COL = {"lt": (0.82, 0.8, 0.74), "dk": (0.12, 0.15, 0.24), "fr": (0.2, 0.21, 0.23), "groove": (0.06, 0.06, 0.07), "haz": (0.9, 0.5, 0.08)}
sc = bpy.context.scene
mats = {}
pivots = {}
for part in list(PIVOTS) + ["gun"]:
    e = bpy.data.objects.new("pivot_" + part, None)
    sc.collection.objects.link(e)
    e.location = Vector() if part == "gun" else Vector((PIVOTS[part].x, -PIVOTS[part].z, PIVOTS[part].y))
    pivots[part] = e
for part, par in PARENT.items():
    pivots[part].parent = pivots[par]
pivots["gun"].parent = pivots["head"]
tris = 0
for part, its in parts.items():
    by = {}
    for col, t in its:
        by.setdefault(col, []).extend(t)
    for col, t in by.items():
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
        o.parent = pivots[part]
        if part != "gun":
            tris += len(vs) // 3
SRC = os.path.join(ROOT, "assets", "tsf", "k89", "src")
os.makedirs(SRC, exist_ok=True)
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(SRC, "k89_pylon_b.blend" if MOUNT_TILT == 0.0 else "k89_pylon_b_t%d.blend" % MOUNT_TILT))
print("K89 PYLON B: %d triangles (the gun stand-in not counted)" % tris)

shots = next((a.split("=", 1)[1] for a in ARGV if a.startswith("--shots=")), "")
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
    sc.render.resolution_x, sc.render.resolution_y = 800, 700
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    sc.collection.objects.link(cam)
    sc.camera = cam
    cam.data.lens = 40
    os.makedirs(shots, exist_ok=True)
    # (Blender's x rotation: + tips the link's top toward -y, i.e. Godot's +z, back) a1 the lower link from upright,
    # a2 the upper link on it, the head kept level
    # (h: the head's own angle in the world: 0 the gun level and forward, -90 barrel down)
    for name, a1, a2, h in (("stowed", 170.0, -20.0, -90.0), ("swinging", 80.0, -60.0, -45.0), ("deployed", -30.0, -50.0, 0.0)):
        pivots["arm1"].rotation_euler = (math.radians(a1), 0, 0)
        pivots["arm2"].rotation_euler = (math.radians(a2), 0, 0)
        pivots["head"].rotation_euler = (math.radians(h - a1 - a2), 0, 0)
        bpy.context.view_layer.update()
        for vn, loc in (("side", Vector((12.0, 0.3, 0.2))), ("3q", Vector((8.0, -8.0, 4.0)))):
            tgt = Vector((0.0, 0.3, 0.2))
            cam.location = loc
            cam.rotation_euler = (tgt - loc).to_track_quat("-Z", "Y").to_euler()
            sc.render.filepath = os.path.join(shots, "pylonb_t%d_%s_%s.png" % (MOUNT_TILT, name, vn))
            bpy.ops.render.render(write_still=True)
