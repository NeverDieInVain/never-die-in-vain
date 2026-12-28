"""Preview renders of the flight stick (assets/cockpit/stick_grip.glb) as the game shows it: the right stick, the
grip and shaft tilted about the pivot (the console top) and the boot static, back faces culled (a gap shows the
magenta world through it), at neutral and at full travel.

blender -b --python tools/blender/cockpit_stick_views.py -- <out.png> [glb]
Writes <out>_<pose>_<view>.png: poses neutral, back (pulled back 0.42 rad: 0.35 plus the spring's overshoot),
fwd, side (rolled 0.42) and diag (back + side); views eye (the pilot's eye, as in the cockpit), side, front, close
(the boot from above and behind) and grip (the grip's profile, straight-on from the side).
"""
import bpy, sys, os, math
from mathutils import Vector, Euler

a = sys.argv[sys.argv.index("--") + 1:]
OUTP = a[0]
ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
GLB = a[1] if len(a) > 1 else os.path.join(ROOT, "assets", "cockpit", "stick_grip.glb")
bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene
bpy.ops.import_scene.gltf(filepath=GLB)
obs = {o.name: o for o in sc.objects if o.type == "MESH"}


def bl(p):  # game -> Blender (Z up)
    return Vector((p[0], -p[2], p[1]))


mat = bpy.data.materials.new("vc")
mat.use_backface_culling = True
for o in obs.values():
    o.data.materials.clear()
    o.data.materials.append(mat)
# the stick's node (game: at the console top, the right stick); the grip and trigger tilt with it
STICK = (0.72, -1.02, -0.5)
piv = bpy.data.objects.new("pivot", None)
sc.collection.objects.link(piv)
piv.location = bl(STICK)
for n in ("stick", "trigger", "boot_top"):
    if n in obs:
        obs[n].parent = piv
if "trigger" in obs:
    obs["trigger"].location = bl((0.0, 0.407, -0.05))
if "boot" in obs:
    obs["boot"].location = bl(STICK)
console = bpy.data.objects.new("console", bpy.data.meshes.new("console"))
bpy.ops.mesh.primitive_cube_add(size=1, location=bl((0.9, -1.25, -0.35)))
cb = bpy.context.object
cb.scale = (0.6, 1.3, 0.45)
cm = bpy.data.materials.new("c")
cm.diffuse_color = (0.25, 0.26, 0.28, 1)
cb.data.materials.append(cm)
sc.render.engine = "BLENDER_WORKBENCH"
sc.display.shading.light = "STUDIO"
sc.display.shading.color_type = "VERTEX"
sc.display.shading.show_backface_culling = True
w = bpy.data.worlds.new("w")
w.color = (1.0, 0.0, 1.0)
sc.world = w
sc.render.resolution_x, sc.render.resolution_y = 900, 900
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
sc.collection.objects.link(cam)
sc.camera = cam
POSES = {"neutral": (0, 0, 0), "back": (0.42, 0, 0), "fwd": (-0.42, 0, 0), "side": (0, 0, -0.42), "diag": (0.35, 0, -0.35)}
S = Vector(STICK)
VIEWS = {"eye": ((0.0, 0.0, 0.0), (0.72, -0.7, -0.5), 40),
         "side": ((1.45, -0.72, -0.5), (0.72, -0.76, -0.5), 30),
         "front": ((0.72, -0.72, -1.25), (0.72, -0.76, -0.5), 30),
         "close": ((0.6, -0.78, -0.3), (0.72, -0.98, -0.5), 34),
         "grip": ((1.25, -0.66, -0.5), (0.72, -0.66, -0.5), 18)}
want = os.environ.get("POSES", "neutral,back,fwd,side,diag").split(",")
wantv = os.environ.get("VIEWS", "eye,side,front,close,grip").split(",")
for pn in want:
    r = POSES[pn]
    # (game Euler XYZ on the node: x pitch, y twist, z roll; to Blender: game x -> x, y -> z, z -> -y)
    piv.rotation_mode = "XYZ"
    piv.rotation_euler = Euler((r[0], -r[2], r[1]), "XYZ")
    for vn in wantv:
        eye, tgt, fov = VIEWS[vn]
        cam.data.angle = math.radians(fov)
        cam.location = bl(eye)
        d = bl(tgt) - cam.location
        cam.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()
        sc.render.filepath = OUTP.replace(".png", "_%s_%s.png" % (pn, vn))
        bpy.ops.render.render(write_still=True)
print("CKSTICK views ->", OUTP)
