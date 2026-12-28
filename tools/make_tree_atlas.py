"""Paint the tree texture atlas (PS1 style: 256x256, 64 px tiles, few colours, hard alpha).
Usage: python tools/make_tree_atlas.py [out.png]   (default assets/trees/tree_atlas.png)

Tiles (column, row), as scripts/props.gd's tree meshes map them:
  (0,0) sugi bark  (1,0) pine bark  (2,0) keyaki bark  (3,0) bamboo culm
  (0,1) sugi foliage, ragged drooping lower edge   (1,1) pine needle tufts
  (2,1) keyaki leaf clusters, ragged edges          (3,1) bamboo leaves (cards)
  (0,2) stump top, rings                            (1,2) broken wood
Alpha is 0 or 255 only (the trees are drawn with alpha scissor). Seeded: the same every run.
"""
import math
import os
import random
import sys

from PIL import Image

T = 64
rng = random.Random(1907)
img = Image.new("RGBA", (T * 4, T * 4), (0, 0, 0, 0))
px = img.load()


def put(tx, ty, x, y, c, a=255):
    if 0 <= x < T and 0 <= y < T:
        px[tx * T + x, ty * T + y] = (max(0, min(255, int(c[0]))), max(0, min(255, int(c[1]))), max(0, min(255, int(c[2]))), a)


def get(tx, ty, x, y):
    return px[tx * T + x, ty * T + y]


def shade(c, k):
    return (c[0] * k, c[1] * k, c[2] * k)


def jit(c, amt=0.07):
    return shade(c, 1.0 + rng.uniform(-amt, amt))


def line(tx, ty, x0, y0, x1, y1, c, wrap=False):
    n = int(max(abs(x1 - x0), abs(y1 - y0))) + 1
    for i in range(n + 1):
        t = i / max(n, 1)
        x = int(round(x0 + (x1 - x0) * t))
        y = int(round(y0 + (y1 - y0) * t))
        if wrap:
            x %= T
        put(tx, ty, x, y, c)


