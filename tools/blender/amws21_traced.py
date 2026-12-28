"""The AMWS-21 hand-built (the Developer 2026-11-07: "rebuild the AMWS yourself using your trace method so it
matches our type 87 stylistically"): every outline traced point by point off a side render of the Developer's
Meshy model (art-inbox/assaultcannon/AMWS-21*, the Meshy glb v3_amws21.glb at 200 px a rifle unit) and built from
flat extruded plates, hulls and faceted tubes with the Type 87's bevels, colours and baked wear (gun_kit.py).
The same frame and points as the Meshy gun (WeaponMeshes.POINTS "amws21": grip, muzzles, port, magazine), so the
hand, the muzzle flashes and the reload are where they were.

A bullpup: the long upper receiver and stock, the curved magazine behind the grip; the pistol grip and its
guard running forward into the 120 mm's housing under the front, the 120 mm's box magazine below it; the thin
main barrel on a sleeve out of the top front, the fat 120 mm barrel under it; on top the stepped sight housing with
its recessed red stripe down the middle of its top, the ribbed dial and the lower block behind it (the official drawing's sight,
the Developer 2026-12-04); five round dimples and the slotted vent panel down each side.

--variant=support: the AMWS-21 SUPPORT (the Developer 2026-11-07: a two-handed long rifle like the Type 87 Support, the
120 mm kept, the left hand gripping its housing): the main gun's barrel run out to the Type 87 Support's length, a ribbed
grip panel under the 120 mm's housing ahead of its magazine for the left hand. Out: v3_amws21s.glb.

Run: blender -b --python tools/blender/amws21_traced.py [-- [--variant=support] [--shots=<dir>]]
Out: assets/tsf/v3/v3_amws21h.glb (+ _albedo.png), assets/tsf/v3/src/v3_amws21h.blend
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gun_kit as G  # noqa: E402
from gun_kit import box, hull, slab, tube, bore, disc_x, holed_slab  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
ARGV = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
SUPPORT = "--variant=support" in ARGV
OUT = os.path.join(ROOT, "assets", "tsf", "v3", "v3_amws21s.glb" if SUPPORT else "v3_amws21h.glb")
TILE = os.path.join(ROOT, "assets", "tsf", "v3", "src", "t87_surface_tile.png")
G.reset()

PX = 200.0  # sheet px a rifle unit (the side render)


def P(px, py):
    """A sheet point to (z, y) rifle units (the render: px 1000 is z 0, py 800 is y 0; the muzzle to the right)."""
    return (-(1.0 + (px - 1200.0) / PX), 1.0 - (py - 600.0) / PX)


def Ps(pts):
    return [P(x, y) for (x, y) in pts]


def Z(px):
    return P(px, 0)[0]


def Y(py):
    return P(0, py)[1]


def seam(a, b, w=0.025, hw=0.0, d=0.03, col="furn"):
    """A panel line on both sides from sheet point a to b (a thin dark strip just proud of the side at hw)."""
    (za, ya), (zb, yb) = P(*a), P(*b)
    for sx in (-1.0, 1.0):
        lo, hi = sorted((sx * (hw - 0.01), sx * (hw + d)))
        hull([(x, ya + dy, za + dz) for x in (lo, hi) for (dy, dz) in ((w, 0), (-w, 0))] +
             [(x, yb + dy, zb + dz) for x in (lo, hi) for (dy, dz) in ((w, 0), (-w, 0))], col, 0.0)


TRIGGER = False  # (the Developer 2026-12-04: "remove trigger for now": the blade in the guard's opening; True puts it back)
HW = 0.40  # the receiver's half width (the Meshy gun's, top view)

# --- The upper receiver and stock: one moulded slab. The butt's rounded top, the long top line falling a little
# to the front block, its chamfered top corner, the front face (the barrel sleeve out of it); under it the front
# housing's top, back along the receiver's underside to the magazine well, then the stock's underside angling
# down and back to the deep butt.
BODY = Ps([(118, 350), (140, 332), (700, 338), (1700, 352), (1780, 356), (1805, 385), (1805, 598), (1480, 598),
           (1450, 562), (845, 562), (845, 600), (520, 600), (390, 620), (330, 655), (285, 720), (255, 765), (180, 778),
           (125, 768), (110, 700), (112, 560)])
holed_slab(BODY, HW, [], "body", 0.07, 2)

# The magazine well: a plate block standing a little proud of the sides.
slab(Ps([(600, 390), (838, 390), (842, 622), (830, 632), (612, 632), (598, 620)]), HW + 0.03, "plate", 0.04)
seam((610, 470), (830, 470), 0.02, HW + 0.03)

# The butt's pad down its back.
slab(Ps([(126, 345), (140, 345), (126, 560), (132, 700), (146, 770), (126, 772), (106, 702), (100, 560), (110, 352)]), HW - 0.03, "furn", 0.03)

# --- The rear magazine: curved, leaning forward at the bottom; grooves down its sides.
MAG = Ps([(618, 632), (800, 632), (800, 725), (880, 872), (878, 890), (722, 996), (692, 965), (640, 840), (618, 745)])
slab(MAG, 0.24, "body", 0.05)
for (a, b) in (((660, 650), (660, 760)), ((660, 760), (720, 930)), ((740, 650), (740, 750)), ((740, 750), (800, 880))):
    seam(a, b, 0.018, 0.24)
slab(Ps([(690, 960), (722, 996), (882, 886), (872, 868)]), 0.26, "furn", 0.02)  # (its floor plate)

# --- The grip and its guard: the pistol grip raked back, the bar under the hand forward to the strut that runs up
# into the 120 mm's housing; the guard's opening cut through.
LOWER = Ps([(1045, 560), (1460, 560), (1432, 620), (1420, 800), (1402, 885), (1310, 922), (1200, 902), (1000, 852),
             (955, 842), (1000, 700), (1050, 600)])
HOLE = Ps([(1110, 668), (1192, 652), (1214, 612), (1345, 612), (1250, 860), (1105, 842)])
holed_slab(LOWER, 0.30, [HOLE], "body", 0.06, 2)
# The grip's darker panels.
slab(Ps([(985, 760), (1045, 615), (1098, 620), (1108, 690), (1098, 838), (962, 836)]), 0.33, "furn", 0.03)
# The trigger: a short curved blade hanging in the opening's top.
if TRIGGER:
    slab(Ps([(1214, 606), (1240, 606), (1232, 640), (1210, 668), (1198, 662), (1216, 636)]), 0.08, "plate", 0.015)

# --- The 120 mm's housing under the front: a deep block, a chamfer at its rear top, a band near its front.
slab(Ps([(1402, 640), (1440, 600), (1880, 600), (1880, 792), (1700, 792), (1690, 802), (1402, 802)]), 0.38, "body", 0.05)
seam((1700, 610), (1700, 788), 0.02, 0.38)
seam((1450, 700), (1690, 700), 0.018, 0.38)
# Its box magazine below it, and the floor plate.
slab(Ps([(1420, 800), (1578, 800), (1578, 1072), (1420, 1128)]), 0.22, "body", 0.04)
slab(Ps([(1416, 1124), (1610, 1062), (1614, 1084), (1420, 1150)]), 0.25, "furn", 0.02)
for sx in (-1.0, 1.0):  # (the window recess down its side)
    lo, hi = sorted((sx * 0.2, sx * 0.235))
    box(lo, hi, Y(1050), Y(840), Z(1545), Z(1455), "furn", 0.0)

# --- The barrels: the thin main gun on a sleeve out of the front face (a collar at the face), the fat 120 mm
# under it out of its housing, muzzle rings and a groove.
YU, YL = 1.75, 0.48
# (the main gun's the Type 87's 36 mm, the Developer 2026-11-07: the same calibre, so the Type 87's barrel sizes on the machine:
# barrel 0.24, muzzle ring 0.27, bore 0.16 rifle units; its sleeve and collar sized up round it)
tube(YU, 0.37, Z(1800), Z(1842), "furn", 10)
tube(YU, 0.32, Z(1838), Z(2045), "steel", 12)
MZ = 2490 if SUPPORT else 2250  # (the support's barrel out to the Type 87 Support's muzzle, z -7.45)
tube(YU, 0.24, Z(2040), Z(MZ - 12), "steel", 10)
tube(YU, 0.27, Z(MZ - 50), Z(MZ), "furn", 10)
bore(YU, 0.16, Z(MZ) - 0.01, 10)
if SUPPORT:
    tube(YU, 0.27, Z(2250), Z(2275), "furn", 10)  # (a band halfway out)
    # The left hand's grip under the 120 mm's housing, ahead of its magazine: a ribbed panel.
    slab(Ps([(1600, 770), (1880, 770), (1880, 812), (1860, 822), (1610, 822), (1600, 812)]), 0.36, "furn", 0.03)
    for k in range(6):
        zc = Z(1625 + k * 45)
        box(-0.37, 0.37, Y(834), Y(812), zc - 0.07, zc + 0.07, "plate", 0.015)
tube(YL, 0.33, Z(1876), Z(1900), "furn", 12)
tube(YL, 0.30, Z(1895), Z(2135), "steel", 14)
tube(YL, 0.335, Z(2130), Z(2150), "furn", 14)
tube(YL, 0.30, Z(2148), Z(2158), "steel", 14)
tube(YL, 0.335, Z(2156), Z(2184), "furn", 14)
bore(YL, 0.22, Z(2184) - 0.01, 14)

# --- On top (the Developer 2026-12-04: "fix the scope, as per image attached", the official drawing's sight; then
# "dial facing wrong way, rotate towards scope, smaller, inset into the second mounting block, red stripe is now on
# side of rifle, check ref imge it runs down the middle"): the rear mount and the low rail as they were; then, back
# to front: the lower rear block with its windows, the dial (a finely ribbed ring like a lens's focus ring, its
# axis ALONG the gun, its face to the housing, its back sunk into the rear block's front), a short neck, and the
# sight housing (its stepped profile below). The red: ONE stripe down the MIDDLE of the housing's top, a recessed
# channel, the housing's body a raised rail each side of it and round its ends; the housing's sides plain. (First:
# an angled fin with a flat red plate on its low front; then for a day a wedge with a red band on each side and a
# big dial across the gun.) The top stays where the optic box's was (py 176, y 3.12): nothing taller than before.
slab(Ps([(740, 345), (742, 300), (760, 286), (908, 286), (908, 345)]), 0.30, "body", 0.04)
slab(Ps([(905, 345), (905, 318), (1160, 318), (1160, 345)]), 0.18, "furn", 0.02)
slab(Ps([(904, 322), (912, 222), (930, 204), (1085, 204), (1085, 322)]), 0.27, "body", 0.04)  # (the rear block, down onto the rail: no gap)
for sx in (-1.0, 1.0):  # (its windows)
    lo, hi = sorted((sx * 0.26, sx * 0.285))
    box(lo, hi, Y(284), Y(234), Z(1020), Z(935), "bore", 0.0)
# (the dial: the Developer 2026-12-04, "lower it a bit and then set it back into the block housing slightly more": its centre
# y 2.75 (was 2.80), its top 2.965, just under the block's 2.98; its back half in the rear block (was a third))
G.knurl_z(Y(250), 0.215, Z(1054), Z(1116), "furn", 16, 0.022)
tube(Y(250), 0.15, Z(1112), Z(1154), "steel", 10, 0.0)  # (its neck into the housing's back)
# The housing's profile (the Developer 2026-12-04, a side-view paint-over: "the step is across the whole thing": the green
# line he drew earlier was its SILHOUETTE, not a relief on its sides, which were contoured for a day by a misreading
# and are flat again): NOT a wedge. A short ramp up from the receiver at the nose; a long level low run 0.40 above
# the housing's foot (y 2.64), 0.85 long; a small ease, then a steep rise (70 degrees, leaning back) to the full
# height; the flat top (y 3.12, 0.66 long) back to the rear face. Full width throughout.
SIGHT_TOP, SIGHT_LOW, SIGHT_BASE = 176.0, 272.0, 352.0
SIGHT_REAR, SIGHT_NOSE, SIGHT_LIP = 1150.0, 1535.0, 318.0  # (the rear face, the nose, the nose's top)
SIGHT_RUN = [(1495.0, SIGHT_LOW), (1326.0, SIGHT_LOW), (1312.0, 258.0), (1282.0, SIGHT_TOP)]  # (the ramp's top, the low run's back end, the ease, the rise's top)
SIGHT_HW = 0.28


def sight_band(edge, wide, front, rear):
    """A band following the housing's low run, rise and flat top, in side view (sheet px): its outer edge `edge` in
    from them (negative: outside), `wide` deep, from px `front` on the low run back to px `rear` on the top."""
    path = [(front, SIGHT_LOW)] + SIGHT_RUN[1:] + [(rear, SIGHT_TOP)]
    nrm = []
    for (x0, y0), (x1, y1) in zip(path, path[1:]):
        ln = ((x1 - x0) ** 2 + (y1 - y0) ** 2) ** 0.5
        nrm.append(((y1 - y0) / ln, -(x1 - x0) / ln))  # (into the body)

    def off(d):
        out = []
        for k, (x, y) in enumerate(path):
            (ax, ay), (bx, by) = nrm[max(k - 1, 0)], nrm[min(k, len(nrm) - 1)]
            m = d / (1.0 + ax * bx + ay * by)
            out.append((x + (ax + bx) * m, y + (ay + by) * m))
        return out
    return off(edge) + off(edge + wide)[::-1]


SIGHT = Ps([(SIGHT_REAR, SIGHT_BASE), (SIGHT_REAR, SIGHT_TOP)] + SIGHT_RUN[::-1] + [(SIGHT_NOSE, SIGHT_LIP), (SIGHT_NOSE, SIGHT_BASE)])
# The red: ONE stripe on the centre line of the top surface, a recessed channel along the low run, up the rise and
# back along the flat top (the drawing's bent band: the long leg low at the front, the bend up, the short leg on top).
CHAN_HW = 0.13  # (the channel's half width; the rails each side 0.15)
holed_slab(SIGHT, SIGHT_HW, [], "body", 0.04, 1, (), [(Ps(sight_band(-12.0, 20.0, 1478.0, 1180.0)), CHAN_HW)])  # (8 px, 0.04, deep)
slab(Ps(sight_band(6.5, 4.0, 1478.0, 1180.0)), CHAN_HW, "bore", 0.0)  # (the channel's dark floor: the border)
slab(Ps(sight_band(4.5, 6.0, 1472.0, 1186.0)), CHAN_HW - 0.022, "red", 0.0)  # (the red stripe, under the rails' tops)

# --- Down each side: the five round dimples, the slotted vent panel at the front, the panel lines.
for (hx, hy) in ((1010, 410), (1070, 442), (1140, 405), (1200, 442), (1280, 410)):
    z, y = P(hx, hy)
    for sx in (-1.0, 1.0):
        disc_x(sx * (HW + 0.012), y, z, 0.12, "furn", 10, sx, 0.04)
        disc_x(sx * (HW + 0.014), y, z, 0.075, "bore", 10, sx)
for sx in (-1.0, 1.0):
    lo, hi = sorted((sx * (HW - 0.02), sx * (HW + 0.025)))
    box(lo, hi, Y(560), Y(462), Z(1775), Z(1430), "furn", 0.02)  # (the vent panel)
    lo, hi = sorted((sx * (HW + 0.02), sx * (HW + 0.03)))
    for k in range(7):
        zc = Z(1462 + k * 46)
        box(lo, hi, Y(548), Y(476), zc - 0.06, zc + 0.06, "bore", 0.0)  # (its slots)
    lo, hi = sorted((sx * (HW - 0.005), sx * (HW + 0.035)))
    for (bx, by) in ((175, 370), (1352, 438), (1790, 420), (1790, 560), (1860, 640), (1860, 760)):  # (the bolts)
        zb, yb = P(bx, by)
        box(lo, hi, yb - 0.05, yb + 0.05, zb - 0.05, zb + 0.05, "steel", 0.01)
    lo, hi = sorted((sx * (HW - 0.02), sx * (HW + 0.02)))
    box(lo, hi, Y(560), Y(478), Z(268), Z(228), "bore", 0.0)  # (the stock's sling slot)
seam((920, 395), (1000, 482), 0.02, HW)
seam((1000, 482), (1345, 482), 0.02, HW)
seam((1360, 368), (1440, 560), 0.02, HW)
seam((335, 640), (470, 412), 0.02, HW)  # (its foot inside the stock's underside: it poked out below it)
seam((470, 412), (600, 412), 0.02, HW)
seam((140, 345), (1700, 360), 0.015, HW)


# --- Markings: a white stencil tag and barcode on the stock, small white blocks under the vents.
def markings(c):
    m_, band, mix = c["math_"], c["band"], c["mix"]
    X, Yb, Zb = c["X"], c["Y"], c["Z"]
    col = c["col"]
    side = m_("GREATER_THAN", m_("ABSOLUTE", X), HW + 0.005)

    def area(px0, px1, py0, py1):
        z0, y0 = P(px0, py0)
        z1, y1 = P(px1, py1)
        return m_("MULTIPLY", m_("MULTIPLY", band(Yb, -z0, -z1), band(Zb, y1, y0)), side)
    col = mix(col, (0.8, 0.8, 0.76), area(480, 560, 548, 590))
    col = mix(col, (0.8, 0.8, 0.76), m_("MULTIPLY", area(480, 740, 522, 540), m_("GREATER_THAN", m_("FRACT", m_("MULTIPLY", Yb, 11.0)), 0.45)))
    for k in range(5):
        col = mix(col, (0.8, 0.8, 0.76), area(1352 + k * 30, 1370 + k * 30, 548, 566))
    return col


gun, tris = G.build(OUT, TILE, markings)
print("AMWS-21 HAND-BUILT: %s (%d triangles)" % (OUT, tris))
print("AMWS-21 muzzle z %.2f" % Z(MZ))
shots = next((a.split("=", 1)[1] for a in ARGV if a.startswith("--shots=")), "")
if shots:
    G.shots(shots, "amws_s" if SUPPORT else "amws", 1.5 if SUPPORT else 0.9, 0.65, 13.5 if SUPPORT else 12.0)
    print("AMWS-21 SHOTS: %s" % shots)
