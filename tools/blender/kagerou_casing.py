"""THE NEW KAGEROU'S ARMOUR CASING, feet first (the Developer 2026-11-09: "try the feet casing first, note the distinct features and try to reproduce via whatever means").
Hand-built plates over the inner frame (kagerou_frame.py), on the new skeleton. The foot's features, from the official Type-89 sheet and kit photos: the overhanging instep hood with
three recessed bolts; a big hexagon guard each side of the ankle, one wall with the hood, a V notch over the black ankle; the orange diagonal strap on that black ankle; the dark tongue
with its orange port under the hood's lip; the horseshoe toe rim with angled grooves and notches at the front; the two-tier stepped heel with its collar.
Rigid parts named <part>_<colour>, each object's origin on its joint: footr/footl on the ankle, shinr/shinl (the black ankle sock) on the knee. Nothing in the game reads it yet.
Run: blender -b -P tools/blender/kagerou_casing.py [-- --render <dir>]
Out: assets/tsf/lore/src/kagerou_casing.blend, assets/tsf/lore/kagerou_casing.glb
Foot pieces are written in the foot's own terms: x out from the foot's centre, y height off the ground, f forward of the ankle.
"""
import json
import math
import os
import sys

import bmesh
import bpy
from mathutils import Vector, Quaternion
from mathutils.geometry import tessellate_polygon

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, "assets", "tsf", "lore")
K = json.load(open(os.path.join(OUT, "kagerou_skeleton.json")))
COL = {"gold": (0.72, 0.52, 0.08), "cas": (0.2, 0.22, 0.3), "casn": (0.2, 0.22, 0.3), "casl": (0.27, 0.29, 0.38), "casd": (0.09, 0.1, 0.14), "tongue": (0.055, 0.055, 0.06), "tongue2": (0.14, 0.14, 0.15), "intake": (0.012, 0.012, 0.014),
       "orange": (0.95, 0.42, 0.06), "bolt": (0.42, 0.44, 0.5)}
MESH = {}
FS = K["foot_shape"]


def interp(table, x):
    """Straight lines between (x, y) points."""
    if x <= table[0][0]:
        return table[0][1]
    for a, b in zip(table, table[1:]):
        if x <= b[0]:
            return a[1] + (b[1] - a[1]) * (x - a[0]) / (b[0] - a[0])
    return table[-1][1]


def T(f):
    """The longer forefoot: distances forward of the ankle, as first drawn, to where they now are."""
    return f if f <= FS["from"] else FS["from"] + (f - FS["from"]) * FS["stretch"]


def U(f):
    """The underside of the foot off the ground, f forward of the ankle: heel pad, arch, ball pad, toe lift."""
    return interp(FS["sole"], f)
ANK = Vector(K["side"]["ankle"])
KNEE = Vector(K["side"]["knee"])


def P(x, y, f):
    return Vector((ANK.x + x, y, ANK.z - f))


def emit(part, col, rings, close=True):
    vs, fs = MESH.setdefault((part, col), ([], []))
    base = len(vs)
    n = len(rings[0])
    for r in rings:
        vs.extend(r)
    for i in range(len(rings) - 1):
        for j in range(n):
            a = base + i * n + j
            b = base + i * n + (j + 1) % n
            fs.append((a, b, b + n, a + n))
    if close:
        fs.append(tuple(base + j for j in range(n)))
        fs.append(tuple(base + (len(rings) - 1) * n + j for j in range(n)))


def lerp2(a, b, t):
    return (a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t)


def ch(a, b, c):
    return [(a - c, b), (a, b - c), (a, -b + c), (a - c, -b), (-a + c, -b), (-a, -b + c), (-a, b - c), (-a + c, b)]


def side_prism(col, poly, xs, part="foot"):
    """An outline in (f, y) extruded across x: xs are (x, shrink): each ring is the outline shrunk toward its middle by that much."""
    cf = sum(p[0] for p in poly) / len(poly)
    cy = sum(p[1] for p in poly) / len(poly)
    rings = []
    for x, s in xs:
        ring = []
        for f, y in poly:
            d = math.hypot(f - cf, y - cy)
            k = max(0.0, (d - s) / d)
            ring.append(P(x, cy + (y - cy) * k, cf + (f - cf) * k))
        rings.append(ring)
    emit(part, col, rings)


def disc(col, c, e1, e2, n, r1, r2, h0, h1, sides=12):
    """An oval plate on a surface: c its centre, e1 and e2 across it, n out of it; heights h0 to h1 off the surface."""
    rings = []
    for h in (h0, h1):
        rings.append([c + e1 * (r1 * math.cos(2 * math.pi * (j + 0.5) / sides)) + e2 * (r2 * math.sin(2 * math.pi * (j + 0.5) / sides)) + n * h for j in range(sides)])
    emit("foot", col, rings)


def bar(col, c, e1, e2, n, ang, ln, wd, h0, h1):
    """A straight bar on a surface, for the slashes on bolts and the port's cross."""
    a = e1 * math.cos(ang) + e2 * math.sin(ang)
    b = e1 * -math.sin(ang) + e2 * math.cos(ang)
    emit("foot", col, [[c + (a * x + b * y) + n * h for x, y in ((-ln, -wd), (ln, -wd), (ln, wd), (-ln, wd))] for h in (h0, h1)])


# ---- the toe rim: a horseshoe swept round the foot. Stations from the rear of the right side to the middle of the toe: (outer x, outer f, inner x, inner f, height)
RIM = [(1.22, 0.55, 0.62, 0.55, 0.95), (1.3, 1.05, 0.72, 1.05, 1.12),
       (1.31, 1.32, 0.72, 1.3, 1.1), (1.2, 1.37, 0.72, 1.35, 0.98), (1.2, 1.47, 0.72, 1.45, 0.97), (1.31, 1.52, 0.72, 1.5, 1.06),  # the first groove
       (1.3, 1.85, 0.71, 1.85, 0.98),
       (1.27, 2.1, 0.68, 2.08, 0.9), (1.16, 2.15, 0.66, 2.13, 0.79), (1.15, 2.25, 0.64, 2.22, 0.77), (1.25, 2.3, 0.63, 2.27, 0.86),  # the second groove
       (1.12, 2.75, 0.52, 2.6, 0.7), (0.88, 3.18, 0.36, 2.82, 0.56), (0.66, 3.42, 0.28, 2.9, 0.48),
       (0.52, 3.48, 0.25, 2.9, 0.44), (0.47, 3.1, 0.24, 2.92, 0.15), (0.32, 3.1, 0.22, 2.92, 0.15), (0.28, 3.52, 0.2, 2.93, 0.44),  # the notch at the front
       (0.0, 3.58, 0.0, 2.96, 0.42)]


def rim():
    full = RIM + [(-a, b, -c, d, h) for a, b, c, d, h in reversed(RIM[:-1])]
    rings = []
    LEAN = [0.0, 0.12, 0.2, 0.2, 0.2, 0.2, 0.2, 0.2, 0.2, 0.2, 0.2, 0.1]
    last = len(full) - 1
    for n, (ox, of, ix, if_, h) in enumerate(full):
        ball = max(0.0, 1.0 - abs(of - 1.9))  # broadest and tallest at the ball of the foot
        ox *= 1.0 + 0.09 * ball
        h += 0.12 * ball
        of, if_ = T(of), T(if_)
        lift = U(of)
        if of > T(2.54):  # the toe, wherever the forefoot's length puts it
            h += lift
        o, i = (ox, of), (ix, if_)
        m = min(n, last - n)
        lean = LEAN[m] if m < len(LEAN) else 0.0  # the side of the rim leans forward going up, so its grooves do
        q = [(o, lift), (lerp2(o, i, 0.15), lift + (h - lift) * 0.62), (lerp2(o, i, 0.4), h), (lerp2(o, i, 0.8), h * 0.96), (i, U(if_) + 0.05)]
        rings.append([P(p[0], y, p[1] + lean * y) for p, y in q])
    emit("foot", "cas", rings)


# ---- the tongue: (f, half width, height down the middle, height at the edge)
def tongue_station(f, hw, top, e):
    f = T(f)
    lift = U(f) if f > T(2.54) else 0.0
    return (f, hw, top + lift, e + lift)


TONGUE = [tongue_station(*q) for q in ((0.6, 0.75, 1.6, 1.0), (1.2, 0.78, 1.38, 0.85), (1.75, 0.76, 1.12, 0.78), (2.2, 0.68, 0.92, 0.66), (2.65, 0.5, 0.62, 0.5), (2.95, 0.22, 0.34, 0.3))]


def tongue_top(f):
    for a, b in zip(TONGUE, TONGUE[1:]):
        if a[0] <= f <= b[0]:
            t = (f - a[0]) / (b[0] - a[0])
            return a[2] + (b[2] - a[2]) * t
    return TONGUE[-1][2]


def tongue():
    emit("foot", "tongue", [[P(x, y, f) for x, y in ((-hw, min(U(f) + 0.3, e - 0.04)), (hw, min(U(f) + 0.3, e - 0.04)), (hw, e), (hw * 0.62, top), (-hw * 0.62, top), (-hw, e))] for f, hw, top, e in TONGUE])
    # the lighter stripe tapering down the middle
    st = [(T(1.3), 0.34), (T(2.0), 0.3), (T(2.5), 0.16), (T(2.85), 0.05)]
    emit("foot", "tongue2", [[P(x, tongue_top(f) + y, f) for x, y in ((-a, -0.03), (a, -0.03), (a * 0.8, 0.025), (-a * 0.8, 0.025))] for f, a in st])
    # the port under the hood's lip: a black recess, an orange disc, a black cross
    f = 1.98
    c = P(0, tongue_top(f), f)
    n = (P(0, 0.94, 0.34) - P(0, 0, 0)).normalized()
    e1 = Vector((1, 0, 0))
    e2 = n.cross(e1).normalized()
    disc("intake", c, e1, e2, n, 0.34, 0.46, -0.04, 0.012)
    disc("orange", c, e1, e2, n, 0.24, 0.33, -0.02, 0.03)
    for ang in (math.pi / 4, 3 * math.pi / 4):
        bar("intake", c, e1, e2, n, ang, 0.21, 0.022, 0.02, 0.04)
    disc("intake", c, e1, e2, n, 0.075, 0.075, 0.02, 0.045, 8)


# ---- the hood over the instep, its section in (f, y)
HOOD_TILT = math.radians(10.0)  # (the Developer 2026-11-09: "angle the lace strap type plate down a little bit")


def tilt(f, y):
    """Turned nose-down about the hood's rear."""
    df, dy = f - 0.9, y - 1.9
    c, s_ = math.cos(HOOD_TILT), math.sin(HOOD_TILT)
    return (0.9 + df * c + dy * s_, 1.9 - df * s_ + dy * c)


HOOD = [tilt(*q) for q in ((0.92, 2.35), (2.0, 2.12), (2.2, 1.96), (2.2, 1.76), (2.08, 1.6), (0.9, 1.5))]


def hood():
    side_prism("cas", HOOD, [(-1.16, 0.08), (-1.08, 0.0), (1.08, 0.0), (1.16, 0.08)])
    # three recessed bolts on the sloped top: two behind, one before
    a0, a1 = Vector(HOOD[0]), Vector(HOOD[1])
    slope = (a1 - a0).normalized()
    n = (P(0, slope.x, -slope.y) - P(0, 0, 0)).normalized()  # (f, y) rotated up
    e1 = Vector((1, 0, 0))
    e2 = n.cross(e1).normalized()
    for x, t in ((-0.58, 0.3), (0.58, 0.3), (0.0, 0.72)):
        f = a0.x + (a1.x - a0.x) * t
        y = a0.y + (a1.y - a0.y) * t
        c = P(x, y, f)
        disc("casd", c, e1, e2, n, 0.27, 0.27, -0.02, 0.012)
        disc("bolt", c, e1, e2, n, 0.2, 0.2, -0.01, 0.03)
        bar("casd", c, e1, e2, n, 0.9, 0.17, 0.025, 0.02, 0.04)
    # a black bulkhead behind the opening under the hood, so nothing shows through
    side_prism("intake", [(0.68, 1.62), (0.82, 1.62), (0.82, 0.72), (0.68, 0.72)], [(-1.08, 0.0), (1.08, 0.0)])
    # the lip's band across the front
    side_prism("casl", [tilt(*q) for q in ((2.2, 1.96), (2.24, 1.92), (2.24, 1.8), (2.2, 1.76))], [(-1.02, 0.0), (1.02, 0.0)])


# ---- the wall each side: the guard's outline in (f, y), the V over the ankle
WALL = [tilt(1.55, 2.22), (0.55, 1.72), (-0.3, 2.3), (-1.05, 2.35), (-1.5, 1.55), (-0.85, 0.42), (0.35, 0.64), (1.05, 0.95), tilt(1.6, 1.55)]
GUARD = [(-1.15, 1.42), (-0.68, 1.97), (0.42, 1.84), (0.88, 1.28), (0.42, 0.84), (-0.68, 0.74)]


def walls():
    for sd in (-1, 1):
        side_prism("cas", WALL, [(sd * 1.06, 0.0), (sd * 1.26, 0.0), (sd * 1.36, 0.08)])
        cf = sum(p[0] for p in GUARD) / len(GUARD)
        cy = sum(p[1] for p in GUARD) / len(GUARD)
        big = [(cf + (f - cf) * 1.08, cy + (y - cy) * 1.08) for f, y in GUARD]
        side_prism("casd", big, [(sd * 1.33, 0.0), (sd * 1.375, 0.0)])
        side_prism("casl", GUARD, [(sd * 1.36, 0.0), (sd * 1.42, 0.0), (sd * 1.45, 0.05)])


# ---- the heel: two tiers and a collar; stations (y, centre f, half f, half x)
HEEL_LOW = [(0.0, -1.42, 0.55, 1.14), (0.18, -1.4, 0.72, 1.3), (0.85, -1.375, 0.6, 1.1)]
HEEL_UP = [(0.8, -1.38, 0.55, 0.92), (1.75, -1.4, 0.42, 0.9)]
# the cup round the back of the ankle (the Developer 2026-11-09: "raise the heel cuff higher so it's fully behind the ankle", "shape the ankle plate around the back of the ankle more like a cup"):
# centre f; half across and half deep, inside and out; how far round each way (degrees from straight behind); rim height at the back and where it meets the side walls
CUP = {"c": -0.15, "ai": 1.08, "ao": 1.36, "bi": 1.3, "bo": 1.58, "sweep": 82.0, "back": 2.92, "side": 2.32, "foot": 1.3}


def side_plate(col, sd, outline, x, h=0.04):
    """A plate lying on the sloped side of the heel: outline in (f, y)."""
    emit("foot", col, [[P(sd * (x(y) + o), y, f) for f, y in outline] for o in (-0.01, h)])


def cup_point(deg, t, y):
    """On the cup: deg round from straight behind, t through the shell from inside (0) to outside (1 and past)."""
    c = CUP
    r = math.radians(deg)
    return P(math.sin(r) * (c["ai"] + (c["ao"] - c["ai"]) * t), y, c["c"] - math.cos(r) * (c["bi"] + (c["bo"] - c["bi"]) * t))


def cup_top(deg):
    c = CUP
    return c["side"] + (c["back"] - c["side"]) * math.cos(math.radians(deg) / math.radians(c["sweep"]) * math.pi / 2)


def cup():
    c = CUP
    N = 16
    rings = []
    for i in range(N + 1):
        deg = -c["sweep"] + 2.0 * c["sweep"] * i / N
        top = cup_top(deg)
        rings.append([cup_point(deg, t, y) for t, y in ((0.0, c["foot"]), (0.0, top - 0.1), (0.25, top), (0.75, top), (1.0, top - 0.12), (1.0, c["foot"]))])
    emit("foot", "cas", rings)
    # the inset panel curving across the back of it
    rings = []
    for i in range(7):
        deg = -36.0 + 12.0 * i
        rings.append([cup_point(deg, t, y) for t, y in ((0.97, 2.08), (1.1, 2.08), (1.1, 2.6), (0.97, 2.6))])
    emit("foot", "casd", rings)


def heel():
    for col, st in (("cas", HEEL_LOW), ("casl", HEEL_UP)):
        emit("foot", col, [[P(x, y, cf + w) for x, w in ch(hx, hf, min(hx, hf) * 0.3)] for y, cf, hf, hx in st])
    # the inset panels on the back of each tier
    for col, y0, y1, f0, f1, x0, x1 in (("casd", 1.0, 1.55, -1.896, -1.807, 0.6, 0.5), ("casd", 0.26, 0.66, -2.1, -2.03, 0.95, 0.85)):
        emit("foot", col, [[P(x, y, f - o) for x, y, f in ((-x0, y0, f0), (x0, y0, f0), (x1, y1, f1), (-x1, y1, f1))] for o in (-0.01, 0.03)])
    # the stepped plate on each side of the lower tier
    for sd in (-1, 1):
        side_plate("casl", sd, [(-1.86, 0.55), (-1.6, 0.4), (-1.35, 0.68), (-1.05, 0.48), (-1.05, 0.2), (-1.86, 0.2)], lambda y: 1.3 - max(0.0, y - 0.18) * 0.2985)


