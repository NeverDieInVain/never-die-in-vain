"""KUNIHARA, an open map of planned new towns among steep grass hills (the Developer 2026-12-12: "start work on a new map with
nice wide open cities as per this picture reference, and also make sure the entire map isnt too flat, have some verticality as
per second pic"; then "note how wide and open they are , very playable"). The first picture: whole-block towers standing well
apart on verges and aprons, long straight avenues, few trees. The second: a fight on a grass hillside, the hills rising round it.

Writes data/zones/kunihara.json (a zone-builder zone, docs/zone_builder.md) and its three cities' plans on THE CITY PLANNER,
data/cities/kunihara_<id>.json, every block of the planner's "wide" zone (scripts/city_plan.gd THE WIDE CITY).

The ground (north is -z; x east; heights in m):
  the rim        mountains to ~900 m along the north edge, big hills of 300-450 m down the east and west sides
  the basin      a broad open basin ~11 km wide down the middle, never flat: grass downs rising and falling 20-60 m
  the hogbacks   long steep grass hills standing 90-190 m out of it every few km, the cover and the high ground
                 (HOGBACKS below): no more than ~3 km of open ground between one and the next
  the river      the Kuni-gawa, winding north to south, west of the main city
The cities:
  KUNIHARA       the main one, on the valley floor: ~2.6 x 1.9 km
  HIGASHIDAI     on a bench in the east hills ~120 m over the valley, looking down on KUNIHARA 7 km off
  MIDORIGAOKA    estates in a high hollow in the north-west hills
Built out 2026-12-13 (the Developer: "keep building it out then build a mission for it, a BETA incursion where some have slipped
past a front line"):
  the expressway the first picture's long pale raised road: 25 m up on piers over a street through the middle of KUNIHARA, hill
                 to hill (Landmarks' "expressways"; a TSF and a Destroyer-class pass under it)
  the rest of THE LANDMARKS (data/landmarks.json "zones"): rock outcrops on the hills, the bridge, power lines
  SAWANO, OKUBO  farm villages in the south-west and south-east downs, each on its road; the Sawano road bridges the river
  the front      across the top of the basin (the role table's "front": nothing built there, a line of fire on the skyline in a
                 mission, scripts/front_life.gd)
  the base       a forward pad in the south (the mission's start), FARP TOGAWA by the south road
Also writes data/sorties/zones/kunihara.json: the places by role for the sorties flown here.

Run: python tools/gen_kunihara.py   then bake:
  godot --headless --path . -s tools/gen_zone.gd -- --zone=kunihara --preview=<png>
and look at a plan: godot --headless --path . -s tools/city_plan_png.gd -- --plan=kunihara_main --zone=kunihara --px=1
"""
import json
import math
import random

KINDS = {
    "boulevard": {"w": 27, "walk": 5.0, "r": 14, "bare": True},
    "road": {"w": 15, "walk": 4.0, "r": 10, "bare": True},
}


