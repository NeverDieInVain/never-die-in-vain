"""THE HIVE'S TUNNEL KIT (docs/maps/hive_tunnels.md): the modular pieces of the stab (the drifts, their bends, the
junction chambers, the vertical chambers, a processing hall, the shafts, the sleeper-drift skin and the gate mouth seen
from inside), modelled here and exported for scripts/hive_tunnels.gd. Only their PLACEMENT is generated
(tools/gen_hive_tunnels.py reads the manifest this writes); every surface is modelled here.

  blender -b --factory-startup --python tools/blender/hive_tunnel_kit.py               build + export
  blender -b --factory-startup --python tools/blender/hive_tunnel_kit.py -- render=DIR  ...and look-dev renders

Out:
  assets/hive/hive_tunnel_kit.glb    every piece, "<piece>_<tier>_lod<n>" (the drift in four variants, drift_v0..v3)
  assets/hive/hive_tunnel_kit.json   the manifest: each piece's ports, collision volumes, solids and lights (unit
                                     space), its tiers and LODs and triangle counts
  assets/hive/src/hive_tunnel_kit.blend

UNIT SPACE: every piece is built for a bore of RADIUS 1 (the placement scales it by the drift's radius in metres, 27 at
the g05 gate: the throat of the surface gate, 0.3 x its 90 m mouth). The bore's section: roughly a circle with a floor
chord 0.6 below its centre (the floor 1.6 wide, the crown ~1.6 over it). A piece's origin is the FLOOR CENTRE of its
entry port; it heads -z (Godot frame: x right, y up, -z forward). A port: its floor centre and its outward heading.
Ports are all on the 7.5-degree lattice the generator turns pieces on, so a tunnel joins any port to any other with
wedges (7.5-degree level bend pieces) and one straight run of drift modules.

NOTHING SYMMETRIC, NOTHING STRAIGHT (the Developer, round 2):
  the sections   lopsided: low harmonics of the angle round the bore, drifting along it, so no two sections match and
                 none is a circle. Every piece's END ring is the same fixed irregular END profile (even left-right, so
                 mirrored pieces still meet it): the joints are seamless, the sections between are free.
  the ribs       unevenly spaced, each tilted at its own angle across the bore, of uneven depth round it (some fading out
                 on one side): never concentric rings.
  the drifts     the drift module comes in four variants whose centre line wanders sideways and a little up and down
                 between its ends (the ends on the line): a run of modules meanders.
  the chambers   walls bulging out unevenly, rib rows tilted, the dome's crown off centre; the hall's vault bulges
                 one-sidedly, its arches lean, its columns stand where they grew (no mirrored pairs), its spindle off
                 centre and leaning.
  the floors     rough and earthy: broken, uneven ground of dirt and rubble (earthy browns through the rock), lumps of
                 spoil, never a smooth walkway; within ~1 m of the flat floor the game walks on (Terrain.ground).
The collision (manifest "rw": the walls' radius for a machine) is drawn in from the bore's radius so the bulges and
wander never put a wall inside the free space the game allows.

THE DEPTH GRADIENT (the Developer, 2026-10-24): bare rock at the gates, more refined and alien the deeper in. Three
TIERS of every bore piece:
  outer   rough bored rock: spalled, tool scars, rock browns and greys, no ribs
  mid     machined: tilted rib rings, graphite and ash
  inner   grown ceramic: deep bone-white ribs, faceted plates between them, crystalline mineral seams
The hall, the vertical chambers and the shafts exist in the inner tier only; the main shaft is the most alien.
NO GLOW (the Developer, round 2: no green, nothing emissive that reads as sci-fi lighting): UV2.x marks the
crystalline / ceramic faces for the shader's MINERAL SHINE (a cool specular sheen that catches the TSF's lamps); UV2.y
is self-lit, used only for the daylight through the gate's mouth.
"""
import json
import math
import os
import sys

import bpy
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import lowpoly_lib as L  # noqa: E402
from lowpoly_lib import V, srgb, newell  # noqa: E402

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "assets", "hive")
ZONE = json.load(open(os.path.join(ROOT, "data", "zones", "hive.json"), encoding="utf8"))
GD = float(ZONE["hive"]["gate_depth"])

CY = 0.6  # the bore's centre over its floor
FX = 0.8  # the floor's half-width
LP = 1.5  # a straight drift module's length
RC = 3.0  # the wedges' centre-line radius
WEDGE = 7.5  # degrees a wedge turns
LW = RC * math.radians(WEDGE)
TIERS = ["outer", "mid", "inner"]
RW = 0.72  # the bores' wall radius for collision (x the bore's): inside every bulge and wander
PHI_MAX = math.pi / 2 + math.atan2(CY, FX)  # the wall's angle from the crown at the floor's edge (126.87 deg)
# the four drift variants' wander (sideways a1 * sin(pi t) + a2 * sin(2 pi t), up av * sin(pi t)), x the bore's radius
WANDER = [(0.13, 0.03, 0.02), (-0.09, 0.06, -0.015), (0.05, -0.09, 0.025), (-0.14, -0.02, -0.02)]

C = lambda *c: srgb(c)
ROCK = [C(0.36, 0.33, 0.29), C(0.30, 0.28, 0.25), C(0.41, 0.37, 0.32), C(0.27, 0.25, 0.23), C(0.33, 0.31, 0.28)]
EARTH = [C(0.37, 0.29, 0.21), C(0.30, 0.24, 0.18), C(0.43, 0.35, 0.26), C(0.25, 0.21, 0.17), C(0.34, 0.30, 0.25)]
SCAR = C(0.19, 0.18, 0.17)
ROCK_MEAN = C(0.335, 0.31, 0.275)
EARTH_MEAN = C(0.34, 0.285, 0.22)
WALL_I = C(0.52, 0.51, 0.48)  # (the inner tier's walls: ceramic between bone and graphite; the plates are the texture's)
GRAPHITE = C(0.15, 0.15, 0.16)
GRAPHITE_L = C(0.24, 0.24, 0.245)
ASH = C(0.42, 0.42, 0.41)
BONE = C(0.66, 0.65, 0.60)
BONE_B = C(0.76, 0.75, 0.70)
MINERAL = C(0.56, 0.58, 0.60)  # (the crystalline seams: cool grey; the shader gives them the shine)
PLATE_D = C(0.36, 0.36, 0.345)  # (round 3: closer to the bone: the texture's plates carry the pattern)
BLACK = (0.0, 0.0, 0.0)
SKY = C(0.78, 0.74, 0.66)


def mix(a, b, t):
    return tuple(a[i] + (b[i] - a[i]) * t for i in range(3))


def shade(c, k):
    return tuple(min(1.0, x * k) for x in c)


def smooth(e0, e1, x):
    t = min(1.0, max(0.0, (x - e0) / (e1 - e0)))
    return t * t * (3 - 2 * t)


def hsh(*a):
    """A deterministic 0..1 hash."""
    x = math.sin(sum(v * k for v, k in zip(a, (12.9898, 78.233, 37.719, 4.581, 91.17)))) * 43758.5453
    return x - math.floor(x)


def face_to(m, pts, col, ref, shine=0.0, lit=0.0, smooth_=True, node=0.0):
    """A face whose normal points along ref (flipped if it doesn't). shine: UV2.x (the mineral shine); lit: UV2.y
    (self-lit: the daylight through the gate's mouth)."""
    if newell(pts).dot(ref) < 0:
        pts = list(reversed(pts))
    m.face(pts, uvs=[(node, 0.0)] * len(pts), col=col, uv2=(shine, lit), smooth=smooth_)


def heading(yaw_deg):
    a = math.radians(yaw_deg)
    return V(-math.sin(a), 0, -math.cos(a))


def right_of(yaw_deg):
    a = math.radians(yaw_deg)
    return V(math.cos(a), 0, -math.sin(a))


def earth_col(tier, i, j, seed):
    """The floor's ground: dirt and rubble, earthy browns through the rock; deeper, through graphite and ash."""
    c = EARTH_MEAN  # (round 4: one tone; the broad shifts are the tone pass's, the grain the texture's)
    if tier == "mid":
        c = mix(c, GRAPHITE_L, 0.35)
    elif tier == "inner":
        c = mix(c, PLATE_D, 0.45)
    return c


def rock(m, c, s, col, seed, flat=0.7):
    """A lump of spoil on the floor: a squashed, jittered octahedron, its foot sunk a little."""
    pts = [V(s, 0, 0), V(-s, 0, 0), V(0, s * flat, 0), V(0, -s * 0.3, 0), V(0, 0, s), V(0, 0, -s)]
    pts = [c + V(p.x * (0.7 + 0.6 * hsh(k, seed)), p.y * (0.7 + 0.6 * hsh(seed, k)), p.z * (0.7 + 0.6 * hsh(k, seed, 2))) for k, p in enumerate(pts)]
    faces = [(0, 2, 4), (4, 2, 1), (1, 2, 5), (5, 2, 0), (0, 4, 3), (4, 1, 3), (1, 5, 3), (5, 0, 3)]
    for f in faces[:4]:
        q = [pts[i] for i in f]
        face_to(m, q, shade(col, 0.85 + 0.3 * hsh(f[0], seed)), sum(q, Vector()) / 3 - c)


# --- the bore's section -----------------------------------------------------------------------------------------------

def profile(lod):
    """The section going round: the floor left to right, then the arc up the right wall, over the crown and down the
    left wall. [(x, y over the floor, is_floor, phi: the angle from the crown, + to the right)]."""
    fx = [-0.8, -0.62, -0.42, -0.2, 0.0, 0.2, 0.42, 0.62, 0.8] if lod == 0 else [-0.8, 0.0, 0.8]
    n_arc = 22 if lod == 0 else 10
    a0 = math.atan2(-CY, FX)
    a1 = math.pi - a0
    pts = [(x, 0.0, True, 0.0) for x in fx]
    for k in range(1, n_arc):
        a = a0 + (a1 - a0) * k / n_arc
        pts.append((math.cos(a), CY + math.sin(a), False, math.pi / 2 - a))
    return pts


def edge_w(phi):
    """0 at the floor's edges (the wall meets the floor there, fixed) .. 1 up the wall."""
    return smooth(0.0, 0.45, PHI_MAX - abs(phi))


def end_dr(phi):
    """The END profile every piece's end rings share: irregular (a flattened, sagging crown, a pinched shoulder) but
    even left-right, so mirrored pieces meet it too."""
    return (0.045 * math.cos(2 * phi) - 0.035 * math.cos(3 * phi) + 0.012) * edge_w(phi)


def lopsided(phi, s, seed):
    """The section's own lopsidedness between the ends: low harmonics round the bore, drifting along it."""
    return (0.085 * math.sin(phi + 1.3 * s + seed * 0.7) + 0.06 * math.sin(2 * phi - 0.9 * s + seed * 1.9)
            + 0.04 * math.sin(3 * phi + 2.1 * s + seed * 0.3)) * edge_w(phi)


def sched(tier, length, lod, seed, rib_every=0.3, rib_off=0.15):
    """The rings along a bore piece: [(s, kind, rib)]. Kinds: end, rough (outer), base / rib / plate (mid, inner); rib:
    the rib's index (its own tilt and depth), or -1. The ribs unevenly spaced."""
    if lod > 0:
        return [(0.0, "end", -1), (length, "end", -1)] if length < 1.0 else [(0.0, "end", -1), (length / 2, "base", -1), (length, "end", -1)]
    if tier == "outer":
        n = max(2, int(round(length / 0.15)))
        return [(length * k / n, "end" if k in (0, n) else "rough", -1) for k in range(n + 1)]
    # (round 3: no rhythm. Most rib places stay empty, a plain ring there for the wall's own shapes; some ribs come
    # in fused pairs; the gaps between them anything from a sliver to the whole module; a piece may have none)
    plain = "plate" if tier == "inner" else "base"
    out = [(0.0, "end", -1)]
    s = rib_off * (0.4 + 1.2 * hsh(seed, 5))
    k = 0
    while s < length - 0.07:
        r = hsh(k, seed, 51)
        if r < 0.72:
            if s - out[-1][0] > 0.07 and s < length - 0.07:
                out.append((s, plain, -1))
            s += 0.11 + 0.14 * hsh(k, seed, 53)
            k += 1
            continue
        hw = 0.03 + 0.03 * hsh(k, seed, 3)
        sk = s
        n_r = 2 if r > 0.9 else 1  # (a fused pair: two ribs as one, the same tilt)
        span = (2 * hw + 0.05) * n_r
        if sk - hw - 0.02 > out[-1][0] + 0.01 and sk + span + 0.02 < length - 0.01:
            for q in range(n_r):
                c = sk + q * (2 * hw + 0.05)
                out += [(c - hw - 0.02, "base", k), (c - hw + 0.01, "rib", k), (c + hw - 0.01, "rib", k), (c + hw + 0.02, "base", k)]
        s += span + rib_every * (0.4 + 1.3 * hsh(k, seed, 55))
        k += 1
    if length - out[-1][0] > 0.12:
        out.append(((out[-1][0] + length) / 2, plain, -1))
    out.append((length, "end", -1))
    return out


