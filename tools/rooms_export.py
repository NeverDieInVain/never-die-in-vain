"""THE ROOMS: the lounge's layout files for the Developer's base layout in the new 3D rooms (2026-10-25: "Wire the new 3D
rooms into the game's lounge, with the doors as loading-screen transitions per my layout"; the layout:
docs/story/base_layout.md). One area at a time is drawn (LoungeRooms3D); the lounge keeps all its logic in 2D on these
files (LobbyLayout variant "rooms": --lobby=rooms, or [display] lobby = "rooms").

Every room here is given in its own Godot metres (x east, z south, the floor x in -W/2..W/2, z in -D/2..D/2, as
scripts/room3d.gd and the Blender builds have them) and written out in the lounge's world px: 1 px = 1 cm from the floor's
north-west corner (px = (x + W/2) * 100, py = (z + D/2) * 100). Each file also carries "r3d": what LoungeRooms3D draws.

  python tools/rooms_export.py      -> assets/lounge/rooms/<file>.json
"""
import json, math, os

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
OUT = os.path.join(ROOT, "assets", "lounge", "rooms")
PI = math.pi


class Room:
    def __init__(s, area, file, name, glb, W, D, H, cam, target, light="day"):
        s.area, s.file, s.name, s.W, s.D = area, file, name, W, D
        s.d = {"room": file, "name": name, "plan": "rooms", "floor": [[0.0, 0.0, W * 100.0, D * 100.0]], "props": [], "seats": [],
               "stands": [], "uses": [], "doors": [], "spawns": [], "points": {}, "image": [-100.0, -400.0, W * 100.0 + 200.0, D * 100.0 + 600.0],
               "tex": "res://assets/lounge/base/blank.png"}
        s.r3d = {"glb": glb, "W": W, "D": D, "H": H, "cam": cam, "target": list(target), "light": light, "sconces": [], "lights": [],
                 "leaves": {}, "spots": []}
        s.d["r3d"] = s.r3d

    def p(s, x, z):
        return [round((x + s.W / 2) * 100.0, 1), round((z + s.D / 2) * 100.0, 1)]

    def rect(s, x0, x1, z0, z1):
        a, b = s.p(x0, z0), s.p(x1, z1)
        return [a[0], a[1], round(b[0] - a[0], 1), round(b[1] - a[1], 1)]

    def block(s, x0, x1, z0, z1, label="prop"):
        s.d["props"].append({"label": label, "rect": s.rect(x0, x1, z0, z1), "coll": s.rect(x0, x1, z0, z1)})

    def prop(s, x0, x1, z0, z1, label, coll=True):
        r = s.rect(x0, x1, z0, z1)
        s.d["props"].append({"label": label, "rect": r, "coll": r if coll else None})

    def seat(s, x, z, face, group, h):
        s.d["seats"].append({"at": s.p(x, z), "face": face, "group": group, "approach": None, "h": h})

    def use(s, x, z, label):
        s.d["uses"].append({"at": s.p(x, z), "label": label, "kind": "use"})

    def door(s, did, label, side, c, w, to=None, to_door=None, room=None, locked=False, leaves=(), h=2.3):
        """side N/S/W/E; c: the door's centre along its wall (x for N/S, z for W/E); w its width."""
        W, D = s.W, s.D
        if side == "N":
            gate = s.rect(c - w / 2, c + w / 2, -D / 2 - 0.9, -D / 2 + 0.3); dr = [0, -1]
        elif side == "S":
            gate = s.rect(c - w / 2, c + w / 2, D / 2 - 0.3, D / 2 + 0.9); dr = [0, 1]
        elif side == "W":
            gate = s.rect(-W / 2 - 0.9, -W / 2 + 0.3, c - w / 2, c + w / 2); dr = [-1, 0]
        else:
            gate = s.rect(W / 2 - 0.3, W / 2 + 0.9, c - w / 2, c + w / 2); dr = [1, 0]
        trig = [gate[0] - 40, gate[1] - 40, gate[2] + 80, gate[3] + 80]
        dd = {"id": did, "label": label, "side": side, "kind": "side" if side in "WE" else "front", "dir": dr, "face": None,
              "gate": gate, "trigger": trig, "heavy": False}
        if to:
            dd["to"], dd["to_door"] = to, to_door
        if room is not None:
            dd["room"] = room
        if locked:
            dd["locked"] = True
        s.d["doors"].append(dd)
        if leaves:
            s.r3d["leaves"][did] = [list(l) for l in leaves]  # [node name, axis x|z, slide m]

    def spawn(s, x, z):
        s.d["spawns"].append(s.p(x, z))

    def point(s, key, *xz):
        s.d["points"][key] = s.p(*xz)

    def route(s, key, pts):
        s.d["points"][key] = [s.p(x, z) for (x, z) in pts]

    def lights(s, sconces=(), lights=(), spots=(), sconce_e=2.2):
        s.r3d["sconces"] = [list(v) for v in sconces]
        s.r3d["sconce_e"] = sconce_e
        s.r3d["lights"] = [[list(l[0]), l[1], l[2], l[3]] + ([True] if len(l) > 4 and l[4] else []) for l in lights]
        s.r3d["spots"] = list(spots)

    def write(s):
        os.makedirs(OUT, exist_ok=True)
        with open(os.path.join(OUT, s.file + ".json"), "w", encoding="utf-8") as f:
            json.dump(s.d, f, indent=1, ensure_ascii=False)


