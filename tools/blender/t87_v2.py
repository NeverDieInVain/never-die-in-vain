"""The Type 87 assault cannon, rebuilt from scratch off the base reference art (the Developer 2026-11-12:
"rebuild the gun from scratch from the base reference art, aiming for 110% general scale"):
art-inbox/assaultcannon/TYPE87.webp, its side-view line inset traced afresh point by point in the
sheet's own pixels (sub-pixel, read off a 10x contrast-boosted blow-up), the 3/4 colour view for what
the line art can't show (the round trigger hole with the crescent trigger in it, the big thumbhole, the
hump tapering forward with its red lens, the ribbed magazine, the bolts, the scalloped butt).

The whole gun is 110% of the old build's size (v3_type87.py K 0.71 -> 0.781), scaled about the grip so
the hand stays where it was: the grip column between the two holes on GRIP, as before.

Frame: rifle units (MechModel.RIFLE_MESH_SCALE 0.62 m each on the machine), Godot's axes: the barrel
along -z, +y up, +x the right (outer) side for the right hand's gun (WeaponMeshes mirrors it for the left).

Run: blender -b --python tools/blender/t87_v2.py [-- [--variant=pintle|support] [--out=<dir>] [--shots=<dir>]]
Out: assets/tsf/v3/v3_type87.glb + v3_type87_albedo.png + _orm.png (+ src/v3_type87.blend), or into --out;
--variant=pintle: v3_type87_pintle.glb (the Developer 2026-11-12: "the pintle gun is just this gun but in the
clamp": this gun as it is, a short clamp rail under the flat bar beneath the thumbhole, the pylon's two pins in
its underside); --variant=support: v3_type87_support.glb (the Type 87 Support rebuilt on this gun: its receiver,
holes, slab magazine and butt; forward of them, carried over from v3_type87.py at this scale, the long fore-end,
the hollow sight frame, the red sensor lens on its stub and the long bare barrel; no top magazine, scope or 120 mm).
"""
import bmesh
import bpy
import math
import os
import sys
from mathutils import Vector

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
ARGV = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
PINTLE = "--variant=pintle" in ARGV
SUPPORT = "--variant=support" in ARGV
_name = "v3_type87_pintle.glb" if PINTLE else ("v3_type87_support.glb" if SUPPORT else "v3_type87.glb")
_od = next((a.split("=", 1)[1] for a in ARGV if a.startswith("--out=")), "")
OUT = os.path.join(_od, _name) if _od else os.path.join(ROOT, "assets", "tsf", "v3", _name)
TILE = os.path.join(ROOT, "assets", "tsf", "v3", "src", "t87_surface_tile.png")
GRIP = Vector((0.0, 0.82, -0.2))
K = 0.71 * 1.10  # (the old build's 0.71, made 10% bigger: the Developer 2026-11-12)
COL = {"body": (0.2, 0.22, 0.31), "plate": (0.26, 0.28, 0.38), "furn": (0.12, 0.13, 0.17),
       "steel": (0.24, 0.25, 0.31), "bore": (0.03, 0.03, 0.035), "red": (1.0, 0.18, 0.12), "brass": (0.55, 0.42, 0.18), "pad": (0.1, 0.105, 0.125), "trig": (0.5, 0.51, 0.54)}

bpy.ops.wm.read_factory_settings(use_empty=True)
tris_out = {}

# --- The sheet frame --------------------------------------------------------------------------
# Points are the side-view inset's own pixels (sx to the butt, sy down). U rifle units a pixel (the
# old build's 8x trace at 0.013 a px); the grip column's top centre, between the trigger hole and the
# thumbhole (sheet 287, 56), on GRIP.
U = 0.104
GX, GY = 287.0, 56.0


def P(sx, sy):
    """A sheet point to (z, y) rifle units (before K)."""
    return ((sx - GX) * U + GRIP.z, (GY - sy) * U + GRIP.y)


def Ps(pts):
    return [P(x, y) for (x, y) in pts]


def Z(sx):
    return P(sx, 0)[0]


def Y(sy):
    return P(0, sy)[1]


def add(bm, col):
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    out = tris_out.setdefault(col, [])
    for f in bm.faces:
        a, b, c = (v.co for v in f.verts)
        for p in (a, c, b):  # (Godot's winding)
            q = GRIP + (p - GRIP) * K
            out += [q.x, q.y, q.z]


def _finish(bm, col, bevel):
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    if bevel > 0.0:
        bmesh.ops.bevel(bm, geom=bm.edges[:], offset=bevel, segments=1, affect="EDGES", clamp_overlap=True)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    add(bm, col)
    bm.free()


def hull(pts, col, bevel=0.04):
    bm = bmesh.new()
    vs = [bm.verts.new(p) for p in pts]
    res = bmesh.ops.convex_hull(bm, input=vs)
    bmesh.ops.delete(bm, geom=list({e for e in res["geom_interior"] + res["geom_unused"] if isinstance(e, bmesh.types.BMVert)}), context="VERTS")
    bmesh.ops.dissolve_limit(bm, angle_limit=0.01, verts=bm.verts[:], edges=bm.edges[:])
    _finish(bm, col, bevel)


def box(x0, x1, y0, y1, z0, z1, col, bevel=0.04):
    x0, x1 = sorted((x0, x1))
    y0, y1 = sorted((y0, y1))
    z0, z1 = sorted((z0, z1))
    hull([(x, y, z) for x in (x0, x1) for y in (y0, y1) for z in (z0, z1)], col, bevel)


def sbox(sx0, sx1, sy0, sy1, x0, x1, col, bevel=0.0):
    """A box over a sheet rectangle, across x0 .. x1."""
    box(x0, x1, Y(sy0), Y(sy1), Z(sx0), Z(sx1), col, bevel)


def slab(prof, hw, col, bevel=0.05, segs=1):
    """A side profile [(z, y), ...] (may be concave) extruded across x -hw .. +hw."""
    bm = bmesh.new()
    a = [bm.verts.new((-hw, y, z)) for (z, y) in prof]
    b = [bm.verts.new((hw, y, z)) for (z, y) in prof]
    bm.faces.new(a)
    bm.faces.new(b[::-1])
    n = len(prof)
    for k in range(n):
        bm.faces.new([a[k], b[k], b[(k + 1) % n], a[(k + 1) % n]])
    if segs > 1:
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
        bmesh.ops.bevel(bm, geom=bm.edges[:], offset=bevel, segments=segs, affect="EDGES", clamp_overlap=True)
        bevel = 0.0
    _finish(bm, col, bevel)


def tube(y, r, z0, z1, col, sides=12, bevel=0.03):
    r /= math.cos(math.pi / sides)  # (its flats at r: the outline's width)
    pts = []
    for k in range(sides):
        t = 2.0 * math.pi * (k + 0.5) / sides
        for z in (z0, z1):
            pts.append((r * math.cos(t), y + r * math.sin(t), z))
    hull(pts, col, bevel)


