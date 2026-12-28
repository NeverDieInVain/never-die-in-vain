"""THE BASE'S ISO ROOMS (2026-10-29, the Developer: "build some other rooms: a lobby hangout / rec area, a classroom
(warmer, less austere), shower and toilets, a corridor for the bedrooms, Kurenai's office, a hangar for the TSF
customisation, and a simulator room (in the hangar, to one side)"). Writes data/iso_rooms/<room>.json for each, in the
layout IsoRoom reads (scripts/iso_room.gd), from the kit's pieces and props (tools/blender/iso_kit.py) and the decor
decals (tools/iso/decor_cut.py). The briefing room (briefing_v2.json) was laid out by hand and isn't touched here.

The layout rules (the iso view): the north wall (z 0) and the west wall (x 0) are the ones you see, so the doors, the
focal piece and the wall dressing go on them; tall furniture lines those two walls, low furniture fills the floor, the
near (south / east) side stays low and open; a clear path from the door; floor slabs turned at random and every wall /
floor piece a touch lighter or darker (layout "vary"). Rooms you sit facing north in ("seated_view") get an east wall
that only shows once the camera has turned.

THE BASE (2026-10-29, the Developer: "connect them" / "consider Crusader: No Remorse type wall use and perspective"):
every room on one floor plan (BASE, world metres, x east, z south), walked through without a load. The main hall runs
east-west; the hangar, the briefing room, the classroom and Kurenai's office along its north side; the rec room (mid-hall) and
the washroom (by the bedrooms) along its south; the bedroom corridor off its east end. A room builds only its north and west walls, so the
hall's north wall carries the doors up into the rooms above it, and the rooms below carry their own doors up into it.
The walls between you and the camera drop to stubs as you walk (scripts/iso_room.gd cut_walls), as Crusader's do.

  python tools/iso/rooms.py   -> data/iso_rooms/<room>.json and base.json (scripts/chibi_lobby.gd)
"""
import json, math, os, random

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
OUT = os.path.join(ROOT, "data", "iso_rooms")
BASE = {"hangar": (0, 0), "briefing_v2": (18, 0), "ready": (18, 8), "classroom": (26, 6), "office": (36, 7), "hall": (0, 14),
        "rec": (16, 18), "washroom": (34, 18), "corridor": (46, -10),
        "heroes": (1, 18)}  # (the Hall of Heroes: off the hall's south side at its west end, 2026-10-30)
N_BEDROOMS = 8  # (Pilots.ROOMS' first eight, the old lounge's dorm corridor: quarters 01-08)
BED_W, BED_D = 6, 4
for _k in range(N_BEDROOMS):
    BASE["bedroom%d" % (_k + 1)] = (50, -10 + BED_D * _k)  # (along the corridor's east side, north to south)  # (the rec room mid-hall, the washroom by the bedrooms;
# the ready room between the hall and the briefing room, which stands north of it)


