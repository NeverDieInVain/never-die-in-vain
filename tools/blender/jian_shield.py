"""The Jian's shield (the Developer 2026-11-12: "import the shields from the Jian 8 and Jian 9 models, put them in game as options, and
get them textured etc to match the game"), from EXcaliburK117's fan models (free to use with credit: CREDITS.txt). The Jian 8's and the
Jian 9's are the same mesh, size and rivets (only their paint differs), so one shield is built, painted in the livery like the Type-92.

What's done to it:
  - cut out of the FBX (one merged mesh, split into loose parts): the plate (the biggest part out on the left forearm) and every part
    inside its box (the tray, the rim, the rivets); the Jian's own forearm and hand left behind
  - set in the Type-92's frame (k89_shield.py: metres, Godot's axes, y up its length, -z its face, +z its back, its middle at the
    origin), so the game's mount, the fist on the handle and the block poses work unchanged; its size the Jian's on our machine
    (x GEKISHIN_K), less MechV3.SHIELD_K (the game scales every shield by that about the handle)
  - its own handle hardware (the bracket, a fork from the tray to the forearm, the Jian's fist closed round its bar), kept and
    placed so that fist's middle lands on MechModel.SHIELD_GRIP; written on its own too (src/jian_bracket.json) for the
    Type-92's back (k89_shield.py, the Developer 2026-11-12: "rebuild our more oval original shield using the handle hardware")
  - the bladed lower edge bare metal (the Developer 2026-11-12)
  - painted as the Type-92 (k89_shield_bake.py, its GPT tiles in assets/tsf/k89/src/shield_tex): the face the livery's navy (face.png),
    the rim and rivets metal, the tray's inside the moulded inside, the sleeve and pads rubber, ambient occlusion and worn edges

Run: blender -b -P tools/blender/jian_shield.py -- <J8-TSF.fbx> [<render dir>]
  (art-inbox/kagerou/sketchy/muv-luv-jian-8-vanguard-setup.zip's source/J8-TSF.fbx, unzipped outside the project)
Out: assets/tsf/jian/jian_shield_tex.glb (one mesh "shield", vertex colours R: the livery's navy), jian_shield_albedo.png,
     assets/tsf/jian/src/jian_shield.blend
"""
import math
import os
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Vector

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, "assets", "tsf", "jian")
TILES = os.path.join(ROOT, "assets", "tsf", "k89", "src", "shield_tex")
ARGS = sys.argv[sys.argv.index("--") + 1:]
FBX = ARGS[0]
SHOTS = ARGS[1] if len(ARGS) > 1 else ""
GEKISHIN_K = 18.7 / 17.4  # (his models' scale to ours: the F-4 went from 17.4 m to 18.7, docs/excalibur_models.md)
SHIELD_K = 1.25  # (MechV3.SHIELD_K: the game scales the mesh by it about the handle)
S = GEKISHIN_K / SHIELD_K
GRIP = Vector((0.0, -1.1, 1.55))  # (MechModel.SHIELD_GRIP)
TEX, WORK = 1024, 2048
FACE_M, METAL_M, RUBBER_M, INSIDE_M = 5.2, 2.6, 1.0, 5.0

# ---- the Jian's shield out of the FBX ----------------------------------------------------------------------------------------
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.fbx(filepath=FBX)
src = [o for o in bpy.data.objects if o.type == "MESH"][0]
bpy.context.view_layer.objects.active = src
src.select_set(True)
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
bpy.ops.object.mode_set(mode="EDIT")
bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.mesh.separate(type="LOOSE")
bpy.ops.object.mode_set(mode="OBJECT")
parts = [o for o in bpy.data.objects if o.type == "MESH"]


def verts(o):
    return np.array([v.co[:] for v in o.data.vertices])


