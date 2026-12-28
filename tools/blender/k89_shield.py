"""The Type-92 multipurpose additional armour (92式多目的追加装甲), the TSF's shield, for the Kagerou (the
Developer 2026-10-18, after the reference sheet: a tall curved shield, a raised centre panel, honeycomb
(Chobham) hex armour along the top of one edge and in a cluster at the bottom tip, a notch near the
bottom, the mounting spine, a sprung handle bar and rails behind).

Frame: metres, Godot's axes, the shield upright as held: y up its length (top +y), x across, -z its face
(toward the enemy), +z its back (the arm side). Its middle at the origin.
Colours as the Kagerou's keys (dk the body: the livery's trim; fr metal; groove / slot dark).

Run: blender -b --python tools/blender/k89_shield.py [-- --shots=<dir>]
Out: assets/tsf/k89/src/k89_shield.blend, assets/tsf/k89/k89_shield.glb (objects "shield_<colour>").
"""
import bmesh
import bpy
import math
import os
import sys
from mathutils import Vector

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, "assets", "tsf", "k89", "k89_shield.glb")
HALF_W = 2.15  # the widest half width (1.7 before the 2026-11-12 outline)
CURVE = 0.85  # metres the edges sweep back (+z) from the middle: the curved section (the sheet's arcs)
THICK = 0.24
YS = 1.12  # (the Developer 2026-10-18: 12% longer, against the Gekishin references art-inbox/shield/)
# The outline, top to bottom: (y, left x, right x). (The Developer 2026-11-12: "shapes not there, trace the outline exactly",
# "e.g. left side, the top curve": traced off art-inbox/shield/type92-front-w130.png row by row, the plate's own edge (its hex
# tiles masked; where they hide it, upper right and the tip, bridged smoothly): the long straight-tapered left side, the step
# in at the notch, the wide top. Same px-to-metres mapping as ref() below; x and y scaled by YS.)
OUTLINE = [(4.4, -0.736, 0.897), (3.96, -0.886, 1.108), (3.813, -0.946, 1.168), (3.666, -0.996, 1.218),
           (3.519, -1.056, 1.268), (3.372, -1.107, 1.318), (3.225, -1.167, 1.368), (3.079, -1.207, 1.408),
           (2.932, -1.257, 1.448), (2.785, -1.307, 1.488), (2.638, -1.347, 1.518), (2.491, -1.387, 1.548),
           (2.344, -1.417, 1.578), (2.198, -1.467, 1.608), (2.051, -1.497, 1.638), (1.904, -1.527, 1.669),
           (1.757, -1.557, 1.689), (1.61, -1.597, 1.719), (1.463, -1.617, 1.749), (1.317, -1.658, 1.779),
           (1.17, -1.698, 1.809), (1.023, -1.718, 1.819), (0.876, -1.748, 1.849), (0.729, -1.778, 1.859),
           (0.582, -1.798, 1.869), (0.436, -1.818, 1.879), (0.289, -1.838, 1.879), (0.142, -1.858, 1.889),
           (-0.005, -1.878, 1.889), (-0.152, -1.898, 1.889), (-0.299, -1.898, 1.889), (-0.445, -1.808, 1.889),
           (-0.592, -1.738, 1.889), (-0.739, -1.648, 1.889), (-0.886, -1.577, 1.889), (-1.033, -1.507, 1.879),
           (-1.18, -1.447, 1.849), (-1.326, -1.467, 1.819), (-1.473, -1.497, 1.779), (-1.62, -1.517, 1.739),
           (-1.767, -1.537, 1.679), (-1.914, -1.477, 1.618), (-2.061, -1.377, 1.568), (-2.207, -1.287, 1.498),
           (-2.354, -1.187, 1.548), (-2.501, -1.076, 1.578), (-2.648, -1.066, 1.508), (-2.795, -1.016, 1.458),
           (-2.941, -0.966, 1.388), (-3.088, -0.916, 1.328), (-3.235, -0.866, 1.268), (-3.382, -0.816, 1.168),
           (-3.529, -0.766, 1.077), (-3.676, -0.716, 0.997), (-3.822, -0.646, 0.907), (-3.969, -0.515, 0.787),
           (-4.116, -0.365, 0.617), (-4.263, -0.235, 0.426), (-4.341, -0.115, 0.236), (-4.39, -0.015, 0.086)]
