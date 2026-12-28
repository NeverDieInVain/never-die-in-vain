"""V3's rifle: the Type-87 assault cannon (the Developer 2026-10-14, from the Muv-Luv sheet of the
Imperial Army Type 87 "87式突撃砲"; round 2 traced off its side-view inset), modelled in Blender as its
own object. A deep moulded P90-like body: the grip far forward between a round trigger hole and a big
thumbhole, a long flat top back to a tall butt with teeth down its back, a notch under the stock; out of
the front block a short fat barrel on top (120 mm) and a long thin one under it on a sleeve (36 mm); the
tall curved magazine standing up behind a hump, a red lens on the hump's flanks.

Frame: rifle units (MechModel.RIFLE_MESH_SCALE 0.62 m each on the machine), Godot's axes: the barrel
along -z, +y up, +x the right (outer) side for the right hand's gun (WeaponMeshes mirrors it for the
left). The grip's top centre at GRIP, raked back RAKE like the other hand-built rifles, so
WeaponMeshes.hand_boxes wraps the TSF's fingers round it; the palm near the origin.

Run: blender -b --python tools/blender/v3_type87.py [-- [--variant=pintle|support] [--shots=<dir>]]
(2026-11-12: the hand Type 87 itself is now rebuilt by tools/blender/t87_v2.py at 110%: run this one only with
--variant=pintle|support, or it overwrites the new v3_type87.glb with the old gun.)
Out: assets/tsf/v3/src/v3_type87.blend, assets/tsf/v3/v3_type87.glb (one mesh "rifle", UV-mapped, its
     material the baked albedo), assets/tsf/v3/v3_type87_albedo.png (the bake, 1024 px).
"""
import bmesh
import bpy
import math
import os
import sys
from mathutils import Vector

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
ARGV = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
## --variant=pintle: the pintle-mount Type-87 (the Developer 2026-10-15, after its own sheet): the same gun
## stripped of the hand furniture (no trigger, no holes, no grip loop), a mounting rail along its bottom
## instead, the pintle's bracket in the rail's middle clamp. Out: v3_type87_pintle.glb.
PINTLE = "--variant=pintle" in ARGV
## --variant=support: the Type 87 Support (the Developer 2026-11-06, "make it as an upgrade out of the existing type 87",
## its sheet art-inbox/assaultcannon/87 support/type87_straight_sidepng.png traced onto this gun's sheet px): the same
## receiver, holes, stock and slab magazine, the hand exactly as on the Type 87. Forward of them: no top magazine, no
## 120 mm, no scope: a low hump, a long fore-end with a slot down its side, a narrower hollow sight frame on top, a red
## sensor lens on a stub where the 120 mm was, a long bare barrel. Out: v3_type87_support.glb.
SUPPORT = "--variant=support" in ARGV
OUT = os.path.join(ROOT, "assets", "tsf", "v3", "v3_type87_pintle.glb" if PINTLE else ("v3_type87_support.glb" if SUPPORT else "v3_type87.glb"))
GRIP = Vector((0.0, 0.82, -0.2))
RAKE = 0.24
MUZZLE = (0.0, 1.06, -5.36)  # the long lower barrel's mouth (the 36 mm) (WeaponMeshes.POINTS "type87v3")
## The whole gun scaled about GRIP (the hand stays put): the sheet's proportions traced at 1, then
## made bigger in the TSF's hand (WeaponMeshes.POINTS "type87v3" are the scaled points).
K = 0.71  # (round 5, the Developer: the gun ~30% smaller, so the butt ends at the elbow joint (5.3 units
          # behind the grip: MechModel.RIG grip 3.3 m / RIFLE_MESH_SCALE) and the stock lies along the forearm)
COL = {"body": (0.2, 0.22, 0.31), "plate": (0.26, 0.28, 0.38), "furn": (0.12, 0.13, 0.17),
       "steel": (0.24, 0.25, 0.31), "bore": (0.03, 0.03, 0.035), "red": (1.0, 0.18, 0.12), "brass": (0.55, 0.42, 0.18)}

