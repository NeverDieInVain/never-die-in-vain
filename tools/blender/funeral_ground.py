"""THE FUNERAL GROUND (2026-11-06, the Developer: "the funeral scene ported over to our new lobby style ... create a suitable
outdoor area"): the parade ground on the Kitayama airfield, assets/lounge/funeral.png's painting as real pieces under
the base's iso camera: the concrete apron and its painted bays, the dark ceremonial strip down the middle between its
yellow lines, the dais with its steps at the north end, the road behind it, the wire and the grass round it all. The
buildings, coffins, lamps and trees are Meshy props (tools/blender/iso_kit.py's funeral_*), placed by the game
(scripts/funeral_3d.gd), so they can be moved one by one; the lectern is the briefing room's.

Metres. Blender x east, y north, z up; the game's x east, z south (-y). The strip's centre line is x 0; the lectern
stands at the origin's y; the column of coffins runs south from it (the game's +z).

    blender -b -P tools/blender/funeral_ground.py  -> assets/funeral/ground.glb, assets/funeral/flag.glb, models-inbox/funeral_ground.blend
"""
import os
import sys

import bpy

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import roomkit as K  # noqa: E402

ROOT = K.ROOT
TEX = os.path.join(ROOT, "assets", "funeral", "tex")
OUT = os.path.join(ROOT, "assets", "funeral")
TILE = {"apron": 8.0, "strip": 6.0, "grass": 8.0, "kerb": 4.0, "road": 8.0}  # (tools/iso/funeral_tex.py's)
APRON_X = 14.0  # half its width
APRON_N = 1.0   # its north edge (y)
APRON_S = -23.0
STRIP_X = 2.9
ROAD_N = 11.0
GROUND = 95.0  # half the grass
DAIS_H = 0.42

bpy.ops.wm.read_factory_settings(use_empty=True)


def mat(n, alpha=False):
    m = K.mat_file(n, os.path.join(TEX, n + ".png"), alpha=alpha)
    for nd in m.node_tree.nodes:
        if nd.type == "TEX_IMAGE":
            nd.interpolation = "Closest"
    return m


MATS = {n: mat(n) for n in ("apron", "strip", "grass", "kerb", "road", "paint")}
MATS["fence"] = mat("fence", alpha=True)
STEEL = K.mat("steel", color=(0.16, 0.17, 0.19, 1.0), rough=0.6)
verts, faces, uvs, fmat = [], [], [], []
NAMES = list(MATS) + ["steel"]


def quad(pts, m, uv=None):
    """pts counter-clockwise from above / from outside; UVs from x, y by the tile, or given."""
    i = len(verts)
    verts.extend(pts)
    faces.append((i, i + 1, i + 2, i + 3))
    if uv is None:
        t = TILE.get(m, 1.0)
        uv = [(p[0] / t, p[1] / t) for p in pts]
    uvs.append(uv)
    fmat.append(NAMES.index(m))


def plate(x0, y0, x1, y1, z, m):
    quad([(x0, y0, z), (x1, y0, z), (x1, y1, z), (x0, y1, z)], m)


def block(x0, y0, x1, y1, z0, z1, m, side=None):
    """A box's top and four sides, the sides' UVs laid along them."""
    plate(x0, y0, x1, y1, z1, m)
    s = side or m
    t = TILE.get(s, 1.0)
    for a, b in (((x0, y0), (x1, y0)), ((x1, y0), (x1, y1)), ((x1, y1), (x0, y1)), ((x0, y1), (x0, y0))):
        L = abs(b[0] - a[0]) + abs(b[1] - a[1])
        quad([(a[0], a[1], z0), (b[0], b[1], z0), (b[0], b[1], z1), (a[0], a[1], z1)], s,
             [(0, 0), (L / t, 0), (L / t, (z1 - z0) / t), (0, (z1 - z0) / t)])


