"""Bakes the buildings' detail textures (shaders/building.gdshader).

  python tools/bake_building_detail.py

Writes (small, original, PS2-era):
  assets/buildings/facade.png  512x256 RGBA, 8 x 4 tiles of 64x64. Each tile is ONE opening or
      fitting, drawn for the size it's laid at on a wall (the shader places them in metres, see
      TILES below and shaders/building.gdshader's tile table: the two must agree). Alpha: where the
      tile covers the wall (1 in a window or door's frame, 0 round an air-conditioner's box).
  assets/buildings/signs.png   256x512 RGBA, 16 sign boards of 256x32 (about 6 x 0.75 m on a
      shop front): shop and warehouse names of a late-1990s country town, generic (no brands).
The walls' and roofs' own materials (boards, plaster, concrete, corrugated sheet, kawara tiles),
grime and streaks are worked out in the shader from the face's size in metres and the shared
noise texture (assets/tsf/armour_noise.png). Needs Pillow and numpy (and a Japanese system font for
the signs: Yu Gothic or MS Gothic, Windows).
"""
import os
import random

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
OUT = os.path.join(ROOT, "assets", "buildings")
SS = 4  # supersampling
T = 64  # tile size (px)
R = random.Random(1997)

# index: (name, width m, height m). Keep in step with TILE_SIZE in shaders/building.gdshader.
TILES = [
    ("sash", 1.6, 1.1), ("koshi", 1.6, 1.1), ("small", 0.7, 0.6), ("kura_win", 0.9, 0.9),
    ("flat_win", 1.8, 1.2), ("balc_door", 1.8, 2.0), ("school_win", 2.6, 1.7), ("strip", 3.0, 0.8),
    ("genkan", 1.8, 2.0), ("steel_door", 0.9, 2.0), ("shutter", 4.0, 4.0), ("shop_glass", 3.2, 2.4),
    ("shop_shut", 3.2, 2.4), ("barn_door", 3.0, 3.0), ("hall_door", 2.4, 2.2), ("prefab_win", 1.2, 0.9),
    ("ac", 0.8, 0.6), ("louver", 0.6, 0.6), ("rail", 1.8, 1.0), ("rail_laundry", 1.8, 1.0),
    ("notice", 1.2, 0.9), ("garage", 2.6, 2.2), ("barred_win", 1.2, 1.0), ("wood_door", 0.9, 1.9),
    ("sash_b", 1.6, 1.1), ("flat_win_b", 1.8, 1.2), ("shop_glass_b", 3.2, 2.4), ("shop_closed", 3.2, 2.4),
    ("kura_door", 1.6, 2.2), ("vending", 1.0, 1.8), ("noren", 1.8, 2.0), ("blank", 1.0, 1.0),
]

ALU = (178, 180, 176)
ALU_D = (120, 122, 120)
GLASS = (54, 66, 76)
GLASS_HI = (112, 128, 140)
FROST = (150, 158, 160)
DARK = (22, 22, 24)
WOOD_D = (64, 44, 30)
WOOD = (104, 76, 52)
STEEL_G = (96, 108, 100)
CURTAINS = [(196, 178, 140), (170, 186, 196), (198, 160, 150), (210, 204, 176), (150, 170, 140)]


