"""A skeleton, walk and run for the F-4 TSF fan model by EXcaliburK117 (free to use with credit; credit him in CREDITS.txt if it
ever goes in the game). The Developer 2026-11-10: "do an excaliburK skeleton and try and rig it in a walk and run animation".

The model comes as 99 rigid parts in one hierarchy with every origin at 0, so the joints are placed here off its black joint pieces,
and each part rides one bone (no weights, as in the game). The legs are planted IK: the feet are keyed on the ground and the knees
solved, then everything is baked to plain FK keys (actions walk / run).

Run: blender -b -P tools/blender/f4_excalibur_rig.py -- <F4-TSF.fbx> <out dir> [model]
  model: "f4" (the default) or another of his models in MODELS below ("j16": the OD-J16 Lurking Dragon, the Developer 2026-11-11:
  "start on the J16", the closest of his to the F-15; the same skeleton, gait and leg changes, its own parts and joints)
Out: <out>/<model>_excalibur_rig.blend, <out>/frames_<clip>/####.png (side and three-quarter clips, the rig carried forward over a grid),
     <out>/skeleton_front.png, skeleton_side.png (+ skeleton.json)
"""
import json
import math
import os
import sys

import bpy
from bpy_extras.object_utils import world_to_camera_view
from mathutils import Matrix, Quaternion, Vector

A = sys.argv[sys.argv.index("--") + 1:]
SRC, OUT = A[0], os.path.abspath(A[1])
MODEL = A[2] if len(A) > 2 else "f4"
os.makedirs(OUT, exist_ok=True)
FPS = 30

if SRC.lower().endswith(".blend"):  # (a model of his that came as a work file, made ready first: tools/blender/f15_prep.py)
    bpy.ops.wm.open_mainfile(filepath=SRC)
else:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.fbx(filepath=SRC)
sc = bpy.context.scene
sc.render.fps = FPS
MESH = [o for o in bpy.data.objects if o.type == "MESH"]

# Each of his models' own parts (the +X side's: the machine faces -Y, so +X is its LEFT; the other side's twins found by mirror()),
# joint heights as imported (ankle, knee, hip), its sole (m behind / ahead of the ankle), its forearms' rest bend, the legs' slide in
# along the hip axle, the pictures' framing (ortho height, centre z), and the centre parts that ride the spine or head.
MODELS = {
    "f4": dict(L={"axle": "立方体.005", "thigh": "Cube.019", "knee": "立方体.003", "ankle": "Cube.017", "toe": "立方体.008", "unitmount": "立方体.019",
                  "drum": "立方体.004", "uarm": "立方体.007", "elbow": "立方体.021", "fore": "立方体.029", "palm": "立方体.030", "block": "Cube.022", "unit": "立方体.013"},
               pelvis="Cube.001", waist="立方体.002", neck="立方体.027", head="立方体.014", joints_z=(1.41, 6.35, 10.07), sole=(-1.8, 2.6),
               arm_rest_bend=28.0, leg_in=0.15, frame=(21.0, 8.8), spine_parts=[], head_parts=[], dark_circles=["block"]),
    # the J16 comes flat (most parts at the top of the hierarchy, each with its own origin): prepare_flat() hangs the leg and the
    # fingers in chains as the F-4's are, so the same steps work on it. Its thighs already cover the hip axle (no slide in).
    "j16": dict(L={"axle": "立方体.218", "thigh": "立方体.191", "knee": "立方体.192", "ankle": "立方体.194", "toe": "立方体.202", "unitmount": "棱角球.004",
                   "drum": "立方体.219", "uarm": "立方体.147", "elbow": "立方体.148", "fore": "立方体.149", "palm": "立方体.166", "block": "立方体.201", "unit": "柱体.005"},
                pelvis="立方体.199", waist="立方体.167", neck="立方体.203", head="立方体.205", joints_z=(2.21, 7.77, 11.01), sole=(-1.84, 3.2),
                arm_rest_bend=None, leg_in=0.0, frame=(24.0, 10.2), spine_parts=["立方体.200", "立方体.168"], head_parts=["立方体.205"],
                leg_chain=[("立方体.192", "立方体.191"), ("立方体.193", "立方体.192"), ("立方体.194", "立方体.193"), ("立方体.214", "立方体.194"),
                           ("立方体.202", "立方体.194"), ("立方体.204", "立方体.194")],
                fingers=[["立方体.162", "立方体.152", "立方体.151"], ["立方体.155", "立方体.154", "立方体.153"], ["立方体.156", "立方体.157", "立方体.158"],
                         ["立方体.163", "立方体.164", "立方体.165"], ["立方体.161", "立方体.160", "立方体.159"]]),
    # the F-16 (the Developer 2026-11-11: "Import the F16"; his WIP): flat as the J-16, its arm hung in a chain too; its thighs cover
    # the hip axle (no slide in)
    "f16": dict(L={"axle": "立方体.067", "thigh": "立方体.013", "knee": "立方体.014", "ankle": "立方体.017", "toe": "立方体.018", "unitmount": "球体.001",
                   "drum": "立方体.008", "uarm": "立方体.001", "elbow": "立方体.002", "fore": "立方体.003", "palm": "立方体.030", "block": "Cube.001", "unit": "柱体.001"},
                pelvis="立方体.004", waist="立方体", neck="立方体.063", head="立方体.064", joints_z=(1.74, 6.64, 9.6), sole=(-1.6, 2.54),
                arm_rest_bend=None, leg_in=0.0, frame=(21.0, 8.8), foot_dx=-0.59, stride_k=0.92, spine_parts=["Cube", "立方体.070"], head_parts=["立方体.064"],
                leg_chain=[("立方体.014", "立方体.013"), ("立方体.015", "立方体.014"), ("立方体.016", "立方体.015"), ("立方体.017", "立方体.015"),
                           ("立方体.018", "立方体.017"), ("立方体.019", "立方体.017"), ("立方体.020", "立方体.017"), ("立方体.021", "立方体.017"),
                           ("立方体.003", "立方体.002"), ("立方体.005", "立方体.003"), ("立方体.002", "立方体.001"),
                           ("立方体.012", "Cube.001"), ("柱体", "Cube.001")],
                fingers=[["立方体.035", "立方体.045", "立方体.046"], ["立方体.034", "立方体.033", "立方体.032"], ["立方体.036", "立方体.037", "立方体.038"],
                         ["立方体.041", "立方体.040", "立方体.039"], ["立方体.042", "立方体.043", "立方体.044"]]),
    # the F-15 (the Developer 2026-12-03: "prepare the F15 for entering in game", "keep his legs"): his own work file through
    # tools/blender/f15_prep.py (flat, the hands / jump units / mounts split into named shells). Its legs as he modelled them
    # (leg_stretch False). Its parts carry their own origins in his file, so the knee is his shin's own pivot (joint_at: the +X side's,
    # the knee piece itself runs 1.8 m up the thigh) and the waist turns at the top of the pelvis (spine_z: his spine column runs from
    # inside the pelvis to the chest). The jump unit's mount is an arm with a ball at each end (ball0 on the machine, ball1 the unit's).
    "f15": dict(L={"axle": "立方体.046", "thigh": "立方体.043", "knee": "立方体.044", "ankle": "立方体.037", "toe": "立方体.038", "unitmount": "f15_mount0.L",
                   "drum": "立方体.076", "uarm": "立方体.073", "elbow": "立方体.074", "fore": "立方体.075", "palm": "f15_palm.L", "block": "立方体.095", "unit": "f15_unit0.L",
                   "ball0": "f15_mount1.L", "ball1": "f15_mount2.L"},
                pelvis="立方体.078", waist="立方体.081", neck="立方体.072", head="立方体.069", joints_z=(1.83, 6.88, 10.31), sole=(-1.78, 2.53),
                arm_rest_bend=None, leg_in=0.0, leg_stretch=False, frame=(21.0, 8.8), foot_dx=-0.8, turn_foot_x=2.9, stride_k=0.92, spine_z=12.3,
                scale=1.063,  # (f15_prep.py SCALE: the measures of this entry are his model's own, scaled with it below; its stride with its legs)
                joint_at={"hip": (1.6, 0.35, 10.31), "knee": (2.23, 0.02, 6.88), "ankle": (2.931, 0.597, 1.816)},  # (the ankle: the middle of his joint piece whole, f15_prep.py cuts it in two there)
                spine_parts=["Cube.003", "立方体.001"], head_parts=["立方体.069"],
                leg_chain=[("立方体.044", "立方体.043"), ("立方体.036", "立方体.044"), ("立方体.033", "立方体.044"), ("立方体.037", "立方体.036"), ("f15_anktop.L", "立方体.036"),
                           ("立方体.039", "立方体.037"), ("立方体.040", "立方体.037"), ("立方体.038", "立方体.037"),
                           ("立方体.074", "立方体.073"), ("立方体.075", "立方体.074"), ("立方体.094", "立方体.095"),
                           ("f15_unit1.L", "f15_unit0.L"), ("f15_unit2.L", "f15_unit0.L"), ("f15_mount1.L", "f15_mount0.L"), ("f15_mount2.L", "f15_mount0.L")],
                fingers=[["f15_fing%d%d.L" % (f, k) for k in range(3)] for f in range(5)]),
    # the Type-94 Shiranui (the Developer 2026-12-12: "find the shiranui model excalibur did and put it in game"): his WIP through
    # tools/blender/t94_prep.py, as the F-15's (its legs as he modelled them). The knee piece is a link between two
    # pivots of his, the thigh's end (z 7.83) and the shin's top (7.12): the knee turns half way between them and the piece half
    # follows (f4_game_export.py KGUARD). The waist's lower ring stays on the pelvis, the upper one and the column turn with the chest.
    "t94": dict(L={"axle": "立方体.051", "thigh": "立方体.048", "knee": "立方体.026", "ankle": "立方体.027", "toe": "立方体.028", "unitmount": "t94_mount0.L",
                   "drum": "立方体.006", "uarm": "立方体.004", "elbow": "立方体.005", "fore": "立方体.003", "palm": "t94_palm.L", "block": "立方体.018", "unit": "t94_unit0.L",
                   "ball0": "t94_mount1.L", "ball1": "t94_mount2.L"},
                pelvis="立方体.023", waist="立方体.002", neck="立方体.020", head="立方体.019", joints_z=(1.95, 7.475, 10.82), sole=(-1.82, 3.17),
                arm_rest_bend=None, leg_in=0.0, leg_stretch=False, frame=(23.0, 9.8), foot_dx=-0.85, turn_foot_x=3.05, stride_k=0.965, spine_z=12.75,
                scale=1.06,  # (t94_prep.py SCALE, as the F-15's entry: the measures here are his model's own)
                joint_at={"hip": (1.69, 0.14, 10.82), "knee": (2.265, 0.305, 7.475), "ankle": (3.1, 0.28, 1.95), "sh": (2.86, 0.43, 16.59), "wr": (4.9, -0.12, 11.63)},  # (the shoulder and the wrist his own pivots: worked out from the boxes they came 0.3 m off, his forearm carrying the tall knife sheath)
                spine_parts=["立方体", "立方体.021", "Cube.001"], head_parts=["立方体.019"],
                leg_chain=[("立方体.026", "立方体.048"), ("立方体.047", "立方体.026"), ("立方体.027", "立方体.047"), ("t94_anktop.L", "立方体.047"),
                           ("立方体.029", "立方体.027"), ("立方体.031", "立方体.027"), ("立方体.028", "立方体.027"),
                           ("立方体.005", "立方体.004"), ("立方体.003", "立方体.005"), ("立方体.017", "立方体.018"),
                           ("t94_unit1.L", "t94_unit0.L"), ("t94_unit2.L", "t94_unit0.L"), ("t94_mount1.L", "t94_mount0.L"), ("t94_mount2.L", "t94_mount0.L")],
                fingers=[["t94_fing%d%d.L" % (f, k) for k in range(3)] for f in range(5)]),
}
# the J-16 with the F-16's head (the Developer 2026-11-11: "take the OD-J16-TSF, remove the head, and replace the head with the F16"):
# the J-16's own head part deleted, the F-16's taken from its own fbx (the 4th argument) and set on the J-16's neck as it sits on its
# own (the two necks are the same piece at the same scale), renamed to the J-16's head so every step after treats it as the head.
MODELS["j16f"] = dict(MODELS["j16"], head_swap=dict(neck="立方体.063", head="立方体.064"))
M = MODELS[MODEL]
if M.get("scale"):
    _k = M["scale"]
    M = dict(M, joints_z=tuple(v * _k for v in M["joints_z"]), sole=tuple(v * _k for v in M["sole"]), frame=tuple(v * _k for v in M["frame"]),
             foot_dx=M["foot_dx"] * _k, spine_z=M["spine_z"] * _k, stride_k=M["stride_k"] * _k, leg_in=M["leg_in"] * _k,
             joint_at={n: tuple(v * _k for v in p) for n, p in M["joint_at"].items()})
