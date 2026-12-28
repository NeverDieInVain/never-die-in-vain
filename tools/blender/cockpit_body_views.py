"""Preview renders of the cockpit body (assets/pilots/cockpit_body_<sex>.json) at its rest pose, in the
hardsuit albedo, with the seat, the console tops, the sticks' grips and the eye marked (grey boxes).

blender -b --python tools/blender/cockpit_body_views.py -- <female|male> <out.png> [bust 0..1]
Front, side, top and three-quarter views side by side (game space: Y up, the pilot facing -Z).
"""
import bpy, sys, os, json, math
import numpy as np
from mathutils import Vector

a = sys.argv[sys.argv.index("--") + 1:]
SEX, OUTP = a[0], a[1]
BUST = float(a[2]) if len(a) > 2 else 1.0
ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
D = json.load(open(os.environ.get("CKB_JSON") or os.path.join(ROOT, "assets", "pilots", "cockpit_body_%s.json" % SEX)))
bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene


def bl(p):  # game -> Blender (Z up)
    return (p[0], -p[2], p[1])


V = np.array(D["v"]).reshape(-1, 3)
if "bd" in D:
    V = V + np.array(D["bd"]).reshape(-1, 3) * BUST
I = np.array(D["i"]).reshape(-1, 3)
UV = np.array(D["uv"]).reshape(-1, 2)
me = bpy.data.meshes.new("body")
me.from_pydata([bl(p) for p in V], [], [tuple(t[::-1]) for t in I])
uvl = me.uv_layers.new()
for poly in me.polygons:
    for li in poly.loop_indices:
        vi = me.loops[li].vertex_index
        uvl.data[li].uv = (UV[vi][0], 1.0 - UV[vi][1])
me.shade_smooth()
ob = bpy.data.objects.new("body", me)
sc.collection.objects.link(ob)
mat = bpy.data.materials.new("hs")
mat.use_nodes = True
nt = mat.node_tree
tex = nt.nodes.new("ShaderNodeTexImage")
tex.image = bpy.data.images.load(os.path.join(ROOT, "assets", "pilots", "rigged", "hardsuit_%s.png" % SEX))
bsdf = nt.nodes["Principled BSDF"]
nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
bsdf.inputs["Roughness"].default_value = 0.6
me.materials.append(mat)


def box(c, size, col=(0.4, 0.4, 0.42, 1)):
    bpy.ops.mesh.primitive_cube_add(size=1, location=bl(c))
    o = bpy.context.object
    o.scale = (size[0], size[2], size[1])
    m = bpy.data.materials.new("b")
    m.diffuse_color = col
    o.data.materials.append(m)


box((0, -0.98, 0.05), (0.58, 0.07, 0.52))  # seat pan
box((0, -0.55, 0.37), (0.52, 0.8, 0.02), (0.3, 0.3, 0.32, 1))  # seat back
for s in (-1, 1):
    box((s * 0.9, -1.25, -0.35), (0.6, 0.45, 1.3))  # side consoles
    box((s * 0.72, -0.66, -0.5), (0.08, 0.14, 0.1), (0.2, 0.2, 0.2, 1))  # grips
    box((s * 0.18, -1.43, -0.76), (0.16, 0.022, 0.33), (0.3, 0.3, 0.3, 1))  # pedals
box((0, 0, 0), (0.03, 0.03, 0.03), (1, 0, 0, 1))  # the eye
sc.render.engine = "BLENDER_WORKBENCH"
sc.display.shading.light = "STUDIO"
sc.display.shading.color_type = "TEXTURE"
sc.render.resolution_x = 700
sc.render.resolution_y = 700
w = bpy.data.worlds.new("w")
sc.world = w
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
sc.collection.objects.link(cam)
sc.camera = cam
cam.data.type = "ORTHO"
cam.data.ortho_scale = 2.4
views = {"front": ((0, 4, -0.6), (90, 0, 180)), "side": ((4, 0, -0.6), (90, 0, 90)), "top": ((0, 0.1, 4), (0, 0, 0)),
         "3q": ((2.6, 2.6, 0.9), (70, 0, 135))}