ROOMS = []


def add(r):
    ROOMS.append(r)
    return r


# ---------------------------------------------------------------- THE LOBBY (lounge)
r = add(Room("lounge", "lobby", "THE LOBBY", "res://assets/lounge/lobby/lobby.glb", 15.0, 11.0, 3.6, 11.2, (0, 1.4, -0.2)))
r.door("briefing", "BRIEFING", "N", 0.0, 2.0, "briefing", "lounge", leaves=[["door_N_L", "x", -1.0], ["door_N_R", "x", 1.0]])
r.door("hangar", "HANGAR", "S", 0.0, 3.0, "hangar", "lounge")
r.door("quarters", "QUARTERS", "W", -1.1, 1.6, "quarters", "lounge", leaves=[["door_W", "z", 1.6]])
r.door("offices", "OFFICES", "E", -1.1, 1.6, "offices", "lounge", leaves=[["door_E", "z", 1.6]])
for b in [[-1.1, 1.1, -1.7, 0.5], [-0.95, 0.95, -2.4, -1.75], [-0.95, 0.95, 0.55, 1.2], [-1.85, -1.15, -1.5, 0.3], [1.15, 1.85, -1.5, 0.3],
          [-7.2, -6.5, -5.5, -4.3], [-2.25, -1.65, -4.85, -4.25], [1.65, 2.25, -4.85, -4.25], [-5.05, -4.15, 0.6, 2.6],
          [-5.85, -5.25, 1.1, 2.1], [-6.0, -5.1, 2.3, 3.2], [6.15, 7.05, 0.6, 1.5], [-2.1, -1.6, 4.9, 5.4], [1.6, 2.1, 4.9, 5.4],
          [-7.3, -6.7, 3.6, 4.2], [6.75, 7.35, -3.05, -2.45], [-7.3, -6.7, -3.1, -2.5]]:
    r.block(*b)
r.prop(-5.2, -3.8, -4.75, -4.2, "BOARD")
r.prop(2.7, 4.9, -5.5, -4.0, "ARCHIVE")
r.prop(5.4, 6.4, -5.5, -3.9, "PEEPMASTER")
r.prop(-1.1, 1.1, -1.7, 0.5, "BETA-BASH", coll=False)
r.prop(3.35, 5.85, 1.3, 2.7, "POOL")
r.prop(-7.15, -6.1, 1.0, 2.2, "TV")
r.use(-4.5, -3.9, "BOARD"); r.use(-6.85, -3.95, "WATCH"); r.use(3.8, -3.6, "ARCHIVE"); r.use(5.75, -3.4, "PEEPMASTER"); r.use(6.0, 0.6, "JUKEBOX")
for (x, z, f) in [(-0.5, -2.13, PI), (0.5, -2.13, PI), (-0.5, 0.93, 0.0), (0.5, 0.93, 0.0), (-1.58, -1.18, -PI / 2), (-1.58, -0.02, -PI / 2),
                  (1.58, -1.18, PI / 2), (1.58, -0.02, PI / 2)]:
    r.seat(x, z, f, "cards", 0.46)
for z in (1.0, 1.6, 2.2):
    r.seat(-4.6, z, PI / 2, "tv", 0.39)
for (x, z) in [(3.0, 2.0), (6.2, 2.0), (4.0, 1.0), (5.2, 1.0), (4.0, 3.0), (5.2, 3.0)]:
    r.d["stands"].append({"at": r.p(x, z), "kind": "pool"})
