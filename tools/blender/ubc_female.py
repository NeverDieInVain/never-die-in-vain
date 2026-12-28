"""THE FEMALE BASE BODY, as a working .blend (2026-10-26, the Developer: "I just want a suitable female body to start
editing"): Quaternius' Universal Base Characters Superhero female (assets/quaternius/ubc, CC0) imported whole (mesh,
eyes, eyebrows, the 65-bone skeleton the Universal Animation Libraries animate, her textures), with the long hairstyle
carried by the head bone, saved as the file the edits are made in. Keep the skeleton's bones as they are (names and
lengths): every UAL animation is authored for it.

  blender -b --python tools/blender/ubc_female.py              -> tools/blender/design/ubc_female.blend
  blender -b --python tools/blender/ubc_female.py -- --render  -> + docs/media/quaternius/ubc_female_{front,side,back}.png
"""
import math, os, sys
import bpy
from mathutils import Vector

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
UBC = os.path.join(ROOT, "assets", "quaternius", "ubc")
OUT = os.path.join(ROOT, "tools", "blender", "design", "ubc_female.blend")
SHOTS = os.path.join(ROOT, "docs", "media", "quaternius")
HAIR = "Hair_Long"


def build():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=os.path.join(UBC, "characters", "Superhero_Female_FullBody.gltf"))
    arm = next(o for o in bpy.data.objects if o.type == "ARMATURE")
    arm.name = "UBC_Female_Armature"
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.join(UBC, "hair", HAIR + ".gltf"))
    for o in set(bpy.data.objects) - before:
        if o.type == "MESH":  # (modelled at the rest pose: parented to the head bone where it stands)
            mw = o.matrix_world.copy()
            o.parent = arm
            o.parent_type = "BONE"
            o.parent_bone = "Head"
            o.matrix_world = mw
            o.name = "Hair"
    for o in [o for o in set(bpy.data.objects) - before if o.type == "EMPTY" and not o.children]:
        bpy.data.objects.remove(o)
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=OUT)
    print("saved", OUT)


def render():
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_EEVEE_NEXT" if "BLENDER_EEVEE_NEXT" in [e.identifier for e in bpy.types.RenderSettings.bl_rna.properties["engine"].enum_items] else "BLENDER_EEVEE"
    sc.render.resolution_x, sc.render.resolution_y = 900, 1300
    w = bpy.data.worlds.new("w")
    w.use_nodes = True
    w.node_tree.nodes["Background"].inputs[0].default_value = (0.32, 0.33, 0.36, 1)
    sc.world = w
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
    sun.data.energy = 3.0
    sun.rotation_euler = (math.radians(50), 0, math.radians(30))
    sc.collection.objects.link(sun)
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = 2.1
    sc.collection.objects.link(cam)
    sc.camera = cam
    os.makedirs(SHOTS, exist_ok=True)
    for name, ang in (("front", 0.0), ("side", 90.0), ("back", 180.0)):
        a = math.radians(ang)
        cam.location = Vector((math.sin(a) * 6, -math.cos(a) * 6, 0.95))
        cam.rotation_euler = (math.radians(90), 0, a)
        sc.render.filepath = os.path.join(SHOTS, "ubc_female_%s.png" % name)
        bpy.ops.render.render(write_still=True)
        print("rendered", sc.render.filepath)


build()
if "--render" in sys.argv:
    render()
