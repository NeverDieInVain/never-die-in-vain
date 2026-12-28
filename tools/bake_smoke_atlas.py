"""Bakes assets/fx/smoke_atlas.png: the battle effects' shared puff (the Developer 2026-11-11, "modern graphics leap":
battle effects). A 2 x 2 atlas of 128 px cells, each a billowing smoke puff (a cluster of overlapping round lobes with
fBm noise on the surface and eaten into the edge), lit once here:
  R  the puff's own light: lit from above and toward the viewer (horizontally symmetric, so the shader may flip a cell)
  G  thickness (how deep the puff is there: the core dense, the lobes' rims thin), for the fire's hot core
  B  a second noise octave, for the shader's dissolve (smoke tearing into wisps as it ages)
  A  density (the puff's coverage)
Used by scripts/defence_fx.gd (every heavy blast, the army's and the fleet's fire), scripts/weapons.gd (the guns'
impact dust and smoke) on PARTICLES FULL; the old soft dot stays below that. Run: python tools/bake_smoke_atlas.py
"""
import numpy as np
from PIL import Image

N = 128
rng = np.random.default_rng(1998)


def fbm(n, octaves, seed):
    r = np.random.default_rng(seed)
    out = np.zeros((n, n))
    amp = 1.0
    tot = 0.0
    for o in range(octaves):
        f = 4 * 2 ** o
        g = r.random((f + 1, f + 1))
        # bicubic-ish upsample (smoothstep blend of a value grid), tiled to n
        xs = np.linspace(0, f, n, endpoint=False)
        i0 = np.floor(xs).astype(int)
        t = xs - i0
        t = t * t * (3 - 2 * t)
        a = g[np.ix_(i0, i0)]
        b = g[np.ix_(i0, i0 + 1)]
        c = g[np.ix_(i0 + 1, i0)]
        d = g[np.ix_(i0 + 1, i0 + 1)]
        tx = t[None, :]
        ty = t[:, None]
        v = (a * (1 - tx) + b * tx) * (1 - ty) + (c * (1 - tx) + d * tx) * ty
        out += v * amp
        tot += amp
        amp *= 0.5
    return out / tot


def _blur(a, sigma):
    r = int(sigma * 3)
    x = np.arange(-r, r + 1)
    k = np.exp(-x * x / (2 * sigma * sigma))
    k /= k.sum()
    a = np.apply_along_axis(lambda m: np.convolve(m, k, mode="same"), 0, a)
    return np.apply_along_axis(lambda m: np.convolve(m, k, mode="same"), 1, a)


def cell(seed):
    r = np.random.default_rng(seed)
    y, x = np.mgrid[0:N, 0:N]
    u = (x + 0.5) / N * 2 - 1
    v = 1 - (y + 0.5) / N * 2  # up
    h = np.zeros((N, N))
    lobes = [(0.0, -0.05, 0.4)]
    for k in range(r.integers(14, 19)):
        a = r.uniform(0, 2 * np.pi)
        d = np.sqrt(r.uniform(0.0, 1.0)) * 0.5
        lobes.append((np.cos(a) * d, np.sin(a) * d * 0.85 + 0.03, r.uniform(0.2, 0.34) * (1.0 - 0.45 * d)))
    cov = np.zeros((N, N))
    acc = np.zeros((N, N))
    K = 0.035  # (a smooth union: the lobes melt into one another, no creases where they meet)
    for (cx, cy, rad) in lobes:
        q = 1 - ((u - cx) ** 2 + (v - cy) ** 2) / rad ** 2
        hi = np.sqrt(np.clip(q, 0, 1)) * rad * (q > 0) - 0.3 * (q <= 0)
        acc += np.exp(hi / K)
        cov = np.maximum(cov, np.clip(q * 1.6, 0, 1))
    h = np.clip(K * np.log(acc + 1e-12), 0, None)
    n1 = fbm(N, 5, seed * 7 + 1)
    n2 = fbm(N, 4, seed * 7 + 2)
    n3 = fbm(N, 6, seed * 7 + 3)
    hn = h + (n1 - 0.5) * 0.22 * np.clip(h * 6, 0, 1) + (n3 - 0.5) * 0.12
    # density: the lobes' coverage, eaten at the rim by the noise; faded to 0 well inside the cell
    rr = np.sqrt(u * u + v * v)
    # (a dome, not a plateau: how deep the lobes are there, so a puff thins out gradually toward its rim instead of
    # stopping at a hard silhouette; eaten into by the noise, then softened)
    dome = np.clip(h / 0.34, 0, 1)
    dens = np.clip(dome * 1.45 - 0.1 + (n1 - 0.5) * 0.9 + (n3 - 0.5) * 0.45, 0, 1) * np.clip((0.98 - rr) * 4, 0, 1)
    dens = _blur(dens ** 1.5, 3.0)
    dens = dens * (0.75 + 0.5 * n3)  # (thicker and thinner patches through it)
    # light from the height field's normal: above and toward the camera
    gy, gx = np.gradient(hn * N * 0.5)
    nx, ny, nz = -gx, gy, np.ones_like(gx) * 1.6
    ln = np.sqrt(nx * nx + ny * ny + nz * nz)
    L = np.array([0.0, 0.62, 0.78])
    lam = (nx * L[0] + ny * L[1] + nz * L[2]) / ln
    light = np.clip(0.3 + 0.75 * lam, 0, 1) * (0.8 + 0.4 * (n3 - 0.5) + 0.2)
    light = light * (0.75 + 0.25 * np.clip(v + 0.6, 0, 1))  # (the underside in its own shadow)
    thick = np.clip(h / 0.5, 0, 1) * cov
    rgba = np.stack([light, thick, n2, dens], -1)
    # symmetrise the light left-right (a flip must keep it lit from above, not from one side)
    rgba[..., 0] = 0.5 * (rgba[..., 0] + rgba[:, ::-1, 0])
    return rgba


atlas = np.zeros((N * 2, N * 2, 4))
for i in range(4):
    cy, cx = divmod(i, 2)
    atlas[cy * N:(cy + 1) * N, cx * N:(cx + 1) * N] = cell(11 + i * 13)
img = Image.fromarray((np.clip(atlas, 0, 1) * 255 + 0.5).astype(np.uint8), "RGBA")
img.save("assets/fx/smoke_atlas.png")
print("assets/fx/smoke_atlas.png", img.size)
