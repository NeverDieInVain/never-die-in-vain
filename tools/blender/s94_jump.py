"""TSF-TYPE 94 SHIRANUI's jump units (style "s94", the Developer 2026-10-20): a copy of the Kagerou's
(tools/blender/k89_jump.py) with the sheet's fin: a subdued wingblade down each unit's outer side, swept back
past the nozzle. S94_JUMP_PLAIN=1 builds the far-off LOD (no detail pass, the fin kept: the silhouette holds).
Out: assets/tsf/s94/s94_jump.glb (s94_jump_plain.glb).
"""
"""V3's jump unit VERSION 3 (the Developer 2026-10-14: recreated closely from art-inbox/v3/jumpunit.webp;
version 1 the round-casing engine, v3_jump_v1.py; version 2 the simplified pod, v3_jump_v2.py), modelled
in Blender as its own object. A hybrid rocket / jet that thrusts out of either end: a long angular pod
with a ridge down its outer face, flaring into a stepped forked foot with the main nozzle in the notch,
version 1's intake and aerospike on top; three navy lozenge panels down the ridge; no fin for now.

Frame: metres, Godot's axes; the pod along z (-z the top / intake, +z the bottom / main nozzle), +x
its outer side, -y its outer face, +y its inner face (the socket at SOCK, the unit's pivot).
Colours as V3's (lt white, dk navy, fr frame grey, groove dark, glow the exhaust); no markings.

Run: blender -b --python tools/blender/v3_jump_v3.py [-- --shots=<dir>]
Out: assets/tsf/v3/src/v3_jump_v3.blend, assets/tsf/v3/v3_jump_v3.glb (objects "<part>_<colour>"), with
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
PLAIN = os.environ.get("S94_JUMP_PLAIN", "0") == "1"
OUT = os.path.join(ROOT, "assets", "tsf", "s94", "s94_jump_plain.glb" if PLAIN else "s94_jump.glb")
SKIP = False  # (the detail pass skipped)
FIN = False  # (building the fin: the plain LOD keeps only this, added to the Kagerou's plain pod, k89_jump_plain.glb)
L = 4.4  # the length (a thigh)

bpy.ops.wm.read_factory_settings(use_empty=True)
parts = {"engine": []}
ZS = 1.2  # the length (the Developer: a thigh +10%, then beefed up): every z scaled at the end; 5.28 m


def add(bm, col, part):
    if SKIP or (PLAIN and not FIN):
        return  # (the plain LOD: only the fin, on the Kagerou's plain pod)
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
    # (Trim pass, as v3_torso.py: no bevel on a small part, and only the sharp edges bevelled.)
    ext = max((max(v.co[k] for v in bm.verts) - min(v.co[k] for v in bm.verts)) for k in range(3))
    if bevel > 0.0 and ext >= 0.5:
        sharp = [e for e in bm.edges if len(e.link_faces) == 2 and e.calc_face_angle(0.0) > math.radians(25.0)]
        bmesh.ops.bevel(bm, geom=sharp, offset=bevel, segments=1, affect="EDGES", clamp_overlap=True)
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


def lathe(profile, col, part, sides=12, inward=False):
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


def disc(r, z, col, part, sides=12, facing=1.0):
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


# --- The unit (version 3: recreated closely from art-inbox/v3/jumpunit.webp, the Developer) -------
# A long angular pod: a raised ridge down its outer face (-y) between two facets, a flat inner face
# (+y); narrow toward the top (-z: version 1's intake and aerospike, the Developer's), a slight
# waist, then flaring toward the bottom, more on its outer side (+x), into a broad foot ending in a
# stepped fork (the outer prong longer) with the main nozzle in the notch; three stacked navy lozenge
# panels down the ridge. No fin for now (the Developer). The socket on the inner face at SOCK.


def sec(z, hw, hh, ox=0.0, ridge=0.16):
    """The pod's section at z: half width hw about ox, the outer face's flank at -hh and its ridge a
    further `ridge` out, the inner face flat at +0.8 hh."""
    return [(ox - hw, 0.0, z), (ox - hw * 0.62, -hh, z), (ox, -hh - ridge, z), (ox + hw * 0.62, -hh, z), (ox + hw, 0.0, z),
            (ox + hw * 0.7, hh * 0.8, z), (ox - hw * 0.7, hh * 0.8, z)]


# (z, half width, half depth, x offset, ridge) down the pod
PROF = ((-2.0, 0.36, 0.34, 0.0, 0.05), (-1.65, 0.5, 0.46, 0.0, 0.12), (-0.8, 0.6, 0.54, 0.0, 0.17), (0.4, 0.58, 0.56, 0.02, 0.18),
        (0.95, 0.63, 0.57, 0.06, 0.17), (1.3, 0.76, 0.56, 0.15, 0.15), (1.6, 0.86, 0.52, 0.22, 0.12), (1.9, 0.82, 0.46, 0.22, 0.08),
        (2.08, 0.62, 0.36, 0.14, 0.04))
for pa, pb in zip(PROF, PROF[1:]):  # (segment by segment: the waist and the foot's flare stay concave)
    hull(sec(*pa) + sec(*pb), "lt", "engine", bevel=0.0)
# The fork at the bottom, aerodynamic (the Developer): two tapered, swept wedge prongs either side of
# the nozzle, the outer one longer, continuing the foot's flare and thinning to a rounded edge.
outer = [(x, y, 1.55) for x in (0.42, 1.06) for y in (-0.5, 0.42)] + [(x, y, 2.0) for x in (0.5, 1.02) for y in (-0.36, 0.3)]     + [(x, y, 2.58) for x in (0.7, 0.92) for y in (-0.14, 0.1)]
hull(outer, "lt", "engine", bevel=0.05)
inner = [(x, y, 1.75) for x in (-0.66, -0.32) for y in (-0.44, 0.38)] + [(x, y, 2.32) for x in (-0.54, -0.4) for y in (-0.14, 0.1)]
hull(inner, "lt", "engine", bevel=0.045)
R = 1.35
lathe([(0.2 * R, 1.98), (0.24 * R, 2.08), (0.3 * R, 2.2)], "fr", "engine", sides=12)
# The nozzle's inside (the Developer 2026-10-20: looking up into it was the pod's white cap): a dark throat
# plate sealing the cap off, the inner wall funnelling in to it with two cooling rings, the glowing throat
# ring, a central exhaust plug, four vanes across the bell; all heat-weathered metal (MechV3.MAT_HOT).
lathe([(0.27 * R, 2.2), (0.22 * R, 2.15), (0.17 * R, 2.1)], "groove", "engine", sides=12, inward=True)
disc(0.18 * R, 2.095, "groove", "engine", sides=12, facing=1.0)  # the throat plate, over the cap
lathe([(0.17 * R, 2.1), (0.11 * R, 2.1)], "glow", "engine", sides=12)  # (a ring: the throat glowing round the plug)
for zr, rr in ((2.135, 0.215 * R), (2.17, 0.245 * R)):  # the cooling rings, standing proud of the wall
    lathe([(rr, zr - 0.008), (rr - 0.025, zr), (rr, zr + 0.008)], "fr", "engine", sides=12, inward=True)
lathe([(0.105 * R, 2.1), (0.09 * R, 2.14), (0.05 * R, 2.18), (0.012, 2.2)], "fr", "engine", sides=12)  # the plug
for k in range(4):  # the vanes, from the plug out to the wall
    a_ = math.pi * 0.25 + k * math.pi * 0.5
    c_, s_ = math.cos(a_), math.sin(a_)
    hull([(c_ * r_ - s_ * w_, s_ * r_ + c_ * w_, z_) for r_ in (0.08 * R, 0.2 * R) for w_ in (-0.012, 0.012) for z_ in (2.1, 2.15)],
         "fr", "engine", bevel=0.0)
# (The nozzle sits in the notch, centred on x 0.06.)


def ridge_y(z):
    """The outer face's ridge (y) at z, PROF interpolated."""
    for a, b in zip(PROF, PROF[1:]):
        if a[0] <= z <= b[0]:
            t = (z - a[0]) / (b[0] - a[0])
            return -((a[2] + a[4]) * (1 - t) + (b[2] + b[4]) * t)
    return -(PROF[-1][2] + PROF[-1][4])


