"""The HANGAR's 3D blockout (assets/lounge/hangar.png, round-2 art: the partition gone, the TSF terminal on its own
desk), measured off the picture (4x / 3x crops, tools/hub3d/crop_ruler.py) through its solved camera with the toolkit in
tools/hub3d/blockout.py. Run through tools/hub3d/layout.py with HUB3D_ROOM=hangar. Output:
assets/lounge/rooms3d/hangar/src/layout.json.

The room: a long hall seen from the south, its floor at Y = 0 (1 floor tile = 1 m; the camera is much nearer than the
hub's: f 6665 px, 106 m up). The north wall (4 m) with the BAY block (6 m) and its big opening onto the outside apron
and the dusk sky; the west and east walls (GPT drew their caps splayed wider than the room's convergence: side_wall
follows the painted lines, so the faces are battered); the two maintenance GANTRIES either side of the bay (fixed
architecture: shell) with the crossbar overhead; the stair posts. Every crate stack, tank, cart, plant, the workbench
and the TSF terminal's desk is a loose prop. The TSF itself is not in the room: the lounge draws it (MechSprite) at the
layout's 'bay' point, depth-tested against this room.
"""
import os, sys
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import hubcam as C
from blockout import *  # (the toolkit: SOLIDS, front, P, side_wall ...)
import blockout
# (2026-10-17: the props measured to their painted outline's outer edge, so their solids are grown 1.5 px, not 4: the
#  silhouettes land on the painted edges - tools/hub3d/edge_check.py - and the occlusion with them)
blockout.MARGIN = 1.5

# ================================================================== architecture
# ---- the north wall: face to the floor at 212, cap front edge 83, back 72 (x 165..487 and 1035..1372) ----
NW_TOP = C.Y_at(83, C.depth_at(212))      # ~4.0 m
Zn = zrow(212, 0)
front("north wall W", "north", 150, 487, 212, 83, 72, ray=False)
front("north wall E", "north", 1035, 1385, 212, 83, 72, ray=False)
# ---- the BAY block: taller (cap 30 / 18), its face to the floor at 207; the opening x 610..925 from the floor up to
#      its frame's lintel (row 65); through it the outside apron (rows 185 .. 140) and the dusk sky ----
BAY_TOP = C.Y_at(30, C.depth_at(207))
d_bay = C.depth_at(207)
Zb = C.D - d_bay
Zbb = zrow(18, BAY_TOP)
front("bay wall W", "north", 487, 610, 207, 30, 18, ray=False)
front("bay wall E", "north", 925, 1035, 207, 30, 18, ray=False)
lint_bot = C.Y_at(65, d_bay)
box("bay lintel", "north", [C.X_at(610, d_bay), lint_bot, Zbb], [C.X_at(925, d_bay), BAY_TOP, Zb])
# the outside: the apron (painted with its own perspective: rows 185 .. 140 at the floor level) and a backdrop plane
# with the sky; group "north" (not the room's floor: nobody walks out there)
Z_far = zrow(140, 0)
box("bay apron", "north", [C.X_at(560, d_bay), -0.05, Z_far], [C.X_at(975, d_bay), 0.0, Zb - 0.4])
d_far = C.D - Z_far
box("bay sky", "north", [C.X_at(560, d_far), 0.0, Z_far - 0.3], [C.X_at(975, d_far), C.Y_at(40, d_far), Z_far])

# ---- the side walls: the cap's outer edge, the cap / face edge and the face's foot (4x crops; the lower west wall
#      is drawn steeper than its foot, so the faces are battered) ----
Z_S = 32.0  # (beyond the picture's bottom edge)
WWALL = side_wall("west wall", "west", NW_TOP, ((147, 197), (33, 550)), ((163, 197), (50, 550)),
                  ((187, 197), (47, 900)), Zn, Z_S)
EWALL = side_wall("east wall", "east", NW_TOP, ((1386, 180), (1506, 600)), ((1368, 180), (1476, 600)),
                  ((1351, 200), (1489, 900)), Zn, Z_S)

# ---- the gantries either side of the bay (fixed: the shell). Each: the main frame (tower, raised walkway, consoles
#      and the hazard boxes at its foot: front to the floor at 592, its tower's top at ~180), its access stair on the
#      outer side, and the crossbar overhead between the towers (rows 200..268, hung above the floor at row 490) ----
G_TOP = 4.5


def raised(name, xl, xr, y_feet, y_bot, y_top, y_back):
    """A deck held up off the floor: its front face (rows y_top .. y_bot) stands over the floor row y_feet (the posts
    under it), its top runs back to row y_back."""
    d_f = C.depth_at(y_feet)
    Y1 = C.Y_at(y_top, d_f)
    raybox(name, "gantry", xl, xr, d_f, C.depth_at(y_back, Y1), C.Y_at(y_bot, d_f), Y1)


