"""Low-angle PREVIEW views of a zone for layout reviews (docs/maps/asagiri_plan.md): a software
heightfield renderer in numpy (no Godot window), so a layout can be judged from a pilot's height
before it's flown. Not the game's look: woods are a 14-20 m canopy bump, towns a field of block
bumps, the zone map's colours under one sun, distance fog. The Laser-class question it answers is
"what can I see from here / what hides me".

    python tools/map_views.py --json data/zones/asagiri.json --raw DIR --views docs/maps/asagiri_views.json --outdir deliverables/new_map

DIR holds <id>_heights.raw and <id>_map.raw (tools/zone_dump.gd). The views file is a list of
{"name", "cam": [x, z], "alt": m above the ground, "look": [x, z], "fov": deg, "horizon": where the level line sits (0..1 of the height),
"label": [town ids or {"text", "at"}], "caption"}.
"""
import argparse
import json
import math
import os

import numpy as np
from PIL import Image, ImageDraw, ImageFont

N = 1025
HALF = 16000.0
CELL = 32000.0 / (N - 1)
W, H = 1600, 760


def load(raw_dir, zid):
    h = np.fromfile(os.path.join(raw_dir, f"{zid}_heights.raw"), dtype="<f4").reshape(N, N).astype(np.float32)
    m = np.fromfile(os.path.join(raw_dir, f"{zid}_map.raw"), dtype=np.uint8).reshape(N, N, 4).astype(np.float32) / 255.0
    return h, m


