"""THE TRENCHES' own detail tiles (shaders/trench.gdshader; the Developer 2026-11-16: "GPT textures maybe?"). GPT's
image credits were out when this was made, so the four tiles are painted here procedurally, seamless by construction
(every noise periodic on the tile), and packed as tools/cavern_tex.py packed the cavern's (two Texture2DArrays, slices
stacked vertically, mipmapped, VRAM-compressed):
  assets/props/trench/trench_albedo.png  per slice the tile's colour, its mean brought to 0.5 grey-ish (the shader
                                         multiplies by 2x it: the shader's colours keep their value, the tile adds the
                                         grain and a little of its own colour); A = the height (for nothing yet: spare)
  assets/props/trench/trench_normal.png  a normal map per slice from the height (wrapped Sobel: tiles as the albedo)
slices (tile size in the world, the shader's): 0 berm spoil (4 m: soil, clods, stones, roots, dry tufts)
  1 revetment planks (2 m: 7 horizontal boards, grain, gaps, nails)  2 trench floor mud (3 m: trodden, boot prints,
  wet sheen, straw bits)  3 burlap (0.6 m: the jute weave, frayed, stained)
GPT tiles dropped in assets/props/trench/src/<name>.png (berm, planks, mud, burlap) replace a slice (seam-checked,
cross-faded if they don't wrap, as cavern_tex.py).
Run (numpy + PIL): python tools/trench_tex.py
"""
import os

import numpy as np
from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets", "props", "trench")
SRC = os.path.join(OUT, "src")
N = 512
rng = np.random.default_rng(1916)
yy, xx = np.mgrid[0:N, 0:N] / N  # 0..1, the tile


def vnoise(cells, seed):
    """Periodic value noise: `cells` cells across the tile (an int), smooth, 0..1."""
    r = np.random.default_rng(seed).random((cells, cells))
    gx = xx * cells
    gy = yy * cells
    x0 = np.floor(gx).astype(int)
    y0 = np.floor(gy).astype(int)
    fx = gx - x0
    fy = gy - y0
    fx = fx * fx * (3 - 2 * fx)
    fy = fy * fy * (3 - 2 * fy)
    x1 = (x0 + 1) % cells
    y1 = (y0 + 1) % cells
    x0 %= cells
    y0 %= cells
    a = r[y0, x0] * (1 - fx) + r[y0, x1] * fx
    b = r[y1, x0] * (1 - fx) + r[y1, x1] * fx
    return a * (1 - fy) + b * fy


def fbm(c0, octaves, seed, gain=0.5):
    s = np.zeros((N, N))
    amp = 1.0
    tot = 0.0
    for o in range(octaves):
        s += vnoise(c0 * 2 ** o, seed + o * 17) * amp
        tot += amp
        amp *= gain
    return s / tot


def wrapdist(px, py, cx, cy):
    dx = (px - cx + 0.5) % 1.0 - 0.5
    dy = (py - cy + 0.5) % 1.0 - 0.5
    return dx, dy


def blobs(count, rmin, rmax, seed, squash=1.0):
    """Soft round blobs scattered on the tile (wrapping): their max mask 0..1."""
    r = np.random.default_rng(seed)
    m = np.zeros((N, N))
    for _ in range(count):
        cx, cy = r.random(2)
        rad = r.uniform(rmin, rmax)
        ang = r.uniform(0, np.pi)
        dx, dy = wrapdist(xx, yy, cx, cy)
        u = dx * np.cos(ang) + dy * np.sin(ang)
        v = (-dx * np.sin(ang) + dy * np.cos(ang)) * squash
        d = np.sqrt(u * u + v * v) / rad
        m = np.maximum(m, np.clip(1.0 - d, 0.0, 1.0) ** 0.7)
    return m


