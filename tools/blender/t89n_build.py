# The Type-89 "new skeleton" test TSF (MechModel style "t89n", docs/tsf_t89_meshy.md), round 2: the
# Developer's own Meshy model (models-inbox/dev/t89_dev.glb, not in git), first edited by
# tools/blender/t89n_dev_edit.py (smaller thigh guards; codpiece and cockpit pulled in), cut into rigid
# parts on a skeleton fitted to its own proportions. The aim this time is a CLEAN surface:
#
#   blender -b --python tools/blender/t89n_build.py -- EDITED.glb OUT_DIR [--sheet=DIR]
#   (OUT_DIR: assets/tsf/t89n; T89N_TRIS the triangle budget, default 20000; --sheet renders the parts)
#
# 1. Weld, consistent normals, the hands cut off (the rifle carries the TSF's hand, as on every TSF).
# 2. Decimated ONCE, as a whole and symmetric (cutting first tore every part's edges), to T89N_TRIS.
# 3. Clean cuts: every joint gets a real plane cut through the faces round it (bmesh bisect: the knee,
#    elbow, ankle, wrist, waist, neck, hip line, shoulder line), then each face goes to its part by its
#    centre (classify: the same planes). Shards are dropped, each cut's flat loop is capped.
# 4. The limbs straightened onto the rig's rest pose (MechModel: every limb hangs straight down its
#    node's -Y): the thigh about the hip, the shin about the knee, the upper arm about the shoulder
#    (its shoulder block keeps its angle), the forearm about the elbow; the foot follows.
# 5. Crisp shading: smooth faces with SHARP edges past SHARP_DEG (split normals): flat panels stay flat,
#    hard armour edges stay hard, curved plates stay smooth.
# 6. Paint: each face's texture becomes a livery role (main / lower / dark / frame / accent) and a shade
#    (panel lines and tones) in its UV (u role + 0.5, v shade). The markings (roundel, "AF 33 021", "US")
#    are white on the grey and fold into the main armour: gone. scripts/mech_t89n.gd paints the roles.
# 7. One GLB (OUT_DIR/t89n_parts.glb): an object per part, its origin on its pivot, plus rig.json (the
#    pivots and limb lengths: MechModel.RIG_T89N is copied from it).
import bpy, bmesh, sys, os, json, math
from mathutils import Vector, Matrix, Quaternion
import numpy as np

a = sys.argv[sys.argv.index("--") + 1:]
SRC, OUT = a[0], a[1]
SHEET = next((x[8:] for x in a if x.startswith("--sheet=")), "")  # also render the cut parts there
os.makedirs(OUT, exist_ok=True)

S = 9.75  # metres per Meshy unit: ~18.6 m tall
Z0 = 0.952  # the Meshy model's soles (raw z)

# --- The joints (raw Meshy coordinates: +x the machine's LEFT, -y its front, z up), left side; the
# right is the mirror. Measured off grid renders and cross-sections of the edited model.
J = {
    "hips": Vector((0.0, 0.04, 0.25)),  # the pelvis' pivot
    "hipj": Vector((0.19, 0.03, 0.20)),  # the thigh's (hip joint)
    "knee": Vector((0.275, 0.05, -0.23)),
    "ankle": Vector((0.405, 0.07, -0.68)),
    "waist": Vector((0.0, 0.04, 0.47)),  # the torso's: on the spine
    "neck": Vector((0.0, 0.04, 0.775)),
    "shoulder": Vector((0.43, 0.11, 0.60)),  # the arm's: under the middle of the shoulder block
    "elbow": Vector((0.435, 0.085, 0.36)),
    "wrist": Vector((0.44, -0.09, 0.175)),
}
BOX_BOTTOM = 0.55  # the shoulder block's underside (raw z): above it the arm part keeps its angle
SHOULDER_X = 0.215  # the shoulder line: outboard of it (above BOX_BOTTOM) is the arm's block
HIP_CUT = 0.205  # the hip line: the thighs below it
GUARD_BOTTOM = HIP_CUT  # (the guards below the hip line ride the thighs: a plate split between hips and thigh tore when the leg moved)
ANKLE_CUT = -0.695
WRIST_CUT = 0.165
HAND_GRIP = 0.06  # raw: past the wrist to the rifle node (the palm)
HINGE = Vector((0.0, -0.125, 0.69))  # the chest hatch's top edge (raw)

