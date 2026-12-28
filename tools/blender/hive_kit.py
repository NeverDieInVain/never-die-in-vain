"""THE HIVE KIT (docs/maps/hive_plan.md): the Hive's monument and its gates (the surface mouths of the drifts),
modelled here and exported for scripts/hive_site.gd. (The wrecks on its plain are tools/blender/hive_wrecks.py.)

  blender -b --factory-startup --python tools/blender/hive_kit.py            build + export
  blender -b --factory-startup --python tools/blender/hive_kit.py -- render=DIR  ...and look-dev renders

Out:
  assets/hive/hive_monument.glb   monument_lod0 / _lod1 / _lod2 (origin: the monument's foot, at the crater floor)
  assets/hive/hive_gate.glb       gate_lod0 / gate_lod1, UNIT size: the mouth's radius is 1 (hive_site.gd scales
                                  each by its gate's r); origin at the mouth's ground (the zone point's y)
  assets/hive/src/hive_kit.blend

ART (phase 3, the Developer 2026-10-24: "go by the reference", art-inbox/beta hive/hive_ref_dev_2026-10-24.png = hive1.webp;
"chunks of angular slab material overlaid with each other in an alien and chaotic fashion (rather than human right
angles), surrounded by a cratered wasteland"): the BETA are as much machine as life; mineral / metallic-ceramic,
grown not built, no wet flesh. Phase 3d (3b's stacked, tapering spire blended with 3c's bigger plates, cap, lean and
texture; 3c alone read as a round boulder): a lopsided, tapering spire of stacked slab courses, textured:
  the hull     a graphite core under the slabs: a broad foot, tapering, never wider up top than in the middle; one
               side swelling through the upper half, the axis leaning ~220 m (3e): the upper bulk hangs over; it shows only in
               the joints; the main shaft's black mouth at its top, small
  the courses  ~185 mid-sized thick plates in 13 stacked courses, each staggered half a plate from the one below and
               wandering gently (they still read as layers), long and near level, flared out alike within a course,
               overlapping; irregular skewed outlines (no right angles), FOLDED (most along their length into a ridge
               pointing out, the rest across); blue-grey steel to silver, a sixth dark graphite, dusted at the foot,
               bright edges, graphite undersides
  the cap      18 broad thick plates heaved up at odd angles round the shaft's mouth (no spikes)
  the detail   70 smaller plates in the joints, level with the courses (LOD0 only)
  the debris   slabs shed round the foot, half sunk, and shards flung out over the bowl (on gen_hive's bowl profile,
               kept off the trenches)
  the texture  hive_slab_detail.png / hive_slab_normal.png (author_textures: 1024, tiling); every plate its own UVs
               (metres / TILE along it, a random offset), vertex alpha its kind (face / edge / grime) for
               shaders/hive_monument.gdshader
LODs keep the silhouette: the same slabs in the same places (one plan for all three); LOD1 drops the detail plates, the
small debris and the undersides, LOD2 also the slabs' edges (thin folded plates) and the debris.

SCALE (data/zones/hive.json "monument"): r0 480 m, the hull to hull_top x H (1,060 m), the cap's plates to ~1,100 m.
tools/gen_hive.gd's core, the cone R(h) = core_k r0 (1 - h/H)^p - core_in capped at core_top x H (p 0.6), must lie
INSIDE the hull everywhere: check_core() asserts it at every build.

FRAME: Godot's (lowpoly_lib: x right, y up, -z north), metres. Colours linear, per vertex (hive_mineral.gdshader).
"""
import json
import math
import os
import random
import sys

import bpy
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import lowpoly_lib as L  # noqa: E402
from lowpoly_lib import V, srgb, newell  # noqa: E402

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "assets", "hive")
ZONE = json.load(open(os.path.join(ROOT, "data", "zones", "hive.json"), encoding="utf8"))
MON = ZONE["hive"]["monument"]
H = float(MON["h"])
R0 = float(MON["r"])
P = float(MON["p"])
GD = float(ZONE["hive"]["gate_depth"])
CR = ZONE["hive"]["crater"]
YAW = float(MON.get("yaw", 0.0))  # (hive_site turns the mesh by this: its bearings are the world's minus it)
HULL_TOP = float(MON["hull_top"])  # (the hull stops here, x H; the cap's heaved plates stand up to ~H)
HOLE_K = float(MON["hole_k"])  # (the main shaft's mouth: this share of the hull's top ring)

GRAPHITE = srgb((0.15, 0.15, 0.16))
STEEL = srgb((0.35, 0.40, 0.49))  # (the slabs: blue-grey steel to pale silver, a metallic-ceramic sheen)
SILVER = srgb((0.61, 0.66, 0.74))
SILVER_HI = srgb((0.93, 0.95, 0.98))  # (the slabs' edges catch the light)
UNDER = srgb((0.24, 0.25, 0.28))  # (the slabs' undersides)
GRAPHITE_D = srgb((0.10, 0.10, 0.11))
CHANNEL = srgb((0.20, 0.21, 0.17))  # (the channels: the faint sickly cast)
BONE = srgb((0.66, 0.65, 0.60))
ASH = srgb((0.42, 0.42, 0.41))
DUST = srgb((0.46, 0.42, 0.36))  # (the lowest courses: the quarry's dust on them)
ROCK = srgb((0.36, 0.33, 0.29))
ROCK_D = srgb((0.22, 0.20, 0.18))
SOOT = srgb((0.07, 0.065, 0.06))
BLACK = (0.0, 0.0, 0.0)


TILE = 150.0  # (metres a repeat of the slab texture covers; the shader adds a 6x finer pass up close)


def mask(c, a):
    """A vertex colour with its kind in alpha (hive_monument.gdshader): 1 a plate's face, 0.5 an edge, 0 grime."""
    return (c[0], c[1], c[2], a)


def mix(a, b, t):
    return tuple(a[i] + (b[i] - a[i]) * t for i in range(3))


