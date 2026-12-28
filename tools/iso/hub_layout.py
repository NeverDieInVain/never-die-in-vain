# THE HUB RELAYOUT (the Developer 2026-10-30: "build it exactly as your 2d layout plan", tools/_dbg/base_plan.py):
# writes the hub's new rooms (lobby, bedroom hall, the two wing corridors, the entrance), the trimmed / re-doored
# existing ones (ready, briefing_v2, classroom, office, washroom, rec, hangar's sim bay, the eight bedrooms turned
# 4 x 6) and data/iso_rooms/base.json. Run ONCE from the project root (not idempotent: the hangar's tape and third
# pod would double); the room files are the source afterwards.
import json, os

R = "data/iso_rooms/%s.json"
GRANITE = {"floor_tex": "floor_granite", "wall_tex": "wall_bulkhead", "floor_m": 4.0, "wall_m": [2.0, 2.8],
           "floor_rough": 0.3, "ceiling_cool": True}
COOL_FLOOR = {"floor_tex": "res://assets/iso/kit/floor_2x2_cool_floor_cool.png", "floor_m": 2.0}
WARM_FLOOR = {"floor_tex": "res://assets/iso/kit/floor_2x2_floor.png", "floor_m": 2.0}


def load(n):
    return json.load(open(R % n))


def save(n, d):
    json.dump(d, open(R % n, "w"), indent=1)


def shell(w, d, kit, north_doors=(), west_doors=(), north=True, west=True):
    """Floors (2 x 2 slabs, the last row / column pulled back to overlap so an odd size never pokes into a neighbour:
    the room's floor is world-skinned so the overlap doesn't show), the north and west wall runs with door_2 gaps
    (a door at x / z covers x..x+2 north, z-2..z west), the corner."""
    p = []
    xs = list(range(0, w - 1, 2)) + ([w - 2] if w % 2 else [])
    zs = list(range(0, d - 1, 2)) + ([d - 2] if d % 2 else [])
    for x in xs:
        for z in zs:
            p.append({"p": "floor_2x2" + kit, "at": [x + 2.0, float(z)], "yaw": 270})
    if north:
        gap = set()
        for x in north_doors:
            gap |= {x, x + 1}
            p.append({"p": "door_2" + kit, "at": [x, 0], "yaw": 0})
        p += [{"p": "wall_1" + kit, "at": [x, 0], "yaw": 0} for x in range(w) if x not in gap]
    if west:
        gap = set()
        for z in west_doors:
            gap |= {z - 1, z}
            p.append({"p": "door_2" + kit, "at": [0, z], "yaw": 90})
        p += [{"p": "wall_1" + kit, "at": [0, z], "yaw": 90} for z in range(1, d + 1) if z not in gap]
    if north and west:
        p.append({"p": "corner" + kit, "at": [0, 0], "yaw": 0})
    return p


def ndoor(x):
    return {"at": [x, 0], "yaw": 0, "centre": [x + 1.0, 0.0], "locked": False}


def wdoor(z):
    return {"at": [0, z], "yaw": 90, "centre": [0.0, z - 1.0], "locked": False}


def keep_pieces(d, w, dep):
    """A trimmed room's own odd pieces (dividers, screens, the hangar's columns) that still fit."""
    return [e for e in d["pieces"] if not e["p"].startswith(("floor_2x2", "wall_1", "corner", "door_2"))
            and float(e["at"][0]) <= w and float(e["at"][1]) <= dep]


