"""The lobby complex redesign (the Developer 2026-10-20), as layout options for the lobby layout editor.

usage: python tools/lobby_editor/redesign.py     -> docs/lobby_designs/complex_a/*.json, docs/lobby_designs/complex_b/*.json

The brief:
  - completely redesign the layout;
  - keep a central lobby with the mess table (8 seats: 2 on each side), the briefing room north and the mission board
    near it;
  - fix the weak areas: bedrooms, showers, the corridor, how it all connects, and side doors (always a problem);
  - lose the lobby's fat T shape and its corner artefacts.
Rules every option follows (the World of Anterra projection, docs/media/lobby_editor):
  - every room is one clean rectangle;
  - NO side doors: every door is a front-facing north door, or a south doorway in the cutaway south wall;
  - door pairs are geographic: a north door arrives through the next room's south door, and vice versa;
  - 200 px north walls; furniture faces away from the wall it stands against;
  - interactable labels, door ids, seat numbers and seat groups follow the game's (scripts/lobby_layout.gd).
Both options share the lobby, the showers and the bedroom; they differ in the quarters:
  A "corridor": a long east-west corridor, bedrooms on both walls (01-04 north, 05-08 south), the showers at the east
    end. The south bedrooms are entered from their north, so it needs a second bedroom layout (bedroom_n).
  B "atrium": one wide common room with all eight bedroom doors and the showers in its north wall and the lobby door
    in its south wall, so there is one bedroom layout. The lounge nook is in the middle.
Open a design in the editor (LobbyEditor.bat) and Save each room once to derive the doors' geometry and seat approaches.
"""
import json, math, os

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
OUT = os.path.join(ROOT, "docs", "lobby_designs")
FACE_H = 200
# seat "face" is the direction the sitter looks: 0 = north (up), pi = south, pi/2 = west, -pi/2 = east
LOOK_N, LOOK_S, LOOK_W, LOOK_E = 0.0, 3.141593, 1.570796, -1.570796


def room(name, title, floor, south_rim=None):
    d = {"room": name, "name": title, "plan": "redesign-2026-10-20", "face_h": FACE_H, "floor": floor, "props": [], "decor": [],
         "zones": [], "keep_clear": [], "signs": [], "doors": [], "seats": [], "stands": [], "uses": [], "spawns": [], "plants": [],
         "lamps": [], "floor_marks": []}
    if south_rim is not None:
        d["south_rim"] = south_rim
    return d


def prop(d, label, kind, rect, facing, height):
    d["props"].append({"label": label, "kind": kind, "rect": rect, "facing": facing, "height": height})


def use(d, label, x, y, kind="use"):
    d["uses"].append({"at": [x, y], "label": label, "kind": kind})


def seat(d, x, y, face, group):
    d["seats"].append({"at": [x, y], "face": face, "group": group})


def door(d, id, label, side, c, w, line, to=None, to_door=None, leads="", heavy=False, room_no=None):
    o = {"id": id, "label": label, "leads": leads or label.title(), "side": side, "c": c, "w": w, "line": line, "heavy": heavy}
    if to:
        o["to"], o["to_door"] = to, to_door
    if room_no:
        o["room"] = room_no
    d["doors"].append(o)


def wall_sign(d, text, c, colour, wide=140):
    """A lit sign on a north door's portal (the portal stands face_h + 24 px tall, the doorway 65% of the wall)."""
    d["signs"].append({"rect": [c - wide / 2, -FACE_H + 22, wide, 24], "text": text, "colour": colour, "kind": "wall"})


def floor_sign(d, text, c, y, colour, wide=160):
    """A name painted on the floor in front of a south doorway (clear of its frame, which rises 70 px above the cut)."""
    d["signs"].append({"rect": [c - wide / 2, y, wide, 26], "text": text, "colour": colour, "kind": "floor"})


def plant(d, x, y, w=44, h=44, height=50):
    prop(d, "plant", "furn", [x, y, w, h], "S", height)


