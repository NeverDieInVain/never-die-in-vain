"""A whole VRoid Studio character as a pilot (2026-10-28, the Developer: "just put the whole character"): its .vrm made
into one mesh at our 1.10 m frame (the input kagari_meshy_rig.py expects) plus a joints.json read from VRoid's own
skeleton (J_Bip_* bones mapped onto the Quaternius names), so the rig fits HER proportions, not Kagari's.

    blender -b -P tools/blender/vroid_to_pilot.py -- <in.vrm> <out.glb> <out_joints.json>
then
    blender -b -P tools/blender/kagari_meshy_rig.py -- <out.glb> <rigged.glb> --tris=600000 ... (joints.json as 4th arg)
"""
import json
import sys
import addon_utils
import bpy
import numpy as np
from mathutils import Matrix, Vector

HEIGHT = 1.10
# Quaternius name: (VRoid bone for the head, VRoid bone for the tail)
MAP = {
    "pelvis": ("J_Bip_C_Hips", "J_Bip_C_Spine"),
    "spine_01": ("J_Bip_C_Spine", "J_Bip_C_Chest"),
    "spine_02": ("J_Bip_C_Chest", "J_Bip_C_UpperChest"),
    "spine_03": ("J_Bip_C_UpperChest", "J_Bip_C_Neck"),
    "neck_01": ("J_Bip_C_Neck", "J_Bip_C_Head"),
    "Head": ("J_Bip_C_Head", None),
    "clavicle_l": ("J_Bip_L_Shoulder", "J_Bip_L_UpperArm"),
    "upperarm_l": ("J_Bip_L_UpperArm", "J_Bip_L_LowerArm"),
    "lowerarm_l": ("J_Bip_L_LowerArm", "J_Bip_L_Hand"),
    "hand_l": ("J_Bip_L_Hand", "J_Bip_L_Middle1"),
    "thigh_l": ("J_Bip_L_UpperLeg", "J_Bip_L_LowerLeg"),
    "calf_l": ("J_Bip_L_LowerLeg", "J_Bip_L_Foot"),
    "foot_l": ("J_Bip_L_Foot", "J_Bip_L_ToeBase"),
    "ball_l": ("J_Bip_L_ToeBase", None),
}

src, out, jout = sys.argv[sys.argv.index("--") + 1:][:3]
bpy.ops.wm.read_factory_settings(use_empty=True)
addon_utils.enable("bl_ext.user_default.vrm", default_set=True)
bpy.ops.import_scene.vrm(filepath=src)
arm = next(o for o in bpy.context.scene.objects if o.type == "ARMATURE")
meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]

# one mesh at rest, KEEPING VRoid's own skin weights (Blender's automatic weights fail on VRoid's overlapping meshes:
# the figure stayed in a T-pose, 2026-10-28), each vertex group renamed to the Quaternius bone it maps to (a VRoid
# bone not in MAP, e.g. hair, skirt, fingers, goes to its nearest mapped ancestor)
inv = {}
for q, (h, _t) in MAP.items():
    inv[h] = q
    if q.endswith("_l"):
        inv[h.replace("_L_", "_R_")] = q[:-2] + "_r"
def target(name):
    b = arm.data.bones.get(name)
    while b is not None and b.name not in inv:
        b = b.parent
    return inv.get(b.name) if b is not None else None
baked = []
for o in meshes:
    me = o.data.copy()
    if me.shape_keys:
        n0 = bpy.data.objects.new("tmp", me)
        bpy.context.scene.collection.objects.link(n0)
        n0.shape_key_clear()
        bpy.data.objects.remove(n0, do_unlink=True)
    me.transform(o.matrix_world)
    n = bpy.data.objects.new(o.name + "_b", me)
    bpy.context.scene.collection.objects.link(n)
    names = [g.name for g in o.vertex_groups]
    groups = {}
    for v in me.vertices:
        acc = {}
        for e in v.groups:
            t = target(names[e.group]) if e.group < len(names) else None
            if t:
                acc[t] = acc.get(t, 0.0) + e.weight
        for t, w in acc.items():
            groups.setdefault(t, []).append((v.index, w))
    for t, vw in groups.items():
        g = n.vertex_groups.new(name=t)
        for i, w in vw:
            g.add([i], w, "REPLACE")
    baked.append(n)
