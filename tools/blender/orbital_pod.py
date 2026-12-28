"""THE ORBITAL DIVERS' REENTRY SHELL (the Developer 2026-12-13: "a UN orbital diver squad, 4 Aces that deploy from high up in entry
drop pods (the pods blow apart before landing and smash into the ground as a weapon in their own right)"; then the shape, from the
Developer's reference sheet "REENTRY SHELL": "this is the reentry shell with tSF inside"): a tall slab-sided case round a standing TSF,
its front leaning out toward the foot, its back cut away in a diagonal to a split toe, a railed spine down the back, the bells on a plate
on top. It flies toe down; a few hundred metres up the bolts blow and it comes apart into the sheet's own pieces (scripts/orbital_divers.gd).

blender -b --python tools/blender/orbital_pod.py -- [out.glb] [--shots=<dir>]
  Writes assets/orbital/orbital_pod.glb (+ orbital_pod_albedo.png, one bake), at its real size (metres, game axes: y up, the front at
  -z, the toe's tip at y 0), each part its own object about its own middle (PIVOT), so each tumbles about itself:
    "crown"  the top of the case, the plate and the bells      "spine"  the back wall, its rails, truss and clamp
    "plate_l", "plate_r"  the two long front plates, each round its corner      "toe"  the foot and its heat shield
    "side_lu", "side_ll", "side_ru", "side_rl"  the four smaller panels behind them (left / right, upper / lower; the viewer's left is +x)
"""
import bmesh
import bpy
import math
import os
import sys
import numpy as np
from mathutils import Vector

a = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
OUT = next((x for x in a if not x.startswith("--")), os.path.join(ROOT, "assets", "orbital", "orbital_pod.glb"))
SHOTS = next((x.split("=", 1)[1] for x in a if x.startswith("--shots=")), "")
os.makedirs(os.path.dirname(OUT), exist_ok=True)
TEX = 1024

THICK = 0.5
TOP = 26.0
# the case's section up its height: (y, front z, back z, half width); straight between
PROF = [(0.0, -5.0, -2.4, 3.9), (3.0, -6.9, 0.6, 4.9), (8.5, -6.3, 6.0, 4.9), (TOP, -4.7, 6.0, 4.9)]
CF, CB = 0.35, 1.3  # m: the front corners' chamfer, the back ones' (the spine's own faces)

C_SHIELD = (0.10, 0.085, 0.08)
C_TILE = (0.16, 0.135, 0.12)
C_CHAR = (0.30, 0.15, 0.07)
C_PANEL = (0.68, 0.69, 0.71)
C_PANEL2 = (0.46, 0.48, 0.51)
C_INNER = (0.28, 0.30, 0.32)
C_RIB = (0.20, 0.21, 0.23)
C_UN = (0.10, 0.34, 0.68)  # the UN's blue
C_WHITE = (0.86, 0.87, 0.88)
C_YEL = (0.86, 0.62, 0.08)
C_BLACK = (0.05, 0.05, 0.055)
C_METAL = (0.33, 0.34, 0.37)
C_SOOT = (0.03, 0.03, 0.03)
KIND = {C_PANEL: "paint", C_PANEL2: "paint", C_UN: "paint", C_WHITE: "paint", C_YEL: "paint", C_TILE: "paint", C_SHIELD: "paint", C_CHAR: "paint",
        C_INNER: "metal", C_RIB: "metal", C_METAL: "metal"}
PIVOT = {"crown": (0, 23.5, 0.5), "spine": (0, 15.0, 6.0), "plate_l": (3.6, 13.5, -4.6), "plate_r": (-3.6, 13.5, -4.6), "toe": (0, 4.0, -2.5),
         "side_lu": (4.6, 18.2, 2.2), "side_ll": (4.6, 12.0, 2.2), "side_ru": (-4.6, 17.8, 2.2), "side_rl": (-4.6, 11.8, 2.2)}
PARTS = list(PIVOT)

bpy.ops.wm.read_factory_settings(use_empty=True)
BM = bmesh.new()
COL = BM.loops.layers.color.new("Col")
PART = BM.faces.layers.int.new("part")


def bl(p):
    return (p[0], -p[2], p[1])