def ridge_x(z):
    for a, b in zip(PROF, PROF[1:]):
        if a[0] <= z <= b[0]:
            t = (z - a[0]) / (b[0] - a[0])
            return a[3] * (1 - t) + b[3] * t
    return PROF[-1][3]


def prof_at(z):
    """(half width, half depth, x offset, ridge) at z, PROF interpolated."""
    for a, b in zip(PROF, PROF[1:]):
        if a[0] <= z <= b[0]:
            t = (z - a[0]) / (b[0] - a[0])
            return tuple(a[k] * (1 - t) + b[k] * t for k in range(1, 5))
    return PROF[-1][1:]


def face_pt(z, u, lift):
    """A point on the outer face at z, u across from the ridge (on its facets), lifted off it."""
    hw, hh, ox, rg = prof_at(z)
    u = max(-hw * 0.6, min(hw * 0.6, u))
    return (ox + u, -(hh + rg) + rg * abs(u) / (hw * 0.62) - lift, z)


# (No dark chevron panel on the ridge: the Developer 2026-10-14.)

# --- Detail pass (the Developer 2026-10-20: "more interesting than a bare cylinder, don't overdetail"; the
# ridge kept clear): a navy trim band round the waist (the livery's trim) between two frame-grey clamp
# rings, two engraved panel seams across the outer face, a row of vent slots on the outer flank. ~200 tris.
def band(z0, z1, grow, col, bevel=0.0):
    pts = []
    for z in (z0, z1):
        hw, hh, ox, rg = prof_at(z)
        pts += [(ox + (x - ox) * grow, y * grow, zz) for (x, y, zz) in sec(z, hw, hh, ox, rg)]
    hull(pts, col, "engine", bevel=bevel)