class Room:
    def __init__(self, name, w, d, kit="_cool", wall="wall_1", seed=1, floor="floor_2x2"):
        self.name, self.w, self.d, self.kit, self.wall, self.floor_p = name, w, d, kit, wall, floor
        self.pieces, self.props, self.decals, self.doors = [], [], [], []
        self.extra = {}
        self.rng = random.Random(seed)

    def pc(self, p, x, z, yaw=0, **k):
        self.pieces.append(dict(p=p, at=[round(x, 4), round(z, 4)], yaw=yaw, **k))

    def floor(self):
        for x in range(0, self.w, 2):
            for z in range(0, self.d, 2):
                th = self.rng.choice([0, 90, 180, 270])
                t = math.radians(th)
                cx, cz = math.cos(t) + math.sin(t), -math.sin(t) + math.cos(t)
                self.pc(self.floor_p + self.kit, x + 1 - cx, z + 1 - cz, th)

    def walls(self, north_doors=(), west_doors=(), seated_east=False, locked=()):
        """The two seen walls, whole metres; doors (2 m, sliding) at the given starting metres ("locked": shut for
        good, the bedrooms)."""
        skip = {d + i for d in north_doors for i in (0, 1)}
        for x in range(self.w):
            if x in north_doors:
                self.pc("door_2" + self.kit, x, 0)
                self.doors.append(dict(at=[x, 0], yaw=0, centre=[x + 1.0, 0.0], locked=x in locked))
            elif x not in skip:
                self.pc(self.wall + self.kit, x, 0)
        # (a west wall piece at z covers z-1..z; a door from metre dz covers dz..dz+2: its piece at dz+2)
        for z in range(1, self.d + 1):
            if any(z == dz + 2 for dz in west_doors):
                self.pc("door_2" + self.kit, 0, z, 90)
                self.doors.append(dict(at=[0, z], yaw=90, centre=[0.0, z - 1.0], locked=(z - 2) in locked))
            elif not any(z == dz + 1 for dz in west_doors):
                self.pc(self.wall + self.kit, 0, z, 90)
        self.pc("corner" + self.kit, 0, 0)
        if seated_east:
            for z in range(self.d):
                self.pc(self.wall + self.kit, self.w, z, -90, seated=True)

    def prop(self, p, x, z, yaw=0, seat=False, use=None, **k):
        e = dict(p=p, at=[x, z], yaw=yaw, **k)
        if seat:
            e["seat"] = True
        if use:  # (E on it: ChibiLobby's use points, the lounge's fixture kinds)
            e["use"] = use
        self.props.append(e)

    def dec(self, tex, on, a, b, **k):
        self.decals.append(dict(tex=tex, on=on, at=[a, b], **k))

    def lamps(self, on, spots, h=1.75, tex="lamp", **k):
        for a in spots:
            self.dec(tex, on, a, h, glow=True, **k)

    def save(self, spawn, **extra):
        d = dict(name=self.name, size=[self.w, self.d], kit=self.kit, vary=0.07, pieces=self.pieces, props=self.props,
                 decals=self.decals, doors=self.doors, spawn=spawn)
        d.update(self.extra)
        d.update(extra)
        json.dump(d, open(os.path.join(OUT, self.name + ".json"), "w"), indent=1)
        print(self.name, len(self.pieces), "pieces", len(self.props), "props", len(self.decals), "decals")


# the benches at the chibis' size (the Developer 2026-10-30: "fix the benches, not sized right, chibis clip through"):
# the model's 2.2 m long, 0.45 m high seat was a grown-up's; 70 %: 1.5 m, its seat 0.32 m, just over a seated chibi's
BENCH = 0.7


def hall():
    """The main hall: 46 m east-west, the doors up into the hangar, the ready room, the classroom and the office."""
    r = Room("hall", 46, 4, seed=21)
    r.floor()
    r.walls(north_doors=(8, 21, 33, 38))
    for x in (3.0, 16.2, 27.5, 43.0):
        r.dec("lamp", "north", x, 1.9, glow=True)
    for x in (8, 21, 33, 38):  # (beside each door, its plate)
        r.dec("nameplate", "north", x - 0.35, 1.45)
    r.dec("hazard_sign", "north", 11.0, 1.7)
    r.dec("noticeboard", "north", 25.0, 1.45)
    r.dec("pipes", "north", 4.6, 2.35)
    r.dec("pipes", "north", 41.8, 2.35)
    r.dec("crest", "north", 29.8, 1.8)
    r.dec("clock", "north", 17.0, 2.2)
    r.dec("poster", "north", 1.6, 1.5)
    r.dec("intercom", "north", 23.6, 1.3)
    r.dec("vent", "north", 35.6, 0.35)
    r.prop("watercooler", 26.6, 0.35, 0)
    r.prop("plant", 0.5, 0.5)
    r.prop("plant", 31.0, 0.5)
    r.prop("extinguisher", 18.4, 0.3, 0)
    r.prop("bin", 44.8, 0.4)
    r.prop("crates", 2.0, 0.6, 0)
    for x in range(4, 44, 6):
        r.dec("scuffs", "floor", x + 0.5, 2.3, yaw=x * 7)
    r.dec("hazard_tape", "floor", 9.0, 1.1, yaw=0)
    r.dec("grate_long", "floor", 22.0, 3.2)
    r.dec("stain", "floor", 34.4, 2.8, yaw=30)
    r.save([10.0, 2.0])


