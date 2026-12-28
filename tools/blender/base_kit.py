"""The MILITARY BASE KIT (2026-10-18, the Developer: "need better quality military base assets with better textures",
"redo better military base assets"): every building and prop of the airfield, the rear base and the depot, modelled
here in Blender and exported as one .glb the game places behind the old prop ids (scripts/base_kit.gd; the old
procedural builders still give the collision boxes, so layouts, collision and the network are unchanged).

  blender -b --python tools/blender/base_kit.py                      build, save the .blend, export the .glb
  blender -b --python tools/blender/base_kit.py -- render <dir>      ...and workbench check renders into <dir>
  blender -b --python tools/blender/base_kit.py -- only <name,...>   (build just these, for a quick look)

Textures first: python tools/blender/base_kit_tex.py (assets/base/tex/: one Texture2DArray of GPT-painted layers).
Out: assets/base/src/base_kit.blend and assets/base/base_kit.glb.

Tiers (the Developer: "minor stuff doesn't need super fancy models"):
  HERO   the arched TSF hangars, Hangar Four, the control tower, barracks and mess, the fuel / tank farm (and its
         wreck), the main gate: real silhouettes and detail (roof structure, doors, windows, vents, pipes, ladders,
         signage), a far LOD each (<name>_far).
  MINOR  containers, crates, drums, bowser, carts, generators, T-walls, sandbags, signs, masts, searchlights,
         tents, pads and markings: simple low-poly shapes on the same GPT layers, a few dozen to a few hundred
         triangles, no LOD (they drop out with distance).

Every model's origin is on the ground at its footprint centre, -z its front, in the old builder's frame and size
(base_meshes.gd / defence_meshes.gd / zone_props.gd), so it drops in where the old one stood. Named objects:
  <name>        the model                     <name>_far    its far LOD (hero only)
  digit_0..9    1 m stencil digits (marks; the hangar and hardstand numbers are data: placed by base_kit.gd)
Frame, layers and shading: tools/blender/base_kit_lib.py.
"""
import math
import os
import sys

import bpy
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from base_kit_layers import (F_BOX, F_DOOR, F_DOOR_OLIVE, F_HANGAR_DOOR, F_PANEL, F_SHUTTER, F_SIGN_BLUE,  # noqa: E402
                             F_SIGN_RED, F_SIGN_WHITE, F_SIGN_YELLOW, F_SKY, F_TOWER_GLASS, F_VENT, F_WIN, F_WIN_BARS,
                             F_WIN_LIT, L_AMBER, L_BLACK, L_BLUE, L_GLASS, L_GREEN, L_RED, L_SODIUM, L_WARM, L_WHITE,
                             L_WHITE_PAINT, L_YELLOW_PAINT, M_CHEVRON, M_EMBLEM, M_HAZARD, M_KITAYAMA, M_NOFLAME,
                             M_REDWHITE)
from base_kit_lib import (Acc, V, beam, box, cell_uv, cyl, export, lamp_uv, rect, tower_legs, tube, wall_x,  # noqa: E402
                          wall_z)

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "assets", "base")
BLEND = os.path.join(OUT, "src", "base_kit.blend")
GLB = os.path.join(OUT, "base_kit.glb")

# Paint tints (the 'paint' layer is a pale neutral: these are its colours; the others are multipliers)
WHITE = (0.92, 0.92, 0.88)
RED = (0.78, 0.16, 0.12)
YELLOW = (0.95, 0.72, 0.12)
ORANGE = (1.0, 0.42, 0.1)
DARK = (0.22, 0.22, 0.22)
BLACKP = (0.08, 0.08, 0.08)
STEELP = (0.42, 0.44, 0.44)
OLIVEP = (0.36, 0.40, 0.26)
GREENP = (0.30, 0.42, 0.34)

MODELS = {}  # name -> builder (returns Acc or [Acc, ...])


def model(name):
    def deco(fn):
        MODELS[name] = fn
        return fn
    return deco


# --- shared pieces ------------------------------------------------------------------------------------------------

def railing(acc, pts, h=1.1, post=1.8, w=0.05, tint=YELLOW, closed=False):
    """A handrail along the points (on their level): posts every `post` m, a top rail and a knee rail."""
    pts = [Vector(p) for p in pts]
    if closed:
        pts = pts + [pts[0]]
    for a, b in zip(pts, pts[1:]):
        d = (b - a).length
        n = max(1, round(d / post))
        for i in range(n + 1 if b is pts[-1] and not closed else n):
            p = a.lerp(b, i / n)
            beam(acc, p, p + V(0, h, 0), w, "paint", tint=tint)
        beam(acc, a + V(0, h, 0), b + V(0, h, 0), w, "paint", tint=tint)
        beam(acc, a + V(0, h * 0.5, 0), b + V(0, h * 0.5, 0), w * 0.8, "paint", tint=tint)


def ladder(acc, a, h, along, out, w=0.5, step=0.6, tint=STEELP):
    """A wall ladder: two rails from a (its foot, centre) up h, `along` the wall (unit), stood off `out`."""
    a, along, out = Vector(a), Vector(along), Vector(out)
    for s in (-0.5, 0.5):
        beam(acc, a + along * (w * s) + out * 0.25, a + along * (w * s) + out * 0.25 + V(0, h, 0), 0.06, "paint", tint=tint)
    y = 0.3
    while y < h:
        beam(acc, a - along * (w * 0.5) + out * 0.25 + V(0, y, 0), a + along * (w * 0.5) + out * 0.25 + V(0, y, 0), 0.04, "paint", tint=tint)
        y += step


def downpipe(acc, x, z, h, out):
    """A rainwater downpipe from the eave h down to the ground, a little shoe at its foot."""
    tube(acc, V(x, 0.2, z), V(x, h, z), 0.07, "paint", 6, tint=(0.5, 0.52, 0.5))


def digits(acc, text, o, right, up, h, tint=WHITE):
    """Stencil digits (marks), bottom-left at o, along `right`, height h."""
    o, right, up = Vector(o), Vector(right), Vector(up)
    for i, ch in enumerate(text):
        if ch.isdigit():
            rect(acc, o + right * (i * h * 0.62), right, up, h * 0.62, h, "marks", cell=int(ch), tint=tint, sub=(0.18, 0.82, 0, 1))


def lamp_head(acc, c, r=0.35, k=L_SODIUM, face=V(0, -1, 0)):
    """A lit lamp lens (emissive disc) facing `face`, in a dark housing."""
    c = Vector(c)
    cyl(acc, c + V(0, 0.02, 0), r * 1.2, 0.25, "steel", 6, tint=DARK)
    acc.face([c + V(math.cos(-i / 6 * math.tau) * r, 0, math.sin(-i / 6 * math.tau) * r) for i in range(6)][::-1], "lamps",
             uvs=[lamp_uv(k)[0]] * 6, emit=1.0)


def bag_wall(acc, x0, x1, z, h, depth=0.9, yaw_front=-1):
    """A straight sandbag wall from x0 to x1 at z (front -z), h tall: battered faces, a fill top."""
    t = depth / 2
    lean = 0.15
    acc.face([V(x1, 0, z - t), V(x0, 0, z - t), V(x0, h, z - t + lean), V(x1, h, z - t + lean)], "sandbag")
    acc.face([V(x0, 0, z + t), V(x1, 0, z + t), V(x1, h, z + t - lean), V(x0, h, z + t - lean)], "sandbag")
    acc.face([V(x0, h, z - t + lean), V(x0, h, z + t - lean), V(x1, h, z + t - lean), V(x1, h, z - t + lean)][::-1], "sandbag",
             uvax=(V(1, 0, 0), V(0, 0, 1)))
    for x, sgn in ((x0, -1), (x1, 1)):
        q = [V(x, 0, z - t), V(x, h, z - t + lean), V(x, h, z + t - lean), V(x, 0, z + t)]
        acc.face(q if sgn < 0 else q[::-1], "sandbag")


# --- HERO: the arched TSF hangar (zone_props.gd _hangar: 46 x 54 x 17, doors open on the apron) -----------------
# Local: the door at -z; across the door x +-27 (the zone's d = 54), deep z +-23 (w = 46); eaves 9.35, crown 17.

HA_X = 27.0
HA_Z = 23.0
HA_EAVE = 9.35
HA_RISE = 7.65
HA_DOOR_X = 23.0
HA_DOOR_H = 13.9
HA_SEG = 14


def arch_pts():
    """The cross-section: (x, y) from the left eave over the crown to the right (an elliptical arch)."""
    return [(-math.cos(math.pi * k / HA_SEG) * HA_X, HA_EAVE + math.sin(math.pi * k / HA_SEG) * HA_RISE) for k in range(HA_SEG + 1)]


def arch_y(x):
    a = math.acos(max(-1.0, min(1.0, -x / HA_X)))
    return HA_EAVE + math.sin(a) * HA_RISE


def hangar_gable(acc, z, front, door):
    """The end wall at z (front -1: facing -z): corrugated up to the arch, the door's opening cut out."""
    xs = sorted(set([p[0] for p in arch_pts()] + ([-HA_DOOR_X, HA_DOOR_X] if door else [])))
    for x0, x1 in zip(xs, xs[1:]):
        inside = door and x0 >= -HA_DOOR_X - 1e-6 and x1 <= HA_DOOR_X + 1e-6
        yb = HA_DOOR_H if inside else 0.0
        y0t, y1t = arch_y(x0), arch_y(x1)
        if front < 0:
            pts = [V(x1, yb, z), V(x0, yb, z), V(x0, y0t, z), V(x1, y1t, z)]
        else:
            pts = [V(x0, yb, z), V(x1, yb, z), V(x1, y1t, z), V(x0, y0t, z)]
        if not inside and yb == 0.0:
            # The concrete plinth band, then the cladding.
            if front < 0:
                acc.face([V(x1, 0, z), V(x0, 0, z), V(x0, 1.2, z), V(x1, 1.2, z)], "concrete")
                pts = [V(x1, 1.2, z), V(x0, 1.2, z), V(x0, y0t, z), V(x1, y1t, z)]
            else:
                acc.face([V(x0, 0, z), V(x1, 0, z), V(x1, 1.2, z), V(x0, 1.2, z)], "concrete")
                pts = [V(x0, 1.2, z), V(x1, 1.2, z), V(x1, y1t, z), V(x0, y0t, z)]
        acc.face(pts, "ha_clad")


def hangar_shell(acc, door_open=True, far=False):
    ap = arch_pts()
    # Side walls: a concrete plinth and the cladding up to the eaves.
    for sx in (-1, 1):
        x = sx * HA_X
        wall_z(acc, -HA_Z, HA_Z, 0, 1.2, x, sx, "concrete")
        wall_z(acc, -HA_Z, HA_Z, 1.2, HA_EAVE, x, sx, "ha_clad")
    # The roof: the arch extruded front to back; the corrugations run over it (u along the depth, v along the arc).
    arc = 0.0
    for (x0, y0), (x1, y1) in zip(ap, ap[1:]):
        ln = math.hypot(x1 - x0, y1 - y0)
        q = [V(x0, y0, HA_Z + 0.4), V(x1, y1, HA_Z + 0.4), V(x1, y1, -HA_Z - 0.4), V(x0, y0, -HA_Z - 0.4)]
        uvs = [((HA_Z + 0.4) / 4, arc / 4), ((HA_Z + 0.4) / 4, (arc + ln) / 4), ((-HA_Z - 0.4) / 4, (arc + ln) / 4), ((-HA_Z - 0.4) / 4, arc / 4)]
        acc.face(q, "corr_roof", uvs=uvs, ao=0.95)
        arc += ln
    # Gables.
    hangar_gable(acc, -HA_Z, -1, True)
    hangar_gable(acc, HA_Z, 1, False)
    if far:
        acc.face([V(HA_DOOR_X, 0.02, -HA_Z + 0.3), V(-HA_DOOR_X, 0.02, -HA_Z + 0.3), V(-HA_DOOR_X, HA_DOOR_H, -HA_Z + 0.3), V(HA_DOOR_X, HA_DOOR_H, -HA_Z + 0.3)],
                 "steel", tint=(0.25, 0.25, 0.25) if door_open else (0.9, 0.9, 0.9))
        return


