#!/usr/bin/env python3
"""Regenerates docs/lounge_floorplan.svg and docs/lounge_floorplan.png: the schematic floorplan of the
ORIGINAL HUB lobby (a planning aid; nothing in the game reads it).

    python tools/lounge_floorplan.py              # writes both files into docs/
    python tools/lounge_floorplan.py --collision  # also draws the code's furniture block rects (red dashes)
    python tools/lounge_floorplan.py --underlay <out.png>   # scratch check: the plan over assets/lounge/hub.png

Every number below is the game's own hub coordinate (hub.png pixels, 1536 x 1024: the world coordinates
scripts/lounge.gd MAPS["lounge"] used before the 2026-10-11 continuous lobby, commit 8ae44da4, and
still uses for the hall). Painted-art rectangles (furniture, lamps, plants) were measured from hub.png.
Needs Pillow only: one scene is recorded, then written as SVG and drawn with PIL.
"""
import math, os, sys
from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT_W = 2000

# ---------------------------------------------------------------- palette
BG = "#f3f0e8"; INK = "#222a38"; SUB = "#5a6478"
WALL = "#3a4254"; FLOOR = "#ffffff"; GRID = "#e8eaf0"
FURN_F = "#dde2ec"; FURN_S = "#56617a"
SEAT = "#8fa2c8"
DOOR_F = "#e8c9a0"; DOOR_S = "#8a5a2b"
USE_F = "#ffd15c"; USE_S = "#b36b00"
NEW_F = "#b6ece4"; NEW_S = "#0f8a7c"
OLD_F = "#cfd3da"; OLD_S = "#7a808c"
WARN = "#c0392b"

FONT_R = "C:/Windows/Fonts/arial.ttf"; FONT_B = "C:/Windows/Fonts/arialbd.ttf"
if not os.path.exists(FONT_R):
    FONT_R = "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf"; FONT_B = "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"


