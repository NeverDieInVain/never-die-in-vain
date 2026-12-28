"""The Type-89 Kagerou comparison sheets (builds/trailer/tsf/t89/):
  concept_vs_t89.png  the concept art's front / side / back over the t89's, standing, pintle cannons hidden
                      (the shoulder silhouette against the concept; the mounts stay)
  t89_pintles.png     the t89 with its cannons on its own pylon mounts: stowed (quarter, back) and deployed
  v2_vs_t89.png       v2 (left) and t89 (right) standing, in the NOE glide and firing (rifles + pintles)
  t89_units.png       the jump units close up (raw/before_units.png on the left when present: an earlier round)
  t89_empty_pintles.png  the EMPTY pintle load (Livery "pintle": "empty"): stowed, deployed, and the deployed
                      cradles laying on the aim (ahead, up, left, right)
  t89_round.png       this round against the last: front (raw/before_front.png) | front now | concept front,
                      with the pelvis / chest width ratios
Renders with tools/preview_tsf_v2.gd (windowed Godot, one short run per view) and composes with PIL.
Usage: python tools/tsf_t89_sheet.py [OUT_DIR] [--skip-render]
"""
import os
import subprocess
import sys

from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
GODOT = os.environ.get("G", os.path.expanduser("~/AppData/Local/Microsoft/WinGet/Packages/GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe/Godot_v4.7.2-stable_win64_console.exe"))
CONCEPT = os.path.join(ROOT, "docs", "art", "tsf", "type89_kagerou_concept.png")


def render(out, view, styles, cannon="-", stand="-", load="-", aim="-"):
    cmd = [GODOT, "--audio-driver", "Dummy", "--path", ROOT, "--resolution", "1280x720", "-s", "tools/preview_tsf_v2.gd",
           "--", out, view, "-", styles, cannon, stand, load, aim]
    for _attempt in range(2):  # (a windowed run now and then saves a black frame: once more)
        r = subprocess.run(cmd, stdin=subprocess.DEVNULL, capture_output=True, text=True, timeout=180)
        if os.path.exists(out) and Image.open(out).convert("L").getextrema()[1] > 10:
            break
    for ln in r.stdout.splitlines():
        if ln.startswith("TSF") and "visible" in ln:
            print(view, styles, ln)


# Pelvis width (out to the thighs' inner edges) over chest width, and the front skirt plate's height over
# the machine's (sole to head top): from the model's dimensions (m) and the concept's front view (px).
WIDTHS = [["pelvis / chest 1.96 / 4.84 m = 0.40", "skirt plate / height 2.15 / 19.5 m = 0.11"],
          ["pelvis / chest 3.04 / 4.84 m = 0.63", "skirt plate / height 4.0 / 19.5 m = 0.21"],
          ["pelvis / chest ~105 / 190 px = 0.55-0.60", "skirt plate / height ~180 / 740 px = 0.24"]]


# The EMPTY pintle sheet's views: (view, stand, aim "pitch,yaw" deg, caption).
EMPTY_VIEWS = [("quarter", "stand", "-", "STOWED"), ("back", "stand", "-", "STOWED, FROM BEHIND"),
               ("deploy", "-", "-", "DEPLOYED"), ("pintles", "-", "25,0", "AIM UP 25"),
               ("pintles", "-", "0,40", "AIM LEFT 40"), ("pintles", "-", "-5,-40", "AIM RIGHT 40")]


def concept_cut(c, cut, h):
    y0, y1 = cut
    cc = c.crop((0, int(c.height * y0), c.width, int(c.height * y1)))
    return cc.resize((int(cc.width * h / cc.height), h), Image.LANCZOS)


def font(sz):
    for f in ["C:/Windows/Fonts/consolab.ttf", "C:/Windows/Fonts/arialbd.ttf"]:
        if os.path.exists(f):
            return ImageFont.truetype(f, sz)
    return ImageFont.load_default()


def label(im, text, sz=26):
    d = ImageDraw.Draw(im)
    d.rectangle([0, 0, im.width, sz + 14], fill=(24, 26, 30))
    d.text((10, 6), text, fill=(235, 200, 90), font=font(sz))
    return im


