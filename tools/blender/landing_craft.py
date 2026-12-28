"""The LANDING CRAFT (OPERATION: BEACHHEAD, the Developer 2026-11-03: "do the rest of the jobs like a landing craft vehicle"):
a 1990s Japanese utility landing craft (an LCU of the JMSDF's kind, Yusotei-style): a flat-bottomed, slab-sided hull of
46 m with a blunt beaching bow, an open well deck between two high wing walls for three or four tanks / IFVs, the
bow ramp that lowers onto the beach (its own node, hinged at its bottom edge), a deckhouse aft with the wheelhouse on
top, a short mast with the radar and lights, twin exhausts, the stern kedge-anchor winch; grey naval paint, a non-skid
deck, red antifouling under a black boot top, the hull number 2103 in white on both bows. PS2-era low poly with vertex
colours (about 1,500 triangles), a far silhouette LOD (under 100).

  blender -b --python tools/blender/landing_craft.py   -> assets/naval/landing_craft/landing_craft.glb (+ src/landing_craft.blend)
  blender -b --python tools/blender/landing_craft.py -- --render <dir>   (also a workbench turnaround, ramp up and down)

FRAME: Godot's (x starboard, y up, -z the bow), metres, the origin on the WATERLINE amidships. The hull from z -23 (the
bow) to +23 (the transom), 11.4 m beam; the keel 1.3 m under (the forefoot rising to 0.3 under at the bow, for
beaching); the WELL DECK's floor at y 0.45 from z -23 to +9 between the wing walls (x +-3.9, their tops at 3.0).
Nodes: Craft (the hull, near), Craft_LOD (the silhouette, far), Ramp (origin ON THE HINGE at (0, 0.45, -22.8); raised it
stands up along +y, 3.4 m, its outer face toward -z: rotate it about +x by -(90 + d) degrees to lay it d below level).
scripts/landing_craft.gd reads these numbers (LandingCraft.WELL_Y, BOW_Z, RAMP_*): keep them in step."""
import math
import os
import sys

import bpy
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import lowpoly_lib as L  # noqa: E402

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
OUT = os.path.join(ROOT, "assets", "naval", "landing_craft")
GLB = os.path.join(OUT, "landing_craft.glb")
BLEND = os.path.join(OUT, "src", "landing_craft.blend")

C = lambda r, g, b: L.srgb((r, g, b))
GREY = C(0.47, 0.5, 0.53)  # JMSDF haze grey
GREY_D = C(0.38, 0.41, 0.44)  # (shaded / inner faces)
GREY_L = C(0.56, 0.59, 0.62)
DECK = C(0.24, 0.26, 0.27)  # the non-skid deck
DECK_L = C(0.31, 0.33, 0.34)
RED = C(0.38, 0.11, 0.09)  # antifouling
BOOT = C(0.06, 0.065, 0.07)
GLASS = C(0.05, 0.07, 0.09)
BLACK = C(0.04, 0.04, 0.045)
WHITE = C(0.88, 0.88, 0.85)
STEEL = C(0.3, 0.31, 0.32)
RUST = C(0.3, 0.2, 0.14)
YELLOW = C(0.86, 0.68, 0.14)

BOW_Z, STERN_Z = -23.0, 23.0
HB = 5.7  # half beam at the sheer
WELL_HW = 3.9  # the well deck's half width (inside the wing walls)
WELL_Y = 0.45  # its floor
WELL_AFT = 9.0  # its after bulkhead
SHEER = 3.0  # the wing walls' / main deck's top
RAMP_HW = 3.75
RAMP_L = 3.4
RAMP_T = 0.35
HINGE = (0.0, WELL_Y, BOW_Z + 0.2)
NUMBER = "2103"


def V(x, y, z):
    return Vector((x, y, z))


def F(m, pts, col, out):
    """A face wound so its normal points along `out`."""
    pts = [Vector(p) for p in pts]
    if L.newell(pts).dot(Vector(out)) < 0:
        pts = list(reversed(pts))
    m.face(pts, col=col)


