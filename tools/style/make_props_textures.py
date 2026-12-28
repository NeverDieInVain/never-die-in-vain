"""PROPS STYLE PAINTERLY's shared hand-painted texture set (graphics layer 3), from GPT's source art
(docs/art/style/painterly_src/props_*.png, painted to the painterly reference):

  props_walls.png + props_roofs.png (3 x 2 swatches each, magenta gutters)
      -> assets/props/painterly_props.png: a vertical strip of 12 seamless 512 px tiles, imported as a
         Texture2DArray (VRAM compressed, mipmapped), sampled by shaders/building.gdshaderinc and
         shaders/prop_detail.gdshaderinc under PAINTERLY. Layers:
           0 lime plaster       1 dark cedar shitami   2 vertical boards    3 corrugated wall
           4 cast concrete      5 vermilion shrine wood 6 kawara, charcoal  7 kawara, blue-grey
           8 rusty corrugated   9 thatch               10 painted steel     11 mossy dressed stone
         A = the tile's luminance detail (0.5 = its mean), for the props that keep their own colour.
  props_openings.png (4 x 2 windows and doors)
      -> assets/buildings/facade_pl.png: the facade atlas (8 x 4 tiles, the same layout and meaning as
         facade.png, tools/bake_building_detail.py) at 128 px a tile: the eight painted openings where
         they fit (sash windows, koshi lattice, genkan, plank and barn doors, steel door, shutters, kura
         doors, school and prefab windows), every other tile (AC units, rails, shop fronts, signs...)
         the classic tile softened into paint (upscaled, median-smoothed, its colours calibrated).

The calibration (as GROUND's): each swatch's chroma eased toward the reference's (GPT's run a little
vivid), its neutral greys given the reference's own white balance (measured on the road's asphalt and
the concrete kerb), its large-scale light and dark taken out (no tile-sized blotch repeating).
Prints each layer's mean colour (linear) for the shaders' PL_MEAN.
python tools/style/make_props_textures.py   (numpy, Pillow)
"""
import os
import numpy as np
from PIL import Image, ImageFilter

import make_ground_textures as mg

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..", "..")
SRC = os.path.join(ROOT, "docs", "art", "style", "painterly_src")
T = 512
NAMES = ["plaster", "shitami", "boards", "corr_wall", "concrete", "vermilion",
         "kawara_grey", "kawara_blue", "rust_corr", "thatch", "steel", "stone"]
# Per layer: chroma x, neutral (takes the reference's white balance), flatten (take out the big light/dark),
# lightness shift (OKLab L).
CAL = {
    "plaster": (0.8, False, True, -0.03),
    "shitami": (0.85, False, True, 0.08),
    "boards": (0.85, False, True, 0.0),
    "corr_wall": (0.7, False, True, -0.04),
    "concrete": (0.8, True, True, -0.02),
    "vermilion": (0.78, False, True, -0.04),
    "kawara_grey": (0.8, True, True, 0.0),
    "kawara_blue": (0.85, False, True, 0.0),
    "rust_corr": (0.75, False, True, -0.02),
    "thatch": (0.85, False, True, 0.0),
    "steel": (0.65, False, True, -0.02),
    "stone": (0.85, True, True, 0.0),
}
# The reference's neutrals: the asphalt and the concrete kerb (their OKLab a, b = its white balance).
NEUTRAL_BOXES = [(1200, 760, 1320, 870), (955, 790, 980, 830)]


