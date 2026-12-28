"""The hub camera solve: recover the painting's camera from hub.png (least squares over measured structure).

Model: a pinhole with a vertical image plane (pitch 0) and a shifted principal point, i.e. a shift lens /
Godot's PROJECTION_FRUSTUM with a frustum offset. Why pitch 0: every true vertical in the painting (door
frames, pillars, the north wall's panel joints) is drawn vertical to within +-0.02 px/px with no consistent
sign; a camera pitched down would make them converge toward a nadir point below the picture.

Two stages, because the painting is not one exact perspective (see the write-up):
  1. the north vanishing point (= cx and the horizon cy) from the long N-S edges alone: the walls' tops and
     bases and the long floor seams (LSD line segments, curated by slope);
  2. with cx, cy fixed: the focal length f, camera height and distance (and yaw, roll) from
       - the E-W floor seams (dense samples along 14+ rows, integer row index),
       - the N-S floor seams in three clean runs of 7 (integer column, a free X phase per run: the painted
         columns do not line up across the mats).
Units: floor tiles (scaled to metres by TILE_M at the end).

Writes <out>/cam_solve.json and <out>/cam_solve_data.png (the measurements drawn on the picture).
"""
import os, sys, json
import numpy as np
import cv2
from PIL import Image, ImageDraw
from scipy import ndimage as ndi
from scipy.optimize import least_squares

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from camlib import Cam

import hubcam as HC  # (the room: HUB3D_ROOM; its settings: tools/hub3d/rooms/<room>.json "cam_solve")
ROOT = HC.ROOT
OUT = sys.argv[1] if len(sys.argv) > 1 else HC.SRC
os.makedirs(OUT, exist_ok=True)
CS = HC.CFG.get("cam_solve", {})
TILE_M = float(CS.get("tile_m", 1.0))  # metres per floor tile (the scale choice: see docs/hub3d_match_test.md)
PIC = HC.PICTURE
im = np.asarray(Image.open(PIC).convert("RGB")).astype(float)
IH, IW = im.shape[:2]
VP0 = CS.get("vp_guess", [IW / 2, -11000.0])  # a rough north vanishing point, only to sort the segments
g = im @ [0.299, 0.587, 0.114]
r = ndi.gaussian_filter(g, 2.0) - g  # dark seams positive
plain = ((im[..., 0] - im[..., 2]) < 45) & ((im.max(-1) - im.min(-1)) < 42) & (g > 70) & (g < 180)
MATS = [tuple(r) for r in CS.get("mats", [])]      # floor mats with their own grid phase: excluded
OTHER = [tuple(r) for r in CS.get("exclude", [])]  # everything else that is not plain floor
floor_ok = plain.copy()
for x0, y0, x1, y1 in MATS + OTHER:
    floor_ok[y0:y1, x0:x1] = False
floor_ok = ndi.binary_erosion(floor_ok, iterations=1)


def peak(prof):
    k = int(np.argmax(prof[1:-1])) + 1
    a, b, c = prof[k - 1], prof[k], prof[k + 1]
    den = a - 2 * b + c
    return k + (0.5 * (a - c) / den if den < 0 else 0.0), prof[k]


# ------------------------------------------------------------------ 1. N-S edges -> north vanishing point
lsd = cv2.createLineSegmentDetector(cv2.LSD_REFINE_ADV)
L = np.asarray(lsd.detect(cv2.imread(PIC, 0))[0]).reshape(-1, 4) + 0.5
segs, verts = [], []
for x1, y1, x2, y2 in L:
    if y1 > y2:
        x1, y1, x2, y2 = x2, y2, x1, y1
    dx, dy = x2 - x1, y2 - y1
    ln = np.hypot(dx, dy)
    if ln < 60 or abs(dx) > CS.get("seg_max_slope", 0.12) * dy:  # (steeper perspective rooms: the hangar's side walls)
        continue
    mx, my = (x1 + x2) / 2, (y1 + y2) / 2
    s = dx / dy
    pred = (mx - VP0[0]) / (my - VP0[1])  # a rough first VP, only to sort segments into N-S / vertical
    if abs(mx - VP0[0]) >= 250 and abs(s - pred) < 0.025 and abs(s) > 0.015:
        segs.append((x1, y1, x2, y2))
    elif abs(mx - VP0[0]) > CS.get("vert_min_dx", 350) and abs(s) < 0.02 and abs(s - pred) > 0.02:
        verts.append((x1, y1, x2, y2))