if "head_swap" in M:
    _hs = M["head_swap"]
    _jneck, _jhead = bpy.data.objects[M["neck"]], bpy.data.objects[M["head"]]

    def _lo(o):
        return Vector([min((o.matrix_world @ v.co)[i] for v in o.data.vertices) for i in range(3)])

    _at = _lo(_jneck)
    _old = {o.name: o for o in bpy.data.objects}
    for _n, _o in _old.items():
        _o.name = "J~" + _n
    _oldm = {m.name for m in bpy.data.materials}
    bpy.ops.import_scene.fbx(filepath=A[3])
    _new = [o for o in bpy.data.objects if not o.name.startswith("J~")]
    _fneck, _fhead = bpy.data.objects[_hs["neck"]], bpy.data.objects[_hs["head"]]
    _fhead.parent = None
    _dv = _at - _lo(_fneck)
    _fhead.matrix_world = Matrix.Translation(_dv) @ _fhead.matrix_world
    for _sl in _fhead.material_slots:  # (its paint onto the J-16's own materials where they share a name: one livery)
        _m = _sl.material
        if _m and _m.name not in _oldm:
            _base = _m.name.rsplit(".", 1)[0] if _m.name.rsplit(".", 1)[-1].isdigit() else _m.name
            _sl.material = bpy.data.materials.get("j16" + _base) or bpy.data.materials.get(_base) or _m
    for _o in _new:
        if _o is not _fhead:
            bpy.data.objects.remove(_o)
    bpy.data.objects.remove(_jhead)
    for _n, _o in _old.items():
        if _n != M["head"]:
            _o.name = _n
    _fhead.name = M["head"]
    bpy.context.view_layer.update()
    MESH = [o for o in bpy.data.objects if o.type == "MESH"]
    print("RIG head swap: the F-16's head on the J-16's neck, moved", tuple(round(x, 2) for x in _dv))


def _box0(o):
    vs = [o.matrix_world @ v.co for v in o.data.vertices]
    lo = Vector([min(v[i] for v in vs) for i in range(3)])
    hi = Vector([max(v[i] for v in vs) for i in range(3)])
    return (lo + hi) / 2


def _twin0(name):
    """the other side's twin of a part, before anything moves: the same triangles at the mirrored place"""
    c0 = _box0(bpy.data.objects[name])
    want = Vector((-c0.x, c0.y, c0.z))
    n0 = len(bpy.data.objects[name].data.polygons)
    best = min((o for o in MESH if len(o.data.polygons) == n0 and o.name != name), key=lambda o: (_box0(o) - want).length)
    assert (_box0(best) - want).length < 0.3, name
    return best.name


def _hang(child, parent):
    # (kept through the parent's inverse, not by setting matrix_world: his parts are scaled unevenly and turned, so a child's world
    # under them has a skew no location / rotation / scale can hold, and each finger segment crept further out of the fist, the
    # Developer 2026-11-11: "the hands ... look possibly a bit janky")
    # (a part already under another (the J-16's fingers under its palm) keeps its own basis: the inverse is what holds its world)
    o, p = bpy.data.objects[child], bpy.data.objects[parent]
    pw, w, basis = p.matrix_world.copy(), o.matrix_world.copy(), o.matrix_basis.copy()
    o.parent = p
    o.matrix_parent_inverse = pw.inverted() @ w @ basis.inverted()


if "leg_chain" in M:  # (prepare_flat: the leg parts in a chain from the thigh down, each finger a chain from the palm out; both sides)
    for side in (1, -1):
        tw = (lambda n: n) if side > 0 else _twin0
        for ch, par in M["leg_chain"]:
            _hang(tw(ch), tw(par))
        for chain in M["fingers"]:
            prev = M["L"]["palm"]
            for seg in chain:
                _hang(tw(seg), tw(prev))
                prev = seg
    bpy.context.view_layer.update()
_TW = {k: _twin0(v) for k, v in M["L"].items()}


def dark_circles(name, side, dark="基础色.002"):
    """the round recesses on a part's outer side in the dark colour, as the thighs' are (the Developer 2026-11-11: "add dark color to
    those circles on the shoulder sides, like on the thigh sides"). The side plate's facing found from its faces; each circle by
    its ring of small wall faces across that facing; the walls take the dark material and a dark disc is laid over each circle at
    the plate (the plate's own long triangles run across the circles' floors, so those can't simply be recoloured)."""
    import bmesh
    o = bpy.data.objects[name]
    if o.data.users > 1:
        o.data = o.data.copy()
    me = o.data
    if dark not in [m.name for m in me.materials]:
        me.materials.append(bpy.data.materials[dark])
    di = [m.name for m in me.materials].index(dark)
    mw = o.matrix_world
    mi = mw.inverted()
    R = mw.to_3x3()
    bm = bmesh.new()
    bm.from_mesh(me)
    bm.faces.ensure_lookup_table()
    out_x = max((mw @ v.co).x * side for v in bm.verts)
    side_f = [f for f in bm.faces if (mw @ f.calc_center_median()).x * side > out_x - 0.6]
    npl = Vector()
    for f in side_f:
        n = (R @ f.normal).normalized()
        if n.x * side > 0.5:
            npl += n * f.calc_area()
    npl.normalize()
    cand = {f.index for f in side_f if abs((R @ f.normal).normalized().dot(npl)) < 0.6 and f.calc_area() < 0.02}  # (the walls lean with the plate: a third of the way to its facing)
    seen = set()
    rings = []
    for i in cand:
        if i in seen:
            continue
        st, comp = [i], []
        seen.add(i)
        while st:
            j = st.pop()
            comp.append(j)
            for e in bm.faces[j].edges:
                for h in e.link_faces:
                    if h.index in cand and h.index not in seen:
                        seen.add(h.index)
                        st.append(h.index)
        if len(comp) >= 10:
            vs = [mw @ v.co for j in comp for v in bm.faces[j].verts]
            lo = Vector([min(v[k] for v in vs) for k in range(3)])
            hi = Vector([max(v[k] for v in vs) for k in range(3)])
            c = (lo + hi) / 2
            rr = max((v - c).length for v in vs)
            if rr < 0.3:  # (a circle, not the plate's own edge)
                rings.append((c, rr + 0.02, vs))
    n = 0
    for f in bm.faces:  # (the walls and the floor: every face inside a circle)
        for c, r, _ in rings:
            if all(((mw @ v.co) - c).length <= r for v in f.verts):
                f.material_index = di
                n += 1
                break
    u = npl.cross(Vector((0, 0, 1))).normalized()
    t = npl.cross(u)
    bm.to_mesh(me)
    bm.free()
    print("RIG dark circles", name, len(rings), "circles,", n, "faces")


for _k in M.get("dark_circles", []):
    dark_circles(M["L"][_k], 1.0)
    dark_circles(_TW[_k], -1.0)

# the legs slid in along the hip axle till the thighs cover the bar beside the pelvis (the Developer's paint-over 2026-11-10:
# "nudged them along back towards the body covering the grey bar"); the jump units stay where they were
LEG_IN = M["leg_in"]  # (the F-4's 0.15: a sliver of the bar left showing, the thighs clear of the pelvis, the Developer 2026-11-10)
_LEGPAIRS = ((M["L"]["thigh"], M["L"]["unitmount"], 1.0), (_TW["thigh"], _TW["unitmount"], -1.0))
for _thigh, _mount, _sx in _LEGPAIRS:
    _t = bpy.data.objects[_thigh]
    _m = bpy.data.objects[_mount]
    _mw = _m.matrix_world.copy()
    _t.matrix_world = Matrix.Translation((-_sx * LEG_IN, 0, 0)) @ _t.matrix_world
    bpy.context.view_layer.update()
    _m.matrix_world = _mw
