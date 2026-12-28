"""The hub's 3D blockout (the lobby, assets/lounge/hub.png), measured off the picture through its solved camera with
the toolkit in tools/hub3d/blockout.py (front, P, side_wall, slab, wall_panel ...; its docstring explains them).
Run through tools/hub3d/layout.py (HUB3D_ROOM=hub, the default). Output: assets/lounge/hub3d/src/layout.json.
"""
import json, os, sys
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import hubcam as C
from blockout import *  # (the toolkit: SOLIDS, front, P, side_wall ...)
import blockout as B

# The outside level (the aprons, the foot of the south wall's outer face): five risers down from the room floor at
# the HANGAR stairs (rows from a luminance profile over x 700..760: (riser top, riser foot)).
RISERS = [(789.5, 799.0), (812.5, 823.0), (837.5, 848.0), (861.5, 872.0), (884.5, 891.0)]
Y_OUT_EARLY = 0.0
for _a, _b in RISERS:
    Y_OUT_EARLY = C.Y_at(_b, C.depth_at(_a, Y_OUT_EARLY))

# ================================================================== furniture
# Every loose piece is its own prop (kw prop=<object name>, set=<the group it moves with>): its own object in the
# .blend / glb, its own texture, its own shadow decal. group "props" marks them off from the room's shell.
# --- the mess table and its eight chairs (drawn nearly top-down: the top's front face is 4 px) ---
P("mess_table", "mess", 690, 845.5, 579, 575, 435)
for i, (xl, xr) in enumerate([(702.5, 755), (778.75, 830)]):
    P("mess_chair_n%d" % (i + 1), "mess", xl, xr, 440, 436, 387.5)          # (their fronts tuck under the table)
    P("mess_chair_s%d" % (i + 1), "mess", xl, xr, 637.5, 630, 579)
for side, (xl, xr) in zip("we", [(647.5, 690), (845.5, 890)]):
    for i, (yb, yt) in enumerate([(512, 445), (580, 512)]):
        P("mess_chair_%s%d" % (side, i + 1), "mess", xl, xr, yb, yb - 5, yt)

# --- the sofa corner ---
S0 = P("sofa", "sofa_corner", 222.5, 412.5, 637.5, 625, 587.5)
front("sofa", "props", 222.5, 412.5, 587.5, 570, 552.5, base=top_of(S0), prop="sofa", set="sofa_corner")  # its back
# coffee table: the top slab from its front apron (715..721), its height from the legs (on the floor at 736)
d_ct = C.depth_at(736)
ct_top, ct_bot = C.Y_at(715, d_ct), C.Y_at(721, d_ct)
d_ctb = C.depth_at(645, ct_top)
CT = dict(prop="coffee_table", set="sofa_corner")
raybox("coffee_table", "props", 253.75, 372.5, d_ct, d_ctb, ct_bot, ct_top, **CT)
for xl, xr in [(260, 270), (356, 367)]:
    raybox("coffee_table", "props", xl, xr, d_ct, d_ct + 0.25, 0, ct_bot, **CT)
    raybox("coffee_table", "props", xl, xr, d_ctb - 0.25, d_ctb, 0, ct_bot, **CT)
A0 = P("armchair", "sofa_corner", 405, 470, 757.5, 745, 613.75)
front("armchair", "props", 450, 470, 745, 735, 613.75, base=top_of(A0), prop="armchair", set="sofa_corner")

