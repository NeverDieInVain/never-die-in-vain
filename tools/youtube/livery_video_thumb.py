"""Livery system video thumbnail (1280x720): the in-engine five-TSF lineup (tools/thumb_livery.tscn) right, the text left; nothing in the
bottom-right corner (YouTube's duration badge)."""
import os
import numpy as np
from PIL import Image, ImageFilter, ImageDraw, ImageFont
HERE = os.path.dirname(os.path.abspath(__file__))
h = open(os.path.join(HERE, "hive_short.py"), encoding="utf-8").read()
exec(h[:h.index("START, END, DEATH")])
src = open(os.path.join(P, "tools", "youtube", "thumbs_both_template.py"), encoding="utf-8").read()
exec(src[src.index("def serif_line"):src.index("def place")])
cut = Image.open(os.path.join(P, "deliverables", "youtube", "shorts", "livery_system", "art", "render_lineup_alpha.png")).convert("RGBA")
cut = cut.crop(cut.getbbox())
Wd, Ht = 1280, 720
yy, xx = np.mgrid[0:Ht, 0:Wd].astype(np.float32)
k = np.clip(yy / 650, 0, 1)[..., None]
bg = np.array([14, 18, 30], np.float32) * (1 - k) + np.array([34, 42, 62], np.float32) * k
bg = bg + np.exp(-(((xx - 880) / 380) ** 2 + ((yy - 400) / 260) ** 2))[..., None] * np.array([60, 78, 110], np.float32)
bg[yy > 655] *= 0.55
V = Image.fromarray(bg.clip(0, 255).astype(np.uint8)).convert("RGBA")
hgt = 600
c = cut.resize((round(cut.width * hgt / cut.height), hgt), Image.LANCZOS)
x, foot = 880 - c.width // 2, 660
sh = Image.new("RGBA", V.size, (0, 0, 0, 0))
ImageDraw.Draw(sh).ellipse((x + 10, foot - 22, x + c.width - 10, foot + 22), fill=(0, 0, 0, 170))
V.alpha_composite(sh.filter(ImageFilter.GaussianBlur(10)))
V.alpha_composite(c, (x, foot - hgt))
t = Image.new("RGBA", V.size, (0, 0, 0, 0))
shadowed(t, (255, 210), "LIVERY", font(130), WHITE, blur=12, spread=8)
shadowed(t, (255, 330), "SYSTEM", font(130), WHITE, blur=12, spread=8)
shadowed(t, (255, 420), "TSF HANGAR", font(46, 700, 80), AMBER, blur=8, spread=5)
shadowed(t, (255, 470), "PAINT AND LOADOUT", font(46, 700, 80), AMBER, blur=8, spread=5)
V.alpha_composite(t)
serif_line(V, 255, 600, 40, gap=3)
shadowed(V, (255, 648), "free Muv-Luv fan game", font(30, 600, 85), GREY, blur=5, spread=3)
V.convert("RGB").save(os.path.join(P, "deliverables", "youtube", "videos", "livery_system", "livery_system_thumbnail.png"), optimize=True)
