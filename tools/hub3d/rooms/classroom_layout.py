"""The CLASSROOM's 3D blockout (assets/lounge/hub_classroom.png), measured off the picture through its camera
(tools/hub3d/rooms/classroom_cam.py: a parallel view, 135 px per m across and up, 74 px per m of floor depth) with the
toolkit in tools/hub3d/blockout.py. Run through tools/hub3d/layout.py with HUB3D_ROOM=classroom.
Output: assets/lounge/rooms3d/classroom/src/layout.json.

In a parallel view the side walls show only their caps (their faces are edge-on), so they are boxes from the caps'
outer to inner edges. The north wall's face is frontal (the big screen in it: the LectureProjector draws over it in
2D), the south wall is seen from the front with the door bay in it, the corridor below at the outside level.
Props: the four double desks and their eight chairs (the 8 class seats), the four wall computers on their desks
with their stools, the flag, the lectern, three plants; on the north wall the crest, the poster and the clock.
"""
import os, sys
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import hubcam as C
from blockout import *  # (the toolkit: SOLIDS, front, P, side_wall ...)

# ================================================================== the walls
# the north wall's face meets the floor at y 397, its cap's front edge at 48, its back at 20
d_face = C.depth_at(397)
TOP = C.Y_at(48, d_face)                      # ~2.6 m: every wall's height (the side caps start at the same rows)
Zface = C.D - d_face
Zback = zrow(20, TOP)
dx = lambda x, d=d_face: C.X_at(x, d)
XW, XWi = dx(219.0), dx(282.0)                # the west wall's cap, outer and inner edge (its face is edge-on)
XE, XEi = dx(1324.0), dx(1258.0)
box("north wall", "north", [XW, 0, Zback], [XE, TOP, Zface])
# the south wall: its cap from the floor's last row (855) to 885, its outer face down to 972; the door bay (x 645..890):
# its cap 855..865, the door's wall down to 973, the corridor's floor (the outside level) below
# (painting-true, 2026-10-17: the south wall is a low cut-away wall, SH = 66 px at its depth (half a pilot: the
#  pilot is ~1 m in this room's units), its cap on the painted rows; the side walls' caps fall to it. At the north
#  wall's 2.6 m it hid 4.7 m of floor and pulled the planters 5 m toward the camera.)
SH = 66.0 * C.depth_at(855, 0) / C.F
Zs_in = zrow(855, SH)
d_sf = C.depth_at(885, SH)
S_BOT = C.Y_at(972, d_sf)
box("south wall W", "south", [XW, S_BOT, Zs_in], [dx(645.0, d_sf), SH, C.D - d_sf])
box("south wall E", "south", [dx(890.0, d_sf), S_BOT, Zs_in], [XE, SH, C.D - d_sf])
d_bay = C.depth_at(865, SH)
Y_OUT = C.Y_at(973, d_bay)
box("door wall", "south", [dx(645.0, d_bay), Y_OUT, Zs_in], [dx(890.0, d_bay), SH - 0.002, C.D - d_bay])
box("corridor", "south", [dx(645.0, d_bay), Y_OUT - 0.3, C.D - d_bay], [dx(890.0, d_bay), Y_OUT, C.D - C.depth_at(1030, Y_OUT)])
# the side walls: their caps from the north wall to the south wall
side_wall_sloped("west wall", "west", TOP, SH, ((219.0, 20.0), (219.0, 900.0)), ((282.0, 48.0), (282.0, 900.0)), None, Zface, Zs_in)
side_wall_sloped("east wall", "east", TOP, SH, ((1324.0, 20.0), (1324.0, 900.0)), ((1258.0, 48.0), (1258.0, 900.0)), None, Zface, Zs_in)

# ================================================================== the props
# the four double desks (drawn nearly top-down: the top 462..526, a 6 px front edge at 526..532) and their chairs
# (530..562 under them: the class seats sit there, facing the screen).
# Painting-true heights (2026-10-17): the 6 px front edge is the desk top's thickness, not the desk: the top stands at
# DESK_H (0.43 of the ~1 m pilot, a desk's height), its painted rows unchanged (the camera puts a raised top 0.77 m
# south of the floor seen at its row), on a modesty panel along its back that the top hides from the camera; the
# chairs' seats likewise at SEAT_H (their painted front face is the seat's edge), tucked under the desks as drawn.
# Their collision is the floor under them (walk "drop_footprints").
DESK_H, SEAT_H = 0.43, 0.25


