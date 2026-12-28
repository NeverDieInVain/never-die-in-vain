"""THE CITY PLANNER's lab plan (data/cities/lab_01.json), generated: the downtown grid (the Developer 2026-11-19: "youve done a
good downtown area, now surround it with lesser buildings, then maybe suburb type areas? then an industrial type area / factory
district that can be bolted on on the outskirts").

  downtown   x -260..260, z -195..195 (as built in steps 1-4: its odd node, its curved street, its dead-end lane)
  the ring   one ring of blocks round it to x +-400, z -325..325 (zone "outer": lesser buildings), a tree-lined ring road
  suburbs    west (x -660..-400) and north (z 325..490, over the hill's shoulder): blocks of houses, lanes bent and their
             corners pushed about, some lanes left out (bigger, odder blocks)
             (the Developer 2026-11-19: "make the suburbs and outer districts looser, less structured, more open space")
  works      south-east (x 143..690, z -325..-715): big plots on wide works roads (zone "industrial"), bolted onto the ring
             road; the map's arterial comes in at the avenue's foot on the ring road (0, -325)

Run: python tools/gen_city_lab_plan.py   (then the plan picture: tools/city_plan_png.gd)
"""
import json
import random

R = random.Random(11)

KINDS = {
    "avenue": {"w": 24, "walk": 6, "r": 12, "trees": True},
    "ring": {"w": 16, "walk": 4.5, "r": 10, "trees": True},
    "street": {"w": 10, "walk": 3.5, "r": 6},
    "lane": {"w": 5, "walk": 1.5, "r": 3},
    "works": {"w": 11, "walk": 1.5, "r": 10},
}

# (fixed coordinate, from, to, kind): H runs along x at z, V along z at x. First one listed wins a shared stretch.
H = [
    (-325, -400, 400, "ring"), (325, -400, 400, "ring"),
    (65, -400, 400, "avenue"),
    (-195, -400, 400, "street"), (-65, -400, 400, "street"), (195, -400, 400, "street"),
    # west suburb
    (-325, -660, -400, "street"), (325, -660, -400, "street"), (65, -660, -400, "street"),
] + [(z, -660, -400, "lane") for z in (-260, -195, -130, -65, 0, 130, 195, 260)] + [
    # north suburb
    (490, -660, 400, "street"), (380, -660, 400, "lane"), (435, -660, 400, "lane"),
    # works
    (-325, 400, 690, "works"), (-455, 143, 690, "works"), (-585, 143, 690, "works"), (-715, 143, 690, "works"),
]
V = [
    (-400, -325, 325, "ring"), (400, -325, 325, "ring"),
    (0, -325, 325, "avenue"),
    (-260, -325, 325, "street"), (-143, -325, 325, "street"), (143, -325, 325, "street"), (260, -325, 325, "street"),
    (-201.5, -65, 6.5, "lane"),  # (downtown's dead-end lane)
    # west suburb
    (-660, -325, 490, "street"), (-530, -325, 490, "lane"),
    # north suburb
    (0, 325, 490, "street"), (400, 325, 490, "street"),
] + [(x, 325, 490, "lane") for x in (-400, -260, -143, 143, 260)] + [
    # works: plots of different sizes (some roads stop short: the big plots between)
    (143, -715, -325, "works"), (260, -455, -325, "works"), (260, -715, -585, "works"), (400, -715, -325, "works"),
    (560, -585, -325, "works"), (690, -715, -325, "works"),
]

DISTRICTS = [
    {"zone": "suburb", "poly": [[-700, -360], [-400, -360], [-400, 325], [420, 325], [420, 530], [-700, 530]]},
    {"zone": "industrial", "poly": [[130, -330], [710, -330], [710, -730], [130, -730]]},
]


def key(x, z):
    return (round(x, 1), round(z, 1))