# --- the north side: the MISSION BOARD (a free-standing frame, feet on the floor at 258.75) and its console, the
#     ARCHIVE desk with its monitors, chair and the bookshelf (4x crops) ---
P("mission_board", "mission", 338, 586.25, 258.75, 123, 116.25)
P("board_console", "mission", 397.5, 512.5, 293.75, 266.5, 223.75)
desk = P("archive_desk", "archive", 950.5, 1142.5, 256.25, 212.5, 163.75)
front("archive_desk", "props", 957.5, 1130, 192.5, 140, 132.5, base=top_of(desk), prop="archive_desk", set="archive")  # monitors
P("archive_chair", "archive", 1013.75, 1072.5, 273.75, 262, 220)
P("bookshelf", "archive", 1146.25, 1191.25, 236.25, 160, 145)
# --- the pool table (GPT's, painted in), the hub's two prop sprites (PEEPMASTER and the jukebox: drawn over the
#     picture by the game, composited into the target: target.py) ---
P("pool_table", "pool_table", 1127, 1276, 688, 681, 603)
P("peepmaster", "peepmaster", 1232, 1331, 262, 129, 117)
P("jukebox", "jukebox", 1399, 1427, 756, 706, 698)
# --- the plants: a solid from the pot's foot to the leaves' top (its top face ~22 px deep in the picture) ---
for nm, xl, xr, yb, yt in [("plant_briefing_w", 600, 649, 222.7, 128.3), ("plant_briefing_e", 881, 931.3, 223.3, 126.7),
                           ("plant_ne_nook", 1232, 1278, 515, 446), ("plant_quarters", 233, 277, 500, 443),
                           ("plant_sw", 80, 137, 801.7, 735), ("plant_se", 1358, 1422, 803.3, 739),
                           ("plant_hall", 522.5, 567.5, 949, 869), ("plant_se_small", 1421.7, 1450, 805, 786.7)]:
    base = Y_OUT_EARLY if yb > 900 else 0.0
    P(nm, nm, xl, xr, yb, yt, yt - 2, base=base)  # (upright and thin: the whole painted plant on its front face)
# --- the benches: the QUARTERS nook's and the NE nook's (padded, against their back walls) ---
P("bench_quarters", "bench_quarters", 147, 240, 500, 488, 463)
P("bench_ne_nook", "bench_ne_nook", 1312.5, 1395, 468, 458, 437)  # (437: its top's back edge on a whole row, no texel tie)
# --- the TV on the west wall (GPT's, seen nearly edge-on along the wall): a slim panel standing at the wall ---
P("tv", "tv", 102, 129, 735, 640, 628)

# ================================================================== architecture
# ---- the north wall: its face meets the floor at y 208 (the dark contact line at 207), its cap's front edge at
#      67.8 and back edge at 55.7 (LSD lines over x 324..632 and 931..1210) ----
NW_TOP = C.Y_at(67.8, C.depth_at(208))      # ~3.63 m
Zn = zrow(208, 0)                            # the north wall's face
Znb = zrow(55.7, NW_TOP)                     # its back
n_w = front("north wall W", "north", 316, 640, 208, 67.8, 55.7, ray=False)  # (to the BRIEFING bay's side wall)
n_e = front("north wall E", "north", 895, 1188, 208, 67.8, 55.7, ray=False)
# the NW lamp alcove (x 237..316): its back wall set into the wall (floor contact 186.6), under a lintel whose
# face runs from the cap down to 77.7
lint_bot = C.Y_at(77.7, C.D - Zn)
dn = C.D - Zn
box("north lintel NW", "north", [C.X_at(237, dn), lint_bot, Znb], [C.X_at(316, dn), NW_TOP, Zn])
Zr = zrow(186.6, 0)
box("NW alcove back", "north", [C.X_at(237, dn), 0, Zr - 0.05], [C.X_at(316, dn), lint_bot, Zr])  # (thin: its top stays hidden behind the lintel)
# ---- the BRIEFING bay: a taller block set back from the wall (face to the floor at 183.3, cap 37.5 / 19.2),
#      the double door recessed in it (door bottom 175, door top 91) ----
d_b0 = C.depth_at(183.3)
B_TOP = C.Y_at(37.5, d_b0)
front("BRIEFING block W", "north", 655, 712.5, 183.3, 37.5, 19.2, ray=False)
front("BRIEFING block E", "north", 822.5, 878, 183.3, 37.5, 19.2, ray=False)
door_top = C.Y_at(91, d_b0)
box("BRIEFING lintel", "north", [C.X_at(712.5, d_b0), door_top, zrow(19.2, B_TOP)], [C.X_at(822.5, d_b0), B_TOP, C.D - d_b0])
# the bay's side walls: north-south caps from the block back to the main wall (x 640..654 and 878..895, the L of
# the cap at 18 .. 55)
def xw(x, y, Y):
    return C.on_height(x, y, Y)[0]


for nm, xa, xb in [("BRIEFING bay W", 640, 655), ("BRIEFING bay E", 878, 895)]:
    box(nm, "north", [xw(xa, 40, B_TOP), 0, zrow(18.1, B_TOP)], [xw(xb, 40, B_TOP), B_TOP, Zn])
