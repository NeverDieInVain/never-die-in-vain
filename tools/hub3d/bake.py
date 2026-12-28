"""Bake the hub's textures by projecting pictures from the solved camera (nearest everywhere, no filtering).

Each texel of each face (and a PAD-texel ring round it): its world point (the face's own triangle, barycentric from
the UVs, extrapolated in the ring) projected to a picture pixel takes:
  shell faces, the void   src/shell.png (the hub with its loose furniture and their shadows painted out)
  prop faces              src/target.png (the hub as painted), alpha = src/prop_alpha.png where this prop is the
                          front-most thing at that pixel
  shadow decals           src/shadow_k.png (the light multiplier) where src/shadow_decal_id.png says the pixel is
                          this decal's; 1 (no effect) elsewhere
A texel the camera doesn't see (behind something) gets a plausible fill instead:
  * SEEN = its face shows at its pixel or one of the 8 round it, or it lies level (2 cm) with the nearest surface
    there (coplanar faces z-fight on a GPU) - the shell judged without the props, the props with everything;
  * shell: the floor patched from whole tiles away (plain floor only), the rest inpainted (OpenCV Telea);
  * props: colour and alpha inpainted from the face's seen texels; a face nobody sees (the back, the far side, the
    sides along the camera's rays) gets the prop's front face (mirrored for the back), else its top.
Out: assets/lounge/hub3d/tex/<texture>.png (+ .import: lossless, no mipmaps, never VRAM-compressed),
     src/bake_stats.json
"""
import json, os, sys, time
import numpy as np
import cv2
from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import hubcam as C
import raster

TEX = os.path.join(C.HUB3D, "tex")
IMPORT = """[remap]

importer="texture"
type="CompressedTexture2D"

[deps]

source_file="res://{dir}/tex/{name}.png"

[params]

compress/mode=0
compress/high_quality=false
compress/lossy_quality=0.7
compress/uastc_level=0
compress/rdo_quality_loss=0.0
compress/hdr_compression=1
compress/normal_map=0
compress/channel_pack=0
mipmaps/generate=false
mipmaps/limit=-1
roughness/mode=0
roughness/src_normal=""
process/channel_remap/red=0
process/channel_remap/green=1
process/channel_remap/blue=2
process/channel_remap/alpha=3
process/fix_alpha_border=false
process/premult_alpha=false
process/normal_map_invert_y=false
process/hdr_as_srgb=false
process/hdr_clamp_exposure=false
process/size_limit=0
detect_3d/compress_to=0
"""


def neighbours(buf):
    H, W = buf.shape
    p = np.pad(buf, 1, constant_values=-2)
    return [p[1 + dy:1 + dy + H, 1 + dx:1 + dx + W] for dy in (-1, 0, 1) for dx in (-1, 0, 1)]


