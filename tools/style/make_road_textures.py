"""GROUND PAINTERLY's main road (road v2): its two textures, sampled by shaders/terrain_pl.gdshader.

  assets/terrain/painterly_tarmac.png (512 px, RGBA): GPT's painted tarmac swatch
      (docs/art/style/painterly_src/tarmac_swatch.png, painted to match the ground swatches) made
      seamless (the ground swatches' histogram-preserving cross-fade), its tile-sized light and dark
      taken out (flatten: the road's broad tone comes from the shader's painted wash), its mean set to
      the road's grey. A: the grain (luminance about the mean, 0.5 = average): where worn paint breaks.
      Sampled in world space, ~6 m a tile, mipmapped and anisotropic.

  assets/terrain/painterly_road_cracks.png (1024 px, RGBA, data: no sRGB), one 32 x 32 m tile in road
      space (u across the road: u = 0.5 + (x - road_x(z)) / 32, v = z / 32), all distance fields, so the
      shader draws them crisp and anti-aliased at any distance and they mip down without sparkle:
        R  open cracks: the distance to the nearest crack's centre line (m / 0.3; drawn one 1.6 cm pixel
           wide, so the bilinear field never dips under ~1.6 cm between texels: the shader draws them
           ~3.5 cm wide and they never break into dashes): longitudinal (the lane joint, the wheel
           paths, the edges), transverse, their branches, and alligator cracking in a few wheel-path
           patches (cells ~0.3 m);
        G  sealed cracks: the signed distance to the tar band (0.5 + m / 0.4, < 0.5 inside), the
           sealant's width wandering (5 - 11 cm);
        B  repair patches: the signed distance to their edge (0.5 + m / 2, < 0.5 inside), irregular;
        A  each patch's id (0.1 .. 1, spread 0.6 m past its edge; 0 elsewhere): the shader shows each
           patch on only some repeats of the tile.
  assets/terrain/painterly_concrete.png (512 px, RGBA): the airfield apron's concrete (the Developer's LASERJAGD
      notes 2026-10-21 #8, "still no textures on this base's concrete flooring": the shader painted it one flat
      grey): the base kit's apron tile (assets/base/src/gpt/base-apron.png: four slabs, its joints on the middle
      lines, taken out) at 512, its mean set to the apron's grey (APRON_MEAN, the shader's old flat colour). A: the grain.
      Sampled in world space, one tile 20 m (two 10 m slabs: its joints on the shader's own 10 m joint lines).
      Made alone: python -c "import sys; sys.path.insert(0, 'tools/style'); import make_road_textures as m; m.concrete()"

python tools/style/make_road_textures.py   (numpy, Pillow, scipy)
"""
import math
import os
import sys

import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from make_ground_textures import flatten, seamless  # noqa: E402

ROOT = os.path.join(HERE, "..", "..")
SRC = os.path.join(ROOT, "docs", "art", "style", "painterly_src", "tarmac_swatch.png")
OUT = os.path.join(ROOT, "assets", "terrain")
TARMAC_MEAN = np.array([0.36, 0.355, 0.35])  # (sRGB; the old road's grey, a touch lighter: the shader tones it)

TILE_M = 32.0
HI = 2048  # drawn at 6.4 cm / 4 px ... (64 px / m), stored at 1024
PPM = HI / TILE_M
rng = np.random.default_rng(1871)


APRON_SRC = os.path.join(ROOT, "assets", "base", "src", "gpt", "base-apron.png")
APRON_MEAN = np.array([0.56, 0.55, 0.52])


def concrete():
    s = np.asarray(Image.open(APRON_SRC).convert("RGB")).astype(np.float64) / 255.0
    # (its own painted joints out (the middle lines, px 503-521 of 1024): the shader draws every 10 m joint alike;
    # left in, every other joint read darker)
    for lo, hi in ((503, 522),):
        w = hi - lo
        s[:, lo:hi] = s[:, lo - w:lo][:, ::-1] * 0.5 + s[:, hi:hi + w][:, ::-1] * 0.5
        s[lo:hi, :] = s[lo - w:lo, :][::-1] * 0.5 + s[hi:hi + w, :][::-1] * 0.5
    a = np.asarray(Image.fromarray((s * 255).astype(np.uint8)).resize((512, 512), Image.LANCZOS)).astype(np.float64) / 255.0
    a = a - a.reshape(-1, 3).mean(0) + APRON_MEAN
    lum = a @ np.array([0.3, 0.59, 0.11])
    grain = np.clip(0.5 + (lum - lum.mean()) * 2.2, 0.0, 1.0)
    out = np.dstack([np.clip(a, 0.0, 1.0), grain])
    Image.fromarray(np.clip(out * 255 + 0.5, 0, 255).astype(np.uint8), "RGBA").save(os.path.join(OUT, "painterly_concrete.png"))
    print("concrete mean", a.reshape(-1, 3).mean(0), "grain sd", grain.std())


