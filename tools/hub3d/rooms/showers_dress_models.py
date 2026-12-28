"""The WASHROOM's new props (tools/hub3d/rooms/showers_dress.json; built in Blender by tools/blender/hub3d_dress.py
with tools/blender/dresslib.py). Metres (real size: the config's "scale" enlarges them as the painting does); each
round its origin on the floor, facing south (-Y, the camera). The story: pilots trying to stay human between sorties -
someone changed in a hurry and ran, towels and laundry going round, a radio and weak tea, helping each other shave."""
import math
from dresslib import ball, box, cloth, cyl, plane, torus, tube

OLIVE = (0.33, 0.37, 0.22)
OLIVE_D = (0.24, 0.27, 0.16)
STEEL = (0.55, 0.57, 0.6)
DARK = (0.15, 0.16, 0.18)
WOOD = (0.55, 0.38, 0.22)
CANVAS = (0.66, 0.6, 0.45)
WHITE = (0.88, 0.87, 0.82)
RED = (0.62, 0.18, 0.14)
BLUE = (0.22, 0.3, 0.5)
NAVY = (0.16, 0.2, 0.32)
TAN = (0.72, 0.62, 0.45)
CREAM = (0.9, 0.84, 0.68)
BLACK = (0.08, 0.08, 0.09)
BROWN = (0.35, 0.22, 0.13)
TOWEL_B = (0.62, 0.74, 0.82)
ENAMEL = (0.82, 0.84, 0.8)


def changing_kit(p):
    """Left on the bench by someone who changed in a hurry: an olive flight suit draped over the end, a folded towel,
    a soap tin, dog tags on their chain."""
    return [cloth(0.5, 0.4, (-0.2, 0.0, 0.0), OLIVE, folds=0.035, seed=61, drape=("s", 0.3)),
            box(0.3, 0.22, 0.06, (0.3, 0.02, 0.0), WHITE, bevel=0.015, rz=6),
            box(0.28, 0.2, 0.04, (0.31, 0.02, 0.06), TOWEL_B, bevel=0.012, rz=-3),
            box(0.1, 0.07, 0.03, (0.55, -0.08, 0.0), STEEL, bevel=0.01, rz=15),
            torus(0.05, 0.004, (0.1, -0.12, 0.005), STEEL), box(0.03, 0.045, 0.004, (0.12, -0.17, 0.006), STEEL)]


def duffel_boots(p):
    """An open canvas duffel on the floor by the bench, a shirt spilling out, a pair of combat boots kicked off."""
    return [ball(0.3, (0, 0, 0.18), CANVAS, sx=1.5, sy=0.8, sz=0.6),
            box(0.36, 0.2, 0.04, (0.0, -0.05, 0.33), (0.45, 0.4, 0.3)),                     # the open mouth
            cloth(0.3, 0.25, (0.25, -0.1, 0.25), WHITE, folds=0.03, seed=62, drape=("s", 0.2)),
            box(0.12, 0.3, 0.06, (-0.6, -0.15, 0), BLACK, bevel=0.025, rz=15),              # boots
            box(0.11, 0.12, 0.16, (-0.62, -0.06, 0.04), BLACK, bevel=0.03, rz=15),
            box(0.12, 0.3, 0.1, (-0.4, -0.3, 0.0), BLACK, bevel=0.03, rz=-50, ry=80)]


