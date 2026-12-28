"""Livery system Short thumbnail: the in-engine lineup (tools/thumb_livery.tscn) on a clean studio backdrop, with the text."""
import os
import numpy as np
from PIL import Image, ImageFilter, ImageDraw, ImageFont
HERE = os.path.dirname(os.path.abspath(__file__))
h = open(os.path.join(HERE, "hive_short.py"), encoding="utf-8").read()
exec(h[:h.index("START, END, DEATH")])
src = open(os.path.join(P, "tools", "youtube", "thumbs_both_template.py"), encoding="utf-8").read()
exec(src[src.index("def serif_line"):src.index("def place")])
A = os.path.join(P, "deliverables", "youtube", "shorts", "livery_system")
cut = Image.open(os.path.join(A, "art", "render_lineup_alpha.png")).convert("RGBA")
Wd, Ht = 1080, 1920
yy, xx = np.mgrid[0:Ht, 0:Wd].astype(np.float32)
top, bot = np.array([14, 18, 30], np.float32), np.array([34, 42, 62], np.float32)
k = np.clip(yy / 1250, 0, 1)[..., None]
bg = top * (1 - k) + bot * k
glow = np.exp(-(((xx - 540) / 520) ** 2 + ((yy - 1060) / 420) ** 2))[..., None]
bg = bg + glow * np.array([60, 78, 110], np.float32)
floor = yy > 1440
bg[floor] = (bg[floor] * 0.55)
V = Image.fromarray(bg.clip(0, 255).astype(np.uint8)).convert("RGBA")
sh = Image.new("RGBA", V.size, (0, 0, 0, 0))
ImageDraw.Draw(sh).ellipse((60, 1405, 1020, 1475), fill=(0, 0, 0, 170))
V.alpha_composite(sh.filter(ImageFilter.GaussianBlur(14)))
V.alpha_composite(cut)
t = Image.new("RGBA", V.size, (0, 0, 0, 0))
shadowed(t, (540, 385), "LIVERY", font(170), WHITE, blur=12, spread=8)
shadowed(t, (540, 535), "SYSTEM", font(170), WHITE, blur=12, spread=8)
shadowed(t, (540, 648), "TSF HANGAR · PAINT AND LOADOUT", font(54, 700, 80), AMBER, blur=8, spread=5)
V.alpha_composite(t)
serif_line(V, 540, 1525, 84)
shadowed(V, (540, 1600), "free Muv-Luv fan game", font(48, 600, 85), GREY, blur=6, spread=4)
V.convert("RGB").save(os.path.join(A, "livery_system_thumbnail.png"), optimize=True)
p = V.convert("RGB").resize((540, 960))
ImageDraw.Draw(p).rectangle((0, 142, 539, 817), outline=(255, 0, 0), width=2)
p.save(os.path.join(HERE, "lv", "thumb_prev.jpg"))