def box(m, c, s, col, skip=("bottom",)):
    L.box(m, c, s, col=col, skip=skip)


def cyl(m, a, b, r, n, col, caps=True):
    L.cyl(m, a, b, r, n, col=col, cap_a=caps, cap_b=caps)


def keel_y(z):
    """The bottom's depth along the hull: flat, the forefoot rising to the bow, a slight rise to the transom."""
    if z < -14.0:
        return -1.3 + 1.0 * ((-14.0 - z) / 9.0) ** 1.3
    if z > 18.0:
        return -1.3 + 0.3 * (z - 18.0) / 5.0
    return -1.3


# Stations bow to stern for the sides' bands
ZS = [BOW_Z, -20.5, -17.5, -14.0, -6.0, 4.0, 12.0, 18.0, STERN_Z]


def hull(m):
    """The sides in bands (antifouling, boot top, grey to the sheer), the bottom, the transom, the bow plate under
    the ramp, the wing walls (outer sides are the hull's; inner faces, tops, their bow ends), the well deck, the
    after bulkhead and the main deck aft."""
    for a, b in zip(ZS, ZS[1:]):
        ka, kb = keel_y(a), keel_y(b)
        for sd in (-1.0, 1.0):
            chine = HB - 0.45
            # bottom to the chine, the chine to the waterline, the boot top, grey up to the sheer
            F(m, [V(0, ka, a), V(0, kb, b), V(sd * chine, kb + 0.12, b), V(sd * chine, ka + 0.12, a)], RED, (0, -1, 0))
            F(m, [V(sd * chine, ka + 0.12, a), V(sd * chine, kb + 0.12, b), V(sd * (HB - 0.08), 0.0, b), V(sd * (HB - 0.08), 0.0, a)], RED, (sd, -0.3, 0))
            F(m, [V(sd * (HB - 0.08), 0.0, a), V(sd * (HB - 0.08), 0.0, b), V(sd * (HB - 0.05), 0.4, b), V(sd * (HB - 0.05), 0.4, a)], BOOT, (sd, 0, 0))
            F(m, [V(sd * (HB - 0.05), 0.4, a), V(sd * (HB - 0.05), 0.4, b), V(sd * HB, SHEER, b), V(sd * HB, SHEER, a)], GREY, (sd, 0, 0))
            # the rubbing strake along the sheer
            if a >= -21.0:
                box(m, (sd * (HB + 0.1), SHEER - 0.5, (a + b) / 2), (0.2, 0.25, b - a), GREY_D, skip=())
    # the transom
    kt = keel_y(STERN_Z)
    for sd in (-1.0, 1.0):
        F(m, [V(0, kt, STERN_Z), V(sd * (HB - 0.45), kt + 0.12, STERN_Z), V(sd * (HB - 0.08), 0.0, STERN_Z), V(0, 0.0, STERN_Z)], RED, (0, 0, 1))
    F(m, [V(-HB + 0.08, 0.0, STERN_Z), V(HB - 0.08, 0.0, STERN_Z), V(HB - 0.05, 0.4, STERN_Z), V(-HB + 0.05, 0.4, STERN_Z)], BOOT, (0, 0, 1))
    F(m, [V(-HB + 0.05, 0.4, STERN_Z), V(HB - 0.05, 0.4, STERN_Z), V(HB, SHEER, STERN_Z), V(-HB, SHEER, STERN_Z)], GREY, (0, 0, 1))
    # the bow: the plate under the ramp's hinge (the forefoot to the well deck) and the wing walls' bow ends
    kb = keel_y(BOW_Z)
    for sd in (-1.0, 1.0):
        F(m, [V(0, kb, BOW_Z), V(sd * (HB - 0.45), kb + 0.12, BOW_Z), V(sd * (HB - 0.08), 0.0, BOW_Z), V(0, 0.0, BOW_Z)], RED, (0, 0, -1))
        F(m, [V(sd * WELL_HW, 0.0, BOW_Z), V(sd * (HB - 0.08), 0.0, BOW_Z), V(sd * HB, SHEER, BOW_Z), V(sd * WELL_HW, SHEER, BOW_Z)], GREY_D, (0, 0, -1))
        F(m, [V(sd * (HB - 0.08), 0.0, BOW_Z), V(sd * WELL_HW, 0.0, BOW_Z), V(sd * WELL_HW, -0.01, BOW_Z), V(sd * (HB - 0.08), -0.01, BOW_Z)], BOOT, (0, 0, -1))
    F(m, [V(-WELL_HW, 0.0, BOW_Z), V(WELL_HW, 0.0, BOW_Z), V(WELL_HW, WELL_Y, BOW_Z), V(-WELL_HW, WELL_Y, BOW_Z)], BOOT, (0, 0, -1))
    # the well deck's floor with its tie-down tracks
    F(m, [V(-WELL_HW, WELL_Y, BOW_Z), V(WELL_HW, WELL_Y, BOW_Z), V(WELL_HW, WELL_Y, WELL_AFT), V(-WELL_HW, WELL_Y, WELL_AFT)], DECK, (0, 1, 0))
    for x in (-2.6, -0.9, 0.9, 2.6):
        box(m, (x, WELL_Y + 0.02, (BOW_Z + WELL_AFT) / 2 + 0.5), (0.18, 0.04, WELL_AFT - BOW_Z - 2.0), DECK_L, skip=("bottom", "+z", "-z"))
    # the wing walls: inner faces, tops; frames (stiffeners) along the inside
    for sd in (-1.0, 1.0):
        F(m, [V(sd * WELL_HW, WELL_Y, BOW_Z), V(sd * WELL_HW, WELL_Y, WELL_AFT), V(sd * WELL_HW, SHEER, WELL_AFT), V(sd * WELL_HW, SHEER, BOW_Z)], GREY_D, (-sd, 0, 0))
        F(m, [V(sd * WELL_HW, SHEER, BOW_Z), V(sd * WELL_HW, SHEER, WELL_AFT), V(sd * HB, SHEER, WELL_AFT), V(sd * HB, SHEER, BOW_Z)], DECK_L, (0, 1, 0))
        for k in range(7):
            z = BOW_Z + 3.5 + k * 4.3
            box(m, (sd * (WELL_HW - 0.1), (WELL_Y + SHEER) / 2, z), (0.2, SHEER - WELL_Y, 0.25), GREY, skip=("bottom", "top", sd and ("+x" if sd > 0 else "-x")))
        # the wing walls' guard rail (stanchions and two rails), bollards fore and aft
        for k in range(9):
            z = BOW_Z + 1.0 + k * 3.9
            cyl(m, V(sd * (HB - 0.25), SHEER, z), V(sd * (HB - 0.25), SHEER + 1.0, z), 0.04, 3, GREY_L, caps=False)
        for y in (SHEER + 0.5, SHEER + 1.0):
            L.cyl(m, V(sd * (HB - 0.25), y, BOW_Z + 1.0), V(sd * (HB - 0.25), y, WELL_AFT + 12.0), 0.035, 3, col=GREY_L, cap_a=False, cap_b=False)
        for z in (BOW_Z + 1.6, WELL_AFT - 1.5):
            for dz in (-0.35, 0.35):
                cyl(m, V(sd * 4.8, SHEER, z + dz), V(sd * 4.8, SHEER + 0.55, z + dz), 0.16, 6, BLACK)
        # the ramp's winch housings and the wire sheaves at the bow ends of the walls
        box(m, (sd * 4.8, SHEER + 0.55, BOW_Z + 0.8), (1.1, 1.1, 1.4), GREY)
        cyl(m, V(sd * 4.2, SHEER + 0.8, BOW_Z + 0.4), V(sd * 4.5, SHEER + 0.8, BOW_Z + 0.4), 0.35, 8, BLACK)
    # the after bulkhead (with its watertight door) and the main deck aft
    F(m, [V(-WELL_HW, WELL_Y, WELL_AFT), V(WELL_HW, WELL_Y, WELL_AFT), V(WELL_HW, SHEER, WELL_AFT), V(-WELL_HW, SHEER, WELL_AFT)], GREY_D, (0, 0, -1))
    box(m, (2.2, WELL_Y + 1.0, WELL_AFT - 0.04), (0.9, 1.9, 0.08), GREY, skip=("bottom", "+z"))
    F(m, [V(-HB, SHEER, WELL_AFT), V(HB, SHEER, WELL_AFT), V(HB, SHEER, STERN_Z), V(-HB, SHEER, STERN_Z)], DECK_L, (0, 1, 0))
    # the stern's kedge anchor (winch drum, the anchor on its rack), the ensign staff
    cyl(m, V(-1.3, SHEER + 0.7, 20.8), V(1.3, SHEER + 0.7, 20.8), 0.55, 8, STEEL)
    box(m, (0, SHEER + 0.35, 20.8), (3.2, 0.7, 1.6), GREY)
    box(m, (0, SHEER - 0.6, STERN_Z + 0.25), (2.0, 1.4, 0.5), RUST, skip=())  # the kedge anchor in its pocket
    cyl(m, V(0, SHEER, 22.6), V(0, SHEER + 4.0, 22.8), 0.06, 4, STEEL)
    for sd in (-1.0, 1.0):
        L.cyl(m, V(sd * (HB - 0.25), SHEER + 1.0, WELL_AFT + 12.0), V(sd * 2.0, SHEER + 1.0, STERN_Z - 0.3), 0.035, 3, col=GREY_L, cap_a=False, cap_b=False)


