"""KAGARI ON THE FEMALE BASE BODY, a look test (2026-10-26, the Developer: "can you try to render her as per kagari here,
see how it looks", with Kagari's character sheet: a crimson bob, amber eyes, a black sleeveless turtleneck, navy jeans,
a black belt, black combat boots). From tools/blender/design/ubc_female.blend (all her sliders and paint), saved apart as
tools/blender/design/ubc_kagari_test.blend so the base body stays clean.

Quick clothes for a look test: each garment is the body's own surface (a copy of the faces in its region, keeping the
skin weights and shape keys so it moves with every animation), pushed out a few mm and coloured flat; the boots pushed
out more. The hair is the pack's Hair_Long (a bob) tinted crimson; the eyes' iris shifted to amber. Arms brought down
from the T-pose for the shots (pose only).

  blender -b tools/blender/design/ubc_female.blend --python tools/blender/ubc_kagari_test.py
      -> tools/blender/design/ubc_kagari_test.blend, docs/media/quaternius/kagari_test_{front,threeq,side,face}.png
"""
import math, os
import bpy
import bmesh
from mathutils import Matrix, Vector

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
OUT = os.path.join(ROOT, "tools", "blender", "design", "ubc_kagari_test.blend")
SHOTS = os.path.join(ROOT, "docs", "media", "quaternius")
TEX = os.path.join(ROOT, "tools", "blender", "design", "tex")

# garment: (colour, push out m, roughness, face test on the world-space face centre at the T-pose)
GARMENTS = {
    "Top": ((0.018, 0.018, 0.022), 0.0035, 0.75, lambda c: 1.0 <= c.z <= 1.535 and abs(c.x) < 0.175),
    "Belt": ((0.01, 0.01, 0.012), 0.0065, 0.45, lambda c: 0.955 <= c.z < 1.0 and abs(c.x) < 0.2),
    "Jeans": ((0.045, 0.06, 0.13), 0.0045, 0.9, lambda c: 0.13 <= c.z < 0.955 and abs(c.x) < 0.2),
    "Boots": ((0.012, 0.012, 0.014), 0.014, 0.35, lambda c: c.z < 0.15),
}
HAIR_RGB = (0.32, 0.015, 0.04)    # crimson
ARM_DOWN = 68.0                   # degrees the upper arms come down from the T-pose


def flat_mat(name, rgb, rough):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    bs = m.node_tree.nodes["Principled BSDF"]
    bs.inputs["Base Color"].default_value = (*rgb, 1.0)
    bs.inputs["Roughness"].default_value = rough
    return m


def garments():
    body = bpy.data.objects["Superhero_Female"]
    mw = body.matrix_world
    for name, (rgb, push, rough, test) in GARMENTS.items():
        g = body.copy()
        g.data = body.data.copy()
        g.name = name
        bpy.context.scene.collection.objects.link(g)
        bm = bmesh.new()
        bm.from_mesh(g.data)
        kill = [f for f in bm.faces if not test(mw @ f.calc_center_median())]
        bmesh.ops.delete(bm, geom=kill, context="FACES")
        bm.to_mesh(g.data)
        bm.free()
        g.data.materials.clear()
        g.data.materials.append(flat_mat("M_" + name, rgb, rough))
        d = g.modifiers.new("Push", "DISPLACE")
        d.strength = push
        d.mid_level = 0.0
        # (before the armature: pushed along the rest-pose normals, then skinned like the body)
        while g.modifiers.find("Push") > 0:
            bpy.ops.object.modifier_move_up({"object": g}, modifier="Push") if False else g.modifiers.move(g.modifiers.find("Push"), 0)
        print("garment", name, len(g.data.polygons), "faces")


def hair_and_eyes():
    for m in ("MI_Hair_2.001",):  # (the head hair only: the brows stay near-black)
        mat = bpy.data.materials[m]
        nt = mat.node_tree
        tex = next(n for n in nt.nodes if n.type == "TEX_IMAGE" and n.image and "hair" in n.image.name.lower())
        mix = nt.nodes.new("ShaderNodeMix")
        mix.data_type = "RGBA"
        mix.blend_type = "MULTIPLY"
        mix.inputs["Factor"].default_value = 1.0
        mix.inputs[7].default_value = (*[c * 9.0 for c in HAIR_RGB], 1.0)  # (the dark hair texture lifted to crimson)
        nt.links.new(tex.outputs["Color"], mix.inputs[6])
        nt.links.new(mix.outputs[2], nt.nodes["Principled BSDF"].inputs["Base Color"])
    eyes = bpy.data.materials["MI_Eyes"].node_tree
    tex = next(n for n in eyes.nodes if n.type == "TEX_IMAGE" and n.image and "Eye_Brown" in n.image.name)
    hs = eyes.nodes.new("ShaderNodeHueSaturation")
    hs.inputs["Hue"].default_value = 0.535  # (brown -> amber)
    hs.inputs["Saturation"].default_value = 1.35
    hs.inputs["Value"].default_value = 1.35
    eyes.links.new(tex.outputs["Color"], hs.inputs["Color"])
    eyes.links.new(hs.outputs["Color"], eyes.nodes["Principled BSDF"].inputs["Base Color"])


def arms_down():
    arm = next(o for o in bpy.data.objects if o.type == "ARMATURE")
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="POSE")
    for bone, sgn in (("upperarm_l", 1.0), ("upperarm_r", -1.0)):
        pb = arm.pose.bones[bone]
        head = arm.matrix_world @ pb.head
        r = Matrix.Translation(head) @ Matrix.Rotation(math.radians(ARM_DOWN) * sgn, 4, "Y") @ Matrix.Translation(-head)
        pb.matrix = arm.matrix_world.inverted() @ r @ arm.matrix_world @ pb.matrix
        bpy.context.view_layer.update()
    bpy.ops.object.mode_set(mode="OBJECT")


def shots():
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_EEVEE_NEXT" if "BLENDER_EEVEE_NEXT" in [e.identifier for e in bpy.types.RenderSettings.bl_rna.properties["engine"].enum_items] else "BLENDER_EEVEE"
    w = sc.world or bpy.data.worlds.new("w")
    w.use_nodes = True
    w.node_tree.nodes["Background"].inputs[0].default_value = (0.27, 0.27, 0.28, 1)
    sc.world = w
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
    sun.data.energy = 3.2
    sun.rotation_euler = (math.radians(55), 0, math.radians(25))
    sc.collection.objects.link(sun)
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    cam.data.type = "ORTHO"
    sc.collection.objects.link(cam)
    sc.camera = cam
    for name, ang, scale, z, res in (("front", 0, 2.0, 0.9, (700, 1200)), ("threeq", 30, 2.0, 0.9, (700, 1200)),
                                     ("side", 90, 2.0, 0.9, (700, 1200)), ("face", 25, 0.42, 1.6, (800, 800))):
        sc.render.resolution_x, sc.render.resolution_y = res
        cam.data.ortho_scale = scale
        a = math.radians(ang)
        cam.location = Vector((math.sin(a) * 5, -math.cos(a) * 5, z))
        cam.rotation_euler = (math.radians(90), 0, a)
        sc.render.filepath = os.path.join(SHOTS, "kagari_test_%s.png" % name)
        bpy.ops.render.render(write_still=True)
    bpy.data.objects.remove(cam)
    bpy.data.objects.remove(sun)


garments()
hair_and_eyes()
arms_down()
bpy.ops.wm.save_as_mainfile(filepath=OUT)
shots()
print("saved", OUT)
