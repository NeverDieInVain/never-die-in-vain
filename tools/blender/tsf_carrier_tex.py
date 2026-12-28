"""TSF carrier textures (2026-10-18): the tiling surface textures, their normal maps and the markings atlas the
carrier's Blender build (tools/blender/tsf_carrier.py) puts on its materials. Plain Python + Pillow (no Blender):

  python tools/blender/tsf_carrier_tex.py          -> assets/naval/tsf_carrier/tex/*.png

The surfaces are GPT-painted tiles (the Developer 2026-10-18: "give the carrier some nicer textures via GPT, no
low quality assets"), kept in assets/naval/tsf_carrier/src/gpt/ (1024 px, seamless; checked by eye: no drift, no
mush): hull plating, flight deck, island wall, dark machinery, hangar wall, hangar floor. Here they are made
exactly seamless at the wrap, composed where a surface needs more (the hull's boot-top, waterline grime and
antifouling under the plating; the hangar wall's hazard band and stencils), and given a normal map from their
own detail. The markings (pads, hazard stripes, numbers) stay drawn here: crisp, legible, 512 px a cell.
Generic JSDF/UN-feel markings (hull number 02, pad numbers), no real logos. The concept sheet:
docs/art/concept/tsf-carrier-concept.png.
"""
import math
import os
import random

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "assets", "naval", "tsf_carrier", "tex")
FONT = "C:/Windows/Fonts/bahnschrift.ttf"
FONT_B = "C:/Windows/Fonts/impact.ttf"
FONT_JP = "C:/Windows/Fonts/YuGothB.ttc"
rng = np.random.default_rng(1802)
random.seed(1802)


def noise(w, h, scale, octaves=4, seed=0):
    """Tileable value noise 0..1 (summed octaves of bilinear-upscaled random grids)."""
    r = np.random.default_rng(seed)
    out = np.zeros((h, w), np.float32)
    amp = 1.0
    tot = 0.0
    for o in range(octaves):
        cells = max(2, int(scale * (2 ** o)))
        g = r.random((cells, cells)).astype(np.float32)
        g = np.vstack([g, g[:1]])
        g = np.hstack([g, g[:, :1]])
        ys = np.linspace(0, cells, h, endpoint=False)
        xs = np.linspace(0, cells, w, endpoint=False)
        y0 = ys.astype(int)
        x0 = xs.astype(int)
        fy = (ys - y0)[:, None]
        fx = (xs - x0)[None, :]
        fy = fy * fy * (3 - 2 * fy)
        fx = fx * fx * (3 - 2 * fx)
        a = g[y0][:, x0]
        b = g[y0][:, x0 + 1]
        c = g[y0 + 1][:, x0]
        d = g[y0 + 1][:, x0 + 1]
        out += amp * ((a * (1 - fx) + b * fx) * (1 - fy) + (c * (1 - fx) + d * fx) * fy)
        tot += amp
        amp *= 0.5
    return out / tot


def save(arr, name):
    img = Image.fromarray(np.clip(arr * 255.0, 0, 255).astype(np.uint8))
    img.save(os.path.join(OUT, name))
    print("wrote", name, img.size)


def colour(h, w, c):
    return np.ones((h, w, 3), np.float32) * np.array(c, np.float32)


def seams(a, every_px, horizontal, dark=0.72, light=1.06, offset=0):
    h, w = a.shape[:2]
    n = h if horizontal else w
    for p in range(offset, n, every_px):
        if horizontal:
            a[p % h] *= dark
            a[(p + 1) % h] *= light
        else:
            a[:, p % w] *= dark
            a[:, (p + 1) % w] *= light


def streaks(a, count, col, top_band=(0.0, 1.0), length=(20, 90), width=(1, 3), alpha=0.55, seed=0):
    """Rust / grime runs: from a point straight down, fading."""
    r = random.Random(seed)
    h, w = a.shape[:2]
    for _ in range(count):
        x = r.randrange(w)
        y0 = int(r.uniform(*top_band) * h)
        ln = r.randint(*length)
        wd = r.randint(*width)
        al = alpha * r.uniform(0.5, 1.0)
        for dy in range(ln):
            y = y0 + dy
            if y >= h:
                break
            k = al * (1.0 - dy / ln) ** 1.4
            for dx in range(wd):
                xx = (x + dx + int(dy * 0.02)) % w
                a[y, xx] = a[y, xx] * (1 - k) + np.array(col) * k


