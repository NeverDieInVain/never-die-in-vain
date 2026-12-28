"""THE DRIFT MOUTH (a hive gate's "style": "drift"; the Developer 2026-11-04, BEACHHEAD's gate g02: "the gate is a big
problem currently, i like the design but it needs to be a horizontal access structure rather than vertical i'd say, it
messes AI pilots up"): a drift coming out SIDEWAYS through a cut face in the apron's slope, at ground level, onto a
flat bench. tools/gen_hive.gd's _drift_gate cuts the ground (the bench, the hill over the face, the notch of the bore's
floor); this is everything a heightmap can't hold: the portal, the bore's roof and lining going black into the hill,
and the grey crystalline plates heaved round the mouth (the monument's own folded slabs, hive_kit.py).

  blender -b --factory-startup --python tools/blender/hive_drift.py                       build + export
  blender -b --factory-startup --python tools/blender/hive_drift.py -- preview=DIR crop=F  ...and review renders over
      a baked crop of the ground round the gate (tools/dump_hts_crop.gd), with Kagerous for scale

Out:
  assets/hive/hive_drift.glb   drift_lod0 / drift_lod1, in METRES (not unit size): origin on the floor at the gate
                               point (the mouth: the bench just in front of the face), +z out of the mouth (hive_site.gd
                               turns it to the gate's "out"); the face FACE m behind the origin, the bore BORE m deep
  assets/hive/src/hive_drift.blend
  data/hive_drift_boxes.json   the pieces' hard boxes (lod0's rocks, plates and teeth standing 3 m+ over the floor:
                               the Developer 2026-11-04, "the rocks at the gate have no collision"): per model a list of
                               [cx, cy, cz, hx, hy, hz, yaw] in its frame, yaw about y as a node's rotation.y;
                               scripts/hive_site.gd turns them with the model and hands them to HiveRocks

The numbers match the gate's defaults in _drift_gate (face 40, w 56, bore 110, hill_h 95, rising over 40 m, hill_w 220): keep them together.
FRAME: Godot's (lowpoly_lib: x right, y up, -z north), metres. Colours linear, per vertex, alpha the face's kind for
shaders/hive_monument.gdshader (1 a plate's face, 0.5 an edge, 0 grime).
"""
import json
import math
import os
import random
import struct
import sys

import bpy
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import lowpoly_lib as L  # noqa: E402
from lowpoly_lib import V  # noqa: E402
import hive_kit as K  # noqa: E402  (the plates, palette and texture: its main() only runs as a script)

OUT = K.OUT
FACE = 40.0  # (the cut face, behind the origin)
BORE = 30.0  # (the notch's flat floor runs this far behind the face, under the choke)
LINE = 16.0  # (the lining runs this far in to the CHOKE: the Developer 2026-11-04, "the gate should be closed for
#             gameplay point of view (so pilots can't get in and get stuck)"; hive_site.gd's hard box sits on it)
HILL_H = 95.0
# the bore's cross-section at the face: a lopsided pointed arch, left floor round to right floor (x, y)
S = 1.7  # (the Developer 2026-11-04, from a still of TSFs in a drift: "make it bigger ... three TSF inside with headroom to
#          spare": ~105 m wide, ~63 m high)
ARCH = [(x * S, y * S) for x, y in
        [(-30, 0), (-31.5, 11), (-28, 23), (-19, 32), (-6, 37), (5, 36.5), (17, 31), (26.5, 21), (30.5, 9), (29.5, 0)]]
AC = 12.0 * S  # (the arch's centre height: its sections grow and shrink about it)
HARD_MIN = 3.0  # (a piece's top this high over the floor, or it's walked over: HiveRocks' own HARD_MIN)
BOXES = {"drift": [], "burrow": [], "cavern": []}
# THE DRIFT'S CAVERN (the Developer 2026-11-13: "a pseudo tunnel section that we can enter, still very large and open, with
# cavernous pillars etc, that then leads to the actual tunnel"): the gate's "cavern" block in data/zones/hive_naval.json
# (gen_hive.gd _drift_cavern cuts the ground: its numbers are this mesh's). With it the arch is OPEN: no choke, no plug, the
# lining runs LINE_OPEN m in and the cavern opens behind it.
CAV = next((g.get("cavern") for g in json.load(open(os.path.join(K.ROOT, "data", "zones", "hive_naval.json"), encoding="utf8"))["hive"]["gates"]
            if g["id"] == "g02"), None)
LINE_OPEN = 16.0  # (the portal's own lining; the tunnel's loft goes on from its end)
KIT = bool(CAV.get("kit")) if CAV else False  # (THE TRUNK KIT's cavern: tools/blender/drift_cavern_kit.py builds it, not cavern() here)


def hard(key, lod, fn, m, *a, floor_y=0.0, **kw):
    """fn(m, ...) (a slab, rock or shard), and on lod0 its hard box into BOXES[key]: turned to the piece's long axis
    across the ground, a little in (HiveRocks' slabs: 0.85 across, its foot clamped near the floor)."""
    n0 = len(m.faces)
    fn(m, *a, **kw)
    if lod != 0:
        return
    pts = [p for f in m.faces[n0:] for p in f[0]]
    if not pts or max(p.y for p in pts) < floor_y + HARD_MIN:  # (floor_y: the ground under it, the cavern's far below the mouth's)
        return
    mx = sum(p.x for p in pts) / len(pts)
    mz = sum(p.z for p in pts) / len(pts)
    sxx = sum((p.x - mx) ** 2 for p in pts)
    szz = sum((p.z - mz) ** 2 for p in pts)
    sxz = sum((p.x - mx) * (p.z - mz) for p in pts)
    yaw = -0.5 * math.atan2(2.0 * sxz, sxx - szz)  # (the long axis (cos t, sin t) is the box's x: (cos yaw, -sin yaw))
    cs, sn = math.cos(yaw), math.sin(yaw)
    lx = [p.x * cs - p.z * sn for p in pts]  # (as HiveRocks.collide)
    lz = [p.x * sn + p.z * cs for p in pts]
    y0, y1 = max(min(p.y for p in pts), floor_y - 2.0), max(p.y for p in pts)
    cx, cz = (min(lx) + max(lx)) * 0.5, (min(lz) + max(lz)) * 0.5
    BOXES[key].append([round(v, 2) for v in (cx * cs + cz * sn, (y0 + y1) * 0.5, -cx * sn + cz * cs,
                                             (max(lx) - min(lx)) * 0.5 * 0.85, (y1 - y0) * 0.5 * 0.92,
                                             (max(lz) - min(lz)) * 0.5 * 0.85)] + [round(yaw, 4)])


def arch_at(k, z, shrink=1.0, grow=0.0):
    """The arch's points at depth z, scaled by shrink (the bore narrows a little going in), pushed out by grow m."""
    out = []
    for x, y in ARCH:
        c = V(0, AC, 0)
        p = V(x, y, 0)
        d = (p - c)
        d.z = 0
        p = c + d * shrink + (d.normalized() * grow if d.length > 1e-6 else V(0, 0, 0))
        out.append(V(p.x, max(0.0, p.y) if y == 0 else p.y, z))
    return out


def _arch_top(x, shrink, grow):
    """The arch's upper side at x (its highest crossing): arch_at's points, flat (x, y), no Blender."""
    pts = []
    for ax, ay in ARCH:
        dx, dy = ax, ay - AC
        ln = math.hypot(dx, dy)
        g = grow / ln if ln > 1e-6 else 0.0
        pts.append((dx * (shrink + g), AC + dy * (shrink + g)))
    best = None
    for (x0, y0), (x1, y1) in zip(pts, pts[1:]):
        if min(x0, x1) <= x <= max(x0, x1) and x0 != x1:
            y = y0 + (y1 - y0) * (x - x0) / (x1 - x0)
            best = y if best is None else max(best, y)
    return best


