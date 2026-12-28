"""The missile-delivered FUEL TANK, the supply container's sister for special missions (the Developer 2026-11-21: "another
locker in this style but it would be more cylindrical and be for refuelling during special missions with a little arm that
comes out to connect to TSF"). Same delivery as the container (tools/blender/supply_pod.py: the clamshell missile, the
motor, retros, the folding legs); a round tank, and a crane arm folded on its top that unfolds to the TSF's back.

blender -b --python tools/blender/fuel_pod.py -- [out.glb] [--shots=<dir>]
  Writes assets/resupply/fuel_pod.glb (+ fuel_pod_albedo.png, one bake), authored at its real size (metres, game axes:
  y up, -z forward, the origin on the ground under the tank's middle), each part its own object about its own pivot:
    "tank"       the tank: skirt, drum, bands, the stencil, the domed top
    "thrusters"  four retro nozzles in the underside (scripts/resupply.gd FUEL_RETRO_AT)
    "leg"        one landing leg, deployed (as the container's: hinge at the origin, pad out along +x, LEG_H0 down)
    "arm_t"      the arm's turret on the top (yaws about y)
    "arm_a"      the first boom, pivot at the shoulder, lying out along -z (the game pitches it about x)
    "arm_b"      the second boom (a sleeve), pivot at the elbow, beside the first (x +ARM_BX) so it folds back alongside
    "arm_bx"     the telescoping stage inside it (slides out along -z)
    "arm_n"      the wrist and the fuel nozzle, pivot at the stage's tip, pointing along -z
    "fairing_l" / "fairing_r"  the missile's clamshell halves; "booster" the motor; "flame" a unit exhaust cone
  Every arm part is authored at the rest pose (all straight out along -z): the game's pitch is its angle above that.
"""
import bmesh
import bpy
import math
import os
import sys
from mathutils import Vector

a = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
OUT = next((x for x in a if not x.startswith("--")), os.path.join(ROOT, "assets", "resupply", "fuel_pod.glb"))
SHOTS = next((x.split("=", 1)[1] for x in a if x.startswith("--shots=")), "")
os.makedirs(os.path.dirname(OUT), exist_ok=True)
TEX = 1024

R = 3.4  # the drum's radius (6.8 m: about a TSF's width)
Y_SK = 1.3  # the skirt's top
Y_DR = 13.2  # the drum's top, the dome above it
TOP = 14.2  # the flat top the turret stands on
SHOULDER = 15.0
LA, LB0, BX_OUT = 3.6, 3.4, 3.5  # the first boom; the sleeve; how far the stage slides out (scripts/resupply.gd)
ARM_BX = 0.62  # (the second boom beside the first)
NOZ = 1.1
RF = 4.3  # the missile's radius
FAIR_TOP = 16.4
NOSE = 4.4
BOOST = 3.2
LEG_H0, LEG_OUT = 1.25, 2.9
N = 28

C_PANEL = (0.74, 0.76, 0.76)
C_PANEL2 = (0.58, 0.6, 0.61)
C_DARK = (0.09, 0.1, 0.12)
C_BAND = (0.36, 0.1, 0.6)  # (the container's purple: the family's mark)
C_FUEL = (0.78, 0.26, 0.08)  # (the fuel band)
C_METAL = (0.32, 0.33, 0.36)
C_YEL = (0.86, 0.66, 0.12)
C_BLACK = (0.05, 0.05, 0.055)
C_FAIR = (0.78, 0.78, 0.74)
C_FAIR2 = (0.08, 0.08, 0.09)
C_MOTOR = (0.2, 0.21, 0.23)
C_SOOT = (0.03, 0.03, 0.03)
C_FLAME = (1.0, 0.72, 0.32)
C_RED = (0.85, 0.08, 0.06)
KIND = {C_PANEL: "paint", C_PANEL2: "paint", C_FAIR: "paint", C_BAND: "paint", C_FUEL: "paint", C_YEL: "paint", C_DARK: "metal", C_METAL: "metal",
        C_MOTOR: "metal"}

PARTS = ["tank", "thrusters", "leg", "arm_t", "arm_a", "arm_b", "arm_bx", "arm_n", "fairing_l", "fairing_r", "booster", "flame"]
PIVOT = {"tank": (0, 0, 0), "thrusters": (0, 0, 0), "leg": (0, 0, 0), "arm_t": (0, TOP, 0), "arm_a": (0, SHOULDER, 0), "arm_b": (0, SHOULDER, -LA),
         "arm_bx": (0, SHOULDER, -LA), "arm_n": (ARM_BX, SHOULDER, -LA - LB0 - 0.15), "fairing_l": (0, 0, 0), "fairing_r": (0, 0, 0), "booster": (0, 0, 0),
         "flame": (0, 0, 0)}

