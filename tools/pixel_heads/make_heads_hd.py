"""THE HD HEAD (the Developer 2026-10-28: "build a new head, as you did the original chibi, but with slightly more
realistic proportions rather than just a circle"): assets/sprites/pilot_heads_hd.png.

Built exactly like make_heads.py's heads (its SDF modelling, ray tracing, hair shading, stamps and outline are
reused as is), only bigger and shaped differently:
  - a 64 x 80 cell at 1.45 sprite pixels per model unit (the old: 48 x 64 at 1.12), drawn at Chibi.HD_HEAD_PPM;
  - a real head instead of a ball: a cranium longer than wide that bulges at the back, cheekbones narrowing
    into a jaw and a small chin, a modelled nose and ears, the eyes at the middle of the head;
  - smaller, almond-shaped eyes, a nose shade, a thin mouth (the HD stamps below);
  - the messy jaw-length bob of the Developer's sheet (docs/art/pilots/hd_head/reference_sheet.webp), pointed
    bangs down to the eyes, ends flicking out, the cowlick.
The neck point (NECK) is a point of the model, under the jaw, so it lands right on the 3D neck in every view.

  python tools/pixel_heads/make_heads_hd.py
"""
import math
import os

from PIL import Image

import make_heads as mh
from make_heads import Model, capsule, chain, ellip, fringe_fn, smin

mh.W, mh.H = 64, 80
mh.ANCHOR = (32, 62)
mh.SCALE = 1.45
mh.NECK = (0.0, -9.8, -2.2)   # under the jaw, where the 3D neck comes up into the head
OUT = "assets/sprites/pilot_heads_hd.png"
ROWS = ["f4"]  # (one so far: the woman's bob)

mh.STAMPS.update({
    # an almond eye, 7 x 4 (the screen-LEFT eye: outer corner on the left): the heavy upper lash with a flick at
    # the outer corner, a dark pupil, the lit iris below it, eye white at both corners, a soft lower lid
    "eye_h": ["..LLLLL.",
              ".LHHDDWL",
              "L.HDkIW.",
              "..IJJI..",
              "...ss..."],
    "eye_h_34far": [".LLLL.",
                    "LHDDL.",
                    "HDkI..",
                    ".JJ...",
                    "..s..."],
    "eye_h_side": ["LLL..",
                   "LHD..",
                   ".kI..",
                   ".J...",
                   "....."],
    "eye_h_blink": ["........", "........", ".LLLLLL.", "L.......", "...ss..."],
    "eye_h_34far_blink": ["......", "......", "LLLLL.", "......", "..s..."],
    "eye_h_side_blink": [".....", ".....", "LLL..", ".....", "....."],
    "mouth_h": ["ddd"],
    "mouth_h_talk": ["dMd", ".T."],
    "nose": ["s", "s"],
    "nose_f": ["s"],  # (the front: one shade pixel under the tip)  # (the 3/4 views: a longer shade down the nose)
    "brow_h": ["hhhh"],
})


