"""The F-4 fan model by EXcaliburK117 (free to use with credit: CREDITS.txt) exported for the game as the TSF style "f4" (the
Developer 2026-11-10: "can i play it, gimme a test scene ... under debug scenes"). Read from the rig tools/blender/f4_excalibur_rig.py
saves (rest pose, the legs already brought in): each part goes onto the game's own node for it, MechModel's convention ("<part>_<colour>"
objects, every part's vertices about its own joint, Godot's axes), the limbs turned so they hang straight down from their joints as the
game's skeleton does (the legs keep a splay, RIG_F4's "splay"). The jump units ride the hips for now (no gimbal yet).

Run: blender -b <rig blend> -P tools/blender/f4_game_export.py
Out: assets/tsf/<model>/<model>_torso.glb, <model>_jump.glb (empty: the units are in the torso file), and the joint table printed for
MechModel.RIG_<MODEL>. The model is the rig's own ("f4_excalibur_rig" the F-4, "j16_excalibur_rig" the J-16: f4_excalibur_rig.py MODELS).
"""
import json
import math
import os

import bpy
from mathutils import Matrix, Quaternion, Vector

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
rig = next(o for o in bpy.data.objects if o.type == "ARMATURE" and o.name.endswith("_excalibur_rig"))
MODEL = rig.name.split("_")[0]
OUT = os.path.join(ROOT, "assets", "tsf", MODEL)
os.makedirs(OUT, exist_ok=True)
SPLAY = 8.0  # degrees each leg stands out at the hip (RIG_F4 "splay")
SOLE = {"f4": 0.11, "j16": 0.09, "j16f": 0.09, "f16": 0.0, "f15": 0.0, "t94": 0.04}[MODEL]  # the model's soles' height
rig.animation_data.action = None
for pb in rig.pose.bones:
    pb.rotation_mode = "QUATERNION"
    pb.location, pb.rotation_quaternion = Vector(), Quaternion()
bpy.context.view_layer.update()
BN = rig.data.bones


def H(n):
    return BN[n].head_local.copy()


def G(v):
    """The model's frame (faces -Y, Z up) to Godot's (faces -Z, Y up), turned to face the same way: (x, y, z) -> (-x, z, y)."""
    return Vector((-v.x, v.z, v.y))


DOWN = Vector((0, -1, 0))


def splay_rot(side):
    # (a left leg, -x in Godot, leans out to -x: about z by -SPLAY)
    return Matrix.Rotation(math.radians(SPLAY if side == "r" else -SPLAY), 3, "Z")


def align(d, target):
    return d.normalized().rotation_difference(target.normalized()).to_matrix()


GM = Matrix(((-1, 0, 0), (0, 0, 1), (0, 1, 0)))  # (G as a matrix)


def _box_axes(bone):
    """The bone's biggest part's box: its biggest face's normal, then the biggest face's at right angles to it (rest pose)."""
    o = max((o for o in bpy.data.objects if o.type == "MESH" and o.parent_bone == bone), key=lambda o: max(p.area for p in o.data.polygons))
    m3 = o.matrix_world.to_3x3()
    fs = sorted(((m3 @ p.normal).normalized() for p in sorted(o.data.polygons, key=lambda p: -p.area)), key=lambda n: 0)
    a = fs[0]
    b = next(n for n in fs if abs(n.dot(a)) < 0.3)
    b = (b - a * b.dot(a)).normalized()
    return a, b


def box_turn(hand, fore):
    """The turn (the model's frame, about the wrist) that lays the hand's box square on the forearm's."""
    ha, hb = _box_axes(hand)
    fa, fb = _box_axes(fore)
    pairs = []
    for f in (fa, fb):  # (each of the forearm's axes to the hand's nearest, the same way)
        h = max((ha, hb, ha.cross(hb)), key=lambda v: abs(v.dot(f)))
        pairs.append((h if h.dot(f) > 0 else -h, f))
    (h1, f1), (h2, f2) = pairs
    h2 = (h2 - h1 * h2.dot(h1)).normalized()
    Hm = Matrix((h1, h2, h1.cross(h2))).transposed()
    Fm = Matrix((f1, f2, f1.cross(f2))).transposed()
    if Hm.determinant() * Fm.determinant() < 0:
        Fm = Matrix((f1, f2, -f1.cross(f2))).transposed()
    R = Fm @ Hm.transposed()
    print("F4HAND %s squared on %s: %.1f degrees" % (hand, fore, math.degrees(R.to_quaternion().angle)))
    return R


P = H("pelvis")
S0 = H("spine")
NK = H("head")
FR = {}  # part -> (origin in the model's frame, 3x3 applied after G)
FR["hips"] = (P, Matrix.Identity(3))
FR["torso"] = (S0, Matrix.Identity(3))
FR["head"] = (NK, Matrix.Identity(3))
for s, g in (("L", "l"), ("R", "r")):
    sh, el, wr = H("upper_arm." + s), H("forearm." + s), H("hand." + s)
    hp, kn, an = H("thigh." + s), H("shin." + s), H("foot." + s)
    FR["pad" + g] = (sh, Matrix.Identity(3))
    FR["arm" + g] = (sh, align(G(el - sh), DOWN))
    qf = align(G(wr - el), DOWN)
    FR["fore" + g] = (el, qf)
    # (the hand straightened onto the forearm, the Developer 2026-11-11: "the hand looks very tilted still, it needs straightening to be
    # more in line with the forearm", then his lines on the shot: the back of the hand's top edge square with the forearm cuff's. The
    # palm's box turned about the wrist onto the forearm armour's box: each one's two biggest faces at right angles, matched.)
    # (both tries rejected, the Developer 2026-11-11: "....no": the hand as modelled again until the line is agreed; HAND_TURN=box tries the
    # box match)
    qh = qf @ (GM @ box_turn("hand." + s, "forearm." + s) @ GM.transposed()) if os.environ.get("HAND_TURN") == "box" else qf
    FR["hand" + g] = (wr, qh)
    for _f in range(5):  # (each finger segment its own part, in the hand's frame: the game's finger skeleton, HANDS below)
        for _k in range(3):
            FR["fing%s%d%d" % (g, _f, _k)] = (wr, qh)
    Rs = splay_rot(g)
    FR["thigh" + g] = (hp, Rs.inverted() @ align(G(kn - hp), Rs @ DOWN))
    FR["shin" + g] = (kn, Rs.inverted() @ align(G(an - kn), Rs @ DOWN))
    FR["foot" + g] = (an, Matrix.Identity(3))
    FR["kguard" + g] = FR["shin" + g]  # (the F-15's knee guard, a part of its own in the shin's frame: KGUARD)
# the shoulder blocks (they ride the upper arms; the game puts them on the pauldron nodes): the F-4's, or the J-16's and its twin
BLOCK = {"Cube.022", "Cube.006"} if MODEL == "f4" else set()
if MODEL in ("j16", "j16f", "f16", "f15", "t94"):  # (the +X side's block parts named; the other side's, the parts on upper_arm.R with the same triangles)
    _bl = [bpy.data.objects[n] for n in {"j16": ["立方体.201"], "j16f": ["立方体.201"], "f16": ["Cube.001", "立方体.012", "柱体"], "f15": ["立方体.095", "立方体.094"], "t94": ["立方体.018", "立方体.017"]}[MODEL]]
    BLOCK = {b.name for b in _bl} | {o.name for o in bpy.data.objects if o.type == "MESH" and o.parent_bone == "upper_arm.R"
                                     and len(o.data.polygons) in {len(b.data.polygons) for b in _bl}}

# The jump units on the game's own unit nodes (the Developer 2026-11-10: "the jump units dont gimble at all ... they should gimble like
# the old kagerou", "the engine nozzle effect needs to line up with the engine"). The node turns about the unit's ball joint on its
# arm; standing, the game holds it turned (UNIT_STAND, read off the running game: its +z down, the exhaust) and the flames come out
# along its +z from MechModel.unit_nozzle. So each unit is laid in so its nozzle's own axis is that +z, and it stands as modelled.
import numpy as np
UNIT_STAND = {"l": Matrix(((0.997, 0.0, -0.082), (-0.082, 0.0, -0.997), (0.0, 1.0, 0.0))),
              "r": Matrix(((0.997, 0.0, 0.082), (0.082, 0.0, -0.997), (0.0, 1.0, 0.0)))}  # (columns: the node's x, y, z in the hips' frame)