bpy.ops.wm.read_factory_settings(use_empty=True)
tris_out = {}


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
    hull([(x, y, z) for x in (x0, x1) for y in (y0, y1) for z in (z0, z1)], col, bevel)


def slab(prof, hw, col, bevel=0.05, x0=None):
    """A side profile [(z, y), ...] (may be concave) extruded across x -hw .. +hw (or x0 .. hw)."""
    bm = bmesh.new()
    a = [bm.verts.new((-hw if x0 is None else x0, y, z)) for (z, y) in prof]
    b = [bm.verts.new((hw, y, z)) for (z, y) in prof]
    bm.faces.new(a)
    bm.faces.new(b[::-1])
    n = len(prof)
    for k in range(n):
        bm.faces.new([a[k], b[k], b[(k + 1) % n], a[(k + 1) % n]])
    _finish(bm, col, bevel)


def tube(y, r, z0, z1, col, sides=12, bevel=0.03):
    pts = []
    for k in range(sides):
        t = 2.0 * math.pi * (k + 0.5) / sides
        for z in (z0, z1):
            pts.append((r * math.cos(t), y + r * math.sin(t), z))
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


# --- Round 2 (the Developer: "follow the gun's model and general shape") ------------------------
# Traced off the sheet's side-view line art: 1 px of the inset = 0.0135 rifle units, its grip column
# (between the two holes) on GRIP; below the holes' tops stretched 1.25x so the TSF's fingers reach
# into the trigger hole (hand_boxes; the lower fingers end inside the body) and its palm sits in the thumbhole.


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
    sharp = [e for e in bm.edges if len(e.link_faces) == 2 and e.calc_face_angle(0.0) > 0.7]  # (not the holes' facets)
    bmesh.ops.bevel(bm, geom=sharp, offset=bevel, segments=segs, affect="EDGES", clamp_overlap=True)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    add(bm, col)
    bm.free()


# Round 4 (the Developer: too short, contours off, the front too chunky): traced point by point off the
# sheet's side-view inset, the whole of it this time (the underside too), in its pixels at 8x (px, py);
# S rifle units a pixel, the grip column between the two holes (px 573, the holes' tops py 442) on GRIP.
S = 0.013
GX, GY = 573.0, 442.0


def P(px, py):
    """A sheet point (8x pixels) to (z, y) rifle units."""
    return ((px - GX) * S + GRIP.z, (GY - py) * S + GRIP.y)


def Ps(pts):
    return [P(x, y) for (x, y) in pts]


HW = 0.48  # the shell's half width (the Developer: thinner; about the fat barrel's width, as the sheet)
# The body: the short front face (the barrels out of it), the hump up to the magazine's front, the
# magazine well, the step down behind it to the long flat top, the butt's ribbed back sloping down; under
# it the shallow notch, the wavy edge back to the bar under the thumbhole, the step up under the grip
# column, the front grip (finger grooves) and the belly sloping steeply back up to the front face.
BODY = Ps([(360, 288), (392, 286), (466, 282), (468, 270), (600, 270), (612, 300),
           (650, 345), (1135, 345), (1170, 380), (1195, 440), (1200, 500), (1192, 548), (1140, 562)])
if SUPPORT:  # (the fore-end's flat top, the hump behind the sight frame, down onto the same long top)
    BODY = Ps([(-51, 400), (415, 400), (415, 290), (425, 284), (560, 284), (640, 345), (1135, 345), (1170, 380),
               (1195, 440), (1200, 500), (1192, 548), (1140, 562)])
if PINTLE:  # (the variant's sheet: the butt's front edge up to a straight bottom; the rail below it)
    BODY += Ps([(1120, 566), (1088, 492), (1080, 470), (362, 470)])
else:
    BODY += Ps([(1090, 500), (1042, 442), (1010, 498), (960, 522), (900, 490), (862, 485), (835, 510), (812, 560),
                (805, 595), (700, 597), (660, 577), (620, 547), (597, 535), (590, 540), (590, 600), (520, 600),
                (498, 590), (470, 576)] + ([(440, 556), (400, 552), (-20, 552), (-40, 540), (-51, 520)] if SUPPORT else
                                           [(440, 556), (418, 532), (395, 515), (375, 495), (362, 470)]))
