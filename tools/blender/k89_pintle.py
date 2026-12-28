"""TYPE-89 / F-15J KAGEROU (style "k89", the Developer 2026-10-14): saved as its own model from V3 at
e09d4a78, the default TSF from then on. This is its own copy of tools/blender/v3_pintle.py; edit this one for the
Kagerou (V3's stays as it was). Out: assets/tsf/k89/.
"""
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
OUT = os.path.join(ROOT, "assets", "tsf", "k89", "k89_pintle.glb")
KNUCKLE_2 = Vector((0, 0, 0.5))  # the second hinge, on the knuckle
PLATE_L = 2.4
# THE TELESCOPING RAIL (the Developer 2026-10-17: the white plate sliding forward made no sense; "maybe the black
# rail needs raising and making a separate articulating piece"): "prail", the dark rail, raised in a guide channel
# on the plate's top, runs forward out of it (MechV3.pose_t87); the slide (the clamps' carriage) rides along it.
RAIL_AT = Vector((0, 0.24, 0))  # the rail's pivot on the plate (its underside; clear of the knuckle's drum)
RAIL_Z = (-0.65, 2.85)  # its length along z, from its pivot
SLIDE_AT = Vector((0, 0.2, 1.2))  # the slide's rest place on the rail (its top face; z: along the rail)
PIN_TOP = 0.58  # the weapon's seat above the slide's pivot (2026-10-17: up for the posts' drum, below; 2026-10-18: the drum lower)
PIN_DZ = 0.4  # the pins at z +-PIN_DZ on the slide
JAW_W = 0.3  # the clamps' jaws at rest, +-JAW_W across (adjustable: MechV3.pose_pintle's jaw)
# THE CLAMP POSTS (the Developer 2026-10-17: "each gripper clamp can telescope up a small amount to allow for pitch / yaw
# when aiming"): the carriage carries a turntable ("turn", yaw) with a sleeve for each clamp's post; the posts
# ("postf" front, "postr" rear: the tube, the crossbar on a hinge at its top) telescope up out of their sleeves
# independently (MechV3.pose_t87: up to POST_EXT) as the gun pitches.
TURN_AT = Vector((0, 0.18, 0))  # the turntable's pivot on the slide (the carriage's top face)
POST_EXT = 0.34  # m a post can rise (2026-10-18: the gun's pitch held to 20 degrees, the rail levelled in NOE: 0.33)
# (2026-10-17, the Developer: "improve the telescopey bits so they don't clip": the tubes reached down into the rail and
# swung through it as the turntable turned, and the heads and jaws dipped into the turntable aimed. The turntable is a
# drum DRUM_H tall; each post telescopes in two stages inside it: an outer stage ("stagef" / "stager") rising half the
# post's rise, the post's inner tube the rest; both slide fore and aft a little in a slotted gland, following the clamp)
DRUM_H = 0.28
# THE CARRIER (the Developer 2026-10-17: the whole white plate sliding forward kept, "adapt the hinge mechanism so such a
# thing would look plausible"): the second hinge carries a guide sleeve, "carrier", folding with the plate; the plate
# slides through it on tracks down its sides (rollers in the carrier's cheeks) till its end stop catches it.
PIVOTS = {"base": Vector(), "knuckle": Vector(), "carrier": KNUCKLE_2, "plate": Vector(), "prail": RAIL_AT, "slide": SLIDE_AT,
          "pins": Vector(), "turn": TURN_AT, "stagef": Vector((0, DRUM_H, -PIN_DZ)), "stager": Vector((0, DRUM_H, PIN_DZ)),
          "postf": Vector((0, PIN_TOP - TURN_AT.y, -PIN_DZ)), "postr": Vector((0, PIN_TOP - TURN_AT.y, PIN_DZ)),
          "headf": Vector((0, -0.05, 0)), "headr": Vector((0, -0.05, 0)),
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
box(-0.38, 0.38, -0.62, -0.28, -0.45, 0.15, "fr", "base")  # (2026-10-18, clipping: its top under the first drum, its back short of the carrier)
box(-0.42, 0.42, -0.5, -0.3, -0.55, 0.1, "lt", "base")
for sx in (-1, 1):
    box(sx * 0.24, sx * 0.36, -0.3, 0.22, -0.22, 0.22, "fr", "base", bevel=0.0)

# --- Knuckle: the first drum, a link, the second drum ---------------------------------------------------
prism((0, 0, 0), 0.26, 0.46, "x", "groove", "knuckle", sides=12)
hull([(x, y, z) for x in (-0.2, 0.2) for (y, z) in ((0.2, 0.0), (-0.2, 0.0), (0.2, KNUCKLE_2.z), (-0.2, KNUCKLE_2.z))], "dk", "knuckle")
prism((0, 0, KNUCKLE_2.z), 0.24, 0.5, "x", "groove", "knuckle", sides=12)

# --- Plate (relative to the second hinge): the long flat pylon plate running back, a navy rail down its
# top for the slide, a stop block at its end ----------------------------------------------------------------
# --- Carrier (relative to the second hinge): the cheeks round the knuckle's drum and either side of the plate, a
# bridge under it, the rollers that run in its tracks, the hinge's bosses ------------------------------------------
for sx in (-1, 1):
    box(sx * 0.26, sx * 0.38, -0.52, 0.2, -0.25, 0.5, "fr", "carrier")  # (its front just past the base's cheeks)
    prism((sx * 0.4, 0, 0), 0.17, 0.06, "x", "groove", "carrier", sides=12)  # the hinge's boss
    for z in (0.26, 0.42):  # (behind the knuckle's drum)
        prism((sx * 0.235, -0.21, z), 0.07, 0.05, "x", "groove", "carrier", sides=8)  # a roller in the track
box(-0.38, 0.38, -0.54, -0.42, -0.25, 0.5, "fr", "carrier")  # the bridge under the plate

box(-0.17, 0.17, -0.36, 0.16, 0.05, PLATE_L, "lt", "plate")
for sx in (-1, 1):
    box(sx * 0.17, sx * 0.215, -0.3, -0.12, 0.0, PLATE_L, "dk", "plate", bevel=0.0)  # the tracks the carrier's rollers run in
for sx in (-1, 1):
    box(sx * 0.13, sx * 0.2, 0.16, 0.34, 0.3, PLATE_L - 0.1, "dk", "plate", bevel=0.0)  # the guide channel's lips (the rail runs between)
    box(sx * 0.13, sx * 0.25, 0.08, 0.36, 0.25, 0.62, "fr", "plate", bevel=0.0)  # the front guide's cheeks (low: the carriage passes over)
    prism((sx * 0.16, 0.3, 0.44), 0.06, 0.05, "x", "groove", "plate", sides=8)  # a guide roller's axle in each cheek (clear of the rail)
box(-0.22, 0.22, -0.4, 0.16, PLATE_L - 0.05, PLATE_L + 0.3, "dk", "plate")  # the end stop (under the rail)

# --- The rail (relative to its pivot on the plate): a dark beam, notched down its sides (the kit's segmented
# rail), a nose with a roller at the front, a stop cap at the back that the guide's cheeks catch ------------
box(-0.12, 0.12, 0.0, 0.2, RAIL_Z[0], RAIL_Z[1], "dk", "prail")
for z in [RAIL_Z[0] + 0.25 + 0.4 * k for k in range(8)]:
    for sx in (-1, 1):
        box(sx * 0.105, sx * 0.121, 0.05, 0.15, z - 0.08, z + 0.08, "groove", "prail", bevel=0.0)  # the notches (recessed: clear of the lips)
box(-0.1, 0.1, 0.02, 0.18, RAIL_Z[0] - 0.12, RAIL_Z[0], "fr", "prail", bevel=0.0)  # the nose
prism((0, 0.1, RAIL_Z[0] - 0.06), 0.07, 0.26, "x", "groove", "prail", sides=8)  # its roller
box(-0.17, 0.17, -0.06, 0.24, RAIL_Z[1], RAIL_Z[1] + 0.15, "fr", "prail")  # the stop cap
for z in (0.6, 1.3, 2.0):
    box(-0.18, 0.18, -0.26, -0.12, z - 0.12, z + 0.12, "groove", "plate", bevel=0.0)  # lightening slots

# --- Slide (relative to its pivot on the rail): the carrier, the two locking pins up -----------------------
box(-0.24, 0.24, 0.0, 0.18, -0.55, 0.55, "fr", "slide")  # (on the rail, not sunk in it: the clash check)
# --- The fixed pins (relative to the slide, the build before the drum: 2026-10-18, the Developer: the sword's pylon
# "should be using it as built previously ... it wouldn't need the big ugly circular turntable"): the two locking pins
# up, a clamp crossbar on each pin's top, a lead screw through it. MechV3 shows these on a pylon with no gun on it (the
# sword's, an empty one) and the drum, posts and heads on a gun's.
OLD_PIN_TOP = 0.42
for z in (-PIN_DZ, PIN_DZ):
    prism((0, 0.3, z), 0.07, 0.24, "y", "lt", "pins", sides=8)
    prism((0, 0.18, z), 0.12, 0.04, "y", "dk", "pins", sides=8)
    box(-0.6, 0.6, OLD_PIN_TOP - 0.1, OLD_PIN_TOP, z - 0.1, z + 0.1, "dk", "pins", bevel=0.0)
    prism((0, OLD_PIN_TOP - 0.05, z + 0.13), 0.035, 1.2, "x", "groove", "pins", sides=6)

# --- The turntable (relative to its pivot on the carriage's top): a disc, a sleeve standing up for each post -
# (2026-10-18, the Developer: "narrow the drum anyway, sleek it up": a lozenge, long fore and aft over the two posts
# and narrow across, tapering to the top; a small round bearing under it)
def lozenge(rx0, rz0, rx1, rz1, y0, y1, col, part, sides=20):
    pts = []
    for k in range(sides):
        t = 2.0 * math.pi * (k + 0.5) / sides
        pts.append((rx0 * math.cos(t), y0, rz0 * math.sin(t)))
        pts.append((rx1 * math.cos(t), y1, rz1 * math.sin(t)))
    hull(pts, col, part, 0.02)


lozenge(0.22, 0.7, 0.16, 0.66, 0.03, DRUM_H, "dk", "turn")  # the housing
prism((0, 0.02, 0), 0.24, 0.04, "y", "groove", "turn", sides=14)  # its bearing ring
for z in (-PIN_DZ, PIN_DZ):
    for sz in (-1, 1):
        box(-0.12, 0.12, DRUM_H, DRUM_H + 0.02, z + sz * 0.16, z + sz * 0.19, "groove", "turn", bevel=0.0)  # the slotted gland's ends
    for sx in (-1, 1):
        box(sx * 0.105, sx * 0.12, DRUM_H, DRUM_H + 0.02, z - 0.16, z + 0.16, "groove", "turn", bevel=0.0)  # its sides

# --- The posts' outer stages (relative to their tops, flush with the drum's top at rest): a wide tube ------------
for part in ("stagef", "stager"):
    prism((0, -(DRUM_H - 0.06) * 0.5, 0), 0.095, DRUM_H - 0.06, "y", "fr", part, sides=10)  # (its foot clear of the bearing)
    prism((0, -0.012, 0), 0.105, 0.024, "y", "groove", part, sides=10)  # its lip

# --- The posts (relative to their pivots, the crossbar's top): the tube (long enough to stay in its sleeve at
# POST_EXT), the hinge, the clamp's crossbar the jaws ride along (x), a lead screw through it --------------------
for part in ("postf", "postr"):
    prism((0, -0.23, 0), 0.065, 0.18, "y", "lt", part, sides=8)  # the inner tube, down inside its stage (upright: the head hinges)
    prism((0, -0.12, 0), 0.035, 0.04, "y", "groove", part, sides=8)  # its neck up to the hinge

# --- The heads (relative to their hinge, on the post's neck): the clamp's crossbar the jaws ride along (x), a lead
# screw through it; they tilt with the gun, the posts' tubes stay upright -----------------------------------------
for part in ("headf", "headr"):
    box(-0.6, 0.6, -0.05, 0.05, -0.1, 0.1, "dk", part, bevel=0.0)
    prism((0, 0.0, 0.13), 0.035, 1.2, "x", "groove", part, sides=6)
    prism((0, 0.0, 0), 0.03, 0.16, "x", "groove", part, sides=8)  # the hinge pin (through the crossbar)

# --- Jaws (relative to their pivots on the crossbars): one finger on each clamp per side, the two moving
# together across (x): the grip's width ---------------------------------------------------------------
for sx, part in ((-1, "jawl"), (1, "jawr")):
    for z in (-PIN_DZ, PIN_DZ):
        box(-0.09, 0.09, -0.09, 0.02, z - 0.14, z + 0.14, "fr", part, bevel=0.0)  # the slider round the bar
        hull([(sx * x, y, zz) for x in (-0.02, 0.1) for (y, zz) in ((0.0, z - 0.16), (0.0, z + 0.16), (0.48, z - 0.12), (0.48, z + 0.12))], "lt", part)
        box(-sx * 0.04, sx * 0.0, 0.08, 0.42, z - 0.1, z + 0.1, "groove", part, bevel=0.0)  # the grip pad

# --- Into Blender ------------------------------------------------------------------------------------
COL = {"lt": (0.82, 0.8, 0.74), "dk": (0.12, 0.15, 0.24), "fr": (0.2, 0.21, 0.23), "groove": (0.06, 0.06, 0.07)}
PARENT = {"knuckle": "base", "carrier": "knuckle", "plate": "carrier", "prail": "plate", "slide": "prail", "pins": "slide", "turn": "slide", "stagef": "turn", "stager": "turn", "postf": "turn", "postr": "turn", "headf": "postf", "headr": "postr",
          "jawl": "slide", "jawr": "slide"}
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
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(SRC, "k89_pintle.blend"))
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", export_apply=True, export_normals=True, export_materials="EXPORT")
print("K89 PINTLE: %s (%d triangles)" % (OUT, tris))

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
    for name, a1, run in (("deployed", 0.0, 0.0), ("stowed", 45.0, 0.0), ("deployed_out", 0.0, 2.4)):
        pivots["knuckle"].rotation_euler = (math.radians(-a1), 0, 0)
        pivots["carrier"].rotation_euler = (math.radians(-a1), 0, 0)
        pivots["plate"].location = gpos(Vector((0, 0, -run)))  # (run forward through the carrier: MechV3.pose_t87)
        bpy.context.view_layer.update()
        loc = Vector((7.5, -1.5 + run * 0.5, 1.6))
        tgt = Vector((0.0, -1.0 + run * 0.5, -0.9 if a1 else 0.0))
        cam.location = loc
        cam.rotation_euler = (tgt - loc).to_track_quat("-Z", "Y").to_euler()
        sc.render.filepath = os.path.join(shots, "pylon_%s.png" % name)
        bpy.ops.render.render(write_still=True)
