"""Kagari's models with the texture taken off: the plain base for making the other characters (2026-10-27, the
Developer: "we need a non textured version for creating all the other characters"). Every material becomes one flat
light grey (no images); the mesh, its UVs, and (for the rigged one) the skeleton and skin weights stay exactly as they
are, so a retexture (Meshy's, or painted) fits straight back on and the Quaternius animations still play.

    blender -b -P tools/blender/kagari_untextured.py -- <in.glb> <out.glb>
      kagari_rigged.glb   -> kagari_rigged_untextured.glb    (30k tris, on the Quaternius skeleton: the game base)
      kagari_crimson.glb  -> kagari_crimson_untextured.glb   (595k tris, static: the full-detail sculpt, for retextures)
"""
import sys
import bpy

src, out = sys.argv[sys.argv.index("--") + 1:][:2]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=src)
grey = bpy.data.materials.new("base_grey")
grey.use_nodes = True
bs = grey.node_tree.nodes["Principled BSDF"]
bs.inputs["Base Color"].default_value = (0.7, 0.7, 0.7, 1.0)
bs.inputs["Roughness"].default_value = 0.8
for o in bpy.context.scene.objects:
    if o.type == "MESH":
        o.data.materials.clear()
        o.data.materials.append(grey)
for img in list(bpy.data.images):
    bpy.data.images.remove(img)
bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", export_animations=False)
print("saved", out)
