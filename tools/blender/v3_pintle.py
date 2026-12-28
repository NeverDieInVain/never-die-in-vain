"""V3's pintle mount (weapon pylon), round 2 (the Developer 2026-10-14): redesigned after
art-inbox/v3/mountpylon.webp (the Type-74 sword pylon deployment sequence). One on top of each shoulder:

  base     fixed on the shoulder, behind the white chest plate: a block carrying the first hinge
  knuckle  the double knuckle: turns on the first hinge (x), carries the second
  plate    the long flat pylon plate: turns on the second hinge (x); at rest (deployed) it lies
           horizontal, running back from the hinge; stowed it hangs straight down behind the shoulder
  slide    the carrier riding along the plate's top (z: the sliding rail), two locking pins standing up
           out of it: a weapon's own bracket drops onto them (the sword's: v3_sword.py); on each pin's
           top a clamp crossbar
  jawl/r   the clamps' jaws, one finger per clamp each side, sliding across (x) on the crossbars: the
           grip's width, adjustable (the Developer)

Frame: metres, Godot's axes (x across, y up, -z forward), in the deployed rest pose: the first hinge at
the origin. Pivots (each part's vertices relative to its own): knuckle (0, 0, 0), plate KNUCKLE_2 on the
knuckle, slide SLIDE_AT on the plate. The weapon sits on the slide at (0, PIN_TOP, 0).
Colours as V3's (lt white, dk navy, fr frame grey, groove dark); no markings.
(Round 1, the rail / carriage / arm / jaw gripper: git history, 6c09a317.)

Run: blender -b --python tools/blender/v3_pintle.py [-- --shots=<dir>]
Out: assets/tsf/v3/src/v3_pintle.blend, assets/tsf/v3/v3_pintle.glb (objects "<part>_<colour>").
"""
import bmesh
import bpy
import math
import os
import sys
from mathutils import Vector

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, "assets", "tsf", "v3", "v3_pintle.glb")
KNUCKLE_2 = Vector((0, 0, 0.5))  # the second hinge, on the knuckle
PLATE_L = 2.4
SLIDE_AT = Vector((0, 0.24, 1.2))  # the slide's rest place on the plate (its top face; z: along the rail)
PIN_TOP = 0.42  # the weapon's seat above the slide's pivot
PIN_DZ = 0.4  # the pins at z +-PIN_DZ on the slide
JAW_W = 0.3  # the clamps' jaws at rest, +-JAW_W across (adjustable: MechV3.pose_pintle's jaw)
PIVOTS = {"base": Vector(), "knuckle": Vector(), "plate": KNUCKLE_2, "slide": SLIDE_AT,
          "jawl": Vector((-JAW_W, PIN_TOP, 0)), "jawr": Vector((JAW_W, PIN_TOP, 0))}
bpy.ops.wm.read_factory_settings(use_empty=True)
parts = {k: [] for k in PIVOTS}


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
    ext = max((max(v.co[k] for v in bm.verts) - min(v.co[k] for v in bm.verts)) for k in range(3))
    if bevel > 0.0 and ext >= 0.5:  # (the trim pass's rules)
        sharp = [e for e in bm.edges if len(e.link_faces) == 2 and e.calc_face_angle(0.0) > math.radians(25.0)]
        bmesh.ops.bevel(bm, geom=sharp, offset=bevel, segments=1, affect="EDGES", clamp_overlap=True)
    add(bm, col, part)
    bm.free()


def box(x0, x1, y0, y1, z0, z1, col, part, bevel=0.03):
    hull([(x, y, z) for x in (x0, x1) for y in (y0, y1) for z in (z0, z1)], col, part, bevel)


def prism(c, r, h, axis, col, part, sides=10):
    pts = []
    for k in range(sides):
        t = 2.0 * math.pi * (k + 0.5) / sides
        a, b = r * math.cos(t), r * math.sin(t)
        for e in (-h * 0.5, h * 0.5):
            pts.append({"x": (c[0] + e, c[1] + a, c[2] + b), "y": (c[0] + a, c[1] + e, c[2] + b), "z": (c[0] + a, c[1] + b, c[2] + e)}[axis])
    hull(pts, col, part, 0.0)


# --- Base: a block on the shoulder under the first hinge, a white cover, the hinge's cheeks -------------
box(-0.38, 0.38, -0.62, -0.2, -0.45, 0.3, "fr", "base")
box(-0.42, 0.42, -0.5, -0.24, -0.55, 0.12, "lt", "base")
for sx in (-1, 1):
    box(sx * 0.24, sx * 0.36, -0.3, 0.22, -0.22, 0.22, "fr", "base", bevel=0.0)

# --- Knuckle: the first drum, a link, the second drum ---------------------------------------------------
prism((0, 0, 0), 0.26, 0.46, "x", "groove", "knuckle", sides=12)
hull([(x, y, z) for x in (-0.2, 0.2) for (y, z) in ((0.2, 0.0), (-0.2, 0.0), (0.2, KNUCKLE_2.z), (-0.2, KNUCKLE_2.z))], "dk", "knuckle")
prism((0, 0, KNUCKLE_2.z), 0.24, 0.5, "x", "groove", "knuckle", sides=12)