def strokes(count, length, width, seed, ang_spread=np.pi):
    """Thin grass / straw blades (wrapping): mask 0..1."""
    r = np.random.default_rng(seed)
    m = np.zeros((N, N))
    for _ in range(count):
        cx, cy = r.random(2)
        a = r.uniform(-ang_spread, ang_spread) * 0.5 - np.pi / 2
        L = length * r.uniform(0.6, 1.3)
        dx, dy = wrapdist(xx, yy, cx, cy)
        t = np.clip(dx * np.cos(a) + dy * np.sin(a), 0.0, L)
        px = dx - t * np.cos(a)
        py = dy - t * np.sin(a)
        d = np.sqrt(px * px + py * py)
        w = width * (1.0 - t / L * 0.7)
        m = np.maximum(m, np.clip(1.0 - d / w, 0.0, 1.0))
    return m


def berm():
    soil = fbm(4, 6, 10)
    clods = blobs(260, 0.006, 0.02, 11)
    stones = blobs(70, 0.002, 0.006, 12)
    roots = strokes(40, 0.06, 0.0015, 13)
    tufts_area = np.clip((fbm(6, 3, 14) - 0.5) * 4.0 + 0.4, 0.0, 1.0)
    blades = strokes(1400, 0.022, 0.0016, 15, ang_spread=1.2) * tufts_area
    h = soil * 0.6 + clods * 0.35 + stones * 0.25 + blades * 0.3
    base = np.array([0.36, 0.28, 0.19])
    col = base[None, None, :] * (0.65 + 0.7 * soil[..., None])
    col = col * (1.0 + 0.35 * clods[..., None]) * (1.0 - 0.25 * (vnoise(64, 16) > 0.6)[..., None] * 0.5)
    col = np.where(stones[..., None] > 0.3, np.array([0.52, 0.5, 0.45]) * (0.8 + 0.4 * soil[..., None]), col)
    col = col * (1.0 - 0.4 * roots[..., None])
    straw = np.array([0.62, 0.55, 0.33])
    olive = np.array([0.36, 0.4, 0.2])
    gcol = np.where(vnoise(16, 17)[..., None] > 0.55, olive, straw) * (0.8 + 0.4 * fbm(32, 2, 18)[..., None])
    col = col * (1 - blades[..., None]) + gcol * blades[..., None]
    return col, h


def planks():
    boards = 7
    row = yy * boards
    k = np.floor(row)
    f = row - k
    gap = (np.minimum(f, 1 - f) < 0.045).astype(float)
    # each board its own tone and grain offset; grain = noise stretched along x
    tone = np.random.default_rng(20).uniform(0.82, 1.12, boards)[k.astype(int) % boards]
    grain = vnoise(4, 21)
    stretch = np.zeros((N, N))
    for o, (cx, cy) in enumerate([(3, 64), (6, 128), (2, 220)]):
        r = np.random.default_rng(22 + o).random((cy, cx))
        gx = xx * cx
        gy = yy * cy
        x0 = np.floor(gx).astype(int)
        y0 = np.floor(gy).astype(int)
        fx = gx - x0
        fy = gy - y0
        fx = fx * fx * (3 - 2 * fx)
        fy = fy * fy * (3 - 2 * fy)
        a = r[y0 % cy, x0 % cx] * (1 - fx) + r[y0 % cy, (x0 + 1) % cx] * fx
        b = r[(y0 + 1) % cy, x0 % cx] * (1 - fx) + r[(y0 + 1) % cy, (x0 + 1) % cx] * fx
        stretch += (a * (1 - fy) + b * fy) / (o + 1)
    stretch /= 1.83
    knots = blobs(10, 0.006, 0.012, 23, squash=0.6)
    # board ends: a butt joint on some boards
    joints = np.zeros((N, N))
    jr = np.random.default_rng(24)
    for b in range(boards):
        jx = jr.random()
        sel = (k == b)
        dx = np.abs((xx - jx + 0.5) % 1.0 - 0.5)
        joints = np.maximum(joints, sel * (dx < 0.004))
    nails = np.zeros((N, N))
    for b in range(boards):
        for nx in (jr.random(), jr.random()):
            dx, dy = wrapdist(xx, yy, nx, (b + 0.5) / boards)
            nails = np.maximum(nails, np.clip(1.0 - np.sqrt(dx * dx + dy * dy) / 0.004, 0, 1))
    mud = np.clip((fbm(4, 4, 25) - 0.55) * 3.0, 0, 1)
    h = 0.6 + 0.25 * stretch - 0.6 * gap - 0.4 * joints - 0.2 * knots + 0.2 * nails
    base = np.array([0.5, 0.43, 0.34])
    col = base[None, None, :] * tone[..., None] * (0.72 + 0.5 * stretch[..., None]) * (0.9 + 0.2 * grain[..., None])
    col = col * (1 - 0.45 * knots[..., None])
    col = col * (1 - 0.8 * np.maximum(gap, joints)[..., None])
    col = col * (1 - nails[..., None]) + np.array([0.3, 0.22, 0.17]) * nails[..., None]
    col = col * (1 - 0.5 * mud[..., None]) + np.array([0.24, 0.2, 0.15]) * 0.5 * mud[..., None]
    return col, h


