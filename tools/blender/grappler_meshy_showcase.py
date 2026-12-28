"""Showcase a Meshy Grappler candidate beside the in-game Grappler v2 (docs/art/beta/blender/grappler_v2.blend).

  blender -b --python tools/blender/grappler_meshy_showcase.py -- <meshy.fbx> <out_dir> [yaw_deg] [game.blend]

Opens grappler_v2.blend (idle pose), imports the Meshy FBX, scales it to the same height
(16.7 m, as the game model measures in idle), stands it on the ground 26 m to the game model's right, and renders
both together front / three-quarter / side / back / top, unarmed grey room. yaw_deg turns the
Meshy model if it was generated facing another way (our front is Blender -Y).
Prints the Meshy model's triangle count and dimensions.
"""
import math
import os
import sys

import bpy
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import vatlib  # noqa: E402
from vatlib import G  # noqa: E402

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
BLEND = os.path.join(ROOT, "docs", "art", "beta", "blender", "grappler_v2.blend")
HEIGHT = 16.7  # the game model measured in its idle pose (Swarm.KINDS h 15.6 + sway)
GAP = 26.0


def world_bounds(objs):
    lo = Vector((1e9, 1e9, 1e9))
    hi = Vector((-1e9, -1e9, -1e9))
    dg = bpy.context.evaluated_depsgraph_get()
    for o in objs:
        if o.type != 'MESH':
            continue
        ev = o.evaluated_get(dg)
        me = ev.to_mesh()
        for v in me.vertices:
            p = o.matrix_world @ v.co
            lo = Vector(map(min, lo, p))
            hi = Vector(map(max, hi, p))
        ev.to_mesh_clear()
    return lo, hi


def main():
    argv = sys.argv[sys.argv.index("--") + 1:]
    fbx, out_dir = argv[0], argv[1]
    yaw = float(argv[2]) if len(argv) > 2 else 0.0
    blend = argv[3] if len(argv) > 3 else BLEND  # (e.g. docs/art/beta/blender/grappler_v3.blend)
    os.makedirs(out_dir, exist_ok=True)
    bpy.ops.wm.open_mainfile(filepath=blend)
    arm = bpy.data.objects["GrapplerRig"]
    game = bpy.data.objects["Grappler"]
    for o in bpy.data.objects:
        if o.type == 'MESH' and o is not game and o.parent is not arm:
            o.hide_render = True
    idle = bpy.data.actions["G_idle"]
    vatlib.use_action(arm, idle)
    bpy.context.scene.frame_set(int(idle["vat_first"]))

    before = set(bpy.data.objects)
    bpy.ops.import_scene.fbx(filepath=fbx)
    new = [o for o in bpy.data.objects if o not in before]
    meshes = [o for o in new if o.type == 'MESH']
    tris = sum(sum(len(p.vertices) - 2 for p in o.data.polygons) for o in meshes)
    print("MESHY objects:", [(o.name, o.type) for o in new])
    root = bpy.data.objects.new("MeshyRoot", None)
    bpy.context.scene.collection.objects.link(root)
    for o in new:
        if o.parent is None:
            o.parent = root
    bpy.context.view_layer.update()
    lo, hi = world_bounds(meshes)
    size = hi - lo
    print("MESHY raw dims", tuple(round(c, 3) for c in size), "tris", tris)
    s = HEIGHT / size.z
    root.scale = (s, s, s)
    root.rotation_euler = (0, 0, math.radians(yaw))
    bpy.context.view_layer.update()
    lo, hi = world_bounds(meshes)
    c = (lo + hi) * 0.5
    root.location = Vector((GAP - c.x, -c.y, -lo.z))
    bpy.context.view_layer.update()
    glo, ghi = world_bounds([game])
    lo, hi = world_bounds(meshes)
    print("GAME dims (Godot x,y,z m)", tuple(round(c, 2) for c in vatlib.to_godot(ghi - glo)))
    print("MESHY scaled dims (Godot x,y,z m)", tuple(round(c, 2) for c in vatlib.to_godot(hi - lo)))

    cam = vatlib.setup_render((1600, 900), bg=(0.82, 0.82, 0.83))
    if "Ground" not in bpy.data.objects:
        bpy.ops.mesh.primitive_plane_add(size=800, location=(0, 0, 0))
        gp = bpy.context.active_object
        gp.name = "Ground"
        gm = bpy.data.materials.new("ground")
        gm.use_nodes = True
        gm.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.72, 0.72, 0.73, 1)
        gp.data.materials.append(gm)
    mx = GAP * 0.5
    tgt = G(mx, 7.0, 0.0)
    views = {
        "front": (G(mx, 9.0, -60), 40, tgt),
        "three_quarter": (G(mx - 40, 18, -48), 40, tgt),
        "side": (G(mx - 88, 9.0, 0.0), 40, tgt),
        "back": (G(mx, 12.0, 60), 40, tgt),
        "back_three_quarter": (G(mx + 42, 20, 46), 40, tgt),
        "top": (G(mx + 0.01, 80, 0.5), 40, G(mx, 0, 0.5)),
    }
    base = root.location.copy()
    for name, (eye, lens, t) in views.items():
        root.location = base
        if name == "side":
            # side by side on screen: the Meshy one beside, not behind, the game one
            root.location = base + Vector((-GAP, -GAP, 0))
            eye, t = G(-66, 9.0, -mx), G(0, 7.0, -mx)
        vatlib.look_at(cam, eye, t, lens)
        vatlib.render_still(os.path.join(out_dir, "%s.png" % name))
    print("RENDERED ->", out_dir)


main()
