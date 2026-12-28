"""THE HIVE SUPERIOR (the Developer 2026-11-06, showing a frame of it: "this is what the superior looks like"): a huge smooth egg with a diamond
lattice, pale and glowing at its base, dark at its crown. Thin whip tentacles grow out of the crown in the game (scripts/hive_stinger.gd).
The lattice and the glow are the shader's (shaders/hive_superior.gdshader); here only the shape, its UVs and a cluster of eyes.

  blender -b --factory-startup --python tools/blender/hive_superior.py

Out: assets/hive/core/hive_superior.glb: superior_lod0, superior_lod1, superior_eyes. Origin on the floor at the middle, +Y up. Metres.
"""
import math
import os
import random

import bpy

OUT = "assets/hive/core/hive_superior.glb"
R = 418.0  # m: its widest (tools/gen_hive_trunk.py SUP_R)
H = 900.0  # m: its height over the floor; its foot's sunk below that (SUP_H)


def radius_at(t):
    """The egg's profile, 0 at the foot (still wide: it stands in the floor) to 1 at the crown."""
    return R * (1.0 - t ** 2.4) ** 0.62 * (0.82 + 0.18 * math.sin(min(1.0, t * 2.2) * math.pi * 0.5))


def egg(name, n_ang, n_up):
    verts, faces, uvs = [], [], []
    for j in range(n_up + 1):
        t = j / n_up
        for k in range(n_ang + 1):  # (the seam's verts doubled, for its UVs)
            a = k / n_ang * math.tau
            r = radius_at(t)
            verts.append((r * math.cos(a), r * math.sin(a), -30.0 + (H + 30.0) * t))
            uvs.append((k / n_ang, t))
    for j in range(n_up):
        for k in range(n_ang):
            a = j * (n_ang + 1) + k
            faces.append((a, a + 1, a + n_ang + 2, a + n_ang + 1))
    me = bpy.data.meshes.new(name)
    me.from_pydata(verts, [], faces)
    me.update()
    uv = me.uv_layers.new(name="UVMap")
    for lp in me.loops:
        uv.data[lp.index].uv = uvs[lp.vertex_index]
    for p in me.polygons:
        p.use_smooth = True
    o = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(o)
    return o


def eyes():
    """The cluster at one tentacle's tip: a dozen dull round eyes on a stalk's end. Origin at the stalk; along +Z in Blender (+Y in the game)."""
    rng = random.Random(4)
    objs = []
    bpy.ops.mesh.primitive_uv_sphere_add(segments=12, ring_count=8, radius=5.0, location=(0, 0, 8))
    objs.append(bpy.context.object)
    objs[-1].scale = (0.8, 0.8, 1.9)
    uv0 = objs[-1].data.uv_layers.active.data
    for lp in objs[-1].data.loops:
        uv0[lp.index].uv = (0.0, 1.0)  # (the stalk: all "back of the eye", dark)
    for i in range(12):
        a = rng.uniform(0, math.tau)
        z = rng.uniform(0, 18)
        rr = 4.0 * (1.0 - abs(z - 8.0) / 20.0)
        bpy.ops.mesh.primitive_uv_sphere_add(segments=14, ring_count=10, radius=rng.uniform(1.5, 2.6), location=(rr * math.cos(a), rr * math.sin(a), z))
        e = bpy.context.object
        out = (math.cos(a) * 0.9, math.sin(a) * 0.9, (z - 8.0) / 14.0)
        l = math.sqrt(sum(c * c for c in out))
        out = tuple(c / l for c in out)
        ud = e.data.uv_layers.active.data
        for lp in e.data.loops:
            co = e.data.vertices[lp.vertex_index].co
            cl = co.length or 1.0
            ud[lp.index].uv = (0.0, (1.0 - sum(co[c] * out[c] for c in range(3)) / cl) * 0.5)  # (v from the eye's middle, facing out; the shader's own: 1 - UV.y after glTF's flip)
        objs.append(e)
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    bpy.ops.object.join()
    o = bpy.context.object
    o.name = "superior_eyes"
    o.data.name = "superior_eyes"
    for p in o.data.polygons:
        p.use_smooth = True
    return o


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    objs = [egg("superior_lod0", 128, 80), egg("superior_lod1", 48, 28), eyes()]
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.ops.export_scene.gltf(filepath=os.path.abspath(OUT), use_selection=True, export_format="GLB", export_yup=True)
    print("superior", {o.name: len(o.data.polygons) for o in objs})


main()
