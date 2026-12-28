# Mock-up only: cut the navy backdrop out of the 256 px portraits and upscale them (the real window would want new, larger art).
import sys
import numpy as np
from PIL import Image, ImageFilter
from scipy import ndimage as ni
for name in sys.argv[1:]:
    a = np.asarray(Image.open(f"assets/portraits/{name}.png").convert("RGB")).astype(int)
    r, g, b = a[..., 0], a[..., 1], a[..., 2]
    blue = (b > r + 36) & (b > g + 20)
    lab, _ = ni.label(blue)
    edge = set(lab[0]) | set(lab[:, 0]) | set(lab[:, -1])
    edge.discard(0)
    bg = np.isin(lab, list(edge))
    bg = ni.binary_opening(bg, iterations=1)
    fg, n = ni.label(~bg)
    keep = fg == 1 + np.argmax(ni.sum(~bg, fg, range(1, n + 1)))  # (the figure only: no stray specks)
    m = Image.fromarray((keep * 255).astype("uint8"))
    im = Image.fromarray(a.astype("uint8")).resize((1024, 1024), Image.LANCZOS)
    m = m.resize((1024, 1024), Image.BICUBIC).filter(ImageFilter.GaussianBlur(2.0)).point(lambda v: max(0, min(255, (v - 110) * 4)))
    im.putalpha(m)
    im.save(f"docs/art/vn_window/src/{name}.png")
