"""The F-4's back weapon pylons, from EXcaliburK117's Jian 8 fan model (free to use with credit: CREDITS.txt), the design the
Developer agreed on Blender renders 2026-11-11 (art-inbox/kagerou/sketchy/rig/f4_sword_pylon_present.png, f4_gun_pylon_deploy2.png,
jian_pylon_parts.png, jian_pylon_mechanisms.png; the lore sheet art-inbox/pylonback.webp). Two kinds, each built for either side
(mirrored), the loadout picking one per side (MechV3.build_jian):

  SWORD PYLON (the Jian's left): the bracket (Cube.160) fixed in the back slot; the link (Cube.167, 169, 168) on the hinge P1 (167's
  middle, across the back); the plate, its clamps and pins (165, 156-164) on P2 (168's middle). Deploying is one 90 degree step on
  P1: the sword, stowed hilt-up on the back, tips forward to lie over the shoulder, its grip forward for the hand. The game's
  Type-79 rides the plate where the Jian's own sword sits (fitted along the clamps below), not the Jian's sword.

  GUN ARM (the Jian's right; the "gun sweeper"): the bracket (238, 242, 243) fixed; a V of two links folded tight against the back
  (the Developer 2026-11-11: "build out a V shaped arm segment as per the reference art ... to explain how it can kinda unfold"):
  link 1 from A (242's middle) to the elbow B (245's middle), built here as a pair of telescoping three-stage bars either side of
  the bracket, in the Jian's style; link 2 from B to C (247's middle), the Jian's rods (241, 244, 246) and the joint 245, with two
  telescoping inner stages built here. Deploying, the V opens out and both links telescope (K times their stowed length) to put
  C at PRE, the plate (247, 237, 233, 234) pitching the gun level, pointing forward, lined up NEEDLE m behind the gap between the
  arm and the hull; then the arm (solved at every step, the links at full length, the elbow bowed out and back: HINT) runs the
  gun straight forward along its bore into the gap, like a needle through a hole (the Developer 2026-11-11), to GUN_AT, close in
  by the hull below the shoulder (the elbow there ELBOW degrees). The gun is the game's Type 87-P, the hand gun's pylon version
  (its rail's pins on the yoke at H, the hex plate 233's hole, the Jian's jaws 235, 236, 239, 240 about it): the Developer
  2026-11-11, "seat the type 87 gun in the pylon, since its what the main hands hold". It lays on the aim about H.

  Two layouts (Livery "sweep", the Developer 2026-11-11: "the option for 2 guns overhead ... and 2 guns in a lore accurate forward
  position"), the same arm to a different place (MODES): "fwd" into the gap, "over" over the shoulder, level, both lined up behind
  and run in forward. Stowed the gun hangs muzzle down the back on its side (its top outboard, off the back plate); the plate
  pitches and rolls it upright as it swings out. The Jian's jaws ride the yoke about H, round the gun, turning with it on the aim.

The game's convention (as tools/blender/f4_game_export.py): objects "<part>_<colour>", every part's vertices about its own pivot in
Godot's axes (G: the model faces -Y, Z up, to Godot's -Z forward, Y up), stored for glTF as (x, -z, y). The pivots, the stowed
directions and the deployed solve go into a JSON beside the glb, for the native side of each kind (the game mirrors x for the other).

Source: art-inbox/kagerou/sketchy/muv-luv-jian-8-vanguard-setup.zip (source/J8-TSF.fbx, 1 970 300 bytes; NOT the "cqc-ready-pose"
zip, whose FBX is a different pose). Unzip it somewhere outside the project and pass the FBX.

Run: blender -b art-inbox/kagerou/sketchy/rig/f4_excalibur_rig.blend -P tools/blender/f4_jian_pylons.py -- <J8-TSF.fbx> [<render dir>]
Out: assets/tsf/f4/f4_pylons.glb, assets/tsf/f4/f4_pylons.json; with a render dir, check renders on the F-4 (stowed / sword
presented / gun arm deployed, side, rear-quarter and front-quarter).
"""
import json
import math
import os
import sys

import bmesh
import bpy
from mathutils import Matrix, Quaternion, Vector

ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
FBX = ARGS[0]
RENDER = ARGS[1] if len(ARGS) > 1 else ""
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, "assets", "tsf", "f4")

rig = bpy.data.objects["f4_excalibur_rig"]
rig.data.pose_position = "REST"
F4_OBJS = [o for o in bpy.data.objects]
for o in F4_OBJS:  # (the Jian's pieces share names (Cube.242 ...) with the F-4's own: the F-4's renamed out of the way first)
    o.name = "f4~" + o.name
bpy.context.view_layer.update()
S0 = rig.data.bones["spine"].head_local.copy()  # (the game's torso node: f4_game_export.py FR["torso"])

# --- the Jian's pieces, as tools/blender/jian_back.py cut them: the FBX, its first mesh split into loose parts -------------------
before = set(bpy.data.objects)
bpy.ops.import_scene.fbx(filepath=FBX)
new = [o for o in bpy.data.objects if o not in before]
first = sorted([o for o in new if o.type == "MESH"], key=lambda o: o.name)[0]
bpy.ops.object.select_all(action="DESELECT")
bpy.context.view_layer.objects.active = first
first.select_set(True)
bpy.ops.object.mode_set(mode="EDIT")
bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.mesh.separate(type="LOOSE")
bpy.ops.object.mode_set(mode="OBJECT")
J = {o.name: o for o in bpy.data.objects if o.type == "MESH" and o not in before}
# (the F-4's legs 5% longer than his: f4_excalibur_rig.py; the Jian's back raised to match, as the pose test did)
ADD = (6.35 - 1.41) * (0.20 / 3) + (10.07 - 6.35) * (0.09 / 3)


def G(v):
    """Blender (the model faces -Y, Z up) to the game's torso frame (faces -Z, Y up), about the torso node."""
    w = v - S0
    return Vector((-w.x, w.z, w.y))


