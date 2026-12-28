"""THE HALL OF HEROES' TEXTURES (the Developer 2026-11-30: "it needs a proper hall of heroes"). Pixel textures for the
hall's authored props (tools/blender/heroes_hall.py), drawn here at the kit's density (about 112 px a metre, as the
walls' 105 and the floor's 126: docs/lobby_audit/AUDIT.md found the Meshy props at 27-100), hard pixels, the lobby's
granite / steel / brass with walnut and a ceremonial red. No model generator, no photo.

  python tools/iso/heroes_tex.py   -> assets/iso/tex/hh_*.png, assets/iso/decor/hh_runner.png
"""
import os, random
from PIL import Image, ImageDraw

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
TEX = os.path.join(ROOT, "assets", "iso", "tex")
DECOR = os.path.join(ROOT, "assets", "iso", "decor")
R = random.Random(1998)


def save(im, name, where=TEX):
    im.save(os.path.join(where, name + ".png"))
    print(name, im.size)


def shade(c, k):
    return tuple(max(0, min(255, int(round(v * k)))) for v in c[:3]) + tuple(c[3:])


def granite():
    """Polished black granite: the lobby plinth's stone (prop_plinth_granite.png), 128 px, darkened a touch."""
    src = Image.open(os.path.join(TEX, "prop_plinth_granite.png")).convert("RGB").crop((0, 0, 128, 128))
    px = src.load()
    for y in range(128):
        for x in range(128):
            px[x, y] = shade(px[x, y], 0.92)
    save(src, "hh_granite")
    # the dais' paler stone: the floor's granite, so the steps read against the black wall
    fl = Image.open(os.path.join(ROOT, "assets", "iso", "skin", "floor_granite.png")).convert("RGB").resize((128, 128), Image.NEAREST)
    px = fl.load()
    for y in range(128):
        for x in range(128):
            px[x, y] = shade(px[x, y], 0.78)
    save(fl, "hh_stone")


def wood():
    """Dark walnut: 4 planks of 16 px along u, a seam under each, long grain streaks, a few darker knots."""
    im = Image.new("RGB", (64, 64))
    px = im.load()
    base = [(74, 48, 31), (68, 43, 28), (80, 52, 33), (71, 46, 30)]
    for p in range(4):
        b = base[p]
        streak = [R.uniform(0.9, 1.1) for _ in range(16)]
        for y in range(16):
            run = 1.0
            for x in range(64):
                if R.random() < 0.08:
                    run = R.uniform(0.93, 1.07)
                k = streak[y] * run
                if y == 15:
                    k *= 0.6  # the seam
                elif y == 0:
                    k *= 1.12  # the lit edge
                px[x, p * 16 + y] = shade(b, k)
        if R.random() < 0.8:
            kx, ky = R.randrange(4, 60), p * 16 + R.randrange(4, 12)
            for dx, dy in ((0, 0), (1, 0), (0, 1), (-1, 0)):
                px[kx + dx, ky + dy] = shade(b, 0.62)
    save(im, "hh_wood")


def metal(name, c, hi, lo):
    """Brushed metal: rows of slightly different tone, a few brighter flecks. No band lines (a light and a dark row
    every 16 px read as planks on the brazier's bowl and the cases' lids)."""
    im = Image.new("RGB", (32, 32))
    px = im.load()
    for y in range(32):
        k = R.uniform(0.96, 1.04)
        for x in range(32):
            col = shade(c, k * (1.04 if (x * 7 + y * 3) % 11 == 0 else 1.0))
            px[x, y] = col
    save(im, name)


def cloth(name, c, size=(64, 64)):
    im = Image.new("RGB", size)
    px = im.load()
    for y in range(size[1]):
        for x in range(size[0]):
            k = 1.0 + (0.05 if (x + y) % 2 == 0 else -0.04) + R.uniform(-0.03, 0.03)
            px[x, y] = shade(c, k)
    save(im, name)
    return im


def runner():
    """The red runner, a floor decal (64 px a metre as the other decals: 2 x 9 m): deep red weave, a gold line and a
    dark band down each edge, a gold fringe at each end."""
    w, h = 128, 576
    im = Image.new("RGBA", (w, h))
    px = im.load()
    red, dark, gold = (122, 22, 28), (78, 14, 20), (206, 164, 74)
    for y in range(h):
        for x in range(w):
            c = red
            e = min(x, w - 1 - x)
            if e < 3:
                c = dark
            elif 6 <= e < 8:
                c = gold
            elif 10 <= e < 11:
                c = dark
            k = 1.0 + (0.06 if (x + y) % 2 == 0 else -0.04) + R.uniform(-0.03, 0.03)
            c = shade(c, k)
            a = 255
            if y < 5 or y >= h - 5:  # the fringe: every other pixel column
                c = shade(gold, R.uniform(0.85, 1.05))
                a = 255 if x % 2 == 0 else 0
            px[x, y] = c + (a,)
    save(im, "hh_runner", DECOR)


