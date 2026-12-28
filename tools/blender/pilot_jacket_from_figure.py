"""A jacket (any outer garment) off its own Meshy figure, put on a set 4 pilot as a separate skinned mesh (2026-11-02, the
Developer: "have a go at the accessories ... send that to meshy to explode, and pull the jacket model out. Make sure
GPT gets it big enough to fit over the casual uniform and the hardsuit").

The jacket figure is a Sunburst edit of the casual A-pose master that adds ONLY the jacket, so its head, jeans and
boots are the master's. Like pilot_hair_from_figure.py:
  1. the jacket figure's legs and head (no jacket there) are fitted onto the prepped master (one uniform scale + a move,
     iterated closest points), then the prepped master's box onto the rigged master's;
  2. the jacket is cut out along Meshy's Auto Split (every textured vertex goes to the split part nearest it);
  3. it is skinned from the rigged master: each jacket vertex takes the inverse-distance blend of the K nearest body
     vertices' weights (every set 4 rig shares joints_apose.json, so the same jacket skins onto any of them);
  4. the wearer's body is tucked in under it: a body vertex between the hem and the collar that stands out past the
     jacket's inner surface (the hardsuit's shoulder plates) is pulled in just under it.

    blender -b -P tools/blender/pilot_jacket_from_figure.py -- <master_prepped.glb> <master_rigged.glb>
        <jacket_prepped.glb> <jacket_split.glb> <jacket part indices | auto> <out.glb> [<wearer_rigged.glb>] [--fit-sleeves]
The wearer defaults to the master; out holds the wearer's rig and body with the jacket. --fit-sleeves (the casual only,
2026-11-03: its forearm runs behind the sleeve; the hardsuit's sits inside it and is built without): the lower sleeve
moved onto the wearer's forearm, the cuff round it, its skin faces repainted not dropped, the forearm slimmed under it.
--push=<scan.json> (2026-11-03, the Developer: "any areas where its still got the body clipping under"): the clothing
studio's SCAN CLIPS of this same build (data/clothing_clip/<build>.json: each jacket point the body came out through, or
within its 'near' of, in the lounge's clips; the lower sleeves left alone unless --push-cuffs) pushed out along its normal to PUSH_CLEAR past the body's worst, fading out
over PUSH_SPREAD round it; the rest of the jacket left as built. Scan the build made without --push, then rebuild with it; a second --push= (the scan of that pushed build) pushes again
on top, each round matched to the mesh as the rounds before it left it (each round capped at PUSH_MAX).
--hem-flare (2026-11-04, the Developer: "fix the hem", the puffa on the casual: pushed spot by spot its elastic hem
went lumpy from behind): the hem band (HEM_BAND up from the hem, not the sleeves) is left out of --push and flared out
instead as one smooth ring: the first scan's hem points give how far out each way round (HEM_BINS round the jacket's
middle, widened over HEM_WIDEN bins either side and blurred), every hem-band vertex moved straight out from the middle by
that, in full up to HEM_FULL above the hem and fading out at HEM_BAND.
--gloved (2026-11-03: the jacket drawn on the hardsuit, the figure in its armoured gloves): no skin-coloured cuff faces
looked for (the leather's light creases read as skin there: 129 faces were dropped, holes in the cuffs).
--no-tuck-neck-arms (2026-11-04, the boleros): the neck and upper arms left out of the tuck (a low open collar showed
the suit's collar ring crumpled at the throat; the casual's upper arms spiked out through loose sleeves); the push keeps
the sleeves clear instead.
--repaint-blue (2026-11-04, the black cropped jacket): faces Meshy painted blue (the suit's collar ring, inside the
back collar) take the colour of the nearest face that isn't.
--sleeve-clear (2026-11-04, the black cropped jacket on the casual): the sleeves moved out of her arms at rest (to
SLEEVE_CLEAR off the skin, fading over SLEEVE_SPREAD) before any push: slim sleeves the scan's points missed.
--drop-glove (2026-11-04, the pink sherpa on the male hardsuit v2: Meshy's split kept the sherpa cuffs only together
with the gloves, so the sleeves' parts are taken with the gloves on): forearm faces all dark or blue (the armoured glove
and its cuff ring's lights) are dropped, with --gloved's no skin test.
"""
import math
import sys
import bmesh
import numpy as np
import bpy
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree
from mathutils.kdtree import KDTree

