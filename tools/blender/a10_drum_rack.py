"""THE A-10's RELOADING STAND (the Developer 2026-11-08: "simple animations for it reaching up to the ammo compartment, reaching
forward to a reloading area to grab another drum ... chuck it away and grab a new one"; "it wouldn't carry a spare, it's just if
it's near a reloading frame"). The A-10's arms are short for its size (the hand never comes lower than ~13 m), so its spare drums
sit up on a steel stand at its hands' height: four posts, a shelf with a cradle under each drum, braces; the drums lie with their
axes towards the A-10 (it stands at the stand's +z side, facing -z), two each side, the near pair for each hand. A plain drum
(fresh from the depot, unpainted olive) is its own mesh: the stand's spares, the one in the hand, the one seated.

Godot axes, the origin on the ground at the stand's middle. Meshes: "rack" (the steel), "drum" (one drum about its own middle,
its axis along z: the A-10's drum, tools/blender/a10_torso.py's profile x SIZE_K). A10Rack places the drums at DRUM_AT.
Run: blender -b --python tools/blender/a10_drum_rack.py   Out: assets/tsf/a10/a10_drum_rack.glb
"""
import bmesh
import bpy
import math
import os

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, "assets", "tsf", "a10", "a10_drum_rack.glb")
K = 1.15  # (a10_torso.py's SIZE_K)
SHELF_Y = 14.4  # the shelf's top (a drum's middle at SHELF_Y + its radius + the cradle)
DRUM_X = (-6.4, -3.3, 3.3, 6.4)
HALF_W, HALF_D = 8.2, 2.6

bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene
COL = {"steel": (0.2, 0.21, 0.19), "dark": (0.07, 0.07, 0.07), "olive": (0.3, 0.32, 0.2), "band": (0.18, 0.19, 0.13),
       "face": (0.1, 0.1, 0.09), "hazard": (0.85, 0.65, 0.1)}
mats = {}
geo = {"rack": {}, "drum": {}}


def put(obj, col, verts, faces):
    geo[obj].setdefault(col, []).append((verts, faces))


def box(obj, col, x0, x1, y0, y1, z0, z1):
    v = [(x, y, z) for x in (x0, x1) for y in (y0, y1) for z in (z0, z1)]
    f = [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)]
    put(obj, col, v, f)


def beam(obj, col, a, b, r):
    """A square beam from a to b (Godot axes), r its half-width."""
    ax = [b[i] - a[i] for i in range(3)]
    ln = math.sqrt(sum(c * c for c in ax))
    d = [c / ln for c in ax]
    up = (0, 1, 0) if abs(d[1]) < 0.9 else (1, 0, 0)
    u = (d[1] * up[2] - d[2] * up[1], d[2] * up[0] - d[0] * up[2], d[0] * up[1] - d[1] * up[0])
    ul = math.sqrt(sum(c * c for c in u))
    u = [c / ul for c in u]
    w = (d[1] * u[2] - d[2] * u[1], d[2] * u[0] - d[0] * u[2], d[0] * u[1] - d[1] * u[0])
    v = []
    for p in (a, b):
        for su, sw in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
            v.append(tuple(p[i] + r * (su * u[i] + sw * w[i]) for i in range(3)))
    f = [(0, 1, 2, 3), (7, 6, 5, 4)] + [(i, (i + 1) % 4, 4 + (i + 1) % 4, 4 + i) for i in range(4)]
    put(obj, col, v, f)


def ring(obj, col, z0, z1, r0, r1, n=16):
    """A drum section about the z axis, z0..z1, its radius r0 at z0 and r1 at z1 (capped)."""
    v = []
    for j in range(n):
        t = 2.0 * math.pi * (j + 0.5) / n
        v.append((r0 * math.cos(t), r0 * math.sin(t), z0))
        v.append((r1 * math.cos(t), r1 * math.sin(t), z1))
    f = [(2 * j, 2 * ((j + 1) % n), 2 * ((j + 1) % n) + 1, 2 * j + 1) for j in range(n)]
    f.append(tuple(2 * j for j in reversed(range(n))))
    f.append(tuple(2 * j + 1 for j in range(n)))
    put(obj, col, v, f)


# --- THE DRUM: a10_torso.py's profile (its z -1.26 .. 3.5 about 1.12 unscaled; the front cap and face towards -z), x K ----
ZC = 1.12


def dz(z):
    return (z - ZC) * K


ring("drum", "band", dz(-1.1), dz(-0.6), 1.0 * K, 1.25 * K)
z = -0.6
for zz in (-0.2, 0.6, 1.4, 2.2, 2.8):
    ring("drum", "olive", dz(z), dz(zz - 0.09), 1.28 * K, 1.28 * K)
    ring("drum", "band", dz(zz - 0.09), dz(zz + 0.02), 1.17 * K, 1.17 * K)
    z = zz + 0.02
