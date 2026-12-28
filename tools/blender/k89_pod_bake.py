"""The pod's paint: one baked atlas (the Developer 2026-11-09: "texture the pod / sarcophagus"). The block, its airbags
and its drogue (assets/tsf/k89/src/k89_pod.blend, tools/blender/k89_pod.py) joined, unwrapped and packed into ONE map,
composed from GPT's painted tiles (assets/tsf/k89/src/pod_tex/, 1 m a tile on the armour) laid down each face's own
axes, with the stencils drawn crisp with real fonts (pod_tex/marks.png, tools/blender/k89_pod_marks.py) placed by
world position, then ambient occlusion, worn edges, soot round the motor and grime low down. The same recipe as the
Type-92 shield's (k89_shield_bake.py). PS2-era: 1024 px, block-compressed in Godot, one material.
  shell / fr  armour.png  worn olive-grey gunmetal armour (the loft, the keel, the blister)
  groove      the plate in shadow (rails, lug bars, the riser mount)
  scorch      scorch.png  the motor's nozzle
  bag / chute / chute2 / line / lens  plain tones with the plate's grain
  painted by world position: the orange rescue band (orange.png, the only bright colour), the hatch, bays, rail
  channel, lug pockets and lid panel as dark lines, the red release with its white ring, two small hazard strips,
  and one small RESCUE stencil on each flank (the sheet's other cells are kept for later)
Run after k89_pod.py: blender -b --python tools/blender/k89_pod_bake.py [-- --shots=DIR]
Out: assets/tsf/k89/k89_pod.glb (meshes "pod", "bags", "chute", UVs, no materials: EjectPod gives them the atlas),
     assets/tsf/k89/k89_pod_albedo.png (TEX px), and with --shots the front / side / back / under renders.
"""
import math
import os
import sys

import bpy
import numpy as np
from mathutils import Vector

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
K89 = os.path.join(ROOT, "assets", "tsf", "k89")
SRC = os.path.join(K89, "src")
TEXD = os.path.join(SRC, "pod_tex")
TEX = 1024
WORK = TEX * 2  # (composed at this size, then reduced: the tiles don't alias)
W, H, L = 1.6, 1.5, 2.2  # (k89_pod.py)
HX, HY, HZ = W / 2, H / 2, L / 2
argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
SHOTS = next((a.split("=", 1)[1] for a in argv if a.startswith("--shots=")), "")

bpy.ops.wm.open_mainfile(filepath=os.path.join(SRC, "k89_pod.blend"))
sc = bpy.context.scene
obs = [o for o in sc.objects if o.type == "MESH"]
for o in list(sc.objects):
    if o not in obs:
        bpy.data.objects.remove(o)
# one material per (part, key), its index the id
for o in obs:
    part, key = o.name.split("_", 1)
    key = key.split(".")[0]
    o.data.materials.clear()
    o.data.materials.append(bpy.data.materials.new("id_%s_%s" % (part, key)))
bpy.ops.object.select_all(action="DESELECT")
for o in obs:
    o.select_set(True)
bpy.context.view_layer.objects.active = obs[0]
bpy.ops.object.join()
ob = bpy.context.view_layer.objects.active
ob.name = ob.data.name = "pod_all"
me = ob.data
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
# (k89_pod.py writes every face with its own vertices: merge them, or every triangle unwraps as its own island)
import bmesh
_bm = bmesh.new()
_bm.from_mesh(me)
bmesh.ops.remove_doubles(_bm, verts=_bm.verts[:], dist=1e-5)
_bm.to_mesh(me)
_bm.free()
me.update()
mat_keys = [tuple(m.name.split(".")[0].split("_")[1:3]) for m in me.materials]
ID = {k: i for i, k in enumerate(mat_keys)}
print("POD BAKE materials", mat_keys, "tris", sum(len(p.vertices) - 2 for p in me.polygons))
for p in me.polygons:
    p.use_smooth = False  # (flat for the bakes: smooth shading bands the ambient occlusion along the loft's rows; smoothed below for the export)