def main():
    pts = {}  # key -> [x, z]
    order = []

    def node(x, z):
        k = key(x, z)
        if k not in pts:
            pts[k] = [float(x), float(z)]
            order.append(k)
        return k

    runs = []  # (sorted keys along the run, kind)
    for z, x0, x1, kind in H:
        xs = {x0, x1}
        for x, z0, z1, _ in V:
            if x0 <= x <= x1 and z0 <= z <= z1:
                xs.add(x)
        runs.append(([node(x, z) for x in sorted(xs)], kind))
    for x, z0, z1, kind in V:
        zs = {z0, z1}
        for z, x0, x1, _ in H:
            if z0 <= z <= z1 and x0 <= x <= x1:
                zs.add(z)
        runs.append(([node(x, z) for z in sorted(zs)], kind))
    seen = set()
    raw = []
    for ks, kind in runs:
        for a, b in zip(ks, ks[1:]):
            pair = frozenset((a, b))
            if pair in seen:
                continue
            seen.add(pair)
            raw.append([a, b, kind])

    # downtown's own: the bent avenue corner, the curved street
    pts[key(143, 65)] = [156.0, 80.6]
    # (the curved street: a smooth Catmull-Rom through its old bend points, sampled every ~8 m: no corners in it)
    def smooth(ctrl, step=8.0):
        c = [ctrl[0]] + ctrl + [ctrl[-1]]
        out = []
        for i in range(1, len(c) - 2):
            p0, p1, p2, p3 = c[i - 1], c[i], c[i + 1], c[i + 2]
            seg = ((p2[0] - p1[0]) ** 2 + (p2[1] - p1[1]) ** 2) ** 0.5
            m = max(1, int(seg / step))
            for j in range(m):
                t = j / m
                if i == 1 and j == 0:
                    continue
                out.append([round(0.5 * (2 * p1[q] + (-p0[q] + p2[q]) * t + (2 * p0[q] - 5 * p1[q] + 4 * p2[q] - p3[q]) * t * t
                                         + (-p0[q] + 3 * p1[q] - 3 * p2[q] + p3[q]) * t ** 3), 1) for q in (0, 1)])
        return out
    curved = {frozenset((key(143, 195), key(260, 195))): smooth([[143.0, 195.0], [182.0, 218.4], [223.6, 221.0], [260.0, 195.0]])}

    # suburbs: each road run either dead straight or one smooth curve (a bow, or an S on the long ones) along its whole length,
    # its junctions sitting on it (the Developer 2026-11-19: "roads dont have such sharp angles ... they be either straight or
    # curved"; the old jittered corners and mid-lane kinks went). An H run's curve moves its nodes in z only, a V run's in x
    # only, so the two never fight; its ends (sin 0) stay put, so the ring road's nodes never move.
    def suburb(k):
        x, z = k
        return x < -401 or z > 326

    import math
    curve = {}  # frozenset pair -> (run axis "H"/"V", fixed, f(along) -> offset)
    for ks, kind in runs:
        if len(ks) < 2 or not all(suburb(k) for k in ks[1:-1]) or not any(suburb(k) for k in ks):
            continue
        horiz = ks[0][1] == ks[-1][1]
        a0 = ks[0][0] if horiz else ks[0][1]
        a1 = ks[-1][0] if horiz else ks[-1][1]
        ln = abs(a1 - a0)
        roll = R.random()
        if roll < 0.35:
            continue  # (straight)
        if roll < 0.75 or ln < 250:
            amp = min(20.0, ln * R.uniform(0.03, 0.065)) * R.choice((-1, 1))
            waves = 1
        else:
            amp = min(14.0, ln * R.uniform(0.02, 0.035)) * R.choice((-1, 1))
            waves = 2
        f = (lambda a, a0=a0, ln=ln, amp=amp, waves=waves: amp * math.sin(math.pi * waves * (a - a0) / ln))
        for k in ks[1:-1]:
            if horiz:
                pts[k][1] = k[1] + f(k[0])
            else:
                pts[k][0] = k[0] + f(k[1])
        for a, b in zip(ks, ks[1:]):
            curve.setdefault(frozenset((a, b)), ("H" if horiz else "V", f))

    # a quarter of the suburbs' own lanes left out (never a street: the suburb stays joined up)
    # (only where both its ends stay junctions of three or more: a sharp two-road bend's strips would overlap)
    deg = {}
    for e in raw:
        for k in e[:2]:
            deg[k] = deg.get(k, 0) + 1
    keep = []
    for e in raw:
        if e[2] == "lane" and suburb(e[0]) and suburb(e[1]) and deg[e[0]] >= 4 and deg[e[1]] >= 4 and R.random() < 0.3:
            deg[e[0]] -= 1
            deg[e[1]] -= 1
            continue
        keep.append(e)
    raw = keep
    used = {k for e in raw for k in e[:2]}
    order = [k for k in order if k in used]

    ids = {k: "n%d" % i for i, k in enumerate(order)}
    edges = []
    for a, b, kind in raw:
        e = [ids[a], ids[b], kind]
        pair = frozenset((a, b))
        if pair in curved:
            e.append(curved[pair])
        elif pair in curve:
            axis, f = curve[pair]
            pa, pb = pts[a], pts[b]
            oa, ob = (a[0], b[0]) if axis == "H" else (a[1], b[1])  # (the run's own, unmoved, along-coordinates)
            n = max(1, int(abs(ob - oa) / 8.0))
            via = []
            for i in range(1, n):
                u = i / n
                o = oa + (ob - oa) * u
                if axis == "H":
                    via.append([round(pa[0] + (pb[0] - pa[0]) * u, 1), round(a[1] + f(o), 1)])
                else:
                    via.append([round(a[0] + f(o), 1), round(pa[1] + (pb[1] - pa[1]) * u, 1)])
            if via:
                e.append(via)
        edges.append(e)

    d = {
        "_doc": "GENERATED by tools/gen_city_lab_plan.py (edit that, not this). THE CITY PLANNER's lab city (scripts/city_plan.gd): world metres [x, z]. kinds: carriageway w, pavement walk each side, kerb corner radius r, trees: zelkovas down its pavements. edges: [from, to, kind, optional [[x, z] bend points]]. Zones: by distance from centre core (towers) < core_r < mid (manshon slabs, offices) < mid_r < outer (lesser buildings: walk-ups, shops, small offices), unless a block's centre lies in a district (suburb: houses and gardens; industrial: works sheds, stacks, tanks, containers). Real scale: a TSF is ~18 m.",
        "id": "lab_01",
        "seed": 7,
        "centre": [0, 65],
        "core_r": 130,
        "mid_r": 300,
        "kinds": KINDS,
        "districts": DISTRICTS,
        "nodes": {ids[k]: [round(pts[k][0], 1), round(pts[k][1], 1)] for k in order},
        "edges": edges,
    }
    with open("data/cities/lab_01.json", "w", encoding="utf-8", newline="\n") as f:
        json.dump(d, f, indent=1)
        f.write("\n")
    print("lab_01: %d nodes, %d edges" % (len(order), len(edges)))


main()