@model("hangar_arch")
def hangar_arch(door_open=True, name="hangar_arch"):
    a = Acc(name)
    hangar_shell(a, door_open)
    ap = arch_pts()
    # Raised arch frames over the roof every 9.2 m (the structure showing through), the ridge vent.
    for z in (-HA_Z + 0.2, -9.2, 0.0, 9.2, HA_Z - 0.2):
        for (x0, y0), (x1, y1) in zip(ap, ap[1:]):
            beam(a, V(x0, y0 + 0.12, z), V(x1, y1 + 0.12, z), 0.35, "steel", h=0.3)
    box(a, V(0, HA_EAVE + HA_RISE + 0.35, 0), (2.2, 0.7, 2 * HA_Z), "steel", sides="facade",
        uvs={k: cell_uv("facade", F_VENT) for k in ("+x", "-x")}, skip=("+z", "-z"))
    # Skylights down both shoulders of the arch.
    for k in (4, HA_SEG - 5):
        (x0, y0), (x1, y1) = ap[k], ap[k + 1]
        for z0 in (-18.0, -6.0, 6.0):
            p0, p1 = V(x0, y0 + 0.03, z0), V(x1, y1 + 0.03, z0)
            acc_pts = [p0, p0 + V(0, 0, 10.0), p1 + V(0, 0, 10.0), p1] if x0 < 0 else [p0, p1, p1 + V(0, 0, 10.0), p0 + V(0, 0, 10.0)]
            n = Acc.normal(acc_pts)
            if n.y < 0:
                acc_pts.reverse()
            a.face(acc_pts, "facade", uvs=cell_uv("facade", F_SKY))
    # Gutters along the eaves and downpipes.
    for sx in (-1, 1):
        box(a, V(sx * (HA_X + 0.2), HA_EAVE - 0.1, 0), (0.4, 0.3, 2 * HA_Z + 0.8), "paint", tint=(0.5, 0.52, 0.5))
        for z in (-HA_Z + 1.0, 0.0, HA_Z - 1.0):
            downpipe(a, sx * (HA_X + 0.15), z, HA_EAVE, sx)
    # Clerestory windows down the sides and the ground-floor office windows and doors at the back corner.
    for sx in (-1, 1):
        x = sx * (HA_X + 0.03)
        for z0 in (-19.0, -12.0, -5.0, 2.0, 9.0, 16.0):
            if sx > 0:
                rect(a, V(x, 6.2, z0 + 2.6), V(0, 0, -1), V(0, 1, 0), 2.6, 1.8, "facade", cell=F_WIN)
            else:
                rect(a, V(x, 6.2, z0), V(0, 0, 1), V(0, 1, 0), 2.6, 1.8, "facade", cell=F_WIN)
        if sx < 0:
            rect(a, V(x, 0, 15.0), V(0, 0, 1), V(0, 1, 0), 1.4, 2.3, "facade", cell=F_DOOR)
            rect(a, V(x, 1.0, 18.0), V(0, 0, 1), V(0, 1, 0), 2.0, 1.4, "facade", cell=F_WIN_LIT, emit=0.5)
            box(a, V(x - 0.6, 2.6, 15.7), (1.4, 0.12, 2.0), "paint", tint=DARK)  # the door's canopy
            box(a, V(x - 0.5, 1.6, 12.0), (1.0, 0.8, 1.4), "facade", uvs={"-x": cell_uv("facade", F_BOX)}, tint=(0.8, 0.8, 0.78))  # AC unit
    # The back: two personnel doors, vents, a caged ladder up the gable.
    z = HA_Z + 0.03
    for x in (-14.0, 12.0):
        rect(a, V(x + 1.4, 0, z), V(-1, 0, 0), V(0, 1, 0), 1.4, 2.3, "facade", cell=F_DOOR)
        box(a, V(x + 0.7, 2.55, z + 0.5), (2.0, 0.12, 1.0), "paint", tint=DARK)
        lamp_head(a, V(x + 0.7, 2.9, z + 0.25), 0.18, L_SODIUM)
    for x in (-6.0, 4.0):
        rect(a, V(x + 1.5, 9.5, z), V(-1, 0, 0), V(0, 1, 0), 1.5, 1.5, "facade", cell=F_VENT)
    ladder(a, V(20.0, 0, HA_Z), arch_y(20.0) - 0.2, V(1, 0, 0), V(0, 0, 1))
    # The door: a steel portal (jambs with hazard stripes, the lintel), the track, the leaves.
    for sx in (-1, 1):
        box(a, V(sx * (HA_DOOR_X + 0.4), HA_DOOR_H / 2, -HA_Z - 0.3), (0.8, HA_DOOR_H, 0.8), "steel")
        rect(a, V(sx * (HA_DOOR_X + 0.4) + 0.4, 0, -HA_Z - 0.71), V(-1, 0, 0), V(0, 1, 0), 0.8, 2.6, "marks", cell=M_HAZARD)
    box(a, V(0, HA_DOOR_H + 0.5, -HA_Z - 0.35), (2 * HA_DOOR_X + 2.4, 1.0, 0.9), "steel")
    box(a, V(0, HA_DOOR_H + 1.2, -HA_Z - 1.4), (2 * HA_X + 10.0, 0.4, 0.3), "steel")  # the top track, out past both sides
    for x in (-HA_X - 4.0, -HA_X + 6.0, -12.0, 0.0, 12.0, HA_X - 6.0, HA_X + 4.0):
        beam(a, V(x, HA_DOOR_H + 1.2, -HA_Z - 1.4), V(x, HA_DOOR_H + 1.2, -HA_Z), 0.25, "steel")
    # The firefly on the left pier (facing -z: u runs to -x); the hangar's number goes on the right one (data:
    # scripts/base_kit.gd add_digits, x -23.9 to -26.4, y 5 to 9).
    rect(a, V(26.7, 5.0, -HA_Z - 0.04), V(-1, 0, 0), V(0, 1, 0), 3.4, 3.4, "marks", cell=M_EMBLEM)
    for k, x in enumerate((-HA_DOOR_X - 0.4, HA_DOOR_X + 0.4)):
        lamp_head(a, V(x, HA_DOOR_H + 1.6, -HA_Z - 1.0), 0.3, L_AMBER, V(0, 0, -1))
    if door_open:
        # The leaves slid back in front of the gable's sides.
        for sx in (-1, 1):
            c = V(sx * (HA_DOOR_X + 1.2), 0, -HA_Z - 1.6)
            door_leaf(a, c, 6.5, HA_DOOR_H)
        # The interior (dark: it reads through the open door): floor, walls, the roof's underside, lamps.
        a.inside = True
        a.face([V(-HA_X, 0.03, HA_Z), V(HA_X, 0.03, HA_Z), V(HA_X, 0.03, -HA_Z), V(-HA_X, 0.03, -HA_Z)], "apron", tint=(0.8, 0.8, 0.78))
        for sx in (-1, 1):
            wall_z(a, -HA_Z, HA_Z, 0, HA_EAVE, sx * (HA_X - 0.3), -sx, "corr_wall", tint=(0.6, 0.62, 0.6))
        wall_x(a, -HA_X, HA_X, 0, HA_EAVE + HA_RISE, HA_Z - 0.3, -1, "corr_wall", tint=(0.6, 0.62, 0.6))
        for sx in (-1, 1):  # the inside of the front gable over the door
            for (x0, y0), (x1, y1) in zip(ap, ap[1:]):
                if abs(x0) <= HA_DOOR_X and abs(x1) <= HA_DOOR_X:
                    a.face([V(x0, HA_DOOR_H, -HA_Z + 0.3), V(x1, HA_DOOR_H, -HA_Z + 0.3), V(x1, y1, -HA_Z + 0.3), V(x0, y0, -HA_Z + 0.3)], "corr_wall", tint=(0.5, 0.5, 0.5))
            break
        for (x0, y0), (x1, y1) in zip(ap, ap[1:]):
            a.face([V(x1, y1 - 0.3, HA_Z), V(x0, y0 - 0.3, HA_Z), V(x0, y0 - 0.3, -HA_Z), V(x1, y1 - 0.3, -HA_Z)], "corr_roof", tint=(0.42, 0.42, 0.42))
        for z in (-14.0, 0.0, 14.0):
            for (x0, y0), (x1, y1) in zip(ap, ap[1:]):
                beam(a, V(x0 * 0.98, y0 - 0.6, z), V(x1 * 0.98, y1 - 0.6, z), 0.45, "steel")
        a.inside = False
        for z in (-14.0, 0.0, 14.0):
            for x in (-12.0, 12.0):
                beam(a, V(x, arch_y(x) - 0.6, z), V(x, 11.0, z), 0.05, "steel", tint=DARK)
                lamp_head(a, V(x, 10.8, z), 0.6, L_WHITE)
        # A maintenance gantry against the back wall, a work bench, crates: the lit bay.
        a.inside = True
        tower_legs(a, V(-14.0, 0, 15.0), 1.2, 1.2, 12.0, 0.25, "paint", 4, tint=YELLOW)
        tower_legs(a, V(14.0, 0, 15.0), 1.2, 1.2, 12.0, 0.25, "paint", 4, tint=YELLOW)
        box(a, V(0, 12.2, 15.0), (30.0, 0.4, 2.4), "paint", tint=YELLOW)
        box(a, V(-20.0, 0.45, 8.0), (3.0, 0.9, 1.2), "olive")
        box(a, V(18.0, 0.6, -4.0), (2.4, 1.2, 1.6), "olive")
        a.inside = False
    else:
        # Shut: the two leaves meet in the middle (the doors drawn closed across the opening).
        for sx in (-1, 1):
            door_leaf(a, V(sx * HA_DOOR_X / 2, 0, -HA_Z - 0.6), HA_DOOR_X, HA_DOOR_H)
    # The apron lip in front of the door (a concrete threshold, the door track's rails).
    a.face([V(-HA_X - 4, 0.04, -HA_Z), V(HA_X + 4, 0.04, -HA_Z), V(HA_X + 4, 0.04, -HA_Z - 3.0), V(-HA_X - 4, 0.04, -HA_Z - 3.0)], "concrete",
           uvax=(V(1, 0, 0), V(0, 0, 1)))
    for zr in (-HA_Z - 0.9, -HA_Z - 2.1):
        box(a, V(0, 0.08, zr), (2 * HA_X + 10.0, 0.08, 0.18), "steel")
    f = Acc(name + "_far")
    hangar_shell(f, door_open, far=True)
    return [a, f]


@model("hangar_arch_shut")
def hangar_arch_shut():
    return hangar_arch(False, "hangar_arch_shut")


def door_leaf(a, c, w, h):
    """A sliding hangar door leaf (centre-bottom c, w wide, h tall, 0.6 thick): cladding, a hazard foot, a frame."""
    c = Vector(c)
    box(a, c + V(0, h / 2, 0), (w, h, 0.6), "corr_wall", top="steel", tint=(0.9, 0.95, 0.9))
    box(a, c + V(0, h - 0.2, -0.32), (w, 0.4, 0.1), "steel")
    box(a, c + V(0, h / 2, -0.32), (w, 0.25, 0.08), "steel")
    for k in range(max(1, int(w / 2.6))):
        x0 = -w / 2 + k * (w / max(1, int(w / 2.6)))
        rect(a, c + V(x0 + w / max(1, int(w / 2.6)), 0, -0.31), V(-1, 0, 0), V(0, 1, 0), w / max(1, int(w / 2.6)), 1.3, "marks", cell=M_HAZARD, sub=(0, 1, 0, 0.5))


# --- HERO: the control tower (zone_props.gd: the shaft 12 x 12 to 24 m, the cab 16 x 16, the mast) ---------------

