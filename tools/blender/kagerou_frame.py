"""THE NEW KAGEROU'S INNER FRAME, hips and legs (the Developer 2026-11-09: "build the core out, have a go at modelling the core non armor plate section for the feet,
legs, and hips, dont do the armor casing yet"). On the new skeleton (assets/tsf/lore/kagerou_skeleton.json, kagerou_skeleton.py): pelvis keel, cross-beam and hip bearings;
thigh and shin beams with forks, hinge journals and actuators; the knee's black pocket and orange brace, the ankle's ball and orange band (from the official rear art);
the foot's sole, rails and one shaped forefoot. Then the rest (the Developer: "frame out the rest of the skeleton"): the ribbed waist, chest core, collar bones, neck and head core, arms, hands. Rigid parts, one per bone, named <part>_<colour>, each object's origin on its joint. Nothing in the game reads it yet.
Run: blender -b -P tools/blender/kagerou_frame.py [-- --render <dir>]
Out: assets/tsf/lore/src/kagerou_frame.blend, assets/tsf/lore/kagerou_frame.glb
Everything is built in Godot's model frame (X right of centre, Y up, -Z forward) and converted at the end.
"""
import json
import math
import os
import sys

import bmesh
import bpy
from mathutils import Vector

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, "assets", "tsf", "lore")
K = json.load(open(os.path.join(OUT, "kagerou_skeleton.json")))
COL = {"fr": (0.26, 0.27, 0.3), "groove": (0.12, 0.125, 0.14), "intake": (0.035, 0.035, 0.04), "orange": (0.95, 0.42, 0.06), "rod": (0.62, 0.63, 0.66)}
MESH = {}  # (part, colour) -> [verts], [faces]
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


def V(j):
    return Vector(K["side"][j] if j in K["side"] else K["centre"][j])


class F:
    """A frame: u out to the machine's right, v along the bone (down), w forward."""
    def __init__(self, o, v):
        self.o = Vector(o)
        self.v = Vector(v).normalized()
        x = Vector((1, 0, 0))
        self.u = (x - x.dot(self.v) * self.v).normalized()
        self.w = self.u.cross(self.v).normalized()

    @classmethod
    def across(cls, o, a):
        """A frame for a bone running sideways: u along it, v down, w forward."""
        f = cls.__new__(cls)
        f.o = Vector(o)
        f.u = Vector(a).normalized()
        d = Vector((0, -1, 0))
        f.v = (d - d.dot(f.u) * f.u).normalized()
        f.w = f.u.cross(f.v).normalized()
        return f

    def p(self, u, v, w):
        return self.o + self.u * u + self.v * v + self.w * w


def emit(part, col, rings_world, close=True):
    vs, fs = MESH.setdefault((part, col), ([], []))
    base = len(vs)
    n = len(rings_world[0])
    for r in rings_world:
        vs.extend(r)
    for i in range(len(rings_world) - 1):
        for j in range(n):
            a = base + i * n + j
            b = base + i * n + (j + 1) % n
            fs.append((a, b, b + n, a + n))
    if close:
        fs.append(tuple(base + j for j in range(n)))
        fs.append(tuple(base + (len(rings_world) - 1) * n + j for j in range(n)))


def ch(a, b, c=None):
    """A chamfered rectangle: half widths a, b."""
    c = min(a, b) * 0.3 if c is None else c
    return [(a - c, b), (a, b - c), (a, -b + c), (a - c, -b), (-a + c, -b), (-a, -b + c), (-a, b - c), (-a + c, b)]


def beam(f, part, col, st):
    """A loft along v: stations (v, half width, half depth, w centre)."""
    emit(part, col, [[f.p(x, s[0], y + (s[3] if len(s) > 3 else 0.0)) for x, y in ch(s[1], s[2])] for s in st])


def flank(f, part, col, st, inset=0.35):
    """A dark inset down both sides of a beam, following its width: stations as beam()'s."""
    for sd in (-1, 1):
        rings = []
        for t in st:
            a, b, c = t[1], t[2] * (1.0 - inset), t[3] if len(t) > 3 else 0.0
            rings.append([f.p(sd * (a - 0.03), t[0], c - b), f.p(sd * (a + 0.03), t[0], c - b), f.p(sd * (a + 0.03), t[0], c + b), f.p(sd * (a - 0.03), t[0], c + b)])
        emit(part, col, rings)