r.d["tv_at"] = r.p(-6.6, 1.6)
r.d["keep_clear"] = [{"rect": r.rect(2.9, 7.1, 0.6, 3.5), "label": "POOL: CUE ROOM"}]
r.point("cards", 0.0, -0.6)
r.point("ticker", -4.5, -5.6)
r.route("kurenai", [(6.9, -1.1), (1.2, -1.1), (0.6, -4.6)])
for (x, z) in [(-1.0, 3.0), (0.0, 3.0), (1.0, 3.0), (-1.0, 3.8), (0.0, 3.8), (1.0, 3.8), (-2.0, 3.4), (2.0, 3.4)]:
    r.spawn(x, z)
r.lights(sconces=[(-7.25, 2.2, -4.8), (7.25, 2.2, -4.8), (-1.45, 2.2, -4.8), (1.45, 2.2, -4.8)],
         lights=[((5.7, 1.3, -3.9), "#b3ffbf", 1.4, 3.0), ((3.8, 1.2, -4.3), "#7399ff", 0.8, 2.5), ((-6.2, 1.0, 1.5), "#7399ff", 0.5, 2.0),
                 ((6.2, 1.2, 1.2), "#ffb359", 0.9, 2.5), ((-6.9, 2.0, -1.1), "#ffbf66", 1.6, 3.5), ((6.9, 2.0, -1.1), "#ffbf66", 1.6, 3.5),
                 ((0, 2.6, -0.6), "#ffd9a6", 0.9, 6.0)])

# ---------------------------------------------------------------- THE BRIEFING ROOM
r = add(Room("briefing", "briefing", "THE BRIEFING ROOM", "res://assets/lounge/briefing/briefing.glb", 9.0, 7.0, 3.2, 7.8, (0, 1.25, 0.1)))
r.door("lounge", "LOBBY", "S", 0.0, 1.2, "lounge", "briefing", leaves=[["door_leaf", "x", 1.12]])
chairs = [[-1.65, -0.15], [-0.55, -0.15], [0.55, -0.15], [1.65, -0.15], [-1.65, -1.5], [-0.55, -1.5], [0.55, -1.5], [1.65, -1.5]]
for c in chairs:
    r.seat(c[0] - 0.07, -c[1] - 0.03, 0.0, "brief", 0.42)
    r.block(c[0] - 0.32, c[0] + 0.32, -c[1] - 0.3, -c[1] + 0.34)
for b in [[-3.95, -3.25, -3.5, -2.4], [-4.3, -3.6, 1.8, 2.5], [3.6, 4.3, 1.8, 2.5], [3.65, 4.35, -2.0, -1.3]]:
    r.block(*b)
r.prop(2.6, 3.5, -2.9, -2.0, "PODIUM")
r.d["lectern"] = r.rect(2.6, 3.5, -2.9, -2.0)
r.point("podium", 3.05, -2.95)
r.route("brief_in", [(0.0, 3.2), (0.0, 2.4)])
r.route("podium_leg", [(2.4, 2.4), (2.4, -2.95), (3.05, -2.95)])
r.route("kurenai_leg", [(0.0, 3.2), (0.0, 2.4), (-2.4, 2.4), (-2.4, -2.6)])
r.point("kurenai_spot", -2.4, -2.6)
r.route("brief_stand", [(-1.6, 2.3), (-0.6, 2.3), (0.6, 2.3), (1.6, 2.3), (-1.1, 2.9), (1.1, 2.9)])
r.point("cam_at", 0.0, -0.5)
r.point("brief_aisle", 2.4, 2.4)
r.point("brief_gap", 2.4, 0.5)
for (x, z) in [(-1.0, 2.4), (0.0, 2.4), (1.0, 2.4), (-1.0, 3.0), (1.0, 3.0)]:
    r.spawn(x, z)
r.lights(sconces=[(-4.25, 2.2, -2.8), (4.25, 2.2, -2.8)], lights=[((0, 1.9, -2.9), "#7399ff", 1.3, 5.0)])