def mud():
    m = fbm(4, 6, 30)
    prints = np.zeros((N, N))
    r = np.random.default_rng(31)
    for _ in range(26):
        cx, cy = r.random(2)
        a = r.uniform(0, np.pi)
        dx, dy = wrapdist(xx, yy, cx, cy)
        u = dx * np.cos(a) + dy * np.sin(a)
        v = -dx * np.sin(a) + dy * np.cos(a)
        d = np.sqrt((u / 0.045) ** 2 + (v / 0.02) ** 2)
        prints = np.maximum(prints, np.clip(1.0 - d, 0, 1) ** 0.5)
    wetm = np.clip((fbm(3, 4, 32) - 0.58) * 5.0, 0, 1)
    straw = strokes(90, 0.025, 0.0013, 33)
    clods = blobs(120, 0.004, 0.012, 34)
    h = 0.5 + 0.3 * m - 0.35 * prints + 0.25 * clods - 0.1 * wetm
    base = np.array([0.3, 0.24, 0.18])
    col = base[None, None, :] * (0.7 + 0.6 * m[..., None]) * (1 - 0.3 * prints[..., None]) * (1 + 0.2 * clods[..., None])
    col = col * (1 - 0.35 * wetm[..., None]) + np.array([0.33, 0.32, 0.31]) * 0.15 * wetm[..., None]
    col = col * (1 - straw[..., None]) + np.array([0.58, 0.5, 0.3]) * straw[..., None]
    return col, h


def burlap():
    # the weave: warp and weft threads (an int number across: wraps), each thread's own wobble and tone
    t = 40
    wx = xx * t + 0.15 * (vnoise(8, 40) - 0.5)
    wy = yy * t + 0.15 * (vnoise(8, 41) - 0.5)
    fx = wx - np.floor(wx)
    fy = wy - np.floor(wy)
    over = ((np.floor(wx) + np.floor(wy)) % 2 == 0)
    tx = np.sin(np.pi * fx) ** 0.6
    ty = np.sin(np.pi * fy) ** 0.6
    weave = np.where(over, ty * (0.75 + 0.25 * tx), tx * (0.75 + 0.25 * ty))
    fibre = fbm(32, 3, 42)
    stain = np.clip((fbm(3, 4, 43) - 0.5) * 3.0, 0, 1)
    fray = strokes(40, 0.05, 0.0012, 44)
    h = weave * 0.8 + fibre * 0.2
    base = np.array([0.6, 0.53, 0.39])
    col = base[None, None, :] * (0.55 + 0.55 * weave[..., None]) * (0.85 + 0.3 * fibre[..., None])
    col = col * (1 - 0.35 * stain[..., None]) + np.array([0.3, 0.25, 0.18]) * 0.35 * stain[..., None]
    col = col * (1 - 0.6 * fray[..., None]) + np.array([0.68, 0.6, 0.45]) * 0.6 * fray[..., None]
    return col, h


