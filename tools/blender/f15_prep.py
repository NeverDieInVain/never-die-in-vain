"""EXcaliburK117's F-15 (his own work file, "F-15 fixed from excalibur 27-11-2026.blend": the Developer 2026-12-03, "prepare the F15
for entering in game") made ready for tools/blender/f4_excalibur_rig.py, which was written for his released FBX models.

His work file differs from those: every part is a top-level object with its own origin and LIVE modifiers (mirror, subdivision,
solidify, geometry nodes), the machine stands 20 m off the origin beside a camera, a lamp and a spare forearm, and each hand is ONE
mesh (a palm and fifteen finger segments as loose shells). Here: the modifiers applied (subdivision at one level), every part's own
transform baked into its mesh, the machine moved onto the origin, the spares deleted, and the hands, the jump units and their mounts
split into their shells, named (the rig script's MODELS "f15" names them); and the two boxes under each hip skirt's outer edge changed for the lore
sheet's three compartments (hip_pods):

  f15_palm.<S>, f15_fing<f><k>.<S>  the palm; finger f (0 the thumb, 1..4 from the front of the fist back), segment k (0 at the palm)
  f15_unit<i>.<S>, f15_mount<i>.<S> the jump unit's and its mount's shells, biggest first (unit 0, the body: its intake's and
                                    nozzle's faces made dark, dark_ends)

<S> is L for the machine's left (+X: it faces -Y) and R. Everything else keeps his own name.

Run: blender -b "<his .blend>" -P tools/blender/f15_prep.py -- <out .blend>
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
SHIFT = Vector((20.0, -20.0, 0.0))  # (his centre parts' own origins sit at x -20, y 20)
# (the Developer 2026-12-03: the F-4 is meant to be 17.1 m and the F-15 18 m, "the F15 wants scaling up a tad", "use ratio": his
# F-15 stood 16.57 m beside his F-4's 16.73 m; made 18 / 17.1 of the F-4's height, 17.61 m. The F-4 is left as it is.)
SCALE = 1.063
SPARE = {"立方体.077"}  # (a spare forearm 48 m off to the side)
HANDS = {"立方体.030": "L", "立方体.032": "R"}
UNITS = {"平面.002": "L", "平面.001": "R"}
MOUNTS = {"球体.001": "L", "球体.002": "R"}
DARK = "关节黑"  # (his joint black: the jump units' intake and nozzle, the Developer 2026-12-03: "it needs nozzle and intakes, shaped to the geometry which isnt really circular")

sc = bpy.context.scene
for o in list(bpy.data.objects):
    if o.type != "MESH" or o.name in SPARE:
        bpy.data.objects.remove(o)
for o in bpy.data.objects:
    for m in o.modifiers:
        if m.type == "SUBSURF":
            m.levels = min(m.levels, 1)
        if m.type == "ARMATURE":  # (their armature is gone from the file: nothing to follow)
            m.show_viewport = False
bpy.context.view_layer.update()
dg = bpy.context.evaluated_depsgraph_get()
done = {}
for o in list(bpy.data.objects):
    me = bpy.data.meshes.new_from_object(o.evaluated_get(dg), preserve_all_data_layers=True, depsgraph=dg)
    mw = Matrix.Scale(SCALE, 4) @ Matrix.Translation(SHIFT) @ o.matrix_world
    me.transform(mw)
    if mw.to_3x3().determinant() < 0:
        me.flip_normals()
    done[o.name] = me
for o in list(bpy.data.objects):
    o.modifiers.clear()
    o.data = done[o.name]
    o.parent = None
    o.matrix_world = Matrix.Identity(4)
bpy.context.view_layer.update()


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


def dark_ends(o, dark):
    """The jump unit's intake and nozzle. His unit has both modelled: a rectangular pocket between the upper and lower flap at each
    end of the body (1.2 m deep at the top, 1.6 m at the bottom), in the body's own pale material, so they read as closed. Their
    faces get the dark material: a face with the unit's skin on BOTH sides of a point just off it, across the flaps, within the
    body's width of its middle line. One flap is longer than the other: its inner face, one polygon from the pocket's floor to its tip, is dark
    whole (every face past the pocket's floor that looks in at the body's own line)."""
    me = o.data
    if dark.name not in [m.name for m in me.materials if m]:
        me.materials.append(dark)
    di = [m.name if m else "" for m in me.materials].index(dark.name)
    zs = [v.co.z for v in me.vertices]
    lo, hi = min(zs), max(zs)
    mid = np.array([v.co[:] for v in me.vertices if lo + 0.55 * (hi - lo) < v.co.z < lo + 0.72 * (hi - lo)])
    c = Vector(mid.mean(0))
    w, V = np.linalg.eigh(np.cov((mid[:, :2] - mid.mean(0)[:2]).T))
    u, m = Vector((V[0, 1], V[1, 1], 0.0)), Vector((V[0, 0], V[1, 0], 0.0))  # (along the wings; across the flaps)
    body = np.array([v.co[:] for v in me.vertices if abs((v.co - c).dot(u)) < 0.95 * SCALE])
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
            if abs((fc - c).dot(u)) > 0.95 * SCALE:
                continue
            q = fc + f.normal * 0.04
            if all(tree.ray_cast(q, d, 2.2 * SCALE)[0] is not None for d in (m, -m)):
                out.append(f)
        return out

    def inward(f, g):
        fc = f.calc_center_median()
        h = g + a * (fc - g).dot(a) - fc  # (to the pocket's own middle line: it lies off the body's)
        return abs((fc - c).dot(u)) < 0.95 * SCALE and h.length > 0.02 and f.normal.dot(h.normalized()) > 0.3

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
        s = 1.0 if (f.calc_center_median() - c).dot(a) > 0 else -1.0
        if f in got or (s in lips and inward(f, mids[s]) and all(lips[s] - 0.03 <= s * (v.co - c).dot(a) for v in f.verts)):
            f.material_index = di
            n += 1
    bm.to_mesh(me)
    bm.free()
    return n


HIPS = "立方体.087"  # (the two hip skirts, one object: each an arch over the hip, a flat plate hanging at its front, two boxes under its outer edge)


def hip_pods(o):
    """The hip skirts' compartments (the Developer 2026-12-03, from the lore sheet's Type-89 and his paint-over of the skirt: "they
    slot in under the hip skirt", three in a row along its outer side; not on the front, where I had first put them). His two
    tapered boxes under each skirt's outer edge are taken off, and in their place three long boxes of a tall eight-sided section side by side, lying
    across under the skirt, their ends (the tall octagons) just inside its outer side (the Developer: "they are vaguely black octagonl cylinders, quite long"; I stood them
    upright first: "they need rotating 90 degrees, so they sit under the hip skirt"). The cylinders a dark metal
    (a material of his others' name for it, the exporter's "groove").
    The flat plate hanging at the skirt's front stays."""
    names = [m.name if m else "" for m in o.data.materials]
    back = names.index("基础色-2")
    o.data.materials.append(bpy.data.materials.get("金属色") or bpy.data.materials.new("金属色"))
    dark = len(o.data.materials) - 1
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bm.verts.ensure_lookup_table()
    seen, plates = set(), []
    for v in bm.verts:
        if v.index in seen:
            continue
        st, comp = [v], []
        seen.add(v.index)
        while st:
            x = st.pop()
            comp.append(x)
            for e in x.link_edges:
                y = e.other_vert(x)
                if y.index not in seen:
                    seen.add(y.index)
                    st.append(y)
        if len(comp) == 8:  # (his two small boxes under the skirt's outer edge, each side)
            plates.append(comp)
    assert len(plates) == 4, len(plates)
    made = []
    sides = {sx: [v for comp in plates for v in comp if v.co.x * sx > 0] for sx in (1.0, -1.0)}
    for sx, vs in sides.items():
        ys = [v.co.y for v in vs]
        org = Vector((sx * max(abs(v.co.x) for v in vs), (min(ys) + max(ys)) * 0.5, max(v.co.z for v in vs)))
        made.append((org, Vector((0, 1, 0)), Vector((0, 0, 1)), Vector((sx, 0, 0))))
        bmesh.ops.delete(bm, geom=vs, context="VERTS")
    k = SCALE
    skin = BVHTree.FromBMesh(bm)  # (the skirts as they are, before the compartments: to keep these under their top)
    n0 = len(bm.verts)
    for org, w, u, n in made:
        def at(x, y, z):
            return org + w * x + u * y + n * z

        def canister(cx, a, b, length):
            """A long box of a tall eight-sided section (half width a, half height b, its corners cut), lying across under the skirt:
            its outer end, the tall octagon, facing out just proud of the skirt's side; the rest in under the skirt toward the
            body; its top against the skirt's underside."""
            c = 0.36 * a
            sec = [(a - c, b), (a, b - c), (a, -b + c), (a - c, -b), (-a + c, -b), (-a, -b + c), (-a, b - c), (-a + c, b)]
            rings = []
            for z, s in ((0.0, 0.84), (-0.07 * k, 1.0), (-length + 0.07 * k, 1.0), (-length, 0.84)):
                rings.append([bm.verts.new(at(cx + x * s, -b + y * s + UP, z - IN)) for x, y in sec])
            fs = [bm.faces.new(rings[0]), bm.faces.new(rings[-1])]
            for a_, b_ in zip(rings, rings[1:]):
                fs += [bm.faces.new((a_[i], a_[(i + 1) % 8], b_[(i + 1) % 8], b_[i])) for i in range(8)]
            for f in fs:
                f.material_index = dark

        # (the Developer 2026-12-03, after his paint-over's size (0.94 m wide, 1.38 m tall, proud of the skirt): "make it much smaller
        # and more tucked in and discrete, so it doenst protrude out": 0.7 m wide, 1.06 m tall, their ends set IN 0.12 m behind
        # the skirt's side face (his old boxes, the origin here, stood 0.25 m proud of it), their tops UP 0.1 m into its underside)
        a, b, gap, length = 0.33 * k, 0.5 * k, 0.05 * k, 0.9 * k  # (0.55 x 0.74 m first: "not that much smaller i suppose, see reference")
        # ("push them higher ... just put them higher up behind it": the skirt's side casing, which the sheet's machine doesn't
        # have; their bottoms 0.6 m higher than before, their upper part behind it, the rest showing under its edge)
        IN, UP = 0.37 * k, 0.6 * k
        for i in (-1, 0, 1):
            canister(i * (2 * a + gap) - 0.3 * k, a, b, length)
    # (a cheap fix, the Developer 2026-12-03: "fix any clipipng with a cheap hack / dirty workaround": pushed up behind the casing
    # their tops came out through the skirt's sloping top, so any point of theirs above the skirt's top surface is pulled down to
    # 0.08 m under it)
    bm.verts.ensure_lookup_table()
    for v in bm.verts[n0:]:
        hit = skin.ray_cast(Vector((v.co.x, v.co.y, v.co.z + 5.0)), Vector((0, 0, -1)), 10.0)[0]
        if hit is not None and v.co.z > hit.z - 0.08 * k:
            v.co.z = hit.z - 0.08 * k
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    bm.to_mesh(o.data)
    bm.free()