def shade(c, k):
    return tuple(min(1.0, x * k) for x in c)


def env_r(h):
    return R0 * max(0.0, 1.0 - h / H) ** P


def face_out(m, pts, col, ref, uvs=None):
    """A face whose normal points toward ref (a direction): flipped if it doesn't (its colours and UVs with it)."""
    if newell(pts).dot(ref) < 0:
        pts = list(reversed(pts))
        if isinstance(col, list):
            col = list(reversed(col))
        if uvs is not None:
            uvs = list(reversed(uvs))
    m.face(pts, uvs=uvs, col=col)


def loft_sections(m, secs, cols, centre_line, cap_tip=True):
    """Faces between successive sections (each a list of 4+ points going round), flat-shaded, each face's normal
    pointed away from the centre line (the sections' centres). cols: a colour per section step."""
    n = len(secs[0])
    for s in range(len(secs) - 1):
        a, b = secs[s], secs[s + 1]
        ca = sum(a, Vector()) / n
        cb = sum(b, Vector()) / n
        for i in range(n):
            q = [a[i], a[(i + 1) % n], b[(i + 1) % n], b[i]]
            mid = sum(q, Vector()) / 4
            axis_pt = (ca + cb) / 2
            face_out(m, q, cols[s], mid - axis_pt)
    if cap_tip:
        t = secs[-1]
        ct = sum(t, Vector()) / n
        prev = sum(secs[-2], Vector()) / n
        face_out(m, list(t), cols[-1], ct - prev)


def shard(m, base, d, wax, L_, W, T, rng, col, sections=3):
    """A crystalline plate: a rectangle W x T at base, kinked part-way, narrowing to an edge at L_ along d (the
    gates' teeth)."""
    d = d.normalized()
    wax = wax.normalized()
    tax = d.cross(wax).normalized()
    bend = rng.uniform(-0.18, 0.18) * L_
    skew = rng.uniform(-0.3, 0.3) * W

    def sec(c, w, t):
        return [c + wax * (-w / 2) + tax * (-t / 2), c + wax * (w / 2) + tax * (-t / 2),
                c + wax * (w / 2) + tax * (t / 2), c + wax * (-w / 2) + tax * (t / 2)]
    s0 = sec(base, W, T)
    tip = base + d * L_ + tax * bend * 0.6 + wax * skew
    if sections >= 3:
        kink = base + d * (L_ * rng.uniform(0.45, 0.65)) + tax * bend
        s1 = sec(kink, W * rng.uniform(0.7, 0.95), T * 0.8)
        s2 = sec(tip, W * rng.uniform(0.08, 0.25), T * 0.3)
        secs = [s0, s1, s2]
        cols = [shade(col, rng.uniform(0.85, 1.0)), shade(col, rng.uniform(1.0, 1.15)), shade(col, 1.2)]
    else:
        s2 = sec(tip, W * 0.18, T * 0.3)
        secs = [s0, s2]
        cols = [col, shade(col, 1.12)]
    loft_sections(m, secs, cols, None)


# --- the monument ---------------------------------------------------------------------------------------------------

def radial(th):
    return V(math.sin(th), 0, -math.cos(th))


def tangent(th):
    return V(math.cos(th), 0, math.sin(th))


## The hull: a dark graphite dome under the slabs (it shows in the gaps between them as deep recesses), lopsided, its
## summit drifting off the axis. Every slab is laid on it. Its radius at a height and bearing:
##   R(h, th) = r0 (1 - hf^2.6)^0.5 (1 - 0.38 hf) (1 + 0.14 (1 - hf)^4) x lobes(th), hf = h / hull_top: a tapering
##   spire on a broad foot; one side swells through the upper half and the axis leans (3e: ~220 m): the upper bulk hangs over;   centred on a line leaning LEAN m by the top
LEAN = (-185.0, 115.0)  # (x, z at the hull's top: the upper bulk leans over to one side, as in the reference)


def hull_top():
    return HULL_TOP * H


def hull_r(h, th):
    hf = max(0.0, h) / hull_top()
    if hf >= 1.0:
        return 0.0
    # (phase 3c: broad and heavy toward the top, the upper bulk swelling out over the foot, a rough rounded top)
    # (phase 3d: 3b's tapering spire on a broader foot, never wider up top than in the middle; one side of the upper
    # half swelling and the axis leaning ~220 m by the top: the upper bulk hangs over, as in the reference (3e))
    base = R0 * (1.0 - hf ** 2.6) ** 0.5 * (1.0 - 0.38 * hf) * (1.0 + 0.14 * (1.0 - hf) ** 4)
    lobes = 1.0 + 0.07 * math.sin(3 * th + 1.0) + 0.045 * math.sin(5 * th + 2.2) + 0.05 * math.sin(2 * th + 0.3) * hf + 0.2 * math.sin(math.pi * hf) * math.sin(th - 2.2)
    return base * lobes


def hull_c(h):
    hf = min(1.0, max(0.0, h / hull_top()))
    return V(LEAN[0] * hf ** 1.5, 0, LEAN[1] * hf ** 1.5)


def hull_pt(th, h):
    return hull_c(h) + radial(th) * hull_r(h, th) + V(0, h, 0)


def hull_n(th, h):
    e, eh = 0.01, 4.0
    t1 = hull_pt(th + e, h) - hull_pt(th - e, h)
    t2 = hull_pt(th, h + eh) - hull_pt(th, h - eh)
    n = t1.cross(t2)
    if n.dot(radial(th)) < 0:
        n = -n
    return n.normalized()


def core_r(h):
    """tools/gen_hive.gd's core (the terrain's cone the flight, the lasers and the BETA meet): its radius at h."""
    if h > H * float(MON["core_top"]):
        return -1.0
    return float(MON["core_k"]) * R0 * max(0.0, 1.0 - h / H) ** P - float(MON["core_in"])


