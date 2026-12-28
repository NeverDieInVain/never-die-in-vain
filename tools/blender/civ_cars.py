"""REFUGEE (NEW)'s fleeing civilian cars (the Developer 2026-11-02: "civilian cars beetling off out of the town in panic
(but likely doomed)"; scripts/civ_traffic.gd drives them, scripts/ally_meshes.gd loads them beside the army's).
Three 1998 Japanese road cars, low and cheap (each ~150-250 triangles, a far LOD of ~40): a four-door saloon, a boxy
kei car and a kei van, each in a few paints (a mesh per paint: the vehicle shader takes the paint from the vertex
colours). The army's decal atlas (assets/allies/army_atlas.png: windscreens, side windows, lamps, plates, tyres), so
they draw with the army's vehicle material.

  blender -b --factory-startup --python tools/blender/civ_cars.py           build + export
  blender -b --factory-startup --python tools/blender/civ_cars.py -- list   ...and print every part's triangles

Out: assets/allies/civ_cars.glb: "<kind>_hull" and "<kind>_hull_far" per kind (civ_sedan_w, civ_sedan_n, civ_sedan_r,
civ_kei_w, civ_kei_y, civ_van_w, civ_van_b); assets/allies/src/civ_cars.blend.
FRAME as army_vehicles.py: Godot's (x right, y up, -z the FRONT), metres, the origin on the ground under the middle.
"""
import math
import os
import sys

import bpy
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import army_atlas_layout as A  # noqa: E402
import lowpoly_lib as L  # noqa: E402
from lowpoly_lib import V  # noqa: E402

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "assets", "allies")
GLB = os.path.join(OUT, "civ_cars.glb")
BLEND = os.path.join(OUT, "src", "civ_cars.blend")

RUBBER = (0.1, 0.1, 0.1)
DARK = (0.12, 0.12, 0.11)
GLASS = (0.13, 0.16, 0.18)
CHROME = (0.62, 0.63, 0.62)
WHITE_P = (0.86, 0.86, 0.83)
NAVY = (0.14, 0.2, 0.36)
MAROON = (0.42, 0.11, 0.12)
YELLOW_P = (0.86, 0.72, 0.22)
BLUE_P = (0.42, 0.58, 0.72)
CLEAR = A.centre(A.CLEAR)


def shade(c, pts):
    n = L.newell(pts)
    s = 0.86 + 0.14 * max(n.y, 0.0)
    if n.y < -0.5:
        s *= 0.72
    lin = L.srgb(c)
    return (lin[0] * s, lin[1] * s, lin[2] * s)


def Q(m, pts, c, uvs=None):
    pts = [Vector(p) for p in pts]
    m.face(pts, uvs or [CLEAR] * len(pts), (0.0, 0.0), shade(c, pts))


def hexa(m, c, col, skip=(), uvs=None):
    """8 corners in cube order (bit 0 +x, bit 1 +y, bit 2 +z)."""
    c = [Vector(p) for p in c]
    F = {"-x": [c[0], c[4], c[6], c[2]], "+x": [c[1], c[3], c[7], c[5]], "bottom": [c[0], c[1], c[5], c[4]],
         "top": [c[2], c[6], c[7], c[3]], "-z": [c[0], c[2], c[3], c[1]], "+z": [c[4], c[5], c[7], c[6]]}
    for k, f in F.items():
        if k not in skip:
            Q(m, f, col, (uvs or {}).get(k))


def slab(m, y0, y1, zf, zb, tf, tb, wb, wt, col, skip=("bottom",), uvs=None):
    """A box from y0 to y1, its front (-z) and back (+z) top edges pulled in (zf / zb at the bottom, tf / tb at the
    top), half-widths wb (bottom) and wt (top)."""
    hexa(m, [V(-wb, y0, zf), V(wb, y0, zf), V(-wt, y1, tf), V(wt, y1, tf),
             V(-wb, y0, zb), V(wb, y0, zb), V(-wt, y1, tb), V(wt, y1, tb)], col, skip, uvs)


