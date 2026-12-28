"""Key a GPT foliage sheet (4 x 3 cut-outs on #FF00FF) into a card atlas. Keyed at the source's full
size (then scaled), strictly: magenta-ish pixels (red and blue over green) are clear, the edges take
the nearest solid plant pixel's colour (no pink fringe; the mips don't go pink), one blob per cell.
python tools/style/key_cards.py SRC.png OUT.png [WIDTH]"""
import sys
import numpy as np
from PIL import Image
from scipy import ndimage
src, out = sys.argv[1], sys.argv[2]
W = int(sys.argv[3]) if len(sys.argv) > 3 else 1152
a = np.asarray(Image.open(src).convert("RGB")).astype(np.float32)
r, g, b = a[..., 0], a[..., 1], a[..., 2]
mag = np.minimum(r, b) - g
alpha = 1.0 - np.clip((mag + 5.0) / 45.0, 0.0, 1.0)
solid = alpha > 0.5
H, Wc = a.shape[0] // 3, a.shape[1] // 4
for row in range(3):
    for c in range(4):
        sl = (slice(row * H, (row + 1) * H), slice(c * Wc, (c + 1) * Wc))
        lab, n = ndimage.label(ndimage.binary_dilation(solid[sl], iterations=4))
        if n > 1:
            sizes = ndimage.sum(solid[sl], lab, range(1, n + 1))
            keep = 1 + int(np.argmax(sizes))
            cell_a = alpha[sl]
            cell_a[lab != keep] = 0.0
core = alpha > 0.95
idx = ndimage.distance_transform_edt(~core, return_distances=False, return_indices=True)
rgb = a[idx[0], idx[1]]
img = Image.fromarray(np.dstack([rgb.astype(np.uint8), (alpha * 255).astype(np.uint8)]), "RGBA")
h = int(round(img.height * W / img.width / 3)) * 3
img = img.resize((W, h), Image.LANCZOS)
img.save(out)
print(out, img.size)
