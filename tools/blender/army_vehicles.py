"""The army's vehicles (scripts/allies.gd draws them, scripts/ally_meshes.gd loads them), v2 (2026-10-23). The
Developer: "all the vehicle assets could use a slight pass to improve model and texture but conservatively
triangle-wise". A conservative pass over the old GDScript builders' shapes (same sizes, pivots, seats and
muzzles: data/allies.json's crew seats and allies.gd's pivots are unchanged): cleaner silhouettes, the key details
(hatches and cupolas, vision blocks, road wheels and idlers, mudguards, lamps, grilles, mirrors), 1998 Imperial
Japanese Army olive drab with the brown camouflage patches, white stencil numbers and unit marks, and the faces
nobody sees left out (track insides, hull bottoms, the wheels' inner sides) to pay for them. Within ~+25%
triangles of the old builders a vehicle; each part has a far LOD (allies.gd shows it past FAR_D).

  python tools/blender/army_vehicles_tex.py                                     the decal atlas first
  blender -b --factory-startup --python tools/blender/army_vehicles.py           build + export
  blender -b --factory-startup --python tools/blender/army_vehicles.py -- list   ...and print every part's triangles

Out: assets/allies/army_vehicles.glb: one mesh object per kind and part, "<kind>_hull", "<kind>_turret",
"<kind>_gun", and "<kind>_<part>_far"; assets/allies/src/army_vehicles.blend.
FRAME: Godot's (x right, y up, -z the FRONT), metres, the origin on the ground under the vehicle's centre (turret
and gun parts: their own pivots, as allies.gd places them). Faces counter-clockwise seen from outside (the vehicle
shader draws both sides anyway: cull_disabled).
Per vertex: COLOR the paint (linear: the design colours below are sRGB), with the old builders' baked light (a
touch brighter on top, darker underneath) and the camouflage patches by position; UV the decal atlas
(tools/blender/army_atlas_layout.py: plain faces on its clear cell); UV2.x = 1 on number decals (the shader shifts
them across the 8 numbers by the vehicle's own); UV2.y = 1 on the camouflaged OLIVE paint (2026-11-20: the shader projects
assets/allies/vehicle_camo.png there; the old per-face brown swap, camo_brown(), is unused).
"""
import math
import os
import sys

import bpy
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import army_atlas_layout as A  # noqa: E402
import lowpoly_lib as L  # noqa: E402
from lowpoly_lib import V  # noqa: E402

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "assets", "allies")
GLB = os.path.join(OUT, "army_vehicles.glb")
BLEND = os.path.join(OUT, "src", "army_vehicles.blend")

# --- paint (sRGB design colours) -------------------------------------------------------------------------------------
OLIVE = (0.33, 0.36, 0.22)
BROWN = (0.27, 0.22, 0.145)
TRACK = (0.16, 0.15, 0.14)
RUBBER = (0.1, 0.1, 0.1)
STEEL = (0.29, 0.3, 0.28)
DARK = (0.12, 0.12, 0.11)
STEEL_DK = (0.18, 0.19, 0.18)
GLASS = (0.13, 0.16, 0.18)
CANVAS = (0.44, 0.42, 0.29)
YELLOW = (0.74, 0.58, 0.14)
ORANGE = (0.9, 0.48, 0.08)
CREAM = (0.8, 0.77, 0.68)
BAND = (0.58, 0.13, 0.11)
WHITE = (1.0, 1.0, 1.0)

CLEAR = A.centre(A.CLEAR)
CAMO = [True]


def camo_brown(at):
    n = math.sin(at.x * 0.9 + 1.3) * math.sin(at.z * 0.55 + 0.4) + 0.5 * math.sin(at.y * 1.7 + at.z * 0.8)
    return n > 0.35


def shade(c, pts):
    n = L.newell(pts)
    ctr = sum(pts, Vector()) / len(pts)
    k = c  # (the camouflage itself is the shader's now: OLIVE faces flagged in Q(), their colour just carries the light)
    s = 0.86 + 0.14 * max(n.y, 0.0)
    if n.y < -0.5:
        s *= 0.72
    lin = L.srgb(k)
    return (lin[0] * s, lin[1] * s, lin[2] * s)


def Q(m, pts, c, uvs=None, uv2=(0.0, 0.0)):
    pts = [Vector(p) for p in pts]
    if CAMO[0] and c is OLIVE:
        uv2 = (uv2[0], 1.0)  # (the camouflage paint: shaders/ally_vehicle.gdshader, assets/allies/vehicle_camo.png)
    m.face(pts, uvs or [CLEAR] * len(pts), uv2, shade(c, pts))


# --- primitives (Godot frame) ----------------------------------------------------------------------------------------

def hexa(m, c, col, skip=(), cols=None, uvs=None):
    """8 corners in cube order (bit 0 +x, bit 1 +y, bit 2 +z)."""
    c = [Vector(p) for p in c]
    F = {"-x": [c[0], c[4], c[6], c[2]], "+x": [c[1], c[3], c[7], c[5]], "bottom": [c[0], c[1], c[5], c[4]],
         "top": [c[2], c[6], c[7], c[3]], "-z": [c[0], c[2], c[3], c[1]], "+z": [c[4], c[5], c[7], c[6]]}
    for k, f in F.items():
        if k in skip:
            continue
        Q(m, f, (cols or {}).get(k, col), (uvs or {}).get(k))


def box(m, ctr, size, col, skip=("bottom",), xf=None, cols=None):
    h = Vector(size) * 0.5
    ctr = Vector(ctr)
    pts = []
    for i in range(8):
        p = ctr + Vector((h.x * (1 if i & 1 else -1), h.y * (1 if i & 2 else -1), h.z * (1 if i & 4 else -1)))
        pts.append(xf @ p if xf is not None else p)
    hexa(m, pts, col, skip, cols)


def slab(m, x, y0, y1, zf, zb, tf, tb, wb, wt, col, skip=("bottom",), cols=None):
    """A box from y0 to y1 whose front (-z) and back (+z) top edges are pulled in (zf / zb at the bottom, tf / tb at
    the top), half-widths wb (bottom) and wt (top)."""
    hexa(m, [V(x - wb, y0, zf), V(x + wb, y0, zf), V(x - wt, y1, tf), V(x + wt, y1, tf),
             V(x - wb, y0, zb), V(x + wb, y0, zb), V(x - wt, y1, tb), V(x + wt, y1, tb)], col, skip, cols)


def cyl(m, a, b, r, n, col, cap_a=False, cap_b=True, cap_col=None, cap_uv=None, phase=0.5):
    a, b = Vector(a), Vector(b)
    ax = (b - a).normalized()
    u = ax.cross(Vector((0, 1, 0)) if abs(ax.y) < 0.9 else Vector((1, 0, 0))).normalized()
    v = ax.cross(u)
    ring = [(math.cos((i + phase) / n * math.tau), math.sin((i + phase) / n * math.tau)) for i in range(n)]
    off = [(u * x + v * y) * r for x, y in ring]
    for i in range(n):
        i1 = (i + 1) % n
        Q(m, [a + off[i], a + off[i1], b + off[i1], b + off[i]], col)
    if cap_b:
        Q(m, [b + off[i] for i in range(n)], cap_col or col, [cap_uv(*ring[i]) for i in range(n)] if cap_uv else None)
    if cap_a:
        Q(m, [a + off[i] for i in reversed(range(n))], cap_col or col,
          [cap_uv(-ring[i][0], ring[i][1]) for i in reversed(range(n))] if cap_uv else None)


def disc_x(m, c, r, n, side, col, cell, depth=0.0, rim_col=None):
    """A wheel's face: an n-gon facing +x (side 1) or -x (side -1) at c, mapped on a round atlas cell; depth > 0 adds
    the tyre's tread band (n quads) behind it."""
    c = Vector(c)
    f = A.disc(cell)
    ring = [(math.cos((i + 0.5) / n * math.tau), math.sin((i + 0.5) / n * math.tau)) for i in range(n)]
    # (y up, z across: seen from +x, +z runs to the LEFT of the picture, so -z is u)
    pts = [c + V(0, y * r, -x * r * side) for x, y in ring]
    uvs = [f(x, y) for x, y in ring]
    # (seen from its own side the ring runs counter-clockwise either way: +z is screen-left from +x, right from -x)
    Q(m, pts, col, uvs)
    if depth > 0.0:
        back = [p - V(side * depth, 0, 0) for p in pts]
        for i in range(n):
            i1 = (i + 1) % n
            Q(m, [pts[i], back[i], back[i1], pts[i1]], rim_col or RUBBER)