SMOOTH_PASSES = int(os.environ.get("T89N_SMOOTH", "3"))  # the role majority filter's passes
LABEL_PASSES = int(os.environ.get("T89N_LABEL_PASSES", "0"))
STRAIGHT_LEGS = os.environ.get("T89N_STRAIGHT_LEGS", "0") == "1"
SEAM_DEG = float(os.environ.get("T89N_SEAM", "35"))  # creases sharper than this bound the armour patches
PATCH_K = float(os.environ.get("T89N_PATCH_K", "0.6"))  # a patch this much in one part goes whole to it
PATCH_MOVE = float(os.environ.get("T89N_PATCH_MOVE", "0.015"))  # raw units^2 (~1.4 m^2): at most this much of a patch changes part (a patch running down a whole limb stays cut)
SHARD = 40  # faces: an island of a part smaller than this is a shard
TOTAL = int(os.environ.get("T89N_TRIS", "20000"))  # the whole model's triangles after decimation (before the caps)
SHARP_DEG = float(os.environ.get("T89N_SHARP", "50"))
LOWER = {"leg", "shin", "foot", "hips"}  # (v1's two-tone: the lower armour shade)


UPV = Vector((0, 0, 1))
OVERLAP = float(os.environ.get("T89N_OVERLAP", "0.0"))  # raw: faces this near a joint go to both parts (0: off; the copies stuck out as spikes when a joint bent. MechT89N puts joint fillers in instead)
SHRINK = float(os.environ.get("T89N_SHRINK", "0.0"))  # an overlap copy sinks this share toward its part's bone (so the owner's face wins)


def mirror(v):
    return Vector((-v.x, v.y, v.z))


def bis(a_, b_):
    return ((a_.normalized()) + (b_.normalized())).normalized()


N_KNEE = bis(J["hipj"] - J["knee"], J["knee"] - J["ankle"])  # (pointing up the leg)
# the knee CUT (not the pivot): tilted so the whole knee guard rides the shin and laps over the thigh's hem
KNEE_CUT_P = Vector((0.275, 0.05, -0.13))
N_KNEE_CUT = Vector((0.0, 0.45, 1.0)).normalized()
N_ELBOW = bis(J["shoulder"] - J["elbow"], J["elbow"] - J["wrist"])


def classify(c):
    """The part of a face by its centroid c (raw): 'head', 'torso', 'hatch', 'hips', 'arm_l', ...,
    'hand_l' (dropped: the rifle carries the hand)."""
    ax = abs(c.x)
    sd = "l" if c.x >= 0 else "r"
    q = Vector((ax, c.y, c.z))  # folded onto the left side
    if ax > 0.37 and -0.1 < c.z < WRIST_CUT:
        return "hand_" + sd
    if ax < 0.11 and c.z > J["neck"].z:
        return "head"
    if (c.z > BOX_BOTTOM and ax > SHOULDER_X) or (ax > 0.335 and c.z > WRIST_CUT):
        if c.z > BOX_BOTTOM:
            return "block_" + sd  # the shoulder block: its own part on the torso (it stays level)
        if (q - J["elbow"]).dot(N_ELBOW) > 0:
            return "arm_" + sd
        return "fore_" + sd
    if c.z >= J["waist"].z:
        if c.y < -0.075 and 0.49 < c.z < HINGE.z and ax < 0.13:
            return "hatch"
        return "torso"
    if ax < 0.06 or c.z > HIP_CUT or (c.z > GUARD_BOTTOM and c.y < -0.105 and ax < 0.34):
        return "hips"
    if c.z < ANKLE_CUT:
        return "foot_" + sd
    if (q - KNEE_CUT_P).dot(N_KNEE_CUT) < 0:
        return "shin_" + sd
    return "leg_" + sd


def boundary_loops(bm):
    """The open boundary as loops of edges."""
    left = {e for e in bm.edges if e.is_boundary}
    loops = []
    while left:
        e0 = left.pop()
        lp = [e0]
        v = e0.verts[1]
        while True:
            nxt = [e for e in v.link_edges if e in left]
            if not nxt:
                break
            e = nxt[0]
            left.discard(e)
            lp.append(e)
            v = e.other_vert(v)
        loops.append(lp)
    return loops


