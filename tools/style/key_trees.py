"""Key GPT's painted tree sheet (docs/art/style/painterly_src/tree_parts_gpt.png: 8 cut-outs on #FF00FF,
4 whole trees over 4 foliage cards, not quite on a grid) into the trees' card atlas
(assets/props/painterly_trees.png: 4 x 2 cells of 384 x 512):
  row 0: sugi, broadleaf (keyaki), bamboo, red pine: whole trees, the trunk's foot at the bottom centre
         of the cell (2% up), scaled to fit; the foliage cards' frames in Props are measured off these
  row 1: sugi foliage mass, broadleaf leaf clump, sugi crown from above, broadleaf crown from above:
         centred, scaled to fit.
Keyed strictly at the source's size (magenta-ish = clear; edges take the nearest solid pixel's colour, no
pink fringe for the mips; magenta spill on leaf tips pulled back to green), each subject found as one blob.
Prints each tile's filled extent (u0 u1 v0 v1 in the cell, 0..1) for scripts/props.gd.
python tools/style/key_trees.py SRC.png OUT.png
With --append BASE.png: the new 8 go in 4 more columns to the right of BASE's (2026-11-20: the street trees,
docs/art/style/painterly_src/street_trees_gpt.png: ginkgo, cherry, camphor, plane, over their leaf clumps, into
columns 4-7 of assets/props/painterly_trees.png, now 8 x 2 cells).
python tools/style/key_trees.py docs/art/style/painterly_src/street_trees_gpt.png assets/props/painterly_trees.png --append BASE.png"""
import sys
import numpy as np
from PIL import Image
from scipy import ndimage

src, out = sys.argv[1], sys.argv[2]
base = sys.argv[sys.argv.index("--append") + 1] if "--append" in sys.argv else None
CW, CH = 384, 512
a = np.asarray(Image.open(src).convert("RGB")).astype(np.float32)
r, g, b = a[..., 0], a[..., 1], a[..., 2]
mag = np.minimum(r, b) - g
alpha = 1.0 - np.clip((mag + 5.0) / 45.0, 0.0, 1.0)
solid = alpha > 0.5
core = alpha > 0.95
idx = ndimage.distance_transform_edt(~core, return_distances=False, return_indices=True)
rgb = a[idx[0], idx[1]]
spill = np.minimum(rgb[..., 0], rgb[..., 2]) - rgb[..., 1]
for ch in (0, 2):
    rgb[..., ch] = np.where(spill > -6.0, np.minimum(rgb[..., ch], rgb[..., 1] - 6.0), rgb[..., ch])
rgb = np.clip(rgb, 0, 255)
rgba = np.dstack([rgb, alpha * 255.0]).astype(np.uint8)

lab, n = ndimage.label(ndimage.binary_dilation(solid, iterations=6))
sizes = ndimage.sum(solid, lab, range(1, n + 1))
keep = [1 + i for i in np.argsort(sizes)[::-1][:8]]
blobs = []
for k in keep:
    ys, xs = np.nonzero((lab == k) & solid)
    blobs.append([k, xs.min(), xs.max(), ys.min(), ys.max(), xs.mean(), ys.mean()])
H = a.shape[0]
blobs.sort(key=lambda e: (0 if e[6] < H * 0.55 else 1, e[5]))
C0 = 0
if base:
    bim = Image.open(base).convert("RGBA")
    C0 = bim.width // CW
    atlas = Image.new("RGBA", (bim.width + CW * 4, CH * 2), (0, 0, 0, 0))
    atlas.paste(bim, (0, 0))
else:
    atlas = Image.new("RGBA", (CW * 4, CH * 2), (0, 0, 0, 0))
for i, (k, x0, x1, y0, y1, mx, my) in enumerate(blobs):
    row, col = divmod(i, 4)
    col += C0
    m = (lab == k)
    cut = rgba[y0:y1 + 1, x0:x1 + 1].copy()
    cut[..., 3] = np.where(m[y0:y1 + 1, x0:x1 + 1], cut[..., 3], 0)
    im = Image.fromarray(cut, "RGBA")
    w, h = x1 - x0 + 1, y1 - y0 + 1
    if row == 0:
        # the trunk's foot: the solid pixels in the bottom 2% of the blob
        ys, xs = np.nonzero(m[y1 - max(3, h // 50):y1 + 1, x0:x1 + 1] & solid[y1 - max(3, h // 50):y1 + 1, x0:x1 + 1])
        fx = xs.mean()
        half = max(fx, w - fx)
        s = min((CW * 0.5 - 4) / half, (CH * 0.97) / h)
        im = im.resize((max(1, int(w * s)), max(1, int(h * s))), Image.LANCZOS)
        px = int(round(col * CW + CW * 0.5 - fx * s))
        py = int(round(row * CH + CH * 0.98 - h * s))
    else:
        s = min((CW - 8) / w, (CH - 8) / h)
        im = im.resize((max(1, int(w * s)), max(1, int(h * s))), Image.LANCZOS)
        px = int(round(col * CW + (CW - im.width) * 0.5))
        py = int(round(row * CH + (CH - im.height) * 0.5))
    atlas.alpha_composite(im, (px, py))
    print("tile %d,%d u %.3f-%.3f v %.3f-%.3f" % (col, row, (px - col * CW) / CW, (px - col * CW + im.width) / CW,
        (py - row * CH) / CH, (py - row * CH + im.height) / CH))
# (the cleared texels take their neighbour's colour too, so the mips never darken the edges)
arr = np.asarray(atlas).astype(np.float32)
solid2 = arr[..., 3] > 127
idx2 = ndimage.distance_transform_edt(~solid2, return_distances=False, return_indices=True)
arr[..., :3] = arr[idx2[0], idx2[1], :3]
Image.fromarray(arr.astype(np.uint8), "RGBA").save(out)
print(out, atlas.size)
