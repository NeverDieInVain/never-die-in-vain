"""MATERIAL DETAIL tiles (the Developer 2026-11-11, "push those 3": material detail on the TSFs and the big BETA, so
surfaces answer the light like a newer game, still PS2-era and grim). Two seamless 512 px tiles, procedural (numpy
FFT noise: every layer wraps), read by shaders/material_detail.gdshaderinc through the globals mat_detail_hard /
mat_detail_organic (project.godot):

  assets/tsf/mat_detail_hard.png    used military armour, a tile ~1.6 m: soft dents and oil-canning, scratches
                                    (a groove with a raised lip), pitting, a faint orange peel.
                                    RG the normal's x, y (0.5 flat), B roughness (0.5 none; scratches and worn spots
                                    smoother, pits and grime rougher), A grime (1 clean, lower down in pits/scratches)
  assets/beta/mat_detail_organic.png  BETA hide, a tile ~0.35 x detail_m: pebbled cells (chitin scales / tough hide)
                                    with grooves between, raised branching veins, folds, pores.
                                    RG the normal, B wetness (high in the creases and along the veins), A height

Usage: python tools/material_detail_tex.py   (writes both; deterministic)
"""
import os
import numpy as np
from PIL import Image

N = 512
ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")


def fnoise(rng, lo, hi, n=N):
    """Band-limited tileable noise (periods n/hi .. n/lo px), zero mean, unit std."""
    w = rng.standard_normal((n, n))
    f = np.fft.fft2(w)
    k = np.fft.fftfreq(n) * n
    kx, ky = np.meshgrid(k, k)
    r = np.sqrt(kx * kx + ky * ky)
    m = ((r >= lo) & (r <= hi)).astype(float) / np.maximum(r, 1.0) ** 0.5
    out = np.real(np.fft.ifft2(f * m))
    return (out - out.mean()) / (out.std() + 1e-9)


def blur(a, px):
    k = np.fft.fftfreq(N)
    kx, ky = np.meshgrid(k, k)
    g = np.exp(-2.0 * (np.pi * px) ** 2 * (kx * kx + ky * ky))
    return np.real(np.fft.ifft2(np.fft.fft2(a) * g))


def wrapd(ax, ay):
    """Wrapped distance field helpers: offsets on a torus."""
    ax = (ax + N / 2) % N - N / 2
    ay = (ay + N / 2) % N - N / 2
    return ax, ay


YY, XX = np.mgrid[0:N, 0:N].astype(float)


def normals(h, strength):
    dx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * 0.5 * strength
    dy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * 0.5 * strength
    nz = 1.0 / np.sqrt(dx * dx + dy * dy + 1.0)
    return -dx * nz, -dy * nz  # (x right, y down the tile: the shader's UV axes)


def to8(a):
    return np.clip(np.round(a * 255.0), 0, 255).astype(np.uint8)


def hard():
    rng = np.random.default_rng(1987)
    h = np.zeros((N, N))
    rough = np.zeros((N, N))
    # oil-canning: broad, very shallow warps of the plate (what makes a big flat plate break up its highlight)
    h += fnoise(rng, 1, 3) * 1.6 + fnoise(rng, 3, 8) * 0.7
    # dents: soft round dimples, 4-18 cm (the tile ~1.6 m: 320 px a metre)
    for _ in range(26):
        cx, cy = rng.uniform(0, N, 2)
        r = rng.uniform(12, 55)
        dx, dy = wrapd(XX - cx, YY - cy)
        d2 = (dx * dx + dy * dy) / (r * r)
        h -= np.exp(-d2 * 2.2) * rng.uniform(0.6, 1.6) * (r / 40.0)
    # pitting: small craters, rougher inside
    pits = np.zeros((N, N))
    for _ in range(420):
        cx, cy = rng.uniform(0, N, 2)
        r = rng.uniform(1.0, 2.6)
        dx, dy = wrapd(XX - cx, YY - cy)
        pits = np.maximum(pits, np.exp(-(dx * dx + dy * dy) / (r * r)))
    h -= pits * 0.55
    # scratches: thin grooves with a lip, mostly in a couple of directions (handling, debris), polished smoother
    scr = np.zeros((N, N))
    for i in range(170):
        cx, cy = rng.uniform(0, N, 2)
        base = 0.35 if i % 3 else 2.1
        a = base + rng.normal(0, 0.45)
        ln = rng.uniform(12, 90) if i % 7 else rng.uniform(90, 220)
        ux, uy = np.cos(a), np.sin(a)
        dx, dy = wrapd(XX - cx, YY - cy)
        along = dx * ux + dy * uy
        off = -dx * uy + dy * ux
        t = np.clip(1.0 - np.abs(along) / (ln * 0.5), 0.0, 1.0)
        w = rng.uniform(0.6, 1.3)
        s = np.exp(-(off / w) ** 2) * t ** 0.5 * rng.uniform(0.4, 1.0)
        lip = np.exp(-((np.abs(off) - w * 1.6) / (w * 0.8)) ** 2) * t ** 0.5 * 0.35
        h += -s * 0.9 + lip * 0.6
        scr = np.maximum(scr, s)
    # orange peel / the paint's own grain: very faint
    h += fnoise(rng, 60, 160) * 0.06
    nx, ny = normals(h, 0.55)
    # roughness: scratches and a few worn-shiny scuffs smoother, pits and dirt-filled grooves rougher
    wornsp = np.clip(fnoise(rng, 4, 12) * 0.5 - 0.35, 0.0, 1.0)
    cav = np.clip(blur(h, 6.0) - h, 0.0, None)
    cav = cav / (np.percentile(cav, 99.5) + 1e-9)
    rough = 0.5 - 0.32 * scr - 0.18 * wornsp + 0.3 * np.clip(cav, 0, 1) + fnoise(rng, 8, 40) * 0.04
    grime = 1.0 - 0.55 * np.clip(cav, 0, 1)
    img = np.dstack([to8(nx * 0.5 + 0.5), to8(ny * 0.5 + 0.5), to8(np.clip(rough, 0, 1)), to8(np.clip(grime, 0, 1))])
    return img


