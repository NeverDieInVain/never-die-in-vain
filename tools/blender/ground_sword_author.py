# THE GROUND SWORD STYLE's authored moves (the Developer 2026-11-28: "work on sword animations for all styles fighting on the
# ground, proper human analogous animations and reasonably agile, that will be the ground sword style"). The cuts come from
# motion capture (Quaternius UAL2 one-handed, Mixamo Great Sword two-handed: tools/blender/mocap_sword_keys.py); what no capture
# had is authored here, on the same humanoid (UAL2's armature), as a swordsman moves: the guard stances (the feet set, the weight
# breathing over them), the footwork (sidesteps, the retreat, the advance: the leading foot first, the other following, the hips
# carried between), and the thrusts (chambered at the hip, the lunge onto the front foot, the arm(s) driven out, recovered back).
#
# Each move is keyed on control empties (feet and hands on two-bone IK, the hands turned to the blade, the pelvis and the chest
# set directly), baked to its own action (GS_<name>) and saved to assets/anim/ground/src/ground_sword_moves.blend; then
# tools/blender/mocap_sword_keys.py reads each action off that .blend into keys the game plays (tools/ground_sword_build.sh).
#
#   blender -b -P tools/blender/ground_sword_author.py -- [<out.blend>] [--sheet=<dir>]
#
# Units: the human's metres; the man stands at the origin facing -Y (Blender's), his right is -X, up +Z. Keys write
# (right, forward, up) and turn them. Feet: ankle on the ground plane (+ lift), toe's turn (deg, + left). Pelvis: offset from
# its rest, its turn (deg, + left), lean (deg, + forward). Chest: twist on the hips (deg, + left), lean (deg, + forward). Hands:
# in the chest's frame from the shoulders' middle (right, forward, up); the blade's way D and an edge hint in the body's (the hips'
# facing, level).
import bpy, sys, math, os
from mathutils import Vector, Matrix, Quaternion

ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OUT = next((a for a in ARGS if a.endswith(".blend")), "assets/anim/ground/src/ground_sword_moves.blend")
SHEET = next((a[8:] for a in ARGS if a.startswith("--sheet=")), "")
SRC = "assets/quaternius/ual2/UAL2.glb"
FPS = 30


def W(r, f, u):  # (right, forward, up) -> Blender world
    return Vector((-r, -f, u))


bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=SRC)
arm = next(o for o in bpy.data.objects if o.type == 'ARMATURE')
for o in list(bpy.data.objects):  # (only the armature and its skin are wanted)
    if o.type not in ('ARMATURE', 'MESH'):
        bpy.data.objects.remove(o)
for a in list(bpy.data.actions):  # (the library's 120 actions aren't ours to keep in this file)
    bpy.data.actions.remove(a)
sc = bpy.context.scene
sc.render.fps = FPS
bpy.context.view_layer.objects.active = arm
arm.animation_data_create()
PB = arm.pose.bones
MW = arm.matrix_world.copy()
MWI = MW.inverted()
REST = {b.name: (MW @ b.matrix_local) for b in arm.data.bones}  # world rest matrices
ANKLE_Z = REST["foot_l"].translation.z
ARM_LEN = (REST["upperarm_r"].translation - REST["lowerarm_r"].translation).length + (REST["lowerarm_r"].translation - REST["hand_r"].translation).length


def empty(name):
    e = bpy.data.objects.new(name, None)
    sc.collection.objects.link(e)
    e.empty_display_size = 0.05
    e.rotation_mode = 'QUATERNION'
    return e


CTL = {n: empty("ctl_" + n) for n in ("foot_l", "foot_r", "hand_l", "hand_r", "pole_knee_l", "pole_knee_r", "pole_el_l", "pole_el_r")}


def rig():
    """The IK and turn constraints (made afresh for each move: the bake clears them)."""
    for side in ("l", "r"):
        c = PB["calf_" + side].constraints.new('IK')
        c.target, c.pole_target, c.chain_count, c.pole_angle = CTL["foot_" + side], CTL["pole_knee_" + side], 2, math.radians(-90)
        c = PB["foot_" + side].constraints.new('COPY_ROTATION')
        c.target = CTL["foot_" + side]
        c = PB["lowerarm_" + side].constraints.new('IK')
        c.target, c.pole_target, c.chain_count, c.pole_angle = CTL["hand_" + side], CTL["pole_el_" + side], 2, math.radians(-90 if side == "r" else -90)
        c = PB["hand_" + side].constraints.new('COPY_ROTATION')
        c.target = CTL["hand_" + side]


