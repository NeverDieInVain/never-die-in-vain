"""Coat-tail bones for a long coat's skirt, for Godot's SpringBoneSimulator3D (2026-11-02, the Developer: Kurenai's coat
"drags with her walk"; "do the spring bone thing"). The rig's automatic weights put every part of the skirt on its
nearest thigh, so the panel over a lifted leg kicked out with it. Here six chains of SEGS bones hang from the pelvis
round the coat (her left and right: front, side, back), each laid down the coat's own surface from the hips to the hem,
and every vertex below the hips is blended onto them by its coat share (see share below): round the body between the
two nearest chains of its own side (the coat is open at the front, so a left panel never follows the right; across the
back the two back chains blend), down each chain between its two nearest bones, and the top PELVIS_T of it eased in from the pelvis. The game swings the
chains (scripts/kagari_walk.gd _coat_springs); the animations never touch them, so with no simulator they hang at rest.

    blender -b -P tools/blender/pilot_coat_bones.py -- <rigged pilot .glb> <bare rigged master .glb> <out .glb>
"""
import sys
import math
import re
import bmesh
import bpy
from mathutils import Vector
from mathutils.bvhtree import BVHTree

FLOOR = 0.20   # m (her 1.10 m frame) the coat fades out below (over 2 cm each way): the boots (to ~0.17) stand out of
               # the bare master's too; her hem is at ~0.235
OUT = (0.002, 0.016)  # m (her frame) outside the bare master's body over which a vertex goes from none to all coat
LEG_IN = (0.058, 0.05)  # m (her frame) from a thigh's / a calf's bone: the leg and its armour (knee guards, plates)
AXIS = (-0.004, 0.014)  # m (her frame) past LEG_IN over which a vertex goes from none to all coat
SMOOTH = 8     # passes of averaging the coat share over the mesh's edges
SEGS = 3       # bones per chain
ANGLES = (30.0, 90.0, 150.0)  # degrees round from her front towards her side, each side
SECTOR = 20.0  # degrees either side of a chain's angle whose coat sets where it runs
PELVIS_T = 0.12  # the top share of the skirt's length eased from the pelvis onto the chains

a = sys.argv[sys.argv.index("--") + 1:]
src, ref, out = a[0], a[1], a[2]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=ref)
bare = next(o for o in bpy.data.objects if o.type == "MESH" and o.parent and o.parent.type == "ARMATURE")
bm = bmesh.new()
bm.from_mesh(bare.data)
bm.transform(bare.matrix_world)
bvh = BVHTree.FromBMesh(bm)
for o in list(bpy.data.objects):
    bpy.data.objects.remove(o, do_unlink=True)

bpy.ops.import_scene.gltf(filepath=src)
arm = next(o for o in bpy.data.objects if o.type == "ARMATURE")
body = next(o for o in bpy.data.objects if o.type == "MESH" and o.parent is arm)
for o in list(bpy.data.objects):
    if o.type == "MESH" and o is not body:
        bpy.data.objects.remove(o, do_unlink=True)  # (the pack's stray Icosphere)
mw = body.matrix_world
aw = arm.matrix_world
S = max((mw @ v.co).z for v in body.data.vertices) / 1.10  # metres of this file per metre of her 1.10 m frame
bones = arm.data.bones
hip_z = (aw @ bones["thigh_l"].head_local).z
centre = aw @ bones["pelvis"].head_local
left = Vector((1.0 if (aw @ bones["thigh_l"].head_local).x > centre.x else -1.0, 0, 0))
ft = aw @ bones["ball_l"].tail_local - aw @ bones["foot_l"].head_local
ft.z = 0
fwd = ft.normalized()


def angle(p):
    """Degrees round from her front (0) to her left (+90) and back (+-180)."""
    d = p - centre
    return math.degrees(math.atan2(d.dot(left), d.dot(fwd)))


def seg_dist(p, ab):
    a, b = ab
    t = max(0.0, min(1.0, (p - a).dot(b - a) / (b - a).length_squared))
    return (p - (a + (b - a) * t)).length


