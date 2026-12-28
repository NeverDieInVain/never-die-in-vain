"""EXcaliburK117's Type-94 Shiranui (his WIP, "Type-94 Shiranui.blend", the same mesh as his Sketchfab release, CC-BY 4.0: the
Developer 2026-12-12, "find the shiranui model excalibur did and put it in game") made ready for tools/blender/f4_excalibur_rig.py.

As his F-15's file (tools/blender/f15_prep.py, whose steps these are): every part a top-level object with live modifiers, each hand,
jump unit and mount ONE mesh. Here: the modifiers applied (subdivision at one level), every part's transform baked into its mesh, the
spares deleted, and the hands, the jump units and their mounts split into their shells, named (MODELS "t94" names them):

  t94_palm.<S>, t94_fing<f><k>.<S>  the palm; finger f (0 the thumb, 1..4 from the front of the fist back), segment k (0 at the palm)
  t94_unit<i>.<S>, t94_mount<i>.<S> the jump unit's and its mount's shells, biggest first
  t94_anktop.<S>                    the ankle joint's top half (the shin's)

<S> is L for the machine's left (+X: it faces -Y) and R. Everything else keeps his own name. It stands on the origin already.

Run: blender -b "<his .blend>" -P tools/blender/t94_prep.py -- <out .blend>
"""
import math
import os
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

OUT = sys.argv[sys.argv.index("--") + 1]
# (the Developer 2026-12-12: "shiranui should wind up taller than the f15 by a metre": as he modelled it only its antennas stood over
# the F-15 (shoulder blocks 18.80 m up to the F-15's 18.79, the head's top 18.4 to 18.6); at 1.06 its shoulders are 1.1 m and its head
# 0.9 m over it. Laid on at the end: every measure in this file is his model's own.)
SCALE = float(os.environ.get("T94_SCALE", "1.06"))
SPARE = {"立方体.012", "立方体.013", "平面.003", "平面.002"}  # (three off to the side; the last the right jump unit a second time, in the same place)
HANDS = {"立方体.016": "L", "立方体.011": "R"}
UNITS = {"平面.004": "L", "平面.001": "R"}
MOUNTS = {"球体.003": "L", "球体.004": "R"}
ANKLES = {"立方体.027": "L", "立方体.049": "R"}
FEET = {"L": ("立方体.027", "立方体.028", "立方体.029", "立方体.031"), "R": ("立方体.049", "立方体.050", "立方体.052", "立方体.053")}
DARK = "关节黑"  # (his joint black)

sc = bpy.context.scene
for o in list(bpy.data.objects):
    if o.type != "MESH" or o.name in SPARE:
        bpy.data.objects.remove(o)
for o in bpy.data.objects:
    for m in o.modifiers:
        if m.type == "SUBSURF":
            m.levels = min(m.levels, 1)
        if m.type == "ARMATURE":
            m.show_viewport = False
bpy.context.view_layer.update()
dg = bpy.context.evaluated_depsgraph_get()
done = {}
for o in list(bpy.data.objects):
    me = bpy.data.meshes.new_from_object(o.evaluated_get(dg), preserve_all_data_layers=True, depsgraph=dg)
    me.transform(o.matrix_world)
    if o.matrix_world.to_3x3().determinant() < 0:
        me.flip_normals()
    done[o.name] = me
for o in list(bpy.data.objects):
    o.modifiers.clear()
    o.data = done[o.name]
    o.parent = None
    o.matrix_world = Matrix.Identity(4)
bpy.context.view_layer.update()
OB = bpy.data.objects


def shells(o):
    """The object's loose shells as new objects (the object itself removed), biggest first."""
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bm.verts.ensure_lookup_table()
    seen, groups = set(), []
    for v in bm.verts:
        if v.index in seen:
            continue
        st, comp = [v], set()
        seen.add(v.index)
        while st:
            x = st.pop()
            comp.add(x.index)
            for e in x.link_edges:
                y = e.other_vert(x)
                if y.index not in seen:
                    seen.add(y.index)
                    st.append(y)
        groups.append(comp)
    bm.free()
    out = []
    for comp in groups:
        b2 = bmesh.new()
        b2.from_mesh(o.data)
        bmesh.ops.delete(b2, geom=[v for v in b2.verts if v.index not in comp], context="VERTS")
        me = bpy.data.meshes.new(o.name + "_shell")
        b2.to_mesh(me)
        b2.free()
        for m in o.data.materials:
            me.materials.append(m)
        n = bpy.data.objects.new(o.name + "_shell", me)
        sc.collection.objects.link(n)
        out.append(n)
    bpy.data.objects.remove(o)
    return sorted(out, key=lambda n: -sum(p.area for p in n.data.polygons))


def box(o):
    vs = [v.co for v in o.data.vertices]
    lo = Vector([min(v[i] for v in vs) for i in range(3)])
    hi = Vector([max(v[i] for v in vs) for i in range(3)])
    return lo, hi, (lo + hi) / 2


DARK_Z = (8.0, 12.6)  # (how far up the unit its pockets reach, his own measures: over them the lower flap runs on bare as the intake's tongue, under them the tail's fins)