# The hands' local axes, found on the rest pose: which way the knuckles (index to pinky root: the blade, out of the thumb side for
# the right hand) and the fingers (wrist to the middle knuckle: the edge) run in each hand bone's own frame.
def hand_axes(side):
    rm = REST["hand_" + side].to_3x3()
    kn = (REST["index_01_" + side].translation - REST["pinky_01_" + side].translation).normalized()
    fg = (REST["middle_01_" + side].translation - REST["hand_" + side].translation)
    fg = (fg - kn * fg.dot(kn)).normalized()
    inv = rm.inverted()
    return (inv @ kn).normalized(), (inv @ fg).normalized(), rm


HAX = {s: hand_axes(s) for s in ("l", "r")}


def hand_rot(side, d, e):
    """The hand bone's world turn that puts its knuckles along d and its fingers along e (both world, e square to d)."""
    kl, fl, rm = HAX[side]
    if side == "l":
        d = -d  # (the left hand's knuckles run the other way along the grip: the blade out of its thumb side too)
    # (the bone frame: kl -> d, fl -> e)
    src = Matrix((kl, fl, kl.cross(fl))).transposed()
    dst = Matrix((d, e, d.cross(e))).transposed()
    return (dst @ src.inverted()).to_quaternion()


def lerp(a, b, t):
    return a + (b - a) * t


GUARDS = {
    # feet: (right, forward), toe turn (+ left); pelvis drop (m), chest twist / lean; the hand where a swordsman of each style holds it
    "1h": {"fr": ((0.13, 0.21), -4.0), "fl": ((-0.15, -0.21), 32.0), "drop": 0.07, "tw": -10.0, "ln": 6.0,
           "hr": ((0.22, 0.34, -0.30), (0.0, 0.55, 0.83)), "hl": ((-0.30, -0.05, -0.38), None)},
    "2h": {"fl": ((-0.12, 0.22), 4.0), "fr": ((0.15, -0.20), -30.0), "drop": 0.08, "tw": 12.0, "ln": 5.0,
           "hr": ((0.22, 0.12, -0.05), (-0.25, -0.25, 0.93)), "two": True},
    "dual": {"fr": ((0.17, 0.09), -12.0), "fl": ((-0.17, -0.09), 14.0), "drop": 0.08, "tw": -4.0, "ln": 7.0,
             "hr": ((0.26, 0.30, -0.30), (0.1, 0.6, 0.79)), "hl": ((-0.26, 0.30, -0.30), (-0.1, 0.6, 0.79))},
}


def base(style):
    """The guard of a style as a key (every move starts and ends in it)."""
    g = GUARDS[style]
    k = {"pel": (0.0, 0.0, -g["drop"]), "py": 0.0, "pl": 0.0, "tw": g["tw"], "ln": g["ln"],
         "fl": (g["fl"][0][0], g["fl"][0][1], 0.0), "yl": g["fl"][1], "fr": (g["fr"][0][0], g["fr"][0][1], 0.0), "yr": g["fr"][1],
         "hr": g["hr"][0], "dr": g["hr"][1], "two": g.get("two", False)}
    if "hl" in g:
        k["hl"] = g["hl"][0]
        k["dl"] = g["hl"][1]
    return k


def key(k0, **ch):
    k = dict(k0)
    k.update(ch)
    return k


def add(a, b):
    return tuple(x + y for x, y in zip(a, b))


# --- the moves: (name, [(t, key), ...], loop) ----------------------------------------------------------------------------------
def guard_loop(style):
    """The guard held: the weight breathing down and a little forward over the front foot and back (a loop, ~2.4 s)."""
    g = base(style)
    lo = key(g, pel=add(g["pel"], (0.0, 0.015, -0.018)), ln=g["ln"] + 2.5, tw=g["tw"] + 1.5)
    return [(0.0, g), (1.2, lo), (2.4, g)]