# ---- the black ankle above the foot and its orange strap: on the shin, in the shin's frame
def sock():
    d = (ANK - KNEE).normalized()
    L = (ANK - KNEE).length
    x = Vector((1, 0, 0))
    u = (x - x.dot(d) * d).normalized()
    w = u.cross(d).normalized()
    k = FS["ankle"]  # (the Developer 2026-11-09: "shrink the black ball bit to allow the armor casing around it to show")
    S = lambda a, v, b: KNEE + u * (a * k) + d * (L + (v - L) * k) + w * (b * k)
    st = [(L - 1.15, 0.66, 0.72), (L - 0.55, 1.0, 0.88), (L - 0.1, 1.0, 0.86)]
    emit("shin", "intake", [[S(a, v, b) for a, b in ch(hu, hw, 0.25)] for v, hu, hw in st])

    def hu_at(v):
        t = max(0.0, min(1.0, (v - st[0][0]) / (st[1][0] - st[0][0])))
        return st[0][1] + (st[1][1] - st[0][1]) * t

    # the strap: down from high behind to low in front, both sides, enough rings to lie on the sock as it flares
    N = 7
    pts = [(L - 0.96 + (0.84 * i / (N - 1)), -0.42 + (0.98 * i / (N - 1))) for i in range(N)]
    for sd in (-1, 1):
        emit("shin", "orange", [[S(sd * (hu_at(v + dv) + o), v + dv, ww) for dv, o in ((-0.16, 0.012), (0.16, 0.012), (0.16, 0.04), (-0.16, 0.04))] for v, ww in pts])


# ---- the shin and knee (the Developer 2026-11-09: "alright shin and knee casings next"). In the shin's frame: u out, v down from the knee, w forward.
HIP = Vector(K["side"]["hip"])
_d = (ANK - KNEE).normalized()
SHIN_L = (ANK - KNEE).length
_u = (Vector((1, 0, 0)) - Vector((1, 0, 0)).dot(_d) * _d).normalized()
_w = _u.cross(_d).normalized()


def Sh(u, v, w):
    return KNEE + _u * u + _d * v + _w * w


def leg_ring(v, ao, ai, fr, re, n=0.01, dn=0.5, dv=None):
    """A section round the shin: half widths out and in, depth to the front ridge and the rear; n is the half width of the slot in the back, dn how far in its floor is. dv moves each corner down."""
    pts = [(0.0, fr), (0.55 * ao, fr * 0.88), (ao, fr * 0.35), (ao, -re * 0.4), (0.7 * ao, -re), (n, -re), (n * 0.9, -dn), (-n * 0.9, -dn), (-n, -re), (-0.7 * ai, -re), (-ai, -re * 0.4), (-ai, fr * 0.35), (-0.55 * ai, fr * 0.88)]
    dv = dv or [0.0] * len(pts)
    return [Sh(a, v + d, b) for (a, b), d in zip(pts, dv)]


# the knee block: (v, half out, half in, front, rear, half width of the slot behind)
BLOCK = [(-0.85, 1.1, 1.05, 1.0, 1.02, 0.6), (-0.45, 1.28, 1.22, 1.26, 1.3, 0.6), (0.75, 1.18, 1.12, 1.26, 1.38, 0.6), (1.25, 1.02, 0.98, 1.1, 1.3, 0.52), (1.6, 0.9, 0.86, 0.98, 1.24, 0.02)]
TOP_EDGE = [0.35, 0.12, -0.28, -0.12, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, -0.12, -0.28, 0.12]  # the block's top edge: wings up at the sides, dipping in the middle where the thigh's plate lands
# (the Developer 2026-11-09: the swell "ends about halfway" down the shin: the point now stops there too)
CHEVRON = [0.35, 0.23, 0.02, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.02, 0.23]  # the block's lower edge comes to a point down the front
HALF_CHEVRON = [d * 0.45 for d in CHEVRON]
SHIN_ST = [(0.8, 0.88, 0.86, 1.04, 1.3), (1.5, 0.85, 0.83, 1.02, 1.26), (2.6, 0.78, 0.76, 0.94, 1.12), (SHIN_L - 1.25, 0.66, 0.64, 0.8, 0.95)]
HEM = [0.32, 0.2, 0.0, -0.06, -0.1, -0.1, -0.1, -0.1, -0.1, -0.1, -0.06, 0.0, 0.2]  # the hem dips to the front


def block_dv(i):
    return TOP_EDGE if i == 0 else CHEVRON if i == len(BLOCK) - 1 else HALF_CHEVRON if i == len(BLOCK) - 2 else [0.0] * 13


def knee():
    rings = []
    for i, (v, ao, ai, fr, re, n) in enumerate(BLOCK):
        rings.append(leg_ring(v, ao, ai, fr, re, n, re if n < 0.05 else 0.5, block_dv(i)))
    emit("shin", "cas", rings)
    # the arrow on the front of the knee, pointing down: a half each side of the ridge, lying on the block
    centre = [(q[0] + block_dv(i)[0], q[3]) for i, q in enumerate(BLOCK)]
    shoulder = [(q[0] + block_dv(i)[1], q[3] * 0.88) for i, q in enumerate(BLOCK)]
    wide = [(q[0], q[1]) for q in BLOCK]

    def front(u, v):
        t = min(1.0, abs(u) / (0.55 * interp(wide, v)))
        return interp(centre, v) + (interp(shoulder, v) - interp(centre, v)) * t

    half_arrow = [(0.0, -0.4), (0.72, -0.4), (0.72, 0.75), (0.3, 1.3), (0.0, 1.9), (0.0, 0.75)]
    for sd in (-1, 1):
        emit("shin", "casl", [[Sh(sd * u, v, front(u, v) + o) for u, v in half_arrow] for o in (-0.02, 0.14)])
    # the light horseshoe round the slot at the back
    rear = [(q[0], q[4]) for q in BLOCK]
    half = [(0.64, 0.25), (0.64, 0.85), (0.58, 1.18), (0.38, 1.42), (0.0, 1.56)]
    path = half + [(-a, b) for a, b in reversed(half[:-1])]
    rings = []
    for u, v in path:
        dx, dy = u, v - 0.6
        m = math.hypot(dx, dy)
        ou, ov = u + dx / m * 0.17, v + dy / m * 0.17
        rw = -interp(rear, v)
        rings.append([Sh(u, v, rw + 0.02), Sh(ou, ov, rw + 0.02), Sh(ou, ov, rw - 0.05), Sh(u, v, rw - 0.05)])
    emit("shin", "casl", rings)


def shin_casing():
    # (the main shell is now knee_shell, one piece with the calf; this is only the narrower step under the hem)
    v, ao, ai, fr, re = SHIN_ST[-1]
    # the narrower step under the hem
    k = 0.86
    emit("shin", "cas", [leg_ring(v + o, ao * k, ai * k, fr * k, re * k, dn=re * k, dv=[d * 0.6 for d in HEM]) for o in (-0.1, 0.32)])


def knee_guard():
    """The long kneecap guard rising off the knee block up over the thigh (the Developer 2026-11-09: "add the long kneecap thing guard that points up over the knee"). On the shin: its top swings forward clear of the thigh as the knee bends."""
    def ring(v, a, fr, bk, dv=(0.0,) * 7):
        pts = [(0.0, fr), (0.55 * a, fr), (a, fr - 0.22), (a, bk), (-a, bk), (-a, fr - 0.22), (-0.55 * a, fr)]
        return [Sh(u, v + d, w) for (u, w), d in zip(pts, dv)]

    emit("shin", "cas", [ring(-3.1, 0.62, 1.38, 1.06), ring(-2.8, 0.84, 1.78, 1.02), ring(-1.0, 0.9, 1.88, 1.05), ring(-0.25, 0.92, 2.0, 1.25), ring(0.25, 0.55, 1.58, 1.38, (0.45, 0.25, 0.0, 0.0, 0.0, 0.0, 0.25))])
    # the seam down the middle, the two small bolts near the top (the kit's)
    fr = [(-2.8, 1.78), (-1.0, 1.88), (-0.25, 2.0)]
    emit("shin", "casd", [[Sh(u, v, interp(fr, v) + o) for u, o in ((-0.025, -0.01), (0.025, -0.01), (0.025, 0.012), (-0.025, 0.012))] for v in (-2.5, -1.0, -0.3)])
    for u0 in (-0.2, 0.2):
        v0 = -2.62
        w0 = interp(fr, v0)
        emit("shin", "casd", [[Sh(u0 + 0.08 * math.cos(i * math.pi / 4), v0 + 0.08 * math.sin(i * math.pi / 4), w0 + o) for i in range(8)] for o in (-0.01, 0.015)])


# the swell up each side of the block and round the foot of the guard (the Developer 2026-11-09: "and the swell that comes up and around the kneecap from the sides"):
# (v, inner edge, outer edge, front, rear end)
# (the Developer 2026-11-09: "still too big and extend a bit too far down the shin, the actual model is built like a very muscular athlete calf": slimmer, widest just under the knee, gone into the shin much sooner.)
# (the Developer 2026-11-09, red line drawn on the head-on image: widest about the knee, an angular cut in to the shin about 2 m below it, straight on down.) Each side its own: the outer widest lower than the inner. (v, inner edge, outer edge, front, rear end), before the knee section's scale.
SWELL_OUT = [(-0.75, 0.96, 1.18, 1.0, 0.3), (-0.28, 0.97, 1.36, 1.3, 0.1), (0.4, 0.62, 1.66, 1.5, -0.05), (1.02, 0.42, 1.86, 1.54, -0.1), (1.45, 0.25, 1.46, 1.35, -0.1), (1.94, 0.15, 1.05, 1.16, 0.0), (2.15, 0.08, 0.62, 1.08, 0.55)]
SWELL_IN = [(-1.0, 0.96, 1.05, 1.0, 0.3), (-0.58, 0.97, 1.18, 1.3, 0.1), (0.0, 0.7, 1.5, 1.5, -0.05), (0.61, 0.5, 1.81, 1.54, -0.1), (1.25, 0.3, 1.37, 1.35, -0.1), (1.94, 0.15, 0.9, 1.16, 0.0), (2.15, 0.08, 0.62, 1.08, 0.55)]


def swell():
    for sd, table in ((1, SWELL_OUT), (-1, SWELL_IN)):
        rings = []
        for v, ui, uo, wf, rr in table:
            mid = (ui + uo) * 0.5
            out = [(ui, wf), (mid, wf * 0.95), (uo - 0.08, wf * 0.55), (uo, wf * 0.2), (uo - 0.06, rr)]
            back = [(uo - 0.32, rr), (uo - 0.3, wf * 0.2), (uo - 0.36, wf * 0.55 - 0.08), (mid, wf * 0.95 - 0.3), (ui + 0.02, wf - 0.3)]
            rings.append([Sh(sd * a, v, b) for a, b in out + back])
        emit("shin", "cas", rings)


# ---- the thigh (the Developer 2026-11-09: "thigh pieces next, I would say they are relatively sleek and subdued, because eventually the hip girdle piece goes over them").
# One smooth shell, v down from the hip: stops below the hip bearing, stays behind the knee guard. (v, half out, half in, front, rear)
# the top is a dome over the hip, up under the girdle (the Developer 2026-11-10, off the Meshy's cuts); narrower on the inside, clear of the pelvis
THIGH_ST = [(-0.88, 0.4, 0.35, 0.32, 0.3), (-0.78, 0.72, 0.62, 0.55, 0.5), (-0.62, 0.9, 0.68, 0.65, 0.62), (-0.4, 1.02, 0.7, 0.8, 0.76), (-0.1, 1.15, 0.74, 0.9, 0.82), (0.3, 1.25, 0.95, 0.98, 0.87), (0.75, 1.29, 1.01, 1.0, 0.93), (1.12, 1.27, 1.0, 1.0, 0.93), (1.68, 1.06, 0.95, 0.98, 0.92), (2.34, 0.86, 0.78, 0.92, 0.9), (2.9, 0.78, 0.76, 0.9, 0.9), (3.6, 0.95, 0.95, 1.0, 1.04)]  # the Developer 2026-11-10, orange lines on the trace: a rounded swell near the top, off the Meshy's own thigh
_TK = (KNEE - HIP).length / 4.68  # the shell follows the thigh's length
THIGH_ST = [(q[0] * _TK,) + q[1:] for q in THIGH_ST]
THIGH_TOP = [-0.35, -0.25, -0.05, 0.0, -0.05, -0.25, -0.35, -0.25, -0.05, 0.0, -0.05, -0.25]  # rising front and back of the bearing
THIGH_HEM = [-0.4, -0.35, -0.15, 0.0, 0.12, 0.3, 0.55, 0.3, 0.12, 0.0, -0.15, -0.35]  # up at the front for the orange X, down to a point at the back, into the knee's slot


def thigh_casing():
    d = (KNEE - HIP).normalized()
    x = Vector((1, 0, 0))
    u = (x - x.dot(d) * d).normalized()
    w = u.cross(d).normalized()
    Th = lambda a, v, b: HIP + u * a + d * v + w * b

    def ring(v, ao, ai, fr, re, dv=None):
        out = []
        for i in range(12):
            t = math.radians(30.0 * i)
            sn, cs = math.sin(t), math.cos(t)
            out.append(Th(sn * (ao if sn > 0 else ai), v + (dv[i] if dv else 0.0), cs * (fr if cs > 0 else re)))
        return out

    n = len(THIGH_ST)
    emit("thigh", "cas", [ring(*q, dv=THIGH_HEM if i == n - 1 else None) for i, q in enumerate(THIGH_ST)])


# ---- the hip girdle (the Developer 2026-11-09: "a J shaped piece with the curved J coming over the front down the thigh, the top of the J essentially being a kind of buttock for the mech, and appears to be where the jump units would eventually have their mount point").
# Swept from the buttock, over the hip, down the front of the thigh. Written from the hip joint: x from the machine's centre, y up, f forward. Each station: outer surface (f, y), inner surface (f, y), inner x, outer x.
J = [((-1.75, -0.6), (-1.28, -0.52), 1.05, 3.05), ((-2.15, 0.1), (-1.2, 0.15), 0.95, 3.15), ((-1.95, 0.95), (-1.05, 0.75), 1.0, 3.2), ((-0.95, 1.42), (-0.7, 0.95), 1.08, 3.25), ((0.2, 1.5), (0.2, 1.0), 1.08, 3.25),
     ((1.25, 1.15), (0.95, 0.72), 1.0, 3.2), ((1.72, 0.25), (1.22, 0.1), 0.92, 3.05), ((1.72, -0.66), (1.22, -0.66), 0.945, 2.99), ((1.63, -0.69), (1.22, -0.69), 0.945, 2.99), ((1.63, -0.77), (1.22, -0.77), 0.95, 2.985), ((1.72, -0.8), (1.22, -0.8), 0.95, 2.98), ((1.72, -1.6), (1.22, -1.6), 1.07, 2.9)]  # (the Developer 2026-11-09: the lower plate runs straight down, parallel with the body)


def Gd(x, y, f):
    return Vector((x, HIP.y + y, HIP.z - f))


def panel(col, st, o):
    """A plate lying on a surface: stations (x0, x1, f, y, out f, out y)."""
    emit("gird", col, [[Gd(x0, y, f), Gd(x1, y, f), Gd(x1, y + ny * o, f + nf * o), Gd(x0, y + ny * o, f + nf * o)] for x0, x1, f, y, nf, ny in st])