# unwrap: each face by its own plane; the bags and the drogue (plain, far bigger in area) at under half the block's texel
# density, so the block's stencils get the map
bpy.ops.object.mode_set(mode="EDIT")
bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.uv.smart_project(angle_limit=math.radians(60.0), island_margin=0.003, area_weight=0.0, scale_to_bounds=False)
bpy.ops.object.mode_set(mode="OBJECT")
uvl = me.uv_layers.active.data
for p in me.polygons:
    if mat_keys[p.material_index][0] != "pod":
        for li in p.loop_indices:
            uvl[li].uv = uvl[li].uv * 0.3
bpy.ops.object.mode_set(mode="EDIT")
bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.uv.pack_islands(rotate=True, margin_method="FRACTION", margin=0.0015, shape_method="CONCAVE")
bpy.ops.object.mode_set(mode="OBJECT")

sc.render.engine = "CYCLES"
sc.cycles.device = "CPU"
sc.render.bake.margin = 8


def bake(setup, samples=1):
    """Each material's emission from setup(nodes, emission, material index) baked to a float image; an (h, w, 4) array."""
    im = bpy.data.images.new("b", WORK, WORK, alpha=False, float_buffer=True)
    im.colorspace_settings.name = "Non-Color"
    for i, m in enumerate(me.materials):
        m.use_nodes = True
        nt = m.node_tree
        nt.nodes.clear()
        o_n = nt.nodes.new("ShaderNodeOutputMaterial")
        e = nt.nodes.new("ShaderNodeEmission")
        nt.links.new(e.outputs[0], o_n.inputs["Surface"])
        setup(nt, e, i)
        t = nt.nodes.new("ShaderNodeTexImage")
        t.image = im
        nt.nodes.active = t
    sc.cycles.samples = samples
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    bpy.ops.object.bake(type="EMIT", use_clear=True, margin=8)
    a = np.array(im.pixels[:], dtype=np.float32).reshape(WORK, WORK, 4)
    bpy.data.images.remove(im)
    return a


OFF = 20.0


def vec_setup(out_name, off):
    def f(nt, e, i):
        geo = nt.nodes.new("ShaderNodeNewGeometry")
        add = nt.nodes.new("ShaderNodeVectorMath")
        add.operation = "ADD"
        add.inputs[1].default_value = (off, off, off)
        nt.links.new(geo.outputs[out_name], add.inputs[0])
        nt.links.new(add.outputs[0], e.inputs["Color"])
    return f


def id_setup(nt, e, i):
    e.inputs["Color"].default_value = (float(i + 1), 0.0, 0.0, 1.0)


def ao_setup(nt, e, i):
    ao = nt.nodes.new("ShaderNodeAmbientOcclusion")
    ao.samples = 16
    ao.inputs["Distance"].default_value = 0.4
    bev = nt.nodes.new("ShaderNodeBevel")
    bev.samples = 8
    bev.inputs["Radius"].default_value = 0.02
    geo = nt.nodes.new("ShaderNodeNewGeometry")
    dot = nt.nodes.new("ShaderNodeVectorMath")
    dot.operation = "DOT_PRODUCT"
    nt.links.new(bev.outputs["Normal"], dot.inputs[0])
    nt.links.new(geo.outputs["Normal"], dot.inputs[1])
    edge = nt.nodes.new("ShaderNodeMapRange")
    edge.inputs["From Min"].default_value = 0.97
    edge.inputs["From Max"].default_value = 0.8
    nt.links.new(dot.outputs["Value"], edge.inputs["Value"])
    comb = nt.nodes.new("ShaderNodeCombineColor")
    nt.links.new(ao.outputs["AO"], comb.inputs["Red"])
    nt.links.new(edge.outputs["Result"], comb.inputs["Green"])
    nt.links.new(comb.outputs["Color"], e.inputs["Color"])


pos = bake(vec_setup("Position", OFF))
nor = bake(vec_setup("Normal", 2.0))
ids = bake(id_setup)
aoe = bake(ao_setup, 24)
mask = ids[..., 0] > 0.5
kid = np.rint(ids[..., 0]).astype(np.int32) - 1
print("POD BAKE texels %.1f%% of the map" % (100.0 * mask.mean()))