class City:
    """A wide city's plan: a grid of big blocks (cols x rows of them, metres), a boulevard every few, the corners of the grid
    left off to a rounded, uneven outline; turned yaw degrees and put at `at`."""

    def __init__(self, cid, seed, at, yaw, cols, rows, bv, bh, power=2.6, jit=0.12):
        self.id, self.seed, self.at, self.yaw = cid, seed, at, yaw
        R = random.Random(seed)
        self.xs = [-sum(cols) / 2.0]
        for c in cols:
            self.xs.append(self.xs[-1] + c)
        self.zs = [-sum(rows) / 2.0]
        for r in rows:
            self.zs.append(self.zs[-1] + r)
        self.bv, self.bh = bv, bh
        a, b = sum(cols) / 2.0, sum(rows) / 2.0
        self.a, self.b = a, b
        self.cells = set()
        for i in range(len(cols)):
            for j in range(len(rows)):
                x, z = self.mid(i, j)
                if abs(x / a) ** power + abs(z / b) ** power < 0.86 + R.uniform(-jit, jit):
                    self.cells.add((i, j))
        # (no block joined to the rest by a corner only, none on its own)
        for c in sorted(self.cells):
            if sum((c[0] + d[0], c[1] + d[1]) in self.cells for d in ((1, 0), (-1, 0), (0, 1), (0, -1))) < 2:
                self.cells.discard(c)

    def mid(self, i, j):
        return (self.xs[i] + self.xs[i + 1]) / 2.0, (self.zs[j] + self.zs[j + 1]) / 2.0

    def world(self, p):
        c, s = math.cos(math.radians(self.yaw)), math.sin(math.radians(self.yaw))
        return [round(self.at[0] + p[0] * c - p[1] * s, 1), round(self.at[1] + p[0] * s + p[1] * c, 1)]

    def mid_world(self, i, j):
        return self.world(self.mid(i, j))

    def node(self, i, j):
        return self.world((self.xs[i], self.zs[j]))

    def rect(self, i0, j0, i1, j1):
        """The blocks (i0, j0) to (i1, j1), as a district's polygon."""
        return [self.world(q) for q in ((self.xs[i0], self.zs[j0]), (self.xs[i1 + 1], self.zs[j0]), (self.xs[i1 + 1], self.zs[j1 + 1]), (self.xs[i0], self.zs[j1 + 1]))]

    def out(self, side):
        """The end of the boulevard nearest the middle on a side (n s e w): its node, and the way out of the city there."""
        if side in "ns":
            i = min(self.bv, key=lambda k: abs(self.xs[k]))
            js = [j for j in range(len(self.zs)) if self.has_node(i, j)]
            j = min(js) if side == "n" else max(js)
            d = (0.0, -1.0 if side == "n" else 1.0)
        else:
            j = min(self.bh, key=lambda k: abs(self.zs[k]))
            iss = [i for i in range(len(self.xs)) if self.has_node(i, j)]
            i = min(iss) if side == "w" else max(iss)
            d = (-1.0 if side == "w" else 1.0, 0.0)
        c, s = math.cos(math.radians(self.yaw)), math.sin(math.radians(self.yaw))
        return self.node(i, j), (d[0] * c - d[1] * s, d[0] * s + d[1] * c)

    def has_node(self, i, j):
        return any((i + di, j + dj) in self.cells for di in (-1, 0) for dj in (-1, 0))

    def outline(self, m=45.0):
        """The blocks' outer edge, m out: walked round its boundary (the city on the left), each corner pushed out."""
        nxt = {}
        for (i, j) in self.cells:
            for a, b, n in (((i, j), (i + 1, j), (i, j - 1)), ((i + 1, j), (i + 1, j + 1), (i + 1, j)),
                            ((i + 1, j + 1), (i, j + 1), (i, j + 1)), ((i, j + 1), (i, j), (i - 1, j))):
                if n not in self.cells:
                    nxt[a] = b
        start = min(nxt)
        ring, k = [start], nxt[start]
        while k != start:
            ring.append(k)
            k = nxt[k]
        out = []
        for q in range(len(ring)):
            p0, p1, p2 = ring[q - 1], ring[q], ring[(q + 1) % len(ring)]
            d0 = (p1[0] - p0[0], p1[1] - p0[1])
            d1 = (p2[0] - p1[0], p2[1] - p1[1])
            if d0 == d1:
                continue
            x = self.xs[p1[0]] + m * (d0[1] + d1[1])
            z = self.zs[p1[1]] - m * (d0[0] + d1[0])
            out.append(self.world((x, z)))
        return out

    def plan(self, about, mixes, reach):
        ids, nodes, edges = {}, {}, []
        for j in range(len(self.zs)):
            for i in range(len(self.xs)):
                if self.has_node(i, j):
                    ids[(i, j)] = "n%d" % len(ids)
                    nodes[ids[(i, j)]] = self.node(i, j)
        for j in range(len(self.zs)):
            for i in range(len(self.xs)):
                if (i, j) in self.cells or (i, j - 1) in self.cells:
                    edges.append([ids[(i, j)], ids[(i + 1, j)], "boulevard" if j in self.bh else "road"])
                if (i, j) in self.cells or (i - 1, j) in self.cells:
                    edges.append([ids[(i, j)], ids[(i, j + 1)], "boulevard" if i in self.bv else "road"])
        far = [self.world(q) for q in ((-9000, -9000), (9000, -9000), (9000, 9000), (-9000, 9000))]
        return {
            "_doc": "GENERATED by tools/gen_kunihara.py (edit that, not this). " + about + " Same format as lab_01; every block of the \"wide\" zone (scripts/city_plan.gd THE WIDE CITY), a district's \"yards\" what its blocks may be.",
            "id": "kunihara_" + self.id, "seed": self.seed, "centre": self.world((0, 0)), "core_r": 0, "mid_r": reach, "looks": LOOKS, "kinds": KINDS,
            "districts": [{"zone": "wide", "poly": far if poly is None else poly, "yards": yards} for poly, yards in mixes],
            "nodes": nodes, "edges": edges, "outline": self.outline(24.0),
        }

    def feature(self, name, ja):
        ol = self.outline(24.0)
        return {"type": "city", "id": self.id, "name": name, "name_ja": ja, "plan": "res://data/cities/kunihara_%s.json" % self.id,
                "c": self.world((0, 0)), "r": round(0.5 * math.hypot(2 * self.a, 2 * self.b) * 0.8, 1), "outline": ol, "traffic": False, "cars": False}