def decal(m, ctr, n, up, w, h, cell, col, lift=0.008):
    n = Vector(n).normalized()
    up = Vector(up)
    up = (up - n * up.dot(n)).normalized()
    right = up.cross(n)
    c = Vector(ctr) + n * lift
    pts = [c - right * w / 2 - up * h / 2, c + right * w / 2 - up * h / 2, c + right * w / 2 + up * h / 2, c - right * w / 2 + up * h / 2]
    m.face(pts, A.uv(cell), (0.0, 0.0), shade(col, pts))


def wheel(m, c, r, w, side, far):
    c = Vector(c)
    if far:
        hexa(m, [c + V(-w / 2, -r, -r), c + V(w / 2, -r, -r), c + V(-w / 2, r, -r), c + V(w / 2, r, -r),
                 c + V(-w / 2, -r, r), c + V(w / 2, -r, r), c + V(-w / 2, r, r), c + V(w / 2, r, r)], RUBBER, skip=("bottom", "-x" if side > 0 else "+x"))
        return
    f = A.disc(A.TYRE)
    n = 8
    ring = [(math.cos((i + 0.5) / n * math.tau), math.sin((i + 0.5) / n * math.tau)) for i in range(n)]
    cc = c + V(side * w * 0.5, 0, 0)
    pts = [cc + V(0, y * r, -x * r * side) for x, y in ring]
    Q(m, pts, RUBBER, [f(x, y) for x, y in ring])
    back = [p - V(side * w, 0, 0) for p in pts]
    for i in range(n):
        i1 = (i + 1) % n
        Q(m, [pts[i], back[i], back[i1], pts[i1]], RUBBER)