def grid(tiles, cols, path):
    w, h = tiles[0].width, tiles[0].height
    rows = (len(tiles) + cols - 1) // cols
    sheet = Image.new("RGB", (cols * w + 6 * (cols - 1), rows * h + 6 * (rows - 1)), (24, 26, 30))
    for i, t in enumerate(tiles):
        sheet.paste(t, ((i % cols) * (w + 6), (i // cols) * (h + 6)))
    sheet.save(path)


def main():
    out_dir = sys.argv[1] if len(sys.argv) > 1 and not sys.argv[1].startswith("--") else os.path.join(ROOT, "builds", "trailer", "tsf", "t89")
    os.makedirs(out_dir, exist_ok=True)
    raw = os.path.join(out_dir, "raw")
    os.makedirs(raw, exist_ok=True)
    skip = "--skip-render" in sys.argv
    singles = ["front", "quarter", "side", "back"]
    mounts = [("quarter", "stand", "STOWED"), ("back", "stand", "STOWED, FROM BEHIND"), ("fire", "-", "DEPLOYED, FIRING")]
    pairs = [("quarter", "stand"), ("noe", "-"), ("fire", "-")]
    if not skip:
        for v in singles:
            render(os.path.join(raw, "t89_%s.png" % v), v, "t89", "nocannon", "stand")
        for v, st, _n in mounts:
            render(os.path.join(raw, "mount_%s.png" % v), v, "t89", "-", st)
        for v, st in pairs:
            render(os.path.join(raw, "pair_%s.png" % v), v, "v2,t89", "-", st)
        render(os.path.join(raw, "t89_units.png"), "units", "t89", "nocannon", "stand")
        for v, st, aim, _n in EMPTY_VIEWS:
            render(os.path.join(raw, "empty_%s_%s.png" % (v, aim.replace(",", "_").replace("-", "m"))), v, "t89", "-", st, "empty", aim)

    # Sheet 1: the concept's front / side / back over the t89's (cannons hidden); the concept has
    # no 3/4 view.
    H = 720
    c = Image.open(CONCEPT).convert("RGB")
    cuts = {"front": (0.07, 0.37), "side": (0.38, 0.70), "back": (0.70, 0.98)}
    top = []
    bottom = []
    for v in singles:
        pad = Image.new("RGB", (600, H), (238, 232, 222))
        if v in cuts:
            pad.paste(concept_cut(c, cuts[v], H), ((600 - concept_cut(c, cuts[v], H).width) // 2, 0))
            top.append(label(pad, "CONCEPT " + v.upper()))
        else:
            ImageDraw.Draw(pad).text((150, 340), "(the concept has no 3/4 view)", fill=(90, 90, 90), font=font(22))
            top.append(label(pad, "CONCEPT " + v.upper()))
        im = Image.open(os.path.join(raw, "t89_%s.png" % v)).convert("RGB").crop((340, 0, 940, 720))
        bottom.append(label(im, "T89 " + v.upper() + " (CANNONS HIDDEN)", 22))
    grid(top + bottom, len(singles), os.path.join(out_dir, "concept_vs_t89.png"))

    # The jump units close up (an earlier round's on the left when raw/before_units.png exists).
    tiles = []
    for f, name in [("before_units.png", "JUMP UNITS: LAST ROUND"), ("t89_units.png", "JUMP UNITS: NOW")]:
        if os.path.exists(os.path.join(raw, f)):
            tiles.append(label(Image.open(os.path.join(raw, f)).convert("RGB").crop((240, 60, 1040, 720)), name, 22))
    grid(tiles, len(tiles), os.path.join(out_dir, "t89_units.png"))

    # The EMPTY pintle load: stowed, deployed, and tracking the aim.
    tiles = []
    for v, _st, aim, name in EMPTY_VIEWS:
        im = Image.open(os.path.join(raw, "empty_%s_%s.png" % (v, aim.replace(",", "_").replace("-", "m")))).convert("RGB").crop((240, 0, 1040, 720))
        tiles.append(label(im, "EMPTY PINTLES: " + name, 22))
    grid(tiles, 3, os.path.join(out_dir, "t89_empty_pintles.png"))

    # This round against the last, front on, with the concept; the widths measured.
    if os.path.exists(os.path.join(raw, "before_front.png")):
        tiles = []
        for f, name in [("before_front.png", "FRONT: LAST ROUND"), ("t89_front.png", "FRONT: NOW")]:
            tiles.append(label(Image.open(os.path.join(raw, f)).convert("RGB").crop((340, 0, 940, 720)), name, 22))
        pad = Image.new("RGB", (600, H), (238, 232, 222))
        cc = concept_cut(c, cuts["front"], H)
        pad.paste(cc, ((600 - cc.width) // 2, 0))
        tiles.append(label(pad, "CONCEPT FRONT"))
        for t, txt in zip(tiles, WIDTHS):
            d = ImageDraw.Draw(t)
            d.rectangle([0, H - 64, 600, H], fill=(24, 26, 30))
            for k, ln in enumerate(txt):
                d.text((10, H - 60 + k * 28), ln, fill=(235, 200, 90), font=font(20))
        grid(tiles, 3, os.path.join(out_dir, "t89_round.png"))

    # Sheet 2: the cannons on the Kagerou's own mounts.
    tiles = []
    for v, _st, name in mounts:
        im = Image.open(os.path.join(raw, "mount_%s.png" % v)).convert("RGB").crop((290, 0, 990, 720))
        tiles.append(label(im, "T89 PINTLES: " + name, 22))
    grid(tiles, 3, os.path.join(out_dir, "t89_pintles.png"))

    # Sheet 3: v2 vs t89 in poses, one row each.
    rows = []
    names = {"quarter": "STANDING", "noe": "NOE GLIDE", "fire": "FIRING (RIFLES + PINTLES)"}
    for v, _st in pairs:
        im = Image.open(os.path.join(raw, "pair_%s.png" % v)).convert("RGB").crop((160, 40, 1120, 620))
        rows.append(label(im, "%s     v2 (left)  |  t89 Kagerou (right)" % names[v], 22))
    grid(rows, 1, os.path.join(out_dir, "v2_vs_t89.png"))
    print("sheets in", out_dir)


if __name__ == "__main__":
    main()