def decal(m, ctr, n, up, w, h, cell, col=WHITE, lift=0.012, number=False, u0=0.0, v0=0.0, u1=1.0, v1=1.0):
    """A decal quad on a surface: centre, the surface's outward normal n, the picture's up (along the surface),
    w x h metres, lifted off it by lift."""
    n = Vector(n).normalized()
    up = Vector(up)
    up = (up - n * up.dot(n)).normalized()  # (in the surface's plane)
    right = up.cross(n)
    c = Vector(ctr) + n * lift
    pts = [c - right * w / 2 - up * h / 2, c + right * w / 2 - up * h / 2, c + right * w / 2 + up * h / 2, c - right * w / 2 + up * h / 2]
    m.face(pts, A.uv(cell, u0, v0, u1, v1), (1.0, 0.0) if number else (0.0, 0.0), shade(col, pts))


def prism_x(m, x0, x1, prof, col, side_cols=None, band_cell=None, skip_side=(), band_len=7.6):
    """A prism across x from x0 to x1 of a profile in the (y, z) plane, its points counter-clockwise seen from +x
    (y up, -z to the right).
    band_cell: the band's faces mapped along their length (track links). skip_side: "-x" / "+x"."""
    P0 = [V(x0, y, z) for y, z in prof]
    P1 = [V(x1, y, z) for y, z in prof]
    n = len(prof)
    for i in range(n):
        i1 = (i + 1) % n
        quad = [P0[i], P0[i1], P1[i1], P1[i]]
        uvs = None
        if band_cell is not None:
            ln = (P0[i1] - P0[i]).length / band_len
            uvs = A.uv(band_cell, 0.0, 0.0, min(ln, 1.0), 1.0)
            uvs = [uvs[0], uvs[1], uvs[2], uvs[3]]
        Q(m, quad, col, uvs)
    if "+x" not in skip_side:
        Q(m, P1, (side_cols or {}).get("+x", col))
    if "-x" not in skip_side:
        Q(m, list(reversed(P0)), (side_cols or {}).get("-x", col))


# --- running gear ----------------------------------------------------------------------------------------------------

def tracks(m, half_gap, w, h, zf, zb, n_wheels, wheel_r, skirt, far=False, skirt_h=0.45):
    """A track run either side: a loop over the idler (front) and the sprocket (back) wound round road wheels whose
    faces show under the side skirt; the run's inner side is inside the hull (left out)."""
    for s in (-1.0, 1.0):
        x = s * half_gap
        prof = [(0.02, zf + 0.55), (0.02, zb - 0.45), (0.32, zb + 0.02), (h - 0.12, zb + 0.06), (h, zb - 0.18),
                (h, zf + 0.12), (h - 0.14, zf - 0.04), (0.36, zf + 0.06)]
        if far:
            prof = [(0.02, zf + 0.55), (0.02, zb - 0.45), (h, zb), (h, zf)]
        # (the profile runs bottom-front -> bottom-back -> up the back -> top -> down the front: clockwise seen
        # from +x; prism_x wants it counter-clockwise)
        pr = list(reversed(prof))
        prism_x(m, x - w, x + w, pr, TRACK, band_cell=None if far else A.TRACK,
                skip_side=("+x",) if s < 0 else ("-x",))
        if far:
            if skirt:
                box(m, V(x + s * (w + 0.06), h * 0.78, (zf + zb) * 0.5), V(0.08, h * skirt_h, (zb - zf) * 0.92), OLIVE, skip=("bottom",))
            continue
        ox = x + s * (w + 0.015)
        for i in range(n_wheels):
            z = zf + 0.8 + (zb - 0.7 - (zf + 0.8)) * i / (n_wheels - 1)
            disc_x(m, V(ox, wheel_r + 0.04, z), wheel_r, 8, s, OLIVE, A.ROADWHEEL)
        disc_x(m, V(ox, h - 0.3, zf + 0.12), 0.27, 8, s, OLIVE, A.ROADWHEEL)   # the idler
        disc_x(m, V(ox, h - 0.28, zb - 0.16), 0.3, 8, s, STEEL, A.ROADWHEEL)   # the sprocket
        if skirt:
            sx = x + s * (w + 0.06)
            hexa(m, [V(sx - 0.04, h * (1 - skirt_h) + 0.08, zf + 0.25), V(sx + 0.04, h * (1 - skirt_h) + 0.08, zf + 0.25),
                     V(sx - 0.04, h + 0.02, zf + 0.05), V(sx + 0.04, h + 0.02, zf + 0.05),
                     V(sx - 0.04, h * (1 - skirt_h) + 0.08, zb - 0.2), V(sx + 0.04, h * (1 - skirt_h) + 0.08, zb - 0.2),
                     V(sx - 0.04, h + 0.02, zb), V(sx + 0.04, h + 0.02, zb)], OLIVE,
                 skip=("bottom", "-x" if s > 0 else "+x"))


def wheel(m, c, r, w, side, far=False, n=16):
    """A tyre (n-sided, its tread band and its outer face: the rim, holes and hub painted), axle across x; side: which
    way its face looks."""
    c = Vector(c)
    if far:
        box(m, c, V(w, r * 1.7, r * 1.7), RUBBER, skip=("bottom",))
        return
    disc_x(m, c + V(side * w * 0.5, 0, 0), r, n, side, RUBBER, A.TYRE, depth=w)


# --- the hulls -------------------------------------------------------------------------------------------------------

