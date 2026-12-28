"""Shell repair without GPT: the QUARTERS alcove's back wall (the Developer's circles 2 and 3; round 3: "the smeared,
streaky code panel").

GPT kept redrawing the bench, or a lighter patch where the roster hung (from its reference). So the wall is built from
the hub's own painted panels instead: each wall row is row-copied from the alcove's own painted wall in the same row
(left of the hole, the lamp excluded), so the glow band and the panel texture run straight on; the skirting band and
the floor strip below come from the east alcove's clean painted ones, at this alcove's brightness. Only the hole pixels in the alcove (x 150..262, y 330..506) are written, into
src/shell_gpt.png; shadows.py then Poisson-blends them like GPT's paint, so the edges are seamless.

Rows (picture y): wall 330..480, skirting band 480..488 (the alcove's floor contact is y 488.3), floor 488..506.
East alcove rows used: wall 368..444, skirting 444..464, floor 466..484.
"""
import os, sys
import numpy as np
from PIL import Image
import cv2

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import hubcam as C

X0, X1, Y0, Y1 = 150, 262, 330, 506
EX0, EX1 = 1305, 1400
ROWS = [  # (quarters rows, east rows)
    ((330, 480), (368, 444)),
    ((480, 488), (452, 464)),
    ((488, 506), (466, 484)),
]

G = np.asarray(Image.open(os.path.join(C.SRC, "shell_gpt.png")).convert("RGB")).astype(float).copy()
T = np.asarray(Image.open(os.path.join(C.SRC, "target.png")).convert("RGB")).astype(float)
S = np.asarray(Image.open(os.path.join(C.SRC, "shell.png")).convert("RGB")).astype(float)  # (the east alcove, clean)
H = np.asarray(Image.open(os.path.join(C.SRC, "shell_holes.png"))) > 0

# the QUARTERS alcove's light: the painting's own wall, left of the holes, per row; smoothed (no streaks)
light = np.zeros((1024, 3))
for y in range(Y0, Y1):
    xs = [x for x in range(100, X0 + 20) if not H[y, x]]
    light[y] = T[y, xs[-12:]].mean(0) if xs else light[y - 1]
light[Y0:Y1] = cv2.GaussianBlur(light[Y0:Y1].reshape(-1, 1, 3).astype(np.float32), (1, 0), 0, sigmaY=4.0).reshape(-1, 3)
# horizontally the glow fades away from the lamp (x ~118): scale by the target's own falloff measured on its left part
E = S.copy()
Elow = cv2.GaussianBlur(E, (0, 0), 6.0)
n = 0
# The wall (rows above the skirting): row-copied from the painting's own wall in the same row, left of the hole (so the
# lamp's glow band and the panel's texture run straight on), ping-ponged so no seam repeats.
LAMP = (103, 398, 140, 452)
def sources(y):
    src = [x for x in range(140, X1) if not H[y, x] and not (LAMP[0] <= x < LAMP[2] and LAMP[1] <= y < LAMP[3])]
    first = min([xx for xx in range(X0 - 20, X1) if H[y, xx]] or [X1])
    return [x for x in src if x < first]


for y in range(Y0, 480):
    sy = y if y < 446 else 434 + (y - 446) % 12  # (below the roster's rows the bench hid the wall: the rows just above
    src = sources(sy)                          #  it repeat, a plain panel)
    if len(src) < 4:
        continue
    seq = src + src[::-1]
    k = 0
    for x in range(97, X1):
        if H[y, x]:
            G[y, x] = T[sy, seq[k % len(seq)]]
            k += 1
            n += 1
# the skirting band and the floor strip: the east alcove's (clean, painted) at the alcove's brightness
for (qa, qb), (ea, eb) in ROWS[1:]:
    for y in range(qa, qb):
        ey = ea + int((y - qa) * (eb - ea) / max(1, qb - qa))
        for x in range(X0 - 20, X1):
            if not H[y, x] or (x < 182 and y >= 486):  # (never over the QUARTERS sign)
                continue
            ex = EX0 + (x - X0) % (EX1 - EX0)
            r = light[y].mean() / max(Elow[ey, ex].mean(), 1.0)
            G[y, x] = E[ey, ex] * r
            n += 1
Image.fromarray(np.clip(np.round(G), 0, 255).astype(np.uint8)).save(os.path.join(C.SRC, "shell_gpt.png"))
print("alcove wall rebuilt from the east alcove's panel:", n, "px")