# --- Plate (relative to the second hinge): the long flat pylon plate running back, a navy rail down its
# top for the slide, a stop block at its end ----------------------------------------------------------------
for sx in (-1, 1):
    box(sx * 0.16, sx * 0.3, -0.24, 0.16, -0.3, 0.2, "fr", "plate", bevel=0.0)  # (the hinge's cheeks)
box(-0.17, 0.17, -0.36, 0.16, 0.05, PLATE_L, "lt", "plate")
box(-0.1, 0.1, 0.16, 0.24, 0.2, PLATE_L - 0.2, "dk", "plate", bevel=0.0)  # the rail
box(-0.22, 0.22, -0.4, 0.3, PLATE_L - 0.05, PLATE_L + 0.3, "dk", "plate")  # the end stop
for z in (0.6, 1.3, 2.0):
    box(-0.18, 0.18, -0.26, -0.12, z - 0.12, z + 0.12, "groove", "plate", bevel=0.0)  # lightening slots

# --- Slide (relative to its pivot on the rail): the carrier, the two locking pins up -----------------------
box(-0.24, 0.24, -0.04, 0.18, -0.55, 0.55, "fr", "slide")
for z in (-PIN_DZ, PIN_DZ):
    prism((0, 0.3, z), 0.07, 0.24, "y", "lt", "slide", sides=8)
    prism((0, 0.18, z), 0.12, 0.04, "y", "dk", "slide", sides=8)
    # the clamp on the pin's top: a crossbar the jaws ride along (x), a lead screw through it
    box(-0.6, 0.6, PIN_TOP - 0.1, PIN_TOP, z - 0.1, z + 0.1, "dk", "slide", bevel=0.0)
    prism((0, PIN_TOP - 0.05, z + 0.13), 0.035, 1.2, "x", "groove", "slide", sides=6)

# --- Jaws (relative to their pivots on the crossbars): one finger on each clamp per side, the two moving
# together across (x): the grip's width ---------------------------------------------------------------
for sx, part in ((-1, "jawl"), (1, "jawr")):
    for z in (-PIN_DZ, PIN_DZ):
        box(-0.09, 0.09, -0.12, 0.02, z - 0.14, z + 0.14, "fr", part, bevel=0.0)  # the slider round the bar
        hull([(sx * x, y, zz) for x in (-0.02, 0.1) for (y, zz) in ((0.0, z - 0.16), (0.0, z + 0.16), (0.48, z - 0.12), (0.48, z + 0.12))], "lt", part)
        box(-sx * 0.04, sx * 0.0, 0.08, 0.42, z - 0.1, z + 0.1, "groove", part, bevel=0.0)  # the grip pad

# --- Into Blender ------------------------------------------------------------------------------------
COL = {"lt": (0.82, 0.8, 0.74), "dk": (0.12, 0.15, 0.24), "fr": (0.2, 0.21, 0.23), "groove": (0.06, 0.06, 0.07)}
PARENT = {"knuckle": "base", "plate": "knuckle", "slide": "plate", "jawl": "slide", "jawr": "slide"}
sc = bpy.context.scene
mats = {}


def gpos(v):
    return Vector((v.x, -v.z, v.y))


pivots = {}
for part in PIVOTS:
    e = bpy.data.objects.new("pivot_" + part, None)
    sc.collection.objects.link(e)
    e.location = gpos(PIVOTS[part])
    pivots[part] = e
for part, par in PARENT.items():
    pivots[part].parent = pivots[par]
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
        tris += len(vs) // 3
SRC = os.path.join(os.path.dirname(OUT), "src")
os.makedirs(SRC, exist_ok=True)
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(SRC, "v3_pintle.blend"))
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", export_apply=True, export_normals=True, export_materials="EXPORT")
print("V3 PINTLE: %s (%d triangles)" % (OUT, tris))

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
    sc.render.resolution_x, sc.render.resolution_y = 900, 700
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    sc.collection.objects.link(cam)
    sc.camera = cam
    cam.data.lens = 50
    os.makedirs(shots, exist_ok=True)
    for name, a1 in (("deployed", 0.0), ("stowed", 45.0)):
        pivots["knuckle"].rotation_euler = (math.radians(-a1), 0, 0)
        pivots["plate"].rotation_euler = (math.radians(-a1), 0, 0)
        bpy.context.view_layer.update()
        loc = Vector((5.5, -3.0, 2.0))
        tgt = Vector((0.0, -1.0, -0.6 if a1 else 0.0))
        cam.location = loc
        cam.rotation_euler = (tgt - loc).to_track_quat("-Z", "Y").to_euler()
        sc.render.filepath = os.path.join(shots, "pylon_%s.png" % name)
        bpy.ops.render.render(write_still=True)
