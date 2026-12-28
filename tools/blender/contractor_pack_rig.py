"""The in-game Kagerou (Type-89, the jump unit before the F-15J one) as one rigged file for the outside contractor's pack: the game's rigid
parts (assets/tsf/k89/k89_torso.glb, k89_jump.glb) on a real armature built from the game's own joints, read from the running model by
tools/contractor_pack.gd. The game has no armature: each part is a node and code poses them, so this is that hierarchy, one bone a node.
Run: blender -b -P tools/blender/contractor_pack_rig.py
Out: deliverables/tsf_rig_contractor_pack/model/kagerou_current.blend / .glb / .fbx, data/current_rest_bones.json, model/_rest_front.png, _rest_side.png
"""
import json
import math
import os

import bpy
from mathutils import Matrix, Vector

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
PACK = os.path.join(ROOT, "deliverables", "tsf_rig_contractor_pack")
J = json.load(open(os.path.join(PACK, "data", "current_kagerou_joints.json")))
REST, STAND = J["at_build"], J["standing"]
C = Matrix(((1, 0, 0), (0, 0, -1), (0, 1, 0)))  # Godot (x, y, z) -> Blender (x, -z, y): the glTF importer's own mapping

COL = {"lt": (0.84, 0.83, 0.78), "dk": (0.12, 0.15, 0.24), "fr": (0.27, 0.28, 0.3), "groove": (0.13, 0.13, 0.15), "intake": (0.05, 0.05, 0.06),
       "slot": (0.03, 0.03, 0.04), "bay": (0.03, 0.035, 0.04), "hazard": (0.95, 0.72, 0.1), "glow": (1.0, 0.25, 0.1), "amber": (1.0, 0.62, 0.12),
       "lamp": (1.0, 0.96, 0.82), "nose": (0.09, 0.11, 0.18)}


def bone_name(k):
    if k[-1] in "lr" and k[:-1] in ("arm", "fore", "hand", "thigh", "shin", "foot", "unit", "pad", "tas", "bdoor"):
        return k[:-1] + (".L" if k[-1] == "l" else ".R")
    return k


def rest_pos(k):
    v = Vector(REST[k]["local"])
    p = REST[k]["parent"]
    return v + rest_pos(p) if p else v


def depth(k):
    return 1 + depth(REST[k]["parent"]) if REST[k]["parent"] else 0


bpy.ops.wm.read_factory_settings(use_empty=True)
for f in ("k89_torso.glb", "k89_jump.glb"):
    bpy.ops.import_scene.gltf(filepath=os.path.join(ROOT, "assets", "tsf", "k89", f))
# what the game doesn't show on the standing machine: the unused box fists, the unit's other pieces, the stowed boarding hoist
for o in list(bpy.data.objects):
    if o.type != "MESH" or o.name.split("_")[0] in ("fistl", "fistr", "engine", "bcable", "bstirrup"):
        bpy.data.objects.remove(o)
mats = {}
for k, c in COL.items():
    m = bpy.data.materials.new("mat_" + k)
    m.diffuse_color = (*c, 1.0)
    m.use_nodes = True
    n = m.node_tree.nodes.get("Principled BSDF")
    if n:
        n.inputs["Base Color"].default_value = (*c, 1.0)
        n.inputs["Roughness"].default_value = 0.7
    mats[k] = m
for o in bpy.data.objects:
    k = o.name.split("_")[1].split(".")[0]
    o.data.materials.clear()
    o.data.materials.append(mats[k])
    for a in list(o.data.color_attributes):
        o.data.color_attributes.remove(a)

arm = bpy.data.armatures.new("kagerou_current_rig")
ob = bpy.data.objects.new("kagerou_current_rig", arm)
bpy.context.collection.objects.link(ob)
bpy.context.view_layer.objects.active = ob
ob.select_set(True)
arm.display_type = "OCTAHEDRAL"
ob.show_in_front = True
bpy.ops.object.mode_set(mode="EDIT")
# the bone's tail: its main child's joint, or a stub (Godot frame)
TAIL = {"hips": "torso", "torso": "head", "armX": "foreX", "foreX": "handX", "thighX": "shinX", "shinX": "footX"}
STUB = {"head": (0, 2.0, 0), "handX": (0, -1.2, 0), "footX": (0, 0, -2.0), "unitX": (0, 0, 2.5), "padX": (0, 1.0, 0), "tasX": (0, -1.5, 0),
        "hipf": (0, -1.2, 0), "hipb": (0, -1.2, 0), "hatch": (0, 0, -1.0), "door": (0, 0, 1.0), "bdoorX": (0, 0, 1.0)}
made = {}
order = list(REST)
for k in order:
    pos = rest_pos(k)
    gen = k[:-1] + "X" if k[-1] in "lr" and bone_name(k) != k else k
    e = arm.edit_bones.new(bone_name(k))
    e.head = C @ pos
    if gen in TAIL:
        t = TAIL[gen].replace("X", k[-1])
        e.tail = C @ rest_pos(t)
    else:
        e.tail = C @ (pos + Vector(STUB[gen]))
    made[k] = e
for k in order:
    if REST[k]["parent"]:
        made[k].parent = made[REST[k]["parent"]]