plate = max((o for o in parts if verts(o).mean(0)[0] > 5.5), key=lambda o: sum(p.area for p in o.data.polygons))
P = verts(plate)
w, vec = np.linalg.eigh(np.cov((P - P.mean(0)).T))
L, Wd, T = vec[:, 2], vec[:, 1], vec[:, 0]  # its length, width, thickness
L = L if L[2] > 0 else -L  # (up: its top the end that's up on the Jian)
T = T if T[0] < 0 else -T  # (its back toward the Jian's body: the shield is on the +x arm)
X = np.cross(L, T)  # (across: forward on the Jian's left arm, as the game's frame on the left arm)
R = np.stack((X, L, T))  # world -> frame rows
pl = (P - P.mean(0)) @ R.T
C = P.mean(0) + ((pl.min(0) + pl.max(0)) / 2.0) @ R  # the box's middle
lo, hi = pl.min(0), pl.max(0)
# the Jian's fist (its finger pieces, closed round the bracket's handle): the grip, put at the game's SHIELD_GRIP
fist = [o for o in parts if len(o.data.polygons) < 110 and 4.3 < verts(o).mean(0)[0] < 5.3 and 8.2 < verts(o).mean(0)[2] < 10.0]
grip_w = np.mean([verts(o).mean(0) for o in fist], axis=0)
SHIFT = np.array(GRIP[:]) - (grip_w - C) @ R.T * S  # (frame = (world - C) R^T S + SHIFT)
BRACKET = ["Cube.177", "Cube.151"]  # (the handle's bracket: a fork from the tray to the forearm, the fist round its bar)
BLADE = ["Cube.176"]  # (the bladed lower edge, the Developer 2026-11-12: "this shield has a bladed edge")
keep = []
for o in parts:
    q = (verts(o) - C) @ R.T
    if np.all(q.min(0) >= (lo - (hi + lo) / 2) - 0.6) and np.all(q.max(0) <= (hi - (hi + lo) / 2) + 0.6):
        keep.append(o)
# (the blade too: it runs 1.6 past the plate's lower end, so the box test above left it out and the shield went into the game
# without it; the Developer 2026-12-04: "seems to lack the bladed edge on the bottom", "restore with suitable sharp metallic texture")
keep += [o for o in parts if o.name in BRACKET + BLADE and o not in keep]
print("JIAN SHIELD: fist of %d pieces at %s; the grip moved %s" % (len(fist), grip_w.round(2), SHIFT.round(2)))
print("JIAN SHIELD: %d parts kept, plate %s %.2f x %.2f x %.2f m" % (len(keep), plate.name, *(hi - lo)))

# the key each source material paints as
def key_of(mname, normal_back, oname=""):
    if oname in BRACKET:
        return "groove"  # (the bracket: dark gunmetal)
    if oname in BLADE:
        return "blade"  # (the blade: ground steel, its own paint below; the rivet metal's tile made it look a riveted plate)
    if mname.startswith("金属"):
        return "fr"  # (the rivets: metal)
    if mname.startswith("关节黑"):
        return "groove"
    return "sin" if normal_back else "sdk"


bm = bmesh.new()
lay_key = bm.faces.layers.int.new("key")
lay_blade = bm.faces.layers.int.new("blade")  # (1: the blade's faces, kept out of the bracket written for the Type-92)
KEYS = ["sdk", "fr", "groove", "sin", "intake", "blade"]
for o in keep:
    me = o.data
    # (his mirrored side is inside out: turn any closed part whose volume comes out negative)
    b2 = bmesh.new()
    b2.from_mesh(me)
    vol = b2.calc_volume(signed=True)
    if vol < 0 and all(e.is_manifold for e in b2.edges):
        for f in b2.faces:
            f.normal_flip()
    if o.name in BLADE:  # (the blade isn't a closed part, so the test above passes it by: its faces set to point outward, or the
        # game, which draws one side of a face, shows none of it)
        bmesh.ops.remove_doubles(b2, verts=b2.verts[:], dist=0.0005)
        bmesh.ops.recalc_face_normals(b2, faces=b2.faces[:])
        print("JIAN SHIELD: blade %s volume %.3f before, %.3f after, %d open edges" % (o.name, vol, b2.calc_volume(signed=True), sum(not e.is_manifold for e in b2.edges)))
    vmap = {}
    for v in b2.verts:
        f = (np.array(v.co[:]) - C) @ R.T * S + SHIFT
        vmap[v] = bm.verts.new((f[0], -f[2], f[1]))  # (Godot frame (x, y, z) -> Blender (x, -z, y), as glTF maps it)
    for f in b2.faces:
        n = np.array(f.normal[:]) @ R.T
        mname = me.materials[f.material_index].name if me.materials else ""
        nf = bm.faces.new([vmap[v] for v in f.verts])
        nf[lay_key] = KEYS.index(key_of(mname, n[2] > 0.7, o.name))
        nf[lay_blade] = 1 if o.name in BLADE else 0
    b2.free()


