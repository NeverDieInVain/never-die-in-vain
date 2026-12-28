"""THE A-10 KITBASH (style "a10k", the Developer 2026-11-14: "try a new A10 variant kitbashed, on the F4 phantom's skeleton from
excalibur parts as per this image"; the plan sheet: the F-4 Phantom's lower body and torso, the F-CK1's head, neck, arms and
hands, the existing A-10's shoulder housings, drums and Avenger gatlings on top; "its height is apparently 17.8 metres to the
F4's 17.1"; "not reduce hip width"; "it will need same leg lengthening"; "use a new skeleton though, don't pollute our existing
F4, just copy").

A copy, not the F-4: this script builds its own rest model from the two fbx and the A-10's own blend, and saves it as a blend for
its own rig script (a10k_rig.py). The F-4's scripts and assets are not touched.

The steps:
  1. the F-4 imported; its head, neck and arms (the shoulder block down to the fingers) removed;
  2. the F-CK1 imported beside it (its materials kept apart, then mapped onto the F-4's so it is one livery); its head and neck
     set on the F-4's neck, its arm chains (upper arm, elbow, forearm, hand, fingers, the shoulder ball) hung from the F-4's
     shoulder, renamed to the F-4's part names so the F-4's rig steps find them;
  3. the A-10's shoulder housings (pads), drums, gatlings and barrels taken from assets/tsf/a10/src/a10_torso.blend, turned to
     face -Y as the F-4 does, scaled by PAD_K, set over the shoulders (the housing rides the clavicle, not the arm);
  4. the F-4's own leg changes as in game (legs 0.15 in along the hip axle, shins +6.7%, thighs +3%), hips kept their width;
  5. everything to 17.8 / 17.1 of the F-4's size, every part's transform baked into its mesh (all origins at 0, as his parts).
Renders front / side / rear / quarter (workbench, an olive preview livery).

Run: blender -b -P tools/blender/a10k_kitbash.py -- <F4-TSF.fbx> <FCK1-TSF.fbx> <out dir>
Out: <out>/a10k_kitbash.blend, <out>/a10k_{front,side,rear,quarter}.png, <out>/a10k_sheet.png
"""
import math
import os
import sys

import bpy
from mathutils import Matrix, Vector

A = sys.argv[sys.argv.index("--") + 1:]
F4, CK1, OUT = A[0], A[1], os.path.abspath(A[2])
os.makedirs(OUT, exist_ok=True)
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
A10_BLEND = os.path.join(ROOT, "assets", "tsf", "a10", "src", "a10_torso.blend")

SIZE = 17.8 / 17.1  # (the Developer: the A-10 17.8 m to the F-4's 17.1)
PAD_K = float(os.environ.get("A10K_PAD_K", "0.792"))  # (x1.2 of 0.66: the Developer 2026-11-15, "20%")  # (the A-10's housings off its 25 m build down to this frame)
PAD_TOP = float(os.environ.get("A10K_PAD_TOP", "17.69"))  # (the housing's top, as imported: a little over the head)
PAD_IN = float(os.environ.get("A10K_PAD_IN", "2.0"))  # (the housing's inner side, off the middle: clear of the chest)
BALL_R = float(os.environ.get("A10K_BALL_R", "0.45"))  # (the gun's ball pintle, at PAD_K 0.66)
BALL_OUT = float(os.environ.get("A10K_BALL_OUT", "0.5"))  # (out from the trunnion into the yoke's far arm: the knuckle at the pauldron's far end)
GUN_UP = float(os.environ.get("A10K_GUN_UP", "0.35"))  # (the gun and its ball up and back in the pauldron, at PAD_K 0.66)
GUN_BACK = float(os.environ.get("A10K_GUN_BACK", "0.45"))
THIGH_BEEF = float(os.environ.get("A10K_THIGH_BEEF", "1.2"))  # (the legs thicker about their own line, the length kept)
SHIN_BEEF = float(os.environ.get("A10K_SHIN_BEEF", "1.32"))
GUARD_THIGH, GUARD_SHIN = 1.08, 1.18  # (the knee guards keep the thickening they had before the 2026-11-15 beef-up)
LEG_SCALE = float(os.environ.get("A10K_LEG_SCALE", "1.0915"))  # (the legs whole, about the ground: the hips 1 m higher)
POD_K = float(os.environ.get("A10K_POD_K", "0.85"))  # (the original A-10's jump pod, off its 25 m build)
ENG_ALONG = float(os.environ.get("A10K_ENG_ALONG", "0.42"))  # (the engine's middle, as a share down the fuselage)
ENG_SIT = float(os.environ.get("A10K_ENG_SIT", "0.7"))  # (how far up it sits: 1 = clear on top, less = sunk into the fuselage)
ENG_OUT = float(os.environ.get("A10K_ENG_OUT", "0.3"))  # (and outboard, in its radii)
TAIL_IN = 0.9  # (m up from the fuselage's tail end the stabiliser sits)
STAB_LEN, STAB_CHORD, STAB_TIP = 1.7, 1.6, 0.8  # (the stabiliser: out from the fuselage, its root chord, the tip's share of it)
STAB_T_ROOT, STAB_T_TIP = 0.09, 0.07  # (airfoil thickness, as a share of the chord: about 0.15 m at the root)
TAIL_T_ROOT, TAIL_T_TIP = 0.08, 0.07
TAIL_H, TAIL_CH, TAIL_T, TAIL_TAPER = 3.4, 2.1, 0.26, 0.45  # (the tail fin: height (above and below the stabiliser), its chord at the foot, thickness, the share its top is cut back)
HEAD_DROP = float(os.environ.get("A10K_HEAD_DROP", "0.75"))  # (the F-CK1's long neck down into the chest: the head sunk between the housings)
ARM_K = float(os.environ.get("A10K_ARM_K", "1.12"))  # (the F-CK1's slim arms a little heavier, about the shoulder, for this bulk)
# GPT's superficial pointers (the Developer 2026-11-14: "proceed with other GPT suggestions, but show me a before and after for each
# one, I'll yes or no"): each behind its own switch, A10K_OPT=chest,arms,barrels,chute,head,pods,rear; the ones said yes to go on by default
OPT = set(x for x in os.environ.get("A10K_OPT", "chest,barrels,thighplate,pods_a10,tailplate").split(",") if x)  # (said yes to 2026-11-14: 1 chest "possibly", 3 barrels; no to the rest)
if "arms" in OPT:  # (3: heavier arms; longer too, the hands back down beside the longer legs)
    ARM_K = 1.25
if "head" in OPT:  # (7: the head up a little and a little bigger)
    HEAD_DROP -= 0.2
LEG_IN = 0.15
SHIN_K, THIGH_K = 1.0 + 0.20 / 3.0, 1.0 + 0.09 / 3.0  # (the F-4's in-game leg change, f4_excalibur_rig.py)
ANKLE_Z, KNEE_Z, HIP_Z0 = 1.41, 6.35, 10.07

bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene


def bake(o):
    """the part's world transform into its mesh, the object left at identity (his parts' way: every origin at 0)"""
    if o.data.users > 1:
        o.data = o.data.copy()
    o.data.transform(o.matrix_world)
    o.data.update()


def bake_all(objs):
    w = {o.name: o.matrix_world.copy() for o in objs}
    par = {o.name: o.parent for o in objs}
    for o in objs:
        o.data.transform(w[o.name]) if o.data.users == 1 else None
    for o in objs:
        o.parent = None
        o.matrix_world = Matrix.Identity(4)
    for o in objs:
        if par[o.name] is not None:
            o.parent = par[o.name]
            o.matrix_parent_inverse = Matrix.Identity(4)
            o.matrix_basis = Matrix.Identity(4)


def sub(o):
    out = [o]
    for ch in o.children:
        out += sub(ch)
    return out


def bb(objs):
    vs = [o.matrix_world @ v.co for o in objs for v in o.data.vertices]
    return Vector([min(v[i] for v in vs) for i in range(3)]), Vector([max(v[i] for v in vs) for i in range(3)])


def unshare(objs):
    for o in objs:
        if o.data.users > 1:
            o.data = o.data.copy()


