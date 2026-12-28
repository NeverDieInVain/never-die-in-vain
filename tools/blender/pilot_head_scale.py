"""A rigged pilot's head and hair scaled up about the Head bone's joint (set 3, 2026-11-01, the Developer: "the 3d models
seem like they have tiny heads ... try scaling the head and hair up by 10% 15% and 20%"). The art is about 7 heads
tall, small-headed for the iso camera. The bones are left alone (the animations play as before): every vertex moves
out from the joint by its Head weight, so the head and hair (wholly on Head) grow by the full amount and the neck,
partly on Head, blends into the body.

    blender -b -P tools/blender/pilot_head_scale.py -- <rigged pilot .glb> <scale, e.g. 1.15> <out .glb>
"""
import sys
import bpy
from mathutils import Vector

src, k, out = sys.argv[sys.argv.index("--") + 1:][:3]
k = float(k)
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=src)
arm = next(o for o in bpy.data.objects if o.type == "ARMATURE")
hb = next(b for b in arm.data.bones if b.name.lower() == "head")
pivot = arm.matrix_world @ hb.head_local
for o in [o for o in bpy.data.objects if o.type == "MESH" and o.parent is arm]:
    g = o.vertex_groups.get(hb.name)
    if g is None:
        continue
    mw, inv = o.matrix_world, o.matrix_world.inverted()
    n = 0
    for v in o.data.vertices:
        w = next((e.weight for e in v.groups if e.group == g.index), 0.0)
        if w <= 0.0:
            continue
        p = mw @ v.co
        v.co = inv @ (pivot + (p - pivot) * (1.0 + (k - 1.0) * w))
        n += 1
    print("SCALE %s: %d vertices on %s, x%.2f about %s" % (o.name, n, hb.name, k, tuple(round(c, 3) for c in pivot)))
for o in bpy.data.objects:
    o.select_set(o.type in ("ARMATURE", "MESH"))
bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", export_animations=False, use_selection=True)
print("saved", out)