class Tile:
    """Draw in metres on one tile (origin top-left, y down), supersampled."""

    def __init__(self, w: float, h: float):
        self.w, self.h = w, h
        self.im = Image.new("RGBA", (T * SS, T * SS), (0, 0, 0, 0))
        self.d = ImageDraw.Draw(self.im)

    def px(self, x, y):
        return (x / self.w * T * SS, y / self.h * T * SS)

    def rect(self, x0, y0, x1, y1, col, a=255):
        p0, p1 = self.px(x0, y0), self.px(x1, y1)
        self.d.rectangle([p0[0], p0[1], p1[0] - 1, p1[1] - 1], fill=tuple(col) + (a,))

    def line(self, x0, y0, x1, y1, col, wm=0.03):
        p0, p1 = self.px(x0, y0), self.px(x1, y1)
        self.d.line([p0, p1], fill=tuple(col) + (255,), width=max(1, int(wm / self.w * T * SS)))

    def ellipse(self, x0, y0, x1, y1, col):
        p0, p1 = self.px(x0, y0), self.px(x1, y1)
        self.d.ellipse([p0[0], p0[1], p1[0], p1[1]], fill=tuple(col) + (255,))

    def glass(self, x0, y0, x1, y1, base=GLASS, hi=GLASS_HI):
        # Sky reflection: lighter at the top, a diagonal glint.
        n = 12
        for i in range(n):
            t = i / (n - 1)
            c = tuple(int(hi[k] * (1 - t) + base[k] * t) for k in range(3))
            self.rect(x0, y0 + (y1 - y0) * i / n, x1, y0 + (y1 - y0) * (i + 1) / n + 0.01, c)
        gx = x0 + (x1 - x0) * 0.25
        pts = [self.px(gx, y0), self.px(gx + (x1 - x0) * 0.18, y0), self.px(gx - (x1 - x0) * 0.1, y1), self.px(gx - (x1 - x0) * 0.28, y1)]
        self.over(lambda d: d.polygon(pts, fill=(255, 255, 255, 22)))

    def over(self, draw_fn):
        """Draw translucently over what's there (ImageDraw alone replaces the alpha)."""
        layer = Image.new("RGBA", self.im.size, (0, 0, 0, 0))
        draw_fn(ImageDraw.Draw(layer))
        self.im = Image.alpha_composite(self.im, layer)
        self.d = ImageDraw.Draw(self.im)

    def veil(self, x0, y0, x1, y1, col, a):
        p0, p1 = self.px(x0, y0), self.px(x1, y1)
        self.over(lambda d: d.rectangle([p0[0], p0[1], p1[0] - 1, p1[1] - 1], fill=tuple(col) + (a,)))

    def frame(self, x0, y0, x1, y1, col, t):
        self.rect(x0, y0, x1, y0 + t, col)
        self.rect(x0, y1 - t, x1, y1, col)
        self.rect(x0, y0, x0 + t, y1, col)
        self.rect(x1 - t, y0, x1, y1, col)

    def done(self) -> Image.Image:
        return self.im.resize((T, T), Image.LANCZOS)


def curtain(t: Tile, x0, y0, x1, y1, col):
    t.rect(x0, y0, x1, y1, col)
    k = max(2, int((x1 - x0) / 0.1))
    for i in range(k):
        x = x0 + (x1 - x0) * (i + 0.5) / k
        t.line(x, y0, x, y1, tuple(int(c * 0.82) for c in col), 0.025)


def sash(t: Tile, curt=True, blind=False):
    w, h = t.w, t.h
    t.rect(0, 0, w, h, ALU)
    t.glass(0.06, 0.06, w / 2, h - 0.06)
    t.glass(w / 2, 0.06, w - 0.06, h - 0.06)
    t.rect(0.06, h * 0.55, w - 0.06, h - 0.06, FROST)  # frosted lower panes
    if curt:
        c = R.choice(CURTAINS)
        curtain(t, w * 0.55, 0.08, w * (0.75 + 0.2 * R.random()), h * 0.55, c)
    if blind:
        for i in range(10):
            y = 0.08 + i * (h * 0.5) / 10
            t.rect(0.07, y, w - 0.07, y + 0.03, (200, 200, 192))
    t.rect(w / 2 - 0.03, 0.04, w / 2 + 0.03, h - 0.04, ALU_D)
    t.frame(0, 0, w, h, ALU_D, 0.05)
    t.rect(-0.1, h - 0.05, w + 0.1, h, (90, 90, 88))  # sill shadow