# --- 1. THE F-4 ---------------------------------------------------------------------------------------------------------
bpy.ops.import_scene.fbx(filepath=F4)
f4 = [o for o in bpy.data.objects if o.type == "MESH"]
unshare(f4)
bake_all(f4)
for o in [o for o in bpy.data.objects if o.type != "MESH"]:
    bpy.data.objects.remove(o)
OB = bpy.data.objects
F4_NECK_LO, F4_NECK_HI = bb([OB["立方体.027"]])
F4_UARM = {1: bb([OB["立方体.007"]]), -1: bb([OB["立方体.007"]])}
_lo, _hi = F4_UARM[1]
F4_SH = Vector(((_lo.x + _hi.x) / 2, (_lo.y + _hi.y) / 2, _hi.z - 0.35))  # (the F-4's shoulder joint, its rig's way)
# the head, neck and both arms off (each block's whole chain: the upper arm, elbow, forearm, knife housing, hand, fingers)
gone = set()
for n in ("立方体.014", "立方体.027", "Cube.022", "Cube.006"):
    gone |= {x.name for x in sub(OB[n])}
for n in gone:
    bpy.data.objects.remove(OB[n])
print("A10K: F-4 parts off:", len(gone))


# the thighs' three wrap-round panels off (the Developer 2026-11-14: "remove the three wrap round panels, then create a new panel
# with the five hole arrangement"): loose pieces of his thigh mesh (84 and 2 x 48 faces); and the two loop rings on top (2 x 176)
import bmesh as _bm


def drop_islands(o, counts):
    bm = _bm.new()
    bm.from_mesh(o.data)
    bm.faces.ensure_lookup_table()
    seen, kill = set(), []
    for f in bm.faces:
        if f.index in seen:
            continue
        st, comp = [f], []
        seen.add(f.index)
        while st:
            g = st.pop()
            comp.append(g)
            for e in g.edges:
                for h in e.link_faces:
                    if h.index not in seen:
                        seen.add(h.index)
                        st.append(h)
        if len(comp) in counts:
            kill += comp
    _bm.ops.delete(bm, geom=list({v for f in kill for v in f.verts}), context="VERTS")
    bm.to_mesh(o.data)
    bm.free()
    o.data.update()
    return len(kill)


def drop_material(o, mat):
    """faces of one material off (the thigh's little cyan window marks: they poked through the new plate)"""
    names = [m.name if m else "" for m in o.data.materials]
    if mat not in names:
        return 0
    mi = names.index(mat)
    bm = _bm.new()
    bm.from_mesh(o.data)
    kill = [f for f in bm.faces if f.material_index == mi]
    _bm.ops.delete(bm, geom=kill, context="FACES")
    bm.to_mesh(o.data)
    bm.free()
    o.data.update()
    return len(kill)


for _n in ("Cube.019", "Cube.003"):  # (his left thigh, and its mirrored twin)
    print("A10K: thigh panels off", _n, drop_islands(OB[_n], {84, 48, 176}), "faces")  # (and the two loop rings up top: 176 each, the Developer 2026-11-15)
for _n in ("Cube.019", "Cube.003"):  # (after the panels: one of them carries some of it, and its face count picks it out; the plate's
    # smoothed sampling rides over the little holes this leaves)
    print("A10K: thigh window marks off", _n, drop_material(OB[_n], "高光青"), "faces")

# --- 2. THE F-CK1 -------------------------------------------------------------------------------------------------------
for o in list(bpy.data.objects):
    o.name = "F4~" + o.name
for m in list(bpy.data.materials):
    m.name = "F4~" + m.name
bpy.ops.import_scene.fbx(filepath=CK1)
ck = [o for o in bpy.data.objects if not o.name.startswith("F4~") and o.type == "MESH"]
for o in [o for o in bpy.data.objects if not o.name.startswith("F4~") and o.type != "MESH"]:
    bpy.data.objects.remove(o)
for o in ck:
    o.name = "CK~" + o.name
for m in list(bpy.data.materials):
    if not m.name.startswith("F4~"):
        m.name = "CK~" + m.name
for o in list(bpy.data.objects):
    if o.name.startswith("F4~"):
        o.name = o.name[3:]
for m in list(bpy.data.materials):
    if m.name.startswith("F4~"):
        m.name = m.name[3:]
unshare(ck)
bake_all(ck)
OB = bpy.data.objects
CKMAT = {"基础色": "基础色", "基础色-2": "基础色.002", "关节黑": "关节黑", "高光黄": "高光青", "高光红": "高光青", "高光橙": "高光青", "手掌": "基础色.002"}


def remat(o, table):
    for sl in o.material_slots:
        if sl.material:
            base = sl.material.name.split("~", 1)[-1]
            base = base.rsplit(".", 1)[0] if base.rsplit(".", 1)[-1].isdigit() else base
            if base in table:
                sl.material = bpy.data.materials[table[base]]


for o in ck:
    remat(o, CKMAT)

keep = set()
# the head and neck on the F-4's neck: the F-CK1's neck's foot on the F-4's
c_neck, c_head = OB["CK~立方体.076"], OB["CK~立方体.077"]
nlo, nhi = bb([c_neck])
d = Vector(((F4_NECK_LO.x + F4_NECK_HI.x) / 2 - (nlo.x + nhi.x) / 2, (F4_NECK_LO.y + F4_NECK_HI.y) / 2 - (nlo.y + nhi.y) / 2, F4_NECK_LO.z - nlo.z - HEAD_DROP))
for o in (c_neck, c_head):
    o.parent = None
    o.data.transform(Matrix.Translation(d))
c_head.parent = c_neck
c_neck.parent = OB["Cube.008"]  # (the F-4's chest, as its own neck was)
if "head" in OPT:
    hlo, hhi = bb([c_head])
    hb = Vector(((hlo.x + hhi.x) / 2, (hlo.y + hhi.y) / 2, hlo.z))
    c_head.data.transform(Matrix.Translation(hb) @ Matrix.Scale(1.07, 4) @ Matrix.Translation(-hb))
c_neck.name, c_head.name = "立方体.027", "立方体.014"
keep |= {"立方体.027", "立方体.014"}
print("A10K: F-CK1 head on the F-4's neck, moved", tuple(round(x, 2) for x in d))

# the arms: the upper arm chain hung from the F-4's shoulder; the shoulder ball and the elbow plates with it
ARM = {1: dict(uarm="CK~立方体.191", elbow="CK~立方体.190", fore="CK~立方体.189", palm="CK~立方体.188", ball="CK~立方体.079", plates=("CK~立方体.080", "CK~立方体.081")),
       -1: dict(uarm="CK~立方体.122", elbow="CK~立方体.121", fore="CK~立方体.120", palm="CK~立方体.119", ball="CK~立方体.078", plates=("CK~立方体.123", "CK~立方体.124"))}
F4NAMES = dict(uarm="立方体.007", elbow="立方体.021", fore="立方体.029", palm="立方体.030")
for s, P in ARM.items():
    lo, hi = bb([OB[P["uarm"]]])
    ck_sh = Vector(((lo.x + hi.x) / 2, (lo.y + hi.y) / 2, hi.z - 0.35))
    want = Vector((s * abs(F4_SH.x), F4_SH.y, F4_SH.z))
    dv = want - ck_sh
    chain = sub(OB[P["uarm"]]) + [OB[P["ball"]]] + [OB[n] for n in P["plates"]]
    for o in chain:
        o.data.transform(Matrix.Translation(want) @ Matrix.Scale(ARM_K, 4) @ Matrix.Translation(-ck_sh))
    for n in P["plates"]:
        OB[n].parent = OB[P["elbow"]]
    OB[P["ball"]].parent = OB[P["uarm"]]
    keep |= {o.name for o in chain}
    print("A10K: F-CK1 arm %+d moved" % s, tuple(round(x, 2) for x in dv))
# the +X side under the F-4's names (its rig finds the other side by mirroring)
for k, n in F4NAMES.items():
    OB[ARM[1][k]].name = n
    keep.add(n)
for o in [o for o in bpy.data.objects if o.name.startswith("CK~") and o.name not in keep]:
    bpy.data.objects.remove(o)
for o in [o for o in bpy.data.objects if o.name.startswith("CK~")]:
    o.name = "ck_" + o.name[3:]

# --- 3. THE A-10's SHOULDERS --------------------------------------------------------------------------------------------
with bpy.data.libraries.load(A10_BLEND) as (src, dst):
    dst.objects = [n for n in src.objects if n.split("_")[0] in ("padl", "padr", "gunl", "gunr", "barl", "barr", "druml", "drumr")]
