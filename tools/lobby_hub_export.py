#!/usr/bin/env python3
"""The ORIGINAL hub lobby (the chibi lobby as it was before the 2026-10-11 "continuous lobby", commit 8ae44da4;
its source: scripts/lounge.gd at bc723e4a, `git show bc723e4a:scripts/lounge.gd`), exported as layout data for the
same system the lobby build (H3c) uses, so the game builds it the same way (scripts/lobby_layout.gd).

    python tools/lobby_hub_export.py      # writes assets/lounge/hub/<room>.json

The Developer 2026-10-16: "revert to the original chibi lobby build for now." The hub is the DEFAULT lobby again;
the H3c build stays in the repo and is one switch away (--lobby=h3c, or [display] lobby = "h3c" in the settings:
LobbyLayout.variant). docs/lounge_floorplan.md maps this hub.

Every number below is the old lounge.gd's, verbatim (MAPS, PEEP, JUKE, CARDS, WARDROBE, WATCH, STALLS, SHOWERS,
WASH_FRONT, SINKS, ROOM_X; LoungeRoster.SEATS; LoungeCaptain.TO_BRIEF's hub leg), on the original art in
assets/lounge/ (hub.png, quarters.png, washroom.png, bedroom.png at 0.6, office.png, briefing.png, hangar.png,
hall.png). Nothing is moved or "improved" -- except the Developer's fix list for the hub (2026-10-16), each marked
"FIX n" below and drawn by tools/lobby_hub_art.py on the same numbers (the art, the collision, the nav and the seats
stay in step):
  1  the jukebox and the PEEPMASTER at the hub's scale and style (assets/lounge/hub_props/), the WARDROBE too
  2  the C.O. door's face is its painted leaf (the open door no longer drags the frame and the wall with it)
  3  a TV on the sofa corner's west wall, the armchair's two seats (which face it) its TV seats (the TV view)
  4  the QUARTERS door's face and doorway on its painted leaf (centred on its seam)
  5  the pool table (the lobby build's, small) on the east mat with its cue room; PoolGame on the hub
  6  the mess table 2 x 2 x 2 x 2: 8 chairs (seats 0-7, BETA-BASH), the sofa corner 8-12
  7  the painted unit insignia on the floor (no collision)
  8  the quarters corridor less uniform; the eight bedrooms eight different rooms ("variants")
  9/10  the hangar: its partition gone, the TSF terminal on its own desk on the open floor
  11 the HALL OF HEROES plate above its door (art only)
  12 the PEEPMASTER in the NE nook (formed properly, walkable), the jukebox on the east wall by the pool table
  13 the hub's east door opens on the OFFICES corridor (the C.O. OFFICE, the CLASSROOM, a locked STORES door)

The format is the H3c files' (tools/lobby_export.py), plus what the old rooms need:
  tex       the room's picture (the old art in assets/lounge/)
  scale     the picture's scale in the world (the bedroom: 0.6); door faces are world px
  fronts    [atlas, rect]: art drawn again over seated pilots (the mess table top, the C.O.'s desk)
  chair     a chair sprite on every seat (the briefing room)
  sprites   free-standing prop sprites: [label, texture, height px, feet, lift] (the jukebox, the PEEPMASTER, the WARDROBE)
  points    named points that override the derived ones (the cards on the mess table, the watch's feet, the ticker...)
  seat_groups / roster_seats / zero_seats   which seats are the BETA-BASH table, where the roster and Zero wing sit
  coll      null: an interactable's art only (the washroom's showers and stalls behind the floor's north edge)
  variants  (the bedroom) one per room 01-08: its picture, floor, furniture and desk
  stands    the pool table's six cue spots (kind "pool"); keep_clear its cue room; pool_scale its size against H3c's
A seat's approach is null: the game fills it in (LoungeLobby.fill_approaches, as the hub always did).
"""
import json, math, os

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets", "lounge", "hub")
PI = math.pi
A = "res://assets/lounge/"

# the old lounge.gd constants (bc723e4a)
ROOM_X = [190, 346, 507, 672, 833, 997, 1157, 1322]
PEEP = (1372, 700)
JUKE = (1252, 292)
CARDS = (706, 446)
WARDROBE = (162, 838)
WATCH = (287, 283)
STALLS = [(838, 150, 80, 146), (964, 150, 80, 146), (1083, 150, 80, 146)]
SHOWERS = [387.0, 487.0, 590.0, 690.0]
WASH_FRONT = 335.0
SINKS = [(1172, 340), (1172, 412), (1172, 486)]