def tarmac():
    a = np.asarray(Image.open(SRC).convert("RGB")).astype(np.float64) / 255.0
    a = np.asarray(Image.fromarray((a * 255).astype(np.uint8)).resize((512, 512), Image.LANCZOS)).astype(np.float64) / 255.0
    a = np.clip(seamless(a), 0.0, 1.0)
    a = flatten(a, sigma=20.0)
    a = a - a.reshape(-1, 3).mean(0) + TARMAC_MEAN
    lum = a @ np.array([0.3, 0.59, 0.11])
    grain = np.clip(0.5 + (lum - lum.mean()) * 2.2, 0.0, 1.0)
    out = np.dstack([np.clip(a, 0.0, 1.0), grain])
    Image.fromarray(np.clip(out * 255 + 0.5, 0, 255).astype(np.uint8), "RGBA").save(os.path.join(OUT, "painterly_tarmac.png"))
    print("tarmac mean", a.reshape(-1, 3).mean(0), "grain sd", grain.std())


# ---- the crack tile: drawn in road metres (x across, -16 .. 16; z along, 0 .. 32), wrapped
def px(x, z):
    return ((x + TILE_M * 0.5) * PPM, z * PPM)


def wrap_line(d, pts, w):
    for ox in (-HI, 0, HI):
        for oz in (-HI, 0, HI):
            q = [(p[0] + ox, p[1] + oz) for p in pts]
            d.line(q, fill=255, width=w, joint="curve")


def wrap_poly(d, pts, fill=255):
    for ox in (-HI, 0, HI):
        for oz in (-HI, 0, HI):
            d.polygon([(p[0] + ox, p[1] + oz) for p in pts], fill=fill)


def walk(x, z, ang, length, step=0.12, wander=0.35, pull=None):
    """A meandering crack: a random walk of short steps, its heading jittering (and drawn back toward
    `pull`, a heading, so long ones keep their run)."""
    pts = [(x, z)]
    n = max(2, int(length / step))
    for _ in range(n):
        ang += rng.normal(0.0, wander)
        if pull is not None:
            ang += 0.18 * math.atan2(math.sin(pull - ang), math.cos(pull - ang))
        x += math.cos(ang) * step
        z += math.sin(ang) * step
        pts.append((x, z))
    return pts


def branches(pts, d, rate=0.05, depth=0):
    """Short side cracks off a crack, now and then (and the odd one off those)."""
    for i in range(1, len(pts) - 1):
        if rng.random() < rate / (1 + depth * 2):
            (x0, z0), (x1, z1) = pts[i - 1], pts[i]
            h = math.atan2(z1 - z0, x1 - x0) + rng.choice([-1, 1]) * rng.uniform(0.5, 1.2)
            b = walk(x1, z1, h, rng.uniform(0.4, 2.2) / (1 + depth), step=0.08, wander=0.3)
            wrap_line(d, [px(*p) for p in b], 1)
            if depth < 1:
                branches(b, d, rate, depth + 1)


