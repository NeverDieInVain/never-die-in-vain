"""Puts the softer paint on the female base body (tools/blender/design/ubc_female.blend; textures from ubc_female_tex.py):
the soft light skin, the near-black brown hair and brows, the skin's normal map softened (NORMAL_K: less sculpted
muscle and face contour). Renders docs/media/quaternius/ubc_skin_{face,body}_{before,after}.png first.

  blender -b tools/blender/design/ubc_female.blend --python tools/blender/ubc_female_skin.py
"""
import math, os
import bpy
from mathutils import Vector

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
TEX = os.path.join(ROOT, "tools", "blender", "design", "tex")
SHOTS = os.path.join(ROOT, "docs", "media", "quaternius")
NORMAL_K = 0.5


def tex_node(mat, contains):
    """The material's base colour texture node (by its pack image's name, or ours from an earlier run)."""
    return next(n for n in bpy.data.materials[mat].node_tree.nodes if n.type == "TEX_IMAGE" and n.image
                and any(k in n.image.name for k in (contains, "skin_soft", "hair_dark")))


def load(name):
    img = bpy.data.images.load(os.path.join(TEX, name), check_existing=True)
    img.reload()  # (a rerun: the file has changed since it was loaded)
    return img


def apply():
    tex_node("MI_Superhero_Female", "BaseColor").image = load("skin_soft.png")
    hair = load("hair_dark.png")
    for m in ("MI_Hair_2", "MI_Hair_2.001"):
        tex_node(m, "BaseColor").image = hair
    for n in bpy.data.materials["MI_Superhero_Female"].node_tree.nodes:
        if n.type == "NORMAL_MAP":
            n.inputs["Strength"].default_value = NORMAL_K


def shots(tag):
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_EEVEE_NEXT" if "BLENDER_EEVEE_NEXT" in [e.identifier for e in bpy.types.RenderSettings.bl_rna.properties["engine"].enum_items] else "BLENDER_EEVEE"
    if sc.world is None:
        w = bpy.data.worlds.new("w")
        w.use_nodes = True
        w.node_tree.nodes["Background"].inputs[0].default_value = (0.32, 0.33, 0.36, 1)
        sc.world = w
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
    sun.data.energy = 3.0
    sun.rotation_euler = (math.radians(60), 0, math.radians(20))
    sc.collection.objects.link(sun)
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    cam.data.type = "ORTHO"
    sc.collection.objects.link(cam)
    sc.camera = cam
    for name, scale, z, res, ang in (("face", 0.3, 1.64, (700, 800), 20.0), ("body", 2.0, 0.92, (700, 1100), 15.0)):
        sc.render.resolution_x, sc.render.resolution_y = res
        cam.data.ortho_scale = scale
        a = math.radians(ang)
        cam.location = Vector((math.sin(a) * 4, -math.cos(a) * 4, z))
        cam.rotation_euler = (math.radians(90), 0, a)
        sc.render.filepath = os.path.join(SHOTS, "ubc_skin_%s_%s.png" % (name, tag))
        bpy.ops.render.render(write_still=True)
    bpy.data.objects.remove(cam)
    bpy.data.objects.remove(sun)


shots("before")
apply()
shots("after")
bpy.ops.wm.save_mainfile()
print("saved: soft skin, dark hair, normal x", NORMAL_K)