def flame(name, w, h):
    """A flame card (alpha): a white-yellow core, orange body, red tips; ragged."""
    im = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    px = im.load()
    cx = (w - 1) / 2.0
    for y in range(h):
        t = 1.0 - y / (h - 1.0)  # 0 the base, 1 the tip
        # (a teardrop: narrow at the foot, widest a third up, drawn to a leaning tip; GPT's check 2026-11-30: the
        # straight cone read as "glowing yellow Christmas trees")
        import math
        half = (w / 2.0) * (math.sin(min(1.0, t / 0.34) * math.pi / 2) if t < 0.34 else (1.0 - (t - 0.34) / 0.66) ** 1.25) * 0.92
        half += R.choice((-1, 0, 0, 0, 1)) * (1 if w > 10 else 0)
        lean = (w * 0.12) * math.sin(t * 5.0) * t
        for x in range(w):
            dxy = abs(x - cx - lean)
            if dxy > half:
                continue
            core = dxy / max(half, 0.5)
            if core < 0.3 and t < 0.4:
                c = (255, 232, 160)
            elif core < 0.62 and t < 0.66:
                c = (250, 170, 52)
            elif t < 0.86:
                c = (226, 98, 30)
            else:
                c = (170, 44, 26)
            px[x, y] = c + (255,)
    save(im, name)


def glass():
    """Case glass for a scissored material: clear, with a pixel highlight streak and a faint dither of pale blue."""
    im = Image.new("RGBA", (32, 32), (0, 0, 0, 0))
    px = im.load()
    for y in range(32):
        for x in range(32):
            if (x + y) in (9, 10) and 4 < y < 9:  # (one short glint a tile: more read as cracked glass)  # (the streaks only: a dot grid read as wire mesh)
                px[x, y] = (214, 232, 240, 255)
    save(im, "hh_glass")


def paper():
    """The floor lantern's lit paper: warm, a walnut lattice (a frame and two bars), brighter in the middle."""
    w, h = 32, 80
    im = Image.new("RGB", (w, h))
    px = im.load()
    for y in range(h):
        for x in range(w):
            g = 1.0 - 0.35 * (abs(y - h * 0.55) / (h * 0.55)) - 0.15 * abs(x - 15.5) / 16.0
            c = shade((255, 214, 138), g)
            if x < 2 or x >= w - 2 or y < 3 or y >= h - 3 or y in (27, 28, 53, 54) or x in (15, 16):
                c = (58, 38, 25)
            px[x, y] = c
    save(im, "hh_paper")