segs, verts = np.array(segs), np.array(verts)
seg_w = np.sqrt(np.hypot(segs[:, 2] - segs[:, 0], segs[:, 3] - segs[:, 1]) / 60.0)


def seg_res(v, S, w=None):
    """Distance of each segment's endpoints from the line through its midpoint and the homogeneous point v."""
    m = np.c_[(S[:, 0] + S[:, 2]) / 2, (S[:, 1] + S[:, 3]) / 2, np.ones(len(S))]
    l = np.cross(m, v)
    n = np.hypot(l[:, 0], l[:, 1])
    e1 = (l[:, 0] * S[:, 0] + l[:, 1] * S[:, 1] + l[:, 2]) / n
    e2 = (l[:, 0] * S[:, 2] + l[:, 1] * S[:, 3] + l[:, 2]) / n
    return np.r_[e1, e2] if w is None else np.r_[e1 * w, e2 * w]


s1 = least_squares(lambda p: seg_res(np.array([p[0], p[1], 1.0]), segs, seg_w), list(VP0),
                   loss="soft_l1", f_scale=1.0, x_scale=[10, 1000])
CX, CY = s1.x
J = s1.jac
cov1 = np.linalg.inv(J.T @ J) * np.sum(s1.fun ** 2) / (len(s1.fun) - 2)
print("stage 1: north VP (%.1f, %.1f) +- (%.1f, %.1f) from %d N-S segments" % (CX, CY, *np.sqrt(np.diag(cov1)), len(segs)))

# ------------------------------------------------------------------ 2. floor seams
RUNS = [tuple(r) for r in CS.get("seam_runs", [])]  # ((rows to sample), approximate seam x's read off 4x crops): consecutive columns
ns_runs = []
for k, ((y0, y1), xs) in enumerate(RUNS):
    for i, x in enumerate(xs):
        for y in range(y0, y1, 4):
            xi = int(round(x - 0.5))
            sub, m = r[y - 2:y + 3, xi - 5:xi + 6], plain[y - 2:y + 3, xi - 5:xi + 6]
            if m.mean() < 0.7:
                continue
            k_, h = peak((sub * m).sum(0) / np.maximum(m.sum(0), 1))
            if h >= 2.0:
                ns_runs.append((xi - 5 + k_ + 0.5, y + 0.5, i, k))
ns_runs = np.array(ns_runs).reshape(-1, 4)
# A room whose N-S floor seams are too irregular to measure (GPT's floors): "tile_px": [y, w] - the floor tiles are
# square and w px wide at row y. It sets the camera's height (tile width = (y - cy) / H); X is then pinned at 0.
TILE_PX = CS.get("tile_px")


def measure_rows(cam):
    """E-W seams: for each predicted row, the seam's y in 15 px windows along it (plain floor only)."""
    out = []
    fx0, fy0, fx1, fy1 = CS.get("floor_box", [0, 0, IW, IH])  # (where the room's floor is in the picture)
    j0, j1 = CS.get("row_range", [-12, 12])  # (the floor seams' row numbers tried: the hub's -12 .. 11)
    for j in range(j0, j1):
        for x in range(int(fx0) + 10, int(fx1) - 10, 6):
            P = cam.unproject_plane([float(x)], [500.0], np.array([0, 1, 0]), 0.0)[0]
            yp = cam.project([[P[0], 0, j]])[0][1]
            if yp < fy0 + 5 or yp > fy1 - 5:
                continue
            yi = int(round(yp))
            sub, m = r[yi - 8:yi + 9, x - 7:x + 8], floor_ok[yi - 8:yi + 9, x - 7:x + 8]
            if m.mean() < 0.85:
                continue
            k_, h = peak((sub * m).sum(1) / np.maximum(m.sum(1), 1))
            if h >= 2.5 and 1 < k_ < 15:
                out.append((x + 0.5, yi - 8 + k_ + 0.5, j))
    return np.array(out)