ARM = re.compile(r"(upperarm|lowerarm|hand|thumb|index|middle|ring|pinky)_")
vg0 = body.vertex_groups


legs = [((aw @ bones[n].head_local, aw @ bones[n].tail_local), r)
        for n, r in (("thigh_l", LEG_IN[0]), ("thigh_r", LEG_IN[0]), ("calf_l", LEG_IN[1]), ("calf_r", LEG_IN[1]))]


def smooth(x, lo, hi):
    t = min(1.0, max(0.0, (x - lo) / (hi - lo)))
    return t * t * (3 - 2 * t)


# Every vertex below the hips gets a coat SHARE, not a yes/no: a hard cut always left something on the wrong side
# (the trim and lining tore off the panels, then the knee guards and thigh plates were dragged by the coat: "looking
# shredded", 2026-11-02; it is all one mesh, and the coat's colours overlap the bodysuit's). The share is how far
# out of the bare master's body it stands (OUT) times how far off the nearest leg bone past the leg's own armour
# (LEG_IN, AXIS), smoothed SMOOTH times over the mesh, so where coat meets leg it stretches instead of tearing.
share = {}
coat = []  # (vertex, position, angle): the clear coat, which sets where the chains run
for v in body.data.vertices:
    p = mw @ v.co
    if p.z >= hip_z + 0.02 * S or p.z < (FLOOR - 0.02) * S:
        continue
    hit = bvh.find_nearest(p)
    if hit[0] is None:
        continue
    d = (p - hit[0]).dot(hit[1])
    armw = sum(e.weight for e in v.groups if ARM.match(vg0[e.group].name))
    s_out = smooth(d, OUT[0] * S, OUT[1] * S)
    s_axis = smooth(min(seg_dist(p, c) - r * S for c, r in legs), AXIS[0] * S, AXIS[1] * S)
    s_floor = smooth(p.z, (FLOOR - 0.02) * S, (FLOOR + 0.02) * S)
    sh = s_out * s_axis * s_floor * (1.0 - min(1.0, armw))
    share[v.index] = sh
    if sh > 0.9:
        coat.append((v, p, angle(p)))
if not coat:
    raise SystemExit("no coat found below the hips")
nbr = [[] for _ in body.data.vertices]
for e in body.data.edges:
    a0, a1 = e.vertices
    nbr[a0].append(a1)
    nbr[a1].append(a0)
for _ in range(SMOOTH):
    nxt = {}
    for i, sh in share.items():
        ns = [share.get(j, 0.0) for j in nbr[i]]
        nxt[i] = 0.5 * sh + 0.5 * (sum(ns) / len(ns)) if ns else sh
    share = nxt
print("COAT share > 0.5 on %d vertices, some share on %d" % (sum(1 for x in share.values() if x > 0.5),
                                                              sum(1 for x in share.values() if x > 0.02)))
hem = min(p.z for v, p, t in coat)
top = hip_z
print("COAT vertices %d, hips %.3f, hem %.3f (her frame)" % (len(coat), top / S, hem / S))