class Scene:
    """A list of primitives with two back ends (SVG text, PIL raster)."""
    def __init__(s, w, h): s.w, s.h, s.ops = w, h, []
    def rect(s, x, y, w, h, fill=None, stroke=None, sw=1.5, dash=None, rx=0): s.ops.append(("rect", x, y, w, h, fill, stroke, sw, dash, rx))
    def line(s, x0, y0, x1, y1, stroke=INK, sw=1.5, dash=None): s.ops.append(("line", x0, y0, x1, y1, stroke, sw, dash))
    def circle(s, x, y, r, fill=None, stroke=None, sw=1.5, dash=None): s.ops.append(("circle", x, y, r, fill, stroke, sw, dash))
    def arc(s, x, y, r, a0, a1, stroke=INK, sw=1.5, dash=None): s.ops.append(("arc", x, y, r, a0, a1, stroke, sw, dash))
    def text(s, x, y, t, size=14, fill=INK, bold=False, anchor="middle"): s.ops.append(("text", x, y, t, size, fill, bold, anchor))

    def svg(s):
        def st(fill, stroke, sw, dash):
            a = 'fill="%s"' % (fill or "none")
            if stroke: a += ' stroke="%s" stroke-width="%g"' % (stroke, sw)
            if dash: a += ' stroke-dasharray="%s"' % " ".join(str(d) for d in dash)
            return a
        o = ['<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" viewBox="0 0 %d %d" font-family="Arial, Helvetica, sans-serif">' % (s.w, s.h, s.w, s.h),
             '<rect width="100%%" height="100%%" fill="%s"/>' % BG]
        for op in s.ops:
            k = op[0]
            if k == "rect":
                _, x, y, w, h, f, sk, sw, d, rx = op
                o.append('<rect x="%g" y="%g" width="%g" height="%g" rx="%g" %s/>' % (x, y, w, h, rx, st(f, sk, sw, d)))
            elif k == "line":
                _, x0, y0, x1, y1, sk, sw, d = op
                o.append('<line x1="%g" y1="%g" x2="%g" y2="%g" %s/>' % (x0, y0, x1, y1, st(None, sk, sw, d)))
            elif k == "circle":
                _, x, y, r, f, sk, sw, d = op
                o.append('<circle cx="%g" cy="%g" r="%g" %s/>' % (x, y, r, st(f, sk, sw, d)))
            elif k == "arc":
                _, x, y, r, a0, a1, sk, sw, d = op
                p0 = (x + r * math.cos(math.radians(a0)), y + r * math.sin(math.radians(a0)))
                p1 = (x + r * math.cos(math.radians(a1)), y + r * math.sin(math.radians(a1)))
                o.append('<path d="M %g %g A %g %g 0 0 1 %g %g" %s/>' % (p0[0], p0[1], r, r, p1[0], p1[1], st(None, sk, sw, d)))
            elif k == "text":
                _, x, y, t, size, f, b, an = op
                t = t.replace("&", "&amp;").replace("<", "&lt;")
                o.append('<text x="%g" y="%g" font-size="%g" fill="%s" text-anchor="%s" dominant-baseline="central"%s>%s</text>' % (x, y, size, f, an, ' font-weight="bold"' if b else "", t))
        o.append("</svg>")
        return "\n".join(o)

    def raster(s, ss=2):
        im = Image.new("RGB", (s.w * ss, s.h * ss), BG)
        d = ImageDraw.Draw(im)
        fonts = {}
        def font(size, bold):
            key = (round(size * ss), bold)
            if key not in fonts: fonts[key] = ImageFont.truetype(FONT_B if bold else FONT_R, key[0])
            return fonts[key]
        def dashed(p0, p1, col, w, dash):
            dx, dy = p1[0] - p0[0], p1[1] - p0[1]; L = math.hypot(dx, dy)
            if L == 0: return
            ux, uy = dx / L, dy / L; pos = 0.0; i = 0
            while pos < L:
                seg = dash[i % len(dash)] * ss
                if i % 2 == 0:
                    e = min(pos + seg, L)
                    d.line([(p0[0] + ux * pos, p0[1] + uy * pos), (p0[0] + ux * e, p0[1] + uy * e)], fill=col, width=w)
                pos += seg; i += 1
        def outline(pts, col, sw, dash):
            w = max(1, round(sw * ss))
            seq = pts + [pts[0]]
            for a, b in zip(seq, seq[1:]):
                if dash: dashed(a, b, col, w, dash)
                else: d.line([a, b], fill=col, width=w)
        for op in s.ops:
            k = op[0]
            if k == "rect":
                _, x, y, w, h, f, sk, sw, dsh, rx = op
                box = [x * ss, y * ss, (x + w) * ss, (y + h) * ss]
                if rx and not dsh:
                    if f: d.rounded_rectangle(box, rx * ss, fill=f)
                    if sk: d.rounded_rectangle(box, rx * ss, outline=sk, width=max(1, round(sw * ss)))
                else:
                    if f: d.rectangle(box, fill=f)
                    if sk: outline([(box[0], box[1]), (box[2], box[1]), (box[2], box[3]), (box[0], box[3])], sk, sw, dsh)
            elif k == "line":
                _, x0, y0, x1, y1, sk, sw, dsh = op
                a, b = (x0 * ss, y0 * ss), (x1 * ss, y1 * ss)
                if dsh: dashed(a, b, sk, max(1, round(sw * ss)), dsh)
                else: d.line([a, b], fill=sk, width=max(1, round(sw * ss)))
            elif k == "circle":
                _, x, y, r, f, sk, sw, dsh = op
                box = [(x - r) * ss, (y - r) * ss, (x + r) * ss, (y + r) * ss]
                d.ellipse(box, fill=f, outline=sk, width=max(1, round(sw * ss)) if sk else 0)
            elif k == "arc":
                _, x, y, r, a0, a1, sk, sw, dsh = op
                d.arc([(x - r) * ss, (y - r) * ss, (x + r) * ss, (y + r) * ss], a0, a1, fill=sk, width=max(1, round(sw * ss)))
            elif k == "text":
                _, x, y, t, size, f, b, an = op
                d.text((x * ss, y * ss), t, font=font(size, b), fill=f, anchor={"middle": "mm", "start": "lm", "end": "rm"}[an])
        return im.resize((s.w, s.h), Image.LANCZOS) if ss > 1 else im


# ---------------------------------------------------------------- the hub (hub.png pixels = game world px)
HUB_W = [(300, 190, 920, 610), (115, 500, 1310, 300)]                 # MAPS["lounge"]["walk"]
HANGAR_STAIRS = (668, 800, 200, 85)                                    # painted stairs; the gate is Rect2(680,800,175,95)
PAD = (680, 885, 180, 105)                                             # the HANGAR floor mark below the stairs
SEATS = [  # (x, y, facing angle as the game stores it); facing vector = (-sin a, -cos a)
    (696, 404, math.pi), (771, 404, math.pi), (841, 404, math.pi),
    (637, 466, -math.pi / 2), (637, 531, -math.pi / 2), (637, 595, -math.pi / 2),
    (899, 466, math.pi / 2), (899, 531, math.pi / 2), (899, 595, math.pi / 2),
    (696, 645, 0), (771, 645, 0), (841, 645, 0),
    (237, 622, math.pi), (287, 622, math.pi), (337, 622, math.pi), (396, 676, math.pi / 2), (396, 734, math.pi / 2)]
