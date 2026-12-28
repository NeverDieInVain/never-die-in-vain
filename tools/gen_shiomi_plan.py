"""SHIOMI, THE SEAWALL's town, on THE CITY PLANNER (data/cities/shiomi.json), generated (the Developer 2026-11-20, plan v1
docs/cities/shiomi/plan_v1.png: "I want the center to be the town near the wall, but with suitable sensible layout and
realism, industrial districts to the sides" ... "yes, dont forget to have a main highway out that needs to match with the
roads used for the city").

Step 1, the centre (x -1700..1700, from the wall road inland ~2.4 km):
  the front road   the wall road through the town (its map pieces west and east come in at its ends: gates)
  rows             parallel to the wall, bowed with it near the front and straightening inland (gone by FADE_D m)
  the avenue       24 m, tree-lined, down the main road's own line from the wall road to the back edge, where the main road
                   (the highway out south, the same 24 m of asphalt) carries on: a gate
  columns          across the rows, sheared near the middle to run with the avenue, straight at the edges
  wallside quarter d 0..420: mid-rise, shops (zone mid); a boulevard (ring) at 420
  downtown         round the station (on the avenue, d ~1150): towers (core); the castle's park block at its north side
  manshon ring     the rest of d 420..1470 (mid); a boulevard (ring) at 1470; d 1470..1600 lesser buildings (outer)
  suburbs          d 1600..2400 (suburb): streets and lanes, a share of lanes left out
  gates            the wall road west / east (front ends), A7 and the A2 strip link (the edges, d ~1080), A1 and A2 works road
                   (the edges, d ~2000), the main road (the avenue's foot) and the EXPRESSWAY (the back edge, x ~1150)

Step 2, THE INDUSTRIAL BELTS (the Developer 2026-11-21 "then do belts"; plan v1's belts either side of the town, x +-1700..4400,
along the wall road): the town's grid carried on out, columns every BELT_STEP m, its rows only every other one or so:
  works            d 0..820 (industrial): 14 m works roads, big walled yards; west steel, cement, heavy works and a tank farm
                   (works / storage / tanks yards), east factories, chemical works, freight yards and fuel tanks (works / lorries /
                   tanks)
  green buffer     d 820..950: a park strip the length of each belt between the works and the homes
  workers' estates d 950..1600 (mid): danchi slabs, shops, schools
  The wall road's map pieces now come in at the belts' outer ends; the old A7 and A2 strip link spurs (works access roads
  ending in the belts) and the ten round works (ind_w1..5, ind_e1..5) gone: the belts are the works.

Step 2b, SCALED DOWN (the Developer 2026-11-21, a paint-over of the plan: "looks good but id scale it all down, for performance,
red as city, orange as industry, then you can do the rest as farmland, wasteland, whatever"):
  the town        six columns either side of the avenue (x ~-754..878), from the wall road back to d 1340 (its back road a ring);
                  re-blended ("downtown in the middle, surrounded by smaller buildings"): downtown round the station in the middle
                  (x +-300, d 420..960), a mid-rise ring round it (+-560, d 140..1210) and shops along the wall road, the sides and
                  back rows lesser buildings (outer); the castle's park east of downtown
  the works       either side from the town's edge out ~1.4 km (to x ~+-2200), d 0..820 only: no buffer, no estates
  the rest        the map's own ground (farmland, scrub)
  gates           the wall road west / east (the works' outer front ends), A1 / A2 WORKS ROAD (the works' outer back corners, out
                  inland), the main road (the avenue's foot), the EXPRESSWAY (the town's back east corner); their map points from
                  the zone as it was before step 1 (git d0108e5ef^), the old round town's first point dropped

Writes data/cities/shiomi.json, and with --zone patches data/zones/seawall.json's roads to meet its gates exactly (their
first point moved onto the gate node; the wall road split in two; road_z starting at the avenue's foot) and the castle's
spot. Run: python tools/gen_shiomi_plan.py [--zone]   (then the plan picture: tools/city_plan_png.gd)
"""
import json
import math
import random
import sys

R = random.Random(23)
X_HALF = 1700.0  # (step 1's half width: the columns' spacing comes from it)
FADE_D = 1800.0  # m inland: the rows no longer bow with the wall
# the wall road's own points over the town (the original, before it was split: the front road follows its curve)
WALL_ROAD = [[-5159, -10104], [-4410, -9652], [-3672, -9324], [-2936, -9076], [-2202, -8894], [-1468, -8768], [-734, -8694],
             [0, -8670], [734, -8694], [1468, -8768], [2202, -8894], [2936, -9076], [3672, -9324], [4410, -9652], [5159, -10104]]
