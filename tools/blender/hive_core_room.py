"""THE CORE'S CAVERN (the Developer 2026-11-06: "make the superior in a huge open cavern since this is beneath the base of the main spire of the hive (and gives the player open space to
fight)"): a round room, its walls rising into a dome that closes on the main shaft's mouth straight over the Superior. The floor is open: low roots run out across it from the
middle, nothing to stop a machine. Sizes shared with tools/gen_hive_trunk.py (CORE_R, CORE_H) and its "room" volume: wall at R, H of straight wall, a dome 0.32 R over that.

  blender -b --factory-startup --python tools/blender/hive_core_room.py

Out: assets/hive/core/hive_core_room.glb: core_room (the rock, with its floor), rib_core (the ribs and roots), core_throat (the shaft's black throat). Origin on the floor at the middle. Metres.
"""
import math
import os
import random
import sys

import bpy
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
os.environ["HIVE_RIBS_IMPORTED"] = "1"
from hive_trunk_ribs import texture  # the bone, red-purple and blue

R = 2200.0
H = 800.0
DOME = 0.32 * R
LIP = 420.0  # m: the shaft's mouth
PORT = 118.0  # m: a way in's hole in the wall (the main run's at -Y: Godot's +z after the turn the generator gives it)
# (every way in, from tools/gen_hive_trunk.py: degrees round the room, Blender's frame; 2026-11-11 the west and east ways too)
try:
    import json as _json
    PORTS = [math.radians(float(p_["deg"])) for p_ in _json.load(open(os.path.abspath("assets/hive/core/hive_core_ports.json"), encoding="utf8"))["ports"]]
except OSError:
    PORTS = [-math.pi / 2.0]
OUT = "assets/hive/core/hive_core_room.glb"
TEX = "assets/hive/trunk/hive_trunk_kit_Image_0.jpg"


def lump(a, h):
    """Broad plates: hard-edged waves, only ever a little off the room's true wall (the collision is that wall)."""
    v = 0.0
    for f, p, q in ((5, 0.3, 0.004), (9, 2.1, 0.009), (17, 4.0, 0.016), (31, 1.2, 0.03)):
        v += (abs(math.sin(a * f * 0.5 + p + h * q)) * 2.0 - 1.0) / f * 90.0
    return v


def wall_point(a, s):
    """s 0 at the wall's foot .. 1 at the shaft's lip, along the wall then the dome."""
    wall_share = 0.42
    if s < wall_share:
        r, y = R, H * s / wall_share
    else:
        u = (s - wall_share) / (1.0 - wall_share)
        dl = R + (LIP - R) * u
        r, y = dl, H + DOME * math.sqrt(max(0.0, 1.0 - (dl / R) ** 2))
    off = lump(a, y) * min(1.0, y / 60.0)
    return (r + off) * math.cos(a), (r + off) * math.sin(a), y


def room():
    na, ns, nf = 256, 64, 40
    verts, faces, uvs = [], [], []
    for j in range(ns + 1):
        for k in range(na + 1):
            a = k / na * math.tau
            verts.append(wall_point(a, j / ns))
            uvs.append((a * R / 420.0, j * 2.4 / ns * 3.0))
    for j in range(ns):
        for k in range(na):
            p = j * (na + 1) + k
            mid_a = (k + 0.5) / na * math.tau
            mx, my, _mz = wall_point(mid_a, (j + 0.5) / ns)
            _x, _y, mz = wall_point(mid_a, (j + 0.5) / ns)
            # (the way in: no wall across it)
            if mz < 240.0 and any(math.hypot(mx - R * math.cos(pa), my - R * math.sin(pa)) < PORT for pa in PORTS):
                continue
            faces.append((p, p + 1, p + na + 2, p + na + 1))
    base = len(verts)
    for j in range(nf + 1):
        rr = R * j / nf + 0.5
        for k in range(na + 1):
            a = k / na * math.tau
            verts.append((rr * math.cos(a), rr * math.sin(a), 0.0))
            uvs.append((rr * math.cos(a) / 420.0, rr * math.sin(a) / 420.0))
    for j in range(nf):
        for k in range(na):
            p = base + j * (na + 1) + k
            faces.append((p, p + na + 1, p + na + 2, p + 1))
    me = bpy.data.meshes.new("core_room")
    me.from_pydata(verts, [], faces)
    me.update()
    uv = me.uv_layers.new(name="UVMap")
    for lp in me.loops:
        uv.data[lp.index].uv = uvs[lp.vertex_index]
    o = bpy.data.objects.new("core_room", me)
    bpy.context.collection.objects.link(o)
    mat = bpy.data.materials.new("core_rock")
    mat.use_nodes = True
    t = mat.node_tree.nodes.new("ShaderNodeTexImage")
    img = bpy.data.images.load(os.path.abspath(TEX))
    img.scale(1024, 1024)
    img.pack()
    t.image = img
    mat.node_tree.links.new(t.outputs["Color"], mat.node_tree.nodes["Principled BSDF"].inputs["Base Color"])
    me.materials.append(mat)
    return o