def loop_flat(lp, tol=0.006):
    """A loop lying in a plane (within tol, raw units: 6 cm)."""
    vs = list({v for e in lp for v in e.verts})
    if len(vs) < 3:
        return False
    c = sum((v.co for v in vs), Vector()) / len(vs)
    n = Vector()
    for e in lp:  # Newell's normal over the loop's edges (their order round the loop does not matter much)
        a_, b_ = e.verts[0].co - c, e.verts[1].co - c
        n += a_.cross(b_)
    if n.length < 1e-9:
        return False
    n.normalize()
    return max(abs((v.co - c).dot(n)) for v in vs) < tol


def bisect_local(bm, co, no, centre, radius):
    if os.environ.get("T89N_BISECT", "1") != "1":
        return
    """A real plane cut (co, no) through the faces within radius of centre (and its mirror image)."""
    for m in ((1,) if centre.x == 0 else (1, -1)):
        cc = Vector((centre.x * m, centre.y, centre.z))
        pc = Vector((co.x * m, co.y, co.z)); pn = Vector((no.x * m, no.y, no.z))
        faces = [f for f in bm.faces if (f.calc_center_median() - cc).length < radius]
        if not faces:
            continue
        geom = list({v for f in faces for v in f.verts}) + list({e for f in faces for e in f.edges}) + faces
        bmesh.ops.bisect_plane(bm, geom=geom, plane_co=pc, plane_no=pn, dist=1e-6)


# --- Load, weld, normals, hands ------------------------------------------------------------------
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=SRC)
src = [o for o in bpy.context.scene.objects if o.type == "MESH"][0]
src.data.transform(src.matrix_world)
src.matrix_world = Matrix.Identity(4)
me = src.data
bm = bmesh.new(); bm.from_mesh(me)
bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=1e-5)
if os.environ.get("T89N_RECALC", "0") == "1":  # (off: Meshy's own winding is right here; a recalc flipped open shells inward)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
hands = [f for f in bm.faces if classify(f.calc_center_median()).startswith("hand_")]
bmesh.ops.delete(bm, geom=hands, context="FACES")
bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
print("T89N hands cut off:", len(hands), "faces")
bm.to_mesh(me); bm.free()
n_raw = len(me.polygons)
bpy.context.view_layer.objects.active = src
src.select_set(True)
if TOTAL < n_raw:
    md = src.modifiers.new("dec", "DECIMATE"); md.ratio = TOTAL / n_raw; md.use_collapse_triangulate = True
    md.use_symmetry = True; md.symmetry_axis = "X"
    bpy.ops.object.modifier_apply(modifier="dec")
me = src.data
print("T89N decimated", n_raw, "->", len(me.polygons))

# --- Clean plane cuts at the joints ---------------------------------------------------------------
bm = bmesh.new(); bm.from_mesh(me)
UP = UPV
bisect_local(bm, KNEE_CUT_P, N_KNEE_CUT, KNEE_CUT_P, 0.22)
bisect_local(bm, J["elbow"], N_ELBOW, J["elbow"], 0.13)
bisect_local(bm, Vector((0, 0, ANKLE_CUT)), UP, J["ankle"], 0.2)
bisect_local(bm, Vector((0, 0, WRIST_CUT)), UP, J["wrist"], 0.1)
bisect_local(bm, Vector((0, 0, HIP_CUT)), UP, Vector((0.22, 0.05, HIP_CUT)), 0.26)
bisect_local(bm, Vector((0, 0, BOX_BOTTOM)), UP, Vector((0.33, 0.12, BOX_BOTTOM)), 0.14)
bisect_local(bm, Vector((SHOULDER_X, 0, 0)), Vector((1, 0, 0)), Vector((SHOULDER_X, 0.12, 0.7)), 0.17)
bisect_local(bm, J["waist"], UP, J["waist"], 0.22)
bisect_local(bm, J["neck"], UP, J["neck"], 0.12)
bmesh.ops.triangulate(bm, faces=bm.faces[:])
_st = 0
for f in bm.faces:
    for _sd in (1, -1):
        _c = Vector((KNEE_CUT_P.x * _sd, KNEE_CUT_P.y, KNEE_CUT_P.z))
        _d = [(v.co - _c).dot(N_KNEE_CUT) for v in f.verts]
        _m = f.calc_center_median()
        if min(_d) < -1e-4 and max(_d) > 1e-4 and abs(abs(_m.x) - KNEE_CUT_P.x) < 0.15 and abs(_m.z - KNEE_CUT_P.z) < 0.15 and _m.x * _sd > 0:
            _st += 1
