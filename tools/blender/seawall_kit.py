"""THE SEAWALL's wall kit (docs/missions/seawall_design.md; the Developer 2026-11-03: "give the concrete wall proper
segments with hp and a look with texture ... get meshy to block up a simple one maybe, a modular kit"). Two pieces, each
one 100 m length of THE WALL; scripts/seawall_site.gd lines them along the zone's "wall" feature, one segment each:

  wall_section.glb  the whole segment. Battered both sides, 30 m of run each (the foot 50 m out from the line), the
                    walkway 40 m across at 66 m, a crenellated parapet on the sea side, three buttresses down the sea
                    face. Every face UV-mapped at world scale (one tile of the concrete texture, assets/seawall/
                    concrete.png, GPT's seamless formwork panels, per 24 m), so the panels and their joints run on
                    from piece to piece.
  wall_breach.glb   the segment smashed through (its HP gone): Meshy's breach (models-inbox/seawall-breach.glb, text
                    to 3D) cleaned up: decimated to ~6k triangles, fitted to the same 100 x 100 x 66 m footprint (its two
                    stubs standing at the ends, the gap between them), textured with the same concrete over Meshy's own
                    colours. (Meshy's straight section came back a thin pale block that didn't fit the profile: the
                    straight piece is authored here instead.)

Profile (Godot axes: x along the wall, -z the sea side, y up; Blender y = -Godot z). Origin: the line, y 0 = 66 m
under the walkway.

    blender -b -P tools/blender/seawall_kit.py
"""
import bpy
import bmesh
import os
import math

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, "assets", "seawall", "wall_section.glb")
OUT_B = os.path.join(ROOT, "assets", "seawall", "wall_breach.glb")
MESHY_B = os.path.join(ROOT, "models-inbox", "seawall-breach.glb")
MESHY_T = os.path.join(ROOT, "models-inbox", "seawall-turret.glb")
OUT_T = os.path.join(ROOT, "assets", "seawall", "wall_turret.glb")
TEX = os.path.join(ROOT, "assets", "seawall", "concrete.png")
L = 100.0
TILE = 40.0  # m per texture tile (GPT's smooth concrete: two big panels a tile)
# (godot z, y) round the profile, sea side first; closed along the ground.
HW = 30.0  # the wall's half-thickness (2026-11-03: sheer faces, 60 m thick)
PROF = [(-HW, -6.0), (-HW, 66.0), (HW, 66.0), (HW, -6.0)]


def concrete():
    m = bpy.data.materials.new("concrete")
    m.use_nodes = True
    nt = m.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    bsdf.inputs["Roughness"].default_value = 0.95
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = bpy.data.images.load(TEX)
    nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    return m


def world_uv(me):
    """UVs at world scale: each face projected on its dominant plane, one tile per TILE m."""
    me.uv_layers.new(name="UVMap")
    uv = me.uv_layers.active.data
    for poly in me.polygons:
        n = poly.normal
        ax = max(range(3), key=lambda i: abs(n[i]))
        for li in poly.loop_indices:
            co = me.vertices[me.loops[li].vertex_index].co
            if ax == 2:  # (flat: the walkway, the tops)
                u, v = co.x, co.y
            elif ax == 1:  # (the sloped faces: along x, up the slope)
                u, v = co.x, co.z  # (the slope's ~10% stretch over its 66 m doesn't show)
            else:  # (the ends, the buttresses' sides)
                u, v = co.y, co.z
            uv[li].uv = (u / TILE, v / TILE)


def link(name, bm, m):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    me.materials.append(m)
    world_uv(me)
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def prism(bm, prof, x0, x1):
    a = [bm.verts.new((x0, -z, y)) for z, y in prof]
    b = [bm.verts.new((x1, -z, y)) for z, y in prof]
    n = len(prof)
    for i in range(n):
        j = (i + 1) % n
        bm.faces.new((a[i], a[j], b[j], b[i]))
    bm.faces.new(list(reversed(a)))
    bm.faces.new(b)


def clear():
    bpy.ops.wm.read_factory_settings(use_empty=True)


