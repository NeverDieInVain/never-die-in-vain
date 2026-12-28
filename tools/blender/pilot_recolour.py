"""A whole-figure pilot's hair and eyes recoloured in its colour texture (set 4, 2026-11-01, the Developer: "quick test,
change the eye color to blue and the hair color to blonde"). Texels picked by colour range (HSV): the hair is the darker,
saturated warm brown (lit skin is brighter, the black top and jeans unsaturated); the irises are the bright, strongly
saturated amber. Hair: the new colour scaled by each texel's brightness (shading and highlights kept). Eyes: hue turned
to the new colour's, saturation and brightness kept.

    blender -b -P tools/blender/pilot_recolour.py -- <pilot.glb> <out.glb> --hair=RRGGBB --eyes=RRGGBB
"""
import sys
import bpy
import numpy as np

a = sys.argv[sys.argv.index("--") + 1:]
src, out = a[0], a[1]
opt = {k[2:]: v for k, v in (x.split("=") for x in a[2:])}
hexf = lambda h: np.array([int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)], np.float32)
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=src)


def hsv(rgb):
    mx, mn = rgb.max(1), rgb.min(1)
    d = mx - mn + 1e-9
    r, g, b = rgb[:, 0], rgb[:, 1], rgb[:, 2]
    h = np.where(mx == r, ((g - b) / d) % 6, np.where(mx == g, (b - r) / d + 2, (r - g) / d + 4)) * 60
    return h, np.where(mx > 0, (mx - mn) / (mx + 1e-9), 0), mx


def from_hsv(h, s, v):
    c = v * s
    x = c * (1 - np.abs((h / 60) % 2 - 1))
    m = v - c
    z = np.zeros_like(h)
    k = (h // 60).astype(int) % 6
    r = np.choose(k, [c, x, z, z, x, c])
    g = np.choose(k, [x, c, c, x, z, z])
    b = np.choose(k, [z, z, x, c, c, x])
    return np.stack([r + m, g + m, b + m], 1)


done = set()
for o in [o for o in bpy.data.objects if o.type == "MESH"]:
    for mat in o.data.materials:
        for n in mat.node_tree.nodes:
            if n.type != "TEX_IMAGE" or not any(l.to_socket.name == "Base Color" for l in n.outputs[0].links):
                continue
            img = n.image
            if img.name in done:
                continue
            done.add(img.name)
            px = np.empty(img.size[0] * img.size[1] * 4, np.float32)
            img.pixels.foreach_get(px)
            px = px.reshape(-1, 4)
            h, s, v = hsv(px[:, :3])
            if "hair" in opt:
                hair = (h > 5) & (h < 40) & (s > 0.35) & (v > 0.08) & (v < 0.55)
                # the darkest strand lines (hue and saturation unreliable): any dark, not-blue texel among hair texels
                # (a 9 x 9 neighbourhood more than 40 % hair) joins it; the black top's texels sit among black, not hair
                W, H = img.size
                m = hair.reshape(H, W).astype(np.float32)
                c = np.pad(m, 4).cumsum(0).cumsum(1)
                c = np.pad(c, ((1, 0), (1, 0)))
                frac = (c[9:, 9:] - c[:-9, 9:] - c[9:, :-9] + c[:-9, :-9]).ravel() / 81.0
                hair |= (frac > 0.4) & (v < 0.6) & ~((h > 180) & (h < 260) & (s > 0.15))
                vn = v / max(float(np.percentile(v[hair], 95)), 1e-3)
                t = hexf(opt["hair"])
                px[hair, :3] = np.clip(vn[hair, None] * t * 0.95 + np.clip(vn[hair, None] - 0.9, 0, 1) * 0.5, 0, 1)
                print("HAIR texels", int(hair.sum()))
            if "eyes" in opt:
                eye = (h > 15) & (h < 50) & (s > 0.6) & (v > 0.45)
                th, ts, _ = hsv(hexf(opt["eyes"])[None])
                px[eye, :3] = from_hsv(np.full(eye.sum(), th[0]), np.maximum(s[eye], ts[0] * 0.8), v[eye])
                print("EYE texels", int(eye.sum()))
            new = bpy.data.images.new(img.name + "_recol", img.size[0], img.size[1])
            new.pixels.foreach_set(px.ravel())
            new.pack()
            n.image = new
for o in bpy.data.objects:
    o.select_set(o.type in ("ARMATURE", "MESH"))
bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", export_animations=False, use_selection=True)
print("saved", out)
