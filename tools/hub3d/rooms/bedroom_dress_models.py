"""The bedrooms' new props (tools/hub3d/rooms/bedroom_<n>_dress.json), with the QUARTERS corridor's models
(rooms/quarters_dress_models.py) too. Built by tools/blender/hub3d_dress.py with tools/blender/dresslib.py: metres,
round the origin on the floor, facing south (-Y). Wall pieces stand on their origin at the wall's face, a hair proud."""
import math
import os
import runpy

from dresslib import ball, box, cloth, cyl, plane, torus, tube

MODELS = dict(runpy.run_path(os.path.join(os.path.dirname(os.path.abspath(__file__)), "quarters_dress_models.py"))["MODELS"])
Q = runpy.run_path(os.path.join(os.path.dirname(os.path.abspath(__file__)), "quarters_dress_models.py"))
OLIVE, STEEL, DARK, WOOD, CANVAS, WHITE, RED, BLUE, NAVY, TAN, GREEN, TERRA, CREAM, BLACK, BROWN = (
    Q["OLIVE"], Q["STEEL"], Q["DARK"], Q["WOOD"], Q["CANVAS"], Q["WHITE"], Q["RED"], Q["BLUE"], Q["NAVY"], Q["TAN"],
    Q["GREEN"], Q["TERRA"], Q["CREAM"], Q["BLACK"], Q["BROWN"])


def duffel(p):
    """A regulation olive duffel bag, packed full, its strap loose, a name stencilled on it."""
    return [cyl(0.2, 0.75, (-0.37, 0, 0.2), OLIVE, ry=90, n=18), ball(0.2, (-0.37, 0, 0.2), OLIVE, sx=0.3),
            ball(0.2, (0.38, 0, 0.2), OLIVE, sx=0.3), tube([(-0.3, -0.18, 0.3), (0.0, -0.32, 0.05), (0.3, -0.2, 0.3)], 0.015, BROWN)]


def boots_pair(p):
    """A pair of boots side by side, laced and polished, toes aligned (the issue room) or kicked off (`messy`)."""
    parts = []
    for x, rz in ((-0.08, 0.0), (0.08, 0.0)) if not p.get("messy") else ((-0.1, 25.0), (0.12, -40.0)):
        b = [box(0.11, 0.3, 0.05, (0, -0.03, 0), BLACK, bevel=0.025), ball(0.055, (0, -0.15, 0.04), BLACK, sz=0.7),
             box(0.1, 0.12, 0.16, (0, 0.06, 0.03), BLACK, bevel=0.03)]
        for o in b:
            o.location.x += x
            o.rotation_euler = (0, 0, math.radians(rz))
        parts += b
    return parts


def folded_stack(p):
    """A folded spare blanket squared off like a parade ground, a pillowcase on top."""
    return [box(0.55, 0.4, 0.12, (0, 0, 0), p.get("col", (0.35, 0.38, 0.45)), bevel=0.02),
            box(0.5, 0.3, 0.04, (0, -0.02, 0.12), WHITE, bevel=0.01)]


def manuals(p):
    """A stack of thick maintenance manuals with coloured tabs, a highlighter, a framed family photo leaning beside."""
    parts = []
    for k, c in enumerate([(0.2, 0.3, 0.45), (0.55, 0.15, 0.12), (0.2, 0.32, 0.22), (0.85, 0.82, 0.7)]):
        parts.append(box(0.3, 0.22, 0.05, (0, 0, 0.05 * k), c, rz=(-1) ** k * 4))
    parts += [box(0.12, 0.015, 0.015, (0.05, -0.12, 0.2), (0.9, 0.9, 0.2), rz=20),
              box(0.13, 0.02, 0.17, (0.28, 0.02, 0), DARK, rx=-12), plane(0.1, 0.13, (0.28, -0.005, 0.09), (0.75, 0.62, 0.5), rx=78)]
    return parts


def welcome_box(p):
    """An unopened welcome package: a cardboard box with a printed squadron crest and a ribbon, the paperwork on top."""
    return [box(0.45, 0.35, 0.28, (0, 0, 0), TAN, bevel=0.01), box(0.46, 0.04, 0.29, (0, 0, 0), RED),
            box(0.04, 0.36, 0.29, (0, 0, 0), RED), plane(0.2, 0.28, (0.08, -0.03, 0.285), WHITE, rx=0, rz=10)]


