#!/usr/bin/env python3
"""THE HIVE'S TRUNK, the first stretch (the Developer 2026-11-06: start the tunnels from scratch, Meshy pieces in a modular
kit, "build as you see fit"; "to prevent just an easy NOE run sections taper, veer oddly both left and right and also
down slightly, and lots of environmental hazards"): lays the trunk kit (tools/blender/hive_trunk_kit.py) out port to port
and writes data/zones/hive_trunk_layout.json and hive_trunk_points.json for scripts/hive_tunnels.gd (the same layout format
as the first tunnels: pieces, vols, caps, lights; no BETA graph yet). World metres: x east, y up, z south; the first floor at y 0.

  python tools/gen_hive_trunk.py
"""
import json

import numpy as np
import math
import os

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
KIT = json.load(open(os.path.join(ROOT, "assets", "hive", "trunk", "hive_trunk_kit.json"), encoding="utf8"))
L = KIT["length"]
AXIS = -KIT["floor"]  # the bore's axis over the floor
RW = KIT["wall_med"]
STEP = 18.0  # m between the collision's centres

FORK_SIDE = "+"
# THE CORE'S CAVERN (the Developer 2026-11-06: "make the superior in a huge open cavern since this is beneath the base of the main spire of the hive (and gives the player open space to
# fight)"): round, from tools/blender/hive_core_room.py (R, H there): a "room" volume, its navmesh a fan from the way in
CORE_R = 2200.0
CORE_H = 800.0
# the stretch: kind + side ("+" right, "-" left), the depth's look (0 bare rock .. 1 the heart)
# s straight, b bend, v sharp bend, j jog sideways, d stepped drop, n narrowing, q squeeze, h hall, t junction (main run + a side port)
STRETCH = [
    ("s", 0.0), ("s", 0.0), ("b+", 0.0), ("j-", 0.0),  # bare rock, the ore channel starts
    ("n", 0.05), ("v+", 0.12), ("d", 0.2), ("s", 0.28),  # it starts to fight you; the eaten TSF
    ("j+", 0.36), ("q", 0.44), ("v-", 0.52), ("d", 0.6),  # the squeeze, then a blind turn and a drop
    ("b-", 0.68), ("s", 0.76), ("h", 0.9), ("s", 1.0),  # the gate, then the hall
    # (from here, numbered after the main run so the hazards' numbers above stay put)
    ("t" + FORK_SIDE, 0.3),  # 16: THE JUNCTION
    ("v" + ("-" if FORK_SIDE == "+" else "+"), 0.34), ("d", 0.42), ("n", 0.5), ("s", 0.58),  # 17-20: the way off it
    # DOWN (the Developer 2026-11-06: "stitch on more with a few large open cavern sections (like ant hive) that will be some kind of factory type
    # area, keep the tunnels descending, then eventually the final goal would be the hive core where the hive superior is located"). r a long ramp,
    # c a cavern, k the core's room. Depth over 1: the look goes from green to blue, and to teal at the core (shaders/hive_trunk.gdshader).
    ("r", 1.0), ("b+", 1.02), ("r", 1.04), ("v-", 1.06), ("r", 1.08),  # 21-25
    ("c", 1.2),  # 26: THE FOUNDRY
    ("r", 1.24), ("j-", 1.26), ("r", 1.28), ("n", 1.3), ("r", 1.32), ("b-", 1.34),  # 27-32
    ("c", 1.4),  # 33: THE REFINERY
    ("r", 1.45), ("v+", 1.5), ("r", 1.55), ("r", 1.6), ("s", 1.65),  # 34-38
    ("k", 1.9),  # 39: THE CORE
    ("r", 0.7), ("b-", 0.8),  # 40-41: the side branch on down
    ("c", 1.1),  # 42: THE KILN (a dead end till 2026-11-11: now the east way down goes on from it)
    # MORE WAYS DOWN (the Developer 2026-11-11: "create some alternate routes, more entrances to the core too"; sometimes blocked off so it doesn't feel samey). f: a
    # straight stretched to land on the core's wall (the generator works out its length: see THE WAY INTO THE CORE)
    ("t-", 0.95),  # 43: THE SECOND FORK, past the hall: the main run on, the west way off to the left
    ("s", 1.00), ("s", 1.02), ("r", 1.04), ("r", 1.05), ("b+", 1.07), ("r", 1.09), ("n", 1.11), ("r", 1.13), ("j-", 1.15), ("b+", 1.16), ("q", 1.18), ("s", 1.20),  # 44-55: the west way
    ("c", 1.25),  # 56: THE MILL
    ("j+", 1.30), ("r", 1.33), ("r", 1.36), ("r", 1.39), ("j+", 1.42), ("r", 1.45), ("r", 1.48), ("n", 1.52), ("b+", 1.55), ("j-", 1.58), ("s", 1.61), ("b+", 1.64), ("v+", 1.67), ("f", 1.70),  # 57-70: down to the core's south-west
    ("b-", 1.15), ("r", 1.17), ("v-", 1.19), ("r", 1.20), ("s", 1.22), ("s", 1.24), ("r", 1.26), ("s", 1.27), ("b-", 1.29), ("s", 1.31), ("r", 1.33), ("s", 1.34), ("j-", 1.36), ("s", 1.38),  # 71-84: the east way, on from the Kiln
    ("c", 1.42),  # 85: THE SMELTER
    ("r", 1.46), ("s", 1.48), ("n", 1.49), ("s", 1.51), ("r", 1.52), ("q", 1.54), ("s", 1.56), ("r", 1.57), ("s", 1.59), ("b-", 1.61), ("s", 1.62), ("r", 1.64), ("s", 1.66), ("b-", 1.67), ("s", 1.69), ("s", 1.70), ("f", 1.72),  # 86-102: down to the core's south-east
]

# THE SECTIONS (the Developer 2026-11-06: "a way to connect it all once we start adding other sections together"): a section is a run of
# pieces with a name; "from" is the port of another section it plugs into. Every piece's ends share one opening, so any section fits any
# port: it's placed there, the BETA's graph joins at the port's vertex and the navmesh at the port's row of vertices.
# A BRANCH: a section holding one junction piece ("t") has two ways on, NAME.out and NAME.side; plug a section into each. The generator
# stops if a branch runs into another part of the network. A section is listed after the one whose port it uses.
SECTIONS = [
    {"name": "outer", "from": None, "pieces": [0, 1, 2, 3]},
    {"name": "middle", "from": "outer.out", "pieces": [4, 5, 6, 7]},
    {"name": "fork", "from": "middle.out", "pieces": [16]},
    {"name": "throat", "from": "fork.out", "pieces": [8, 9, 10, 11]},
    {"name": "deep", "from": "throat.out", "pieces": [12, 13, 14, 15]},
    {"name": "side", "from": "fork.side", "pieces": [17, 18, 19, 20]},
    {"name": "fork2", "from": "deep.out", "pieces": [43]},
    {"name": "descent1", "from": "fork2.out", "pieces": [21, 22, 23, 24, 25]},
    {"name": "foundry", "from": "descent1.out", "pieces": [26]},
    {"name": "descent2", "from": "foundry.out", "pieces": [27, 28, 29, 30, 31, 32]},
    {"name": "refinery", "from": "descent2.out", "pieces": [33]},
    {"name": "descent3", "from": "refinery.out", "pieces": [34, 35, 36, 37, 38]},
    {"name": "core", "from": "descent3.out", "pieces": [39]},
    {"name": "side_down", "from": "side.out", "pieces": [40, 41]},
    {"name": "kiln", "from": "side_down.out", "pieces": [42]},
    # (a section with "into": its last piece lands on that room's wall: another way into the core)
    {"name": "west", "from": "fork2.side", "pieces": [44, 45, 46, 47, 48, 49, 50, 51, 52, 53, 54, 55]},
    {"name": "mill", "from": "west.out", "pieces": [56]},
    {"name": "west_down", "from": "mill.out", "pieces": [57, 58, 59, 60, 61, 62, 63, 64, 65, 66, 67, 68, 69, 70], "into": "core"},
    {"name": "east", "from": "kiln.out", "pieces": [71, 72, 73, 74, 75, 76, 77, 78, 79, 80, 81, 82, 83, 84]},
    {"name": "smelter", "from": "east.out", "pieces": [85]},
    {"name": "east_down", "from": "smelter.out", "pieces": [86, 87, 88, 89, 90, 91, 92, 93, 94, 95, 96, 97, 98, 99, 100, 101, 102], "into": "core"},
]
assert sorted(i for sec in SECTIONS for i in sec["pieces"]) == list(range(len(STRETCH)))
ports = {"outer.in": {"p": [0.0, 0.0, 0.0], "th": 0.0, "v": 0}}

