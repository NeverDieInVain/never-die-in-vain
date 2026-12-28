#!/usr/bin/env python3
"""Regenerates docs/lobby_redesign/option_A..D.png, overview.png and option_C2.png (the Developer's pick,
revised: one floor, no rail, nothing in front of the board, signage) and option_C3.png (C2 pared back to
purposeful zones, standing spots, side doors edge-on) and option_H.png (the original hub scaled up, the Developer's
direction after C3; a hub.png inset beside it) and option_H2.png (H with the old-style PEEPMASTER, a new pool
table with its cue room, the watch beside the board) and option_H3.png (the TV lounge in the bottom-left corner,
every seat facing the TV, the jukebox in the rec corner) and option_H3b.png (H3 with its unrequested changes
reverted; every revised sheet shows a CHANGED THIS ROUND box from diff()) and option_H3c.png (H3b minus the two
floor arrows at the HALL OF HEROES and HANGAR exits): schematic floorplan options for
the NEW CENTRAL LOBBY (the Developer's full lobby redesign, 2026-10-16; PHASE 1, planning only: nothing in
the game reads these).

    python tools/lobby_redesign.py            # writes the five PNGs, prints the metrics (markdown) and checks
    python tools/lobby_redesign.py --grid     # also dots every walkable cell of the pathfinding grid (debug)

Units are game world px, as docs/lounge_floorplan.md: a pilot is 28 px wide (radius 14), walks 150 px/s,
runs 270 px/s. The camera shows about 950 x 530 px of the world at its 1.35 zoom.

The Developer's rules these plans are built to (2026-10-16), and the checks that enforce them:
  * BOTTOM-SIDE READABILITY: no interactable against a south wall (check_south); south walls are low
    cutaway rims; south exits are open floor thresholds; seats face south or sideways where they can
    (faces shown, counted).
  * WALKABILITY: furniture COLLISION is a rectangle 6 px inside the art's footprint (COLL_INSET); gaps
    between pieces, and between a piece and a wall, are either flush (0) or at least 3 pilots wide
    (84 px). The PINCH check finds every walkable spot narrower than that (a morphological opening of
    the free floor by a 42 px radius) away from the seats' own sockets; the COMFORT check walks every
    door, threshold and interactable from the arrival point along 84 px-wide space only.
Walking distances are measured: the floor, walls, holes and collision rects are rasterised on an 8 px
grid, eroded by the pilot's radius, and shortest 8-way paths found with Dijkstra (scipy); the drawn
routes are those paths, string-pulled.

Reuses the Scene renderer, palette and room_card() of tools/lounge_floorplan.py. Needs Pillow, numpy, scipy.
"""
import math, os, sys
import numpy as np
from scipy import ndimage
from scipy.sparse import csr_matrix
from scipy.sparse.csgraph import dijkstra

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from lounge_floorplan import (Scene, room_card, BG, INK, SUB, WALL, FLOOR, GRID, FURN_F, FURN_S, SEAT, DOOR_F, DOOR_S,  # noqa: E402
                              USE_F, USE_S, NEW_F, NEW_S, OLD_S, WARN)

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "docs", "lobby_redesign")
WALK, RUN, R_PILOT, CELL = 150.0, 270.0, 14, 8
COMFORT = 84          # 3 pilots: the narrowest gap allowed between pieces of furniture / walls
COLL_INSET = 6        # collision rect inside the art footprint
TRIG_PAD = 25         # door / threshold triggers this much wider than the opening, each side
USE_R = 80            # the interaction radius drawn round every E point
GLASS = "#9cc7e0"; GARDEN_F = "#d7ecd0"; ZONE = "#d9b45a"; ROUTE_K = "#c2185b"; ROUTE_W = "#1e6fd9"; ROUTE_A = "#2e7d32"
FUT_F = "#eceae4"; FUT_S = "#9a9488"; RIM = "#8d95a8"; COLL = "#d23c3c"; WALKL = "#2f9e57"; PINCH = "#ff2d2d"

N_, S_, E_, W_ = 0.0, math.pi, -math.pi / 2, math.pi / 2  # facing angles as the game stores them: vector (-sin a, -cos a)


def face_out(cx, cy, x, y):
    return math.atan2(-(x - cx), -(y - cy))


def fvec(a): return (-math.sin(a), -math.cos(a))


# ---------------------------------------------------------------- the plan model
class Plan:
    def __init__(s, key, name, tagline):
        s.key, s.name, s.tagline = key, name, tagline
        s.floor, s.wall, s.walk_polys = [], [], []   # floor rows; wall mass; the walk area's outline(s) for the overlay
        s.holes = []      # (rect, kind, label): non-walkable inner areas (the glass courtyard); collision = rect grown by 16
        s.blocks = []     # (art rect, label, kind): kind furn | use | new | plant | island
        s.decor = []      # (rect, label): drawn, not blocking (chairs, wall maps)
        s.seats = []      # (x, y, angle, group)
        s.doors = []      # dict(id, label, to, side, c, w, kind)  kind: room | entrance | future
        s.uses = []       # (x, y, label, kind)
        s.zones, s.plants, s.lamps, s.spawns, s.rails = [], [], [], [], []
        s.routes = {}
        s.south_cut = None  # wall below this y faces away from the camera: drawn as a low rim
        s.read_notes, s.walk_notes = [], []
        s.signs = []        # (x, y, w, h, text, colour, kind): lit sign plates; kind wall | blade | floor
        s.floor_marks = []  # (x, y, dir, text): painted wayfinding arrows; dir N | S | E | W
        s.third = None      # (title, items): replaces FOR / AGAINST on the sheet
        s.stands = []       # (x, y, kind): standing / idle spots for roster pilots (not seats)
        s.side_edge = False # draw east / west doors edge-on (an opening in the wall's top edge), never a leaf
        s.rim_spans = []    # (x0, x1, y): south-facing wall runs drawn as low rims (plans with corridors)
        s.areas = []        # (rect, label): named walked areas (the lobby, the corridors) for the plan
        s.inset = None      # path of a reference image drawn beside the plan (option H: the original hub.png)
        s.keep_clear = []   # (rect, label): play space that must stay free of collision (the pool table's cue room)
        s.tv_at = None      # the TV screen's centre: TV seats must face it (checked; sight lines drawn)
        s.route3 = None     # (from door, to door, legend text): replaces 'arrival -> hangar' as the third measured route
        s.south_slides = False  # draw the south exits' sliding door panels in the rim (H3)
        s.prev_fn = None    # the previous revision's builder: the sheet's CHANGED THIS ROUND box is diff(prev, this)

    def furn(s, x, y, w, h, label=None, kind="furn"):
        s.blocks.append(((x, y, w, h), label, kind))

    def sofa(s, x, y, n, face, group, label=None, depth=75):
        L = 50 * n + 40
        if face in (S_, N_):
            s.furn(x, y, L, depth, label)
            sy = y + depth - 13 if face == S_ else y + 13
            for i in range(n): s.seats.append((x + 45 + 50 * i, sy, face, group))
        else:
            s.furn(x, y, depth, L, label)
            sx = x + depth - 13 if face == E_ else x + 13
            for i in range(n): s.seats.append((sx, y + 45 + 50 * i, face, group))

    def bench(s, x, y, n, face, group, label=None):
        s.sofa(x, y, n, face, group, label, depth=40)

    def armchair(s, cx, cy, face, group):
        s.furn(cx - 33, cy - 33, 66, 66)
        fx, fy = fvec(face)
        s.seats.append((cx - fx * 12, cy - fy * 12, face, group))

    def card_table(s, cx, cy, group, cards=False):
        """A BETA-BASH table: 3 chairs (west, north, east). No south chair, so nobody sits with their back to the camera."""
        s.furn(cx - 50, cy - 50, 100, 100, "BETA-BASH" if cards else "cards", "use" if cards else "furn")
        for (dx, dy, a) in [(0, -75, S_), (-75, 0, E_), (75, 0, W_)]:
            s.decor.append(((cx + dx - 20, cy + dy - 20, 40, 40), None))
            s.seats.append((cx + dx, cy + dy, a, group))

    def terminal(s, x, y, w, h, label, use, kind="use"):
        s.furn(x, y, w, h, label, kind)
        s.uses.append((use[0], use[1], label, kind))

    def island(s, x, y, w, h, label, use):
        """A free-standing unit in the room whose front faces SOUTH (towards the camera); used from below."""
        s.furn(x, y, w, h, label, "use")
        s.uses.append((use[0], use[1], label, "use"))

    def door(s, did, label, to, side, c, w=110, kind="room", line=None, where=None):
        s.doors.append(dict(id=did, label=label, to=to, side=side, c=c, w=w, kind=kind, line=line, where=where))

    def bounds(s):
        xs = [r[0] for r in s.wall] + [r[0] + r[2] for r in s.wall]
        ys = [r[1] for r in s.wall] + [r[1] + r[3] for r in s.wall]
        return min(xs), min(ys), max(xs), max(ys) + 30

    def floor_bounds(s):
        return (min(r[0] for r in s.floor), min(r[1] for r in s.floor),
                max(r[0] + r[2] for r in s.floor), max(r[1] + r[3] for r in s.floor))

    def door_line(s, d):
        x0, y0, x1, y1 = s.floor_bounds()
        side = d["side"]
        if d.get("line") is not None:  # a door on a corridor's wall
            L = d["line"]
            return L, {"N": (d["c"], L + 30), "S": (d["c"], L - 20), "W": (L + 30, d["c"]), "E": (L - 30, d["c"])}[side]
        if side == "N": return y0, (d["c"], y0 + 30)
        if side == "S": return y1, (d["c"], y1 - 20)
        if side == "W": return x0, (x0 + 30, d["c"])
        return x1, (x1 - 30, d["c"])

    def trigger(s, d):
        """The door's trigger rect: wider than the opening by TRIG_PAD each side; a threshold triggers on the floor mark."""
        line, _ = s.door_line(d)
        w = d["w"] + 2 * TRIG_PAD; c = d["c"]
        if d["side"] == "N": return (c - w / 2, line, w, 60)
        if d["side"] == "S": return (c - w / 2, line - 70, w, 70)
        if d["side"] == "W": return (line, c - w / 2, 60, w)
        return (line - 60, c - w / 2, 60, w)

    def coll(s):
        """Collision rects: each furniture footprint inset by COLL_INSET; rails as drawn; holes + their glass."""
        out = []
        for (r, _, kind) in s.blocks:
            i = COLL_INSET if min(r[2], r[3]) > 30 else 2
            out.append((r[0] + i, r[1] + i, r[2] - 2 * i, r[3] - 2 * i))
        out += list(s.rails)
        out += [(r[0] - 16, r[1] - 16, r[2] + 32, r[3] + 32) for (r, _, _) in s.holes]
        return out


def octagon_rows(x0, y0, x1, y1, c, step=6):
    rows, y = [], y0
    while y < y1:
        yc = y + step / 2
        inset = max(0.0, c - (yc - y0), c - (y1 - yc))
        rows.append((x0 + inset, y, (x1 - x0) - 2 * inset, min(step, y1 - y)))
        y += step
    return rows


def rect_walls(rects, t=32):
    return [(x - t, y - t, w + 2 * t, h + 2 * t) for (x, y, w, h) in rects]


def rect_poly(x, y, w, h): return [(x, y), (x + w, y), (x + w, y + h), (x, y + h)]


# ---------------------------------------------------------------- OPTION A: the ATRIUM (octagon)
def option_a():
    p = Plan("A", "THE ATRIUM", "One octagonal hall: every door on its rim, a planter well with a half-ring bench at the heart")
    X0, Y0, X1, Y1, C = 100, 100, 1900, 1400, 300
    p.floor = octagon_rows(X0, Y0, X1, Y1, C)
    p.wall = octagon_rows(X0 - 32, Y0 - 32, X1 + 32, Y1 + 32, C + 13)
    p.walk_polys = [[(X0 + C, Y0), (X1 - C, Y0), (X1, Y0 + C), (X1, Y1 - C), (X1 - C, Y1), (X0 + C, Y1), (X0, Y1 - C), (X0, Y0 + C)]]
    p.south_cut = Y1 - C  # the two south chamfers and the south wall face away from the camera: rims
    p.door("briefing", "BRIEFING", "Briefing room", "N", 1000, 120)
    p.door("office", "C.O. OFFICE", "Capt. Kurenai's office", "E", 520)
    p.door("hangar", "HANGAR", "Hangar (your TSF)", "E", 980, 160)
    p.door("hall", "HALL OF HEROES", "Wall of names", "W", 520)
    p.door("quarters", "QUARTERS", "Bedrooms corridor", "W", 980)
    p.door("entrance", "MAIN ENTRANCE", "Arrivals: the bus stop", "S", 1000, 170, "entrance")
    p.door("rec", "REC ROOM", "later (taped off)", "S", 600, 110, "future")
    p.door("classroom", "CLASSROOM", "later (taped off)", "S", 1400, 110, "future")
    # ops: the north wall (fronts face the camera)
    p.terminal(480, 100, 60, 60, "WATCH", (510, 200))
    p.decor.append(((640, 100, 250, 18), "wall map"))
    p.terminal(700, 100, 130, 75, "BOARD", (765, 215))
    p.terminal(1130, 100, 230, 110, "ARCHIVE", (1245, 255))
    p.terminal(1470, 100, 60, 60, "RECRUIT", (1500, 200), "new")
    p.bench(560, 250, 3, E_, "ready"); p.bench(860, 250, 3, W_, "ready")   # side-on, flanking the board
    # the heart: a planter well with a half-ring bench on its south side (5 seats facing out: faces to the camera)
    p.furn(870, 630, 260, 250, "planter well", "plant")
    for i in range(5):
        a = i * math.pi / 4  # 0 = east .. pi = west, through south (y down)
        x, y = 1000 + 128 * math.cos(a), 755 + 128 * math.sin(a)
        p.seats.append((x, y, face_out(1000, 755, x, y), "ring"))
    p.zones.append(((780, 530, 440, 440), "THE WELL", (1000, 555)))
    # NW: a window sofa
    p.sofa(250, 330, 3, S_, "nw")
    # SW: the lounge pit (social, by the quarters)
    p.sofa(305, 880, 3, E_, "pit")
    p.sofa(470, 800, 3, S_, "pit")
    p.furn(470, 960, 130, 90, "table")
    p.armchair(740, 1005, W_, "pit")
    p.zones.append(((285, 780, 500, 330), "LOUNGE PIT", (540, 1095)))
    p.terminal(100, 720, 60, 90, "WARDROBE", (205, 765))
    # SE: the games corner (BETA-BASH), the jukebox island, the PEEPMASTER on the east wall
    p.card_table(1250, 1080, "cards", cards=True)
    p.card_table(1530, 1080, "cards")
    p.zones.append(((1150, 960, 480, 200), "GAMES CORNER", (1390, 1175)))
    p.island(1150, 1220, 60, 50, "JUKEBOX", (1180, 1300))
    p.terminal(1830, 720, 70, 90, "PEEP", (1785, 765))
    p.plants += [(240, 240), (1760, 240), (920, 140), (1080, 140), (130, 650), (1870, 650)]
    p.lamps += [(560, 100), (1440, 100), (100, 400), (100, 1100), (1900, 400), (1900, 1100)]
    p.spawns = [(1000, 1300), (930, 1270), (1070, 1270), (880, 1210), (1120, 1210), (1000, 1210), (930, 1150), (1070, 1150)]
    p.pros = ["Every door is on the rim: from the well, no door is more than ~6 s walk", "A strong, memorable heart (the well) and open sightlines across the hall",
              "Ops (board, briefing, archive) north; social south; clear compass to learn"]
    p.cons = ["The biggest floor of the four (~4 screens at the 1.35 zoom)", "Chamfered walls: 4 diagonal wall runs in the pixel-art kit (stair-stepped)",
              "Half-ring seats face diagonals (8-way sitting chibis, or snap to 4); 28 seats, 4 short of the worst case"]
    p.read_notes = ["South wall and both south chamfers are low rims; the MAIN ENTRANCE and the two taped-off later doors are open floor thresholds",
                    "Nothing used against a south wall: board, watch, archive, recruit on the north wall; wardrobe, PEEPMASTER side-on on west / east; the jukebox a free-standing island, front to the camera",
                    "The well's bench is a half ring on its south side, seats facing out (towards the camera); the ready benches sit side-on"]
    return p


# ---------------------------------------------------------------- OPTION B: the CONCOURSE
def option_b():
    p = Plan("B", "THE CONCOURSE", "A long west-east hall like a station: arrive at one end, the hangar at the other, the day's path in a line")
    X0, Y0, X1, Y1 = 100, 300, 2600, 1020
    p.floor = [(X0, Y0, X1 - X0, Y1 - Y0)]
    p.wall = rect_walls(p.floor)
    p.walk_polys = [rect_poly(*p.floor[0])]
    p.south_cut = Y1
    p.zones.append(((100, 625, 2500, 100), "THE AISLE (kept clear)", (1300, 640)))
    p.door("entrance", "MAIN ENTRANCE", "Arrivals: the bus stop", "W", 675, 170, "entrance")
    p.door("hangar", "HANGAR", "Hangar (your TSF)", "E", 675, 180)
    p.door("quarters", "QUARTERS", "Bedrooms corridor", "N", 420)
    p.door("rec", "REC ROOM", "later (sealed)", "N", 1090, 110, "future")
    p.door("briefing", "BRIEFING", "Briefing room", "N", 2060, 120)
    p.door("office", "C.O. OFFICE", "Capt. Kurenai's office", "N", 2400)
    p.door("hall", "HALL OF HEROES", "Wall of names", "S", 1420, 120)
    p.door("bath", "BATH BLOCK", "later (taped off)", "S", 700, 110, "future")
    p.door("classroom", "CLASSROOM", "later (taped off)", "S", 2400, 110, "future")
    # north wall: every terminal (fronts face the camera)
    p.terminal(540, 300, 60, 60, "WARDROBE", (570, 400))
    p.terminal(700, 300, 90, 60, "PEEP", (745, 400))
    p.terminal(880, 300, 60, 60, "JUKEBOX", (910, 400))
    p.sofa(1250, 300, 3, S_, "lounge mid"); p.furn(1285, 460, 120, 60, "table")
    p.armchair(1160, 490, E_, "lounge mid"); p.armchair(1530, 490, W_, "lounge mid")
    p.terminal(1570, 300, 60, 60, "WATCH", (1600, 400))
    p.decor.append(((1680, 300, 260, 18), "wall map"))
    p.terminal(1745, 300, 130, 75, "BOARD", (1810, 415))
    p.bench(1690, 420, 3, E_, "ready"); p.bench(1890, 420, 3, W_, "ready")
    p.terminal(2540, 300, 60, 60, "RECRUIT", (2570, 400), "new")
    p.zones.append(((1560, 300, 1040, 325), "OPS END", (2240, 600)))
    # south strip: seats and islands only
    p.sofa(250, 760, 3, S_, "lounge W"); p.furn(285, 925, 120, 95, "low table")
    p.armchair(133, 987, E_, "lounge W"); p.armchair(530, 987, W_, "lounge W")
    p.card_table(900, 870, "cards", cards=True); p.card_table(1180, 870, "cards")
    p.zones.append(((805, 775, 470, 160), "GAMES", (1040, 950)))
    p.sofa(1560, 830, 3, E_, "hall nook"); p.sofa(1780, 830, 3, W_, "hall nook")
    p.island(2040, 790, 230, 90, "ARCHIVE", (2155, 950))
    p.sofa(2525, 830, 3, W_, "hangar wait")
    p.plants += [(150, 350), (2560, 980), (1990, 340), (2130, 340), (1360, 990), (1480, 990), (650, 340)]
    p.lamps += [(260, 300), (800, 300), (1400, 300), (2250, 300)]
    p.spawns = [(200, 675), (260, 640), (260, 710), (330, 610), (330, 740), (400, 640), (400, 710), (470, 675)]
    p.pros = ["The sortie path reads left to right: arrive, socialise, board, brief, hangar", "Kurenai's walk is the shortest of all (office and briefing doors neighbours)",
              "Simplest walls: one long rectangle; the camera only scrolls one way"]
    p.cons = ["Longest walks: the entrance to the hangar is ~16 s walking, ~9 s running", "The ends feel far apart; social and ops corners don't see each other",
              "Less of a 'hub' feel: a corridor with furniture, the least central of the four"]
    p.read_notes = ["The long south wall is a low rim; HALL OF HEROES and two taped-off later doors are open thresholds in it",
                    "Every wall terminal is on the north wall (wardrobe, PEEPMASTER, jukebox, watch, board, recruit); the ARCHIVE is an island in the south strip, used from below",
                    "South-strip seating is side-on (two facing sofas) or faces south; the ready benches flank the board side-on"]
    return p


