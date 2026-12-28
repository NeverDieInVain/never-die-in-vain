"""Bake assets/seawall/wall_decals.png: THE WALL's painted detail (the Developer 2026-11-13: "any ideas for detail for the wall,
slight mossy patches, grafiti etc, nothing too major"), read by shaders/wall_section.gdshader (the "decals" sampler).

1024 x 512 RGBA:
  y   0..64   16 stencil glyphs, 64 x 64 each (white, the shape in alpha): 0-9, then 第 区 画 (the segment numbers)
  y 128..512  12 graffiti, 256 x 128 each (4 columns, 3 rows), in their own colours: 1998 civilian tags and doodles, faded by the
              shader. Nothing about the BETA (civilians have never seen one); fictional names only.

Needs Pillow and a Japanese system font (Yu Gothic / MS Gothic, Windows). Run: python tools/bake_wall_decals.py
"""
import math
import os
import random
from PIL import Image, ImageDraw, ImageFilter, ImageFont

OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "seawall", "wall_decals.png")
SS = 4
GLYPHS = "0123456789第区画"


def font_path(bold=True):
    for f in (("YuGothB.ttc", "msgothic.ttc") if bold else ("YuGothM.ttc", "msgothic.ttc")):
        p = os.path.join(os.environ.get("WINDIR", "C:/Windows"), "Fonts", f)
        if os.path.exists(p):
            return p
    raise SystemExit("no Japanese system font found (Yu Gothic / MS Gothic)")


def glyph(ch):
    W = 64 * SS
    im = Image.new("L", (W, W), 0)
    d = ImageDraw.Draw(im)
    f = ImageFont.truetype(font_path(True), int(W * 0.78))
    bb = d.textbbox((0, 0), ch, font=f)
    d.text(((W - (bb[2] - bb[0])) / 2 - bb[0], (W - (bb[3] - bb[1])) / 2 - bb[1]), ch, font=f, fill=255)
    # (a stencil's bridges: two thin horizontal breaks through the strokes)
    for y in (0.36, 0.64):
        d.rectangle([0, int(W * y) - SS, W, int(W * y) + SS], fill=0)
    m = im.resize((64, 64), Image.LANCZOS)
    out = Image.new("RGBA", (64, 64), (255, 255, 255, 0))
    out.putalpha(m)
    return out