def hull(pts, c, part, inner=None, c_in=C_INNER, c_edge=C_RIB):
    """A convex solid. inner: the points on its inside face (a plate's: that face takes c_in, its edges c_edge)."""
    tb = bmesh.new()
    lay = tb.verts.layers.int.new("in")
    vs = []
    for i, p in enumerate(pts):
        v = tb.verts.new(bl(p))
        v[lay] = 1 if inner is not None and i in inner else 0
        vs.append(v)
    res = bmesh.ops.convex_hull(tb, input=vs)
    bmesh.ops.delete(tb, geom=list({e for e in res["geom_interior"] + res["geom_unused"] if isinstance(e, bmesh.types.BMVert)}), context="VERTS")
    bmesh.ops.dissolve_limit(tb, angle_limit=0.01, verts=tb.verts[:], edges=tb.edges[:])
    bmesh.ops.recalc_face_normals(tb, faces=tb.faces[:])
    m = {v: BM.verts.new(v.co) for v in tb.verts}
    for f in tb.faces:
        n_in = sum(v[lay] for v in f.verts)
        fc = c if inner is None or n_in == 0 else (c_in if n_in == len(f.verts) else c_edge)
        nf = BM.faces.new([m[v] for v in f.verts])
        nf[PART] = PARTS.index(part)
        for lp in nf.loops:
            lp[COL] = (*fc, 1.0)
    tb.free()


def box(x0, x1, y0, y1, z0, z1, c, part):
    hull([(x, y, z) for x in (x0, x1) for y in (y0, y1) for z in (z0, z1)], c, part)


def bar(p, q, r, c, part):
    p, q = Vector(p), Vector(q)
    d = (q - p).normalized()
    u = d.cross(Vector((0, 0, 1)) if abs(d.z) < 0.9 else Vector((1, 0, 0))).normalized() * r
    v = d.cross(u).normalized() * r
    hull([tuple(e + u * su + v * sv) for e in (p, q) for su in (-1, 1) for sv in (-1, 1)], c, part)


# --- the case's skin, in (u, y): u goes round it, a whole number a face, to the viewer's right as they look at it from outside:
# 0 the front, 1 a corner, 2 the right side (-x), 3 a corner, 4 the back, 5 a corner, 6 the left side (+x), 7 a corner; + 8 the same again ---
def section(y, off):
    """The eight corners at a height, the skin moved out by off."""
    (ya, fa, ba, wa), (yb, fb, bb, wb) = next(((p_, q_) for p_, q_ in zip(PROF, PROF[1:]) if y <= q_[0] + 1e-6), (PROF[-2], PROF[-1]))
    k = (y - ya) / (yb - ya)
    f, b, w = fa + (fb - fa) * k - off, ba + (bb - ba) * k + off, wa + (wb - wa) * k + off
    cf = max(CF + off * 0.586, 0.03)
    cb = max(min(CB, (b - f) * 0.35) + off * 0.586, 0.03)
    return [(w - cf, f), (-w + cf, f), (-w, f + cf), (-w, b - cb), (-w + cb, b), (w - cb, b), (w, b - cb), (w, f + cf)]


def on(cell, u, y, off):
    s_ = section(y, off)
    (xa, za), (xb, zb) = s_[cell % 8], s_[(cell + 1) % 8]
    k = u - cell
    return (xa + (xb - xa) * k, y, za + (zb - za) * k)


def clip(poly_, axis, v, keep_less):
    out = []
    for p_, q_ in zip(poly_, poly_[1:] + poly_[:1]):
        a_in = (p_[axis] <= v) if keep_less else (p_[axis] >= v)
        b_in = (q_[axis] <= v) if keep_less else (q_[axis] >= v)
        if a_in:
            out.append(p_)
        if a_in != b_in:
            k = (v - p_[axis]) / (q_[axis] - p_[axis])
            out.append((p_[0] + (q_[0] - p_[0]) * k, p_[1] + (q_[1] - p_[1]) * k))
    return out


def area(p_):
    return abs(sum(a_[0] * b_[1] - b_[0] * a_[1] for a_, b_ in zip(p_, p_[1:] + p_[:1]))) * 0.5