for o in dst.objects:
    sc.collection.objects.link(o)
A10MAT = {"lt": "基础色", "fr": "关节黑", "groove": "金属色", "slot": "喷口", "red": "高光青", "hazard": "高光青", "intake": "喷口", "dk": "基础色.002"}
TURN = Matrix.Rotation(math.pi, 4, "Z")  # (the A-10's blend faces +Y; the F-4 faces -Y)
groups = {}
bpy.context.view_layer.update()
# (each part's own place from its matrix_basis: none has a parent, and a freshly appended object's matrix_world is not up to date
# until an update, which put every gun and drum in the housing's middle in round 1)
PLACE = {o.name: o.matrix_basis.copy() for o in dst.objects}
# THE BORES (the Developer 2026-11-16: "can we see the hole of the barrel, it shows as solid"): the old build's muzzle disc is solid,
# its six bores only thin dark hexes painted on its face (a10_torso.py gbr*). Real holes instead: each of the six barrels bored
# BORE_D deep from the muzzle (through the disc into the barrel), the bore's walls in the dark nozzle material; the painted hexes go.
BORE_R, BORE_D = float(os.environ.get("A10K_BORE_R", "0.09")), float(os.environ.get("A10K_BORE_D", "1.1"))
BORE_AX = 0.472  # (the barrels' axes off the gun's: a10_torso.py 0.4, its gun built 1.18 up)
for o in [o for o in dst.objects if o.name.split("_")[0] in ("barl", "barr") and o.name.endswith("_slot")]:
    dst.objects.remove(o)
    bpy.data.objects.remove(o)