def rec():
    """The pilots' hangout: the TV corner (an L sofa round the TV, a rug), the square table for eight in the middle,
    the pool table, ping-pong, the Peepmaster and the water cooler on the west wall (the Developer 2026-10-29: no
    armchair, no second vending machine). Its door up into the hall at the north-east."""
    r = Room("rec", 14, 11, seed=3)
    r.floor()
    r.walls(north_doors=(10,))
    r.lamps("north", (1.0, 6.6, 9.4))
    r.lamps("west", (3.0, 9.2))
    r.dec("dartboard", "north", 7.9, 1.55)
    r.dec("menuboard", "west", 7.6, 1.75)
    r.dec("squad_photo", "north", 5.2, 1.65)
    r.dec("poster", "north", 12.9, 1.5)
    r.dec("noticeboard", "west", 5.2, 1.6)
    r.dec("clock", "north", 3.0, 2.3)
    r.dec("vent", "north", 9.0, 0.35)
    # the TV corner: the TV against the north wall, the L sofa round it, the coffee table on the rug
    r.prop("tv", 3.0, 0.45, 0, use="tv")
    r.dec("rug", "floor", 2.9, 2.5)
    r.prop("coffee_table", 3.4, 2.6, 0)
    # (the Developer 2026-10-29: "couch is too large, check seating of pilots, can't navigate around it": 15 % smaller
    # (2.74 x 2.19 m), its own places, three along the long seat and one on the chaise, and its L for a footprint, so the
    # corner inside it stays floor; clear of the bookshelf. In its own metres: the back along -z, the chaise at +x
    # facing -x, the seats' fronts +z)
    r.prop("lsofa", 2.95, 3.7, 180, seats=[[-0.9, -0.44, 0], [-0.25, -0.44, 0], [0.4, -0.44, 0], [0.66, 0.32, -90]],
           block=[[-1.37, -1.09, 1.37, -0.14], [0.34, -0.14, 1.37, 1.09]])
    r.prop("bookshelf", 0.4, 5.2, 90)
    # the pool table, the jukebox, the ping-pong table
    r.prop("pool_table", 8.6, 3.4, 0, use="pool")
    r.prop("jukebox", 6.6, 0.45, 0, use="jukebox")
    r.prop("pingpong", 10.8, 8.0, 90, use="pingpong")
    # the drinks along the west wall (the Developer 2026-10-29: the full-size Peepmaster machine, not the Croaka fridge)
    r.prop("peepmaster", 0.55, 8.1, 90, use="peep")
    r.prop("watercooler", 0.4, 9.4, 90)
    # the square table for eight in the middle (the Developer 2026-10-29), two mess chairs a side facing in (every seat's
    # front is +z, south, at yaw 0; 90 faces east)
    tx, tz = 6.6, 6.6
    r.prop("square_table", tx, tz, 0, use="cards")
    for o in (-0.34, 0.34):  # (the 1.27 m table: 2026-10-29 audit)
        r.prop("mess_chair", tx + o, tz - 0.98, 0, seat=True)
        r.prop("mess_chair", tx + o, tz + 0.98, 180, seat=True)
        r.prop("mess_chair", tx - 0.98, tz + o, 90, seat=True)
        r.prop("mess_chair", tx + 0.98, tz + o, 270, seat=True)
    r.prop("plant", 0.5, 0.5)
    r.prop("plant", 13.4, 0.6)
    r.prop("plant", 13.4, 10.4)
    r.prop("bin", 13.4, 4.6)
    r.dec("stain", "floor", 7.2, 5.6, yaw=40)
    r.dec("scuffs", "floor", 11.0, 2.0, yaw=10)
    r.dec("grate", "floor", 12.6, 6.0)
    r.save([11.0, 2.5])