# THE LOOKS (scripts/city_plan.gd; the Developer 2026-12-14: "currently they are all grey concrete apartment buildings, maybe some sleeker
# glass buildings?"): the estates' long slabs stay flats for the most part, the towers are offices, glass ones thickest at the centre
LOOKS = {"tower": {"glass": 8, "grid": 2.5, "ribbon": 2, "brick": 1}, "step": {"glass": 6, "grid": 2.5, "ribbon": 2.5, "brick": 1.5},
         "wing": {"glass": 3, "grid": 1.5, "ribbon": 3, "brick": 1.5}, "slabs": {"flats": 6, "brick": 2.5, "ribbon": 1.5}}

# what a block may be, by the part of the city (the planner's patterns)
CENTRE = ["tower", "tower", "tower", "step", "step", "plaza", "hall"]
INNER = ["tower", "step", "step", "slabs", "slabs", "plaza", "lawn"]
ESTATE = ["slabs", "slabs", "slabs", "slabs", "step", "lawn", "school"]
GREEN = ["lawn"]

MAIN = City("main", 1203, (150.0, 1500.0), -9.0,
            [215, 200, 230, 210, 240, 225, 225, 240, 200, 230, 205, 215], [185, 200, 190, 215, 205, 205, 215, 190, 200, 185], (3, 6, 9), (2, 5, 8))
EAST = City("higashidai", 1211, (7300.0, -900.0), 14.0, [210, 225, 205, 230, 215, 205, 220], [190, 205, 215, 200, 195], (3, 5), (2,), 3.0)
NORTH = City("midorigaoka", 1223, (-6300.0, -7000.0), 24.0, [215, 225, 210, 220, 205, 215], [200, 190, 210, 195, 205], (3,), (2,), 2.8)


def curve(pts, step):
    """pts smoothed (Catmull-Rom), a point every ~step m: no corners in a river or a valley."""
    c = [pts[0]] + pts + [pts[-1]]
    out = []
    for i in range(1, len(c) - 2):
        p0, p1, p2, p3 = c[i - 1], c[i], c[i + 1], c[i + 2]
        n = max(1, round(math.dist(p1, p2) / step))
        for k in range(n):
            t = k / n
            out.append([round(0.5 * (2 * p1[q] + (p2[q] - p0[q]) * t + (2 * p0[q] - 5 * p1[q] + 4 * p2[q] - p3[q]) * t * t
                                     + (3 * p1[q] - p0[q] - 3 * p2[q] + p3[q]) * t ** 3), 1) for q in (0, 1)])
    return out + [list(pts[-1])]


def lay(pts, step=60.0, rmin=220.0, straight=110.0):
    """A road's centre line by pts, a point every ~step m: never turning back on itself, no bend tighter than rmin, its ends left as laid
    for `straight` m (a city's gate). (curve() is uniform: after a short leg, the 130 m out of a gate, a long one threw it back over
    itself: the Midorigaoka road lay three deep at the city's edge, the others bent on a 7 m radius; the Developer 2026-12-13 "road looks a little
    broken in places".)"""
    # the line by its points, spaced by distance (centripetal), then evenly sampled
    c = [[2 * pts[0][q] - pts[1][q] for q in (0, 1)]] + [list(p) for p in pts] + [[2 * pts[-1][q] - pts[-2][q] for q in (0, 1)]]
    fine = []
    for i in range(1, len(c) - 2):
        p = c[i - 1:i + 3]
        t = [0.0]
        for k in range(3):
            t.append(t[-1] + max(math.dist(p[k], p[k + 1]), 1e-3) ** 0.5)
        n = max(2, round(math.dist(p[1], p[2]) / 10.0))
        for s in range(n):
            u = t[1] + (t[2] - t[1]) * s / n
            mix = lambda a, b, ta, tb: [a[q] + (b[q] - a[q]) * (u - ta) / (tb - ta) for q in (0, 1)]
            a1, a2, a3 = (mix(p[k], p[k + 1], t[k], t[k + 1]) for k in range(3))
            fine.append(mix(mix(a1, a2, t[0], t[2]), mix(a2, a3, t[1], t[3]), t[1], t[2]))
    fine.append(list(pts[-1]))

    def even(line, d):
        out, left = [line[0]], d
        for a, b in zip(line, line[1:]):
            ln, at = math.dist(a, b), 0.0
            while ln - at >= left:
                at += left
                out.append([a[q] + (b[q] - a[q]) * at / ln for q in (0, 1)])
                left = d
            left -= ln - at
        if math.dist(out[-1], line[-1]) < d * 0.5:
            out.pop()
        return out + [line[-1]]

    def radius(a, b, e):
        ab, be, ae = math.dist(a, b), math.dist(b, e), math.dist(a, e)
        area = abs((b[0] - a[0]) * (e[1] - a[1]) - (b[1] - a[1]) * (e[0] - a[0]))
        return 1e9 if area < 1e-6 else ab * be * ae / (2.0 * area)
    # eased till no bend is tighter than rmin: each tight spot and its neighbours drawn toward the middle of the points beside them
    d = 20.0
    line = even(fine, d)
    for turn in range(6000):
        hold = int(straight / d)
        tight = {j for i in range(1, len(line) - 1) if radius(line[i - 1], line[i], line[i + 1]) < rmin for j in range(i - 3, i + 4)}
        tight = [i for i in tight if hold < i < len(line) - 1 - hold]
        if not tight:
            break
        new = {i: [line[i][q] + 0.5 * ((line[i - 1][q] + line[i + 1][q]) * 0.5 - line[i][q]) for q in (0, 1)] for i in tight}
        for i, q in new.items():
            line[i] = q
        if turn % 50 == 49:
            line = even(line, d)
    worst = min((radius(line[i - 1], line[i], line[i + 1]), i) for i in range(1, len(line) - 1))
    assert worst[0] > rmin * 0.8, "a road's bend still %.0f m at %s: its points ask for too much" % (worst[0], line[worst[1]])
    return [[round(q[0], 1), round(q[1], 1)] for q in even(line, step)]


