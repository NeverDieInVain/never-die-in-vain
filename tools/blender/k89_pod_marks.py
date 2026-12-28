"""The pod's stencil markings, drawn crisp with real fonts (never AI lettering: the Developer's rule, no garbled text):
one RGBA sheet the bake (tools/blender/k89_pod_bake.py) samples by world position onto the block's faces. Plain
Python + Pillow (no Blender):

  python tools/blender/k89_pod_marks.py   -> assets/tsf/k89/src/pod_tex/marks.png (1024 x 1024, alpha = paint)

Cells (px, the bake's MARKS table reads the same boxes): white paint unless said.
  RESCUE   (0, 0, 1024, 170)       the rescue stencil (both flanks, the hatch)
  KYUJO    (0, 170, 320, 330)      救助 (Japanese: rescue), beside it
  ARROW    (330, 170, 590, 330)    a solid stencil arrow (points right on the sheet)
  LIFT     (600, 170, 1024, 330)   at the roof lugs
  TYPE92   (0, 340, 520, 450)      the Control Unit's type, on the tail plate (the lore's name for the block: Type-92)
  NOSTEP   (530, 340, 1024, 450)   on the drogue pack's cover
  DANGER   (0, 460, 1024, 600)     black, on the orange band under the motor: the live motor
  HANDLE   (0, 610, 520, 720)      "PULL" on the outside release
Stencil bridges: two thin gaps cut through every Latin line, as a cut stencil leaves.
"""
import os

from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "assets", "tsf", "k89", "src", "pod_tex", "marks.png")
IMPACT = "C:/Windows/Fonts/impact.ttf"
GOTHIC = "C:/Windows/Fonts/YuGothB.ttc"  # (Yu Gothic Bold: a heavy sans for the kanji, as a stencil cuts them)
S = 1024
img = Image.new("RGBA", (S, S), (0, 0, 0, 0))
d = ImageDraw.Draw(img)


def fit(text, font_path, box, pad=0.08):
    """The biggest size of the font that fits the box (with a margin)."""
    x0, y0, x1, y1 = box
    w, h = (x1 - x0) * (1 - 2 * pad), (y1 - y0) * (1 - 2 * pad)
    size = 10
    best = None
    while size < 600:
        f = ImageFont.truetype(font_path, size)
        bb = d.textbbox((0, 0), text, font=f)
        if bb[2] - bb[0] > w or bb[3] - bb[1] > h:
            break
        best = (f, bb)
        size += 2
    return best


def stencil(text, box, font_path=IMPACT, colour=(255, 255, 255, 255), bridges=True):
    f, bb = fit(text, font_path, box)
    x0, y0, x1, y1 = box
    tw, th = bb[2] - bb[0], bb[3] - bb[1]
    ox, oy = (x0 + x1) / 2 - tw / 2 - bb[0], (y0 + y1) / 2 - th / 2 - bb[1]
    layer = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    ld = ImageDraw.Draw(layer)
    ld.text((ox, oy), text, font=f, fill=colour)
    if bridges:
        # the stencil's bridges: two gaps through the letters, at a third and two thirds of their height
        gap = max(2, int(th * 0.045))
        for k in (0.36, 0.68):
            yy = int(oy + bb[1] + th * k)
            ld.rectangle((x0, yy, x1, yy + gap), fill=(0, 0, 0, 0))
    img.alpha_composite(layer)


stencil("RESCUE", (0, 0, 1024, 170))
stencil("救助", (0, 170, 320, 330), GOTHIC, bridges=False)
# the arrow: a solid stencil arrow, pointing right
ax0, ay0, ax1, ay1 = 330, 170, 590, 330
cy = (ay0 + ay1) / 2
d.polygon([(ax0 + 14, cy - 26), (ax0 + 150, cy - 26), (ax0 + 150, cy - 64), (ax1 - 14, cy), (ax0 + 150, cy + 64), (ax0 + 150, cy + 26), (ax0 + 14, cy + 26)],
          fill=(255, 255, 255, 255))
stencil("LIFT", (600, 170, 1024, 330))
stencil("TYPE 92", (0, 340, 520, 450))
stencil("NO STEP", (530, 340, 1024, 450))
stencil("DANGER", (0, 460, 1024, 600), colour=(12, 12, 12, 255))
stencil("PULL", (0, 610, 520, 720))
os.makedirs(os.path.dirname(OUT), exist_ok=True)
img.save(OUT)
print("wrote", OUT, img.size)
