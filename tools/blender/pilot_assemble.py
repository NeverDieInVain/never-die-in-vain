"""A pilot put together from a uniform body and a head piece, both already on the shared skeleton (2026-10-27): the
head piece is split off a whole figure built from the headless body master (docs/art/pilots/PILOT_MODEL_PIPELINE.md,
"Heads and bodies"), so it already sits where every body's neck is. Nothing is fitted: the head's skin weights are
pointed at the body's armature and the two export as one. The one adjustment: the head piece's lowest point (the
bottom of its neck) is dropped onto the body's neck stump top, SINK under it (the figure it was split from may stand a
few mm taller or shorter than this body).

    blender -b -P tools/blender/pilot_assemble.py -- <body_rigged.glb> <head_piece.glb> <out.glb>
"""
import sys
import bpy
from mathutils import Matrix, Vector

SINK = 0.02  # m (rigged size): the head's neck this far down inside the stump


def imported(path):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    new = [o for o in bpy.data.objects if o not in before]
    for o in [o for o in new if o.type == "MESH" and o.parent is None]:  # (a stray leftover of the pack's import)
        bpy.data.objects.remove(o, do_unlink=True)
    new = [o for o in bpy.data.objects if o not in before]
    return next(o for o in new if o.type == "ARMATURE"), next(o for o in new if o.type == "MESH")


body_path, head_path, out = sys.argv[sys.argv.index("--") + 1:][:3]
bpy.ops.wm.read_factory_settings(use_empty=True)
arm, body = imported(body_path)
h_arm, head = imported(head_path)
top = max((body.matrix_world @ v.co).z for v in body.data.vertices)
low = min((head.matrix_world @ v.co).z for v in head.data.vertices)
head.data.transform(head.matrix_world.inverted() @ Matrix.Translation(Vector((0, 0, top - SINK - low))) @ head.matrix_world)
print("HEAD moved %.3f" % (top - SINK - low))
for md in head.modifiers:
    if md.type == "ARMATURE":
        md.object = arm
mw = head.matrix_world.copy()
head.parent = arm
head.matrix_world = mw
bpy.data.objects.remove(h_arm, do_unlink=True)
for o in bpy.data.objects:
    o.select_set(o in (arm, body, head))
bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", export_animations=False, use_selection=True)
print("saved", out)