def B_(g):
    """Back from the game's torso frame to Blender."""
    return Vector((-g.x, g.z, g.y)) + S0


def colour_of(name):
    n = name or ""
    if n.startswith("高光红"):  # (the Jian's red highlights)
        return "red"
    if n.startswith("高光"):
        return "glow"
    if n == "基础色":
        return "lt"
    if n.startswith("基础色"):
        return "dk"
    if n.startswith("关节黑"):
        return "fr"
    if n.startswith("喷口"):
        return "intake"
    if n.startswith("金属色"):
        return "groove"
    return "fr"


def piece_faces(name):
    """A Jian piece's faces in the game's torso frame: [(points, colour)]."""
    o = J[name]
    mw = o.matrix_world
    me = o.data
    vs = [G(mw @ v.co + Vector((0, 0, ADD))) for v in me.vertices]
    out = []
    for p in me.polygons:
        mat = me.materials[p.material_index] if me.materials else None
        out.append(([vs[i].copy() for i in p.vertices], colour_of(mat.name if mat else "")))
    return out


def cen(name):
    o = J[name]
    vs = [G(o.matrix_world @ v.co + Vector((0, 0, ADD))) for v in o.data.vertices]
    return sum(vs, Vector()) / len(vs)


def box_mid(name):
    o = J[name]
    vs = [G(o.matrix_world @ v.co + Vector((0, 0, ADD))) for v in o.data.vertices]
    return Vector([(min(v[i] for v in vs) + max(v[i] for v in vs)) / 2 for i in range(3)])


# --- hand-built pieces in the Jian's style: chamfered bars (8-sided sections), round bosses -----------------------------------
def bar(p0, p1, w, h, up, ch=0.25):
    """A chamfered bar from p0 to p1: w across (along `up` x the bar), h along `up`; ch the chamfer as a share of the smaller side."""
    d = (p1 - p0).normalized()
    a = up.cross(d).normalized()
    b = d.cross(a).normalized()
    c = ch * min(w, h)
    sec = [(-w / 2 + c, -h / 2), (w / 2 - c, -h / 2), (w / 2, -h / 2 + c), (w / 2, h / 2 - c),
           (w / 2 - c, h / 2), (-w / 2 + c, h / 2), (-w / 2, h / 2 - c), (-w / 2, -h / 2 + c)]
    r0 = [p0 + a * x + b * y for x, y in sec]
    r1 = [p1 + a * x + b * y for x, y in sec]
    f = [r0[::-1], r1]
    for i in range(8):
        j = (i + 1) % 8
        f.append([r0[i], r0[j], r1[j], r1[i]])
    return f


def disc(c, axis, r, t, n=8):
    """A round boss (n-sided) about `axis` through c, t thick."""
    axis = axis.normalized()
    a = axis.orthogonal().normalized()
    b = axis.cross(a)
    ring = [a * (r * math.cos(2 * math.pi * (i + 0.5) / n)) + b * (r * math.sin(2 * math.pi * (i + 0.5) / n)) for i in range(n)]
    r0 = [c - axis * (t / 2) + p for p in ring]
    r1 = [c + axis * (t / 2) + p for p in ring]
    f = [r0[::-1], r1]
    for i in range(n):
        j = (i + 1) % n
        f.append([r0[i], r0[j], r1[j], r1[i]])
    return f


def outward(faces):
    """Each face wound so its normal points away from the piece's middle (the hand-built pieces are convex)."""
    pts = [p for f in faces for p in f]
    m = sum(pts, Vector()) / len(pts)
    out = []
    for f in faces:
        n = (f[1] - f[0]).cross(f[2] - f[0])
        fc = sum(f, Vector()) / len(f)
        out.append(f if n.dot(fc - m) >= 0 else f[::-1])
    return out


# --- the pivots (game torso frame, the Jian's own side: the sword's on +x, the gun's on -x) ------------------------------------
P1 = cen("Cube.167")
P2 = cen("Cube.168")
A = cen("Cube.242")
Bj = cen("Cube.245")
C = cen("Cube.247")
H = box_mid("Cube.233")  # (the hex plate's middle: its hole, the gun's pivot)
o228 = J["Cube.228"]
mz = [G(o228.matrix_world @ v.co + Vector((0, 0, ADD))) for v in o228.data.vertices]
lo = min(v.y for v in mz)
MUZ = sum((v for v in mz if v.y < lo + 0.02), Vector()) / len([v for v in mz if v.y < lo + 0.02])  # (the muzzle: the brake's mouth)
MUZ = Vector((box_mid("Cube.228").x, lo, box_mid("Cube.228").z))
print("JP pivots P1", P1, "P2", P2, "A", A, "B", Bj, "C", C, "H", H, "muzzle", MUZ)

# --- the gun arm's solve -----------------------------------------------------------------------------------------------------
# (the Developer 2026-11-11: the gun "a bit closer to the torso, a bit higher up", "slotted into the gap between TSF arm and Torso
# like a needle through a hole": the hull's side x < ~1.8 and the upper arm's inside x > ~2.85 at z 12.3-13.3 (Blender), the
# shoulder block closing it above 13.5)
# mode: (the 87-P's pins (its rail's underside) deployed, Blender frame, the native (left) side; m behind it lined up, level,
# before the run forward; the elbow's degrees there (~40 stowed): the links telescope to reach)
# (the gun hangs upside down from its clamp, the clamp over its top (its rail side), its magazine hanging below: the Developer
# 2026-11-11, "they are held in place by a clamp that covers the top", the hand Type 87 turned 180 degrees about its bore; H is
# the gun's top, the body ~1.3 m and the magazine ~2.7 m below it)
MODES = {"fwd": (Vector((2.38, -1.45, 13.5)), 3.4, 120.0),  # (in the gap, under the shoulder; the plate just under the clavicle)
         "over": (Vector((1.9, -0.4, 17.25)), 0.0, 60.0)}  # (tucked in between the head (x < ~1) and the pauldron (x > ~2.2, top ~16.3), a little higher: the Developer 2026-11-11, "clipping the pauldrons ... go up higher, or tuck in closer to the torso/head"; the gun upside down above the clamp)