def build_scene(zd, h, m, seed=5):
    """The render heightfield (ground + canopy + town blocks) and its colours."""
    rng = np.random.default_rng(seed)
    farm, water, forest, flat = m[..., 1], m[..., 2], m[..., 3], m[..., 0]
    # Canopy: woods stand 14-20 m over the ground (the trees the game puts there).
    noise = rng.random((N // 4 + 1, N // 4 + 1)).astype(np.float32)
    noise = np.kron(noise, np.ones((4, 4), np.float32))[:N, :N]
    crowns = rng.random((N, N)).astype(np.float32)  # tree by tree: a ragged canopy, not a table top
    canopy = np.clip((forest - 0.35) / 0.3, 0, 1) * (9.0 + 11.0 * crowns)
    hr = h + canopy
    town = np.zeros_like(h)
    xs = (np.arange(N) * CELL - HALF)
    X, Z = np.meshgrid(xs, xs)
    for f in zd.get("features", []):
        if f["type"] != "town":
            continue
        c = f["c"]
        r = float(f["r"])
        d = np.hypot(X - c[0], Z - c[1])
        inside = d < r * 0.95
        city = f.get("style", "village") != "village"
        blk = rng.random(h.shape).astype(np.float32)
        tall = np.where(city, 6.0 + 13.0 * np.clip(1.0 - d / r, 0, 1), 6.0)
        bh = np.where(blk < (0.55 if city else 0.35), tall * (0.7 + 0.6 * blk), 0.0)
        town = np.maximum(town, np.where(inside, bh, 0.0))
    hr = hr + town
    gz, gx = np.gradient(hr, CELL)
    nrm = np.dstack([-gx, np.ones_like(hr), -gz])
    nrm /= np.linalg.norm(nrm, axis=2, keepdims=True)
    sun = np.array([-0.45, 0.62, -0.64])
    sun /= np.linalg.norm(sun)
    lit = np.clip(nrm @ sun, 0, 1)
    slope = np.hypot(gx, gz)
    grass = np.array([0.47, 0.52, 0.30])
    earth = np.array([0.55, 0.48, 0.36])
    col = grass * (1 - np.clip(slope * 3, 0, 1))[..., None] + earth * np.clip(slope * 3, 0, 1)[..., None]
    plots = np.kron(rng.random((N // 3 + 1, N // 3 + 1)).astype(np.float32), np.ones((3, 3), np.float32))[:N, :N]
    paddy = np.array([0.50, 0.62, 0.30]) * (1 - plots[..., None]) + np.array([0.66, 0.66, 0.40]) * plots[..., None]  # plot to plot
    col = col * (1 - farm[..., None]) + paddy * farm[..., None]
    fk = np.clip((forest - 0.3) / 0.3, 0, 1)[..., None]
    col = col * (1 - fk) + np.array([0.20, 0.30, 0.17]) * fk
    tk = (town > 0)[..., None]
    roofs = np.array([0.55, 0.53, 0.50]) * (0.75 + 0.5 * rng.random(h.shape))[..., None]
    col = np.where(tk, roofs, col)
    settled = ((flat > 0.6) & (farm < 0.2) & (forest < 0.2) & (water < 0.3))[..., None]
    col = np.where(settled & ~tk, np.array([0.60, 0.58, 0.54]), col)
    col = col * (0.42 + 0.75 * lit)[..., None]
    wk = np.clip(water * 1.3, 0, 1)[..., None]
    col = col * (1 - wk) + np.array([0.36, 0.48, 0.55]) * wk
    return hr, np.clip(col, 0, 1).astype(np.float32)


def sample(arr, x, z):
    """Bilinear sample of a N*N(*C) field at world x, z (arrays)."""
    fi = np.clip((x + HALF) / CELL, 0, N - 1.001)
    fj = np.clip((z + HALF) / CELL, 0, N - 1.001)
    i = fi.astype(np.int32)
    j = fj.astype(np.int32)
    tx = fi - i
    tz = fj - j
    if arr.ndim == 3:
        tx = tx[..., None]
        tz = tz[..., None]
    a = arr[j, i] * (1 - tx) + arr[j, i + 1] * tx
    b = arr[j + 1, i] * (1 - tx) + arr[j + 1, i + 1] * tx
    return a * (1 - tz) + b * tz


def render(hr, col, cam, alt, look, fov=70.0, far=26000.0, horizon_at=0.3):
    cx, cz = cam
    ground = float(sample(hr, np.array([cx]), np.array([cz]))[0])
    ch = ground + alt
    yaw = math.atan2(look[0] - cx, look[1] - cz)  # 0 = +z
    fwd = np.array([math.sin(yaw), math.cos(yaw)])
    right = np.array([fwd[1], -fwd[0]])
    # Screen x -> ray direction on the ground plane.
    f = (W / 2) / math.tan(math.radians(fov) / 2)
    u = (np.arange(W) - W / 2 + 0.5)
    dirs = fwd[None, :] * f + right[None, :] * (-u[:, None])  # (left of screen = left of view)
    dirs /= np.linalg.norm(dirs, axis=1, keepdims=True)
    cosang = f / np.sqrt(f * f + u * u)
    horizon = H * horizon_at  # (a pilot looking level: the ground below, the far band near the top)
    # Depth steps: fine near, coarse far.
    ds = []
    d = 15.0
    while d < far:
        ds.append(d)
        d += max(2.0, d * 0.006)
    ds = np.array(ds, dtype=np.float32)
    S = ds.size
    ytop = np.empty((S, W), np.float32)
    cols = np.empty((S, W, 3), np.float32)
    sky = np.array([0.74, 0.79, 0.84], np.float32)
    for s in range(S):
        dist = ds[s]
        px = cx + dirs[:, 0] * dist / cosang
        pz = cz + dirs[:, 1] * dist / cosang
        hh = sample(hr, px, pz)
        ytop[s] = horizon - (hh - ch) / dist * f
        c = sample(col, px, pz)
        fog = 1.0 - math.exp(-dist / 14000.0)
        cols[s] = c * (1 - fog) + sky * fog
        out = (np.abs(px) > HALF) | (np.abs(pz) > HALF)
        if out.any():
            ytop[s, out] = H + 10  # off the map: nothing drawn
    cm = np.minimum.accumulate(ytop, axis=0)  # the occlusion line, rising with distance
    img = np.empty((H, W, 3), np.float32)
    rows = np.arange(H, dtype=np.float32)
    grad = np.clip((rows - 0) / (horizon + 1), 0, 1)[:, None]
    skyimg = np.array([0.52, 0.64, 0.80]) * (1 - grad) + sky * grad
    for c in range(W):
        # The first step whose occlusion line reaches row r draws it.
        neg = -cm[:, c]
        s_idx = np.searchsorted(neg, -rows - 0.5, side="left")  # first s with cm <= r + 0.5
        ok = s_idx < S
        img[:, c] = skyimg
        img[ok, c] = cols[s_idx[ok], c]
    return (np.clip(img, 0, 1) * 255).astype(np.uint8), (cx, cz, ch, fwd, right, f, horizon)


def project(camp, x, z, y):
    cx, cz, ch, fwd, right, f, horizon = camp
    dx, dz = x - cx, z - cz
    depth = dx * fwd[0] + dz * fwd[1]
    if depth < 50:
        return None
    side = dx * right[0] + dz * right[1]
    sx = W / 2 - side / depth * f
    sy = horizon - (y - ch) / depth * f
    if 0 <= sx < W and 0 <= sy < H:
        return sx, sy, depth
    return None


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--json", required=True)
    ap.add_argument("--raw", required=True)
    ap.add_argument("--views", required=True)
    ap.add_argument("--outdir", required=True)
    a = ap.parse_args()
    zd = json.load(open(a.json, encoding="utf-8"))
    h, m = load(a.raw, zd["id"])
    hr, col = build_scene(zd, h, m)
    views = json.load(open(a.views, encoding="utf-8"))
    os.makedirs(a.outdir, exist_ok=True)
    places = {}
    for f in zd.get("features", []):
        if f["type"] == "town":
            places[f["id"]] = (f.get("name", f["id"]), f["c"])
    try:
        font = ImageFont.truetype("arialbd.ttf", 16)
        small = ImageFont.truetype("arial.ttf", 14)
    except OSError:
        font = small = ImageFont.load_default()
    for v in views:
        img, camp = render(hr, col, v["cam"], float(v["alt"]), v["look"], float(v.get("fov", 70)), horizon_at=float(v.get("horizon", 0.3)))
        im = Image.fromarray(img)
        dr = ImageDraw.Draw(im)
        for lab in v.get("label", []):
            if isinstance(lab, dict):
                nm, c = lab["text"], lab["at"]
            else:
                nm, c = places[lab]
            y = float(sample(hr, np.array([c[0]]), np.array([c[1]]))[0]) + 40
            p = project(camp, c[0], c[1], y)
            if p:
                sx, sy, dep = p
                t = f"{nm} {dep / 1000:.1f} km"
                dr.line([(sx, sy), (sx, sy + 18)], fill=(30, 30, 30), width=1)
                dr.text((sx + 1, sy - 17), t, font=small, fill=(0, 0, 0), anchor="mm")
                dr.text((sx, sy - 18), t, font=small, fill=(255, 255, 255), anchor="mm")
        cap = v.get("caption", v["name"])
        dr.rectangle([0, H - 30, W, H], fill=(20, 20, 20))
        dr.text((10, H - 24), cap + f"   (camera {v['alt']:.0f} m over the ground; preview renderer, not the game's look)", font=small, fill=(235, 235, 235))
        out = os.path.join(a.outdir, f"{zd['id']}_view_{v['name']}.png")
        im.save(out)
        print("wrote", out)


if __name__ == "__main__":
    main()