# --- the straight section ---
# (2026-11-03, after the Developer's anime references, art-inbox/Sea Wall Mission/: sheer faces, plain light concrete,
# a row of big recessed panels down the sea face, dark gun turrets along the walkway's sea edge; the top FLAT, the
# merlons dropped: the Developer 2026-11-03, "keep top of the concrete wall flat")
clear()
mat = concrete()
steel = bpy.data.materials.new("turret")
steel.use_nodes = True
steel.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.13, 0.14, 0.14, 1.0)
steel.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.6
bm = bmesh.new()
prism(bm, PROF, 0.0, L)
bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
ob = link("wall_section", bm, mat)
# The recesses (a boolean difference): a 15 x 15 m panel 1.2 m into the sea face every 25 m.
cut = bmesh.new()
for k in range(4):
    x = 12.5 + k * 25.0
    prism(cut, [(-HW - 1.0, 38.0), (-HW - 1.0, 53.0), (-HW + 1.2, 53.0), (-HW + 1.2, 38.0)], x - 7.5, x + 7.5)
cme = bpy.data.meshes.new("recesses")
cut.to_mesh(cme)
cut.free()
cob = bpy.data.objects.new("recesses", cme)
bpy.context.scene.collection.objects.link(cob)
bo = ob.modifiers.new("recesses", "BOOLEAN")
bo.operation = "DIFFERENCE"
bo.object = cob
bpy.context.view_layer.objects.active = ob
bpy.ops.object.modifier_apply(modifier="recesses")
bpy.data.objects.remove(cob)
# THE LAND FACE (the Developer 2026-11-04: "fix any ugly assets": from the town it was one blank 66 m slab): pilasters
# every 25 m, a cornice under the walkway, a plinth at the foot, a blast door in the middle (a recess with a dark steel
# leaf). The sea face stays the anime reference's plain one with its recessed panels.
bm = bmesh.new()
for k in range(4):
    x = 12.5 + k * 25.0
    prism(bm, [(HW - 0.5, -6.0), (HW - 0.5, 60.0), (HW + 1.6, 60.0), (HW + 1.6, -6.0)], x - 1.75, x + 1.75)
prism(bm, [(HW - 0.5, 60.0), (HW - 0.5, 64.5), (HW + 1.2, 64.5), (HW + 1.2, 60.0)], 0.0, L)  # cornice
prism(bm, [(HW - 0.5, -6.0), (HW - 0.5, 3.5), (HW + 0.9, 3.5), (HW + 0.9, -6.0)], 0.0, 46.0)  # plinth, either side of the door
prism(bm, [(HW - 0.5, -6.0), (HW - 0.5, 3.5), (HW + 0.9, 3.5), (HW + 0.9, -6.0)], 54.0, L)
prism(bm, [(HW - 0.5, 10.0), (HW - 0.5, 11.5), (HW + 1.0, 11.5), (HW + 1.0, 10.0)], 45.0, 55.0)  # the door's lintel
bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
me_l = bpy.data.meshes.new("land")
bm.to_mesh(me_l)
bm.free()
land = bpy.data.objects.new("land", me_l)
bpy.context.scene.collection.objects.link(land)
cut = bmesh.new()
prism(cut, [(HW - 1.2, -1.0), (HW - 1.2, 10.0), (HW + 1.0, 10.0), (HW + 1.0, -1.0)], 46.0, 54.0)
cme = bpy.data.meshes.new("door_cut")
cut.to_mesh(cme)
cut.free()
cob = bpy.data.objects.new("door_cut", cme)
bpy.context.scene.collection.objects.link(cob)
bo = ob.modifiers.new("door", "BOOLEAN")
bo.operation = "DIFFERENCE"
bo.object = cob
bpy.context.view_layer.objects.active = ob
bpy.ops.object.modifier_apply(modifier="door")
bpy.data.objects.remove(cob)
for o in bpy.context.scene.objects:
    o.select_set(o in (ob, land))
bpy.context.view_layer.objects.active = ob
bpy.ops.object.join()
# Bands across the whole piece (so the weathering below has vertices to grade over).
bm = bmesh.new()
bm.from_mesh(ob.data)
for zc in (0.5, 6.0, 16.0, 30.0, 58.0):
    g = bm.verts[:] + bm.edges[:] + bm.faces[:]
    bmesh.ops.bisect_plane(bm, geom=g, plane_co=(0.0, 0.0, zc), plane_no=(0.0, 0.0, 1.0))
