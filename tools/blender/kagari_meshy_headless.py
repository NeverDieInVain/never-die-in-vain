"""Kagari Meshy body without its head (the head-swap trial: the chibi's pixel head goes on instead).

Deletes every vertex above NECK_Z (the narrowest neck slice of kagari_crimson.glb, 1.10 m tall) and
exports the rest as is.

    blender -b -P tools/blender/kagari_meshy_headless.py -- <in.glb> <out.glb>
"""
import sys
import bmesh
import bpy

NECK_Z = 0.855

src, out = sys.argv[sys.argv.index("--") + 1:][:2]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=src)
for o in bpy.context.scene.objects:
    if o.type != "MESH":
        continue
    mw = o.matrix_world
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if (mw @ v.co).z > NECK_Z], context="VERTS")
    bm.to_mesh(o.data)
    bm.free()
    print("tris", sum(len(p.vertices) - 2 for p in o.data.polygons))
bpy.ops.export_scene.gltf(filepath=out, export_format="GLB")