ZW0 = -8670.0

KINDS = {
    "front": {"w": 16, "walk": 5, "r": 10, "trees": True},
    "avenue": {"w": 24, "walk": 6, "r": 12, "trees": True},
    "ring": {"w": 16, "walk": 4.5, "r": 10, "trees": True},
    "street": {"w": 10, "walk": 3.5, "r": 6},
    "lane": {"w": 5, "walk": 1.5, "r": 3},
    "works": {"w": 14, "walk": 2.5, "r": 12},
}

# rows: (d inland of the front road, kind); the suburbs alternate street and lane
ROWS = [(0, "front"), (140, "street"), (280, "street"), (420, "ring"), (560, "street"), (690, "street"), (820, "street"),
        (950, "street"), (1080, "street"), (1210, "street"), (1340, "ring")]
D_BACK = 1340.0
AVE_X = 56.0
# columns: x at the station's row; the avenue, then every ~137 m east and ~135 m west to the edges
COLS = [AVE_X] + [AVE_X + (X_HALF - AVE_X) * k / 12.0 for k in range(1, 7)] + [AVE_X - (X_HALF + AVE_X) * k / 13.0 for k in range(1, 7)]
COLS.sort()
# THE BELTS: columns out from the town's edges every BELT_STEP m to BELT_X; their rows (a subset of the town's: they meet its
# edge column at its own nodes) and each row's kind there
BELT_X = 2200.0
BELT_STEP = 300.0
BELT_E = [COLS[-1] + BELT_STEP * k for k in range(1, int(round((BELT_X - COLS[-1]) / BELT_STEP)) + 1)]
BELT_W = [COLS[0] - BELT_STEP * k for k in range(1, int(round((BELT_X + COLS[0]) / BELT_STEP)) + 1)]
ALLC = sorted(BELT_W + COLS + BELT_E)
BELT_ROWS = {0: "front", 280: "works", 560: "works", 820: "works"}
# (the estates' blocks 1080..1470 deep: danchi slabs round open ground, not the town's tight perimeter blocks)
RB = random.Random(57)  # (the belts' own: the town's layout unchanged by them)
WORKS_SKIP = 0.3  # a works road between two rows left out: a yard twice as wide
D_WORKS = 820.0
D_HOMES = 950.0
D_BELT = 1600.0


def town_col(x0):
    return COLS[0] - 1.0 <= x0 <= COLS[-1] + 1.0
D_STATION = 690.0  # (re-blended 2026-11-21: the station, downtown's middle, in the town's middle)
END_CLEAR = 35.0  # m: each road straight this far from its ends (its junction's edge on the straight: no slivers)


def catmull(pts, step=10.0):
    c = [pts[0]] + pts + [pts[-1]]
    out = []
    for i in range(1, len(c) - 2):
        p0, p1, p2, p3 = c[i - 1], c[i], c[i + 1], c[i + 2]
        seg = math.dist(p1, p2)
        m = max(1, int(seg / step))
        for j in range(m):
            t = j / m
            out.append([0.5 * (2 * p1[q] + (-p0[q] + p2[q]) * t + (2 * p0[q] - 5 * p1[q] + 4 * p2[q] - p3[q]) * t * t
                               + (-p0[q] + 3 * p1[q] - 3 * p2[q] + p3[q]) * t ** 3) for q in (0, 1)])
    out.append(pts[-1])
    return out


_WR = catmull(WALL_ROAD, 5.0)


def zw(x):
    """the front road's z at x (the wall road's curve)"""
    for a, b in zip(_WR, _WR[1:]):
        if a[0] <= x <= b[0]:
            u = (x - a[0]) / max(b[0] - a[0], 1e-6)
            return a[1] + (b[1] - a[1]) * u
    return _WR[0][1] if x < _WR[0][0] else _WR[-1][1]


def road_x(z):
    """THE SEAWALL's main road (the zone's "road": [260, 5200, 110, 2100, 0.3, 300])"""
    return 260.0 * math.sin(z / 5200.0) + 110.0 * math.sin(z / 2100.0 + 0.3) + 300.0


def row_z(x, d):
    return ZW0 + d + (zw(x) - ZW0) * max(0.0, 1.0 - d / FADE_D)


Z_STATION = row_z(AVE_X, D_STATION)
RX_REF = road_x(Z_STATION)


