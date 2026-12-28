"""The QUARTERS corridor's new props (tools/hub3d/rooms/quarters_dress.json; built in Blender by
tools/blender/hub3d_dress.py with tools/blender/dresslib.py). Metres; each round its origin on the floor, facing south
(-Y, the camera). The shapes carry the silhouette and enough form for GPT's paint-over; the clay colours hint at the
materials."""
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
GREEN = (0.25, 0.5, 0.22)
TERRA = (0.62, 0.36, 0.22)
CREAM = (0.9, 0.84, 0.68)
BLACK = (0.08, 0.08, 0.09)
BROWN = (0.35, 0.22, 0.13)


def footlocker_game(p):
    """A battered olive footlocker used as a card table: a hand of cards dealt, a discard pile, two enamel mugs, a score
    pad with a pencil, snack wrappers, a half-built mech model kit on its sprue."""
    w, d, h = 1.0, 0.55, 0.45
    parts = [box(w, d, h, (0, 0, 0), OLIVE, bevel=0.03),
             box(w + 0.02, d + 0.02, 0.05, (0, 0, h - 0.05), OLIVE_D, bevel=0.01),       # the lid's lip
             box(0.12, 0.03, 0.06, (-0.3, -d / 2 - 0.01, h - 0.16), STEEL),               # latches
             box(0.12, 0.03, 0.06, (0.3, -d / 2 - 0.01, h - 0.16), STEEL),
             box(0.2, 0.04, 0.03, (-w / 2 - 0.02, 0, h - 0.2), DARK, rz=90),              # rope handles
             box(0.2, 0.04, 0.03, (w / 2 + 0.02, 0, h - 0.2), DARK, rz=90)]
    for k, (x, y, r) in enumerate([(-0.28, -0.08, 10), (-0.22, -0.1, -15), (-0.25, 0.06, 30), (0.0, 0.0, 5),
                                    (0.03, 0.02, 40), (0.25, 0.1, -20), (0.3, 0.08, 12)]):
        parts.append(plane(0.07, 0.1, (x, y, h + 0.003 + 0.002 * k), WHITE, rx=0, rz=r))
    parts += [cyl(0.045, 0.1, (0.38, -0.15, h), BLUE, r2=0.042), cyl(0.045, 0.1, (-0.4, 0.14, h), RED, r2=0.042),
              torus(0.03, 0.008, (0.43, -0.15, h + 0.06), BLUE, rx=90),
              plane(0.12, 0.16, (0.12, -0.14, h + 0.004), CREAM, rx=0, rz=-8),           # score pad
              box(0.14, 0.008, 0.008, (0.14, -0.06, h + 0.008), TAN, rz=25),             # pencil
              box(0.16, 0.12, 0.012, (0.32, 0.16, h), (0.75, 0.75, 0.7), rz=-12),        # model kit sprue
              box(0.05, 0.05, 0.1, (0.28, 0.17, h + 0.01), (0.6, 0.62, 0.66)),           # half-built model
              ball(0.03, (0.28, 0.17, h + 0.12), (0.6, 0.62, 0.66))]
    return parts


def stool(p):
    """A dented steel stool, a canvas seat pad (one has a jacket slung over it)."""
    r, h = 0.19, 0.46
    parts = [cyl(r, 0.05, (0, 0, h - 0.05), p.get("col", STEEL), n=18),
             cyl(r * 0.9, 0.02, (0, 0, h), CANVAS, n=18)]
    for a in (45, 165, 285):
        x, y = 0.13 * math.cos(math.radians(a)), 0.13 * math.sin(math.radians(a))
        parts.append(box(0.03, 0.03, h - 0.05, (x, y, 0), DARK, rx=6 * math.sin(math.radians(a)), ry=-6 * math.cos(math.radians(a))))
    parts.append(torus(0.12, 0.012, (0, 0, 0.18), DARK))
    if p.get("jacket"):
        parts.append(cloth(0.42, 0.34, (0, 0, h + 0.02), NAVY, folds=0.03, seed=4, drape=("s", 0.25)))
    return parts