def check_core():
    """The terrain's core must lie inside the hull everywhere (else it pokes out through the slabs)."""
    worst = 1e9
    for k in range(60):
        h = k / 59 * H * float(MON["core_top"])
        for s in range(72):
            th = s / 72 * math.tau
            p = hull_pt(th, h)
            worst = min(worst, math.hypot(p.x, p.z) - core_r(h))
    print("  core margin inside the hull: %.0f m (min)" % worst)
    assert worst > 10.0, "the terrain's core pokes out of the hull: shrink core_k / core_top in hive.json"


def hull(m, lod):
    """The dome under the slabs: jittered rings, dark graphite; at its top the main shaft's black mouth."""
    rng = random.Random(77)
    segs = [20, 16, 12][lod]
    hfs = [-0.035, 0.1, 0.22, 0.34, 0.46, 0.58, 0.68, 0.77, 0.85, 0.91, 0.95, 0.985]
    rows = []
    for hf in hfs:
        h = hf * hull_top()
        row = []
        for s in range(segs):
            th = (s + rng.uniform(-0.25, 0.25)) / segs * math.tau
            p = hull_pt(th, max(0.0, h))
            p.y = h
            row.append(p)
        rows.append(row)
    for k in range(len(rows) - 1):
        for s in range(segs):
            q = [rows[k][s], rows[k][(s + 1) % segs], rows[k + 1][(s + 1) % segs], rows[k + 1][s]]
            mid = sum(q, Vector()) / 4
            c = mask(mix(GRAPHITE, STEEL, 0.45 + 0.3 * rng.random()), 0.0)
            ref = mid - hull_c(mid.y) - V(0, mid.y, 0) + V(0, 30, 0)
            uv = [((s + (1 if i in (1, 2) else 0)) / segs * 20.0, -p.y / TILE) for i, p in enumerate(q)]
            face_out(m, [q[0], q[1], q[2]], c, ref, [uv[0], uv[1], uv[2]])
            face_out(m, [q[0], q[2], q[3]], c, ref, [uv[0], uv[2], uv[3]])
    # the main shaft's mouth: a short lip in and a black throat
    top = rows[-1]
    ct = sum(top, Vector()) / segs
    inner = [ct + (p - ct) * HOLE_K + V(0, -14, 0) for p in top]
    for s in range(segs):
        q = [top[s], top[(s + 1) % segs], inner[(s + 1) % segs], inner[s]]
        face_out(m, q, mask(GRAPHITE_D, 0.0), V(0, 1, 0), [(p.x / TILE, p.z / TILE) for p in q])
    face_out(m, list(inner), mask(BLACK, 0.0), V(0, 1, 0), [(p.x / TILE, p.z / TILE) for p in inner])


def folded_slab(m, C, U, Vv, N, L_, W, T, outline, fold, v0, tone, under=True, sides=True, dust=0.0, uvo=(0.0, 0.0), edge=0.68, kinds=(1.0, 0.5, 0.0)):
    """A thick angular slab: an irregular outline (non-right angles: skewed, jittered) in its U-V plane, FOLDED along
    the line v = v0 (both halves bent by `fold` toward N: a chevron, ridge or trough), extruded T back along -N.
    Faces: the two top halves (lit unevenly), the edges (brighter: the reference's catch-lights), the underside
    (graphite). UVs: the plate's own (u, v) in metres / TILE plus its offset uvo (the texture's strata run along U);
    the edges unrolled along the outline. Vertex alpha is the face's kind for hive_monument.gdshader: 1 a face,
    0.5 an edge (chipped, bright), 0 an underside (grime)."""
    # split the outline at the fold line
    pts2 = []
    n = len(outline)
    for i in range(n):
        a, b = outline[i], outline[(i + 1) % n]
        pts2.append(a)
        wa, wb = a[1] - v0, b[1] - v0
        if (wa > 0) != (wb > 0) and abs(wb - wa) > 1e-6:
            t = wa / (wa - wb)
            pts2.append((a[0] + (b[0] - a[0]) * t, v0))

    def to3(uv):
        u, v = uv
        w = v - v0
        return C + U * u + Vv * (v0 + w * math.cos(fold)) + N * (abs(w) * math.sin(fold))
    top = [to3(p) for p in pts2]
    bot = [p - N * T for p in top]
    ia = [i for i, p in enumerate(pts2) if p[1] - v0 >= -1e-6]
    ib = [i for i, p in enumerate(pts2) if p[1] - v0 <= 1e-6]

    def chain(idx):  # the half's points in outline order, starting after a gap (contiguous round the loop)
        if len(idx) < 3:
            return []
        s = set(idx)
        start = next((i for i in idx if (i - 1) % len(pts2) not in s), idx[0])
        out = []
        i = start
        while i in s and len(out) < len(pts2):
            out.append(i)
            i = (i + 1) % len(pts2)
        return out
    col_e = mix(tone, SILVER_HI, edge)  # (edge: the catch-light; the drift's cavern keeps its rock dull)
    if dust > 0:
        col_e = mix(col_e, DUST, dust)
    uvf = [(uvo[0] + p[0] / TILE, uvo[1] - p[1] / TILE) for p in pts2]
    for half, k in [(chain(ia), 0.92), (chain(ib), 1.08)]:
        if len(half) >= 3:
            c = mask(shade(tone, k), kinds[0])
            face_out(m, [top[i] for i in half], c, N, [uvf[i] for i in half])
            if under:
                face_out(m, [bot[i] for i in half], mask(UNDER, kinds[2]), -N, [uvf[i] for i in half])
    if sides:
        cc = sum(top, Vector()) / len(top)
        perim = 0.0
        for i in range(len(pts2)):
            j = (i + 1) % len(pts2)
            q = [top[i], top[j], bot[j], bot[i]]
            mid = sum(q, Vector()) / 4
            e = (top[j] - top[i]).length / TILE
            uv = [(uvo[0] + perim, uvo[1]), (uvo[0] + perim + e, uvo[1]), (uvo[0] + perim + e, uvo[1] + T / TILE),
                  (uvo[0] + perim, uvo[1] + T / TILE)]
            perim += e
            face_out(m, q, mask(shade(col_e, 0.85 if (i % 2) else 1.0), kinds[1]), mid - cc, uv)


