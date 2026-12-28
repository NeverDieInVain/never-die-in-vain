"""The Type-92's own mesh and painted texture (the Developer 2026-11-06: "an actual GPT texture"; the hardware, the hand
grips, the hexagons): the shield (assets/tsf/k89/src/k89_shield.blend, tools/blender/k89_shield.py) joined into one
mesh, unwrapped, and baked to one map from GPT's painted materials (assets/tsf/k89/src/shield_tex/*.png):
  sin (the inside's skin)       inside_b.png: the smooth moulded shell, no seams (the Developer picked it: "the seamless one"; S_INSIDE=inside_c S_INSIDE_M=5.5 S_INSIDE_TURN=1 S_INSIDE_K=1.4 the riveted diamond ribs)
  fr, groove (the fittings)     metal.png: brushed plate, bolt rows, oil, chipped coating
  intake (sleeve, cradle pads)  rubber.png: ribbed rubber, round the handle's bar
  hazard (the post collars)     yellow and black over the metal's grain
  sdk, lt (the face, chevron)   face.png in grey: seams, rivets, soot; the shader tints it with the livery
  the hex tiles                 hex.png, the whole tile laid on each one, turned by 60s, its own tone
each with ambient occlusion and worn hard edges over it. The vertex colours say what the livery tints (R its navy, G its
white): shaders/shield.gdshader. Run after k89_shield.py.

Run: blender -b --python tools/blender/k89_shield_bake.py
Out: assets/tsf/k89/k89_shield_tex.glb (one mesh "shield"), assets/tsf/k89/k89_shield_albedo.png (TEX px)
"""
import json
import math
import os

import bpy
import numpy as np

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
K89 = os.path.join(ROOT, "assets", "tsf", "k89")
SRC = os.path.join(K89, "src")
TEX = 1024
WORK = TEX * 2  # (composed at this size, then reduced: the materials don't alias)
CURVE, HALF_W = 0.85, 2.15  # (k89_shield.py)
# metres a tile of each material covers, and how bright it's laid
INSIDE_M = float(os.environ.get("S_INSIDE_M", "5.0"))
INSIDE_TURN = os.environ.get("S_INSIDE_TURN", "0") == "1"  # (the map turned a quarter: its long shapes down the shield)
INSIDE_PNG = os.environ.get("S_INSIDE", "inside_b")
METAL_M, RUBBER_M, FACE_M = 2.6, 1.0, 5.2
INSIDE_K = float(os.environ.get("S_INSIDE_K", "1.5"))
METAL_K, GROOVE_K, FACE_K = 1.55, 0.8, 1.0

bpy.ops.wm.open_mainfile(filepath=os.path.join(SRC, "k89_shield.blend"))
sc = bpy.context.scene
obs = [o for o in sc.objects if o.type == "MESH" and o.name.startswith("shield_")]
for o in list(sc.objects):
    if o not in obs:
        bpy.data.objects.remove(o)
KEYS = [o.name.split("_", 1)[1].split(".")[0] for o in obs]
# one material per colour, its index the colour's id
for o, key in zip(obs, KEYS):
    o.data.materials.clear()
    o.data.materials.append(bpy.data.materials.new("id_" + key))
bpy.ops.object.select_all(action="DESELECT")
for o in obs:
    o.select_set(True)
bpy.context.view_layer.objects.active = obs[0]
bpy.ops.object.join()
ob = bpy.context.view_layer.objects.active
ob.name = ob.data.name = "shield"
me = ob.data
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
mat_keys = [m.name[3:].split(".")[0] for m in me.materials]
ID = {k: i for i, k in enumerate(mat_keys)}
print("SHIELD BAKE colours", mat_keys, "tris", sum(len(p.vertices) - 2 for p in me.polygons))

# the livery's mask in the vertex colours
ca = me.color_attributes.new("Col", "FLOAT_COLOR", "CORNER")
for p in me.polygons:
    k = mat_keys[p.material_index]
    c = (1.0, 0.0, 0.0, 1.0) if k == "sdk" else ((0.0, 1.0, 0.0, 1.0) if k == "lt" else (0.0, 0.0, 0.0, 1.0))
    for li in p.loop_indices:
        ca.data[li].color = c