def seam(a):
    inner = (np.abs(a[1] - a[0]).mean() + np.abs(a[:, 1] - a[:, 0]).mean()) * 0.5
    edge = (np.abs(a[-1] - a[0]).mean() + np.abs(a[:, -1] - a[:, 0]).mean()) * 0.5
    return edge / max(inner, 1e-6)


def seamless(a):
    n = a.shape[0]
    b = np.roll(np.roll(a, n // 2, 0), n // 2, 1)
    t = np.abs(np.linspace(-1.0, 1.0, n))
    w = np.clip((np.maximum.outer(t, t) - 0.7) / 0.28, 0.0, 1.0)
    w = w * w * (3.0 - 2.0 * w)
    if a.ndim == 3:
        w = w[:, :, None]
    return a * (1.0 - w) + b * w


# (name, maker, bump, how much of the tile's own colour is kept)
KINDS = [("berm", berm, 3.0, 0.35), ("planks", planks, 2.5, 0.5), ("mud", mud, 2.0, 0.5), ("burlap", burlap, 1.6, 0.5)]
os.makedirs(OUT, exist_ok=True)
albs, nrms = [], []
for name, maker, bump, keep in KINDS:
    src = os.path.join(SRC, name + ".png")
    if os.path.exists(src):
        a = np.asarray(Image.open(src).convert("RGB").resize((N, N), Image.LANCZOS)).astype(np.float64) / 255.0
        s = seam(a.mean(axis=2))
        if s > 1.5:
            a = seamless(a)
        col, h = a, a.mean(axis=2)
        print("TRENCH TEX %-6s GPT tile, edge mismatch %.2f%s" % (name, s, " (cross-faded)" if s > 1.5 else ""))
    else:
        col, h = maker()
        print("TRENCH TEX %-6s procedural, edge mismatch %.2f" % (name, seam(col.mean(axis=2))))
    lum = col.mean(axis=2)
    g = col * keep + lum[:, :, None] * (1.0 - keep)
    g = g / max(g.mean(), 1e-6) * 0.5
    hn = (h - h.min()) / max(h.max() - h.min(), 1e-6)
    albs.append(np.dstack([np.clip(g, 0.0, 1.0), hn]))
    hs = (h + np.roll(h, 1, 0) + np.roll(h, -1, 0) + np.roll(h, 1, 1) + np.roll(h, -1, 1)) / 5.0
    dx = (np.roll(hs, -1, 1) - np.roll(hs, 1, 1)) * 0.5 * bump * N / 64.0
    dy = (np.roll(hs, -1, 0) - np.roll(hs, 1, 0)) * 0.5 * bump * N / 64.0
    nm = np.dstack([-dx, dy, np.ones_like(hs)])
    nm /= np.linalg.norm(nm, axis=2, keepdims=True)
    nrms.append(nm * 0.5 + 0.5)
Image.fromarray((np.vstack(albs) * 255.0 + 0.5).astype(np.uint8), "RGBA").save(os.path.join(OUT, "trench_albedo.png"))
Image.fromarray((np.vstack(nrms) * 255.0 + 0.5).astype(np.uint8), "RGB").save(os.path.join(OUT, "trench_normal.png"))
IMPORT = """[remap]

importer="2d_array_texture"
type="CompressedTexture2DArray"

[deps]

source_file="res://assets/props/trench/%s"

[params]

compress/mode=2
compress/high_quality=false
compress/lossy_quality=0.7
compress/uastc_level=0
compress/rdo_quality_loss=0.0
compress/hdr_compression=1
compress/channel_pack=0
mipmaps/generate=true
mipmaps/limit=-1
slices/horizontal=1
slices/vertical=%d
"""
for name in ("trench_albedo.png", "trench_normal.png"):
    imp = os.path.join(OUT, name + ".import")
    if not os.path.exists(imp):
        open(imp, "w", encoding="utf-8", newline="\n").write(IMPORT % (name, len(KINDS)))
print("TRENCH TEX done: %d slices" % len(KINDS))
