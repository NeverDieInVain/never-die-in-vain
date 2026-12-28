"""The FORT-LASER CLASS (scripts/big_fort_laser.gd). THE MODEL IS DEPIBON'S (sent to the Developer, 2026-12-24): its shape and its
texture are used as they came, only scaled to the Fort-class's 66 m and the colours made stronger (PX). What this script adds is the motion.

  blender --background --factory-startup --disable-autoexec --offline-mode <their .blend> --python tools/blender/big_fort_laser.py -- <pack dir>
  "$G" --headless --audio-driver Dummy --path . --script tools/vat_import.gd -- --pack=<pack dir> \\
      --out=res://assets/beta/fort_laser/fort_laser --albedo=<pack dir>/albedo.png --lods=13000:170,5000:420,1500:1000

Their mesh is one skin with no rig. Each vertex is given to the part it's on (the body, three heads, two rear tails, the barb,
twelve legs), blended over a short way at the join, and every frame of the Fort-class's own cycles (the same names, order and
timings as fort_v1.py's, fewer frames) is worked out here and written as a VAT pack (vatlib.py's files). A leg is one stiff
spike: it turns about its collar and slides a little in it so that its foot stays where it's planted.

THE FORT-CLASS'S EIGHT KNEES are eight of the twelve collars: each side's three outer legs (L0 L1 L2 front to rear) and its inner
front one (L3). The inner middle and rear legs (L4 L5) walk but can't be shot off: the game counts and sends eight.

cycles.json also carries what the game needs to know about the body ("tracks": points through every frame; "hide_r", "marks").
Also written: the stinger's cord with their barb on its end (assets/beta/fort_laser/fort_laser_cord.glb).
"""
import json
import math
import os
import sys

import bpy
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
OUT = os.path.join(ROOT, "assets", "beta", "fort_laser")
PACK = sys.argv[sys.argv.index("--") + 1]
HEIGHT = 66.0
SPIKE_AT, SPIKE_TIP = 39.5, 47.71  # (fort_v1.py: where a barb sits on the cord, and its point)


def sstep(a, b, x):
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3 - 2 * t)


# --- their mesh, one vertex per texture corner -----------------------------------------------------------
src = bpy.data.objects["lforte"]
me = src.data
me.calc_loop_triangles()
nv, nt = len(me.vertices), len(me.loop_triangles)
P = np.empty(nv * 3)
me.vertices.foreach_get("co", P)
P = P.reshape(-1, 3)
TV = np.empty(nt * 3, int)
me.loop_triangles.foreach_get("vertices", TV)
TL = np.empty(nt * 3, int)
me.loop_triangles.foreach_get("loops", TL)
UV = np.empty(len(me.loops) * 2)
me.uv_layers.active.data.foreach_get("uv", UV)
UV = UV.reshape(-1, 2)[TL]
LN = np.empty(len(me.loops) * 3)
me.corner_normals.foreach_get("vector", LN)
LN = LN.reshape(-1, 3)[TL]
img = [n.image for n in me.materials[0].node_tree.nodes if n.type == "TEX_IMAGE"][0]
W, H = img.size
PX = np.empty(W * H * 4, dtype=np.float32)
img.pixels.foreach_get(PX)
PX = PX.reshape(H, W, 4)
RAW = PX[:, :, :3].copy()  # (as it came: the eyes are found by their blue)
# Brighter and stronger, each colour's own hue kept (the Developer 2026-12-24: "color looks dark and washed out"): as it came
# it was half the Fort-class's brightness and a quarter of its saturation, near black under the game's light.
lum = np.maximum(PX[:, :, :3] @ np.array([0.2126, 0.7152, 0.0722], dtype=np.float32), 1e-4)[:, :, None]
PX[:, :, :3] = np.clip(lum ** 0.8 * 1.35 * (1 + (PX[:, :, :3] / lum - 1) * 1.65), 0, 1)
img.pixels.foreach_set(PX.ravel())
PX = PX[:, :, :3]
os.makedirs(PACK, exist_ok=True)
img.filepath_raw = os.path.join(PACK, "albedo.png")
img.file_format = "PNG"
img.save()
used = P[np.unique(TV)]
zmin = used[:, 2].min()
S = HEIGHT / (used[:, 2].max() - zmin)
key = np.concatenate([TV[:, None], np.round(UV * 8192)], 1).astype(int)
_, first, IDX = np.unique(key, axis=0, return_index=True, return_inverse=True)
IDX = IDX.reshape(-1)
OF = TV[first]
N = len(first)
U = P[OF].copy()
U[:, 2] -= zmin  # (their units, feet at 0: the measures below are in these)
uv = UV[first]
nrm = np.zeros((nv, 3))
np.add.at(nrm, TV, LN)
nrm = nrm[OF]
nrm /= np.maximum(np.linalg.norm(nrm, axis=1), 1e-9)[:, None]
tris = IDX.reshape(-1, 3)
col = RAW[np.clip((uv[:, 1] * H).astype(int), 0, H - 1), np.clip((uv[:, 0] * W).astype(int), 0, W - 1)]
print("MODEL %d vertices (%d with the texture's seams), %d triangles, x %.2f" % (len(used), N, nt, S))
x, y, z = U.T
V = U * S  # metres

