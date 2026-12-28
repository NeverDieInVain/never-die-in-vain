"""The Shiranui's trace (the Developer 2026-11-07: "build the Shiranui ... same skeleton as the Kagerou"; their
four-view concept art-inbox/shiranui/concept_4view.webp, through Meshy as a 3D REFERENCE ONLY:
models-inbox/s94b/s94b_meshy.glb). Measures the reference part by part into OUR skeleton's part frames and writes
the plates' key points: tools/blender/data/s94_trace.json, which tools/blender/s94_torso.py hulls into clean
angular plates (nothing of Meshy's mesh goes into the game).

Each part: the reference's segment between its two joints, turned straight onto our bone (MechModel.RIG), scaled to
its length, cut into slabs; each slab's support points in a fixed set of directions (an angular convex plate with
the slab's real cross-section: kite, wedge...). Colour by the reference's paint (dark: navy).

Run (system Python, numpy + scipy): python tools/s94_trace.py <dump.npz>
(the dump: tools/blender/s94_trace_dump.py -- out.npz: the reference's vertices, triangles and colours)
"""
import json
import math
import os
import sys

import numpy as np

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "tools", "blender", "data", "s94_trace.json")
S = 10.4  # the reference to metres (its neck, shoulders, hips and ankles land on RIG's at this scale)
BULK = 1.12  # (the Developer: "too skinny": limbs filled out across, not along)

d = np.load(sys.argv[1])
V, C = d["v"].astype(np.float64), d["c"]
LUM = C.mean(1)


def dirs(n_az=16, els=(-55, -25, 0, 25, 55)):
    out = [(0, 0, 1), (0, 0, -1)]
    for e in els:
        for k in range(n_az):
            a = 2 * math.pi * k / n_az + (math.pi / n_az if e % 2 else 0)
            ce = math.cos(math.radians(e))
            out.append((ce * math.cos(a), ce * math.sin(a), math.sin(math.radians(e))))
    return np.array(out)


DIRS = dirs()


def frame(A, B, mirror_x=True):
    """Part frame: origin A, -y along A->B; x = the reference's -x (our right is its -x), z = its +y (back)."""
    u = (B - A) / np.linalg.norm(B - A)
    ex = np.array([-1.0, 0, 0]) - u * (-u[0])
    ex /= np.linalg.norm(ex)
    ez = np.cross(ex, -u)  # right-handed: x, y (= -u), z
    if ez[1] < 0:
        ez = -ez
    return u, ex, ez


def to_part(P, A, u, ex, ez, ky=1.0, bulk=BULK):
    q = P - A
    return np.stack([q @ ex * S * bulk, -(q @ u) * S * ky, q @ ez * S * bulk], 1)


def support(Q):
    """The slab's support points in DIRS (deduplicated): an angular convex plate."""
    if len(Q) < 8:
        return []
    c = Q.mean(0)
    idx = np.unique(np.argmax((Q - c) @ DIRS.T, axis=0))
    pts = Q[idx]
    keep = []
    for p in pts:  # (merge points closer than 6 cm: no slivers)
        if all(np.linalg.norm(p - k) > 0.06 for k in keep):
            keep.append(p)
    return [[round(float(a), 3) for a in p] for p in keep]


def slabs(Q, L, cuts, axis=1, dark=0.22, name=""):
    """Q in the part frame; cuts along the axis (descending for y). One plate per slab, overlapping its
    neighbours by 4 cm (no gaps at the facets)."""
    out = []
    for a, b in zip(cuts, cuts[1:]):
        lo, hi = min(a, b) - 0.04, max(a, b) + 0.04
        m = (Q[:, axis] >= lo) & (Q[:, axis] <= hi)
        pts = support(Q[m])
        if pts:
            dk = float((L[m] < dark).mean())
            out.append({"n": "%s%.1f" % (name, a), "c": "dk" if dk > 0.5 else "lt", "p": pts})
    return out


def rings(Q, L, ys, band=0.22, n=8, axis=1, name="", c="lt", rot=0.5):
    """ONE plate through flat sections at ys (each from the points within band of it): each section's support
    points in n directions across the axis, laid flat at its height. Long flat facets between sections (round 4b:
    slabs stacked read as rubble)."""
    ax = [i for i in range(3) if i != axis]
    out = []
    for y in ys:
        m = np.abs(Q[:, axis] - y) <= band
        if m.sum() < 6:
            continue
        P = Q[m][:, ax]
        c0 = P.mean(0)
        for k in range(n):
            a = 2 * math.pi * (k + rot) / n
            dvec = np.array([math.cos(a), math.sin(a)])
            p = P[np.argmax((P - c0) @ dvec)]
            q = [0.0, 0.0, 0.0]
            q[ax[0]], q[ax[1]], q[axis] = float(p[0]), float(p[1]), float(y)
            if all(np.linalg.norm(np.array(q) - np.array(o)) > 0.06 for o in out):
                out.append(q)
    return [{"n": name, "c": c, "p": [[round(a, 3) for a in q] for q in out]}]