def heroes():
    """THE HALL OF HEROES, PROPER (the Developer 2026-11-30: "it needs a proper hall of heroes doing on the north west
    side, could come off the intro corridor area"). It stands in the block north of the hangar corridor (hangar_way),
    north-west of the lobby, 8 x 11 m, entered from that corridor by its south door: a long hall walked up to the names.
    The lobby's granite and steel, lit low and warm. Every prop is authored square at the kit's texel density
    (tools/blender/heroes_hall.py, textures tools/iso/heroes_tex.py): no Meshy model in the room.
      north wall   the WALL OF NAMES, the granite memorial (IsoHallWall, "names_wall"), on a two-step dais; the altar
                   on the dais under the names (candles, incense, lilies); beyond each end of the names a banner on
                   the wall, a wreath on the lower step and a brazier before it, the red rope from brazier to runner
      the floor    the red runner from the door to the dais, four benches either side facing the names
      west wall    three display cases (a folded flag, medals, a blade's fragment) between four pilasters, a framed
                   piece over each
    Nothing over 1.12 m (the names' foot) stands in front of the names: the wall's VIEW looks straight on.
    E before the dais or at a bench: the wall up close. tools/iso/heroes_join.py puts it in base.json."""
    r = Room("heroes", 8, 11, seed=17)
    # (11 m deep: the last row of 2 m slabs pulled back a metre, not poking into the corridor; IsoRoom trims the lap)
    for x in range(0, 8, 2):
        for z in (0, 2, 4, 6, 8, 9):
            r.pc("floor_2x2_cool", x + 2.0, float(z), 270)
    r.walls()
    cx = 4.0
    r.doors.append(dict(at=[3.0, 11], yaw=0, centre=[4.0, 11.0], locked=False, side="s"))  # (down into the corridor)
    r.extra["names_wall"] = {"x": cx, "w": 5.2, "y0": 1.12, "y1": 2.74, "style": "granite"}
    r.prop("hh_dais", cx, 0.67, use="hall")  # (E from the head of the runner, before the steps)
    r.prop("hh_altar", cx, 0.47, use="hall", y=0.24)
    for x in (0.7, 7.3):  # (all beyond the names' ends, 1.4 and 6.6)
        r.prop("hh_wreath", x, 1.1, y=0.12)
        r.prop("hh_brazier", x + (0.1 if x < cx else -0.1), 2.1)
    r.prop("hh_banner_red", 0.7, 0.01)
    r.prop("hh_banner_navy", 7.3, 0.01)
    for x in (2.05, 5.95):
        r.prop("hh_rope", x, 1.85)
    r.dec("hh_runner", "floor", cx, 6.2)
    for x in (1.95, 6.05):
        for z in (3.7, 5.2, 6.7, 8.2):
            r.prop("hh_bench", x, z, 180, seat=True, use="hall")  # (yaw 180: facing the names)
    for z in (1.0, 4.65, 7.35, 10.1):
        r.prop("hh_pillar", 0.01, z, 90)
    for tag, z, art in (("a", 3.3, "squad_photo"), ("b", 6.0, "medals"), ("c", 8.7, "certificate")):
        r.prop("hh_case_" + tag, 0.45, z, 90)
        r.dec(art, "west", z, 2.0)
    for x, z in ((2.6, 10.4), (5.4, 10.4), (7.55, 4.4), (7.55, 7.4)):
        r.prop("hh_lantern", x, z)
    r.save([4.0, 9.6], vary=0.0, floor_tex="floor_granite", wall_tex="wall_bulkhead", floor_m=4.0, wall_m=[2.0, 2.8],
           floor_rough=0.3, sun={"color": [1.0, 0.84, 0.64], "energy": 0.5}, ambient=0.42,
           ceiling_lights=[[4.0, 5.0], [4.0, 8.8]],
           spot_lights=[[cx, 1.3], [0.8, 2.1], [7.2, 2.1], [0.9, 3.3], [0.9, 6.0], [0.9, 8.7]])