# ---------------------------------------------------------------- the lobby (both options)
def lobby():
    """The lobby, 1400 x 800 (the Developer 2026-10-20: "shrink the lobby closer to the original hub's size so it feels
    less empty, keeping the layout"; the hub is ~1310 x 610 with its arms). Same arrangement as the 1800 x 1000 draft:
    furniture at full size, the gaps between pieces shrunk."""
    d = room("lobby", "THE LOBBY (redesign)", [[0, 0, 1400, 800]], south_rim=800)
    # north wall: QUARTERS / BRIEFING / C.O. OFFICE; the mission board and the watch beside the briefing door
    door(d, "quarters", "QUARTERS", "N", 255, 130, 0, "quarters", "lounge", "Bedrooms + showers")
    door(d, "briefing", "BRIEFING", "N", 740, 150, 0, "briefing", "lounge", "Briefing room")
    door(d, "office", "C.O. OFFICE", "N", 1180, 130, 0, "office", "lounge", "Capt. Kurenai's office")
    wall_sign(d, "QUARTERS", 255, "#8fe39a"); wall_sign(d, "BRIEFING", 740, "#5fb4ff", 160); wall_sign(d, "C.O. OFFICE", 1180, "#ffc861")
    # south wall (front doorways in the cutaway): HALL OF HEROES / MAIN ENTRANCE / HANGAR
    door(d, "hall", "HALL OF HEROES", "S", 430, 130, 800, "hall", "lounge", "The memorial")
    door(d, "main", "MAIN ENTRANCE", "S", 700, 150, 800, None, None, "Arrivals")
    door(d, "hangar", "HANGAR", "S", 1080, 190, 800, "hangar", "lounge", "Your TSF", heavy=True)
    floor_sign(d, "HALL OF HEROES", 430, 664, "#f2e6c4", 180); floor_sign(d, "MAIN ENTRANCE", 700, 664, "#ffffff"); floor_sign(d, "HANGAR", 1080, 664, "#ffd23f", 190)
    # north wall furniture
    prop(d, "RECRUIT", "new", [40, 0, 70, 40], "S", 75); use(d, "RECRUIT", 75, 85, "new")
    plant(d, 125, 0, 44, 30, 56)
    prop(d, "BOARD", "use", [360, 0, 200, 40], "S", 95); use(d, "BOARD", 460, 95)
    prop(d, "WATCH", "use", [570, 0, 70, 40], "S", 85); use(d, "WATCH", 605, 95)
    prop(d, "ARCHIVE", "use", [850, 0, 240, 60], "S", 90); use(d, "ARCHIVE", 970, 115)
    prop(d, "PEEPMASTER", "use", [1280, 0, 90, 60], "S", 95); use(d, "PEEPMASTER", 1325, 115)
    # the mess table: the ORIGINAL hub's table and its 8 armchairs (2 a side), cut from hub.png
    # (tools/lobby_art_src/hub_cuts/mess_table.png), at the hub's exact footprint and seats moved by (TX, TY) so the
    # group sits centred at (700, 400); the hub's seat numbering (0-1 north, 2-3 west, 4-5 east, 6-7 south)
    TX, TY = -66, -112
    prop(d, "MESS TABLE", "furn", [640 + TX, 385 + TY, 253, 255], "S", 30)
    for (x, y, face) in ((733, 436, LOOK_S), (803, 436, LOOK_S), (674, 498, LOOK_E), (674, 562, LOOK_E),
                         (861, 498, LOOK_W), (861, 562, LOOK_W), (733, 612, LOOK_N), (803, 612, LOOK_N)):
        seat(d, x + TX, y + TY, face, "table")
    # the TV corner (south-west): a little cinema facing the TV on the west wall, clear of the HALL OF HEROES exit
    prop(d, "TV", "tv", [0, 470, 40, 150], "E", 60)
    prop(d, "coffee table", "furn", [100, 490, 40, 110], "S", 18)
    prop(d, "armchair", "furn", [165, 480, 66, 130], "W", 34)
    prop(d, "sofa", "furn", [270, 460, 85, 170], "W", 34)
    for y in (500, 545, 590):
        seat(d, 312, y, LOOK_W, "sofa")       # 8-10
    for y in (515, 575):
        seat(d, 198, y, LOOK_W, "tv")         # 11-12
    d["tv_at"] = [60, 550]
    # the west wall: the wardrobe and the computer, side-on facing into the room
    prop(d, "WARDROBE", "use", [0, 130, 56, 110], "E", 100); use(d, "WARDROBE", 95, 185)
    prop(d, "COMPUTER", "use", [0, 270, 60, 90], "E", 60); use(d, "COMPUTER", 100, 315)
    # the rec corner (south-east): the pool table with its cue room, the jukebox on the east wall
    prop(d, "POOL", "pool", [1050, 450, 240, 130], "S", 30)
    d["keep_clear"].append({"rect": [980, 380, 380, 270], "label": "POOL: CUE ROOM (kept clear)"})
    for at in ([1010, 515], [1330, 515], [1110, 410], [1230, 410], [1110, 620], [1230, 620]):
        d["stands"].append({"at": at, "kind": "pool"})
    prop(d, "JUKEBOX", "use", [1345, 230, 55, 70], "W", 80); use(d, "JUKEBOX", 1300, 265)
    # board watchers, plants, the floor insignia
    for at in ([400, 145], [460, 160], [520, 145]):
        d["stands"].append({"at": at, "kind": "board"})
    plant(d, 8, 748); plant(d, 1348, 748)
    d["decor"].append({"label": "insignia", "rect": [665, 150, 150, 90]})
    d["zones"] += [{"rect": [554, 253, 293, 295], "label": "MESS TABLE (8 seats)"}, {"rect": [70, 440, 320, 205], "label": "TV CORNER"}]
    d["spawns"] = [[700, 720], [640, 700], [760, 700], [580, 730], [820, 730], [700, 650], [630, 640], [770, 640]]
    d["points"] = {"cards": [700, 400]}  # (BETA-BASH is played at the mess table, as in the hub)
    d["seat_groups"] = {"cards": [0, 1, 2, 3, 4, 5, 6, 7], "tv": [11, 12]}
    d["roster_seats"] = [3, 8, 12, 9, 6]
    d["zero_seats"] = {"tsukikage": 0, "kagari": 1, "hayabusa": 2}
    d["routes"] = {"kurenai": [[1180, 80], [1000, 200], [820, 230], [740, 80]]}
    return d