def prop(label, rect, coll="same"):
    return {"label": label, "rect": list(rect), "coll": list(rect) if coll == "same" else coll}


def seat(at, face, group):
    return {"at": list(at), "face": round(face, 6), "group": group, "approach": None}


def door(id_, face, d, gate, to, to_door, **kw):
    o = {"id": id_, "label": kw.pop("label", id_.upper()), "kind": "side" if d[1] == 0 else "front", "dir": list(d),
         "face": list(face) if face is not None else None, "gate": list(gate), "trigger": list(gate)}
    if to is not None:
        o["to"] = to
        o["to_door"] = to_door
    o.update(kw)
    return o


def use(label, at):
    return {"label": label, "at": list(at), "kind": "use"}


def room(room_id, tex, floor, props, seats=(), doors=(), uses=(), spawns=(), **kw):
    d = {"room": room_id, "variant": "hub", "source": "scripts/lounge.gd @ bc723e4a (the original hub lobby)",
         "tex": A + tex, "image": [0, 0, 1536, 1024], "floor": [list(f) for f in floor], "props": list(props),
         "seats": list(seats), "doors": list(doors), "uses": list(uses), "spawns": [list(s) for s in spawns],
         "stands": [], "plan_issues": []}
    d.update(kw)
    return d


# FIX 6: the mess table 2 x 2 x 2 x 2 (tools/lobby_hub_art.py mess_table: one chair pitch out each way, the table's
# centre kept). Its top 689..847 x 435..579; the chairs round it 640..893 x 385..640.
TABLE = [((733, 436), PI), ((803, 436), PI),  # 0-1 north row (facing south)
         ((674, 498), -PI * 0.5), ((674, 562), -PI * 0.5),  # 2-3 west side (facing east)
         ((861, 498), PI * 0.5), ((861, 562), PI * 0.5),  # 4-5 east side
         ((733, 612), 0.0), ((803, 612), 0.0)]  # 6-7 south row (facing north)
CARDS_HUB = (760, 455)  # the BETA-BASH cards on the new top, north of the emblem (clear of the sitters)
# round 2 (the Developer: "redesign the TV ... with that wall profile in mind, pool table too (not much bigger)"): both
# GPT's edits of 4x canvases of the hub (tools/lobby_hub_art.py gpt_patch; prompts tools/lobby_art_src/prompts/hub_door/).
POOL_GPT = {"canvas": [1072, 512], "region": [44, 80, 216, 186]}  # the table 1127..1276 x 603..686 (13% bigger)
TV_GPT = {"canvas": [0, 560], "region": [98, 64, 134, 176], "lean": -0.06}  # GPT drew it upright: leaned to the wall's -0.06
POOL = (1127, 603, 149, 83)  # FIX 5: the table (the lobby build's sprite at 0.55), centre (1200, 640)
TV = (107, 632, 16, 98)  # FIX 3: side-on on the sofa corner's west wall, its screen to the east
JUKE_HUB = (1413, 756)  # FIX 12: the jukebox's feet, side-on on the east wall (its lit front to the west); round 2: just south of the OFFICES door
# round 2 (the Developer: "use gpts style version"): the QUARTERS door is GPT's own side-wall door, cut from its sheet
# (tools/lobby_hub_art.py gpt_side_door; docs/gpt/images/hub-side-wall-door-reference-20261017012521.png), scaled so its
# wall band (140 px on the sheet) is the hub's west wall band (x 66..112): 0.33. at = the crop's top-left on the hub,
# w x h its size; the leaves' span (sheet rows 400..690) is the doorway; the lamp (sheet row 770) its status light;
# plate = GPT's QUARTERS plate on the wall top above (x, y, width).
GPT_DOOR = {"side": "w", "at": [48, 515], "open_tex": A + "hub_props/side_door_quarters_open.png", "open_name": "side_door_quarters_open.png",
            "target": [60, 650, 110, 730], "lean": -0.062, "lane": [100, 515, 138, 705], "text": None,
            "leaves": [94, 524, 22, 88], "lamp": [82, 646], "plate": [66, 482, 92],
            "below": [52, 112, 676, 698, 698, 746, -0.06], "floor_fix": [117, 640, 137, 746]}  # prototype 6, approved; the tidy