# OVERHEAD (the Developer 2026-11-11, "the least complicated way to deploy it"): the whole arm first takes one 90 degree step back
# about A, as the sword pylon's (the gun lying level behind the head, muzzle back, upside down: OVER_STEP of the deploy); then the
# arm opens and extends up over the shoulder while the gun turns 180 degrees about the vertical (outboard round) to point forward,
# still upside down, its clamp on the underside: "the top pintle mode". MechV3._pose_jian_arm "over".
OVER_STEP = 0.35
OVER_EXT = 0.65  # (risen to OVER_HIGH above its place: the gun turns up there, clear of the shoulder (the Developer: "more of an up
OVER_YAW = (0.5, 0.82)  # and over rather than swing around"), then comes down forward onto it from OVER_SETTLE; MechV3.JIAN_OVER_*)
OVER_SETTLE = 0.8
OVER_HIGH = Vector((0.0, 1.35, 0.25))
NEEDLE_AT = 0.55  # (the deploy's share swinging out and lining up; the rest the run in: MechV3.JIAN_NEEDLE_AT)
YOKE = Matrix.Rotation(math.radians(-90.0), 3, "X")  # (the yoke's rest in the plate's frame: its -z down the gun, muzzle down, its +y (the clamp's side, the gun's rail) to the plate)
RP = YOKE.inverted()  # (the plate's turn deployed, in the torso's frame: the gun level, forward, hanging under the clamp)
RPM = {"fwd": RP, "over": Matrix.Rotation(math.radians(180.0), 3, "Y") @ Matrix.Rotation(math.radians(-90.0), 3, "X")}  # (each layout's)
# (the hand Type 87 where the Jian's own gun sat, the same way up: its muzzle on the Jian gun's, the top of its receiver and stock
# in the jaws (the clamp over its top), its magazine just ahead of them: MechV3.JIAN_GUN_AT, its offset in the yoke at the gun's
# own scale 0.62)
JIAN_GUN_AT = Vector((0.0, -2.1 * 0.62 - 0.3, -3.15 * 0.62))
l1 = (Bj - A).length
l2 = (C - Bj).length
u1 = (Bj - A).normalized()
u2 = (C - Bj).normalized()
HINT = Vector((-1.0, 0.0, 1.0)).normalized()  # (the elbow bows out and back, off the hull: the native side is -x)
ns = u1.cross(u2).normalized()


def frame(x, n):
    return Matrix((x, n, x.cross(n))).transposed()


def solve(T, a_, b_):
    """The links' turns (link 1 in the torso's frame, link 2 in link 1's) putting C at T, the links a_, b_ long (MechV3._jian_solve)."""
    dd = (T - A).length
    nh = (T - A).normalized()
    w = (HINT - nh * HINT.dot(nh)).normalized()
    ca = max(-1.0, min(1.0, (a_ * a_ + dd * dd - b_ * b_) / (2 * a_ * dd)))
    bd = A + nh * (a_ * ca) + w * (a_ * math.sqrt(max(0.0, 1 - ca * ca)))
    d1 = (bd - A).normalized()
    d2 = (T - bd).normalized()
    nd = d1.cross(d2).normalized()
    r1 = frame(d1, nd) @ frame(u1, ns).transposed()
    r2 = r1.transposed() @ frame(d2, nd) @ frame(u2, ns).transposed()
    return r1, r2, bd


MD = {}
for mk, (at_b, needle, elbow) in MODES.items():
    at = G(at_b)
    ct = at - RPM[mk] @ (H - C)  # (the plate's pivot C for the pins there)
    pre = ct + Vector((0.0, 0.0, needle))
    k = (ct - A).length / math.sqrt(l1 * l1 + l2 * l2 - 2 * l1 * l2 * math.cos(math.radians(elbow)))
    r1, r2, bd = solve(pre, k * l1, k * l2)
    MD[mk] = {"at": at, "ct": ct, "pre": pre, "k": k, "la": k * l1, "lb": k * l2, "q1": r1, "q2": r2, "plate": RPM[mk],
              "ext1": [0.0, (k - 1) * l1 / 2, (k - 1) * l1], "ext2": [0.0, (k - 1) * l2 / 2, (k - 1) * l2]}
    print("JP gun arm %s: K %.3f reach lined up %.3f, in %.3f (max %.3f), elbow lined up at %s" % (
        mk, k, (pre - A).length, (ct - A).length, k * (l1 + l2), tuple(round(x, 2) for x in bd)))
K = max(m["k"] for m in MD.values())

# --- the parts --------------------------------------------------------------------------------------------------------------
PARTS = {}  # part -> (pivot, [(points about the pivot, colour)])


def put(part, pivot, faces, basis=None):
    lst = PARTS.setdefault(part, (pivot, []))[1]
    for pts, col in faces:
        q = [p - pivot for p in pts]
        if basis is not None:
            q = [basis @ p for p in q]
        lst.append((q, col))


# the sword pylon
put("swbase", P1, sum((piece_faces(n) for n in ["Cube.160"]), []))
put("swlink", P1, sum((piece_faces(n) for n in ["Cube.167", "Cube.169", "Cube.168"]), []))
put("swplate", P2, sum((piece_faces("Cube.%d" % n) for n in [165, 156, 157, 161, 162, 158, 159, 163, 164]), []))