def mbt(far):
    hull, tur, gun = L.Model("mbt_hull"), L.Model("mbt_turret"), L.Model("mbt_gun")
    tracks(hull, 1.32, 0.36, 1.05, -3.9, 3.7, 6, 0.33, True, far)
    # The hull: a sharp glacis, the sponsons over the tracks, the engine deck behind the turret ring.
    slab(hull, 0.0, 0.45, 1.62, -4.05, 3.75, -3.1, 3.75, 1.72, 1.72, OLIVE)
    if not far:
        decal(hull, V(0, 1.625, 2.55), V(0, 1, 0), V(0, 0, -1), 2.5, 1.5, A.GRILLE, OLIVE, lift=0.008)
        hexa(hull, [V(-0.92, 1.62, -3.02), V(-0.18, 1.62, -3.02), V(-0.92, 1.72, -2.9), V(-0.18, 1.72, -2.9),
                    V(-0.92, 1.62, -2.35), V(-0.18, 1.62, -2.35), V(-0.92, 1.72, -2.4), V(-0.18, 1.72, -2.4)], OLIVE,
             skip=("bottom",))  # the driver's hatch
        for k in range(3):  # his periscopes, on the glacis' top edge
            decal(hull, V(-0.85 + k * 0.3, 1.585, -3.13), V(0, 0.63, -0.78), V(0, 1, 0.8), 0.2, 0.09, A.GLASS, OLIVE, lift=0.008)
        for s in (-1.0, 1.0):
            box(hull, V(s * 1.42, 1.36, -3.42), V(0.22, 0.18, 0.12), STEEL)  # headlight boxes, their guards
            decal(hull, V(s * 1.42, 1.36, -3.48), V(0, 0, -1), V(0, 1, 0), 0.16, 0.16, A.LAMP, STEEL, lift=0.004)
            box(hull, V(s * 1.2, 1.7, 3.2), V(0.5, 0.18, 0.7), STEEL)  # stowage bins
            hexa(hull, [V(s * 1.0 - 0.36, 1.1, -4.18), V(s * 1.0 + 0.36, 1.1, -4.18), V(s * 1.0 - 0.36, 1.18, -4.1), V(s * 1.0 + 0.36, 1.18, -4.1),
                        V(s * 1.0 - 0.36, 1.1, -3.9), V(s * 1.0 + 0.36, 1.1, -3.9), V(s * 1.0 - 0.36, 1.18, -3.9), V(s * 1.0 + 0.36, 1.18, -3.9)],
                 OLIVE, skip=("bottom", "+z"))  # front mudguards
            decal(hull, V(s * 1.25, 1.1, 3.76), V(0, 0, 1), V(0, 1, 0), 0.22, 0.22, A.TAIL, OLIVE, lift=0.006)
        decal(hull, V(0, 0.95, 3.76), V(0, 0, 1), V(0, 1, 0), 1.0, 0.5, A.VENT, OLIVE, lift=0.006)  # the exhaust
        decal(hull, V(0.75, 1.0, -3.603), V(0, 0.63, -0.78), V(0, 1, 0.8), 0.36, 0.36, A.UNIT, OLIVE, lift=0.008)
        decal(hull, V(-0.55, 1.0, -3.603), V(0, 0.63, -0.78), V(0, 1, 0.8), 0.5, 0.25, A.NUMBERS[0], OLIVE, number=True, lift=0.008)
    # The turret: low and angular, a wedged front, a long bustle, the commander's cupola on the right.
    hexa(tur, [V(-1.62, 0.0, -2.0), V(1.62, 0.0, -2.0), V(-1.45, 0.92, -1.75), V(1.45, 0.92, -1.75),
               V(-1.62, 0.0, 1.6), V(1.62, 0.0, 1.6), V(-1.5, 0.92, 1.6), V(1.5, 0.92, 1.6)], OLIVE, skip=("bottom",))
    slab(tur, 0.0, 0.08, 0.86, 1.55, 3.0, 1.55, 2.9, 1.35, 1.3, OLIVE, skip=("bottom", "-z"))  # bustle
    if far:
        box(tur, V(0.75, 1.0, 0.25), V(0.8, 0.2, 0.8), OLIVE)
    else:
        # The cupola: a six-sided drum, vision blocks round it, its hatch.
        cx, cz = 0.75, 0.25
        ring0 = L.ring(0.9, 0.42, 0.42, 6, 0.0, cx, cz)
        ring1 = L.ring(1.12, 0.38, 0.38, 6, 0.0, cx, cz)
        for k in range(6):
            k1 = (k + 1) % 6
            Q(tur, [ring0[k], ring1[k], ring1[k1], ring0[k1]], OLIVE)
            mid = (ring0[k] + ring1[k] + ring0[k1] + ring1[k1]) * 0.25
            nrm = L.newell([ring0[k], ring1[k], ring1[k1], ring0[k1]])
            if k in (0, 1, 5):
                decal(tur, mid + V(0, 0.02, 0), nrm, V(0, 1, 0), 0.2, 0.08, A.GLASS, OLIVE, lift=0.006)
        Q(tur, list(reversed(ring1)), OLIVE)
        box(tur, V(-0.7, 1.0, 0.1), V(0.6, 0.16, 0.6), OLIVE)  # the loader's hatch
        box(tur, V(0.75, 1.3, -0.05), V(0.1, 0.3, 0.1), STEEL)  # the MG's pintle
        cyl(tur, V(0.75, 1.42, 0.05), V(0.75, 1.42, -1.1), 0.045, 5, DARK, cap_b=False)  # 12.7 mm
        box(tur, V(0.75, 1.42, -0.02), V(0.14, 0.16, 0.36), DARK)  # its receiver
        box(tur, V(-1.0, 1.02, -1.25), V(0.38, 0.28, 0.42), OLIVE)  # the gunner's sight
        decal(tur, V(-1.0, 1.04, -1.465), V(0, 0, -1), V(0, 1, 0), 0.3, 0.17, A.GLASS, OLIVE, lift=0.004)
        box(tur, V(0.0, 1.12, 1.9), V(0.06, 0.45, 0.06), STEEL)  # the wind sensor's mast
        for s in (-1.0, 1.0):
            hexa(tur, [V(s * 1.48 - 0.16, 0.55, -1.25), V(s * 1.48 + 0.16, 0.55, -1.25), V(s * 1.48 - 0.16, 0.92, -1.15), V(s * 1.48 + 0.16, 0.92, -1.15),
                       V(s * 1.48 - 0.16, 0.55, -0.75), V(s * 1.48 + 0.16, 0.55, -0.75), V(s * 1.48 - 0.16, 0.92, -0.75), V(s * 1.48 + 0.16, 0.92, -0.75)],
                 DARK, skip=("bottom",))  # the smoke dischargers' block
            box(tur, V(s * 1.7, 0.5, 0.9), V(0.12, 0.5, 1.3), OLIVE, skip=("bottom", "-x" if s > 0 else "+x"))  # side bins
            decal(tur, V(s * 1.765, 0.55, 0.5), V(s, 0, 0), V(0, 1, 0), 0.55, 0.28, A.NUMBERS[0], OLIVE, number=True, lift=0.006)
        decal(tur, V(0, 0.5, 3.0), V(0, 0, 1), V(0, 1, 0), 0.4, 0.4, A.SUN, OLIVE, lift=0.006)
        # whip antennas at the bustle's corners (single quads: the shader draws both sides)
        for s in (-1.0, 1.0):
            Q(tur, [V(s * 1.1 - 0.012, 0.86, 2.6), V(s * 1.1 + 0.012, 0.86, 2.6), V(s * 1.1 + 0.004, 3.1, 2.75), V(s * 1.1 - 0.004, 3.1, 2.75)], DARK)
    box(gun, V(0, 0, -0.15), V(0.9, 0.6, 0.5), OLIVE, skip=("+z",))  # the mantlet
    cyl(gun, V(0, 0, -0.3), V(0, 0, -5.6), 0.11, 6 if not far else 4, STEEL, cap_b=not far, cap_col=DARK)
    if not far:
        cyl(gun, V(0, 0, -2.4), V(0, 0, -3.3), 0.17, 6, OLIVE, cap_a=True)  # the fume extractor
        cyl(gun, V(0, 0, -4.4), V(0, 0, -4.75), 0.135, 6, OLIVE, cap_a=False, cap_b=False)  # a thermal sleeve's band
    return {"hull": hull, "turret": tur, "gun": gun}


def ifv(far):
    hull, tur, gun = L.Model("ifv_hull"), L.Model("ifv_turret"), L.Model("ifv_gun")
    tracks(hull, 1.28, 0.34, 0.95, -3.1, 3.1, 6, 0.3, True, far)
    # A tall boxy hull for the dismounts in the back, a sharp glacis, the rear door.
    slab(hull, 0.0, 0.42, 2.05, -3.4, 3.2, -2.2, 3.1, 1.62, 1.55, OLIVE)
    if not far:
        box(hull, V(0, 1.3, 3.2), V(1.4, 1.2, 0.08), STEEL, skip=("bottom", "-z"))  # the rear door
        decal(hull, V(0.45, 1.65, 3.245), V(0, 0, 1), V(0, 1, 0), 0.22, 0.14, A.GLASS, STEEL, lift=0.006)
        hexa(hull, [V(-1.15, 2.05, -2.05), V(-0.55, 2.05, -2.05), V(-1.15, 2.15, -1.95), V(-0.55, 2.15, -1.95),
                    V(-1.15, 2.05, -1.45), V(-0.55, 2.05, -1.45), V(-1.15, 2.15, -1.5), V(-0.55, 2.15, -1.5)], OLIVE, skip=("bottom",))
        for k in range(3):
            decal(hull, V(-1.2 + k * 0.3, 1.98, -2.251), V(0, 0.59, -0.81), V(0, 1, 0.74), 0.2, 0.08, A.GLASS, OLIVE, lift=0.008)
        for k in range(3):  # firing ports
            for s in (-1.0, 1.0):
                decal(hull, V(s * 1.6, 1.65, 0.6 + k * 0.9), V(s, 0.04, 0), V(0, 1, 0), 0.34, 0.2, A.GLASS, OLIVE, lift=0.012)
        for s in (-1.0, 1.0):
            box(hull, V(s * 1.3, 1.25, -3.05), V(0.2, 0.16, 0.12), STEEL)
            decal(hull, V(s * 1.3, 1.25, -3.11), V(0, 0, -1), V(0, 1, 0), 0.15, 0.15, A.LAMP, STEEL, lift=0.004)
            decal(hull, V(s * 1.2, 0.9, 3.21), V(0, 0, 1), V(0, 1, 0), 0.2, 0.2, A.TAIL, OLIVE, lift=0.006)
        decal(hull, V(0, 2.06, 1.3), V(0, 1, 0), V(0, 0, -1), 1.4, 0.9, A.GRILLE, OLIVE, lift=0.006)
        decal(hull, V(0.75, 1.0, -2.973), V(0, 0.59, -0.81), V(0, 1, 0.74), 0.34, 0.34, A.UNIT, OLIVE, lift=0.008)
        decal(hull, V(-0.45, 1.0, -2.973), V(0, 0.59, -0.81), V(0, 1, 0.74), 0.48, 0.24, A.NUMBERS[0], OLIVE, number=True, lift=0.008)
        for s in (-1.0, 1.0):
            decal(hull, V(s * 1.598, 1.0, -1.2), V(s, 0.04, 0), V(0, 1, 0), 0.55, 0.28, A.NUMBERS[0], OLIVE, number=True, lift=0.012)
    hexa(tur, [V(-0.95, 0.0, -1.1), V(0.95, 0.0, -1.1), V(-0.8, 0.7, -0.85), V(0.8, 0.7, -0.85),
               V(-0.95, 0.0, 1.2), V(0.95, 0.0, 1.2), V(-0.85, 0.7, 1.1), V(0.85, 0.7, 1.1)], OLIVE, skip=("bottom",))
    if not far:
        box(tur, V(0.45, 0.8, 0.3), V(0.55, 0.18, 0.55), OLIVE)  # the commander's hatch
        decal(tur, V(0.45, 0.8, 0.022), V(0, 0, -1), V(0, 1, 0), 0.3, 0.1, A.GLASS, OLIVE, lift=0.006)
        box(tur, V(-0.45, 0.82, -0.55), V(0.3, 0.25, 0.35), OLIVE)  # the gunner's sight
        decal(tur, V(-0.45, 0.84, -0.735), V(0, 0, -1), V(0, 1, 0), 0.24, 0.15, A.GLASS, OLIVE, lift=0.004)
        for s in (-1.0, 1.0):
            box(tur, V(s * 1.1, 0.45, 0.35), V(0.25, 0.38, 1.0), OLIVE, skip=("bottom", "-x" if s > 0 else "+x"))  # the ATM boxes
            decal(tur, V(s * 1.1, 0.45, -0.162), V(0, 0, -1), V(0, 1, 0), 0.2, 0.3, A.VENT, OLIVE, lift=0.004)
            Q(tur, [V(s * 0.6 - 0.01, 0.7, 0.95), V(s * 0.6 + 0.01, 0.7, 0.95), V(s * 0.6 + 0.004, 2.6, 1.05), V(s * 0.6 - 0.004, 2.6, 1.05)], DARK)
    else:
        for s in (-1.0, 1.0):
            box(tur, V(s * 1.1, 0.45, 0.35), V(0.25, 0.38, 1.0), OLIVE, skip=("bottom", "-x" if s > 0 else "+x"))
    box(gun, V(0, 0, -0.1), V(0.45, 0.35, 0.4), OLIVE, skip=("+z",))
    cyl(gun, V(0, 0, -0.25), V(0, 0, -3.0), 0.06, 6 if not far else 4, STEEL, cap_b=False)
    if not far:
        cyl(gun, V(0, 0, -2.6), V(0, 0, -3.05), 0.09, 6, DARK, cap_a=True, cap_col=DARK)  # the muzzle brake
    return {"hull": hull, "turret": tur, "gun": gun}


