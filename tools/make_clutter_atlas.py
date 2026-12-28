"""Paint the ground clutter atlas for the PAINTED mission style (scripts/mission_style.gd).
Usage: python tools/make_clutter_atlas.py [out.png]   (default assets/props/clutter_atlas.png)

The lounge's pixel-art manners at PS2 scale: 256x256, 64 px tiles, light from the top left,
hue-shifted ramps (cool shadows, warm highlights), a darker selective outline on the cut-out
tiles, hard alpha (alpha scissor). Seeded: the same every run.

Tiles (column, row), as scripts/mission_style.gd's meshes map them:
  (0,0) grass tuft card    (1,0) bush leaf clump (radial)   (2,0) young conifer tier   (3,0) rock
  (0,1) bamboo leaf spray  (1,1) bamboo culm                (2,1) rice straw           (3,1) weathered wood
  (0,2) rusty steel        (1,2) charred wood               (2,2) susuki (pampas) card (3,2) reeds card
  (0,3) ground shadow      (1,3) shrine red lacquer         (2,3) white post paint     (3,3) wildflower card
"""
import math
import os
import random
import sys

from PIL import Image

T = 64
rng = random.Random(2610)
img = Image.new("RGBA", (T * 4, T * 4), (0, 0, 0, 0))
px = img.load()


def put(tx, ty, x, y, c, a=255):
    x, y = int(x), int(y)
    if 0 <= x < T and 0 <= y < T:
        px[tx * T + x, ty * T + y] = (max(0, min(255, int(c[0]))), max(0, min(255, int(c[1]))), max(0, min(255, int(c[2]))), a)


def get(tx, ty, x, y):
    return px[tx * T + x, ty * T + y]


def has(tx, ty, x, y):
    return 0 <= x < T and 0 <= y < T and get(tx, ty, x, y)[3] > 0


def shade(c, k):
    return (c[0] * k, c[1] * k, c[2] * k)


def jit(c, amt=0.06):
    return shade(c, 1.0 + rng.uniform(-amt, amt))


def ramp(base, v):
    """A pixel-art ramp: v 0 (deep shadow, cool) .. 1 (highlight, warm)."""
    i = max(0, min(4, int(v * 5)))
    k = [0.52, 0.7, 0.86, 1.0, 1.2][i]
    shift = [(-6, 0, 14), (-4, 0, 8), (0, 0, 0), (0, 0, 0), (16, 12, -6)][i]
    return (base[0] * k + shift[0], base[1] * k + shift[1], base[2] * k + shift[2])


def outline(tx, ty, k=0.55):
    """Darken every opaque texel next to a clear one (the lounge's crisp edges)."""
    edge = []
    for y in range(T):
        for x in range(T):
            if has(tx, ty, x, y):
                for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                    if not has(tx, ty, x + dx, y + dy) and 0 <= x + dx < T and 0 <= y + dy < T:
                        edge.append((x, y))
                        break
    for x, y in edge:
        r, g, b, a = get(tx, ty, x, y)
        put(tx, ty, x, y, (r * k, g * k, b * k * 1.05))


def line(tx, ty, x0, y0, x1, y1, c, w=1):
    n = int(max(abs(x1 - x0), abs(y1 - y0))) + 1
    for i in range(n + 1):
        t = i / max(n, 1)
        x = x0 + (x1 - x0) * t
        y = y0 + (y1 - y0) * t
        for o in range(w):
            put(tx, ty, round(x) + o, round(y), c)