# ---------------------------------------------------------------- OPTION C: OPS DECK + COMMONS
def option_c():
    p = Plan("C", "OPS DECK + COMMONS", "One rectangle, two halves: a raised duty deck (board, briefing, C.O., hangar) above a commons (seats, cards, music)")
    X0, Y0, X1, Y1 = 100, 100, 1900, 1200
    p.floor = [(X0, Y0, X1 - X0, Y1 - Y0)]
    p.wall = rect_walls(p.floor)
    p.walk_polys = [rect_poly(*p.floor[0])]
    p.south_cut = Y1
    p.rails = [(520, 435, 330, 16), (1150, 435, 330, 16)]  # the deck's edge: a low rail, three wide openings, one step down
    p.zones.append(((100, 100, 1800, 335), "OPS DECK  (one step up)", (1000, 405)))
    p.zones.append(((100, 451, 1800, 749), "COMMONS", (1000, 560)))
    p.door("hall", "HALL OF HEROES", "Wall of names", "W", 300)
    p.door("briefing", "BRIEFING", "Briefing room", "N", 1000, 120)
    p.door("office", "C.O. OFFICE", "Capt. Kurenai's office", "N", 1400)
    p.door("hangar", "HANGAR", "Hangar (your TSF)", "E", 300, 160)
    p.door("quarters", "QUARTERS", "Bedrooms corridor", "W", 850)
    p.door("bath", "BATH BLOCK", "later (sealed)", "E", 850, 110, "future")
    p.door("entrance", "MAIN ENTRANCE", "Arrivals: the bus stop", "S", 1000, 170, "entrance")
    p.door("rec", "REC ROOM", "later (taped off)", "S", 450, 110, "future")
    p.door("classroom", "CLASSROOM", "later (taped off)", "S", 1700, 110, "future")
    # the deck: everything on the north wall, fronts to the camera
    p.terminal(100, 100, 70, 60, "WATCH", (180, 195))
    p.decor.append(((420, 100, 280, 18), "wall map"))
    p.terminal(495, 100, 130, 75, "BOARD", (560, 215))
    p.terminal(1170, 100, 60, 60, "RECRUIT", (1200, 200), "new")
    p.terminal(1560, 100, 240, 110, "ARCHIVE", (1680, 255))
    p.bench(300, 210, 2, E_, "ready"); p.bench(780, 210, 2, W_, "ready")   # side-on, flanking the board
    # commons: benches with their backs to the rail, facing the plaza (and the camera)
    p.bench(540, 451, 4, S_, "rail"); p.bench(1170, 451, 4, S_, "rail")
    # west: the lounge pit by the quarters, the wardrobe
    p.sofa(235, 600, 3, E_, "pit")
    p.sofa(400, 580, 3, S_, "pit")
    p.furn(400, 745, 140, 90, "table")
    p.armchair(665, 790, W_, "pit")
    p.zones.append(((215, 560, 500, 300), "LOUNGE PIT", (465, 875)))
    p.terminal(100, 1000, 60, 80, "WARDROBE", (205, 1040))
    p.island(800, 880, 60, 50, "JUKEBOX", (830, 965))
    # east: the games corner (BETA-BASH), the PEEPMASTER side-on, lounge 2
    p.card_table(1300, 700, "cards", cards=True); p.card_table(1580, 700, "cards")
    p.zones.append(((1205, 600, 510, 160), "GAMES CORNER", (1440, 775)))
    p.terminal(1830, 600, 70, 90, "PEEP", (1785, 645))
    p.sofa(1450, 900, 3, S_, "lounge E"); p.furn(1485, 1105, 120, 95, "low table")
    p.sofa(1825, 1010, 3, W_, "lounge E"); p.armchair(1360, 1167, E_, "lounge E")
    p.plants += [(505, 443), (865, 443), (1135, 443), (1495, 443), (930, 140), (1070, 140), (1850, 150)]
    p.lamps += [(360, 100), (800, 100), (1300, 100), (100, 600), (100, 1100), (1900, 600), (1900, 1100)]
    p.spawns = [(1000, 1100), (930, 1070), (1070, 1070), (880, 1010), (1120, 1010), (1000, 1010), (930, 950), (1070, 950)]
    p.pros = ["Short walks: every door within ~8 s walk of the arrival point; the deck is one straight line (hall, board, briefing, C.O., hangar)",
              "Duty and downtime split one step apart: the wing gathers on the deck, everyone else stays below; the briefing call reads at a glance",
              "Kurenai's walk is short and in full view (office to briefing along the deck)",
              "Plain rectangle: the cheapest top-down art to match hub.png (straight walls, a deck tile, a commons tile, a rail)"]
    p.cons = ["Closest in feel to the old hub (one big room), so the 'new' is in the zoning more than the shape",
              "Two levels need a clear step / rail edge in the art so the deck reads", "The deck is busy: 4 doors and 4 terminals on one strip"]
    p.read_notes = ["The south wall is a low rim; MAIN ENTRANCE (centre) and two taped-off later doors are open thresholds",
                    "All duty terminals on the deck's north wall; the wardrobe and PEEPMASTER side-on (west / east walls); the jukebox a free-standing island by the plaza, front to the camera",
                    "Rail benches and the pit's long sofa face south; the rest sit side-on; card tables have no south chair"]
    return p


# ---------------------------------------------------------------- OPTION D: the RING (courtyard)
def option_d():
    p = Plan("D", "THE RING", "A loop round a glass-walled indoor garden: no dead ends, people circulate, quiet benches look into the garden")
    X0, Y0, X1, Y1 = 100, 100, 1900, 1300
    p.floor = [(X0, Y0, X1 - X0, Y1 - Y0)]
    p.wall = rect_walls(p.floor)
    p.holes.append(((600, 480, 800, 440), "garden", "GLASS COURTYARD GARDEN"))
    p.walk_polys = [rect_poly(100, 100, 1800, 364), rect_poly(100, 936, 1800, 364), rect_poly(100, 464, 484, 472), rect_poly(1416, 464, 484, 472)]
    p.south_cut = Y1
    p.door("hall", "HALL OF HEROES", "Wall of names", "W", 300)
    p.door("quarters", "QUARTERS", "Bedrooms corridor", "W", 900)
    p.door("briefing", "BRIEFING", "Briefing room", "N", 1000, 120)
    p.door("office", "C.O. OFFICE", "Capt. Kurenai's office", "E", 300)
    p.door("hangar", "HANGAR", "Hangar (your TSF)", "E", 900, 160)
    p.door("entrance", "MAIN ENTRANCE", "Arrivals: the bus stop", "S", 1000, 170, "entrance")
    p.door("rec", "REC ROOM", "later (taped off)", "S", 500, 110, "future")
    p.door("classroom", "CLASSROOM", "later (taped off)", "S", 1500, 110, "future")
    # north band: ops on the north wall
    p.terminal(300, 100, 60, 60, "WATCH", (330, 200))
    p.decor.append(((560, 100, 250, 18), "wall map"))
    p.terminal(620, 100, 130, 75, "BOARD", (685, 215))
    p.terminal(1200, 100, 230, 110, "ARCHIVE", (1315, 255))
    p.terminal(1550, 100, 60, 60, "RECRUIT", (1580, 200), "new")
    p.bench(480, 200, 2, E_, "ready"); p.bench(850, 200, 2, W_, "ready")
    # garden benches on the glass's NORTH side, facing south into the garden (faces to the camera)
    p.bench(690, 424, 4, S_, "garden"); p.bench(1070, 424, 4, S_, "garden")
    # west band: the lounge (two sofas side-on), the wardrobe
    p.terminal(100, 380, 60, 80, "WARDROBE", (205, 420))
    p.sofa(100, 560, 3, E_, "lounge W"); p.furn(265, 600, 120, 110, "table"); p.sofa(509, 560, 3, W_, "lounge W")
    # SW: a sofa corner
    p.sofa(100, 1010, 3, E_, "lounge SW"); p.furn(265, 1050, 90, 110, "table"); p.armchair(480, 1105, W_, "lounge SW")
    # east band: the games corner, PEEPMASTER side-on by the hangar
    p.card_table(1620, 620, "cards", cards=True); p.card_table(1620, 900, "cards")
    p.zones.append(((1500, 520, 260, 450), "GAMES", (1700, 990)))
    p.terminal(1830, 1060, 70, 90, "PEEP", (1785, 1105))
    p.island(1180, 1050, 60, 50, "JUKEBOX", (1210, 1135))
    p.plants += [(150, 150), (1850, 150), (920, 140), (1080, 140), (1850, 1250)]
    p.lamps += [(450, 100), (900, 100), (1500, 100), (100, 650), (1900, 650)]
    p.spawns = [(1000, 1200), (930, 1170), (1070, 1170), (880, 1110), (1120, 1110), (1000, 1110), (930, 1050), (1070, 1050)]
    p.pros = ["A loop: nobody ever doubles back; roster pilots and Kurenai can stroll it", "The garden is the calm centrepiece (the 'relaxing lounge' half of the game) and a sound bed",
              "Every band has a job (ops N, lounge W, games E, arrivals S): easy to learn"]
    p.cons = ["The centre can't be crossed: entrance to briefing goes round (~10 s walking, the longest but B's)", "The garden blocks sightlines in the game (the camera can't see across it)",
              "Most art: glass walls on 4 sides, the garden itself (plants, pond) and its lighting; 28 seats, 4 short"]
    p.read_notes = ["The south wall is a low rim; MAIN ENTRANCE and two taped-off later doors are open thresholds; the garden's glass is see-through, so nothing hides behind it",
                    "Ops terminals on the north wall; wardrobe and PEEPMASTER side-on; the jukebox an island facing the arrival plaza",
                    "The garden benches sit on the NORTH side of the glass facing south (into the garden and the camera); lounges are side-on"]
    return p


# ---------------------------------------------------------------- OPTION C2: the Developer's pick, revised (2026-10-16)
SIGN_COL = {"briefing": "#5fb4ff", "office": "#ffc861", "hall": "#f2e6c4", "hangar": "#ffd23f", "quarters": "#8fe39a",
            "entrance": "#ffffff", "future": "#ff7a6b"}


def option_c2():
    p = Plan("C2", "OPS + COMMONS, ONE OPEN ROOM", "Option C revised: one consistent floor, no rail or step, nothing in front of the board, every exit signed on the wall and on the floor")
    X0, Y0, X1, Y1 = 100, 100, 1900, 1200
    p.floor = [(X0, Y0, X1 - X0, Y1 - Y0)]
    p.wall = rect_walls(p.floor)
    p.walk_polys = [rect_poly(*p.floor[0])]
    p.south_cut = Y1
    p.door("hall", "HALL OF HEROES", "Wall of names", "W", 300)
    p.door("bath", "BATH BLOCK", "later (sealed)", "N", 300, 110, "future")
    p.door("briefing", "BRIEFING", "Briefing room", "N", 1000, 120)
    p.door("office", "C.O. OFFICE", "Capt. Kurenai's office", "N", 1400)
    p.door("hangar", "HANGAR", "Hangar; pilots walk back in here", "E", 300, 160)
    p.door("quarters", "QUARTERS", "Bedrooms corridor", "W", 850)
    p.door("entrance", "MAIN ENTRANCE", "Arrivals: the bus stop", "S", 1000, 170, "entrance")
    p.door("rec", "REC ROOM", "later (taped off)", "S", 450, 110, "future")
    p.door("classroom", "CLASSROOM", "later (taped off)", "S", 1700, 110, "future")
    # north wall: duty terminals, fronts to the camera; clear standing room in front of the board and the watch
    p.terminal(100, 100, 70, 60, "WATCH", (180, 195))
    p.decor.append(((420, 100, 280, 18), "wall map"))
    p.terminal(495, 100, 130, 75, "BOARD", (560, 215))
    p.terminal(1170, 100, 60, 60, "RECRUIT", (1200, 200), "new")
    p.terminal(1560, 100, 240, 110, "ARCHIVE", (1680, 255))
    p.zones.append(((380, 175, 360, 215), "BOARD: STANDING ROOM", (560, 370)))
    p.zones.append(((100, 160, 210, 150), "WATCH", (205, 290)))
    # the wing's ready sofa: free-standing, faces south, by the briefing door, NOT in front of the board
    p.sofa(1110, 300, 4, S_, "ready")
    p.zones.append(((1090, 280, 280, 115), "READY SOFA (the wing)", (1230, 410)))
    # the plaza's two long sofas, facing south over the plaza
    p.sofa(560, 470, 4, S_, "plaza"); p.sofa(1170, 470, 4, S_, "plaza")
    # west: the lounge pit by the quarters, the wardrobe
    p.sofa(235, 650, 3, E_, "pit")
    p.sofa(400, 640, 3, S_, "pit")
    p.furn(400, 805, 140, 90, "table")
    p.armchair(665, 850, W_, "pit")
    p.zones.append(((215, 620, 500, 300), "LOUNGE PIT", (465, 935)))
    p.terminal(100, 1000, 60, 80, "WARDROBE", (205, 1040))
    p.island(800, 880, 60, 50, "JUKEBOX", (830, 965))
    # east: the one BETA-BASH table, a hangar-side sofa, the PEEPMASTER, the south-east corner
    p.card_table(1450, 760, "cards", cards=True)
    p.zones.append(((1335, 660, 230, 160), "BETA-BASH", (1450, 840)))
    p.sofa(1825, 420, 3, W_, "hangar side")
    p.terminal(1830, 700, 70, 90, "PEEP", (1785, 745))
    p.sofa(1450, 900, 3, S_, "lounge E"); p.furn(1485, 1105, 120, 95, "low table")
    p.sofa(1825, 1010, 3, W_, "lounge E"); p.armchair(1360, 1167, E_, "lounge E")
    # the directory board by the entrance: a free-standing island, front to the camera
    p.island(1180, 990, 140, 36, "DIRECTORY", (1250, 1070))
    p.plants += [(930, 140), (1070, 140), (1850, 150), (880, 1160), (1120, 1160)]
    p.lamps += [(360, 100), (800, 100), (1300, 100), (100, 600), (100, 1100), (1900, 600), (1900, 1100)]
    p.spawns = [(1000, 1100), (930, 1070), (1070, 1070), (880, 1010), (1120, 1010), (1000, 1010), (930, 950), (1070, 950)]
    # signage: a lit plate for every exit
    x0, y0, x1, y1 = X0, Y0, X1, Y1
    for d in p.doors:
        col = SIGN_COL["future"] if d["kind"] == "future" else SIGN_COL[d["id"]]
        txt = d["label"] if d["kind"] != "future" else d["label"] + " - SEALED"
        tw = max(d["w"] + 20, len(txt) * 11 + 20)
        if d["side"] == "N":    # lit plate on the wall face above the door (as the hub's BRIEFING)
            p.signs.append((d["c"] - tw / 2, y0 - 31, tw, 24, txt, col, "wall"))
        elif d["side"] in ("E", "W"):  # overhanging blade sign just inside the door, facing the camera; no collision
            sx = x0 + 6 if d["side"] == "W" else x1 - 6 - tw
            p.signs.append((sx, d["c"] + d["w"] / 2 + 10, tw, 24, txt, col, "blade"))
        else:                   # south: painted on the floor, never on the rim
            p.signs.append((d["c"] - tw / 2, y1 - 80, tw, 26, txt, col, "floor"))
    # floor wayfinding at the junctions
    p.floor_marks += [(1000, 820, "N", "BRIEFING  C.O.  ARCHIVE"), (870, 1080, "W", "QUARTERS  HALL"), (1190, 790, "E", "HANGAR"),
                      (300, 470, "W", "HALL OF HEROES"), (1640, 330, "E", "HANGAR"), (380, 1050, "W", "QUARTERS"), (1000, 410, "N", "BRIEFING")]
    p.read_notes = ["One floor, no rail: the south wall is a low rim; MAIN ENTRANCE and two taped-off later doors are open thresholds, their names painted on the floor",
                    "Duty terminals on the north wall with clear standing room in front (no seats by the board); wardrobe and PEEPMASTER side-on; the jukebox and the DIRECTORY are islands facing the camera",
                    "Every seat faces south or sits side-on; the ready sofa faces south by the briefing door"]
    p.third = ("SIGNAGE + WHAT CHANGED FROM C", [
        "North doors: a lit plate on the wall face above the door (BRIEFING blue, C.O. OFFICE amber), as the hub's BRIEFING sign",
        "East / west doors: an overhanging blade sign just inside the door, facing the camera (no collision); quarters green, hall warm white, hangar hazard yellow",
        "South thresholds: the name painted on the floor inside the opening, plus chevrons; sealed doors in red 'SEALED'",
        "Floor arrows + names at the plaza, by the pit and along both walls; a DIRECTORY board island by the entrance",
        "Changed: one floor (no brown commons), no rail or step, no benches by the board (standing room instead), the wing's READY SOFA by the briefing door, one BETA-BASH table, the bath door moved to the north wall"])
    p.pros, p.cons = [], []
    return p


