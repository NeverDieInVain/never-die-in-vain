"""A pilot's hair recoloured in its head texture (2026-10-27, the Developer: "change the hair to black"): the head
mesh's texels in the hair's own colour range (the crown's colour; crimson: red over green and blue) get the new colour,
their brightness kept so the shading and highlights stay. The body and the face are not touched.

    blender -b -P tools/blender/pilot_recolour_hair.py -- <pilot.glb> <out.glb> <RRGGBB>
"""
import sys
import colorsys
import bpy
import numpy as np

src, out, hexc = sys.argv[sys.argv.index("--") + 1:][:3]
tint = np.array([int(hexc[i:i + 2], 16) / 255 for i in (0, 2, 4)], np.float32)
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=src)
head = next(o for o in bpy.context.scene.objects if o.type == "MESH" and "head" in o.name.lower())
img = next(n.image for n in head.data.materials[0].node_tree.nodes if n.type == "TEX_IMAGE")
px = np.empty(img.size[0] * img.size[1] * 4, np.float32)
img.pixels.foreach_get(px)
px = px.reshape(-1, 4)
r, g, b = px[:, 0], px[:, 1], px[:, 2]
hair = (r > 0.18) & (g < 0.45 * r) & (b < 0.55 * r)  # (crimson; blush and lips are pinker: their green is higher)
v = px[:, :3].max(axis=1)
v = v / max(float(np.percentile(v[hair], 95)), 1e-3)
# dark colours keep a visible sheen: the brightness lifts the tint a little toward white at the highlights
col = np.clip(v[:, None] * np.maximum(tint, 0.07) * 1.6 + np.clip(v[:, None] - 0.85, 0, 1) * 0.6, 0, 1)
px[hair, :3] = col[hair]
new = bpy.data.images.new(img.name + "_hair", img.size[0], img.size[1], alpha=True)
new.pixels.foreach_set(px.ravel())
new.pack()
for n in head.data.materials[0].node_tree.nodes:
    if n.type == "TEX_IMAGE" and n.image == img:
        n.image = new
print("HAIR texels", int(hair.sum()))
bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", export_animations=False)
print("saved", out)