def weight_bench(p):
    """A small padded weight bench, a dumbbell rack beside it with three pairs, a kettlebell, gloves on the pad."""
    parts = [box(0.32, 1.1, 0.06, (0, 0, 0.4), (0.15, 0.15, 0.18), bevel=0.02), box(0.06, 0.06, 0.4, (0, -0.4, 0), STEEL),
             box(0.06, 0.06, 0.4, (0, 0.4, 0), STEEL), box(0.4, 0.06, 0.04, (0, -0.4, 0), STEEL), box(0.4, 0.06, 0.04, (0, 0.4, 0), STEEL),
             box(0.25, 0.6, 0.04, (0.45, 0, 0.3), STEEL), box(0.04, 0.04, 0.3, (0.45, -0.28, 0), DARK), box(0.04, 0.04, 0.3, (0.45, 0.28, 0), DARK)]
    for k in range(3):
        y = -0.2 + 0.2 * k
        parts += [cyl(0.05 + 0.01 * k, 0.05, (0.38, y, 0.34), BLACK, ry=90), cyl(0.05 + 0.01 * k, 0.05, (0.52, y, 0.34), BLACK, ry=90)]
    parts += [ball(0.11, (-0.45, -0.3, 0.11), BLACK), torus(0.06, 0.018, (-0.45, -0.3, 0.24), BLACK, rx=90),
              box(0.12, 0.1, 0.03, (0.0, -0.2, 0.46), (0.5, 0.15, 0.12), rz=20)]
    return parts


def gym_desk(p):
    """On the desk: a protein tub, two shaker bottles, a stopwatch, a taped training notebook."""
    return [cyl(0.08, 0.2, (-0.25, 0.05, 0), WHITE), cyl(0.085, 0.03, (-0.25, 0.05, 0.2), (0.2, 0.4, 0.7)),
            cyl(0.045, 0.2, (-0.08, -0.05, 0), (0.6, 0.85, 0.9), r2=0.04), cyl(0.045, 0.2, (0.02, 0.06, 0), (0.95, 0.5, 0.2), r2=0.04),
            plane(0.2, 0.26, (0.18, -0.04, 0.003), (0.85, 0.82, 0.7), rx=0, rz=-10), cyl(0.03, 0.015, (0.3, 0.1, 0), (0.85, 0.2, 0.15))]


def towel_chair(p):
    return [cloth(0.36, 0.5, (0, 0, 0), WHITE, thick=0.02, folds=0.025, seed=61, drape=("s", 0.35))]


def shoes(p):
    """Running shoes kicked off, laces loose."""
    parts = []
    for x, rz in ((-0.08, 15), (0.1, -30)):
        b = [box(0.1, 0.27, 0.07, (0, 0, 0), (0.85, 0.85, 0.88), bevel=0.03), box(0.1, 0.27, 0.025, (0, 0, 0), (0.95, 0.4, 0.2), bevel=0.01)]
        for o in b:
            o.location.x += x
            o.rotation_euler = (0, 0, math.radians(rz))
        parts += b
    return parts


def schedule(p):
    """Papers pinned to the wall: a training schedule with ticked days, a photo of a race."""
    return [plane(0.28, 0.38, (0, -0.012, 0.19), (0.92, 0.9, 0.82)), plane(0.16, 0.12, (0.24, -0.013, 0.26), (0.5, 0.6, 0.75))]


def amp(p):
    """A small guitar practice amp (black tolex, a cloth grille, knobs), a coiled instrument cable, pedals."""
    return [box(0.42, 0.25, 0.38, (0, 0, 0), (0.1, 0.1, 0.11), bevel=0.02), box(0.36, 0.02, 0.26, (0, -0.125, 0.04), (0.3, 0.28, 0.24)),
            box(0.36, 0.02, 0.05, (0, -0.12, 0.31), (0.75, 0.7, 0.55)), torus(0.12, 0.01, (0.35, -0.2, 0.01), BLACK),
            torus(0.08, 0.01, (0.4, -0.25, 0.02), BLACK), box(0.14, 0.09, 0.05, (-0.38, -0.3, 0), (0.85, 0.3, 0.15), rz=10),
            box(0.14, 0.09, 0.05, (-0.2, -0.36, 0), (0.25, 0.6, 0.35), rz=-6),
            tube([(0.2, -0.13, 0.15), (0.35, -0.35, 0.0), (0.0, -0.45, 0.0), (-0.3, -0.32, 0.03)], 0.008, BLACK)]


