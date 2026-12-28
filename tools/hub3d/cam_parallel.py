"""The camera of a room painted WITHOUT convergence (a parallel / oblique view): cam_solve.py's stage 1 finds no
north vanishing point, because every north-south edge is drawn dead vertical, like the true verticals (the HALL OF
HEROES, the BRIEFING ROOM: long LSD edges at |slope| < 0.002 px/px across the whole picture).

That picture is the limit of the pipeline's camera model (pitch 0, vertical image plane, principal point far above the
picture) as the camera moves far away. So the room gets the same kind of camera, just far: a depth of `depth_m`
(rooms/<room>.json "cam_parallel"), chosen so the room's north-south edges converge by under a few px over the whole
picture, yet close enough for float32 in Godot (Hub3DRoom: near / far come from camera.json).

  stage 1  the north-south edges (long LSD segments): their slope against x, slope = (x - cx) / (y - cy). A painting
           with convergence shows a clear trend; this reports it (and the |cy| it would imply).
  stage 2  the floor grid: the E-W seams' rows (a profile over plain floor, integer row index: the row pitch p_row) and
           the N-S seams' columns (`seam_runs`, as cam_solve.py: consecutive columns read off 4x crops, refined on
           the picture, a free phase per run: the column pitch p_col).
  camera   tiles are square on the floor and `tile_m` metres: s = p_col / tile_m px per metre at the floor, and the
           view's slant H / d = p_row / p_col. With d = depth_m at the floor's middle row y_ref:
           f = s d, H = d p_row / p_col, cy = y_ref - s H, cx = `cx` (the picture's middle by default: a parallel
           view has no centre of its own), D such that Z = 0 is the floor point at the picture's centre row (512).

Writes <room>/camera.json (+ "near", "far" for the game's Camera3D) and src/cam_solve.json, src/cam_solve_data.png.
usage: python tools/hub3d/cam_parallel.py [OUTDIR]
"""
import json, os, sys
import numpy as np
import cv2
from PIL import Image, ImageDraw
from scipy import ndimage as ndi

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import hubcam as HC

OUT = sys.argv[1] if len(sys.argv) > 1 else HC.SRC
os.makedirs(OUT, exist_ok=True)
CS = HC.CFG.get("cam_solve", {})
CP = HC.CFG.get("cam_parallel", {})
TILE_M = float(CS.get("tile_m", 1.0))
DEPTH = float(CP.get("depth_m", 4000.0))
im = np.asarray(Image.open(HC.PICTURE).convert("RGB")).astype(float)
IH, IW = im.shape[:2]
g = im @ [0.299, 0.587, 0.114]
r = ndi.gaussian_filter(g, 2.0) - g  # dark seams positive
fx0, fy0, fx1, fy1 = CS["floor_box"]
ok = np.zeros(g.shape, bool)
ok[fy0:fy1, fx0:fx1] = True
for x0, y0, x1, y1 in CS.get("exclude", []) + CS.get("mats", []):
    ok[y0:y1, x0:x1] = False


def peak(prof):
    k = int(np.argmax(prof[1:-1])) + 1
    a, b, c = prof[k - 1], prof[k], prof[k + 1]
    den = a - 2 * b + c
    return k + (0.5 * (a - c) / den if den < 0 else 0.0), prof[k]


# ------------------------------------------------------------------ 1. the north-south edges: any convergence?
L = np.asarray(cv2.createLineSegmentDetector(cv2.LSD_REFINE_ADV).detect(cv2.imread(HC.PICTURE, 0))[0]).reshape(-1, 4) + 0.5
segs = []
for x1, y1, x2, y2 in L:
    if y1 > y2:
        x1, y1, x2, y2 = x2, y2, x1, y1
    dx, dy = x2 - x1, y2 - y1
    if np.hypot(dx, dy) >= 80 and abs(dx) < 0.02 * dy:
        segs.append((x1, y1, x2, y2))
segs = np.array(segs)
sx = (segs[:, 0] + segs[:, 2]) / 2
sl = (segs[:, 2] - segs[:, 0]) / (segs[:, 3] - segs[:, 1])
wl = segs[:, 3] - segs[:, 1]
A = np.c_[np.ones_like(sx), sx - IW / 2]
coef = np.linalg.lstsq(A * wl[:, None] ** 0.5, sl * wl ** 0.5, rcond=None)[0]
res_sl = sl - A @ coef
print("stage 1: %d long vertical / N-S edges: slope = %.5f + %.2e (x - %d); |slope| median %.4f, max %.4f"
      % (len(segs), coef[0], coef[1], IW / 2, np.median(np.abs(sl)), np.abs(sl).max()))
print("         (a vanishing point would put the horizon at |y| ~ %.0f px: the edges are parallel)" % (1 / max(abs(coef[1]), 1e-9)))

# ------------------------------------------------------------------ 2. the floor grid
prof = np.where(ok, r, 0).sum(1) / np.maximum(ok.sum(1), 1)
cand = []
for y in range(fy0 + 3, fy1 - 3):
    if ok[y].sum() > float(CS.get("row_min_cover", 0.3)) * (fx1 - fx0) and prof[y] > 1.2 and prof[y] >= prof[y - 1] and prof[y] > prof[y + 1]:
        k, h = peak(prof[y - 2:y + 3])
        cand.append((h, y - 2 + k + 0.5))
