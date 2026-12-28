"""The connected base (docs/lobby_designs/base/, made by base_plan.py) as a lobby the game's lounge runs: LobbyLayout
variant "base" (--lobby=base, or [display] lobby = "base"). The Developer 2026-10-23: "Layout approved. Wire the 3D base
into the game's lounge"; then "1 room is only present at a time, like before. Briefing room = new area."

usage: python tools/lobby_editor/base_export.py      (writes assets/lounge/base/)

Every room is its own lounge area (lounge.gd AREAS): the lobby is "lounge", the base corridor is the hub's "offices"
(it joins the C.O.'s office and the classroom, as the hub's did), the rec room, the galley and the main entrance are
their own; the eight bedrooms are the lounge's bedroom "variants" (each its own floor, furniture, desk, door).
A door's id in its room is the area it leads to (the bedrooms' "r1".."r8" / "door" as the lounge has them).
Coordinates stay the base's own world px (1 px = 1 cm, every room where it is in the base), so the 3D base the lounge
draws (Base3DWorld) lines up; the lounge shows only the room you're in.

Also written: assets/lounge/base/design/<room>.json (the base's room files, for the 3D build) and the named points the
lounge's people walk by (the captain's desk and podium, the briefing room's ways in, where pilots stand).
"""
import json, math, os, shutil

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
SRC = os.path.join(ROOT, "docs", "lobby_designs", "base")
OUT = os.path.join(ROOT, "assets", "lounge", "base")
GAP = 60.0
AREA_OF = {"lobby": "lounge", "corridor": "offices"}
FILE_OF = {"lounge": "lobby"}  # area -> its layout file (LobbyLayout.FILES); the rest are named after their area
LABELS = {"PLAQUES": "WALL OF NAMES"}  # base prop / use label -> the lounge's
DIRS = {"N": [0, -1], "S": [0, 1], "W": [-1, 0], "E": [1, 0]}

ROOMS = {f[:-5]: json.load(open(os.path.join(SRC, f), encoding="utf-8")) for f in os.listdir(SRC) if f.endswith(".json")}


def area_of(room):
    if room.startswith("bedroom_"):
        return "bedroom"
    return AREA_OF.get(room, room)


def coll_of(p):
    if "coll" in p:
        return p["coll"]
    r = p["rect"]
    i = 6.0 if min(r[2], r[3]) > 30.0 else 2.0
    return [r[0] + i, r[1] + i, r[2] - 2 * i, r[3] - 2 * i]


def passage(dr):
    """The wall gap behind door dr (between its room's floor and the next one's), a little into both."""
    c, hw, L = float(dr["c"]), float(dr["w"]) * 0.5 - 8.0, float(dr["line"])
    s = dr["side"]
    if s == "N": return [c - hw, L - GAP - 30.0, 2 * hw, GAP + 60.0]
    if s == "S": return [c - hw, L - 30.0, 2 * hw, GAP + 60.0]
    if s == "W": return [L - GAP - 30.0, c - hw, GAP + 60.0, 2 * hw]
    return [L - 30.0, c - hw, GAP + 60.0, 2 * hw]


def grow(r, g):
    return [r[0] - g, r[1] - g, r[2] + 2 * g, r[3] + 2 * g]


def door_id(room, to, base_id):
    """A door's id as the lounge knows it: the area it leads to (the quarters' r1..r8 and a bedroom's "door" as is)."""
    if room == "quarters" and to.startswith("bedroom_"):
        return base_id
    if room.startswith("bedroom_"):
        return "door"
    return area_of(to)


def area_file(rn):
    """One room's layout as the lounge's area file."""
    d = ROOMS[rn]
    area = area_of(rn)
    o = {"room": FILE_OF.get(area, area), "name": d.get("name", rn), "plan": "base", "floor": [list(map(float, f)) for f in d["floor"]],
         "props": [], "seats": [], "stands": [], "uses": [], "doors": [], "spawns": list(d.get("spawns", [])), "keep_clear": [],
         "points": dict(d.get("points") or {})}
    for p in d["props"]:
        o["props"].append({"label": LABELS.get(p["label"], p["label"]), "rect": p["rect"], "coll": p["coll"] if "coll" in p else coll_of(p)})
    for s in d["seats"]:
        gname = s.get("group", "")
        if rn == "lobby" and gname == "table":
            gname = "cards"  # (the mess table is the BETA-BASH table, as in the hub)
        if rn == "lobby" and gname == "sofa":
            gname = "tv"
        if rn == "classroom" and gname == "desk":
            gname = "computer"  # (the desk simulators: sit, E: the CRT terminal)
        o["seats"].append({"at": s["at"], "face": float(s["face"]), "group": gname, "approach": None})
    o["stands"] = [{"at": st["at"], "kind": st["kind"]} for st in d.get("stands", [])]
    o["uses"] = [{"at": u["at"], "label": LABELS.get(u["label"], u["label"]), "kind": u.get("kind", "use")} for u in d.get("uses", [])]
    o["keep_clear"] = [{"rect": k["rect"], "label": k.get("label", "")} for k in d.get("keep_clear", [])]
    for dr in d["doors"]:
        to = dr.get("to", "")
        if to in ROOMS:
            od = {"id": door_id(rn, to, dr["id"]), "label": dr.get("label", dr["id"]), "side": dr["side"], "kind": "front",
                  "dir": DIRS[dr["side"]], "face": None, "gate": passage(dr), "trigger": grow(passage(dr), 40.0),
                  "heavy": bool(dr.get("heavy", False)), "to": area_of(to), "to_door": door_id(to, rn, dr["to_door"])}
            if rn == "quarters" and to.startswith("bedroom_"):
                od["room"] = int(to.split("_")[1])
            elif "room" in dr:
                od["room"] = int(dr["room"])
            o["doors"].append(od)
        elif rn == "entrance" and dr.get("label") == "OUTSIDE":
            # the base's way in: arrivals only (it opens and shuts, nobody walks out through it)
            o["doors"].append({"id": "outside", "label": "OUTSIDE", "side": dr["side"], "kind": "front", "dir": DIRS[dr["side"]],
                               "face": None, "gate": passage(dr), "trigger": grow(passage(dr), 40.0), "heavy": False})
    if d.get("tv_at"):
        o["tv_at"] = d["tv_at"]
    if d.get("routes"):
        o["routes"] = d["routes"]
    xs = [f[0] for f in o["floor"]] + [f[0] + f[2] for f in o["floor"]]
    ys = [f[1] for f in o["floor"]] + [f[1] + f[3] for f in o["floor"]]
    o["image"] = [min(xs) - 40, min(ys) - 300, max(xs) - min(xs) + 80, max(ys) - min(ys) + 340]
    o["tex"] = "res://assets/lounge/base/blank.png"
    return o