def music_stand(p):
    """A wire music stand with handwritten sheet music, a pencil, a dish of picks on a stool beside it."""
    parts = [cyl(0.012, 0.95, (0, 0, 0), DARK), box(0.42, 0.02, 0.3, (0, 0, 0.9), DARK, rx=-25),
             plane(0.4, 0.28, (0, -0.02, 1.05), (0.95, 0.93, 0.85), rx=65)]
    for a in (90, 210, 330):
        parts.append(box(0.25, 0.02, 0.02, (0.11 * math.cos(math.radians(a)), 0.11 * math.sin(math.radians(a)), 0.0), DARK, rz=a))
    return parts


def draped_blanket(p):
    """A blanket thrown back carelessly on the bed, hanging over its side, a pillow askew."""
    return [cloth(p.get("w", 0.9), p.get("d", 1.0), (0, 0, 0), p.get("col", (0.55, 0.32, 0.3)), thick=0.04, folds=0.05,
                  seed=p.get("seed", 71), drape=(p.get("side", "w"), 0.35))]


def flyers(p):
    """Concert flyers and a set list taped to the wall, overlapping."""
    return [plane(0.22, 0.3, (-0.15, -0.012, 0.15), (0.9, 0.4, 0.25), rz=0), plane(0.22, 0.3, (0.1, -0.013, 0.2), (0.25, 0.3, 0.6)),
            plane(0.2, 0.26, (0.3, -0.014, 0.1), (0.95, 0.9, 0.7))]


def headphones_desk(p):
    """Big headphones on the desk, a portable recorder, scribbled lyrics, a mug of picks."""
    return [torus(0.08, 0.02, (-0.1, 0, 0.02), BLACK, rx=80), box(0.08, 0.14, 0.03, (0.1, -0.05, 0), DARK),
            plane(0.22, 0.28, (0.25, 0.0, 0.003), (0.92, 0.9, 0.8), rx=0, rz=12), cyl(0.04, 0.09, (-0.3, 0.05, 0), (0.85, 0.3, 0.2))]


MODELS.update({"duffel": duffel, "boots_pair": boots_pair, "folded_stack": folded_stack, "manuals": manuals,
               "welcome_box": welcome_box, "weight_bench": weight_bench, "gym_desk": gym_desk, "towel_chair": towel_chair,
               "shoes": shoes, "schedule": schedule, "amp": amp, "music_stand": music_stand, "draped_blanket": draped_blanket,
               "flyers": flyers, "headphones_desk": headphones_desk})


def photo_cards(p):
    """Idol photo cards and a concert ticket pinned in a cluster on the wall / board."""
    parts = []
    for k, (x, z, c) in enumerate([(-0.18, 0.1, (0.95, 0.75, 0.8)), (-0.06, 0.16, (0.7, 0.8, 0.95)), (0.07, 0.08, (0.95, 0.85, 0.6)),
                                    (0.2, 0.15, (0.9, 0.6, 0.75)), (0.0, -0.04, (0.95, 0.95, 0.9))]):
        parts.append(plane(0.1, 0.14, (x, -0.012 - 0.001 * k, 0.2 + z), c))
    parts.append(plane(0.2, 0.07, (0.15, -0.018, 0.08), (0.95, 0.4, 0.5)))
    return parts


def idol_desk(p):
    """A mug of glow sticks, a stack of fan-club magazines, a small plush mascot, a light stick, a framed signed photo."""
    return [cyl(0.045, 0.09, (-0.25, 0.0, 0), (0.95, 0.6, 0.75)), cyl(0.008, 0.2, (-0.26, 0.0, 0.05), (0.4, 1.0, 0.6), ry=8),
            cyl(0.008, 0.2, (-0.23, 0.02, 0.05), (1.0, 0.4, 0.8), ry=-10), cyl(0.008, 0.2, (-0.25, -0.02, 0.05), (0.5, 0.7, 1.0), ry=4),
            box(0.22, 0.28, 0.06, (0.0, 0.02, 0), (0.95, 0.7, 0.8), rz=8), box(0.22, 0.28, 0.03, (0.01, 0.0, 0.06), (0.6, 0.75, 0.95), rz=-4),
            ball(0.06, (0.22, 0.0, 0.06), (0.95, 0.85, 0.5)), ball(0.04, (0.22, 0.0, 0.15), (0.95, 0.85, 0.5)),
            box(0.13, 0.02, 0.17, (0.38, 0.05, 0), (0.95, 0.75, 0.85), rx=-12)]


