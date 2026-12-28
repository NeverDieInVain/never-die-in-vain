"""The Grappler v5 texture try (the Developer 2026-11-14: "textures first lets see what you can do"): Meshy's own
albedo for their GPT-simplified model, on its own UVs at the decimated mesh (tools/blender/grappler_v5_prep.py dumps it),
with GPT's tiles (docs/art/beta/grappler_tiles) laid on in 3D as v4's (tools/grappler_v4_retexture.py):
  - the pale flesh: the skin tile's fine detail, 1.5x (the strength picked on v3);
  - the claws (the two biggest dark pieces): the rock tile laid on at its own darkness, contrast up (Meshy's are flat black);
  - the spikes and the other dark: the rock tile laid on smaller, a little darker;
  - the hooves (the dark pieces on the ground): the hoof tile laid on big and bold.
What each triangle is comes from Meshy's colour there (dark or not) and the dark pieces' size and height.

  python tools/grappler_v5_retexture.py <dump dir> <out.png> [size]
"""
import sys

import numpy as np
from PIL import Image
from scipy import ndimage as ndi
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components

D, OUT = sys.argv[1], sys.argv[2]
SIZE = int(sys.argv[3]) if len(sys.argv) > 3 else 4096
SRC = "models-inbox/grappler/horror/Meshy_AI_Pale_Horned_Horror_20261114_texture_fbx/Meshy_AI_Pale_Horned_Horror_20261114_texture.png"
TD = "docs/art/beta/grappler_tiles/"
FLESH_K, CLAW_K = float(__import__("os").environ.get("V5_FLESH_K", "2.5")), 1.6
import os
FLESH_TILE = os.environ.get("V5_FLESH", "flesh_leather.png")  # (the Developer 2026-11-14: flesh.png "reads as a bit too .. scribbly... try something more akin to leather but still that weird color")
HOOF_M, HOOF_CONTRAST = 1.2, 1.3

pos = np.fromfile(D + "/pos.bin", "<f4").reshape(-1, 3, 3)  # (Blender frame: z up)
uv = np.fromfile(D + "/uv.bin", "<f4").reshape(-1, 3, 2)
nt = len(pos)
src = np.asarray(Image.open(SRC).convert("RGBA").resize((SIZE, SIZE), Image.LANCZOS), np.float32) / 255.0
old, alpha = src[..., :3], src[..., 3]
lum = 0.3 * old[..., 0] + 0.59 * old[..., 1] + 0.11 * old[..., 2]
lum_s = ndi.gaussian_filter(lum, SIZE / 512.0)

# what each triangle is: dark at its middle, then the dark pieces by size and height
c = uv.mean(1) % 1.0
tl = lum_s[np.clip(((1 - c[:, 1]) * SIZE).astype(int), 0, SIZE - 1), np.clip((c[:, 0] * SIZE).astype(int), 0, SIZE - 1)]
dark = tl < 0.3
key = np.round(pos.reshape(-1, 3) * 1000).astype(np.int64)
_, vid = np.unique(key, axis=0, return_inverse=True)
vid = vid.reshape(-1, 3)
di = np.nonzero(dark)[0]
rows = np.repeat(np.arange(len(di)), 3)
A = coo_matrix((np.ones(len(rows)), (rows, vid[di].ravel())), shape=(len(di), vid.max() + 1)).tocsr()
ncomp, lab = connected_components(A @ A.T, directed=False)
size = np.bincount(lab)
zmin = np.array([pos[di[lab == k]][..., 2].min() for k in range(ncomp)])
cls = np.zeros(nt, np.int32)  # 0 flesh, 1 claw, 2 dark/spike, 3 hoof
claws = np.argsort(-size)[:2]
for k in range(ncomp):
    sel = di[lab == k]
    cls[sel] = 1 if k in claws else (3 if zmin[k] < 0.6 else 2)
print("dark pieces %d: claws %s tris, hooves %d pieces" % (ncomp, size[claws].tolist(), int((zmin < 0.6).sum() - np.isin(claws, np.nonzero(zmin < 0.6)[0]).sum())))