# ---------------------------------------------------------------- OPTION C3: C2 with purposeful zones, side doors edge-on (2026-10-16)
def option_c3():
    p = Plan("C3", "SQUARE LOBBY + TWO CORRIDORS", "A square lobby on a north-south axis (HANGAR in, BRIEFING out), a corridor each side: west to the showers and the bedroom wing, east to the C.O.'s office, the classroom and the Hall of Heroes")
    LX0, LY0, LX1, LY1 = 700, 100, 2000, 1400        # the square lobby, 1300 x 1300
    WC = (100, 640, 600, 220); EC = (2000, 640, 600, 220)  # the corridors (walked space, same instance)
    p.floor = [(LX0, LY0, LX1 - LX0, LY1 - LY0), WC, EC]
    p.wall = rect_walls(p.floor)
    p.walk_polys = [[(700, 100), (2000, 100), (2000, 640), (2600, 640), (2600, 860), (2000, 860), (2000, 1400), (700, 1400), (700, 860), (100, 860), (100, 640), (700, 640)]]
    p.south_cut = 1e9
    p.rim_spans = [(668, 2032, 1400), (68, 668, 860), (2032, 2632, 860)]
    p.side_edge = True
    p.areas = [((LX0, LY0 + 1240, LX1 - LX0, 40), ""), ((WC[0], WC[1] - 4, WC[2], 20), ""), ((EC[0], EC[1] - 4, EC[2], 20), "")]
    # the main axis: HANGAR (south threshold) -> BRIEFING (north door)
    p.door("briefing", "BRIEFING", "Briefing room", "N", 1350, 120, line=100)
    p.door("hangar", "HANGAR", "Hangar; pilots walk back in here", "S", 1350, 200, line=1400)
    p.door("entrance", "MAIN ENTRANCE", "Arrivals from the bus stop", "E", 1200, 170, "entrance", line=2000)
    # west corridor: showers (north wall), lockers + WARDROBE, the bedroom wing (west end), rec room later (south, taped)
    p.door("bath", "SHOWERS", "Shower block (own room)", "N", 300, 110, line=640, where="west corridor, north wall")
    p.door("quarters", "QUARTERS", "Bedroom wing (own room)", "W", 750, 120, line=100, where="west corridor, far (west) end")
    p.door("rec", "REC ROOM", "later (taped off)", "S", 560, 110, "future", line=860)
    # east corridor: classroom (north wall), C.O. office (south side: an open threshold), Hall of Heroes (east end)
    p.door("classroom", "CLASSROOM", "Lecture hall + computers (own room)", "N", 2420, 110, line=640, where="east corridor, north wall")
    p.door("office", "C.O. OFFICE", "Capt. Kurenai's office (own room)", "S", 2170, 120, line=860, where="east corridor, south side (threshold)")
    p.door("hall", "HALL OF HEROES", "Wall of names (own room)", "E", 750, 120, line=2600, where="east corridor, far (east) end")
    # 1 THE OPS WALL (north, either side of BRIEFING): standing room only
    p.decor.append(((800, 100, 280, 18), "wall map"))
    p.terminal(875, 100, 130, 75, "BOARD", (940, 215))
    p.terminal(1130, 100, 60, 60, "WATCH", (1160, 200))
    p.terminal(1500, 100, 60, 60, "RECRUIT", (1530, 200), "new")
    p.terminal(1760, 100, 240, 110, "ARCHIVE", (1880, 255))
    p.zones.append(((760, 165, 470, 200), "OPS WALL: STANDING ROOM", (995, 350)))
    # 2 READY BENCH east of the briefing door; 3 PEEPMASTER on the east wall by the corridor mouth, where the wing waits and corridor traffic passes
    p.bench(1470, 300, 4, S_, "ready")
    p.zones.append(((1450, 285, 280, 90), "READY BENCH", (1590, 390)))
    p.terminal(1930, 430, 70, 90, "PEEP", (1885, 475))
    # 4 THE LOUNGE (south-west): one group round a rug and coffee table, the jukebox side-on on the west wall beside it
    p.furn(700, 960, 60, 120, "TV", "tv")                   # side-on stand on the west wall, screen to the room
    p.furn(855, 975, 60, 90, "table")
    p.sofa(1000, 925, 3, W_, "tv"); p.sofa(1160, 925, 3, W_, "tv")   # two rows facing the TV (side-on: faces show)
    p.armchair(900, 850, S_, "lounge")
    p.terminal(700, 1170, 60, 90, "JUKEBOX", (805, 1215))
    p.zones.append(((700, 790, 600, 490), "LOUNGE: TV corner + jukebox", (1000, 1300)))
    # the lobby's computer desk: on the west wall, the sitter side-on
    p.terminal(700, 420, 80, 110, "COMPUTER", (805, 475))
    p.decor.append(((790, 455, 40, 40), None)); p.seats.append((810, 475, W_, "computer"))
    # 5 BETA-BASH (south-east, its own spot, clear of the arrival path)
    p.card_table(1700, 1000, "cards", cards=True)
    p.zones.append(((1585, 900, 230, 170), "BETA-BASH", (1700, 1088)))
    # 6 WARDROBE + lockers in the west corridor, between the showers and the bedroom wing (one copy; the quarters keeps its own)
    p.terminal(400, 640, 180, 50, "LOCKERS / WARDROBE", (490, 735))
    # 7 DIRECTORY on the east wall, just inside the main entrance
    p.terminal(1940, 947, 60, 80, "DIRECTORY", (1890, 987))
    # the axis: painted lines, kept clear
    p.zones.append(((1290, 380, 120, 960), "MAIN AXIS", (1350, 1330)))
    p.plants += [(1250, 140), (1450, 140), (750, 150), (1950, 1350), (750, 1350), (650, 680), (2050, 680)]
    p.lamps += [(780, 100), (1650, 100), (700, 400), (700, 1300), (2000, 400), (2000, 1300), (250, 640), (2450, 640)]
    p.spawns = [(1880, 1200), (1830, 1160), (1830, 1240), (1770, 1200), (1770, 1130), (1770, 1270), (1710, 1170), (1710, 1240)]
    p.stands += [(880, 260, "board"), (960, 290, "board"), (1040, 260, "board"), (1160, 250, "watch"), (1530, 250, "recruit"),
                 (1820, 300, "archive"), (1940, 300, "archive"), (1860, 400, "peep"), (1860, 560, "peep"),
                 (450, 760, "lockers"), (540, 760, "lockers"), (1860, 1050, "directory"), (830, 1300, "jukebox"),
                 (1630, 1100, "watch BB"), (1770, 1100, "watch BB"), (730, 590, "wall"), (730, 1350, "wall"), (1970, 1340, "wall"),
                 (1290, 300, "axis"), (1410, 300, "axis"), (1290, 1360, "hangar"), (1410, 1360, "hangar"),
                 (200, 820, "corridor"), (620, 820, "corridor"), (2150, 820, "corridor"), (2560, 680, "corridor")]
    for d in p.doors:
        col = SIGN_COL["future"] if d["kind"] == "future" else SIGN_COL.get(d["id"], "#9fd4ff")
        txt = d["label"] if d["kind"] != "future" else d["label"] + " - SEALED"
        tw = max(d["w"] + 20, len(txt) * 11 + 20)
        line, _ = p.door_line(d)
        if d["side"] == "N":
            p.signs.append((d["c"] - tw / 2, line - 31, tw, 24, txt, col, "wall"))
        elif d["side"] in ("E", "W"):
            sx = line + 6 if d["side"] == "W" else line - 6 - tw
            p.signs.append((sx, d["c"] + d["w"] / 2 + 10, tw, 24, txt, col, "blade"))
        else:
            p.signs.append((d["c"] - tw / 2, line - 80, tw, 26, txt, col, "floor" if d["id"] != "hangar" else "floor"))
    p.floor_marks += [(800, 700, "W", "SHOWERS  QUARTERS"), (1900, 700, "E", "C.O. OFFICE  CLASSROOM  HALL"),
                      (1350, 1180, "N", "BRIEFING"), (1350, 560, "S", "HANGAR"), (1720, 1270, "W", "LOBBY"),
                      (250, 760, "W", "QUARTERS"), (2300, 700, "E", "HALL OF HEROES")]
    p.read_notes = ["South-facing walls (the lobby's and both corridors') are low rims; HANGAR, the C.O. OFFICE and the taped REC ROOM are open thresholds with floor-painted names",
                    "Side-wall doors (MAIN ENTRANCE, QUARTERS, HALL OF HEROES) are edge-on openings with jambs and a threshold strip; only north doors (BRIEFING, SHOWERS, CLASSROOM) show a face",
                    "Every interactable against a north or side wall, none free-standing in a walkway, none on a south wall; seats face south or sit side-on"]
    p.third = ("LAYOUT, PROPS, SEATS + STANDING", [
        "Main axis: pilots walk in from the HANGAR (south), up a clear painted lane, out through BRIEFING (north); ops wall either side of the briefing door",
        "PEEPMASTER: east wall at the corridor mouth, beside the ready bench: where the wing waits and corridor traffic passes. JUKEBOX: side-on on the west wall next to the TV, the lounge's music corner",
        "WARDROBE: in the west corridor's locker bank between the SHOWERS and the bedroom wing (a locker-room spot); the quarters keeps its own copy. DIRECTORY: east wall just inside the MAIN ENTRANCE",
        "15 seats (ready bench 4, TV 6 + armchair 1, BETA-BASH 3, computer 1) + 26 standing / idle spots (diamonds); TV seats (green) open the TV view, the computer seat (violet) the CRT terminal",
        "Corridors are walked space in the LOBBY instance (no loading); showers, quarters, classroom, office and hall stay their own rooms behind their doors"])
    p.pros, p.cons = [], []
    return p

# ---------------------------------------------------------------- OPTION H: the original hub, bigger (2026-10-16)
def option_h():
    p = Plan("H", "THE HUB, BIGGER", "The original chibi lobby (hub.png) scaled up ~1.75x, same stepped cross, same door placement; no mess table, the middle left open, the new zones against the walls")
    # hub walk: Rect(300,190,920,610) + Rect(115,500,1310,300), scaled x1.75 and shifted: the upper block and the wide lower arm
    UB = (420, 100, 1610, 1070); LA = (100, 640, 2290, 530)
    p.floor = [UB, LA]
    p.wall = rect_walls(p.floor)
    p.walk_polys = [[(420, 100), (2030, 100), (2030, 640), (2390, 640), (2390, 1170), (100, 1170), (100, 640), (420, 640)]]
    p.south_cut = 1170
    p.inset = "assets/lounge/hub.png"
    # doors where the hub has them: BRIEFING north centre; QUARTERS / C.O. OFFICE on the side arms' NORTH walls (as in hub.png:
    # alcove doors you walk north through, so they keep their faces); HALL OF HEROES bottom-left and HANGAR bottom centre (south: open thresholds)
    p.door("briefing", "BRIEFING", "Briefing room", "N", 1225, 130, line=100)
    p.door("quarters", "QUARTERS", "Bedrooms + showers", "N", 330, 120, line=640)
    p.door("office", "C.O. OFFICE", "Capt. Kurenai's office", "N", 2250, 120, line=640)
    p.door("hall", "HALL OF HEROES", "Wall of names", "S", 590, 140, line=1170)
    p.door("hangar", "HANGAR", "Stairs down; pilots walk back up here", "S", 1225, 220, line=1170)
    p.door("entrance", "MAIN ENTRANCE", "Arrivals: the bus stop", "S", 1860, 170, "entrance", line=1170)
    # north wall: MISSION BOARD north-west with the MISSION WATCH beside it; ARCHIVE north-east; recruit spot; standing room only
    p.terminal(420, 100, 70, 60, "WATCH", (455, 200))
    p.decor.append(((500, 100, 420, 18), "wall map"))
    p.terminal(620, 100, 180, 80, "BOARD", (710, 225))
    p.terminal(1380, 100, 60, 60, "RECRUIT", (1410, 200), "new")
    p.terminal(1580, 100, 260, 110, "ARCHIVE", (1710, 265))
    p.zones.append(((430, 170, 520, 210), "BOARD + WATCH: STANDING ROOM", (690, 395)))
    # the wing's ready bench: east of the briefing door, under the recruit spot, not in front of the board
    p.bench(1340, 300, 4, S_, "ready")
    p.zones.append(((1320, 285, 280, 90), "READY BENCH", (1460, 390)))
    # the computer desk: the upper block's west wall, below the board (the ops side), sitter side-on
    p.terminal(420, 450, 80, 110, "COMPUTER", (525, 505))
    p.decor.append(((510, 485, 40, 40), None)); p.seats.append((530, 505, W_, "computer"))
    # the west arm = the hub's sofa corner, now the TV lounge: TV side-on on the west end wall, two sofas facing it, the jukebox below
    p.terminal(100, 640, 80, 60, "WARDROBE", (140, 745))
    p.furn(100, 790, 60, 120, "TV", "tv")
    p.furn(250, 810, 70, 80, "table")
    p.sofa(410, 765, 3, W_, "tv"); p.sofa(570, 765, 3, W_, "tv")
    p.terminal(100, 994, 60, 90, "JUKEBOX", (205, 1039))
    p.zones.append(((100, 700, 600, 470), "TV LOUNGE (the hub's sofa corner)", (400, 718)))
    # the middle: the old mess-table zone, painted, left open
    p.zones.append(((900, 500, 650, 560), "OPEN FLOOR (the old mess-table zone)", (1225, 520)))
    # the east arm (the hub's free 'east mat'): BETA-BASH, PEEPMASTER on the east wall where the hub had it
    p.card_table(2130, 960, "cards", cards=True)
    p.zones.append(((2015, 845, 230, 175), "BETA-BASH", (2130, 1040)))
    p.terminal(2320, 724, 70, 90, "PEEP", (2275, 769))
    p.plants += [(1130, 150), (1320, 150), (470, 690), (2080, 690), (2340, 1120), (760, 1130), (1690, 1130), (1990, 150)]
    p.lamps += [(560, 100), (1100, 100), (1500, 100), (1900, 100), (100, 900), (2390, 900), (240, 640), (2150, 640), (420, 400), (2030, 400)]
    p.spawns = [(1225, 1080), (1160, 1050), (1290, 1050), (1110, 990), (1340, 990), (1225, 990), (1160, 930), (1290, 930)]
    p.stands += [(620, 270, "board"), (710, 300, "board"), (800, 270, "board"), (455, 260, "watch"), (1410, 245, "recruit"),
                 (1650, 310, "archive"), (1770, 310, "archive"), (2250, 700, "peep"), (2250, 850, "peep"), (160, 760, "wardrobe"),
                 (230, 1100, "jukebox"), (2060, 1080, "watch BB"), (2200, 1080, "watch BB"), (1160, 170, "briefing"), (1290, 170, "briefing"),
                 (450, 600, "wall"), (2000, 500, "wall"), (2000, 300, "wall"), (1150, 700, "chat"), (1300, 700, "chat"), (1225, 780, "chat"),
                 (1700, 1120, "entrance"), (1960, 760, "office")]
    for d in p.doors:
        col = SIGN_COL["future"] if d["kind"] == "future" else SIGN_COL.get(d["id"], "#9fd4ff")
        tw = max(d["w"] + 20, len(d["label"]) * 11 + 20)
        line, _ = p.door_line(d)
        if d["side"] == "N": p.signs.append((d["c"] - tw / 2, line - 31, tw, 24, d["label"], col, "wall"))
        else: p.signs.append((d["c"] - tw / 2, line - 80, tw, 26, d["label"], col, "floor"))
    p.floor_marks += [(1225, 640, "N", "BRIEFING"), (1000, 900, "W", "QUARTERS  TV LOUNGE"), (1450, 900, "E", "C.O. OFFICE  CARDS"),
                      (590, 1010, "S", "HALL OF HEROES"), (1860, 1000, "S", "MAIN ENTRANCE")]
    p.read_notes = ["The hub's own logic: doors with faces on north walls (BRIEFING; QUARTERS and C.O. OFFICE in the side arms' north walls, exactly as hub.png has them); HALL OF HEROES, HANGAR and MAIN ENTRANCE are open thresholds in the low south rim",
                    "No interactable on a south wall: the board, watch, recruit, archive and wardrobe face the camera on north walls; TV, computer, jukebox and PEEPMASTER sit side-on on side walls",
                    "Seats face south or sit side-on (the TV sofas face the side-wall TV; the card table has no south chair)"]
    p.third = ("ZONES AND WHY THEY ARE THERE", [
        "Kept from the hub: BRIEFING north centre, MISSION BOARD north-west (WATCH beside it), ARCHIVE north-east, QUARTERS west arm, C.O. OFFICE east arm, HALL bottom-left, HANGAR bottom centre, the sofa corner west, the yellow zones",
        "TV LOUNGE = the hub's sofa corner: the TV side-on on the west end wall, 6 TV seats; the JUKEBOX on the same wall below it (the lounge's music); the WARDROBE beside the QUARTERS door (dress before you go to your room)",
        "PEEPMASTER on the east wall, the hub's own spot, by the C.O.'s door and the card table where pilots wait; BETA-BASH on the hub's free east mat",
        "READY BENCH east of the briefing door, not in front of the board; the COMPUTER on the west wall by the ops side; the middle left open (the old mess-table zone, painted)",
        "14 seats (TV 6, ready 4, cards 3, computer 1) + 23 standing spots; the rooms behind the doors stay as they are (the showers hang off the quarters)"])
    p.pros, p.cons = [], []
    return p



def option_h2():
    p = Plan("H2", "THE HUB, BIGGER (2)", "Option H revised: the PEEPMASTER in its old style (front-facing, north wall), a new top-down pool table with full cue room, the MISSION WATCH beside the board")
    # hub walk: Rect(300,190,920,610) + Rect(115,500,1310,300), scaled x1.75 and shifted: the upper block and the wide lower arm
    UB = (420, 100, 1610, 1070); LA = (100, 640, 2290, 530)
    p.floor = [UB, LA]
    p.wall = rect_walls(p.floor)
    p.walk_polys = [[(420, 100), (2030, 100), (2030, 640), (2390, 640), (2390, 1170), (100, 1170), (100, 640), (420, 640)]]
    p.south_cut = 1170
    p.inset = "assets/lounge/hub.png"
    # doors where the hub has them: BRIEFING north centre; QUARTERS / C.O. OFFICE on the side arms' NORTH walls (as in hub.png:
    # alcove doors you walk north through, so they keep their faces); HALL OF HEROES bottom-left and HANGAR bottom centre (south: open thresholds)
    p.door("briefing", "BRIEFING", "Briefing room", "N", 1225, 130, line=100)
    p.door("quarters", "QUARTERS", "Bedrooms + showers", "N", 330, 120, line=640)
    p.door("office", "C.O. OFFICE", "Capt. Kurenai's office", "N", 2210, 120, line=640)
    p.door("hall", "HALL OF HEROES", "Wall of names", "S", 590, 140, line=1170)
    p.door("hangar", "HANGAR", "Stairs down to the hangar", "S", 1225, 220, line=1170)
    p.door("entrance", "MAIN ENTRANCE", "Arrivals: the bus stop", "S", 1660, 170, "entrance", line=1170)
    # north wall: MISSION BOARD north-west with the MISSION WATCH beside it; ARCHIVE north-east; recruit spot; standing room only
    p.terminal(930, 100, 70, 70, "WATCH", (965, 210))
    p.decor.append(((500, 100, 420, 18), "wall map"))
    p.terminal(620, 100, 180, 80, "BOARD", (710, 225))
    p.terminal(1380, 100, 60, 60, "RECRUIT", (1410, 200), "new")
    p.terminal(1580, 100, 260, 110, "ARCHIVE", (1710, 265))
    p.zones.append(((500, 180, 510, 200), "BOARD + WATCH: STANDING ROOM", (755, 395)))
    # the wing's ready bench: east of the briefing door, under the recruit spot, not in front of the board
    p.bench(1340, 300, 4, S_, "ready")
    p.zones.append(((1320, 285, 280, 90), "READY BENCH", (1460, 390)))
    # the computer desk: the upper block's west wall, below the board (the ops side), sitter side-on
    p.terminal(420, 450, 80, 110, "COMPUTER", (525, 505))
    p.decor.append(((510, 485, 40, 40), None)); p.seats.append((530, 505, W_, "computer"))
    # the west arm = the hub's sofa corner, now the TV lounge: TV side-on on the west end wall, two sofas facing it, the jukebox below
    p.terminal(100, 640, 80, 60, "WARDROBE", (140, 745))
    p.furn(100, 790, 60, 120, "TV", "tv")
    p.furn(250, 810, 70, 80, "table")
    p.sofa(410, 765, 3, W_, "tv"); p.sofa(570, 765, 3, W_, "tv")
    p.terminal(100, 994, 60, 90, "JUKEBOX", (205, 1039))
    p.zones.append(((100, 700, 600, 470), "TV LOUNGE (the hub's sofa corner)", (400, 718)))
    # the middle: the old mess-table zone, painted, left open
    p.zones.append(((880, 500, 560, 560), "OPEN FLOOR (the old mess-table zone)", (1160, 520)))
    # the east arm (the hub's free 'east mat'): BETA-BASH, PEEPMASTER on the east wall where the hub had it
    p.card_table(2230, 1000, "cards", cards=True)
    p.zones.append(((2115, 885, 230, 175), "BETA-BASH", (2230, 1080)))
    p.terminal(2300, 640, 90, 75, "PEEPMASTER", (2345, 765))   # the old sprite (assets/lounge/peepmaster.png), front to the camera
    # the new pool table: top-down, 240 x 130, with a full table length of cue room on the long sides and 150 px at the ends
    p.furn(1640, 655, 240, 130, "POOL", "pool")
    p.keep_clear.append(((1490, 415, 540, 610), "POOL: CUE ROOM (kept clear)"))
    p.zones.append(((1490, 415, 540, 610), "POOL: CUE ROOM", (1760, 432)))
    p.plants += [(1130, 150), (1320, 150), (470, 690), (2080, 690), (2340, 1120), (760, 1130), (1690, 1130), (1990, 150)]
    p.lamps += [(560, 100), (1100, 100), (1500, 100), (1900, 100), (100, 900), (2390, 900), (240, 640), (2150, 640), (420, 400), (2030, 400)]
    p.spawns = [(1225, 1080), (1160, 1050), (1290, 1050), (1110, 990), (1340, 990), (1225, 990), (1160, 930), (1290, 930)]
    p.stands += [(620, 270, "board"), (710, 300, "board"), (800, 270, "board"), (965, 270, "watch"), (1410, 245, "recruit"),
                 (1650, 310, "archive"), (1770, 310, "archive"), (2290, 780, "peep"), (2380, 780, "peep"), (160, 760, "wardrobe"),
                 (230, 1100, "jukebox"), (2160, 1120, "watch BB"), (2300, 1120, "watch BB"), (1160, 170, "briefing"), (1290, 170, "briefing"),
                 (450, 600, "wall"), (2000, 500, "wall"), (2000, 300, "wall"), (1150, 700, "chat"), (1300, 700, "chat"), (1225, 780, "chat"),
                 (1580, 1110, "entrance"), (2120, 730, "office"),
                 (1700, 600, "pool"), (1820, 600, "pool"), (1700, 840, "pool"), (1820, 840, "pool"), (1580, 720, "pool"), (1940, 720, "pool")]
    for d in p.doors:
        col = SIGN_COL["future"] if d["kind"] == "future" else SIGN_COL.get(d["id"], "#9fd4ff")
        tw = max(d["w"] + 20, len(d["label"]) * 11 + 20)
        line, _ = p.door_line(d)
        if d["side"] == "N": p.signs.append((d["c"] - tw / 2, line - 31, tw, 24, d["label"], col, "wall"))
        else: p.signs.append((d["c"] - tw / 2, line - 80, tw, 26, d["label"], col, "floor"))
    p.floor_marks += [(1225, 640, "N", "BRIEFING"), (1000, 900, "W", "QUARTERS  TV LOUNGE"), (1400, 800, "E", "POOL  C.O.  CARDS"),
                      (590, 1010, "S", "HALL OF HEROES"), (1660, 1060, "S", "MAIN ENTRANCE")]
    p.read_notes = ["The hub's own logic: doors with faces on north walls (BRIEFING; QUARTERS and C.O. OFFICE in the side arms' north walls, exactly as hub.png has them); HALL OF HEROES, HANGAR and MAIN ENTRANCE are open thresholds in the low south rim",
                    "No interactable on a south wall: the board, the watch beside it, recruit, archive, wardrobe and the PEEPMASTER (old sprite) face the camera on north walls; TV, computer and jukebox sit side-on on side walls; the pool table stands free in its own cue room",
                    "Seats face south or sit side-on (the TV sofas face the side-wall TV; the card table has no south chair)"]
    p.third = ("ZONES AND WHY THEY ARE THERE (H2)", [
        "H2: MISSION WATCH beside the board on the north wall; PEEPMASTER in its old style (the frog-topped green machine, front-facing) on the east arm's north wall by the C.O.'s door; a new top-down POOL table with a full table length of cue room on its long sides (dashed), 6 player spots",
        "Kept from the hub: BRIEFING north centre, MISSION BOARD north-west (WATCH beside it), ARCHIVE north-east, QUARTERS west arm, C.O. OFFICE east arm, HALL bottom-left, HANGAR bottom centre, the sofa corner west, the yellow zones",
        "TV LOUNGE = the hub's sofa corner: the TV side-on on the west end wall, 6 TV seats; the JUKEBOX on the same wall below it (the lounge's music); the WARDROBE beside the QUARTERS door (dress before you go to your room)",
        "BETA-BASH on the hub's free east mat next to the PEEPMASTER; the pool table between the open middle and the east arm",
        "READY BENCH east of the briefing door, not in front of the board; the COMPUTER on the west wall by the ops side; the middle left open (the old mess-table zone, painted)",
        "14 seats (TV 6, ready 4, cards 3, computer 1) + 29 standing spots (6 at the pool table); the rooms behind the doors stay as they are"])
    p.pros, p.cons = [], []
    return p