# The trigger opening (the Developer 2026-10-15: the block between the holes is the trigger, not the
# grip): one slanted opening, its top leaning back, the curved trigger block hanging in its rear half.
TRIGGER_HOLE = Ps([(482, 505), (476, 480), (484, 458), (500, 446), (585, 446), (591, 462), (580, 490),
                   (556, 515), (520, 524), (495, 520)])
THUMB_HOLE = Ps([(612, 442), (785, 442), (793, 480), (786, 518), (760, 537), (700, 527), (655, 507), (625, 482)])
holed_slab(BODY, HW, [] if PINTLE else [TRIGGER_HOLE, THUMB_HOLE], "body", 0.07, 2)

# The scope (the Developer 2026-10-15: the sheet's hump with its red dot is a sight, built in and
# tapering toward the front): a housing on the front block in front of the magazine, full width and
# tall at the magazine, narrower and lower at its front face, which holds a square red objective in
# a dark frame.
if not SUPPORT:
    zr, _ = P(466, 0)
    zf, _ = P(392, 0)
    _, yb = P(0, 286)
    _, ytr = P(0, 226)
    _, ytf = P(0, 256)
    wr, wf = HW * 0.9, HW * 0.5
    hull([(x, y, zr) for x in (-wr, wr) for y in (yb, ytr)] + [(x, y, zf) for x in (-wf, wf) for y in (yb, ytf)], "body", 0.05)
    hh = (ytf - yb) * 0.5
    yc = yb + hh + 0.03
    box(-wf * 0.85, wf * 0.85, yc - hh * 0.75, yc + hh * 0.75, zf - 0.04, zf + 0.04, "furn", 0.0)  # (the frame)
    box(-wf * 0.62, wf * 0.62, yc - hh * 0.5, yc + hh * 0.5, zf - 0.06, zf + 0.02, "red", 0.0)  # (the objective)
else:
    # The sight frame: a hollow box on the fore-end, narrower than the body (the sheet's front view), its window's
    # floor stepped up at the rear. Its plates and the side slot, the seam where the fore-end meets the receiver.
    FRAME = Ps([(-51, 270), (-40, 258), (412, 258), (445, 284), (445, 405), (-51, 405)])
    WINDOW = Ps([(56, 321), (359, 321), (359, 374), (238, 374), (238, 395), (56, 395)])
    holed_slab(FRAME, 0.27, [WINDOW], "body", 0.05, 1)
    for sx in (-1.0, 1.0):
        lo, hi = sorted((sx * (HW - 0.02), sx * (HW + 0.03)))
        box(lo, hi, P(0, 456)[1], P(0, 440)[1], P(97, 0)[0], P(361, 0)[0], "furn", 0.0)  # (the fore-end's slot)
        box(lo, hi, P(0, 540)[1], P(0, 404)[1], P(-7, 0)[0], P(-1, 0)[0], "furn", 0.0)  # (the front plate's seam)
        box(lo, hi, P(0, 548)[1], P(0, 404)[1], P(404, 0)[0], P(410, 0)[0], "furn", 0.0)  # (the fore-end onto the receiver)
        lo, hi = sorted((sx * (HW - 0.005), sx * (HW + 0.035)))
        for (bx, by) in ((395, 420), (-30, 425), (-30, 530), (540, 300), (440, 300)):  # (the bolts)
            zb, yb = P(bx, by)
            box(lo, hi, yb - 0.06, yb + 0.06, zb - 0.06, zb + 0.06, "steel", 0.01)
        lo, hi = sorted((sx * 0.25, sx * 0.3))
        box(lo, hi, P(0, 300)[1], P(0, 278)[1], P(-30, 0)[0], P(385, 0)[0], "furn", 0.0)  # (a seam along the frame's top rail)
    box(-0.2, 0.2, P(0, 568)[1], P(0, 550)[1], P(-5, 0)[0], P(30, 0)[0], "steel", 0.015)  # (the lug under the fore-end)

