"""The heavy bombers and their bombs (scripts/bombing.gd draws them: the heavies over the herds and LASERJAGD's carpet
stream), v2 (2026-10-25). The Developer on the trailer's bomb run: one bomber dropping a single bomb "looks like it's
doing a poo". v1 was a GDScript SurfaceTool builder (Bombing._bomber_body) and a plain CylinderMesh bomb; this builds
both in Blender: the same four-engined bomber (same size, same frame: the formation, contrails and cameras fit as
before), cleaner and readable from a chase camera 150 m behind it (a rounder lofted fuselage, the glazed nose,
tapered wings with dihedral and four nacelles with spinners and props, the fin and tailplanes, the bomb bay OPEN:
its doors hanging down either side of the dark bay the stick falls out of), a far LOD, and a proper general-purpose
bomb (ogive nose, body, tail cone and box fins) for the stick.

  blender -b --factory-startup --python tools/blender/bombers.py

Out: assets/aircraft/bombers.glb: objects "bomber" (near), "bomber_far" (the LOD past ~2.5 km), "bomber_glow" (the
four exhaust glows, drawn unshaded) and "bomb"; assets/aircraft/src/bombers.blend.
FRAME: Godot's (x right, y up, -z the NOSE), metres; the bomber's origin at its centre of the fuselage (as v1), the
bomb's at its middle, nose to -z (Bombing's falling-bomb shader turns -z along its velocity).
Per vertex: COLOR the paint (linear), with a little baked light (lighter on top, darker underneath).
"""
import math
import os
import sys

import bpy
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import lowpoly_lib as L  # noqa: E402
from lowpoly_lib import V  # noqa: E402

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "assets", "aircraft")
GLB = os.path.join(OUT, "bombers.glb")
BLEND = os.path.join(OUT, "src", "bombers.blend")

# --- paint (sRGB design colours) -------------------------------------------------------------------------------------
GREY = (0.47, 0.49, 0.47)
BELLY = (0.6, 0.62, 0.61)
DARK = (0.17, 0.18, 0.17)
BAY = (0.05, 0.05, 0.05)
GLASS = (0.1, 0.14, 0.18)
RED = (0.66, 0.09, 0.07)
WHITE = (0.86, 0.86, 0.83)
PROP = (0.09, 0.09, 0.09)
BOMB_OD = (0.27, 0.3, 0.2)
BOMB_BAND = (0.75, 0.62, 0.15)


def shade(c, pts):
    n = L.newell(pts)
    s = 0.84 + 0.16 * max(n.y, 0.0)
    if n.y < -0.5:
        s *= 0.8
    lin = L.srgb(c)
    return (lin[0] * s, lin[1] * s, lin[2] * s)


def Q(m, pts, c, smooth=False):
    pts = [Vector(p) for p in pts]
    m.face(pts, None, (0.0, 0.0), shade(c, pts), smooth)


def loft_z(m, rings, sides, col_fn, off=V(0, 0, 0), smooth=True, cap_front=False, cap_back=False):
    """Rings along z ([z, radius, y offset, x squash]), nose first (-z), each face coloured col_fn(z, angle)."""
    pts = []
    for r in rings:
        sq = r[3] if len(r) > 3 else 1.0
        ring = []
        for j in range(sides):
            a = math.tau * j / sides
            ring.append(off + V(math.cos(a) * r[1] * sq, math.sin(a) * r[1] + r[2], r[0]))
        pts.append(ring)
    for i in range(len(rings) - 1):
        a, b = pts[i], pts[i + 1]
        for j in range(sides):
            j1 = (j + 1) % sides
            am = math.tau * (j + 0.5) / sides
            zm = (rings[i][0] + rings[i + 1][0]) * 0.5
            # (seen from outside, counter-clockwise: the angle runs +x -> +y, the rings toward +z)
            Q(m, [a[j], a[j1], b[j1], b[j]], col_fn(zm, am), smooth)
    if cap_front:
        Q(m, list(reversed(pts[0])), col_fn(rings[0][0], 0.0))
    if cap_back:
        Q(m, list(pts[-1]), col_fn(rings[-1][0], 0.0))


