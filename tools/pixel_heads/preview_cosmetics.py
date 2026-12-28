"""Contact sheets of the WARDROBE on every head (no Godot needed): the head atlas + the cosmetic overlay composited
like the shaders do (the hat's clip, translucent lenses, the brim shade), coloured with the catalogue's colours.

  python tools/pixel_heads/preview_cosmetics.py [scale] [slot ...]   -> shots/cosmetics_<slot>.png
"""
import colorsys
import json
import os
import sys

from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import make_heads as mh  # noqa: E402
import make_cosmetics as mc  # noqa: E402
import preview as hp  # noqa: E402

HEADS = [("f0", "human"), ("f1", "human"), ("m4", "human"), ("frog", "frog"), ("apu", "apu"), ("peepo", "peepo"),
         ("wojak", "wojak"), ("doomer", "wojak"), ("doge", "doge"), ("chad", "chad")]
DIRS = [0, 1, 2, 4]
BG = (86, 90, 99)


def hexc(s):
    s = s.lstrip("#")
    return tuple(int(s[i:i + 2], 16) for i in (0, 2, 4))


def light(c, k):
    return tuple(int(v + (255 - v) * k) for v in c)


def dark(c, k):
    return tuple(int(v * (1 - k)) for v in c)


def cos_palette(item, skin=(242, 196, 158), hair=(74, 46, 36)):
    """[(r, g, b, alpha)] x 32 (keep in sync with shaders/pixel_cosmetic.gdshader)."""
    a = hexc(item.get("a", "#8a8e96"))
    b = hexc(item.get("b", "#3a3e4a"))
    g = hexc(item.get("glow", "#5ad8ff"))
    p = [(0, 0, 0, 0)] * 32
    line = (18, 15, 23, 1)
    p[mc.LINE] = line
    p[mc.OUTER] = (18, 15, 23, 1)
    for base, c in ((mc.A_HI, a), (mc.B_HI, b)):
        p[base] = light(c, 0.22) + (1,)
        p[base + 1] = c + (1,)
        p[base + 2] = dark(c, 0.3) + (1,)
    p[mc.GOLD_HI], p[mc.GOLD], p[mc.GOLD_SH] = (246, 214, 110, 1), (212, 171, 69, 1), (150, 112, 40, 1)
    p[mc.METAL_HI], p[mc.METAL], p[mc.METAL_SH] = (214, 218, 226, 1), (164, 168, 178, 1), (110, 114, 126, 1)
    p[mc.WHITE], p[mc.WHITE_SH] = (240, 240, 236, 1), (190, 194, 204, 1)
    p[mc.BLACK], p[mc.BLACK_HI] = (26, 24, 30, 1), (78, 84, 104, 1)
    p[mc.GLOW], p[mc.GLOW_HI] = g + (1,), light(g, 0.55) + (1,)
    p[mc.LENS], p[mc.LENS_HI] = (170, 215, 240, 0.35), (235, 248, 255, 0.75)
    p[mc.SKIN], p[mc.SKIN_SH] = skin + (1,), dark(skin, 0.15) + (1,)
    p[mc.HAIR], p[mc.HAIR_SH] = hair + (1,), dark(hair, 0.25) + (1,)
    p[mc.GEM], p[mc.GEM_HI] = (196, 28, 52, 1), (255, 130, 150, 1)
    p[mc.SHADE] = (0, 0, 0, 0.3)
    p[mc.GEM2] = (40, 96, 220, 1)
    return p


def head_pal(row):
    if row in mh.MEMES:
        return hp.palette(hair="#c8322e", kind=row)
    return hp.palette(**hp.LOOKS[row[0]])


def blend(dst, c):
    a = c[3]
    return tuple(int(dst[i] * (1 - a) + c[i] * a) for i in range(3))


def compose(out, ox, oy, scale, heads, hrow, d, pal, over=None, ent=-1, opal=None, hair_atlas=False):
    """One head cell (+ an overlay entry) at (ox, oy) in out (scaled)."""
    hp_ = heads.load()
    op_ = over.load() if over is not None else None
    W, H = 48, 64
    for y in range(-12, H):
        for x in range(W):
            col = None
            if 0 <= y:
                l, a = hp_[(d * 4) * W + x, hrow * H + y]
                if a:
                    clipped = False
                    if ent >= 0:
                        k = ent * 5 + d
                        cx, cy = (k % mc.COLS) * mc.CW + x, (k // mc.COLS) * mc.CH + y + 12
                        if y + 12 < mc.CH and op_[cx, cy][1] > 64:
                            clipped = True
                    if not clipped:
                        col = pal[round(l / 8)]
            if ent >= 0:
                k = ent * 5 + d
                cx, cy = (k % mc.COLS) * mc.CW + x, (k // mc.COLS) * mc.CH + y + 12
                if 0 <= y + 12 < mc.CH:
                    l, a = op_[cx, cy]
                    if a > 192:
                        c = opal[round(l / 8)]
                        col = blend(col if col is not None else BG, c) if c[3] < 1 else c[:3]
            if col is None:
                continue
            for dy in range(scale):
                for dx in range(scale):
                    out.putpixel((ox + x * scale + dx, oy + (y + 12) * scale + dy), col)


def main():
    scale = int(sys.argv[1]) if len(sys.argv) > 1 else 2
    slots = sys.argv[2:] or ["hat", "eyes", "face", "acc", "aura", "hair"]
    items = json.load(open(mc.CATALOGUE, encoding="utf-8"))["items"]
    idx = json.load(open(mc.INDEX_OUT, encoding="utf-8"))
    heads = Image.open(mh.OUT).convert("LA")
    over = Image.open(mc.OVER_OUT).convert("LA")
    hair = Image.open(mc.HAIR_OUT).convert("LA")
    cw, ch = 48 * scale, 76 * scale
    os.makedirs("shots", exist_ok=True)
    for slot in slots:
        its = [it for it in items if it["slot"] == slot and it["render"] in ("overlay", "hair")]
        if not its:
            continue
        if slot == "hair":
            cols = [("f", 0), ("f", 1), ("f", 2), ("f", 4), ("m", 0), ("m", 1), ("m", 2), ("m", 4)]
            out = Image.new("RGB", (cw * len(cols), ch * len(its)), BG)
            for r, it in enumerate(its):
                for c, (sx, d) in enumerate(cols):
                    row = idx["hair"]["rows"][it["id"] + "_" + sx]
                    pal = head_pal(sx + "0")
                    # the back layer first, then the head (like the game: the back quad behind the body)
                    hp2 = hair.load()
                    for y in range(64):
                        for x in range(48):
                            for cell in (3, 0):
                                l, a = hp2[(d * 4 + cell) * 48 + x, row * 64 + y]
                                if a:
                                    for dy in range(scale):
                                        for dx in range(scale):
                                            out.putpixel((c * cw + x * scale + dx, r * ch + (y + 12) * scale + dy), pal[round(l / 8)])
        else:
            out = Image.new("RGB", (cw * len(HEADS) * len(DIRS), ch * len(its)), BG)
            for r, it in enumerate(its):
                opal = cos_palette(it)
                for h, (row, cls) in enumerate(HEADS):
                    ent = idx["overlay"]["entries"][it["id"]][cls]
                    hrow = mh.ROWS.index(row)
                    for di, d in enumerate(DIRS):
                        compose(out, (h * len(DIRS) + di) * cw, r * ch, scale, heads, hrow, d, head_pal(row), over, ent, opal)
        path = "shots/cosmetics_%s.png" % slot
        out.save(path)
        print("saved", path, out.size)


if __name__ == "__main__":
    main()