def loft(Q, L, ys, band=0.12, n=12, axis=1, name="", c="lt"):
    """ONE plate lofted through the reference's real sections at ys (round 4c: hulls lost its curves): each
    section's outline as the furthest point in n angle bins round the section's own centre (concave kept: the
    hollows and the S-curve), laid flat at its height. The section centres follow the limb's real line."""
    ax = [i for i in range(3) if i != axis]
    out = []
    for y in ys:
        m = np.abs(Q[:, axis] - y) <= band
        if m.sum() < 12:
            continue
        P = Q[m][:, ax]
        c0 = (P.min(0) + P.max(0)) / 2
        d = P - c0
        ang = np.arctan2(d[:, 1], d[:, 0])
        r = np.hypot(d[:, 0], d[:, 1])
        b = ((ang + math.pi) / (2 * math.pi) * n).astype(int) % n
        rr = np.full(n, np.nan)
        for k in range(n):
            if (b == k).any():
                rr[k] = np.percentile(r[b == k], 97)
        for k in range(n):  # (an empty bin: its neighbours' mean)
            if np.isnan(rr[k]):
                nb = [rr[(k + j) % n] for j in (-1, 1) if not np.isnan(rr[(k + j) % n])]
                rr[k] = np.mean(nb) if nb else np.nanmean(rr)
        ring_ = []
        for k in range(n):
            a = -math.pi + 2 * math.pi * (k + 0.5) / n
            q = [0.0, 0.0, 0.0]
            q[ax[0]], q[ax[1]], q[axis] = float(c0[0] + rr[k] * math.cos(a)), float(c0[1] + rr[k] * math.sin(a)), float(y)
            ring_.append([round(v, 3) for v in q])
        out.append(ring_)
    return [{"n": name, "c": c, "rings": out}]


def sel(A, B, r, t0=-0.05, t1=1.05, extra=None):
    u = (B - A) / np.linalg.norm(B - A)
    q = V - A
    t = q @ u / np.linalg.norm(B - A)
    rad = np.linalg.norm(q - np.outer(q @ u, u), axis=1)
    m = (t >= t0) & (t <= t1) & (rad <= r)
    if extra is not None:
        m &= extra
    return m


trace = {}
# --- Legs (the reference's right leg, x < 0; ours mirrored for the left). Joints read off its front and side views.
HIP = np.array([-0.13, 0.0, 0.02])
KNEE = np.array([-0.235, 0.045, -0.39])
ANKLE = np.array([-0.33, 0.06, -0.80])
right = V[:, 0] < -0.05
# thigh: below the skirts (z < -0.07) to past the knee
u, ex, ez = frame(HIP, KNEE)
m = sel(HIP, KNEE, 0.17, 0.12, 1.08, right)
Q = to_part(V[m], HIP, u, ex, ez, ky=4.4 / (np.linalg.norm(KNEE - HIP) * S))
trace["thigh"] = loft(Q, LUM[m], [-0.7, -1.4, -2.1, -2.8, -3.5, -4.1, -4.5], name="t")
# shin: the knee down to the ankle (the shin's length 4.6)
u, ex, ez = frame(KNEE, ANKLE)
m = sel(KNEE, ANKLE, 0.17, -0.12, 1.0, right)
Q = to_part(V[m], KNEE, u, ex, ez, ky=4.6 / (np.linalg.norm(ANKLE - KNEE) * S))
trace["shin"] = loft(Q, LUM[m], [0.3, -0.4, -1.2, -2.0, -2.8, -3.6, -4.3, -4.75], name="s")
# foot: below the ankle, upright (the foot stays flat); squashed to RIG's ankle height (1.2 over the sole); cut
# front to back
m = right & (V[:, 2] < -0.775) & (np.abs(V[:, 0] - ANKLE[0]) < 0.2)
u, ex, ez = frame(ANKLE, ANKLE + np.array([0, 0, -1.0]))
Q = to_part(V[m], ANKLE, u, ex, ez, bulk=1.05)
Q[:, 1] *= 1.2 / ((ANKLE[2] + 0.952) * S)
trace["foot"] = loft(Q, LUM[m], [-3.5, -2.8, -2.0, -1.2, -0.4, 0.4, 1.2, 1.9, 2.4], axis=2, band=0.2, name="f")

os.makedirs(os.path.dirname(OUT), exist_ok=True)
json.dump(trace, open(OUT, "w"), indent=0)
for k, v in trace.items():
    print(k, len(v), "plates", sum(len(p.get("p", p.get("rings", []))) for p in v), "points/rings", [p["c"] for p in v])