# --- the LOBBY (new, 13 x 10): granite and steel, the memorial corner, doors to the ready room, the bedroom hall,
# the classroom, the office; a locked main entrance on its south edge
lobby = {"name": "lobby", "size": [13, 10], "kit": "_cool", "vary": 0.0, **GRANITE,
         "_note": "The hub's lobby (the Developer 2026-10-30). The memorial: the wall of names in the north-west corner.",
         "pieces": shell(13, 10, "_cool", north_doors=(5, 10), west_doors=(6, 10)),
         "doors": [ndoor(5), ndoor(10), wdoor(6), wdoor(10),
                   {"at": [5.0, 10], "yaw": 0, "centre": [6.0, 10.0], "locked": True, "side": "s"}],
         "names_wall": {"x": 2.1, "w": 3.6, "y0": 1.12, "y1": 2.74},
         "props": [{"p": "candle_table", "at": [0.75, 0.75], "yaw": 45, "use": "hall"},
                   {"p": "bench", "at": [2.1, 2.7], "yaw": 180, "scale": 0.7, "seat": True, "use": "hall"},
                   {"p": "flag", "at": [0.4, 3.2], "yaw": 90},
                   {"p": "plant", "at": [9.5, 0.5], "yaw": 0},
                   {"p": "plant", "at": [10.5, 9.45], "yaw": 0},
                   {"p": "plant", "at": [0.5, 9.45], "yaw": 0},
                   {"p": "bench", "at": [12.3, 4.4], "yaw": 270, "scale": 0.7, "seat": True},
                   {"p": "bench", "at": [12.3, 6.4], "yaw": 270, "scale": 0.7, "seat": True},
                   {"p": "watercooler", "at": [8.6, 0.4], "yaw": 0}],
         "decals": [{"tex": "noticeboard", "on": "west", "at": [7.2, 1.6]},
                    {"tex": "clock", "on": "north", "at": [8.6, 2.3]}],
         "ceiling_lights": [[3.3, 3.0], [9.7, 3.0], [3.3, 7.4], [9.7, 7.4]],
         "spawn": [6.5, 6.5], "sun": {"color": [0.82, 0.9, 1.0], "energy": 0.6}, "ambient": 0.45}
save("lobby", lobby)

# --- the ENTRANCE (new, 3 x 4): the lobby's south door's far side, the rest of the base beyond (not built)
ent = {"name": "entrance", "size": [3, 4], "kit": "_cool", "vary": 0.0, **GRANITE,
       "pieces": shell(3, 4, "_cool", north_doors=(0,)),  # (the frame of the lobby's south door, drawn on this wall)
       "props": [], "decals": [], "doors": [], "spawn": [1.5, 2.0],
       "sun": {"color": [0.82, 0.9, 1.0], "energy": 0.6}, "ambient": 0.45}
save("entrance", ent)

# --- the BEDROOM HALL (new, 3 x 20) and the two WING corridors (new, 16 x 3): cool steel, the old corridor's dressing
bh = {"name": "bedhall", "size": [3, 20], "kit": "_cool", "vary": 0.07, **COOL_FLOOR,
      "pieces": shell(3, 20, "_cool"), "doors": [],
      "props": [{"p": "plant", "at": [0.5, 0.5], "yaw": 0}, {"p": "extinguisher", "at": [0.3, 12.0], "yaw": 90},
                {"p": "bench", "at": [0.36, 16.6], "yaw": 90, "scale": 0.7, "seat": True}],
      "decals": [{"tex": "lamp", "on": "west", "at": [3.0, 1.9], "glow": True},
                 {"tex": "lamp", "on": "west", "at": [10.0, 1.9], "glow": True},
                 {"tex": "lamp", "on": "west", "at": [17.0, 1.9], "glow": True},
                 {"tex": "noticeboard", "on": "west", "at": [6.2, 1.6]},
                 {"tex": "phone", "on": "west", "at": [13.6, 1.3]}],
      "spawn": [1.5, 18.0]}
save("bedhall", bh)
for k in (1, 2):
    wg = {"name": "wing%d" % k, "size": [16, 3], "kit": "_cool", "vary": 0.07, **COOL_FLOOR,
          "pieces": shell(16, 3, "_cool", north_doors=(1, 5, 9, 13), west_doors=(3,)),
          "doors": [wdoor(3)],
          "props": [{"p": "bin", "at": [15.6, 0.35], "yaw": 0}],
          "decals": [{"tex": "lamp", "on": "north", "at": [x, 1.9], "glow": True} for x in (4.0, 12.0)],
          "spawn": [8.0, 1.5]}
    # (the bedrooms' doors are the bedrooms' own: drawn on this wall, owned by the room beyond, "side": "s")
    save("wing%d" % k, wg)

# --- the BEDROOMS, turned 4 x 6 (the door on the south edge, into the wing corridor)
for k in range(1, 9):
    b = load("bedroom%d" % k)
    b["size"] = [4, 6]
    b["pieces"] = shell(4, 6, b.get("kit", ""))
    b["doors"] = [{"at": [1, 6], "yaw": 0, "centre": [2.0, 6.0], "locked": False, "side": "s"}]
    place = {"bed": ([2.95, 0.65], 90), "desk": ([0.45, 2.0], 90), "wardrobe": ([0.4, 4.1], 90),
             "shelf": ([0.8, 0.25], 0), "cardbox": ([3.4, 5.35], 0)}
    for e in b["props"]:
        if e.get("item") in place:
            e["at"], e["yaw"] = place[e["item"]]
    b["decals"] = [{"tex": "lamp", "on": "north", "at": [1.6, 1.75], "glow": True},
                   {"tex": "rug", "on": "floor", "at": [2.0, 3.2]}]
    b["spawn"] = [2.0, 4.5]
    save("bedroom%d" % k, b)

