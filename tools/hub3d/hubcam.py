"""A painted room's solved camera (<room dir>/camera.json) as simple formulas, plus edge snapping on its picture.

The room: HUB3D_ROOM (environment; default "hub"), configured by tools/hub3d/rooms/<room>.json (CFG): its picture,
its original, its lounge layout file, the output folder (HUB3D: what the game loads; SRC: the pipeline's working files),
its blockout module and the per-room settings. docs/hub3d_room_pipeline.md.

Pitch 0 (vertical image plane), principal point (cx, cy) far above the picture, camera at (0, H, D) looking -Z.
A world point (X, Y, Z) at depth d = D - Z lands at  x = cx + f X / d,  y = cy + f (H - Y) / d.
Image coordinates are continuous: pixel (i, j) covers [i, i+1) x [j, j+1); an edge between two pixel rows
j-1 and j is at y = j.
"""
import json, os
import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
ROOM = os.environ.get("HUB3D_ROOM", "hub")
CFG = json.load(open(os.path.join(HERE, "rooms", ROOM + ".json")))
HUB3D = os.path.join(ROOT, CFG["out"])                     # what the game loads (camera, glb, textures, masks)
SRC = os.path.join(HUB3D, "src")                          # the pipeline's working files (.gdignore'd)
PICTURE = os.path.join(ROOT, CFG["picture"])              # the painted room
ORIGINAL = os.path.join(ROOT, CFG.get("original", CFG["picture"]))
LAYOUT_FILE = os.path.join(ROOT, CFG["layout_file"])      # the lounge's layout file for the room (doors, seats, rects)
_cp = os.path.join(HUB3D, "camera.json")
CAM = json.load(open(_cp)) if os.path.exists(_cp) else None   # (None until cam_solve.py has run)
if CAM is not None:
    F, CX, CY = CAM["f"], CAM["cx"], CAM["cy"]
    H, D = CAM["C"][1], CAM["C"][2]


def project(P):
    P = np.atleast_2d(np.asarray(P, float))
    d = D - P[:, 2]
    return np.c_[CX + F * P[:, 0] / d, CY + F * (H - P[:, 1]) / d]


def depth_at(y, Y=0.0):
    """Depth of the point at height Y seen at image row y."""
    return F * (H - Y) / (y - CY)


def X_at(x, d):
    return (x - CX) * d / F


def Y_at(y, d):
    return H - (y - CY) * d / F


def on_height(x, y, Y=0.0):
    """Image point -> the world point at height Y (a floor / table-top / wall-top point)."""
    d = depth_at(y, Y)
    return np.array([X_at(x, d), Y, D - d])


def on_z(x, y, Z):
    """Image point -> the world point on the frontal plane Z (a south-facing face)."""
    d = D - Z
    return np.array([X_at(x, d), Y_at(y, d), Z])


def on_x(x, y, X):
    """Image point -> the world point on the side plane X (an east / west-facing face)."""
    d = F * X / (x - CX)
    return np.array([X, Y_at(y, d), D - d])


# ------------------------------------------------------------------------------------------------ snapping
_IMG = None


def img():
    global _IMG
    if _IMG is None:
        _IMG = np.asarray(Image.open(PICTURE).convert("RGB")).astype(float)
    return _IMG


def _peak(v, k0):
    k = int(np.argmax(v))
    if 0 < k < len(v) - 1:
        a, b, c = v[k - 1], v[k], v[k + 1]
        den = a - 2 * b + c
        return k + (0.5 * (a - c) / den if den < 0 else 0.0) + k0, v[k]
    return k + k0, v[k]


def snap_h(x0, x1, y, r=3):
    """The strongest horizontal edge (row boundary) near y over columns x0..x1: returns y (continuous)."""
    im = img()
    yi = int(round(y))
    cols = slice(int(x0), int(x1))
    best = []
    for yy in range(yi - r, yi + r + 1):
        dlt = (im[yy, cols] - im[yy - 1, cols]).mean(0)  # mean colour step across the boundary
        best.append(np.abs(dlt).sum())
    return _peak(np.array(best), yi - r)[0]


def snap_v(y0, y1, x, r=3):
    """The strongest vertical edge (column boundary) near x over rows y0..y1."""
    im = img()
    xi = int(round(x))
    rows = slice(int(y0), int(y1))
    best = []
    for xx in range(xi - r, xi + r + 1):
        dlt = (im[rows, xx] - im[rows, xx - 1]).mean(0)
        best.append(np.abs(dlt).sum())
    return _peak(np.array(best), xi - r)[0]