def voronoi(rng, cells, jitter=0.85):
    """Tileable F1, F2 (px) for `cells` x `cells` jittered points."""
    step = N / cells
    pts = []
    for j in range(cells):
        for i in range(cells):
            pts.append(((i + 0.5 + rng.uniform(-0.5, 0.5) * jitter) * step, (j + 0.5 + rng.uniform(-0.5, 0.5) * jitter) * step))
    f1 = np.full((N, N), 1e9)
    f2 = np.full((N, N), 1e9)
    for (px, py) in pts:
        dx, dy = wrapd(XX - px, YY - py)
        d = np.sqrt(dx * dx + dy * dy)
        f2 = np.where(d < f1, f1, np.minimum(f2, d))
        f1 = np.minimum(f1, d)
    return f1, f2


def organic():
    rng = np.random.default_rng(1998)
    # warp the domain a little: nothing reads as a grid
    wx = fnoise(rng, 2, 6) * 9.0
    wy = fnoise(rng, 2, 6) * 9.0
    global XX, YY
    X0, Y0 = XX, YY
    XX, YY = (X0 + wx) % N, (Y0 + wy) % N
    # pebbled cells: domed, a groove between
    f1, f2 = voronoi(rng, 10)
    edge = f2 - f1
    cellh = np.sqrt(np.clip(edge / (N / 10 * 0.5), 0, 1)) * 1.1 - np.exp(-(edge / 3.5) ** 2) * 0.5
    # veins: a coarser cell network's edges as raised cords, branching (two scales), only some of them
    g1, g2 = voronoi(rng, 5, 1.0)
    v1 = np.exp(-((g2 - g1) / 4.5) ** 2)
    h1, h2 = voronoi(rng, 9, 1.0)
    v2 = np.exp(-((h2 - h1) / 2.6) ** 2) * 0.7
    mask = np.clip(fnoise(rng, 1, 4) * 0.8 + 0.3, 0, 1)
    veins = np.clip(v1 + v2 * np.clip(fnoise(rng, 2, 5) + 0.2, 0, 1), 0, 1.2) * mask
    XX, YY = X0, Y0
    # folds: long soft ridges one way (the hide creasing round the body)
    fold = fnoise(rng, 3, 7)
    fold = np.sin(YY / N * 2 * np.pi * 7 + fold * 2.2 + fnoise(rng, 1, 3) * 1.5)
    folds = (fold ** 3) * np.clip(fnoise(rng, 1, 3) * 0.7 + 0.2, 0, 1)
    # pores: tiny pits
    pores = np.zeros((N, N))
    for _ in range(900):
        cx, cy = rng.uniform(0, N, 2)
        dx, dy = wrapd(XX - cx, YY - cy)
        pores = np.maximum(pores, np.exp(-(dx * dx + dy * dy) / 1.4))
    h = cellh * 0.7 + blur(veins, 1.0) * 2.0 + folds * 0.8 - pores * 0.5 + fnoise(rng, 30, 90) * 0.08
    nx, ny = normals(h, 0.7)
    crease = np.clip(blur(h, 4.0) - h, 0, None)
    crease /= np.percentile(crease, 99.5) + 1e-9
    wet = np.clip(0.35 + 0.55 * np.clip(crease, 0, 1) + 0.35 * np.clip(veins, 0, 1) + fnoise(rng, 3, 10) * 0.12, 0, 1)
    hh = (h - h.min()) / (h.max() - h.min())
    img = np.dstack([to8(nx * 0.5 + 0.5), to8(ny * 0.5 + 0.5), to8(wet), to8(hh)])
    return img


def main():
    a = hard()
    Image.fromarray(a, "RGBA").save(os.path.join(ROOT, "assets/tsf/mat_detail_hard.png"))
    b = organic()
    Image.fromarray(b, "RGBA").save(os.path.join(ROOT, "assets/beta/mat_detail_organic.png"))
    print("wrote assets/tsf/mat_detail_hard.png, assets/beta/mat_detail_organic.png")


if __name__ == "__main__":
    main()
