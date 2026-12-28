"""The WASHROOM's 3D blockout (assets/lounge/washroom.png; lounge area "showers"), measured off the picture (2x crops,
LSD lines, luminance profiles) through its solved camera with the toolkit in tools/hub3d/blockout.py.
Run through tools/hub3d/layout.py with HUB3D_ROOM=showers. Output: assets/lounge/rooms3d/showers/src/layout.json.

The painting: the north wall with the four showers (partitions, curtains, a raised base) and the three toilet stalls
(the lounge's stall doors are cut from the picture), the basin counter along the east wall, the exit corridor in the
SE with the QUARTERS side door, the locker alcove in the west, the low south wall.
Camera: the floor and the walls fit one shift-lens camera (pitch 0) to 0.4 px; the shower partitions and stall posts
are drawn leaning toward the middle as they come down (0.015 .. 0.08 px/px, not toward one point: a pitched camera
would need ~32 deg down where the floor tiles say ~58 deg), so they stay painting-true solids.
The north walls stand at the north wall's height; the south walls are low cut-away walls and the side walls' caps
fall to them (2026-10-17), the caps still on their painted lines.
"""
import os, sys
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import hubcam as C
from blockout import *

# ================================================================== architecture
d_n = C.depth_at(268)                     # the north wall's face meets the floor (behind the stalls and shower base)
TOP = C.Y_at(68, d_n)                     # its cap: front edge 68, back edge 42
Zn = C.D - d_n
Znb = zrow(42, TOP)

# the showers: a raised base (its top 255..278, its lip down to the floor at 300) and five partitions
d_sb = C.depth_at(300)
SB_TOP = C.Y_at(278, d_sb)
slab("shower base", "north", 327, 760, 255, 278, 300, SB_TOP, ray=False)
for i, (xl, xr) in enumerate([(327, 347), (432, 448), (532, 548), (635, 650), (732, 745)]):
    front("shower partition %d" % (i + 1), "north", xl, xr, 305, 87, 72)
# the stalls: their front (the doors) from the floor at 300 up to the door frames' top 138; four posts to 80
front("stall fronts", "north", 845, 1176, 300, 138, 126)
for i, (xl, xr) in enumerate([(822, 845), (936, 951), (1058, 1072), (1176, 1192)]):
    front("stall post %d" % (i + 1), "north", xl, xr, 312, 87, 80)
# the middle pillar (the clock) is in the wall's own plane: the north wall carries it

# ---- the south wall: cap from its room-side edge at y 767 to 805, its face to 893 ----
# (painting-true, 2026-10-17: the south walls are low cut-away walls, SH = 66 px at their depth (about half a
#  pilot), their caps on the painted rows; the side walls' caps fall to them (side_wall_sloped). At the north wall's
#  height they hid ~5 m of floor and pulled the west plant 5 m toward the camera.)
SH = 66.0 * C.depth_at(767, 0) / C.F
d_si = C.depth_at(767, SH)
d_so = C.depth_at(805, SH)
Zs_in = C.D - d_si
box("south wall", "south", [C.X_at(40, d_so), min(C.Y_at(893, d_so), 0.0), Zs_in], [C.X_at(1207, d_so), SH, C.D - d_so])
# the SE exit corridor's own south wall (the plant's corner): cap 822..838, face to 862
d_ei = C.depth_at(822, SH)
d_eo = C.depth_at(838, SH)
Zse_in = C.D - d_ei
box("south wall SE", "south", [C.X_at(1207, d_eo), min(C.Y_at(862, d_eo), 0.0), Zse_in], [C.X_at(1340, d_eo), SH, C.D - d_eo])

# ---- the west: the block north of the locker alcove (its face down to the alcove floor at 335) and the alcove's leaning west wall ----
Z_alc = zrow(335, 0)  # (its face meets the alcove floor at 335)
box("west block", "west", [C.X_at(150, C.D - Znb), 0, Znb], [C.X_at(330, C.D - Z_alc) - 0.0, TOP, Z_alc])
# the north wall runs from the west block to the east wall (no overlap: no coplanar caps)
box("north wall", "north", [C.X_at(330, C.D - Z_alc) + 0.01, 0, Znb], [C.X_at(1228, d_n), TOP, Zn])
side_wall_sloped("west wall", "west", TOP, SH, ((165.0, 300.0), (110.0, 760.0)), ((190.0, 327.0), (130.0, 740.0)),
          ((212.0, 330.0), (162.0, 760.0)), Z_alc, Zs_in)

# ---- the east: the basin wall (to the jog at y 560), the basin counter, the exit corridor's wall (the side door) ----
Z_jog = zrow(560, 0)
Y_jog = TOP + (SH - TOP) * (Z_jog - Znb) / (Zse_in - Znb)  # (the east caps fall from the north wall to the SE corner)
side_wall_sloped("east wall", "east", TOP, Y_jog, ((1274.9, 43.4), (1355.4, 598.9)), ((1261.1, 78.5), (1326.0, 540.0)),
          ((1245.0, 300.0), (1290.0, 560.0)), Znb, Z_jog)
side_wall_sloped("east wall exit", "east", Y_jog, SH, ((1420.0, 600.0), (1450.0, 800.0)), ((1300.0, 570.0), (1325.0, 800.0)),
          ((1283.0, 585.0), (1302.0, 800.0)), Z_jog, Zse_in)
front("basins", "east", 1195, 1302, 583, 540, 298)

# ================================================================== loose props
P("bench_mid", "bench_mid", 648, 878, 605, 575, 522)
P("lockers", "lockers", 225, 322, 712, 607, 312)
P("bench_w", "bench_w", 288, 356, 713, 692, 388)
P("plant_w", "plant_w", 147, 216, 722, 615, 613)
P("plant_se", "plant_se", 1216, 1288, 803, 705, 703)

# ================================================================== the floor and the void
xw, xe = wline((212.0, 330.0), (162.0, 760.0), 0.0), wline((1245.0, 300.0), (1290.0, 560.0), 0.0)
FLOORS = [("floor", [xw(Zs_in) - 0.3, Zn], [xe(Z_jog) + 0.3, Zs_in]),
          ("floor exit", [C.X_at(1205, C.D - Zs_in), Zs_in], [C.X_at(1302, C.D - Zse_in) + 0.3, Zse_in])]

if __name__ == "__main__":
    write(FLOORS, {"room": 0.0, "wall_top": TOP, "shower_base": SB_TOP})
