"""The EVACUATION SHIP (trailer v14, the Developer 2026-10-25: "a better ship model" for REFUGEE EXTRACTION's ships at
Minato's quay, the ones the Heavy Laser-class goes for; it was scripts/evac.gd's SurfaceTool boxes). A 1990s Japanese
coastal passenger-cargo ferry of ~78 m (the kind requisitioned to lift civilians off the coast): a flared, sheered hull
with a raked bow and a bulb, a transom stern with a stern ramp; a raised forecastle with the windlass, bitts and hawse
pipes; two cargo hatches and a deck crane forward; a mast with its crosstree and lights; a four-deck white
superstructure aft with window bands, an enclosed wheelhouse with raked windows and bridge wings, the radar mast and
its scanner; the funnel with the company band and its cowl; lifeboats in gravity davits, liferaft canisters, vents,
rails. Low-poly with vertex colours (PS2-era: about 3,000 triangles), one mesh per livery: EvacShip_0 (dark grey hull,
yellow band), EvacShip_1 (maroon hull, blue band), EvacShip_2 (dark grey hull, white band), as the old builder's.

  blender -b --python tools/blender/evac_ship.py   -> assets/naval/evac_ship/evac_ship.glb (+ src/evac_ship.blend)
  blender -b --python tools/blender/evac_ship.py -- --render <dir>   (also front / side / 3/4 / top workbench renders)

FRAME (as the old mesh, so the game's hooks are unchanged): Godot's (x starboard, y up, -z the bow), metres, the origin
on the WATERLINE amidships; the hull from z -39 (the stem) to +36 (the transom), 14 m beam, the deck 5.2 m up
amidships rising to 6.6 at the bow, the keel 2.6 m under; the funnel top ~20 m, the mast ~22 m.
Colours: design sRGB values, exported linear (lowpoly_lib.srgb); scripts/evac.gd draws them with PropDetail.vc."""
import math
import os
import sys

import bpy
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import lowpoly_lib as L  # noqa: E402

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
OUT = os.path.join(ROOT, "assets", "naval", "evac_ship")
GLB = os.path.join(OUT, "evac_ship.glb")
BLEND = os.path.join(OUT, "src", "evac_ship.blend")

C = lambda r, g, b: L.srgb((r, g, b))
WHITE = C(0.84, 0.84, 0.8)
WHITE2 = C(0.72, 0.72, 0.68)  # (shaded faces, plating seams)
RED = C(0.42, 0.11, 0.08)  # antifouling
BOOT = C(0.06, 0.07, 0.08)
DECK = C(0.33, 0.36, 0.31)  # deck green-grey
DECK_D = C(0.24, 0.27, 0.23)
GLASS = C(0.05, 0.07, 0.09)
STEEL = C(0.32, 0.33, 0.34)
ORANGE = C(0.92, 0.45, 0.1)
BLACK = C(0.04, 0.04, 0.045)
YELLOW = C(0.86, 0.68, 0.14)
LIVERIES = [  # (hull, band): the old builder's three
    (C(0.16, 0.17, 0.2), C(0.85, 0.65, 0.12)),
    (C(0.42, 0.1, 0.08), C(0.1, 0.3, 0.6)),
    (C(0.16, 0.17, 0.2), C(0.9, 0.9, 0.86)),
]

# Hull stations bow (-z) to stern (+z): [z, half beam at the deck, deck height, half beam at the waterline, keel depth]
STATIONS = [
    (-39.0, 0.25, 6.7, 0.0, -0.2), (-37.6, 1.9, 6.6, 0.35, -1.6), (-35.5, 3.6, 6.4, 1.3, -2.4), (-32.0, 5.3, 6.1, 3.1, -2.6),
    (-27.0, 6.4, 5.8, 5.0, -2.6), (-20.0, 6.9, 5.5, 6.3, -2.6), (-10.0, 7.0, 5.25, 6.75, -2.6), (8.0, 7.0, 5.2, 6.8, -2.6),
    (20.0, 7.0, 5.3, 6.6, -2.6), (28.0, 6.8, 5.5, 5.9, -2.4), (33.0, 6.4, 5.7, 4.6, -1.6), (36.0, 5.9, 5.85, 3.4, -0.6),
]


