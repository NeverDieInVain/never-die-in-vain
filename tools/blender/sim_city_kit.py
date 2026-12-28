# THE SIMULATOR'S MOCK CITY KIT (the new intro's 4 v 4, scripts/sim_city.gd; the Developer 2026-11-06: "a crude computer
# generated city"): three unit shapes, feet at 0, 1 m wide, deep and tall, scaled per block by the city; every face's UV runs
# 0..1 so shaders/sim_city.gdshader can draw its edges as wireframe. No materials: the shader does it all.
# blender -b -P tools/blender/sim_city_kit.py -> assets/sim/sim_city_kit.glb
import bpy, bmesh, os
ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "assets", "sim", "sim_city_kit.glb")
bpy.ops.wm.read_factory_settings(use_empty=True)


def quad(bm, uv, pts):
    f = bm.faces.new([bm.verts.new(p) for p in pts])
    for l, c in zip(f.loops, ((0, 0), (1, 0), (1, 1), (0, 1))):
        l[uv].uv = c


def prism(bm, uv, hx, hy, z0, z1):
    # (Blender Z up: the glTF export turns it to Godot's Y up)
    c = [(-hx, -hy), (hx, -hy), (hx, hy), (-hx, hy)]
    for i in range(4):
        a, b = c[i], c[(i + 1) % 4]
        quad(bm, uv, [(a[0], a[1], z0), (b[0], b[1], z0), (b[0], b[1], z1), (a[0], a[1], z1)])
    quad(bm, uv, [(c[i][0], c[i][1], z1) for i in range(4)])


def shape(name, build):
    me = bpy.data.meshes.new(name)
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("UVMap")
    build(bm, uv)
    bm.normal_update()
    bm.to_mesh(me)
    bm.free()
    bpy.context.scene.collection.objects.link(bpy.data.objects.new(name, me))


def box(bm, uv):
    prism(bm, uv, 0.5, 0.5, 0.0, 1.0)


def step(bm, uv):
    prism(bm, uv, 0.5, 0.5, 0.0, 0.55)
    prism(bm, uv, 0.36, 0.36, 0.55, 0.82)
    prism(bm, uv, 0.22, 0.22, 0.82, 1.0)


def wedge(bm, uv):
    # a slanted roof: the walls to two heights, closed by one sloped face
    a, b, c, d = (-0.5, -0.5), (0.5, -0.5), (0.5, 0.5), (-0.5, 0.5)
    lo, hi = 0.68, 1.0
    quad(bm, uv, [(*a, 0), (*b, 0), (*b, lo), (*a, lo)])
    quad(bm, uv, [(*c, 0), (*d, 0), (*d, hi), (*c, hi)])
    quad(bm, uv, [(*b, 0), (*c, 0), (*c, hi), (*b, lo)])
    quad(bm, uv, [(*d, 0), (*a, 0), (*a, lo), (*d, hi)])
    quad(bm, uv, [(*a, lo), (*b, lo), (*c, hi), (*d, hi)])


shape("box", box)
shape("step", step)
shape("wedge", wedge)
os.makedirs(os.path.dirname(OUT), exist_ok=True)
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", export_apply=True)