bpy.context.view_layer.update()

# the legs lengthened 15%, most of it in the shins (the Developer 2026-11-10: "try your leg length 15% increase"; their eye says a
# TSF is about 2/3 legs, this model 58%: docs/excalibur_models.md). Every leg part is stretched upright piecewise: the feet as they
# were, ankle to knee by SHIN_K, knee to hip by THIGH_K; everything above the hips (and the jump units on them) raised to match.
ANKLE_Z, KNEE_Z, HIP_Z0 = M["joints_z"]  # (the model's joints, as imported; the F-4's 1.41, 6.35, 10.07)
SHIN_K, THIGH_K = (1.0 + 0.20 / 3.0, 1.0 + 0.09 / 3.0) if M.get("leg_stretch", True) else (1.0, 1.0)  # (MODELS "leg_stretch" False: his own legs) (+5% of the leg: the Developer 2026-11-11, "put 5% in game as the test model"; +15% was x1.20 / x1.09)
LEG_ADD = (KNEE_Z - ANKLE_Z) * (SHIN_K - 1) + (HIP_Z0 - KNEE_Z) * (THIGH_K - 1)


def _leg_z(z):
    if z <= ANKLE_Z:
        return z
    if z <= KNEE_Z:
        return ANKLE_Z + (z - ANKLE_Z) * SHIN_K
    k = ANKLE_Z + (KNEE_Z - ANKLE_Z) * SHIN_K
    if z <= HIP_Z0:
        return k + (z - KNEE_Z) * THIGH_K
    return z + LEG_ADD


def _sub(o):
    out = [o]
    for ch in o.children:
        out += _sub(ch)
    return out


_legs = set()
for _thigh, _mount, _sx in _LEGPAIRS:
    _legs |= {x.name for x in _sub(bpy.data.objects[_thigh])} - {x.name for x in _sub(bpy.data.objects[_mount])}
for o in MESH:
    if o.data.users > 1:
        o.data = o.data.copy()
    mw, mi = o.matrix_world, o.matrix_world.inverted()
    for v in o.data.vertices:
        w = mw @ v.co
        w.z = _leg_z(w.z) if o.name in _legs else w.z + LEG_ADD
        v.co = mi @ w
    o.data.update()
bpy.context.view_layer.update()

# the hands straightened onto their forearms (the Developer 2026-11-10: "its hands/wrists look too bent, they may need straightening
# to be in line with forearm"): each hand (the palm and its fingers) turned about the wrist till it carries on the forearm's line


def _bb(o):
    vs = [o.matrix_world @ v.co for v in o.data.vertices]
    return Vector([min(v[i] for v in vs) for i in range(3)]), Vector([max(v[i] for v in vs) for i in range(3)])


for _fore, _elbow, _palm in ((M["L"]["fore"], M["L"]["elbow"], M["L"]["palm"]), (_TW["fore"], _TW["elbow"], _TW["palm"])):
    f0, f1 = _bb(bpy.data.objects[_fore])
    p0, p1 = _bb(bpy.data.objects[_palm])
    e0, e1 = _bb(bpy.data.objects[_elbow])
    wrist = (Vector([max(f0[i], p0[i]) for i in range(3)]) + Vector([min(f1[i], p1[i]) for i in range(3)])) / 2
    if "wr" in M.get("joint_at", {}):  # (the wrist given outright: his own pivot, in the middle of the cuff)
        _w = M["joint_at"]["wr"]
        wrist = Vector((math.copysign(_w[0], (p0.x + p1.x)), _w[1], _w[2]))
    fore_dir = (wrist - (e0 + e1) / 2).normalized()
    hand_dir = (Vector(((p0.x + p1.x) / 2, (p0.y + p1.y) / 2, p0.z)) - wrist).normalized()
    turn = hand_dir.rotation_difference(fore_dir).to_matrix()
    print("RIG hand straightened %.1f degrees" % math.degrees(hand_dir.angle(fore_dir)))
    for o in _sub(bpy.data.objects[_palm]):
        mw, mi = o.matrix_world, o.matrix_world.inverted()
        for v in o.data.vertices:
            v.co = mi @ (wrist + turn @ (mw @ v.co - wrist))
        o.data.update()
bpy.context.view_layer.update()


def box(o):
    vs = [o.matrix_world @ v.co for v in o.data.vertices]
    mn = Vector([min(v[i] for v in vs) for i in range(3)])
    mx = Vector([max(v[i] for v in vs) for i in range(3)])
    return mn, mx, (mn + mx) / 2


B = {o.name: box(o) for o in MESH}
OB = bpy.data.objects


def mirror(name):
    """The other side's twin of a part: the same triangles, at the mirrored place."""
    c = B[name][2]
    want = Vector((-c.x, c.y, c.z))
    n = len(OB[name].data.polygons)
    best = min((o for o in MESH if len(o.data.polygons) == n and o.name != name), key=lambda o: (B[o.name][2] - want).length)
    assert (B[best.name][2] - want).length < 0.3, name
    return best.name


# the +X side's parts (the machine faces -Y, so +X is its LEFT)
L = dict(M["L"])
R = {k: mirror(v) for k, v in L.items()}
PELVIS, WAIST, NECK = M["pelvis"], M["waist"], M["neck"]


def c(n):
    return B[n][2]


def mn(n):
    return B[n][0]


def mx(n):
    return B[n][1]


def joints(S, s):
    """This side's joints (s = +1 left / -1 right)."""
    hip = Vector((s * (abs(mx(S["axle"]).x if s > 0 else mn(S["axle"]).x) + abs(mn(S["thigh"]).x if s > 0 else mx(S["thigh"]).x)) / 2, c(S["axle"]).y, c(S["axle"]).z))
    knee = c(S["knee"]) + Vector((0, -0.3, 0))  # (a little forward of the joint piece: the IK's bend)
    ankle = c(S["ankle"])
    toe = c(S["toe"])
    toe_tip = Vector((toe.x, mn(S["toe"]).y - 1.0, 0.5))
    clav0 = Vector((s * min(abs(mn(S["drum"]).x), abs(mx(S["drum"]).x)), c(S["drum"]).y, c(S["drum"]).z))
    clav1 = Vector((s * max(abs(mn(S["drum"]).x), abs(mx(S["drum"]).x)), c(S["drum"]).y, c(S["drum"]).z))
    sh = Vector((c(S["uarm"]).x, c(S["uarm"]).y, mx(S["uarm"]).z - 0.35))
    el = c(S["elbow"])
    a0, a1 = Vector([max(mn(S["fore"])[i], mn(S["palm"])[i]) for i in range(3)]), Vector([min(mx(S["fore"])[i], mx(S["palm"])[i]) for i in range(3)])
    wr = (a0 + a1) / 2
    hand_end = Vector((c(S["palm"]).x, c(S["palm"]).y, mn(S["palm"]).z))
    out = dict(hip=hip, knee=knee, ankle=ankle, toe=toe, toe_tip=toe_tip, clav0=clav0, clav1=clav1, sh=sh, el=el, wr=wr, hand_end=hand_end)
    for k, v in M.get("joint_at", {}).items():  # (a joint given outright, the +X side's: MODELS "joint_at")
        out[k] = Vector((s * v[0], v[1], v[2]))
    return out


JL, JR = joints(L, 1), joints(R, -1)


def fist_centre(palm):
    """The hole the curled fingers close round: the mean of the fingers' segments, the thumb (the highest chain) left out."""
    kids = sorted(OB[palm].children, key=lambda o: B[o.name][2].z)
    segs = []
    for k in kids[:-1]:
        o = k
        while o is not None:
            segs.append(B[o.name][2])
            o = o.children[0] if o.children else None
    return sum(segs, Vector()) / len(segs)


GRIP = {"L": fist_centre(L["palm"]), "R": fist_centre(R["palm"])}


def finger_chains(palm):
    """Each finger (the thumb too) from the palm out: its segments' names, base to tip."""
    out = []
    for k in sorted(OB[palm].children, key=lambda o: (B[o.name][2].y, B[o.name][2].z)):
        ch, o = [], k
        while o is not None:
            ch.append(o.name)
            o = o.children[0] if o.children else None
        out.append(ch)
    return out


def pivot(a, b):
    """Where part b hinges on part a: the middle of their overlap (or between their middles if they don't overlap)."""
    lo = Vector([max(mn(a)[i], mn(b)[i]) for i in range(3)])
    hi = Vector([min(mx(a)[i], mx(b)[i]) for i in range(3)])
    if all(lo[i] <= hi[i] for i in range(3)):
        return (lo + hi) / 2
    return (c(a) + c(b)) / 2


FINGERS = {"L": finger_chains(L["palm"]), "R": finger_chains(R["palm"])}


def unit_balls(S, s):
    """The jump unit's two ball joints: where its arm meets the machine (the inner end) and where the unit hangs off it (the outer)."""
    if "ball0" in S:  # (an arm with a ball modelled at each end)
        return c(S["ball0"]), c(S["ball1"])
    a, b = abs(mn(S["unitmount"]).x), abs(mx(S["unitmount"]).x)
    lo, hi = min(a, b), max(a, b)
    y, z = c(S["unitmount"]).y, c(S["unitmount"]).z
    return Vector((s * (lo + 0.3), y, z)), Vector((s * (hi - 0.3), y, z))
pelvis = Vector((0, c(L["axle"]).y, c(L["axle"]).z))
if "hip" in M.get("joint_at", {}):  # (the hips given outright: the pelvis turns on their line)
    pelvis = Vector((0, JL["hip"].y, JL["hip"].z))
spine0 = Vector((0, c(WAIST).y, M.get("spine_z", mn(WAIST).z + 0.1)))
neck = c(NECK)
head_top = Vector((0, neck.y, mx(M["head"]).z))