# The OFFICES door on the hub's east wall (round 2, the Developer: "get GPT to fix and rebuild" the corner): GPT's
# edit of a 4x canvas of the hub (x 1236..1492, y 330..714), regions pasted back in canvas px; the door follows the
# east wall's lean (+0.063, as hub_orig). Its leaves (the doorway), lamp and sign as GPT drew them (hub px).
ODOOR_GPT = {"canvas": [1236, 330], "regions": [[48, 18, 206, 196], [150, 150, 236, 384]], "open_region": [190, 225, 230, 384],
             "open_tex": A + "hub_props/side_door_offices_open.png", "open_at": [1426, 555],
             "leaves": [1433, 570, 20, 124], "lamp": [1442, 562]}
# Round 2: the corridors' side doors, the same GPT door. The quarters corridor's side walls lean more than the hub's
# (quarters_orig: west outer edge x 40 at y 400, 3 at y 800: -0.0925; east 1485 -> 1521: +0.090), so GPT's art is
# sheared the difference (never straightened). The corridor keeps its own lane line (further from the wall than GPT's).
QDOOR_WASH = {"side": "w", "at": [8, 601], "lean": -0.0925, "target": [14, 720, 70, 780], "lane": None, "keep_lane": False,
              "text": "WASHROOM", "plate": [26, 568, 92], "open_name": "side_door_washroom_open.png",
              "open_tex": A + "hub_props/side_door_washroom_open.png", "leaves": [52, 610, 22, 88], "lamp": [38, 732],
              "paint_out": [[80, 556, 174, 596]]}
QDOOR_LOUNGE = {"side": "e", "at": [1427, 601], "lean": 0.090, "target": [1470, 720, 1515, 780], "lane": None, "keep_lane": False,
                "text": "LOUNGE", "plate": [1406, 568, 92], "open_name": "side_door_qlounge_open.png",
                "open_tex": A + "hub_props/side_door_qlounge_open.png", "leaves": [1450, 610, 22, 88], "lamp": [1487, 732],
                "paint_out": [[1362, 556, 1448, 596]]}
ODOOR_LOUNGE = dict(QDOOR_WASH, at=[415, 601], target=[421, 720, 477, 780], text="LOUNGE", plate=[433, 568, 92],
                    open_name="side_door_olounge_open.png", open_tex=A + "hub_props/side_door_olounge_open.png",
                    leaves=[459, 610, 22, 88], lamp=[445, 732], paint_out=[[487, 556, 581, 596]])


SOFA_DX = 33  # round 2: the sofa corner one floor tile east (96 px from the QUARTERS door to the sofa)


def side_door_face(room_side):
    """The doorway's span on the wall (the leaves' in GPT's painted door)."""
    return tuple(GPT_DOOR["leaves"])


PEEP_HUB = (1282, 262)  # FIX 12: the PEEPMASTER's feet in the NE nook (round 2: full size, 99 x 145; the nook widened to x 1338)
INSIGNIA = (695, 250, 150, 92)  # FIX 7: the unit insignia painted on the floor before the BRIEFING door (faded, no collision)