# --- the parts ---------------------------------------------------------------------------------------------
FOOT = {"0": (0.668, -0.300), "1": (0.668, -0.048), "2": (0.668, 0.214), "3": (0.096, -0.300), "4": (0.096, -0.048), "5": (0.096, 0.214)}
COLLAR = 0.76
W_ = {}  # part -> each vertex's weight
PIV = {}  # part -> its joint (m)
LEG = {}
NEAR = {}
for sd, sg in (("L", -1.0), ("R", 1.0)):
    for k, (fx, fy) in FOOT.items():
        f = np.array([sg * fx, fy, 0.0])
        top = np.array([sg * (0.44 if k < "3" else 0.325), fy + 0.035, COLLAR])
        g = top * 0.66 / COLLAR + f * (1 - 0.66 / COLLAR)
        near = (abs(z - 0.66) < 0.05) & (np.hypot(x - g[0], y - g[1]) < 0.09)  # (its shaft just under the collar, clear of the others: the line on up)
        q = U[near]
        top[:2] = f[:2] + ((q[:, :2].min(0) + q[:, :2].max(0)) / 2 - f[:2]) * COLLAR / 0.66
        t = z / COLLAR
        ax = f[None, :] + (top - f)[None, :] * t[:, None]
        d = np.hypot(x - ax[:, 0], y - ax[:, 1])
        w = np.where((d < 0.085) & (z < 0.86), 1.0 - sstep(0.735, 0.80, z), 0.0)
        n = sd + k
        W_[n] = w
        NEAR[n] = d
        PIV[n] = top * S
        LEG[n] = {"H": top * S, "F": f * S, "side": sg, "inner": k > "2"}
        LEG[n]["L"] = np.linalg.norm(LEG[n]["F"] - LEG[n]["H"])
near = np.min(list(NEAR.values()), axis=0)  # (two collars nearly touch: each vertex on its nearest leg only)
for n in LEG:
    W_[n] = np.where(NEAR[n] <= near + 1e-9, W_[n], 0.0)
W_["barb"] = np.where((abs(x) < 0.07) & (z < 0.80) & (y < -0.33), 1.0 - sstep(-0.40, -0.345, y), 0.0)
PIV["barb"] = np.array([0.0, -0.355, 0.70]) * S
W_["head"] = np.where((abs(x) < 0.22) & (z > 1.25), (1.0 - sstep(-0.55, -0.30, y)) * sstep(1.25, 1.38, z), 0.0)
PIV["head"] = np.array([0.0, -0.36, 1.48]) * S
for sd, sg in (("L", -1.0), ("R", 1.0)):
    on_ = (x * sg > 0.24)
    W_["head" + sd] = np.where(on_ & (z > 1.06), (1.0 - sstep(-0.62, -0.46, y)) * sstep(1.06, 1.15, z), 0.0)
    PIV["head" + sd] = np.array([sg * 0.40, -0.50, 1.24]) * S
    W_["tail" + sd] = np.where(on_ & (z < 1.5), sstep(0.42, 0.62, y), 0.0)
    PIV["tail" + sd] = np.array([sg * 0.39, 0.45, 1.16]) * S
