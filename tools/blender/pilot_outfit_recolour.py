"""A worn outfit (pilot_fit_outfit.py) repainted as a new basic outfit: each piece's texture is desaturated (its folds,
seams and shading kept) and tinted one flat colour, e.g. the pack's peasant clothes as 1998 army fatigues.

    blender -b -P tools/blender/pilot_outfit_recolour.py -- <worn.glb> <out.glb> <piece=RRGGBB> [<piece=RRGGBB> ...]
  (piece: a word in the mesh's name, e.g. Body=4b5320 Arms=4b5320 Legs=3f4a1e Feet=1a1a1a; the head is never touched)
"""
import sys
import bpy
import numpy as np

args = sys.argv[sys.argv.index("--") + 1:]
src, out = args[:2]
tints = {k: tuple(int(v[i:i + 2], 16) / 255 for i in (0, 2, 4)) for k, v in (a.split("=") for a in args[2:])}
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=src)
done = {}
for o in [o for o in bpy.context.scene.objects if o.type == "MESH"]:
    key = next((k for k in tints if k.lower() in o.name.lower()), None)
    if key is None:
        continue
    for i, m in enumerate(o.data.materials):
        img = next((n.image for n in m.node_tree.nodes if n.type == "TEX_IMAGE"), None) if m and m.use_nodes else None
        if img is None:
            continue
        tag = (img.name, key)
        if tag not in done:
            px = np.empty(img.size[0] * img.size[1] * 4, np.float32)
            img.pixels.foreach_get(px)
            px = px.reshape(-1, 4)
            lum = px[:, :3] @ np.array([0.3, 0.59, 0.11], np.float32)
            lum = lum / max(float(np.percentile(lum, 90)), 1e-3)
            new = bpy.data.images.new("%s_%s" % (img.name, key), img.size[0], img.size[1], alpha=True)
            q = px.copy()
            q[:, :3] = np.clip(lum[:, None] * np.array(tints[key], np.float32) * 1.15, 0, 1)
            new.pixels.foreach_set(q.ravel())
            new.pack()
            nm = m.copy()
            for n in nm.node_tree.nodes:
                if n.type == "TEX_IMAGE" and n.image == img:
                    n.image = new
            done[tag] = nm
        o.data.materials[i] = done[tag]
    print("TINTED", o.name, key)
bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", export_animations=False)
print("saved", out)