def cells(path, cols, rows):
    im = np.asarray(Image.open(path).convert("RGB")).astype(np.float64) / 255.0
    mag = (im[..., 0] > 0.8) & (im[..., 1] < 0.25) & (im[..., 2] > 0.8)
    h, w = mag.shape

    def runs(prof, n, size):
        # the gutters: columns / rows mostly magenta; the cells are the spans between them
        g = prof > 0.5
        spans, start = [], None
        for i in range(size):
            if not g[i] and start is None:
                start = i
            if (g[i] or i == size - 1) and start is not None:
                end = i if g[i] else i + 1
                if end - start > size / (n * 2):
                    spans.append((start, end))
                start = None
        assert len(spans) == n, (path, len(spans), spans)
        return spans

    xs = runs(mag.mean(0), cols, w)
    ys = runs(mag.mean(1), rows, h)
    out = []
    for (y0, y1) in ys:
        for (x0, x1) in xs:
            out.append(im[y0 + 4:y1 - 4, x0 + 4:x1 - 4])
    return out


def resize(a, size):
    return np.asarray(Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8)).resize(size, Image.LANCZOS)).astype(np.float64) / 255.0


def calibrate(c, name, wb):
    ck, neutral, flat, dl = CAL[name]
    if flat:
        c = mg.flatten(c, 40.0)
    lab = mg.to_oklab(c)
    m = lab.reshape(-1, 3).mean(0)
    lab[..., 1:] = m[1:] + (lab[..., 1:] - m[1:]) * 0.9
    if neutral:
        # the swatch's colour cast swapped for the reference's (its greys sit in the same light)
        lab[..., 1:] += wb - m[1:] * 0.6
    lab[..., 1:] *= ck
    lab[..., 0] += dl
    return np.clip(mg.from_oklab(lab), 0.0, 1.0)


def swatches():
    ref = np.asarray(Image.open(mg.REF).convert("RGB")).astype(np.float64) / 255.0
    samp = np.concatenate([mg.to_oklab(ref[y0:y1, x0:x1]).reshape(-1, 3) for (x0, y0, x1, y1) in NEUTRAL_BOXES])
    wb = samp.mean(0)[1:] * 0.6
    print("reference white balance (OKLab a, b):", np.round(samp.mean(0)[1:], 4))
    src = cells(os.path.join(SRC, "props_walls.png"), 3, 2) + cells(os.path.join(SRC, "props_roofs.png"), 3, 2)
    order = ["plaster", "shitami", "boards", "corr_wall", "concrete", "vermilion",
             "kawara_grey", "kawara_blue", "rust_corr", "thatch", "steel", "stone"]
    tiles, before, means = [], [], []
    for name, c in zip(order, src):
        c = resize(c, (T, T))
        band = 0.12 if name in ("shitami", "boards", "corr_wall", "kawara_grey", "kawara_blue", "rust_corr", "steel", "stone", "concrete") else 0.3
        c = mg.seamless_axis(c, 1, band)
        c = np.clip(mg.seamless_axis(c, 0, band), 0.0, 1.0)
        before.append(c.copy())
        c = calibrate(c, name, wb)
        lum = c @ np.array([0.3, 0.59, 0.11])
        alpha = np.clip(0.5 + (lum - lum.mean()) * 1.6, 0.0, 1.0)
        tiles.append(np.dstack([c, alpha]))
        means.append(mg.srgb_to_lin(c).reshape(-1, 3).mean(0))
    strip = np.concatenate(tiles, axis=0)
    out = os.path.join(ROOT, "assets", "props", "painterly_props.png")
    Image.fromarray(np.clip(strip * 255 + 0.5, 0, 255).astype(np.uint8), "RGBA").save(out)
    print(out, strip.shape)
    print("const vec3 PL_MEAN[12] = vec3[12](")
    print(",\n".join("\tvec3(%.4f, %.4f, %.4f)  // %d %s" % (m[0], m[1], m[2], i, n) for i, (m, n) in enumerate(zip(means, order))))
    print(");")
    # the before / after and a 2 x 2 tiling of each, for the sheets
    W = 192
    sheet = Image.new("RGB", (len(tiles) * W, 3 * W + 24), (16, 17, 22))
    for k in range(len(tiles)):
        sheet.paste(Image.fromarray((before[k] * 255).astype(np.uint8)).resize((W, W)), (k * W, 24))
        sheet.paste(Image.fromarray((tiles[k][..., :3] * 255).astype(np.uint8)).resize((W, W)), (k * W, W + 24))
        two = np.tile(tiles[k][..., :3], (2, 2, 1))
        sheet.paste(Image.fromarray((two * 255).astype(np.uint8)).resize((W, W)), (k * W, 2 * W + 24))
    os.makedirs(os.path.join(ROOT, "builds", "trailer", "props"), exist_ok=True)
    sheet.save(os.path.join(ROOT, "builds", "trailer", "props", "swatches_gpt_calibrated_tiled.png"))