def laundry(p):
    """Laundry waiting by the washroom: a plastic basket heaped with clothes, a stuffed canvas wash bag, a neat stack of
    folded towels on a folding chair with a uniform jacket over its back, rolled socks, a detergent tin."""
    parts = [box(0.6, 0.42, 0.32, (0, 0, 0), (0.42, 0.55, 0.62), bevel=0.04),           # basket
             cloth(0.56, 0.38, (0, 0, 0.3), (0.6, 0.62, 0.58), folds=0.05, seed=2),
             cloth(0.3, 0.25, (0.08, -0.05, 0.36), NAVY, folds=0.03, seed=5),
             ball(0.24, (0.62, -0.05, 0.2), CANVAS, sz=1.0, sx=0.9),                     # wash bag
             cyl(0.03, 0.05, (0.62, -0.05, 0.42), BROWN),                                 # its drawstring knot
             cyl(0.07, 0.15, (-0.42, -0.12, 0), (0.85, 0.5, 0.15)),                       # detergent tin
             ball(0.04, (-0.25, -0.26, 0.04), WHITE), ball(0.04, (-0.16, -0.3, 0.04), (0.6, 0.6, 0.6))]
    # the folding chair, west of the basket
    cx = -0.85
    parts += [box(0.42, 0.4, 0.03, (cx, 0, 0.44), STEEL),
              box(0.42, 0.03, 0.42, (cx, 0.2, 0.47), STEEL, rx=-8),
              box(0.03, 0.03, 0.46, (cx - 0.19, -0.17, 0), DARK), box(0.03, 0.03, 0.46, (cx + 0.19, -0.17, 0), DARK),
              box(0.03, 0.03, 0.9, (cx - 0.19, 0.2, 0), DARK), box(0.03, 0.03, 0.9, (cx + 0.19, 0.2, 0), DARK)]
    for k, c in enumerate([WHITE, (0.75, 0.82, 0.86), WHITE, (0.86, 0.7, 0.6)]):         # folded towels
        parts.append(box(0.34, 0.26, 0.05, (cx, -0.02, 0.47 + 0.05 * k), c, bevel=0.015, rz=(-1) ** k * 3))
    parts.append(cloth(0.46, 0.18, (cx, 0.24, 0.84), OLIVE, folds=0.02, seed=7, drape=("s", 0.35)))  # jacket over the back
    return parts


def drying_rack(p):
    """A folding clothes-drying rack: flight suits, T-shirts, socks pegged out, a towel; a dripping-dry flight suit."""
    w, h = 1.4, 1.25
    parts = []
    for x in (-w / 2, w / 2):
        parts += [box(0.03, 0.03, h, (x, -0.25, 0), STEEL, rx=-11), box(0.03, 0.03, h, (x, 0.25, 0), STEEL, rx=11)]
    for z, y in ((h - 0.02, 0.0), (0.85, -0.08), (0.85, 0.08)):
        parts.append(cyl(0.012, w, (-w / 2, y, z), STEEL, n=8, ry=90))
    parts += [cloth(0.5, 0.9, (-0.35, -0.02, h - 0.95), OLIVE, thick=0.02, folds=0.03, seed=11, rz=0),
              cloth(0.36, 0.6, (0.12, -0.02, h - 0.65), WHITE, thick=0.02, folds=0.02, seed=12),
              cloth(0.3, 0.55, (0.48, -0.02, h - 0.6), (0.75, 0.25, 0.22), thick=0.02, folds=0.02, seed=13)]
    for o in parts[-3:]:
        o.rotation_euler = (math.radians(90), 0, 0)
    for k, x in enumerate((-0.6, -0.5, 0.3, 0.38)):                                       # pegged socks
        parts.append(box(0.06, 0.02, 0.18, (x, -0.1, 0.66), (0.2, 0.2, 0.22) if k % 2 else WHITE))
    parts.append(box(0.62, 0.42, 0.26, (0.2, -0.45, 0), (0.42, 0.55, 0.62), bevel=0.03))  # an empty basket under it
    return parts