def spg(far):
    hull, tur, gun = L.Model("spg_hull"), L.Model("spg_turret"), L.Model("spg_gun")
    tracks(hull, 1.35, 0.36, 1.0, -3.6, 3.6, 6, 0.32, True, far)
    slab(hull, 0.0, 0.45, 1.55, -3.85, 3.65, -2.9, 3.65, 1.72, 1.72, OLIVE)
    if not far:
        hexa(hull, [V(-0.9, 1.55, -2.85), V(-0.2, 1.55, -2.85), V(-0.9, 1.65, -2.75), V(-0.2, 1.65, -2.75),
                    V(-0.9, 1.55, -2.25), V(-0.2, 1.55, -2.25), V(-0.9, 1.65, -2.3), V(-0.2, 1.65, -2.3)], OLIVE, skip=("bottom",))
        for k in range(2):
            decal(hull, V(-0.75 + k * 0.35, 1.52, -2.926), V(0, 0.65, -0.76), V(0, 1, 0.86), 0.2, 0.09, A.GLASS, OLIVE, lift=0.008)
        for s in (-1.0, 1.0):
            box(hull, V(s * 1.4, 1.3, -3.25), V(0.2, 0.16, 0.12), STEEL)
            decal(hull, V(s * 1.4, 1.3, -3.31), V(0, 0, -1), V(0, 1, 0), 0.15, 0.15, A.LAMP, STEEL, lift=0.004)
            decal(hull, V(s * 1.25, 1.0, 3.66), V(0, 0, 1), V(0, 1, 0), 0.22, 0.22, A.TAIL, OLIVE, lift=0.006)
        decal(hull, V(0.7, 1.0, -3.375), V(0, 0.65, -0.76), V(0, 1, 0.86), 0.34, 0.34, A.UNIT, OLIVE, lift=0.008)
        decal(hull, V(-0.5, 1.0, -3.375), V(0, 0.65, -0.76), V(0, 1, 0.86), 0.48, 0.24, A.NUMBERS[0], OLIVE, number=True, lift=0.008)
    # A big slab-sided turret set well back, for the long 155 mm.
    hexa(tur, [V(-1.65, 0.0, -1.7), V(1.65, 0.0, -1.7), V(-1.5, 1.45, -1.35), V(1.5, 1.45, -1.35),
               V(-1.65, 0.0, 2.4), V(1.65, 0.0, 2.4), V(-1.55, 1.45, 2.4), V(1.55, 1.45, 2.4)], OLIVE, skip=("bottom",))
    if not far:
        box(tur, V(0.8, 1.55, 0.4), V(0.7, 0.2, 0.7), OLIVE)  # the commander's hatch
        for k in range(3):
            decal(tur, V(0.6 + k * 0.2, 1.55, 0.04), V(0, 0, -1), V(0, 1, 0), 0.14, 0.08, A.GLASS, OLIVE, lift=0.006)
        box(tur, V(-0.6, 1.52, 1.2), V(0.6, 0.14, 0.6), OLIVE)  # the loader's hatch
        cyl(tur, V(0.8, 1.78, 0.75), V(0.8, 1.78, -0.4), 0.045, 5, DARK, cap_b=False)  # the MG
        box(tur, V(0.8, 1.7, 0.6), V(0.1, 0.2, 0.1), STEEL)
        for s in (-1.0, 1.0):
            box(tur, V(s * 1.62, 0.7, 1.2), V(0.04, 0.9, 0.8), STEEL, skip=("bottom", "-x" if s > 0 else "+x"))  # side doors
            decal(tur, V(s * 1.62, 1.0, -0.4), V(s, 0.1, 0), V(0, 1, 0), 0.62, 0.31, A.NUMBERS[0], OLIVE, number=True, lift=0.01)
            hexa(tur, [V(s * 1.45 - 0.14, 0.95, -1.6), V(s * 1.45 + 0.14, 0.95, -1.6), V(s * 1.42 - 0.14, 1.25, -1.5), V(s * 1.42 + 0.14, 1.25, -1.5),
                       V(s * 1.45 - 0.14, 0.95, -1.2), V(s * 1.45 + 0.14, 0.95, -1.2), V(s * 1.42 - 0.14, 1.25, -1.2), V(s * 1.42 + 0.14, 1.25, -1.2)],
                 DARK, skip=("bottom", "+z"))  # smoke dischargers
        decal(tur, V(0, 0.8, 2.41), V(0, 0, 1), V(0, 1, 0), 0.4, 0.4, A.SUN, OLIVE, lift=0.006)
        decal(tur, V(-1.0, 1.0, -1.55), V(0, 0.24, -1), V(0, 1, 0.24), 0.3, 0.18, A.GLASS, OLIVE, lift=0.006)
        Q(tur, [V(-1.2 - 0.01, 1.45, 2.2), V(-1.2 + 0.01, 1.45, 2.2), V(-1.2 + 0.004, 3.6, 2.35), V(-1.2 - 0.004, 3.6, 2.35)], DARK)
    box(gun, V(0, 0, -0.1), V(0.8, 0.7, 0.5), OLIVE, skip=("+z",))
    cyl(gun, V(0, 0, -0.3), V(0, 0, -7.2), 0.12, 6 if not far else 4, STEEL, cap_b=False)
    box(gun, V(0, 0, -7.3), V(0.4, 0.3, 0.45), DARK, skip=())  # the muzzle brake
    if not far:
        cyl(gun, V(0, 0, -3.6), V(0, 0, -4.4), 0.17, 6, OLIVE, cap_a=True)  # the fume extractor
    return {"hull": hull, "turret": tur, "gun": gun}


