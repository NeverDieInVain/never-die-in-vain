"""F-15 Culling Operation Short thumbnail: the in-engine F-15 from the front (tools/thumb_f15.tscn), shrunk onto a studio backdrop so the text fits the Shorts safe zone (y 300-1620)."""
import os
import numpy as np
from PIL import Image, ImageFilter, ImageDraw, ImageFont
HERE = os.path.dirname(os.path.abspath(__file__))
h = open(os.path.join(os.environ.get("HIVE_DIR", HERE), "hive_short.py"), encoding="utf-8").read()
exec(h[:h.index("START, END, DEATH")])
src = open(os.path.join(P, "tools", "youtube", "thumbs_both_template.py"), encoding="utf-8").read()
exec(src[src.index("def serif_line"):src.index("def place")])
A = os.path.join(P, "deliverables", "youtube", "shorts", "f15_culling_op")
K = 0.85
raw = Image.open(os.path.join(A, "art", "render_f15_alpha.png")).convert("RGBA")
raw = raw.resize((int(1080 * K), int(1920 * K)), Image.LANCZOS)
cut = Image.new("RGBA", (1080, 1920), (0, 0, 0, 0))
cut.alpha_composite(raw, (int((1080 - raw.width) / 2), 116))
Wd, Ht = 1080, 1920
yy, xx = np.mgrid[0:Ht, 0:Wd].astype(np.float32)
top, bot = np.array([14, 18, 30], np.float32), np.array([34, 42, 62], np.float32)
k = np.clip(yy / 1250, 0, 1)[..., None]
bg = top * (1 - k) + bot * k
glow = np.exp(-(((xx - 540) / 520) ** 2 + ((yy - 1000) / 460) ** 2))[..., None]
bg = bg + glow * np.array([60, 78, 110], np.float32)
floor = yy > 1395
bg[floor] = (bg[floor] * 0.55)
V = Image.fromarray(bg.clip(0, 255).astype(np.uint8)).convert("RGBA")
sh = Image.new("RGBA", V.size, (0, 0, 0, 0))
ImageDraw.Draw(sh).ellipse((200, 1440, 880, 1500), fill=(0, 0, 0, 170))
V.alpha_composite(sh.filter(ImageFilter.GaussianBlur(14)))
V.alpha_composite(cut)
t = Image.new("RGBA", V.size, (0, 0, 0, 0))
shadowed(t, (540, 350), "F-15", font(150), WHITE, blur=12, spread=8)
shadowed(t, (540, 470), "TYPE 89", font(150), WHITE, blur=12, spread=8)
shadowed(t, (540, 560), "CULLING OPERATION", font(56, 700, 80), AMBER, blur=8, spread=5)
V.alpha_composite(t)
serif_line(V, 540, 1530, 80)
shadowed(V, (540, 1598), "free Muv-Luv fan game", font(48, 600, 85), GREY, blur=6, spread=4)
V.convert("RGB").save(os.path.join(A, "f15_culling_op_thumbnail.png"), optimize=True)
p = V.convert("RGB").resize((540, 960))
ImageDraw.Draw(p).rectangle((0, 142, 539, 817), outline=(255, 0, 0), width=2)
p.save(os.path.join(HERE, "f15", "thumb_prev.jpg"))
