#!/usr/bin/env python3
"""The lobby build's single source of truth, exported for the game and the art (phase 2 of the lobby redesign).

    python tools/lobby_export.py          # writes assets/lounge/h3c/<room>.json for every room, prints a summary

Every room's layout comes from the plan data in tools/lobby_redesign.py:
  * lobby     option_h3c_fix(): H3c (the Developer's "Go", 2026-10-16) item for item, plus the two build fixes (the jukebox spot, a plant);
  * quarters  room_quarters(), showers room_showers(), hangar room_hangar() (the phase 2 room plans);
  * briefing, office, hall, bedroom: their layouts are kept (as lounge.gd had them: walk rects, collision, seats,
    doors), transcribed here into the same plan model so their new art is placed from the same data.

The game (scripts/lobby_layout.gd) builds its MAPS from these files; the art composer (tools/lobby_art.py) places
every prop from them; the walk test (scripts/lobby_walk_test.gd) checks the one against the other. Collision is the
art footprint inset 6 px (COLL_INSET; pieces thinner than 30 px: 2 px), exactly as the plans' checks measured.

Units are game world px. Facing angles as the game stores them: the vector (-sin a, -cos a); 0 = north (up),
PI = south (towards the camera), -PI/2 = east, PI/2 = west.
"""
import json, math, os, sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import lobby_redesign as LR  # noqa: E402
from lobby_redesign import Plan, S_, N_, E_, W_, fvec, COLL_INSET  # noqa: E402
FACE_H = 110  # a north wall's face (tools/lobby_art.py draws it; a room may stand a taller one: face_h)

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets", "lounge", "h3c")

# where each door leads in the game: plan door id -> (area, the door you come out of there)
LEADS = {
    "lobby": {"briefing": ("briefing", "lounge"), "quarters": ("quarters", "lounge"), "office": ("office", "lounge"),
              "hall": ("hall", "lounge"), "hangar": ("hangar", "lounge"), "entrance": (None, None)},
    "quarters": dict({"lounge": ("lounge", "quarters"), "showers": ("showers", "quarters")},
                     **{"r%d" % i: ("bedroom", "door") for i in range(1, 9)}),
    "showers": {"quarters": ("quarters", "showers")},
    "hangar": {"lounge": ("lounge", "hangar")},
    "briefing": {"lounge": ("lounge", "briefing")},
    "office": {"lounge": ("lounge", "office")},
    "hall": {"lounge": ("lounge", "hall")},
    "bedroom": {"door": ("quarters", "")},
}
# the heavy doors (the lobby's HANGAR blast door, and the hangar's side of it)
HEAVY = {("lobby", "hangar"), ("hangar", "lounge")}


def coll_of(r):
    i = COLL_INSET if min(r[2], r[3]) > 30 else 2
    return [r[0] + i, r[1] + i, r[2] - 2 * i, r[3] - 2 * i]


# ---------------------------------------------------------------- the kept rooms, in the plan model
def kept_briefing():
    """The briefing room as lounge.gd has it (layout kept): 8 chairs in two rows facing the projector wall (north),
    the podium east, two pillars by the rim; its door back to the lobby in the south rim."""
    p = Plan("BRIEFING", "THE BRIEFING ROOM", "layout kept")
    p.floor = [(300, 395, 950, 455)]
    p.wall = LR.rect_walls(p.floor)
    p.south_cut = 850
    p.door("lounge", "LOBBY", "the lobby", "S", 765, 110, line=850)
    p.blocks += [((1069, 314, 137, 152), "PODIUM", "furn"), ((264, 694, 92, 162), "pillar", "furn"), ((1184, 694, 92, 162), "pillar", "furn")]
    for (x, y) in [(540, 560), (685, 560), (850, 560), (995, 560), (545, 690), (685, 690), (850, 690), (990, 690)]:
        p.seats.append((x, y, N_, "brief"))
    p.decor.append(((470, 98, 600, 240), "projector screen"))  # (round the projector's picture: Projector.area 486,112 566x212)
    p.spawns = [(765, 800)]
    p.lamps += [(330, 395), (1220, 395)]
    p.plants += [(330, 820), (1220, 820)]
    p.gates = {"lounge": [720, 845, 90, 105]}
    p.face_h = 300  # (a tall wall: the projector's screen, Projector.area 486,112 566x212, is on it)
    p.decor.append(((360, 250, 70, 150), "flag"))
    return p