def slab_outline(rng, L_, W, npts=5, sk=0.55):
    """An irregular, skewed outline: no right angles."""
    skew = rng.uniform(-sk, sk) + rng.choice([-1, 1]) * 0.12
    off = rng.uniform(0, math.tau)
    out = []
    for k in range(npts):
        a = off + (k + rng.uniform(-0.22, 0.22)) / npts * math.tau
        rr = rng.uniform(0.8, 1.08)
        u, v = math.cos(a) * L_ / 2 * rr, math.sin(a) * W / 2 * rr
        out.append((u + v * skew, v))
    return out


def plate_frame(n0, roll, tilt):
    """A slab's frame on the hull: U along it (rolled off the horizontal by roll), Vv across (its upper edge), N out;
    the whole turned about U by tilt (+: the upper edge lifted out, a flared scale)."""
    up = V(0, 1, 0)
    T0 = up.cross(n0)
    if T0.length < 1e-3:
        T0 = V(1, 0, 0)
    T0.normalize()
    B0 = n0.cross(T0).normalized()
    if B0.dot(up) < 0:
        B0 = -B0
    U = (T0 * math.cos(roll) + B0 * math.sin(roll)).normalized()
    Vv = n0.cross(U).normalized()
    if Vv.dot(up) < 0:
        Vv = -Vv
    Vt = (Vv * math.cos(tilt) + n0 * math.sin(tilt)).normalized()
    Nt = (n0 * math.cos(tilt) - Vv * math.sin(tilt)).normalized()
    return U, Vt, Nt


def slab_tone(rng, h):
    r = rng.random()
    if r < 0.16:
        tone = mix(GRAPHITE, STEEL, rng.uniform(0.3, 0.7))  # (a few plates dark graphite)
    else:
        tone = mix(STEEL, SILVER, rng.uniform(0.0, 0.8))
    dust = 0.4 * max(0.0, 1.0 - h / 140.0)
    return mix(tone, DUST, dust), dust


def meridian(n):
    """Heights up the hull at equal arc length (bearing 0): (h, arc) samples, used to lay the courses."""
    hs = [k / 400 * hull_top() for k in range(401)]
    arcs = [0.0]
    for k in range(1, len(hs)):
        arcs.append(arcs[-1] + (hull_pt(0.0, hs[k]) - hull_pt(0.0, hs[k - 1])).length)
    out = []
    for c in range(n):
        target = arcs[-1] * (c + 0.5) / n
        k = next(i for i, a in enumerate(arcs) if a >= target)
        out.append(hs[k])
    return out, arcs[-1]


