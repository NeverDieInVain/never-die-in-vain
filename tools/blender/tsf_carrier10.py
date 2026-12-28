"""THE 10-LIFT TSF CARRIER (2026-11-05, the Developer: "id like a new TSF carrier keep the existing one, but that one isnt
enough slots ... (do 10)"; "TSFs are in the hold of the carrier standing, basically as you've got it now, just more slots";
"no need for those angled jump ramp things that come up, I mean 10 slots on the carrier, with 10 lifts").

The same ship as tools/blender/tsf_carrier.py (its hull, island, hull details, materials, textures and LOD are reused from
that module as is), with the flight deck, the hangar and the deck kit laid out for TEN lifts: two rows of five either side
of the centreline (port lifts 1-5 bow to stern, starboard 6-10), one TSF per lift, each lift's platform the launch pad
itself (the pad circle and its number painted on it). No separate pads and no blast deflectors. The hangar below has ten
standing slots, one under each lift (the platform down in its pit), each with a boarding gantry in front of it at the
machine's chest.

  blender -b --python tools/blender/tsf_carrier10.py                  build, save the .blend, export the .glb
  blender -b --python tools/blender/tsf_carrier10.py -- render <dir>  ...and workbench check renders into <dir>

Out: assets/naval/tsf_carrier10/src/tsf_carrier10.blend and assets/naval/tsf_carrier10/tsf_carrier10.glb (textures: the
original's, assets/naval/tsf_carrier/tex). The Godot side: scripts/carrier_ship.gd LAYOUTS["tsf_carrier10"] mirrors LX /
LZ / EH / the hangar / the gantries here.

THE NODES Godot drives: Ship, Hangar, Elevator_1..10, Radar_1, Beacon_<e>_<k> (two per lift), Ship_LOD. No Deflector_*.
"""
import math
import os
import random
import sys

import bpy
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import tsf_carrier as C  # noqa: E402  (its build code; nothing runs on import)
from tsf_carrier import (Acc, B, box, beam, cyl, decal, strip, crane, tractor, DECK_Y, DECK_T, HANGAR_Y, W, BOW_Z,  # noqa: E402
                         STERN_Z, BOW_HW, TAPER_Z, STERN_HW, STERN_CH_Z, ISLAND, L_FLOOD, L_AMBER, L_RED, L_GREEN, L_BLUE,
                         L_SODIUM, L_FLUO, L_GLASS)

OUT = os.path.join(C.ROOT, "assets", "naval", "tsf_carrier10")
BLEND = os.path.join(OUT, "src", "tsf_carrier10.blend")
GLB = os.path.join(OUT, "tsf_carrier10.glb")

# --- The layout (Godot metres) ---------------------------------------------------------------------------
EH = 12.0  # a shaft's half size (the TSF lift: as the original's)
LX = 16.5  # the rows' x (port -, starboard +): shafts 4.5 .. 28.5 out, a 9 m aisle down the middle
LZ = [-92.0, -46.0, 0.0, 46.0, 92.0]  # the rows' z, bow to stern (46 m apart: 22 m between the shafts)
LIFTS = [(-LX, z) for z in LZ] + [(LX, z) for z in LZ]  # lift 1..5 port bow to stern, 6..10 starboard
HX = 30.5  # the hangar's half width (inside the hull: checked in build())
HZ = (-108.0, 128.0)
PIT = 1.6
# The boarding gantry in front of each slot (fore of its shaft): its centre z offset, half width, depth, the walkway's height
G_DZ = -(EH + 2.6)
G_HW = 6.0
G_D = 3.0
G_TOP = 14.5  # (the walkway at the cockpit: a Type-89 standing 18 m, the hatch in the chest)


def holes_grid(x_outer):
    xs = [-x_outer, -LX - EH, -LX + EH, LX - EH, LX + EH, x_outer]
    return xs


def is_hole(i, j):
    return j % 2 == 1 and i in (1, 3)