def plate(f, part, col, outline, u0, u1):
    """A flat piece, its (v, w) outline, u0 to u1 across."""
    emit(part, col, [[f.p(u, v, w) for v, w in outline] for u in (u0, u1)])


def plate_v(f, part, col, outline, v0, v1):
    """A flat piece, its (u, w) outline, v0 to v1 down."""
    emit(part, col, [[f.p(u, v, w) for u, w in outline] for v in (v0, v1)])


def lathe(f, part, col, centre, axis, prof, sides=12):
    """Turned about an axis ("u", "v" or "w") through centre (u, v, w): prof (along, radius)."""
    c = Vector(centre)
    ax = Vector({"u": (1, 0, 0), "v": (0, 1, 0), "w": (0, 0, 1)}[axis])
    e1 = Vector({"u": (0, 1, 0), "v": (0, 0, 1), "w": (1, 0, 0)}[axis])
    e2 = ax.cross(e1)
    rings = []
    for t, r in prof:
        rings.append([f.p(*(c + ax * t + (e1 * math.cos(2 * math.pi * (j + 0.5) / sides) + e2 * math.sin(2 * math.pi * (j + 0.5) / sides)) * r)) for j in range(sides)])
    emit(part, col, rings)


def between(f, part, col, a, b, r, sides=8):
    """A round bar from a to b, in the frame."""
    pa, pb = f.p(*a), f.p(*b)
    d = (pb - pa).normalized()
    e1 = d.orthogonal().normalized()
    e2 = d.cross(e1)
    emit(part, col, [[p + (e1 * math.cos(2 * math.pi * j / sides) + e2 * math.sin(2 * math.pi * j / sides)) * r for j in range(sides)] for p in (pa, pb)])


def actuator(f, part, a, b, r=0.2, split=0.55):
    """A hydraulic ram from a to b, in the frame: a dark barrel, a bright rod, a lug at each end."""
    a, b = Vector(a), Vector(b)
    m = a.lerp(b, split)
    between(f, part, "groove", a, m, r, 10)
    between(f, part, "fr", a.lerp(b, split - 0.06), a.lerp(b, split), r * 1.2, 10)
    between(f, part, "rod", m, b, r * 0.5, 8)
    for q in (a, b):
        lathe(f, part, "fr", q, "u", [(-0.2, r * 1.15), (0.2, r * 1.15)], 8)


# (the Developer 2026-11-09: "the hip joints are poking out the casing"): the pelvis block and journals sized to sit inside the hip armour, which is 25% smaller
HIP_K = 0.76


def hips():
    f = F((0, V("hip").y, 0), (0, -1, 0))
    k = HIP_K
    beam(f, "hips", "fr", [tuple(x * k for x in q) for q in ((-0.85, 0.55, 0.55, 0.35), (-0.45, 0.95, 0.62, 0.25), (0.15, 1.05, 0.66, 0.1), (0.7, 0.7, 0.6, 0.05), (0.93, 0.3, 0.4, 0.1))])
    # the spine's socket on top, turned on a tilt toward the waist
    s = F(V("pelvis") + Vector((0, 0.05, 0.1)), V("waist") - V("pelvis"))
    lathe(s, "hips", "groove", (0, 0, 0.2), "v", [(-0.25, 0.42), (0.08, 0.42), (0.2, 0.3), (0.5, 0.28)], 12)  # slimmed and set back, behind the codpiece plate
    # the cross-beam, right through to the journals
    lathe(f, "hips", "groove", (0, 0, 0), "u", [(-1.5, 0.42 * k), (1.5, 0.42 * k)], 12)