def rib_tilt(k, seed, phi):
    """How far along the bore a rib's ring is pushed at angle phi: each rib tilted its own way across the bore."""
    if k < 0:
        return 0.0
    if hsh(k, seed, 57) > 0.62:  # (a diagonal run, spiralling along the bore as it goes round)
        slope = (0.05 + 0.06 * hsh(k, seed, 59)) * (1 if hsh(k, seed, 61) > 0.5 else -1)
        return slope * phi * edge_w(phi)
    t = 0.04 + 0.045 * hsh(k, seed, 11)
    return t * math.sin(phi + hsh(k, seed, 13) * math.tau) * edge_w(phi)


def rib_depth(tier, k, seed, phi):
    """A rib's inset at angle phi: uneven round the bore, some fading out on one side."""
    d = (0.085 if tier == "inner" else 0.065) * (0.6 + 0.8 * hsh(k, seed, 17))
    d *= 0.55 + 0.45 * math.sin(phi * 1.7 + hsh(k, seed, 19) * 6.0)
    if hsh(k, seed, 23) < 0.9:  # (most are partial arcs, dying into the wall)
        a0 = -PHI_MAX + 2.0 * PHI_MAX * 0.7 * hsh(k, seed, 63)
        span = 1.0 + 2.6 * hsh(k, seed, 67)
        d *= smooth(a0, a0 + 0.4, phi) * (1.0 - smooth(a0 + span - 0.4, a0 + span, phi))
    return d * edge_w(phi)


def features(length, seed, tier):
    """A piece's own wall shapes (round 3: something between the ribs): bulges into the bore, recessed plates, ledges
    running along the wall for a stretch. [(kind, phi, s, sigma phi, sigma s, amplitude)]."""
    out = []
    for q in range(3 + int(4 * hsh(seed, 71))):
        h = hsh(q, seed, 73)
        phi = (hsh(q, seed, 75) * 2 - 1) * (PHI_MAX - 0.3)
        sc_ = length * (0.15 + 0.7 * hsh(q, seed, 77))
        if h < 0.4:  # a bulge
            out.append((phi, sc_, 0.25 + 0.3 * hsh(q, seed, 79), 0.08 + 0.12 * hsh(q, seed, 81), -0.05 - 0.04 * hsh(q, seed, 83)))
        elif h < 0.7:  # a recess or a sunken plate
            out.append((phi, sc_, 0.18 + 0.2 * hsh(q, seed, 79), 0.06 + 0.1 * hsh(q, seed, 81), 0.05 + 0.04 * hsh(q, seed, 83)))
        else:  # a ledge: a narrow band along the wall
            phi = (0.9 + 0.5 * hsh(q, seed, 85)) * (1 if hsh(q, seed, 87) > 0.5 else -1)
            out.append((phi, sc_, 0.09, 0.25 + 0.25 * hsh(q, seed, 81), -0.06 - 0.03 * hsh(q, seed, 83)))
    return out


def wall_shapes(feats, phi, s):
    d = 0.0
    for fp, fs, sp, ss, amp in feats:
        e = ((phi - fp) / sp) ** 2 + ((s - fs) / ss) ** 2
        if e < 9.0:
            d += amp * math.exp(-e)
    return d


def sweep(m, frame, length, tier, lod, seed=0, keep=None, sch=None, flat=None, wander=None, end_w=None, rubble=True, scale=None):
    """A bore piece: rings of the section along s in [0, length], frame(s) -> (o, X, Y). keep(pts, is_floor) -> bool drops
    faces (another volume's inside). flat(s): the floor's flattening (1: flat; the gate's elbow). wander(s) -> (side,
    up) offsets of the centre line (0 at the ends). end_w(s): how much of the END profile (1; the gate's throat end 0).
    scale(s): the bore's size there (the tapers: about the floor's centre)."""
    if scale is not None:
        base_frame = frame

        def frame(s):  # noqa: F811 (the frame's axes scaled: the section grows or shrinks about the floor's centre)
            o, X, Y = base_frame(s)
            k = scale(s)
            return o, X * k, Y * k
    prof = profile(lod)
    sc = sch if sch is not None else sched(tier, length, lod, seed)
    feats = features(length, seed, tier)
    n = len(prof)
    rings = []
    axes = []
    for j, (s, kind, rk) in enumerate(sc):
        win = math.sin(math.pi * min(1.0, max(0.0, s / length))) ** 0.8  # (0 at the ends: the END profile there)
        ew = 1.0 if end_w is None else end_w(s)
        row = []
        for i, (px, py, fl, phi) in enumerate(prof):
            ds = rib_tilt(rk, seed, phi) if kind in ("base", "rib") else 0.0
            ss = min(length, max(0.0, s + ds))
            o, X, Y = frame(ss)
            if wander is not None:
                ws, wu = wander(ss)
                o = o + X * ws + Y * wu
            if fl:
                f = 1.0 if flat is None else flat(ss)
                yy = py * f + (CY - math.sqrt(max(0.0, 1.0 - px * px))) * (1.0 - f)
                if lod == 0 and abs(px) < FX - 0.01 and kind != "end":
                    # rough ground: broken, uneven, within ~1 m of the flat floor
                    yy += (0.034 * (hsh(i, j, seed) - 0.45) + 0.012 * math.sin(px * 7.0 + s * 5.0 + seed)) * win * f
                row.append(o + X * px + Y * yy)
                continue
            dr = end_dr(phi) * ew
            if kind != "end":
                dr += lopsided(phi, s, seed) * win * (0.4 if lod > 0 else 1.0)
                if lod == 0:
                    dr += wall_shapes(feats, phi, s) * win * edge_w(phi)
            if kind == "rough":
                j2 = 0.6 * math.sin(i * 1.7 + s * 9.1 + seed) + 0.4 * math.sin(i * 0.53 - s * 4.3 + 1.1 + seed * 2.0)
                spall = 0.05 if hsh(i, round(s * 7), seed) > 0.9 else 0.0
                dr += (0.04 * j2 + spall) * win * edge_w(phi)
            elif kind == "rib":
                dr -= rib_depth(tier, rk, seed, phi)
            elif kind == "plate":
                dr += 0.018 * math.sin(phi * 3.7 + s * 5.3 + seed) * edge_w(phi)
            k = 1.0 + dr
            pt = o + X * (px * k) + Y * (CY + (py - CY) * k)
            if kind in ("base", "rib") and rk >= 0:
                # each rib's ring off the bore's centre its own way: never concentric with the next
                ew_ = edge_w(phi)
                pt = pt + X * (0.16 * (hsh(rk, seed, 43) - 0.5) * ew_) + Y * (0.12 * (hsh(rk, seed, 47) - 0.5) * ew_)
            row.append(pt)
        rings.append(row)
        o, X, Y = frame(s)
        axes.append((o + Y * CY, Y))
    for j in range(len(rings) - 1):
        a, b = rings[j], rings[j + 1]
        ax = (axes[j][0] + axes[j + 1][0]) / 2
        up = axes[j][1]
        for i in range(n):
            q = [a[i], a[(i + 1) % n], b[(i + 1) % n], b[i]]
            is_floor = prof[i][2] and prof[(i + 1) % n][2]
            if keep is not None and not keep(q, is_floor):
                continue
            col, shine = band_col(tier, sc[j][1], sc[j + 1][1], i, prof, j, seed)
            mid = sum(q, Vector()) / 4
            ref = up if is_floor and (flat is None or flat(sc[j][0]) > 0.5) else ax - mid
            if is_floor:  # (rough ground: two triangles, each its own facet)
                face_to(m, [q[0], q[1], q[2]], col, ref, shine)
                face_to(m, [q[0], q[2], q[3]], col, ref, shine)
            else:
                face_to(m, q, col, ref, shine)
    if lod == 0 and rubble and flat is None and tier == "inner":
        for q in range(1 + int(2.2 * hsh(seed, 101))):
            sq = length * (0.18 + 0.64 * hsh(q, seed, 103))
            phi = (hsh(q, seed, 105) * 2 - 1) * 1.7
            o, X, Y = frame(sq)
            if wander is not None:
                ws, wu = wander(sq)
                o = o + X * ws + Y * wu
            a = math.pi / 2 - phi
            n_in = -(X * math.cos(a) + Y * math.sin(a)).normalized()
            at = o + X * (0.95 * math.cos(a)) + Y * (CY + 0.95 * math.sin(a))
            if keep is not None and not keep([at, at, at], False):
                continue
            oddity(m, at, n_in, (o - frame(min(length, sq + 0.1))[0]).normalized(), seed * 7 + q)
    if lod == 0 and rubble and (flat is None):
        for k in range(int(3 + 5 * length)):  # spoil on the floor
            s = length * (0.08 + 0.84 * hsh(k, seed, 31))
            x = (hsh(k, seed, 37) * 2 - 1) * 0.68
            o, X, Y = frame(s)
            if wander is not None:
                ws, wu = wander(s)
                o = o + X * ws + Y * wu
            c = o + X * x
            if keep is not None and not keep([c, c, c], True):
                continue
            sz = 0.025 + 0.045 * hsh(k, seed, 41) ** 2
            rock(m, c, sz, earth_col(tier, k, 99, seed), seed * 100 + k)
        for k in range(1 + int(2 * hsh(seed, 89))):  # a heap of spoil against a wall
            s = length * (0.15 + 0.7 * hsh(k, seed, 91))
            side = 1 if hsh(k, seed, 93) > 0.5 else -1
            o, X, Y = frame(s)
            if wander is not None:
                ws, wu = wander(s)
                o = o + X * ws + Y * wu
            for q in range(4):
                c = o + X * (side * (0.6 + 0.12 * hsh(k, q, seed)))
                c = c + (frame(min(length, s + 0.06 * q))[0] - frame(s)[0])
                if keep is not None and not keep([c, c, c], True):
                    continue
                rock(m, c, 0.05 + 0.06 * hsh(q, k, seed), earth_col(tier, q, 77, seed), seed * 31 + k * 7 + q, flat=0.9)
    return rings


def band_col(tier, ka, kb, i, prof, j, seed):
    """A face's colour and mineral shine: tier, the kinds of its two rings, segment i, band j."""
    fa, fb = prof[i][2], prof[(i + 1) % len(prof)][2]
    n = len(prof)
    nf = sum(1 for p in prof if p[2])
    if fa and fb:
        return earth_col(tier, i, j, seed), 0.0
    wall_k = (i - (nf - 1)) / max(1, n - nf)  # 0 at the right floor edge .. 1 at the left (round the arc)
    rib = ka == "rib" and kb == "rib"
    rib_side = (ka == "rib") != (kb == "rib")
    low = wall_k < 0.1 or wall_k > 0.9  # (the walls' feet: dirt banked against them)
    if tier == "outer":
        return (mix(ROCK_MEAN, EARTH_MEAN, 0.5) if low else ROCK_MEAN), 0.0
    if tier == "mid":
        if rib or rib_side:
            return (ASH if rib else shade(ASH, 0.85)), (0.35 if rib else 0.1)
        c = mix(GRAPHITE, GRAPHITE_L, 0.6)
        return (mix(c, EARTH_MEAN, 0.4) if low else c), 0.0
    # inner
    if rib or rib_side:
        return (BONE_B if rib else shade(BONE, 0.9)), (0.8 if rib else 0.4)
    return (mix(WALL_I, EARTH_MEAN, 0.4) if low else WALL_I), 0.55


# --- the bore pieces ----------------------------------------------------------------------------------------------------

def straight_frame(s):
    return V(0, 0, -s), V(1, 0, 0), V(0, 1, 0)


def wedge_frame(s):
    p = s / RC
    return V(RC * (1 - math.cos(p)), 0, -RC * math.sin(p)), V(math.cos(p), 0, math.sin(p)), V(0, 1, 0)


def drift(v, tier, lod):
    m = L.Model("drift_v%d_%s_lod%d" % (v, tier, lod))
    a1, a2, av = WANDER[v]

    def wander(s):
        t = s / LP
        return a1 * math.sin(math.pi * t) + a2 * math.sin(2 * math.pi * t), av * math.sin(math.pi * t)
    sweep(m, straight_frame, LP, tier, lod, seed=3 + 17 * v, wander=wander)
    return m