def sweep(verts, faces, uvs, pts, radius, sides, urange):
    """A tube along any path; radius(k, n)."""
    n = len(pts) - 1
    base = len(verts)
    for k, p in enumerate(pts):
        q0, q1 = np.array(pts[max(k - 1, 0)], float), np.array(pts[min(k + 1, n)], float)
        t = q1 - q0
        t /= np.linalg.norm(t) or 1.0
        ref = np.array((0.0, 0.0, 1.0)) if abs(t[2]) < 0.9 else np.array((1.0, 0.0, 0.0))
        a = np.cross(t, ref)
        a /= np.linalg.norm(a)
        b = np.cross(t, a)
        r = radius(k, n)
        for s in range(sides):
            ang = s / sides * math.tau
            v = np.array(p, float) + a * math.cos(ang) * r + b * math.sin(ang) * r
            verts.append(tuple(v))
            uvs.append((urange[0] + (urange[1] - urange[0]) * s / sides, (k / n * 12.0) % 1.0))
    for k in range(n):
        for s in range(sides):
            s2 = (s + 1) % sides
            q = base + k * sides
            faces.append((q + s, q + s2, q + sides + s2, q + sides + s))


def ribs(mat):
    verts, faces, uvs = [], [], []
    rng = random.Random(6)
    n_ribs = 36
    for i in range(n_ribs):
        a = i / n_ribs * math.tau
        if any(abs(((a - pa + math.pi) % math.tau) - math.pi) < 0.1 for pa in PORTS):
            continue  # (a way in)
        pts = []
        for j in range(61):
            x, y, z = wall_point(a, j / 60.0)
            pull = 1.0 - 16.0 / max(math.hypot(x, y), 40.0)
            pts.append((x * pull, y * pull, z))

        def rib_r(k, m):
            t = k / m
            node = abs(math.sin(t * math.pi * 16.0)) ** 6
            return (24.0 + 26.0 * (1.0 - t) ** 3 + 9.0 * node) * min(1.0, min(k, m - k) / 2.0 + 0.1)

        sweep(verts, faces, uvs, pts, rib_r, 9, (0.0, 0.45))
        # (its conduit beside it, and the blue seam under it)
        pts2 = [(p[0] * 0.992 + math.cos(a + 1.57) * 42.0, p[1] * 0.992 + math.sin(a + 1.57) * 42.0, p[2]) for p in pts]
        sweep(verts, faces, uvs, pts2, lambda k, m: 11.0 * min(1.0, min(k, m - k) / 2.0 + 0.1), 6, (0.5, 0.75))
        pts3 = [(p[0] * 1.005, p[1] * 1.005, p[2]) for p in pts]
        sweep(verts, faces, uvs, pts3, lambda k, m: 7.0 * min(1.0, min(k, m - k) / 2.0 + 0.1), 4, (0.8, 0.98))
    # the roots: from under the Superior out across the floor, low, wandering, forking (no collision: a machine walks over them)
    n_roots = 22
    for i in range(n_roots):
        a0 = i / n_roots * math.tau + rng.uniform(-0.08, 0.08)
        far = rng.uniform(1100.0, 2050.0)
        wander = rng.uniform(0.1, 0.3)
        ph = rng.uniform(0, 6.28)
        pts = []
        for j in range(41):
            t = j / 40.0
            rr = 180.0 + (far - 180.0) * t
            a = a0 + wander * math.sin(t * 5.0 + ph) * t
            pts.append((rr * math.cos(a), rr * math.sin(a), 6.0 * (1.0 - t) + 1.0))

        def root_r(k, m):
            t = k / m
            collar = 1.6 if (k % 9) == 4 else 1.0
            return (16.0 * (1.0 - t) + 3.0) * collar

        sweep(verts, faces, uvs, pts, root_r, 7, (0.5, 0.75))
    me = bpy.data.meshes.new("rib_core")
    me.from_pydata(verts, [], faces)
    me.update()
    uv = me.uv_layers.new(name="UVMap")
    for lp in me.loops:
        uv.data[lp.index].uv = uvs[lp.vertex_index]
    for p in me.polygons:
        p.use_smooth = True
    me.materials.append(mat)
    o = bpy.data.objects.new("rib_core", me)
    bpy.context.collection.objects.link(o)
    return o


def throat():
    """Up the main shaft from the lip: black, and it goes on."""
    verts, faces = [], []
    n = 48
    top = H + DOME * math.sqrt(max(0.0, 1.0 - (LIP / R) ** 2))
    for j, (r, z) in enumerate(((LIP, top - 6.0), (LIP * 0.86, top + 500.0), (LIP * 0.5, top + 900.0))):
        for k in range(n):
            a = k / n * math.tau
            verts.append((r * math.cos(a), r * math.sin(a), z))
    for j in range(2):
        for k in range(n):
            k2 = (k + 1) % n
            faces.append((j * n + k, j * n + k2, (j + 1) * n + k2, (j + 1) * n + k))
    c = len(verts)
    verts.append((0.0, 0.0, top + 1000.0))
    for k in range(n):
        faces.append((2 * n + k, 2 * n + (k + 1) % n, c))
    me = bpy.data.meshes.new("core_throat")
    me.from_pydata(verts, [], faces)
    me.update()
    o = bpy.data.objects.new("core_throat", me)
    bpy.context.collection.objects.link(o)
    return o


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    mat = texture()
    objs = [room(), ribs(mat), throat()]
    for o in objs:
        o.select_set(True)
        print(o.name, sum(len(p.vertices) - 2 for p in o.data.polygons), "tris")
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=os.path.abspath(OUT), use_selection=True, export_format="GLB", export_image_format="JPEG", export_yup=True)


main()