pieces, vols, points, marks = [], [], {}, {}
g_verts = [{"p": [0.0, 0.0, 0.0], "n": -1}]  # the BETA's graph (scripts/tunnel_nav.gd)
g_edges = []
nav_rows = {}  # section -> [row, ...] (each [[x, y, z], ...], left to right), a row at every step along it
NAV_COLS = 12
NAV_HW = 0.48  # of the wall's radius: the flat floor's half width, where a machine stands clear of the walls
x, y, z, th = 0.0, 0.0, 0.0, 0.0  # the entry port's floor under the axis; th: the heading (0 = north, -z; + turns right)
g_v = 0
vols_side = []  # (a side bore's volumes: at the end of the list, the main run's stay in order along it)
nav_extra = {}  # section -> the junction's side bore: {"rows", "edge_col", "r_lo", "r_hi", "first_rev"}
# THE WAY INTO THE CORE: every way in ends on the room's wall. The main run's is the room's own piece ("k"); another way's last piece ("f") is a straight
# stretched to reach the wall (FIT_IN m inside it), coming in no more than FIT_DEG off straight at the middle, on the room's floor
FIT_IN = 12.0
FIT_DEG = 22.0
core_c = None  # the room's middle (floor)
core_mid_v = -1  # its graph vertex
core_ins = []  # [{"sec", "p", "th"}]: where each way in meets the wall (the main run's first)


def heading(t):
    return (math.sin(t), -math.cos(t))


def right(t):
    return (math.cos(t), math.sin(t))


def sm(t):
    return t * t * (3 - 2 * t)


def swell_at(t, k):
    b = min(1.0, max(0.0, min(t, 1.0 - t) / 0.3))
    return 1.0 + (k - 1.0) * sm(b)


order = []
for sec_i, sec in enumerate(SECTIONS):
    for pos, i in enumerate(sec["pieces"]):
        order.append((sec_i, pos == 0, pos == len(sec["pieces"]) - 1, i))
JUNC = KIT["junction"]
for sec_i, sec_first, sec_last, i in order:
    kind, depth = STRETCH[i]
    sec = SECTIONS[sec_i]
    if sec_first:  # the next section: plugged into its port
        if sec["from"]:
            port = ports[sec["from"]]
            x, y, z = port["p"]
            th = port["th"]
            g_v = port["v"]
        ports[sec["name"] + ".in"] = {"p": [x, y, z], "th": th, "v": g_v}
        nav_rows[sec["name"]] = []
    base, sg = kind[0], (-1.0 if kind.endswith("-") else 1.0)
    hx, hz = heading(th)
    rx, rz = right(th)
    ln = JUNC["len"] if base == "t" else (2.0 * CORE_R if base == "k" else L * {"h": KIT["hall_len"], "c": KIT["cavern_len"]}.get(base, 1.0))
    if base == "f":
        # (as far as the room's wall, FIT_IN m inside it)
        assert core_c is not None, "a way into the core is listed before the core"
        assert sec_last and sec.get("into") == "core", "a fitted piece ends a way into the core"
        dx_, dz_ = x - core_c[0], z - core_c[2]
        rf_ = CORE_R - FIT_IN
        bq_ = dx_ * hx + dz_ * hz
        disc_ = bq_ * bq_ - (dx_ * dx_ + dz_ * dz_ - rf_ * rf_)
        assert disc_ > 0.0, "the way in at piece %d misses the core: from (%.0f, %.0f) heading %.0f deg" % (i, x, z, math.degrees(th))
        ln = -bq_ - math.sqrt(disc_)
        ex_, ez_ = x + hx * ln, z + hz * ln
        off_ = math.degrees(math.acos(max(-1.0, min(1.0, ((core_c[0] - ex_) * hx + (core_c[2] - ez_) * hz) / rf_))))
        print("  way in from %s: the last straight %.0f m (%.2f of a piece), %.0f deg off straight in, floor %.0f m off the room's" % (sec["name"], ln, ln / L, off_, y - core_c[1]))
        assert 0.3 * L < ln < 3.0 * L, "the way in from %s: its last straight would be %.0f m" % (sec["name"], ln)
        assert off_ < FIT_DEG, "the way in from %s comes in %.0f deg off straight" % (sec["name"], off_)
        assert abs(y - core_c[1]) < 1.0, "the way in from %s is %.0f m off the room's floor" % (sec["name"], y - core_c[1])
    if base != "k":
        zk_ = ln / L if base == "f" else 1.0
        pieces.append({"m": "trunk_" + ("s" if base == "f" else base), "x": [round(sg * rx, 5), 0.0, round(sg * rz, 5)], "y": [0.0, 1.0, 0.0], "z": [round(-hx * zk_, 5), 0.0, round(-hz * zk_, 5)],
                   "o": [round(x, 2), round(y + AXIS, 2), round(z, 2)], "k": depth, "sec": sec_i})
    k = {"h": KIT["hall_k"], "q": KIT["squeeze_k"], "n": KIT["narrow_k"], "c": KIT["cavern_k"], "k": KIT["core_k"]}.get(base, 1.0)
    bend_a = math.radians(KIT["bend_deg"] if base == "b" else KIT["veer_deg"]) if base in "bv" else 0.0

    def centre(t, x=x, y=y, z=z, hx=hx, hz=hz, rx=rx, rz=rz, sg=sg, ln=ln, base=base, k=k, bend_a=bend_a):
        """The floor's centre and the section's scale, a share t along the piece."""
        if bend_a:
            rr = L / bend_a
            a = bend_a * t
            return (x + rx * sg * rr * (1 - math.cos(a)) + hx * rr * math.sin(a), y, z + rz * sg * rr * (1 - math.cos(a)) + hz * rr * math.sin(a)), 1.0
        off = KIT["jog"] * sm(t) * sg if base == "j" else 0.0
        dy = -KIT["drop"] * sm(t) if base == "d" else (-KIT["deep_drop"] * sm(t) if base == "r" else 0.0)
        if base == "k":  # (the round room: its "scale" is its half width here, for the BETA's route)
            hc = math.sqrt(max(0.0, CORE_R * CORE_R - (CORE_R - 2.0 * CORE_R * t) ** 2))
            return (x + hx * ln * t, y, z + hz * ln * t), max(1.0, hc / RW)
        return (x + hx * ln * t + rx * off, y + dy, z + hz * ln * t + rz * off), swell_at(t, k)

    marks[i] = (centre, ln, th)
    n = max(2, int(ln / STEP))
    if base == "k":
        mid_, _sm = centre(0.5)
        vols.append({"t": "room", "c": [round(mid_[0], 2), round(mid_[1], 2), round(mid_[2], 2)], "r": CORE_R, "h": CORE_H, "floor": True, "sec": sec_i})
    for j in range(n):
        if base == "k":
            break
        (a, s0), (b, s1) = centre(j / n), centre((j + 1) / n)
        vols.append({"t": "seg", "a": [round(a[0], 2), round(a[1] + AXIS * s0, 2), round(a[2], 2)], "b": [round(b[0], 2), round(b[1] + AXIS * s1, 2), round(b[2], 2)],
                     "r": round(RW * s0, 2), "r2": round(RW * s1, 2), "rw": round(RW * s0, 2), "fy": round(a[1], 2), "fy2": round(b[1], 2), "floor": True, "sec": sec_i})
        if base == "t":
            vols[-1]["flat"] = True  # (the floor doesn't rise with the wall's curve here: across the mouth there's no wall)
    # the graph's edge for this piece (a vertex at every piece's end: a section's way in and out are among them)
    g_pts, g_rad = [], []
    for j in range(n + 1):
        q, sc = centre(j / n)
        g_pts.append([round(q[0], 2), round(q[1], 2), round(q[2], 2)])
        g_rad.append(round(RW * sc, 2))
        # (the navmesh's row: square to the way on, exact at the ends so the next piece's first row is this one's last)
        if j == 0 or (j == n and not nav_rows[SECTIONS[sec_i]["name"]]):
            ah = th
        elif j == n:
            ah = th + (sg * bend_a if bend_a else 0.0)
        elif bend_a:
            ah = th + sg * bend_a * j / n
        else:
            q2, _s2 = centre(min((j + 1) / n, 1.0))
            q1, _s1 = centre(max((j - 1) / n, 0.0))
            ah = math.atan2(q2[0] - q1[0], -(q2[2] - q1[2]))
        rr = right(ah)
        hw = NAV_HW * RW * sc - (6.0 * sc if sc > 1.5 else 0.0)  # (a big room: its curve leaves the floor a little sooner than the ratio says)
        if (j > 0 or not nav_rows[SECTIONS[sec_i]["name"]]) and not (base == "k" and j > 0):
            nav_rows[SECTIONS[sec_i]["name"]].append([[round(q[0] + rr[0] * hw * (c * 2.0 / NAV_COLS - 1.0), 3), round(q[1], 3), round(q[2] + rr[1] * hw * (c * 2.0 / NAV_COLS - 1.0), 3)] for c in range(NAV_COLS + 1)])
    def g_edge(a_v, pts, rad):
        g_new = len(g_verts)
        g_verts.append({"p": pts[-1], "n": -1})
        g_edges.append({"a": a_v, "b": g_new, "t": "bore", "size": "n" if min(rad) < 24.0 else ("m" if min(rad) < 60.0 else "w"), "rmin": min(rad), "rmax": max(rad), "pts": pts, "rad": rad})
        return g_new

    if base == "t":
        # THE JUNCTION: the main run in two edges, the side bore a third, all from a vertex on the main axis where the side bore's starts
        assert len(sec["pieces"]) == 1, "a junction is a section of its own"
        jp = int(round(n * JUNC["pivot"] / JUNC["len"]))
        pv_v = g_edge(g_v, g_pts[:jp + 1], g_rad[:jp + 1])
        g_v = g_edge(pv_v, g_pts[jp:], g_rad[jp:])
        pv, _s = centre(jp / n)
        sth = th + sg * math.radians(JUNC["deg"])
        sh, sr = heading(sth), right(sth)
        sl = JUNC["side_len"]
        ns = max(2, int(sl / STEP))
        s_pts = [[round(pv[0] + sh[0] * sl * j / ns, 2), round(pv[1], 2), round(pv[2] + sh[1] * sl * j / ns, 2)] for j in range(ns + 1)]
        side_end = (pv[0] + sh[0] * sl, pv[1], pv[2] + sh[1] * sl)
        for j in range(ns):
            a_, b_ = s_pts[j], s_pts[j + 1]
            vols_side.append({"t": "seg", "a": [a_[0], round(a_[1] + AXIS, 2), a_[2]], "b": [b_[0], round(b_[1] + AXIS, 2), b_[2]], "r": round(RW, 2), "r2": round(RW, 2), "rw": round(RW, 2), "fy": a_[1], "fy2": b_[1], "floor": True, "flat": True})
            vols_side[-1]["sec"] = sec_i
        side_v = g_edge(pv_v, s_pts, [round(RW, 2)] * (ns + 1))
        # the navmesh: the side bore's rows start where the nearer end of a row is clear of the main run's floor; an apron of triangles joins
        # that first row to the main run's edge, on the same vertices, so it's all one floor
        hw = NAV_HW * RW
        ca, sa = math.cos(math.radians(JUNC["deg"])), math.sin(math.radians(JUNC["deg"]))
        s0 = (hw + hw * ca + 2.0) / sa
        nr = max(2, int((sl - s0) / STEP))
        rows = []
        for j in range(nr + 1):
            st = sl if j == nr else s0 + (sl - s0) * j / nr
            q = (pv[0] + sh[0] * st, pv[1], pv[2] + sh[1] * st)
            rows.append([[round(q[0] + sr[0] * hw * (c * 2.0 / NAV_COLS - 1.0), 3), round(q[1], 3), round(q[2] + sr[1] * hw * (c * 2.0 / NAV_COLS - 1.0), 3)] for c in range(NAV_COLS + 1)])
        # (the first row, from the end furthest back to the end furthest on)
        along = lambda p_: (p_[0] - pv[0]) * hx + (p_[2] - pv[2]) * hz
        rev = along(rows[0][0]) > along(rows[0][-1])
        lo, hi = min(along(rows[0][0]), along(rows[0][-1])), max(along(rows[0][0]), along(rows[0][-1]))
        nav_extra[sec["name"]] = {"rows": rows, "edge_col": NAV_COLS if sg > 0 else 0, "r_lo": jp + int(math.floor(lo * n / ln)), "r_hi": jp + int(math.ceil(hi * n / ln)), "first_rev": rev}
    elif base == "k":
        # (the room's route in two edges, through a vertex at its middle that every other way in reaches too)
        md_ = len(g_pts) // 2
        core_mid_v = g_edge(g_v, g_pts[:md_ + 1], g_rad[:md_ + 1])
        g_v = g_edge(core_mid_v, g_pts[md_:], g_rad[md_:])
        mc_, _s = centre(0.5)
        core_c = (mc_[0], mc_[1], mc_[2])
        core_ins.append({"sec": sec["name"], "p": [x, y, z], "th": th, "row": None})
    else:
        g_v = g_edge(g_v, g_pts, g_rad)
        if base == "f":
            # (on across the floor to the room's middle)
            e_ = (x + hx * ln, y, z + hz * ln)
            nr_ = max(2, int(math.dist((e_[0], e_[2]), (core_c[0], core_c[2])) / 60.0))
            r_pts = [[round(e_[0] + (core_c[0] - e_[0]) * j_ / nr_, 2), round(y, 2), round(e_[2] + (core_c[2] - e_[2]) * j_ / nr_, 2)] for j_ in range(nr_ + 1)]
            g_edges.append({"a": g_v, "b": core_mid_v, "t": "bore", "size": "w", "rmin": round(RW * 2.0, 2), "rmax": round(CORE_R, 2), "pts": r_pts, "rad": [round(RW * 2.0, 2)] * (nr_ + 1)})
            core_ins.append({"sec": sec["name"], "p": list(e_), "th": th})
    end, _ = centre(1.0)
    x, y, z = end
    if bend_a:
        th += sg * bend_a
    if base == "t":
        ports[sec["name"] + ".side"] = {"p": list(side_end), "th": sth, "v": side_v}
    if sec_last:
        ports[sec["name"] + ".out"] = {"p": [x, y, z], "th": th, "v": g_v}