def house(m):
    """The deckhouse aft and the wheelhouse on it, the bridge wings, the mast with its radar and lights, the exhausts,
    a life raft or two, vents."""
    y0 = SHEER
    # the deckhouse
    zf, zb, hw, h = 11.5, 21.0, 4.4, 2.5
    box(m, (0, y0 + h / 2, (zf + zb) / 2), (2 * hw, h, zb - zf), GREY)
    for sd in (-1.0, 1.0):
        for k in range(3):
            box(m, (sd * (hw + 0.02), y0 + 1.6, zf + 1.6 + k * 2.6), (0.05, 0.55, 0.55), GLASS, skip=())  # portholes
    box(m, (-2.6, y0 + 1.0, zf - 0.03), (0.9, 1.9, 0.06), GREY_D, skip=())  # a door
    # the wheelhouse: the front leaning forward, a window band round three sides
    y1 = y0 + h
    zf2, zb2, hw2, h2 = 12.2, 17.5, 3.2, 2.3
    L.hexa(m, [V(-hw2, y1, zf2), V(hw2, y1, zf2), V(-hw2, y1 + h2, zf2 - 0.5), V(hw2, y1 + h2, zf2 - 0.5),
               V(-hw2, y1, zb2), V(hw2, y1, zb2), V(-hw2, y1 + h2, zb2), V(hw2, y1 + h2, zb2)], col=GREY_L, skip=("bottom",),
           cols={"top": GREY_D})
    F(m, [V(hw2 - 0.3, y1 + 1.0, zf2 - 0.22), V(-hw2 + 0.3, y1 + 1.0, zf2 - 0.22), V(-hw2 + 0.3, y1 + 2.0, zf2 - 0.46),
          V(hw2 - 0.3, y1 + 2.0, zf2 - 0.46)], GLASS, (0, 0.25, -1))
    for sd in (-1.0, 1.0):
        box(m, (sd * (hw2 + 0.02), y1 + 1.5, zf2 + 1.6), (0.05, 0.9, 2.2), GLASS, skip=())
    box(m, (0, y1 + h2 + 0.08, (zf2 + zb2) / 2 - 0.3), (2 * hw2 + 0.5, 0.16, zb2 - zf2 + 0.6), GREY, skip=())  # the roof's lip
    # the bridge wings out to the sides, their dodgers
    box(m, (0, y1 + 0.1, zf2 + 1.2), (2 * HB - 0.4, 0.2, 2.0), GREY, skip=())
    for sd in (-1.0, 1.0):
        box(m, (sd * (HB - 0.7), y1 + 0.75, zf2 + 1.2), (1.0, 1.1, 2.0), GREY_L)
    # the mast on the wheelhouse: the pole, the yard, the radar scanner, the lights, a whip aerial
    ym = y1 + h2
    zm = 15.5
    cyl(m, V(0, ym, zm), V(0, ym + 5.0, zm), 0.15, 6, GREY_L)
    box(m, (0, ym + 3.4, zm), (3.6, 0.15, 0.25), GREY_L, skip=())
    box(m, (0, ym + 2.1, zm - 0.1), (0.9, 0.25, 0.9), GREY, skip=())  # the radar's platform
    box(m, (0, ym + 2.45, zm - 0.1), (2.8, 0.18, 0.3), BLACK, skip=())  # the scanner
    box(m, (0, ym + 5.05, zm), (0.25, 0.25, 0.25), YELLOW, skip=())  # the masthead light
    for sd in (-1.0, 1.0):
        box(m, (sd * 1.7, ym + 3.25, zm), (0.2, 0.2, 0.2), WHITE, skip=())
        L.cyl(m, V(sd * 2.6, ym, 16.8), V(sd * 2.9, ym + 4.0, 16.9), 0.03, 3, col=BLACK, cap_a=False, cap_b=False)  # aerials
    # the exhausts: two short stacks abaft the wheelhouse, black tops
    for sd in (-1.0, 1.0):
        cyl(m, V(sd * 2.3, y1, 19.4), V(sd * 2.3, y1 + 2.2, 19.6), 0.42, 8, GREY)
        cyl(m, V(sd * 2.3, y1 + 2.2, 19.6), V(sd * 2.3, y1 + 2.6, 19.65), 0.44, 8, BLACK)
    # life rafts in their canisters, vents
    for sd in (-1.0, 1.0):
        for k in range(2):
            cyl(m, V(sd * 3.4, y1 + 0.45, 18.2 + k * 1.1), V(sd * 4.2, y1 + 0.45, 18.2 + k * 1.1), 0.38, 6, WHITE)
        cyl(m, V(sd * 4.8, y0, 22.0), V(sd * 4.8, y0 + 0.9, 22.0), 0.25, 6, GREY_L)