# The ammunition: P90-style, a flat slab magazine lying in the top of the receiver's middle and rear
# (the sheet's long strip, the Developer 2026-10-15: shown a bit more clearly): a little proud of the top
# and wider than the body so its outline reads, a seam under its sides, a narrow dark window down each
# side with the rounds just showing, a release latch at its rear end.
# (The 87-P's is deeper (the Developer 2026-10-15): up on its pylon it can't be reloaded, so it carries
# more: the slab stands MAG_RISE px higher off the receiver, three rows of rounds in its windows.)
MT = 336 - (50 if PINTLE else 0)  # (the slab's top, sheet px)
MAGS = Ps([(645, 354), (660, MT), (1004, MT), (1020, MT + 12), (1020, 396), (652, 396)])
slab(MAGS, HW + 0.04, "plate", 0.03)
za, _ = P(652, 0)
zb, _ = P(1020, 0)
_, ys = P(0, 398)
ROWS = [(312, 324), (337, 349), (362, 374)] if PINTLE else [(362, 374)]
for sx in (-1.0, 1.0):
    lo, hi = sorted((sx * (HW - 0.01), sx * (HW + 0.045)))
    box(lo, hi, ys - 0.025, ys + 0.015, za, zb, "furn", 0.0)  # (the seam where it sits in the body)
    for (r0, r1) in ROWS:
        lo, hi = sorted((sx * (HW + 0.02), sx * (HW + 0.05)))
        zw0, yw0 = P(705, r0)
        zw1, yw1 = P(965, r1)
        box(lo, hi, yw1, yw0, zw0, zw1, "bore", 0.0)  # (the window)
        lo, hi = sorted((sx * (HW + 0.03), sx * (HW + 0.055)))
        for k in range(13):  # (the rounds: brass ends, nose forward, in a row)
            zr, _ = P(714 + k * 19.5, 0)
            box(lo, hi, yw1 + 0.02, yw0 - 0.02, zr - 0.05, zr + 0.05, "brass", 0.0)
zl0, yl0 = P(1020, MT + 8)
zl1, yl1 = P(1040, MT + 28)
box(-HW * 0.35, HW * 0.35, yl1, yl0, zl0 - 0.02, zl1, "furn", 0.02)  # (the release latch)
# Panel lines off the sheet: the seam along the receiver's bottom (py 430), the front face's plate
# (px 360-395), the seam behind the hump.
for sx in (-1.0, 1.0):
    lo, hi = sorted((sx * (HW - 0.02), sx * (HW + 0.03)))
    za, ya = P(510, 428)
    zb, yb = P(1035, 433)
    box(lo, hi, ya - 0.03, ya + 0.03, za, zb, "furn", 0.0)
    za, ya = P(470, 308)
    zb, yb = P(600, 312)
    box(lo, hi, ya - 0.03, ya + 0.03, za, zb, "furn", 0.0)
    if not SUPPORT:
        za, ya = P(392, 290)
        zb, yb = P(398, 468)
        box(lo, hi, yb, ya, za - 0.03, zb + 0.03, "furn", 0.0)

# The butt's back: a pad down the ribbed rear edge, five ribs across it (the sheet's scallops).
REAR = [(1135, 345), (1170, 380), (1195, 440), (1200, 500), (1192, 548)]
slab(Ps(REAR) + Ps([(1205, 548), (1214, 500), (1209, 440), (1183, 376), (1146, 340)]), 0.38, "furn", 0.03)
for py in (372, 410, 450, 490, 528):
    for (x0, y0), (x1, y1) in zip(REAR, REAR[1:]):
        if y0 <= py <= y1:
            px = x0 + (x1 - x0) * (py - y0) / (y1 - y0)
    z, y = P(px, py)
    box(-0.36, 0.36, y - 0.1, y + 0.1, z - 0.04, z + 0.28, "plate", 0.025)