bpy.ops.wm.read_factory_settings(use_empty=True)
BM = bmesh.new()
COL = BM.loops.layers.color.new("Col")
PART = BM.faces.layers.int.new("part")


def bl(p):
    return (p[0], -p[2], p[1])


def hull(pts, c, part="tank"):
    tb = bmesh.new()
    vs = [tb.verts.new(bl(p)) for p in pts]
    res = bmesh.ops.convex_hull(tb, input=vs)
    bmesh.ops.delete(tb, geom=list({e for e in res["geom_interior"] + res["geom_unused"] if isinstance(e, bmesh.types.BMVert)}), context="VERTS")
    bmesh.ops.dissolve_limit(tb, angle_limit=0.01, verts=tb.verts[:], edges=tb.edges[:])
    bmesh.ops.recalc_face_normals(tb, faces=tb.faces[:])
    m = {v: BM.verts.new(v.co) for v in tb.verts}
    for f in tb.faces:
        nf = BM.faces.new([m[v] for v in f.verts])
        nf[PART] = PARTS.index(part)
        for lp in nf.loops:
            lp[COL] = (*c, 1.0)
    tb.free()


def box(c0, c1, col, part="tank", ch=0.0):
    (x0, y0, z0), (x1, y1, z1) = c0, c1
    x0, x1 = min(x0, x1), max(x0, x1)
    y0, y1 = min(y0, y1), max(y0, y1)
    z0, z1 = min(z0, z1), max(z0, z1)
    if ch <= 0.0:
        hull([(x, y, z) for x in (x0, x1) for y in (y0, y1) for z in (z0, z1)], col, part)
        return
    pts = []
    for x in (x0, x1):
        for y in (y0, y1):
            for z in (z0, z1):
                dx, dy, dz = (ch if x == x0 else -ch), (ch if y == y0 else -ch), (ch if z == z0 else -ch)
                pts += [(x + dx, y, z), (x, y + dy, z), (x, y, z + dz)]
    hull(pts, col, part)


def cyl(p0, p1, r, col, part="tank", n=8, r1=None):
    p0, p1 = Vector(p0), Vector(p1)
    d = (p1 - p0).normalized()
    u = d.orthogonal().normalized()
    v = d.cross(u)
    pts = []
    for k in range(n):
        t = 2 * math.pi * (k + 0.5) / n
        o = u * math.cos(t) + v * math.sin(t)
        pts += [tuple(p0 + o * r), tuple(p1 + o * (r if r1 is None else r1))]
    hull(pts, col, part)


def ring(y0, y1, r, col, part="tank", n=N, r1=None):
    cyl((0, y0, 0), (0, y1, 0), r, col, part, n, r1)


def on_drum(u, y, r):  # (u: metres round the drum from its front, -z)
    t = u / R
    return (-r * math.sin(t), y, -r * math.cos(t))  # (u grows to the viewer's right, seen from the front)


def patch(u0, u1, y0, y1, col, r0=R - 0.02, r1=R + 0.05, part="tank"):
    """A curved strip on the drum's skin, u0..u1 round it, y0..y1 up (in pieces of at most 0.45 m)."""
    k = max(1, int(math.ceil(abs(u1 - u0) / 0.45)))
    for i in range(k):
        ua, ub = u0 + (u1 - u0) * i / k, u0 + (u1 - u0) * (i + 1) / k
        hull([on_drum(u, y, r) for u in (ua, ub) for y in (y0, y1) for r in (r0, r1)], col, part)


# --- the tank ------------------------------------------------------------------------------------------------------------------
ring(0.0, Y_SK, R + 0.15, C_DARK)  # (the skirt)
ring(0.25, 0.0, R + 0.2, C_METAL, r1=R + 0.2)  # (its foot)
ring(Y_SK, Y_DR, R, C_PANEL)
for y0, y1 in ((Y_SK, Y_SK + 0.4), (5.0, 5.35), (9.0, 9.35), (Y_DR - 0.4, Y_DR)):  # (the drum's hoops)
    ring(y0, y1, R + 0.1, C_METAL)