def hub():
    seats = [seat(p, f, "table") for p, f in TABLE]
    D = SOFA_DX
    seats += [seat((237 + D, 622), PI, "sofa"), seat((287 + D, 622), PI, "sofa"), seat((337 + D, 622), PI, "sofa"),
              seat((396 + D, 676), PI * 0.5, "tv"), seat((396 + D, 734), PI * 0.5, "tv")]  # (FIX 3: the armchair faces the TV)
    # (the sofa's middle and east places are boxed in by the coffee table and the armchair: they were always sat in
    # from behind the sofa's back, within reach; that spot is their approach)
    seats[9]["approach"] = [287 + D, 524]
    seats[10]["approach"] = [337 + D, 524]
    cx, cy = POOL[0] + POOL[2] / 2, POOL[1] + POOL[3] / 2
    props = [prop("MESS TABLE", (640, 385, 253, 255)), prop("BOARD", (395, 225, 118, 72)), prop("ARCHIVE", (945, 120, 200, 140)),
             prop("plant", (600, 120, 55, 100)), prop("plant", (880, 120, 55, 100)),
             prop("sofa", (190 + D, 550, 190, 85)), prop("coffee table", (220 + D, 645, 120, 90)), prop("armchair", (372 + D, 610, 66, 145)),
             prop("plant", (85, 740, 50, 60)), prop("plant", (1360, 740, 55, 60)),
             prop("PEEPMASTER", (PEEP_HUB[0] - 48, PEEP_HUB[1] - 40, 96, 40)), prop("JUKEBOX", (JUKE_HUB[0] - 14, JUKE_HUB[1] - 56, 28, 56)),
             prop("WATCH", (WATCH[0] - 30, 180, 54, WATCH[1] - 176)),
             prop("TV", TV), dict(prop("POOL", POOL), kind="pool"),
             prop("insignia", INSIGNIA, None)]  # (FIX 7: paint on the floor, walked over)
    doors = [door("briefing", (716, 92, 114, 84), (0, -1), (726, 110, 94, 85), "briefing", "lounge"),
             door("quarters", side_door_face(+1), (-1, 0), (50, side_door_face(+1)[1] + 2, 78, side_door_face(+1)[3] - 4), "quarters", "lounge",
                  kind="wall", open_tex=GPT_DOOR["open_tex"], open_at=GPT_DOOR["at"],
                  lamp=GPT_DOOR["lamp"]),  # FIX 4, round 2: GPT's door on the west wall
             door("offices", tuple(ODOOR_GPT["leaves"]), (1, 0), (1418, ODOOR_GPT["leaves"][1] + 4, 60, ODOOR_GPT["leaves"][3] - 8), "offices", "lounge",
                  label="OFFICES / CLASSROOM", kind="wall", open_tex=ODOOR_GPT["open_tex"], open_at=ODOOR_GPT["open_at"], lamp=ODOOR_GPT["lamp"]),  # FIX 2, 13; round 2: GPT's corner
             door("hall", (333, 830, 120, 90), (0, 1), (348, 795, 90, 75), "hall", "lounge", label="HALL OF HEROES"),
             door("hangar", None, (0, 1), (680, 800, 175, 95), "hangar", "lounge")]  # (the open stairs: no door leaf)
    uses = [use("BOARD", (455, 320)), use("WATCH", (WATCH[0] + 26, WATCH[1] + 26)), use("ARCHIVE", (1045, 292)),
            use("PEEPMASTER", (PEEP_HUB[0], PEEP_HUB[1] + 34)), use("JUKEBOX", (JUKE_HUB[0] - 40, JUKE_HUB[1] - 46))]
    stands = [{"at": [cx + dx, cy + dy], "kind": "pool"} for dx, dy in ((-34, -60), (34, -60), (-34, 60), (34, 60), (-100, 0), (100, 0))]
    hf = A + "hub_fronts.png"
    P = A + "hub_props/"
    return room("lobby", "hub.png", [(300, 190, 920, 610), (115, 500, 1310, 300), (1226, 182, 112, 136), (1214, 232, 14, 86)], props, seats, doors, uses,
                [(770, 300), (700, 320), (840, 320), (500, 450), (1000, 450), (520, 700), (1000, 720), (770, 720)],
                name="THE HUB (the original chibi lobby)",
                fronts=[[hf, [688, 434, 160, 146]], [hf, [702, 579, 63, 64]], [hf, [772, 579, 63, 64]]],
                sprites=[{"label": "JUKEBOX", "tex": P + "jukebox.png", "h": 58, "at": list(JUKE_HUB), "lift": 0.5},
                         {"label": "PEEPMASTER", "tex": P + "peepmaster.png", "h": 145, "at": list(PEEP_HUB), "lift": 0.5},
                         ],  # (the TV: painted in, GPT's)
                points={"cards": list(CARDS_HUB), "watch_feet": list(WATCH), "ticker": [455, 236]},
                seat_groups={"cards": list(range(8)), "tv": [11, 12]},  # (BETA-BASH from any seat at the mess table, as before)
                roster_seats=[3, 8, 12, 9, 6], zero_seats={"tsukikage": 0, "kagari": 1, "hayabusa": 2},
                stands=stands, pool_scale=0.62, pool_rack=False, tv_at=[TV[0] + TV[2], TV[1] + TV[3] / 2],
                keep_clear=[{"rect": [cx - 150, cy - 120, 300, 240], "label": "POOL: CUE ROOM (kept clear, 84 px walkways round it)"}],
                routes={"kurenai": [[1346, 545], [1060, 545], [990, 330], [772, 240]]})


