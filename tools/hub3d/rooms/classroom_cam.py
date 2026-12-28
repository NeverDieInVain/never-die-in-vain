"""The CLASSROOM's camera (HUB3D_ROOM=classroom). Its painting is a parallel (oblique) view: the side walls' edges are
dead vertical from top to bottom (LSD: x 219.6, 240.7, 1302.3, 1323.0 over 800 px), the floor's N-S seams are
exactly 135 px apart and its E-W seams exactly 74 px apart everywhere. cam_solve.py's north vanishing point is at
infinity there, so this replaces it: the same pinhole model (pitch 0, shifted principal point) with the camera far
away (D = 5000 m), which is a parallel view to well under a pixel over the room (the bake projects the painting from
this very camera, so the look stays exact whatever is left).

  1 floor tile = 1 m: f / D = 135 px per m across; f H / D^2 = 74 px per m of floor depth; vertical heights then
  also 135 px per m (the image plane is vertical).
  X = 0 at the seam x 756.37 (cx), Z = 0 at the seam row 651.37.
Writes <out>/camera.json and src/cam_solve.json + src/cam_solve_data.png (the seams it fitted, and the model's grid).

usage: HUB3D_ROOM=classroom python tools/hub3d/rooms/classroom_cam.py
"""
import json, os, sys
import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage as ndi

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import hubcam as HC

im = np.asarray(Image.open(HC.PICTURE).convert("RGB")).astype(float)
g = im @ [0.299, 0.587, 0.114]
r = ndi.gaussian_filter(g, 2.0) - g  # dark seams positive


def peak(prof):
    k = int(np.argmax(prof[1:-1])) + 1
    a, b, c = prof[k - 1], prof[k], prof[k + 1]
    den = a - 2 * b + c
    return k + (0.5 * (a - c) / den if den < 0 else 0.0), prof[k]


# the seams, measured: N-S columns in bands between the desks, E-W rows in columns clear of furniture
cols, rows = [], []
for x0 in [351.37 + 135 * i for i in range(7)]:
    for y in range(440, 840, 6):
        xi = int(round(x0 - 0.5))
        k, h = peak(r[y - 2:y + 3, xi - 5:xi + 6].mean(0))
        if h > 4 and 1 < k < 10:
            cols.append((xi - 5 + k + 0.5, y + 0.5, round((x0 - 756.37) / 135)))
for y0 in [429.37 + 74 * j for j in range(6)]:
    for x in list(range(440, 515, 6)) + list(range(700, 860, 6)) + list(range(1040, 1150, 6)):
        yi = int(round(y0 - 0.5))
        k, h = peak(r[yi - 5:yi + 6, x - 2:x + 3].mean(1))
        if h > 4 and 1 < k < 10:
            rows.append((x + 0.5, yi - 5 + k + 0.5, round((y0 - 651.37) / 74)))
cols, rows = np.array(cols), np.array(rows)
# a straight least-squares fit of the parallel view: x = cx + s X, y = y0 + t Z
A = np.c_[np.ones(len(cols)), cols[:, 2]]
(cx, s), *_ = np.linalg.lstsq(A, cols[:, 0], rcond=None)
B = np.c_[np.ones(len(rows)), rows[:, 2]]
(y0, t), *_ = np.linalg.lstsq(B, rows[:, 1], rcond=None)
D = 5000.0
f = s * D
H = t * D / s
cy = y0 - f * H / D
cam = {"f": f, "cx": cx, "cy": cy, "pitch": 0.0, "yaw": 0.0, "roll": 0.0, "C": [0.0, H, D],
       "image": [im.shape[1], im.shape[0]], "tile_m": 1.0, "parallel_view": {"s": s, "t": t, "x0": cx, "y0": y0}}


def proj(X, Y, Z):
    d = D - Z
    return cx + f * X / d, cy + f * (H - Y) / d


rc = cols[:, 0] - np.array([proj(X, 0, (y - y0) / t)[0] for _, y, X in cols])
rr = rows[:, 1] - np.array([proj(0, 0, Z)[1] for _, _, Z in rows])
st = lambda v: {"n": int(len(v)), "rms": float(np.sqrt((v ** 2).mean())), "max_abs": float(np.abs(v).max())}
rep = {"camera": cam, "ns_seams": st(rc), "ew_seams": st(rr), "px_per_m_across": s, "px_per_m_floor_depth": t}
os.makedirs(HC.SRC, exist_ok=True)
json.dump(cam, open(os.path.join(HC.HUB3D, "camera.json"), "w"), indent=1)
json.dump(rep, open(os.path.join(HC.SRC, "cam_solve.json"), "w"), indent=1)
vis = Image.open(HC.PICTURE).convert("RGB")
dr = ImageDraw.Draw(vis)
for X in range(-4, 5):
    dr.line([proj(X, 0, -5), proj(X, 0, 3)], fill=(0, 255, 255))
for Z in range(-4, 4):
    dr.line([proj(-5, 0, Z), proj(4, 0, Z)], fill=(0, 255, 255))
for x, y, _ in cols:
    dr.point((x, y), fill=(255, 255, 0))
for x, y, _ in rows:
    dr.point((x, y), fill=(0, 255, 0))
vis.save(os.path.join(HC.SRC, "cam_solve_data.png"))
print(json.dumps({k: rep[k] for k in ("ns_seams", "ew_seams", "px_per_m_across", "px_per_m_floor_depth")}, indent=1))