# Each gantry, measured part by part off 4x crops (2026-10-17: it was one coarse box that also swallowed the carts
# beside it): the tower (behind), the aisle up its outer side (a floor-level walkway between rails: a low solid), the
# access stair beyond it, the CAUTION deck on its posts, the terminal cabinet, the hazard post under the deck, the
# machine column and the warning-sign box at its front corner. Mirror images of each other, measured separately.
for s, (tw, ai, st, dk, co, po, cl, sg) in {
        "W": ((520, 602), (466, 521), (415, 466), (503, 587), (461, 507), (509, 537), (557, 585), (554, 590)),
        "E": ((938, 1012), (1012, 1062), (1062, 1120), (948, 1030), (1035, 1076), (997, 1022), (948, 975), (945, 980))}.items():
    front_h("gantry %s tower" % s, "gantry", tw[0], tw[1], 470, G_TOP, 180)
    front_h("gantry %s aisle" % s, "gantry", ai[0], ai[1], 492, 0.9, 262)
    front_h("gantry %s stair" % s, "gantry", st[0], st[1], 336, 1.6, 236)
    front("gantry %s stair legs" % s, "gantry", st[0], st[1], 398, 338, 336)  # (its braced legs down to the floor)
    raised("gantry %s deck" % s, dk[0], dk[1], 566, 488, 467, 445)
    front("gantry %s console" % s, "gantry", co[0], co[1], 567, 502, 491)
    front("gantry %s post" % s, "gantry", po[0], po[1], 567, 516, 512)
    front("gantry %s column" % s, "gantry", cl[0], cl[1], 553, 505, 500)
    front("gantry %s sign" % s, "gantry", sg[0], sg[1], 592, 557, 530)
d_x = C.depth_at(490)
box("gantry crossbar", "gantry", [C.X_at(602, d_x), C.Y_at(268, d_x), C.D - d_x - 1.0], [C.X_at(938, d_x), C.Y_at(200, d_x), C.D - d_x])

# ---- the stair posts either side of the steps up to the LOUNGE (lamp-lit faces 815..915, orange caps to 770) ----
front("stair post W", "posts", 632, 680, 915, 815, 770)
front("stair post E", "posts", 855, 905, 915, 815, 770)

# ================================================================== the loose props
# P(name, set, xl, xr, y_fb (feet), y_ft (front face's top edge), y_bt (the top's back edge)): ray-aligned solids
# grown MARGIN px. Crate stacks along the walls are one prop per stack (each its own object, texture and shadow).
# --- the west side ---
P("tank_w", "tank_w", 237, 281, 393, 297, 278)
def PB(prop, setname, parts):
    """A loose prop made of several boxes (a crate stack: each crate measured, 2026-10-17): parts are
    (xl, xr, y_fb, y_ft, y_bt, on) with `on` the index of the part it stands on (None: the floor). One prop, one
    texture, one shadow."""
    M = blockout.MARGIN
    out = []
    for i, (xl, xr, fb, ft, bt, on) in enumerate(parts):
        base = top_of(out[on]) if on is not None else 0.0
        out.append(front("%s#%d" % (prop, i), "props", xl - M, xr + M, fb + M * 0.5, ft, bt - M, base=base, prop=prop, set=setname))
    return out


PB("stack_w1", "stack_w1", [(155, 232, 462, 410, 366, None),     # the big green crate in front
                            (169, 213, 398, 375, 332, 0),        # the red crate on it
                            (197, 237, 375, 320, 296, None),     # the tall dark cases behind
                            (145, 178, 400, 330, 314, None)])    # the slim cases on the wall side
P("rack_w", "rack_w", 112, 200, 621, 560, 442)
P("crates_w_green", "crates_w_green", 190, 241, 620, 542, 499)
PB("pallet_sw", "pallet_sw", [(37, 148, 850, 800, 712, None),    # the raised pallet deck
                              (45, 116, 788, 762, 710, 0),        # the grey case on it
                              (116, 138, 785, 760, 731, 0),       # the small blue case
                              (93, 131, 722, 690, 660, 0),        # the drum at its back
                              (99, 163, 720, 657, 612, None)])    # the big green crate behind it
P("crate_sw", "crate_sw", 173, 217, 730, 687, 665)
P("plant_sw", "plant_sw", 40, 95, 897, 800, 798)
# the NW yard: the pallet cage, the blue crate in front of it, the cable reel and the red cart
P("cage_nw", "nw_yard", 338, 425, 336, 296, 205)
P("crate_nw_blue", "nw_yard", 322, 404, 391, 365, 329)
P("reel_nw", "reel_nw", 344, 407, 431, 415, 394)
P("cart_nw", "cart_nw", 429, 457, 442, 416, 396)
P("cart_w", "cart_w", 390, 434, 594, 561, 532)
P("crates_w_mid", "crates_w_mid", 391, 491, 740, 707, 696)
# the row south of the old partition line (west of the stairs)
P("plant_s_w", "plant_s_w", 255, 303, 908, 812, 810)
P("crate_s1", "crates_s_w", 310, 357, 902, 867, 833)
P("crate_s2", "crates_s_w", 358, 383, 902, 857, 832)
P("crate_s3", "crates_s_w", 387, 480, 898, 872, 833)
P("crate_s4", "crates_s_w2", 500, 545, 913, 860, 832)
P("crate_s5", "crates_s_w2", 548, 623, 910, 883, 835)

