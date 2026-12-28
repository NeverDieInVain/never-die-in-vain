"""Renders the Type-18A design-pass guns (tools/rifle_design_dump.gd's triangle soup) in Blender:
per type a side view, a 3/4 view, a first-person view (both guns as seen from the cockpit) and the
TSF holding them, and saves a .blend per type.

  blender -b --python tools/blender/render_rifle_options.py -- <dump dir> <png out dir> <blend out dir> [types,...]

Soup: int32 n, then n x (x y z r g b a fin seed) float32, Godot axes (y up, -z forward), clockwise
front faces. fin: the gun-metal finish (GF_* in scripts/mech_model.gd), -1 the machine's armour.
"""
import math
import os
import struct
import sys

import bpy
from mathutils import Vector

argv = sys.argv[sys.argv.index("--") + 1:]
DUMP, PNG, BLEND = argv[0], argv[1], argv[2]
TYPES = argv[3].split(",") if len(argv) > 3 else ["type18", "t18r", "t18s", "t18b", "t18h"]
os.makedirs(PNG, exist_ok=True)
os.makedirs(BLEND, exist_ok=True)

# finish -> material slot: 0 parkerised / body, 1 machined steel, 2 barrel steel, 3 paint/armour,
# 4 lens, 5 hole / bore
FIN_SLOT = {0: 5, 1: 0, 2: 0, 3: 0, 4: 2, 5: 1, 6: 1, 7: 3, 8: 0, 9: 0, 10: 5, 11: 4, -1: 3}


def load(path):
    with open(path, "rb") as f:
        n = struct.unpack("<i", f.read(4))[0]
        data = struct.unpack("<%df" % (n * 9), f.read(n * 36))
    return [data[i * 9:i * 9 + 9] for i in range(n)]


def srgb_to_lin(c):
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def make_mats():
    mats = []
    spec = [("Parkerised", 0.35, 0.62), ("Machined", 0.75, 0.32), ("Barrel", 0.65, 0.4),
            ("Paint", 0.0, 0.55), ("Lens", 0.2, 0.08), ("Hole", 0.0, 0.9)]
    for name, metal, rough in spec:
        m = bpy.data.materials.new(name)
        m.use_nodes = True
        nt = m.node_tree
        bsdf = nt.nodes["Principled BSDF"]
        attr = nt.nodes.new("ShaderNodeVertexColor")
        attr.layer_name = "Col"
        nt.links.new(attr.outputs["Color"], bsdf.inputs["Base Color"])
        bsdf.inputs["Metallic"].default_value = metal
        bsdf.inputs["Roughness"].default_value = rough
        if name == "Hole":
            bsdf.inputs["Specular IOR Level"].default_value = 0.0
        if name == "Lens":
            bsdf.inputs["Emission Color"].default_value = (0.25, 0.75, 1.0, 1.0)
            bsdf.inputs["Emission Strength"].default_value = 1.5
        mats.append(m)
    return mats