# ---------------------------------------------------------------- THE HANGAR
r = add(Room("hangar", "hangar", "THE HANGAR", "res://assets/lounge/hangar/hangar.glb", 16.0, 12.0, 6.5, 14.6, (0, 3.1, 0.3)))
r.door("lounge", "LOBBY", "S", 0.0, 3.0, "lounge", "hangar")
for b in [[-4.5, -2.4, -4.95, -2.1], [2.4, 4.5, -4.95, -2.1], [-1.7, 1.7, -3.3, -1.5], [-8.0, -6.9, -4.6, 1.6], [6.9, 8.0, -4.9, 1.4],
          [-5.1, -4.1, -6.0, -4.9], [4.2, 5.2, -6.0, -4.9], [-8.0, -6.8, 1.3, 3.9], [3.8, 6.0, 3.75, 4.5], [-2.1, -1.6, 5.4, 5.9],
          [1.6, 2.1, 5.4, 5.9], [-7.2, -6.6, 4.0, 4.6], [6.6, 7.2, 4.0, 4.6]]:
    r.block(*b)
r.prop(-1.7, 1.7, -3.3, -2.4, "TSF")
r.prop(2.4, 3.4, -0.4, 0.25, "TSF TERMINAL")
r.use(2.9, 0.6, "TSF TERMINAL")
for (x, z) in [(-1.0, 4.6), (0.0, 4.6), (1.0, 4.6), (-1.0, 5.2), (1.0, 5.2)]:
    r.spawn(x, z)
r.r3d["tsf"] = {"at": [0, 0, -2.4], "h": 6.8, "yaw": PI}
r.r3d["views"] = [["view", "hangar"]]
r.lights(sconces=[(-7.75, 2.2, -5.3), (7.75, 2.2, -5.3)], sconce_e=3.0,
         lights=[((0, 3.0, -6.5), "#d999bf", 3.0, 12.0), ((2.9, 1.4, -0.3), "#7399ff", 0.8, 2.5), ((-6.8, 2.7, -5.4), "#ffbf73", 2.0, 6.0),
                 ((6.8, 2.7, -5.4), "#ffbf73", 2.0, 6.0), ((-3.4, 3.2, -2.9), "#ffb359", 1.6, 4.5), ((3.4, 3.2, -2.9), "#ffb359", 1.6, 4.5)])

# ---------------------------------------------------------------- THE DORM CORRIDOR (quarters)
r = add(Room("quarters", "quarters", "THE QUARTERS", "res://assets/lounge/dorm/dorm.glb", 14.0, 5.0, 3.2, 8.4, (0, 1.25, 0.1)))  # (wider: its end doors in view at 16:9)
r.door("lounge", "LOBBY", "E", -0.5, 1.6, "lounge", "quarters", leaves=[["door_E", "z", 1.6]])
r.door("showers", "WASHROOM", "W", -0.5, 1.6, "showers", "quarters", leaves=[["door_W", "z", 1.6]])
for (i, x) in enumerate((-5.4, -3.6, 3.6, 5.4)):
    r.door("r%d" % (i + 1), "%02d" % (i + 1), "N", x, 1.1, "bedroom", "door", room=i + 1, leaves=[["door_N_r%d" % (i + 1), "x", 1.05]])
for (i, x) in enumerate((-5.0, -2.6, 2.6, 5.0)):
    r.door("r%d" % (i + 5), "%02d" % (i + 5), "S", x, 1.0, "bedroom", "door", room=i + 5, leaves=[["door_S_r%d" % (i + 5), "x", 0.95]])
r.door("quarters_b", "QUARTERS B", "N", 0.0, 1.6, "quarters_b", "quarters", leaves=[["door_N_quarters_b", "x", 1.55]])
# (the WARDROBE terminal moved to the bedrooms' wardrobe, 2026-10-25: nothing under the WASHROOM sign)
for b in [[-1.9, -1.3, -2.5, -1.9], [1.3, 1.9, -2.5, -1.9], [6.25, 6.85, -2.5, -1.9]]:
    r.block(*b)
for (x, z) in [(5.5, -0.5), (5.5, 0.4), (4.8, -0.5), (4.8, 0.4)]:
    r.spawn(x, z)
r.lights(sconces=[(-6.75, 2.2, -1.8), (6.75, 2.2, -1.8)])

# ---------------------------------------------------------------- QUARTERS B (up the stem: bedrooms 09-13)
r = add(Room("quarters_b", "quarters_b", "QUARTERS B", "res://assets/lounge/upper/upper.glb", 11.0, 4.5, 3.2, 6.8, (0, 1.25, 0.1)))
r.door("quarters", "QUARTERS", "S", 0.0, 1.4, "quarters", "quarters_b", leaves=[["door_S_quarters", "x", 1.35]])
for (i, x) in enumerate((-4.2, -2.1, 0.0, 2.1, 4.2)):
    r.door("r%d" % (i + 9), "%02d" % (i + 9), "N", x, 1.1, "bedroom", "door", room=i + 9, leaves=[["door_N_r%d" % (i + 9), "x", 1.05]])
