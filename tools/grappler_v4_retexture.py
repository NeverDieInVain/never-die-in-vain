"""The Grappler v4's texture (the Developer 2026-11-14: "put on the texture you did previously, hooves need a BIG texture,
texture the claws and black spikes too"): its own Meshy bake (docs/art/beta/blender/grappler_v4_albedo.png, never
overwritten) with GPT's tiles (docs/art/beta/grappler_tiles) laid on in 3D (triplanar on the rest pose, no UV seams, no
runtime cost):
  - the pale flesh: the skin tile's fine detail only, 1.5x (as v3's chosen "detail" try), its folds kept;
  - the claws: the rock tile's fine detail over their own Meshy chitin, pulled a little toward slate;
  - the other black (the spikes and cones, the cables): the rock tile laid on, dark slate;
  - the hooves: the hoof tile laid on big and bold (1.2 m across, its contrast up).
The atlas's alpha (wetness) is kept.

  godot --headless --script res://tools/fort_dump_uv.gd -- <dir> grappler
  python tools/grappler_v4_retexture.py <dir> <out.png> [size]
  godot --headless --script res://tools/fort_apply_albedo.gd -- <out.png> grappler
"""
import sys
import numpy as np
from PIL import Image
from scipy import ndimage as ndi

D, OUT = sys.argv[1], sys.argv[2]
SIZE = int(sys.argv[3]) if len(sys.argv) > 3 else 4096
SRC = "docs/art/beta/blender/grappler_v4_albedo.png"
TD = "docs/art/beta/grappler_tiles/"
FLESH_K, CLAW_K = 1.5, 1.6
HOOF_M, HOOF_CONTRAST, HOOF_TOP = 1.2, 1.3, 1.75
GV_CLUB, GV_LEG = (20, 21), (10, 11, 12, 13)


def load(n, t):
    return np.fromfile(D + "/" + n + ".bin", t)


pos = load("pos", "<f4").reshape(-1, 3)
uv = load("uv", "<f4").reshape(-1, 4)[:, :2]
idx = load("idx", "<i4").reshape(-1, 3)
grp = load("grp", "<i4")
P = np.zeros((SIZE, SIZE, 3), np.float32)
N = np.zeros((SIZE, SIZE, 3), np.float32)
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
    if abs(d) < 1e-9 or abs(d) > 0.004 * SIZE * SIZE:
        continue  # (a degenerate or atlas-spanning triangle: nothing to paint)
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
    G[py, px] = grp[a]
    F[py, px] = True
print("filled %.1f%% of the atlas" % (100.0 * F.mean()))

src = np.asarray(Image.open(SRC).convert("RGBA").resize((SIZE, SIZE), Image.LANCZOS), np.float32) / 255.0
old, alpha = src[..., :3], src[..., 3]
r, g, b = old[..., 0], old[..., 1], old[..., 2]
lum = 0.3 * r + 0.59 * g + 0.11 * b


def ss(a, b_, x):
    t = np.clip((x - a) / (b_ - a), 0.0, 1.0)
    return t * t * (3 - 2 * t)


def wblur(a, s):
    w = ndi.gaussian_filter(F.astype(np.float32), s)
    return np.dstack([ndi.gaussian_filter(a[..., k] * F, s) for k in range(a.shape[-1])]) / np.maximum(w[..., None], 1e-3)


fine = wblur(old, SIZE / 512.0)
lum_s = 0.3 * fine[..., 0] + 0.59 * fine[..., 1] + 0.11 * fine[..., 2]
teeth = ss(0.06, 0.14, g - b) * ss(0.8, 0.9, g / np.maximum(r, 0.02)) * ss(0.3, 0.45, lum)
leg = np.isin(G, GV_LEG)
claw = np.isin(G, GV_CLUB).astype(np.float32)
hoof = leg * ss(HOOF_TOP + 0.25, HOOF_TOP - 0.15, P[..., 1])
dark = ss(0.36, 0.26, lum_s) * (1 - claw) * (1 - hoof) * (1 - teeth)
flesh = np.clip(1 - claw - hoof - dark - teeth, 0, 1)


def tile(name):
    return np.asarray(Image.open(TD + name).convert("RGB"), np.float32) / 255.0


def highpass(t):
    lo = np.dstack([ndi.gaussian_filter(t[..., k], t.shape[0] / 24.0, mode="wrap") for k in range(3)])
    return np.clip(t / np.maximum(lo, 1e-3), 0.5, 1.6)


def triplanar(t, metres):
    h, w = t.shape[:2]

    def at(u, v):
        return np.dstack([ndi.map_coordinates(t[..., k], [(v / metres % 1.0) * h, (u / metres % 1.0) * w], order=1, mode="grid-wrap") for k in range(3)])
    bl = np.abs(N) ** 6
    bl /= np.maximum(bl.sum(-1, keepdims=True), 1e-5)
    x, y, z = P[..., 0], P[..., 1], P[..., 2]
    return at(z, -y) * bl[..., 0:1] + at(x, z) * bl[..., 1:2] + at(x + 13.7, -y) * bl[..., 2:3]


out = old.copy()
# flesh: the skin's fine detail
fd = triplanar(highpass(tile("flesh.png")), 3.0)
out = out * (1.0 + (fd - 1.0) * FLESH_K * flesh[..., None])
# claws: the rock's fine detail over their own chitin, a touch toward slate
rock = tile("rock.png")
rd = triplanar(highpass(rock), 3.0)
slate = rock.mean((0, 1))
cl = out * (1.0 + (rd - 1.0) * CLAW_K)
cl = cl * 0.75 + slate * 0.6 * 0.25
out = out * (1 - claw[..., None]) + np.clip(cl, 0, 1) * claw[..., None]
# the other black: the rock laid on, dark slate
rk = np.clip(triplanar(rock, 2.5) * 0.75, 0, 1)
out = out * (1 - dark[..., None] * 0.85) + rk * dark[..., None] * 0.85
# hooves: the hoof tile, big and bold
ht = tile("hoof.png")
hm = ht.mean((0, 1))
hb = np.clip(hm + (triplanar(ht, HOOF_M) - hm) * HOOF_CONTRAST, 0, 1)
out = out * (1 - hoof[..., None]) + hb * hoof[..., None]

ind = ndi.distance_transform_edt(~F, return_distances=False, return_indices=True)
out = out[ind[0], ind[1]]
alpha = alpha[ind[0], ind[1]]
Image.fromarray((np.dstack([np.clip(out, 0, 1), alpha]) * 255 + 0.5).astype(np.uint8), "RGBA").save(OUT)
print("wrote", OUT, "flesh %.0f%% claw %.0f%% dark %.0f%% hoof %.0f%% of the filled texels" % tuple(100 * m[F].mean() for m in (flesh, claw, dark, hoof)))