# the gun arm: the bracket, the links' stages, the plate; the jaws and the gun in the yoke's frame (about H, basis YOKE: its -z the bore)
put("gabase", A, sum((piece_faces(n) for n in ["Cube.238", "Cube.242", "Cube.243"]), []))
# link 1: twin three-stage bars either side of the bracket (x +- BAR_X), A to B; stowed nested, the inner's end on B
BAR_X = 0.24
ST1 = [(-0.10, 0.80, 0.085, 0.26, "dk"), (0.0, 0.86, 0.062, 0.19, "fr"), (0.10, 0.95, 0.045, 0.13, "groove")]  # (start, end along u1, thick, deep)
n1 = Vector((1, 0, 0))  # (the hinge pins: across the back)
EXT1 = [0.0, (K - 1) * l1 / 2, (K - 1) * l1]  # (the longest reach's: the stages built to it)
for si, (s0, s1, t, h, col) in enumerate(ST1):
    fs = []
    for sx in (-1.0, 1.0):
        off = n1 * (sx * BAR_X)
        fs += [(f, col) for f in outward(bar(A + u1 * s0 + off, A + u1 * s1 + off, t, h, n1))]
        if si == 0:  # (the boss on A, the hinge's own)
            fs += [(f, "dk") for f in outward(disc(A + off, n1, 0.2, t + 0.03))]
            fs += [(f, "fr") for f in outward(disc(A + off * 1.18, n1, 0.09, 0.05))]
        if si == 2:  # (the clevis on B: its cheeks round the joint 245)
            fs += [(f, "dk") for f in outward(disc(Bj + off, n1, 0.18, t + 0.03))]
            fs += [(f, "fr") for f in outward(disc(Bj + off * 1.2, n1, 0.08, 0.05))]
    if si == 2:  # (the elbow's bolt: through both cheeks and the joint 245 between them, nothing floating; the Developer 2026-11-11)
        fs += [(f, "fr") for f in outward(disc(Bj, n1, 0.075, 2 * BAR_X + 0.16, 10))]
    if si == 0:  # (the root's bolt: through both bars' bosses and the bracket)
        fs += [(f, "fr") for f in outward(disc(A, n1, 0.08, 2 * BAR_X * 1.18 + 0.1, 10))]
    if si == 0:  # (a cross-tie between the outer bars, by A: one piece, as the reference's fork)
        fs += [(f, "dk") for f in outward(bar(A + u1 * 0.45 - n1 * BAR_X, A + u1 * 0.45 + n1 * BAR_X, 0.12, 0.16, u1))]
    put("galink1" + "omi"[si], A, fs)
# link 2: the Jian's rods and joint 245 (the outer stage), and two inner stages: the rods thinner and a little shorter
rods = ["Cube.241", "Cube.244", "Cube.246"]
put("galink2o", Bj, sum((piece_faces(n) for n in rods + ["Cube.245"]), []))
for si, (kx, kl, col) in enumerate([(0.72, 0.88, "fr"), (0.5, 0.8, "groove")]):
    fs = []
    for n in rods:
        mid = box_mid(n)
        for pts, c0 in piece_faces(n):
            q = []
            for p in pts:
                r = p - mid
                al = r.dot(u2)
                perp = r - u2 * al
                q.append(mid + u2 * (al * kl) + perp * kx)
            fs.append((q, col))
    put("galink2" + "mi"[si], Bj, fs)
EXT2 = [0.0, (K - 1) * l2 / 2, (K - 1) * l2]
put("gaplate", C, sum((piece_faces(n) for n in ["Cube.247", "Cube.237", "Cube.233", "Cube.234"]), []))
# (the jaws in the yoke's frame, about H: they turn with the gun as it lays on the aim, so it stays seated in them (the Developer
# 2026-11-11: "when rotating the gun, make sure it stays seated in its gun clamp on the arm"))
YI = YOKE.transposed()
put("gajaw", H, sum((piece_faces(n) for n in ["Cube.235", "Cube.236", "Cube.239", "Cube.240"]), []), YI)
# (the Jian's own gun (227, 228, 230-232) not built: the 87-P rides the yoke, MechV3.pylon_gun "t87")

# --- the Type-79 on the sword pylon's plate: stowed, hilt up, its blade down through the clamps (spine back, edge forward) ------
SWORD_SCALE = 1.25  # (MechV3.sword_scale)
before = set(bpy.data.objects)
bpy.ops.import_scene.gltf(filepath=os.path.join(ROOT, "assets", "tsf", "v3", "v3_type79.glb"))
sw_objs = [o for o in bpy.data.objects if o not in before and o.type == "MESH"]
sw_pts = [Vector((v.x, v.z, -v.y)) for o in sw_objs for v in [o.matrix_world @ vv.co for vv in o.data.vertices]]  # (its own Godot frame)
for o in [o for o in bpy.data.objects if o not in before]:
    bpy.data.objects.remove(o)
CLAMP = (box_mid("Cube.156") + box_mid("Cube.161") + box_mid("Cube.157") + box_mid("Cube.162")) / 4  # (between the clamp plates)
JGRIP = G(Vector((-1.08, 3.47, 20.2)))  # (the Jian sword's grip, its middle: its guard ~18.3, its pommel 21.9, Blender z)
s_cl = (JGRIP.y - CLAMP.y) / SWORD_SCALE  # (how far down the sword the clamps hold it)
band = [p for p in sw_pts if abs(p.y - s_cl) < 0.15]
zc = (min(p.z for p in band) + max(p.z for p in band)) / 2 if band else 0.0
# (columns x, y, z: y down the blade, z (away from the edge) toward the back plate: the edge out, so presented over the shoulder
# it's up, as the Jian's own (the Developer 2026-11-11: "the sword is mounted on backwards"))
SW_BASIS = Matrix(((1, 0, 0), (0, -1, 0), (0, 0, -1))).transposed()
SW_POS = Vector((CLAMP.x, JGRIP.y, CLAMP.z + SWORD_SCALE * zc))
# (the Developer 2026-11-11: "rotate the sword ... to make it a 90 degree angle to the ground approx, the spine of the sword parallel
# in the clamp bar and then lower it cos it sits too high": the Type-79's blade curves, its spine through the clamps ~13 degrees off
# its grip's line; turned that much about the clamps' hold so the spine stands upright along the clamp bar, then slid SW_DROP down
# through them)
SW_TILT = float(os.environ.get("JP_SW_TILT", "13.0"))
SW_DROP = float(os.environ.get("JP_SW_DROP", "1.0"))
_swr = Matrix.Rotation(math.radians(-SW_TILT), 3, "X")
_swc = Vector((0.0, s_cl, zc))
SW_POS = SW_POS + SW_BASIS @ ((_swc - _swr @ _swc) * SWORD_SCALE) - Vector((0.0, SW_DROP, 0.0))
SW_BASIS = SW_BASIS @ _swr
print("JP sword: clamps %.2f m down the sword, the blade's middle there z %.2f; grip middle at %s" % (s_cl, zc, tuple(round(x, 3) for x in SW_POS)))