# Seven segments: (x0, y0, x1, y1) in a 1 x 2 cell (y up)
SEG = {"a": (0, 2, 1, 2), "b": (1, 1, 1, 2), "c": (1, 0, 1, 1), "d": (0, 0, 1, 0), "e": (0, 0, 0, 1), "f": (0, 1, 0, 2), "g": (0, 1, 1, 1)}
DIGITS = {"0": "abcdef", "1": "bc", "2": "abged", "3": "abgcd", "4": "fgbc", "5": "afgcd", "6": "afgedc", "7": "abc", "8": "abcdefg", "9": "abcfgd"}


def hull_number(m):
    """The hull number in white on both bows (block figures, like the fleet's), on the wing walls' outer sides."""
    w, hgt, t = 0.56, 1.4, 0.15  # a figure's width, height, stroke
    gap = 0.38
    total = len(NUMBER) * w + (len(NUMBER) - 1) * gap
    for sd in (-1.0, 1.0):
        x = sd * (HB + 0.03)
        for i, ch in enumerate(NUMBER):
            # reading left to right as you face the side: on port (-x) that's bow (-z) to stern; starboard, stern to bow
            k = i if sd < 0 else len(NUMBER) - 1 - i
            z0 = -19.6 + k * (w + gap) - total / 2 + 1.0
            for s in DIGITS[ch]:
                x0, y0, x1, y1 = SEG[s]
                if sd > 0:
                    x0, x1 = 1 - x0, 1 - x1  # (mirrored: z runs the other way on starboard)
                za, zb = z0 + min(x0, x1) * w - t / 2, z0 + max(x0, x1) * w + t / 2
                ya, yb = 0.75 + min(y0, y1) * hgt / 2 - t / 2, 0.75 + max(y0, y1) * hgt / 2 + t / 2
                F(m, [V(x, ya, za), V(x, ya, zb), V(x, yb, zb), V(x, yb, za)], WHITE, (sd, 0, 0))


