"""THE SEAWALL's fleeing cars, more of them: Quaternius' "Lowpoly Cars" pack (CC0, OpenGameArt "lowpoly-cars", Car Pack.zip;
the Developer 2026-11-04: "download quatenrius cars pack and put a few in if cheap"), ~1.5-1.9k triangles a car.

Source (git-ignored download): models-inbox/quaternius_cars_dl/Car Pack/FBX/*.fbx and its palettes Car Pack/Blends/*.png
(32 x 32 swatches the bodies' UVs point into; the .blend files are never opened). Per car:
  1. imported, joined, its origin on the ground under its middle, its nose to Blender +y (Godot -z) (the end nearer the
     headlamps' swatch), scaled to the real car's length;
  2. each face toned by its palette swatch's ROLE (paint, trim, glass, lamp, white trim) with a street colour instead of
     the pack's cartoon ones (sky-blue paint, cyan glass): the paint per kind below, the rest dark glass, warm lamps,
     dark trim; the wheels a tyre's black;
  3. built as civ_cars_meshy.py's are: vertex colours only (shaders/ally_vehicle.gdshader), linear, flat faces with the
     mild top-lit shade, every UV on the army atlas's CLEAR cell; "<kind>_hull" (as it is) and "<kind>_hull_far"
     (collapse-decimated to FAR of it).

  blender -b --factory-startup --python tools/blender/civ_cars_quaternius.py [-- preview <dir>]

Out: assets/allies/civ_cars_q.glb (AllyMeshes loads it with civ_cars.glb); the kinds are in data/allies.json.
"""
import bpy
import bmesh
import math
import os
import sys
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import army_atlas_layout as A  # noqa: E402
import lowpoly_lib as L  # noqa: E402

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
SRC = os.path.join(ROOT, "models-inbox", "quaternius_cars_dl", "Car Pack")
OUT = os.path.join(ROOT, "assets", "allies", "civ_cars_q.glb")
CLEAR_UV = A.centre(A.CLEAR)
FAR = 0.45

# car: fbx, palette, real length (m), the palette's colours by role (sRGB 0-255; the nearest decides a face's role)
CARS = {
    "basic": ("BasicCar.fbx", "CarTexture.png", 4.4),
    "hatch": ("SimpleCarShort.fbx", "CarTexture.png", 3.9),
    "tall": ("SimpleCarHigh.fbx", "CarTexture.png", 3.9),
    "taxi": ("Taxi.fbx", "TaxiTexture.png", 4.5),
    "police": ("CopCar.fbx", "CopTexture.png", 4.6),
}
ROLES = {
    "CarTexture.png": {(94, 160, 242): "paint", (117, 112, 143): "trim", (90, 235, 235): "glass", (243, 230, 65): "lamp", (255, 255, 255): "white"},
    "TaxiTexture.png": {(223, 223, 217): "white", (41, 41, 29): "trim", (90, 235, 235): "glass", (232, 223, 115): "paint", (94, 160, 242): "lamp", (255, 255, 255): "white"},
    "CopTexture.png": {(94, 160, 242): "paint", (37, 30, 45): "trim", (90, 235, 235): "glass", (238, 45, 54): "beacon", (210, 210, 210): "white", (255, 255, 255): "white"},
}
# the street colours (sRGB 0-1)
TONES = {"trim": (0.16, 0.16, 0.17), "glass": (0.17, 0.21, 0.25), "lamp": (0.95, 0.9, 0.72), "white": (0.86, 0.86, 0.84),
         "beacon": (0.85, 0.12, 0.1), "tyre": (0.09, 0.09, 0.09)}
# kind: car, paint
KINDS = {
    "civ_qc_basic_w": ("basic", (0.86, 0.86, 0.83)),
    "civ_qc_basic_s": ("basic", (0.6, 0.62, 0.63)),
    "civ_qc_basic_n": ("basic", (0.14, 0.2, 0.36)),
    "civ_qc_hatch_r": ("hatch", (0.55, 0.12, 0.12)),
    "civ_qc_hatch_g": ("hatch", (0.36, 0.42, 0.36)),
    "civ_qc_tall_w": ("tall", (0.86, 0.86, 0.83)),
    "civ_qc_tall_b": ("tall", (0.3, 0.42, 0.55)),
    "civ_qc_taxi": ("taxi", (0.86, 0.72, 0.22)),
    "civ_qc_police": ("police", (0.1, 0.1, 0.12)),  # (black and white: the body's white panels stay white)
}


def shade(n):
    s = 0.86 + 0.14 * max(n.z, 0.0)
    if n.z < -0.5:
        s *= 0.72
    return s


def palette(name):
    img = bpy.data.images.load(os.path.join(SRC, "Blends", name))
    w, h = img.size
    px = list(img.pixels)
    return img, w, h, px


def role_at(pal, roles, u, v):
    img, w, h, px = pal
    x = min(max(int(u % 1.0 * w), 0), w - 1)
    y = min(max(int(v % 1.0 * h), 0), h - 1)
    i = (y * w + x) * 4
    c = (px[i] * 255.0, px[i + 1] * 255.0, px[i + 2] * 255.0)  # (the png's sRGB values as stored)
    best, bd = "paint", 1e9
    for rc, r in roles.items():
        d = sum((c[k] - rc[k]) ** 2 for k in range(3))
        if d < bd:
            best, bd = r, d
    return best


