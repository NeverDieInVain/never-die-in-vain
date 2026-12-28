"""A newsreader's three stills for CutscenePanels' "anchor" (base, talk, blink) from three GPT renders.

  python tools/news_anchor_frames.py <base.png> <talk.png> <blink.png> <out_dir> --mouth x0,y0,x1,y1 --eyes x0,y0,x1,y1/x0,y0,x1,y1

The base is kept as drawn. The talking frame takes ONLY her mouth from the talk render, and the blink frame ONLY
her eyes from the blink render (the ellipses given, in the base's pixels, feathered; the brows left out, since an
edit redraws them too), so the three line up exactly whatever else the redraw moved. A redraw's skin may come back
a shade off: each pasted ellipse is shifted to the base's mean colour on a ring round it. Out: anchor.png,
anchor_talk.png, anchor_blink.png, and a zoomed check of the face (base | talk | blink) at <out_dir>/_check.png
(delete it). Used for BWS World News' Clare Whitfield (2026-12-19).
"""
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter


def arg(name: str) -> str:
    return sys.argv[sys.argv.index(name) + 1]


def boxes(s: str) -> list:
    return [tuple(int(v) for v in b.split(",")) for b in s.split("/")]


def paste(a: Image.Image, b: Image.Image, ells: list, feather: float) -> Image.Image:
    an = np.asarray(a).astype(np.float32)
    bn = np.asarray(b).astype(np.float32).copy()
    m = Image.new("L", a.size, 0)
    for x0, y0, x1, y1 in ells:
        one = Image.new("L", a.size, 0)
        ImageDraw.Draw(one).ellipse((x0, y0, x1, y1), fill=255)
        ring = Image.new("L", a.size, 0)
        g = 8
        ImageDraw.Draw(ring).ellipse((x0 - g, y0 - g, x1 + g, y1 + g), fill=255)
        ring = np.asarray(ring) > 0
        inner = np.asarray(one) > 0
        rr = ring & ~inner
        shift = an[rr].mean(0) - bn[rr].mean(0)
        bn[y0 - g:y1 + g, x0 - g:x1 + g] += shift
        m.paste(255, mask=one)
    b2 = Image.fromarray(np.clip(bn, 0, 255).astype(np.uint8))
    return Image.composite(b2, a, m.filter(ImageFilter.GaussianBlur(feather)))


def main() -> None:
    base_p, talk_p, blink_p, out = sys.argv[1:5]
    a = Image.open(base_p).convert("RGB")
    t = Image.open(talk_p).convert("RGB").resize(a.size)
    b = Image.open(blink_p).convert("RGB").resize(a.size)
    mouth = boxes(arg("--mouth"))
    eyes = boxes(arg("--eyes"))
    talk = paste(a, t, mouth, 3.0)
    blink = paste(a, b, eyes, 3.0)
    os.makedirs(out, exist_ok=True)
    a.save(os.path.join(out, "anchor.png"))
    talk.save(os.path.join(out, "anchor_talk.png"))
    blink.save(os.path.join(out, "anchor_blink.png"))
    allb = mouth + eyes
    fx0 = min(x[0] for x in allb) - 80
    fy0 = min(x[1] for x in allb) - 70
    fx1 = max(x[2] for x in allb) + 80
    fy1 = max(x[3] for x in allb) + 50
    w, h = fx1 - fx0, fy1 - fy0
    chk = Image.new("RGB", (w * 3 * 2, h * 2))
    for i, im in enumerate((a, talk, blink)):
        chk.paste(im.crop((fx0, fy0, fx1, fy1)).resize((w * 2, h * 2), Image.LANCZOS), (i * w * 2, 0))
    chk.save(os.path.join(out, "_check.png"))


if __name__ == "__main__":
    main()