def jeep(far):
    hull, gun = L.Model("jeep_hull"), L.Model("jeep_gun")
    for z in (-1.35, 1.25):
        for s in (-1.0, 1.0):
            wheel(hull, V(s * 0.82, 0.38, z), 0.38, 0.26, s, far)
    box(hull, V(0, 0.62, 0), V(1.55, 0.3, 3.7), STEEL, skip=("bottom", "top"))  # chassis
    slab(hull, 0.0, 0.75, 1.2, -1.95, -0.45, -1.9, -0.6, 0.86, 0.8, OLIVE, skip=("bottom", "+z"))  # the bonnet
    box(hull, V(0, 0.95, 0.75), V(1.7, 0.42, 2.4), OLIVE)  # the tub
    if far:
        box(hull, V(0, 1.45, -0.42), V(1.5, 0.55, 0.05), GLASS, skip=())
        box(hull, V(0, 1.6, 1.5), V(0.1, 0.9, 0.1), STEEL, skip=("bottom",))  # the MG post (the near gun rides it)
        return {"hull": hull, "turret": None, "gun": None}
    # the windscreen in its frame (folded up), the grille and lamps, wings over the front wheels
    hexa(hull, [V(-0.76, 1.17, -0.45), V(0.76, 1.17, -0.45), V(-0.76, 1.76, -0.38), V(0.76, 1.76, -0.38),
                V(-0.76, 1.17, -0.41), V(0.76, 1.17, -0.41), V(-0.76, 1.76, -0.34), V(0.76, 1.76, -0.34)], OLIVE,
         skip=("bottom",), uvs={"-z": [A.uv(A.WINDSCREEN)[i] for i in (1, 2, 3, 0)]})
    decal(hull, V(0, 0.98, -1.96), V(0, 0, -1), V(0, 1, 0), 0.9, 0.36, A.VENT, OLIVE, lift=0.004)
    for s in (-1.0, 1.0):
        decal(hull, V(s * 0.6, 1.0, -1.96), V(0, 0, -1), V(0, 1, 0), 0.2, 0.2, A.LAMP, OLIVE, lift=0.006)
        hexa(hull, [V(s * 0.93 - 0.13, 0.86, -1.82), V(s * 0.93 + 0.13, 0.86, -1.82), V(s * 0.93 - 0.13, 0.98, -1.72), V(s * 0.93 + 0.13, 0.98, -1.72),
                    V(s * 0.93 - 0.13, 0.86, -0.9), V(s * 0.93 + 0.13, 0.86, -0.9), V(s * 0.93 - 0.13, 0.98, -0.95), V(s * 0.93 + 0.13, 0.98, -0.95)],
             OLIVE, skip=("bottom",))  # wings
        box(hull, V(s * 0.8, 1.55, 0.95), V(0.06, 0.95, 0.06), STEEL, skip=("bottom", "top"))  # the roll bar's legs
        box(hull, V(s * 0.38, 0.92, 0.25), V(0.42, 0.12, 0.42), DARK, skip=("bottom",))  # the seats
        box(hull, V(s * 0.38, 1.17, 0.47), V(0.42, 0.45, 0.08), DARK, skip=("bottom",))
        box(hull, V(s * 0.92, 1.3, -0.48), V(0.04, 0.16, 0.12), DARK, skip=("bottom",))  # mirrors
        decal(hull, V(s * 0.7, 0.85, 1.96), V(0, 0, 1), V(0, 1, 0), 0.16, 0.16, A.TAIL, OLIVE, lift=0.006)
    box(hull, V(0, 2.02, 0.95), V(1.66, 0.06, 0.06), STEEL, skip=())
    cyl(hull, V(-0.5, 1.0, 1.95), V(-0.5, 1.0, 2.15), 0.33, 8, RUBBER, cap_b=True, cap_uv=A.disc(A.TYRE))  # the spare
    box(hull, V(0.45, 1.05, 2.02), V(0.3, 0.42, 0.12), OLIVE)  # a jerrycan
    box(hull, V(0, 1.6, 1.5), V(0.1, 0.9, 0.1), STEEL, skip=("bottom",))  # the MG post
    decal(hull, V(0, 0.8, -1.98), V(0, 0, -1), V(0, 1, 0), 0.5, 0.13, A.PLATE, OLIVE, lift=0.006)
    decal(hull, V(0.0, 0.85, 1.96), V(0, 0, 1), V(0, 1, 0), 0.4, 0.1, A.PLATE, OLIVE, lift=0.006)
    for s in (-1.0, 1.0):
        decal(hull, V(s * 0.852, 0.98, 0.7), V(s, 0, 0), V(0, 1, 0), 0.4, 0.2, A.NUMBERS[0], OLIVE, number=True, lift=0.006)
    box(gun, V(0, 0, 0.15), V(0.16, 0.18, 0.5), DARK, skip=())
    cyl(gun, V(0, 0, -0.1), V(0, 0, -1.0), 0.035, 5, DARK, cap_b=False)
    box(gun, V(0, -0.12, 0.1), V(0.05, 0.12, 0.12), DARK, skip=("top",))  # its ammunition box's feed
    return {"hull": hull, "turret": None, "gun": gun}


def truck_base(m, long_frame, far, cab_col=OLIVE):
    """The chassis and cab the cargo truck, the rocket launcher and the convoy trucks share."""
    for z in (-2.4, 1.0, 2.45):
        for s in (-1.0, 1.0):
            wheel(m, V(s * 1.0, 0.52, z), 0.52, 0.38, s, far)
    box(m, V(0, 0.95, 0.1), V(1.2, 0.35, 6.9 if long_frame else 6.6), STEEL, skip=("bottom", "top"))
    # The cab: forward control, a flat face, its windscreen, side windows, a roof hatch.
    slab(m, 0.0, 1.0, 2.68, -3.55, -1.6, -3.368, -1.736, 1.22, 1.156, cab_col)
    slab(m, 0.0, 2.68, 2.85, -3.368, -1.736, -3.22, -1.85, 1.156, 1.0, cab_col)  # (the roof's bevel: not one flat block)
    if far:
        box(m, V(0, 2.3, -3.42), V(2.1, 0.55, 0.06), GLASS, skip=())
        return
    # (the windscreen on the cab's sloped face: its plane from (y 1.95, z -3.43) up to (2.68, -3.37))
    decal(m, V(0, 2.31, -3.408), V(0, 0.107, -0.994), V(0, 1, 0), 2.05, 0.72, A.WINDSCREEN, cab_col, lift=0.01)
    for s in (-1.0, 1.0):
        decal(m, V(s * 1.171, 2.3, -2.55), V(s, 0.038, 0), V(0, 1, 0), 0.86, 0.55, A.CAB_SIDE, cab_col, lift=0.01)
        # mudguards: a wing over the front wheel, a flat guard over the rear pair
        hexa(m, [V(s * 1.0 - 0.24, 1.0, -3.0), V(s * 1.0 + 0.24, 1.0, -3.0), V(s * 1.0 - 0.24, 1.12, -2.85), V(s * 1.0 + 0.24, 1.12, -2.85),
                 V(s * 1.0 - 0.24, 1.0, -1.8), V(s * 1.0 + 0.24, 1.0, -1.8), V(s * 1.0 - 0.24, 1.12, -1.95), V(s * 1.0 + 0.24, 1.12, -1.95)],
             cab_col, skip=("bottom",))
        box(m, V(s * 1.0, 1.12, 1.72), V(0.46, 0.05, 2.35), DARK, skip=())
        box(m, V(s * 1.27, 2.2, -3.3), V(0.04, 0.32, 0.16), DARK)  # mirrors on their arms
        box(m, V(s * 1.22, 2.42, -3.25), V(0.08, 0.04, 0.04), STEEL, skip=())
        decal(m, V(s * 0.85, 1.3, -3.517), V(0, 0.107, -0.994), V(0, 1, 0), 0.24, 0.24, A.LAMP, cab_col, lift=0.01)
        decal(m, V(s * 0.95, 0.95, 3.55), V(0, 0, 1), V(0, 1, 0), 0.2, 0.2, A.TAIL, STEEL, lift=0.01)
    decal(m, V(0, 1.62, -3.483), V(0, 0.107, -0.994), V(0, 1, 0), 1.1, 0.45, A.VENT, cab_col, lift=0.01)  # the grille
    box(m, V(0, 1.05, -3.65), V(2.3, 0.22, 0.15), STEEL, skip=())
    decal(m, V(0, 1.05, -3.73), V(0, 0, -1), V(0, 1, 0), 0.5, 0.13, A.PLATE, STEEL, lift=0.004)
    box(m, V(0.45, 2.9, -2.4), V(0.6, 0.1, 0.6), cab_col)  # the roof hatch
    cyl(m, V(1.2, 2.0, -1.62), V(1.2, 3.05, -1.62), 0.04, 6, DARK)  # the exhaust stack
    cyl(m, V(-1.06, 0.74, -1.55), V(-1.06, 0.74, 0.25), 0.23, 8, STEEL, cap_a=True)  # the fuel tank
    box(m, V(1.06, 0.8, -0.7), V(0.3, 0.3, 0.8), STEEL)  # the battery and tool box
    decal(m, V(-0.75, 2.86, -2.6), V(0, 1, 0), V(0, 0, -1), 0.5, 0.25, A.NUMBERS[0], cab_col, number=True, lift=0.006)