def kept_office():
    p = Plan("OFFICE", "THE C.O.'S OFFICE", "layout kept")
    p.floor = [(240, 280, 1120, 520)]
    p.wall = LR.rect_walls(p.floor)
    p.south_cut = 800
    p.door("lounge", "LOBBY", "the lobby", "S", 736, 108, line=800)
    blocks = [(200, 200, 105, 290, "bookcase"), (175, 390, 70, 410, "cabinets"), (315, 140, 70, 150, "flag"), (1150, 195, 60, 100, "plant"),
              (445, 290, 60, 60, "chair"), (960, 290, 60, 60, "chair"), (555, 310, 362, 190, "DESK"), (700, 220, 105, 90, "her chair"),
              (1210, 310, 150, 340, "map table"), (1000, 618, 75, 155, "coffee table"), (1125, 580, 115, 225, "sofa"), (1240, 650, 120, 155, "dead floor")]
    for (x, y, w, h, l) in blocks:  # the art footprint is the kept collision grown back by the inset
        i = COLL_INSET if min(w, h) + 2 * COLL_INSET > 30 else 2
        p.blocks.append(((x - i, y - i, w + 2 * i, h + 2 * i), l, "furn"))
    p.seats += [(1158, 670, W_, "sofa"), (1158, 740, W_, "sofa")]
    p.spawns = [(736, 760)]
    p.gates = {"lounge": [692, 770, 88, 110]}
    p.face_h = 160
    p.art_floor = [(170, 280, 1190, 520)]  # (the cabinets and the bookcase stand off the walk area, against the west wall)
    p.decor.append(((540, 540, 390, 190), "rug"))
    p.decor.append(((470, 120, 560, 90), "window strip"))
    return p


def kept_hall():
    p = Plan("HALL", "THE HALL OF HEROES", "layout kept")
    p.floor = [(200, 525, 1140, 250)]
    p.wall = LR.rect_walls(p.floor)
    p.south_cut = 775
    p.door("lounge", "LOBBY", "the lobby", "S", 772, 150, line=775)
    p.blocks.append(((609, 559, 322, 82), "BENCH", "furn"))
    p.seats += [(700, 613, N_, "bench"), (770, 613, N_, "bench"), (840, 613, N_, "bench")]
    p.uses.append((770, 540, "WALL OF NAMES", "use"))
    p.spawns = [(772, 740)]
    p.gates = {"lounge": [705, 770, 135, 140]}
    p.face_h = 380  # (the wall of names: HallWall's plaques from y 171)
    p.decor += [((214, 190, 90, 190), "banner navy"), ((1236, 190, 90, 190), "banner red"), ((400, 420, 740, 90), "memorial shelf")]
    p.signs.append((620, 128, 300, 30, "HALL OF HEROES", "#f2e6c4", "plate"))  # (the wall's title, over the names)
    return p


def kept_bedroom():
    """The bedroom (layout kept; it used to be drawn at 0.6 scale, the coordinates below are its world px)."""
    p = Plan("BEDROOM", "A BEDROOM", "layout kept")
    p.floor = [(360, 240, 273, 216)]
    p.wall = LR.rect_walls(p.floor)
    p.south_cut = 456
    p.door("door", "QUARTERS", "the quarters", "S", 459, 58, line=456)
    p.blocks += [((423, 237, 150, 114), "DESK", "furn"), ((570, 162, 69, 183), "LOCKER", "furn")]  # (the writing desk and chair; the locker)
    p.uses.append((498, 360, "DESK", "use"))
    p.spawns = [(459, 430)]
    p.gates = {"door": [430, 452, 58, 98]}
    p.face_h = 130
    p.art_floor = [(290, 240, 343, 216)]  # (the bed stands west of the walk area)
    p.decor += [((294, 244, 64, 160), "bed"), ((486, 152, 90, 72), "pinboard"), ((390, 165, 90, 45), "shelf")]
    return p


