"""Army guys dressed from Quaternius' Ultimate Modular Men / Women parts (CC0, via poly.pizza: models-inbox/quaternius_modular_polypizza),
the Developer 2026-11-12: "dress some of them up as army guys" (for close-up crowds and soldiers). Each pack character is 4 parts
(Head, Body, Legs, Feet) on one shared 62-bone rig, so parts swap between characters of the same pack. Recoloured olive drab
(flat materials, no textures), a Quaternius Ultimate Gun Pack rifle slung on the back (the pack's gun poses are one-handed).
Run: blender -b -P tools/blender/q_army_guys.py
Out: models-inbox/quaternius_modular_polypizza/army/<name>.glb + army.blend, lineup renders in the same folder.
"""
import math
import os

import bpy
from mathutils import Matrix, Vector

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SRC = os.path.join(ROOT, "models-inbox", "quaternius_modular_polypizza")
OUT = os.path.join(SRC, "army")
GUN = os.path.join(ROOT, "assets", "quaternius", "guns", "AssaultRifle_1.fbx")
os.makedirs(OUT, exist_ok=True)

M = {"swat": "SWAT_Btfn3G5Xv4", "worker_m": "Worker_Yg2bQZO6Hj", "adv_m": "Adventurer_5EGWBMpuXq", "casual_m": "Casual_Character_kZ3DmIoGip", "farmer_m": "Farmer_7pn3R6hPvE",
     "soldier_f": "Soldier_oAArCNHjFB", "worker_f": "Worker_E8079Ahx7k"}
OD = (0.085, 0.095, 0.045)
OD_DK = (0.04, 0.045, 0.022)
OD_LT = (0.12, 0.125, 0.065)
HELM = (0.06, 0.07, 0.035)
BOOT = (0.012, 0.012, 0.012)
# name, base file (its armature), parts [(file, mesh)], recolours {material: colour}, rifle on the back
DESIGNS = [
    ("rifleman_helmet", "swat", [("swat", "Swat_Body"), ("swat", "Swat_Legs"), ("swat", "Swat_Feet"), ("worker_m", "Worker_Head")],
     {"Swat": OD, "Swat_Black": OD_DK, "Worker_Yellow": HELM}, True),
    ("rifleman_mask", "swat", [("swat", "Swat_Body"), ("swat", "Swat_Legs"), ("swat", "Swat_Feet"), ("swat", "Swat_Head")],
     {"Swat": OD, "Swat_Black": OD_DK}, True),
    ("rifleman_boonie", "swat", [("swat", "Swat_Body"), ("swat", "Swat_Legs"), ("swat", "Swat_Feet"), ("farmer_m", "Farmer_Head")],
     {"Swat": OD, "Swat_Black": OD_DK, "Beige": OD_LT, "Red": OD_DK}, True),
    ("nco_bareheaded", "swat", [("swat", "Swat_Body"), ("swat", "Swat_Legs"), ("swat", "Swat_Feet"), ("casual_m", "Casual2_Head")],
     {"Swat": OD, "Swat_Black": OD_DK}, True),
    ("soldier_f", "soldier_f", [("soldier_f", "Soldier_Body"), ("soldier_f", "Soldier_Legs"), ("soldier_f", "Soldier_Feet"), ("soldier_f", "Soldier_Head")],
     {"Swat": OD, "Grey": OD_DK, "Black": BOOT, "Soldier_Body:Black": OD_DK, "Soldier_Legs:Black": OD_DK}, True),
    ("soldier_f_helmet", "soldier_f", [("soldier_f", "Soldier_Body"), ("soldier_f", "Soldier_Legs"), ("soldier_f", "Soldier_Feet"), ("worker_f", "Worker_Head")],
     {"Swat": OD, "Grey": OD_DK, "Black": BOOT, "Soldier_Body:Black": OD_DK, "Soldier_Legs:Black": OD_DK, "Worker_Yellow": HELM}, True),
]


def imp(key):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.join(SRC, M[key] + ".glb"))
    return [o for o in bpy.data.objects if o not in before]


def colour(mat, c):
    mat.diffuse_color = (*c, 1.0)
    if mat.use_nodes and "Principled BSDF" in mat.node_tree.nodes:
        n = mat.node_tree.nodes["Principled BSDF"]
        for l in list(n.inputs["Base Color"].links) + list(n.inputs["Alpha"].links):
            mat.node_tree.links.remove(l)
        n.inputs["Base Color"].default_value = (*c, 1.0)
        n.inputs["Alpha"].default_value = 1.0  # (the gun pack's FBX materials came in see-through)