def hip_side(sd):
    f = F((0, V("hip").y, 0), (0, -1, 0))
    x = K["side"]["hip"][0] * sd
    k = HIP_K
    # the journal the thigh turns on, a flange inboard, a stepped cap outboard
    lathe(f, "hips", "fr", (x, 0, 0), "u", [(sd * t * k, r * k) for t, r in ((-0.72, 0.8), (-0.6, 0.8), (-0.6, 0.5), (0.72, 0.5), (0.72, 0.8), (0.86, 0.8), (0.95, 0.66), (0.95, 0.38), (1.02, 0.34))], 16)
    lathe(f, "hips", "intake", (x, 0, 0), "u", [(sd * 1.0 * k, 0.25 * k), (sd * 1.06 * k, 0.25 * k)], 12)


def thigh():
    f = F(V("hip"), V("knee") - V("hip"))
    L = (V("knee") - V("hip")).length
    p = "thigh"
    # the fork round the hip journal
    top = [(-0.72, -0.3), (-0.72, 0.3), (-0.3, 0.72), (0.95, 0.56), (0.95, -0.56), (-0.3, -0.72)]
    for a, b in ((-0.56, -0.34), (0.34, 0.56)):
        plate(f, p, "fr", top, a, b)
    # the beam
    beam(f, p, "fr", [(0.55, 0.56, 0.6), (1.4, 0.62, 0.72), (2.6, 0.58, 0.7), (L - 1.05, 0.46, 0.55), (L - 0.6, 0.44, 0.5)])
    # the fork round the knee
    bot = [(L - 0.82, -0.5), (L - 0.82, 0.5), (L - 0.25, 0.7), (L + 0.58, 0.36), (L + 0.58, -0.36), (L - 0.25, -0.7)]
    for a, b in ((-0.56, -0.34), (0.34, 0.56)):
        plate(f, p, "fr", bot, a, b)
    # dark inset down both flanks
    flank(f, p, "groove", [(1.0, 0.6, 0.67), (1.4, 0.62, 0.72), (2.6, 0.58, 0.7), (L - 1.2, 0.48, 0.57)])
    # rams: front and rear
    actuator(f, p, (0, 0.85, 0.58), (0, L - 0.95, 0.5))  # tucked in, under the slimmer thigh shell
    actuator(f, p, (0, L - 0.95, -0.5), (0, 0.85, -0.58))  # tucked in, under the slimmer thigh shell
    for w in (0.72, -0.72):
        emit(p, "fr", [[f.p(u, 0.85 + v, w * t) for u, v in ((-0.22, -0.2), (0.22, -0.2), (0.22, 0.2), (-0.22, 0.2))] for t in (0.8, 1.0)])