def girdle():
    rings = []
    for (of, oy), (nf, ny), x0, x1 in J:
        a = (of + (nf - of) * 0.22, oy + (ny - oy) * 0.22)
        rings.append([Gd(x1 - 0.12, oy, of), Gd(x1, a[1], a[0]), Gd(x1, ny, nf), Gd(x0, ny, nf), Gd(x0, a[1], a[0]), Gd(x0 + 0.12, oy, of)])
    vs, fs = MESH.setdefault(("gird", "cas"), ([], []))
    v0, f0 = len(vs), len(fs)
    emit("gird", "cas", rings)
    del fs[f0 + 6 + 5]  # the rear face the jump unit's mount is let into; the window below replaces it
    # the two stacked panels down the front, chamfered at their ends, the dark seam between them
    # (the Developer 2026-11-09: the panels follow the contours of the edge) an even border inside the J's own outline
    panel("casl", [(1.35, 2.815, 1.33, 1.0, 0.87, 0.5), (1.19, 2.93, 1.41, 0.84, 0.87, 0.5), (1.14, 2.83, 1.72, 0.25, 1.0, 0.0), (1.16, 2.79, 1.72, -0.4, 1.0, 0.0), (1.3, 2.63, 1.72, -0.54, 1.0, 0.0)], 0.05)  # 0.22 in from each side of the plate, 0.14 from the top and the seam
    # the seam between the two plates, let into the surface (the Developer 2026-11-09), its floor dark
    panel("casd", [(1.07, 2.88, 1.625, -0.695, 1.0, 0.0), (1.07, 2.88, 1.625, -0.765, 1.0, 0.0)], 0.015)
    # the dark ribbed belt along the inner edge of the top
    # (off for now, the Developer 2026-11-09)
    # for i in range(5):
    #     fc = -0.85 + 1.8 * i / 4.0
    #     top = 1.42 if -0.4 < fc < 0.5 else 1.3
    #     emit("gird", "casd", [[Gd(x, y, fc + ff) for ff, y in ((-0.17, 0.92), (0.17, 0.92), (0.17, top), (-0.17, top))] for x in (0.68, 1.1)])
    # on the back of the buttock: the round socket the jump unit will mount to, a small square port
    rear = [(q[0][1], q[0][0]) for q in J[:3]]

    def on_back(x, y, o):
        return Gd(x, y, interp(rear, y) - o)

    # the jump unit's mount (the Developer 2026-11-10, off the Meshy): a square flat recess let into the face, a raised block standing slightly proud of it
    XL, XR, YB, YT, DEPTH = 1.62, 2.42, 0.13, 0.92, 0.3
    A, B, C, D = v0 + 6 + 5, v0 + 6 + 0, v0 + 12 + 0, v0 + 12 + 5   # the removed face's corners
    P = len(vs)
    vs.extend([on_back(XL, YB, 0.0), on_back(XR, YB, 0.0), on_back(XR, YT, 0.0), on_back(XL, YT, 0.0)])
    Q = len(vs)
    vs.extend([on_back(XL, YB, -DEPTH), on_back(XR, YB, -DEPTH), on_back(XR, YT, -DEPTH), on_back(XL, YT, -DEPTH)])
    fs.extend([(A, B, P + 1, P), (B, C, P + 2, P + 1), (C, D, P + 3, P + 2), (D, A, P, P + 3)])
    for i in range(4):
        j = (i + 1) % 4
        fs.append((P + i, P + j, Q + j, Q + i))
    fs.append((Q, Q + 1, Q + 2, Q + 3))
    xc, yc, hx, hy = 2.02, 0.525, 0.32, 0.26
    emit("gird", "cas", [[on_back(xc + a_ * k, yc + b_ * k, o) for a_, b_ in ((-hx, -hy), (hx, -hy), (hx, hy), (-hx, hy))] for o, k in ((-DEPTH - 0.02, 1.0), (0.1, 1.0), (0.15, 0.88))])


# ---- the jump unit, rebuilt after the kit (the Developer 2026-11-10: "have you been using this reference" -> "Rebuild", the kit photo from the front quarter):
# a faceted body with a flat face, chunky at the hip end and tapering to the tail; broad plates either side of its top; a nozzle box under it; a V of broad
# chamfered fins at the tail and a small keel. In pixels of the old drawing's scale: x across (centre JU_CX), y down from the hip end, h out of the face.
JU_CX = 1010
JU_BODY = [(0, 52, 72), (40, 66, 104), (120, 68, 112), (420, 62, 104), (640, 54, 90), (705, 46, 72), (735, 34, 50)]  # (y, half width, depth): straight and blunt-ended like the kit's (the Developer 2026-11-10: the tapered one "looked like bananas")
JU_PLATE = [(50, None), (25, 92), (85, 136), (250, 136), (310, 102), (300, None)]  # the top plates' outline (y, x out from the centre; None = sunk in the body)
JU_SPLAY = -28.0  # degrees the tail turns outboard
JU_MOUNT = 100  # how far down the body the rod holds it (near the top, as on the kit)
JU_PX = 9.63 / 895.0 / 0.75
JU_SEC = ((-0.55, 0.5), (0.55, 0.5), (1.0, 0.16), (1.0, -0.16), (0.55, -0.5), (-0.55, -0.5), (-1.0, -0.16), (-1.0, 0.16))  # flat face, chamfered edges


def jump_unit():
    rear = [(q[0][1], q[0][0]) for q in J[:3]]
    y0, x0 = 0.525, 2.02
    S = JU_PX
    tw = lambda y: interp([(q[0], q[1]) for q in JU_BODY], min(max(y, 0), JU_BODY[-1][0]))
    td = lambda y: interp([(q[0], q[2]) for q in JU_BODY], min(max(y, 0), JU_BODY[-1][0]))
    # swung out from the hip as on the kit: the whole unit turned about the forward axis
    # splayed by turning it in the plane of its face, so the face stays square to the back (the Developer 2026-11-10: rolled about its length it looked "wonky")
    nm = Vector((0.0, 0.707, -0.707))    # out of its face: up and back
    q_ = Quaternion(nm, math.radians(JU_SPLAY))
    ax = q_ @ Vector((0.0, -0.707, -0.707))   # down the unit: down, back and out
    sx0 = q_ @ Vector((1.0, 0.0, 0.0))        # across it
    assert ax.x > 0.0, "splay must turn the tail outboard"
    ROD = 1.1  # (the Developer 2026-11-10: "they have a bit of rod length keeping them out")
    sock = Vector((x0, y0, interp(rear, y0)))
    base = sock + nm * (td(JU_MOUNT) / 2 * S + ROD) + Vector((0.25, 0.0, 0.0))  # a little outboard of the socket, the rod angled out to it
    U = lambda px, py, h: (lambda q: Gd(q.x, q.y, q.z))(base + sx0 * ((px - JU_CX) * S) + ax * ((py - JU_MOUNT) * S) + nm * (h * S))

    # the rod from the socket out to the unit's back, a hinge block where it plugs in
    G_ = lambda q: Gd(q.x, q.y, q.z)
    ring_ = lambda c, r: [G_(c + sx0 * (r * math.cos(math.radians(22.5 + 45 * i))) + ax * (r * math.sin(math.radians(22.5 + 45 * i)))) for i in range(8)]
    emit("gird", "casd", [ring_(sock - nm * 0.25, 0.16), ring_(base, 0.16)])
    emit("gird", "casl", [[G_(sock + sx0 * a_ + ax * b_ + nm * h) for a_, b_ in ((-0.3, -0.25), (0.3, -0.25), (0.3, 0.25), (-0.3, 0.25))] for h in (-0.1, 0.3)])

    # the body
    emit("gird", "cas", [[U(JU_CX + w * a_, y, d * b_) for a_, b_ in JU_SEC] for y, w, d in JU_BODY])

    def plate(pts, col, h0, h1):  # a flat plate, outline in (x, y), between two heights
        emit("gird", col, [[U(x, y, h) for x, y in pts] for h in (h0, h1)])

    # the broad plates either side of the top, stepped up towards the face (the inboard one smaller, to clear the hip)
    for sd in (1, -1):
        k_ = 1.0
        q = [(JU_CX + sd * (0.6 * tw(y) if x is None else tw(y) * 0.4 + (x - tw(y) * 0.4) * k_), y) for y, x in JU_PLATE]
        plate(q, "cas", 4, 22)
        if sd > 0:  # the kit's orange chevron on the outboard plate
            plate([(JU_CX + 95, 120), (JU_CX + 122, 150), (JU_CX + 95, 180), (JU_CX + 95, 166), (JU_CX + 110, 150), (JU_CX + 95, 134)], "orange", 20, 26)

    # the V of fins at the tail: long plates swept out from the body, their outer ends chamfered (the inboard one shorter)
    for sd in (1, -1):
        L = 230
        W = 72
        a = math.radians(38)
        dx, dy = sd * math.sin(a), math.cos(a)
        nx, ny = sd * math.cos(a), -math.sin(a)
        r0 = (JU_CX + sd * 0.35 * tw(620), 620)
        P = lambda t, s: (r0[0] + dx * t + nx * s, r0[1] + dy * t + ny * s)
        plate([P(0, W / 2), P(L - 28, W / 2), P(L, W / 2 - 26), P(L, -W / 2 + 8), P(L - 14, -W / 2), P(-40, -W / 2)], "cas", -9, 9)
    # a small keel on the face at the tail
    kp = [(560, 0.4), (640, 70), (720, 92), (760, 80), (730, 0.4)]
    emit("gird", "cas", [[U(JU_CX + o, y, (h if h > 1 else td(y) * h)) for y, h in kp] for o in (-7, 7)])

    # the nozzle box under the body (the kit's bare metal), open towards the tail, the engine's glow in it
    ny0, ny1 = 330, 560
    def nz(y, out):
        a_ = 0.62 * tw(y)
        h0 = -0.5 * td(y) + 12
        return [U(JU_CX - a_, y, h0), U(JU_CX + a_, y, h0), U(JU_CX + a_, y, h0 - out), U(JU_CX - a_, y, h0 - out)]
    emit("gird", "casl", [nz(ny0, 14), nz(ny0 + 70, 56), nz(ny1, 62)])
    a_e, h_e = 0.62 * tw(ny1), -0.5 * td(ny1) + 12
    emit("gird", "intake", [[U(JU_CX + sx_ * (a_e - 7), y, h) for sx_, h in ((-1, h_e - 8), (1, h_e - 8), (1, h_e - 55), (-1, h_e - 55))] for y in (ny1 - 4, ny1 + 1)])
    emit("gird", "orange", [[U(JU_CX + sx_ * a_e * 0.5, y, h) for sx_, h in ((-1, h_e - 18), (1, h_e - 18), (1, h_e - 45), (-1, h_e - 45))] for y in (ny1 - 30, ny1 - 3)])

    # panel detail on the face: two long hexagon plates (the kit's engraved hexes)
    for yc, hl in ((120, 46), (330, 56)):
        hw = 0.3 * tw(yc)
        plate([(JU_CX, yc - hl), (JU_CX + hw, yc - hl + 16), (JU_CX + hw, yc + hl - 16), (JU_CX, yc + hl), (JU_CX - hw, yc + hl - 16), (JU_CX - hw, yc - hl + 16)],
              "casl", 0.5 * td(yc) - 4, 0.5 * td(yc) + 5)


# the spare magazines (the Developer 2026-11-09: "not solid from the side profile, it's actually where spare mags are stored, they go in and under the top piece section"): three hexagons in the side opening, fanned, tucked under the top piece
MAGS = [(-0.92, 0.22, 0.28), (-0.06, 0.26, 0.0), (0.8, 0.22, -0.28)]  # (f, y, lean)


def mags():
    for fc, yc, lean in MAGS:
        c, s_ = math.cos(lean), math.sin(lean)
        hex_ = [(0.0, 0.72), (0.38, 0.42), (0.38, -0.42), (0.0, -0.72), (-0.38, -0.42), (-0.38, 0.42)]
        emit("gird", "tongue2", [[Gd(x, yc + (b * c - a * s_) * k, fc + (a * c + b * s_) * k) for a, b in hex_] for x, k in ((2.68, 1.0), (3.04, 1.0), (3.12, 0.84))])
        emit("gird", "casd", [[Gd(x, yc + (b * c - a * s_) * 0.58, fc + (a * c + b * s_) * 0.58) for a, b in hex_] for x in (3.1, 3.14)])