# --- The magazine: one continuous curved body leaning forward (the sheet's front and back edges), three
# shallow grooves up its sides.
MAG_F = [(465, 270), (458, 200), (452, 140), (445, 95), (443, 80)]
MAG_B = [(600, 270), (595, 200), (588, 130), (580, 80), (577, 66)]
MAG = []
for (fx, fy), (bx, by), w in zip(MAG_F, MAG_B, (0.3, 0.29, 0.28, 0.27, 0.26)):
    zf, yf = P(fx, fy)
    zb, yb = P(bx, by)
    MAG.append((yf, zf, zb, yb, w))
if not SUPPORT:
    bm = bmesh.new()
    rings = [[bm.verts.new((sx * w, y, z)) for (sx, y, z) in ((-1, yf, zf), (1, yf, zf), (1, yb, zb), (-1, yb, zb))]
             for (yf, zf, zb, yb, w) in MAG]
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
        for u in (0.32, 0.52, 0.72):  # (fraction from the front edge)
            for (yf0, zf0, zb0, yb0, w0), (yf1, zf1, zb1, yb1, w1) in zip(MAG, MAG[1:]):
                za, ya = zf0 + (zb0 - zf0) * u, yf0 + (yb0 - yf0) * u
                zb, yb = zf1 + (zb1 - zf1) * u, yf1 + (yb1 - yf1) * u
                hull([(sx * w, y, z) for (w, y, z) in ((w0 - 0.01, ya + 0.03, za - 0.025), (w0 - 0.01, ya + 0.03, za + 0.025),
                                                       (w1 - 0.01, yb - 0.03, zb - 0.025), (w1 - 0.01, yb - 0.03, zb + 0.025),
                                                       (w0 + 0.015, ya + 0.03, za), (w1 + 0.015, yb - 0.03, zb))], "furn", 0.0)

# --- The barrels off the sheet: the short fat one on top (px 190-360, py 295-365: the 120 mm), the long
# thin one under it (px 65-230, py 390-445: the 36 mm, the rifle's gun) on its sleeve (px 230-360,
# py 380-460); a faceted mounting block where each leaves the front face.
if SUPPORT:
    # The red sensor lens on its eight-sided stub (where the Type 87's 120 mm is), the long bare barrel under it.
    zl, yl_ = P(-139, 382)
    zb_, yb_ = P(-209, 488)
    zf, _ = P(-51, 0)
    tube(yl_, 40 * S, zl, zf, "body", 8)
    tube(yl_, 43 * S, zl - 0.02, zl + 0.16, "furn", 8)
    tube(yl_, 31 * S, zl - 0.05, zl + 0.05, "red", 8, 0.0)
    tube(yl_, 46 * S, zf - 0.22, zf + 0.02, "furn", 8)
    tube(yb_, 21 * S, zb_, zf, "steel", 10)
    tube(yb_, 25 * S, zb_ - 0.02, zb_ + 0.34, "furn", 10)
    tube(yb_, 32 * S, zf - 0.34, zf + 0.02, "furn", 8)
    bore(yb_, 15 * S, zb_ - 0.03, 10)
    MUZZLE = (0.0, yb_, zb_ - 0.03)
else:
    zu0, yu = P(190, 330)
    zl0, yl = P(65, 417)
    zs0, _ = P(230, 0)
    zf, _ = P(362, 0)
    tube(yu, 35 * S, zu0, zf, "body", 12)
    tube(yu, 38 * S, zu0 - 0.02, zu0 + 0.18, "furn", 12)
    bore(yu, 26 * S, zu0 - 0.03, 12)
    tube(yu, 41 * S, zf - 0.3, zf, "furn", 8)
    tube(yl, 40 * S, zs0, zf, "body", 12)
    tube(yl, 46 * S, zf - 0.3, zf, "furn", 8)
    tube(yl, 26 * S, zl0, zs0 + 0.05, "steel", 10)
    tube(yl, 29 * S, zl0 - 0.02, zl0 + 0.2, "furn", 10)
    bore(yl, 17 * S, zl0 - 0.03, 10)
    MUZZLE = (0.0, yl, zl0 - 0.03)