def crown_boxes(zs, strip=2.0, low=40.0):
    """THE LINING'S CROWN, hard (the cavern's bore behind it is taller than the arch: it's the crown, not the bore's roof, that a
    body in the lining comes up against): boxes in strips across it, each from the arch's inside (a rib's, 0.96, the lowest) to
    its outside skin (1.5 m out), where the inside is `low` m or more over the floor. It was one slab, 120 m wide and 20 m deep,
    from the crown's top up (a player's report on 0.7.8, HIVE BEACH: TSFs stopped in the open air over the mouth)."""
    out = []
    z0, z1 = min(zs), max(zs)
    x = -60.0
    while x < 60.0:
        xs = [x + strip * i / 12.0 for i in range(13)]
        lo = [_arch_top(q, 0.96, 0.0) for q in xs]
        hi = [_arch_top(q, 1.0, 1.5) for q in xs]
        if None not in lo and None not in hi and min(lo) >= low:
            y0, y1 = min(lo) - 0.5, max(hi) + 0.5
            out.append([round(x + strip * 0.5, 2), round((y0 + y1) * 0.5, 2), round((z0 + z1) * 0.5, 2), strip * 0.5,
                        round((y1 - y0) * 0.5, 2), round((z1 - z0) * 0.5 + 1.0, 2), 0.0])
        x += strip
    return out


def hill_y(x, z):
    """The ground _drift_gate leaves (no noise): the floor in front of the face, the hill rising behind it."""
    bk = -FACE - z
    if bk <= 0.0:
        return 0.0
    t = min(1.0, bk / 40.0)
    hl = 1.0 - smoothstep(220.0, 380.0, abs(x))
    return HILL_H * t * t * (3 - 2 * t) * hl


def smoothstep(a, b, x):
    t = min(1.0, max(0.0, (x - a) / (b - a)))
    return t * t * (3 - 2 * t)