# --- the READY ROOM: a door into the hangar on its west wall (z 2..4), the CRT desk moved off it
rd = load("ready")
rd["pieces"] = keep_pieces(rd, 8, 6) + shell(8, 6, "_cool", north_doors=(3,), west_doors=(4,))
rd["doors"] = [ndoor(3), wdoor(4)]
for e in rd["props"]:
    if e["p"] == "crt_desk":
        e["at"] = [0.45, 5.0]
    elif e["p"] == "office_chair":
        e["at"] = [1.2, 5.0]
    elif e["p"] == "bin":
        e["at"] = [0.35, 0.9]
    elif e["p"] == "plant":
        e["at"] = [7.5, 5.5]
    elif e["p"] == "bench":
        e["at"] = [7.54, 3.6]
rd["decals"] = [{"tex": "lamp", "on": "west", "at": [1.0, 1.75], "glow": True},
                {"tex": "lamp", "on": "west", "at": [5.0, 2.1], "glow": True},
                {"tex": "clock", "on": "north", "at": [6.0, 2.2]},
                {"tex": "poster", "on": "west", "at": [5.6, 1.5]},
                {"tex": "scuffs", "on": "floor", "at": [4.0, 3.0], "yaw": 0}]
save("ready", rd)

# --- the BRIEFING ROOM: its door to the hangar walled up (in only through the ready room)
bf = load("briefing_v2")
bf.pop("door", None)
bf["doors"] = []
bf["pieces"] = [e for e in bf["pieces"] if not (e["p"].startswith("door_2") and e.get("yaw") == 90)]
bf["pieces"] += [{"p": "wall_1_cool", "at": [0, 6], "yaw": 90}, {"p": "wall_1_cool", "at": [0, 7], "yaw": 90}]
save("briefing_v2", bf)

# --- the CLASSROOM, 10 x 7, and the OFFICE, 8 x 6 (a metre off each, as the plan)
cl = load("classroom")
cl["size"] = [10, 7]
cl.update(WARM_FLOOR)
cl["pieces"] = keep_pieces(cl, 10, 7) + shell(10, 7, "")
for e in cl["props"]:
    if e["p"] == "plant":
        e["at"][1] = 6.4
cl["decals"] = [x for x in cl["decals"] if not (x["on"] == "floor")] + [{"tex": "scuffs", "on": "floor", "at": [4.9, 6.2], "yaw": 0}]
cl["spawn"] = [4.9, 6.2]
save("classroom", cl)
of = load("office")
of["size"] = [8, 6]
of.update(WARM_FLOOR)
of["pieces"] = shell(8, 6, "")
of["props"] = [e for e in of["props"] if not (e["p"] == "plant" and e["at"][0] > 7)]
for e in of["props"]:
    if e["p"] in ("coffee_table", "armchair"):
        e["at"][1] = 4.7
    elif e["p"] == "plant":
        e["at"] = [0.5, 5.45]
of["decals"] = [x for x in of["decals"] if x["tex"] != "rug"] + [{"tex": "rug", "on": "floor", "at": [6.3, 4.7]}]
of["spawn"] = [3.0, 4.8]
save("office", of)

# --- the SHOWERS, 9 x 6: the lobby door on the west wall (z 1..3), the back door to wing 2 on the north (kept)
wr = load("washroom")
wr["size"] = [9, 6]
wr["pieces"] = keep_pieces(wr, 9, 6) + shell(9, 6, "_cool", north_doors=(6,), west_doors=(3,))
wr["doors"] = [ndoor(6), wdoor(3)]
mv = {"basins": ([0.45, 4.5], 90), "toilets": ([8.1, 3.6], 270), "bin": ([8.6, 0.4], 0), "plant": ([8.5, 5.5], 0),
      "bench": ([5.4, 5.2], 0)}
for e in wr["props"]:
    if e["p"] in mv:
        e["at"], e["yaw"] = list(mv[e["p"]][0]), mv[e["p"]][1]
wr["decals"] = [x for x in wr["decals"] if x["on"] != "west" and x["tex"] != "hatch"] + [
    {"tex": "mirror", "on": "west", "at": [3.8, 1.5]}, {"tex": "mirror", "on": "west", "at": [4.5, 1.5]},
    {"tex": "mirror", "on": "west", "at": [5.2, 1.5]}, {"tex": "lamp", "on": "west", "at": [4.5, 2.15], "glow": True},
    {"tex": "hatch", "on": "floor", "at": [3.0, 3.6]}]