def spray(text, col, size, outline=None, drips=True, seed=0, slant=0.0, sub=None, sub_col=None):
    """A sprayed tag: soft-edged strokes, an optional outline in a second colour, a few runs down from the letters."""
    rnd = random.Random(seed)
    W, H = 256 * SS, 128 * SS
    m = Image.new("L", (W, H), 0)
    d = ImageDraw.Draw(m)
    f = ImageFont.truetype(font_path(True), int(H * size))
    while f.getlength(text) * 1.15 > W * 0.9:
        size *= 0.92
        f = ImageFont.truetype(font_path(True), int(H * size))
    # (hand-sprayed: each letter its own size, tilt and baseline; the runs hang from the letters' feet)
    chars = []
    for ch in text:
        if ch == " ":
            chars.append(None)
            continue
        k = rnd.uniform(0.88, 1.12)
        fc = ImageFont.truetype(font_path(True), int(H * size * k))
        cb = d.textbbox((0, 0), ch, font=fc)
        cw, chh = cb[2] - cb[0], cb[3] - cb[1]
        ci = Image.new("L", (int(cw * 1.6) + 8, int(chh * 1.6) + 8), 0)
        ImageDraw.Draw(ci).text((ci.width / 2 - cw / 2 - cb[0], ci.height / 2 - chh / 2 - cb[1]), ch, font=fc, fill=255)
        ci = ci.rotate(rnd.uniform(-9, 9), Image.BICUBIC)
        chars.append((ci, cw))
    gap = H * size * 0.06
    tw = sum((c[1] if c else H * size * 0.35) + gap for c in chars) - gap
    x = (W - tw) / 2
    yc = H * (0.42 if sub else 0.5)
    for c in chars:
        if not c:
            x += H * size * 0.35 + gap
            continue
        ci, cw = c
        dy = rnd.uniform(-0.05, 0.05) * H * size
        m.paste(255, (int(x + cw / 2 - ci.width / 2), int(yc + dy - ci.height / 2)), ci)
        if drips and rnd.random() < 0.6:
            dx = x + rnd.uniform(0.2, 0.8) * cw
            col_a = [m.getpixel((int(dx), int(yy))) for yy in range(int(yc), H - 2)]
            foot = next((i for i in range(len(col_a) - 1, -1, -1) if col_a[i] > 128), None)
            if foot is not None:
                ya = yc + foot - 2 * SS
                L = rnd.uniform(10, 30) * SS
                w = rnd.uniform(1.2, 2.2) * SS
                d.rectangle([dx - w / 2, ya, dx + w / 2, min(ya + L, H - 2)], fill=255)
                d.ellipse([dx - w, ya + L - w, dx + w, ya + L + w], fill=255)
        x += cw + gap
    if sub:
        fs = ImageFont.truetype(font_path(False), int(H * 0.17))
        sb = d.textbbox((0, 0), sub, font=fs)
        d.text(((W - (sb[2] - sb[0])) / 2 - sb[0], H * 0.76), sub, font=fs, fill=255)
    if slant:
        m = m.transform(m.size, Image.AFFINE, (1, slant, -slant * H / 2, 0, 1, 0), Image.BICUBIC)
    m = m.filter(ImageFilter.GaussianBlur(SS * 0.9))
    img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    if outline:
        o = m.filter(ImageFilter.MaxFilter(SS * 3 + 1)).filter(ImageFilter.GaussianBlur(SS))
        img.paste(Image.new("RGBA", (W, H), outline + (255,)), (0, 0), o)
    img.paste(Image.new("RGBA", (W, H), col + (255,)), (0, 0), m)
    return img.resize((256, 128), Image.LANCZOS)


def doodle_tsf(seed=1):
    """A kid's crude TSF in marker: boxy body, a head with a fin, long legs, a gun, a speed line or two."""
    W, H = 256 * SS, 128 * SS
    m = Image.new("L", (W, H), 0)
    d = ImageDraw.Draw(m)
    s = SS * 3
    cx, cy = W * 0.34, H * 0.46
    def ln(pts):
        d.line([(cx + x * H, cy + y * H) for x, y in pts], fill=255, width=s, joint="curve")
    ln([(-0.09, -0.16), (0.09, -0.16), (0.11, 0.1), (-0.11, 0.1), (-0.09, -0.16)])  # torso
    ln([(-0.05, -0.16), (-0.05, -0.27), (0.05, -0.27), (0.05, -0.16)])  # head
    ln([(0.0, -0.27), (0.03, -0.38)])  # the fin
    ln([(-0.11, -0.13), (-0.2, -0.1), (-0.22, 0.04), (-0.2, 0.12)])  # shoulder block, arm
    ln([(-0.15, -0.14), (-0.27, -0.2), (-0.31, -0.1), (-0.2, -0.06)])  # a jump unit
    ln([(0.11, -0.12), (0.22, -0.04), (0.42, -0.06)])  # gun arm, the gun
    ln([(0.3, -0.09), (0.44, -0.09), (0.44, -0.03), (0.3, -0.03)])
    ln([(-0.06, 0.1), (-0.1, 0.3), (-0.14, 0.42), (-0.06, 0.42)])  # legs
    ln([(0.06, 0.1), (0.1, 0.3), (0.13, 0.42), (0.21, 0.42)])
    for y in (-0.12, -0.02, 0.08):
        ln([(-0.5, y), (-0.36, y)])
    fs = ImageFont.truetype(font_path(True), int(H * 0.17))
    d.text((W * 0.55, H * 0.68), "ガンバレ!", font=fs, fill=255)
    m = m.filter(ImageFilter.GaussianBlur(SS * 0.6))
    img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    img.paste(Image.new("RGBA", (W, H), (30, 60, 150, 255)), (0, 0), m)
    return img.resize((256, 128), Image.LANCZOS)