@model("control_tower")
def control_tower():
    a = Acc("control_tower")
    S = 5.5  # the shaft's half size
    TOP = 21.0
    FL = 3.5
    # The shaft: concrete, corner pilasters, a plinth.
    box(a, V(0, (TOP - 0.0) / 2 - 1.0, 0), (2 * S, TOP + 2.0, 2 * S), "concrete", skip=("bottom", "top"))
    for cx in (-S, S):
        for cz in (-S, S):
            box(a, V(cx, TOP / 2 - 0.5, cz), (0.9, TOP + 1.0, 0.9), "concrete", skip=("bottom",), ao=0.95)
    for k in range(1, 6):  # floor bands
        y = k * FL + 0.6
        box(a, V(0, y, 0), (2 * S + 0.25, 0.3, 2 * S + 0.25), "concrete", skip=("bottom",), ao=0.9)
    # Windows: two per face per floor, the stair core's slots on the back.
    faces = {"-z": (V(-1, 0, 0), V(0, 0, -1)), "+z": (V(1, 0, 0), V(0, 0, 1)), "+x": (V(0, 0, -1), V(1, 0, 0)), "-x": (V(0, 0, 1), V(-1, 0, 0))}
    for fk, (right, nrm) in faces.items():
        for k in range(1, 6):
            y = k * FL + 1.2
            for j in (-1, 1):
                if fk == "+z":
                    c = nrm * (S + 0.02) + right * (j * 1.6) + V(0, y, 0)
                    rect(a, c - right * 0.35, right, V(0, 1, 0), 0.7, 1.9, "facade", cell=F_WIN_BARS, sub=(0.3, 0.7, 0, 1))
                else:
                    lit = (k + j + len(fk)) % 4 == 0
                    c = nrm * (S + 0.02) + right * (j * 2.3) + V(0, y, 0)
                    rect(a, c - right * 0.9, right, V(0, 1, 0), 1.8, 1.6, "facade", cell=F_WIN_LIT if lit else F_WIN, emit=0.6 if lit else 0.0)
    # The entrance on the front: a door under a canopy, a step, the sign, a lamp.
    rect(a, V(1.0, 0, -S - 0.03), V(-1, 0, 0), V(0, 1, 0), 2.0, 2.5, "facade", cell=F_DOOR_OLIVE)
    box(a, V(0, 2.9, -S - 1.0), (3.6, 0.2, 2.0), "concrete")
    box(a, V(0, 0.08, -S - 1.0), (3.2, 0.16, 2.0), "concrete")
    rect(a, V(-1.3, 2.0, -S - 0.04), V(-1, 0, 0), V(0, 1, 0), 1.6, 1.6, "facade", cell=F_SIGN_BLUE, sub=(0, 1, 0.12, 0.88))
    lamp_head(a, V(0, 2.75, -S - 1.6), 0.2, L_SODIUM)
    # The equipment floor under the cab: a wider collar with a band of louvres.
    C = 6.6
    box(a, V(0, TOP + 1.5, 0), (2 * C, 3.0, 2 * C), "concrete", ao=0.95)
    for fk, (right, nrm) in faces.items():
        for j in range(-2, 3):
            c = nrm * (C + 0.02) + right * (j * 2.4) + V(0, TOP + 0.9, 0)
            rect(a, c - right * 0.9, right, V(0, 1, 0), 1.8, 1.2, "facade", cell=F_VENT)
    # The catwalk round the cab, its railing.
    D = 8.0
    box(a, V(0, 24.15, 0), (2 * D, 0.3, 2 * D), "concrete", ao=0.9)
    railing(a, [V(-D + 0.1, 24.3, -D + 0.1), V(D - 0.1, 24.3, -D + 0.1), V(D - 0.1, 24.3, D - 0.1), V(-D + 0.1, 24.3, D - 0.1)], tint=WHITE, closed=True, post=2.0)
    # The cab: glass leaning out (7 m half at the sill to 7.6 at the head), mullions, a sill and a deep roof.
    y0, y1 = 24.3, 28.8
    r0, r1 = 6.6, 7.4
    corners0 = [V(-r0, y0, -r0), V(r0, y0, -r0), V(r0, y0, r0), V(-r0, y0, r0)]
    corners1 = [V(-r1, y1, -r1), V(r1, y1, -r1), V(r1, y1, r1), V(-r1, y1, r1)]
    box(a, V(0, y0 + 0.55, 0), (2 * r0, 1.1, 2 * r0), "concrete", skip=("bottom", "top"))  # the sill wall
    for i in range(4):
        b0, b1 = corners0[(i + 1) % 4], corners0[i]
        t0, t1 = corners1[(i + 1) % 4], corners1[i]
        for k in range(4):
            u0, u1 = k / 4, (k + 1) / 4
            p = [b1.lerp(b0, u0) + V(0, 1.1, 0), b1.lerp(b0, u1) + V(0, 1.1, 0), t1.lerp(t0, u1), t1.lerp(t0, u0)]
            nrm = Acc.normal(p)
            if nrm.dot(V(p[0].x, 0, p[0].z)) < 0:
                p = [p[1], p[0], p[3], p[2]]
            a.face(p, "facade", uvs=cell_uv("facade", F_TOWER_GLASS), emit=0.12)
        beam(a, corners0[i] + V(0, 1.1, 0), corners1[i], 0.25, "paint", tint=DARK)
    a.face([V(-r0, y0 + 1.1, -r0), V(r0, y0 + 1.1, -r0), V(r0, y0 + 1.1, r0), V(-r0, y0 + 1.1, r0)][::-1], "steel", tint=(0.3, 0.3, 0.3))  # (inside, seen through the glass)
    box(a, V(0, 29.1, 0), (17.2, 0.7, 17.2), "concrete", top="roof")
    box(a, V(0, 29.7, 0), (15.0, 0.5, 15.0), "concrete", top="roof", skip=("bottom",))
    # The roof kit: a lattice mast, the rotating radar's antenna, the red beacon, whips, the windsock, AC units.
    tower_legs(a, V(0, 29.95, 0), 0.6, 0.3, 6.5, 0.12, "paint", 3, tint=(0.8, 0.8, 0.78))
    box(a, V(0, 36.6, 0), (5.2, 0.5, 0.9), "paint", tint=(0.85, 0.85, 0.82), pitch=-12)
    box(a, V(0, 36.2, 0), (0.6, 0.5, 0.6), "steel")
    cyl(a, V(0, 37.0, 0), 0.22, 0.35, "lamps", 6, emit=1.0, lampk=L_RED)
    for x, z in ((5.5, 5.5), (-5.0, 5.8)):
        beam(a, V(x, 29.95, z), V(x, 35.0, z), 0.05, "paint", tint=DARK)
    beam(a, V(-6.2, 29.95, -6.2), V(-6.2, 34.0, -6.2), 0.12, "paint", tint=WHITE)
    windsock(a, V(-6.2, 33.8, -6.2), 225)
    box(a, V(4.0, 30.6, -3.5), (2.0, 1.2, 1.4), "facade", uvs={"-z": cell_uv("facade", F_BOX), "+z": cell_uv("facade", F_BOX)}, tint=(0.85, 0.85, 0.82))
    box(a, V(4.0, 30.6, -1.5), (2.0, 1.2, 1.4), "facade", uvs={"-z": cell_uv("facade", F_BOX), "+z": cell_uv("facade", F_BOX)}, tint=(0.85, 0.85, 0.82))
    # A cable tray / downpipes down the back.
    for x in (-4.0, 4.2):
        tube(a, V(x, 0.2, S + 0.15), V(x, TOP, S + 0.15), 0.08, "paint", 6, tint=(0.5, 0.52, 0.5))
    f = Acc("control_tower_far")
    box(f, V(0, (TOP + 3.0) / 2 - 1.0, 0), (2 * S, TOP + 5.0, 2 * S), "concrete", skip=("bottom",))
    box(f, V(0, 26.5, 0), (2 * r1, 4.6, 2 * r1), "facade", uvs={k: cell_uv("facade", F_TOWER_GLASS) for k in ("+x", "-x", "+z", "-z")}, top="concrete", skip=("bottom",))
    box(f, V(0, 29.3, 0), (17.2, 1.1, 17.2), "concrete")
    beam(f, V(0, 29.8, 0), V(0, 36.8, 0), 0.6, "paint", tint=(0.8, 0.8, 0.78))
    return [a, f]


def windsock(a, top, yaw):
    """A windsock from its pole top, blowing toward yaw (deg): an orange and white cone, sagging a little."""
    d = V(math.sin(math.radians(yaw)), -0.18, math.cos(math.radians(yaw))).normalized()
    top = Vector(top)
    rings = [(0.0, 0.45), (1.0, 0.4), (2.0, 0.33), (3.0, 0.26)]
    for i, ((t0, r0), (t1, r1)) in enumerate(zip(rings, rings[1:])):
        c0, c1 = top + d * t0, top + d * t1 + V(0, -0.08 * i, 0)
        x = d.cross(V(0, 1, 0)).normalized()
        y = x.cross(d)
        for s in range(6):
            a0, a1 = s / 6 * math.tau, (s + 1) / 6 * math.tau
            o0, o1 = x * math.cos(a0) + y * math.sin(a0), x * math.cos(a1) + y * math.sin(a1)
            a.face([c0 + o0 * r0, c0 + o1 * r0, c1 + o1 * r1, c1 + o0 * r1], "paint", tint=ORANGE if i % 2 == 0 else WHITE)


# --- HERO: the fuel tank (base_meshes.gd tank(): r 6, h 10 and a dome of r / 4; scaled per use) -------------------

TK_R = 6.0
TK_H = 10.0


@model("fuel_tank")
def fuel_tank():
    a = Acc("fuel_tank")
    seg = 24
    cyl(a, V(0, 0, 0), TK_R + 0.45, 0.5, "concrete", seg, ao=0.9)
    cyl(a, V(0, 0.5, 0), TK_R, TK_H - 0.5, "tank", seg, cap=False, tint=(0.8, 0.8, 0.78))
    cyl(a, V(0, TK_H - 0.65, 0), TK_R + 0.25, 0.3, "paint", seg, cap=False, tint=(0.85, 0.85, 0.8))  # the wind girder
    a.face([V(math.cos(-i / seg * math.tau) * (TK_R + 0.25), TK_H - 0.35, math.sin(-i / seg * math.tau) * (TK_R + 0.25)) for i in range(seg)], "paint",
           tint=(0.8, 0.8, 0.76))
    cyl(a, V(0, TK_H, 0), TK_R, TK_R * 0.25, "tank", seg, r2=0.9, tint=(0.95, 0.95, 0.92))  # the roof cone
    cyl(a, V(0, TK_H + TK_R * 0.25, 0), 0.5, 0.6, "steel", 8)  # the roof vent
    # The roof's edge railing.
    rp = [V(math.cos(i / 16 * math.tau) * (TK_R - 0.3), TK_H + 0.08, math.sin(i / 16 * math.tau) * (TK_R - 0.3)) for i in range(16)]
    railing(a, rp, 1.0, 4.0, 0.05, tint=(0.85, 0.85, 0.8), closed=True)
    # The spiral stair up the side: a tread band climbing a quarter turn and more, its handrail, posts.
    n = 18
    a0, a1 = math.radians(200), math.radians(200 + 150)
    for i in range(n):
        t0, t1 = a0 + (a1 - a0) * i / n, a0 + (a1 - a0) * (i + 1) / n
        y0, y1 = 0.5 + (TK_H - 0.5) * i / n, 0.5 + (TK_H - 0.5) * (i + 1) / n
        P = lambda t, r, y: V(math.cos(t) * r, y, math.sin(t) * r)
        q = [P(t0, TK_R + 0.05, y0), P(t0, TK_R + 1.0, y0), P(t1, TK_R + 1.0, y1), P(t1, TK_R + 0.05, y1)]
        if Acc.normal(q).y < 0:
            q.reverse()
        a.face(q, "steel", uvax=(V(1, 0, 0), V(0, 0, 1)))
        q2 = [q[0] - V(0, 0.25, 0), q[1] - V(0, 0.25, 0), q[1], q[0]]
        a.face(q2 if Acc.normal(q2).dot(V(math.cos(t0), 0, math.sin(t0))) > 0 else q2[::-1], "steel")
        beam(a, P(t0, TK_R + 1.0, y0 + 1.0), P(t1, TK_R + 1.0, y1 + 1.0), 0.05, "paint", tint=YELLOW)
        if i % 3 == 0:
            beam(a, P(t0, TK_R + 1.0, y0), P(t0, TK_R + 1.0, y0 + 1.0), 0.05, "paint", tint=YELLOW)
    # Base: the outlet pipe and its valve, an earthing strap, the stencils.
    tube(a, V(0, 0.9, -TK_R + 0.1), V(0, 0.9, -TK_R - 3.5), 0.3, "paint", 8, tint=(0.75, 0.66, 0.2))
    cyl(a, V(0, 0.55, -TK_R - 1.8), 0.4, 0.75, "steel", 8)
    tube(a, V(-0.45, 1.6, -TK_R - 1.8), V(0.45, 1.6, -TK_R - 1.8), 0.05, "paint", 4, tint=RED)
    tube(a, V(0, 0.9, -TK_R - 3.5), V(0, 0.0, -TK_R - 3.5), 0.3, "paint", 8, tint=(0.75, 0.66, 0.2))
    # (stencils on the shell, facing -z: the no-flame sign and the hazard band)
    rr = TK_R + 0.03
    def shell_rect(t_c, y0, h, w, cell, layer="marks"):
        ang = w / rr
        k = 4
        for i in range(k):
            t0 = t_c + ang * (0.5 - i / k)
            t1 = t_c + ang * (0.5 - (i + 1) / k)
            p = [V(math.cos(t0) * rr, y0, math.sin(t0) * rr), V(math.cos(t1) * rr, y0, math.sin(t1) * rr),
                 V(math.cos(t1) * rr, y0 + h, math.sin(t1) * rr), V(math.cos(t0) * rr, y0 + h, math.sin(t0) * rr)]
            if Acc.normal(p).dot(V(math.cos(t0), 0, math.sin(t0))) < 0:
                p = [p[1], p[0], p[3], p[2]]
                uv = cell_uv(layer, cell, (i + 1) / k, i / k)
                uv = [uv[1], uv[0], uv[3], uv[2]]
            else:
                uv = cell_uv(layer, cell, i / k, (i + 1) / k)
            a.face(p, layer, uvs=uv)
    shell_rect(-math.pi / 2 + 0.6, 2.2, 1.6, 2.2, M_NOFLAME)
    f = Acc("fuel_tank_far")
    cyl(f, V(0, 0, 0), TK_R, TK_H, "tank", 10, cap=False)
    cyl(f, V(0, TK_H, 0), TK_R, TK_R * 0.25, "tank", 10, r2=0.9)
    return [a, f]


