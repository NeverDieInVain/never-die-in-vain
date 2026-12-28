"""The OFFICES corridor's new props (tools/hub3d/rooms/offices_dress.json; built in Blender by
tools/blender/hub3d_dress.py with tools/blender/dresslib.py). Metres (real size: the config's "scale" enlarges them as
the painting does); each round its origin on the floor, facing south (-Y, the camera). The story: pilots waiting
outside the C.O.'s office to be called in - their kit dumped by the bench, a summons interrupting a letter home, a
water and ration stop by the LOUNGE door, one warm lamp."""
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
ENAMEL = (0.82, 0.84, 0.8)


def floor_lamp(p):
    """A standing lamp scrounged for the corridor: a weighted round base, a thin pole, a cream fabric shade (one torn
    side taped up), its flex trailing to the wall."""
    return [cyl(0.16, 0.035, (0, 0, 0), DARK, n=20), cyl(0.014, 1.35, (0, 0, 0.035), DARK, n=8),
            cyl(0.2, 0.26, (0, 0, 1.3), (0.95, 0.78, 0.5), r2=0.13, n=20),                  # the shade
            box(0.08, 0.01, 0.1, (0.1, -0.15, 1.38), (0.85, 0.85, 0.8), rz=25),            # tape over a tear
            ball(0.05, (0, 0, 1.33), (1.0, 0.92, 0.7)),
            tube([(0.0, 0.1, 0.02), (0.15, 0.3, 0.0), (0.4, 0.4, 0.0), (0.55, 0.42, 0.0)], 0.008, BLACK)]


def waiting_chair(p):
    """A folding steel chair someone left to answer the summons: a flight jacket over its back, a folded newspaper on
    the seat, a half-drunk mug of coffee on the floor beside it."""
    parts = [box(0.42, 0.4, 0.03, (0, 0, 0.45), STEEL),
             box(0.42, 0.03, 0.42, (0, 0.2, 0.48), STEEL, rx=-8),
             box(0.03, 0.03, 0.47, (-0.19, -0.17, 0), DARK), box(0.03, 0.03, 0.47, (0.19, -0.17, 0), DARK),
             box(0.03, 0.03, 0.92, (-0.19, 0.2, 0), DARK), box(0.03, 0.03, 0.92, (0.19, 0.2, 0), DARK),
             cloth(0.5, 0.2, (0, 0.24, 0.86), (0.36, 0.3, 0.2), folds=0.03, seed=3, drape=("s", 0.4)),   # jacket
             plane(0.26, 0.18, (-0.04, -0.04, 0.485), CREAM, rx=0, rz=12),                   # newspaper
             plane(0.2, 0.14, (0.0, -0.06, 0.49), (0.8, 0.78, 0.72), rx=0, rz=-6),
             cyl(0.045, 0.1, (0.34, -0.2, 0), ENAMEL, r2=0.042), torus(0.03, 0.008, (0.39, -0.2, 0.06), ENAMEL, rx=90)]
    return parts


def footlocker_mail(p):
    """A pilot's footlocker dragged out to sit on: mail from home on its lid (envelopes, a half-written letter with a
    pen), gloves, a maintenance manual, a small radio with its cable loosely coiled on the floor."""
    w, d, h = 0.9, 0.5, 0.42
    parts = [box(w, d, h, (0, 0, 0), OLIVE, bevel=0.03),
             box(w + 0.02, d + 0.02, 0.05, (0, 0, h - 0.05), OLIVE_D, bevel=0.01),
             box(0.1, 0.03, 0.06, (-0.26, -d / 2 - 0.01, h - 0.15), STEEL),
             box(0.1, 0.03, 0.06, (0.26, -d / 2 - 0.01, h - 0.15), STEEL),
             plane(0.18, 0.12, (-0.25, 0.08, h + 0.004), CREAM, rx=0, rz=8),                 # envelopes
             plane(0.18, 0.12, (-0.2, 0.04, h + 0.008), WHITE, rx=0, rz=-14),
             plane(0.2, 0.26, (0.02, -0.06, h + 0.006), WHITE, rx=0, rz=4),                  # the letter
             box(0.14, 0.008, 0.008, (0.08, -0.12, h + 0.012), BLUE, rz=30),                 # its pen
             box(0.2, 0.15, 0.03, (0.28, 0.08, h), (0.3, 0.35, 0.28), rz=-10),              # the manual
             box(0.14, 0.08, 0.025, (0.3, -0.13, h), BROWN, rz=20),                         # gloves
             box(0.13, 0.07, 0.025, (0.33, -0.17, h + 0.02), BROWN, rz=-5),
             box(0.24, 0.1, 0.15, (0.62, -0.12, 0), (0.42, 0.3, 0.2), bevel=0.01, rz=-12),  # the radio on the floor
             cyl(0.004, 0.3, (0.7, -0.12, 0.15), STEEL, ry=-20),
             torus(0.08, 0.008, (0.62, -0.36, 0.01), BLACK), torus(0.06, 0.008, (0.66, -0.34, 0.02), BLACK)]
    return parts


