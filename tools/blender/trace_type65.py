"""Trace the Type-65 knife off the Developer's reference (art-inbox/Knife/Type-65 PB Knife.png) into
tools/blender/data/type65_trace.json for v3_type65.py (the Developer 2026-10-16: match it exactly). Plain
Python + OpenCV (pip install opencv-python-headless), run outside Blender:

    python tools/blender/trace_type65.py [--debug=<png>]

All coordinates are the reference's own pixels (700 x 166): x right toward the butt, y down.
  top / bottom  the silhouette's upper and lower edges, tip to butt (the saw notches cut into the top)
  grind         the edge bevel's line, from the tip to where it ends before the handle (column scan)
  swedge        the tip's upper bevel line: the tip to the clip's shoulder
  clip_x        where the clip meets the straight spine; ricasso_x where the grind ends
  blocks        the dark grip blocks and the butt's cap (polygons)
"""
import json
import os
import sys

import cv2
import numpy as np

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SRC = os.path.join(ROOT, "art-inbox", "Knife", "Type-65 PB Knife.png")
OUT = os.path.join(ROOT, "tools", "blender", "data", "type65_trace.json")
S = 4  # (traced at 4x, written back in the reference's pixels)

im = cv2.imread(SRC, cv2.IMREAD_GRAYSCALE)
big = cv2.resize(im, None, fx=S, fy=S, interpolation=cv2.INTER_CUBIC)
blur = cv2.GaussianBlur(big, (5, 5), 0)
_, mask = cv2.threshold(blur, 200, 255, cv2.THRESH_BINARY_INV)
mask = cv2.morphologyEx(mask, cv2.MORPH_CLOSE, np.ones((7, 7), np.uint8))
cs, _ = cv2.findContours(mask, cv2.RETR_EXTERNAL, cv2.CHAIN_APPROX_NONE)
body = np.zeros_like(mask)
cv2.drawContours(body, [max(cs, key=cv2.contourArea)], -1, 255, -1)
x0, y0, w, h = cv2.boundingRect(max(cs, key=cv2.contourArea))
tip_x, butt_x = x0, x0 + w - 1

# The silhouette's column extents (at 4x).
cols = {}
for x in range(tip_x, butt_x + 1):
    ys = np.where(body[:, x] > 0)[0]
    if len(ys):
        cols[x] = (int(ys.min()), int(ys.max()))

# The handle starts where the dark grip begins; the spine's straight run ends before it.
_, dark = cv2.threshold(blur, 88, 255, cv2.THRESH_BINARY_INV)
dark = cv2.bitwise_and(dark, body)
grip = cv2.morphologyEx(dark, cv2.MORPH_OPEN, np.ones((9, 9), np.uint8))
gcs, _ = cv2.findContours(grip, cv2.RETR_EXTERNAL, cv2.CHAIN_APPROX_NONE)
big_blocks = [c for c in gcs if cv2.contourArea(c) > 3000 and cv2.boundingRect(c)[0] > tip_x + 0.5 * w]  # (not the blade's drawn lines)
handle_x = min(cv2.boundingRect(c)[0] for c in big_blocks)