@model("fuel_tank_wreck")
def fuel_tank_wreck():
    """The tank after the blast: a torn, blackened stub of the shell, plates peeled out, the roof fallen in."""
    import random
    rnd = random.Random(7)
    a = Acc("fuel_tank_wreck")
    seg = 20
    cyl(a, V(0, 0, 0), TK_R + 0.45, 0.5, "concrete", seg, ao=0.6, tint=(0.35, 0.33, 0.3))
    tops = [0.5 + TK_H * rnd.uniform(0.15, 0.42) for _ in range(seg)]
    for i in range(seg):
        t0, t1 = i / seg * math.tau, (i + 1) / seg * math.tau
        P = lambda t, r, y: V(math.cos(t) * r, y, math.sin(t) * r)
        h0, h1 = tops[i], tops[(i + 1) % seg]
        q = [P(t1, TK_R, 0.5), P(t0, TK_R, 0.5), P(t0, TK_R, h0), P(t1, TK_R, h1)]
        a.face(q, "charred")
        a.face([q[1], q[0], q[3], q[2]], "charred", ao=0.5)  # (the inside)
        if i % 4 == 1:  # a plate peeled outward
            out = V(math.cos(t0), 0, math.sin(t0))
            b0, b1 = P(t0, TK_R, h0), P(t1, TK_R, h1)
            tip0 = b0 + out * rnd.uniform(1.5, 3.5) + V(0, rnd.uniform(1.0, 3.0), 0)
            tip1 = b1 + out * rnd.uniform(1.5, 3.5) + V(0, rnd.uniform(0.5, 2.5), 0)
            pq = [b0, b1, tip1, tip0]
            a.face(pq, "charred")
            a.face(pq[::-1], "rust", ao=0.6)
    # The roof fallen in: a crumpled sheet across the stub, the floor a black pool.
    a.face([V(math.cos(-i / seg * math.tau) * (TK_R - 0.1), 0.55, math.sin(-i / seg * math.tau) * (TK_R - 0.1)) for i in range(seg)], "charred", ao=0.35)
    for i in range(5):
        t = rnd.uniform(0, math.tau)
        c = V(math.cos(t) * rnd.uniform(0, 3), 1.0 + rnd.uniform(0, 1.5), math.sin(t) * rnd.uniform(0, 3))
        box(a, c, (rnd.uniform(2, 4.5), 0.15, rnd.uniform(1.5, 3)), "charred", yaw=rnd.uniform(0, 180), pitch=rnd.uniform(-35, 35), roll=rnd.uniform(-25, 25))
    f = Acc("fuel_tank_wreck_far")
    cyl(f, V(0, 0, 0), TK_R, 3.5, "charred", 10, cap=False)
    return [a, f]


# --- HERO: the TSF maintenance gantry (zone_props.gd _gantry: four 22 m legs at +-7, decks at 7 / 14 / 21 m on the
# -z and +z sides, 16 x 2 m) -------------------------------------------------------------------------------------

@model("gantry_cage")
def gantry_cage():
    a = Acc("gantry_cage")
    hw, tall = 7.0, 22.0
    # The four legs: lattice towers (1.4 m square), hazard-striped feet on concrete pads.
    for cx in (-hw, hw):
        for cz in (-hw, hw):
            box(a, V(cx, 0.2, cz), (2.2, 0.4, 2.2), "concrete")
            tower_legs(a, V(cx, 0.4, cz), 0.62, 0.62, tall - 0.4, 0.16, "paint", 4, tint=YELLOW)
            for fk, (o, r) in {"-z": (V(cx + 0.7, 0.4, cz - 0.72), V(-1, 0, 0)), "+z": (V(cx - 0.7, 0.4, cz + 0.72), V(1, 0, 0))}.items():
                rect(a, o, r, V(0, 1, 0), 1.4, 1.2, "marks", cell=M_HAZARD, sub=(0, 0.6, 0, 0.5))
    # The decks: steel grating on two sides, railings on the outer edge, a toe board; cross beams at each level.
    for y in (7.0, 14.0, 21.0):
        for sz in (-1, 1):
            z = sz * hw
            box(a, V(0, y + 0.15, z), (2 * hw + 2.0, 0.3, 2.0), "steel", top="steel", tint=(0.9, 0.9, 0.9))
            box(a, V(0, y - 0.25, z), (2 * hw + 2.0, 0.5, 0.3), "paint", tint=YELLOW)
            railing(a, [V(-hw - 1.0, y + 0.3, z + sz * 0.95), V(hw + 1.0, y + 0.3, z + sz * 0.95)], 1.1, 2.0, 0.06, tint=YELLOW)
        for sx in (-1, 1):
            beam(a, V(sx * hw, y, -hw), V(sx * hw, y, hw), 0.35, "paint", tint=YELLOW)
        # The arms that reach in to a TSF's cockpit and shoulders (the middle level).
        if y == 14.0:
            for sz in (-1, 1):
                box(a, V(0, y + 0.15, sz * (hw - 2.4)), (3.0, 0.3, 2.8), "steel")
                railing(a, [V(-1.5, y + 0.3, sz * (hw - 3.8)), V(1.5, y + 0.3, sz * (hw - 3.8))], 1.1, 1.5, 0.05, tint=YELLOW)
    # A zig-zag stair up the -x/-z leg's outside.
    for k in range(3):
        y0 = k * 7.0
        x0 = -hw - 1.2
        for f in range(2):
            ya, yb = y0 + f * 3.5, y0 + (f + 1) * 3.5
            za, zb = (-hw + 3.5, -hw - 0.5) if f == 0 else (-hw - 0.5, -hw + 3.5)
            q = [V(x0 - 0.5, ya, za), V(x0 + 0.5, ya, za), V(x0 + 0.5, yb, zb), V(x0 - 0.5, yb, zb)]
            if Acc.normal(q).y < 0:
                q.reverse()
            a.face(q, "steel", uvax=(V(1, 0, 0), V(0, 0, 1)))
            beam(a, V(x0 - 0.55, ya + 1.0, za), V(x0 - 0.55, yb + 1.0, zb), 0.05, "paint", tint=YELLOW)
    # Umbilicals: hoses and cables hanging off the decks, the work lights, a power cabinet.
    for sz in (-1, 1):
        for x in (-3.0, 3.0):
            tube(a, V(x, 13.85, sz * (hw - 1.0)), V(x + 0.6, 0.2, sz * (hw - 2.5)), 0.09, "paint", 4, tint=BLACKP)
        for x in (-hw, hw):
            lamp_head(a, V(x * 0.85, tall + 0.2, sz * hw), 0.35, L_WHITE)
    box(a, V(hw + 2.2, 1.0, hw - 1.0), (1.2, 2.0, 1.6), "facade", uvs={"+x": cell_uv("facade", F_BOX)}, tint=(0.8, 0.8, 0.76))
    f = Acc("gantry_cage_far")
    for cx in (-hw, hw):
        for cz in (-hw, hw):
            box(f, V(cx, tall / 2, cz), (1.3, tall, 1.3), "paint", tint=YELLOW, skip=("bottom", "top"))
    for y in (7.0, 14.0, 21.0):
        for sz in (-1, 1):
            box(f, V(0, y, sz * hw), (2 * hw + 2.0, 0.6, 2.0), "steel", skip=("bottom",))
    return [a, f]


# --- HERO: the TSF launch pad (zone_props.gd: a 44 m concrete square from 1 m down to 0.25 m up, a yellow ring of
# r 15 and a cross) ----------------------------------------------------------------------------------------------

@model("launch_pad")
def launch_pad():
    a = Acc("launch_pad")
    H = 22.0
    top = 0.25
    a.face([V(-H, top, H), V(H, top, H), V(H, top, -H), V(-H, top, -H)], "apron", uvax=(V(1, 0, 0), V(0, 0, 1)), tint=(1.05, 1.05, 1.02))
    for sx, sz, r in ((0, -1, V(-1, 0, 0)), (0, 1, V(1, 0, 0)), (1, 0, V(0, 0, -1)), (-1, 0, V(0, 0, 1))):
        c = V(sx * H, 0, sz * H)
        o = c - r * H + V(0, -1.0, 0)
        rect(a, o, r, V(0, 1, 0), 2 * H, 1.0 + top, "concrete")
        # The edge's hazard band (painted on the top's rim, 0.8 m wide).
        n = V(sx, 0, sz)
        for k in range(11):
            p0 = c - r * H + r * (k * 4.0) - n * 0.8 + V(0, top + 0.012, 0)
            q = [p0, p0 + r * 4.0, p0 + r * 4.0 + n * 0.8, p0 + n * 0.8]
            if Acc.normal(q).y < 0:
                q = [q[1], q[0], q[3], q[2]]
            a.face(q, "marks", uvs=cell_uv("marks", M_HAZARD, 0, 1, 0, 0.2))
    # The ring (a painted yellow band, r 14.2 to 15.8, broken at the four compass points) and the cross.
    seg = 48
    for i in range(seg):
        if i % 12 in (11, 0):
            continue
        t0, t1 = i / seg * math.tau, (i + 1) / seg * math.tau
        P = lambda t, r: V(math.cos(t) * r, top + 0.015, math.sin(t) * r)
        q = [P(t0, 14.2), P(t1, 14.2), P(t1, 15.8), P(t0, 15.8)]
        if Acc.normal(q).y < 0:
            q.reverse()
        a.face(q, "paint", tint=YELLOW, uvax=(V(1, 0, 0), V(0, 0, 1)))
    for (w, d) in ((16.0, 1.2), (1.2, 16.0)):
        a.face([V(-w / 2, top + 0.016, d / 2), V(w / 2, top + 0.016, d / 2), V(w / 2, top + 0.016, -d / 2), V(-w / 2, top + 0.016, -d / 2)], "paint", tint=YELLOW,
               uvax=(V(1, 0, 0), V(0, 0, 1)))
    # Tie-down points, drain grates, the edge lights (blue, lit) at the corners and mid-sides.
    for x in (-8.0, 8.0):
        for z in (-8.0, 8.0):
            cyl(a, V(x, top, z), 0.35, 0.05, "steel", 6, tint=DARK)
    for sx in (-1, 1):
        a.face([V(sx * 19.0 - 0.4, top + 0.01, 6.0), V(sx * 19.0 + 0.4, top + 0.01, 6.0), V(sx * 19.0 + 0.4, top + 0.01, -6.0), V(sx * 19.0 - 0.4, top + 0.01, -6.0)],
               "steel", tint=(0.3, 0.3, 0.3), uvax=(V(1, 0, 0), V(0, 0, 1)))
    for x in (-H + 0.6, 0.0, H - 0.6):
        for z in (-H + 0.6, 0.0, H - 0.6):
            if x == 0.0 and z == 0.0:
                continue
            cyl(a, V(x, top, z), 0.22, 0.25, "steel", 6, tint=DARK)
            cyl(a, V(x, top + 0.25, z), 0.16, 0.12, "lamps", 6, emit=1.0, lampk=L_BLUE)
    f = Acc("launch_pad_far")
    f.face([V(-H, top, H), V(H, top, H), V(H, top, -H), V(-H, top, -H)], "apron", uvax=(V(1, 0, 0), V(0, 0, 1)))
    return [a, f]