def waiting_kit(p):
    """Kit dumped on the floor by the bench: a battered canvas duffel, two flight helmets (one on top of the duffel),
    a pair of gloves."""
    return [ball(0.3, (0, 0, 0.2), CANVAS, sx=1.6, sy=0.85, sz=0.7),                         # duffel
            box(0.5, 0.04, 0.04, (0, -0.24, 0.32), BROWN), torus(0.06, 0.012, (0.42, 0, 0.22), BROWN, ry=90),
            ball(0.15, (-0.15, 0.0, 0.5), (0.82, 0.8, 0.75), sz=0.95),                      # helmet on the duffel
            box(0.22, 0.05, 0.08, (-0.15, -0.13, 0.48), (0.2, 0.25, 0.3), rx=-20),
            ball(0.15, (0.62, -0.18, 0.13), (0.45, 0.48, 0.4), sz=0.95),                    # helmet on the floor
            box(0.22, 0.05, 0.08, (0.62, -0.31, 0.11), (0.2, 0.25, 0.3), rx=-20),
            box(0.15, 0.08, 0.025, (0.35, -0.38, 0), BROWN, rz=30)]


def ration_crate(p):
    """The water and ration stop: a supply crate as a counter with mismatched enamel cups, a dented thermos, ration
    wrappers, and a crate of spare water bottles beside it."""
    parts = [box(0.7, 0.45, 0.5, (0, 0, 0), OLIVE, bevel=0.02),
            box(0.06, 0.46, 0.04, (-0.2, 0, 0.3), OLIVE_D), box(0.06, 0.46, 0.04, (0.2, 0, 0.3), OLIVE_D),
            cyl(0.04, 0.09, (-0.2, -0.08, 0.5), ENAMEL), cyl(0.04, 0.09, (-0.08, -0.12, 0.5), (0.3, 0.45, 0.6)),
            cyl(0.04, 0.09, (-0.15, 0.08, 0.5), (0.75, 0.3, 0.25)),
            cyl(0.05, 0.3, (0.18, 0.06, 0.5), (0.45, 0.48, 0.42)),                            # thermos
            plane(0.12, 0.08, (0.05, -0.1, 0.505), (0.7, 0.55, 0.3), rx=0, rz=20),           # wrappers
            plane(0.1, 0.07, (0.15, -0.14, 0.508), (0.55, 0.5, 0.3), rx=0, rz=-30),
            box(0.45, 0.32, 0.22, (0.62, -0.05, 0), WOOD, bevel=0.01, rz=-8)]                   # the bottle crate
    # (the spare bottles standing in the crate)
    return parts + [cyl(0.035, 0.28, (0.48 + 0.09 * i, -0.12 + 0.12 * j, 0.0), (0.55, 0.75, 0.85), r2=0.02) for i in range(3) for j in range(2)]


def bench_mug(p):
    """A forgotten mug and a cap on the bench's end."""
    return [cyl(0.045, 0.1, (0, 0, 0), ENAMEL, r2=0.042), torus(0.03, 0.008, (0.05, 0, 0.06), ENAMEL, rx=90),
            ball(0.1, (-0.2, 0.0, 0.0), NAVY, sz=0.45), box(0.12, 0.08, 0.015, (-0.2, -0.12, 0.0), NAVY)]


def runner(p):
    """A worn carpet runner laid down the waiting corridor, its edges frayed, a corner turned up, a coffee ring."""
    R1, R2, PATH = (0.42, 0.2, 0.17), (0.5, 0.26, 0.2), (0.34, 0.17, 0.15)
    parts = [box(2.4, 1.0, 0.012, (0, 0, 0), R1, bevel=0.004),
             box(2.2, 0.8, 0.004, (0, 0, 0.012), R2),
             box(2.0, 0.3, 0.003, (0.0, -0.02, 0.016), PATH),                                 # the boot-worn path
             box(0.5, 0.3, 0.003, (-0.55, 0.02, 0.019), (0.3, 0.16, 0.14), rz=8),             # a darker scuff
             cyl(0.08, 0.002, (0.62, 0.18, 0.016), (0.32, 0.2, 0.12), n=14),                  # the coffee ring
             cloth(0.3, 0.7, (-1.05, 0.05, 0.012), R1, thick=0.02, folds=0.03, seed=71),        # a ruck where it bunches
             box(0.3, 0.26, 0.016, (1.08, 0.36, 0.05), R1, rx=35, rz=12)]                     # the corner curling up
    for k in range(12):  # (the frayed fringe at both ends)
        y = -0.45 + 0.08 * k
        parts.append(box(0.07 + 0.02 * (k % 3), 0.012, 0.006, (-1.24, y, 0.0), (0.75, 0.66, 0.5), rz=(k % 5 - 2) * 12))
        if k < 10:
            parts.append(box(0.07 + 0.02 * ((k + 1) % 3), 0.012, 0.006, (1.24, y, 0.0), (0.75, 0.66, 0.5), rz=(k % 4 - 2) * 10))
    return parts


MODELS = {"runner": runner,"floor_lamp": floor_lamp, "waiting_chair": waiting_chair, "footlocker_mail": footlocker_mail,
          "waiting_kit": waiting_kit, "ration_crate": ration_crate, "bench_mug": bench_mug}