def slab_plan():
    """Every slab once (the same placement at every LOD): a list of dicts (kind main / detail / debris; the cap plates are "main")."""
    rng = random.Random(1616)
    plan = []
    # (phase 3d: 3b's stacked, legible courses rising up a tapering spire, with 3c's bigger plates, in between) each
    # course staggered from the one below, wandering gently round the mass (they still read as layers), its plates
    # long and near level, flared out alike within the course, slanted a little each, overlapping
    nc = 13
    courses, arc = meridian(nc)
    spacing = arc / nc
    off = rng.uniform(0, math.tau)
    for c, hc in enumerate(courses):
        hf = hc / hull_top()
        r_c = max(50.0, hull_r(hc, 0.0))
        Lm = 290.0 * (1.0 - 0.32 * hf)
        n = max(5, round(math.tau * r_c / (Lm * 0.56)))
        off += 0.5 / n * math.tau
        flare = rng.uniform(0.2, 0.42)
        m1, p1 = rng.choice([1, 2, 3]), rng.uniform(0, math.tau)
        for k in range(n):
            th = off + (k + rng.uniform(-0.15, 0.15)) / n * math.tau
            h = max(8.0, hc + spacing * (0.2 * math.sin(m1 * th + p1) + rng.uniform(-0.1, 0.1)))
            if h > hull_top() * 0.94:
                continue
            L_ = Lm * rng.uniform(0.85, 1.15)
            W = max(spacing * 1.65, L_ * rng.uniform(0.55, 0.72))
            roll = max(-0.45, min(0.45, rng.gauss(0.0, 0.16)))
            tilt = flare + rng.uniform(-0.12, 0.12) if c > 0 else rng.uniform(-0.45, 0.0)  # (the lowest course splays out)
            plan.append(dict(kind="main", th=th, h=h, L=L_, W=W, T=max(10.0, 0.12 * W), roll=roll, tilt=tilt,
                             fold=rng.uniform(0.5, 1.0) * (-1 if rng.random() < 0.8 else 1), v0=rng.uniform(-0.15, 0.15) * W,
                             outline=slab_outline(rng, L_, W, 5, 0.35), lift=rng.uniform(0.0, 0.03),
                             across=rng.random() < 0.25, tone=slab_tone(rng, h)))
    # the detail: smaller plates in the courses' joints (LOD0 only), level with them
    for k in range(70):
        hf = rng.uniform(0.0, 0.92)
        h = hf * hull_top()
        th = rng.uniform(0, math.tau)
        L_ = rng.uniform(95.0, 160.0) * (1.0 - 0.3 * hf)
        W = L_ * rng.uniform(0.45, 0.65)
        plan.append(dict(kind="detail", th=th, h=h, L=L_, W=W, T=max(8.0, 0.12 * W), roll=rng.gauss(0.0, 0.18),
                         tilt=rng.uniform(0.25, 0.55), fold=-rng.uniform(0.4, 0.95), v0=rng.uniform(-0.15, 0.15) * W,
                         outline=slab_outline(rng, L_, W, 5, 0.45), lift=rng.uniform(0.08, 0.18), across=rng.random() < 0.3,
                         tone=slab_tone(rng, h)))
    # the cap: the top a rough, lopsided heap of broad plates round the main shaft's mouth, heaved up at odd angles
    # (no spikes: broad, thick, slanted)
    for k in range(18):
        th = (k + rng.uniform(-0.3, 0.3)) / 18 * math.tau
        h = hull_top() * (rng.uniform(0.86, 0.95) if k % 2 else rng.uniform(0.95, 0.995))
        L_ = rng.uniform(220.0, 320.0)
        W = L_ * rng.uniform(0.6, 0.8)
        plan.append(dict(kind="main", th=th, h=h, L=L_, W=W, T=max(12.0, 0.12 * W), roll=rng.gauss(0.0, 0.5),
                         tilt=rng.uniform(-0.55, 0.15), fold=-rng.uniform(0.35, 0.8), v0=rng.uniform(-0.15, 0.15) * W,
                         outline=slab_outline(rng, L_, W, 5, 0.45), lift=rng.uniform(0.02, 0.1), across=rng.random() < 0.4,
                         tone=slab_tone(rng, h)))
    # the debris: slabs shed round the foot, lying tilted on the floor, half sunk
    for k in range(11):
        th = rng.uniform(0, math.tau)
        L_ = rng.uniform(80.0, 170.0)
        W = L_ * rng.uniform(0.4, 0.7)
        plan.append(dict(kind="debris", th=th, d=R0 * rng.uniform(1.02, 1.3), L=L_, W=W, T=max(5.0, 0.09 * W),
                         yaw=rng.uniform(0, math.tau), tilt=rng.uniform(0.25, 0.75), fold=rng.uniform(0.2, 0.8),
                         v0=0.0, outline=slab_outline(rng, L_, W, 5), tone=slab_tone(rng, 0.0), big=L_ > 95))
    # the shards: slabs flung out over the bowl's floor and slope (the reference's dark fragments), kept off the
    # trenches (hive_site turns the mesh by the monument's yaw: a mesh bearing is the world's minus the yaw)
    trench = [float(b) for b in CR["trenches"]["th"]]
    for g in ZONE["hive"]["gates"]:
        if math.hypot(g["c"][0], g["c"][1]) < float(CR["apron_r"]) * 0.75:
            trench.append(math.degrees(math.atan2(g["c"][0], -g["c"][1])) % 360.0)
    n = 0
    while n < 26:
        thw = rng.uniform(0, 360.0)
        if any(abs((thw - t + 180.0) % 360.0 - 180.0) < 9.0 for t in trench):
            continue
        n += 1
        d = rng.uniform(1.4, 2.9) * R0
        L_ = rng.uniform(60.0, 150.0)
        W = L_ * rng.uniform(0.4, 0.7)
        tilt = rng.uniform(0.2, 0.7)
        plan.append(dict(kind="debris", th=math.radians(thw - YAW), d=d, y=bowl_y(d, math.radians(thw)) - 2.0, L=L_, W=W,
                         T=max(5.0, 0.09 * W), yaw=rng.uniform(0, math.tau), tilt=tilt, fold=rng.uniform(0.2, 0.8),
                         v0=0.0, outline=slab_outline(rng, L_, W, 5), tone=(mix(GRAPHITE, STEEL, rng.uniform(0.1, 0.55)), 0.0),
                         big=L_ > 95))
    return plan


def bowl_y(d, th):
    """The crater bowl's height over its floor at d m out on world bearing th: tools/gen_hive.gd's profile without its
    grooves and churn (the shards sink a few metres to cover them)."""
    sect = 0.6 * math.sin(3.0 * th + 1.1) + 0.4 * math.sin(5.0 * th + 2.3)
    rim_h = float(CR["rim_h"]) * (1.0 + float(CR["rim_var"]) * sect)
    k = min(1.0, max(0.0, (d - float(CR["floor_r"])) / (float(CR["rim_r"]) - float(CR["floor_r"]))))
    lip = float(CR["lip_h"]) * math.exp(-((d - float(CR["rim_r"])) / float(CR["lip_w"])) ** 2) * (1.0 + 0.3 * sect)
    return (rim_h - float(CR["floor_h"])) * k ** float(CR["bowl_p"]) + lip


def place(m, s, lod):
    under = lod == 0
    sides = lod < 2
    tone, dust = s["tone"]
    if s["kind"] == "debris":
        rd = radial(s["th"])
        C = rd * s["d"] + V(0, s.get("y", 0.0) - (0.12 if "y" in s else 0.25) * s["W"] * math.sin(s["tilt"]), 0)
        U0 = V(math.cos(s["yaw"]), 0, math.sin(s["yaw"]))
        Vh = V(0, 1, 0).cross(U0).normalized()
        Vv = (Vh * math.cos(s["tilt"]) + V(0, 1, 0) * math.sin(s["tilt"])).normalized()
        N = U0.cross(Vv).normalized()
        if N.y < 0:
            N = -N
        folded_slab(m, C, U0, Vv, N, s["L"], s["W"], s["T"], s["outline"], s["fold"], 0.0, tone, under, sides, dust,
                    s["uvo"])
        return
    n0 = hull_n(s["th"], s["h"])
    U, Vt, Nt = plate_frame(n0, s["roll"], s["tilt"])
    if s.get("across"):  # (folded across: the fold line runs up the plate, a chevron in plan, ridge out)
        U, Vt = Vt, U
        s = dict(s, L=s["W"], W=s["L"], outline=[(v, u) for u, v in s["outline"]], v0=s["v0"] * s["L"] / max(1.0, s["W"]), fold=-abs(s["fold"]))
    base = hull_pt(s["th"], s["h"])
    off = 0.5 * math.sin(max(0.0, s["tilt"])) * s["W"] / 2 + s["T"] * 0.6 + s["lift"] * s["W"]
    C = base + n0 * off
    folded_slab(m, C, U, Vt, Nt, s["L"], s["W"], s["T"], s["outline"], s["fold"], s["v0"], tone, under, sides, dust,
                s["uvo"])