def human_hd() -> Model:
    m = Model()

    def face(x, y, z):
        d = ellip(x, y - 2.0, z + 0.8, 9.0, 10.2, 9.8)                     # cranium (longer than wide, full at the back)
        d = smin(d, ellip(x, y + 4.5, z - 2.0, 7.6, 7.0, 7.0), 3.0)        # cheekbones
        d = smin(d, ellip(x, y + 8.0, z - 1.6, 5.0, 4.6, 5.0), 3.0)        # the jaw narrowing
        d = smin(d, ellip(x, y + 11.0, z - 4.0, 2.4, 1.8, 2.2), 2.0)       # a small chin
        d = smin(d, capsule(x, y, z, (0.0, -3.4, 8.0), (0.0, -6.2, 9.4), 0.7, 0.9), 0.8)  # the nose
        return d
    m.face = face
    m.add("face", face, "skin")
    for sx in (-1, 1):
        m.add("ear", lambda x, y, z, sx=sx: ellip(x - sx * 8.6, y + 3.0, z + 1.0, 1.2, 2.4, 1.6), "skin")

    # messy pointed bangs down to the eyes (the sheet's fringe), parted a little off centre
    strands = [(-7.8, 2.0, -2.6), (-5.6, 2.0, 0.2), (-3.4, 1.8, 1.0), (-1.2, 2.2, -0.4), (1.2, 2.0, 1.2),
               (3.4, 1.8, 0.4), (5.6, 2.0, 1.0), (7.8, 1.8, -2.4)]
    base = 4.2
    fr = fringe_fn(strands, base)
    m.fringe = fr
    m.bang_edges = [(a[0] + b[0]) / 2.0 for a, b in zip(strands, strands[1:])]
    m.fringe_base = base
    xw = 7.2

    def window(x, y, z):
        w = max(abs(x) - xw, y - fr(x), -z + 0.5)
        return min(w, max(y - base + 1.5, -z - 0.4, xw - 0.6 - abs(x)))

    def cap(x, y, z):
        d = ellip(x, y - 2.6, z + 0.8, 10.4, 11.0, 10.8)
        d = smin(d, max(ellip(x, y + 0.6, z + 1.0, 11.4, 12.0, 11.4), -y - 10.0), 2.0)  # the bob's volume to the jaw
        return max(d, -window(x, y, z))
    m.add("hair", cap, "hair")

    def clump(a, b, r0, r1=0.4):
        m.add("tuft", lambda x, y, z: capsule(x, y, z, a, b, r0, r1), "hair")

    for sx in (-1, 1):
        # locks framing the face, to the jaw
        m.add("lock", lambda x, y, z, sx=sx: chain(x, y, z, [(sx * 8.4, 4.0, 1.6), (sx * 9.0, -2.0, 1.4),
                                                             (sx * 8.6, -7.0, 1.0), (sx * 7.8, -11.6, 0.6)], 2.2, 0.5), "hair")
        # the ends: pointed, a couple flicking out
        clump((sx * 10.2, -4.0, -1.4), (sx * 10.8, -12.0, -0.4), 2.2)
        clump((sx * 9.0, -4.0, -6.0), (sx * 9.8, -12.4, -6.6), 2.2)
        clump((sx * 9.8, -8.0, -3.4), (sx * 12.2, -12.8, -3.8), 1.6)
        clump((sx * 5.0, -4.0, -9.2), (sx * 5.6, -12.2, -9.6), 2.2)
    clump((0.0, -4.0, -9.8), (0.0, -11.8, -10.2), 2.4)
    # the cowlick
    m.add("ahoge", lambda x, y, z: chain(x, y, z, [(0.3, 12.6, 0.0), (1.0, 15.8, 1.0), (2.8, 16.8, 2.2), (3.6, 15.6, 2.8)],
                                         0.9, 0.5), "hair")

    m.eye, m.mouth, m.brow = "eye_h", "mouth_h", "brow_h"
    m.features = [("eye", -3.9, -3.0, -1), ("eye", 3.9, -3.0, 1), ("mouth", 0.0, -8.6, 0), ("nose", 0.0, -5.8, 0),
                  ("nose_f", 0.4, -6.4, 0)]
    return m


def main():
    W, H = mh.W, mh.H
    atlas = Image.new("LA", (W * 20, H * len(ROWS)), (0, 0))
    px = atlas.load()
    for r, row in enumerate(ROWS):
        model = human_hd()
        for d, yaw in enumerate(mh.YAWS):
            for c, g in enumerate(mh.build_cells(model, yaw)):
                for j in range(H):
                    for i in range(W):
                        v = g[j][i]
                        px[(d * 4 + c) * W + i, r * H + j] = (v * 8, 255 if v else 0)
        print("built", row, flush=True)
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    atlas.save(OUT)
    print("saved", OUT)


if __name__ == "__main__":
    main()