def point(name, i, f=0.1, side=0.0):
    """A named spot on the floor, a share f along piece i."""
    c, _ln, t = marks[i]
    q, _s = c(f)
    rx, rz = right(t)
    points[name] = {"x": round(q[0] + rx * side, 2), "z": round(q[2] + rz * side, 2), "y": round(q[1], 2), "yaw": round(-math.degrees(t), 1), "role": "tunnel"}


point("trunk_start", 0, 0.62)
point("trunk_veer", 5, 0.05)
point("trunk_wreck", 7, 0.2)
point("trunk_squeeze", 8, 0.85)
point("trunk_drop", 11, 0.05)
point("trunk_gate", 13, 0.3)
point("trunk_hall", 14, 0.08)
point("trunk_hall_mid", 14, 0.5)
point("trunk_descent", 21, 0.1)
point("trunk_sealer", 25, 0.6)
point("trunk_foundry", 26, 0.12)
point("trunk_foundry_mid", 26, 0.5)
point("trunk_refinery", 33, 0.25)
point("trunk_core", 39, 0.06)
point("trunk_core_near", 39, 0.28)
point("trunk_kiln", 42, 0.3)
point("trunk_fork2", 43, 0.3)
point("trunk_west", 44, 0.1)
point("trunk_mill", 56, 0.12)
point("trunk_west_core", 70, 0.2)
point("trunk_east", 71, 0.1)
point("trunk_smelter", 85, 0.12)
# (inside the core, 450 m in from each way in, looking back at its mouth)
for ci_ in core_ins:
    dx_, dz_ = core_c[0] - ci_["p"][0], core_c[2] - ci_["p"][2]
    dn_ = math.hypot(dx_, dz_)
    q_ = (ci_["p"][0] + dx_ / dn_ * 450.0, ci_["p"][2] + dz_ / dn_ * 450.0)
    points["trunk_core_mouth_" + ci_["sec"]] = {"x": round(q_[0], 2), "z": round(q_[1], 2), "y": round(core_c[1], 2), "yaw": round(-math.degrees(math.atan2(-dx_, dz_)), 1), "role": "tunnel"}
point("trunk_east_core", 102, 0.2)

# WHAT'S IN THE WAY (the Developer: "lots of environmental hazards / risk of crashing into stuff"): hard to fly through
# flat out, with a way past on foot or slowly. [piece, share along, metres right of the centre, prop, turn degrees, how]
# how: "" stands on the floor; "hang" hangs from the crown, its foot at the height given; solid = a hard column
PROPS = json.load(open(os.path.join(ROOT, "assets", "hive", "trunk", "hive_trunk_props.json"), encoding="utf8"))
HAZARDS = [
    (1, 0.75, 55, "ovoids", 30, ""), (2, 0.5, 45, "column", 40, ""),  # the first one you could have missed
    (3, 0.25, -50, "slab", 0, ""), (3, 0.72, 50, "column", 200, ""),
    (4, 0.5, 40, "column", 120, ""),  # filling most of the narrowing: you go round it on the left
    (5, 0.45, -22, "spindle", 180, "hang:48"), (5, 0.78, 30, "column", 80, ""),  # under a hanging one, round a bend
    (6, 0.22, 0, "arches", 0, "arch"), (6, 0.7, 42, "slab", 90, ""),
    (7, 0.62, 68, "ovoids", 200, ""),
    (8, 0.3, 42, "column", 10, ""), (8, 0.62, -35, "spindle", 40, "hang:52"),
    (10, 0.62, 12, "column", 300, ""),  # just past the squeeze, in a blind turn
    (11, 0.25, -38, "slab", 45, ""), (11, 0.7, 25, "spindle", 100, "hang:40"),
    (12, 0.5, -42, "arches", 25, "arch"),
    # the way off the junction
    (17, 0.6, 32, "column", 140, ""), (18, 0.55, -40, "slab", 30, ""), (20, 0.2, -30, "column", 60, ""),
    # the hall: a forest of them
    (14, 0.22, 95, "column", 20, ""), (14, 0.3, -130, "column", 150, ""), (14, 0.42, 20, "column", 270, ""), (14, 0.5, -60, "spindle", 60, "hang:120"),
    (14, 0.55, 175, "column", 90, ""), (14, 0.62, -190, "column", 200, ""), (14, 0.7, 70, "spindle", 10, "hang:90"), (14, 0.76, -30, "column", 330, ""),
    (14, 0.35, 240, "ovoids", 250, ""), (14, 0.66, -255, "ovoids", 80, ""), (14, 0.45, -230, "slab", 10, ""),
    # the west way and the east way (2026-11-11)
    (45, 0.5, 38, 'column', 60, ''), (48, 0.55, -55, 'slab', 0, ''), (51, 0.45, 25, 'spindle', 30, 'hang:46'), (58, 0.6, -36, 'column', 200, ''), (61, 0.5, 30, 'column', 300, ''), (63, 0.4, -30, 'spindle', 90, 'hang:44'), (66, 0.6, 40, 'slab', 15, ''), (75, 0.8, -40, 'column', 30, ''), (76, 0.4, 35, 'spindle', 250, 'hang:50'), (80, 0.6, -55, 'slab', 0, ''), (82, 0.5, 34, 'column', 110, ''), (89, 0.5, -28, 'spindle', 0, 'hang:40'), (92, 0.45, 32, 'column', 160, ''), (96, 0.5, -36, 'slab', 200, ''), (100, 0.5, 30, 'column', 20, ''),
]