K = 8            # body vertices each jacket vertex takes its weights from
TUCK_GAP = 0.005  # m the tucked body sits under the jacket's inner surface
TUCK_REACH = 0.05  # m: a body vertex further inside the jacket than this is left alone
TUCK_FACING = 0.3  # the jacket face hit must face the skin's way (dot of normals) to tuck under it
ISLAND = 60

args = sys.argv[sys.argv.index("--") + 1:]
FIT = "--fit-sleeves" in args
PUSH = [a[7:] for a in args if a.startswith("--push=")]  # (in order: each round's scan made on the build of the rounds before it)
GLOVED = "--gloved" in args  # (the jacket's figure wore gloves: no skin at its cuffs to drop or repaint)
PUSH_CUFFS = "--push-cuffs" in args  # (the push widens the cuffs too, up to PUSH_CUFF_MAX)
HEM_FLARE = "--hem-flare" in args  # (the hem band flared out as one smooth ring, not pushed spot by spot)
NO_TUCK_NA = "--no-tuck-neck-arms" in args  # (the neck and upper arms left out of the tuck)
REPAINT_BLUE = "--repaint-blue" in args  # (blue faces on the jacket repainted in its own colour)
SLEEVE_CLEAR = "--sleeve-clear" in args  # (the sleeves moved clear of her arms at rest)
DROP_GLOVE = "--drop-glove" in args  # (dark / blue forearm faces dropped: the figure's glove cut out with the sleeves)
args = [a for a in args if a not in ("--fit-sleeves", "--gloved", "--push-cuffs", "--hem-flare", "--no-tuck-neck-arms", "--repaint-blue", "--sleeve-clear", "--drop-glove") and not a.startswith("--push=")]
m_prep, m_rig, j_prep, split_path, part_arg, out = args[:6]
wearer = args[6] if len(args) > 6 else m_rig
bpy.ops.wm.read_factory_settings(use_empty=True)


def imported(path):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    return [o for o in bpy.data.objects if o not in before]


def world_pts(o):
    return [o.matrix_world @ v.co for v in o.data.vertices]


def np_pts(o):
    return np.array([tuple(p) for p in world_pts(o)])


def box(ps):
    return (Vector((min(p.x for p in ps), min(p.y for p in ps), min(p.z for p in ps))),
            Vector((max(p.x for p in ps), max(p.y for p in ps), max(p.z for p in ps))))


def kdt(pts):
    kd = KDTree(len(pts))
    for j, p in enumerate(pts):
        kd.insert(Vector(p), j)
    kd.balance()
    return kd


def sample(pts, n=4000):
    pts = np.asarray(pts)
    return pts[np.random.default_rng(1).choice(len(pts), min(n, len(pts)), replace=False)]


def icp(src, tgt, M, iters=40, trim=0.03):
    """Uniform scale + move taking points src (N x 3) onto the surface sampled by tgt (a KDTree), from M (4 x 4)."""
    for it in range(iters):
        cur = src @ M[:3, :3].T + M[:3, 3]
        hits = [tgt.find(Vector(p)) for p in cur]
        near = np.array([tuple(h[0]) for h in hits])
        d = np.array([h[2] for h in hits])
        ok = d < (trim if it > 5 else 10.0)
        a0, b0 = src[ok], near[ok]
        cs, cn = a0.mean(0), b0.mean(0)
        a, b = a0 - cs, b0 - cn
        sc = (a * b).sum() / (a * a).sum()
        M = np.eye(4)
        M[:3, :3] *= sc
        M[:3, 3] = cn - sc * cs
    return M, sc, d[ok].mean(), ok.sum()


def rig_parts(path):
    objs = imported(path)
    arm = next(o for o in objs if o.type == "ARMATURE")
    body = next(o for o in objs if o.type == "MESH" and o.parent is arm)
    return objs, arm, body


# the prepped master -> the rigged master (box), as pilot_hair_from_figure.py
mp = imported(m_prep)
m_pts = np.vstack([np_pts(o) for o in mp if o.type == "MESH"])
p_lo, p_hi = box([Vector(p) for p in m_pts])
for o in mp:
    bpy.data.objects.remove(o, do_unlink=True)
mobjs, marm, mbody = rig_parts(m_rig)
r_lo, r_hi = box(world_pts(mbody))
k = (r_hi.z - r_lo.z) / (p_hi.z - p_lo.z)
pc = Vector(((p_lo.x + p_hi.x) / 2, (p_lo.y + p_hi.y) / 2, p_lo.z))
rc = Vector(((r_lo.x + r_hi.x) / 2, (r_lo.y + r_hi.y) / 2, r_lo.z))
T = Matrix.Translation(rc) @ Matrix.Scale(k, 4) @ Matrix.Translation(-pc)
print("RIG transform: scale %.4f" % k)