hip_pods(bpy.data.objects[HIPS])


# THE SHOULDER BLOCKS 5% BIGGER (the Developer 2026-12-04: "so the shoulder bnlocks are too small", then of mock-ups at 20% and with
# the top slab run in toward the head: "try 5% scale up", "bit in red extends too far, leave it as in the original, but keep the
# rest", and his paint-over): each block and the piece inside it grown about the block's inner end, which stays where he modelled
# it (the gap to the head as his); all of the growth outward, up and down.
BLOCK_K = float(os.environ.get("F15_BLOCK_K", "1.05"))
for big_n, in_n in (("立方体.095", "立方体.094"), ("立方体.093", "立方体.092")):
    big = bpy.data.objects[big_n]
    xi = min(abs(v.co.x) for v in big.data.vertices)
    inner = [v.co for v in big.data.vertices if abs(v.co.x) < xi + 0.15]
    piv = sum(inner, Vector()) / len(inner)
    for o in (big, bpy.data.objects[in_n]):
        for v in o.data.vertices:
            v.co = piv + (v.co - piv) * BLOCK_K
        o.data.update()
    print("F15PREP", "shoulder block", big.name, "x", BLOCK_K, "about its inner end", [round(c, 2) for c in piv])

# THE FEET'S TOE-OUT (the Developer 2026-12-04, flying it: "feet are splayed out to the sides"): he modelled each foot turned 16
# degrees out from straight ahead (the F-4's point straight). Each foot's pieces turned in about the upright line through its
# ankle joint's top, to TOE_OUT degrees.
TOE_OUT = float(os.environ.get("F15_TOE_OUT", "5.0"))
for sx in (1.0, -1.0):
    foot = [o for o in bpy.data.objects if o.type == "MESH" and o.data.vertices and max(v.co.z for v in o.data.vertices) < 3.8
            and sum(v.co.x for v in o.data.vertices) * sx > 0.0 and min(abs(v.co.x) for v in o.data.vertices) > 0.5]
    pts = np.array([v.co[:2] for o in foot for v in o.data.vertices])
    w, V = np.linalg.eigh(np.cov((pts - pts.mean(0)).T))
    ax = V[:, 1] if V[1, 1] < 0 else -V[:, 1]  # (the foot's long line, toes first: -y)
    now = math.degrees(math.atan2(ax[0] * sx, -ax[1]))  # (degrees out)
    joint = max(foot, key=lambda o: max(v.co.z for v in o.data.vertices))
    zt = max(v.co.z for v in joint.data.vertices)
    top = [v.co for v in joint.data.vertices if v.co.z > zt - 0.4]
    piv = Vector((sum(c.x for c in top) / len(top), sum(c.y for c in top) / len(top), 0.0))
    R = Matrix.Rotation(math.radians(-(now - TOE_OUT) * sx), 3, "Z")
    for o in foot:
        for v in o.data.vertices:
            v.co = piv + R @ (v.co - piv) + Vector((0.0, 0.0, 0.0))
            v.co.z = v.co.z
        o.data.update()
    print("F15PREP", "foot", "L" if sx > 0 else "R", [o.name for o in foot], "toe-out", round(now, 1), "to", TOE_OUT)