ring(10.0, 11.2, R + 0.03, C_BAND)  # (the purple band)
ring(6.2, 8.2, R + 0.03, C_FUEL)  # (the fuel band)
for k in range(N):  # (a hazard band, yellow and black, above the skirt)
    ua, ub = 2 * math.pi * R * k / N, 2 * math.pi * R * (k + 1) / N
    patch(ua, ub, 2.0, 2.55, C_YEL if k % 2 == 0 else C_BLACK, R - 0.02, R + 0.04)
for k in range(6):  # (the drum's seams)
    u = 2 * math.pi * R * (k + 0.5) / 6
    for y0, y1 in ((Y_SK + 0.4, 5.0), (5.35, 6.2), (8.2, 9.0), (9.35, 10.0), (11.2, Y_DR - 0.4)):
        patch(u - 0.035, u + 0.035, y0, y1, C_DARK, R - 0.02, R + 0.025)
# (the dome and the flat top)
for (y0, r0), (y1, r1) in zip([(Y_DR, R), (13.65, R - 0.22), (14.0, R - 0.65), (TOP, R - 1.1)], [(13.65, R - 0.22), (14.0, R - 0.65), (TOP, R - 1.1), (TOP, 0.01)]):
    if y1 > y0:
        ring(y0, y1, r0, C_PANEL2, r1=r1)
cyl((0, TOP - 0.3, 0), (0, TOP + 0.02, 0), R - 1.1, C_PANEL2, n=N)
# (the arm's cradle across the top: two saddles the folded booms rest in)
for z in (-2.9, -1.2):
    box((-0.55, TOP - 0.2, z - 0.18), (1.25, 14.62, z + 0.18), C_DARK, ch=0.03)
# (the stencil on the fuel band: FUEL, in blocks, on the front)
SW, LH = 0.16, 1.3
LY = 6.55


def stroke(u0, u1, y0, y1):
    patch(u0, u1, y0, y1, C_PANEL, R + 0.02, R + 0.06)


u = -1.85
for ch_ in "FUEL":
    w = 0.75
    if ch_ == "F":
        stroke(u, u + SW, LY, LY + LH)
        stroke(u, u + w, LY + LH - SW, LY + LH)
        stroke(u, u + w * 0.8, LY + LH * 0.5 - SW * 0.5, LY + LH * 0.5 + SW * 0.5)
    elif ch_ == "U":
        stroke(u, u + SW, LY, LY + LH)
        stroke(u + w - SW, u + w, LY, LY + LH)
        stroke(u, u + w, LY, LY + SW)
    elif ch_ == "E":
        stroke(u, u + SW, LY, LY + LH)
        for yy in (LY, LY + LH * 0.5 - SW * 0.5, LY + LH - SW):
            stroke(u, u + w, yy, yy + SW)
    elif ch_ == "L":
        stroke(u, u + SW, LY, LY + LH)
        stroke(u, u + w, LY, LY + SW)
    u += w + 0.25
# (the plumbing: a fill valve and a pipe up the back to the arm, a ladder of rungs beside it)
uv = math.pi * R  # (the back)
x, y, z = on_drum(uv, 0, R + 0.25)
cyl((x, 1.9, z), (x, Y_DR + 0.2, z), 0.17, C_DARK, n=8)
for yy in (3.0, 7.0, 11.0):
    box((x - 0.3, yy - 0.12, z - 0.2), (x + 0.3, yy + 0.12, z + 0.3), C_METAL)
box((x - 0.55, 0.6, z - 0.3), (x + 0.55, 1.6, z + 0.45), C_METAL, ch=0.05)  # (the fill valve's box)
cyl((x, 1.1, z + 0.45), (x, 1.1, z + 0.75), 0.22, C_RED, n=10)  # (its cap)
_lr = on_drum(uv + 0.75, 0, R + 0.35)
for sx in (-0.27, 0.27):  # (the ladder's rails)
    box((_lr[0] + sx - 0.05, 2.7, _lr[2] - 0.05), (_lr[0] + sx + 0.05, Y_DR, _lr[2] + 0.05), C_METAL)
for k in range(20):
    yy = 2.9 + k * 0.5
    a0 = on_drum(uv + 0.75, yy, R + 0.05)
    a1 = on_drum(uv + 0.75, yy, R + 0.35)
    box((a1[0] - 0.25, yy - 0.04, a1[2] - 0.04), (a1[0] + 0.25, yy + 0.04, a1[2] + 0.04), C_METAL)
    box((min(a0[0], a1[0]) - 0.03, yy - 0.04, min(a0[2], a1[2]) - 0.03), (max(a0[0], a1[0]) + 0.03, yy + 0.04, max(a0[2], a1[2]) + 0.03), C_METAL)