SPAWNS = [(770, 300), (700, 320), (840, 320), (500, 450), (1000, 450), (480, 700), (1050, 700), (770, 720)]
# id, label, leads to, face rect, dir, gate rect   (MAPS["lounge"]["doors"])
DOORS = [
    ("briefing", "BRIEFING", "Briefing room", (716, 92, 114, 84), (0, -1), (726, 110, 94, 85)),
    ("quarters", "QUARTERS", "Quarters corridor (bedrooms, WARDROBE)", (152, 401, 92, 96), (0, -1), (162, 430, 72, 75)),
    ("office", "C.O. OFFICE", "Captain Kurenai's office", (1302, 401, 90, 96), (0, -1), (1311, 430, 72, 75)),
    ("hall", "HALL OF HEROES", "Hall of Heroes (wall of names)", (333, 830, 120, 90), (0, 1), (348, 795, 90, 75)),
]
LAMPS = [(278, 130), (678, 105), (857, 105), (1255, 128), (121, 430), (1413, 430), (93, 630), (1441, 632), (296, 866), (626, 845), (907, 845)]
PLANTS = [(625, 170), (905, 170), (110, 482), (110, 760), (1255, 470), (1385, 768), (545, 905)]
VENTS = [(340, 345), (1142, 345), (525, 738), (1008, 772)]
BLOCKS = [(610, 350, 315, 320), (395, 225, 118, 72), (945, 120, 200, 140), (600, 120, 55, 100), (880, 120, 55, 100),
          (190, 550, 190, 85), (220, 645, 120, 90), (372, 610, 66, 145), (232, 190, 54, 58)]  # MAPS["lounge"]["block"] (current hub)
PEEP = (1372, 700)


def draw_door(sc, T, S, face, d, gate, label, to, size=17, show_to=True):
    """A door symbol on the wall line beside the floor: the opening, the leaf swung into the room, its arc."""
    fx, fy, fw, fh = face; gx, gy, gw, gh = gate
    w = min(gw, fw) * 0.85
    cx = fx + fw / 2; x0 = cx - w / 2
    pl = (fy + fh) if d[1] < 0 else fy  # the wall line beside the floor
    p0 = T(x0, pl)
    sc.rect(p0[0], p0[1] - 15 * S, w * S, 30 * S, fill=DOOR_F, stroke=DOOR_S, sw=1.6)
    into = 1 if d[1] < 0 else -1  # the room side
    sc.line(p0[0], p0[1], p0[0], p0[1] + into * w * S, stroke=DOOR_S, sw=3)
    sc.arc(p0[0], p0[1], w * S, 0 if into > 0 else 270, 90 if into > 0 else 360, stroke=DOOR_S, sw=1.4, dash=(5, 4))
    sgn = -1 if d[1] < 0 else 1
    ly = T(0, pl)[1] + sgn * 56 * S
    lx = T(cx, 0)[0]
    pw = max(len(label) * size * 0.62, len(to) * 12 * 0.56 + 16) + 12
    sc.rect(lx - pw / 2, ly - 14, pw, 44 if sgn < 0 else 44, fill=BG, rx=5) if False else None
    top = ly - 14 if sgn > 0 else ly - 14 - 20
    sc.rect(lx - pw / 2, top, pw, 46, fill=BG, stroke="#d8d2c2", sw=1, rx=5)
    sc.text(lx, ly, label, size, fill=DOOR_S, bold=True)
    if show_to: sc.text(lx, ly + sgn * 20, "> " + to, 12, fill=SUB)


