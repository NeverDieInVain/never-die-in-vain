#!/usr/bin/env python3
"""TERRAIN v2: the relief overhaul (graphics overhaul phase 4, docs/terrain_versions.md).

Run through tools/gen_relief.gd (Godot reads / writes the zstd bins; this does the work):
  godot --headless --path . -s tools/gen_relief.gd -- --zone=kitayama --zone=coast [--preview=DIR]
Directly (after gen_relief.gd has dumped the v1 raws into TMP):
  python tools/relief_v2.py --zone kitayama --root . --tmp TMP [--preview DIR]

Version 1 (data/zones/<id>_h.bin, _map.bin, <id>.json) is only read. Version 2 is v1 plus:
  * hills on the valley floors and the plains: satoyama knolls and spur ridges (20-70 m) with open
    paddy plains left between them;
  * ridges and gullies cut into the mountainsides (more the higher the ground stands over its floor);
  * an erosion pass (stream-power incision, Braun & Willett's implicit scheme, on a half-resolution
    grid): dendritic gullies and side valleys draining into the protected rivers and floors;
  * streams in the deepest new gullies (the zone map's water), exported as polylines;
  * a battle-broken band along each front (low hummocky ground, no big hills: the later
    no-man's-land paint goes on it) and along the story missions' trench lines;
  * the zone map redone on the new ground: farmland only where it's gentle enough to terrace,
    woods on the new hill crowns, the settled ground (villages, the airfield) unchanged.
Everything the game builds on stays put: villages and towns, the airfield, FARPs, posts and pads,
every road (the main road, the builder's roads, REFUGEE's convoy routes, the story trucks'
routes), rivers and their banks, the beaches and dunes, and every ground point the missions and
sorties name: the relief fades to nothing round them (v1's ground exactly in their core).
The overlay data/zones/<id>_v2.json gets "heights", "map", "rivers" (every river and stream as
a polyline, source first: Phase 3's bridges and the like) and keeps its "relief" parameters.
Deterministic (seeded from the zone's "seed"); the bins are committed.
"""
import argparse
import glob
import json
import math
import os
import sys

import numpy as np
from scipy import ndimage

N = 1025
SIZE = 32000.0
HALF = 16000.0
CELL = SIZE / (N - 1)

DEFAULTS = {
    "seed_add": 7000,
    "hills": 62.0,          # m: the floor hills' height at full strength
    "hills_open": 0.0,      # -1..1: the threshold of the "open plain" noise (higher = fewer hills)
    "mount": 0.26,          # the mountainside ridges and gullies: this share of the height over the floor...
    "mount_max": 120.0,     # ...up to this many m
    "erode_k": 0.025,      # stream-power K (per iteration, half-resolution grid)
    "erode_iters": 24,
    "erode_max": 90.0,      # m: the deepest the erosion may cut
    "stream_km2": 2.2,      # a new stream where this many km2 drain through a gully
    "stream_depth": 2.2,    # m: its bed under the ground
    "front_band": [380.0, 950.0],    # m from the main front: full broken ground, back to full relief
    "front2_band": [220.0, 620.0],   # the same for a zone's other lines (front_* points, story trench lines)
    "broken": 4.0,          # m: the front band's hummocks
    "beyond": 0.45,         # the relief's share beyond the front (the BETA's side)...
    "beyond_ease": 1500.0,  # ...reached this many m past the front band
    "sea_fade": [4.0, 28.0],  # m over the sea: no relief at the first, full at the second
    # m from each kind of protected ground: v1's ground exactly inside the first, the full relief
    # from the second (settled ground, roads, rivers and streams, the missions' ground points)
    "protect": {"settle": [90.0, 360.0], "road": [40.0, 180.0], "water": [50.0, 200.0], "point": [50.0, 240.0]},
}


# --- noise ---------------------------------------------------------------------------

class Perlin:
    def __init__(self, seed):
        rng = np.random.default_rng(seed)
        p = rng.permutation(256)
        self.perm = np.concatenate([p, p]).astype(np.int64)
        a = rng.random(256) * 2.0 * math.pi
        self.gx = np.cos(a)
        self.gz = np.sin(a)

    def __call__(self, x, z):
        xi = np.floor(x).astype(np.int64)
        zi = np.floor(z).astype(np.int64)
        xf = x - xi
        zf = z - zi
        xi &= 255
        zi &= 255
        P = self.perm

        def g(ix, iz, dx, dz):
            h = P[P[ix] + iz] & 255
            return self.gx[h] * dx + self.gz[h] * dz

        u = xf * xf * xf * (xf * (xf * 6 - 15) + 10)
        v = zf * zf * zf * (zf * (zf * 6 - 15) + 10)
        n00 = g(xi, zi, xf, zf)
        n10 = g(xi + 1, zi, xf - 1, zf)
        n01 = g(xi, zi + 1, xf, zf - 1)
        n11 = g(xi + 1, zi + 1, xf - 1, zf - 1)
        a = n00 + u * (n10 - n00)
        b = n01 + u * (n11 - n01)
        return (a + v * (b - a)) * 1.414


def fbm(seed, x, z, oct=3, lac=2.03, gain=0.5):
    tot = np.zeros_like(x)
    amp = 1.0
    norm = 0.0
    for o in range(oct):
        tot += amp * Perlin(seed + 31 * o)(x * lac ** o + 17.1 * o, z * lac ** o - 9.7 * o)
        norm += amp
        amp *= gain
    return tot / norm