def drift(lod):
    rng = random.Random(902 + lod)
    m = L.Model("drift_lod%d" % lod)
    mk = K.mask
    # --- the bore: a lining of machined rib rings going black into the hill ---------------------------------------
    step = [15.0, 30.0][lod]
    line = LINE_OPEN if CAV else LINE
    zs = [-FACE + 8.0]
    z = -FACE - 4.0
    while z > -FACE - line:
        zs.append(z)
        z -= step
    zs.append(-FACE - line)
    secs = []
    for i, z in enumerate(zs):
        dz = (-FACE - z) / line
        rib = lod == 0 and i % 2 == 1 and i < len(zs) - 1
        secs.append(arch_at(i, z, shrink=(1.0 - (0.0 if CAV else 0.1) * max(0.0, dz)) * (0.96 if rib else 1.0)))
    n = len(ARCH)
    for s in range(len(secs) - 1):
        dz = max(0.0, (-FACE - zs[s + 1]) / line)
        dark = min(1.0, dz ** 0.7 * 1.25) * (0.55 if CAV else 1.0)  # (open: the cavern's light at its far end)
        for i in range(n - 1):
            q = [secs[s][i], secs[s][i + 1], secs[s + 1][i + 1], secs[s + 1][i]]
            col = K.mix(K.mix(K.GRAPHITE, K.STEEL, 0.35 if s % 2 == 0 and lod == 0 else 0.15), K.BLACK, dark)
            mid = sum(q, Vector()) / 4
            ax = V(0, AC, mid.z)
            uv = [(p.z / K.TILE, (i + j) * 0.05) for j, p in enumerate(q)]
            K.face_out(m, q, mk(K.shade(col, rng.uniform(0.9, 1.08)), 0.0), ax - mid, uv)
    # the floor inside: a dark skin just over the notch's ground, going black (the terrain's dust stops at the face)
    for s in range(len(secs) - 1):
        a, b = secs[s], secs[s + 1]
        if zs[s] > -FACE - 6.0:
            continue
        dz0 = max(0.0, (-FACE - zs[s]) / line)
        dz1 = max(0.0, (-FACE - zs[s + 1]) / line)
        c0 = K.mix(K.ROCK_D, K.BLACK, min(1.0, dz0 ** 0.6 * 1.2) * (0.5 if CAV else 1.0))
        c1 = K.mix(K.ROCK_D, K.BLACK, min(1.0, dz1 ** 0.6 * 1.2) * (0.5 if CAV else 1.0))
        q = [V(a[0].x, 0.25, zs[s]), V(a[-1].x, 0.25, zs[s]), V(b[-1].x, 0.25, zs[s + 1]), V(b[0].x, 0.25, zs[s + 1])]
        K.face_out(m, q, [mk(c0, 0.0), mk(c0, 0.0), mk(c1, 0.0), mk(c1, 0.0)], V(0, 1, 0))
    if CAV and KIT:
        # THE COLLAR (the trunk kit's bore behind the lining: taller than the arch, a touch narrower): a wall of rock round the
        # lining's inner end, from the arch out past the bore's port, so nothing of the outside shows round it
        zc = -FACE - line
        ring = arch_at(len(zs) - 1, zc)
        outer = []
        for p in ring:
            d = V(p.x, p.y - AC, 0.0)
            d = d.normalized() if d.length > 1e-6 else V(0, 1, 0)
            outer.append(V(p.x + d.x * 70.0, max(-12.0, p.y + d.y * 70.0), zc))
        for i in range(len(ring) - 1):
            q = [ring[i], ring[i + 1], outer[i + 1], outer[i]]
            # (rock, a plate's face, textured: it was the hull's black graphite, meant out of sight; with the cavern
            # underground it stands in the open behind the mouth; the Developer 2026-11-17 "black? missing texture here")
            uv = [(p.x / K.TILE, p.y / K.TILE) for p in q]
            K.face_out(m, q, mk(K.mix(K.ROCK, K.ROCK_D, 0.45), 1.0), V(0, 0, 1), uv)
            K.face_out(m, [V(p.x, p.y, p.z - 0.5) for p in q], mk(K.mix(K.ROCK, K.DUST, 0.35), 1.0), V(0, 0, -1), uv)
    if CAV:
        # (open: the lining's crown is hard, all the way in: the heightmap under it is an open slot)
        if lod == 0:
            BOXES["drift"] += crown_boxes(zs)
        # THE OUTSIDE (the Developer 2026-11-17, HIVE BEACH: "black? missing texture here"): with the cavern underground no
        # hill covers the lining's crown, and from outside its back showed, the inside's graphite, black. A skin of rock
        # 1.5 m out over it, facing out, a plate's face (kind 1: the slab texture, dust on its top)
        osecs = [arch_at(i, z, grow=1.5) for i, z in enumerate(zs)]
        for s in range(len(osecs) - 1):
            for i in range(n - 1):
                q = [osecs[s][i], osecs[s][i + 1], osecs[s + 1][i + 1], osecs[s + 1][i]]
                mid = sum(q, Vector()) / 4
                if max(p.y for p in q) < 0.5:
                    continue  # (the feet, at the floor)
                col = K.mix(K.ROCK, K.DUST, rng.uniform(0.25, 0.6)) if mid.y > AC else K.mix(K.ROCK, K.ROCK_D, rng.uniform(0.2, 0.6))
                K.face_out(m, q, mk(K.shade(col, rng.uniform(0.92, 1.06)), 1.0), mid - V(0, AC, mid.z),
                           [(p.z / K.TILE, (p.x + p.y) / K.TILE) for p in q])
        return m
    # the plug: the dark behind the choke's gaps
    K.face_out(m, [V(p.x, p.y, -FACE - LINE) for p in secs[-1]], mk(K.BLACK, 0.0), V(0, 0, 1))
    # the choke: the drift's throat collapsed and grown over, slabs jammed across it from the floor to the crown, the
    # foot spilling out over the floor (the way in the engineers are marking: dark gaps, no way through)
    top = max(y for _, y in ARCH)
    nc = [26, 12][lod]
    for k in range(nc):
        y = top * (k / nc) ** 0.85 + rng.uniform(-2.0, 2.0)
        f = max(0.0, 1.0 - ((y - AC) / (top - AC)) ** 2) if y > AC else 1.0
        hw = 50.0 * math.sqrt(f)
        x = rng.uniform(-hw, hw) * 0.85
        z = -FACE - LINE + 4.0 + (1.0 - y / top) * 14.0 + rng.uniform(-2.0, 2.0)
        C = V(x, max(1.0, y), z)
        Nn = (V(0, rng.uniform(0.2, 1.0), 1.0) + V(rng.uniform(-0.5, 0.5), 0, 0)).normalized()
        U = V(math.cos(rng.uniform(-0.6, 0.6)), rng.uniform(-0.4, 0.4), 0)
        U = (U - Nn * U.dot(Nn)).normalized()
        Vv = Nn.cross(U).normalized()
        L_ = rng.uniform(22.0, 38.0)
        W = rng.uniform(12.0, 22.0)
        tone, dust = K.slab_tone(rng, y)
        hard("drift", lod, K.folded_slab, m, C, U, Vv, Nn, L_, W, rng.uniform(4.0, 6.5), K.slab_outline(rng, L_, W),
             rng.uniform(0.15, 0.5), 0.0, K.mix(tone, K.GRAPHITE_D, 0.35), under=False, dust=dust,
                      uvo=(rng.random() * 8.0, rng.random() * 8.0))
    for k in range([12, 5][lod]):
        hard("drift", lod, K.rock, m, V(rng.uniform(-42.0, 42.0), 0.0, -FACE - LINE + rng.uniform(10.0, 26.0)), rng.uniform(5.0, 11.0), rng,
               mk(K.mix(K.ROCK, K.ROCK_D, rng.random()), 0.0))
    # the shell: the lining's outside, where the hill is still low just behind the face, and the lip at the face
    shell_z = [-FACE + 8.0, -FACE - 12.0, -FACE - 40.0, -FACE - BORE - 40.0]  # (on over the notch: its roof)
    outer = [arch_at(0, z, grow=g) for z, g in zip(shell_z, (25.0, 20.0, 10.0, 0.0))]  # (sinking into the hill)
    for s in range(len(outer) - 1):
        for i in range(n - 1):
            q = [outer[s][i], outer[s][i + 1], outer[s + 1][i + 1], outer[s + 1][i]]
            mid = sum(q, Vector()) / 4
            col = K.mix(K.ROCK, K.DUST, rng.uniform(0.3, 0.7)) if mid.y > 20.0 else K.mix(K.ROCK, K.GRAPHITE, rng.uniform(0.3, 0.6))
            K.face_out(m, q, mk(col, 0.0), mid - V(0, AC, mid.z), [(p.z / K.TILE, p.y / K.TILE) for p in q])
    lip_o, lip_i = outer[0], secs[0]
    for i in range(n - 1):
        q = [lip_i[i], lip_i[i + 1], lip_o[i + 1], lip_o[i]]
        K.face_out(m, q, mk(K.shade(K.mix(K.STEEL, K.SILVER_HI, 0.4), rng.uniform(0.9, 1.1)), 0.5), V(0, 0, 1))
    # --- the portal: grey crystalline plates heaved up round the arch (the monument's folded slabs) ----------------
    nplates = [15, 9][lod]
    for k in range(nplates):
        t = (k + 0.5) / nplates
        fi = t * (n - 1)
        i0 = min(n - 2, int(fi))
        f = fi - i0
        a = ARCH[i0]
        b = ARCH[i0 + 1]
        px, py = a[0] + (b[0] - a[0]) * f, a[1] + (b[1] - a[1]) * f
        rad = V(px, py - AC, 0).normalized()
        if py < 4.0 * S:
            rad = V(1 if px > 0 else -1, 0.35, 0).normalized()
        C = V(px, py, -FACE + 9.0) + rad * rng.uniform(8.0, 14.0) * S + V(0, 0, rng.uniform(-3.0, 6.0))
        C.y = max(C.y, rng.uniform(3.0, 7.0))
        tang = V(b[0] - a[0], b[1] - a[1], 0).normalized()
        Nn = (V(0, 0, 1) * rng.uniform(0.7, 1.0) + rad * rng.uniform(0.3, 0.8) + V(0, 0.2, 0)).normalized()
        U = (tang - Nn * tang.dot(Nn)).normalized()
        U = (U * math.cos(rng.uniform(-0.35, 0.35)) + Nn.cross(U) * math.sin(rng.uniform(-0.35, 0.35))).normalized()
        Vv = Nn.cross(U).normalized()
        L_ = rng.uniform(26.0, 40.0) * S
        W = rng.uniform(14.0, 22.0) * S
        tone, dust = K.slab_tone(rng, C.y + 30.0)
        hard("drift", lod, K.folded_slab, m, C, U, Vv, Nn, L_, W, rng.uniform(5.0, 7.5), K.slab_outline(rng, L_, W),
             rng.uniform(0.15, 0.4), rng.uniform(-W * 0.2, W * 0.2), tone, under=lod == 0, dust=dust,
                      uvo=(rng.random() * 8.0, rng.random() * 8.0))
    # the hood: three great plates heaved over the mouth, leaning out over the bench (the reference's overhangs)
    for k in range([3, 2][lod]):
        C = V((rng.uniform(-14.0, 14.0) + (k - 1) * 12.0) * S, 44.0 * S + k * 5.0 + rng.uniform(-3, 3), -FACE + rng.uniform(4.0, 16.0))
        Nn = (V(0, 1, 0) + V(0, 0, 1) * rng.uniform(0.6, 1.1) + V(rng.uniform(-0.3, 0.3), 0, 0)).normalized()
        U = V(1, 0, 0)
        U = (U - Nn * U.dot(Nn)).normalized()
        Vv = Nn.cross(U).normalized()
        L_ = rng.uniform(48.0, 64.0) * S
        W = rng.uniform(26.0, 34.0) * S
        tone, dust = K.slab_tone(rng, 120.0)
        hard("drift", lod, K.folded_slab, m, C, U, Vv, Nn, L_, W, rng.uniform(7.0, 9.5), K.slab_outline(rng, L_, W, 6), rng.uniform(0.2, 0.45),
                      0.0, tone, under=True, uvo=(rng.random() * 8.0, rng.random() * 8.0))
    # the face either side: plates leaning on the cut, stacked and overlapping, smaller going out
    for sgn in (-1, 1):
        for k in range([7, 4][lod]):
            x = sgn * (44.0 * S + k * rng.uniform(22.0, 30.0))
            z = -FACE - rng.uniform(2.0, 14.0)
            top = hill_y(x, z - 40.0)
            C = V(x, rng.uniform(0.35, 0.75) * max(30.0, top), z)
            Nn = (V(0, 0, 1) + V(0, rng.uniform(0.3, 0.9), 0) + V(sgn * rng.uniform(0.0, 0.4), 0, 0)).normalized()
            U = (V(1, rng.uniform(-0.5, 0.5), 0))
            U = (U - Nn * U.dot(Nn)).normalized()
            Vv = Nn.cross(U).normalized()
            L_ = rng.uniform(42.0, 64.0) * (1.0 - 0.06 * k)
            W = rng.uniform(22.0, 36.0) * (1.0 - 0.06 * k)
            tone, dust = K.slab_tone(rng, C.y + 20.0)
            hard("drift", lod, K.folded_slab, m, C, U, Vv, Nn, L_, W, rng.uniform(3.0, 5.0), K.slab_outline(rng, L_, W),
                 rng.uniform(0.1, 0.35), 0.0, tone, under=False, dust=dust, uvo=(rng.random() * 8.0, rng.random() * 8.0))
    # the hill over the bore: a few plates lying on it, heaved up at odd angles (the Hive's skin breaking through)
    for k in range([9, 5][lod]):
        x = rng.uniform(-170.0, 170.0)
        z = -FACE - rng.uniform(60.0, 240.0)
        C = V(x, hill_y(x, z) + rng.uniform(-1.0, 3.0), z)
        Nn = (V(0, 1, 0) + V(rng.uniform(-0.6, 0.6), 0, rng.uniform(-0.2, 0.8))).normalized()
        U = (V(math.cos(rng.uniform(0, math.pi)), 0, math.sin(rng.uniform(0, math.pi))))
        U = (U - Nn * U.dot(Nn)).normalized()
        Vv = Nn.cross(U).normalized()
        L_ = rng.uniform(24.0, 44.0)
        W = rng.uniform(14.0, 24.0)
        tone, dust = K.slab_tone(rng, 40.0)
        K.folded_slab(m, C, U, Vv, Nn, L_, W, rng.uniform(3.0, 5.0), K.slab_outline(rng, L_, W), rng.uniform(0.1, 0.4),
                      0.0, tone, under=False, dust=dust, uvo=(rng.random() * 8.0, rng.random() * 8.0))
    # the teeth: clusters of grown shards at the portal's shoulders, none over the mouth's lane
    for sgn in (-1, 1):
        for k in range([5, 2][lod]):
            base = V(sgn * rng.uniform(36.0, 48.0) * S, rng.uniform(0.0, 26.0) * S, -FACE + rng.uniform(4.0, 14.0))
            d = (V(sgn * rng.uniform(0.2, 0.8), 1.0, rng.uniform(0.1, 0.6))).normalized()
            Ln = rng.uniform(16.0, 34.0) * 1.5 * (0.45 if rng.random() < 0.3 else 1.0)
            col = K.mix(K.ASH, K.BONE, rng.uniform(0.2, 0.9))
            hard("drift", lod, K.shard, m, base, d, V(0, 0, 1), Ln, Ln * rng.uniform(0.3, 0.5), rng.uniform(3.0, 5.0), rng,
                    K.mask(col, 1.0), 3 if lod == 0 else 2)
    # spoil: slabs and lumps spilled out over the bench, half sunk, kept off the mouth's lane (|x| < 65)
    for k in range([22, 10][lod]):
        sgn = -1 if k % 2 else 1
        x = sgn * rng.uniform(68.0, 230.0)
        z = rng.uniform(-FACE + 6.0, 200.0)
        if k % 3 == 0:
            hard("drift", lod, K.rock, m, V(x, 0.0, z), rng.uniform(3.5, 9.0), rng, K.mask(K.mix(K.ROCK, K.ROCK_D, rng.random()), 0.0))
            continue
        C = V(x, rng.uniform(-0.5, 1.0), z)
        Nn = (V(0, 1, 0) + V(rng.uniform(-0.7, 0.7), 0, rng.uniform(-0.7, 0.7))).normalized()
        U = V(math.cos(rng.uniform(0, math.tau)), 0, math.sin(rng.uniform(0, math.tau)))
        U = (U - Nn * U.dot(Nn)).normalized()
        Vv = Nn.cross(U).normalized()
        L_ = rng.uniform(10.0, 22.0)
        W = rng.uniform(6.0, 12.0)
        tone, dust = K.slab_tone(rng, 10.0)
        hard("drift", lod, K.folded_slab, m, C, U, Vv, Nn, L_, W, rng.uniform(1.5, 3.0), K.slab_outline(rng, L_, W),
             rng.uniform(0.1, 0.4), 0.0, tone, under=False, dust=dust, uvo=(rng.random() * 8.0, rng.random() * 8.0))
    return m