# ---- the armature
arm = bpy.data.armatures.new(MODEL + "_excalibur_skeleton")
rig = bpy.data.objects.new(MODEL + "_excalibur_rig", arm)
sc.collection.objects.link(rig)
bpy.context.view_layer.objects.active = rig
rig.select_set(True)
rig.show_in_front = True
bpy.ops.object.mode_set(mode="EDIT")
E = {}


def bone(name, h, t, parent=None, deform=True):
    e = arm.edit_bones.new(name)
    e.head, e.tail = h, t
    e.use_deform = deform
    if parent:
        e.parent = E[parent]
    e.align_roll(Vector((0, -1, 0)) if abs((t - h).normalized().z) > 0.7 else Vector((0, 0, 1)))
    E[name] = e
    return e


bone("root", Vector((0, 0, 0)), Vector((0, -2, 0)), deform=False)
bone("pelvis", pelvis, pelvis + Vector((0, 0, 1.1)), "root")
bone("spine", spine0, Vector((0, spine0.y + 0.3, neck.z - 0.6)), "pelvis")
bone("head", neck, head_top, "spine")
for s, J in (("L", JL), ("R", JR)):
    bone("clavicle." + s, J["clav0"], J["clav1"], "spine")
    bone("upper_arm." + s, J["sh"], J["el"], "clavicle." + s)
    bone("forearm." + s, J["el"], J["wr"], "upper_arm." + s)
    bone("hand." + s, J["wr"], J["hand_end"], "forearm." + s)
    bone("gun." + s, GRIP[s], GRIP[s] + Vector((0, 0, -1.0)), "hand." + s)
    # a bone for every finger segment (the Developer 2026-11-10: "separate poseable fingers"): each hinged where it meets the last
    for fi, ch in enumerate(FINGERS[s]):
        prev, prev_part = "hand." + s, (L if s == "L" else R)["palm"]
        for si, part in enumerate(ch):
            h = pivot(prev_part, part)
            t = pivot(part, ch[si + 1]) if si + 1 < len(ch) else c(part) + (c(part) - h)
            nm = "finger%d_%d.%s" % (fi, si, s)
            bone(nm, h, t if (t - h).length > 0.05 else h + Vector((0, 0, -0.2)), prev)
            prev, prev_part = nm, part
    # the jump unit on two ball joints (the Developer 2026-11-10): its arm's on the machine, the unit's on the arm
    b0, b1 = unit_balls(L if s == "L" else R, 1 if s == "L" else -1)
    bone("unit_mount." + s, b0, b1, "pelvis")
    bone("unit." + s, b1, b1 + Vector((0, 0, -1.5)), "unit_mount." + s)
    bone("thigh." + s, J["hip"], J["knee"], "pelvis")
    E["thigh." + s].use_connect = False
    bone("shin." + s, J["knee"], J["ankle"], "thigh." + s)
    bone("foot." + s, J["ankle"], J["toe"], "shin." + s)
    bone("toe." + s, J["toe"], J["toe_tip"], "foot." + s)
    # controls: the foot's IK target (the foot bone's twin on the root) and the knee's pole
    f = bone("foot_ik." + s, J["ankle"], J["toe"], "root", deform=False)
    f.roll = E["foot." + s].roll
    bone("knee_pole." + s, Vector((J["knee"].x, -12.0, J["knee"].z)), Vector((J["knee"].x, -13.0, J["knee"].z)), "root", deform=False)
bpy.ops.object.mode_set(mode="OBJECT")

# ---- each part onto its bone: the part named, else its nearest named ancestor
ASSIGN = {PELVIS: "pelvis", WAIST: "spine", NECK: "head"}
ASSIGN.update({n: "spine" for n in M["spine_parts"]})
ASSIGN.update({n: "head" for n in M["head_parts"]})
for S, s in ((L, "L"), (R, "R")):
    ASSIGN.update({S["axle"]: "pelvis", S["unitmount"]: "unit_mount." + s, S["unit"]: "unit." + s, S["thigh"]: "thigh." + s, S["knee"]: "shin." + s, S["ankle"]: "foot." + s,
                   S["toe"]: "toe." + s, S["drum"]: "clavicle." + s, S["uarm"]: "upper_arm." + s, S["elbow"]: "forearm." + s, S["palm"]: "hand." + s,
                   # (the shoulder block swings with its arm, as the new Kagerou's pauldron does: the Developer 2026-11-10, "the
                   # shoulders dont move with the arms")
                   S["block"]: "upper_arm." + s})
    for fi, ch in enumerate(FINGERS[s]):
        for si, part in enumerate(ch):
            ASSIGN[part] = "finger%d_%d.%s" % (fi, si, s)


def owner(o):
    while o is not None:
        if o.name in ASSIGN:
            return ASSIGN[o.name]
        o = o.parent
    return "pelvis"


own = {o.name: owner(o) for o in MESH}
world = {o.name: o.matrix_world.copy() for o in MESH}
if "leg_chain" in M:  # (his flat models: each part's own transform baked into its mesh first, so its skew (an unevenly scaled,
    # turned parent's) survives going onto the bone; a bone parent can't hold it and the fingers drifted)
    for o in MESH:
        if o.data.users > 1:
            o.data = o.data.copy()
        o.data.transform(world[o.name])
        world[o.name] = Matrix.Identity(4)
for o in MESH:
    o.parent = None
for o in MESH:
    o.parent = rig
    o.parent_type = "BONE"
    o.parent_bone = own[o.name]
    bpy.context.view_layer.update()
    o.matrix_world = world[o.name]
bpy.context.view_layer.update()
print("RIG parts per bone:", {b: sum(1 for v in own.values() if v == b) for b in sorted(set(own.values()))})

# ---- constraints: two-bone IK to the foot targets, the feet copy their targets' turn
for s in "LR":
    pass  # (the feet are keyed directly by the gait below)
for pb in rig.pose.bones:
    pb.rotation_mode = "QUATERNION"


def rest_rot(name):
    return rig.data.bones[name].matrix_local.to_3x3().to_quaternion()


def set_world(name, rot=None, move=None):
    """Turn a bone by `rot` (a quaternion in the armature's own axes) about its head and move it by `move` (armature axes),
    as local channels."""
    pb = rig.pose.bones[name]
    r = rest_rot(name)
    pb.rotation_quaternion = r.inverted() @ (rot or Quaternion()) @ r
    pb.location = r.inverted() @ (move or Vector())


def rx(deg):
    return Quaternion((1, 0, 0), math.radians(deg))


def ry(deg):
    return Quaternion((0, 1, 0), math.radians(deg))


def rz(deg):
    return Quaternion((0, 0, 1), math.radians(deg))


# The legs solved here, two-bone, not by Blender's IK: its solve turned the thigh and shin about their own length (the knee
# pieces ended up facing sideways, the Developer 2026-11-10: "the kneecap was front facing when you imported, but after rigging its
# 90 degrees sideways"). Each leg keeps its rest plane (the hip, the knee and the ankle), turned only with the pelvis, so a bone
# never twists.
def frame(y, x):
    y = y.normalized()
    x = (x - y * x.dot(y)).normalized()
    return Matrix((x, y, x.cross(y))).transposed()


REST_LEG = {}
for s_, J_ in (("L", JL), ("R", JR)):
    t0, s0 = J_["knee"] - J_["hip"], J_["ankle"] - J_["knee"]
    # (the knee's hinge: straight across the machine. Its rest legs are near straight and splayed out, so the plane through the
    # hip, the knee and the ankle was tilted by the splay and the shin was swung round in it: the Developer 2026-11-10, "the legs
    # STILL WRONG, its rotated, look where the shin part is")
    REST_LEG[s_] = (t0, s0, Vector((1, 0, 0)))


def solve_leg(s, hip, ankle, q_pelvis):
    """The thigh's and the shin's turns (armature axes) putting the ankle at `ankle` from a hip at `hip`."""
    t0, s0, n0 = REST_LEG[s]
    l1, l2 = t0.length, s0.length
    d = ankle - hip
    dl = min(d.length, l1 + l2 - 1e-4)
    n = q_pelvis @ n0
    n = (n - d.normalized() * n.dot(d.normalized())).normalized()
    u = n.cross(d).normalized()
    if u.y > 0:  # (the knee forward, -Y)
        u = -u
    a = (l1 * l1 - l2 * l2 + dl * dl) / (2 * dl)
    knee = hip + d.normalized() * a + u * math.sqrt(max(l1 * l1 - a * a, 0.0))
    q1 = (frame(knee - hip, n) @ frame(t0, n0).inverted()).to_quaternion()
    q2 = (frame(ankle - knee, n) @ frame(s0, n0).inverted()).to_quaternion()
    return q1, q2


def fcurves(act):
    """An action's curves (Blender 5's actions keep them in layers / strips / channel bags, not on the action)."""
    out = list(getattr(act, "fcurves", []) or [])
    for ly in getattr(act, "layers", []):
        for st in ly.strips:
            for cb in st.channelbags:
                out += list(cb.fcurves)
    return out


def smooth(x):
    return x * x * (3 - 2 * x)


GAITS = {
    # v m/s, frames a cycle, stance share, front / back reach share of the stance, hips: base, rise (+ highest at mid-stance:
    # a walk vaults over the leg; - lowest: a run sinks into it), swing lift (m), lean, arm swing, elbow, feet set in to this x
    # (the stance knee near straight: a 10% shorter hip-to-ankle span is already a 50 degree knee on these legs, so the hips vault
    # over the planted leg, low at the strike and high at mid-stance)
    "walk": dict(v=13.0, n=22, beta=0.6, front=0.5, base=9.74, rise=0.26, lift=0.9, lean=5.0, arm=12.0, elbow=-18.0, foot_x=3.0, twist=6.0),
    "run": dict(v=25.0, n=16, beta=0.5, front=0.45, base=9.65, rise=0.3, lift=1.9, lean=13.0, arm=24.0, elbow=-55.0, foot_x=2.8, twist=9.0),
}


