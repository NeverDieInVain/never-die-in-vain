"""The t89n detail map (docs/tsf_t89_meshy.md): the Developer's Meshy texture turned into a grey multiplier
on the livery paint, so the parts keep Meshy's panel lines, edges and soft shading while the colours are the
pilot's livery.

  python tools/t89n_detail.py SRC.png assets/tsf/t89n/t89n_detail.png [size]

- luminance, the markings (the roundel, "AF 33 021", "US": near-white, unsaturated) filled in from round them
- luminance over the main armour's grey, so 1.0 is "as painted"; the darker roles' faces carry their paint
  brightened by MAIN / their grey (the build's shade), so a dark plate shows its own livery colour
- stored as detail / 2 (0..1, the shader doubles it), 8-bit grey, 1024 px
"""
import sys
import numpy as np
from PIL import Image
from scipy import ndimage as nd

src, dst = sys.argv[1], sys.argv[2]
MAIN = 0.47  # Meshy's main armour grey (tools/blender/t89n_build.py ROLE_MEAN[0])
size = int(sys.argv[3]) if len(sys.argv) > 3 else 1024
im = np.asarray(Image.open(src).convert("RGB")).astype(np.float32) / 255.0
mx = im.max(2); mn = im.min(2)
lum = im @ np.array([0.299, 0.587, 0.114], np.float32)
sat = (mx - mn) / np.maximum(mx, 1e-3)
marks = (lum > 0.58) & (sat < 0.18)
marks = nd.binary_dilation(marks, iterations=3)
# fill the markings from the surrounding paint: a normalised blur that ignores them
w = (~marks).astype(np.float32)
fill = nd.gaussian_filter(lum * w, 6) / np.maximum(nd.gaussian_filter(w, 6), 1e-3)
lum = np.where(marks, fill, lum)
detail = np.clip(lum / MAIN, 0.25, 1.3)
out = Image.fromarray((detail * 0.5 * 255.0 + 0.5).astype(np.uint8), "L").resize((size, size), Image.LANCZOS)
out.save(dst)
print("DETAIL", dst, "marks px", int(marks.sum()), "range", float(detail.min()), float(detail.max()))