def build(name, base, parts, recol, rifle):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    objs = imp(base)
    arm = [o for o in objs if o.type == "ARMATURE"][0]
    keep = set()
    loaded = {base: objs}
    for f, mesh in parts:
        if f not in loaded:
            loaded[f] = imp(f)
        o = [x for x in loaded[f] if x.type == "MESH" and x.name.split(".")[0] == mesh][0]
        if f != base:
            pinv = o.matrix_parent_inverse.copy()
            o.parent = arm
            o.matrix_parent_inverse = pinv
            for md in o.modifiers:
                if md.type == "ARMATURE":
                    md.object = arm
        keep.add(o)
    for o in list(bpy.data.objects):
        if o is arm or o in keep or (o.parent is arm and o.type == "EMPTY"):
            continue
        if o.name == "RootNode" and arm.parent is o:
            continue
        bpy.data.objects.remove(o)
    for o in keep:
        for i, m in enumerate(o.data.materials):
            if m is None:
                continue
            k = m.name.split(".")[0]
            ok = o.name.split(".")[0] + ":" + k  # ("<part>:<material>": one part's own colour)
            if ok in recol or k in recol:
                nm = m.copy()
                colour(nm, recol.get(ok, recol.get(k)))
                o.data.materials[i] = nm
    if rifle:
        before = set(bpy.data.objects)
        bpy.ops.import_scene.fbx(filepath=GUN)
        gs = [o for o in bpy.data.objects if o not in before and o.type == "MESH"]
        for o in bpy.data.objects:
            if o not in before and o.type != "MESH":
                bpy.data.objects.remove(o)
        bpy.ops.object.select_all(action="DESELECT")
        for o in gs:
            o.select_set(True)
        bpy.context.view_layer.objects.active = gs[0]
        if len(gs) > 1:
            bpy.ops.object.join()
        g = bpy.context.view_layer.objects.active
        g.name = "Rifle"
        bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
        for m in g.data.materials:
            if m:
                colour(m, (0.02, 0.02, 0.02))
        # its long axis the barrel, the thinnest across it: lay it flat on the back, muzzle up over the right shoulder
        vs = [v.co for v in g.data.vertices]
        lo = Vector([min(v[i] for v in vs) for i in range(3)])
        hi = Vector([max(v[i] for v in vs) for i in range(3)])
        size = hi - lo
        ax = sorted(range(3), key=lambda i: -size[i])
        centre = (lo + hi) / 2
        cols = [Vector([1 if j == ax[k] else 0 for j in range(3)]) for k in range(3)]
        R = Matrix((cols[0], cols[1], cols[2])).transposed().inverted()  # the gun's (long, mid, thin) -> x, y, z
        bpy.context.view_layer.update()
        chest = arm.matrix_world @ arm.pose.bones["Chest"].head
        height = max((o.matrix_world @ v.co).z for o in keep for v in o.data.vertices)
        L = height * 0.5  # (a ~0.92 m rifle on a ~1.75 m man)
        k = L / size[ax[0]]
        tilt = math.radians(55)
        place = Matrix.Translation(chest + Vector((0.0, 0.16, -0.06))) @ Matrix.Rotation(tilt, 4, "Y") @ Matrix.Rotation(math.radians(90), 4, "X")
        g.data.transform(Matrix.Rotation(math.pi, 4, "Z") @ R.to_4x4() @ Matrix.Translation(-centre))  # (muzzle up, the stock at the hip)
        g.matrix_world = place @ Matrix.Scale(k, 4)
        g.parent = arm
        g.parent_type = "BONE"
        g.parent_bone = "Chest"
        bpy.context.view_layer.update()
        g.matrix_world = place @ Matrix.Scale(k, 4)
        keep.add(g)
    tris = 0
    for o in keep:
        o.data.calc_loop_triangles()
        tris += len(o.data.loop_triangles)
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, name + ".glb"), export_format="GLB", export_animations=True)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, name + ".blend"))
    print("ARMY %s %d tris%s" % (name, tris, " (rifle %d)" % len(g.data.loop_triangles) if rifle else ""))


for d in DESIGNS:
    build(*d)

# the pictures: each design in its own Idle pose, from the front and back three-quarter; tools/q_army_sheet.py tiles them
for d in DESIGNS:
    bpy.ops.wm.open_mainfile(filepath=os.path.join(OUT, d[0] + ".blend"))
    sc = bpy.context.scene
    arm = [o for o in bpy.data.objects if o.type == "ARMATURE"][0]
    act = bpy.data.actions["CharacterArmature|Idle"]
    arm.animation_data_create()
    arm.animation_data.action = act
    try:
        arm.animation_data.action_slot = act.slots[0]
    except Exception:
        pass
    sc.frame_set(int(act.frame_range[0]) + 10)
    sc.render.engine = "BLENDER_EEVEE"
    sc.render.resolution_x, sc.render.resolution_y = 700, 1000
    w = bpy.data.worlds.new("w")
    w.use_nodes = True
    w.node_tree.nodes["Background"].inputs[0].default_value = (0.55, 0.57, 0.6, 1)
    sc.world = w
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
    sun.data.energy = 3.5
    sun.rotation_euler = (math.radians(50), 0, math.radians(30))
    sc.collection.objects.link(sun)
    bpy.ops.mesh.primitive_plane_add(size=20)
    cd = bpy.data.cameras.new("c")
    cd.lens = 70
    cam = bpy.data.objects.new("c", cd)
    sc.collection.objects.link(cam)
    sc.camera = cam
    for vn, loc in (("front", (1.6, -4.6, 1.6)), ("back", (-1.6, 4.6, 1.6))):
        cam.location = loc
        cam.rotation_euler = (Vector((0, 0, 0.92)) - cam.location).to_track_quat("-Z", "Y").to_euler()
        sc.render.filepath = os.path.join(OUT, "_%s_%s.png" % (d[0], vn))
        bpy.ops.render.render(write_still=True)
print("ARMY DONE")
