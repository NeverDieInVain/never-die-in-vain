"""GROUND (graphics layer 1): the comparison sheets from tools/style/ground_all.sh's grabs.

  <out>/sheet_<shot>.png        CLASSIC | PAINTERLY, the same frozen moment, 1080p MSAA 2X grabs
  <out>/sheet_near_vs_reference.png   the reference's foreground crop next to the nearest NOE ground
  <out>/sheet_speed_strip.png   six consecutive 60 fps frames at NOE speed, CLASSIC over PAINTERLY
                                (ground crops at full resolution: shimmer and tiling show here)

python tools/style/ground_sheets.py [out]   (Pillow)
"""
import os
import sys
from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..", "..")
OUT = sys.argv[1] if len(sys.argv) > 1 else os.path.join(ROOT, "builds", "trailer", "layer1_ground")
RAW = os.path.join(OUT, "raw")
REF = os.path.join(ROOT, "docs", "art", "style", "painterly_concept_option3.png")
SHOTS = [
    ("road_cockpit", "The highway's telegraph line at NOE, cockpit (the Developer's spot 1; the corridor)"),
    ("base_cockpit", "By the works and the start, on the ground, cockpit (the Developer's spot 2; the corridor)"),
    ("road_chase", "NOE up the highway, chase view"),
    ("airfield_cockpit", "Kitayama airfield's apron and verges, cockpit"),
    ("high_corridor", "From altitude: the corridor"),
    ("high_kitayama", "From altitude: Kitayama (the zone map's farmland, forest, river, yards)"),
    ("near_ground", "The nearest NOE ground: Kitayama's farmland beside the road"),
]


def font(size):
    for f in ["C:/Windows/Fonts/segoeui.ttf", "C:/Windows/Fonts/arial.ttf"]:
        if os.path.exists(f):
            return ImageFont.truetype(f, size)
    return ImageFont.load_default()


def grab(shot, look):
    d = os.path.join(RAW, shot)
    for f in sorted(os.listdir(d)) if os.path.isdir(d) else []:
        if f.endswith("_ground_%s.png" % look):
            return Image.open(os.path.join(d, f)).convert("RGB")
    return None


def label(draw, xy, text, size=26):
    x, y = xy
    f = font(size)
    draw.text((x + 2, y + 2), text, fill=(0, 0, 0), font=f)
    draw.text((x, y), text, fill=(240, 240, 235), font=f)


def pair_sheet(shot, title):
    a, b = grab(shot, "classic"), grab(shot, "painterly")
    if a is None or b is None:
        print("missing", shot)
        return
    W, H = 960, 540
    sheet = Image.new("RGB", (2 * W + 12, H + 56), (18, 19, 24))
    sheet.paste(a.resize((W, H), Image.LANCZOS), (0, 56))
    sheet.paste(b.resize((W, H), Image.LANCZOS), (W + 12, 56))
    d = ImageDraw.Draw(sheet)
    label(d, (12, 12), "GROUND layer 1 - " + title, 24)
    label(d, (16, 66), "CLASSIC")
    label(d, (W + 28, 66), "PAINTERLY")
    sheet.save(os.path.join(OUT, "sheet_%s.png" % shot))


def near_sheet():
    ref = Image.open(REF).convert("RGB")
    rc = ref.crop((0, 600, 760, 941))  # the bottom-left foreground: ploughed earth, the straw-and-green verge
    a, b = grab("near_ground", "classic"), grab("near_ground", "painterly")
    if b is None:
        return
    H = 470
    def fit(im):
        return im.resize((int(im.width * H / im.height), H), Image.LANCZOS)
    # the game's near ground: the lower part of the frame (the near metres), 16:9 cropped to the ref's aspect
    asp = rc.width / rc.height
    def crop_near(im):
        h = int(im.height * 0.5)
        w = int(h * asp)
        return im.crop((0, im.height - h, w, im.height))
    tiles = [("REFERENCE (foreground crop)", fit(rc)), ("PAINTERLY", fit(crop_near(b)))]
    if a is not None:
        tiles.append(("CLASSIC", fit(crop_near(a))))
    W = sum(t[1].width for t in tiles) + 12 * (len(tiles) - 1)
    sheet = Image.new("RGB", (W, H + 56), (18, 19, 24))
    d = ImageDraw.Draw(sheet)
    x = 0
    for name, im in tiles:
        sheet.paste(im, (x, 56))
        label(d, (x + 12, 66), name)
        x += im.width + 12
    label(d, (12, 12), "GROUND layer 1 - near ground vs the reference's foreground (ground surface only: bushes, tufts, dust are later layers)", 22)
    sheet.save(os.path.join(OUT, "sheet_near_vs_reference.png"))


def speed_sheet():
    d0 = os.path.join(RAW, "speed")
    rows = []
    for look in ["classic", "painterly"]:
        fr = [os.path.join(d0, "%s_%d.png" % (look, i)) for i in range(1, 7)]
        if not all(os.path.exists(f) for f in fr):
            print("missing speed frames", look)
            return
        rows.append((look.upper(), [Image.open(f).convert("RGB") for f in fr]))
    # a ground crop at full resolution, right of the road below the horizon (the far field, where
    # shimmer shows first) and the near ground under it
    box = (1180, 560, 1500, 900)
    cw, ch = box[2] - box[0], box[3] - box[1]
    sheet = Image.new("RGB", (6 * cw + 5 * 6, 2 * ch + 56 + 40), (18, 19, 24))
    d = ImageDraw.Draw(sheet)
    label(d, (12, 12), "GROUND layer 1 - six consecutive 60 fps frames at NOE (~330 km/h), full-resolution crops: CLASSIC (top), PAINTERLY (bottom)", 20)
    for r, (name, frames) in enumerate(rows):
        for i, im in enumerate(frames):
            sheet.paste(im.crop(box), (i * (cw + 6), 56 + r * (ch + 40)))
        label(d, (8, 56 + r * (ch + 40) + 4), name, 20)
    sheet.save(os.path.join(OUT, "sheet_speed_strip.png"))


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    for s, t in SHOTS:
        pair_sheet(s, t)
    near_sheet()
    speed_sheet()
    print("sheets in", OUT)