# The top edge across (x, y) (the reference's: wide, a shallow dip in the middle, the right corner the higher); the first row of
# the outline bent to it (sheet()).
TOP = [(-0.736, 4.322), (-0.556, 4.302), (-0.405, 4.273), (-0.255, 4.253), (-0.105, 4.243), (0.196, 4.243), (0.346, 4.253), (0.496, 4.292), (0.647, 4.331), (0.797, 4.371), (0.897, 4.4)]
OUTLINE = [(y * YS, l * YS, r * YS) for (y, l, r) in OUTLINE]
TOP = [(x * YS, y * YS) for (x, y) in TOP]


def top_y(x):
    for (x0, y0), (x1, y1) in zip(TOP, TOP[1:]):
        if x0 <= x <= x1:
            return y0 + (y1 - y0) * (x - x0) / max(x1 - x0, 1e-6)
    return TOP[0][1] if x < TOP[0][0] else TOP[-1][1]
bpy.ops.wm.read_factory_settings(use_empty=True)
pieces = []  # (bmesh, colour)


def zf(x):
    """The face (front surface) at x: the middle forward, the edges swept back."""
    return CURVE * (x / HALF_W) ** 2


def edges_at(y, outline=OUTLINE):
    for (y0, l0, r0), (y1, l1, r1) in zip(outline, outline[1:]):
        if y1 <= y <= y0:
            t = (y0 - y) / max(y0 - y1, 1e-6)
            return l0 + (l1 - l0) * t, r0 + (r1 - r0) * t
    return outline[-1][1], outline[-1][2]


def sheet(outline, z0, z1, col, nx=16, col_back=None):
    """A curved slab over an outline [(y, left, right)] between z = zf(x) + z0 (its face) and zf(x) + z1 (its
    back): rows down the outline's corners (and between), nx columns across."""
    ys = []
    for (y0, _, _), (y1, _, _) in zip(outline, outline[1:]):
        n = max(1, int(math.ceil((y0 - y1) / 0.35)))
        ys += [y0 + (y1 - y0) * k / n for k in range(n)]
    ys.append(outline[-1][0])
    bm = bmesh.new()
    bk = bmesh.new() if col_back else bm  # (the back's skin its own colour: the inside, bare structure)
    front, back = [], []
    for y in ys:
        l, r = edges_at(y, outline)
        rf, rb = [], []
        for i in range(nx + 1):
            x = l + (r - l) * i / nx
            yy = top_y(x) if (outline is OUTLINE and y == ys[0]) else y  # (the top edge's own curve)
            rf.append(bm.verts.new((x, yy, zf(x) + z0)))
            rb.append(bk.verts.new((x, yy, zf(x) + z1)))
        front.append(rf)
        back.append(rb)
    for j in range(len(ys) - 1):
        for i in range(nx):
            bm.faces.new((front[j][i], front[j][i + 1], front[j + 1][i + 1], front[j + 1][i]))
            bk.faces.new((back[j][i], back[j + 1][i], back[j + 1][i + 1], back[j][i + 1]))
    rim = [front[0][i] for i in range(nx + 1)]
    ring_f = [front[0][i] for i in range(nx + 1)] + [front[j][nx] for j in range(1, len(ys))] + \
        [front[-1][i] for i in range(nx - 1, -1, -1)] + [front[j][0] for j in range(len(ys) - 2, 0, -1)]
    ring_b = [back[0][i] for i in range(nx + 1)] + [back[j][nx] for j in range(1, len(ys))] + \
        [back[-1][i] for i in range(nx - 1, -1, -1)] + [back[j][0] for j in range(len(ys) - 2, 0, -1)]
    del rim
    for k in range(len(ring_f)):
        a, b = ring_f[k], ring_f[(k + 1) % len(ring_f)]
        c, d = ring_b[(k + 1) % len(ring_b)], ring_b[k]
        if col_back:  # (the rim on the front's mesh, its own copies of the back's corners)
            c = bm.verts.new(c.co)
            d = bm.verts.new(d.co)
        bm.faces.new((a, d, c, b))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    pieces.append((bm, col))
    if col_back:
        bk.normal_update()  # (facing +z, away from the face)
        for f in bk.faces:
            if f.normal.z < 0.0:
                f.normal_flip()
        pieces.append((bk, col_back))


