"""The Destroyer's crest, checked for what flickers and clips (any .blend from destroyer_v2.py):
  zfight: crest triangles with another surface's near-parallel triangle within 12 cm straight
          above / below them (not sharing a corner): two surfaces at one depth;
  interpenetrating: crest triangle pairs from different pieces (welded components; the seam
          tissue its own piece) that intersect; KINDS splits them by outer face / inner face / rim /
          tissue; PEN lines (rest pose) say where.
  blender -b --python tools/blender/destroyer_crestcheck.py -- <blend> [rest,cycle:frame,...]
(docs/art/beta/vat_pipeline.md, the crest rework.)"""
import bpy, sys, os, math
from mathutils import Vector
from mathutils.bvhtree import BVHTree

argv = sys.argv[sys.argv.index("--") + 1:]
bpy.ops.wm.open_mainfile(filepath=argv[0])
which = argv[1].split(",") if len(argv) > 1 else ["rest", "idle:0", "gallop:0", "gallop:7", "gallop:14", "gallop:21", "windup:12", "windup:24", "trot:6", "skid:4"]
arm = bpy.data.objects["DestroyerRig"]
ob = bpy.data.objects["Destroyer"]
me0 = ob.data
grp = [d.value for d in me0.attributes["grp"].data]
surf = [d.value for d in me0.attributes["surf"].data]
D_FRILL = 2
COL = me0.color_attributes["Col"].data
def kind(i):
    c = COL[i].color
    if grp[i] != 2: return "other"
    if int(surf[i]) == 1: return "tissue"
    if abs(c[0] - 0.15) < 1e-3 and abs(c[1] - 0.11) < 1e-3: return "rim"
    if abs(c[0] - (0.22 + (0.22 - 0.22) * 0)) < 0 : return "x"
    # (the inner face: destroyer_v2's mix(BRUISE2, TEAL, 0.25), v11's palette)
    if abs(c[0] - (0.27 * 0.75 + 0.36 * 0.25)) < 1e-3 and abs(c[1] - (0.09 * 0.75 + 0.56 * 0.25)) < 1e-3: return "inner"
    return "outer"


def eval_co(cyc, k):
    sc = bpy.context.scene
    if cyc == "rest":
        return [v.co.copy() for v in me0.vertices]
    act = bpy.data.actions["D_" + cyc]
    arm.animation_data.action = act
    try:
        arm.animation_data.action_slot = act.slots[0]
    except Exception:
        pass
    sc.frame_set(int(act["vat_first"]) + k)
    dg = bpy.context.evaluated_depsgraph_get()
    ev = ob.evaluated_get(dg)
    m = ev.to_mesh()
    co = [v.co.copy() for v in m.vertices]
    ev.to_mesh_clear()
    return co


me0.calc_loop_triangles()
tris = [tuple(t.vertices) for t in me0.loop_triangles]
# pieces: components after welding by rest position
key = {}
wid = []
for v in me0.vertices:
    k = (round(v.co.x, 3), round(v.co.y, 3), round(v.co.z, 3))
    wid.append(key.setdefault(k, len(key)))
par = list(range(len(key)))


def f(a):
    while par[a] != a:
        par[a] = par[par[a]]
        a = par[a]
    return a


for t in tris:
    a, b, c = (f(wid[i]) for i in t)
    par[b] = a
    par[f(c)] = f(a)
piece = [f(wid[i]) * 2 + (1 if int(surf[i]) == 1 and grp[i] == 2 else 0) for i in range(len(wid))]
crest_tris = [i for i, t in enumerate(tris) if grp[t[0]] == D_FRILL]
print("tris", len(tris), "crest tris", len(crest_tris), "pieces", len(set(piece[t[0]] for t in tris)), "crest pieces", len(set(piece[tris[i][0]] for i in crest_tris)))