print("T89N faces still straddling the knee cut:", _st)
bm.to_mesh(me); bm.free()
print("T89N after the joint cuts", len(me.polygons), "faces")
img = None
for m in me.materials:
    for n in m.node_tree.nodes:
        if n.type == "TEX_IMAGE" and n.image:
            img = n.image
W0, H0 = img.size
# the texture, for tools/t89n_detail.py (it becomes the parts' detail map: Meshy's panel lines, edges and
# shading as a grey multiplier on the livery paint; UV0 is Meshy's own UVs, UV1 the roles)
img.filepath_raw = os.environ.get("T89N_TEXSRC") or os.path.join(OUT, "t89n_tex_src.png"); img.file_format = "PNG"; img.save()
PX = np.array(img.pixels[:], dtype=np.float32).reshape(H0, W0, img.channels)

# assign every face
part_of = []
also = []  # per face: the parts across a joint it also belongs to (the overlap that hides the joints)
OFFS = []
for d in (UPV, N_KNEE, N_ELBOW, Vector((1, 0, 0))):
    OFFS += [d * OVERLAP, d * -OVERLAP]
for f in me.polygons:
    c = Vector(f.center)
    p0 = classify(c)
    part_of.append(p0)
    ex = set()
    for o in OFFS:
        oo = Vector((o.x if c.x >= 0 else -o.x, o.y, o.z))
        p1 = classify(c + oo)
        if p1 != p0 and not p1.startswith("hand_") and not p0.startswith("hand_"):
            ex.add(p1)
    also.append(ex)
# Part labels smoothed over the surface (an area-weighted majority of each face's edge neighbours, a few
# passes): the rules' stair-stepped borders and lone faces across them become clean runs, so no part ends in
# a fringe of slivers. Hands keep theirs (they are dropped).
_nb = [[] for _ in me.polygons]
_ef = {}
for f in me.polygons:
    for ek in f.edge_keys:
        _ef.setdefault(ek, []).append(f.index)
for fs in _ef.values():
    if len(fs) == 2:
        _nb[fs[0]].append(fs[1]); _nb[fs[1]].append(fs[0])
_area = [f.area for f in me.polygons]
for _pass in range(LABEL_PASSES):
    changed = 0
    new = list(part_of)
    for i, lab in enumerate(part_of):
        if lab.startswith("hand_") or not _nb[i]:
            continue
        votes = {}
        for j in _nb[i]:
            votes[part_of[j]] = votes.get(part_of[j], 0.0) + _area[j]
        best = max(votes, key=votes.get)
        if best != lab and votes[best] > 0.6 * sum(votes.values()):
            new[i] = best; changed += 1
    part_of = new
    print("T89N label pass", _pass, "changed", changed)
# Natural seams: the surface split into armour patches at its creases (dihedral past SEAM_DEG); a patch
# that is mostly (PATCH_K of its area) in one part goes WHOLE to that part, so a plate is never sliced
# through by a joint's plane and no fragment of it is left behind to spike out when the joint moves.
_seen = [False] * len(me.polygons)
_crease = set()
_fn = [f.normal.copy() for f in me.polygons]
for ek, fs in _ef.items():
    if len(fs) != 2 or _fn[fs[0]].angle(_fn[fs[1]], 0.0) > math.radians(SEAM_DEG):
        _crease.add(ek)
_fedges = [f.edge_keys for f in me.polygons]
moved = 0; npatch = 0
for i0 in range(len(me.polygons)):
    if _seen[i0]:
        continue
    st = [i0]; _seen[i0] = True; patch = []
    while st:
        i = st.pop(); patch.append(i)
        for ek in _fedges[i]:
            if ek in _crease:
                continue
            for j in _ef[ek]:
                if not _seen[j]:
                    _seen[j] = True; st.append(j)
    npatch += 1
    tally = {}
    for i in patch:
        tally[part_of[i]] = tally.get(part_of[i], 0.0) + _area[i]
    best = max(tally, key=tally.get)
    minor = sum(tally.values()) - tally[best]
    if len(tally) > 1 and tally[best] >= PATCH_K * sum(tally.values()) and minor < PATCH_MOVE and not best.startswith("hand_"):
        for i in patch:
            if part_of[i] != best:
                part_of[i] = best; moved += 1
