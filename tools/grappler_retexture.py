"""The Grappler-class's flesh, rocky plates and hooves from GPT's tile textures (the Developer 2026-11-13: "give him
proper chatgpt textures for his size and scale, the main body, his rocky bits, hooves"), docs/art/beta/grappler_tiles/
*.png, baked into its atlas in 3D (triplanar on the rest pose, at the tiles' real-world size: no UV seams, no runtime
cost). What each texel is comes from the Meshy atlas's colour (docs/art/beta/blender/grappler_v3_albedo.png, never
overwritten) and the legs' damage groups (the hooves: the legs' last metre); the teeth and the mouth's depths stay as
painted, the atlas's alpha (wetness) is kept, and its broad colour and creases stay in as a tint. As
tools/fort_retexture.py.

  godot --headless --script res://tools/fort_dump_uv.gd -- <dir> grappler
  python tools/grappler_retexture.py <dir> <out.png> [size] [flesh,rock,hoof | detail] [detail strength] [flesh,rock,hoof]
  godot --headless --script res://tools/fort_apply_albedo.gd -- <out.png> grappler
"""
import sys
import numpy as np
from PIL import Image
from scipy import ndimage as ndi

D, OUT = sys.argv[1], sys.argv[2]
SIZE = int(sys.argv[3]) if len(sys.argv) > 3 else 4096
SRC = "docs/art/beta/blender/grappler_v3_albedo.png"
TILE_M = {"flesh": 5.0, "rock": 4.0, "hoof": 2.0}  # (the tiles' real-world width, as briefed)
TINT = {"flesh": 1.0, "rock": 0.0, "hoof": 0.0}  # (the Developer 2026-11-14: "redo the dark bits, theyve gone very light": the flesh keeps the atlas's own colour, its darks dark) how far the tile's overall colour is pulled to the old atlas's there
GAIN = {"flesh": 1.0, "rock": 0.6, "hoof": 0.5}  # (the Developer 2026-11-14: "the hooves, the shoulders, the spikes, and the claw, all should be darker by a lot")
FLAT = {"flesh": 0.35, "rock": 0.0, "hoof": 0.0}  # (GPT check: the flesh too contrasty, crumpled: its detail and the creases eased this much)
HOOF_Y = (3.2, 2.4)  # (the legs' lower parts: hoof below ~2.4 m, blended up to ~3.2 m, the line wavering)


def load(n, t):
    return np.fromfile(D + "/" + n + ".bin", t)


pos = load("pos", "<f4").reshape(-1, 3)
uv = load("uv", "<f4").reshape(-1, 4)[:, :2]
idx = load("idx", "<i4").reshape(-1, 3)
grp = load("grp", "<i4")
leg = (grp >= 10) & (grp < 20)

P = np.zeros((SIZE, SIZE, 3), np.float32)
N = np.zeros((SIZE, SIZE, 3), np.float32)
L = np.zeros((SIZE, SIZE), bool)
G = np.zeros((SIZE, SIZE), np.int32)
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
    L[py, px] = leg[a] or leg[b] or leg[c]
    G[py, px] = grp[a]
    F[py, px] = True
print("filled %.1f%% of the atlas" % (100.0 * F.mean()))

src = Image.open(SRC).convert("RGBA").resize((SIZE, SIZE), Image.LANCZOS)
old4 = np.asarray(src, np.float32) / 255.0
old, alpha = old4[..., :3], old4[..., 3]
r, g, b = old[..., 0], old[..., 1], old[..., 2]
lum = 0.3 * r + 0.59 * g + 0.11 * b


def ss(a, b, x):
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3 - 2 * t)


def wblur(a, s):
    w = ndi.gaussian_filter(F.astype(np.float32), s)
    return np.dstack([ndi.gaussian_filter(a[..., k] * F, s) for k in range(a.shape[-1])]) / np.maximum(w[..., None], 1e-3)


broad = wblur(old, SIZE / 64.0)
fine = wblur(old, SIZE / 512.0)
blum = 0.3 * broad[..., 0] + 0.59 * broad[..., 1] + 0.11 * broad[..., 2]
crease = np.clip((0.3 * fine[..., 0] + 0.59 * fine[..., 1] + 0.11 * fine[..., 2]) / np.maximum(blum, 1e-3), 0.6, 1.2)