def towel_cart(p):
    """A narrow wheeled towel cart: uneven stacks of clean towels on its two shelves, an overflowing basket of used
    ones hung on its end, a dropped sock."""
    parts = [box(0.8, 0.45, 0.03, (0, 0, 0.15), STEEL), box(0.8, 0.45, 0.03, (0, 0, 0.7), STEEL)]
    for x, y in ((-0.38, -0.2), (0.38, -0.2), (-0.38, 0.2), (0.38, 0.2)):
        parts += [box(0.025, 0.025, 0.85, (x, y, 0.05), STEEL), cyl(0.04, 0.03, (x, y, 0.04), BLACK, rx=90)]
    for k, (x, n, c) in enumerate([(-0.22, 5, WHITE), (0.05, 3, TOWEL_B), (0.25, 4, WHITE)]):
        for j in range(n):
            parts.append(box(0.24, 0.34, 0.05, (x, 0, 0.73 + 0.05 * j), c if j % 2 == 0 else (0.8, 0.8, 0.76), bevel=0.015, rz=(-1) ** j * 4))
    for j in range(2):
        parts.append(box(0.3, 0.36, 0.05, (-0.15 + 0.3 * j, 0, 0.18), WHITE, bevel=0.015))
    parts += [cyl(0.2, 0.35, (0.62, 0.0, 0.25), (0.45, 0.55, 0.6), r2=0.22),                    # used-towel basket
              cloth(0.36, 0.36, (0.62, 0.0, 0.58), (0.7, 0.72, 0.7), thick=0.08, folds=0.05, seed=63, drape=("s", 0.15)),
              box(0.07, 0.2, 0.03, (0.2, -0.45, 0), (0.2, 0.2, 0.22), rz=30)]
    return parts


def washkit(p):
    """By the basins: two mismatched stools, on one a shaving pouch with a razor and a brush, a small hand mirror, a
    comb, a roll of bandage and dented toiletry tins; a towel over the other."""
    parts = []
    for k, (x, y, c) in enumerate([(-0.3, 0.0, STEEL), (0.32, -0.08, (0.45, 0.35, 0.22))]):
        r, h = 0.18, 0.45
        parts += [cyl(r, 0.05, (x, y, h - 0.05), c, n=18)]
        for a in (45, 165, 285):
            parts.append(box(0.03, 0.03, h - 0.05, (x + 0.12 * math.cos(math.radians(a)), y + 0.12 * math.sin(math.radians(a)), 0), DARK))
    parts += [box(0.2, 0.1, 0.07, (-0.32, 0.02, 0.45), BROWN, bevel=0.02, rz=10),            # shaving pouch
              cyl(0.025, 0.09, (-0.2, -0.06, 0.45), WHITE), cyl(0.03, 0.05, (-0.42, -0.06, 0.45), (0.8, 0.6, 0.4)),
              cyl(0.06, 0.01, (-0.28, 0.1, 0.45), (0.7, 0.8, 0.85)),                         # hand mirror
              cyl(0.04, 0.06, (-0.18, 0.1, 0.45), CREAM, rx=90),                              # bandage roll
              cloth(0.36, 0.3, (0.32, -0.08, 0.45), WHITE, folds=0.03, seed=64, drape=("s", 0.2)),
              cyl(0.035, 0.06, (0.0, -0.25, 0.0), STEEL), cyl(0.035, 0.08, (0.06, -0.3, 0.0), (0.6, 0.3, 0.25))]
    return parts


def laundry_rack(p):
    """The laundry corner: a canvas hamper on its frame, a folding drying rack with undershirts and socks pegged out,
    a uniform with a handwritten name tag still damp, a detergent box, pegs in a mug."""
    w, h = 1.1, 1.1
    parts = []
    for x in (-w / 2, w / 2):
        parts += [box(0.025, 0.025, h, (x, -0.22, 0), STEEL, rx=-11), box(0.025, 0.025, h, (x, 0.22, 0), STEEL, rx=11)]
    for z, y in ((h - 0.02, 0.0), (0.75, -0.07), (0.75, 0.07)):
        parts.append(cyl(0.01, w, (-w / 2, y, z), STEEL, n=8, ry=90))
    cl = [cloth(0.45, 0.8, (-0.26, -0.02, h - 0.85), OLIVE, thick=0.02, folds=0.03, seed=65),
          cloth(0.3, 0.5, (0.12, -0.02, h - 0.55), WHITE, thick=0.02, folds=0.02, seed=66),
          cloth(0.25, 0.45, (0.4, -0.02, h - 0.5), (0.8, 0.8, 0.76), thick=0.02, folds=0.02, seed=67)]
    for o in cl:
        o.rotation_euler = (math.radians(90), 0, 0)
    parts += cl
    parts += [box(0.04, 0.02, 0.08, (-0.3, -0.04, 0.6), CREAM)]                                 # the name tag
    for k, x in enumerate((-0.05, 0.05, 0.3)):
        parts.append(box(0.05, 0.02, 0.16, (x, -0.1, 0.56), (0.2, 0.2, 0.22) if k % 2 else WHITE))
    # the hamper, west of the rack
    parts += [box(0.5, 0.45, 0.6, (-0.95, 0.0, 0), CANVAS, bevel=0.05),
              cloth(0.46, 0.4, (-0.95, 0.0, 0.58), (0.6, 0.62, 0.58), thick=0.06, folds=0.05, seed=68),
              box(0.2, 0.12, 0.26, (-0.6, -0.32, 0), (0.85, 0.5, 0.2), bevel=0.01),            # detergent box
              cyl(0.045, 0.09, (-1.25, -0.3, 0), ENAMEL)]                                       # pegs in a mug
    return parts