# --- The trigger: a chunky curved block hanging from the opening's top in its rear half, curving down
# and forward (the sheet's crescent, circled by the Developer), thick at the root, thinner at the tip.
if not PINTLE:
    R, C, T = (570.0, 428.0), (564.0, 482.0), (528.0, 506.0)  # (the root runs up into the body: no gap at the top)
    mid, outer, inner = [], [], []
    for k in range(9):
        t = k / 8.0
        mid.append(((1 - t) ** 2 * R[0] + 2 * (1 - t) * t * C[0] + t * t * T[0], (1 - t) ** 2 * R[1] + 2 * (1 - t) * t * C[1] + t * t * T[1]))
    for k, (x, y) in enumerate(mid):
        a0 = mid[max(k - 1, 0)]
        a1 = mid[min(k + 1, 8)]
        dx, dy = a1[0] - a0[0], a1[1] - a0[1]
        ln = math.hypot(dx, dy)
        nx, ny = -dy / ln, dx / ln
        w = 18.0 - 10.0 * k / 8.0
        outer.append((x + nx * w, y + ny * w))
        inner.append((x - nx * w, y - ny * w))
    slab(Ps(outer + inner[::-1]), HW * 0.55, "plate", 0.03)

# --- The pintle variant's mounting rail (its sheet): a long bar under the receiver from behind the front
# face to the butt, an angled front lower corner and a sloping rear end; two long recessed channels down
# each side; a taller clamp block in the middle (the pintle's jaws close on it); bolt heads on the front
# and rear blocks. The pintle's bracket: two pin holes in the rail's underside, PIN_GAP apart (in metres
# on the machine: v3_pintle.py's pins, 0.8 m), either side of the clamp; the build prints where.
PIN_GAP = 0.8  # m, v3_pintle.py PIN_DZ x 2
if PINTLE:
    RW = HW * 0.9
    slab(Ps([(357, 460), (1050, 460), (1082, 496), (1070, 536), (377, 536), (357, 513)]), RW, "body", 0.04)  # (its top inside the body: no gap)
    for sx in (-1.0, 1.0):
        lo, hi = sorted((sx * (RW - 0.03), sx * (RW + 0.006)))
        for (a0, a1) in ((537, 797), (807, 967)):
            box(lo, hi, P(0, 525)[1], P(0, 490)[1], P(a0, 0)[0], P(a1, 0)[0], "furn", 0.0)
        lo, hi = sorted((sx * (RW - 0.01), sx * (RW + 0.04)))
        for (bx, by) in ((395, 500), (440, 506), (1005, 505), (1028, 505)):
            zb, yb = P(bx, by)
            box(lo, hi, yb - 0.06, yb + 0.06, zb - 0.06, zb + 0.06, "steel", 0.01)
    slab(Ps([(797, 460), (822, 460), (822, 546), (797, 546)]), HW * 0.98, "plate", 0.03)  # (the clamp block)
    for sx in (-1.0, 1.0):
        lo, hi = sorted((sx * HW * 0.96, sx * (HW * 0.98 + 0.006)))
        box(lo, hi, P(0, 528)[1], P(0, 488)[1], P(805, 0)[0], P(814, 0)[0], "bore", 0.0)  # (its slot)
    zc, _ = P(809.5, 0)
    PIN_DZ_U = PIN_GAP * 0.5 / 0.62 / K  # (the pins' half gap in pre-scale units: RIFLE_MESH_SCALE 0.62)
    _, yr = P(0, 536)
    for dz in (-PIN_DZ_U, PIN_DZ_U):
        box(-0.1, 0.1, yr - 0.012, yr + 0.02, zc + dz - 0.1, zc + dz + 0.1, "bore", 0.0)