NOZZLE = {}
for s_, g_ in (("L", "l"), ("R", "r")):
    # (the F-15's unit has no nozzle piece of its own: the unit's body, its long axis the exhaust's; tools/blender/f15_prep.py)
    noz = next(o for o in bpy.data.objects if o.type == "MESH" and o.parent_bone == "unit." + s_ and o.name.startswith(MODEL + "_unit0" if MODEL in ("f15", "t94") else "柱体"))
    pts = np.array([list(noz.matrix_world @ v.co) for v in noz.data.vertices])
    cen = pts.mean(axis=0)
    w, vec = np.linalg.eigh(np.cov((pts - cen).T))
    # (a nozzle is round: its axis is the one direction whose spread differs from the other two)
    k = int(np.argmax([abs(w[i] - np.mean([w[j] for j in range(3) if j != i])) for i in range(3)]))
    ax = Vector(vec[:, k])
    unit_c = Vector(np.array([list(o.matrix_world @ v.co) for o in bpy.data.objects if o.type == "MESH" and o.parent_bone == "unit." + s_
                              for v in o.data.vertices]).mean(axis=0))
    if ax.z > 0:  # (the exhaust points down out of the unit, as modelled)
        ax = -ax
    exit_pt = Vector(cen) + ax * float(max((Vector(p) - Vector(cen)).dot(ax) for p in pts))
    slot = None
    if MODEL in ("f15", "t94"):
        # (the F-15's nozzle (the Shiranui's too) is the slot between its unit's two flaps at the exhaust end, f15_prep.py dark_ends: the flame starts on
        # that pocket's floor, on its middle, not at the tail booms' tips 2 m further out: the Developer 2026-12-03)
        di = [m.name if m else "" for m in noz.data.materials].index("关节黑")
        fs = [f for f in noz.data.polygons if f.material_index == di and (noz.matrix_world @ f.center - Vector(cen)).dot(ax) > 0]
        slot = [noz.matrix_world @ noz.data.vertices[i].co for f in fs for i in f.vertices]
        mid = sum((noz.matrix_world @ f.center * f.area for f in fs), Vector()) / sum(f.area for f in fs)
        floor = min((p - mid).dot(ax) for p in slot)
        exit_pt = mid + ax * (floor + 0.15)
        # (and its intake, the slot at the other end: where the retro jets come out, MechV3.F15_RETRO)
        fi = [f for f in noz.data.polygons if f.material_index == di and (noz.matrix_world @ f.center - Vector(cen)).dot(ax) < 0]
        if MODEL == "t94":  # (the Shiranui's long tail puts its middle below both, and its upper flap's grooves are dark too: what lies 1.5 m and more above the nozzle's floor)
            fi = [f for f in noz.data.polygons if f.material_index == di and (noz.matrix_world @ f.center - mid).dot(ax) < floor - 1.5]
        iv = [noz.matrix_world @ noz.data.vertices[i].co for f in fi for i in f.vertices]
        imid = sum((noz.matrix_world @ f.center * f.area for f in fi), Vector()) / sum(f.area for f in fi)
        ifl = max((p - imid).dot(ax) for p in iv)
        ifloor = [p for p in iv if (p - imid).dot(ax) > ifl - 0.3]
        intake = (sum(ifloor, Vector()) / len(ifloor), iv)
    pivot = H("unit." + s_)
    B = UNIT_STAND[g_]
    q = G(ax).normalized().rotation_difference((B @ Vector((0, 0, 1))).normalized()).to_matrix()
    M = B.inverted() @ q
    # (the game has one nozzle place for both units, MechModel.unit_nozzle: the pivot slid along the unit's own x, along its arm,
    # till the nozzle sits on the unit's centre line)
    nl_ = M @ G(exit_pt - pivot)
    d_g = M.inverted() @ Vector((nl_.x, 0.0, 0.0))
    pivot = pivot + Vector((-d_g.x, d_g.z, d_g.y))  # (back from Godot's axes: G^-1 (x, y, z) = (-x, z, y))
    FR["unit" + g_] = (pivot, M)
    FR["uarm" + g_] = (H("unit_mount." + s_), Matrix.Identity(3))
    NOZZLE[g_] = (M @ G(exit_pt - pivot), pivot)
    if slot:
        il = [M @ G(p - pivot) for p in intake[1]]
        print("F4UNIT", g_, "intake floor in unit", tuple(round(x, 2) for x in M @ G(intake[0] - pivot)), "slot x %.2f..%.2f y %.2f..%.2f z %.2f..%.2f" % (min(p.x for p in il), max(p.x for p in il), min(p.y for p in il), max(p.y for p in il), min(p.z for p in il), max(p.z for p in il)))
        for z0 in (-3.5, -3.0, -2.5, -2.0):
            ring = [p for p in il if abs(p.z - z0) < 0.3]
            if ring:
                print("F4UNIT", g_, "  intake at z %.1f: y %.2f..%.2f x %.2f..%.2f" % (z0, min(p.y for p in ring), max(p.y for p in ring), min(p.x for p in ring), max(p.x for p in ring)))
        sl = [M @ G(p - pivot) for p in slot]
        print("F4UNIT", g_, "nozzle slot in unit: x %.2f..%.2f y %.2f..%.2f z %.2f..%.2f" % (min(p.x for p in sl), max(p.x for p in sl), min(p.y for p in sl), max(p.y for p in sl), min(p.z for p in sl), max(p.z for p in sl)))
    print("F4UNIT", g_, "nozzle tilt off the stand %.1f deg" % math.degrees(G(ax).angle(B @ Vector((0, 0, 1)))), "nozzle in unit", tuple(round(x, 3) for x in NOZZLE[g_][0]))


# THE F-15'S KNEE GUARDS (the Developer 2026-12-03: "try the variants you suggest for knee plate"): the long plate up the front of
# each thigh, hinged at the knee. A part of its own ("kguardl" / "kguardr", the shin's frame, about the knee) so the game can
# carry it with the shin (as his pivot has it), with the thigh, or part way between: MechModel.RIG_F15 "knee_guard".
# (the knee's own joint piece with it, the black housing that runs up behind the guard: carried apart, the guard half following
# the knee cut into it, the Developer 2026-12-03: "note the slight clipping so modify to prevent that"; together they keep the
# fit he modelled, the housing turning inside the thigh and the shin as a joint does)
# (the Shiranui's: its whole knee piece, the black joint, the kneecap and the cover behind, a link between the thigh's end and the shin's top)
KGUARD = {"f15": {"立方体.033", "立方体.091", "立方体.044", "立方体.090"}, "t94": {"立方体.026", "立方体.057"}}.get(MODEL, set())


def part_of(o):
    b = o.parent_bone
    side = "l" if b.endswith(".L") else "r"
    base = b.split(".")[0]
    if o.name in KGUARD:
        return "kguard" + side
    if base == "pelvis":
        return "hips"
    if base == "unit_mount":  # (the jump unit's arm, on its own node: it swings out on its ball joint at the machine)
        return "uarm" + side
    if base == "unit":  # (the jump unit itself on the game's unit node: it gimbals; its arm stays on the hips)
        return "unit" + side
    if base in ("spine", "clavicle"):
        return "torso"
    if base == "head":
        return "head"
    if base == "upper_arm":
        return ("pad" if o.name in BLOCK else "arm") + side
    if base == "forearm":
        return "fore" + side
    if base == "hand":
        return "hand" + side
    if base.startswith("finger"):  # ("finger<f>_<k>": the segment's own part, "fing<side><f><k>", posed by the game's skeleton)
        return "fing%s%s%s" % (side, base[6], base[8])
    if base in ("thigh", "shin"):
        return base + side
    if base in ("foot", "toe"):
        return "foot" + side
    return None


def colour_of(mat):
    n = mat.name if mat else ""
    if n.startswith("j16"):  # (the J-16's own base colour, "j16基础色")
        n = n[3:]
    if n.startswith("高光"):  # (the highlights: the F-4's cyan, the J-16's orange and red)
        return "glow"
    if n == "基础色":
        return "lt"
    if n.startswith("基础色"):
        return "dk"
    if n.startswith("关节黑"):
        return "fr"
    if n.startswith("高光青"):
        return "glow"
    if n.startswith("喷口"):
        return "intake"
    if n.startswith("金属色"):
        return "groove"
    if n.startswith("_bay"):  # (ACCESS's cut walls: the cockpit's room and the eject tunnel: dark worked metal, the frame tile)
        return "groove"
    if n.startswith("_c_"):  # (ACCESS's fittings: "_c_<colour key>")
        return n[3:]
    return "fr"  # (ACCESS's "_cutfr" too: the frame grey round the openings)


# ACCESS (the Developer 2026-11-11, from his paint-overs; docs/cockpit_access_eject_rescue.md): the F-4's cockpit access, as the
# Kagerou's (tools/blender/k89_torso.py "hatch" / "door") on MechModel's shared hatch and eject door.
#   BOARDING: the chest nose (Cube.002, the big prow) is part "hatch" (torso frame; MechModel's hatch_pivot carries it): its fastening
#   bolt (the slotted head in the round hole on its face) is part "hbolt" with a shank behind it, so it can back out of the hole; then
#   the nose slides forward and hinges up on its top back edge (RIG_F4 "hatch", "hatch_slide", "hatch_bolt"). Behind it the hull is
#   cut: the block's room (the bay's black) and its way out through the chest's face, the opening inside the nose's footprint
#   (hidden while it's shut), the block lowering in the room and then running out forward (RIG_F4 "block_out", "block_drop").
#   EJECT: the hexagonal plate on the back (立方体, between the two cyan lamps) and the hull behind it, cut on the same surface (shut
#   it's the same skin, no seam), are part "door" (RIG_F4 "door", MechModel.blow_back_panel); behind it the tunnel the block is rammed
#   out through (EjectPod: the 1.6 x 1.5 m block wider than the plate, so the hole is the block's: the cut takes the lamps with it).
# Every number is Godot's torso frame (x right, y up, -z ahead) from the spine's head; F4_ACCESS=0 builds the old one-piece hull.
ACCESS = MODEL == "f4" and os.environ.get("F4_ACCESS", "1") != "0"
PART_OF = {}  # object name -> part (ACCESS's split pieces)
NO_FLIP = set()  # (objects whose faces are known to point out: the inside-out test can't judge a lone disc)
BOLT_C = (0.371, 2.556)  # the bolt hole's axis (x, y), its face at z -2.824; the head's floor at -2.71
BOLT_R = 0.175
# THE NOSE PUSHED BACK (the Developer 2026-11-13, his paint-over: the prow "sticks out so much its basically impossible for the arms to
# move around it"): the nose's front (its face, the bolt in it, everything ahead of NOSE_FRONT_Z) moved NOSE_PUSH back towards the chest,
# its back where it was, its sides the shorter. F4_NOSE_PUSH=0 builds it as modelled (it stood 0.83 m off the chest, its face at -2.824).
# CHEST DEPTH VARIANTS (F4_CHEST): "hull" (the default, the Developer 2026-11-13: "keeping the hatch the same but reducing the general
# structures depth"): the nose as modelled, the hull's front taper (torso frame z HULL_ZA .. HULL_ZF, the band behind the nose) pressed
# HULL_TAKE shorter and everything ahead of it (the nose, its bolt, rails, fittings, the room's mouth, the pole) moved back with it
# (hull_squash; MechModel RIG_F4 "hatch" / "ladder" z are its CZ(-2.06) / CZ(-2.08)). "hatch" (tag variant-f4-chest-hatch-2026-11-13):
# the nose's face pushed back instead (NOSE_PUSH 0.5). "none": as modelled.
CHEST = os.environ.get("F4_CHEST", "hull") if MODEL == "f4" else "none"
NOSE_PUSH = float(os.environ.get("F4_NOSE_PUSH", "0.5")) if CHEST == "hatch" else 0.0
HULL_ZA, HULL_ZF = -0.8, -2.1  # (the taper: the hull 1.8 m wide each side at -0.8, 1.29 at its face, -2.05)
HULL_TAKE = float(os.environ.get("F4_HULL_TAKE", "0.5")) if CHEST == "hull" else 0.0
GROIN_SQUASH = os.environ.get("F4_GROIN", "hull") == "hull"  # (the groin plate pressed with the hull; F4_GROIN=none: as modelled, tag variant-f4-groin-none-2026-11-13)


def CZ(z):
    """The torso frame's z after hull_squash (z ahead is more negative)."""
    if z >= HULL_ZA or HULL_TAKE == 0.0:
        return z
    k = 1.0 - HULL_TAKE / (HULL_ZA - HULL_ZF)
    if z >= HULL_ZF:
        return HULL_ZA + (z - HULL_ZA) * k
    return z + HULL_TAKE
NOSE_FRONT_Z = -2.4  # (the nose's verts: its back at -1.99 / -2.06, its face's -2.71 .. -2.82)
BOLT_Z = -2.709 + NOSE_PUSH  # the bolt head's floor (in_bolt: its hole's walls from BOLT_Z - 0.061 out)
BOLT_SHANK = (0.155, 0.5 if NOSE_PUSH == 0.0 else 0.24)  # its shank's radius and length behind the head (into the nose: it backs out HATCH_BOLT, never shows its end)
DOOR_PIVOT = (0.0, 2.85, 3.3)  # the door part's own origin (MechModel: RIG_F4 "door")