def build_hub(sc, T, S, show_collision=False):
    X = lambda x: T(x, 0)[0]; Y = lambda y: T(0, y)[1]
    def R(x, y, w, h, **k): sc.rect(X(x), Y(y), w * S, h * S, **k)
    def tx(x, y, t, size=14, **k): sc.text(*T(x, y), t, size=size, **k)
    def dot(x, y, r, **k): sc.circle(*T(x, y), r * S, **k)
    # -- floor + walls: the walk rects grown by a wall thickness, the floor on top
    for (x, y, w, h) in HUB_W: R(x - 32, y - 32, w + 64, h + 64, fill=WALL)
    for (x, y, w, h) in HUB_W: R(x, y, w, h, fill=FLOOR)
    for gx in range(400, 1300, 100):
        if 300 < gx < 1220: sc.line(X(gx), Y(190), X(gx), Y(800), stroke=GRID, sw=1)
    for gx in range(200, 400, 100): sc.line(X(gx), Y(500), X(gx), Y(800), stroke=GRID, sw=1)
    for gx in range(1300, 1425, 100): sc.line(X(gx), Y(500), X(gx), Y(800), stroke=GRID, sw=1)
    for gy in range(200, 800, 100):
        if gy < 500: sc.line(X(300), Y(gy), X(1220), Y(gy), stroke=GRID, sw=1)
        else: sc.line(X(115), Y(gy), X(1425), Y(gy), stroke=GRID, sw=1)
    R(*HANGAR_STAIRS, fill=FLOOR, stroke=FURN_S, sw=1.2)
    for i in range(1, 5):
        yy = HANGAR_STAIRS[1] + i * HANGAR_STAIRS[3] / 5
        sc.line(X(HANGAR_STAIRS[0]), Y(yy), X(HANGAR_STAIRS[0] + HANGAR_STAIRS[2]), Y(yy), stroke=FURN_S, sw=1)
    R(*PAD, fill=FLOOR, stroke=FURN_S, sw=1.2)
    # painted floor zones (the yellow lines of hub.png)
    R(570, 345, 400, 360, stroke="#d9b45a", sw=1.5, dash=(8, 5))
    R(150, 570, 305, 205, stroke="#d9b45a", sw=1.5, dash=(8, 5))
    R(1050, 400, 375, 400, stroke="#d9b45a", sw=1.5, dash=(8, 5))
    tx(1237, 560, "FREE FLOOR", 22, fill="#b0a780", bold=True)
    tx(1237, 586, "the east mat: nothing on it today", 13, fill="#b0a780")
    tx(1237, 604, "(about 370 x 400 px)", 13, fill="#b0a780")

    def furn(x, y, w, h, label=None, size=12, dy=0):
        R(x, y, w, h, fill=FURN_F, stroke=FURN_S, sw=1.5, rx=3)
        if label: tx(x + w / 2, y + h / 2 + dy, label, size, fill=INK)
    # mess table + 12 chairs; sofa corner + 5 seats
    furn(652, 403, 233, 209, "MESS TABLE", 20, dy=52)
    for (x, y, a) in SEATS[:12]:
        R(x - 20, y - 20, 40, 40, fill="#edf0f6", stroke=FURN_S, sw=1.2, rx=6)
    furn(190, 550, 190, 85, "SOFA", 16)
    furn(220, 645, 120, 90, "COFFEE", 12, dy=-8); tx(280, 706, "TABLE", 12)
    furn(372, 610, 66, 145, "ARMCHAIR", 10, dy=-62)
    # north wall: board panel and console, archive desk, shelf, chair, crate
    furn(340, 118, 245, 137); furn(398, 225, 114, 70)
    furn(950, 125, 195, 125); furn(1145, 145, 45, 90, "shelf", 10); furn(1020, 222, 55, 48, "chair", 10)
    furn(1230, 195, 52, 55, "crate", 11)
    for (x, y) in VENTS: furn(x - 18, y - 16, 36, 32)
    for (x, y) in PLANTS: dot(x, y, 20, fill="#cfe8c9", stroke="#4f8a45", sw=1.5)
    for (x, y) in LAMPS: dot(x, y, 7, fill="#ffe9a8", stroke="#b38a00", sw=1.3)
    for (did, label, to, face, d, gate) in DOORS: draw_door(sc, T, S, face, d, gate, label, to)
    tx(768, 940, "HANGAR", 18, bold=True, fill=DOOR_S)
    tx(768, 960, "open stairs down to the Hangar", 12, fill=SUB)

    # -- interactables ------------------------------------------------------------------------
    def spot(x, y, kind="use"):  # the "stand here" ring with an E
        f, s_ = (USE_F, USE_S) if kind == "use" else (NEW_F, NEW_S)
        dot(x, y, 10, fill=f, stroke=s_, sw=2); tx(x, y, "E", 10, bold=True)
    R(340, 118, 245, 137, fill="#ffe9a8", stroke=USE_S, sw=2.4, rx=3)
    tx(462, 152, "MISSION BOARD", 17, bold=True); tx(462, 174, "configure + prime the sortie", 12)
    R(398, 225, 114, 70, fill=USE_F, stroke=USE_S, sw=2.2, rx=3); tx(455, 260, "console", 11)
    spot(455, 320)
    R(232, 190, 54, 58, fill=USE_F, stroke=USE_S, sw=2.2, rx=3); tx(259, 212, "WATCH", 11, bold=True); tx(259, 227, "nook", 10)
    spot(280, 278); tx(300, 303, "MISSION WATCH console", 12, bold=True, anchor="start")
    tx(300, 317, "(wall nook by the board)", 11, anchor="start", fill=SUB)
    R(950, 125, 195, 125, fill="#ffe9a8", stroke=USE_S, sw=2.4, rx=3)
    tx(1047, 152, "ARCHIVE", 17, bold=True); tx(1047, 174, "lore + pilot's manual", 12)
    spot(1045, 292)
    R(672, 420, 68, 52, fill=USE_F, stroke=USE_S, sw=2.2, rx=4); tx(706, 440, "BETA-", 12, bold=True); tx(706, 455, "BASH", 12, bold=True)
    tx(770, 505, "E from any table seat 0-11", 12, bold=True, fill=USE_S)
    R(PEEP[0] - 52, PEEP[1] - 46, 104, 50, fill=USE_F, stroke=USE_S, sw=2.2, rx=4); tx(PEEP[0], PEEP[1] - 28, "PEEPMASTER", 12, bold=True)
    tx(PEEP[0], PEEP[1] - 12, "vending", 11); spot(PEEP[0] - 62, PEEP[1])
    # proposed: WARDROBE terminal in the NE nook (the old jukebox spot)
    R(1210, 252, 84, 44, fill=NEW_F, stroke=NEW_S, sw=2.4, rx=4, dash=(7, 4))
    tx(1252, 267, "WARDROBE", 12, bold=True, fill=NEW_S); tx(1252, 282, "(proposed)", 11, fill=NEW_S)
    spot(1232, 327, "new")
    # seats: dot, number, facing tick
    for i, (x, y, a) in enumerate(SEATS):
        fx, fy = -math.sin(a), -math.cos(a)
        dot(x, y, 8, fill=SEAT, stroke=FURN_S, sw=1.2)
        sc.line(*T(x + fx * 8, y + fy * 8), *T(x + fx * 22, y + fy * 22), stroke=FURN_S, sw=2.4)
        tx(x, y, str(i), 9, fill="#ffffff", bold=True)
    for (x, y) in SPAWNS:
        a = T(x, y); sc.line(a[0] - 6, a[1], a[0] + 6, a[1], stroke="#8a909c", sw=1.5); sc.line(a[0], a[1] - 6, a[0], a[1] + 6, stroke="#8a909c", sw=1.5)
    if show_collision:
        for r in BLOCKS: R(*r, stroke=WARN, sw=1, dash=(4, 3))