wr["spawn"] = [3.0, 2.5]
save("washroom", wr)

# --- the REC ROOM, 12 x 8: the lobby door on the west wall (z 2..4), the old north door walled up, the games rearranged
rc = load("rec")
rc["size"] = [12, 8]
rc["pieces"] = shell(12, 8, "_cool", west_doors=(4,))
rc["doors"] = [wdoor(4)]
mv = {"bookshelf": [0.4, 5.2], "peepmaster": [0.55, 6.8], "watercooler": [0.4, 7.6], "pingpong": [10.6, 5.8],
      "bin": [11.5, 1.8]}
props = []
for e in rc["props"]:
    if e["p"] in mv:
        e["at"] = mv[e["p"]]
    if e["p"] == "plant":
        if e["at"][1] > 10:
            continue
        if e["at"][0] > 12:
            e["at"] = [11.4, 0.6]
    props.append(e)
rc["props"] = props
dec = []
for x in rc["decals"]:
    if x["on"] == "west":
        continue
    if x["tex"] == "poster":
        x["at"] = [10.9, 1.5]
    if x["tex"] == "grate":
        x["at"] = [11.3, 7.4]
    dec.append(x)
rc["decals"] = dec + [{"tex": "lamp", "on": "west", "at": [1.0, 1.75], "glow": True},
                      {"tex": "noticeboard", "on": "west", "at": [5.0, 1.6]},
                      {"tex": "menuboard", "on": "west", "at": [6.6, 1.75]}]
rc["spawn"] = [6.0, 3.0]
save("rec", rc)

# --- the HANGAR: the sim pods into a taped bay in the south-west corner, the forklift out of the ready-room door's way
hg = load("hangar")
mv = {"simpod": None, "terminal_desk": [3.9, 11.0], "forklift": [3.0, 4.6], "clutter_b": [16.9, 5.6]}
pods = [[1.4, 9.6], [1.4, 12.4]]
for e in hg["props"]:
    if e["p"] == "simpod":
        e["at"] = pods.pop(0)
    elif e["p"] == "office_chair":
        e["at"] = [4.6, 11.0]
    elif e["p"] in mv:
        e["at"] = mv[e["p"]]
hg["props"].append({"p": "simpod", "at": [5.4, 13.3], "yaw": 0, "use": "sim"})
hg["decals"] += [{"tex": "hazard_tape", "on": "floor", "at": [x + 0.5, 8.4], "yaw": 0} for x in range(0, 7)]
hg["decals"] += [{"tex": "hazard_tape", "on": "floor", "at": [7.2, z + 0.5], "yaw": 90} for z in range(9, 13)]
save("hangar", hg)

# --- THE BASE: where each room stands, and which of its cut (south / east) edge metres another room's wall covers
def rng(a, b):
    return list(range(a, b))


rooms = [
    ("hangar", 3, 2, rng(6, 18), rng(0, 14)),
    ("briefing_v2", 21, 2, rng(0, 8), rng(0, 8)),
    ("ready", 21, 10, rng(0, 8), rng(0, 6)),
    ("lobby", 19, 16, rng(5, 8), rng(0, 10)),
    ("entrance", 24, 26, [], []),
    ("classroom", 9, 16, rng(2, 10), rng(0, 7)),
    ("office", 11, 23, [], rng(0, 3)),
    ("washroom", 32, 15, rng(0, 9), []),
    ("rec", 32, 21, [], []),
    ("bedhall", 29, -4, rng(0, 3), rng(1, 20)),
    ("wing1", 32, 3, rng(0, 16), []),
    ("wing2", 32, 12, rng(0, 9), []),
]
for i in range(4):
    rooms.append(("bedroom%d" % (i + 1), 32 + 4 * i, -3, rng(0, 4), rng(0, 6) if i < 3 else []))
    rooms.append(("bedroom%d" % (i + 5), 32 + 4 * i, 6, rng(0, 4), rng(0, 6) if i < 3 else []))
# (the plan's metres less 3, 2: the hangar, briefing and ready room keep the world places the base's code knows them by)
base = {"rooms": [{"room": n, "at": [x - 3, z - 2], "rim_skip": {"s": s, "e": e}} for n, x, z, s, e in rooms],
        "spawn": [22.5, 20.0]}
save("base", base)
print("hub written:", len(rooms), "rooms")