for o in [o for o in dst.objects if o.name.split("_")[0] in ("barl", "barr") and o.name.endswith("_fr")]:
    unshare([o])
    vs = [v.co for v in o.data.vertices]
    cx, cz = (min(v.x for v in vs) + max(v.x for v in vs)) / 2, (min(v.z for v in vs) + max(v.z for v in vs)) / 2
    ymax = max(v.y for v in vs)  # (the muzzle face: the barrels run along +y in the part's own frame)
    bm = _bm.new()
    bm.from_mesh(o.data)
    _bm.ops.remove_doubles(bm, verts=bm.verts[:], dist=1e-4)  # (the old build's triangle soup welded: the boolean wants it closed)
    bm.to_mesh(o.data)
    bm.free()
    cut = bpy.data.meshes.new("bores")
    bm = _bm.new()
    for b in range(6):
        t = 2.0 * math.pi * (b + 0.5) / 6
        r = _bm.ops.create_cone(bm, cap_ends=True, segments=12, radius1=BORE_R, radius2=BORE_R, depth=BORE_D + 0.2)
        _bm.ops.transform(bm, verts=r["verts"], matrix=Matrix.Translation((cx + BORE_AX * math.cos(t), ymax - BORE_D / 2 + 0.1, cz + BORE_AX * math.sin(t))) @ Matrix.Rotation(math.pi / 2, 4, "X"))
    bm.to_mesh(cut)
    bm.free()
    co = bpy.data.objects.new("bores", cut)
    sc.collection.objects.link(co)
    nf0 = len(o.data.polygons)
    md = o.modifiers.new("bore", "BOOLEAN")
    md.operation, md.solver, md.object = "DIFFERENCE", "EXACT", co
    md.use_self = True  # (the barrels run into the muzzle disc: overlapping solids)
    bpy.context.view_layer.update()
    me = bpy.data.meshes.new_from_object(o.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    o.modifiers.clear()
    old = o.data
    o.data = me
    bpy.data.meshes.remove(old)
    bpy.data.objects.remove(co)
    bpy.data.meshes.remove(cut)
    # the bore walls and floors (inside a bore's radius, behind the muzzle face) in the dark nozzle material
    if "slot" not in [s.material.name.split(".")[0] for s in o.material_slots if s.material]:
        o.data.materials.append(bpy.data.materials.get("slot") or bpy.data.materials.new("slot"))
    si = [s.material.name.split(".")[0] if s.material else "" for s in o.material_slots].index("slot")
    nb = 0
    for p in o.data.polygons:
        c = p.center
        if c.y < ymax - 1e-3 and c.y > ymax - BORE_D - 0.01 and min(math.hypot(c.x - cx - BORE_AX * math.cos(2.0 * math.pi * (b + 0.5) / 6), c.z - cz - BORE_AX * math.sin(2.0 * math.pi * (b + 0.5) / 6)) for b in range(6)) < BORE_R + 0.01:
            p.material_index = si
            nb += 1
    for e in o.data.edges:  # (hard edges: the welded soup would shade smooth otherwise)
        e.use_edge_sharp = True
    print("A10K: %s bored: %d -> %d faces, %d in the bores" % (o.name, nf0, len(o.data.polygons), nb))
for o in dst.objects:
    unshare([o])
    part = o.name.split("_")[0]
    m = PLACE[o.name]
    if part.startswith("bar"):  # (written about the gun's pivot: on the gun)
        m = PLACE[next(g.name for g in dst.objects if g.name.startswith("gun" + part[3]))]
    o.data.transform(m)
    o.matrix_basis = Matrix.Identity(4)
    tab = dict(A10MAT, lt="基础色.002") if part.startswith("drum") else A10MAT
    for sl in o.material_slots:
        if sl.material and sl.material.name.split(".")[0] in tab:
            sl.material = bpy.data.materials[tab[sl.material.name.split(".")[0]]]
    groups.setdefault(part, []).append(o)
joined = {}
for part, its in groups.items():
    bpy.ops.object.select_all(action="DESELECT")
    for o in its:
        o.select_set(True)
    bpy.context.view_layer.objects.active = its[0]
    if len(its) > 1:
        bpy.ops.object.join()
    o = bpy.context.view_layer.objects.active
    o.name = "a10_" + part
    joined[part] = o
# each side: turned, scaled about the housing's pivot, the housing's top at PAD_TOP and its inner side at PAD_IN
for k, side in (("r", -1), ("l", 1)):  # (the A-10's right (+x in its blend) comes round to -X: the F-4's right)
    pad = joined["pad" + k]
    its = [joined[p + k] for p in ("pad", "gun", "bar", "drum")]
    piv_gun = PLACE[next(n for n in PLACE if n.startswith("gun" + k))].translation.copy()  # (the gun's trunnion)
    for o in its:
        o.data.transform(TURN)
    piv_gun = TURN @ piv_gun
    lo, hi = bb([pad])
    piv = Vector(((lo.x + hi.x) / 2, (lo.y + hi.y) / 2, hi.z))
    for o in its:
        o.data.transform(Matrix.Translation(piv) @ Matrix.Scale(PAD_K, 4) @ Matrix.Translation(-piv))
    piv_gun = piv + (piv_gun - piv) * PAD_K
    lo, hi = bb([pad])
    inner = lo.x if side > 0 else hi.x
    dv = Vector((side * PAD_IN - inner, F4_SH.y - (lo.y + hi.y) / 2, PAD_TOP - hi.z))
    for o in its:
        o.data.transform(Matrix.Translation(dv))
    piv_gun += dv
    # the gun more central in its pauldron (the Developer 2026-11-14: "center the minigun in the pauldron a bit"): up and back
    gs = Vector((0.0, GUN_BACK, GUN_UP)) * PAD_K / 0.66
    for o in (joined["gun" + k], joined["bar" + k]):
        o.data.transform(Matrix.Translation(gs))
    piv_gun += gs
    # THE BALL PINTLE (the Developer 2026-11-14, on the anime still: "ball pintle mounts for the gun? For movement"): a ball in the
    # yoke at the gun's trunnion, the gun on it (its rig bone turns there)
    glo, ghi = bb([joined["gun" + k]])
    bpy.ops.mesh.primitive_uv_sphere_add(segments=16, ring_count=10, radius=BALL_R * PAD_K / 0.66, location=piv_gun + Vector((side * BALL_OUT * PAD_K / 0.66, 0, 0)))
    ball = bpy.context.active_object
    ball.data.transform(ball.matrix_basis)
    ball.matrix_basis = Matrix.Identity(4)
    ball.data.materials.append(bpy.data.materials["关节黑"])
    ball.name = "a10_ball" + k
    joined["ball" + k] = ball
    ball.parent = pad
    joined["drum" + k].parent = pad
    joined["gun" + k].parent = ball
    # (a marker at the trunnion, the barrels' axis: the game's gun node turns about it (a10k_game_export.py reads it, then drops it))
    me_t = bpy.data.meshes.new("a10k_trunnion" + k)
    me_t.from_pydata([piv_gun, piv_gun + Vector((0.01, 0, 0)), piv_gun + Vector((0, 0.01, 0))], [], [(0, 1, 2)])
    mk = bpy.data.objects.new("a10k_trunnion" + k, me_t)
    sc.collection.objects.link(mk)
    mk.parent = joined["gun" + k]
    joined["bar" + k].parent = joined["gun" + k]
    pad.parent = OB["立方体.004" if side > 0 else "立方体.068"]  # (the F-4's clavicle pieces: the housing rides the shoulder, not the arm)
    print("A10K: A-10 %s housing" % k, tuple(round(x, 2) for x in bb([pad])[0]), tuple(round(x, 2) for x in bb([pad])[1]))
bpy.context.view_layer.update()
# (the Developer 2026-11-15: "remove the minigun and ammo bit, so it's just the pauldron of the original mech, then scale that up
# by 5% 10% etc"): A10K_OPT nogun takes the gatlings, their barrels and ball pintles and the drums off, the housing alone left
if "nogun" in OPT:
    for k in ("l", "r"):
        for p_ in ("bar", "gun", "ball", "drum"):
            o = joined.get(p_ + k)
            if o is not None and o.name in bpy.data.objects:
                bpy.data.objects.remove(o)
    print("A10K: guns and drums off; housing x%.3f" % (PAD_K / 0.66))

# --- GPT's POINTERS (each behind A10K_OPT) ------------------------------------------------------------------------------
import bmesh


def hull(name, pts, mat, parent):
    """a convex hull of pts (world), one material, on parent"""
    me = bpy.data.meshes.new(name)
    bm = bmesh.new()
    for p in pts:
        bm.verts.new(p)
    bmesh.ops.convex_hull(bm, input=bm.verts)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new(name, me)
    sc.collection.objects.link(o)
    me.materials.append(bpy.data.materials[mat])
    o.parent = parent
    return o


def slab(x0, x1, y0, y1, z0, z1, ch=0.15):
    """a box with its edges chamfered by ch: its 24 corner points"""
    pts = []
    for x in (x0, x1):
        for y in (y0, y1):
            for z in (z0, z1):
                dx, dy, dz = (ch if x == x0 else -ch), (ch if y == y0 else -ch), (ch if z == z0 else -ch)
                pts += [Vector((x + dx, y, z)), Vector((x, y + dy, z)), Vector((x, y, z + dz))]
    return pts


chest = OB["Cube.008"]
if "chest" in OPT:  # (2: the chest broader, about 10%, and a plate each side bridging up toward the housings)
    clo, chi = bb([chest])
    chest.data.transform(Matrix.Scale(1.12, 4, Vector((1, 0, 0))))
    for sx in (1, -1):
        x0, x1 = sorted((sx * 2.0, sx * 3.0))
        hull("a10k_bridge" + ("L" if sx > 0 else "R"), slab(x0, x1, clo.y + 0.9, clo.y + 2.6, chi.z - 1.5, chi.z - 0.3, 0.2), "基础色", chest)
for k, side in (("l", 1), ("r", -1)):
    pad, gun, bar, drum = (joined[p + k] for p in ("pad", "gun", "bar", "drum"))
    plo, phi = bb([pad])
    if "barrels" in OPT and "nogun" not in OPT:  # (5: the barrels 18% longer, from their back)
        blo, bhi = bb([bar])
        bar.data.transform(Matrix.Translation((0, bhi.y, 0)) @ Matrix.Scale(1.18, 4, Vector((0, 1, 0))) @ Matrix.Translation((0, -bhi.y, 0)))
    if "chute" in OPT:  # (6: an armoured feed chute from the drum's front down to the gun's breech, on the housing)
        dlo, dhi = bb([drum])
        glo, ghi = bb([gun])
        # (out in front of the housing's face, where it shows: from under the drum's front end, across, down onto the breech)
        a = Vector(((dlo.x + dhi.x) / 2 + side * 0.3, plo.y + 0.2, dlo.z + 0.2))
        b = Vector(((glo.x + ghi.x) / 2 - side * 0.2, plo.y - 0.1, ghi.z - 0.1))
        m = Vector(((a.x + b.x) / 2, plo.y - 0.35, (a.z + b.z) / 2 + 0.25))
        prev = a
        for i, q in enumerate((m, b)):
            w = 0.36
            pts = [prev + Vector((dx, dy, dz)) for dx in (-w, w) for dy in (-w, w) for dz in (-w * 0.6, w * 0.6)]
            pts += [q + Vector((dx, dy, dz)) for dx in (-w, w) for dy in (-w, w) for dz in (-w * 0.6, w * 0.6)]
            hull("a10k_chute%s%d" % (k, i), pts, "金属色", pad)
            prev = q
    if "pods" in OPT:  # (4: the housing less of a crate: a chamfered plate over its front-top-outer corner)
        xo = phi.x if side > 0 else plo.x
        xi = xo - side * 1.6
        x0, x1 = sorted((xi, xo + side * 0.12))
        hull("a10k_podplate" + k, [Vector((x0, plo.y - 0.12, phi.z - 1.3)), Vector((x1, plo.y - 0.12, phi.z - 1.3)),
                                   Vector((x0, plo.y + 1.4, phi.z + 0.12)), Vector((x1, plo.y + 1.4, phi.z + 0.12)),
                                   Vector((x0, plo.y + 0.25, phi.z - 1.3)), Vector((x1, plo.y + 0.25, phi.z - 1.3)),
                                   Vector((x0, plo.y + 1.4, phi.z - 0.25)), Vector((x1, plo.y + 1.4, phi.z - 0.25))], "基础色", pad)
    if "rear" in OPT:  # (9: the plain backs broken up: two access panels and a vent on each housing's rear face)
        yb = phi.y
        cx = (plo.x + phi.x) / 2 - side * 0.6
        for zc, h in ((phi.z - 1.2, 0.9), (plo.z + 1.3, 0.9)):
            hull("a10k_rearpanel%s%.0f" % (k, zc * 10), slab(cx - 0.9, cx + 0.9, yb - 0.05, yb + 0.12, zc - h / 2, zc + h / 2, 0.06), "基础色.002", pad)
        for j in range(4):
            zv = (plo.z + phi.z) / 2 - 0.45 + j * 0.3
            hull("a10k_vent%s%d" % (k, j), slab(*sorted((cx + side * 1.2, cx + side * 2.0)), yb - 0.05, yb + 0.1, zv - 0.08, zv + 0.08, 0.02), "关节黑", pad)
bpy.context.view_layer.update()

# --- 4. THE F-4's LEG CHANGES -------------------------------------------------------------------------------------------
MESH = [o for o in bpy.data.objects if o.type == "MESH"]


def twin(name):
    o0 = OB[name]
    lo, hi = bb([o0])
    c = (lo + hi) / 2
    want = Vector((-c.x, c.y, c.z))
    n0 = len(o0.data.polygons)
    best = min((o for o in MESH if len(o.data.polygons) == n0 and o.name != name), key=lambda o: ((sum(bb([o]), Vector()) / 2) - want).length)
    return best.name


# THE JUMP UNITS (the Developer 2026-11-15: "jump units ... use the excalibur as a base but it's got a much chunkier fatter rockety
# bit on the side, close to our original A10's proportion"; "like off the a10 warthog plane basically"): his unit's swept fin and
# arm kept; the little engine and nozzle on its side (立方体.069, 柱体) swapped for a fat Warthog nacelle, our original A-10's pod
# (assets/tsf/a10/a10_jump.glb: the intake lip and spinner, banded collar, tapering to its nozzle) at POD_K, its exhaust down his
# nozzle's line, sat out on the fin's side.
if "pods_a10" in OPT:
    _before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.join(ROOT, "assets", "tsf", "a10", "a10_jump.glb"))
    _new = [o for o in bpy.data.objects if o not in _before]
    bpy.context.view_layer.update()
    _pp = [o for o in _new if o.type == "MESH" and o.name.startswith("unitl")]
    for o in _pp:
        unshare([o])
        o.data.transform(o.matrix_world)
    for o in _pp:
        o.parent = None
        o.matrix_world = Matrix.Identity(4)
    for o in _pp:  # (the glb carries no materials (the game bakes its look): each part's colour from its name, unitl_<colour>)
        o.data.materials.clear()
        o.data.materials.append(bpy.data.materials[A10MAT.get(o.name.split("_")[1].split(".")[0], "基础色")])
    bpy.ops.object.select_all(action="DESELECT")
    for o in _pp:
        o.select_set(True)
    bpy.context.view_layer.objects.active = _pp[0]
    bpy.ops.object.join()
    pod = bpy.context.view_layer.objects.active
    for o in [o for o in bpy.data.objects if o not in _before and o is not pod]:
        bpy.data.objects.remove(o)
    plo, phi = bb([pod])
    pod.data.transform(Matrix.Translation(-(plo + phi) / 2))  # (about its middle; its axis along Y, the exhaust at -Y)
    POD_R = (phi.x - plo.x) / 2

    def pts(o):
        return [v.co.copy() for v in o.data.vertices]

    for eng, noz, fin in (("立方体.069", "柱体", "立方体.013"), (twin("立方体.069"), twin("柱体"), twin("立方体.013"))):
        pe, pn_, pf = pts(OB[eng]), pts(OB[noz]), pts(OB[fin])
        ce_ = sum(pe, Vector()) / len(pe)
        cn_ = sum(pn_, Vector()) / len(pn_)
        cf_ = sum(pf, Vector()) / len(pf)
        ax_ = (cn_ - ce_).normalized()  # (his nozzle's line: the exhaust)
        c_ = (ce_ + cn_) / 2
        side_ = c_ - cf_
        side_ = (side_ - ax_ * side_.dot(ax_)).normalized()
        k_ = POD_K
        rot = Vector((0, -1, 0)).rotation_difference(ax_).to_matrix().to_4x4()
        o = pod.copy()
        o.data = pod.data.copy()
        sc.collection.objects.link(o)
        o.data.transform(Matrix.Translation(c_ + side_ * (POD_R * k_ * 0.55)) @ rot @ Matrix.Scale(k_, 4))
        o.name = "a10k_pod" + ("L" if c_.x > 0 else "R")
        o.parent = OB[fin]
        for x in sub(OB[eng]):  # (the nozzle hangs under the engine: both go)
            bpy.data.objects.remove(x)
        if noz in OB:
            bpy.data.objects.remove(OB[noz])
        print("A10K: Warthog pod on", fin, "axis", tuple(round(a, 2) for a in ax_))
    bpy.data.objects.remove(pod)
    MESH = [o for o in bpy.data.objects if o.type == "MESH"]