# --- Out ----------------------------------------------------------------------------------------
# One mesh "rifle" (the parts' colours as a colour attribute), UV-unwrapped, with a baked albedo
# (the Developer 2026-10-15: "texture this bad boy up"): the colours, shadowed in the recesses (AO),
# worn lighter on the edges, grime and fine scratches, painted markings (hazard stripes round the
# 120 mm's mouth, white stencil blocks on the side rail, a red band near the magazine's top).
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
bpy.ops.mesh.remove_doubles(threshold=0.0005)  # (welded: the bake's AO and edges see one surface)
bpy.ops.uv.smart_project(angle_limit=math.radians(60.0), island_margin=0.008, scale_to_bounds=False)
bpy.ops.object.mode_set(mode="OBJECT")
for poly in gun.data.polygons:
    poly.use_smooth = False


def FB(px, py):
    """A sheet point to Blender's object frame (y, z) after the scale K (Godot -z is Blender +y)."""
    z, y = P(px, py)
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
    return math_("MULTIPLY", math_("GREATER_THAN", s, lo), math_("LESS_THAN", s, hi))


def mix(a, b, t):
    """a + (b - a) * t on colours (vector maths: no version-dependent mix sockets)."""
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
X, Y, Z = sep.outputs[0], sep.outputs[1], sep.outputs[2]
ax = math_("ABSOLUTE", X)
# Edges: where the bevelled normal leaves the face's own normal: worn, lighter paint.
bev = N("ShaderNodeBevel")
bev.inputs["Radius"].default_value = 0.035
bev.samples = 8
geo = N("ShaderNodeNewGeometry")
dot = N("ShaderNodeVectorMath")
dot.operation = "DOT_PRODUCT"
L(bev.outputs[0], dot.inputs[0])
L(geo.outputs["Normal"], dot.inputs[1])
edge = math_("MULTIPLY", math_("SUBTRACT", 1.0, dot.outputs["Value"]), 9.0, clamp=True)
# Recesses: ambient occlusion.
ao = N("ShaderNodeAmbientOcclusion")
ao.inputs["Distance"].default_value = 0.5
ao.samples = 16
# Noise: broad grime, fine grain, scratches stretched along the gun.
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
# Markings (painted before the wear goes over them).
# Hazard stripes round the 120 mm's mouth: a band just behind its muzzle ring, yellow and black slants.
yu0, zu = FB(190, 330)
yu1, _ = FB(222, 330)
hz = math_("MULTIPLY", band(Y, yu1 - 0.0, yu0 - 0.17 * K), band(Z, zu - 0.6 * K, zu + 0.6 * K))
stripe = math_("GREATER_THAN", math_("FRACT", math_("MULTIPLY", math_("ADD", Y, Z), 4.5)), 0.5)
if not SUPPORT:  # (no 120 mm to mark)
    col = mix(col, mix((0.06, 0.06, 0.07), (0.85, 0.66, 0.12), stripe), hz)
# White stencil blocks on the slab magazine's side, under its window at the rear: a tag and a barcode.
for (px0, px1, bars) in ((972, 1008, False), (890, 962, True)):
    ya, zr0 = FB(px0, 379)
    yb, zr1 = FB(px1, 392)
    m = math_("MULTIPLY", math_("MULTIPLY", band(Y, yb, ya), band(Z, zr1, zr0)),
              math_("GREATER_THAN", ax, HW * K + 0.02))
    if bars:
        m = math_("MULTIPLY", m, math_("GREATER_THAN", math_("FRACT", math_("MULTIPLY", Y, 11.0)), 0.45))
    col = mix(col, (0.78, 0.78, 0.74), m)
# A red band round the magazine near its top.
ym, zm = FB(510, 112)
rb = math_("MULTIPLY", band(Z, zm - 0.07, zm + 0.07), band(Y, ym - 1.2 * K, ym + 1.2 * K))
if not SUPPORT:  # (no top magazine)
    col = mix(col, (0.62, 0.1, 0.08), rb)