def _gbox(x, y, z):
    """A box from Godot torso-frame ranges, as a hull's corners."""
    return [(a, b, c) for a in x for b in y for c in z]


ROOM_FWD = _gbox((-0.84, 0.84), (1.75, 3.30), (-2.6, 1.43))  # the block's way out: the chest's face cut inside the nose's footprint
ROOM_DROP = _gbox((-0.84, 0.84), (1.75, 3.73), (-0.83, 1.43))  # the room it lowers in (shut its middle at y 2.95, z 0.3: under the top)
TUNNEL = _gbox((-0.84, 0.84), (1.85, 3.73), (-0.83, 4.6))  # back out through the hull (EjectPod's ram: 4.3 m, 0.3 m down)
RAIL_SLOTS = [_gbox((sx * 0.835, sx * 0.895), (3.18, 3.285), (-2.6, -1.3)) for sx in (-1.0, 1.0)]  # the nose's rails' slots (under its top corners; inside its corner: at 0.91 / 3.29 the slot and the lug showed through there, the Developer 2026-11-13 "areas to fix.png")
RAILS = [_gbox((sx * 0.845, sx * 0.885), (3.19, 3.275), (-2.06, -1.4)) for sx in (-1.0, 1.0)] +     [_gbox((sx * 0.845, sx * 0.885), (3.19, 3.275), (-2.12, -2.02)) for sx in (-1.0, 1.0)]  # part "hrail": the rails, a lug at each tip up to the hinge
DOOR_BOX = _gbox((-0.86, 0.86), (1.80, 3.85), (2.75, 4.6))  # the door: the plate and the skin round it (from z 2.75: the tunnel's every cut in the skin, no thicker)


def access_split():
    import bmesh
    sc = bpy.context.scene
    S0w = H("spine")

    def W(p):  # Godot torso frame -> the model's world (G is its own inverse); z through CZ (hull_squash ran first)
        return S0w + G(Vector((p[0], p[1], CZ(p[2]))))

    hull_o = bpy.data.objects["Cube.008"]
    tmp = []

    def cutter(name, pts, matname):
        bm = bmesh.new()
        for p in pts:
            bm.verts.new(W(p))
        bmesh.ops.convex_hull(bm, input=bm.verts[:])
        bm.normal_update()
        me = bpy.data.meshes.new(name)
        bm.to_mesh(me)
        bm.free()
        me.materials.append(bpy.data.materials.get(matname) or bpy.data.materials.new(matname))
        co = bpy.data.objects.new(name, me)
        sc.collection.objects.link(co)
        tmp.append(co)
        return co

    def booleaned(src, cuts):
        """src's mesh (its own local frame) after the cutters [(object, op)], the cutters' faces carrying their materials."""
        ob = src.copy()
        ob.data = src.data.copy()
        sc.collection.objects.link(ob)
        for k, (co, op) in enumerate(cuts):
            md = ob.modifiers.new("cut%d" % k, "BOOLEAN")
            md.operation = op
            md.solver = "EXACT"
            md.use_hole_tolerant = True  # (the model has a few non-manifold edges)
            md.object = co
            md.material_mode = "TRANSFER"
        dg = bpy.context.evaluated_depsgraph_get()
        res = bpy.data.meshes.new_from_object(ob.evaluated_get(dg))
        ob.modifiers.clear()
        ob.data = res
        return ob

    c_door = cutter("acc_door", DOOR_BOX, "_cutfr")
    cuts = [(c_door, "DIFFERENCE")] + [(cutter("acc_%s" % n, pts, "_bay"), "DIFFERENCE") for n, pts in
                                       (("tunnel", TUNNEL), ("drop", ROOM_DROP), ("fwd", ROOM_FWD), ("slotl", RAIL_SLOTS[0]), ("slotr", RAIL_SLOTS[1]))]
    hull_new = booleaned(hull_o, cuts)
    door_hull = booleaned(hull_o, [(c_door, "INTERSECT")])
    door_hull.name = "acc_door_hull"
    PART_OF[door_hull.name] = "door"
    old = hull_o.data
    hull_o.data = hull_new.data
    bpy.data.objects.remove(hull_new)
    bpy.data.meshes.remove(old)
    PART_OF["立方体"] = "door"  # (the hexagonal plate itself)
    # The nose and its bolt.
    nose = bpy.data.objects["Cube.002"]
    PART_OF[nose.name] = "hatch"
    mw = nose.matrix_world
    bolt = nose.copy()
    bolt.data = nose.data.copy()
    bolt.name = "acc_hbolt"
    sc.collection.objects.link(bolt)
    PART_OF[bolt.name] = "hbolt"
    NO_FLIP.add(bolt.name)

    def in_bolt(f):  # the head's floor and its slot (not the hole's walls: those reach z -2.774 and out)
        for v in f.verts:
            p = G((mw @ v.co) - S0w)
            if math.hypot(p.x - BOLT_C[0], p.y - BOLT_C[1]) > BOLT_R or p.z < CZ(BOLT_Z - 0.061):
                return False
        return True

    for o_, keep_bolt in ((nose, False), (bolt, True)):
        bm = bmesh.new()
        bm.from_mesh(o_.data)
        gone = [f for f in bm.faces if in_bolt(f) != keep_bolt]
        bmesh.ops.delete(bm, geom=gone, context="FACES")
        if keep_bolt:  # the shank: a round bar behind the head, its sides out, its far end shut
            r, ln = BOLT_SHANK
            inv = mw.inverted()
            n = 12
            ring0 = [bm.verts.new(inv @ W((BOLT_C[0] + r * math.cos(2 * math.pi * k / n), BOLT_C[1] + r * math.sin(2 * math.pi * k / n), BOLT_Z))) for k in range(n)]
            ring1 = [bm.verts.new(inv @ W((BOLT_C[0] + r * math.cos(2 * math.pi * k / n), BOLT_C[1] + r * math.sin(2 * math.pi * k / n), BOLT_Z + ln))) for k in range(n)]
            mi = len(o_.data.materials)
            o_.data.materials.append(bpy.data.materials.get("_cutfr") or bpy.data.materials.new("_cutfr"))
            for k in range(n):
                f = bm.faces.new((ring0[k], ring0[(k + 1) % n], ring1[(k + 1) % n], ring1[k]))
                f.material_index = mi
            f = bm.faces.new(ring1)
            f.material_index = mi
            bm.normal_update()
            cen = sum((v.co for v in ring0 + ring1), Vector()) / (2 * n)
            for f in [f_ for f_ in bm.faces if f_.material_index == mi]:
                if f.normal.dot(f.calc_center_median() - cen) < 0.0:
                    f.normal_flip()
        bm.to_mesh(o_.data)
        bm.free()
    # The rails the nose slides out on (the carriage: they slide with it, it hinges on their tips): part "hrail".
    rails = nose.copy()
    rails.name = "acc_hrail"
    bm = bmesh.new()
    inv = mw.inverted()
    for box in RAILS:
        vs = [bm.verts.new(inv @ W(p)) for p in box]
        bmesh.ops.convex_hull(bm, input=vs)
    bm.normal_update()
    me = bpy.data.meshes.new("acc_hrail")
    bm.to_mesh(me)
    bm.free()
    me.materials.append(bpy.data.materials.get("_cutfr") or bpy.data.materials.new("_cutfr"))
    rails.data = me
    sc.collection.objects.link(rails)
    PART_OF[rails.name] = "hrail"
    NO_FLIP.add(rails.name)
    access_fittings(nose, W, sc)
    for co in tmp:
        bpy.data.objects.remove(co)
    print("F4ACCESS hull %d faces, door hull %d, nose %d, bolt %d" % (len(hull_o.data.polygons), len(door_hull.data.polygons),
                                                                      len(nose.data.polygons), len(bolt.data.polygons)))


def access_fittings(proto, W, sc):
    """The fittings in the openings (the Developer 2026-11-11: "pretty up any stuff added with textures"): the block's floor rails and
    the room's and the tunnel's wall ribs, a hazard strip at the room's lip (part torso); the nose's inner panel, its hazard lip and
    the bolt's housing on it (part hatch); the door's charge frame round its inner face (part door). Boxes and prisms in Godot's torso
    frame, coloured by key ("_c_<key>": painted, frame metal, dark metal), on the bake like the rest."""
    import bmesh
    bm_by = {}  # (part, colour) -> bmesh

    def put(part, col, pts):
        bm = bm_by.setdefault((part, col), bmesh.new())
        vs = [bm.verts.new(W(p)) for p in pts]
        bmesh.ops.convex_hull(bm, input=vs)

    def box(part, col, x, y, z):
        put(part, col, _gbox(x, y, z))

    for sx in (-1.0, 1.0):
        # the block's rails: along the room's floor (its bottom rides them out to the front) and the tunnel's (the ram's)
        box("torso", "fr", (sx * 0.5, sx * 0.62), (1.75, 1.79), (-2.04, 1.43))
        box("torso", "fr", (sx * 0.5, sx * 0.62), (1.85, 1.89), (0.8, 3.0))
        # wall ribs: the room's (two) and the tunnel's (two), flat against the walls, clear of the block (|x| < 0.8)
        for z in (-1.55, -0.65):
            box("torso", "fr", (sx * 0.81, sx * 0.84), (1.75, 3.30), (z - 0.05, z + 0.05))
        for z in (1.75, 2.35):
            box("torso", "fr", (sx * 0.81, sx * 0.84), (1.85, 3.73), (z - 0.05, z + 0.05))
    for z in (1.75, 2.35):
        box("torso", "fr", (-0.84, 0.84), (3.70, 3.73), (z - 0.05, z + 0.05))
    box("torso", "hazard", (-0.84, 0.84), (1.75, 1.758), (-2.05, -1.88))  # (the room's lip, under the block's sill)
    # the nose's inner panel: its back outline drawn in, a plate standing 3 cm off its back, the hazard lip along its foot, the bolt's housing
    out = [(0.68, 1.397), (1.149, 2.675), (1.131, 2.759), (0.873, 3.255), (0.835, 3.283)]
    out = out + [(-x, y) for x, y in reversed(out)]
    cy = 2.4
    put("hatch", "fr", [(x * 0.86, cy + (y - cy) * 0.86, z) for x, y in out for z in (-2.0, -1.963)])
    box("hatch", "hazard", (-0.56, 0.56), (1.55, 1.68), (-1.99, -1.955))
    n = 10
    put("hatch", "groove", [(0.371 + 0.2 * math.cos(2 * math.pi * k / n), 2.556 + 0.2 * math.sin(2 * math.pi * k / n), z) for k in range(n) for z in (-1.99, -1.935)])
    for sy in (2.05, 2.95):  # (two dog latches on the panel)
        box("hatch", "groove", (-0.55, -0.35), (sy - 0.06, sy + 0.06), (-1.99, -1.94))
    # the door's charge frame: a ring round its inner face (it blows with the door)
    for x0, x1, y0, y1 in ((-0.86, -0.80, 1.86, 3.80), (0.80, 0.86, 1.86, 3.80), (-0.86, 0.86, 1.86, 1.92), (-0.86, 0.86, 3.74, 3.80)):
        box("door", "groove", (x0, x1), (y0, y1), (2.70, 2.76))
    inv = proto.matrix_world.inverted()
    for (part, col), bm in bm_by.items():
        for v in bm.verts:
            v.co = inv @ v.co
        bm.normal_update()
        me = bpy.data.meshes.new("acc_fit_%s_%s" % (part, col))
        bm.to_mesh(me)
        bm.free()
        nm = "_c_" + col
        me.materials.append(bpy.data.materials.get(nm) or bpy.data.materials.new(nm))
        ob = proto.copy()
        ob.data = me
        ob.name = "acc_fit_%s_%s" % (part, col)
        sc.collection.objects.link(ob)
        PART_OF[ob.name] = part
        NO_FLIP.add(ob.name)
    print("F4ACCESS fittings", sorted(bm_by))


