"""The base as a 2D plan (docs/base_layout.png) from data/iso_rooms: the rooms, doors, E points, spawn.

  python tools/iso/base_map.py
"""
import json, os
from PIL import Image, ImageDraw, ImageFont

ROOT = r"C:\Claude Code\Fourth Project"
OUT = r"C:\Claude Code\Fourth Project\docs\base_layout.png"
S = 24  # px a metre
PAD = 60
NAMES = {"hangar": "HANGAR", "briefing_v2": "BRIEFING ROOM", "ready": "READY ROOM", "classroom": "CLASSROOM",
         "office": "C.O. OFFICE", "hall": "MAIN HALL", "rec": "REC ROOM", "washroom": "WASHROOM",
         "corridor": "QUARTERS\nCORRIDOR", "heroes": "HALL OF HEROES"}
COLS = {"hangar": "#4a5560", "briefing_v2": "#3d4f66", "ready": "#4d5a48", "classroom": "#5a5040", "office": "#5e4a3a",
        "hall": "#565656", "rec": "#3f5a5a", "washroom": "#405870", "corridor": "#555060", "heroes": "#5c4a30"}
USE = {"hangar_terminal": "TSF terminal", "simpod": "simulator", "mission_board": "mission board", "archive": "archive",
       "watch_console": "radio watch", "crt_desk": "CRT", "office_console": "recruitment", "tv": "TV", "pool_table": "pool",
       "jukebox": "jukebox", "pingpong": "ping-pong", "peepmaster": "Peepmaster", "square_table": "BETA-BASH",
       "shower": "shower", "basins": "basins", "toilets": "toilets", "candle_table": "names wall", "bench": "bench",
       "desk": "desk", "wardrobe": "wardrobe", "cardbox": "cards"}

base = json.load(open(os.path.join(ROOT, "data", "iso_rooms", "base.json")))
rooms = []
for e in base["rooms"]:
    d = json.load(open(os.path.join(ROOT, "data", "iso_rooms", e["room"] + ".json")))
    rooms.append((e["room"], e["at"], d))
x0 = min(a[0] for _, a, _ in rooms); z0 = min(a[1] for _, a, _ in rooms)
x1 = max(a[0] + d["size"][0] for _, a, d in rooms); z1 = max(a[1] + d["size"][1] for _, a, d in rooms)
W, H = int((x1 - x0) * S + PAD * 2), int((z1 - z0) * S + PAD * 2 + 40)
img = Image.new("RGB", (W, H), "#15181c")
g = ImageDraw.Draw(img)
try:
    f_big = ImageFont.truetype("arialbd.ttf", 18); f = ImageFont.truetype("arial.ttf", 12); f_t = ImageFont.truetype("arialbd.ttf", 26)
except OSError:
    f_big = f = f_t = ImageFont.load_default()
P = lambda x, z: (PAD + (x - x0) * S, PAD + 40 + (z - z0) * S)
g.text((PAD, 14), "THE BASE  (top-down, north up, 1 square = 1 m)", font=f_t, fill="#e8dcc0")
for x in range(int(x0), int(x1) + 1):
    g.line([P(x, z0), P(x, z1)], fill="#1d2126")
for z in range(int(z0), int(z1) + 1):
    g.line([P(x0, z), P(x1, z)], fill="#1d2126")
for name, (ax, az), d in rooms:
    w, dd = d["size"]
    bed = name.startswith("bedroom")
    g.rectangle([P(ax, az), P(ax + w, az + dd)], fill="#4a4258" if bed else COLS.get(name, "#555"), outline="#c9c2b0", width=3)
for name, (ax, az), d in rooms:  # the doors: a gap in the wall, amber
    for dr in d.get("doors", []):
        dx, dz = dr["at"]
        if dr["yaw"] == 0:  # (north wall: x..x+2)
            g.line([P(ax + dx, az + dz), P(ax + dx + 2, az + dz)], fill="#f0b030", width=7)
        else:  # (west wall: z-2..z)
            g.line([P(ax + dx, az + dz - 2), P(ax + dx, az + dz)], fill="#f0b030", width=7)
for name, (ax, az), d in rooms:  # the E points
    for p in d.get("props", []):
        if "use" not in p:
            continue
        px, pz = p["at"]
        c = P(ax + px, az + pz)
        g.ellipse([c[0] - 5, c[1] - 5, c[0] + 5, c[1] + 5], fill="#ffd27a", outline="#000")
        if not name.startswith("bedroom") or name == "bedroom1":
            g.text((c[0] + 7, c[1] - 7), USE.get(p.get("p", ""), p.get("use", "")), font=f, fill="#ffe9b8")
    nw = d.get("names_wall")
    if nw:
        g.line([P(ax + nw["x"] - nw["w"] / 2, az + 0.12), P(ax + nw["x"] + nw["w"] / 2, az + 0.12)], fill="#d8a84a", width=6)
for name, (ax, az), d in rooms:  # the labels
    w, dd = d["size"]
    if name.startswith("bedroom"):
        t = "QUARTERS %02d" % int(name[7:])
        c = P(ax + w / 2, az + dd / 2 + 0.6)
        g.text(c, t, font=f, fill="#ddd", anchor="mm")
        continue
    c = P(ax + w / 2, az + dd / 2)
    g.multiline_text(c, NAMES.get(name, name.upper()), font=f_big, fill="#ffffff", anchor="mm", align="center")
sx, sz = base["spawn"]
c = P(sx, sz)
g.regular_polygon((c[0], c[1], 9), 3, fill="#6fe0ff")
g.text((c[0] + 12, c[1] - 8), "spawn", font=f, fill="#6fe0ff")
ly = H - 26
for col, t in [("#f0b030", "door"), ("#ffd27a", "E: use point"), ("#d8a84a", "wall of names")]:
    g.rectangle([PAD, ly, PAD + 16, ly + 12], fill=col)
    g.text((PAD + 22, ly - 1), t, font=f, fill="#ddd")
    PADX = 0
    ly = ly
    PAD += 150
img.save(OUT)
print(OUT, img.size)