P = np.zeros((SIZE, SIZE, 3), np.float32)
N = np.zeros((SIZE, SIZE, 3), np.float32)
C = np.full((SIZE, SIZE), -1, np.int32)
for i in range(nt):
    t = uv[i] * SIZE
    t = np.stack([t[:, 0], SIZE - t[:, 1]], 1)  # (image rows top-down)
    x0, y0 = np.floor(t.min(0)).astype(int)
    x1, y1 = np.ceil(t.max(0)).astype(int)
    x0, y0, x1, y1 = max(x0, 0), max(y0, 0), min(x1, SIZE - 1), min(y1, SIZE - 1)
    if x1 < x0 or y1 < y0:
        continue
    d = (t[1, 1] - t[2, 1]) * (t[0, 0] - t[2, 0]) + (t[2, 0] - t[1, 0]) * (t[0, 1] - t[2, 1])
    if abs(d) < 1e-9 or abs(d) > 0.004 * SIZE * SIZE:
        continue
    X, Y = np.meshgrid(np.arange(x0, x1 + 1) + 0.5, np.arange(y0, y1 + 1) + 0.5)
    w0 = ((t[1, 1] - t[2, 1]) * (X - t[2, 0]) + (t[2, 0] - t[1, 0]) * (Y - t[2, 1])) / d
    w1 = ((t[2, 1] - t[0, 1]) * (X - t[2, 0]) + (t[0, 0] - t[2, 0]) * (Y - t[2, 1])) / d
    w2 = 1.0 - w0 - w1
    m = (w0 >= -0.02) & (w1 >= -0.02) & (w2 >= -0.02)
    if not m.any():
        continue
    py, px = (Y[m] - 0.5).astype(int), (X[m] - 0.5).astype(int)
    a, b, cc = pos[i]
    P[py, px] = w0[m, None] * a + w1[m, None] * b + w2[m, None] * cc
    n = np.cross(b - a, cc - a)
    N[py, px] = n / max(np.linalg.norm(n), 1e-6)
    C[py, px] = cls[i]
F = C >= 0
print("filled %.1f%% of the atlas" % (100.0 * F.mean()))


def ss(a, b_, x):
    t = np.clip((x - a) / (b_ - a), 0.0, 1.0)
    return t * t * (3 - 2 * t)


r, g, b = old[..., 0], old[..., 1], old[..., 2]
teeth = ss(0.06, 0.14, g - b) * ss(0.8, 0.9, g / np.maximum(r, 0.02)) * ss(0.3, 0.45, lum)
claw = (C == 1).astype(np.float32)
hoof = (C == 3).astype(np.float32)
# (the dark, by the texel's own colour as well as its triangle's: the edges between pale and dark follow the paint)
dk = ss(0.36, 0.26, lum_s) * (1 - claw) * (1 - hoof) * (1 - teeth)
flesh = np.clip(1 - claw - hoof - dk - teeth, 0, 1)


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
    return at(y, -z) * bl[..., 0:1] + at(x, y) * bl[..., 2:3] + at(x + 13.7, -z) * bl[..., 1:2]


out = old.copy()
fd = triplanar(highpass(tile(FLESH_TILE)), 3.0)
out = out * (1.0 + (fd - 1.0) * FLESH_K * flesh[..., None])
# (V5_FLESH_LAY 0..1: the panel's own colour laid on the flesh too, not just its detail - Meshy's creases kept in it;
# the Developer 2026-11-15: "trial a few different texture panels ... try the pinky gooey one you did originally")
FLESH_LAY = float(os.environ.get("V5_FLESH_LAY", "0"))
if FLESH_LAY > 0.0:
    _cr = np.clip(lum_s / np.maximum(ndi.gaussian_filter(lum_s, SIZE / 96.0), 0.02), 0.6, 1.3)[..., None]
    laid = np.clip(triplanar(tile(FLESH_TILE), 3.0) * _cr, 0, 1)
    out = out * (1 - FLESH_LAY * flesh[..., None]) + laid * FLESH_LAY * flesh[..., None]