teeth = ss(0.06, 0.14, g - b) * ss(0.8, 0.9, g / np.maximum(r, 0.02)) * ss(0.3, 0.45, lum) * (G == 3)  # (the yellow grin)
deep = ss(0.06, 0.02, lum) * (G == 3)  # (the mouth's depths: the face only)
# The rock by the atlas's colour, smoothed a little so the Meshy banding's light stripes don't punch flesh holes in it:
# dark and grey or bluish. Dark and red is the flesh's own shade (its folds), the two apart by hue for its brightness.
lum_s = 0.3 * fine[..., 0] + 0.59 * fine[..., 1] + 0.11 * fine[..., 2]
red_k = (fine[..., 0] - fine[..., 2]) / np.maximum(lum_s, 0.02)
rock = ss(0.4, 0.28, lum_s) * ss(0.2, 0.08, red_k)
# The shoulders (the plates and the arms' groups), the claws and the spikes: rock all over, only the bright red tips kept as flesh.
claw = np.isin(G, (2, 4, 8, 9, 20, 21))
tips = ss(0.4, 0.5, r) * ss(0.22, 0.32, r - g)  # (the claws' bright red tips)
rock = np.maximum(rock, claw * (1 - tips))
wob = 0.25 * np.sin(P[..., 0] * 2.3 + P[..., 2] * 1.7) + 0.15 * np.sin(P[..., 2] * 4.1 - P[..., 0] * 3.3)
hoof = L * ss(HOOF_Y[0], HOOF_Y[1], P[..., 1] + wob)
keep = np.clip(teeth + deep, 0, 1)
hoof = hoof * (1 - keep)
rock = rock * (1 - hoof) * (1 - keep)
flesh = np.clip(1 - rock - hoof - keep, 0, 1)


def triplanar(tile, metres):
    t = np.asarray(Image.open("docs/art/beta/grappler_tiles/%s.png" % tile).convert("RGB"), np.float32) / 255.0
    h, w = t.shape[:2]

    def at(u, v):
        return np.dstack([ndi.map_coordinates(t[..., k], [(v / metres % 1.0) * h, (u / metres % 1.0) * w], order=1, mode="grid-wrap") for k in range(3)])

    bl = np.abs(N) ** 6
    bl /= np.maximum(bl.sum(-1, keepdims=True), 1e-5)
    x = P[..., 0]; y = P[..., 1]; z = P[..., 2]
    return at(z, -y) * bl[..., 0:1] + at(x, z) * bl[..., 1:2] + at(x + 13.7, -y) * bl[..., 2:3], t.mean((0, 1))


out = old.copy()
# Which tiles, laid how: "flesh,rock,hoof" lays them (their colour over the atlas's); "detail" (the Developer
# 2026-11-14: the skin alone "wipes out the existing detail too much") keeps the atlas exactly as it is and adds
# only the skin tile's fine detail on the pink parts: the tile over its own blur (pores, small wrinkles, the veins'
# tint), DETAIL_K strong, at DETAIL_M across.
ONLY = sys.argv[4].split(",") if len(sys.argv) > 4 else ["flesh", "rock", "hoof"]
DETAIL_K = float(sys.argv[5]) if len(sys.argv) > 5 else 0.8
DETAIL_M = 3.0
if "detail" in ONLY:
    src_t = np.asarray(Image.open("docs/art/beta/grappler_tiles/flesh.png").convert("RGB"), np.float32) / 255.0
    lo = np.dstack([ndi.gaussian_filter(src_t[..., k], src_t.shape[0] / 24.0, mode="wrap") for k in range(3)])
    hp = np.clip(src_t / np.maximum(lo, 1e-3), 0.5, 1.6)
    Image.fromarray((np.clip(hp * 0.5, 0, 1) * 255 + 0.5).astype(np.uint8)).save("docs/art/beta/grappler_tiles/flesh_detail.png")
    c, _ = triplanar("flesh_detail", DETAIL_M)
    c = c * 2.0
    m = flesh[..., None]
    out = out * (1.0 + (c - 1.0) * DETAIL_K * m)
for name, mask in (("flesh", flesh), ("rock", rock), ("hoof", hoof)):
    if name not in ONLY:
        continue
    c, mean = triplanar(name, TILE_M[name])
    tint = (broad / np.maximum(mean, 1e-3)) ** TINT[name]
    c = c + (mean - c) * FLAT[name]
    cr = 1.0 + (crease[..., None] - 1.0) * (1.0 - FLAT[name])
    c = np.clip(c * tint * cr * GAIN[name], 0, 1)
    m = mask[..., None]
    out = out * (1 - m) + c * m

ind = ndi.distance_transform_edt(~F, return_distances=False, return_indices=True)
out = out[ind[0], ind[1]]
alpha = alpha[ind[0], ind[1]]
img = np.dstack([np.clip(out, 0, 1), alpha])
Image.fromarray((img * 255 + 0.5).astype(np.uint8), "RGBA").save(OUT)
print("wrote", OUT, "flesh %.0f%% rock %.0f%% hoof %.0f%% kept %.0f%% of the filled texels" % tuple(100 * m[F].mean() for m in (flesh, rock, hoof, keep)))