def cav_t1():
    return float(CAV["lining"]) + float(CAV["tunnel"])


def cav_end():
    return cav_t1() + float(CAV["len"])


def cav_back():
    return cav_end() + 40.0 + float(CAV["mouth_d"])


def cav_half(bk):
    """THE SHAPE (scripts/drift_cavern.gd half_at / crown_at / floor_at, tools/gen_hive.gd _cav_*: keep them together)."""
    t1, ce = cav_t1(), cav_end()
    if bk <= ce:
        return CAV["tw"] + (CAV["hw"] - CAV["tw"]) * smoothstep(t1, t1 + CAV["flare"], bk)
    return CAV["hw"] + (CAV["mouth_w"] - CAV["hw"]) * smoothstep(ce, ce + 40.0, bk)


def cav_crown(bk):
    t1, ce = cav_t1(), cav_end()
    if bk <= ce:
        return CAV["th"] + (CAV["height"] - CAV["th"]) * smoothstep(t1, t1 + CAV["flare"], bk)
    return CAV["height"] + (CAV["mouth_h"] - CAV["height"]) * smoothstep(ce, ce + 40.0, bk)


def cav_floor(bk):
    t1 = cav_t1()
    return -CAV["drop_t"] * smoothstep(CAV["lining"], t1, bk) - CAV["drop"] * smoothstep(t1, cav_end(), bk)


def cav_ceil(bk, lat):
    """The vault over the floor at lat across (a super-ellipse: near-upright walls, a broad crown): 0 at the walls' foot."""
    h = cav_half(bk)
    s = min(1.0, abs(lat) / h) ** (1.0 / 0.6)
    return cav_crown(bk) * max(0.0, 1.0 - s * s) ** 0.3


def cav_at(bk, lat, up=0.0):
    """The cavern's frame (bk behind the face, lat across) to the model's (+z out of the mouth, origin on its floor)."""
    return V(lat, cav_floor(bk) + up, -FACE - bk)


def pillar(m, rng, bk, lat, r, h, lod, alien):
    """A rock column floor to roof: a buttressed, jittered prism, flaring at its foot and where it meets the roof."""
    ns = [9, 6][lod]
    rows = [(-3.0, 1.45), (0.12, 1.15), (0.35, 0.95), (0.6, 0.88), (0.82, 1.05), (1.0, 1.7)]
    jit = [rng.uniform(0.8, 1.2) for _ in range(ns)]
    lean = V(rng.uniform(-0.06, 0.06), 0, rng.uniform(-0.06, 0.06))
    secs, cols = [], []
    for k, (f, kr) in enumerate(rows):
        y = f * h if f >= 0 else f
        c = cav_at(bk, lat, y) + lean * max(y, 0.0)
        ring = []
        for i in range(ns):
            a = math.tau * i / ns + k * 0.21
            rr = r * kr * jit[i] * rng.uniform(0.94, 1.06)
            ring.append(c + V(math.cos(a) * rr, rng.uniform(-2.0, 2.0) if 0 < k < len(rows) - 1 else 0.0, math.sin(a) * rr))
        secs.append(ring)
        if k < len(rows) - 1:
            base = K.mix(K.ROCK, K.ROCK_D, 0.35 + 0.5 * (1.0 - max(f, 0.0)))  # (the sunk foot row: no overshoot to black)
            if alien and 0.1 < f < 0.7:
                base = K.mix(base, K.mix(K.GRAPHITE, K.STEEL, 0.3), 0.55)  # (the Hive's bio-metal creeping up it)
            cols.append(K.mask(K.shade(base, rng.uniform(0.85, 1.08)), 0.0 if not alien else 0.5))
    K.loft_sections(m, secs, cols, [cav_at(bk, lat, y) for y in (-3.0, h)], cap_tip=False)


# the pillars: [metres into the cavern from where the tunnel opens out (cav_t1), lat across, radius] (into the boxes file as
# cavern_pillars, [bk, lat, r]: scripts/drift_cavern.gd)
PILLARS_IN = [(90, 175, 22), (110, -110, 34), (150, 120, 28), (210, 10, 40), (272, -150, 30), (306, 130, 36),
              (370, -40, 32), (415, 150, 26), (462, -130, 30)]
PILLARS = [(cav_t1() + d, lat, r) for d, lat, r in PILLARS_IN] if CAV and not KIT else []


SKIN_TO = 140.0  # (the notch gen_hive.gd's _drift_gate cuts: bore + 40 m behind the face, and some)


def upf_q(q, bk):
    return sum(p.y - cav_floor(bk) for p in q) / 4.0 / max(1.0, cav_crown(bk))