def tea_corner(p):
    """On the supply crates: an electric kettle, three odd mugs, tea tins, instant-noodle cups, a spoon jar, a thermos,
    a small radio whose cable trails down to a floor box."""
    return [cyl(0.09, 0.2, (-0.25, 0.05, 0), (0.85, 0.85, 0.82), r2=0.075),               # kettle
            box(0.03, 0.12, 0.14, (-0.16, 0.05, 0.04), DARK),                             # its handle
            cyl(0.02, 0.05, (-0.34, 0.05, 0.12), (0.85, 0.85, 0.82), ry=-50),             # spout
            cyl(0.11, 0.02, (-0.25, 0.05, 0), DARK),                                      # base
            cyl(0.04, 0.09, (-0.05, -0.08, 0), RED), cyl(0.04, 0.09, (0.05, -0.12, 0), (0.9, 0.85, 0.3)),
            cyl(0.04, 0.09, (0.0, 0.06, 0), WHITE),
            cyl(0.045, 0.12, (0.15, 0.12, 0), (0.25, 0.45, 0.35)), cyl(0.045, 0.12, (0.25, 0.12, 0), (0.6, 0.2, 0.25)),
            cyl(0.05, 0.08, (-0.12, -0.18, 0), WHITE, r2=0.06), cyl(0.05, 0.08, (0.12, -0.2, 0), (0.95, 0.75, 0.3), r2=0.06),
            cyl(0.035, 0.1, (0.3, -0.12, 0), (0.75, 0.75, 0.75)),                          # spoon jar
            cyl(0.045, 0.3, (0.42, 0.08, 0), (0.25, 0.32, 0.45)),                          # thermos
            box(0.28, 0.12, 0.17, (0.38, -0.12, 0), (0.45, 0.3, 0.18), bevel=0.01),       # radio
            cyl(0.004, 0.32, (0.48, -0.12, 0.17), STEEL, ry=-25),                          # antenna
            tube([(0.52, -0.06, 0.05), (0.58, -0.04, 0.0), (0.6, -0.1, -0.2), (0.62, -0.25, -0.45)], 0.008, BLACK)]


def folded_blanket(p):
    return [cloth(0.5, 0.42, (0, 0, 0), (0.55, 0.3, 0.22), thick=0.08, folds=0.015, seed=21),
            cloth(0.46, 0.38, (0.01, 0.0, 0.08), (0.58, 0.32, 0.24), thick=0.05, folds=0.012, seed=22),
            box(0.2, 0.14, 0.06, (0.1, -0.05, 0.13), (0.8, 0.78, 0.7), rz=12)]           # a paperback on top


def kit_bench(p):
    """Kit cleaning on the bench's end: a flight helmet, boot-polish tin and brushes, a rag, gloves."""
    return [ball(0.15, (0, 0, 0.13), (0.82, 0.8, 0.75), sz=0.95),                          # helmet shell
            box(0.22, 0.05, 0.08, (0, -0.13, 0.11), (0.2, 0.25, 0.3), rx=-20),             # its visor
            cyl(0.05, 0.03, (0.24, -0.06, 0), BLACK), box(0.12, 0.05, 0.04, (0.3, 0.06, 0), WOOD, rz=30),
            cloth(0.2, 0.16, (-0.24, -0.02, 0), (0.85, 0.82, 0.7), folds=0.02, seed=31),
            box(0.16, 0.09, 0.03, (-0.2, 0.1, 0), BROWN, rz=-20)]


