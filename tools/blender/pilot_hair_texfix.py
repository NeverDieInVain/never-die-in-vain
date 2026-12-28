"""A pilot's hair gets its own texture with nothing but hair in it (2026-11-01, the Developer: "what causes that
speckliness in the hair when zoomed out"). Meshy packs a figure's texture as a jigsaw of small islands edge to edge
(hair beside skin beside jeans, no padding), so at lobby zoom the smaller mipmaps average skin into the hair islands'
edges: orange specks. Here every texel the hair's UVs don't cover is filled with the nearest hair colour (a push-pull
pyramid), and the hair material gets that copy; the body keeps its own texture.

    blender -b -P tools/blender/pilot_hair_texfix.py -- <pilot .glb> <out .glb>
"""
import sys
import numpy as np
import bpy

src, out = sys.argv[sys.argv.index("--") + 1:][:2]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=src)
hair = next(o for o in bpy.data.objects if o.type == "MESH" and "hair" in o.name)
mat = hair.data.materials[0].copy()
hair.data.materials[0] = mat
tex = next(n for n in mat.node_tree.nodes if n.type == "TEX_IMAGE" and n.image and "normal" not in n.image.name.lower()
           and any(l.to_socket.name == "Base Color" for l in n.outputs[0].links))
img = tex.image
w, h = img.size
px = np.empty(w * h * 4, np.float32)
img.pixels.foreach_get(px)
px = px.reshape(h, w, 4)

# the hair's UV triangles rasterised into a mask (pixel centres inside a triangle), grown by one texel
mask = np.zeros((h, w), bool)
uv = hair.data.uv_layers.active.data
hair.data.calc_loop_triangles()
for t in hair.data.loop_triangles:
    p = np.array([tuple(uv[i].uv) for i in t.loops]) * (w, h) - 0.5
    x0, y0 = np.floor(p.min(0)).astype(int)
    x1, y1 = np.ceil(p.max(0)).astype(int)
    x0, y0, x1, y1 = max(x0, 0), max(y0, 0), min(x1, w - 1), min(y1, h - 1)
    if x1 < x0 or y1 < y0:
        continue
    gx, gy = np.meshgrid(np.arange(x0, x1 + 1), np.arange(y0, y1 + 1))
    (ax, ay), (bx, by), (cx, cy) = p
    d = (by - cy) * (ax - cx) + (cx - bx) * (ay - cy)
    if abs(d) < 1e-12:
        continue
    l1 = ((by - cy) * (gx - cx) + (cx - bx) * (gy - cy)) / d
    l2 = ((cy - ay) * (gx - cx) + (ax - cx) * (gy - cy)) / d
    inside = (l1 >= -0.02) & (l2 >= -0.02) & (1 - l1 - l2 >= -0.02)
    mask[gy[inside], gx[inside]] = True
m = mask.copy()
m[1:] |= mask[:-1]; m[:-1] |= mask[1:]; m[:, 1:] |= mask[:, :-1]; m[:, :-1] |= mask[:, 1:]
mask = m
print("HAIR texels %d of %d (%.1f%%)" % (mask.sum(), w * h, 100.0 * mask.sum() / (w * h)))


def fill(c, k):
    """Push-pull: the masked colours averaged down a pyramid, then pulled back up into every empty texel."""
    if min(c.shape[:2]) <= 1:
        return c
    hh, ww = c.shape[0] // 2, c.shape[1] // 2
    cs = (c[:hh * 2, :ww * 2] * k[:hh * 2, :ww * 2, None]).reshape(hh, 2, ww, 2, 3).sum((1, 3))
    ks = k[:hh * 2, :ww * 2].reshape(hh, 2, ww, 2).sum((1, 3))
    small = np.where(ks[..., None] > 0, cs / np.maximum(ks, 1e-9)[..., None], 0.0)
    small = fill(small, (ks > 0).astype(np.float32))
    up = np.repeat(np.repeat(small, 2, 0), 2, 1)
    up = np.pad(up, ((0, c.shape[0] - up.shape[0]), (0, c.shape[1] - up.shape[1]), (0, 0)), mode="edge")
    return np.where(k[..., None] > 0, c, up)


rgb = fill(px[..., :3].copy(), mask.astype(np.float32))
new = bpy.data.images.new(img.name + "_hair", w, h)
out_px = np.concatenate([rgb, np.ones((h, w, 1), np.float32)], 2)
new.pixels.foreach_set(out_px.ravel())
new.pack()
tex.image = new
for o in bpy.data.objects:
    o.select_set(o.type in ("ARMATURE", "MESH"))
bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", export_animations=False, use_selection=True)
print("saved", out)