def hog(name, h, w, *pts):
    """One hogback: its spine as laid, its height and half-width (hill() makes the land of it)."""
    return {"name": name, "pts": curve([list(p) for p in pts], 150), "w": float(w), "h": float(h)}


def hill(hb):
    """A hogback's land, as the builder's ranges laid over each other: a long low foot, the body on the middle of it, two or
    three tops along the crest and spurs out to the sides. (One range alone is a tube: level from end to end, round at both.)"""
    rng = random.Random(hb["name"])
    pts, h, w, n = hb["pts"], hb["h"], hb["w"], len(hb["pts"])
    part = lambda f0, f1: pts[int(f0 * (n - 1)):max(int(f0 * (n - 1)) + 2, int(f1 * (n - 1)) + 1)]
    out = []

    def lay(what, line, k, kw):
        out.append({"type": "range", "name": "%s: %s" % (hb["name"], what), "pts": [[round(q[0], 1), round(q[1], 1)] for q in line],
                    "w": round(w * kw), "h": round(h * k), "rough": 0.3})

    lay("foot", pts, 0.3, 1.05)
    lay("body", part(rng.uniform(0.08, 0.2), rng.uniform(0.8, 0.94)), 0.3, 0.95)
    at = rng.uniform(0.2, 0.3)
    while at < 0.85:
        half = rng.uniform(0.04, 0.1)
        lay("top", part(at - half, at + half), rng.uniform(0.28, 0.46), rng.uniform(0.6, 0.8))
        at += rng.uniform(0.22, 0.34)
    side = rng.choice((-1, 1))
    for f in (rng.uniform(0.12, 0.28), rng.uniform(0.42, 0.58), rng.uniform(0.72, 0.9)):
        i = min(int(f * (n - 1)), n - 2)
        (ax, az), (bx, bz) = pts[i], pts[i + 1]
        ang = math.atan2(bz - az, bx - ax) + side * math.radians(rng.uniform(50, 85))
        run = w * rng.uniform(0.7, 1.0)
        end = [ax + math.cos(ang) * run, az + math.sin(ang) * run]
        mid = [ax + math.cos(ang) * run * 0.55, az + math.sin(ang) * run * 0.55]
        lay("spur", [pts[i], mid], 0.2, 0.55)
        lay("spur's nose", [pts[i], end], 0.16, 0.5)
        side = -side
    return out


