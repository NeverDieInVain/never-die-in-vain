"""THE BASE: the squadron's building as one connected floor plan (2026-10-23), the full-3D lobby's rooms.

usage: python tools/lobby_editor/base_plan.py        -> docs/lobby_designs/base/<room>.json + docs/media/lobby3d/base_plan.png

The Developer: "rebuild the layout, keep a central lobby, north is mission briefing, use left and right more
creatively (bedrooms / shower area, a rec area, classroom, captain's office, corridor leading to other parts of the
base), keep south the hangar, position the Hall of Heroes appropriately, make sure the layout looks sensible".

REVISION 3 (the Developer, after seeing it in the game: "1 room is only present at a time, like before"; "some rooms
are now cavernously huge, from tiny and ant like"): every room is its own lounge area again, and the rooms are back
near the old hub's proportions for 1.15 m chibis at the old camera zoom (the lobby 15 x 10 m, the others 4-10 m); only
the hangar stays big enough for 18 m TSFs. The lobby holds what the hub's did (the mission board and watch, the mess
table with BETA-BASH, the TV corner, the pool table, the jukebox, the PEEPMASTER, the archive, the wing's ready bench);
the lobby opens straight onto the hangar (as the hub did); the WARDROBE is in the quarters (as the hub's was).

All rooms share ONE world (1 px = 1 cm, north up); neighbouring rooms' floors sit 60 px apart (each room's wall is
30 px thick, outward), and a door is a pair: the same centre on both rooms' facing walls ("to" / "to_door").
Furniture is written in each room's own coordinates (its floor's top-left = 0, 0).
  NORTH  the Hall of Heroes (NW), the BRIEFING room (through the lobby's north doors, the mission board beside them),
         the C.O.'s office (NE: onto the briefing room and the corridor)
  WEST   the quarters: a corridor, 4 bedrooms either side, a nook with the WARDROBE, the showers at its north end
  EAST   the base corridor (the office, the rec room, the classroom; on east to the MAIN BASE, not built); the galley
         and the main entrance off the lobby's east wall
  SOUTH  the TSF HANGAR: four bays, two parked machines, a booth, a crane, the blast door
"""
import json, math, os

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
OUT = os.path.join(ROOT, "docs", "lobby_designs", "base")
LOOK_N, LOOK_S, LOOK_W, LOOK_E = 0.0, 3.141593, 1.570796, -1.570796

ROOMS = {}


def room(name, title, floor, face_h, **kw):
    d = {"room": name, "name": title, "plan": "base", "face_h": face_h, "floor": floor, "props": [], "decor": [], "zones": [],
         "keep_clear": [], "signs": [], "doors": [], "seats": [], "stands": [], "uses": [], "spawns": [], "plants": [], "lamps": [],
         "floor_marks": [], "_o": (floor[0][0], floor[0][1])}
    d.update(kw)
    ROOMS[name] = d
    return d


def g(d, x, y):
    """Room-local -> world px."""
    return [d["_o"][0] + x, d["_o"][1] + y]


def gr(d, r):
    o = d["_o"]
    return [o[0] + r[0], o[1] + r[1], r[2], r[3]]


def prop(d, label, rect, facing="S", height=40, kind="furn", coll=True):
    p = {"label": label, "kind": kind, "rect": [float(v) for v in gr(d, rect)], "facing": facing, "height": height}
    if not coll:
        p["coll"] = None
    d["props"].append(p)
    return p


def seat(d, x, y, face, group):
    d["seats"].append({"at": g(d, x, y), "face": face, "group": group})


def use(d, label, x, y, kind="use"):
    d["uses"].append({"at": g(d, x, y), "label": label, "kind": kind})


def decor(d, label, rect, line=None):
    o = {"label": label, "rect": gr(d, rect)}
    if line is not None:
        o["line"] = d["_o"][1] + line
    d["decor"].append(o)
    return o


def spawn(d, x, y):
    d["spawns"].append(g(d, x, y))