def hull(pts, col):
    bm = bmesh.new()
    vs = [bm.verts.new(p) for p in pts]
    res = bmesh.ops.convex_hull(bm, input=vs)
    bmesh.ops.delete(bm, geom=list({e for e in res["geom_interior"] + res["geom_unused"] if isinstance(e, bmesh.types.BMVert)}), context="VERTS")
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    pieces.append((bm, col))


def prism(c, r, h, axis, col, sides=10, rot=0.0):
    """A prism of radius r, height h, centred at c, along axis (a unit Vector), its first corner turned by rot."""
    axis = Vector(axis).normalized()
    u = axis.orthogonal().normalized()
    v = axis.cross(u)
    pts = []
    for k in range(sides):
        t = 2.0 * math.pi * k / sides + rot
        d = u * math.cos(t) + v * math.sin(t)
        for e in (-h * 0.5, h * 0.5):
            pts.append(Vector(c) + d * r + axis * e)
    hull(pts, col)


HEXES = []  # (the tiles, for k89_shield_tex.py)


def hexagon(x, y, r=0.2, flat=False, rot=0.0):
    """A honeycomb (Chobham) armour tile on the face at (x, y), pointy end along the shield's length: a low
    mound (its base a touch wider, sunk into the face, the sides sloping to its top 0.07 m proud), a dark
    inset top and a small boss. r: its circumradius."""
    HEXES.append((-x, -y, r, rot))  # (as they end up: the half turn below; rot: turned counter-clockwise, radians, seen from the face)
    slope = 2.0 * CURVE * x / HALF_W ** 2  # (dz/dx of the face)
    n = Vector((slope, 0.0, -1.0)).normalized()  # (out of the face)
    u = (Vector((1.0, 0.0, 0.0)) - n * n.x).normalized()  # (across the shield, in the face)
    v = n.cross(u)  # (along it)
    base = Vector((x, y, zf(x)))
    H = 0.07  # (the top above the face: the Developer 2026-10-18)

    def ring(rr, h):
        return [base + n * h + (u * math.cos(t) + v * math.sin(t)) * rr for t in ((0.0 if flat else math.pi / 6) - rot + k * math.pi / 3 for k in range(6))]  # (t runs from +x toward -y)
    hull(ring(r * 1.05, -0.05) + ring(r, 0.0) + ring(r * 0.88, H), "fr")
    inset = ring(r * 0.62, H + 0.002) + ring(r * 0.62, H + 0.014)
    hull(inset, "groove")
    hull(ring(r * 0.16, H + 0.01) + ring(r * 0.16, H + 0.035), "fr")


def honeycomb(rows, r, gap):
    """Tiles in staggered rows: rows [(y, [x, ...])]; returns nothing (builds them). Pointy-top hexes: the
    pitch across a row is sqrt(3) r + gap, between rows 1.5 r + gap (GPT's review: a visible dark gap
    between every tile, none touching)."""
    for (y, xs) in rows:
        for x in xs:
            hexagon(x, y, r)


# --- The body: the curved shield ------------------------------------------------------------------------
sheet(OUTLINE, 0.0, THICK, "sdk", col_back="sin")  # (sdk: the livery's navy, worn: a shield takes the knocks, the Developer 2026-10-27 "give it a texture")

# --- Traced off the reference (the Developer 2026-11-12: "match your model to the reference image via tracing"): the face's
# raised ridge lines and the honeycomb tiles, at their places on art-inbox/shield/type92-front-w130.png (the front OUTLINE
# came from: its silhouette x 320..703, y 62..961 px over the outline's -1.918..1.919, 4.4..-4.4, then YS). Replaces the
# centre panel, the white chevron and the faceted spine (2026-10-27), which the reference hasn't got.
def ref(px, py):
    return ((-1.918 + (px - 320) * 3.837 / 383) * YS, (4.4 - (py - 62) * 8.8 / 899) * YS)


