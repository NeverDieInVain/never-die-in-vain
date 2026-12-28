"""THE LORE COCKPIT'S RETINAL VIEW, A MOCKUP (the Developer 2026-12-09: "now seat the pilot and figure out an ingame view
where the cockpit is mostly not visible except maybe the parts close to the pilot which are transparent, representing
the entire camera being retinal overlay into the eye so the player sees all around as if they were the tsf").

blender -b --python tools/blender/lore_retinal_view.py -- --shots=<dir>
  in: assets/cockpit/lore_block.glb (the seat, its console arms, sticks, pedals), lore_module.glb (the room round it),
      lore_fp_body.glb (the seated first-person pilot, hands on the sticks, no head).
  the view from the eye (game (0, 0, EYE_Z)): the module not drawn at all (the projection paints the outside over it);
  the seat kit ghosted (GHOST alpha, a faint cyan rim) so the pilot still knows where the sticks and arms are; the
  pilot's own body solid; outside, a stand-in world (sky, ground, a few blocks) at the TSF's sensor height.
  shots: ahead, down, left, right; the same with the seat kit gone too ("_bare"), for comparison.
"""
import bpy
import math
import os
import sys
import random
import mathutils

a = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
CK = os.path.join(ROOT, "assets", "cockpit")
SHOTS = next((os.path.abspath(x.split("=", 1)[1]) for x in a if x.startswith("--shots=")), os.path.join(ROOT, "docs", "cockpit_lore", "retinal"))
EYE_Z = 0.2
GHOST = float(next((x.split("=", 1)[1] for x in a if x.startswith("--ghost=")), "0.22"))
SENSOR_H = 14.0  # m: the eye's height above the ground, as the machine's head sensors see it
V = mathutils.Vector


def bl(p):  # game (x, y up, -z forward) -> Blender (+y forward, +z up)
    return V((p[0], -p[2], p[1]))


bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene


def imp(name):
    before = set(sc.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.join(CK, name))
    return [o for o in sc.objects if o not in before]


seat = [o for o in imp("lore_block.glb") if o.type == "MESH"]
module = [o for o in imp("lore_module.glb") if o.type == "MESH"]
pilot = [o for o in imp("lore_fp_body.glb") if o.type == "MESH"]
for o in seat:
    if o.name.startswith("pilot"):  # (the block's reference avatar: the fp body stands in)
        o.hide_render = True
print("SEAT", [o.name for o in seat])
print("MODULE", [o.name for o in module])
for o in module:
    o.hide_render = True  # (the projection paints the outside over the room)

# --- the ghost: each seat material faded, a cyan rim on its edges -----------------------------------------------------
GHOSTS = []
done = set()
for o in seat:
    if o.hide_render:
        continue
    for i, m in enumerate(o.data.materials):
        if m is None or m.name in done:
            continue
        done.add(m.name)
        nt = m.node_tree
        out = next(n for n in nt.nodes if n.type == "OUTPUT_MATERIAL")
        src = out.inputs[0].links[0].from_socket
        tr = nt.nodes.new("ShaderNodeBsdfTransparent")
        em = nt.nodes.new("ShaderNodeEmission")
        em.inputs[0].default_value = (0.35, 0.85, 1.0, 1)
        em.inputs[1].default_value = 1.2
        fr = nt.nodes.new("ShaderNodeLayerWeight")
        fr.inputs[0].default_value = 0.25
        rim = nt.nodes.new("ShaderNodeMixShader")  # surface -> rim
        nt.links.new(fr.outputs["Facing"], rim.inputs[0])
        nt.links.new(src, rim.inputs[1])
        nt.links.new(em.outputs[0], rim.inputs[2])
        mx = nt.nodes.new("ShaderNodeMixShader")  # transparent -> ghost
        mx.inputs[0].default_value = GHOST
        nt.links.new(tr.outputs[0], mx.inputs[1])
        nt.links.new(rim.outputs[0], mx.inputs[2])
        nt.links.new(mx.outputs[0], out.inputs[0])
        m.surface_render_method = "BLENDED"
        m.use_backface_culling = True
        GHOSTS.append(m.name)


# --- the outside: sky, ground, a few blocks ---------------------------------------------------------------------------
w = bpy.data.worlds.new("w")
w.use_nodes = True
sky = w.node_tree.nodes.new("ShaderNodeTexSky")
try:
    sky.sky_type = "NISHITA"
except Exception:
    pass