def wedge(tier, lod):
    m = L.Model("wedge_%s_lod%d" % (tier, lod))
    sch = sched(tier, LW, lod, 5, rib_every=LW, rib_off=LW / 2)
    sweep(m, wedge_frame, LW, tier, lod, seed=5, sch=sch)
    return m


# --- the junction chambers ------------------------------------------------------------------------------------------------

HUB_R = 2.0  # the chamber's radius (its walls bulge OUT from it, never in: the collision's room)
HUB_WALL = 1.8  # the wall's height (the dome above)
HUB_TOP = 3.0
HUB_PORT = 2.6  # a port's distance from the centre
HUBS = {  # the port headings (yaw, degrees: 0 forward -z, +90 left), all on the 7.5-degree lattice: odd, not a grid
    "hub_a": [0.0, 82.5, 157.5, 217.5, 285.0],
    "hub_b": [0.0, 52.5, 112.5, 180.0, 232.5, 300.0],
    "hub_c": [0.0, 127.5, 240.0],
}
# the PIT chamber: a junction with a hole in its floor dropping to a port PIT_D below, and an opening in its dome rising
# to a port PIT_UP above (the levels stacked through one chamber)
PIT_YAWS = [0.0, 112.5, 225.0]
PIT_HOLE = 1.25
PIT_D = 4.5
PIT_DOWN_YAW = 292.5
PIT_UP = 5.0
PIT_UP_YAW = 165.0
APEX_OFF = V(0.28, 0.0, -0.2)


def in_bore(q, d, from_s, r=0.985, cy=CY, origin=V(0, 0, 0)):
    """Is q inside the bore heading d (unit, horizontal) from origin, beyond from_s along it?"""
    rel = q - origin
    s = rel.dot(d)
    if s < from_s:
        return False
    perp = rel - d * s - V(0, cy, 0)
    return perp.length < r


def dome_y(r, rr, wall, top):
    if r >= rr:
        return wall
    return wall + (top - wall) * math.sqrt(max(0.0, 1.0 - (r / rr) ** 2))


def stub_frame(d, yaw, y=0.0):
    X = right_of(yaw)

    def f(s):
        return d * s + V(0, y, 0), X, V(0, 1, 0)
    return f


def bulge(th, y, seed):
    """A chamber wall's outward bulge at angle th, height y (>= 0: never into the free space)."""
    return 0.05 * (1 + math.sin(th + 0.7 + y * 0.8 + seed)) + 0.035 * (1 + math.sin(2 * th + 2.1 - y * 0.5 + seed * 1.3)) \
        + 0.02 * (1 + math.sin(5 * th + seed * 2.0))


def hub_shell(m, tier, lod, seed, ds_ports, hole=0.0, ceil_hole=0.0):
    """A chamber's drum, dome and floor: walls bulging out unevenly, rib rows tilted, the dome's crown off centre.
    ds_ports: [(d, y)] the bores leaving it (their openings cut). hole: the floor's hole; ceil_hole: the dome's."""
    segs = 48 if lod == 0 else 24
    rows = [0.0, 0.25, 0.55, 0.85, 1.15, 1.45, 1.8] if lod == 0 else [0.0, 0.9, 1.8]
    elev = [15, 32, 50, 68, 84] if lod == 0 else [35, 70]
    rib_rows = {2, 4} if (tier != "outer" and lod == 0) else set()
    pts_rows = []
    for k, y0 in enumerate(rows):
        row = []
        tilt = 0.0 if k in (0, len(rows) - 1) else 0.12 * hsh(k, seed)
        ph = hsh(seed, k) * math.tau
        for s in range(segs):
            a = s / segs * math.tau
            y = y0 + tilt * math.sin(a + ph)
            r = HUB_R * (1.0 + bulge(a, y, seed))
            if tier == "outer" and 0 < k < len(rows) - 1:
                r += 0.06 * (1 + math.sin(s * 1.3 + k * 2.1)) * 0.5 + 0.03 * (1 + math.sin(s * 0.41 + k)) * 0.5
            if k in rib_rows:
                r -= 0.06 * (0.4 + 0.6 * (0.5 + 0.5 * math.sin(3 * a + k + seed)))
            row.append(V(math.sin(a) * r, y, -math.cos(a) * r))
        pts_rows.append(row)
    apex = V(0, HUB_TOP, 0) + APEX_OFF * (1.0 if hsh(seed, 3) > 0.5 else -0.7)
    for e in elev:
        er = math.radians(e)
        f = math.sin(er)
        y = HUB_WALL + (HUB_TOP - HUB_WALL) * f
        row = []
        for s in range(segs):
            a = s / segs * math.tau
            r = HUB_R * (1.0 + bulge(a, HUB_WALL, seed)) * math.cos(er)
            p = V(math.sin(a) * r, y, -math.cos(a) * r) + V(apex.x, 0, apex.z) * f
            if ceil_hole and math.hypot(p.x, p.z) < ceil_hole + 0.05:
                continue
            row.append(p)
        if len(row) < segs:
            break
        pts_rows.append(row)

    def cut(c):
        return any(in_bore(c - V(0, y, 0), d, 1.0) for d, y in ds_ports)
    for k in range(len(pts_rows) - 1):
        a, b = pts_rows[k], pts_rows[k + 1]
        for s in range(segs):
            q = [a[s], a[(s + 1) % segs], b[(s + 1) % segs], b[s]]
            mid = sum(q, Vector()) / 4
            if cut(mid):
                continue
            col, shine = hub_col(tier, k, s, len(rows), rib_rows, seed)
            face_to(m, q, col, V(-mid.x, (HUB_TOP * 0.4 - mid.y) * 0.3, -mid.z), shine)
    top = pts_rows[-1]
    if ceil_hole:
        # the dome's opening: a ragged lip from the last row in to the hole's rim
        rim = [V(math.sin(s / segs * math.tau) * ceil_hole, top[s].y + 0.05, -math.cos(s / segs * math.tau) * ceil_hole) for s in range(segs)]
        for s in range(segs):
            face_to(m, [top[s], top[(s + 1) % segs], rim[(s + 1) % segs], rim[s]], shade(BONE if tier == "inner" else ASH, 0.75), V(0, -1, 0))
    else:
        for s in range(segs):
            col = WALL_I if tier == "inner" else (mix(GRAPHITE, GRAPHITE_L, 0.6) if tier == "mid" else ROCK_MEAN)
            face_to(m, [top[s], top[(s + 1) % segs], apex], shade(col, 0.82), V(0, -1, 0))
    if lod == 0 and tier == "inner":
        for q in range(5):
            a = hsh(q, seed, 121) * math.tau
            y = 0.5 + 1.0 * hsh(q, seed, 123)
            at = V(math.sin(a), 0, -math.cos(a)) * (HUB_R * 1.02) + V(0, y, 0)
            if any(in_bore(at - V(0, yy, 0), d, 1.0, r=1.3) for d, yy in ds_ports):
                continue
            oddity(m, at, V(-math.sin(a), 0, math.cos(a)), V(0, 1, 0), seed * 17 + q)
    # the floor: rough ground reaching under the wall (it fills the openings' corners)
    fr = [hole, 0.55, 1.05, 1.5, 1.95, HUB_R + 0.35] if not hole else [hole, hole + 0.3, 1.75, 2.05, HUB_R + 0.35]
    if fr[0] == 0.0:
        fr = [0.0] + fr[1:]
    fl_rows = []
    for k, r in enumerate(fr):
        row = []
        for s in range(segs):
            a = s / segs * math.tau
            jit = 0.0 if k in (0, len(fr) - 1) or (hole and k == 0) else 0.03 * (hsh(k, s, seed) - 0.45)
            row.append(V(math.sin(a) * r, 0.004 + jit, -math.cos(a) * r))
        fl_rows.append(row)
    for k in range(len(fl_rows) - 1):
        for s in range(segs):
            q = [fl_rows[k][s], fl_rows[k][(s + 1) % segs], fl_rows[k + 1][(s + 1) % segs], fl_rows[k + 1][s]]
            col = earth_col(tier, k, s, seed)
            if fr[k] == 0.0:
                face_to(m, [q[0], q[2], q[3]], col, V(0, 1, 0))
            else:
                face_to(m, [q[0], q[1], q[2]], col, V(0, 1, 0))
                face_to(m, [q[0], q[2], q[3]], col, V(0, 1, 0))
    if lod == 0:
        for k in range(14):
            a = hsh(k, seed, 5) * math.tau
            r = (hole + 0.25) + (HUB_R - 0.2 - hole - 0.25) * hsh(k, seed, 6)
            rock(m, V(math.sin(a) * r, 0.0, -math.cos(a) * r), 0.03 + 0.05 * hsh(k, seed, 7) ** 2, earth_col(tier, k, 50, seed), seed + k)
    return apex


def hub_col(tier, k, s, nrows, rib_rows, seed):
    if tier == "outer":
        return (mix(ROCK_MEAN, EARTH_MEAN, 0.5) if k == 0 else ROCK_MEAN), 0.0
    if tier == "mid":
        if k in rib_rows:
            return ASH, 0.35
        c = mix(GRAPHITE, GRAPHITE_L, 0.6)
        return (mix(c, EARTH_MEAN, 0.4) if k == 0 else c), 0.0
    if k in rib_rows:
        return BONE_B, 0.8
    return (mix(WALL_I, EARTH_MEAN, 0.4) if k == 0 else WALL_I), 0.55


def keep_stub_fn(rr, y=0.0, floor_from=None):
    """Drop a stub's faces inside its chamber (radius rr): walls wholly inside go; floor faces inside floor_from go."""
    ff = rr + 0.18 if floor_from is None else floor_from

    def keep(q, is_floor):
        c = sum(q, Vector()) / len(q)
        rc = math.hypot(c.x, c.z)
        if is_floor:
            return rc > ff
        return not all(math.hypot(p.x, p.z) < rr - 0.02 for p in q)
    return keep


def hub(name, tier, lod):
    yaws = HUBS[name]
    ds = [heading(y) for y in yaws]
    seed = {"hub_a": 2, "hub_b": 5, "hub_c": 9}[name]
    m = L.Model("%s_%s_lod%d" % (name, tier, lod))
    hub_shell(m, tier, lod, seed, [(d, 0.0) for d in ds])
    for d, yaw in zip(ds, yaws):
        sweep(m, lambda s, f0=stub_frame(d, yaw): f0(1.2 + s), HUB_PORT - 1.2, tier, lod, seed=int(yaw) + seed, keep=keep_stub_fn(HUB_R), rubble=False)
    if tier == "inner" and lod == 0:  # a crystal grown down from the dome, off the crown
        crystal(m, V(0, HUB_TOP, 0) + APEX_OFF * 0.6, V(0.15, -1, 0.1), 0.95, 0.32, 6, BONE_B)
    return m