# --- build the objects (both sides of both kinds) and export ----------------------------------------------------------------
for nm in [o.name for o in bpy.data.objects if not o.name.startswith("f4~")]:  # (the Jian's import gone: only the F-4 and the parts)
    bpy.data.objects.remove(bpy.data.objects[nm])
made = []
tris = {}
# (the materials as the F-4 body's (MechV3.MAT_KINDS "f4"): the plates and brackets painted armour ("dk", the navy composite), the
# moving mechanism bare frame metal ("fr"): the sword pylon's hinge link, the gun arm's link-1 bars and their clevis, the jaws.
# The Jian's own pieces came in nearly all "dk", flat navy in game.)
# (the gun's clamp white, the armour's light: the Developer 2026-11-11, "note the white of the gun clamp on the top of the type 87")
RECOLOUR = {"swlink": {"dk": "fr"}, "galink1o": {"dk": "fr"}, "galink1i": {"dk": "fr"}, "gajaw": {"dk": "lt", "fr": "lt"}}
for part, (pivot, faces) in PARTS.items():
    native = "r" if part.startswith("sw") else "l"
    for side in ("l", "r"):
        mir = side != native
        by_col = {}
        for pts, col in faces:
            q = [Vector((-p.x, p.y, p.z)) if mir else p for p in pts]
            if mir:
                q = q[::-1]
            by_col.setdefault(RECOLOUR.get(part, {}).get(col, col), []).append(q)
        for col, fl in by_col.items():
            verts, fs = [], []
            for f in fl:
                fs.append(list(range(len(verts), len(verts) + len(f))))
                verts.extend(f)
            me = bpy.data.meshes.new("%s%s_%s" % (part, side, col))
            me.from_pydata([(v.x, -v.z, v.y) for v in verts], [], fs)
            me.update()
            bm = bmesh.new()
            bm.from_mesh(me)
            bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
            bm.to_mesh(me)
            bm.free()
            ob = bpy.data.objects.new(me.name, me)
            bpy.context.scene.collection.objects.link(ob)
            made.append(ob)
            tris[part] = tris.get(part, 0) + sum(len(p.vertices) - 2 for p in me.polygons) * (1 if side == native else 0)
print("JP tris (one side each):", tris, "sword pylon %d, gun arm %d" % (
    sum(v for k, v in tris.items() if k.startswith("sw")), sum(v for k, v in tris.items() if k.startswith("ga"))))

# --- the bake (the Developer 2026-11-11, "give pylons appropriate graphic works": as finished as the body) --------------------
# As f4_game_export.py's for the body: R ambient occlusion (PB_AO m) times a short cavity occlusion (PB_CAVITY m), G the worn
# plate edges (a bevel's normal against the face's, dropped deep in a crease), B 0 (no panel lines). Each part baked alone, about
# its own pivot (the parts move against each other: a telescoping stage stowed inside its sleeve must not bake dark), the native
# side only, unwrapped into one atlas; the mirrored side's faces take its twin's UVs (the same bake, mirrored). Out:
# assets/tsf/f4/f4_pylons_bake.png; the glb's UVs carry u + 2 (mech.gdshader: UV.x >= 2 reads bake2_tex, MechV3.ASSETS "f4"
# "bake2"), so the pylons share the body's material. JP_BAKE=0: none (quick, the UVs left out).
PB = os.environ.get("JP_BAKE", "1") != "0"
PB_RES = int(os.environ.get("JP_BAKE_RES", "1024"))
PB_SAMPLES = int(os.environ.get("JP_BAKE_SAMPLES", "64"))
PB_AO = 0.45  # (the pieces are small: a reach of the body's 1.2 m saw the next piece over as a wall)
PB_CAVITY = 0.04
PB_BEVEL = 0.02  # (the bars are 4-9 cm thick: the body's 6 cm radius took the whole bar for an edge)
PB_UOFF = 2.0