def skin(poly_, c, part, o0=-THICK, o1=0.0, plate=False):
    """A convex piece of the skin, o0 to o1 m out from it. c: a colour, or a function of the face (0-7)."""
    u0, u1 = min(p_[0] for p_ in poly_), max(p_[0] for p_ in poly_)
    for cell in range(int(math.floor(u0 + 1e-6)), int(math.ceil(u1 - 1e-6))):
        q_ = clip(clip(poly_, 0, cell, False), 0, cell + 1, True)
        for (ya, *_a), (yb, *_b) in zip(PROF, PROF[1:]):
            r_ = clip(clip(q_, 1, ya, False), 1, yb, True) if len(q_) > 2 else []
            if len(r_) < 3 or area(r_) < 1e-5:
                continue
            pts = [on(cell, u, y, o0) for u, y in r_] + [on(cell, u, y, o1) for u, y in r_]
            hull(pts, c(cell % 8) if callable(c) else c, part, set(range(len(r_))) if plate else None)


def ev(edge, u, right):
    """An edge line's height at u: a list of (u, y), a step where a u comes twice (right: from that side)."""
    for (ua, ya), (ub, yb) in zip(edge, edge[1:]):
        if ub - ua < 1e-6:
            continue
        if (ua - 1e-6 <= u < ub - 1e-6) if right else (ua + 1e-6 < u <= ub + 1e-6):
            return ya + (yb - ya) * (u - ua) / (ub - ua)
    return edge[-1][1]


def panel(part, u0, u1, low, high, c, gap=0.05):
    """A whole panel of the case between two edge lines."""
    us = sorted({round(u, 5) for u in [u0, u1] + [p_[0] for p_ in low + high] if u0 - 1e-6 <= u <= u1 + 1e-6})
    for ua, ub in zip(us, us[1:]):
        skin([(ua, ev(low, ua, True) + gap), (ub, ev(low, ub, False) + gap), (ub, ev(high, ub, False) - gap), (ua, ev(high, ua, True) - gap)], c, part, plate=True)


def seam(part, pts, w=0.09, c=C_BLACK):
    """A drawn line on the skin: (u, y) points, w metres wide."""
    for (ua, ya), (ub, yb) in zip(pts, pts[1:]):
        cell = int(math.floor((ua + ub) * 0.5))
        s_ = section((ya + yb) * 0.5, 0.0)
        (xa, za), (xb, zb) = s_[cell % 8], s_[(cell + 1) % 8]
        L = math.hypot(xb - xa, zb - za)
        d = Vector(((ub - ua) * L, yb - ya)).normalized()
        n = (-d.y * w * 0.5 / L, d.x * w * 0.5)
        skin([(ua + n[0], ya + n[1]), (ub + n[0], yb + n[1]), (ub - n[0], yb - n[1]), (ua - n[0], ya - n[1])], c, part, -0.03, 0.025)


def rect(part, u0, u1, y0, y1, c, o0=-0.03, o1=0.04):
    skin([(u0, y0), (u1, y0), (u1, y1), (u0, y1)], c, part, o0, o1)


def shade(cell):
    return C_PANEL if cell in (0, 1, 7) else C_PANEL2


# --- where it comes apart -------------------------------------------------------------------------------------------------------
L0, L1, MID, R1, R0 = 6.0, 6.42, 8.45, 10.5, 11.0  # the left side's back edge, side / plate, plate / plate, plate / side, the right's back edge
E1 = [(6.0, 21.4), (6.42, 21.4), (6.42, 19.6), (6.75, 18.0), (7.0, 17.6), (8.0, 17.4), (8.2, 19.8), (8.58, 20.2), (8.82, 17.3), (9.0, 17.0), (10.0, 17.0),
      (10.2, 18.8), (10.5, 19.4), (10.5, 20.9), (11.0, 20.9)]  # (the crown's foot)
E2 = [(6.0, 8.6), (6.42, 9.4), (7.0, 8.7), (8.0, 8.4), (8.3, 8.4), (8.3, 6.0), (8.64, 6.0), (8.64, 8.4), (9.0, 8.4), (10.0, 8.7), (10.5, 9.4), (11.0, 8.6),
      (12.0, 8.5), (14.0, 8.5)]  # (the toe's head)
flat = lambda y: [(0.0, y), (99.0, y)]

# --- the crown: the case's head, the plate, the bells ---
panel("crown", L0, R0, E1, flat(TOP), shade)
for y0, y1, o, c in ((TOP, TOP + 0.5, 0.35, C_METAL), (TOP + 0.5, TOP + 0.85, 0.05, C_RIB), (TOP + 0.85, TOP + 1.35, 0.35, C_PANEL2), (TOP + 1.35, TOP + 1.6, 0.0, C_RIB)):
    hull([(x, y, z + (0.9 if z > 0 else 0)) for x, z in section(TOP, o) for y in (y0, y1)], c, "crown")


