"""THE AUTHORED PROPS' TEXTURES (the Developer 2026-11-30: "all the assets and textures need checking and probably redoing";
docs/lobby_audit/AUDIT.md: every Meshy prop a 256 px texture whatever its size). Pixel textures for the props built in
tools/blender/authored_props.py, drawn here: plain materials that tile at 112 px a metre, and small pieces of art that
are fitted to one face (a locker door, a drawer front, a row of books). Hard pixels, the base's palette.

  python tools/iso/authored_tex.py   -> assets/iso/tex/ap_*.png
"""
import math, os, random
from PIL import Image, ImageDraw

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
TEX = os.path.join(ROOT, "assets", "iso", "tex")
R = random.Random(1998)


def sh(c, k):
    return tuple(max(0, min(255, int(round(v * k)))) for v in c[:3])


def save(im, name):
    im.save(os.path.join(TEX, name + ".png"))


def flat(name, c, size=(32, 32), noise=0.035, rows=0.0):
    """A plain material: the colour with a little per-pixel noise; rows: brushed (each row its own tone)."""
    im = Image.new("RGB", size)
    px = im.load()
    for y in range(size[1]):
        rk = R.uniform(1 - rows, 1 + rows)
        for x in range(size[0]):
            px[x, y] = sh(c, rk * R.uniform(1 - noise, 1 + noise))
    save(im, name)
    return im


def panel(name, c, size=(64, 64), seam=32, rivets=True, noise=0.03):
    """Painted plate: a seam every `seam` px both ways (a dark line, a light one beside it), a rivet at the crossings."""
    im = Image.new("RGB", size)
    px = im.load()
    for y in range(size[1]):
        for x in range(size[0]):
            k = R.uniform(1 - noise, 1 + noise)
            if x % seam == 0 or y % seam == 0:
                k *= 0.62
            elif x % seam == 1 or y % seam == 1:
                k *= 1.16
            px[x, y] = sh(c, k)
    if rivets:
        for y in range(0, size[1], seam):
            for x in range(0, size[0], seam):
                for dx, dy in ((4, 4), (seam - 5, 4), (4, seam - 5), (seam - 5, seam - 5)):
                    px[(x + dx) % size[0], (y + dy) % size[1]] = sh(c, 1.35)
                    px[(x + dx) % size[0], (y + dy + 1) % size[1]] = sh(c, 0.6)
    save(im, name)


def planks(name, cols, n=4, size=(64, 64), vertical=False):
    im = Image.new("RGB", size)
    px = im.load()
    ph = size[1] // n
    for p in range(n):
        b = cols[p % len(cols)]
        for y in range(ph):
            row = R.uniform(0.93, 1.07)
            run = 1.0
            for x in range(size[0]):
                if R.random() < 0.08:
                    run = R.uniform(0.94, 1.06)
                k = row * run * (0.6 if y == ph - 1 else (1.1 if y == 0 else 1.0))
                px[x, p * ph + y] = sh(b, k)
    if vertical:
        im = im.transpose(Image.ROTATE_90)
    save(im, name)


