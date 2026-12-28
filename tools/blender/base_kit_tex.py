"""The military base kit's textures (2026-10-18, the Developer: "need better quality military base assets with better
textures"): the layers of one Texture2DArray every base building and prop is painted from (tools/blender/base_kit.py
maps the models onto them; shaders/base_kit.gdshader draws them). Plain Python + Pillow + numpy (no Blender):

  python tools/blender/base_kit_tex.py       -> assets/base/tex/base_albedo.png, base_normal.png, base_macro.png

The surfaces are GPT-painted tiles (assets/base/src/gpt/, 1024 px, checked by eye: crisp, no drift, no mush):
weathered concrete, green corrugated cladding, galvanised roofing, JGSDF olive, dark steel, apron slabs, asphalt,
sandbags, canvas, prefab panels, a standing-seam roof, fuel-tank plating, charred and rusted steel. Here each is made
exactly seamless at the wrap, its baked-in top-to-bottom shading flattened (the grime at a wall's foot is the
models' vertex shade, so a tile repeating up a tall wall doesn't stripe), and given a normal map from its own detail
with the layer's roughness in alpha. The atlases are drawn here: the facade parts (windows, doors, shutters, vents,
glass, signs), the stencilled markings (digits, the Hotaru firefly, hazard stripes, generic JSDF-feel signs; no real
logos) and the lamp palette. Layer table: tools/blender/base_kit_layers.py.
"""
import math
import os
import random
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from base_kit_layers import ATLAS_PX, LAYERS, NORMAL_PX, SURF_COUNT, SURF_PX  # noqa: E402

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "assets", "base", "tex")
GPT = os.path.join(ROOT, "assets", "base", "src", "gpt")
S = 1024
FONT = "C:/Windows/Fonts/bahnschrift.ttf"
FONT_B = "C:/Windows/Fonts/impact.ttf"
FONT_JP = "C:/Windows/Fonts/YuGothB.ttc"
random.seed(1018)


def noise(w, h, scale, octaves=4, seed=0):
    """Tileable value noise 0..1."""
    r = np.random.default_rng(seed)
    out = np.zeros((h, w), np.float32)
    amp, tot = 1.0, 0.0
    for o in range(octaves):
        cells = max(2, int(scale * (2 ** o)))
        g = r.random((cells, cells)).astype(np.float32)
        g = np.vstack([g, g[:1]])
        g = np.hstack([g, g[:, :1]])
        ys = np.linspace(0, cells, h, endpoint=False)
        xs = np.linspace(0, cells, w, endpoint=False)
        y0, x0 = ys.astype(int), xs.astype(int)
        fy = (ys - y0)[:, None]
        fx = (xs - x0)[None, :]
        fy = fy * fy * (3 - 2 * fy)
        fx = fx * fx * (3 - 2 * fx)
        a, b = g[y0][:, x0], g[y0][:, x0 + 1]
        c, d = g[y0 + 1][:, x0], g[y0 + 1][:, x0 + 1]
        out += amp * ((a * (1 - fx) + b * fx) * (1 - fy) + (c * (1 - fx) + d * fx) * fy)
        tot += amp
        amp *= 0.5
    return out / tot


def load(name):
    im = Image.open(os.path.join(GPT, name + ".png")).convert("RGB")
    if im.size != (S, S):
        im = im.resize((S, S), Image.LANCZOS)
    return np.asarray(im).astype(np.float32) / 255.0


def seamless(a, k=32):
    """Close the wrap seam: the edge rows / columns eased toward each other over k px."""
    a = a.copy()
    for axis in (0, 1):
        b = np.moveaxis(a, axis, 0)
        d = b[0] - b[-1]
        for i in range(k):
            w = 0.5 * (1.0 - i / k) ** 2
            b[i] -= d * w
            b[-1 - i] += d * w
    return a


