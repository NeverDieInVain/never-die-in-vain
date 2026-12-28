"""The HANGAR's new props: maintenance-crew scenes for the NW yard and the long aisles (tools/hub3d/rooms/hangar_dress.json;
built in Blender by tools/blender/hub3d_dress.py with tools/blender/dresslib.py; GPT's plan:
docs/media/rooms3d/hangar/rearrange/plan.md). Metres, real size (the config's "scale" sizes them to the painting), round
the origin on the floor, facing south (-Y, the camera)."""
import math
from dresslib import ball, box, cloth, cyl, plane, torus, tube

OLIVE = (0.33, 0.37, 0.22)
OLIVE_D = (0.24, 0.27, 0.16)
STEEL = (0.55, 0.57, 0.6)
STEEL_D = (0.35, 0.37, 0.4)
DARK = (0.12, 0.13, 0.15)
RED = (0.62, 0.16, 0.12)
YELLOW = (0.85, 0.65, 0.15)
ORANGE = (0.85, 0.42, 0.12)
WHITE = (0.88, 0.87, 0.82)
CREAM = (0.88, 0.82, 0.66)
NAVY = (0.16, 0.2, 0.32)
BLUE = (0.22, 0.3, 0.5)
BROWN = (0.4, 0.26, 0.15)
RAG = (0.55, 0.5, 0.42)
BLACK = (0.07, 0.07, 0.08)
SCORCH = (0.2, 0.18, 0.17)
GREY = (0.5, 0.52, 0.55)


def folding_chair(x, y, rz=0.0, col=STEEL):
    a = math.radians(rz)
    bx, by = x - 0.2 * math.sin(a), y + 0.2 * math.cos(a)
    return [box(0.42, 0.4, 0.03, (x, y, 0.44), col, rz=rz),
            box(0.42, 0.03, 0.4, (bx, by, 0.47), col, rx=-8, rz=rz),
            box(0.03, 0.03, 0.46, (x - 0.19, y - 0.17, 0), DARK, rz=rz), box(0.03, 0.03, 0.46, (x + 0.19, y - 0.17, 0), DARK, rz=rz),
            box(0.03, 0.03, 0.88, (bx - 0.19, by, 0), DARK, rz=rz), box(0.03, 0.03, 0.88, (bx + 0.19, by, 0), DARK, rz=rz)]


def break_corner(p):
    """The night crew's break spot: a supply crate for a table with a thermos, enamel mugs, ration wrappers and a
    battered radio; two mismatched folding chairs, a maintenance jacket slung over one."""
    parts = [box(0.8, 0.55, 0.5, (0, 0, 0), OLIVE, bevel=0.03),
             box(0.82, 0.57, 0.04, (0, 0, 0.5), OLIVE_D, bevel=0.01),
             cyl(0.05, 0.3, (-0.25, 0.1, 0.54), (0.2, 0.35, 0.3)),                       # thermos
             cyl(0.04, 0.09, (-0.08, -0.12, 0.54), WHITE), torus(0.025, 0.007, (-0.035, -0.12, 0.6), WHITE, rx=90),
             cyl(0.04, 0.09, (0.1, 0.05, 0.54), BLUE),
             plane(0.12, 0.08, (0.05, -0.15, 0.545), (0.75, 0.6, 0.3), rx=0, rz=20),         # ration wrappers
             plane(0.1, 0.07, (0.18, -0.12, 0.545), (0.7, 0.2, 0.15), rx=0, rz=-30),
             box(0.26, 0.11, 0.16, (0.24, 0.12, 0.54), BROWN, bevel=0.01),               # radio
             cyl(0.004, 0.3, (0.32, 0.12, 0.7), STEEL, ry=-20)]
    parts += folding_chair(-0.75, 0.0, rz=-80) + folding_chair(0.72, 0.15, rz=95, col=(0.4, 0.45, 0.5))
    parts.append(cloth(0.5, 0.2, (-0.95, 0.0, 0.88), NAVY, folds=0.02, seed=3, drape=("s", 0.4), rz=-80))  # jacket
    return parts


