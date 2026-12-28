"""The game's current lobby rooms as one layout-editor design for the full-3D lobby (the Developer 2026-10-23:
"recreate the whole current lobby as full 3d: the main lobby area, the briefing room, hangar, Kurenai's office";
"I want to add more rooms and relayout everything").

usage: python tools/lobby_editor/hub_rooms_to_design.py      -> docs/lobby_designs/lobby3d/<room>.json

  lobby     the squared hub lobby (docs/lobby_designs/hub_square/lobby.json: square walls, the TV-corner fix)
  briefing, hangar, office   the hub variant's rooms (assets/lounge/hub/<room>.json) in the editor's format: each
            door gets its wall side, centre, width and line (from its walk-through direction and doorway); props
            get a kind, a facing (away from the wall they stand against) and a height; the hub pictures' art-bound
            keys go. The editor (LobbyEditor.bat, layout "lobby3d") can then relayout them, and the 3D build
            (tools/blender/lobby3d_room.py) rebuilds from them.
"""
import json, os

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
OUT = os.path.join(ROOT, "docs", "lobby_designs", "lobby3d")
FACE_H = 200
ART_KEYS = ["tex", "tex_undressed", "walk_mask", "fronts", "sprites", "source", "variant", "image", "art_floor", "walk_poly", "plan_issues"]
HEIGHT = {"PODIUM": 110, "pillar": 200, "TSF": 420, "crates": 60, "stair post": 90, "workbench": 45, "TSF TERMINAL": 75,
          "bookcase": 190, "cabinets": 110, "flag": 200, "chair": 45, "DESK": 40, "her chair": 60, "map table": 45,
          "coffee table": 25, "sofa": 40, "plant": 60, "dead floor": 0}
KIND = {"PODIUM": "use", "TSF TERMINAL": "use", "DESK": "use", "TSF": "furn"}


def segments(floor):
    xs = sorted({v for r in floor for v in (r[0], r[0] + r[2])})
    ys = sorted({v for r in floor for v in (r[1], r[1] + r[3])})
    inside = lambda px, py: any(r[0] <= px <= r[0] + r[2] and r[1] <= py <= r[1] + r[3] for r in floor)
    fill = lambda i, j: 0 <= i < len(xs) - 1 and 0 <= j < len(ys) - 1 and inside((xs[i] + xs[i + 1]) / 2, (ys[j] + ys[j + 1]) / 2)
    segs = []
    for j in range(len(ys) - 1):
        for i in range(len(xs) - 1):
            if not fill(i, j):
                continue
            x0, x1, y0, y1 = xs[i], xs[i + 1], ys[j], ys[j + 1]
            if not fill(i, j - 1): segs.append(("N", y0, x0, x1))
            if not fill(i + 1, j): segs.append(("E", x1, y0, y1))
            if not fill(i, j + 1): segs.append(("S", y1, x0, x1))
            if not fill(i - 1, j): segs.append(("W", x0, y0, y1))
    return segs


def contacts(r, segs, tol=14):
    out = set()
    for side, line, a, b in segs:
        if side in "NS":
            if r[0] + r[2] > a + 2 and r[0] < b - 2:
                if side == "N" and abs(r[1] - line) <= tol: out.add("N")
                if side == "S" and abs(r[1] + r[3] - line) <= tol: out.add("S")
        elif r[1] + r[3] > a + 2 and r[1] < b - 2:
            if side == "W" and abs(r[0] - line) <= tol: out.add("W")
            if side == "E" and abs(r[0] + r[2] - line) <= tol: out.add("E")
    return out


AWAY = {"N": "S", "S": "N", "W": "E", "E": "W"}


def convert(room):
    d = json.load(open(os.path.join(ROOT, "assets", "lounge", "hub", room + ".json"), encoding="utf-8"))
    segs = segments(d["floor"])
    doors = []
    for dr in d["doors"]:
        v, r, g = dr["dir"], dr.get("face") or dr["gate"], dr["gate"]
        side = "N" if v[1] < 0 else "S" if v[1] > 0 else "W" if v[0] < 0 else "E"
        h = side in "NS"
        c = round(r[0] + r[2] / 2 if h else r[1] + r[3] / 2, 1)
        w = round((r[2] if h else r[3]) if dr.get("face") else (g[2] if h else g[3]) + 20)
        at = (g[0] + g[2] / 2, g[1] + g[3] / 2)
        cand = [s for s in segs if s[0] == side]
        best = min(cand, key=lambda s: abs((at[1] if h else at[0]) - s[1]) + (0 if s[2] <= (at[0] if h else at[1]) <= s[3] else 1000))
        o = {"id": dr["id"], "label": dr["label"], "leads": dr.get("leads", dr["label"].title()), "side": side, "c": c, "w": w,
             "line": best[1], "heavy": dr["id"] in ("hangar", "lounge") and room == "hangar"}
        for k in ("to", "to_door", "locked"):
            if k in dr:
                o[k] = dr[k]
        doors.append(o)
    props = []
    for p in d["props"]:
        if p.get("coll") is None and p["label"] in ("dead floor",):
            continue
        r = [float(v) for v in p["rect"]]
        c = contacts(r, segs)
        facing = next((AWAY[w] for w in ("N", "W", "E", "S") if w in c and AWAY[w] not in c), "S")
        props.append({"label": p["label"], "kind": p.get("kind") or KIND.get(p["label"], "furn"), "rect": r, "facing": facing,
                      "height": HEIGHT.get(p["label"], 40)})
    for k in ART_KEYS:
        d.pop(k, None)
    d["doors"], d["props"], d["face_h"] = doors, props, FACE_H
    d["name"] = d.get("name", room.upper())
    d["plan"] = "lobby3d"
    d.setdefault("decor", []); d.setdefault("zones", []); d.setdefault("signs", []); d.setdefault("lamps", [])
    return d