def ready():
    """THE READY ROOM (the Developer 2026-10-29: the mission board "maybe a new 'ready' room, like a room from the corridor
    that also leads to the mission briefing room"): in from the hall, on through its north door into the briefing room
    (in behind the seats, facing the screen). The sortie board on the north wall, the radio watch console beside the
    door, the archive beside it, the radio watch console and the ready bench along the east side (low, as it's nearest
    the camera), the computer desk on the west wall."""
    r = Room("ready", 8, 6, seed=13)
    r.floor()
    r.walls(north_doors=(3,))
    r.lamps("west", (2.8, 5.4))
    r.dec("clock", "west", 1.6, 2.2)
    r.dec("poster", "west", 1.4, 1.5)
    r.prop("mission_board", 1.55, 0.3, 0, use="board")  # (the MISSION BOARD)
    r.prop("archive", 6.2, 0.4, 0, use="archive")  # (the ARCHIVE)
    r.prop("watch_console", 7.45, 2.9, 270, use="watch")  # (the MISSION WATCH; 270 faces west)
    r.prop("crt_desk", 0.45, 3.6, 90, use="crt")  # (the computer desk; 90 faces east)
    r.prop("office_chair", 1.2, 3.6, 270, seat=True)
    r.prop("bench", 7.54, 5.0, 270, seat=True, scale=BENCH)  # (the ready bench)
    r.prop("bin", 0.35, 4.6)
    r.prop("plant", 0.45, 5.55)
    r.dec("scuffs", "floor", 4.0, 3.0, yaw=0)
    r.save([4.0, 4.5])


def classroom():
    """Warmer, less austere: the original warm kit, windows either side of the wall screen (the Developer 2026-10-29:
    a screen like the briefing room's in place of the chalkboard, playing low-res footage; sat down, the view turns
    north to it), the instructor's desk at the
    front, eight desks in two rows with a wide aisle down the middle (the Developer: "less dense, 8 seats, more
    walkable"). Its door is the hall's, at the back."""
    r = Room("classroom", 10, 8, kit="", seed=5)
    r.floor()
    r.walls(seated_east=True)
    r.pc("screen_4", 2.6, 0, 0)  # (x 2.6 to 6.6, 0.85 to 2.45 m up)
    r.dec("window", "north", 1.4, 1.6)
    r.dec("window", "north", 8.2, 1.6)
    r.dec("clock", "west", 1.4, 2.2)
    r.dec("worldmap", "west", 3.0, 1.55)
    r.dec("certificate", "west", 5.4, 1.5)
    r.dec("poster", "west", 6.8, 1.5)
    r.lamps("west", (1.2,))
    # the east wall (seen only sat down, the view turned north): a noticeboard, the squad photo, a lamp
    r.dec("noticeboard", "east", 2.6, 1.6)
    r.dec("squad_photo", "east", 5.2, 1.65)
    r.lamps("east", (4.0,))
    r.prop("office_desk", 7.2, 1.5, 0)  # (yaw 0: a prop's front faces +z, south, into the room)
    r.prop("office_chair", 7.2, 0.55, 0)
    r.prop("bookshelf", 9.5, 0.4, 0)
    r.prop("whiteboard", 1.3, 1.0, 25)
    for z in (3.4, 5.4):  # (the desk model is a two-seat bench desk: four of them, two chairs each)
        for x in (3.1, 6.7):
            r.prop("class_desk", x, z, 0)
            for dx in (-0.4, 0.4):
                r.prop("class_chair", x + dx, z + 0.5, 180, seat=True)
    r.prop("plant", 0.5, 7.4)
    r.prop("plant", 9.5, 7.4)
    r.prop("bin", 9.6, 1.6)
    r.dec("scuffs", "floor", 4.9, 6.8, yaw=0)
    r.save([4.9, 6.8], seated_view=True, screen=[4.6, 0.0], video="res://assets/iso/video/class_footage.ogv", sun={"color": [1.0, 0.86, 0.66], "energy": 0.85})