def load_car(car):
    fbx, pal_name, length = CARS[car]
    before = set(bpy.context.scene.objects)
    bpy.ops.import_scene.fbx(filepath=os.path.join(SRC, "FBX", fbx))
    obs = [o for o in bpy.context.scene.objects if o not in before and o.type == "MESH"]
    for o in bpy.context.scene.objects:
        if o not in before and o.type != "MESH":
            bpy.data.objects.remove(o)
    pal = palette(pal_name)
    roles = ROLES[pal_name]
    # (each face's role, before the join loses which object was a wheel)
    for o in obs:
        wheel = "wheel" in o.name.lower()
        me = o.data
        uvl = me.uv_layers.active
        lab = me.attributes.new("role", "INT", "FACE")
        names = ["paint", "trim", "glass", "lamp", "white", "beacon", "tyre"]
        for p in me.polygons:
            if wheel or uvl is None:
                r = "tyre"
            else:
                u = sum(uvl.data[li].uv[0] for li in p.loop_indices) / len(p.loop_indices)
                v = sum(uvl.data[li].uv[1] for li in p.loop_indices) / len(p.loop_indices)
                r = role_at(pal, roles, u, v)
            lab.data[p.index].value = names.index(r)
    for o in bpy.context.scene.objects:
        o.select_set(o in obs)
    bpy.context.view_layer.objects.active = obs[0]
    bpy.ops.object.join()
    ob = bpy.context.view_layer.objects.active
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    me = ob.data
    vs = [v.co for v in me.vertices]
    mn = Vector((min(v.x for v in vs), min(v.y for v in vs), min(v.z for v in vs)))
    mx = Vector((max(v.x for v in vs), max(v.y for v in vs), max(v.z for v in vs)))
    ctr = Vector(((mn.x + mx.x) * 0.5, (mn.y + mx.y) * 0.5, mn.z))
    k = length / (mx.y - mn.y)
    # the nose: the end the lamps are nearer
    lab = me.attributes["role"]
    ly = [me.polygons[i].center.y for i in range(len(me.polygons)) if lab.data[i].value == 3]
    flip = (sum(ly) / len(ly) if ly else 1.0) < ctr.y
    for v in me.vertices:
        p = (v.co - ctr) * k
        if flip:
            p = Vector((-p.x, -p.y, p.z))
        v.co = p
    me.update()
    return ob


def build(ob_src, kind, paint, far):
    names = ["paint", "trim", "glass", "lamp", "white", "beacon", "tyre"]
    me = ob_src.data.copy()
    name = kind + ("_hull_far" if far else "_hull")
    me.name = name
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    if far:
        dec = ob.modifiers.new("dec", "DECIMATE")
        dec.ratio = FAR
        bpy.context.view_layer.objects.active = ob
        for o in bpy.context.scene.objects:
            o.select_set(o == ob)
        bpy.ops.object.modifier_apply(modifier="dec")
    me = ob.data
    roles = [me.attributes["role"].data[i].value for i in range(len(me.polygons))]
    bm = bmesh.new()
    bm.from_mesh(me)
    for lay in list(bm.loops.layers.uv.values()):
        bm.loops.layers.uv.remove(lay)
    uvl = bm.loops.layers.uv.new("UVMap")
    col = bm.loops.layers.float_color.new("Col")
    bm.faces.ensure_lookup_table()
    for f in bm.faces:
        f.smooth = False
        r = names[roles[f.index]] if f.index < len(roles) else "paint"
        c = L.srgb(tuple(paint)) if r == "paint" else L.srgb(TONES[r])
        s = shade(f.normal)
        for lp in f.loops:
            lp[uvl].uv = (CLEAR_UV[0], 1.0 - CLEAR_UV[1])
            lp[col] = (c[0] * s, c[1] * s, c[2] * s, 1.0)
    bm.to_mesh(me)
    bm.free()
    if "role" in me.attributes:
        me.attributes.remove(me.attributes["role"])
    me.materials.clear()
    ca = me.color_attributes.get("Col")
    me.color_attributes.active_color = ca
    me.color_attributes.render_color_index = me.color_attributes.find("Col")
    return ob


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    built = []
    bpy.ops.wm.read_factory_settings(use_empty=True)
    srcs = {}
    for car in CARS:
        ob = load_car(car)
        me = ob.data.copy()
        me.use_fake_user = True
        srcs[car] = me
        bpy.data.objects.remove(ob)
    for o in list(bpy.context.scene.objects):
        bpy.data.objects.remove(o)
    for kind, (car, paint) in KINDS.items():
        src = bpy.data.objects.new("src_" + kind, srcs[car])
        bpy.context.scene.collection.objects.link(src)
        for far in (False, True):
            built.append(build(src, kind, paint, far))
        bpy.data.objects.remove(src)
    for o in bpy.context.scene.objects:
        o.select_set(o in built)
    bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", use_selection=True, export_apply=True, export_vertex_color="ACTIVE")
    for o in built:
        print("built", o.name, sum(len(p.vertices) - 2 for p in o.data.polygons), "tris")
    print("wrote", OUT)
    if len(argv) >= 2 and argv[0] == "preview":
        out = argv[1]
        os.makedirs(out, exist_ok=True)
        sc = bpy.context.scene
        sc.render.engine = "BLENDER_WORKBENCH"
        sc.display.shading.light = "STUDIO"
        sc.display.shading.color_type = "VERTEX"
        sc.render.resolution_x, sc.render.resolution_y = 640, 400
        cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
        sc.collection.objects.link(cam)
        sc.camera = cam
        for o in built:
            o.hide_render = True
        for o in built:
            if o.name.endswith("_far"):
                continue
            o.hide_render = False
            r = math.radians(35)
            cam.location = Vector((-math.sin(r) * 9.0, math.cos(r) * 9.0, 3.2))  # (front-left: Blender +y the nose)
            cam.rotation_euler = (Vector((0, 0, 0.7)) - cam.location).to_track_quat("-Z", "Y").to_euler()
            sc.render.filepath = os.path.join(out, o.name + ".png")
            bpy.ops.render.render(write_still=True)
            o.hide_render = True


main()
