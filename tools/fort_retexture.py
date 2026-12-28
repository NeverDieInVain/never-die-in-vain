"""The Fort-class's hide, legs and purple chitin from GPT's tile textures (the Developer 2026-11-09: "apply proper textures
from gpt to the fort class, legs, body, and purple chitin segments"), docs/art/beta/fort_tiles/*.png, baked into its
atlas in 3D (triplanar on the rest pose: no UV seams, no runtime cost). What each texel is comes from the old atlas's
colour (docs/art/beta/blender/fort_v1_albedo.png, never overwritten) and the legs' vertex groups; everything else (the
red barb, the pink knees, the eyes and mouth) stays as painted. The old atlas's broad colour and creases stay in as a tint.

  godot --headless --script res://tools/fort_dump_uv.gd -- <dir>
  python tools/fort_retexture.py <dir> <out.png> [size]
"""
import sys
import numpy as np
from PIL import Image
from scipy import ndimage as ndi

D, OUT = sys.argv[1], sys.argv[2]
SIZE = int(sys.argv[3]) if len(sys.argv) > 3 else 2048
TILE_M = {"hide": 12.0, "legs": 8.0, "purple": 8.0}
TINT = {"hide": 0.7, "legs": 0.15, "purple": 0.15}  # how far the tile's overall colour is pulled to the old atlas's there
GAIN = {"hide": 1.04, "legs": 1.8, "purple": 1.4}  # (the legs' tile is painted dark, and they stand in their own shade)


def load(n, t):
    return np.fromfile(D + "/" + n + ".bin", t)


pos = load("pos", "<f4").reshape(-1, 3)
uv = load("uv", "<f4").reshape(-1, 4)[:, :2]
idx = load("idx", "<i4").reshape(-1, 3)
grp = load("grp", "<i4")

# Rasterise the triangles into uv space: position, face normal, leg flag per texel.
P = np.zeros((SIZE, SIZE, 3), np.float32)
N = np.zeros((SIZE, SIZE, 3), np.float32)
L = np.zeros((SIZE, SIZE), bool)
F = np.zeros((SIZE, SIZE), bool)
for a, b, c in idx:
    t = uv[[a, b, c]] * SIZE
    x0, y0 = np.floor(t.min(0)).astype(int)
    x1, y1 = np.ceil(t.max(0)).astype(int)
    x0, y0, x1, y1 = max(x0, 0), max(y0, 0), min(x1, SIZE - 1), min(y1, SIZE - 1)
    if x1 < x0 or y1 < y0:
        continue
    d = (t[1, 1] - t[2, 1]) * (t[0, 0] - t[2, 0]) + (t[2, 0] - t[1, 0]) * (t[0, 1] - t[2, 1])
    if abs(d) < 1e-9:
        continue
    X, Y = np.meshgrid(np.arange(x0, x1 + 1) + 0.5, np.arange(y0, y1 + 1) + 0.5)
    w0 = ((t[1, 1] - t[2, 1]) * (X - t[2, 0]) + (t[2, 0] - t[1, 0]) * (Y - t[2, 1])) / d
    w1 = ((t[2, 1] - t[0, 1]) * (X - t[2, 0]) + (t[0, 0] - t[2, 0]) * (Y - t[2, 1])) / d
    w2 = 1.0 - w0 - w1
    m = (w0 >= -0.02) & (w1 >= -0.02) & (w2 >= -0.02)
    if not m.any():
        continue
    py, px = (Y[m] - 0.5).astype(int), (X[m] - 0.5).astype(int)
    P[py, px] = w0[m, None] * pos[a] + w1[m, None] * pos[b] + w2[m, None] * pos[c]
    n = np.cross(pos[b] - pos[a], pos[c] - pos[a])
    N[py, px] = n / max(np.linalg.norm(n), 1e-6)
    L[py, px] = grp[a] >= 10
    F[py, px] = True