def step(style, way):
    """A quick footwork step that way ('l', 'r', 'b', 'f'): the foot on that side leads (the front one forward, the rear one back),
    the hips carried after it, the other foot following back into the guard's spacing ~0.42 m on."""
    g = base(style)
    D = 0.42
    v = {"l": (-D, 0.0), "r": (D, 0.0), "f": (0.0, D), "b": (0.0, -D)}[way]
    fwd_foot = "fr" if g["fr"][1] > g["fl"][1] else "fl"  # (the front foot)
    lead = {"l": "fl", "r": "fr", "f": fwd_foot, "b": ("fl" if fwd_foot == "fr" else "fr")}[way]
    trail = "fr" if lead == "fl" else "fl"
    lift = 0.07
    ks = [(0.0, g)]
    # (the weight onto the trailing foot: the hips dip and lean a touch away, so the lead foot comes up light)
    w1 = key(g, pel=add(g["pel"], (-v[0] * 0.06, -v[1] * 0.06, -0.02)))
    ks.append((0.08, w1))
    # (the lead foot up and going, the hips following it)
    l2 = add(g[lead], (v[0] * 0.55, v[1] * 0.55, lift))
    ks.append((0.18, key(w1, **{lead: l2, "pel": add(g["pel"], (v[0] * 0.30, v[1] * 0.30, -0.03))})))
    # (planted: the hips low between the feet)
    l3 = add(g[lead], (v[0], v[1], 0.0))
    k3 = key(g, **{lead: l3, "pel": add(g["pel"], (v[0] * 0.62, v[1] * 0.62, -0.04))})
    ks.append((0.27, k3))
    # (the trailing foot drawn after it, the hips over into the guard)
    t4 = add(g[trail], (v[0] * 0.5, v[1] * 0.5, lift * 0.8))
    ks.append((0.37, key(k3, **{trail: t4, "pel": add(g["pel"], (v[0] * 0.9, v[1] * 0.9, -0.025))})))
    end = key(g, **{lead: l3, trail: add(g[trail], (v[0], v[1], 0.0)), "pel": add(g["pel"], (v[0], v[1], 0.0))})
    ks.append((0.46, end))
    ks.append((0.56, end))
    return ks


def thrust(style):
    """The thrust: chambered back at the hip, point on; the lunge onto the front foot as the arm(s) drive the point out level
    to the full reach; held a beat; recovered back onto the guard."""
    g = base(style)
    two = style == "2h"
    front = "fl" if two else "fr"
    rear = "fr" if two else "fl"
    lunge = 0.50 if not two else 0.44
    # chamber: the hand drawn back by the right hip, the point forward and a touch up; the hips back onto the rear foot
    ch = key(g, pel=add(g["pel"], (0.0, -0.05, -0.03)), tw=g["tw"] - (16.0 if not two else 10.0), ln=g["ln"] + 2.0,
             hr=(0.20, 0.02, -0.42) if not two else (0.22, 0.05, -0.45), dr=(-0.05, 1.0, 0.12))
    if "hl" in g and not two:
        ch["hl"] = (-0.32, -0.10, -0.30)
    # the drive: the front foot up and out, the hips going with it
    dr1 = key(ch, **{front: add(g[front], (0.0, lunge * 0.55, 0.08)), "pel": add(g["pel"], (0.0, lunge * 0.3, -0.06)),
                     "tw": g["tw"] + (10.0 if not two else 4.0), "ln": g["ln"] + 8.0,
                     "hr": (0.12, 0.38, -0.25) if not two else (0.12, 0.35, -0.28), "dr": (-0.03, 1.0, 0.04)})
    # full extension: planted on the front foot in the lunge, the rear leg straight, the point level at the full reach
    ext = key(dr1, **{front: add(g[front], (0.0, lunge, 0.0)), "pel": add(g["pel"], (0.0, lunge * 0.55, -0.12)),
                      "tw": g["tw"] + (28.0 if not two else 8.0), "ln": g["ln"] + 14.0,
                      "hr": (0.06, 0.58, -0.10) if not two else (0.06, 0.50, -0.16), "dr": (-0.02, 1.0, -0.02)})
    if "hl" in g and not two:
        ext["hl"] = (-0.45, -0.25, -0.15)  # (the free arm back for the balance)
    hold = key(ext, pel=add(ext["pel"], (0.0, 0.01, -0.005)))
    # recovered: the front foot pushed back, the hips back over the guard
    rc = key(g, **{front: add(g[front], (0.0, lunge * 0.4, 0.06)), "pel": add(g["pel"], (0.0, lunge * 0.25, -0.05)), "ln": g["ln"] + 6.0,
                   "hr": (0.16, 0.36, -0.28), "dr": (0.0, 0.85, 0.5)})
    return [(0.0, g), (0.16, ch), (0.30, dr1), (0.40, ext), (0.52, hold), (0.74, rc), (0.96, g)]


MOVES = []
for st in ("1h", "2h", "dual"):
    MOVES.append(("guard_" + st, guard_loop(st)))
    for w in ("l", "r", "b", "f"):
        MOVES.append(("step_%s_%s" % (w, st), step(st, w)))
for st in ("1h", "2h"):
    MOVES.append(("thrust_" + st, thrust(st)))


# --- posing a key -----------------------------------------------------------------------------------------------------------------
def set_pb_world(name, m):
    PB[name].matrix = MWI @ m
    bpy.context.view_layer.update()


