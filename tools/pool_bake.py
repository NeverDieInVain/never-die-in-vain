#!/usr/bin/env python3
"""Bake the 8-ball table's pixel art (scripts/pool_game.gd, scripts/pool_table.gd):

  python tools/pool_bake.py

  assets/pool/table_top.png  324x180  the top-down table: wood rails, brass caps, diamonds, cushions,
                             felt, six pockets. The playfield (the cushion noses) is (18,18)-(306,162):
                             PoolGame's W=288 x H=144 table units, 1 unit = 1 pixel; pocket centres and
                             cushion mouths match PoolGame.POCKETS / PoolGame.SEGS exactly.
  assets/pool/balls.png      17 frames of 8x8: the cue ball, 1-15, a shadow (the rack's colours, muted
                             to sit with the lounge palette).
  assets/pool/cue.png        120x4: the cue stick, tip at the right.
Deterministic (a fixed seed): re-running gives the same files.
"""
import os
import random
from PIL import Image

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
OUT = os.path.join(ROOT, "assets", "pool")
W, H, M = 288, 144, 18  # playfield, rail width (cushion 4 + wood 14)
rng = random.Random(8)

FELT = (46, 92, 60)
CUSH = (36, 74, 50)
CUSH_HI = (78, 132, 88)
WOOD = (74, 52, 40)
WOOD_HI = (102, 74, 54)
WOOD_LO = (52, 36, 28)
OUTLINE = (20, 15, 14)
BRASS = (166, 134, 72)
BRASS_HI = (216, 182, 106)
BRASS_LO = (106, 82, 42)
POCKET = (8, 8, 10)

CORNER_POCKETS = [(-3, -3), (W + 3, -3), (-3, H + 3), (W + 3, H + 3)]
SIDE_POCKETS = [(W / 2, -6), (W / 2, H + 6)]
CORNER_R, SIDE_R = 8.0, 7.0
CORNER_MOUTH, SIDE_MOUTH = 11.0, 8.5


def clamp(c):
    return tuple(max(0, min(255, int(v))) for v in c)


def mix(a, b, t):
    return tuple(a[i] + (b[i] - a[i]) * t for i in range(3))


