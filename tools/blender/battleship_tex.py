"""The battleship's own markings (2026-10-18): its hull numbers and a few stencils, in a small atlas. Its surfaces are
the TSF carrier's GPT-painted set (assets/naval/tsf_carrier/tex/: the same fleet, the same paint), shared at run
time by scripts/battleship.gd, so only this is the battleship's own. Plain Python + Pillow:

  python tools/blender/battleship_tex.py     -> assets/naval/battleship/tex/marks.png

Atlas: 4 x 2 cells of 512 px. Cells 0..3: the hull numbers 11, 12, 13, 14 (white, worn; one ship each: Godot picks
the cell with the number decal's UV offset); 4: a yellow/black hazard stripe; 5: a white deck line; 6: the
turret's red "danger: muzzle blast" stencil band.
"""
import os
import sys

from PIL import Image, ImageDraw, ImageFont

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import tsf_carrier_tex as T  # noqa: E402  (its worn() paint wear and fonts)

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "assets", "naval", "battleship", "tex")
C = 512


def number(t, seed):
    c = Image.new("RGBA", (C, C), (0, 0, 0, 0))
    d = ImageDraw.Draw(c)
    f = ImageFont.truetype(T.FONT_B, 400)
    d.text((C / 2, C / 2), t, fill=T.WHT, font=f, anchor="mm", stroke_width=6, stroke_fill=(40, 40, 40, 255))
    return T.worn(c, seed)


def main():
    os.makedirs(OUT, exist_ok=True)
    atlas = Image.new("RGBA", (C * 4, C * 2), (0, 0, 0, 0))
    cells = {k: number(str(11 + k), 500 + k) for k in range(4)}
    T.CELL = C
    T.S = C // 256
    cells[4] = T.strip_hazard()
    cells[5] = T.strip_line(T.WHT)
    band = Image.new("RGBA", (C, C), (0, 0, 0, 0))
    d = ImageDraw.Draw(band)
    d.rectangle((0, 180, C, C - 180), fill=(170, 34, 26, 255))
    d.text((C / 2, C / 2), "DANGER", fill=T.WHT, font=ImageFont.truetype(T.FONT_B, 110), anchor="mm")
    cells[6] = T.worn(band, 560)
    for k, img in cells.items():
        atlas.paste(img, ((k % 4) * C, (k // 4) * C))
    atlas.save(os.path.join(OUT, "marks.png"))
    print("wrote", os.path.join(OUT, "marks.png"), atlas.size)


if __name__ == "__main__":
    main()