# the codpiece (the Developer 2026-11-09: "it points down towards the tips of the feet, and tapers at the end", "trace the codpiece from the reference, it's got a distinct profile"). One straight run aimed at the toe tips.
# Traced from the kit's front (art-inbox/lore-skeleton/mls5_02.jpg) and the Type-89 sheet: broad shoulders ending in downward points, a step in to a narrower blade, a curved shield window at the top with a raised rim,
# a seam on from its point to the tip with two dots; from the side, thick above with a ledge behind the shoulders, a thin blade below. Along its own axis: v from the top, w out of its front. (v, half width, front, back, how far the outer corners drop)
COD_TOP = (1.0, 1.22)  # (y, f) from the hip joint
COD_AIM = (-11.4, 3.6)  # the toe tips, between the feet
# (the Developer 2026-11-09: "it has a swept curve coming up to the flat recessed U shape at the top": the face sweeps up to a raised lip, the U a real flat floor let in behind it, open at the top.)
# (v, half width, face, back, corner drop, half width of the U, the U's floor)
# (the Developer 2026-11-09, paint-over art-inbox/kagerou/codpiece.png, read at the same camera: the side profile below, the back sweeping forward then cutting across to a point low and in front.) Columns: v, half width, front, back, drop, half width of the U, the U's floor.
# the side profile read off the Developer's lines (2026-11-10): red the front edge, yellow the underside, orange the ridge down the flank, with the flat on the flank closing to a point where the ridge's two upper lines meet. The top and tip stay where the Meshy trace put them.
# Rebuilt off the Meshy's own cross-sections (the Developer 2026-11-10: "still not close, check this trace"; LOOKATME's mesh sliced at each height, read back through the hip transforms below): a pentagon, a shallow roof to a crest down the centre, a shoulder, a side wall, a flat back. Above the V the panel inside the seam sits on its own flatter plane, the seam a real step. One ring per height: centre crest, panel edge, lip, kink, shoulder, rear corner, each (x, v, w).
COD_RINGS_SOFT = [[(0.0, 0.141, -0.762), (0.413, 0.165, -0.923), (0.467, 0.147, -0.805), (0.695, 0.238, -1.407), (1.043, 0.273, -1.643), (1.043, 0.307, -1.869)], [(0.0, 0.212, -0.704), (0.398, 0.235, -0.855), (0.453, 0.218, -0.744), (0.72, 0.31, -1.353), (1.063, 0.342, -1.57), (1.064, 0.38, -1.825)], [(0.0, 0.295, -0.635), (0.378, 0.316, -0.773), (0.434, 0.3, -0.668), (0.744, 0.392, -1.28), (1.072, 0.42, -1.465), (1.075, 0.463, -1.752)], [(0.0, 0.398, -0.549), (0.347, 0.416, -0.668), (0.403, 0.401, -0.567), (0.762, 0.492, -1.178), (1.066, 0.514, -1.319), (1.069, 0.562, -1.641)], [(0.0, 0.527, -0.437), (0.296, 0.541, -0.531), (0.348, 0.527, -0.433), (0.767, 0.618, -1.044), (1.048, 0.634, -1.149), (1.046, 0.688, -1.506)], [(0.0, 0.683, -0.292), (0.218, 0.692, -0.354), (0.262, 0.68, -0.27), (0.751, 0.771, -0.876), (1.025, 0.786, -0.98), (1.016, 0.845, -1.366)], [(0.0, 0.858, -0.125), (0.127, 0.863, -0.156), (0.158, 0.854, -0.099), (0.705, 0.941, -0.68), (0.998, 0.964, -0.832), (0.987, 1.024, -1.227)], [(0.0, 1.048, 0.037), (0.056, 1.049, 0.026), (0.073, 1.045, 0.053), (0.635, 1.125, -0.482), (0.962, 1.16, -0.711), (0.944, 1.217, -1.09)], [(0.0, 1.249, 0.174), (0.02, 1.25, 0.17), (0.029, 1.249, 0.177), (0.56, 1.322, -0.312), (0.902, 1.365, -0.598), (0.869, 1.419, -0.957)], [(0.0, 1.448, 0.283), (0.01, 1.449, 0.28), (0.015, 1.449, 0.279), (0.492, 1.516, -0.167), (0.816, 1.56, -0.461), (0.767, 1.616, -0.835)], [(0.0, 1.624, 0.368), (0.009, 1.624, 0.366), (0.013, 1.624, 0.363), (0.435, 1.683, -0.031), (0.725, 1.723, -0.296), (0.676, 1.789, -0.731)], [(0.0, 1.773, 0.438), (0.009, 1.774, 0.436), (0.013, 1.774, 0.434), (0.393, 1.825, 0.098), (0.656, 1.859, -0.129), (0.617, 1.936, -0.642)], [(0.0, 1.923, 0.507), (0.009, 1.923, 0.505), (0.013, 1.924, 0.503), (0.366, 1.967, 0.215), (0.61, 1.996, 0.02), (0.582, 2.082, -0.554)], [(0.0, 2.095, 0.583), (0.009, 2.095, 0.581), (0.013, 2.096, 0.579), (0.345, 2.135, 0.32), (0.576, 2.161, 0.145), (0.557, 2.249, -0.444)], [(0.0, 2.291, 0.662), (0.009, 2.291, 0.66), (0.013, 2.292, 0.658), (0.325, 2.328, 0.414), (0.542, 2.353, 0.248), (0.528, 2.433, -0.287)], [(0.0, 2.498, 0.735), (0.009, 2.498, 0.733), (0.013, 2.499, 0.731), (0.3, 2.533, 0.501), (0.5, 2.556, 0.345), (0.481, 2.62, -0.075)], [(0.0, 2.707, 0.795), (0.009, 2.707, 0.793), (0.013, 2.707, 0.791), (0.262, 2.738, 0.591), (0.437, 2.758, 0.454), (0.407, 2.801, 0.169)], [(0.0, 2.908, 0.84), (0.009, 2.908, 0.838), (0.013, 2.908, 0.836), (0.207, 2.931, 0.683), (0.344, 2.947, 0.577), (0.311, 2.973, 0.406)], [(0.0, 3.087, 0.873), (0.009, 3.087, 0.871), (0.013, 3.087, 0.869), (0.14, 3.102, 0.77), (0.233, 3.112, 0.701), (0.213, 3.126, 0.608)], [(0.0, 3.242, 0.901), (0.009, 3.242, 0.898), (0.013, 3.243, 0.896), (0.072, 3.25, 0.849), (0.12, 3.255, 0.815), (0.12, 3.26, 0.782)], [(0.0, 3.331, 0.892), (0.0, 3.331, 0.892), (0.0, 3.331, 0.892), (0.0, 3.331, 0.892), (0.0, 3.331, 0.892), (0.0, 3.331, 0.892)]]  # eased down its length, so the smooth shading runs clean
COD_RINGS_CRISP = [[(0.0, 0.141, -0.762), (0.413, 0.165, -0.923), (0.467, 0.147, -0.805), (0.695, 0.238, -1.407), (1.043, 0.273, -1.643), (1.043, 0.307, -1.869)], [(0.0, 0.19, -0.722), (0.402, 0.214, -0.883), (0.456, 0.196, -0.765), (0.717, 0.287, -1.367), (1.065, 0.322, -1.603), (1.065, 0.361, -1.861)], [(0.0, 0.288, -0.641), (0.391, 0.309, -0.781), (0.445, 0.294, -0.684), (0.75, 0.389, -1.318), (1.097, 0.42, -1.522), (1.097, 0.46, -1.791)], [(0.0, 0.385, -0.561), (0.348, 0.403, -0.679), (0.413, 0.389, -0.582), (0.771, 0.479, -1.184), (1.076, 0.5, -1.324), (1.086, 0.551, -1.667)], [(0.0, 0.483, -0.48), (0.326, 0.499, -0.588), (0.38, 0.483, -0.48), (0.782, 0.573, -1.082), (1.043, 0.583, -1.146), (1.054, 0.635, -1.49)], [(0.0, 0.679, -0.319), (0.261, 0.688, -0.384), (0.304, 0.674, -0.287), (0.76, 0.764, -0.889), (1.032, 0.777, -0.974), (1.0, 0.837, -1.372)], [(0.0, 0.868, -0.115), (0.087, 0.869, -0.126), (0.13, 0.858, -0.05), (0.782, 0.961, -0.738), (1.0, 0.969, -0.792), (0.989, 1.034, -1.222)], [(0.0, 1.005, 0.07), (0.009, 1.005, 0.068), (0.013, 1.005, 0.066), (0.58, 1.072, -0.381), (0.967, 1.118, -0.682), (0.967, 1.179, -1.09)], [(0.0, 1.26, 0.197), (0.009, 1.261, 0.195), (0.013, 1.261, 0.192), (0.574, 1.336, -0.306), (0.956, 1.386, -0.641), (0.956, 1.433, -0.953)], [(0.0, 1.466, 0.293), (0.009, 1.466, 0.291), (0.013, 1.466, 0.289), (0.495, 1.539, -0.197), (0.826, 1.588, -0.523), (0.706, 1.632, -0.813)], [(0.0, 1.671, 0.39), (0.009, 1.671, 0.388), (0.013, 1.672, 0.386), (0.404, 1.729, 0.003), (0.674, 1.768, -0.255), (0.641, 1.837, -0.717)], [(0.0, 1.773, 0.438), (0.009, 1.774, 0.436), (0.013, 1.774, 0.434), (0.385, 1.824, 0.103), (0.641, 1.857, -0.12), (0.608, 1.935, -0.636)], [(0.0, 1.876, 0.487), (0.009, 1.876, 0.485), (0.013, 1.877, 0.483), (0.365, 1.918, 0.21), (0.608, 1.945, 0.025), (0.576, 2.034, -0.566)], [(0.0, 2.081, 0.584), (0.009, 2.082, 0.581), (0.013, 2.082, 0.579), (0.345, 2.117, 0.345), (0.576, 2.141, 0.186), (0.554, 2.243, -0.491)], [(0.0, 2.288, 0.669), (0.009, 2.288, 0.667), (0.013, 2.289, 0.665), (0.326, 2.326, 0.418), (0.543, 2.351, 0.25), (0.543, 2.438, -0.33)], [(0.0, 2.497, 0.745), (0.009, 2.497, 0.743), (0.013, 2.497, 0.74), (0.306, 2.534, 0.493), (0.511, 2.559, 0.326), (0.511, 2.629, -0.136)], [(0.0, 2.707, 0.809), (0.009, 2.707, 0.807), (0.013, 2.707, 0.805), (0.287, 2.74, 0.584), (0.478, 2.763, 0.433), (0.435, 2.797, 0.208)], [(0.0, 2.92, 0.852), (0.009, 2.92, 0.85), (0.013, 2.92, 0.848), (0.222, 2.945, 0.685), (0.369, 2.962, 0.573), (0.304, 2.983, 0.433)], [(0.0, 3.136, 0.874), (0.009, 3.137, 0.872), (0.013, 3.137, 0.869), (0.124, 3.149, 0.79), (0.206, 3.157, 0.734), (0.196, 3.17, 0.648)], [(0.0, 3.242, 0.901), (0.009, 3.242, 0.898), (0.013, 3.243, 0.896), (0.072, 3.25, 0.849), (0.12, 3.255, 0.815), (0.12, 3.26, 0.782)], [(0.0, 3.331, 0.892), (0.0, 3.331, 0.892), (0.0, 3.331, 0.892), (0.0, 3.331, 0.892), (0.0, 3.331, 0.892), (0.0, 3.331, 0.892)]]  # as measured: the V short and sharp, the pinch clear, the surface blotchier
COD_CROWN = [[(0.179, 0.138, -0.818), (0.179, 0.016, -0.957), (0.179, 0.028, -1.109), (0.179, 0.092, -1.242), (0.179, -0.013, -1.423), (0.179, -0.117, -1.603), (0.179, 0.291, -1.542), (0.179, 0.181, -0.811)], [(0.38, 0.189, -0.865), (0.38, 0.106, -0.965), (0.38, 0.079, -1.079), (0.38, 0.157, -1.232), (0.38, 0.084, -1.408), (0.38, -0.042, -1.592), (0.38, 0.334, -1.535), (0.38, 0.232, -0.858)], [(0.5, 0.1, -0.856), (0.5, 0.073, -0.97), (0.5, 0.132, -1.071), (0.5, 0.21, -1.224), (0.5, 0.17, -1.395), (0.5, 0.033, -1.58), (0.5, 0.302, -1.54), (0.5, 0.197, -0.842)], [(0.543, 0.128, -0.896), (0.543, 0.123, -1.007), (0.543, 0.168, -1.088), (0.543, 0.21, -1.224), (0.543, 0.149, -1.398), (0.543, 0.012, -1.584), (0.543, 0.302, -1.54), (0.543, 0.203, -0.885)]]  # half the block, cut across x, off the Meshy's height map: the back edge highest at the middle (the Developer 2026-11-10, "a rising taper towards the middle")
COD_BRIDGE = [[(-0.179, 0.305, -1.199), (-0.179, 0.14, -1.268), (-0.179, 0.102, -1.383), (-0.179, 0.072, -1.476), (-0.179, 0.108, -1.569), (-0.179, 0.398, -1.526), (-0.179, 0.348, -1.193)], [(0.179, 0.305, -1.199), (0.179, 0.14, -1.268), (0.179, 0.102, -1.383), (0.179, 0.072, -1.476), (0.179, 0.108, -1.569), (0.179, 0.398, -1.526), (0.179, 0.348, -1.193)]]  # the back wall of the square notch, between the prongs
COD_BAND = [[(0.511, 0.349, -1.127), (0.511, 0.141, -1.202), (0.511, -0.02, -1.566), (0.511, 0.002, -1.64), (0.511, 0.46, -1.571), (0.511, 0.392, -1.12)], [(1.032, 0.635, -1.27), (1.032, 0.426, -1.346), (1.032, 0.295, -1.64), (1.032, 0.317, -1.714), (1.032, 0.736, -1.651), (1.032, 0.678, -1.264)]]  # the band from the block out to the shoulder, one straight taper falling as it goes
COD_COCCYX = [[[(-0.543, -0.057, -2.006), (-0.543, 0.024, -2.543), (-0.467, 0.051, -2.726), (-0.348, 0.069, -2.844), (0.348, 0.069, -2.844), (0.467, 0.051, -2.726), (0.543, 0.024, -2.543), (0.543, -0.057, -2.006)], [(-0.543, 0.459, -1.929), (-0.543, 0.58, -2.734), (-0.467, 0.617, -2.981), (-0.348, 0.623, -3.024), (0.348, 0.623, -3.024), (0.467, 0.617, -2.981), (0.543, 0.58, -2.734), (0.543, 0.459, -1.929)], [(-0.63, 0.674, -1.896), (-0.63, 0.811, -2.81), (-0.543, 0.848, -3.057), (-0.369, 0.858, -3.121), (0.369, 0.858, -3.121), (0.543, 0.848, -3.057), (0.63, 0.811, -2.81), (0.63, 0.674, -1.896)], [(-0.804, 0.835, -1.872), (-0.804, 0.983, -2.861), (-0.652, 1.015, -3.075), (-0.391, 1.027, -3.151), (0.391, 1.027, -3.151), (0.652, 1.015, -3.075), (0.804, 0.983, -2.861), (0.804, 0.835, -1.872)], [(-0.891, 0.996, -1.848), (-0.891, 1.141, -2.815), (-0.717, 1.177, -3.051), (-0.413, 1.188, -3.126), (0.413, 1.188, -3.126), (0.717, 1.177, -3.051), (0.891, 1.141, -2.815), (0.891, 0.996, -1.848)], [(-0.76, 1.136, -1.827), (-0.76, 1.261, -2.665), (-0.608, 1.303, -2.944), (-0.369, 1.323, -3.073), (0.369, 1.323, -3.073), (0.608, 1.303, -2.944), (0.76, 1.261, -2.665), (0.76, 1.136, -1.827)], [(-0.435, 1.243, -1.811), (-0.435, 1.38, -2.724), (-0.326, 1.408, -2.907), (-0.196, 1.421, -2.993), (0.196, 1.421, -2.993), (0.326, 1.408, -2.907), (0.435, 1.38, -2.724), (0.435, 1.243, -1.811)], [(-0.217, 1.361, -1.793), (-0.217, 1.513, -2.803), (-0.174, 1.523, -2.868), (-0.109, 1.527, -2.9), (0.109, 1.527, -2.9), (0.174, 1.523, -2.868), (0.217, 1.513, -2.803), (0.217, 1.361, -1.793)]], [[(-0.467, 1.426, -1.564), (-0.467, 1.539, -2.316), (-0.326, 1.606, -2.767), (0.326, 1.606, -2.767), (0.467, 1.539, -2.316), (0.467, 1.426, -1.564)], [(-0.467, 1.662, -1.528), (-0.467, 1.767, -2.227), (-0.326, 1.831, -2.656), (0.326, 1.831, -2.656), (0.467, 1.767, -2.227), (0.467, 1.662, -1.528)], [(-0.467, 1.823, -1.504), (-0.467, 1.917, -2.127), (-0.304, 1.944, -2.31), (0.304, 1.944, -2.31), (0.467, 1.917, -2.127), (0.467, 1.823, -1.504)]]]  # the coccyx on the back of the hips (the Developer 2026-11-10), off the Meshy measured from behind, kept in its place relative to the hip: the plate, the two lobes, the neck, the block
COD_STYLE = "soft"  # the Developer 2026-11-10: soft for now, "crisp" to switch back
COD_RINGS = COD_RINGS_CRISP if COD_STYLE == "crisp" else COD_RINGS_SOFT


def centre_tongue():
    dy, df = COD_AIM[0] - COD_TOP[0], COD_AIM[1] - COD_TOP[1]
    m = math.hypot(dy, df)
    dy, df = dy / m, df / m

    def C(x, v, w):
        return Vector((x, HIP.y + COD_TOP[0] + dy * v + df * w, HIP.z - (COD_TOP[1] + df * v - dy * w)))

    def strip(idx, ref, sd=1):
        """One face of the plate down its length, its own vertices so its edges stay crisp under smooth shading; wound outward by ref (x, w)."""
        vs, fs = MESH.setdefault(("hips", "cas"), ([], []))
        R_ = C(ref[0], 0.0, ref[1]) - C(0.0, 0.0, 0.0)
        b0, n = len(vs), len(idx)
        for ring in COD_RINGS:
            for i in idx:
                x, v, w = ring[i]
                vs.append(C(x * sd, v, w))
        for r in range(len(COD_RINGS) - 1):
            for j in range(n - 1):
                a = b0 + r * n + j
                f = (a, a + 1, a + 1 + n, a + n)
                d0, d1 = vs[f[1]] - vs[f[0]], vs[f[3]] - vs[f[0]]
                if d0.cross(d1).length < 1e-9:
                    d0, d1 = vs[f[2]] - vs[f[1]], vs[f[3]] - vs[f[1]]
                fs.append(f if d0.cross(d1).dot(R_) > 0 else tuple(reversed(f)))

    for sd in (-1, 1):
        strip([0, 1], (0.0, 1.0), sd)      # the panel inside the seam, or the crest below it
        strip([1, 2], (0.0, 1.0), sd)      # the seam's step
        strip([2, 3], (0.0, 1.0), sd)      # the roof, lip to kink
        strip([3, 4], (0.0, 1.0), sd)      # the shelf out to the shoulder
        strip([4, 5], (float(sd), 0.0), sd)  # the side wall
    # the flat back, corner to corner
    vs, fs = MESH.setdefault(("hips", "cas"), ([], []))
    R_ = C(0.0, 0.0, -1.0) - C(0.0, 0.0, 0.0)
    b0 = len(vs)
    for ring in COD_RINGS:
        x, v, w = ring[5]
        vs.extend([C(x, v, w), C(-x, v, w)])
    for r in range(len(COD_RINGS) - 2):
        a = b0 + r * 2
        f = (a, a + 1, a + 3, a + 2)
        n_ = (vs[f[1]] - vs[f[0]]).cross(vs[f[3]] - vs[f[0]])
        fs.append(f if n_.dot(R_) > 0 else tuple(reversed(f)))
    # the top, flat: the ledge stepping back to the body, and the floor of the notch
    t = COD_RINGS[0]
    emit("hips", "casn", [[C(x, v, w) for x, v, w in t] + [C(-x, v, w) for x, v, w in reversed(t[1:])]])
    for sd in (-1, 1):
        emit("hips", "casn", [[C(q[0] * sd, q[1], q[2]) for q in r] for r in COD_CROWN])
    emit("hips", "casn", [[C(*q) for q in r] for r in COD_BRIDGE])
    for sd in (-1, 1):
        emit("hips", "casn", [[C(q[0] * sd, q[1], q[2]) for q in r] for r in COD_BAND])
    for piece in COD_COCCYX:  # hard-surface, flat faceted (the Developer 2026-11-10: "mushy and melted")
        emit("hips", "casn", [[C(*q) for q in r] for r in piece])


# ---- the calf and shin, one piece (the Developer 2026-11-09, red outline drawn on the Meshy front and side: "red is the shin and calf, green is the kneecap plate"; the plate comes later).
# The red line read off in the leg's frame, v down from the knee: forward, back, outboard, inboard.
LEG_F = [(-1.15, 0.7), (1.17, 0.9), (3.66, 0.67)]
LEG_R = [(-1.17, 0.82), (-0.5, 1.16), (0.19, 1.35), (1.0, 1.02), (1.97, 0.71), (3.3, 0.67)]
LEG_O = [(-1.15, 1.18), (-0.14, 1.32), (0.65, 0.91), (3.4, 0.62)]
LEG_I = [(-1.15, 0.78), (0.29, 1.34), (1.43, 0.75), (3.2, 0.68)]
LEG_V = [-1.15, -0.8, -0.4, -0.14, 0.19, 0.45, 0.8, 1.2, 1.7, 2.3, 3.0, 3.5]