def magazine_stack(p):
    """A teetering stack of magazines on the floor, one open on top, a pair of headphones on it."""
    parts = []
    for k in range(6):
        parts.append(box(0.24, 0.32, 0.03, (0.01 * (-1) ** k, 0, 0.03 * k), [(0.95, 0.6, 0.7), (0.5, 0.7, 0.95), (0.95, 0.9, 0.6)][k % 3], rz=(-1) ** k * 5))
    parts += [plane(0.42, 0.3, (0, 0, 0.19), (0.95, 0.92, 0.85), rx=0, rz=12), torus(0.08, 0.018, (0.05, 0.02, 0.22), (0.95, 0.5, 0.7), rx=80)]
    return parts


def home_desk(p):
    """Framed family photos, a tea mug, letters tied with string, a child's drawing, a small repaired ceramic keepsake."""
    return [box(0.15, 0.02, 0.19, (-0.28, 0.06, 0), (0.55, 0.38, 0.2), rx=-12), box(0.12, 0.02, 0.15, (-0.12, 0.08, 0), (0.75, 0.7, 0.55), rx=-12),
            cyl(0.045, 0.09, (0.05, -0.08, 0), (0.85, 0.85, 0.8)), box(0.2, 0.12, 0.05, (0.22, 0.04, 0), CREAM, rz=10),
            plane(0.2, 0.26, (0.3, -0.1, 0.003), (0.95, 0.95, 0.88), rx=0, rz=-15), ball(0.05, (-0.02, 0.06, 0.05), (0.4, 0.6, 0.75), sz=1.3)]


def knitted_throw(p):
    return [cloth(0.8, 0.6, (0, 0, 0), (0.75, 0.5, 0.3), thick=0.05, folds=0.035, seed=81, drape=(p.get("side", "e"), 0.3))]


def slippers(p):
    return [box(0.1, 0.24, 0.05, (-0.07, 0, 0), (0.5, 0.35, 0.3), bevel=0.02, rz=12), box(0.1, 0.24, 0.05, (0.08, -0.02, 0), (0.5, 0.35, 0.3), bevel=0.02, rz=-8)]


def pennant(p):
    """A faded hometown pennant pinned to the wall."""
    return [plane(0.5, 0.18, (0, -0.012, 0.2), (0.6, 0.15, 0.15))]


def mech_desk(p):
    """A half-built mech model kit on a green cutting mat, sprues, a craft knife, paint pots, tweezers, decal sheets."""
    return [plane(0.45, 0.32, (0, 0, 0.003), (0.25, 0.5, 0.3), rx=0), box(0.07, 0.06, 0.16, (-0.05, 0.02, 0.0), (0.7, 0.72, 0.75)),
            ball(0.04, (-0.05, 0.02, 0.2), (0.7, 0.72, 0.75)), box(0.03, 0.03, 0.1, (0.01, 0.02, 0.06), (0.7, 0.72, 0.75), ry=40),
            box(0.18, 0.12, 0.012, (0.15, -0.06, 0.003), (0.8, 0.8, 0.78), rz=-15), box(0.12, 0.012, 0.012, (0.12, 0.1, 0.004), (0.85, 0.85, 0.2), rz=30),
            cyl(0.018, 0.03, (-0.22, -0.1, 0), (0.8, 0.2, 0.2)), cyl(0.018, 0.03, (-0.18, -0.12, 0), (0.2, 0.4, 0.8)),
            cyl(0.018, 0.03, (-0.22, -0.14, 0), (0.85, 0.85, 0.85)), cyl(0.018, 0.03, (-0.26, -0.12, 0), (0.25, 0.25, 0.25))]


def kit_boxes(p):
    """A stack of mech model-kit boxes with bright box art, the top one open with sprues inside."""
    parts = []
    for k, c in enumerate([(0.2, 0.3, 0.6), (0.7, 0.2, 0.2), (0.85, 0.85, 0.85)]):
        parts.append(box(0.42 - 0.04 * k, 0.28, 0.09, (0.01 * k, 0, 0.09 * k), c, rz=(-1) ** k * 6))
    parts.append(box(0.3, 0.2, 0.012, (0.0, 0.0, 0.28), (0.75, 0.75, 0.75)))
    return parts