def smoothstep(a, b, x):
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


# --- distance fields -----------------------------------------------------------------

xs = -HALF + np.arange(N) * CELL
X, Z = np.meshgrid(xs, xs)  # [j, i]: x east, z south


def _win(cx, cz, reach):
    i0 = max(int((cx - reach + HALF) / CELL), 0)
    i1 = min(int((cx + reach + HALF) / CELL) + 2, N)
    j0 = max(int((cz - reach + HALF) / CELL), 0)
    j1 = min(int((cz + reach + HALF) / CELL) + 2, N)
    return j0, j1, i0, i1


class Dist:
    """Metres to the nearest of a set of shapes (discs, rects, polylines), out to `reach`."""

    def __init__(self, reach):
        self.d = np.full((N, N), np.inf)
        self.reach = reach

    def disc(self, c, r=0.0):
        cx, cz = float(c[0]), float(c[1])
        j0, j1, i0, i1 = _win(cx, cz, r + self.reach)
        if j0 >= j1 or i0 >= i1:
            return
        d = np.hypot(X[j0:j1, i0:i1] - cx, Z[j0:j1, i0:i1] - cz) - r
        np.minimum(self.d[j0:j1, i0:i1], np.maximum(d, 0.0), out=self.d[j0:j1, i0:i1])

    def rect(self, r):
        x0, z0, x1, z1 = min(r[0], r[2]), min(r[1], r[3]), max(r[0], r[2]), max(r[1], r[3])
        j0, j1, i0, i1 = _win((x0 + x1) / 2, (z0 + z1) / 2, max(x1 - x0, z1 - z0) / 2 + self.reach)
        if j0 >= j1 or i0 >= i1:
            return
        xx = X[j0:j1, i0:i1]
        zz = Z[j0:j1, i0:i1]
        dx = np.maximum(np.maximum(x0 - xx, xx - x1), 0.0)
        dz = np.maximum(np.maximum(z0 - zz, zz - z1), 0.0)
        np.minimum(self.d[j0:j1, i0:i1], np.hypot(dx, dz), out=self.d[j0:j1, i0:i1])

    def line(self, pts, w=0.0):
        for a, b in zip(pts[:-1], pts[1:]):
            ax, az, bx, bz = float(a[0]), float(a[1]), float(b[0]), float(b[1])
            j0 = max(int((min(az, bz) - self.reach - w + HALF) / CELL), 0)
            j1 = min(int((max(az, bz) + self.reach + w + HALF) / CELL) + 2, N)
            i0 = max(int((min(ax, bx) - self.reach - w + HALF) / CELL), 0)
            i1 = min(int((max(ax, bx) + self.reach + w + HALF) / CELL) + 2, N)
            if j0 >= j1 or i0 >= i1:
                continue
            xx = X[j0:j1, i0:i1] - ax
            zz = Z[j0:j1, i0:i1] - az
            ex, ez = bx - ax, bz - az
            L2 = max(ex * ex + ez * ez, 1e-6)
            t = np.clip((xx * ex + zz * ez) / L2, 0.0, 1.0)
            d = np.hypot(xx - t * ex, zz - t * ez) - w
            np.minimum(self.d[j0:j1, i0:i1], np.maximum(d, 0.0), out=self.d[j0:j1, i0:i1])


def pairs(v):
    """Every [x, z] number pair anywhere in a JSON value."""
    out = []
    if isinstance(v, list):
        if len(v) == 2 and all(isinstance(q, (int, float)) and not isinstance(q, bool) for q in v):
            out.append((float(v[0]), float(v[1])))
        else:
            for q in v:
                out += pairs(q)
    elif isinstance(v, dict):
        if isinstance(v.get("x"), (int, float)) and isinstance(v.get("z"), (int, float)):
            out.append((float(v["x"]), float(v["z"])))
        for k, q in v.items():
            if not str(k).startswith("_"):
                out += pairs(q)
    return out


def polylines(v):
    """Every list of 2+ [x, z] pairs (a route) anywhere in a JSON value."""
    out = []
    if isinstance(v, list):
        if len(v) >= 2 and all(isinstance(q, list) and len(q) == 2 and all(isinstance(r, (int, float)) for r in q) for q in v):
            out.append([(float(q[0]), float(q[1])) for q in v])
        else:
            for q in v:
                out += polylines(q)
    elif isinstance(v, dict):
        for k, q in v.items():
            if not str(k).startswith("_"):
                out += polylines(q)
    return out


# --- erosion ---------------------------------------------------------------------------

OFFS = [(-1, -1), (-1, 0), (-1, 1), (0, -1), (0, 1), (1, -1), (1, 0), (1, 1)]


def receivers(H, cell, fixed):
    n0, n1 = H.shape
    P = np.pad(H, 1, constant_values=np.inf)
    idx = np.arange(n0 * n1).reshape(n0, n1)
    Pi = np.pad(idx, 1, constant_values=-1)
    best = np.zeros_like(H)
    rec = idx.copy()
    dist = np.full(H.shape, cell)
    for dj, di in OFFS:
        nb = P[1 + dj:1 + dj + n0, 1 + di:1 + di + n1]
        d = cell * math.hypot(dj, di)
        s = (H - nb) / d
        better = s > best
        best = np.where(better, s, best)
        rec = np.where(better, Pi[1 + dj:1 + dj + n0, 1 + di:1 + di + n1], rec)
        dist = np.where(better, d, dist)
    rec[fixed] = idx[fixed]
    return rec.ravel(), dist.ravel()