# ---------------------------------------------------------------- export
def door_geo(p, d, room):
    """The game's door: walk-through direction, the doorway (gate) you cross in, the face (for the art and the
    LoungeDoor), the trigger (the plan's) and its kind: front (north wall, face to the camera), rim (a sliding pair
    in the south rim), side (edge-on in an east / west wall)."""
    line, _ = p.door_line(d)
    c, w, side = d["c"], d["w"], d["side"]
    gates = getattr(p, "gates", {})
    if side == "N":
        kind, dirv = "front", [0, -1]
        face = [c - w / 2, line - 84, w, 84]
        gate = [c - w / 2 + 10, line - 75, w - 20, 100]
    elif side == "S":
        kind, dirv = "rim", [0, 1]
        face = [c - w / 2, line - 4, w, 22]
        gate = [c - w / 2 + 10, line - 25, w - 20, 100]
    else:
        kind = "side"
        out = -1 if side == "W" else 1
        dirv = [out, 0]
        face = [line - 30 if out < 0 else line, c - w / 2 - 6, 30, w + 12]
        gate = [line - 45 if out < 0 else line - 30, c - w / 2 + 8, 75, w - 16]
    if d["id"] in gates:
        gate = list(gates[d["id"]])
    to, to_door = LEADS.get(room, {}).get(d["id"], (None, None))
    o = {"id": d["id"], "label": d["label"], "leads": d["to"], "side": side, "c": c, "w": w, "line": line, "kind": kind,
         "dir": dirv, "face": face, "gate": gate, "trigger": list(p.trigger(d)), "heavy": (room, d["id"]) in HEAVY}
    if to is not None:
        o["to"], o["to_door"] = to, to_door
    if d["id"].startswith("r") and d["id"][1:].isdigit() and room == "quarters":
        o["room"] = int(d["id"][1:])
    return o


def approach(g, x, y, a):
    """Where a pilot walks to sit at (x, y): in front of the seat if a pilot fits there, else behind, else beside."""
    fx, fy = fvec(a)
    for (dx, dy) in [(fx * 40, fy * 40), (fx * 52, fy * 52), (-fx * 46, -fy * 46), (fy * 46, -fx * 46), (-fy * 46, fx * 46),
                     (fx * 40 + fy * 46, fy * 40 - fx * 46), (fx * 40 - fy * 46, fy * 40 + fx * 46), (fx * 70, fy * 70), (-fx * 70, -fy * 70)]:
        cx, cy = g.cxy(x + dx, y + dy)
        if 0 <= cy < g.ny and 0 <= cx < g.nx and g.free[cy, cx]:
            return [round(x + dx, 1), round(y + dy, 1)]
    return [x + fx * 40, y + fy * 40]


def art_floor(p):
    return getattr(p, "art_floor", None) or p.floor


def image_rect(p):
    fl = art_floor(p)
    x0, y0 = min(r[0] for r in fl), min(r[1] for r in fl)
    x1, y1 = max(r[0] + r[2] for r in fl), max(r[1] + r[3] for r in fl)
    top = getattr(p, "face_h", FACE_H) + 40
    return [int(x0 - 80), int(y0 - top), int(x1 - x0 + 160), int(y1 - y0 + top + 110)]