def plant_cluster(p):
    """Hardy plants in mismatched salvaged containers (a helmet, a tin, an ammo box), a watering bottle."""
    return [cyl(0.1, 0.16, (-0.2, 0, 0), (0.55, 0.57, 0.6)), ball(0.15, (-0.2, 0, 0.3), (0.3, 0.55, 0.25), sz=0.9),
            ball(0.12, (0.05, -0.05, 0.1), (0.4, 0.42, 0.3), sz=0.6), ball(0.11, (0.05, -0.05, 0.26), (0.25, 0.5, 0.22)),
            box(0.22, 0.14, 0.12, (0.28, 0.05, 0), OLIVE), ball(0.09, (0.24, 0.05, 0.2), (0.35, 0.6, 0.25)), ball(0.07, (0.33, 0.05, 0.22), (0.5, 0.65, 0.3)),
            cyl(0.04, 0.22, (0.1, -0.22, 0), (0.6, 0.8, 0.85), r2=0.025)]


def garden_desk(p):
    """Propagation jars with cuttings rooting in water, a botanical notebook with pressed leaves, a jar of pebbles,
    soil-stained gloves."""
    parts = []
    for k, x in enumerate((-0.28, -0.18, -0.08)):
        parts += [cyl(0.04, 0.12, (x, 0.05, 0), (0.75, 0.88, 0.9)), ball(0.04, (x, 0.05, 0.17), (0.3, 0.6, 0.25), sz=1.2)]
    parts += [box(0.24, 0.18, 0.025, (0.12, -0.04, 0), (0.45, 0.35, 0.2), rz=8), plane(0.08, 0.06, (0.1, -0.05, 0.027), (0.4, 0.6, 0.3), rx=0),
              cyl(0.045, 0.1, (0.32, 0.06, 0), (0.85, 0.85, 0.82)), box(0.14, 0.09, 0.03, (0.3, -0.12, 0), (0.55, 0.45, 0.3), rz=-20)]
    return parts


def map_rolls(p):
    """Rolled tactical maps standing in a crate, one unrolled on the floor weighed down with a helmet, a notebook."""
    parts = [box(0.34, 0.26, 0.3, (0, 0, 0), WOOD, bevel=0.01)]
    for k, (x, y) in enumerate([(-0.1, -0.05), (0.0, 0.06), (0.09, -0.04), (-0.04, 0.02)]):
        parts.append(cyl(0.035, 0.55 + 0.05 * k, (x, y, 0.05), (0.85, 0.8, 0.65), ry=(-1) ** k * 6))
    parts += [plane(0.5, 0.36, (0.45, -0.1, 0.003), (0.8, 0.78, 0.62), rx=0, rz=8), ball(0.13, (0.55, -0.05, 0.12), (0.3, 0.33, 0.25), sz=0.9),
              box(0.16, 0.12, 0.02, (0.3, -0.25, 0.0), (0.2, 0.2, 0.22), rz=-10)]
    return parts


def lucky_charm(p):
    """Mission patches and a lucky charm pinned up: a row of embroidered patches and a little hanging talisman."""
    parts = []
    for k, c in enumerate([(0.6, 0.15, 0.15), (0.2, 0.3, 0.55), (0.8, 0.65, 0.2), (0.2, 0.45, 0.25)]):
        parts.append(cyl(0.05, 0.01, (-0.18 + 0.12 * k, -0.012, 0.25), c, rx=90))
    parts += [tube([(0.3, -0.015, 0.35), (0.3, -0.015, 0.2)], 0.004, (0.6, 0.15, 0.12)), ball(0.03, (0.3, -0.02, 0.17), (0.85, 0.7, 0.2))]
    return parts


MODELS.update({"photo_cards": photo_cards, "idol_desk": idol_desk, "magazine_stack": magazine_stack, "home_desk": home_desk,
               "knitted_throw": knitted_throw, "slippers": slippers, "pennant": pennant, "mech_desk": mech_desk,
               "kit_boxes": kit_boxes, "plant_cluster": plant_cluster, "garden_desk": garden_desk, "map_rolls": map_rolls,
               "lucky_charm": lucky_charm})