def fill_pits(H, outlet):
    """Priority-flood (Barnes et al.): every hollow filled to its spill height plus a hair, so water
    routed over the result always reaches an outlet (the map's edge, the sea)."""
    import heapq
    n0, n1 = H.shape
    hl = H.ravel().tolist()
    out = list(hl)
    closed = bytearray(n0 * n1)
    seeds = np.zeros(H.shape, dtype=bool)
    seeds[0, :] = seeds[-1, :] = seeds[:, 0] = seeds[:, -1] = True
    seeds |= outlet
    heap = []
    for k in np.nonzero(seeds.ravel())[0].tolist():
        closed[k] = 1
        heap.append((hl[k], k))
    heapq.heapify(heap)
    pop = heapq.heappop
    push = heapq.heappush
    while heap:
        hv, k = pop(heap)
        j, i = divmod(k, n1)
        for dj in (-1, 0, 1):
            jj = j + dj
            if jj < 0 or jj >= n0:
                continue
            for di in (-1, 0, 1):
                ii = i + di
                if ii < 0 or ii >= n1:
                    continue
                q = jj * n1 + ii
                if closed[q]:
                    continue
                closed[q] = 1
                v = hl[q]
                if v <= hv:
                    v = hv + 1e-3
                out[q] = v
                push(heap, (v, q))
    return np.array(out).reshape(H.shape)


def drainage(H, rec, cell):
    """Drainage area (m2) through every cell."""
    order = np.argsort(H.ravel(), kind="stable")[::-1].tolist()
    area = [cell * cell] * H.size
    rl = rec.tolist()
    for k in order:
        r = rl[k]
        if r != k:
            area[r] += area[k]
    return np.array(area)


def fastscape(H, fixed, cell, K, iters, m=0.5):
    h = H.astype(np.float64).copy()
    for it in range(iters):
        rec, dist = receivers(h, cell, fixed)
        area = drainage(h, rec, cell)
        f = (K * np.power(area, m) / dist).tolist()
        order = np.argsort(h.ravel(), kind="stable").tolist()
        hl = h.ravel().tolist()
        rl = rec.tolist()
        for k in order:
            r = rl[k]
            if r != k:
                hl[k] = (hl[k] + f[k] * hl[r]) / (1.0 + f[k])
        h = np.array(hl).reshape(H.shape)
    return h


# --- the zone ----------------------------------------------------------------------------