def tile_img(name, w, h) -> Image.Image:
    t = Tile(w, h)
    if name in ("sash", "sash_b"):
        sash(t, curt=name == "sash", blind=name == "sash_b")
    elif name == "koshi":
        t.rect(0, 0, w, h, WOOD_D)
        t.rect(0.06, 0.06, w - 0.06, h - 0.06, (70, 70, 66))
        x = 0.08
        while x < w - 0.06:
            t.rect(x, 0.06, x + 0.035, h - 0.06, WOOD)
            x += 0.085
        t.rect(0.06, h * 0.33, w - 0.06, h * 0.33 + 0.04, WOOD)
        t.frame(0, 0, w, h, WOOD_D, 0.06)
    elif name == "small":
        t.rect(0, 0, w, h, ALU)
        t.rect(0.05, 0.05, w - 0.05, h - 0.05, FROST)
        for i in range(4):
            x = 0.05 + (w - 0.1) * (i + 0.5) / 4
            t.rect(x - 0.015, 0.03, x + 0.015, h - 0.03, (70, 70, 70))
        t.frame(0, 0, w, h, ALU_D, 0.04)
    elif name == "kura_win":
        t.rect(0, 0, w, h, (226, 224, 216))
        t.rect(0.12, 0.12, w - 0.12, h - 0.12, (34, 34, 36))
        t.rect(w / 2 - 0.015, 0.12, w / 2 + 0.015, h - 0.12, (60, 60, 60))
        t.frame(0.05, 0.05, w - 0.05, h - 0.05, (180, 178, 170), 0.04)
        for i in range(3):
            x = 0.2 + i * 0.25
            t.rect(x, 0.12, x + 0.03, h - 0.12, (70, 70, 72))  # iron bars
    elif name in ("flat_win", "flat_win_b"):
        sash(t, curt=name == "flat_win", blind=name == "flat_win_b")
    elif name == "balc_door":
        t.rect(0, 0, w, h, ALU)
        t.glass(0.06, 0.06, w / 2, h - 0.06)
        t.glass(w / 2, 0.06, w - 0.06, h - 0.06)
        c = R.choice(CURTAINS)
        curtain(t, 0.08, 0.08, w * 0.3, h - 0.1, c)
        curtain(t, w * 0.8, 0.08, w - 0.08, h - 0.1, c)
        t.rect(w / 2 - 0.03, 0.04, w / 2 + 0.03, h - 0.04, ALU_D)
        t.frame(0, 0, w, h, ALU_D, 0.05)
    elif name == "school_win":
        t.rect(0, 0, w, h, (150, 156, 150))
        t.glass(0.05, 0.05, w - 0.05, h - 0.05)
        for i in range(1, 4):
            x = w * i / 4
            t.rect(x - 0.03, 0, x + 0.03, h, (130, 136, 130))
        t.rect(0, h * 0.28, w, h * 0.28 + 0.05, (130, 136, 130))
        t.rect(0.06, h * 0.3, w * 0.25, h - 0.06, (206, 200, 178))  # a curtain drawn
        t.frame(0, 0, w, h, (110, 114, 110), 0.05)
    elif name == "strip":
        t.rect(0, 0, w, h, (120, 124, 122))
        for i in range(4):
            x0 = 0.05 + i * (w - 0.1) / 4
            t.rect(x0 + 0.03, 0.06, x0 + (w - 0.1) / 4 - 0.03, h - 0.06, (126, 140, 138))
            for k in range(6):  # wire mesh
                xx = x0 + 0.06 + k * 0.11
                t.line(xx, 0.06, xx, h - 0.06, (104, 116, 114), 0.012)
        t.frame(0, 0, w, h, (84, 86, 86), 0.05)
    elif name == "genkan":
        t.rect(0, 0, w, h, WOOD_D)
        for half in (0, 1):
            x0 = 0.06 + half * (w / 2 - 0.03)
            x1 = x0 + w / 2 - 0.09
            t.rect(x0, 0.06, x1, h * 0.62, (172, 176, 170))  # frosted
            for k in range(1, 4):
                yy = 0.06 + (h * 0.56) * k / 4
                t.rect(x0, yy, x1, yy + 0.025, WOOD)
            t.rect(x0 + (x1 - x0) / 2 - 0.012, 0.06, x0 + (x1 - x0) / 2 + 0.012, h * 0.62, WOOD)
            t.rect(x0, h * 0.62, x1, h - 0.06, WOOD)
        t.frame(0, 0, w, h, (48, 34, 24), 0.06)
    elif name == "steel_door":
        t.rect(0, 0, w, h, STEEL_G)
        t.rect(0.2, 0.25, w - 0.2, 0.55, GLASS)
        t.rect(w - 0.22, h * 0.5, w - 0.12, h * 0.5 + 0.05, (200, 200, 190))
        t.frame(0, 0, w, h, (60, 66, 62), 0.05)
    elif name == "shutter":
        t.rect(0, 0, w, h, (138, 152, 156))
        y = 0.45
        while y < h:
            t.rect(0.1, y, w - 0.1, y + 0.035, (96, 108, 114))
            y += 0.1
        t.rect(0, 0, w, 0.45, (140, 142, 138))  # the shutter box
        t.rect(0, 0.42, w, 0.47, (96, 98, 96))
        t.rect(0, 0, 0.12, h, (110, 112, 110))
        t.rect(w - 0.12, 0, w, h, (110, 112, 110))
        t.rect(0.12, h - 0.4, w - 0.12, h, (130, 120, 104))  # dirt at the foot
        t.rect(w * 0.45, h - 0.2, w * 0.55, h - 0.12, (70, 70, 70))  # handle
    elif name in ("shop_glass", "shop_glass_b"):
        t.rect(0, 0, w, h, (60, 56, 50))
        rng = random.Random(7 if name == "shop_glass" else 11)
        for row in range(3):  # shelves of goods
            y0 = 0.5 + row * 0.55
            for k in range(14):
                x = 0.1 + k * 0.22
                c = rng.choice([(196, 60, 50), (230, 200, 70), (70, 120, 180), (240, 240, 230), (90, 160, 90), (200, 120, 60)])
                t.rect(x, y0 + rng.random() * 0.12, x + 0.18, y0 + 0.4, c)
            t.rect(0.05, y0 + 0.4, w - 0.05, y0 + 0.44, (150, 150, 146))
        t.veil(0.05, 0.05, w - 0.05, h * 0.4, (150, 166, 176), 110)  # the glass: sky in its top
        t.veil(0.05, h * 0.4, w - 0.05, h - 0.05, (60, 70, 80), 70)
        for x in (w / 3, 2 * w / 3):
            t.rect(x - 0.03, 0, x + 0.03, h, ALU)
        t.rect(0, h * 0.82, w, h * 0.82 + 0.04, ALU)
        t.frame(0, 0, w, h, ALU_D, 0.05)
    elif name == "shop_shut":
        t.rect(0, 0, w, h, (70, 66, 60))
        t.glass(0.05, h * 0.55, w - 0.05, h - 0.05, (44, 50, 56), (120, 134, 144))
        y = 0.0
        while y < h * 0.55:
            t.rect(0.02, y, w - 0.02, y + 0.07, (176, 178, 172))
            t.rect(0.02, y + 0.07, w - 0.02, y + 0.09, (130, 132, 128))
            y += 0.09
        t.frame(0, 0, w, h, ALU_D, 0.05)
    elif name == "shop_closed":
        t.rect(0, 0, w, h, (172, 174, 168))
        y = 0.0
        while y < h:
            t.rect(0.02, y + 0.07, w - 0.02, y + 0.09, (132, 134, 130))
            y += 0.09
        t.rect(0.4, 0.9, 1.4, 1.5, (210, 206, 190))  # a notice taped on
        for k in range(4):
            t.line(0.5, 1.0 + k * 0.1, 1.3, 1.0 + k * 0.1, (90, 90, 90), 0.02)
        t.frame(0, 0, w, h, ALU_D, 0.05)
    elif name == "barn_door":
        t.rect(0, 0, w, h, (92, 66, 46))
        x = 0.0
        while x < w:
            t.rect(x, 0, x + 0.02, h, (62, 44, 30))
            x += 0.18
        for x0 in (0.0, w / 2):
            t.frame(x0 + 0.05, 0.05, x0 + w / 2 - 0.05, h - 0.05, (70, 50, 34), 0.12)
            t.line(x0 + 0.1, h - 0.1, x0 + w / 2 - 0.1, 0.1, (70, 50, 34), 0.12)
        t.rect(w / 2 - 0.02, 0, w / 2 + 0.02, h, (40, 28, 20))
    elif name == "hall_door":
        t.rect(0, 0, w, h, (110, 114, 110))
        t.glass(0.08, 0.08, w / 2 - 0.03, h - 0.08)
        t.glass(w / 2 + 0.03, 0.08, w - 0.08, h - 0.08)
        t.rect(w / 2 - 0.12, h * 0.5, w / 2 - 0.06, h * 0.62, (200, 200, 196))
        t.rect(w / 2 + 0.06, h * 0.5, w / 2 + 0.12, h * 0.62, (200, 200, 196))
        t.frame(0, 0, w, h, (80, 84, 80), 0.06)
    elif name == "prefab_win":
        t.rect(0, 0, w, h, ALU)
        t.glass(0.05, 0.05, w / 2, h - 0.05)
        t.glass(w / 2, 0.05, w - 0.05, h - 0.05)
        t.rect(w / 2 - 0.025, 0.03, w / 2 + 0.025, h - 0.03, ALU_D)
        t.frame(0, 0, w, h, ALU_D, 0.04)
    elif name == "ac":
        t.rect(0, 0, w, h, (214, 210, 196))
        t.ellipse(0.08, 0.06, 0.56, 0.54, (90, 90, 88))
        for k in range(5):
            t.line(0.1, 0.12 + k * 0.08, 0.54, 0.12 + k * 0.08, (150, 150, 146), 0.015)
        t.rect(0.62, 0.1, 0.74, 0.5, (190, 186, 172))
        t.frame(0, 0, w, h, (160, 156, 146), 0.025)
    elif name == "louver":
        t.rect(0, 0, w, h, (150, 150, 146))
        for k in range(6):
            y = 0.06 + k * 0.085
            t.rect(0.05, y, w - 0.05, y + 0.05, (60, 60, 60))
            t.rect(0.05, y + 0.05, w - 0.05, y + 0.07, (190, 190, 186))
        t.frame(0, 0, w, h, (110, 110, 106), 0.03)
    elif name in ("rail", "rail_laundry"):
        t.rect(0, 0, w, h, (70, 72, 74))  # the balcony's shade behind
        t.rect(0, 0, w, 0.08, (176, 178, 174))
        x = 0.05
        while x < w:
            t.rect(x, 0.08, x + 0.03, h * 0.45, (160, 162, 158))
            x += 0.12
        t.rect(0, h * 0.45, w, h, (184, 184, 178))  # the solid lower panel
        t.rect(0, h * 0.45, w, h * 0.45 + 0.04, (130, 130, 126))
        t.rect(w - 0.04, h * 0.45, w, h, (150, 150, 146))
        if name == "rail_laundry":
            t.rect(0.1, -0.05, 1.0, 0.55, (220, 214, 196))  # a futon over the rail
            t.rect(0.1, 0.4, 1.0, 0.45, (190, 180, 160))
            for k, c in enumerate([(70, 110, 170), (230, 230, 226), (200, 90, 80)]):
                t.rect(1.1 + k * 0.22, 0.0, 1.28 + k * 0.22, 0.38, c)
    elif name == "notice":
        t.rect(0, 0, w, h, (96, 74, 52))
        t.rect(0.06, 0.06, w - 0.06, h - 0.06, (190, 176, 140))
        for x0, y0, c in [(0.1, 0.1, (240, 236, 224)), (0.6, 0.12, (220, 200, 120)), (0.15, 0.48, (230, 210, 200)), (0.65, 0.5, (240, 240, 236))]:
            t.rect(x0, y0, x0 + 0.42, y0 + 0.3, c)
            for k in range(3):
                t.line(x0 + 0.05, y0 + 0.08 + k * 0.07, x0 + 0.37, y0 + 0.08 + k * 0.07, (80, 80, 80), 0.015)
    elif name == "garage":
        t.rect(0, 0, w, h, (186, 186, 180))
        y = 0.0
        while y < h:
            t.rect(0.02, y + 0.08, w - 0.02, y + 0.1, (140, 140, 136))
            y += 0.1
        t.rect(0, h - 0.25, w, h, (150, 140, 124))
        t.frame(0, 0, w, h, (120, 120, 116), 0.05)
    elif name == "barred_win":
        t.rect(0, 0, w, h, (120, 120, 116))
        t.glass(0.06, 0.06, w - 0.06, h - 0.06)
        for k in range(5):
            x = 0.12 + k * 0.22
            t.rect(x, 0.03, x + 0.035, h - 0.03, (52, 54, 52))
        t.frame(0, 0, w, h, (80, 80, 78), 0.05)
    elif name == "wood_door":
        t.rect(0, 0, w, h, (100, 74, 50))
        x = 0.0
        while x < w:
            t.rect(x, 0, x + 0.02, h, (70, 50, 34))
            x += 0.15
        t.rect(0.05, h * 0.3, w - 0.05, h * 0.3 + 0.06, (74, 54, 36))
        t.rect(0.05, h * 0.75, w - 0.05, h * 0.75 + 0.06, (74, 54, 36))
        t.rect(w - 0.18, h * 0.5, w - 0.1, h * 0.5 + 0.06, (40, 40, 40))
        t.frame(0, 0, w, h, (60, 42, 28), 0.04)
    elif name == "kura_door":
        t.rect(0, 0, w, h, (232, 230, 222))
        t.rect(0.15, 0.15, w - 0.15, h, (40, 40, 42))
        t.rect(w / 2 - 0.02, 0.15, w / 2 + 0.02, h, (70, 70, 70))
        t.frame(0.05, 0.05, w - 0.05, h + 0.1, (190, 188, 180), 0.06)
        for k in range(3):  # stepped plaster frame
            t.frame(0.06 + k * 0.025, 0.06 + k * 0.025, w - 0.06 - k * 0.025, h + 0.1, (210 - k * 12, 208 - k * 12, 200 - k * 12), 0.02)
    elif name == "vending":
        t.rect(0, 0, w, h, (200, 40, 36))
        t.rect(0.06, 0.08, w - 0.06, 0.95, (230, 232, 230))
        for row in range(3):
            for k in range(5):
                c = R.choice([(200, 50, 40), (60, 90, 160), (240, 200, 60), (80, 150, 80), (230, 230, 230)])
                t.rect(0.1 + k * 0.17, 0.12 + row * 0.27, 0.22 + k * 0.17, 0.32 + row * 0.27, c)
        t.rect(0.1, 1.05, w - 0.1, 1.3, (60, 60, 64))
        t.rect(0.15, 1.5, w - 0.15, 1.7, (30, 30, 30))
        t.frame(0, 0, w, h, (150, 30, 26), 0.04)
    elif name == "noren":
        t.rect(0, 0, w, h, WOOD_D)
        t.rect(0.06, 0.06, w - 0.06, h - 0.06, (40, 36, 34))  # the open doorway, dark
        c = R.choice([(40, 50, 90), (130, 40, 40), (60, 40, 30)])
        for k in range(4):  # the noren curtain, split in four
            x0 = 0.08 + k * (w - 0.16) / 4
            t.rect(x0 + 0.01, 0.06, x0 + (w - 0.16) / 4 - 0.01, 0.75, c)
        t.ellipse(w / 2 - 0.18, 0.2, w / 2 + 0.18, 0.56, (230, 226, 214))
    else:  # blank
        t.rect(0, 0, w, h, (128, 128, 128), 0)
    return t.done()


