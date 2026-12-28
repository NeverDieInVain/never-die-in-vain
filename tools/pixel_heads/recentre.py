"""RECENTRE a c96 head atlas row on the neck (the Developer 2026-11-01: "the alignment on the neck point isnt right,
its too far to the right"): each view shifted so its head (crown to above the chin) sits on the neck point as the
approved c48 lowpony does, scaled by K (the c96 head's texels per c48 texel, Chibi.GPT_C96_K).
  python tools/pixel_heads/recentre.py <K> <in atlas.png> <out atlas.png>
"""
import sys
from PIL import Image
K = float(sys.argv[1]); src, out = sys.argv[2], sys.argv[3]
def offs(f, row, cw, ch, ax, ay):
    a = Image.open(f).convert("LA").load(); res = []
    for d in range(5):
        xs = [x for y in range(row*ch, row*ch+ay-8) for x in range(cw) if a[d*4*cw+x, y][1]]
        res.append((min(xs) + max(xs) + 1) / 2 - ax)
    return res
ref = offs("assets/sprites/pilot_heads_gptc48.png", 2, 48, 64, 24, 38)
cur = offs(src, 0, 96, 128, 48, 76)
im = Image.open(src).convert("LA"); o = Image.new("LA", im.size, (0, 0))
for d in range(5):
    dx = round(ref[d] * K - cur[d])
    print("dir", d, "ref %.1f cur %.1f shift %+d" % (ref[d] * K, cur[d], dx))
    for f in range(4):
        x0 = (d * 4 + f) * 96
        cell = im.crop((x0, 0, x0 + 96, 128)); c2 = Image.new("LA", (96, 128), (0, 0)); c2.paste(cell, (dx, 0))
        o.paste(c2, (x0, 0))
o.save(out)
