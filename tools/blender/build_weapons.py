"""Builds the game's guns from scratch in Blender, each as one low-poly mesh with one shared
material (colours baked into the vertices) and named marker points the game reads:

  Stock  - where the gun sits against the shoulder (the gun's origin in the hands)
  Grip   - where the right hand holds it
  Fore   - where the left hand holds it
  Muzzle - where bullets and the muzzle flash come out

  blender -b --python tools/blender/build_weapons.py -- [--only rifle]

The barrel points along Blender's -Y (forward in the exported glTF / Godot +Z), up is +Z.
Output: assets/weapons/<name>.glb
"""
import math
import os
import sys

import bmesh
import bpy
from mathutils import Vector

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT_DIR = os.path.join(ROOT, "assets", "weapons")

GUNMETAL = (0.13, 0.13, 0.15)
DARK = (0.05, 0.05, 0.06)
STEEL = (0.42, 0.43, 0.46)
RED = (0.6, 0.06, 0.05)
BRASS = (0.62, 0.45, 0.16)
WOOD = (0.32, 0.17, 0.08)


class Gun:
    def __init__(self):
        self.bm = bmesh.new()
        self.color = self.bm.loops.layers.float_color.new("Col")
        self.markers = {}

    def _faces(self, verts, quads, color, smooth=False):
        for q in quads:
            try:
                f = self.bm.faces.new([verts[i] for i in q])
            except ValueError:
                continue
            f.smooth = smooth
            for loop in f.loops:
                loop[self.color] = (*color, 1.0)

    def box(self, center, size, color, slant=0.0):
        """A box; slant leans its bottom face forward (-Y) by that many metres (grips, mags)."""
        c, h = Vector(center), Vector(size) / 2
        vs = []
        for dx in (-1, 1):
            for dy in (-1, 1):
                for dz in (-1, 1):
                    shift = -slant if dz < 0 else 0.0
                    vs.append(self.bm.verts.new(c + Vector((dx * h.x, dy * h.y + shift, dz * h.z))))
        self._faces(vs, ((0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)), color)

    def tube(self, y0, y1, r, color, z=0.0, x=0.0, sides=10):
        """A cylinder along the barrel axis from y0 to y1 (forward is -Y)."""
        rings = []
        for y in (y0, y1):
            ring = []
            for i in range(sides):
                a = 2 * math.pi * i / sides
                ring.append(self.bm.verts.new((x + math.cos(a) * r, y, z + math.sin(a) * r)))
            rings.append(ring)
        quads = []
        verts = rings[0] + rings[1]
        for i in range(sides):
            j = (i + 1) % sides
            quads.append((i, j, sides + j, sides + i))
        self._faces(verts, quads, color, smooth=True)
        self._faces(verts, [tuple(range(sides - 1, -1, -1))], color)
        self._faces(verts, [tuple(range(sides, 2 * sides))], color)

    def mark(self, name, at):
        self.markers[name] = Vector(at)


def rifle():
    """RP-22: a compact military rifle in gunmetal with red accents."""
    g = Gun()
    g.box((0, -0.08, 0.02), (0.042, 0.16, 0.085), GUNMETAL)          # stock
    g.box((0, -0.005, 0.02), (0.046, 0.012, 0.1), DARK)              # butt pad
    g.box((0, -0.3, 0.035), (0.056, 0.28, 0.075), GUNMETAL)          # receiver
    g.box((0, -0.3, 0.076), (0.058, 0.2, 0.008), RED)                # red accent stripe
    g.box((0, -0.29, 0.088), (0.02, 0.17, 0.014), DARK)              # top rail
    g.box((0, -0.27, 0.105), (0.03, 0.06, 0.03), DARK)               # sight
    g.box((0, -0.215, -0.045), (0.034, 0.045, 0.1), DARK, slant=0.03)  # pistol grip
    g.box((0, -0.36, -0.06), (0.04, 0.06, 0.13), DARK, slant=-0.04)  # curved magazine
    g.box((0, -0.53, 0.035), (0.05, 0.2, 0.06), GUNMETAL)            # handguard
    for k in range(4):
        g.box((0, -0.47 - k * 0.04, 0.066), (0.052, 0.015, 0.006), DARK)  # vents
    g.tube(-0.62, -0.78, 0.011, STEEL, z=0.035)                      # barrel
    g.tube(-0.75, -0.8, 0.019, DARK, z=0.035)                        # muzzle brake
    g.mark("Stock", (0, 0.0, 0.03))
    g.mark("Grip", (0, -0.22, -0.035))
    g.mark("Fore", (0, -0.53, 0.0))
    g.mark("Muzzle", (0, -0.81, 0.035))
    return g


