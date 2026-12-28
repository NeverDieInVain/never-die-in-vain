"""Reference render of the baked hub from the solved camera with the software rasterizer (raster.py): what the GPU
should produce. Shell + void (opaque), every prop alpha-tested (nearest opaque texel wins), the shadow decals
multiplying the result in linear light where they are the nearest surface (3 mm proud of it).

usage: soft_render.py OUT.png [ox oy w h]    (a window of the picture: the pan)
"""
import json, os, sys
import numpy as np
from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import raster
import hubcam as C


def lin(a):
    a = a / 255.0
    return np.where(a <= 0.04045, a / 12.92, ((a + 0.055) / 1.055) ** 2.4)


def srgb(l):
    l = np.clip(l, 0, 1)
    return np.where(l <= 0.0031308, l * 12.92, 1.055 * l ** (1 / 2.4) - 0.055) * 255.0


def render(T=None, spec=None, texdir=None, with_depth=False, **kw):
    """(texdir: the baked textures' folder, default the room's tex/; with_depth: also return the depth of the
    nearest opaque surface per pixel - tools/hub3d/dress.py)"""
    spec = spec or json.load(open(os.path.join(C.SRC, "mesh_spec.json")))
    T = T or raster.load_tris()
    tex = {}
    for a in spec["atlases"]:
        im = Image.open(os.path.join(texdir or os.path.join(C.HUB3D, "tex"), a["name"] + ".png"))
        tex[a["name"]] = np.asarray(im.convert("RGBA" if a["kind"] == "prop" else "RGB"))
    kinds = np.array([f["kind"] for f in spec["faces"]])
    props = np.array([f.get("prop") or "" for f in spec["faces"]], object)
    tk = kinds[T["face"]]
    tp = props[T["face"]]

    def sub(mask):
        return {k: (v[mask] if isinstance(v, np.ndarray) and len(v) == len(mask) else v) for k, v in T.items()}

    def sample(S, tri, uvs, keep_alpha=False):
        H, W = tri.shape
        out = np.zeros((H, W, 4), np.uint8)
        ok = tri >= 0
        at = np.where(ok, S["atlas"][np.maximum(tri, 0)], "")
        for a in np.unique(at[ok]):
            m = at == a
            img = tex[a]
            h, w = img.shape[:2]
            tx = np.clip(np.floor(uvs[..., 0][m] * w).astype(int), 0, w - 1)
            ty = np.clip(np.floor(uvs[..., 1][m] * h).astype(int), 0, h - 1)
            v = img[ty, tx]
            out[m, :v.shape[1]] = v
            if v.shape[1] == 3:
                out[m, 3] = 255
        return out

    S = sub(np.isin(tk, ["shell", "void"]))
    tri, invd, uvs = raster.rasterize(S, **kw)
    img = sample(S, tri, uvs)[..., :3].astype(float)
    depth = np.where(invd > 0, 1 / np.maximum(invd, 1e-12), np.inf)
    for p in sorted(set(tp[tk == "prop"])):
        Sp = sub((tk == "prop") & (tp == p))
        tri, invd, uvs = raster.rasterize(Sp, **kw)
        c = sample(Sp, tri, uvs)
        d = np.where(invd > 0, 1 / np.maximum(invd, 1e-12), np.inf)
        win = (tri >= 0) & (c[..., 3] >= 128) & (d < depth)
        img[win] = c[win, :3]
        depth[win] = d[win]
    # every shadow multiplies (no depth writes: overlapping shadows all apply, as blend_mul does on the GPU)
    kk = np.ones(img.shape)
    # (per decal, not per prop: one prop's decals on different planes can overlap in the picture - a floor decal
    #  under a wall-cap one - and the GPU applies both)
    tdec = np.array([f.get("decal", -1) for f in spec["faces"]])[T["face"]]
    for dcl in sorted(set(tdec[tk == "shadow"])):
        Sd = sub((tk == "shadow") & (tdec == dcl))
        tri, invd, uvs = raster.rasterize(Sd, **kw)
        k = sample(Sd, tri, uvs)[..., :3] / 127.0  # (stored k * 127)
        d = np.where(invd > 0, 1 / np.maximum(invd, 1e-12), np.inf)
        on = (tri >= 0) & (d <= depth + 1e-6)
        kk[on] *= k[on]
    # every glow decal adds its light (blend_add on the GPU; its texture is sRGB-encoded, decoded by the sampler)
    gg = np.zeros(img.shape)
    tglo = np.array([f.get("glow", -1) for f in spec["faces"]])[T["face"]]
    for gl in sorted(set(tglo[tk == "glow"])):
        Sg = sub((tk == "glow") & (tglo == gl))
        tri, invd, uvs = raster.rasterize(Sg, **kw)
        g = lin(sample(Sg, tri, uvs)[..., :3].astype(float))
        d = np.where(invd > 0, 1 / np.maximum(invd, 1e-12), np.inf)
        on = (tri >= 0) & (d <= depth + 1e-6)
        gg[on] += g[on]
    out = srgb(lin(img) * kk + gg)
    out = np.clip(np.round(out), 0, 255).astype(np.uint8)
    return (out, depth) if with_depth else out


if __name__ == "__main__":
    a = sys.argv[2:]
    kw = {}
    if a:
        ox, oy, w, h = [float(v) for v in a]
        kw = dict(W=int(w), H=int(h), ox=ox, oy=oy)
    img = render(**kw)
    Image.fromarray(img).save(sys.argv[1])
    print("rendered", img.shape)