# FIX 8: the quarters corridor's new things (tools/lobby_hub_art.py quarters draws them on these rects).
QUARTERS_PROPS = {"lockers": (104, 410, 29, 110), "notice board": (1092, 745, 136, 80), "rug": (1262, 452, 118, 74),
                  "nook bench": (1380, 446, 42, 96), "nook plant": (1376, 372, 48, 62), "door plant": (733, 372, 40, 52),
                  "crates": (1060, 372, 28, 56)}
QUARTERS_FLAT = {"doormat": (967, 382), "laundry": (538, 386)}  # (walked over: no collision)


def quarters():
    doors = [door("r%d" % (i + 1), (x - 41, 228, 82, 132), (0, -1), (x - 32, 300, 64, 80), "bedroom", "door", room=i + 1,
                  label="ROOM %02d" % (i + 1)) for i, x in enumerate(ROOM_X)]
    # side doors in the corridor's end walls: the washroom west, the lounge east
    W_, E_ = QDOOR_WASH, QDOOR_LOUNGE  # (round 2: GPT's side doors)
    doors += [door("showers", tuple(W_["leaves"]), (-1, 0), (40, 612, 85, 84), "showers", "quarters", label="WASHROOM",
                   kind="wall", open_tex=W_["open_tex"], open_at=W_["at"], lamp=W_["lamp"]),
              door("lounge", tuple(E_["leaves"]), (1, 0), (1405, 612, 85, 84), "lounge", "quarters", label="LOUNGE",
                   kind="wall", open_tex=E_["open_tex"], open_at=E_["at"], lamp=E_["lamp"])]
    props = [prop("lockers", r) for r in [(218, 765, 130, 65), (363, 718, 170, 122), (547, 748, 38, 82), (607, 742, 153, 88),
                                          (765, 752, 65, 88), (835, 762, 97, 78), (948, 766, 120, 64), (1088, 742, 142, 88), (1242, 752, 73, 88)]]
    props.append(prop("WARDROBE", (WARDROBE[0] - 26, 792, 52, 46)))  # (FIX 1: the hub-scale WARDROBE, 50 px wide)
    Q = QUARTERS_PROPS
    props += [prop("lockers", (Q["lockers"][0], Q["lockers"][1] + 6, Q["lockers"][2], Q["lockers"][3] - 10)),
              prop("nook bench", (Q["nook bench"][0] + 4, Q["nook bench"][1] + 4, Q["nook bench"][2] - 4, Q["nook bench"][3] - 8)),
              prop("plant", (Q["nook plant"][0] + 8, Q["nook plant"][1] + 30, 32, 30)), prop("plant", (Q["door plant"][0] + 6, Q["door plant"][1] + 26, 28, 24)),
              prop("crates", (Q["crates"][0], Q["crates"][1] + 20, Q["crates"][2], 34))]  # (FIX 8)
    seats = [seat((255, 795), 0.0, "seat"), seat((315, 795), 0.0, "seat"), seat((978, 797), 0.0, "seat"), seat((1038, 797), 0.0, "seat"),
             seat((1370, 470), PI * 0.5, "seat"), seat((1370, 518), PI * 0.5, "seat")]  # (FIX 8: the nook's bench, facing the room)
    return room("quarters", "quarters.png", [(108, 375, 1320, 450)], props, seats, doors, [use("WARDROBE", (WARDROBE[0], WARDROBE[1] - 74))],
                [(700, 600), (400, 600), (1000, 600), (300, 450), (1200, 450), (850, 500), (1100, 650), (600, 680)],
                name="THE QUARTERS CORRIDOR (bedrooms 01-08)",
                sprites=[{"label": "WARDROBE", "tex": A + "hub_props/wardrobe.png", "h": 96, "at": list(WARDROBE), "lift": 0.5}])