def shin():
    f = F(V("knee"), V("ankle") - V("knee"))
    L = (V("ankle") - V("knee")).length
    p = "shin"
    # the knee: the journal between the thigh's fork, a neck into the beam
    lathe(f, p, "fr", (0, 0, 0), "u", [(-0.32, 0.46), (0.32, 0.46)], 14)
    beam(f, p, "fr", [(0.05, 0.3, 0.4), (0.65, 0.5, 0.62), (1.6, 0.62, 0.82, -0.1), (2.9, 0.5, 0.58, -0.03), (L - 1.25, 0.42, 0.5), (L - 0.75, 0.38, 0.44)])
    # the black pocket behind the knee, its orange-lined plate
    beam(f, p, "intake", [(-0.45, 0.42, 0.42, -0.42), (0.75, 0.46, 0.42, -0.5)])
    hx = lambda r, st=1.45: [(r * math.cos(math.pi / 6 + i * math.pi / 3) * st * 0.62, r * math.sin(math.pi / 6 + i * math.pi / 3) * st) for i in range(6)]
    emit(p, "orange", [[f.p(u, 0.15 + v, w) for u, v in hx(0.42)] for w in (-0.93, -0.96)])
    emit(p, "intake", [[f.p(u, 0.15 + v, w) for u, v in hx(0.32)] for w in (-0.96, -0.99)])
    # the knee's flank: a black disc on the pin, the official art's orange X inset on it
    for sd in (-1, 1):
        lathe(f, p, "intake", (sd * 0.64, 0, 0), "u", [(-0.07, 0.72), (0.07, 0.72)], 16)
        lathe(f, p, "fr", (sd * 0.74, 0, 0), "u", [(-0.05, 0.16), (0.08, 0.16)], 8)
        u0, u1 = sorted((sd * 0.71, sd * 0.74))
        for ang in (0.8, -0.8):
            c, n = math.cos(ang), math.sin(ang)
            q = [(0.56 * c - 0.14 * n, 0.56 * n + 0.14 * c), (0.56 * c + 0.14 * n, 0.56 * n - 0.14 * c), (-0.56 * c + 0.14 * n, -0.56 * n - 0.14 * c), (-0.56 * c - 0.14 * n, -0.56 * n + 0.14 * c)]
            plate(f, p, "orange", q, u0, u1)
    # dark flanks
    flank(f, p, "groove", [(1.1, 0.6, 0.78, -0.08), (1.6, 0.62, 0.82, -0.1), (2.9, 0.5, 0.58, -0.03), (L - 1.5, 0.44, 0.54)])
    # the ankle's yoke, the fork each side of the ball
    k = FS["ankle"]
    beam(f, p, "fr", [(L - 0.8, 0.4, 0.45), (L - 0.58 * k, 0.9 * k, 0.52 * k), (L - 0.42 * k, 0.9 * k, 0.52 * k)])
    fork = [(L - 0.5 * k, -0.48 * k), (L - 0.5 * k, 0.48 * k), (L, 0.62 * k), (L + 0.34 * k, 0.44 * k), (L + 0.34 * k, -0.44 * k), (L, -0.62 * k)]
    for a, b in ((-0.9 * k, -0.66 * k), (0.66 * k, 0.9 * k)):
        plate(f, p, "fr", fork, a, b)
    lathe(f, p, "orange", (0, L - 1.0 * k, 0), "v", [(-0.07, 0.58 * k), (0.07, 0.58 * k)], 12)
    # rams: the heel's tendon behind, a strut before
    actuator(f, p, (0, 1.25, -0.6), (0, L - 0.75, -0.16), 0.16, 0.6)
    actuator(f, p, (0, 1.25, 0.72), (0, L - 1.2, 0.42), 0.15, 0.55)


def foot():
    A0 = Vector((V("ankle").x, V("ankle").y / FS["scale"], V("ankle").z))  # drawn at full size, shrunk at the end
    f = F(A0, (0, -1, 0))
    h = A0.y
    p = "foot"
    ball_w = (V("ankle").z - V("ball").z) / FS["scale"]
    # the ball the shin's fork holds
    lathe(f, p, "intake", (0, 0, 0), "u", [(-0.64, 0.28), (-0.52, 0.5), (-0.2, 0.62), (0.2, 0.62), (0.52, 0.5), (0.64, 0.28)], 12)
    # the sole and the pedestal
    half = [(-1.5, 0.62), (-0.9, 0.95), (0.3, 1.02), (T(ball_w + 0.8), 1.0), (T(ball_w + 1.5), 0.88), (T(ball_w + 2.0), 0.6), (T(ball_w + 2.2), 0.42)]
    tip = half[-1][0]
    for s0 in [(sorted({-1.5, -0.9, tip} | {q[0] for q in FS["sole"] if -1.5 < q[0] < tip}))]:
        emit(p, "groove", [[f.p(x, h - y - U(w0), w0) for x, y in ((-interp(half, w0), 0.0), (interp(half, w0), 0.0), (interp(half, w0), 0.26), (-interp(half, w0), 0.26))] for w0 in s0])
    beam(f, p, "fr", [(0.32, 0.46, 0.52, 0.0), (0.62, 0.62, 0.72, -0.04), (h - 0.86, 0.75, 0.9, -0.08)])
    # the rails along each side
    rail = [(h - 0.26 - U(w0), w0) for w0 in (-1.4, -0.55, 0.1, 0.7, ball_w + 0.05)] + [(0.92, ball_w + 0.05), (0.62, 0.2), (0.82, -1.25)]
    for a, b in ((-0.95, -0.75), (0.75, 0.95)):
        plate(f, p, "fr", rail, a, b)
    # the heel block and spur
    beam(f, p, "fr", [(h - 0.95, 0.5, 0.26, -1.22), (h - 0.26, 0.62, 0.32, -1.3)])
    # the instep plate and its orange port (the official art's round detail)
    plate(f, p, "groove", [(0.8, 0.62), (1.16, ball_w + 0.02), (1.4, ball_w + 0.02), (1.1, 0.62)], -0.62, 0.62)
    lathe(f, p, "orange", (0, 0.92, 0.86), "v", [(-0.1, 0.27), (0.1, 0.27)], 12)
    lathe(f, p, "intake", (0, 0.92, 0.86), "v", [(-0.13, 0.17), (0.0, 0.17)], 10)
    # the forefoot: one shaped piece, broad at the ball, tapering low to the tip (w, half width, height off the ground)
    def ring(w0, a, t):
        w1 = T(w0)
        lift = U(w1)
        t1 = t + (lift if w1 > T(2.54) else 0.0)
        low = 0.26 + lift
        return [f.p(x, h - y, w1) for x, y in ((-a, low), (a, low), (a, low + (t1 - low) * 0.55), (a * 0.72, t1), (-a * 0.72, t1), (-a, low + (t1 - low) * 0.55))]

    emit(p, "fr", [ring(ball_w - 0.05, 0.93, 0.85), ring(ball_w + 0.8, 0.97, 0.72), ring(ball_w + 1.5, 0.85, 0.52), ring(ball_w + 2.0, 0.57, 0.38), ring(ball_w + 2.15, 0.4, 0.32)])