def option_h3():
    p = Plan("H3", "THE HUB, BIGGER (3)", "H2 revised: TV lounge in the bottom-left corner facing its TV, jukebox in the rec corner, HANGAR and MAIN ENTRANCE swapped, sliding doors and hanging signs on the south exits")
    # hub walk: Rect(300,190,920,610) + Rect(115,500,1310,300), scaled x1.75 and shifted: the upper block and the wide lower arm
    UB = (420, 100, 1610, 1070); LA = (100, 640, 2290, 530)
    p.floor = [UB, LA]
    p.wall = rect_walls(p.floor)
    p.walk_polys = [[(420, 100), (2030, 100), (2030, 640), (2390, 640), (2390, 1170), (100, 1170), (100, 640), (420, 640)]]
    p.south_cut = 1170
    p.inset = "assets/lounge/hub.png"
    # doors where the hub has them: BRIEFING north centre; QUARTERS / C.O. OFFICE on the side arms' NORTH walls (as in hub.png:
    # alcove doors you walk north through, so they keep their faces); HALL OF HEROES bottom-left and HANGAR bottom centre (south: open thresholds)
    p.door("briefing", "BRIEFING", "Briefing room", "N", 1225, 130, line=100)
    p.door("quarters", "QUARTERS", "Bedrooms + showers", "N", 330, 120, line=640)
    p.door("office", "C.O. OFFICE", "Capt. Kurenai's office", "N", 2210, 120, line=640)
    p.door("hall", "HALL OF HEROES", "Wall of names", "S", 590, 140, line=1170)
    p.door("hangar", "HANGAR", "Blast door; pilots return", "S", 1660, 220, line=1170)
    p.door("entrance", "MAIN ENTRANCE", "Stairs to the bus stop", "S", 1225, 140, "entrance", line=1170)
    # north wall: MISSION BOARD north-west with the MISSION WATCH beside it; ARCHIVE north-east; recruit spot; standing room only
    p.terminal(930, 100, 70, 70, "WATCH", (965, 210))
    p.decor.append(((500, 100, 420, 18), "wall map"))
    p.terminal(620, 100, 180, 80, "BOARD", (710, 225))
    p.terminal(1380, 100, 60, 60, "RECRUIT", (1410, 200), "new")
    p.terminal(1580, 100, 260, 110, "ARCHIVE", (1710, 265))
    p.zones.append(((500, 180, 510, 200), "BOARD + WATCH: STANDING ROOM", (755, 395)))
    # the wing's ready bench: east of the briefing door, under the recruit spot, not in front of the board
    p.bench(1340, 300, 4, S_, "ready")
    p.zones.append(((1320, 285, 280, 90), "READY BENCH", (1460, 390)))
    # the computer desk: the upper block's west wall, below the board (the ops side), sitter side-on
    p.terminal(420, 450, 80, 110, "COMPUTER", (525, 505))
    p.decor.append(((510, 485, 40, 40), None)); p.seats.append((530, 505, W_, "computer"))
    # the TV lounge, the west arm's bottom-left corner: a wide TV side-on on the west wall, ONE 4-seat sofa east of it facing west (side-on),
    # every seat level with the screen (sight lines drawn and checked); no second row looking at a sofa back
    p.terminal(100, 640, 80, 60, "WARDROBE", (140, 745))
    p.furn(100, 880, 60, 160, "TV", "tv"); p.tv_at = (160, 960); p.prev_fn = option_h2
    p.furn(250, 915, 70, 90, "table")
    p.sofa(410, 840, 4, W_, "tv")
    p.zones.append(((100, 830, 420, 270), "TV LOUNGE", (300, 1115)))
    # the middle: the old mess-table zone, painted, left open
    p.zones.append(((880, 500, 560, 560), "OPEN FLOOR (the old mess-table zone)", (1160, 520)))
    # the east arm (the hub's free 'east mat'): BETA-BASH, PEEPMASTER on the east wall where the hub had it
    p.card_table(2200, 1020, "cards", cards=True)
    # the jukebox: the rec music corner, side-on on the east arm's east wall between the PEEPMASTER and the cards, by the pool
    p.terminal(2330, 850, 60, 90, "JUKEBOX", (2285, 895))
    p.zones.append(((2085, 905, 230, 175), "BETA-BASH", (2200, 1100)))
    p.terminal(2300, 640, 90, 75, "PEEPMASTER", (2345, 765))   # the old sprite (assets/lounge/peepmaster.png), front to the camera
    # the new pool table: top-down, 240 x 130, with a full table length of cue room on the long sides and 150 px at the ends
    p.furn(1640, 655, 240, 130, "POOL", "pool")
    p.keep_clear.append(((1490, 415, 540, 610), "POOL: CUE ROOM (kept clear)"))
    p.zones.append(((1490, 415, 540, 610), "POOL: CUE ROOM", (1760, 432)))
    p.plants += [(1130, 150), (1320, 150), (470, 690), (2080, 690), (2340, 1120), (760, 1130), (1690, 1130), (1990, 150)]
    p.lamps += [(560, 100), (1100, 100), (1500, 100), (1900, 100), (100, 900), (2390, 900), (240, 640), (2150, 640), (420, 400), (2030, 400)]
    p.spawns = [(1660, 1100), (1600, 1070), (1720, 1070), (1550, 1110), (1770, 1110), (1660, 1040), (1600, 1130), (1720, 1130)]
    p.route3 = ("briefing", "hangar", "Wing out: BRIEFING -> HANGAR")
    p.south_slides = True
    p.stands += [(620, 270, "board"), (710, 300, "board"), (800, 270, "board"), (965, 270, "watch"), (1410, 245, "recruit"),
                 (1650, 310, "archive"), (1770, 310, "archive"), (2290, 780, "peep"), (2380, 780, "peep"), (160, 760, "wardrobe"),
                 (2250, 960, "jukebox"), (2130, 1130, "watch BB"), (2270, 1130, "watch BB"), (1160, 170, "briefing"), (1290, 170, "briefing"),
                 (450, 600, "wall"), (2000, 500, "wall"), (2000, 300, "wall"), (1150, 700, "chat"), (1300, 700, "chat"), (1225, 780, "chat"),
                 (1580, 1110, "entrance"), (2120, 730, "office"),
                 (1700, 600, "pool"), (1820, 600, "pool"), (1700, 840, "pool"), (1820, 840, "pool"), (1580, 720, "pool"), (1940, 720, "pool")]
    for d in p.doors:
        col = SIGN_COL["future"] if d["kind"] == "future" else SIGN_COL.get(d["id"], "#9fd4ff")
        tw = max(d["w"] + 20, len(d["label"]) * 11 + 20)
        line, _ = p.door_line(d)
        if d["side"] == "N": p.signs.append((d["c"] - tw / 2, line - 31, tw, 24, d["label"], col, "wall"))
        else: p.signs.append((d["c"] - tw / 2, line - 80, tw, 26, d["label"], col, "floor"))
    for d in p.doors:
        if d["side"] == "S" and d["kind"] != "future":
            col = SIGN_COL.get(d["id"], "#9fd4ff"); tw = max(d["w"] + 20, len(d["label"]) * 11 + 20)
            p.signs.append((d["c"] - tw / 2, 1170 - 116, tw, 24, d["label"], col, "hang"))
    p.floor_marks += [(1225, 640, "N", "BRIEFING"), (1000, 900, "W", "QUARTERS  TV LOUNGE"), (1400, 800, "E", "POOL  C.O.  CARDS")]
    p.read_notes = ["The hub's own logic: doors with faces on north walls (BRIEFING; QUARTERS and C.O. OFFICE in the side arms' north walls, exactly as hub.png has them); HALL OF HEROES, HANGAR and MAIN ENTRANCE are open thresholds in the low south rim",
                    "No interactable on a south wall: the board, the watch beside it, recruit, archive, wardrobe and the PEEPMASTER (old sprite) face the camera on north walls; TV, computer and jukebox sit side-on on side walls; the pool table stands free in its own cue room",
                    "Seats face south or sit side-on: the TV sofa faces west at the side-wall TV, every seat level with the screen (dotted sight lines); the card table has no south chair"]
    p.third = ("ZONES AND WHY THEY ARE THERE (H2)", [
        "H2: MISSION WATCH beside the board on the north wall; PEEPMASTER in its old style (the frog-topped green machine, front-facing) on the east arm's north wall by the C.O.'s door; a new top-down POOL table with a full table length of cue room on its long sides (dashed), 6 player spots",
        "Kept from the hub: BRIEFING north centre, MISSION BOARD north-west (WATCH beside it), ARCHIVE north-east, QUARTERS west arm, C.O. OFFICE east arm, HALL bottom-left, HANGAR bottom centre, the sofa corner west, the yellow zones",
        "H3: TV LOUNGE in the west arm's bottom-left corner: a wide TV side-on on the west wall, one 4-seat sofa facing it (all 4 seats level with the screen: sight lines checked), clear of the HALL threshold and the rim",
        "H3: JUKEBOX moved to the rec corner: side-on on the east arm's east wall between the PEEPMASTER and the cards, beside the pool table (the rec music); the WARDROBE stays beside the QUARTERS door",
        "BETA-BASH on the hub's free east mat next to the PEEPMASTER; the pool table between the open middle and the east arm",
        "READY BENCH east of the briefing door, not in front of the board; the COMPUTER on the west wall by the ops side; the middle left open (the old mess-table zone, painted)",
        "H3: MAIN ENTRANCE takes the hub's stairs at the bottom centre (narrower, 140 px); the HANGAR moves bottom-right as a wide sliding blast door (220 px); pilots return through the hangar, the wing heads out through it",
        "H3: the three south exits get sliding door panels in the rim (open within ~80 px) and an overhead HANGING SIGN facing the camera + the floor-painted name",
        "12 seats (TV 4, ready 4, cards 3, computer 1) + 29 standing spots (6 at the pool table)"])
    p.pros, p.cons = [], []
    return p

# ---------------------------------------------------------------- OPTION H3b: H3 with its unrequested changes reverted (the layout lock)
def revert_items(p, prev, lst_name, pred):
    """Put back, in place, every item of list `lst_name` matching pred exactly as it was in the previous plan."""
    new, old = getattr(p, lst_name), getattr(prev, lst_name)
    a_ = [i for i, x in enumerate(new) if pred(x)]; b_ = [x for x in old if pred(x)]
    assert len(a_) == len(b_), (lst_name, len(a_), len(b_))
    for i, x in zip(a_, b_): new[i] = x


def option_h3b():
    """H3 exactly, with ONLY the unrequested H2 -> H3 changes reverted (audit 2026-10-16):
    the BETA-BASH group (table, chairs, seats, zone, onlookers) back to H2; the two removed floor arrows back;
    the TV lounge zone's label text back. Everything else is H3's, item for item."""
    p = option_h3()
    h2 = option_h2()
    p.key, p.name = "H3b", "THE HUB, BIGGER (3b)"
    p.tagline = "H3 with the changes nobody asked for put back (the layout lock): the card table, two floor arrows and a zone label as in H2"
    p.prev_fn = option_h3
    near_bb = lambda r: 2050 < r[0] < 2350 and 850 < r[1] < 1100
    revert_items(p, h2, "blocks", lambda b: b[1] == "BETA-BASH")
    revert_items(p, h2, "seats", lambda x: x[3] == "cards")
    revert_items(p, h2, "decor", lambda d: d[1] is None and near_bb(d[0]))
    revert_items(p, h2, "zones", lambda z: z[1] == "BETA-BASH")
    revert_items(p, h2, "stands", lambda x: x[2] == "watch BB")
    # the two floor arrows H3 dropped: back where H2 had them. The one at x 1660 pointed at the door that stands there,
    # which the requested swap made the HANGAR, so its text follows the door (flagged in options.md)
    p.floor_marks += [(590, 1010, "S", "HALL OF HEROES"), (1660, 1060, "S", "HANGAR")]
    # the TV lounge zone: H3's new rect (requested move), H2's label text
    p.zones = [((z[0], "TV LOUNGE (the hub's sofa corner)") + tuple(z[2:])) if z[1] == "TV LOUNGE" else z for z in p.zones]
    p.third = ("H3b: WHAT THIS ROUND CHANGED (and why)", [
        "Reverted to H2 (not requested in H3): the BETA-BASH table, its 3 chairs and seats, its zone and its 2 onlooker spots (H3 had nudged them 30 px; not forced: the H3 jukebox fits beside the H2 table)",
        "Reverted to H2: the two floor arrows H3 removed (HALL OF HEROES at x 590; the one at x 1660 now reads HANGAR, the door the requested swap put there)",
        "Reverted to H2: the TV lounge zone's label text (its new rectangle, from the requested TV move, stays)",
        "Kept from H3 (requested): TV corner, jukebox, HANGAR / MAIN ENTRANCE swap, the narrower MAIN ENTRANCE, sliding south doors, hanging signs, return / wing-out routes",
        "Process from now on: each revision = the previous one's layout + only the named edits; the CHANGED THIS ROUND box lists every item that moved"])
    return p


def option_h3c():
    """H3b exactly, plus ONE change (the coordinator's call on the Developer's 'use your best judgement', 2026-10-16):
    drop the two floor arrows at the HALL OF HEROES and HANGAR exits (each already has a hanging sign + its floor name)."""
    p = option_h3b()
    p.key, p.name = "H3c", "THE HUB, BIGGER (3c)"
    p.tagline = "H3b with the two redundant floor arrows at the HALL OF HEROES and HANGAR exits dropped; nothing else changed"
    p.prev_fn = option_h3b
    drop = {(590, 1010, "S", "HALL OF HEROES"), (1660, 1060, "S", "HANGAR")}
    assert all(m in p.floor_marks for m in drop)
    p.floor_marks = [m for m in p.floor_marks if m not in drop]
    p.third = ("H3c: WHAT THIS ROUND CHANGED (and why)", [
        "Removed: the floor arrow at the HALL OF HEROES exit and the one at the HANGAR exit; both exits already carry a hanging sign and their floor-painted name, so the arrows were redundant clutter overlapping the signs",
        "Everything else is H3b, item for item (see the CHANGED THIS ROUND box)"])
    return p


def option_h3c_fix():
    """H3c exactly, plus TWO fixes found by the phase 2 build (the coordinator's call, 2026-10-16; both leftovers of
    our own revisions, not design choices):
      1. the jukebox's standing spot: H3b put the card table back at its H2 spot but kept H3's jukebox spot (2250, 960),
         which then sat on the table; it moves to just in front of the jukebox (its use point 2285, 895), clear of the table;
      2. the plant at (1690, 1130): the H3 door swap put the HANGAR's blast door on it (it had stood beside the old main
         entrance); it moves sideways, out of the exit's approach, against the south rim beside the door."""
    p = option_h3c()
    p.key, p.name = "H3c-fix", "THE HUB, BIGGER (3c, fixed)"
    p.tagline = "H3c with two build fixes: the jukebox's standing spot off the card table, the plant out of the HANGAR exit's approach"
    p.prev_fn = option_h3c
    i = p.stands.index((2250, 960, "jukebox"))
    p.stands[i] = (2270, 880, "jukebox")
    j = p.plants.index((1690, 1130))
    p.plants[j] = (1840, 1130)
    p.third = ("H3c-fix: WHAT THIS ROUND CHANGED (and why)", [
        "The jukebox's standing spot: from (2250, 960), on the BETA-BASH table (H3b's revert of the table kept H3's spot), to (2270, 880), in front of the jukebox",
        "The plant at (1690, 1130), in the HANGAR blast door's approach since the H3 door swap: to (1840, 1130), against the south rim beside the door",
        "Everything else is H3c, item for item (see the CHANGED THIS ROUND box)"])
    return p


# ---------------------------------------------------------------- PHASE 2 ROOM PLANS (2026-10-16, with the Developer's "Go" on H3c)
# The Developer's two changes with the "Go": (1) redo the bedroom area behind the QUARTERS door ("use your imagination,
# make it a more interesting layout; don't forget a shower/toilet room in the bedroom zone"), keeping every bedroom
# function; (2) open up the HANGAR "so you can get to the terminal easier". Same rules as the lobby: top-down
# readability (doors with faces on north walls, side doors edge-on, low south rims, no interactable on a south wall,
# seats south or side-on), 84 px clearances, collision 6 px inside the art. Each room's door back to where you came
# from is in its south rim (as the lobby's own south exits: sliding doors) or edge-on in a side wall.
ROOM_ROUTE_COLS = ["#2e7d32", "#1e6fd9", "#c2185b", "#8a4ac0", "#d06a1a", "#20a0a0"]
ROOM_SIGN = {"quarters": "#8fe39a", "showers": "#9fd4ff", "lounge": "#ffffff", "hangar": "#ffd23f"}


def _room_signs(p, south_y=None):
    """Lit plates: a wall plate over each north door, a hanging plate + floor name for south doors, a blade sign by side doors."""
    for d in p.doors:
        col = ROOM_SIGN.get(d.get("sign", d["id"]), "#9fd4ff")
        tw = max(d["w"] + 20, len(d["label"]) * 11 + 20)
        line, _ = p.door_line(d)
        if d["side"] == "N": p.signs.append((d["c"] - tw / 2, line - 31, tw, 24, d["label"], col, "wall"))
        elif d["side"] == "S":
            p.signs.append((d["c"] - tw / 2, line - 80, tw, 26, d["label"], col, "floor"))
            p.signs.append((d["c"] - tw / 2, line - 116, tw, 24, d["label"], col, "hang"))
        else:
            out = 1 if d["side"] == "W" else -1  # the blade hangs just inside the room, south of the opening
            p.signs.append((line + (8 if out > 0 else -8 - tw), d["c"] + d["w"] / 2 + 8, tw, 24, d["label"], col, "blade"))