def col_x(x0, z):
    if x0 == AVE_X:
        return road_x(z)
    fade = max(0.0, 1.0 - abs(x0 - AVE_X) / 1000.0)
    return x0 + (road_x(z) - RX_REF) * fade


def node_at(x0, d):
    z = row_z(x0, d)
    x = col_x(x0, z)
    for _ in range(8):
        z = row_z(x, d)
        x = col_x(x0, z)
    return [x, z]


def _unit(a, b):
    dx, dz = b[0] - a[0], b[1] - a[1]
    l = math.hypot(dx, dz)
    return [dx / l, dz / l]


def tangent_row(x0, d):
    """the row's direction (+x) at its node: both roads off a junction along one line (no kink, no slivers)"""
    return _unit(node_at(x0 - 1.0, d), node_at(x0 + 1.0, d))


def tangent_col(x0, d):
    return _unit(node_at(x0, d - 1.0), node_at(x0, d + 1.0))


def world(x0, d):
    return node_at(x0, d)


# the castle's park: the block between these columns and rows (its middle the castle's spot)
PARK = (3, 5, 560.0, 820.0)  # (column indices east of the avenue: COLS index of AVE_X + 3 .. + 5; rows)


def main():
    ia = ALLC.index(AVE_X)
    park_c0, park_c1 = ia + PARK[0] - 1, ia + PARK[1] - 1
    t0, t1 = ALLC.index(COLS[0]), ALLC.index(COLS[-1])  # (the town's edge columns)
    nodes = {}
    for ci, x0 in enumerate(ALLC):
        for ri, (d, _) in enumerate(ROWS):
            if town_col(x0) or d in BELT_ROWS:
                nodes[(ci, ri)] = node_at(x0, d)

    def in_park(ci0, ci1, d0, d1):
        """an edge (between columns ci0..ci1, rows d0..d1) inside the park block"""
        return park_c0 <= min(ci0, ci1) and max(ci0, ci1) <= park_c1 and PARK[2] <= min(d0, d1) and max(d0, d1) <= PARK[3] and not (
            (ci0 == ci1 and ci0 in (park_c0, park_c1)) or (d0 == d1 and d0 in (PARK[2], PARK[3])))

    edges = []
    # rows: along x between neighbouring columns
    for ri, (d, kind) in enumerate(ROWS):
        for ci in range(len(ALLC) - 1):
            if in_park(ci, ci + 1, d, d):
                continue
            if not (town_col(ALLC[ci]) and town_col(ALLC[ci + 1])):
                if d not in BELT_ROWS:
                    continue
                kind = BELT_ROWS[d]  # (out in a belt)
            else:
                kind = ROWS[ri][1]
            if kind == "lane" and R.random() < 0.25 and t0 < ci < t1 - 1:
                continue  # (a suburb lane left out: a bigger, odder block)
            a, b = (ci, ri), (ci + 1, ri)
            pa, pb = nodes[a], nodes[b]
            via = []
            n = max(1, int(abs(pb[0] - pa[0]) / 10.0))
            ln = abs(pb[0] - pa[0])
            ta, tb = tangent_row(ALLC[ci], d), tangent_row(ALLC[ci + 1], d)
            via.append([pa[0] + ta[0] * END_CLEAR, pa[1] + ta[1] * END_CLEAR])
            for k in range(1, n):
                u = k / n
                if u * ln < END_CLEAR + 10 or (1 - u) * ln < END_CLEAR + 10:
                    continue
                x0 = ALLC[ci] + (ALLC[ci + 1] - ALLC[ci]) * u
                via.append(node_at(x0, d))
            via.append([pb[0] - tb[0] * END_CLEAR, pb[1] - tb[1] * END_CLEAR])
            edges.append([a, b, kind, via])
    # columns: along z between neighbouring rows (the avenue all the way; the rest skip the odd one in the suburbs)
    for ci, x0 in enumerate(ALLC):
        kind = "avenue" if ci == ia else "street"
        rws = list(range(len(ROWS))) if town_col(x0) else [ri for ri in range(len(ROWS)) if ROWS[ri][0] in BELT_ROWS]
        for ri, rj in zip(rws, rws[1:]):
            d0, d1 = ROWS[ri][0], ROWS[rj][0]
            if in_park(ci, ci, d0, d1):
                continue
            if not town_col(x0):
                kind = "works" if d0 < D_WORKS or ci in (0, len(ALLC) - 1) else "street"
                if d0 < D_WORKS and ci not in (0, len(ALLC) - 1) and RB.random() < WORKS_SKIP:
                    continue  # (a bigger works)
            a, b = (ci, ri), (ci, rj)
            pa, pb = nodes[a], nodes[b]
            via = []
            n = max(1, int(abs(pb[1] - pa[1]) / 10.0))
            ln = abs(pb[1] - pa[1])
            ta, tb = tangent_col(x0, d0), tangent_col(x0, d1)
            via.append([pa[0] + ta[0] * END_CLEAR, pa[1] + ta[1] * END_CLEAR])
            for k in range(1, n):
                u = k / n
                if u * ln < END_CLEAR + 10 or (1 - u) * ln < END_CLEAR + 10:
                    continue
                via.append(node_at(x0, d0 + (d1 - d0) * u))
            via.append([pb[0] - tb[0] * END_CLEAR, pb[1] - tb[1] * END_CLEAR])
            edges.append([a, b, kind if d0 < 1600 or ci % 2 == ia % 2 or ci in (t0, t1) or not town_col(x0) else "lane", via])
    rix = [r[0] for r in ROWS]
    gate_keys = {(0, 0), (len(ALLC) - 1, 0), (0, rix.index(D_WORKS)), (len(ALLC) - 1, rix.index(D_WORKS)), (ia, rix.index(D_BACK)), (t1, rix.index(D_BACK))}
    # a node left with two roads of one kind (a lane dropped beside it): one road through it (two strips meeting at a node
    # with no junction overlap at the slightest bend)
    while True:
        deg = {}
        for i, e in enumerate(edges):
            for k in e[:2]:
                deg.setdefault(k, []).append(i)
        two = [k for k, l in deg.items() if len(l) == 2 and edges[l[0]][2] == edges[l[1]][2] and edges[l[0]][:2] != edges[l[1]][:2][::-1]
               and k not in gate_keys]  # (a gate's node kept: a map road joins there)
        if not two:
            break
        k = two[0]
        i, j = deg[k]
        e1, e2 = edges[i], edges[j]
        p1 = ([e1[0]] + [None] * 0, e1)
        # orient e1 to end at k, e2 to start at k
        def pts_of(e, end_at):
            seq = [nodes[e[0]]] + e[3] + [nodes[e[1]]]
            ends = (e[0], e[1])
            if end_at == "end" and ends[1] != k or end_at == "start" and ends[0] != k:
                seq = seq[::-1]
                ends = ends[::-1]
            return seq, ends
        s1, n1 = pts_of(e1, "end")
        s2, n2 = pts_of(e2, "start")
        merged = [n1[0], n2[1], e1[2], s1[1:-1] + [nodes[k]] + s2[1:-1]]
        edges = [e for t, e in enumerate(edges) if t not in (i, j)] + [merged]
    # nodes left in the park with no road: gone; the rest named
    used = {k for e in edges for k in e[:2]}
    ids = {}
    out_nodes = {}
    for k in sorted(used):
        nid = "c%d_r%d" % k
        ids[k] = nid
        out_nodes[nid] = [round(nodes[k][0], 3), round(nodes[k][1], 3)]
    out_edges = []
    for a, b, kind, via in edges:
        e = [ids[a], ids[b], kind]
        if via:
            e.append([[round(v[0], 3), round(v[1], 3)] for v in via])
        out_edges.append(e)

    def rect(x0, x1, d0, d1):
        poly = []
        for k in range(9):
            poly.append(world(x0 + (x1 - x0) * k / 8, d0))
        for k in range(9):
            poly.append(world(x1, d0 + (d1 - d0) * k / 8))
        for k in range(9):
            poly.append(world(x1 - (x1 - x0) * k / 8, d1))
        for k in range(9):
            poly.append(world(x0, d1 - (d1 - d0) * k / 8))
        return [[round(p[0], 1), round(p[1], 1)] for p in poly]

    W = X_HALF + 60
    park_x0, park_x1 = ALLC[park_c0], ALLC[park_c1]
    # (the manshon slabs and mid-rise along the front, round downtown and down the avenue; walk-ups, shops and small offices
    # (outer) toward the sides and the back: not one band of slabs 3.4 km wide)
    WX0, WX1 = COLS[0] - 60, COLS[-1] + 60
    districts = [
        {"zone": "outer", "poly": rect(WX0, WX1, -60, D_BACK + 60)},
        {"zone": "mid", "poly": rect(WX0, WX1, -60, 150)},  # (the shops along the wall road)
        {"zone": "mid", "poly": rect(AVE_X - 560, AVE_X + 560, 140, 1210)},  # (the mid-rise ring round downtown)
        {"zone": "core", "poly": rect(AVE_X - 300, AVE_X + 300, 420, 960)},  # (downtown round the station; the sides and back rows outer)
        {"zone": "park", "poly": rect(park_x0 + 20, park_x1 - 20, PARK[2] + 20, PARK[3] - 20)},
    ]
    # the belts: west steel, cement and heavy works with a tank farm; east factories, chemical works, freight yards, fuel tanks
    yards = {-1: ["works", "works", "works", "storage", "storage", "tanks", "tanks"],
             1: ["works", "works", "lorries", "lorries", "storage", "tanks"]}
    for sx in (-1, 1):
        x0, x1 = sorted([(COLS[-1] + 20) if sx > 0 else (COLS[0] - 20), (BELT_E[-1] + 60) if sx > 0 else (BELT_W[-1] - 60)])
        districts.append({"zone": "industrial", "poly": rect(x0, x1, -60, D_WORKS + 60), "yards": yards[sx]})
    castle = world((park_x0 + park_x1) * 0.5, (PARK[2] + PARK[3]) * 0.5)
    station = world(AVE_X, D_STATION)

    def gate(ci, d):
        ri = [r[0] for r in ROWS].index(d)
        return out_nodes[ids[(ci, ri)]]

    gates = {
        "wall road west": gate(0, 0), "wall road east": gate(len(ALLC) - 1, 0),
        "A1 WEST VALLEY ROAD": gate(0, D_WORKS), "A2 WORKS ROAD": gate(len(ALLC) - 1, D_WORKS),
        "main road": gate(ia, D_BACK), "EXPRESSWAY": gate(t1, D_BACK),
    }

    def line(x0, x1, d, n):
        return [world(x0 + (x1 - x0) * k / n, d) for k in range(n + 1)]

    def down(x, d0, d1, n):
        return [world(x, d0 + (d1 - d0) * k / n) for k in range(n + 1)]
    XBW, XBE, XTW, XTE, DB = BELT_W[-1] - 30, BELT_E[-1] + 30, COLS[0] - 30, COLS[-1] + 30, D_WORKS + 30
    # (the town and its works: along the front, down the east works' end, back along its back to the town, down the town's
    # east side, along its back, and the same up the west)
    ol = (line(XBW, XBE, -40, 40) + down(XBE, -40, DB, 8)[1:] + line(XBE, XTE, DB, 10)[1:] + down(XTE, DB, D_BACK + 30, 6)[1:]
          + line(XTE, XTW, D_BACK + 30, 12)[1:] + down(XTW, D_BACK + 30, DB, 6)[1:] + line(XTW, XBW, DB, 10)[1:] + down(XBW, DB, -40, 8)[1:-1])
    outline = [[round(q[0], 1), round(q[1], 1)] for q in ol]
    d = {
        "_doc": "GENERATED by tools/gen_shiomi_plan.py (edit that, not this). SHIOMI on THE CITY PLANNER (scripts/city_plan.gd): world metres [x, z]; the same format as lab_01. Districts: later ones win; 'park' a block left to its landmark.",
        "id": "shiomi",
        "_doc_belts": "step 2b (2026-11-21, scaled down): the town x ~-754..878 to d 1340; the works either side to x ~+-2200, d 0..820",
        "seed": 31,
        "centre": [round(station[0], 1), round(station[1], 1)],
        "core_r": 0,
        "mid_r": 1500,
        "rows": {"industrial": 3},  # (the belts: three rows of sheds deep, their 300-400 m works not left as open concrete)
        "kinds": KINDS,
        "districts": districts,
        "landmarks": [{"kind": "castle", "at": [round(castle[0], 1), round(castle[1], 1)]}],
        "outline": outline,
        "gates": {k: v for k, v in gates.items()},
        "nodes": out_nodes,
        "edges": out_edges,
    }
    with open("data/cities/shiomi.json", "w", encoding="utf-8", newline="\n") as f:
        json.dump(d, f, indent=1)
        f.write("\n")
    print("shiomi: %d nodes, %d edges; castle at %s, station at %s" % (len(out_nodes), len(out_edges), d["landmarks"][0]["at"], d["centre"]))
    for k, v in gates.items():
        print("  gate %-24s %s" % (k, v))
    if "--zone" in sys.argv:
        patch_zone(gates, outline, d)


