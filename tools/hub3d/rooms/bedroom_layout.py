"""A bedroom's 3D blockout (HUB3D_ROOM=bedroom_<n>: assets/lounge/hub_bedrooms/bedroom_0n.png, lounge key bedroom:<n>),
measured off the pictures (2x crops) through the bedrooms' camera (rooms/bedroom_camera.py: an oblique 45-degree view,
parallel rays) with the toolkit in tools/hub3d/blockout.py.

The eight paintings are two families: A (1, 3, 5, 7: bed west, locker east) and B (2, 4, 6, 8: mirrored). Within a
family the room itself is the same painting (95..97 % of pixels identical): the architecture below is shared, measured
on bedroom_01 and _02 (the same within 2 px). The furniture is per variant: tools/hub3d/rooms/bedroom_<n>.json "props"
([name, set, xl, xr, y_fb, y_ft, y_bt, options]; options "on": the prop it stands on) and "wall" (posters, boards,
shelves on the north wall: [name, xl, xr, y_top, y_bot]).

The room: the north wall (its face meets the floor at y 472; its cap 140 / 160: 3.2 m), the two side walls (seen only
as their tops: their faces are edge-on to the parallel rays), the low south wall (cap 765 .. 800, face to 830) and the
door block in it (its top 765 .. 790, the door on its face down to the step at 930).
"""
import os, sys

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import hubcam as C
from blockout import *

XW, XE = 479.0, 1050.0                # the side walls' inner edges (both families)
d_n = C.depth_at(472)
TOP = C.Y_at(160, d_n)
Zn = C.D - d_n
Znb = zrow(140, TOP)
box("north wall", "north", [C.X_at(XW, d_n) + 0.005, 0, Znb], [C.X_at(XE, d_n) - 0.005, TOP, Zn])
# the south wall (low: 0.6 m) and the door block
HS = 0.6
d_si, d_so = C.depth_at(765, HS), C.depth_at(800, HS)
Zs_in = C.D - d_si
for nm, xl, xr in [("south wall W", XW, 683), ("south wall E", 845, XE)]:
    box(nm, "south", [C.X_at(xl, d_so), C.Y_at(830, d_so), Zs_in], [C.X_at(xr, d_so), HS, C.D - d_so])
d_do = C.depth_at(790, HS)
box("door block", "south", [C.X_at(683, d_do), C.Y_at(930, d_do), Zs_in], [C.X_at(845, d_do), HS, C.D - d_do])
# the side walls: their tops seen from y 140 to 800 at the north wall's height
Zs_top = zrow(800, TOP)
box("west wall", "west", [C.X_at(440, d_n), 0, Znb], [C.X_at(XW, d_n), TOP, Zs_top])
box("east wall", "east", [C.X_at(XE, d_n), 0, Znb], [C.X_at(1092, d_n), TOP, Zs_top])

# ================================================================== the furniture (per variant)
made = {}
for spec in C.CFG.get("props", []):
    nm, st, xl, xr, yfb, yft, ybt = spec[:7]
    opt = spec[7] if len(spec) > 7 else {}
    base = top_of(made[opt["on"]]) if "on" in opt else 0.0
    made[nm] = P(nm, st, xl, xr, yfb, yft, ybt, base=base)
for nm, xl, xr, yt, yb in C.CFG.get("wall", []):
    wall_panel(nm, xl, xr, yt, yb, Zn)

FLOORS = [("floor", [C.X_at(XW, d_n), Zn], [C.X_at(XE, d_n), Zs_in])]

if __name__ == "__main__":
    write(FLOORS, {"room": 0.0, "wall_top": TOP, "south_wall_top": HS})