# ---------------------------------------- the ground, lowest first (each a little over the last)
plate(-GROUND, -GROUND, GROUND, GROUND, 0.0, "grass")
plate(-GROUND, APRON_N, GROUND, ROAD_N, 0.015, "road")
plate(-APRON_X, APRON_S, APRON_X, APRON_N, 0.03, "apron")
plate(-STRIP_X, APRON_S + 0.5, STRIP_X, APRON_N, 0.04, "strip")
# the yellow lines down the strip's sides, and the painted bays either side
LW = 0.16
for sx in (-1.0, 1.0):
    a, b = sx * STRIP_X, sx * (STRIP_X + LW)
    plate(min(a, b), APRON_S + 0.5, max(a, b), APRON_N, 0.05, "paint")
    for k in range(4):  # across the bays
        y = -3.5 - k * 4.6
        x0, x1 = sx * 5.0, sx * 12.3
        plate(min(x0, x1), y - 0.04, max(x0, x1), y + 0.04, 0.05, "paint")
    for x in (5.0, 8.6, 12.3):
        plate(min(sx * x, sx * (x + 0.08)), -3.5 - 3 * 4.6 - 0.04, max(sx * x, sx * (x + 0.08)), -3.5 + 0.04, 0.05, "paint")
    plate(min(sx * 16, sx * 40), 5.9, max(sx * 16, sx * 40), 6.02, 0.03, "paint")  # (the road's centre line, past the dais)
# the kerb round the apron
K_W, K_H = 0.34, 0.14
block(-APRON_X - K_W, APRON_S, -APRON_X, APRON_N, 0.0, K_H, "kerb")
block(APRON_X, APRON_S, APRON_X + K_W, APRON_N, 0.0, K_H, "kerb")
block(-APRON_X - K_W, APRON_S - K_W, APRON_X + K_W, APRON_S, 0.0, K_H, "kerb")
# the road's far verge, the depot's side of the wire
block(-GROUND, ROAD_N, GROUND, ROAD_N + 0.3, 0.0, 0.12, "kerb")
# ---------------------------------------- the dais: two steps up to the lectern and the flag
DX, DN, DS = 3.0, 4.4, -0.45
block(-DX - 0.9, DN + 0.5, DX + 0.9, DS - 0.9, 0.04, DAIS_H / 2.0 + 0.04, "kerb", "kerb")  # (the lower step)
block(-DX, DN, DX, DS, 0.04, DAIS_H + 0.04, "apron", "kerb")
# the posts at its corners
for x in (-DX - 0.75, DX + 0.75):
    block(x - 0.26, DS - 0.75, x + 0.26, DS - 0.23, 0.04, DAIS_H + 0.48, "kerb")
# ---------------------------------------- the wire, north of the road and down the sides
FH = 2.6
for (x0, y0, x1, y1) in ((-GROUND, 31.0, GROUND, 31.0), (-44.0, -60.0, -44.0, 31.0), (44.0, 31.0, 44.0, -60.0)):
    L = abs(x1 - x0) + abs(y1 - y0)
    quad([(x0, y0, 0.0), (x1, y1, 0.0), (x1, y1, FH), (x0, y0, FH)], "fence",
         [(0, 0), (L / 2.0, 0), (L / 2.0, FH / 2.0), (0, FH / 2.0)])
    n = int(L / 4.0)
    for i in range(n + 1):
        u = i / n
        cx, cy = x0 + (x1 - x0) * u, y0 + (y1 - y0) * u
        block(cx - 0.05, cy - 0.05, cx + 0.05, cy + 0.05, 0.0, FH + 0.1, "steel")

me = bpy.data.meshes.new("ground")
me.from_pydata(verts, [], faces)
me.update()
uvl = me.uv_layers.new(name="UV")
li = 0
for p, u in zip(me.polygons, uvs):
    for j in range(4):
        uvl.data[p.loop_indices[j]].uv = u[j]