d_door = C.depth_at(175)
box("BRIEFING doors", "north", [C.X_at(712.5, d_b0), 0, C.D - d_door - 0.3], [C.X_at(822.5, d_b0), door_top, C.D - d_door])
# ---- the NW corner: the north-south wall west of the lamp alcove (cap from x 215 to 234, 55.7 .. 250) ----
side_wall("NW wall", "west", NW_TOP, ((215.0 + 0.0483 * (57 - 153), 57), (215.0 + 0.0483 * (153 - 249) * -1, 249)),
          ((233.8 - 0.0406 * 51, 69), (233.8 + 0.0406 * 52, 172)), None, Znb, zrow(317.3, 0))  # (ends at the poster nook: the poster is drawn in front of its cap)
# ---- the NE corridor (x 1188..1357): a closed shutter at its back, its side walls drawn without convergence ----
front("NE shutter wall", "north", 1228, 1337, 182, 68, 55.7, ray=False)
front_h("NE corridor W wall", "north", 1208, 1228, 222, NW_TOP, 53)  # (round 2 widened the nook: only its narrow north end stands; the floor beside the bookshelf is open)
front_h("NE corridor E wall", "north", 1337, 1357, 318, NW_TOP, 60)

# ---- the west side ----
# the poster nook (x 117..213): its back wall (cap 236.8 / 248.5, face to 317.3) and its west wall
front("poster nook back", "west", 117, 237, 317.3, 248.5, 236.8, ray=False)
PN_TOP = C.Y_at(248.5, C.depth_at(317.3))
# the QUARTERS nook (x 85..268): back wall (cap 317.3 / 351.9, face to 488.3), its east pillar (268..300)
q_b = front("QUARTERS nook back", "west", 85, 268, 488.3, 351.9, 317.3, ray=False)
Q_TOP = top_of(q_b)
front_h("QUARTERS nook pillar", "west", 268, 300, 508, Q_TOP, 330)
# the west wall: its top from the outer edge (x 68.6 at y 410, 47.4 at 757) to the inner edge (97 at 600),
# its room face down to the floor at x ~108
# (the side walls' caps run into the south wall's cap at the same rows: they are the south wall's height; the
#  south wall stands on the outside level, worked out from the HANGAR stairs below: computed here first)
_lvl = 0.0
for _a, _b in [(789.5, 799.0), (812.5, 823.0), (837.5, 848.0), (861.5, 872.0), (884.5, 891.0)]:
    _lvl = C.Y_at(_b, C.depth_at(_a, _lvl))
S_D = C.depth_at(930.7, _lvl)
S_TOP = C.Y_at(823, S_D)
Zs_in = zrow(804, S_TOP)  # the south wall's room face
side_wall("west wall", "west", S_TOP, ((68.6, 410), (47.4, 757)), ((99.5, 520), (95.0, 740)),
          ((109, 520), (104, 760)), zrow(340, S_TOP), Zs_in)

# ---- the east side ----
# the NE nook: its west pillar (x 1240..1290, cap 318 / 345), its back wall (x 1290..1410, face to 470,
# lintel face 345..365), the upper nook's back wall (x 1355..1420, cap 236.8 / 249, face to 317.8)
front_h("NE nook pillar", "east", 1240, 1290, 511, NW_TOP, 318)
ne_d = C.depth_at(470)
front("NE nook back", "east", 1290, 1410, 470, 365, 352.3, ray=False)
front("NE upper nook back", "east", 1357, 1420, 317.8, 249, 236.8, ray=False)
# the east wall (cap from the inner edge ~1450 to the outer edge 1472.6 @ 500 / 1486.5 @ 734; its room face,
# GPT's OFFICES door in it, drawn wide: down to the floor at x ~1418)
side_wall("east wall", "east", S_TOP, ((1472.6, 500), (1486.5, 734)), ((1449, 420), (1462, 700)),
          ((1416, 520), (1426, 760)), zrow(330, S_TOP), Zs_in)