def F(m, pts, col, out):
    """A face wound so its normal points along `out` (whatever order the points came in)."""
    pts = [Vector(p) for p in pts]
    if L.newell(pts).dot(Vector(out)) < 0:
        pts = list(reversed(pts))
    m.face(pts, col=col)


def prism(m, foot, y0, y1, col, top_col=None):
    """A vertical prism over a footprint (x, z) polygon: its sides and its top (no bottom)."""
    n = len(foot)
    cx = sum(p[0] for p in foot) / n
    cz = sum(p[1] for p in foot) / n
    for k in range(n):
        a, b = foot[k], foot[(k + 1) % n]
        mid = ((a[0] + b[0]) / 2 - cx, 0.0, (a[1] + b[1]) / 2 - cz)
        F(m, [V(a[0], y0, a[1]), V(b[0], y0, b[1]), V(b[0], y1, b[1]), V(a[0], y1, a[1])], col, mid)
    F(m, [V(p[0], y1, p[1]) for p in foot], top_col or col, (0, 1, 0))


def deck_h(z):
    for a, b in zip(STATIONS, STATIONS[1:]):
        if a[0] <= z <= b[0]:
            t = (z - a[0]) / (b[0] - a[0])
            return a[2] + (b[2] - a[2]) * t
    return STATIONS[-1][2]


def half_beam(z):
    for a, b in zip(STATIONS, STATIONS[1:]):
        if a[0] <= z <= b[0]:
            t = (z - a[0]) / (b[0] - a[0])
            return a[1] + (b[1] - a[1]) * t
    return STATIONS[-1][1]


def box(m, c, s, col, skip=("bottom",)):
    L.box(m, c, s, col=col, skip=skip)


def cyl(m, a, b, r, n, col, caps=True):
    L.cyl(m, a, b, r, n, col=col, cap_a=caps, cap_b=caps)


def hull(m, hc, stripe):
    """The hull's sides, in bands up each station's section: keel, the antifouling to the waterline, the boot topping,
    the hull colour, the white sheer stripe under the deck edge; the bulb at the forefoot; the bulwark; the deck."""
    for a, b in zip(STATIONS, STATIONS[1:]):
        for sd in (-1.0, 1.0):
            def sec(s):
                z, hb, dh, hw, kd = s
                bilge = 0.8 * hw  # (the turn of the bilge)
                return [V(0.0, kd, z), V(sd * bilge, kd + 0.9, z), V(sd * hw, 0.0, z), V(sd * (hw + (hb - hw) * 0.12), 0.75, z),
                        V(sd * (hw + (hb - hw) * 0.85), dh - 1.1, z), V(sd * hb, dh - 0.55, z), V(sd * hb, dh, z)]
            pa, pb = sec(a), sec(b)
            cols = [RED, RED, BOOT, hc, stripe, hc]
            for k in range(6):
                mid = (pa[k] + pb[k + 1]) * 0.5
                F(m, [pa[k], pb[k], pb[k + 1], pa[k + 1]], cols[k], (mid.x, -0.6 if k < 2 else 0.0, 0.0))
            F(m, [V(0.0, a[2] - 0.05, a[0]), V(sd * a[1], a[2], a[0]), V(sd * b[1], b[2], b[0]), V(0.0, b[2] - 0.05, b[0])], DECK, (0, 1, 0))
            # the bulwark forward of the superstructure (outside, inside, its cap)
            h = 1.15 if a[0] < 6.0 else 0.0
            if h:
                o = [V(sd * a[1], a[2], a[0]), V(sd * b[1], b[2], b[0]), V(sd * b[1], b[2] + h, b[0]), V(sd * a[1], a[2] + h, a[0])]
                F(m, o, hc, (sd, 0, 0))
                F(m, [p + V(-sd * 0.2, 0, 0) for p in o], WHITE2, (-sd, 0, 0))
                F(m, [o[3], o[2], o[2] + V(-sd * 0.2, 0, 0), o[3] + V(-sd * 0.2, 0, 0)], hc, (0, 1, 0))
    # the stem's sharp edge and the transom
    z, hb, dh, hw, kd = STATIONS[-1]
    F(m, [V(-hb, dh, z), V(hb, dh, z), V(hw, 0.0, z), V(-hw, 0.0, z)], hc, (0, 0, 1))
    F(m, [V(-hw, 0.0, z), V(hw, 0.0, z), V(0.0, kd, z)], RED, (0, 0, 1))
    box(m, (0.0, dh - 1.6, z + 0.05), (6.0, 3.0, 0.15), STEEL, skip=())  # the stern ramp, up
    # the bulb at the forefoot
    L.loft(m, [L.ring(y, 0.9 * s, 1.2 * s, 8, cz=-37.6 + 1.2 * (1 - s)) for y, s in ((-2.2, 0.5), (-1.6, 1.0), (-0.9, 0.8))],
           [k / 8 for k in range(9)], [0.0, 0.5, 1.0], (0, 0, 0, 0), (0, 0), col=RED, smooth=True,
           cap_top=("flat", (0, 0)), cap_bottom=("flat", (0, 0)))
    # hawse pipes and anchors, the bow numbers' plate
    for sd in (-1.0, 1.0):
        box(m, (sd * 3.9, 4.6, -35.0), (0.15, 0.9, 1.3), BLACK, skip=())
        box(m, (sd * 4.1, 3.6, -35.0), (0.2, 1.4, 0.7), STEEL, skip=())


