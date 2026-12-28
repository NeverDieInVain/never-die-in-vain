"""The Tank-class BETA v3 (2026-10-17): the Developer's Meshy trial (models-inbox/tank-v3.glb, made from
renders of the v2 itself with "slightly darker crimson highlights, black tips to feet": the same red
flayed muscle, crimson in the creases, black-tipped feet and claws, the hands and wrists one piece) cut
down here and put on the Tank-class v2's own rig and cycles (tools/blender/tank_v2_anim.py: the same
bones, the same eleven cycles - idle, walk, run, crouch, air, land, cling, death and the clingers' five
holds - the same pack format, corpses and HatchCam hand parts), so the game takes it unchanged.

  blender -b --factory-startup --python tools/blender/tank_v3.py -- --out <pack> [--render <dir>] [--tris N]

How: the v2 built as ever (its joints, the armature, the cycles keyed); the Meshy model stood where the
v2 stands (height, then an ICP fit of position and size against the v2's surface), cut down (Grappler
v3's decimate), unwrapped and Meshy's texture baked on (TEX), and each kept vertex given the v2's per-
vertex data from the nearest v2 vertex (its bone weights, rig part, surface, kind, wetness), so the v2's
rig drives it and the game's shader reads it as before.
"""
import math
import os
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector
from mathutils.kdtree import KDTree

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import tank_v2 as T  # noqa: E402
import tank_v2_anim as A  # noqa: E402
import tank_v2_extra as EX  # noqa: E402
import tank_v2_tex as TX  # noqa: E402
import grappler_v3 as G3  # noqa: E402
import destroyer_v3 as D3  # noqa: E402
import vatlib  # noqa: E402

ROOT = T.ROOT
SRC_GLB = os.path.join(ROOT, "models-inbox", "tank-v3.glb")
SRC_TEX = os.path.join(ROOT, "models-inbox", "tank-v3_albedo.png")
TEX_PNG = os.path.join(ROOT, "docs", "art", "beta", "blender", "tank_v3_albedo.png")
BLEND = os.path.join(ROOT, "docs", "art", "beta", "blender", "tank_v3.blend")
TRIS = int(T._arg("--tris", "2200"))  # (the v2: 1762; the horde's kind - kept lean)
TEX = 1024


def load_source():
    before = set(bpy.context.scene.objects)
    bpy.ops.import_scene.gltf(filepath=SRC_GLB)
    new = [o for o in bpy.context.scene.objects if o not in before]
    ob = [o for o in new if o.type == 'MESH'][0]
    ob.name = "MeshySrc"
    for o in list(bpy.context.scene.objects):
        o.select_set(False)
    if ob.parent:
        mw = ob.matrix_world.copy()
        par = ob.parent
        ob.parent = None
        ob.matrix_world = mw
        bpy.data.objects.remove(par)
    bpy.context.view_layer.objects.active = ob
    ob.select_set(True)
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    # (a GLB comes split along its UV seams - ~60k loose islands for the cut to shred into shards: welded
    # back into one surface first, the UVs kept per corner)
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    n0 = len(bm.verts)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    bm.to_mesh(ob.data)
    bm.free()
    print("WELD %d -> %d verts" % (n0, len(ob.data.vertices)))
    for img in bpy.data.images:
        if img.size[0] > 0 and not img.name.startswith("tank_v2"):
            img.filepath_raw = SRC_TEX
            img.file_format = 'PNG'
            img.save()
            break
    return ob