def shotgun():
    """SG-A1: a pump-action combat shotgun, wood furniture."""
    g = Gun()
    g.box((0, -0.08, 0.015), (0.04, 0.16, 0.08), WOOD)               # stock
    g.box((0, -0.005, 0.015), (0.044, 0.012, 0.09), DARK)            # butt pad
    g.box((0, -0.25, 0.03), (0.05, 0.2, 0.07), GUNMETAL)             # receiver
    g.box((0, -0.25, 0.066), (0.052, 0.14, 0.006), RED)              # accent
    g.box((0, -0.19, -0.04), (0.034, 0.04, 0.09), WOOD, slant=0.03)  # grip
    g.tube(-0.35, -0.72, 0.016, STEEL, z=0.045)                      # barrel
    g.tube(-0.35, -0.66, 0.014, DARK, z=0.012)                       # magazine tube
    g.tube(-0.44, -0.58, 0.026, WOOD, z=0.02)                        # pump
    for k in range(5):
        g.tube(-0.455 - k * 0.025, -0.462 - k * 0.025, 0.028, DARK, z=0.02)  # grip rings
    g.mark("Stock", (0, 0.0, 0.025))
    g.mark("Grip", (0, -0.19, -0.03))
    g.mark("Fore", (0, -0.51, -0.005))
    g.mark("Muzzle", (0, -0.73, 0.045))
    return g


def pistol():
    """A heavy service pistol for Reginald."""
    g = Gun()
    g.box((0, -0.09, 0.03), (0.032, 0.19, 0.035), STEEL)             # slide
    g.box((0, -0.09, 0.006), (0.03, 0.16, 0.02), GUNMETAL)           # frame
    g.box((0, -0.04, -0.045), (0.03, 0.04, 0.09), WOOD, slant=0.02)  # grip
    g.box((0, -0.075, -0.012), (0.006, 0.03, 0.02), DARK)            # trigger guard
    g.tube(-0.18, -0.2, 0.008, DARK, z=0.03)                         # muzzle
    g.mark("Stock", (0, 0.0, 0.0))
    g.mark("Grip", (0, -0.045, -0.03))
    g.mark("Fore", (0, -0.03, -0.045))
    g.mark("Muzzle", (0, -0.2, 0.03))
    return g


def export(name, g):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    mesh = bpy.data.meshes.new(name)
    g.bm.to_mesh(mesh)
    g.bm.free()
    m = bpy.data.materials.new("gun")
    m.use_nodes = True
    bsdf = m.node_tree.nodes.get("Principled BSDF")
    attr = m.node_tree.nodes.new("ShaderNodeVertexColor")
    attr.layer_name = "Col"
    m.node_tree.links.new(attr.outputs["Color"], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 0.42
    bsdf.inputs["Metallic"].default_value = 0.55
    mesh.materials.append(m)
    ob = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(ob)
    for mark, at in g.markers.items():
        e = bpy.data.objects.new(mark, None)
        e.location = at
        e.empty_display_size = 0.02
        bpy.context.scene.collection.objects.link(e)
        e.parent = ob
    os.makedirs(OUT_DIR, exist_ok=True)
    out = os.path.join(OUT_DIR, f"{name}.glb")
    bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", export_yup=True)
    print(f"[weapon] {name}: {len(mesh.polygons)} faces, markers {', '.join(g.markers)} -> {out}", flush=True)


only = None
if "--" in sys.argv:
    for a in sys.argv[sys.argv.index("--") + 1:]:
        if a.startswith("--only="):
            only = a[7:].split(",")
for name, make in (("rifle", rifle), ("shotgun", shotgun), ("pistol", pistol)):
    if only is None or name in only:
        export(name, make())