def foot_at(g, p):
    """One foot at its phase p: forward offset from its rest (m, + ahead), lift (m), pitch (degrees, + toe up)."""
    S = g["v"] * g["beta"] * g["n"] / FPS
    rf, rb = S * g["front"], S * (1 - g["front"])
    if p < g["beta"]:
        s = p / g["beta"]
        f = rf - s * (rf + rb)
        pitch = 12.0 * max(0.0, 1 - s / 0.1)  # (landing on the heel, rolled flat)
        up = 0.0
        if s > 0.8:  # (the heel lifting into the toe-off)
            pitch = -22.0 * smooth((s - 0.8) / 0.2)
            up = 1.5 * math.sin(math.radians(-pitch))
        return f, up, pitch
    s = (p - g["beta"]) / (1 - g["beta"])
    f = -rb + smooth(s) * (rf + rb)
    up = g["lift"] * math.sin(math.pi * s ** 0.75) + 1.5 * math.sin(math.radians(22.0)) * (1 - smooth(min(1.0, s / 0.3)))
    keys = [(0.0, -22.0), (0.35, -8.0), (0.75, 6.0), (1.0, 12.0)]
    for (a0, b0), (a1, b1) in zip(keys, keys[1:]):
        if s <= a1:
            pitch = b0 + (b1 - b0) * smooth((s - a0) / (a1 - a0))
            break
    return f, up, pitch


def key_gait(name):
    g = GAITS[name]
    rig.animation_data_create()
    rig.animation_data.action = None
    for fr in range(g["n"] + 1):
        p = fr / g["n"]
        sc.frame_set(fr + 1)
        b = g["beta"] / 2
        h = g["base"] + g["rise"] * math.cos(4 * math.pi * (p - b))
        sway = 0.14 * math.cos(2 * math.pi * (p - b))
        lead = math.cos(2 * math.pi * p)  # (+1: the left leg ahead at its strike)
        q_pelvis = rz(g["twist"] * 0.6 * lead) @ ry(-2.5 * math.cos(2 * math.pi * (p - b))) @ rx(g["lean"] * 0.4)
        set_world("pelvis", rot=q_pelvis, move=Vector((sway, 0, h - pelvis.z)))
        bpy.context.view_layer.update()
        set_world("spine", rot=rz(-g["twist"] * lead) @ rx(g["lean"] * 0.6 + 1.5 * math.cos(4 * math.pi * (p - 0.05))))
        set_world("head", rot=rx(-g["lean"] * 0.7))
        for s, ph, J, side in (("L", p, JL, 1), ("R", (p + 0.5) % 1.0, JR, -1)):
            f, up, pitch = foot_at(g, ph)
            want = Vector((side * g["foot_x"], J["ankle"].y - f, J["ankle"].z + up))
            set_world("foot_ik." + s, rot=rx(-pitch), move=want - J["ankle"])
            q1, q2 = solve_leg(s, rig.pose.bones["thigh." + s].head.copy(), want, q_pelvis)
            set_world("thigh." + s, rot=q_pelvis.inverted() @ q1)
            set_world("shin." + s, rot=q1.inverted() @ q2)
            a = g["arm"] * (lead if s == "L" else -lead)  # (the arm back as its leg comes forward)
            set_world("upper_arm." + s, rot=rx(a))
            set_world("forearm." + s, rot=rx(g["elbow"] - 0.4 * a))
            set_world("clavicle." + s)
            set_world("hand." + s)
            set_world("toe." + s)
        for pb in rig.pose.bones:
            if pb.name in ("foot.L", "foot.R", "root") or pb.name.startswith("knee_pole"):
                pb.location, pb.rotation_quaternion = Vector(), Quaternion()
            if pb.name.startswith(("thigh", "shin")):
                pb.location = Vector()
            pb.keyframe_insert("location", frame=fr + 1)
            pb.keyframe_insert("rotation_quaternion", frame=fr + 1)
    act = rig.animation_data.action
    act.name = name + "_controls"
    act.use_fake_user = True
    for fc in fcurves(act):
        for k in fc.keyframe_points:
            k.interpolation = "LINEAR"
    return act


# ==== The new Kagerou's walk and run (tools/blender/kagerou_anim.py, "Animating new skeleton"), moved onto this rig (the Developer
# 2026-11-10: "match it a bit more to animating new skeletons new walk and run animation"). The same gait maths, phases, angles and
# speeds; only the joints, the hip height (the same share of the leg straight) and the foot (its own heel and toe) are the F-4's.
# Worked in that script's frame (forward +Y), then mirrored front to back onto this model (forward -Y): FM flips y.
FM = Matrix(((1, 0, 0), (0, -1, 0), (0, 0, 1)))


def FL(v):
    return Vector((v.x, -v.y, v.z))


KJ = {}
for sd, J_ in ((1, JL), (-1, JR)):
    KJ[sd] = {"hip": J_["hip"], "knee": J_["knee"], "ankle": J_["ankle"], "ball": J_["toe"], "clav_root": J_["clav0"], "shoulder": J_["sh"],
              "elbow": J_["el"], "wrist": J_["wr"], "hand_tip": J_["hand_end"]}
KC = {"pelvis": pelvis, "waist": spine0, "collar": neck}


def joint(name, side=1):
    return FL(KC[name] if name in KC else KJ[side][name])


ANK0 = joint("ankle")
HEEL_Y, TOE_Y = M["sole"]  # (the F-4's sole: 1.8 m behind the ankle, 2.6 ahead)
FWD = Vector((0, 1, 0))
FOREARM_MAX = 105.0  # degrees the forearm points up from hanging straight down, at most
ARM_REST_BEND = M["arm_rest_bend"]  # (the F-4's forearms already hang ~28 degrees forward at rest)
if ARM_REST_BEND is None:  # (worked out: how far the forearm hangs forward of straight down at rest)
    _fa = JL["wr"] - JL["el"]
    ARM_REST_BEND = max(0.0, math.degrees(math.atan2(-_fa.y, -_fa.z)))
    print("RIG forearm rest bend %.1f degrees" % ARM_REST_BEND)


def Rx(d):
    return Matrix.Rotation(math.radians(d), 3, "X")


def Ry(d):
    return Matrix.Rotation(math.radians(d), 3, "Y")


def Rz(d):
    return Matrix.Rotation(math.radians(d), 3, "Z")


def spline(keys, t0, t1, u):
    n = len(keys)
    m = [t0] + [(keys[i + 1][1] - keys[i - 1][1]) / (keys[i + 1][0] - keys[i - 1][0]) for i in range(1, n - 1)] + [t1]
    for i in range(n - 1):
        if u <= keys[i + 1][0] or i == n - 2:
            h = keys[i + 1][0] - keys[i][0]
            t = (u - keys[i][0]) / h
            a, b = keys[i][1], keys[i + 1][1]
            return (2 * t ** 3 - 3 * t ** 2 + 1) * a + (t ** 3 - 2 * t ** 2 + t) * h * m[i] + (-2 * t ** 3 + 3 * t ** 2) * b + (t ** 3 - t ** 2) * h * m[i + 1]


def frame_of(n_axis, d):
    return Matrix((n_axis, d, n_axis.cross(d))).transposed()


# its hip heights moved by the same share of the leg (theirs 8.7 m hip to ankle with 2.5 m ankles; the F-4's 8.98 m with 1.41 m)
_LEG = (JL["knee"] - JL["hip"]).length + (JL["ankle"] - JL["knee"]).length
LEG_K = _LEG / 8.7
HIP_Z = {"walk": JL["ankle"].z + (10.25 - 2.5) * LEG_K, "run": JL["ankle"].z + (10.0 - 2.5) * LEG_K}
GAITS = {
    "walk": {
        "cycle": 2.0, "speed": 8.0, "duty": 0.62, "s0": 0.42, "foot_x": 2.4 - LEG_IN,
        "hip_z": HIP_Z["walk"], "bob": 0.2, "bob_sign": 1.0, "sway": 0.3, "yaw": 6.0, "roll": 3.0, "lean": 2.0,
        "chest_yaw": -5.0, "spine_lean": 0.0, "head_keep": 0.8,
        "on": 16.0, "heel_end": 0.1, "off": -32.0, "off_start": 0.55,
        "hip_keys": [(0.33, 3.0), (0.66, 26.0)], "knee_keys": [(0.33, 66.0), (0.66, 36.0)],
        "foot_keys": [(0.35, -16.0), (0.7, 6.0)], "foot_t0": 40.0,
        "arm": 17.0, "arm_bias": 2.0, "elbow": 20.0, "elbow_swing": 9.0, "arm_in": 0.0, "elbow_in": 8.0, "shrug": 0.0,
    },
    "run": {
        "cycle": 35.0 / FPS, "speed": 25.0, "duty": 0.36, "s0": 0.28, "foot_x": 2.2 - LEG_IN,
        "hip_z": HIP_Z["run"], "bob": 0.3, "bob_sign": -1.0, "sway": 0.12, "yaw": 11.0, "roll": 3.5, "lean": 7.0,
        "chest_yaw": -9.0, "spine_lean": 3.0, "head_keep": 0.75,
        "on": 6.0, "heel_end": 0.1, "off": -42.0, "off_start": 0.32,
        "hip_keys": [(0.25, -6.0), (0.5, 38.0), (0.76, 60.0)], "knee_keys": [(0.25, 98.0), (0.5, 128.0), (0.76, 74.0)],
        "foot_keys": [(0.3, -72.0), (0.6, -28.0), (0.85, 8.0)], "foot_t0": -90.0,
        "arm": 36.0, "arm_bias": 8.0, "elbow": 95.0, "elbow_swing": 14.0, "arm_in": 4.0, "elbow_in": 16.0, "shrug": 3.0,
    },
}
# carrying a Type 87 in each hand: the new Kagerou's armed walk and run (kagerou_anim.py: the same legs, the arms held up and pumping less)
GAITS["walk_armed"] = dict(GAITS["walk"], gun=True, arm=7.0, arm_bias=14.0, elbow=70.0, elbow_swing=4.0, arm_in=4.0, elbow_in=6.0)
GAITS["run_armed"] = dict(GAITS["run"], gun=True, arm=20.0, arm_bias=12.0, elbow=85.0, elbow_swing=8.0, arm_in=5.0, elbow_in=8.0)
# less mincing (the Developer 2026-11-10: "less mincing ... running to the hair stylist"): a heavy machine's run, not a catwalk.
# The feet set wide (they were nearly on one line), far less hip swing and roll, a lower knee drive and heel tuck, the arms
# pumping less, more weight down into each step and more lean into it.
GAITS["run"].update(foot_x=2.6, yaw=4.0, roll=1.5, sway=0.06, chest_yaw=-4.0, lean=10.0, spine_lean=2.0, bob=0.4,
                    hip_keys=[(0.25, -4.0), (0.5, 30.0), (0.76, 46.0)], knee_keys=[(0.25, 78.0), (0.5, 100.0), (0.76, 62.0)],
                    arm=18.0, arm_bias=6.0, elbow=80.0, elbow_swing=8.0, shrug=0.0)
