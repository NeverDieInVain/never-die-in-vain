"""A Quaternius outfit (Modular Character Outfits, made for the Universal Base Characters' skeleton) worn by one of our
rigged pilots (tools/blender/kagari_meshy_rig.py: the same 65 bones, bent onto her proportions), the fit test of
2026-10-27 (the Developer: "download a clothing pack and see how the clothing fits onto the skeleton").

  1. The outfit's own armature is posed bone by bone into OUR rig's rest pose (each bone's armature-space matrix set to
     ours, parent first), which bends the clothes onto her proportions (limb lengths, A-pose, hips).
  2. That bent shape is baked and bound to our armature (the outfit's skin weights kept: the bone names are the same).
  3. Per the pack's readme the outfit replaces the body: only the pilot's head (and its hair) is kept.

    blender -b -P tools/blender/pilot_fit_outfit.py -- <pilot_rigged.glb> <outfit.gltf> <out.glb> [<outfit part.gltf> ...]
"""
import sys
import bmesh
import bpy

S = 0.944 / 0.593   # (kagari_meshy_rig.S)
NECK_Z = 0.855 * S  # the pilot is kept above this (kagari_meshy_rig.NECK_Z)


def imported(path):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    return [o for o in bpy.data.objects if o not in before]


args = sys.argv[sys.argv.index("--") + 1:]
pilot_path, outfit_path, out = args[:3]
bpy.ops.wm.read_factory_settings(use_empty=True)
new = imported(pilot_path)
for o in [o for o in new if o.type == "MESH" and o.parent is None]:
    bpy.data.objects.remove(o, do_unlink=True)
arm = next(o for o in bpy.data.objects if o.type == "ARMATURE")
pilot = next(o for o in bpy.data.objects if o.type == "MESH")

outfit_objs = []
for p in [outfit_path] + args[3:]:
    outfit_objs += imported(p)
o_arms = [o for o in outfit_objs if o.type == "ARMATURE"]
o_meshes = [o for o in outfit_objs if o.type == "MESH" and any(m.type == "ARMATURE" for m in o.modifiers)]
print("OUTFIT meshes", [m.name for m in o_meshes])

# 1. each outfit armature into our rest pose (armature space: both armature objects sit at the origin, unscaled)
for oa in o_arms:
    bpy.context.view_layer.objects.active = oa
    bpy.ops.object.mode_set(mode="POSE")
    order = sorted(oa.pose.bones, key=lambda b: len(b.parent_recursive))
    for pb in order:
        tb = arm.data.bones.get(pb.name)
        if tb is not None:
            pb.matrix = (arm.matrix_world.inverted() @ oa.matrix_world).inverted() @ tb.matrix_local
            bpy.context.view_layer.update()
    bpy.ops.object.mode_set(mode="OBJECT")

# 2. bake the bent clothes and bind them to our armature
dg = bpy.context.evaluated_depsgraph_get()
worn = []
for o in o_meshes:
    me = bpy.data.meshes.new_from_object(o.evaluated_get(dg), preserve_all_data_layers=True, depsgraph=dg)
    me.transform(o.matrix_world)
    n = bpy.data.objects.new(o.name + "_worn", me)
    bpy.context.scene.collection.objects.link(n)
    for g in o.vertex_groups:
        n.vertex_groups.new(name=g.name)
    n.parent = arm
    md = n.modifiers.new("Armature", "ARMATURE")
    md.object = arm
    worn.append(n)
for o in outfit_objs:
    bpy.data.objects.remove(o, do_unlink=True)

# 3. the pilot's head only
bm = bmesh.new()
bm.from_mesh(pilot.data)
bmesh.ops.delete(bm, geom=[v for v in bm.verts if (pilot.matrix_world @ v.co).z < NECK_Z], context="VERTS")
bm.to_mesh(pilot.data)
bm.free()

for o in bpy.data.objects:
    o.select_set(o in [arm, pilot] + worn)
bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", export_animations=False, use_selection=True)
print("saved", out)
