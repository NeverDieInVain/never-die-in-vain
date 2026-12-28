"""THE SEAWALL's civil shelters (the Developer 2026-11-06: "have people move to various underground civil bunker/shelters where they wait"):
the head of a public shelter's stair: a low reinforced-concrete blockhouse with a sloped blast roof, a wide dark stairwell in its front with
hazard-striped jambs and a steel door folded back, a red lamp and a yellow sign (the Japanese for "shelter") over it, a vent stack on top.
The people walk into the dark of the stair; scripts/evac.gd places one per shelter point, its front (-z) toward the street.

    blender -b -P tools/blender/seawall_shelter.py

Godot axes (Blender y = -Godot z); origin on the ground at the middle. Writes assets/seawall/shelter.glb. Concrete from assets/seawall/concrete.png.
"""
import bpy
import bmesh
import os

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, "assets", "seawall", "shelter.glb")
TEX = os.path.join(ROOT, "assets", "seawall", "concrete.png")
FONT = "C:/Windows/Fonts/msgothic.ttc"

bpy.ops.wm.read_factory_settings(use_empty=True)


def mat(name, rgb, rough=0.85, emit=0.0, tex=None):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*rgb, 1.0)
    b.inputs["Roughness"].default_value = rough
    if emit > 0.0:
        b.inputs["Emission Color"].default_value = (*rgb, 1.0)
        b.inputs["Emission Strength"].default_value = emit
    if tex:
        t = m.node_tree.nodes.new("ShaderNodeTexImage")
        t.image = bpy.data.images.load(tex)
        m.node_tree.links.new(t.outputs["Color"], b.inputs["Base Color"])
    return m


conc = mat("concrete", (0.6, 0.6, 0.58), 0.95, tex=TEX)
dark = mat("dark", (0.012, 0.012, 0.016), 0.9)
steel = mat("steel", (0.2, 0.22, 0.2), 0.55)
haz = mat("hazard", (0.86, 0.66, 0.08), 0.7)
blk = mat("hazard_k", (0.03, 0.03, 0.03), 0.7)
red = mat("lamp", (1.0, 0.12, 0.08), 0.3, emit=7.0)
sign_m = mat("sign", (0.9, 0.72, 0.08), 0.6, emit=0.5)


def box(name, x0, x1, y0, y1, z0, z1, m, top_tilt=0.0):
    """Godot x, y up, z (Blender y = -z). top_tilt: the top's -z edge this much lower (a blast roof's slope)."""
    me = bpy.data.meshes.new(name)
    bm = bmesh.new()
    v = [(x0, z0, y0), (x1, z0, y0), (x1, z1, y0), (x0, z1, y0), (x0, z0, y1 - top_tilt), (x1, z0, y1 - top_tilt), (x1, z1, y1), (x0, z1, y1)]
    vs = [bm.verts.new((p[0], -p[1], p[2])) for p in v]
    for f in ((0, 1, 2, 3), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)):
        bm.faces.new([vs[i] for i in f])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    uv = bm.loops.layers.uv.new("UVMap")
    for fc in bm.faces:
        n = fc.normal
        ax = max(range(3), key=lambda i: abs(n[i]))
        for lp in fc.loops:
            c = lp.vert.co
            lp[uv].uv = ((c.x, c.y) if ax == 2 else ((c.x, c.z) if ax == 1 else (c.y, c.z)))
            lp[uv].uv = (lp[uv].uv[0] / 8.0, lp[uv].uv[1] / 8.0)
    bm.to_mesh(me)
    bm.free()
    me.materials.append(m)
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


W, D, H = 9.0, 7.0, 5.2  # half width, half depth, the back's height
DW = 5.2  # the stairwell's half width
box("back", -W, W, 0.0, H, 1.5, D, conc)
box("side_l", -W, -DW, 0.0, H, -D, 1.5, conc, 1.4)
box("side_r", DW, W, 0.0, H, -D, 1.5, conc, 1.4)
box("roof", -W - 0.6, W + 0.6, H - 0.9, H + 0.3, -D - 0.8, D + 0.4, conc, 1.4)
box("plinth", -W - 0.3, W + 0.3, 0.0, 0.5, -D - 0.3, D + 0.3, conc)
# The dark of the stair: going down, into the mountain of the town
box("well", -DW, DW, 0.03, H - 1.0, -D + 1.0, 1.5, dark)
for k in range(6):
    box("step%d" % k, -DW, DW, 0.0, 0.06 + (5 - k) * 0.03, -D - 0.2 + k * 0.5, -D + 0.3 + k * 0.5, steel)
# The doors folded back against the jambs, the hazard stripes round them
for sx in (-1.0, 1.0):
    box("door%d" % sx, sx * DW - 0.15 if sx > 0 else -DW - 0.05, sx * DW + 0.05 if sx > 0 else -DW + 0.15, 0.0, H - 1.5, -D - 2.4, -D, steel)
    for k in range(5):
        box("j%d_%d" % (sx, k), sx * DW - 0.25, sx * DW + 0.25, k * 0.8, k * 0.8 + 0.8, -D - 0.03, -D + 0.1, haz if k % 2 == 0 else blk)
for k in range(13):
    x = -DW + k * (2.0 * DW / 13.0)
    box("l%d" % k, x, x + 2.0 * DW / 13.0, H - 1.5, H - 1.05, -D - 0.03, -D + 0.1, haz if k % 2 == 0 else blk)
box("lamp", -0.5, 0.5, H - 0.75, H - 0.25, -D - 0.95, -D - 0.75, red)
box("vent", 3.5, 5.0, H + 0.1, H + 2.2, 2.5, 4.0, steel)
box("vent_cap", 3.2, 5.3, H + 2.2, H + 2.5, 2.2, 4.3, dark)
# The sign, on a post either side of the roof's front: 避難壕 (a public shelter), black on yellow
box("sign", -3.4, 3.4, H + 0.3, H + 2.4, -D - 0.4, -D - 0.2, sign_m)
for sx in (-3.0, 3.0):
    box("sign_post%d" % sx, sx - 0.12, sx + 0.12, H, H + 0.4, -D - 0.35, -D - 0.25, steel)
if os.path.exists(FONT):
    cu = bpy.data.curves.new("glyphs", "FONT")
    cu.font = bpy.data.fonts.load(FONT)
    cu.body = "\u907f\u96e3\u58d5"
    cu.size = 1.7
    cu.align_x = "CENTER"
    cu.align_y = "CENTER"
    t = bpy.data.objects.new("glyphs", cu)
    bpy.context.scene.collection.objects.link(t)
    t.rotation_euler = (1.5708, 0.0, 3.14159)
    t.location = (0.0, D + 0.42, H + 1.35)
    cu.materials.append(blk)
    bpy.context.view_layer.objects.active = t
    t.select_set(True)
    bpy.ops.object.convert(target="MESH")
for o in bpy.context.scene.objects:
    o.select_set(True)
bpy.context.view_layer.objects.active = bpy.data.objects["back"]
bpy.ops.object.join()
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", export_apply=True, use_selection=True)
print("wrote", OUT)
