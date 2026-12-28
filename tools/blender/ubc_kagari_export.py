"""The Quaternius Kagari look test (tools/blender/design/ubc_kagari_test.blend) as a static GLB for the iso lineup.

Bakes her saved pose (arms down) into the meshes, drops the rig, scales her to the chibi's 1.10 m like
kagari_crimson.glb, feet on the origin, centred.

    blender -b tools/blender/design/ubc_kagari_test.blend -P tools/blender/ubc_kagari_export.py -- <out.glb>
"""
import sys
import bpy
from mathutils import Matrix, Vector

HEIGHT = 1.10

out = sys.argv[sys.argv.index("--") + 1]
dg = bpy.context.evaluated_depsgraph_get()
baked = []
for o in [o for o in bpy.context.scene.objects if o.type == "MESH" and o.visible_get()]:
    me = bpy.data.meshes.new_from_object(o.evaluated_get(dg), preserve_all_data_layers=True, depsgraph=dg)
    me.transform(o.matrix_world)
    n = bpy.data.objects.new(o.name + "_baked", me)
    bpy.context.scene.collection.objects.link(n)
    baked.append(n)
for o in list(bpy.context.scene.objects):
    if o not in baked:
        bpy.data.objects.remove(o, do_unlink=True)
pts = [v.co for o in baked for v in o.data.vertices]
lo = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
hi = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
s = HEIGHT / (hi.z - lo.z)
m = Matrix.Scale(s, 4) @ Matrix.Translation(Vector((-(lo.x + hi.x) / 2, -(lo.y + hi.y) / 2, -lo.z)))
for o in baked:
    o.data.transform(m)
print("scale", s, "tris", sum(len(p.vertices) - 2 for o in baked for p in o.data.polygons))
bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", export_morph=False)