def bell(x, z, y, r, h):
    """A motor's cup, open upward: (height, radius) up its outside, then down its inside."""
    n_ = 12
    P = [(0.0, 0.36), (0.22, 0.66), (0.55, 0.88), (1.0, 1.0)]
    for (ka, ra), (kb, rb) in zip(P, P[1:]):
        for i in range(n_):
            q = [2 * math.pi * (i + j) / n_ for j in (0, 1)]
            hull([(x + rr * r * math.cos(t), y + k * h, z + rr * r * math.sin(t)) for t in q for k, ro in ((ka, ra), (kb, rb)) for rr in (ro, ro - 0.12)], C_METAL, "crown",
                 {j * 4 + e for j in (0, 1) for e in (1, 3)}, C_SOOT, C_PANEL2)
    hull([(x + r * 0.42 * math.cos(2 * math.pi * i / n_), yy, z + r * 0.42 * math.sin(2 * math.pi * i / n_)) for i in range(n_) for yy in (y - 0.3, y + 0.15)], C_RIB, "crown")


for x, z, r, h in ((2.9, -2.6, 1.75, 3.1), (-2.9, -2.6, 1.75, 3.1), (2.9, 4.0, 2.1, 3.6), (-2.9, 4.0, 2.1, 3.6), (0.0, -2.9, 0.85, 1.5), (0.0, 4.4, 0.85, 1.5), (0.0, 0.7, 1.2, 2.2)):
    bell(x, z, TOP + 1.75, r, h)
for x in (-1.6, 1.6):  # (the pipes between them)
    bar((x, TOP + 1.8, -3.6), (x, TOP + 1.8, 5.2), 0.22, C_METAL, "crown")

# --- the two long front plates ---
panel("plate_l", L1, MID, E2, E1, shade)
panel("plate_r", MID, R1, E2, E1, shade)
# --- the four behind them ---
panel("side_lu", L0, L1, [(6.0, 14.6), (6.2, 14.6), (6.42, 15.8)], E1, shade)
panel("side_ll", L0, L1, E2, [(6.0, 14.6), (6.2, 14.6), (6.42, 15.8)], shade)
panel("side_ru", R1, R0, [(10.5, 15.4), (10.7, 14.2), (11.0, 14.2)], E1, shade)
panel("side_rl", R1, R0, E2, [(10.5, 15.4), (10.7, 14.2), (11.0, 14.2)], shade)
# --- the toe: the split foot, the shield up its diagonal back ---
panel("toe", L0, L0 + 8.0, flat(0.0), E2, lambda c: C_PANEL2 if c in (0, 2, 6) else (C_TILE if c in (3, 4, 5) else C_PANEL))
hull([(x, y, z) for y, o in ((-0.3, -0.5), (0.35, 0.0)) for x, z in section(max(y, 0.0), o)], C_SHIELD, "toe")
for u0, u1, v0, v1 in ((7.0, 8.34, 7.0, 8.2), (8.6, 10.0, 8.76, 10.0)):  # (the two legs of it, proud of the dark between)
    skin([(v0, 0.15), (v1, 0.15), (u1, 5.8), (u0 if u0 != 7.0 else 7.0, 5.8)], lambda c: C_PANEL, "toe", -0.05, 0.4)
skin([(7.0, 5.8), (8.28, 5.8), (8.28, 8.2), (7.0, 8.2)], lambda c: C_PANEL, "toe", -0.05, 0.4)
skin([(8.66, 5.8), (10.0, 5.8), (10.0, 8.2), (8.66, 8.2)], lambda c: C_PANEL, "toe", -0.05, 0.4)
for j in range(6):  # (the shield's tiles)
    for i in range(6):
        y0 = 0.35 + j * 1.34
        u0 = 12.04 + i * 0.154
        rect("toe", u0, u0 + 0.142, y0, y0 + 1.24, C_CHAR if (i * 5 + j * 3) % 7 == 0 else (C_SHIELD if (i + j) % 2 else C_TILE), -0.03, 0.14)