# THE POLE (the Developer 2026-11-11, round 4: "no... thats just a ladder again, a simple telescopic pole that comes down, with
# footplates to stand on, that then comes up"): POLE_SECS round tubes POLE_LEN long, each a little thinner than the one it runs out of,
# parts "pol<k>" (k 0 the top, on the head), the head's housing "polh" (both in the head's frame, hanging as deployed) and the foot
# "polf" (in the foot's frame, POLE_LEN under the head: MechModel's _lift_deck): a footplate either side of the pole, a T-grip across it
# at a hand's height. All of it stays within a hand of the pole's axis sideways only, so lying stowed it passes under the nose.
# MechModel: RIG_F4 "ladder" (the head, stowed), "ladder_style" "pole", "ladder_secs", "ladder_len", "ladder_stow".
LADDER_HEAD = (0.0, 1.84, -2.08)
POLE_SECS = 6
POLE_LEN = 2.55


def access_ladder(proto, sc):
    import bmesh
    S0w = H("spine")
    hd = Vector((LADDER_HEAD[0], LADDER_HEAD[1], CZ(LADDER_HEAD[2])))  # (hull_squash: the pole moved back with the chest's front)
    foot = hd + Vector((0.0, -POLE_LEN, 0.0))
    bm_by = {}

    def put(part, col, pts, at):
        bm = bm_by.setdefault((part, col), bmesh.new())
        vs = [bm.verts.new(S0w + G(at + Vector(p))) for p in pts]
        bmesh.ops.convex_hull(bm, input=vs)

    def box(part, col, x, y, z, at):
        put(part, col, _gbox(x, y, z), at)

    def tube(part, col, r, y0, y1, at, n=12):
        put(part, col, [(r * math.cos(2 * math.pi * k / n), y, r * math.sin(2 * math.pi * k / n)) for k in range(n) for y in (y0, y1)], at)

    for k in range(POLE_SECS):
        r = 0.08 - 0.011 * k
        tube("pol%d" % k, "fr", r, -POLE_LEN, 0.0, hd)
        tube("pol%d" % k, "groove", r + 0.012, -POLE_LEN, -POLE_LEN + 0.07, hd)  # (the collar at its foot the next one runs out of)
    box("polh", "groove", (-0.13, 0.13), (-0.12, 0.1), (-0.11, 0.11), hd)  # the housing it runs out of
    box("polh", "hazard", (-0.135, 0.135), (-0.12, -0.08), (-0.115, 0.115), hd)
    for sx in (-1.0, 1.0):  # (the head's knuckles: it slides and tips on them)
        box("polh", "fr", (sx * 0.13, sx * 0.19), (-0.05, 0.05), (-0.06, 0.06), hd)
        # the footplates, one either side of the pole, on a cross-bar through its foot
        box("polf", "hazard", (sx * 0.05, sx * 0.3), (0.02, 0.05), (-0.09, 0.09), foot)
        box("polf", "groove", (sx * 0.03, sx * 0.31), (-0.03, 0.02), (-0.04, 0.04), foot)
    tube("polf", "groove", 0.045, -0.04, 0.12, foot)  # (the foot's boss round the last tube's end)
    box("polf", "hazard", (-0.17, 0.17), (1.13, 1.17), (-0.02, 0.02), foot)  # the T-grip across the pole, at a hand's height
    tube("polf", "groove", 0.04, 1.08, 1.22, foot)
    inv = proto.matrix_world.inverted()
    for (part, col), bm in bm_by.items():
        for v in bm.verts:
            v.co = inv @ v.co
        bm.normal_update()
        me = bpy.data.meshes.new("acc_%s_%s" % (part, col))
        bm.to_mesh(me)
        bm.free()
        nm = "_c_" + col
        me.materials.append(bpy.data.materials.get(nm) or bpy.data.materials.new(nm))
        ob = proto.copy()
        ob.data = me
        ob.name = "acc_%s_%s" % (part, col)
        sc.collection.objects.link(ob)
        PART_OF[ob.name] = part
        NO_FLIP.add(ob.name)
        FR[part] = (S0w + G(foot if part == "polf" else hd), Matrix.Identity(3))
    print("F4ACCESS pole", sorted({p for p, _ in bm_by}))


def hull_squash():
    """F4_CHEST=hull: the torso's own parts' verts (the hull, the nose) through CZ, BEFORE the access cuts (access_split's W and the
    pole take CZ themselves): cut after, the slots and the room's mouth stay crisp boxes (squashed after, the cut faces bent through
    the skin at the nose's corners, the Developer 2026-11-13 "areas to fix.png")."""
    if HULL_TAKE == 0.0:
        return
    S0w = H("spine")
    n = 0
    for o in list(bpy.data.objects):
        if o.type != "MESH" or not o.parent_bone or o.parent_bone.startswith("gun"):
            continue
        if part_of(o) not in (("torso", "hips") if GROIN_SQUASH else ("torso",)):  # (the hips too: the groin plate pressed the same, in the same torso frame, so
            continue  # its front keeps under the chest's; the Developer 2026-11-13 "groin needs a slight reduction same way")
        if o.data.users > 1:
            o.data = o.data.copy()
        mw = o.matrix_world
        inv = mw.inverted()
        for v in o.data.vertices:
            p = G(mw @ v.co - S0w)
            p.z = CZ(p.z)
            v.co = inv @ (S0w + G(p))
        o.data.update()
        n += 1
    print("F4HULL squashed %d objects; RIG_F4 hatch z %.3f, ladder z %.3f" % (n, CZ(-2.06), CZ(LADDER_HEAD[2])))


def nose_push():
    if NOSE_PUSH == 0.0:
        return
    nose = bpy.data.objects["Cube.002"]
    mw, S0w = nose.matrix_world, H("spine")
    inv = mw.inverted()
    n = 0
    for v in nose.data.vertices:
        p = G(mw @ v.co - S0w)
        if p.z < NOSE_FRONT_Z:
            p.z += NOSE_PUSH
            v.co = inv @ (S0w + G(p))
            n += 1
    nose.data.update()
    print("F4NOSE pushed %d verts back %.2f m" % (n, NOSE_PUSH))


nose_push()
hull_squash()
if ACCESS:
    access_split()
    access_ladder(bpy.data.objects["Cube.002"], bpy.context.scene)
    for _p in ("hatch", "hbolt", "hrail"):
        FR[_p] = FR["torso"]  # (torso frame: MechV3 puts them on the hatch pivot, offset back by its place)
    FR["door"] = (H("spine") + G(Vector(DOOR_PIVOT)), Matrix.Identity(3))  # (about its own pivot: MechModel's back_door node)

# F-16 ACCESS (the Developer 2026-11-11: "can you add a boarding at front and rear eject for the F16"): the Gekishin's way on the F-16's
# one-piece chest (Cube). BOARDING (the Developer 2026-11-11: "undo that front hatch ... the cockpit block, its too big and clips through",
# then "have that panel ... slide out forward on rails by a few inches, and a simple telescoping ladder"): the chest's nose, everything
# of it ahead of its black seam (F16_NOSE_Z), is part "hatch": it slides forward on its rails (part "hrail", RIG_F16 "hatch_slide");
# the block stays in its room, the pilot climbs the ladder (MechModel, RIG_F16 "ladder") into the gap. EJECT: the back's lower middle
# (F16_DOOR_BOX) is part "door", blown off; the tunnel behind it
# runs from the block's room back and down (EjectPod: RAM_LEN 4.3 m, RAM_DROP 0.3 m). No bolt. Godot torso frame, from the spine's head.
F16_ACCESS = MODEL == "f16" and os.environ.get("F4_ACCESS", "1") != "0"
F16_NOSE_Z = -2.53  # (the seam's groove, z -2.54 .. -2.52)
F16_NOSE = _gbox((-1.3, 1.3), (1.9, 4.8), (-4.2, F16_NOSE_Z))
F16_BLOCK = (0.0, 3.55, -0.3)  # the block shut (MechModel BLOCK_SHUT + RIG_F16 "cockpit"): 1.6 x 1.5 x 2.2 m
F16_ROOM = _gbox((-0.84, 0.84), (2.79, 4.29), (F16_NOSE_Z, 0.85))  # the block's room, open at the seam
F16_TUNNEL = _gbox((-0.84, 0.84), (2.79, 4.29), (-0.5, 0.85)) + _gbox((-0.84, 0.84), (2.49, 3.99), (2.9, 5.6))  # back and down out
F16_DOOR_BOX = _gbox((-0.9, 0.9), (2.4, 4.45), (0.7, 5.6))  # the door: the back's lower middle, the tunnel's every cut in the skin
F16_DOOR_PIVOT = (0.0, 3.4, 2.4)  # its own origin (RIG_F16 "door")