# THE ANKLE JOINTS IN TWO (the Developer 2026-12-03 / 04, of a dark lump through the lower shin, then flying it: "seems to be from
# the ankle or shin bone", "still some ankle bone clipping when moving a round"): each foot's black joint piece runs from the sole
# to 1.4 m up inside the shin, and the foot turns about its middle (his foot cage's own pivot is at that height). Whole on the foot,
# its top stood still while the shin leaned and came out through it. Cut level at the pivot: the top a part of its own
# ("f15_anktop.<S>", the rig hangs it on the shin: MODELS "leg_chain"), the bottom the foot's as before.
ANKLE_Z = 1.83 * SCALE
# (the top cut ANK_DROP lower than the foot's: in game the foot hangs RIG_F15 foot_fix.y (0.26 m) under its modelled place, so the
# two halves meet there; cut at the same level a 0.26 m gap showed the sky through the ankle, the Developer 2026-12-10)
ANK_DROP = float(os.environ.get("F15_ANK_DROP", "0.26"))
for o in [x for x in bpy.data.objects if x.type == "MESH" and len(x.data.vertices) == 378]:
    zs = [v.co.z for v in o.data.vertices]
    if min(zs) < 0.2 or max(zs) > 3.8 or max(zs) - min(zs) < 2.0:
        continue
    s = "L" if sum(v.co.x for v in o.data.vertices) > 0 else "R"
    lo, hi, _mid = box(o)
    print("F15PREP", o.name, "ankle joint box centre (his units)", [round((lo[i] + hi[i]) / 2 / SCALE, 3) for i in range(3)])
    top = o.copy()
    top.data = o.data.copy()
    top.name = "f15_anktop." + s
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
    print("F15PREP", o.name, "cut at the ankle:", len(o.data.vertices), "verts the foot's,", len(top.data.vertices), "the shin's", top.name)