def flatten(a, axis=0, k=0.85, blur=96):
    """Take out the tile's broad shading along one axis (0: top to bottom), keeping the detail."""
    lum = a.mean(-1)
    prof = lum.mean(1 - axis)  # (the mean of each row: axis 0)
    p = np.concatenate([prof, prof, prof])
    ker = np.exp(-np.linspace(-3, 3, blur * 2 + 1) ** 2)
    ker /= ker.sum()
    sm = np.convolve(p, ker, "same")[len(prof):2 * len(prof)]
    g = (sm.mean() / np.maximum(sm, 1e-3)) ** k
    return np.clip(a * (g[:, None, None] if axis == 0 else g[None, :, None]), 0, 1)


def normal_map(a, strength=2.5, blur=1.0):
    lum = a[..., 0] * 0.3 + a[..., 1] * 0.59 + a[..., 2] * 0.11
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


def flat_normal():
    n = np.zeros((S, S, 3), np.float32)
    n[..., 0] = 0.5
    n[..., 1] = 0.5
    n[..., 2] = 1.0
    return n


def to_img(a):
    return Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8))


def from_img(im):
    return np.asarray(im.convert("RGB")).astype(np.float32) / 255.0


# --- the GPT surfaces ---------------------------------------------------------------------------------------------

def surfaces():
    out = {}
    out["concrete"] = (flatten(seamless(load("base-concrete-wall")), 0, 0.7), 2.0)
    out["corr_wall"] = (flatten(seamless(load("base-corr-wall")), 0, 0.9), 3.0)
    out["corr_roof"] = (flatten(seamless(load("base-corr-roof")), 0, 0.6), 3.0)
    out["olive"] = (seamless(load("base-olive-paint")), 2.0)
    out["steel"] = (seamless(load("base-dark-steel")), 2.0)
    out["apron"] = (seamless(load("base-apron"), 20), 1.6)
    out["asphalt"] = (seamless(load("base-asphalt")), 2.0)
    out["sandbag"] = (seamless(load("base-sandbag"), 40), 3.5)
    out["canvas"] = (seamless(load("base-canvas")), 2.0)
    out["prefab"] = (flatten(seamless(load("base-prefab-panel")), 0, 0.9), 2.0)
    out["roof"] = (flatten(seamless(load("base-roof-sheet")), 0, 0.8), 2.5)
    out["tank"] = (flatten(seamless(load("base-tank-plate")), 1, 0.5), 2.0)
    out["charred"] = (seamless(load("base-charred")), 2.5)
    out["rust"] = (seamless(load("base-rust")), 2.5)
    # Light neutral paint (signs, booms, railings, the white and coloured kit: the vertex colour is the paint):
    # the olive plate's wear and seams, desaturated and lifted to a pale grey.
    ol = out["olive"][0]
    lum = ol.mean(-1, keepdims=True)
    out["paint"] = (np.clip(0.82 + (lum - lum.mean()) * 1.6, 0, 1) * np.ones(3), 1.5)
    # Container steel (2026-10-29, the Developer: the FAB's containers "need textures"): the corrugated cladding's
    # ribs and wear, desaturated and lifted to a pale grey like the paint layer, so a container's vertex colour is its
    # paint (rust red, blue, green, sand) over real corrugation.
    cw = out["corr_wall"][0].mean(-1, keepdims=True)
    out["container"] = (np.clip(0.78 + (cw - cw.mean()) * 1.9, 0, 1) * np.ones(3), 3.0)
    # Packed earth: the asphalt's grain tinted brown and softened, flecked.
    asp = out["asphalt"][0].mean(-1, keepdims=True)
    e = np.array((0.42, 0.36, 0.27)) * (0.75 + (asp - asp.mean()) * 1.4 + 0.25 * noise(S, S, 6, 4, 7)[..., None])
    out["earth"] = (np.clip(e, 0, 1), 1.5)
    # Levels: each layer's linear mean lifted (or lowered) to where the rest of the scenery's colours sit (the old
    # flat palette: concrete ~0.34, cladding ~0.24, olive drab ~0.12), so the kit reads in the game's light.
    for k, target in TARGET.items():
        a, st = out[k]
        lin = np.where(a <= 0.04045, a / 12.92, ((a + 0.055) / 1.055) ** 2.4)
        m = float((lin.reshape(-1, 3) @ np.array((0.2126, 0.7152, 0.0722))).mean())
        lin = np.clip(lin * (target / max(m, 1e-4)), 0, 1)
        out[k] = (np.where(lin <= 0.0031308, lin * 12.92, 1.055 * lin ** (1 / 2.4) - 0.055), st)
    return out