def blotches(a, count, col, rad=(3, 12), alpha=0.4, seed=0):
    r = random.Random(seed)
    h, w = a.shape[:2]
    yy, xx = np.mgrid[0:h, 0:w]
    for _ in range(count):
        cx, cy = r.randrange(w), r.randrange(h)
        rr = r.uniform(*rad)
        dx = np.minimum(np.abs(xx - cx), w - np.abs(xx - cx))
        dy = np.minimum(np.abs(yy - cy), h - np.abs(yy - cy))
        m = np.clip(1.0 - np.sqrt(dx * dx + dy * dy) / rr, 0, 1) ** 1.5 * alpha * r.uniform(0.5, 1)
        a[:] = a * (1 - m[..., None]) + np.array(col) * m[..., None]


GPT = os.path.join(ROOT, "assets", "naval", "tsf_carrier", "src", "gpt")


def load(name):
    return np.asarray(Image.open(os.path.join(GPT, name + ".png")).convert("RGB")).astype(np.float32) / 255.0


def seamless(a, k=24):
    """Close what's left of a tile's wrap seam: the edge rows / columns eased toward each other over k px."""
    a = a.copy()
    for axis in (0, 1):
        b = np.moveaxis(a, axis, 0)
        d = b[0] - b[-1]
        for i in range(k):
            w = 0.5 * (1.0 - i / k) ** 2
            b[i] -= d * w
            b[-1 - i] += d * w
    return a