legs = set()
for thigh, mount, sx in (("Cube.019", "立方体.019", 1.0), (twin("Cube.019"), twin("立方体.019"), -1.0)):
    t, m = OB[thigh], OB[mount]
    ms = [x for x in sub(m)]
    held = {x.name: [v.co.copy() for v in x.data.vertices] for x in ms}
    for x in sub(t):
        x.data.transform(Matrix.Translation((-sx * LEG_IN, 0, 0)))
    for x in ms:  # (the jump units stay where they were)
        for v, co in zip(x.data.vertices, held[x.name]):
            v.co = co
    legs |= {x.name for x in sub(t)} - {x.name for x in ms}
LEG_ADD = (KNEE_Z - ANKLE_Z) * (SHIN_K - 1) + (HIP_Z0 - KNEE_Z) * (THIGH_K - 1)


def leg_z(z):
    if z <= ANKLE_Z:
        return z
    if z <= KNEE_Z:
        return ANKLE_Z + (z - ANKLE_Z) * SHIN_K
    k = ANKLE_Z + (KNEE_Z - ANKLE_Z) * SHIN_K
    if z <= HIP_Z0:
        return k + (z - KNEE_Z) * THIGH_K
    return z + LEG_ADD


for o in MESH:
    for v in o.data.vertices:
        v.co.z = leg_z(v.co.z) if o.name in legs else v.co.z + LEG_ADD
    o.data.update()
bpy.context.view_layer.update()

# the legs beefed up (the Developer 2026-11-14: "beef them up maybe by scaling size"; GPT: the shins thin under the big thighs,
# the feet small): each leg part spread out from the leg's own line (hip, knee, ankle), its length kept: the thighs by THIGH_BEEF,
# the shins and feet by SHIN_BEEF, blended over the knee
def ctr(n):
    lo, hi = bb([OB[n]])
    return (lo + hi) / 2


HIP_Z1 = leg_z(HIP_Z0 - 1e-4)
for thigh, knee, ankle in (("Cube.019", "立方体.003", "Cube.017"), (twin("Cube.019"), twin("立方体.003"), twin("Cube.017"))):
    K, An = ctr(knee), ctr(ankle)
    tl, th = bb([OB[thigh]])
    H = Vector(((tl.x + th.x) / 2, (tl.y + th.y) / 2, HIP_Z1))
    def beefed(q, thigh_k, shin_k):
        z = q.z
        if z >= K.z:
            t = min((z - K.z) / (H.z - K.z), 1.0)
            ax = K.lerp(H, t)
        elif z >= An.z:
            ax = An.lerp(K, (z - An.z) / (K.z - An.z))
        else:
            ax = An
        u = max(min((z - (K.z - 0.8)) / 1.6, 1.0), 0.0)
        f = (shin_k + (thigh_k - shin_k) * u) * LEG_SCALE
        return Vector((ax.x + (q.x - ax.x) * f, ax.y + (q.y - ax.y) * f, q.z))

    guards = {"Cube.018", twin("Cube.018")}
    for o in sub(OB[thigh]):
        if o.name not in legs:
            continue
        if o.name in guards:  # (the knee guard kept as it was (the Developer 2026-11-15: "keep the kneeguard same"): its shape at
            # the old thickening, carried out to sit where the thicker shin now puts its middle)
            c0 = sum((v.co for v in o.data.vertices), Vector()) / len(o.data.vertices)
            d_ = beefed(c0, THIGH_BEEF, SHIN_BEEF) - beefed(c0, GUARD_THIGH, GUARD_SHIN)
            for v in o.data.vertices:
                v.co = beefed(v.co, GUARD_THIGH, GUARD_SHIN) + d_
        else:
            for v in o.data.vertices:
                v.co = beefed(v.co, THIGH_BEEF, SHIN_BEEF)
        o.data.update()
# LOWER BODY PARTS SCALED (the Developer 2026-11-15: "can we try scaling up various lower body parts"): A10K_LB=part:k,...
#   foot: each foot (the ankle's whole subtree: ankle ball, sole, toes, heel) about its ankle's foot on the ground, all ways;
#   kneeguard: the big plate on each knee's front (Cube.018) about its own middle;
#   hip: the pelvis block (Cube.001) about its middle;  (thighs and shins: A10K_THIGH_BEEF / A10K_SHIN_BEEF above)
LB = {kv.split(":")[0]: float(kv.split(":")[1]) for kv in os.environ.get("A10K_LB", "foot:1.125,hip:1.2").split(",") if ":" in kv}  # (the Developer 2026-11-15: "keep the kneeguard same but beef up everything else")
if LB:
    def scale_about(objs, piv, k):
        for o in objs:
            o.data.transform(Matrix.Translation(piv) @ Matrix.Scale(k, 4) @ Matrix.Translation(-piv))
            o.data.update()
    if "foot" in LB:
        for an in ("Cube.017", twin("Cube.017")):
            fo = sub(OB[an])
            alo, ahi = bb([OB[an]])
            scale_about(fo, Vector(((alo.x + ahi.x) / 2, (alo.y + ahi.y) / 2, 0.0)), LB["foot"])
    if "kneeguard" in LB:
        for kn in ("Cube.018", twin("Cube.018")):
            klo, khi = bb([OB[kn]])
            scale_about([OB[kn]], (klo + khi) / 2, LB["kneeguard"])
    if "hip" in LB:
        plo, phi = bb([OB["Cube.001"]])
        scale_about([OB["Cube.001"]], (plo + phi) / 2, LB["hip"])
    print("A10K: lower body scaled", LB)

