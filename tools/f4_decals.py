"""The F-4 Gekishin's livery decal slots (the Developer 2026-11-11: "Livery system needs checking for the new F4 mech ...
decals dont"). The F-4 came in with no decal anchors (MechV3.ASSETS["f4"] had no "decals"), so MechV3.build_decals put
nothing on it. As tools/blender/k89_decals.py does for the Kagerou: each of Livery.SLOTS gets a spot on a flat plate,
found by casting rays onto the exported model (assets/tsf/f4/f4_torso.glb: read only), its point, the plate's facing and
the decal's up, in its part's frame (Godot axes; the glb's vertices are already in each part's own frame). Never the head.

Each spot is checked flat: rays through the decal's corners and edge midpoints must land on a plate facing within FLAT_DEG
of the centre's, no deeper or prouder than FLAT_DZ, so a decal never floats over a step or sinks into one. A spot that
fails is reported and left out (move it, don't loosen the check).

Run: python tools/f4_decals.py [f16|f15|t94]  (writes assets/tsf/<model>/<model>_decals.json; f4 when none given)
     python tools/f4_decals.py [f16] --check    (writes nothing; exit 1 when the saved spots aren't the model's any more.
     RUN IT AGAIN after re-exporting a model: the F-4's nose went 0.5 m back on 2026-11-13 and its chest decal stayed
     hanging in the air until a player saw it, 2026-12-13; tools/quick_check.sh runs --check on every model now)
"""
import json
import os
import struct
import sys

import numpy as np

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
MODEL = next((a for a in sys.argv[1:] if not a.startswith("--")), "f4")
GLB = os.path.join(ROOT, "assets", "tsf", MODEL, MODEL + "_torso.glb")
OUT = os.path.join(ROOT, "assets", "tsf", MODEL, MODEL + "_decals.json")
LIFT = 0.03  # metres off the plate (no z-fighting)
FLAT_DEG = 12.0
FLAT_DZ = 0.12

# slot, part, ray origin, ray direction, the decal's up, its size (metres), in the part's frame (the left side's; the
# right side's are mirrored in x). The F-4 faces -z.
SLOTS = [
    # (the shoulder blocks' front face: its outer half, beside the lamp strip; and again on their back face)
    ("l_shoulder", "padl", (-1.45, 0.05, -10.0), (0, 0, 1), (0, 1, 0), 0.9),
    ("l_shoulder", "padl", (-0.4, 0.35, 10.0), (0, 0, -1), (0, 1, 0), 0.9),
    # (the chest: the flat front plate's left half (the machine's left, -x), clear of the round port on its right)
    ("chest", "torso", (-0.38, 2.45, -10.0), (0, 0, 1), (0, 1, 0), 0.65),
    # (the back: the diamond in the middle of the backpack's hexagon, between its two lamps)
    ("back", "torso", (0.0, 2.75, 10.0), (0, 0, -1), (0, 1, 0), 0.6),
    # (the legs: the thigh's outer face, below its square hatch)
    ("l_leg", "thighl", (-10.0, -1.8, 0.35), (1, 0, 0), (0, 1, 0), 0.9),
    # (no "jump", as on the Kagerou (the Developer 2026-10-15: decals on the jump units didn't look right); the slot shows
    # nothing on the F-4)
]
# The F-16 (the Developer 2026-11-11: decals for it, as the Gekishin's; its plates are small and faceted: each spot the biggest flat
# face found there, so a little smaller)
SLOTS_F16 = [
    # (the shoulder blocks' front face, its lower outer corner; and again on their back face)
    ("l_shoulder", "padl", (-0.35, -0.6, -10.0), (0, 0, 1), (0, 1, 0), 0.6),
    ("l_shoulder", "padl", (-0.35, -0.6, 10.0), (0, 0, -1), (0, 1, 0), 0.6),
    # (the chest: the nose's upper front face, on the boarding hatch)
    ("chest", "torso", (0.0, 3.8, -10.0), (0, 0, 1), (0, 1, 0), 0.5),
    # (the back: the eject door's upper middle)
    ("back", "torso", (0.0, 4.1, 10.0), (0, 0, -1), (0, 1, 0), 0.6),
    # (the legs: the thigh's outer face, its front half: the one spot flat on both thighs (they aren't mirror images))
    ("l_leg", "thighl", (-10.0, -1.0, -0.9), (1, 0, 0), (0, 1, 0), 0.75),
]
# The F-15 (the Developer 2026-12-03: "it wants full livery system implementing"): more faceted again, each spot the biggest flat
# plate found there (rays cast straight down each plate's own facing).
SLOTS_F15 = [
    # (the shoulder blocks' front face, its raised outer half above the joint's hexagon; and again on their back face)
    ("l_shoulder", "padl", (-0.86, 1.02, -10.0), (0, 0, 1), (0, 1, 0), 0.7),
    ("l_shoulder", "padl", (-0.86, 1.02, 10.0), (0, 0, -1), (0, 1, 0), 0.7),
    # (the chest: the prow's upper face, on the centre line)
    ("chest", "torso", (0.0, 2.3746 + 6.0 * 0.3696, -3.0192 - 6.0 * 0.9292), (0, -0.3696, 0.9292), (0, 1, 0), 0.4),
    # (the back: the flat plate at the top of the backpack)
    ("back", "torso", (0.0, 2.96, 10.0), (0, 0, -1), (0, 1, 0), 0.7),
    # (the legs: the knee guard's outer face, the big plate standing up the front of the thigh: its own part, "kguardl")
    ("l_leg", "kguardl", (-0.8982 - 6.0 * 0.9598, 1.9369 - 6.0 * 0.1048, -1.6737 - 6.0 * 0.2605), (0.9598, 0.1048, 0.2605), (0, 1, 0), 0.6),
]
# The Type-94 Shiranui (the Developer 2026-12-12: "addedto livery system"): its plates are narrow and turned every way, so again the
# biggest flat plate found for each, the rays straight down its own facing (measured at its size in the game: no scale).
SLOTS_T94 = [
    # (the shoulder blocks: the upright plate closing their outer end, the one big flat face on them)
    ("l_shoulder", "padl", (-2.938 - 6.0 * 0.951, 0.978 + 6.0 * 0.23, 0.555 + 6.0 * 0.206), (0.951, -0.23, -0.206), (0, 1, 0), 1.0),
    # (the chest: the dark panel under the prow, on the centre line)
    ("chest", "torso", (0.0, 2.34 - 6.0 * 0.482, -2.471 - 6.0 * 0.876), (0, 0.482, 0.876), (0, 1, 0), 0.75),
    # (the back: the flat plate in the middle of the backpack)
    ("back", "torso", (0.0, 3.352 - 6.0 * 0.118, 2.609 + 6.0 * 0.993), (0, 0.118, -0.993), (0, 1, 0), 0.8),
    # (the legs: the thigh's outer face, above the knee)
    ("l_leg", "thighl", (-0.754 - 6.0 * 0.992, -2.294 + 6.0 * 0.08, -0.233 + 6.0 * 0.094), (0.992, -0.08, -0.094), (0, 1, 0), 0.7),
]
if MODEL == "t94":
    SLOTS = SLOTS_T94