def access_split_f16():
    import bmesh
    sc = bpy.context.scene
    S0w = H("spine")

    def W(p):
        return S0w + G(Vector(p))

    tmp = []

    def cutter(name, pts, matname):
        bm = bmesh.new()
        for p in pts:
            bm.verts.new(W(p))
        bmesh.ops.convex_hull(bm, input=bm.verts[:])
        bm.normal_update()
        me = bpy.data.meshes.new(name)
        bm.to_mesh(me)
        bm.free()
        me.materials.append(bpy.data.materials.get(matname) or bpy.data.materials.new(matname))
        co = bpy.data.objects.new(name, me)
        sc.collection.objects.link(co)
        tmp.append(co)
        return co

    def booleaned(src, cuts):
        ob = src.copy()
        ob.data = src.data.copy()
        sc.collection.objects.link(ob)
        for k, (co, op) in enumerate(cuts):
            md = ob.modifiers.new("cut%d" % k, "BOOLEAN")
            md.operation = op
            md.solver = "EXACT"
            md.use_self = True  # (the chest crosses itself: without this EXACT reads it as empty)
            md.use_hole_tolerant = True
            md.object = co
            md.material_mode = "TRANSFER"
        dg = bpy.context.evaluated_depsgraph_get()
        res = bpy.data.meshes.new_from_object(ob.evaluated_get(dg))
        ob.modifiers.clear()
        ob.data = res
        return ob

    def replace(o, new):
        old = o.data
        o.data = new.data
        bpy.data.objects.remove(new)
        bpy.data.meshes.remove(old)

    hull = bpy.data.objects["Cube"]
    c_nose = cutter("f16_nose", F16_NOSE, "_cutfr")
    c_door = cutter("f16_door", F16_DOOR_BOX, "_cutfr")
    c_room = cutter("f16_room", F16_ROOM, "_bay")
    c_tun = cutter("f16_tunnel", F16_TUNNEL, "_bay")
    nose = booleaned(hull, [(c_nose, "INTERSECT")])
    nose.name = "acc_f16_nose"
    PART_OF[nose.name] = "hatch"
    door = booleaned(hull, [(c_door, "INTERSECT")])
    door.name = "acc_f16_door"
    PART_OF[door.name] = "door"
    replace(hull, booleaned(hull, [(c_nose, "DIFFERENCE"), (c_door, "DIFFERENCE"), (c_room, "DIFFERENCE"), (c_tun, "DIFFERENCE")]))
    pillar = bpy.data.objects["立方体"]  # (the waist's column up into the chest: its top out of the room and the tunnel)
    replace(pillar, booleaned(pillar, [(c_room, "DIFFERENCE"), (c_tun, "DIFFERENCE")]))
    # the fittings: the nose's slide rails, the room's floor rails and wall ribs, the hazard lip, the nose's inner panel, the door's frame
    bm_by = {}

    def box(part, col, x, y, z):
        bm = bm_by.setdefault((part, col), bmesh.new())
        vs = [bm.verts.new(W(p)) for p in _gbox(x, y, z)]
        bmesh.ops.convex_hull(bm, input=vs)

    for sx in (-1.0, 1.0):
        box("torso", "fr", (sx * 0.5, sx * 0.62), (2.79, 2.83), (F16_NOSE_Z, 0.85))
        box("torso", "fr", (sx * 0.5, sx * 0.62), (2.79, 2.83), (0.85, 2.5))
        for z in (-2.0, -1.0, 0.0):
            box("torso", "fr", (sx * 0.81, sx * 0.84), (2.79, 4.29), (z - 0.05, z + 0.05))
        for y in (3.0, 4.0):  # (the rails, a top and a bottom each side, in the hull's wall beside the room: they run out with the nose)
            box("hrail", "fr", (sx * 0.86, sx * 0.94), (y, y + 0.1), (F16_NOSE_Z, -1.85))
    box("torso", "hazard", (-0.84, 0.84), (2.79, 2.798), (F16_NOSE_Z, -2.36))
    box("hatch", "fr", (-0.8, 0.8), (2.9, 4.18), (F16_NOSE_Z, F16_NOSE_Z + 0.03))
    box("hatch", "hazard", (-0.6, 0.6), (2.92, 3.04), (F16_NOSE_Z + 0.03, F16_NOSE_Z + 0.06))
    for x0, x1, y0, y1 in ((-0.9, -0.84, 2.42, 4.43), (0.84, 0.9, 2.42, 4.43), (-0.9, 0.9, 2.42, 2.48), (-0.9, 0.9, 4.37, 4.43)):
        box("door", "groove", (x0, x1), (y0, y1), (0.7, 0.76))
    for (part, col), bm in bm_by.items():
        bm.normal_update()
        me = bpy.data.meshes.new("acc_f16_%s_%s" % (part, col))
        bm.to_mesh(me)
        bm.free()
        nm = "_c_" + col
        me.materials.append(bpy.data.materials.get(nm) or bpy.data.materials.new(nm))
        ob = bpy.data.objects.new("acc_f16_%s_%s" % (part, col), me)
        sc.collection.objects.link(ob)
        ob.parent = rig
        ob.parent_type = "BONE"
        ob.parent_bone = hull.parent_bone
        ob.matrix_world = Matrix.Identity(4)
        PART_OF[ob.name] = part
        NO_FLIP.add(ob.name)
    for co in tmp:
        bpy.data.objects.remove(co)
    print("F16ACCESS hull %d faces, nose %d, door %d" % (len(hull.data.polygons), len(nose.data.polygons), len(door.data.polygons)))


if F16_ACCESS:
    access_split_f16()
    for _p in ("hatch", "hrail"):
        FR[_p] = FR["torso"]
    FR["door"] = (H("spine") + G(Vector(F16_DOOR_PIVOT)), Matrix.Identity(3))

# F-15 ACCESS (the Developer 2026-12-05: "the f15 needs a cockpit opening animation now. Im thinking it slides out on rails as per nemos
# model"; the red-outlined chest block "looks like it"): Giovanni Rossi's ("Nemo") Type XX cockpit (Asset Packs Purchased\Nemo\Type XX.zip,
# a Tinkercad OBJ, Z up, the blue lamps on top, its front plate at +X) in the Kagerou's chest. The chest's prow, everything of the
# chest (Cube.003) ahead of its panel seam (F15_NOSE_Z) inside F15_NOSE, is part "hatch": it slides straight forward (RIG_F15
# "hatch_slide"), Rossi's front plate fittings on its back face; his rails ride out with it (part "hrail"); behind it the hull is cut
# (F15_ROOM, the bay's dark metal) and his cabin (rear frame, floor, seat, console, lamps) is part "cabin", on MechModel's cockpit
# block node (RIG_F15 "cockpit": the block's shut place is the cabin's middle). His mesh as modelled, scaled to the prow (F15_S), the
# flat faces merged (dissolve_limit: the same shape, far fewer triangles); his long floor cut at the plate. Colours: F15_COLS.
F15_ACCESS = MODEL == "f15" and os.environ.get("F4_ACCESS", "1") != "0"
F15_NOSE_Z = -1.6  # (the prow's seam: the vertical panel line round it)
F15_NOSE = _gbox((-0.86, 0.86), (1.0, 3.45), (-4.0, F15_NOSE_Z))  # (the Developer 2026-12-05: "cut across green line for the opening? roughly": the seam top to bottom, the lower jaw with it)
F15_WIDE = _gbox((-1.45, 1.45), (0.85, 3.45), (-4.0, F15_NOSE_Z))  # (the Developer 2026-12-05 "try a version where the green bit slides out with the rest of the cockpit": the strips either side of the prow, part "hflank"; MechModel RIG_F15 "hatch_flanks" picks whether they slide or stay; out to 1.45: "you still missed a bit", the frame strips either side of the opening)
F15_S = 0.112  # m a Tinkercad unit: his hex 11.6 tall -> 1.3 m, 13 wide -> 1.46 m
F15_Y0 = 1.8  # the cabin's floor (Godot torso y), his z 4.65
F15_PLATE_X = -3.7  # his front plate's inner face (his x), at the seam
F15_ROOM = _gbox((-0.78, 0.78), (F15_Y0 - 0.03, F15_Y0 + 11.6 * F15_S + 0.03), (F15_NOSE_Z - 0.01, F15_NOSE_Z + (18.19 + F15_PLATE_X) * F15_S + 0.03))
F15_SRC = os.path.join(os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))), "art-inbox", "kagerou", "sketchy", "nemo_type_xx", "tinker.obj")
# his colours (Kd, rounded) -> the game's: the orange caps the dark livery, the greys frame / dark, the floor dark metal, the lamps lit
F15_COLS = {(0.89, 0.36, 0.13): "dk", (0.38, 0.4, 0.42): "fr", (0.87, 0.89, 0.89): "fr", (0.75, 0.78, 0.8): "fr", (0.65, 0.68, 0.69): "groove",
            (0.66, 0.48, 0.31): "groove", (0.52, 0.8, 0.9): "glow", (0.23, 0.33, 0.64): "glow"}
F15_RAIL = (0.38, 0.4, 0.42)  # (his rails' grey: in obj_1, the long ones are the rails)
# triangles each of his pieces is brought down to (Decimate, collapse) after the flat faces are merged: 40k as he made it, most of
# them the screws' counterbored holes and the round pins, for a room seen through a gap (the machine must run on very weak PCs);
# None: dropped (his loose screw heads and pins). Not listed: kept as it is.
F15_BUDGET = {("obj_1", (0.89, 0.36, 0.13)): 900, ("obj_1", (0.38, 0.4, 0.42)): 300, ("obj_1", (0.23, 0.33, 0.64)): 200,
              ("obj_1", (0.87, 0.89, 0.89)): 300, ("obj_0", (0.87, 0.89, 0.89)): 600, ("obj_0", (0.52, 0.8, 0.9)): 150,
              ("obj_1", (0.75, 0.78, 0.8)): None, ("obj_0", (0.75, 0.78, 0.8)): None, ("obj_0", (0.66, 0.48, 0.31)): None}