me.color_attributes.active_color = ca
for p in me.polygons:
    p.use_smooth = False

bpy.ops.object.mode_set(mode="EDIT")
bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.uv.smart_project(angle_limit=math.radians(60.0), island_margin=0.003, area_weight=0.0, scale_to_bounds=False)
bpy.ops.uv.pack_islands(rotate=True, margin=0.003)
bpy.ops.object.mode_set(mode="OBJECT")

sc.render.engine = "CYCLES"
sc.cycles.device = "CPU"
sc.render.bake.margin = 8


def bake(setup, samples=1):
    """Each material's emission from setup(nodes, links, material index) baked to a float image; an (h, w, 4) array."""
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
    return np.array(im.pixels[:], dtype=np.float32).reshape(WORK, WORK, 4)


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
    ao.inputs["Distance"].default_value = 0.5
    bev = nt.nodes.new("ShaderNodeBevel")
    bev.samples = 8
    bev.inputs["Radius"].default_value = 0.025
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
print("SHIELD BAKE texels %.1f%% of the map" % (100.0 * mask.mean()))


def load_tile(name, size):
    im = bpy.data.images.load(os.path.join(SRC, "shield_tex", name))
    im.scale(size, size)  # (the source's fine detail down near what the map can show)
    a = np.array(im.pixels[:], dtype=np.float32).reshape(size, size, 4)[..., :3]
    bpy.data.images.remove(im)
    return a


def sample(tile, u, v):
    """Bilinear, wrapping; u, v in tiles."""
    h, w = tile.shape[:2]
    x, y = (u % 1.0) * w, (v % 1.0) * h
    x0, y0 = np.floor(x).astype(np.int32) % w, np.floor(y).astype(np.int32) % h
    x1, y1 = (x0 + 1) % w, (y0 + 1) % h
    fx, fy = (x - np.floor(x))[..., None], (y - np.floor(y))[..., None]
    return (tile[y0, x0] * (1 - fx) + tile[y0, x1] * fx) * (1 - fy) + (tile[y1, x0] * (1 - fx) + tile[y1, x1] * fx) * fy


T_IN, T_ME, T_RU, T_FA, T_HX = (load_tile(n + ".png", 512) for n in (INSIDE_PNG, "metal", "rubber", "face", "hex"))
# the frame's coordinates: Blender (x, y, z) = its (-x, -z, y)
x, y, z = (OFF - pos[..., 0]), (pos[..., 2] - OFF), (OFF - pos[..., 1])
nx, ny, nz = (2.0 - nor[..., 0]), (nor[..., 2] - 2.0), (2.0 - nor[..., 1])
# the map's coordinates down each face's own axis
ax = np.argmax(np.stack((np.abs(nx), np.abs(ny), np.abs(nz))), axis=0)
a_ = np.where(ax == 0, z, x)
b_ = np.where(ax == 1, z, y)
out = np.zeros((WORK, WORK, 3), dtype=np.float32)


def lay(key, rgb):
    if key in ID:
        m = mask & (kid == ID[key])
        out[m] = rgb[m]