p0 = float(CS.get("row_pitch_guess", 55.0))
rows = []  # (a seam and its lit edge a few px below: the strongest of each, at least 0.3 pitch apart)
hmax = max(h for h, _ in cand)
for h, y in sorted(cand, reverse=True):
    if h > float(CS.get("row_min_rel", 0.4)) * hmax and all(abs(y - q) > 0.3 * p0 for q in rows):
        rows.append(y)
rows = np.array(sorted(rows))
j = np.round((rows - rows[0]) / p0)
for _ in range(3):
    pr, y0r = np.polyfit(j, rows, 1)
    j = np.round((rows - y0r) / pr)
r_ew = rows - (y0r + pr * j)
ns = []
for k_run, ((y0, y1), xs) in enumerate(CS["seam_runs"]):
    for i, x in enumerate(xs):
        xi = int(round(x - 0.5))
        sub = r[y0:y1, xi - 5:xi + 6].mean(0)
        kk, h = peak(sub)
        ns.append((xi - 5 + kk + 0.5, (y0 + y1) / 2, i, k_run))
ns = np.array(ns)
nr = len(CS["seam_runs"])
# x = phase_run + p_col * i
M = np.zeros((len(ns), nr + 1))
M[np.arange(len(ns)), ns[:, 3].astype(int)] = 1
M[:, nr] = ns[:, 2]
sol = np.linalg.lstsq(M, ns[:, 0], rcond=None)[0]
pc = sol[nr]
r_ns = ns[:, 0] - M @ sol


def st(v):
    v = np.asarray(v)
    return {"n": int(len(v)), "rms": float(np.sqrt((v ** 2).mean())), "median_abs": float(np.median(np.abs(v))),
            "max_abs": float(np.abs(v).max())}


print("stage 2: row pitch %.2f px (%d E-W seams, rms %.2f), column pitch %.2f px (%d N-S seams, rms %.2f)"
      % (pr, len(rows), st(r_ew)["rms"], pc, len(ns), st(r_ns)["rms"]))

# ------------------------------------------------------------------ the far camera
s = pc / TILE_M                         # px per metre on the floor
slant = pr / pc                         # H / d
y_ref = float(np.mean(rows))
f = s * DEPTH
H = DEPTH * slant
cy = y_ref - s * H
cx = float(CP.get("cx", IW / 2))
D = f * H / (IH / 2 - cy)
near = float(np.floor(DEPTH - 80.0))
far = float(np.ceil(DEPTH + 120.0))
cam = {"f": f, "cx": cx, "cy": cy, "pitch": 0.0, "yaw": 0.0, "roll": 0.0, "C": [0.0, H, D], "image": [IW, IH],
       "tile_m": TILE_M, "near": near, "far": far, "parallel": True}
os.makedirs(HC.HUB3D, exist_ok=True)
json.dump(cam, open(os.path.join(HC.HUB3D, "camera.json"), "w"), indent=1)
# the convergence this camera gives the room's N-S edges (its half-width at the floor, over its whole height)
half_w = (IW / 2) / s
lean = half_w / H * (fy1 - 0)
stats = {"ns_edges_slope": st(res_sl), "ew_rows": st(r_ew), "ns_seams": st(r_ns)}
out = {"model": "far pinhole (a parallel view's limit): pitch 0, vertical image plane; Godot PROJECTION_FRUSTUM",
       "camera": cam, "row_pitch": pr, "col_pitch": pc, "px_per_m": s, "slant_H_over_d": slant,
       "view_down_deg": float(np.degrees(np.arctan(slant))), "edge_trend": coef.tolist(),
       "lean_px_at_picture_edge": float(lean), "stats": stats, "rows": rows.tolist(), "ns_seams": ns.tolist()}
json.dump(out, open(os.path.join(OUT, "cam_solve.json"), "w"), indent=1)
print(json.dumps({k: out[k] for k in ("px_per_m", "slant_H_over_d", "view_down_deg", "lean_px_at_picture_edge")}, indent=1))
print(json.dumps(stats, indent=1))
vis = Image.open(HC.PICTURE).convert("RGB")
d = ImageDraw.Draw(vis)
for sg in segs:
    d.line([tuple(sg[:2]), tuple(sg[2:])], fill=(0, 255, 255))
for y in rows:
    d.line([(fx0, y), (fx1, y)], fill=(0, 255, 0))
for x, y, i, k in ns:
    d.ellipse([x - 2, y - 2, x + 2, y + 2], outline=(255, 255, 0))
for jj in range(-2, 12):  # the model's grid
    yy = y0r + pr * jj
    if fy0 <= yy <= fy1:
        for xx in np.arange(fx0, fx1, 4):
            d.point((xx, yy), fill=(255, 0, 255))
vis.save(os.path.join(OUT, "cam_solve_data.png"))