def chest_frame():
    """The chest's frame as mocap_sword_keys reads it: x right, y up, z back; origin the shoulders' middle (world)."""
    rs = MW @ PB["upperarm_r"].head
    ls = MW @ PB["upperarm_l"].head
    rc = (rs - ls).normalized()
    uc = (MW @ PB["neck_01"].head) - (MW @ PB["spine_01"].head)
    uc = (uc - rc * uc.dot(rc)).normalized()
    fc = uc.cross(rc).normalized()
    return (rs + ls) * 0.5, rc, uc, fc


def pose(k):
    """Sets the armature (pelvis, spine) and the control empties for key k (the IK does the limbs)."""
    for n in ("pelvis", "spine_01", "spine_02", "spine_03"):
        PB[n].matrix_basis = Matrix.Identity(4)
    bpy.context.view_layer.update()
    pr = REST["pelvis"]
    hd = pr.translation
    rot = Matrix.Rotation(math.radians(k["py"]), 4, 'Z') @ Matrix.Rotation(math.radians(k["pl"]), 4, 'X')
    m = Matrix.Translation(hd + W(*k["pel"])) @ rot @ Matrix.Translation(-hd) @ pr
    set_pb_world("pelvis", m)
    # (the chest's twist and lean spread over the three spine bones, each about its own head)
    for n in ("spine_01", "spine_02", "spine_03"):
        cur = MW @ PB[n].matrix
        h = cur.translation.copy()
        up_ax = Vector((0, 0, 1))
        r_ax = (MW @ PB["pelvis"].matrix).to_3x3() @ Vector((1, 0, 0))  # (the pelvis' x: the man's left; lean forward is about it, +)
        q = Matrix.Rotation(math.radians(k["tw"] / 3.0), 4, up_ax) @ Matrix.Rotation(math.radians(k["ln"] / 3.0), 4, r_ax.normalized())
        set_pb_world(n, Matrix.Translation(h) @ q @ Matrix.Translation(-h) @ cur)
    # feet
    for s in ("l", "r"):
        f = k["f" + s]
        CTL["foot_" + s].location = W(f[0], f[1], 0.0) + Vector((0, 0, ANKLE_Z + f[2]))
        CTL["foot_" + s].rotation_quaternion = (Matrix.Rotation(math.radians(k["y" + s]), 3, 'Z') @ REST["foot_" + s].to_3x3()).to_quaternion()
        yaw = math.radians(k["y" + s])
        fwd = Vector((-math.sin(-yaw), -math.cos(yaw), 0.0))
        CTL["pole_knee_" + s].location = CTL["foot_" + s].location + Vector((0, 0, 0.45)) + W(0, 0.7, 0)
    # hands, in the chest's frame
    o, rc, uc, fc = chest_frame()
    C = lambda v: rc * v[0] + fc * v[1] + uc * v[2]
    # (the blade's way in the body's frame: the hips' facing, level; so a thrust's point stays on what's ahead whatever the chest's
    # twist and lean do)
    yb = math.radians(k["py"])
    bx, bf = W(1, 0, 0), W(0, 1, 0)
    bx, bf = Matrix.Rotation(yb, 3, 'Z') @ bx, Matrix.Rotation(yb, 3, 'Z') @ bf
    B = lambda v: bx * v[0] + bf * v[1] + Vector((0, 0, 1)) * v[2]
    d = B(k["dr"]).normalized()
    eh = B(k.get("eh", (0.0, 1.0, -0.3)))
    e = (eh - d * eh.dot(d))
    if e.length < 1e-3:
        e = Vector((0, 0, -1)) - d * Vector((0, 0, -1)).dot(d)
    e.normalize()
    hr = o + C(k["hr"])
    CTL["hand_r"].location = hr
    CTL["hand_r"].rotation_quaternion = hand_rot("r", d, e)
    if k.get("two"):
        CTL["hand_l"].location = hr - d * 0.11  # (the left hand under the right on the grip)
        CTL["hand_l"].rotation_quaternion = hand_rot("l", d, e)
    else:
        CTL["hand_l"].location = o + C(k.get("hl", (-0.28, 0.1, -0.35)))
        dl = B(k["dl"]).normalized() if k.get("dl") else B((0.0, 0.3, -1.0)).normalized()
        el = B((0.0, 1.0, 0.0))
        el = (el - dl * el.dot(dl)).normalized()
        CTL["hand_l"].rotation_quaternion = hand_rot("l", dl, el)
    for s in ("l", "r"):
        CTL["pole_el_" + s].location = o + C(((0.5 if s == "r" else -0.5), -0.45, -0.4))
    bpy.context.view_layer.update()


_qprev = {}