def cone(y0, r0, z0, y1, r1, z1, col, sides=12, bevel=0.03):
    """A tube flaring from (y0, r0) at z0 to (y1, r1) at z1."""
    c = math.cos(math.pi / sides)
    pts = []
    for k in range(sides):
        t = 2.0 * math.pi * (k + 0.5) / sides
        pts += [(r0 / c * math.cos(t), y0 + r0 / c * math.sin(t), z0), (r1 / c * math.cos(t), y1 + r1 / c * math.sin(t), z1)]
    hull(pts, col, bevel)


def bore(y, r, z, sides=12):
    """A dark disc facing -z (a muzzle's mouth)."""
    bm = bmesh.new()
    vs = [bm.verts.new((r * math.cos(2 * math.pi * k / sides), y + r * math.sin(2 * math.pi * k / sides), z)) for k in range(sides)]
    f = bm.faces.new(vs)
    f.normal_update()
    if f.normal.z > 0.0:
        f.normal_flip()
    add(bm, "bore")
    bm.free()


def disc_x(sx, sy, r, x, col, sides=10, depth=0.03):
    """A round stud on the side face at x (sign: which side), its centre on a sheet point."""
    z, y = P(sx, sy)
    s = 1.0 if x > 0 else -1.0
    pts = []
    for k in range(sides):
        t = 2.0 * math.pi * k / sides
        for xx in (x - s * 0.02, x + s * depth):
            pts.append((xx, y + r * math.sin(t), z + r * math.cos(t)))
    hull(pts, col, 0.0)


def holed_slab(prof, hw, holes, col, bevel=0.09, segs=2):
    """A side profile extruded across x -hw .. hw, the hole profiles cut clean through (a boolean),
    every edge then rounded off (the sheet's soft moulded body)."""
    def obj(name, p, w):
        bm = bmesh.new()
        a = [bm.verts.new((-w, y, z)) for (z, y) in p]
        b = [bm.verts.new((w, y, z)) for (z, y) in p]
        bm.faces.new(a)
        bm.faces.new(b[::-1])
        for k in range(len(p)):
            bm.faces.new([a[k], b[k], b[(k + 1) % len(p)], a[(k + 1) % len(p)]])
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
        me = bpy.data.meshes.new(name)
        bm.to_mesh(me)
        bm.free()
        o = bpy.data.objects.new(name, me)
        bpy.context.scene.collection.objects.link(o)
        return o
    body = obj("_body", prof, hw)
    cutters = []
    for k, h in enumerate(holes):
        c = obj("_cut%d" % k, h, hw + 0.5)
        cutters.append(c)
        mod = body.modifiers.new("cut%d" % k, "BOOLEAN")
        mod.operation = "DIFFERENCE"
        mod.solver = "EXACT"
        mod.object = c
    dg = bpy.context.evaluated_depsgraph_get()
    bm = bmesh.new()
    bm.from_object(body, dg)
    for o in [body] + cutters:
        bpy.data.objects.remove(o)
    bmesh.ops.dissolve_limit(bm, angle_limit=0.01, verts=bm.verts[:], edges=bm.edges[:])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    sharp = [e for e in bm.edges if len(e.link_faces) == 2 and e.calc_face_angle(0.0) > 0.7]
    bmesh.ops.bevel(bm, geom=sharp, offset=bevel, segments=segs, affect="EDGES", clamp_overlap=True)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    add(bm, col)
    bm.free()


def ellipse(cx, cy, rx, ry, n=16, a0=0.0):
    return [(cx + rx * math.cos(a0 + 2 * math.pi * k / n), cy + ry * math.sin(a0 + 2 * math.pi * k / n)) for k in range(n)]


HW = 0.48  # the shell's half width (about the fat barrel's width, as the 3/4 view)

# --- The body ---------------------------------------------------------------------------------
# Off the inset, clockwise from the front face's top: the low front deck under the hump, the deck under
# the magazine, the step down behind it to the long flat top, the butt's scalloped back, its toe, the
# diagonal up to the notch, the lobe under the stock, the dip, the rear of the bottom bar under the
# thumbhole, the long flat bottom, the finger grooves under the trigger hole, the chin under the
# barrels and back up the front face.
# (2026-11-12, the Developer: "I want them exact": the outline is the sheet's own: the inset blown up 8x, its
# outside flood-filled, the silhouette eroded half a line's width onto the lines' centres, the run round the body
# (barrels and magazine left out); the thumbhole the same off its inside. Then "I meant the general shape not
# literally pixel matched": smoothed along its length (a gaussian, ~1 px, 2.6 px round the butt so its scallops
# go, the corners of the front face and the grip's step kept sharp) and simplified to 0.15 px.)
BODY = [
    (260.90, 36.80), (260.90, 57.50), (261.50, 57.50), (261.50, 59.00), (260.30, 64.80), (261.00, 66.50), (262.60, 66.20), (264.50, 64.70), (266.20, 65.00),
    (269.37, 68.92), (271.26, 70.94), (274.90, 73.08), (279.62, 75.11), (286.62, 75.50), (288.37, 75.25),
    (288.37, 68.25), (289.22, 67.60), (290.75, 67.46), (292.23, 67.64), (294.18, 68.48), (301.41, 73.04),
    (304.12, 74.11), (308.42, 74.43), (313.12, 74.43), (314.70, 74.22), (315.67, 73.40), (316.95, 71.06),
    (318.18, 68.03), (318.63, 65.04), (319.59, 62.86), (321.18, 61.07), (322.71, 60.39), (326.26, 60.67),
    (328.46, 61.56), (329.80, 62.71), (331.93, 65.86), (332.72, 66.35), (333.43, 66.46), (335.19, 66.11),
    (339.25, 64.34), (343.01, 63.18), (346.82, 61.62), (349.00, 61.70),
    (351.64, 63.90), (355.46, 68.15), (356.66, 68.94), (357.97, 69.31), (360.02, 69.09), (362.18, 68.03),
    (363.65, 66.59), (364.37, 65.00), (364.78, 61.19), (364.58, 56.56), (363.64, 53.08), (362.30, 49.50), (361.00, 46.40),
    (359.00, 44.40), (356.50, 43.50), (349.87, 43.39), (297.15, 43.63),
    (294.84, 43.15), (293.21, 42.08), (289.71, 38.63), (289.38, 36.80),
]
# The round trigger hole (its arc off the sheet: centre 279.6, 59.9, r 5.7; the trigger block fills its rear).
TRIGGER_HOLE = ellipse(279.6, 59.9, 5.7, 5.7, 20)
THUMB_HOLE = [
    (291.53, 59.30), (292.06, 60.67), (293.20, 61.69), (296.51, 62.90), (302.38, 66.12), (305.18, 67.16),
    (307.94, 67.18), (309.06, 66.72), (309.92, 65.83), (312.75, 60.14), (313.39, 58.10), (313.41, 55.44),
    (313.05, 54.81), (312.50, 54.50), (294.00, 54.58), (293.00, 55.03), (291.84, 56.37), (291.50, 57.55),
]


def O(px, py):
    """A point of the old build's 8x frame (v3_type87.py: px, py) on this sheet."""
    return (287.0 + (px - 573.0) / 8.0, 56.0 + (py - 442.0) / 8.0)