band(0.62, 0.88, 1.045, "dk")  # the trim band
for zc in (0.56, 0.94):
    band(zc - 0.03, zc + 0.03, 1.06, "fr")  # its clamp rings
for zs in (-1.15, -0.2):  # the panel seams: thin dark strips laid on the outer facets, either side of the ridge
    for sgn in (-1.0, 1.0):
        hw, hh, ox, rg = prof_at(zs)
        a0, a1 = sgn * hw * 0.08, sgn * hw * 0.58
        q = [face_pt(zs - 0.018, a0, 0.012), face_pt(zs + 0.018, a0, 0.012), face_pt(zs - 0.018, a1, 0.012), face_pt(zs + 0.018, a1, 0.012)]
        q += [(x, y + 0.02, z) for (x, y, z) in q]
        hull(q, "groove", "engine", bevel=0.0)
for k in range(4):  # the vent slots on the outer flank (+x), between the seams
    z = -0.95 + k * 0.2
    hw, hh, ox, rg = prof_at(z)
    x = ox + hw * 0.86
    hull([(x - 0.02, y, zz) for y in (-hh * 0.42, hh * 0.18) for zz in (z - 0.045, z + 0.045)]
         + [(x + 0.13, y, zz) for y in (-hh * 0.42, hh * 0.18) for zz in (z - 0.045, z + 0.045)], "groove", "engine", bevel=0.0)
# The Shiranui's fin (the sheet's JUMP UNIT panels: "cylindrical with fin", "subdued wingblades"): a thin white
# blade standing off the unit's back (the ridge, -y: away from the body), seen broad from the side, its root along
# the ridge from the waist down, swept back and down to a point past the nozzle; a navy strake at its root.
FIN_T = 0.045  # half thickness (x) at the root
fin = []
for z in (-0.5, 0.4, 1.3, 1.75):
    hw, hh, ox, rg = prof_at(z)
    fin += [(ox + sx * FIN_T, -hh - rg + 0.06, z) for sx in (-1, 1)]
    if z == -0.5:
        r0 = (ox, -hh - rg)