def dark_ends(o, dark):
    """The jump unit's intake and nozzle, as the F-15's (f15_prep.py dark_ends: this is it): a rectangular pocket between the
    upper and lower flap at each end of the body, in the body's own pale material, so they read as closed. Their faces get the
    dark material: a face with the unit's skin on BOTH sides of a point just off it, across the flaps, within the body's width of
    its middle line; and every face past a pocket's floor that looks in at its own middle line."""
    me = o.data
    if dark.name not in [m.name for m in me.materials if m]:
        me.materials.append(dark)
    di = [m.name if m else "" for m in me.materials].index(dark.name)
    zs = [v.co.z for v in me.vertices]
    lo, hi = min(zs), max(zs)
    mid = np.array([v.co[:] for v in me.vertices if lo + 0.55 * (hi - lo) < v.co.z < lo + 0.72 * (hi - lo)])
    c = Vector(mid.mean(0))
    w, V = np.linalg.eigh(np.cov((mid[:, :2] - mid.mean(0)[:2]).T))
    # (along the wings; across the flaps: the one nearer front-to-back. The F-15's unit is flatter across its flaps than it's wide, this
    # one deeper: taken by size, its outer flap's grooved panel read as a pocket. The Developer 2026-12-12: "got the burnt metal surface
    # on the outer bit of the jump unit"; it's plain paint in his file)
    k = 0 if abs(V[1, 0]) > abs(V[1, 1]) else 1
    u, m = Vector((V[0, 1 - k], V[1, 1 - k], 0.0)), Vector((V[0, k], V[1, k], 0.0))
    body = np.array([v.co[:] for v in me.vertices if abs((v.co - c).dot(u)) < 0.95])
    w3, V3 = np.linalg.eigh(np.cov((body - body.mean(0)).T))
    a = Vector(V3[:, 2])  # (the body's own long line: it leans)
    a = a if a.z > 0 else -a
    bm = bmesh.new()
    bm.from_mesh(me)

    def pocket():
        bm.faces.ensure_lookup_table()
        tree = BVHTree.FromBMesh(bm)
        out = []
        for f in bm.faces:
            fc = f.calc_center_median()
            if abs((fc - c).dot(u)) > 0.95:
                continue
            q = fc + f.normal * 0.04
            if all(tree.ray_cast(q, d, 2.2)[0] is not None for d in (m, -m)):
                out.append(f)
        return out

    def inward(f, g):
        fc = f.calc_center_median()
        h = g + a * (fc - g).dot(a) - fc  # (to the pocket's own middle line: it lies off the body's)
        return abs((fc - c).dot(u)) < 0.95 and h.length > 0.02 and f.normal.dot(h.normalized()) > 0.3

    lips, mids = {}, {}
    got = set(pocket())
    for f in got:
        s = 1.0 if (f.calc_center_median() - c).dot(a) > 0 else -1.0
        ts = [s * (v.co - c).dot(a) for v in f.verts]
        lips[s] = min(lips.get(s, 1e9), min(ts))
        mids.setdefault(s, []).append((f.calc_center_median(), f.calc_area()))
    for s in mids:
        mids[s] = sum((p * w for p, w in mids[s]), Vector()) / sum(w for p, w in mids[s])
    n = 0
    for f in bm.faces:
        if not DARK_Z[0] < f.calc_center_median().z < DARK_Z[1]:
            continue
        s = 1.0 if (f.calc_center_median() - c).dot(a) > 0 else -1.0
        if f in got or (s in lips and inward(f, mids[s]) and all(lips[s] - 0.03 <= s * (v.co - c).dot(a) for v in f.verts)):
            f.material_index = di
            n += 1
    bm.to_mesh(me)
    bm.free()
    return n


# THE FEET'S TOE-OUT (as the F-15's, the Developer 2026-12-04, flying it: "feet are splayed out to the sides"): modelled turned out
# from straight ahead. Each foot's pieces turned in about the upright line through its ankle joint's top, to TOE_OUT degrees.
TOE_OUT = float(os.environ.get("T94_TOE_OUT", "5.0"))
for s, sx in (("L", 1.0), ("R", -1.0)):
    foot = [OB[n] for n in FEET[s]]
    pts = np.array([v.co[:2] for o in foot for v in o.data.vertices])
    w, V = np.linalg.eigh(np.cov((pts - pts.mean(0)).T))
    ax = V[:, 1] if V[1, 1] < 0 else -V[:, 1]  # (the foot's long line, toes first: -y)
    now = math.degrees(math.atan2(ax[0] * sx, -ax[1]))
    joint = foot[0]
    zt = max(v.co.z for v in joint.data.vertices)
    top = [v.co for v in joint.data.vertices if v.co.z > zt - 0.4]
    piv = Vector((sum(c.x for c in top) / len(top), sum(c.y for c in top) / len(top), 0.0))
    R = Matrix.Rotation(math.radians(-(now - TOE_OUT) * sx), 3, "Z")
    for o in foot:
        for v in o.data.vertices:
            v.co = piv + R @ (v.co - piv)
        o.data.update()
    lo = Vector([min(box(o)[0][i] for o in foot) for i in range(3)])
    hi = Vector([max(box(o)[1][i] for o in foot) for i in range(3)])
    print("T94PREP", "foot", s, "toe-out", round(now, 1), "to", TOE_OUT, "box", [round(x, 2) for x in lo], [round(x, 2) for x in hi])