def washroom():
    """The showers along the north wall in their own stalls (tiled partitions between them), the basins and mirrors and
    the toilet cubicles along the west, the lockers and a bench in the middle; its door up into the hall."""
    r = Room("washroom", 9, 8, seed=7)
    r.floor()
    r.walls(north_doors=(6,))
    for x in (0.85, 2.45, 4.05):
        r.prop("shower", x, 0.3, 0, use="shower")
        r.dec("grate", "floor", x, 0.9)
    for x in (1.65, 3.25, 4.85):  # (the partitions, out from the wall between and beside the stalls)
        r.pc("divider", x, 0, 0)
    r.dec("towel_hooks", "north", 5.6, 1.6)
    r.prop("basins", 0.45, 2.8, 90, use="wash")
    for z in (2.1, 2.8, 3.5):
        r.dec("mirror", "west", z, 1.5)
    r.prop("toilets", 0.85, 5.8, 90, use="stall")
    r.prop("lockers", 5.4, 4.2, 0)
    r.prop("bench", 5.4, 5.3, 0, seat=True, scale=BENCH)
    # (the Developer 2026-10-30, "fix lights in bathroom": the lamp by the towel hooks lit the last stall's partition
    # white and the one behind the cubicles shone through their tops; now one over the basins, one by the door)
    r.lamps("north", (8.6,))
    r.lamps("west", (2.8,), h=2.15)
    r.dec("hatch", "floor", 3.0, 4.4)
    r.prop("bin", 0.4, 4.3)
    r.prop("plant", 8.5, 7.5)
    r.save([7.0, 2.0])


def corridor():
    """The quarters' corridor (phase 7, 2026-10-29): north-south off the hall's east end, 32 m, the eight bedrooms'
    doors along its east side (theirs: each bedroom's west wall), the hall's door at its foot."""
    r = Room("corridor", 4, 32, seed=9)
    r.floor()
    r.walls(west_doors=(24,))
    for z in (2.0, 10.0, 18.0, 28.0):
        r.dec("lamp", "west", z, 1.9, glow=True)
    r.dec("lamp", "north", 2.0, 1.9, glow=True)
    r.dec("poster", "north", 3.1, 1.5)
    r.dec("noticeboard", "west", 6.2, 1.6)
    r.dec("phone", "west", 21.6, 1.3)
    r.prop("bench", 0.36, 13.9, 90, seat=True, scale=BENCH)
    r.prop("plant", 0.5, 0.5)
    r.prop("plant", 0.5, 30.4)
    r.prop("extinguisher", 0.3, 16.0, 90)
    r.prop("bin", 0.35, 22.6)
    r.dec("scuffs", "floor", 2.2, 8.0, yaw=80)
    r.dec("stain", "floor", 2.6, 26.2, yaw=20)
    r.save([2.0, 26.0])


BED_ITEMS = "res://assets/lounge/bedroom/items/%s.glb"


def bedroom(k):
    """Quarters 0k (phase 7, 2026-10-29): a pilot's room off the corridor, the catalogue's issue furniture
    (data/bedroom_catalog.json, the 3D bedroom's models) in its default places: the bunk along the north wall, the desk
    and its CRT (E: claim a free room; yours: TSF-NET and the COMMISSARY), the wardrobe on the east wall (the WARDROBE),
    the shelf, the card box (your BETA-BASH cards), a rug. Its door: the corridor's, on its west wall. Who holds it
    (free / claimed / sealed) is the base record's (Pilots.server); the owner rearranges it (ChibiLobby's edit mode)."""
    r = Room("bedroom%d" % k, BED_W, BED_D, kit="", seed=30 + k)
    r.floor()
    r.walls(west_doors=(1,))
    r.lamps("north", (3.4,))
    r.dec("rug", "floor", 3.2, 2.3)
    # (seats: [x, z, yaw, h] in the item's metres; yaw the seat's front: the catalogue's chibi "face" less 180)
    r.prop("bed", 4.85, 0.65, 90, src=BED_ITEMS % "bed", item="bed",
           seats=[[0.42, 0.0, 90, 0.47], [-0.42, 0.0, -90, 0.47], [0.0, 0.83, 0, 0.58]])
    r.prop("desk", 2.25, 0.75, 0, src=BED_ITEMS % "desk", item="desk", use="desk", seats=[[-0.17, 0.39, -229, 0.0]])
    r.prop("wardrobe", 5.65, 2.6, 270, src=BED_ITEMS % "wardrobe", item="wardrobe", use="wardrobe")
    r.prop("shelf", 0.95, 0.25, 0, src=BED_ITEMS % "shelf", item="shelf")
    r.prop("cardbox", 1.0, 3.55, 0, src=BED_ITEMS % "cardbox", item="cardbox", use="cardbox")
    r.save([3.0, 2.5], bedroom=k)