# THE HOGBACKS: the steep grass hills out of the basin, [height over the downs, half-width, along]. Laid by hand: each city
# looked down on from close by, an avenue's end on a hill, the gaps between them the ways through.
HOGBACKS = [
    hog("the west shoulder", 265, 640, (-2850, -1100), (-3050, 900), (-2800, 2900)),
    hog("the east shoulder", 235, 600, (2500, 4100), (2750, 2500), (2650, 1150)),
    hog("Nagane", 220, 560, (750, -1250), (2100, -1650), (3700, -2300)),
    hog("Ushi-no-se", 190, 540, (150, 4300), (1000, 4500), (2000, 5200)),
    hog("Ura-yama", 270, 640, (9350, -2700), (9500, -900), (9100, 900)),
    hog("Kami-no-o", 250, 620, (-8200, -8700), (-8350, -7000), (-7900, -5200)),
    hog("Kitane", 235, 620, (-3900, -3600), (-2900, -4400), (-2700, -5800)),
    hog("Torigoe", 200, 540, (1200, -5200), (2800, -6000), (3300, -7600)),
    hog("Minamine", 230, 600, (2600, 7300), (3700, 8800), (3400, 10600)),
    hog("Kamenose", 215, 570, (-4300, 7900), (-3600, 9500), (-4300, 11300)),
    hog("Hiraki", 165, 480, (1500, 9300), (1100, 10900)),
    hog("Nishi-no-o", 240, 620, (-5600, 2300), (-7600, 1500), (-9300, 2300)),
    hog("Tanzaka", 200, 560, (-8600, 8400), (-7000, 8900)),
    hog("Higashi-no-o", 230, 600, (5700, 3100), (7700, 3900), (9500, 3300)),
    hog("Kurose", 200, 560, (8300, 10400), (6700, 11300)),
    hog("Oku-no-yama", 250, 640, (-4600, -9800), (-6300, -10500), (-8200, -10000)),
    hog("Sandan", 170, 500, (200, -9000), (1800, -9500)),
]


def far_from(p, pts):
    """metres from p to a line of points"""
    best = 1e9
    for (ax, az), (bx, bz) in zip(pts, pts[1:]):
        dx, dz = bx - ax, bz - az
        t = max(0.0, min(1.0, ((p[0] - ax) * dx + (p[1] - az) * dz) / max(dx * dx + dz * dz, 1e-9)))
        best = min(best, math.dist(p, (ax + dx * t, az + dz * t)))
    return best


def knolls(roads, river):
    """THE KNOLLS: short steep grass hills 60-115 m over the land between the hogbacks (the second picture: a fight on a
    hillside, another hill over it wherever it looks). Clear of the cities, the roads and the river; ~1.5 km apart, so there
    is always open ground to go round one."""
    rng = random.Random(5521)
    out, spots = [], []
    for _ in range(6000):
        p = [rng.uniform(-9800, 9800), rng.uniform(-10500, 13000)]
        ang, half = rng.uniform(0, math.pi), rng.uniform(60, 260)
        h, w = rng.uniform(60, 115), rng.uniform(230, 320)
        a = [p[0] - math.cos(ang) * half, p[1] - math.sin(ang) * half]
        b = [p[0] + math.cos(ang) * half, p[1] + math.sin(ang) * half]
        if any(math.dist(p, q) < 1400 for q in spots):
            continue
        if any(min(math.dist(e, c.world((0, 0))) for e in (p, a, b)) < math.hypot(c.a, c.b) + 380 for c in (MAIN, EAST, NORTH)):
            continue
        if any(min(far_from(e, q["pts"]) for e in (p, a, b)) < q["w"] + 120 for q in HOGBACKS):
            continue
        if any(min(far_from(e, r) for e in (p, a, b)) < w + 60 for r in roads + [river]):
            continue
        spots.append(p)
        # (its foot, and a top off to one end of it at another angle: no two alike)
        k, t = rng.uniform(0.35, 0.6), rng.uniform(-0.6, 0.6)
        c, ang2, l2 = [p[0] + (b[0] - p[0]) * t, p[1] + (b[1] - p[1]) * t], ang + rng.uniform(0.5, 1.4), rng.uniform(30, 150)
        for what, q0, q1, kh, kw in (("", a, b, 1.0 - k, 1.1), (": top", [c[0] - math.cos(ang2) * l2, c[1] - math.sin(ang2) * l2],
                                                                 [c[0] + math.cos(ang2) * l2, c[1] + math.sin(ang2) * l2], k, 0.85)):
            out.append({"type": "range", "name": "knoll %d%s" % (len(spots), what), "pts": [[round(q0[0], 1), round(q0[1], 1)], [round(q1[0], 1), round(q1[1], 1)]],
                        "w": round(w * kw), "h": round(h * kh), "rough": 0.15})
    return out


def link(a, b, *via):
    """A road from city a's side to city b's (each (city, side)): out along each one's boulevard 260 m, then by the points between."""
    (pa, da), (pb, db) = a[0].out(a[1]), b[0].out(b[1])
    run = lambda p, d, m: [round(p[0] + d[0] * m, 1), round(p[1] + d[1] * m, 1)]
    return [pa, run(pa, da, 130), run(pa, da, 300)] + [list(v) for v in via] + [run(pb, db, 300), run(pb, db, 130), pb]


def leave(a, *via):
    pa, da = a[0].out(a[1])
    run = lambda m: [round(pa[0] + da[0] * m, 1), round(pa[1] + da[1] * m, 1)]
    return [pa, run(130), run(300)] + [list(v) for v in via]


GATE_W = 27.0  # m, the boulevards' asphalt ("kinds"): each road widens to it on its way in to a gate (Props.gate_width)