def bake_pylons():
    from mathutils.kdtree import KDTree
    sc = bpy.context.scene
    nat = [o for o in made if o.name.split("_")[0][-1] == ("r" if o.name.startswith("sw") else "l")]
    mir = [o for o in made if o not in nat]
    bpy.ops.object.select_all(action="DESELECT")
    for o in nat:
        o.select_set(True)
    bpy.context.view_layer.objects.active = nat[0]
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(60.0), island_margin=0.006, area_weight=0.0, scale_to_bounds=False)
    bpy.ops.uv.pack_islands(rotate=True, margin=0.006)
    bpy.ops.object.mode_set(mode="OBJECT")
    img = bpy.data.images.new("f4_pylons_bake", PB_RES, PB_RES, alpha=False, float_buffer=False)
    img.generated_color = (1.0, 0.0, 0.0, 1.0)
    img.colorspace_settings.name = "Non-Color"
    mat = bpy.data.materials.new("f4_pylons_bake")
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()

    def nd(kind, **kw):
        n = nt.nodes.new(kind)
        for k, v in kw.items():
            setattr(n, k, v)
        return n

    out = nd("ShaderNodeOutputMaterial")
    emi = nd("ShaderNodeEmission")
    ao = nd("ShaderNodeAmbientOcclusion", samples=16)
    ao.inputs["Distance"].default_value = PB_AO
    ao2 = nd("ShaderNodeAmbientOcclusion", samples=16)
    ao2.inputs["Distance"].default_value = PB_CAVITY
    ao_r = nd("ShaderNodeMath", operation="MULTIPLY")
    nt.links.new(ao.outputs["AO"], ao_r.inputs[0])
    nt.links.new(ao2.outputs["AO"], ao_r.inputs[1])
    bev = nd("ShaderNodeBevel", samples=8)
    bev.inputs["Radius"].default_value = PB_BEVEL
    geo = nd("ShaderNodeNewGeometry")
    dot = nd("ShaderNodeVectorMath", operation="DOT_PRODUCT")
    nt.links.new(bev.outputs["Normal"], dot.inputs[0])
    nt.links.new(geo.outputs["Normal"], dot.inputs[1])
    edge = nd("ShaderNodeMapRange")
    edge.inputs["From Min"].default_value = 0.97
    edge.inputs["From Max"].default_value = 0.88
    nt.links.new(dot.outputs["Value"], edge.inputs["Value"])
    convex = nd("ShaderNodeMapRange", interpolation_type="SMOOTHSTEP")
    convex.inputs["From Min"].default_value = 0.3
    convex.inputs["From Max"].default_value = 0.55
    nt.links.new(ao2.outputs["AO"], convex.inputs["Value"])
    ridge = nd("ShaderNodeMath", operation="MULTIPLY")
    nt.links.new(edge.outputs["Result"], ridge.inputs[0])
    nt.links.new(convex.outputs["Result"], ridge.inputs[1])
    comb = nd("ShaderNodeCombineColor")
    nt.links.new(ao_r.outputs["Value"], comb.inputs["Red"])
    nt.links.new(ridge.outputs["Value"], comb.inputs["Green"])
    comb.inputs["Blue"].default_value = 0.0
    nt.links.new(comb.outputs["Color"], emi.inputs["Color"])
    nt.links.new(emi.outputs["Emission"], out.inputs["Surface"])
    tex = nd("ShaderNodeTexImage")
    tex.image = img
    nt.nodes.active = tex
    for o in nat:
        o.data.materials.clear()
        o.data.materials.append(mat)
    sc.render.engine = "CYCLES"
    sc.cycles.samples = PB_SAMPLES
    sc.cycles.device = "CPU"
    sc.render.bake.margin = 4
    hidden = {o: o.hide_render for o in bpy.data.objects}
    by_part = {}
    for o in nat:
        by_part.setdefault(o.name.split("_")[0], []).append(o)
    first = True
    for part, its in by_part.items():
        for o in bpy.data.objects:
            o.hide_render = o not in its
        bpy.ops.object.select_all(action="DESELECT")
        for o in its:
            o.select_set(True)
        bpy.context.view_layer.objects.active = its[0]
        bpy.ops.object.bake(type="EMIT", use_clear=first, margin=4)
        first = False
        print("JP BAKE: %s (%d objects)" % (part, len(its)))
    for o, h in hidden.items():
        o.hide_render = h
    for o in nat:
        o.data.materials.clear()
    # (the gaps between the islands filled from their edges outward, so the mip levels at range don't pull the small pieces dark)
    import numpy as np
    px = np.array(img.pixels[:], dtype=np.float32).reshape(PB_RES, PB_RES, 4)
    got = (px[:, :, 0] + px[:, :, 1]) > 0.0
    for _ in range(PB_RES):
        if got.all():
            break
        acc = np.zeros_like(px[:, :, :3])
        cnt = np.zeros(got.shape, dtype=np.float32)
        for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            g = np.roll(got, (dy, dx), (0, 1))
            acc += np.roll(px[:, :, :3], (dy, dx), (0, 1)) * g[:, :, None]
            cnt += g
        new = (~got) & (cnt > 0)
        px[new, :3] = acc[new] / cnt[new][:, None]
        got |= new
    px[:, :, 3] = 1.0
    img.pixels[:] = px.ravel()
    img.filepath_raw = os.path.join(OUT, "f4_pylons_bake.png")
    img.file_format = "PNG"
    img.save()
    print("JP BAKE:", img.filepath_raw)
    # the native side's UVs shifted into the second bake's range; the mirrored side's from its twin (x mirrored)
    import bmesh as _bm
    twins = {}
    for o in nat:
        b = _bm.new()
        b.from_mesh(o.data)
        uv = b.loops.layers.uv.active
        for l in (lp for f in b.faces for lp in f.loops):
            l[uv].uv.x += PB_UOFF
        b.to_mesh(o.data)
        b.faces.ensure_lookup_table()
        kd = KDTree(len(b.faces))
        for f in b.faces:
            kd.insert(f.calc_center_median(), f.index)
        kd.balance()
        twins[o.name.split("_")[0][:-1] + "_" + o.name.split("_", 1)[1]] = (b, kd, uv)
    worst = 0.0
    for o in mir:
        b, kd, wuv = twins[o.name.split("_")[0][:-1] + "_" + o.name.split("_", 1)[1]]
        m = _bm.new()
        m.from_mesh(o.data)
        ouv = m.loops.layers.uv.verify()
        for f in m.faces:
            c = f.calc_center_median()
            co, fi, dist = kd.find(Vector((-c.x, c.y, c.z)))
            worst = max(worst, dist)
            tw = b.faces[fi]
            for lo in f.loops:
                p = Vector((-lo.vert.co.x, lo.vert.co.y, lo.vert.co.z))
                lo[ouv].uv = min(tw.loops, key=lambda lw: (lw.vert.co - p).length_squared)[wuv].uv
        m.to_mesh(o.data)
        m.free()
    for b, _, _ in twins.values():
        b.free()
    print("JP BAKE: mirrored UVs copied (worst face match %.5f m)" % worst)


if PB:
    bake_pylons()

for o in bpy.data.objects:
    o.select_set(o in made)
bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, "f4_pylons.glb"), export_format="GLB", use_selection=True, export_apply=True,
                          export_normals=True, export_materials="NONE")


def v3(v):
    return [round(v.x, 4), round(v.y, 4), round(v.z, 4)]