# (a gauge panel on the left side)
patch(-R * math.pi * 0.5 - 0.5, -R * math.pi * 0.5 + 0.5, 3.0, 4.3, C_DARK, R, R + 0.12)
for k, c in enumerate((C_YEL, C_RED, (0.2, 0.75, 0.25))):
    patch(-R * math.pi * 0.5 - 0.35 + k * 0.3, -R * math.pi * 0.5 - 0.17 + k * 0.3, 3.5, 3.9, c, R + 0.12, R + 0.15)

# --- the retros: four nozzles under the skirt -------------------------------------------------------------------------------
for (px, pz) in ((2.3, 0), (-2.3, 0), (0, 2.3), (0, -2.3)):
    cyl((px, 0.28, pz), (px, 0.03, pz), 0.3, C_MOTOR, "thrusters", n=10, r1=0.5)
    cyl((px, 0.06, pz), (px, 0.02, pz), 0.42, C_SOOT, "thrusters", n=10)
# --- the flame ------------------------------------------------------------------------------------------------------------------
cyl((0, 0, 0), (0, -1, 0), 1.0, C_FLAME, "flame", n=8, r1=0.02)

# --- a landing leg (the container's) ------------------------------------------------------------------------------------------
_LA = math.atan2(LEG_H0, LEG_OUT)
_LL = math.hypot(LEG_H0, LEG_OUT)
_ld = Vector((math.cos(_LA), -math.sin(_LA), 0.0))
_lp = Vector((-_ld.y, _ld.x, 0.0))
box((-0.3, -0.3, -0.36), (0.3, 0.3, 0.36), C_DARK, "leg", ch=0.05)


def _strut(a_, b_, r, col):
    a_, b_ = Vector(a_), Vector(b_)
    pts = []
    for e in (-r, r):
        for f in (-r, r):
            for q in (a_, b_):
                pts.append(tuple(q + _lp * e + Vector((0, 0, f))))
    hull(pts, col, "leg")


_strut((0, 0, 0), tuple(_ld * (_LL - 0.2)), 0.17, C_MOTOR)
_strut(tuple(_ld * 0.5 + _lp * 0.3), tuple(_ld * (_LL * 0.72) + _lp * 0.3), 0.08, C_METAL)
box((-0.1 + _ld.x * 0.4, 0.22 + _ld.y * 0.4, -0.12), (0.1 + _ld.x * 0.4, 0.42 + _ld.y * 0.4, 0.12), C_YEL, "leg")
_ft = _ld * _LL
box((_ft.x - 0.55, _ft.y, -0.55), (_ft.x + 0.55, _ft.y + 0.16, 0.55), C_DARK, "leg", ch=0.04)
box((_ft.x - 0.2, _ft.y + 0.1, -0.2), (_ft.x + 0.2, _ft.y + 0.45, 0.2), C_METAL, "leg")

# --- the arm (rest pose: straight out along -z) -----------------------------------------------------------------------------
# the turret: a drum on the top, a yoke either side of the shoulder pin
cyl((0, TOP, 0), (0, TOP + 0.45, 0), 0.95, C_DARK, "arm_t", n=16)
cyl((0, TOP + 0.45, 0), (0, TOP + 0.55, 0), 0.8, C_YEL, "arm_t", n=16)
for sx in (-1, 1):
    box((sx * 0.42 - 0.1, TOP + 0.5, -0.4), (sx * 0.42 + 0.1, SHOULDER + 0.35, 0.4), C_YEL, "arm_t", ch=0.03)
