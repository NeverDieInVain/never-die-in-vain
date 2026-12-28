"""The QUARTERS corridor's 3D blockout (assets/lounge/quarters.png), measured off the picture (3x / 4x crops, LSD lines,
luminance profiles) through its solved camera with the toolkit in tools/hub3d/blockout.py.
Run through tools/hub3d/layout.py with HUB3D_ROOM=quarters. Output: assets/lounge/rooms3d/quarters/src/layout.json.

The painting: the north wall with the eight bedroom doors (01..08) between pillars, the two side walls drawn leaning
more than the camera's convergence (their caps slope ~0.097 px/px against ~0.065 for a north-south line: they are
lifted as painting-true skewed walls by side_wall(), never straightened; the GPT side doors - WASHROOM west, LOUNGE
east - are painted on their faces), and the low south wall whose cap the props along it are drawn over.
"""
import os, sys
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import hubcam as C
from blockout import *  # (the toolkit: SOLIDS, front, P, side_wall ...)

# ================================================================== architecture
# ---- the north wall: its face meets the floor at y 373 (behind the pillars' bases), the cap's front edge 185 and
#      back edge 172 (x 140..1400) ----
d_n = C.depth_at(373)
TOP = C.Y_at(185, d_n)                       # ~4.7 m: every wall's top (the caps meet at the corners)
Zn = C.D - d_n                               # the north wall's face
Znb = zrow(172, TOP)                         # its back
# the side walls (painting-true: see the docstring). Lines are (image point, image point).
W_OUT = ((62.5, 169.9), (14.4, 660.0))       # the west cap's outer edge
W_IN = ((64.4, 304.8), (39.2, 567.4))        # its inner edge
W_FOOT = ((97.0, 400.0), (78.0, 740.0))      # the room face's foot on the floor (the face is drawn battered)
E_OUT = ((1463.4, 169.9), (1523.4, 789.9))
E_IN = ((1452.9, 214.8), (1486.9, 568.7))
E_FOOT = ((1430.0, 420.0), (1450.0, 740.0))
xw_in, xe_in = wline(*W_FOOT, 0.0), wline(*E_FOOT, 0.0)
# the north wall runs between the side walls' feet (no overlap with them: no coplanar caps)
box("north wall", "north", [xw_in(Zn) + 0.01, 0, Znb], [xe_in(Zn) - 0.01, TOP, Zn])
# its pillars between the doors (the Developer, 2026-10-17: solids, not paint): a plinth block standing 0.2 m proud
# (its front face 381 .. 360, its top back to 352, measured on 4x crops) and the shaft above it, a little proud of the
# wall, up to the cap. Sized as painted, they leave the walkway along the wall's foot to the doors open.
for c in (264, 422, 585, 748, 911, 1073, 1236):
    plinth = front("pillar %d plinth" % c, "north", c - 9, c + 12, 381, 360, 352, ray=False)
    zb = min(cc[2] for cc in plinth["corners"])
    for cc in plinth["corners"]:  # (its back sunk into the wall: no face coplanar with the wall's)
        if cc[2] == zb:
            cc[2] = Zn - 0.02
    box("pillar %d shaft" % c, "north", [C.X_at(c - 8, d_n), top_of(plinth), Zn - 0.02],
        [C.X_at(c + 10, d_n), TOP - 0.02, Zn + 0.1])
# ---- the south wall: cap from its room-side edge at y 827 (the floor's last row) to 843, its outer face to 898 ----
d_si = C.depth_at(827, TOP)
d_so = C.depth_at(843, TOP)
Zs_in = C.D - d_si
s_bot = C.Y_at(898, d_so)
box("south wall", "south", [C.X_at(-40, d_so), s_bot, Zs_in], [C.X_at(1580, d_so), TOP, C.D - d_so])
side_wall("west wall", "west", TOP, W_OUT, W_IN, W_FOOT, Znb, Zs_in)
side_wall("east wall", "east", TOP, E_OUT, E_IN, E_FOOT, Znb, Zs_in)

# ================================================================== furniture (loose props: their own objects)
# --- along the south wall (the painting draws them over the wall's cap: shadows.py pulls them toward the camera) ---
P("bench_w", "bench_w", 220, 348, 827, 793, 760)
P("lockers", "lockers", 363, 533, 843, 752, 718)
P("kiosk", "kiosk", 547, 585, 830, 755, 748)
P("notice_board", "notice_board", 607, 761, 833, 742, 740)
P("plant_s1", "plant_s1", 765, 830, 840, 743, 741)
P("crates_s", "crates_s", 836, 932, 838, 800, 762)
P("bench_e", "bench_e", 945, 1068, 832, 800, 764)
P("map_board", "map_board", 1088, 1231, 834, 743, 741)
P("plant_s2", "plant_s2", 1243, 1315, 842, 745, 743)
P("wardrobe", "wardrobe", 137, 187, 838, 760, 742)   # (the WARDROBE sprite: drawn by the game, composited into the target)
# --- the north side: a dropped jacket, a plant, a rug, a stack of crates ---
P("jacket", "jacket", 538, 592, 436, 425, 385)
P("plant_n", "plant_n", 732, 772, 424, 372, 370)
P("rug_n", "rug_n", 967, 1027, 420, 421.6, 382)  # (flat: about 1 cm)
P("crates_n", "crates_n", 1059, 1088, 428, 372, 370)  # (a stack drawn nearly top-down: an upright card like the plants, so the lounge still walks pilots between it and the wall)
# --- the east nook: a plant, a rug, the nook bench (two seats) ---
P("plant_ne", "plant_ne", 1376, 1420, 433, 372, 370)
P("rug_e", "rug_e", 1262, 1378, 523, 524.6, 452)
P("nook_bench", "nook_bench", 1380, 1423, 541, 532, 447)
# --- the west: a low cabinet against the wall ---
P("cabinet_w", "cabinet_w", 104, 133, 519, 507, 410)

# ================================================================== wall decorations (props too)
wall_panel("poster_04", 600, 626, 212, 253, Zn)
wall_panel("poster_06", 925, 951, 212, 253, Zn)
wall_panel("clipboard_08", 1249, 1280, 216, 253, Zn)

# ================================================================== the floor and the void
FLOORS = [("floor", [xw_in(Zs_in) - 0.5, Zn], [xe_in(Zs_in) + 0.5, Zs_in])]

if __name__ == "__main__":
    write(FLOORS, {"room": 0.0, "wall_top": TOP})