def build_deck(acc):
    y1, y0 = DECK_Y, DECK_Y - DECK_T
    xs = holes_grid(W)
    zs = [TAPER_Z]
    for e in LZ:
        zs += [e - EH, e + EH]
    zs.append(STERN_CH_Z)

    def top(pts):
        acc.face([Vector((x, y1, z)) for x, z in pts], "deck")
        acc.face([Vector((x, y0, z)) for x, z in reversed(pts)], "deck")
    # The bow (one n-gon on the grid's corners) and the stern.
    top([(x, TAPER_Z) for x in xs] + [(BOW_HW, BOW_Z), (-BOW_HW, BOW_Z)])
    top([(-STERN_HW, STERN_Z), (STERN_HW, STERN_Z)] + [(x, STERN_CH_Z) for x in reversed(xs)])
    for j in range(len(zs) - 1):
        for i in range(len(xs) - 1):
            if is_hole(i, j):
                continue
            x0, x1, z0, z1 = xs[i], xs[i + 1], zs[j], zs[j + 1]
            top([(x0, z0), (x0, z1), (x1, z1), (x1, z0)])
    ol = C.deck_outline()
    for a, b in zip(ol, ol[1:] + ol[:1]):
        acc.face([Vector((a[0], y0, a[1])), Vector((b[0], y0, b[1])), Vector((b[0], y1, b[1])), Vector((a[0], y1, a[1]))][::-1], "hull")
    for lx, lz in LIFTS:  # the shaft linings
        c = [(lx - EH, lz - EH), (lx + EH, lz - EH), (lx + EH, lz + EH), (lx - EH, lz + EH)]
        for a, b in zip(c, c[1:] + c[:1]):
            acc.face([Vector((b[0], y0, b[1])), Vector((b[0], y1, b[1])), Vector((a[0], y1, a[1])), Vector((a[0], y0, a[1]))], "dark")
    # The island's sponson and its raked supports (as the original's).
    x0, x1, z0, z1 = ISLAND
    box(acc, ((x0 + x1) / 2 - 0.5, DECK_Y - 1.0, (z0 + z1) / 2), (x1 - x0 + 1.0, 2.0, z1 - z0), "deck", skip=("-x",))
    for k in range(5):
        zz = z0 + 3.0 + (z1 - z0 - 7.0) * k / 4
        xa, xb = C.hull_x(18.0, zz) - 0.6, C.hull_x(29.9, zz) - 0.6
        acc.face([Vector((xa, 18.0, zz)), Vector((x1 - 1.0, 30.0, zz)), Vector((xb, 30.0, zz))], "hull")
        acc.face([Vector((xa, 18.0, zz + 1.0)), Vector((xb, 30.0, zz + 1.0)), Vector((x1 - 1.0, 30.0, zz + 1.0))], "hull")
        acc.face([Vector((xa, 18.0, zz)), Vector((xa, 18.0, zz + 1.0)), Vector((x1 - 1.0, 30.0, zz + 1.0)), Vector((x1 - 1.0, 30.0, zz))], "hull")


def frame(acc, cx, cz, y, k=15, w=1.6, seg=3.2):
    o = EH + 0.8
    for a, b in (((cx - o, cz - o), (cx + o, cz - o)), ((cx + o, cz - o), (cx + o, cz + o)),
                 ((cx + o, cz + o), (cx - o, cz + o)), ((cx - o, cz + o), (cx - o, cz - o))):
        strip(acc, a, b, w, k, seg, y)


def build_markings(acc):
    y = DECK_Y
    for lx, lz in LIFTS:
        frame(acc, lx, lz, y + 0.012)  # the hazard frame round each shaft
    # The foul lines along the deck edges, the centreline the length of the deck (no shafts on it now), the lanes
    # across between the shafts' ends (where the deck crews cross).
    for sx in (-1, 1):
        strip(acc, (sx * (W - 4.5), TAPER_Z + 6.0), (sx * (W - 4.5), STERN_CH_Z - 2.0), 0.5, 16, 8.0, y + 0.01)
    strip(acc, (0.0, BOW_Z + 10.0), (0.0, STERN_CH_Z - 16.0), 0.45, 17, 4.0, y + 0.01)
    for a, b in zip(LZ[:-1], LZ[1:]):
        zc = (a + b) / 2
        for sx in (-1, 1):
            strip(acc, (sx * 3.0, zc), (sx * (W - 6.0), zc), 0.4, 17, 4.0, y + 0.01)
        decal(acc, (-LX, y, zc), (6.0, 6.0), 23, yaw=90.0, sub=(0, 1, 0.3, 0.7))  # CAUTION toward the port shafts
        decal(acc, (LX, y, zc), (6.0, 6.0), 23, yaw=-90.0, sub=(0, 1, 0.3, 0.7))
    decal(acc, (0.0, y, -160.0), (19.0, 19.0), 22, yaw=180.0)  # the deck number on the bow
    decal(acc, (0.0, y, 150.0), (16.0, 16.0), 19, yaw=0.0)  # "TSF" at the stern