@model("runway_light")
def runway_light():
    a = Acc("runway_light")
    cyl(a, V(0, 0, 0), 0.25, 0.15, "concrete", 6)
    cyl(a, V(0, 0.15, 0), 0.06, 0.4, "paint", 4, tint=YELLOW, cap=False)
    cyl(a, V(0, 0.55, 0), 0.16, 0.18, "lamps", 6, emit=1.0)
    return a


# --- HERO: Hangar Four's outside (base_meshes.gd hangar(): 88 m wide inside, 112 deep, walls 50, ridge 60, the
# 56 x 40 m door at -z; its frame: the door's centre on the ground). The inside (liner, trusses, bays, crane) is
# still base_meshes.gd's; this is the shell round it and the two sliding leaves. -----------------------------------

H4_HX = 44.0
H4_T = 0.8
H4_L = 112.0
H4_HW = 50.0
H4_RIDGE = 60.0
H4_DW = 28.0
H4_DH = 40.0


@model("hangar4_shell")
def hangar4_shell(far=False):
    a = Acc("hangar4_shell_far" if far else "hangar4_shell")
    X = H4_HX + H4_T
    z0, z1 = -H4_T, H4_L + H4_T
    # Side and back walls: a concrete plinth, then the cladding.
    for sx in (-1, 1):
        wall_z(a, z0, z1, 0, 2.0, sx * X, sx, "concrete")
        wall_z(a, z0, z1, 2.0, H4_HW, sx * X, sx, "h4_clad")
    wall_x(a, -X, X, 0, 2.0, z1, 1, "concrete")
    wall_x(a, -X, X, 2.0, H4_HW, z1, 1, "h4_clad")
    # The front: the walls either side of the door, the header over it.
    for sx in (-1, 1):
        xa, xb = sorted((sx * H4_DW, sx * X))
        wall_x(a, xa, xb, 0, 2.0, z0, -1, "concrete")
        wall_x(a, xa, xb, 2.0, H4_HW, z0, -1, "h4_clad")
    wall_x(a, -H4_DW, H4_DW, H4_DH, H4_HW, z0, -1, "h4_clad")
    # Gables and the roof (the corrugations down the slope), the eaves' overhang.
    for z, front in ((z0, -1), (z1, 1)):
        p = [V(-X, H4_HW, z), V(X, H4_HW, z), V(0, H4_RIDGE, z)]
        a.face(p if front > 0 else p[::-1], "h4_clad")
    for sx in (-1, 1):
        e0, e1 = V(sx * (X + 1.5), H4_HW - 0.3, z0 - 1.2), V(sx * (X + 1.5), H4_HW - 0.3, z1 + 1.2)
        r0, r1 = V(0, H4_RIDGE, z0 - 1.2), V(0, H4_RIDGE, z1 + 1.2)
        slope = (r0 - e0).length
        q = [e0, e1, r1, r0] if sx > 0 else [e1, e0, r0, r1]
        uv = [(q_.z / 4.0, (1.0 - abs(q_.x) / (X + 1.5)) * slope / 4.0) for q_ in q]  # (u along the roof, v down the slope)
        a.face(q, "h4_roof", uvs=uv)
        if not far:
            # Skylights down the slope, the gutter, the soffit under the overhang.
            for zs in (8.0, 36.0, 64.0, 92.0):
                s0, s1 = e0.lerp(r0, 0.42), e0.lerp(r0, 0.58)
                d = V(0, 0.04, 0)
                pts = [s0 + V(0, 0, zs - z0 + 1.2) + d, s0 + V(0, 0, zs - z0 + 13.2) + d, s1 + V(0, 0, zs - z0 + 13.2) + d, s1 + V(0, 0, zs - z0 + 1.2) + d]
                if Acc.normal(pts).y < 0:
                    pts.reverse()
                a.face(pts, "facade", uvs=cell_uv("facade", F_SKY))
            box(a, V(sx * (X + 1.6), H4_HW - 0.6, (z0 + z1) / 2), (0.5, 0.4, z1 - z0 + 2.4), "paint", tint=(0.5, 0.52, 0.5))
            a.face([V(sx * X, H4_HW - 0.35, z0 - 1.2), V(sx * (X + 1.5), H4_HW - 0.35, z0 - 1.2), V(sx * (X + 1.5), H4_HW - 0.35, z1 + 1.2), V(sx * X, H4_HW - 0.35, z1 + 1.2)][:: -sx],
                   "steel", ao=0.7)
    if far:
        a.face([V(H4_DW, 0.05, z0 - 0.05), V(-H4_DW, 0.05, z0 - 0.05), V(-H4_DW, H4_DH, z0 - 0.05), V(H4_DW, H4_DH, z0 - 0.05)], "h4_clad")
        return a
    # The ridge vent: a raised louvred box the length of the roof.
    box(a, V(0, H4_RIDGE + 0.6, (z0 + z1) / 2), (4.8, 1.6, z1 - z0 + 2.0), "roof", sides="facade",
        uvs={"+x": cell_uv("facade", F_VENT), "-x": cell_uv("facade", F_VENT)}, skip=("bottom",))
    # Steel pilasters down the long walls (the frame showing through), personnel doors, high windows, downpipes.
    for sx in (-1, 1):
        x = sx * (X + 0.25)
        for k in range(9):
            z = k * 14.0
            box(a, V(x, H4_HW / 2, z), (0.5, H4_HW, 0.9), "paint", tint=(0.36, 0.4, 0.37), skip=("bottom",))
        for k in range(8):
            zc = 7.0 + k * 14.0
            xw = sx * (X + 0.03)
            if sx > 0:
                rect(a, V(xw, 41.0, zc + 3.0), V(0, 0, -1), V(0, 1, 0), 6.0, 3.0, "facade", cell=F_WIN)
            else:
                rect(a, V(xw, 41.0, zc - 3.0), V(0, 0, 1), V(0, 1, 0), 6.0, 3.0, "facade", cell=F_WIN)
            downpipe(a, sx * (X + 0.2), zc + 6.5, H4_HW - 0.6, sx)
        for zc in (20.0, 76.0):
            xw = sx * (X + 0.03)
            if sx > 0:
                rect(a, V(xw, 0, zc + 0.8), V(0, 0, -1), V(0, 1, 0), 1.6, 2.4, "facade", cell=F_DOOR)
            else:
                rect(a, V(xw, 0, zc - 0.8), V(0, 0, 1), V(0, 1, 0), 1.6, 2.4, "facade", cell=F_DOOR)
            box(a, V(sx * (X + 0.7), 2.8, zc), (1.4, 0.15, 2.4), "paint", tint=DARK)
            lamp_head(a, V(sx * (X + 0.5), 3.2, zc), 0.2, L_SODIUM)
        # The big "4" down each side (as base_meshes.gd's, 16 m tall at 18 m up).
        if sx < 0:
            rect(a, V(-X - 0.06, 18.0, 5.0 - 0.0), V(0, 0, 1), V(0, 1, 0), 9.9, 16.0, "marks", cell=4, sub=(0.18, 0.82, 0, 1))
        else:
            rect(a, V(X + 0.06, 18.0, 14.0 + 9.9), V(0, 0, -1), V(0, 1, 0), 9.9, 16.0, "marks", cell=4, sub=(0.18, 0.82, 0, 1))
        # A caged ladder up to the roof at the back corner.
        ladder(a, V(sx * (X + 0.1), 0, z1 - 3.0), H4_HW, V(0, 0, 1), V(sx, 0, 0))
    # The back: vents, a roller door for vehicles, its sign.
    rect(a, V(6.0, 0, z1 + 0.03), V(-1, 0, 0), V(0, 1, 0), 12.0, 7.0, "facade", cell=F_SHUTTER)
    box(a, V(0, 7.4, z1 + 0.5), (13.0, 0.8, 1.0), "steel")
    for x in (-30.0, -18.0, 18.0, 30.0):
        rect(a, V(x + 1.5, 30.0, z1 + 0.03), V(-1, 0, 0), V(0, 1, 0), 3.0, 3.0, "facade", cell=F_VENT)
    # Over the door: the "4" and the firefly; the jambs' hazard stripes; the door's portal frame.
    rect(a, V(10.0 + 0.0, 41.2, z0 - 0.06), V(-1, 0, 0), V(0, 1, 0), 4.65, 7.5, "marks", cell=4, sub=(0.18, 0.82, 0, 1))
    rect(a, V(-5.5, 42.5, z0 - 0.06), V(-1, 0, 0), V(0, 1, 0), 5.0, 5.0, "marks", cell=M_EMBLEM)  # (the Developer 2026-11-09: smaller; was 8 m)
    for sx in (-1, 1):
        x = sx * (H4_DW + 2.0)
        for k in range(int(H4_DH / 3.2)):
            rect(a, V(x + 0.8, k * 3.2, z0 - 0.2), V(-1, 0, 0), V(0, 1, 0), 1.6, 3.2, "marks", cell=M_HAZARD, sub=(0, 0.5, 0, 1))
        box(a, V(sx * (H4_DW + 0.6), H4_DH / 2, -H4_T / 2), (1.2, H4_DH, H4_T + 0.2), "steel")
    box(a, V(0, H4_DH - 0.5, -H4_T / 2), (2 * H4_DW + 2.4, 1.0, H4_T + 0.6), "steel")
    # The door's top track, out past both corners only as far as an open leaf reaches (its outer edge 14.6 m past the
    # corner; the Developer 2026-11-09: "why is there a rail going way off the building"), hung from the wall, and held
    # up past the corners by a post with rakers at each end, a tie back to the wall above; the two floor rails.
    rail_hx = H4_HX + 16.0
    box(a, V(0, H4_DH + 1.0, z0 - 1.4), (2 * rail_hx, 1.2, 2.4), "steel")
    for k in range(9):
        x = -H4_HX + k * 2.0 * H4_HX / 8.0
        box(a, V(x, H4_DH + 2.8, z0 - 1.1), (0.6, 2.4, 1.8), "steel")
    for sx in (-1, 1):
        px, zp = sx * rail_hx, z0 - 1.4
        beam(a, V(px, 0, zp), V(px, H4_DH + 1.6, zp), 1.0, "steel")
        box(a, V(px, 0.15, zp), (2.6, 0.3, 2.6), "concrete", skip=("bottom",))
        beam(a, V(px + sx * 9.0, 0, zp), V(px, 16.0, zp), 0.6, "steel")
        beam(a, V(px, 0, zp + 9.0), V(px, 16.0, zp), 0.6, "steel")
        for fx, fz in ((px + sx * 9.0, zp), (px, zp + 9.0)):
            box(a, V(fx, 0.12, fz), (1.6, 0.24, 1.6), "concrete", skip=("bottom",))
        tube(a, V(sx * H4_HX, H4_HW - 2.0, z0 - 0.1), V(px, H4_DH + 1.6, zp), 0.14, "steel")
    for zr in (z0 - 0.8, z0 - 2.0):
        box(a, V(0, 0.09, zr), (2 * rail_hx, 0.1, 0.4), "steel", skip=("bottom",))
    # Floodlights over the door, lighting the apron.
    for x in (-20.0, 0.0, 20.0):
        box(a, V(x, H4_DH + 4.6, z0 - 0.8), (1.6, 0.8, 1.0), "steel", tint=DARK)
        rect(a, V(x + 0.7, H4_DH + 4.25, z0 - 1.31), V(-1, 0, 0), V(0, 1, 0), 1.4, 0.7, "lamps", cell=L_WHITE, emit=1.0)
    # Inside, on the back wall: GPT's firefly stencil (the Developer 2026-11-09; base_meshes.gd's drawn 18 m disc goes).
    rect(a, V(-8.0, 20.0, H4_L - 0.3), V(-1, 0, 0), V(0, 1, 0), 12.0, 12.0, "marks", cell=M_EMBLEM)
    return [a, hangar4_shell(True)] if not far else a