# The layers' target linear luminance means (see surfaces()).
TARGET = {"concrete": 0.34, "corr_wall": 0.24, "corr_roof": 0.27, "olive": 0.12, "steel": 0.09, "apron": 0.3, "sandbag": 0.18,
          "prefab": 0.46, "roof": 0.17, "tank": 0.46, "charred": 0.06, "rust": 0.07}


# --- the atlases ----------------------------------------------------------------------------------------------------
C = S // 4  # 256 px a cell


def cell_box(k):
    return ((k % 4) * C, (k // 4) * C)


def paste(dst, src, k, inset=0):
    x, y = cell_box(k)
    dst.paste(src.resize((C - 2 * inset, C - 2 * inset), Image.LANCZOS), (x + inset, y + inset))


def tile_of(arr, px):
    """A crop of a surface (px square) scaled to a cell."""
    return to_img(arr[:px, :px]).resize((C, C), Image.LANCZOS)


def facade(surf):
    """4 x 4 cells of 256 px: tools/blender/base_kit_layers.py F_*."""
    im = Image.new("RGB", (S, S), (60, 60, 60))
    d = ImageDraw.Draw(im)
    prefab = surf["prefab"][0]
    steel = surf["steel"][0]
    olive = surf["olive"][0]
    paint = surf["paint"][0]
    glass_n = noise(C, C, 3, 3, 11)

    def glass(x0, y0, x1, y1, lit=False, tint=(0.09, 0.12, 0.15)):
        w, h = x1 - x0, y1 - y0
        g = np.zeros((h, w, 3), np.float32)
        yy, xx = np.mgrid[0:h, 0:w]
        if lit:
            base = np.array((0.95, 0.72, 0.38))
            g[:] = base * (0.75 + 0.35 * (1 - yy / h))[..., None]
            g *= (0.9 + 0.2 * glass_n[:h, :w])[..., None]
        else:
            g[:] = np.array(tint) * (0.8 + 0.6 * glass_n[:h, :w])[..., None]
            streak = np.clip(1.0 - np.abs((xx + yy * 0.6) / max(w, 1) - 0.45) * 7.0, 0, 1) * 0.16
            g += streak[..., None] * np.array((0.7, 0.8, 0.85))
            g[: max(2, h // 10)] *= 0.6  # the frame's shadow on the glass
        im.paste(to_img(g), (x0, y0))

    def window(k, lit=False, bars=False):
        x, y = cell_box(k)
        im.paste(tile_of(prefab, 300), (x, y))
        d.rectangle([x + 18, y + 22, x + C - 18, y + C - 30], fill=(205, 205, 196))  # the aluminium frame
        glass(x + 28, y + 32, x + C - 28, y + C - 40, lit)
        d.rectangle([x + C // 2 - 4, y + 32, x + C // 2 + 4, y + C - 40], fill=(190, 190, 182))  # the sash bar
        d.rectangle([x + 28, y + C // 2 - 3, x + C - 28, y + C // 2 + 3], fill=(190, 190, 182))
        d.rectangle([x + 10, y + C - 30, x + C - 10, y + C - 18], fill=(150, 150, 142))  # the sill
        d.line([x + 10, y + C - 17, x + C - 10, y + C - 17], fill=(70, 70, 66), width=3)
        if bars:
            for i in range(5):
                bx = x + 40 + i * (C - 80) // 4
                d.rectangle([bx - 3, y + 26, bx + 3, y + C - 34], fill=(40, 42, 40))

    window(0)
    window(1, lit=True)
    window(8, bars=True)
    # Steel door (grey, a small wired window, a kick plate) and the olive one (double, stencilled).
    x, y = cell_box(2)
    im.paste(tile_of(prefab, 300), (x, y))
    d.rectangle([x + 50, y + 14, x + C - 50, y + C], fill=(70, 72, 70))
    im.paste(to_img(np.clip(paint[:C - 108, :C - 108] * np.array((0.6, 0.62, 0.6)), 0, 1)).resize((C - 108, C - 22)), (x + 54, y + 18))
    glass(x + 96, y + 40, x + C - 96, y + 100)
    d.rectangle([x + C - 80, y + 140, x + C - 66, y + 150], fill=(30, 30, 30))
    d.rectangle([x + 54, y + C - 30, x + C - 54, y + C - 4], fill=(110, 110, 104))
    x, y = cell_box(3)
    im.paste(tile_of(olive, 320), (x, y))
    d.rectangle([x + 8, y + 8, x + C - 8, y + C], outline=(30, 34, 24), width=6)
    d.line([x + C // 2, y + 10, x + C // 2, y + C], fill=(28, 32, 22), width=5)
    for hx in (x + C // 2 - 22, x + C // 2 + 14):
        d.rectangle([hx, y + 130, hx + 8, y + 160], fill=(25, 25, 22))
    f = ImageFont.truetype(FONT, 26)
    d.text((x + 34, y + 40), "No.2", fill=(220, 214, 180), font=f)
    # Roller shutter: horizontal slats, a bottom rail, the guides.
    x, y = cell_box(4)
    sl = from_img(tile_of(steel, 200)) * 0.5 + 0.35
    sh = to_img(sl)
    im.paste(sh, (x, y))
    for i in range(0, C, 12):
        d.line([x, y + i, x + C, y + i], fill=(70, 74, 72), width=2)
        d.line([x, y + i + 2, x + C, y + i + 2], fill=(150, 154, 150), width=1)
    d.rectangle([x, y + C - 14, x + C, y + C], fill=(50, 50, 48))
    d.rectangle([x, y, x + 10, y + C], fill=(60, 60, 58))
    d.rectangle([x + C - 10, y, x + C, y + C], fill=(60, 60, 58))
    # Louvre vent.
    x, y = cell_box(5)
    im.paste(tile_of(steel, 200), (x, y))
    d.rectangle([x + 16, y + 16, x + C - 16, y + C - 16], fill=(40, 42, 40))
    for i in range(y + 26, y + C - 26, 18):
        d.polygon([(x + 22, i), (x + C - 22, i), (x + C - 22, i + 10), (x + 22, i + 14)], fill=(120, 124, 120))
        d.line([x + 22, i + 14, x + C - 22, i + 10], fill=(30, 30, 30), width=2)
    # Electrical box / AC unit: a grey cabinet with a fan grille and a warning label.
    x, y = cell_box(6)
    im.paste(to_img(np.clip(paint[:C, :C] * 0.85, 0, 1)), (x, y))
    d.rectangle([x + 4, y + 4, x + C - 4, y + C - 4], outline=(90, 90, 86), width=4)
    d.ellipse([x + 40, y + 50, x + 170, y + 180], fill=(35, 35, 35))
    for r in range(10, 65, 10):
        d.ellipse([x + 105 - r, y + 115 - r, x + 105 + r, y + 115 + r], outline=(110, 110, 106), width=2)
    d.polygon([(x + 200, y + 60), (x + 230, y + 110), (x + 170, y + 110)], fill=(230, 190, 40), outline=(20, 20, 20))
    d.text((x + 194, y + 82), "!", fill=(20, 20, 20), font=ImageFont.truetype(FONT_B, 24))
    # Tower glass: dark blue-green panes, thin mullions (tiles across a cab's band: 2 panes a cell).
    x, y = cell_box(7)
    glass(x, y, x + C, y + C, tint=(0.07, 0.12, 0.13))
    for mx in (x, x + C // 2 - 3, x + C - 6):
        d.rectangle([mx, y, mx + 6, y + C], fill=(48, 52, 54))
    d.rectangle([x, y, x + C, y + 8], fill=(48, 52, 54))
    d.rectangle([x, y + C - 8, x + C, y + C], fill=(48, 52, 54))
    # Skylight / glass block strip (faintly lit from outside).
    x, y = cell_box(9)
    for i in range(4):
        for j in range(4):
            v = 150 + random.randint(-15, 15)
            d.rectangle([x + i * 64 + 3, y + j * 64 + 3, x + i * 64 + 61, y + j * 64 + 61], fill=(v - 10, v + 5, v + 10))
    # Signs: white (black border), red (stop / no entry), yellow (caution), blue (information).
    fj = ImageFont.truetype(FONT_JP, 46)
    fe = ImageFont.truetype(FONT, 28)
    for k, bg, fg, t1, t2 in ((10, (232, 230, 220), (20, 20, 20), "第4格納庫", "HANGAR 4"),
                              (11, (196, 46, 38), (240, 240, 236), "止まれ", "STOP"),
                              (12, (232, 190, 40), (20, 20, 20), "注意", "CAUTION"),
                              (13, (42, 92, 168), (240, 240, 236), "北山基地", "KITAYAMA")):
        x, y = cell_box(k)
        d.rectangle([x, y, x + C, y + C], fill=(60, 60, 58))
        d.rectangle([x + 6, y + 40, x + C - 6, y + C - 40], fill=bg)
        d.rectangle([x + 14, y + 48, x + C - 14, y + C - 48], outline=fg, width=4)
        tw = d.textlength(t1, font=fj)
        d.text((x + (C - tw) / 2, y + 66), t1, fill=fg, font=fj)
        tw = d.textlength(t2, font=fe)
        d.text((x + (C - tw) / 2, y + 130), t2, fill=fg, font=fe)
    # The hangar door panel: green ribbed cladding, a hazard foot, a stencilled bay number field.
    x, y = cell_box(14)
    im.paste(tile_of(surf["corr_wall"][0], 512), (x, y))
    for i in range(0, C, 24):
        d.polygon([(x + i, y + C - 30), (x + i + 12, y + C - 30), (x + i + 12 + 30, y + C), (x + i + 30, y + C)], fill=(30, 30, 30))
    # A plain riveted panel (generic infill).
    x, y = cell_box(15)
    im.paste(tile_of(olive, 400), (x, y))
    for i in range(5):
        for j in (14, C - 18):
            d.ellipse([x + 20 + i * 52, y + j, x + 26 + i * 52, y + j + 6], fill=(40, 46, 30))
    a = from_img(im)
    a = a * (0.94 + 0.12 * noise(S, S, 16, 3, 21)[..., None])  # (one grime pass over all of it)
    return np.clip(a, 0, 1)


def firefly_stencil():
    """GPT's Hotaru stencil on its pure white, the white made transparent; one cell of the marks atlas."""
    a = np.asarray(Image.open(os.path.join(GPT, "hotaru-firefly-stencil.png")).convert("RGB")).astype(np.float32) / 255.0
    alpha = np.clip((0.97 - a.min(-1)) / 0.06, 0.0, 1.0)  # (the wings are 0.8 at their lowest channel: well inside)
    rgba = (np.dstack([a, alpha]) * 255).astype(np.uint8)
    return Image.fromarray(rgba, "RGBA").resize((C, C), Image.LANCZOS)


def hangar_wall():
    """Hangar Four's outside at its real size (GPT's painting of the 90 x 60 m wall): a gain over the corrugated tile,
    so the tile's colour stays and the sheets, streaks and rust come from the painting. Stored as gain / 2."""
    a = np.asarray(Image.open(os.path.join(GPT, "hangar4-wall-weathering.png")).convert("RGB")).astype(np.float32) / 255.0
    d = a[:, 0] - a[:, -1]  # (only left to right tiles: the wall's top and bottom are its own)
    for i in range(32):
        w = 0.5 * (1.0 - i / 32) ** 2
        a[:, i] -= d * w
        a[:, -1 - i] += d * w
    gain = (a / a.reshape(-1, 3).mean(0)) ** 2.4  # (the streaks and rust pushed: at TSF distance the painting's own contrast barely read)
    return to_img(np.clip(gain * 0.5, 0, 1))


def marks():
    """RGBA, 4 x 4 cells of 256: digits 0-9 (white: the vertex colour tints them), the hazard stripes, the Hotaru
    firefly, red / white stripes, signs. Worn: holes knocked in the alpha."""
    im = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    f = ImageFont.truetype(FONT_B, 236)
    for k in range(10):
        x, y = cell_box(k)
        t = str(k)
        bb = d.textbbox((0, 0), t, font=f)
        w, h = bb[2] - bb[0], bb[3] - bb[1]
        d.text((x + (C - w) / 2 - bb[0], y + (C - h) / 2 - bb[1]), t, fill=(240, 240, 236, 255), font=f)
        # Stencil bridges: the gaps a stencil leaves.
        d.rectangle([x + C // 2 - 5, y + 8, x + C // 2 + 5, y + 40], fill=(0, 0, 0, 0))
        d.rectangle([x + C // 2 - 5, y + C - 40, x + C // 2 + 5, y + C - 8], fill=(0, 0, 0, 0))
    x, y = cell_box(10)
    hz = Image.new("RGBA", (C, C), (24, 24, 22, 255))
    hd = ImageDraw.Draw(hz)
    for i in range(-C, C, 64):
        hd.polygon([(i, C), (i + 32, C), (i + 32 + C, 0), (i + C, 0)], fill=(232, 190, 40, 255))
    im.paste(hz, (x, y))
    # The firefly (Hotaru Flight): GPT's stencil (the Developer 2026-11-09: "big ugly firefly logo"), its white cut out.
    im.paste(firefly_stencil(), cell_box(11))
    x, y = cell_box(12)
    for i in range(4):
        d.rectangle([x + i * 64, y, x + i * 64 + 63, y + C], fill=(200, 40, 32, 255) if i % 2 == 0 else (236, 236, 228, 255))
    fj = ImageFont.truetype(FONT_JP, 60)
    fe = ImageFont.truetype(FONT, 36)
    x, y = cell_box(13)
    d.rectangle([x + 4, y + 50, x + C - 4, y + C - 50], fill=(232, 230, 220, 255), outline=(200, 40, 32, 255), width=8)
    d.text((x + 10, y + 64), "火気厳禁", fill=(200, 40, 32, 255), font=fj)
    d.text((x + 34, y + 140), "NO FLAME", fill=(20, 20, 20, 255), font=fe)
    x, y = cell_box(14)
    fj2 = ImageFont.truetype(FONT_JP, 34)
    d.text((x + 8, y + 70), "北山前進飛行場", fill=(236, 236, 228, 255), font=fj2)
    d.text((x + 8, y + 120), "KITAYAMA FWD AB", fill=(236, 236, 228, 255), font=ImageFont.truetype(FONT, 24))
    x, y = cell_box(15)
    for i in range(3):
        oy = y + 30 + i * 70
        d.polygon([(x + 30, oy), (x + C // 2, oy + 50), (x + C - 30, oy), (x + C - 30, oy + 26), (x + C // 2, oy + 76), (x + 30, oy + 26)], fill=(232, 190, 40, 255))
    a = np.asarray(im).astype(np.float32) / 255.0
    n = noise(S, S, 24, 4, 31)
    n2 = noise(S, S, 90, 2, 32)
    wear = np.clip((n * 0.7 + n2 * 0.3 - 0.28) * 4.0, 0, 1)
    a[..., 3] *= np.where(wear < 0.15, 0.0, 1.0)
    a[..., :3] *= (0.85 + 0.15 * n)[..., None]
    return a


def lamps():
    """8 x 8 palette cells: albedo = emission colour for the lit ones (UV2.y), plain paints for the rest."""
    from base_kit_layers import L_AMBER, L_BLACK, L_BLUE, L_GLASS, L_GREEN, L_RED, L_SODIUM, L_WARM, L_WHITE, L_WHITE_PAINT, L_YELLOW_PAINT
    pal = {L_WHITE: (1.0, 0.95, 0.85), L_WARM: (1.0, 0.72, 0.4), L_RED: (1.0, 0.14, 0.08), L_AMBER: (1.0, 0.6, 0.12),
           L_GREEN: (0.25, 1.0, 0.4), L_GLASS: (0.06, 0.09, 0.11), L_SODIUM: (1.0, 0.66, 0.28), L_BLUE: (0.35, 0.65, 1.0),
           L_BLACK: (0.05, 0.05, 0.05), L_WHITE_PAINT: (0.85, 0.85, 0.8), L_YELLOW_PAINT: (0.85, 0.66, 0.12)}
    a = np.zeros((S, S, 3), np.float32) + 0.5
    cs = S // 8
    for k, c in pal.items():
        a[(k // 8) * cs:(k // 8 + 1) * cs, (k % 8) * cs:(k % 8 + 1) * cs] = c
    return a


def strip(layers, px, mode):
    """Layers (arrays S x S x 3 or 4, 0..1) resized to px and stacked top to bottom: one PNG Godot slices."""
    im = Image.new(mode, (px, px * len(layers)))
    for i, arr in enumerate(layers):
        tile = Image.fromarray((np.clip(arr, 0, 1) * 255).astype(np.uint8), mode)
        if px != tile.width:
            tile = tile.resize((px, px), Image.LANCZOS)
        im.paste(tile, (0, i * px))
    return im


def main():
    os.makedirs(OUT, exist_ok=True)
    surf = surfaces()
    names = sorted([n for n, v in LAYERS.items() if v[0] < SURF_COUNT], key=lambda n: LAYERS[n][0])
    assert [LAYERS[n][0] for n in names] == list(range(SURF_COUNT))
    cols, nrms = [], []
    for name in names:
        col, st = surf[name]
        cols.append(col)
        lum = col.mean(-1)
        rough = LAYERS[name][3]
        ra = np.clip(rough + (lum.mean() - lum) * 0.25, 0.05, 1.0)  # (roughness in alpha: a little from the detail)
        nrms.append(np.dstack([normal_map(col, st), ra]))
        print("surface %2d %-10s" % (LAYERS[name][0], name))
    strip(cols, SURF_PX, "RGB").save(os.path.join(OUT, "base_albedo.png"), optimize=True)
    strip(nrms, NORMAL_PX, "RGBA").save(os.path.join(OUT, "base_normal.png"), optimize=True)
    # The atlases (facade, stencils with their alpha, the lamp palette) at ATLAS_PX.
    fac = facade(surf)
    mk = marks()
    atl = [np.dstack([fac, np.ones((S, S))]), mk, np.dstack([lamps(), np.ones((S, S))])]
    strip(atl, ATLAS_PX, "RGBA").save(os.path.join(OUT, "base_atlas.png"), optimize=True)
    # The tone wash (shaders/base_kit.gdshader macro_tex): two tileable noises.
    m = np.stack([noise(256, 256, 4, 4, 41), noise(256, 256, 9, 3, 42), noise(256, 256, 2, 3, 43)], -1)
    m = (m - m.min()) / (m.max() - m.min())
    to_img(m).save(os.path.join(OUT, "base_macro.png"))
    hangar_wall().save(os.path.join(OUT, "hangar4_wall.png"), optimize=True)
    # Check sheet (not imported: src/ has a .gdignore).
    prev = [Image.fromarray((np.clip(c, 0, 1) * 255).astype(np.uint8)).resize((256, 256)) for c in cols + [fac, mk[..., :3]]]
    sheet = Image.new("RGB", (256 * 5, 256 * 3))
    for i, t in enumerate(prev):
        sheet.paste(t, ((i % 5) * 256, (i // 5) * 256))
    sheet.save(os.path.join(ROOT, "assets", "base", "src", "albedo_preview.png"))
    print("wrote", OUT)


if __name__ == "__main__":
    main()