def beacon_spots(lx, lz):
    """Two beacons a lift (diagonal corners: the inboard bow one and the outboard stern one): half the original's
    draw calls for twice the lifts."""
    o = EH + 1.6
    sx = 1.0 if lx > 0 else -1.0
    return [(lx - sx * o, lz - o), (lx + sx * o, lz + o)]


def build_deck_kit(acc):
    y = DECK_Y
    for sx in (-1, 1):
        for zz in range(-138, 174, 24):  # the light poles along both edges
            if sx > 0 and ISLAND[2] - 4 < zz < ISLAND[3] + 4:
                continue
            x = sx * (W - 0.6)
            cyl(acc, (x, y + 4.0, zz), 0.16, 8.0, "dark", seg=6)
            box(acc, (x - sx * 0.5, y + 8.0, zz), (1.4, 0.5, 0.8), "dark", roll=sx * 20.0)
            box(acc, (x - sx * 0.6, y + 7.75, zz), (1.0, 0.1, 0.6), "lights", roll=sx * 20.0, light=L_FLOOD)
        for zz in range(-140, 174, 12):  # the deck-edge lights
            box(acc, (sx * (W - 0.3), y + 0.12, zz), (0.4, 0.24, 0.4), "lights", light=L_BLUE)
    for lx, lz in LIFTS:
        for bx, bz in beacon_spots(lx, lz):  # the beacons' posts (the spinning reflectors are their own nodes)
            cyl(acc, (bx, y + 0.6, bz), 0.32, 1.2, "dark", seg=8)
            cyl(acc, (bx, y + 1.45, bz), 0.42, 0.5, "lights", seg=8, light=L_AMBER)
        # The refuel / umbilical arm outboard of each lift (folded).
        sx = 1.0 if lx > 0 else -1.0
        bx = sx * (W - 6.0)
        bz = lz - 6.5
        box(acc, (bx, y + 0.9, bz), (1.8, 1.8, 1.8), "dark")
        beam(acc, (bx, y + 1.6, bz), (bx, y + 5.6, bz + 1.2), 0.6, "grey")
        beam(acc, (bx, y + 5.6, bz + 1.2), (bx - sx * 4.0, y + 4.6, bz + 1.8), 0.5, "grey")
        cyl(acc, (bx - sx * 4.0, y + 3.6, bz + 1.8), 0.22, 2.0, "dark", seg=6)
        box(acc, (bx - sx * 4.0, y + 2.4, bz + 1.8), (0.6, 0.5, 0.6), "dark")
        box(acc, (bx, y + 1.9, bz - 0.95), (0.6, 0.6, 0.1), "lights", light=L_GREEN)
    # Deck tractors, parked clear of the shafts (in the gaps between them, outboard, and at the ends).
    for (tx, tz, yaw) in ((-22.0, -160.0, 90.0), (33.0, -128.0, 90.0), (35.5, -69.0, 0.0), (-35.5, -23.0, 0.0),
                          (-35.5, 23.0, 180.0), (35.5, 69.0, 15.0), (-34.0, 140.0, -20.0), (12.0, 162.0, 90.0)):
        tractor(acc, tx, y, tz, yaw)
    crane(acc, 36.0, y, 120.0)  # the mobile deck crane, aft
    for sx in (-1, 1):  # bollards and fire stations along the edges
        for zz in range(-130, 170, 40):
            box(acc, (sx * (W - 2.2), y + 0.5, zz + 6.0), (1.0, 1.0, 0.7), "dark")
            box(acc, (sx * (W - 2.2), y + 1.15, zz + 6.0), (0.5, 0.3, 0.5), "lights", light=L_RED)


def in_shaft_z(zz, pad=1.0):
    return any(abs(zz - e) < EH + pad for e in LZ)