fin += [(r0[0] + sx * 0.015, y, z) for (y, z) in ((-1.0, 0.3), (-1.42, 1.75), (-1.22, 2.75)) for sx in (-1, 1)]  # the leading edge out, the swept tip
FIN = True
hull(fin, "lt", "engine", bevel=0.0)
strake = []
for z in (-0.4, 0.5, 1.55):
    hw, hh, ox, rg = prof_at(z)
    strake += [(ox + sx * 0.09, -hh - rg + 0.04, z) for sx in (-1, 1)] + [(ox + sx * 0.06, -hh - rg - 0.12, z) for sx in (-1, 1)]
hull(strake, "dk", "engine", bevel=0.0)
FIN = False
# The top (version 1's intake, "the aerospike look"): a round cowl on the nose, its lip, the dark duct,
# the centre aerospike cone with a glow ring round its base.
lathe([(0.3 * R, -1.78), (0.34 * R, -1.95), (0.33 * R, -2.12)], "fr", "engine", sides=12)
lathe([(0.33 * R, -2.12), (0.27 * R, -2.12)], "fr", "engine", sides=12)
lathe([(0.27 * R, -2.12), (0.25 * R, -1.92)], "groove", "engine", sides=12, inward=True)
disc(0.25 * R, -1.92, "groove", "engine", sides=12, facing=-1.0)
lathe([(0.14 * R, -1.92), (0.13 * R, -2.06), (0.07 * R, -2.26), (0.01, -2.38)], "dk", "engine", sides=12)
lathe([(0.18 * R, -1.93), (0.14 * R, -1.93)], "glow", "engine", sides=12)
# The attachment socket on the inner face at SOCK (the unit's pivot): a navy plate, the frame-grey boss,
# its dark cap. SY: the cap's face.
SOCK = -(2.75 - 2.2 * ZS) / ZS
FH = 0.8 * 0.6
hull([(x, y, z) for x in (-0.36, 0.36) for y in (FH - 0.02, FH + 0.04) for z in (SOCK - 0.42, SOCK + 0.42)], "dk", "engine", bevel=0.02)
prism((0.0, FH + 0.15, SOCK), 0.22, 0.22, "y", "fr", "engine", sides=12)
prism((0.0, FH + 0.27, SOCK), 0.14, 0.05, "y", "groove", "engine", sides=12, bevel=0.0)
SY = FH + 0.29
print("V3 JUMP NOZZLE (unit frame): (0, %.3f, 2.75)  -> MechV3.UNIT_NOZZLE" % SY)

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
if PLAIN:  # (the Kagerou's plain pod under the fin)
    bpy.ops.import_scene.gltf(filepath=os.path.join(ROOT, "assets", "tsf", "k89", "k89_jump_plain.glb"))
    base = {o.name: o for o in sc.objects if o.type == "MESH"}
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
        if PLAIN and ("%s_%s" % (part, col)) in base:  # (joined into the pod's object of that name: one per part and colour)
            tgt = base["%s_%s" % (part, col)]
            if tgt.parent is None and tgt.matrix_world.is_identity:
                for ob in sc.objects:
                    ob.select_set(ob in (o, tgt))
                bpy.context.view_layer.objects.active = tgt
                bpy.ops.object.join()
            else:
                print("S94 JUMP PLAIN: %s not joined (transformed)" % me.name)
SRC = os.path.join(os.path.dirname(OUT), "src")
os.makedirs(SRC, exist_ok=True)
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(SRC, "s94_jump_plain.blend" if PLAIN else "s94_jump.blend"))
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", export_apply=True, export_normals=True, export_materials="EXPORT")
print("S94 JUMP: %s (%d triangles)" % (OUT, tris))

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
