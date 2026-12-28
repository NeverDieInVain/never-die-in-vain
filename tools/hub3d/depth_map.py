"""The hub's depth from the solved camera, per picture pixel: how far the nearest OPAQUE surface of the 3D room is (the
shell, and each prop where its texel is opaque - a chair's painted back occludes, the air round it doesn't).
The live lobby's chibis (2D sprites drawn on the 3D room's picture) are depth-tested against it in their shader
(shaders/chibi_room.gdshader), exactly as the 3D test's pilot cards were: a pilot's card stands R metres in front of
its feet on the camera ray, so tall props, pillars and walls in front of it hide it.

Encoding: an 8-bit RGB PNG, d = base + (R * 256 + G) / 1000 metres (a 65.5 m range from base: the room's nearest
surface less a metre, written to room3d.json "depth_base"; the void is the top of the range). Out: assets/lounge/hub3d/room_depth.png (+ .import: lossless, no mipmaps).
"""
import json, os, sys
import numpy as np
from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import hubcam as C
import raster

IMPORT = """[remap]

importer="texture"
type="CompressedTexture2D"

[deps]

source_file="res://{dir}/room_depth.png"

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


def main():
    spec = json.load(open(os.path.join(C.SRC, "mesh_spec.json")))
    T = raster.load_tris()
    kinds = np.array([f["kind"] for f in spec["faces"]])
    props = np.array([f.get("prop") or "" for f in spec["faces"]], object)
    tk, tp = kinds[T["face"]], props[T["face"]]

    def sub(mask):
        return {k: (v[mask] if isinstance(v, np.ndarray) and len(v) == len(mask) else v) for k, v in T.items()}

    S = sub(tk == "shell")  # (not the void: far)
    _, invd, _ = raster.rasterize(S)
    depth = np.where(invd > 0, 1 / np.maximum(invd, 1e-12), np.inf)
    for p in sorted(set(tp[tk == "prop"])):
        Sp = sub((tk == "prop") & (tp == p))
        tri, invd, uvs = raster.rasterize(Sp)
        ok = tri >= 0
        if not ok.any():
            continue
        at = Sp["atlas"][np.maximum(tri, 0)]
        img = np.asarray(Image.open(os.path.join(C.HUB3D, "tex", at[ok][0] + ".png")).convert("RGBA"))
        h, w = img.shape[:2]
        tx = np.clip(np.floor(uvs[..., 0] * w).astype(int), 0, w - 1)
        ty = np.clip(np.floor(uvs[..., 1] * h).astype(int), 0, h - 1)
        a = img[ty, tx, 3] >= 128
        d = np.where(invd > 0, 1 / np.maximum(invd, 1e-12), np.inf)
        win = ok & a & (d < depth)
        depth[win] = d[win]
    # (opt-in "depth_gaps": [[x0, y0, x1, y1], ...] picture rects that never hide a pilot: a south door's opening -
    #  its leaf, lintel and sill - which a pilot walks into through the gate; the 2D lounge draws the pilot over them there)
    for x0, y0, x1, y1 in C.CFG.get("depth_gaps", []):
        depth[y0:y1, x0:x1] = np.inf
    base = float(np.floor(depth[np.isfinite(depth)].min()) - 1.0)
    depth = np.where(np.isfinite(depth), depth, base + 65.535)
    q = np.clip(np.round((depth - base) * 1000.0), 0, 65535).astype(np.int64)
    meta_p = os.path.join(C.HUB3D, "room3d.json")
    meta = json.load(open(meta_p)) if os.path.exists(meta_p) else {}
    meta.update({"room": C.ROOM, "area": C.CFG.get("area", C.ROOM), "depth_base": base, "image": C.CAM["image"]})
    # the live camera's clip planes (Hub3DRoom reads room3d.json "near" / "far", else camera.json's, else the hub's
    # 300 .. 420): a room's own (rooms/<room>.json "cam_near" / "cam_far"); else, for a room other than the hub, from
    # its nearest surface to just past the void quad (the farthest thing); the hub keeps its 300 .. 420
    meta.pop("near", None)
    meta.pop("far", None)
    if "cam_near" in C.CFG:
        meta.update({"near": C.CFG["cam_near"], "far": C.CFG["cam_far"]})
    elif C.ROOM != "hub":
        lay = json.load(open(os.path.join(C.SRC, "layout.json")))
        far = C.D - min(c[2] for c in lay["void"]["corners"]) + 5.0
        meta.update({"near": base, "far": float(np.ceil(far))})
    json.dump(meta, open(meta_p, "w"), indent=1)
    rgb = np.dstack([(q >> 8).astype(np.uint8), (q & 255).astype(np.uint8), np.zeros_like(q, np.uint8)])
    Image.fromarray(rgb).save(os.path.join(C.HUB3D, "room_depth.png"))
    ip = os.path.join(C.HUB3D, "room_depth.png.import")
    if not os.path.exists(ip):
        open(ip, "w").write(IMPORT.replace("{dir}", C.CFG["out"]))
    print("depth: %.2f .. %.2f m (base %.0f)" % (depth.min(), depth[depth < base + 65].max(), base))


if __name__ == "__main__":
    main()