def frame(i, f, side):
    c, _ln, t = marks[i]
    q, _sc = c(f)
    # (a bend's heading at f: near enough from the centre line itself)
    q2, _s2 = c(min(f + 0.02, 1.0))
    q1, _s1 = c(max(f - 0.02, 0.0))
    hd = math.atan2(q2[0] - q1[0], -(q2[2] - q1[2]))
    rr = right(hd)
    return (q[0] + rr[0] * side, q[1], q[2] + rr[1] * side), hd


def place(name, at, yaw, k=0.0):
    return {"m": name, "k": k, "x": [round(math.cos(yaw), 4), 0.0, round(math.sin(yaw), 4)], "y": [0.0, 1.0, 0.0], "z": [round(-math.sin(yaw), 4), 0.0, round(math.cos(yaw), 4)], "o": [round(at[0], 2), round(at[1], 2), round(at[2], 2)]}


props, solids, gates = [], [], []
PROPS_F = json.load(open(os.path.join(ROOT, "assets", "hive", "trunk", "hive_factory_props.json"), encoding="utf8"))
# what's hard about a hazard: circles fitted inside its real shape, band by band (tools/fit_prop_collision.py), turned with the prop
HULLS = json.load(open(os.path.join(ROOT, "assets", "hive", "trunk", "hive_trunk_props_hull.json"), encoding="utf8"))
HULLS.update(json.load(open(os.path.join(ROOT, "assets", "hive", "trunk", "hive_factory_props_hull.json"), encoding="utf8")))


def hard(pl):
    o, x, y, z = pl["o"], pl["x"], pl["y"], pl["z"]
    for part in HULLS[pl["m"]]:
        ys = sorted((o[1] + part["y0"] * y[1], o[1] + part["y1"] * y[1]))
        solids.append({"c": [round(o[0] + part["c"][0] * x[0] + part["c"][1] * z[0], 2), round(o[2] + part["c"][0] * x[2] + part["c"][1] * z[2], 2)], "r": part["r"], "y0": round(ys[0], 1), "y1": round(ys[1], 1)})


# the deep's own faint glow (the Developer 2026-11-06: "i like the pitch black look, so maybe do a section dark but gradually
# getting into areas with that faint green glow"): a few dim green lights where the depth has gone far enough
lights = []
for i, (kind, depth) in enumerate(STRETCH):
    if kind[0] in "ck" or depth > 1.0:
        # (the deep's glow, blue: the Developer 2026-11-06 "I like the organic tentacle conduits and blue glow"; teal in the core, as the frame of the Superior)
        big = kind[0] in "ck"
        for f in (0.2, 0.4, 0.6, 0.8) if big else (0.25, 0.75):
            q, _hd = frame(i, f, (-1) ** i * 20.0)
            lights.append({"p": [round(q[0], 1), round(q[1] + (260.0 if big else 55.0), 1), round(q[2], 1)], "range": 1500.0 if kind[0] == "k" else (900.0 if big else 320.0), "k": min(depth, 1.0), "kind": "teal" if kind[0] == "k" else "blue"})
    elif depth >= 0.3:
        for f in (0.25, 0.75):
            q, _hd = frame(i, f, (-1) ** i * 20.0)
            lights.append({"p": [round(q[0], 1), round(q[1] + 55.0, 1), round(q[2], 1)], "range": 300.0 if kind[0] != "h" else 520.0, "k": depth, "kind": "green"})
for i, f, side, name, turn, how in HAZARDS:
    at, hd = frame(i, f, side)
    pr = PROPS[name]
    kd = STRETCH[i][1]
    if how.startswith("hang"):
        foot = float(how.split(":")[1])
        # (upside down from the crown: x and y flipped)
        pl = place(name, (at[0], at[1] + foot + pr["h"], at[2]), hd + math.radians(turn), kd)
        pl["y"] = [0.0, -1.0, 0.0]
        pl["x"] = [-a for a in pl["x"]]
        props.append(pl)
        hard(pl)
    elif how == "arch":
        props.append(place(name, at, hd + math.radians(turn), kd))
        hard(props[-1])
    else:
        props.append(place(name, at, hd + math.radians(turn), kd))
        hard(props[-1])

# THE TSF THEY ATE: a machine half taken into the wall, and its parts
for i, f, side, name, turn in [(7, 0.2, -50, "wreck_tsf_down", 40), (7, 0.32, -34, "wreck_tsf_torso", 110), (7, 0.26, -20, "wreck_tsf_arm", 200), (7, 0.42, -44, "wreck_tsf_kneel", 70)]:
    at, hd = frame(i, f, side)
    pl = place(name, (at[0], at[1] + 0.5, at[2]), hd + math.radians(turn))
    props.append(pl)


# THE FACTORY (the machines, art-inbox/hive-factory-machines-r5): [piece, share along, metres right, prop, turn degrees]
MACHINES = [
    (26, 0.3, -240, "crusher", 30), (26, 0.33, 235, "lattice", 340), (26, 0.5, -235, "conveyor", 90), (26, 0.52, 250, "tower", 200), (26, 0.7, -245, "conduits", 90), (26, 0.7, 210, "vats", 45),
    (33, 0.29, 240, "crusher", 210), (33, 0.33, -240, "tower", 20), (33, 0.5, 240, "vats", 120), (33, 0.54, -250, "lattice", 90), (33, 0.68, 225, "tower", 300), (33, 0.72, -215, "vats", 200), (33, 0.5, 0, "conduits", 0),
    (42, 0.32, -210, "vats", 10), (42, 0.5, 220, "lattice", 250), (42, 0.68, -200, "conduits", 140),
    (56, 0.3, 235, "conveyor", 60), (56, 0.34, -240, "crusher", 300), (56, 0.52, 245, "vats", 20), (56, 0.55, -230, "tower", 110), (56, 0.72, 220, "lattice", 160), (56, 0.7, -250, "conduits", 270),
    (85, 0.28, -235, "tower", 80), (85, 0.33, 240, "conduits", 10), (85, 0.5, -245, "crusher", 190), (85, 0.52, 230, "vats", 300), (85, 0.7, -220, "lattice", 40), (85, 0.72, 250, "conveyor", 130),
]
for i, f, side, name, turn in MACHINES:
    at, hd = frame(i, f, side)
    props.append(place(name, at, hd + math.radians(turn), STRETCH[i][1]))
    hard(props[-1])
    # (each with its own pool of light: the Developer 2026-11-06, "give the blue an ambient lighting so it lights areas around it more")
    lights.append({"p": [round(at[0], 1), round(at[1] + 70.0, 1), round(at[2], 1)], "range": 420.0, "k": 1.0, "kind": "blue"})

# THE RIBS (tools/blender/hive_trunk_ribs.py): the deep's walls, bone arches with their conduits and a blue seam, scaled with the bore
for i, (kind, depth) in enumerate(STRETCH):
    if depth < 1.0 or kind[0] == "t":
        continue
    if kind[0] == "k":
        continue  # (the core has its own: tools/blender/hive_core_room.py)
    n_ribs = {"c": 7}.get(kind[0], 1)
    for r_ in range(n_ribs):
        f = 0.5 if n_ribs == 1 else 0.1 + 0.8 * r_ / (n_ribs - 1)
        (_q, sc) = marks[i][0](f)
        at, hd = frame(i, f, 0.0)
        pl = place("rib", at, hd, depth)
        pl["x"] = [round(v_ * sc, 4) for v_ in pl["x"]]
        pl["y"] = [round(v_ * sc, 4) for v_ in pl["y"]]
        pl["z"] = [round(v_ * sc, 4) for v_ in pl["z"]]
        props.append(pl)