def load_img(path, size=None, flip=False):
    im = bpy.data.images.load(path)
    if size:
        im.scale(size, size)
    w, h = im.size
    a = np.array(im.pixels[:], dtype=np.float32).reshape(h, w, 4)
    bpy.data.images.remove(im)
    return a[::-1] if flip else a


def sample(tile, u, v):
    """Bilinear, wrapping; u, v in tiles."""
    h, w = tile.shape[:2]
    x, y = (u % 1.0) * w, (v % 1.0) * h
    x0, y0 = np.floor(x).astype(np.int32) % w, np.floor(y).astype(np.int32) % h
    x1, y1 = (x0 + 1) % w, (y0 + 1) % h
    fx, fy = (x - np.floor(x))[..., None], (y - np.floor(y))[..., None]
    return (tile[y0, x0] * (1 - fx) + tile[y0, x1] * fx) * (1 - fy) + (tile[y1, x0] * (1 - fx) + tile[y1, x1] * fx) * fy


T_AR = load_img(os.path.join(TEXD, "armour.png"), 512)[..., :3]
T_OR = load_img(os.path.join(TEXD, "orange.png"), 512)[..., :3]
T_SC = load_img(os.path.join(TEXD, "scorch.png"), 512)[..., :3]
MARKS = load_img(os.path.join(TEXD, "marks.png"), flip=True)  # (row 0 at the top, as drawn)
# the block frame's coordinates: Blender (x, y, z) = its (x, -z, y)
x, y, z = (pos[..., 0] - OFF), (pos[..., 2] - OFF), (OFF - pos[..., 1])
nx, ny, nz = (nor[..., 0] - 2.0), (nor[..., 2] - 2.0), (2.0 - nor[..., 1])
# the map's coordinates down each face's own axes: a_ across, b_ up (flanks: z, y; roof / floor: x, z; ends: x, y)
ax = np.argmax(np.stack((np.abs(nx), np.abs(ny), np.abs(nz))), axis=0)
a_ = np.where(ax == 0, z, x)
b_ = np.where(ax == 1, z, y)
out = np.zeros((WORK, WORK, 3), dtype=np.float32)
KEY = np.full((WORK, WORK), -1, dtype=np.int32)
keyname = {}
for (part, key), i in ID.items():
    KEY[mask & (kid == i)] = i
    keyname[i] = key


def sel(*keys):
    m = np.zeros((WORK, WORK), dtype=bool)
    for (part, key), i in ID.items():
        if key in keys:
            m |= mask & (kid == i)
    return m


def lay(key, rgb):
    m = sel(key)
    out[m] = np.clip(rgb, 0, 1)[m]


# the tiles laid triplanar, the three projections blended by the normal (a hard pick banded the smooth shell's rows)
_wn = np.stack((np.abs(nx), np.abs(ny), np.abs(nz))) ** 4
_wn /= np.maximum(_wn.sum(axis=0, keepdims=True), 1e-6)


def tri(tile, m):
    return (_wn[0][..., None] * sample(tile, z / m, y / m) + _wn[1][..., None] * sample(tile, x / m, z / m)
            + _wn[2][..., None] * sample(tile, x / m, y / m))


ar = tri(T_AR, 1.0)
lum = ar.mean(axis=2, keepdims=True)
orange = tri(T_OR, 0.7)
OLIVE = np.array([1.5, 1.55, 1.35], np.float32)  # (the gunmetal tile a shade warmer: worn olive-grey armour)
lay("shell", ar * OLIVE)
lay("fr", ar * OLIVE * 0.95)
lay("groove", ar * 0.42)
lay("scorch", tri(T_SC, 0.5) * 1.1)
lay("lens", np.array([0.04, 0.09, 0.11], np.float32) + lum * 0.2)  # (dark glass: the orange band stays the only bright colour)
lay("bag", np.array([0.74, 0.68, 0.52], np.float32) * (0.6 + 1.8 * lum))
lay("chute", orange * 0.95)
lay("chute2", np.array([0.92, 0.9, 0.86], np.float32) * (0.6 + 1.8 * lum))
lay("line", np.array([0.85, 0.85, 0.8], np.float32) * (0.7 + 1.4 * lum))


