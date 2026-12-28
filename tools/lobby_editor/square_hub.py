"""The original hub lobby, squared up (the Developer 2026-10-20: "use the original hub layout as the base and square it up").

usage: python tools/lobby_editor/square_hub.py      -> docs/lobby_designs/hub_square/lobby.json (+ prints the change list)

The hub's layout is kept; only what its sloping-wall art forced is changed, each change listed:
  - the floor: the PEEPMASTER niche put on the main room's wall line (182 -> 190) and joined straight to the main room
    (x 1226 -> 1220), so the 14 px fitting sliver [1214, 232, 14, 86] that bridged them goes;
  - walls: 200 px north faces (about twice the chibi, after World of Anterra);
  - doors: rebuilt as square-wall doors (BRIEFING a north front door; QUARTERS / OFFICES side doors; HALL OF HEROES and
    HANGAR south-rim exits) at the same centres and widths; the old art's open-door overlays dropped;
  - props: footprints that the perspective art drew poking up past the north wall line start at the wall line, keeping
    their ground contact (bottom edge); the part above becomes their upright height, so they rise as high as before.
    Footprints poking through a side wall are moved inside it. Plants get a 44 px pot footprint at their old ground
    contact, the rest is height. The floor insignia (no collision) becomes floor decor. Kinds and facings are set;
    collision becomes the export's usual inset footprint;
  - the art-bound keys (the hub picture, its 3D walk mask, its overlay pieces) are dropped: the art is redrawn later.
Seats, standing spots, E points, spawns, routes and the MESS TABLE stay as they are.
Open it in the editor (LobbyEditor.bat, layout "hub_square") and Save once: that derives the doors' geometry, the seats'
approach points, the walk outline and the picture rect.
"""
import json, os

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
SRC = os.path.join(ROOT, "assets", "lounge", "hub", "lobby.json")
OUT = os.path.join(ROOT, "docs", "lobby_designs", "hub_square", "lobby.json")
FACE_H = 200  # (2026-10-20: about twice the ~100 px chibi; World of Anterra's ratio is ~2.5x, our chibis are bigger)
KIND = {"BOARD": "use", "WATCH": "use", "ARCHIVE": "use", "PEEPMASTER": "use", "JUKEBOX": "use", "TV": "tv", "POOL": "pool"}
HEIGHT = {"BOARD": 80, "WATCH": 70, "ARCHIVE": 90, "PEEPMASTER": 90, "JUKEBOX": 80, "TV": 60, "POOL": 30, "MESS TABLE": 30,
          "sofa": 34, "coffee table": 18, "armchair": 34}
ART_KEYS = ["tex", "tex_undressed", "walk_mask", "fronts", "sprites", "source", "variant"]

changes = []


def log(s):
    changes.append(s)


def tv_corner(d):
    """The Developer 2026-10-20: keep the HALL OF HEROES exit where it is; rearrange the TV corner (sofa, coffee table,
    armchair) so it's clear, every seat facing the TV. A little cinema facing the TV on the west wall: the coffee table
    in front of it, the two-seat armchair as the front row, the sofa as the back row, everything side-on facing west and
    standing north of y 680 (the exit's sight / approach zone). Seat numbers are kept (roster_seats, zero_seats and
    seat_groups use them)."""
    W = 1.570796  # a seat facing west (fvec = (-1, 0)), at the TV
    layout = {  # label: (footprint, facing, height)
        "coffee table": ([190, 550, 40, 100], "S", 18),
        "armchair": ([260, 540, 66, 120], "W", 34),
        "sofa": ([360, 505, 85, 170], "W", 34),
    }
    for p in d["props"]:
        if p["label"] in layout:
            r, f, h = layout[p["label"]]
            log("TV corner: %s %s -> %s, faces %s" % (p["label"], [round(v) for v in p["rect"]], r, f))
            p["rect"], p["facing"], p["height"] = r, f, h
    seats = {8: [402, 540], 9: [402, 590], 10: [402, 640], 11: [293, 570], 12: [293, 630]}  # sofa 8-10, armchair (tv) 11-12
    for i, at in seats.items():
        s = d["seats"][i]
        log("TV corner: seat %d (%s) %s -> %s, faces the TV (west)" % (i, s["group"], s["at"], at))
        s["at"], s["face"] = at, W
        s.pop("approach", None)  # (the editor derives it on Save)


