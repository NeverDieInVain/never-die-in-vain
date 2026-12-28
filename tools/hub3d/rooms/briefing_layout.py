"""THE BRIEFING ROOM's 3D blockout (assets/lounge/briefing.png), measured off the picture (2x crops, crop_ruler.py)
through its camera with the toolkit in tools/hub3d/blockout.py. Run through tools/hub3d/layout.py (HUB3D_ROOM=briefing).
Output: assets/lounge/rooms3d/briefing/src/layout.json.

The briefing room is painted without convergence (tools/hub3d/cam_parallel.py): its camera is far and nearly
parallel, so everything that stands up is lifted ray-aligned or frontal.

  north   the wall with the big screen (the screen and its frame are the shell: the lounge's Projector draws the
          briefing over it, scripts/projector.gd);
  west / east  the side walls: their caps (x 220..245, 1300..1323), their room faces drawn leaning (battered) down to
          the floor at x ~282 and ~1255, with the red light strips and the wall lamps;
  south   the south wall either side of the door block (its frame, lintel and door);
  props   the flag on its stand, the podium (the lectern with its two microphones), the three plants.
          The chairs are not in the painting: the lounge draws them (assets/lounge/brief_chair.png).
"""
import os, sys
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import hubcam as C
from blockout import *  # (the toolkit: SOLIDS, front, P, side_wall ...)

# ================================================================== the frame
Y_N = 393.0          # the north wall's foot (the floor's first row under the screen)
Zn = zrow(Y_N, 0)
dn = C.D - Zn
S_FB, S_FT, S_BT = 955.0, 873.0, 855.0   # the south wall: its face's foot, its cap's front and back
d_s = C.depth_at(S_FB)
S_TOP = C.Y_at(S_FT, d_s)
Zs = C.D - d_s
Zs_in = zrow(S_BT, S_TOP)

def deepen(s, Zb):
    """Move a prop's bottom back edge north to Zb (along its own rays: the side faces stay edge-on, the outline in
    the picture is unchanged): its FOOTPRINT, which is the collision (walk_mask.py), then reaches back to the wall
    it stands against, or covers its pot / stand, instead of the thin line a painting-true card has."""
    for i in (0, 1):
        x, y, z = s["corners"][i]
        if Zb < z:
            k = (C.D - Zb) / (C.D - z)
            s["corners"][i] = [x * k, y, Zb]
    return s


# ================================================================== props
deepen(P("flag", "flag", 359, 431, 411, 120, 118), zrow(411, 0) - 1.2)                       # (upright and thin, like the plants: pole, cloth, its gold stand)
pod = deepen(P("podium", "podium", 1079, 1194, 456, 345, 316), Zn + 0.01)           # the lectern: its top 316..345, its front down to the plinth at 456
front("podium", "props", 1108, 1162, 336, 291, 289, base=top_of(pod), prop="podium", set="podium")  # its two microphones
deepen(P("plant_ne", "plant_ne", 1200, 1289, 452, 301, 299), Zn + 0.01)
deepen(P("plant_sw", "plant_sw", 248, 352, 850, 698, 696), zrow(850, 0) - 1.6)
deepen(P("plant_se", "plant_se", 1182, 1282, 850, 704, 702), zrow(850, 0) - 1.6)

# ================================================================== architecture
# ---- the north wall: its face from the cap (front edge 55, back 20) down to the floor at 393, the screen on it ----
front("north wall", "north", 262, 1278, Y_N, 55, 20, ray=False)  # (between the side walls' caps: no shared top)


def side(name, x_out, x_top, x_floor, y_top_n, Zn_, Zs_, Ys):
    """A north-south wall drawn as a strip: its cap from x_out to x_top, its room face leaning down to the floor at
    x_floor (battered: the painter shows its face, with lamps on it); its top at row y_top_n at the north end (Zn_)
    and at height Ys at the south end (Zs_): a painting-true wall."""
    d0, d1 = C.D - Zn_, C.D - Zs_
    Yn = C.Y_at(y_top_n, d0)
    west = x_out < 768
    xo, xt, xf = x_out, x_top, x_floor
    # bottom: outer foot .. room-side foot (x_floor), top: outer .. x_top
    b = [(C.X_at(xo, d0), 0, Zn_), (C.X_at(xf, d0), 0, Zn_), (C.X_at(xf, d1), 0, Zs_), (C.X_at(xo, d1), 0, Zs_)]
    t = [(C.X_at(xo, d0), Yn, Zn_), (C.X_at(xt, d0), Yn, Zn_), (C.X_at(xt, d1), Ys, Zs_), (C.X_at(xo, d1), Ys, Zs_)]
    if not west:  # (corners in order: west then east along each edge)
        b = [b[1], b[0], b[3], b[2]]
        t = [t[1], t[0], t[3], t[2]]
    return hexa(name, "west" if west else "east", b + t)


Z_cap = zrow(20, C.Y_at(55, dn))  # (the north wall's cap back edge: the side walls start there)
side("west wall", 220, 262, 282, 20, Z_cap, Zs, S_TOP)
side("east wall", 1323, 1278, 1255, 20, Z_cap, Zs, S_TOP)

# ---- the south wall (cap 855..873, face down to 955) either side of the door block: its frame (648..700,
#      838..892: top 827..840, face to 975), the lintel (700..838: face 840..870), the door (708..818: 870..972) ----
front("south wall W", "south", 282, 648, S_FB, S_FT, S_BT, ray=False)
front("south wall E", "south", 892, 1255, S_FB, S_FT, S_BT, ray=False)
front("door frame W", "south", 648, 700, 975, 840, 827, ray=False)
front("door frame E", "south", 838, 892, 975, 840, 827, ray=False)
d_door = C.depth_at(972)
door_top = C.Y_at(870, d_door)
lint_top = C.Y_at(840, d_door)
Z_door = C.D - d_door
box("lintel", "south", [C.X_at(700, d_door), door_top, zrow(827, lint_top)], [C.X_at(838, d_door), lint_top, Z_door])
box("door", "south", [C.X_at(700, d_door), 0, Z_door - 0.4], [C.X_at(838, d_door), door_top, Z_door - 0.05])

# ================================================================== the floors and the void
X0, X1 = C.X_at(220, dn), C.X_at(1323, dn)
FLOORS = [
    ("floor", [X0, Zn], [X1, Zs]),
    ("walkway", [C.X_at(648, d_door), Zs], [C.X_at(892, d_door), zrow(1030, 0)]),
]

if __name__ == "__main__":
    write(FLOORS, {"room": 0.0, "south_wall_top": S_TOP})