if MODEL == "f16":
    SLOTS = SLOTS_F16
if MODEL == "f15":  # (the spots were read off his model as it came: it is 6.3% bigger now, tools/blender/f15_prep.py SCALE)
    SLOTS = [(a, b, tuple(v * 1.063 for v in p), n, u, s) for a, b, p, n, u, s in SLOTS_F15]
MIRROR = {"l_shoulder": "r_shoulder", "l_leg": "r_leg", "jump": "jump", "chest": None, "back": None}


def load(path):
    b = open(path, "rb").read()
    n = struct.unpack("<I", b[12:16])[0]
    j = json.loads(b[20:20 + n])
    off = 20 + n
    bl = struct.unpack("<I", b[off:off + 4])[0]
    bin_ = b[off + 8:off + 8 + bl]

    def acc(i):
        a = j["accessors"][i]
        bv = j["bufferViews"][a["bufferView"]]
        k = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}[a["type"]]
        dt = {5126: np.float32, 5123: np.uint16, 5125: np.uint32, 5121: np.uint8}[a["componentType"]]
        arr = np.frombuffer(bin_, dtype=dt, count=a["count"] * k, offset=bv.get("byteOffset", 0) + a.get("byteOffset", 0))
        return arr.reshape(-1, k) if k > 1 else arr

    parts = {}
    for nd in j["nodes"]:
        if "mesh" not in nd:
            continue
        part = nd["name"].split("_", 1)[0]
        for pr in j["meshes"][nd["mesh"]]["primitives"]:
            p = acc(pr["attributes"]["POSITION"]).astype(np.float64)
            idx = acc(pr["indices"]) if "indices" in pr else np.arange(len(p))
            parts.setdefault(part, []).append(p[np.asarray(idx).reshape(-1, 3)])
    parts = {k: np.concatenate(v) for k, v in parts.items()}
    # (the hull's moving plates: the chest nose (the boarding hatch, its bolt) in the torso frame, the eject door about its own pivot
    # (f4_game_export.py ACCESS, DOOR_PIVOT): a decal on one rides it (MechV3.build_decals), so the hull is cast as one surface and
    # each hit remembers whose plate it was. Their positions are written in the torso frame like the hull's.)
    owner = {"torso": "torso", "hatch": "hatch", "hbolt": "hatch", "door": "door"}
    hull, who = [], []
    for k, o in owner.items():
        if k in parts:
            t = parts[k] + (door_pivot() if k == "door" else 0.0)
            hull.append(t)
            who += [o] * len(t)
    parts["torso"] = np.concatenate(hull)
    parts["torso_who"] = who
    return parts