# ---------------------------------------------------------------- the rooms behind the doors
def room_card(sc, x0, y0, wmax, title, sub, walk, block, seats, doors, uses, hint):
    """A small schematic of a room in its own world px, autosized into a card at (x0, y0). Returns its height."""
    allr = list(walk) + [g for (_, g) in doors] + list(block) + [(u[0] - 40, u[1] - 30, 80, 40) for u in uses]
    xs = [r[0] for r in allr] + [r[0] + r[2] for r in allr]; ys = [r[1] for r in allr] + [r[1] + r[3] for r in allr]
    minx, maxx, miny, maxy = min(xs) - 40, max(xs) + 40, min(ys) - 40, max(ys) + 40
    s = wmax / (maxx - minx); H = (maxy - miny) * s
    T = lambda x, y: (x0 + (x - minx) * s, y0 + 36 + (y - miny) * s)
    sc.rect(x0 - 6, y0 - 8, wmax + 12, 36 + H + 14 * len(hint) + 22, fill="#fbfaf6", stroke="#c9c5b8", sw=1.2, rx=6)
    sc.text(x0 + 2, y0 + 8, title, 15, bold=True, anchor="start"); sc.text(x0 + 2, y0 + 26, sub, 11, fill=SUB, anchor="start")
    for (x, y, w, h) in walk:
        a = T(x - 14, y - 14); sc.rect(a[0], a[1], (w + 28) * s, (h + 28) * s, fill=WALL)
    for (x, y, w, h) in walk:
        a = T(x, y); sc.rect(a[0], a[1], w * s, h * s, fill=FLOOR)
    for (x, y, w, h) in block:
        a = T(x, y); sc.rect(a[0], a[1], w * s, h * s, fill=FURN_F, stroke=FURN_S, sw=1, rx=2)
    for (sx, sy) in seats:
        a = T(sx, sy); sc.circle(a[0], a[1], 3.5, fill=SEAT, stroke=FURN_S, sw=1)
    for (label, gate) in doors:
        a = T(gate[0], gate[1]); sc.rect(a[0], a[1], gate[2] * s, gate[3] * s, fill=DOOR_F, stroke=DOOR_S, sw=1.2)
        sc.text(a[0] + gate[2] * s / 2, a[1] + gate[3] * s / 2, label, 9, bold=True, fill=DOOR_S)
    for (ux, uy, label) in uses:
        a = T(ux, uy); sc.circle(a[0], a[1], 5.5, fill=USE_F, stroke=USE_S, sw=1.6)
        sc.text(a[0], a[1] - 11, label, 10, bold=True, fill=INK)
    for i, line in enumerate(hint): sc.text(x0 + 2, y0 + 36 + H + 10 + i * 14, line, 10.5, fill=SUB, anchor="start")
    return 36 + H + 14 * len(hint) + 22