print("T89N patches", npatch, "faces moved to their patch's part", moved)
names = sorted(set(part_of))
print("T89N parts", {n: part_of.count(n) for n in names}, "overlap faces", sum(len(x) for x in also))

# --- The rest pose (straightened limbs), in raw coordinates ----------------------------------------
DOWN = Vector((0, 0, -1))
def rot_to_down(v):
    return v.normalized().rotation_difference(DOWN).to_matrix()

R = {}
P = {}  # new joint positions (raw, left side)
P["hips"], P["hipj"], P["waist"], P["neck"], P["shoulder"] = J["hips"], J["hipj"], J["waist"], J["neck"], J["shoulder"]
if STRAIGHT_LEGS:
    R["leg"] = rot_to_down(J["knee"] - J["hipj"])
    P["knee"] = J["hipj"] + DOWN * (J["knee"] - J["hipj"]).length
    R["shin"] = rot_to_down(J["ankle"] - J["knee"])
    P["ankle"] = P["knee"] + DOWN * (J["ankle"] - J["knee"]).length
else:
    # The legs keep the model's own splayed A-stance: nothing moves, only the pivots go straight down the
    # hip joint's line (MechModel's limbs hang straight down their nodes). The walk, crouch and NOE swing
    # the legs about X, which is the same about any point on the knee's line across the body; at rest the
    # thigh, knee and shin meet exactly as Meshy made them (straightening them opened every joint).
    P["knee"] = Vector((J["hipj"].x, J["hipj"].y, J["knee"].z))
    P["ankle"] = Vector((J["hipj"].x, J["hipj"].y, J["ankle"].z))
R["arm"] = rot_to_down(J["elbow"] - J["shoulder"])
P["elbow"] = J["shoulder"] + DOWN * (J["elbow"] - J["shoulder"]).length
R["fore"] = rot_to_down(J["wrist"] - J["elbow"])
P["wrist"] = P["elbow"] + DOWN * (J["wrist"] - J["elbow"]).length
P["grip"] = P["wrist"] + DOWN * HAND_GRIP
LIFT = (P["ankle"].z - J["ankle"].z)  # the straight legs change the height by this (raw; negative: taller)
print("T89N straight legs change the height by", round(-LIFT * S, 3), "m")

def repose(kind, p, left):
    """A raw point of a part (any side) to its rest-pose position (raw, both sides)."""
    m = (lambda v: v) if left else mirror
    q = m(p)  # to the left side
    if kind in ("leg", "shin", "foot") and not STRAIGHT_LEGS:
        pass
    elif kind == "leg":
        q = J["hipj"] + R["leg"] @ (q - J["hipj"])
    elif kind == "shin":
        q = P["knee"] + R["shin"] @ (q - J["knee"])
    elif kind == "foot":
        q = q + (P["ankle"] - J["ankle"])
    elif kind == "arm":
        q = J["shoulder"] + R["arm"] @ (q - J["shoulder"])
    elif kind == "fore":
        q = P["elbow"] + R["fore"] @ (q - J["elbow"])
    return m(q)

def game(p):
    """Raw (after the rest pose) -> Blender's game frame: x the machine's RIGHT, y its front, z up (m),
    the soles on z = 0. (The glTF export makes that Godot's: right +X, up +Y, front -Z.)"""
    return Vector((-p.x * S, -p.y * S, (p.z + Z0 - LIFT) * S))

PIV = {}  # part -> pivot (raw, rest pose)
for sd, mf in (("l", lambda v: v), ("r", mirror)):
    PIV["arm_" + sd] = mf(P["shoulder"]); PIV["fore_" + sd] = mf(P["elbow"]); PIV["block_" + sd] = mf(P["shoulder"])
    PIV["leg_" + sd] = mf(P["hipj"]); PIV["shin_" + sd] = mf(P["knee"]); PIV["foot_" + sd] = mf(P["ankle"])
    PIV["hand_" + sd] = mf(P["wrist"])