def office():
    """Captain Kurenai's office: the warm kit, windows in the north wall, her desk facing the door with the red flag
    behind it and two chairs in front of it for whoever's been called in; a pair of armchairs round a low table in the
    corner (the Developer: "the chairs are nonsensical"). Its door is the hall's."""
    r = Room("office", 8, 7, kit="", seed=11)
    r.floor()
    r.walls()
    r.dec("window", "north", 1.4, 1.6)
    r.dec("window", "north", 5.6, 1.6)
    r.dec("certificate", "north", 3.5, 1.85)
    r.dec("medals", "north", 4.4, 1.85)
    r.dec("squad_photo", "west", 4.0, 1.6)
    r.dec("worldmap", "west", 5.6, 1.55)
    r.dec("phone", "north", 7.4, 1.3)
    r.lamps("west", (2.8,))
    # her desk, the flag behind it, the visitors' chairs facing it
    r.prop("office_desk", 4.0, 1.9, 0)
    r.prop("office_chair", 4.0, 1.15, 0, seat=True)
    r.prop("flag_red", 2.7, 0.4, 0)
    r.prop("chair", 3.4, 3.2, 180, seat=True)  # (the briefing chair: yaw 180 faces north, at the desk)
    r.prop("chair", 4.6, 3.2, 180, seat=True)
    r.prop("cabinets", 7.2, 0.3, 0)
    r.prop("office_console", 0.45, 1.4, 90, use="recruit")  # (RECRUITMENT: the wing's vacancies and candidates)
    r.prop("sideboard", 0.35, 3.0, 90)
    # the sitting corner: two armchairs facing each other over the low table, on a rug
    r.dec("rug", "floor", 6.3, 5.3)
    r.prop("coffee_table", 6.3, 5.3, 90)
    r.prop("armchair", 5.2, 5.3, 90, seat=True)  # (a seat's front is +z at yaw 0: 90 faces east)
    r.prop("armchair", 7.4, 5.3, 270, seat=True)  # (270 faces west)
    r.prop("plant", 7.5, 1.6)
    r.prop("plant", 0.5, 6.4)
    r.save([3.0, 5.5], sun={"color": [1.0, 0.84, 0.62], "energy": 0.8}, ambient=0.5)