def banner(name, field, crest_tint):
    """A hanging banner, 88 x 208 px (0.8 x 1.9 m): the field, a gold border, the unit crest large in the upper half,
    three gold bars under it, a swallow-tail cut and gold fringe at the foot."""
    w, h = 88, 208
    im = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    px = im.load()
    gold = (206, 164, 74)
    for y in range(h):
        cut = max(0, y - (h - 22))  # the swallow tail: the middle rises
        for x in range(w):
            if cut and abs(x - 43.5) < cut * 1.6:
                continue
            c = shade(field, 1.0 + (0.05 if (x + y) % 2 == 0 else -0.04) - 0.10 * ((x // 22) % 2 == 1))
            e = min(x, w - 1 - x, y)
            if 3 <= e < 5:
                c = gold
            px[x, y] = c + (255,)
    crest = Image.open(os.path.join(DECOR, "crest.png")).convert("RGBA")
    crest = crest.resize((crest.width * 2, crest.height * 2), Image.NEAREST)
    cp = crest.load()
    for y in range(crest.height):
        for x in range(crest.width):
            r, g, b, a = cp[x, y]
            if a > 128:
                l = (r + g + b) / 3.0 / 255.0
                cp[x, y] = shade(crest_tint, 0.55 + 0.75 * l) + (255,)
            else:
                cp[x, y] = (0, 0, 0, 0)
    im.alpha_composite(crest, ((w - crest.width) // 2, 26))
    d = ImageDraw.Draw(im)
    for i in range(3):
        d.rectangle([24, 124 + i * 9, 63, 126 + i * 9], fill=gold + (255,))
    px = im.load()
    for x in range(w):  # the fringe along the cut
        for y in range(h - 1, h - 40, -1):
            if px[x, y][3]:
                px[x, y] = shade(gold, 0.9 if x % 2 else 1.05) + (255,)
                if y > 0:
                    px[x, y - 1] = shade(gold, 0.8) + (255,)
                break
    save(im, name)


def wreath():
    """A funeral wreath card (alpha), 80 px: a ring of dark leaves, white and yellow chrysanthemums on it, a red
    ribbon hanging from the foot."""
    s = 80
    im = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    px = im.load()
    c0 = (s - 1) / 2.0
    for y in range(s):
        for x in range(s):
            r = ((x - c0) ** 2 + (y - c0 + 6) ** 2) ** 0.5
            if 17 <= r <= 31:
                px[x, y] = shade((34, 78, 44), R.uniform(0.75, 1.2)) + (255,)
    import math
    for i in range(14):
        a = i / 14.0 * math.tau
        fx, fy = int(round(c0 + math.cos(a) * 24)), int(round(c0 - 6 + math.sin(a) * 24))
        col = (244, 244, 236) if i % 3 else (238, 204, 84)
        for dx in range(-3, 4):
            for dy in range(-3, 4):
                d2 = dx * dx + dy * dy
                if d2 <= 9 and 0 <= fx + dx < s and 0 <= fy + dy < s:
                    px[fx + dx, fy + dy] = shade(col, 1.0 if d2 > 2 else 0.86) + (255,)
        px[fx, fy] = (214, 150, 40, 255)
    for y in range(58, 80):  # the ribbon's two tails
        for x in (34, 35, 36, 37, 42, 43, 44, 45):
            px[x + (y - 58) // 8 * (-1 if x < 40 else 1), y] = shade((150, 24, 30), 1.1 if x % 2 else 0.9) + (255,)
    save(im, "hh_wreath")


def flowers():
    """An altar vase's flowers (alpha card), 40 x 48: green stems fanning, white lilies and a yellow one."""
    im = Image.new("RGBA", (40, 48), (0, 0, 0, 0))
    px = im.load()
    heads = [(8, 10), (20, 5), (31, 11), (13, 19), (27, 21), (20, 15)]
    for hx, hy in heads:
        steps = 47 - hy
        for i in range(steps):
            x = int(round(20 + (hx - 20) * (1 - i / steps)))
            px[x, 47 - (steps - i) + 0] = (40, 92, 50, 255)
    for i, (hx, hy) in enumerate(heads):
        col = (246, 246, 238) if i != 5 else (240, 206, 90)
        for dx in range(-3, 4):
            for dy in range(-3, 4):
                if abs(dx) + abs(dy) <= 4:
                    px[hx + dx, hy + dy] = shade(col, 1.0 if abs(dx) + abs(dy) > 1 else 0.85) + (255,)
        px[hx, hy] = (220, 160, 50, 255)
    save(im, "hh_flowers")


def relics():
    """The cases' relics: a folded flag's top (white, the red disc's edge showing), a navy velvet cushion, a brass
    plaque with engraved lines."""
    im = Image.new("RGB", (48, 32), (236, 234, 226))
    d = ImageDraw.Draw(im)
    d.ellipse([26, 6, 62, 42], fill=(176, 32, 38))
    for y in range(0, 32, 8):
        d.line([0, y, 47, y], fill=(206, 204, 196))
    save(im, "hh_relic_flag")
    cu = cloth("hh_velvet", (30, 36, 72), (32, 32))
    im = Image.new("RGB", (48, 12), (176, 140, 66))
    d = ImageDraw.Draw(im)
    d.rectangle([0, 0, 47, 11], outline=(110, 82, 34))
    d.line([1, 1, 46, 1], fill=(226, 196, 110))
    for y, x0, x1 in ((4, 8, 39), (7, 13, 34)):
        d.line([x0, y, x1, y], fill=(70, 50, 22))
    save(im, "hh_plaque")
    # the medals laid on the cushion: the wall decal's art, on velvet
    med = Image.open(os.path.join(DECOR, "medals.png")).convert("RGBA")
    bg = cloth("hh_velvet_m", (30, 36, 72), med.size).convert("RGBA")
    bg.alpha_composite(med)
    os.remove(os.path.join(TEX, "hh_velvet_m.png"))
    save(bg.convert("RGB"), "hh_relic_medals")


if __name__ == "__main__":
    granite()
    wood()
    metal("hh_brass", (190, 150, 70), (236, 204, 118), (120, 90, 38))
    metal("hh_bronze", (112, 78, 44), (160, 118, 68), (66, 44, 24))
    metal("hh_steel", (86, 94, 106), (128, 138, 150), (50, 56, 64))
    cloth("hh_red", (98, 18, 26))
    cloth("hh_wax", (232, 224, 200), (16, 16))
    runner()
    flame("hh_flame", 7, 12)
    flame("hh_fire", 40, 56)
    glass()
    paper()
    banner("hh_banner_red", (128, 22, 30), (220, 180, 86))
    banner("hh_banner_navy", (26, 34, 78), (220, 180, 86))
    wreath()
    flowers()
    relics()