def fit_to(src, target_pts):
    """src's vertices moved onto the v2 (target_pts, Blender frame): the height matched, the feet on the
    ground, centred; then ICP (nearest points, translation and uniform scale) a few rounds."""
    me = src.data
    n = len(me.vertices)
    co = [0.0] * (n * 3)
    me.vertices.foreach_get("co", co)
    P = [Vector((co[i * 3], co[i * 3 + 1], co[i * 3 + 2])) for i in range(n)]
    tz = (min(p.z for p in target_pts), max(p.z for p in target_pts))
    tc = Vector(((min(p.x for p in target_pts) + max(p.x for p in target_pts)) / 2, (min(p.y for p in target_pts) + max(p.y for p in target_pts)) / 2, 0))
    lo = min(p.z for p in P)
    hi = max(p.z for p in P)
    s = (tz[1] - tz[0]) / (hi - lo)
    c = Vector(((min(p.x for p in P) + max(p.x for p in P)) / 2, (min(p.y for p in P) + max(p.y for p in P)) / 2, lo))
    P = [(p - c) * s + tc + Vector((0, 0, tz[0])) for p in P]
    kd = KDTree(len(target_pts))
    for i, p in enumerate(target_pts):
        kd.insert(p, i)
    kd.balance()
    sample = P[::max(1, len(P) // 4000)]
    for it in range(12):
        pairs = [(p, kd.find(p)[0]) for p in sample]
        pairs = sorted(pairs, key=lambda t: (t[0] - t[1]).length)[: int(len(pairs) * 0.8)]  # (the worst fifth left out: Meshy's extra bits)
        mp = sum((a for a, b in pairs), Vector()) / len(pairs)
        mq = sum((b for a, b in pairs), Vector()) / len(pairs)
        num = sum((a - mp).dot(b - mq) for a, b in pairs)
        den = sum((a - mp).length_squared for a, b in pairs)
        k = max(0.85, min(1.15, num / den))
        P = [(p - mp) * k + mq for p in P]
        sample = [(p - mp) * k + mq for p in sample]
        err = sum((a - b).length for a, b in pairs) / len(pairs)
    print("FIT scale %.4f, mean distance to the v2 %.3f m" % (s, err))
    me.vertices.foreach_set("co", [x for p in P for x in p])
    me.update()


def build(out_dir):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    m2, img2 = T.build(int(T._arg("--body-tris", "560")), None)
    A.rest_info()
    A.find_curl_sign()
    v2_ob = TX.to_object("tank_v2", m2)
    arm = A.build_armature()
    A.skin(v2_ob, arm)
    rig, acts = A.key_cycles(arm)
    v2_bl = [T.BL(q) for q in m2.p]
    src = load_source()
    fit_to(src, v2_bl)
    # (the cut: the grin kept denser - the teeth must stay teeth)
    vg = src.vertex_groups.new(name="keep")
    mc = T.BL(T.MOUTH)
    for v in src.data.vertices:
        d = Vector(((v.co.x - mc.x) / 0.9, (v.co.y - mc.y) / 0.6, (v.co.z - mc.z) / 0.5)).length
        vg.add([v.index], 1.0 - 0.9 * (1.0 - G3.sstep(0.7, 1.3, d)), 'REPLACE')
    me = G3.decimate(src, TRIS)
    for p in me.polygons:
        p.use_smooth = True
    D3.SRC_TEX = SRC_TEX
    col = D3.source_vcols(me, src)
    vc = [0.0] * len(me.vertices)
    me, col, vc, vuv = G3.unwrap_split(me, col, vc)
    me.name = "tank_v3"
    ob = D3.make_object(me, col, vc)
    ob.name = "tank_v3"
    G3.SRC_TEX = SRC_TEX
    G3.TEX_PNG = TEX_PNG
    G3.TEX = TEX
    G3.AO_DIST = 0.18  # (m: its folds at its size)
    G3.warm_source = lambda s: None
    img = G3.bake_texture(ob, src)
    G3.vcol_from_texture(ob, img)
    # The v2's per-vertex data from its nearest vertex.
    kd = KDTree(len(v2_bl))
    for i, p in enumerate(v2_bl):
        kd.insert(p, i)
    kd.balance()
    near = [kd.find(v.co)[1] for v in ob.data.vertices]
    m = TX.Model([])
    m.p = [Vector((v.co.x, v.co.z, v.co.y)) for v in ob.data.vertices]  # (Godot frame)
    m.col = [tuple(d.color)[:3] for d in ob.data.color_attributes["Col"].data]
    m.alpha = [m2.alpha[j] for j in near]
    m.bw = [dict(m2.bw[j]) for j in near]
    for k in TX.ATTRS:
        m.att[k] = [m2.att[k][j] for j in near]
    ob.data.calc_loop_triangles()
    m.f = [(t.vertices[0], t.vertices[2], t.vertices[1]) for t in ob.data.loop_triangles]  # (Godot's CCW: the axis swap mirrors)
    uvl = ob.data.uv_layers["TexUV"].data
    m.vuv = [None] * len(m.p)
    for lp, d in zip(ob.data.loops, uvl):
        m.vuv[lp.vertex_index] = d.uv.copy()
    key = {}
    m.att["src"] = []
    for q in m.p:
        k = (round(q.x, 4), round(q.y, 4), round(q.z, 4))
        m.att["src"].append(key.setdefault(k, len(key)))
    print("MESH v3 verts %d tris %d" % (len(m.p), len(m.f)))
    bpy.data.objects.remove(ob)
    bpy.data.objects.remove(src)
    bpy.data.objects.remove(v2_ob)
    mat = TX.tex_material(bpy.data.images.load(TEX_PNG, check_existing=True), "tank_v3")
    mesh_ob = TX.to_object("tank_v3", m, material=mat)
    uv2 = mesh_ob.data.uv_layers.new(name="UVMap")
    for lp, d in zip(mesh_ob.data.loops, uv2.data):
        d.uv = m.vuv[lp.vertex_index]
    A.skin(mesh_ob, arm)
    # The LODs: the Destroyer v3's way (destroyer_v3.lod_lists: its far ones through a coarse remesh),
    # as v2's (mid, low) index lists, Godot's winding.
    tmp = bpy.data.objects.new("lodsrc", mesh_ob.data.copy())
    bpy.context.scene.collection.objects.link(tmp)
    ga = tmp.data.attributes.new("grp", 'INT', 'POINT')
    ga.data.foreach_set("value", [int(k) for k in m.att["kind"]])
    D3.LOD_VOXEL = 0.12
    lists = D3.lod_lists(tmp, [(1200, 0.0), (430, 0.0), (110, 0.0)], lambda g: 0)
    bpy.data.objects.remove(tmp)

    def gw(lst):
        return [lst[i + k] for i in range(0, len(lst), 3) for k in (0, 2, 1)]
    mid, low = gw(lists[1]), gw(lists[2])
    print("LOD mid %d low %d tris" % (len(mid) // 3, len(low) // 3))
    EX.lod_chain = lambda _m: (mid, low)
    A.bake(m, mesh_ob, arm, acts, out_dir)
    this = sys.modules[A.__name__]
    for o in EX.CORPSES:
        cm = EX.corpse(this, m, o)
        d = os.path.join(out_dir, "corpse_" + o["name"])
        os.makedirs(d, exist_ok=True)
        EX.write_static(cm, os.path.join(d, "mesh.json"))
    EX.export_hand(m, out_dir)
    os.makedirs(os.path.dirname(BLEND), exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=BLEND)
    return m, mesh_ob, arm, acts


def main():
    out = T._arg("--out")
    m, mesh_ob, arm, acts = build(out)
    rd = T._arg("--render")
    if rd:
        A.clip(mesh_ob, arm, acts, rd, [("idle", 1), ("walk", 1), ("run", 1), ("cling", 1), ("death", 1)])


if __name__ == "__main__":
    main()