# fit: the jacket figure's legs (below the hem) and head (above the collar) onto the prepped master
jf = next(o for o in imported(j_prep) if o.type == "MESH")
jp = np_pts(jf)
H = p_hi.z - p_lo.z
sel = lambda P: P[(P[:, 2] < p_lo.z + 0.45 * H) | (P[:, 2] > p_lo.z + 0.86 * H)]
A, sa, gap, n = icp(sample(sel(jp)), kdt(sample(sel(m_pts), 20000)), np.eye(4))
print("FIT legs+head: %d points, scale %.4f, move (%.3f, %.3f, %.3f), mean gap %.4f m" % (n, sa, A[0, 3], A[1, 3], A[2, 3], gap))

# the split, fitted onto the prepped figure by box (the same model in Meshy's own frame)
parts = [o for o in imported(split_path) if o.type == "MESH"]
s_lo, s_hi = box([p for o in parts for p in world_pts(o)])
f_lo, f_hi = box(world_pts(jf))
ks = (f_hi.z - f_lo.z) / (s_hi.z - s_lo.z)
Ts = Matrix.Translation((f_lo + f_hi) / 2) @ Matrix.Scale(ks, 4) @ Matrix.Translation(-(s_lo + s_hi) / 2)
pts, owner = [], []
for i, o in enumerate(parts):
    for p in world_pts(o):
        pts.append(Ts @ p)
        owner.append(i)
kd = kdt(pts)
info = []
for i, o in enumerate(parts):
    zs = [(Ts @ p).z for p in world_pts(o)]
    info.append((i, o.name, len(zs), round((min(zs) - f_lo.z) / (f_hi.z - f_lo.z), 2), round((max(zs) - f_lo.z) / (f_hi.z - f_lo.z), 2)))
print("SPLIT parts (index, name, vertices, bottom, top as height share):", info)
if part_arg == "auto":
    # the jacket: the biggest part whose middle is on the torso (between the hips and the shoulders)
    torso = [t for t in info if 0.35 < (t[3] + t[4]) / 2 < 0.8 and t[4] < 0.9]
    keep = {max(torso, key=lambda t: t[2])[0]}
else:
    keep = {int(x) for x in part_arg.split(",")}
print("JACKET parts", keep)

mw = jf.matrix_world
is_j = [owner[kd.find(mw @ v.co)[1]] in keep for v in jf.data.vertices]
bm = bmesh.new()
bm.from_mesh(jf.data)
bm.verts.ensure_lookup_table()
bmesh.ops.delete(bm, geom=[f for f in bm.faces if not all(is_j[v.index] for v in f.verts)], context="FACES")
bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
seen, drop = set(), []
for f in bm.faces:
    if f in seen:
        continue
    stack, comp = [f], [f]
    seen.add(f)
    while stack:
        g = stack.pop()
        for v in g.verts:
            for e in v.link_faces:
                if e not in seen:
                    seen.add(e)
                    stack.append(e)
                    comp.append(e)
    if len(comp) < ISLAND:
        drop += comp
if drop:
    bmesh.ops.delete(bm, geom=drop, context="FACES")
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
print("ISLANDS dropped:", len(drop), "faces")
bm.to_mesh(jf.data)
bm.free()
jf.data.transform(T @ Matrix(A.tolist()) @ mw)
jf.parent = None
jf.matrix_world = Matrix.Identity(4)
jf.name = jf.data.name = "jacket_mesh"
for o in parts:
    bpy.data.objects.remove(o, do_unlink=True)

# skin from the rigged master: inverse-distance blend of the K nearest body vertices' weights
mvg = mbody.vertex_groups
bw = [{mvg[g.group].name: g.weight for g in v.groups if g.weight > 1e-4} for v in mbody.data.vertices]
bkd = kdt(np_pts(mbody))
groups = {}
for v in jf.data.vertices:
    acc = {}
    for co, idx, d in bkd.find_n(v.co, K):
        f = 1.0 / max(d, 1e-4) ** 2
        for n_, w in bw[idx].items():
            acc[n_] = acc.get(n_, 0.0) + w * f
    acc = dict(sorted(acc.items(), key=lambda e: -e[1])[:4])
    tot = sum(acc.values())
    for n_, w in acc.items():
        groups.setdefault(n_, []).append((v.index, w / tot))
for n_, lst in groups.items():
    g = jf.vertex_groups.new(name=n_)
    for i, w in lst:
        g.add([i], w, "REPLACE")