# the legs scaled up whole, length too (the Developer 2026-11-14: "this is taller so you could scale up to increase leg size and
# length to get it about 1 metre taller"): their thickness above, their height here about the ground; the rest raised to match
LEG_UP = HIP_Z1 * (LEG_SCALE - 1.0)
for o in MESH:
    for v in o.data.vertices:
        v.co.z = v.co.z * LEG_SCALE if o.name in legs else v.co.z + LEG_UP
    o.data.transform(Matrix.Scale(SIZE, 4))
    o.data.update()
bpy.context.view_layer.update()
# --- DETAIL: THE THIGH PLATE (the Developer 2026-11-14: "are you looking at the meshy model? ... remove the three wrap round panels,
# then create a new panel with the five hole arrangement thing on"). Traced off the Meshy A-10 (art-inbox/A10/
# a10mech_fulltriangle_notex.fbx, its left thigh face on): one raised shield-shaped plate over the thigh's front, its top edge
# dipping in the middle, narrower at the bottom; five round dimples, two down the inner side, one in the middle, two down the
# outer side set higher. Built by casting a grid onto his thigh shell, lifted off it by PLATE_T, the dimples pressed in.
if "thighplate" in OPT:
    from mathutils.bvhtree import BVHTree
    dg = bpy.context.evaluated_depsgraph_get()
    # (U across, -1 inner .. +1 outer; V up, 0 .. 1; off the Meshy's face-on render, the plate's box 500 x 430 px)
    # (the top edge up to the Developer's red line, art-inbox/A10/leg panel.png 2026-11-15: higher, nearly straight, rising a touch
    # to the outside and hooking down at the outer corner; no dip in the middle)
    OUTLINE = [(-0.98, 1.05), (-0.5, 1.09), (0.0, 1.11), (0.45, 1.12), (0.7, 1.1), (0.87, 1.0), (0.96, 0.62), (0.95, 0.3), (0.84, 0.06),
               (0.3, -0.02), (-0.3, 0.0), (-0.78, 0.06), (-0.94, 0.35), (-1.0, 0.7)]
    HOLES = [(0.5, 0.756), (-0.56, 0.628), (0.08, 0.488), (0.7, 0.30), (-0.38, 0.186)]
    HOLE_R, HOLE_D, PLATE_T = 0.15, 0.13, 0.17  # (hole radius in U; depth and thickness in m: the bowls shallower than the plate, so the shell never shows through)

    def inside(u, v):
        n, ok = len(OUTLINE), False
        for i in range(n):
            (x0, y0), (x1, y1) = OUTLINE[i], OUTLINE[(i + 1) % n]
            if (y0 > v) != (y1 > v) and u < x0 + (v - y0) * (x1 - x0) / (y1 - y0):
                ok = not ok
        return ok

    def near_edge(u, v):
        """the closest point on the outline to (u, v)"""
        best, bd = None, 1e9
        n = len(OUTLINE)
        for i in range(n):
            (x0, y0), (x1, y1) = OUTLINE[i], OUTLINE[(i + 1) % n]
            ex, ey = x1 - x0, y1 - y0
            t = max(0.0, min(1.0, ((u - x0) * ex + (v - y0) * ey) / (ex * ex + ey * ey)))
            px, py = x0 + ex * t, y0 + ey * t
            dd = (px - u) ** 2 + (py - v) ** 2
            if dd < bd:
                best, bd = (px, py), dd
        return best, math.sqrt(bd)

    for thigh, sx in (("Cube.019", 1.0), ("Cube.003", -1.0)):
        sh_o = OB[thigh]
        tree = BVHTree.FromObject(sh_o, dg)
        tlo, thi = bb([sh_o])
        W = (thi.x - tlo.x) * 0.39  # (half the plate's width: most of the thigh's front, as the Meshy's)
        Hp = (thi.z - tlo.z) * 0.46
        top = thi.z - (thi.z - tlo.z) * 0.1
        cx = (tlo.x + thi.x) / 2 + sx * 0.05
        d = Vector((sx * 0.15, 1.0, 0.0)).normalized()  # (looking in: from the front, a little from the outside)
        out = -d
        uax = Vector((0, 0, 1)).cross(d).normalized() * -sx  # (+U toward the machine's outside)
        zax = Vector((0, 0, 1))

        def on_shell(u, v):
            """the shell under (u, v), smoothed: the median depth of five rays round it, so his small window marks and the
            like don't print through the plate (the Developer 2026-11-15: the bump by the low outer dimple)"""
            base = Vector((cx, (tlo.y + thi.y) / 2, top - Hp)) + uax * u * W + zax * v * Hp
            org = base - d * 15.0
            ts = []
            for du, dv in ((0, 0), (0.2, 0), (-0.2, 0), (0, 0.15), (0, -0.15), (0.14, 0.1), (-0.14, 0.1), (0.14, -0.1), (-0.14, -0.1)):
                h = tree.ray_cast(org + uax * du * W + zax * dv * Hp, d)
                if h[0] is not None:
                    ts.append(h[3])
            if len(ts) < 5 or tree.ray_cast(org, d)[0] is None:
                return None
            ts.sort()
            k_ = len(ts) // 4  # (the middle half's mean: robust to his small marks and notches, still smooth)
            mid_t = ts[k_:len(ts) - k_]
            return org + d * (sum(mid_t) / len(mid_t))

        # the plate in rings following its outline (the Developer 2026-11-15: "smoothen out the border ... make it look like a plate
        # that's on there but blend it so it's not so jagged"): the outline rounded (Chaikin) and resampled evenly, each ring a
        # shrunk copy toward the middle; the edge a soft bevel (into the shell, half up, full up) so it sits on and blends in
        def chaikin(pts, n=3):
            for _ in range(n):
                q = []
                for i in range(len(pts)):
                    (x0, y0), (x1, y1) = pts[i], pts[(i + 1) % len(pts)]
                    q += [(0.75 * x0 + 0.25 * x1, 0.75 * y0 + 0.25 * y1), (0.25 * x0 + 0.75 * x1, 0.25 * y0 + 0.75 * y1)]
                pts = q
            return pts

        def resample(pts, m):
            seg = [math.hypot((pts[(i + 1) % len(pts)][0] - pts[i][0]) * W, (pts[(i + 1) % len(pts)][1] - pts[i][1]) * Hp) for i in range(len(pts))]
            tot = sum(seg)
            outp, i, acc = [], 0, 0.0
            for k in range(m):
                want = tot * k / m
                while acc + seg[i] < want:
                    acc += seg[i]
                    i += 1
                t = (want - acc) / seg[i] if seg[i] > 0 else 0.0
                (x0, y0), (x1, y1) = pts[i], pts[(i + 1) % len(pts)]
                outp.append((x0 + (x1 - x0) * t, y0 + (y1 - y0) * t))
            return outp

        M = 72
        ring0 = resample(chaikin(OUTLINE), M)
        mid_u, mid_v = 0.0, 0.5
        BEVEL = [(1.0, -0.08), (0.985, PLATE_T * 0.55), (0.962, PLATE_T * 0.92)]  # (scale toward the middle, height off the shell)
        K = 12
        rings = BEVEL + [(0.962 * (1.0 - k / K), PLATE_T) for k in range(1, K)]
        vs, shell_p = [], []
        for ri, (sc_, h_) in enumerate(rings):
            for (u0, v0) in ring0:
                u, v = mid_u + (u0 - mid_u) * sc_, mid_v + (v0 - mid_v) * sc_
                p_ = on_shell(u, v)
                f_ = 1.0
                while p_ is None and f_ > 0.6:  # (past the shell's edge: drawn in toward the middle till it lands)
                    f_ -= 0.02
                    p_ = on_shell(mid_u + (u - mid_u) * f_, mid_v + (v - mid_v) * f_)
                vs.append(p_ + out * h_)
                shell_p.append(p_)
        pc = on_shell(mid_u, mid_v)
        vs.append(pc + out * PLATE_T)
        shell_p.append(pc)
        nt = len(vs)
        fs = []
        for ri in range(len(rings) - 1):
            for k in range(M):
                k2 = (k + 1) % M
                fs.append((ri * M + k, ri * M + k2, (ri + 1) * M + k2, (ri + 1) * M + k))
        last, ce = (len(rings) - 1) * M, nt - 1
        for k in range(M):
            fs.append((last + k, last + (k + 1) % M, ce))
        # (the underside, inside the shell: a solid the dimples can be cut from)
        for i in range(M, nt):
            vs.append(shell_p[i] - out * 0.08)
        bi = lambda i: i if i < M else nt + (i - M)
        for ri in range(len(rings) - 1):
            for k in range(M):
                k2 = (k + 1) % M
                fs.append(tuple(bi(x) for x in reversed((ri * M + k, ri * M + k2, (ri + 1) * M + k2, (ri + 1) * M + k))))
        for k in range(M):
            fs.append(tuple(bi(x) for x in reversed((last + k, last + (k + 1) % M, ce))))
        me = bpy.data.meshes.new("a10k_thighplate")
        me.from_pydata(vs, [], fs)
        me.validate()
        me.update()
        cen = sum((Vector(v.co) for v in me.vertices), Vector()) / len(me.vertices)
        bmp = _bm.new()
        bmp.from_mesh(me)
        # (each face turned by hand, not by recalc (it tangled on the left thigh's pinched edge): the top and its bevel face out,
        # away from the plate's middle on the edge ring; the underside faces in)
        n_top = (len(rings) - 1) * M + M
        bmp.faces.ensure_lookup_table()
        flip = []
        for f in bmp.faces:
            fc = f.calc_center_median()
            side = fc - pc
            side -= out * side.dot(out)
            if f.index < n_top:
                ref = out if f.index >= M else side.normalized()  # (the first ring of quads: the edge's slope)
            else:
                ref = -out if f.index >= n_top + M else -side.normalized()
            if f.normal.dot(ref) < 0:
                flip.append(f)
        _bm.ops.reverse_faces(bmp, faces=flip)
        bmp.to_mesh(me)
        bmp.free()
        o = bpy.data.objects.new("a10k_thighplate" + ("L" if sx > 0 else "R"), me)
        sc.collection.objects.link(o)
        # THE DIMPLES, cut by spheres (the Developer 2026-11-15: "fix the holes being shitty"): each a sphere's cap HOLE_D deep and
        # HOLE_R wide at the plate's face, a clean round bowl with a crisp edge
        R = HOLE_R * W
        Rs = (R * R + HOLE_D * HOLE_D) / (2 * HOLE_D)
        cutters = []
        for hu, hv in HOLES:
            c_ = on_shell(hu, hv)
            if c_ is None:
                continue
            nrm_c = None
            hit = tree.ray_cast(Vector((cx, (tlo.y + thi.y) / 2, top - Hp)) + uax * hu * W + zax * hv * Hp - d * 15.0, d)
            nrm_c = (hit[1] if hit[1].dot(d) < 0 else -hit[1]).lerp(out, 0.5).normalized()
            C = c_ + nrm_c * PLATE_T
            bpy.ops.mesh.primitive_uv_sphere_add(segments=28, ring_count=14, radius=Rs, location=C + nrm_c * (Rs - HOLE_D))
            cutters.append(bpy.context.active_object)
            # (THE JAVELINS: these dimples are the Javelin CIDS's tubes (the Developer 2026-11-15). A marker at the tube's mouth, its
            # second corner out along its bore: a10k_game_export.py writes them to a10k_javelins.json for A10Javelin, then drops them)
            jm = bpy.data.meshes.new("a10k_jav")
            jm.from_pydata([C - nrm_c * (HOLE_D * 0.5), C + nrm_c * 1.0, C + Vector((0, 0, 0.01))], [], [(0, 1, 2)])
            jo = bpy.data.objects.new("a10k_jav%s%d" % ("L" if sx > 0 else "R", len(cutters) - 1), jm)
            sc.collection.objects.link(jo)
            jo.parent = sh_o
        if cutters:
            bpy.ops.object.select_all(action="DESELECT")
            for c_o in cutters:
                c_o.select_set(True)
            bpy.context.view_layer.objects.active = cutters[0]
            bpy.ops.object.join()
            cut = bpy.context.active_object
            mod = o.modifiers.new("dimples", "BOOLEAN")
            mod.operation, mod.object, mod.solver = "DIFFERENCE", cut, "EXACT"
            dg2 = bpy.context.evaluated_depsgraph_get()
            me2 = bpy.data.meshes.new_from_object(o.evaluated_get(dg2))
            o.modifiers.clear()
            o.data = me2
            bpy.data.objects.remove(cut)
            me = me2
        bmp = _bm.new()  # (the underside, inside the shell, never seen: dropped for the triangle count)
        bmp.from_mesh(me)
        _bm.ops.delete(bmp, geom=[f for f in bmp.faces if f.normal.dot(out) < -0.6], context="FACES")
        bmp.to_mesh(me)
        bmp.free()
        me.materials.clear()
        me.materials.append(bpy.data.materials["基础色"])
        for f in me.polygons:
            f.use_smooth = True
        me.set_sharp_from_angle(angle=math.radians(24))  # (the plate's edge and the dimples' rims stay crisp, the curve smooth)
        o.parent = sh_o
        print("A10K: thigh plate on", thigh, len(me.polygons), "faces")
    MESH = [o for o in bpy.data.objects if o.type == "MESH"]
    lo, hi = bb(MESH)