PZ = 0.0  # (the face)


def on_face(x, y, h):
    return (x, y, zf(x) + PZ - h)


def ridge(pts, w=0.16, h=0.08, gw=0.07):
    """A raised ridge along a polyline on the face (navy, the face's own), a dark groove line along its inner (left-hand)
    side; in pieces under 0.4 m so they follow the curve."""
    for (x0, y0), (x1, y1) in zip(pts, pts[1:]):
        L = math.hypot(x1 - x0, y1 - y0)
        n = max(1, int(math.ceil(L / 0.4)))
        px_, py_ = -(y1 - y0) / L, (x1 - x0) / L  # (left-hand perpendicular)
        for k in range(n):
            a = (x0 + (x1 - x0) * k / n, y0 + (y1 - y0) * k / n)
            b = (x0 + (x1 - x0) * (k + 1) / n, y0 + (y1 - y0) * (k + 1) / n)
            q = []
            for (cx, cy) in (a, b):
                for o in (-w * 0.5, w * 0.5):
                    q += [on_face(cx + px_ * o, cy + py_ * o, h), on_face(cx + px_ * o * 1.3, cy + py_ * o * 1.3, -0.01)]
            hull(q, "sdk")
            g = []
            for (cx, cy) in (a, b):
                for o in (w * 0.5 + 0.005, w * 0.5 + gw):
                    g += [on_face(cx + px_ * o, cy + py_ * o, 0.006), on_face(cx + px_ * o, cy + py_ * o, -0.01)]
            hull(g, "groove")


# the ridge: up from the notch to the panel's pointed top, down its left side, the slanted bottom, up its right side to the
# hex column
RIDGE = [ref(x, y) for (x, y) in [(365, 620), (415, 382), (450, 359), (452, 420), (462, 650), (515, 715), (627, 700), (658, 640),
                                (662, 500), (667, 430)]]
ridge(RIDGE)

# --- Honeycomb (Chobham) tiles, traced: 7 down the upper outer edge (the 2nd, 4th and 6th on its curve), 6 at the tip in 2-2-2
R_RIM, R_TIP = 0.37 * YS, 0.34 * YS  # (flat-topped, as the reference's; their size off its tiles' widths)
# (the Developer 2026-11-12: "arrange the hexagons as per image, so they don't overlap each other or the edge of the shield"):
# each group keeps the reference's arrangement (its traced centres, spread about their middle just enough for a dark gap
# between every tile), then is fitted whole inside the outline with a margin: the largest size that fits, the least shift.
HEX_GAP, HEX_MARGIN = 0.06, 0.08  # (between the tiles' faces; off the outline, their skirts included)
_POLY = [(l, y) for (y, l, r) in OUTLINE] + [(r, y) for (y, l, r) in reversed(OUTLINE)]
_POLY = [(x, top_y(x)) if y == OUTLINE[0][0] else (x, y) for (x, y) in _POLY]


PXM = 3.837 / 383 * YS  # (metres per reference px)


def _slope(x):
    return 2.0 * CURVE * x / HALF_W ** 2


def _plan(c, r, a):
    """The tile's base ring as seen from the front: its corners across foreshortened by the face's curve there."""
    f = 1.0 / math.sqrt(1.0 + _slope(c[0]) ** 2)
    return [(c[0] + r * math.cos(a + k * math.pi / 3) * f, c[1] + r * math.sin(a + k * math.pi / 3)) for k in range(6)]


def _sep(pa, pb):
    """The gap between two convex polygons along their best separating axis (negative: overlapping)."""
    best = -1e9
    for poly in (pa, pb):
        for i in range(len(poly)):
            (x0, y0), (x1, y1) = poly[i], poly[(i + 1) % len(poly)]
            nx, ny = y1 - y0, x0 - x1
            L = math.hypot(nx, ny)
            nx, ny = nx / L, ny / L
            A = [p[0] * nx + p[1] * ny for p in pa]
            B = [p[0] * nx + p[1] * ny for p in pb]
            best = max(best, min(B) - max(A), min(A) - max(B))
    return best


