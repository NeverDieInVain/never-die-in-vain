"""Trace V3's head off the Developer's reference sheet (art-inbox/v3/TSFheaddesign.png: front | side | three
quarter, on a flat dark background), 2026-10-14 ("copy the reference ... trace it"): the front and side
silhouettes as polygons in the head's frame (metres; the head joint at the origin, -z forward), for
tools/blender/v3_torso.py's HEAD "trace" (the head is the intersection of the two extruded outlines).
Also the ear disc and the eye slits measured off the same sheet.

Run (plain Python, PIL + numpy): python tools/blender/v3_head_trace.py
Out: tools/blender/v3_head_trace.json
"""
import json
import os

import numpy as np
from PIL import Image, ImageDraw

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SRC = os.path.join(ROOT, "art-inbox", "v3", "TSFheaddesign.png")
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "v3_head_trace.json")
FRONT = (47, 630)  # the views' column spans on the sheet (measured: tools output below)
SIDE = (661, 1292)
BOTTOM = 668  # the neck's foot (all views)
K = 0.0036  # metres a pixel
NECK_Y = -0.55  # the neck's foot in the head frame
NECK_Z = 0.115  # the neck's centre (z) in the head frame
SIDE_NECK_PX = 952  # the neck's centre on the side view (px)
N = 40  # samples down each outline


def mask():
    im = Image.open(SRC).convert("L")
    a = np.asarray(im).astype(int)
    m = (np.abs(a - a[5, 5]) > 12).astype(np.uint8) * 255
    # fill the holes: flood the background from the corner, everything not reached is the head
    mm = Image.fromarray(m).copy()  # (a writable copy: floodfill on the array-backed image is a no-op)
    ImageDraw.floodfill(mm, (0, 0), 128)
    return np.asarray(mm) != 128


def front_outline(m):
    """The front view's outline, symmetric: per row the half width (the wider side), top to bottom."""
    x0, x1 = FRONT
    cx = (x0 + x1) * 0.5
    rows = [y for y in range(m.shape[0]) if m[y, x0:x1 + 1].any()]
    top, bot = rows[0], rows[-1]
    pts = []
    for i in range(N + 1):
        y = int(round(top + (bot - top) * i / N))
        xs = np.where(m[y, x0:x1 + 1])[0] + x0
        hw = max(cx - xs.min(), xs.max() - cx)
        pts.append((hw * K, NECK_Y + (BOTTOM - y) * K))
    right = pts
    left = [(-x, y) for (x, y) in reversed(pts)]
    return right + left  # (x, y): down the right side, up the left


def side_outline(m):
    """The side view's outline: per column the top and the bottom (y-monotone: keeps the overhangs)."""
    x0, x1 = SIDE
    cols = [x for x in range(x0, x1 + 1) if m[:, x].any()]
    a, b = cols[0], cols[-1]
    tops, bots = [], []
    for i in range(N * 2 + 1):
        x = int(round(a + (b - a) * i / (N * 2)))
        ys = np.where(m[:, x])[0]
        z = NECK_Z - (x - SIDE_NECK_PX) * K
        tops.append((z, NECK_Y + (BOTTOM - ys.min()) * K))
        bots.append((z, NECK_Y + (BOTTOM - ys.max()) * K))
    return tops + list(reversed(bots))  # (z, y): along the top from the back to the front, back along the bottom


def to_head(px, py, view):
    if view == "front":
        cx = sum(FRONT) * 0.5
        return ((px - cx) * K, NECK_Y + (BOTTOM - py) * K)
    return (NECK_Z - (px - SIDE_NECK_PX) * K, NECK_Y + (BOTTOM - py) * K)


m = mask()
data = {
    "front": front_outline(m),
    "side": side_outline(m),
    # (measured off the sheet by eye at the pixel level, then converted: the ear disc's centre and radius on
    # the side view; the eye slit's outline on the front view (the right eye, x positive), the brow V's point)
    "ear": {"zy": to_head(962, 410, "side"), "r": 46 * K, "x": (595 - sum(FRONT) * 0.5) * K},
    "eye": [to_head(px, py, "front") for (px, py) in ((405, 290), (520, 258), (515, 276), (412, 308))],
}
with open(OUT, "w") as f:
    json.dump(data, f, indent=1)
print("V3 HEAD TRACE: %s (front %d pts, side %d pts)" % (OUT, len(data["front"]), len(data["side"])))