def access_split_f15():
    import bmesh
    sc = bpy.context.scene
    S0w = H("spine")

    def W(p):
        return S0w + G(Vector(p))

    tmp = []

    def cutter(name, pts, matname):
        bm = bmesh.new()
        for p in pts:
            bm.verts.new(W(p))
        bmesh.ops.convex_hull(bm, input=bm.verts[:])
        bm.normal_update()
        me = bpy.data.meshes.new(name)
        bm.to_mesh(me)
        bm.free()
        me.materials.append(bpy.data.materials.get(matname) or bpy.data.materials.new(matname))
        co = bpy.data.objects.new(name, me)
        sc.collection.objects.link(co)
        tmp.append(co)
        return co

    def booleaned(src, cuts):
        ob = src.copy()
        ob.data = src.data.copy()
        sc.collection.objects.link(ob)
        for k, (co, op) in enumerate(cuts):
            md = ob.modifiers.new("cut%d" % k, "BOOLEAN")
            md.operation = op
            md.solver = "EXACT"
            md.use_self = True
            md.use_hole_tolerant = True
            md.object = co
            md.material_mode = "TRANSFER"
        dg = bpy.context.evaluated_depsgraph_get()
        res = bpy.data.meshes.new_from_object(ob.evaluated_get(dg))
        ob.modifiers.clear()
        ob.data = res
        return ob

    def replace(o, new):
        old = o.data
        o.data = new.data
        bpy.data.objects.remove(new)
        bpy.data.meshes.remove(old)

    hull = bpy.data.objects["Cube.003"]
    c_nose = cutter("f15_nose", F15_NOSE, "_cutfr")
    c_room = cutter("f15_room", F15_ROOM, "_bay")
    c_wide = cutter("f15_wide", F15_WIDE, "_cutfr")
    nose = booleaned(hull, [(c_nose, "INTERSECT")])
    nose.name = "acc_f15_nose"
    PART_OF[nose.name] = "hatch"
    flank = booleaned(hull, [(c_wide, "INTERSECT"), (c_nose, "DIFFERENCE")])
    flank.name = "acc_f15_flank"
    PART_OF[flank.name] = "hflank"
    replace(hull, booleaned(hull, [(c_wide, "DIFFERENCE"), (c_room, "DIFFERENCE")]))
    # Rossi's Type XX: (his object, colour) -> faces, his frame to the torso's
    V, F, obj, mat, kd = [], {}, None, None, {}
    for ln in open(os.path.join(os.path.dirname(F15_SRC), "obj.mtl"), encoding="utf8"):
        if ln.startswith("newmtl"):
            mn_ = ln.split()[1]
        elif ln.startswith("Kd"):
            kd[mn_] = tuple(round(float(x), 2) for x in ln.split()[1:4])
    for ln in open(F15_SRC, encoding="utf8"):
        if ln.startswith("v "):
            V.append([float(x) for x in ln.split()[1:4]])
        elif ln.startswith("o "):
            obj = ln.split()[1]
        elif ln.startswith("usemtl"):
            mat = kd[ln.split()[1]]
        elif ln.startswith("f "):
            F.setdefault((obj, mat), []).append([int(t.split("/")[0]) - 1 for t in ln.split()[1:]])
    cy = -92.54

    def T(v, clamp=False):  # his (x long, front +x; y across; z up) -> Godot torso
        x = min(v[0], F15_PLATE_X - 0.05) if clamp else v[0]
        return (-(v[1] - cy) * F15_S, F15_Y0 + (v[2] - 4.65) * F15_S, F15_NOSE_Z + (F15_PLATE_X - x) * F15_S)

    tris = {}
    for (ob_, col), faces in F.items():
        if F15_BUDGET.get((ob_, col), 0) is None:
            continue
        if ob_ == "obj_0":
            if col == (0.89, 0.36, 0.13):
                continue  # (his front plate's shell: the Kagerou's prow is the plate)
            part = "hatch"
        else:
            part = "hrail" if col == F15_RAIL else "cabin"
        bm = bmesh.new()
        vmap = {}
        for f in faces:
            vs = []
            for i in f:
                if i not in vmap:
                    vmap[i] = bm.verts.new(W(T(V[i], clamp=(part == "cabin"))))
                vs.append(vmap[i])
            try:
                bm.faces.new(vs)
            except ValueError:
                pass
        bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=0.0005)
        bmesh.ops.dissolve_limit(bm, angle_limit=math.radians(1.0), verts=bm.verts[:], edges=bm.edges[:])
        bm.normal_update()
        nm = "acc_f15_%s_%s_%s" % (part, ob_, F15_COLS[col])
        me = bpy.data.meshes.new(nm)
        bm.to_mesh(me)
        bm.free()
        mname = "_c_" + F15_COLS[col]
        me.materials.append(bpy.data.materials.get(mname) or bpy.data.materials.new(mname))
        o = bpy.data.objects.new(nm, me)
        sc.collection.objects.link(o)
        o.parent = rig
        o.parent_type = "BONE"
        o.parent_bone = hull.parent_bone
        o.matrix_world = Matrix.Identity(4)
        bud = F15_BUDGET.get((ob_, col))
        nt = sum(len(p.vertices) - 2 for p in me.polygons)
        if bud and nt > bud:
            md = o.modifiers.new("dec", "DECIMATE")
            md.decimate_type = "COLLAPSE"
            md.ratio = bud / nt
            dg = bpy.context.evaluated_depsgraph_get()
            res = bpy.data.meshes.new_from_object(o.evaluated_get(dg))
            o.modifiers.clear()
            old = o.data
            o.data = res
            bpy.data.meshes.remove(old)
            me = o.data
        PART_OF[o.name] = part
        NO_FLIP.add(o.name)
        tris[part] = tris.get(part, 0) + sum(len(p.vertices) - 2 for p in me.polygons)
    for co in tmp:
        bpy.data.objects.remove(co)
    print("F15ACCESS hull %d faces, nose %d; Rossi's tris %s" % (len(hull.data.polygons), len(nose.data.polygons), tris))


if F15_ACCESS:
    access_split_f15()
    for _p in ("hatch", "hrail", "cabin", "hflank"):
        FR[_p] = FR["torso"]

buckets = {}
wbuckets = {}  # (the same vertices in the rest pose, for the bake)
# SMOOTHING (the Developer 2026-11-12: "in general you can see the triangles in game, but you can't in Blender"): every face is
# rebuilt with its own corners below, so the rebuilt mesh shaded each face flat. bnorms: key -> each corner's normal as Blender
# shades it (the model's smooth faces, sharp edges and custom normals: Mesh.corner_normals), in the part's frame, turned with the
# face when it is flipped; set as the export's custom normals (after the bake: it sees the faces as before). F4_SMOOTH=0: flat.
bnorms = {}
SMOOTH = os.environ.get("F4_SMOOTH", "1") != "0"
# SMOOTH BY ANGLE (the Developer 2026-12-06: the F-15's head blocky where the F-4's legs are rounded): EXcaliburK117 marked nearly
# every edge sharp (head 653 on 335 faces, chest 1107 on 554), so the copied shading is flat. F15_SMOOTH_DEG > 0: his sharp edges and
# custom normals dropped, edges sharper than that angle kept crisp, the rest smooth (the hands as modelled); 35 approved ("Keep it"). 0: his shading.
SMOOTH_DEG = float(os.environ.get("F15_SMOOTH_DEG", "35")) if MODEL in ("f15", "t94") else 0.0
# THE LONGER UPPER ARM (the Developer 2026-11-13: the arms "cannot cross the centre line of the mech due to being too short, meaning
# 2h sword poses are not really doable", tried --upperarm= at 5..20%: "ill try 10%"): each upper arm UPPER_K as long, its lower half
# (the elbow's end, everything below its middle) moved out along it and the faces across the middle stretched; the forearm, the hand
# and the shoulder block as modelled, on the elbow moved out. MechModel RIG_F4 "elbow" is F4RIG's elbow below. F4_UPPER=1: as modelled.
UPPER_K = float(os.environ.get("F4_UPPER", "1.1")) if MODEL == "f4" else 1.0
UPPER_LEN = {g: (H("forearm." + s) - H("upper_arm." + s)).length for s, g in (("L", "l"), ("R", "r"))}
# The chest's two panels as intakes (the Developer 2026-11-11: "they look more like some kind of intake, can you texture those
# differently like on the kagerou"): the model's lit faces there turned to the dark intake ("intake", the composite) with three
# louvre vanes across each, pale as the Kagerou's (its are frame metal, pale on it; the F-4's frame metal is near black, so its white "lt") (tools/blender/k89_torso.py: its vanes across the mouth).
# Every other light on the F-4 stays a lamp. VENTS: side -> (the panel's corners in the torso's frame, its faces' normals).
VENTS = {}
VANE_H = 0.036  # (each vane's height, m)
VANE_D = 0.04  # (how far it stands out of the panel, m)
for o in bpy.data.objects:
    if o.type != "MESH" or not o.parent_bone or o.parent_bone.startswith("gun"):
        continue
    part = PART_OF.get(o.name) or part_of(o)
    if part is None:
        continue
    org, q = FR[part]
    mw = o.matrix_world
    me = o.data
    vs = [q @ G(mw @ v.co - org) for v in me.vertices]
    if part in ("arml", "armr") and UPPER_K != 1.0:  # (the longer upper arm: its lower half, the elbow's end, out along it)
        _ua = UPPER_LEN[part[-1]]
        vs = [Vector((p_.x, p_.y - _ua * (UPPER_K - 1.0), p_.z)) if p_.y < -0.5 * _ua else p_ for p_ in vs]
    # (the model's right side was mirrored from its left with the faces left inside out: the game culls their outsides, the limbs
    # see-through, the Developer 2026-11-10. A part whose faces point in on the whole is turned the right way out.)
    cen = sum((mw @ v.co for v in me.vertices), Vector()) / max(1, len(me.vertices))
    inward = o.name not in NO_FLIP and sum((mw.to_3x3() @ pl.normal).dot(mw @ pl.center - cen) * pl.area for pl in me.polygons) < 0.0
    ws = [G(mw @ v.co) for v in me.vertices]  # (the rest pose, Godot's axes: where the bake sees each part)
    nm3 = mw.to_3x3().inverted_safe().transposed()  # (normals: the inverse transpose, mirrored parts too)
    if SMOOTH_DEG > 0.0 and not o.name.startswith(MODEL + "_fing") and not o.name.startswith(MODEL + "_palm"):  # (SMOOTH BY ANGLE, below)
        if me.has_custom_normals:
            me.normals_split_custom_set([(0.0, 0.0, 0.0)] * len(me.loops))  # (zero: Blender's own normal at each corner)
        me.shade_smooth()
        me.set_sharp_from_angle(angle=math.radians(SMOOTH_DEG))
    cn = me.corner_normals
    for poly in me.polygons:
        key = (part, colour_of(me.materials[poly.material_index] if me.materials else None))
        # (the hands and fingers keep the model's dark paint, the wrist mount's own: in the near-black frame metal they stood out
        # against the arm, the Developer 2026-11-12: "blend the hand color to the wrist mount area, they stand out too much")
        if MODEL == "f4" and part == "torso" and key[1] == "glow":
            nw = (mw.to_3x3() @ poly.normal) * (-1.0 if inward else 1.0)  # (its outward normal, the model's frame)
            if nw.normalized().y < -0.5:  # (the two on the chest's front, not the one on its back)
                # (back as the model has them, no intake or vanes: the TSF's flashlights, the Developer 2026-11-11: "revert back to
                # how they were (colored panels), but make them ... white/yellow as they appear to be the actual TSF flashlights":
                # the head's flashlights' warm white "lamp", lit, not the livery's LIGHTS colour. F4_VENTS=1: the intakes again.)
                if os.environ.get("F4_VENTS") == "1":
                    key = (part, "intake")
                    VENTS.setdefault("l" if (mw @ poly.center).x > 0.0 else "r", ([], []))[0].extend(vs[i] for i in poly.vertices)
                    VENTS["l" if (mw @ poly.center).x > 0.0 else "r"][1].append(G(nw).normalized())
                else:
                    key = (part, "lamp")
        bv, bf = buckets.setdefault(key, ([], []))
        wbuckets.setdefault(key, []).extend(ws[i] for i in poly.vertices)
        base = len(bv)
        bv.extend(vs[i] for i in poly.vertices)
        bnorms.setdefault(key, []).extend((q @ G(nm3 @ cn[li].vector)).normalized() * (-1.0 if inward else 1.0) for li in poly.loop_indices)
        idx = list(range(base, base + len(poly.vertices)))
        bf.append(idx[::-1] if inward else idx)