def room_quarters():
    """THE QUARTERS: a stepped barracks atrium behind the lobby's QUARTERS door, in the hub's own shape (an upper
    block with two lower arms). Eight bedroom doors round it, every one in a NORTH wall so its face, lamp and nameplate
    read: 01-02 in the west arm, 03-06 in the upper block (a WINDOW STRIP between 04 and 05, the COMMON NOOK in front of
    it), 07-08 in the east arm. LOCKERS + the WARDROBE terminal on the upper block's west wall (side-on); a NOTICE BOARD
    on its east wall; a 2-seat bench side-on in each arm (the old corridor's 4 bench seats). The SHOWERS (their own room)
    through an edge-on door in the west arm's end wall. Back to the lobby: the sliding door in the south rim."""
    p = Plan("QUARTERS", "THE QUARTERS (barracks atrium)", "Eight bedrooms round a stepped atrium in the hub's shape, a common nook under a window strip, lockers + wardrobe, the showers off the west arm")
    UB = (440, 160, 1100, 780); LH = (80, 520, 1820, 420)
    p.floor = [UB, LH]
    p.wall = rect_walls(p.floor)
    p.walk_polys = [[(440, 160), (1540, 160), (1540, 520), (1900, 520), (1900, 940), (80, 940), (80, 520), (440, 520)]]
    p.south_cut = 940
    p.side_edge = True; p.south_slides = True
    for i, (c, line) in enumerate([(170, 520), (350, 520), (570, 160), (730, 160), (1250, 160), (1410, 160), (1630, 520), (1810, 520)]):
        p.door("r%d" % (i + 1), "%02d" % (i + 1), "bedroom %02d" % (i + 1), "N", c, 90, line=line)
        p.doors[-1]["sign"] = "quarters"
    p.door("lounge", "LOBBY", "the lobby (its QUARTERS door)", "S", 990, 140, line=940)
    p.door("showers", "SHOWERS", "showers + toilets", "W", 620, 110, line=80)
    # the common nook in front of the window strip: two 2-seat benches side-on facing each other over a low table
    p.decor.append(((860, 146, 260, 14), "window strip"))
    p.bench(790, 270, 2, E_, "nook"); p.furn(915, 290, 150, 100, "table"); p.bench(1150, 270, 2, W_, "nook")
    p.zones.append(((760, 230, 460, 220), "COMMON NOOK", (990, 470)))
    # lockers + the WARDROBE terminal: one wall unit on the upper block's west wall, side-on, flush into the corner
    p.furn(440, 160, 56, 180, "LOCKERS")
    p.terminal(440, 340, 56, 130, "WARDROBE", (546, 405))
    p.zones.append(((500, 300, 150, 200), "LOCKERS", (575, 515)))
    # the notice board (decor; the rota, the base news) on the upper block's east wall, flush into the corner
    p.furn(1520, 160, 20, 160, "NOTICE")
    # the old corridor's two benches (4 seats): side-on against each arm's end wall
    p.bench(80, 700, 2, E_, "bench"); p.bench(1860, 700, 2, W_, "bench")
    p.plants += [(470, 500), (1510, 500), (110, 900), (1870, 900)]
    p.lamps += [(260, 520), (650, 160), (1330, 160), (1720, 520), (840, 160), (1140, 160)]
    p.spawns = [(990, 880), (930, 860), (1050, 860), (990, 820), (900, 820), (1080, 820), (940, 780), (1040, 780)]
    p.stands += [(560, 260, "lockers"), (600, 470, "wardrobe"), (880, 215, "window"), (1100, 215, "window"), (1470, 280, "notice"),
                 (180, 620, "showers"), (1700, 690, "chat"), (1760, 690, "chat"), (300, 690, "chat")]
    p.floor_marks += [(700, 780, "W", "SHOWERS  01  02"), (1280, 780, "E", "07  08")]
    _room_signs(p)
    p.room_routes = [("lobby -> SHOWERS", "lounge", "showers"), ("lobby -> room 01", "lounge", "r1"), ("lobby -> room 08", "lounge", "r8"), ("lobby -> WARDROBE", "lounge", "use:WARDROBE")]
    p.read_notes = ["All eight bedroom doors are in NORTH walls (the hub's stepped shape: 01-02 in the west arm, 03-06 in the upper block, 07-08 in the east arm), so every door face, status lamp and nameplate reads; claim / occupied / sealed memorial work as before",
                    "Side door edge-on: the SHOWERS opening in the west arm's end wall (jambs + threshold strip, a blade sign); the way back to the lobby is the sliding door in the south rim",
                    "No interactable on a south wall: the WARDROBE (in the locker bank) is side-on on a west wall; the nook and arm benches seat their sitters side-on"]
    p.third = ("THE QUARTERS: WHAT IS WHERE", [
        "THE ATRIUM: the hub's own stepped outline at quarters scale (about 1.15 M px^2, ~2.3 screens); you come in from the lobby at the south, the eight doors round you",
        "COMMON NOOK under the WINDOW STRIP (night sky over the base): two 2-seat benches facing each other across a low table, side-on",
        "LOCKERS + WARDROBE: one wall unit on the upper block's west wall (the same terminal as the lobby's); NOTICE BOARD on the east wall",
        "BENCHES: one 2-seat bench side-on in each arm (the old corridor's 4 seats); plants and wall lamps as in the hub",
        "SHOWERS: their own room through the west arm's end wall: 4 showers, 3 locking toilet stalls, 3 basins under a mirror, a changing bench"])
    p.pros, p.cons = [], []
    return p


def room_showers():
    """THE SHOWERS: a washroom behind the quarters' west door (its own room). Along the north wall, every front to the
    camera: 4 shower cubicles (in behind the curtain), 3 toilet stalls whose doors lock, a basin counter with 3 basins
    under a long mirror. A 3-seat changing bench facing south in the middle; a towel rack side-on on the west wall.
    The door back to the quarters is edge-on in the east wall."""
    p = Plan("SHOWERS", "THE SHOWERS (washroom)", "Showers, locking toilet stalls, basins under a mirror and a changing bench, every front on the north wall")
    p.floor = [(100, 240, 1200, 520)]
    p.wall = rect_walls(p.floor)
    p.walk_polys = [[(100, 240), (1300, 240), (1300, 760), (100, 760)]]
    p.south_cut = 760
    p.side_edge = True
    p.door("quarters", "QUARTERS", "back to the quarters", "E", 500, 110, line=1300)
    for i in range(4): p.terminal(100 + 90 * i, 240, 90, 110, "SHOWER %d" % (i + 1), (145 + 90 * i, 395))
    for i in range(3): p.terminal(550 + 90 * i, 240, 90, 120, "STALL %d" % (i + 1), (595 + 90 * i, 405))
    p.furn(910, 240, 390, 60, "BASIN COUNTER")
    p.decor.append(((910, 226, 390, 12), "mirror"))
    for i, c in enumerate((975, 1105, 1235)): p.uses.append((c, 345, "BASIN %d" % (i + 1), "use"))
    p.bench(560, 560, 3, S_, "bench")
    p.furn(100, 450, 40, 160, "towels")
    p.zones.append(((100, 360, 720, 80), "SHOWERS + STALLS", (460, 455)))
    p.plants += [(130, 720), (1270, 720)]
    p.lamps += [(100, 330), (505, 240), (865, 240), (1300, 360)]
    p.spawns = [(1240, 500), (1200, 470), (1200, 530), (1150, 500), (1150, 450), (1150, 550), (1100, 480), (1100, 520)]
    p.stands += [(1060, 400, "mirror"), (1180, 400, "mirror"), (300, 470, "queue"), (720, 470, "queue")]
    _room_signs(p)
    p.room_routes = [("quarters -> SHOWER 1", "quarters", "use:SHOWER 1"), ("quarters -> STALL 2", "quarters", "use:STALL 2")]
    p.read_notes = ["Every fixture faces the camera on the north wall: showers (curtains), stall doors (lamp: OCCUPIED), basins under the mirror; the bench faces south",
                    "The door back to the quarters is edge-on in the east wall (jambs + threshold strip, a blade sign)"]
    p.third = ("THE SHOWERS: WHAT IS WHERE", [
        "4 SHOWERS (seat values 1000+, as the old bath block): E at the curtain, in for a few seconds, the curtain drawn and steam over it",
        "3 TOILET STALLS (1100+): the door slides and locks, the lamp goes red (OCCUPIED)",
        "BASINS + MIRROR: wash your hands / look in the mirror; a 3-seat changing bench facing south; a towel rack"])
    p.pros, p.cons = [], []
    return p


def room_hangar():
    """THE HANGAR, opened up: one wide clear bay floor. Your TSF stands on its pad in the middle of the north half,
    between two maintenance gantries, the big hangar door open behind it onto the apron. The TSF TERMINAL (paint,
    camo, decals, rifle) is a free-standing console a few steps from the lobby door, its front to the camera (used
    from below), off to the side so the lane from the door straight up to the TSF stays open. Crates, a workbench and
    the tool racks stand flush against the side walls. The lobby door is the heavy blast door in the south rim."""
    p = Plan("HANGAR", "THE HANGAR (opened up)", "Your TSF on its pad, the paint terminal a few steps from the lobby door, a clear lane to both")
    p.floor = [(200, 260, 1300, 720)]
    p.wall = rect_walls(p.floor)
    p.walk_polys = [[(200, 260), (1500, 260), (1500, 980), (200, 980)]]
    p.south_cut = 980
    p.south_slides = True
    p.door("lounge", "LOBBY", "the lobby (its HANGAR blast door)", "S", 850, 220, line=980)
    p.decor.append(((700, 248, 300, 12), "apron door"))
    p.furn(780, 400, 140, 190, "TSF", "furn")
    p.furn(600, 260, 80, 360, "gantry"); p.furn(1020, 260, 80, 360, "gantry")
    p.island(960, 760, 130, 60, "TSF TERMINAL", (1025, 865))
    p.furn(200, 260, 120, 200, "crates"); p.furn(200, 600, 80, 220, "workbench")
    p.furn(1420, 260, 80, 220, "tool racks"); p.furn(1400, 600, 100, 180, "crates")
    p.zones.append(((700, 380, 300, 300), "TSF PAD", (850, 700)))
    p.plants += [(230, 940), (1470, 940)]
    p.lamps += [(400, 260), (1300, 260), (200, 700), (1500, 700)]
    p.spawns = [(850, 920), (790, 900), (910, 900), (850, 860), (760, 860), (940, 860), (800, 820), (900, 820)]
    p.stands += [(760, 690, "TSF"), (940, 690, "TSF"), (850, 720, "TSF"), (1110, 880, "terminal"), (480, 700, "workbench")]
    _room_signs(p)
    p.room_routes = [("lobby door -> TSF TERMINAL", "lounge", "use:TSF TERMINAL"), ("lobby door -> your TSF", "lounge", "pt:850,690")]
    p.read_notes = ["The TSF TERMINAL is a free-standing console with its front to the camera, used from below (the south), a few steps from the door",
                    "Nothing stands between the lobby door and the TSF pad: one straight lane, 220 px wide",
                    "Gantries, crates, the workbench and the tool racks stand flush against the walls (no pinch gaps)"]
    p.third = ("THE HANGAR: WHAT CHANGED", [
        "Before: the terminal sat on a workbench strip behind a wall, down a stair (walk rects 255..1285 x 560..795 + a 45 px strip at y 905); you walked up into the bay, round the wall and down again",
        "Now: one open bay floor 1300 x 720; the terminal is 215 px (1.4 s) from the door and the TSF pad 272 px (1.8 s), both in a straight line",
        "The TSF stands where it always did relative to the camera: in the middle of the north half, the open hangar door behind it"])
    p.pros, p.cons = [], []
    return p


def metrics_room(p):
    """metrics() for a room plan: distances from the arrival point to every door and E point, the routes in
    p.room_routes, and the same checks as the lobby (pinch, comfort, pockets, south-wall interactables, faces)."""
    g = Grid(p)
    p.grid = g
    arrive = p.spawns[0]
    _, d, _ = g.from_(*arrive)
    tgt = {dd["id"]: p.door_line(dd)[1] for dd in p.doors}
    for (x, y, label, kind) in p.uses: tgt["use:" + label] = (x, y)
    p.dist = {k: float(d[g.node(*v)]) for k, v in tgt.items()}
    p.routes = {}
    for (name, a, b) in p.room_routes:
        pa = tgt[a] if a in tgt else tuple(float(v) for v in a[3:].split(","))
        pb = tgt[b] if b in tgt else tuple(float(v) for v in b[3:].split(","))
        p.routes[name] = g.path(pa, pb)
    p.area = float(g.floor.sum()) * CELL * CELL
    p.unreach = [k for k, v in p.dist.items() if not np.isfinite(v)]
    opened = ndimage.binary_dilation(g.comfort, structure=disk(COMFORT / 2 / CELL))
    pinch = g.free & ~opened
    for (x, y, a, _) in p.seats:
        cx, cy = g.cxy(x, y); r = 3
        pinch[max(0, cy - r):cy + r + 1, max(0, cx - r):cx + r + 1] = False
    for dd in p.doors:
        pinch[g.cells(p.trigger(dd))] = False
    lab, n = ndimage.label(pinch)
    p.pinch = pinch
    p.pinch_spots = [ndimage.center_of_mass(pinch, lab, i + 1) for i in range(n) if (lab == i + 1).sum() >= 3]
    p.pinch_spots = [(g.ox + c[1] * CELL, g.oy + c[0] * CELL) for c in p.pinch_spots]
    comp, _ = ndimage.label(g.comfort)
    ax, ay = g.cxy(*arrive)
    main = comp[ay, ax] if g.comfort[ay, ax] else np.bincount(comp.ravel())[1:].argmax() + 1
    mc = np.argwhere(comp == main)
    p.comfort_fail = []
    for (label, (x, y)) in [(dd["label"], p.door_line(dd)[1]) for dd in p.doors] + [(u[2], (u[0], u[1])) for u in p.uses]:
        cx, cy = g.cxy(x, y)
        dmin = math.sqrt(((mc[:, 0] - cy) ** 2 + (mc[:, 1] - cx) ** 2).min()) * CELL
        if dmin > 70: p.comfort_fail.append("%s (%d px)" % (label, dmin))
    fl, _ = ndimage.label(g.free)
    p.pockets = int(((fl != fl[ay, ax]) & g.free).sum() * CELL * CELL)
    p.approach_hits = 0
    for key, (L_, pts) in p.routes.items():
        for (x, y, a, grp) in p.seats:
            fx, fy = fvec(a); ap = (x + fx * 40, y + fy * 40)
            if min(seg_dist(ap, a_, b_) for a_, b_ in zip(pts, pts[1:])) < 24: p.approach_hits += 1
    fx0, fy0, fx1, fy1 = p.floor_bounds()
    p.south_bad = [lbl for (r, lbl, k) in p.blocks if k in ("use", "new") and r[1] + r[3] >= fy1 - 4]
    p.faces = sum(1 for (_, _, a, _) in p.seats if fvec(a)[1] > -0.2)
    p.tv_bad, p.clear_bad = [], []
    return p


def room_sheet(p):
    W = 2000
    sc = Scene(W, 1900)
    sc.text(26, 28, "NEVER DIE IN VAIN  -  PHASE 2 ROOM PLAN: %s" % p.name, 25, bold=True, anchor="start")
    sc.text(26, 56, p.tagline + ".", 14, fill=SUB, anchor="start")
    sc.text(26, 75, "Drawn by tools/lobby_redesign.py with the lobby's rules (H3c): game world px; walking distances measured by pathfinding round the collision.", 12.5, fill=SUB, anchor="start")
    bx, by, ex, ey = p.bounds()
    avail_w, avail_h = 1300, 980
    S = min(avail_w / (ex - bx), avail_h / (ey - by), 0.72)
    w, h = (ex - bx) * S, (ey - by) * S
    ox = 130 + (avail_w - 90 - w) / 2; oy = 150
    draw_plan(sc, p, ox, oy, S)
    scale_bar(sc, 40, oy + h + 60, S)
    LX = 1420
    ly = legend(sc, LX, 112, p)
    ly += 14
    sc.text(LX, ly, "MEASURED  (walk / run)", 15, bold=True, anchor="start"); ly += 20
    for (name, a, b) in p.room_routes:
        v = p.routes[name][0]
        sc.text(LX + 6, ly, name, 11.5, anchor="start"); sc.text(LX + 400, ly, "%4d px  %s" % (v, secs(v)), 11.5, anchor="end"); ly += 16
    ly += 4
    groups = {}
    for (_, _, _, gname) in p.seats: groups[gname] = groups.get(gname, 0) + 1
    sc.text(LX, ly, "SEATS: %d   (faces to the camera or side-on: %d)   + %d STANDING SPOTS" % (len(p.seats), p.faces, len(p.stands)), 13.5, bold=True, anchor="start"); ly += 18
    if groups: sc.text(LX + 6, ly, ", ".join("%s %d" % (k, v) for k, v in groups.items()), 11.5, anchor="start"); ly += 18
    sc.text(LX, ly, "FLOOR: ~%.2f M px^2  (~%.1f screens)" % (p.area / 1e6, p.area / (950 * 530)), 13.5, bold=True, anchor="start"); ly += 22
    sc.text(LX, ly, "CHECKS", 13.5, bold=True, anchor="start"); ly += 17
    ck = [("interactables against a south wall", "none" if not p.south_bad else ", ".join(p.south_bad)),
          ("pinch points under 84 px", "none" if not p.pinch_spots else "%d (red)" % len(p.pinch_spots)),
          ("targets not reachable 84 px wide", "none" if not p.comfort_fail else ", ".join(p.comfort_fail)),
          ("unreachable pockets", "none" if p.pockets < 2000 else "%d px^2" % p.pockets),
          ("seat approach spots on the routes", str(p.approach_hits))]
    for (k, v) in ck:
        ok = v in ("none", "0")
        sc.text(LX + 6, ly, k, 11.5, anchor="start"); sc.text(LX + 400, ly, v, 11.5, anchor="end", bold=not ok, fill=INK if ok else WARN); ly += 16
    ny = int(max(oy + h + 110, ly + 30))
    colx = [26, 690, 1350]
    blocks = [("BOTTOM-SIDE READABILITY", p.read_notes), ("WALKABILITY + COLLISION", WALK_COMMON), p.third]
    bh = 0
    for (x, (title, items)) in zip(colx, blocks):
        yy = ny
        sc.text(x, yy, title, 14, bold=True, anchor="start", fill="#0f6b60" if "READ" in title else ("#1e5aa8" if "WALK" in title else INK)); yy += 20
        for t in items:
            for i, chunk in enumerate(wrap(t, 92 if x < 1300 else 86)): sc.text(x + 8, yy, ("- " if i == 0 else "   ") + chunk, 11.2, anchor="start"); yy += 15
            yy += 3
        bh = max(bh, yy - ny)
    sc.h = int(ny + bh + 30)
    return sc


ROOM_PLANS = {"quarters": room_quarters, "showers": room_showers, "hangar": room_hangar}


def rooms_main():
    for key, fn in ROOM_PLANS.items():
        p = metrics_room(fn())
        im = room_sheet(p).raster(2)
        im.save(os.path.join(OUT, "room_%s.png" % key), optimize=True)
        print("wrote room_%s.png" % key, im.size)
        for (name, a, b) in p.room_routes: print("   %-32s %5d px  %s" % (name, p.routes[name][0], secs(p.routes[name][0])))
        print("   seats %d (faces %d), stands %d, floor %.2f M px^2" % (len(p.seats), p.faces, len(p.stands), p.area / 1e6))
        print("   pinch at", [(int(x), int(y)) for x, y in p.pinch_spots], " comfort fails", p.comfort_fail, " pockets px2", p.pockets, " unreach", p.unreach, " south", p.south_bad, " approach", p.approach_hits)


# ---------------------------------------------------------------- layout lock: snapshot + item-by-item diff (2026-10-16)
# From H3 on, every revision is built as an exact copy of the previous plan (its function called, then only the
# Developer's named edits applied), and the sheet carries a CHANGED THIS ROUND box from diff(previous, this).
def snapshot(p):
    """Every placed item of a plan, keyed stably, with its geometry: doors, furniture, seats, signs, zones, floor
    marks, walls (floor rects), standing spots, arrival points, plants, lamps, decor, keep-clear zones, flags."""
    out = {}
    def put(k, v):
        n = 0
        while ("%s#%d" % (k, n)) in out: n += 1
        out["%s#%d" % (k, n)] = v
    r_ = lambda r: tuple(int(round(v)) for v in r)
    for d in p.doors: out["door:" + d["id"]] = dict(label=d["label"], side=d["side"], c=d["c"], w=d["w"], kind=d["kind"], line=d.get("line"), to=d["to"])
    for (r, lbl, kind) in p.blocks: put("prop:%s" % (lbl or kind), dict(rect=r_(r), kind=kind))
    groups = {}
    for (x, y, a, g) in p.seats:
        groups[g] = groups.get(g, -1) + 1
        out["seat:%s#%d" % (g, groups[g])] = dict(at=(int(round(x)), int(round(y))), facing=int(round(math.degrees(a))))
    for (x, y, w, h, t, col, kind) in p.signs: put("sign:%s/%s" % (t, kind), dict(rect=r_((x, y, w, h)), colour=col))
    for z in p.zones: put("zone:%s" % z[1], dict(rect=r_(z[0]), label_at=r_(z[2]) if len(z) > 2 else None))
    for (x, y, dr, t) in p.floor_marks: put("mark:%s" % t, dict(at=(x, y), dir=dr))
    for r in p.floor if len(p.floor) < 10 else []: put("wall:floor rect", dict(rect=r_(r)))
    for poly in p.walk_polys: put("wall:outline", dict(vertices=tuple(r_(v) for v in poly)))
    for (x, y, kind) in p.stands: put("stand:%s" % kind, dict(at=(x, y)))
    for i, sp in enumerate(p.spawns): out["arrival:#%d" % i] = dict(at=sp)
    for pl in p.plants: put("plant", dict(at=pl))
    for la in p.lamps: put("lamp", dict(at=la))
    for (r, lbl) in p.decor: put("decor:%s" % (lbl or "chair"), dict(rect=r_(r)))
    for (r, lbl) in p.keep_clear: put("keep:%s" % lbl, dict(rect=r_(r)))
    out["flag:tv_at"] = dict(v=p.tv_at); out["flag:route3"] = dict(v=p.route3); out["flag:south_slides"] = dict(v=p.south_slides)
    out["flag:side_edge"] = dict(v=p.side_edge)
    return out


def diff(a, b):
    """Lines describing what changed from plan a to plan b (added / removed / changed, with the old and new values)."""
    A, B = snapshot(a), snapshot(b)
    lines = []
    for k in sorted(set(A) | set(B)):
        if k not in A: lines.append(("+", k, "added: %s" % fmt(B[k])))
        elif k not in B: lines.append(("-", k, "removed (was %s)" % fmt(A[k])))
        elif A[k] != B[k]:
            ch = ["%s %s -> %s" % (f, A[k].get(f), B[k].get(f)) for f in sorted(set(A[k]) | set(B[k])) if A[k].get(f) != B[k].get(f)]
            lines.append(("~", k, "; ".join(ch)))
    return lines