# the wearer
if wearer != m_rig:
    for o in mobjs:
        bpy.data.objects.remove(o, do_unlink=True)
    wobjs, warm, wbody = rig_parts(wearer)
else:
    wobjs, warm, wbody = mobjs, marm, mbody
for o in list(bpy.data.objects):
    if o.type == "MESH" and o not in (jf, wbody):
        bpy.data.objects.remove(o, do_unlink=True)

# tuck the wearer's body under the jacket (between its hem and its collar's foot, never the head or hands)
jz = [v.co.z for v in jf.data.vertices]
hem, top = min(jz), max(jz)
bmj = bmesh.new()
bmj.from_mesh(jf.data)
bvh = BVHTree.FromBMesh(bmj)
wvg = wbody.vertex_groups
# (the forearms too: tucked onto the drawn-in cuff, the wrist skin crumpled into dark spikes under it, 2026-11-02)
# (--no-tuck-neck-arms: the neck and upper arms too: under the boleros' low open collars the suit's collar ring
# crumpled at the throat, and the casual's upper arms spiked out through the loose sleeves, 2026-11-04)
skip = {g.index for g in wvg if g.name.lower() == "head" or g.name.startswith(("lowerarm_", "hand_", "thumb", "index", "middle", "ring", "pinky"))
        or (NO_TUCK_NA and (g.name.lower().startswith("neck") or g.name.startswith("upperarm_")))}
wm, winv = wbody.matrix_world, wbody.matrix_world.inverted()
moved = 0
for v in wbody.data.vertices:
    p = wm @ v.co
    if not (hem < p.z < top - 0.03) or any(g.group in skip and g.weight > 0.3 for g in v.groups):
        continue
    # covered = the jacket lies across the body's own normal near it (the open front's chest is not: no hit there);
    # cast from just inside the skin, so a plate already poking through still finds the jacket
    n_ = (wm.to_3x3() @ v.normal).normalized()
    o_ = p - n_ * TUCK_REACH
    loc, nrm, fi, d = bvh.ray_cast(o_, n_, 2 * TUCK_REACH)
    # (only a jacket facing the way the skin does: from inside the neck the ray found the far side of a low open
    # collar and crushed the suit's collar ring onto it, the boleros 2026-11-04)
    if loc is None or nrm.dot(n_) < TUCK_FACING:
        continue
    if d - TUCK_REACH < TUCK_GAP:  # (the skin is not at least TUCK_GAP under the jacket)
        v.co = winv @ (loc - n_ * TUCK_GAP)
        moved += 1
bmj.free()
print("TUCK body vertices pulled under the jacket:", moved)

# the cuffs: Meshy's sleeve ends are open tubes wider than the wrist with scraps of the figure's skin inside (2026-11-02,
# the Developer: "wrist alignment is wrong on the casual outfit"; the hardsuit's gloves hid it). Skin-coloured faces
# on the forearms go, then the last CUFF_LEN of each sleeve is drawn in round the forearm axis onto the wearer's own
# wrist (its widest reach there + CUFF_GAP), fading back to the sleeve's own shape up the arm: a knit cuff hugs.
CUFF_LEN, CUFF_GAP = 0.035, (0.008 if FIT else 0.004)  # m (her 1.10 m frame; --fit-sleeves 8 mm: on her own forearm the 4 mm cuff let the wrist poke through in the walk)
wz = [(wm @ v.co).z for v in wbody.data.vertices]
S = (max(wz) - min(wz)) / 1.10  # metres of this file per metre of her frame
jvg = {g.index: g.name for g in jf.vertex_groups}


def arm_share(v, side):
    return sum(g.weight for g in v.groups if jvg[g.group].startswith(("lowerarm_" + side, "hand_" + side)))