PIV["hips"] = P["hips"]; PIV["torso"] = P["waist"]; PIV["head"] = P["neck"]
PIV["hatch"] = HINGE
# each part's bone (raw, left side), for the overlap copies to sink toward
BONES = {"leg": (J["hipj"], J["knee"]), "shin": (J["knee"], J["ankle"]), "foot": (J["ankle"], J["ankle"] + Vector((0, 0, -0.2))),
         "arm": (J["shoulder"], J["elbow"]), "fore": (J["elbow"], J["wrist"]), "block": (J["shoulder"], J["shoulder"] + Vector((0, 0, 0.25))),
         "hips": (J["hips"] + Vector((0, 0, -0.15)), J["hips"] + Vector((0, 0, 0.15))), "torso": (J["waist"], J["neck"]),
         "head": (J["neck"], J["neck"] + Vector((0, 0, 0.15))), "hatch": None}
CAPS = os.environ.get("T89N_CAPS", "0") == "1"


# --- Build each part's object ---------------------------------------------------------------------
def sample(uv):
    x = min(W0 - 1, max(0, int(uv[0] * W0))); y = min(H0 - 1, max(0, int(uv[1] * H0)))
    return PX[y, x, :3]

def role_of(c, kind):
    import colorsys
    # (Image.pixels of an 8-bit texture: its stored sRGB values)
    s = [min(1.0, max(0.0, float(x))) for x in c]
    h, sat, v = colorsys.rgb_to_hsv(*s)
    if sat > 0.42 and 0.0 <= h <= 0.12 and v > 0.35:
        return 4, v  # accent (the orange)
    if v < 0.22:
        return 3, v  # frame (the joints, the under-suit's dark)
    if v < 0.33:
        return 2, v  # dark (recesses, the dark plates)
    return (1 if kind in LOWER else 0), min(v, 0.52)  # main armour: Meshy grey ~0.47 (white markings fold into it)