def forecastle(m, hc):
    """The raised forecastle deck forward: the windlass, the bitts, a breakwater, the jack staff."""
    z0, z1 = -39.0, -27.0
    y = deck_h(-30.0) + 1.2
    for k in range(5):
        za, zb = z0 + (z1 - z0) * k / 5, z0 + (z1 - z0) * (k + 1) / 5
        wa, wb = max(half_beam(za) - 0.1, 0.3), half_beam(zb) - 0.1
        F(m, [V(-wa, y, za), V(-wb, y, zb), V(wb, y, zb), V(wa, y, za)], DECK_D, (0, 1, 0))
    box(m, (0, y - 0.6, z1 + 0.05), (2 * half_beam(z1) - 0.4, 1.2, 0.1), WHITE2, skip=())  # its after face
    box(m, (0, y + 0.55, -30.0), (2.6, 1.1, 1.8), STEEL)  # the windlass
    for sd in (-1.0, 1.0):
        cyl(m, V(sd * 1.6, y + 0.55, -30.6), V(sd * 2.3, y + 0.55, -30.6), 0.55, 8, BLACK)  # gypsies
        for zz in (-33.5, -28.5):
            for dz in (-0.4, 0.4):
                cyl(m, V(sd * 4.4, y, zz + dz), V(sd * 4.4, y + 0.7, zz + dz), 0.18, 6, BLACK)  # bitts
    # the breakwater (a V across the foredeck)
    for sd in (-1.0, 1.0):
        a, b = V(0.0, y, -31.5), V(sd * 4.6, y, -29.5)
        F(m, [a, b, b + V(0, 1.0, 0), a + V(0, 1.0, 0)], WHITE2, (0, 0, -1))
        F(m, [a, b, b + V(0, 1.0, 0), a + V(0, 1.0, 0)], WHITE2, (0, 0, 1))
    cyl(m, V(0, y, -38.4), V(0, y + 3.0, -38.4), 0.07, 4, STEEL)  # jack staff


