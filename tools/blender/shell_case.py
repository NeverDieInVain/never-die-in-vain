"""Spent shell cases for the guns' ejection (RifleFx's pooled MultiMesh, the Developer 2026-10-16: "sell
firing these ridiculously huge guns"). One bottlenecked case, low poly (8 sides): the extractor rim and
groove at the base, the body, the shoulder, the neck. RifleFx scales it per calibre (36 mm, the 57 mm's
bigger, longer case) and gives it the hot brass material.

Godot axes: the case runs along +y from its base at y = -H/2 (centred on the origin, as a CylinderMesh
would be, so the tumbling and the at-rest pose work the same); radius 1 unit = the body.
Size: the body radius 0.09, 0.45 long overall (the old exaggerated cylinder's: a real 36 mm case would be
a speck at an 18 m machine's scale).

Run: blender -b --python tools/blender/shell_case.py
Out: assets/fx/shell_case.glb (object "shell_case").
"""
import bmesh
import bpy
import math
import os

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, "assets", "fx")
SIDES = 8
H = 0.45
# (y from the base, radius) up the case: rim, extractor groove, body, shoulder, neck, mouth
PROFILE = [(0.0, 0.094), (0.03, 0.094), (0.032, 0.076), (0.05, 0.076), (0.056, 0.09), (0.30, 0.088),
           (0.345, 0.062), (0.44, 0.06), (0.45, 0.06)]


def build():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    me = bpy.data.meshes.new("shell_case")
    bm = bmesh.new()
    rings = []
    for y, r in PROFILE:
        ring = []
        for k in range(SIDES):
            a = 2 * math.pi * (k + 0.5) / SIDES
            # Blender is z-up: build along z, the glTF exporter turns +z into Godot's +y
            ring.append(bm.verts.new((r * math.cos(a), r * math.sin(a), y - H / 2)))
        rings.append(ring)
    for i in range(len(rings) - 1):
        a, b = rings[i], rings[i + 1]
        for k in range(SIDES):
            bm.faces.new((a[k], a[(k + 1) % SIDES], b[(k + 1) % SIDES], b[k]))
    bm.faces.new(list(reversed(rings[0])))  # the base (primer end)
    bm.faces.new(rings[-1])  # the mouth (closed: never seen inside)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    for p in me.polygons:
        p.use_smooth = True
    ob = bpy.data.objects.new("shell_case", me)
    bpy.context.scene.collection.objects.link(ob)
    mat = bpy.data.materials.new("brass")
    mat.diffuse_color = (0.86, 0.64, 0.26, 1.0)
    me.materials.append(mat)
    os.makedirs(OUT, exist_ok=True)
    path = os.path.join(OUT, "shell_case.glb")
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=False, export_apply=True)
    print("wrote", path, len(me.vertices), "verts", len(me.polygons), "faces")


build()