def wing(m, root, tip, c0, c1, t0, t1, col, flip=False):
    """A tapered slab from root (leading edge, centre of its thickness) to tip; chords c0 / c1 (toward +z),
    thicknesses t0 / t1; the leading edge rounded a little (a diamond-ish section: 6 points)."""
    def sec(p, c, t):
        return [p + V(0, 0, 0), p + V(0, t * 0.5, c * 0.25), p + V(0, t * 0.3, c * 0.7), p + V(0, 0, c),
                p + V(0, -t * 0.3, c * 0.7), p + V(0, -t * 0.4, c * 0.25)]
    r = sec(root, c0, t0)
    t = sec(tip, c1, t1)
    n = len(r)
    for k in range(n):
        k1 = (k + 1) % n
        quad = [r[k], t[k], t[k1], r[k1]]
        if flip:
            quad.reverse()
        Q(m, quad, col)
    cap = list(t) if not flip else list(reversed(t))
    Q(m, list(reversed(cap)), col)


def fin(m, root, tip, c0, c1, th, col):
    h = th * 0.5
    r = [root + V(0, 0, 0), root + V(h, 0, c0 * 0.3), root + V(0, 0, c0), root + V(-h, 0, c0 * 0.3)]
    t = [tip + V(0, 0, 0), tip + V(h * 0.6, 0, c1 * 0.3), tip + V(0, 0, c1), tip + V(-h * 0.6, 0, c1 * 0.3)]
    for k in range(4):
        k1 = (k + 1) % 4
        Q(m, [r[k], r[k1], t[k1], t[k]], col)
    Q(m, list(t), col)


def disc(m, c, r, n, nrm, col, rings=None):
    """A flat n-gon at c facing nrm (rings: [(radius, colour), ...] outer first, each lifted a hair)."""
    nrm = Vector(nrm).normalized()
    u = nrm.cross(V(0, 0, -1) if abs(nrm.z) < 0.9 else V(1, 0, 0)).normalized()
    v = nrm.cross(u)
    for i, (rr, cc) in enumerate(rings or [(r, col)]):
        lift = nrm * (0.012 * (i + 1))
        pts = [Vector(c) + lift + (u * math.cos(math.tau * k / n) + v * math.sin(math.tau * k / n)) * rr for k in range(n)]
        Q(m, pts, cc)


def roundel(m, c, r, nrm):
    disc(m, c, r, 14, nrm, RED, rings=[(r * 1.3, WHITE), (r, RED)])


# --- the bomber ------------------------------------------------------------------------------------------------------

# The fuselage, nose (-z) to tail: [z, radius, y offset, x squash] (v1's stations, rounder, with more of them).
FUS = [[-18.6, 0.12, 0.45], [-18.2, 0.75, 0.32], [-17.4, 1.35, 0.2], [-16.2, 1.85, 0.1], [-14.6, 2.12, 0.04],
       [-12.0, 2.22, 0.0], [-6.0, 2.25, 0.0], [2.0, 2.22, 0.02], [7.0, 2.05, 0.15], [10.5, 1.7, 0.45],
       [13.5, 1.25, 0.8], [16.0, 0.8, 1.1], [17.8, 0.45, 1.25], [18.7, 0.18, 1.3]]
BAY_Z = (-6.5, 4.5)  # the bomb bay along the belly
BAY_W = 0.95


def fus_col(z, a):
    s = math.sin(a)
    if z < -15.6 and s > -0.25:
        return GLASS  # the glazed nose
    if -15.6 <= z < -13.0 and s > 0.55:
        return GLASS  # the cockpit's windscreen over it
    if z > 17.4:
        return GLASS  # the tail gunner's glazing
    if BAY_Z[0] < z < BAY_Z[1] and s < -0.93:
        return BAY  # the open bay (the doors hang either side, below)
    return BELLY if s < -0.45 else GREY