PLAN = None


def monument(lod):
    m = L.Model("monument_lod%d" % lod)
    hull(m, lod)
    for s in PLAN:
        k = s["kind"]
        if k == "detail" and lod > 0:
            continue
        if k == "debris" and (lod == 2 or (lod == 1 and not s["big"])):
            continue
        place(m, s, lod)
    return m



# --- a gate (unit size) ----------------------------------------------------------------------------------------------

def gate(lod):
    """The surface mouth of a drift: a bored funnel (r 1 at the rim, down GD at r 0.3) with machined rib rings down
    its lining, but USED: one side of the lip broken down into a ramp of churned rock where the columns pour out
    (the ramp faces the mesh's +z, south before hive_site's yaw), spoil heaped round the collar, the teeth grown in
    clusters and some snapped off, soot and scorch blotting the collar and the lip from the fighting."""
    rng = random.Random(55 + lod)
    m = L.Model("gate_lod%d" % lod)
    segs = [36, 18][lod]
    nt = [14, 6][lod]
    ramp_th = math.pi  # (the ramp's bearing: +z)

    def ramp_k(th):  # 1 on the ramp's axis, 0 a third of the way round
        d = abs((th - ramp_th + math.pi) % math.tau - math.pi)
        return max(0.0, 1.0 - d / 0.75) ** 1.5

    def scorch(th, r):  # deterministic soot blotches (a few sectors, heavier near the lip)
        v = 0.5 + 0.5 * math.sin(th * 3.0 + 1.3) * math.sin(th * 7.0 + 0.4)
        return max(0.0, v - 0.35) * 1.6 * (1.0 if r < 1.2 else 0.6)

    prof = [(1.3, 0.02), (1.1, 0.10), (1.0, 0.11), (0.92, 0.05)]
    # (2026-11-17, the Developer, HIVE BEACH: "clipping here, no texture", "collision needs fixing here": the lining's
    # cone and its floor hung 15-37 m over the funnel gen_hive carves into the ground, which is what a TSF stands on: it
    # walked in under them. Now the collar and the lip only, then a skirt sunk into the carved wall; the ground's funnel,
    # textured, is the lining and its solid floor.)
    prof.append((0.86, -0.3))
    rings = []
    for ri, (r, h) in enumerate(prof):
        row = []
        for s in range(segs):
            th = s / segs * math.tau
            rk = ramp_k(th)
            rr, hh = r, h
            if ri <= 3:  # the collar and the lip: broken down on the ramp's side, lumpy elsewhere
                hh = h * (1.0 - 0.85 * rk) + rng.uniform(-0.012, 0.02)
                rr = r + 0.12 * rk * (1.3 - r) + rng.uniform(-0.02, 0.02)
            elif rk > 0.0 and h > -GD * 0.6:  # the upper lining on the ramp's side: a slope of rubble, not a ring
                hh = h * (1.0 - 0.35 * rk)
            row.append(V(math.sin(th) * rr, hh, -math.cos(th) * rr))
        rings.append(row)
    for k in range(len(rings) - 1):
        depth = -prof[k + 1][1] / (GD + 0.12)
        for s in range(segs):
            th = (s + 0.5) / segs * math.tau
            if k < 3:
                col = mix(ROCK, ROCK_D, 0.25 + 0.3 * rng.random())
            else:
                col = mix(mix(ROCK, GRAPHITE, 0.5), BLACK, max(0.0, depth) ** 1.6)
                if lod == 0 and k % 2 == 0 and ramp_k(th) < 0.3 and (s * 5 + k) % 7 != 0:
                    col = shade(col, 1.35)  # (the rib's lit face; a few sectors broken out)
            col = mix(col, SOOT, min(0.85, scorch(th, prof[k][0])))
            q = [rings[k][s], rings[k][(s + 1) % segs], rings[k + 1][(s + 1) % segs], rings[k + 1][s]]
            mid = sum(q, Vector()) / 4
            ref = V(0, 1, 0) + V(-mid.x, 0, -mid.z) * 1.5 if k >= 3 else V(0, 1, 0)
            face_out(m, [q[0], q[1], q[2]], shade(col, rng.uniform(0.9, 1.08)), ref)
            face_out(m, [q[0], q[2], q[3]], shade(col, rng.uniform(0.9, 1.08)), ref)
    # the teeth: in clusters (grown), none on the ramp, some snapped off short
    n_cl = [6, 4][lod]
    for c in range(n_cl):
        th0 = (c + 0.5) / n_cl * math.tau + rng.uniform(-0.25, 0.25)
        for k in range([4, 2][lod]):
            th = th0 + rng.uniform(-0.22, 0.22)
            if ramp_k(th) > 0.05:
                continue
            rd, tg = radial(th), tangent(th)
            base = rd * rng.uniform(1.0, 1.08) + V(0, 0.03, 0)
            d = (rd * rng.uniform(0.3, 0.8) + V(0, 1, 0) + tg * rng.uniform(-0.3, 0.3)).normalized()
            Ln = rng.uniform(0.18, 0.42) * (0.4 if rng.random() < 0.3 else 1.0)
            col = mix(ASH, BONE, rng.uniform(0.2, 0.9))
            col = mix(col, SOOT, 0.6 * min(1.0, scorch(th, 1.0)))
            shard(m, base, d, tg, Ln, Ln * rng.uniform(0.3, 0.55), rng.uniform(0.04, 0.07), rng, col, 3 if lod == 0 else 2)
    # spoil: lumps of churned rock heaped round the collar, and a tongue of them down the ramp and out
    n_sp = [30, 10][lod]
    for k in range(n_sp):
        if k < n_sp // 2:
            th = ramp_th + rng.gauss(0, 0.35)
            dist = rng.uniform(0.75, 1.9)
            y = 0.05 if dist > 1.0 else -GD * 0.35 * (1.0 - dist) / 0.25
        else:
            th = rng.uniform(0, math.tau)
            dist = rng.uniform(1.1, 1.5)
            y = 0.05
        c = radial(th) * dist + V(0, y, 0)
        col = mix(ROCK, ROCK_D, rng.random())
        rock(m, c, rng.uniform(0.035, 0.1), rng, mix(col, SOOT, 0.5 * scorch(th, dist)))
    return m