# --- the panel lines, pockets and marks, painted by world position (the shell is one smooth loft: what the lore and the
# code need is sunk into the paint, not stuck on)
def rect(where, xr=None, yr=None, zr=None):
    m = where.copy()
    for v, r in ((x, xr), (y, yr), (z, zr)):
        if r is not None:
            m &= (v >= r[0]) & (v <= r[1])
    return m


def grow(r, d):
    return None if r is None else (r[0] - d, r[1] + d)


def outline(where, xr=None, yr=None, zr=None, w=0.009, k=0.42):
    m = rect(where, grow(xr, w / 2), grow(yr, w / 2), grow(zr, w / 2)) & ~rect(where, grow(xr, -w / 2), grow(yr, -w / 2), grow(zr, -w / 2))
    out[m] *= k


def fill(where, xr=None, yr=None, zr=None, k=0.6, rgb=None):
    m = rect(where, xr, yr, zr)
    if rgb is None:
        out[m] *= k
    else:
        out[m] = np.clip(rgb, 0, 1)[m] if rgb.ndim == 3 else np.clip(rgb, 0, 1)


SHELL = sel("shell")
FRONT = SHELL & (nz < -0.6) & (z < -HZ + 0.12)
TAIL = SHELL & (nz > 0.6) & (z > HZ - 0.12)
FLANK = SHELL & (np.abs(nx) > 0.6)
LID = SHELL & (ny > 0.6)
# the rescue band: one orange ring round the shoulders, the only bright colour
fill(SHELL, zr=(-0.47, -0.29), rgb=orange)
# the hatch (the boarding face, sealed): its outline, the grab slot, the rescue's release (red, a white ring round it)
outline(FRONT, xr=(-0.5, 0.5), yr=(-0.48, 0.5))
outline(FRONT, xr=(-0.5, 0.5), yr=(0.5, 0.56), k=0.6)  # (the hinge strip)
fill(FRONT, xr=(-0.2, 0.2), yr=(0.3, 0.345), k=0.3)
fill(FRONT, xr=(0.34, 0.46), yr=(-0.32, -0.2), rgb=orange * np.array([0.9, 0.3, 0.25], np.float32))
WHITE = np.array([0.9, 0.9, 0.86], np.float32) * (0.7 + 1.2 * lum)
m = rect(FRONT, xr=(0.32, 0.48), yr=(-0.34, -0.18)) & ~rect(FRONT, xr=(0.335, 0.465), yr=(-0.325, -0.195))
out[m] = np.clip(WHITE, 0, 1)[m]
# the tail (it leads out through the machine's back door): the charge frame's struck plate
outline(TAIL, xr=(-0.4, 0.4), yr=(-0.45, 0.35))
# small hazard strips on both sills
HAZ = np.where((((x + y) / 0.1) % 1.0 < 0.5)[..., None], np.array([0.95, 0.72, 0.1], np.float32), np.array([0.06, 0.06, 0.06], np.float32)) * (0.5 + 2.2 * lum)
fill(FRONT, xr=(-0.3, 0.3), yr=(-0.69, -0.62), rgb=HAZ)
fill(TAIL, xr=(-0.25, 0.25), yr=(-0.66, -0.6), rgb=HAZ)
# the flanks: the airbag bays' doors, the upper rail channel
for zr in ((-0.92, -0.04), (0.04, 0.92)):
    outline(FLANK, yr=(-0.68, -0.3), zr=zr)
fill(FLANK, yr=(0.4, 0.46), zr=(-1.0, 1.0), k=0.5)
outline(FLANK, yr=(0.4, 0.46), zr=(-1.0, 1.0), k=0.35)
# the lid: the lug pockets, the drogue housing's cover and its red pull tab, the lid's own panel
for sx in (-1, 1):
    for zc in (-0.62, 0.62):
        xr = (min(sx * 0.33, sx * 0.51), max(sx * 0.33, sx * 0.51))
        fill(LID, xr=xr, zr=(zc - 0.14, zc + 0.14), k=0.55)
        outline(LID, xr=xr, zr=(zc - 0.14, zc + 0.14), k=0.35)
