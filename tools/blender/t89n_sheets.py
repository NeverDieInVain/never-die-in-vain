# t89n round 3 sheets from the rigged work file (tools/blender/t89n_skin_build.py --stage=rig writes it):
#   blender -b --python tools/blender/t89n_sheets.py -- WORK/t89n_rigged.blend OUT_DIR
# OUT_DIR/t89n_r3_weights_*.png  the near mesh, each vertex coloured by its bone (blends mix the colours)
# OUT_DIR/t89n_r3_skeleton_*.png the mesh in x-ray with the bones (sticks) and joints (balls)
import bpy, sys, os, math
from mathutils import Vector

a = sys.argv[sys.argv.index("--") + 1:]
bpy.ops.wm.open_mainfile(filepath=a[0])
OUT = os.path.abspath(a[1])
os.makedirs(OUT, exist_ok=True)
scn = bpy.context.scene
ob = bpy.data.objects["t89n_near"]
arm = bpy.data.objects["t89n_rig"]
for o in bpy.data.objects:
    if o.type == 'MESH' and o != ob:
        o.hide_render = True
ob.modifiers["arm"].show_render = False
COL = {"hips": (0.9, 0.3, 0.3), "torso": (0.95, 0.75, 0.3), "head": (1.0, 1.0, 0.6), "block": (0.6, 0.4, 0.9),
       "arm": (0.3, 0.6, 0.95), "fore": (0.3, 0.9, 0.9), "guard": (0.95, 0.45, 0.8), "leg": (0.35, 0.85, 0.35),
       "shin": (0.95, 0.55, 0.2), "foot": (0.55, 0.55, 0.6)}
DARK = {"l": 0.72, "r": 1.0}
me = ob.data
ca = me.color_attributes.new("bones", 'FLOAT_COLOR', 'POINT')
gi = {g.index: g.name for g in ob.vertex_groups}
for v in me.vertices:
    c = Vector((0, 0, 0))
    tot = 0.0
    for g in v.groups:
        n = gi[g.group]
        k = n.split("_")[0]
        f = DARK.get(n[-1], 1.0) if "_" in n else 1.0
        c += Vector(COL[k]) * f * g.weight
        tot += g.weight
    if tot > 0:
        c /= tot
    ca.data[v.index].color = (c.x, c.y, c.z, 1.0)
me.color_attributes.active_color = ca
scn.render.engine = 'BLENDER_WORKBENCH'
sh = scn.display.shading
sh.light = 'STUDIO'
sh.color_type = 'VERTEX'
sh.background_type = 'VIEWPORT'
sh.background_color = (0.16, 0.17, 0.19)
scn.display.render_aa = '16'
cam = bpy.data.objects.new("cam_s", bpy.data.cameras.new("cam_s"))
scn.collection.objects.link(cam)
cam.data.type = 'ORTHO'
cam.data.ortho_scale = 21.5
cam.data.clip_end = 1000
scn.camera = cam
scn.render.resolution_x = 900
scn.render.resolution_y = 1000
ctr = Vector((0, 0, 9.4))
D = {"front": (0, 1, 0), "q34": (0.75, 0.9, 0.12), "side": (1, 0, 0), "back": (0, -1, 0)}
# (env ZOOM="x,y,z,half": a close-up round that point, Blender axes; ONLY="weights": no skeleton pass)
if os.environ.get("ZOOM"):
    z = [float(x) for x in os.environ["ZOOM"].split(",")]
    ctr = Vector(z[:3])
    cam.data.ortho_scale = z[3] * 2
    scn.render.resolution_y = 900


def shoot(prefix):
    for v, d in D.items():
        d = Vector(d).normalized()
        cam.location = ctr + d * 200
        cam.rotation_euler = (-d).to_track_quat('-Z', 'Y').to_euler()
        scn.render.filepath = os.path.join(OUT, prefix + "_" + v + ".png")
        bpy.ops.render.render(write_still=True)


shoot(os.environ.get("PREFIX", "t89n_r3") + "_weights")
if os.environ.get("ONLY") == "weights":
    sys.exit(0)
# The skeleton: sticks and balls over the x-rayed mesh.
sh.color_type = 'OBJECT'
sh.show_xray = True
sh.xray_alpha = 0.35
ob.color = (0.7, 0.72, 0.76, 1)
for b in arm.data.bones:
    hd, tl = arm.matrix_world @ b.head_local, arm.matrix_world @ b.tail_local
    k = b.name.split("_")[0]
    bpy.ops.mesh.primitive_uv_sphere_add(radius=0.28, location=hd, segments=12, ring_count=8)
    s = bpy.context.active_object
    s.color = COL[k] + (1,)
    d = tl - hd
    if k in ("arm", "fore", "leg", "shin", "torso"):
        bpy.ops.mesh.primitive_cylinder_add(radius=0.09, depth=d.length, location=(hd + tl) / 2, vertices=8)
        c = bpy.context.active_object
        c.rotation_euler = d.to_track_quat('Z', 'Y').to_euler()
        c.color = COL[k] + (1,)
shoot(os.environ.get("PREFIX", "t89n_r3") + "_skeleton")