GAITS["run_armed"].update(foot_x=2.6, yaw=4.0, roll=1.5, sway=0.06, chest_yaw=-4.0, lean=10.0, spine_lean=2.0, bob=0.4,
                          hip_keys=[(0.25, -4.0), (0.5, 30.0), (0.76, 46.0)], knee_keys=[(0.25, 78.0), (0.5, 100.0), (0.76, 62.0)])
GAITS["walk"].update(foot_x=2.6, yaw=3.0, roll=1.5, sway=0.12)
# the non-mincing run kept as it is ("run": the Developer 2026-11-10, "looks good, save it as non-mincing"), and a longer stride
# tried beside it: the same speed in a slower cycle (1.4 s, not 1.17 s), each foot down for less of it, the thigh reaching further
GAITS["run_nonmincing_longerstride"] = dict(GAITS["run"], cycle=42.0 / FPS, duty=0.32, s0=0.3,
                         hip_keys=[(0.25, -2.0), (0.5, 34.0), (0.76, 54.0)], knee_keys=[(0.25, 80.0), (0.5, 104.0), (0.76, 60.0)])
GAITS["walk_armed"].update(foot_x=2.6, yaw=3.0, roll=1.5, sway=0.12)
for _g in GAITS.values():
    _g["n"] = int(round(_g["cycle"] * FPS))
    _g["v"] = _g["speed"]


class Gait:
    def __init__(self, g):
        self.g = g
        self.N = g["n"]
        self.T = self.N / float(FPS)
        self.span = g["duty"] * g["speed"] * self.T
        self.pelvis0 = joint("pelvis")
        self.hipz0 = joint("hip").z
        self.hipy0 = joint("hip").y
        self.stretched = 0

    def body(self, ph):
        g = self.g
        mid = g["duty"] * 0.45
        z = g["hip_z"] + g["bob"] * g["bob_sign"] * math.cos(4 * math.pi * (ph - mid))
        x = g["sway"] * math.cos(2 * math.pi * (ph - mid))
        p = Vector((x, self.pelvis0.y, self.pelvis0.z + (z - self.hipz0)))
        Dr = Rz(g["yaw"] * math.cos(2 * math.pi * ph)) @ Rx(-g["lean"]) @ Ry(-g["roll"] * math.cos(2 * math.pi * (ph - mid)))
        return p, Dr

    def hip_at(self, ph, side):
        p, Dr = self.body(ph)
        return p + Dr @ (joint("hip", side) - self.pelvis0), p, Dr

    def theta(self, s):
        g = self.g
        if s < g["heel_end"]:
            return g["on"] * (1.0 - smooth(s / g["heel_end"]))
        if s > g["off_start"]:
            return g["off"] * ((s - g["off_start"]) / (1.0 - g["off_start"])) ** 1.6
        return 0.0

    def stance_ankle(self, s, side):
        th = self.theta(s)
        py = HEEL_Y if th > 0 else TOE_Y
        G = self.hipy0 + self.span * (self.g["s0"] - s)
        return Vector((side * self.g["foot_x"], G + py, 0.0)) + Rx(th) @ Vector((0.0, -py, ANK0.z)), th

    def ik(self, H, A, side):
        L1 = (joint("knee", side) - joint("hip", side)).length
        L2 = (joint("ankle", side) - joint("knee", side)).length
        v = A - H
        d = v.length
        if d > L1 + L2 - 0.002:
            self.stretched += 1
            d = L1 + L2 - 0.002
            A = H + v.normalized() * d
        u = v.normalized()
        pole = Vector((side * 0.08, 1.0, 0.0))
        m = (pole - u * pole.dot(u)).normalized()
        a = math.acos(max(-1.0, min(1.0, (L1 * L1 + d * d - L2 * L2) / (2 * L1 * d))))
        Kn = H + u * (L1 * math.cos(a)) + m * (L1 * math.sin(a))
        return Kn, A, u.cross(m).normalized()

    def angles(self, H, Kn, A):
        t, s = (Kn - H).normalized(), (A - Kn).normalized()
        return math.degrees(math.atan2(t.y, -t.z)), math.degrees(math.atan2(t.y, -t.z) - math.atan2(s.y, -s.z))

    def stance_angles(self, s, side, off):
        ph = (s * self.g["duty"] - off) % 1.0
        H, _, _ = self.hip_at(ph, side)
        A, _ = self.stance_ankle(s, side)
        Kn, A, _ = self.ik(H, A, side)
        return self.angles(H, Kn, A)

    def leg(self, ph, side):
        g = self.g
        off = 0.0 if side > 0 else 0.5
        ps = (ph + off) % 1.0
        H, _, _ = self.hip_at(ph, side)
        if ps < g["duty"]:
            A, th = self.stance_ankle(ps / g["duty"], side)
        else:
            u = (ps - g["duty"]) / (1.0 - g["duty"])
            e = 0.01
            a0, a00 = self.stance_angles(1.0 - e, side, off), self.stance_angles(1.0 - 2 * e, side, off)
            b0, b1 = self.stance_angles(e, side, off), self.stance_angles(2 * e, side, off)
            scale = (1.0 - g["duty"]) / (e * g["duty"])
            hip = spline([(0.0, a0[0])] + g["hip_keys"] + [(1.0, b0[0])], (a0[0] - a00[0]) * scale, (b1[0] - b0[0]) * scale, u)
            knee = spline([(0.0, a0[1])] + g["knee_keys"] + [(1.0, b0[1])], (a0[1] - a00[1]) * scale, (b1[1] - b0[1]) * scale, u)
            L1 = (joint("knee", side) - joint("hip", side)).length
            L2 = (joint("ankle", side) - joint("knee", side)).length
            r1, r2 = math.radians(hip), math.radians(hip - knee)
            A = Vector((side * g["foot_x"], H.y + L1 * math.sin(r1) + L2 * math.sin(r2), H.z - L1 * math.cos(r1) - L2 * math.cos(r2)))
            _, th0 = self.stance_ankle(1.0 - 1e-4, side)
            _, th1 = self.stance_ankle(1e-4, side)
            th = spline([(0.0, th0)] + g["foot_keys"] + [(1.0, th1)], g["foot_t0"], 0.0, u)
        Kn, A, n = self.ik(H, A, side)
        return H, Kn, A, n, th

    def pose(self, ph):
        """Every bone's world turn from rest (this frame), keyed by the F-4 rig's own bone names; the pelvis's place too."""
        g = self.g
        out = {}
        pel, Dr = self.body(ph)
        out["pelvis"] = (Dr, pel)
        twist = math.cos(2 * math.pi * ph)
        Dc = Rz(g["chest_yaw"] * twist) @ Rx(-g["lean"] - g["spine_lean"]) @ Ry(g["roll"] * 0.5 * math.cos(2 * math.pi * (ph - g["duty"] * 0.45)))
        out["spine"] = (Dc, None)
        keep = g["head_keep"]
        out["head"] = (Rz(g["chest_yaw"] * twist * (1.0 - keep)) @ Rx(-(g["lean"] + g["spine_lean"]) * (1.0 - keep)), None)
        for side in (1, -1):
            tag = ".L" if side > 0 else ".R"  # (the F-4's +X is its left)
            off = 0.0 if side > 0 else 0.5
            H, Kn, A, n, th = self.leg(ph, side)
            d0 = (joint("knee", side) - joint("hip", side)).normalized()
            n0 = d0.cross(FWD).normalized()
            d1 = (Kn - H).normalized()
            out["thigh" + tag] = (frame_of(n, d1) @ frame_of(n0, d0).inverted(), None)
            d0s = (joint("ankle", side) - joint("knee", side)).normalized()
            n0s = d0s.cross(FWD).normalized()
            ds = (A - Kn).normalized()
            n2 = (n - ds * n.dot(ds)).normalized()
            out["shin" + tag] = (frame_of(n2, ds) @ frame_of(n0s, d0s).inverted(), None)
            out["foot" + tag] = (Rx(th), None)
            out["toe" + tag] = (Rx(th), None)
            Dcl = Dc
            if g["shrug"]:
                Dcl = Dc @ Matrix.Rotation(math.radians(g["shrug"] * side * math.cos(2 * math.pi * (ph + off))), 3, Vector((0, 1, 0)))
            out["clavicle" + tag] = (Dcl, None)
            sw = math.cos(2 * math.pi * (ph + off - 0.5))
            Du = Dcl @ Rx(g["arm_bias"] + g["arm"] * sw) @ Ry(side * -g["arm_in"])
            out["upper_arm" + tag] = (Du, None)
            a = math.radians(g["elbow_in"])
            axis = Vector((math.cos(a), side * math.sin(a), 0.0))
            # (the forearm kept below the shoulder: the F-4's arms hang from high shoulder blocks, and the full sprint pump put the
            # fist above its head)
            el = max(0.0, g["elbow"] - ARM_REST_BEND) + g["elbow_swing"] * sw
            el = max(0.0, min(el, FOREARM_MAX - ARM_REST_BEND - (g["arm_bias"] + g["arm"] * sw)))
            Df = Du @ Matrix.Rotation(math.radians(el), 3, axis)
            out["forearm" + tag] = (Df, None)
            out["hand" + tag] = (Df, None)
        return out