def tool_trolley(p):
    """A red rolling tool cabinet left half open near the gantry: drawers, a torque wrench and a grease gun on top,
    work gloves, a clipboard."""
    w, d, h = 0.7, 0.45, 0.85
    parts = [box(w, d, h, (0, 0, 0.08), RED, bevel=0.02)]
    for k in range(4):
        z = 0.15 + k * 0.18
        parts.append(box(w - 0.06, 0.02, 0.012, (0, -d / 2 - 0.005, z + 0.13), STEEL))
    parts.append(box(w - 0.06, 0.3, 0.12, (0, -d / 2 - 0.12, 0.62), RED, bevel=0.01))     # the open drawer
    for x in (-0.28, 0.28):
        for y in (-0.17, 0.17):
            parts.append(cyl(0.04, 0.08, (x, y, 0), DARK, n=10))
    parts += [box(0.5, 0.04, 0.03, (-0.05, 0.05, h + 0.08), STEEL, rz=15),                # torque wrench
              cyl(0.045, 0.28, (0.2, -0.08, h + 0.08), (0.75, 0.6, 0.2), ry=90),         # grease gun
              cloth(0.16, 0.14, (-0.2, -0.12, h + 0.08), YELLOW, folds=0.01, seed=4, thick=0.03),
              plane(0.22, 0.3, (0.0, 0.12, h + 0.09), CREAM, rx=0, rz=-10),             # clipboard
              tube([(w / 2, 0.0, 0.5), (w / 2 + 0.15, -0.1, 0.25), (w / 2 + 0.3, -0.2, 0.0), (w / 2 + 0.6, -0.15, 0.0)], 0.015, BLACK)]
    return parts


def actuator_repair(p):
    """A TSF knee actuator on a low wheeled cradle, its inspection panel open, a parts tray, oily rags and an angled work
    lamp: a careful rebuild paused mid-shift."""
    parts = [box(1.6, 0.9, 0.18, (0, 0, 0.1), YELLOW, bevel=0.02)]                          # the cradle
    for x in (-0.65, 0.65):
        for y in (-0.35, 0.35):
            parts.append(cyl(0.07, 0.1, (x, y, 0), DARK, n=10))
    parts += [cyl(0.35, 1.2, (0, 0, 0.55), GREY, n=20, ry=90),                                # actuator drum
              cyl(0.26, 0.3, (0.7, 0, 0.55), STEEL_D, n=16, ry=90),
              box(0.5, 0.06, 0.4, (-0.1, -0.33, 0.45), STEEL_D, rx=-35),                      # opened panel
              tube([(-0.6, -0.1, 0.8), (-0.8, -0.3, 0.6), (-0.95, -0.35, 0.3)], 0.025, BLACK),  # hydraulic hoses
              tube([(-0.6, 0.1, 0.75), (-0.85, 0.0, 0.5), (-1.0, -0.1, 0.28)], 0.025, (0.5, 0.15, 0.1)),
              box(0.6, 0.35, 0.08, (-0.2, -0.85, 0), STEEL, bevel=0.01),                      # parts tray
              cyl(0.05, 0.04, (-0.35, -0.85, 0.08), GREY), cyl(0.04, 0.05, (-0.2, -0.9, 0.08), STEEL_D),
              box(0.12, 0.05, 0.04, (-0.05, -0.8, 0.08), GREY),
              cloth(0.28, 0.2, (0.35, -0.75, 0), RAG, folds=0.02, seed=5, thick=0.03),          # rags
              cloth(0.2, 0.18, (0.6, -0.6, 0), (0.3, 0.27, 0.24), folds=0.02, seed=6, thick=0.03),
              cyl(0.18, 0.04, (1.1, 0.3, 0), DARK),                                          # work lamp
              tube([(1.1, 0.3, 0.04), (1.1, 0.3, 1.0), (0.85, 0.2, 1.3)], 0.02, DARK),
              cyl(0.12, 0.15, (0.8, 0.18, 1.18), YELLOW, r2=0.06, ry=120)]
    return parts