def export(p, room):
    g = LR.Grid(p)
    props = []
    for (r, label, kind) in p.blocks:
        props.append({"label": label or kind, "kind": kind, "rect": [round(v, 1) for v in r], "coll": [round(v, 1) for v in coll_of(r)]})
    seats = [{"at": [x, y], "face": round(a, 6), "group": grp, "approach": approach(g, x, y, a)} for (x, y, a, grp) in p.seats]
    uses = [{"at": [x, y], "label": label, "kind": kind} for (x, y, label, kind) in p.uses]
    doors = [door_geo(p, d, room) for d in p.doors]
    fx0, fy0, fx1, fy1 = p.floor_bounds()
    out = {
        "room": room, "name": p.name, "plan": p.key,
        "image": image_rect(p),
        "floor": [list(r) for r in p.floor],
        "art_floor": [list(r) for r in art_floor(p)],  # (the floor the art shows: the walk area, or more where furniture stands off it)
        "face_h": getattr(p, "face_h", FACE_H),  # (how tall the north walls' faces stand)
        "walk_poly": p.walk_polys[0] if p.walk_polys else [],
        "south_rim": fy1,
        "props": props,
        "decor": [{"label": l, "rect": list(r)} for (r, l) in p.decor],
        "seats": seats,
        "stands": [{"at": [x, y], "kind": k} for (x, y, k) in p.stands],
        "uses": uses,
        "doors": doors,
        "signs": [{"rect": [x, y, w, h], "text": t, "colour": c, "kind": k} for (x, y, w, h, t, c, k) in p.signs],
        "zones": [{"rect": list(z[0]), "label": z[1]} for z in p.zones],
        "floor_marks": [{"at": [x, y], "dir": dr, "text": t} for (x, y, dr, t) in p.floor_marks],
        "plants": [list(v) for v in p.plants],
        "lamps": [list(v) for v in p.lamps],
        "spawns": [list(v) for v in p.spawns],
        "keep_clear": [{"rect": list(r), "label": l} for (r, l) in p.keep_clear],
        "tv_at": list(p.tv_at) if p.tv_at else None,
    }
    # Plan issues: anything the plan puts where a pilot can't stand (built as drawn, reported, never used in play)
    issues = []
    colls = [coll_of(b[0]) for b in p.blocks]
    for i, (x, y, k) in enumerate(p.stands):
        for c in colls:
            if c[0] - 14 < x < c[0] + c[2] + 14 and c[1] - 14 < y < c[1] + c[3] + 14:
                issues.append({"key": "stand:%d" % i, "what": "standing spot %d (%s) at (%d, %d) is on furniture (collision %s)" % (i, k, x, y, [round(v) for v in c])})
                break
    for i, (x, y) in enumerate(p.plants):  # a plant (painted, no collision) standing in a doorway's approach
        for d in p.doors:
            t = p.trigger(d)
            if t[0] < x < t[0] + t[2] and t[1] - 40 < y < t[1] + t[3] + 20:
                issues.append({"key": "plant:%d" % i, "what": "plant %d at (%d, %d) stands in the %s exit's approach (its trigger %s): drawn as planned, walked through" % (i, x, y, d["label"], [round(v) for v in t])})
    out["plan_issues"] = issues
    for it in issues: print("  PLAN ISSUE %s: %s" % (room, it["what"]))
    if room == "lobby":  # the plan's measured routes (pathfound round the collision, string-pulled): Kurenai's walk, the wing's
        LR.metrics(p)
        out["routes"] = {k: [[round(float(x), 1), round(float(y), 1)] for (x, y) in pts] for k, (L_, pts) in p.routes.items()}
    return out


ROOMS = [("lobby", LR.option_h3c_fix), ("quarters", LR.room_quarters), ("showers", LR.room_showers), ("hangar", LR.room_hangar),
         ("briefing", kept_briefing), ("office", kept_office), ("hall", kept_hall), ("bedroom", kept_bedroom)]


def main():
    os.makedirs(OUT, exist_ok=True)
    for room, fn in ROOMS:
        p = fn()
        data = export(p, room)
        with open(os.path.join(OUT, room + ".json"), "w", encoding="utf-8") as f:
            json.dump(data, f, indent=1)
        print("%-9s props %2d seats %2d stands %2d uses %2d doors %d  image %s" % (room, len(data["props"]), len(data["seats"]),
              len(data["stands"]), len(data["uses"]), len(data["doors"]), data["image"]))


if __name__ == "__main__":
    main()