def gantry(acc, lx, lz, num):
    """The boarding gantry in front of slot `num`'s lift (fore of the shaft): a tower of two bays, platforms at the
    knee, the hip and the cockpit, the cockpit walkway reaching to the shaft's edge, rails, a ladder, a lamp, the
    slot's number on a placard."""
    y0 = HANGAR_Y
    gz = lz + G_DZ
    for dx in (-G_HW, 0.0, G_HW):
        for dz in (-G_D / 2, G_D / 2):
            box(acc, (lx + dx, y0 + (G_TOP + 3.0) / 2, gz + dz), (0.35, G_TOP + 3.0, 0.35), "dark")
    for py in (y0 + 5.0, y0 + 10.0, y0 + G_TOP):
        box(acc, (lx, py, gz), (2 * G_HW + 0.6, 0.25, G_D + 0.4), "grey")
        box(acc, (lx, py + 1.0, gz - G_D / 2 - 0.15), (2 * G_HW, 0.08, 0.08), "lights", light=L_AMBER)  # the rail (yellow)
        for dx in (-G_HW - 0.25, G_HW + 0.25):
            box(acc, (lx + dx, py + 1.0, gz), (0.08, 0.08, G_D), "lights", light=L_AMBER)
    # The cockpit walkway out to the shaft's edge (it stops at the rails: the platform passes it), its rails.
    wz0, wz1 = gz + G_D / 2, lz - EH - 0.95
    box(acc, (lx, y0 + G_TOP, (wz0 + wz1) / 2), (3.0, 0.25, wz1 - wz0), "grey")
    for dx in (-1.45, 1.45):
        box(acc, (lx + dx, y0 + G_TOP + 1.0, (wz0 + wz1) / 2), (0.08, 0.08, wz1 - wz0), "lights", light=L_AMBER)
    sx = 1.0 if lx > 0 else -1.0
    box(acc, (lx + sx * (G_HW + 0.6), y0 + (G_TOP + 1.0) / 2, gz), (0.1, G_TOP + 1.0, 0.8), "dark")  # the ladder
    box(acc, (lx - sx * G_HW, y0 + G_TOP + 2.6, gz), (0.6, 0.5, 0.4), "lights", light=L_SODIUM)  # the lamp
    # The slot's number on placards facing the aisle (fore) and the machine (aft).
    for face in (-1, 1):
        zf = gz + face * (G_D / 2 + 0.2)
        h = 3.2
        pts = [Vector((lx - h / 2, y0 + 7.0, zf)), Vector((lx + h / 2, y0 + 7.0, zf)), Vector((lx + h / 2, y0 + 7.0 + h, zf)),
               Vector((lx - h / 2, y0 + 7.0 + h, zf))]
        uv = C.cell_uv(num - 1)
        uvs = [uv[3], uv[2], uv[1], uv[0]]
        if face < 0:  # (seen from the fore side: wound the other way, mirrored back)
            pts = [pts[1], pts[0], pts[3], pts[2]]
        acc.face(pts if face > 0 else pts, "marks", uvs)
        box(acc, (lx, y0 + 7.0 + h / 2, zf - face * 0.12), (h + 0.3, h + 0.3, 0.12), "dark")