def plan_d(g):
    """a gate node's row d (from its z at the edge)"""
    return min((r[0] for r in ROWS), key=lambda d: abs(row_z(g[0], d) - g[1]))


def patch_zone(gates, outline, plan):
    p = "data/zones/seawall.json"
    z = json.load(open(p, encoding="utf-8"))
    F = z["features"]
    roads = {f.get("name"): f for f in F if f.get("type") == "road"}
    # the wall road: split at the town's front ends
    if "wall road" not in roads and "wall road west" in roads:
        # (already split: joined back into the original line first, then split at the gates again)
        w, e = roads["wall road west"], roads["wall road east"]
        whole = dict(w, name="wall road", pts=WALL_ROAD)
        whole["_doc"] = w.get("_doc", "").split("; split at")[0]
        i = F.index(w)
        F[i] = whole
        F.remove(e)
        roads = {f.get("name"): f for f in F if f.get("type") == "road"}
    if "wall road" in roads:
        wr = roads["wall road"]
        pts = wr["pts"]
        west = [q for q in pts if q[0] < gates["wall road west"][0] - 300] + [gates["wall road west"]]
        east = [gates["wall road east"]] + [q for q in pts if q[0] > gates["wall road east"][0] + 300]
        i = F.index(wr)
        ww = dict(wr, name="wall road west", pts=west)
        ee = dict(wr, name="wall road east", pts=east)
        ww["_doc"] = ee["_doc"] = wr.get("_doc", "") + "; split at Shiomi's front road (tools/gen_shiomi_plan.py: the town's own front road between, the gates its ends)"
        F[i:i + 1] = [ww, ee]
        roads = {f.get("name"): f for f in F if f.get("type") == "road"}
    # each road's town end onto its gate: the points inside the town dropped
    # the old works' spurs (ending in the belts: their grid is the way in now)
    F[:] = [f for f in F if not (f.get("type") == "road" and f.get("name") in ("A7 WEST INDUSTRY ROAD", "A2 STRIP LINK EAST"))]
    roads = {f.get("name"): f for f in F if f.get("type") == "road"}
    import subprocess
    orig = json.loads(subprocess.check_output(["git", "show", "d0108e5ef^:data/zones/seawall.json"]))
    orig_pts = {f.get("name"): f["pts"] for f in orig["features"] if f.get("type") == "road"}
    for name in ("A1 WEST VALLEY ROAD", "A2 WORKS ROAD", "EXPRESSWAY"):
        f = roads.get(name)
        if f is None:
            continue
        g = gates[name]
        lead = []
        if name.startswith("A"):  # (inland from the works' back corner first, down its column: the junction square)
            x0 = ALLC[0] if g[0] < 0 else ALLC[-1]
            lead = [[round(v, 1) for v in node_at(x0, D_WORKS + dd)] for dd in (120.0, 240.0)]
        pts = orig_pts[name][1:]  # (the old round town's gate dropped)
        pts = [q for q in pts if math.dist(q, g) > (420 if lead else 250) and q[1] > g[1]]
        f["pts"] = [g] + lead + pts
    z["road_z"][0] = gates["main road"][1]
    # the old round town out; the city in (its landmarks: the castle; the rest the plan's own schools and parks)
    old = [f for f in F if f.get("type") == "town" and f.get("id") == "shiomi"]
    city = {"type": "city", "id": "shiomi", "name": "SHIOMI", "name_ja": "潮見", "plan": "res://data/cities/shiomi.json", "at_risk": True,
            "c": plan["centre"], "r": 1250.0, "outline": outline, "landmarks": plan["landmarks"], "traffic": False,
            "_doc": "THE CITY PLANNER's Shiomi (tools/gen_shiomi_plan.py, plan v1 docs/cities/shiomi/plan_v1.png): replaced the round 'town' of 2026-11-03 (2026-11-21)"}
    if old:
        F[F.index(old[0])] = city
    else:
        for i, f in enumerate(F):
            if f.get("type") == "city" and f.get("id") == "shiomi":
                F[i] = city
    # the two works next to the wall that sat where the town now reaches (the belts are step 2)
    gone = {"ind_w0", "ind_e0"} | {"ind_%s%d" % (sd, k) for sd in "we" for k in range(1, 6)}  # (step 2: the belts are the works)
    z["features"] = [f for f in F if f.get("id") not in gone]
    with open(p, "w", encoding="utf-8", newline="\n") as fh:
        json.dump(z, fh, indent=1, ensure_ascii=False)
        fh.write("\n")
    print("patched", p)


main()