@model("hangar4_door")
def hangar4_door():
    """One sliding leaf (centred on x, bottom at 0, -z its outside): cladding both faces, a steel frame, the hazard
    foot, the firefly at 20 m."""
    a = Acc("hangar4_door")
    hw = H4_DW * 0.5 + 0.6  # (H4_DW is the half width: two leaves meet at the middle and reach the jambs; the Developer 2026-11-09)
    h = H4_DH + 0.4
    box(a, V(0, h / 2, 0), (2 * hw, h, 0.8), "h4_clad", top="steel")
    for x in (-hw + 0.3, hw - 0.3):
        box(a, V(x, h / 2, -0.45), (0.6, h, 0.12), "steel")
    for y in (0.4, 13.5, 27.0, h - 0.4):
        box(a, V(0, y, -0.45), (2 * hw, 0.6, 0.12), "steel")
    for k in range(int(2 * hw / 3.2)):
        rect(a, V(hw - k * 3.2, 0.7, -0.52), V(-1, 0, 0), V(0, 1, 0), 3.2, 1.6, "marks", cell=M_HAZARD, sub=(0, 1, 0, 0.5))
    rect(a, V(2.0, 18.0, -0.52), V(-1, 0, 0), V(0, 1, 0), 4.0, 4.0, "marks", cell=M_EMBLEM)  # (smaller: was 9 m)
    # Rollers along the top, a handle and a stencil on the inside.
    for x in (-hw + 2.0, hw - 2.0):
        cyl(a, V(x, h, 0), 0.5, 0.6, "steel", 8)
    return a


# --- HERO: barracks and the mess (base_meshes.gd block(): len along x, wid along z, 3.4 m a floor, a gable roof
# rising wid * 0.22, the door at the front, -z) --------------------------------------------------------------------

def barracks_block(name, ln, wd, floors, fh=3.4, roof_tint=(1, 1, 1), mess=False):
    a = Acc(name)
    hx, hz = ln / 2, wd / 2
    h = fh * floors
    rise = wd * 0.22
    # The plinth and the walls.
    box(a, V(0, 0.3, 0), (ln + 0.3, 0.6, wd + 0.3), "concrete", skip=("bottom",))
    for sz in (-1, 1):
        wall_x(a, -hx, hx, 0.6, h, sz * hz, sz, "prefab")
    for sx in (-1, 1):
        wall_z(a, -hz, hz, 0.6, h, sx * hx, sx, "prefab")
        # The gable end above the eaves.
        p = [V(sx * hx, h, -hz), V(sx * hx, h, hz), V(sx * hx, h + rise, 0)]
        a.face(p if Acc.normal(p).x * sx > 0 else p[::-1], "prefab")
    # Floor bands, the windows (some lit), the doors.
    for f in range(1, floors):
        box(a, V(0, f * fh, 0), (ln + 0.12, 0.25, wd + 0.12), "paint", tint=(0.55, 0.58, 0.55), skip=("bottom", "top"))
    k = 0
    for f in range(floors):
        y = f * fh + fh * 0.36 + (0.3 if f == 0 else 0.0)
        for sz in (-1, 1):
            right = V(-1, 0, 0) if sz < 0 else V(1, 0, 0)
            x = -hx + 2.2
            while x < hx - 2.4:
                if sz < 0 and f == 0 and abs(x + 0.8) < 2.0:
                    x += 3.0
                    continue  # (the front door)
                lit = (k * 7) % 11 == 0
                k += 1
                o = V(x + (1.6 if sz < 0 else 0.0), y, sz * (hz + 0.03))
                rect(a, o, right, V(0, 1, 0), 1.6, fh * 0.42, "facade", cell=F_WIN_LIT if lit else F_WIN, emit=0.5 if lit else 0.0)
                x += 3.0
    rect(a, V(0.8, 0.6, -hz - 0.03), V(-1, 0, 0), V(0, 1, 0), 1.6, 2.2, "facade", cell=F_DOOR)
    box(a, V(0, 2.95, -hz - 0.8), (3.2, 0.15, 1.6), "paint", tint=DARK)
    box(a, V(0, 0.38, -hz - 0.8), (2.6, 0.16, 1.4), "concrete")
    lamp_head(a, V(0, 2.85, -hz - 0.15), 0.15, L_SODIUM)
    rect(a, V(-1.6, 1.4, -hz - 0.03), V(-1, 0, 0), V(0, 1, 0), 0.8, 0.8, "facade", cell=F_SIGN_WHITE if not mess else F_SIGN_RED, sub=(0, 1, 0.15, 0.85))
    # The roof: standing seam, an overhang, the ridge cap.
    for sz in (-1, 1):
        e0, e1 = V(-hx - 0.4, h - 0.12, sz * (hz + 0.6)), V(hx + 0.4, h - 0.12, sz * (hz + 0.6))
        r0, r1 = V(-hx - 0.4, h + rise, 0), V(hx + 0.4, h + rise, 0)
        q = [e0, e1, r1, r0]
        if Acc.normal(q).y < 0:
            q = q[::-1]
        slope = (r0 - e0).length
        uvs = [((p.x if sz > 0 else -p.x) / 4.0, (1.0 - abs(p.z) / (hz + 0.6)) * slope / 4.0) for p in q]
        a.face(q, "corr_roof" if mess else "roof", uvs=uvs, tint=roof_tint)
        a.face([e0, e1, e1 + V(0, 0, -sz * 0.6), e0 + V(0, 0, -sz * 0.6)] if sz < 0 else [e1, e0, e0 + V(0, 0, -sz * 0.6), e1 + V(0, 0, -sz * 0.6)], "steel", ao=0.6)
    box(a, V(0, h + rise + 0.05, 0), (ln + 0.9, 0.18, 0.5), "steel", tint=(0.8, 0.8, 0.8))
    # Downpipes, AC units on the back, a gutter.
    for sx in (-1, 1):
        for sz in (-1, 1):
            downpipe(a, sx * (hx - 0.2), sz * (hz + 0.12), h, sz)
    for x in (-hx * 0.5, hx * 0.3):
        box(a, V(x, 0.95, hz + 0.45), (1.0, 0.8, 0.7), "facade", uvs={"+z": cell_uv("facade", F_BOX)}, tint=(0.85, 0.85, 0.82))
    if floors > 1:
        # The outside stair up the +x end: flights, landings, a door on each floor, a railing.
        sx = hx + 0.7
        for f in range(floors - 1):
            y0, y1 = f * fh + (0.6 if f == 0 else 0.0), (f + 1) * fh
            za, zb = (hz - 0.8, -hz + 2.8) if f % 2 == 0 else (-hz + 2.8, hz - 0.8)
            q = [V(sx - 0.55, y0, za), V(sx + 0.55, y0, za), V(sx + 0.55, y1, zb), V(sx - 0.55, y1, zb)]
            if Acc.normal(q).y < 0:
                q.reverse()
            a.face(q, "steel", uvax=(V(1, 0, 0), V(0, 0, 1)))
            beam(a, V(sx + 0.6, y0 + 1.0, za), V(sx + 0.6, y1 + 1.0, zb), 0.05, "paint", tint=GREENP)
            box(a, V(sx, y1 - 0.08, 0), (1.3, 0.16, wd * 0.5), "steel")
            railing(a, [V(sx + 0.62, y1, -wd * 0.25), V(sx + 0.62, y1, wd * 0.25)], 1.05, 1.5, 0.05, tint=GREENP)
            rect(a, V(hx + 0.03, y1, 0.8), V(0, 0, -1), V(0, 1, 0), 1.6, 2.1, "facade", cell=F_DOOR)
            beam(a, V(sx + 0.6, 0, -wd * 0.25 if f % 2 == 0 else wd * 0.25), V(sx + 0.6, y1, -wd * 0.25 if f % 2 == 0 else wd * 0.25), 0.1, "paint", tint=GREENP)
    if mess:
        tube(a, V(hx - 6.0, h, 3.0), V(hx - 6.0, h + rise + 2.5, 3.0), 0.5, "steel", 8)
        for x in (hx - 9.0, hx - 4.0):
            rect(a, V(x, h - 1.8, hz + 0.03), V(1, 0, 0), V(0, 1, 0), 1.2, 1.2, "facade", cell=F_VENT)
        rect(a, V(-3.0, h - 1.6, -hz - 0.04), V(-1, 0, 0), V(0, 1, 0), 6.0, 1.2, "paint", tint=RED)
    f = Acc(name + "_far")
    box(f, V(0, h / 2, 0), (ln, h, wd), "prefab", skip=("bottom", "top"))
    for sz in (-1, 1):
        q = [V(-hx - 0.4, h, sz * (hz + 0.5)), V(hx + 0.4, h, sz * (hz + 0.5)), V(hx + 0.4, h + rise, 0), V(-hx - 0.4, h + rise, 0)]
        f.face(q if Acc.normal(q).y > 0 else q[::-1], "corr_roof" if mess else "roof", tint=roof_tint)
    for sx in (-1, 1):
        p = [V(sx * hx, h, -hz), V(sx * hx, h, hz), V(sx * hx, h + rise, 0)]
        f.face(p if Acc.normal(p).x * sx > 0 else p[::-1], "prefab")
    return [a, f]


@model("barracks")
def barracks_models():
    out = []
    # (18 x 7, one and two floors: the airfield's prefab huts behind the tower, zone_props.gd _airfield; the
    # Developer 2026-10-19: "concrete blocks of the military base have no texture")
    for ln, wd, fl in ((40, 12, 2), (40, 12, 3), (28, 10, 1), (18, 7, 1), (18, 7, 2)):
        out += barracks_block("barracks_%dx%d_%d" % (ln, wd, fl), ln, wd, fl)
    out += barracks_block("mess", 32, 18, 1, fh=6.0, roof_tint=(1.0, 0.55, 0.45), mess=True)
    return out


# --- MINOR: the tool cart (base_meshes.gd cart(): 1.2 x 2 m, a lid, a push bar; red, blue or olive) ----------------

@model("cart")
def cart_models():
    """The apron's tugs (the Developer 2026-11-09: "crude and untextured"; the hangar floor's are tools/blender/hangar_tug.py):
    a low slab body on four real wheels, an open seat under a roll bar, hazard-striped bumpers."""
    out = []
    for nm, col in (("cart_red", (0.62, 0.15, 0.12)), ("cart_blue", (0.2, 0.3, 0.5)), ("cart_olive", OLIVEP)):
        a = Acc(nm)
        dk = tuple(c * 0.72 for c in col)
        box(a, V(0, 0.52, 0), (1.25, 0.44, 2.3), "paint", tint=col)  # the body
        box(a, V(0, 0.82, -0.45), (1.1, 0.16, 1.15), "paint", tint=dk)  # the engine deck
        box(a, V(0, 0.8, 0.55), (0.46, 0.1, 0.46), "steel", tint=DARK)  # the seat
        box(a, V(0, 1.06, 0.8), (0.46, 0.46, 0.08), "steel", tint=DARK)
        tube(a, V(-0.42, 0.74, 0.98), V(-0.42, 1.52, 0.98), 0.03, "steel")  # the roll bar
        tube(a, V(0.42, 0.74, 0.98), V(0.42, 1.52, 0.98), 0.03, "steel")
        tube(a, V(-0.42, 1.52, 0.98), V(0.42, 1.52, 0.98), 0.03, "steel")
        tube(a, V(0, 0.8, 0.12), V(0, 1.14, -0.06), 0.022, "steel", tint=DARK)  # the steering wheel's column
        for zb, s in ((-1.24, -1), (1.24, 1)):
            box(a, V(0, 0.42, zb), (1.34, 0.26, 0.16), "steel")
            u = V(-1, 0, 0) if s < 0 else V(1, 0, 0)
            x0 = 0.64 if s < 0 else -0.64
            rect(a, V(x0, 0.3, zb + s * 0.09), u, V(0, 1, 0), 1.28, 0.24, "marks", cell=M_HAZARD, sub=(0, 1, 0, 0.19))
        for x in (-0.66, 0.66):
            for z in (-0.72, 0.72):
                tube(a, V(x - 0.13, 0.25, z), V(x + 0.13, 0.25, z), 0.25, "steel", seg=10, tint=DARK, caps=True)
        out.append(a)
    return out