box((-0.3, TOP + 0.5, 0.45), (0.3, TOP + 1.0, 0.95), C_DARK, "arm_t", ch=0.04)  # (the slew motor)
# the first boom
cyl((-0.55, SHOULDER, 0), (0.55, SHOULDER, 0), 0.28, C_METAL, "arm_a", n=10)  # (the shoulder pin)
box((-0.3, SHOULDER - 0.34, 0.25), (0.3, SHOULDER + 0.34, -LA + 0.1), C_YEL, "arm_a", ch=0.05)
box((-0.31, SHOULDER - 0.2, -0.6), (0.31, SHOULDER + 0.2, -LA + 0.6), C_BLACK, "arm_a")  # (a black stripe along its sides)
box((-0.32, SHOULDER - 0.1, -0.7), (0.32, SHOULDER + 0.1, -LA + 0.7), C_YEL, "arm_a")
cyl((-0.42, SHOULDER - 0.38, -0.3), (-0.42, SHOULDER - 0.38, -LA + 0.3), 0.09, C_BLACK, "arm_a", n=6)  # (the hose along it)
cyl((-0.4, SHOULDER, -LA), (ARM_BX + 0.4, SHOULDER, -LA), 0.3, C_METAL, "arm_a", n=10)  # (the elbow pin)
box((-0.26, SHOULDER - 0.28, -LA - 0.05), (0.26, SHOULDER + 0.28, -LA + 0.35), C_DARK, "arm_a")
# the second boom (a sleeve), beside the first
bx = ARM_BX
box((bx - 0.27, SHOULDER - 0.3, 0.3 - LA), (bx + 0.27, SHOULDER + 0.3, -LB0 - LA), C_YEL, "arm_b", ch=0.04)
box((bx - 0.28, SHOULDER - 0.16, -0.4 - LA), (bx + 0.28, SHOULDER + 0.16, -LB0 + 0.4 - LA), C_BLACK, "arm_b")
box((bx - 0.29, SHOULDER - 0.06, -0.5 - LA), (bx + 0.29, SHOULDER + 0.06, -LB0 + 0.5 - LA), C_YEL, "arm_b")
box((bx - 0.31, SHOULDER - 0.34, -LB0 + 0.2 - LA), (bx + 0.31, SHOULDER + 0.34, -LB0 - 0.02 - LA), C_DARK, "arm_b")  # (its mouth)
cyl((bx + 0.36, SHOULDER - 0.2, 0.2 - LA), (bx + 0.36, SHOULDER - 0.2, -LB0 + 0.3 - LA), 0.09, C_BLACK, "arm_b", n=6)
# the stage inside it
box((bx - 0.19, SHOULDER - 0.21, -0.2 - LA), (bx + 0.19, SHOULDER + 0.21, -LB0 - 0.15 - LA), C_PANEL2, "arm_bx", ch=0.03)
for k in range(4):  # (its graduation marks)
    zz = -LB0 + 0.1 - k * 0.0 - 0.0 + (k * 0.8 + 0.3)
    box((bx - 0.2, SHOULDER - 0.22, zz - 0.04 - LA), (bx + 0.2, SHOULDER + 0.22, zz + 0.04 - LA), C_BLACK, "arm_bx")
# the wrist and the nozzle
nx, ny, nz = PIVOT["arm_n"]
box((nx - 0.26, ny - 0.26, nz + 0.05), (nx + 0.26, ny + 0.26, nz - 0.4), C_DARK, "arm_n", ch=0.04)
cyl((nx, ny, nz - 0.4), (nx, ny, nz - 0.62), 0.34, C_YEL, "arm_n", n=12)
cyl((nx, ny, nz - 0.62), (nx, ny, nz - NOZ + 0.12), 0.22, C_METAL, "arm_n", n=12)
cyl((nx, ny, nz - NOZ + 0.12), (nx, ny, nz - NOZ), 0.3, C_BLACK, "arm_n", n=12)  # (the coupling)
cyl((nx, ny, nz - 0.66), (nx, ny, nz - 0.74), 0.26, C_RED, "arm_n", n=12)  # (a red ring)

# --- the missile: the clamshell, split down x = 0 ---------------------------------------------------------------------------
PROF = [(-0.1, RF), (FAIR_TOP, RF), (FAIR_TOP + NOSE * 0.42, RF * 0.76), (FAIR_TOP + NOSE * 0.76, RF * 0.4), (FAIR_TOP + NOSE, 0.22)]
N_HALF = 10
for side, part in ((-1.0, "fairing_l"), (1.0, "fairing_r")):
    for (y0, r0), (y1, r1) in zip(PROF, PROF[1:]):
        for k in range(N_HALF):
            a0, a1 = math.pi * k / N_HALF, math.pi * (k + 1) / N_HALF
            roll = (k in (3, 4)) if y1 <= FAIR_TOP else False
            q = []
            for (y, r) in ((y0, r0), (y1, r1)):
                for ang in (a0, a1):
                    q.append((side * r * math.sin(ang), y, r * math.cos(ang)))
                    q.append((side * (r - 0.12) * math.sin(ang), y, (r - 0.12) * math.cos(ang)))
            hull(q, C_FAIR2 if roll else C_FAIR, part)
    for z in (-1, 1):
        box((side * 0.0, -0.1, z * RF * 0.97 - 0.1), (side * 0.12, FAIR_TOP, z * RF * 0.97 + 0.1), C_YEL, part)
    for y in (0.8, 8.0, 15.4):  # (the frames that hold the tank)
        box((side * (R + 0.15), y - 0.1, -1.6), (side * (RF - 0.1), y + 0.1, 1.6), C_METAL, part)
    for k in range(6):  # (an orange band round the missile: a fuel round, at a glance)
        a0, a1 = math.pi * k / 6, math.pi * (k + 1) / 6
        hull([(side * r * math.sin(ang), y, r * math.cos(ang)) for r in (RF + 0.01, RF + 0.04) for ang in (a0, a1) for y in (11.0, 12.4)], C_FUEL, part)