VS = []
ROLE_MEAN = {0: 0.47, 1: 0.47, 2: 0.28, 3: 0.17, 4: 0.6}
objs = []
parts_out = {}
for name in names:
    if name.startswith("hand_"):
        continue
    kind = name.split("_")[0]
    left = name.endswith("_l")
    bmp = bmesh.new(); bmp.from_mesh(me)
    bmp.faces.ensure_lookup_table()
    dup = bmp.faces.layers.int.new("dup")
    for f in bmp.faces:
        f[dup] = 1 if (part_of[f.index] != name and name in also[f.index]) else 0
    kill = [f for f in bmp.faces if part_of[f.index] != name and name not in also[f.index]]
    bmesh.ops.delete(bmp, geom=kill, context="FACES")
    bmesh.ops.delete(bmp, geom=[v for v in bmp.verts if not v.link_faces], context="VERTS")
    # the overlap copies sink a little toward the part's bone (the vertices only they use)
    bone = BONES.get(kind)
    if bone:
        b0, b1 = bone
        if not left:
            b0, b1 = mirror(b0), mirror(b1)
        for v in bmp.verts:
            if v.link_faces and all(f[dup] for f in v.link_faces):
                ab = b1 - b0
                t = max(0.0, min(1.0, (v.co - b0).dot(ab) / ab.length_squared))
                v.co = v.co + ((b0 + ab * t) - v.co) * SHRINK
    # stray shards (a few faces cut off from the rest of the part): dropped
    bmp.faces.ensure_lookup_table()
    seen = set(); isl = []
    for f0 in bmp.faces:
        if f0.index in seen:
            continue
        st = [f0]; seen.add(f0.index); comp = []
        while st:
            f = st.pop(); comp.append(f)
            for e in f.edges:
                for g in e.link_faces:
                    if g.index not in seen:
                        seen.add(g.index); st.append(g)
        isl.append(comp)
    small = [f for c in isl if len(c) < SHARD for f in c]
    bmesh.ops.delete(bmp, geom=small, context="FACES")
    bmesh.ops.delete(bmp, geom=[v for v in bmp.verts if not v.link_faces], context="VERTS")
    # close the cut: each open boundary loop capped, so no part shows its inside through a joint
    cl = bmp.faces.layers.int.new("cap")  # (made before the caps: a new layer invalidates face refs)
    nb = len([e for e in bmp.edges if e.is_boundary])
    # (only the flat loops: a joint's plane cut. A ragged loop where a part merely ends against another
    # is left open: capping it laid big dark faces across the armour.)
    capped = {"faces": []}
    if CAPS:
        loops = boundary_loops(bmp)
        flat = [lp for lp in loops if loop_flat(lp)]
        capped = bmesh.ops.holes_fill(bmp, edges=[e for lp in flat for e in lp], sides=0)
    tri = bmesh.ops.triangulate(bmp, faces=capped["faces"])
    for f in tri["faces"]:
        f[cl] = 1
    print("T89N cut", name, "shards dropped", len(small), "boundary edges", nb, "caps", len(capped["faces"]))
    piv = game(PIV[name])
    for v in bmp.verts:
        v.co = game(repose(kind, Vector(v.co), left)) - piv
    pm = bpy.data.meshes.new("t89n_" + name)
    bmp.to_mesh(pm); bmp.free()
    pm.validate()
    ob = bpy.data.objects.new("t89n_" + name, pm)
    bpy.context.scene.collection.objects.link(ob)
    ob.location = piv
    n0 = len(pm.polygons)
    pm = ob.data
    # crisp shading: smooth, with the edges past SHARP_DEG (and the cap rims) sharp
    bms = bmesh.new(); bms.from_mesh(pm)
    capl = bms.faces.layers.int.get("cap")
    lim = math.radians(SHARP_DEG)
    for f in bms.faces:
        f.smooth = True
    for e in bms.edges:
        if len(e.link_faces) != 2:
            e.smooth = False
            continue
        f0, f1 = e.link_faces
        e.smooth = not (e.calc_face_angle(0) > lim or (capl is not None and f0[capl] != f1[capl]))
    bms.to_mesh(pm); bms.free()
    pm.calc_loop_triangles()
    # roles + shades per face (texture at the face's UV centroid and toward its corners)
    uvl = pm.uv_layers[0].data
    rs = pm.uv_layers.new(name="role_shade")
    hist = {}
    capa = pm.attributes.get("cap")
    RV = []
    for f in pm.polygons:
        uvs = [Vector(uvl[li].uv) for li in f.loop_indices]
        cen = sum(uvs, Vector((0, 0))) / len(uvs)
        cs = [sample(cen)] + [sample(cen * 0.6 + u * 0.4) for u in uvs]
        col = np.median(np.array(cs), axis=0)
        r, v = role_of(col, kind)
        if capa is not None and capa.data[f.index].value:
            r, v = 3, ROLE_MEAN[3]  # (a cap over a cut: the dark frame inside the joint)
        VS.append(float(max(col)))
        RV.append([r, v, f.area])
    # neighbours by shared edge
    nb = [[] for _ in pm.polygons]
    ef = {}
    for f in pm.polygons:
        for ek in f.edge_keys:
            ef.setdefault(ek, []).append(f.index)
    for fs in ef.values():
        for i in fs:
            nb[i].extend(j for j in fs if j != i)
    for _ in range(SMOOTH_PASSES):
        new = []
        for i, (r, v, ar) in enumerate(RV):
            if capa is not None and capa.data[i].value:
                new.append(r); continue
            votes = {}
            for j in nb[i] + [i]:
                votes[RV[j][0]] = votes.get(RV[j][0], 0.0) + RV[j][2]
            best = max(votes, key=votes.get)
            new.append(best if votes[best] > votes.get(r, 0.0) * 1.3 else r)
        for i, r in enumerate(new):
            if r != RV[i][0]:
                RV[i][0] = r
                RV[i][1] = ROLE_MEAN[r]
    for f in pm.polygons:
        r, v, _a = RV[f.index]
        # the shade: this face's against its role's, softened toward its same-role neighbours
        same = [RV[j][1] for j in nb[f.index] if RV[j][0] == r] + [v, v]
        shade = min(4.0, ROLE_MEAN[0] / ROLE_MEAN[r])  # (the detail map is luminance over the main grey: this undoes it per role)
        hist[r] = hist.get(r, 0) + 1
        for li in f.loop_indices:
            rs.data[li].uv = (r + 0.5, shade)
    # keep only role_shade as the second map (the first stays for nothing: Meshy's UVs dropped)
    pm.uv_layers.active = rs
    parts_out[name] = {"tris": len(pm.loop_triangles), "from": n0, "pivot": list(piv)}
    objs.append(ob)
    print("T89N part", name, len(pm.loop_triangles), "roles", dict(sorted(hist.items())))

print("T89N value percentiles", [round(float(np.percentile(VS, q)), 3) for q in (5, 10, 20, 30, 40, 50, 60, 70, 80, 90, 95)])
# --- The rig (Godot frame: x right, y up, z back; each pivot relative to its parent node) -----------
def gd(v):  # Blender game frame -> Godot
    return [round(v.x, 3), round(v.z, 3), round(-v.y, 3)]
