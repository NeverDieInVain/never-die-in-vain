"""THE HALL OF HEROES JOINED TO THE BASE (the Developer 2026-11-30: "on the north west side, could come off the intro
corridor area"). The hall (data/iso_rooms/heroes.json, tools/iso/rooms.py heroes(): 8 x 11 m) stands at world (10, -2):
the empty block between the hangar's east wall and the briefing / ready rooms' west wall, north of the hangar corridor
(hangar_way), entered from that corridor through a new door in its north wall at 3..5 m (world x 13..15, z 9).

  python tools/iso/heroes_join.py   -> data/iso_rooms/base.json, hangar_way.json (run again: no change)

Edits the layouts in place (they have been tuned by hand since tools/iso/hub_layout.py wrote them: it isn't rerun):
  base.json        the hall's entry; its south edge all the corridor's wall, its east edge the briefing and ready rooms'
                   west walls from z 2 on (no rim there); the hangar's east rim skipped where the hall's west wall stands
  hangar_way.json  the two wall metres at 3 and 4 become a door, with its door entry; the wall's fittings set clear of
                   the doorway
"""
import json, os

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
R = os.path.join(ROOT, "data", "iso_rooms", "%s.json")
AT = [10, -2]
DOOR_X = 3  # the corridor's metre the door starts at


def load(n):
    return json.load(open(R % n))


def save(n, d):
    tmp = (R % n) + ".tmp"
    json.dump(d, open(tmp, "w"), indent=1)
    os.replace(tmp, R % n)


base = load("base")
base["rooms"] = [e for e in base["rooms"] if e["room"] != "heroes"]
i = [e["room"] for e in base["rooms"]].index("hangar_way")
base["rooms"].insert(i, {"room": "heroes", "at": AT, "rim_skip": {"s": list(range(0, 8)), "e": list(range(2, 11))}})
for e in base["rooms"]:
    if e["room"] == "hangar":  # (hangar z -2..12, the hall's west wall along its east edge for z -2..9: metres 0..10)
        e["rim_skip"]["e"] = sorted(set(e["rim_skip"]["e"]) | set(range(0, 11)))
save("base", base)

hw = load("hangar_way")
pieces = []
for p in hw["pieces"]:
    at = p["at"]
    north = int(round(float(p.get("yaw", 0)))) == 0 and float(at[1]) == 0.0 and p["p"].startswith(("wall_1", "door_2"))
    if north and DOOR_X <= float(at[0]) < DOOR_X + 2:
        continue
    pieces.append(p)
pieces.append({"p": "door_2" + hw.get("kit", "_cool"), "at": [DOOR_X, 0], "yaw": 0})
hw["pieces"] = pieces
hw["doors"] = [d for d in hw.get("doors", []) if not (int(d.get("yaw", 0)) == 0 and d["at"] == [DOOR_X, 0])]
hw["doors"].append({"at": [DOOR_X, 0], "yaw": 0, "centre": [DOOR_X + 1.0, 0.0], "locked": False})
# the north wall's fittings, clear of the doorway (3..5): west of it a lamp, the hazard band and the extinguisher; east
# of it the other lamp (the pipes and the bin stay where they were)
moved = []
lamps = [d for d in hw.get("decals", []) if d.get("on") == "north" and d["tex"] == "lamp"]
for d, x in zip(sorted(lamps, key=lambda d: d["at"][0]), (1.6, 6.0)):
    d["at"][0] = x
for d in hw.get("decals", []):
    if d.get("on") == "north" and d["tex"] == "hazard_band":
        d["at"][0] = 1.3
        moved.append(d["tex"])
for p in hw.get("props", []):
    if p["p"] == "extinguisher":
        p["at"] = [2.55, 0.3]
        moved.append(p["p"])
save("hangar_way", hw)
print("hall joined at", AT, "; corridor door at", DOOR_X, "; moved", moved)
