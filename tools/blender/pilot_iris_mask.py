"""The irises of a set 4 pilot's body as a mask over its texture (2026-11-02, the Developer: eye colour choice on the
Meshy pilots). The amber Meshy paints the irises turns up elsewhere too, so the mask is found by place first: the body's
faces in front of the head at eye height (from the head's own size: chin to crown), their triangles drawn into the
texture's UV space; then by colour inside them: neither the skin's peach, nor the eye whites, nor the near-black lashes
and lines. Writes an 8-bit greyscale PNG the size of the texture; shaders/set4_skin.gdshader tints through it.

    blender -b -P tools/blender/pilot_iris_mask.py -- <rigged body .glb> <out mask .png> [debug .png]
"""
import sys
import numpy as np
import bpy

EYE_LO, EYE_HI = 0.30, 0.68   # eye height, as a fraction of the head from its lowest vertex to its crown
FRONT = 0.25                  # in front of the head's centre by this fraction of its depth
HALF_W = 0.85                 # within this fraction of the head's half-width of the middle (both eyes, no ears)

a = sys.argv[sys.argv.index("--") + 1:]
src, out = a[0], a[1]
dbg = a[2] if len(a) > 2 else None
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=src)
arm = next(o for o in bpy.data.objects if o.type == "ARMATURE")
hb = next(b.name for b in arm.data.bones if b.name.lower() == "head")
body = next(o for o in bpy.data.objects if o.type == "MESH" and hb in o.vertex_groups and "hair" not in o.name)
mw = body.matrix_world
g = body.vertex_groups[hb].index
vs = body.data.vertices
P = np.array([tuple(mw @ v.co) for v in vs])
on = np.array([any(e.group == g and e.weight > 0.99 for e in v.groups) for v in vs])
hp = P[on]
lo, hi = hp[:, 2].min(), hp[:, 2].max()
cx, cy = hp[:, 0].mean(), hp[:, 1].mean()
half_w = (hp[:, 0].max() - hp[:, 0].min()) / 2
depth = hp[:, 1].max() - hp[:, 1].min()
z0, z1 = lo + EYE_LO * (hi - lo), lo + EYE_HI * (hi - lo)

mat = body.data.materials[0]
img = next(n.image for n in mat.node_tree.nodes if n.type == "TEX_IMAGE" and n.image
           and any(l.to_socket.name == "Base Color" for l in n.outputs[0].links))
W, H = img.size
px = np.empty(W * H * 4, np.float32)
img.pixels.foreach_get(px)
tex = px.reshape(H, W, 4)[::-1, :, :3]  # (Blender's rows run bottom up: flipped to the PNG's)

region = np.zeros((H, W), bool)
uv = body.data.uv_layers.active.data
nf = 0
for p in body.data.polygons:
    c = P[list(p.vertices)].mean(0)
    if not (z0 < c[2] < z1 and c[1] < cy - FRONT * depth and abs(c[0] - cx) < HALF_W * half_w):
        continue
    nf += 1
    t = np.array([tuple(uv[li].uv) for li in p.loop_indices])
    t[:, 0] *= W
    t[:, 1] = (1.0 - t[:, 1]) * H
    for k in range(1, len(t) - 1):  # (a fan over the polygon)
        A, B, C = t[0], t[k], t[k + 1]
        x0, x1 = int(max(0, np.floor(min(A[0], B[0], C[0])) - 1)), int(min(W - 1, np.ceil(max(A[0], B[0], C[0])) + 1))
        y0, y1 = int(max(0, np.floor(min(A[1], B[1], C[1])) - 1)), int(min(H - 1, np.ceil(max(A[1], B[1], C[1])) + 1))
        if x1 < x0 or y1 < y0:
            continue
        xs, ys = np.meshgrid(np.arange(x0, x1 + 1) + 0.5, np.arange(y0, y1 + 1) + 0.5)
        d = (B[1] - C[1]) * (A[0] - C[0]) + (C[0] - B[0]) * (A[1] - C[1])
        if abs(d) < 1e-9:
            continue
        l1 = ((B[1] - C[1]) * (xs - C[0]) + (C[0] - B[0]) * (ys - C[1])) / d
        l2 = ((C[1] - A[1]) * (xs - C[0]) + (A[0] - C[0]) * (ys - C[1])) / d
        inside = (l1 >= -0.02) & (l2 >= -0.02) & (1 - l1 - l2 >= -0.02)
        region[y0:y1 + 1, x0:x1 + 1] |= inside