for b in [[-5.3, -4.7, -2.25, -1.65], [4.7, 5.3, -2.25, -1.65]]:
    r.block(*b)
for (x, z) in [(-0.8, 0.8), (0.8, 0.8)]:
    r.spawn(x, z)
r.lights(sconces=[(-5.25, 2.2, -1.55), (5.25, 2.2, -1.55)])

# ---------------------------------------------------------------- THE WASHROOM (showers)
r = add(Room("showers", "showers", "THE WASHROOM", "res://assets/lounge/washroom/washroom.glb", 8.0, 6.0, 3.2, 7.2, (0, 1.25, 0.05)))
r.door("quarters", "QUARTERS", "S", 0.0, 1.2, "quarters", "showers", leaves=[["door_leaf", "x", 1.12]])
for i in range(4):
    x = -3.75 + (i + 0.5) * 0.9
    r.prop(x - 0.45, x + 0.45, -3.0, -2.05, "SHOWER %d" % (i + 1))
    r.use(x, -1.7, "SHOWER %d" % (i + 1))
for i in range(3):
    x = 0.65 + (i + 0.5) * 1.0
    r.prop(x - 0.5, x + 0.5, -3.0, -1.5, "STALL %d" % (i + 1))
    r.use(x, -1.15, "STALL %d" % (i + 1))
for (i, z) in enumerate((-0.6, 0.0, 0.6)):
    r.use(3.2, z, "BASIN %d" % (i + 1))
r.prop(3.45, 4.0, -1.0, 1.0, "BASINS")
for b in [[-4.0, -3.42, -1.32, 0.72], [0.33, 2.47, 0.03, 0.67], [-3.9, -3.3, 1.3, 1.9], [3.3, 3.9, 1.3, 1.9]]:  # (the lockers on the west wall since 2026-10-25, the locker bench gone)
    r.block(*b)
for (x, z) in [(-0.8, -0.8), (0.8, -0.8)]:
    r.seat(x, z, PI, "seat", 0.44)
r.seat(0.75, 0.375, PI, "seat", 0.44); r.seat(1.4, 0.375, PI, "seat", 0.44); r.seat(2.05, 0.375, PI, "seat", 0.44)
r.d["seats"] = r.d["seats"][2:]
for (x, z) in [(-0.6, 2.0), (0.6, 2.0)]:
    r.spawn(x, z)
r.lights(sconces=[(-3.75, 2.2, -2.3), (3.75, 2.2, -2.3)], sconce_e=1.1, lights=[((0, 2.6, 0.0), "#e6edff", 0.7, 6.0)])

# ---------------------------------------------------------------- A BEDROOM (the bedroom area: rooms 01-08 all this room)
r = add(Room("bedroom", "bedroom", "QUARTERS", "res://assets/lounge/bedroom/bedroom.glb", 6.0, 6.0, 3.2, 7.4, (0, 1.25, -0.05)))
r.door("door", "QUARTERS", "S", 0.0, 1.2, "quarters", "r1", room=1, leaves=[["door_leaf", "x", -1.12]])
for b in [[-3.0, -1.85, -2.7, -0.6], [0.05, 1.35, -2.95, -1.45], [1.35, 2.55, -3.0, -2.35], [-1.1, 0.0, -3.0, -2.55], [-2.75, -2.15, 0.45, 1.05]]:
    r.block(*b)