def road(name, pts):
    """(Its curve laid here, a point every ~60 m, lay(): the paved ribbon, the painted track under it and the landmarks' bridges all on the one line.)"""
    return {"type": "road", "name": name, "pts": lay([list(q) for q in pts]), "w": 9.0, "gate_w": GATE_W, "paved": True, "class": "arterial", "smooth": True}


PAD = (-300.0, 14500.0)
FARP = (-1120.0, 8700.0)

# THE WAYS IN to KUNIHARA (the sorties' "streams": data/sorties/zones/kunihara.json): where the BETA that got past the front come
# at the city, each by one of its roads: "at" the road's gate, "from" 3 km out on the line to the road's point `m` m along (they had been laid
# by hand, up to 360 m beside the roads they're named for: GPT's review 2026-12-13). The formations form up 2-2.6 km out on it.
STREAMS = {
    "north": {"name": "THE NORTH ROAD", "name_ja": "北街道", "road": "the Midorigaoka road", "m": 1800.0},
    "east": {"name": "THE HIGASHIDAI ROAD", "name_ja": "東台街道", "road": "the Higashidai road", "m": 2300.0},
    "west": {"name": "THE SAWANO ROAD", "name_ja": "沢野街道", "road": "the Sawano road", "m": 1800.0},  # (the road bends off round a hill: its gate, then straight)
}


def streams(roads):
    out = {}
    for k, w in STREAMS.items():
        pts = next(r["pts"] for r in roads if r["name"] == w["road"])
        left, at, q = w["m"], pts[0], pts[-1]
        for a, b in zip(pts, pts[1:]):
            if math.dist(a, b) >= left:
                q = [a[i] + (b[i] - a[i]) * left / math.dist(a, b) for i in (0, 1)]
                break
            left -= math.dist(a, b)
        d = math.dist(at, q)
        out[k] = {"name": w["name"], "name_ja": w["name_ja"], "at": [round(v) for v in at], "from": [round(at[i] + (q[i] - at[i]) * 3000.0 / d) for i in (0, 1)]}
    return out


def roles(roads):
    """The places by role (docs/sortie_modules.md)."""
    return {
        "_doc": "Places by ROLE for the sorties on KUNIHARA (data/zones/kunihara.json). Written by tools/gen_kunihara.py (edit that and re-run it). The front is across the top of the basin, 11 km north of the city, and faces north; the BETA that got past it come down on KUNIHARA by the low ground between the hills (streams). Coordinates: world metres, x east, z south.",
        "zone": "kunihara", "chaff_allowed": True,
        "names": {"front_name": "THE KITAMATA LINE", "front_name_ja": "北又防衛線", "farp_name": "FARP TOGAWA", "city_name": "KUNIHARA", "city_name_ja": "国原"},
        "start": {"pad": {"x": PAD[0], "z": PAD[1], "yaw": 0.0, "ground": True, "home": "pad", "name": "THE SOUTH FORWARD PAD", "name_ja": "南前進発着場"},
                  "farp": {"x": FARP[0], "z": FARP[1], "yaw": 0.0, "ground": True, "home": "farp", "name": "FARP TOGAWA", "name_ja": "十川前進補給点"}},
        "front": {"line": [[-4600, -9900], [-2900, -10300], [-900, -10500], [1200, -10400], [3200, -10000]], "front_dir": [0, -1], "c": [-900, -10150], "cross": [-900, -11000],
                  "approach": [-900, -9200], "hold": [-900, -10100], "hold_watch": [-900, -11400], "assault": [-900, -12000], "assault_far": [-900, -13200]},
        "city": {"c": list(MAIN.at), "r": 1000.0, "south": MAIN.node(6, 8), "crossing": MAIN.node(6, 5), "gate": [-900, 3900], "streams": streams(roads)},
        "nest_sites": [{"id": "city", "name": "KUNIHARA", "c": list(MAIN.at), "groups": [list(MAIN.at)] * 3, "search": list(MAIN.at)}],
        "nest": {"deep": [-900, -13800]},
        "search_sector": {"c": list(MAIN.at), "r": 2200.0},
        "exit": {"safe_line": [-200, 4200], "extract": [-900, 5200]},
        "battery": {"guns": [900, 13300], "rockets": [-2300, 12200]},
        "rtb": {"pad": [[-700, 4300], [-900, 7600], [-300, 11500]], "farp": [[-800, 4300]]},
        "_rtb_doc": "The way home from the city, home itself not in it (rtb.<start>.out is it reversed: the way out).",
    }