# THE KNEE GUARDS' TOPS (the Developer 2026-12-03: "can you make hte top shorter", of a guard shrunk whole: "your edit to the whole
# size makes it not fit into the kneecap socket properly"): only the part of each plate above its wide shoulder is shortened, along
# the plate's own line; from the shoulder down to the tip in the kneecap socket it is as he modelled it, its width and lean too.
KG_TOP = float(os.environ.get("F15_KG_TOP", "0.85"))  # (the upper part's length, of his: 0.5 m off the top end, "try the 0.5"; 0.75 shown too)
for kg in ("立方体.033", "立方体.091"):
    g = bpy.data.objects[kg]
    ws = [v.co.copy() for v in g.data.vertices]
    zl, zh = min(p.z for p in ws), max(p.z for p in ws)
    cx = sum(p.x for p in ws) / len(ws)
    wide = max(ws, key=lambda p: abs(p.x - cx) if p.z < zl + 0.5 * (zh - zl) else -1.0)
    ring = [p for p in ws if abs(p.z - wide.z) < 0.2]
    sh = sum(ring, Vector()) / len(ring)
    top = [p for p in ws if p.z > zh - 0.3]
    ax = (sum(top, Vector()) / len(top) - sh).normalized()
    for v, p in zip(g.data.vertices, ws):
        d = (p - sh).dot(ax)
        if d > 0.05:
            v.co = p - ax * d * (1.0 - KG_TOP)
    g.data.update()
    print("F15PREP", "knee guard top", KG_TOP, "now", round(max(v.co.z for v in g.data.vertices) - zl, 2), "m tall, was", round(zh - zl, 2))