# ==== SIDESTEPS AND BACKWARDS (the Developer 2026-11-11: "proper higher quality sidestep walk and sidestep-run animations, and
# probably true for reverse walking / running as well"). The same planted feet and IK, moving the way the machine travels: d is the
# travel in this frame (+Y ahead, +X the machine's left). A sidestep never crosses the legs: each foot works about its own place,
# the leading one stepping out, the trailing one closing; backwards the feet reach back and land toe first. The hips hold square
# (the F-4's walk_still); the tables mirror for the other side in the game.
class DirGait(Gait):
    def theta(self, s):
        g = self.g
        if g.get("foot_roll") == "back":  # (backwards: down on the toe, rolled flat, the heel lifting last off the ground)
            if s < g["heel_end"]:
                return -g["on"] * (1.0 - smooth(s / g["heel_end"]))
            if s > g["off_start"]:
                return g["off"] * smooth((s - g["off_start"]) / (1.0 - g["off_start"]))
            return 0.0
        return 0.0  # (sideways: flat)

    def stance_ankle(self, s, side):
        g = self.g
        d = Vector((g["dir"][0], g["dir"][1], 0.0)).normalized()
        th = self.theta(s)
        py = TOE_Y if th < 0 else HEEL_Y
        base = Vector((side * g["foot_x"], self.hipy0, 0.0)) + d * self.span * (g["s0"] - s)
        if th == 0.0:
            return Vector((base.x, base.y, ANK0.z)), 0.0
        return Vector((base.x, base.y + py, 0.0)) + Rx(th) @ Vector((0.0, -py, ANK0.z)), th

    def leg(self, ph, side):
        g = self.g
        off = 0.0 if side > 0 else g.get("phase_off", 0.5)
        # (moving to this frame's left (+X) the left leg leads: the trailing leg's step comes half a beat after it)
        ps = (ph + off) % 1.0
        H, _, _ = self.hip_at(ph, side)
        if ps < g["duty"]:
            A, th = self.stance_ankle(ps / g["duty"], side)
        else:
            u = (ps - g["duty"]) / (1.0 - g["duty"])
            A0, th0 = self.stance_ankle(1.0 - 1e-4, side)
            A1, th1 = self.stance_ankle(1e-4, side)
            e = smooth(u)
            A = A0.lerp(A1, e)
            A.z = A0.z + (A1.z - A0.z) * e + g["lift"] * math.sin(math.pi * u ** 0.85)
            th = th0 + (th1 - th0) * e
        Kn, A, n = self.ik(H, A, side)
        return H, Kn, A, n, th


# the movement's own gaits, for the game's tables (speeds in m/s, cycles in s; the game plays them by the distance moved, so the
# speed only sets each cycle's length)
_SIDE = dict(GAITS["run"], yaw=0.0, roll=1.0, chest_yaw=0.0, spine_lean=0.0, lean=1.0, sway=0.0, arm=4.0, arm_bias=4.0,
             elbow=30.0, elbow_swing=2.0, foot_x=2.4)
# (the stride sideways is held to what two feet side by side allow: a gap of ~1.7 m left between them as they close)
GAITS["side_walk"] = dict(_SIDE, dir=(1.0, 0.0), speed=4.5, cycle=36.0 / FPS, duty=0.66, s0=0.5, lift=0.75, bob=0.15, bob_sign=1.0,
                          hip_z=HIP_Z["walk"], phase_off=0.5, foot_x=2.8)
GAITS["side_run"] = dict(_SIDE, dir=(1.0, 0.0), speed=11.1, cycle=27.0 / FPS, duty=0.42, s0=0.5, lift=1.4, bob=0.3, bob_sign=-1.0,
                         hip_z=HIP_Z["run"] + 0.15, phase_off=0.5, lean=2.0, foot_x=3.0)
_BACK = dict(GAITS["run"], yaw=0.0, roll=1.0, chest_yaw=0.0, spine_lean=0.0, sway=0.08, arm=6.0, arm_bias=4.0, elbow=30.0,
             elbow_swing=3.0, foot_x=2.5)
GAITS["back_walk"] = dict(_BACK, dir=(0.0, -1.0), foot_roll="back", speed=7.0, cycle=48.0 / FPS, duty=0.64, s0=0.42, lift=0.8, bob=0.18,
                          bob_sign=1.0, hip_z=HIP_Z["walk"], lean=-2.0, on=14.0, off=10.0, heel_end=0.14, off_start=0.7)
GAITS["back_run"] = dict(_BACK, dir=(0.0, -1.0), foot_roll="back", speed=14.0, cycle=33.0 / FPS, duty=0.45, s0=0.4, lift=1.5, bob=0.28,
                         bob_sign=-1.0, hip_z=HIP_Z["run"] + 0.1, lean=-4.0, on=16.0, off=12.0, heel_end=0.12, off_start=0.62)
for _k in ("side_walk", "side_run", "back_walk", "back_run"):
    GAITS[_k]["n"] = int(round(GAITS[_k]["cycle"] * FPS))
    GAITS[_k]["v"] = GAITS[_k]["speed"]


# ==== TURNING ON THE SPOT (the Developer 2026-11-11: "animations to position the legs whilst turning sensibly"). Authored turning
# to the LEFT; the game mirrors it for the right. Each planted foot stays put on the ground while the body turns over it, so in this
# frame it orbits the hips' centre and twists (the left foot drifting ahead, its toe turning out to the right; the right one drifting
# back); then it lifts and steps round, set down turned into the turn. One foot always down. The leg's twist (its own yaw at the
# hip, the game's sense: + toes to the left) goes in the table; the IK solves the leg untwisted, so the game's yaw at the hip puts
# the ankle back where it belongs.
class TurnGait(Gait):
    def foot_a(self, s):
        """the planted foot's turn from its middle place (degrees, this frame's Rz) through the stance, s 0..1"""
        g = self.g
        return g["turn"] * g["duty"] * (s - 0.5)

    def place(self, a, side):
        c = Vector((0.0, self.hipy0, 0.0))
        return c + Rz(a) @ Vector((side * self.g["foot_x"], 0.0, 0.0)) + Vector((0.0, 0.0, ANK0.z))

    def foot(self, ph, side):
        g = self.g
        off = 0.0 if side > 0 else 0.5
        ps = (ph + off) % 1.0
        if ps < g["duty"]:
            a = self.foot_a(ps / g["duty"])
            return self.place(a, side), a
        u = (ps - g["duty"]) / (1.0 - g["duty"])
        e = smooth(u)
        a = self.foot_a(1.0) + (self.foot_a(0.0) - self.foot_a(1.0)) * e
        A = self.place(a, side)
        A.z += g["lift"] * math.sin(math.pi * u ** 0.85)
        return A, a

    def leg_yaw(self, ph, side):
        return -self.foot(ph, side)[1]  # (this frame's Rz is the game's turn the other way: its x is the machine's left)

    def leg(self, ph, side):
        H, _, _ = self.hip_at(ph, side)
        A, a = self.foot(ph, side)
        A = H + Rz(-a) @ (A - H)  # (untwisted: the game's yaw at the hip turns it back onto the foot)
        Kn, A, n = self.ik(H, A, side)
        return H, Kn, A, n, 0.0


GAITS["turn"] = dict(_SIDE, turn=64.0, speed=1.0, cycle=34.0 / FPS, duty=0.6, s0=0.5, lift=0.7, bob=0.12, bob_sign=1.0, sway=0.1,
                     roll=1.0, lean=0.0, arm=0.0, elbow_swing=0.0, hip_z=HIP_Z["walk"], foot_x=2.6)
GAITS["turn"]["n"] = int(round(GAITS["turn"]["cycle"] * FPS))
GAITS["turn"]["v"] = GAITS["turn"]["speed"]

# a narrower machine's feet brought in by as much as its hips are (MODELS "foot_dx"; the F-4's own as authored)
for _g in GAITS.values():
    if "foot_x" in _g:
        _g["foot_x"] += M.get("foot_dx", 0.0)
    if "cycle" in _g and M.get("stride_k"):  # (shorter legs: each cycle shorter by as much, more steps at the same speed)
        _g["cycle"] *= M["stride_k"]
        if "n" in _g:
            _g["n"] = int(round(_g["cycle"] * FPS))
# (a machine's own stance for turning on the spot, MODELS "turn_foot_x": the F-15's legs are built to stand out wide (its ankle 3.1 m
# from its middle), and with its feet brought in as its hips are they stepped round 1.75 m out, knees together; the Developer
# 2026-12-04, flying it: "CAN YOU GIVE ITa wider stance when doing this turning movement, it looks a bit dainty for a big TSF",
# "the knees go very knock kneed")
if M.get("turn_foot_x"):
    GAITS["turn"]["foot_x"] = M["turn_foot_x"]


def make_gait(g):
    if "turn" in g:
        return TurnGait(g)
    return DirGait(g) if "dir" in g else Gait(g)


PARENT = {"pelvis": None, "spine": "pelvis", "head": "spine"}
for _t in (".L", ".R"):
    PARENT.update({"clavicle" + _t: "spine", "upper_arm" + _t: "clavicle" + _t, "forearm" + _t: "upper_arm" + _t, "hand" + _t: "forearm" + _t,
                   "thigh" + _t: "pelvis", "shin" + _t: "thigh" + _t, "foot" + _t: "shin" + _t, "toe" + _t: "foot" + _t})


def key_gait(name):
    gait = make_gait(GAITS[name])
    rig.animation_data_create()
    act = bpy.data.actions.new(name + "_controls")
    act.use_fake_user = True
    rig.animation_data.action = act
    for f in range(gait.N + 1):
        out = gait.pose((f % gait.N) / float(gait.N))
        W = {k: FM @ D @ FM for k, (D, h) in out.items()}
        for pb in rig.pose.bones:
            R = rig.data.bones[pb.name].matrix_local.to_3x3()
            if pb.name in W:
                par = PARENT[pb.name]
                Dp = W[par] if par else Matrix.Identity(3)
                pb.rotation_quaternion = (R.inverted() @ Dp.inverted() @ W[pb.name] @ R).to_quaternion()
            else:
                pb.rotation_quaternion = Quaternion()
            pb.location = Vector()
            if pb.name == "pelvis":
                pb.location = R.inverted() @ (FL(out["pelvis"][1]) - rig.data.bones["pelvis"].head_local)
            pb.keyframe_insert("rotation_quaternion", frame=f + 1)
            pb.keyframe_insert("location", frame=f + 1)
    for fc in fcurves(act):
        for k in fc.keyframe_points:
            k.interpolation = "LINEAR"
    if gait.stretched:
        print("RIG", name, "legs at full stretch on", gait.stretched, "solves")
    return act