def bomber(far=False):
    m = L.Model("bomber_far" if far else "bomber")
    sides = 6 if far else 14
    rings = FUS if not far else [FUS[0], FUS[3], FUS[6], FUS[8], FUS[10], FUS[13]]
    loft_z(m, rings, sides, fus_col, smooth=not far)
    for sd in (-1.0, 1.0):
        fl = sd < 0
        # Wings: high on the fuselage, a touch of sweep and dihedral; the inner and outer panels.
        wr = V(sd * 1.9, 0.9, -3.2)
        wm = V(sd * 11.0, 1.25, -1.6)
        wt = V(sd * 23.2, 1.9, 0.9)
        if far:
            wing(m, wr, wt, 7.6, 2.6, 0.9, 0.3, GREY, flip=fl)
        else:
            wing(m, wr, wm, 7.6, 5.0, 0.95, 0.6, GREY, flip=fl)
            wing(m, wm, wt, 5.0, 2.6, 0.6, 0.28, GREY, flip=fl)
        # Tailplanes
        wing(m, V(sd * 1.0, 1.35, 13.4), V(sd * 8.6, 1.55, 15.6), 3.8, 1.7, 0.42, 0.18, GREY, flip=fl)
        if not far:
            roundel(m, V(sd * 16.0, 1.62 + 0.04, 0.7), 1.25, V(0, 1, 0))  # (on top of the outer panel)
            roundel(m, V(sd * 16.0, 1.18, 0.7), 1.25, V(0, -1, 0))  # (under it)
        # The four nacelles: under the wing's leading edge, a spinner and the props in front.
        for k in range(2):
            x = sd * (6.2 + k * 7.4)
            zl = -2.6 + abs(x) * 0.07
            yy = 0.55 + abs(x) * 0.03
            if far:
                loft_z(m, [[zl - 3.6, 0.55, 0.0], [zl - 3.0, 0.85, 0.0], [zl + 2.6, 0.55, 0.0]], 4,
                       lambda _z, _a: DARK, off=V(x, yy, 0.0), smooth=False)
                continue
            loft_z(m, [[zl - 4.1, 0.25, 0.0], [zl - 3.8, 0.7, 0.0], [zl - 3.2, 0.92, 0.0], [zl + 0.8, 0.95, -0.05],
                       [zl + 3.0, 0.62, 0.05], [zl + 4.2, 0.2, 0.12]], 8,
                   lambda z, a, zl=zl: DARK if z < zl - 3.7 else GREY, off=V(x, yy, 0.0))
            loft_z(m, [[zl - 4.75, 0.02, 0.0], [zl - 4.45, 0.22, 0.0], [zl - 4.1, 0.3, 0.0]], 6,
                   lambda _z, _a: DARK, off=V(x, yy, 0.0))  # the spinner
            # The props: four thin blades on the spinner (v1 of this had a dark disc for the blur: from behind it
            # read as a wheel), each a twisted thin slab, both faces.
            c = V(x, yy, zl - 4.3)
            for b in range(4):
                a = math.tau * b / 4 + (0.4 if sd > 0 else 1.1) + k * 0.5
                d = V(math.cos(a), math.sin(a), 0.0)
                s = V(-d.y, d.x, 0.0)
                blade = [c + d * 0.25 + s * 0.16, c + d * 2.05 + s * 0.09 + V(0, 0, 0.06), c + d * 2.05 - s * 0.09 - V(0, 0, 0.06),
                         c + d * 0.25 - s * 0.16]
                Q(m, blade, PROP)
                Q(m, list(reversed(blade)), PROP)
        if not far:
            # The bomb-bay door on this side: hinged at the bay's edge, hanging open (down and out).
            hz0, hz1 = BAY_Z[0] + 0.2, BAY_Z[1] - 0.2
            hy = -2.18
            hx = sd * BAY_W
            ox = sd * (BAY_W + 0.55)
            oy = hy - 1.15
            door = [V(hx, hy, hz0), V(hx, hy, hz1), V(ox, oy, hz1), V(ox, oy, hz0)]
            if fl:
                door.reverse()
            Q(m, door, BELLY)
            Q(m, list(reversed(door)), DARK)  # (its inside)
    # The fin and its flash, the bay's dark roof seen through the open doors.
    fin(m, V(0, 1.9, 10.8), V(0, 9.0, 16.6), 6.6, 2.6, 0.5, GREY)
    if not far:
        for sd in (-1.0, 1.0):
            x = sd * 0.27
            pts = [V(x, 4.6, 14.3), V(x, 4.6, 16.2), V(x, 6.5, 16.9), V(x, 6.5, 15.0)]
            Q(m, pts if sd > 0 else list(reversed(pts)), RED)
        Q(m, [V(-BAY_W, -1.2, BAY_Z[0]), V(BAY_W, -1.2, BAY_Z[0]), V(BAY_W, -1.2, BAY_Z[1]), V(-BAY_W, -1.2, BAY_Z[1])], BAY)
    return m