def keyframe(fr):
    # (each turn keyed on the same side of the quaternion sphere as the last: q and -q are the same turn, but keyed across the
    # sign the curves between them swing the long way round, the blade spun through 180 degrees in a frame)
    for n, e in CTL.items():
        q = e.rotation_quaternion.copy()
        if n in _qprev and q.dot(_qprev[n]) < 0.0:
            q.negate()
            e.rotation_quaternion = q
        _qprev[n] = q
    for n in ("pelvis", "spine_01", "spine_02", "spine_03"):
        PB[n].keyframe_insert("location", frame=fr)
        PB[n].rotation_mode = 'QUATERNION'
        q = PB[n].rotation_quaternion.copy()
        if n in _qprev and q.dot(_qprev[n]) < 0.0:
            q.negate()
            PB[n].rotation_quaternion = q
        _qprev[n] = q
        PB[n].keyframe_insert("rotation_quaternion", frame=fr)
    for e in CTL.values():
        e.keyframe_insert("location", frame=fr)
        e.keyframe_insert("rotation_quaternion", frame=fr)


def clear_anim():
    _qprev.clear()
    arm.animation_data.action = None
    for e in CTL.values():
        if e.animation_data:
            e.animation_data_clear()
    for b in PB:
        b.matrix_basis = Matrix.Identity(4)
        for c in list(b.constraints):
            b.constraints.remove(c)


made = []
for name, keys in MOVES:
    clear_anim()
    rig()
    last = 0
    for t, k in keys:
        fr = 1 + int(round(t * FPS))
        pose(k)
        keyframe(fr)
        last = fr
    # (the bake: each frame's visual pose of every bone, the constraints cleared; the action named for the move)
    bpy.ops.object.mode_set(mode='POSE')
    for b in PB:
        if hasattr(b, "select"):
            b.select = True  # (Blender 5: the pose bone's own)
        else:
            b.bone.select = True
    bpy.ops.nla.bake(frame_start=1, frame_end=last, only_selected=False, visual_keying=True, clear_constraints=True,
                     use_current_action=False, bake_types={'POSE'})
    bpy.ops.object.mode_set(mode='OBJECT')
    act = arm.animation_data.action
    act.name = "GS_" + name
    act.use_fake_user = True
    made.append((act.name, last))
    print("GROUND SWORD %s: %d frames (%.2f s)" % (act.name, last, (last - 1) / FPS))
clear_anim()
for e in CTL.values():
    bpy.data.objects.remove(e)
os.makedirs(os.path.dirname(OUT), exist_ok=True)
bpy.ops.wm.save_as_mainfile(filepath=os.path.abspath(OUT))
print("GROUND SWORD saved %s (%d actions)" % (OUT, len(made)))

if SHEET:  # (a look at each: 6 frames of the man, the blade a box off the right fist)
    os.makedirs(SHEET, exist_ok=True)
    bpy.ops.mesh.primitive_cube_add(size=1)
    blade = bpy.context.object
    sc.render.engine = 'BLENDER_WORKBENCH'
    sc.render.resolution_x, sc.render.resolution_y = 200, 260
    cd = bpy.data.cameras.new("c")
    cam = bpy.data.objects.new("c", cd)
    sc.collection.objects.link(cam)
    sc.camera = cam
    cd.type = 'ORTHO'
    cd.ortho_scale = 3.0
    for an, last in made:
        arm.animation_data.action = bpy.data.actions[an]
        if hasattr(arm.animation_data, "action_slot") and bpy.data.actions[an].slots:
            arm.animation_data.action_slot = bpy.data.actions[an].slots[0]
        for i in range(6):
            fr = 1 + (last - 1) * i / 5.0
            sc.frame_set(int(fr), subframe=fr - int(fr))
            H = MW @ PB["hand_r"].head
            kn = ((MW @ PB["index_01_r"].head) - (MW @ PB["pinky_01_r"].head)).normalized()
            blade.location = H + kn * 0.5
            blade.scale = (0.03, 0.03, 1.0)
            blade.rotation_mode = 'QUATERNION'
            blade.rotation_quaternion = Vector((0, 0, 1)).rotation_difference(kn)
            for vn, dv in (("q", Vector((0.7, -1.0, 0.3))), ("s", Vector((1.0, 0.0, 0.15)))):
                dv.normalize()
                cam.location = Vector((0, 0, 0.9)) + dv * 10
                cam.rotation_mode = 'QUATERNION'
                cam.rotation_quaternion = (-dv).to_track_quat('-Z', 'Y')
                sc.render.filepath = os.path.join(SHEET, "%s_%s_%d.png" % (an, vn, i))
                bpy.ops.render.render(write_still=True)