def bake(name, src):
    g = GAITS[name]
    rig.animation_data.action = src
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.mode_set(mode="POSE")
    bpy.ops.pose.select_all(action="SELECT")
    bpy.ops.nla.bake(frame_start=1, frame_end=g["n"] + 1, only_selected=False, visual_keying=True, clear_constraints=False,
                     use_current_action=False, bake_types={"POSE"})
    bpy.ops.object.mode_set(mode="OBJECT")
    act = rig.animation_data.action
    act.name = name
    act.use_fake_user = True
    return act


# The game's run (the Developer 2026-11-10: "put that new run in game", "save as non-mincing-longerstride"): the gait as a table
# of the game's own leg angles, one row a frame: each leg's thigh from plumb (+ forward), knee bend, foot pitch (+ toe up) and the
# sole's clearance off the ground; the body's lean (+ forward). MechModel samples it by the distance run (RIG_F4 "run_anim").
GAME_RUN = "run_nonmincing_longerstride"


def export_game_run(name):
    g = GAITS[name]
    gait = make_gait(g)
    rows = []
    for f in range(gait.N):
        ph = f / float(gait.N)
        row = {"lean": round(g["lean"], 2), "legs": []}
        for side in (1, -1):  # (the game's left leg first: this frame's +X)
            H, Kn, A, n, th = gait.leg(ph, side)
            hip_a, knee_a = gait.angles(H, Kn, A)
            R = Rx(th)
            clear = min((A + R @ Vector((0.0, y, -ANK0.z))).z for y in (HEEL_Y, TOE_Y))
            v = A - H
            out_a = math.degrees(math.atan2(v.x * side, -v.z))  # (the leg leant out to its own side, degrees)
            yaw = gait.leg_yaw(ph, side) if hasattr(gait, "leg_yaw") else 0.0  # (the leg's twist at the hip: turning on the spot)
            row["legs"].append([round(hip_a, 2), round(knee_a, 2), round(th, 2), round(max(clear, 0.0), 3), round(out_a, 2), round(yaw, 2)])
        rows.append(row)
    out = os.path.join(os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))), "assets", "tsf", MODEL, "%s_%s.json" % (MODEL, name))
    os.makedirs(os.path.dirname(out), exist_ok=True)
    tab = {"name": name, "speed": g["speed"], "cycle_m": g["speed"] * gait.T, "frames": gait.N, "rows": rows}
    if "turn" in g:
        tab["cycle_deg"] = g["turn"]  # (the turn table plays by the degrees turned)
    json.dump(tab, open(out, "w"), indent=0)
    print("RIG game table", name, gait.N, "frames, cycle %.1f m, IK at full stretch %d times" % (g["speed"] * gait.T, gait.stretched))


for _t in (GAME_RUN, "side_walk", "side_run", "back_walk", "back_run", "turn"):
    export_game_run(_t)
src = {k: key_gait(k) for k in GAITS if "turn" not in GAITS[k]}  # (the turn's twist is the game's: no Blender action for it)
baked = {}
for k in src:
    try:
        baked[k] = bake(k, src[k])
    except Exception as ex:  # (the baking is a convenience: the clips play the controls)
        print("RIG bake failed", k, ex)

if os.environ.get("F4_NORENDER"):  # (the rig, the actions and the game's run table only: no pictures or clips)
    rig.animation_data.action = baked.get("walk", src["walk"])
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, MODEL + "_excalibur_rig.blend"))
    print("RIG done (no renders)")
    raise SystemExit(0)

# ---- the skeleton pictures (orthographic, rest pose)
rig.animation_data.action = None
for pb in rig.pose.bones:
    pb.location, pb.rotation_quaternion = Vector(), Quaternion()
bpy.context.view_layer.update()
sc.render.engine = "BLENDER_WORKBENCH"
sc.display.shading.light = "STUDIO"
sc.display.shading.color_type = "MATERIAL"
sc.display.shading.show_cavity = True
sc.world = bpy.data.worlds.new("w")
sc.world.color = (0.55, 0.56, 0.6)
cd = bpy.data.cameras.new("cam")
cam = bpy.data.objects.new("cam", cd)
sc.collection.objects.link(cam)
sc.camera = cam
cd.type, cd.ortho_scale, cd.sensor_fit = "ORTHO", M["frame"][0], "VERTICAL"
sc.render.resolution_x, sc.render.resolution_y = 1500, 1800
SK = {"bones": {}}
for b in rig.data.bones:
    if b.use_deform:
        SK["bones"][b.name] = {"head": [round(x, 3) for x in b.head_local], "tail": [round(x, 3) for x in b.tail_local], "parent": b.parent.name if b.parent else ""}
for view, loc, rot in (("front", (0, -60, M["frame"][1]), (90, 0, 0)), ("side", (60, 0, M["frame"][1]), (90, 0, 90))):
    cam.location, cam.rotation_euler = loc, [math.radians(a) for a in rot]
    bpy.context.view_layer.update()
    sc.render.filepath = os.path.join(OUT, "skeleton_%s_raw.png" % view)
    bpy.ops.render.render(write_still=True)
    SK[view] = {n: [list(world_to_camera_view(sc, cam, Vector(v["head"])))[:2], list(world_to_camera_view(sc, cam, Vector(v["tail"])))[:2]] for n, v in SK["bones"].items()}
json.dump(SK, open(os.path.join(OUT, "skeleton.json"), "w"), indent=1)

# ---- the clips: the rig carried forward at its speed over a floor of 2 m lines, the camera keeping pace
floor = bpy.data.materials.new("floor_line")
floor.diffuse_color = (0.25, 0.26, 0.28, 1)
for i in range(-60, 61):
    bpy.ops.mesh.primitive_plane_add(size=1, location=(0, i * 2.0 - 60, 0.0))
    o = bpy.context.active_object
    o.scale = (40, 0.12, 1)
    o.data.materials.append(floor)
mover = bpy.data.objects.new("mover", None)
sc.collection.objects.link(mover)
rig.parent = mover
cam.parent = mover
cd.type, cd.lens = "PERSP", 40
sc.render.resolution_x, sc.render.resolution_y = 1280, 720
CYC = {"walk": 2, "run": 3, "walk_armed": 2, "run_armed": 3, "run_nonmincing_longerstride": 3, "side_walk": 3, "side_run": 3, "back_walk": 3, "back_run": 3}
ONLY = os.environ.get("F4_ONLY", "").split(",") if os.environ.get("F4_ONLY") else None
# the guns (the game's Type 87, at its rifle scale), the grip in the fist; held as the forearm comes up level, so at rest the barrel
# runs down the hand and the top of the gun faces forward
RIFLE_SCALE = 0.62
GUNS = []
for s_ in "LR":
    bpy.ops.import_scene.gltf(filepath=os.path.join(os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))), "assets", "tsf", "v3", "v3_type87.glb"))
    for o in bpy.context.selected_objects:
        if o.type != "MESH":
            continue
        o.parent = None
        Jg = JL if s_ == "L" else JR
        bar = (Jg["wr"] - Jg["el"]).normalized()
        top = Vector((0, -1, 0))
        top = (top - bar * top.dot(bar)).normalized()
        rot = Matrix((bar.cross(top), bar, top)).transposed().to_4x4()
        for m_ in o.data.materials:
            if m_:
                m_.diffuse_color = (0.14, 0.15, 0.17, 1.0)
        o.parent = rig
        o.parent_type = "BONE"
        o.parent_bone = "gun." + s_
        bpy.context.view_layer.update()
        o.matrix_world = Matrix.Translation(GRIP[s_] + top * 0.15) @ rot @ Matrix.Scale(RIFLE_SCALE, 4)
        GUNS.append(o)
for name in src:
    if ONLY and name not in ONLY:
        continue
    g = GAITS[name]
    n = g["n"] * CYC[name]
    for o in GUNS:
        o.hide_render = not g.get("gun")
    rig.animation_data.action = src[name]
    for fc in fcurves(src[name]):
        if not fc.modifiers:
            fc.modifiers.new("CYCLES")
    mover.animation_data_clear()
    mover.location = (0, 0, 0)
    mover.keyframe_insert("location", frame=1)
    dxy = g.get("dir", (0.0, 1.0))
    mover.location = (dxy[0] * g["v"] * n / FPS, -dxy[1] * g["v"] * n / FPS, 0)  # (this model's frame: +X its left, -Y ahead)
    mover.keyframe_insert("location", frame=n + 1)
    for fc in fcurves(mover.animation_data.action):
        for k in fc.keyframe_points:
            k.interpolation = "LINEAR"
    sc.frame_start, sc.frame_end = 1, n
    views = (("front", (0, -38, 9)), ("quarter", (24, -26, 11))) if abs(dxy[0]) > 0.5 else (("side", (34, 0, 9)), ("quarter", (24, -26, 11)))
    _k = M["frame"][0] / 21.0  # (a taller machine: the camera back by as much)
    views = tuple((v_, tuple(x * _k for x in l_)) for v_, l_ in views)
    for view, loc in views:
        cam.location = loc
        cam.rotation_euler = (Vector((0, 0, 8.5 * _k)) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
        d = os.path.join(OUT, "frames_%s_%s" % (name, view))
        os.makedirs(d, exist_ok=True)
        sc.render.filepath = os.path.join(d, "")
        bpy.ops.render.render(animation=True)
    print("RIG rendered", name)
mover.animation_data_clear()
for a in src.values():
    for fc in fcurves(a):
        for m in list(fc.modifiers):
            fc.modifiers.remove(m)
rig.parent = None
cam.parent = None
rig.animation_data.action = baked.get("walk", src["walk"])
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, MODEL + "_excalibur_rig.blend"))
print("RIG done; baked:", list(baked))