def boots(p):
    """A pair of black combat boots seen from above: one standing (sole, toe cap, a short laced shaft, its open top),
    the other lying on its side, laces trailing."""
    parts = [box(0.12, 0.3, 0.05, (-0.08, -0.03, 0), BLACK, bevel=0.025),                 # standing: sole + foot
             ball(0.06, (-0.08, -0.15, 0.04), BLACK, sx=1.0, sy=1.1, sz=0.7),               # its toe cap
             box(0.11, 0.12, 0.14, (-0.08, 0.06, 0.03), BLACK, bevel=0.03),                 # its shaft
             cyl(0.04, 0.005, (-0.08, 0.06, 0.17), (0.2, 0.18, 0.16)),                      # the open top
             box(0.12, 0.3, 0.1, (0.1, 0.0, 0.0), BLACK, bevel=0.03, rz=-25, ry=80),         # lying on its side
             tube([(0.03, -0.08, 0.02), (-0.01, -0.16, 0.0), (0.04, -0.24, 0.0)], 0.006, (0.3, 0.25, 0.2))]
    return parts


def armchair(p):
    """A sagging second-hand armchair in faded green corduroy, a knitted throw over one arm, a standing lamp with a warm
    fabric shade beside it, a stack of books on the floor, a pair of slippers."""
    G = (0.3, 0.42, 0.3)
    parts = [box(0.8, 0.75, 0.42, (0, 0, 0), G, bevel=0.06),                               # base + seat
             cloth(0.6, 0.55, (0, -0.04, 0.42), (0.34, 0.47, 0.33), thick=0.1, folds=0.02, seed=41),   # seat cushion
             box(0.8, 0.2, 0.55, (0, 0.28, 0.4), G, bevel=0.07, rx=-10),                     # back
             box(0.16, 0.7, 0.26, (-0.36, 0, 0.4), G, bevel=0.06), box(0.16, 0.7, 0.26, (0.36, 0, 0.4), G, bevel=0.06),
             cloth(0.3, 0.5, (0.38, 0.0, 0.66), (0.75, 0.55, 0.35), thick=0.03, folds=0.02, seed=42, drape=("e", 0.3)),
             cyl(0.015, 1.0, (-0.62, 0.15, 0), DARK), cyl(0.15, 0.03, (-0.62, 0.15, 0), DARK),
             cyl(0.17, 0.22, (-0.62, 0.15, 0.95), (0.95, 0.75, 0.45), r2=0.11),               # the lamp's shade
             box(0.22, 0.16, 0.05, (0.6, -0.25, 0), (0.6, 0.2, 0.18), rz=8), box(0.2, 0.15, 0.05, (0.6, -0.25, 0.05), (0.25, 0.35, 0.55), rz=-5),
             box(0.21, 0.15, 0.04, (0.6, -0.25, 0.1), (0.85, 0.8, 0.65), rz=14),
             box(0.1, 0.22, 0.05, (-0.12, -0.55, 0), (0.55, 0.4, 0.35), bevel=0.02, rz=10),  # slippers
             box(0.1, 0.22, 0.05, (0.02, -0.58, 0), (0.55, 0.4, 0.35), bevel=0.02, rz=-6)]
    return parts


def parcel_trolley(p):
    """The mail trolley: a low wheeled cart heaped with parcels from home (brown paper, string, stamps), one box torn
    open with snacks and a handwritten letter sticking out, a sack of mail."""
    parts = [box(1.1, 0.6, 0.05, (0, 0, 0.18), STEEL), box(0.04, 0.04, 0.75, (-0.53, 0.28, 0.18), DARK),
             box(0.04, 0.04, 0.75, (-0.53, -0.28, 0.18), DARK), box(0.04, 0.6, 0.04, (-0.53, 0, 0.92), DARK)]
    for x, y in ((-0.45, -0.25), (0.45, -0.25), (-0.45, 0.25), (0.45, 0.25)):
        parts.append(cyl(0.07, 0.04, (x, y, 0.07), BLACK, rx=90))
    for k, (x, y, w, d, h, c) in enumerate([(-0.25, 0.1, 0.4, 0.3, 0.28, TAN), (0.15, 0.12, 0.35, 0.3, 0.2, (0.7, 0.58, 0.4)),
                                            (-0.05, -0.12, 0.3, 0.22, 0.18, (0.78, 0.66, 0.46)), (0.3, -0.12, 0.28, 0.24, 0.24, TAN)]):
        parts.append(box(w, d, h, (x, y, 0.23), c, bevel=0.01, rz=(-1) ** k * 6))
    parts += [box(0.3, 0.24, 0.12, (-0.05, -0.12, 0.41), (0.78, 0.66, 0.46)),                # the torn-open box's flaps
              plane(0.12, 0.16, (-0.02, -0.14, 0.5), CREAM, rx=60), ball(0.03, (-0.1, -0.12, 0.45), RED),
              ball(0.25, (0.62, 0.0, 0.2), CANVAS, sz=0.8)]                                   # the mail sack
    return parts