def facade() -> Image.Image:
    atlas = Image.new("RGBA", (T * 8, T * 4), (0, 0, 0, 0))
    for i, (name, w, h) in enumerate(TILES):
        atlas.paste(tile_img(name, w, h), ((i % 8) * T, (i // 8) * T))
    return atlas


SIGNS = [
    # (text, board colour, text colour): shops, then the port, the farms and the villages.
    ("酒・たばこ", (176, 36, 30), (250, 246, 236)), ("米穀店", (236, 232, 220), (30, 60, 130)),
    ("薬局", (40, 120, 70), (248, 248, 240)), ("食堂", (238, 226, 196), (150, 30, 24)),
    ("電器", (30, 70, 150), (250, 250, 250)), ("理容", (250, 250, 248), (190, 30, 30)),
    ("書店", (90, 60, 40), (250, 236, 200)), ("クリーニング", (60, 140, 190), (255, 255, 255)),
    ("第一倉庫", (210, 210, 204), (40, 40, 44)), ("第二倉庫", (210, 210, 204), (40, 40, 44)),
    ("冷凍倉庫", (40, 90, 150), (250, 250, 250)), ("漁業協同組合", (236, 236, 232), (20, 60, 140)),
    ("公民館", (240, 238, 230), (30, 30, 30)), ("農協", (60, 130, 60), (255, 255, 255)),
    ("消防団", (200, 40, 30), (255, 255, 255)), ("旅館", (60, 40, 30), (240, 220, 170)),
]


def find_font():
    for f in ("YuGothB.ttc", "msgothic.ttc", "YuGothM.ttc"):
        p = os.path.join(os.environ.get("WINDIR", "C:/Windows"), "Fonts", f)
        if os.path.exists(p):
            return p
    raise SystemExit("no Japanese system font found (Yu Gothic / MS Gothic)")


def signs() -> Image.Image:
    font_path = find_font()
    W, H = 256 * SS, 32 * SS
    out = Image.new("RGBA", (256, 32 * 16), (0, 0, 0, 0))
    for i, (text, bg, fg) in enumerate(SIGNS):
        im = Image.new("RGBA", (W, H), bg + (255,))
        d = ImageDraw.Draw(im)
        size = int(H * 0.72)
        font = ImageFont.truetype(font_path, size)
        while font.getlength(text) > W * 0.9 and size > 10:
            size -= 4
            font = ImageFont.truetype(font_path, size)
        tw = font.getlength(text)
        bb = font.getbbox(text)
        d.text(((W - tw) / 2, (H - (bb[3] - bb[1])) / 2 - bb[1]), text, font=font, fill=fg + (255,))
        edge = tuple(int(c * 0.6) for c in bg) + (255,)
        d.rectangle([0, 0, W - 1, H - 1], outline=edge, width=SS * 2)
        out.paste(im.resize((256, 32), Image.LANCZOS), (0, 32 * i))
    return out


def main():
    os.makedirs(OUT, exist_ok=True)
    facade().save(os.path.join(OUT, "facade.png"))
    signs().save(os.path.join(OUT, "signs.png"))
    print("wrote", os.path.join(OUT, "facade.png"), "and signs.png")


if __name__ == "__main__":
    main()