rock = tile("rock.png")
rmean = rock.mean((0, 1))
# (Meshy painted the claws and spikes near-black, flat: a detail overlay multiplied on black shows nothing, so the rock
# itself is laid on at its own darkness, its contrast up, Meshy's creases kept in it)
crease = np.clip(lum_s / np.maximum(ndi.gaussian_filter(lum_s, SIZE / 96.0), 0.02), 0.6, 1.3)[..., None]
rc = np.clip((rmean + (triplanar(rock, 3.0) - rmean) * CLAW_K) * crease, 0, 1)
out = out * (1 - claw[..., None] * 0.9) + rc * claw[..., None] * 0.9
# (the Developer 2026-11-14: "make sure the black horn things on the back get the claw texture", "and the spikes": the
# same rock, size and contrast as the claws)
out = out * (1 - dk[..., None] * 0.9) + rc * dk[..., None] * 0.9
ht = tile("hoof.png")
hm = ht.mean((0, 1))
hb = np.clip(hm + (triplanar(ht, HOOF_M) - hm) * HOOF_CONTRAST, 0, 1)
out = out * (1 - hoof[..., None]) + hb * hoof[..., None]

# (the Developer 2026-11-14: it "still reads as just very plain pink" - Meshy painted it one even pink. Three layers of
# light and dark on the flesh: the folds' shadow baked from the full model, big blotches of colour, and a darker underside)
import os as _os
AO = _os.environ.get("V5_AO", "models-inbox/grappler/horror/horror_15000_ao.png")
AO_K = float(_os.environ.get("V5_AO_K", "0.85"))
MOTTLE_K = float(_os.environ.get("V5_MOTTLE_K", "1.0"))
UNDER_K = float(_os.environ.get("V5_UNDER_K", "1.0"))
fl = flesh[..., None]
if AO and _os.path.exists(AO):
    ao = np.asarray(Image.open(AO).convert("L").resize((SIZE, SIZE), Image.LANCZOS), np.float32)[..., None] / 255.0
    shade = np.array((0.50, 0.40, 0.50), np.float32)  # (the folds' depths: a mauve-grey, not black)
    cav = np.clip((1.0 - ao) * 1.3, 0, 1) * AO_K
    out = out * (1 - cav * (0.35 + 0.65 * fl)) + out * shade * cav * (0.35 + 0.65 * fl)
# blotches: a smooth noise in 3D, two sizes: warm bruise-pink one way, grey mauve the other, a little lighter / darker
rng = np.random.default_rng(7)


def smooth_tile(n, s):
    t = ndi.gaussian_filter(rng.standard_normal((n, n)).astype(np.float32), s, mode="wrap")
    t = (t - t.mean()) / (t.std() * 2.2)
    return np.repeat(np.clip(t, -1, 1)[..., None], 3, -1)


n1 = triplanar(smooth_tile(256, 18), 9.0)[..., :1]
n2 = triplanar(smooth_tile(256, 10), 2.8)[..., :1]
warm = np.array((0.98, 0.80, 0.82), np.float32)
grey = np.array((0.84, 0.82, 0.92), np.float32)
b1 = np.clip(n1, 0, 1) * 0.9 * MOTTLE_K
b2 = np.clip(-n1, 0, 1) * 0.9 * MOTTLE_K
tint = (1 - b1 - b2) + warm * b1 + grey * b2
tint = tint * (1.0 + 0.10 * n2 * MOTTLE_K)
out = out * (1 - fl) + out * tint * fl
# the underside darker (facing down, and low down), the back a touch paler
nz = N[..., 2:3]
zz = P[..., 2:3]
down = np.clip(ss(0.25, -0.75, nz) * 0.85 + ss(6.5, 2.0, zz) * 0.45, 0, 1) * UNDER_K
under = np.array((0.70, 0.62, 0.70), np.float32)
out = out * (1 - down * fl) + out * under * down * fl
up = ss(0.3, 0.9, nz) * ss(7.0, 12.0, zz) * UNDER_K
out = out * (1 + 0.05 * up * fl)

out = out * F[..., None] + old * (~F)[..., None]  # (texels no triangle covers: Meshy's own, untouched)
Image.fromarray((np.dstack([np.clip(out, 0, 1), alpha]) * 255 + 0.5).astype(np.uint8), "RGBA").save(OUT)
print("wrote", OUT, "flesh %.0f%% claw %.0f%% dark %.0f%% hoof %.0f%% of the filled texels" % tuple(100 * m[F].mean() for m in (flesh, claw, dk, hoof)))