img = next((n.image for n in jf.data.materials[0].node_tree.nodes if n.type == "TEX_IMAGE"), None)
if img is not None:
    iw, ih = img.size
    px = np.empty(iw * ih * 4, np.float32)
    img.pixels.foreach_get(px)
    px = px.reshape(ih, iw, 4)
    uv = jf.data.uv_layers.active.data
    fore = [max(arm_share(v, "l"), arm_share(v, "r")) > 0.5 for v in jf.data.vertices]
    skin = set()
    for poly in jf.data.polygons:
        if not all(fore[i] for i in poly.vertices):
            continue
        cs = [px[min(ih - 1, int(uv[li].uv[1] * ih)), min(iw - 1, int(uv[li].uv[0] * iw)), :3] for li in poly.loop_indices]
        # any corner on her skin (the sleeve's last few mm blend skin into the knit; the leather is <= 0.3, the knit 0.15)
        # (and orange-ish, green over blue: the rose tweed bolero's pink passed the old test and its sleeves were dropped, 2026-11-04)
        if not GLOVED and any(c[0] > 0.38 and c[0] - c[2] > 0.12 and c[1] - c[2] > 0.06 for c in cs):
            skin.add(poly.index)
        # (--drop-glove: the split left the gloves on the sleeves' parts, all of it dark or the cuff ring's blue)
        elif DROP_GLOVE and all(max(c) < 0.22 or (c[2] > 0.3 and c[2] - c[0] > 0.1) for c in cs):
            skin.add(poly.index)
    if not FIT:
        bm = bmesh.new()
        bm.from_mesh(jf.data)
        bm.faces.ensure_lookup_table()
        bmesh.ops.delete(bm, geom=[bm.faces[i] for i in skin], context="FACES")
        bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
        bm.to_mesh(jf.data)
        bm.free()
        print("CUFF skin faces dropped:", len(skin))
        skin = set()
    # (--fit-sleeves: repainted, not dropped: with the sleeve on her forearm the dropped faces were holes in the cuff, her
    # wrist showing through, 2026-11-03) each takes the UV of the nearest forearm face that isn't skin: the knit's colour
    keep_fs = [p for p in jf.data.polygons if all(fore[i] for i in p.vertices) and p.index not in skin]
    kf = kdt([tuple(p.center) for p in keep_fs])
    for i in skin:
        poly = jf.data.polygons[i]
        src = keep_fs[kf.find(poly.center)[1]]
        u0 = sum((uv[li].uv for li in src.loop_indices), Vector((0.0, 0.0))) / len(src.loop_indices)
        for li in poly.loop_indices:
            uv[li].uv = u0
    if skin:
        print("CUFF skin faces repainted:", len(skin))
    # (--repaint-blue: Meshy painted the suit's blue collar ring inside the black cropped jacket's back collar, seen
    # through the open front, 2026-11-04) blue faces take the UV of the nearest face that isn't: the cloth's colour
    if REPAINT_BLUE:
        ok = lambda u: math.isfinite(u[0]) and math.isfinite(u[1]) and -1 < u[0] < 2 and -1 < u[1] < 2  # (a few of Meshy's UVs are NaN or huge)
        blue = {p.index for p in jf.data.polygons if any(c[2] > 0.3 and c[2] - c[0] > 0.1 for c in
                [px[min(ih - 1, max(0, int(uv[li].uv[1] * ih))), min(iw - 1, max(0, int(uv[li].uv[0] * iw))), :3]
                 for li in p.loop_indices if ok(uv[li].uv)])}
        keep_b = [p for p in jf.data.polygons if p.index not in blue]
        kb = kdt([tuple(p.center) for p in keep_b])
        for i in blue:
            src = keep_b[kb.find(jf.data.polygons[i].center)[1]]
            u0 = sum((uv[li].uv for li in src.loop_indices), Vector((0.0, 0.0))) / len(src.loop_indices)
            for li in jf.data.polygons[i].loop_indices:
                uv[li].uv = u0
        print("BLUE faces repainted:", len(blue), "(" + img.name + ")")