print("F15PREP hip compartments on", HIPS.encode("unicode_escape").decode())

for name, s in HANDS.items():
    parts = shells(bpy.data.objects[name])
    palm = max(parts, key=lambda n: (box(n)[1] - box(n)[0]).length)
    segs = [n for n in parts if n is not palm]
    assert len(segs) == 15, (name, len(segs))
    palm.name = "f15_palm." + s
    segs.sort(key=lambda n: -box(n)[2].z)
    thumb, rest = segs[:3], segs[3:]  # (the thumb lies across the top of the fist: its three segments are the highest)
    tips = sorted(rest, key=lambda n: -(box(n)[1].z - box(n)[0].z))[:4]  # (the tips stand upright, back up the palm)
    rest = [n for n in rest if n not in tips]
    rest.sort(key=lambda n: -abs(box(n)[2].x))
    bases, mids = rest[:4], rest[4:]  # (the bases run in from the palm's outer edge)
    for f, k, n in [(0, k, n) for k, n in enumerate(thumb)] + [(f + 1, k, n) for k, grp in enumerate((bases, mids, tips))
                                                              for f, n in enumerate(sorted(grp, key=lambda n: box(n)[2].y))]:
        n.name = "f15_fing%d%d.%s" % (f, k, s)
    print("F15PREP hand", s, "palm", [round(x, 2) for x in box(palm)[2]], "thumb", [n.name for n in thumb])
for table, tag in ((UNITS, "unit"), (MOUNTS, "mount")):
    for name, s in table.items():
        for i, n in enumerate(shells(bpy.data.objects[name])):
            n.name = "f15_%s%d.%s" % (tag, i, s)
            if tag == "unit" and i == 0:
                print("F15PREP", n.name, "intake and nozzle:", dark_ends(n, bpy.data.materials[DARK]), "faces dark")
            lo, hi, c = box(n)
            print("F15PREP", n.name, len(n.data.polygons), "faces", [round(x, 2) for x in lo], [round(x, 2) for x in hi], [m.name for m in n.data.materials if m])