def load_json(p):
    with open(p, encoding="utf-8") as f:
        return json.load(f)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--zone", required=True)
    ap.add_argument("--root", default=".")
    ap.add_argument("--tmp", required=True)
    ap.add_argument("--preview", default="")
    a = ap.parse_args()
    root = a.root
    zid = a.zone
    zpath = os.path.join(root, "data", "zones", zid + ".json")
    zd = load_json(zpath)
    opath = os.path.join(root, "data", "zones", zid + "_v2.json")
    overlay = load_json(opath) if os.path.exists(opath) else {}
    prm = dict(DEFAULTS)
    prm.update(overlay.get("relief", {}))
    seed = int(zd.get("seed", 1)) + int(prm["seed_add"])

    h1 = np.fromfile(os.path.join(a.tmp, zid + "_v1_h.raw"), dtype="<f4").reshape(N, N).astype(np.float64)
    m1 = np.fromfile(os.path.join(a.tmp, zid + "_v1_map.raw"), dtype=np.uint8).reshape(N, N, 4)
    R1, G1, B1, A1 = [m1[:, :, c].astype(np.float64) / 255.0 for c in range(4)]
    sea = float(zd["sea"].get("level", 0.0)) if isinstance(zd.get("sea"), dict) else None

    # Waypoints: the zone's own over the builder's exported ones.
    wps = {}
    pp = os.path.join(root, "data", "zones", zid + "_points.json")
    if os.path.exists(pp):
        wps.update(load_json(pp).get("waypoints", {}))
    wps.update(zd.get("waypoints", {}))
    table_p = os.path.join(root, "data", "sorties", "zones", zid + ".json")
    table = load_json(table_p) if os.path.exists(table_p) else {}
    missions = []
    for mp in sorted(glob.glob(os.path.join(root, "data", "missions", "*.json"))):
        try:
            md = load_json(mp)
        except ValueError:
            continue
        if md.get("zone") == zid and not md.get("sortie"):
            missions.append(md)

    # --- what stays put --------------------------------------------------------------
    settle = Dist(500.0)  # villages, towns, the airfield, FARPs, posts, pads, clearings
    for v in zd.get("villages", []):
        settle.disc((v["x"], v["z"]), float(v.get("r", 200.0)))
    if isinstance(zd.get("base"), dict):
        settle.rect(zd["base"]["flat"])
        settle.rect(zd["base"].get("apron", zd["base"]["flat"]))
    for f in zd.get("features", []):
        t = f.get("type")
        if t in ("town", "farp", "post", "pad", "flatten"):
            settle.disc(f["c"], float(f.get("r", {"town": 300, "farp": 110, "post": 55, "pad": 50}.get(t, 100))))
    for n, w in wps.items():
        if w.get("role") == "town":
            settle.disc((w["x"], w["z"]), float(w.get("r", 200.0)))
    for tv in (table.get("evac") or {}).values():
        if isinstance(tv, dict) and "c" in tv:
            settle.disc(tv["c"], float(tv.get("r", 300.0)))
    for md in missions:
        for cl in md.get("clearings", []) or []:
            if isinstance(cl, list):
                settle.rect(cl[:4])
            elif isinstance(cl, dict):
                st = cl.get("stretch", [1, 1])
                settle.disc(cl["c"], float(cl.get("r", 150.0)) * 1.3 * max(st))
        pts = (md.get("story") or {}).get("points", {})
        if isinstance(pts, dict) and isinstance(pts.get("depot"), list):
            settle.disc(pts["depot"], 260.0)

    roads = Dist(300.0)
    rk = zd.get("road")
    if rk:
        z0, z1 = zd.get("road_z", [-HALF, HALF])
        zz = np.arange(max(z0, -HALF), min(z1, HALF) + 1, 40.0)
        rx = rk[0] * np.sin(zz / rk[1]) + rk[2] * np.sin(zz / rk[3] + rk[4]) + rk[5]
        roads.line(list(zip(rx.tolist(), zz.tolist())))
    for f in zd.get("features", []):
        if f.get("type") == "road":
            roads.line(f["pts"], float(f.get("w", 8.0)))
    for tv in (table.get("evac") or {}).values():
        if isinstance(tv, dict):
            for r in (tv.get("routes") or {}).values():
                roads.line(r)
    for md in missions:
        for al in md.get("allies", []) or []:
            if isinstance(al.get("route"), list):
                for pl in polylines(al["route"]):
                    roads.line(pl)

    points = Dist(400.0)
    GROUND_ROLES = ("start", "resupply", "extract", "help", "overwatch", "town")
    for n, w in wps.items():
        if w.get("role") in GROUND_ROLES or w.get("ground") or n in ("pad", "base", "runway_n"):
            points.disc((w["x"], w["z"]), 0.0)
    for v in (table.get("start") or {}).values():
        if isinstance(v, dict) and "x" in v:
            points.disc((v["x"], v["z"]))
    for tv in (table.get("evac") or {}).values():
        if isinstance(tv, dict):
            for k in ("muster", "lot", "exit", "hold", "arrive"):
                for p in pairs(tv.get(k)):
                    points.disc(p)
            for p in pairs(tv.get("districts")):
                points.disc(p, 80.0)
            for p in pairs(tv.get("army")):
                points.disc(p)
    if isinstance(table.get("battery"), dict):
        for p in pairs(table["battery"]):
            points.disc(p, 60.0)
    for md in missions:
        st = md.get("start")
        if isinstance(st, dict) and "x" in st:
            points.disc((st["x"], st["z"]))
        for al in md.get("allies", []) or []:
            if isinstance(al.get("at"), list):
                points.disc(al["at"], 60.0)
        dfn = md.get("defences") or {}
        for ps in dfn.get("positions", []) or []:
            points.disc(ps["at"], 60.0)
        for p in pairs((md.get("story") or {}).get("points", {})):
            points.disc(p)

    water = ndimage.distance_transform_edt(B1 < 0.25) * CELL

    pr = prm["protect"]
    P = np.maximum.reduce([
        1.0 - smoothstep(pr["settle"][0], pr["settle"][1], settle.d),
        1.0 - smoothstep(pr["road"][0], pr["road"][1], roads.d),
        1.0 - smoothstep(pr["water"][0], pr["water"][1], water),
        1.0 - smoothstep(pr["point"][0], pr["point"][1], points.d),
    ])

    # The fronts: a broken band (no big hills) along the main line and the other lines.
    front = Dist(1200.0)
    fl = (table.get("front") or {}).get("line")
    if fl:
        front.line(fl)
    fpts = sorted([w for n, w in wps.items() if w.get("role") == "front"], key=lambda w: w["x"])
    front2 = Dist(800.0)
    if fpts:
        line = [(w["x"], w["z"]) for w in fpts]
        if not fl:
            front.line(line)  # (a builder zone: its front_* points are the line)
        else:
            front2.line(line)
    for md in missions:
        dfn = md.get("defences") or {}
        for ln in dfn.get("lines", []) or []:
            front2.line(ln["line"])
        for ps in dfn.get("positions", []) or []:
            front2.disc(ps["at"], 40.0)
    fb, fb2 = prm["front_band"], prm["front2_band"]
    F = np.maximum(1.0 - smoothstep(fb[0], fb[1], front.d), 1.0 - smoothstep(fb2[0], fb2[1], front2.d))

    S = smoothstep(prm["sea_fade"][0], prm["sea_fade"][1], h1 - sea) if sea is not None else np.ones_like(h1)

    # --- the relief ------------------------------------------------------------------------
    floor_ref = ndimage.gaussian_filter(ndimage.minimum_filter(h1, size=61, mode="nearest"), 18, mode="nearest")
    elev = np.maximum(h1 - floor_ref, 0.0)
    L = 1.0 - smoothstep(25.0, 170.0, elev)  # 1 on a floor or a plain, 0 up the mountains

    wx = X + 750.0 * fbm(seed + 1, X / 3600.0, Z / 3600.0, 2)
    wz = Z + 750.0 * fbm(seed + 2, X / 3600.0 + 40.0, Z / 3600.0 - 11.0, 2)
    # Floor hills (satoyama): peaked hill masses where a broad noise rises over a threshold (each a
    # few hundred m to a km across, a crest line along the bigger ones), only where the floor has
    # room for them (Pw: the protections reaching further, so a hill never stands cut off by a
    # road); small lone knolls out on the plains; open paddy plains between.
    Pw = np.maximum.reduce([
        1.0 - smoothstep(pr["settle"][0] * 1.3, pr["settle"][1] * 1.4, settle.d),
        1.0 - smoothstep(pr["road"][0] * 1.3, pr["road"][1] * 1.6, roads.d),
        1.0 - smoothstep(pr["water"][0] * 1.3, pr["water"][1] * 1.6, water),
        1.0 - smoothstep(pr["point"][0] * 1.3, pr["point"][1] * 1.3, points.d),
    ])
    body = fbm(seed + 3, wx / 1500.0, wz / 1500.0, 2)
    t0 = 0.05 + prm["hills_open"]
    hb = np.clip((body - t0) / 0.42, 0.0, 1.0)
    hb = hb * hb * (3.0 - 2.0 * hb) ** 0.6  # (rounded foot, a soft peak)
    rid = 1.0 - np.abs(fbm(seed + 4, wx / 650.0, wz / 650.0, 2))
    hill = hb * (0.85 + 0.5 * (rid - 0.6))
    kb = np.clip((fbm(seed + 5, X / 700.0, Z / 700.0, 1) - 0.15) / 0.35, 0.0, 1.0)
    knoll = kb * kb * (3.0 - 2.0 * kb) * 0.55  # (lone knolls out on the plains, nearer the roads)
    amp = prm["hills"] * (0.7 + 0.45 * fbm(seed + 6, X / 2600.0, Z / 2600.0, 2))
    roll = 3.0 * fbm(seed + 7, X / 520.0, Z / 520.0, 2)
    H_low = amp * (hill * (1.0 - Pw) + knoll) + roll
    # Foothills: the smooth ramp between floor and mountainside becomes spurs and the small side
    # valleys between them (ridged noise here; the erosion pass then cuts the valleys down).
    band = smoothstep(6.0, 45.0, elev) * (1.0 - smoothstep(170.0, 380.0, elev))
    spur = (1.0 - np.abs(fbm(seed + 12, wx / 800.0, wz / 800.0, 3))) - 0.6
    H_low = H_low + band * np.minimum(0.5 * elev + 25.0, 90.0) * spur * 2.0
    # Mountainsides: ridgelines and gullies, more the higher the ground stands over its floor.
    a_hi = np.minimum(elev * prm["mount"], prm["mount_max"])
    r2 = 1.0 - np.abs(fbm(seed + 8, wx / 1250.0, wz / 1250.0, 4))
    r2 -= r2.mean()
    H_high = a_hi * r2 * 1.9
    D = L * H_low + (1.0 - L) * H_high
    # Beyond the front the BETA have been grinding the land down for years: the relief there is
    # lower ("beyond" of it, eased in over beyond_ease m past the front band), so the Laser-class
    # sites out there keep most of their fields of fire (the hills are held territory's cover).
    fline = fl or ([(w["x"], w["z"]) for w in fpts] if fpts else None)
    if fline:
        fx = np.array([float(q[0]) for q in fline])
        fz = np.array([float(q[1]) for q in fline])
        o = np.argsort(fx)
        zf = np.interp(X, fx[o], fz[o])
        fdir = (table.get("front") or {}).get("front_dir", [0, -1])
        depth = (zf - Z) if float(fdir[1]) < 0 else (Z - zf)  # m past the line, toward the enemy
        D *= 1.0 - (1.0 - prm["beyond"]) * smoothstep(fb[1], fb[1] + prm["beyond_ease"], depth)
    broken = prm["broken"] * (fbm(seed + 9, X / 170.0, Z / 170.0, 3) + 0.6 * (np.abs(fbm(seed + 10, X / 70.0, Z / 70.0, 1)) - 0.35))
    D = (1.0 - F) * D + F * broken
    keep = (1.0 - P) * S
    hpre = h1 + keep * D

    # --- erosion (half resolution) --------------------------------------------------------
    hs = hpre[::2, ::2]
    fixed = np.zeros(hs.shape, dtype=bool)
    ks = keep[::2, ::2]
    fixed |= ks < 0.08  # the protected ground is the base level gullies drain into
    if sea is not None:
        fixed |= hs < sea + 0.5
    he = fastscape(hs, fixed, CELL * 2.0, prm["erode_k"], int(prm["erode_iters"]))
    # (a touch of creep on the cut alone, so v1's own ridges keep their detail; never deeper than erode_max)
    Eh = np.maximum(ndimage.gaussian_filter(he - hs, 0.7), -float(prm["erode_max"]))
    E = ndimage.zoom(Eh, 2.0, order=1)[:N, :N]
    E = np.pad(E, ((0, N - E.shape[0]), (0, N - E.shape[1])), mode="edge")
    h2 = hpre + keep * E
    print("EROSION cut: p50 %.1f  p90 %.1f  p99 %.1f  max %.1f m" % tuple([-np.percentile(E, q) for q in (50, 10, 1)] + [-E.min()]))
    fm = (L > 0.7) & (keep > 0.5) & (F < 0.3)
    fg = (G1 > 0.5)
    print("FARMLAND v1: %.1f km2, share now over 15 m higher %.0f%%, over 5 m %.0f%%" % (fg.sum() * CELL * CELL / 1e6, 100.0 * ((keep * D)[fg] > 15).mean(), 100.0 * ((keep * D)[fg] > 5).mean()))
    print("FLOOR HILLS: open floor %.1f km2, D p50 %.1f p90 %.1f max %.1f m, share over 15 m %.0f%%" % (
        fm.sum() * CELL * CELL / 1e6, np.percentile(D[fm], 50), np.percentile(D[fm], 90), D[fm].max(), 100.0 * (D[fm] > 15.0).mean()))

    # --- streams in the new gullies ---------------------------------------------------------
    fixed_full = (h2 < sea + 0.5) if sea is not None else np.zeros((N, N), dtype=bool)  # (the routing runs on through the protected ground to the rivers)
    hfill = fill_pits(h2, fixed_full)
    rec, _ = receivers(hfill, CELL, fixed_full)
    area = drainage(hfill, rec, CELL).reshape(N, N)
    stream = (area > prm["stream_km2"] * 1e6) & (keep > 0.45) & (F < 0.6) & (B1 < 0.1)
    # Only streams that reach a river or the sea keep water (painted on down to it, never across a road:
    # no bridges here); the rest stay dry gullies.
    water_end = (B1 > 0.3) | ((h2 < sea + 0.3) if sea is not None else False)
    # (nor through a filled hollow: a straight line over a pond that isn't there)
    wet, rivers = trace_streams(stream, rec, area, water_end, (roads.d < 45.0) | (settle.d < 40.0) | (points.d < 40.0) | (hfill - h2 > 0.8))
    chan = stream & (hfill - h2 < 0.3)
    h2 = np.where(chan, h2 - prm["stream_depth"], h2)
    valleys = trace_gullies(chan, rec, area, wet)
    if sea is not None:
        land = h1 > sea
        h2 = np.where(land, np.maximum(h2, np.minimum(h1, sea + 1.5)), h1)

    # --- the zone map --------------------------------------------------------------------------
    gz, gx = np.gradient(h2, CELL)
    slope = np.hypot(gx, gz)
    dD = h2 - h1
    farm = G1 * (1.0 - smoothstep(0.11, 0.2, slope))
    fnoise = fbm(seed + 11, X / 700.0, Z / 700.0, 3)
    crown = smoothstep(9.0, 26.0, dD) * smoothstep(-0.35, 0.05, fnoise)
    lost = np.clip(G1 - farm, 0.0, 1.0)  # fields too steep now: scrub and wood
    forest = np.maximum.reduce([A1, crown, lost * smoothstep(-0.5, 0.0, fnoise)])
    Bn = np.where(wet, 0.9, 0.0)
    B2 = np.maximum(B1, Bn)
    forest = forest * (1.0 - B2)
    farm = np.where(forest > 0.5, 0.0, farm * (1.0 - smoothstep(0.3, 0.6, forest)))
    farm *= 1.0 - B2
    settled = np.where(R1 > G1 + 0.02, R1, 0.0)
    R2 = np.maximum.reduce([farm, settled, B2])
    # The protected ground keeps v1's map exactly; the rest blends in.
    k = keep
    out = np.zeros((N, N, 4))
    for c, (v1, v2) in enumerate([(R1, R2), (G1, farm), (B1, B2), (A1, forest)]):
        out[:, :, c] = v1 * (1.0 - k) + v2 * k
    out[:, :, 2] = np.maximum(out[:, :, 2], Bn)
    m2 = np.clip(np.round(out * 255.0), 0, 255).astype(np.uint8)
    m2 = np.where(((P >= 0.999) & ~wet)[:, :, None] | (S <= 0.0)[:, :, None], m1, m2)
    h2 = np.where((P >= 0.999) | (S <= 0.0), h1, h2)

    h2.astype("<f4").tofile(os.path.join(a.tmp, zid + "_v2_h.raw"))
    m2.tofile(os.path.join(a.tmp, zid + "_v2_map.raw"))

    # --- the overlay ---------------------------------------------------------------------------
    all_rivers = known_rivers(zd) + rivers
    overlay_out = {
        "_doc": "TERRAIN v2 (docs/terrain_versions.md): laid over %s.json when the terrain version is 2 "
                "(data/terrain_version.json, --terrain=v1|v2). Baked by tools/gen_relief.gd (tools/relief_v2.py) from the "
                "v1 bins and this file's \"relief\" parameters; \"heights\", \"map\" and \"rivers\" are written by it. "
                "rivers: every river and stream as a polyline (source first), kind river / stream / new_stream (a gully "
                "the relief pass cut), hw its water's half-width in m. valleys: the biggest dry gullies the erosion cut "
                "(polylines, head first; no water in them)." % zid,
        "version": 2,
        "heights": "res://data/zones/%s_v2_h.bin" % zid,
        "map": "res://data/zones/%s_v2_map.bin" % zid,
        "relief": overlay.get("relief", {}),
        "rivers": all_rivers,
        "valleys": valleys,
    }
    for k2, v2 in overlay.items():
        if k2 not in overlay_out:
            overlay_out[k2] = v2  # (hand-written v2 keys: waypoint overrides and the like)
    with open(opath, "w", encoding="utf-8", newline="\n") as f:
        f.write(dumps(overlay_out))
        f.write("\n")

    # --- report ----------------------------------------------------------------------------
    diff = h2 - h1
    print("RELIEF %s: dh %.1f..%.1f m, mean |dh| %.1f m, changed cells %.1f%%, protected %.1f%%, front band %.1f%%, "
          "erosion min %.1f m, %d new streams (%d cells)" % (
              zid, diff.min(), diff.max(), np.abs(diff).mean(), 100.0 * (np.abs(diff) > 0.5).mean(), 100.0 * (P > 0.9).mean(),
              100.0 * (F > 0.5).mean(), E.min(), len(rivers), int(stream.sum())))
    # What must not move: the settled ground, the roads' beds, the missions' ground points.
    for tag, msk in (("settled ground", settle.d < 1.0), ("roads (15 m)", roads.d < 15.0), ("ground points (30 m)", points.d < 30.0)):
        if msk.any():
            print("CHECK %s: max |dh| %.2f m over %d cells" % (tag, np.abs(diff[msk]).max(), int(msk.sum())))
    lo_mask = (L > 0.7) & (keep > 0.5) & (F < 0.3)
    if lo_mask.any():
        rough1 = local_relief(h1)
        rough2 = local_relief(h2)
        print("RELIEF %s: floors' local relief (max - min in 500 m) v1 %.1f m -> v2 %.1f m (mean over the open floors)" % (
            zid, rough1[lo_mask].mean(), rough2[lo_mask].mean()))
    for zc in prm.get("sections", []):
        j = int((zc + HALF) / CELL)
        print("SECTION z=%d  v1 / v2 every 250 m from x=-4000:" % zc)
        print("  " + " ".join("%4.0f" % h1[j, int((x + HALF) / CELL)] for x in range(-4000, 4001, 250)))
        print("  " + " ".join("%4.0f" % h2[j, int((x + HALF) / CELL)] for x in range(-4000, 4001, 250)))
    if a.preview:
        preview(a.preview, zid, h1, m1, h2, m2, sea, wps, front, P, F)