def unpack(p):
    """yaw = roll = 0: the E-W seams are horizontal to 0.0002 px/px at every row (with pitch 0, yaw would make
    them converge and roll would tilt them). The first run's phase is 0 (it fixes the world X origin)."""
    f, X, Y, Z = p[:4]
    return Cam(f, CX, CY, 0.0, 0.0, 0.0, [X, Y, Z]), np.r_[0.0, p[4:]]


def line_coord(cam, P1, P2, t_obs, axis):
    A, B = cam.project(P1), cam.project(P2)
    o = 1 - axis
    t = (t_obs - A[:, axis]) / (B[:, axis] - A[:, axis])
    return A[:, o] + t * (B[:, o] - A[:, o])


def floor_res(p, ew, parts=False):
    cam, phase = unpack(p)
    j = ew[:, 2]
    r_ew = ew[:, 1] - line_coord(cam, np.c_[np.full_like(j, -40), 0 * j, j], np.c_[np.full_like(j, 40), 0 * j, j], ew[:, 0], 0)
    X = ns_runs[:, 2] + phase[ns_runs[:, 3].astype(int)]
    r_ns = ns_runs[:, 0] - line_coord(cam, np.c_[X, 0 * X, np.full_like(X, -40)], np.c_[X, 0 * X, np.full_like(X, 40)], ns_runs[:, 1], 1)
    if TILE_PX is not None and not parts:
        r_ns = np.r_[r_ns, 20.0 * ((TILE_PX[0] - CY) / cam.C[1] - TILE_PX[1]), (cam.C[0] if len(ns_runs) == 0 else 0.0)]
    return (r_ew, r_ns) if parts else np.r_[r_ew, r_ns]


p = np.r_[CS.get("guess", [13000, 0.0, 300.0, 330.0]), CS.get("phase_guess", [0.0] * (len(RUNS) - 1))]
cam, _ = unpack(p)
xs = ([1000, 1, 10, 10] + [1] * len(RUNS))[:len(p)]  # (one phase per seam run after the first)
for it in range(4):
    ew = measure_rows(cam)
    s2 = least_squares(floor_res, p, args=(ew,), loss="soft_l1", f_scale=1.5, x_scale=xs)
    p = s2.x
    cam, phase = unpack(p)
J = s2.jac
cov2 = np.linalg.inv(J.T @ J) * np.sum(s2.fun ** 2) / (len(s2.fun) - len(p))
sd2 = np.sqrt(np.diag(cov2))

# ------------------------------------------------------------------ report
r_ew, r_ns = floor_res(p, ew, True)
vy = np.array([0.0, 1.0, 0.0]) @ cam.R  # the vertical VP: at infinity for pitch 0 (direction (0, 1))
r_seg = seg_res(np.array([CX, CY, 1.0]), segs)
r_v = seg_res(np.array([cam.f * vy[0], -cam.f * vy[1], -vy[2]]), verts) if len(verts) else np.zeros(0)  # (none: the painting's verticals lean)


def st(v):
    v = np.asarray(v)
    if v.size == 0:
        return {"n": 0, "rms": 0.0, "median_abs": 0.0, "p90_abs": 0.0, "max_abs": 0.0}
    return {"n": int(len(v)), "rms": float(np.sqrt((v ** 2).mean())), "median_abs": float(np.median(np.abs(v))),
            "p90_abs": float(np.percentile(np.abs(v), 90)), "max_abs": float(np.abs(v).max())}