def link(a, side_a, c, w, b, label_a, label_b, h=230, heavy=False, id_a=None, id_b=None):
    """A door between rooms a and b: on a's `side_a` wall (b is beyond it), world centre c, width w (px), height h."""
    A, B = ROOMS[a], ROOMS[b]
    opp = {"N": "S", "S": "N", "E": "W", "W": "E"}[side_a]
    la = wall_line(A, side_a, c)
    lb = wall_line(B, opp, c)
    ia, ib = id_a or b, id_b or a
    A["doors"].append({"id": ia, "label": label_a, "leads": label_a.title(), "side": side_a, "c": c, "w": w, "line": la, "h": h,
                       "heavy": heavy, "to": b, "to_door": ib})
    B["doors"].append({"id": ib, "label": label_b, "leads": label_b.title(), "side": opp, "c": c, "w": w, "line": lb, "h": h,
                       "heavy": heavy, "to": a, "to_door": ia})


def exit_door(a, side, c, w, label, h=230, heavy=False, id_=None):
    """A door to somewhere not built (stays shut)."""
    A = ROOMS[a]
    A["doors"].append({"id": id_ or label.lower().replace(" ", "_"), "label": label, "leads": label.title(), "side": side, "c": c,
                       "w": w, "line": wall_line(A, side, c), "h": h, "heavy": heavy, "to": "outside", "to_door": ""})


def wall_line(d, side, c):
    best = None
    for r in d["floor"]:
        x0, y0, x1, y1 = r[0], r[1], r[0] + r[2], r[1] + r[3]
        if side in "NS" and x0 <= c <= x1:
            v = y0 if side == "N" else y1
        elif side in "EW" and y0 <= c <= y1:
            v = x0 if side == "W" else x1
        else:
            continue
        if best is None or (v < best if side in "NW" else v > best):
            best = v
    assert best is not None, (d["room"], side, c)
    return best


# ---------------------------------------------------------------- the rooms (world px)
lobby = room("lobby", "THE LOBBY", [[0, 0, 1500, 1000]], 380, wall_tex="wall_hub", wall_u=570)  # (the hub's own steel, layered)
hall = room("hall", "HALL OF HEROES", [[0, -660, 400, 600]], 380)
brief = room("briefing", "BRIEFING ROOM", [[460, -860, 1000, 800]], 360)
office = room("office", "C.O. OFFICE", [[1520, -560, 600, 500]], 340)
corr = room("corridor", "BASE CORRIDOR", [[1560, 0, 1800, 240]], 330)
rec = room("rec", "REC ROOM", [[2180, -760, 900, 700]], 340)
cls = room("classroom", "CLASSROOM / SIMULATORS", [[2070, 300, 900, 650]], 360)
galley = room("galley", "GALLEY", [[1560, 300, 450, 290]], 320)
entrance = room("entrance", "MAIN ENTRANCE", [[1560, 650, 450, 350]], 340)
hangar = room("hangar", "TSF HANGAR", [[-1440, 1060, 4400, 2800]], 2600, wall_style="hangar", camera_zoom=0.6)
quarters = room("quarters", "QUARTERS", [[-780, -1000, 220, 2000], [-560, 60, 500, 180]], 320)
showers = room("showers", "SHOWERS / TOILETS / LAUNDRY", [[-1220, -1560, 1100, 500]], 320)
SLOTS = [(-1000, -700), (-640, -340), (300, 600), (660, 960)]
for i, (y0, y1) in enumerate(SLOTS):
    room("bedroom_%d" % (i + 1), "BEDROOM %02d" % (i + 1), [[-500, y0, 380, y1 - y0]], 300)  # east row
    room("bedroom_%d" % (i + 5), "BEDROOM %02d" % (i + 5), [[-1220, y0, 380, y1 - y0]], 300)  # west row