outline(LID, xr=(-0.3, 0.3), zr=(-0.3, 0.95))
BLIST = sel("fr") & (ny > 0.7) & (y > 0.5) & (z < -0.4)
outline(BLIST, xr=(-0.16, 0.16), zr=(-0.9, -0.6))
fill(BLIST, xr=(-0.05, 0.05), zr=(-0.62, -0.58), rgb=orange * np.array([0.9, 0.3, 0.25], np.float32))

# --- the stencils: a cell of the marks sheet laid on a world rectangle of one face (a0..a1 across, b0..b1 up).
# flip: the face is seen with -a to the right (the +x flank, the front); up=-1: the roof, seen with -z at the top.
CELL = {"RESCUE": (0, 0, 1024, 170), "KYUJO": (0, 170, 320, 330), "ARROW": (330, 170, 590, 330), "LIFT": (600, 170, 1024, 330),
        "TYPE92": (0, 340, 520, 450), "NOSTEP": (530, 340, 1024, 450), "DANGER": (0, 460, 1024, 600), "PULL": (0, 610, 520, 720)}
wear = np.clip(0.6 + 2.4 * lum[..., 0], 0.0, 1.0)  # (the paint rubbed where the plate is bright)


def decal(cell, where, a0, a1, b0, b1, flip=False, up=1):
    cx0, cy0, cx1, cy1 = CELL[cell]
    u = (a1 - a_) / (a1 - a0) if flip else (a_ - a0) / (a1 - a0)
    v = (b1 - b_) / (b1 - b0) if up > 0 else (b_ - b0) / (b1 - b0)
    inside = where & (u >= 0) & (u <= 1) & (v >= 0) & (v <= 1)
    if not inside.any():
        print("POD BAKE decal %s: nothing under it" % cell)
        return
    px = (cx0 + u * (cx1 - cx0)) / MARKS.shape[1]
    py = (cy0 + v * (cy1 - cy0)) / MARKS.shape[0]
    m = sample(MARKS, px, py)
    a = np.clip((m[..., 3] - 0.3) / 0.4, 0.0, 1.0)  # (a hard edge: a cut stencil)
    alpha = (a * wear * inside)[..., None]
    paint = m[..., :3] * (0.7 + 1.2 * lum)
    out[...] = out * (1 - alpha) + np.clip(paint, 0, 1) * alpha


# one small RESCUE on each flank, behind the band (the hatch end is the band's)
decal("RESCUE", FLANK & (nx > 0.6), -0.2, 0.6, 0.09, 0.223, True)
decal("RESCUE", FLANK & (nx < -0.6), -0.2, 0.6, 0.09, 0.223, False)

# --- soot where the motor's plume washed the belly and the front sill, grime low down, then ambient occlusion and
# worn edges (chipped paint on every lip)
not_motor = mask & ~sel("scorch")
d_m = np.sqrt(x * x + (y + 0.95) ** 2 + (z + 0.45) ** 2)
soot = np.clip(1.0 - d_m / 1.0, 0.0, 1.0) * 0.5 * not_motor
grime = np.clip((-y - 0.3) / 0.6, 0.0, 1.0) * 0.22 * not_motor
out *= (1.0 - soot - grime)[..., None]
ao_v = np.clip(aoe[..., 0], 0, 1)[..., None]
ed = np.clip(aoe[..., 1], 0, 1)[..., None] * (~SHELL)[..., None]  # (no edge wear on the smooth loft: it banded along its rows)
res = out * (0.45 + 0.55 * ao_v ** 1.2)
res = np.clip(res + ed * 0.08 + res * ed * 0.45, 0, 1)
res = np.where(mask[..., None], res, 0.0)