# (the Developer 2026-12-03: "i think a balljoint clips throuhg here"; I shrank it, then moved it in out of sight; then, of the
# F-4's: "it would look better being brought out of the body by a cm or so, so there is no white clippign across the ball joint".
# The ball at the body's end of each jump unit's mount arm sat inside the rear hip plate, only 0.04 m of it standing out through
# the plate's back face, a dark dot above the arm. Moved OUT along that face's direction (measured: out is (0, 0.9, -0.43)) by
# BALL_OUT, so its middle is on the face and its outer half shows as the arm's joint.)
BALL_OUT = 0.15  # (0.23, its middle on the face, first: "sink it back in a little more")
for s in "LR":
    uc = box(bpy.data.objects["f15_unit0." + s])[2]
    ball = max((bpy.data.objects["f15_mount%d.%s" % (i, s)] for i in (1, 2)), key=lambda n: (box(n)[2] - uc).length)
    for v in ball.data.vertices:
        v.co += Vector((0.0, 0.9, -0.43)) * BALL_OUT
    print("F15PREP", ball.name, "moved out", BALL_OUT)
# THE JUMP UNITS' TAILS LONGER (the Developer 2026-12-04: "try a few variants where the tailfin is extended", "extended length wise
# so its longer", his paint-over of the boom between the wing and the fin, then of a close-up sheet of 0.5 to 2 m: "try 1 metre
# and compare to the models backshot"): all four tail fins of each unit moved TAIL_M down the unit's long line, at their own
# size and shape: the two that are parts of their own whole, the two that are part of the unit with the lower ends of its booms
# (its points below the wings and out from its body, not its nozzle's), the booms and the fins' tapered tops stretching to them.
TAIL_M = float(os.environ.get("F15_TAIL_M", "1.0"))
for s in "LR":
    u0 = bpy.data.objects["f15_unit0." + s]
    P0 = np.array([v.co[:] for v in u0.data.vertices])
    w0, V0 = np.linalg.eigh(np.cov((P0 - P0.mean(0)).T))
    axis, mid = Vector(V0[:, 2]), Vector(P0.mean(0))
    axis = axis if axis.z < 0 else -axis  # (nose to tail: downward)
    darkv = {vi for f in u0.data.polygons if u0.data.materials[f.material_index].name == DARK for vi in f.vertices}
    moved = 0
    for v in u0.data.vertices:
        c = v.co - mid
        if v.index not in darkv and v.co.z < 7.9 and (c - axis * c.dot(axis)).length > 1.05:
            v.co += axis * TAIL_M
            moved += 1
    u0.data.update()
    for i in (1, 2):
        fin = bpy.data.objects.get("f15_unit%d.%s" % (i, s))
        if fin is not None:
            for v in fin.data.vertices:
                v.co += axis * TAIL_M
            fin.data.update()
    print("F15PREP", "jump unit", s, "tail", TAIL_M, "m longer:", moved, "of the unit's points and its two fin parts moved")