if SUPPORT:  # (the fore-end, off the Support's old trace: its front face at 209, flat top 50.75, flat underside 69.75,
    # meeting this gun's underside ahead of the trigger hole; the receiver's top flat forward to 267.25, down onto it)
    BODY = [(209.0, 50.75), (209.0, 65.75), (210.4, 68.25), (212.9, 69.75), (265.4, 69.75), (270.4, 70.25)] + BODY[10:] + \
           [(268.2, 36.8), (267.25, 37.6), (267.25, 50.75)]
holed_slab(Ps(BODY), HW, [Ps(TRIGGER_HOLE), Ps(THUMB_HOLE)], "body", 0.1, 1)  # (hard chamfers, as the anime)

# --- The scope, as the original build (the Developer 2026-11-12: "the scope is wrong, look at the original model"):
# a wedge housing standing on the deck in front of the magazine, set back behind the front plate: full width and
# tall at the magazine, narrower and lower at its flat front face, which holds the square red objective in a dark
# frame. (The original's numbers, its 8x frame brought onto this sheet's: front 264.4, rear 273.6, base 36.5,
# front top 32.75, rear top 29.0, widths HW 0.5 / 0.9.)
if not SUPPORT:  # (the Support has none of these: no scope, no front plate, no top magazine)
    zr, zf = Z(273.6), Z(264.4)
    yb, ytr, ytf = Y(36.8), Y(29.0), Y(32.75)
    wr, wf = HW * 0.9, HW * 0.5
    # (seated: the Developer 2026-11-12 "seat the scope flat to the top of the rifle, no seams or gaps": its base on the
    # deck's top (36.8) and carried down 1.2 px into the body, below the chamfers along the deck's edges, so nothing
    # shows between them; its bottom edges left sharp.)
    ysk = Y(38.0)
    hull([(x, y, zr) for x in (-wr, wr) for y in (ysk, ytr)] + [(x, y, zf) for x in (-wf, wf) for y in (ysk, ytf)], "body", 0.0)
    hh = (ytf - yb) * 0.5
    yc = yb + hh + 0.03
    box(-wf * 0.85, wf * 0.85, yc - hh * 0.75, yc + hh * 0.75, zf - 0.04, zf + 0.04, "furn", 0.0)  # (the frame)
    box(-wf * 0.62, wf * 0.62, yc - hh * 0.5, yc + hh * 0.5, zf - 0.06, zf + 0.02, "red", 0.0)  # (the objective)

    # --- The front plate: the face the barrels come out of, a raised plate a little wider than the body
    # (the inset's double line, sheet 260.5-263), its seam behind it.
    sbox(260.9, 263.0, 37.0, 57.4, -HW - 0.04, HW + 0.04, "plate", 0.03)
    for sx in (-1.0, 1.0):
        sbox(263.0, 263.6, 37.0, 66.0, sx * (HW - 0.02), sx * (HW + 0.03), "furn")

    # --- The magazine: the tall curved box magazine standing on the deck behind the hump, leaning forward
    # (front edge 270 at its top to 273 at its base, back 285 to 289), its top sloping up to the back,
    # three ribs up each side; a collar round its base (the well).
    MAG_F = [(273.2, 36.0), (273.2, 26.0), (272.5, 20.0), (271.5, 16.0), (270.5, 12.4)]
    MAG_B = [(289.4, 36.0), (289.3, 26.0), (288.4, 20.0), (287.5, 16.0), (285.3, 7.4)]
    MAG_W = (0.32, 0.31, 0.3, 0.295, 0.29)
    MAG = []
    for (fx, fy), (bx, by), w in zip(MAG_F, MAG_B, MAG_W):
        zf_, yf_ = P(fx, fy)
        zb_, yb_ = P(bx, by)
        MAG.append((yf_, zf_, zb_, yb_, w))
    bm = bmesh.new()
    rings = [[bm.verts.new((sx * w, y, z)) for (sx, y, z) in ((-1, yf_, zf_), (1, yf_, zf_), (1, yb_, zb_), (-1, yb_, zb_))]
             for (yf_, zf_, zb_, yb_, w) in MAG]
    for r0, r1 in zip(rings, rings[1:]):
        for k in range(4):
            bm.faces.new([r0[k], r0[(k + 1) % 4], r1[(k + 1) % 4], r1[k]])
    bm.faces.new(rings[0])
    bm.faces.new(rings[-1][::-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    sharp = [e for e in bm.edges if len(e.link_faces) == 2 and e.calc_face_angle(0.0) > 0.7]
    bmesh.ops.bevel(bm, geom=sharp, offset=0.06, segments=1, affect="EDGES", clamp_overlap=True)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    add(bm, "body")
    bm.free()
    for sx in (-1.0, 1.0):
        for u in (0.3, 0.55, 0.8):  # (the ribs: fraction back from the front edge, the inset's three lines)
            for (yf0, zf0, zb0, yb0, w0), (yf1, zf1, zb1, yb1, w1) in zip(MAG, MAG[1:]):
                za, ya = zf0 + (zb0 - zf0) * u, yf0 + (yb0 - yf0) * u
                zb, yb2 = zf1 + (zb1 - zf1) * u, yf1 + (yb1 - yf1) * u
                hull([(sx * w, y, z) for (w, y, z) in ((w0 - 0.01, ya + 0.03, za - 0.03), (w0 - 0.01, ya + 0.03, za + 0.03),
                                                       (w1 - 0.01, yb2 - 0.03, zb - 0.03), (w1 - 0.01, yb2 - 0.03, zb + 0.03),
                                                       (w0 + 0.02, ya + 0.03, za), (w1 + 0.02, yb2 - 0.03, zb))], "plate", 0.0)
    sbox(272.4, 289.8, 33.6, 37.0, -0.37, 0.37, "plate", 0.03)  # (the well's collar)

# --- The slab magazine along the top (the inset's long strip, sheet 296-338, 43-48: P90-style, a little
# proud of the top and wider than the body), its seam, a window down each side with the rounds showing,
# a release latch at its rear end.
slab(Ps([(294.5, 44.8), (297.0, 43.1), (337.0, 43.1), (338.5, 44.0), (338.5, 48.3), (295.5, 48.3)]), HW + 0.04, "plate", 0.03)
for sx in (-1.0, 1.0):
    sbox(296.0, 338.0, 48.2, 48.7, sx * (HW - 0.01), sx * (HW + 0.045), "furn")
    sbox(302.0, 334.0, 44.4, 46.7, sx * (HW + 0.02), sx * (HW + 0.05), "bore")
    for k in range(13):
        zr_ = Z(303.2 + k * 2.45)
        box(sx * (HW + 0.03), sx * (HW + 0.055), Y(44.6), Y(46.5), zr_ - 0.05, zr_ + 0.05, "brass", 0.0)
sbox(338.0, 340.5, 43.0, 45.5, -HW * 0.35, HW * 0.35, "furn", 0.02)

# --- Seams and bolts off the sheet: the receiver's underside line (sheet y 54.5, along the top of the
# thumbhole back to the butt), the line behind the hump down to the deck, the butt's front edge; bolt
# heads by the trigger hole, on the chin, on the receiver by the magazine; the sling loop by the butt.
for sx in (-1.0, 1.0):
    x0, x1 = sx * (HW - 0.02), sx * (HW + 0.03)
    sbox(283.0, 345.0, 54.2, 54.8, x0, x1, "furn")
    sbox(268.0 if SUPPORT else 264.0, 289.0, 49.0, 49.6, x0, x1, "furn")
    for (bx, by, r) in ((282.0, 46.0, 0.09), (266.0, 60.0, 0.08), (262.0, 63.5, 0.07), (268.5, 64.5, 0.07),
                        (286.0, 70.5, 0.08), (306.0, 72.0, 0.07), (345.0, 52.0, 0.08)):
        disc_x(bx, by, r, sx * HW, "steel", 8, 0.035)
    disc_x(341.5, 60.0, 0.17, sx * HW, "furn", 10, 0.05)  # (the sling loop)
    disc_x(341.5, 60.0, 0.09, sx * HW, "bore", 8, 0.06)

# --- Depth (the Developer 2026-11-12, two anime stills of the gun: "add some depth and detail so it's not such a
# flat rectangular brick"): raised chamfered plates standing proud of the body on both flanks (each one slab
# wider than the body), so the side reads in layers: the upper receiver under the hump with three vent slots,
# the lower block over the trigger hole, the chin plate under the barrels, the band along the receiver behind
# the thumbhole. (The butt's own side plate removed: the Developer 2026-11-12, the buttplate takes that area.)
PANELS = (
    [(268.0, 38.5), (288.5, 38.5), (288.5, 48.4), (268.0, 48.4)] if SUPPORT else
    [(263.6, 40.0), (265.1, 38.5), (288.5, 38.5), (288.5, 48.4), (263.6, 48.4)],  # (the upper receiver)
    [(263.6, 51.4), (276.0, 51.4), (277.5, 52.4), (277.5, 53.4), (263.6, 53.4)] if SUPPORT else
    [(263.6, 50.2), (276.0, 50.2), (277.5, 51.8), (277.5, 53.4), (263.6, 53.4)],  # (over the trigger hole)
    [(263.0, 58.6), (272.2, 58.6), (272.2, 63.0), (270.2, 66.4), (267.5, 64.2), (263.0, 63.6)],  # (the chin)
    [(298.0, 49.2), (347.5, 49.2), (349.5, 51.5), (347.5, 53.7), (298.0, 53.7), (296.5, 51.5)],  # (the receiver band)
)
# The padded buttplate (the Developer 2026-11-12: "a padded buttplate type thing"): a thick rubber pad wrapped
# round the butt's back, following its curve from the toe up to the top corner, a little proud of the outline and
# wider than the body, its edges well rounded; polymer.
BUTT_BACK = [(357.97, 69.31), (360.02, 69.09), (362.18, 68.03), (363.65, 66.59), (364.37, 65.0), (364.78, 61.19),
             (364.58, 56.56), (363.64, 53.08), (362.3, 49.5), (361.0, 46.4), (359.0, 44.4)]


def offset_run(pts, d):
    """The run of points moved d px along its normal, outward for d > 0 (the run goes round the butt with the body
    on its left on the sheet: along the underside to the back, up it, forward along the top)."""
    out = []
    for k, (x, y) in enumerate(pts):
        ax, ay = pts[max(k - 1, 0)]
        bx, by = pts[min(k + 1, len(pts) - 1)]
        tx, ty = bx - ax, by - ay
        ln = math.hypot(tx, ty) or 1.0
        nx, ny = -ty / ln, tx / ln
        out.append((x + nx * d, y + ny * d))
    return out


# (blended into the body at its seam: the Developer 2026-11-12 "blend it into the body of the gun at the seam":
# lofted along the butt's back, each section flush with the body's side at its inner edge (4 px in, the Developer's
# red line), swelling out to its full width 2 px further back, full to its outer edge 1 px proud of the outline;
# only the outer edges rounded, so the inner edge runs into the side with no step.)
def resample(run, step):
    out = [run[0]]
    for (ax, ay), (bx, by) in zip(run, run[1:]):
        n = max(1, int(math.hypot(bx - ax, by - ay) / step + 0.5))
        out += [(ax + (bx - ax) * t / n, ay + (by - ay) * t / n) for t in range(1, n + 1)]
    return out


def pad_loft(run, d_in, d_mid, d_out, w_in, w_out, col, bevel, taper=3.0):
    """(2026-11-12, "do it all around, e.g. top and bottom": the ends blend in too: over the last `taper` px at each
    end the section sinks flush, its proud edge to the outline and its width to the body's, so the pad runs out
    into the top deck and the underside with no step.)"""
    run = resample(run, 0.6)
    arc = [0.0]
    for (ax, ay), (bx, by) in zip(run, run[1:]):
        arc.append(arc[-1] + math.hypot(bx - ax, by - ay))
    offs = {}
    bm = bmesh.new()
    rings = []
    inner = set()
    for k, (sx_, sy_) in enumerate(run):
        t = min(1.0, min(arc[k], arc[-1] - arc[k]) / taper)
        f = t * t * (3.0 - 2.0 * t)
        do, dm, wo = -0.05 + f * (d_out + 0.05), d_in + f * (d_mid - d_in), w_in + f * (w_out - w_in)
        secs = [(d_in, -w_in), (dm, -wo), (do, -wo), (do, wo), (dm, wo), (d_in, w_in)]
        ring = []
        for i, (d, x) in enumerate(secs):
            if d not in offs:
                offs[d] = offset_run(run, d)
            z, y = P(*offs[d][k])
            v = bm.verts.new((x, y, z))
            ring.append(v)
            if i in (0, 5) or f < 0.02:
                inner.add(v)
        rings.append(ring)
    n = 6
    for r0, r1 in zip(rings, rings[1:]):
        for i in range(n):
            bm.faces.new([r0[i], r0[(i + 1) % n], r1[(i + 1) % n], r1[i]])
    bm.faces.new(rings[0])
    bm.faces.new(rings[-1][::-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    outer_edges = [e for e in bm.edges if not (e.verts[0] in inner and e.verts[1] in inner)
                   and len(e.link_faces) == 2 and e.calc_face_angle(0.0) > 0.5]
    bmesh.ops.bevel(bm, geom=outer_edges, offset=bevel, segments=3, affect="EDGES", clamp_overlap=True)
    _finish(bm, col, 0.0)


# (the run carried on a little onto the underside before the toe and along the top deck past the corner, for the taper)
pad_loft([(354.8, 67.5), (356.66, 68.94)] + BUTT_BACK + [(356.5, 43.5), (353.5, 43.4)], -4.0, -2.0, 1.0, HW - 0.005, HW + 0.1, "pad", 0.1)
for pn in PANELS:
    slab(Ps(pn), HW + 0.06, "plate", 0.035)
# Grip ribbing (the Developer 2026-11-12: "the grip areas can have ribbing grip style patterns"): dark
# rubbery ribs standing off both flanks, level ones up the grip column between the two holes, upright ones
# along the bar under the thumbhole.
for sx in (-1.0, 1.0):
    x0, x1 = sx * (HW - 0.02), sx * (HW + 0.05)
    for k in range(7):
        ry = 57.6 + k * 1.45
        sbox(286.0, 290.9, ry, ry + 0.6, x0, x1, "furn", 0.015)
    for k in range(8):
        rx = 302.3 + k * 1.45
        sbox(rx, rx + 0.6, 68.4, 72.3, x0, x1, "furn", 0.015)
for sx in (-1.0, 1.0):
    for vx in (275.0, 278.0, 281.0):  # (the vent slots, sunk into the upper receiver's plate)
        sbox(vx, vx + 1.0, 40.5, 46.5, sx * (HW + 0.03), sx * (HW + 0.065), "bore")


# --- The barrels, off the sheet's columns (the lines' centres): the short fat 120 mm on top (239.4-260.9,
# centre 41.8, r 4.33), the long 36 mm under it (its thin barrel from 223.4, centre 52.4, r 2.97) on a sleeve
# (242.5-251 centre 52.0 r 3.45, then flaring 251-260.9 from r 4.5 to 5.0); a muzzle ring on each, a collar
# where each leaves the front plate (inside the outline: the sheet shows none).
# (2026-11-12, the Developer: "straighten up the barrels and the barrel housings, and the banding around the
# barrels needs checking": each barrel's parts on one axis, its housing a straight tube, every band 12-sided,
# even and seated.)
SD = 12
if not SUPPORT:
    zf = Z(260.9)
    # The 120 mm (centre 41.8): the barrel, its muzzle ring, a band ring, the straight housing at its root with a
    # flange onto the front plate.
    zu0, yu = Z(239.4), Y(41.8)
    tube(yu, 4.33 * U, zu0, Z(254.0) + 0.05, "body", SD)
    tube(yu, 4.6 * U, zu0, zu0 + 0.18, "furn", SD)
    bore(yu, 3.2 * U, zu0 - 0.03, SD)
    tube(yu, 4.6 * U, Z(251.0), Z(251.0) + 0.12, "furn", SD)
    tube(yu, 4.9 * U, Z(254.0), zf, "plate", SD, 0.04)
    tube(yu, 5.2 * U, zf - 0.16, zf, "furn", SD)
    # The 36 mm (centre 52.4): the thin barrel and its muzzle ring, the sleeve with its front ring and three bands,
    # the straight housing behind it with its flange.
    zl0, yl = Z(223.4), Y(52.4)
    zs0, zs1 = Z(242.5), Z(251.0)
    tube(yl, 2.97 * U, zl0, zs0 + 0.05, "steel", SD)
    tube(yl, 3.15 * U, zl0, zl0 + 0.2, "furn", SD)
    bore(yl, 2.0 * U, zl0 - 0.03, SD)
    tube(yl, 3.45 * U, zs0, zs1 + 0.05, "body", SD)
    tube(yl, 3.65 * U, zs0, zs0 + 0.12, "furn", SD)
    for rz in (244.7, 246.75, 248.8):
        tube(yl, 3.7 * U, Z(rz), Z(rz) + 0.1, "furn", SD)
    tube(yl, 4.75 * U, zs1, zf, "body", SD, 0.04)
    tube(yl, 5.3 * U, zf - 0.16, zf, "furn", SD)
    MUZZLE = (0.0, yl, zl0 - 0.03)
    MUZZLE2 = (0.0, yu, zu0 - 0.03)
else:
    # The Support's front (v3_type87.py --variant=support, its 8x frame brought onto this sheet: O()): the hollow
    # sight frame on the fore-end (narrower than the body, its window's floor stepped up at the rear), the slot down
    # the fore-end's side, the seams at its front plate and where it meets the receiver, bolts, a seam along the
    # frame's top rail, the lug under the fore-end; the red sensor lens on its eight-sided stub where the 120 mm
    # is on the Type 87, the long bare barrel under it with its muzzle ring and the collar at the fore-end.
    holed_slab(Ps([O(-51, 270), O(-40, 258), O(412, 258), O(445, 284), O(445, 405), O(-51, 405)]), 0.27,
               [Ps([O(56, 321), O(359, 321), O(359, 374), O(238, 374), O(238, 395), O(56, 395)])], "body", 0.05, 1)
    for sx in (-1.0, 1.0):
        x0, x1 = sx * (HW - 0.02), sx * (HW + 0.03)
        sbox(O(97, 0)[0], O(361, 0)[0], O(0, 440)[1], O(0, 456)[1], x0, x1, "furn")  # (the fore-end's slot)
        sbox(O(-7, 0)[0], O(-1, 0)[0], O(0, 404)[1], O(0, 540)[1], x0, x1, "furn")  # (the front plate's seam)
        sbox(O(404, 0)[0], O(410, 0)[0], O(0, 404)[1], O(0, 548)[1], x0, x1, "furn")  # (the fore-end onto the receiver)
        for (bx, by) in ((395, 420), (-30, 425), (-30, 530), (540, 300), (440, 300)):  # (the bolts)
            disc_x(*O(bx, by), 0.07, sx * HW, "steel", 8, 0.035)
        sbox(O(-30, 0)[0], O(385, 0)[0], O(0, 278)[1], O(0, 300)[1], sx * 0.25, sx * 0.3, "furn")  # (the frame's top rail seam)
    sbox(O(-5, 0)[0], O(30, 0)[0], O(0, 550)[1], O(0, 568)[1], -0.2, 0.2, "steel", 0.015)  # (the lug)
    zf = Z(209.0)
    zl, yl_ = P(*O(-139, 382))
    tube(yl_, 5.0 * U, zl, zf, "body", 8)
    tube(yl_, 5.375 * U, zl - 0.02, zl + 0.16, "furn", 8)
    tube(yl_, 3.875 * U, zl - 0.05, zl + 0.05, "red", 8, 0.0)
    tube(yl_, 5.75 * U, zf - 0.22, zf + 0.02, "furn", 8)
    zb_, yb_ = P(*O(-209, 488))
    tube(yb_, 2.625 * U, zb_, zf, "steel", SD)
    tube(yb_, 3.125 * U, zb_ - 0.02, zb_ + 0.34, "furn", SD)
    tube(yb_, 4.0 * U, zf - 0.34, zf + 0.02, "furn", SD)
    bore(yb_, 1.875 * U, zb_ - 0.03, SD)
    MUZZLE = (0.0, yb_, zb_ - 0.03)
    MUZZLE2 = MUZZLE

# --- The pintle variant's clamp rail (the Developer 2026-11-12: "just this gun but in the clamp"): a short rail
# under the flat bar beneath the thumbhole (sheet 294.5-317.6), its top inside the body's underside, an angled
# front and rear; a recessed channel down each side either side of the taller clamp block in its middle (the
# pintle's jaws close on it), bolt heads at its ends. The pylon's two pins in its underside, PIN_GAP apart on the
# machine either side of the clamp (the build prints where: WeaponMeshes.T87P_GUN_PINS).
PIN_GAP = 0.8  # m (v3_pintle.py's pins)
PIN_C = 306.0
if PINTLE:
    RW = HW * 0.9
    slab(Ps([(294.5, 68.3), (301.4, 72.6), (304.1, 73.6), (315.0, 73.6), (316.6, 71.2), (317.6, 72.4), (317.6, 77.2),
             (316.6, 78.3), (295.5, 78.3), (294.5, 77.2)]), RW, "body", 0.04)
    for sx in (-1.0, 1.0):
        for (a0, a1) in ((297.5, 304.6), (307.4, 314.5)):
            sbox(a0, a1, 75.0, 77.0, sx * (RW - 0.03), sx * (RW + 0.006), "furn")
        for bx in (296.2, 316.0):
            disc_x(bx, 75.6, 0.07, sx * RW, "steel", 8, 0.035)
    slab(Ps([(305.2, 73.0), (306.8, 73.0), (306.8, 79.4), (305.2, 79.4)]), HW * 0.98, "plate", 0.03)  # (the clamp block)
    for sx in (-1.0, 1.0):
        sbox(305.75, 306.25, 74.0, 78.6, sx * HW * 0.96, sx * (HW * 0.98 + 0.006), "bore")  # (its slot)
    zc, yr = Z(PIN_C), Y(78.3)
    PIN_DZ_U = PIN_GAP * 0.5 / 0.62 / K  # (the pins' half gap in pre-scale units: RIFLE_MESH_SCALE 0.62)
    for dz in (-PIN_DZ_U, PIN_DZ_U):
        box(-0.1, 0.1, yr - 0.012, yr + 0.02, zc + dz - 0.1, zc + dz + 0.1, "bore", 0.0)

# --- The trigger: the sheet's block hanging from the trigger hole's top in its rear (281.3-285.3, down to
# 62.1), its bottom rounded, narrower than the body.
slab(Ps([(281.3, 54.2), (285.3, 54.2), (285.3, 61.0), (284.4, 62.1), (282.2, 62.1), (281.3, 61.0)]), HW * 0.55, "trig", 0.03)  # (its own brushed steel)

# --- Out ----------------------------------------------------------------------------------------
# One mesh "rifle" (the parts' colours as a colour attribute), UV-unwrapped, with a baked albedo: the
# colours, shadowed in the recesses (AO), worn lighter on the edges, grime and fine scratches, the
# markings (hazard stripes round the 120 mm's mouth, white stencil blocks on the slab, a red band near
# the magazine's top), the GPT painted-metal tile over it all (as the old build).
TEX = 1024
sc = bpy.context.scene
tris = 0
parts = []
for col, t in tris_out.items():
    me = bpy.data.meshes.new("rifle_%s" % col)
    vs = [(t[i], -t[i + 2], t[i + 1]) for i in range(0, len(t), 3)]
    me.from_pydata(vs, [], [(i, i + 2, i + 1) for i in range(0, len(vs), 3)])
    me.validate()
    ca = me.color_attributes.new("Col", "FLOAT_COLOR", "CORNER")
    for d in ca.data:
        d.color = COL[col] + (1.0,)
    cp = me.color_attributes.new("Poly", "FLOAT_COLOR", "CORNER")
    for d in cp.data:
        d.color = (1.0 if col == "pad" else 0.0, 1.0 if col == "trig" else 0.0, 0.0, 1.0)  # (red: the pad's polymer, green: the trigger's steel)
    o = bpy.data.objects.new(me.name, me)
    sc.collection.objects.link(o)
    parts.append(o)
    tris += len(vs) // 3
for o in sc.objects:
    o.select_set(o in parts)
bpy.context.view_layer.objects.active = parts[0]
bpy.ops.object.join()
gun = bpy.context.view_layer.objects.active
gun.name = gun.data.name = "rifle"
bpy.ops.object.mode_set(mode="EDIT")
bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.mesh.remove_doubles(threshold=0.0005)
bpy.ops.uv.smart_project(angle_limit=math.radians(60.0), island_margin=0.008, scale_to_bounds=False)
bpy.ops.object.mode_set(mode="OBJECT")
for poly in gun.data.polygons:
    poly.use_smooth = False


def FB(sx, sy):
    """A sheet point to Blender's object frame (y, z) after K (Godot -z is Blender +y)."""
    z, y = P(sx, sy)
    q = GRIP + (Vector((0.0, y, z)) - GRIP) * K
    return -q.z, q.y


img = bpy.data.images.new("t87_albedo", TEX, TEX, alpha=False)
mat = bpy.data.materials.new("t87")
mat.use_nodes = True
nt = mat.node_tree
nt.nodes.clear()
N = nt.nodes.new
L = nt.links.new


def math_(op, a, b=None, clamp=False):
    n = N("ShaderNodeMath")
    n.operation = op
    n.use_clamp = clamp
    for i, v in enumerate((a, b)):
        if v is None:
            continue
        if isinstance(v, (int, float)):
            n.inputs[i].default_value = v
        else:
            L(v, n.inputs[i])
    return n.outputs[0]


def band(s, lo, hi):
    lo, hi = sorted((lo, hi))
    return math_("MULTIPLY", math_("GREATER_THAN", s, lo), math_("LESS_THAN", s, hi))


def mix(a, b, t):
    d = N("ShaderNodeVectorMath")
    d.operation = "SUBTRACT"
    for i, v in enumerate((b, a)):
        if isinstance(v, tuple):
            d.inputs[i].default_value = v
        else:
            L(v, d.inputs[i])
    sc_ = N("ShaderNodeVectorMath")
    sc_.operation = "SCALE"
    L(d.outputs[0], sc_.inputs[0])
    if isinstance(t, (int, float)):
        sc_.inputs["Scale"].default_value = t
    else:
        L(t, sc_.inputs["Scale"])
    ad = N("ShaderNodeVectorMath")
    ad.operation = "ADD"
    L(sc_.outputs[0], ad.inputs[0])
    if isinstance(a, tuple):
        ad.inputs[1].default_value = a
    else:
        L(a, ad.inputs[1])
    return ad.outputs[0]


vc = N("ShaderNodeVertexColor")
vc.layer_name = "Col"
base = vc.outputs["Color"]
tc = N("ShaderNodeTexCoord")
sep = N("ShaderNodeSeparateXYZ")
L(tc.outputs["Object"], sep.inputs[0])
X, BY, BZ = sep.outputs[0], sep.outputs[1], sep.outputs[2]
ax = math_("ABSOLUTE", X)
bev = N("ShaderNodeBevel")
bev.inputs["Radius"].default_value = 0.035
bev.samples = 8
geo = N("ShaderNodeNewGeometry")
dot = N("ShaderNodeVectorMath")
dot.operation = "DOT_PRODUCT"
L(bev.outputs[0], dot.inputs[0])
L(geo.outputs["Normal"], dot.inputs[1])
edge = math_("MULTIPLY", math_("SUBTRACT", 1.0, dot.outputs["Value"]), 9.0, clamp=True)
ao = N("ShaderNodeAmbientOcclusion")
ao.inputs["Distance"].default_value = 0.5
ao.samples = 16


def noise(scale, sx=1.0, sy=1.0, sz=1.0, detail=4.0):
    mp = N("ShaderNodeMapping")
    L(tc.outputs["Object"], mp.inputs["Vector"])
    mp.inputs["Scale"].default_value = (sx, sy, sz)
    nz = N("ShaderNodeTexNoise")
    L(mp.outputs[0], nz.inputs["Vector"])
    nz.inputs["Scale"].default_value = scale
    nz.inputs["Detail"].default_value = detail
    return nz.outputs["Fac"]


grime = math_("MULTIPLY", math_("SUBTRACT", noise(1.6), 0.45), 2.0, clamp=True)
grain = noise(60.0, detail=2.0)
scr = math_("MULTIPLY", math_("SUBTRACT", noise(9.0, 6.0, 0.25, 6.0, 8.0), 0.66), 9.0, clamp=True)

col = base
# Hazard stripes round the 120 mm's mouth: a band just behind its muzzle ring.
yu0, zu = FB(241.4, 41.8)  # (from just behind the muzzle ring, 241.1, to 245)
yu1, _ = FB(245.0, 41.8)
hz = math_("MULTIPLY", band(BY, yu1, yu0), band(BZ, zu - 0.6 * K, zu + 0.6 * K))
stripe = math_("GREATER_THAN", math_("FRACT", math_("MULTIPLY", math_("ADD", BY, BZ), 4.5)), 0.5)
if not SUPPORT:  # (no 120 mm to mark)
    col = mix(col, mix((0.06, 0.06, 0.07), (0.85, 0.66, 0.12), stripe), hz)
# White stencil blocks on the slab's side under its window, at the rear: a tag and a barcode.
for (s0, s1, bars) in ((332.5, 337.0, False), (322.0, 331.0, True)):
    ya, zr0 = FB(s0, 46.9)
    yb_, zr1 = FB(s1, 48.0)
    m = math_("MULTIPLY", math_("MULTIPLY", band(BY, yb_, ya), band(BZ, zr1, zr0)),
              math_("GREATER_THAN", ax, HW * K + 0.02))
    if bars:
        m = math_("MULTIPLY", m, math_("GREATER_THAN", math_("FRACT", math_("MULTIPLY", BY, 11.0)), 0.45))
    col = mix(col, (0.78, 0.78, 0.74), m)
# A red band round the magazine near its top.
ym, zm = FB(279.0, 14.0)
rb = math_("MULTIPLY", band(BZ, zm - 0.07, zm + 0.07), band(BY, ym - 1.3 * K, ym + 1.3 * K))
if not SUPPORT:  # (no top magazine)
    col = mix(col, (0.62, 0.1, 0.08), rb)
tile = bpy.data.images.load(TILE)
tile.colorspace_settings.name = "Non-Color"
mp = N("ShaderNodeMapping")
L(tc.outputs["Object"], mp.inputs["Vector"])
mp.inputs["Scale"].default_value = (0.4, 0.4, 0.4)
ti = N("ShaderNodeTexImage")
ti.image = tile
ti.projection = "BOX"
ti.projection_blend = 0.3
ti.extension = "REPEAT"
L(mp.outputs[0], ti.inputs["Vector"])
bw = N("ShaderNodeRGBToBW")
L(ti.outputs["Color"], bw.inputs[0])
tf = math_("ADD", math_("MULTIPLY", math_("SUBTRACT", math_("DIVIDE", bw.outputs[0], 0.377), 1.0), 2.6), 1.0)
tf = math_("MINIMUM", math_("MAXIMUM", tf, 0.6), 1.9)
mul = N("ShaderNodeVectorMath")
mul.operation = "SCALE"
L(col, mul.inputs[0])
L(tf, mul.inputs["Scale"])
col = mul.outputs[0]
col = mix(col, (0.46, 0.48, 0.55), math_("MULTIPLY", edge, 0.55))
col = mix(col, (0.5, 0.52, 0.58), math_("MULTIPLY", scr, 0.35))
col = mix(col, (0.0, 0.0, 0.0), math_("MULTIPLY", math_("SUBTRACT", grain, 0.5), 0.18))
col = mix(col, (0.09, 0.08, 0.07), math_("MULTIPLY", grime, 0.28))
aod = math_("POWER", ao.outputs["AO"], 1.6)
col = mix((0.02, 0.02, 0.025), col, math_("ADD", math_("MULTIPLY", aod, 0.75), 0.25))
# The buttplate's polymer (the Developer 2026-11-12: "use that as the buttplate color / texture", the handle area
# gunmetal): the "pad" parts, marked in the Poly colour attribute. Near-black blue-grey, a fine stipple, no metal
# tile or edge wear; matte and not metallic in the roughness/metal map baked below.
vcp = N("ShaderNodeVertexColor")
vcp.layer_name = "Poly"
_pc = N("ShaderNodeSeparateColor")
L(vcp.outputs["Color"], _pc.inputs[0])
poly = math_("GREATER_THAN", _pc.outputs[0], 0.5)
trig = math_("GREATER_THAN", _pc.outputs[1], 0.5)
stip = noise(140.0, detail=1.0)
pcol = mix((0.1, 0.105, 0.125), (0.135, 0.14, 0.165), stip)
pcol = mix((0.02, 0.02, 0.025), pcol, math_("ADD", math_("MULTIPLY", aod, 0.8), 0.2))
pcol = mix(pcol, (0.2, 0.21, 0.24), math_("MULTIPLY", edge, 0.15))
# The rubber's texture (the Developer 2026-11-12: "texture that rubbery buttplate"): on the back face (the faces
# looking rearward) level moulded grooves, each with a lit upper lip and a shadowed floor so they read in relief;
# on the flanks a fine diamond knurl; pale dust settled in the crevices (low AO); the grooves rougher in the map.
gn = N("ShaderNodeSeparateXYZ")
L(geo.outputs["Normal"], gn.inputs[0])
backm = math_("MULTIPLY", math_("SUBTRACT", math_("MULTIPLY", gn.outputs[1], -1.0), 0.45), 4.0, clamp=True)
gz = math_("FRACT", math_("MULTIPLY", BZ, 5.0))
lip = band(gz, 0.56, 0.66)
groove = band(gz, 0.66, 0.86)
deep = band(gz, 0.7, 0.8)
rel = mix(pcol, (0.2, 0.205, 0.235), lip)
rel = mix(rel, (0.035, 0.035, 0.04), groove)
rel = mix(rel, (0.015, 0.015, 0.018), deep)
k1 = math_("GREATER_THAN", math_("FRACT", math_("MULTIPLY", math_("ADD", BY, BZ), 9.0)), 0.8)
k2 = math_("GREATER_THAN", math_("FRACT", math_("MULTIPLY", math_("SUBTRACT", BY, BZ), 9.0)), 0.8)
knurl = math_("MAXIMUM", k1, k2)
flank = mix(pcol, (0.05, 0.05, 0.058), math_("MULTIPLY", knurl, 0.7))
pcol = mix(flank, rel, backm)
dust = math_("MULTIPLY", math_("SUBTRACT", 1.0, aod), 0.6, clamp=True)
pcol = mix(pcol, (0.2, 0.19, 0.17), math_("MULTIPLY", dust, math_("MULTIPLY", noise(5.0), 1.2, clamp=True)))
prough = math_("ADD", 0.88, math_("MULTIPLY", math_("MULTIPLY", groove, backm), 0.09))
col = mix(col, pcol, poly)
# The trigger in bare brushed steel (the Developer 2026-11-12: "give the triggers a different texture and colour, so
# it stands out a little"): lighter and greyer than the blue paint, fine streaks brushed along its length, its edges
# polished brighter, shadowed in its recess; shiny and metallic in the roughness/metal map.
brush = noise(3.0, 40.0, 1.0, 40.0, 6.0)
tcol = mix((0.5, 0.51, 0.54), (0.84, 0.85, 0.88), math_("MULTIPLY", math_("SUBTRACT", brush, 0.3), 2.5, clamp=True))
serr = band(math_("FRACT", math_("MULTIPLY", BZ, 8.0)), 0.55, 0.8)  # (grip serrations across it, as a real trigger's face)
tcol = mix(tcol, (0.16, 0.165, 0.18), math_("MULTIPLY", serr, 0.85))
tcol = mix(tcol, (0.82, 0.83, 0.85), math_("MULTIPLY", edge, 0.6))
tcol = mix((0.03, 0.03, 0.035), tcol, math_("ADD", math_("MULTIPLY", aod, 0.35), 0.65))
col = mix(col, tcol, trig)
spc = N("ShaderNodeSeparateColor")
L(col, spc.inputs[0])
cmb = N("ShaderNodeCombineColor")
for i in range(3):
    L(math_("POWER", spc.outputs[i], 2.2), cmb.inputs[i])
em = N("ShaderNodeEmission")
L(cmb.outputs[0], em.inputs["Color"])
out = N("ShaderNodeOutputMaterial")
L(em.outputs[0], out.inputs["Surface"])
it = N("ShaderNodeTexImage")
it.image = img
nt.nodes.active = it
it.select = True
gun.data.materials.clear()
gun.data.materials.append(mat)
sc.render.engine = "CYCLES"
sc.cycles.samples = 24
sc.cycles.device = "CPU"
bpy.ops.object.bake(type="EMIT", margin=6, use_clear=True)
PNG = OUT.replace(".glb", "_albedo.png")
img.filepath_raw = PNG
img.file_format = "PNG"
img.save()
# The roughness/metal map (glTF's: green roughness, blue metal): gunmetal 0.62 / 0.35, the polymer 0.86 / 0.0.
orm = bpy.data.images.new("t87_orm", TEX, TEX, alpha=False)
orm.colorspace_settings.name = "Non-Color"
ormc = N("ShaderNodeCombineColor")
_rm = N("ShaderNodeSeparateXYZ")
_cr = N("ShaderNodeCombineXYZ")
L(prough, _cr.inputs[1])
L(mix(mix((0.0, 0.62, 0.35), _cr.outputs[0], poly), (0.0, 0.38, 0.6), trig), _rm.inputs[0])
ormc.inputs[0].default_value = 1.0
L(_rm.outputs[1], ormc.inputs[1])
L(_rm.outputs[2], ormc.inputs[2])
L(ormc.outputs[0], em.inputs["Color"])
it2 = N("ShaderNodeTexImage")
it2.image = orm
for n_ in nt.nodes:
    n_.select = False
nt.nodes.active = it2
it2.select = True
bpy.ops.object.bake(type="EMIT", margin=6, use_clear=True)
orm.filepath_raw = OUT.replace(".glb", "_orm.png")
orm.file_format = "PNG"
orm.save()
nt.nodes.clear()
bsdf = N("ShaderNodeBsdfPrincipled")
it = N("ShaderNodeTexImage")
it.image = img
L(it.outputs["Color"], bsdf.inputs["Base Color"])
it2 = N("ShaderNodeTexImage")
it2.image = orm
sp2 = N("ShaderNodeSeparateColor")
L(it2.outputs["Color"], sp2.inputs[0])
L(sp2.outputs[1], bsdf.inputs["Roughness"])
L(sp2.outputs[2], bsdf.inputs["Metallic"])
out = N("ShaderNodeOutputMaterial")
L(bsdf.outputs[0], out.inputs["Surface"])
gun.data.color_attributes.remove(gun.data.color_attributes["Col"])
gun.data.color_attributes.remove(gun.data.color_attributes["Poly"])
SRC = os.path.join(os.path.dirname(OUT), "src")
os.makedirs(SRC, exist_ok=True)
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(SRC, os.path.basename(OUT).replace(".glb", ".blend")))
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", export_apply=True, export_normals=True, export_materials="EXPORT")
print("T87 V2: %s (%d triangles)" % (OUT, tris))
for nm, pt in (("muzzle", MUZZLE), ("muzzle2", MUZZLE2), ("port", (HW + 0.02,) + P(312.5, 50.5)[::-1]),
               ("mag", (0.0,) + (P(317.9, 45.75) if SUPPORT else P(280.5, 21.0))[::-1])):
    q = GRIP + (Vector(pt) - GRIP) * K
    print("T87 V2 %s: Vector3(%.2f, %.2f, %.2f)" % (nm, q.x, q.y, q.z))
if SUPPORT:
    print("T87 V2 BARREL_Z: Vector2(%.2f, %.2f)" % (GRIP.z + (MUZZLE[2] - GRIP.z) * K, GRIP.z + (zf - GRIP.z) * K))
if PINTLE:
    q = GRIP + (Vector((0.0, yr, zc)) - GRIP) * K
    print("T87 V2 PINTLE pins: Vector3(0, %.2f, %.2f) (+- %.2f)" % (q.y, q.z, PIN_DZ_U * K))
if not SUPPORT:
    print("T87 V2 mag_size: Vector3(%.2f, %.2f, %.2f)" % (2 * MAG_W[0] * K, (MAG[-1][0] - MAG[0][0]) * K, (MAG[0][2] - MAG[0][1]) * K))

shots = next((a.split("=", 1)[1] for a in ARGV if a.startswith("--shots=")), "")
if shots:
    sc.render.engine = "BLENDER_EEVEE" if "BLENDER_EEVEE" in [e.identifier for e in bpy.types.RenderSettings.bl_rna.properties["engine"].enum_items] else "BLENDER_EEVEE_NEXT"
    world = bpy.data.worlds.new("sky")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.45, 0.46, 0.5, 1.0)
    world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.9
    sc.world = world
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
    sun.data.energy = 3.5
    sun.rotation_euler = (math.radians(50), math.radians(-25), math.radians(-35))
    sc.collection.objects.link(sun)
    sc.view_settings.view_transform = "Standard"
    sc.render.resolution_x, sc.render.resolution_y = 1000, 600
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    sc.collection.objects.link(cam)
    sc.camera = cam
    cam.data.type = "ORTHO"
    os.makedirs(shots, exist_ok=True)
    _cy = -0.3
    target = Vector((0.0, _cy, 1.9))
    _o = 17.0 if SUPPORT else 13.5
    for view, loc, ortho in (("left", (-20.0, _cy, target.z), _o), ("right", (20.0, _cy, target.z), _o),
                             ("ref34", (-13.0, 12.3 + _cy, 9.0), 14.0), ("top", (0.0, _cy, 20.0), 13.5),
                             ("rear34", (9.0, -14.0, 8.0), 17.5)):
        cam.location = loc
        cam.data.ortho_scale = ortho
        cam.rotation_euler = (target - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
        sc.render.filepath = os.path.join(shots, "t87_%s.png" % view)
        bpy.ops.render.render(write_still=True)
    print("T87 V2 SHOTS: %s" % shots)