tot = sum(W_.values())
print("PARTS overlap", round(float(tot.max()), 3))
assert tot.max() < 1.001, "a vertex on two parts"
W_["body"] = np.maximum(0.0, 1.0 - tot)
PIV["body"] = np.array([0.0, 0.0, 1.15]) * S
print("PARTS", {k: int((w > 0.5).sum()) for k, w in W_.items()})

# --- the eyes: the nine dark blue balls -------------------------------------------------------------------
nb = {}
for a, b, c in TV.reshape(-1, 3).tolist():
    nb.setdefault(a, set()).update((b, c))
    nb.setdefault(b, set()).update((a, c))
    nb.setdefault(c, set()).update((a, b))
blue_v = np.zeros(nv, bool)
mean = np.zeros((nv, 3))  # (each vertex's colour, over its texture corners)
np.add.at(mean, OF, col)
mean /= np.maximum(np.bincount(OF, minlength=nv), 1)[:, None]
blue_v[(mean[:, 2] > mean[:, 0] * 1.8) & (mean[:, 2] > 0.06)] = True
seen, balls = set(), []
for i in np.nonzero(blue_v)[0].tolist():
    if i in seen:
        continue
    st, k = [i], []
    seen.add(i)
    while st:
        a = st.pop()
        k.append(a)
        for b in nb.get(a, ()):
            if blue_v[b] and b not in seen:
                seen.add(b)
                st.append(b)
    if len(k) > 9:
        q = P[k] - [0, 0, zmin]
        balls.append((q.min(0) + q.max(0)) / 2)
assert len(balls) == 9, "nine eyes, not %d" % len(balls)
balls = np.array(balls)
order = []
# (any number of them well spread over the three heads: the middle's top, each side's outer, ...)
for hx, what in ((0, "top"), (-0.4, "out"), (0.4, "out"), (0, "l"), (0, "r"), (-0.4, "top"), (0.4, "top"), (-0.4, "in"), (0.4, "in")):
    g = [i for i in range(9) if abs(balls[i][0] - hx) < 0.15]
    top = max(g, key=lambda i: balls[i][2])
    low = sorted((i for i in g if i != top), key=lambda i: balls[i][0])
    order.append({"top": top, "l": low[0], "r": low[1], "out": low[0] if hx < 0 else low[1], "in": low[1] if hx < 0 else low[0]}[what])
assert len(set(order)) == 9
EYE = []
eye_of = np.full(N, -1)
for e, i in enumerate(order):
    c = balls[i]
    d = np.linalg.norm(U - c, axis=1)
    eye_of[(d < 0.056) & blue_v[OF]] = e
    hx = 0.0 if abs(c[0]) < 0.15 else math.copysign(0.4, c[0])
    way = np.array([(c[0] - hx) * 7.0 + hx * 0.9, -1.0, 0.12])
    EYE.append({"c": c * S, "way": way / np.linalg.norm(way), "part": "head" if hx == 0 else ("headL" if hx < 0 else "headR")})
print("EYES", [(int((eye_of == e).sum()), EYE[e]["c"].round(1).tolist()) for e in range(9)])

# --- its hide as spheres, each riding with its part: [part, centre, radius] (their units) ----------------
HIDE = [["head", (0, -0.76, 1.54), 0.115], ["head", (0, -0.58, 1.53), 0.14],
        ["body", (0, -0.33, 1.42), 0.22], ["body", (0, -0.12, 1.37), 0.26], ["body", (0, 0.12, 1.28), 0.24], ["body", (0, -0.26, 1.1), 0.21],
        ["body", (0, -0.12, 0.86), 0.23], ["body", (0, 0.08, 1.0), 0.23]]
for sd, sg in (("L", -1.0), ("R", 1.0)):
    HIDE += [["head" + sd, (sg * 0.395, -0.74, 1.27), 0.105], ["head" + sd, (sg * 0.395, -0.60, 1.25), 0.12], ["body", (sg * 0.395, -0.58, 0.87), 0.12]]
    HIDE += [["body", (sg * 0.385, yy, 1.03), rr] for yy, rr in ((-0.42, 0.2), (-0.23, 0.205), (-0.04, 0.205), (0.15, 0.205), (0.33, 0.18))]
    HIDE += [["tail" + sd, (sg * 0.39, 0.52, 1.14), 0.11], ["tail" + sd, (sg * 0.39, 0.72, 1.09), 0.085]]