# THE DEFENCES (scripts/hive_defences.gd; the Developer 2026-11-06: "defence pustules filled with acid, a turret node with a stinger that tries to slap or
# stab TSFs at proximity"): [piece, share along, metres right]
defences = []
PUSTULES = [(50, 0.5, -30), (56, 0.25, 50), (56, 0.6, -80), (56, 0.78, 40), (60, 0.5, 25), (65, 0.5, -30), (73, 0.5, 30), (85, 0.3, -60), (85, 0.55, 90), (85, 0.75, -40), (90, 0.5, 30), (98, 0.5, -25),
            (22, 0.5, 30), (24, 0.6, -35), (26, 0.2, 60), (26, 0.42, -60), (26, 0.6, 95), (26, 0.78, -45), (28, 0.5, 25), (30, 0.4, 15), (33, 0.22, -40), (33, 0.42, 70), (33, 0.6, -70), (33, 0.76, 30), (35, 0.5, -30), (37, 0.5, 30), (42, 0.42, 40), (42, 0.6, -50)]
TURRETS = [(47, 0.5, 30), (56, 0.4, -90), (56, 0.64, 95), (59, 0.5, -34), (64, 0.5, 30), (67, 0.4, -34), (78, 0.5, -30), (85, 0.4, 90), (85, 0.62, -90), (93, 0.6, 30), (101, 0.4, 34),
           (21, 0.7, -32), (23, 0.5, 34), (25, 0.5, 0), (26, 0.36, 90), (26, 0.64, -90), (27, 0.5, 34), (31, 0.5, -30), (33, 0.38, -90), (33, 0.62, 85), (34, 0.5, 30), (36, 0.5, -34), (37, 0.75, 34), (42, 0.5, -60)]
for kind_, spots, mesh in (("pustule", PUSTULES, "pustules"), ("turret", TURRETS, "turret")):
    for i, f, side in spots:
        at, hd = frame(i, f, side)
        props.append(place(mesh, at, hd + math.radians(i * 47.0 % 360.0), STRETCH[i][1]))
        hard(props[-1])
        defences.append({"kind": kind_, "p": props[-1]["o"], "prop": len(props) - 1, "h": PROPS_F[mesh]["h"]})

# THE CORE: the Superior (tools/blender/hive_superior.py; the Developer's frame) in the middle of its room, beneath the stab. Its egg's hard, band by band;
# its feed lines all round it, and dark shapes hung from the crown, as in the frame.
sup_at, sup_hd = frame(39, 0.5, 0.0)
SUP_R, SUP_H = 418.0, 900.0
superior = {"p": [round(sup_at[0], 2), round(sup_at[1], 2), round(sup_at[2], 2)], "r": SUP_R, "h": SUP_H}
for b_ in range(16):
    t0, t1 = b_ / 16.0, (b_ + 1) / 16.0
    rr_ = SUP_R * (1.0 - t1 ** 2.4) ** 0.62 * (0.82 + 0.18 * math.sin(min(1.0, t1 * 2.2) * math.pi * 0.5))
    solids.append({"c": [round(sup_at[0], 2), round(sup_at[2], 2)], "r": round(rr_, 1), "y0": round(sup_at[1] + SUP_H * t0, 1), "y1": round(sup_at[1] + SUP_H * t1, 1)})
# (the room itself, its ribs and roots, the shaft's throat: one piece each, seen from anywhere in it, "big")
for nm_ in ("core_room", "rib_core", "core_throat"):
    pl = place(nm_, sup_at, sup_hd, 1.9)
    pl["big"] = True
    props.append(pl)
# (the feed lines close round its foot; the floor past them stays open to fight on)
for a_ in range(10):
    ang = a_ / 10.0 * math.tau + 0.3
    q_ = (sup_at[0] + math.cos(ang) * (SUP_R + 130.0), sup_at[1], sup_at[2] + math.sin(ang) * (SUP_R + 130.0))
    props.append(place("conduits", q_, ang * 1.7, 1.9))
    hard(props[-1])
# (the dark shapes hung from the dome, as in the frame of it)
for a_ in range(26):
    ang = a_ * 2.399
    rr_ = 620.0 + (a_ * 211 % 1350)
    roof = CORE_H + 0.32 * CORE_R * math.sqrt(max(0.0, 1.0 - (rr_ / CORE_R) ** 2))
    q_ = (sup_at[0] + math.cos(ang) * rr_, sup_at[1] + roof + 20.0, sup_at[2] + math.sin(ang) * rr_)
    pl = place("spindle", q_, ang, 1.9)
    k_ = 3.0 + (a_ % 4)
    pl["y"] = [0.0, -k_, 0.0]
    pl["x"] = [-k_ * v_ for v_ in pl["x"]]
    pl["z"] = [k_ * v_ for v_ in pl["z"]]
    props.append(pl)
# (its light: the room's lit from its middle and from its floor)
for a_ in range(14):
    ang = a_ / 14.0 * math.tau
    for rr_, y_ in ((1000.0, 320.0), (1800.0, 240.0)):
        lights.append({"p": [round(sup_at[0] + math.cos(ang) * rr_, 1), round(sup_at[1] + y_, 1), round(sup_at[2] + math.sin(ang) * rr_, 1)], "range": 1100.0, "k": 1.0, "kind": "teal"})
# (the way in: a sealer's rim, flattened, round the join)
port_at, port_hd = frame(39, 0.0, 0.0)
pl = place("sealer_open", port_at, port_hd, 1.9)
pl["z"] = [0.25 * v_ for v_ in pl["z"]]
props.append(pl)
# (and the same round every other way in, where its last straight meets the wall)
for sec_ in SECTIONS:
    if sec_.get("into") == "core":
        fi_ = sec_["pieces"][-1]
        p_at, p_hd = frame(fi_, 1.0, 0.0)
        pl = place("sealer_open", p_at, marks[fi_][2], 1.9)
        pl["z"] = [0.25 * v_ for v_ in pl["z"]]
        props.append(pl)

# THE BURROWS (the Developer 2026-11-06: "add in smaller openings that beta can appear from (e.g. tanks)"): too small for a machine, in the
# wall at floor level or higher up; a wave's "from": "hole" (TunnelSwarm). tools/blender/hive_trunk_burrow.py. No collision: they're rim on a wall.
BURROW_H = (11.0, 11.0, 48.0)  # m over the floor: two low to one high, turn about
holes = []


def wall_x(sc, h):
    """How far from the axis the wall is, this high over the floor (HiveTunnels._prof_at's sum, walked out from the axis)."""
    prof = KIT["prof"]
    ax = AXIS * sc
    x = 0.0
    while x < RW * sc * 1.6:
        a = math.atan2(x, h - ax) / math.pi * (len(prof) - 1)
        i = min(int(a), len(prof) - 2)
        r = (prof[i] + (prof[i + 1] - prof[i]) * (a - i)) * sc
        if math.hypot(x, h - ax) >= r:
            return x
        x += 1.0
    return x


for i, (kind, depth) in enumerate(STRETCH):
    if kind[0] in "tkf" or i in (0, 13, 15, 20, 25, 38, 41, 44, 55, 75, 84):  # (the junction's own lining; the first piece; a sealer's piece; the core's own walls)
        continue
    for nf, f in enumerate((0.3, 0.72)):
        sgn = 1 if (i + nf) % 2 else -1
        h = BURROW_H[(i * 2 + nf) % 3]
        (_q, sc) = marks[i][0](f)
        at, hd = frame(i, f, sgn * (wall_x(sc, h) - 5.0))
        if any(math.hypot(at[0] - sl["c"][0], at[2] - sl["c"][1]) < sl["r"] + 22.0 for sl in solids):
            continue  # (behind a hazard, nothing would see it)
        pl = place("burrow", (at[0], at[1] + h, at[2]), math.atan2(sgn * math.cos(hd), -sgn * math.sin(hd)), depth)
        props.append(pl)
        holes.append({"p": pl["o"], "n": pl["z"], "side": sgn, "floor": round(at[1], 2)})
print("burrows:", len(holes))


# the gates: shoot them open. hp in rounds; a shell's a lot of rounds (HiveTunnels._gate_hit)
def gate_edge(at):
    """The route's edge a gate shuts (TunnelNav.shut): the BETA don't walk through it till it's open."""
    best, bd = -1, 1e18
    for e_i, e_ in enumerate(g_edges):
        for p_ in e_["pts"]:
            d_ = (p_[0] - at[0]) ** 2 + (p_[1] - at[1] - AXIS) ** 2 + (p_[2] - at[2]) ** 2
            if d_ < bd:
                best, bd = e_i, d_
    return best


def gate(i, f, closed, opened, hp):
    at, hd = frame(i, f, 0.0)
    h = heading(hd)
    if closed == "sealer":
        # (the sealer's front on the cap: its body's deep, and goes back into the tunnel behind it. The Developer 2026-11-06: "a gate/sealer type beta that
        # replaces the current corridor block thing")
        back = PROPS_F["sealer"]["d"] * 0.5 - 8.0
        cap = {"p": [round(at[0], 2), round(at[1] + AXIS, 2), round(at[2], 2)], "n": [round(-h[0], 4), 0.0, round(-h[1], 4)], "r": RW * 1.25, "gate": len(gates)}
        at2 = (at[0] + h[0] * back, at[1], at[2] + h[1] * back)
        gates.append({"closed": place(closed, at2, hd), "open": place(opened, at2, hd) if opened else None, "hp": hp, "edge": gate_edge(at)})
        return cap
    cap = {"p": [round(at[0], 2), round(at[1] + AXIS, 2), round(at[2], 2)], "n": [round(-h[0], 4), 0.0, round(-h[1], 4)], "r": RW * 1.25, "gate": len(gates)}
    gates.append({"closed": place(closed, at, hd), "open": place(opened, at, hd) if opened else None, "hp": hp})
    return cap