# --- the motor -------------------------------------------------------------------------------------------------------------
cyl((0, -0.1, 0), (0, -BOOST * 0.72, 0), RF, C_MOTOR, "booster", n=20)
cyl((0, -BOOST * 0.72, 0), (0, -BOOST, 0), RF * 0.5, C_METAL, "booster", n=14, r1=RF * 0.78)
cyl((0, -BOOST + 0.03, 0), (0, -BOOST - 0.02, 0), RF * 0.66, C_SOOT, "booster", n=14)
for k in range(4):
    t = math.pi * 0.25 + k * math.pi * 0.5
    ca, sa = math.cos(t), math.sin(t)
    fin = [(RF - 0.1, -0.5), (RF - 0.1, -BOOST * 0.72), (RF + 2.6, -BOOST - 0.8), (RF + 2.6, -BOOST + 0.2)]
    hull([(ca * r + (-sa) * e, y, sa * r + ca * e) for (r, y) in fin for e in (-0.06, 0.06)], C_FAIR, "booster")

# --- the bake: one map, a pattern per surface, ambient occlusion over all ---------------------------------------------------
bmesh.ops.remove_doubles(BM, verts=BM.verts, dist=1e-6)
for e in BM.edges:  # (smooth round, sharp at the corners: the drum reads round, the boxes stay boxes)
    e.smooth = not (len(e.link_faces) == 2 and e.calc_face_angle(0.0) > math.radians(32.0))
me = bpy.data.meshes.new("fuel")
BM.to_mesh(me)
BM.free()
for p in me.polygons:
    p.use_smooth = True
me.color_attributes.active_color_name = "Col"
ob = bpy.data.objects.new("fuel", me)
sc = bpy.context.scene
sc.collection.objects.link(ob)
ob.select_set(True)
bpy.context.view_layer.objects.active = ob
bpy.ops.object.mode_set(mode="EDIT")
bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.uv.smart_project(angle_limit=math.radians(50.0), island_margin=0.004, scale_to_bounds=False)
bpy.ops.object.mode_set(mode="OBJECT")


def mix_mul(nt, a_, b_):
    m = nt.nodes.new("ShaderNodeMixRGB")
    m.blend_type = "MULTIPLY"
    m.inputs[0].default_value = 1.0
    nt.links.new(a_, m.inputs[1])
    nt.links.new(b_, m.inputs[2])
    return m.outputs[0]


def ramp(nt, src, stops):
    r = nt.nodes.new("ShaderNodeValToRGB")
    els = r.color_ramp.elements
    els[0].position, els[0].color = stops[0][0], (stops[0][1],) * 3 + (1,)
    els[1].position, els[1].color = stops[-1][0], (stops[-1][1],) * 3 + (1,)
    for pos, v in stops[1:-1]:
        e = els.new(pos)
        e.color = (v,) * 3 + (1,)
    nt.links.new(src, r.inputs[0])
    return r.outputs[0]


def noise(nt, tc, scale, detail=2.0, stretch=None):
    nz_ = nt.nodes.new("ShaderNodeTexNoise")
    nz_.inputs["Scale"].default_value = scale
    nz_.inputs["Detail"].default_value = detail
    if stretch:
        mp = nt.nodes.new("ShaderNodeMapping")
        mp.inputs["Scale"].default_value = stretch
        nt.links.new(tc.outputs["Object"], mp.inputs[0])
        nt.links.new(mp.outputs[0], nz_.inputs["Vector"])
    else:
        nt.links.new(tc.outputs["Object"], nz_.inputs["Vector"])
    return nz_.outputs["Fac"]


def pat_paint(nt, tc):
    a_ = ramp(nt, noise(nt, tc, 1.6, 4.0), [(0.36, 0.92), (0.66, 1.04)])
    b_ = ramp(nt, noise(nt, tc, 5.0, 3.0, (9.0, 9.0, 0.5)), [(0.42, 0.8), (0.6, 1.02)])
    c_ = ramp(nt, noise(nt, tc, 150.0), [(0.3, 0.92), (0.7, 1.05)])
    return mix_mul(nt, mix_mul(nt, a_, b_), c_)