def cracks():
    crack = Image.new("L", (HI, HI), 0)
    seal = Image.new("L", (HI, HI), 0)
    patch = Image.new("L", (HI, HI), 0)
    pid = Image.new("L", (HI, HI), 0)
    dc, ds, dp, di = ImageDraw.Draw(crack), ImageDraw.Draw(seal), ImageDraw.Draw(patch), ImageDraw.Draw(pid)

    def seal_band(pts):
        # the tar: a band along the crack, its width wandering (5 - 11 cm), a blob of overband here and there
        w = rng.uniform(0.05, 0.08)
        for i in range(len(pts) - 1):
            w = float(np.clip(w + rng.normal(0.0, 0.006), 0.05, 0.11))
            wrap_line(ds, [px(*pts[i]), px(*pts[i + 1])], max(2, int(round(w * PPM))))
            if rng.random() < 0.012:
                r = rng.uniform(0.07, 0.14) * PPM
                cx, cz = px(*pts[i])
                wrap_poly(ds, [(cx + r * math.cos(t) * rng.uniform(0.7, 1.2), cz + r * math.sin(t) * rng.uniform(0.6, 1.0)) for t in np.linspace(0, 2 * math.pi, 9)[:-1]])

    # longitudinal: the lane joint (the centre), the wheel paths, the edges' cracking
    for x0, n, sealed_p in ((0.15, 3, 0.7), (-4.7, 2, 0.4), (4.9, 2, 0.4), (-6.6, 1, 0.3), (6.4, 1, 0.3), (-10.3, 3, 0.2), (10.4, 3, 0.2)):
        for _ in range(n):
            z = rng.uniform(0, TILE_M)
            h = math.pi / 2 * rng.choice([-1, 1])
            pts = walk(x0 + rng.normal(0, 0.25), z, h + rng.normal(0, 0.1), rng.uniform(3.0, 14.0), wander=0.22, pull=h)
            if rng.random() < sealed_p:
                seal_band(pts)
                if rng.random() < 0.5:  # (the crack running on past the sealant)
                    k = int(len(pts) * rng.uniform(0.6, 0.9))
                    more = walk(*pts[k], math.atan2(pts[-1][1] - pts[k][1], pts[-1][0] - pts[k][0]), rng.uniform(1.0, 4.0), wander=0.25)
                    wrap_line(dc, [px(*p) for p in more], 1)
            else:
                wrap_line(dc, [px(*p) for p in pts], 1)
                branches(pts, dc)
    # transverse: across the road, some the whole way, most partway
    for _ in range(4):
        z = rng.uniform(0, TILE_M)
        x = rng.uniform(-12.0, -2.0) if rng.random() < 0.5 else rng.uniform(2.0, 12.0)
        h = 0.0 if x < 0 else math.pi
        pts = walk(x, z, h + rng.normal(0, 0.15), rng.uniform(3.0, 16.0), wander=0.25, pull=h)
        if rng.random() < 0.45:
            seal_band(pts)
        else:
            wrap_line(dc, [px(*p) for p in pts], 1)
            branches(pts, dc, 0.07)
    # alligator: a few patches in the wheel paths, a net of small cells (jittered Voronoi edges)
    for cx, cz, rx, rz in ((-5.2, 5.0, 1.0, 2.6), (4.6, 17.0, 1.2, 3.4), (-9.6, 26.0, 1.1, 2.2), (6.0, 29.0, 0.8, 1.6)):
        cell = rng.uniform(0.24, 0.36)
        n = int(rx * rz * 4.0 / (cell * cell) * 1.3)
        sx = rng.uniform(cx - rx * 1.3, cx + rx * 1.3, n)
        sz = rng.uniform(cz - rz * 1.3, cz + rz * 1.3, n)
        sites = []
        for p_ in zip(sx, sz):  # (no two sites too close: no tiny filled cells)
            if all((p_[0] - q_[0]) ** 2 + (p_[1] - q_[1]) ** 2 > (0.7 * cell) ** 2 for q_ in sites):
                sites.append(p_)
        sites = np.array(sites)
        # its outline wobbly; inside, the net (where a pixel's nearest two sites are about as near)
        x0p, x1p = px(cx - rx * 1.3, cz - rz * 1.3), px(cx + rx * 1.3, cz + rz * 1.3)
        gx, gz = np.meshgrid(np.arange(int(x0p[0]), int(x1p[0])), np.arange(int(x0p[1]), int(x1p[1])))
        wx = gx / PPM - TILE_M * 0.5
        wz = gz / PPM
        ang = np.arctan2((wz - cz) / rz, (wx - cx) / rx)
        rr = np.hypot((wx - cx) / rx, (wz - cz) / rz) * (1.0 + 0.18 * np.sin(ang * 3.0 + rng.uniform(0, 6)) + 0.1 * np.sin(ang * 7.0 + rng.uniform(0, 6)))
        q = np.stack([wx.ravel(), wz.ravel()], 1)
        tree = __import__("scipy.spatial", fromlist=["cKDTree"]).cKDTree(sites)
        dd, _ = tree.query(q, k=2)
        edge = (dd[:, 1] - dd[:, 0]).reshape(wx.shape) < 1.0 / PPM
        net = edge & (rr < 1.0)
        a = np.asarray(crack).copy()
        ys, xs = np.nonzero(net)
        a[(gz[ys, xs]) % HI, (gx[ys, xs]) % HI] = 255
        crack = Image.fromarray(a)
        dc = ImageDraw.Draw(crack)
    # repair patches: irregular (a rough rectangle, its corners and sides wandering), a few a tile
    k = 0
    for cx, cz, hx, hz in ((-5.5, 11.0, 1.4, 3.2), (5.0, 3.5, 2.2, 1.6), (2.5, 22.5, 1.3, 4.5), (-8.8, 19.0, 1.6, 1.2), (-2.2, 29.5, 3.0, 1.0)):
        k += 1
        pts = []
        m = 28
        ph = rng.uniform(0, 6, 3)
        for i in range(m):
            t = 2 * math.pi * i / m
            c, s = math.cos(t), math.sin(t)
            # a squircle (a cut patch's rough rectangle), its edge wobbling
            e = 4.0
            r = (abs(c) ** e + abs(s) ** e) ** (-1.0 / e)
            r *= 1.0 + 0.07 * math.sin(3 * t + ph[0]) + 0.05 * math.sin(7 * t + ph[1]) + 0.03 * math.sin(13 * t + ph[2])
            pts.append(px(cx + hx * r * c, cz + hz * r * s))
        wrap_poly(dp, pts)
        big = []
        for i in range(m):
            t = 2 * math.pi * i / m
            c, s = math.cos(t), math.sin(t)
            r = (abs(c) ** 4 + abs(s) ** 4) ** (-0.25) * 1.15
            big.append(px(cx + (hx + 0.6) * r * c, cz + (hz + 0.6) * r * s))
        wrap_poly(di, big, fill=int(25 + 230 * k / 5))
    return crack, seal, patch, pid