# ---------------------------------------------------------------- the showers (both options): entered from their south
def showers():
    d = room("showers", "THE SHOWERS (redesign)", [[0, 0, 1100, 560]], south_rim=560)
    door(d, "quarters", "QUARTERS", "S", 550, 130, 560, "quarters", "showers", "Back to the quarters")
    for k in range(4):  # shower cubicles on the north wall, facing the room
        x = 20 + k * 110
        prop(d, "SHOWER %d" % (k + 1), "use", [x, 0, 100, 130], "S", 150); use(d, "SHOWER %d" % (k + 1), x + 50, 165)
    d["decor"].append({"label": "mirror", "rect": [495, 0, 220, 18]})
    for k in range(3):  # basins under the mirror
        x = 500 + k * 70
        prop(d, "BASIN %d" % (k + 1), "use", [x, 0, 60, 45], "S", 60); use(d, "BASIN %d" % (k + 1), x + 30, 85)
    for k in range(3):  # toilet stalls
        x = 750 + k * 110
        prop(d, "STALL %d" % (k + 1), "use", [x, 0, 100, 130], "S", 150); use(d, "STALL %d" % (k + 1), x + 50, 165)
    prop(d, "bench", "furn", [400, 320, 300, 40], "N", 22)  # the changing bench, facing the fixtures
    for x in (450, 550, 650):
        seat(d, x, 340, LOOK_N, "bench")
    prop(d, "towels", "furn", [1080, 240, 20, 120], "W", 70)
    plant(d, 8, 508)
    d["lamps"] = [[470, 0], [730, 0]]
    d["spawns"] = [[550, 500], [500, 480], [600, 480]]
    return d