def vertical_bore(m, tier, lod, seed, rad, y0, y1, ports, cap=True, bottom=True, top_open=False, shelf_ports=()):
    """A vertical shaft's wall from y0 to y1 (radius rad, bulging out unevenly, rib rows tilted, crystalline channels
    wandering down it), its ports' openings cut (ports: [(d, y)]); a cap over the top, a rough floor at the bottom."""
    segs = (40 if rad < 2.0 else 56) if lod == 0 else 20
    dy = 0.4 if lod == 0 else 1.2
    ys = [y0]
    while ys[-1] < y1 - 1e-6:
        ys.append(min(y1, ys[-1] + dy))
    rings = []
    for k, y in enumerate(ys):
        rib = lod == 0 and k % 4 == 2 and 0 < k < len(ys) - 1
        tilt = 0.18 * hsh(k, seed) if 0 < k < len(ys) - 1 else 0.0
        ph = hsh(seed, k) * math.tau
        row = []
        for s in range(segs):
            a = s / segs * math.tau
            yy = y + tilt * math.sin(a + ph)
            r = rad * (1.0 + 0.7 * bulge(a, yy * 0.4, seed))
            if rib:
                r -= 0.07 * (0.4 + 0.6 * (0.5 + 0.5 * math.sin(2 * a + k)))
            row.append(V(math.sin(a) * r, yy, -math.cos(a) * r))
        rings.append(row)

    def cut(c):
        return any(in_bore(c - V(0, y, 0), d, rad * 0.5) for d, y in ports)
    for k in range(len(rings) - 1):
        for s in range(segs):
            q = [rings[k][s], rings[k][(s + 1) % segs], rings[k + 1][(s + 1) % segs], rings[k + 1][s]]
            mid = sum(q, Vector()) / 4
            if cut(mid):
                continue
            col, shine = (WALL_I, 0.6) if tier == "inner" else (GRAPHITE_L, 0.0)
            face_to(m, q, col, V(-mid.x, 0, -mid.z), shine)
    if lod == 0 and tier == "inner":
        for q in range(int(3 + (y1 - y0) * 0.5)):
            a = hsh(q, seed, 111) * math.tau
            y = y0 + 0.4 + (y1 - y0 - 0.8) * hsh(q, seed, 113)
            n_in = V(-math.sin(a), 0, math.cos(a))
            at = V(math.sin(a), 0, -math.cos(a)) * (rad * 0.99) + V(0, y, 0)
            if any(in_bore(at - V(0, yy, 0), d, rad * 0.5, r=1.25) for d, yy in ports):
                continue
            oddity(m, at, n_in, V(0, 1, 0), seed * 13 + q)
    if cap:
        apex = V(0.3 * rad * (hsh(seed, 1) - 0.5), y1 + 0.9 * rad / 1.5, 0.3 * rad * (hsh(seed, 2) - 0.5))
        tr = rings[-1]
        for s in range(segs):
            face_to(m, [tr[s], tr[(s + 1) % segs], apex], shade(WALL_I, 0.8), V(0, -1, 0), 0.4)
    if bottom:
        rs = [0.0, rad * 0.45, rad * 0.8, rad + 0.25]
        frs = []
        for k, r in enumerate(rs):
            frs.append([V(math.sin(s / segs * math.tau) * r, y0 + 0.004 + (0.03 * (hsh(k, s, seed) - 0.45) if 0 < k < len(rs) - 1 else 0.0),
                          -math.cos(s / segs * math.tau) * r) for s in range(segs)])
        for k in range(len(frs) - 1):
            for s in range(segs):
                q = [frs[k][s], frs[k][(s + 1) % segs], frs[k + 1][(s + 1) % segs], frs[k + 1][s]]
                col = earth_col(tier, k, s, seed)
                if k == 0:
                    face_to(m, [q[0], q[2], q[3]], col, V(0, 1, 0))
                else:
                    face_to(m, [q[0], q[1], q[2]], col, V(0, 1, 0))
                    face_to(m, [q[0], q[2], q[3]], col, V(0, 1, 0))
        if lod == 0:
            for k in range(10):
                a = hsh(k, seed, 8) * math.tau
                r = rad * 0.85 * hsh(k, seed, 9)
                rock(m, V(math.sin(a) * r, y0, -math.cos(a) * r), 0.03 + 0.05 * hsh(k, seed, 10) ** 2, earth_col(tier, k, 70, seed), seed + 3 * k)
    return rings


def stub_up(m, tier, lod, seed, d, yaw, y, rad, shelf=0.0):
    """A port's bore through a vertical shaft's wall at height y: its floor running on into the shaft as a SHELF (shelf
    units in from the wall), its underside slabbed; the broken lip's teeth."""
    start = rad - shelf - 0.2
    keep = keep_stub_fn(rad, y, floor_from=(rad - shelf - 0.25) if shelf else rad + 0.12)
    sweep(m, lambda s, f0=stub_frame(d, yaw, y): f0(start + s), (rad + 0.6) - start, tier, lod, seed=seed, keep=keep, rubble=False)
    if lod == 0:
        X = right_of(yaw)
        tip = d * (rad - shelf - 0.25) + V(0, y, 0)
        # the shelf's underside: a slab under its floor, out from the wall
        for side in (-1, 1):
            pass
        a = [tip + X * -0.8, tip + X * 0.8, d * (rad + 0.1) + V(0, y, 0) + X * 0.8, d * (rad + 0.1) + V(0, y, 0) + X * -0.8]
        b = [p + V(0, -0.18 - 0.1 * hsh(k, seed), 0) for k, p in enumerate(a)]
        face_to(m, b, shade(PLATE_D, 0.8), V(0, -1, 0))
        face_to(m, [a[0], a[1], b[1], b[0]], shade(BONE, 0.7), -d, 0.4)
        for k in range(4):
            off = (k - 1.5) * 0.45 + 0.1 * hsh(k, seed)
            base = tip + X * off
            crystal(m, base, (-d * 0.35 + V(0, -1, 0) + X * (0.2 * (hsh(k, seed, 4) - 0.5))).normalized(), 0.3 + 0.25 * hsh(k, seed, 5), 0.07, 5, BONE)


WELL_R = 1.5
WELL_PORT = 2.1
WELL_TOP_YAW = 135.0
WELL_HS = [3, 4, 5]


def well(h, lod):
    """A shaft joining two levels: a vertical bore WELL_R across, its bottom port at the floor (heading -z), its top
    port h up (heading WELL_TOP_YAW, its floor a shelf out over the drop); a domed cap over the top port."""
    m = L.Model("well%d_inner_lod%d" % (h, lod))
    seed = 40 + h
    d0, d1 = heading(0.0), heading(WELL_TOP_YAW)
    vertical_bore(m, "inner", lod, seed, WELL_R, -0.02, h + 1.7, [(d0, 0.0), (d1, float(h))])
    sweep(m, lambda s, f0=stub_frame(d0, 0.0): f0(0.9 + s), WELL_PORT - 0.9, "inner", lod, seed=seed, keep=keep_stub_fn(WELL_R, floor_from=WELL_R + 0.12), rubble=False)
    stub_up(m, "inner", lod, seed + 1, d1, WELL_TOP_YAW, float(h), WELL_R, shelf=0.35)
    return m


CHIM_R = 2.3  # THE CHIMNEY: the tall vertical chamber (62 m across, ~300 m tall), ports at four heights
CHIM_H = 11.0
CHIM_PORTS = [(0.0, 0.0, 0.0), (142.5, 3.5, 0.7), (247.5, 6.5, 0.9), (60.0, 10.0, 0.6)]  # (yaw, y, shelf)


def chimney(lod):
    """The CHIMNEY: a tall vertical space joining four levels, up or down through which you see several of them: its
    floor at the bottom (the lowest port), ports out of its walls 3.5, 6.5 and 10 bore radii up, each floor running on
    into the space as a shelf (hover and short jumps matter here), a cap over the top."""
    m = L.Model("chimney_inner_lod%d" % lod)
    seed = 61
    ports = [(heading(yaw), y) for yaw, y, _ in CHIM_PORTS]
    vertical_bore(m, "inner", lod, seed, CHIM_R, -0.02, CHIM_H + 1.6, ports)
    for (yaw, y, shelf), (d, _) in zip(CHIM_PORTS, ports):
        if y == 0.0:
            sweep(m, lambda s, f0=stub_frame(d, yaw): f0(CHIM_R - 0.4 + s), 1.0, "inner", lod, seed=seed, keep=keep_stub_fn(CHIM_R, floor_from=CHIM_R + 0.12), rubble=False)
        else:
            stub_up(m, "inner", lod, seed + int(y), d, yaw, y, CHIM_R, shelf=shelf)
    if lod == 0:  # crystals grown down from the walls between the levels
        for k in range(9):
            a = hsh(k, seed, 3) * math.tau
            y = 1.5 + (CHIM_H - 2.0) * hsh(k, seed, 4)
            base = V(math.sin(a) * CHIM_R * 1.02, y, -math.cos(a) * CHIM_R * 1.02)
            crystal(m, base, (V(-math.sin(a), -0.8, math.cos(a))).normalized(), 0.5 + 0.5 * hsh(k, seed, 5), 0.12, 5, BONE_B, 0.8)
    return m


def pit_hub(lod):
    """The PIT chamber: a junction (three ports at the chamber's floor) whose floor has a hole dropping PIT_D to a port
    below, and whose dome opens into a shaft rising PIT_UP to a port above: three levels through one chamber."""
    m = L.Model("hub_pit_inner_lod%d" % lod)
    seed = 71
    ds = [heading(y) for y in PIT_YAWS]
    hub_shell(m, "inner", lod, seed, [(d, 0.0) for d in ds], hole=PIT_HOLE, ceil_hole=PIT_HOLE)
    for d, yaw in zip(ds, PIT_YAWS):
        sweep(m, lambda s, f0=stub_frame(d, yaw): f0(1.2 + s), HUB_PORT - 1.2, "inner", lod, seed=int(yaw) + seed, keep=keep_stub_fn(HUB_R), rubble=False)
    dd, du = heading(PIT_DOWN_YAW), heading(PIT_UP_YAW)
    # the hole: its ragged lip, then the shaft down to the bottom port
    vertical_bore(m, "inner", lod, seed + 1, PIT_HOLE, -PIT_D - 0.02, -0.02, [(dd, -PIT_D)], cap=False)
    stub_up(m, "inner", lod, seed + 2, dd, PIT_DOWN_YAW, -PIT_D, PIT_HOLE * 1.0, shelf=0.0)
    if lod == 0:
        for k in range(10):
            a = (k + hsh(k, seed)) / 10 * math.tau
            base = V(math.sin(a) * (PIT_HOLE + 0.02), 0.0, -math.cos(a) * (PIT_HOLE + 0.02))
            crystal(m, base, V(-math.sin(a) * 0.5, -1.0, math.cos(a) * 0.5).normalized(), 0.25 + 0.3 * hsh(k, seed, 2), 0.07, 5, BONE)
    # the opening in the dome, the shaft up to the top port
    y_open = dome_y(PIT_HOLE, HUB_R, HUB_WALL, HUB_TOP)
    vertical_bore(m, "inner", lod, seed + 3, PIT_HOLE, y_open - 0.1, PIT_UP + 1.6, [(du, PIT_UP)], bottom=False)
    stub_up(m, "inner", lod, seed + 4, du, PIT_UP_YAW, PIT_UP, PIT_HOLE, shelf=0.3)
    return m