hc = np.array([h[1] for h in HIDE], float)
hr = np.array([h[2] for h in HIDE])
meat = (sum(W_[n] for n in LEG) < 0.1) & (W_["barb"] < 0.1) & ~((col[:, 0] > col[:, 1] * 1.4) & (z > 1.2)) & (col.max(1) > 0.09)
dd = (np.linalg.norm(U[meat][:, None] - hc[None], axis=2) - hr).min(1) * S
print("HIDE %d spheres: the mesh off them (m), 5 / 25 / 50 / 75 / 95%%: %s" % (len(HIDE), np.percentile(dd, [5, 25, 50, 75, 95]).round(1)))
for i in np.argsort(-dd)[::60][:8]:
    print("   far out", U[meat][i].round(2), round(float(dd[i]), 1), "m")
for i in np.argsort(dd)[::60][:8]:
    print("   far in", U[meat][i].round(2), round(float(dd[i]), 1), "m")


# --- the motion ---------------------------------------------------------------------------------------------
def rx(a):
    c, s = math.cos(a), math.sin(a)
    return np.array([[1, 0, 0], [0, c, -s], [0, s, c]])


def ry(a):
    c, s = math.cos(a), math.sin(a)
    return np.array([[c, 0, s], [0, 1, 0], [-s, 0, c]])


def rz(a):
    c, s = math.cos(a), math.sin(a)
    return np.array([[c, -s, 0], [s, c, 0], [0, 0, 1]])


def eul(pitch=0.0, yaw=0.0, roll=0.0):
    """pitch +: the front (-y) up; yaw about z; roll about y (fort_v1.eul)."""
    return rz(yaw) @ rx(-pitch) @ ry(roll)


def about(p, R, d=(0, 0, 0)):
    return R, p - R @ p + np.array(d, float)


def mul(a, b):
    return a[0] @ b[0], a[0] @ b[1] + a[1]


def on(T, p):
    return T[0] @ p + T[1]


def turn_to(a, b):
    """The least turn from direction a to b."""
    a, b = a / np.linalg.norm(a), b / np.linalg.norm(b)
    v, c = np.cross(a, b), float(a @ b)
    K = np.array([[0, -v[2], v[1]], [v[2], 0, -v[0]], [-v[1], v[0], 0]])
    return np.eye(3) + K + K @ K / (1.0 + c)


SLIDE = []


def pose(p):
    g = p.get
    B = about(PIV["body"], eul(g("pitch", 0.0), g("yaw", 0.0), g("roll", 0.0)), (0, g("dy", 0.0), g("dz", 0.0)))
    T = {"body": B}
    for n in ("head", "headL", "headR", "tailL", "tailR", "barb"):
        a = g(n, (0.0, 0.0))
        T[n] = mul(B, about(PIV[n], eul(a[0], a[1])))
    feet = g("feet", {})
    for n, L in LEG.items():
        h = on(B, L["H"])
        f = feet[n](h) if callable(feet.get(n)) else np.array(feet.get(n, L["F"]), float)
        d = f - h
        R = turn_to(L["F"] - L["H"], d)
        T[n] = (R, f - R @ L["F"])  # (stiff: turned about the collar, slid along itself so its foot is on f)
        SLIDE.append(abs(np.linalg.norm(d) - L["L"]))
    return T


def foot(n, dx=0.0, dy=0.0, dz=0.0):
    L = LEG[n]
    return L["F"] + [dx * L["side"], dy, dz]


def looks(u, amp=1.0):
    """The three heads look about, each to its own beat; the rear tails and the barb sway (whole beats: it loops)."""
    w = math.tau * u
    s = math.sin
    return {"head": (amp * (0.03 * s(w + 0.4) + 0.015 * s(2 * w)), amp * (0.09 * s(w) + 0.03 * s(3 * w + 0.6))),
            "headL": (amp * (0.035 * s(w + 2.1) + 0.015 * s(2 * w + 1)), amp * (0.07 * s(w + 1.7) + 0.03 * s(2 * w + 0.3))),
            "headR": (amp * (0.035 * s(w + 4.0) + 0.015 * s(2 * w + 3)), amp * (0.07 * s(w + 3.9) + 0.03 * s(2 * w + 2.2))),
            "tailL": (amp * 0.06 * s(w + 0.9), amp * (0.12 * s(w + 2.0) + 0.04 * s(2 * w))),
            "tailR": (amp * 0.06 * s(w + 3.3), amp * (0.12 * s(w + 4.4) + 0.04 * s(2 * w + 1))),
            "barb": (amp * (0.05 * s(w) + 0.03 * s(2 * w + 1.9)), amp * (0.09 * s(w + 1.3) + 0.04 * s(3 * w + 2.6)))}