def table():
    iw, ih = W + 2 * M, H + 2 * M
    im = Image.new("RGBA", (iw, ih), (0, 0, 0, 0))
    px = im.load()

    def put(x, y, c, a=255):
        if 0 <= x < iw and 0 <= y < ih:
            px[x, y] = clamp(c) + (a,)

    # Wood frame: rounded corners, grain along the rails, a lit top edge and a shaded bottom.
    rad = 7
    for y in range(ih):
        for x in range(iw):
            cx = min(max(x, rad), iw - 1 - rad)
            cy = min(max(y, rad), ih - 1 - rad)
            d = ((x - cx) ** 2 + (y - cy) ** 2) ** 0.5
            if d > rad + 0.3:
                continue
            horiz = y < M or y >= ih - M
            g = (y if horiz else x)
            along = x if horiz else y
            grain = (((g * 5 + along // 37 * 3) % 7) / 7.0)
            c = mix(WOOD, WOOD_LO, 0.28 * grain)
            if rng.random() < 0.012:
                c = mix(c, WOOD_LO, 0.6)
            if d > rad - 0.7 or x == 0 or y == 0 or x == iw - 1 or y == ih - 1:
                c = OUTLINE
            elif y <= 2 or (horiz and y == ih - M + 1) or x <= 2 and not horiz:
                c = mix(c, WOOD_HI, 0.7)
            elif y >= ih - 3 or x >= iw - 3:
                c = mix(c, WOOD_LO, 0.8)
            put(x, y, c)
    # The cushions and the felt.
    for y in range(M - 4, ih - M + 4):
        for x in range(M - 4, iw - M + 4):
            fx, fy = x - M + 0.5, y - M + 0.5
            inside = 0 <= fx < W and 0 <= fy < H
            if inside:
                n = rng.randint(-3, 3)
                edge = min(fx, W - fx, fy, H - fy)
                v = max(0.0, 1.0 - edge / 26.0) * 0.18
                c = mix(FELT, (20, 40, 28), v)
                c = (c[0] + n, c[1] + n, c[2] + n)
                if rng.random() < 0.015:
                    c = mix(c, (80, 130, 90), 0.4)
                put(x, y, c)
            else:
                # cushion strip: only between the mouths
                on = False
                if fy < 0 or fy >= H:
                    on = (CORNER_MOUTH - (abs(fy) if fy < 0 else fy - H) * 0.9 <= fx <= W / 2 - SIDE_MOUTH - (0 if fy >= 0 else 0) or
                          W / 2 + SIDE_MOUTH <= fx <= W - CORNER_MOUTH + ((-fy) if fy < 0 else fy - H) * 0.9) and 0 <= fx <= W
                    d = (-fy) if fy < 0 else fy - H
                    if d > 4:
                        on = False
                    else:
                        lo = CORNER_MOUTH - d * 0.9
                        hi = W - CORNER_MOUTH + d * 0.9
                        sl, sr = W / 2 - SIDE_MOUTH + d * 0.6, W / 2 + SIDE_MOUTH - d * 0.6
                        on = (lo <= fx <= sl) or (sr <= fx <= hi)
                else:
                    d = (-fx) if fx < 0 else fx - W
                    if d <= 4:
                        lo = CORNER_MOUTH - d * 0.9
                        hi = H - CORNER_MOUTH + d * 0.9
                        on = lo <= fy <= hi
                if on:
                    near = min(abs(fx) if fx < 0 else 99, abs(fx - W) if fx >= W else 99, abs(fy) if fy < 0 else 99, abs(fy - H) if fy >= H else 99)
                    c = CUSH_HI if near < 1.0 else CUSH
                    if near > 3.0:
                        c = mix(CUSH, OUTLINE, 0.55)
                    put(x, y, c)
    # Brass corner caps and side caps.
    def brass_disc(cx, cy, r, ring):
        for y in range(int(cy - r - 2), int(cy + r + 3)):
            for x in range(int(cx - r - 2), int(cx + r + 3)):
                d = ((x + 0.5 - cx) ** 2 + (y + 0.5 - cy) ** 2) ** 0.5
                if r < d <= r + ring:
                    fx, fy = x - M + 0.5, y - M + 0.5
                    if 0 <= fx < W and 0 <= fy < H:
                        continue  # (never over the felt)
                    t = (d - r) / ring
                    c = BRASS_HI if (x + 0.5 - cx) + (y + 0.5 - cy) < -r * 0.6 else (BRASS_LO if t > 0.8 else BRASS)
                    put(x, y, c)
    for (pxc, pyc) in CORNER_POCKETS:
        brass_disc(pxc + M, pyc + M, CORNER_R, 5)
    for (pxc, pyc) in SIDE_POCKETS:
        brass_disc(pxc + M, pyc + M, SIDE_R, 3.5)
    # The pockets: leather rim, then the dark hole with a lit back lip.
    def pocket(cx, cy, r):
        for y in range(int(cy - r - 2), int(cy + r + 3)):
            for x in range(int(cx - r - 2), int(cx + r + 3)):
                dx, dy = x + 0.5 - cx, y + 0.5 - cy
                d = (dx * dx + dy * dy) ** 0.5
                if d <= r - 1:
                    c = mix(POCKET, (30, 26, 24), max(0.0, (dx + dy) / (2 * r)))
                    put(x, y, c)
                elif d <= r:
                    put(x, y, (44, 30, 24))
    for (pxc, pyc) in CORNER_POCKETS:
        pocket(pxc + M, pyc + M, CORNER_R - 0.5)
    for (pxc, pyc) in SIDE_POCKETS:
        pocket(pxc + M, pyc + M, SIDE_R - 0.5)
    # Diamonds (the sights) on the wood.
    def diamond(cx, cy):
        for dy in (-1, 0, 1):
            for dx in (-1, 0, 1):
                if abs(dx) + abs(dy) <= 1:
                    put(cx + dx, cy + dy, (226, 214, 180) if dx + dy < 0 else (170, 150, 112))
    for k in (1, 2, 3, 5, 6, 7):
        diamond(round(M + W * k / 8), M // 2 - 1)
        diamond(round(M + W * k / 8), ih - M // 2)
    for k in (1, 2, 3):
        diamond(M // 2 - 1, round(M + H * k / 4))
        diamond(iw - M // 2, round(M + H * k / 4))
    # The foot spot and a faint head string (the kitchen for the break).
    put(M + W * 3 // 4, M + H // 2, (120, 160, 120))
    for y in range(M + 2, M + H - 1, 4):
        put(M + W // 4, y, mix(FELT, (120, 170, 130), 0.35))
    im.save(os.path.join(OUT, "table_top.png"))


BALL = {0: (232, 228, 214), 1: (222, 180, 58), 2: (52, 88, 168), 3: (182, 52, 44), 4: (104, 62, 140),
        5: (220, 118, 44), 6: (44, 120, 70), 7: (124, 40, 38), 8: (22, 22, 26)}
ROWS = [(2, 5), (1, 6), (0, 7), (0, 7), (0, 7), (0, 7), (1, 6), (2, 5)]


def balls():
    im = Image.new("RGBA", (8 * 17, 8), (0, 0, 0, 0))
    px = im.load()
    cream = BALL[0]
    for n in range(16):
        col = BALL[n if n <= 8 else n - 8]
        stripe = n >= 9
        for y in range(8):
            a, b = ROWS[y]
            for x in range(a, b + 1):
                c = col
                if stripe and (y <= 1 or y >= 6):
                    c = cream
                # shade the lower right rim, light the upper left
                rim = x == a or x == b or y == 0 or y == 7 or (y in (1, 6) and (x == a + 1 or x == b - 1))
                if rim and (x + y >= 7):
                    c = mix(c, (0, 0, 0), 0.45)
                elif x + y >= 9:
                    c = mix(c, (0, 0, 0), 0.22)
                if (x, y) in ((2, 2), (3, 2), (2, 3)) or (x, y) == (2, 1) and stripe:
                    c = mix(c, (255, 255, 255), 0.55 if (x, y) != (2, 2) else 0.75)
                if n > 0 and n != 8 and (x, y) in ((4, 4),) and not stripe:
                    c = mix(c, cream, 0.85)  # the number spot
                if n == 8 and (x, y) in ((4, 4), (4, 3)):
                    c = (220, 220, 210)
                if stripe and (x, y) == (4, 4):
                    c = mix(c, cream, 0.8)
                px[n * 8 + x, y] = clamp(c) + (255,)
    for y in range(8):  # the shadow frame
        a, b = ROWS[y]
        for x in range(a, b + 1):
            px[16 * 8 + x, y] = (0, 0, 0, 90)
    im.save(os.path.join(OUT, "balls.png"))


def cue():
    im = Image.new("RGBA", (120, 4), (0, 0, 0, 0))
    px = im.load()
    for x in range(120):
        t = x / 119.0
        if x >= 117:
            c = (70, 110, 150)  # the chalked tip
        elif x >= 113:
            c = (226, 220, 200)  # the ferrule
        elif x < 34:
            c = (52, 30, 24) if (x // 3) % 5 else (196, 160, 84)  # the wrapped butt, brass rings
        else:
            c = mix((132, 90, 52), (206, 168, 112), t)
        rows = (0, 1, 2, 3) if x < 60 else ((1, 2) if x >= 100 else (0, 1, 2, 3) if x < 80 else (1, 2, 3))
        for y in rows:
            k = c if y in (1, 2) else mix(c, (0, 0, 0), 0.4 if y == 3 else 0.15)
            if y == 1:
                k = mix(k, (255, 255, 255), 0.18)
            px[x, y] = clamp(k) + (255,)
    im.save(os.path.join(OUT, "cue.png"))


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    table()
    balls()
    cue()
    print("baked", OUT)