# --- the spine: the back wall, the rails, the truss inside, the clamp at its foot ---
panel("spine", 11.0, 14.0, flat(8.5), flat(TOP), lambda c: C_PANEL if c in (3, 5) else C_PANEL2)
box(-2.9, 2.9, 8.0, TOP - 0.1, 5.9, 6.5, C_PANEL2, "spine")
for i in range(6):
    x = -2.5 + i
    box(x - 0.24, x + 0.24, 7.6, TOP - 0.15, 6.4, 7.15 if i in (0, 5) else 6.95, C_WHITE if i in (0, 5) else C_METAL, "spine")
for u0, u1 in ((11.36, 11.46), (13.54, 13.64)):  # (the bright strips down its corners, in lengths)
    y = 9.0
    while y < 25.0:
        rect("spine", u0, u1, y, y + 1.9, C_WHITE, -0.03, 0.06)
        y += 2.05
for x in (-2.6, 2.6):
    bar((x, 9.0, 4.6), (x, 25.4, 4.6), 0.14, C_METAL, "spine")
    for k in range(8):
        y = 9.0 + k * 2.05
        bar((x, y, 4.6), (x, y + 1.02, 5.5), 0.09, C_METAL, "spine")
        bar((x, y + 1.02, 5.5), (x, y + 2.05, 4.6), 0.09, C_METAL, "spine")
for k in range(9):
    y = 9.0 + k * 2.05
    bar((-2.6, y, 4.6), (2.6, y, 4.6), 0.09, C_METAL, "spine")
    if k < 8:
        bar((-2.6, y, 4.6), (2.6, y + 2.05, 4.6), 0.08, C_METAL, "spine")
hull([(sx * 3.2, 9.4, z) for sx in (-1, 1) for z in (5.9, 7.3)] + [(sx * 3.5, 6.6, z) for sx in (-1, 1) for z in (4.6, 7.8)]
     + [(sx * 2.4, 3.6, z) for sx in (-1, 1) for z in (2.4, 5.6)] + [(sx * 1.2, 2.5, 2.5) for sx in (-1, 1)], C_PANEL, "spine")
hull([(sx * 1.5, 8.6, z) for sx in (-1, 1) for z in (7.2, 7.9)] + [(sx * 1.5, 4.6, z) for sx in (-1, 1) for z in (5.6, 6.9)], C_RIB, "spine")
for i in range(4):  # (the clamp's teeth)
    x = -2.1 + i * 1.4
    hull([(x + dx, y, z) for dx in (-0.5, 0.5) for y, z in ((6.2, 7.75), (6.2, 8.1), (3.9, 5.75), (3.8, 6.15))], C_WHITE, "spine")

# --- the inside: ribs (seen once it's open) ---
for part, u0, u1, ys in (("plate_l", 6.5, 8.4, (10.2, 13.4, 16.6)), ("plate_r", 8.5, 10.44, (10.2, 13.4, 16.6)), ("crown", 6.06, 10.94, (22.2, 24.6)),
                         ("side_lu", 6.04, 6.38, (16.8, 19.6)), ("side_ll", 6.04, 6.38, (10.4, 13.2)), ("side_ru", 10.54, 10.96, (16.4, 19.2)), ("side_rl", 10.54, 10.96, (10.4, 13.0))):
    for y in ys:
        rect(part, u0, u1, y, y + 0.4, C_RIB, -THICK - 0.4, -THICK + 0.03)

# --- the skin's drawing: the sheet's seams, the hatch, the latch ---
seam("plate_r", [(8.96, 15.4), (8.62, 14.9), (8.56, 10.2), (8.5, 9.4)])
seam("plate_l", [(8.05, 14.2), (8.16, 14.4), (8.14, 10.4), (8.3, 9.2)])
seam("plate_r", [(10.08, 15.9), (10.2, 15.9)])
seam("crown", [(8.5, 25.6), (8.5, 22.0)])
seam("crown", [(10.4, 25.6), (10.4, 23.0), (10.28, 22.2), (10.06, 22.2)])
seam("crown", [(6.6, 25.6), (6.6, 23.0), (6.75, 22.2), (6.96, 22.2)])
seam("side_ru", [(10.56, 18.6), (10.78, 18.2), (10.8, 14.6)])
seam("side_rl", [(10.8, 13.9), (10.8, 11.4), (10.6, 10.6)])
seam("side_lu", [(6.36, 18.6), (6.2, 18.2), (6.18, 15.0)])
seam("toe", [(8.1, 7.4), (8.24, 7.2)])
seam("toe", [(10.1, 6.9), (10.5, 6.4), (10.62, 4.6)])
seam("toe", [(6.9, 6.9), (6.5, 6.4), (6.38, 4.6)])
for part, cu in (("plate_r", 10.27), ("plate_l", 6.73)):
    cell = int(cu)
    L = 10.0
    hull([on(cell, cu + 0.95 * math.cos(q) / L, 15.2 + 0.95 * math.sin(q), o) for q in [2 * math.pi * i / 14 for i in range(14)] for o in (-0.03, 0.1)], C_RIB, part)
    for i in range(7):
        q = math.pi * (1.0 + i / 6.0)
        seam(part, [(cu + 1.15 * math.cos(q) / L, 15.2 + 1.15 * math.sin(q)), (cu + 1.5 * math.cos(q) / L, 15.2 + 1.5 * math.sin(q))], 0.1)