def pt(x, y):
    return [x, y]


def main():
    os.makedirs(os.path.join(OUT, "design"), exist_ok=True)
    for sub in ("", "design"):
        for f in os.listdir(os.path.join(OUT, sub)):
            if f.endswith(".json"):
                os.remove(os.path.join(OUT, sub, f))
    areas = {}
    for rn in ROOMS:
        if not rn.startswith("bedroom_"):
            areas[area_of(rn)] = area_file(rn)
    L = areas["lounge"]
    L["points"]["ticker"] = pt(1130, -300 * 1.28)  # (above the MISSION BOARD on the wall: the 2D overlay's wall-height lift)
    L["routes"] = {"kurenai": [pt(1400, 120), pt(800, 140)]}  # in from the corridor door -> the briefing doors
    B = areas["briefing"]
    B["lectern"] = [890, -760, 140, 70]
    B["points"].update({
        "podium": pt(960, -790), "brief_in": [pt(760, -100), pt(760, -200)],
        "podium_leg": [pt(560, -200), pt(560, -790), pt(960, -790)],
        "kurenai_leg": [pt(760, -100), pt(760, -200), pt(560, -200), pt(680, -790)], "kurenai_spot": pt(680, -790),
        "brief_stand": [pt(900, -150), pt(1050, -150), pt(1200, -150), pt(950, -100), pt(1100, -100), pt(1250, -100)],
        "cam_at": pt(960, -460),
        # the seats' ways: the aisle west of the desk rows (x) meeting the lane behind them (y); the gap between the
        # back desk row and the front row's chairs (y); LoungeWalk.brief_seat_pts
        "brief_aisle": pt(560, -180), "brief_gap": pt(560, -430),
    })
    O = areas["office"]
    O["points"].update({
        "desk": pt(1820, -525),
        "to_door": [pt(1680, -525), pt(1680, -310), pt(1820, -140), pt(1820, -100)],
        "spots": [[[pt(1680, -525), pt(1610, -140)], math.pi * 0.5],
                  [[pt(1960, -525), pt(2010, -470)], -math.pi * 0.5],
                  [[pt(1960, -525), pt(1960, -300), pt(1820, -260)], math.pi]],
    })
    areas["classroom"]["points"]["lectern"] = pt(2770, 860)
    # the bedrooms: one file, eight variants (each its own floor, furniture, desk, chair and door)
    bed = None
    variants = []
    for i in range(1, 9):
        b = area_file("bedroom_%d" % i)
        desk = next((u["at"] for u in b["uses"] if u["label"] == "DESK"), b["spawns"][0])
        chair = next((s["at"] for s in b["seats"] if s["group"] == "desk"), None)
        variants.append({"tex": b["tex"], "floor": b["floor"], "props": b["props"], "desk": desk, "chair": chair,
                         "doors": b["doors"], "spawns": b["spawns"], "seats": b["seats"]})
        if bed is None:
            bed = b
    bed["variants"] = variants
    areas["bedroom"] = bed
    for area, o in areas.items():
        json.dump(o, open(os.path.join(OUT, FILE_OF.get(area, area) + ".json"), "w", encoding="utf-8", newline="\n"), indent=1)
    for room in ROOMS:
        shutil.copyfile(os.path.join(SRC, room + ".json"), os.path.join(OUT, "design", room + ".json"))
    print("base lobby ->", OUT)
    for area, o in sorted(areas.items()):
        print("  %-9s props %2d  seats %2d  doors %s" % (area, len(o["props"]), len(o["seats"]), [(d["id"], d.get("to"), d.get("to_door")) for d in o["doors"]]))


if __name__ == "__main__":
    main()