def cavern(lod):
    """THE DRIFT'S CAVERN, all under the ground (CAV): the tunnel on from the portal's lining, sloping down, opening into the
    cavern's vault; the rock floor under it all (the heightmap is the hill far above); pillars floor to roof, fallen
    slabs, and the INNER MOUTH at its far end going black (the way down: the tunnel map's). Every face looks in. The
    walls and roof are jittered OUT of the shape only (drift_cavern.gd keeps a body inside the shape: never inside rock)."""
    rng = random.Random(1313 + lod)
    m = L.Model("cavern_lod%d" % lod)
    step = [20.0, 40.0][lod]
    na = [16, 10][lod]
    bks = []
    b = CAV["lining"]
    while b < cav_back():
        bks.append(b)
        b += step
    bks.append(cav_back())
    secs = []
    for bk in bks:
        h = cav_half(bk)
        ring = []
        for i in range(na + 1):
            th = -math.pi * 0.5 + math.pi * i / na
            sx = math.sin(th)
            x = math.copysign(abs(sx) ** 0.6, sx) * h
            y = cav_ceil(bk, x)
            if i == 0 or i == na:
                y -= 1.5  # (the walls' foot sunk under the floor: no seam where they meet)
            if 0 < i < na:  # (rock: out from the shape, never in)
                jx = rng.uniform(0.0, 0.07) * h * (1.0 if x >= 0 else -1.0) * abs(sx)
                jy = rng.uniform(0.0, 10.0) * (1.0 - abs(sx))
                x, y = x + jx, y + jy
            ring.append(cav_at(bk, x, y))
        secs.append(ring)
    t1, ce = cav_t1(), cav_end()
    for s_ in range(len(secs) - 1):
        bk = bks[s_]
        tunnel = bk < t1 - 10.0
        mouth = bk > ce + 30.0
        dark = min(1.0, (bk - ce - 30.0) / CAV["mouth_d"] * 1.3) if mouth else 0.0
        for i in range(na):
            q = [secs[s_][i], secs[s_][i + 1], secs[s_ + 1][i + 1], secs[s_ + 1][i]]
            kind = 0.0  # (drift_cavern.gdshader: 0 rock, 0.5 the bio-metal crept over it, 1 a Hive plate)
            if tunnel or mouth:
                col = K.mix(K.mix(K.ROCK_D, K.GRAPHITE, 0.4 if s_ % 2 == 0 else 0.25), K.BLACK, max(dark, 0.2 if tunnel else 0.0))
                kind = 0.6 if mouth and upf_q(q, bk) < 0.45 else 0.0  # (the recess's lower walls crept over, its roof rock)
            else:
                upf = sum(p.y - cav_floor(bk) for p in q) / 4.0 / max(1.0, cav_crown(bk))
                col = K.mix(K.mix(K.ROCK, K.ROCK_D, 0.4 + 0.4 * upf), K.SOOT, 0.35 + 0.35 * upf)  # (darker up into the vault)
                if bk > ce - 220.0 and upf < 0.6 and rng.random() < 0.5:
                    col = K.mix(col, K.mix(K.GRAPHITE, K.STEEL, 0.25), 0.5)  # (the Hive's bio-metal creeping out of the far end)
                    kind = 0.6
            mid = sum(q, Vector()) / 4
            ax = cav_at(bk + step * 0.5, 0.0, cav_crown(bk) * 0.45)
            K.face_out(m, q, K.mask(K.shade(col, rng.uniform(0.88, 1.06)), kind), ax - mid)
            if bk < SKIN_TO and upf_q(q, bk) > 0.25:
                # (the outer skin: over the tunnel's first stretch the ground's notch leaves its roof open to the sky; seen
                # from above it's rock, not a see-through hole into the tunnel)
                K.face_out(m, [p + (p - ax).normalized() * 2.0 for p in q], K.mask(K.shade(K.ROCK_D, rng.uniform(0.85, 1.0)), 0.0), mid - ax)
        # the floor: rock, a dark skin, its two edges under the walls' foot
        a, b2 = secs[s_], secs[s_ + 1]
        # (run 4 m out under the walls: no seam of sky between the floor and the walls' foot)
        def under(pt, sgn):
            return V(pt.x + sgn * 4.0, pt.y + 1.5, pt.z)  # (back up to the floor's level, out under the sunk foot)
        sa, sb = (1.0 if a[0].x > a[-1].x else -1.0), (1.0 if a[-1].x > a[0].x else -1.0)
        fl = [under(a[0], sa), under(a[-1], sb), under(b2[-1], sb), under(b2[0], sa)]
        fc = K.mix(K.ROCK_D, K.BLACK, 0.35 + (dark * 0.6 if mouth else 0.0))
        K.face_out(m, fl, K.mask(K.shade(fc, rng.uniform(0.9, 1.05)), 0.0), V(0, 1, 0))
    K.face_out(m, secs[-1], K.mask(K.BLACK, 0.0), V(0, 0, 1))  # (the plug: the black the inner mouth goes into)
    # the pillars
    for bk, lat, r in PILLARS:
        h = cav_ceil(bk, lat) + 12.0
        pillar(m, rng, bk, lat, r, h, lod, bk > ce - 200.0)
        if lod == 0:
            BOXES["cavern"].append([round(lat, 2), round(cav_floor(bk) + h * 0.5, 2), round(-FACE - bk, 2), round(r * 0.95, 2), round(h * 0.5, 2),
                                    round(r * 0.95, 2), 0.0])
    # fallen slabs: big ones tipped on the floor (cover, and what came down)
    for k in range([14, 7][lod]):
        bk = rng.uniform(t1 + 60.0, ce - 40.0)
        lat = rng.uniform(-cav_half(bk) + 50.0, cav_half(bk) - 50.0)
        if any((bk - b_) ** 2 + (lat - l_) ** 2 < (r_ + 35.0) ** 2 for b_, l_, r_ in PILLARS):
            continue
        L_ = rng.uniform(30.0, 55.0)
        W = rng.uniform(18.0, 30.0)
        Nn = V(rng.uniform(-0.8, 0.8), 1.0, rng.uniform(-0.8, 0.8)).normalized()
        U = V(1, 0, 0)
        U = (U - Nn * U.dot(Nn)).normalized()
        Vv = Nn.cross(U).normalized()
        hard("cavern", lod, K.folded_slab, m, cav_at(bk, lat, rng.uniform(4.0, 10.0)), U, Vv, Nn, L_, W, rng.uniform(5.0, 9.0),
             K.slab_outline(rng, L_, W), rng.uniform(0.1, 0.4), 0.0, K.mix(K.ROCK, K.ROCK_D, rng.random()), under=False, dust=0.5,
             uvo=(rng.random() * 8.0, rng.random() * 8.0), edge=0.15, kinds=(0.0, 0.0, 0.0), floor_y=cav_floor(bk))
    # the Hive's plates heaved round the inner mouth (where the cavern narrows to it)
    zc = -FACE - ce - 20.0
    fy = cav_floor(ce)
    for k in range([18, 9][lod]):
        a = math.pi * (k + 0.5) / [18, 9][lod]
        rr = CAV["mouth_w"] * 1.25 + rng.uniform(-6.0, 10.0)
        C = V(math.cos(a) * rr, fy + math.sin(a) * CAV["mouth_h"] * 1.15, zc + rng.uniform(-6.0, 6.0))
        Nn = (V(0, 0, 1) + V(math.cos(a), math.sin(a), 0) * 0.6).normalized()
        U = V(-math.sin(a), math.cos(a), 0)
        U = (U - Nn * U.dot(Nn)).normalized()
        Vv = Nn.cross(U).normalized()
        L_, W = rng.uniform(26.0, 44.0), rng.uniform(14.0, 22.0)
        tone, dust = K.slab_tone(rng, 40.0)
        hard("cavern", lod, K.folded_slab, m, C, U, Vv, Nn, L_, W, rng.uniform(4.0, 7.0), K.slab_outline(rng, L_, W),
             rng.uniform(0.15, 0.5), 0.0, K.mix(tone, K.GRAPHITE_D, 0.3), under=False, dust=dust, uvo=(rng.random() * 8.0, rng.random() * 8.0),
             edge=0.25, kinds=(1.0, 0.8, 0.6), floor_y=fy)
    cavern_dressing(m, lod)
    return m


