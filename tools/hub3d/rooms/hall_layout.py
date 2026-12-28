"""THE HALL OF HEROES' 3D blockout (assets/lounge/hall.png), measured off the picture (2x / 4x crops, crop_ruler.py)
through its camera with the toolkit in tools/hub3d/blockout.py. Run through tools/hub3d/layout.py (HUB3D_ROOM=hall).
Output: assets/lounge/rooms3d/hall/src/layout.json.

The hall is painted without convergence (every north-south edge dead vertical: tools/hub3d/cam_parallel.py), so its
camera is far and nearly parallel. Everything that stands up is lifted ray-aligned or frontal: a north-south wall's
room face is edge-on, its cap a vertical strip in the picture.

  north   the memorial wall (the plaques: the lounge draws the wall of names over them, scripts/hall_wall.gd), its
          raised centre with the HALL OF HEROES sign, and the two banner alcoves either side (shorter walls);
  west / east  the side walls (their caps: the strips at x 165..192 and 1343..1370);
  south   the south wall either side of the door block: two pillars with their lanterns, the lintel, the door;
          the walkway outside;
  props   the memorial table (with its candles, the vases of white lilies and the wreath: each its own prop on the
          table, set "memorial"), the four crates, the two plants, the two banners, the bench, the two floor lanterns.
"""
import os, sys
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import hubcam as C
from blockout import *  # (the toolkit: SOLIDS, front, P, side_wall ...)

# ================================================================== the frame
Y_N = 425.0          # the north wall's foot (the floor under the memorial table's back edge, the alcoves' foot)
Zn = zrow(Y_N, 0)    # the north walls' faces
dn = C.D - Zn
S_FB, S_FT, S_BT = 935.0, 790.0, 772.0   # the south wall: its face's foot (the door's sill, the floor), cap front, cap back
d_s = C.depth_at(S_FB)
S_TOP = C.Y_at(S_FT, d_s)
Zs = C.D - d_s                            # the south wall's outer (south) face
Zs_in = zrow(S_BT, S_TOP)                 # its room-side face (hidden under the cap)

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
# --- the memorial table: its top 430..490, its front apron 490..505, the legs down to the floor at 522 ---
table = deepen(P("memorial_table", "memorial", 400, 1137, 522, 490, 430), Zn + 0.01)
T_TOP = top_of(table)
# what stands on it (3x crops: xl, xr, foot row on the table's top, top row): upright and thin, like the plants
for nm, xl, xr, yb, yt in [("lilies_w", 410, 467, 480, 417), ("candles_w1", 500, 561, 478, 433), ("candles_w2", 578, 623, 480, 433),
                           ("lilies_mw", 635, 698, 482, 413), ("wreath", 723, 812, 500, 402), ("lilies_me", 840, 902, 482, 413),
                           ("candles_e1", 912, 960, 480, 433), ("candles_e2", 968, 1045, 478, 433), ("lilies_e", 1070, 1128, 480, 417)]:
    P(nm, "memorial", xl, xr, yb, yt, yt - 2, base=T_TOP)
# --- the crates (stacked army cases) either side of the table ---
deepen(P("crate_w_big", "crates_w", 265, 336, 535, 445, 422), Zn + 0.01)
deepen(P("crate_w_small", "crates_w", 344, 392, 530, 470, 452), Zn + 0.01)
deepen(P("crate_e_small", "crates_e", 1142, 1186, 530, 472, 452), Zn + 0.01)
deepen(P("crate_e_big", "crates_e", 1192, 1256, 536, 447, 423), Zn + 0.01)
# --- the plants in the alcoves (upright and thin: the whole painted plant on its front face) ---
deepen(P("plant_w", "plant_w", 180, 262, 542, 380, 378), Zn + 0.01)
deepen(P("plant_e", "plant_e", 1271, 1353, 542, 380, 378), Zn + 0.01)
# --- the bench (its seat 572..622, the seat's front 622..628, the legs to the floor at 652) and the floor lanterns ---
deepen(P("bench", "bench", 619, 918, 652, 622, 572), zrow(575, 0))  # (its footprint: the seat's whole depth, as the 2D layout blocked it)
deepen(P("lantern_w", "lantern_w", 238, 276, 757, 681, 679), zrow(757, 0) - 0.8)
deepen(P("lantern_e", "lantern_e", 1260, 1298, 757, 681, 679), zrow(757, 0) - 0.8)

