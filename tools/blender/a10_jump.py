"""The A-10's jump units (style "a10"; the Developer 2026-11-06: "do new chunky jump units to match" the kit photo,
art-inbox/a10/A10 kit photo.webp; "per lore ... its just for shifting its fat ass place to place"): a fat jet pod each side,
the intake forward. In MechModel's unit frame: the pivot at the pod's middle (it swings as every other model's units do),
exhaust along +z, the exit at z 3.28 (A10_NOZZLE). Run: blender -b --python tools/blender/a10_jump.py
Out: assets/tsf/a10/a10_jump.glb, a10_jump_plain.glb (the same: nothing to simplify).
"""
import bmesh
import bpy
import math
import os

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUTS = [os.path.join(ROOT, "assets", "tsf", "a10", n) for n in ("a10_jump.glb", "a10_jump_plain.glb")]
bpy.ops.wm.read_factory_settings(use_empty=True)
SIZE_K = 1.15  # (a10_torso.py's)
PIVOT_Z = 2.05  # the pod's middle, on the mount's pivot (the Developer 2026-11-07: "about halfway on the mount"); the exit at (4.9 - this) x SIZE_K
COL = {"lt": (0.82, 0.8, 0.74), "dk": (0.12, 0.15, 0.24), "fr": (0.2, 0.21, 0.23), "groove": (0.06, 0.06, 0.07), "slot": (0.03, 0.03, 0.04)}


def hull_to(data, pts, col):
    bm = bmesh.new()
    vs = [bm.verts.new((x * SIZE_K, -(z - PIVOT_Z) * SIZE_K, y * SIZE_K)) for (x, y, z) in pts]  # (Blender's frame; at the body's size)
    bmesh.ops.convex_hull(bm, input=vs)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    data.setdefault(col, []).append(bm)


def ngon(cx, cy, z, r, n=12):
    return [(cx + r * math.cos(2 * math.pi * (i + 0.5) / n), cy + r * math.sin(2 * math.pi * (i + 0.5) / n), z) for i in range(n)]


def box(x0, x1, y0, y1, z0, z1):
    return [(x, y, z) for x in (x0, x1) for y in (y0, y1) for z in (z0, z1)]


for name in ("unitl", "unitr"):
    d = {}
    # the nacelle: a deep intake lip at the socket end, a dark mouth with a spinner in it, a banded collar, the body tapering
    # to its nozzle (the Developer 2026-11-06: "remove the tail fin from them, make them wider and longer")
    hull_to(d, ngon(0, 0, -0.75, 1.18, 16) + ngon(0, 0, -0.4, 1.38, 16), "lt")
    hull_to(d, ngon(0, 0, -0.8, 0.88, 16) + ngon(0, 0, -0.76, 0.88, 16), "slot")
    hull_to(d, ngon(0, 0, -0.82, 0.1, 8) + ngon(0, 0, -0.35, 0.5, 10), "dk")
    hull_to(d, ngon(0, 0, -0.4, 1.38, 16) + ngon(0, 0, 0.75, 1.45, 16), "lt")
    hull_to(d, ngon(0, 0, 0.75, 1.33, 16) + ngon(0, 0, 0.9, 1.33, 16), "groove")
    hull_to(d, ngon(0, 0, 0.9, 1.45, 16) + ngon(0, 0, 2.3, 1.36, 16) + ngon(0, 0, 3.95, 0.86, 16), "lt")
    hull_to(d, ngon(0, 0, 3.9, 0.68, 12) + ngon(0, 0, 4.9, 0.56, 12), "fr")
    hull_to(d, ngon(0, 0, 4.72, 0.34, 10) + ngon(0, 0, 4.92, 0.5, 10), "groove")
    for col, bms in d.items():
        me = bpy.data.meshes.new("%s_%s" % (name, col))
        out = bmesh.new()
        for bm in bms:
            tmp = bpy.data.meshes.new("t")
            bm.to_mesh(tmp)
            out.from_mesh(tmp)
            bpy.data.meshes.remove(tmp)
            bm.free()
        bmesh.ops.triangulate(out, faces=out.faces[:])
        out.to_mesh(me)
        out.free()
        m = bpy.data.materials.new(col)
        m.diffuse_color = COL[col] + (1.0,)
        me.materials.append(m)
        bpy.context.scene.collection.objects.link(bpy.data.objects.new("%s_%s" % (name, col), me))
for p in OUTS:
    bpy.ops.export_scene.gltf(filepath=p, export_format="GLB", export_apply=True, export_normals=True, export_materials="NONE")
print("A10 JUMP", OUTS)