# THE JUMP UNITS RESTYLED (the Developer 2026-11-15, art-inbox/A10/a10 jumpt units.png: "I've restyled it to resemble the fuselage
# of the a10 plane"): his fin's upper part between the hip and the pod off, its long swept tail off; it ends in a flat rectangular
# tail plate set square across it, like the Warthog's tail fins. Cut across the fin's own line (its long axis), the cuts capped.
if "pods_a10" in OPT and "tailplate" in OPT:
    # THE WARTHOG LAYOUT (the Developer 2026-11-15: "keep the main body of the original excalibur jump unit, just remove its smaller
    # engine, replace with the chunkier one, it should still keep its mount arm etc, and replace the control surface / wing bits";
    # "the warthog engine sits above the fuselage not below", art-inbox/A10/a10 jumpt units.png's cross section: the fuselage, the
    # engine on top of it a little outboard, a horizontal stabiliser out to the side ending in an upright tail fin): his fin's body
    # is the fuselage (its arm and vents kept); its two wings (60 and 164 faces) off; the pod laid along the fuselage on its upper
    # side; the stabiliser out to the machine's outside at the tail, the tail fin square on its end, as high as it is deep.
    for podn in ("a10k_podL", "a10k_podR"):
        pod_o = OB[podn]
        fin_o = pod_o.parent
        bm = _bm.new()
        bm.from_mesh(fin_o.data)
        bm.faces.ensure_lookup_table()
        seen, wings = set(), []
        for f in bm.faces:
            if f.index in seen:
                continue
            st, comp = [f], []
            seen.add(f.index)
            while st:
                g = st.pop()
                comp.append(g)
                for e in g.edges:
                    for h in e.link_faces:
                        if h.index not in seen:
                            seen.add(h.index)
                            st.append(h)
            if len(comp) in (60, 164):
                wings.append(comp)
        _bm.ops.delete(bm, geom=list({v for comp in wings for f in comp for v in f.verts}), context="VERTS")
        bm.to_mesh(fin_o.data)
        bm.free()
        fin_o.data.update()
        # the fuselage's frame: its long line (down and back), "up" square to it in the side view, and out to the machine's side
        fv = [v.co.copy() for v in fin_o.data.vertices]
        fc = sum(fv, Vector()) / len(fv)
        import numpy as _np

        def long_axis(pts_, c0):
            """the principal axis of a cloud of points (its longest spread)"""
            m_ = _np.array([[q.x - c0.x, q.y - c0.y, q.z - c0.z] for q in pts_])
            w_, v_ = _np.linalg.eigh(m_.T @ m_)
            a = v_[:, int(_np.argmax(w_))]
            return Vector((float(a[0]), float(a[1]), float(a[2]))).normalized()

        ax_f = long_axis(fv, fc)  # (the fuselage's own long line, in 3D: the pod laid parallel to it)
        if ax_f.z > 0:
            ax_f = -ax_f
        sx = 1.0 if fc.x > 0 else -1.0
        out_f = Vector((sx, 0.0, 0.0))
        out_f = (out_f - ax_f * out_f.dot(ax_f)).normalized()
        up_f = ax_f.cross(out_f).normalized()
        if up_f.z < 0:
            up_f = -up_f
        ups = sorted((q - fc).dot(up_f) for q in fv)
        r_fus = ups[int(len(ups) * 0.9)]  # (the fuselage's top, off its middle line: its upper tenth)
        ts = [(q - fc).dot(ax_f) for q in fv]
        t_lo, t_hi = min(ts), max(ts)
        # the engine: laid along the fuselage, on its upper side, a little outboard (the cross section's red circle)
        pv = [v.co.copy() for v in pod_o.data.vertices]
        pc = sum(pv, Vector()) / len(pv)
        # (its own long line: the farthest pair's direction, near enough for a round pod)
        p_ax = long_axis(pv, pc)  # (its own long line; the nozzle end found by the dark exhaust's side: the narrower end)
        ends = sorted(pv, key=lambda q: (q - pc).dot(p_ax))
        n8 = max(len(ends) // 8, 1)
        r_a = sum(((q - pc) - p_ax * (q - pc).dot(p_ax)).length for q in ends[:n8]) / n8
        r_b = sum(((q - pc) - p_ax * (q - pc).dot(p_ax)).length for q in ends[-n8:]) / n8
        if r_b > r_a:  # (the intake end is the fatter: the exhaust the narrow, and it points down the fuselage, along ax_f)
            p_ax = -p_ax
        prs = sorted(((q - pc) - p_ax * (q - pc).dot(p_ax)).length for q in pv)
        r_pod = prs[int(len(prs) * 0.95)]
        t_pod = (pc - fc).dot(ax_f) * 0.0 + (t_lo + (t_hi - t_lo) * ENG_ALONG)
        target = fc + ax_f * t_pod + up_f * (r_fus + r_pod * ENG_SIT) + out_f * (r_pod * ENG_OUT)
        rot = p_ax.rotation_difference(ax_f).to_matrix().to_4x4()
        pod_o.data.transform(Matrix.Translation(target) @ rot @ Matrix.Translation(-pc))
        # the stabiliser and tail fin at the fuselage's tail
        t_tail = t_hi - TAIL_IN
        base = fc + ax_f * t_tail
        side_s = sorted((q - fc).dot(out_f) for q in fv if abs((q - fc).dot(ax_f) - t_tail) < 0.6) or [0.3]
        x_edge = side_s[-1]
        # (real aircraft surfaces (the Developer 2026-11-15: "too thick and chunky, thin them out, taper edges, make them look like
        # real aircraft wing control surfaces"): each a symmetric airfoil (NACA 00xx) lofted from root to tip, thin, a rounded
        # leading edge and a knife trailing edge, the tip's chord and thickness less than the root's)
        def foil(le, cdir, tdir, chord, thick, n=9):
            pts = []
            for i in range(n + 1):
                xx = (i / n) ** 1.6  # (stations bunched toward the round nose)
                yt = 5 * thick * (0.2969 * math.sqrt(xx) - 0.126 * xx - 0.3516 * xx ** 2 + 0.2843 * xx ** 3 - 0.1036 * xx ** 4)
                for sg in (-1, 1):
                    pts.append(le + cdir * (xx * chord) + tdir * (sg * max(yt * chord, 0.004)))
            return pts

        # the stabiliser: out from the fuselage, its chord down the fuselage's line, thin across "up"
        s0 = base + out_f * (x_edge - 0.2)
        s1 = base + out_f * (x_edge + STAB_LEN)
        pts_ = foil(s0 - ax_f * (STAB_CHORD / 2), ax_f, up_f, STAB_CHORD, STAB_T_ROOT) +             foil(s1 - ax_f * (STAB_CHORD * STAB_TIP / 2), ax_f, up_f, STAB_CHORD * STAB_TIP, STAB_T_TIP)
        hull(podn.replace("pod", "stab"), pts_, "基础色", fin_o)
        # the tail fin on its end: upright, wide at the foot and narrow at the top, the slope on its front edge (nearest the
        # machine), its back edge straight; thin across "out"
        fin_c = s1 + out_f * 0.02
        foot_le = fin_c - up_f * (TAIL_H / 2) - ax_f * (TAIL_CH / 2)
        top_ch = TAIL_CH * (1.0 - TAIL_TAPER)
        top_le = fin_c + up_f * (TAIL_H / 2) + ax_f * (TAIL_CH / 2 - top_ch)
        pts_ = foil(foot_le, ax_f, out_f, TAIL_CH, TAIL_T_ROOT) + foil(top_le, ax_f, out_f, top_ch, TAIL_T_TIP)
        hull(podn.replace("pod", "tail"), pts_, "基础色", fin_o)
        print("A10K: Warthog unit on", fin_o.name, "wings off", [len(w) for w in wings], "engine r %.2f, fuselage top %.2f" % (r_pod, r_fus))
    MESH = [o for o in bpy.data.objects if o.type == "MESH"]
    lo, hi = bb(MESH)

J = [round(z * SIZE * LEG_SCALE, 3) for z in (ANKLE_Z, ANKLE_Z + (KNEE_Z - ANKLE_Z) * SHIN_K, ANKLE_Z + (KNEE_Z - ANKLE_Z) * SHIN_K + (HIP_Z0 - KNEE_Z) * THIGH_K)]
lo, hi = bb(MESH)
print("A10K: joints_z (ankle, knee, hip) %s; height %.2f m, width %.2f m; %d parts, %d tris" % (J, hi.z, hi.x - lo.x, len(MESH), sum(len(p.vertices) - 2 for o in MESH for p in o.data.polygons)))
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, "a10k_kitbash.blend"))