def wall_lat(bk, up):
    """How far across the wall is at `up` m over the floor (the vault's own shape: bisected)."""
    lo, hi = 0.0, cav_half(bk)
    for _ in range(22):
        mid = (lo + hi) * 0.5
        if cav_ceil(bk, mid) > up:
            lo = mid
        else:
            hi = mid
    return lo


def cavern_dressing(m, lod):
    """THE CAVERN'S LOOK, round 2 (the Developer 2026-11-13: "can you improve the look of the cavern"): the smooth vault broken up.
    Rock fangs hanging from the vault, ledges jutting from the walls (hard: the alpha's to leap from), rubble heaped at the walls'
    foot and boulders over the floor, buttress roots round the pillars, and the Hive's bio-metal veins running out over the floor
    from the inner mouth. Its own seed: the pillars, slabs and plates above keep their places."""
    rng = random.Random(7713 + lod)
    t1, ce = cav_t1(), cav_end()
    rk = lambda c: K.mask(c, 0.0)  # (drift_cavern.gdshader: rock)
    clear = lambda bk, lat, pad: not any((bk - b_) ** 2 + (lat - l_) ** 2 < (r_ * 1.6 + pad) ** 2 for b_, l_, r_ in PILLARS)
    # the fangs: hanging rock, longer toward the vault's crown, none in the tunnel
    for k in range([48, 18][lod]):
        bk = rng.uniform(t1 + 40.0, ce - 30.0)
        h = cav_half(bk)
        lat = rng.uniform(-0.8, 0.8) * h
        if not clear(bk, lat, 18.0):
            continue
        L_ = rng.uniform(12.0, 34.0) * (1.0 - 0.55 * abs(lat) / h)
        W = rng.uniform(7.0, 15.0)
        d = V(rng.uniform(-0.25, 0.25), -1.0, rng.uniform(-0.25, 0.25))
        wax = V(math.cos(rng.uniform(0, math.tau)), 0.0, math.sin(rng.uniform(0, math.tau)))
        hard("cavern", lod, K.shard, m, cav_at(bk, lat, cav_ceil(bk, lat) + 4.0), d, wax, L_, W, W * rng.uniform(0.6, 1.0), rng,
             rk(K.mix(K.ROCK_D, K.SOOT, rng.uniform(0.2, 0.5))), sections=3 if lod == 0 else 2, floor_y=cav_floor(bk))
    # the ledges: shelves of rock out of the walls, 15-70 m up, along the cavern's length
    for k in range([20, 9][lod]):
        bk = rng.uniform(t1 + 70.0, ce - 50.0)
        sgn = rng.choice([-1.0, 1.0])
        up = rng.uniform(15.0, 70.0)
        depth = rng.uniform(10.0, 22.0)
        L_ = rng.uniform(40.0, 90.0)
        C = cav_at(bk, sgn * (wall_lat(bk, up) - depth * 0.4), up)
        Nn = V(rng.uniform(-0.1, 0.1), 1.0, rng.uniform(-0.1, 0.1)).normalized()
        U = V(0, 0, 1)
        U = (U - Nn * U.dot(Nn)).normalized()
        Vv = Nn.cross(U).normalized()
        hard("cavern", lod, K.folded_slab, m, C, U, Vv, Nn, L_, depth, rng.uniform(5.0, 9.0), K.slab_outline(rng, L_, depth),
             rng.uniform(0.05, 0.2), 0.0, K.mix(K.ROCK, K.ROCK_D, rng.random()), under=True, dust=0.6,
             uvo=(rng.random() * 8.0, rng.random() * 8.0), edge=0.12, kinds=(0.0, 0.0, 0.0), floor_y=cav_floor(bk))
    # the rubble: heaps at the walls' foot (the tunnel's too) and boulders strewn over the floor
    for k in range([30, 12][lod]):
        bk = rng.uniform(CAV["lining"] + 40.0, ce - 10.0)
        sgn = rng.choice([-1.0, 1.0])
        tunnel = bk < t1
        for j in range([7, 3][lod]):
            b2 = bk + rng.uniform(-16.0, 16.0)
            l2 = sgn * (cav_half(b2) - rng.uniform(3.0, 12.0 if tunnel else 28.0))
            sz = rng.uniform(3.0, 7.0 if tunnel else 11.0)
            K.rock(m, cav_at(b2, l2, sz * 0.2), sz, rng, rk(K.mix(K.ROCK, K.ROCK_D, rng.random())))
    for k in range([60, 20][lod]):
        bk = rng.uniform(t1 + 30.0, ce - 10.0)
        lat = rng.uniform(-0.85, 0.85) * cav_half(bk)
        if clear(bk, lat, 6.0):
            sz = rng.uniform(1.5, 5.0)
            K.rock(m, cav_at(bk, lat, sz * 0.15), sz, rng, rk(K.mix(K.ROCK, K.ROCK_D, rng.random())))
    # the pillars' roots: buttresses of rock leaning in round each foot
    for bk, lat, r in PILLARS:
        n_ = [5, 3][lod]
        for j in range(n_):
            a = math.tau * (j + rng.uniform(-0.2, 0.2)) / n_
            dr = V(math.cos(a), 0.0, math.sin(a))
            C = cav_at(bk, lat, r * 0.35) + dr * (r * 1.35)
            Nn = (dr + V(0, 1.1, 0)).normalized()
            U = V(-dr.z, 0.0, dr.x)
            U = (U - Nn * U.dot(Nn)).normalized()
            Vv = Nn.cross(U).normalized()
            L_, W = r * rng.uniform(1.2, 1.8), r * rng.uniform(0.8, 1.2)
            K.folded_slab(m, C, U, Vv, Nn, L_, W, r * 0.35, K.slab_outline(rng, L_, W), rng.uniform(0.1, 0.3), 0.0,
                          K.mix(K.ROCK, K.ROCK_D, 0.5 + 0.4 * rng.random()), under=False, dust=0.5, uvo=(rng.random() * 8.0, rng.random() * 8.0),
                          edge=0.1, kinds=(0.0, 0.0, 0.0))
    # the Hive's veins: low ridges of bio-metal running out over the floor from the inner mouth, wandering and thinning
    for k in range([8, 4][lod]):
        bk = ce + 15.0
        lat = rng.uniform(-0.7, 0.7) * CAV["mouth_w"]
        head = math.pi + rng.uniform(-0.6, 0.6)  # (back out into the cavern: -bk)
        w = rng.uniform(4.0, 7.0)
        for j in range(rng.randint(6, 12)):
            step = rng.uniform(18.0, 30.0)
            head += rng.uniform(-0.35, 0.35)
            nb, nl = bk + math.cos(head) * step, lat + math.sin(head) * step
            if nb < t1 + 20.0 or abs(nl) > cav_half(nb) - 10.0:
                break
            a0, a1 = cav_at(bk, lat, 0.4), cav_at(nb, nl, 0.4)
            dd = a1 - a0
            K.shard(m, a0, dd, V(-dd.z, 0.0, dd.x), dd.length * 1.08, w, w * 0.35, rng,
                    K.mask(K.mix(K.GRAPHITE_D, K.GRAPHITE, rng.uniform(0.2, 0.6)), 1.0), sections=2)
            bk, lat = nb, nl
            w *= 0.88