def raised(name, sn, xl, xr, y_fb, y_ft, y_bt, top_h):
    """A table top or seat of the painted outline, its top at top_h, on a panel along its back (hidden by it)."""
    th = (y_fb - y_ft) * C.depth_at(y_fb, top_h) / C.F   # (its painted front edge: the slab's thickness)
    s_ = front(name, "props", xl - MARGIN, xr + MARGIN, y_fb + MARGIN * 0.5, y_ft, y_bt - MARGIN, base=top_h - th, prop=name, set=sn)
    c = np.array(s_["corners"])
    zb = c[:, 2].min()
    xa, xb_ = c[[0, 1], 0]
    hexa(name + " panel", "props", [(xa, 0, zb), (xb_, 0, zb), (xb_, 0, zb + 0.03), (xa, 0, zb + 0.03),
                                    (xa, top_h - th - 0.002, zb), (xb_, top_h - th - 0.002, zb), (xb_, top_h - th - 0.002, zb + 0.03), (xa, top_h - th - 0.002, zb + 0.03)],
         prop=name, set=sn)
    return s_


for k, (x0, y0) in enumerate([(522, 462), (872, 462), (522, 622), (872, 622)]):
    sn = "desk_%d" % (k + 1)
    raised(sn, sn, x0, x0 + 156, y0 + 70, y0 + 64, y0, DESK_H)
    for j, (a, b) in enumerate([(543, 590), (609, 657)]):
        raised("chair_%d%s" % (k + 1, "ab"[j]), sn, a + x0 - 522, b + x0 - 522, y0 + 100, y0 + 86, y0 + 68, SEAT_H)
# the wall computers (a monitor and keyboard on a narrow desk against the side wall) and their stools
for k, (x0, x1, y0, y1, sx0, sx1, sy0, sy1) in enumerate([(297, 342, 440, 545, 360, 405, 472, 513), (297, 342, 590, 693, 360, 405, 623, 663),
                                                        (1208, 1253, 470, 574, 1145, 1190, 505, 545), (1208, 1253, 600, 703, 1145, 1190, 633, 671)]):
    sn = "computer_%d" % (k + 1)
    raised(sn, sn, x0, x1, y1, y1 - 8, y0, DESK_H)
    raised("stool_%d" % (k + 1), sn, sx0, sx1, sy1, sy1 - 14, sy0, SEAT_H)
P("flag", "flag", 358, 432, 412, 120, 118)                 # upright: the whole flag on its front face
P("lectern", "lectern", 1078, 1192, 458, 345, 318)          # its front 345..458, its top (with the mics) back to 318
front("lectern", "props", 1100, 1165, 322, 290, 288, base=C.Y_at(345, C.depth_at(458)), prop="lectern", set="lectern")  # the mics
P("plant_ne", "plant_ne", 1203, 1287, 405, 305, 303)
P("plant_sw", "plant_sw", 255, 347, 850, 708, 706)
P("plant_se", "plant_se", 1190, 1282, 848, 715, 713)
# on the north wall
wall_panel("crest", 300, 326, 103, 143, Zface, thick=0.01)
wall_panel("poster", 1110, 1156, 110, 176, Zface, thick=0.01)
wall_panel("clock", 1182, 1214, 118, 151, Zface, thick=0.01)

# ================================================================== the floor
# (it stops where the south wall's bottom edge (y 972) sees the floor: no floor under the wall's outer face)
# (and never out past the low south wall's outer face: it would show in front of it)
FLOORS = [("floor", [XWi, Zface], [XEi, min(zrow(968, 0), C.D - d_sf - 0.01)])]

if __name__ == "__main__":
    write(FLOORS, {"room": 0.0, "wall_top": TOP, "outside": Y_OUT})