# GPT's painted-metal surface tile (art-inbox t87-painted-metal-tile, the Developer 2026-10-15: "a surface
# texture that GPT whips up"): box-projected over the gun (a tile every ~2.5 units), its tone about
# its mean multiplied into the paint: grain, horizontal scratches, small bare-metal chips, grime.
tile = bpy.data.images.load(os.path.join(os.path.dirname(OUT), "src", "t87_surface_tile.png"))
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
# Wear: lighter worn edges (a lifted, slightly steel tone), scratches, grain, grime and AO.
col = mix(col, (0.46, 0.48, 0.55), math_("MULTIPLY", edge, 0.55))
col = mix(col, (0.5, 0.52, 0.58), math_("MULTIPLY", scr, 0.35))
col = mix(col, (0.0, 0.0, 0.0), math_("MULTIPLY", math_("SUBTRACT", grain, 0.5), 0.18))
col = mix(col, (0.09, 0.08, 0.07), math_("MULTIPLY", grime, 0.28))
aod = math_("POWER", ao.outputs["AO"], 1.6)
col = mix((0.02, 0.02, 0.025), col, math_("ADD", math_("MULTIPLY", aod, 0.75), 0.25))
# (the colours above are authored as sRGB, as the game's vertex colours were: to linear for the bake)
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
# The exported material: just the baked texture (Godot reads it from the glb).
nt.nodes.clear()
bsdf = N("ShaderNodeBsdfPrincipled")
bsdf.inputs["Metallic"].default_value = 0.35
bsdf.inputs["Roughness"].default_value = 0.62
it = N("ShaderNodeTexImage")
it.image = img
L(it.outputs["Color"], bsdf.inputs["Base Color"])
out = N("ShaderNodeOutputMaterial")
L(bsdf.outputs[0], out.inputs["Surface"])
gun.data.color_attributes.remove(gun.data.color_attributes["Col"])
SRC = os.path.join(os.path.dirname(OUT), "src")
os.makedirs(SRC, exist_ok=True)
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(SRC, os.path.basename(OUT).replace(".glb", ".blend")))
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", export_apply=True, export_normals=True, export_materials="EXPORT")
print("V3 TYPE-87: %s (%d triangles)" % (OUT, tris))
for nm, pt in (("muzzle", MUZZLE), ("port", (HW + 0.02,) + P(700, 400)[::-1]), ("mag", (0.0,) + P(820 if SUPPORT else 520, 360 if SUPPORT else 170)[::-1])):
    q = GRIP + (Vector(pt) - GRIP) * K
    print("V3 TYPE-87 %s: Vector3(%.2f, %.2f, %.2f)" % (nm, q.x, q.y, q.z))
if PINTLE:
    q = GRIP + (Vector((0.0, yr, zc)) - GRIP) * K
    print("V3 TYPE-87 PINTLE bracket (rifle units; x RIFLE_MESH_SCALE 0.62 for metres): pins at z %.2f +- %.2f, rail underside y %.2f"
          % (q.z, PIN_DZ_U * K, q.y))

shots = next((a.split("=", 1)[1] for a in ARGV if a.startswith("--shots=")), "")
if shots:
    # (lit, so the baked texture reads: a sun from the upper front left and a soft grey sky)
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
    _cy = 1.2 if SUPPORT else -0.3  # (the long gun's middle)
    _o = 15.0 if SUPPORT else 12.5
    target = Vector((0.0, _cy, 1.9 if not SUPPORT else 1.0))  # (Blender: the rifle's middle; Godot -z is Blender +y)
    for view, loc, ortho in (("left", (-20.0, _cy, target.z), _o), ("right", (20.0, _cy, target.z), _o),
                             ("ref34", (-13.0, 12.0 + _cy + 0.3, 9.0), _o + 0.5), ("top", (0.0, _cy, 20.0), _o),
                             ("rear34", (9.0, -14.0, 8.0), _o + 4.0)):
        cam.location = loc
        cam.data.ortho_scale = ortho
        cam.rotation_euler = (target - Vector(loc)).to_track_quat("-Z", "Y" if view != "top" else "Y").to_euler()
        sc.render.filepath = os.path.join(shots, "t87_%s.png" % view)
        bpy.ops.render.render(write_still=True)
    print("V3 TYPE-87 SHOTS: %s" % shots)