def burrow(lod):
    """A BURROW (the Developer 2026-11-04: "you can have tunnels where beta emerge (TSFs can't go in, too small)"): a
    small BETA mouth, ~10 m across and 7 m high, in a cowl of grey slabs on gen_hive's low hump; a shallow black recess,
    no way in (hive_site.gd's hard box covers it). Origin on the floor at the mouth, +z out."""
    rng = random.Random(77 + lod)
    m = L.Model("burrow_lod%d" % lod)
    mk = K.mask
    # the recess: a short black throat, 5 m deep, its floor dipping away
    arch = [(-5.0, 0.0), (-5.4, 3.5), (-3.6, 6.4), (0.0, 7.4), (3.8, 6.2), (5.3, 3.2), (5.0, 0.0)]
    front = [V(x, y, 1.5) for x, y in arch]
    back = [V(x * 0.8, y * 0.75 - 1.2, -5.0) for x, y in arch]
    for i in range(len(arch) - 1):
        q = [front[i], front[i + 1], back[i + 1], back[i]]
        mid = sum(q, Vector()) / 4
        K.face_out(m, q, mk(K.mix(K.GRAPHITE_D, K.BLACK, 0.6), 0.0), V(0, 3.0, mid.z) - mid)
    K.face_out(m, back, mk(K.BLACK, 0.0), V(0, 0, 1))
    K.face_out(m, [front[0], front[-1], back[-1], back[0]], mk(K.BLACK, 0.0), V(0, 1, 0))
    # the cowl: slabs heaved up round and over the mouth, leaning out
    n = [11, 6][lod]
    for k in range(n):
        a = math.pi * (k + 0.5) / n  # (round the arch, right to left)
        rad = V(math.cos(a), math.sin(a) * 0.9 + 0.1, 0).normalized()
        C = V(0, 2.5, 0) + rad * rng.uniform(7.0, 9.5) + V(0, 0, rng.uniform(-3.0, 1.5))
        Nn = (V(0, 0, 1) * rng.uniform(0.5, 1.0) + rad * rng.uniform(0.5, 1.0)).normalized()
        U = V(-math.sin(a), math.cos(a), 0)
        U = (U - Nn * U.dot(Nn)).normalized()
        Vv = Nn.cross(U).normalized()
        L_ = rng.uniform(8.0, 13.0)
        W = rng.uniform(5.0, 8.0)
        tone, dust = K.slab_tone(rng, C.y + 20.0)
        hard("burrow", lod, K.folded_slab, m, C, U, Vv, Nn, L_, W, rng.uniform(1.2, 2.0), K.slab_outline(rng, L_, W),
             rng.uniform(0.15, 0.4), 0.0, tone, under=lod == 0, dust=dust, uvo=(rng.random() * 8.0, rng.random() * 8.0))
    # plates on the ground behind it (gen_hive's hump rises 40 m back), teeth at its shoulders, spoil out front
    for k in range([7, 3][lod]):
        C = V(rng.uniform(-12.0, 12.0), rng.uniform(1.0, 3.5), -rng.uniform(6.0, 22.0))
        Nn = (V(0, 1, 0) + V(rng.uniform(-0.5, 0.5), 0, rng.uniform(-0.2, 0.6))).normalized()
        U = V(1, 0, rng.uniform(-1, 1))
        U = (U - Nn * U.dot(Nn)).normalized()
        Vv = Nn.cross(U).normalized()
        L_ = rng.uniform(9.0, 15.0)
        W = rng.uniform(5.0, 9.0)
        tone, dust = K.slab_tone(rng, 30.0)
        hard("burrow", lod, K.folded_slab, m, C, U, Vv, Nn, L_, W, rng.uniform(1.2, 2.0), K.slab_outline(rng, L_, W),
             rng.uniform(0.1, 0.35), 0.0, tone, under=False, dust=dust, uvo=(rng.random() * 8.0, rng.random() * 8.0))
    for sgn in (-1, 1):
        for k in range([2, 1][lod]):
            base = V(sgn * rng.uniform(7.0, 10.0), rng.uniform(0.0, 4.0), rng.uniform(-1.0, 2.0))
            d = V(sgn * rng.uniform(0.3, 0.8), 1.0, rng.uniform(0.2, 0.6)).normalized()
            Ln = rng.uniform(6.0, 11.0)
            hard("burrow", lod, K.shard, m, base, d, V(0, 0, 1), Ln, Ln * 0.4, 1.2, rng, mk(K.mix(K.ASH, K.BONE, rng.random()), 1.0),
                    3 if lod == 0 else 2)
    for k in range([6, 2][lod]):
        K.rock(m, V(rng.choice([-1, 1]) * rng.uniform(4.0, 12.0), 0.0, rng.uniform(4.0, 16.0)), rng.uniform(0.8, 2.0), rng,
               mk(K.mix(K.ROCK, K.ROCK_D, rng.random()), 0.0))
    return m


def main():
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    for ob in list(bpy.data.objects):
        bpy.data.objects.remove(ob)
    ms = [drift(k) for k in range(2)] + [burrow(k) for k in range(2)] + ([cavern(k) for k in range(2)] if CAV and not KIT else [])
    for m in ms:
        print("  %-12s %6d tris" % (m.name, m.tris()))
    obs = [m.build() for m in ms]
    os.makedirs(os.path.join(OUT, "src"), exist_ok=True)
    L.export(obs, os.path.join(OUT, "hive_drift.glb"))
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, "src", "hive_drift.blend"))
    print("HIVE DRIFT exported to", OUT)
    if CAV and not KIT:
        BOXES["cavern_pillars"] = [[float(b), float(l), float(r)] for b, l, r in PILLARS]  # (not boxes: DriftCavern.pillars, [bk, lat, r])
    bp = os.path.join(os.path.dirname(os.path.dirname(OUT.rstrip("/\\"))), "data", "hive_drift_boxes.json")
    if KIT and os.path.exists(bp):  # (the trunk kit's cavern: tools/blender/drift_cavern_kit.py's boxes and pillars kept)
        old = json.load(open(bp, encoding="utf8"))
        for key in ("cavern", "cavern_pillars"):
            BOXES[key] = old.get(key, [])
    with open(bp, "w", newline="\n") as fh:
        fh.write("{\n" + ",\n".join('  "%s": [\n%s\n  ]' % (k, ",\n".join("    " + json.dumps(b) for b in v))
                                    for k, v in BOXES.items()) + "\n}\n")
    print("HIVE DRIFT boxes", {k: len(v) for k, v in BOXES.items()}, "to", bp)
    kv = dict(a.split("=", 1) for a in args if "=" in a)
    if "preview" in kv:
        preview(obs, kv["preview"], kv.get("crop"), kv)


def crop_y(hs, nx, x0, z0, x, z):
    """The crop's ground at world x, z (bilinear, as the game's)."""
    fx, fz = (x - x0) / 31.25, (z - z0) / 31.25
    i, j = int(fx), int(fz)
    a, b = fx - i, fz - j
    h = lambda ii, jj: hs[jj * nx + ii]  # noqa: E731
    return (h(i, j) * (1 - a) + h(i + 1, j) * a) * (1 - b) + (h(i, j + 1) * (1 - a) + h(i + 1, j + 1) * a) * b


