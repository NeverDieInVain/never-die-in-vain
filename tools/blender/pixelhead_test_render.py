"""PIXEL HEAD ON A MESHY BODY test (the Developer 2026-10-28): the Sunburst pixel head views (docs/art/pilots/pixelhead_test/
frames/) stood on the headless Meshy body's neck stump, as the game's directional billboard head would show them.

The head's size comes from the neck: the pixel neck's width (NECK_PX, the front frame's) = the 3D stump's width at its
top. The pixel neck's bottom row goes SEAT below the stump's top, on the neck's axis, so the stump's front half covers
the drawn neck's bottom (the join).

  blender -b -P tools/blender/pixelhead_test_render.py -- <body.glb> <frames dir> <out dir> [seat_px [head_ratio]] [--cut-skin] [--export=<cut body.glb>]
  -> <out dir>/pixelhead_{front,q_front,side,q_back,back}.png and pixelhead_sheet.png
"""
import math
import os
import sys

import bpy
from mathutils import Vector

args = sys.argv[sys.argv.index("--") + 1:]
body, frames, out = args[:3]
SEAT_PX = float(args[3]) if len(args) > 3 else 3.0
HEAD_RATIO = float(args[4]) if len(args) > 4 else 0.0  # head (crown to chin) / stump top height; 0: size by the neck
HEAD_PX = 62.0  # the front frame's crown (no ahoge) to chin
NECK_PX = 18.0          # the front frame's neck width just above its bottom row
CUT_SKIN = "--cut-skin" in args  # GPT's fix (2026-10-28): the 3D neck's skin goes, the drawn neck runs down into the collar
args = [a for a in args if a != "--cut-skin" and not a.startswith("--export=")]
FW, FH = 72, 89

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=body)
meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
pts = [o.matrix_world @ v.co for o in meshes for v in o.data.vertices]
top = max(p.z for p in pts)
ring = [p for p in pts if p.z > top - 0.012]
cx = sum(p.x for p in ring) / len(ring)
cy = sum(p.y for p in ring) / len(ring)
neck_w = max(p.x for p in ring) - min(p.x for p in ring)
px = neck_w / NECK_PX
if HEAD_RATIO:
    px = HEAD_RATIO * top / HEAD_PX
rim = top
if CUT_SKIN:
    # faces above the shoulders whose base-colour texel is skin (warm and light) are deleted: the collar is left open
    import bmesh
    for o in meshes:
        img = None
        for m in o.data.materials:
            for n in (m.node_tree.nodes if m and m.use_nodes else []):
                if n.type == "TEX_IMAGE" and n.image and img is None:
                    img = n.image
        W, H = img.size
        pix = img.pixels[:]
        bm = bmesh.new()
        bm.from_mesh(o.data)
        uvl = bm.loops.layers.uv.active
        mw = o.matrix_world
        dead = []
        for f in bm.faces:
            c = mw @ f.calc_center_median()
            if c.z < top - 0.06:
                continue
            u = sum(l[uvl].uv.x for l in f.loops) / len(f.loops)
            v = sum(l[uvl].uv.y for l in f.loops) / len(f.loops)
            i = (int(min(H - 1, max(0, v * H))) * W + int(min(W - 1, max(0, u * W)))) * 4
            r, g, b = pix[i], pix[i + 1], pix[i + 2]
            if r > 0.35 and r > g * 1.08 and g > b * 1.05:
                dead.append(f)
        bmesh.ops.delete(bm, geom=dead, context="FACES")
        bm.to_mesh(o.data)
        bm.free()
        print("cut", len(dead), "skin faces")
    pts = [o.matrix_world @ v.co for o in meshes for v in o.data.vertices]
    rim = max(p.z for p in pts)
print("rim %.3f" % rim)
EXPORT = [a[9:] for a in sys.argv if a.startswith("--export=")]
if EXPORT:  # the cut body for rigging: export and stop
    for o in list(bpy.context.scene.objects):
        o.select_set(o.type == "MESH")
    bpy.ops.export_scene.gltf(filepath=EXPORT[0], export_format="GLB", use_selection=True)
    sys.exit(0)