stats = {"ns_edges(endpoints)": st(r_seg), "ew_rows": st(r_ew), "ns_seam_runs": st(r_ns), "verticals(check)": st(r_v)}
names = ["f", "X", "Y", "Z", "phase1", "phase2"]
print("stage 2:")
for n_, v, s in zip(names, p, sd2):
    print("  %-7s %14.6f  +- %.6f" % (n_, v, s))
for k, v in stats.items():
    print("  %-22s n=%4d rms %.2f  median %.2f  p90 %.2f  max %.2f" % (k, v["n"], v["rms"], v["median_abs"], v["p90_abs"], v["max_abs"]))
# what the floor alone would say about the horizon (the inconsistency): refit with cy free
def floor_res_free(q, ew):
    global CY
    keep = CY
    CY = q[-1]
    try:
        return floor_res(q[:-1], ew)
    finally:
        CY = keep
s3 = least_squares(floor_res_free, np.r_[p, CY], args=(ew,), loss="soft_l1", f_scale=1.5, x_scale=xs + [1000])
print("  (floor seams alone would put the horizon at y = %.0f; the walls' edges put it at %.0f)" % (s3.x[-1], CY))
tile_px_500 = (500 - CY) / (cam.C[1])
out = {
    "model": "pinhole, vertical image plane (pitch 0), shifted principal point; Godot Camera3D PROJECTION_FRUSTUM",
    "image": [IW, IH], "tile_m": TILE_M,
    "cam_tiles": cam.as_dict(),
    "cam_m": dict(cam.as_dict(), C=(cam.C * TILE_M).tolist()),
    "sd": {"cx": float(np.sqrt(cov1[0, 0])), "cy": float(np.sqrt(cov1[1, 1])), **dict(zip(names, sd2.tolist()))},
    "phase": phase.tolist(), "stats": stats, "floor_only_horizon": float(s3.x[-1]),
    "tile_px_at_y500": float(tile_px_500),
    "hfov_deg_full_image": float(np.degrees(2 * np.arctan(IW / 2 / cam.f))),
}
# The game's camera: metres, the world origin moved under the camera's line of sight: X = 0 is the picture's
# column cx (the camera's own X), Z = 0 the floor point at the picture's centre row (y = 512).
H_m = cam.C[1] * TILE_M
D_m = cam.f * H_m / (IH / 2 - CY)
out["camera"] = {"f": cam.f, "cx": CX, "cy": CY, "pitch": 0.0, "yaw": 0.0, "roll": 0.0, "C": [0.0, H_m, D_m],
                 "image": [IW, IH], "tile_m": TILE_M,
                 "world_from_solve": {"dx": -cam.C[0] * TILE_M, "dz": D_m - cam.C[2] * TILE_M}}
json.dump(out, open(OUT + "/cam_solve.json", "w"), indent=1)
import os
os.makedirs(HC.HUB3D, exist_ok=True)
json.dump(out["camera"], open(os.path.join(HC.HUB3D, "camera.json"), "w"), indent=1)
print(json.dumps({k: out[k] for k in ("cam_m", "tile_px_at_y500", "hfov_deg_full_image")}, indent=1))

vis = Image.open(PIC).convert("RGB")
d = ImageDraw.Draw(vis)
for s in segs:
    d.line([tuple(s[:2]), tuple(s[2:])], fill=(0, 255, 255))
for s in verts:
    d.line([tuple(s[:2]), tuple(s[2:])], fill=(255, 0, 255))
for x, y, j in ew:
    d.point((x, y), fill=(0, 255, 0))
for x, y, i, k in ns_runs:
    d.point((x, y), fill=(255, 255, 0))
vis.save(OUT + "/cam_solve_data.png")