def tea_radio(p):
    """A low supply crate as a tea table: a battered radio, enamel mugs, a thermos; its cable taped down to the floor
    and running off toward the wall."""
    return [box(0.8, 0.5, 0.35, (0, 0, 0), OLIVE, bevel=0.02),
            box(0.82, 0.06, 0.04, (0, -0.25, 0.2), OLIVE_D),
            box(0.3, 0.13, 0.19, (-0.18, 0.06, 0.35), (0.45, 0.3, 0.18), bevel=0.012),       # radio
            cyl(0.004, 0.32, (-0.06, 0.06, 0.54), STEEL, ry=-28),
            cyl(0.045, 0.09, (0.1, -0.1, 0.35), ENAMEL), cyl(0.045, 0.09, (0.22, -0.04, 0.35), (0.3, 0.45, 0.6)),
            cyl(0.045, 0.09, (0.05, 0.12, 0.35), (0.75, 0.3, 0.25)),
            cyl(0.05, 0.3, (0.3, 0.12, 0.35), (0.45, 0.48, 0.42)),                             # thermos
            box(0.18, 0.12, 0.03, (0.32, -0.15, 0.35), (0.85, 0.75, 0.5), rz=12),             # a tin of biscuits
            tube([(-0.35, 0.1, 0.4), (-0.45, 0.1, 0.1), (-0.5, 0.2, 0.0), (-0.75, 0.45, 0.0)], 0.008, BLACK),
            box(0.08, 0.06, 0.004, (-0.62, 0.32, 0.008), (0.7, 0.65, 0.5), rz=35)]              # tape


def mop_bucket(p):
    """Cleaning duty, abandoned mid-job: a yellow mop bucket on castors with its wringer and the mop leaning in it, a
    folded yellow wet-floor sign standing beside it, a wet patch on the tiles."""
    Y = (0.85, 0.7, 0.15)
    parts = [box(0.42, 0.32, 0.3, (0, 0, 0.06), Y, bevel=0.03), box(0.2, 0.3, 0.12, (0.1, 0, 0.36), (0.6, 0.5, 0.15)),
             cyl(0.15, 0.01, (0, 0, 0.35), (0.45, 0.5, 0.45))]
    for x, y in ((-0.18, -0.13), (0.18, -0.13), (-0.18, 0.13), (0.18, 0.13)):
        parts.append(cyl(0.03, 0.03, (x, y, 0.03), BLACK, rx=90))
    parts += [cyl(0.015, 1.25, (-0.08, 0.02, 0.2), (0.6, 0.45, 0.3), ry=-15),               # mop handle
              ball(0.1, (-0.04, 0.0, 0.3), (0.85, 0.85, 0.8), sz=0.8)]
    # the wet-floor sign: two leaning panels
    parts += [box(0.3, 0.02, 0.6, (0.55, -0.05, 0), Y, rx=12), box(0.3, 0.02, 0.6, (0.55, 0.08, 0), Y, rx=-12),
              plane(0.5, 0.35, (-0.1, -0.45, 0.002), (0.62, 0.66, 0.68), rx=0, rz=10)]       # the wet patch
    return parts


MODELS = {"mop_bucket": mop_bucket,"changing_kit": changing_kit, "duffel_boots": duffel_boots, "towel_cart": towel_cart, "washkit": washkit,
          "laundry_rack": laundry_rack, "tea_radio": tea_radio}
