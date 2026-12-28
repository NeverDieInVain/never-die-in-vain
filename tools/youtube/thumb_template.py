import os
import numpy as np
from PIL import Image, ImageFilter, ImageDraw, ImageFont
HERE = os.path.dirname(os.path.abspath(__file__))
src = open(os.path.join(HERE, "hive_short.py"), encoding="utf-8").read()
exec(src[:src.index("START, END, DEATH")])
OUTD = P + r"\deliverables\youtube\shorts\laserjagd_close_quarters"
bg = Image.open(os.path.join(HERE, "cd", "pad.png")).convert("RGBA")
art = Image.open(os.path.join(OUTD, "art", "ace_kagari_back_to_back.png")).convert("RGB")
a = np.asarray(art).astype(np.float32) / 255
mag = np.minimum(a[..., 0], a[..., 2]) - a[..., 1]
alpha = np.clip(1 - (mag - 0.12) / 0.3, 0, 1)
m = Image.fromarray((alpha * 255).astype(np.uint8)).filter(ImageFilter.MinFilter(3))
al = np.asarray(m).astype(np.float32) / 255
rgb = a.copy()
edge = (al < 0.98)[..., None]
lim = np.minimum(rgb[..., 0:1], rgb[..., 2:3])
rgb[..., 0:1] = np.where(edge & (rgb[..., 0:1] > rgb[..., 1:2]) & (rgb[..., 2:3] > rgb[..., 1:2]), np.maximum(rgb[..., 1:2], rgb[..., 0:1] - (lim - rgb[..., 1:2])), rgb[..., 0:1])
rgb[..., 2:3] = np.where(edge & (rgb[..., 2:3] > rgb[..., 1:2]), np.minimum(rgb[..., 2:3], rgb[..., 1:2] + 0.05), rgb[..., 2:3])
cut = Image.fromarray(np.dstack([rgb, al]).clip(0, 1).__mul__(255).astype(np.uint8), "RGBA")
cut = cut.resize((1080, 1620), Image.LANCZOS)
g = Image.new("L", (1, H))
for y in range(H): g.putpixel((0, y), min(235, int(200 * max(0, 1 - max(0, y - 300) / 320)) + int(230 * max(0, (y - 1330) / 330))))
bg.alpha_composite(Image.merge("RGBA", [Image.new("L", (W, H), 0)] * 3 + [g.resize((W, H))]))
bg.paste((0, 0, 0, 255), (0, 1850, W, H))  # (the frame's DEBUG SCENE line, bottom)
sh = Image.new("RGBA", (W, H), (0, 0, 0, 0))
sh.paste((0, 0, 0, 190), (0, 430), cut.getchannel("A").filter(ImageFilter.MaxFilter(9)))
if not os.environ.get("BLANK"):  # (BLANK=1: the F-4J alone, a blank for the Developer to draw on, 2026-12-01)
    bg.alpha_composite(sh.filter(ImageFilter.GaussianBlur(18)))
    bg.alpha_composite(cut, (0, 430))
t = Image.new("RGBA", (W, H), (0, 0, 0, 0))
shadowed(t, (W / 2, 385), "LASERJAGD", font(150), WHITE, blur=12, spread=8)
shadowed(t, (W / 2, 500), "LIVE GAMEPLAY \u00b7 NOTHING SCRIPTED", font(64, 700, 80), AMBER, blur=10, spread=6)
f = ImageFont.truetype(SERIF, 84)
for shadow in (True, False):
    tgt = Image.new("RGBA", (W, H), (0, 0, 0, 0)) if shadow else t
    d = ImageDraw.Draw(tgt)
    chars = [(c, col) for txt, col in (("NEVER ", WHITE), ("DIE", RED), (" IN VAIN", WHITE)) for c in txt]
    tot = sum(d.textlength(c, font=f) for c, _ in chars) + 5 * (len(chars) - 1)
    x = W / 2 - tot / 2
    for c, col in chars:
        if shadow:
            d.text((x, 1500), c, font=f, fill=(0, 0, 0, 235), anchor="lm", stroke_width=6, stroke_fill=(0, 0, 0, 235))
        else:
            d.text((x, 1500), c, font=f, fill=col, anchor="lm")
        x += d.textlength(c, font=f) + 5
    if shadow:
        t.alpha_composite(tgt.filter(ImageFilter.GaussianBlur(8)))
shadowed(t, (W / 2, 1585), "free Muv-Luv fan game", font(48, 600, 85), GREY, blur=6, spread=4)
bg.alpha_composite(t)
bg.convert("RGB").save(os.path.join(OUTD, "laserjagd_close_quarters_thumbnail.png"), optimize=True)
bg.convert("RGB").resize((540, 960)).save(os.path.join(HERE, "cd", "th.jpg"))