def pat_metal(nt, tc):
    return mix_mul(nt, ramp(nt, noise(nt, tc, 40.0, 2.0, (1.0, 1.0, 12.0)), [(0.3, 0.8), (0.7, 1.15)]), ramp(nt, noise(nt, tc, 3.0, 3.0), [(0.4, 0.8), (0.65, 1.05)]))


def pat_plain(nt, tc):
    v = nt.nodes.new("ShaderNodeValue")
    v.outputs[0].default_value = 1.0
    return v.outputs[0]


def nodes_mat(name, pattern):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    for n_ in list(nt.nodes):
        nt.nodes.remove(n_)
    out_ = nt.nodes.new("ShaderNodeOutputMaterial")
    em = nt.nodes.new("ShaderNodeEmission")
    at = nt.nodes.new("ShaderNodeAttribute")
    at.attribute_name = "Col"
    tc = nt.nodes.new("ShaderNodeTexCoord")
    fac = pattern(nt, tc)
    nt.links.new(mix_mul(nt, at.outputs["Color"], fac), em.inputs["Color"])
    nt.links.new(em.outputs[0], out_.inputs["Surface"])
    return m


MATS = {"paint": nodes_mat("paint", pat_paint), "metal": nodes_mat("metal", pat_metal), "plain": nodes_mat("plain", pat_plain)}
ORDER = list(MATS)
for m_ in MATS.values():
    me.materials.append(m_)
_cd = me.attributes["Col"].data
_fc = [tuple(_cd[poly.loop_indices[0]].color[:3]) for poly in me.polygons]
for poly, c in zip(me.polygons, _fc):
    best = min(KIND, key=lambda k_: sum((c[i] - k_[i]) ** 2 for i in range(3)))
    poly.material_index = ORDER.index(KIND[best]) if sum((c[i] - best[i]) ** 2 for i in range(3)) < 0.002 else ORDER.index("plain")

import numpy as np  # noqa: E402

sc.render.engine = "CYCLES"
sc.cycles.device = "CPU"
sc.cycles.samples = 16
sc.render.bake.margin = 5
sc.world = bpy.data.worlds.new("w")
sc.world.light_settings.distance = 0.5


def bake(kind, img):
    for m_ in MATS.values():
        tn = m_.node_tree.nodes.new("ShaderNodeTexImage")
        tn.image = img
        m_.node_tree.nodes.active = tn
    bpy.ops.object.bake(type=kind)
    for m_ in MATS.values():
        m_.node_tree.nodes.remove(m_.node_tree.nodes.active)


emit = bpy.data.images.new("e", TEX, TEX, alpha=False, float_buffer=True)
ao = bpy.data.images.new("a", TEX, TEX, alpha=False, float_buffer=True)
bake("EMIT", emit)
bake("AO", ao)
E = np.array(emit.pixels[:], dtype=np.float32).reshape(TEX, TEX, 4)
A = np.array(ao.pixels[:], dtype=np.float32).reshape(TEX, TEX, 4)
F = E.copy()
F[..., :3] = np.clip(E[..., :3] * (0.42 + 0.58 * A[..., :1]), 0.0, 1.0)
F[..., :3] = np.where(F[..., :3] <= 0.0031308, F[..., :3] * 12.92, 1.055 * np.power(F[..., :3], 1 / 2.4) - 0.055)
albedo = bpy.data.images.new("fuel_pod_albedo", TEX, TEX, alpha=False)
albedo.pixels[:] = F.reshape(-1)
PNG = os.path.join(os.path.dirname(OUT), "fuel_pod_albedo.png")
albedo.filepath_raw = PNG
albedo.file_format = "PNG"
albedo.save()

# --- out: each part its own object, about its pivot -------------------------------------------------------------------------
me.materials.clear()
tex_mat = bpy.data.materials.new("fuel_pod")
tex_mat.use_nodes = True
_ti = tex_mat.node_tree.nodes.new("ShaderNodeTexImage")
_ti.image = albedo
tex_mat.node_tree.links.new(_ti.outputs[0], tex_mat.node_tree.nodes["Principled BSDF"].inputs["Base Color"])
objs = {}
tris = {}
src = bmesh.new()
src.from_mesh(me)
for i, part in enumerate(PARTS):
    b2 = src.copy()
    pl2 = b2.faces.layers.int["part"]
    bmesh.ops.delete(b2, geom=[f for f in b2.faces if f[pl2] != i], context="FACES")
    piv = Vector(bl(PIVOT[part]))
    for v in b2.verts:
        v.co -= piv
    m2 = bpy.data.meshes.new(part)
    b2.to_mesh(m2)
    b2.free()
    m2.materials.append(tex_mat)
    o = bpy.data.objects.new(part, m2)
    o.location = piv
    sc.collection.objects.link(o)
    objs[part] = o
    tris[part] = sum(len(p.vertices) - 2 for p in m2.polygons)