# ---- the hardware: the handle bar, its sleeve, two posts, two forearm cradles (frame coordinates) ------------------------------
def box(cx, cy, cz, hx, hy, hz, key):
    vs = [bm.verts.new((cx + sx * hx, -(cz + sz * hz), cy + sy * hy)) for sx in (-1, 1) for sy in (-1, 1) for sz in (-1, 1)]
    idx = [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)]
    for q in idx:
        f = bm.faces.new([vs[i] for i in q])
        f[lay_key] = KEYS.index(key)


def bar(cy, cz, r, half, key, sides=10):
    ring = []
    for xs in (-half, half):
        ring.append([bm.verts.new((xs, -(cz + r * math.sin(a)), cy + r * math.cos(a))) for a in (2 * math.pi * k / sides for k in range(sides))])
    for k in range(sides):
        f = bm.faces.new([ring[0][k], ring[0][(k + 1) % sides], ring[1][(k + 1) % sides], ring[1][k]])
        f[lay_key] = KEYS.index(key)
    for j, rr in enumerate(ring):
        f = bm.faces.new(rr if j else list(reversed(rr)))
        f[lay_key] = KEYS.index(key)


bm.normal_update()
inner = max(v.co.y * -1 for v in bm.verts)  # (frame z of the tray's back: Blender -y)
back = -min(v.co.y for v in bm.verts)  # (the back's furthest: frame z)
tray = (hi[2] - lo[2]) / 2 * S  # the plate's half thickness: its back face at about +tray
gy, gz = GRIP.y, GRIP.z

# the bracket on its own (frame coordinates, Godot's axes), for the Type-92's back (k89_shield.py)
import json
bv, bf, bidx = [], [], {}
for f in bm.faces:
    if f[lay_key] != KEYS.index("groove") or f[lay_blade]:
        continue
    ids = []
    for v in f.verts:
        if v not in bidx:
            bidx[v] = len(bv)
            bv.append((round(v.co.x, 4), round(v.co.z, 4), round(-v.co.y, 4)))
        ids.append(bidx[v])
    bf.append(ids)
os.makedirs(os.path.join(OUT, "src"), exist_ok=True)
json.dump({"verts": bv, "faces": bf, "grip": list(GRIP)}, open(os.path.join(OUT, "src", "jian_bracket.json"), "w"))
print("JIAN SHIELD: bracket %d verts, z %.2f..%.2f" % (len(bv), min(v[2] for v in bv), max(v[2] for v in bv)))
for o in list(bpy.data.objects):
    bpy.data.objects.remove(o)
me = bpy.data.meshes.new("shield")
bm.to_mesh(me)
keys = [f[lay_key] for f in bm.faces]
bm.free()
ob = bpy.data.objects.new("shield", me)
bpy.context.scene.collection.objects.link(ob)
for k in KEYS:
    me.materials.append(bpy.data.materials.new("id_" + k))
for p, k in zip(me.polygons, keys):
    p.material_index = k
    p.use_smooth = False
print("JIAN SHIELD: %d triangles, z %.2f..%.2f (tray back %.2f)" % (sum(len(p.vertices) - 2 for p in me.polygons), -max(v.co.y for v in me.vertices), back, tray))

ca = me.color_attributes.new("Col", "FLOAT_COLOR", "CORNER")
for p in me.polygons:
    c = (1.0, 0.0, 0.0, 1.0) if KEYS[p.material_index] == "sdk" else (0.0, 0.0, 0.0, 1.0)
    for li in p.loop_indices:
        ca.data[li].color = c
