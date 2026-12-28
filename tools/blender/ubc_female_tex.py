"""THE FEMALE BASE BODY'S SOFTER PAINT (2026-10-26, the Developer: "soften the texture"). From the pack's own textures
(system python, PIL), into tools/blender/design/tex/:

  skin_soft.png   the pack's LIGHT skin (T_Superhero_Female_Light_BaseColor, not the dark one she shipped with) with the
                  face softened: its painted contours (the dark eye sockets, the nose shading, the freckles) blended
                  toward a blurred copy and their contrast cut, the eye openings and lips kept crisp
  hair_dark.png   the greyscale hair texture tinted near-black brown (the hair and the brows share it)

  python tools/blender/ubc_female_tex.py
then tools/blender/ubc_female_skin.py (in Blender) puts them on her and softens the normal maps.
"""
import os
from PIL import Image, ImageChops, ImageDraw, ImageFilter

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
TEX = os.path.join(ROOT, "tools", "blender", "design", "tex")
UBC = os.path.join(ROOT, "assets", "quaternius", "ubc", "characters")
FACE = (20, 110, 730, 700)  # the face's UV island on the 2048 skin texture (top left)
KEEP = [(205, 315, 300, 395), (430, 315, 525, 395), (290, 490, 450, 580)]  # the eye openings (L, R) and the lips
SOFT = 0.6          # how far the face goes toward its blurred copy
FLATTEN = 0.45      # the face's local contrast cut by this much
HAIR = (20, 14, 12)  # (near-black brown; its highlights x2.6)


def soft_skin():
    im = Image.open(os.path.join(TEX, "T_Superhero_Female_Light_BaseColor.png")).convert("RGB")
    blur = im.filter(ImageFilter.GaussianBlur(14))
    flat = im.filter(ImageFilter.GaussianBlur(60))
    soft = Image.blend(im, blur, SOFT)
    soft = Image.blend(soft, flat, FLATTEN)
    soft = ImageChops.lighter(soft, Image.blend(soft, flat, 0.0))  # (no darker than its own blur: the socket shadows lift)
    mask = Image.new("L", im.size, 0)
    d = ImageDraw.Draw(mask)
    d.rounded_rectangle(FACE, 120, fill=255)
    for r in KEEP:
        d.ellipse(r, fill=0)
    mask = mask.filter(ImageFilter.GaussianBlur(22))
    out = Image.composite(soft, im, mask)
    # (the light texture's underwear is painted white-grey; the dark one's black, as she shipped: take it from there)
    dark = Image.open(os.path.join(UBC, "T_Superhero_Female_Dark_BaseColor.png")).convert("RGB")
    hsv = im.convert("HSV")
    cloth = Image.eval(hsv.getchannel("S"), lambda v: 255 if v < 40 else 0)
    cloth = ImageChops.multiply(cloth, Image.eval(hsv.getchannel("V"), lambda v: 255 if v > 120 else 0)).filter(ImageFilter.MaxFilter(5))
    out = Image.composite(dark, out, cloth)
    out.save(os.path.join(TEX, "skin_soft.png"))


def dark_hair():
    g = Image.open(os.path.join(UBC, "T_Hair_2_BaseColor.png")).convert("L")
    lo, hi = HAIR, tuple(min(255, int(c * 2.6)) for c in HAIR)
    Image.merge("RGB", [g.point(lambda v, a=a, b=b: int(a + (b - a) * v / 255)) for a, b in zip(lo, hi)]).save(os.path.join(TEX, "hair_dark.png"))


soft_skin()
dark_hair()
print("textures ->", TEX)
