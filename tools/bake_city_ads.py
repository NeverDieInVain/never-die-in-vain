"""Bake assets/buildings/ads.png: THE CITY'S DECOR (the Developer 2026-11-12: "add some other cheap decor that doesnt cost
performance, like billboards"), read by shaders/building.gdshaderinc (the "ads" sampler).

1024 x 512 RGBA:
  left half   8 billboards, 256 x 128 each (2 columns, 4 rows): fictional 1998 adverts and notices (no real brands)
  right half 16 vertical signs (tategaki), 64 x 256 each (8 columns, 2 rows): the boards hung off a shop's or a block's corner

Needs Pillow and a Japanese system font (Yu Gothic / MS Gothic, Windows). Run: python tools/bake_city_ads.py
"""
import os
from PIL import Image, ImageDraw, ImageFont

OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "buildings", "ads.png")
SS = 4  # supersampling


def font(bold=True):
    for f in (("YuGothB.ttc", "msgothic.ttc") if bold else ("YuGothM.ttc", "msgothic.ttc")):
        p = os.path.join(os.environ.get("WINDIR", "C:/Windows"), "Fonts", f)
        if os.path.exists(p):
            return p
    raise SystemExit("no Japanese system font found (Yu Gothic / MS Gothic)")


def fit(d, text, path, max_w, size):
    f = ImageFont.truetype(path, size)
    while f.getlength(text) > max_w and size > 8:
        size -= 2
        f = ImageFont.truetype(path, size)
    return f


def centred(d, cx, y, text, f, fill):
    d.text((cx - f.getlength(text) / 2, y), text, font=f, fill=fill)


# (main line, sub line, background, main colour, sub colour, graphic)
BILLBOARDS = [
    ("潮見銀行", "あなたの街の銀行です", (24, 70, 140), (255, 255, 255), (200, 220, 250), "stripes"),
    ("パチンコ 大当", "新台入替 朝10時開店", (210, 30, 40), (255, 236, 60), (255, 255, 255), "burst"),
    ("カラオケ 潮騒", "全室完備 深夜営業", (90, 40, 140), (255, 210, 240), (240, 230, 255), "notes"),
    ("学習塾 明星", "合格への近道", (240, 236, 220), (20, 60, 130), (180, 40, 30), "star"),
    ("ラーメン 一番", "この先 200m", (240, 200, 40), (160, 20, 20), (60, 40, 20), "bowl"),
    ("潮見百貨店", "夏の大売出し", (250, 250, 246), (180, 30, 40), (40, 40, 40), "stripes"),
    ("避難所", "市民シェルター → 300m", (250, 210, 30), (20, 20, 20), (20, 20, 20), "arrow"),
    ("帝国軍 衛士募集", "君の力が国を守る", (40, 60, 50), (240, 240, 230), (220, 200, 120), "sun"),
]

VERTICAL = [
    ("スナック", (60, 20, 50), (255, 200, 230)), ("歯科医院", (250, 250, 250), (20, 80, 160)),
    ("麻雀", (20, 90, 50), (255, 255, 255)), ("ホテル", (30, 30, 60), (250, 220, 120)),
    ("くすり", (250, 250, 250), (200, 30, 30)), ("居酒屋", (150, 30, 20), (255, 240, 220)),
    ("質", (20, 20, 20), (250, 250, 250)), ("不動産", (230, 230, 220), (30, 60, 120)),
    ("喫茶", (90, 60, 40), (250, 236, 200)), ("焼肉", (30, 30, 30), (255, 120, 40)),
    ("寿司", (240, 236, 220), (30, 30, 30)), ("美容室", (255, 230, 240), (180, 40, 100)),
    ("診療所", (250, 250, 250), (30, 120, 60)), ("酒", (30, 60, 120), (255, 255, 255)),
    ("洋品店", (230, 200, 80), (60, 30, 20)), ("ゲーム", (20, 20, 20), (90, 230, 120)),
]


def graphic(d, kind, w, h, col):
    c = tuple(int(v * 0.85) for v in col)
    if kind == "stripes":
        for k in range(4):
            d.rectangle([0, h - (k + 1) * h // 14, w, h - k * h // 14 - h // 28], fill=c if k % 2 == 0 else col)
    elif kind == "burst":
        for k in range(18):
            import math
            a = k / 18 * math.tau
            d.polygon([(w * 0.12, h * 0.5), (w * 0.12 + math.cos(a) * h, h * 0.5 + math.sin(a) * h),
                       (w * 0.12 + math.cos(a + 0.12) * h, h * 0.5 + math.sin(a + 0.12) * h)], fill=(240, 60, 60))
    elif kind == "notes":
        for k, x in enumerate((0.08, 0.86)):
            d.ellipse([w * x, h * 0.6, w * x + h * 0.14, h * 0.72], fill=(255, 200, 240))
            d.rectangle([w * x + h * 0.11, h * 0.25, w * x + h * 0.14, h * 0.66], fill=(255, 200, 240))
    elif kind == "star":
        d.regular_polygon((w * 0.1, h * 0.5, h * 0.22), 5, fill=(220, 170, 30))
    elif kind == "bowl":
        d.chord([w * 0.03, h * 0.35, w * 0.2, h * 0.8], 0, 180, fill=(160, 20, 20))
    elif kind == "arrow":
        for k in range(0, w, h // 3):
            d.polygon([(k, h), (k + h // 6, h), (k + h // 3, h * 0.82), (k + h // 6, h * 0.82)], fill=(20, 20, 20))
    elif kind == "sun":
        d.ellipse([w * 0.78, h * 0.15, w * 0.78 + h * 0.5, h * 0.65], fill=(200, 40, 40))


def billboard(text, sub, bg, fg, sc, kind):
    W, H = 256 * SS, 128 * SS
    im = Image.new("RGBA", (W, H), bg + (255,))
    d = ImageDraw.Draw(im)
    graphic(d, kind, W, H, bg)
    fb = fit(d, text, font(True), W * 0.78, int(H * 0.42))
    fs = fit(d, sub, font(False), W * 0.8, int(H * 0.16))
    centred(d, W / 2, H * 0.14, text, fb, fg + (255,))
    centred(d, W / 2, H * 0.66, sub, fs, sc + (255,))
    d.rectangle([0, 0, W - 1, H - 1], outline=(30, 30, 30, 255), width=SS * 3)
    return im.resize((256, 128), Image.LANCZOS)


def vertical(text, bg, fg):
    W, H = 64 * SS, 256 * SS
    im = Image.new("RGBA", (W, H), bg + (255,))
    d = ImageDraw.Draw(im)
    n = len(text)
    size = min(int(W * 0.8), int(H * 0.86 / n))
    f = ImageFont.truetype(font(True), size)
    y0 = (H - size * n) / 2
    for i, ch in enumerate(text):
        centred(d, W / 2, y0 + i * size - f.getbbox(ch)[1] * 0.5, ch, f, fg + (255,))
    d.rectangle([0, 0, W - 1, H - 1], outline=(25, 25, 25, 255), width=SS * 2)
    return im.resize((64, 256), Image.LANCZOS)


def main():
    out = Image.new("RGBA", (1024, 512), (0, 0, 0, 0))
    for i, b in enumerate(BILLBOARDS):
        out.paste(billboard(*b), ((i % 2) * 256, (i // 2) * 128))
    for i, v in enumerate(VERTICAL):
        out.paste(vertical(*v), (512 + (i % 8) * 64, (i // 8) * 256))
    out.save(OUT)
    print("wrote", os.path.normpath(OUT))


if __name__ == "__main__":
    main()