def local_relief(h):
    s = 17
    return ndimage.maximum_filter(h, size=s) - ndimage.minimum_filter(h, size=s)


def trace_streams(stream, rec, area, water_end, road):
    """The new streams: each from its source down the receivers to a river or the sea. Returns the
    wet cells (the streams that got there without crossing a road) and their polylines (source
    first, longest first)."""
    n = N * N
    sm = stream.ravel()
    we = water_end.ravel()
    rd = road.ravel()
    up = np.zeros(n, dtype=np.int32)
    src = np.nonzero(sm)[0]
    rr = rec[src]
    ok = (rr != src) & sm[rr]
    np.add.at(up, rr[ok], 1)
    wet = np.zeros(n, dtype=bool)
    lines = []
    for s in sorted(src[up[src] == 0].tolist(), key=lambda q: -area.ravel()[q]):
        k = int(s)
        pts = []
        good = False
        for _ in range(4000):
            pts.append(k)
            if we[k] or wet[k]:
                good = True  # (a river, the sea, or a stream already traced: a confluence)
                break
            if rd[k]:
                break
            r = int(rec[k])
            if r == k:
                break
            k = r
        if not good or len(pts) < 8:
            continue
        wet[np.array(pts[:-1])] = True
        lines.append(pts)
    out = []
    lines.sort(key=len, reverse=True)
    for li, pts in enumerate(lines):
        keep = pts[::4]
        if keep[-1] != pts[-1]:
            keep.append(pts[-1])
        poly = [[round(-HALF + (k % N) * CELL), round(-HALF + (k // N) * CELL)] for k in keep]
        out.append({"name": "stream_%d" % (li + 1), "kind": "new_stream", "hw": 8.0,
                    "km2": round(float(area.ravel()[pts[-2]]) / 1e6, 1), "pts": poly})
    return wet.reshape(N, N), out


def trace_gullies(chan, rec, area, wet, most=40):
    """The dry valleys the erosion cut (no water in them): each channel run from its head down to
    where it leaves the channel mask, longest first (at most `most`)."""
    n = N * N
    sm = chan.ravel() & ~wet.ravel()
    src = np.nonzero(sm)[0]
    up = np.zeros(n, dtype=np.int32)
    rr = rec[src]
    ok = (rr != src) & sm[rr]
    np.add.at(up, rr[ok], 1)
    seen = np.zeros(n, dtype=bool)
    lines = []
    for s in src[up[src] == 0].tolist():
        k = int(s)
        pts = []
        while True:
            pts.append(k)
            if seen[k]:
                break
            seen[k] = True
            r = int(rec[k])
            if r == k or not sm[r]:
                break
            k = r
        if len(pts) >= 12:
            lines.append(pts)
    lines.sort(key=len, reverse=True)
    out = []
    for li, pts in enumerate(lines[:most]):
        keep = pts[::4]
        if keep[-1] != pts[-1]:
            keep.append(pts[-1])
        out.append({"name": "gully_%d" % (li + 1), "kind": "gully", "hw": 0.0,
                    "km2": round(float(area.ravel()[pts[-1]]) / 1e6, 1),
                    "pts": [[round(-HALF + (k % N) * CELL), round(-HALF + (k // N) * CELL)] for k in keep]})
    return out


def known_rivers(zd):
    out = []
    if isinstance(zd.get("river"), dict):  # kitayama: the Kitagawa follows the road (gen_zone.gd)
        rv = zd["river"]
        rk = zd["road"]
        pts = []
        for z in range(int(HALF) - 200, -int(HALF), -250):  # (south to north here; reversed below if the north is the high end)
            rx = rk[0] * math.sin(z / rk[1]) + rk[2] * math.sin(z / rk[3] + rk[4]) + rk[5]
            x = rx + rv["offset"] + rv["swing"] * math.sin(z / rv["period"] + 1.0)
            pts.append([round(x), z])
        vf = zd.get("valley", {})
        if vf.get("floor_north", 0) > vf.get("floor_south", 0):
            pts.reverse()  # (source first: the high end)
        out.append({"name": rv.get("name", "river"), "kind": "river", "hw": float(rv.get("half_width", 20.0)), "pts": pts})
        for t in zd.get("tributaries", []):
            out.append({"name": t.get("name", "stream"), "kind": "stream", "hw": 10.0, "pts": list(reversed(t["pts"]))})
    for f in zd.get("features", []):
        if f.get("type") == "river":
            out.append({"name": f.get("name", "river"), "kind": "river", "hw": float(f.get("hw", 18.0)), "pts": f["pts"]})
        elif f.get("type") == "delta":
            out.append({"name": f.get("name", "delta"), "kind": "delta", "hw": float(f.get("hw", 14.0)), "c": f["c"], "r": f["r"], "dir": f.get("dir", [0, -1])})
    return out


def dumps(o):
    """JSON with one river per line (diff-friendly, not a 5,000-line file)."""
    parts = ["{"]
    keys = list(o.keys())
    for i, k in enumerate(keys):
        tail = "," if i < len(keys) - 1 else ""
        if k in ("rivers", "valleys"):
            parts.append(' %s: [' % json.dumps(k))
            rs = o[k]
            for j, r in enumerate(rs):
                parts.append("  " + json.dumps(r, ensure_ascii=False) + ("," if j < len(rs) - 1 else ""))
            parts.append(" ]" + tail)
        else:
            parts.append(" %s: %s%s" % (json.dumps(k), json.dumps(o[k], ensure_ascii=False), tail))
    parts.append("}")
    return "\n".join(parts)


def hillshade(h, m, sea):
    gz, gx = np.gradient(h, CELL)
    n = np.dstack([-gx, np.ones_like(h), -gz])
    n /= np.linalg.norm(n, axis=2, keepdims=True)
    ld = np.array([-0.5, 0.7, -0.5])
    ld /= np.linalg.norm(ld)
    lit = np.clip((n * ld).sum(axis=2), 0, 1)
    t = np.clip((h - 50.0) / 900.0, 0, 1)[:, :, None]
    c = np.array([0.55, 0.5, 0.42]) * (1 - t) + np.array([0.85, 0.82, 0.78]) * t
    g = (m[:, :, 1] / 255.0)[:, :, None]
    c = c * (1 - g) + np.array([0.62, 0.7, 0.35]) * g
    fo = (m[:, :, 3] / 255.0 * 0.8)[:, :, None]
    c = c * (1 - fo) + np.array([0.12, 0.3, 0.12]) * fo
    w = (m[:, :, 2] / 255.0)[:, :, None]
    c = c * (1 - w) + np.array([0.15, 0.3, 0.6]) * w
    if sea is not None:
        s = (h < sea)[:, :, None]
        c = np.where(s, np.array([0.12, 0.25, 0.5]), c)
    return np.clip(c * (0.35 + 0.8 * lit[:, :, None]), 0, 1)


def preview(d, zid, h1, m1, h2, m2, sea, wps, front, P, F):
    from PIL import Image, ImageDraw
    os.makedirs(d, exist_ok=True)
    for tag, h, m in (("v1", h1, m1), ("v2", h2, m2)):
        img = Image.fromarray((hillshade(h, m, sea) * 255).astype(np.uint8))
        dr = ImageDraw.Draw(img)
        for n, w in wps.items():
            ci = (w["x"] + HALF) / CELL
            cj = (w["z"] + HALF) / CELL
            col = {"start": (40, 255, 40), "laser": (255, 0, 255), "front": (0, 255, 255), "town": (255, 60, 60)}.get(w.get("role"), (255, 255, 0))
            dr.rectangle([ci - 3, cj - 3, ci + 3, cj + 3], outline=col)
        img.save(os.path.join(d, "%s_%s.png" % (zid, tag)))
        img.crop((320, 300, 704, 812)).resize((768, 1024), Image.NEAREST).save(os.path.join(d, "%s_%s_mid.png" % (zid, tag)))
        # a grey low-sun hillshade of the same crop (the relief alone)
        gz, gx = np.gradient(h, CELL)
        lit = np.clip((-gx * -0.7 + 0.35 - gz * -0.6) / np.sqrt(gx * gx + gz * gz + 1.0), 0, 1)
        Image.fromarray((lit * 255).astype(np.uint8)).crop((320, 300, 704, 812)).resize((768, 1024), Image.BILINEAR).save(
            os.path.join(d, "%s_%s_shade.png" % (zid, tag)))
    dd = np.clip((h2 - h1) / 60.0, -1, 1)
    rgb = np.zeros((N, N, 3))
    rgb[:, :, 0] = np.clip(dd, 0, 1)
    rgb[:, :, 2] = np.clip(-dd, 0, 1)
    rgb[:, :, 1] = np.clip(P, 0, 1) * 0.5 + np.clip(F, 0, 1) * 0.3
    Image.fromarray((rgb * 255).astype(np.uint8)).save(os.path.join(d, "%s_diff.png" % zid))
    print("preview: %s" % d)


if __name__ == "__main__":
    main()