def build_hangar(acc):
    y0, y1 = HANGAR_Y, DECK_Y - DECK_T - 0.05
    za, zb = HZ
    X = HX
    xs = holes_grid(X)
    zs = [za]
    for e in LZ:
        zs += [e - EH, e + EH]
    zs.append(zb)
    for j in range(len(zs) - 1):
        for i in range(len(xs) - 1):
            if is_hole(i, j):
                continue
            x0, x1, z0, z1 = xs[i], xs[i + 1], zs[j], zs[j + 1]
            acc.face([Vector((x0, y0, z0)), Vector((x0, y0, z1)), Vector((x1, y0, z1)), Vector((x1, y0, z0))], "hfloor")
            acc.face([Vector((x0, y1, z0)), Vector((x1, y1, z0)), Vector((x1, y1, z1)), Vector((x0, y1, z1))], "dark")
    for n, (lx, e) in enumerate(LIFTS):
        c = [(lx - EH, e - EH), (lx + EH, e - EH), (lx + EH, e + EH), (lx - EH, e + EH)]
        for a, b in zip(c, c[1:] + c[:1]):  # the pit's walls and floor
            acc.face([Vector((b[0], y0 - PIT, b[1])), Vector((b[0], y0, b[1])), Vector((a[0], y0, a[1])), Vector((a[0], y0 - PIT, a[1]))], "dark")
        acc.face([Vector((lx - EH, y0 - PIT, e - EH)), Vector((lx - EH, y0 - PIT, e + EH)), Vector((lx + EH, y0 - PIT, e + EH)),
                  Vector((lx + EH, y0 - PIT, e - EH))], "dark")
        for sx in (-1, 1):  # the shaft's guide rails at its corners, floor to ceiling
            for sz in (-1, 1):
                box(acc, (lx + sx * (EH + 0.45), (y0 + y1) / 2, e + sz * (EH + 0.45)), (0.9, y1 - y0, 0.9), "dark")
                box(acc, (lx + sx * (EH + 0.25), (y0 + y1) / 2, e + sz * (EH - 1.4)), (0.5, y1 - y0, 0.4), "grey")
        frame(acc, lx, e, y0 + 0.01)
        gantry(acc, lx, e, n + 1)
    # The walls (inward facing) and the end bulkheads.
    acc.face([Vector((-X, y0, za)), Vector((-X, y1, za)), Vector((-X, y1, zb)), Vector((-X, y0, zb))], "hwall")
    acc.face([Vector((X, y0, za)), Vector((X, y0, zb)), Vector((X, y1, zb)), Vector((X, y1, za))], "hwall")
    acc.face([Vector((-X, y0, za)), Vector((X, y0, za)), Vector((X, y1, za)), Vector((-X, y1, za))], "hwall")
    acc.face([Vector((-X, y0, zb)), Vector((-X, y1, zb)), Vector((X, y1, zb)), Vector((X, y0, zb))], "hwall")
    # The wall frames (only between the shafts: the shafts come right out to the walls' foot), the ceiling's girders.
    for zz in range(int(za) + 6, int(zb), 8):
        if not in_shaft_z(zz, 1.4):
            for sx in (-1, 1):
                box(acc, (sx * (X - 0.5), (y0 + y1) / 2, zz), (1.0, y1 - y0, 1.0), "grey", skip=("+x" if sx > 0 else "-x",))
            box(acc, (0, y1 - 0.9, zz), (2 * X, 1.8, 0.8), "grey", skip=("top",))
    # The centre aisle's overhead crane rail (down the middle, between the rows: clear of every shaft) and its hangers.
    box(acc, (0.0, y1 - 2.4, (za + zb) / 2), (1.4, 1.2, zb - za), "dark", skip=("-z", "+z"))
    for zz in range(int(za) + 6, int(zb), 16):
        box(acc, (0.0, y1 - 1.0, zz), (0.4, 1.8, 0.4), "dark")
    for k, zz in enumerate((-69.0, 23.0, 115.0)):  # its trolleys and hoists, parked along it
        box(acc, (0.0, y1 - 3.6, zz), (2.6, 1.2, 3.2), "dark")
        box(acc, (0.0, y1 - 4.9, zz), (0.15, 1.4, 0.15), "dark")  # (hoisted up: clear of a machine walking the aisle)
        box(acc, (0.0, y1 - 5.8, zz), (1.2, 0.7, 1.2), "grey")
        box(acc, (1.4, y1 - 3.6, zz), (0.2, 0.4, 2.0), "lights", light=L_AMBER)
    # The lights: fluorescent strips on the ceiling (the aisle and between the shafts), sodium lamps on the walls.
    for zz in range(int(za) + 6, int(zb), 10):
        box(acc, (0.0 + 2.2, y1 - 1.9, zz), (0.5, 0.2, 4.0), "lights", light=L_FLUO)
        if not in_shaft_z(zz, 2.5):
            for sx in (-1, 1):
                box(acc, (sx * LX, y1 - 1.9, zz), (0.5, 0.2, 4.0), "lights", light=L_FLUO)
    for zz in range(int(za) + 14, int(zb), 16):
        if in_shaft_z(zz, 1.2):
            continue
        for sx in (-1, 1):
            box(acc, (sx * (X - 1.2), 23.0, zz), (0.8, 0.6, 1.2), "dark")
            box(acc, (sx * (X - 1.4), 22.6, zz), (0.6, 0.15, 1.0), "lights", light=L_SODIUM)
    # Kit along the walls, between the shafts and aft (narrow: the shafts come to within 2 m of the walls).
    r = random.Random(18)
    for zz in range(int(za) + 3, int(zb) - 3, 5):
        if in_shaft_z(zz, 2.0) or any(abs(zz - (e + G_DZ)) < 3.5 for e in LZ):
            continue
        for sx in (-1, 1):
            if r.random() < 0.6:
                w, h, d = r.uniform(1.0, 1.6), r.uniform(1.2, 3.0), r.uniform(2, 4)
                box(acc, (sx * (X - 0.3 - w / 2), y0 + h / 2, zz + r.uniform(-0.6, 0.6)), (w, h, d), r.choice(["dark", "grey"]))
            else:
                cyl(acc, (sx * (X - 1.1), y0 + 1.0, zz), 1.0, 0.8, "dark", seg=8, axis="x")
    # The aft end, past the last shafts: the armour store (spare plates on stands) and crates.
    for k in range(6):
        x = -24.0 + k * 9.6
        box(acc, (x, y0 + 3.0, zb - 6.0), (3.6, 6.0, 0.4), "grey", pitch=-10.0)
        box(acc, (x, y0 + 0.3, zb - 5.4), (3.0, 0.6, 2.2), "dark")
    for k in range(4):
        box(acc, (-12.0 + k * 8.0, y0 + 1.0, zb - 15.0 + (k % 2) * 2.0), (3.0, 2.0, 3.0), r.choice(["dark", "grey"]))