def rib(f, part, col, v, a, b, h=0.13):
    """A collar round a column: v its middle, half width a, half depth b."""
    beam(f, part, col, [(v - h, a * 0.82, b * 0.82), (v - h * 0.45, a, b), (v + h * 0.45, a, b), (v + h, a * 0.82, b * 0.82)])


def spine():
    # the column runs down inside the waist casing, not along the line to the pelvis, which leaves it out the front
    end = Vector((0.0, V("pelvis").y, 0.4))
    f = F(V("waist"), end - V("waist"))
    L = (end - V("waist")).length
    p = "spine"
    # the core column, three collars round it, narrowest under the chest
    beam(f, p, "groove", [(-0.02, 0.36, 0.34), (L + 0.2, 0.42, 0.4)])
    for v, a, b in ((0.2, 0.36, 0.34), (0.55, 0.4, 0.36), (0.9, 0.42, 0.38)):  # inside the waist casing
        rib(f, p, "fr", v, a, b)
    # the black diamond and round port on the back of the waist (the official rear view)


def chest():
    f = F(V("collar"), V("waist") - V("collar"))
    L = (V("waist") - V("collar")).length
    p = "chest"
    # the core: broad at the shoulders' level, tapering to the waist
    beam(f, p, "fr", [(0.6, 1.15, 0.72, 0.05), (0.95, 1.3, 0.92, 0.1), (1.7, 1.2, 0.85, 0.1), (2.4, 0.72, 0.62, 0.05), (L + 0.02, 0.54, 0.48)])
    flank(f, p, "groove", [(0.6, 1.15, 0.7, 0.05), (0.95, 1.3, 0.92, 0.1), (1.7, 1.2, 0.85, 0.1), (2.2, 0.86, 0.66, 0.07)])
    # the cockpit block on the front, its dark hatch
    emit(p, "groove", [[f.p(u, v, w) for u, v in ((-0.72, 0.7), (0.72, 0.7), (0.85, 0.95), (0.6, 1.75), (-0.6, 1.75), (-0.85, 0.95))] for w in (0.8, 1.08)])
    emit(p, "intake", [[f.p(u, v, w) for u, v in ((-0.56, 0.78), (0.56, 0.78), (0.66, 0.95), (0.46, 1.6), (-0.46, 1.6), (-0.66, 0.95))] for w in (1.0, 1.11)])
    # the backbone down the rear
    beam(f, p, "groove", [(0.0, 0.3, 0.2, -0.62), (0.95, 0.32, 0.2, -0.88), (1.7, 0.32, 0.2, -0.8), (2.4, 0.26, 0.18, -0.5)])
    # the cup on the waist, the seat for the neck, the cross-shaft the collar bones turn on
    lathe(f, p, "groove", (0, L, 0), "v", [(-0.2, 0.55), (0.0, 0.6), (0.06, 0.42)], 12)
    lathe(f, p, "groove", (0, -0.2, 0), "v", [(-0.12, 0.5), (0.02, 0.5)], 12)
    lathe(f, p, "groove", (0, 0, 0), "u", [(-0.7, 0.46), (0.7, 0.46)], 12)  # shorter: the shoulders no longer hang off it