caps = [gate(13, 0.55, "sealer", "sealer_open", 260), gate(15, 0.75, "sealer", "sealer_open", 200), gate(20, 0.75, "sealer", "sealer_open", 200), gate(25, 0.85, "sealer", "sealer_open", 200), gate(38, 0.6, "sealer", "sealer_open", 320),
        gate(44, 0.5, "sealer", "sealer_open", 220), gate(55, 0.8, "sealer", "sealer_open", 260), gate(75, 0.5, "sealer", "sealer_open", 220), gate(84, 0.8, "sealer", "sealer_open", 260)]
# behind you: the way you came is shut
at0, _h0 = frame(0, 0.02, 0.0)
props.append(place("sealer", at0, math.pi))
h0 = heading(0.0)
caps.append({"p": [round(at0[0], 2), round(at0[1] + AXIS, 2), round(at0[2], 2)], "n": [h0[0], 0.0, h0[1]], "r": RW * 1.25})

# THE SIDE TUNNELS (the Developer 2026-11-06, the Volk footage: "have them not come from behind but out of a tunnel"): openings let into
# the wall the BETA pour out of. [piece, share along, which wall]
mouths = []
for i, f, sgn in [(2, 0.9, -1.0), (12, 0.85, -1.0), (8, 0.5, 1.0), (14, 0.2, -1.0)]:
    at, hd = frame(i, f, sgn * 84.0)
    pl = place("gate_open", at, hd + sgn * math.pi / 2.0, STRETCH[i][1])
    for col in "xyz":
        pl[col] = [round(c * (0.62 if col != "z" else 0.62 * 0.14), 4) for c in pl[col]]  # (flattened: the model runs back 300 m, which would stick out across the tunnel; the wall's solid behind it)
    props.append(pl)
    # (where they come out: on the floor just inside the tunnel from the opening)
    out_at, _h = frame(i, f, sgn * 66.0)
    mouths.append({"piece": i, "at": [round(out_at[0], 2), round(out_at[1], 2), round(out_at[2], 2)]})

point("trunk_fork", 16, 0.28)
points["trunk_fork"]["yaw"] = round(points["trunk_fork"]["yaw"] - (35.0 if FORK_SIDE == "+" else -35.0), 1)
point("trunk_fork_past", 16, 0.92)
points["trunk_fork_past"]["yaw"] = round(points["trunk_fork_past"]["yaw"] - (140.0 if FORK_SIDE == "+" else -140.0), 1)
point("trunk_side", 17, 0.02)
points["trunk_side"]["yaw"] = round(points["trunk_side"]["yaw"] + 180.0, 1)
point("trunk_side_end", 20, 0.4)
point("trunk_haz1", 4, 0.1)
point("trunk_swarm", 13, 0.3)
points["trunk_swarm"]["yaw"] = round(points["trunk_swarm"]["yaw"] + 180.0, 1)
point("trunk_slab", 3, 0.08, -30)
point("trunk_haz2", 5, 0.2)
point("trunk_arch", 6, 0.02)
point("trunk_wreck2", 7, 0.05, -30)

# THE NAVMESH: each section's floor as quads between its rows, none where something hard stands (a clearance for a machine). Rows at a port
# are the same numbers in both sections: the navigation server stitches them.
NAV_CLEAR = 10.0


def blocked(cell):
    cx = sum(p[0] for p in cell) / len(cell)
    cz = sum(p[2] for p in cell) / len(cell)
    cy = sum(p[1] for p in cell) / len(cell)
    half = max(math.hypot(p[0] - cx, p[2] - cz) for p in cell)
    for sl in solids:
        if sl["y0"] <= cy + 17.0 and sl["y1"] >= cy and math.hypot(cx - sl["c"][0], cz - sl["c"][1]) < sl["r"] + NAV_CLEAR + half * 0.7:
            return True
    return False


nav_sections = []
nav_cells = nav_holes = 0
for sec in SECTIONS:
    rows = nav_rows[sec["name"]]
    vs, ps = [], []
    w = NAV_COLS + 1
    for row in rows:
        vs.extend(row)
    for r in range(len(rows) - 1):
        for c in range(NAV_COLS):
            a, b, d, e = r * w + c, r * w + c + 1, (r + 1) * w + c + 1, (r + 1) * w + c
            nav_cells += 1
            if blocked([vs[a], vs[b], vs[d], vs[e]]):
                nav_holes += 1
                continue
            ps.append([a, e, d, b])  # (clockwise from above)
    if sec["name"] == "core":
        # THE CORE'S FLOOR (2026-11-11, with more than one way in): rings of points round the middle, every way in's last row (the same numbers as
        # that section's, so the navigation server stitches them), triangulated (Delaunay) and kept where it's the room's open floor
        from scipy.spatial import Delaunay
        fy_ = core_c[1]
        rows_in = [vs[:NAV_COLS + 1]] + [nav_rows[s2["name"]][-1] for s2 in SECTIONS if s2.get("into") == "core"]
        row_mid = [((r_[0][0] + r_[-1][0]) * 0.5, (r_[0][2] + r_[-1][2]) * 0.5) for r_ in rows_in]
        pts_ = [] if True else None
        for r_ in rows_in[1:]:
            vs.extend(r_)
        rr_ = 60.0
        while rr_ < CORE_R - 30.0:
            na_ = max(8, int(math.tau * rr_ / 70.0))
            for a_ in range(na_):
                ang_ = (a_ + 0.5 * (int(rr_ / 60.0) % 2)) / na_ * math.tau
                q_ = (core_c[0] + math.cos(ang_) * rr_, core_c[2] + math.sin(ang_) * rr_)
                if any(math.dist(q_, m_) < 110.0 for m_ in row_mid):
                    continue  # (room for the way in's apron)
                vs.append([round(q_[0], 3), round(fy_, 3), round(q_[1], 3)])
            rr_ += 60.0
        tri_ = Delaunay([[v_[0], v_[2]] for v_ in vs])
        q0 = next(pp_ for ns_ in nav_sections for pp_ in ns_["polys"] if len(pp_) == 4)
        q0v = nav_sections[0]["verts"]
        hand = (q0v[q0[1]][0] - q0v[q0[0]][0]) * (q0v[q0[2]][2] - q0v[q0[0]][2]) - (q0v[q0[1]][2] - q0v[q0[0]][2]) * (q0v[q0[2]][0] - q0v[q0[0]][0])
        for t_ in tri_.simplices:
            t_ = [int(k_) for k_ in t_]
            cx_ = sum(vs[k_][0] for k_ in t_) / 3.0
            cz_ = sum(vs[k_][2] for k_ in t_) / 3.0
            if math.hypot(cx_ - core_c[0], cz_ - core_c[2]) > CORE_R - 8.0:
                continue  # (past the wall)
            if max(math.dist((vs[t_[a]][0], vs[t_[a]][2]), (vs[t_[(a + 1) % 3]][0], vs[t_[(a + 1) % 3]][2])) for a in range(3)) > 260.0:
                continue  # (a sliver along the wall)
            nav_cells += 1
            if blocked([vs[k_] for k_ in t_]):
                nav_holes += 1
                continue
            ar = (vs[t_[1]][0] - vs[t_[0]][0]) * (vs[t_[2]][2] - vs[t_[0]][2]) - (vs[t_[1]][2] - vs[t_[0]][2]) * (vs[t_[2]][0] - vs[t_[0]][0])
            ps.append(t_ if ar * hand > 0.0 else [t_[0], t_[2], t_[1]])
    ex = nav_extra.get(sec["name"])
    if ex:
        # the side bore's rows and the apron to the main run's edge (see THE JUNCTION above)
        base_v = len(vs)
        for row in ex["rows"]:
            vs.extend(row)
        for r in range(len(ex["rows"]) - 1):
            for c in range(NAV_COLS):
                a, b, d, e = base_v + r * w + c, base_v + r * w + c + 1, base_v + (r + 1) * w + c + 1, base_v + (r + 1) * w + c
                nav_cells += 1
                if blocked([vs[a], vs[b], vs[d], vs[e]]):
                    nav_holes += 1
                    continue
                ps.append([a, e, d, b])
        far_side = [base_v + c for c in range(NAV_COLS + 1)]
        if ex["first_rev"]:
            far_side.reverse()
        near_side = [r * w + ex["edge_col"] for r in range(ex["r_lo"], ex["r_hi"] + 1)]
        # (the quads' handedness in x, z, so the triangles match them)
        q0 = next(pp_ for pp_ in ps if len(pp_) == 4)
        hand = (vs[q0[1]][0] - vs[q0[0]][0]) * (vs[q0[2]][2] - vs[q0[0]][2]) - (vs[q0[1]][2] - vs[q0[0]][2]) * (vs[q0[2]][0] - vs[q0[0]][0])

        def add_tri(t):
            ar = (vs[t[1]][0] - vs[t[0]][0]) * (vs[t[2]][2] - vs[t[0]][2]) - (vs[t[1]][2] - vs[t[0]][2]) * (vs[t[2]][0] - vs[t[0]][0])
            ps.append(t if ar * hand > 0.0 else [t[0], t[2], t[1]])

        p_n, p_f = 0, 0
        while p_n < len(near_side) - 1 or p_f < len(far_side) - 1:
            d_n = math.dist(vs[near_side[p_n + 1]], vs[far_side[p_f]]) if p_n < len(near_side) - 1 else 1e9
            d_f = math.dist(vs[near_side[p_n]], vs[far_side[p_f + 1]]) if p_f < len(far_side) - 1 else 1e9
            if d_n <= d_f:
                add_tri([near_side[p_n], near_side[p_n + 1], far_side[p_f]])
                p_n += 1
            else:
                add_tri([near_side[p_n], far_side[p_f + 1], far_side[p_f]])
                p_f += 1
    nav_sections.append({"name": sec["name"], "verts": vs, "polys": ps})

