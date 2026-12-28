"""THE SEAWALL's traffic lights at the expressway's junctions in Shiomi: Quaternius' "Street Pack" (CC0, OpenGameArt
"lowpoly-modular-street-pack", Street Pack by @Quaternius.zip; the Developer 2026-11-04: "downlkoad the quaternius city pack
and try the roads from that"). Its road tiles are a square board-game kit (raised kerb blocks, 90-degree tiles) that can't
lie on the terrain or meet the painted roads, so only its overhead-arm traffic light is used (~400 tris).

Source (git-ignored download): models-inbox/quaternius_streets_dl/Street Pack by @Quaternius/FBX/TrafficLight_2.fbx.
Joined; its origin at the pole's foot; scaled to a real one, 6.2 m to the arm; the arm to Godot -z (Blender +y), the
lamps facing Godot +z (the traffic coming up the street toward the junction). The pack's flat colours kept as materials
(5: grey, dark grey, the three lamps), the lamps a touch emissive.

  blender -b --factory-startup --python tools/blender/traffic_light_q.py

Out: assets/props/traffic_light_q.glb (Props._traffic_lights: one MultiMesh a surface for every junction).
"""
import bpy
import math
import os
from mathutils import Vector, Matrix

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
SRC = os.path.join(ROOT, "models-inbox", "quaternius_streets_dl", "Street Pack by @Quaternius", "FBX", "TrafficLight_2.fbx")
OUT = os.path.join(ROOT, "assets", "props", "traffic_light_q.glb")
HEIGHT = 6.2

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.fbx(filepath=SRC)
obs = [o for o in bpy.context.scene.objects if o.type == "MESH"]
for o in list(bpy.context.scene.objects):
    if o.type != "MESH":
        bpy.data.objects.remove(o)
for o in obs:
    o.select_set(True)
bpy.context.view_layer.objects.active = obs[0]
if len(obs) > 1:
    bpy.ops.object.join()
ob = bpy.context.view_layer.objects.active
ob.parent = None
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
me = ob.data
vs = [v.co.copy() for v in me.vertices]
zmin = min(v.z for v in vs)
zmax = max(v.z for v in vs)
low = [v for v in vs if v.z < zmin + 0.25 * (zmax - zmin)]
foot = Vector((sum(v.x for v in low) / len(low), sum(v.y for v in low) / len(low), zmin))
# the arm: the far end of the long horizontal axis from the pole
far = max(vs, key=lambda v: (v.x - foot.x) ** 2 + (v.y - foot.y) ** 2)
ang = math.atan2(far.x - foot.x, far.y - foot.y)  # (from +y)
k = HEIGHT / (zmax - zmin)
rot = Matrix.Rotation(ang, 4, "Z")  # (the arm to +y)
for v in me.vertices:
    v.co = rot @ ((v.co - foot) * k)
me.update()
# opaque (the FBX's materials come in with alpha 0: Godot cut every surface away), the lamps a touch emissive
for m in me.materials:
    if m:
        m.blend_method = "OPAQUE" if hasattr(m, "blend_method") else None
    if m and m.use_nodes:
        b = m.node_tree.nodes.get("Principled BSDF")
        if b is not None:
            for l in list(b.inputs["Alpha"].links):
                m.node_tree.links.remove(l)
            b.inputs["Alpha"].default_value = 1.0
            c = b.inputs["Base Color"].default_value
            b.inputs["Base Color"].default_value = (c[0], c[1], c[2], 1.0)
        if b is not None and any(t in m.name for t in ("Red", "Yellow", "Green")):
            b.inputs["Emission Color"].default_value = b.inputs["Base Color"].default_value
            b.inputs["Emission Strength"].default_value = 0.6
os.makedirs(os.path.dirname(OUT), exist_ok=True)
for o in bpy.context.scene.objects:
    o.select_set(o == ob)
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", use_selection=True, export_apply=True)
print("wrote", OUT, sum(len(p.vertices) - 2 for p in me.polygons), "tris", "arm", round((far - foot).length * k, 2), "m")