def normal_map(a, strength=2.5, blur=1.0):
    """A tangent-space normal map from the texture's own detail (its luminance, high-passed, as height): seams,
    bolts and vents read in the light. Wraps (np.roll) so it tiles as the colour does."""
    lum = (a[..., 0] * 0.3 + a[..., 1] * 0.59 + a[..., 2] * 0.11)
    img = Image.fromarray((lum * 255).astype(np.uint8))
    low = np.asarray(img.filter(ImageFilter.GaussianBlur(24))).astype(np.float32) / 255.0
    h = lum - low
    if blur > 0:
        h = np.asarray(Image.fromarray(((h + 0.5).clip(0, 1) * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(blur))).astype(np.float32) / 255.0 - 0.5
    dx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * strength
    dy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * strength
    n = np.stack([-dx, dy, np.ones_like(h)], -1)
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    return n * 0.5 + 0.5


def save_set(a, name, strength=2.5):
    save(a, name + ".png")
    save(normal_map(a, strength), name + "_n.png")


# --- The hull: u along the length (24 m a tile), v from the deck edge (y 30, v 0) to the keel (y -11, v 1). ---
def hull():
    W, H = 1024, 2048
    ypx = lambda y: int((30.0 - y) / 41.0 * H)
    plate = seamless(load("hull-plating"), 32)
    # The plating at ~43 px/m along and ~50 px/m down: one tile is 24 m x 20.5 m; tiled down the side.
    tile = np.asarray(Image.fromarray((plate * 255).astype(np.uint8)).resize((W, 1024), Image.LANCZOS)).astype(np.float32) / 255.0
    a = np.concatenate([tile, tile], 0)[:H].copy()
    wl = ypx(0.0)
    n = noise(W, H, 6, 4, 81)
    yy = np.arange(H)[:, None]
    # Waterline grime: a brown-green stain fading up from the boot-top, streaked.
    streak = noise(W, 64, 40, 2, 82)
    st = np.asarray(Image.fromarray((streak * 255).astype(np.uint8)).resize((W, H))).astype(np.float32) / 255.0
    k = np.clip(1.0 - (wl - yy) / (2.2 / 41.0 * H), 0.0, 1.0) * (yy < wl)
    k = k ** 1.6 * (0.55 + 0.45 * st)
    a = a * (1 - k[..., None] * 0.55) + np.array((0.2, 0.22, 0.16)) * k[..., None] * 0.55
    # The boot-top (black) from 1 m above the water to 0.7 m below, the plating's seams still in it.
    lum = (tile.mean(-1) / tile.mean())[..., None]
    lum = np.concatenate([lum, lum], 0)[:H]
    b0, b1 = ypx(1.0), ypx(-0.7)
    a[b0:b1] = np.array((0.085, 0.085, 0.09)) * lum[b0:b1] * (0.9 + 0.2 * n[b0:b1, :, None])
    # The antifouling (oxide red) below, plating seams and a little growth.
    a[b1:] = np.array((0.36, 0.14, 0.1)) * lum[b1:] * (0.85 + 0.25 * n[b1:, :, None])
    # The deck edge's gutter and the drips from it.
    a[0:6] *= 0.55
    streaks(a, 60, (0.3, 0.22, 0.16), (0.0, 0.05), (30, 160), (1, 3), 0.35, 83)
    save_set(np.clip(a, 0, 1), "hull", 2.0)


# --- The flight deck: GPT's non-skid over plate (tyre marks, scorch, tie-downs), 24 m a tile. ---
def deck():
    save_set(seamless(load("flight-deck")), "deck", 3.0)


# --- Painted haze grey (the island, the superstructure, the deck kit): GPT's island bulkhead, 12 m a tile. ---
def grey():
    # (borderless since 2026-11-15, the Developer: "TSF carrier needs better textures on the command section of the upper deck,
    # something not a repeat bordered one, borderless": continuous painted steel, no panel grid, vents or boxes; was "island-wall")
    save_set(seamless(load("island-wall-borderless")), "grey", 2.0)


# --- Dark machinery (platforms' sides, tractors, the cranes, the hangar's steel): 6 m a tile. ---
def dark():
    save_set(seamless(load("dark-machinery"), 40), "dark", 2.5)
    # (the elevators' rams: GPT's machined steel off THE SEAWALL's rails, no panels or borders, its grain round the ram; the Developer 2026-11-09)
    save_set(seamless(load("piston-steel"), 40), "piston", 1.5)
    # (the hangar's berths, their own GPT surfaces; the Developer 2026-11-09: "newer textures for new things, dont reuse textures")
    save_set(seamless(load("berth-column"), 40), "berth_column", 2.0)
    save_set(seamless(load("catwalk-deck"), 8), "catwalk", 3.0)
    save_set(seamless(load("clamp-yellow"), 40), "clamp", 1.5)
    save_set(seamless(load("berth-plate"), 40), "berth_plate", 2.5)
    save_set(load("service-cabinet"), "cabinet", 2.5)
    save_set(seamless(load("ammo-crate"), 24), "crate", 2.5)


# --- The hangar's walls: GPT's bulkhead (u 24 m a tile), v from the ceiling (y 30, v 0) to the floor (y 6, v 1),
# the hazard band along the floor and the bay stencils added. ---
def hangar_wall():
    a = seamless(load("hangar-wall"), 32)
    W = H = 1024
    band = int(1.4 / 24.0 * H)
    y0 = H - band
    yy, xx = np.mgrid[y0:H, 0:W]
    stripe = ((xx + yy) // 28) % 2 == 0
    a[y0:H] = np.where(stripe[..., None], np.array((0.78, 0.62, 0.1)), np.array((0.07, 0.07, 0.07))) * (0.85 + 0.2 * noise(W, band, 20, 3, 91)[..., None])
    a[y0 - 8:y0] *= 0.45
    img = Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8))
    d = ImageDraw.Draw(img)
    f = ImageFont.truetype(FONT, 46)
    for i, t in enumerate(["HANGAR 1", "TSF BAY", "NO FLAME"]):
        d.text((40 + i * 330, int(H * 0.86)), t, fill=(214, 196, 58), font=f)
    a = np.asarray(img).astype(np.float32) / 255.0
    save_set(a, "hangar_wall", 2.0)


# --- The hangar floor: GPT's steel plate, 16 m a tile. ---
def hangar_floor():
    save_set(seamless(load("hangar-floor")), "hangar_floor", 2.5)


# --- The lamps' palette (8 x 8 cells of 4 px): albedo = emission for the lit ones. ---
PALETTE = {
    0: (1.0, 0.92, 0.75),  # warm white floodlight
    1: (1.0, 0.62, 0.12),  # amber beacon
    2: (1.0, 0.12, 0.08),  # red aviation / warning
    3: (0.2, 1.0, 0.35),  # green
    4: (1.0, 0.7, 0.38),  # window, lit
    5: (0.05, 0.07, 0.1),  # window, dark glass
    6: (1.0, 0.68, 0.3),  # sodium
    7: (0.82, 0.92, 1.0),  # fluorescent
    8: (0.4, 0.75, 1.0),  # blue deck-edge light
}