def fmt(v):
    return ", ".join("%s %s" % (k, x) for k, x in v.items() if x is not None)


# ---------------------------------------------------------------- pathfinding and checks
class Grid:
    def __init__(s, p):
        x0, y0, x1, y1 = p.bounds()
        s.ox, s.oy = x0, y0
        s.nx, s.ny = int((x1 - x0) / CELL) + 2, int((y1 - y0) / CELL) + 2
        free = np.zeros((s.ny, s.nx), bool)
        for r in p.floor:
            x, y, w, h = r
            ys = slice(int(math.ceil((y - s.oy) / CELL - 0.5)), int(math.ceil((y + h - s.oy) / CELL - 0.5)))
            xs = slice(int(math.ceil((x - s.ox) / CELL - 0.5)), int(math.ceil((x + w - s.ox) / CELL - 0.5)))
            free[ys, xs] = True
        s.floor = free.copy()
        for r in p.coll(): free[s.cells(r)] = False
        s.raw = free
        s.edt = ndimage.distance_transform_edt(free) * CELL
        s.free = s.edt >= R_PILOT
        s.comfort = s.edt >= COMFORT / 2
        idx = -np.ones(s.free.shape, int)
        ids = np.argwhere(s.free)
        idx[s.free] = np.arange(len(ids))
        s.idx, s.ids = idx, ids
        rows, cols, data = [], [], []
        for dy, dx in [(0, 1), (1, 0), (1, 1), (1, -1)]:
            ya, yb = slice(0, s.ny - dy), slice(dy, s.ny)
            xa, xb = (slice(0, s.nx - dx), slice(dx, s.nx)) if dx >= 0 else (slice(-dx, s.nx), slice(0, s.nx + dx))
            ia, ib = idx[ya, xa], idx[yb, xb]
            m = (ia >= 0) & (ib >= 0)
            if dx and dy: m &= (idx[ya, xb] >= 0) & (idx[yb, xa] >= 0)
            rows += list(ia[m]); cols += list(ib[m]); data += [math.hypot(dx, dy) * CELL] * int(m.sum())
        n = len(ids)
        s.g = csr_matrix((data + data, (rows + cols, cols + rows)), shape=(n, n))

    def cells(s, r):
        x, y, w, h = r
        return (slice(max(0, int(round((y - s.oy) / CELL))), max(0, int(round((y + h - s.oy) / CELL)))),
                slice(max(0, int(round((x - s.ox) / CELL))), max(0, int(round((x + w - s.ox) / CELL)))))

    def cxy(s, x, y): return int(round((x - s.ox) / CELL)), int(round((y - s.oy) / CELL))

    def node(s, x, y):
        cx, cy = s.cxy(x, y)
        if 0 <= cy < s.ny and 0 <= cx < s.nx and s.idx[cy, cx] >= 0: return s.idx[cy, cx]
        d = (s.ids[:, 0] - cy) ** 2 + (s.ids[:, 1] - cx) ** 2
        return int(np.argmin(d))

    def pt(s, i):
        cy, cx = s.ids[i]
        return (s.ox + cx * CELL, s.oy + cy * CELL)

    def from_(s, x, y):
        src = s.node(x, y)
        d, pred = dijkstra(s.g, indices=src, return_predecessors=True)
        return src, d, pred

    def path(s, start, goal):
        src, d, pred = s.from_(*start)
        t = s.node(*goal)
        pts, i = [], t
        while i >= 0 and i != src:
            pts.append(i); i = pred[i]
        pts.append(src)
        return float(d[t]), s.pull([s.pt(i) for i in reversed(pts)])

    def los(s, a, b):
        n = int(max(abs(b[0] - a[0]), abs(b[1] - a[1])) / (CELL / 2)) + 1
        for k in range(n + 1):
            cx, cy = s.cxy(a[0] + (b[0] - a[0]) * k / n, a[1] + (b[1] - a[1]) * k / n)
            if not (0 <= cy < s.ny and 0 <= cx < s.nx and s.free[cy, cx]): return False
        return True

    def pull(s, pts):
        out, i = [pts[0]], 0
        while i < len(pts) - 1:
            j = len(pts) - 1
            while j > i + 1 and not s.los(pts[i], pts[j]): j -= 1
            out.append(pts[j]); i = j
        return out


def seg_dist(p, a, b):
    ax, ay = a; bx, by = b; px, py = p
    dx, dy = bx - ax, by - ay
    L = dx * dx + dy * dy
    t = 0 if L == 0 else max(0, min(1, ((px - ax) * dx + (py - ay) * dy) / L))
    return math.hypot(px - ax - t * dx, py - ay - t * dy)


def metrics(p):
    g = Grid(p)
    p.grid = g
    arrive = p.spawns[0]
    _, d, _ = g.from_(*arrive)
    p.dist = {dd["id"]: float(d[g.node(*p.door_line(dd)[1])]) for dd in p.doors}
    tgt = {dd["id"]: p.door_line(dd)[1] for dd in p.doors}
    p.routes["kurenai"] = g.path(tgt["office"], tgt["briefing"])
    ready = [s_ for s_ in p.seats if s_[3] == "ready"]
    p.routes["wing"] = g.path((ready[0][0], ready[0][1]), tgt["briefing"])
    p.routes["arrive"] = g.path(tgt[p.route3[0]], tgt[p.route3[1]]) if p.route3 else g.path(arrive, tgt["hangar"])
    _, db, _ = g.from_(*tgt["briefing"])
    p.seat_to_brief = [float(db[g.node(x, y)]) for (x, y, a, grp) in p.seats]
    p.area = float(g.floor.sum()) * CELL * CELL - sum(r[2] * r[3] for (r, _, _) in p.holes)
    p.unreach = [k for k, v in p.dist.items() if not np.isfinite(v)]
    # PINCH: walkable (pilot fits) but not within an 84 px-wide space, away from the seats' own sockets
    opened = ndimage.binary_dilation(g.comfort, structure=disk(COMFORT / 2 / CELL))
    pinch = g.free & ~opened
    for (x, y, a, _) in p.seats:  # a seat's socket (sitting down, getting up) is meant to be snug
        fx, fy = fvec(a)
        for k in (0,):
            cx, cy = g.cxy(x + fx * 30 * k, y + fy * 30 * k); r = 3
            pinch[max(0, cy - r):cy + r + 1, max(0, cx - r):cx + r + 1] = False
    for dd in p.doors:  # a doorway is its own opening
        t = p.trigger(dd); pinch[g.cells(t)] = False
    lab, n = ndimage.label(pinch)
    p.pinch = pinch
    p.pinch_spots = [ndimage.center_of_mass(pinch, lab, i + 1) for i in range(n) if (lab == i + 1).sum() >= 3]
    p.pinch_spots = [(g.ox + c[1] * CELL, g.oy + c[0] * CELL) for c in p.pinch_spots]
    # COMFORT: every door, threshold and interactable reached from the arrival through 84 px-wide space
    comp, _ = ndimage.label(g.comfort)
    ax, ay = g.cxy(*arrive)
    main = comp[ay, ax] if g.comfort[ay, ax] else np.bincount(comp.ravel())[1:].argmax() + 1
    mc = np.argwhere(comp == main)
    p.comfort_fail = []
    targets = [(dd["label"], p.door_line(dd)[1]) for dd in p.doors] + [(u[2], (u[0], u[1])) for u in p.uses]
    for (label, (x, y)) in targets:
        cx, cy = g.cxy(x, y)
        dmin = math.sqrt(((mc[:, 0] - cy) ** 2 + (mc[:, 1] - cx) ** 2).min()) * CELL
        if dmin > 70: p.comfort_fail.append("%s (%d px)" % (label, dmin))
    # dead-end pockets: walkable pieces not connected to the arrival at all
    fl, _ = ndimage.label(g.free)
    p.pockets = int(((fl != fl[ay, ax]) & g.free).sum() * CELL * CELL)
    # seat approach spots on the measured routes
    p.approach_hits = 0
    for key in ("arrive", "kurenai", "wing"):
        if key == "arrive" and p.route3 and p.route3[0] == "briefing": pass
        pts = p.routes[key][1]
        for (x, y, a, grp) in p.seats:
            if key == "wing" and grp == "ready": continue
            fx, fy = fvec(a); ap = (x + fx * 40, y + fy * 40)
            if min(seg_dist(ap, a_, b_) for a_, b_ in zip(pts, pts[1:])) < 24: p.approach_hits += 1
    # bottom side: interactables against a south wall, faces shown
    fx0, fy0, fx1, fy1 = p.floor_bounds()
    p.south_bad = [lbl for (r, lbl, k) in p.blocks if k in ("use", "new") and r[1] + r[3] >= fy1 - 4]
    p.faces = sum(1 for (_, _, a, _) in p.seats if fvec(a)[1] > -0.2)
    p.tv_bad = []
    if p.tv_at:
        for i, (x, y, a, grp) in enumerate(p.seats):
            if grp != "tv": continue
            fx, fy = fvec(a); dx, dy = p.tv_at[0] - x, p.tv_at[1] - y; L_ = math.hypot(dx, dy)
            ang = math.degrees(math.acos(max(-1, min(1, (fx * dx + fy * dy) / L_))))
            # the facing ray must hit the screen (the TV's span on its wall) and nothing may block the sight line
            hit = abs(fy) < 1e-6 and min(r[1] for (r, l_, k_) in p.blocks if k_ == "tv") <= y <= max(r[1] + r[3] for (r, l_, k_) in p.blocks if k_ == "tv")
            blocked = False
            for (r, l_, k_) in p.blocks:
                if k_ == "tv" or (r[0] <= x <= r[0] + r[2] and r[1] <= y <= r[1] + r[3]): continue
                if r[0] < max(x, p.tv_at[0]) and r[0] + r[2] > min(x, p.tv_at[0]) and r[1] < y < r[1] + r[3] and k_ != "furn": blocked = True
                if l_ in ("TV",) or (k_ == "furn" and l_ not in ("table",) and r[0] < max(x, p.tv_at[0]) and r[0] + r[2] > min(x, p.tv_at[0]) and r[1] < y < r[1] + r[3]): blocked = True
            if ang > 40 or not hit or blocked: p.tv_bad.append(i)
    p.clear_bad = []
    for (kr, klabel) in p.keep_clear:
        for (r, lbl, kind) in p.blocks:
            if kind == "pool": continue
            if r[0] < kr[0] + kr[2] and r[0] + r[2] > kr[0] and r[1] < kr[1] + kr[3] and r[1] + r[3] > kr[1]: p.clear_bad.append(lbl or kind)
        fx0_, fy0_, fx1_, fy1_ = kr[0], kr[1], kr[0] + kr[2], kr[1] + kr[3]
        inside = [(x_, y_) for (x_, y_, w_, h_) in p.floor if True]
        cx0, cy0 = g.cxy(fx0_, fy0_); cx1, cy1 = g.cxy(fx1_, fy1_)
        if not g.floor[max(0, cy0):cy1, max(0, cx0):cx1].all(): p.clear_bad.append("outside the floor")
    return p


def disk(r):
    r = int(math.ceil(r))
    y, x = np.ogrid[-r:r + 1, -r:r + 1]
    return x * x + y * y <= r * r


def arrival_centre(p):
    return (sum(x for x, _ in p.spawns) / len(p.spawns), sum(y for _, y in p.spawns) / len(p.spawns))