# every section's floor, checked end to end: its first row's cells reach its last row's over cells that share an edge (a hazard across a narrow piece
# would cut the way: the navmesh would end there)
for ns_ in nav_sections:
    if ns_["name"] == "core":
        continue
    vs_, ps_ = ns_["verts"], ns_["polys"]
    by_edge = {}
    for pi_, pl_ in enumerate(ps_):
        for k_ in range(len(pl_)):
            e_ = tuple(sorted((pl_[k_], pl_[(k_ + 1) % len(pl_)])))
            by_edge.setdefault(e_, []).append(pi_)
    nrow = len(nav_rows[ns_["name"]])
    w_ = NAV_COLS + 1
    last0 = (nrow - 1) * w_
    first = [pi_ for pi_, pl_ in enumerate(ps_) if any(v_ <= NAV_COLS for v_ in pl_)]
    seen_, todo_ = set(first), list(first)
    while todo_:
        cur_ = todo_.pop()
        pl_ = ps_[cur_]
        for k_ in range(len(pl_)):
            for o_ in by_edge[tuple(sorted((pl_[k_], pl_[(k_ + 1) % len(pl_)])))]:
                if o_ not in seen_:
                    seen_.add(o_)
                    todo_.append(o_)
    got = any(last0 <= v_ < last0 + w_ for pi_ in seen_ for v_ in ps_[pi_])
    if not got:
        far_ = max((v_ // w_ for pi_ in seen_ for v_ in ps_[pi_] if v_ < nrow * w_), default=0)
        q_ = vs_[min(far_ * w_ + NAV_COLS // 2, len(vs_) - 1)]
        raise AssertionError("section %s: its floor is cut %d rows of %d along, at (%.0f, %.0f, %.0f): something hard right across it" % (ns_["name"], far_, nrow, q_[0], q_[1], q_[2]))
print("every section's floor runs end to end")

# the joins, checked: a section's first row must be its parent port's row, or the navmesh wouldn't stitch; every vertex reachable, or the graph wouldn't
for sec in SECTIONS:
    if sec["from"]:
        parent, which = sec["from"].split(".")
        meet = nav_extra[parent]["rows"][-1] if which == "side" else nav_rows[parent][-1]
        assert nav_rows[sec["name"]][0] == meet, "section %s doesn't meet %s" % (sec["name"], sec["from"])
seen, todo = {0}, [0]
while todo:
    cur = todo.pop()
    for e in g_edges:
        for u, w_ in ((e["a"], e["b"]), (e["b"], e["a"])):
            if u == cur and w_ not in seen:
                seen.add(w_)
                todo.append(w_)
assert len(seen) == len(g_verts), "the graph falls apart"

# A branch mustn't run into the rest of the network: every part's centre line against every other's, leaving out the junction it leaves from.
# (The bores are lining with nothing behind it: an overlap would be a hole in a wall.)
vols.extend(vols_side)


def run_of(sec_name):
    out = []
    for sec in SECTIONS:
        if sec["name"] == sec_name:
            for i in sec["pieces"]:
                c = marks[i][0]
                for j in range(13):
                    q, sc = c(j / 12.0)
                    out.append((q, sc * RW))
    return out


side_names = {sec["name"] for sec in SECTIONS if sec["from"] and sec["from"].endswith(".side")}
into_core = {sec["name"] for sec in SECTIONS if sec.get("into") == "core"}
for sec in SECTIONS:  # (a way into the core and the section before it, a little way back: they come up to the room's wall)
    if sec.get("into") == "core":
        into_core.add(sec["from"].split(".")[0])
for sec in SECTIONS:  # (and whatever's plugged in further along a branch: it's the branch too)
    if sec["from"] and sec["from"].split(".")[0] in side_names:
        side_names.add(sec["name"])
closest = 1e9
for sec in SECTIONS:
    if sec["name"] not in side_names:
        continue
    for sec2 in SECTIONS:
        if sec2["name"] in side_names or sec2["name"] == sec["from"].split(".")[0] or (sec2["name"] == "core" and sec["name"] in into_core):
            continue
        for pa, ra in run_of(sec["name"]):
            for pb, rb in run_of(sec2["name"]):
                if abs(pa[1] - pb[1]) < 2.0 * AXIS + 60.0:
                    closest = min(closest, math.hypot(pa[0] - pb[0], pa[2] - pb[2]) - ra - rb)
assert closest > 40.0, "a branch runs into the rest of the network: %.0f m between the walls" % closest
print("the branches' closest pass to the rest of the network: %.0f m of rock" % closest)

g_spawns = []
for m in mouths:
    v = min(range(len(g_verts)), key=lambda k: math.hypot(g_verts[k]["p"][0] - m["at"][0], g_verts[k]["p"][2] - m["at"][2]))
    dv = [g_verts[v]["p"][0] - m["at"][0], g_verts[v]["p"][2] - m["at"][2]]
    dn = math.hypot(dv[0], dv[1]) or 1.0
    g_spawns.append({"kind": "mouth", "v": v, "p": m["at"], "dir": [round(dv[0] / dn, 3), 0.0, round(dv[1] / dn, 3)], "node": -1})

# THE SECTIONS' SIGHT (the Developer 2026-11-07: switch far sections off rather than loading screens): which section can see which, through the
# bores themselves: lines between points of two sections that stay inside the volumes (with a margin) all the way, out to the far LOD's end. A
# section's neighbours always count. scripts/hive_tunnels.gd draws only what the camera's section can see.
SIGHT_CELL = 16.0
SIGHT_RANGE = 5500.0
_segs = [v for v in vols if v["t"] == "seg"]
_room = next(v for v in vols if v["t"] == "room")
_a = np.array([v["a"] for v in _segs])
_b = np.array([v["b"] for v in _segs])
_r = np.array([v["r"] for v in _segs])
_sec = np.array([v["sec"] for v in _segs])
_rc = np.array(_room["c"])


def sec_of(pt):
    """The section a point belongs to: the room's if it's in the room, else the nearest bore's."""
    q = np.array(pt, float)
    if math.hypot(q[0] - _rc[0], q[2] - _rc[2]) < CORE_R - 40.0 and q[1] > _rc[1] - 100.0:
        return int(_room["sec"])
    ab = _b - _a
    t = np.clip(((q - _a) * ab).sum(1) / np.maximum((ab * ab).sum(1), 1e-6), 0.0, 1.0)
    d = np.linalg.norm(_a + ab * t[:, None] - q, axis=1) - _r
    return int(_sec[int(np.argmin(d))])


for li in lights:
    li["sec"] = sec_of(li["p"])
for pr in props:
    pr["sec"] = sec_of(pr["o"])
for de in defences:
    de["sec"] = sec_of(de["p"])
superior["sec"] = int(_room["sec"])
for ga in gates:
    ga["sec"] = sec_of(ga["closed"]["o"])

_lo = np.minimum(_a.min(0), _b.min(0)) - _r.max() - 40.0
_lo[0], _lo[2] = min(_lo[0], _rc[0] - CORE_R - 40.0), min(_lo[2], _rc[2] - CORE_R - 40.0)
_lo[1] = min(_lo[1], _rc[1] - 40.0)
_hi = np.maximum(_a.max(0), _b.max(0)) + _r.max() + 40.0
_hi[0], _hi[2] = max(_hi[0], _rc[0] + CORE_R + 40.0), max(_hi[2], _rc[2] + CORE_R + 40.0)
_hi[1] = max(_hi[1], _rc[1] + CORE_H + 0.32 * CORE_R + 40.0)
_dim = np.ceil((_hi - _lo) / SIGHT_CELL).astype(int) + 1
_open = np.zeros(_dim, dtype=bool)


def _rast(lo, hi, test):
    i0 = np.maximum(np.floor((lo - _lo) / SIGHT_CELL).astype(int), 0)
    i1 = np.minimum(np.ceil((hi - _lo) / SIGHT_CELL).astype(int) + 1, _dim)
    gx, gy, gz = np.meshgrid(*[_lo[n] + SIGHT_CELL * np.arange(i0[n], i1[n]) for n in range(3)], indexing="ij")
    _open[i0[0]:i1[0], i0[1]:i1[1], i0[2]:i1[2]] |= test(gx, gy, gz)


for v in _segs:
    va, vb = np.array(v["a"]), np.array(v["b"])
    mg = v["r"] + SIGHT_CELL  # (the margin: drawn walls bulge past the collision's; a line let through only draws a little more)
    fy = min(v.get("fy", -1e9), v.get("fy2", v.get("fy", -1e9))) - SIGHT_CELL

    def seg_test(gx, gy, gz, va=va, vb=vb, mg=mg, fy=fy):
        ab = vb - va
        t = np.clip(((gx - va[0]) * ab[0] + (gy - va[1]) * ab[1] + (gz - va[2]) * ab[2]) / max(float(ab @ ab), 1e-6), 0.0, 1.0)
        dx, dy, dz = gx - (va[0] + ab[0] * t), gy - (va[1] + ab[1] * t), gz - (va[2] + ab[2] * t)
        return (dx * dx + dy * dy + dz * dz < mg * mg) & (gy > fy)

    _rast(np.minimum(va, vb) - mg, np.maximum(va, vb) + mg, seg_test)


def room_test(gx, gy, gz):
    rr = np.hypot(gx - _rc[0], gz - _rc[2])
    top = _rc[1] + CORE_H + 0.32 * CORE_R * np.sqrt(np.clip(1.0 - (rr / CORE_R) ** 2, 0.0, 1.0))
    return (rr < CORE_R + SIGHT_CELL) & (gy > _rc[1] - SIGHT_CELL) & (gy < top + SIGHT_CELL)


_rast(_rc - np.array([CORE_R + 40.0, 40.0, CORE_R + 40.0]), _rc + np.array([CORE_R + 40.0, CORE_H + 0.32 * CORE_R + 40.0, CORE_R + 40.0]), room_test)

sec_next = [[] for _ in SECTIONS]
_names = [sec["name"] for sec in SECTIONS]
for n_, sec in enumerate(SECTIONS):
    if sec["from"]:
        m_ = _names.index(sec["from"].split(".")[0])
        sec_next[n_].append(m_)
        sec_next[m_].append(n_)
    if sec.get("into"):
        m_ = _names.index(sec["into"])
        sec_next[n_].append(m_)
        sec_next[m_].append(n_)

_pts = [[] for _ in SECTIONS]
for n_, v in enumerate(_segs):
    if n_ % 2:
        continue
    va, vb = np.array(v["a"]), np.array(v["b"])
    mid = (va + vb) * 0.5
    ab = vb - va
    side = np.array([-ab[2], 0.0, ab[0]])
    side /= np.linalg.norm(side) or 1.0
    floor = v.get("fy", mid[1] - AXIS)
    for off, hgt in ((0.0, mid[1]), (0.7, mid[1]), (-0.7, mid[1]), (0.7, floor + 12.0), (-0.7, floor + 12.0), (0.0, floor + 0.6 * (mid[1] - floor) * 2.0)):
        _pts[v["sec"]].append(mid + side * off * v["r"] + np.array([0.0, hgt - mid[1], 0.0]))
for rr_, n_a in ((0.15, 6), (0.45, 12), (0.75, 18), (0.97, 36)):
    for a_ in range(n_a):
        for hgt in (12.0, 300.0, 800.0):
            ang = a_ / n_a * math.tau
            _pts[_room["sec"]].append(_rc + np.array([math.cos(ang) * CORE_R * rr_, hgt, math.sin(ang) * CORE_R * rr_]))
_pts = [np.array(pl) for pl in _pts]


def sees(pa, pb):
    """Any clear line between the two sets of points."""
    # (a line each from every point of a to a spread of b's)
    ia, ib = np.meshgrid(np.arange(len(pa)), np.arange(len(pb)), indexing="ij")
    s0, s1 = pa[ia.ravel()], pb[ib.ravel()]
    ln = np.linalg.norm(s1 - s0, axis=1)
    keep = ln < SIGHT_RANGE
    s0, s1, ln = s0[keep], s1[keep], ln[keep]
    for b0 in range(0, len(s0), 4000):
        c0, c1, cl = s0[b0:b0 + 4000], s1[b0:b0 + 4000], ln[b0:b0 + 4000]
        steps = np.linspace(0.0, 1.0, int(cl.max() / SIGHT_CELL) + 2 if len(cl) else 2)
        ok = np.ones(len(c0), dtype=bool)
        for t_ in steps:
            q = c0 + (c1 - c0) * t_
            ix = np.floor((q - _lo) / SIGHT_CELL + 0.5).astype(int)
            ok &= _open[ix[:, 0], ix[:, 1], ix[:, 2]]
            if not ok.any():
                break
        if ok.any():
            return True
    return False


pvs = [sorted({n_} | set(sec_next[n_])) for n_ in range(len(SECTIONS))]
for n_ in range(len(SECTIONS)):
    for m_ in range(n_ + 1, len(SECTIONS)):
        if m_ not in pvs[n_] and sees(_pts[n_], _pts[m_]):
            pvs[n_].append(m_)
            pvs[m_].append(n_)
pvs = [sorted(pl) for pl in pvs]
for n_, sec in enumerate(SECTIONS):
    print("  sees from %s: %s" % (sec["name"], ", ".join(_names[m_] for m_ in pvs[n_])))

layout = {
    "_doc": "Generated by tools/gen_hive_trunk.py: do not edit by hand. The format of data/zones/hive_tunnels_layout.json; seg volumes with \"fy\" have a flat floor from fy to fy2, walls a circle round the axis.",
    "kit": "res://assets/hive/trunk/hive_trunk_kit.glb",
    "look": {"material": "trunk", "lod0_end": 1500.0, "lod1_end": 5000.0, "fog": 0.0011, "lamp_range": 1300.0, "lamp_energy": 50.0, "lamp_angle": 40.0, "fill_range": 90.0, "fill_energy": 1.2, "ambient": 0.03},
    "pieces": pieces, "vols": vols, "caps": caps, "solids": solids, "lights": lights, "props_kits": ["res://assets/hive/trunk/hive_trunk_props.glb", "res://assets/hive/trunk/hive_trunk_burrow.glb", "res://assets/hive/trunk/hive_trunk_ribs.glb", "res://assets/hive/trunk/hive_factory_props.glb", "res://assets/hive/core/hive_core_room.glb", "res://assets/hive/hive_wrecks.glb"], "sections": SECTIONS, "sec_next": sec_next, "pvs": pvs, "ports": ports,
    "graph": {"_doc": "The BETA's route (scripts/tunnel_nav.gd): a vertex at every piece's end, a piece an edge; axis_k: how far the bore's axis stands over its floor, of the radius.",
              "axis_k": round(AXIS / RW, 3), "verts": g_verts, "edges": g_edges, "nodes": [], "spawns": g_spawns,
              "sizes": {"n": {"name": "squeeze", "r": 25.0}, "m": {"name": "narrow", "r": 57.0}, "w": {"name": "trunk", "r": RW}}},
    "nav": {"_doc": "The floors for scripts/tunnel_navmesh.gd: a region a section.", "clear": NAV_CLEAR, "sections": nav_sections},
    "props": props, "defences": defences, "superior": superior, "core_room": {"c": superior["p"], "r": CORE_R}, "holes": holes, "mouths": mouths, "gates": gates, "solid_rounds": True, "prof": KIT["prof"], "prof_r": RW,
    "stats": {"pieces": len(pieces), "m": round(sum(marks[i_][1] for i_ in range(len(STRETCH)) if STRETCH[i_][0][0] != "k") + KIT["core_len"] * L)},
}
json.dump(layout, open(os.path.join(ROOT, "data", "zones", "hive_trunk_layout.json"), "w", encoding="utf8", newline="\n"), separators=(",", ":"))
# (the room's ways in, for tools/blender/hive_core_room.py: Blender's frame round the room's middle, x east, y north (Godot's -z), the main run's in at -y)
json.dump({"_doc": "Generated by tools/gen_hive_trunk.py: where each way into the core meets its wall, degrees round the room in Blender's frame (x east, y north).",
           "ports": [{"sec": ci_["sec"], "deg": round(math.degrees(math.atan2(-(ci_["p"][2] - core_c[2]), ci_["p"][0] - core_c[0])), 2)} for ci_ in core_ins]},
          open(os.path.join(ROOT, "assets", "hive", "core", "hive_core_ports.json"), "w", encoding="utf8", newline="\n"), indent=1)
json.dump({"_doc": "Generated by tools/gen_hive_trunk.py: the trunk's named points.", "waypoints": points}, open(os.path.join(ROOT, "data", "zones", "hive_trunk_points.json"), "w", encoding="utf8", newline="\n"), indent=1)
print("sections: %s; graph %d verts, %d edges, %d spawns; navmesh %d cells, %d holes" % (", ".join(sec["name"] for sec in SECTIONS), len(g_verts), len(g_edges), len(g_spawns), nav_cells, nav_holes))
print("the stretch: %d pieces, %d m, %d collision segments; ends at (%.0f, %.0f, %.0f), heading %.0f deg" % (len(pieces), layout["stats"]["m"], len(vols), x, y, z, math.degrees(th)))
