"""SEAWALL Defence Short thumbnail: the in-engine render (tools/thumb_seawall.tscn) with the clip's overcast sky and the text."""
import os
import numpy as np
from PIL import Image, ImageFilter, ImageDraw, ImageFont
HERE = os.path.dirname(os.path.abspath(__file__))
h = open(os.path.join(HERE, "hive_short.py"), encoding="utf-8").read()
exec(h[:h.index("START, END, DEATH")])
src = open(os.path.join(P, "tools", "youtube", "thumbs_both_template.py"), encoding="utf-8").read()
exec(src[src.index("def serif_line"):src.index("def place")])
A = os.path.join(P, "deliverables", "youtube", "shorts", "seawall_defence")
base = Image.open(os.path.join(A, "art", "render_wall_trio.png")).convert("RGBA")
cut = Image.open(os.path.join(A, "art", "render_wall_trio_alpha.png")).convert("RGBA")
fr = Image.open(os.path.join(HERE, "sw", "f22.png")).convert("RGB")  # the clip at 22 s: sun rays, mountains, the sea
WT = 1308  # the wall top in the render
sky = fr.crop((1640, 90, 2320, 400)).resize((1080, 492), Image.LANCZOS).filter(ImageFilter.GaussianBlur(1.2))
top = np.asarray(sky)[:6].reshape(-1, 3).mean(0)
g = np.zeros((WT, 1080, 3), np.float32)
for y in range(WT):
    g[y] = top * (0.6 + 0.4 * y / WT)
bg = Image.fromarray(g.clip(0, 255).astype(np.uint8)).convert("RGBA")
m = Image.new("L", (1, 492))
for y in range(492):
    m.putpixel((0, y), int(255 * min(1, y / 140)))
skyA = sky.convert("RGBA")
skyA.putalpha(m.resize((1080, 492)))
bg.alpha_composite(skyA, (0, WT - 492))
V = base.copy()
V.paste(bg.convert("RGB"), (0, 0))
V.alpha_composite(cut)
V.alpha_composite(grad((1080, 1920), [(470, 300, 170), (1540, 200, 170), (0, 280, 200), (1920, 330, 230)]))
t = Image.new("RGBA", V.size, (0, 0, 0, 0))
shadowed(t, (540, 385), "SEAWALL", font(160), WHITE, blur=12, spread=8)
shadowed(t, (540, 530), "DEFENCE", font(160), WHITE, blur=12, spread=8)
shadowed(t, (540, 640), "EARLY PREVIEW", font(62, 700, 80), AMBER, blur=8, spread=5)
shadowed(t, (540, 712), "live gameplay · nothing scripted", font(44, 600, 85), WHITE, blur=7, spread=4)
V.alpha_composite(t)
serif_line(V, 540, 1500, 84)
shadowed(V, (540, 1585), "free Muv-Luv fan game", font(48, 600, 85), GREY, blur=6, spread=4)
V.convert("RGB").save(os.path.join(A, "seawall_defence_thumbnail.png"), optimize=True)
p = V.convert("RGB").resize((540, 960))
ImageDraw.Draw(p).rectangle((0, 142, 539, 817), outline=(255, 0, 0), width=2)
p.save(os.path.join(HERE, "sw", "thumb_prev.jpg"))
