"""A small exact software rasterizer for the hub scene seen from the solved camera (pixel centres, nearest
surface wins), used by the bake (which surface each picture pixel shows) and as a reference render.

Triangles come from mesh_dump.json (what Blender exported). Screen-space barycentrics at the pixel centre, depth
by interpolating 1/d (exact for a pinhole), UVs perspective-correct (u/d interpolated, divided by 1/d) - the same
maths the GPU does.
"""
import json, os, sys
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import hubcam as C

DIR = C.HUB3D


def load_tris(dump=None):
    dump = dump or json.load(open(os.path.join(C.SRC, "mesh_dump.json")))
    P, UV, AT, FACE, OBJ = [], [], [], [], []
    for oi, o in enumerate(dump["objects"]):
        V = np.array(o["verts"])
        for t in o["tris"]:
            P.append(V[t["v"]])
            UV.append(t["uv"])
            AT.append(t["atlas"])
            FACE.append(t["face"])
            OBJ.append(oi)
    return {"P": np.array(P), "UV": np.array(UV, float), "atlas": np.array(AT), "face": np.array(FACE),
            "obj": np.array(OBJ), "dump": dump}


def rasterize(T, W=None, H=None, ox=0.0, oy=0.0, scale=1.0, cull=True):
    """For each pixel of a W x H window whose top-left is picture point (ox, oy), sampling the picture every
    1/scale px: the triangle index (-1: none), inverse depth, and perspective-correct UV."""
    W = W or C.CAM["image"][0]
    H = H or C.CAM["image"][1]
    tri = np.full((H, W), -1, np.int32)
    invd = np.zeros((H, W))
    uvs = np.zeros((H, W, 2))
    bary = np.zeros((H, W, 3))
    camp = np.array([0.0, C.H, C.D])
    for i, p in enumerate(T["P"]):
        n = np.cross(p[1] - p[0], p[2] - p[0])
        if np.linalg.norm(n) < 1e-14:
            continue
        if cull and np.dot(n, camp - p[0]) <= 0:
            continue
        s = C.project(p)
        sx, sy = (s[:, 0] - ox) * scale, (s[:, 1] - oy) * scale  # window pixel units
        w = 1.0 / (C.D - p[:, 2])
        x0, x1 = int(np.floor(sx.min() - 0.5)), int(np.ceil(sx.max() + 0.5))
        y0, y1 = int(np.floor(sy.min() - 0.5)), int(np.ceil(sy.max() + 0.5))
        x0, y0, x1, y1 = max(x0, 0), max(y0, 0), min(x1, W), min(y1, H)
        if x0 >= x1 or y0 >= y1:
            continue
        yy, xx = np.mgrid[y0:y1, x0:x1].astype(float) + 0.5
        den = (sy[1] - sy[2]) * (sx[0] - sx[2]) + (sx[2] - sx[1]) * (sy[0] - sy[2])
        if abs(den) < 1e-3:  # (an edge-on face: no area on screen; the GPU draws nothing for it either)
            continue
        l0 = ((sy[1] - sy[2]) * (xx - sx[2]) + (sx[2] - sx[1]) * (yy - sy[2])) / den
        l1 = ((sy[2] - sy[0]) * (xx - sx[2]) + (sx[0] - sx[2]) * (yy - sy[2])) / den
        l2 = 1 - l0 - l1
        inside = (l0 >= 0) & (l1 >= 0) & (l2 >= 0)
        if not inside.any():
            continue
        iw = l0 * w[0] + l1 * w[1] + l2 * w[2]
        sub_inv = invd[y0:y1, x0:x1]
        win = inside & (iw > sub_inv)
        if not win.any():
            continue
        sub_inv[win] = iw[win]
        tri[y0:y1, x0:x1][win] = i
        uv = T["UV"][i]
        pu = (l0 * w[0] * uv[0, 0] + l1 * w[1] * uv[1, 0] + l2 * w[2] * uv[2, 0]) / iw
        pv = (l0 * w[0] * uv[0, 1] + l1 * w[1] * uv[1, 1] + l2 * w[2] * uv[2, 1]) / iw
        uvs[y0:y1, x0:x1, 0][win] = pu[win]
        uvs[y0:y1, x0:x1, 1][win] = pv[win]
    return tri, invd, uvs


def render(T, atlases, **kw):
    """Reference render: nearest texel at each pixel's UV."""
    tri, invd, uvs = rasterize(T, **kw)
    H, W = tri.shape
    out = np.zeros((H, W, 3), np.uint8)
    ok = tri >= 0
    at = np.where(ok, T["atlas"][np.maximum(tri, 0)], -1)
    for a, img in enumerate(atlases):
        m = at == a
        if not m.any():
            continue
        h, w = img.shape[:2]
        tx = np.clip(np.floor(uvs[..., 0][m] * w).astype(int), 0, w - 1)
        ty = np.clip(np.floor(uvs[..., 1][m] * h).astype(int), 0, h - 1)
        out[m] = img[ty, tx]
    return out, tri