# ================================================================== architecture
# ---- the north wall: the memorial wall (x 315..612 and 925..1220: cap 42..72, face down to the floor at 425), its
#      raised centre with the sign (612..925: cap 30..38), and the banner alcoves (180..315, 1220..1356: cap 80..95)
#      (three separate solids side by side: no coplanar faces between them) ----
front("north wall W", "north", 315, 612, Y_N, 72, 42, ray=False)
front("north header", "north", 612, 925, Y_N, 38, 30, ray=False)
front("north wall E", "north", 925, 1220, Y_N, 72, 42, ray=False)
front("alcove W back", "north", 180, 315, Y_N, 95, 80, ray=False)
front("alcove E back", "north", 1220, 1356, Y_N, 95, 80, ray=False)


def side(name, xl, xr, y_top_n, Zn_, Zs_, Ys):
    """A north-south wall drawn as a vertical strip xl..xr: its top at row y_top_n at its north end (Zn_) and at
    height Ys at its south end (Zs_), so its cap runs straight down the picture (the painting is not one consistent
    perspective: a painting-true wall)."""
    d0, d1 = C.D - Zn_, C.D - Zs_
    Yn = C.Y_at(y_top_n, d0)
    return hexa(name, "west" if xl < 768 else "east",
                [(C.X_at(xl, d0), 0, Zn_), (C.X_at(xr, d0), 0, Zn_), (C.X_at(xr, d1), 0, Zs_), (C.X_at(xl, d1), 0, Zs_),
                 (C.X_at(xl, d0), Yn, Zn_), (C.X_at(xr, d0), Yn, Zn_), (C.X_at(xr, d1), Ys, Zs_), (C.X_at(xl, d1), Ys, Zs_)])


Z_back = zrow(80, C.Y_at(95, dn))  # (the alcoves' cap back edge: the side walls start there)
side("west wall", 165, 180, 80, Z_back, Zs, S_TOP)
side("east wall", 1356, 1370, 80, Z_back, Zs, S_TOP)

# ---- the south wall (cap 772..790, face down to 935) either side of the door block; the pillars (614..660,
#      874..920: top 762..800, face to their plinths at 960); the lintel (660..874: face 782..815); the door ----
front("south wall W", "south", 180, 614, S_FB, S_FT, S_BT, ray=False)
front("south wall E", "south", 920, 1356, S_FB, S_FT, S_BT, ray=False)
front("door pillar W", "south", 614, 660, 960, 800, 762, ray=False)
front("door pillar E", "south", 874, 920, 960, 800, 762, ray=False)
d_door = C.depth_at(935)
door_top = C.Y_at(815, d_door)
lint_top = C.Y_at(782, d_door)
Z_door = C.D - d_door
box("lintel", "south", [C.X_at(660, d_door), door_top, zrow(767, lint_top)], [C.X_at(874, d_door), lint_top, Z_door])
box("door", "south", [C.X_at(660, d_door), 0, Z_door - 0.4], [C.X_at(874, d_door), door_top, Z_door - 0.05])

# ================================================================== wall decorations (props too)
wall_panel("banner_w", 192, 313, 108, 363, Zn + 0.02)
wall_panel("banner_e", 1219, 1339, 108, 371, Zn + 0.02)

# ================================================================== the floors and the void
X0, X1 = C.X_at(165, dn), C.X_at(1370, dn)
FLOORS = [
    ("floor", [X0, Zn], [X1, Zs]),
    ("walkway", [C.X_at(640, d_door), Zs], [C.X_at(890, d_door), zrow(1030, 0)]),
]

if __name__ == "__main__":
    write(FLOORS, {"room": 0.0, "south_wall_top": S_TOP})