# The three rooms' furniture laid out cleanly (the hub pictures' perspective put the props' rects through the walls),
# mirroring each room's hub art. (The Developer 2026-10-23: "you can redo things from scratch if it's easier".)
def P_(label, rect, facing="S", height=40, kind="furn"):
    return {"label": label, "kind": kind, "rect": rect, "facing": facing, "height": height}


OVERRIDES = {
    "briefing": {
        "props": [P_("PODIUM", [1040, 430, 110, 70], "S", 110, "use"), P_("flag", [330, 405, 50, 40], "S", 180),
                  P_("flag", [1180, 405, 50, 40], "S", 180), P_("plant", [310, 780, 56, 56], "S", 70), P_("plant", [1184, 780, 56, 56], "S", 70)],
        "decor": [{"label": "projector screen", "rect": [470, 375, 540, 20], "line": 395}],
        "zones": [{"rect": [470, 500, 600, 260], "label": "SEATING"}],
        "uses": [{"label": "PODIUM", "at": [1095, 540], "kind": "use"}],
    },
    "hangar": {
        "face_h": 480,
        "props": [P_("TSF", [700, 380, 140, 190], "S", 420), P_("gantry", [626, 380, 58, 190], "S", 300), P_("gantry", [856, 380, 58, 190], "S", 300),
                  P_("crates", [260, 580, 170, 70], "S", 60), P_("crates", [1110, 580, 170, 70], "S", 60), P_("crates", [260, 860, 130, 70], "N", 55),
                  P_("crates", [1150, 860, 130, 70], "N", 55), P_("workbench", [930, 880, 200, 60], "N", 45),
                  P_("TSF TERMINAL", [905, 620, 100, 57], "S", 45, "use"), P_("stair post", [636, 905, 24, 24], "S", 80),
                  P_("stair post", [884, 905, 24, 24], "S", 80), P_("plant", [430, 880, 48, 48], "S", 60), P_("plant", [1080, 600, 48, 48], "S", 60)],
        "zones": [{"rect": [630, 600, 280, 180], "label": "BAY APRON"}],
        "uses": [{"label": "TSF TERMINAL", "at": [955, 720], "kind": "use"}],
    },
    "office": {
        "props": [P_("DESK", [580, 350, 330, 100], "S", 95, "use"), P_("her chair", [720, 296, 50, 48], "S", 60),
                  P_("chair", [640, 470, 34, 34], "N", 45), P_("chair", [830, 470, 34, 34], "N", 45),
                  P_("flag", [500, 290, 50, 40], "S", 180), P_("flag", [960, 290, 50, 40], "S", 180),
                  P_("bookcase", [245, 300, 60, 200], "E", 190), P_("cabinets", [245, 520, 60, 200], "E", 110),
                  P_("map table", [1240, 320, 110, 230], "W", 45), P_("coffee table", [1050, 620, 60, 120], "S", 25),
                  P_("sofa", [1135, 600, 90, 170], "W", 40), P_("plant", [1296, 300, 50, 50], "S", 60)],
        "decor": [{"label": "window strip", "rect": [560, 260, 360, 20], "line": 280}, {"label": "rug", "rect": [560, 530, 380, 200]}],
        "zones": [],
        "uses": [{"label": "DESK", "at": [745, 480], "kind": "use"}],
    },
}


def main():
    os.makedirs(OUT, exist_ok=True)
    lob = json.load(open(os.path.join(ROOT, "docs", "lobby_designs", "hub_square", "lobby.json"), encoding="utf-8"))
    lob["plan"] = "lobby3d"
    for dr in lob["doors"]:
        if dr["id"] == "offices":
            dr["to"], dr["to_door"] = "office", "offices"
    for pr in lob["props"]:
        if pr["label"] == "PEEPMASTER":
            pr["facing"] = "S"  # (in its niche it touches the east wall: it still faces the room)
    lob["zones"] = [{"rect": [620, 365, 293, 295], "label": "MESS TABLE"}, {"rect": [150, 485, 320, 210], "label": "TV CORNER"},
                    {"rect": [1060, 570, 270, 170], "label": "POOL"}]  # (the hub's painted lanes)
    json.dump(lob, open(os.path.join(OUT, "lobby.json"), "w", encoding="utf-8", newline="\n"), indent=1)
    for room in ("briefing", "hangar", "office"):
        d = convert(room)
        d.update(OVERRIDES.get(room, {}))
        if room == "office":  # (the offices corridor isn't built: the office's door leads straight back to the lobby)
            for dr in d["doors"]:
                dr["to"], dr["to_door"] = "lounge", "offices"
        json.dump(d, open(os.path.join(OUT, room + ".json"), "w", encoding="utf-8", newline="\n"), indent=1)
        print(room, "floor", d["floor"], "doors", [(x["id"], x["side"], x["c"], x["w"], x["line"]) for x in d["doors"]], "props", len(d["props"]))


if __name__ == "__main__":
    main()