def hangar():
    """The TSF bay, made a hangar (the Developer: "more like a hangar rather than a normal room"): corrugated steel
    walls three storeys tall on I-beam columns, a crane rail along their tops, a poured concrete floor, the giant
    shutter door behind your TSF in its gantry, floodlights; the customisation terminal and the workbench beside the
    bay, the tool chest, drums and forklift; the simulator pods along the west side. Its doors are the hall's (south)
    and the briefing room's (east)."""
    r = Room("hangar", 18, 14, wall="wall_hangar", seed=13, floor="floor_hangar")
    r.floor()
    r.walls()
    for x in range(2, 18, 4):
        r.pc("column", x, 0, 0)
    for z in range(4, 14, 4):
        r.pc("column", 0, z, 90)
    for x in range(18):
        r.pc("rail", x, 0, 0)
    for z in range(1, 15):
        r.pc("rail", 0, z, 90)
    r.extra["tsf"] = {"at": [11.0, 3.6], "yaw": 0, "scale": 0.42}
    r.dec("shutter", "north", 11.0, 3.3)
    r.prop("gantry", 11.0, 3.6, 0)
    # the bay's floor: the hazard edge round it, the chevrons out to the shutter
    for x in range(8, 15):  # (centred on the TSF, x 11, like the sides: it was half a metre east, open at one corner, over at the other)
        r.dec("hazard_tape", "floor", float(x), 7.0, yaw=0)
    for z in range(1, 7):
        r.dec("hazard_tape", "floor", 7.6, z + 0.5, yaw=90)
        r.dec("hazard_tape", "floor", 14.4, z + 0.5, yaw=90)
    for z in (8.6, 11.0):
        r.dec("chevron", "floor", 11.0, z, yaw=0)
    r.dec("number_03", "west", 9.0, 5.4)
    # the customisation side: the terminal, the workbench and its pegboard, the tool chest
    r.prop("hangar_terminal", 6.6, 4.6, 45, use="tsf")
    r.prop("workbench", 5.4, 0.5, 0)
    r.dec("pegboard", "north", 5.4, 2.0)
    r.prop("toolchest", 7.0, 0.5, 0)
    r.dec("fusebox", "north", 3.8, 1.6)
    r.dec("hazard_band", "north", 16.0, 1.2)
    # the far side: the machine, drums, crates, the forklift
    r.prop("hangar_machine", 15.8, 0.6, 0)
    r.prop("drums", 17.2, 2.4, 0)
    r.prop("clutter_a", 16.9, 3.6, -90)  # (clear of the briefing room's side door, z 5 to 7)
    r.prop("crates", 16.6, 8.4, 0)
    r.prop("forklift", 15.6, 11.0, -60)
    r.dec("pipes_tall", "north", 1.2, 2.2)
    r.dec("pipes_tall", "west", 12.6, 2.2)
    # THE SIMULATOR BAY: along the west wall, two pods and their operator's desk
    r.prop("simpod", 1.6, 2.4, 90, use="sim")
    r.prop("simpod", 1.6, 6.0, 90, use="sim")
    r.prop("terminal_desk", 3.8, 4.2, 90)
    r.prop("office_chair", 4.5, 4.2, 90, seat=True)
    r.prop("clutter_b", 1.0, 11.6, 90)
    r.dec("radar_screen", "west", 4.2, 1.8)
    # floodlights high on the walls
    r.lamps("north", (3.0, 8.2, 13.8, 17.0), h=6.2, tex="floodlight", range=9.0)
    r.lamps("west", (3.0, 8.0, 12.4), h=6.2, tex="floodlight", range=9.0)
    r.lamps("west", (4.2,), h=2.6)
    r.dec("oil", "floor", 12.4, 8.0, yaw=30)
    r.dec("oil", "floor", 5.4, 9.6, yaw=-20)
    r.dec("cables", "floor", 8.4, 5.2, yaw=60)
    r.dec("grate_long", "floor", 4.0, 12.6, yaw=0)
    r.dec("scuffs", "floor", 9.0, 10.8, yaw=0)
    r.save([9.0, 12.5], zoom=11.0)


def base():
    """data/iso_rooms/base.json: where each room stands, the spawn, and each room's rim_skip (the metres of its south /
    east edge another room's wall already stands on)."""
    rooms = {n: json.load(open(os.path.join(OUT, n + ".json"))) for n in BASE}
    out = []
    for n, (x0, z0) in BASE.items():
        w, d = rooms[n]["size"]
        skip = {"s": [], "e": []}
        for m, (x1, z1) in BASE.items():
            if m == n:
                continue
            w1, d1 = rooms[m]["size"]
            if z1 == z0 + d:  # (m's north wall along n's south edge)
                skip["s"] += [x - x0 for x in range(max(x0, x1), min(x0 + w, x1 + w1))]
            if x1 == x0 + w:  # (m's west wall along n's east edge)
                skip["e"] += [z - z0 for z in range(max(z0, z1), min(z0 + d, z1 + d1))]
        out.append(dict(room=n, at=[x0, z0], rim_skip=skip))
    json.dump(dict(rooms=out, spawn=[24.0, 16.0]), open(os.path.join(OUT, "base.json"), "w"), indent=1)
    print("base", len(out), "rooms")


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    for f in [lambda k=k: bedroom(k) for k in range(1, N_BEDROOMS + 1)] + [hall, heroes, rec, ready, classroom, washroom, corridor, office, hangar, base]:
        f()