bm.to_mesh(ob.data)
bm.free()
# Weathering in the vertex colours (multiplied into the concrete; scripts/seawall_site.gd's damage tint multiplies on top):
# grime and salt toward the foot, rain streaks darker under the cornice, the pilasters a shade lighter than the panels.
col = ob.data.color_attributes.new("Col", "BYTE_COLOR", "CORNER")
for poly in ob.data.polygons:
    for li in poly.loop_indices:
        co = ob.data.vertices[ob.data.loops[li].vertex_index].co
        y = co.z
        k = 0.66 + 0.34 * min(max((y - 0.5) / 29.5, 0.0), 1.0)
        if 58.0 <= y < 60.5:
            k *= 0.9
        if co.y < -HW - 0.2:  # (proud of the land face: pilasters, cornice, plinth)
            k = min(k * 1.06, 1.0)
        col.data[li].color = (k, k * 0.985, k * 0.96, 1.0)
nt = mat.node_tree
vc = nt.nodes.new("ShaderNodeVertexColor")
vc.layer_name = "Col"
mul = nt.nodes.new("ShaderNodeMix")
mul.data_type = "RGBA"
mul.blend_type = "MULTIPLY"
mul.inputs["Factor"].default_value = 1.0
texn = [n for n in nt.nodes if n.type == "TEX_IMAGE"][0]
nt.links.new(texn.outputs["Color"], mul.inputs["A"])
nt.links.new(vc.outputs["Color"], mul.inputs["B"])
nt.links.new(mul.outputs["Result"], nt.nodes["Principled BSDF"].inputs["Base Color"])
for uvl in list(ob.data.uv_layers):
    ob.data.uv_layers.remove(uvl)
world_uv(ob.data)
# The walkway stays flat (the Developer 2026-11-03), but not blank: steel expansion-joint plates across it at the
# segment's ends and middle, and two painted lane lines along it (the turrets' lane on the sea side, the walk on the land
# side), all a few cm proud.
paint = bpy.data.materials.new("paint")
paint.use_nodes = True
paint.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.78, 0.66, 0.26, 1.0)
paint.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.8
bm = bmesh.new()
for x0, x1 in ((0.0, 0.7), (49.4, 50.6), (99.3, 100.0)):
    prism(bm, [(-HW, 66.0), (-HW, 66.06), (HW, 66.06), (HW, 66.0)], x0, x1)
plates = link("plates", bm, steel)
bm = bmesh.new()
for zc in (-HW + 17.0, HW - 6.0):
    for k in range(5):
        prism(bm, [(zc - 0.3, 66.0), (zc - 0.3, 66.04), (zc + 0.3, 66.04), (zc + 0.3, 66.0)], 2.0 + k * 20.0, 14.0 + k * 20.0)
lanes = link("lanes", bm, paint)
for o in (plates, lanes):
    c = o.data.color_attributes.new("Col", "BYTE_COLOR", "CORNER")
    for e in c.data:
        e.color = (1.0, 1.0, 1.0, 1.0)
for o in bpy.context.scene.objects:
    o.select_set(o in (ob, plates, lanes))
bpy.context.view_layer.objects.active = ob
bpy.ops.object.join()
# The blast door's leaf, dark steel, set back in its recess.
bm = bmesh.new()
prism(bm, [(HW - 1.0, -1.0), (HW - 1.0, 10.0), (HW - 0.6, 10.0), (HW - 0.6, -1.0)], 46.0, 54.0)
door = link("door", bm, steel)
dc = door.data.color_attributes.new("Col", "BYTE_COLOR", "CORNER")
for c in dc.data:
    c.color = (1.0, 1.0, 1.0, 1.0)
for o in bpy.context.scene.objects:
    o.select_set(o in (ob, door))