STRIDE, DUTY, LIFT = 13.0, 0.68, 4.0
PHASE = {"L2": 0.0, "L1": 0.17, "L0": 0.34, "L5": 0.5, "L4": 0.67, "L3": 0.84}
PHASE.update({"R" + k[1]: (v + 0.5) % 1.0 for k, v in list(PHASE.items())})


def p_idle(u):
    w = math.tau * u
    return {"dz": 0.35 * math.sin(w), "pitch": 0.008 * math.sin(w), "roll": 0.006 * math.sin(w + 0.7), **looks(u, 1.2)}


def p_walk(u):
    w = math.tau * u
    feet = {}
    for n in LEG:
        s = (u - PHASE[n]) % 1.0
        if s < DUTY:
            feet[n] = foot(n, 0.0, STRIDE * DUTY * (s / DUTY - 0.5), 0.0)  # (planted: back at just the pace the body goes on)
        else:
            k = (s - DUTY) / (1.0 - DUTY)
            e = k * k * (3 - 2 * k)
            feet[n] = foot(n, (0.0 if LEG[n]["inner"] else 2.0) * math.sin(math.pi * k), STRIDE * DUTY * (0.5 - e), LIFT * math.sin(math.pi * k))
    return {"feet": feet, "dz": 0.3 * math.cos(w * 3) - 0.2, "roll": 0.012 * math.sin(w), "yaw": 0.01 * math.sin(w), "pitch": 0.006 * math.sin(2 * w), **looks(u, 0.9)}


def p_stab(t, n):
    up = sstep(0.0, 0.8, t)
    down = sstep(1.0, 1.18, t)
    out = sstep(1.55, 2.2, t)
    f = foot(n)
    f = f + (foot(n, 3.0, -21.0, 15.0) - f) * up
    f = f + (foot(n, -1.0, -15.0, 0.0) - f) * down
    f = f + (foot(n) - f) * out
    tr = 0.006 * math.sin(t * 40.0) * up * (1 - down)
    b = 1 - out
    p = looks(t / 2.2, 0.5)
    p.update({"feet": {n: f}, "pitch": (0.045 * up - 0.12 * down) * b + tr, "roll": -0.03 * up * b * LEG[n]["side"], "dz": -2.6 * down * b,
              "head": (-0.08 * down * b, -0.1 * LEG[n]["side"] * up * b)})
    return p


def p_slap(t, side):
    coil = sstep(0.0, 0.55, t) * (1.0 - sstep(0.65, 0.77, t))
    swing = sstep(0.65, 0.95, t) * (1.0 - sstep(1.3, 1.9, t))
    tr = 0.005 * math.sin(t * 38.0) * sstep(0.3, 0.65, t) * (1.0 - swing)
    turn = side * (0.12 * coil - 0.16 * swing)
    p = {"feet": {n: foot(n, 2.0 * (coil + swing)) for n in LEG if LEG[n]["side"] * side < 0 and not LEG[n]["inner"]}, "yaw": side * (0.1 * coil - 0.16 * swing) + tr,
         "roll": side * (0.035 * coil - 0.05 * swing), "dz": -1.2 * coil - 0.5 * swing, "pitch": 0.015 * coil}
    for h in ("head", "headL", "headR"):
        p[h] = (-0.04 * coil, -turn)
    p["tailL"] = p["tailR"] = (0.0, -2.0 * turn)
    p["barb"] = (0.06 * coil - 0.05 * swing, 1.5 * turn)
    return p