print("stump top %.3f  neck %.3f m wide at (%.3f, %.3f)  pixel %.4f m" % (top, neck_w, cx, cy, px))

scene = bpy.context.scene
scene.render.engine = "BLENDER_EEVEE"
scene.render.resolution_x, scene.render.resolution_y = 600, 900
scene.render.film_transparent = False
scene.view_settings.view_transform = "Standard"
world = bpy.data.worlds.new("w")
scene.world = world
world.use_nodes = True
world.node_tree.nodes["Background"].inputs[0].default_value = (0.068, 0.08, 0.104, 1)
world.node_tree.nodes["Background"].inputs[1].default_value = 1.0
sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
sun.data.energy = 3.0
sun.rotation_euler = (math.radians(50), 0, math.radians(-35))
scene.collection.objects.link(sun)

cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
cam.data.type = "ORTHO"
cam.data.ortho_scale = top * 1.4
scene.collection.objects.link(cam)
scene.camera = cam


def head_plane(view):
    img = bpy.data.images.load(os.path.join(frames, view + ".png"))
    FW, FH = img.size
    ANCHOR = (35.5, FH - 1.0)   # the neck's bottom centre in every frame (column, row)
    mat = bpy.data.materials.new(view)
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = img
    tex.interpolation = "Closest"
    em = nt.nodes.new("ShaderNodeEmission")
    tr = nt.nodes.new("ShaderNodeBsdfTransparent")
    mix = nt.nodes.new("ShaderNodeMixShader")
    o = nt.nodes.new("ShaderNodeOutputMaterial")
    nt.links.new(tex.outputs["Color"], em.inputs["Color"])
    nt.links.new(tex.outputs["Alpha"], mix.inputs["Fac"])
    nt.links.new(tr.outputs[0], mix.inputs[1])
    nt.links.new(em.outputs[0], mix.inputs[2])
    nt.links.new(mix.outputs[0], o.inputs["Surface"])
    # the plane in its own frame: x across, z up, the anchor at the origin
    x0, x1 = -ANCHOR[0] * px, (FW - ANCHOR[0]) * px
    z0, z1 = -(FH - ANCHOR[1]) * px, ANCHOR[1] * px
    me = bpy.data.meshes.new(view)
    me.from_pydata([(x0, 0, z0), (x1, 0, z0), (x1, 0, z1), (x0, 0, z1)], [], [(0, 1, 2, 3)])
    uv = me.uv_layers.new()
    for li, (u, v) in enumerate([(0, 0), (1, 0), (1, 1), (0, 1)]):
        uv.data[li].uv = (u, v)
    me.materials.append(mat)
    ob = bpy.data.objects.new(view, me)
    ob.location = (cx, cy, rim - SEAT_PX * px)
    scene.collection.objects.link(ob)
    return ob


# view -> camera yaw around the body (0 = in front, on -Y); the plane turns to face the camera (a billboard)
VIEWS = {"front": 0, "q_front": 45, "side": 90, "q_back": 135, "back": 180}
shots = []
for view, yaw in VIEWS.items():
    plane = head_plane(view)
    a = math.radians(yaw)
    d = Vector((math.sin(a), -math.cos(a), 0))   # from the body towards the camera (yaw 90: on +X, she faces left)
    cam.location = Vector((0, 0, top * 0.6)) + d * 5
    cam.rotation_euler = (math.radians(90), 0, math.atan2(d.x, -d.y))
    plane.rotation_euler = (0, 0, math.atan2(d.x, -d.y))
    for o in scene.objects:
        if o.type == "MESH" and o.name in VIEWS:
            o.hide_render = o is not plane
    scene.render.filepath = os.path.join(out, "pixelhead_%s.png" % view)
    bpy.ops.render.render(write_still=True)
    shots.append(scene.render.filepath)
print("SHOTS", shots)