def main():
    plans = [
        MAIN.plan("KUNIHARA, the main city on the valley floor.", [
            (None, ESTATE), (MAIN.rect(2, 2, 9, 7), INNER), (MAIN.rect(4, 3, 7, 6), CENTRE), (MAIN.rect(5, 5, 6, 5), GREEN)], 1250.0),
        EAST.plan("HIGASHIDAI, on its bench in the east hills.", [(None, ESTATE), (EAST.rect(2, 1, 4, 3), INNER)], 900.0),
        NORTH.plan("MIDORIGAOKA, estates in the north-west hollow.", [(None, ESTATE), (NORTH.rect(2, 1, 3, 2), INNER)], 700.0),
    ]
    for p in plans:
        with open("data/cities/%s.json" % p["id"], "w", encoding="utf-8", newline="\n") as f:
            json.dump(p, f, indent=1)
            f.write("\n")
    roads = [
        road("the Higashidai road", link((MAIN, "e"), (EAST, "w"), (2900, -500), (4600, -900))),
        road("the Midorigaoka road", link((MAIN, "n"), (NORTH, "e"), (-400, -2600), (-1100, -5600), (-2000, -7000), (-4100, -7200))),
        road("the south road", leave((MAIN, "s"), (-900, 3900), (-1450, 5000), (-1500, 6400), (-700, 8600), (-200, 11500), (250, 14000), (-100, 16500))),
    ]
    roads += [
        road("the Sawano road", leave((MAIN, "w"), (-1700, 1650), (-2250, 2150), (-2500, 3300), (-3300, 4100), (-5200, 4700), (-6900, 5350))),
        dict(road("the Okubo road", [[-150, 11900], [1500, 12600], [3400, 12300], [5000, 11000], [6100, 9600], [7000, 8450]]), w=7.0),
    ]
    river = {"type": "river", "name": "the Kuni-gawa", "pts": curve([[-900, -14200], [-1700, -11500], [-700, -8400], [-1500, -5200], [-1750, -1800], [-1950, 1400],
                                                                     [-1900, 4400], [-2300, 7200], [-1200, 10600], [-900, 14000], [-700, 17500]], 400), "hw": 24.0, "depth": 5.0, "bank": 130.0}
    zone = {
        "id": "kunihara", "name": "KUNIHARA", "name_ja": "国原",
        "about": "Planned new towns, wide open, among steep grass hills (the Developer 2026-12-12: 'nice wide open cities as per this picture reference ... make sure the entire map isnt too flat, have some verticality', 'note how wide and open they are, very playable'). Written by tools/gen_kunihara.py: edit that and re-run it. KUNIHARA on the valley floor, HIGASHIDAI on a bench in the east hills over it, MIDORIGAOKA in a high hollow north-west; a range along the north edge. World coordinates as every zone: x east, z south, metres.",
        "heights": "res://data/zones/kunihara_h.bin", "map": "res://data/zones/kunihara_map.bin",
        "seed": 8812,
        "chaff_allowed": True, "front_band": False, "army_dressing": False, "no_front": True,
        "road": [0.0, 1.0, 0.0, 1.0, 0.0, 1000000.0], "road_z": [0.0, 0.0], "landmarks_off": ["dam"], "city_ground": "grass", "far_roads": True, "crisp": True, "fell": True,
        "arterial_streets": True,
        "terrain": {"base": 60.0, "roll": 30.0, "rough": 5.0},
        "cover": {"farm": 0.2, "forest": -0.4, "treeline": 900.0, "hill_min": 0.15, "farm_max": 130.0, "city_farm": [500.0, 1300.0], "trees": 0.5,
                  "tree_near": 90.0, "tree_mid": 240.0, "farm_items": 0.12, "ground_detail": 0.5},
        "farms": 14,
        "mountain": {"alt0": 380.0, "alt1": 820.0},
        "features": [
            # the rim: high rolling hills all over, then the basin let into them
            {"type": "hills", "name": "the swells", "rect": [-17500, -17500, 17500, 17500], "h": 330.0, "edge": 600.0, "scale": 4200.0},
            {"type": "hills", "name": "the hills", "rect": [-17500, -17500, 17500, 17500], "h": 170.0, "edge": 600.0, "scale": 1500.0},
            {"type": "range", "name": "the north range", "pts": [[-17500, -14600], [-9000, -13600], [-2500, -14900], [5000, -13500], [11000, -14300], [17500, -13000]],
             "w": 4200.0, "h": 620.0, "rough": 0.55},
            {"type": "valley", "name": "the basin", "pts": curve([[-900, -8300], [-500, -2500], [-200, 3000], [-200, 8500], [0, 17500]], 900), "w": 4600.0, "floor": [128.0, 46.0], "side": 2900.0},
            {"type": "basin", "name": "the east downs", "c": [7200, -1500], "r": 2500.0, "floor": 130.0, "side": 2400.0},
            {"type": "basin", "name": "the south-east downs", "c": [7200, 8200], "r": 2600.0, "floor": 100.0, "side": 2400.0},
            {"type": "basin", "name": "the north-west downs", "c": [-6600, -6600], "r": 2500.0, "floor": 150.0, "side": 2200.0},
            {"type": "basin", "name": "the south-west downs", "c": [-7400, 5600], "r": 2700.0, "floor": 110.0, "side": 2400.0},
            # the downs: no flat floor anywhere
            {"type": "hills", "name": "the downs", "rect": [-12500, -14500, 12500, 17500], "h": 105.0, "edge": 1800.0, "scale": 1700.0},
            {"type": "hills", "name": "the downs' folds", "rect": [-12500, -14500, 12500, 17500], "h": 42.0, "edge": 1800.0, "scale": 620.0},
        ] + [f for hb in HOGBACKS for f in hill(hb)] + knolls([r["pts"] for r in roads], river["pts"]) + [
            # the cities' own ground: eased, not levelled (a few metres of swell left under the streets)
            {"type": "basin", "name": "KUNIHARA's floor", "c": [150, 1500], "r": 1480.0, "floor": 72.0, "side": 560.0},
            {"type": "plateau", "name": "KUNIHARA's floor (its low side)", "c": [150, 1500], "r": 1420.0, "h": 71.0, "edge": 700.0, "wobble": 120.0},
            {"type": "basin", "name": "HIGASHIDAI's bench", "c": [7300, -900], "r": 960.0, "floor": 232.0, "side": 900.0},
            {"type": "plateau", "name": "HIGASHIDAI's bench (its edge)", "c": [7300, -900], "r": 920.0, "h": 232.0, "edge": 720.0, "wobble": 150.0},
            {"type": "basin", "name": "MIDORIGAOKA's hollow", "c": [-6300, -7000], "r": 900.0, "floor": 182.0, "side": 900.0},
            {"type": "plateau", "name": "MIDORIGAOKA's hollow (its low side)", "c": [-6300, -7000], "r": 860.0, "h": 180.0, "edge": 700.0, "wobble": 120.0},
            {"type": "town", "id": "sawano", "name": "SAWANO", "name_ja": "沢野", "c": [-7250, 5450], "r": 360.0, "style": "village", "houses": 52},
            {"type": "town", "id": "okubo", "name": "OKUBO", "name_ja": "大久保", "c": [7200, 8150], "r": 340.0, "style": "village", "houses": 46},
            {"type": "pad", "id": "pad", "c": [PAD[0], PAD[1]], "r": 60.0, "yaw": 0.0},
            {"type": "farp", "id": "farp", "c": [FARP[0], FARP[1]], "r": 110.0, "start": True, "yaw": 0.0},
            MAIN.feature("KUNIHARA", "国原"), EAST.feature("HIGASHIDAI", "東台"), NORTH.feature("MIDORIGAOKA", "緑ヶ丘"),
        ] + roads + [river],
        "expressways": [{"name": "through KUNIHARA", "pts": [MAIN.world((MAIN.xs[7], -1900.0)), MAIN.world((MAIN.xs[7], 1900.0))], "y": [97.0, 98.0], "w": 22.0}],
        "waypoints": {
            "pad": {"x": PAD[0], "z": PAD[1], "yaw": 0.0, "ground": True, "note": "the forward pad, 13 km south of KUNIHARA (the default start)"},
            "start_1": {"x": PAD[0], "z": PAD[1], "role": "start", "yaw": 0.0, "ground": True, "note": "the forward pad in the lower valley"},
            "overwatch_west": {"x": -2980.0, "z": 900.0, "role": "overwatch", "yaw": 270.0, "note": "the west shoulder, over KUNIHARA"},
            "overwatch_bench": {"x": 6100.0, "z": -300.0, "role": "overwatch", "yaw": 110.0, "note": "the bench's edge under HIGASHIDAI"},
            "extract_1": {"x": 1500.0, "z": 15200.0, "role": "extract", "note": "back out south"},
        },
    }
    with open("data/zones/kunihara.json", "w", encoding="utf-8", newline="\n") as f:
        json.dump(zone, f, indent=1, ensure_ascii=False)
        f.write("\n")
    with open("data/sorties/zones/kunihara.json", "w", encoding="utf-8", newline="\n") as f:
        json.dump(roles(roads), f, indent=1, ensure_ascii=False)
        f.write("\n")
    print("kunihara: " + ", ".join("%s %d blocks %d roads" % (c.id, len(c.cells), len(p["edges"])) for c, p in zip((MAIN, EAST, NORTH), plans)))


if __name__ == "__main__":
    main()