for _side, (_pts, _ns) in sorted(VENTS.items()):
    n = sum(_ns, Vector()).normalized()
    hx = Vector((0.0, 1.0, 0.0)).cross(n).normalized()  # (across the panel, level)
    vy = n.cross(hx).normalized()  # (up the panel)
    if vy.y < 0.0:
        vy, hx = -vy, -hx
    c = sum(_pts, Vector()) / len(_pts)
    p2 = [((p - c).dot(hx), (p - c).dot(vy)) for p in _pts]
    lo_v, hi_v = min(q[1] for q in p2), max(q[1] for q in p2)
    org = FR["torso"][0]
    for f in (0.28, 0.52, 0.76):
        t = lo_v + f * (hi_v - lo_v)
        xs = []
        for i in range(0, len(p2), 3):  # (the panel's triangles: where the level line crosses their edges)
            tri = p2[i:i + 3]
            for j in range(len(tri)):
                (x0, y0), (x1, y1) = tri[j], tri[(j + 1) % len(tri)]
                if (y0 - t) * (y1 - t) <= 0.0 and abs(y1 - y0) > 1e-6:
                    xs.append(x0 + (x1 - x0) * (t - y0) / (y1 - y0))
        if len(xs) < 2:
            continue
        xa, xb = min(xs), max(xs)
        xa, xb = xa + 0.06 * (xb - xa), xb - 0.06 * (xb - xa)
        corners = [c + hx * x + vy * (t + dv) + n * dn for x in (xa, xb) for dv in (-VANE_H * 0.5, VANE_H * 0.5) for dn in (0.0, VANE_D)]
        bc = sum(corners, Vector()) / 8.0
        bv, bf = buckets.setdefault(("torso", "lt"), ([], []))
        base = len(bv)
        bv.extend(corners)
        wbuckets.setdefault(("torso", "lt"), []).extend(G(org) + p for p in corners)
        # (index: x * 4 + v * 2 + d)
        for quad in ((0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (1, 5, 7, 3), (0, 2, 6, 4)):
            a_, b_, c_ = (corners[k] for k in quad[:3])
            fc = sum((corners[k] for k in quad), Vector()) / 4.0
            if (b_ - a_).cross(c_ - a_).dot(fc - bc) < 0.0:
                quad = quad[::-1]
            bf.append([base + k for k in quad])
    print("F4VENT", _side, "panel %.2f x %.2f m" % (max(q[0] for q in p2) - min(q[0] for q in p2), hi_v - lo_v))

# TEXTURING (the Developer 2026-11-11: "apply nice textures to all the various areas to make it look really nice"): the Kagerou's
# bake (tools/blender/k89_torso.py) for the F-4. Every part unwrapped into ONE shared atlas (a welded stand-in of each, smart UV
# project, packed together, the UVs copied back triangle by triangle; no vertex moves), then baked from the geometry in the rest
# pose: R ambient occlusion within BAKE_AO metres (the recesses, the gaps between plates, the joints in their sockets dark), G an
# edge mask off a Bevel node (the plates' real edges: worn, lighter paint, bright bare metal on the frame). Parts that hold still
# against each other bake together (BAKE_GROUPS: each other's shadows); the rest alone. Out: assets/tsf/f4/f4_bake.png, the glb
# carries the UVs; MechV3.ASSETS "f4" "bake" hands it to the armour shader (bake_tex), as the Kagerou's. F4_BAKE=0: none (quick).
BAKE = os.environ.get("F4_BAKE", "1" if MODEL in ("f4", "f16", "f15", "t94") else "0") != "0"  # (the F-16 too, the Developer 2026-11-11)
BAKE_RES = int(os.environ.get("F4_BAKE_RES", "2048"))
BAKE_AO = 1.2
BAKE_SAMPLES = int(os.environ.get("F4_BAKE_SAMPLES", "48"))
BAKE_GROUPS = [{"torso", "head", "door", "cabin"}, {"hatch", "hbolt", "hrail", "hflank"}, {"pol0", "pol1", "pol2", "pol3", "pol4", "pol5", "polh", "polf"}, {"arml", "padl"}, {"armr", "padr"}] + [{"hand" + g} | {"fing%s%d%d" % (g, f, k) for f in range(5) for k in range(3)} for g in "lr"]  # (a hand's palm and fingers together: their shadows on each other; the hatch on its own: it moves, and its shadow on the chest beside it baked in stair-steps, the Developer 2026-11-13 "areas to fix.png")
BEVEL_R = 0.06  # (the edge mask's reach, m)
CAVITY_AO = 0.08  # (the short occlusion's reach, m: the creases; longer saw the next plate over and took every edge for a crease)
# B: panel lines (the aircraft skin's seams, the plates being big and plain): cuts through each part in its own frame (as the game
# holds it: the limbs hanging straight down; attributes "pl" and "pn", its points and face normals there), as an airframe's skin is laid out: bands PANEL_S[2] m high, and in each band the upright seams every PANEL_S[0] m across (mirrored about
# the middle) and PANEL_S[1] m fore and aft, staggered band to band like brickwork, each part its own phase. A cut draws only on the
# faces it crosses (not those it runs along). PANEL_W m wide. The armour shader darkens the paint along it (mech.gdshader bake .b).
PANEL_S = (2.3, 2.1, 1.7)
PANEL_W = 0.032


def _panel_lines(nt):
    def node(kind, **kw):
        n = nt.nodes.new(kind)
        for k, v in kw.items():
            setattr(n, k, v)
        return n

    def math(op, a, b=None):
        n = node("ShaderNodeMath", operation=op)
        for i, x in enumerate((a, b)):
            if x is None:
                continue
            if isinstance(x, (int, float)):
                n.inputs[i].default_value = float(x)
            else:
                nt.links.new(x, n.inputs[i])
        return n.outputs[0]

    def ramp(x, lo, hi):  # 1 at lo, 0 at hi (clamped, smooth)
        n = node("ShaderNodeMapRange", interpolation_type="SMOOTHSTEP")
        nt.links.new(x, n.inputs["Value"])
        n.inputs["From Min"].default_value = lo
        n.inputs["From Max"].default_value = hi
        n.inputs["To Min"].default_value = 1.0
        n.inputs["To Max"].default_value = 0.0
        return n.outputs["Result"]

    rnd = node("ShaderNodeObjectInfo").outputs["Random"]
    pos = node("ShaderNodeSeparateXYZ")
    nt.links.new(node("ShaderNodeAttribute", attribute_name="pl").outputs["Vector"], pos.inputs[0])
    nrm = node("ShaderNodeSeparateXYZ")
    nt.links.new(node("ShaderNodeAttribute", attribute_name="pn").outputs["Vector"], nrm.inputs[0])
    coord = [math("ABSOLUTE", pos.outputs[0]), pos.outputs[1], pos.outputs[2]]

    def seam(t, s):  # metres from the nearest cut, t in cuts
        return math("MULTIPLY", math("ABSOLUTE", math("SUBTRACT", math("FRACT", math("ADD", t, 0.5)), 0.5)), s)

    tz = math("ADD", math("DIVIDE", coord[2], PANEL_S[2]), math("MULTIPLY", rnd, 0.71))
    band = math("FLOOR", tz)
    out = None
    for ax in range(3):
        t = math("ADD", math("DIVIDE", coord[ax], PANEL_S[ax]), math("MULTIPLY", rnd, 0.37 + 0.21 * ax)) if ax < 2 else tz
        if ax < 2:  # (staggered band to band)
            t = math("ADD", t, math("FRACT", math("MULTIPLY", math("SINE", math("MULTIPLY", band, 12.9898 + 7.0 * ax)), 43758.5453)))
        ln = ramp(seam(t, PANEL_S[ax]), PANEL_W * 0.5, PANEL_W * 0.5 + 0.008)
        ln = math("MULTIPLY", ln, ramp(math("ABSOLUTE", nrm.outputs[ax]), 0.5, 0.65))  # (not along the faces it runs parallel to)
        out = ln if out is None else math("MAXIMUM", out, ln)
    return out


def bake_atlas(obs):
    import bmesh
    from mathutils.kdtree import KDTree
    sc = bpy.context.scene
    subs = {}
    for o in obs:
        d = o.copy()
        d.data = o.data.copy()
        sc.collection.objects.link(d)
        wb = bmesh.new()
        wb.from_mesh(d.data)
        bmesh.ops.remove_doubles(wb, verts=wb.verts[:], dist=1e-4)
        wb.to_mesh(d.data)
        wb.free()
        subs[o] = d
    bpy.ops.object.select_all(action="DESELECT")
    for d in subs.values():
        d.select_set(True)
    bpy.context.view_layer.objects.active = list(subs.values())[0]
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(60.0), island_margin=0.004, area_weight=0.0, scale_to_bounds=False)
    bpy.ops.uv.pack_islands(rotate=True, margin=0.004)
    bpy.ops.object.mode_set(mode="OBJECT")
    for o, d in subs.items():
        wb = bmesh.new()
        wb.from_mesh(d.data)
        wuv = wb.loops.layers.uv.active
        wb.faces.ensure_lookup_table()
        kd = KDTree(len(wb.faces))
        for f in wb.faces:
            kd.insert(f.calc_center_median(), f.index)
        kd.balance()
        ob = bmesh.new()
        ob.from_mesh(o.data)
        ouv = ob.loops.layers.uv.verify()
        for f in ob.faces:
            tw = wb.faces[kd.find(f.calc_center_median())[1]]
            for lo in f.loops:
                best = min(tw.loops, key=lambda lw: (lw.vert.co - lo.vert.co).length_squared)
                lo[ouv].uv = best[wuv].uv
        ob.to_mesh(o.data)
        ob.free()
        wb.free()
    for d in subs.values():
        bpy.data.objects.remove(d, do_unlink=True)
    img = bpy.data.images.new(MODEL + "_bake", BAKE_RES, BAKE_RES, alpha=False, float_buffer=False)
    img.generated_color = (1.0, 0.0, 0.0, 1.0)
    img.colorspace_settings.name = "Non-Color"
    mat = bpy.data.materials.new(MODEL + "_bake")
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    emi = nt.nodes.new("ShaderNodeEmission")
    ao = nt.nodes.new("ShaderNodeAmbientOcclusion")
    ao.samples = 16
    ao.inputs["Distance"].default_value = BAKE_AO
    bev = nt.nodes.new("ShaderNodeBevel")
    bev.samples = 8
    bev.inputs["Radius"].default_value = BEVEL_R
    geo = nt.nodes.new("ShaderNodeNewGeometry")
    dot = nt.nodes.new("ShaderNodeVectorMath")
    dot.operation = "DOT_PRODUCT"
    nt.links.new(bev.outputs["Normal"], dot.inputs[0])
    nt.links.new(geo.outputs["Normal"], dot.inputs[1])
    edge = nt.nodes.new("ShaderNodeMapRange")  # (the dot: 0.97 and up (flat) -> 0 .. 0.8 (a hard edge) -> 1)
    edge.inputs["From Min"].default_value = 0.97
    edge.inputs["From Max"].default_value = 0.88  # (a hard edge full sooner (was 0.8): a brighter, crisper line, CAVITY below)
    nt.links.new(dot.outputs["Value"], edge.inputs["Value"])
    # CAVITY (the Developer 2026-11-11: "why does it look so much nicer in Blender": its workbench cavity, creases dark and ridges
    # bright): a second, short occlusion (CAVITY_AO m) multiplied into R darkens the creases sharply where the long one only shades
    # them softly, and G drops the edges deep in an enclosed crease, so a ridge reads lit and a crease dark; the
    # edge band itself harder (the map's 0.88). No runtime cost: the same two channels.
    ao2 = nt.nodes.new("ShaderNodeAmbientOcclusion")
    ao2.samples = 16
    ao2.inputs["Distance"].default_value = CAVITY_AO
    ao_r = nt.nodes.new("ShaderNodeMath")
    ao_r.operation = "MULTIPLY"
    nt.links.new(ao.outputs["AO"], ao_r.inputs[0])
    nt.links.new(ao2.outputs["AO"], ao_r.inputs[1])
    convex = nt.nodes.new("ShaderNodeMapRange")  # (only a deep, enclosed crease (short occlusion 0.3 and under) loses it: the F-4's plates overlap, and a stricter test took most ridges for creases)
    convex.interpolation_type = "SMOOTHSTEP"
    convex.inputs["From Min"].default_value = 0.3
    convex.inputs["From Max"].default_value = 0.55
    nt.links.new(ao2.outputs["AO"], convex.inputs["Value"])
    ridge = nt.nodes.new("ShaderNodeMath")
    ridge.operation = "MULTIPLY"
    nt.links.new(edge.outputs["Result"], ridge.inputs[0])
    nt.links.new(convex.outputs["Result"], ridge.inputs[1])
    comb = nt.nodes.new("ShaderNodeCombineColor")
    nt.links.new(ao_r.outputs["Value"], comb.inputs["Red"])
    nt.links.new(ridge.outputs["Value"], comb.inputs["Green"])
    nt.links.new(_panel_lines(nt), comb.inputs["Blue"])
    nt.links.new(comb.outputs["Color"], emi.inputs["Color"])
    nt.links.new(emi.outputs["Emission"], out.inputs["Surface"])
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = img
    nt.nodes.active = tex
    for o in obs:
        o.data.materials.clear()
        o.data.materials.append(mat)
    sc.render.engine = "CYCLES"
    sc.cycles.samples = BAKE_SAMPLES
    sc.cycles.device = "CPU"
    sc.render.bake.margin = 6
    first = True
    by_part = {}
    for o in obs:
        by_part.setdefault(o.name.split("_")[0], []).append(o)
    for part, its in by_part.items():
        grp = next((g for g in BAKE_GROUPS if part in g), {part})
        for o in obs:
            o.hide_render = o.name.split("_")[0] not in grp
        bpy.ops.object.select_all(action="DESELECT")
        for o in its:
            o.select_set(True)
        bpy.context.view_layer.objects.active = its[0]
        bpy.ops.object.bake(type="EMIT", use_clear=first, margin=6)
        first = False
        print("F4 BAKE: %s (%d objects)" % (part, len(its)))
    for o in obs:
        o.hide_render = False
        o.data.materials.clear()
    img.filepath_raw = os.path.join(OUT, MODEL + "_bake.png")
    img.file_format = "PNG"
    img.save()
    print("F4 BAKE: %s (%d px)" % (img.filepath_raw, BAKE_RES))