# THE JUMP UNITS' EDGE LINES (the Developer 2026-12-04: "adding a bit of detail so its not so plainand flat"; of the model kit:
# "its stuff like contour lines around the edges of the fings"; of the lines painted into the bake: "that looks bad, texturing
# the detail doesnt work"; then, circling the wings and the tail fins on GPT's sheet: "yes try just basic edge lines for now").
# Cut into the mesh: on each wing and each tail fin, both faces, a narrow groove running round just inside its edge (a border
# left standing EDGE_IN wide, the groove EDGE_W wide and EDGE_D deep, the middle back up level). The body's own plates left plain.
EDGE_IN, EDGE_W, EDGE_D = 0.1, 0.04, 0.02
EDGE_ROOT = 1.5  # m from the unit's long line: nearer than this a wing's edge is its root, on the body
EDGE_TIP = 2.0  # m from the unit's long line: a wing panel whose middle is nearer than this is an inner one
EDGE_WING_Z = 8.5 * SCALE / 1.063  # (above this the unit's faces are its wings; below, its own tail fins)
for s in "LR":
    u0 = bpy.data.objects["f15_unit0." + s]
    P0 = np.array([v.co[:] for v in u0.data.vertices])
    w0, V0 = np.linalg.eigh(np.cov((P0 - P0.mean(0)).T))
    axis, mid = Vector(V0[:, 2]), Vector(P0.mean(0))  # (the unit's long line)
    cut = 0
    for i in range(3):
        o = bpy.data.objects.get("f15_unit%d.%s" % (i, s))
        if o is None:
            continue
        bm = bmesh.new()
        bm.from_mesh(o.data)
        dark = [k for k, m in enumerate(o.data.materials) if m and m.name == DARK]
        faces = []
        for f in bm.faces:
            if f.calc_area() < 0.9 or f.material_index in dark:
                continue
            c = f.calc_center_median() - mid
            out = (c - axis * c.dot(axis)).length
            if i > 0 or out > 1.2:  # (the fins whole; of the unit itself, the faces out from its body: the wings, its own fins)
                # (not the wings' inner panels, the ones that run in to the body and the upright strake: cut up for a groove, the
                # baked shadow along the strake came out a jagged stripe; the Developer 2026-12-04, circling them: "undo whatever
                # you did that caused what I circled in red, but keep the highlight panels on the wingtip bits". Left as he
                # modelled them: only the wingtip panels and the tail fins carry the line)
                if i == 0 and out < EDGE_TIP and f.calc_center_median().z > EDGE_WING_Z:
                    continue
                faces.append(f)
        bmesh.ops.inset_individual(bm, faces=faces, thickness=EDGE_IN, depth=0.0, use_even_offset=True)
        bmesh.ops.inset_individual(bm, faces=[f for f in faces if f.is_valid], thickness=EDGE_W, depth=-EDGE_D, use_even_offset=True)
        floor = {v: f.normal.copy() for f in faces if f.is_valid for v in f.verts}  # (the groove's floor: these points, sunk)
        bmesh.ops.inset_individual(bm, faces=[f for f in faces if f.is_valid], thickness=EDGE_W, depth=EDGE_D, use_even_offset=True)
        if i == 0:
            # (no groove along a wing's root, against the unit's body: sunk there it made a crease the baked shading drew as a
            # jagged dark stripe; the Developer 2026-12-04, circling the roots: "red circle areas have come out looking messy".
            # The floor's points within EDGE_ROOT of the unit's long line are brought back up level: the line runs round the
            # wing's free edges only)
            for v, n in floor.items():
                c = v.co - mid
                if v.is_valid and (c - axis * c.dot(axis)).length < EDGE_ROOT:
                    v.co += n * EDGE_D
        cut += len(faces)
        bm.to_mesh(o.data)
        bm.free()
        o.data.update()
    print("F15PREP", "jump unit", s, "edge lines on", cut, "faces")
# THE JUMP UNITS SMALLER (the Developer 2026-12-04, of the units with their tails 1 m longer, from behind beside the F-4: "the
# proportion of hte jump unit looks right but now I think its overall size is too big"; of a sheet at 92 / 85 / 78%: "ok put
# 85% in"): each unit whole (its two fin parts with it, the lines cut in it too) made UNIT_K of its size about the joint its
# mount arm holds it by (the arm's ball at the unit), so it hangs from the same place; the arm and its balls as they were.
UNIT_K = float(os.environ.get("F15_UNIT_K", "0.85"))
for s in "LR":
    us = [bpy.data.objects[n] for n in ("f15_unit0." + s, "f15_unit1." + s, "f15_unit2." + s) if n in bpy.data.objects]
    uc = box(us[0])[2]
    ball = min((bpy.data.objects["f15_mount%d.%s" % (i, s)] for i in (1, 2)), key=lambda n: (box(n)[2] - uc).length)
    piv = box(ball)[2]
    for o in us:
        for v in o.data.vertices:
            v.co = piv + (v.co - piv) * UNIT_K
        o.data.update()
    print("F15PREP", "jump unit", s, "x", UNIT_K, "about", ball.name, [round(c, 2) for c in piv], "now", [round(c, 2) for c in (box(us[0])[1] - box(us[0])[0])])
lo = Vector([min(box(o)[0][i] for o in bpy.data.objects) for i in range(3)])
hi = Vector([max(box(o)[1][i] for o in bpy.data.objects) for i in range(3)])
print("F15PREP", len(bpy.data.objects), "parts", sum(len(o.data.polygons) for o in bpy.data.objects), "faces; box", [round(x, 2) for x in lo], [round(x, 2) for x in hi])
bpy.ops.wm.save_as_mainfile(filepath=OUT)