bpy.context.view_layer.objects.active = ob
bpy.ops.object.join()
# The turrets (the Developer 2026-11-03: "about half as many gun turrets on the wall but a slightly nicer model maybe via
# meshy"): Meshy's coastal gun turret (models-inbox/seawall-turret.glb, text to 3D), decimated to ~2.5k triangles, ~11 m
# across, its barrel turned to the sea; two a piece, every 50 m, on the walkway near its sea edge. Its own textured surface.
def meshy_turret():
    before = set(bpy.context.scene.objects)
    bpy.ops.import_scene.gltf(filepath=MESHY_T)
    parts = [o for o in bpy.context.scene.objects if o not in before and o.type == "MESH"]
    for o in bpy.context.scene.objects:
        o.select_set(o in parts)
    bpy.context.view_layer.objects.active = parts[0]
    if len(parts) > 1:
        bpy.ops.object.join()
    t = bpy.context.view_layer.objects.active
    t.parent = None
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    dec = t.modifiers.new("dec", "DECIMATE")
    dec.ratio = min(1.0, 2500.0 / max(len(t.data.polygons), 1))
    bpy.ops.object.modifier_apply(modifier="dec")
    vs = [v.co.copy() for v in t.data.vertices]
    mn = [min(v[i] for v in vs) for i in range(3)]
    mx = [max(v[i] for v in vs) for i in range(3)]
    cx, cy = (mn[0] + mx[0]) * 0.5, (mn[1] + mx[1]) * 0.5
    # The barrel's tip: the vertex farthest out from the vertical axis through the body's middle.
    tip = max(vs, key=lambda v: (v.x - cx) ** 2 + (v.y - cy) ** 2)
    ang = math.atan2(tip.x - cx, tip.y - cy)  # (from +y)
    body = 0.0
    for v in vs:
        body = max(body, min(abs(v.x - cx), abs(v.y - cy)))
    k = 11.0 / max(2.0 * body, 0.01)
    ca, sa = math.cos(ang), math.sin(ang)
    for v in t.data.vertices:
        x, y, z = v.co.x - cx, v.co.y - cy, v.co.z - mn[2]
        v.co = (k * (x * ca - y * sa), k * (x * sa + y * ca), k * z)  # (the barrel to +y: the sea)
    return t


for p in ob.data.polygons:
    p.use_smooth = False
os.makedirs(os.path.dirname(OUT), exist_ok=True)
for o in bpy.context.scene.objects:
    o.select_set(o == ob)
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", export_apply=True, use_selection=True, export_vertex_color="ACTIVE")
# The turret on its own (2026-11-03: the turrets fight and die one by one: scripts/seawall_site.gd places two a segment,
# x 25 / 75 m along it, 9 m in from the sea face, on the walkway): its origin the ring's foot, its barrel to Godot -z.
tob = meshy_turret()
for o in bpy.context.scene.objects:
    o.select_set(o == tob)
bpy.context.view_layer.objects.active = tob
bpy.ops.export_scene.gltf(filepath=OUT_T, export_format="GLB", export_apply=True, use_selection=True)
print("wrote", OUT_T, len(tob.data.polygons), "faces")
print("wrote", OUT, len(ob.data.polygons), "faces")

# --- the breach (Meshy's, fitted) ---
clear()
mat = concrete()
bpy.ops.import_scene.gltf(filepath=MESHY_B)
parts = [o for o in bpy.context.scene.objects if o.type == "MESH"]
for o in parts:
    o.select_set(True)
bpy.context.view_layer.objects.active = parts[0]
if len(parts) > 1:
    bpy.ops.object.join()
ob = bpy.context.view_layer.objects.active
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
ob.parent = None
dec = ob.modifiers.new("dec", "DECIMATE")
dec.ratio = min(1.0, 6000.0 / max(len(ob.data.polygons), 1))
bpy.ops.object.modifier_apply(modifier="dec")
# Fit to the footprint: Meshy's longest horizontal axis along x (0..L), the other across (-50..50 Godot z), height 0..66.
vs = [ob.matrix_world @ v.co for v in ob.data.vertices]
mn = [min(v[i] for v in vs) for i in range(3)]
mx = [max(v[i] for v in vs) for i in range(3)]
if (mx[1] - mn[1]) > (mx[0] - mn[0]):
    ob.rotation_euler = (0, 0, math.pi / 2)
    bpy.ops.object.transform_apply(rotation=True)
    vs = [ob.matrix_world @ v.co for v in ob.data.vertices]
    mn = [min(v[i] for v in vs) for i in range(3)]
    mx = [max(v[i] for v in vs) for i in range(3)]
for v in ob.data.vertices:
    c = v.co
    v.co = ((c.x - mn[0]) / (mx[0] - mn[0]) * L, ((c.y - mn[1]) / (mx[1] - mn[1]) - 0.5) * 2.0 * HW, (c.z - mn[2]) / (mx[2] - mn[2]) * 70.0 - 4.0)
ob.data.materials.clear()
ob.data.materials.append(mat)
for uvl in list(ob.data.uv_layers):
    ob.data.uv_layers.remove(uvl)
world_uv(ob.data)
bpy.ops.export_scene.gltf(filepath=OUT_B, export_format="GLB", export_apply=True)
print("wrote", OUT_B, len(ob.data.polygons), "faces")
