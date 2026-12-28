"""The OFFICES corridor's 3D blockout (assets/lounge/hub_offices.png), measured off the picture through its solved
camera with the toolkit in tools/hub3d/blockout.py. Run through tools/hub3d/layout.py with HUB3D_ROOM=offices.
Output: assets/lounge/rooms3d/offices/src/layout.json.

The room: a tall north wall with three doors (CLASSROOM, STORES, C.O. OFFICE) recessed in it between pillars, two
side walls drawn converging (true boxes: the camera leans them; the west one carries GPT's LOUNGE side door, kept as
painted), a south wall seen from the front (its cap and outer face), and four loose props along the south side.
Measurements: 4x / 3x crops (tools/hub3d/crop_ruler.py), LSD segments, luminance profiles.
"""
import os, sys
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import hubcam as C
from blockout import *  # (the toolkit: SOLIDS, front, P, side_wall ...)

# ================================================================== the north wall
# its face meets the floor at y 374 (the dark skirting's foot, beside the doors' yellow sills); the cap's top runs
# from its back edge 168.5 to its front edge 184 (the beam under it, 184..199, is the face's top); the door leaves
# stand back at their own floor line, y 358 (the yellow sills in front of them are floor)
d_face = C.depth_at(374)
TOP = C.Y_at(184, d_face)                 # ~4.8 m: the walls' height (the side walls' caps run at the same rows)
Zface = C.D - d_face
Zleaf = zrow(358, 0)
Zback = zrow(169.0, TOP)
X = lambda x, d=d_face: C.X_at(x, d)
XW = C.on_height(469.5, 170, TOP)[0]     # the side walls' outer edges at the north end (LSD)
XE = C.on_height(1056.4, 170, TOP)[0]
box("north wall", "north", [XW, 0, Zback], [XE, TOP, Zleaf])
# the wall in front of the leaves' plane: the four stretches between the door frames, the lintels over the doors
# (from the frame tops, y 226), all 2 mm under the cap (no coplanar tops)
DOORS = [(555.5, 637.5), (712.4, 793.6), (871.1, 962.4)]
LINT = C.Y_at(225.7, d_face)
edges = [XW] + [v for a, b in DOORS for v in (X(a), X(b))] + [XE]
for i in range(0, len(edges), 2):
    box("north face %d" % (i // 2), "north", [edges[i], 0, Zleaf - 0.01], [edges[i + 1], TOP - 0.002, Zface])
for k, (a, b) in enumerate(DOORS):
    box("north lintel %d" % k, "north", [X(a), LINT, Zleaf - 0.01], [X(b), TOP - 0.002, Zface])
# the pillars proud of the face (x, their foot's row): the corner ones and the two between the doors
for k, (a, b, yb) in enumerate([(522.5, 537.5, 368), (662, 681, 382), (818, 842, 382), (991.5, 1003.5, 368)]):
    dp = C.depth_at(yb)
    box("pillar %d" % k, "north", [X(a, dp), 0, Zface - 0.01], [X(b, dp), TOP - 0.004, C.D - dp])

# ================================================================== the south wall
# its cap from the floor's last row 826.4 (the cap's back edge, at the walls' height) to 844.5, its outer face down
# to 898 (the void below)
# (painting-true, 2026-10-17: a low cut-away south wall, SH = 66 px at its depth (about half a pilot), its cap on the
#  painted rows; the side walls' caps fall to it (side_wall_sloped): not the north wall's 4.8 m, which hid ~5 m of
#  floor behind it and pulled the bench and the plant 5 m toward the camera)
SH = 66.0 * C.depth_at(826.4, 0) / C.F
Zs_in = zrow(826.4, SH)
d_sf = C.depth_at(845.0, SH)
S_BOT = min(C.Y_at(898, d_sf), 0.0)  # (down to the floor at least: no gap under it)
XSW = C.X_at(404.0, d_sf)
XSE = C.X_at(1120.0, d_sf)
box("south wall", "south", [XSW, S_BOT, Zs_in], [XSE, SH, C.D - d_sf])

# ================================================================== the side walls
# caps from the outer edge (LSD) to the inner edge, the room face down to its floor line; from the north wall's face
# to the south wall (GPT's LOUNGE side door is painted on the west face: kept as it is, leaning)
side_wall_sloped("west wall", "west", TOP, SH, ((469.5, 170.0), (421.8, 656.2)), ((479.3, 179.8), (447.0, 560.0)),
          ((497.2, 461.1), (489.5, 554.8)), Zface, Zs_in)
side_wall_sloped("east wall", "east", TOP, SH, ((1056.4, 170.0), (1116.4, 789.9)), ((1045.9, 179.9), (1092.6, 707.5)),
          ((1031.0, 484.9), (1054.8, 828.6)), Zface, Zs_in)

# ================================================================== the props (along the south side)
P("bench", "bench", 627, 756, 829, 790, 758)                       # the red bench: cushion top 758..790, legs to 829
P("water_cooler", "water_cooler", 782, 815, 818, 716, 714)         # upright and thin: the whole cooler on its front
P("plant", "plant", 842, 907, 840, 744, 742)                       # leaves and pot on the front face
P("notice_board", "notice_board", 920, 1012, 801, 744, 742)        # a free-standing board
# wall-hung: the STORES hazard poster and the C.O.'s crest plaque on the north wall's face
wall_panel("poster_stores", 683, 708, 215, 252, Zface, thick=0.01)
wall_panel("crest_office", 843, 866, 214, 249, Zface, thick=0.01)

# ================================================================== the floor
# (it stops where the south wall's bottom edge (y 898) sees the floor: no floor shows under the wall's outer face)
# (and never out past the low south wall's outer face: it would show in front of it)
FLOORS = [("floor", [XW, Zleaf], [XE, min(zrow(894, 0), C.D - d_sf - 0.01)])]

if __name__ == "__main__":
    write(FLOORS, {"room": 0.0, "wall_top": TOP})