# ---- the HANGAR stairs (x 668..868): the room floor's edge at 789.5, five risers down (dark bands, rows from a
#      luminance profile at x 700..760) to the apron at 891 ----
RISERS = [(789.5, 799.0), (812.5, 823.0), (837.5, 848.0), (861.5, 872.0), (884.5, 891.0)]
lvl, z_prev = 0.0, None
d_prev = C.depth_at(770.5, 0.0)  # the landing's back (the floor's edge line)
for k, (a, b) in enumerate(RISERS):
    d_f = C.depth_at(a, lvl)        # this step's front (its riser) at its own level
    low = C.Y_at(b, d_f)            # the riser's foot: the next level down
    raybox("stair %d" % k, "stairs", 668, 868, d_f, d_prev, low, lvl)
    lvl, d_prev = low, d_f
Y_OUT = lvl  # the outside level (the aprons, the foot of the south wall's outer face)
# the HANGAR apron (668..868): top 891 .. 990.5, its lip down to 1010.5; the side aprons (560..668, 868..980)
slab("HANGAR apron", "stairs", 668, 868, 891, 990.5, 1010.5, Y_OUT)
slab("apron W", "stairs", 560, 668, 905, 967, 987.5, Y_OUT)  # (967, not 966.5: a face edge on a pixel row's centre is a texel tie)
slab("apron E", "stairs", 868, 980, 905, 967, 987.5, Y_OUT)
# the HALL OF HEROES apron (268..500): top 924 .. 973.5, lip to 987.5
slab("HALL apron", "south", 268, 500, 921, 973.5, 987.5, Y_OUT)

# ---- the south wall: cap 804 .. 823, face 823 .. 930.7 down to the outside level ----
for nm, xl, xr in [("south wall W", 47, 280), ("south wall mid W", 500, 612), ("south wall E", 925, 1490)]:
    front("%s" % nm, "south", xl, xr, 930.7, 823, 804, base=Y_OUT, ray=False)
# the HALL OF HEROES block (x 280..500): the door frame proud of the wall, its sign on top (793)
front("HALL block", "south", 280, 500, 921, 806, 793, base=Y_OUT, ray=False)
# the HANGAR stair pillars
front("stair pillar W", "south", 612, 668, 905, 750, 735, base=Y_OUT)
front("stair pillar E", "south", 868, 925, 905, 750, 735, base=Y_OUT)

# ================================================================== wall decorations (props too)
Z_PN = zrow(317.3, 0)    # the poster nook's back wall
Z_QN = zrow(488.3, 0)    # the QUARTERS nook's back wall
wall_panel("poster_briefing", 613, 646, 81, 129, Zn)  # (whole columns and rows: an edge on a pixel centre (645.5) made a GPU / raster texel tie down the whole column)
wall_panel("roster_nook", 143, 182, 269, 316, Z_PN)
wall_panel("poster_nook", 197, 236, 262, 318, Z_PN)
wall_panel("roster_quarters", 176, 219, 395, 448, Z_QN)
wall_panel("clock", 1135.5, 1166, 85, 115.5, Zn)

# ================================================================== the floors and the void
# The room floor (Y = 0) as rectangles following the room's outline (no floor where the painting shows the void
# around the building; none over the stairs, which go down from it).
STAIR_X0, STAIR_X1 = min(c[0] for s in SOLIDS if s["name"] == "stair 0" for c in s["corners"]), \
    max(c[0] for s in SOLIDS if s["name"] == "stair 0" for c in s["corners"])
Z_LAND = max(c[2] for s in SOLIDS if s["name"] == "stair 0" for c in s["corners"])  # the landing's front
Z_STAIR = min(c[2] for s in SOLIDS if s["name"] == "stair 0" for c in s["corners"])  # the top step's back
FLOORS = [
    ("floor N", [-14.9, -10.7], [15.0, -6.09]),
    ("floor NW-NE", [-17.1, -6.09], [16.5, -1.12]),
    ("floor mid", [-18.1, -1.12], [17.5, Z_STAIR]),
    ("floor SW", [-18.1, Z_STAIR], [STAIR_X0, Zs_in]),
    ("floor SE", [STAIR_X1, Z_STAIR], [17.5, Zs_in]),
]


# ================================================================== output
if __name__ == "__main__":
    write(FLOORS, {"room": 0.0, "outside": Y_OUT, "north_wall_top": NW_TOP, "south_wall_top": S_TOP})