RIDGE_CLEAR = 0.14
_ARC = [(0.0, 0.0)]  # (x, arc length along the curved face from the middle)
for _i in range(1, 801):
    _x0, _x1 = (_i - 1) * 0.005, _i * 0.005
    _ARC.append((_x1, _ARC[-1][1] + 0.005 * math.sqrt(1.0 + _slope((_x0 + _x1) * 0.5) ** 2)))


def _arc(x):
    import bisect
    i = min(int(abs(x) / 0.005), len(_ARC) - 2)
    (x0, u0), (x1, u1) = _ARC[i], _ARC[i + 1]
    return math.copysign(u0 + (u1 - u0) * (abs(x) - x0) / 0.005, x)


def _unarc(u):
    import numpy as np
    xs, us = np.array([p[0] for p in _ARC]), np.array([p[1] for p in _ARC])
    return np.sign(u) * np.interp(np.abs(u), us, xs)


def _fits(cx, cy, r, a):
    """For arrays of tile centres (plan) across candidate placements (T, N): whether every tile's base ring, as seen from the
    front, sits HEX_MARGIN inside the outline and RIDGE_CLEAR off the ridge. Returns (T,) booleans."""
    import numpy as np
    f = 1.0 / np.sqrt(1.0 + _slope(cx) ** 2)
    k = np.arange(6) * math.pi / 3 + a
    px = cx[..., None] + r * 1.05 * np.cos(k) * f[..., None]  # (T, N, 6)
    py = cy[..., None] + r * 1.05 * np.sin(k) + 0.0 * px
    P = np.array(_POLY)
    A, B = P, np.roll(P, -1, axis=0)
    X, Y = px[..., None], py[..., None]
    cross = ((A[:, 1] > Y) != (B[:, 1] > Y)) & (X < A[:, 0] + (Y - A[:, 1]) * (B[:, 0] - A[:, 0]) / (B[:, 1] - A[:, 1] + 1e-12))
    inside = (cross.sum(-1) % 2) == 1

    def dist(A, B):
        d = B - A
        t = np.clip(((X - A[:, 0]) * d[:, 0] + (Y - A[:, 1]) * d[:, 1]) / np.maximum((d ** 2).sum(1), 1e-12), 0, 1)
        return np.hypot(X - A[:, 0] - d[:, 0] * t, Y - A[:, 1] - d[:, 1] * t).min(-1)
    Rg = np.array(RIDGE)
    ok = inside & (dist(A, B) >= HEX_MARGIN) & (dist(Rg[:-1], Rg[1:]) >= RIDGE_CLEAR)
    return ok.reshape(ok.shape[0], -1).all(-1)


SIZE_W = 0.8  # (metres of shift (the tiles' mean) worth the tiles' full size: trades size for staying on the trace)