def showers():
    """The old washroom (lounge.gd's "washroom" area), as the game's "showers" room (LoungeAmenities)."""
    props = [prop("bench", (648, 522, 230, 76)), prop("basins", (1195, 296, 110, 272)), prop("plant", (1218, 705, 66, 112))]
    for i, x in enumerate(SHOWERS):  # the cubicles behind the floor's north edge (their art only)
        props.append(prop("SHOWER %d" % (i + 1), (x - 47, 95, 95, 205), None))
    for i, r in enumerate(STALLS):
        props.append(prop("STALL %d" % (i + 1), r, None))
    uses = [use("SHOWER %d" % (i + 1), (x, WASH_FRONT)) for i, x in enumerate(SHOWERS)]
    uses += [use("STALL %d" % (i + 1), (r[0] + r[2] / 2, WASH_FRONT)) for i, r in enumerate(STALLS)]
    uses += [use("BASIN %d" % (i + 1), p) for i, p in enumerate(SINKS)]
    doors = [door("quarters", (1287, 586, 28, 116), (1, 0), (1255, 594, 75, 96), "quarters", "showers", label="QUARTERS")]
    doors += [{"id": "s%d" % (i + 1), "label": "STALL %d" % (i + 1), "kind": "front", "dir": [0, -1], "face": list(r), "manual": True}
              for i, r in enumerate(STALLS)]
    return room("showers", "washroom.png", [(362, 312, 836, 450), (1180, 560, 106, 140)], props,
                [seat((705, 588), PI, "seat"), seat((820, 588), PI, "seat")], doors, uses,
                [(760, 450), (600, 400), (900, 400), (500, 650), (1000, 650), (760, 700), (1100, 450), (450, 450)],
                name="THE WASHROOM (showers, stalls, basins)")


# FIX 8: the eight bedrooms, eight different rooms (tools/lobby_hub_art.py bedrooms: the old bedroom's own pixels,
# mirrored for the even rooms (the bed on the east wall, the desk and locker to the west), and each its own things:
# the bedding, posters, a rug, clutter). Image px (the picture is drawn at 0.6); MIRROR_X: x' = MIRROR_X - x, about
# the door's middle, so the door stays where it is.
BED_S = 0.6
MIRROR_X = 1527
BEDROOMS = [  # room: [mirrored, what's in it (the art's decor set)]
    [False, "issue"], [True, "idol"], [False, "gym"], [True, "music"],
    [False, "home"], [True, "tsf"], [False, "picker"], [True, "fit"],
]


def _bed_rect(r, mirror):
    """A world rect of the original room, in room `mirror`'s picture (world px)."""
    if not mirror:
        return list(r)
    x0 = MIRROR_X * BED_S - (r[0] + r[2])
    return [round(x0, 1), r[1], r[2], r[3]]


def bedroom():
    s = BED_S  # drawn at 0.6 so the furniture matches the chibis; its door's face is world px here
    walk, desk, locker, use_at = (360, 240, 273, 216), (429, 243, 138, 102), (576, 168, 57, 171), (498, 360)
    variants = []
    for i, (mir, kind) in enumerate(BEDROOMS):
        ux = MIRROR_X * s - use_at[0] if mir else use_at[0]
        variants.append({"room": i + 1, "kind": kind, "mirror": mir, "tex": A + "hub_bedrooms/bedroom_%02d.png" % (i + 1),
                         "floor": [_bed_rect(walk, mir)], "props": [prop("DESK", _bed_rect(desk, mir)), prop("LOCKER", _bed_rect(locker, mir))],
                         "desk": [round(ux, 1), use_at[1]]})
    return room("bedroom", "bedroom.png", [walk], [prop("DESK", desk), prop("LOCKER", locker)],
                [], [door("door", (705 * s, 765 * s, 117 * s, 135 * s), (0, 1), (430, 452, 58, 98), "quarters", "")],
                [use("DESK", use_at)], [(459, 420)], name="A BEDROOM", scale=s,
                image=[0, 0, 1536 * s, 1024 * s], camera=[765 * s, 540 * s], variants=variants)


def office():
    blocks = [((200, 200, 105, 290), "bookcase"), ((175, 390, 70, 410), "cabinets"), ((315, 140, 70, 150), "flag"), ((1150, 195, 60, 100), "plant"),
              ((445, 290, 60, 60), "chair"), ((960, 290, 60, 60), "chair"), ((555, 310, 362, 190), "DESK"), ((700, 220, 105, 90), "her chair"),
              ((1210, 310, 150, 340), "map table"), ((1000, 618, 75, 155), "coffee table"), ((1125, 580, 115, 225), "sofa"), ((1240, 650, 120, 155), "dead floor")]
    return room("office", "office.png", [(240, 280, 1120, 520)], [prop(l, r) for r, l in blocks],
                [seat((1158, 670), PI * 0.5, "sofa"), seat((1158, 740), PI * 0.5, "sofa")],
                [door("offices", (682, 786, 108, 108), (0, 1), (692, 770, 88, 110), "offices", "office", label="OFFICES")], [], [(736, 760)],  # (FIX 13: out into the OFFICES corridor)
                name="THE C.O.'S OFFICE", fronts=[[A + "office_fronts.png", [553, 308, 367, 196]]])