# facade.png tile -> (painted cell, mirrored)
OPEN = {0: (0, False), 24: (0, True), 4: (0, False), 25: (0, True), 1: (1, False), 8: (2, False), 14: (2, False),
        23: (3, False), 13: (3, True), 9: (4, False), 10: (5, False), 21: (5, False), 28: (6, False),
        6: (7, False), 15: (7, True)}
TP = 128


def openings():
    ref = np.asarray(Image.open(mg.REF).convert("RGB")).astype(np.float64) / 255.0
    samp = np.concatenate([mg.to_oklab(ref[y0:y1, x0:x1]).reshape(-1, 3) for (x0, y0, x1, y1) in NEUTRAL_BOXES])
    wb = samp.mean(0)[1:] * 0.6
    painted = cells(os.path.join(SRC, "props_openings.png"), 4, 2)
    cl = Image.open(os.path.join(ROOT, "assets", "buildings", "facade.png")).convert("RGBA")
    cw, ch = cl.width // 8, cl.height // 4
    atlas = np.zeros((4 * TP, 8 * TP, 4))
    m = TP // 64  # (the shader reads each tile 1/64 in from its edges)
    for t in range(32):
        cx, cy = t % 8, t // 8
        if t in OPEN:
            k, mir = OPEN[t]
            c = painted[k]
            if mir:
                c = c[:, ::-1]
            c = resize(c, (TP - 2 * m, TP - 2 * m))
            lab = mg.to_oklab(c)
            mm = lab.reshape(-1, 3).mean(0)
            lab[..., 1:] = (lab[..., 1:] + (wb - mm[1:]) * 0.3) * 0.88
            c = np.clip(mg.from_oklab(lab), 0, 1)
            c = np.pad(c, ((m, m), (m, m), (0, 0)), mode="edge")
            a = np.ones((TP, TP, 1))
        else:
            tile = cl.crop((cx * cw, cy * ch, (cx + 1) * cw, (cy + 1) * ch))
            rgb = tile.convert("RGB").resize((TP, TP), Image.BICUBIC).filter(ImageFilter.MedianFilter(5)).filter(ImageFilter.GaussianBlur(0.8))
            al = np.asarray(tile.getchannel("A").resize((TP, TP), Image.BILINEAR)).astype(np.float64)[..., None] / 255.0
            c = np.asarray(rgb).astype(np.float64) / 255.0
            lab = mg.to_oklab(c)
            mm = lab.reshape(-1, 3).mean(0)
            lab[..., 1:] = (lab[..., 1:] + (wb - mm[1:]) * 0.3) * 0.82
            lab[..., 0] = mm[0] + (lab[..., 0] - mm[0]) * 0.85  # (softer: the paint's, not the bake's, contrast)
            c = np.clip(mg.from_oklab(lab), 0, 1)
            a = al
        atlas[cy * TP:(cy + 1) * TP, cx * TP:(cx + 1) * TP] = np.dstack([c, a])
    out = os.path.join(ROOT, "assets", "buildings", "facade_pl.png")
    Image.fromarray(np.clip(atlas * 255 + 0.5, 0, 255).astype(np.uint8), "RGBA").save(out)
    print(out, atlas.shape)


if __name__ == "__main__":
    swatches()
    openings()