def hex_place(tiles, R, turn, beside=None):
    """Tiles where the reference has them (tiles: traced centres, px, in the order placed: those it shows true first), each,
    in turn, at the nearest spot to its own trace (laid round the face's curve) where it sits HEX_MARGIN inside the outline,
    RIDGE_CLEAR off the ridge and HEX_GAP from every tile already placed; all a size smaller (R down), turned a little more or
    less, when that costs less than the shifts it saves (SIZE_W). beside: {tile: (placed tile, direction deg)}: that tile
    snug against an earlier one instead (the given way round from it, degrees from across: 150 up and to the left), where the
    reference packs them so but the picture's curve squeezes the spacing.)"""
    import numpy as np
    tu0 = np.array([(_arc(x), y) for (x, y) in (ref(px, py) for (px, py) in tiles)])
    g = np.arange(-0.7, 0.7001, 0.02)
    GX, GY = np.meshgrid(g, g)
    G = np.stack((GX.ravel(), GY.ravel()), 1)
    G = G[np.argsort(np.hypot(G[:, 0], G[:, 1]))]

    def place(s, a):
        nrm = np.array([(math.cos(a + math.pi / 6 + k * math.pi / 3), math.sin(a + math.pi / 6 + k * math.pi / 3)) for k in range(3)])
        r = R * s
        ap = r * math.sqrt(3.0) / 2.0  # (the apothem: a flat-topped tile's half height)
        tu = tu0.copy()
        placed = []
        for rnd in range(2):  # (placed in order, then each placed again among all the others: they settle)
            for j, t in enumerate(tu):
                if beside and j in beside:
                    k, deg = beside[j]
                    th = math.radians(deg)
                    t = tu[j] = placed[k] + (2.0 * ap + HEX_GAP + 0.01) * np.array((math.cos(th), math.sin(th)))
                C = t + G
                ok = _fits(_unarc(C[:, 0])[:, None], C[:, 1][:, None], r, a)
                for k, q in enumerate(placed):  # (parallel hexagons: apart along one of their three edge normals)
                    if k != j:
                        ok &= (np.abs((C - q) @ nrm.T) >= 2.0 * ap + HEX_GAP).any(1)
                if not ok.any():
                    if rnd == 0:
                        return None
                    continue
                if rnd == 0:
                    placed.append(C[int(np.argmax(ok))])
                else:
                    placed[j] = C[int(np.argmax(ok))]
        cost = sum(float(np.hypot(*(p - t))) for p, t in zip(placed, tu0)) / len(tu0)
        return cost + SIZE_W * (1.0 - s), placed

    pick = None
    for s, a in [(1.0 - 0.04 * i, math.radians(turn + da)) for i in range(12) for da in (-8, -4, 0, 4, 8)]:
        got = place(s, a)
        if got and (pick is None or got[0] < pick[0]):
            pick = (got[0], s, got[1], a)
    if not pick:
        raise SystemExit("K89 SHIELD: the hexes don't fit")
    cost, s, placed, a = pick
    r = R * s
    print("K89 SHIELD: %d hexes at %.0f%% size, turned %.0f deg, cost %.2f" % (len(tiles), s * 100, math.degrees(a), cost))
    for (u, y) in placed:
        x = float(_unarc(np.array(u)))
        print("HEXPLAN %.4f %.4f %.4f %.4f" % (x, y, r, a))
        hexagon(x, float(y), r, True, a)


# traced off the reference (art-inbox/shield/type92-front-w130.png): the rim, 4 down the edge (placed first, hugging it: they
# wrap round its curve in the picture, so look narrowed; laid on the face here, they come in off the edge) and an inner column
# of 3 beside them, turned 12 degrees; the tip, three rows of two, turned 8
hex_place([(641, 175), (662, 250), (680, 322), (668, 388), (591, 147), (616, 228), (641, 304)], 34 * PXM, 12.0, beside={4: (0, 150), 5: (1, 150), 6: (2, 150)})
hex_place([(425, 823), (495, 823), (454, 870), (521, 872), (481, 920), (542, 923)], 32 * PXM, 8.0)

# --- Turned end for end (the Developer 2026-10-18: "invert the shield model 180"): its wide rounded end runs on
# past the fist (the sketch art-inbox/shield/2.png: above the fist blocking, below it at rest), the narrow
# honeycomb tip toward the elbow. A half turn about its face's normal: the face still out, nothing mirrored.
# The back's hardware below is built after it, in the turned frame, round the hand and forearm as mounted.
for _bm, _c in pieces:
    for _v in _bm.verts:
        _v.co.x, _v.co.y = -_v.co.x, -_v.co.y

# --- The back (redone for the turn): the mounting spine down the middle, two rails, two cradles the forearm
# lies in (it runs from the elbow at y +2.1 to the wrist at -1.2, its outer face at z ~0.82: MechV3.SHIELD_AT),
# and the handle: the sprung bar on two posts, now where the fist closes round it (GRIP_Y, GRIP_Z; the
# fingers round the bar, the coils either side of the hand).
bz = THICK  # (the back face, at the middle: zf(0) = 0)
hull([(x, y, z) for x in (-0.36, 0.36) for y in (2.6, -2.6) for z in (bz, bz + 0.3)], "fr")
hull([(x, y, z) for x in (-0.26, 0.26) for y in (2.4, -2.4) for z in (bz + 0.3, bz + 0.4)], "groove")
RAILS = False  # (the two long thin rails either side of the spine: off, the Developer 2026-11-12: "remove the other inner long thin rectangles")
for sx in ((-1, 1) if RAILS else ()):
    hull([(x, y, z) for x in (sx * 0.98, sx * 1.12) for y in (2.8, -2.4) for z in (zf(sx * 1.05) + THICK, zf(sx * 1.05) + THICK + 0.16)], "fr")