def main():
    d = json.load(open(SRC, encoding="utf-8"))
    main_r, arms, niche, sliver = d["floor"]
    assert sliver == [1214, 232, 14, 86], "the hub's floor changed: re-check this script"
    new_niche = [main_r[0] + main_r[2], main_r[1], niche[0] + niche[2] - (main_r[0] + main_r[2]), niche[1] + niche[3] - main_r[1]]
    d["floor"] = [main_r, arms, new_niche]
    log("floor: PEEPMASTER niche %s -> %s (on the main wall line, joined straight); sliver %s removed" % (niche, new_niche, sliver))
    d["face_h"] = FACE_H
    log("walls: north faces %d px" % FACE_H)

    # the wall lines a footprint stands between
    def north_line(x):
        if main_r[0] <= x <= main_r[0] + main_r[2] or new_niche[0] <= x <= new_niche[0] + new_niche[2]:
            return main_r[1]
        return arms[1]

    def side_lines(y):
        if arms[1] <= y <= arms[1] + arms[3]:
            return arms[0], arms[0] + arms[2]
        if new_niche[1] <= y <= new_niche[1] + new_niche[3]:
            return main_r[0], new_niche[0] + new_niche[2]
        return main_r[0], main_r[0] + main_r[2]

    # doors: square-wall doors at the same centres / widths
    new_doors = []
    for dr in d["doors"]:
        v, r, g = dr["dir"], dr.get("face") or dr["gate"], dr["gate"]
        side = "N" if v[1] < 0 else "S" if v[1] > 0 else "W" if v[0] < 0 else "E"
        h = side in "NS"
        c = round(r[0] + r[2] / 2 if h else r[1] + r[3] / 2, 1)
        w = round(r[2] if (dr.get("face") and h) else r[3] if dr.get("face") else (g[2] if h else g[3]) + 20)
        line = {"N": main_r[1], "S": arms[1] + arms[3], "W": arms[0], "E": arms[0] + arms[2]}[side]
        nd = {"id": dr["id"], "label": dr["label"], "leads": dr.get("leads", dr["label"].title()), "side": side, "c": c, "w": w, "line": line,
              "heavy": dr["id"] == "hangar"}
        for k in ("to", "to_door", "locked"):
            if k in dr:
                nd[k] = dr[k]
        new_doors.append(nd)
        log("door %s: %s wall, c %s, w %s, line %s (was kind %s%s)" % (dr["id"], side, c, w, line, dr["kind"], ", open-art overlay dropped" if "open_tex" in dr else ""))
    d["doors"] = new_doors

    props, decor = [], d.get("decor", [])
    for p in d["props"]:
        label, r = p["label"], [float(v) for v in p["rect"]]
        old = list(r)
        if p.get("coll") is None:
            decor.append({"label": label, "rect": r})
            log("prop %s -> floor decor (it had no collision)" % label)
            continue
        bottom = r[1] + r[3]
        height = HEIGHT.get(label, 32)
        if label == "plant":
            top = r[1]
            r = [r[0] + r[2] / 2 - 22, bottom - 44, 44, 44]
            height = max(40, round(r[1] - top))
        wl, el = side_lines(r[1] + r[3] - 1)  # (inside the side walls first, at its ground contact)
        if r[0] < wl:
            r[0] = wl
        if r[0] + r[2] > el:
            r[0] = el - r[2]
        nl = north_line(r[0] + r[2] / 2)
        if r[1] < nl:  # drawn up past the wall: the footprint starts at the wall, the rest is upright height
            height = max(height, round(nl - r[1] + 20))
            r = [r[0], nl, r[2], max(30.0, bottom - nl)]
        q = {"label": label, "kind": KIND.get(label, p.get("kind", "furn")), "rect": [round(v, 1) for v in r], "height": height}
        q["coll"] = None  # (filled by the editor: the usual inset footprint)
        props.append(q)
        if [round(v, 1) for v in old] != q["rect"]:
            log("prop %s: %s -> %s, height %d" % (label, [round(v) for v in old], [round(v) for v in q["rect"]], height))
    for q in props:
        del q["coll"]
    d["props"], d["decor"] = props, decor
    dropped = [k for k in ART_KEYS if k in d]
    for k in dropped:
        del d[k]
    log("art-bound keys dropped: %s" % ", ".join(dropped))
    for k in ("walk_poly", "image", "art_floor", "plan_issues"):
        d.pop(k, None)
    tv_corner(d)
    d["name"] = "THE HUB, SQUARED"
    d["plan"] = "hub-square"
    d["editor_underlay"] = "res://assets/lounge/hub.png"
    d["editor_note"] = "draft from tools/lobby_editor/square_hub.py: open in the editor and Save to derive door / seat geometry"
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    json.dump(d, open(OUT, "w", encoding="utf-8", newline="\n"), indent=1)
    print("\n".join(changes))
    print("->", os.path.relpath(OUT, ROOT))


if __name__ == "__main__":
    main()