r.prop(0.05, 1.35, -2.95, -1.45, "DESK")
r.use(0.55, -1.2, "DESK")
r.use(1.95, -1.95, "WARDROBE")  # (the WARDROBE terminal: hair, hats, eyewear; was under the corridor's WASHROOM sign)
r.seat(-1.55, -1.6, -PI / 2, "bed", 0.47)
r.spawn(0.0, 2.0)
r.r3d["furniture"] = "default"
r.lights(sconces=[(-2.75, 2.2, -2.3), (2.75, 2.2, -2.3)], lights=[((0.45, 1.3, -2.4), "#ffb366", 0.8, 2.2), ((1.0, 1.7, -2.5), "#8c9ef2", 0.9, 3.0)])
vd = {k: r.d[k] for k in ("floor", "props", "seats", "spawns")}
vd["tex"] = r.d["tex"]; vd["desk"] = r.p(0.55, -1.2); vd["chair"] = r.p(0.55, -1.55)
vd["doors"] = r.d["doors"]
r.d["variants"] = []
for i in range(13):  # (the thirteen rooms are the same room: each its own door back to its own number, in its corridor)
    v = json.loads(json.dumps(vd))
    v["doors"][0]["to_door"] = "r%d" % (i + 1); v["doors"][0]["room"] = i + 1
    v["doors"][0]["to"] = "quarters_b" if i >= 8 else "quarters"
    r.d["variants"].append(v)

# ---------------------------------------------------------------- THE ENTRY CORRIDOR (offices)
r = add(Room("offices", "offices", "THE OFFICES", "res://assets/lounge/entry/entry.glb", 11.0, 5.0, 3.2, 7.4, (0, 1.25, 0.1)))
r.door("lounge", "LOBBY", "W", -0.5, 1.6, "lounge", "offices", leaves=[["door_W", "z", 1.6]])
r.door("office", "C.O. OFFICE", "N", -1.5, 1.2, "office", "offices", leaves=[["door_N_office", "x", 1.15]])
r.door("classroom", "CLASSROOM", "N", 2.5, 1.2, "classroom", "offices", leaves=[["door_N_classroom", "x", 1.15]])
r.door("hall", "HALL OF HEROES", "S", -2.0, 1.2, "hall", "offices", leaves=[["door_S_hall", "x", 1.12]])
r.door("base", "TO BASE", "S", 4.0, 1.2, locked=True)
for b in [[-5.1, -4.5, -2.5, -1.9], [0.2, 0.8, -2.5, -1.9], [4.6, 5.2, -2.5, -1.9], [4.35, 4.85, 0.3, 1.9]]:
    r.block(*b)
r.seat(4.6, 0.7, -PI / 2, "seat", 0.39); r.seat(4.6, 1.4, -PI / 2, "seat", 0.39)
r.route("kurenai", [(-1.5, -1.6), (-1.5, -0.5), (-5.2, -0.5)])
for (x, z) in [(-4.0, -0.5), (-4.0, 0.4)]:
    r.spawn(x, z)
r.lights(sconces=[(-5.25, 2.2, -1.8), (5.25, 2.2, -1.8)])

# ---------------------------------------------------------------- THE C.O.'S OFFICE
r = add(Room("office", "office", "THE C.O.'S OFFICE", "res://assets/lounge/office/office.glb", 8.0, 6.5, 3.2, 7.6, (0, 1.25, 0.05)))
r.door("offices", "CORRIDOR", "S", 0.0, 1.2, "offices", "office", leaves=[["door_leaf", "x", 1.12]])
for b in [[-1.2, 1.2, -1.54, -0.46], [-0.35, 0.35, -2.5, -1.85], [-2.7, -2.0, -3.25, -2.3], [2.0, 2.7, -3.25, -2.3], [-3.7, -3.0, -3.25, -2.45],
          [3.1, 3.8, -2.4, -1.6], [-4.0, -3.35, -1.85, -0.85], [-4.0, -3.55, -0.25, 0.95], [2.9, 4.0, -1.7, -0.4], [3.05, 4.0, 0.0, 1.7], [1.9, 2.85, 0.3, 1.4]]:
    r.block(*b)
r.seat(3.5, 1.2, PI / 2, "sofa", 0.36); r.seat(3.5, 0.5, PI / 2, "sofa", 0.36)
r.point("desk", 0.0, -2.2)
r.d["heights"] = [r.p(0.0, -2.2) + [0.52]]  # (her chair's seat: the captain sits ON it, not in it; nobody else's seat, so not in "seats")
r.route("to_door", [(0.0, -2.2), (-1.5, -2.2), (-1.5, 2.4), (0.0, 3.0)])
r.d["points"]["spots"] = [[[r.p(0.0, -2.2), r.p(-3.0, -1.4)], 1.5708], [[r.p(0.0, -2.2), r.p(2.6, -1.0)], -1.0], [[r.p(0.0, -2.2), r.p(1.2, -2.5)], 3.1416]]
r.spawn(0.0, 2.0)
r.r3d["views"] = [["window_view", "office"]]
r.lights(sconces=[(-3.75, 2.2, -2.55), (3.75, 2.2, -2.55)], lights=[((0, 1.7, -2.6), "#bf8cd9", 1.0, 4.5), ((3.1, 1.6, -1.0), "#7399ff", 0.35, 2.0)])