# --- the chains: each runs down the coat's surface at its angle (the median reach of the coat there, band by band)
chains = {}  # name -> (signed angle, [bone names top to hem])
bpy.context.view_layer.objects.active = arm
bpy.ops.object.mode_set(mode="EDIT")
eb = arm.data.edit_bones
pel = eb["pelvis"]
inv = aw.inverted()
for side, sg in (("l", 1.0), ("r", -1.0)):
    for k, ang in enumerate(ANGLES):
        a0 = sg * ang
        sec = [p for v, p, t in coat if abs((t - a0 + 180) % 360 - 180) < SECTOR]
        if len(sec) < 20:
            print("CHAIN %s%d: only %d coat vertices, skipped" % (side, k, len(sec)))
            continue
        dirv = (fwd * math.cos(math.radians(ang)) + left * sg * math.sin(math.radians(ang))).normalized()
        pts = []
        for i in range(SEGS + 1):
            z = top + (hem - top) * i / SEGS
            band = [(p - centre).dot(dirv) for p in sec if abs(p.z - z) < (top - hem) / (2 * SEGS)]
            r = sorted(band)[len(band) // 2] if band else (pts[-1] - centre).dot(dirv) if pts else 0.1 * S
            r -= 0.01 * S  # (a little inside the cloth, so the bone sits in the coat)
            pts.append(Vector((centre.x, centre.y, z)) + dirv * r)
        names = []
        parent = pel
        for i in range(SEGS):
            b = eb.new("coat_%s%d_%d" % (side, k, i + 1))
            b.head = inv @ pts[i]
            b.tail = inv @ pts[i + 1]
            b.roll = 0.0
            b.parent = parent
            b.use_connect = i > 0
            parent = b
            names.append(b.name)
        chains["%s%d" % (side, k)] = (a0, names)
bpy.ops.object.mode_set(mode="OBJECT")
print("CHAINS", {k: round(v[0]) for k, v in chains.items()})

# --- the weights
vg = body.vertex_groups
for c in chains.values():
    for n in c[1]:
        vg.new(name=n)
if "pelvis" not in vg:
    vg.new(name="pelvis")


def side_chains(t):
    """[(chain, share)] round the body for a vertex at angle t: its own side's two nearest chains; across the back,
    the two back chains."""
    sg = 1.0 if t >= 0 else -1.0
    s = "l" if sg > 0 else "r"
    u = abs(t)
    own = sorted((v[0] * sg, k) for k, v in chains.items() if k[0] == s)
    if not own:
        return []
    if u <= own[0][0]:
        res = [(own[0][1], 1.0)]
    elif u >= own[-1][0]:
        res = [(own[-1][1], 1.0)]
    else:
        for (a0, k0), (a1, k1) in zip(own, own[1:]):
            if a0 <= u <= a1:
                f = (u - a0) / (a1 - a0)
                res = [(k0, 1 - f), (k1, f)]
                break
    back = own[-1]
    o = "r" if s == "l" else "l"
    other = [k for k in chains if k[0] == o and k[1:] == back[1][1:]]
    if u > back[0] and other:  # (across the back: towards 180 the other side's back chain takes half)
        f = 0.5 * (u - back[0]) / (180.0 - back[0])
        res = [(back[1], 1 - f), (other[0], f)]
    return res


for i, sh in share.items():
    if sh < 0.02:
        continue
    v = body.data.vertices[i]
    p = mw @ v.co
    around = side_chains(angle(p))
    if not around:
        continue
    h = min(1.0, max(0.0, (top - p.z) / (top - hem)))
    x = h * SEGS - 0.5  # (bone centres at 0, 1, 2 ...)
    i0 = int(math.floor(x))
    f = x - i0
    along = [(min(max(i0, 0), SEGS - 1), 1 - f), (min(max(i0 + 1, 0), SEGS - 1), f)]
    pel_w = max(0.0, 1.0 - h / PELVIS_T)
    w = {vg[e.group].name: e.weight * (1 - sh) for e in v.groups}  # (its own weights keep 1 - share)
    for k, ws in around:
        for j, wb in along:
            n = chains[k][1][j]
            w[n] = w.get(n, 0.0) + sh * ws * wb * (1 - pel_w)
    if pel_w > 0:
        w["pelvis"] = w.get("pelvis", 0.0) + sh * pel_w
    w = dict(sorted(w.items(), key=lambda e: -e[1])[:4])
    tot = sum(w.values())
    for gi in [e.group for e in v.groups]:
        vg[gi].remove([v.index])
    for n, wt in w.items():
        if wt > 1e-4:
            vg[n].add([v.index], wt / tot, "REPLACE")
print("COAT weights blended on %d vertices" % sum(1 for x in share.values() if x >= 0.02))
for o in bpy.data.objects:
    o.select_set(o.type in ("ARMATURE", "MESH"))
bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", export_animations=False, use_selection=True)
print("saved", out)