def bomber_glow():
    m = L.Model("bomber_glow")
    for sd in (-1.0, 1.0):
        for k in range(2):
            x = sd * (6.2 + k * 7.4)
            zl = -2.6 + abs(x) * 0.07
            yy = 0.55 + abs(x) * 0.03
            disc(m, V(x + sd * 0.55, yy - 0.35, zl + 1.2), 0.32, 8, V(0, 0, 1), (1.0, 1.0, 1.0))
    return m


# --- the bomb --------------------------------------------------------------------------------------------------------

def bomb():
    """A general-purpose bomb, 3.0 m nose to fins, 0.6 m across: an ogive nose, the body with its yellow band, the
    tail cone and a box of four fins."""
    m = L.Model("bomb")
    rings = [[-1.5, 0.04, 0.0], [-1.38, 0.17, 0.0], [-1.15, 0.26, 0.0], [-0.8, 0.3, 0.0], [0.45, 0.3, 0.0],
             [1.05, 0.17, 0.0], [1.25, 0.1, 0.0]]
    loft_z(m, rings, 8, lambda z, a: BOMB_BAND if -0.95 < z < -0.75 else BOMB_OD, smooth=True, cap_back=True)
    # The fins: four plates in a + round the tail cone, joined at their tips by the box ring.
    for k in range(4):
        a = math.tau * k / 4 + math.pi / 4
        d = V(math.cos(a), math.sin(a), 0.0)
        p = [d * 0.12 + V(0, 0, 0.95), d * 0.42 + V(0, 0, 0.95), d * 0.42 + V(0, 0, 1.5), d * 0.1 + V(0, 0, 1.4)]
        Q(m, p, BOMB_OD)
        Q(m, list(reversed(p)), BOMB_OD)
    sq = [V(math.cos(math.tau * k / 4 + math.pi / 4), math.sin(math.tau * k / 4 + math.pi / 4), 0) * 0.42 for k in range(4)]
    for k in range(4):
        k1 = (k + 1) % 4
        band = [sq[k] + V(0, 0, 1.2), sq[k1] + V(0, 0, 1.2), sq[k1] + V(0, 0, 1.5), sq[k] + V(0, 0, 1.5)]
        Q(m, band, BOMB_OD)
        Q(m, list(reversed(band)), DARK)
    return m


def main():
    L.reset_scene()
    obs = []
    for m in (bomber(False), bomber(True), bomber_glow(), bomb()):
        ob = m.build(merge=1e-4)
        if m.name in ("bomber", "bomb"):
            ob.data.set_sharp_from_angle(angle=math.radians(40.0))
        obs.append(ob)
        print("BOMBERS %-12s %5d tris" % (m.name, m.tris()))
    os.makedirs(os.path.dirname(BLEND), exist_ok=True)
    gd = os.path.join(os.path.dirname(BLEND), ".gdignore")
    if not os.path.exists(gd):
        open(gd, "w").close()
    bpy.ops.wm.save_as_mainfile(filepath=BLEND)
    L.export(obs, GLB)
    print("BOMBERS wrote", GLB)


main()