def body(m, far, paint, L_, W, sill, belt, roof, hood_z, screen_z, rear_z, boot_z, rr, boxy, nose=0.08, tail=0.05):
    """A road car: the lower body (sills to the belt line), the cabin (belt to roof) set between the windscreen's
    foot (screen_z) and the back window's foot (rear_z), the bonnet down to hood_z at the nose."""
    hl = L_ / 2.0
    hw = W / 2.0
    for z in (-hl + 0.75, hl - 0.75):
        for s in (-1.0, 1.0):
            wheel(m, V(s * (hw - 0.12), rr, z), rr, 0.18, s, far)
    # the lower body: nose and tail a touch lower than the middle
    slab(m, sill, belt, -hl, hl, -hl + nose, hl - tail, hw, hw - 0.02, paint, skip=("bottom",))  # (nose / tail: the bonnet's and boot's slope)
    # the cabin: glass all round (the side and screen decals), the roof painted
    top_f = screen_z + (0.25 if boxy else 0.55)
    top_b = rear_z - (0.15 if boxy else 0.4)
    gl = {} if far else {"-z": [A.uv(A.WINDSCREEN)[i] for i in (1, 2, 3, 0)], "+z": [A.uv(A.WINDSCREEN)[i] for i in (0, 1, 2, 3)]}
    hexa(m, [V(-hw + 0.06, belt, screen_z), V(hw - 0.06, belt, screen_z), V(-hw + 0.14, roof, top_f), V(hw - 0.14, roof, top_f),
             V(-hw + 0.06, belt, rear_z), V(hw - 0.06, belt, rear_z), V(-hw + 0.14, roof, top_b), V(hw - 0.14, roof, top_b)],
         GLASS if far else paint, skip=("bottom",), uvs=gl)
    Q(m, [V(-hw + 0.14, roof + 0.001, top_f), V(-hw + 0.14, roof + 0.001, top_b), V(hw - 0.14, roof + 0.001, top_b), V(hw - 0.14, roof + 0.001, top_f)], paint)
    if far:
        return
    # side windows, lamps, tail lights, plates, bumpers
    mid = (screen_z + rear_z) / 2.0
    span = (rear_z - screen_z) * 0.82
    for s in (-1.0, 1.0):
        decal(m, V(s * (hw - 0.09), (belt + roof) / 2.0 + 0.02, mid), V(s, 0.08, 0), V(0, 1, 0), span, (roof - belt) * 0.72, A.CAB_SIDE, paint)
        decal(m, V(s * (hw - 0.3), (sill + belt) / 2.0 + 0.1, -hl - 0.004), V(0, 0, -1), V(0, 1, 0), 0.26, 0.18, A.LAMP, paint)
        decal(m, V(s * (hw - 0.25), (sill + belt) / 2.0 + 0.12, hl + 0.004), V(0, 0, 1), V(0, 1, 0), 0.22, 0.2, A.TAIL, paint)
        hexa(m, [V(s * hw - 0.04, belt - 0.02, screen_z + 0.05), V(s * hw + 0.08, belt - 0.02, screen_z + 0.05), V(s * hw - 0.04, belt + 0.1, screen_z + 0.05), V(s * hw + 0.08, belt + 0.1, screen_z + 0.05),
                 V(s * hw - 0.04, belt - 0.02, screen_z + 0.15), V(s * hw + 0.08, belt - 0.02, screen_z + 0.15), V(s * hw - 0.04, belt + 0.1, screen_z + 0.15), V(s * hw + 0.08, belt + 0.1, screen_z + 0.15)], DARK, skip=("bottom",))  # mirrors
    for z, nz in ((-hl - 0.03, -1), (hl + 0.03, 1)):
        hexa(m, [V(-hw, sill - 0.02, z - 0.06), V(hw, sill - 0.02, z - 0.06), V(-hw, sill + 0.14, z - 0.06), V(hw, sill + 0.14, z - 0.06),
                 V(-hw, sill - 0.02, z + 0.06), V(hw, sill - 0.02, z + 0.06), V(-hw, sill + 0.14, z + 0.06), V(hw, sill + 0.14, z + 0.06)], CHROME if not boxy else DARK, skip=("bottom",))
        decal(m, V(0, sill + 0.24, z + nz * 0.03), V(0, 0, nz), V(0, 1, 0), 0.34, 0.11, A.PLATE, paint)


def sedan(paint, far):
    m = L.Model("hull")
    body(m, far, paint, 4.5, 1.7, 0.3, 0.84, 1.43, -2.25, -0.9, 1.15, 2.25, 0.3, False, nose=0.4, tail=0.22)
    return m


def kei(paint, far):
    m = L.Model("hull")
    body(m, far, paint, 3.3, 1.4, 0.24, 0.82, 1.55, -1.65, -0.95, 1.35, 1.65, 0.27, True)
    return m


def van(paint, far):
    m = L.Model("hull")
    body(m, far, paint, 3.4, 1.45, 0.26, 0.86, 1.85, -1.7, -1.2, 1.62, 1.7, 0.28, True)
    return m


KINDS = {
    "civ_sedan_w": (sedan, WHITE_P), "civ_sedan_n": (sedan, NAVY), "civ_sedan_r": (sedan, MAROON),
    "civ_kei_w": (kei, WHITE_P), "civ_kei_y": (kei, YELLOW_P),
    "civ_van_w": (van, WHITE_P), "civ_van_b": (van, BLUE_P),
}


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    L.reset_scene()
    obs = []
    report = []
    for kind, (fn, paint) in KINDS.items():
        for far in (False, True):
            m = fn(paint, far)
            m.name = "%s_hull%s" % (kind, "_far" if far else "")
            obs.append(m.build(merge=0.0))
            report.append((m.name, m.tris()))
    if "list" in argv or True:
        for name, t in report:
            print("CIVCAR %-22s %5d tris" % (name, t))
    os.makedirs(os.path.dirname(BLEND), exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=BLEND)
    L.export(obs, GLB)
    print("CIVCAR wrote", GLB)


main()