# ---------------------------------------------------------------- the doors (world centres)
link("lobby", "N", 760, 240, "briefing", "BRIEFING", "LOBBY", 240)
link("lobby", "N", 110, 160, "hall", "HALL OF HEROES", "LOBBY")
link("lobby", "E", 120, 200, "corridor", "BASE CORRIDOR", "LOBBY", id_a="offices", id_b="lounge")
link("lobby", "E", 445, 180, "galley", "GALLEY", "LOBBY")
link("lobby", "E", 825, 220, "entrance", "MAIN ENTRANCE", "LOBBY", 240)
link("lobby", "W", 150, 180, "quarters", "QUARTERS", "LOBBY")
link("lobby", "S", 760, 240, "hangar", "HANGAR", "LOBBY", 260)
exit_door("entrance", "S", 1785, 240, "OUTSIDE", 250)
link("briefing", "E", -300, 140, "office", "C.O. OFFICE", "BRIEFING")
link("corridor", "N", 1820, 160, "office", "C.O. OFFICE", "CORRIDOR", id_b="offices")
link("corridor", "N", 2570, 200, "rec", "REC ROOM", "CORRIDOR", id_b="offices")
link("corridor", "S", 2800, 180, "classroom", "CLASSROOM", "CORRIDOR", id_b="offices")
exit_door("corridor", "E", 120, 200, "MAIN BASE", 240)
exit_door("hangar", "S", 760, 1200, "BLAST DOOR", 2000, heavy=True)
link("quarters", "N", -670, 160, "showers", "SHOWERS", "QUARTERS")
for i, (y0, y1) in enumerate(SLOTS):
    c = (y0 + y1) / 2
    link("quarters", "E", c, 120, "bedroom_%d" % (i + 1), "%02d" % (i + 1), "QUARTERS", id_a="r%d" % (i + 1), id_b="door")
    link("quarters", "W", c, 120, "bedroom_%d" % (i + 5), "%02d" % (i + 5), "QUARTERS", id_a="r%d" % (i + 5), id_b="door")
for i in range(8):
    ROOMS["bedroom_%d" % (i + 1)]["doors"][0]["room"] = i + 1

# ---------------------------------------------------------------- the lobby (1500 x 1000): the hub's amenities
# a clear walk north-south down the middle (briefing <-> hangar); the pool corner and the TV corner west, the mess
# table and the mission board east
d = lobby
# REVISION 5 (the Developer 2026-10-24: back to the ORIGINAL HUB's art direction and arrangement - "Hub layout too";
# GPT: "retain the current orthographic projection, doorway logic and navigation ... dark industrial steel, thick
# structural pillars, atmospheric lighting, detailed sci-fi furniture, military signage, floor markings and distinct
# communal activity zones"): the mission board and its watch console NW by the briefing doors, the archive terminal NE,
# the mess table as the centrepiece on a marked zone, the sofa corner SW facing the TV on the west wall, the pool table
# in the east bay, the jukebox and PEEPMASTER on the north wall's east end; amber lane lines round every zone, the
# winged emblem and a chevron in front of the briefing doors, floor vents, pilasters with amber sconces.
# (Things by the side walls stand clear of their lean: the walls lean in ~0.25 cm per cm of height.)
prop(d, "PILASTER", [0, 0, 40, 20], "S", 380, coll=False)
prop(d, "PILASTER", [1460, 0, 40, 20], "S", 380, coll=False)
p = prop(d, "BOARD", [240, 0, 357, 34], "S", 230, "use"); use(d, "BOARD", 320, 120)
p["sx"] = 357 / 420.0  # (the board's model, scaled to fit between the Hall of Heroes and the briefing doors)
prop(d, "WATCH", [383, 40, 70, 50], "S", 120, "use"); use(d, "WATCH", 418, 140)
prop(d, "plant", [578, 30, 44, 44], "S", 70); prop(d, "plant", [902, 30, 44, 44], "S", 70)
prop(d, "ARCHIVE", [965, 0, 260, 74], "S", 110, "use"); use(d, "ARCHIVE", 1035, 150)
seat(d, 1035, 105, LOOK_N, "computer")  # (the lounge's CRT terminal seat)
prop(d, "CLOCK", [1065, 0, 60, 30], "S", 230, coll=False)
prop(d, "JUKEBOX", [1255, 0, 64, 56], "S", 110, "use"); use(d, "JUKEBOX", 1287, 120)
prop(d, "PEEPMASTER", [1345, 0, 100, 70], "S", 150, "use"); use(d, "PEEPMASTER", 1395, 135)
# the mess table, the centrepiece
prop(d, "MESS TABLE", [620, 380, 260, 260], "S", 45)
for x in (685, 815):
    seat(d, x, 350, LOOK_S, "table"); seat(d, x, 670, LOOK_N, "table")
