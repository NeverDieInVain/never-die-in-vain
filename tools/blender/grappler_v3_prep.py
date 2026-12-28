"""Grappler v3 step 1: the Meshy 'Crustacean Nightmare' (models-inbox/grappler, the Developer
2026-10-15: "copy the meshy one ... or mod the meshy one down to managable triangles") normalised
into the game's frame, and measured.

  blender -b --python tools/blender/grappler_v3_prep.py -- <meshy.fbx> <out_dir>

Imports the FBX, applies its transforms, faces it down Blender -Y (Godot -z), stands it on the
ground centred on x / z, scales it so the bulb's top is HEIGHT, and saves
models-inbox/grappler/grappler_v3_src.blend (1.2M tris: git-ignored, like the rest of
models-inbox). Renders orthographic front / side / top / back views with a 1 m / 5 m grid (Godot
metres) into out_dir so the joints can be measured, and prints a coarse occupancy profile.
"""
import math
import os
import sys

import bpy
import bmesh
from mathutils import Vector

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
SRC_BLEND = os.path.join(ROOT, "models-inbox", "grappler", "grappler_v3_src.blend")
HEIGHT = 16.7  # (v2's bulb top in idle, measured: grappler_meshy_showcase.py)
# Meshy made it turned off-axis: the yaw (deg about Blender Z) and the mirror plane (x, m, after
# scaling) that make it most nearly mirror-symmetric (searched: 0.59 m mean mirror miss)
YAW = 13.5
MIRROR_X = 0.25


def grid(size=60, step=1.0):
    """Grid lines on the ground and on the x=0 / z=0 planes behind the model (thin boxes)."""
    bm = bmesh.new()
    n = int(size / step)
    for i in range(-n, n + 1):
        v = i * step
        w = 0.05 if i % 5 else 0.14
        for a, b in (((v, -size, 0), (v, size, 0)), ((-size, v, 0), (size, v, 0))):
            mid = Vector(a).lerp(Vector(b), 0.5)
            dims = Vector((abs(b[0] - a[0]) + w, abs(b[1] - a[1]) + w, 0.01))
            bmesh.ops.create_cube(bm, size=1.0, matrix=__import__("mathutils").Matrix.Translation(mid) @ __import__("mathutils").Matrix.Diagonal((*dims, 1)))
    me = bpy.data.meshes.new("grid")
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new("grid", me)
    bpy.context.scene.collection.objects.link(ob)
    m = bpy.data.materials.new("gridm")
    m.use_nodes = True
    m.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.1, 0.3, 0.9, 1)
    me.materials.append(m)
    return ob


def main():
    argv = sys.argv[sys.argv.index("--") + 1:]
    fbx, out_dir = argv[0], argv[1]
    os.makedirs(out_dir, exist_ok=True)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.fbx(filepath=fbx)
    ob = [o for o in bpy.data.objects if o.type == 'MESH'][0]
    ob.name = "MeshySrc"
    bpy.context.view_layer.objects.active = ob
    ob.select_set(True)
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    me = ob.data
    co = [v.co for v in me.vertices]
    lo = Vector((min(c.x for c in co), min(c.y for c in co), min(c.z for c in co)))
    hi = Vector((max(c.x for c in co), max(c.y for c in co), max(c.z for c in co)))
    s = HEIGHT / (hi.z - lo.z)
    off = Vector(((lo.x + hi.x) * 0.5, (lo.y + hi.y) * 0.5, lo.z))
    for v in me.vertices:
        v.co = (v.co - off) * s
    R = __import__("mathutils").Matrix.Rotation(math.radians(YAW), 3, 'Z')
    for v in me.vertices:
        v.co = R @ v.co
    co = [v.co for v in me.vertices]
    zc = (min(c.y for c in co) + max(c.y for c in co)) * 0.5
    for v in me.vertices:
        v.co = v.co - Vector((MIRROR_X, zc, 0.0))
    me.update()
    print("PREP scale %.3f dims (Blender x y z) %.2f %.2f %.2f tris %d" % (s, (hi.x - lo.x) * s, (hi.y - lo.y) * s, HEIGHT,
                                                                          sum(len(p.vertices) - 2 for p in me.polygons)))
    # coarse occupancy: per 1 m Godot-z slice (Blender y), the x extent and max height
    rows = {}
    for v in me.vertices:
        k = int(math.floor(v.co.y))
        r = rows.setdefault(k, [1e9, -1e9, -1e9, 0])
        r[0] = min(r[0], v.co.x)
        r[1] = max(r[1], v.co.x)
        r[2] = max(r[2], v.co.z)
        r[3] += 1
    for k in sorted(rows):
        r = rows[k]
        print("SLICE godot z %+3d: x %+6.1f .. %+6.1f top %5.1f n %d" % (k, r[0], r[1], r[2], r[3]))
    os.makedirs(os.path.dirname(SRC_BLEND), exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=SRC_BLEND)

    sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
    import vatlib
    from vatlib import G
    # (grid drawn over the renders afterwards: ortho 28 m over 1400 px = 50 px/m, centred on the target)
    cam = vatlib.setup_render((1400, 1400), bg=(0.95, 0.95, 0.95))
    sun = bpy.data.objects["Sun"]
    sun.data.energy = 4.0
    views = {
        "front": (G(0, 8, -80), G(0, 8, 0)),
        "side": (G(-80, 8, 0), G(0, 8, 0)),
        "back": (G(0, 8, 80), G(0, 8, 0)),
        "top": (G(0.001, 80, 0), G(0, 0, 0)),
    }
    for name, (eye, t) in views.items():
        vatlib.look_at(cam, eye, t, 40, ortho=28.0)
        vatlib.render_still(os.path.join(out_dir, "ortho_%s.png" % name))
    print("RENDERED ->", out_dir)


main()