for n in NAMES:
    me.materials.append(MATS.get(n, STEEL))
for p, m in zip(me.polygons, fmat):
    p.material_index = m
ob = bpy.data.objects.new("ground", me)
bpy.context.scene.collection.objects.link(ob)
os.makedirs(OUT, exist_ok=True)
ob.select_set(True)
bpy.context.view_layer.objects.active = ob
bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, "ground.glb"), export_format="GLB", export_yup=True, use_selection=True)

# ---------------------------------------- the flag on its pole, at half mast
ob.select_set(False)
POLE_H, FLAG_W, FLAG_H, FLAG_Z = 8.0, 1.9, 1.25, 3.5
bpy.ops.mesh.primitive_cone_add(vertices=8, radius1=0.085, radius2=0.05, depth=POLE_H, location=(0, 0, POLE_H / 2.0))
pole = bpy.context.active_object
pole.name = "pole"
pole.data.materials.append(K.mat("pole", color=(0.52, 0.54, 0.56, 1.0), rough=0.45))
bpy.ops.mesh.primitive_uv_sphere_add(segments=8, ring_count=6, radius=0.11, location=(0, 0, POLE_H + 0.05))
knob = bpy.context.active_object
knob.data.materials.append(K.mat("knob", color=(0.62, 0.5, 0.2, 1.0), rough=0.4))
NX, NY = 14, 6
fv, ff, fu = [], [], []
for j in range(NY + 1):
    for i in range(NX + 1):
        fv.append((0.07 + FLAG_W * i / NX, 0.0, FLAG_Z + FLAG_H * j / NY))
        fu.append((i / NX, j / NY))
for j in range(NY):
    for i in range(NX):
        a = j * (NX + 1) + i
        ff.append((a, a + 1, a + NX + 2, a + NX + 1))
cm = bpy.data.meshes.new("cloth")
cm.from_pydata(fv, [], ff)
cm.update()
cuv = cm.uv_layers.new(name="UV")
for p in cm.polygons:
    for k in p.loop_indices:
        cuv.data[k].uv = fu[cm.loops[k].vertex_index]
cloth = bpy.data.objects.new("cloth", cm)
bpy.context.scene.collection.objects.link(cloth)
cm.materials.append(K.mat_file("flag_cloth_jp", os.path.join(ROOT, "assets", "iso", "tex", "flag_cloth_jp.png")))
bpy.ops.object.select_all(action="DESELECT")
for o in (pole, knob, cloth):
    o.select_set(True)
bpy.context.view_layer.objects.active = pole
bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, "flag.glb"), export_format="GLB", export_yup=True, use_selection=True)

# ---------------------------------------- the coffin's name plate: a low dark stand, the game writes the name on it
bpy.ops.object.select_all(action="DESELECT")
pv, pf = [], []
P_W, P_D, P_Z0, P_Z1 = 1.04, 0.05, 0.30, 0.68
bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, 0, (P_Z0 + P_Z1) / 2.0))
pl = bpy.context.active_object
pl.scale = (P_W, P_D, P_Z1 - P_Z0)
pl.rotation_euler = (-0.42, 0, 0)
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
pl.name = "plate"
pl.data.materials.append(K.mat("plate", color=(0.075, 0.075, 0.065, 1.0), rough=0.7))
bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, 0.02, P_Z0 / 2.0 + 0.02))
leg = bpy.context.active_object
leg.scale = (0.05, 0.05, P_Z0)
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
leg.data.materials.append(K.mat("plate_leg", color=(0.05, 0.05, 0.045, 1.0), rough=0.7))
pl.select_set(True)
leg.select_set(True)
bpy.context.view_layer.objects.active = pl
bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, "name_plate.glb"), export_format="GLB", export_yup=True, use_selection=True)
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(ROOT, "models-inbox", "funeral_ground.blend"))
print("FUNERAL GROUND done, faces", len(faces))