def rock(m, c, s, rng, col):
    """A low lump: an octahedron, squashed and jittered."""
    pts = [V(s, 0, 0), V(-s, 0, 0), V(0, s * 0.7, 0), V(0, -s * 0.5, 0), V(0, 0, s), V(0, 0, -s)]
    pts = [c + p * rng.uniform(0.75, 1.25) for p in pts]
    faces = [(0, 2, 4), (4, 2, 1), (1, 2, 5), (5, 2, 0), (0, 4, 3), (4, 1, 3), (1, 5, 3), (5, 0, 3)]
    for f in faces:
        q = [pts[i] for i in f]
        face_out(m, q, shade(col, rng.uniform(0.85, 1.15)), sum(q, Vector()) / 3 - c)


# --- the slabs' texture ----------------------------------------------------------------------------------------------

TEX_N = 1024


def _pnoise(rs, n, scale):
    """Tileable smooth noise, 0..1: white noise blurred (periodic, by FFT) to ~scale texels."""
    import numpy as np
    w = rs.rand(n, n)
    f = np.fft.fftfreq(n)
    fx, fy = np.meshgrid(f, f)
    g = np.exp(-(fx ** 2 + fy ** 2) * (math.pi * scale) ** 2 / 2.0)
    out = np.real(np.fft.ifft2(np.fft.fft2(w) * g))
    out -= out.min()
    return out / max(1e-9, out.max())


def _save(path, arr):
    """arr: (n, n, 4) float 0..1, top row first: an 8-bit PNG, no colour management (the values are data)."""
    import numpy as np
    n = arr.shape[0]
    img = bpy.data.images.new(os.path.basename(path), n, n, alpha=True, float_buffer=False)
    img.colorspace_settings.name = "Non-Color"
    img.pixels.foreach_set(np.ascontiguousarray(arr[::-1]).astype(np.float32).ravel())
    img.filepath_raw = path
    img.file_format = "PNG"
    img.save()
    bpy.data.images.remove(img)


def author_textures():
    """The slabs' tiling texture (hive_monument.gdshader), authored here so it is reproducible. Two 1024 maps, each a
    TILE m square of plate surface; the strata run along u (the plate's length):
      hive_slab_detail.png  R tone (mineral grain, broad bands, the strata's dark lines), G where dust and grime
                            collect (blotchy), B the chips (where an edge is broken bright), A roughness
      hive_slab_normal.png  the strata's grooves and the grain as a normal map (OpenGL, +y up)"""
    import numpy as np
    n = TEX_N
    rs = np.random.RandomState(1998)
    y = np.arange(n)[:, None] * np.ones((1, n))
    grain = 0.55 * _pnoise(rs, n, 1.2) + 0.45 * _pnoise(rs, n, 3.0)
    mott = _pnoise(rs, n, 40.0)
    warp = (_pnoise(rs, n, 90.0) - 0.5) * 70.0 + (_pnoise(rs, n, 14.0) - 0.5) * 6.0
    v = (y + warp) / n * math.tau
    lines = np.zeros((n, n))
    for k, w, sh in [(9, 0.55, 0.985), (17, 0.4, 0.99), (31, 0.35, 0.993), (53, 0.25, 0.995)]:
        ph = rs.uniform(0, math.tau)
        lines += w * np.clip((np.sin(k * v + ph) - sh) / (1.0 - sh), 0.0, 1.0) * (0.5 + _pnoise(rs, n, 60.0))
    lines = np.clip(lines, 0.0, 1.0)
    bands = 0.5 + 0.5 * np.sin(4 * v + 1.3) * np.sin(7 * v + 0.2)
    tone = np.clip(0.62 + 0.22 * (grain - 0.5) + 0.12 * (bands - 0.5) + 0.15 * (mott - 0.5) - 0.45 * lines, 0.0, 1.0)
    dust = np.clip((_pnoise(rs, n, 22.0) * 0.7 + _pnoise(rs, n, 5.0) * 0.3 - 0.35) * 2.2, 0.0, 1.0)
    chips = np.clip((_pnoise(rs, n, 6.0) - 0.55) * 4.0, 0.0, 1.0)
    rough = np.clip(0.35 + 0.35 * mott + 0.2 * lines + 0.1 * grain, 0.0, 1.0)
    det = np.stack([tone, dust, chips, rough], axis=2)
    _save(os.path.join(OUT, "hive_slab_detail.png"), det)
    h = 0.5 * grain + 0.25 * bands - 1.4 * lines
    dx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * 2.2
    dy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * 2.2
    nz = np.ones_like(h)
    ln = np.sqrt(dx * dx + dy * dy + nz)
    nrm = np.stack([0.5 - 0.5 * dx / ln, 0.5 + 0.5 * dy / ln, 0.5 + 0.5 * nz / ln, np.ones_like(h)], axis=2)
    _save(os.path.join(OUT, "hive_slab_normal.png"), nrm)
    print("  textures: hive_slab_detail.png, hive_slab_normal.png (%d x %d)" % (n, n))


# --- build ----------------------------------------------------------------------------------------------------------