# (the handle hardware, the Developer 2026-11-12: "rebuild our more oval original shield using the handle hardware of these
# imported shields": the Jian's bracket (tools/blender/jian_shield.py, src/jian_bracket.json) in place of the old bar on two
# posts, its sleeve, collars, coils and the forearm cradles, which stay below for HARDWARE = "bar"). Its fist's middle on
# GRIP. Held as the Jian's is (the Developer 2026-11-12: "the TSF should hold its hardware the same way as the jian's shield",
# "the hand is close to the inner surface of the shield, when it should be some clearance due to the new handle hardware"): the
# bracket at its own size, and the plate and spine moved out along -z till the spine's top meets it where the Jian's tray did.
HARDWARE = "jian"
GRIP_Y, GRIP_Z = -1.1, 1.55
JIAN_BRACKET = os.path.join(ROOT, "assets", "tsf", "jian", "src", "jian_bracket.json")
if HARDWARE == "jian":
    import json
    jb = json.load(open(JIAN_BRACKET))
    BACK = bz + 0.4  # (the spine's top)
    zs = [v[2] for v in jb["verts"]]
    tray = sorted(zs)[len(zs) // 10]  # (where it meets the Jian's tray: its lowest tenth)
    dz = tray - BACK
    for _bm, _c in pieces:
        for _v in _bm.verts:
            _v.co.z += dz
    # (the handle on the top third's border, the Developer 2026-11-12: "move the handle up so it sits on the border for the
    # top third": the plate slid along its length under the fixed grip, so the game's SHIELD_GRIP and the poses stay as they are)
    _ys = [_v.co.y for _bm, _c in pieces for _v in _bm.verts]
    DY = GRIP_Y - (min(_ys) + (max(_ys) - min(_ys)) / 3.0)
    for _bm, _c in pieces:
        for _v in _bm.verts:
            _v.co.y += DY
    HEXES[:] = [(hx, hy + DY, hr, ha) for hx, hy, hr, ha in HEXES]
    print("K89 SHIELD: plate slid %.3f along its length" % DY)
    bm = bmesh.new()
    vs = []
    for gx, gy, gz in jb["verts"]:
        vs.append(bm.verts.new((-gx, gy, max(gz, bz + dz))))  # (x mirrored: the export below mirrors it back)
    for f in jb["faces"]:
        try:
            bm.faces.new([vs[i] for i in reversed(f)])  # (the mirror's winding, undone by the export's)
        except ValueError:
            pass
    pieces.append((bm, "groove"))
else:
    for cy in (1.45, -0.35):  # the forearm cradles: a block up off the spine, a shallow saddle on top (two lips)
        hull([(x, y, z) for x in (-0.5, 0.5) for y in (cy - 0.3, cy + 0.3) for z in (bz + 0.3, 0.74)], "fr")
        for sx in (-1, 1):
            hull([(x, y, z) for x in (sx * 0.44, sx * 0.58) for y in (cy - 0.3, cy + 0.3) for z in (0.74, 0.98)], "fr")
    # (the handle where the closed fist sits, the Developer 2026-10-18: "palm facing the mech, the hand curled
    # under and around the handle": the fist's middle 3.2 below the elbow, 1.1 past the shield's middle (MechV3's
    # SHIELD_AT y -2.1), on the forearm's axis (z 1.55 off the face))
    for sx in (-1, 1):  # the handle's posts
        hull([(x, y, z) for x in (sx * 0.62, sx * 0.8) for y in (GRIP_Y - 0.16, GRIP_Y + 0.16) for z in (zf(sx * 0.7) + THICK, GRIP_Z + 0.14)], "fr")
    prism((0.0, GRIP_Y, GRIP_Z), 0.1, 1.5, (1, 0, 0), "groove", sides=10)  # the bar (the fist round its middle)
    # (the hardware's own materials, the Developer 2026-11-06: "more the hardware inside the shield e.g. the hand grips"; low
    # triangle: k89_shield_tex.py paints them) the rubber sleeve the fist closes on, a hazard collar on each post, a rubber
    # pad in each forearm cradle's saddle
    prism((0.0, GRIP_Y, GRIP_Z), 0.13, 0.86, (1, 0, 0), "intake", sides=10)
    for sx in (-1, 1):
        hull([(x, y, z) for x in (sx * 0.6, sx * 0.82) for y in (GRIP_Y - 0.18, GRIP_Y + 0.18) for z in (1.02, 1.2)], "hazard")
    for cy in (1.45, -0.35):
        hull([(x, y, z) for x in (-0.43, 0.43) for y in (cy - 0.26, cy + 0.26) for z in (0.74, 0.79)], "intake")
    for sx in (-1, 1):
        for j in range(2):  # the coils round it, outside the fist
            prism((sx * (0.5 + j * 0.06), GRIP_Y, GRIP_Z), 0.14, 0.035, (1, 0, 0), "fr", sides=10)


# --- Into Blender --------------------------------------------------------------------------------------
COL = {"intake": (0.05, 0.05, 0.06), "hazard": (0.95, 0.72, 0.1), "sin": (0.27, 0.28, 0.3), "sdk": (0.12, 0.15, 0.24), "lt": (0.84, 0.83, 0.78), "dk": (0.12, 0.15, 0.24), "fr": (0.32, 0.33, 0.35), "groove": (0.07, 0.07, 0.08), "slot": (0.03, 0.03, 0.04)}
sc = bpy.context.scene
by = {}
for bm, col in pieces:
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    by.setdefault(col, []).append(bm)
tris = 0
for col, bms in by.items():
    verts, faces = [], []
    for bm in bms:
        base = len(verts)
        for v in bm.verts:
            verts.append((-v.co.x, -v.co.z, v.co.y))  # (Godot -> Blender axes; x mirrored: the reference's front view, the hexes on its right, the notch on its left)
        bm.verts.index_update()
        for f in bm.faces:
            faces.append(tuple(base + v.index for v in reversed(f.verts)))  # (the mirror flips the winding back)
        bm.free()
    me = bpy.data.meshes.new("shield_" + col)
    me.from_pydata(verts, [], faces)
    me.validate()
    m = bpy.data.materials.new(col)
    m.diffuse_color = COL[col] + (1.0,)
    me.materials.append(m)
    o = bpy.data.objects.new(me.name, me)
    o.color = COL[col] + (1.0,)
    sc.collection.objects.link(o)
    tris += len(faces)
SRC = os.path.join(os.path.dirname(OUT), "src")
os.makedirs(SRC, exist_ok=True)
import json
with open(os.path.join(SRC, "k89_shield_hexes.json"), "w") as _f:
    json.dump(HEXES, _f)
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(SRC, "k89_shield.blend"))
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", export_apply=True, export_normals=True, export_materials="EXPORT")
print("K89 SHIELD: %s (%d triangles)" % (OUT, tris))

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
    sc.render.resolution_x, sc.render.resolution_y = 800, 1000
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    sc.collection.objects.link(cam)
    sc.camera = cam
    cam.data.lens = 50
    os.makedirs(shots, exist_ok=True)
    # (Blender axes: the face toward -Y... Godot -z is Blender +y; so the face looks toward Blender +y)
    for name, loc in (("front", (0.0, 16.0, 0.0)), ("back", (0.0, -16.0, 0.0)), ("side", (16.0, 0.0, 0.0)),
                      ("quarter", (9.0, 11.0, 4.0)), ("back_quarter", (-9.0, -11.0, 3.0)), ("bottom", (1.5, 6.0, -2.8))):
        cam.location = loc
        tgt = Vector((0.0, 0.0, -3.8)) if name == "bottom" else Vector((0.0, 0.0, 0.0))
        cam.rotation_euler = (tgt - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
        sc.render.filepath = os.path.join(shots, "shield_%s.png" % name)
        bpy.ops.render.render(write_still=True)