def ramp(m):
    """The bow ramp in its own frame (the hinge line on x at the origin): raised, it stands up along +y, its outer
    face toward -z. The inner face (the deck when it's down) has the cleats the tracks grip; the outer face is
    stiffened plate."""
    hw, l, t = RAMP_HW, RAMP_L, RAMP_T
    box(m, (0, l / 2, -t / 2), (2 * hw, l, t), GREY, skip=())
    F(m, [V(-hw + 0.02, 0.0, 0.005), V(hw - 0.02, 0.0, 0.005), V(hw - 0.02, l - 0.1, 0.005), V(-hw + 0.02, l - 0.1, 0.005)], DECK, (0, 0, 1))
    for k in range(6):  # the cleats across its inner face
        y = 0.4 + k * 0.52
        box(m, (0, y, 0.05), (2 * hw - 0.6, 0.1, 0.1), DECK_L, skip=("-z",))
    for x in (-hw + 0.3, -1.3, 1.3, hw - 0.3):  # the outer face's stiffeners
        box(m, (x, l / 2, -t - 0.08), (0.22, l - 0.2, 0.16), GREY_D, skip=("+z",))
    box(m, (0, l - 0.08, -t / 2), (2 * hw + 0.1, 0.16, t + 0.1), GREY_L, skip=())  # the lip
    for sd in (-1.0, 1.0):  # the wire eyes at its top corners
        box(m, (sd * (hw - 0.25), l - 0.25, -t - 0.2), (0.15, 0.35, 0.35), BLACK, skip=())