def knee_shell():
    n, ex = 16, 2.0 / 2.5  # a little squarer than an ellipse

    def ring(v, k=1.0, slant=0.0):
        out = []
        for j in range(n):
            th = 2 * math.pi * j / n
            sn, cs = math.sin(th), math.cos(th)
            A = interp(LEG_O if sn >= 0 else LEG_I, v)
            B = interp(LEG_F if cs >= 0 else LEG_R, v)
            a = k * A * math.copysign(abs(sn) ** ex, sn)
            b = k * B * math.copysign(abs(cs) ** ex, cs)
            out.append(Sh(a, v + slant * cs + 0.0, b))
        return out

    last = len(LEG_V) - 1
    # (the Developer 2026-11-10: "the whole shin casing moves weirdly"): the shell ran 1.15 up past the knee, so a bent knee swung that top out of the leg. Cut at the knee: the top stays with the thigh and the guard; the calf starts in a rounded cap round the joint.
    CUT = -0.14
    top = [v for v in LEG_V if v < CUT]
    emit("kneeg", "casn", [ring(LEG_V[0], 0.3)] + [ring(v) for v in top] + [ring(CUT), ring(CUT, 0.3)])
    below = [v for v in LEG_V if v > CUT]
    emit("shin", "casn", [ring(-0.62, 0.3), ring(-0.55, 0.62), ring(-0.36, 0.86), ring(CUT, 0.97)] + [ring(v, 1.0, 0.16 if v == LEG_V[last] else 0.0) for v in below])


# ---- the kneecap guard (the Developer 2026-11-09: "it needs to wrap around the whole kneecap, like a sports protector"; "from the top its cross section is a solid U shape that is narrower at the top and tapers gradually down before becoming the kneecap guard section"; "it should be one solid block").
# One solid piece with one rounded U section from end to end, widths and depths off the green line: (v, centre outboard, half width, front, back). Above the knee it leans out at 75 degrees.
# The kneecap and the long piece rising from it (the Developer 2026-11-10: "isolate into a kneecap section and then an upward section", their red line on the Meshy), measured off the Meshy along the leg.
# (v, half width, front, back)
KNEE_GUARD = [(-3.25, 0.42, 2.5, 2.0), (-2.9, 0.48, 2.52, 1.82), (-2.6, 0.54, 2.5, 1.62), (-2.2, 0.6, 2.44, 1.42), (-1.8, 0.63, 2.33, 1.27), (-1.4, 0.65, 2.17, 1.1), (-1.0, 0.67, 2.03, 0.85), (-0.7, 0.67, 1.97, 0.72), (-0.4, 0.66, 1.87, 0.66), (-0.1, 0.6, 1.8, 0.6), (0.2, 0.5, 1.7, 0.56), (0.5, 0.46, 1.46, 0.6), (0.75, 0.36, 1.1, 0.57), (0.95, 0.22, 0.88, 0.5), (1.1, 0.1, 0.72, 0.5), (1.22, 0.02, 0.62, 0.5)]  # sleeker than the Meshy, the kneecap most of all (the Developer 2026-11-10: "too chunky")
GUARD_S = (-1.0, -0.85, -0.5, 0.0, 0.5, 0.85, 1.0)
# the seam along the red line: high across the middle, down to a point each side, up again round the edge (|across|, v)
GUARD_SEAM = [(0.0, -0.53), (0.35, -0.53), (0.7, 0.03), (1.0, -0.7)]


def kneecap_guard():
    table = lambda i, v: interp([(q[0], q[i]) for q in KNEE_GUARD], v)

    def point(s_, v, proud=0.0, lift=0.0):
        hw, f, re = table(1, v) + proud, table(2, v) + proud, table(3, v)
        drop = min(0.42, 0.35 * (f - re))
        fall = interp([(0.0, 0.0), (0.5, 0.12), (0.85, 0.42), (1.0, 1.0)], abs(s_)) * drop  # a harder break down each side
        return Sh(s_ * hw, v, f - fall + lift)

    def rib(s0, ds, stations, h):
        """A thin raised strip lying on the face."""
        emit("kneeg", "casn", [[point(s0 - ds, v, 0.0, -0.02), point(s0 + ds, v, 0.0, -0.02), point(s0 + ds, v, 0.0, h), point(s0 - ds, v, 0.0, h)] for v in stations])

    def ring(v, proud=0.0, line=None):
        """Across the front, then the flat back. line: a v for each point across."""
        vs_ = [line(s_) if line else v for s_ in GUARD_S]
        pts = [point(s_, q, proud) for s_, q in zip(GUARD_S, vs_)]
        for s_, sign in ((1.0, 1.0), (-1.0, -1.0)):
            q = vs_[-1] if sign > 0 else vs_[0]
            pts.append(Sh(sign * 0.92 * (table(1, q) + proud), q, table(3, q)))
        return pts

    def top_cap():
        """The top end cut on one flat slope, the back highest: a D."""
        V0, V1 = -2.85, -3.25
        f, re = table(2, V0), table(3, V1)
        pts = []
        for s_ in GUARD_S:
            p_ = point(s_, V0)
            b_ = (p_ - KNEE).dot(_w)
            pts.append(p_ + _d * ((f - b_) / (f - re) * (V1 - V0)))
        hw = table(1, V1)
        pts.append(Sh(0.92 * hw, V1, re))
        pts.append(Sh(-0.92 * hw, V1, re))
        return pts

    seam = lambda s_: interp(GUARD_SEAM, abs(s_))
    up = [top_cap()] + [ring(q[0]) for q in KNEE_GUARD if -2.7 <= q[0] <= -1.0] + [ring(0.0, line=seam)]
    emit("kneeg", "casn", up)
    cap = [ring(0.0, proud=0.035, line=seam)] + [ring(q[0], proud=0.035) for q in KNEE_GUARD if q[0] >= 0.2]
    emit("kneeg", "casn", cap)
    # the ridges down each edge of the column, the two raised lines above the kneecap, each side
    for sd in (-1, 1):
        rib(sd * 0.93, 0.05, (-2.75, -2.2, -1.4, -0.95), 0.035)
        for s0 in (0.38, 0.58):
            rib(sd * s0, 0.035, (-1.4, -1.05, -0.8), 0.03)


# The flat wrap (the Developer 2026-11-10: "much flatter, but making it wrap around the whole front of the knee and sides of knee"): one thin plate hugging the knee, front and both sides. KNEE_STYLE switches back to the two-piece guard.
KNEE_STYLE = "guard"  # the wrap shelved as "knee variant (ours)" (the Developer 2026-11-10); "wrap" brings it back
WRAP_TH = (-118, -105, -90, -70, -50, -30, -15, 0, 15, 30, 50, 70, 90, 105, 118)
WRAP_TOP = [(0, -1.6), (20, -1.5), (40, -1.25), (90, -1.05), (118, -0.55)]
WRAP_BOT = [(0, 1.45), (25, 1.2), (45, 0.85), (90, 0.6), (118, 0.3)]
WRAP_F = [(-1.6, 0.9), (-1.1, 1.0), (-0.3, 1.09), (0.3, 1.12), (0.9, 0.99), (1.45, 0.86)]  # the front of the plate: on the thigh at the top, on the shin at the bottom (the Developer 2026-11-10: "a bit taller and meld the top and bottom in")


# the prow on the front of the plate (the Developer 2026-11-10, their red shape on the side view): how far it stands out down the leg, and how far round the knee it carries
# the whole front of the plate rises (the Developer 2026-11-10: their red shape was the side profile of the full width): (row, how far out)
WRAP_PROW = [(-1.42, 0.95), (-1.2, 0.85), (-0.45, 0.42), (0.35, 0.03), (0.9, 0.015), (1.45, 0.01)]  # down to the plate's bottom edge, so there is no crease across it
# across the knee: (angle round from the front, share of the rise)
WRAP_PROW_ACROSS = [(-82, 0.0), (-58, 0.82), (-28, 0.97), (0, 1.0), (28, 0.97), (58, 0.82), (82, 0.0)]
# the pillar rising from the hood (the Developer 2026-11-10: "a bit like the lore reference ... not too super thick and chunky"): (v, half width, front, back)
WRAP_PILLAR = [(-3.0, 0.42, 2.0, 1.82), (-2.7, 0.46, 2.06, 1.72), (-2.1, 0.52, 2.03, 1.5), (-1.55, 0.68, 1.94, 1.25)]  # top to bottom, the widening at the end running out into the hood
WRAP_ROWS = (-1.6, -1.2, -0.6, 0.0, 0.35, 0.9, 1.45)  # placed so a row falls on the prow's peak and its foot


def kneecap_wrap():
    ex = 2.0 / 2.5

    def pt(deg, v, t, under):
        a_ = math.radians(deg)
        sn, cs = math.sin(a_), math.cos(a_)
        bulge = 0.015 + 0.075 * math.sin(math.pi * t)  # flush at its top and bottom edges
        A = interp(LEG_O if sn >= 0 else LEG_I, v) + bulge - under
        B = (interp(WRAP_F, v) - under) if cs >= 0 else (interp(LEG_R, v) + bulge - under)
        crest = 0.05 * max(0.0, 1.0 - abs(deg) / 30.0) * math.sin(math.pi * t)
        return Sh(A * math.copysign(abs(sn) ** ex, sn), v, (B + crest) * math.copysign(abs(cs) ** ex, cs))

    rings = []
    for deg in WRAP_TH:
        v0, v1 = interp(WRAP_TOP, abs(deg)), interp(WRAP_BOT, abs(deg))
        row = [(v0 + (v1 - v0) * (c - WRAP_ROWS[0]) / (WRAP_ROWS[-1] - WRAP_ROWS[0]), (c - WRAP_ROWS[0]) / (WRAP_ROWS[-1] - WRAP_ROWS[0])) for c in WRAP_ROWS]
        rings.append([pt(deg, v, t, 0.0) for v, t in row] + [pt(deg, v, t, 0.07) for v, t in reversed(row)])
    emit("kneeg", "casn", rings)
    # the pillar and the hood: one continuous surface, top of the pillar to the bottom edge of the plate (the Developer 2026-11-10: "blend all the pieces together")
    ACROSS = (-1.0, -0.72, -0.36, 0.0, 0.36, 0.72, 1.0)
    FALL = {0.0: 0.0, 0.36: 0.03, 0.72: 0.1, 1.0: 0.2}
    pr = []
    for i, (v, hw, f, re) in enumerate(WRAP_PILLAR):
        dv = 0.1 if i == 0 else 0.0
        pr.append([Sh(a_ * hw, v + dv, f - FALL[abs(a_)]) for a_ in ACROSS] + [Sh(0.75 * hw, v - dv, re), Sh(-0.75 * hw, v - dv, re)])
    c0, c1 = WRAP_ROWS[0], WRAP_ROWS[-1]
    for c, out in WRAP_PROW:
        t = (c - c0) / (c1 - c0)
        front, back = [], []
        for deg, share in WRAP_PROW_ACROSS:
            v = interp(WRAP_TOP, abs(deg)) + (interp(WRAP_BOT, abs(deg)) - interp(WRAP_TOP, abs(deg))) * t
            front.append(pt(deg, v, t, 0.05) if abs(deg) == 82 else pt(deg, v, t, 0.0) + _w * (out * share))  # the edges sunk, so it meets the plate on a clean line
            if abs(deg) == 82:
                back.append(pt(deg, v, t, 0.3))
        pr.append(front + [back[1], back[0]])
    emit("kneeg", "casn", pr)


# ---- the head (the Developer 2026-11-10): flat-faceted, its sizes read off the Meshy's sections. Written in the Meshy's own numbers (across, forward as negative, height), moved onto our neck by HM.
def HM(x, ym, z):
    st = K["stand"]
    c, s_ = math.cos(math.radians(st["deg"])), math.sin(math.radians(st["deg"]))
    dy, dz = z * 11.0 - st["y"], (ym - 0.042 + 0.346) * 11.0 - st["z"]
    return Vector((x * 11.0, st["y"] + dy * c - dz * s_, st["z"] + dy * s_ + dz * c))


# the helmet and face, top to bottom: half a section from the front centre round to the back centre
HEAD_CORE = [(1.583, [(0.0, -0.33), (0.007, -0.325), (0.01, -0.31), (0.007, -0.295), (0.0, -0.29)]),
             (1.57, [(0.0, -0.352), (0.018, -0.335), (0.021, -0.312), (0.018, -0.29), (0.0, -0.278)]),
             (1.55, [(0.0, -0.383), (0.026, -0.365), (0.036, -0.32), (0.034, -0.28), (0.0, -0.265)]),
             (1.53, [(0.0, -0.395), (0.028, -0.38), (0.04, -0.335), (0.048, -0.29), (0.0, -0.25)]),
             (1.51, [(0.0, -0.4), (0.03, -0.385), (0.043, -0.34), (0.05, -0.29), (0.0, -0.255)]),
             (1.495, [(0.0, -0.4), (0.028, -0.39), (0.04, -0.345), (0.042, -0.29), (0.0, -0.253)]),
             (1.478, [(0.0, -0.388), (0.02, -0.365), (0.036, -0.335), (0.034, -0.29), (0.0, -0.24)]),
             (1.46, [(0.0, -0.385), (0.014, -0.37), (0.03, -0.35), (0.02, -0.29), (0.0, -0.235)]),
             (1.445, [(0.0, -0.37), (0.012, -0.36), (0.022, -0.345), (0.02, -0.29), (0.0, -0.235)])]
# the spike under the face
HEAD_MUZZLE = [(1.462, [(0.0, -0.387), (0.02, -0.368), (0.02, -0.345), (0.0, -0.335)]), (1.44, [(0.0, -0.39), (0.02, -0.368), (0.018, -0.35), (0.0, -0.345)]),
               (1.42, [(0.0, -0.395), (0.012, -0.38), (0.01, -0.37), (0.0, -0.365)]), (1.397, [(0.0, -0.402), (0.002, -0.4), (0.002, -0.398), (0.0, -0.396)])]
# the hood lobes behind each side
HEAD_HOOD = [(1.56, [(0.034, -0.27), (0.05, -0.272), (0.052, -0.215), (0.045, -0.212), (0.034, -0.225)]), (1.53, [(0.03, -0.285), (0.072, -0.3), (0.076, -0.215), (0.05, -0.19), (0.022, -0.225)]),
             (1.51, [(0.03, -0.325), (0.078, -0.335), (0.08, -0.21), (0.05, -0.187), (0.02, -0.225)]), (1.498, [(0.035, -0.33), (0.07, -0.335), (0.08, -0.245), (0.058, -0.232), (0.035, -0.255)])]


def head_casing():
    def whole(z, half):
        return [HM(x, y, z) for x, y in half] + [HM(-x, y, z) for x, y in reversed(half[1:-1])]

    emit("head", "casn", [whole(z, h) for z, h in HEAD_CORE])
    emit("head", "casn", [whole(z, h) for z, h in HEAD_MUZZLE])
    for sd in (-1, 1):
        emit("head", "casn", [[HM(sd * x, y, z) for x, y in h] for z, h in HEAD_HOOD])
        oct_ = [(math.cos(math.radians(22.5 + 45.0 * i)), math.sin(math.radians(22.5 + 45.0 * i))) for i in range(8)]
        cx, cz = sd * 0.072, 1.505
        emit("head", "casn", [[HM(cx + r * a, y, cz + r * b_) for a, b_ in oct_] for r, y in ((0.022, -0.318), (0.022, -0.342), (0.015, -0.342), (0.015, -0.336))])
        emit("head", "intake", [[HM(cx + 0.016 * a, y, cz + 0.016 * b_) for a, b_ in oct_] for y in (-0.33, -0.337)])
    # the dark V across the face
    v_ = [(-0.026, -0.39, 1.527), (0.0, -0.403, 1.512), (0.026, -0.39, 1.527), (0.026, -0.388, 1.51), (0.0, -0.402, 1.497), (-0.026, -0.388, 1.51)]
    emit("head", "intake", [[HM(x, y + o, z) for x, y, z in v_] for o in (0.012, 0.0)])


# ---- the waist (the Developer 2026-11-10: "start again, remove what youve done, id sort the waist first, go up to where the pilot sarcophagus starts as its quite simple"). A straight column, then a flare out to the tray the sarcophagus sits on. Widths off the kit head on, forward and back off the Meshy's centre slab.
# (height, half width, forward, back)
WAIST = [(11.6, 0.57, 0.1, -1.0), (12.2, 0.57, 0.1, -1.53), (12.4, 0.57, 0.12, -1.42), (12.62, 0.6, 0.2, -1.5), (12.77, 0.85, 0.45, -1.72), (13.03, 0.97, 0.92, -1.84), (13.21, 1.0, 0.97, -1.87), (13.5, 1.05, 1.02, -1.87)]


