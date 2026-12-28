"""The C.O.'s office's 3D blockout (assets/lounge/office.png), measured off the picture through its solved camera with
the toolkit in tools/hub3d/blockout.py. Run through tools/hub3d/layout.py with HUB3D_ROOM=office.
Output: assets/lounge/rooms3d/office/src/layout.json.

The room: the north wall (the window and the crest frame on it), side walls drawn converging (true boxes), the south
wall with the door bay (its door seen from the corridor outside, the corridor floor at the outside level), and the
loose furniture: the desk with its monitors and lamp, her chair, two flags, two plants, the filing cabinets and the
bookcase along the west wall, the map console with its wall screens, the coffee table and the sofa. The rug is
painted floor (it stays in the shell, like the hub's mats). Measurements: 2x / 3x crops, LSD segments, profiles.
"""
import os, sys
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import hubcam as C
from blockout import *  # (the toolkit: SOLIDS, front, P, side_wall ...)

VP = (C.CX, C.CY)


def ns(x, y):
    """Two image points of the N-S line through (x, y): through the north vanishing point."""
    t = (y + 600 - C.CY) / (y - C.CY)
    return ((x, y), (C.CX + (x - C.CX) * t, y + 600))


# ================================================================== the north wall
# its face meets the floor at y 267 (LSD 266.5..268), the cap's front edge at 56.5, its back edge at 30.5
d_face = C.depth_at(267)
TOP = C.Y_at(57.0, d_face)
Zface = C.D - d_face
Zback = zrow(31.0, TOP)
XW = C.on_height(177.8 + (213.7 - 31.0) * 0.0719, 31.0, TOP)[0]    # the west wall's outer edge (a N-S line) at the cap's back
XE = C.on_height(1385.3 - (372.3 - 31.0) * 0.0714, 31.0, TOP)[0]   # the east wall's outer edge
box("north wall", "north", [XW, 0, Zback], [XE, TOP, Zface])

# ================================================================== the south wall and the door bay
# the cap from the floor's last row (808) to 826, the outer face down to 919 (the void below); the door bay
# (x 595..885): its frame block's cap from 744 to 770, its pillars' faces down to the corridor floor at 950, the
# bay's back wall with the door down to 903
# Painting-true heights (2026-10-17): the south wall is a low cut-away wall, SH = 1.32 m (66 px at its depth: about
# half a pilot), not the north wall's 4.8 m, so only ~1.5 m of floor hides behind it and the props along it are
# pulled far less; its cap stays on the painted rows (the camera puts it where it is drawn). The door bay's block
# stands higher (its cap is drawn 64 px above the wall's): SH_BAY = SH + 1.28 m, over the 2.3 m door.
SH = 66.0 * C.depth_at(826, 0) / C.F
SH_BAY = SH + 64.0 * C.depth_at(770, 0) / C.F
Zs_in = zrow(808, SH)
d_sf = C.depth_at(826, SH)
S_BOT = C.Y_at(919, d_sf)
XSW, XSE = C.X_at(130.0, d_sf), C.X_at(1430.0, d_sf)
d_bay_f = C.depth_at(770, SH_BAY)                   # the bay block's front (its pillars' faces)
Y_OUT = C.Y_at(950, d_bay_f)                        # the corridor's floor (the outside level)
d_door = C.depth_at(903, Y_OUT)                     # the door's wall, at the back of the bay
Z_bay_b = zrow(744, SH_BAY)
xb0, xb1, xp0, xp1 = 595.0, 885.0, 662.0, 818.0     # the block, and the bay's opening between its pillars
box("south wall W", "south", [XSW, S_BOT, Zs_in], [C.X_at(xb0, d_sf), SH, C.D - d_sf])
box("south wall E", "south", [C.X_at(xb1, d_sf), S_BOT, Zs_in], [XSE, SH, C.D - d_sf])
box("door pillar W", "south", [C.X_at(xb0, d_bay_f), Y_OUT, Z_bay_b], [C.X_at(xp0, d_bay_f), SH_BAY, C.D - d_bay_f])
box("door pillar E", "south", [C.X_at(xp1, d_bay_f), Y_OUT, Z_bay_b], [C.X_at(xb1, d_bay_f), SH_BAY, C.D - d_bay_f])
LINT = C.Y_at(790, d_bay_f)                          # the bay's lintel (its face down to the lamp's foot, 790)
box("door lintel", "south", [C.X_at(xp0, d_bay_f), LINT, Z_bay_b], [C.X_at(xp1, d_bay_f), SH_BAY - 0.002, C.D - d_bay_f])
box("door wall", "south", [C.X_at(xp0, d_bay_f), Y_OUT, Z_bay_b], [C.X_at(xp1, d_bay_f), LINT - 0.002, C.D - d_door])
# the corridor outside (the floor beyond the door, down to the picture's foot)
box("corridor", "south", [C.X_at(xp0, d_door) - 0.6, Y_OUT - 0.3, C.D - d_door], [C.X_at(xp1, d_door) + 0.6, Y_OUT, C.D - C.depth_at(1030, Y_OUT)])