s = np.clip(tex, 0, 1)  # (Blender hands an sRGB image's pixels over as stored: already sRGB)
r, gg, b = s[..., 0], s[..., 1], s[..., 2]
mx, mn = s.max(-1), s.min(-1)
sat = (mx - mn) / np.maximum(mx, 1e-4)
skin = (r > 0.5) & (r >= gg) & (gg >= b) & ((r - b) > 0.08) & ((r - b) < 0.5) & (mn > 0.26)
hue = np.degrees(np.arctan2(np.sqrt(3) * (gg - b), 2 * r - gg - b)) % 360
iris = region & ~skin & (sat > 0.45) & (mx > 0.40) & (hue > 12) & (hue < 60)  # (the amber: not the lashes' dark brown)
# grown a texel within the eye faces (the amber's soft rim, between the colour test's texels; the female hardsuit's
# irises kept an amber ring, 2026-11-02)
grow = iris.copy()
grow[1:, :] |= iris[:-1, :]
grow[:-1, :] |= iris[1:, :]
grow[:, 1:] |= iris[:, :-1]
grow[:, :-1] |= iris[:, 1:]
iris = grow & region & ~skin & (sat > 0.25) & (mx > 0.25)


def shift_or(m):
    o = m.copy()
    o[1:, :] |= m[:-1, :]
    o[:-1, :] |= m[1:, :]
    o[:, 1:] |= m[:, :-1]
    o[:, :-1] |= m[:, 1:]
    return o


def shift_and(m):
    o = m.copy()
    o[1:, :] &= m[:-1, :]
    o[:-1, :] &= m[1:, :]
    o[:, 1:] &= m[:, :-1]
    o[:, :-1] &= m[:, 1:]
    return o


# the gaps inside each iris closed (2 texels: the male casual's right iris is drawn darker and came out patchy, its
# shaded half under the colour test), never onto the skin or the eye whites
closed = shift_and(shift_and(shift_or(shift_or(iris))))
iris |= closed & region & ~skin & ~((mx > 0.85) & (sat < 0.2))
print("IRIS region faces %d, region texels %d, iris texels %d" % (nf, region.sum(), iris.sum()))

m = iris.astype(np.float32)
im = bpy.data.images.new("iris_mask", W, H, alpha=False)
im.pixels.foreach_set(np.dstack([m, m, m, np.ones_like(m)])[::-1].ravel())
im.filepath_raw = out
im.file_format = "PNG"
im.save()
if dbg:  # the eye region cropped: texture | region | mask
    ys, xs = np.where(region)
    y0, y1, x0, x1 = ys.min(), ys.max() + 1, xs.min(), xs.max() + 1
    crop = s[y0:y1, x0:x1]
    reg = np.where(region[y0:y1, x0:x1, None], crop, crop * 0.2)
    msk = np.where(iris[y0:y1, x0:x1, None], np.array([1, 0, 1.0]), crop * 0.3)
    row = np.concatenate([crop, reg, msk], 1)
    dh, dw = row.shape[:2]
    di = bpy.data.images.new("dbg", dw, dh, alpha=False)
    di.pixels.foreach_set(np.dstack([row, np.ones((dh, dw))])[::-1].astype(np.float32).ravel())
    di.filepath_raw = dbg
    di.file_format = "PNG"
    di.save()
print("saved", out)