# ---------------------------------------------------------------- THE CLASSROOM
r = add(Room("classroom", "classroom", "THE CLASSROOM", "res://assets/lounge/classroom/classroom.glb", 9.0, 7.0, 3.2, 7.8, (0, 1.25, 0.1)))
r.door("offices", "CORRIDOR", "S", 0.0, 1.2, "offices", "classroom", leaves=[["door_leaf", "x", 1.12]])
for d in [[-1.75, 0.75], [1.75, 0.75], [-1.75, -0.95], [1.75, -0.95]]:
    r.block(d[0] - 0.72, d[0] + 0.72, -d[1] - 0.32, -d[1] + 0.32)
    r.block(d[0] - 0.62, d[0] + 0.62, -d[1] + 0.33, -d[1] + 0.8)
    for dx in (-0.35, 0.35):
        r.seat(d[0] + dx, -d[1] + 0.58, 0.0, "class", 0.47)
for c in [[-1, 0.95], [-1, -0.75], [1, 0.95], [1, -0.75]]:
    r.seat(c[0] * 3.2, -c[1] + 0.05, c[0] * 1.31, "computer", 0.46)
    r.block(-4.5 if c[0] < 0 else 3.45, -3.45 if c[0] < 0 else 4.5, -c[1] - 0.45, -c[1] + 0.45)
for b in [[-3.65, -2.95, -3.1, -2.35], [2.5, 3.4, -2.5, -1.7], [-4.3, -3.6, 1.6, 2.3], [3.6, 4.3, 1.6, 2.3], [3.65, 4.35, -2.8, -2.1]]:
    r.block(*b)
r.point("lectern", 2.95, -2.6)
r.d["screen"] = r.rect(-2.4, 2.4, -3.5, -3.3)
for (x, z) in [(-0.6, 2.4), (0.6, 2.4)]:
    r.spawn(x, z)
r.lights(sconces=[(-4.25, 2.2, -2.8), (4.25, 2.2, -2.8), (-2.75, 1.9, -3.2), (2.75, 1.9, -3.2)], lights=[((0, 1.9, -2.9), "#7399ff", 0.6, 5.0)])

# ---------------------------------------------------------------- THE HALL OF HEROES
r = add(Room("hall", "hall", "THE HALL OF HEROES", "res://assets/lounge/hall/hall.glb", 9.0, 5.5, 3.6, 7.2, (0, 1.45, 0.0)))
r.door("offices", "CORRIDOR", "S", 0.0, 1.8, "offices", "hall", leaves=[["door_L", "x", -0.9], ["door_R", "x", 0.9]])
for b in [[-1.6, 1.6, -2.75, -2.05], [-2.75, -1.75, -2.75, -2.05], [1.75, 2.75, -2.75, -2.05], [-3.75, -3.05, -2.75, -1.95],
          [3.05, 3.75, -2.75, -1.95], [-1.0, 1.0, -0.25, 0.2], [-3.95, -3.45, 0.95, 1.45], [3.45, 3.95, 0.95, 1.45]]:
    r.block(*b)
for x in (-0.6, 0.0, 0.6):
    r.seat(x, 0.03, 0.0, "seat", 0.39)
r.use(0.0, -1.7, "WALL OF NAMES")
r.spawn(0.0, 1.8)
r.r3d["names_wall"] = True
r.lights(sconces=[(-4.25, 2.2, -2.05), (4.25, 2.2, -2.05)],
         lights=[((-0.5, 0.95, -2.37), "#ffad52", 0.9, 2.2, True), ((0.58, 0.95, -2.37), "#ffad52", 0.9, 2.2, True), ((-3.7, 0.4, 1.2), "#ffcc80", 0.8, 2.0),
                 ((3.7, 0.4, 1.2), "#ffcc80", 0.8, 2.0), ((-0.96, 1.2, 2.9), "#ffcc80", 0.6, 1.6), ((0.96, 1.2, 2.9), "#ffcc80", 0.6, 1.6)],
         spots=[-2.0, -0.7, 0.7, 2.0])

if __name__ == "__main__":
    for rm in ROOMS:
        rm.write()
    print("wrote", len(ROOMS), "rooms to", OUT)