paths = []
if os.environ.get("BFC"):  # the game's back-face culling (Blender draws both sides: holes would not show)
    sc.display.shading.show_backface_culling = True
    mat.use_backface_culling = True
    w.color = (1.0, 0.0, 1.0)  # (and a magenta world: a see-through gap shows magenta or the boxes behind)
if os.environ.get("FEET"):  # the eye looking down at the boots on the pedals, then close on each ankle
    cam.data.type = "PERSP"
    sc.render.resolution_x, sc.render.resolution_y = 1280, 720
    shots = [((0, 0, 0), (0, -1.33, -0.72), 62, "eye"),
             ((-0.05, -0.85, -0.28), (-0.18, -1.3, -0.72), 34, "L"), ((0.05, -0.85, -0.28), (0.18, -1.3, -0.72), 34, "R"),
             ((-0.5, -1.0, -0.35), (-0.18, -1.3, -0.72), 34, "Lout"), ((0.5, -1.0, -0.35), (0.18, -1.3, -0.72), 34, "Rout")]
    for eye_, tgt, fov, nm in shots:
        cam.data.angle = math.radians(fov)
        cam.location = bl(eye_)
        d = Vector(bl(tgt)) - cam.location
        cam.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()
        sc.render.filepath = OUTP.replace(".png", "_%s.png" % nm)
        bpy.ops.render.render(write_still=True)
    raise SystemExit
if os.environ.get("ANKLE"):  # close looks at the ankles (the shin into the boot), shape only
    cam.data.type = "PERSP"
    cam.data.angle = math.radians(40)
    sc.display.shading.color_type = "SINGLE"
    sc.render.resolution_x, sc.render.resolution_y = 640, 480
    for sx, nm in ((-1, "L"), (1, "R")):
        cam.location = bl((sx * 0.55, -1.12, -1.02))
        d = Vector(bl((sx * 0.18, -1.3, -0.74))) - cam.location
        cam.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()
        sc.render.filepath = OUTP.replace(".png", "_%s.png" % nm)
        bpy.ops.render.render(write_still=True)
    raise SystemExit
if os.environ.get("EYE"):  # the pilot's eye, looking down-left (as --cklook=25,-75)
    cam.data.type = "PERSP"
    cam.data.angle = math.radians(80)
    cam.location = bl((0, 0, 0))
    d = Vector(bl((-0.12, -0.97, -0.26)))
    cam.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()
    sc.render.resolution_x, sc.render.resolution_y = 1280, 720
    sc.render.filepath = OUTP
    bpy.ops.render.render(write_still=True)
    raise SystemExit
for k, (loc, rot) in views.items():
    cam.location = loc
    cam.rotation_euler = [math.radians(r) for r in rot]
    if k == "3q":
        d = Vector((0, 0, -0.6)) - Vector(loc)
        cam.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()
    if k == "top":
        cam.location = (0, 0.2, 3)
    p = OUTP.replace(".png", "_%s.png" % k)
    sc.render.filepath = p
    bpy.ops.render.render(write_still=True)
    paths.append(p)
# side by side
imgs = [bpy.data.images.load(p) for p in paths]
W_, H_ = imgs[0].size
out = np.zeros((H_, W_ * len(imgs), 4), dtype=np.float32)
for k, im in enumerate(imgs):
    out[:, k * W_:(k + 1) * W_] = np.array(im.pixels[:]).reshape(H_, W_, 4)
oi = bpy.data.images.new("sheet", W_ * len(imgs), H_)
oi.pixels = out.ravel()
oi.filepath_raw = OUTP
oi.file_format = "PNG"
oi.save()
for p in paths:
    os.remove(p)
print("CKB views ->", OUTP)