src.free()
bpy.data.objects.remove(ob)
for o in sc.objects:
    o.select_set(True)
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", use_selection=True, export_apply=True, export_normals=True, export_materials="NONE", export_vertex_color="NONE")
print("FUEL POD wrote %s: %s, %d tris" % (OUT, tris, sum(tris.values())))

# --- previews (the arm posed as the game folds it, and reaching out) --------------------------------------------------------
if SHOTS:
    os.makedirs(SHOTS, exist_ok=True)
    sc.render.engine = "BLENDER_WORKBENCH"
    sh = sc.display.shading
    sh.light = "STUDIO"
    sh.color_type = "TEXTURE"
    sh.show_cavity = True
    sh.background_type = "VIEWPORT"
    sh.background_color = (0.55, 0.55, 0.55)
    sc.render.resolution_x, sc.render.resolution_y = 800, 1000
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    sc.collection.objects.link(cam)
    sc.camera = cam
    cam.data.lens = 50
    from mathutils import Matrix  # noqa: E402

    def show(*names):
        for n_, o in objs.items():
            o.hide_render = n_ not in names

    def shot(name, game_pos, game_tgt):
        cam.location = Vector(bl(game_pos))
        cam.rotation_euler = (Vector(bl(game_tgt)) - cam.location).to_track_quat("-Z", "Y").to_euler()
        sc.render.filepath = os.path.join(SHOTS, name + ".png")
        bpy.ops.render.render(write_still=True)

    def pose(yaw, pa, pb, pn, ext):
        """The arm as the game poses it: game rotations about the pivots (yaw about y; pitches about x)."""
        def gm(rot_y=0.0, rot_x=0.0, at=(0, 0, 0)):
            # (a game-space transform, as a Blender matrix: Blender = C * game * C^-1, C the axis swap)
            C = Matrix(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))
            g = Matrix.Translation(Vector(at)) @ Matrix.Rotation(rot_y, 4, "Y") @ Matrix.Rotation(rot_x, 4, "X")
            return C @ g @ C.inverted()
        T = gm(yaw, 0, PIVOT["arm_t"])
        A_ = T @ gm(0, pa, tuple(Vector(PIVOT["arm_a"]) - Vector(PIVOT["arm_t"])))
        B_ = A_ @ gm(0, pb - pa, tuple(Vector(PIVOT["arm_b"]) - Vector(PIVOT["arm_a"])))
        BX = B_ @ gm(0, 0, (0, 0, -ext))
        N_ = BX @ gm(0, pn - pb, tuple(Vector(PIVOT["arm_n"]) - Vector(PIVOT["arm_bx"])))
        for nm, mt in (("arm_t", T), ("arm_a", A_), ("arm_b", B_), ("arm_bx", BX), ("arm_n", N_)):
            objs[nm].matrix_world = mt

    for k_, (cx, cz) in enumerate(((-1, -1), (1, -1), (-1, 1), (1, 1))):
        lo = objs["leg"] if k_ == 0 else objs["leg"].copy()
        if k_:
            sc.collection.objects.link(lo)
            objs["leg%d" % k_] = lo
        lo.location = Vector(bl((cx * 2.58, LEG_H0, cz * 2.58)))
        lo.rotation_euler = (0, 0, math.atan2(cz, cx) * -1.0)
    BODY = ("tank", "thrusters", "leg", "leg1", "leg2", "leg3", "arm_t", "arm_a", "arm_b", "arm_bx", "arm_n")
    show(*BODY)
    pose(0.0, 0.0, math.pi, math.pi, 0.0)
    shot("folded_front", (14, 12, -26), (0, 8, 0))
    shot("folded_top", (8, 30, -14), (0, 12, 0))
    pose(math.radians(-30), math.radians(42), math.radians(-20), -math.pi * 0.5, 2.6)
    shot("reach_front", (18, 13, -24), (0, 9, -3))
    shot("reach_back", (-16, 14, 22), (0, 9, -3))
    pose(0.0, 0.0, math.pi, math.pi, 0.0)
    show(*BODY, "fairing_l", "fairing_r", "booster")
    shot("missile", (26, 10, -38), (0, 8, 0))