def cable_test(p):
    """A diagnostic box on a folding stool's neighbour: the box with its readouts, two heavy cables coiled loosely
    beside it (one running off toward the gantry), insulated gloves, a small folding stool."""
    parts = [box(0.5, 0.35, 0.35, (0, 0, 0), (0.3, 0.33, 0.3), bevel=0.02),
             plane(0.2, 0.12, (-0.08, -0.176, 0.2), (0.3, 0.7, 0.5), rx=90),
             cyl(0.02, 0.02, (0.12, -0.18, 0.22), RED, rx=90), cyl(0.02, 0.02, (0.17, -0.18, 0.22), YELLOW, rx=90),
             torus(0.32, 0.035, (0.65, 0.05, 0.035), BLACK), torus(0.25, 0.035, (0.65, 0.05, 0.1), BLACK),
             torus(0.28, 0.035, (-0.6, -0.2, 0.035), ORANGE),
             tube([(0.25, 0.05, 0.15), (0.4, 0.05, 0.05), (0.5, 0.1, 0.035)], 0.03, BLACK),
             tube([(-0.6, 0.08, 0.035), (-0.7, 0.4, 0.035), (-0.75, 0.9, 0.035), (-0.7, 1.4, 0.035)], 0.03, ORANGE),
             cloth(0.16, 0.14, (0.15, -0.38, 0), (0.8, 0.55, 0.1), folds=0.01, seed=7, thick=0.03),  # gloves
             cyl(0.16, 0.03, (-0.2, -0.55, 0.38), CREAM, n=14)]                                       # stool
    for a in (30, 150, 270):
        parts.append(box(0.025, 0.025, 0.38, (-0.2 + 0.1 * math.cos(math.radians(a)), -0.55 + 0.1 * math.sin(math.radians(a)), 0), DARK))
    return parts


def salvage_pallet(p):
    """Salvage being sorted: a pallet with scorched armour plates, tagged components and a long part under a tarp."""
    parts = [box(1.2, 1.0, 0.14, (0, 0, 0), BROWN)]
    for x in (-0.5, 0, 0.5):
        parts.append(box(0.1, 1.0, 0.03, (x, 0, 0.14), (0.5, 0.33, 0.18)))
    parts += [box(0.7, 0.45, 0.06, (-0.15, -0.15, 0.17), SCORCH, bevel=0.02, rz=12, rx=4),     # scorched plates
              box(0.55, 0.38, 0.05, (0.1, -0.05, 0.23), (0.3, 0.3, 0.28), bevel=0.02, rz=-20),
              box(0.18, 0.15, 0.12, (0.35, 0.25, 0.17), GREY), box(0.15, 0.15, 0.15, (0.4, -0.3, 0.17), STEEL_D),
              plane(0.05, 0.07, (0.42, -0.385, 0.25), CREAM, rx=80),                            # tags
              plane(0.05, 0.07, (0.35, 0.17, 0.27), CREAM, rx=80),
              cloth(1.1, 0.35, (0, 0.33, 0.17), (0.3, 0.4, 0.35), folds=0.04, seed=8, thick=0.15)]  # tarp over a long part
    return parts


def spill_kit(p):
    """Spill response by the crate stack: a yellow bucket of absorbent granules with a scoop, a push broom leaning
    on it, a folded wet-floor sign, dark rags on a fading fluid stain."""
    return [plane(0.9, 0.6, (0.1, -0.1, 0.002), (0.12, 0.12, 0.13), rx=0, rz=10),               # the stain
            cyl(0.15, 0.32, (-0.35, 0.1, 0), YELLOW, r2=0.17),
            cyl(0.15, 0.03, (-0.35, 0.1, 0.3), (0.6, 0.55, 0.45)),
            tube([(-0.2, 0.1, 0.0), (-0.3, 0.12, 0.7), (-0.33, 0.12, 1.15)], 0.015, BROWN),       # broom handle
            box(0.4, 0.07, 0.07, (-0.18, 0.08, 0), BLACK, rz=10),                                  # broom head
            box(0.3, 0.04, 0.5, (0.45, 0.15, 0), YELLOW, rx=-15),                                  # wet-floor sign
            cloth(0.22, 0.18, (0.1, -0.2, 0.002), (0.25, 0.22, 0.2), folds=0.02, seed=9, thick=0.03),
            cloth(0.18, 0.15, (0.28, -0.05, 0.002), RAG, folds=0.02, seed=10, thick=0.03)]