# ---------------------------------------------------------------- bedrooms: entered from the south (and, option A, from the north)
def bedroom(name="bedroom", entry="S"):
    d = room(name, "A BEDROOM (redesign%s)" % ("" if entry == "S" else ", entered from the north"), [[0, 0, 700, 480]], south_rim=480)
    if entry == "S":
        door(d, "door", "DOOR", "S", 350, 110, 480, "quarters", "", "The quarters")
        prop(d, "bed", "furn", [50, 0, 100, 190], "S", 26)               # head against the north wall
        prop(d, "DESK", "use", [440, 0, 170, 60], "S", 30); use(d, "DESK", 525, 115)
        seat(d, 525, 82, LOOK_N, "desk")
        prop(d, "LOCKER", "furn", [644, 170, 56, 110], "W", 100)        # side-on on the east wall
        d["decor"].append({"label": "poster", "rect": [200, 0, 120, 18]})
        d["spawns"] = [[350, 420]]
    else:
        door(d, "door", "DOOR", "N", 350, 110, 0, "quarters", "", "The quarters")
        prop(d, "bed", "furn", [0, 200, 190, 100], "E", 26)             # side-on against the west wall
        prop(d, "DESK", "use", [640, 150, 60, 170], "W", 30); use(d, "DESK", 590, 235)
        seat(d, 610, 235, LOOK_E, "desk")
        prop(d, "LOCKER", "furn", [480, 0, 110, 56], "S", 100)          # on the north wall beside the door
        d["spawns"] = [[350, 90]]
    d["decor"].append({"label": "rug", "rect": [240, 220, 220, 140]})
    plant(d, 8, 428)
    return d


# ---------------------------------------------------------------- the quarters: option A, the corridor
def quarters_corridor():
    d = room("quarters", "THE QUARTERS: CORRIDOR (option A)", [[0, 0, 1800, 380]], south_rim=380)
    for k, c in enumerate((200, 500, 800, 1100)):           # bedrooms 01-04 on the north wall
        door(d, "r%d" % (k + 1), "ROOM %02d" % (k + 1), "N", c, 110, 0, "bedroom", "door", "Bedroom %d" % (k + 1), room_no=k + 1)
        wall_sign(d, "%02d" % (k + 1), c, "#dfe4ec", 60)
    door(d, "showers", "SHOWERS", "N", 1500, 120, 0, "showers", "quarters", "Showers + toilets"); wall_sign(d, "SHOWERS", 1500, "#7fd4ff", 120)
    for k, c in enumerate((350, 650, 950, 1250)):           # bedrooms 05-08 on the south wall (front doorways), entered from their north
        door(d, "r%d" % (k + 5), "ROOM %02d" % (k + 5), "S", c, 110, 380, "bedroom_n", "door", "Bedroom %d" % (k + 5), room_no=k + 5)
        floor_sign(d, "%02d" % (k + 5), c, 244, "#dfe4ec", 60)
    door(d, "lounge", "LOBBY", "S", 1620, 140, 380, "lounge", "quarters", "Back to the lobby"); floor_sign(d, "LOBBY", 1620, 244, "#8fe39a", 120)
    for k, x in enumerate((300, 600, 900, 1210)):          # benches against the north wall between the doors
        prop(d, "bench", "furn", [x, 0, 100 if k < 3 else 140, 40], "S", 22)
        for j in range(2):
            seat(d, x + 25 + j * (50 if k < 3 else 90), 30, LOOK_S, "bench")
    prop(d, "WARDROBE", "use", [0, 50, 56, 120], "E", 100); use(d, "WARDROBE", 95, 110)
    prop(d, "LOCKERS", "furn", [0, 200, 56, 150], "E", 110)
    prop(d, "NOTICE", "furn", [1780, 80, 20, 160], "W", 70)
    d["stands"] += [{"at": [1730, 160], "kind": "notice"}, {"at": [110, 270], "kind": "lockers"}]
    d["lamps"] = [[350, 0], [650, 0], [950, 0], [1300, 0]]
    d["spawns"] = [[1620, 320], [1570, 300], [1670, 300], [1620, 260]]
    return d