# ---- the chest (the Developer 2026-11-10: a deep, angular, forward-projecting chest, a blunt faceted front with a raised central section, cut sharply in underneath over the recessed abdomen, the upper edge flat and sloping slightly down to the front). Widths off the kit head on, the centre line off the Meshy's slab.
# (height, half width, centre forward, half width of the raised centre, forward at the cheek seam, back)
# (the Developer 2026-11-10: "always try to match the general outline from meshy since its currently a bit chunky": the sections measured off LOOKATME, a narrow nose with the cheeks falling away sharply)
CHEST = [(13.25, 1.1, 0.9, 0.35, -0.1, -1.7), (13.4, 1.35, 1.47, 0.5, 0.1, -1.75), (13.6, 1.4, 1.66, 0.55, 0.05, -1.87), (13.8, 1.47, 1.73, 0.62, 0.15, -1.87), (14.0, 1.5, 1.78, 0.7, 0.15, -1.87), (14.2, 1.55, 1.78, 0.7, 0.2, -1.87), (14.4, 1.6, 1.66, 0.65, 0.28, -1.87), (14.55, 1.6, 1.4, 0.62, 0.36, -1.87), (14.8, 1.55, 1.01, 0.55, 0.38, -1.87), (15.0, 1.5, 0.68, 0.6, 0.45, -1.87), (15.2, 1.45, 0.53, 0.55, 0.35, -1.87), (15.4, 1.3, 0.5, 0.4, 0.2, -1.8)]
# The seam between the cheek and the outer plate, a shallow chevron (the Developer's orange lines on the kit head on): (height, half width)
CHEST_SEAM = [(13.31, 1.0), (14.09, 1.28), (14.82, 1.03)]
# The shoulder blocks either side of the neck: (forward, top), the sloped face holds the vents (the Developer 2026-11-10, their paint-over and side profile)
CHEST_BLOCK = [(0.2, 15.3), (-0.15, 15.55), (-0.42, 16.02), (-1.96, 16.08)]
# The back (the Developer 2026-11-10: "back needs totally redoing", the kit from behind): side panels tapering to the waist, a raised shield plate down the centre, an orange hex vent either side of it. The depth is their green line.
# (height, half width, rearmost, how far the front edge drops)
# (the Developer 2026-11-10: "try wide like meshy": the widths off LOOKATME from behind)
CHEST_BACK = [(13.02, 0.8, -1.75), (13.6, 1.1, -2.15), (14.2, 1.42, -2.42), (14.8, 1.72, -2.58), (15.4, 1.86, -2.55), (16.1, 1.25, -2.25, 0.2)]  # (the Developer 2026-11-10: rebuilt to the kit from behind, a straight taper from the shoulders to the waist)
BACK_LINE = [(13.02, -1.85), (14.8, -2.7), (16.17, -2.35)]
# The central block from behind, and the deep slot in it (the Developer 2026-11-10, LOOKATME: the rigged Meshy; its mount pylons left off for now). The two lists match point for point.
BACK_BLOCK = [(-0.45, 16.07), (0.45, 16.07), (0.7, 15.8), (0.62, 15.0), (0.28, 13.15), (-0.28, 13.15), (-0.62, 15.0), (-0.7, 15.8)]  # the raised spine, narrowing to the waist
BACK_SLOT = [(-0.26, 15.3), (0.26, 15.3), (0.33, 15.0), (0.42, 14.4), (0.42, 13.77), (-0.42, 13.77), (-0.42, 14.4), (-0.33, 15.0)]
BACK_HEX = [(-0.2, 0.14), (0.1, 0.15), (0.24, 0.0), (0.1, -0.15), (-0.2, -0.14), (-0.26, 0.0)]


def lerp_table(t, z):
    if z <= t[0][0]:
        return t[0][1]
    for (z0, v0), (z1, v1) in zip(t, t[1:]):
        if z <= z1:
            return v0 + (v1 - v0) * (z - z0) / (z1 - z0)
    return t[-1][1]


def chest_casing():
    cy = -0.45

    # (the Developer 2026-11-10: "flatten and recess then put them in"): the cheek flat over the height of the bracket, a channel cut into it down the seam
    SEAM_F = [(13.31, 0.05), (14.09, 0.17), (14.82, 0.38)]
    BR0, BR1 = 13.34, 14.79  # where the channel starts and stops
    DEEP = 0.55
    CUT = [(13.31, 13.34, 14.09, 14.79, 14.82)][0]
    CH = sorted(CHEST + [tuple([z] + [lerp_table([(q[0], q[i]) for q in CHEST], z) for i in range(1, 6)]) for z in CUT], key=lambda q: q[0])

    def cheek_at(z, hw, Fs):
        """(seam half width, forward at the seam, the cheek's slope out to the edge)"""
        hs = min(lerp_table(CHEST_SEAM, z), hw - 0.12)
        F_ = lerp_table(SEAM_F, z) if 13.31 <= z <= 14.82 else Fs
        return hs, F_, 0.5 / (hw - hs)

    def ring(z, hw, F, cf, Fs, B, k=1.0):
        hs, Fs, sl = cheek_at(z, hw, Fs)
        d = DEEP if BR0 <= z <= BR1 else 0.0
        x0, x1, x2 = hs + 0.02, min(hs + 0.2, hw - 0.06), min(hs + 0.22, hw - 0.03)
        Sf = lambda x: Fs - (x - hs) * sl
        Fl = (lambda x: Fs - DEEP) if d else Sf  # the channel floor faces straight forward, behind the outer lip, so side on the cheek hides it (the Developer 2026-11-10)
        half = [(cf, F), (cf + 0.04, F - 0.13), (hs, Fs), (x0, Fl(x0)), (x1, Fl(x1)), (x2, Fs if 13.31 <= z <= 14.82 else Sf(x2)), (hw, Fs - 0.5), (hw, cy + (B - cy) * 0.5), (0.6 * hw, B)]
        pts = [(0.0, F)] + half + [(0.0, B)] + [(-x, y) for x, y in reversed(half)]
        return [Vector((x * k, z, -(cy + (y - cy) * k))) for x, y in pts]

    emit("chest", "cas", [ring(*CH[0], k=0.3)] + [ring(*q) for q in CH] + [ring(*CH[-1], k=0.3)])

    def patch(col, corners, n, under, proud):
        """A shallow plate on a face: corners are (x, forward, height), n is the face normal as (forward, height)."""
        emit("chest", col, [[Vector((x, z + n[1] * d, -(f + n[0] * d))) for x, f, z in corners] for d in (under, proud)])

    # the shoulder blocks, the vents on their sloped face
    n = (0.87, 0.5)
    for sign in (1, -1):
        rings = []
        for f, top in CHEST_BLOCK:
            pts = [(0.71, top), (1.4, top), (1.55, top - 0.15), (1.4, 15.15), (0.57, 15.15)]
            if sign < 0:
                pts = list(reversed(pts))
            rings.append([Vector((sign * x, z, -f)) for x, z in pts])
        emit("chest", "cas", rings)
        P = lambda x, t: (sign * x, -0.15 - 0.27 * t, 15.55 + 0.47 * t)
        patch("casl", [P(0.8, 0.08), P(1.32, 0.08), P(1.32, 0.92), P(0.8, 0.92)], n, -0.02, 0.02)
        patch("intake", [P(0.88, 0.16), P(1.24, 0.16), P(1.24, 0.84), P(0.88, 0.84)], n, -0.02, 0.03)
        for x0, x1 in ((0.92, 1.04), (1.08, 1.2)):
            patch("gold", [P(x0, 0.2), P(x1, 0.2), P(x1, 0.8), P(x0, 0.8)], n, -0.02, 0.045)

    # the yellow vent bar above the raised centre
    Fz = lambda z: 0.96 + (z - 14.85) * -1.1875
    n = (0.645, 0.766)
    patch("intake", [(-0.52, Fz(14.85), 14.85), (0.52, Fz(14.85), 14.85), (0.52, Fz(15.17), 15.17), (-0.52, Fz(15.17), 15.17)], n, -0.02, 0.02)
    patch("gold", [(-0.47, Fz(14.9), 14.9), (0.47, Fz(14.9), 14.9), (0.47, Fz(15.12), 15.12), (-0.47, Fz(15.12), 15.12)], n, -0.02, 0.04)

    # panel detail off the kit head on (the Developer 2026-11-10: "keep refining the chest and back")
    Fc = lambda z: lerp_table([(q[0], q[2]) for q in CHEST], z)

    def relief(col, pts, under, proud):
        """A plate on the centre of the nose, following its height: (x, height) points."""
        emit("chest", col, [[Vector((x, z, -(Fc(z) + d))) for x, z in pts] for d in (under, proud)])

    # the two dumbbells on the raised centre
    for zc in (14.13, 13.74):
        relief("casl", [(-0.42, zc + 0.045), (0.42, zc + 0.045), (0.42, zc - 0.045), (-0.42, zc - 0.045)], -0.06, 0.035)
        for sx in (-0.42, 0.42):
            relief("casl", [(sx + 0.13 * math.cos(math.radians(a)), zc + 0.13 * math.sin(math.radians(a))) for a in range(0, 360, 60)], -0.06, 0.06)
    # the slits in the cheeks
    for sign in (1, -1):
        cheek = lambda x: 1.65 + (x - 0.74) * (0.18 - 1.65) / 0.52
        emit("chest", "intake", [[Vector((sign * x, z, -(cheek(x) + d))) for x, z in ((0.92, 14.12), (1.16, 14.08), (1.16, 13.98), (0.92, 14.02))] for d in (-0.06, 0.03)])

    # the bracket-shaped air intakes (the Developer's orange lines): a black floor in the bottom of the channel, one flat plate per arm
    t_h, t_f = [(q[0], q[1]) for q in CHEST], [(q[0], q[4]) for q in CHEST]
    for sign in (1, -1):
        for za, zb in ((BR0, 14.09), (14.09, BR1)):
            rings = []
            for z in (za, zb):
                hw = lerp_table(t_h, z)
                hs, F_, sl = cheek_at(z, hw, lerp_table(t_f, z))
                x0, x1 = hs + 0.03, min(hs + 0.19, hw - 0.07)
                Sf = lambda x: F_ - DEEP
                rings.append([Vector((sign * x, z, -f)) for x, f in ((x0, Sf(x0) + 0.015), (x1, Sf(x1) + 0.015), (x1, Sf(x1) - 0.06), (x0, Sf(x0) - 0.06))])
            emit("chest", "intake", rings)

    # the neck well: dark round the frame between the shoulder blocks
    emit("chest", "casd", [[Vector((x, z, -f)) for x, f in ((-0.7, -0.4), (0.7, -0.4), (0.7, -1.5), (-0.7, -1.5))] for z in (15.2, 15.95)])  # set back behind the vents' face

    # under the sarcophagus: the dark recess, the panel on the abdomen, the two panels on each side of the tray
    Fw = lambda z: lerp_table([(q[0], q[2]) for q in WAIST], z)
    Hw = lambda z: lerp_table([(q[0], q[1]) for q in WAIST], z)
    emit("spine", "intake", [[Vector((x, z, -(Fw(z) + d))) for x, z in ((-0.45, 13.5), (0.45, 13.5), (0.45, 13.3), (-0.45, 13.3))] for d in (-0.06, 0.02)])
    emit("spine", "casl", [[Vector((x, z, -(Fw(z) + d))) for x, z in ((-0.4, 13.28), (0.4, 13.28), (0.3, 12.95), (-0.3, 12.95))] for d in (-0.06, 0.03)])
    for sign in (1, -1):
        for f0, f1 in ((0.3, -0.35), (-0.5, -1.0)):
            emit("spine", "casl", [[Vector((sign * (Hw(z) + d), z, -f)) for f, z in ((f0, 13.28), (f1, 13.28), (f1, 12.98), (f0, 12.98))] for d in (-0.06, 0.03)])

    # the back
    J = -1.4

    def back(z, hw, B, drop=0.0):
        half = [(0.8 * hw, J, drop), (hw, J - (J - B) * 0.33, 0.0), (hw, B + (J - B) * 0.25, 0.0), (0.7 * hw, B, 0.0)]
        pts = [(0.0, J, drop)] + half + [(0.0, B, 0.0)] + [(-x, y, d) for x, y, d in reversed(half)]
        return [Vector((x, z - d, -y)) for x, y, d in pts]

    emit("chest", "cas", [back(*q) for q in CHEST_BACK])
    # the round port low on the back of the waist, a bar across it (the kit from behind)
    oct_ = [(math.cos(math.radians(22.5 + 45 * i)), math.sin(math.radians(22.5 + 45 * i))) for i in range(8)]
    wb = -lerp_table([(q[0], q[3]) for q in WAIST], 12.45)
    emit("spine", "intake", [[Vector((0.24 * a, 12.45 + 0.24 * b, wb + d)) for a, b in oct_] for d in (-0.1, 0.04)])
    emit("spine", "casl", [[Vector((x, z, wb + d)) for x, z in ((-0.2, 12.42), (0.2, 12.42), (0.2, 12.48), (-0.2, 12.48))] for d in (-0.05, 0.08)])
    G = lambda z: lerp_table(BACK_LINE, z)
    # the raised spine down the centre: no slot (the kit has none; the Meshy's was wrong)
    # built in rows down the back, a row on each fold of the panel, so its top lies in flat faces
    spw = lambda z: lerp_table([(13.15, 0.28), (15.0, 0.62), (15.8, 0.7), (16.07, 0.45)], z)
    emit("chest", "casl", [[Vector((x, z, y)) for x, y in ((-0.94 * spw(z), -(G(z) - 0.12)), (0.94 * spw(z), -(G(z) - 0.12)), (spw(z), -(G(z) + 0.06)), (spw(z), 1.5), (-spw(z), 1.5), (-spw(z), -(G(z) + 0.06)))]
                           for z in (13.15, 14.2, 14.8, 15.0, 15.8, 16.07)])

    hw_t = [(q[0], q[1]) for q in CHEST_BACK]
    b_t = [(q[0], q[2]) for q in CHEST_BACK]

    def surf(x, z):
        """How far back the side panels' rear face is at this point."""
        hw, B = lerp_table(hw_t, z), lerp_table(b_t, z)
        return B + max(0.0, min(x, hw) - 0.7 * hw) * (J - B) * 0.25 / (0.3 * hw)

    for sign in (1, -1):
        # the panel each side of the spine (the Developer 2026-11-10, their green trace on the kit from behind): broad at the top, narrowing down towards the waist, an orange hex at its top inner corner
        P = lambda x, z, d: Vector((sign * x, z, -(surf(x, z) + d)))
        PANEL = [(0.68, 15.78), (1.22, 15.72), (1.45, 15.38), (1.3, 14.72), (0.9, 14.22), (0.68, 14.32)]
        emit("chest", "casl", [[P(x, z, d) for x, z in PANEL] for d in (0.1, -0.07)])
        for col, sc, off in (("casd", 1.3, -0.09), ("orange", 1.05, -0.11)):
            pts = [(1.0 + u * sc, 15.38 + v * sc) for u, v in BACK_HEX]
            emit("chest", col, [[P(x, z, d) for x, z in pts] for d in (0.0, off)])
    # the mount pylon's socket across the top of the spine (the Developer 2026-11-10, their red trace): a short bar, a dark slot in it
    emit("chest", "casl", [[Vector((x, z, -(G(z) - d))) for x, z in ((-0.4, 15.25), (0.4, 15.25), (0.4, 15.48), (-0.4, 15.48))] for d in (0.05, 0.3)])
    emit("chest", "intake", [[Vector((x, z, -(G(z) - d))) for x, z in ((-0.24, 15.31), (0.24, 15.31), (0.24, 15.42), (-0.24, 15.42))] for d in (0.25, 0.31)])