# --- RENDERS ------------------------------------------------------------------------------------------------------------
PREVIEW = {"基础色": (0.25, 0.29, 0.17), "基础色.001": (0.2, 0.23, 0.14), "基础色.002": (0.15, 0.17, 0.11), "基础色.004": (0.15, 0.17, 0.11),
           "关节黑": (0.05, 0.05, 0.05), "高光青": (0.1, 0.85, 0.9), "金属色": (0.3, 0.3, 0.32), "喷口": (0.05, 0.05, 0.06)}
for m in bpy.data.materials:
    base = m.name.split("~", 1)[-1]
    for k, col in PREVIEW.items():
        if base == k or base.startswith(k + "."):
            m.diffuse_color = col + (1.0,)
            break
    else:
        if base.startswith("基础色"):
            m.diffuse_color = PREVIEW["基础色.002"] + (1.0,)
        elif base.startswith("关节黑"):
            m.diffuse_color = PREVIEW["关节黑"] + (1.0,)
        elif base.startswith("金属色"):
            m.diffuse_color = PREVIEW["金属色"] + (1.0,)
sc.render.engine = "BLENDER_WORKBENCH"
sh = sc.display.shading
sh.light, sh.color_type = "STUDIO", "MATERIAL"
sh.show_cavity, sh.cavity_type = True, "BOTH"
sh.show_shadows = False
sc.display.shading.show_object_outline = True
sc.render.film_transparent = False
sc.world = bpy.data.worlds.new("w")
sh.background_type = "VIEWPORT"
sh.background_color = (0.82, 0.82, 0.8)
cd = bpy.data.cameras.new("cam")
cam = bpy.data.objects.new("cam", cd)
sc.collection.objects.link(cam)
sc.camera = cam
cd.type, cd.ortho_scale, cd.sensor_fit = "ORTHO", 21.5, "VERTICAL"
sc.render.resolution_x, sc.render.resolution_y = 1000, 1150
mid = (hi.z + lo.z) / 2
for view, loc, rot in (("front", (0, -60, mid), (90, 0, 0)), ("side", (60, 0, mid), (90, 0, 90)), ("rear", (0, 60, mid), (90, 0, 180))):
    cam.location, cam.rotation_euler = loc, [math.radians(a) for a in rot]
    sc.render.filepath = os.path.join(OUT, "a10k_%s.png" % view)
    bpy.ops.render.render(write_still=True)
cd.type, cd.lens = "PERSP", 50
cam.location = (34, -40, 14)
cam.rotation_euler = (Vector((0, 0, mid)) - cam.location).to_track_quat("-Z", "Y").to_euler()
sc.render.filepath = os.path.join(OUT, "a10k_quarter.png")
bpy.ops.render.render(write_still=True)
print("A10K done:", OUT)