def noise1(seed, n=T, smooth=4):
    r = random.Random(seed)
    pts = [r.random() for _ in range(n // smooth + 2)]
    out = []
    for i in range(n):
        f = i / smooth
        a = int(f)
        t = f - a
        t = t * t * (3 - 2 * t)
        out.append(pts[a] * (1 - t) + pts[a + 1] * t)
    return out


# --- bark -------------------------------------------------------------------------------

def bark_sugi(tx, ty):
    base = (98, 60, 42)
    col = noise1(11, T, 3)
    for x in range(T):
        k = 0.78 + 0.4 * col[x]
        for y in range(T):
            wob = math.sin(y * 0.21 + x * 0.6) * 0.06
            put(tx, ty, x, y, jit(shade(base, k + wob), 0.05))
    for _ in range(26):  # fibrous strips, long and pale or dark
        x = rng.randrange(T)
        c = (138, 92, 64) if rng.random() < 0.5 else (58, 36, 26)
        y0 = rng.randrange(T)
        for y in range(rng.randrange(12, 40)):
            put(tx, ty, (x + (y // 9)) % T, (y0 + y) % T, c)


def bark_pine(tx, ty):
    crack = (52, 38, 32)
    for y in range(T):
        for x in range(T):
            put(tx, ty, x, y, crack)
    y = 0
    while y < T:  # rows of plates, offset like brickwork
        h = rng.randrange(6, 11)
        x = rng.randrange(-8, 0)
        while x < T:
            w = rng.randrange(9, 18)
            c = rng.choice([(132, 78, 52), (118, 70, 50), (146, 96, 64), (104, 74, 60)])
            y1 = y + rng.randrange(0, 3)
            y2 = y + h + rng.randrange(-1, 3)
            for yy in range(y1 + 1, min(y2, T)):
                for xx in range(x + 1 + (yy % 3 == 0), x + w - (yy % 4 == 1)):
                    put(tx, ty, xx % T, yy, jit(c, 0.05))
            x += w
        y += h


def bark_keyaki(tx, ty):
    base = (112, 106, 96)
    blot = noise1(23, T * 2, 5)
    for y in range(T):
        for x in range(T):
            k = 0.85 + 0.3 * blot[(x + y * 3) % len(blot)] * blot[(y * 2 + x // 2) % len(blot)]
            put(tx, ty, x, y, jit(shade(base, k), 0.05))
    for _ in range(14):  # flaking patches, paler, ochre under
        cx, cy = rng.randrange(T), rng.randrange(T)
        w, h = rng.randrange(4, 9), rng.randrange(3, 7)
        c = (140, 132, 112) if rng.random() < 0.6 else (124, 108, 86)
        for yy in range(h):
            for xx in range(w):
                put(tx, ty, (cx + xx) % T, (cy + yy) % T, jit(c, 0.04))
    for _ in range(30):  # lenticels
        x, y = rng.randrange(T), rng.randrange(T)
        line(tx, ty, x, y, x + 2, y, (78, 72, 64), wrap=True)


def bamboo_culm(tx, ty):
    base = (98, 132, 58)
    for x in range(T):
        k = 0.62 + 0.5 * math.sin(math.pi * (x + 0.5) / T)
        for y in range(T):
            put(tx, ty, x, y, jit(shade(base, k), 0.03))
    for ny in (0, 16, 32, 48):  # the nodes
        for x in range(T):
            k = 0.62 + 0.5 * math.sin(math.pi * (x + 0.5) / T)
            put(tx, ty, x, ny, shade((156, 166, 96), k))
            put(tx, ty, x, ny + 1, shade((150, 160, 92), k))
            put(tx, ty, x, (ny + 2) % T, shade((60, 84, 38), k))
    for _ in range(10):  # a little ageing
        x, y = rng.randrange(T), rng.randrange(T)
        line(tx, ty, x, y, x, y + rng.randrange(3, 8), (122, 128, 70))


# --- foliage ----------------------------------------------------------------------------

def foliage_sugi(tx, ty):
    """Dense sprays, dark blue-green; the lower edge droops in ragged points (the alpha)."""
    greens = [(30, 52, 34), (40, 66, 40), (54, 82, 46), (24, 42, 28)]
    edge = noise1(31, T, 3)
    for x in range(T):
        bottom = 44 + int(edge[x] * 10) + (6 if x % 6 in (2, 3) else 0) + (5 if x % 13 == 7 else 0)
        for y in range(min(bottom, T)):
            band = (y // 7) % 2
            put(tx, ty, x, y, jit(greens[band], 0.06))
    for _ in range(420):  # needle sprays: short diagonal strokes
        x, y = rng.randrange(T), rng.randrange(T)
        if get(tx, ty, x, y)[3] == 0:
            continue
        d = rng.choice([-1, 1])
        c = rng.choice(greens[1:3] + [(64, 94, 52)])
        for i in range(rng.randrange(2, 5)):
            if 0 <= x + i * d < T and get(tx, ty, x + i * d, min(y + i // 2, T - 1))[3]:
                put(tx, ty, x + i * d, y + i // 2, c)


def foliage_pine(tx, ty):
    """Tufts of long needles round an opaque core; ragged all round."""
    greens = [(40, 66, 38), (56, 88, 46), (30, 50, 30), (70, 104, 54)]
    for y in range(T):
        for x in range(T):
            if ((x - 32) / 30.0) ** 2 + ((y - 32) / 22.0) ** 2 < 1.0:
                put(tx, ty, x, y, jit(greens[0], 0.06))
    for _ in range(34):
        cx, cy = rng.randrange(4, T - 4), rng.randrange(6, T - 6)
        r = rng.randrange(5, 10)
        c = rng.choice(greens)
        for k in range(14):
            a = 2 * math.pi * k / 14 + rng.uniform(-0.2, 0.2)
            line(tx, ty, cx, cy, cx + math.cos(a) * r, cy + math.sin(a) * r * 0.8, c)


def foliage_keyaki(tx, ty):
    """Clusters of small leaves, mid green, gaps toward the edges."""
    greens = [(62, 92, 38), (80, 112, 46), (48, 72, 30), (98, 126, 56)]
    for _ in range(900):
        x, y = rng.uniform(0, T), rng.uniform(0, T)
        dx, dy = abs(x - 32) / 32.0, abs(y - 32) / 32.0
        if max(dx, dy) > 0.82 and rng.random() < 0.65:
            continue
        c = rng.choice(greens)
        if y > 44:
            c = shade(c, 0.82)
        for yy in range(2):
            for xx in range(3):
                if not (yy == 1 and xx == 2):
                    put(tx, ty, int(x) + xx, int(y) + yy, jit(c, 0.04))
    # fill pin-holes in the middle so the crown reads solid close up
    for y in range(8, T - 8):
        for x in range(8, T - 8):
            if get(tx, ty, x, y)[3] == 0:
                put(tx, ty, x, y, greens[2])


def foliage_bamboo(tx, ty):
    """Slender drooping leaves on nothing (cards)."""
    greens = [(118, 150, 62), (96, 128, 48), (140, 164, 80), (84, 112, 44)]
    for _ in range(46):
        x0, y0 = rng.uniform(6, T - 6), rng.uniform(2, T - 20)
        a = rng.uniform(0.35, 2.8)  # mostly hanging down and out
        ln = rng.uniform(12, 22)
        c = rng.choice(greens)
        for i in range(int(ln)):
            t = i / ln
            w = 1.6 * math.sin(math.pi * t)
            x = x0 + math.cos(a) * i
            y = y0 + math.sin(a) * i + t * t * 4
            for o in range(-int(w), int(w) + 1):
                put(tx, ty, int(x - math.sin(a) * o), int(y + math.cos(a) * o), jit(c, 0.04))


# --- wood -------------------------------------------------------------------------------

def stump_top(tx, ty):
    for y in range(T):
        for x in range(T):
            r = math.hypot(x - 31.5, y - 31.5)
            if r > 31:
                put(tx, ty, x, y, (70, 50, 36))
            elif r > 27:
                put(tx, ty, x, y, jit((92, 62, 42), 0.06))
            else:
                ring = 0.88 + 0.12 * math.sin(r * 1.7)
                put(tx, ty, x, y, jit(shade((176, 140, 94), ring), 0.03))
    for _ in range(6):  # radial checks
        a = rng.uniform(0, 2 * math.pi)
        line(tx, ty, 32, 32, 32 + math.cos(a) * 24, 32 + math.sin(a) * 24, (120, 90, 60))


def broken_wood(tx, ty):
    for x in range(T):
        k = 0.85 + 0.25 * rng.random()
        for y in range(T):
            put(tx, ty, x, y, jit(shade((170, 132, 86), k), 0.04))
    for _ in range(40):
        x, y = rng.randrange(T), rng.randrange(T)
        line(tx, ty, x, y, x, y + rng.randrange(6, 20), rng.choice([(130, 96, 62), (196, 160, 110)]))


bark_sugi(0, 0)
bark_pine(1, 0)
bark_keyaki(2, 0)
bamboo_culm(3, 0)
foliage_sugi(0, 1)
foliage_pine(1, 1)
foliage_keyaki(2, 1)
foliage_bamboo(3, 1)
stump_top(0, 2)
broken_wood(1, 2)

# Brightness per tile, so the textured trees land near the old flat-coloured ones and the
# terrain's canopy shading at range (the material multiplies by vertex shade and tint).
GAIN = {(0, 0): 1.4, (1, 0): 1.35, (2, 0): 1.3, (3, 0): 1.1, (0, 1): 1.9, (1, 1): 1.8, (2, 1): 1.45, (3, 1): 1.2}
for (gx, gy), k in GAIN.items():
    for y in range(T):
        for x in range(T):
            r, g, b, a = get(gx, gy, x, y)
            if a:
                put(gx, gy, x, y, (r * k, g * k, b * k))

# Few colours per tile, like the era: quantize the RGB, keep the hard alpha.
rgb = img.convert("RGB").quantize(colors=64, method=Image.Quantize.MEDIANCUT, dither=Image.Dither.NONE).convert("RGB")
out_img = Image.merge("RGBA", (*rgb.split(), img.split()[3]))
# Under transparent texels, bleed the neighbouring colour in (mipmaps then don't fringe dark).
op = out_img.load()
for _ in range(3):
    src = out_img.copy().load()
    for y in range(out_img.height):
        for x in range(out_img.width):
            if src[x, y][3] == 0:
                for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                    nx, ny = x + dx, y + dy
                    if 0 <= nx < out_img.width and 0 <= ny < out_img.height and src[nx, ny][3] and (nx // T, ny // T) == (x // T, y // T):
                        op[x, y] = src[nx, ny][:3] + (0,)
                        break
out = sys.argv[1] if len(sys.argv) > 1 else "assets/trees/tree_atlas.png"
os.makedirs(os.path.dirname(out), exist_ok=True)
out_img.save(out)
print("wrote", out)