def fitness(p):
    """A workout spot someone uses every morning: a worn blue exercise mat, a pair of dumbbells, a kettlebell, a skipping
    rope coiled on the mat, a water bottle, a towel."""
    return [box(1.0, 1.8, 0.02, (0, 0, 0), (0.25, 0.38, 0.58), bevel=0.005),
            cyl(0.03, 0.3, (-0.28, -0.6, 0.06), STEEL, ry=90), cyl(0.07, 0.06, (-0.3, -0.6, 0.0), DARK, rx=0),
            cyl(0.07, 0.06, (0.02, -0.6, 0.0), DARK),
            cyl(0.03, 0.3, (0.32, -0.45, 0.06), STEEL, ry=90), cyl(0.07, 0.06, (0.3, -0.45, 0.0), DARK), cyl(0.07, 0.06, (0.62, -0.45, 0.0), DARK),
            ball(0.12, (0.62, 0.5, 0.12), BLACK, sz=0.9), torus(0.07, 0.02, (0.62, 0.5, 0.25), BLACK, rx=90),
            torus(0.14, 0.008, (-0.2, 0.35, 0.03), (0.75, 0.2, 0.2)), cyl(0.04, 0.22, (0.6, -0.9, 0.0), (0.4, 0.75, 0.85)),
            cloth(0.4, 0.25, (-0.15, 0.75, 0.02), WHITE, thick=0.02, folds=0.02, seed=51)]


def magazine_crate(p):
    """A small wooden crate of old magazines and comics, a few fanned out on top, one open."""
    parts = [box(0.5, 0.36, 0.3, (0, 0, 0), WOOD, bevel=0.015)]
    for k, (c, r) in enumerate([(BLUE, 5), (RED, -12), ((0.9, 0.75, 0.3), 20), (WHITE, -3)]):
        parts.append(plane(0.22, 0.28, (-0.12 + 0.09 * k, 0.0, 0.3 + 0.006 * k), c, rx=0, rz=r))
    parts.append(plane(0.4, 0.28, (0.05, -0.32, 0.005), (0.85, 0.82, 0.75), rx=0, rz=15))   # one open on the floor
    return parts


def guitar(p):
    """An acoustic guitar leaning on the wall, a strap, a capo."""
    t = math.radians(-14)
    parts = [ball(0.2, (0, 0, 0.22), (0.72, 0.45, 0.2), sy=0.35), ball(0.15, (0, 0, 0.5), (0.72, 0.45, 0.2), sy=0.35),
             cyl(0.045, 0.012, (0, -0.07, 0.3), BLACK, rx=90),                              # sound hole
             box(0.06, 0.04, 0.55, (0, 0, 0.62), BROWN), box(0.09, 0.05, 0.16, (0, 0, 1.15), BROWN),
             tube([(-0.1, -0.05, 0.1), (-0.2, -0.08, 0.6), (-0.04, -0.04, 1.1)], 0.012, (0.6, 0.15, 0.12))]
    for o in parts:  # (leaning back toward the wall: about the foot)
        x, y, z = o.location
        o.location = (x, y + z * math.sin(-t) * 0.6, z * math.cos(t))
        o.rotation_euler = (o.rotation_euler[0] + t * 0.6, o.rotation_euler[1], o.rotation_euler[2])
    return parts