def build_elevator(i):
    """Lift i's platform: the deck's own plate (flush with the deck up top), its hazard frame and the launch pad's circle
    and number (pad 01..10: the lift IS the pad now), the girders, the ram, the locking dogs."""
    acc = Acc("Elevator_%d" % (i + 1))
    e = EH - 0.2
    t = 1.6
    acc.face([Vector((-e, 0, -e)), Vector((-e, 0, e)), Vector((e, 0, e)), Vector((e, 0, -e))], "deck")
    for a, b in (((-e + 0.8, -e + 0.8), (e - 0.8, -e + 0.8)), ((e - 0.8, -e + 0.8), (e - 0.8, e - 0.8)),
                 ((e - 0.8, e - 0.8), (-e + 0.8, e - 0.8)), ((-e + 0.8, e - 0.8), (-e + 0.8, -e + 0.8))):
        strip(acc, a, b, 1.4, 15, 2.8, 0.012)
    decal(acc, (0.0, 0.0, 0.0), (17.0, 17.0), i, yaw=180.0)  # the pad circle and its number
    box(acc, (0, -t / 2, 0), (2 * e, t, 2 * e), "dark", skip=("top",))
    for k in (-1, 1):
        box(acc, (k * 6.0, -t - 0.7, 0), (1.2, 1.4, 2 * e - 1.0), "dark")
        box(acc, (0, -t - 0.7, k * 6.0), (2 * e - 1.0, 1.4, 1.2), "dark")
    for sx in (-1, 1):
        for sz in (-1, 0, 1):
            box(acc, (sx * (e + 0.12), -0.6, sz * 7.0), (0.24, 0.8, 1.6), "grey")
            box(acc, (sz * 7.0, -0.6, sx * (e + 0.12)), (1.6, 0.8, 0.24), "grey")
    return acc


RAM_TOP = -3.0  # the ram's top under the platform's top (under its girders)
RAM_LEN = DECK_Y + RAM_TOP - (HANGAR_Y - PIT)  # its full length with the platform up: down to the pit's floor


def build_ram(i):
    """Lift i's ram (Ram_<i>, a child of its Elevator_<i>; origin at its top): a telescoping column the full length
    from the platform up at the deck down to the pit's floor. Godot scales it to the platform's height
    (carrier_ship.gd _place_elevator), so it never pokes out of the hull's bottom with the platform down (the original's
    fixed ram did, under the water)."""
    acc = Acc("Ram_%d" % (i + 1))
    L = RAM_LEN
    cyl(acc, (0, -L * 0.18, 0), 2.2, L * 0.36, "grey", seg=10)
    cyl(acc, (0, -L * 0.36 - L * 0.2, 0), 1.75, L * 0.4, "grey", seg=10)
    cyl(acc, (0, -L * 0.76 - L * 0.12, 0), 1.35, L * 0.24, "grey", seg=10)
    return acc