# ---- the pauldrons (the Developer 2026-11-10: "ok pauldrons are next", "its got good pauldrons", traced off LOOKATME; "the side profile its mostly hollow for arm flexibility, and a raised section with a circle that is the RCS thruster"; "it got jumbled up, fix it or try again").
# Two whole walls, front and rear, a roof between them, the thruster's raised section across the roof; open underneath for the arm. (half width, height), the machine's right.
# no notch for the pivot: the wall runs solid behind the hex seat, its inner edge on the hex's (the Developer 2026-11-10: "huge cut out gap")
PAU_FRONT = [(1.65, 16.02), (1.62, 17.1), (2.95, 17.58), (5.0, 18.05), (5.72, 17.45), (5.72, 16.75), (4.5, 16.2), (4.15, 14.8), (2.95, 14.2), (2.25, 14.7), (1.825, 15.06), (1.825, 15.84)]
# (the Developer 2026-11-10: "fix the seam, center the thruster and symmetry the pauldron front and rear"): the roof flush with the walls' tops, the walls mirror images about the middle, the thruster on the raised section's sloped end, in the middle
# (the Developer 2026-11-10, art-inbox/kagerou/pauldron side profile.png: side on an arch, slim legs, the crown of the arch high, a chamfered block in the middle of the top holding the thruster)
PAU_ROOF = [(1.66, 16.04), (1.62, 17.1), (2.95, 17.58), (5.0, 18.05), (5.72, 17.45), (5.72, 17.0), (4.6, 16.95), (3.2, 16.85), (2.4, 16.25)]
PAU_RAISED = [(3.0, 17.4), (3.45, 18.05), (3.72, 18.32), (4.33, 18.583), (4.73, 17.933), (4.73, 17.6)]  # stops short of the end: the thruster's face plate closes it
PAU_DISC = (2.5, 15.45, 0.57)


def pauldron():
    MID = -0.9                                # the plane the two walls mirror about
    HALF = lambda x: 0.96                     # from it to either outer face: flat, no taper, and slimmer (the Developer 2026-11-10: "a bit wide and is supposed to be flat not tapered")
    FF = lambda x: MID + HALF(x)
    RR = lambda x: MID - HALF(x)
    BH = 0.5                                  # the raised thruster block's half width, its own, so thinner walls don't widen it
    FT, RT = 0.18, 0.18                       # how thick the walls are
    FI = lambda x: FF(x) - FT                 # their inner faces
    RI = lambda x: RR(x) + RT

    def offset(poly, d):
        """The outline drawn in by d all round."""
        n = len(poly)
        area = sum(poly[i][0] * poly[(i + 1) % n][1] - poly[(i + 1) % n][0] * poly[i][1] for i in range(n))
        sgn = 1.0 if area > 0 else -1.0
        out = []
        for i in range(n):
            ax, az = poly[i - 1]
            bx, bz = poly[i]
            cx, cz = poly[(i + 1) % n]
            u = Vector((bx - ax, bz - az)).normalized()
            v = Vector((cx - bx, cz - bz)).normalized()
            nu, nv = Vector((-u.y, u.x)) * sgn, Vector((-v.y, v.x)) * sgn
            m = (nu + nv).normalized()
            out.append((bx + m.x * d / max(0.45, m.dot(nu)), bz + m.y * d / max(0.45, m.dot(nu))))
        return out

    def wall(col, poly, back, face, bevel=0.07):
        """An outline stood between two faces, bevelled on the outside face."""
        emit("paul", col, [[Vector((x, z, -back(x))) for x, z in poly],
                           [Vector((x, z, -(face(x) - bevel))) for x, z in poly],
                           [Vector((x, z, -face(x))) for x, z in offset(poly, abs(bevel))]])

    wall("cas", PAU_FRONT, FI, FF)
    wall("cas", PAU_FRONT, RI, RR, bevel=-0.07)  # the bevel always runs back towards the body, so the two walls match
    # the roof and the raised section run wall to wall, so nothing shows between them
    emit("paul", "cas", [[Vector((x, z, -RI(x))) for x, z in PAU_ROOF], [Vector((x, z, -FI(x))) for x, z in PAU_ROOF]])
    # the raised block, chamfered along both top edges
    in_ = offset(PAU_RAISED, 0.14)
    emit("paul", "cas", [[Vector((x, z, -(MID - BH))) for x, z in in_], [Vector((x, z, -(MID - BH + 0.16))) for x, z in PAU_RAISED], [Vector((x, z, -(MID + BH - 0.16))) for x, z in PAU_RAISED], [Vector((x, z, -(MID + BH))) for x, z in in_]])
    # dark inside the hollow: the roof's underside and the walls' inner faces, below the roof
    low = [(4.5, 16.2), (4.15, 14.8), (2.95, 14.2), (3.18, 15.06), (3.18, 15.84)]
    low = offset(low, 0.05)
    emit("paul", "intake", [[Vector((x, z, -f(x))) for x, z in low] for f in (lambda x: FI(x) + 0.02, lambda x: FI(x) - 0.02)])
    emit("paul", "intake", [[Vector((x, z, -f(x))) for x, z in low] for f in (lambda x: RI(x) - 0.02, lambda x: RI(x) + 0.02)])
    under = [(3.2, 16.82), (4.6, 16.92), (5.65, 16.97), (5.65, 17.07), (4.6, 17.02), (3.2, 16.92)]
    emit("paul", "intake", [[Vector((x, z, -f(x))) for x, z in under] for f in (lambda x: RI(x), lambda x: FI(x))])

    # the RCS thruster (the Developer 2026-11-10: "it should be flat with a recessed hole for the thruster"): a flat face plate on the raised section's sloped end, a round hole sunk into it, centred between the walls
    ex, ez = 0.524, -0.852   # down the slope
    nx, nz = 0.852, 0.524    # out of it
    px, pz = 4.8, 18.375     # the middle of the face
    he, hf, ch = 0.38, BH, 0.14
    SHAPE = [(hf, he), (hf, -he + ch), (hf - ch, -he), (-hf + ch, -he), (-hf, -he + ch), (-hf, he)]  # (forward, down the slope): the block's section, its top corners chamfered
    angs = sorted({round(math.degrees(math.atan2(e, f)) % 360.0, 3) for f, e in SHAPE} | {float(a) for a in range(0, 360, 30)})

    def on_shape(deg):
        """Where a ray from the middle of the face meets the edge of the plate."""
        c, s_ = math.cos(math.radians(deg)), math.sin(math.radians(deg))
        best = 1e9
        for i in range(len(SHAPE)):
            (f0, e0), (f1, e1) = SHAPE[i], SHAPE[(i + 1) % len(SHAPE)]
            df, de = f1 - f0, e1 - e0
            den = c * de - s_ * df
            if abs(den) < 1e-9:
                continue
            t = (f0 * de - e0 * df) / den
            u = (f0 * s_ - e0 * c) / den
            if t > 0.0 and -1e-6 <= u <= 1.000001:
                best = min(best, t)
        return best * c, best * s_

    def P_(f, e, along, back=(0.0, 0.0)):
        return Vector((px + ex * e + nx * along - back[0], pz + ez * e + nz * along - back[1], -(MID + f)))

    edge = [on_shape(a) for a in angs]
    hole = [(0.3 * math.cos(math.radians(a)), 0.3 * math.sin(math.radians(a))) for a in angs]
    SINK = 0.3
    emit("paul", "cas", [[P_(f, e, 0.0, (0.27, 0.117)) for f, e in edge], [P_(f, e, 0.0) for f, e in edge], [P_(f, e, 0.0) for f, e in hole], [P_(f, e, -SINK) for f, e in hole]])
    emit("paul", "intake", [[P_(f * 0.98, e * 0.98, -SINK - 0.03) for f, e in hole], [P_(f * 0.98, e * 0.98, -SINK + 0.015) for f, e in hole]])

    # the pivot disc on both walls, each in a hex seat
    dx, dz, r = PAU_DISC
    D_ = lambda rad, f: [Vector((dx + rad * math.cos(math.radians(a)), dz + rad * math.sin(math.radians(a)), -f)) for a in range(0, 360, 24)]
    H_ = lambda rad, f: [Vector((dx + rad * math.cos(math.radians(a)), dz + rad * math.sin(math.radians(a)), -f)) for a in range(30, 390, 60)]
    fd, rd = FF(dx), RR(dx)
    emit("paul", "casd", [H_(0.78, rd - 0.02), H_(0.78, fd + 0.02)])  # one solid hub, wall to wall
    emit("paul", "casl", [D_(r, fd - 0.1), D_(r, fd + 0.14), D_(r * 0.93, fd + 0.2), D_(r * 0.8, fd + 0.2), D_(r * 0.76, fd + 0.15)])
    emit("paul", "casl", [D_(r, rd + 0.1), D_(r, rd - 0.14), D_(r * 0.93, rd - 0.2), D_(r * 0.8, rd - 0.2), D_(r * 0.76, rd - 0.15)])


# ---- the arm casings (the Developer 2026-11-10: "now add the arm encasements"; "keep checking the meshy model, and redo the arm casement closer to match it": measured off LOOKATME's arm alone, by its rig weights).
# (along the bone, inboard edge, outboard edge, back, front), metres from the bone.
# The upper arm a block that stops well above the elbow, a black bar running out of it. The forearm a thin deep plank: outboard at the elbow, its top a flared riser, coming in to the middle at the wrist, stepping in at the shelf.
ARM_UP = [(0.5, -0.5, 0.6, -0.6, 0.46), (1.2, -0.54, 0.64, -0.72, 0.5), (2.2, -0.54, 0.62, -0.72, 0.5), (2.35, -0.5, 0.58, -0.62, 0.44)]
# The forearm: the Developer's red trace, one outline (across the bone, along it), forked round the elbow: outer prong, notch for the bar, inner prong, waist, in to the wrist.
FORE_OUTLINE = [(1.05, -0.6), (0.82, -0.6), (0.32, -0.35), (0.23, 0.03), (-0.18, 0.08), (-0.26, -0.5), (-0.56, -0.48), (-0.57, 0.85), (-0.51, 1.03), (-0.47, 2.46), (-0.43, 2.81), (-0.27, 2.59), (0.28, 2.58), (0.42, 2.78), (0.51, 2.09), (0.57, 1.39), (0.9, 0.97)]
# The octagonal profile ("the real shape has an octagonal profile", measured off LOOKATME's forearm): the flat front face, one point per outline point, wide chamfers down to the side walls, the back chamfered the same way.
FORE_FACE = [(0.78, -0.5), (0.74, -0.54), (0.27, -0.3), (0.16, 0.08), (-0.16, 0.13), (-0.21, -0.44), (-0.42, -0.43), (-0.42, 0.88), (-0.32, 1.06), (-0.24, 2.3), (-0.4, 2.67), (-0.27, 2.51), (0.26, 2.5), (0.35, 2.64), (0.24, 2.1), (0.27, 1.39), (0.52, 0.95)]
FORE_DEPTH = (-0.64, -0.44, 0.32, 0.7)  # back face, side wall's back edge, its front edge, front face
# sunk into the front face: (half width, from, to, depth)
ARM_SLOT = (0.22, 1.95, 2.35, 0.3)     # the upper arm's channel, for the bar
FORE_GROOVE = [(0.16, 0.78), (0.155, 0.821), (0.139, 0.86), (0.113, 0.893), (0.08, 0.919), (0.041, 0.935), (0.0, 0.94), (-0.041, 0.935), (-0.08, 0.919), (-0.113, 0.893), (-0.139, 0.86), (-0.155, 0.821), (-0.16, 0.78)]  # the recess run down from the elbow notch, its curved end (the Developer's paint-over 2026-11-10): straight sides parallel with the black bar, a true half-circle end, from the outboard side round to the inboard
FORE_GROOVE_DEPTH = 0.1


def arm_casing():
    def frame(a, b):
        A, B = Vector(K["side"][a]), Vector(K["side"][b])
        d = (B - A).normalized()
        x = Vector((1, 0, 0))
        u = (x - x.dot(d) * d).normalized()
        return A, d, u, u.cross(d).normalized()

    def loft(part, tbl, a, b, recess):
        A, d, u, w = frame(a, b)
        P = lambda hu, v, hw: A + u * hu + d * v + w * hw
        ra, v0, v1, dp = recess
        interp = lambda v: tuple([v] + [lerp_table([(q[0], q[i]) for q in tbl], v) for i in range(1, 5)])

        def ring(q, sunk=0.0, k=1.0):
            v, u0, u1, wb, wf = q
            uc, wc = (u0 + u1) / 2, (wb + wf) / 2
            u0, u1, wb, wf = uc + (u0 - uc) * k, uc + (u1 - uc) * k, wc + (wb - wc) * k, wc + (wf - wc) * k
            c = min(0.11, (u1 - u0) * 0.3)
            e = max(0.01, min(ra, (u1 - u0) / 2 - c - 0.02))
            return [P(x, v, y) for x, y in ((u1 - c, wf), (u1, wf - c), (u1, wb + c), (u1 - c, wb), (u0 + c, wb), (u0, wb + c), (u0, wf - c), (u0 + c, wf),
                                            (uc - e - 0.01, wf), (uc - e, wf - sunk), (uc + e, wf - sunk), (uc + e + 0.01, wf))]

        open_end = v1 >= tbl[-1][0]
        rows = [(q, dp if v0 <= q[0] <= v1 else 0.0) for q in tbl] + [(interp(v0 - 0.01), 0.0), (interp(v0), dp)]
        if not open_end:
            rows += [(interp(v1), dp), (interp(v1 + 0.01), 0.0)]
        rows.sort(key=lambda r: r[0][0])
        emit(part, "cas", [ring(tbl[0], k=0.7)] + [ring(q, sunk=sd) for q, sd in rows] + [ring(tbl[-1], sunk=dp * 0.7 if open_end else 0.0, k=0.7)])
        return P

    loft("arm", ARM_UP, "arm_root", "elbow", ARM_SLOT)
    # the plate on the outside of the upper arm, under the pauldron (the Developer 2026-11-10, their circled shape): narrow at the top, widening down the arm, an arched cut-out in its lower edge with a small square block inside
    A_, d_, u_, w_ = frame("arm_root", "elbow")
    Pa = lambda hu, v, hw: A_ + u_ * hu + d_ * v + w_ * hw
    wc = -0.08
    outline = [(0.35, -0.36), (0.35, 0.36), (0.6, 0.46), (1.6, 0.55), (2.3, 0.58), (2.3, 0.26), (1.7, 0.26), (1.5, 0.18), (1.42, 0.0), (1.5, -0.18), (1.7, -0.26), (2.3, -0.26), (2.3, -0.58), (1.6, -0.55), (0.6, -0.46)]

    def inset(pts, d):
        """Pull an outline in by d, at each corner along the two edges' normals."""
        area = sum(a[0] * b[1] - b[0] * a[1] for a, b in zip(pts, pts[1:] + pts[:1]))
        sg = 1.0 if area > 0 else -1.0
        out = []
        n = len(pts)
        for i in range(n):
            p0, p1, p2 = pts[i - 1], pts[i], pts[(i + 1) % n]
            e1 = Vector((p1[0] - p0[0], p1[1] - p0[1])).normalized()
            e2 = Vector((p2[0] - p1[0], p2[1] - p1[1])).normalized()
            n1, n2 = Vector((-e1.y, e1.x)) * sg, Vector((-e2.y, e2.x)) * sg
            m = (n1 + n2).normalized()
            k = d / max(0.45, m.dot(n1))
            out.append((p1[0] + m.x * k, p1[1] + m.y * k))
        return out

    top = inset(outline, 0.05)
    top = [(v, b_ + 0.14) if q[1] <= -0.36 else (v, b_) for (v, b_), q in zip(top, outline)]  # the broad angled strip down the rear edge
    emit("arm", "casn", [[Pa(h, v, wc + b_) for v, b_ in pts] for h, pts in ((0.4, outline), (0.65, outline), (0.72, top))])
    block = [(1.85, -0.18), (1.85, 0.18), (2.2, 0.18), (2.2, -0.18)]
    emit("arm", "casn", [[Pa(h, v, wc + b_) for v, b_ in pts] for h, pts in ((0.4, block), (0.65, block), (0.69, inset(block, 0.035)))])
    A, d, u, w = frame("elbow", "wrist")
    P = lambda hu, v, hw: A + u * hu + d * v + w * hw
    wb, wsb, wsf, wf = FORE_DEPTH
    O, FACE = FORE_OUTLINE, FORE_FACE
    if sum(O[i][0] * O[(i + 1) % len(O)][1] - O[(i + 1) % len(O)][0] * O[i][1] for i in range(len(O))) < 0:
        O, FACE = O[::-1], FACE[::-1]
    BACK = [(p[0] + (q[0] - p[0]) * 0.6, p[1] + (q[1] - p[1]) * 0.6) for p, q in zip(O, FACE)]
    ring_at = lambda pts, h: [P(p[0], p[1], h) for p in pts]
    n = len(O)
    dp = FORE_GROOVE_DEPTH
    # the notch's floor: the two front-face points the groove opens out between
    N3, N4 = FORE_FACE[3], FORE_FACE[4]
    i3, i4 = FACE.index(N3), FACE.index(N4)
    top = [P(p[0], p[1], wf - dp if i in (i3, i4) else wf) for i, p in enumerate(FACE)]
    emit("fore", "cas", [ring_at(BACK, wb), ring_at(O, wsb), ring_at(O, wsf), top], close=False)
    vs, fs = MESH[("fore", "cas")]
    b0 = len(vs) - 4 * n
    fs.append(tuple(b0 + j for j in range(n)))  # the back
    # the front face, walked with the groove let in between the two notch points
    U = [N3] + FORE_GROOVE + [N4]
    cap = []
    for i, p in enumerate(FACE):
        cap.append(p)
        if i == i3 and (i + 1) % n == i4:
            cap += FORE_GROOVE
        elif i == i4 and (i + 1) % n == i3:
            cap += FORE_GROOVE[::-1]
    c0 = len(vs)
    vs.extend(ring_at(cap, wf))
    for tri in tessellate_polygon([[Vector((p[0], p[1], 0)) for p in cap]]):
        fs.append(tuple(c0 + k for k in tri))
    # the groove's walls and floor, same material as the casing, open at the notch
    g0 = len(vs)
    vs.extend(ring_at(U, wf) + ring_at(U, wf - dp))
    m = len(U)
    for j in range(m - 1):
        fs.append((g0 + j, g0 + j + 1, g0 + m + j + 1, g0 + m + j))
    fs.append(tuple(g0 + m + j for j in range(m)))
    # the slivers where the front face steps down to the groove's mouth
    for i, nb in ((i3, (i3 + (1 if (i3 + 1) % n != i4 else -1)) % n), (i4, (i4 + (1 if (i4 + 1) % n != i3 else -1)) % n)):
        t0 = len(vs)
        vs.extend([P(FACE[nb][0], FACE[nb][1], wf), P(FACE[i][0], FACE[i][1], wf), P(FACE[i][0], FACE[i][1], wf - dp)])
        fs.append((t0, t0 + 1, t0 + 2))
    # the black bar from the forearm, across the elbow, up into the upper arm's block
    emit("fore", "intake", [[P(x, v, h) for x, h in ((-0.18, 0.5), (0.18, 0.5), (0.18, -0.1), (-0.18, -0.1))] for v in (0.56, -1.25)])