def briefing():
    xs = [(540, 560), (685, 560), (850, 560), (995, 560), (545, 690), (685, 690), (850, 690), (990, 690)]
    return room("briefing", "briefing.png", [(300, 395, 950, 455)],
                [prop("PODIUM", (1075, 320, 125, 140)), prop("pillar", (270, 700, 80, 150)), prop("pillar", (1190, 700, 80, 150))],
                [seat(p, 0.0, "brief") for p in xs],
                [door("lounge", (708, 868, 110, 105), (0, 1), (720, 845, 90, 105), "lounge", "briefing")], [], [(765, 800)],
                name="THE BRIEFING ROOM", chair=A + "brief_chair.png", lectern=[1078, 314, 116, 144])


# FIX 9/10: the hangar's partition gone (tools/lobby_hub_art.py hangar): one open floor from the bay down to the
# LOUNGE stairs; what stood against the partition stands on it (blocks); the TSF terminal on its own desk east of the
# stair head (north of the stair posts: the lane between them and the desk 67 px), used from the south.
HANGAR_TERMINAL = (905, 620, 100, 57)


def hangar():
    blocks = [("TSF", (700, 380, 140, 190)), ("crates", (395, 690, 100, 85)), ("crates", (1035, 695, 100, 75)),
              ("stair post", (632, 772, 46, 150)), ("stair post", (858, 772, 44, 150)),  # (the stair head's two lit posts)
              ("plant", (256, 830, 44, 62)), ("crates", (310, 834, 170, 70)), ("crates", (500, 834, 120, 78)),
              ("workbench", (910, 834, 236, 78)), ("crates", (1152, 834, 64, 70)), ("plant", (1226, 840, 62, 62)),
              ("TSF TERMINAL", HANGAR_TERMINAL)]
    return room("hangar", "hangar.png", [(240, 560, 1060, 390), (610, 280, 320, 290)],
                [prop(l, r) for l, r in blocks], [],
                [door("lounge", None, (0, 1), (700, 900, 140, 95), "lounge", "hangar")],  # (the stairs up to the hub: no door leaf)
                [use("TSF TERMINAL", (HANGAR_TERMINAL[0] + HANGAR_TERMINAL[2] / 2, HANGAR_TERMINAL[1] + HANGAR_TERMINAL[3] + 43))],
                [(770, 860), (730, 840), (810, 840), (720, 800), (820, 800), (770, 800), (560, 780), (1060, 790)],
                name="THE HANGAR", points={"bay": [770, 575]})


def hall():
    return room("hall", "hall.png", [(200, 525, 1140, 250)], [prop("BENCH", (615, 565, 310, 70))],
                [seat((700, 613), 0.0, "seat"), seat((770, 613), 0.0, "seat"), seat((840, 613), 0.0, "seat")],
                [door("lounge", (690, 815, 165, 120), (0, 1), (705, 770, 135, 140), "lounge", "hall")],
                [use("WALL OF NAMES", (770, 540))], [(772, 700)], name="THE HALL OF HEROES", bare_patch=True)


# FIX 13: the OFFICES corridor (tools/lobby_hub_art.py offices: the quarters corridor's own art, cut down to three bays
# and its west end, centred in the picture: OX is the shift of its west part). Bays: the CLASSROOM, a locked STORES,
# the C.O. OFFICE; the side door at the west end back to the hub.
OX = 407  # quarters x [0, 426) -> + OX; quarters x [1240, 1536) -> x - 1240 + 426 + OX
OFF_DOORS = {"classroom": 190 + OX, "stores": 346 + OX, "office": 1322 - 1240 + 426 + OX}  # 597, 753, 915
OFF_BENCH = (218 + OX, 765, 130, 65)  # the bench (the quarters' west bench, where it was), two seats
OFF_COOLER = (782, 718, 34, 100)  # a water cooler where the quarters' lockers were cut
OFF_BOARD = (920, 744, 92, 56)  # a notice board by the east end
OFF_PROPS = [("water cooler", (OFF_COOLER[0] + 2, 790, OFF_COOLER[2] - 4, 34)), ("plant", (1242 - 1240 + 426 + OX, 752, 73, 88)),
             ("notice board", (OFF_BOARD[0] + 2, 770, OFF_BOARD[2] - 4, 34))]