root = arm.edit_bones.new("root")  # the ground point
root.head, root.tail = (0, 0, 0), (0, 1.5, 0)
made["hips"].parent = root
bpy.ops.object.mode_set(mode="OBJECT")
bpy.context.view_layer.update()

# each part's mesh on its bone (rigid, as in the game; no weights)
for o in [x for x in bpy.data.objects if x.type == "MESH"]:
    k = o.name.split("_")[0]
    if k not in REST:
        raise SystemExit("no joint for " + o.name)
    # (k89_torso.glb is assembled about the torso joint, each object's origin its own joint; the units are written about their own)
    wm = Matrix.Translation(C @ rest_pos(k if k.startswith("unit") else "torso")) @ o.matrix_world
    o.parent = ob
    o.parent_type = "BONE"
    o.parent_bone = bone_name(k)
    bpy.context.view_layer.update()
    o.matrix_world = wm
bpy.context.view_layer.update()

mins = Vector((9e9,) * 3)
maxs = -mins
tris = 0
foot = [9e9, -9e9]
for o in [x for x in bpy.data.objects if x.type == "MESH"]:
    o.data.calc_loop_triangles()
    tris += len(o.data.loop_triangles)
    for c in o.bound_box:
        w = o.matrix_world @ Vector(c)
        mins = Vector(map(min, mins, w))
        maxs = Vector(map(max, maxs, w))
        if o.name.startswith("footr"):
            foot = [min(foot[0], w.y), max(foot[1], w.y)]
print("CONTRACTOR RIG: %d bones, %d meshes, %d tris; bounds (Blender) %s .. %s; foot r y %s" % (len(arm.bones), len(bpy.data.meshes), tris, tuple(round(x, 2) for x in mins), tuple(round(x, 2) for x in maxs), foot))
OUT = os.path.join(PACK, "model")
json.dump({"tris": tris, "bounds_min": list(mins), "bounds_max": list(maxs),
           "bones": {b.name: {"parent": b.parent.name if b.parent else "", "head_blender": [round(x, 3) for x in b.head_local], "length": round(b.length, 3)} for b in arm.bones}},
          open(os.path.join(PACK, "data", "current_rest_bones.json"), "w"), indent=1)

# rest-pose pictures (workbench, orthographic)
scene = bpy.context.scene
scene.render.engine = "BLENDER_WORKBENCH"
scene.display.shading.light = "STUDIO"
scene.display.shading.color_type = "MATERIAL"
scene.display.shading.show_shadows = False
scene.render.resolution_x, scene.render.resolution_y = 1400, 1680
scene.world = bpy.data.worlds.new("w")
camd = bpy.data.cameras.new("cam")
camd.type = "ORTHO"
camd.ortho_scale = 26.0
camd.sensor_fit = "VERTICAL"
cam = bpy.data.objects.new("cam", camd)
scene.collection.objects.link(cam)
scene.camera = cam
for name, loc, rot in (("front", (0, 60, 11), (math.radians(90), 0, math.radians(180))), ("side", (-60, 0, 11), (math.radians(90), 0, math.radians(-90)))):
    cam.location, cam.rotation_euler = loc, rot
    scene.render.filepath = os.path.join(OUT, "_rest_%s.png" % name)
    bpy.ops.render.render(write_still=True)
bpy.data.objects.remove(cam)
bpy.data.cameras.remove(camd)

# the machine as it stands in the game, an action (frame 1): each node's place and turn read from the running model
bpy.context.view_layer.objects.active = ob
bpy.ops.object.mode_set(mode="POSE")
for k in sorted(order, key=depth):
    s = STAND[k]
    gx, gy = Vector(s["model_x"]), Vector(s["model_y"])
    B = Matrix((gx, gy, gx.cross(gy))).transposed()
    M = C @ B @ C.inverted()
    pb = ob.pose.bones[bone_name(k)]
    R = pb.bone.matrix_local.to_3x3()
    pb.rotation_mode = "QUATERNION"
    pb.matrix = Matrix.Translation(C @ Vector(s["model"])) @ (M @ R).to_4x4()
    bpy.context.view_layer.update()
    pb.keyframe_insert("location", frame=1)
    pb.keyframe_insert("rotation_quaternion", frame=1)
bpy.ops.object.mode_set(mode="OBJECT")
act = ob.animation_data.action
act.name = "ingame_standing"
act.use_fake_user = True
bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, "kagerou_current.glb"), export_format="GLB", export_animations=True, export_animation_mode="ACTIONS", export_skins=False, export_cameras=False, export_lights=False)
ob.animation_data.action = None
for pb in ob.pose.bones:
    pb.matrix_basis = Matrix.Identity(4)
bpy.context.view_layer.update()
bpy.ops.export_scene.fbx(filepath=os.path.join(OUT, "kagerou_current.fbx"), axis_forward="-Z", axis_up="Y", global_scale=1.0, apply_unit_scale=True, add_leaf_bones=False, bake_anim=False, use_armature_deform_only=False, object_types={"ARMATURE", "MESH"})
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, "kagerou_current.blend"))
print("CONTRACTOR RIG SAVED")