for part, u0, u1 in (("side_rl", 10.55, 10.98), ("side_ll", 6.02, 6.4)):  # (the latch across the back corner)
    rect(part, u0, u1, 9.9, 10.5, C_RIB, -0.03, 0.22)
for part, u0, u1 in (("crown", 8.0, 9.0), ("crown", 6.0, 7.0), ("crown", 10.0, 11.0)):  # (the UN's band round its head)
    rect(part, u0, u1, 24.5, 25.4, C_UN, -0.03, 0.035)
for k in range(9):  # (a hazard strip over the plates' split, where the bolts are)
    for part, u0, u1 in (("plate_l", 8.41, 8.447), ("plate_r", 8.453, 8.49)):
        rect(part, u0, u1, 9.6 + k * 0.62, 9.6 + k * 0.62 + 0.62, C_YEL if k % 2 == 0 else C_BLACK, -0.03, 0.05)


def stencil(part, u, y, L, h=2.0):
    """"UN" on the skin, its left foot at (u, y); L: the face's length, m."""
    w, t = 1.25, 0.34

    def st(x0, x1, y0, y1):
        rect(part, u + x0 / L, u + x1 / L, y + y0, y + y1, C_UN, -0.03, 0.05)
    st(0, t, 0, h)
    st(w - t, w, 0, h)
    st(t, w - t, 0, t)
    x = w + 0.45
    st(x, x + t, 0, h)
    st(x + w - t, x + w, 0, h)
    skin([(u + (x + t * 0.5) / L, y + h), (u + (x + t * 1.5) / L, y + h), (u + (x + w - t * 0.5) / L, y), (u + (x + w - t * 1.5) / L, y)], C_UN, part, -0.03, 0.045)


stencil("plate_r", 10.1, 11.1, 10.6, 1.9)
stencil("plate_l", 6.58, 11.1, 10.6, 1.9)

# (the faces two pieces of one panel meet on: inside it, never seen)
seen_ = {}
for f in BM.faces:
    k_ = (f[PART], frozenset(tuple(round(q, 3) for q in v.co) for v in f.verts))
    seen_.setdefault(k_, []).append(f)
bmesh.ops.delete(BM, geom=[f for fs in seen_.values() if len(fs) > 1 for f in fs], context="FACES")

# --- one mesh, its UVs, the bake --------------------------------------------------------------------------------------------
sc = bpy.context.scene
me = bpy.data.meshes.new("pod")
BM.to_mesh(me)
BM.free()
ob = bpy.data.objects.new("pod", me)
sc.collection.objects.link(ob)
bpy.context.view_layer.objects.active = ob
ob.select_set(True)
bpy.ops.object.mode_set(mode="EDIT")
bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.uv.smart_project(angle_limit=math.radians(50.0), island_margin=0.003, scale_to_bounds=False)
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


def pat_paint(nt, tc):  # (the entry's scorching: long streaks up the skin off the nose)
    return mix_mul(nt, mix_mul(nt, ramp(nt, noise(nt, tc, 0.5, 4.0), [(0.36, 0.8), (0.66, 1.05)]),
                               ramp(nt, noise(nt, tc, 1.6, 4.0, (3.2, 3.2, 0.16)), [(0.4, 0.42), (0.62, 1.03)])), ramp(nt, noise(nt, tc, 60.0), [(0.3, 0.92), (0.7, 1.05)]))