G = {k: game(v) for k, v in PIV.items()}
rig = {
    "hip_height": round(G["hips"].z, 3),
    "torso": gd(G["torso"] - G["hips"]),
    "head": gd(G["head"] - G["torso"]),
    "arm": gd(G["arm_r"] - G["torso"]),
    "elbow": gd(G["fore_r"] - G["arm_r"]),
    "grip": gd(game(P["grip"] * Vector((-1, 1, 1))) - G["fore_r"]),
    "leg": gd(G["leg_r"] - G["hips"]),
    "thigh_l": round((G["leg_r"] - G["shin_r"]).length, 3),
    "shin_l": round((G["shin_r"] - G["foot_r"]).length, 3),
    "ankle_h": round(G["foot_r"].z, 3),
    "hatch": gd(G["hatch"] - G["torso"]),
    "parts": parts_out,
    "scale": S,
}
json.dump(rig, open(os.path.join(OUT, "rig.json"), "w"), indent=1)
print("T89N rig", json.dumps({k: v for k, v in rig.items() if k != "parts"}))

src.hide_render = True
src.hide_set(True)
for o in bpy.context.scene.objects:
    o.select_set(o in objs)
for ob in objs:  # (the Meshy UVs go: only role_shade is exported)
    for l in list(ob.data.uv_layers):
        if l.name not in ("role_shade", "UVMap"):
            ob.data.uv_layers.remove(l)
    ob.data.materials.clear()
bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, "t89n_parts.glb"), export_format="GLB", use_selection=True,
    export_yup=True, export_materials="NONE", export_normals=True, export_texcoords=True, export_apply=True)
print("T89N exported", sum(p["tris"] for p in parts_out.values()), "tris")

if SHEET:
    os.makedirs(SHEET, exist_ok=True)
    # each part a flat colour, the pivots as dots: front, 3/4, side, back
    import colorsys
    PAL = {"head": (1, 0.2, 0.8), "torso": (0.55, 0.45, 1), "hatch": (1, 1, 0.2), "hips": (1, 0.5, 0.1),
           "arm": (0.9, 0.15, 0.15), "block": (0.95, 0.55, 0.6), "fore": (0.1, 0.8, 0.9), "leg": (0.2, 0.75, 0.2), "shin": (0.2, 0.4, 1), "foot": (0.6, 0.35, 0.15)}
    for ob in objs:
        k = ob.name[5:].split("_")[0]
        c = PAL[k]
        if ob.name.endswith("_r"):
            c = tuple(min(1, x * 0.6 + 0.35) for x in c)
        ob.color = (*c, 1)
    for ob in objs:
        bpy.ops.mesh.primitive_uv_sphere_add(radius=0.3, location=ob.location)
        bpy.context.active_object.color = (0, 0, 0, 1)
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_WORKBENCH"
    sc.display.shading.light = "STUDIO"
    sc.display.shading.color_type = "OBJECT"
    sc.display.shading.show_xray = False
    sc.display.shading.show_object_outline = True
    sc.render.resolution_x = 900; sc.render.resolution_y = 1000
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam")); sc.collection.objects.link(cam); sc.camera = cam
    cam.data.type = "ORTHO"; cam.data.ortho_scale = 22
    dots = [o for o in bpy.context.scene.objects if o.name.startswith("Sphere")]
    def shoot(tag):
        for k, ang in (("front", 180), ("q", 220), ("side", 270), ("back", 0)):
            r = math.radians(ang)
            cam.location = Vector((math.sin(r) * 60, -math.cos(r) * 60, 9.8))
            cam.rotation_euler = (math.radians(90), 0, r)
            sc.render.filepath = os.path.join(SHEET, f"parts_{tag}_{k}.png")
            bpy.ops.render.render(write_still=True)
    shoot("whole")
    # exploded: each part pushed out from the middle of the body, its pivot dot with it
    mid = Vector((0, 0, 11.0))
    home = {o: o.location.copy() for o in objs}
    for o in objs:
        o.location = home[o] + (home[o] - mid) * 0.35
    for d in dots:
        d.hide_render = True
    cam.data.ortho_scale = 28
    shoot("exploded")
    print("T89N parts sheet rendered")