def main():
    t0 = time.time()
    spec = json.load(open(os.path.join(C.SRC, "mesh_spec.json")))
    faces = spec["faces"]
    T = raster.load_tris()
    kind = np.array([f["kind"] for f in faces])
    fprop = np.array([f.get("prop") or "" for f in faces], object)
    tk = kind[T["face"]]
    tgt = np.asarray(Image.open(os.path.join(C.SRC, "target.png")).convert("RGB"))
    shell = np.asarray(Image.open(os.path.join(C.SRC, "shell.png")).convert("RGB"))
    alpha = np.asarray(Image.open(os.path.join(C.SRC, "prop_alpha.png"))) > 0
    kimg = np.asarray(Image.open(os.path.join(C.SRC, "shadow_k.png")).convert("RGB"))
    did = cv2.imread(os.path.join(C.SRC, "shadow_decal_id.png"), cv2.IMREAD_UNCHANGED).astype(np.int32)
    has_glow = any(f["kind"] == "glow" for f in faces)  # (opt-in glow decals: src/glow_g.png where src/glow_id.png is theirs)
    gimg = np.asarray(Image.open(os.path.join(C.SRC, "glow_g.png")).convert("RGB")) if has_glow else None
    gid = cv2.imread(os.path.join(C.SRC, "glow_id.png"), cv2.IMREAD_UNCHANGED).astype(np.int32) if has_glow else None
    Hi, Wi = tgt.shape[:2]

    def sub(mask):
        return {k: (v[mask] if isinstance(v, np.ndarray) and len(v) == len(mask) else v) for k, v in T.items()}

    views = {}
    for nm, m in (("shell", np.isin(tk, ["shell", "void"])), ("full", np.isin(tk, ["shell", "void", "prop"]))):
        S = sub(m)
        tri, invd, _ = raster.rasterize(S)
        fb = np.where(tri >= 0, S["face"][np.maximum(tri, 0)], -1)
        views[nm] = (fb, neighbours(fb), np.where(invd > 0, 1.0 / np.maximum(invd, 1e-12), np.inf))
    owner_prop = np.where(views["full"][0] >= 0, fprop[np.maximum(views["full"][0], 0)], "")
    # Where the front prop is see-through (not its own painted pixel: the air round a plant's leaves), the prop behind
    # it is what the picture shows: the props' view takes the next surface there (a chest under a plant standing on it)
    fb, _, zd = views["full"]
    fb, zd = fb.copy(), zd.copy()
    clear = (owner_prop != "") & ~alpha & bool(C.CFG.get("see_through_props", False))  # (opt-in: the bedrooms)
    for p in sorted(set(owner_prop[clear])):
        m = clear & (owner_prop == p)
        S = sub(np.isin(tk, ["shell", "void", "prop"]) & (fprop[T["face"]] != p))
        tri, invd, _ = raster.rasterize(S)
        fb2 = np.where(tri >= 0, S["face"][np.maximum(tri, 0)], -1)
        fb[m] = fb2[m]
        owner_prop[m] = np.where(fb2 >= 0, fprop[np.maximum(fb2, 0)], "")[m]
        zd[m] = np.where(invd > 0, 1.0 / np.maximum(invd, 1e-12), np.inf)[m]
    views["full"] = (fb, neighbours(fb), zd)
    PAD = spec["pad"]
    A = {a["name"]: a for a in spec["atlases"]}
    col = {n: np.zeros((a["size"][1], a["size"][0], 3), np.uint8) for n, a in A.items()}
    alp = {n: np.zeros((a["size"][1], a["size"][0]), bool) for n, a in A.items() if a["kind"] == "prop"}
    seen = {n: np.zeros((a["size"][1], a["size"][0]), bool) for n, a in A.items()}
    prio = {n: np.full((a["size"][1], a["size"][0]), -np.inf) for n, a in A.items()}
    for n, a in A.items():
        if a["kind"] == "shadow":
            col[n][:] = 127  # (k = 1: stored k * 127)
    for i in range(len(T["P"])):
        fi = T["face"][i]
        f = faces[fi]
        a = f["atlas"]
        Ha, Wa = col[a].shape[:2]
        x0, y0, nu, nv = f["rect"]
        rx0, ry0, rx1, ry1 = max(x0 - PAD, 0), max(y0 - PAD, 0), min(x0 + nu + PAD, Wa), min(y0 + nv + PAD, Ha)
        tv, tu = np.mgrid[ry0:ry1, rx0:rx1].astype(float) + 0.5
        uv = T["UV"][i] * [Wa, Ha]
        den = (uv[1, 1] - uv[2, 1]) * (uv[0, 0] - uv[2, 0]) + (uv[2, 0] - uv[1, 0]) * (uv[0, 1] - uv[2, 1])
        if abs(den) < 1e-12:
            continue
        b0 = ((uv[1, 1] - uv[2, 1]) * (tu - uv[2, 0]) + (uv[2, 0] - uv[1, 0]) * (tv - uv[2, 1])) / den
        b1 = ((uv[2, 1] - uv[0, 1]) * (tu - uv[2, 0]) + (uv[0, 0] - uv[2, 0]) * (tv - uv[2, 1])) / den
        b2 = 1 - b0 - b1
        pr = np.minimum(np.minimum(b0, b1), b2)
        cur = prio[a][ry0:ry1, rx0:rx1]
        take = pr > cur
        if not take.any():
            continue
        P = T["P"][i]
        Wp = b0[..., None] * P[0] + b1[..., None] * P[1] + b2[..., None] * P[2]
        s = C.project(Wp.reshape(-1, 3)).reshape(Wp.shape[:2] + (2,))
        if f["kind"] == "void":
            s = np.round(s - 0.5) + 0.5
        px, py = np.floor(s[..., 0]).astype(int), np.floor(s[..., 1]).astype(int)
        inb = (px >= 0) & (px < Wi) & (py >= 0) & (py < Hi)
        pxc, pyc = np.clip(px, 0, Wi - 1), np.clip(py, 0, Hi - 1)
        cur[take] = pr[take]
        if f["kind"] == "shadow":
            v = np.where((did[pyc, pxc] == f["decal"])[..., None] & inb[..., None], kimg[pyc, pxc], 127)
            col[a][ry0:ry1, rx0:rx1][take] = v[take]
            seen[a][ry0:ry1, rx0:rx1][take] = True
            continue
        if f["kind"] == "glow":  # (0 = no light added, off its own pixels)
            v = np.where((gid[pyc, pxc] == f["glow"])[..., None] & inb[..., None], gimg[pyc, pxc], 0)
            col[a][ry0:ry1, rx0:rx1][take] = v[take]
            seen[a][ry0:ry1, rx0:rx1][take] = True
            continue
        fb, nbr, zdep = views["shell" if f["kind"] in ("shell", "void") else "full"]
        sn = np.zeros(px.shape, bool)
        for nb in nbr:
            sn |= nb[pyc, pxc] == fi
        sn |= np.abs((C.D - Wp[..., 2]) - zdep[pyc, pxc]) < 0.02
        sn &= inb
        src = shell if f["kind"] in ("shell", "void") else tgt
        col[a][ry0:ry1, rx0:rx1][take] = src[pyc, pxc][take]
        seen[a][ry0:ry1, rx0:rx1][take] = sn[take]
        if f["kind"] == "prop":
            al = alpha[pyc, pxc] & (owner_prop[pyc, pxc] == f["prop"]) & sn
            alp[a][ry0:ry1, rx0:rx1][take] = al[take]
    t1 = time.time()
    # ---------------------------------------------------------------- fills
    stats = {"hidden_texels": 0, "texels": 0}
    rect_of = lambda f: f["rect"]

    def region(f):
        a = f["atlas"]
        x0, y0, nu, nv = f["rect"]
        Ha, Wa = col[a].shape[:2]
        return (slice(max(y0 - PAD, 0), min(y0 + nv + PAD, Ha)), slice(max(x0 - PAD, 0), min(x0 + nu + PAD, Wa)))

    obj_med = {}
    for f in faces:
        if f["kind"] in ("shell", "void", "prop"):
            sl = region(f)
            sn = seen[f["atlas"]][sl]
            if sn.any():
                obj_med.setdefault(f.get("prop") or f["kind"], []).append(np.median(col[f["atlas"]][sl][sn], 0))
    obj_med = {k: np.median(np.array(v), 0).astype(np.uint8) for k, v in obj_med.items()}
    by_prop = {}
    for f in faces:
        if f["kind"] == "prop":
            by_prop.setdefault(f["prop"], {})[f["name"].rsplit("/", 1)[1]] = f
    for f in faces:
        if f["kind"] in ("shadow", "glow"):
            continue
        a = f["atlas"]
        sl = region(f)
        img, sn = col[a][sl], seen[a][sl]
        stats["texels"] += sn.size
        hid = ~sn
        if not hid.any():
            continue
        stats["hidden_texels"] += int(hid.sum())
        if f["kind"] == "void":
            img[hid] = np.median(img[sn], 0).astype(np.uint8)
            continue
        if f["kind"] == "prop":
            al = alp[a][sl]
            if sn.mean() < 0.05:  # nobody sees it: borrow the prop's front (mirrored for the back), else its top
                side = f["name"].rsplit("/", 1)[1]
                for donor in ("front", "top"):
                    d = by_prop[f["prop"]].get(donor)
                    if d is None or d is f:
                        continue
                    dsl = region(d)
                    if seen[d["atlas"]][dsl].mean() < 0.05:
                        continue
                    dc = col[d["atlas"]][dsl]
                    da = alp[d["atlas"]][dsl].astype(np.uint8) * 255
                    if side == "back":
                        dc, da = dc[:, ::-1], da[:, ::-1]
                    img[:] = cv2.resize(dc, (img.shape[1], img.shape[0]), interpolation=cv2.INTER_NEAREST)
                    al[:] = cv2.resize(da, (img.shape[1], img.shape[0]), interpolation=cv2.INTER_NEAREST) > 127
                    break
                else:
                    img[:] = obj_med.get(f["prop"], np.array([60, 60, 70], np.uint8))
                    al[:] = True
                continue
            mask = hid.astype(np.uint8) * 255
            img[:] = cv2.inpaint(np.ascontiguousarray(img), mask, 3, cv2.INPAINT_TELEA)
            am = cv2.inpaint(np.ascontiguousarray((al * 255).astype(np.uint8)), mask, 3, cv2.INPAINT_TELEA)
            al[hid] = am[hid] > 127
            continue
        if not sn.any():
            img[:] = obj_med.get("shell", np.array([60, 60, 70], np.uint8))
            continue
        if f.get("group") == "floor" or f["object"].startswith("shell_floor"):
            q = np.array(f["corners"])
            nu, nv = f["rect"][2], f["rect"][3]
            per_x = nu / max(1e-6, np.linalg.norm(q[1] - q[0]))
            per_z = nv / max(1e-6, np.linalg.norm(q[3] - q[0]))
            hh, ww = sn.shape
            ys, xs = np.mgrid[0:hh, 0:ww]
            for k in range(1, 7):
                for dx, dz in ((k, 0), (-k, 0), (0, k), (0, -k)):
                    if not hid.any():
                        break
                    sx, sz = int(round(dx * per_x)), int(round(-dz * per_z))
                    src = np.roll(np.roll(img, -sz, 0), -sx, 1)
                    srcs = np.roll(np.roll(sn, -sz, 0), -sx, 1)
                    valid = (ys + sz >= 0) & (ys + sz < hh) & (xs + sx >= 0) & (xs + sx < ww)
                    sf = src.astype(int)
                    lum = sf @ [0.299, 0.587, 0.114]
                    plain = ((sf.max(2) - sf.min(2)) < 42) & (lum > 70) & (lum < 180)
                    m = hid & srcs & valid & plain
                    img[m] = src[m]
                    sn = sn | m
                    hid = ~sn
        if hid.any():
            img[:] = cv2.inpaint(np.ascontiguousarray(img), hid.astype(np.uint8) * 255, 3, cv2.INPAINT_TELEA)
    t2 = time.time()
    os.makedirs(TEX, exist_ok=True)
    for old in os.listdir(TEX):
        if old.endswith(".png") or old.endswith(".png.import"):
            if old.split(".png")[0] not in A:
                os.remove(os.path.join(TEX, old))
    for n, a in A.items():
        if a["kind"] == "prop":
            rgba = np.dstack([col[n], (alp[n] * 255).astype(np.uint8)])
            Image.fromarray(rgba, "RGBA").save(os.path.join(TEX, n + ".png"), optimize=True)
        else:
            Image.fromarray(col[n]).save(os.path.join(TEX, n + ".png"), optimize=True)
        ip = os.path.join(TEX, n + ".png.import")
        if not os.path.exists(ip):
            open(ip, "w").write(IMPORT.replace("{dir}", C.CFG["out"]).replace("{name}", n))
    for n in ("shell_atlas", "shell_atlas_0"):
        if n in seen:
            Image.fromarray((seen[n] * 255).astype(np.uint8)).save(os.path.join(C.SRC, "bake_mask_%s.png" % n))
    stats["seconds"] = {"project": t1 - t0, "fill": t2 - t1}
    stats["textures"] = len(A)
    json.dump(stats, open(os.path.join(C.SRC, "bake_stats.json"), "w"), indent=1)
    print(stats)


if __name__ == "__main__":
    main()
