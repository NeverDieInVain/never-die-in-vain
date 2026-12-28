"""Cutscene dialogue portraits (scripts/cutscene_panels.gd "say": "portrait" / "talk") from GPT masters on flat magenta.

For each name: the latest docs/gpt/images/<prefix>-<stamp>.png (closed mouth) and <prefix>-talk-<stamp>.png (open):
  assets/cutscenes/portraits/<name>.png        the bust, the magenta keyed out (tools/portraits/process.py's keyer)
  assets/cutscenes/portraits/<name>_talk.png   the same bust with ONLY the mouth taken from the talking render
                                               (found from where the two differ near the face, feathered), so the
                                               two frames line up exactly whatever else the redraw moved
  python tools/cutscene_portraits.py [name ...]
"""
import os
import sys

from PIL import Image, ImageChops, ImageFilter

sys.path.insert(0, os.path.join(os.path.dirname(__file__), "portraits"))
import process  # noqa: E402  (key_background, latest)

OUT = "assets/cutscenes/portraits"
SIZE = 512
NAMES = {
    "kenta": "frogsquad-portrait-kenta",
    "mother": "frogsquad-portrait-mother",
}


def mouth_mask(a: Image.Image, b: Image.Image) -> Image.Image:
    """Where the talking frame differs from the neutral one: the largest changed blob's box, as a soft ellipse."""
    d = ImageChops.difference(a.convert("RGB"), b.convert("RGB")).convert("L")
    d = d.point(lambda v: 255 if v > 40 else 0).filter(ImageFilter.MaxFilter(9))
    w, h = d.size
    # (the face's lower middle only: the redraw may wobble hair and shirt edges too)
    box = (int(w * 0.25), int(h * 0.35), int(w * 0.8), int(h * 0.7))
    sub = d.crop(box)
    bb = sub.getbbox()
    m = Image.new("L", (w, h), 0)
    if bb is None:
        return m
    x0, y0, x1, y1 = bb[0] + box[0], bb[1] + box[1], bb[2] + box[0], bb[3] + box[1]
    pad = 14
    from PIL import ImageDraw
    ImageDraw.Draw(m).ellipse((x0 - pad, y0 - pad, x1 + pad, y1 + pad), fill=255)
    return m.filter(ImageFilter.GaussianBlur(6))


def build(name: str) -> None:
    prefix = NAMES[name]
    a_path = process.latest(prefix)
    b_path = process.latest(prefix + "-talk")
    if a_path is None or b_path is None:
        print("cutscene_portraits: missing renders for", name)
        return
    a = Image.open(a_path).convert("RGBA")
    b = Image.open(b_path).convert("RGBA").resize(a.size)
    talk = Image.composite(b, a, mouth_mask(a, b))
    os.makedirs(OUT, exist_ok=True)
    for im, suffix in ((a, ""), (talk, "_talk")):
        k = process.key_background(im.convert("RGB"))
        # (stray magenta the keyer left in loose hair strands: gone, and the rim's pink spill neutralised)
        px = k.load()
        w, h = k.size
        for y in range(h):
            for x in range(w):
                r, g, b, al = px[x, y]
                if al > 0 and r > 140 and b > 120 and g < 0.6 * min(r, b):
                    px[x, y] = (r, g, b, 0) if g < 90 else ((r + g) // 2, g, (b + g) // 2, al)
        k.resize((SIZE, SIZE), Image.LANCZOS).save(os.path.join(OUT, name + suffix + ".png"))
    print("cutscene_portraits:", name, "from", os.path.basename(a_path), "+", os.path.basename(b_path))


if __name__ == "__main__":
    for n in sys.argv[1:] or list(NAMES):
        build(n)