def p_acid(t):
    up = sstep(0.0, 0.7, t) * (1.0 - sstep(0.7, 0.95, t))
    spray = sstep(0.7, 0.95, t) * (1.0 - sstep(2.9, 3.8, t))
    tr = 0.006 * math.sin(t * 47.0) * spray
    sweep = 0.12 * math.sin((t - 0.7) * 2.6) * spray
    p = looks(t / 3.8, 0.5)
    p.update({"feet": {n: foot(n, 1.5 * spray) for n in ("L0", "R0")}, "pitch": 0.02 * up - 0.05 * spray + tr, "dz": 0.8 * up - 1.6 * spray,
              "yaw": 0.25 * sweep, "head": (0.16 * up - 0.24 * spray + 2.0 * tr, sweep)})
    return p


def p_death(t):
    """The legs give, the outer ones splaying out, the inner ones folding fore and aft: down on its belly."""
    g = sstep(0.2, 2.6, t)
    feet = {}
    for n, L in LEG.items():
        i = int(n[1]) % 3
        k = sstep(0.1, 2.2 + 0.2 * i, t)
        to = np.array([L["side"] * (0.35 if L["inner"] else 1.0), (-1.0, 1.0 if L["inner"] else -0.25, 1.0)[i] * (2.2 if L["inner"] else 0.5), 0.0])
        o = (L["F"] - L["H"]) * [1, 1, 0]
        d = o / np.linalg.norm(o) * (1 - k) + to / np.linalg.norm(to) * k

        def f(h, d=d / np.linalg.norm(d), L=L):
            return np.array([h[0], h[1], 0.0]) + d * math.sqrt(max(L["L"] ** 2 - h[2] ** 2, 1.0)) + [0, 0, 0.8 * g]
        feet[n] = f
    return {"feet": feet, "dz": -21.0 * g, "pitch": 0.04 * g, "roll": 0.05 * g, "head": (-0.2 * g, 0.15 * g), "headL": (-0.22 * g, 0.12 * g),
            "headR": (-0.25 * g, -0.1 * g), "tailL": (0.1 * g, 0.2 * g), "tailR": (0.12 * g, -0.1 * g), "barb": (0.25 * g, 0.3 * g)}


# (fort_v1.CYCLES: the same names in the same order, so a pose recorded off one plays on the other; "lash" is never used)
CYCLES = [("idle", p_idle, 24, True, 6.0), ("walk", p_walk, 36, True, 2.6), ("stab_l", lambda t: p_stab(t, "L0"), 32, False, 2.2),
          ("stab_r", lambda t: p_stab(t, "R0"), 32, False, 2.2), ("lash", lambda t: p_idle(0.0), 2, False, 2.4), ("death", p_death, 28, False, 3.5),
          ("slap_r", lambda t: p_slap(t, 1.0), 24, False, 1.9), ("slap_l", lambda t: p_slap(t, -1.0), 24, False, 1.9), ("acid", p_acid, 24, False, 3.8)]


def gd(a):
    """Blender's frame to Godot's: (x, z, y)."""
    return np.asarray(a)[..., [0, 2, 1]]


