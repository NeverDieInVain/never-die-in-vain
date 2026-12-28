"""The 6 regions the Developer circled on the clean shell (docs/media/hub3d/modular/developer_marked_shell.webp,
mapped from the screenshot to picture px), and a crop sheet of them: shell only and the full composite (the target).

usage: shell_regions.py OUT.png [shell.png] [composite.png]
"""
import os, sys
from PIL import Image, ImageDraw

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import hubcam as C

REGIONS = [  # (name, x0, y0, x1, y1) picture px
    ("1 NW corner nook", 95, 40, 330, 330),
    ("2 QUARTERS alcove top", 80, 310, 360, 400),
    ("3 QUARTERS alcove floor", 75, 400, 330, 520),
    ("4 NE nook (PEEPMASTER)", 1170, 40, 1480, 340),
    ("5 east alcove", 1200, 330, 1480, 530),
    ("6 SW corner (west wall)", 30, 540, 270, 930),
]


def sheet(out, shell, comp, sc=2):
    S = Image.open(shell).convert("RGB")
    T = Image.open(comp).convert("RGB")
    tiles = []
    for n, x0, y0, x1, y1 in REGIONS:
        w, h = (x1 - x0) * sc, (y1 - y0) * sc
        t = Image.new("RGB", (w * 2 + 8, h + 18), (20, 20, 24))
        t.paste(S.crop((x0, y0, x1, y1)).resize((w, h), Image.NEAREST), (0, 18))
        t.paste(T.crop((x0, y0, x1, y1)).resize((w, h), Image.NEAREST), (w + 8, 18))
        ImageDraw.Draw(t).text((4, 3), "%s: shell only | with props" % n, fill=(255, 255, 255))
        tiles.append(t)
    W = max(t.width for t in tiles)
    H = sum(t.height + 6 for t in tiles)
    out_im = Image.new("RGB", (W, H), (20, 20, 24))
    y = 0
    for t in tiles:
        out_im.paste(t, (0, y))
        y += t.height + 6
    out_im.save(out)


if __name__ == "__main__":
    sheet(sys.argv[1], sys.argv[2] if len(sys.argv) > 2 else os.path.join(C.SRC, "shell.png"),
          sys.argv[3] if len(sys.argv) > 3 else os.path.join(C.SRC, "target.png"))