def oddity(m, at, n_in, along, seed):
    """Something subtly wrong in the deep tiers' walls (round 5): a cluster of organ-like mineral nodules, a port (a
    rimmed hole with a throbbing collar), or a plate standing proud of the wall at the wrong angle."""
    h = hsh(seed, 1)
    side = n_in.cross(along).normalized()
    if h < 0.45:  # nodules: bulbous, glassy, throbbing
        for k in range(3 + int(3 * hsh(seed, 2))):
            c = at + side * ((hsh(k, seed, 3) - 0.5) * 0.22) + along * ((hsh(k, seed, 4) - 0.5) * 0.22) + n_in * 0.01
            r = 0.035 + 0.04 * hsh(k, seed, 5)
            pts = [c + side * r, c + along * r, c - side * r, c - along * r]
            tip = c + n_in * r * 1.3
            back = c - n_in * r * 0.6
            for i in range(4):
                face_to(m, [pts[i], pts[(i + 1) % 4], tip], MINERAL, (pts[i] + pts[(i + 1) % 4]) / 2 - c + n_in * 0.3, 0.9, node=0.9)
                face_to(m, [pts[(i + 1) % 4], pts[i], back], shade(MINERAL, 0.7), (pts[i] + pts[(i + 1) % 4]) / 2 - c - n_in * 0.3, 0.6, node=0.4)
    elif h < 0.75:  # a port: a dark throat inside a collar that throbs
        n = 10
        r0, r1 = 0.07 + 0.03 * hsh(seed, 6), 0.13 + 0.03 * hsh(seed, 7)
        ring = [(side * math.cos(k / n * math.tau) + along * math.sin(k / n * math.tau)) for k in range(n)]
        inner = [at + v * r0 * (1 + 0.15 * math.sin(k * 2.3 + seed)) - n_in * 0.02 for k, v in enumerate(ring)]
        outer = [at + v * r1 + n_in * 0.025 for v in ring]
        face_to(m, inner, BLACK, n_in)
        for k in range(n):
            face_to(m, [inner[k], inner[(k + 1) % n], outer[(k + 1) % n], outer[k]], BONE_B, n_in, 0.8, node=1.0)
    else:  # a plate out of place: a thin slab proud of the wall, at an angle the others aren't
        t1 = (side * math.cos(0.5) + along * math.sin(0.5)).normalized()
        t2 = n_in.cross(t1).normalized()
        tilt = n_in * 0.35
        w, l_, th = 0.16 + 0.08 * hsh(seed, 8), 0.24 + 0.1 * hsh(seed, 9), 0.02
        cs = [at + t1 * (sx * l_ / 2) + t2 * (sy * w / 2) + tilt * (sx * 0.4 + 0.15) for sx, sy in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
        top = [c + n_in * th for c in cs]
        face_to(m, top, WALL_I, n_in, 0.7)
        for i in range(4):
            face_to(m, [cs[i], cs[(i + 1) % 4], top[(i + 1) % 4], top[i]], shade(WALL_I, 0.8), (cs[i] + cs[(i + 1) % 4]) / 2 - at, 0.4, node=0.5)


def crystal(m, base, d, length, rad, sides, col, shine=0.6):
    """A faceted spike: a prism narrowing to a point along d (a little twisted: grown, not turned)."""
    d = d.normalized()
    ax = d.cross(V(1, 0, 0) if abs(d.x) < 0.9 else V(0, 0, 1)).normalized()
    ay = d.cross(ax).normalized()
    r0 = [base + (ax * math.cos(k / sides * math.tau) + ay * math.sin(k / sides * math.tau)) * rad * (0.8 + 0.4 * hsh(k, length)) for k in range(sides)]
    r1 = [base + d * (length * 0.55) + (ax * math.cos((k + 0.6) / sides * math.tau) + ay * math.sin((k + 0.6) / sides * math.tau)) * rad * 0.8 for k in range(sides)]
    tip = base + d * length + ax * rad * 0.3
    for k in range(sides):
        k1 = (k + 1) % sides
        mid = (r0[k] + r1[k]) / 2
        nd = 1.0 if shine > 0.3 else 0.0  # (a mineral crystal, not a rock tooth: it throbs in the deep tiers)
        face_to(m, [r0[k], r0[k1], r1[k]], shade(col, 0.9), mid - base - d * (mid - base).dot(d), shine, node=nd * 0.4)
        face_to(m, [r0[k1], r1[k1], r1[k]], shade(col, 1.05), mid - base - d * (mid - base).dot(d), shine, node=nd * 0.6)
        face_to(m, [r1[k], r1[k1], tip], col, (r1[k] + r1[k1]) / 2 - (base + d * length * 0.55), shine, node=nd)


# --- the processing hall ------------------------------------------------------------------------------------------------

HALL_W = 4.4
HALL_L = 10.0
HALL_H = 3.4
HALL_SIDE_Z = [-3.0, -7.0]
HALL_SIDE = [(sx, z) for sx in (-1, 1) for z in HALL_SIDE_Z]  # (the side ports: (side, z))
VAULT_NAME = "hall"
VAULT_TIER = "inner"
# the columns where they grew: no mirrored pairs (x, z, radius k, lean x, lean z)
PILLARS = [(-3.15, -1.3, 1.0, 0.15, -0.1), (2.75, -2.0, 0.85, -0.2, 0.05), (-2.9, -4.6, 1.2, 0.05, 0.2),
           (3.25, -5.5, 1.05, 0.1, -0.15), (-3.35, -8.1, 0.9, -0.1, 0.1), (2.6, -8.9, 1.15, 0.2, 0.1)]
SPINDLE = (0.45, -5.3, 0.85)


def hall_profile(lod):
    fx = [x * HALL_W / 4.4 for x in ([-4.4, -3.6, -2.8, -2.0, -1.2, -0.4, 0.4, 1.2, 2.0, 2.8, 3.6, 4.4] if lod == 0 else [-4.4, 0.0, 4.4])]
    n_arc = 32 if lod == 0 else 14
    pts = [(x, 0.0, True) for x in fx]
    for k in range(1, n_arc):
        a = math.pi * k / n_arc
        pts.append((HALL_W * math.cos(a), HALL_H * math.sin(a), False))
    return pts, n_arc


def hall_bulge(phi, z):
    """The vault's one-sided bulging (outward only: the collision's vault is inside it), 0 at the end walls."""
    w = smooth(0.0, 0.8, -z) * smooth(0.0, 0.8, HALL_L + z)
    return (0.035 * (1 + math.sin(phi * 1.6 + z * 0.45 + 0.4)) + 0.022 * (1 + math.sin(phi * 3.1 - z * 0.8 + 1.3))) * w


def hall(lod):
    m = L.Model("%s_%s_lod%d" % (VAULT_NAME, VAULT_TIER, lod))
    seed = 81 + len(VAULT_NAME) * 7 + TIERS.index(VAULT_TIER)
    prof, n_arc = hall_profile(lod)
    n = len(prof)
    nf = sum(1 for p in prof if p[2])
    side_ports = list(HALL_SIDE)
    zs = []
    if lod == 0:
        for k in range(11):
            z = -k * 1.0 + ((hsh(k, seed) - 0.5) * 0.3 if 0 < k < 10 else 0.0)
            if 0 < k < 10:
                zs += [(z + 0.12, "base", k), (z + 0.06, "rib", k), (z - 0.06, "rib", k), (z - 0.12, "base", k)]
            else:
                zs.append((z, "end", -1))
            if k < 10:
                zs.append((-k * 1.0 - 0.5, "plate", -1))
        zs.sort(key=lambda t: -t[0])
    else:
        zs = [(0.0, "end", -1), (-5.0, "base", -1), (-10.0, "end", -1)]
    rings = []
    for j, (z, kind, rk) in enumerate(zs):
        row = []
        for i, (px, py, fl) in enumerate(prof):
            if fl:
                jit = 0.0 if kind == "end" or abs(px) > HALL_W - 0.01 or lod > 0 else 0.03 * (hsh(i, j, seed) - 0.45)
                row.append(V(px, 0.004 + jit, z))
                continue
            phi = math.atan2(px / HALL_W, py / HALL_H)
            zz = z + (0.3 * hsh(rk, seed, 2) * math.sin(phi + hsh(rk, seed, 3) * 6.0) if kind in ("base", "rib") else 0.0)
            zz = max(-HALL_L, min(0.0, zz))
            k = 1.0 + hall_bulge(phi, zz)
            if kind == "rib":
                k -= 0.03 * (0.5 + 0.5 * math.sin(phi * 2.3 + rk))
            elif kind == "plate":
                k += 0.012 if hsh(i // 2, j, seed) > 0.5 else 0.0
            row.append(V(px * k, py * k, zz))
        rings.append(row)

    def in_side(c):
        for sx, zc in side_ports:
            if c.x * sx > HALL_W - 1.1 and math.hypot(c.y - CY, c.z - zc) < 0.985:
                return True
        return False
    for j in range(len(rings) - 1):
        ka, kb = zs[j][1], zs[j + 1][1]
        for i in range(n):
            q = [rings[j][i], rings[j][(i + 1) % n], rings[j + 1][(i + 1) % n], rings[j + 1][i]]
            fl = prof[i][2] and prof[(i + 1) % n][2]
            mid = sum(q, Vector()) / 4
            if fl:
                col = earth_col(VAULT_TIER, i, j, seed)
                face_to(m, [q[0], q[1], q[2]], col, V(0, 1, 0))
                face_to(m, [q[0], q[2], q[3]], col, V(0, 1, 0))
                continue
            if in_side(mid):
                continue
            col, shine = hall_col(ka, kb, i, j, mid, n_arc, nf, seed, VAULT_TIER)
            face_to(m, q, col, V(0, HALL_H * 0.3, mid.z) - mid, shine)
    # the end walls, each with its port: a wall between the hall's arch and the bore's END profile
    bp = profile(lod)
    hall_arc = [(HALL_W, 0.0)] + [(p[0], p[1]) for p in prof if not p[2]] + [(-HALL_W, 0.0)]
    bore_arc = [(FX, 0.0)]
    for px, py, fl, phi in bp:
        if not fl:
            k = 1.0 + end_dr(phi)
            bore_arc.append((px * k, CY + (py - CY) * k))
    bore_arc.append((-FX, 0.0))
    for z, into in [(0.0, V(0, 0, -1)), (-HALL_L, V(0, 0, 1))]:
        na = len(hall_arc) - 1

        def at(arc, t, z=z):
            f = t * (len(arc) - 1)
            i0 = min(int(f), len(arc) - 2)
            u = f - i0
            return V(arc[i0][0] + (arc[i0 + 1][0] - arc[i0][0]) * u, arc[i0][1] + (arc[i0 + 1][1] - arc[i0][1]) * u, z)
        for k in range(na):
            h0 = V(hall_arc[k][0], hall_arc[k][1], z)
            h1 = V(hall_arc[k + 1][0], hall_arc[k + 1][1], z)
            b0 = at(bore_arc, k / na)
            b1 = at(bore_arc, (k + 1) / na)
            if VAULT_TIER == "outer":
                col, sh_ = ROCK_MEAN, 0.0
            elif VAULT_TIER == "mid":
                col, sh_ = mix(GRAPHITE, GRAPHITE_L, 0.6), 0.0
            else:
                col, sh_ = WALL_I, 0.55
            face_to(m, [h0, h1, b1, b0], col, into, sh_)
        if lod == 0:
            portal = []  # a bone collar round the port, thicker on one side
            for k in range(len(bore_arc)):
                b = V(bore_arc[k][0], bore_arc[k][1], z)
                c = V(0, CY, z)
                f = 1.12 + 0.1 * (0.5 + 0.5 * math.sin(k * 0.4 + z))
                portal.append((b, c + (b - c) * f + into * 0.12))
            for k in range(len(portal) - 1):
                (a0, a1), (b0, b1) = portal[k], portal[k + 1]
                face_to(m, [a0, b0, b1, a1], BONE_B, into + (V(0, CY, z) - (a0 + b0) / 2) * 0.5, 0.8)
    for sx, zc in side_ports:
        d = V(sx, 0, 0)
        yaw = -90.0 * sx

        def keep_side(q, is_floor, sx=sx):
            c = sum(q, Vector()) / len(q)
            if is_floor:
                return c.x * sx > HALL_W
            return not all((p.x / HALL_W) ** 2 + (p.y / HALL_H) ** 2 < 0.985 for p in q)
        sweep(m, lambda s, f0=stub_frame(d, yaw), zc=zc: (f0(HALL_W - 0.8 + s)[0] + V(0, 0, zc), f0(0)[1], f0(0)[2]), 1.4, VAULT_TIER, lod,
              seed=int(zc * 10) + int(sx), keep=keep_side, rubble=False)
    if lod == 0:
        if VAULT_TIER == "inner":  # (round 5: nodules, ports, plates out of place in the vault)
            for q in range(int(HALL_L * 1.4)):
                a = 0.3 + (math.pi - 0.6) * hsh(q, seed, 131)
                z = -0.8 - (HALL_L - 1.6) * hsh(q, seed, 133)
                at = V(HALL_W * math.cos(a) * 0.99, HALL_H * math.sin(a) * 0.99, z)
                if any(at.x * sx > HALL_W - 1.6 and abs(z - zc) < 1.4 and at.y < 1.8 for sx, zc in HALL_SIDE):
                    continue
                n_in = -V(math.cos(a) / HALL_W, math.sin(a) / HALL_H, 0).normalized()
                oddity(m, at, n_in, V(0, 0, 1), seed * 19 + q)
        for k, pl in enumerate(PILLARS):
            pillar(m, pl, seed + k)
        if SPINDLE is not None:
            spindle(m, seed)
        else:  # a cavern: crystal outcrops grown out of its walls and floor at odd angles
            for k in range(14):
                side = 1 if hsh(k, seed, 1) > 0.45 else -1
                z = -0.6 - (HALL_L - 1.2) * hsh(k, seed, 2)
                y = HALL_H * 0.15 * hsh(k, seed, 3)
                x = side * HALL_W * (0.92 - 0.25 * hsh(k, seed, 4))
                col = {"outer": ROCK[k % 5], "mid": ASH, "inner": BONE_B}[VAULT_TIER]
                crystal(m, V(x, y, z), V(-side * (0.4 + hsh(k, seed, 5)), 0.6 + hsh(k, seed, 6), hsh(k, seed, 7) - 0.5),
                        0.5 + 0.9 * hsh(k, seed, 8), 0.12 + 0.12 * hsh(k, seed, 9), 5, col, 0.0 if VAULT_TIER == "outer" else 0.7)
        for k in range(int(4 * HALL_L * HALL_W / 4.4)):  # spoil and fallen plates on the floor
            x = (hsh(k, seed, 1) * 2 - 1) * (HALL_W - 0.5)
            z = -0.4 - (HALL_L - 0.8) * hsh(k, seed, 2)
            rock(m, V(x, 0.0, z), 0.04 + 0.08 * hsh(k, seed, 3) ** 2, earth_col(VAULT_TIER, k, 20, seed), seed + k)
    return m


def hall_col(ka, kb, i, j, mid, n_arc, nf, seed, tier="inner"):
    rib = ka == "rib" and kb == "rib"
    if tier == "outer":  # (a cavern in the bare rock)
        return (mix(ROCK_MEAN, EARTH_MEAN, 0.5) if mid.y < 0.5 else ROCK_MEAN), 0.0
    if tier == "mid":
        if rib:
            return ASH, 0.35
        c = mix(GRAPHITE, GRAPHITE_L, 0.6)
        return (mix(c, EARTH_MEAN, 0.4) if mid.y < 0.5 else c), 0.0
    if rib:
        return BONE_B, 0.8
    if (ka == "rib") != (kb == "rib"):
        return shade(BONE, 0.9), 0.4
    if mid.y < 0.5:
        return mix(WALL_I, EARTH_MEAN, 0.45), 0.0  # (dirt banked at the walls' feet)
    return WALL_I, 0.55


def prism(m, c, r0, r1, y0, y1, sides, col, shine=0.0, twist=0.0, lean=(0.0, 0.0), seed=0):
    a = []
    b = []
    for k in range(sides):
        rk = 0.8 + 0.4 * hsh(k, seed, y0)
        a.append(V(c[0] + lean[0] * y0 + math.sin(k / sides * math.tau) * r0 * rk, y0, c[1] + lean[1] * y0 - math.cos(k / sides * math.tau) * r0 * rk))
        b.append(V(c[0] + lean[0] * y1 + math.sin((k + twist) / sides * math.tau) * r1 * rk, y1,
                   c[1] + lean[1] * y1 - math.cos((k + twist) / sides * math.tau) * r1 * rk))
    for k in range(sides):
        k1 = (k + 1) % sides
        q = [a[k], a[k1], b[k1], b[k]]
        mid = sum(q, Vector()) / 4
        cx = c[0] + lean[0] * mid.y
        cz = c[1] + lean[1] * mid.y
        face_to(m, q, col, V(mid.x - cx, 0, mid.z - cz), shine)


def pillar(m, pl, seed):
    """A column of the hall where it grew: a flared, lopsided foot, a faceted shaft leaning a little, a capital grown
    into the vault; no two alike."""
    x, z, kr, lx, lz = pl
    lean = (lx / HALL_H, lz / HALL_H)
    top = HALL_H * math.sqrt(max(0.0, 1.0 - (abs(x + lx) / HALL_W) ** 2)) + 0.15
    prism(m, (x, z), 0.55 * kr, 0.34 * kr, 0.0, 0.3 + 0.15 * hsh(seed, 1), 6, GRAPHITE, 0.0, 0.0, lean, seed)
    prism(m, (x, z), 0.34 * kr, 0.28 * kr, 0.35, top - 0.6, 5 + int(hsh(seed, 2) * 2), BONE, 0.7, 0.3, lean, seed + 1)
    prism(m, (x, z), 0.28 * kr, 0.62 * kr, top - 0.6, top, 6, BONE_B, 0.6, 0.5, lean, seed + 2)


def spindle(m, seed):
    """The hall's processing spindle: stacked faceted drums of uneven size from the floor to the vault, off centre and
    leaning, crystalline necks between."""
    x, z, r = SPINDLE
    lean = (0.06, -0.04)
    ys = [0.0, 0.45, 0.98, 1.36, 1.92, 2.28, 2.81, 3.22, HALL_H + 0.1]
    prism(m, (x, z), r * 1.7, r * 1.2, 0.0, 0.18, 7, GRAPHITE, 0.0, 0.0, (0, 0), seed)
    for k in range(len(ys) - 1):
        y0, y1 = ys[k], ys[k + 1]
        rr = r * (1.0 + 0.15 * math.sin(k * 1.9 + 0.4) + 0.06 * hsh(k, seed))
        prism(m, (x, z), rr * 0.78, rr, y0 + 0.02, y0 + 0.14, 8, MINERAL, 1.0, 0.3 * k, lean, seed + k)
        prism(m, (x, z), rr, rr * (0.86 + 0.1 * hsh(k, seed, 1)), y0 + 0.14, y1, 8, BONE if k % 2 else mix(BONE, GRAPHITE, 0.5),
              0.6, 0.3 * k + 0.5, lean, seed + 10 + k)


# --- the caverns (semi-cavernous widenings: between a drift and a hall) -----------------------------------------------------

# (W half-width, L length, H height, the side ports, tiers): no columns, no spindle; crystal outcrops instead
CAVERNS = {
    "cavern_s": {"w": 2.6, "l": 5.5, "h": 2.4, "sides": [(-1, -2.4)]},
    "cavern_l": {"w": 3.7, "l": 8.0, "h": 3.3, "sides": [(1, -2.6), (-1, -5.4)]},
}
HALL_SPEC = {"w": HALL_W, "l": HALL_L, "h": HALL_H, "sides": HALL_SIDE}


def vault_piece(name, spec, tier, lod, pillars=(), spindle_at=None):
    """The hall's code for any vaulted chamber: the module's dimensions set for it, then put back."""
    global HALL_W, HALL_L, HALL_H, HALL_SIDE, PILLARS, SPINDLE, VAULT_NAME, VAULT_TIER
    saved = (HALL_W, HALL_L, HALL_H, HALL_SIDE, PILLARS, SPINDLE, VAULT_NAME, VAULT_TIER)
    HALL_W, HALL_L, HALL_H, HALL_SIDE = spec["w"], spec["l"], spec["h"], list(spec["sides"])
    PILLARS, SPINDLE, VAULT_NAME, VAULT_TIER = list(pillars), spindle_at, name, tier
    try:
        return hall(lod)
    finally:
        HALL_W, HALL_L, HALL_H, HALL_SIDE, PILLARS, SPINDLE, VAULT_NAME, VAULT_TIER = saved


def vault_manifest(spec, tiers, pillars=(), spindle_at=None, lights=None):
    w, l_, h = spec["w"], spec["l"], spec["h"]

    def seg(a, b):
        return {"t": "seg", "a": vjs(a), "b": vjs(b), "r": 1.0, "rw": RW, "floor": True}
    out = {"tiers": tiers, "lods": 2,
           "ports": [{"p": [0, 0, 0], "yaw": 180.0}, {"p": [0, 0, -l_], "yaw": 0.0}] +
                    [{"p": [sx * (w + 0.6), 0, z], "yaw": -90.0 * sx} for sx, z in spec["sides"]],
           "vols": [{"t": "vault", "c": [0, 0, -l_ / 2], "w": w, "l": l_ / 2, "h": h}] +
                   [seg(V(sx * (w - 0.8), CY, z), V(sx * (w + 0.6), CY, z)) for sx, z in spec["sides"]],
           "solids": [{"c": [x, z], "r": 0.42 * kr} for x, z, kr, lx, lz in pillars] +
                     ([{"c": [spindle_at[0], spindle_at[1]], "r": spindle_at[2] * 1.1}] if spindle_at else []),
           "lights": lights or [{"p": [0, h * 0.6, -l_ * 0.3], "range": w}, {"p": [0, h * 0.6, -l_ * 0.7], "range": w}],
           "size": [w, l_, h]}
    return out


# --- the tapers (a bore narrowing to the cramped one, or widening to the trunk) ---------------------------------------------

TAPERS = {"taper_n": 0.62, "taper_w": 1.52}  # the exit's size, x the entry's (17 m and 41 m radius from 27)


def taper(name, tier, lod):
    """A bore changing size over one module's length, lopsidedly: its centre line wandering, the change faster on one
    side (the section swells or pinches unevenly). Entry: the usual END profile; exit: the same at the new size."""
    k = TAPERS[name]
    m = L.Model("%s_%s_lod%d" % (name, tier, lod))

    def scale(s):
        return 1.0 + (k - 1.0) * smooth(0.0, LP, s)

    def wander(s):
        t = s / LP
        return 0.1 * math.sin(math.pi * t) * (1 if k < 1 else -1), 0.02 * math.sin(math.pi * t)
    sweep(m, straight_frame, LP, tier, lod, seed=13 + int(k * 10), wander=wander, scale=scale)
    return m


def taper_manifest(k):
    def seg(a, b, ra, rb):
        return {"t": "seg", "a": vjs(a), "b": vjs(b), "r": ra, "r2": rb, "rw": RW, "floor": True}
    vols = []
    n = 3
    for i in range(n):
        s0, s1 = LP * i / n, LP * (i + 1) / n
        k0 = 1.0 + (k - 1.0) * smooth(0.0, LP, s0)
        k1 = 1.0 + (k - 1.0) * smooth(0.0, LP, s1)
        vols.append(seg(V(0, CY * k0, -s0), V(0, CY * k1, -s1), k0, k1))
    return {"tiers": TIERS, "lods": 2, "ports": [{"p": [0, 0, 0], "yaw": 180.0}, {"p": [0, 0, -LP], "yaw": 0.0}],
            "vols": vols, "len": LP, "k": k}


# --- the main shaft --------------------------------------------------------------------------------------------------------

MAIN_R = 3.7  # the main shaft's radius (100 m at a 27 m bore: canon, 200 m across at its widest)
MAIN_PORT = MAIN_R + 1.2
MAIN_DEPTH = 16.0
MAIN_UP = 18.0


def main_shaft(lod):
    """The MAIN SHAFT's rim: the trunk down to the main hall, seen from a gallery breaking out through its wall. Origin
    at the shaft's centre, on the gallery's floor level; the gallery heads +z out to its port. The most alien piece:
    the strongest mineral shine, the deepest courses of plates; far below, no light of its own, only depth."""
    m = L.Model("main_shaft_inner_lod%d" % lod)
    seed = 91
    dg = V(0, 0, 1)
    segs = 72 if lod == 0 else 36
    dy = 0.8 if lod == 0 else 2.5
    ys = [-MAIN_DEPTH]
    while ys[-1] < MAIN_UP - 1e-6:
        ys.append(min(MAIN_UP, ys[-1] + dy))
    rings = []
    for k, y in enumerate(ys):
        rib = lod == 0 and k % 3 == 1
        tilt = 0.35 * hsh(k, seed) if 0 < k < len(ys) - 1 else 0.0
        ph = hsh(seed, k) * math.tau
        row = []
        for s in range(segs):
            a = s / segs * math.tau
            yy = y + tilt * math.sin(a + ph)
            r = MAIN_R * (1.0 + 0.6 * bulge(a, yy * 0.15, seed))
            if rib:
                r -= 0.08 * (0.3 + 0.7 * (0.5 + 0.5 * math.sin(2 * a + k * 0.7)))
            row.append(V(math.sin(a) * r, yy, -math.cos(a) * r))
        rings.append(row)

    def cut(c):
        return c.z > MAIN_R - 1.2 and math.hypot(c.x, c.y - CY) < 0.985
    for k in range(len(rings) - 1):
        for s in range(segs):
            q = [rings[k][s], rings[k][(s + 1) % segs], rings[k + 1][(s + 1) % segs], rings[k + 1][s]]
            mid = sum(q, Vector()) / 4
            if cut(mid):
                continue
            col, shine = WALL_I, 0.7
            face_to(m, q, col, V(-mid.x, 0, -mid.z), shine)
    # far below: only the dark (no detail: the main hall is not built)
    for k in range(segs // 2):
        a0, a1 = k / (segs // 2) * math.tau, (k + 1) / (segs // 2) * math.tau
        face_to(m, [V(0, -MAIN_DEPTH, 0), V(math.sin(a0) * MAIN_R * 1.1, -MAIN_DEPTH, -math.cos(a0) * MAIN_R * 1.1),
                    V(math.sin(a1) * MAIN_R * 1.1, -MAIN_DEPTH, -math.cos(a1) * MAIN_R * 1.1)], C(0.05, 0.05, 0.055), V(0, 1, 0))

    def keep(q, is_floor):
        return not all(math.hypot(p.x, p.z) < MAIN_R - 0.02 for p in q)
    sweep(m, lambda s: (dg * (MAIN_R - 0.4 + s), V(-1, 0, 0), V(0, 1, 0)), MAIN_PORT - (MAIN_R - 0.4), "inner", lod, seed=9, keep=keep, rubble=False)
    if lod == 0:
        rng_pts = [(35, 3.0), (80, -2.5), (130, 6.0), (175, -6.0), (215, 1.5), (250, -10.0), (290, 9.0), (320, -4.0), (60, -12.0), (200, 12.0), (110, -8.5)]
        for n_, (ang, y) in enumerate(rng_pts):
            mouth(m, math.radians(ang + 7 * hsh(n_, seed)), y, n_)
        for q in range(40):  # (round 5: the most oddities of all, on the main shaft's walls)
            a = hsh(q, seed, 141) * math.tau
            y = -MAIN_DEPTH + 1.0 + (MAIN_DEPTH + MAIN_UP - 2.0) * hsh(q, seed, 143)
            if math.cos(a) < -0.85 and abs(y) < 2.0:
                continue  # (not over the gallery's mouth)
            at = V(math.sin(a), 0, -math.cos(a)) * (MAIN_R * 0.99) + V(0, y, 0)
            oddity(m, at, V(-math.sin(a), 0, math.cos(a)), V(0, 1, 0), seed * 23 + q)
        for k in range(7):  # the lip's teeth, grown up round the gallery's mouth, no two alike
            a = (k - 3) * 0.075 + 0.02 * hsh(k, seed)
            base = V(math.sin(a) * (MAIN_R + 0.05), 0.0 if k in (0, 6) else 1.4 + 0.5 * hsh(k, seed, 1), math.cos(a) * (MAIN_R + 0.05))
            if k in (0, 6):
                crystal(m, base + V(0, 0.3, 0), V(0.2 * (k - 3), 1.0, -0.6), 0.7 + 0.4 * hsh(k, seed), 0.14, 5, BONE_B, 0.8)
            else:
                crystal(m, base + V(0, 0.6, 0), V(0.1 * (k - 3), -0.3, -1.0), 0.4 + 0.4 * hsh(k, seed, 2), 0.1, 5, BONE, 0.7)
    return m


def mouth(m, a, y, n_):
    """Another drift's dark mouth on the main shaft's wall (lopsided), a bone collar round it."""
    c = V(math.sin(a) * (MAIN_R - 0.03), y, -math.cos(a) * (MAIN_R - 0.03))
    out = V(math.sin(a), 0, -math.cos(a))
    t = V(math.cos(a), 0, math.sin(a))
    up = V(0, 1, 0)
    n = 12
    rr = [0.9 * (1.0 + 0.12 * math.sin(2 * k / n * math.tau + n_) + 0.08 * math.sin(3 * k / n * math.tau + n_ * 2)) for k in range(n)]
    inner = [c + (t * math.cos(k / n * math.tau) + up * math.sin(k / n * math.tau)) * rr[k] for k in range(n)]
    outer = [c - out * 0.08 + (t * math.cos(k / n * math.tau) + up * math.sin(k / n * math.tau)) * (rr[k] + 0.22) for k in range(n)]
    face_to(m, inner, BLACK, -out)
    for k in range(n):
        face_to(m, [inner[k], inner[(k + 1) % n], outer[(k + 1) % n], outer[k]], BONE_B, -out, 0.7)


# --- the sleeper-drift skin ------------------------------------------------------------------------------------------------

def skin(lod):
    """A sleeper drift's seal: a thin skin over the whole bore (its outline the bores' END profile), faceted mineral
    (grown plates, pale veins), bulging toward the viewer (+z), its crown off centre. Placed at a port, facing back
    into the open tunnel."""
    m = L.Model("skin_inner_lod%d" % lod)
    prof = profile(lod)
    ks = [1.0, 0.72, 0.45, 0.2] if lod == 0 else [1.0, 0.5]
    off = V(0.12, 0.06, 0)
    rings = []
    for k in ks:
        row = []
        for px, py, fl, phi in prof:
            e = 1.0 if fl else 1.0 + end_dr(phi)
            p = V(px * e, CY + (py - CY) * e, 0)
            row.append(V(0, CY, 0) + (p - V(0, CY, 0)) * k + off * (1 - k) + V(0, 0, 0.12 * (1 - k * k)))
        rings.append(row)
    centre = V(0, CY, 0.12) + off
    n = len(prof)
    for j in range(len(rings) - 1):
        for i in range(n):
            q = [rings[j][i], rings[j][(i + 1) % n], rings[j + 1][(i + 1) % n], rings[j + 1][i]]
            col = mix(ASH, BONE, 0.5)
            face_to(m, [q[0], q[1], q[2]], col, V(0, 0, 1), 0.6)
            face_to(m, [q[0], q[2], q[3]], col, V(0, 0, 1), 0.6)
    for i in range(n):
        face_to(m, [rings[-1][i], rings[-1][(i + 1) % n], centre], BONE, V(0, 0, 1), 0.6)
    return m


# --- the gate mouth from inside ---------------------------------------------------------------------------------------------

GATE_R = 90.0  # g05's mouth radius (hive.json), m
BORE_M = 27.0  # the bore it narrows to, m (0.3 x GATE_R: the surface gate's throat)


def gate_prof():
    """The surface gate's funnel (tools/blender/hive_kit.py gate(), LOD0) in gate units: (r, h) from the collar down to
    the throat. Kept identical so the mouth matches on both sides of the load."""
    prof = [(1.3, 0.02), (1.1, 0.10), (1.0, 0.11), (0.92, 0.05)]
    nt = 14
    for k in range(2, nt + 1):
        t = k / nt
        r = 1.0 - 0.7 * t
        h = -GD * t ** 1.3
        if k % 2 == 1 and k < nt:
            r -= 0.018
            h += 0.006
        prof.append((r, h))
    prof += [(0.3, -GD - 0.06)]
    return prof


GATE_EXIT = V(0, -2.0, -2.6)  # the elbow's exit centre from the throat's, units


def bez(p0, p1, p2, p3, t):
    u = 1 - t
    return p0 * u ** 3 + p1 * (3 * u * u * t) + p2 * (3 * u * t * t) + p3 * t ** 3


def bez_d(p0, p1, p2, p3, t):
    u = 1 - t
    return (p1 - p0) * (3 * u * u) + (p2 - p1) * (6 * u * t) + (p3 - p2) * (3 * t * t)


def gate_elbow_path():
    d_exit = V(0, -math.tan(math.radians(20)), -1).normalized()
    p0 = V(0, 0.15, 0)
    p3 = GATE_EXIT
    return p0, p0 + V(0, -1.4, 0), p3 - d_exit * 1.3, p3


def gate(lod):
    """The gate mouth seen from below: the surface gate's funnel (its lining's rib rings, the lip broken down to the ramp
    on its +z side, the teeth, the daylight over it) above its throat, and the elbow taking the bore from the throat
    round into a drift descending at 20 degrees (-z). Origin: the elbow's exit floor centre (the first drift's port)."""
    m = L.Model("gate_outer_lod%d" % lod)
    rg = GATE_R / BORE_M
    shift = V(0, -(GATE_EXIT.y - CY), -GATE_EXIT.z)
    segs = 36 if lod == 0 else 18
    ramp_th = math.pi

    def ramp_k(th):
        d = abs((th - ramp_th + math.pi) % math.tau - math.pi)
        return max(0.0, 1.0 - d / 0.75) ** 1.5
    prof = gate_prof()
    h_t = -GD - 0.06
    rings = []
    for ri, (r, h) in enumerate(prof):
        row = []
        for s in range(segs):
            th = s / segs * math.tau
            rk = ramp_k(th)
            rr, hh = r, h
            if ri <= 3:
                hh = h * (1.0 - 0.85 * rk) + 0.01 * math.sin(s * 2.3)
                rr = r + 0.12 * rk * (1.3 - r)
            elif rk > 0.0 and h > -GD * 0.6:
                hh = h * (1.0 - 0.35 * rk)
            row.append(V(math.sin(th) * rr * rg, (hh - h_t) * rg, -math.cos(th) * rr * rg) + shift)
        rings.append(row)
    for k in range(len(rings) - 1):
        for s in range(segs):
            q = [rings[k][s], rings[k][(s + 1) % segs], rings[k + 1][(s + 1) % segs], rings[k + 1][s]]
            th = (s + 0.5) / segs * math.tau
            if k < 3:
                col = mix(ROCK[1], ROCK[3], 0.45)
            else:
                col = mix(ROCK[0], GRAPHITE, 0.35)
                if k % 2 == 0 and ramp_k(th) < 0.3 and (s * 5 + k) % 7 != 0:
                    col = shade(col, 1.3)  # (the lining's rib rings, as on the surface)
            mid = sum(q, Vector()) / 4
            face_to(m, q, col, V(0, 1, 0) + V(shift.x - mid.x, 0, shift.z - mid.z) * 0.02)
    if lod == 0:  # the teeth on the rim, black against the daylight
        for c in range(6):
            th0 = (c + 0.5) / 6 * math.tau
            for k in range(3):
                th = th0 + (k - 1) * 0.12
                if ramp_k(th) > 0.05:
                    continue
                rd = V(math.sin(th), 0, -math.cos(th))
                base = rd * (1.03 * rg) + V(0, (0.11 - h_t) * rg, 0) + shift
                crystal(m, base, (rd * 0.5 + V(0, 1, 0)).normalized(), (0.2 + 0.12 * ((c + k) % 3)) * rg, 0.025 * rg, 5, mix(ASH, BONE, 0.4), 0.0)
    # the daylight through the mouth: a pale disc over the rim (the dusty sky)
    sky_y = (0.11 - h_t + 0.5) * rg
    sr = 1.7 * rg
    for k in range(24):
        a0, a1 = k / 24 * math.tau, (k + 1) / 24 * math.tau
        face_to(m, [V(0, sky_y, 0) + shift, V(math.sin(a0) * sr, sky_y, -math.cos(a0) * sr) + shift,
                    V(math.sin(a1) * sr, sky_y, -math.cos(a1) * sr) + shift], SKY, V(0, -1, 0), 0.0, 1.0)
    # the elbow: throat (a circle, the funnel's) round to the drift (the END profile), the floor flattening as it turns
    p0, p1, p2, p3 = gate_elbow_path()
    n = 14 if lod == 0 else 6
    frames = []
    for k in range(n + 1):
        t = k / n
        c = bez(p0, p1, p2, p3, t)
        tg = bez_d(p0, p1, p2, p3, t).normalized()
        X = V(1, 0, 0)
        y1 = X.cross(tg).normalized()
        w = smooth(0.55, 1.0, t)
        Y = (y1 * (1 - w) + V(0, 1, 0) * w).normalized()
        frames.append((c - Y * CY + shift, X, Y, t))
    sch = [(f[3], "rough" if 0 < k < n else "end", -1) for k, f in enumerate(frames)]
    fr = {round(f[3], 6): f for f in frames}

    def frame(s):
        # (between the frames: the nearest one's; the rough wall's tilts never ask between them here)
        key = min(fr, key=lambda kk: abs(kk - s))
        return fr[key][:3]
    sweep(m, frame, 1.0, "outer", lod, seed=11, sch=sch, flat=lambda s: smooth(0.35, 0.85, s), end_w=lambda s: smooth(0.6, 1.0, s))
    return m


# --- the manifest -----------------------------------------------------------------------------------------------------------

def vjs(v):
    return [round(v.x, 5), round(v.y, 5), round(v.z, 5)]


def manifest(tris):
    """Ports (floor centre, outward heading as yaw degrees), volumes (seg: a bore between two CENTRES, the floor 0.6
    under them, rw its walls' radius for collision; room: a vertical chamber with a dome (hole: its floor's hole);
    vault: the hall; well: a vertical shaft whose floor is its bottom), solids (columns) and lights, in unit space."""
    P = {}

    def seg(a, b, floor=True, rw=RW):
        return {"t": "seg", "a": vjs(a), "b": vjs(b), "r": 1.0, "rw": rw, "floor": floor}
    P["drift"] = {"tiers": TIERS, "lods": 2, "variants": len(WANDER), "ports": [{"p": [0, 0, 0], "yaw": 180.0}, {"p": [0, 0, -LP], "yaw": 0.0}],
                  "vols": [seg(V(0, CY, 0), V(0, CY, -LP))], "len": LP}
    we, _, _ = wedge_frame(LW)
    P["wedge"] = {"tiers": TIERS, "lods": 2, "ports": [{"p": [0, 0, 0], "yaw": 180.0}, {"p": vjs(we), "yaw": -WEDGE}],
                  "vols": [seg(V(0, CY, 0), we + V(0, CY, 0))], "len": LW, "rc": RC, "deg": WEDGE}
    for name, yaws in HUBS.items():
        P[name] = {"tiers": TIERS, "lods": 2, "ports": [{"p": vjs(heading(y) * HUB_PORT), "yaw": y} for y in yaws],
                   "vols": [{"t": "room", "c": [0, 0, 0], "r": HUB_R, "h": HUB_WALL + 0.5}] +
                           [seg(heading(y) * 1.2 + V(0, CY, 0), heading(y) * HUB_PORT + V(0, CY, 0)) for y in yaws],
                   "lights": [{"p": [0, HUB_TOP - 0.6, 0], "range": 2.6}]}
    du, dd = heading(PIT_UP_YAW), heading(PIT_DOWN_YAW)
    y_open = dome_y(PIT_HOLE, HUB_R, HUB_WALL, HUB_TOP)
    P["hub_pit"] = {"tiers": ["inner"], "lods": 2,
                    "ports": [{"p": vjs(heading(y) * HUB_PORT), "yaw": y} for y in PIT_YAWS] +
                             [{"p": vjs(dd * (PIT_HOLE + 0.6) + V(0, -PIT_D, 0)), "yaw": PIT_DOWN_YAW},
                              {"p": vjs(du * (PIT_HOLE + 0.6) + V(0, PIT_UP, 0)), "yaw": PIT_UP_YAW}],
                    "vols": [{"t": "room", "c": [0, 0, 0], "r": HUB_R, "h": HUB_WALL + 0.5, "hole": PIT_HOLE}] +
                            [seg(heading(y) * 1.2 + V(0, CY, 0), heading(y) * HUB_PORT + V(0, CY, 0)) for y in PIT_YAWS] +
                            # (rf: its floor's radius, the hole's as drawn: the walls are drawn in, the floor isn't, or a
                            # ring round the hole had no floor at all; 2026-10-25)
                            [{"t": "well", "c": [0, 0, 0], "r": PIT_HOLE * 0.92, "rf": PIT_HOLE, "y0": -PIT_D, "y1": 0.5},
                             {"t": "well", "c": [0, 0, 0], "r": PIT_HOLE * 0.92, "y0": y_open - 0.5, "y1": PIT_UP + 1.5, "floor": False},
                             seg(dd * 0.4 + V(0, -PIT_D + CY, 0), dd * (PIT_HOLE + 0.6) + V(0, -PIT_D + CY, 0)),
                             seg(du * (PIT_HOLE - 0.3) + V(0, PIT_UP + CY, 0), du * (PIT_HOLE + 0.6) + V(0, PIT_UP + CY, 0))],
                    "lights": [{"p": [0, HUB_TOP - 0.6, 0], "range": 2.6}], "levels": [-PIT_D, 0.0, PIT_UP]}
    P["chimney"] = {"tiers": ["inner"], "lods": 2,
                    "ports": [{"p": vjs(heading(yaw) * (CHIM_R + 0.6) + V(0, y, 0)), "yaw": yaw} for yaw, y, _ in CHIM_PORTS],
                    "vols": [{"t": "well", "c": [0, 0, 0], "r": CHIM_R, "y0": 0.0, "y1": CHIM_H + 1.5}] +
                            [seg(heading(yaw) * (CHIM_R - sh - 0.2) + V(0, y + CY, 0), heading(yaw) * (CHIM_R + 0.6) + V(0, y + CY, 0))
                             for yaw, y, sh in CHIM_PORTS],
                    "lights": [{"p": [0, 2.0, 0], "range": 3.0}, {"p": [0, 7.5, 0], "range": 3.0}], "h": CHIM_H,
                    "levels": [y for _, y, _ in CHIM_PORTS]}
    P["hall_old_"] = {"tiers": ["inner"], "lods": 2,
                 "ports": [{"p": [0, 0, 0], "yaw": 180.0}, {"p": [0, 0, -HALL_L], "yaw": 0.0}] +
                          [{"p": [sx * (HALL_W + 0.6), 0, z], "yaw": -90.0 * sx} for sx in (-1, 1) for z in HALL_SIDE_Z],
                 "vols": [{"t": "vault", "c": [0, 0, -HALL_L / 2], "w": HALL_W, "l": HALL_L / 2, "h": HALL_H}] +
                         [seg(V(sx * 3.6, CY, z), V(sx * (HALL_W + 0.6), CY, z)) for sx in (-1, 1) for z in HALL_SIDE_Z],
                 "solids": [{"c": [x, z], "r": 0.42 * kr, "lean": [lx / HALL_H, lz / HALL_H]} for x, z, kr, lx, lz in PILLARS] +
                           [{"c": [SPINDLE[0], SPINDLE[1]], "r": SPINDLE[2] * 1.1}],
                 "lights": [{"p": [0, 2.2, -2.2], "range": 5.0}, {"p": [0, 2.2, -7.8], "range": 5.0},
                            {"p": [-3.0, 1.2, -5.0], "range": 3.0}, {"p": [3.0, 1.2, -5.0], "range": 3.0}]}
    P.pop("hall_old_")
    P["hall"] = vault_manifest(HALL_SPEC, ["inner"], PILLARS, SPINDLE, lights=[{"p": [0, 2.2, -2.2], "range": 5.0}, {"p": [0, 2.2, -7.8], "range": 5.0},
                                                                      {"p": [-3.0, 1.2, -5.0], "range": 3.0}, {"p": [3.0, 1.2, -5.0], "range": 3.0}])
    for cn, spec in CAVERNS.items():
        P[cn] = vault_manifest(spec, TIERS)
    for tn, k in TAPERS.items():
        P[tn] = taper_manifest(k)
    for h in WELL_HS:
        P["well%d" % h] = {"tiers": ["inner"], "lods": 2,
                           "ports": [{"p": vjs(heading(0.0) * WELL_PORT), "yaw": 0.0},
                                     {"p": vjs(heading(WELL_TOP_YAW) * WELL_PORT + V(0, h, 0)), "yaw": WELL_TOP_YAW}],
                           "vols": [{"t": "well", "c": [0, 0, 0], "r": WELL_R, "y0": 0.0, "y1": h + 1.6},
                                    seg(heading(0.0) * 0.9 + V(0, CY, 0), heading(0.0) * WELL_PORT + V(0, CY, 0)),
                                    seg(heading(WELL_TOP_YAW) * (WELL_R - 0.55) + V(0, h + CY, 0), heading(WELL_TOP_YAW) * WELL_PORT + V(0, h + CY, 0))],
                           "lights": [{"p": [0, h * 0.5, 0], "range": 2.5}], "h": h, "levels": [0.0, float(h)]}
    P["main_shaft"] = {"tiers": ["inner"], "lods": 2, "ports": [{"p": [0, 0, MAIN_PORT], "yaw": 180.0}],
                       # (the shaft itself: open space past the gallery, no floor (it falls away), its walls at about
                       # their drawn radius (MAIN_R and half the bulge): rounds fly out over the rim to its far wall)
                       "vols": [seg(V(0, CY, MAIN_PORT), V(0, CY, MAIN_R + 0.1)),
                                {"t": "well", "c": [0, 0, 0], "r": round(MAIN_R * 1.06, 4), "y0": -MAIN_DEPTH, "y1": MAIN_UP,
                                 "floor": False}],
                       "lights": [{"p": [0, 3.0, 0], "range": 5.0}], "r": MAIN_R}
    p0, p1, p2, p3 = gate_elbow_path()
    shift = V(0, -(GATE_EXIT.y - CY), -GATE_EXIT.z)
    gv = []
    prev = None
    for k in range(9):
        c = bez(p0, p1, p2, p3, k / 8) + shift
        if prev is not None:
            tg = (c - prev)
            steep = abs(tg.y) / max(1e-6, math.hypot(tg.x, tg.z)) > 0.75
            gv.append(seg(prev, c, floor=not steep, rw=0.85))
        prev = c
    rg = GATE_R / BORE_M
    gv.append({"t": "well", "c": vjs(shift * V(1, 0, 1)), "r": 0.95, "y0": shift.y - 0.6, "y1": shift.y + 1.3, "floor": False})
    P["gate"] = {"tiers": ["outer"], "lods": 2, "ports": [{"p": [0, 0, 0], "yaw": 0.0}], "vols": gv,
                 "sun": {"p": vjs(shift + V(0, (0.6) * rg, 0)), "range": 6.0},
                 "throat": vjs(shift), "rim_y": round((0.11 + GD + 0.06) * rg + shift.y, 4)}
    P["skin"] = {"tiers": ["inner"], "lods": 2, "ports": [], "vols": []}
    return {"bore": {"cy": CY, "fx": FX, "rw": RW, "units": "radius 1"}, "lattice_deg": WEDGE, "pieces": P, "tris": tris}


# --- build ---------------------------------------------------------------------------------------------------------------

SHARP_DEG = 38.0


def tone(p, bore):
    """A broad, smooth tone (0.84 .. 1.16) over tens of metres (unit space: 1 = 27 m), no patches. On a bore piece it
    depends on x and y only, so every piece's end rings take the same tone and the joints stay seamless."""
    z = 0.0 if bore else p.z
    v = 0.55 * math.sin(0.9 * p.x + 0.7 * p.y + 0.6 * z + 0.4) + 0.45 * math.sin(-0.6 * p.x + 1.1 * p.y - 0.8 * z + 2.1)
    return 0.84 + 0.32 * (0.5 + 0.5 * v)


def tone_pass(m):
    bore = m.name.startswith(("drift", "wedge", "taper", "skin"))
    faces = []
    for pts, uvs, uv2s, cols, sm in m.faces:
        faces.append((pts, uvs, uv2s, [shade(c, tone(q, bore)) for q, c in zip(pts, cols)], sm))
    m.faces = faces


def main():
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    for ob in list(bpy.data.objects):
        bpy.data.objects.remove(ob)
    models = []
    for tier in TIERS:
        for lod in (0, 1):
            models += [drift(v, tier, lod) for v in range(len(WANDER))]
            models.append(wedge(tier, lod))
            for tn in TAPERS:
                models.append(taper(tn, tier, lod))
            for cn, spec in CAVERNS.items():
                models.append(vault_piece(cn, spec, tier, lod))
            for name in HUBS:
                models.append(hub(name, tier, lod))
    for lod in (0, 1):
        models.append(hall(lod))
        for h in WELL_HS:
            models.append(well(h, lod))
        models.append(chimney(lod))
        models.append(pit_hub(lod))
        models.append(main_shaft(lod))
        models.append(skin(lod))
        models.append(gate(lod))
    tris = {}
    for m in models:
        tris[m.name] = m.tris()
        print("  %-26s %6d tris" % (m.name, m.tris()))
    for m in models:
        tone_pass(m)
    # (round 4: smooth shading, normals shared; edges sharper than SHARP_DEG stay hard: the ribs', ledges', plates'
    # and crystals' creases)
    obs = [m.build(sharp_deg=SHARP_DEG) for m in models]
    os.makedirs(os.path.join(OUT, "src"), exist_ok=True)
    L.export(obs, os.path.join(OUT, "hive_tunnel_kit.glb"))
    with open(os.path.join(OUT, "hive_tunnel_kit.json"), "w", encoding="utf8") as f:
        json.dump(manifest(tris), f, indent=1)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, "src", "hive_tunnel_kit.blend"))
    print("HIVE TUNNEL KIT exported to", OUT)
    for a in args:
        if a.startswith("render="):
            render(obs, a[7:])


def render(obs, out):
    """Look-dev stills (Workbench, vertex colours): the kit laid out in a row."""
    os.makedirs(out, exist_ok=True)
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_WORKBENCH"
    sc.display.shading.light = "STUDIO"
    sc.display.shading.color_type = "VERTEX"
    sc.display.shading.show_shadows = False
    sc.display.shading.show_cavity = True
    sc.display.shading.show_backface_culling = True
    sc.render.resolution_x = 1600
    sc.render.resolution_y = 900
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    sc.collection.objects.link(cam)
    sc.camera = cam
    cam.data.clip_end = 5000
    by = {ob.name: ob for ob in obs}
    lay = [("drift_v0_outer_lod0", 0), ("drift_v3_mid_lod0", 3.2), ("drift_v1_inner_lod0", 6.4), ("hub_b_outer_lod0", 11.5),
           ("hub_a_mid_lod0", 18.0), ("hub_pit_inner_lod0", 24.5), ("chimney_inner_lod0", 31.0), ("well4_inner_lod0", 37.0),
           ("skin_inner_lod0", 41.0), ("hall_inner_lod0", 48.0)]
    for ob in obs:
        ob.hide_render = True
    for name, x in lay:
        ob = by[name]
        ob.hide_render = False
        ob.location = (x, 0, 0)

    def shot(name, loc, target, lens):
        cam.location = loc
        d = Vector(target) - Vector(loc)
        cam.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()
        cam.data.lens = lens
        sc.render.filepath = os.path.join(out, name + ".png")
        bpy.ops.render.render(write_still=True)
    if sc.world:
        sc.world.color = (0.12, 0.12, 0.13)
    shot("kit_lineup", (25, -32, 19), (25, 0.5, 2.0), 21)


main()