part_w = [(n, np.nonzero(w > 1e-4)[0], w[w > 1e-4]) for n, w in W_.items()]
spike = np.nonzero(W_["barb"] > 0.5)[0]
point = V[spike[np.argmin(V[spike][:, 1])]]
pts = {}  # name -> (part, point)
for i in range(8):
    n = "LR"[i // 4] + str(i % 4)
    pts["knee%d" % i] = (n + "+body", LEG[n]["H"])
    pts["foot%d" % i] = (n, LEG[n]["F"])
    pts["hip%d" % i] = ("body", LEG[n]["H"] + (LEG[n]["H"] - LEG[n]["F"]) / LEG[n]["L"] * 6.0)
for i, n in enumerate(("L4", "L5", "R4", "R5")):
    pts["stay_top%d" % i] = ("body", LEG[n]["H"])
    pts["stay_foot%d" % i] = (n, LEG[n]["F"])
pts["base"] = ("barb", PIV["barb"])
pts["point"] = ("barb", point)
pts["barb_mid"] = ("barb", (PIV["barb"] + point) / 2)
pts["mouth"] = ("head", np.array([0.0, -0.87, 1.44]) * S)
for i, h in enumerate(HIDE):
    pts["hide%d" % i] = (h[0], np.array(h[1], float) * S)
for i, e in enumerate(EYE):
    pts["eye%d" % i] = (e["part"], e["c"])
    pts["way%d" % i] = (e["part"], e["c"] + e["way"])
tracks = {k: [] for k in pts}
meta, row = [], 0
with open(os.path.join(PACK, "pos.bin"), "wb") as fp, open(os.path.join(PACK, "nrm.bin"), "wb") as fn:
    for name, fnc, frames, loop, dur in CYCLES:
        SLIDE.clear()
        low = 1e9
        for k in range(frames):
            T = pose(fnc(k / frames if loop else dur * k / (frames - 1)))
            q, r = np.zeros((N, 3)), np.zeros((N, 3))
            for n, i, w in part_w:
                q[i] += w[:, None] * (V[i] @ T[n][0].T + T[n][1])
                r[i] += w[:, None] * (nrm[i] @ T[n][0].T)
            r /= np.maximum(np.linalg.norm(r, axis=1), 1e-9)[:, None]
            low = min(low, q[:, 2].min())
            fp.write(gd(q).astype("<f4").tobytes())
            fn.write(gd(r).astype("<f4").tobytes())
            for t, (n, p) in pts.items():
                a = on(T[n], p) if "+" not in n else (on(T[n[:2]], p) + on(T["body"], p)) / 2
                tracks[t] += [round(float(c), 3) for c in gd(a)]
        meta.append({"name": name, "start": row, "frames": frames, "fps": 0, "loop": loop})
        row += frames
        print("CYCLE %-7s %2d frames: lowest %.1f m, a leg slides up to %.1f m in its collar" % (name, frames, low, max(SLIDE)))

# --- the lower details, on its own vertices (grappler_v3's collapse) ----------------------------------------
import grappler_v3 as G3  # noqa: E402
gm = bpy.data.meshes.new("lod")
gm.from_pydata([tuple(v) for v in V], [], [tuple(int(a) for a in t) for t in tris])
grp = np.ones(N, int)
grp[(W_["head"] + W_["headL"] + W_["headR"]) > 0.5] = 2
grp[spike] = 3
leg_of = np.full(N, -1)
for i in range(8):
    n = "LR"[i // 4] + str(i % 4)
    grp[W_[n] > 0.5] = 10 + i
    leg_of[W_[n] > 0.5] = i
ga = gm.attributes.new("grp", "INT", "POINT")
ga.data.foreach_set("value", grp.astype(np.int32))
gl = gm.uv_layers.new(name="TexUV")
gl.data.foreach_set("uv", uv[np.array([l.vertex_index for l in gm.loops])].astype(np.float32).ravel())
go = bpy.data.objects.new("lod", gm)
bpy.context.scene.collection.objects.link(go)
lods = G3._qem_chain(go, [13000, 5000, 1500])
print("LODS", [len(l) // 3 for l in lods])

# (the winding: Godot's front is clockwise and the axis swap already mirrors it, so theirs is kept as it is; vat_import.gd swaps
# "lod_lists", so those are swapped here first)
c0 = np.zeros((N, 4))
c0[:, 0], c0[:, 1] = uv[:, 0], 1.0 - uv[:, 1]
json.dump({"vertex_count": N, "verts": gd(V).round(5).ravel().tolist(), "normals": gd(nrm).round(4).ravel().tolist(), "colors": [1] * (N * 4),
           "uv": [0.0, 3.0] * N, "groups": grp.tolist(), "tris": tris.ravel().tolist(), "custom0": c0.round(6).ravel().tolist(),
           "lod_lists": [[int(a) for t in range(0, len(l), 3) for a in (l[t], l[t + 2], l[t + 1])] for l in lods]}, open(os.path.join(PACK, "mesh.json"), "w"))
marks = [[int(i), int(leg_of[i])] for i in np.nonzero(leg_of >= 0)[0]] + [[int(i), 9] for i in spike] + [[int(i), 20 + int(eye_of[i])] for i in np.nonzero(eye_of >= 0)[0]]
json.dump({"vertex_count": N, "total_frames": row, "cycles": meta, "len": {c[0]: c[4] for c in CYCLES}, "tracks": tracks, "marks": [a for m in marks for a in m],
           "hide_r": [round(h[2] * S, 2) for h in HIDE], "stay_r": 1.7, "spike_len": round(float(np.linalg.norm(point - PIV["barb"])), 2),
           "credit": "Model by depibon"}, open(os.path.join(PACK, "cycles.json"), "w"))
print("PACK %d vertices, %d frames -> %s; the barb %.1f m" % (N, row, PACK, np.linalg.norm(point - PIV["barb"])))

# --- the stinger out: the Fort-class's cord in this one's grey, their barb on its end ------------------------
bpy.ops.import_scene.gltf(filepath=os.path.join(ROOT, "assets", "beta", "fort", "fort_tentacle.glb"))
cord = [o for o in bpy.context.selected_objects if o.type == "MESH"][0]
cm = cord.data
mask = [False] * len(cm.vertices)
for lp, d in zip(cm.loops, cm.uv_layers[0].data):
    mask[lp.vertex_index] |= d.uv.x > 0.5
cc = cm.color_attributes[0]
keep = [i for i in range(len(cm.vertices)) if not mask[i]]
new = {o: k for k, o in enumerate(keep)}
pos = [tuple(cm.vertices[i].co) for i in keep]
cl = [None] * len(keep)
for lp in cm.loops:
    if not mask[lp.vertex_index]:
        c = cc.data[lp.index if cc.domain == "CORNER" else lp.vertex_index].color
        k = 0.2126 * c[0] + 0.7152 * c[1] + 0.0722 * c[2]
        cl[new[lp.vertex_index]] = (k * 0.76, k * 0.745, k * 0.70)
faces = [tuple(new[v] for v in p.vertices) for p in cm.polygons if not any(mask[v] for v in p.vertices)]
nc = len(pos)
bset = set(np.nonzero(W_["barb"] > 0.35)[0].tolist())
bt = [t for t in tris.tolist() if all(i in bset for i in t)]
ax = (point - PIV["barb"]) / np.linalg.norm(point - PIV["barb"])
sx = np.array([1.0, 0, 0]) - ax * ax[0]
sx /= np.linalg.norm(sx)
fr = np.stack([sx, ax, np.cross(sx, ax)])  # (its length along the cord's +y)
k = (SPIKE_TIP - SPIKE_AT) / np.linalg.norm(point - PIV["barb"])
print("CORD: their barb at %.2f of its size on the end (the Fort-class's reach is a fixed %.1f m of barb)" % (k, SPIKE_TIP - SPIKE_AT))
for tri in bt:  # (its texture as vertex colours: each triangle cut in 16 to carry it)
    a, b, c = (V[i] for i in tri)
    ua, ub, uc = (uv[i] for i in tri)
    g = {}
    for i in range(5):
        for j in range(5 - i):
            w = (1 - (i + j) / 4, i / 4, j / 4)
            p = fr @ (a * w[0] + b * w[1] + c * w[2] - PIV["barb"]) * k
            t = ua * w[0] + ub * w[1] + uc * w[2]
            s = PX[min(H - 1, max(0, int(t[1] * H))), min(W - 1, max(0, int(t[0] * W)))]
            g[i, j] = len(pos)
            pos.append((p[0], p[1] + SPIKE_AT, p[2]))
            cl.append(tuple(float(v) ** 2.2 * 1.6 for v in s))  # (fort_tentacle.gdshader darkens a barb by about that)
    for i in range(4):
        for j in range(4 - i):
            faces.append((g[i, j], g[i + 1, j], g[i, j + 1]))
            if i + j < 3:
                faces.append((g[i + 1, j], g[i + 1, j + 1], g[i, j + 1]))
nm = bpy.data.meshes.new("fort_laser_cord")
nm.from_pydata([tuple(float(v) for v in p) for p in pos], [], faces)
a = nm.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
for i, c in enumerate(cl):
    a.data[i].color = (*c, 1.0)
ul = nm.uv_layers.new(name="mask")
for lp in nm.loops:
    ul.data[lp.index].uv = (1.0 if lp.vertex_index >= nc else 0.0, 0.0)
for p in nm.polygons:
    p.use_smooth = True
nm.materials.append(cm.materials[0])
no = bpy.data.objects.new("fort_laser_cord", nm)
bpy.context.scene.collection.objects.link(no)
for o in bpy.context.scene.objects:
    o.select_set(o == no)
os.makedirs(OUT, exist_ok=True)
bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, "fort_laser_cord.glb"), use_selection=True, export_vertex_color="ACTIVE", export_animations=False)
print("CORD %d vertices, %d faces" % (len(pos), len(faces)))