# winding: crest outer facets (colour attribute differences aside) - fraction of crest tris whose
# normal points away from the crest's centre line (x=0, y=8 Godot = Blender z)
for spec in which:
    cyc, k = (spec.split(":") + ["0"])[:2]
    co = eval_co(cyc, int(k))
    bvh = BVHTree.FromPolygons(co, tris, all_triangles=True)
    wpos = [(round(c.x, 3), round(c.y, 3), round(c.z, 3)) for c in co]
    zf = 0
    zf_pairs = {}
    for i in crest_tris:
        a, b, c = (co[j] for j in tris[i])
        n = (b - a).cross(c - a)
        if n.length < 1e-9:
            continue
        n.normalize()
        cen = (a + b + c) / 3.0
        mine = set(wpos[j] for j in tris[i])
        for loc, nrm, j, d in bvh.find_nearest_range(cen, 0.12):
            if j == i or j is None:
                continue
            if d < 1e-5:
                continue
            if any(wpos[q] in mine for q in tris[j]):
                continue
            if abs(nrm.dot(n)) < 0.94:
                continue
            off = loc - cen
            if off.cross(n).length > 0.03:
                continue  # (not straight above / below: an edge's nearest point)
            zf += 1
            if spec == "rest":
                print("  ZF %s x %s at x %.2f up %.2f back %.2f" % (kind(tris[i][0]), kind(tris[j][0]), cen.x, cen.z, cen.y))
            gp =(grp[tris[i][0]], int(surf[tris[i][0]]), grp[tris[j][0]], int(surf[tris[j][0]]))
            zf_pairs[gp] = zf_pairs.get(gp, 0) + 1
            break
    # interpenetration between distinct pieces (crest pieces against anything)
    pieces = {}
    for i, t in enumerate(tris):
        pieces.setdefault(piece[t[0]], []).append(i)
    crest_p = set(piece[tris[i][0]] for i in crest_tris)
    bv = {p: BVHTree.FromPolygons(co, [tris[i] for i in L], all_triangles=True) for p, L in pieces.items()}
    pen = 0
    KP = {}
    LOC = {}
    pen_pairs = {}
    plist = list(pieces)
    for ai, pa in enumerate(plist):
        for pb in plist[ai + 1:]:
            if pa not in crest_p and pb not in crest_p:
                continue
            ov = bv[pa].overlap(bv[pb])
            if not ov:
                continue
            cnt = 0
            for x, y in ov:
                tx = tris[pieces[pa][x]]
                ty = tris[pieces[pb][y]]
                if set(wpos[q] for q in tx) & set(wpos[q] for q in ty):
                    continue
                cnt += 1
                cx = sum((co[q] for q in tx), Vector()) / 3
                KP[(kind(tx[0]), kind(ty[0]))] = KP.get((kind(tx[0]), kind(ty[0])), 0) + 1
                LOC.setdefault((pa, pb), []).append(cx)
            if cnt:
                pen += cnt
                ga = grp[tris[pieces[pa][0]][0]]
                gb = grp[tris[pieces[pb][0]][0]]
                kk = (min(ga, gb), max(ga, gb))
                pen_pairs[kk] = pen_pairs.get(kk, 0) + cnt
    if spec == "rest":
        def lab(p):
            L = pieces[p]
            m = sum((co[tris[i][0]] for i in L), Vector()) / len(L)
            return "p%d[%d tris, grp %d, surf %d, x %.1f z %.1f y(back) %.1f]" % (p, len(L), grp[tris[L[0]][0]], surf[tris[L[0]][0]], m.x, m.z, m.y)
        for (pa, pb), L in sorted(LOC.items(), key=lambda t: -len(t[1])):
            m = sum(L, Vector()) / len(L)
            ys = sorted(c.y for c in L)
            print("  PEN %s x %s: %d at mean x %.1f up %.1f back %.1f (back range %.1f..%.1f)" % (lab(pa), lab(pb), len(L), m.x, m.z, m.y, ys[0], ys[-1]))
    print("KINDS", KP)
    print("FRAME %-10s zfight crest tris %4d %s | crest interpenetrating tri pairs %5d %s" % (spec, zf, dict(sorted(zf_pairs.items(), key=lambda t: -t[1])[:6]), pen, pen_pairs))
