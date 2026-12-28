"""THE HIVE'S RIBS (the Developer 2026-11-06: "polish the weak stuff"; the deep's walls were stretched tunnel rock): a bone arch following the trunk's own wall from floor
to floor, a pair of red-purple conduits running beside it and a blue seam behind it, in the look of art-inbox/hive-factory-machines-r5. Stood along the deep tunnels and
the caverns by tools/gen_hive_trunk.py, scaled with the bore.

  blender -b --factory-startup --python tools/blender/hive_trunk_ribs.py

Out: assets/hive/trunk/hive_trunk_ribs.glb: rib_lod0, rib_lod1. Origin on the floor at the bore's middle; x across, +Y up, z along. At scale 1 it fits a bore of the kit's standard size.
"""
import json
import math
import os
import random

import bpy
import numpy as np

KIT = json.load(open("assets/hive/trunk/hive_trunk_kit.json", encoding="utf8"))
OUT = "assets/hive/trunk/hive_trunk_ribs.glb"
PROF = KIT["prof"]
AXIS = -KIT["floor"]
TEX = 512


def wall_r(a):
    """The wall's reach from the axis at this angle off straight up (a >= 0)."""
    f = a / math.pi * (len(PROF) - 1)
    i = min(int(f), len(PROF) - 2)
    return PROF[i] + (PROF[i + 1] - PROF[i]) * (f - i)


def spine(n, inset, zoff=0.0):
    """Points up one side of the wall, over the crown and down the other, feet on the floor."""
    amax = 0.0
    while amax < math.pi * 0.98:
        if AXIS + wall_r(amax) * math.cos(amax) < 9.0:  # (its feet where the wall meets the floor: the floor's flat from there, and it mustn't run across it)
            break
        amax += 0.01
    pts = []
    for k in range(n + 1):
        a = -amax + 2.0 * amax * k / n
        r = wall_r(abs(a)) - inset
        pts.append((r * math.sin(a), zoff, AXIS + r * math.cos(a)))
    return pts


def tube(verts, faces, uvs, pts, radius, sides, urange, wob=0.0, seed=0):
    """A tube along pts in the x-z plane. radius(k, n) gives its size along it."""
    rng = random.Random(seed)
    n = len(pts) - 1
    base = len(verts)
    for k, p in enumerate(pts):
        q0 = pts[max(k - 1, 0)]
        q1 = pts[min(k + 1, n)]
        tx, tz = q1[0] - q0[0], q1[2] - q0[2]
        l = math.hypot(tx, tz) or 1.0
        nx, nz = -tz / l, tx / l  # across the spine, in its plane
        r = radius(k, n) * min(1.0, min(k, n - k) / 3.0 + 0.02)  # (closing to a point at each end: an open tube's end showed as a box)
        off = math.sin(k * 0.5 + seed) * wob
        for s in range(sides):
            ang = s / sides * math.tau
            c, d = math.cos(ang) * r, math.sin(ang) * r
            verts.append((p[0] + nx * (c + off), p[1] + d, p[2] + nz * (c + off)))
            uvs.append((urange[0] + (urange[1] - urange[0]) * (s / sides), (k / n * 6.0 + rng.random() * 0.01) % 1.0))
    for k in range(n):
        for s in range(sides):
            s2 = (s + 1) % sides
            a = base + k * sides
            faces.append((a + s, a + s2, a + sides + s2, a + sides + s))


def build(name, n, sides_rib, sides_pipe):
    verts, faces, uvs = [], [], []

    def rib_r(k, m):
        t = k / m
        foot = max(abs(t - 0.5) * 2.0 - 0.72, 0.0) / 0.28  # (swells at the feet)
        node = abs(math.sin(t * math.pi * 11.0)) ** 6  # (vertebra-like knots along it)
        return 3.4 + 3.2 * foot * foot + 1.5 * node - 0.5 * math.sin(t * 37.0)

    tube(verts, faces, uvs, spine(n, 1.5), rib_r, sides_rib, (0.0, 0.45), seed=1)
    for zo, seed in ((4.6, 2), (-4.6, 3)):
        tube(verts, faces, uvs, spine(n, 0.6, zo), lambda k, m: 1.5 + 0.35 * math.sin(k * 0.9 + seed), sides_pipe, (0.5, 0.75), wob=1.0, seed=seed)
    tube(verts, faces, uvs, spine(n, -0.6, 0.0), lambda k, m: 1.1, 4, (0.8, 0.98), seed=4)  # (the blue seam behind it, against the wall)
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


def texture():
    """Bone, red-purple, blue, side by side across u; the blue's what hive_machine.gdshader lights."""
    rng = np.random.default_rng(3)
    w = TEX
    def noise(s):
        small = rng.random((w // s + 2, w // s + 2))
        x = np.linspace(0, small.shape[0] - 1.001, w)
        i = x.astype(int)
        f = (x - i)[None, :]
        rows = small[:, i] * (1 - f) + small[:, i + 1] * f
        f2 = (x - i)[:, None]
        return rows[i, :] * (1 - f2) + rows[i + 1, :] * f2
    n = noise(32) * 0.5 + noise(8) * 0.3 + noise(2) * 0.2
    img = np.zeros((w, w, 4), np.float32)
    img[..., 3] = 1.0
    u = np.linspace(0, 1, w)[None, :]
    bone = np.stack([0.55 * (0.6 + 0.8 * n), 0.5 * (0.6 + 0.8 * n), 0.4 * (0.6 + 0.8 * n)], -1)
    purple = np.stack([0.17 * (0.6 + 0.8 * n), 0.07 * (0.6 + 0.8 * n), 0.11 * (0.6 + 0.8 * n)], -1)
    blue = np.stack([0.05 + 0 * n, 0.2 + 0 * n, 0.9 + 0 * n], -1)
    img[..., :3] = np.where(u[..., None] < 0.48, bone, np.where(u[..., None] < 0.78, purple, blue))
    im = bpy.data.images.new("hive_ribs", w, w)
    im.pixels.foreach_set(img.flatten())
    im.pack()
    mat = bpy.data.materials.new("rib")
    mat.use_nodes = True
    t = mat.node_tree.nodes.new("ShaderNodeTexImage")
    t.image = im
    mat.node_tree.links.new(t.outputs["Color"], mat.node_tree.nodes["Principled BSDF"].inputs["Base Color"])
    return mat


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    mat = texture()
    objs = [build("rib_lod0", 180, 10, 6), build("rib_lod1", 48, 6, 4)]
    for o in objs:
        o.data.materials.append(mat)
        o.select_set(True)
        print(o.name, sum(len(p.vertices) - 2 for p in o.data.polygons), "tris")
    bpy.ops.export_scene.gltf(filepath=os.path.abspath(OUT), use_selection=True, export_format="GLB", export_image_format="JPEG", export_yup=True)


if __name__ == "__main__" and not os.environ.get("HIVE_RIBS_IMPORTED"):
    main()