# THE ANKLE JOINTS IN TWO (as the F-15's: whole on the foot, the joint's top stood still while the shin leaned and came out through
# it). Cut level at the pivot: the top a part of its own on the shin, the bottom the foot's.
ANKLE_Z = float(os.environ.get("T94_ANKLE_Z", "1.95"))
ANK_DROP = float(os.environ.get("T94_ANK_DROP", "0.2"))  # (the top reaches this much lower than the foot's does up: no gap between them as the foot turns)
for name, s in ANKLES.items():
    o = OB[name]
    lo, hi, mid = box(o)
    ring = [v.co for v in o.data.vertices if abs(v.co.z - ANKLE_Z) < 0.5]
    cen = sum(ring, Vector()) / max(1, len(ring))
    print("T94PREP", "ankle joint", s, "box centre", [round(x, 3) for x in mid], "z", round(lo.z, 2), round(hi.z, 2), "its middle at the pivot's height", [round(x, 3) for x in cen])
    top = o.copy()
    top.data = o.data.copy()
    top.name = "t94_anktop." + s
    for c in o.users_collection:
        c.objects.link(top)
    for ob, keep_up in ((o, False), (top, True)):
        bm = bmesh.new()
        bm.from_mesh(ob.data)
        r = bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=(0, 0, ANKLE_Z - (ANK_DROP if keep_up else 0.0)), plane_no=(0, 0, 1),
                                   clear_inner=keep_up, clear_outer=not keep_up)
        bmesh.ops.holes_fill(bm, edges=[e for e in r["geom_cut"] if isinstance(e, bmesh.types.BMEdge)], sides=0)
        bm.to_mesh(ob.data)
        bm.free()
        ob.data.update()

for name, s in HANDS.items():
    parts = shells(OB[name])
    palm = max(parts, key=lambda n: (box(n)[1] - box(n)[0]).length)
    segs = [n for n in parts if n is not palm]
    assert len(segs) == 15, (name, len(segs))
    palm.name = "t94_palm." + s
    segs.sort(key=lambda n: -box(n)[2].z)
    thumb, rest = segs[:3], segs[3:]  # (the thumb lies across the top of the fist: its three segments are the highest)
    tips = sorted(rest, key=lambda n: -(box(n)[1].z - box(n)[0].z))[:4]  # (the tips stand upright, back up the palm)
    rest = [n for n in rest if n not in tips]
    rest.sort(key=lambda n: -abs(box(n)[2].x))
    bases, mids = rest[:4], rest[4:]  # (the bases run in from the palm's outer edge)
    for f, k, n in [(0, k, n) for k, n in enumerate(thumb)] + [(f + 1, k, n) for k, grp in enumerate((bases, mids, tips))
                                                              for f, n in enumerate(sorted(grp, key=lambda n: box(n)[2].y))]:
        n.name = "t94_fing%d%d.%s" % (f, k, s)
        print("T94PREP", n.name, [round(x, 2) for x in box(n)[2]])
# (the two jump units are mirror images, their mount arms are not: the right one's ball sits half sunk in the unit's side, the left's
# 0.19 m off it. The left arm made the right one's mirror image.)
_l, _r = (OB[next(n for n, s in MOUNTS.items() if s == x)] for x in "LR")
_l.data = _r.data.copy()
_l.data.transform(Matrix.Scale(-1.0, 4, Vector((1, 0, 0))))
_l.data.flip_normals()
for table, tag in ((UNITS, "unit"), (MOUNTS, "mount")):
    for name, s in table.items():
        sh = shells(OB[name])
        if tag == "mount":  # (the arm, then its ball on the machine, then its ball on the unit)
            sh = [sh[0]] + sorted(sh[1:], key=lambda n: -box(n)[2].z)
        for i, n in enumerate(sh):
            n.name = "t94_%s%d.%s" % (tag, i, s)
            lo, hi, c = box(n)
            print("T94PREP", n.name, len(n.data.polygons), "faces", [round(x, 2) for x in lo], [round(x, 2) for x in hi], [m.name for m in n.data.materials if m])
            if tag == "unit" and i == 0:
                print("T94PREP", n.name, "intake and nozzle:", dark_ends(n, bpy.data.materials[DARK]), "faces dark")
for o in OB:
    o.data.transform(Matrix.Scale(SCALE, 4))
    o.data.update()
lo = Vector([min(box(o)[0][i] for o in OB) for i in range(3)])
hi = Vector([max(box(o)[1][i] for o in OB) for i in range(3)])
print("T94PREP", len(OB), "parts", sum(len(o.data.polygons) for o in OB), "faces; box", [round(x, 2) for x in lo], [round(x, 2) for x in hi])
bpy.ops.wm.save_as_mainfile(filepath=OUT)