def cargo(m, band):
    """Two cargo hatches and the deck crane between them (pedestal, slewing house, jib down to its rest), the mast."""
    for zc in (-22.5, -12.0):
        y = deck_h(zc)
        box(m, (0, y + 0.55, zc), (8.0, 1.1, 7.6), DECK_D)  # coaming
        for k in range(4):  # the folding hatch panels
            box(m, (0, y + 1.2, zc - 2.85 + k * 1.9), (7.6, 0.25, 1.8), C(0.26, 0.34, 0.24))
    y = deck_h(-17.0)
    cyl(m, V(0, y, -17.2), V(0, y + 5.0, -17.2), 0.75, 8, band)  # pedestal
    box(m, (0, y + 5.8, -17.2), (2.0, 1.6, 2.6), WHITE)  # slewing house
    box(m, (0, y + 6.0, -18.6), (1.2, 0.8, 0.3), GLASS)  # its cab window
    jb = V(0, y + 6.2, -16.4)
    je = V(5.5, y + 2.8, -6.0)  # resting along to starboard aft (on its crutch)
    L.cyl(m, jb, je, 0.32, 4, col=band, phase=0.0)
    cyl(m, V(5.5, deck_h(-6.0), -6.0), V(5.5, y + 2.6, -6.0), 0.15, 4, STEEL)  # the jib's crutch
    # the foremast with its crosstree, a yard, the masthead and steaming lights
    mz = -7.0
    y = deck_h(mz)
    cyl(m, V(0, y, mz), V(0, y + 16.5, mz), 0.32, 6, STEEL)
    box(m, (0, y + 12.5, mz), (5.0, 0.25, 0.4), STEEL, skip=())
    box(m, (0, y + 9.0, mz + 0.6), (1.4, 0.5, 1.4), STEEL)  # the crow's platform
    for sd in (-1.0, 1.0):
        L.cyl(m, V(0, y + 12.4, mz), V(sd * 6.0, deck_h(mz) + 1.0, mz + 1.2), 0.03, 3, col=BLACK, cap_a=False, cap_b=False)  # shrouds
    box(m, (0, y + 16.7, mz), (0.4, 0.4, 0.4), YELLOW, skip=())  # masthead light


