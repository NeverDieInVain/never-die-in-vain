"""The test room's final pixel pass (GPT's review: "restrained colour / pixel quantization in the final render").

  python tools/testroom_post.py <in.png> <out.png> [pixel=2] [colours=96]

Halves the render with a box filter (each 2x2 block one pixel), darkens strong edges a little (the hub's dark detail
accents), quantises to a limited palette without dithering, and scales back up with hard (nearest) pixels.
"""
import sys
import numpy as np
from PIL import Image, ImageFilter


def post(src, dst, px=2, colours=0):
    im = Image.open(src).convert("RGB")
    w, h = im.size
    small = im.resize((w // px, h // px), Image.BOX)
    a = np.array(small).astype(np.float32)
    edges = np.array(small.convert("L").filter(ImageFilter.FIND_EDGES)).astype(np.float32) / 255.0
    a *= (1.0 - np.clip(edges * 1.6, 0, 0.35))[..., None]
    small = Image.fromarray(a.clip(0, 255).astype(np.uint8))
    if colours > 0:  # (off by default: median-cut palettes shifted the colours - the plants went brown)
        small = small.quantize(colors=colours, method=Image.Quantize.MEDIANCUT, dither=Image.Dither.NONE).convert("RGB")
    small.resize((w // px * px, h // px * px), Image.NEAREST).save(dst)


if __name__ == "__main__":
    post(sys.argv[1], sys.argv[2], int(sys.argv[3]) if len(sys.argv) > 3 else 2, int(sys.argv[4]) if len(sys.argv) > 4 else 0)