def nook_table(p):
    """A small ammo crate used as a side table on the nook's rug: a mug, a dog-eared paperback, headphones, a portable
    music player, a candle in a jar."""
    return [box(0.5, 0.34, 0.36, (0, 0, 0), OLIVE, bevel=0.02),
            box(0.08, 0.03, 0.05, (0, -0.18, 0.2), STEEL),
            cyl(0.045, 0.09, (-0.13, -0.04, 0.36), (0.9, 0.85, 0.3)),
            box(0.18, 0.13, 0.03, (0.08, 0.05, 0.36), (0.75, 0.3, 0.25), rz=18),
            torus(0.07, 0.015, (0.12, -0.08, 0.4), BLACK, rx=70),
            box(0.06, 0.1, 0.02, (-0.05, 0.1, 0.36), DARK),
            cyl(0.03, 0.06, (0.19, 0.1, 0.36), (0.95, 0.8, 0.5))]


def cutting(p):
    """A cutting someone is raising: a small plant in a mismatched pot (a dented tin), a watering bottle beside it."""
    return [cyl(0.09, 0.16, (0, 0, 0), p.get("pot", TERRA), r2=0.11), cyl(0.1, 0.02, (0, 0, 0.16), BROWN),
            ball(0.13, (0, 0, 0.32), GREEN, sz=0.8), ball(0.08, (0.07, -0.03, 0.42), (0.3, 0.6, 0.25)),
            cyl(0.04, 0.22, (0.17, -0.06, 0), (0.6, 0.8, 0.85), r2=0.025)]


def boot_rack(p):
    """A long low steel boot cabinet against the wall: two open shelves of boots and trainers, a pair of flip-flops,
    a folded towel and a can of boot polish on top, a wash bag hanging off its end."""
    L = 1.5
    parts = [box(0.5, L, 0.04, (0, 0, 0.24), STEEL),
             box(0.5, L, 0.04, (0, 0, 0.02), DARK)]
    for y in (-L / 2 + 0.03, L / 2 - 0.03, 0.0):
        parts.append(box(0.5, 0.04, 0.3, (0, y, 0.02), DARK))
    for k, (y, c) in enumerate([(-0.55, BLACK), (-0.25, BLACK), (0.1, (0.85, 0.85, 0.88)), (0.45, BROWN)]):
        for dx in (-0.07, 0.07):
            parts.append(box(0.1, 0.25, 0.1, (dx, y, 0.27), c, bevel=0.03, rz=90))
    for k, (y, c) in enumerate([(-0.4, BLACK), (0.25, (0.6, 0.62, 0.65)), (0.55, BLACK)]):
        for dx in (-0.07, 0.07):
            parts.append(box(0.1, 0.25, 0.1, (dx, y, 0.06), c, bevel=0.03, rz=90))
    parts += [box(0.3, 0.26, 0.08, (0, 0.62, 0.28), WHITE, bevel=0.02), cyl(0.05, 0.08, (0.12, -0.15, 0.28), BLACK),
              box(0.3, 0.12, 0.02, (-0.05, -0.15, 0.28), (0.3, 0.55, 0.75), rz=10),
              ball(0.12, (0.0, -L / 2 - 0.1, 0.2), (0.35, 0.45, 0.5), sz=1.3)]
    return parts


MODELS = {"footlocker_game": footlocker_game, "stool": stool, "laundry": laundry, "drying_rack": drying_rack,
          "tea_corner": tea_corner, "folded_blanket": folded_blanket, "kit_bench": kit_bench, "boots": boots,
          "magazine_crate": magazine_crate, "guitar": guitar, "nook_table": nook_table, "cutting": cutting,
          "armchair": armchair, "boot_rack": boot_rack, "parcel_trolley": parcel_trolley, "fitness": fitness}