def superstructure(m, hc, band):
    """Four decks stepping in and up aft of midships, white, with window bands; the wheelhouse on top with raked
    windows, bridge wings, the radar mast; the funnel; lifeboats in davits; liferaft canisters; vents."""
    y = deck_h(14.0)
    decks = [  # (front z, back z, half width, height)
        (4.0, 34.0, 7.0, 2.8), (6.0, 31.0, 6.4, 2.7), (8.0, 26.0, 5.6, 2.6), (9.5, 18.5, 4.6, 2.6)]
    yy = y
    for k, (zf, zb, hw, h) in enumerate(decks):
        ch = min(2.2, hw * 0.4)  # (the front corners chamfered: a ferry's rounded front, not a crate)
        prism(m, [(-hw + ch, zf), (hw - ch, zf), (hw, zf + ch), (hw, zb), (-hw, zb), (-hw, zf + ch)], yy, yy + h, WHITE, DECK if k == 0 else WHITE2)
        # the window band round three sides (inset dark strips)
        for sd in (-1.0, 1.0):
            box(m, (sd * (hw + 0.02), yy + h * 0.58, (zf + zb) / 2), (0.06, 0.75, zb - zf - 1.4), GLASS, skip=())
        box(m, (0, yy + h * 0.58, zf - 0.02), (2 * (hw - ch) - 0.6, 0.75, 0.06), GLASS, skip=())
        for sd in (-1.0, 1.0):  # (the chamfers' windows)
            F(m, [V(sd * (hw - ch + 0.3) * 1.0, yy + h * 0.58 - 0.37, zf + 0.25), V(sd * (hw - 0.3), yy + h * 0.58 - 0.37, zf + ch - 0.25),
                  V(sd * (hw - 0.3), yy + h * 0.58 + 0.38, zf + ch - 0.25), V(sd * (hw - ch + 0.3), yy + h * 0.58 + 0.38, zf + 0.25)],
              GLASS, (sd, 0, -1))
        # the deck overhang's lip (a promenade over the one below)
        prism(m, [(-hw + ch, zf - 0.2), (hw - ch, zf - 0.2), (hw + 0.2, zf + ch), (hw + 0.2, zb + 0.2), (-hw - 0.2, zb + 0.2),
                  (-hw - 0.2, zf + ch)], yy + h, yy + h + 0.12, WHITE2)
        yy += h
    # the wheelhouse: raked windows (the front leaning forward), the wings out to the ship's sides
    zf, zb = 9.0, 15.0
    hw = 3.8
    hb = 2.4
    L.hexa(m, [V(-hw, yy, zf), V(hw, yy, zf), V(-hw, yy + hb, zf - 0.6), V(hw, yy + hb, zf - 0.6),
               V(-hw, yy, zb), V(hw, yy, zb), V(-hw, yy + hb, zb), V(hw, yy + hb, zb)], col=WHITE, skip=("bottom",))
    F(m, [V(hw - 0.3, yy + 0.9, zf - 0.27), V(-hw + 0.3, yy + 0.9, zf - 0.27), V(-hw + 0.3, yy + 2.1, zf - 0.56),
          V(hw - 0.3, yy + 2.1, zf - 0.56)], GLASS, (0, 0.2, -1))  # the bridge windows
    for sd in (-1.0, 1.0):
        box(m, (sd * (hw + 0.02), yy + 1.5, zf + 1.6), (0.06, 1.0, 2.4), GLASS, skip=())
    box(m, (0, yy + hb + 0.1, zf + 2.7), (2 * hw + 0.6, 0.2, zb - zf + 0.8), WHITE2, skip=())  # the roof's visor
    box(m, (0, yy + 0.2, zf + 1.0), (14.2, 0.3, 2.2), WHITE)  # bridge wings
    for sd in (-1.0, 1.0):
        box(m, (sd * 6.6, yy + 0.85, zf + 1.0), (0.9, 1.0, 2.0), WHITE)  # the wing cabs' consoles / dodgers
    # the radar mast on the wheelhouse: a frame, the scanner, a gaff
    ym = yy + hb
    for sd in (-1.0, 1.0):
        L.cyl(m, V(sd * 1.2, ym, zf + 3.0), V(sd * 0.25, ym + 4.5, zf + 3.4), 0.12, 4, col=WHITE2)
    box(m, (0, ym + 4.6, zf + 3.4), (1.2, 0.3, 0.6), WHITE2, skip=())
    box(m, (0, ym + 5.0, zf + 3.4), (4.2, 0.22, 0.35), BLACK, skip=())  # the scanner
    box(m, (0, ym + 2.8, zf + 3.6), (2.6, 0.4, 0.4), WHITE2, skip=())  # radome shelf
    cyl(m, V(0.9, ym + 3.0, zf + 3.6), V(0.9, ym + 3.6, zf + 3.6), 0.35, 8, WHITE)  # a small radome
    # the funnel: an elliptic stack raked aft, the company band, the black top, the cowl
    fz = 21.5
    fy = y + 2.8 + 2.7 + 2.6
    rings = []
    for k, (dy, s) in enumerate(((0.0, 1.0), (2.2, 0.97), (3.4, 0.95), (4.4, 0.93), (5.4, 0.9))):
        rings.append(L.ring(fy + dy, 1.9 * s, 2.6 * s, 10, cz=fz + dy * 0.18))
    for k in range(len(rings) - 1):
        col = [hc, band, hc, BLACK][k]
        L.loft(m, rings[k:k + 2], [j / 10 for j in range(11)], [0.0, 1.0], (0, 0, 0, 0), (0, 0), col=col, smooth=True)
    F(m, rings[-1], BLACK, (0, 1, 0))
    for sd in (-1.0, 1.0):
        cyl(m, V(sd * 0.6, fy + 5.2, fz + 1.1), V(sd * 0.6, fy + 6.3, fz + 1.2), 0.3, 6, BLACK)  # exhaust pipes
    # lifeboats in gravity davits on the second deck's sides, liferaft canisters behind them
    yb = y + 2.8 + 2.7
    for sd in (-1.0, 1.0):
        for zc in (16.0, 24.5):
            boat = [L.ring(yb + 0.3 + dy, 1.1 * s, 3.4 * s, 8, cx=sd * 7.3, cz=zc) for dy, s in ((0.0, 0.55), (0.5, 0.92), (1.1, 1.0))]
            L.loft(m, boat, [j / 8 for j in range(9)], [0, 0.5, 1], (0, 0, 0, 0), (0, 0), col=ORANGE, smooth=True,
                   cap_top=("flat", (0, 0)), cap_bottom=("flat", (0, 0)))
            box(m, (sd * 7.3, yb + 1.55, zc), (1.6, 0.35, 5.2), WHITE, skip=())  # its canopy
            for dz in (-2.4, 2.4):
                L.hexa(m, [V(sd * 6.2, yb - 0.4, zc + dz - 0.15), V(sd * 6.5, yb - 0.4, zc + dz - 0.15),
                           V(sd * 7.7, yb + 2.6, zc + dz - 0.15), V(sd * 8.0, yb + 2.6, zc + dz - 0.15),
                           V(sd * 6.2, yb - 0.4, zc + dz + 0.15), V(sd * 6.5, yb - 0.4, zc + dz + 0.15),
                           V(sd * 7.7, yb + 2.6, zc + dz + 0.15), V(sd * 8.0, yb + 2.6, zc + dz + 0.15)], col=STEEL)
        for k in range(3):
            cyl(m, V(sd * 5.0, y + 2.8 + 0.4, 29.0 + k * 1.2), V(sd * 6.0, y + 2.8 + 0.4, 29.0 + k * 1.2), 0.4, 6, WHITE2)
        # vents (mushroom heads) on the top deck
        cyl(m, V(sd * 3.0, yy, 21.0), V(sd * 3.0, yy + 1.2, 21.0), 0.35, 6, WHITE2)
    # the after mooring deck: winches, bitts, the ensign staff
    za = 34.5
    for sd in (-1.0, 1.0):
        box(m, (sd * 3.5, deck_h(za) + 0.5, za - 1.5), (1.4, 1.0, 1.2), STEEL)
    cyl(m, V(0, deck_h(za) + 2.8, 35.6), V(0, deck_h(za) + 6.0, 35.9), 0.07, 4, STEEL)