def main():
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    global PLAN
    for ob in list(bpy.data.objects):
        bpy.data.objects.remove(ob)
    check_core()
    author_textures()
    PLAN = slab_plan()
    urng = random.Random(4242)
    for sl in PLAN:  # (each slab its own patch of the tiling texture)
        sl["uvo"] = (urng.random() * 8.0, urng.random() * 8.0)
    print("  slabs: %s" % {k: sum(1 for s in PLAN if s["kind"] == k) for k in ("main", "detail", "debris")})
    mons = [monument(k) for k in range(3)]
    gates = [gate(k) for k in range(2)]
    for m in mons + gates:
        print("  %-14s %6d tris" % (m.name, m.tris()))
    ys = [p.y for f in mons[0].faces for p in f[0]]
    xs = [math.hypot(p.x, p.z) for f in mons[0].faces for p in f[0] if p.y > 0.0]
    print("  monument: summit %.0f m over the floor, %.0f m across at most" % (max(ys), 2 * max(xs)))
    obs_m = [m.build() for m in mons]
    obs_g = [m.build() for m in gates]
    os.makedirs(os.path.join(OUT, "src"), exist_ok=True)
    L.export(obs_m, os.path.join(OUT, "hive_monument.glb"))
    L.export(obs_g, os.path.join(OUT, "hive_gate.glb"))
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, "src", "hive_kit.blend"))
    print("HIVE KIT exported to", OUT)
    for a in args:
        if a.startswith("render="):
            render(obs_m, obs_g, a[7:])


def render(obs_m, obs_g, out):
    """Look-dev stills to the folder out: the monument lit by a low sun over a tan ground disc (EEVEE, vertex colours
    through a metallic-ish material, like hive_mineral.gdshader), and the gate (Workbench)."""
    os.makedirs(out, exist_ok=True)
    sc = bpy.context.scene
    mat = bpy.data.materials.new("lookdev")
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    attr = nt.nodes.new("ShaderNodeVertexColor")
    attr.layer_name = "Col"
    det = nt.nodes.new("ShaderNodeTexImage")  # (the slab texture's tone, roughly as the game's shader uses it)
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
    nimg = nt.nodes.new("ShaderNodeTexImage")
    nimg.image = bpy.data.images.load(os.path.join(OUT, "hive_slab_normal.png"))
    nimg.image.colorspace_settings.name = "Non-Color"
    nmap = nt.nodes.new("ShaderNodeNormalMap")
    nt.links.new(nimg.outputs["Color"], nmap.inputs["Color"])
    nt.links.new(nmap.outputs["Normal"], bsdf.inputs["Normal"])
    bsdf.inputs["Metallic"].default_value = 0.45
    bsdf.inputs["Roughness"].default_value = 0.38
    for ob in obs_m + obs_g:
        ob.data.materials.append(mat)
    gm = bpy.data.materials.new("ground")
    gm.use_nodes = True
    gm.node_tree.nodes.get("Principled BSDF").inputs["Base Color"].default_value = (0.42, 0.32, 0.20, 1)
    gm.node_tree.nodes.get("Principled BSDF").inputs["Roughness"].default_value = 0.95
    gnd = L.Model("lookdev_ground")  # (the crater bowl's profile, bowl_y, without its grooves)
    rs = [0.0, 500.0, 760.0] + [760.0 + k * 99.0 for k in range(1, 11)] + [1900.0, 2300.0, 2900.0]
    for i in range(len(rs) - 1):
        for k in range(72):
            a0, a1 = k / 72 * math.tau, (k + 1) / 72 * math.tau
            q = [radial(a) * r + V(0, bowl_y(r, a + math.radians(YAW)) - 3.0, 0) for r, a in
                 [(rs[i], a0), (rs[i + 1], a0), (rs[i + 1], a1), (rs[i], a1)]]
            face_out(gnd, q, (0.42, 0.32, 0.2), V(0, 1, 0))
    ground = gnd.build()
    ground.data.materials.append(gm)
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
    sun.data.energy = 4.5
    sun.data.angle = math.radians(2.0)
    sun.rotation_euler = (math.radians(62), 0, math.radians(-115))  # (low, from the left of the main view)
    sc.collection.objects.link(sun)
    sc.world = bpy.data.worlds.new("w") if sc.world is None else sc.world
    sc.world.use_nodes = True
    sc.world.node_tree.nodes["Background"].inputs[0].default_value = (0.55, 0.5, 0.44, 1)
    sc.world.node_tree.nodes["Background"].inputs[1].default_value = 0.6
    sc.render.engine = "BLENDER_EEVEE"
    sc.view_settings.view_transform = "Standard"
    sc.render.resolution_x = 1200
    sc.render.resolution_y = 800
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    sc.collection.objects.link(cam)
    sc.camera = cam
    cam.data.clip_end = 30000

    def shot(name, show, loc, target, lens=35):
        for ob in obs_m + obs_g:
            ob.hide_render = ob not in show
        cam.location = loc
        d = Vector(target) - Vector(loc)
        cam.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()
        cam.data.lens = lens
        sc.render.filepath = os.path.join(out, name + ".png")
        bpy.ops.render.render(write_still=True)
    # (Blender frame: z up; the model's Godot -z north is Blender +y)
    shot("monument_ref_angle", [obs_m[0]], (-2100, -2600, 1650), (0, 0, 400), 50)  # (the reference's high oblique)
    shot("monument_close", [obs_m[0]], (-700, -900, 450), (0, 0, 380), 40)  # (close: the texture)
    for k in range(3):
        shot("monument_lod%d" % k, [obs_m[k]], (2900, -2500, 700), (0, 0, 480), 38)
    shot("monument_lod0_low", [obs_m[0]], (1500, -1300, 40), (0, 0, 380), 28)
    shot("monument_lod0_top", [obs_m[0]], (600, -500, 1900), (0, 0, 600), 35)
    ground.hide_render = True
    sc.render.engine = "BLENDER_WORKBENCH"
    sc.display.shading.light = "STUDIO"
    sc.display.shading.color_type = "VERTEX"
    sc.render.resolution_x = 1280
    sc.render.resolution_y = 900
    shot("gate_lod0", [obs_g[0]], (0.8, -3.0, 1.8), (0, 0, -0.2), 30)


if __name__ == "__main__":  # (tools/blender/hive_drift.py imports the kit's plates)
    main()