def hazard(name, a=(226, 172, 38), b=(28, 28, 30), size=32, band=8):
    im = Image.new("RGB", (size, size))
    px = im.load()
    for y in range(size):
        for x in range(size):
            px[x, y] = sh(a if ((x + y) // band) % 2 == 0 else b, R.uniform(0.95, 1.05))
    save(im, name)


def grating(name, c=(52, 56, 62), size=32, step=4):
    im = Image.new("RGB", (size, size))
    px = im.load()
    for y in range(size):
        for x in range(size):
            bar = x % step == 0 or y % step == 0
            px[x, y] = sh(c, (1.25 if bar else 0.55) * R.uniform(0.95, 1.05))
    save(im, name)


def art(name, w, h, bg):
    im = Image.new("RGB", (w, h), bg)
    px = im.load()
    for y in range(h):
        for x in range(w):
            px[x, y] = sh(bg, R.uniform(0.97, 1.03))
    return im, ImageDraw.Draw(im)


def frame(d, w, h, c, k_hi=1.25, k_lo=0.6):
    d.line([0, 0, w - 1, 0], fill=sh(c, k_hi))
    d.line([0, 0, 0, h - 1], fill=sh(c, k_hi))
    d.line([0, h - 1, w - 1, h - 1], fill=sh(c, k_lo))
    d.line([w - 1, 0, w - 1, h - 1], fill=sh(c, k_lo))


def locker(name, c):
    """A locker's door, 40 x 200 px (0.36 x 1.8 m): a framed door, two rows of vent slots, a handle, a label holder."""
    w, h = 40, 200
    im, d = art(name, w, h, c)
    frame(d, w, h, c)
    d.rectangle([3, 3, w - 4, h - 4], outline=sh(c, 0.72))
    for y0 in (14, 168):
        for i in range(5):
            d.line([10, y0 + i * 4, w - 11, y0 + i * 4], fill=sh(c, 0.45))
            d.line([10, y0 + i * 4 + 1, w - 11, y0 + i * 4 + 1], fill=sh(c, 1.2))
    d.rectangle([w - 11, 92, w - 8, 108], fill=sh(c, 0.4))
    d.line([w - 12, 92, w - 12, 108], fill=sh(c, 1.3))
    d.rectangle([12, 46, 27, 54], fill=(214, 208, 190), outline=sh(c, 0.5))
    save(im, name)


def drawers(name, c, w, h, n, handle=(200, 196, 180), label=False):
    """A cabinet's front: n drawers one over another, each framed, a bar handle (and a label holder)."""
    im, d = art(name, w, h, c)
    dh = h / n
    for i in range(n):
        y0, y1 = int(round(i * dh)), int(round((i + 1) * dh)) - 1
        d.rectangle([0, y0, w - 1, y1], outline=sh(c, 0.55))
        d.line([1, y0 + 1, w - 2, y0 + 1], fill=sh(c, 1.22))
        cy = (y0 + y1) // 2
        hw = max(4, w // 5)
        d.rectangle([w // 2 - hw, cy + 2, w // 2 + hw, cy + 3], fill=handle)
        d.line([w // 2 - hw, cy + 4, w // 2 + hw, cy + 4], fill=sh(c, 0.45))
        if label:
            d.rectangle([w // 2 - 5, cy - 6, w // 2 + 5, cy - 2], fill=(222, 216, 198), outline=sh(c, 0.5))
    save(im, name)


def books(name, w=112, h=28):
    """A shelf of book spines, 1 m of them: each its own width, height and colour, a title band; dark behind."""
    im = Image.new("RGB", (w, h), (24, 20, 18))
    d = ImageDraw.Draw(im)
    cols = [(120, 40, 36), (44, 66, 110), (60, 96, 62), (150, 120, 60), (86, 60, 96), (170, 160, 140), (60, 60, 66), (140, 78, 40)]
    x = 1
    while x < w - 3:
        bw = R.choice((3, 4, 4, 5, 6))
        bh = R.randrange(h - 9, h - 1)
        c = R.choice(cols)
        d.rectangle([x, h - bh, x + bw - 1, h - 1], fill=c)
        d.line([x, h - bh, x, h - 1], fill=sh(c, 1.3))
        d.line([x + bw - 1, h - bh, x + bw - 1, h - 1], fill=sh(c, 0.6))
        d.line([x + 1, h - bh + 4, x + bw - 2, h - bh + 4], fill=(222, 200, 130))
        x += bw
        if R.random() < 0.12:
            x += R.choice((2, 3))
    save(im, name)


def screen(name, w, h, bg, fg, lines=5, bars=False):
    """A lit screen: a dark bezel line, rows of text / bars."""
    im = Image.new("RGB", (w, h), bg)
    d = ImageDraw.Draw(im)
    for i in range(lines):
        y = 3 + i * max(2, (h - 6) // lines)
        x = 3
        while x < w - 4:
            ln = R.randrange(2, 9)
            if R.random() < 0.8:
                d.line([x, y, min(w - 4, x + ln), y], fill=fg)
            x += ln + 2
    if bars:
        for i in range(4):
            bh = R.randrange(3, h // 2)
            d.rectangle([w - 6 - i * 5, h - 3 - bh, w - 4 - i * 5, h - 3], fill=sh(fg, 0.8))
    d.rectangle([0, 0, w - 1, h - 1], outline=sh(bg, 0.5))
    save(im, name)


def keys(name, w=44, h=16, c=(196, 190, 172)):
    im = Image.new("RGB", (w, h), sh(c, 0.7))
    d = ImageDraw.Draw(im)
    for y in range(2, h - 2, 3):
        for x in range(2, w - 3, 3):
            d.rectangle([x, y, x + 1, y + 1], fill=sh(c, R.uniform(0.95, 1.08)))
    save(im, name)


def buttons(name, w, h, bg):
    """A control panel: a small screen, rows of buttons and lamps, two dials."""
    im, d = art(name, w, h, bg)
    frame(d, w, h, bg)
    d.rectangle([4, 4, w // 2, h // 2], fill=(28, 70, 78), outline=sh(bg, 0.5))
    for i in range(3):
        d.line([7, 8 + i * 4, w // 2 - 4, 8 + i * 4], fill=(120, 220, 200))
    cols = [(200, 60, 50), (220, 180, 60), (80, 180, 90), (210, 210, 200)]
    for y in range(6, h - 5, 6):
        for x in range(w // 2 + 5, w - 5, 6):
            d.rectangle([x, y, x + 2, y + 2], fill=R.choice(cols))
    for x in (8, 20):
        d.ellipse([x, h - 14, x + 8, h - 6], fill=sh(bg, 0.5), outline=sh(bg, 1.4))
    save(im, name)


def whiteboard():
    w, h = 200, 110
    im, d = art("ap_whiteboard", w, h, (232, 234, 230))
    for _ in range(5):  # tactics: arrows and marks in marker
        x0, y0 = R.randrange(20, w - 60), R.randrange(16, h - 30)
        col = R.choice([(40, 60, 150), (170, 40, 40), (30, 30, 34)])
        x1, y1 = x0 + R.randrange(20, 50), y0 + R.randrange(-12, 14)
        d.line([x0, y0, x1, y1], fill=col)
        d.line([x1, y1, x1 - 4, y1 - 3], fill=col)
        d.line([x1, y1, x1 - 4, y1 + 3], fill=col)
        d.ellipse([x0 - 4, y0 - 4, x0 + 4, y0 + 4], outline=col)
    for i in range(4):
        d.line([12, 78 + i * 6, 12 + R.randrange(40, 90), 78 + i * 6], fill=(30, 30, 34))
    d.rectangle([0, 0, w - 1, h - 1], outline=(150, 154, 160))
    d.rectangle([1, 1, w - 2, h - 2], outline=(196, 200, 204))
    save(im, "ap_whiteboard")


def table_tops():
    # the pool table's cloth: green baize, six pockets, the head string; 2.4 x 1.2 m at 64 px/m
    w, h = 154, 77
    im, d = art("ap_pool_top", w, h, (30, 104, 72))
    for x, y in ((3, 3), (w // 2, 2), (w - 4, 3), (3, h - 4), (w // 2, h - 3), (w - 4, h - 4)):
        d.ellipse([x - 3, y - 3, x + 3, y + 3], fill=(14, 14, 16))
    d.line([w // 4, 6, w // 4, h - 7], fill=(40, 122, 86))
    save(im, "ap_pool_top")
    # the ping-pong table's top: dark green, white edge and centre lines; 2.2 x 1.4 m
    w, h = 140, 90
    im, d = art("ap_pingpong_top", w, h, (28, 78, 62))
    d.rectangle([0, 0, w - 1, h - 1], outline=(232, 232, 226))
    d.line([0, h // 2, w - 1, h // 2], fill=(232, 232, 226))
    save(im, "ap_pingpong_top")


def leaves():
    """A plant's leaves (alpha card), 56 x 64: broad leaves fanning up from a stem."""
    w, h = 56, 64
    im = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    for a, ln, col in ((-70, 30, (44, 120, 60)), (-40, 40, (60, 150, 70)), (-15, 46, (50, 136, 64)), (12, 46, (66, 158, 76)),
                       (38, 40, (48, 128, 62)), (68, 30, (58, 142, 68)), (-55, 22, (70, 160, 80)), (52, 24, (40, 112, 56))):
        t = math.radians(a)
        x1, y1 = w / 2 + math.sin(t) * ln, h - 2 - math.cos(t) * ln
        mx, my = (w / 2 + x1) / 2, (h - 2 + y1) / 2
        nx, ny = math.cos(t) * ln * 0.2, math.sin(t) * ln * 0.2
        d.polygon([(w / 2, h - 2), (mx + nx, my + ny), (x1, y1), (mx - nx, my - ny)], fill=col + (255,))
        d.line([w / 2, h - 2, x1, y1], fill=sh(col, 0.7) + (255,))
    save(im, "ap_leaves")


def cloth_flag(name, field, emblem):
    """A standing flag's cloth, 64 x 96 px (0.6 x 0.9 m): the field, a gold fringe at the foot, a disc / bars."""
    w, h = 64, 96
    im = Image.new("RGBA", (w, h))
    px = im.load()
    for y in range(h):
        for x in range(w):
            px[x, y] = sh(field, 1.0 + (0.05 if (x + y) % 2 == 0 else -0.04) - 0.08 * ((x // 16) % 2)) + (255,)
    d = ImageDraw.Draw(im)
    d.rectangle([0, h - 4, w - 1, h - 1], fill=(206, 164, 74, 255))
    if emblem == "disc":
        d.ellipse([14, 26, 50, 62], fill=(176, 32, 38, 255))
    else:  # (the unit's crest in gold over three bars: GPT's look-over 2026-11-30, "restore a simple gold unit emblem")
        crest = Image.open(os.path.join(ROOT, "assets", "iso", "decor", "crest.png")).convert("RGBA")
        cp = crest.load()
        for y in range(crest.height):
            for x in range(crest.width):
                r, g, b, a = cp[x, y]
                cp[x, y] = sh((220, 180, 86), 0.55 + 0.75 * (r + g + b) / 765.0) + (255,) if a > 128 else (0, 0, 0, 0)
        im.alpha_composite(crest, ((w - crest.width) // 2, 12))
        d = ImageDraw.Draw(im)
        for i in range(3):
            d.rectangle([18, 60 + i * 8, 46, 63 + i * 8], fill=(220, 180, 86, 255))
    save(im, name)


def misc():
    # a tyre's side (fit, 32 px): black, a grey hub
    im = Image.new("RGBA", (32, 32), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.ellipse([0, 0, 31, 31], fill=(26, 26, 28, 255))
    d.ellipse([9, 9, 22, 22], fill=(150, 150, 146, 255))
    d.ellipse([13, 13, 18, 18], fill=(60, 60, 62, 255))
    save(im, "ap_wheel")
    # a valve's hand wheel (alpha card): a red ring, four spokes
    im = Image.new("RGBA", (24, 24), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.ellipse([1, 1, 22, 22], outline=(176, 36, 32, 255), width=3)
    d.line([3, 12, 20, 12], fill=(150, 30, 28, 255), width=2)
    d.line([12, 3, 12, 20], fill=(150, 30, 28, 255), width=2)
    d.rectangle([10, 10, 13, 13], fill=(60, 60, 64, 255))
    save(im, "ap_valve")
    # gauges: two dials on a dark plate (fit)
    im, d = art("ap_gauges", 32, 16, (40, 44, 50))
    for x in (2, 18):
        d.ellipse([x, 2, x + 11, 13], fill=(226, 224, 210), outline=(20, 20, 22))
        d.line([x + 5, 8, x + 9, 4], fill=(170, 30, 30))
    save(im, "ap_gauges")
    # a ladder's rungs (alpha card, tiles up: 16 px = one rung every 0.28 m at 56 px/m... fitted per metre)
    im = Image.new("RGBA", (40, 112), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.rectangle([0, 0, 3, 111], fill=(196, 150, 40, 255))
    d.rectangle([36, 0, 39, 111], fill=(196, 150, 40, 255))
    for y in range(8, 112, 28):
        d.rectangle([4, y, 35, y + 3], fill=(170, 128, 34, 255))
    save(im, "ap_ladder")
    # a CRT's picture and an arcade's: fitted screens
    screen("ap_crt_green", 40, 30, (10, 34, 26), (90, 230, 140), 6)
    screen("ap_crt_amber", 40, 30, (38, 24, 8), (240, 176, 60), 6)
    screen("ap_screen_teal", 56, 36, (14, 52, 60), (130, 226, 214), 6, bars=True)
    screen("ap_screen_blue", 64, 30, (24, 52, 110), (150, 190, 240), 5, bars=True)
    im = Image.new("RGB", (40, 32), (12, 10, 30))
    d = ImageDraw.Draw(im)
    for _ in range(26):
        d.point((R.randrange(40), R.randrange(32)), fill=(230, 230, 240))
    d.polygon([(18, 24), (22, 24), (20, 19)], fill=(90, 220, 120))
    for x in (8, 16, 24, 32):
        d.rectangle([x - 2, 6, x + 1, 8], fill=(230, 80, 80))
    save(im, "ap_arcade_screen")
    # the arcade's side art: stripes on its green
    im, d = art("ap_arcade_side", 64, 128, (40, 110, 80))
    for i, c in enumerate([(210, 60, 50), (230, 190, 60)]):
        d.polygon([(0, 30 + i * 14), (63, 70 + i * 14), (63, 80 + i * 14), (0, 40 + i * 14)], fill=c)
    save(im, "ap_arcade_side")
    # a TV's picture (static-ish blue news frame)
    im = Image.new("RGB", (48, 36), (30, 40, 70))
    d = ImageDraw.Draw(im)
    d.rectangle([0, 26, 47, 35], fill=(150, 30, 30))
    d.rectangle([4, 6, 20, 22], fill=(190, 170, 140))
    d.line([24, 10, 42, 10], fill=(220, 220, 230))
    d.line([24, 15, 38, 15], fill=(220, 220, 230))
    save(im, "ap_tv_screen")
    # papers on a desk (alpha card laid flat)
    im = Image.new("RGBA", (40, 28), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.rectangle([2, 4, 20, 26], fill=(236, 232, 218, 255), outline=(170, 166, 150, 255))
    d.rectangle([18, 1, 37, 22], fill=(244, 240, 228, 255), outline=(170, 166, 150, 255))
    for y in range(5, 20, 3):
        d.line([21, y, 34, y], fill=(120, 120, 126, 255))
    save(im, "ap_papers")
    # the ops board's face: a map with pins and a status table (fit, 2.2 x 1.1 m)
    w, h = 220, 110
    im, d = art("ap_ops_board", w, h, (38, 62, 54))
    d.rectangle([4, 4, 130, h - 5], fill=(46, 84, 70), outline=(20, 30, 28))
    d.polygon([(20, 30), (50, 16), (88, 26), (112, 60), (90, 92), (48, 96), (26, 70)], fill=(96, 130, 84), outline=(30, 50, 40))
    for _ in range(9):
        x, y = R.randrange(26, 108), R.randrange(24, 90)
        d.rectangle([x, y, x + 2, y + 2], fill=R.choice([(220, 60, 50), (230, 200, 70), (240, 240, 240)]))
    d.rectangle([136, 4, w - 5, h - 5], fill=(22, 26, 30), outline=(20, 30, 28))
    for i in range(9):
        y = 12 + i * 10
        d.line([142, y, 142 + R.randrange(30, 60), y], fill=(230, 190, 80))
        d.rectangle([w - 16, y - 2, w - 11, y + 2], fill=R.choice([(80, 190, 100), (210, 70, 60), (90, 90, 96)]))
    save(im, "ap_ops_board")
    # the jukebox's front and the watercooler's bottle are kept from the toon set (crisp enough): not drawn here
    # a tub's water (tiles): teal, light ripples
    im = Image.new("RGB", (32, 32))
    px = im.load()
    for y in range(32):
        for x in range(32):
            k = 1.12 if (x + 2 * y) % 13 == 0 or (2 * x - y) % 17 == 0 else 1.0
            px[x, y] = sh((70, 150, 150), k * R.uniform(0.97, 1.03))
    save(im, "ap_water")
    # a mirror (fit): pale, a diagonal highlight
    im, d = art("ap_mirror", 32, 44, (170, 190, 198))
    d.line([4, 30, 24, 6], fill=(226, 236, 240), width=3)
    d.rectangle([0, 0, 31, 43], outline=(70, 74, 80))
    save(im, "ap_mirror")
    # an extinguisher's label, a sign
    im, d = art("ap_ext_label", 16, 24, (176, 34, 30))
    d.rectangle([3, 6, 12, 14], fill=(236, 232, 220))
    d.line([5, 9, 10, 9], fill=(40, 40, 44))
    d.line([5, 12, 9, 12], fill=(40, 40, 44))
    save(im, "ap_ext_label")


def tiles(name, c=(226, 230, 228), grout=(150, 156, 158), size=64, step=16):
    """Wall tiles (the washroom's shower partitions, 2026-12-01 report "wall dividers in showers are low quality"): a
    tile every `step` px (16 px at 112 px a metre: 14 cm), grout lines between, each tile its own faint tone and a
    light top-left edge."""
    im = Image.new("RGB", (size, size))
    px = im.load()
    tone = {(i, j): R.uniform(0.96, 1.03) for i in range(size // step) for j in range(size // step)}
    for y in range(size):
        for x in range(size):
            tx, ty = x % step, y % step
            if tx == step - 1 or ty == step - 1:
                px[x, y] = sh(grout, R.uniform(0.97, 1.03))
                continue
            k = tone[(x // step, y // step)] * R.uniform(0.985, 1.015)
            if tx == 0 or ty == 0:
                k *= 1.04
            elif tx == step - 2 or ty == step - 2:
                k *= 0.92
            px[x, y] = sh(c, k)
    save(im, name)


if __name__ == "__main__":
    panel("ap_steel", (78, 88, 100))
    panel("ap_steel_dark", (48, 54, 62))
    panel("ap_olive", (88, 96, 66))
    panel("ap_office_grey", (132, 136, 136), seam=64, rivets=False)
    panel("ap_office_green", (98, 116, 100), seam=64, rivets=False)
    panel("ap_navy", (40, 52, 82), seam=64, rivets=False)
    panel("ap_tool_red", (168, 36, 34), seam=64, rivets=False)
    panel("ap_yellow", (214, 160, 36), seam=64, rivets=False, noise=0.05)
    flat("ap_rubber", (30, 30, 32))
    flat("ap_chrome", (176, 182, 188), rows=0.05)
    flat("ap_pipe", (112, 120, 126), rows=0.04)
    flat("ap_pipe_red", (150, 44, 38), rows=0.04)
    flat("ap_beige", (196, 188, 164))
    flat("ap_white", (228, 228, 222), noise=0.02)
    flat("ap_black", (34, 34, 38))
    flat("ap_glass_dark", (22, 30, 36), noise=0.02)
    flat("ap_leather", (40, 36, 34), noise=0.06)
    flat("ap_fabric_olive", (92, 84, 56), noise=0.07)
    flat("ap_fabric_navy", (44, 58, 104), noise=0.07)
    flat("ap_fabric_blue", (52, 80, 140), noise=0.07)
    flat("ap_fabric_tan", (126, 114, 78), noise=0.07)
    flat("ap_felt", (30, 104, 72), noise=0.05)
    flat("ap_bronze", (118, 86, 48), rows=0.05)
    flat("ap_gold", (196, 156, 72), rows=0.05)
    flat("ap_clay", (120, 72, 50), noise=0.05)
    flat("ap_soil", (50, 38, 28), noise=0.1)
    flat("ap_cardboard", (160, 124, 82), noise=0.04, rows=0.03)
    flat("ap_laminate", (176, 150, 112), noise=0.03, rows=0.03)
    planks("ap_wood", [(74, 48, 31), (68, 43, 28), (80, 52, 33), (71, 46, 30)])
    planks("ap_wood_light", [(150, 110, 68), (142, 102, 62), (158, 116, 72), (146, 106, 66)])
    planks("ap_wood_red", [(120, 58, 38), (112, 52, 34), (126, 62, 40), (116, 56, 36)])
    planks("ap_tub_wood", [(172, 126, 76), (164, 118, 70), (178, 132, 80), (168, 122, 74)], vertical=True)
    planks("ap_crate", [(96, 102, 70), (90, 96, 66), (100, 106, 74), (92, 98, 68)], n=4)
    hazard("ap_hazard")
    grating("ap_deck")
    grating("ap_grille", (40, 42, 46), 32, 3)
    locker("ap_locker", (126, 134, 140))
    locker("ap_locker_navy", (44, 56, 86))
    drawers("ap_drawers_grey", (132, 136, 136), 52, 144, 4, label=True)
    drawers("ap_drawers_green", (98, 116, 100), 44, 72, 3)
    drawers("ap_drawers_red", (168, 36, 34), 150, 84, 5, handle=(214, 214, 210))
    drawers("ap_drawers_wood", (80, 52, 33), 56, 72, 3, handle=(196, 156, 72))
    drawers("ap_drawers_steel", (78, 88, 100), 60, 72, 3)
    books("ap_books")
    books("ap_books_b")
    keys("ap_keys")
    buttons("ap_panel", 64, 40, (58, 64, 74))
    buttons("ap_panel_olive", 64, 40, (88, 96, 66))
    whiteboard()
    table_tops()
    leaves()
    cloth_flag("ap_flag_jp", (236, 234, 226), "disc")
    cloth_flag("ap_flag_red", (128, 22, 30), "bars")
    misc()
    tiles("ap_tile_white")
    print("authored textures written")