def check_fit():
    """The hangar inside the hull: its walls at HX all along HZ, at the floor and up to the deck."""
    worst = 99.0
    for zz in range(int(HZ[0]), int(HZ[1]) + 1, 2):
        for yy in (HANGAR_Y, 12.0, 18.0, 24.0, 29.9):
            worst = min(worst, C.hull_x(yy, zz) - HX)
    print("HANGAR FIT: the hull's side clears the hangar wall by %.2f m at the closest" % worst)
    if worst < 0.2:
        raise SystemExit("the hangar pokes through the hull (%.2f m)" % worst)


def build():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    check_fit()
    ship = Acc("Ship")
    C.build_hull(ship)
    build_deck(ship)
    build_markings(ship)
    isl = Acc("island")
    C.build_island(isl)
    ship.merge(isl, C.island_xf)
    C.build_hull_details(ship)
    build_deck_kit(ship)
    hangar = Acc("Hangar")
    build_hangar(hangar)
    obs = [ship.build(), hangar.build()]
    counts = {"Ship": ship.tris(), "Hangar": hangar.tris()}
    for i, (lx, lz) in enumerate(LIFTS):
        a = build_elevator(i)
        ob = a.build()
        ob.location = B((lx, DECK_Y, lz))
        obs.append(ob)
        counts["Elevator"] = a.tris()
        ra = build_ram(i)
        rob = ra.build()
        rob.parent = ob
        rob.location = B((0.0, RAM_TOP, 0.0))  # (in its platform's frame)
        obs.append(rob)
        counts["Ram"] = ra.tris()
    r = C.build_radar()
    ob = r.build()
    ob.location = B(C.radar_pos())
    obs.append(ob)
    counts["Radar_1"] = r.tris()
    bc = C.build_beacon()
    bob = bc.build()
    counts["Beacon"] = bc.tris()
    first = True
    nb = 0
    for ei, (lx, lz) in enumerate(LIFTS):
        for k, (bx, bz) in enumerate(beacon_spots(lx, lz)):
            ob = bob if first else bpy.data.objects.new("Beacon_%d_%d" % (ei + 1, k + 1), bob.data)
            if first:
                ob.name = "Beacon_1_1"
                first = False
            else:
                bpy.context.scene.collection.objects.link(ob)
            ob.location = B((bx, DECK_Y + 1.5, bz))
            obs.append(ob)
            nb += 1
    lod = C.build_lod()
    obs.append(lod.build())
    counts["Ship_LOD"] = lod.tris()
    total = counts["Ship"] + counts["Hangar"] + len(LIFTS) * (counts["Elevator"] + counts["Ram"]) + counts["Radar_1"] + nb * counts["Beacon"]
    print("TRIS", counts, "total (near):", total)
    os.makedirs(os.path.dirname(BLEND), exist_ok=True)
    gdi = os.path.join(OUT, "src", ".gdignore")
    if not os.path.exists(gdi):
        open(gdi, "w").close()
    bpy.ops.wm.save_as_mainfile(filepath=BLEND)
    bpy.ops.object.select_all(action="DESELECT")
    for ob in obs:
        ob.select_set(True)
    bpy.ops.export_scene.gltf(filepath=GLB, export_format="GLB", use_selection=True, export_apply=True,
                              export_yup=True, export_texcoords=True, export_normals=True, export_materials="EXPORT")
    print("wrote", GLB)
    return obs