# --- the east side ---
P("tank_e", "tank_e", 1254, 1299, 394, 295, 277)
P("stack_e1", "stack_e1", 1300, 1385, 437, 355, 297)
P("crate_e_green", "stack_e1", 1335, 1393, 481, 439, 396)
P("crates_e_small", "stack_e1", 1284, 1340, 501, 455, 437)
P("crates_e_pair", "crates_e_pair", 1350, 1403, 525, 495, 478)
P("cab_e_tall", "stack_e2", 1293, 1330, 625, 577, 537)
P("cab_e_red", "stack_e2", 1322, 1360, 617, 552, 512)
P("crate_e_big", "stack_e2", 1345, 1428, 645, 582, 525)
P("crate_e_low", "stack_e3", 1332, 1410, 798, 743, 685)
P("cabs_e_wall", "stack_e3", 1412, 1488, 797, 740, 710)
P("plant_se", "plant_se", 1437, 1494, 885, 808, 806)
# the NE yard: the crate stack on its platform, the console cabinet in front, the red cart
PB("stack_ne", "ne_yard", [(1115, 1203, 358, 347, 292, None),    # the low platform
                           (1140, 1176, 352, 330, 314, 0),        # the case on it
                           (1121, 1157, 291, 260, 231, None),     # the grey-framed crate
                           (1163, 1197, 290, 268, 236, None),     # the green crate
                           (1157, 1192, 237, 218, 199, None)])    # the crate at the back
P("console_ne", "ne_yard", 1135, 1206, 416, 390, 360)
P("cart_ne", "cart_ne", 1076, 1106, 446, 415, 397)
P("cart_e", "cart_e", 1105, 1146, 594, 561, 532)
P("crates_e_mid", "crates_e_mid", 1045, 1115, 740, 715, 703)
# the TSF terminal's desk (the lounge's TsfConsole sprite stands on it), the workbench row east of the stairs
P("tsf_desk", "tsf_desk", 905, 1005, 677, 668, 624)
P("workbench", "workbench", 910, 1140, 917, 890, 832)
P("crates_s_e", "crates_s_e", 1138, 1220, 913, 853, 833)
P("plant_s_e", "plant_s_e", 1222, 1270, 908, 808, 806)
# --- the foreground crates along the picture's bottom edge (their feet below it; two of them drawn faded) ---
for nm, xl, xr, yt in [("ghost_sw", 165, 263, 953), ("crate_b1", 437, 493, 947), ("crate_b2", 552, 627, 968),
                       ("crate_b3", 898, 978, 966), ("crate_b4", 1013, 1073, 962), ("ghost_se", 1265, 1365, 953)]:
    P(nm, nm, xl, xr, 1040, 1000, yt)

# ================================================================== the floors and the void
# The room floor (Y = 0) as 1 m strips between the side walls' feet (the walls are splayed, so the strips step with
# them; each strip's ends stay under its wall's solid, never out in the void round the building).


def xfoot(wall, Z, side):
    c = np.array(wall["corners"])
    # bottom corners: (x0 z0, x1 z0, x1 z1, x0 z1); the room-side foot is x1 for the west wall, x0 for the east
    zn, zs = c[0][2], c[3][2]
    t = (Z - zn) / (zs - zn)
    if side == "w":
        return c[1][0] + (c[2][0] - c[1][0]) * t, c[0][0] + (c[3][0] - c[0][0]) * t
    return c[0][0] + (c[3][0] - c[0][0]) * t, c[1][0] + (c[2][0] - c[1][0]) * t


FLOORS = []
z = Zn
k = 0
while z < Z_S:
    z1 = min(z + 1.0, Z_S)
    wf0, wo0 = xfoot(WWALL, z, "w")
    wf1, wo1 = xfoot(WWALL, z1, "w")
    ef0, eo0 = xfoot(EWALL, z, "e")
    ef1, eo1 = xfoot(EWALL, z1, "e")
    xw = max(wo0, wo1) + 0.05     # (inside the wall's base at both ends of the strip)
    xe = min(eo0, eo1) - 0.05
    FLOORS.append(("floor %02d" % k, (xw, z), (xe, z1)))
    z, k = z1, k + 1


if __name__ == "__main__":
    write(FLOORS, {"room": 0.0, "north_wall_top": NW_TOP, "bay_top": BAY_TOP})