sky.sun_elevation = math.radians(18)
sky.sun_rotation = math.radians(200)
bg = w.node_tree.nodes["Background"]
bg.inputs[1].default_value = 0.12
w.node_tree.links.new(sky.outputs[0], bg.inputs[0])
sc.world = w
gz = -SENSOR_H
bpy.ops.mesh.primitive_plane_add(size=6000, location=(0, 0, gz))
gnd = bpy.context.object
gm = bpy.data.materials.new("ground")
gm.use_nodes = True
nt = gm.node_tree
tc = nt.nodes.new("ShaderNodeTexCoord")
ns = nt.nodes.new("ShaderNodeTexNoise")
ns.inputs["Scale"].default_value = 0.02
nt.links.new(tc.outputs["Object"], ns.inputs["Vector"])
cr = nt.nodes.new("ShaderNodeValToRGB")
cr.color_ramp.elements[0].color = (0.13, 0.16, 0.09, 1)
cr.color_ramp.elements[1].color = (0.28, 0.27, 0.19, 1)
nt.links.new(ns.outputs[0], cr.inputs[0])
nt.links.new(cr.outputs[0], nt.nodes["Principled BSDF"].inputs["Base Color"])
nt.nodes["Principled BSDF"].inputs["Roughness"].default_value = 1.0
nt.nodes["Principled BSDF"].inputs["Specular IOR Level"].default_value = 0.0
gnd.data.materials.append(gm)
bm_ = bpy.data.materials.new("bldg")
bm_.diffuse_color = (0.5, 0.5, 0.52, 1)
bm_.use_nodes = True
bm_.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.45, 0.46, 0.5, 1)
random.seed(4)
for _ in range(140):
    ang = random.uniform(0, 2 * math.pi)
    d = random.uniform(80, 900)
    sx, sy, sz = random.uniform(10, 40), random.uniform(10, 40), random.uniform(6, 45)
    bpy.ops.mesh.primitive_cube_add(size=1, location=(math.cos(ang) * d, math.sin(ang) * d, gz + sz / 2))
    c = bpy.context.object
    c.scale = (sx, sy, sz)
    c.rotation_euler.z = random.uniform(0, math.pi)
    c.data.materials.append(bm_)
for i in range(9):  # (a ridge far off ahead)
    ang = math.radians(50 + i * 10)
    bpy.ops.mesh.primitive_cone_add(radius1=random.uniform(600, 900), depth=random.uniform(250, 450), location=(math.cos(ang) * 4000, math.sin(ang) * 4000, gz))
    bpy.context.object.data.materials.append(gm)

sun = bpy.data.lights.new("sun", "SUN")
sun.energy = 3.0
so = bpy.data.objects.new("sun", sun)
so.rotation_euler = (math.radians(60), 0, math.radians(200))
sc.collection.objects.link(so)
for p, e in (((0, 0.3, -0.6), 8), ((0, -0.8, -0.8), 6)):  # (a little light in the cockpit, the projection's spill)
    ld = bpy.data.lights.new("l", "POINT")
    ld.energy = e
    ld.color = (0.8, 0.88, 1.0)
    ld.use_shadow = False
    lo = bpy.data.objects.new("l", ld)
    lo.location = bl(p)
    sc.collection.objects.link(lo)

sc.render.engine = "BLENDER_EEVEE"
sc.render.resolution_x, sc.render.resolution_y = 1600, 900
sc.view_settings.view_transform = "AgX"
sc.view_settings.look = "AgX - Medium High Contrast"
cd = bpy.data.cameras.new("c")
cd.clip_start = 0.02
cd.clip_end = 10000
cam = bpy.data.objects.new("c", cd)
sc.collection.objects.link(cam)
sc.camera = cam
os.makedirs(SHOTS, exist_ok=True)


def shot(name, look, fov=85.0, pos=(0.0, 0.0, EYE_Z)):
    E = bl(pos)
    cam.location = E
    cam.rotation_euler = (bl(look) - (V((0, 0, 0)) if pos == (0.0, 0.0, EYE_Z) else E)).to_track_quat("-Z", "Y").to_euler()
    cd.angle = math.radians(fov)
    sc.render.filepath = os.path.join(SHOTS, name + ".png")
    bpy.ops.render.render(write_still=True)


VIEWS = (("ahead", (0, -0.12, -1.0)), ("down", (0, -0.75, -1.0)), ("left", (-1.0, -0.15, -0.35)), ("right", (1.0, -0.15, -0.35)))
for nm, lk in VIEWS:
    shot(nm, lk)
shot("seated", (0.0, -0.75, -0.3), fov=60, pos=(1.1, 0.35, 0.9))  # (from behind and above the right shoulder: the pilot in the seat)
for o in seat:
    o.hide_render = True
for nm, lk in VIEWS[:2]:
    shot(nm + "_bare", lk)
print("SHOTS", SHOTS)