def build(name, soup, mats, mirror=False):
    verts, faces, cols, slots = [], [], [], []
    for t in range(len(soup) // 3):
        tri = soup[t * 3:t * 3 + 3]
        base = len(verts)
        for v in tri:
            x, y, z = v[0], v[1], v[2]
            verts.append((-x if mirror else x, -z, y))
        # Godot's clockwise front faces -> Blender's anticlockwise (a mirror flips it back)
        faces.append((base, base + 1, base + 2) if mirror else (base, base + 2, base + 1))
        cols.append([tuple(srgb_to_lin(c) for c in v[3:6]) + (1.0,) for v in tri])
        slots.append(FIN_SLOT.get(int(round(tri[0][7])), 0))
    me = bpy.data.meshes.new(name)
    me.from_pydata(verts, [], faces)
    me.update()
    ca = me.color_attributes.new("Col", "FLOAT_COLOR", "CORNER")
    for poly in me.polygons:
        fc = cols[poly.index] if not mirror else cols[poly.index]
        order = [0, 1, 2] if mirror else [0, 2, 1]
        for k, li in enumerate(poly.loop_indices):
            ca.data[li].color = fc[order[k]]
        poly.material_index = slots[poly.index]
        poly.use_smooth = False
    for m in mats:
        me.materials.append(m)
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def clear():
    for ob in list(bpy.data.objects):
        bpy.data.objects.remove(ob, do_unlink=True)
    for me in list(bpy.data.meshes):
        bpy.data.meshes.remove(me)


def setup_scene():
    sc = bpy.context.scene
    try:
        sc.render.engine = "BLENDER_EEVEE"
    except TypeError:
        sc.render.engine = "BLENDER_EEVEE_NEXT"
    sc.render.film_transparent = False
    sc.view_settings.view_transform = "Standard"
    w = sc.world or bpy.data.worlds.new("W")
    sc.world = w
    w.use_nodes = True
    bg = w.node_tree.nodes["Background"]
    bg.inputs["Color"].default_value = (0.28, 0.31, 0.35, 1)
    bg.inputs["Strength"].default_value = 0.9
    for nm, rot, en in [("Key", (50, 10, 35), 3.2), ("Fill", (60, 0, -140), 1.1), ("Rim", (-30, 0, 180), 1.6)]:
        ld = bpy.data.lights.new(nm, "SUN")
        ld.energy = en
        lo = bpy.data.objects.new(nm, ld)
        lo.rotation_euler = [math.radians(a) for a in rot]
        sc.collection.objects.link(lo)
    cam_d = bpy.data.cameras.new("Cam")
    cam = bpy.data.objects.new("Cam", cam_d)
    sc.collection.objects.link(cam)
    sc.camera = cam
    return cam


def look(cam, eye, target, lens=50.0, ortho=0.0):
    cam.location = Vector(eye)
    d = Vector(target) - Vector(eye)
    cam.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()
    cam.data.type = "ORTHO" if ortho > 0 else "PERSP"
    if ortho > 0:
        cam.data.ortho_scale = ortho
    cam.data.lens = lens
    cam.data.clip_end = 2000


def shot(path, w, h):
    sc = bpy.context.scene
    sc.render.resolution_x = w
    sc.render.resolution_y = h
    sc.render.filepath = path
    bpy.ops.render.render(write_still=True)


mats = None
for t in TYPES:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    cam = setup_scene()
    mats = make_mats()
    gun = build(t + "_gun", load(os.path.join(DUMP, t + "_gun.bin")), mats)
    # Blender frame: x right (the gun's outer side for the right hand), +y forward (Godot -z), z up.
    # Side: from the right (outer) side, ortho on the whole gun; muzzle to the right of frame.
    look(cam, (40, 3.0, 1.0), (0, 3.0, 1.0), ortho=16.5)
    shot(os.path.join(PNG, t + "_side.png"), 900, 380)
    look(cam, (13.5, 16.5, 8.5), (0, 3.6, 0.9), lens=60)
    shot(os.path.join(PNG, t + "_34.png"), 900, 560)
    look(cam, (-11.5, -9.0, 7.0), (0.3, 2.5, 0.6), lens=55)
    shot(os.path.join(PNG, t + "_rear.png"), 900, 560)
    # First person: both guns from the cockpit (fp_arms: the right hand at (6, -4.8, -7.5) from
    # the sensor, the left its mirror), looking ahead, a touch down.
    gl = build(t + "_gun_left", load(os.path.join(DUMP, t + "_gun.bin")), mats, mirror=True)
    gun.location = (6.0, 7.5, -4.8)
    gl.location = (-6.0, 7.5, -4.8)
    look(cam, (0, 0, 0), (0, 30, -5.5), lens=16)
    shot(os.path.join(PNG, t + "_fp.png"), 960, 540)
    gun.location = (0, 0, 0)
    bpy.data.objects.remove(gl, do_unlink=True)
    # Held: the TSF (model frame, metres) with the guns in its hands, off to one side.
    mp = os.path.join(DUMP, t + "_mech.bin")
    if os.path.exists(mp):
        mech = build(t + "_tsf", load(mp), mats)
        mech.location = (30, 0, 0)
        gun.hide_render = True
        look(cam, (30 + 19.0, 24.0, 15.0), (30 + 2.2, 5.5, 11.0), lens=50)
        shot(os.path.join(PNG, t + "_held.png"), 700, 700)
        look(cam, (30 + 4.0, -12.0, 17.0), (30 + 2.0, 6.0, 11.0), lens=32)
        shot(os.path.join(PNG, t + "_held_rear.png"), 700, 700)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(BLEND, "type18a_%s.blend" % t), compress=True)
print("RENDER DONE")