# ---------------------------------------------------------------- the quarters: option B, the atrium
def quarters_atrium():
    d = room("quarters", "THE QUARTERS: ATRIUM (option B)", [[0, 0, 1500, 720]], south_rim=720)
    cs = [110, 270, 430, 590, 750, 910, 1070, 1230, 1390]
    for k, c in enumerate(cs):
        if k == 4:
            door(d, "showers", "SHOWERS", "N", c, 120, 0, "showers", "quarters", "Showers + toilets"); wall_sign(d, "SHOWERS", c, "#7fd4ff", 120)
            continue
        n = k + 1 if k < 4 else k
        door(d, "r%d" % n, "ROOM %02d" % n, "N", c, 100, 0, "bedroom", "door", "Bedroom %d" % n, room_no=n)
        wall_sign(d, "%02d" % n, c, "#dfe4ec", 60)
    door(d, "lounge", "LOBBY", "S", 750, 140, 720, "lounge", "quarters", "Back to the lobby"); floor_sign(d, "LOBBY", 750, 584, "#8fe39a", 120)
    # the lounge nook in the middle: a table between two side-on benches (seats 0-3)
    prop(d, "table", "furn", [690, 330, 120, 80], "S", 30)
    prop(d, "bench", "furn", [600, 310, 40, 120], "E", 22)
    prop(d, "bench", "furn", [860, 310, 40, 120], "W", 22)
    for y in (340, 400):
        seat(d, 620, y, LOOK_E, "nook")
    for y in (340, 400):
        seat(d, 880, y, LOOK_W, "nook")
    d["decor"].append({"label": "rug", "rect": [560, 280, 380, 190]})
    # benches facing the doors (seats 4-7), the wardrobe and lockers on the west wall, the notice board on the east
    prop(d, "bench", "furn", [180, 540, 160, 40], "N", 22)
    prop(d, "bench", "furn", [1160, 540, 160, 40], "N", 22)
    for x in (220, 300):
        seat(d, x, 560, LOOK_N, "bench")
    for x in (1200, 1280):
        seat(d, x, 560, LOOK_N, "bench")
    prop(d, "WARDROBE", "use", [0, 320, 56, 130], "E", 100); use(d, "WARDROBE", 95, 385)
    prop(d, "LOCKERS", "furn", [0, 150, 56, 150], "E", 110)
    prop(d, "NOTICE", "furn", [1480, 220, 20, 160], "W", 70)
    d["stands"] += [{"at": [1430, 300], "kind": "notice"}, {"at": [110, 225], "kind": "lockers"}]
    plant(d, 8, 668); plant(d, 1448, 668)
    d["spawns"] = [[750, 650], [700, 630], [800, 630], [650, 610], [850, 610], [750, 590]]
    return d


def write(design, rooms):
    os.makedirs(os.path.join(OUT, design), exist_ok=True)
    for d in rooms:
        d["editor_underlay"] = None
        d.pop("editor_underlay")
        json.dump(d, open(os.path.join(OUT, design, d["room"] + ".json"), "w", encoding="utf-8", newline="\n"), indent=1)
    print(design, [d["room"] for d in rooms])


def main():
    write("complex_a", [lobby(), quarters_corridor(), showers(), bedroom(), bedroom("bedroom_n", "N")])
    write("complex_b", [lobby(), quarters_atrium(), showers(), bedroom()])


if __name__ == "__main__":
    main()
