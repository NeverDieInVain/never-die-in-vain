"""THE FUNERAL GROUND'S TEXTURES (2026-11-06, the Developer: "create a suitable outdoor area"): Sunburst's flat-on surfaces
(docs/art/funeral/tex_*.png) cut to the kit's hard pixels (tools/iso/kit_tex.py's snap) at PX_M texels a metre (the
ground is seen further out than a room: the room's 64 would shimmer), the props' raw textures the same as kit_tex.py's
(tools/iso/_raw/funeral_*), the paint lines and the chain-link made here.

    python tools/iso/funeral_tex.py   -> assets/funeral/tex/<name>.png, assets/iso/tex/prop_funeral_*.png
"""
import glob
import os
import sys

from PIL import Image, ImageDraw

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from kit_tex import snap  # noqa: E402

SRC = os.path.join(ROOT, "docs", "art", "funeral")
OUT = os.path.join(ROOT, "assets", "funeral", "tex")
PROPS = os.path.join(ROOT, "assets", "iso", "tex")
PX_M = 40
## name: metres a tile (tools/blender/funeral_ground.py's)
TILES = {"apron": 8.0, "strip": 6.0, "grass": 8.0, "kerb": 4.0, "road": 8.0}
os.makedirs(OUT, exist_ok=True)
for n, m in TILES.items():
    px = int(m * PX_M)
    im = Image.open(os.path.join(SRC, "tex_%s.png" % n)).convert("RGBA").resize((px, px), Image.Resampling.LANCZOS)
    snap(im, 24).save(os.path.join(OUT, n + ".png"))

# the painted yellow line: the strip's own grain under worn paint
st = Image.open(os.path.join(OUT, "strip.png")).convert("RGB").resize((64, 64), Image.Resampling.NEAREST)
out = Image.new("RGB", st.size)
for y in range(64):
    for x in range(64):
        r, g, b = st.getpixel((x, y))
        k = (r + g + b) / (3.0 * 90.0)
        out.putpixel((x, y), (min(255, int(196 * k)), min(255, int(146 * k)), min(255, int(42 * k))))
snap(out.convert("RGBA"), 12).save(os.path.join(OUT, "paint.png"))

# the chain-link: 2 m of diamond mesh, cut out by its alpha
W, H = 128, 128
f = Image.new("RGBA", (W, H), (0, 0, 0, 0))
d = ImageDraw.Draw(f)
wire = (58, 62, 70, 255)
step = 16
for k in range(-H, W + H, step):
    d.line([(k, 0), (k + H, H)], fill=wire, width=1)
    d.line([(k, H), (k + H, 0)], fill=wire, width=1)
f.save(os.path.join(OUT, "fence.png"))

for p in sorted(glob.glob(os.path.join(ROOT, "tools", "iso", "_raw", "funeral_*.png"))):
    im = Image.open(p).convert("RGBA")
    if "coffin" in p:  # (the flag's red disc, a tiny share of the atlas: held out of the colour cut, which lost it to the wood's brown)
        q = snap(im, 32).convert("RGBA")
        a, b = im.load(), q.load()
        for y in range(im.height):
            for x in range(im.width):
                r, g, bl, al = a[x, y]
                if r > 110 and r > g * 2.2 and bl > g * 0.7:
                    b[x, y] = (182, 22, 26, al)
        q.save(os.path.join(PROPS, "prop_" + os.path.basename(p)))
        continue
    snap(im, 32).save(os.path.join(PROPS, "prop_" + os.path.basename(p)))
print("FUNERAL TEX", sorted(os.listdir(OUT)))