def door_pivot():
    import re
    src = open(os.path.join(ROOT, "tools", "blender", "f4_game_export.py"), encoding="utf-8").read()
    m = re.search(r"^%sDOOR_PIVOT = \(([^)]*)\)" % ("F16_" if MODEL == "f16" else ""), src, re.M)
    return np.array([float(v) for v in m.group(1).split(",")]) if m else np.zeros(3)


def ray(tris, o, d):
    """The nearest hit (t, normal facing the ray) of a ray on triangles, or None (Moller-Trumbore, vectorised)."""
    o = np.asarray(o, float)
    d = np.asarray(d, float) / np.linalg.norm(d)
    v0, e1, e2 = tris[:, 0], tris[:, 1] - tris[:, 0], tris[:, 2] - tris[:, 0]
    p = np.cross(d, e2)
    det = (e1 * p).sum(1)
    ok = np.abs(det) > 1e-9
    inv = np.where(ok, 1.0 / np.where(ok, det, 1.0), 0.0)
    s = o - v0
    u = (s * p).sum(1) * inv
    q = np.cross(s, e1)
    v = (q * d).sum(1) * inv
    t = (e2 * q).sum(1) * inv
    hit = ok & (u >= 0) & (v >= 0) & (u + v <= 1) & (t > 1e-6)
    if not hit.any():
        return None
    i = np.where(hit)[0][np.argmin(t[hit])]
    n = np.cross(e1[i], e2[i])
    n /= np.linalg.norm(n)
    if n.dot(d) > 0:
        n = -n
    return t[i], n, i


def place(parts, slot, part, org, d, up, size):
    tris = parts.get(part)
    if tris is None:
        return None, "no part %s" % part
    h = ray(tris, org, d)
    if h is None:
        return None, "missed"
    t0, n, hit_i = h[0], h[1], h[2]
    owner = parts[part + "_who"][hit_i] if part + "_who" in parts else part
    dn = np.asarray(d, float) / np.linalg.norm(d)
    pos = np.asarray(org, float) + dn * t0
    upv = np.asarray(up, float)
    y = upv - n * upv.dot(n)
    y /= np.linalg.norm(y)
    x = np.cross(y, n)
    worst_a, worst_z, proud = 0.0, 0.0, 0.0
    for a in (-0.5, 0.0, 0.5):
        for b in (-0.5, 0.0, 0.5):
            if a == 0.0 and b == 0.0:
                continue
            c = pos + (x * a + y * b) * size
            hh = ray(tris, c + n * 2.0, -n)
            if hh is None:
                return None, "corner (%.1f, %.1f) off the part" % (a, b)
            if part + "_who" in parts and parts[part + "_who"][hh[2]] != owner:
                return None, "straddles the %s / %s seam" % (owner, parts[part + "_who"][hh[2]])
            dz = abs(hh[0] - 2.0)
            proud = max(proud, 2.0 - hh[0])  # (the plate standing above the decal's plane there: lift it clear)
            ang = np.degrees(np.arccos(np.clip(hh[1].dot(n), -1, 1)))
            worst_a, worst_z = max(worst_a, ang), max(worst_z, dz)
    if worst_a > FLAT_DEG or worst_z > FLAT_DZ:
        return None, "not flat: %.0f deg, %.2f m" % (worst_a, worst_z)
    p = pos + n * (LIFT + proud)
    return {"slot": slot, "part": owner, "pos": [round(float(v), 4) for v in p], "nrm": [round(float(v), 4) for v in n],
            "up": [float(v) for v in up], "size": size}, "on %s, flat to %.0f deg, %.2f m, lifted %.2f m" % (owner, worst_a, worst_z, LIFT + proud)


def main():
    parts = load(GLB)
    todo = []
    for s in SLOTS:
        todo.append(s)
        slot, part, org, d, up, size = s
        ms = MIRROR.get(slot)
        if ms and part[-1] == "l":
            todo.append((ms, part[:-1] + "r", (-org[0], org[1], org[2]), (-d[0], d[1], d[2]), up, size))
    out, bad = [], 0
    for s in todo:
        e, why = place(parts, *s)
        print("%-11s %-7s %s" % (s[0], s[1], why))
        if e is None:
            bad += 1
        else:
            out.append(e)
    if "--check" in sys.argv:
        with open(OUT) as f:
            old = json.load(f)
        stale = [] if len(old) == len(out) else ["%d spots saved, %d found" % (len(old), len(out))]
        for a, b in zip(old, out):
            off = float(np.linalg.norm(np.subtract(a["pos"], b["pos"])))
            if (a["slot"], a["part"]) != (b["slot"], b["part"]) or off > 0.02:
                stale.append("%s: saved on %s, now %s, %.2f m off" % (a["slot"], a["part"], b["part"], off))
        print("DECALS %s: %s" % (MODEL, "OK" if not stale else "STALE, run it without --check: " + "; ".join(stale)))
        sys.exit(1 if stale else 0)
    else:
        with open(OUT, "w") as f:
            json.dump(out, f, indent=1)
        print("wrote %s (%d spots, %d left out)" % (OUT, len(out), bad))


if __name__ == "__main__":
    main()