def vnoise(seed, scale):
    r = random.Random(seed)
    g = [[r.random() for _ in range(T // scale + 2)] for _ in range(T // scale + 2)]

    def f(x, y):
        fx, fy = x / scale, y / scale
        ix, iy = int(fx), int(fy)
        tx_, ty_ = fx - ix, fy - iy
        tx_ = tx_ * tx_ * (3 - 2 * tx_)
        ty_ = ty_ * ty_ * (3 - 2 * ty_)
        n = len(g)
        a = g[iy % n][ix % n] * (1 - tx_) + g[iy % n][(ix + 1) % n] * tx_
        b = g[(iy + 1) % n][ix % n] * (1 - tx_) + g[(iy + 1) % n][(ix + 1) % n] * tx_
        return a * (1 - ty_) + b * ty_
    return f


# --- grasses (cards: rooted at the bottom edge) --------------------------------------------

def blades(tx, ty, base, n, hmin, hmax, lean, tip=None, wmax=2):
    for _ in range(n):
        x0 = rng.uniform(8, T - 8)
        h = rng.uniform(hmin, hmax)
        bend = rng.uniform(-lean, lean)
        w = rng.choice([1, 1, 2]) if wmax > 1 else 1
        v0 = rng.random()
        for i in range(int(h)):
            t = i / h
            x = x0 + bend * t * t * h * 0.5
            y = T - 1 - i
            v = 0.15 + 0.85 * t * (0.6 + 0.4 * v0)  # dark at the root, lit toward the tip
            c = ramp(base, v)
            if tip and t > 0.8:
                c = tip
            for o in range(w if t < 0.7 else 1):
                put(tx, ty, x + o, y, jit(c, 0.04))


def grass(tx, ty):
    blades(tx, ty, (112, 150, 62), 95, 16, 46, 1.4, None)
    blades(tx, ty, (150, 160, 74), 18, 14, 34, 1.6, (196, 190, 112))  # a few dry, seeding stalks
    outline(tx, ty, 0.62)


def susuki(tx, ty):
    blades(tx, ty, (128, 140, 70), 40, 26, 50, 1.2, None, wmax=1)
    for _ in range(9):  # silver plumes on long stalks, nodding
        x0 = rng.uniform(12, T - 12)
        h = rng.uniform(46, 62)
        bend = rng.uniform(-0.5, 0.5)
        for i in range(int(h)):
            t = i / h
            x = x0 + bend * t * t * 20
            y = T - 1 - i
            if t < 0.72:
                put(tx, ty, x, y, ramp((150, 150, 90), 0.4 + 0.4 * t))
            else:
                for o in range(-1, 2):
                    if rng.random() < 0.8:
                        put(tx, ty, x + o + bend * 3 * (t - 0.72) * 10, y, jit(ramp((196, 182, 146), 0.45 + 0.4 * rng.random()), 0.05))
    outline(tx, ty, 0.68)


def reeds(tx, ty):
    blades(tx, ty, (98, 128, 66), 54, 34, 60, 0.6, None, wmax=2)
    for _ in range(7):  # cattail heads
        x = rng.uniform(10, T - 10)
        y = rng.uniform(8, 22)
        for i in range(7):
            put(tx, ty, x, y + i, ramp((112, 74, 44), 0.3 + 0.1 * i))
            put(tx, ty, x + 1, y + i, ramp((112, 74, 44), 0.5 + 0.1 * i))
        line(tx, ty, x, y + 7, x, T - 1, (90, 112, 60))
    outline(tx, ty, 0.66)


def flowers(tx, ty):
    blades(tx, ty, (106, 146, 60), 50, 12, 34, 1.6, None)
    for _ in range(16):
        x, y = rng.uniform(6, T - 6), rng.uniform(T - 38, T - 14)
        c = rng.choice([(236, 232, 214), (240, 206, 70), (214, 120, 170), (236, 232, 214), (150, 136, 220)])
        line(tx, ty, x, y + 2, x + rng.uniform(-2, 2), T - 1, (88, 122, 52))
        for dx, dy in ((0, 0), (1, 0), (-1, 0), (0, 1), (0, -1)):
            put(tx, ty, x + dx, y + dy, c)
        put(tx, ty, x, y, (250, 214, 90) if c[0] > 200 and c[2] > 200 else shade(c, 1.1))
    outline(tx, ty, 0.62)


# --- foliage -------------------------------------------------------------------------------

def bush(tx, ty):
    """Mapped radially on the clump (centre = the top): leaf clusters, lit top-left, ragged rim."""
    base = (92, 132, 56)
    for _ in range(520):
        a = rng.uniform(0, 2 * math.pi)
        r = math.sqrt(rng.random()) * 30
        x, y = 32 + math.cos(a) * r, 32 + math.sin(a) * r
        # the light: from the top left in tile space, and brighter toward the centre (the top)
        v = 0.55 + 0.35 * (1 - r / 30) - 0.25 * ((x - 32) + (y - 32)) / 40 + rng.uniform(-0.15, 0.15)
        c = ramp(base, max(0.0, min(0.99, v)))
        for dx, dy in ((0, 0), (1, 0), (0, 1), (1, 1), (2, 0)):
            if rng.random() < 0.85:
                put(tx, ty, x + dx, y + dy, jit(c, 0.03))
    for y in range(T):  # fill pin-holes inside so it reads solid
        for x in range(T):
            if math.hypot(x - 32, y - 32) < 24 and not has(tx, ty, x, y):
                put(tx, ty, x, y, ramp(base, 0.25))
    outline(tx, ty, 0.6)


def conifer(tx, ty):
    """A tier of young cedar: dense sprays, blue-green, a drooping ragged lower edge."""
    base = (52, 96, 60)
    edge = vnoise(7, 4)
    for x in range(T):
        bottom = 42 + int(edge(x, 0) * 12) + (6 if x % 7 in (3, 4) else 0)
        for y in range(min(bottom, T)):
            v = 0.3 + 0.55 * (1 - y / bottom) + 0.25 * (1 - x / T) - 0.15
            put(tx, ty, x, y, jit(ramp(base, max(0.0, min(0.99, v))), 0.05))
    for _ in range(360):  # needle sprays
        x, y = rng.randrange(T), rng.randrange(T)
        if not has(tx, ty, x, y):
            continue
        d = rng.choice([-1, 1])
        c = ramp(base, rng.choice([0.5, 0.75, 0.95]))
        for i in range(rng.randrange(2, 5)):
            if has(tx, ty, x + i * d, min(y + i // 2, T - 1)):
                put(tx, ty, x + i * d, y + i // 2, c)
    outline(tx, ty, 0.6)


def bamboo_leaves(tx, ty):
    base = (128, 160, 66)
    for _ in range(50):
        x0, y0 = rng.uniform(6, T - 6), rng.uniform(2, T - 22)
        a = rng.uniform(0.35, 2.8)
        ln = rng.uniform(12, 22)
        v0 = rng.random()
        for i in range(int(ln)):
            t = i / ln
            w = 1.6 * math.sin(math.pi * t)
            x = x0 + math.cos(a) * i
            y = y0 + math.sin(a) * i + t * t * 4
            for o in range(-int(w), int(w) + 1):
                put(tx, ty, x - math.sin(a) * o, y + math.cos(a) * o, ramp(base, 0.3 + 0.6 * v0 - 0.15 * o))
    outline(tx, ty, 0.62)


def bamboo_culm(tx, ty):
    base = (108, 144, 62)
    for x in range(T):
        v = 0.2 + 0.75 * math.sin(math.pi * (x + 0.5) / T) - 0.2 * x / T
        for y in range(T):
            put(tx, ty, x, y, jit(ramp(base, max(0.0, min(0.99, v))), 0.02))
    for ny in (0, 21, 42):
        for x in range(T):
            put(tx, ty, x, ny, (176, 184, 110))
            put(tx, ty, x, ny + 1, (70, 96, 44))


# --- stone, straw, wood, metal ---------------------------------------------------------------

def rock(tx, ty):
    base = (150, 142, 126)
    n = vnoise(3, 9)
    n2 = vnoise(5, 3)
    for y in range(T):
        for x in range(T):
            v = 0.25 + 0.55 * n(x, y) + 0.2 * n2(x, y) + 0.12 * (1 - y / T)
            put(tx, ty, x, y, jit(ramp(base, max(0.0, min(0.99, v))), 0.03))
    for _ in range(9):  # cracks with a lit lip
        x, y = rng.uniform(0, T), rng.uniform(0, T)
        a = rng.uniform(0, math.pi)
        for i in range(rng.randrange(8, 20)):
            a += rng.uniform(-0.4, 0.4)
            x += math.cos(a)
            y += math.sin(a)
            put(tx, ty, x % T, y % T, ramp(base, 0.0))
            put(tx, ty, x % T, (y - 1) % T, ramp(base, 0.95))
    for _ in range(140):  # lichen and moss specks, more on the top half
        x, y = rng.randrange(T), int(rng.random() ** 1.8 * T)
        put(tx, ty, x, y, rng.choice([(118, 138, 66), (96, 120, 56), (176, 170, 110)]))


def straw(tx, ty):
    base = (196, 164, 92)
    for x in range(T):
        k = rng.uniform(0.0, 1.0)
        for y in range(T):
            v = 0.3 + 0.5 * k + 0.2 * math.sin(y * 0.4 + x)
            put(tx, ty, x, y, jit(ramp(base, max(0.0, min(0.99, v))), 0.04))
    for ny in (14, 46):  # tie bands
        for x in range(T):
            put(tx, ty, x, ny, ramp((150, 116, 64), 0.25))
            put(tx, ty, x, ny + 1, ramp((150, 116, 64), 0.4))


def wood(tx, ty):
    base = (128, 106, 82)
    for x in range(T):
        k = 0.4 + 0.4 * rng.random()
        for y in range(T):
            v = k + 0.15 * math.sin(y * 0.25 + x * 1.3)
            put(tx, ty, x, y, jit(ramp(base, max(0.0, min(0.99, v))), 0.04))
    for x in (15, 31, 47, 63):  # plank seams
        for y in range(T):
            put(tx, ty, x, y, ramp(base, 0.0))


def steel(tx, ty):
    base = (104, 98, 92)
    n = vnoise(13, 7)
    for y in range(T):
        for x in range(T):
            v = 0.35 + 0.4 * n(x, y) + 0.2 * (1 - y / T)
            c = ramp(base, max(0.0, min(0.99, v)))
            if n(x * 1.7, y * 1.3) > 0.62:
                c = ramp((150, 82, 44), v)  # rust
            put(tx, ty, x, y, jit(c, 0.04))


def charred(tx, ty):
    base = (62, 52, 46)
    for x in range(T):
        k = rng.random()
        for y in range(T):
            v = 0.15 + 0.5 * k * (0.8 + 0.2 * math.sin(y * 0.5))
            put(tx, ty, x, y, jit(ramp(base, max(0.0, min(0.99, v))), 0.08))
    for _ in range(60):  # cracked char, grey ash
        x, y = rng.randrange(T), rng.randrange(T)
        line(tx, ty, x, y, x + rng.randrange(2, 6), y, rng.choice([(24, 20, 18), (128, 120, 112)]))


def shadow(tx, ty):
    """A soft-edged dark disc, dithered (ordered 4x4) toward its rim: the clutter's contact shadow."""
    bayer = [[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]
    for y in range(T):
        for x in range(T):
            r = math.hypot(x - 31.5, y - 31.5) / 31.5
            a = 1.0 - max(0.0, (r - 0.35) / 0.65)
            if a * 16 > bayer[y % 4][x % 4] + 0.5:
                put(tx, ty, x, y, (36, 40, 30))


def lacquer(tx, ty):
    base = (176, 52, 36)
    for y in range(T):
        for x in range(T):
            put(tx, ty, x, y, jit(ramp(base, 0.45 + 0.4 * (1 - y / T)), 0.05))
    for _ in range(30):  # worn through to the wood
        x, y = rng.randrange(T), rng.randrange(T)
        line(tx, ty, x, y, x + rng.randrange(1, 4), y, (110, 80, 60))


def paint(tx, ty):
    base = (226, 224, 214)
    for y in range(T):
        for x in range(T):
            v = 0.6 + 0.35 * (1 - y / T) + rng.uniform(-0.05, 0.05)
            put(tx, ty, x, y, ramp(base, min(0.99, v)))
    for _ in range(40):  # road grime splashed up the foot
        x, y = rng.randrange(T), rng.randrange(T // 2, T)
        put(tx, ty, x, y, (150, 140, 120))


grass(0, 0)
bush(1, 0)
conifer(2, 0)
rock(3, 0)
bamboo_leaves(0, 1)
bamboo_culm(1, 1)
straw(2, 1)
wood(3, 1)
steel(0, 2)
charred(1, 2)
susuki(2, 2)
reeds(3, 2)
shadow(0, 3)
lacquer(1, 3)
paint(2, 3)
flowers(3, 3)

# Under transparent texels, bleed the neighbouring colour in (mipmaps then don't fringe dark).
op = img.load()
for _ in range(4):
    src = img.copy().load()
    for y in range(img.height):
        for x in range(img.width):
            if src[x, y][3] == 0:
                for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                    nx, ny = x + dx, y + dy
                    if 0 <= nx < img.width and 0 <= ny < img.height and src[nx, ny][3] and (nx // T, ny // T) == (x // T, y // T):
                        op[x, y] = src[nx, ny][:3] + (0,)
                        break
out = sys.argv[1] if len(sys.argv) > 1 else "assets/props/clutter_atlas.png"
os.makedirs(os.path.dirname(out), exist_ok=True)
img.save(out)
print("wrote", out)