def smiley():
    W, H = 256 * SS, 128 * SS
    m = Image.new("L", (W, H), 0)
    d = ImageDraw.Draw(m)
    r = H * 0.36
    cx, cy = W * 0.5, H * 0.5
    d.ellipse([cx - r, cy - r, cx + r, cy + r], outline=255, width=SS * 5)
    d.ellipse([cx - r * 0.42, cy - r * 0.38, cx - r * 0.22, cy - r * 0.05], fill=255)
    d.ellipse([cx + r * 0.22, cy - r * 0.38, cx + r * 0.42, cy - r * 0.05], fill=255)
    d.arc([cx - r * 0.55, cy - r * 0.45, cx + r * 0.55, cy + r * 0.6], 25, 155, fill=255, width=SS * 5)
    m = m.filter(ImageFilter.GaussianBlur(SS))
    img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    img.paste(Image.new("RGBA", (W, H), (230, 190, 30, 255)), (0, 0), m)
    return img.resize((256, 128), Image.LANCZOS)


def heart_names():
    W, H = 256 * SS, 128 * SS
    m = Image.new("L", (W, H), 0)
    d = ImageDraw.Draw(m)
    cx, cy, r = W * 0.5, H * 0.48, H * 0.4
    pts = []
    for k in range(64):
        t = k / 64 * math.tau
        x = 16 * math.sin(t) ** 3
        y = -(13 * math.cos(t) - 5 * math.cos(2 * t) - 2 * math.cos(3 * t) - math.cos(4 * t))
        pts.append((cx + x / 17 * r * 1.2, cy + y / 17 * r))
    d.line(pts + [pts[0]], fill=255, width=SS * 4)
    f = ImageFont.truetype(font_path(True), int(H * 0.16))
    t = "ケン + ユミ"
    d.text((cx - f.getlength(t) / 2, cy - H * 0.16), t, font=f, fill=255)
    m = m.filter(ImageFilter.GaussianBlur(SS * 0.7))
    img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    img.paste(Image.new("RGBA", (W, H), (200, 40, 60, 255)), (0, 0), m)
    return img.resize((256, 128), Image.LANCZOS)


def main():
    out = Image.new("RGBA", (1024, 512), (0, 0, 0, 0))
    for i, ch in enumerate(GLYPHS):
        out.paste(glyph(ch), (i * 64, 0))
    tags = [
        spray("夜露死苦", (20, 20, 22), 0.62, seed=1, slant=0.12),
        spray("潮見連合", (190, 30, 30), 0.58, outline=(20, 20, 20), seed=2, slant=-0.08),
        spray("参上", (30, 30, 30), 0.7, seed=3, sub="'98 夏", slant=0.1),
        doodle_tsf(),
        spray("ありがとう 衛士さん", (240, 240, 235), 0.34, outline=(30, 70, 160), seed=5, drips=False),
        spray("KAZ", (40, 140, 60), 0.72, outline=(240, 240, 240), seed=6, slant=0.18),
        heart_names(),
        spray("喧嘩上等", (25, 25, 30), 0.55, seed=8, slant=-0.12),
        smiley(),
        spray("SURF", (40, 90, 190), 0.66, outline=(250, 220, 40), seed=10, slant=0.15),
        spray("負けるな潮見", (180, 30, 30), 0.42, seed=11, drips=True),
        spray("HIRO", (230, 230, 230), 0.66, outline=(150, 30, 120), seed=12, slant=0.2),
    ]
    for i, t in enumerate(tags):
        out.paste(t, ((i % 4) * 256, 128 + (i // 4) * 128))
    out.save(OUT)
    print("wrote", os.path.normpath(OUT))


if __name__ == "__main__":
    main()