# --- Check renders -------------------------------------------------------------------------------------------
def stand_in(name, at, yaw=0.0):
    """A plain grey TSF-sized stand-in (18 m, a Type-89's proportions roughly) for the renders only: never exported."""
    a = Acc(name)
    x, y, z = at
    for sx in (-1, 1):  # legs, the jump units' bulk on the hips, the torso, the shoulder blocks, the head
        box(a, (x + sx * 1.5, y + 4.5, z), (1.6, 9.0, 2.0), "grey")
        box(a, (x + sx * 1.6, y + 0.4, z - 0.6), (2.0, 0.8, 3.6), "dark")
        box(a, (x + sx * 2.8, y + 10.5, z + 1.6), (1.6, 3.0, 3.2), "dark")
        box(a, (x + sx * 3.6, y + 14.6, z), (2.2, 2.4, 2.8), "grey")
        box(a, (x + sx * 4.0, y + 10.8, z - 0.2), (1.2, 5.0, 1.4), "grey")
    box(a, (x, y + 10.0, z), (3.6, 3.0, 2.6), "dark")
    box(a, (x, y + 14.0, z - 0.3), (5.0, 5.0, 3.6), "grey")
    box(a, (x, y + 17.3, z - 0.4), (1.4, 1.6, 1.8), "dark")
    return a.build()


def render(out_dir):
    os.makedirs(out_dir, exist_ok=True)
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_WORKBENCH"
    sc.display.shading.light = "STUDIO"
    sc.display.shading.color_type = "TEXTURE"
    sc.render.resolution_x, sc.render.resolution_y = 1600, 900
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    sc.collection.objects.link(cam)
    sc.camera = cam
    cam.data.clip_end = 5000
    elev = {ob.name: ob for ob in sc.objects if ob.name.startswith("Elevator_")}
    stands = []

    def lifts(k, with_tsf):
        for ob in stands:
            bpy.data.objects.remove(ob, do_unlink=True)
        stands.clear()
        for i, (lx, lz) in enumerate(LIFTS):
            y = HANGAR_Y + (DECK_Y - HANGAR_Y) * k
            elev["Elevator_%d" % (i + 1)].location = B((lx, y, lz))
            ram = bpy.data.objects["Ram_%d" % (i + 1)]
            ram.scale = (1.0, 1.0, max((y + RAM_TOP - (HANGAR_Y - PIT)) / RAM_LEN, 0.01))  # (Blender z: Godot y)
            if with_tsf:
                stands.append(stand_in("TSF_%d" % i, (lx, y, lz)))

    def shot(name, pos, look, ortho=0.0, lens=35, hide=(), portrait=False):
        sc.render.resolution_x, sc.render.resolution_y = (700, 1600) if portrait else (1600, 900)
        lod = name.endswith("lod")
        for ob in sc.objects:
            if ob.type == "MESH":
                ob.hide_render = ((ob.name != "Ship_LOD") if lod else (ob.name == "Ship_LOD")) or ob.name in hide
        cam.location = B(pos)
        d = B(look) - B(pos)
        cam.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()
        cam.data.type = "ORTHO" if ortho else "PERSP"
        cam.data.ortho_scale = ortho or 1
        cam.data.lens = lens
        sc.render.filepath = os.path.join(out_dir, name + ".png")
        bpy.ops.render.render(write_still=True)

    lifts(1.0, False)
    shot("top", (0, 600, 0.01), (0, 0, 0), 400, portrait=True)
    shot("side", (-600, 15, 0), (0, 15, 0), 400)
    shot("starboard_side", (600, 15, 0), (0, 15, 0), 400)
    lifts(1.0, True)
    shot("quarter_lifts_up", (-200, 120, -230), (0, 30, 0))
    shot("deck_level", (-38, 44, -150), (0, 38, -20), lens=24)
    lifts(0.0, True)
    shot("quarter_lifts_down", (-200, 120, -230), (0, 20, 0))
    # The hangar from inside: the deck, the hull and the island hidden, the lifts down with their machines.
    shot("hangar", (0.0, 22.0, -104.0), (0.0, 10.0, 40.0), lens=18, hide=("Ship",))
    shot("hangar_port_row", (-2.0, 20.0, -20.0), (-22.0, 12.0, 30.0), lens=20, hide=("Ship",))
    shot("hangar_top", (0, 300, 0.01), (0, 0, 0), 280, hide=("Ship",), portrait=True)
    shot("hangar_from_aft", (0.0, 25.0, 126.0), (0.0, 8.0, -40.0), lens=16, hide=("Ship",))
    shot("side_lifts_down", (-600, 15, 0), (0, 15, 0), 400)
    shot("lod", (-310, 165, -310), (0, 20, 0))


if __name__ == "__main__":
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    build()
    if argv and argv[0] == "render":
        render(argv[1])