def q4(m):
    q = m.to_quaternion()
    return [round(q.x, 6), round(q.y, 6), round(q.z, 6), round(q.w, 6)]  # (Godot's Quaternion(x, y, z, w))


data = {
    "about": "tools/blender/f4_jian_pylons.py: the F-4's Jian 8 pylons. Godot torso frame, each kind on its native side (sword +x, gun -x); "
             "the game mirrors x for the other side.",
    "sword": {"side": 1, "p1": v3(P1), "p2": v3(P2), "deploy_deg": -90.0, "sword_pos": v3(SW_POS - P2),
              "sword_basis": [v3(SW_BASIS.col[0]), v3(SW_BASIS.col[1]), v3(SW_BASIS.col[2])]},
    "gun": {"side": -1, "a": v3(A), "b": v3(Bj), "c": v3(C), "h": v3(H), "u1": v3(u1), "u2": v3(u2), "l1": round(l1, 4),
            "l2": round(l2, 4), "plate": q4(RP), "yoke": q4(YOKE), "ns": v3(ns), "hint": v3(HINT), "needle_at": NEEDLE_AT},
    "modes": {mk: {"ct": v3(m["ct"]), "pre": v3(m["pre"]), "gun_at": v3(m["at"]), "k": round(m["k"], 4), "la": round(m["la"], 4),
                   "lb": round(m["lb"], 4), "ext1": [round(x, 4) for x in m["ext1"]], "ext2": [round(x, 4) for x in m["ext2"]],
                   "plate": q4(m["plate"])}
              for mk, m in MD.items()},
    "over": {"step": OVER_STEP, "ext": OVER_EXT, "yaw": list(OVER_YAW)},
}
with open(os.path.join(OUT, "f4_pylons.json"), "w", encoding="utf-8") as fh:
    json.dump(data, fh, indent=1)
print("JP wrote", os.path.join(OUT, "f4_pylons.glb"), "and f4_pylons.json")