# ================================================================== the side walls
side_wall_sloped("west wall", "west", TOP, SH, ns(177.8, 213.7), ns(206.1, 78.6), ns(200.0, 800.0), Zface, Zs_in)
side_wall_sloped("east wall", "east", TOP, SH, ns(1385.3, 372.3), ns(1352.0, 120.0), ns(1352.0, 800.0), Zface, Zs_in)

# ================================================================== the props
# the desk: its top 312..420, its front face 420..500; on it the lamp and the monitors (a card on the top)
desk = P("desk", "desk", 553, 918, 500, 420, 312)
for xl, xr, yt in [(575, 660, 266), (608, 722, 312), (812, 905, 325)]:  # the lamp, the monitors (cards apart: her chair
    front("desk", "props", xl, xr, 395, yt, yt - 2, base=top_of(desk), prop="desk", set="desk")  #  between them is the chair's)
ch = P("chair_co", "desk", 698, 808, 312, 222, 220)               # her chair, behind the desk
# The C.O. sits in it facing south (her seat's feet at y 285): pushed back along the camera's rays (its picture
# unchanged) to stand behind her card, as the 2D lounge draws her over it.
_cam = np.array([0.0, C.H, C.D])
_s = C.depth_at(232) / C.depth_at(312)
ch["corners"] = [list(_cam + _s * (np.array(c) - _cam)) for c in ch["corners"]]
P("flag_w", "flag_w", 432, 515, 352, 85, 83)                      # the flags: upright, the whole flag on the front
P("flag_e", "flag_e", 958, 1032, 352, 85, 83)
P("plant_nw", "plant_nw", 310, 382, 291, 128, 126)
P("plant_ne", "plant_ne", 1143, 1218, 302, 172, 170)
# along the west wall: the filing cabinets (top 183..~413, front to 485) and the bookcase (395..~745, front to 836)
P("cabinets", "cabinets", 197, 310, 485, 413, 183)
P("bookcase", "bookcase", 172, 246, 836, 745, 395)
# the map console along the east wall (top 312..600, its south end's face to 652) and its three wall screens (a
# card standing on its back)
con = P("map_console", "map_console", 1205, 1368, 652, 600, 312)
front("map_console", "props", 1246, 1366, 545, 150, 148, base=top_of(con), prop="map_console", set="map_console")
# the sofa corner
P("coffee_table", "sofa_corner", 998, 1088, 780, 738, 608)
P("sofa", "sofa_corner", 1115, 1240, 806, 760, 576)
# wall-hung: the crest frame on the north wall
wall_panel("crest_frame", 1078, 1172, 90, 183, Zface, thick=0.01)

# ================================================================== the floor
# (it stops where the south wall's bottom edge (y 919) sees the floor: no floor shows under the wall's outer face)
# (and never out past the low south wall's outer face: it would show in front of it)
FLOORS = [("floor", [XW, Zface], [XE, min(zrow(915, 0), C.D - d_sf - 0.01)])]

if __name__ == "__main__":
    write(FLOORS, {"room": 0.0, "wall_top": TOP, "outside": Y_OUT})
