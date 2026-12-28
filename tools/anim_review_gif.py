"""The animation review sheet's frames (tools/anim_review.gd) into one looping GIF at 15 fps.
Usage: python tools/anim_review_gif.py <frames_dir> <out.gif> [scale]"""
import glob
import os
import sys

from PIL import Image

src, out = sys.argv[1], sys.argv[2]
scale = float(sys.argv[3]) if len(sys.argv) > 3 else 1.0
frames = []
for p in sorted(glob.glob(os.path.join(src, "f*.png"))):
    im = Image.open(p).convert("RGB")
    if scale != 1.0:
        im = im.resize((int(im.width * scale), int(im.height * scale)), Image.NEAREST)
    frames.append(im)
# one shared palette (from the first frame) so the colours don't flicker frame to frame
pal = frames[0].quantize(colors=255, method=Image.Quantize.MEDIANCUT)
q = [f.quantize(palette=pal, dither=Image.Dither.NONE) for f in frames]
q[0].save(out, save_all=True, append_images=q[1:], duration=67, loop=0, optimize=True)
print("gif", out, len(q), "frames", os.path.getsize(out) // 1024, "KB")