# --- check renders on the F-4: the game's own posing, in Python ---------------------------------------------------------------
if RENDER:
    os.makedirs(RENDER, exist_ok=True)
    for o in made:
        o.hide_render = True
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_WORKBENCH"
    sc.display.shading.color_type = "MATERIAL"
    sc.display.shading.show_cavity = True
    sc.render.resolution_x, sc.render.resolution_y = 640, 800
    sc.world = bpy.data.worlds.new("w")
    sc.world.color = (0.6, 0.6, 0.62)
    MAT = {}
    for k, c in {"dk": (0.25, 0.3, 0.33), "lt": (0.75, 0.75, 0.72), "fr": (0.12, 0.12, 0.13), "groove": (0.4, 0.4, 0.42),
                 "red": (0.8, 0.15, 0.1), "glow": (0.2, 0.9, 0.95), "intake": (0.1, 0.1, 0.1), "sword": (0.85, 0.35, 0.35),
                 "pyl": (0.2, 0.85, 0.9), "gun": (0.85, 0.35, 0.35)}.items():
        m = bpy.data.materials.new("jp_" + k)
        m.diffuse_color = (*c, 1)
        MAT[k] = m
    for o in F4_OBJS:
        if o.type == "MESH":
            o.data.materials.clear()
            o.data.materials.append(MAT["dk"])
            o.hide_render = False
    pose_objs = []

    def T(rot, pos):
        m = rot.to_4x4()
        m.translation = pos
        return m

    def mirror_m(m):
        Mx = Matrix.Diagonal((-1, 1, 1, 1))
        return Mx @ m @ Mx

    def show(part, side, xf):
        """Part (native data) at the torso-frame transform xf (4x4); side: mirrored if not native."""
        native = "r" if part.startswith("sw") else "l"
        pivot, faces = PARTS[part]
        mir = side != native
        for col in sorted({c for _, c in faces}):
            verts, fs = [], []
            for pts, c in faces:
                if c != col:
                    continue
                q = [Vector((-p.x, p.y, p.z)) if mir else p for p in pts]
                fs.append(list(range(len(verts), len(verts) + len(q))))
                verts.extend(B_(xf @ p) for p in q)
            me = bpy.data.meshes.new("pv")
            me.from_pydata(verts, [], fs)
            me.materials.append(MAT["pyl"] if col != "red" else MAT["red"])  # (the check: pylon cyan, gun red)
            ob = bpy.data.objects.new("pv", me)
            sc.collection.objects.link(ob)
            pose_objs.append(ob)

    # the hand Type 87 (v3_type87.glb at its 0.62, in the yoke at JIAN_GUN_AT), for the checks
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.join(ROOT, "assets", "tsf", "v3", "v3_type87.glb"))
    P87 = []
    for o in [o for o in bpy.data.objects if o not in before]:
        if o.type == "MESH":
            P87 += [[Vector((w.x, w.z, -w.y)) * 0.62 + JIAN_GUN_AT for w in [o.matrix_world @ o.data.vertices[i].co for i in p.vertices]]
                    for p in o.data.polygons]
        bpy.data.objects.remove(o)

    def show_gun(xf, mx):
        me = bpy.data.meshes.new("g87")
        vv, ff = [], []
        for f in P87:
            ff.append(list(range(len(vv), len(vv) + len(f))))
            vv.extend(B_(mx(xf) @ p) for p in f)
        me.from_pydata(vv, [], ff)
        me.materials.append(MAT["gun"])
        ob = bpy.data.objects.new("g87", me)
        sc.collection.objects.link(ob)
        pose_objs.append(ob)

    def ss(a, b, x):
        t = max(0.0, min(1.0, (x - a) / (b - a)))
        return t * t * (3 - 2 * t)

    def pose(sword_f, gun_f, sides):
        for o in pose_objs:
            bpy.data.objects.remove(o)
        pose_objs.clear()
        for i, kind in enumerate(sides):
            s = "l" if i == 0 else "r"
            sg = -1.0 if i == 0 else 1.0
            mx = (lambda m: m) if (kind == "sword" and sg == 1.0) or (kind != "sword" and sg == -1.0) else mirror_m
            if kind == "sword":
                link = T(Matrix.Rotation(math.radians(-90.0 * sword_f), 3, "X"), P1)
                show("swbase", s, mx(T(Matrix.Identity(3), P1)))
                show("swlink", s, mx(link))
                plate = link @ T(Matrix.Identity(3), P2 - P1)
                show("swplate", s, mx(plate))
                # the Type-79 as a slab along its blade (the check only)
                sxf = mx(plate @ T(SW_BASIS * SWORD_SCALE, SW_POS - P2))
                me = bpy.data.meshes.new("sw")
                fl = outward(bar(Vector((0, -1.6, 0)), Vector((0, 9.0, 0)), 0.15, 0.7, Vector((0, 0, 1))))
                vv, ff = [], []
                for f in fl:
                    ff.append(list(range(len(vv), len(vv) + len(f))))
                    vv.extend(B_(sxf @ p) for p in f)
                me.from_pydata(vv, [], ff)
                me.materials.append(MAT["sword"])
                ob = bpy.data.objects.new("sw", me)
                sc.collection.objects.link(ob)
                pose_objs.append(ob)
            else:  # (MechV3._pose_jian_arm's beats)
                M = MD[kind]
                EXT1, EXT2 = M["ext1"], M["ext2"]
                e_rot = ss(0.0, NEEDLE_AT, gun_f)
                e = ss(0.12, NEEDLE_AT, gun_f)
                e_pl = ss(0.2, NEEDLE_AT, gun_f)
                e_n = ss(NEEDLE_AT, 1.0, gun_f)
                if kind == "over":
                    e1 = ss(0.0, OVER_STEP, gun_f)
                    e = ss(OVER_STEP, OVER_EXT, gun_f)
                    ey = ss(OVER_YAW[0], OVER_YAW[1], gun_f)
                    step = Matrix.Rotation(math.radians(-90.0 * e1), 3, "X")
                    es = ss(OVER_SETTLE, 1.0, gun_f)
                    if es > 0.0:
                        q1, q2, _ = solve((M["ct"] + OVER_HIGH).lerp(M["ct"], es), M["la"], M["lb"])
                    else:
                        q1h, q2h, _ = solve(M["ct"] + OVER_HIGH, M["la"], M["lb"])
                        q1 = step.to_quaternion().slerp(q1h.to_quaternion(), e).to_matrix()
                        q2 = Quaternion().slerp(q2h.to_quaternion(), e).to_matrix()
                    pw_over = Matrix.Rotation(math.radians(-180.0 * ey), 3, "Y") @ step
                elif e_n > 0.0:
                    q1, q2, _ = solve(M["pre"].lerp(M["ct"], e_n), M["la"], M["lb"])
                else:
                    q1 = Quaternion().slerp(M["q1"].to_quaternion(), e_rot).to_matrix()
                    q2 = Quaternion().slerp(M["q2"].to_quaternion(), e_rot).to_matrix()
                L1 = T(q1, A)
                show("gabase", s, mx(T(Matrix.Identity(3), A)))
                for si, nm in enumerate(["galink1o", "galink1m", "galink1i"]):
                    show(nm, s, mx(L1 @ T(Matrix.Identity(3), u1 * EXT1[si] * e)))
                L2 = L1 @ T(Matrix.Identity(3), u1 * EXT1[2] * e) @ T(q2, Bj - A)
                for si, nm in enumerate(["galink2o", "galink2m", "galink2i"]):
                    show(nm, s, mx(L2 @ T(Matrix.Identity(3), u2 * EXT2[si] * e)))
                pw = pw_over if kind == "over" else Quaternion().slerp(RP.to_quaternion(), e_pl).to_matrix()
                l2w = (q1 @ q2)
                PL = L2 @ T(Matrix.Identity(3), u2 * EXT2[2] * e) @ T(l2w.transposed() @ pw, C - Bj)
                show("gaplate", s, mx(PL))
                Y = PL @ T(YOKE, H - C)
                show("gajaw", s, mx(Y))
                show_gun(Y, mx)
        bpy.context.view_layer.update()

    cd = bpy.data.cameras.new("c")
    cd.type = "ORTHO"
    cd.ortho_scale = 11
    cam = bpy.data.objects.new("c", cd)
    sc.collection.objects.link(cam)
    sc.camera = cam
    VIEWS = {"side": ((40, 0, 14.5), (90, 0, 90)), "rear": ((28, 28, 16), (82, 0, 135)), "front": ((24, -30, 16), (82, 0, 39)),
             "back": ((0, 40, 14.5), (90, 0, 180)), "top": ((0, 0, 45), (0, 0, 180))}
    SHOTS = [("stowed", 0.0, 0.0, ["fwd", "sword"]), ("swing", 0.5, 0.3, ["fwd", "sword"]), ("lined", 1.0, NEEDLE_AT, ["fwd", "sword"]),
             ("needle", 1.0, 0.78, ["fwd", "sword"]), ("out", 1.0, 1.0, ["fwd", "sword"]), ("guns", 0.0, 1.0, ["fwd", "fwd"]),
             ("over0", 0.0, 0.35, ["over", "over"]), ("overh", 0.0, 0.65, ["over", "over"]), ("overm", 0.0, 0.75, ["over", "over"]),
             ("over1", 0.0, 1.0, ["over", "over"])]
    only = os.environ.get("JP_SHOTS", "")
    for tag, sf, gf, sides in SHOTS:
        if only and tag not in only.split(","):
            continue
        pose(sf, gf, sides)
        for vn, (loc, rr) in VIEWS.items():
            if tag in ("guns", "over0", "overh", "overm", "over1", "swing", "needle") and vn not in ("front", "rear", "side"):
                continue
            cam.location = loc
            cam.rotation_euler = [math.radians(x) for x in rr]
            sc.render.filepath = os.path.join(RENDER, "%s_%s.png" % (tag, vn))
            bpy.ops.render.render(write_still=True)