# each material's transparency by its VRoid name (every one came through alpha-BLENDED, skin and clothes too, which
# drew her blurry and jagged in Godot, 2026-10-28): only the eye highlights blend; the hair, lashes, brows, eyeline,
# mouth and iris are cut-outs (glTF MASK: the alpha through a Round node); the rest is solid. Godot then turns these
# into toon shading and hair pre-pass blending (tools/vroid_post_import.gd).
# (any other texture with holes in it is a cut-out too: the ponytail girl's frayed shorts hem drew as black squares
# when solid)
def alpha_mode(name, img):
    if "EyeHighlight" in name:
        return "BLEND"
    if any(k in name for k in ("HAIR", "Eyelash", "FaceBrow", "Eyeline", "FaceMouth", "EyeIris")):
        return "MASK"
    if img is not None and img.channels == 4:
        px = np.empty(img.size[0] * img.size[1] * 4, np.float32)
        img.pixels.foreach_get(px)
        if px[3::4].min() < 0.5:
            return "MASK"
    return "OPAQUE"
for m in {m for o in baked for m in o.data.materials if m is not None and m.use_nodes}:
    img = next((n.image for n in m.node_tree.nodes if n.type == "TEX_IMAGE" and n.image is not None), None)
    m.node_tree.nodes.clear()
    o_ = m.node_tree.nodes.new("ShaderNodeOutputMaterial")
    b = m.node_tree.nodes.new("ShaderNodeBsdfPrincipled")
    b.inputs["Roughness"].default_value = 0.75
    m.node_tree.links.new(b.outputs[0], o_.inputs[0])
    if img is not None:
        t = m.node_tree.nodes.new("ShaderNodeTexImage")
        t.image = img
        m.node_tree.links.new(t.outputs["Color"], b.inputs["Base Color"])
        mode = alpha_mode(m.name, img)
        if mode == "BLEND":
            m.node_tree.links.new(t.outputs["Alpha"], b.inputs["Alpha"])
        elif mode == "MASK":
            r = m.node_tree.nodes.new("ShaderNodeMath")
            r.operation = "ROUND"
            m.node_tree.links.new(t.outputs["Alpha"], r.inputs[0])
            m.node_tree.links.new(r.outputs[0], b.inputs["Alpha"])

# the joints, from VRoid's skeleton
bones = arm.data.bones
pos = lambda name: arm.matrix_world @ bones[name].head_local
pts = [p for o in baked for p in (v.co for v in o.data.vertices)]
lo = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
hi = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
k = HEIGHT / (hi.z - lo.z)
T = Matrix.Scale(k, 4) @ Matrix.Translation(Vector((-(lo.x + hi.x) / 2, -(lo.y + hi.y) / 2, -lo.z)))
joints = {}
for q, (h, t) in MAP.items():
    if h not in bones:
        continue
    H = T @ pos(h)
    if t and t in bones:
        Tl = T @ pos(t)
    else:  # (no child: a short stub straight on: up for the head, forward for the toe)
        Tl = H + (Vector((0, 0, 0.09)) if q == "Head" else Vector((0, -0.04, 0)))
    joints[q] = [list(H), list(Tl)]
json.dump(joints, open(jout, "w"), indent=1)
print("JOINTS", len(joints), "scale %.3f" % k)

# the VRM import leaves the meshes facing +Y while VRoid's bones face -Y (the figure stood backwards in its own rig,
# 2026-10-28): if the face sits behind the Head bone, the meshes turn 180 degrees about the vertical (which also puts
# her left arm on +X, where the _l bones are)
fb = next((o for o in baked if o.name.startswith("Face")), baked[0])
fy = sum(v.co.y for v in fb.data.vertices) / len(fb.data.vertices)
if fy > pos("J_Bip_C_Head").y:
    R = Matrix.Rotation(3.14159265, 4, "Z")
    piv = Vector((pos("J_Bip_C_Head").x, pos("J_Bip_C_Head").y, 0))
    for o in baked:
        o.data.transform(Matrix.Translation(piv) @ R @ Matrix.Translation(-piv))
    print("TURNED the meshes 180 to face the bones' front")
for o in baked:
    o.data.transform(T)
for o in list(bpy.context.scene.objects):
    if o not in baked:
        bpy.data.objects.remove(o, do_unlink=True)
for o in baked:
    o.select_set(True)
bpy.context.view_layer.objects.active = baked[0]
bpy.ops.object.join()
if out.lower().endswith(".blend"):  # (a .blend keeps the vertex groups: glTF drops weights without an armature)
    bpy.ops.wm.save_as_mainfile(filepath=out)
else:
    bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", export_animations=False)
print("TRIS", sum(len(p.vertices) - 2 for p in bpy.context.view_layer.objects.active.data.polygons))
print("saved", out)