def clav():
    f = F.across(V("clav_root"), V("shoulder") - V("clav_root"))
    # a sleeve on the cross-shaft, a neck, the cup the shoulder's ball sits in
    L = (V("shoulder") - V("clav_root")).length
    lathe(f, "clav", "groove", (0, 0, 0), "u", [(0.0, 0.5), (L - 0.7, 0.5)], 8)
    lathe(f, "clav", "fr", (0, 0, 0), "u", [(L - 0.72, 0.42), (L - 0.58, 0.44), (L - 0.4, 0.46)], 14)  # slim enough to stay inside the pauldron


def arm():
    f = F(V("arm_root"), V("elbow") - V("arm_root"))
    g = F(V("shoulder"), V("elbow") - V("arm_root"))   # the ball stays on the shoulder; the arm joins it further out
    L = (V("elbow") - V("arm_root")).length
    p = "arm"
    # the ball in the collar's cup; the stub outboard the pauldron will hang on
    lathe(g, p, "intake", (0, 0, 0), "u", [(-0.62, 0.3), (-0.5, 0.52), (-0.2, 0.66), (0.2, 0.66), (0.5, 0.52), (0.62, 0.3)], 12)
    lathe(g, p, "fr", (0, 0, 0), "u", [(0.58, 0.34), (1.0, 0.34), (1.0, 0.5), (1.12, 0.5), (1.18, 0.4)], 12)
    beam(f, p, "fr", [(0.1, 0.3, 0.35), (0.85, 0.48, 0.3), (1.4, 0.52, 0.27), (L - 0.85, 0.4, 0.27), (L - 0.5, 0.38, 0.27)])  # flat at the front, clear of the channel in the casing
    bot = [(L - 0.62, -0.38), (L - 0.62, 0.38), (L - 0.15, 0.52), (L + 0.42, 0.28), (L + 0.42, -0.28), (L - 0.15, -0.52)]
    for a, b in ((-0.44, -0.27), (0.27, 0.44)):
        plate(f, p, "fr", bot, a, b)
    flank(f, p, "groove", [(1.0, 0.5, 0.44), (1.4, 0.52, 0.44), (L - 1.0, 0.42, 0.42)])
    actuator(f, p, (0, L - 0.75, -0.48), (0, 0.85, -0.36), 0.15)


def fore():
    f = F(V("elbow"), V("wrist") - V("elbow"))
    L = (V("wrist") - V("elbow")).length
    p = "fore"
    lathe(f, p, "fr", (0, 0, 0), "u", [(-0.25, 0.36), (0.25, 0.36)], 14)
    beam(f, p, "fr", [(0.05, 0.24, 0.3), (0.5, 0.36, 0.48), (1.05, 0.42, 0.5, -0.02), (1.9, 0.3, 0.5), (L - 0.55, 0.28, 0.36), (L - 0.32, 0.28, 0.34)])  # slimmer, inside the forearm plank
    # the black pocket behind the elbow, a black disc on the pin each side
    beam(f, p, "intake", [(-0.3, 0.3, 0.26, -0.2), (0.55, 0.33, 0.26, -0.22)])  # tucked inside the forearm casing's back
    for sd in (-1, 1):
        lathe(f, p, "intake", (sd * 0.44, 0, 0), "u", [(-0.05, 0.42), (0.05, 0.42)], 14)
    flank(f, p, "groove", [(0.8, 0.4, 0.5, -0.02), (1.05, 0.42, 0.5, -0.02), (1.9, 0.3, 0.5), (L - 0.8, 0.28, 0.4)])
    # the wrist's yoke and orange band
    beam(f, p, "fr", [(L - 0.5, 0.28, 0.3), (L - 0.38, 0.38, 0.36), (L - 0.28, 0.38, 0.36)])
    fork = [(L - 0.35, -0.3), (L - 0.35, 0.3), (L, 0.38), (L + 0.22, 0.26), (L + 0.22, -0.26), (L, -0.38)]
    for a, b in ((-0.38, -0.31), (0.31, 0.38)):  # inside the forearm casing
        plate(f, p, "fr", fork, a, b)
    lathe(f, p, "orange", (0, L - 0.62, 0), "v", [(-0.05, 0.27), (0.05, 0.27)], 12)  # inside the forearm plank now
    actuator(f, p, (0, 0.75, -0.4), (0, L - 0.5, -0.38), 0.13, 0.6)  # both rams tucked inside the slender forearm casing
    actuator(f, p, (0, 0.75, 0.4), (0, L - 0.7, 0.4), 0.11, 0.55)