# ---------------------------------------------------------------- drawing
def draw_plan(sc, p, ox, oy, S, small=False, grid=False):
    bx, by, ex, ey = p.bounds()
    T = lambda x, y: (ox + (x - bx) * S, oy + (y - by) * S)
    def R(r, **k): a = T(r[0], r[1]); sc.rect(a[0], a[1], r[2] * S, r[3] * S, **k)
    fs = 0.75 if small else 1.0
    fx0, fy0, fx1, fy1 = p.floor_bounds()
    # walls; the part facing away from the camera (below south_cut) cut away to a low rim
    if p.rim_spans:
        for r in p.wall: R(r, fill=WALL)
        for (a0, a1, yy) in p.rim_spans: R((a0, yy, a1 - a0, 32), fill=BG)
        for (a0, a1, yy) in p.rim_spans: R((a0 + 22, yy, a1 - a0 - 44, 10), fill=RIM)
    for r in ([] if p.rim_spans else p.wall):
        if r[1] + r[3] <= p.south_cut: R(r, fill=WALL)
        elif r[1] < p.south_cut: R((r[0], r[1], r[2], p.south_cut - r[1]), fill=WALL)
    for r in ([] if p.rim_spans else p.floor):
        if r[1] + r[3] > p.south_cut: R((r[0] - 10, r[1], r[2] + 20, r[3]), fill=RIM)
    if not p.rim_spans: R((min(r[0] for r in p.floor if r[1] + r[3] >= fy1 - 1) - 10, fy1, max(r[0] + r[2] for r in p.floor if r[1] + r[3] >= fy1 - 1) - min(r[0] for r in p.floor if r[1] + r[3] >= fy1 - 1) + 20, 10), fill=RIM)
    if p.south_cut >= fy1 and not p.rim_spans:  # a rectangle: its side walls stop at the rim
        R((fx0 - 32, fy1 - 2, 32, 12), fill=RIM); R((fx1, fy1 - 2, 32, 12), fill=RIM)
    for r in p.floor: R(r, fill=FLOOR)
    for (x, y, w, h) in p.floor:
        for gx in range(int(x // 100 + 1) * 100, int(x + w), 100):
            a = T(gx, y); b = T(gx, y + h); sc.line(a[0], a[1], b[0], b[1], stroke=GRID, sw=1)
        for gy in range(int(y // 100 + 1) * 100, int(y + h), 100):
            if gy >= y: a = T(x, gy); b = T(x + w, gy); sc.line(a[0], a[1], b[0], b[1], stroke=GRID, sw=1)
    for z in p.zones:
        r, label = z[0], z[1]
        R(r, stroke=ZONE, sw=1.4, dash=(8, 5))
        a = T(*z[2]); sc.text(a[0], a[1], label, 11 * fs, fill="#b0944a", bold=True)
    for (r, kind, label) in p.holes:
        R((r[0] - 16, r[1] - 16, r[2] + 32, r[3] + 32), fill=GLASS)
        R(r, fill=GARDEN_F, stroke="#4f8a45", sw=1.2)
        c = T(r[0] + r[2] / 2, r[1] + r[3] / 2)
        for (tx_, ty_) in [(-300, 120), (-160, 150), (300, -150), (-320, -40)]:
            q = T(r[0] + r[2] / 2 + tx_, r[1] + r[3] / 2 + ty_); sc.circle(q[0], q[1], 34 * S, fill="#a9d39c", stroke="#4f8a45", sw=1.2)
        sc.circle(c[0] + 150 * S, c[1] + 60 * S, 90 * S, fill="#bcdcf0", stroke="#5b8fb0", sw=1.2)
        sc.text(c[0], c[1] - 60 * S, label, 13 * fs, bold=True, fill="#3d6b35")
        if not small: sc.text(c[0], c[1] - 60 * S + 16, "(not walkable; glass walls, seen from all sides)", 10.5, fill="#3d6b35")
    for (x, y, dr, txt) in p.floor_marks:  # painted wayfinding: chevrons + the room names, in the hub's yellow
        vx, vy = {"N": (0, -1), "S": (0, 1), "E": (1, 0), "W": (-1, 0)}[dr]
        px_, py_ = -vy, vx
        for k in range(2):
            tip = (x + vx * (34 + k * 16), y + vy * (34 + k * 16))
            bl = (tip[0] - vx * 16 + px_ * 18, tip[1] - vy * 16 + py_ * 18); br = (tip[0] - vx * 16 - px_ * 18, tip[1] - vy * 16 - py_ * 18)
            a, b_, c_ = T(*bl), T(*tip), T(*br)
            sc.line(a[0], a[1], b_[0], b_[1], stroke="#d9a62a", sw=2.4); sc.line(b_[0], b_[1], c_[0], c_[1], stroke="#d9a62a", sw=2.4)
        q = T(x, y)
        if vx: sc.text(q[0] + vx * 14, q[1], txt, 9.5 * fs, bold=True, fill="#b7861a", anchor="end" if vx > 0 else "start")
        else: sc.text(q[0], q[1] + (14 if vy < 0 else -14), txt, 9.5 * fs, bold=True, fill="#b7861a")
    for r in p.rails:
        R(r, fill="#8b93a5")
    if p.rails:
        a = T(fx0, 443); b = T(fx1, 443); sc.line(a[0], a[1], b[0], b[1], stroke="#8b93a5", sw=1.2, dash=(3, 4))
    if p.tv_at and not small:
        for (x, y, a, grp) in p.seats:
            if grp == "tv":
                q0 = T(x, y); q1 = T(*p.tv_at); sc.line(q0[0], q0[1], q1[0], q1[1], stroke="#3fae7a", sw=1.2, dash=(2, 3))
    for (r, label) in p.keep_clear:
        R(r, fill=None, stroke="#2f8a52", sw=1.6, dash=(6, 4))
    for (r, label) in p.areas:
        a = T(r[0] + r[2] / 2, r[1] + 16); sc.text(a[0], a[1], label, 12 * fs, bold=True, fill="#9aa3b5")
    for (r, label) in p.decor:
        if label in ("wall map", "window strip", "mirror", "apron door"): R(r, fill="#cfe0f5", stroke=FURN_S, sw=1)
        else: R(r, fill="#edf0f6", stroke=FURN_S, sw=1, rx=4)
    for (r, label, kind) in p.blocks:
        if kind == "use": R(r, fill=USE_F, stroke=USE_S, sw=2, rx=3)
        elif kind == "new": R(r, fill=NEW_F, stroke=NEW_S, sw=2, rx=3, dash=(6, 3))
        elif kind == "pool":
            R(r, fill="#6b4a2b", stroke="#3d2a17", sw=1.5, rx=4); R((r[0] + 14, r[1] + 14, r[2] - 28, r[3] - 28), fill="#2f8a52")
            for (px_, py_) in [(0, 0), (0.5, 0), (1, 0), (0, 1), (0.5, 1), (1, 1)]:
                q = T(r[0] + 14 + px_ * (r[2] - 28), r[1] + 14 + py_ * (r[3] - 28)); sc.circle(q[0], q[1], max(2, 8 * S), fill="#111")
        elif kind == "tv": R(r, fill="#22303f", stroke="#3fae7a", sw=2, rx=2); cc = T(r[0] + r[2], r[1] + 8); sc.rect(cc[0] - 3, cc[1], 3, (r[3] - 16) * S, fill="#7fd6ff")
        elif kind == "plant": R(r, fill="#e4f2df", stroke="#4f8a45", sw=1.2, rx=10); c = T(r[0] + r[2] / 2, r[1] + r[3] / 2 - 10); sc.circle(c[0], c[1], 90 * S, fill="#cfe8c9", stroke="#4f8a45", sw=1.5)
        else: R(r, fill=FURN_F, stroke=FURN_S, sw=1.3, rx=3)
        c = T(r[0] + r[2] / 2, r[1] + r[3] / 2)
        if label and small:
            if kind in ("use", "new"): sc.text(c[0], c[1], label, 7.5, fill=INK, bold=True)
        elif label:
            if kind == "plant": sc.text(c[0], c[1] - 10 * S, label, 10, fill="#3d6b35", bold=True)
            elif kind == "pool": sc.text(c[0], c[1], label, 10, fill="#ffffff", bold=True)
            elif kind == "tv": sc.text(T(r[0], 0)[0], T(0, r[1])[1] - 9, "TV (side-on stand)", 10, fill=INK, bold=True, anchor="start")
            elif r[2] < 75 and r[3] > r[2] and kind in ("use", "new"):
                left = r[0] < (fx0 + fx1) / 2
                sc.text(T(r[0] + (0 if left else r[2]), 0)[0], T(0, r[1])[1] - 9, label, 10, fill=INK, bold=True, anchor="start" if left else "end")
            elif max(r[2], r[3]) * S > 40 or kind in ("use", "new"):
                sc.text(c[0], c[1], label, 10, fill=INK, bold=kind in ("use", "new"))
    for (x, y) in p.plants:
        c = T(x, y); sc.circle(c[0], c[1], 20 * S, fill="#cfe8c9", stroke="#4f8a45", sw=1.3)
    for (x, y) in p.lamps:
        c = T(x, y); sc.circle(c[0], c[1], max(3, 8 * S), fill="#ffe9a8", stroke="#b38a00", sw=1.2)
    # doors: N / E / W leaves in the wall; S exits are open thresholds on the floor
    for d in p.doors:
        line, _ = p.door_line(d)
        w = d["w"]; c = d["c"]
        fut = d["kind"] == "future"
        fcol, scol = (FUT_F, FUT_S) if fut else (DOOR_F, DOOR_S)
        if d["side"] == "S":
            a = T(c - w / 2, line - 44); sc.rect(a[0], a[1], w * S, 44 * S, fill="#f6ead8" if not fut else "#efedea", stroke=scol, sw=1.4, dash=(5, 3) if fut else None)
            b = T(c - w / 2 - 4, line); sc.rect(b[0], b[1] - 1, (w + 8) * S, 12 * S, fill=BG)  # a gap in the rim
            for k in range(3):  # chevrons pointing out of the room
                q = T(c, line - 34 + k * 12)
                sc.line(q[0] - 14 * S * 3, q[1], q[0], q[1] + 8 * S, stroke=scol, sw=1.6); sc.line(q[0], q[1] + 8 * S, q[0] + 14 * S * 3, q[1], stroke=scol, sw=1.6)
            if p.south_slides and not fut:  # sliding panels in the rim, drawn open: two slabs parked in the wall either side, closed outline dashed
                for (sx0, sx1) in [(c - w / 2 - w * 0.45, c - w / 2), (c + w / 2, c + w / 2 + w * 0.45)]:
                    q = T(sx0, line - 2); sc.rect(q[0], q[1], (sx1 - sx0) * S, 14 * S, fill="#5b6a85", stroke="#232a38", sw=1)
                q = T(c - w / 2, line - 2); sc.rect(q[0], q[1], w * S, 14 * S, stroke="#5b6a85", sw=1, dash=(3, 3))
            if fut:
                q0 = T(c - w / 2, line - 44); q1 = T(c + w / 2, line)
                sc.line(q0[0], q0[1], q1[0], q1[1], stroke=FUT_S, sw=2); sc.line(q0[0], q1[1], q1[0], q0[1], stroke=FUT_S, sw=2)
            lp = T(c, line + 10)
            sc.text(lp[0], lp[1] + 14, d["label"], (15 if not fut else 12.5) * fs, bold=True, fill=scol)
            if not small: sc.text(lp[0], lp[1] + 30, (("sliding door > " if p.south_slides else "open threshold > ") if not fut else "taped threshold > ") + d["to"], 10, fill=SUB)
        elif d["side"] == "N":
            a = T(c - w / 2, line - 32); sc.rect(a[0], a[1], w * S, 32 * S, fill=fcol, stroke=scol, sw=1.5, dash=(4, 3) if fut else None)
            if not fut:
                hinge = T(c - w / 2, line)
                sc.line(hinge[0], hinge[1], hinge[0], hinge[1] + w * 0.8 * S, stroke=scol, sw=2.4)
                sc.arc(hinge[0], hinge[1], w * 0.8 * S, 0, 90, stroke=scol, sw=1.1, dash=(4, 3))
            lp = T(c, line - 32)
            sc.text(lp[0], lp[1] - 12, d["label"], 12.5 * fs, bold=True, fill=scol)
            if not small: sc.text(lp[0], lp[1] - 26, "> " + d["to"], 10, fill=SUB)
        elif p.side_edge:  # seen from above: an opening in the wall's top edge, jambs either side, a threshold strip on the floor
            out = -1 if d["side"] == "W" else 1
            a = T(line + min(0, out) * 32, c - w / 2); sc.rect(a[0], a[1], 32 * S, w * S, fill="#c9ced8" if not fut else FUT_F)
            for jy in (c - w / 2 - 10, c + w / 2):
                j = T(line + min(0, out) * 32 - 2, jy); sc.rect(j[0], j[1], 36 * S, 10 * S, fill="#232a38")
            t0 = T(line - (12 if out > 0 else 0), c - w / 2); sc.rect(t0[0], t0[1], 12 * S, w * S, fill="#f6ead8", stroke=scol, sw=1)
            lp = T(line + out * 32, c)
            an = "start" if out > 0 else "end"
            sc.text(lp[0] + out * 8, lp[1] - 6, d["label"], 12.5 * fs, bold=True, fill=scol, anchor=an)
            if not small: sc.text(lp[0] + out * 8, lp[1] + 9, "> " + d["to"], 10, fill=SUB, anchor=an)
        else:
            out = -1 if d["side"] == "W" else 1
            a = T(line + min(0, out) * 32, c - w / 2); sc.rect(a[0], a[1], 32 * S, w * S, fill=fcol, stroke=scol, sw=1.5, dash=(4, 3) if fut else None)
            if not fut:
                hinge = T(line, c - w / 2)
                sc.line(hinge[0], hinge[1], hinge[0] - out * w * 0.8 * S, hinge[1], stroke=scol, sw=2.4)
                sc.arc(hinge[0], hinge[1], w * 0.8 * S, 0 if out < 0 else 90, 90 if out < 0 else 180, stroke=scol, sw=1.1, dash=(4, 3))
            lp = T(line + out * 32, c)
            an = "start" if out > 0 else "end"
            sc.text(lp[0] + out * 8, lp[1] - (6 if not small else 0), d["label"], 12.5 * fs, bold=True, fill=scol, anchor=an)
            if not small: sc.text(lp[0] + out * 8, lp[1] + 9, "> " + d["to"], 10, fill=SUB, anchor=an)
        if not small and not fut: R(p.trigger(d), stroke=scol, sw=1, dash=(2, 3))
    for (x, y, w, h, txt, col, kind) in p.signs:  # lit signs
        a = T(x, y)
        if kind == "floor":
            sc.rect(a[0], a[1], w * S, h * S, fill="#efe3c0", stroke="#d9a62a", sw=1, rx=2)
            sc.text(a[0] + w * S / 2, a[1] + h * S / 2, txt, 9 * fs, bold=True, fill="#8a5a00" if col != SIGN_COL["future"] else "#b0302a")
        else:
            if kind == "hang":  # two hanger rods up into the ceiling
                for hx in (x + 12, x + w - 12):
                    q = T(hx, y); sc.line(q[0], q[1], q[0], q[1] - 26 * S, stroke="#55607a", sw=1.2)
            sc.rect(a[0], a[1], w * S, h * S, fill="#0e1a2e", stroke=col, sw=1.6 if kind in ("wall", "hang") else 1.2, rx=2, dash=(4, 2) if kind == "blade" else None)
            sc.text(a[0] + w * S / 2, a[1] + h * S / 2, txt, 9 * fs, bold=True, fill=col)
    # the collision overlay: walk outlines (green), collision rects (red), pinch cells
    if not small:
        for poly in p.walk_polys:
            q = [T(*v) for v in poly]
            for a, b in zip(q, q[1:] + q[:1]): sc.line(a[0], a[1], b[0], b[1], stroke=WALKL, sw=1.4, dash=(10, 4))
        for r in p.coll(): R(r, stroke=COLL, sw=1, dash=(4, 3))
    g = p.grid
    for (cy, cx) in np.argwhere(p.pinch):
        c = T(g.ox + cx * CELL, g.oy + cy * CELL); sc.circle(c[0], c[1], max(1.5, 3 * S), fill=PINCH)
    # routes
    rcols = [("arrive", ROUTE_A), ("wing", ROUTE_W), ("kurenai", ROUTE_K)]
    rcols += [(k, ROOM_ROUTE_COLS[i % len(ROOM_ROUTE_COLS)]) for i, k in enumerate(k_ for k_ in p.routes if k_ not in ("arrive", "wing", "kurenai"))]
    for key, col in rcols:
        if key not in p.routes: continue
        L, pts = p.routes[key]
        q = [T(*pt) for pt in pts]
        for a, b in zip(q, q[1:]): sc.line(a[0], a[1], b[0], b[1], stroke=col, sw=2.6 if not small else 2, dash=(9, 5) if key != "kurenai" else (3, 4))
        e = q[-1]; sc.circle(e[0], e[1], 4, fill=col)
    for (x, y, label, kind) in p.uses:
        c = T(x, y); f, s_ = (USE_F, USE_S) if kind == "use" else (NEW_F, NEW_S)
        if not small: sc.circle(c[0], c[1], USE_R * S, stroke=s_, sw=0.8, dash=(3, 4))
        sc.circle(c[0], c[1], 7 if not small else 5, fill=f, stroke=s_, sw=1.8)
        if not small: sc.text(c[0], c[1], "E", 8, bold=True)
    for i, (x, y, a, grp) in enumerate(p.seats):
        c = T(x, y); fx, fy = fvec(a)
        r = 6.5 if not small else 4.5
        sc.circle(c[0], c[1], r, fill={"tv": "#3fae7a", "computer": "#9a5cc6"}.get(grp, SEAT), stroke=FURN_S, sw=1)
        sc.line(c[0] + fx * r, c[1] + fy * r, c[0] + fx * (r + 7), c[1] + fy * (r + 7), stroke=FURN_S, sw=2)
        if not small: sc.text(c[0], c[1], str(i), 7.5, fill="#ffffff", bold=True)
    for (x, y, kind) in p.stands:
        c = T(x, y); r = 6 if not small else 4
        q = [(c[0], c[1] - r), (c[0] + r, c[1]), (c[0], c[1] + r), (c[0] - r, c[1])]
        for a_, b_ in zip(q, q[1:] + q[:1]): sc.line(a_[0], a_[1], b_[0], b_[1], stroke="#0f8a7c", sw=1.8)
    for (x, y) in p.spawns:
        c = T(x, y); sc.line(c[0] - 5, c[1], c[0] + 5, c[1], stroke="#8a909c", sw=1.4); sc.line(c[0], c[1] - 5, c[0], c[1] + 5, stroke="#8a909c", sw=1.4)
    if not small:  # one screen at the lounge camera's 1.35 zoom round the arrival point (south edge kept in view)
        ac = arrival_centre(p)
        cx_ = min(max(ac[0], fx0 + 475), fx1 - 475); cy_ = min(max(ac[1] - 120, fy0 + 265), fy1 + 60 - 265)
        a = T(cx_ - 475, cy_ - 265)
        sc.rect(a[0], a[1], 950 * S, 530 * S, stroke="#7d8597", sw=1.2, dash=(10, 6))
        sc.text(a[0] + 6, a[1] + 10, "one screen (camera 1.35x)", 10, fill="#7d8597", anchor="start")
    if grid:
        for (cy, cx) in np.argwhere(g.free)[::2]:
            c = T(g.ox + cx * CELL, g.oy + cy * CELL); sc.circle(c[0], c[1], 0.8, fill="#7aa0d0")
    return (ex - bx) * S, (ey - by) * S


def scale_bar(sc, x, y, S):
    for i in range(3):
        sc.rect(x + i * 100 * S, y, 100 * S, 7, fill=INK if i != 1 else "#ffffff", stroke=INK, sw=1)
    sc.text(x, y + 19, "0", 10.5); sc.text(x + 100 * S, y + 19, "100", 10.5); sc.text(x + 300 * S, y + 19, "300 px", 10.5)
    sc.circle(x + 300 * S + 70, y + 4, 14 * S, fill=SEAT, stroke=FURN_S, sw=1)
    sc.text(x + 300 * S + 84, y + 4, "= a pilot (28 px)   |   walk 150 px/s, run 270 px/s   |   3 pilots = 84 px, the narrowest gap allowed", 11, fill=SUB, anchor="start")


def secs(px): return "%.1f s / %.1f s" % (px / WALK, px / RUN)


ROOM_X = [190, 346, 507, 672, 833, 997, 1157, 1322]


def rooms_row(sc, ry, p):
    cw, gap, cx = 296, 26, 26
    hs = []
    ret = {d["id"]: d for d in p.doors}
    def back(did):
        d = ret[did]
        if d.get("where"): return d["where"]
        return "returns to the lobby's %s %s" % ({"N": "north", "S": "south", "E": "east", "W": "west"}[d["side"]], "threshold" if d["side"] == "S" else "wall")
    hs.append(room_card(sc, cx, ry, cw, "BRIEFING room", "new art; layout kept  (" + back("briefing") + ")",
        [(300, 395, 950, 455)], [(1075, 320, 125, 140), (270, 700, 80, 150), (1190, 700, 80, 150)],
        [(540, 560), (685, 560), (850, 560), (995, 560), (545, 690), (685, 690), (850, 690), (990, 690)],
        [("lobby", (720, 845, 90, 105))], [(1135, 352, "podium")], ["8 chairs: the sortie flight; newcomers wait here", "projector briefing, Kuze / Tachibana at the podium"]))
    cx += cw + gap
    hs.append(room_card(sc, cx, ry, cw, "C.O. OFFICE", "new art; layout kept  (" + back("office") + ")",
        [(240, 280, 1120, 520)], [(200, 200, 105, 290), (175, 390, 70, 410), (315, 140, 70, 150), (1150, 195, 60, 100), (555, 310, 362, 190), (1210, 310, 150, 340), (1000, 618, 75, 155), (1125, 580, 115, 225)],
        [(1158, 670), (1158, 740)], [("lobby", (692, 770, 88, 110))], [(752, 318, "Kurenai")], ["Captain Kurenai at her desk (talk)", "her OFFICE_SPOTS idle walks unchanged"]))
    cx += cw + gap
    hs.append(room_card(sc, cx, ry, cw, "HANGAR", "new art; layout kept  (" + back("hangar") + ")",
        [(255, 560, 1030, 235), (690, 780, 160, 130), (240, 905, 1060, 45), (610, 280, 320, 290)], [(700, 380, 140, 190), (395, 690, 100, 85), (1035, 695, 100, 75)],
        [], [("lobby", (700, 900, 140, 95))], [(1035, 925, "TSF terminal"), (770, 575, "bay")], ["your TSF on display; paint terminal", "a door now, not the old open stairs"]))
    cx += cw + gap
    hs.append(room_card(sc, cx, ry, cw, "QUARTERS corridor", "restored as its own area  (" + back("quarters") + ")",
        [(108, 375, 1320, 450)],
        [(218, 765, 130, 65), (363, 718, 170, 122), (547, 748, 38, 82), (607, 742, 153, 88), (765, 752, 65, 88), (835, 762, 97, 78), (948, 766, 120, 64), (1088, 742, 142, 88), (1242, 752, 73, 88)],
        [(255, 795), (315, 795), (978, 797), (1038, 797)],
        [(str(i + 1), (x - 32, 300, 64, 80)) for i, x in enumerate(ROOM_X)] + [("lobby", (1405, 606, 75, 96)), ("(bath)", (50, 606, 75, 96))],
        [], ["8 bedroom doors: claim / occupied / sealed memorial", "2 benches (4 seats); west door kept for a bath block"]))
    cx += cw + gap
    hs.append(room_card(sc, cx, ry, cw, "HALL OF HEROES", "new art; layout kept  (" + back("hall") + ")",
        [(200, 525, 1140, 250)], [(615, 565, 310, 70)], [(700, 613), (770, 613), (840, 613)],
        [("lobby", (705, 770, 135, 140))], [(770, 540, "wall of names")], ["the fallen's plaques; a bench of 3"]))
    cx += cw + gap
    if "classroom" in ret and ret["classroom"]["kind"] != "future":
        hs.append(room_card(sc, cx, ry, 230, "CLASSROOM (new)", "off the east corridor's north wall",
            [(300, 300, 1000, 500)], [(300, 420, 30, 280), (360, 520, 60, 60)] + [(x, y, 80, 40) for x in (560, 720, 880) for y in (380, 500, 620, 740)] + [(1220, y, 80, 70) for y in (340, 460, 580, 700)],
            [(x + 100, y + 20) for x in (560, 720, 880) for y in (380, 500, 620, 740)] + [(1200, y + 35) for y in (340, 460, 580, 700)],
            [("corridor", (760, 790, 110, 70))], [(330, 560, "big screen"), (1260, 460, "computers x4")],
            ["12 desks facing the side-wall screen (side-on)", "4 computer desks on the east wall (CRT view)"]))
        return max(hs)
    hs.append(room_card(sc, cx, ry, 230, "BEDROOM (x8)", "through a claimed door",
        [(360, 240, 273, 216)], [(429, 243, 138, 102), (576, 168, 57, 171)], [], [("out", (430, 452, 58, 98))],
        [(498, 360, "desk")], ["record pinboard, medals, panel"]))
    return max(hs)


def legend(sc, LX, ly, p=None):
    sc.text(LX, ly, "LEGEND", 15, bold=True, anchor="start"); ly += 24
    def key(kind, label, sub=None):
        nonlocal ly
        if kind == "use": sc.rect(LX, ly - 8, 26, 16, fill=USE_F, stroke=USE_S, sw=2, rx=3)
        elif kind == "new": sc.rect(LX, ly - 8, 26, 16, fill=NEW_F, stroke=NEW_S, sw=2, rx=3, dash=(6, 3))
        elif kind == "furn": sc.rect(LX, ly - 8, 26, 16, fill=FURN_F, stroke=FURN_S, sw=1.5, rx=3)
        elif kind == "coll": sc.rect(LX + 3, ly - 5, 20, 10, stroke=COLL, sw=1, dash=(4, 3))
        elif kind == "walk": sc.line(LX, ly, LX + 26, ly, stroke=WALKL, sw=1.4, dash=(10, 4))
        elif kind == "pinch": sc.circle(LX + 9, ly, 3, fill=PINCH); sc.circle(LX + 17, ly, 3, fill=PINCH)
        elif kind == "seat": sc.circle(LX + 13, ly, 6.5, fill=SEAT, stroke=FURN_S, sw=1); sc.line(LX + 13, ly + 6.5, LX + 13, ly + 14, stroke=FURN_S, sw=2)
        elif kind == "door": sc.rect(LX, ly - 7, 26, 14, fill=DOOR_F, stroke=DOOR_S, sw=1.5)
        elif kind == "thr": sc.rect(LX, ly - 7, 26, 14, fill="#f6ead8", stroke=DOOR_S, sw=1.4); sc.line(LX + 6, ly - 3, LX + 13, ly + 3, stroke=DOOR_S, sw=1.4); sc.line(LX + 13, ly + 3, LX + 20, ly - 3, stroke=DOOR_S, sw=1.4)
        elif kind == "fut": sc.rect(LX, ly - 7, 26, 14, fill=FUT_F, stroke=FUT_S, sw=1.5, dash=(4, 3))
        elif kind == "wall": sc.rect(LX, ly - 8, 26, 16, fill=WALL)
        elif kind == "rim": sc.rect(LX, ly - 3, 26, 6, fill=RIM)
        elif kind == "trig": sc.rect(LX, ly - 7, 26, 14, stroke=DOOR_S, sw=1, dash=(2, 3))
        elif kind == "zone": sc.rect(LX, ly - 8, 26, 16, stroke=ZONE, sw=1.4, dash=(6, 4))
        elif kind == "ring": sc.circle(LX + 13, ly, 9, stroke=USE_S, sw=0.8, dash=(3, 3)); sc.circle(LX + 13, ly, 4, fill=USE_F, stroke=USE_S, sw=1.2)
        elif kind == "spawn": sc.line(LX + 7, ly, LX + 19, ly, stroke="#8a909c", sw=1.4); sc.line(LX + 13, ly - 6, LX + 13, ly + 6, stroke="#8a909c", sw=1.4)
        elif kind in ("rk", "rw", "ra"):
            col = {"rk": ROUTE_K, "rw": ROUTE_W, "ra": ROUTE_A}[kind]
            sc.line(LX, ly, LX + 26, ly, stroke=col, sw=2.6, dash=(3, 4) if kind == "rk" else (9, 5))
        sc.text(LX + 36, ly - (6 if sub else 0), label, 12.5, bold=True, anchor="start")
        if sub: sc.text(LX + 36, ly + 8, sub, 10.5, fill=SUB, anchor="start")
        ly += 30 if sub else 22
    key("wall", "Wall (faces the camera)"); key("rim", "South rim: low cutaway, no face")
    key("door", "Door (N / E / W walls)", "arc = leaf; dashed box = its trigger"); key("thr", "Open threshold (south exits)", "step on it; no door face to read")
    key("fut", "Sealed / taped-off, a later room")
    key("furn", "Furniture art footprint"); key("coll", "Its collision (6 px inside)"); key("walk", "Walk area outline")
    key("pinch", "PINCH: walkable but under 84 px", "(none = every gap is flush or 3 pilots wide)")
    key("use", "Interactable"); key("ring", "E point + interaction radius (80 px)", "prompt above the target, any side")
    key("new", "Reserved: RECRUIT terminal")
    key("seat", "Seat + its number", "tick = the way the sitter faces")
    key("zone", "Painted floor zone"); key("spawn", "Arrival point (8 slots)")
    if p is not None and getattr(p, "room_routes", None):  # a phase 2 room plan: its own measured routes
        for i, (name, _, _) in enumerate(p.room_routes):
            sc.line(LX, ly, LX + 26, ly, stroke=ROOM_ROUTE_COLS[i % len(ROOM_ROUTE_COLS)], sw=2.6, dash=(9, 5))
            sc.text(LX + 36, ly, name + " (measured)", 12.5, bold=True, anchor="start"); ly += 22
    else:
        key("ra", p.route3[2] if (p is not None and p.route3) else "Arrival -> HANGAR (measured)"); key("rw", "Wing: ready seats -> BRIEFING"); key("rk", "Kurenai: C.O. door -> BRIEFING")
    if p is not None and any(g in ("tv", "computer") for (_, _, _, g) in p.seats):
        sc.circle(LX + 8, ly, 6.5, fill="#3fae7a", stroke=FURN_S, sw=1); sc.circle(LX + 22, ly, 6.5, fill="#9a5cc6", stroke=FURN_S, sw=1)
        sc.text(LX + 36, ly - 6, "TV seat (green) / computer seat (violet)", 12.5, bold=True, anchor="start"); sc.text(LX + 36, ly + 8, "sitting opens the TV view / the CRT terminal", 10.5, fill=SUB, anchor="start"); ly += 30
    if p is not None and p.stands:
        sc.line(LX + 13, ly - 7, LX + 20, ly, stroke="#0f8a7c", sw=1.8); sc.line(LX + 20, ly, LX + 13, ly + 7, stroke="#0f8a7c", sw=1.8); sc.line(LX + 13, ly + 7, LX + 6, ly, stroke="#0f8a7c", sw=1.8); sc.line(LX + 6, ly, LX + 13, ly - 7, stroke="#0f8a7c", sw=1.8)
        sc.text(LX + 36, ly, "Standing / idle spot (not a seat)", 12.5, bold=True, anchor="start"); ly += 22
    if p is not None and p.side_edge:
        sc.rect(LX + 8, ly - 9, 10, 18, fill="#c9ced8"); sc.rect(LX + 6, ly - 12, 14, 4, fill="#232a38"); sc.rect(LX + 6, ly + 8, 14, 4, fill="#232a38"); sc.rect(LX + 18, ly - 9, 5, 18, fill="#f6ead8", stroke=DOOR_S, sw=1)
        sc.text(LX + 36, ly - 6, "Side-wall door, seen edge-on", 12.5, bold=True, anchor="start"); sc.text(LX + 36, ly + 8, "opening + jambs + threshold strip; no leaf", 10.5, fill=SUB, anchor="start"); ly += 30
    if p is not None and p.signs:
        sc.rect(LX, ly - 8, 26, 16, fill="#0e1a2e", stroke="#5fb4ff", sw=1.6, rx=2); sc.text(LX + 36, ly - 6, "Lit sign (wall plate; dashed = blade sign)", 12.5, bold=True, anchor="start"); sc.text(LX + 36, ly + 8, "colour = the room's sign colour", 10.5, fill=SUB, anchor="start"); ly += 30
        sc.rect(LX, ly - 7, 26, 14, fill="#efe3c0", stroke="#d9a62a", sw=1); sc.text(LX + 36, ly, "Floor-painted name (south exits)", 12.5, bold=True, anchor="start"); ly += 22
        sc.line(LX + 4, ly - 6, LX + 13, ly, stroke="#d9a62a", sw=2.4); sc.line(LX + 13, ly, LX + 4, ly + 6, stroke="#d9a62a", sw=2.4); sc.line(LX + 13, ly - 6, LX + 22, ly, stroke="#d9a62a", sw=2.4); sc.line(LX + 22, ly, LX + 13, ly + 6, stroke="#d9a62a", sw=2.4)
        sc.text(LX + 36, ly, "Floor wayfinding arrow + names", 12.5, bold=True, anchor="start"); ly += 22
    return ly


def numbers(sc, p, LX, ly):
    sc.text(LX, ly, "MEASURED  (walk / run)", 15, bold=True, anchor="start"); ly += 20
    for d in p.doors:
        if d["kind"] == "future" or d["id"] == "entrance": continue
        v = p.dist[d["id"]]
        sc.text(LX + 6, ly, "arrival -> " + d["label"], 11.5, anchor="start"); sc.text(LX + 400, ly, "%4d px  %s" % (v, secs(v)), 11.5, anchor="end"); ly += 16
    K = p.routes["kurenai"][0]; Wg = p.routes["wing"][0]
    sc.text(LX + 6, ly, "Kurenai, office -> briefing", 11.5, anchor="start"); sc.text(LX + 400, ly, "%4d px  %s" % (K, secs(K)), 11.5, anchor="end"); ly += 16
    sc.text(LX + 6, ly, "Wing, ready bench -> briefing", 11.5, anchor="start"); sc.text(LX + 400, ly, "%4d px  %s" % (Wg, secs(Wg)), 11.5, anchor="end"); ly += 16
    sb = p.seat_to_brief
    sc.text(LX + 6, ly, "Any seat -> briefing (mean / worst)", 11.5, anchor="start"); sc.text(LX + 400, ly, "%d / %d px" % (sum(sb) / len(sb), max(sb)), 11.5, anchor="end"); ly += 20
    groups = {}
    for (_, _, _, gname) in p.seats: groups[gname] = groups.get(gname, 0) + 1
    sc.text(LX, ly, "SEATS: %d   (faces to the camera or side-on: %d)%s" % (len(p.seats), p.faces, ("   + %d STANDING SPOTS" % len(p.stands)) if p.stands else ""), 13.5, bold=True, anchor="start"); ly += 18
    for chunk in wrap(", ".join("%s %d" % (k, v) for k, v in groups.items()), 66): sc.text(LX + 6, ly, chunk, 11.5, anchor="start"); ly += 15
    ly += 4
    sc.text(LX, ly, "FLOOR: ~%.2f M px^2  (~%.1f screens)" % (p.area / 1e6, p.area / (950 * 530)), 13.5, bold=True, anchor="start"); ly += 16
    sc.text(LX + 6, ly, "the old hub 0.68 M px^2; the rejected v2 hall 1.89 M", 10.5, fill=SUB, anchor="start"); ly += 20
    sc.text(LX, ly, "CHECKS", 13.5, bold=True, anchor="start"); ly += 17
    ck = [("interactables against a south wall", "none" if not p.south_bad else ", ".join(p.south_bad)),
          ("pinch points under 84 px", "none" if not p.pinch_spots else "%d (red)" % len(p.pinch_spots)),
          ("targets not reachable 84 px wide", "none" if not p.comfort_fail else ", ".join(p.comfort_fail)),
          ("unreachable pockets", "none" if p.pockets < 2000 else "%d px^2" % p.pockets),
          ("seat approach spots on the 3 routes", str(p.approach_hits))]
    if p.keep_clear: ck.append(("pool cue room: anything inside it", "none" if not p.clear_bad else ", ".join(p.clear_bad)))
    if p.tv_at: ck.append(("TV seats not facing the screen", "none" if not p.tv_bad else ", ".join(str(i) for i in p.tv_bad)))
    for (k, v) in ck:
        ok = v in ("none", "0")
        sc.text(LX + 6, ly, k, 11.5, anchor="start"); sc.text(LX + 400, ly, v, 11.5, anchor="end", bold=not ok, fill=INK if ok else WARN); ly += 16
    return ly


def wrap(t, n):
    out, cur = [], ""
    for w in t.split(" "):
        if len(cur) + len(w) + 1 > n: out.append(cur); cur = w
        else: cur = (cur + " " + w).strip()
    if cur: out.append(cur)
    return out


WALK_COMMON = ["Collision is each piece's art footprint inset 6 px (red dashes), so you never snag on empty space; doors and thresholds trigger 25 px wider than the opening",
               "Every gap between furniture, or between furniture and a wall, is flush or 3 pilots (84 px) wide: the red PINCH dots would mark anything narrower",
               "Phase 2: collision is generated from the same layout data as the art; avatars slide along edges; an automated walk test visits every door, seat and E point"]


def sheet(p, grid=False):
    W = 2000
    sc = Scene(W, 3200)
    sc.text(26, 28, "NEVER DIE IN VAIN  -  NEW CENTRAL LOBBY, OPTION %s: %s" % (p.key, p.name), 25, bold=True, anchor="start")
    sc.text(26, 56, p.tagline + ".", 14, fill=SUB, anchor="start")
    sc.text(26, 75, "PHASE 1 planning schematic (not art, nothing in the game changes). Game world px; walking distances measured by pathfinding round the collision.", 12.5, fill=SUB, anchor="start")
    bx, by, ex, ey = p.bounds()
    avail_w, avail_h = 1380 - 2 * 175, 980
    S = min(avail_w / (ex - bx), avail_h / (ey - by), 0.72)
    w, h = (ex - bx) * S, (ey - by) * S
    ox = 20 + 175 + (avail_w - w) / 2; oy = 150
    draw_plan(sc, p, ox, oy, S, grid=grid)
    scale_bar(sc, 40, oy + h + 70, S)
    if p.inset:
        from PIL import Image as _I
        hub = _I.open(os.path.join(ROOT, p.inset)); iw = 520; ih = int(hub.height * iw / hub.width)
        ix, iy = 40, int(oy + h + 120)
        sc.text(ix, iy - 2, "THE ORIGINAL HUB (assets/lounge/hub.png), same orientation: H keeps its shape and door placement at ~1.75x", 12.5, bold=True, anchor="start")
        sc.rect(ix - 2, iy + 10, iw + 4, ih + 4, stroke=INK, sw=1.2)
        sc.inset_box = (ix, iy + 12, iw, ih)
        for (tx_, ty_, t_) in [(0.47, 0.06, "BRIEFING"), (0.12, 0.34, "QUARTERS"), (0.88, 0.34, "C.O. OFFICE"), (0.25, 0.93, "HALL"), (0.5, 0.95, "HANGAR")]:
            pass
        oy_inset_end = iy + 12 + ih
    else:
        oy_inset_end = 0
    ly = legend(sc, 1420, 112, p)
    ly = numbers(sc, p, 1420, ly + 14)
    ny = int(max(oy + h + 110, ly + 30, oy_inset_end + 30))
    colx = [26, 690, 1350]
    blocks = [("BOTTOM-SIDE READABILITY", p.read_notes + ["South exits trigger on stepping onto the threshold; prompts float above their target and work from any side (80 px radius)"]),
              ("WALKABILITY + COLLISION", WALK_COMMON),
              p.third or ("FOR / AGAINST", ["+ " + t for t in p.pros] + ["- " + t for t in p.cons])]
    bh = 0
    for (x, (title, items)) in zip(colx, blocks):
        yy = ny
        sc.text(x, yy, title, 14, bold=True, anchor="start", fill="#0f6b60" if "READ" in title else ("#1e5aa8" if "WALK" in title else INK)); yy += 20
        for t in items:
            for i, chunk in enumerate(wrap(t, 92 if x < 1300 else 86)): sc.text(x + 8, yy, ("- " if i == 0 and t[0] not in "+-" else "   " if i else "") + chunk, 11.2, anchor="start"); yy += 15
            yy += 3
        bh = max(bh, yy - ny)
    ry = int(max(ny + bh + 50, ly + 40))
    if p.prev_fn is not None:
        prev = p.prev_fn()
        lines = diff(prev, p)
        sc.rect(20, ry - 22, W - 40, 44 + 15 * ((len(lines) + 1) // 2) + 10, fill="#fff7e0", stroke="#d9a62a", sw=1.4, rx=8)
        sc.text(36, ry, "CHANGED THIS ROUND  (%s -> %s, item by item: + added, - removed, ~ changed; generated by diff(), nothing else moved)" % (prev.key, p.key), 14, bold=True, anchor="start", fill="#8a5a00")
        half = (len(lines) + 1) // 2
        for i, (op, k, t) in enumerate(lines):
            col_x = 36 if i < half else 1010; row = i if i < half else i - half
            txt = "%s %s: %s" % (op, k, t)
            sc.text(col_x, ry + 24 + row * 15, txt if len(txt) < 150 else txt[:147] + "...", 9.5, anchor="start", fill={"+": "#1d6b35", "-": WARN, "~": INK}[op])
        ry += 44 + 15 * half + 50
    sc.text(26, ry - 26, "THE SEPARATE ROOMS BEHIND THE DOORS  (each its own instanced area, as now; auto-scaled cards; yellow = interactable, grey dots = seats)", 15, bold=True, anchor="start")
    rh = rooms_row(sc, ry, p)
    py = int(ry + rh + 46)
    sc.rect(20, py - 22, W - 40, 150, fill="#efeee9", stroke="#c9c5b8", sw=1.2, rx=8)
    sc.text(36, py, "SEALED / TAPED-OFF DOORS ON THIS PLAN, FOR LATER ROOMS  (parked extras that can become their own instances; nothing behind them in phase 2 unless asked)", 14, bold=True, anchor="start", fill=OLD_S)
    fut = [d for d in p.doors if d["kind"] == "future"]
    rows = ["REC ROOM: pool table (8-ball, 1v1 / 2v2), darts, TV + couch, STAR GUARDIAN '86 arcade, dance floor (the jukebox stays in the lobby either way)",
            "BATH BLOCK: showers, locking stalls, basins + mirror, soaking tub (seat values 1000+ / 1100+ come back with it); can also hang off the quarters corridor's west door",
            "CLASSROOM: the old lecture hall (15 desks, lectern + big screen, 3 lore terminals) for future story use;   KITCHEN / MESS: kitchen run + breakfast bar (could share the rec room)"]
    sc.text(36, py + 24, ("This option's: " + ", ".join(d["label"] for d in fut) + ".  Any of them can take any of these.") if fut else
            "This option has none: the hub's own doors are enough for now; a later room can open off the quarters (bath) or a new door on a north or side wall.", 12, anchor="start")
    for i, t in enumerate(rows): sc.text(36, py + 48 + i * 20, "- " + t, 12, anchor="start")
    sc.h = py + 140
    return sc


def overview(plans):
    W = 2000; cw = 980
    sc = Scene(W, 2000)
    sc.text(26, 30, "NEVER DIE IN VAIN  -  NEW CENTRAL LOBBY: THE FOUR OPTIONS SIDE BY SIDE", 25, bold=True, anchor="start")
    sc.text(26, 58, "Phase 1 floorplans (schematic, game world px, one scale). Routes: green arrival -> hangar, blue wing -> briefing, pink Kurenai -> briefing. Grey bands at the bottom = low south rims; chevrons = open thresholds.", 12.5, fill=SUB, anchor="start")
    S = 0.33
    y = 100; rowh = 0
    for i, p in enumerate(plans):
        cx = 20 + (i % 2) * (cw + 10)
        if i % 2 == 0 and i: y += rowh + 30; rowh = 0
        bx, by, ex, ey = p.bounds()
        w, h = (ex - bx) * S, (ey - by) * S
        boxh = h + 240
        sc.rect(cx, y, cw, max(boxh, 640 if i < 2 and p.key != "B" else boxh), fill="#fbfaf6", stroke="#c9c5b8", sw=1.2, rx=8)
        sc.text(cx + 16, y + 24, "OPTION %s: %s%s" % (p.key, p.name, "   (RECOMMENDED)" if p.key == "C" else ""), 19, bold=True, anchor="start", fill=INK if p.key != "C" else "#0f6b60")
        for j, chunk in enumerate(wrap(p.tagline, 105)): sc.text(cx + 16, y + 46 + j * 16, chunk, 11.5, fill=SUB, anchor="start")
        draw_plan(sc, p, cx + (cw - w) / 2, y + 100, S, small=True)
        ty = y + 100 + h + 55
        sb = p.seat_to_brief
        far = max(p.dist[d["id"]] for d in p.doors if d["kind"] != "future" and d["id"] != "entrance")
        stats = ["%d seats (%d facing the camera or side-on)    floor ~%.2f M px^2    farthest door from arrival %d px (%.1f s walk)" % (len(p.seats), p.faces, p.area / 1e6, far, far / WALK),
                 "Kurenai office -> briefing %d px (%.1f s)    wing -> briefing %d px (%.1f s)    any seat -> briefing mean %d px" % (p.routes["kurenai"][0], p.routes["kurenai"][0] / WALK, p.routes["wing"][0], p.routes["wing"][0] / WALK, sum(sb) / len(sb)),
                 "south-wall interactables %s   pinch points %d   targets not reachable 84 px wide %d" % ("none" if not p.south_bad else len(p.south_bad), len(p.pinch_spots), len(p.comfort_fail))]
        for j, t in enumerate(stats): sc.text(cx + 16, ty + j * 18, t, 11.5, anchor="start")
        rowh = max(rowh, max(boxh, 640 if i < 2 and p.key != "B" else boxh))
    sc.h = int(y + rowh + 30)
    return sc


def main():
    grid = "--grid" in sys.argv
    os.makedirs(OUT, exist_ok=True)
    if "--rooms" in sys.argv:  # phase 2: the quarters, showers and hangar plans only (room_*.png)
        rooms_main()
        return
    if "--fix" in sys.argv:  # phase 2: the H3c-fix sheet only (the plan the build uses), with its diff from H3c
        p = metrics(option_h3c_fix())
        sc_ = sheet(p, grid); im = sc_.raster(2)
        if getattr(sc_, 'inset_box', None):
            from PIL import Image as _I
            x_, y_, w_, h_ = sc_.inset_box
            im.paste(_I.open(os.path.join(ROOT, p.inset)).convert('RGB').resize((int(w_), int(h_)), _I.LANCZOS), (int(x_), int(y_)))
        im.save(os.path.join(OUT, "option_H3c-fix.png"), optimize=True)
        print("wrote option_H3c-fix.png", im.size)
        print("\nDIFF H3c -> H3c-fix")
        for (op, k, t) in diff(option_h3c(), option_h3c_fix()): print("  %s %s | %s" % (op, k, t))
        print("   pinch at", [(int(x), int(y)) for x, y in p.pinch_spots], " comfort fails", p.comfort_fail, " pockets", p.pockets, " south", p.south_bad)
        return
    plans = [metrics(f()) for f in (option_a, option_b, option_c, option_d)]
    c2 = metrics(option_c2())
    c3 = metrics(option_c3())
    hh = metrics(option_h())
    h2 = metrics(option_h2())
    h3 = metrics(option_h3())
    h3b = metrics(option_h3b())
    h3c = metrics(option_h3c())
    for p in plans + [c2, c3, hh, h2, h3, h3b, h3c]:
        sc_ = sheet(p, grid); im = sc_.raster(2)
        if getattr(sc_, 'inset_box', None):
            from PIL import Image as _I
            x_, y_, w_, h_ = sc_.inset_box
            im.paste(_I.open(os.path.join(ROOT, p.inset)).convert('RGB').resize((int(w_), int(h_)), _I.LANCZOS), (int(x_), int(y_)))
        im.save(os.path.join(OUT, "option_%s.png" % p.key), optimize=True)
        print("wrote option_%s.png" % p.key, im.size)
    im = overview(plans).raster(2)
    im.save(os.path.join(OUT, "overview.png"), optimize=True)
    print("wrote overview.png", im.size)
    print()
    plans = plans + [c2, c3, hh, h2, h3, h3b, h3c]
    ids = ["briefing", "office", "hangar", "quarters", "hall"]
    print("| | " + " | ".join(p.key for p in plans) + " |")
    print("|---|" + "---|" * len(plans))
    for did in ids:
        print("| arrival -> %s | " % did + " | ".join("%d px, %.1f s" % (p.dist[did], p.dist[did] / WALK) for p in plans) + " |")
    print("| Kurenai office -> briefing | " + " | ".join("%d px, %.1f s" % (p.routes["kurenai"][0], p.routes["kurenai"][0] / WALK) for p in plans) + " |")
    print("| wing ready bench -> briefing | " + " | ".join("%d px, %.1f s" % (p.routes["wing"][0], p.routes["wing"][0] / WALK) for p in plans) + " |")
    print("| any seat -> briefing, mean / worst | " + " | ".join("%d / %d px" % (sum(p.seat_to_brief) / len(p.seat_to_brief), max(p.seat_to_brief)) for p in plans) + " |")
    print("| seats (facing camera or side-on) | " + " | ".join("%d (%d)" % (len(p.seats), p.faces) for p in plans) + " |")
    print("| floor (walkable, before furniture) | " + " | ".join("%.2f M px^2 (~%.1f screens)" % (p.area / 1e6, p.area / (950 * 530)) for p in plans) + " |")
    print("| interactables against a south wall | " + " | ".join(str(len(p.south_bad)) for p in plans) + " |")
    print("| pinch points under 84 px | " + " | ".join(str(len(p.pinch_spots)) for p in plans) + " |")
    print("| targets not reachable 84 px wide | " + " | ".join(str(len(p.comfort_fail)) for p in plans) + " |")
    print("| seat approach spots on the routes | " + " | ".join(str(p.approach_hits) for p in plans) + " |")
    for (pa, pb) in [(option_h2(), option_h3()), (option_h3(), option_h3b()), (option_h3b(), option_h3c())]:
        print("\nDIFF %s -> %s" % (pa.key, pb.key))
        for (op, k, t) in diff(pa, pb): print("  %s %s | %s" % (op, k, t))
    for p in plans:
        groups = {}
        for i, (_, _, _, g) in enumerate(p.seats): groups.setdefault(g, []).append(i)
        print(p.key, "seats", groups)
        print("   pinch at", [(int(x), int(y)) for x, y in p.pinch_spots], " comfort fails", p.comfort_fail, " pockets px2", p.pockets, " unreach", p.unreach, " south", p.south_bad)


if __name__ == "__main__":
    main()