def torso():
    cy = -0.45

    def ring(z, hw, fr, bk, k=1.0, front=0.74, shoulder=0.7, back=0.5):
        """Flat-faced armour section: a flat front plate, flat cheeks running back, a flat back."""
        F, B = cy + (fr - cy) * k, cy + (bk - cy) * k
        h = hw * k
        pts = [(0.0, F), (front * h, F), (h, cy + (fr - cy) * shoulder * k), (h, cy + (bk - cy) * back * k), (0.6 * h, B), (0.0, B), (-0.6 * h, B),  # the back narrower than the front (the kit from behind)
                (-h, cy + (bk - cy) * back * k), (-h, cy + (fr - cy) * shoulder * k), (-front * h, F)]
        return [Vector((x, z, -y)) for x, y in pts]

    emit("spine", "cas", [ring(*WAIST[0], k=0.3)] + [ring(*q) for q in WAIST] + [ring(*WAIST[-1], k=0.3)])


def capsule():
    """The black knee capsule above the block, the orange X on its front: on the thigh, so the block swings away from it."""
    d = (KNEE - HIP).normalized()
    L = (KNEE - HIP).length
    x = Vector((1, 0, 0))
    u = (x - x.dot(d) * d).normalized()
    w = u.cross(d).normalized()
    k = FS["knee_k"]  # slimmed with the knee block
    T_ = lambda a, v, b: HIP + u * (a * k) + d * v + w * (b * k)
    st = [(L - 1.75, 0.72, 0.8), (L - 1.45, 0.9, 0.95), (L - 0.5, 0.9, 0.95)]
    emit("thigh", "intake", [[T_(a, v, b) for a, b in ch(hu, hw, 0.22)] for v, hu, hw in st])
    v0 = L - 1.05
    x_shape = [(-0.78, -0.42), (-0.42, -0.52), (-0.1, -0.14), (0.1, -0.14), (0.42, -0.52), (0.78, -0.42), (0.46, -0.02), (0.82, 0.36), (0.5, 0.46), (0.12, 0.12), (-0.12, 0.12), (-0.5, 0.46), (-0.82, 0.36), (-0.46, -0.02)]
    emit("thigh", "orange", [[T_(a, v0 + b, 0.95 + o) for a, b in x_shape] for o in (-0.01, 0.025)])


rim()
tongue()
hood()
walls()
heel()
cup()
sock()
# knee()  # (the Developer 2026-11-09: "remove the knee bit entirely and redo from scratch")
shin_casing()
# knee_guard()  # (the Developer 2026-11-09: "remove the knee plate for now, we will re-add in a second")
# swell()
knee_shell()
kneecap_wrap() if KNEE_STYLE == "wrap" else kneecap_guard()
head_casing()
torso()
chest_casing()
pauldron()
arm_casing()
thigh_casing()
girdle()
jump_unit()
# mags()  # (off for now, they go back in later: the spare magazines under the top of the J; the Developer 2026-11-09)
centre_tongue()
capsule()
# the knee and shin section brought back to the kit, full size again at the ankle
def _shin_back(KN, AN):
    d = (AN - KN).normalized()
    L = (AN - KN).length
    x = Vector((1, 0, 0))
    u = (x - x.dot(d) * d).normalized()
    w = u.cross(d).normalized()
    kw, kv = FS["knee_k"], FS["knee_v"]
    wide = [(2.0, kw), (L - 1.25, (kw + 1.0) / 2), (L - 0.7, 1.0)]
    edge = 1.95 * kv
    for (part, col), (vs, fs) in MESH.items():
        if part == "shin" and col != "casn":
            for i, q in enumerate(vs):
                r = q - KN
                a, v, b = r.dot(u), r.dot(d), r.dot(w)
                k = interp(wide, v)
                v2 = v * kv if v <= 1.95 else edge + (v - 1.95) * (L - edge) / (L - 1.95)
                vs[i] = KN + u * (a * k) + d * v2 + w * (b * k)


_shin_back(KNEE, ANK)
ANKX, ANKZ = ANK.x, ANK.z
# the whole foot, drawn full size above, shrunk about the ground under the ankle (the Developer 2026-11-09: 25% smaller)
for (part, col), (vs, fs) in MESH.items():
    if part == "foot":
        for i, q in enumerate(vs):
            vs[i] = Vector((ANKX + (q.x - ANKX) * FS["scale"], q.y * FS["scale"], ANKZ + (q.z - ANKZ) * FS["scale"]))

# the J's from the front (the Developer 2026-11-09: "note from front on, the rising taper towards the body on the top, and the width tapers towards the body on the bottom"; read off the kit head on): the top edge climbs toward the body; the lower edge runs on a diagonal, its outer corner high, a point low on the body side.
def _clamp(t):
    return max(0.0, min(1.0, t))


for (part, col), (vs, fs) in MESH.items():
    if part == "gird":
        for i, q in enumerate(vs):
            x, y = q.x, q.y - HIP.y
            y2 = y + 0.23 * (1.0 - _clamp((x - 1.0) / 2.25)) * _clamp((y - 0.2) / 0.6)
            t = _clamp((-0.8 - y) / 0.8)
            y2 += t * ((x - 1.07) * 0.235 - 0.3)  # (the Developer's red outline on the lower plate: outer corner about 0.7 below the seam, the body side about 1.15)
            vs[i] = Vector((x, HIP.y + y2, q.z))

# the lower panel, after the reshaping: an even border inside the plate, its bottom edge parallel with the plate's diagonal. (x0, y0, x1, y1), body side then outer
_F = 1.72
emit("gird", "casl", [[Gd(x0, y0, _F), Gd(x1, y1, _F), Gd(x1, y1, _F + 0.05), Gd(x0, y0, _F + 0.05)] for x0, y0, x1, y1 in ((1.31, -0.94, 2.62, -0.94), (1.18, -1.08, 2.75, -1.08), (1.28, -1.55, 2.7, -1.22), (1.42, -1.66, 2.56, -1.39))])

# the hip armour (the Developer 2026-11-09: "scale down the girdle plates and codpiece, try 25%"): the J's about their own hip joint so they stay over the thigh, the codpiece about the hip line on the centre
# the codpiece swung down about its top until the line from top to tip stands at about 85 degrees (the Developer 2026-11-09)
_a = math.radians(15.8)
_py, _pz = HIP.y + COD_TOP[0], HIP.z - COD_TOP[1]
for (part, col), (vs, fs) in MESH.items():
    if part == "hips":
        for i, q in enumerate(vs):
            dy, df = q.y - _py, _pz - q.z
            vs[i] = Vector((q.x, _py + dy * math.cos(_a) - df * math.sin(_a), _pz - (df * math.cos(_a) + dy * math.sin(_a))))

HIP_SCALE = 0.75
for (part, col), (vs, fs) in MESH.items():
    if part in ("gird", "hips"):
        o = HIP if part == "gird" else Vector((0.0, HIP.y, HIP.z))
        for i, q in enumerate(vs):
            vs[i] = o + (q - o) * (HIP_SCALE * 1.35 if part == "hips" else HIP_SCALE)  # the codpiece 35% larger again (the Developer 2026-11-09)

# the girdle plates and codpiece up in line with the Meshy (the Developer 2026-11-10), the leg joints where they were
HIP_RAISE = {"gird": 0.3, "hips": 0.35}
for (part, col), (vs, fs) in MESH.items():
    if part in HIP_RAISE:
        for i, q in enumerate(vs):
            vs[i] = q + Vector((0.0, HIP_RAISE[part], 0.0))

# ---- the machine's left: mirrored (the pelvis's centre pieces are already whole)
for (part, col), (vs, fs) in list(MESH.items()):
    if part in ("hips", "spine", "chest", "head"):
        continue
    MESH[(part + "r", col)] = (vs, fs)
    MESH[(part + "l", col)] = ([Vector((-v.x, v.y, v.z)) for v in vs], [tuple(reversed(x)) for x in fs])
    del MESH[(part, col)]
ORIG = {"kneegr": KNEE, "kneegl": Vector((-KNEE.x, KNEE.y, KNEE.z)), "footr": ANK, "footl": Vector((-ANK.x, ANK.y, ANK.z)), "shinr": KNEE, "shinl": Vector((-KNEE.x, KNEE.y, KNEE.z)), "thighr": HIP, "thighl": Vector((-HIP.x, HIP.y, HIP.z)), "girdr": HIP, "girdl": Vector((-HIP.x, HIP.y, HIP.z)), "hips": Vector(K["centre"]["pelvis"]), "spine": Vector(K["centre"]["pelvis"]), "chest": Vector(K["centre"]["waist"])}


_SH = Vector(K["side"]["shoulder"])
ORIG["paulr"], ORIG["paull"] = _SH, Vector((-_SH.x, _SH.y, _SH.z))
_EL = Vector(K["side"]["elbow"])
ORIG["head"] = Vector(K["centre"]["collar"])
ORIG["armr"], ORIG["arml"], ORIG["forer"], ORIG["forel"] = _SH, Vector((-_SH.x, _SH.y, _SH.z)), _EL, Vector((-_EL.x, _EL.y, _EL.z))


# the standing pose (the Developer 2026-11-10: "tilt our model forward to match the meshy model", "yes as its standing pose"): everything above the ankles leans forward, the feet stay flat. The tables above and the joints in the JSON stay upright; only the export leans.
import math as _m
_S = K["stand"]
_c, _s = _m.cos(_m.radians(_S["deg"])), _m.sin(_m.radians(_S["deg"]))


def stand(q):
    dy, dz = q.y - _S["y"], q.z - _S["z"]
    return Vector((q.x, _S["y"] + dy * _c + dz * _s, _S["z"] + dz * _c - dy * _s))


for (part, col), (vs, fs) in MESH.items():
    if not part.startswith("foot"):
        for i, q in enumerate(vs):
            vs[i] = stand(q)
for k in list(ORIG):
    if not k.startswith("foot"):
        ORIG[k] = stand(ORIG[k])


def to_blender(p):
    return Vector((p.x, -p.z, p.y))


bpy.ops.wm.read_factory_settings(use_empty=True)
mats = {}
for k, c in COL.items():
    m = bpy.data.materials.new("cas_" + k)
    m.diffuse_color = (*c, 1.0)
    m.use_nodes = True
    n = m.node_tree.nodes.get("Principled BSDF")
    if n:
        n.inputs["Base Color"].default_value = (*c, 1.0)
        n.inputs["Roughness"].default_value = 0.6
        n.inputs["Metallic"].default_value = 0.2
    mats[k] = m
tris = {}
for (part, col), (vs, fs) in MESH.items():
    me = bpy.data.meshes.new(part + "_" + col)
    o0 = ORIG[part]
    me.from_pydata([tuple(to_blender(v - o0)) for v in vs], [], fs)
    bm = bmesh.new()
    bm.from_mesh(me)
    if (part, col) != ("hips", "cas"):  # the codpiece's faces are wound by hand
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    me.update()
    if (part, col) == ("hips", "cas"):  # the codpiece is one smooth plate
        me.polygons.foreach_set("use_smooth", [True] * len(me.polygons))
        me.update()
    me.materials.append(mats[col])
    ob = bpy.data.objects.new(part + "_" + col, me)
    ob.location = to_blender(o0)
    bpy.context.collection.objects.link(ob)
    me.calc_loop_triangles()
    tris[part] = tris.get(part, 0) + len(me.loop_triangles)
print("CASING tris", tris, "total", sum(tris.values()))
os.makedirs(os.path.join(OUT, "src"), exist_ok=True)
bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, "kagerou_casing.glb"), export_format="GLB", export_cameras=False, export_lights=False)
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, "src", "kagerou_casing.blend"))

args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
if "--render" in args:
    D = args[args.index("--render") + 1]
    bpy.ops.import_scene.gltf(filepath=os.path.join(OUT, "kagerou_frame.glb"))
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_WORKBENCH"
    sh = scene.display.shading
    sh.light, sh.color_type, sh.show_cavity, sh.show_shadows = "STUDIO", "MATERIAL", True, False
    sh.cavity_type = "BOTH"
    sh.show_object_outline = True
    sh.background_type = "VIEWPORT"
    sh.background_color = (0.75, 0.76, 0.78)
    cd = bpy.data.cameras.new("c")
    cam = bpy.data.objects.new("c", cd)
    scene.collection.objects.link(cam)
    scene.camera = cam
    cd.sensor_fit = "VERTICAL"
    C = Vector((ANK.x, -0.2, 1.3))

    def shot(name, off, ortho=None, look=C):
        scene.render.resolution_x, scene.render.resolution_y = 1100, 900
        cd.type = "ORTHO" if ortho else "PERSP"
        if ortho:
            cd.ortho_scale = ortho
        else:
            cd.lens = 55
        cam.location = look + Vector(off)
        cam.rotation_euler = (Vector(look) - cam.location).to_track_quat("-Z", "Y").to_euler()
        scene.render.filepath = os.path.join(D, name + ".png")
        bpy.ops.render.render(write_still=True)

    shot("q_toe", (-5, 13, 5))  # the sheet's foot coming at you
    shot("q_side", (13, 6, 5))  # the sheet's foot side-on, toes to the right
    shot("q_rear", (-10, -11, 5))  # the sheet's rear three-quarter, toes to the left
    shot("rear", (0, -16, 4))
    shot("q_cup", (-7, -11, 11))
    shot("side", (40, 0, 0), 6.8, Vector((ANK.x, 0.4, 2.6)))
    shot("front", (0, 40, 0), 6.8, Vector((ANK.x, 0.4, 2.6)))
    shot("full", (-24, 36, 14), None, Vector((0, 0, 9)))
    LEG = Vector((2.9, -0.4, 5.0))
    for name, off in (("l_front", (0, 40, 0)), ("l_side", (40, 0, 0)), ("l_back", (0, -40, 0))):
        shot(name, off, 10.5, LEG)
    shot("l_q1", (-8, 24, 3), None, LEG)  # the sheet's near leg, coming at you
    shot("l_q2", (14, 20, 4), None, LEG)  # the sheet's far leg, from outside
    shot("l_q3", (-10, -22, 3), None, LEG)  # the back of the knee
    TH = Vector((2.6, -0.2, 7.2))
    shot("g_front", (0, 40, 0), 15.0, TH)
    shot("g_side", (40, 0, 0), 15.0, TH)
    shot("g_q1", (-10, 30, 3), None, TH)
    shot("g_q2", (20, 26, 4), None, TH)
    shot("g_back", (0, -40, 0), 15.0, TH)
    shot("g_q3", (-14, -28, 3), None, TH)
    HP = Vector((0, -0.2, 10.6))
    for name, off in (("h_front", (0, 40, 0)), ("h_side", (40, 0, 0)), ("h_back", (0, -40, 0))):
        shot(name, off, 10.0, HP)
    shot("h_q1", (-10, 22, 2), None, HP)
    shot("h_q2", (20, 14, 3), None, HP)
    shot("h_q3", (14, -22, 3), None, HP)