wbones = warm.data.bones
aw_ = warm.matrix_world
for side in ("l", "r"):
    a0 = aw_ @ wbones["lowerarm_" + side].head_local
    a1 = aw_ @ wbones["hand_" + side].head_local
    ax = (a1 - a0).normalized()
    js = [v for v in jf.data.vertices if arm_share(v, side) > 0.5]
    if not js:
        continue
    t_end = max((v.co - a0).dot(ax) for v in js)
    # the lower sleeve onto the wearer's own forearm (2026-11-03, the Developer: "the sleeve of the jacket doesnt have the
    # arm inside it properly, it appears fine on the hardsuit though"): the casual's forearm runs ~3 cm (her frame) behind
    # the figure's sleeve at the cuff, a cuff only ~2.5 cm round, so the wrist came out through the sleeve's wall (the
    # hardsuit's forearm sits further forward, inside it). Each 5 mm band of the sleeve moves across by the gap between
    # its centre and the forearm's flesh centre there, in full over the last SHIFT_FULL, fading to none SHIFT_LEN up.
    SHIFT_FULL, SHIFT_LEN = 0.05, 0.09  # m (her frame) up from the cuff's end
    band = 0.005 * S
    wvn = {g.index: g.name for g in wvg}
    fore_c, sleeve_c = {}, {}
    for v in (wbody.data.vertices if FIT else []):  # (without --fit-sleeves: no forearm centres, the bone's axis as before)
        if sum(g.weight for g in v.groups if wvn[g.group].startswith(("lowerarm_" + side, "hand_" + side))) < 0.5:
            continue
        p = wm @ v.co
        t = (p - a0).dot(ax)
        if t_end - SHIFT_LEN * S - band < t < t_end + band:
            fore_c.setdefault(int(t // band), []).append(p - a0 - ax * t)
    for v in js:
        t = (v.co - a0).dot(ax)
        sleeve_c.setdefault(int(t // band), []).append(v.co - a0 - ax * t)

    def centre(d, b):  # (the mean over this band and its neighbours)
        pts = [q for k in (-2, -1, 0, 1, 2) for q in d.get(b + k, [])]
        return sum(pts, Vector()) / len(pts) if pts else None

    off = {}
    for b in sleeve_c:
        fc, sc = centre(fore_c, b), centre(sleeve_c, b)
        if fc is not None and sc is not None:
            off[b] = fc - sc
    n_ = 0
    for v in js:
        t = (v.co - a0).dot(ax)
        up = (t_end - t) / S
        if up >= SHIFT_LEN or int(t // band) not in off:
            continue
        u = max(0.0, (up - SHIFT_FULL) / (SHIFT_LEN - SHIFT_FULL))
        v.co += off[int(t // band)] * (1.0 - u * u * (3 - 2 * u)) * min(1.0, arm_share(v, side))
        n_ += 1
    print("SLEEVE %s: %d vertices onto the forearm, the cuff's end moved %.1f mm (her frame)" % (side, n_, (off.get(int(t_end // band), Vector()).length / S) * 1000))
    body_r = {}  # wrist reach of the wearer by 5 mm band, round her forearm's flesh centre
    for v in wbody.data.vertices:
        p = wm @ v.co
        t = (p - a0).dot(ax)
        if t_end - (CUFF_LEN + 0.01) * S < t < t_end + 0.005 * S:
            fc = centre(fore_c, int(t // band)) or Vector()
            r = (p - a0 - ax * t - fc).length
            if r < 0.06 * S:
                b = int(t / (0.005 * S))
                body_r[b] = max(body_r.get(b, 0.0), r)
    n_ = 0
    for v in js:
        t = (v.co - a0).dot(ax)
        u = (t_end - t) / (CUFF_LEN * S)
        if u >= 1.0:
            continue
        b = int(t / (0.005 * S))
        rb = max([body_r.get(b + k, 0.0) for k in (-1, 0, 1)]) + CUFF_GAP * S
        c = a0 + ax * t + (centre(fore_c, int(t // band)) or Vector())
        d = v.co - c
        r = d.length
        if r <= rb or rb <= CUFF_GAP * S:
            continue
        f = 1.0 - (u * u * (3 - 2 * u))  # (1 at the cuff's end, 0 at CUFF_LEN up)
        v.co = c + d * ((r - (r - rb) * f) / r)
        n_ += 1
    print("CUFF %s: %d vertices drawn in" % (side, n_))
    # her forearm slimmed where the cuff hides it (2026-11-03: clean at rest, but in the walk the wrist bent and its skin
    # showed through the cuff's top): SLIM of its reach round the flesh centre, easing in and out of the cuff's length
    SLIM, SLIM_LEN, SLIM_KEEP = (0.2 if FIT else 0.0), 0.045, 0.004  # share; m (her frame) up from the cuff's end; m left as is at the end
    n_ = 0
    for v in wbody.data.vertices:
        if sum(g.weight for g in v.groups if wvn[g.group].startswith(("lowerarm_" + side, "hand_" + side))) < 0.5:
            continue
        p = wm @ v.co
        t = (p - a0).dot(ax)
        up = (t_end - t) / S
        if not SLIM_KEEP < up < SLIM_LEN:
            continue
        x = (up - SLIM_KEEP) / (SLIM_LEN - SLIM_KEEP)  # 0 at the cuff's end .. 1 up the arm
        g = min(1.0, x / 0.25, (1.0 - x) / 0.35)
        g = g * g * (3 - 2 * g)
        c = a0 + ax * t + (centre(fore_c, int(t // band)) or Vector())
        v.co = winv @ (c + (p - c) * (1.0 - SLIM * g))
        n_ += 1
    print("SLIM %s: %d forearm vertices under the cuff" % (side, n_))

# (--sleeve-clear, 2026-11-04: the black cropped jacket's slim tailored sleeves on the casual: her elbows and the backs of
# her upper arms came out through them at REST, where the scan's sampled points hardly fell) every sleeve vertex inside
# her skin, or within SLEEVE_CLEAR of it, moved out along the skin's normal to SLEEVE_CLEAR, fading over SLEEVE_SPREAD
SLEEVE_CLEAR_, SLEEVE_SPREAD = 0.006, 0.02  # m (her frame)
if SLEEVE_CLEAR:
    bmw = bmesh.new()
    bmw.from_mesh(wbody.data)
    bmw.transform(wm)
    bmw.normal_update()
    wbvh = BVHTree.FromBMesh(bmw)
    jd = jf.data
    sleeve = [v for v in jd.vertices if sum(g.weight for g in v.groups if jvg[g.group].startswith(("upperarm_", "lowerarm_"))) > 0.5]
    disp = {}
    for v in sleeve:
        loc, nrm, fi, d = wbvh.find_nearest(v.co)
        if loc is None:
            continue
        out_ = (v.co - loc).dot(nrm)
        if out_ < SLEEVE_CLEAR_ * S:
            disp[v.index] = nrm * (SLEEVE_CLEAR_ * S - out_)
    bmw.free()
    if disp:
        mk = list(disp)
        mkd = kdt([jd.vertices[i].co for i in mk])
        R = SLEEVE_SPREAD * S
        moves = {}
        for v in sleeve:
            best = disp.get(v.index, Vector())
            for co, j, d in mkd.find_range(v.co, R):
                w = 1.0 - d / R
                c_ = disp[mk[j]] * (w * w * (3 - 2 * w))
                if c_.length > best.length:
                    best = c_
            if best.length > 0:
                moves[v.index] = best
        for i, m in moves.items():
            jd.vertices[i].co += m
        print("SLEEVE CLEAR: %d inside or too close, %d vertices moved, at most %.1f mm" % (len(disp), len(moves), max(m.length for m in moves.values()) * 1000 / S))

# the push: the jacket out past the body where the studio's scan saw the body through it (in any pose it sampled)
PUSH_CLEAR, PUSH_SPREAD, PUSH_MAX = 0.003, 0.015, 0.012  # m (her frame): clear of the body's worst; fade radius; cap
PUSH_CUFF_MAX = 0.025  # (--push-cuffs: a cuff over the hardsuit's gauntlet rings, up to 2.3 cm in)
HEM_BAND, HEM_FULL, HEM_BINS, HEM_WIDEN, HEM_MAX, HEM_SLOPE = 0.16, 0.10, 48, 3, 0.04, 0.35  # m, m, -, bins, m (her frame)
import json
import math
jd0 = jf.data
jvn0 = {g.index: g.name for g in jf.vertex_groups}
# (the hem band: low on the jacket and not the sleeves, which hang lower in the A-pose: the hem measured without them)
body_v = [v for v in jd0.vertices if sum(g.weight for g in v.groups if jvn0[g.group].startswith(("upperarm_", "lowerarm_", "hand_"))) < 0.3]
hem_z = min(v.co.z for v in body_v)
band = {v.index for v in body_v if v.co.z < hem_z + HEM_BAND} if HEM_FLARE else set()
hem_n = {}  # (the as-built hem band's normals, before any push: how much of moving straight out clears it)
if HEM_FLARE:
    jd0.update()
    hem_n = {i: jd0.vertices[i].normal.copy() for i in band}
    hkd = kdt([jd0.vertices[i].co for i in band])
    hkeys = list(band)
for push_file in PUSH:
    scan = json.load(open(push_file, encoding="utf-8"))
    jd = jf.data
    jkd = kdt([v.co for v in jd.vertices])
    seed = {}
    far = 0
    for x, y, z, pen in scan["points"]:
        co, i, d = jkd.find(Vector((x, -z, y)))  # (glTF Y up -> Blender Z up)
        if d > 0.003:
            far += 1
            continue
        if i in band:
            continue
        seed[i] = max(seed.get(i, -1.0), pen)
    # (never the lower sleeves: the cuffs' fit round the wrist and glove is settled, 2026-11-03)
    jvn = {g.index: g.name for g in jf.vertex_groups}
    cuff = {v.index for v in jd.vertices if sum(g.weight for g in v.groups if jvn[g.group].startswith(("lowerarm_", "hand_"))) > 0.5}
    want = {i: min(pen + PUSH_CLEAR, PUSH_CUFF_MAX if i in cuff else PUSH_MAX) for i, pen in seed.items()
            if pen + PUSH_CLEAR > 0.0 and (PUSH_CUFFS or i not in cuff)}
    skd = kdt([jd.vertices[i].co for i in want])
    keys = list(want)
    jd.update()
    off, n_, top = {}, 0, 0.0
    for v in jd.vertices:
        o = 0.0
        for co, k, d in skd.find_range(v.co, PUSH_SPREAD):
            g = 1.0 - d / PUSH_SPREAD
            o = max(o, want[keys[k]] * g * g * (3 - 2 * g))
        if o > 1e-5 and v.index not in band:
            off[v.index] = v.normal * o
    for i, d in off.items():
        jd.vertices[i].co += d
        top = max(top, d.length)
    print("PUSH from %s: %d scan points (%d not on this build), %d seeds, %d vertices moved, at most %.1f mm" % (
        push_file, len(scan["points"]), far, len(want), len(off), top * 1000))

if HEM_FLARE and PUSH:
    jd = jf.data
    bc = Vector((sum(jd.vertices[i].co.x for i in band), sum(jd.vertices[i].co.y for i in band), 0.0)) / len(band)
    def bin_of(x, y):
        return int((math.atan2(y - bc.y, x - bc.x) + math.pi) / (2 * math.pi) * HEM_BINS) % HEM_BINS
    need = [0.0] * HEM_BINS
    scan = json.load(open(PUSH[0], encoding="utf-8"))  # (the as-built scan: the whole of what the hem must clear)
    for x, y, z, pen in scan["points"]:
        q = Vector((x, -z, y))
        if q.z < hem_z + HEM_BAND and pen + PUSH_CLEAR > 0.0:
            b = bin_of(q.x, q.y)
            # (the scan measures along the jacket's normal: on the upward ledge over the elastic band only part of moving
            # straight out counts, so out by pen over that part, at least HEM_SLOPE of it)
            co, k, d = hkd.find(q)
            rad = Vector((q.x - bc.x, q.y - bc.y, 0.0)).normalized()
            share = max(HEM_SLOPE, hem_n[hkeys[k]].dot(rad)) if d < 0.003 else 1.0
            need[b] = max(need[b], min((pen + PUSH_CLEAR) / share, HEM_MAX))
    wide = [max(need[(b + k) % HEM_BINS] for k in range(-HEM_WIDEN, HEM_WIDEN + 1)) for b in range(HEM_BINS)]
    sm = [sum(wide[(b + k) % HEM_BINS] * (1.0 - abs(k) / (HEM_WIDEN + 1)) for k in range(-HEM_WIDEN, HEM_WIDEN + 1)) /
          sum(1.0 - abs(k) / (HEM_WIDEN + 1) for k in range(-HEM_WIDEN, HEM_WIDEN + 1)) for b in range(HEM_BINS)]
    top = 0.0
    for i in band:
        v = jd.vertices[i]
        a = (math.atan2(v.co.y - bc.y, v.co.x - bc.x) + math.pi) / (2 * math.pi) * HEM_BINS  # (between bins: blended)
        b0 = int(a) % HEM_BINS
        t = a - int(a)
        o = sm[b0] * (1 - t) + sm[(b0 + 1) % HEM_BINS] * t
        h = v.co.z - hem_z
        g = 1.0 if h <= HEM_FULL else max(0.0, 1.0 - (h - HEM_FULL) / (HEM_BAND - HEM_FULL))
        g = g * g * (3 - 2 * g)
        out_ = Vector((v.co.x - bc.x, v.co.y - bc.y, 0.0))
        if out_.length > 1e-6 and o * g > 1e-5:
            v.co += out_.normalized() * o * g
            top = max(top, o * g)
    print("HEM FLARE: %d band vertices, %d of %d directions flared, at most %.1f mm" % (
        len(band), sum(1 for x in sm if x > 1e-4), HEM_BINS, top * 1000))

jf.parent = warm
md = jf.modifiers.new("Armature", "ARMATURE")
md.object = warm
print("JACKET tris", sum(len(p.vertices) - 2 for p in jf.data.polygons))
for o in bpy.data.objects:
    o.select_set(o.type in ("ARMATURE", "MESH"))
# (with its animations: the wearer's own Grip_ clips, pilot_fingers.py's; without them Set4Pilot didn't know the hand
# for a mitten and bent it with the pack's finger curl, the "mangled fingers" back on every jacket build, 2026-11-03)
bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", export_animations=True, export_animation_mode="ACTIONS", use_selection=True)
print("saved", out)