for y in (445, 575):
    seat(d, 590, y, LOOK_E, "table"); seat(d, 910, y, LOOK_W, "table")
d["points"] = {"cards": g(d, 750, 510)}
d["zones"] += [{"rect": gr(d, [520, 290, 460, 440]), "label": "MESS"}]
decor(d, "zone", [520, 290, 460, 440])
# the sofa corner, facing the TV on the west wall
prop(d, "TV", [40, 620, 50, 220], "E", 70, "tv")
d["tv_at"] = g(d, 120, 730)
prop(d, "coffee table", [170, 690, 140, 70], "S", 26)
prop(d, "sofa", [150, 575, 180, 72], "S", 40)
for x in (195, 240, 285):
    seat(d, x, 605, LOOK_S, "sofa")
prop(d, "sofa", [334, 650, 72, 180], "W", 40)
for y in (695, 740, 785):
    seat(d, 365, y, LOOK_W, "sofa")
d["zones"] += [{"rect": gr(d, [110, 540, 330, 330]), "label": "LOUNGE"}]
decor(d, "zone", [110, 540, 330, 330])
prop(d, "FOUNTAIN", [50, 300, 40, 50], "E", 135)
# the pool table, the east bay
prop(d, "POOL", [1130, 580, 240, 130], "S", 34)
d["keep_clear"].append({"rect": gr(d, [1030, 490, 440, 310]), "label": "POOL: CUE ROOM"})
for at in ([1090, 645], [1410, 645], [1190, 540], [1310, 540], [1190, 750], [1310, 750]):
    d["stands"].append({"at": g(d, *at), "kind": "pool"})
d["zones"] += [{"rect": gr(d, [1030, 490, 420, 310]), "label": "POOL"}]
# the briefing approach: the emblem, a chevron, its lane
decor(d, "insignia", [690, 175, 140, 80])
decor(d, "chevron", [720, 60, 80, 50])
d["zones"] += [{"rect": gr(d, [610, 30, 300, 230]), "label": "BRIEFING APPROACH"}]
# the wing's ready bench by the hangar doors, a pilot's duffel, plants, floor vents
prop(d, "bench", [950, 955, 240, 40], "N", 24)
for x in (980, 1040, 1100, 1160):
    seat(d, x, 975, LOOK_N, "ready")
prop(d, "DUFFEL", [1210, 930, 55, 35], "S", 30, coll=False)
prop(d, "plant", [40, 945, 50, 50], "S", 70); prop(d, "plant", [1430, 945, 50, 50], "S", 70)
for r in ([470, 230, 50, 30], [1000, 300, 50, 30], [480, 900, 50, 30], [1330, 880, 50, 30]):
    prop(d, "VENT", r, "S", 1, coll=False)
# (GPT, comparing with the hub: grime and wear, signage plaques, clusters of work clutter)
for (r, side) in (([0, 0, 1500, 70], "N"), ([0, 0, 60, 1000], "W"), ([1440, 0, 60, 1000], "E")):
    decor(d, "grime", r)["side"] = side
for r in ([30, 30, 160, 55], [640, 30, 240, 60], [640, 900, 240, 90], [1440, 20, 60, 200], [1440, 345, 60, 200], [1440, 725, 60, 200]):
    decor(d, "wear", r)