def offices():
    doors = [door(k, (x - 41, 228, 82, 132), (0, -1), (x - 32, 300, 64, 80), k if k != "stores" else None, "offices",
                  label={"classroom": "CLASSROOM", "stores": "STORES", "office": "C.O. OFFICE"}[k]) for k, x in OFF_DOORS.items()]
    for d in doors:
        if d["id"] == "stores":  # (locked for good: no doorway)
            d.pop("gate"); d.pop("trigger")
            d["locked"] = True
    L_ = ODOOR_LOUNGE
    doors.append(door("lounge", tuple(L_["leaves"]), (-1, 0), (40 + OX, 612, 85, 84), "lounge", "offices", label="LOUNGE",
                      kind="wall", open_tex=L_["open_tex"], open_at=L_["at"], lamp=L_["lamp"]))
    props = [prop("bench", OFF_BENCH)] + [prop(l, r) for l, r in OFF_PROPS]
    bx = OFF_BENCH[0]
    seats = [seat((bx + 37, 795), 0.0, "seat"), seat((bx + 97, 795), 0.0, "seat")]
    return room("offices", "hub_offices.png", [(108 + OX, 375, 506, 450)], props, seats, doors, [],
                [(768, 600), (650, 600), (900, 600), (560, 500), (980, 500), (768, 700), (640, 680), (900, 680)],
                name="THE OFFICES CORRIDOR (the C.O. OFFICE, the CLASSROOM)",
                routes={"kurenai": [[915, 470], [600, 640]]})  # (her desk -> the hub: from her door down and west to the side door)


# The CLASSROOM (tools/lobby_hub_art.py classroom: the briefing room's shell, its floor cleared, the lobby build's
# desks and computers placed): two rows of two-student desks facing the big screen (LectureProjector) and the
# lectern; two computers on each side wall (sit, E: the CRT terminal).
CLASS_DESKS = [(520, 460), (870, 460), (520, 620), (870, 620)]  # each 160 x 103: the desk, its two chairs behind it
CLASS_DESK = (160, 103)
CLASS_PCS = [((298, 440), "w"), ((298, 590), "w"), ((1208, 470), "e"), ((1208, 600), "e")]  # each 44 x 104, against the wall
CLASS_PC = (44, 104)


def classroom():
    props = [prop("PODIUM", (1075, 320, 125, 140)), prop("pillar", (270, 700, 80, 150)), prop("pillar", (1190, 700, 80, 150)),
             prop("flag", (365, 380, 60, 35))]
    seats = []
    for x, y in CLASS_DESKS:
        props.append(prop("desk", (x + 2, y + 2, CLASS_DESK[0] - 4, 70)))
        seats += [seat((x + 46, y + 88), 0.0, "class"), seat((x + 113, y + 88), 0.0, "class")]
    for (x, y), side in CLASS_PCS:
        props.append(prop("COMPUTER", (x, y, CLASS_PC[0], CLASS_PC[1])))
        cy = y + CLASS_PC[1] / 2
        if side == "w":
            seats.append(seat((x + CLASS_PC[0] + 22, cy), PI * 0.5, "computer"))
        else:
            seats.append(seat((x - 22, cy), -PI * 0.5, "computer"))
    return room("classroom", "hub_classroom.png", [(300, 395, 950, 455)], props, seats,
                [door("offices", (708, 868, 110, 105), (0, 1), (720, 845, 90, 105), "offices", "classroom", label="OFFICES")], [],
                [(765, 800), (700, 780), (830, 780), (765, 420)], name="THE CLASSROOM",
                screen=[492, 114, 556, 210], points={"lectern": [1137, 482]})


def main():
    os.makedirs(OUT, exist_ok=True)
    rooms = {"lobby": hub(), "quarters": quarters(), "showers": showers(), "bedroom": bedroom(), "office": office(),
             "briefing": briefing(), "hangar": hangar(), "hall": hall(), "offices": offices(), "classroom": classroom()}
    for k, d in rooms.items():
        with open(os.path.join(OUT, k + ".json"), "w", newline="\n") as f:
            json.dump(d, f, indent=1)
            f.write("\n")
        print("%-9s %2d walk rects, %2d props, %2d seats, %2d doors, %d uses -> assets/lounge/hub/%s.json" % (
            k, len(d["floor"]), len(d["props"]), len(d["seats"]), len(d["doors"]), len(d["uses"]), k))


if __name__ == "__main__":
    main()