def truck(far):
    hull = L.Model("truck_hull")
    truck_base(hull, False, far)
    # The cargo bed (drop sides), a canvas tilt over hoops, the open back.
    box(hull, V(0, 1.45, 1.2), V(2.4, 0.6, 4.6), OLIVE)
    slab(hull, 0.0, 1.75, 3.2, -1.1, 3.5, -0.95, 3.4, 1.2, 1.0, CANVAS, skip=("bottom",) if far else ("bottom", "+z", "-x", "+x"))
    if not far:
        cu = A.uv(A.CANVAS)
        # the tilt's sides mapped with its folds and ropes (bottom-left, bottom-right, top-right, top-left as seen)
        Q(hull, [V(1.205, 1.75, 3.5), V(1.205, 1.75, -1.1), V(1.005, 3.2, -0.95), V(1.005, 3.2, 3.4)], CANVAS, cu)
        Q(hull, [V(-1.205, 1.75, -1.1), V(-1.205, 1.75, 3.5), V(-1.005, 3.2, 3.4), V(-1.005, 3.2, -0.95)], CANVAS, cu)
        for s in (-1.0, 1.0):
            for k in range(4):  # the drop sides' hinges / stakes
                box(hull, V(s * 1.215, 1.45, -0.8 + k * 1.3), V(0.04, 0.6, 0.08), STEEL, skip=("bottom", "top"))
        hexa(hull, [V(-1.2, 1.75, 3.5), V(1.2, 1.75, 3.5), V(-1.0, 3.2, 3.4), V(1.0, 3.2, 3.4),
                    V(-1.2, 1.75, 3.5), V(1.2, 1.75, 3.5), V(-1.0, 3.2, 3.4), V(1.0, 3.2, 3.4)], DARK,
             skip=("bottom", "top", "-x", "+x", "-z"))  # (the open back: dark inside)
        decal(hull, V(0, 1.45, 3.505), V(0, 0, 1), V(0, 1, 0), 0.55, 0.28, A.NUMBERS[0], OLIVE, number=True)
        decal(hull, V(0.9, 1.45, 3.505), V(0, 0, 1), V(0, 1, 0), 0.3, 0.3, A.UNIT, OLIVE)
    return {"hull": hull, "turret": None, "gun": None}


def supply_frame(far):
    hull = L.Model("supply_frame_hull")
    truck_base(hull, True, far)
    box(hull, V(0, 1.25, 1.3), V(2.5, 0.25, 4.8), STEEL)  # the flatbed
    for x in (-0.8, 0.8):
        box(hull, V(x, 1.85, 1.3), V(0.35, 0.95, 4.6), YELLOW)  # the folded columns
    if not far:
        for z in (-0.6, 0.5, 1.6, 2.7):
            box(hull, V(0, 2.38, z), V(1.95, 0.14, 0.18), STEEL, skip=("bottom",))  # their cross-braces
        for s in (-1.0, 1.0):
            decal(hull, V(s * 1.255, 1.25, 1.3), V(s, 0, 0), V(0, 1, 0), 4.6, 0.22, A.HAZARD, STEEL, lift=0.006)
            decal(hull, V(s * 1.155, 2.6, 1.3), V(s, 0, 0), V(0, 1, 0), 4.8, 0.26, A.HAZARD, YELLOW, lift=0.006)
        box(hull, V(0, 3.05, -1.25), V(0.5, 0.25, 0.3), ORANGE)  # the beacon
    box(hull, V(0, 2.6, 1.3), V(2.3, 0.3, 4.9), YELLOW)  # the folded beam
    return {"hull": hull, "turret": None, "gun": None}


def supply_ammo(far):
    hull = L.Model("supply_ammo_hull")
    truck_base(hull, False, far)
    box(hull, V(0, 2.15, 1.25), V(2.45, 2.0, 4.5), OLIVE)  # the box body
    box(hull, V(0.75, 3.35, -0.6), V(0.4, 0.4, 0.4), STEEL)  # the crane's turret
    box(hull, V(0.75, 3.55, 1.2), V(0.25, 0.25, 3.6), YELLOW)  # its boom, stowed
    if not far:
        box(hull, V(0, 2.15, 3.52), V(2.2, 1.7, 0.05), STEEL, skip=("bottom", "-z"))  # the rear doors
        Q(hull, [V(0, 1.3, 3.547), V(0.012, 1.3, 3.547), V(0.012, 3.0, 3.547), V(0, 3.0, 3.547)], DARK)  # their gap
        decal(hull, V(0, 2.6, 3.546), V(0, 0, 1), V(0, 1, 0), 1.6, 0.35, A.AMMO, STEEL, lift=0.004)
        for s in (-1.0, 1.0):
            decal(hull, V(s * 1.226, 2.6, 1.25), V(s, 0, 0), V(0, 1, 0), 2.4, 0.5, A.AMMO, OLIVE, lift=0.006)
            decal(hull, V(s * 1.226, 1.65, 2.6), V(s, 0, 0), V(0, 1, 0), 0.5, 0.36, A.VENT, OLIVE, lift=0.006)
            box(hull, V(s * 0.45, 3.3, 3.2), V(0.12, 0.3, 0.12), ORANGE)  # marker lamps
        box(hull, V(0.75, 3.2, 3.0), V(0.3, 0.12, 0.3), STEEL)  # the boom's rest
    return {"hull": hull, "turret": None, "gun": None}


def supply_rig(far):
    """THE RIG TRUCK (the Developer 2026-11-05: "do a simpler reloading frame, a truck with a telescoping bit on the
    back"; concept art-inbox/rig-truck-concept-20261105185043.png): one per bay. The 6x6 chassis and cab, a low
    equipment bed, the mast's pedestal and hinge at the very back, the outriggers' housings. The mast, its head and
    crossbar, the clamp arms and the jacks are their own parts ("rig_*" below: scripts/resupply.gd moves them)."""
    hull = L.Model("supply_rig_hull")
    truck_base(hull, True, far)
    box(hull, V(0, 1.25, 0.6), V(2.45, 0.3, 5.6), STEEL)  # the bed
    box(hull, V(0, 1.75, 0.0), V(2.3, 0.7, 2.6), OLIVE)  # the power pack / hydraulics box
    box(hull, V(0, 2.55, 3.0), V(1.5, 2.3, 1.3), OLIVE)  # the mast's pedestal (its hinge on top, y 3.5)
    box(hull, V(0, 1.85, 1.95), V(1.1, 0.5, 0.6), STEEL)  # the hydraulic ram's foot
    for s in (-1.0, 1.0):
        box(hull, V(s * 0.95, 1.05, 3.0), V(0.6, 0.45, 0.6), STEEL_DK)  # the rear outriggers' housings
        box(hull, V(s * 0.95, 1.05, -0.9), V(0.6, 0.45, 0.6), STEEL_DK)  # and the front pair
    if not far:
        for s in (-1.0, 1.0):
            decal(hull, V(s * 1.156, 1.75, 0.0), V(s, 0, 0), V(0, 1, 0), 2.4, 0.3, A.HAZARD, OLIVE, lift=0.006)
            decal(hull, V(s * 0.756, 3.4, 3.0), V(s, 0, 0), V(0, 1, 0), 1.2, 0.2, A.HAZARD, OLIVE, lift=0.006)
            decal(hull, V(s * 1.156, 1.75, -0.9), V(s, 0, 0), V(0, 1, 0), 0.5, 0.36, A.VENT, OLIVE, lift=0.006)
        box(hull, V(0, 3.75, 3.0), V(1.2, 0.2, 0.5), STEEL)  # the hinge block
        box(hull, V(0, 3.05, -1.25), V(0.5, 0.25, 0.3), ORANGE)  # the cab's beacon
        decal(hull, V(0, 1.25, 3.405), V(0, 0, 1), V(0, 1, 0), 2.2, 0.25, A.HAZARD, STEEL, lift=0.006)
    return {"hull": hull, "turret": None, "gun": None}


