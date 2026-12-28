"""THE HQ PROPS, STEP 1: each authored (code-built) prop rendered as the BLOCK-OUT a concept is drawn over (the Developer
2026-11-30: "any asset you replaced needed an equivalent high quality model from meshy not just code ... you can send
your code models to GPT for refinement, then to meshy or tripo"). Blender, headless:

  blender -b --python tools/iso/hq_block_render.py -- <prop> [<prop> ...]
      -> docs/art/iso_style/props_hq/<prop>_block.png   (1024 px, the front and the east side seen from a little above,
         one object on plain pale grey, no floor: what an image-to-3D model reads best)

The chain: this -> tools/iso/hq_concepts.py (GPT redraws the block-out as a finished prop, same proportions) ->
tools/gpt-room/hq_props.mjs (Meshy, models-inbox/hq-<prop>.glb) -> tools/blender/hq_props.py (fitted to the block-out's
size and facing, assets/iso/props/hq_<prop>.glb).
"""
import bpy, sys, math, os
from mathutils import Vector

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
OUT = os.path.join(ROOT, "docs", "art", "iso_style", "props_hq")
os.makedirs(OUT, exist_ok=True)
for name in sys.argv[sys.argv.index("--") + 1:]:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=os.path.join(ROOT, "assets", "iso", "props", "ap_%s.glb" % name))
    sc = bpy.context.scene
    eng = [e.identifier for e in bpy.types.RenderSettings.bl_rna.properties['engine'].enum_items]
    sc.render.engine = 'BLENDER_EEVEE_NEXT' if 'BLENDER_EEVEE_NEXT' in eng else 'BLENDER_EEVEE'
    sc.render.resolution_x = sc.render.resolution_y = 1024
    try:
        sc.view_settings.view_transform = 'Standard'
    except Exception:
        pass
    w = bpy.data.worlds.new("w")
    w.use_nodes = True
    w.node_tree.nodes["Background"].inputs[0].default_value = (0.78, 0.78, 0.8, 1)
    w.node_tree.nodes["Background"].inputs[1].default_value = 1.0
    sc.world = w
    for m in bpy.data.materials:
        if m.use_nodes:
            for n in m.node_tree.nodes:
                if n.type == 'TEX_IMAGE':
                    n.interpolation = 'Closest'
    mn, mx = Vector((1e9,) * 3), Vector((-1e9,) * 3)
    for o in sc.objects:
        if o.type == 'MESH':
            for c in o.bound_box:
                p = o.matrix_world @ Vector(c)
                mn, mx = Vector(map(min, mn, p)), Vector(map(max, mx, p))
    ctr, size = (mn + mx) / 2, mx - mn
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", 'SUN'))
    sun.data.energy = 2.6
    sun.rotation_euler = (math.radians(52), 0, math.radians(28))
    sc.collection.objects.link(sun)
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    sc.collection.objects.link(cam)
    sc.camera = cam
    cam.data.type = 'ORTHO'
    cam.rotation_euler = (math.radians(66), 0, math.radians(32))  # (from the front-east, 24 degrees down)
    cam.location = ctr + cam.rotation_euler.to_matrix() @ Vector((0, 0, size.length * 3 + 2))
    cam.data.ortho_scale = max(size.length, 0.3) * 1.12
    sc.render.filepath = os.path.join(OUT, name + "_block.png")
    bpy.ops.render.render(write_still=True)
    print("BLOCK", name, [round(v, 2) for v in size])