def lod(m):
    """The far silhouette: the hull's block with the well's notch, the house and wheelhouse, the mast."""
    k = -1.0
    # hull sides / transom / bow ends (no bottom)
    for sd in (-1.0, 1.0):
        F(m, [V(sd * HB, k, BOW_Z), V(sd * HB, k, STERN_Z), V(sd * HB, SHEER, STERN_Z), V(sd * HB, SHEER, BOW_Z)], GREY, (sd, 0, 0))
        F(m, [V(sd * WELL_HW, WELL_Y, BOW_Z), V(sd * WELL_HW, WELL_Y, WELL_AFT), V(sd * WELL_HW, SHEER, WELL_AFT), V(sd * WELL_HW, SHEER, BOW_Z)], GREY_D, (-sd, 0, 0))
        F(m, [V(sd * WELL_HW, SHEER, BOW_Z), V(sd * WELL_HW, SHEER, WELL_AFT), V(sd * HB, SHEER, WELL_AFT), V(sd * HB, SHEER, BOW_Z)], DECK_L, (0, 1, 0))
        F(m, [V(sd * WELL_HW, k, BOW_Z), V(sd * HB, k, BOW_Z), V(sd * HB, SHEER, BOW_Z), V(sd * WELL_HW, SHEER, BOW_Z)], GREY_D, (0, 0, -1))
    F(m, [V(-HB, k, STERN_Z), V(HB, k, STERN_Z), V(HB, SHEER, STERN_Z), V(-HB, SHEER, STERN_Z)], GREY, (0, 0, 1))
    F(m, [V(-WELL_HW, k, BOW_Z), V(WELL_HW, k, BOW_Z), V(WELL_HW, WELL_Y, BOW_Z), V(-WELL_HW, WELL_Y, BOW_Z)], BOOT, (0, 0, -1))
    F(m, [V(-WELL_HW, WELL_Y, BOW_Z), V(WELL_HW, WELL_Y, BOW_Z), V(WELL_HW, WELL_Y, WELL_AFT), V(-WELL_HW, WELL_Y, WELL_AFT)], DECK, (0, 1, 0))
    F(m, [V(-WELL_HW, WELL_Y, WELL_AFT), V(WELL_HW, WELL_Y, WELL_AFT), V(WELL_HW, SHEER, WELL_AFT), V(-WELL_HW, SHEER, WELL_AFT)], GREY_D, (0, 0, -1))
    F(m, [V(-HB, SHEER, WELL_AFT), V(HB, SHEER, WELL_AFT), V(HB, SHEER, STERN_Z), V(-HB, SHEER, STERN_Z)], DECK_L, (0, 1, 0))
    box(m, (0, SHEER + 1.25, 16.25), (8.8, 2.5, 9.5), GREY)
    box(m, (0, SHEER + 3.6, 14.85), (6.4, 2.3, 5.3), GREY_L)
    box(m, (0, SHEER + 6.5, 15.5), (0.3, 5.0, 0.3), GREY_L, skip=("bottom", "top"))


