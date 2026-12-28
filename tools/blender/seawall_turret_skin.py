"""THE SEAWALL's wall turrets, their skin (the Developer 2026-11-08: "give the defence turrets proper textures from gpt"): GPT's
seamless armour-steel tile (art-inbox/seawall-turret-steel-tile-20261108014052.png -> assets/seawall/turret_steel.png: naval grey
welded plates, rivets, light rust) box-projected over the turret tools/blender/seawall_kit.py made from Meshy's (its flat colours
replaced), one tile per TILE m. Run after seawall_kit.py (which writes wall_turret.glb plain):

    blender -b -P tools/blender/seawall_turret_skin.py
"""
import bpy
import bmesh
import os

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
GLB = os.path.join(ROOT, "assets", "seawall", "wall_turret.glb")
TEX = os.path.join(ROOT, "assets", "seawall", "turret_steel.png")
BARREL_TEX = os.path.join(ROOT, "assets", "seawall", "turret_barrel.png")  # (GPT's forged gunmetal, its grain along x: 2026-11-08 "the barrel needs a gun barrel texture separate to the turret mount")
TILE = 5.0
BARREL_TILE = 4.0  # m of barrel a tile


def is_barrel(c):
    """The gun: out past the mantlet along Blender -y (the glTF's sea side), thin, up at the trunnions."""
    return c.y < -3.6 and 6.9 < c.z < 8.8 and -0.6 < c.x < 1.4

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=GLB)
parts = [o for o in bpy.context.scene.objects if o.type == "MESH"]
for o in bpy.context.scene.objects:
    o.select_set(o in parts)
bpy.context.view_layer.objects.active = parts[0]
if len(parts) > 1:
    bpy.ops.object.join()
ob = bpy.context.view_layer.objects.active
ob.parent = None
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
me = ob.data
while me.uv_layers:
    me.uv_layers.remove(me.uv_layers[0])
me.uv_layers.new(name="UVMap")
bm = bmesh.new()
bm.from_mesh(me)
uv = bm.loops.layers.uv.active
import math
bfs = [f for f in bm.faces if is_barrel(f.calc_center_median())]
ax_x = sum(f.calc_center_median().x for f in bfs) / max(len(bfs), 1)
ax_z = sum(f.calc_center_median().z for f in bfs) / max(len(bfs), 1)
for f in bm.faces:
    if f in bfs:
        # (round the gun: u along it, v round it; the seam under it)
        f.material_index = 1
        for lp in f.loops:
            c = lp.vert.co
            a = math.atan2(c.x - ax_x, -(c.z - ax_z))
            r = math.hypot(c.x - ax_x, c.z - ax_z)
            lp[uv].uv = (-c.y / BARREL_TILE, a * max(r, 0.3) / BARREL_TILE)
        continue
    f.material_index = 0
    n = f.normal
    ax = max(range(3), key=lambda i: abs(n[i]))
    for lp in f.loops:
        c = lp.vert.co
        u, v = ((c.x, c.y) if ax == 2 else ((c.x, c.z) if ax == 1 else (c.y, c.z)))
        lp[uv].uv = (u / TILE, v / TILE)
bm.to_mesh(me)
bm.free()
m = bpy.data.materials.new("turret_steel")
m.use_nodes = True
b = m.node_tree.nodes["Principled BSDF"]
b.inputs["Roughness"].default_value = 0.72
b.inputs["Metallic"].default_value = 0.25
t = m.node_tree.nodes.new("ShaderNodeTexImage")
t.image = bpy.data.images.load(TEX)
m.node_tree.links.new(t.outputs["Color"], b.inputs["Base Color"])
mb = bpy.data.materials.new("turret_barrel")
mb.use_nodes = True
bb = mb.node_tree.nodes["Principled BSDF"]
bb.inputs["Roughness"].default_value = 0.5
bb.inputs["Metallic"].default_value = 0.45
tb = mb.node_tree.nodes.new("ShaderNodeTexImage")
tb.image = bpy.data.images.load(BARREL_TEX)
mb.node_tree.links.new(tb.outputs["Color"], bb.inputs["Base Color"])
idx = [p.material_index for p in me.polygons]
me.materials.clear()
me.materials.append(m)
me.materials.append(mb)
for p, k in zip(me.polygons, idx):
    p.material_index = k
    p.use_smooth = False
print("barrel faces", sum(idx), "axis", round(ax_x, 2), round(ax_z, 2))
for o in bpy.context.scene.objects:
    o.select_set(o == ob)
bpy.ops.export_scene.gltf(filepath=GLB, export_format="GLB", export_apply=True, use_selection=True)
print("wrote", GLB, len(me.polygons), "faces")