# HANDS (the Developer 2026-11-11: "a proper finger skeleton on the hand of the Gekishin (we'd just reuse it for other mechs)"): the
# fingers' table for the game's skeleton (scripts/tsf_hands.gd), each side in its hand's frame (the "hand<side>" part's: the wrist at
# the origin, Godot's axes): every segment's part and joint, each finger's hinge, the thumb's swing axis, the curls the model has at
# rest (tools/blender/tsf_hands.py: the shared poses are absolute curls), and the fist's hole (its middle and axis) for the grips.
import sys as _sys
_sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import tsf_hands
HANDS = {}
for s_, g_ in (("L", "l"), ("R", "r")):
    wr_, qf_ = FR["hand" + g_]
    lay = tsf_hands.layout(rig, s_)

    def hp(v):
        return [round(x, 4) for x in qf_ @ G(v - wr_)]

    def hd(v):
        return [round(x, 4) for x in (qf_ @ G(v)).normalized()]

    fingers = {}
    pts = []
    for nm, fd in lay["fingers"].items():
        segs = []
        for bn in fd["bones"]:
            b = BN[bn]
            segs.append({"part": "fing%s%s%s" % (g_, bn[6], bn[8]), "head": hp(b.head_local), "tail": hp(b.tail_local)})
            if nm != "thumb":
                pts += [b.head_local.copy(), b.tail_local.copy()]
        fingers[nm] = {"segs": segs, "hinge": hd(fd["hinge"]), "swing_axis": hd(fd["swing_axis"]), "rest": [round(c, 2) for c in fd["rest"]]}
    # (the fist's hole: the four fingers' joints seen down the mean hinge, a circle through them; its middle along the axis theirs)
    ax = sum((lay["fingers"][n]["hinge"] for n in ("index", "middle", "ring", "pinky")), Vector()).normalized()
    u = ax.orthogonal().normalized()
    w = ax.cross(u)
    o = sum(pts, Vector()) / len(pts)
    A = np.array([[2 * (p - o).dot(u), 2 * (p - o).dot(w), 1.0] for p in pts])
    bb = np.array([(p - o).dot(u) ** 2 + (p - o).dot(w) ** 2 for p in pts])
    cu, cw, cc = np.linalg.lstsq(A, bb, rcond=None)[0]
    centre = o + u * cu + w * cw
    radius = math.sqrt(max(cc + cu * cu + cw * cw, 0.0))
    HANDS[g_] = {"palm": "hand" + g_, "palm_dir": hd(lay["palm_dir"]), "fingers": fingers,
                 "fist": {"centre": hp(centre), "axis": hd(ax), "radius": round(radius, 3)}}
    print("F4HANDS", g_, "fist centre", HANDS[g_]["fist"]["centre"], "axis", HANDS[g_]["fist"]["axis"], "radius %.2f" % radius,
          "rest curls", {n: [round(c) for c in f["rest"]] for n, f in fingers.items()})
# a fresh scene with only the export: Godot's coordinates put back through the exporter's own mapping (glTF y up)
for o in list(bpy.data.objects):
    bpy.data.objects.remove(o)
tris = 0
made = []
for (part, col), (vs, fs) in sorted(buckets.items()):
    me = bpy.data.meshes.new("%s_%s" % (part, col))
    # (built in the rest pose for the bake, every part where it stands on the machine; moved onto its own joint after)
    me.from_pydata([(v.x, -v.z, v.y) for v in (wbuckets[(part, col)] if BAKE else vs)], [], fs)
    me.update()
    ob = bpy.data.objects.new("%s_%s" % (part, col), me)
    bpy.context.scene.collection.objects.link(ob)
    made.append((ob, vs, (part, col)))
    if BAKE:  # (the part's own frame for the panel lines: each corner's point, its face's normal)
        pl = [(v.x, -v.z, v.y) for v in vs]
        pn = [None] * len(pl)
        for f in fs:
            a, b, c = (Vector(pl[f[0]]), Vector(pl[f[1]]), Vector(pl[f[2]]))
            n = (b - a).cross(c - a).normalized()
            for i in f:
                pn[i] = n
        for nm, vals in (("pl", pl), ("pn", [tuple(n) if n else (0.0, 0.0, 1.0) for n in pn])):
            at = me.attributes.new(nm, "FLOAT_VECTOR", "POINT")
            at.data.foreach_set("vector", [c for v in vals for c in v])
    tris += sum(len(f) - 2 for f in fs)
if BAKE:
    bake_atlas([o for o, _, _ in made])
    for ob, vs, _ in made:
        ob.data.vertices.foreach_set("co", [c for v in vs for c in (v.x, -v.z, v.y)])
        ob.data.update()
smooth_n = 0
for ob, vs, key in made:
    bn = bnorms.get(key, [])
    if SMOOTH and len(bn) == len(vs):  # (the vents' added boxes: no corner normals, flat as before)
        ob.data.shade_smooth()
        ob.data.normals_split_custom_set_from_vertices([(n.x, -n.z, n.y) for n in bn])
        smooth_n += 1
print("F4SMOOTH custom normals on %d of %d meshes" % (smooth_n, len(made)))
bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, MODEL + "_torso.glb"), export_format="GLB", export_apply=True, export_normals=True, export_materials="NONE")
for o in list(bpy.data.objects):
    bpy.data.objects.remove(o)
e = bpy.data.objects.new("unitl_none", None)
bpy.context.scene.collection.objects.link(e)
bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, MODEL + "_jump.glb"), export_format="GLB")
print("F4EXPORT parts", sorted({p for p, _ in buckets}), "tris", tris)

with open(os.path.join(OUT, MODEL + "_hands.json"), "w", encoding="utf-8") as f_:
    json.dump({"about": "The hands' finger skeleton for the game (tools/blender/f4_game_export.py HANDS; scripts/tsf_hands.gd): per side, in the hand part's frame.", "sides": HANDS}, f_, indent=1)

# the joint table, Godot's frame, the right side (+x)
nz = None
for o in []:
    pass


def r3(v):
    return "Vector3(%.3f, %.3f, %.3f)" % (v.x, v.y, v.z)


sh, el, wr = H("upper_arm.R"), H("forearm.R"), H("hand.R")
hp, kn, an = H("thigh.R"), H("shin.R"), H("foot.R")
print("F4RIG hip_height %.3f" % (P.z - SOLE))
nr, pr = NOZZLE["r"]
print("F4RIG unit_arm", r3(G(H("unit_mount.R") - P)))
print("F4RIG unit", r3(G(pr - P)), "unit_nozzle", r3(Vector((0.0, nr.y, nr.z))), "(x of the nozzles: l %.3f r %.3f)" % (NOZZLE["l"][0].x, nr.x))
print("F4RIG torso", r3(G(S0 - P)), "head", r3(G(NK - S0)), "arm", r3(G(sh - S0)))
print("F4RIG elbow %.3f grip %.3f leg %s" % ((el - sh).length * UPPER_K, (wr - el).length, r3(G(hp - P))))
print("F4RIG thigh_l %.3f shin_l %.3f ankle_h %.3f" % ((kn - hp).length, (an - kn).length, an.z - SOLE))
