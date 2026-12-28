"""Every Grappler-class we've made, side by side at true scale (the Developer, 2026-10-15: "show me
all grappler models we've done side by side"): each rendered alone with the same cameras, tiled by
the caller.

  godot --headless --path . -s tools/grappler_lineup_dump.gd -- <bins>      (G0 and v1: GDScript)
  blender -b --python tools/blender/grappler_lineup.py -- <bins> <out_dir>

  g0     2026-10-06  the first (crab claws; scripts/beta_meshes.gd before the redesign)
  v1     2026-10-09  the redesign (scythes, segmented abdomen, ovipositor, grimacing head)
  v2     2026-10-12  Blender, after the Developer's reference art (docs/art/beta/blender/grappler_v2.blend)
  v3     2026-10-15  the Meshy model cut down and textured (docs/art/beta/blender/grappler_v3.blend)
  meshy  the Meshy source itself (models-inbox/grappler, 1.2M tris)
Writes <out_dir>/<name>_<view>.png and prints each one's size and triangle count.
"""
import math
import os
import struct
import sys

import bpy
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import vatlib  # noqa: E402
from vatlib import G  # noqa: E402

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
BLENDS = {"v2": os.path.join(ROOT, "docs", "art", "beta", "blender", "grappler_v2.blend"),
          "v3": os.path.join(ROOT, "docs", "art", "beta", "blender", "grappler_v3.blend")}
FBX = os.path.join(ROOT, "models-inbox", "grappler", "unzipped", "Meshy_AI_Crustacean_Nightmare_1015155036_texture_fbx",
                   "Meshy_AI_Crustacean_Nightmare_1015155036_texture.fbx")
VIEWS = {"34": (G(-34, 15, -40), G(0, 7.5, 0)), "side": (G(-52, 9, 0), G(0, 7.5, 0)), "front": (G(0, 9, -52), G(0, 7.5, 0))}


def scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    cam = vatlib.setup_render((900, 700), bg=(0.82, 0.82, 0.83))
    bpy.ops.mesh.primitive_plane_add(size=600, location=(0, 0, 0))
    gp = bpy.context.active_object
    gp.name = "Ground"
    gm = bpy.data.materials.new("ground")
    gm.use_nodes = True
    gm.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.72, 0.72, 0.73, 1)
    gp.data.materials.append(gm)
    return cam


def bin_mesh(path, name):
    with open(path, "rb") as f:
        n = struct.unpack("<i", f.read(4))[0]
        data = struct.unpack("<%df" % (n * 7), f.read(n * 28))
    verts, cols = [], []
    for i in range(n):
        x, y, z, r, g, b, a = data[i * 7:i * 7 + 7]
        verts.append(G(x, y, z))
        cols.append((r, g, b, a))
    faces = [(i, i + 2, i + 1) for i in range(0, n, 3)]  # (the axis swap mirrors: wound back)
    me = bpy.data.meshes.new(name)
    me.from_pydata([tuple(v) for v in verts], [], faces)
    ca = me.color_attributes.new("Col", 'FLOAT_COLOR', 'POINT')
    ca.data.foreach_set("color", [c for col in cols for c in col])
    me.materials.append(vatlib.vertex_colour_material())
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    return [ob], n // 3


def blend_model(path):
    with bpy.data.libraries.load(path, link=False) as (src, dst):
        dst.objects = [n for n in src.objects if n in ("Grappler", "GrapplerRig")]
        dst.actions = [n for n in src.actions if n == "G_idle"]
    obs = [o for o in dst.objects if o is not None]
    for o in obs:
        bpy.context.scene.collection.objects.link(o)
    for im in bpy.data.images:
        im.alpha_mode = 'NONE'  # (the v3 texture's alpha is the game's wetness, not coverage)
    rig = [o for o in obs if o.type == 'ARMATURE'][0]
    act = dst.actions[0]
    vatlib.use_action(rig, act)
    bpy.context.scene.frame_set(int(act["vat_first"]))
    me = [o for o in obs if o.type == 'MESH'][0]
    return obs, sum(len(p.vertices) - 2 for p in me.data.polygons)


def meshy_model():
    bpy.ops.import_scene.fbx(filepath=FBX)
    ob = [o for o in bpy.context.scene.objects if o.type == 'MESH' and o.name not in ("Ground",)][-1]
    bpy.context.view_layer.objects.active = ob
    for o in bpy.context.scene.objects:
        o.select_set(o == ob)
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    me = ob.data
    co = [v.co.copy() for v in me.vertices]
    lo = Vector((min(c.x for c in co), min(c.y for c in co), min(c.z for c in co)))
    hi = Vector((max(c.x for c in co), max(c.y for c in co), max(c.z for c in co)))
    s = 16.7 / (hi.z - lo.z)
    R = Matrix.Rotation(math.radians(13.5), 3, 'Z')
    off = Vector(((lo.x + hi.x) * 0.5, (lo.y + hi.y) * 0.5, lo.z))
    for v in me.vertices:
        v.co = R @ ((v.co - off) * s)
    me.update()
    return [ob], sum(len(p.vertices) - 2 for p in me.polygons)


def dims(obs):
    dg = bpy.context.evaluated_depsgraph_get()
    lo = Vector((1e9,) * 3)
    hi = Vector((-1e9,) * 3)
    for o in obs:
        if o.type != 'MESH':
            continue
        ev = o.evaluated_get(dg)
        m = ev.to_mesh()
        for v in m.vertices:
            p = o.matrix_world @ v.co
            lo = Vector(map(min, lo, p))
            hi = Vector(map(max, hi, p))
        ev.to_mesh_clear()
    return vatlib.to_godot(hi - lo)


def main():
    argv = sys.argv[sys.argv.index("--") + 1:]
    bins, out = argv[0], argv[1]
    os.makedirs(out, exist_ok=True)
    for name in (argv[2].split(",") if len(argv) > 2 else ("g0", "v1", "v2", "v3", "meshy")):
        cam = scene()
        if name in ("g0", "v1"):
            obs, tris = bin_mesh(os.path.join(bins, name + ".bin"), name)
        elif name == "meshy":
            obs, tris = meshy_model()
        else:
            obs, tris = blend_model(BLENDS[name])
        d = dims(obs)
        print("LINEUP %s: %d tris, %.1f wide x %.1f tall x %.1f long (m)" % (name, tris, d[0], d[1], d[2]))
        for view, (eye, tgt) in VIEWS.items():
            vatlib.look_at(cam, eye, tgt, 40)
            vatlib.render_still(os.path.join(out, "%s_%s.png" % (name, view)))


main()