def build(show_collision=False):
    S = 1.0
    PX0, PY0 = 60, 40          # hub world px at the plan's top-left
    OX, OY = 52, 100           # where that lands on the canvas
    T = lambda x, y: (OX + (x - PX0) * S, OY + (y - PY0) * S)
    W = OUT_W
    sc = Scene(W, 2060)
    sc.text(26, 28, "NEVER DIE IN VAIN  -  LOBBY FLOORPLAN (planning draft)", 26, bold=True, anchor="start")
    sc.text(26, 58, "The ORIGINAL HUB, top-down: one room, five doors, as it stood before the continuous lobby. Units are game world pixels (hub.png, 1536 x 1024; a pilot is 28 px wide; walking pace 150 px/s).", 13.5, fill=SUB, anchor="start")
    sc.text(26, 76, "Nothing here changes the game: it is the proposal to review before the lobby is rebuilt.  Axis numbers are world coordinates.", 13.5, fill=SUB, anchor="start")
    build_hub(sc, T, S, show_collision)
    for gx in range(100, 1501, 200): sc.text(T(gx, 0)[0], OY - 6, str(gx), 10, fill="#9aa0ae")
    for gy in range(200, 1001, 200): sc.text(OX - 4, T(0, gy)[1], str(gy), 10, fill="#9aa0ae", anchor="end")
    # scale bar
    bx, by = T(100, 1022)
    sc.rect(bx, by, 100 * S, 7, fill=INK); sc.rect(bx + 100 * S, by, 100 * S, 7, fill="#ffffff", stroke=INK, sw=1.2); sc.rect(bx + 200 * S, by, 100 * S, 7, fill=INK)
    sc.text(bx, by + 20, "0", 11); sc.text(bx + 100 * S, by + 20, "100", 11); sc.text(bx + 300 * S, by + 20, "300 px", 11)
    sc.circle(bx + 420 * S, by + 4, 14 * S, fill=SEAT, stroke=FURN_S, sw=1.2)
    sc.text(bx + 445 * S, by + 4, "= one pilot's footprint (radius 14, 28 px wide)", 12, anchor="start", fill=SUB)

    # right column: legend
    LX = 1500; ly = 104
    sc.text(LX, ly, "LEGEND", 17, bold=True, anchor="start"); ly += 28
    def key(kind, label, sub=None):
        nonlocal ly
        if kind == "use": sc.rect(LX, ly - 9, 30, 18, fill=USE_F, stroke=USE_S, sw=2, rx=3)
        elif kind == "new": sc.rect(LX, ly - 9, 30, 18, fill=NEW_F, stroke=NEW_S, sw=2, rx=3, dash=(6, 3))
        elif kind == "furn": sc.rect(LX, ly - 9, 30, 18, fill=FURN_F, stroke=FURN_S, sw=1.5, rx=3)
        elif kind == "seat": sc.circle(LX + 15, ly, 7, fill=SEAT, stroke=FURN_S, sw=1.2); sc.line(LX + 15, ly - 7, LX + 15, ly - 17, stroke=FURN_S, sw=2.4)
        elif kind == "door": sc.rect(LX, ly - 8, 30, 16, fill=DOOR_F, stroke=DOOR_S, sw=1.6); sc.line(LX, ly - 8, LX, ly + 8, stroke=DOOR_S, sw=3)
        elif kind == "wall": sc.rect(LX, ly - 9, 30, 18, fill=WALL)
        elif kind == "floor": sc.rect(LX, ly - 9, 30, 18, fill=FLOOR, stroke="#9aa0ae", sw=1.2)
        elif kind == "rug": sc.rect(LX, ly - 9, 30, 18, stroke="#d9b45a", sw=1.5, dash=(6, 4))
        elif kind == "lamp": sc.circle(LX + 15, ly, 7, fill="#ffe9a8", stroke="#b38a00", sw=1.3)
        elif kind == "plant": sc.circle(LX + 15, ly, 9, fill="#cfe8c9", stroke="#4f8a45", sw=1.5)
        elif kind == "spawn": sc.line(LX + 8, ly, LX + 22, ly, stroke="#8a909c", sw=1.5); sc.line(LX + 15, ly - 7, LX + 15, ly + 7, stroke="#8a909c", sw=1.5)
        sc.text(LX + 42, ly - (6 if sub else 0), label, 13.5, bold=True, anchor="start")
        if sub: sc.text(LX + 42, ly + 9, sub, 11, fill=SUB, anchor="start")
        ly += 36 if sub else 28
    key("wall", "Wall"); key("floor", "Walkable floor", "the code's walk rects")
    key("door", "Door", "label + where it leads; arc = the leaf's swing")
    key("furn", "Furniture", "outline; blocks walking")
    key("use", "Interactable (kept)", "has an E prompt in the game today")
    key("new", "PROPOSED spot", "new or moved: dashed teal")
    key("seat", "Seat 0-16", "tick = the way the sitter faces")
    key("rug", "Painted floor zone", "the yellow lines of hub.png")
    key("lamp", "Wall lamp"); key("plant", "Plant"); key("spawn", "Arrival point", "8 spawn points (by slot)")
    ly += 10
    sc.text(LX, ly, "THE HUB IN NUMBERS", 15, bold=True, anchor="start"); ly += 24
    for t in ["Floor: two walk rects, 920 x 610 at (300,190)", "and 1310 x 300 at (115,500): a cross shape,", "about 1310 x 610 px across the wide arm",
              "5 exits: BRIEFING, QUARTERS, C.O. OFFICE,", "HALL OF HEROES doors + the HANGAR stairs",
              "17 seats: 12 at the mess table, 5 sofa corner", "Kept: MISSION BOARD, MISSION WATCH, ARCHIVE,", "BETA-BASH cards, PEEPMASTER",
              "Proposed: WARDROBE terminal, NE nook", "Parked: the list below the plan"]:
        sc.text(LX, ly, t, 12.5, anchor="start"); ly += 18

    # rooms behind the doors
    ry = 1158; hs = []
    sc.text(26, ry - 28, "ROOMS BEHIND THE DOORS  (each its own area as before the continuous lobby; auto-scaled, not to the plan's scale; yellow = interactable, grey dots = seats)", 16, bold=True, anchor="start")
    cw = 296; gap = 26; cx = 26
    ROOM_X = [190, 346, 507, 672, 833, 997, 1157, 1322]
    hs.append(room_card(sc, cx, ry, cw, "QUARTERS corridor", "restore from 8ae44da4^ (quarters.png)",
        [(108, 375, 1320, 450)],
        [(218, 765, 130, 65), (363, 718, 170, 122), (547, 748, 38, 82), (607, 742, 153, 88), (765, 752, 65, 88), (835, 762, 97, 78), (948, 766, 120, 64), (1088, 742, 142, 88), (1242, 752, 73, 88)],
        [(255, 795), (315, 795), (978, 797), (1038, 797)],
        [(str(i + 1), (x - 32, 300, 64, 80)) for i, x in enumerate(ROOM_X)] + [("hub", (1405, 606, 75, 96)), ("wash", (50, 606, 75, 96))],
        [(162, 764, "WARDROBE")], ["8 bedroom doors: claim / occupied / sealed", "2 benches (4 seats); WARDROBE at the lockers", "side doors: east = hub, west = washroom"]))
    cx += cw + gap
    hs.append(room_card(sc, cx, ry, cw, "BRIEFING room", "through the BRIEFING door",
        [(300, 395, 950, 455)], [(1075, 320, 125, 140), (270, 700, 80, 150), (1190, 700, 80, 150)],
        [(540, 560), (685, 560), (850, 560), (995, 560), (545, 690), (685, 690), (850, 690), (990, 690)],
        [("hub", (720, 845, 90, 105))], [(1135, 352, "podium")], ["8 chairs: the sortie flight sits here", "R ready, projector briefing, X cancels"]))
    cx += cw + gap
    hs.append(room_card(sc, cx, ry, cw, "C.O. OFFICE", "through the C.O. OFFICE door",
        [(240, 280, 1120, 520)], [(200, 200, 105, 290), (175, 390, 70, 410), (315, 140, 70, 150), (1150, 195, 60, 100), (555, 310, 362, 190), (1210, 310, 150, 340), (1000, 618, 75, 155), (1125, 580, 115, 225)],
        [(1158, 670), (1158, 740)], [("hub", (692, 770, 88, 110))], [(752, 318, "Kurenai")], ["Captain Kurenai at her desk (talk)", "sofa corner, 2 seats"]))
    cx += cw + gap
    hs.append(room_card(sc, cx, ry, cw, "HALL OF HEROES", "through the HALL OF HEROES door",
        [(200, 525, 1140, 250)], [(615, 565, 310, 70)], [(700, 613), (770, 613), (840, 613)],
        [("hub", (705, 770, 135, 140))], [(770, 540, "wall of names")], ["the fallen's plaques; a bench of 3 seats"]))
    cx += cw + gap
    hs.append(room_card(sc, cx, ry, cw, "HANGAR", "down the HANGAR stairs",
        [(255, 560, 1030, 235), (690, 780, 160, 130), (240, 905, 1060, 45), (610, 280, 320, 290)], [(700, 380, 140, 190), (395, 690, 100, 85), (1035, 695, 100, 75)],
        [], [("hub", (700, 900, 140, 95))], [(1035, 925, "TSF terminal"), (770, 575, "bay")], ["your TSF on display; paint terminal"]))
    cx += cw + gap
    hs.append(room_card(sc, cx, ry, 230, "BEDROOM (x8)", "through a claimed door",
        [(360, 240, 273, 216)], [(429, 243, 138, 102), (576, 168, 57, 171)], [], [("out", (430, 452, 58, 98))],
        [(498, 360, "desk")], ["record pinboard, medals, panel"]))

    # parked legend
    py = int(ry + max(hs) + 60)
    sc.rect(20, py - 22, W - 40, 470, fill="#efeee9", stroke="#c9c5b8", sw=1.2, rx=8)
    sc.text(36, py, "PARKED FOR NOW  (not on the plan: out of the lobby until they have a home)", 19, bold=True, anchor="start", fill=OLD_S)
    cols = [
        ("Rec areas (lobby v2 hall)", ["Pool table  (8-ball, 1v1 / 2v2, bots)", "Dance floor  (moves, NPC dancers)", "Jukebox  (music picker; ex-hub spot: NE nook)", "TV unit + rec couch  (seats 28-30)", "Rec armchair  (seat 31)", "Darts board", "Arcade cabinet STAR GUARDIAN '86", "Cue rack"]),
        ("Kitchen and bath", ["Kitchen run  (counters, fridge, hob)", "Breakfast bar + 3 stools  (seats 32-34)", "Bath block: 5 showers, 4 locking stalls,", "~basins + mirror, soaking tub, 3 wash stools", "Old washroom  (original, off the quarters", "~corridor's west side door)", "Online seat values 1000+ / 1100+ (shower, stall)"]),
        ("Classroom and corridors", ["Classroom (old lecture hall): 15 desks,", "~lectern + big screen (LectureProjector),", "~3 ARCHIVE lore terminals", "West corridor, Barracks spine,", "~Captain's corridor  (lobby v2 hallways)", "STORES door  (the v2 QUARTERS door)"]),
        ("Lobby v1 / v2 plumbing", ["Lobby v1: dorm / rec / lecture strips", "~(lobby.png, lobby_fronts.json)", "Lobby v2: lobby_v2.json, LoungeLobby zones,", "~LoungeNav JUMP links, camera regions", "LoungeFixtures, DanceFloor, PoolGame,", "~LectureProjector scripts: left in the repo, unplaced"]),
    ]
    cx = 36
    for (title, items) in cols:
        sc.text(cx, py + 36, title, 15, bold=True, anchor="start")
        for i, t in enumerate(items):
            sub = t.startswith("~")
            if not sub: sc.circle(cx + 6, py + 64 + i * 21, 4, fill=OLD_F, stroke=OLD_S, sw=1.2)
            sc.text(cx + 18, py + 64 + i * 21, t.lstrip("~").strip() if not sub else "   " + t.lstrip("~").strip(), 12.5, anchor="start", fill=INK if not sub else SUB)
        cx += 470
    fy = py + 262
    sc.text(36, fy, "GAMEPLAY-CRITICAL IF DROPPED OR MOVED  (details and the rest of the list: docs/lounge_floorplan.md)", 15, bold=True, anchor="start", fill=WARN)
    flags = ["1  QUARTERS / bedrooms: claiming a room, the nameplates and the sealed memorial doors lived in the quarters area, which the lobby absorbed -> restore the area and its code.",
             "2  LoungeRoster.SEATS names seats 29/31/33/34/37/46 (couch, armchair, bar, classroom): only the hub's 17 exist, so fewer roster pilots are seen.",
             "3  Captain Kurenai's lounge route (lounge_captain.gd) starts in the v2 corridor coordinates: the hub route from the C.O. door must come back.",
             "4  NET_PROTOCOL: coordinates and area codes move again (a new number, 42); the shower / stall seat values and the 'proj', pl_*, dnpc messages go silent.",
             "5  The jukebox is the only lobby music picker; bug_note.gd snapshots the jukebox / wardrobe / PEEPMASTER nodes; lounge_lobby_test.gd, lobby_mp_test.sh, dance_mp_test.sh, pool_test.sh assume v2.",
             "6  The WARDROBE terminal (cosmetics; reward strip says 'in the barracks') needs a home: the quarters corridor (as it was) or the proposed NE nook."]
    for i, t in enumerate(flags): sc.text(36, fy + 28 + i * 21, t, 12.5, anchor="start")
    sc.h = int(fy + 28 + len(flags) * 21 + 40)
    return sc


def underlay(sc_args, out):
    """Scratch check: the hub plan's geometry drawn over assets/lounge/hub.png (hub px, 1:1)."""
    im = Image.open(os.path.join(ROOT, "assets", "lounge", "hub.png")).convert("RGB")
    sc = Scene(im.width, im.height)
    build_hub(sc, lambda x, y: (x, y), 1.0, True)
    over = sc.raster(1).convert("RGBA")
    base = im.convert("RGBA")
    mask = Image.blend(Image.new("RGBA", im.size, (0, 0, 0, 0)), over, 1.0)
    Image.blend(base, over, 0.45).convert("RGB").save(out)


if __name__ == "__main__":
    if "--underlay" in sys.argv:
        underlay(None, sys.argv[sys.argv.index("--underlay") + 1]); sys.exit(0)
    sc = build("--collision" in sys.argv)
    docs = os.path.join(ROOT, "docs"); os.makedirs(docs, exist_ok=True)
    with open(os.path.join(docs, "lounge_floorplan.svg"), "w", encoding="utf-8") as f: f.write(sc.svg())
    im = sc.raster(2)
    im.save(os.path.join(docs, "lounge_floorplan.png"), optimize=True)
    print("wrote docs/lounge_floorplan.svg and .png", im.size)