def palette():
    a = np.zeros((32, 32, 3), np.float32)
    for k, c in PALETTE.items():
        cx, cy = (k % 8) * 4, (k // 8) * 4
        a[cy:cy + 4, cx:cx + 4] = c
    save(a, "lights.png")


# --- The markings atlas: 8 x 4 cells of CELL px (RGBA; alpha cut out). ---
CELL = 512  # (px a cell: 16 m pads at 32 px/m)
YEL = (232, 190, 40, 255)
WHT = (236, 236, 228, 255)
BLK = (20, 20, 20, 255)
RED = (190, 40, 30, 255)


def worn(img, seed):
    """Wear the paint: knock holes in the alpha and fade it a little (scuffed by feet and tyres)."""
    a = np.asarray(img).astype(np.float32)
    n = noise(img.width, img.height, 10, 4, seed)
    n2 = noise(img.width, img.height, 40, 2, seed + 1)
    al = a[..., 3] / 255.0
    al *= np.clip((n * 0.7 + n2 * 0.5 - 0.22) * 2.8, 0, 1)
    a[..., :3] *= (0.82 + 0.2 * n)[..., None]
    a[..., 3] = np.where(al > 0.45, 255, 0)
    return Image.fromarray(a.astype(np.uint8))


S = CELL // 256  # (the cells were laid out at 256 px: every size below is in those units, times S)


def pad_cell(num):
    c = Image.new("RGBA", (CELL, CELL), (0, 0, 0, 0))
    d = ImageDraw.Draw(c)
    m = 6 * S
    d.ellipse((m, m, CELL - m, CELL - m), outline=YEL, width=16 * S)
    d.ellipse((m + 26 * S, m + 26 * S, CELL - m - 26 * S, CELL - m - 26 * S), outline=WHT, width=6 * S)
    cx = CELL // 2
    for k in range(4):  # the alignment ticks
        ang = k * math.pi / 2
        x0, y0 = cx + math.cos(ang) * 70 * S, cx + math.sin(ang) * 70 * S
        x1, y1 = cx + math.cos(ang) * 92 * S, cx + math.sin(ang) * 92 * S
        d.line((x0, y0, x1, y1), fill=YEL, width=8 * S)
    f = ImageFont.truetype(FONT_B, 92 * S)
    t = "%02d" % num
    bb = d.textbbox((0, 0), t, font=f)
    d.text((cx - (bb[2] - bb[0]) / 2 - bb[0], cx - (bb[3] - bb[1]) / 2 - bb[1]), t, fill=WHT, font=f)
    return worn(c, 100 + num)


def elevator_cell(num):
    """The elevator platform's number, stencilled big (the platform's top is the deck plate itself)."""
    c = Image.new("RGBA", (CELL, CELL), (0, 0, 0, 0))
    d = ImageDraw.Draw(c)
    f = ImageFont.truetype(FONT_B, 150 * S)
    d.text((CELL / 2, CELL / 2), "E%d" % num, fill=WHT, font=f, anchor="mm")
    return worn(c, 200 + num)


def strip_hazard():
    c = Image.new("RGBA", (CELL, CELL), (0, 0, 0, 0))
    d = ImageDraw.Draw(c)
    d.rectangle((0, 64 * S, CELL, CELL - 64 * S), fill=BLK)
    for i in range(-CELL, CELL * 2, 64 * S):
        d.polygon([(i, 64 * S), (i + 32 * S, 64 * S), (i + 160 * S, CELL - 64 * S), (i + 128 * S, CELL - 64 * S)], fill=YEL)
    return worn(c, 301)


def strip_line(col, dashed=False):
    c = Image.new("RGBA", (CELL, CELL), (0, 0, 0, 0))
    d = ImageDraw.Draw(c)
    if dashed:
        d.rectangle((0, 108 * S, CELL * 0.6, CELL - 108 * S), fill=col)
    else:
        d.rectangle((0, 100 * S, CELL, CELL - 100 * S), fill=col)
    return worn(c, 310 + int(dashed))


def text_cell(t, size, col, seed, font=FONT_B, outline=None):
    c = Image.new("RGBA", (CELL, CELL), (0, 0, 0, 0))
    d = ImageDraw.Draw(c)
    f = ImageFont.truetype(font, size * S)
    d.text((CELL / 2, CELL / 2), t, fill=col, font=f, anchor="mm", stroke_width=4 * S if outline else 0, stroke_fill=outline)
    return worn(c, seed) if seed else c


def deflector_cell():
    """The deflector's working face: GPT's dark plate, cooling slats, chevrons toward the pad, a yellow lip."""
    base = Image.open(os.path.join(GPT, "dark-machinery.png")).convert("RGB").resize((CELL, CELL), Image.LANCZOS)
    c = base.convert("RGBA")
    d = ImageDraw.Draw(c)
    for k in range(0, CELL, 40 * S):
        d.rectangle((0, k, CELL, k + 4 * S), fill=(30, 30, 32, 255))  # the cooling slats
    for i in range(4):  # chevrons
        x = (30 + i * 60) * S
        y = 200 * S
        d.polygon([(x, y), (x + 24 * S, y - 30 * S), (x + 48 * S, y), (x + 36 * S, y), (x + 24 * S, y - 15 * S), (x + 12 * S, y)], fill=YEL)
    d.rectangle((0, CELL - 16 * S, CELL, CELL), fill=YEL)
    return c


def kanji_cell(t, size, col, seed):
    """A berth number: big Japanese stencil, worn."""
    c = Image.new("RGBA", (CELL, CELL), (0, 0, 0, 0))
    d = ImageDraw.Draw(c)
    f = ImageFont.truetype(FONT_JP, size * S)
    d.text((CELL / 2, CELL / 2), t, fill=col, font=f, anchor="mm")
    return worn(c, seed)


def banner_cell(t, bg, fg):
    """A hanging safety banner: its characters down the middle quarter of the cell (the mesh takes u 0.375..0.625)."""
    c = Image.new("RGBA", (CELL, CELL), (0, 0, 0, 0))
    d = ImageDraw.Draw(c)
    x0, x1 = int(CELL * 0.375), int(CELL * 0.625)
    d.rectangle((x0, 0, x1, CELL), fill=bg)
    d.rectangle((x0 + 5, 5, x1 - 5, CELL - 6), outline=fg, width=3)
    f = ImageFont.truetype(FONT_JP, int(CELL * 0.2))
    for i, ch in enumerate(t):
        d.text((CELL / 2, CELL * (i + 0.5) / len(t)), ch, fill=fg, font=f, anchor="mm")
    return c


def marks():
    atlas = Image.new("RGBA", (CELL * 8, CELL * 4), (0, 0, 0, 0))
    cells = {}
    for i in range(10):
        cells[i] = pad_cell(i + 1)  # 0..9: launch pads 01..10
    for i in range(5):
        cells[10 + i] = elevator_cell(i + 1)  # 10..14: elevator platform tops E1..E5
    cells[15] = strip_hazard()
    cells[16] = strip_line(YEL)
    cells[17] = strip_line(WHT, True)
    cells[18] = text_cell("02", 210, WHT, 0, FONT_B, (40, 40, 40, 255))  # the hull number
    cells[19] = text_cell("TSF", 120, WHT, 319)
    cells[20] = text_cell("BLAST", 74, YEL, 320)
    cells[21] = deflector_cell()
    cells[22] = text_cell("02", 200, WHT, 322)  # the deck number (on the bow)
    cells[23] = text_cell("CAUTION", 52, RED, 323)
    for i, t in enumerate(("\u4e00\u756a", "\u4e8c\u756a", "\u4e09\u756a", "\u56db\u756a", "\u4e94\u756a")):
        cells[24 + i] = kanji_cell(t, 100, WHT, 330 + i)  # 24..28: the berths' row numbers
    cells[29] = banner_cell("\u5b89\u5168\u7b2c\u4e00", (226, 222, 206, 255), (30, 96, 56, 255))  # safety first
    cells[30] = banner_cell("\u706b\u6c17\u53b3\u7981", (168, 36, 28, 255), (236, 232, 220, 255))  # no open flame
    for k, img in cells.items():
        atlas.paste(img, ((k % 8) * CELL, (k // 8) * CELL))
    atlas.save(os.path.join(OUT, "marks.png"))
    print("wrote marks.png", atlas.size)


# --- The ocean's ripples (shaders/carrier_ocean.gdshader): three tileable noises, one per channel. ---
def ripple():
    W = H = 256
    a = np.stack([noise(W, H, 8, 4, 71), noise(W, H, 16, 3, 72), noise(W, H, 5, 4, 73)], -1)
    a = (a - a.min()) / (a.max() - a.min())
    save(a, "ripple.png")


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    hull()
    deck()
    grey()
    dark()
    hangar_wall()
    hangar_floor()
    palette()
    marks()
    ripple()
