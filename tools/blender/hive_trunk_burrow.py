"""THE HIVE'S TRUNK, the small openings (the Developer 2026-11-06: "add in smaller openings that beta can appear from (e.g. tanks)"): a burrow
the Tank-class and the Warrior-class come out of, too small for a machine. Hard, dry, broken rock round a black throat, no goo. It stands
proud of a wall, because the walls have nothing behind them to cut a real hole into: the rim hides the join and the throat is a dark funnel.

  blender -b --factory-startup --python tools/blender/hive_trunk_burrow.py -- [render=PATH]

Out: assets/hive/trunk/hive_trunk_burrow.glb (burrow_lod0 / burrow_lod1: rim textured from the trunk's own rock, throat a second, untextured
surface). Origin at the middle of the mouth, on the wall's surface; +Y up, +Z out of the wall (Godot's axes after export).
"""
import math
import os
import random
import sys

import bpy
from mathutils import Vector

ARGS = dict(a.split("=", 1) for a in (sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []))
OUT = "assets/hive/trunk/hive_trunk_burrow.glb"
TEX = "assets/hive/trunk/hive_trunk_kit_Image_0.jpg"
MOUTH = 9.0  # m: the throat's radius (room for a Tank-class; a machine can't get in)


def lump(seed, a, k):
    """Broken, angular: the sum of a few hard-edged waves round the ring."""
    r = random.Random(seed)
    v = 0.0
    for f in (3, 5, 8, 13):
        p = r.uniform(0, math.tau)
        v += (abs(math.sin(a * f * 0.5 + p)) * 2.0 - 1.0) * k / f * 3.0
    return v


def build(name, n_ang, seed):
    # rings: (radius, height out of the wall, how rough). Inside to out: the throat's depth, the lip, the rim's top, its back into the wall
    rings = [(MOUTH * 0.5, 0.5, 0.05), (MOUTH * 0.85, 1.0, 0.1), (MOUTH, 3.2, 0.35), (MOUTH + 1.6, 4.6, 0.45), (MOUTH + 4.0, 3.8, 0.55), (MOUTH + 7.0, 1.6, 0.6), (MOUTH + 9.5, -2.5, 0.6), (MOUTH + 10.5, -10.0, 0.4)]
    rng = random.Random(seed + 1)
    verts, faces, mats = [], [], []
    for ri, (rad, h, rough) in enumerate(rings):
        for k in range(n_ang):
            a = k / n_ang * math.tau + (0.5 / n_ang * math.tau if ri % 2 else 0.0)
            r = rad + lump(seed + ri // 2, a, rough) + rng.uniform(-0.25, 0.25) * rough
            z = h + lump(seed + 40 + ri // 3, a, rough * 0.7) + rng.uniform(-0.2, 0.2) * rough
            verts.append((r * math.cos(a), -z, r * math.sin(a)))  # (x, -out of the wall, up): the glTF export turns -Y to +Z, Z to +Y
    for ri in range(len(rings) - 1):
        for k in range(n_ang):
            k2 = (k + 1) % n_ang
            a, b, c, d = ri * n_ang + k, ri * n_ang + k2, (ri + 1) * n_ang + k2, (ri + 1) * n_ang + k
            if (k + ri) % 2:
                faces += [(a, b, c), (a, c, d)]
            else:
                faces += [(a, b, d), (b, c, d)]
            mats += [0 if ri < 2 else 1] * 2
    # the throat's black bottom
    c0 = len(verts)
    verts.append((0.0, -0.2, 0.0))
    for k in range(n_ang):
        faces.append((c0, (k + 1) % n_ang, k))
        mats.append(0)
    me = bpy.data.meshes.new(name)
    me.from_pydata(verts, [], faces)
    me.update()
    o = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(o)
    # (faces point out of the wall, towards the viewer: -Y here)
    for p in me.polygons:
        p.use_smooth = False
        p.material_index = mats[p.index]
    me.update()
    for p in me.polygons:
        if p.normal.y > 0.2 and p.center.y < 2.0 and Vector((p.center.x, p.center.z)).length > MOUTH + 3:
            p.flip()
    uv = me.uv_layers.new(name="UVMap")
    for lp in me.loops:
        co = me.vertices[lp.vertex_index].co
        uv.data[lp.index].uv = (0.5 + co.x / 70.0, 0.5 + (co.z - co.y * 0.5) / 70.0)
    return o


def materials():
    th = bpy.data.materials.new("burrow_throat")
    th.use_nodes = True
    th.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.0, 0.0, 0.0, 1.0)
    rk = bpy.data.materials.new("burrow_rock")
    rk.use_nodes = True
    n = rk.node_tree.nodes.new("ShaderNodeTexImage")
    img = bpy.data.images.load(os.path.abspath(TEX))
    img.scale(512, 512)
    img.pack()
    n.image = img
    rk.node_tree.links.new(n.outputs["Color"], rk.node_tree.nodes["Principled BSDF"].inputs["Base Color"])
    return th, rk


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    th, rk = materials()
    objs = []
    for name, n_ang in (("burrow_lod0", 40), ("burrow_lod1", 14)):
        o = build(name, n_ang, 7)
        o.data.materials.append(th)
        o.data.materials.append(rk)
        objs.append(o)
        print(name, len(o.data.polygons), "tris")
    for o in objs:
        o.select_set(True)
    bpy.ops.export_scene.gltf(filepath=os.path.abspath(OUT), use_selection=True, export_format="GLB", export_image_format="JPEG", export_yup=True)
    if "render" in ARGS:
        objs[1].hide_render = True
        cam = bpy.data.cameras.new("c")
        co = bpy.data.objects.new("c", cam)
        bpy.context.collection.objects.link(co)
        co.location = (16, -46, 16)
        co.rotation_euler = (Vector((0, 0, 0)) - co.location).to_track_quat("-Z", "Y").to_euler()
        bpy.context.scene.camera = co
        lamp = bpy.data.lights.new("l", "POINT")
        lamp.energy = 90000
        lo = bpy.data.objects.new("l", lamp)
        bpy.context.collection.objects.link(lo)
        lo.location = (-20, -40, 30)
        bpy.context.scene.render.resolution_x = 900
        bpy.context.scene.render.resolution_y = 700
        bpy.context.scene.render.filepath = os.path.abspath(ARGS["render"])
        bpy.ops.render.render(write_still=True)


main()
