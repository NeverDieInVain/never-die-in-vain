"""Keep only each cell's own plant in the foliage card atlas (assets/props/painterly_cards.png, 4 x 3):
GPT's sheet let the trees' trunks reach into the row below, so a tuft card carried a stump on its
head. Per cell, every opaque blob except the biggest (and any touching it) is cleared.
python tools/style/clean_cards.py"""
import numpy as np
from PIL import Image
from scipy import ndimage
p = "assets/props/painterly_cards.png"
im = np.array(Image.open(p).convert("RGBA"))
H, W = im.shape[0] // 3, im.shape[1] // 4
for r in range(3):
    for c in range(4):
        cell = im[r * H:(r + 1) * H, c * W:(c + 1) * W]
        a = cell[..., 3] > 24
        lab, n = ndimage.label(ndimage.binary_dilation(a, iterations=2))
        if n <= 1:
            continue
        sizes = ndimage.sum(a, lab, range(1, n + 1))
        keep = 1 + int(np.argmax(sizes))
        drop = (lab != keep)
        cell[..., 3][drop] = 0
        print(f"cell {c},{r}: {n} blobs, kept {int(sizes.max())} px, cleared {int(a[drop].sum())} px")
Image.fromarray(im).save(p)
