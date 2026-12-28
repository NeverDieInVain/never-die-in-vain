"""Key GPT's building damage sheet (docs/art/style/painterly_src/building_damage_gpt.png: 8 decals on #FF00FF, a 4 x 2
grid: scorch, crater cluster, shell hole, crack web / three smashed windows, burnt-out window, spalled corner, soot streak)
into the scars' atlas (assets/props/building_scars.png: 4 x 2 square cells of 256 px), each decal centred in its cell,
scaled to fit, its aspect kept (BuildingScars draws square quads).
The soot's soft edges are un-mixed from the magenta, not cut: a pixel C = a F + (1 - a) M with M the key and F the paint,
F taken as near grey, so a = 1 - (min(R, B) - G) / 255 and F = (C - (1 - a) M) / a: no pink fringe, the soot's fade kept.
python tools/style/key_decals.py SRC.png OUT.png"""
import sys
import numpy as np
from PIL import Image
from scipy import ndimage

src, out = sys.argv[1], sys.argv[2]
CELL = 256
a = np.asarray(Image.open(src).convert("RGB")).astype(np.float32)
H, W = a.shape[:2]
r, g, b = a[..., 0], a[..., 1], a[..., 2]
key = np.clip((np.minimum(r, b) - g) / 255.0, 0.0, 1.0)
alpha = 1.0 - key
alpha = np.clip((alpha - 0.06) / 0.94, 0.0, 1.0)  # (the key's own noise: clear)
M = np.array([255.0, 0.0, 255.0])
fa = np.maximum(alpha, 0.05)[..., None]
F = (a - (1.0 - alpha)[..., None] * M) / fa
F = np.clip(F, 0, 255)
# the un-mix leaves a little magenta in the faint soot: pull red and blue back towards green there
spill = np.minimum(F[..., 0], F[..., 2]) - F[..., 1]
for ch in (0, 2):
    F[..., ch] = np.where(spill > 8.0, F[..., 1] + 8.0 + (F[..., ch] - F[..., 1] - 8.0) * 0.2, F[..., ch])
# and the thin soot (alpha under 0.7) neutral grey: its tint was the key's, not the paint's
grey = (F[..., 0] * 0.3 + F[..., 1] * 0.5 + F[..., 2] * 0.2)[..., None]
k = np.clip((alpha - 0.3) / 0.4, 0.0, 1.0)[..., None]
F = np.minimum(grey, 45.0 + (grey - 45.0) * k) * (1.0 - k) + F * k  # (and dark: the un-mix over-brightens the faintest)
rgba = np.dstack([F, alpha * 255.0]).astype(np.uint8)

atlas = Image.new("RGBA", (CELL * 4, CELL * 2), (0, 0, 0, 0))
cw, ch = W // 4, H // 2
for i in range(8):
    row, col = divmod(i, 4)
    x0, y0 = col * cw, row * ch
    al = alpha[y0:y0 + ch, x0:x0 + cw]
    m = al > 0.08
    lab, n = ndimage.label(ndimage.binary_dilation(m, iterations=8))
    if n == 0:
        continue
    sizes = ndimage.sum(m, lab, range(1, n + 1))
    big = 1 + int(np.argmax(sizes))
    keep = (lab == big)
    ys, xs = np.nonzero(keep & m)
    by0, by1, bx0, bx1 = ys.min(), ys.max(), xs.min(), xs.max()
    cut = rgba[y0 + by0:y0 + by1 + 1, x0 + bx0:x0 + bx1 + 1].copy()
    cut[..., 3] = np.where(keep[by0:by1 + 1, bx0:bx1 + 1], cut[..., 3], 0)
    im = Image.fromarray(cut, "RGBA")
    s = (CELL - 12) / max(im.width, im.height)
    im = im.resize((max(1, int(im.width * s)), max(1, int(im.height * s))), Image.LANCZOS)
    px = col * CELL + (CELL - im.width) // 2
    py = row * CELL + (CELL - im.height) // 2
    atlas.alpha_composite(im, (px, py))
    print("decal %d: %dx%d -> cell %d,%d  w %.2f h %.2f of the cell" % (i, bx1 - bx0 + 1, by1 - by0 + 1, col, row, im.width / CELL, im.height / CELL))
# the clear texels take their nearest painted neighbour's colour (no dark or pink rims in the mips)
arr = np.asarray(atlas).astype(np.float32)
solid = arr[..., 3] > 20
idx = ndimage.distance_transform_edt(~solid, return_distances=False, return_indices=True)
arr[..., :3] = arr[idx[0], idx[1], :3]
Image.fromarray(arr.astype(np.uint8), "RGBA").save(out)
print(out, atlas.size)