ring("drum", "olive", dz(z), dz(3.5), 1.25 * K, 0.9 * K)
ring("drum", "face", dz(-1.18), dz(-1.05), 0.86 * K, 0.86 * K)
s2 = 0.7071
for a in (-1, 1):  # (the face's cross bar)
    beam("drum", "olive", (a * 0.95 * K * s2, -a * 0.95 * K * s2, dz(-1.2)), (-a * 0.95 * K * s2, a * 0.95 * K * s2, dz(-1.2)), 0.14)
DR = 1.28 * K
DL = (3.5 + 1.26) * K
DRUM_Y = SHELF_Y + 0.35 + DR

# --- THE STAND ------------------------------------------------------------------------------------------------------
for x in (-HALF_W, HALF_W):
    for zp in (-HALF_D, HALF_D):
        beam("rack", "steel", (x, 0.0, zp), (x, SHELF_Y, zp), 0.32)
        box("rack", "dark", x - 0.9, x + 0.9, 0.0, 0.25, zp - 0.9, zp + 0.9)  # (the foot plate)
    for y in (4.5, 9.5):
        beam("rack", "steel", (x, y, -HALF_D), (x, y, HALF_D), 0.2)  # (the ends' rungs)
    beam("rack", "steel", (x, 0.6, -HALF_D), (x, SHELF_Y - 0.6, HALF_D), 0.16)  # (and a brace across each end)
for zp in (-HALF_D, HALF_D):
    beam("rack", "steel", (-HALF_W, SHELF_Y, zp), (HALF_W, SHELF_Y, zp), 0.36)  # (the shelf's long beams)
    beam("rack", "steel", (-HALF_W, 7.0, zp), (HALF_W, 7.0, zp), 0.22)
    for sgn in (-1, 1):  # (an X under the shelf each side)
        beam("rack", "steel", (sgn * HALF_W, 0.8, zp), (0.0, 7.0, zp), 0.16)
        beam("rack", "steel", (sgn * HALF_W, SHELF_Y - 0.4, zp), (0.0, 7.0, zp), 0.16)
for x in DRUM_X:
    beam("rack", "steel", (x, SHELF_Y, -HALF_D - 0.3), (x, SHELF_Y, HALF_D + 0.3), 0.28)  # (the drum's own bearer)
    for zp in (-HALF_D + 0.6, HALF_D - 0.6):  # (its two cradles: a V of two blocks)
        for sgn in (-1, 1):
            box("rack", "dark", x + sgn * 0.75 - 0.32, x + sgn * 0.75 + 0.32, SHELF_Y + 0.25, SHELF_Y + 0.85, zp - 0.3, zp + 0.3)
    box("rack", "hazard", x - 0.9, x + 0.9, SHELF_Y - 0.5, SHELF_Y - 0.2, HALF_D + 0.36, HALF_D + 0.42)  # (a yellow tab: the slot)

for obj, by_col in geo.items():
    me = bpy.data.meshes.new(obj)
    bm = bmesh.new()
    for col, pieces in by_col.items():
        if col not in mats:
            m = bpy.data.materials.new(col)
            m.use_nodes = True
            bsdf = m.node_tree.nodes.get("Principled BSDF")
            bsdf.inputs["Base Color"].default_value = COL[col] + (1.0,)
            bsdf.inputs["Roughness"].default_value = 0.85
            bsdf.inputs["Metallic"].default_value = 0.3
            mats[col] = m
        if mats[col].name not in me.materials:
            me.materials.append(mats[col])
        mi = list(me.materials).index(mats[col])
        for verts, faces in pieces:
            bv = [bm.verts.new((x, -z, y)) for (x, y, z) in verts]  # (Godot to Blender: x, -z, y)
            for f in faces:
                try:
                    face = bm.faces.new([bv[i] for i in f])
                    face.material_index = mi
                except ValueError:
                    pass
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    bm.to_mesh(me)
    bm.free()
    for p in me.polygons:
        p.use_smooth = False
    o = bpy.data.objects.new(obj, me)
    sc.collection.objects.link(o)
    print("A10 RACK %s: %d tris" % (obj, sum(len(p.vertices) - 2 for p in me.polygons)))
os.makedirs(os.path.dirname(OUT), exist_ok=True)
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", export_apply=True, export_normals=True)
print("A10 RACK: %s; drums' middle %.2f m up, %.2f long, radius %.2f" % (OUT, DRUM_Y, DL, DR))