def hand():
    f = F(V("wrist"), V("hand_tip") - V("wrist"))
    p = "hand"
    beam(f, p, "fr", [(-0.1, 0.2, 0.3), (0.45, 0.24, 0.42), (0.95, 0.22, 0.48), (1.05, 0.16, 0.44)])
    lathe(f, p, "groove", (0, 1.0, 0), "w", [(-0.46, 0.14), (0.46, 0.14)], 8)
    # four fingers and a thumb, one rigid piece, loosely curled toward the palm (inboard)
    for w, k in ((0.33, 1.0), (0.11, 1.06), (-0.11, 1.0), (-0.33, 0.85)):
        q = [(0, 1.02, w), (-0.04, 1.02 + 0.34 * k, w), (-0.16, 1.02 + 0.64 * k, w), (-0.34, 1.02 + 0.84 * k, w)]
        for a, b, r in zip(q, q[1:], (0.095, 0.085, 0.075)):
            between(f, p, "groove", a, b, r, 6)
    q = [(0, 0.4, 0.42), (-0.06, 0.72, 0.66), (-0.16, 0.98, 0.72)]
    for a, b, r in zip(q, q[1:], (0.1, 0.085)):
        between(f, p, "groove", a, b, r, 6)


def head():
    f = F(V("head_top"), V("collar") - V("head_top"))
    L = (V("collar") - V("head_top")).length
    p = "head"
    # the neck: a column and three collars
    beam(f, p, "groove", [(0.7, 0.24, 0.26), (L + 0.05, 0.3, 0.32)])
    for v, a in ((1.05, 0.36), (1.32, 0.4), (1.59, 0.44)):
        rib(f, p, "fr", v, a, a, 0.1)


hips()
hip_side(1)
hip_side(-1)
thigh()
shin()
foot()
spine()
chest()
head()
clav()
arm()
fore()
hand()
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
        if part == "shin":
            for i, q in enumerate(vs):
                r = q - KN
                a, v, b = r.dot(u), r.dot(d), r.dot(w)
                k = interp(wide, v)
                v2 = v * kv if v <= 1.95 else edge + (v - 1.95) * (L - edge) / (L - 1.95)
                vs[i] = KN + u * (a * k) + d * v2 + w * (b * k)


_shin_back(V("knee"), V("ankle"))
ANKX, ANKZ = V("ankle").x, V("ankle").z
# the whole foot, drawn full size above, shrunk about the ground under the ankle (the Developer 2026-11-09: 25% smaller)
for (part, col), (vs, fs) in MESH.items():
    if part == "foot":
        for i, q in enumerate(vs):
            vs[i] = Vector((ANKX + (q.x - ANKX) * FS["scale"], q.y * FS["scale"], ANKZ + (q.z - ANKZ) * FS["scale"]))

# ---- the machine's left: the same pieces, mirrored
SIDED = ("thigh", "shin", "foot", "clav", "arm", "fore", "hand")
for (part, col), (vs, fs) in list(MESH.items()):
    if part in SIDED:
        MESH[(part + "r", col)] = (vs, fs)
        MESH[(part + "l", col)] = ([Vector((-v.x, v.y, v.z)) for v in vs], [tuple(reversed(x)) for x in fs])
        del MESH[(part, col)]