def V(x, y, z):
    return Vector((x, y, z))


def build():
    L.reset_scene()
    obs = []
    for i, (hc, band) in enumerate(LIVERIES):
        m = L.Model("EvacShip_%d" % i)
        hull(m, hc, WHITE)
        forecastle(m, hc)
        cargo(m, band)
        superstructure(m, hc, band)
        ob = m.build(sharp_deg=40.0)
        print("EvacShip_%d: %d triangles" % (i, m.tris()))
        obs.append(ob)
    for k, ob in enumerate(obs):
        ob.location.x = k * 0.0  # (all at the origin: Godot picks one by name)
    L.export(obs, GLB)
    os.makedirs(os.path.dirname(BLEND), exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=BLEND)
    print("wrote", GLB)
    return obs


def render(out_dir, obs):
    os.makedirs(out_dir, exist_ok=True)
    for ob in obs[1:]:
        ob.hide_render = True
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_WORKBENCH"
    sc.display.shading.color_type = "VERTEX"
    sc.display.shading.light = "STUDIO"
    sc.render.resolution_x, sc.render.resolution_y = 1600, 900
    sc.world = bpy.data.worlds.new("w") if sc.world is None else sc.world
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    sc.collection.objects.link(cam)
    sc.camera = cam
    cam.data.lens = 50
    for name, pos in (("q34", (70, -70, 35)), ("side", (110, 0, 12)), ("front", (0, -120, 15)), ("stern", (-55, 75, 25))):
        cam.location = Vector(pos)
        d = Vector((0, 0, 8)) - cam.location
        cam.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()
        sc.render.filepath = os.path.join(out_dir, name + ".png")
        bpy.ops.render.render(write_still=True)


if __name__ == "__main__":
    obs = build()
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    if "--render" in argv:
        render(argv[argv.index("--render") + 1], obs)