# --- MINOR: the shipping container (base_meshes.gd "container": 12 x 2.6 x 2.44 m, the length along x; rust red,
# blue, green or sand). Corrugated sides on the container layer, the corner posts and rails, the door end (+x) with
# its locking bars, a stencilled number. 2026-10-29, the Developer: the FAB's containers "need textures and a little
# redo".

CONTAINERS = (("container_red", (0.62, 0.2, 0.14)), ("container_blue", (0.24, 0.36, 0.55)),
              ("container_green", (0.36, 0.44, 0.28)), ("container_sand", (0.72, 0.58, 0.3)))


@model("container")
def container_models():
    out = []
    hx, hz, H = 6.0, 1.22, 2.6
    for nm, col in CONTAINERS:
        a = Acc(nm)
        dk = tuple(c * 0.72 for c in col)
        # The box, set in from the frame by the posts' depth: corrugated walls and ends, a flat painted roof.
        box(a, V(0, 1.3, 0), (2 * hx - 0.16, H - 0.2, 2 * hz - 0.08), "container", skip=("bottom",), top="paint", tint=col)
        # The frame: corner posts, top and bottom side rails (rusting along the bottom), the end headers.
        for x in (-hx + 0.08, hx - 0.08):
            for z in (-hz + 0.06, hz - 0.06):
                box(a, V(x, H / 2, z), (0.16, H, 0.12), "paint", tint=dk, skip=("bottom",))
        for z in (-hz + 0.04, hz - 0.04):
            beam(a, V(-hx + 0.16, H - 0.08, z), V(hx - 0.16, H - 0.08, z), 0.1, "paint", h=0.16, tint=dk, skip_ends=True)
            beam(a, V(-hx + 0.16, 0.1, z), V(hx - 0.16, 0.1, z), 0.1, "rust", h=0.2, tint=(0.9, 0.85, 0.8), skip_ends=True)
        for x in (-hx + 0.06, hx - 0.06):
            beam(a, V(x, H - 0.08, -hz + 0.12), V(x, H - 0.08, hz - 0.12), 0.14, "paint", h=0.16, tint=dk, skip_ends=True)
        # The doors (+x): the leaves' seam, four locking bars with their cams.
        rect(a, V(hx - 0.08, 0.2, 0.02), V(0, 0, -1), V(0, 1, 0), 0.04, H - 0.4, "paint", tint=tuple(c * 0.35 for c in col), off=0.012)
        for z in (-0.85, -0.3, 0.3, 0.85):
            beam(a, V(hx - 0.06, 0.2, z), V(hx - 0.06, H - 0.2, z), 0.035, "paint", tint=dk, skip_ends=True)
        # The stencilled number (both sides, near the doors) in white, reading left to right from outside.
        num = {"container_red": "4127", "container_blue": "2081", "container_green": "6630", "container_sand": "3519"}[nm]
        for sz in (-1, 1):
            u = V(sz, 0, 0)
            o = V(hx - 1.5 if sz > 0 else hx - 0.46, 2.0, sz * (hz - 0.04))
            for i, ch in enumerate(num):
                rect(a, o + u * (i * 0.26), u, V(0, 1, 0), 0.26, 0.36, "marks", cell=int(ch), sub=(0.18, 0.82, 0, 1),
                     tint=WHITE, off=0.015)
        out.append(a)
    return out


# --- MINOR: the rest of the rear base's old props (2026-10-29, the Developer: "any other old assets" ... "just watch
# triangles for performance"): each in base_meshes.gd's frame and size, a modest budget over the old builder's (or
# under it, where the kit's textures do what the old geometry did: the shed's ribs).

def oriented_ring(c, axis, r, seg):
    """seg points round axis (unit) at radius r about c."""
    axis = Vector(axis).normalized()
    x = axis.cross(V(0, 1, 0))
    if x.length < 1e-4:
        x = axis.cross(V(1, 0, 0))
    x.normalize()
    y = x.cross(axis)
    return [Vector(c) + (x * math.cos(i / seg * math.tau) + y * math.sin(i / seg * math.tau)) * r for i in range(seg)]


def wheel(acc, c, r=0.5, w=0.36, seg=6):
    """A road wheel turning about x: the tyre round, the outer face a hub (no inner face: nobody sees it)."""
    c = Vector(c)
    sx = 1.0 if c.x >= 0 else -1.0
    a, b = c - V(sx * w / 2, 0, 0), c + V(sx * w / 2, 0, 0)
    ra, rb = oriented_ring(a, V(1, 0, 0), r, seg), oriented_ring(b, V(1, 0, 0), r, seg)
    for i in range(seg):
        j = (i + 1) % seg
        q = [ra[i], ra[j], rb[j], rb[i]]
        m = sum(q, Vector()) / 4
        acc.face(q if Acc.normal(q).dot(m - (a + b) / 2) > 0 else q[::-1], "steel", tint=(0.35, 0.35, 0.35))
    acc.face(rb if Acc.normal(rb).x * sx > 0 else rb[::-1], "steel", tint=(0.55, 0.55, 0.5))


@model("bowser")
def bowser_model():
    """The fuel bowser (base_meshes.gd bowser(): cab at the front (-z), a tank on the back, a pump cabinet behind)."""
    a = Acc("bowser")
    box(a, V(0, 1.6, -3.2), (2.4, 2.0, 2.0), "olive", skip=("bottom",))  # the cab
    rect(a, V(1.05, 1.75, -4.21), V(-1, 0, 0), V(0, 1, 0), 2.1, 0.8, "facade", cell=F_TOWER_GLASS)  # windscreen
    for s in (-1, 1):
        rect(a, V(s * 1.21, 1.8, -3.9 if s > 0 else -2.5), V(0, 0, 1) * s, V(0, 1, 0), 1.4, 0.6, "facade", cell=F_TOWER_GLASS)
        rect(a, V(s * 0.95 - 0.12, 0.85, -4.21), V(-1, 0, 0), V(0, 1, 0), 0.24, 0.16, "lamps", cell=L_WARM, emit=0.0)
    box(a, V(0, 0.75, -4.25), (2.3, 0.22, 0.12), "steel", tint=STEELP, skip=("bottom",))  # bumper
    box(a, V(0, 0.85, 0.4), (2.0, 0.4, 6.4), "steel", skip=("bottom", "top"))  # chassis rails
    tube(a, V(0, 2.0, -1.9), V(0, 2.0, 3.3), 1.15, "tank", 10, tint=(0.62, 0.66, 0.56), caps=True)
    box(a, V(0, 3.2, 0.7), (0.5, 0.12, 4.0), "steel", tint=STEELP, skip=("bottom",))  # the walkway on top
    box(a, V(0, 2.0, 3.65), (1.6, 1.5, 0.5), "paint", tint=YELLOW, skip=("bottom",))  # pump cabinet
    rect(a, V(-0.65, 1.4, 3.9), V(1, 0, 0), V(0, 1, 0), 1.3, 1.2, "facade", cell=F_PANEL, off=0.01)
    rect(a, V(-1.1, 2.35, 3.0), V(0, 0, -1), V(0, 1, 0), 0.9, 0.4, "marks", cell=M_NOFLAME, off=0.02)  # no naked flames
    for z in (-3.0, 0.0, 2.6):
        for x in (-1.05, 1.05):
            wheel(a, V(x, 0.5, z))
    return a


@model("generator")
def generator_model():
    """A skid generator (base_meshes.gd: 3 x 1.8 x 1.6 olive, a dark panel at the front (-z), an exhaust stack, its
    cable off across the ground)."""
    a = Acc("generator")
    box(a, V(0, 0.1, 0), (3.3, 0.2, 1.8), "steel", skip=("bottom",))  # skid
    box(a, V(0, 1.1, 0), (3.0, 1.8, 1.6), "olive", skip=("bottom",))
    for s in (-1, 1):  # vents in both ends
        rect(a, V(s * 1.5, 0.6, -0.55 * s), V(0, 0, s), V(0, 1, 0), 1.1, 1.0, "facade", cell=F_VENT, off=0.01)
    rect(a, V(1.1, 0.6, -0.81), V(-1, 0, 0), V(0, 1, 0), 1.4, 0.8, "facade", cell=F_BOX)  # its panel: fan, warning
    rect(a, V(-0.3, 0.7, 0.81), V(1, 0, 0), V(0, 1, 0), 1.2, 0.8, "facade", cell=F_VENT)
    tube(a, V(-1.0, 2.0, 0.3), V(-1.0, 3.2, 0.3), 0.1, "steel", 6)  # exhaust
    box(a, V(-1.0, 3.25, 0.3), (0.3, 0.06, 0.3), "steel", skip=("bottom",))  # its rain cap
    beam(a, V(1.5, 0.3, 0), V(5.0, 0.05, 2.0), 0.1, "steel", tint=(0.2, 0.2, 0.2), skip_ends=True)  # the cable
    return a


@model("shed")
def shed_model():
    """The vehicle shed (base_meshes.gd "shed": len along x (26 here, the data's), 16 deep, h 13 (scaled to others);
    clad back and sides, the front (-z) open under a header, a truck in for work)."""
    a = Acc("shed")
    hx, hz, h = 13.0, 8.0, 13.0
    wall_x(a, -hx, hx, 0, h, hz, 1, "corr_wall")
    wall_z(a, -hz, hz, 0, h, hx, 1, "corr_wall")
    wall_z(a, -hz, hz, 0, h, -hx, -1, "corr_wall")
    box(a, V(0, h - 1.2, -hz - 0.1), (2 * hx, 2.4, 0.2), "corr_wall", skip=("bottom",))  # the header over the opening
    rect(a, V(-6.0, h - 2.0, -hz - 0.21), V(1, 0, 0), V(0, 1, 0), 2.0, 1.2, "facade", cell=F_SIGN_WHITE)
    box(a, V(0, h + 0.2, 0), (2 * hx + 1.0, 0.4, 2 * hz + 1.5), "corr_roof", skip=("bottom",))
    for s in (-1, 1):  # the corner posts either side of the opening
        box(a, V(s * (hx - 0.2), (h - 2.4) / 2, -hz + 0.2), (0.4, h - 2.4, 0.4), "paint", tint=YELLOW, skip=("bottom", "top"))
    downpipe(a, hx + 0.1, hz - 0.3, h, 1)
    a.inside = True  # the inside: the walls' backs, the floor
    wall_x(a, -hx + 0.05, hx - 0.05, 0, h, hz - 0.05, -1, "corr_wall")
    wall_z(a, -hz, hz - 0.05, 0, h, hx - 0.05, -1, "corr_wall")
    wall_z(a, -hz, hz - 0.05, 0, h, -hx + 0.05, 1, "corr_wall")
    a.face([V(-hx, h, -hz), V(hx, h, -hz), V(hx, h, hz), V(-hx, h, hz)], "corr_roof")  # the roof's underside
    a.inside = False
    a.face([V(-hx, 0.04, hz), V(hx, 0.04, hz), V(hx, 0.04, -hz), V(-hx, 0.04, -hz)], "concrete")
    # The truck in for work (the old builder's olive box, as a truck): cab, a canvas-topped bed, its wheels.
    tx, tz = -hx * 0.5, -hz + 4.0
    box(a, V(tx, 1.4, tz - 2.6), (2.3, 1.8, 1.6), "olive", skip=("bottom",))
    rect(a, V(tx + 1.0, 1.6, tz - 3.41), V(-1, 0, 0), V(0, 1, 0), 2.0, 0.6, "facade", cell=F_TOWER_GLASS)
    box(a, V(tx, 1.6, tz + 1.0), (2.4, 2.2, 5.0), "olive", skip=("bottom",), tint=(0.85, 0.9, 0.8))
    for z in (-2.6, 2.0):
        for x in (-1.0, 1.0):
            wheel(a, V(tx + x, 0.5, tz + z))
    return a