def edt_wrap(mask):
    """Distance (px) to the nearest set pixel, the tile wrapping."""
    pad = 160
    m = np.pad(mask, pad, mode="wrap")
    d = ndimage.distance_transform_edt(~m)
    return d[pad:-pad, pad:-pad]


def signed(mask):
    return edt_wrap(mask) - edt_wrap(~mask)


def main():
    tarmac()
    concrete()
    crack, seal, patch, pid = cracks()
    c = np.asarray(crack) > 127
    s = np.asarray(seal) > 127
    p = np.asarray(patch) > 127
    # (the cracks stop at a patch: it was cut out and relaid; the seals too)
    c &= ~p
    s &= ~p
    r = np.clip(edt_wrap(c) / PPM / 0.3, 0.0, 1.0)
    g = np.clip(0.5 + signed(s) / PPM / 0.4, 0.0, 1.0)
    b = np.clip(0.5 + signed(p) / PPM / 2.0, 0.0, 1.0)
    a = np.asarray(pid).astype(np.float64) / 255.0
    out = np.dstack([r, g, b, a])
    # 2048 -> 1024: the mean of each 2 x 2 (distance fields average cleanly)
    out = out.reshape(HI // 2, 2, HI // 2, 2, 4).mean(axis=(1, 3))
    out[..., 3] = np.asarray(pid)[::2, ::2] / 255.0  # (ids: never averaged)
    Image.fromarray(np.clip(out * 255 + 0.5, 0, 255).astype(np.uint8), "RGBA").save(os.path.join(OUT, "painterly_road_cracks.png"))
    # a preview for the eye: the tile as the road shows it
    v = np.full((HI // 2, HI // 2, 3), 0.36)
    v[out[..., 2] < 0.5] *= 0.8
    v = v * (1 - (out[..., 1] < 0.5)[..., None] * 0.6)
    v = v * (1 - (out[..., 0] < 0.02 / 0.3)[..., None] * 0.5)
    os.makedirs(os.path.join(ROOT, "builds", "trailer", "road_v2"), exist_ok=True)
    Image.fromarray((v * 255).astype(np.uint8)).save(os.path.join(ROOT, "builds", "trailer", "road_v2", "crack_tile_preview.png"))
    print("cracks", out.shape)


if __name__ == "__main__":
    main()