# --- THE RIG's moving parts (scripts/resupply.gd: _rig_build) --------------------------------------------------------
# Each in its own pivot's frame. Mast sections along +Y from their foot (the mast's root at the hinge, truck-local
# (0, 3.5, 3.0)); the head on the top section's top; the crossbar half reaching +X from the head's centre (the left one
# mirrored); the clamp arm from its pivot at the bar's end: down, then back (+Z, towards the TSF) and in (-X) to the
# shoulder clamp; the outrigger beam sliding out along +X, its jack down -Y from the beam's end.
MAST = [(1.0, 4.6), (0.8, 3.3), (0.62, 3.3), (0.46, 3.3)]  # (width, length) of each section, the base first


def collar(m, y, w):
    """A hazard collar round a section's top: alternate yellow / black bands."""
    for k in range(2):
        box(m, V(0, y - 0.12 - k * 0.24, 0), V(w + 0.08, 0.12, w + 0.08), YELLOW if k == 0 else DARK, skip=())


def rig_parts():
    out = []
    for i, (w, ln) in enumerate(MAST):
        m = L.Model("rig_mast%d" % i)
        box(m, V(0, ln * 0.5, 0), V(w, ln, w), OLIVE, skip=())
        collar(m, ln, w)
        if i == 0:
            box(m, V(0, 0.15, 0), V(w + 0.3, 0.3, w + 0.3), STEEL, skip=())  # its foot on the hinge
            box(m, V(0, 1.4, -w * 0.5 - 0.15), V(0.3, 1.8, 0.3), STEEL_DK, skip=())  # the raising ram's eye
        out.append(m)
    hd = L.Model("rig_head")
    box(hd, V(0, 0.45, 0), V(1.3, 0.9, 1.3), OLIVE, skip=())  # the head
    box(hd, V(0, 0.3, 0), V(2.8, 0.6, 0.7), STEEL, skip=())  # the crossbar's centre sleeve
    box(hd, V(0, 0.4, 0.9), V(0.5, 0.4, 1.8), STEEL, skip=())  # the hose stub (towards the TSF, +Z)
    box(hd, V(0, 0.2, 1.75), V(0.5, 0.3, 0.3), DARK, skip=())  # the hose reel's guide
    cyl(hd, V(-0.35, 0.9, 0.2), V(-0.35, 1.3, 0.2), 0.08, 5, STEEL, cap_b=True)  # the spotlight's post
    box(hd, V(-0.35, 1.45, 0.3), V(0.4, 0.4, 0.35), DARK, skip=())  # the spotlight
    out.append(hd)
    bar = L.Model("rig_bar")
    box(bar, V(1.3, 0, 0), V(2.6, 0.48, 0.55), YELLOW, skip=())
    box(bar, V(2.5, 0, 0), V(0.4, 0.62, 0.7), STEEL_DK, skip=())  # the arm's knuckle
    out.append(bar)
    arm = L.Model("rig_arm")
    box(arm, V(0, -0.3, 0), V(0.7, 0.7, 0.7), STEEL_DK, skip=())  # the hub
    a, b = V(0, -0.4, 0), V(-0.9, -5.2, 1.0)
    d = b - a
    box(arm, V(0, 0, 0), V(0.5, d.length, 0.6), YELLOW, skip=(),
        xf=Matrix.Translation((a + b) * 0.5) @ d.normalized().to_track_quat('Y', 'Z').to_matrix().to_4x4())
    box(arm, V(-0.9, -5.4, 1.6), V(0.6, 0.6, 1.6), STEEL, skip=())  # the reach (back to the shoulder)
    for s in (-1.0, 1.0):
        box(arm, V(-0.9 + s * 0.35, -5.7, 2.55), V(0.15, 0.9, 0.35), DARK, skip=())  # the claw's jaws
    out.append(arm)
    bm = L.Model("rig_beam")
    box(bm, V(0.5, 0, 0), V(1.0, 0.36, 0.4), STEEL, skip=())
    box(bm, V(1.0, -0.05, 0), V(0.5, 0.5, 0.5), YELLOW, skip=())
    out.append(bm)
    jk = L.Model("rig_jack")
    box(jk, V(0, -0.5, 0), V(0.22, 1.0, 0.22), STEEL_DK, skip=())  # (scaled in Y as it drops)
    out.append(jk)
    pad = L.Model("rig_pad")
    box(pad, V(0, 0.08, 0), V(0.75, 0.16, 0.75), DARK, skip=())
    out.append(pad)
    return out


def supply_fuel(far):
    hull = L.Model("supply_fuel_hull")
    truck_base(hull, False, far)
    cyl(hull, V(0, 2.15, -1.0), V(0, 2.15, 3.4), 1.05, 10 if not far else 6, OLIVE, cap_a=True, cap_b=True)  # the tank
    if not far:
        box(hull, V(0, 3.25, 1.2), V(0.5, 0.15, 3.6), STEEL)  # the catwalk
        for z in (0.2, 1.4, 2.6):
            cyl(hull, V(0, 3.2, z), V(0, 3.34, z), 0.2, 6, STEEL, cap_b=True)  # the manholes
        box(hull, V(0, 1.25, 3.55), V(1.6, 0.6, 0.3), STEEL)  # the pump cabinet
        decal(hull, V(0, 2.15, 3.42), V(0, 0, 1), V(0, 1, 0), 1.0, 0.5, A.FIRE, OLIVE, lift=0.006)
        for s in (-1.0, 1.0):
            decal(hull, V(s * 1.04, 2.15, 1.2), V(s, 0.06, 0), V(0, 1, 0), 1.4, 0.7, A.FIRE, OLIVE, lift=0.02)
            box(hull, V(s * 1.07, 1.3, 1.2), V(0.08, 0.08, 4.0), STEEL, skip=())  # the tank's saddle rails
    return {"hull": hull, "turret": None, "gun": None}


def bus(far):
    CAMO[0] = False
    hull = L.Model("bus_hull")
    for z in (-3.4, 3.0):
        for s in (-1.0, 1.0):
            wheel(hull, V(s * 1.05, 0.5, z), 0.5, 0.34, s, far)
    box(hull, V(0, 1.0, 0), V(2.4, 0.55, 10.4), BAND)  # the skirt and the band
    box(hull, V(0, 2.05, 0), V(2.45, 1.55, 10.5), CREAM)  # the body
    box(hull, V(0, 2.95, 0), V(2.3, 0.22, 10.2), (0.74, 0.71, 0.63))  # the roof
    if not far:
        for s in (-1.0, 1.0):
            decal(hull, V(s * 1.225, 2.2, 0.55), V(s, 0, 0), V(0, 1, 0), 8.2, 0.8, A.BUSWIN, CREAM, lift=0.008)
            decal(hull, V(s * 1.225, 2.2, -4.55), V(s, 0, 0), V(0, 1, 0), 1.0, 0.8, A.CAB_SIDE, CREAM, lift=0.008)
            decal(hull, V(s * 0.85, 0.95, -5.26), V(0, 0, -1), V(0, 1, 0), 0.26, 0.2, A.LAMP, BAND, lift=0.01)
            decal(hull, V(s * 0.95, 1.0, 5.26), V(0, 0, 1), V(0, 1, 0), 0.2, 0.26, A.TAIL, BAND, lift=0.01)
            box(hull, V(s * 1.32, 2.4, -5.3), V(0.05, 0.36, 0.14), DARK)  # mirrors
            box(hull, V(s * 1.27, 2.62, -5.18), V(0.1, 0.04, 0.3), STEEL, skip=())
        decal(hull, V(0, 2.15, -5.25), V(0, 0, -1), V(0, 1, 0), 2.2, 1.0, A.BUSFRONT, CREAM, lift=0.006)
        decal(hull, V(0, 2.25, 5.25), V(0, 0, 1), V(0, 1, 0), 1.9, 0.6, A.CAB_SIDE, CREAM, lift=0.006)
        decal(hull, V(0, 2.82, -5.255), V(0, 0, -1), V(0, 1, 0), 1.4, 0.22, A.DEST, CREAM, lift=0.008)
        decal(hull, V(-1.226, 2.82, -2.0), V(-1, 0, 0), V(0, 1, 0), 1.2, 0.2, A.DEST, CREAM, lift=0.008)
        decal(hull, V(0, 0.85, -5.3), V(0, 0, -1), V(0, 1, 0), 0.5, 0.13, A.PLATE, STEEL, lift=0.006)
        box(hull, V(0, 0.85, -5.24), V(2.35, 0.3, 0.12), STEEL, skip=("bottom",))  # the bumper
        box(hull, V(1.226, 1.75, -3.6), V(0.02, 1.3, 0.9), DARK, skip=("bottom", "-x"))  # the door
        decal(hull, V(0, 1.1, 5.27), V(0, 0, 1), V(0, 1, 0), 1.0, 0.35, A.VENT, BAND, lift=0.006)  # the engine's louvre
    else:
        for s in (-1.0, 1.0):
            Q(hull, [V(s * 1.23, 1.82, 4.8), V(s * 1.23, 1.82, -4.8), V(s * 1.23, 2.58, -4.8), V(s * 1.23, 2.58, 4.8)][::(1 if s > 0 else -1)], GLASS)
    CAMO[0] = True
    return {"hull": hull, "turret": None, "gun": None}