print("filled %.1f%% of the atlas" % (100.0 * F.mean()))

# The old atlas, its class masks.
old = np.asarray(Image.open("docs/art/beta/blender/fort_v1_albedo.png").convert("RGB").resize((SIZE, SIZE), Image.LANCZOS), np.float32) / 255.0
r, g, b = old[..., 0], old[..., 1], old[..., 2]
lum = 0.3 * r + 0.59 * g + 0.11 * b


def ss(a, b, x):
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3 - 2 * t)


purple = ss(0.0, 0.07, b - r) * ss(0.0, 0.05, b - g)
red = ss(0.4, 0.5, r) * ss(0.24, 0.16, g) * ss(0.24, 0.16, b)  # (the barb: stays exactly as it is, FortClass finds it by this)
pink = ss(0.5, 0.65, r) * ss(0.07, 0.16, r - g) * ss(0.05, 0.14, b - g) * (1 - red)  # (the knee rings)
maroon = ss(0.03, 0.09, r - b) * ss(0.42, 0.3, lum) * ss(0.05, 0.12, r - g)
legs = np.maximum(maroon, 0) * (1 - purple) * (1 - red) * (1 - pink)
dark = ss(0.09, 0.03, lum)  # (eyes, the mouth's depths)
hide = np.clip(1 - purple - legs - red - pink, 0, 1) * (1 - dark)
purple *= 1 - dark
legs *= 1 - dark

# Blurs only over the filled texels, so the atlas's empty gutters don't leak in.
def wblur(a, s):
    w = ndi.gaussian_filter(F.astype(np.float32), s)
    return np.dstack([ndi.gaussian_filter(a[..., k] * F, s) for k in range(3)]) / np.maximum(w[..., None], 1e-3)


broad = wblur(old, SIZE / 64.0)
fine = wblur(old, SIZE / 512.0)
crease = np.clip((0.3 * fine[..., 0] + 0.59 * fine[..., 1] + 0.11 * fine[..., 2]) / np.maximum(0.3 * broad[..., 0] + 0.59 * broad[..., 1] + 0.11 * broad[..., 2], 1e-3), 0.55, 1.25)


def triplanar(tile, metres):
    t = np.asarray(Image.open("docs/art/beta/fort_tiles/%s.png" % tile).convert("RGB"), np.float32) / 255.0
    h, w = t.shape[:2]

    def at(u, v):
        return np.dstack([ndi.map_coordinates(t[..., k], [(v / metres % 1.0) * h, (u / metres % 1.0) * w], order=1, mode="grid-wrap") for k in range(3)])

    bl = np.abs(N) ** 6
    bl /= np.maximum(bl.sum(-1, keepdims=True), 1e-5)
    x = P[..., 0]; y = P[..., 1]; z = P[..., 2]
    return at(z, -y) * bl[..., 0:1] + at(x, z) * bl[..., 1:2] + at(x + 13.7, -y) * bl[..., 2:3], t.mean((0, 1))


out = old.copy()
for name, mask in (("hide", hide), ("legs", legs), ("purple", purple)):
    c, mean = triplanar(name, TILE_M[name])
    # The tile's detail, its overall colour pulled part way to what the atlas had there.
    region = broad / np.maximum(mean, 1e-3)
    tint = region ** TINT[name]
    c = np.clip(c * tint * crease[..., None] * GAIN[name], 0, 1)
    m = mask[..., None]
    out = out * (1 - m) + c * m

# Bleed the texels out into the gutters (mips, filtering).
ind = ndi.distance_transform_edt(~F, return_distances=False, return_indices=True)
out = out[ind[0], ind[1]]
Image.fromarray((np.clip(out, 0, 1) * 255 + 0.5).astype(np.uint8)).save(OUT)
print("wrote", OUT, "hide %.0f%% legs %.0f%% purple %.0f%% of the filled texels" % tuple(100 * m[F].mean() for m in (hide, legs, purple)))