prop(d, "BIN", [1235, 30, 30, 30], "S", 35, coll=False)
prop(d, "BIN", [430, 840, 30, 30], "S", 35, coll=False)
prop(d, "SUPPLY CRATES", [1360, 900, 100, 50], "S", 72)
prop(d, "RADIO", [478, 50, 48, 28], "S", 150)
d["signs"] = [{"text": "MISSION BOARD", "x": 418, "z": 300}, {"text": "ARCHIVE", "x": 1095, "z": 250}]
for k in range(8):
    spawn(d, 960 + (k % 4) * 70, 800 + (k // 4) * 70)

# ---------------------------------------------------------------- the main entrance (450 x 350)
d = entrance
prop(d, "SECURITY DESK", [250, 60, 180, 80], "W", 70, "use"); use(d, "SECURITY DESK", 200, 100)
prop(d, "RECRUIT", [20, 10, 70, 40], "S", 120, "new"); use(d, "RECRUIT", 55, 110, "new")
prop(d, "plant", [390, 290, 50, 50], "S", 70)
spawn(d, 150, 250)

# ---------------------------------------------------------------- briefing (1000 x 800): the screen, the podium, two rows
d = brief
decor(d, "projector screen", [200, -20, 600, 20], line=0)
prop(d, "PODIUM", [430, 100, 140, 70], "S", 100, "use"); use(d, "PODIUM", 500, 200)
prop(d, "flag", [130, 10, 50, 40], "S", 200); prop(d, "flag", [820, 10, 50, 40], "S", 200)
for y in (280, 480):
    prop(d, "DESK ROW", [200, y, 740, 56], "N", 50)
    for k in range(4):
        seat(d, 292 + k * 185, y + 90, LOOK_N, "brief")
prop(d, "cabinets", [10, 150, 60, 300], "E", 120)
prop(d, "COMMS", [930, 120, 60, 250], "W", 80)
prop(d, "plant", [20, 20, 50, 50], "S", 70); prop(d, "plant", [930, 740, 50, 50], "S", 70)
spawn(d, 300, 700)

# ---------------------------------------------------------------- the C.O.'s office (600 x 500)
d = office
prop(d, "DESK", [190, 70, 220, 90], "S", 70, "use"); use(d, "DESK", 300, 230)
prop(d, "her chair", [275, 10, 50, 50], "S", 60, coll=False)  # (she sits in it: not a block)
prop(d, "chair", [210, 200, 36, 36], "N", 45); prop(d, "chair", [354, 200, 36, 36], "N", 45)
prop(d, "sofa", [510, 250, 80, 200], "W", 40)
for y in (290, 370):
    seat(d, 550, y, LOOK_W, "sofa")
prop(d, "coffee table", [420, 290, 60, 120], "S", 26)
prop(d, "bookcase", [10, 10, 60, 160], "E", 200)
prop(d, "cabinets", [10, 360, 60, 130], "E", 110)
prop(d, "COMMS", [530, 10, 60, 160], "W", 60)
prop(d, "flag", [130, 10, 44, 34], "S", 200, coll=False); prop(d, "flag", [430, 10, 44, 34], "S", 200, coll=False)  # (thin poles: the lane behind her desk stays open)
decor(d, "rug", [180, 170, 220, 160])
decor(d, "banner navy", [250, -20, 100, 20], line=0)
spawn(d, 300, 420)

# ---------------------------------------------------------------- the Hall of Heroes (400 x 600): solemn, a dead end
d = hall
prop(d, "PLINTH", [100, 250, 200, 110], "S", 45)
prop(d, "PLAQUES", [0, 60, 34, 420], "E", 170); prop(d, "PLAQUES", [366, 60, 34, 420], "W", 170)
use(d, "PLAQUES", 90, 200)  # (the lounge's WALL OF NAMES: the fallen, paged)
prop(d, "flag", [60, 10, 50, 40], "S", 210); prop(d, "flag", [290, 10, 50, 40], "S", 210)
spawn(d, 200, 500)
d["dim"] = True

# ---------------------------------------------------------------- the base corridor (1800 x 240): the lounge's OFFICES
d = corr
prop(d, "bench", [400, 10, 160, 40], "S", 24)
prop(d, "NOTICE", [600, 0, 180, 24], "S", 100)
prop(d, "FOUNTAIN", [1200, 10, 50, 40], "S", 70)
prop(d, "FIRE DOOR", [700, 0, 40, 240], "S", 240, coll=False); prop(d, "FIRE DOOR", [1400, 0, 40, 240], "S", 240, coll=False)
prop(d, "FIRE", [300, 200, 50, 40], "N", 140); prop(d, "FIRE", [1650, 200, 50, 40], "N", 140)
prop(d, "CABINETS", [960, 195, 160, 46], "N", 180)
d["zones"] += [{"rect": gr(d, [20, 20, 1760, 200]), "label": "CORRIDOR"}]
d["routes"] = {"kurenai": [g(d, 260, 120), g(d, 40, 120)]}  # her door -> the lobby's (lounge_captain.gd)
spawn(d, 100, 120)

# ---------------------------------------------------------------- the rec room (900 x 700): a quieter lounge
d = rec
prop(d, "TV", [0, 200, 50, 220], "E", 70, "tv")
prop(d, "coffee table", [140, 250, 60, 120], "S", 26)
prop(d, "sofa", [250, 205, 80, 210], "W", 40); prop(d, "sofa", [380, 205, 80, 210], "W", 40)
for x in (290, 420):
    for y in (240, 310, 380):
        seat(d, x, y, LOOK_W, "sofa")
for (tx, ty) in ((640, 120), (640, 420)):
    prop(d, "card table", [tx, ty, 110, 110], "S", 40)
    for (x, y, f) in ((tx + 55, ty - 25, LOOK_S), (tx + 55, ty + 135, LOOK_N), (tx - 25, ty + 55, LOOK_E), (tx + 135, ty + 55, LOOK_W)):
        seat(d, x, y, f, "cards")
prop(d, "bookcase", [100, 0, 180, 50], "S", 190)
prop(d, "plant", [20, 630, 50, 50], "S", 70); prop(d, "plant", [830, 20, 50, 50], "S", 70)
spawn(d, 390, 620)

# ---------------------------------------------------------------- the classroom / simulators (900 x 650)
d = cls
prop(d, "SCREEN", [860, 80, 40, 480], "W", 220)
for k in range(3):  # three full simulator pods (1.6 x 2.0 m)
    prop(d, "SIM", [40 + k * 210, 60, 160, 200], "S", 150)
    seat(d, 120 + k * 210, 200, LOOK_N, "sim")
for k in range(4):  # four desk simulators
    prop(d, "DESK", [60 + k * 190, 420, 140, 70], "S", 60, "use")
    seat(d, 130 + k * 190, 530, LOOK_N, "desk")
prop(d, "PODIUM", [760, 500, 70, 120], "W", 100, "use"); use(d, "PODIUM", 700, 560)
prop(d, "cabinets", [0, 290, 60, 110], "E", 110)
spawn(d, 730, 100)

# ---------------------------------------------------------------- the galley (450 x 290)
d = galley
prop(d, "COUNTER", [360, 110, 90, 170], "W", 90)
prop(d, "FRIDGE", [20, 10, 90, 70], "S", 190); prop(d, "FRIDGE", [120, 10, 90, 70], "S", 190)
prop(d, "RACK", [220, 10, 100, 50], "S", 180)
spawn(d, 150, 180)

# ---------------------------------------------------------------- the TSF hangar (4400 x 2800): four bays, two machines
d = hangar
for k, y in enumerate((300, 1550)):
    prop(d, "BAY", [0, y, 1600, 1100], "E", 2200, coll=False)["bay"] = "W%d" % (k + 1)
    prop(d, "BAY", [2800, y, 1600, 1100], "W", 2200, coll=False)["bay"] = "E%d" % (k + 1)
prop(d, "TSF", [500, 450, 600, 800], "E", 1800)    # in bay W1, facing the aisle (yours, in the lounge)
prop(d, "TSF", [3300, 1700, 600, 800], "W", 1800)  # in bay E2
prop(d, "CRANE", [0, 0, 4400, 2800], "S", 2350, coll=False)
prop(d, "BOOTH", [2420, 10, 360, 240], "S", 260, coll=False); use(d, "TSF TERMINAL", 2250, 300)
prop(d, "CAGE", [1660, 10, 380, 200], "S", 260)
prop(d, "COMMS", [1610, 330, 120, 60], "E", 170); prop(d, "COMMS", [2670, 1580, 120, 60], "W", 170)
prop(d, "CART", [1620, 1300, 160, 100], "E", 90); prop(d, "CRATES", [2620, 2400, 160, 160], "S", 120)
prop(d, "TRACTOR", [1650, 1450, 220, 130], "E", 120)
prop(d, "FIRE", [1610, 2700, 60, 60], "S", 140); prop(d, "FIRE", [2730, 2700, 60, 60], "S", 140)
d["zones"] += [{"rect": gr(d, [1700, 300, 1000, 2400]), "label": "TAXI AISLE"}]
spawn(d, 2200, 150)

# ---------------------------------------------------------------- the quarters, the showers, the bedrooms
d = quarters  # (local = the corridor's top-left; the nook runs east to the lobby at local x 220..720, y 1060..1240)
prop(d, "WARDROBE", [380, 1060, 100, 60], "S", 160, "use"); use(d, "WARDROBE", 430, 1180)
prop(d, "NOTICE", [0, 1000, 24, 140], "E", 100)
prop(d, "plant", [10, 1930, 50, 50], "S", 70)
spawn(d, 110, 1150)
d = showers  # showers west, toilets in the middle, laundry east (1100 x 500)
for k in range(4):
    prop(d, "SHOWER %d" % (k + 1), [20 + k * 110, 0, 100, 110], "S", 210, "use"); use(d, "SHOWER %d" % (k + 1), 70 + k * 110, 150)
for k in range(3):
    prop(d, "STALL %d" % (k + 1), [480 + k * 120, 0, 110, 120], "S", 210, "use"); use(d, "STALL %d" % (k + 1), 535 + k * 120, 160)
for k in range(3):
    prop(d, "BASIN %d" % (k + 1), [20 + k * 80, 450, 70, 50], "N", 70, "use"); use(d, "BASIN %d" % (k + 1), 55 + k * 80, 410)
prop(d, "LOCKERS", [1044, 150, 56, 250], "W", 170)
prop(d, "bench", [300, 300, 300, 40], "N", 24)
for x in (370, 530):
    seat(d, x, 315, LOOK_N, "bench")
prop(d, "LAUNDRY", [870, 10, 160, 60], "S", 90)
spawn(d, 550, 430)
for i in range(8):
    b = ROOMS["bedroom_%d" % (i + 1)]
    r = b["floor"][0]
    W, H = r[2], r[3]
    # the door on the corridor side; the bed against the far (outer) wall, the locker and the desk on the sides
    if i < 4:  # east row: door on the west wall
        prop(b, "bed", [W - 90, 60, 90, 180], "W", 40)
        prop(b, "LOCKER", [140, 6, 90, 56], "S", 160)
        prop(b, "DESK", [150, H - 60, 120, 60], "N", 60, "use")
        seat(b, 210, H - 95, LOOK_S, "desk"); use(b, "DESK", 210, H - 140)
    else:  # west row: door on the east wall
        prop(b, "bed", [0, 60, 90, 180], "E", 40)
        prop(b, "LOCKER", [W - 230, 6, 90, 56], "S", 160)
        prop(b, "DESK", [W - 270, H - 60, 120, 60], "N", 60, "use")
        seat(b, W - 210, H - 95, LOOK_S, "desk"); use(b, "DESK", W - 210, H - 140)
    spawn(b, W / 2, H / 2)


def plan_png():
    """The whole plan, top down: rooms, doors, furniture (for review)."""
    from PIL import Image, ImageDraw, ImageFont
    xs = [v for d in ROOMS.values() for r in d["floor"] for v in (r[0], r[0] + r[2])]
    ys = [v for d in ROOMS.values() for r in d["floor"] for v in (r[1], r[1] + r[3])]
    X0, Y0, X1, Y1 = min(xs) - 200, min(ys) - 200, max(xs) + 200, max(ys) + 200
    sc = 0.3
    im = Image.new("RGB", (int((X1 - X0) * sc), int((Y1 - Y0) * sc)), (18, 22, 30))
    dr = ImageDraw.Draw(im)
    f = ImageFont.truetype("arialbd.ttf", 16); fs = ImageFont.truetype("arial.ttf", 11)
    P = lambda x, y: ((x - X0) * sc, (y - Y0) * sc)
    for d in ROOMS.values():
        for r in d["floor"]:
            dr.rectangle((*P(r[0] - 30, r[1] - 30), *P(r[0] + r[2] + 30, r[1] + r[3] + 30)), fill=(60, 66, 84))
    for d in ROOMS.values():
        for r in d["floor"]:
            dr.rectangle((*P(r[0], r[1]), *P(r[0] + r[2], r[1] + r[3])), fill=(150, 146, 140))
    for d in ROOMS.values():
        for p in d["props"]:
            if p["label"] in ("CRANE",):
                continue
            r = p["rect"]
            col = (70, 110, 170) if p["kind"] == "use" else (110, 90, 70)
            if p["label"] in ("BAY",): col = None
            if col:
                dr.rectangle((*P(r[0], r[1]), *P(r[0] + r[2], r[1] + r[3])), fill=col, outline=(20, 20, 24))
            else:
                dr.rectangle((*P(r[0], r[1]), *P(r[0] + r[2], r[1] + r[3])), outline=(220, 180, 40), width=2)
        for s in d["seats"]:
            x, y = P(*s["at"]); dr.ellipse((x - 3, y - 3, x + 3, y + 3), fill=(180, 150, 255))
        for o in d["doors"]:
            c, w, line = o["c"], o["w"], o["line"]
            col = (255, 210, 63) if o["to"] != "outside" else (220, 60, 60)
            if o["side"] in "NS":
                dr.rectangle((*P(c - w / 2, line - 32 if o["side"] == "N" else line), *P(c + w / 2, line if o["side"] == "N" else line + 32)), fill=col)
            else:
                dr.rectangle((*P(line - 32 if o["side"] == "W" else line, c - w / 2), *P(line if o["side"] == "W" else line + 32, c + w / 2)), fill=col)
    for d in ROOMS.values():
        r = d["floor"][0]
        t = d["name"] if not d["room"].startswith("bedroom") else d["name"][-2:]
        x, y = P(r[0] + r[2] / 2, r[1] + r[3] / 2)
        dr.text((x, y), t, fill=(255, 255, 255), font=f if not d["room"].startswith("bedroom") else fs, anchor="mm", stroke_width=2, stroke_fill=(0, 0, 0))
    # a 1.15 m pilot to scale, in the lobby
    x, y = P(760, 500)
    dr.rectangle((x - 4, y - 10, x + 4, y + 2), fill=(255, 80, 80))
    os.makedirs(os.path.join(ROOT, "docs", "media", "lobby3d"), exist_ok=True)
    im.save(os.path.join(ROOT, "docs", "media", "lobby3d", "base_plan.png"))


def main():
    os.makedirs(OUT, exist_ok=True)
    for f in os.listdir(OUT):
        if f.endswith(".json"):
            os.remove(os.path.join(OUT, f))
    for name, d in ROOMS.items():
        d = dict(d)
        d.pop("_o", None)
        json.dump(d, open(os.path.join(OUT, name + ".json"), "w", encoding="utf-8", newline="\n"), indent=1)
    plan_png()
    print(len(ROOMS), "rooms ->", OUT)


if __name__ == "__main__":
    main()