me.color_attributes.active_color = ca

sc = bpy.context.scene
bpy.context.view_layer.objects.active = ob
ob.select_set(True)
bpy.ops.object.mode_set(mode="EDIT")
bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.uv.smart_project(angle_limit=math.radians(60.0), island_margin=0.003, area_weight=0.0, scale_to_bounds=False)
bpy.ops.uv.pack_islands(rotate=True, margin=0.003)
bpy.ops.object.mode_set(mode="OBJECT")

# ---- the bake (as k89_shield_bake.py) --------------------------------------------------------------------------------------
sc.render.engine = "CYCLES"
sc.cycles.device = "CPU"
sc.render.bake.margin = 8


def bake(setup, samples=1):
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


def load_tile(name, size):
    im = bpy.data.images.load(os.path.join(TILES, name))
    im.scale(size, size)
    a = np.array(im.pixels[:], dtype=np.float32).reshape(size, size, 4)[..., :3]
    bpy.data.images.remove(im)
    return a


def sample(tile, u, v):
    h, w_ = tile.shape[:2]
    x, y = (u % 1.0) * w_, (v % 1.0) * h
    x0, y0 = np.floor(x).astype(np.int32) % w_, np.floor(y).astype(np.int32) % h
    x1, y1 = (x0 + 1) % w_, (y0 + 1) % h
    fx, fy = (x - np.floor(x))[..., None], (y - np.floor(y))[..., None]
    return (tile[y0, x0] * (1 - fx) + tile[y0, x1] * fx) * (1 - fy) + (tile[y1, x0] * (1 - fx) + tile[y1, x1] * fx) * fy


T_IN, T_ME, T_RU, T_FA = (load_tile(n + ".png", 512) for n in ("inside_b", "metal", "rubber", "face"))
# the frame's coordinates (Blender (x, y, z) = frame (x, -z, y))
x, y, z = pos[..., 0] - OFF, pos[..., 2] - OFF, OFF - pos[..., 1]
nx, ny, nz = nor[..., 0] - 2.0, nor[..., 2] - 2.0, 2.0 - nor[..., 1]
ax = np.argmax(np.stack((np.abs(nx), np.abs(ny), np.abs(nz))), axis=0)
a_ = np.where(ax == 0, z, x)
b_ = np.where(ax == 1, z, y)
out = np.zeros((WORK, WORK, 3), dtype=np.float32)


def lay(key, rgb):
    m = mask & (kid == KEYS.index(key))
    out[m] = rgb[m]


metal = sample(T_ME, a_ / METAL_M, b_ / METAL_M)
lay("sdk", np.clip(sample(T_FA, a_ / FACE_M, b_ / FACE_M), 0, 1))
lay("fr", np.clip(metal * 1.55, 0, 1))
lay("groove", np.clip(metal * 0.8, 0, 1))
lay("sin", np.clip(sample(T_IN, a_ / INSIDE_M, b_ / INSIDE_M) * 1.5, 0, 1))
on_bar = np.hypot(y - GRIP.y, z - GRIP.z) < 0.17
ang = np.arctan2(z - GRIP.z, y - GRIP.y)
lay("intake", np.clip(sample(T_RU, np.where(on_bar, ang * 0.2, a_) / RUBBER_M, np.where(on_bar, x, b_) / RUBBER_M) * 1.25, 0, 1))
# the blade (the Developer 2026-12-04: "restore with suitable sharp metallic texture"): clean ground steel, no rivets or panel
# lines: a mid grey flat with fine grinding lines across it, brightening to a polished band along its cutting edge (its side
# away from the plate's middle), a touch cool
mb = mask & (kid == KEYS.index("blade"))
if mb.any():
    xin = float(np.mean(x[mask & (kid == KEYS.index("sdk"))]))
    xb0, xb1 = float(x[mb].min()), float(x[mb].max())
    tb = (x - xb0) / max(xb1 - xb0, 1e-6)
    tb = tb if abs(xb1 - xin) > abs(xb0 - xin) else 1.0 - tb  # (1 at the cutting edge)
    sm = np.clip((tb - 0.5) / 0.4, 0, 1)
    sm = sm * sm * (3 - 2 * sm)
    grind = np.modf(np.sin(np.floor(y * 90.0) * 12.9898) * 43758.5453)[0]
    steel = 0.50 + 0.30 * sm + 0.05 * (np.abs(grind) - 0.5)
    lay("blade", np.clip(np.stack((steel * 0.97, steel, steel * 1.04), axis=-1), 0, 1))