# ---- new-standard replacements for the hangar's weak painted props (the audit, docs/hub3d_match_test.md) ----
def red_cart(p):
    """A red steel maintenance cart (replaces the mushy painted carts by the gantries): two shelves, a push handle,
    castors, a toolbox and a coil of hose on the top shelf."""
    w, d, h = 0.5, 0.42, 0.62
    parts = [box(w, d, 0.04, (0, 0, h), RED, bevel=0.01), box(w, d, 0.04, (0, 0, 0.18), RED, bevel=0.01)]
    for x in (-w / 2 + 0.02, w / 2 - 0.02):
        for y in (-d / 2 + 0.02, d / 2 - 0.02):
            parts += [box(0.035, 0.035, h - 0.06, (x, y, 0.06), (0.5, 0.12, 0.1)), cyl(0.035, 0.06, (x, y, 0), DARK, n=10)]
    parts += [tube([(-0.22, d / 2, h), (-0.22, d / 2 + 0.05, h + 0.3), (0.22, d / 2 + 0.05, h + 0.3), (0.22, d / 2, h)], 0.015, STEEL_D),
              box(0.3, 0.18, 0.13, (-0.05, -0.04, h + 0.04), STEEL_D, bevel=0.01),
              torus(0.1, 0.022, (0.14, 0.08, h + 0.07), BLACK),
              box(0.36, 0.28, 0.12, (0, 0, 0.22), (0.3, 0.33, 0.3), bevel=0.01)]
    return parts


def cable_reel(p):
    """A big cable reel on its side on a low stand, thick black cable wound on it, its end run out over the floor."""
    R, wd = 0.45, 0.55
    return [cyl(R, 0.05, (-wd / 2, 0, R + 0.05), BROWN, n=24, ry=90), cyl(R, 0.05, (wd / 2 - 0.05, 0, R + 0.05), BROWN, n=24, ry=90),
            cyl(R * 0.8, wd - 0.1, (-wd / 2 + 0.05, 0, R + 0.05), BLACK, n=24, ry=90),
            box(wd + 0.2, 0.5, 0.06, (0, 0, 0), STEEL_D),
            tube([(0.1, -R * 0.7, R * 0.4 + 0.05), (0.2, -R - 0.1, 0.05), (0.5, -R - 0.3, 0.03), (0.8, -R - 0.2, 0.03)], 0.03, BLACK)]


def case_row(p):
    """A row of low equipment cases (replaces the washed-out painted crate rows by the stairs): a long olive case, a
    steel box on it, a dark case beside, strapped together."""
    return [box(0.8, 0.5, 0.36, (-0.25, 0, 0), OLIVE, bevel=0.03), box(0.82, 0.52, 0.04, (-0.25, 0, 0.32), OLIVE_D),
            box(0.5, 0.45, 0.4, (0.45, 0.02, 0), (0.25, 0.28, 0.32), bevel=0.03),
            box(0.36, 0.28, 0.22, (-0.35, 0.02, 0.36), STEEL, bevel=0.02),
            box(0.05, 0.54, 0.38, (-0.05, 0, 0), YELLOW), box(0.86, 0.04, 0.03, (-0.25, -0.26, 0.2), DARK)]


MODELS = {"red_cart": red_cart, "cable_reel": cable_reel, "case_row": case_row, "break_corner": break_corner, "tool_trolley": tool_trolley, "actuator_repair": actuator_repair,
          "cable_test": cable_test, "salvage_pallet": salvage_pallet, "spill_kit": spill_kit}