@model("water_tower")
def water_tower_model():
    """The water tower (base_meshes.gd: four legs from +-3 m leaning in to +-2.1 at h (20), braced; a 4.5 m tank on
    top, 6 m tall with a low cone roof; a ladder up one leg). Built for h 20 (scaled for others)."""
    a = Acc("water_tower")
    h = 20.0
    legs = [V(-3, 0, -3), V(3, 0, -3), V(3, 0, 3), V(-3, 0, 3)]
    leg = lambda c, y: c * (1 - 0.3 * y / h) + V(0, y, 0)
    for c in legs:
        beam(a, leg(c, 0), leg(c, h), 0.4, "steel", skip_ends=True)
    for y in (h * 0.33, h * 0.66):
        for i in range(4):
            beam(a, leg(legs[i], y), leg(legs[(i + 1) % 4], y), 0.16, "steel", skip_ends=True)
    for i in range(4):  # X bracing, the middle bay
        c0, c1 = legs[i], legs[(i + 1) % 4]
        for y0, y1 in ((h * 0.33, h * 0.66),):
            beam(a, leg(c0, y0), leg(c1, y1), 0.12, "steel", skip_ends=True)
            beam(a, leg(c1, y0), leg(c0, y1), 0.12, "steel", skip_ends=True)
    cyl(a, V(0, h - 0.3, 0), 4.7, 0.3, "steel", 12, cap=False, bottom_cap=True)  # the deck under the tank
    cyl(a, V(0, h, 0), 4.5, 6.0, "tank", 12, cap=False, tint=(0.75, 0.8, 0.76))
    cyl(a, V(0, h + 6.0, 0), 4.5, 1.1, "paint", 12, r2=0.6, tint=(0.6, 0.64, 0.6))  # cone roof
    rect(a, V(-1.6, h + 2.3, -4.47), V(1, 0, 0), V(0, 1, 0), 3.2, 1.6, "facade", cell=F_SIGN_BLUE, off=0.03)
    # The ladder up the front (-z) face: two rails, flat rungs (one quad each: a cheap ladder).
    f0, f1 = leg(legs[0], 0) + V(1.0, 0, -0.1), leg(legs[0], h) + V(1.0, 0, -0.1)
    for dx in (0.0, 0.5):
        beam(a, f0 + V(dx, 0, 0), f1 + V(dx, 0, 0), 0.06, "paint", tint=STEELP, skip_ends=True)
    for k in range(1, 14):
        t = k / 14
        p0 = f0.lerp(f1, t)
        rect(a, p0 + V(0.5, 0, -0.03), V(-1, 0, 0), V(0, 1, 0), 0.5, 0.05, "paint", tint=STEELP)
    return a


@model("radar")
def radar_model():
    """The air-search radar (base_meshes.gd: an 8-sided concrete plinth to 6 m, a mast to 9, the dish tilted up toward
    -z, its feed arm). The dish both sides (the kit's shader culls backs)."""
    a = Acc("radar")
    cyl(a, V(0, 0, 0), 2.2, 6.0, "concrete", 8, r2=1.6)
    rect(a, V(0.5, 0, -2.13), V(-1, 0, 0), V(0, 1, 0), 1.0, 2.0, "facade", cell=F_DOOR)  # the equipment room's door
    cyl(a, V(0, 6.0, 0), 0.5, 3.0, "steel", 6, cap=False)
    box(a, V(0, 9.2, 0), (1.4, 0.6, 1.4), "paint", tint=WHITE, skip=("bottom",))  # the turning head
    tilt = V(0, 0.55, -1).normalized()
    c = V(0, 9.5, 0)
    seg = 12
    r0 = oriented_ring(c - tilt * 0.4, tilt, 0.6, seg)
    r1 = oriented_ring(c + tilt * 1.6, tilt, 5.0, seg)
    for i in range(seg):
        j = (i + 1) % seg
        q = [r0[i], r0[j], r1[j], r1[i]]
        front = Acc.normal(q).dot(tilt) > 0
        a.face(q if front else q[::-1], "paint", tint=(0.86, 0.87, 0.84))  # the concave face
        a.face(q[::-1] if front else q, "paint", tint=(0.62, 0.64, 0.62))  # its back
    beam(a, c + tilt * 1.4, c + tilt * 4.5, 0.12, "steel", skip_ends=True)
    box(a, c + tilt * 4.6, (0.35, 0.35, 0.35), "steel", tint=DARK)  # the feed horn
    rect(a, V(-0.5, 4.2, -1.73), V(1, 0, 0), V(0, 1, 0), 1.0, 1.0, "marks", cell=M_HAZARD, off=0.02)
    return a


@model("sign")
def sign_models():
    """The road signs (base_meshes.gd "sign": two posts, a 2.4 x 1.2 board at 2.4 m facing -z, its colour from the
    data): white the hangar sign, red STOP, blue KITAYAMA, yellow CAUTION; sign_blank a white board for a number."""
    out = []
    for nm, cell in (("sign_white", F_SIGN_WHITE), ("sign_red", F_SIGN_RED), ("sign_blue", F_SIGN_BLUE),
                     ("sign_yellow", F_SIGN_YELLOW), ("sign_blank", None)):
        a = Acc(nm)
        for x in (-0.9, 0.9):
            beam(a, V(x, 0, 0.06), V(x, 2.95, 0.06), 0.08, "steel", tint=STEELP, skip_ends=True)
        box(a, V(0, 2.4, 0), (2.4, 1.2, 0.06), "paint", tint=WHITE if cell is None else (0.8, 0.8, 0.78), skip=("bottom",))
        if cell is not None:
            rect(a, V(1.2, 1.8, -0.03), V(-1, 0, 0), V(0, 1, 0), 2.4, 1.2, "facade", cell=cell, off=0.005)
        out.append(a)
    return out


# --- MINOR: the concrete T-wall section (base_meshes.gd "wall", depot.gd _twall_run: 1.47 m along the run (z), the
# slab 0.32 thick and 3.7 tall from 0.1 m, the foot 1.7 x 0.5 from 0.2 m; origin under the slab, 0.2 m in the ground)

@model("twall")
def twall_models():
    out = []
    for nm, mark in (("twall", False), ("twall_num", True)):
        a = Acc(nm)
        w = 1.47 / 2
        # The slab, tapering a little toward the top, a chamfered head; the foot.
        pts_b = [V(-0.2, 0.1, -w), V(0.2, 0.1, -w), V(0.2, 0.1, w), V(-0.2, 0.1, w)]
        pts_t = [V(-0.14, 3.65, -w), V(0.14, 3.65, -w), V(0.14, 3.65, w), V(-0.14, 3.65, w)]
        for i in range(4):
            q = [pts_b[i], pts_b[(i + 1) % 4], pts_t[(i + 1) % 4], pts_t[i]]
            c = sum(q, Vector()) / 4
            a.face(q if Acc.normal(q).dot(V(c.x, 0, c.z)) > 0 else q[::-1], "concrete")
        a.face([V(-0.14, 3.65, w), V(0.14, 3.65, w), V(0.08, 3.8, w), V(-0.08, 3.8, w)], "concrete")
        a.face([V(0.14, 3.65, -w), V(-0.14, 3.65, -w), V(-0.08, 3.8, -w), V(0.08, 3.8, -w)], "concrete")
        for sx in (-1, 1):
            q = [V(sx * 0.14, 3.65, -w), V(sx * 0.14, 3.65, w), V(sx * 0.08, 3.8, w), V(sx * 0.08, 3.8, -w)]
            a.face(q if Acc.normal(q).x * sx > 0 else q[::-1], "concrete")
        a.face([V(-0.08, 3.8, w), V(0.08, 3.8, w), V(0.08, 3.8, -w), V(-0.08, 3.8, -w)], "concrete")
        box(a, V(0, 0.45, 0), (1.7, 0.5, 1.47), "concrete", skip=("bottom",), ao=0.85)
        beam(a, V(0, 3.8, -0.3), V(0, 3.95, -0.3), 0.05, "steel")  # lifting eyes
        beam(a, V(0, 3.8, 0.3), V(0, 3.95, 0.3), 0.05, "steel")
        if mark:
            for sx in (-1, 1):  # (a section number stencilled on both faces)
                u = V(0, 0, -1) * sx
                o = V(sx * 0.165, 2.45, 0.31 * sx)
                rect(a, o, u, V(0, 1, 0), 0.31, 0.5, "marks", cell=1, sub=(0.18, 0.82, 0, 1), tint=(0.15, 0.15, 0.15), off=0.012)
                rect(a, o + u * 0.31, u, V(0, 1, 0), 0.31, 0.5, "marks", cell=7, sub=(0.18, 0.82, 0, 1), tint=(0.15, 0.15, 0.15), off=0.012)
        out.append(a)
    return out


@model("bund_ring")
def bund_ring():
    """A tank's sandbag bund (base_meshes.gd fuel_tank's bag_ring: r + 4, 1.4 m, open over the last 12% of the
    circle): radius 10, 1.4 m tall, scaled per tank (x / z by (r + 4) / 10)."""
    a = Acc("bund_ring")
    R, Hh, T = 10.0, 1.4, 0.5
    n = 36
    t1 = math.tau * 0.88
    arc = 0.0
    for i in range(n):
        a0, a1 = t1 * i / n, t1 * (i + 1) / n
        P = lambda t, r, y: V(math.cos(t) * r, y, math.sin(t) * r)
        ln = R * (a1 - a0)
        uo = [(arc / 1.8, 1.0), ((arc + ln) / 1.8, 1.0), ((arc + ln) / 1.8, 1.0 - Hh / 2.0), (arc / 1.8, 1.0 - Hh / 2.0)]
        q = [P(a1, R + T, 0), P(a0, R + T, 0), P(a0, R + T - 0.15, Hh), P(a1, R + T - 0.15, Hh)]
        a.face(q, "sandbag", uvs=[uo[1], uo[0], uo[3], uo[2]])
        q = [P(a0, R - T, 0), P(a1, R - T, 0), P(a1, R - T + 0.15, Hh), P(a0, R - T + 0.15, Hh)]
        a.face(q, "sandbag", uvs=uo)
        q = [P(a0, R - T + 0.15, Hh), P(a1, R - T + 0.15, Hh), P(a1, R + T - 0.15, Hh), P(a0, R + T - 0.15, Hh)]
        a.face(q if Acc.normal(q).y > 0 else q[::-1], "sandbag", uvax=(V(1, 0, 0), V(0, 0, 1)))
        arc += ln
    for t, sg in ((0.0, -1), (t1, 1)):
        P = lambda r, y: V(math.cos(t) * r, y, math.sin(t) * r)
        q = [P(R - T, 0), P(R + T, 0), P(R + T - 0.15, Hh), P(R - T + 0.15, Hh)]
        tang = V(-math.sin(t), 0, math.cos(t)) * sg
        a.face(q if Acc.normal(q).dot(tang) > 0 else q[::-1], "sandbag")
    return a


@model("scorch_mound")
def scorch_mound():
    """The depot's blasted ground under the wrecked farm (depot.gd: a frustum r 95 to 80, 0.55 m)."""
    a = Acc("scorch_mound")
    cyl(a, V(0, -0.3, 0), 95.0, 0.55, "charred", 18, r2=80.0, tint=(0.75, 0.72, 0.7), u_tiles=60)
    return a


@model("digits")
def digit_models():
    out = []
    for k in range(10):
        a = Acc("digit_%d" % k)
        rect(a, V(0, 0, 0), V(1, 0, 0), V(0, 1, 0), 0.62, 1.0, "marks", cell=k, sub=(0.18, 0.82, 0, 1))
        out.append(a)
    return out


# --- main -----------------------------------------------------------------------------------------------------------

def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    only = None
    render_dir = None
    if "only" in argv:
        only = set(argv[argv.index("only") + 1].split(","))
    if "render" in argv:
        render_dir = argv[argv.index("render") + 1]
    bpy.ops.wm.read_factory_settings(use_empty=True)
    objs = []
    report = []
    for name, fn in MODELS.items():
        if only and name not in only:
            continue
        res = fn()
        for acc in res if isinstance(res, list) else [res]:
            objs.append(acc.build())
            report.append((acc.name, acc.tris()))
    for n, t in report:
        print("KIT %-28s %6d tris" % (n, t))
    os.makedirs(os.path.dirname(BLEND), exist_ok=True)
    if not only:
        bpy.ops.wm.save_as_mainfile(filepath=BLEND)
        export(objs, GLB)
        print("KIT exported %d objects -> %s" % (len(objs), GLB))
    if render_dir:
        import base_kit_render
        base_kit_render.render(objs, render_dir)


main()