lay("sin", np.clip(sample(T_IN, (b_ if INSIDE_TURN else a_) / INSIDE_M, (a_ if INSIDE_TURN else b_) / INSIDE_M) * INSIDE_K, 0, 1))
metal = sample(T_ME, a_ / METAL_M, b_ / METAL_M)
lay("fr", np.clip(metal * METAL_K, 0, 1))
lay("groove", np.clip(metal * GROOVE_K, 0, 1))
lay("slot", metal * 0.25)
face = sample(T_FA, a_ / FACE_M, b_ / FACE_M)
lay("sdk", np.clip(face * FACE_K, 0, 1))
lay("lt", np.clip(face * FACE_K, 0, 1))
# the rubber: round the handle's bar (its ribs rings), flat on the pads
r_ = np.hypot(y + 1.1, z - 1.55)
ang = np.arctan2(z - 1.55, y + 1.1)
on_bar = r_ < 0.17
rub = sample(T_RU, np.where(on_bar, ang * 0.2, a_) / RUBBER_M, np.where(on_bar, x, b_) / RUBBER_M)
lay("intake", np.clip(rub * 1.25, 0, 1))
# the hazard collars
lum = metal.mean(axis=2, keepdims=True) * 2.2
yb = (((y + z) / 0.28) % 1.0 < 0.5)[..., None]
lay("hazard", np.clip(np.where(yb, np.array([0.95, 0.68, 0.1], dtype=np.float32), np.array([0.05, 0.05, 0.05], dtype=np.float32)) * (0.55 + 0.6 * lum), 0, 1))
# the hex tiles: the painted tile laid whole on each
# (the plate moved out along -z to the Jian bracket's tray: k89_shield.py dz, HARDWARE "jian")
_bz = sorted(v[2] for v in json.load(open(os.path.join(os.path.dirname(SRC), "..", "jian", "src", "jian_bracket.json")))["verts"])
zface = CURVE * (x / HALF_W) ** 2 + (_bz[len(_bz) // 10] - (0.24 + 0.4))
hexes = json.load(open(os.path.join(SRC, "k89_shield_hexes.json")))
for k, (cx, cy, r, ha) in enumerate(hexes):
    ux, uy = (x - cx) / r, (y - cy) / r
    ux, uy = ux * math.cos(ha) + uy * math.sin(ha), uy * math.cos(ha) - ux * math.sin(ha)  # (into the tile's own turn)
    d = np.maximum(np.abs(uy) / 0.866, np.abs(uy) * 0.5 / 0.866 + np.abs(ux))  # (flat-topped since the 2026-11-12 trace)
    m = mask & (d < 1.12) & (z < zface - 0.004) & (z > zface - 0.13)
    if not m.any():
        continue
    t = k * math.pi / 3.0 + math.pi / 6.0  # (the painted tile, pointy-top, turned flat-top)
    c, s = math.cos(t), math.sin(t)
    # (turned by 60s: the shape the same, the wear different; rotating about the centre keeps a pointy-top hexagon)
    ru, rv = ux * c - uy * s, ux * s + uy * c
    tone = 1.05 + 0.5 * ((k * 0.618034) % 1.0)
    col = sample(T_HX, 0.5 + ru * 0.465, 0.5 + rv * 0.465)
    out[m] = np.clip(col * tone, 0, 1)[m]
# ambient occlusion and worn edges (the livery's parts lighter on their edges too, chipped paint)
ao_v = np.clip(aoe[..., 0], 0, 1)[..., None]
ed = np.clip(aoe[..., 1], 0, 1)[..., None]
res = out * (0.42 + 0.58 * ao_v ** 1.2)
res = np.clip(res + ed * 0.1 + res * ed * 0.5, 0, 1)
res = np.where(mask[..., None], res, 0.0)

px = np.ones((WORK, WORK, 4), dtype=np.float32)
px[..., :3] = res
img = bpy.data.images.new("k89_shield_albedo", WORK, WORK, alpha=False)
img.colorspace_settings.name = "sRGB"
img.pixels[:] = px.reshape(-1)
img.scale(TEX, TEX)
PNG = os.path.join(K89, "k89_shield_albedo.png")
img.filepath_raw = PNG
img.file_format = "PNG"
img.save()
print("SHIELD BAKE wrote", PNG)

me.materials.clear()
for o in list(sc.objects):
    o.select_set(o == ob)
GLB = os.path.join(K89, "k89_shield_tex.glb")
bpy.ops.export_scene.gltf(filepath=GLB, export_format="GLB", use_selection=True, export_apply=True, export_normals=True,
                          export_materials="NONE", export_vertex_color="ACTIVE")
print("SHIELD BAKE wrote", GLB)