def mlrs(far):
    hull, tur, gun = L.Model("mlrs_hull"), L.Model("mlrs_turret"), L.Model("mlrs_gun")
    truck_base(hull, True, far)
    box(hull, V(0, 1.3, 1.2), V(2.3, 0.35, 4.4), OLIVE)  # launcher bed
    if not far:
        for s in (-1.0, 1.0):
            box(hull, V(s * 1.05, 0.55, 3.3), V(0.18, 0.9, 0.18), STEEL, skip=())  # stabiliser jacks
            box(hull, V(s * 1.05, 0.06, 3.3), V(0.4, 0.06, 0.4), STEEL, skip=("bottom",))  # their feet
    cyl(tur, V(0, 0, 0), V(0, 0.35, 0), 0.95, 16 if not far else 6, OLIVE)  # turntable
    box(tur, V(0, 0.6, 0.0), V(1.0, 0.5, 1.1), OLIVE)  # trunnion
    # The launcher pod: 2 rows of 6 tubes, pivoting at its back end.
    box(gun, V(0, 0.55, -2.1), V(2.3, 1.05, 4.4), OLIVE, skip=())
    if not far:
        for row in range(2):
            for i in range(6):
                Q(gun, [V(-0.95 + i * 0.38 + 0.15, 0.15 + row * 0.48, -4.315), V(-0.95 + i * 0.38 - 0.15, 0.15 + row * 0.48, -4.315),
                        V(-0.95 + i * 0.38 - 0.15, 0.49 + row * 0.48, -4.315), V(-0.95 + i * 0.38 + 0.15, 0.49 + row * 0.48, -4.315)], (0.04, 0.04, 0.04))
        for s in (-1.0, 1.0):
            decal(gun, V(s * 1.155, 0.55, -2.1), V(s, 0, 0), V(0, 1, 0), 0.7, 0.35, A.NUMBERS[0], OLIVE, number=True, lift=0.006)
            box(gun, V(s * 1.17, 0.55, -0.5), V(0.04, 0.9, 0.12), STEEL, skip=("bottom",))  # the pod's lifting frame
            box(gun, V(s * 0.9, 1.1, -2.1), V(0.08, 0.06, 4.2), STEEL)  # the top rails
        for z in (-3.8, -2.9, -1.3, -0.3):
            box(gun, V(0, 0.55, z), V(2.36, 1.11, 0.1), STEEL, skip=())  # the pod's reinforcing bands
        decal(gun, V(0, 1.085, -2.1), V(0, 1, 0), V(0, 0, -1), 0.8, 0.8, A.UNIT, OLIVE, lift=0.006)
    return {"hull": hull, "turret": tur, "gun": gun}


def howitzer(far):
    hull, tur, gun = L.Model("howitzer_hull"), L.Model("howitzer_turret"), L.Model("howitzer_gun")
    # Split trails spread on the ground behind, spades dug in.
    for s in (-1.0, 1.0):
        a = V(s * 0.35, 0.55, 0.3)
        b = V(s * 1.9, 0.1, 5.2)
        dvec = b - a
        fwd = dvec.normalized()
        right = fwd.cross(Vector((0, 1, 0))).normalized()
        up = right.cross(fwd)
        xf = Matrix((
            (right.x, up.x, -fwd.x, (a.x + b.x) / 2),
            (right.y, up.y, -fwd.y, (a.y + b.y) / 2),
            (right.z, up.z, -fwd.z, (a.z + b.z) / 2),
            (0, 0, 0, 1)))
        box(hull, V(0, 0, 0), V(0.28, 0.32, dvec.length), OLIVE, skip=("bottom",), xf=xf)
        box(hull, b + V(0, -0.05, 0.1), V(0.7, 0.45, 0.12), STEEL, skip=("bottom",))
        wheel(hull, V(s * 1.15, 0.62, -0.2), 0.62, 0.34, s, far)
        if not far:
            box(hull, V(s * 1.9, 0.35, 4.9), V(0.08, 0.3, 0.5), STEEL, skip=("bottom",))  # the trail's handspike
    box(hull, V(0, 0.75, -0.2), V(1.9, 0.3, 0.9), OLIVE)  # axle / lower carriage
    box(tur, V(0, 0.25, 0.0), V(1.1, 0.5, 1.4), OLIVE)  # upper carriage
    # The shield: two plates angled back, a cut-out for the barrel.
    for xa, xb in ((-1.15, -0.25), (0.25, 1.15)):
        hexa(tur, [V(xa, 0.45, -0.95), V(xb, 0.45, -0.95), V(xa, 1.45, -0.88), V(xb, 1.45, -0.88),
                   V(xa, 0.45, -0.9), V(xb, 0.45, -0.9), V(xa, 1.45, -0.83), V(xb, 1.45, -0.83)], OLIVE, skip=("bottom",))
    if not far:
        box(tur, V(0, 1.35, -0.92), V(0.5, 0.2, 0.06), OLIVE, skip=("bottom",))  # (over the barrel's cut-out)
        box(tur, V(-0.75, 0.75, 0.2), V(0.15, 0.6, 0.15), STEEL)  # sight / handwheels
        cyl(tur, V(-0.85, 0.6, 0.2), V(-1.0, 0.6, 0.2), 0.2, 6, STEEL)
        box(tur, V(-0.75, 1.1, 0.12), V(0.12, 0.14, 0.26), DARK)  # the sight
        decal(tur, V(0.65, 0.95, -0.96), V(0, 0.07, -1), V(0, 1, 0), 0.45, 0.22, A.NUMBERS[0], OLIVE, number=True, lift=0.01)
    box(gun, V(0, 0, 0.5), V(0.6, 0.5, 2.0), OLIVE)  # cradle and recuperators
    box(gun, V(0, 0, 1.6), V(0.5, 0.45, 0.6), STEEL)  # breech
    cyl(gun, V(0, 0.05, -0.4), V(0, 0.05, -6.2), 0.1, 6 if not far else 4, STEEL, cap_b=False)
    box(gun, V(0, 0.05, -6.35), V(0.36, 0.26, 0.4), DARK, skip=())  # muzzle brake
    if not far:
        for s in (-1.0, 1.0):
            cyl(gun, V(s * 0.2, 0.3, 1.4), V(s * 0.2, 0.3, -0.9), 0.07, 5, STEEL, cap_b=True)  # the recuperators
    return {"hull": hull, "turret": tur, "gun": gun}


KINDS = {"mbt": mbt, "ifv": ifv, "spg": spg, "jeep": jeep, "truck": truck, "mlrs": mlrs, "howitzer": howitzer,
         "supply_frame": supply_frame, "supply_ammo": supply_ammo, "supply_fuel": supply_fuel, "supply_rig": supply_rig, "bus": bus}


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    L.reset_scene()
    obs = []
    report = []
    for kind, fn in KINDS.items():
        for far in (False, True):
            parts = fn(far)
            for part, m in parts.items():
                if m is None:
                    continue
                m.name = "%s_%s%s" % (kind, part, "_far" if far else "")
                ob = m.build(merge=0.0)
                obs.append(ob)
                report.append((m.name, m.tris()))
    for m in rig_parts():
        obs.append(m.build(merge=0.0))
        report.append((m.name, m.tris()))
    for name, t in report:
        print("VEHICLE %-24s %5d tris" % (name, t))
    os.makedirs(os.path.dirname(BLEND), exist_ok=True)
    gd = os.path.join(os.path.dirname(BLEND), ".gdignore")
    if not os.path.exists(gd):
        open(gd, "w").close()
    bpy.ops.wm.save_as_mainfile(filepath=BLEND)
    L.export(obs, GLB)
    print("VEHICLE wrote", GLB)


main()
