import os
import numpy as np
from PIL import Image, ImageFilter, ImageDraw, ImageFont
HERE = os.path.dirname(os.path.abspath(__file__))
src = open(os.path.join(HERE, "hive_short.py"), encoding="utf-8").read()
exec(src[:src.index("START, END, DEATH")])
ART = os.path.join(P, "deliverables", "youtube", "videos", "culling_the_line", "art", "ace_sweeping_dead_beta.png")
BG = os.path.join(HERE, "cull", os.environ.get("BGF", "bg470.png"))

def key(path):
    a = np.asarray(Image.open(path).convert("RGB")).astype(np.float32) / 255
    mag = np.minimum(a[..., 0], a[..., 2]) - a[..., 1]
    al = np.clip(1 - (mag - 0.12) / 0.3, 0, 1)
    al = np.asarray(Image.fromarray((al * 255).astype(np.uint8)).filter(ImageFilter.MinFilter(3))).astype(np.float32) / 255
    rgb = a.copy()
    edge = al < 0.98
    hi = np.minimum(rgb[..., 0], rgb[..., 2])
    spill = edge & (hi > rgb[..., 1])
    rgb[..., 0] = np.where(spill, np.maximum(rgb[..., 1], rgb[..., 0] - (hi - rgb[..., 1])), rgb[..., 0])
    rgb[..., 2] = np.where(spill, np.maximum(rgb[..., 1], rgb[..., 2] - (hi - rgb[..., 1])), rgb[..., 2])
    c = Image.fromarray((np.dstack([rgb, al]).clip(0, 1) * 255).astype(np.uint8), "RGBA")
    return c.crop(c.getbbox())

def serif_line(layer, cx, cy, size, gap=5):
    f = ImageFont.truetype(SERIF, size)
    for shadow in (True, False):
        tgt = Image.new("RGBA", layer.size, (0, 0, 0, 0)) if shadow else layer
        d = ImageDraw.Draw(tgt)
        chars = [(c, col) for t, col in (("NEVER ", WHITE), ("DIE", RED), (" IN VAIN", WHITE)) for c in t]
        tot = sum(d.textlength(c, font=f) for c, _ in chars) + gap * (len(chars) - 1)
        x = cx - tot / 2
        for c, col in chars:
            if shadow:
                d.text((x, cy), c, font=f, fill=(0, 0, 0, 235), anchor="lm", stroke_width=6, stroke_fill=(0, 0, 0, 235))
            else:
                d.text((x, cy), c, font=f, fill=col, anchor="lm")
            x += d.textlength(c, font=f) + gap
        if shadow:
            layer.alpha_composite(tgt.filter(ImageFilter.GaussianBlur(8)))

def grad(size, stops):
    w, h = size
    g = Image.new("L", (1, h))
    for y in range(h):
        g.putpixel((0, y), min(240, int(sum(a * max(0.0, 1 - abs(y - c) / r) for c, r, a in stops))))
    return Image.merge("RGBA", [Image.new("L", size, 0)] * 3 + [g.resize(size)])

def place(bg, cut, h, cx, foot):
    c = cut.resize((round(cut.width * h / cut.height), h), Image.LANCZOS)
    x, y = round(cx - c.width / 2), foot - h
    sh = Image.new("RGBA", bg.size, (0, 0, 0, 0))
    sh.paste((0, 0, 0, 200), (x, y), c.getchannel("A").filter(ImageFilter.MaxFilter(11)))
    bg.alpha_composite(sh.filter(ImageFilter.GaussianBlur(16)))
    bg.alpha_composite(c, (x, y))

cut = key(ART)
OUT_V = os.path.join(P, "deliverables", "youtube", "videos", "culling_the_line")
OUT_S = os.path.join(P, "deliverables", "youtube", "shorts", "culling_the_line")
os.makedirs(OUT_S, exist_ok=True)
frame = Image.open(BG).convert("RGBA").filter(ImageFilter.GaussianBlur(6))

# landscape 1280x720 (video): nothing in the bottom-right corner (the duration badge)
L = frame.resize((1280, 720), Image.LANCZOS)
L.alpha_composite(grad((1280, 720), [(40, 170, 200), (720, 170, 190)]))
place(L, cut, 465, 640, 648)
t = Image.new("RGBA", L.size, (0, 0, 0, 0))
shadowed(t, (640, 62), "CULLING OPERATION: THE LINE", font(80), WHITE, blur=10, spread=6)
shadowed(t, (640, 145), "LIVE GAMEPLAY \u00b7 FULL MISSION", font(46, 700, 80), AMBER, blur=8, spread=5)
L.alpha_composite(t)
serif_line(L, 390, 680, 48)
shadowed(L, (870, 682), "free Muv-Luv fan game", font(32, 600, 85), GREY, blur=5, spread=3)
L.convert("RGB").save(os.path.join(OUT_V, "culling_the_line_thumbnail.png"), optimize=True)

# vertical 1080x1920 (Short): everything inside the 4:5 safe zone, y 300-1620
V = frame.crop((700, 0, 1510, 1440)).resize((1080, 1920), Image.LANCZOS)
V.alpha_composite(grad((1080, 1920), [(420, 260, 210), (1520, 220, 200), (0, 300, 240), (1920, 300, 240)]))
place(V, cut, 700, 540, 1400)
t = Image.new("RGBA", V.size, (0, 0, 0, 0))
shadowed(t, (540, 380), "CULLING", font(150), WHITE, blur=12, spread=8)
shadowed(t, (540, 515), "OPERATION", font(150), WHITE, blur=12, spread=8)
shadowed(t, (540, 620), "LIVE GAMEPLAY \u00b7 NOTHING SCRIPTED", font(56, 700, 80), AMBER, blur=8, spread=5)
V.alpha_composite(t)
serif_line(V, 540, 1500, 84)
shadowed(V, (540, 1585), "free Muv-Luv fan game", font(48, 600, 85), GREY, blur=6, spread=4)
V.convert("RGB").save(os.path.join(OUT_S, "culling_the_line_thumbnail.png"), optimize=True)
prev = Image.new("RGB", (1180, 960), "white")
prev.paste(L.convert("RGB").resize((640, 360)), (0, 0))
vs = V.convert("RGB").resize((540, 960)); prev.paste(vs, (640, 0))
d = ImageDraw.Draw(prev); d.rectangle((640, 142, 1179, 817), outline=(255, 0, 0), width=3)
prev.save(os.path.join(HERE, "cull", "thumbs.jpg"))