def build():
    L.reset_scene()
    hm = L.Model("Craft")
    hull(hm)
    house(hm)
    hull_number(hm)
    rm = L.Model("Ramp")
    ramp(rm)
    lm = L.Model("Craft_LOD")
    lod(lm)
    obs = []
    for mdl in (hm, rm, lm):
        ob = mdl.build(sharp_deg=40.0)
        print("%s: %d triangles" % (mdl.name, mdl.tris()))
        obs.append(ob)
    obs[1].location = L.B(HINGE)  # (the ramp's origin on its hinge)
    L.export(obs, GLB)
    os.makedirs(os.path.dirname(BLEND), exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=BLEND)
    print("wrote", GLB)
    return obs


def render(out_dir, obs):
    os.makedirs(out_dir, exist_ok=True)
    craft, rmp, lodob = obs
    lodob.hide_render = True
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_WORKBENCH"
    sc.display.shading.color_type = "VERTEX"
    sc.display.shading.light = "STUDIO"
    sc.display.shading.show_shadows = True
    sc.view_settings.view_transform = "Standard"
    sc.render.resolution_x, sc.render.resolution_y = 1600, 900
    sc.world = bpy.data.worlds.new("w") if sc.world is None else sc.world
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    sc.collection.objects.link(cam)
    sc.camera = cam
    cam.data.lens = 50
    # Blender frame: x starboard, y = -z (the bow toward +y), z up
    shots = (("01_q34_bow", (-48, 52, 24)), ("02_side", (85, 0, 8)), ("03_front", (0, 85, 10)), ("04_stern", (-40, -62, 22)),
             ("05_top", (0.1, 0, 95)))
    for down in (False, True):
        rmp.rotation_euler = (math.radians(-104.0) if down else 0.0, 0, 0)  # (Blender's x is Godot's x: same sign)
        for name, pos in shots:
            if down and name not in ("01_q34_bow", "02_side", "03_front"):
                continue
            cam.location = Vector(pos)
            d = Vector((0, 0, 1.5)) - cam.location
            cam.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()
            sc.render.filepath = os.path.join(out_dir, name + ("_ramp_down" if down else "") + ".png")
            bpy.ops.render.render(write_still=True)
    rmp.rotation_euler = (0, 0, 0)


if __name__ == "__main__":
    obs = build()
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    if "--render" in argv:
        render(argv[argv.index("--render") + 1], obs)