ao_v = np.clip(aoe[..., 0], 0, 1)[..., None]
ed = np.clip(aoe[..., 1], 0, 1)[..., None]
res = out * (0.42 + 0.58 * ao_v ** 1.2)
res = np.clip(res + ed * 0.1 + res * ed * 0.5, 0, 1)
res = np.where(mask[..., None], res, 0.0)
px = np.ones((WORK, WORK, 4), dtype=np.float32)
px[..., :3] = res
img = bpy.data.images.new("jian_shield_albedo", WORK, WORK, alpha=False)
img.colorspace_settings.name = "sRGB"
img.pixels[:] = px.reshape(-1)
img.scale(TEX, TEX)
os.makedirs(os.path.join(OUT, "src"), exist_ok=True)
PNG = os.path.join(OUT, "jian_shield_albedo.png")
img.filepath_raw = PNG
img.file_format = "PNG"
img.save()

bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, "src", "jian_shield.blend"))
if SHOTS:  # (a check: the map on it, the navy as the default livery's)
    os.makedirs(SHOTS, exist_ok=True)
    tint = bpy.data.materials.new("show")
    tint.use_nodes = True
    nt = tint.node_tree
    bs = nt.nodes["Principled BSDF"]
    ti = nt.nodes.new("ShaderNodeTexImage")
    ti.image = img
    vc = nt.nodes.new("ShaderNodeVertexColor")
    mix = nt.nodes.new("ShaderNodeMix")
    mix.data_type = "RGBA"
    mix.blend_type = "MULTIPLY"
    nt.links.new(vc.outputs["Color"], mix.inputs["Factor"])
    nt.links.new(ti.outputs["Color"], mix.inputs[6])
    mix.inputs[7].default_value = (0.12, 0.15, 0.24, 1.0)
    nt.links.new(mix.outputs[2], bs.inputs["Base Color"])
    mats = list(me.materials)
    me.materials.clear()
    me.materials.append(tint)
    sc.render.engine = "BLENDER_EEVEE"
    sc.world = bpy.data.worlds.new("w")
    sc.world.color = (0.5, 0.5, 0.52)
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
    sun.data.energy = 3.0
    sun.rotation_euler = (math.radians(50), 0, math.radians(30))
    sc.collection.objects.link(sun)
    sc.render.resolution_x, sc.render.resolution_y = 800, 1000
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    sc.collection.objects.link(cam)
    sc.camera = cam
    cam.data.lens = 50
    for name, loc in (("face", (0.0, 18.0, 0.0)), ("back", (0.0, -18.0, 0.0)), ("side", (18.0, 0.0, 0.0)),
                      ("quarter", (10.0, 12.0, 5.0)), ("back_quarter", (-10.0, -12.0, 4.0))):
        cam.location = loc
        cam.rotation_euler = (Vector((0, 0, 0)) - Vector(loc)).to_track_quat("-Z", "Z").to_euler()
        sc.render.filepath = os.path.join(SHOTS, "jian_shield_%s.png" % name)
        bpy.ops.render.render(write_still=True)
    me.materials.clear()
    for m in mats:
        me.materials.append(m)

for m in list(me.materials):
    pass
me.materials.clear()
GLB = os.path.join(OUT, "jian_shield_tex.glb")
bpy.ops.export_scene.gltf(filepath=GLB, export_format="GLB", use_selection=False, export_apply=True, export_normals=True,
                          export_materials="NONE", export_vertex_color="ACTIVE", export_cameras=False, export_lights=False)
print("JIAN SHIELD wrote", GLB, PNG)