def pat_metal(nt, tc):
    return mix_mul(nt, ramp(nt, noise(nt, tc, 12.0, 2.0, (1.0, 1.0, 8.0)), [(0.3, 0.8), (0.7, 1.15)]), ramp(nt, noise(nt, tc, 1.0, 3.0), [(0.4, 0.8), (0.65, 1.05)]))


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
    at_ = nt.nodes.new("ShaderNodeAttribute")
    at_.attribute_name = "Col"
    tc = nt.nodes.new("ShaderNodeTexCoord")
    nt.links.new(mix_mul(nt, at_.outputs["Color"], pattern(nt, tc)), em.inputs["Color"])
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
    poly.material_index = ORDER.index(KIND[best]) if sum((c[i] - best[i]) ** 2 for i in range(3)) < 0.0004 else ORDER.index("plain")

sc.render.engine = "CYCLES"
sc.cycles.device = "CPU"
sc.cycles.samples = 16
sc.render.bake.margin = 5
sc.world = bpy.data.worlds.new("w")
sc.world.light_settings.distance = 1.2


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
E_ = np.array(emit.pixels[:], dtype=np.float32).reshape(TEX, TEX, 4)
A_ = np.array(ao.pixels[:], dtype=np.float32).reshape(TEX, TEX, 4)
F = E_.copy()
F[..., :3] = np.clip(E_[..., :3] * (0.5 + 0.5 * A_[..., :1]), 0.0, 1.0)
F[..., :3] = np.where(F[..., :3] <= 0.0031308, F[..., :3] * 12.92, 1.055 * np.power(F[..., :3], 1 / 2.4) - 0.055)
albedo = bpy.data.images.new("orbital_pod_albedo", TEX, TEX, alpha=False)
albedo.pixels[:] = F.reshape(-1)
albedo.filepath_raw = os.path.join(os.path.dirname(OUT), "orbital_pod_albedo.png")
albedo.file_format = "PNG"
albedo.save()

# --- out: each part its own object, about its middle --------------------------------------------------------------------------
me.materials.clear()
tex_mat = bpy.data.materials.new("orbital_pod")
tex_mat.use_nodes = True
_ti = tex_mat.node_tree.nodes.new("ShaderNodeTexImage")
_ti.image = albedo
tex_mat.node_tree.links.new(_ti.outputs[0], tex_mat.node_tree.nodes["Principled BSDF"].inputs["Base Color"])
objs, tris = {}, {}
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
print("ORBITAL POD wrote %s: %s, %d tris a pod" % (OUT, tris, sum(tris.values())))

if SHOTS:
    os.makedirs(SHOTS, exist_ok=True)
    sc.render.engine = "BLENDER_WORKBENCH"
    sh = sc.display.shading
    sh.light = "STUDIO"
    sh.color_type = "TEXTURE"
    sh.show_cavity = True
    sh.background_type = "VIEWPORT"
    sh.background_color = (0.55, 0.55, 0.55)
    sc.render.resolution_x, sc.render.resolution_y = 700, 1000
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    sc.collection.objects.link(cam)
    sc.camera = cam
    cam.data.lens = 60

    def shot(name, game_pos, game_tgt):
        cam.location = Vector(bl(game_pos))
        cam.rotation_euler = (Vector(bl(game_tgt)) - cam.location).to_track_quat("-Z", "Y").to_euler()
        sc.render.filepath = os.path.join(SHOTS, name + ".png")
        bpy.ops.render.render(write_still=True)

    shot("pod", (-40, 11, -44), (0, 15.5, 0))
    shot("pod_back", (-42, 22, 42), (0, 15.5, 0))
    shot("pod_front", (0, 12, -60), (0, 15.5, 0))
    # (come apart, as the sheet has it)
    for part, d in {"crown": (0, 4, 0), "spine": (-1, -1, 9), "plate_l": (4, 0, -5), "plate_r": (-2, -2, -8), "toe": (1, -7, -2),
                    "side_lu": (8, 0, 1), "side_ll": (9, -2, 0), "side_ru": (-6, -1, 2), "side_rl": (-6, -3, 1)}.items():
        objs[part].location += Vector(bl(d))
    cam.data.lens = 42
    shot("pod_split", (-38, 14, -46), (0, 13, 0))
    shot("pod_split_in", (38, 20, 46), (0, 13, 0))