ORIG = {"hips": V("pelvis"), "thighr": V("hip"), "shinr": V("knee"), "footr": V("ankle"), "spine": V("pelvis"), "chest": V("waist"), "head": V("collar"),
        "clavr": V("clav_root"), "armr": V("shoulder"), "forer": V("elbow"), "handr": V("wrist")}
for k in ("thigh", "shin", "foot", "clav", "arm", "fore", "hand"):
    o = ORIG[k + "r"]
    ORIG[k + "l"] = Vector((-o.x, o.y, o.z))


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
    m = bpy.data.materials.new("mat_" + k)
    m.diffuse_color = (*c, 1.0)
    m.use_nodes = True
    n = m.node_tree.nodes.get("Principled BSDF")
    if n:
        n.inputs["Base Color"].default_value = (*c, 1.0)
        n.inputs["Roughness"].default_value = 0.35 if k == "rod" else 0.65
        n.inputs["Metallic"].default_value = 0.6 if k in ("fr", "rod") else 0.1
    mats[k] = m
tris = {}
for (part, col), (vs, fs) in MESH.items():
    me = bpy.data.meshes.new(part + "_" + col)
    o0 = ORIG[part]
    me.from_pydata([tuple(to_blender(v - o0)) for v in vs], [], fs)
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    me.update()
    me.materials.append(mats[col])
    ob = bpy.data.objects.new(part + "_" + col, me)
    ob.location = to_blender(o0)
    bpy.context.collection.objects.link(ob)
    me.calc_loop_triangles()
    tris[part] = tris.get(part, 0) + len(me.loop_triangles)
print("FRAME tris", tris, "total", sum(tris.values()))
os.makedirs(os.path.join(OUT, "src"), exist_ok=True)
bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, "kagerou_frame.glb"), export_format="GLB", export_cameras=False, export_lights=False)
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, "src", "kagerou_frame.blend"))

args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
if "--render" in args:
    D = args[args.index("--render") + 1]
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_WORKBENCH"
    sh = scene.display.shading
    sh.light, sh.color_type, sh.show_cavity, sh.show_shadows = "STUDIO", "MATERIAL", True, False
    sh.cavity_type = "BOTH"
    sh.show_object_outline = True
    sh.background_type = "VIEWPORT"
    sh.background_color = (0.62, 0.63, 0.65)
    scene.render.resolution_x, scene.render.resolution_y = 900, 1100
    cd = bpy.data.cameras.new("c")
    cam = bpy.data.objects.new("c", cd)
    scene.collection.objects.link(cam)
    scene.camera = cam
    cd.sensor_fit = "VERTICAL"

    def shot(name, loc, look, ortho=None, res=(900, 1100)):
        scene.render.resolution_x, scene.render.resolution_y = res
        cd.type = "ORTHO" if ortho else "PERSP"
        if ortho:
            cd.ortho_scale = ortho
        else:
            cd.lens = 55
        cam.location = loc
        cam.rotation_euler = (Vector(look) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
        scene.render.filepath = os.path.join(D, name + ".png")
        bpy.ops.render.render(write_still=True)

    c = (0, 0, 9.2)
    shot("front", (0, 60, 9.2), c, 19.6)
    shot("side", (-60, 0, 9.2), c, 19.6)
    shot("back", (0, -60, 9.2), c, 19.6)
    shot("q_front", (-24, 36, 14), (0, 0, 9))
    shot("q_back", (24, -36, 14), (0, 0, 9))
    shot("c_chest", (-6, 11, 18), (0.6, 0, 15), None, (1100, 900))
    shot("c_waist", (-5, -9, 15), (0, 0, 13.6), None, (1100, 900))
    shot("c_arm", (15, 8, 14), (3.4, -0.6, 12.6), None, (1100, 900))
    shot("c_hand", (7.5, 6, 10), (4.5, -0.2, 9.6), None, (1100, 900))
