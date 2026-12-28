"""The CLASSROOM's redone props (tools/hub3d/rooms/classroom_dress.json): the two south planters, to the new
standard (the painted ones were mushy: a soft smeared fringe round their leaves). Metres x the config's "scale"; round
the origin on the floor, facing south (-Y)."""
import math
from dresslib import ball, box, cyl

STEEL_D = (0.25, 0.28, 0.33)
BRASS = (0.75, 0.6, 0.3)
SOIL = (0.3, 0.2, 0.12)
GREEN = (0.24, 0.48, 0.2)
GREEN_L = (0.38, 0.62, 0.26)


def planter(p):
    """A square steel planter box with brass corner trim and a stencilled number plate, a leafy fern in dark soil:
    fronds arching out all round, one browning frond (it's watered, but it's a basement)."""
    s, h = 0.6, p.get("box_h", 0.42)
    parts = [box(s, s, h, (0, 0, 0), STEEL_D, bevel=0.02),
             box(s + 0.03, s + 0.03, 0.04, (0, 0, h), (0.32, 0.35, 0.4), bevel=0.01),
             box(0.2, 0.01, 0.06, (0, -s / 2 - 0.006, h / 2), BRASS),
             cyl(0.26, 0.03, (0, 0, h + 0.01), SOIL, n=16)]
    for sx, sy in ((-1, -1), (1, -1), (1, 1), (-1, 1)):  # (brass corner trims)
        parts.append(box(0.03, 0.03, h + 0.02, (0.29 * sx, 0.29 * sy, 0), BRASS))
    for k in range(9):  # (the fronds: long leaves fanning out and drooping)
        a = math.radians(k * 40 + p.get("phase", 0))
        L = 0.42 + 0.06 * (k % 3)
        c = (0.55, 0.45, 0.2) if k == 5 else (GREEN if k % 2 else GREEN_L)
        parts.append(box(0.08, L, 0.02, (0.16 * math.cos(a), 0.16 * math.sin(a), h + 0.2 - 0.04 * (k % 2)), c,
                         rx=-35, rz=math.degrees(a) - 90))
    parts.append(ball(0.14, (0, 0, h + 0.18), GREEN, sz=1.2))
    return parts


MODELS = {"planter": planter}