def preview(obs, out, crop, kv):
    """Review renders (EEVEE, the kit's look-dev material) of LOD0 on a crop of the baked ground round the gate, turned
    and placed as hive_site.gd will, with Kagerous (~18 m) standing on the bench for scale."""
    os.makedirs(out, exist_ok=True)
    sc = bpy.context.scene
    gx, gz, gy = float(kv.get("gx", 1735)), float(kv.get("gz", 2068)), float(kv.get("gy", 224.83))
    ox, oz = float(kv.get("ox", 0.6427)), float(kv.get("oz", 0.7661))
    yaw = math.atan2(ox, oz)
    mat = bpy.data.materials.new("lookdev")
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    attr = nt.nodes.new("ShaderNodeVertexColor")
    attr.layer_name = "Col"
    det = nt.nodes.new("ShaderNodeTexImage")
    det.image = bpy.data.images.load(os.path.join(OUT, "hive_slab_detail.png"))
    det.image.colorspace_settings.name = "Non-Color"
    sep = nt.nodes.new("ShaderNodeSeparateColor")
    nt.links.new(det.outputs["Color"], sep.inputs["Color"])
    k = nt.nodes.new("ShaderNodeMath")
    k.operation = "MULTIPLY_ADD"
    k.inputs[1].default_value = 0.8
    k.inputs[2].default_value = 0.5
    nt.links.new(sep.outputs[0], k.inputs[0])
    mul = nt.nodes.new("ShaderNodeVectorMath")
    mul.operation = "MULTIPLY"
    nt.links.new(attr.outputs["Color"], mul.inputs[0])
    nt.links.new(k.outputs[0], mul.inputs[1])
    nt.links.new(mul.outputs[0], bsdf.inputs["Base Color"])
    bsdf.inputs["Metallic"].default_value = 0.4
    bsdf.inputs["Roughness"].default_value = 0.42
    d0 = obs[0]
    d0.data.materials.append(mat)
    for o in obs[1:]:
        o.hide_render = True  # (the cavern's lod0, obs[4], shown again below)
    d0.location = (gx, -gz, gy)
    d0.rotation_euler = (0, 0, yaw)
    if CAV and len(obs) > 4:
        c0 = obs[4]
        c0.hide_render = False
        c0.data.materials.append(mat)
        c0.location = (gx, -gz, gy)
        c0.rotation_euler = (0, 0, yaw)
    # the ground: the crop (raw float32 rows, north first; tools/dump_hts_crop.gd prints its corner and size)
    nx = int(kv.get("n", 98))
    x0, z0, cell = float(kv.get("x0", 218.75)), float(kv.get("z0", 562.5)), 31.25
    raw = open(crop, "rb").read()
    hs = struct.unpack("<%df" % (len(raw) // 4), raw)
    me = bpy.data.meshes.new("ground")
    vs = [(x0 + i * cell, -(z0 + j * cell), hs[j * nx + i]) for j in range(nx) for i in range(nx)]
    fs = [(j * nx + i, j * nx + i + 1, (j + 1) * nx + i + 1, (j + 1) * nx + i) for j in range(nx - 1) for i in range(nx - 1)]
    me.from_pydata(vs, [], fs)
    gnd = bpy.data.objects.new("ground", me)
    sc.collection.objects.link(gnd)
    gm = bpy.data.materials.new("ground")
    gm.use_nodes = True
    gb = gm.node_tree.nodes.get("Principled BSDF")
    gb.inputs["Base Color"].default_value = (0.40, 0.31, 0.21, 1)
    gb.inputs["Roughness"].default_value = 0.95
    me.materials.append(gm)
    # Kagerous for scale: the k89 parts as exported (the rest pose)
    tsf = []
    before = set(bpy.data.objects)
    for f in ("k89_torso.glb",):
        bpy.ops.import_scene.gltf(filepath=os.path.join(K.ROOT, "assets", "tsf", "k89", f))
    parts = [o for o in bpy.data.objects if o not in before and o.type == "MESH"]
    lo = min((o.matrix_world @ Vector(c)).z for o in parts for c in o.bound_box)
    hi = max((o.matrix_world @ Vector(c)).z for o in parts for c in o.bound_box)
    print("  TSF parts %d, height %.1f m" % (len(parts), hi - lo))
    tm = bpy.data.materials.new("tsf")
    tm.use_nodes = True
    tm.node_tree.nodes.get("Principled BSDF").inputs["Base Color"].default_value = (0.08, 0.12, 0.2, 1)
    roots = [o for o in bpy.data.objects if o not in before and o.parent is None]
    rig = bpy.data.objects.new("tsf_root", None)
    sc.collection.objects.link(rig)
    for o in roots:
        o.parent = rig
    for o in parts:
        o.data.materials.clear()
        o.data.materials.append(tm)
    rig.location.z = -lo
    tsf.append(rig)
    # a burrow on its hump (the flank one west of the drift mouth, tunnel_t6), turned as the drift
    bx, bz = float(kv.get("bx", 1350)), float(kv.get("bz", 2350))
    by = crop_y(hs, nx, x0, z0, bx + ox * 15.0, bz + oz * 15.0)
    b0 = obs[2]
    b0.hide_render = False
    b0.data.materials.append(mat)
    b0.location = (bx, -bz, by)
    b0.rotation_euler = (0, 0, yaw)

    def world(al, lat, up=0.0):  # the gate's local frame (al out, lat to its right) to Blender's
        sx, sz = -oz, ox  # (side: out turned 90 degrees, as gen_hive's)
        x = gx + ox * al + sx * lat
        z = gz + oz * al + sz * lat
        return Vector((x, -z, gy + up))

    stands = [(10.0, -12.0, 200), (30.0, 24.0, 160), (110.0, -70.0, 120), (150.0, 60.0, 200), "burrow"]
    for i, st in enumerate(stands):
        r = rig if i == 0 else rig.copy()
        if i:
            sc.collection.objects.link(r)
            for c in rig.children:
                cc = c.copy()
                sc.collection.objects.link(cc)
                cc.parent = r
        if st == "burrow":  # (beside the burrow's mouth, a little out)
            r.location = Vector((bx + ox * 14.0 - oz * 14.0, -(bz + oz * 14.0 + ox * 14.0), by - lo))
            r.rotation_euler = (0, 0, yaw + math.radians(200))
            continue
        al, lat, face_deg = st
        r.location = world(al, lat, -lo)
        r.rotation_euler = (0, 0, yaw + math.radians(face_deg))
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
    sun.data.energy = 4.2
    sun.data.angle = math.radians(2.0)
    sun.rotation_euler = (math.radians(55), 0, math.radians(30))
    sc.collection.objects.link(sun)
    sc.world = bpy.data.worlds.new("w") if sc.world is None else sc.world
    sc.world.use_nodes = True
    sc.world.node_tree.nodes["Background"].inputs[0].default_value = (0.62, 0.56, 0.47, 1)
    sc.world.node_tree.nodes["Background"].inputs[1].default_value = 0.7
    sc.render.engine = "BLENDER_EEVEE"
    sc.view_settings.view_transform = "Standard"
    sc.render.resolution_x = 1600
    sc.render.resolution_y = 1000
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    sc.collection.objects.link(cam)
    sc.camera = cam
    cam.data.clip_end = 20000

    def shot(name, loc, target, lens=35, ortho=0.0):
        cam.location = loc
        cam.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
        cam.data.type = "ORTHO" if ortho else "PERSP"
        cam.data.ortho_scale = ortho
        cam.data.lens = lens
        sc.render.filepath = os.path.join(out, name + ".png")
        bpy.ops.render.render(write_still=True)
    shot("top_down", world(40, 0, 1500), world(40, 0, 0), ortho=700.0)
    cam.rotation_euler = (0, 0, 0)  # (straight down, north up)
    bpy.ops.render.render(write_still=True)
    shot("ground_oblique", world(300, 90, 14), world(-30, -5, 16), lens=38)
    shot("approach_high", world(650, -260, 190), world(-40, 0, 20), lens=40)
    shot("at_the_mouth", world(70, -30, 9), world(-60, 4, 14), lens=24)
    bf = Vector((bx + ox * 60.0 - oz * 25.0, -(bz + oz * 60.0 + ox * 25.0), by + 8.0))
    shot("burrow", bf, Vector((bx, -bz, by + 4.0)), lens=40)
    if CAV:
        def cw(bk, lat, up):  # (the cavern's frame: bk behind the face)
            return world(-FACE - bk, lat, cav_floor(bk) + up)
        for o in bpy.data.objects:  # (underground: the ground's hidden for the shots inside)
            if o.name == "ground":
                o.hide_render = True
        t1 = cav_t1()
        shot("cavern_tunnel", cw(30, -8, 20), cw(300, 0, 10), lens=24)
        shot("cavern_in", cw(t1 - 40, 0, 30), cw(t1 + 400, 20, 50), lens=20)
        shot("cavern_mid", cw(t1 + 140, -170, 40), cw(t1 + 600, 60, 70), lens=20)
        shot("cavern_far_mouth", cw(cav_end() - 260, 40, 30), cw(cav_end() + 60, 0, 40), lens=26)
        shot("cavern_up", cw(t1 + 330, 0, 10), cw(t1 + 350, 10, 160), lens=16)
        for o in bpy.data.objects:
            if o.name == "ground":
                o.hide_render = False
        shot("cavern_outside", world(900, 500, 450), world(-450, 0, 60), lens=32)


if __name__ == "__main__":
    main()
