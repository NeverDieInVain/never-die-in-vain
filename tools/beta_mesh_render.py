"""Model sheets of the BETA meshes without a Godot window: a small software rasteriser over the
triangle soup tools/beta_mesh_dump.gd writes (vertex colours, flat lit, z-buffered).

    python tools/beta_mesh_render.py <dump dir> <out.png> <mesh> [<mesh> ...] [--views front,side,34,rear,top]
        [--before <dump dir 2>]   (a row per mesh: the before dump's above the after dump's)
        [--size 420x300]

Views look at the mesh's bounding box: front (from -z, the BETA's front), side (from -x), 34 (a
front quarter from above), low (a front quarter at a TSF's eye line), rear, top.
"""
import sys
import math
import numpy as np
from PIL import Image, ImageDraw


def load(path):
    raw = np.fromfile(path, dtype=np.uint8)
    n = int(np.frombuffer(raw[:4].tobytes(), dtype=np.int32)[0])
    a = np.frombuffer(raw[4:4 + n * 36].tobytes(), dtype=np.float32).reshape(n, 9)
    return a


def look_at(eye, tgt):
    f = tgt - eye
    f = f / np.linalg.norm(f)
    up = np.array([0.0, 1.0, 0.0])
    r = np.cross(f, up)
    if np.linalg.norm(r) < 1e-4:
        r = np.array([1.0, 0, 0])
    r = r / np.linalg.norm(r)
    u = np.cross(r, f)
    return r, u, f


VIEWS = {
    # direction from the centre to the eye (unnormalised), and a height bias
    "front": (np.array([0.0, 0.25, -1.0]), 0.0),
    "side": (np.array([-1.0, 0.2, 0.0]), 0.0),
    "34": (np.array([-0.8, 0.55, -1.0]), 0.0),
    "low": (np.array([-0.55, 0.08, -1.0]), 0.0),
    "rear": (np.array([0.7, 0.45, 1.0]), 0.0),
    "top": (np.array([0.0, 1.0, -0.25]), 0.0),
}


FOCUS = None  # (centre, radius): --focus x,y,z,r frames that instead of the whole mesh


def render(a, view, W, H, bg=(150, 160, 170)):
    pos = a[:, 0:3].astype(np.float64)
    col = np.clip(a[:, 3:6].astype(np.float64), 0, 1)
    lo = pos.min(0)
    hi = pos.max(0)
    c = (lo + hi) * 0.5
    rad = np.linalg.norm(hi - lo) * 0.5
    if FOCUS is not None:
        c, rad = FOCUS
    d, _ = VIEWS[view]
    d = d / np.linalg.norm(d)
    fov = math.radians(32)
    dist = rad / math.tan(fov * 0.5) * 1.02
    eye = c + d * dist
    r, u, f = look_at(eye, c)
    rel = pos - eye
    x = rel @ r
    y = rel @ u
    z = rel @ f
    s = (H * 0.5) / math.tan(fov * 0.5)
    sx = W * 0.5 + x / z * s
    sy = H * 0.5 - y / z * s
    img = np.zeros((H, W, 3))
    img[:] = np.array(bg) / 255.0
    # ground line shading: a darker band under y=0
    zb = np.full((H, W), np.inf)
    light = np.array([0.45, 0.8, -0.4])
    light /= np.linalg.norm(light)
    ntri = len(a) // 3
    for t in range(ntri):
        i = t * 3
        p = pos[i:i + 3]
        nrm = np.cross(p[1] - p[0], p[2] - p[0])
        ln = np.linalg.norm(nrm)
        if ln < 1e-9:
            continue
        nrm /= ln
        if np.dot(nrm, p[0] - eye) > 0:
            nrm = -nrm
        lam = 0.42 + 0.68 * max(0.0, float(np.dot(nrm, light)))
        X = sx[i:i + 3]
        Y = sy[i:i + 3]
        Z = z[i:i + 3]
        if (Z <= 0.1).any():
            continue
        x0 = max(int(math.floor(X.min())), 0)
        x1 = min(int(math.ceil(X.max())), W - 1)
        y0 = max(int(math.floor(Y.min())), 0)
        y1 = min(int(math.ceil(Y.max())), H - 1)
        if x0 > x1 or y0 > y1:
            continue
        gx, gy = np.meshgrid(np.arange(x0, x1 + 1) + 0.5, np.arange(y0, y1 + 1) + 0.5)
        den = (Y[1] - Y[2]) * (X[0] - X[2]) + (X[2] - X[1]) * (Y[0] - Y[2])
        if abs(den) < 1e-9:
            continue
        w0 = ((Y[1] - Y[2]) * (gx - X[2]) + (X[2] - X[1]) * (gy - Y[2])) / den
        w1 = ((Y[2] - Y[0]) * (gx - X[2]) + (X[0] - X[2]) * (gy - Y[2])) / den
        w2 = 1 - w0 - w1
        m = (w0 >= -1e-6) & (w1 >= -1e-6) & (w2 >= -1e-6)
        if not m.any():
            continue
        zz = w0 * Z[0] + w1 * Z[1] + w2 * Z[2]
        sub = zb[y0:y1 + 1, x0:x1 + 1]
        m &= zz < sub
        if not m.any():
            continue
        cc = (w0[..., None] * col[i] + w1[..., None] * col[i + 1] + w2[..., None] * col[i + 2]) * lam
        sub[m] = zz[m]
        img[y0:y1 + 1, x0:x1 + 1][m] = np.clip(cc[m], 0, 1)
    return Image.fromarray((img * 255).astype(np.uint8))


def main():
    args = sys.argv[1:]
    views = ["front", "side", "34", "rear"]
    before = None
    W, H = 420, 300
    cols = 0
    pos = []
    i = 0
    while i < len(args):
        if args[i] == "--views":
            views = args[i + 1].split(",")
            i += 2
        elif args[i] == "--before":
            before = args[i + 1]
            i += 2
        elif args[i] == "--focus":
            global FOCUS
            v = [float(x) for x in args[i + 1].split(",")]
            FOCUS = (np.array(v[:3]), v[3])
            i += 2
        elif args[i] == "--cols":
            cols = int(args[i + 1])
            i += 2
        elif args[i] == "--size":
            W, H = [int(v) for v in args[i + 1].split("x")]
            i += 2
        else:
            pos.append(args[i])
            i += 1
    dump, out, names = pos[0], pos[1], pos[2:]
    rows = []
    for nm in names:
        for src, tag in ([(before, "before"), (dump, "after")] if before else [(dump, "")]):
            try:
                a = load(f"{src}/{nm}.bin")
            except FileNotFoundError:
                continue
            ims = [render(a, v, W, H) for v in views]
            nc = cols or len(views)
            nr = (len(views) + nc - 1) // nc
            row = Image.new("RGB", (W * nc, H * nr))
            for k, im in enumerate(ims):
                row.paste(im, ((k % nc) * W, (k // nc) * H))
            dr = ImageDraw.Draw(row)
            dr.text((6, 4), f"{nm} {tag}  {len(a) // 3} tris", fill=(255, 255, 0))
            rows.append(row)
    sheet = Image.new("RGB", (rows[0].width, sum(r.height for r in rows)))
    y = 0
    for r in rows:
        sheet.paste(r, (0, y))
        y += r.height
    sheet.save(out)
    print("wrote", out, sheet.size)


if __name__ == "__main__":
    main()