px = np.ones((WORK, WORK, 4), dtype=np.float32)
px[..., :3] = res
img = bpy.data.images.new("k89_pod_albedo", WORK, WORK, alpha=False)
img.colorspace_settings.name = "sRGB"
img.pixels[:] = px.reshape(-1)
img.scale(TEX, TEX)
PNG = os.path.join(K89, "k89_pod_albedo.png")
img.filepath_raw = PNG
img.file_format = "PNG"
img.save()
print("POD BAKE wrote", PNG)

# --- back into the three parts (by material, then joined per part), one material carrying the atlas for the renders
for p in me.polygons:
    p.use_smooth = mat_keys[p.material_index][0] != "pod" or mat_keys[p.material_index][1] == "shell"  # (the shell, bags and canopy smooth, the fittings hard-edged)
bpy.ops.object.mode_set(mode="EDIT")
bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.mesh.separate(type="MATERIAL")
bpy.ops.object.mode_set(mode="OBJECT")
by_part = {}
for o in [o for o in sc.objects if o.type == "MESH"]:
    by_part.setdefault(o.data.materials[0].name.split(".")[0].split("_")[1], []).append(o)
atlas = bpy.data.materials.new("atlas")
atlas.use_nodes = True
tn = atlas.node_tree.nodes.new("ShaderNodeTexImage")
tn.image = bpy.data.images.load(PNG)
atlas.node_tree.links.new(tn.outputs["Color"], atlas.node_tree.nodes["Principled BSDF"].inputs["Base Color"])
atlas.node_tree.nodes.active = tn
final = {}
for part, group in by_part.items():
    bpy.ops.object.select_all(action="DESELECT")
    for o in group:
        o.select_set(True)
    bpy.context.view_layer.objects.active = group[0]
    if len(group) > 1:
        bpy.ops.object.join()
    o = bpy.context.view_layer.objects.active
    o.name = o.data.name = part
    o.data.materials.clear()
    o.data.materials.append(atlas)
    final[part] = o
print("POD BAKE parts", {p: sum(len(q.vertices) - 2 for q in o.data.polygons) for p, o in final.items()})

if SHOTS:
    sh = sc.display.shading
    sc.render.engine = "BLENDER_WORKBENCH"
    sh.light = "STUDIO"
    sh.color_type = "TEXTURE"
    sh.show_cavity = False
    sh.show_object_outline = False
    sh.background_type = "VIEWPORT"
    sh.background_color = (0.5, 0.5, 0.5)
    sc.render.resolution_x = sc.render.resolution_y = 900
    sc.render.film_transparent = False
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    sc.collection.objects.link(cam)
    sc.camera = cam
    os.makedirs(SHOTS, exist_ok=True)
    final["chute"].hide_render = True
    final["bags"].hide_render = True
    # (Blender +y is the block's front, -z in the game frame)
    for view, loc in (("front", (2.4, 3.6, 1.5)), ("side", (4.4, 0.6, 1.0)), ("back", (-2.2, -3.8, 1.7)), ("under", (2.8, -2.4, -2.4))):
        cam.location = loc
        cam.rotation_euler = (Vector((0, 0, 0)) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
        cam.data.lens = 45
        sc.render.filepath = os.path.join(SHOTS, "pod_%s.png" % view)
        bpy.ops.render.render(write_still=True)
    final["bags"].hide_render = False
    cam.location = (3.0, 3.2, -1.2)
    cam.rotation_euler = (Vector((0, 0, -0.3)) - Vector(cam.location)).to_track_quat("-Z", "Y").to_euler()
    sc.render.filepath = os.path.join(SHOTS, "pod_bags.png")
    bpy.ops.render.render(write_still=True)
    final["chute"].hide_render = False
    print("POD BAKE shots", SHOTS)

for o in final.values():
    o.data.materials.clear()
    o.hide_render = False
bpy.ops.object.select_all(action="DESELECT")
for o in final.values():
    o.select_set(True)
GLB = os.path.join(K89, "k89_pod.glb")
bpy.ops.export_scene.gltf(filepath=GLB, export_format="GLB", use_selection=True, export_apply=True, export_normals=True,
                          export_materials="NONE")
print("POD BAKE wrote", GLB)
