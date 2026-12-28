"""THE ROOMS' LAYOUTS MOVED ONTO THE AUTHORED PROPS (the Developer 2026-11-30; docs/lobby_audit/AUDIT.md). Most props
swap by name alone (IsoRoom.prop_path takes ap_<prop>.glb where there is one); this script makes the layout changes a
name can't: run after tools/blender/authored_props.py, again any time (no change the second time).

  python tools/iso/authored_swap.py

  * the wall pipes: every "pipes" / "pipes_tall" decal (a flat sticker) becomes the modelled prop on that wall:
    pipes_tall -> "pipes" floor to ceiling (the hangar's 8.4 m walls: "pipes_tall"), pipes -> "pipes_run" at its height;
  * the washroom's showers: the three flat partition slabs' props are the new "shower" stall (same places);
  * props stood square to their room: the forklift, crate stacks and sim pods the audit found a few degrees round;
  * the washroom's soak tub taken out (the Developer 2026-11-30: "lose the onsen for now"): its model stays in
    assets/iso/props, the pilots' "soak" errand (IsoLife) is only offered while a tub stands, so it lapses with it;
  * the rec room's arcade machine taken out (the Developer 2026-11-30: "lose the arcade machine from the lounge"):
    likewise its model stays, and the pilots' "arcade" errand lapses without one.
"""
import glob, json, os

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
ROOMS = os.path.join(ROOT, "data", "iso_rooms")
DROP = ("soak_tub", "arcade")
# (a prop the new models put into something: the hangar's terminal stood where the gantry's west tower now does; the
# washroom's stalls ran 8 cm past the room's east edge)
MOVE = {("hangar", "hangar_terminal"): ([5.2, 4.6], 90), ("washroom", "toilets"): ([7.2, 1.07], 0),
        ("washroom", "plant"): ([8.5, 5.66], None)}
# (the hangar's props were stood square here; the Developer 2026-11-30, "before is better in most cases": as they were turned)
SQUARE = {}


def wall_prop(room, on, a, name, h=None):
    """A wall piece on `on` at `a` metres along it (its face 1 cm off the wall's)."""
    w = room["size"][0]
    e = {"north": {"p": name, "at": [a, 0.01], "yaw": 0}, "west": {"p": name, "at": [0.01, a], "yaw": 90},
         "east": {"p": name, "at": [w - 0.01, a], "yaw": -90, "seated": True}}[on]
    if h is not None:
        e["y"] = h
    return e


n_rooms = 0
for f in sorted(glob.glob(os.path.join(ROOMS, "*.json"))):
    d = json.load(open(f))
    if "pieces" not in d:
        continue
    before = json.dumps(d, sort_keys=True)
    tall = any("hangar" in p["p"] or "tall" in p["p"] for p in d["pieces"] if p["p"].startswith("wall"))
    keep = []
    for q in d.get("decals", []):
        if q["tex"] == "pipes_tall" and q["on"] in ("north", "west", "east"):
            d.setdefault("props", []).append(wall_prop(d, q["on"], q["at"][0], "pipes_tall" if tall else "pipes"))
        elif q["tex"] == "pipes" and q["on"] in ("north", "west", "east"):
            d.setdefault("props", []).append(wall_prop(d, q["on"], q["at"][0], "pipes_run", q["at"][1]))
        else:
            keep.append(q)
    d["decals"] = keep
    d["props"] = [p for p in d.get("props", []) if p["p"] not in DROP]
    for p in d.get("props", []):
        mv = MOVE.get((d.get("name"), p["p"]))
        if mv:
            p["at"] = list(mv[0])
            if mv[1] is not None:
                p["yaw"] = mv[1]
            continue
        step = SQUARE.get(p["p"])
        if step:
            p["yaw"] = int(round(float(p.get("yaw", 0)) / step)) * step
    if json.dumps(d, sort_keys=True) != before:
        tmp = f + ".tmp"
        json.dump(d, open(tmp, "w"), indent=1)
        os.replace(tmp, f)
        n_rooms += 1
        print("updated", os.path.basename(f))
print(n_rooms, "rooms updated")