# The saw notches: dark pockets opening onto the spine between the clip and the handle.
notch = np.zeros_like(body)
ncs, _ = cv2.findContours(dark, cv2.RETR_EXTERNAL, cv2.CHAIN_APPROX_NONE)
for c in ncs:
    bx, by, bw, bh = cv2.boundingRect(c)
    if bx < tip_x + 0.15 * w or bx + bw > handle_x - 40 or bw > 40 * S or cv2.contourArea(c) < 60:
        continue
    top = min(cols.get(xx, (9999, 0))[0] for xx in range(bx, bx + bw))
    if by - top <= 3 * S and bh < 0.45 * (cols[bx + bw // 2][1] - cols[bx + bw // 2][0]):
        cv2.drawContours(notch, [c], -1, 255, -1)
notch = cv2.dilate(notch, np.ones((3, 3), np.uint8))
cut = cv2.bitwise_and(body, cv2.bitwise_not(notch))
top_line = []
bot_line = []
for x in range(tip_x, butt_x + 1, 2):
    ys = np.where(cut[:, x] > 0)[0]
    if len(ys):
        top_line.append((x, int(ys.min())))
    if x in cols:
        bot_line.append((x, cols[x][1]))


def simplify(pts, eps):
    a = np.array(pts, np.float32).reshape(-1, 1, 2)
    return cv2.approxPolyDP(a, eps, False)[:, 0, :].tolist()


# The grind line: in each column of the blade, the darkest pixel in its lower half (a drawn line), from
# where it leaves the tip to where it stops short of the handle; the swedge: the darkest in the upper
# half near the tip.
lines = cv2.GaussianBlur(big, (3, 3), 0)
grind = []
for x in range(tip_x + int(0.03 * w), handle_x, 2):
    t, b = cols[x]
    lo, hi = t + int(0.45 * (b - t)), b - 4 * S
    if hi <= lo:
        continue
    seg = lines[lo:hi, x]
    k = int(np.argmin(seg))
    if seg[k] < 92:
        grind.append((x, lo + k))
# (keep the long run: drop strays that jump off the line)
clean = []
for p in grind:
    if not clean or abs(p[1] - clean[-1][1]) < 6 * S:
        clean.append(p)
grind = clean
ricasso_x = grind[-1][0]
clip_x = None
for x in range(tip_x + 5, tip_x + int(0.3 * w)):
    if x in cols and x - 8 in cols and abs(cols[x][0] - cols[x - 8][0]) < 2:
        clip_x = x
        break
swedge = [(tip_x, (cols[tip_x][0] + cols[tip_x][1]) // 2)]
for x in range(tip_x + 6, clip_x, 2):
    t, b = cols[x]
    lo, hi = t + 2 * S, t + int(0.6 * (b - t))
    if hi <= lo:
        continue
    seg = lines[lo:hi, x]
    k = int(np.argmin(seg))
    swedge.append((x, lo + k))
blocks = []
for c in sorted(big_blocks, key=lambda c: cv2.boundingRect(c)[0]):
    blocks.append((cv2.approxPolyDP(c, 6.0, True)[:, 0, :] / S).tolist())

d = {
    "size": [im.shape[1], im.shape[0]],
    "tip_x": tip_x / S, "butt_x": butt_x / S, "clip_x": clip_x / S, "ricasso_x": ricasso_x / S, "handle_x": handle_x / S,
    "top": [[x / S, y / S] for (x, y) in simplify(top_line, 3.0)],
    "bottom": [[x / S, y / S] for (x, y) in simplify(bot_line, 5.0)],
    "grind": [[x / S, y / S] for (x, y) in simplify(grind, 2.0)],
    "swedge": [[x / S, y / S] for (x, y) in simplify(swedge, 2.0)],
    "blocks": blocks,
}
os.makedirs(os.path.dirname(OUT), exist_ok=True)
json.dump(d, open(OUT, "w"), indent=1)
print("TRACE: %s  tip %.1f butt %.1f clip %.1f ricasso %.1f handle %.1f  top %d bottom %d grind %d swedge %d blocks %d" % (
    OUT, d["tip_x"], d["butt_x"], d["clip_x"], d["ricasso_x"], d["handle_x"], len(d["top"]), len(d["bottom"]),
    len(d["grind"]), len(d["swedge"]), len(blocks)))
dbg = next((a.split("=", 1)[1] for a in sys.argv[1:] if a.startswith("--debug=")), "")
if dbg:
    over = cv2.cvtColor(big, cv2.COLOR_GRAY2BGR)
    for key, colr in (("top", (0, 0, 255)), ("bottom", (255, 0, 0)), ("grind", (0, 160, 255)), ("swedge", (255, 0, 255))):
        pts = (np.array(d[key]) * S).astype(np.int32).reshape(-1, 1, 2)
        cv2.polylines(over, [pts], False, colr, 2)
    for b in blocks:
        cv2.polylines(over, [(np.array(b) * S).astype(np.int32).reshape(-1, 1, 2)], True, (0, 200, 0), 2)
    cv2.imwrite(dbg, over)
