"""A VRoid Studio hairstyle on a pilot with the bald base head (2026-10-28, the Developer: "try doing the hair in Vroid
and placing it onto a bald head done via Meshy"). VRoid exports its hair as its own mesh ("Hair") next to "Face".

The fit: VRoid's Face (chin to crown, its width and centre) is matched to the pilot's bald head (the head mesh above
its chin), one uniform scale; the Hair gets the same transform and is bound wholly to the pilot's Head bone. VRoid's
MToon materials are swapped for plain ones with their base-colour textures (glTF keeps those).

    blender -b -P tools/blender/pilot_vroid_hair.py -- <pilot.glb (bald head)> <vroid.vrm> <out.glb>
"""
import sys
import addon_utils
import bpy
import numpy as np
from mathutils import Matrix, Vector

S = 0.944 / 0.593

args = sys.argv[sys.argv.index("--") + 1:]
pilot_path, vrm_path, out = args[:3]
bpy.ops.wm.read_factory_settings(use_empty=True)
addon_utils.enable("bl_ext.user_default.vrm", default_set=True)

before = set(bpy.data.objects)
bpy.ops.import_scene.gltf(filepath=pilot_path)
pilot = [o for o in bpy.data.objects if o not in before]
arm = next(o for o in pilot if o.type == "ARMATURE")
head = next(o for o in pilot if o.type == "MESH" and "head" in o.name.lower())

before = set(bpy.data.objects)
bpy.ops.import_scene.vrm(filepath=vrm_path)
vroid = [o for o in bpy.data.objects if o not in before]
face = next(o for o in vroid if o.type == "MESH" and o.name.startswith("Face"))
hair = next(o for o in vroid if o.type == "MESH" and o.name.startswith("Hair"))


def box(o, zmin=-1e9):
    ps = [o.matrix_world @ v.co for v in o.data.vertices]
    ps = [p for p in ps if p.z >= zmin]
    return (Vector((min(p.x for p in ps), min(p.y for p in ps), min(p.z for p in ps))),
            Vector((max(p.x for p in ps), max(p.y for p in ps), max(p.z for p in ps))))


# the bald head: the part above its chin (the lowest skin on the face front)
hp = [head.matrix_world @ v.co for v in head.data.vertices]
front = min(p.y for p in hp)
chin = min(p.z for p in hp if abs(p.x) < 0.02 * S and p.y < front + 0.035 * S)
blo, bhi = box(head, chin)
flo, fhi = box(face)
k = (bhi.z - blo.z) / (fhi.z - flo.z)
# (lined up by the FACE FRONT, the nose tip, not the box centre: the two skulls differ in depth, and centring them
# left the fringe floating behind a bare forehead)
fc = Vector(((flo.x + fhi.x) / 2, flo.y, flo.z))
bc = Vector(((blo.x + bhi.x) / 2, blo.y, blo.z))
T = Matrix.Translation(bc) @ Matrix.Scale(k, 4) @ Matrix.Translation(-fc)
print("FIT bald head chin %.3f top %.3f; VRoid face %.3f..%.3f: scale %.3f" % (blo.z, bhi.z, flo.z, fhi.z, k))

# the hair, baked, moved, on the Head bone
dg = bpy.context.evaluated_depsgraph_get()
me = bpy.data.meshes.new_from_object(hair.evaluated_get(dg), preserve_all_data_layers=False, depsgraph=dg)
me.transform(T @ hair.matrix_world)
h2 = bpy.data.objects.new("hair_mesh", me)
bpy.context.scene.collection.objects.link(h2)
for m in me.materials:
    if m is None or not m.use_nodes:
        continue
    img = next((n.image for n in m.node_tree.nodes if n.type == "TEX_IMAGE" and n.image is not None), None)
    m.node_tree.nodes.clear()
    o = m.node_tree.nodes.new("ShaderNodeOutputMaterial")
    b = m.node_tree.nodes.new("ShaderNodeBsdfPrincipled")
    b.inputs["Roughness"].default_value = 0.7
    m.node_tree.links.new(b.outputs[0], o.inputs[0])
    if img is not None:
        t = m.node_tree.nodes.new("ShaderNodeTexImage")
        t.image = img
        m.node_tree.links.new(t.outputs["Color"], b.inputs["Base Color"])
        m.node_tree.links.new(t.outputs["Alpha"], b.inputs["Alpha"])
        m.blend_method = "CLIP" if hasattr(m, "blend_method") else None
g = h2.vertex_groups.new(name="Head")
g.add(list(range(len(me.vertices))), 1.0, "REPLACE")
h2.parent = arm
md = h2.modifiers.new("Armature", "ARMATURE")
md.object = arm
for o in vroid:
    bpy.data.objects.remove(o, do_unlink=True)
print("HAIR tris", sum(len(p.vertices) - 2 for p in me.polygons))
for o in bpy.data.objects:
    o.select_set(o.type in ("ARMATURE", "MESH"))
bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", export_animations=False, use_selection=True)
print("saved", out)
