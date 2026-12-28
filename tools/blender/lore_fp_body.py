"""THE LORE COCKPIT'S FIRST-PERSON BODY (the Developer 2026-11-18: "now build a first person body for it, you could re-use
existing body but it doesnt have proper fingers").

blender -b --python tools/blender/lore_fp_body.py -- [--shots=<dir>]
  The boarding pilot (assets/pilots/set4/hardsuit_hd_rigged.glb: the lobby's hardsuit, fully rigged, three joints a finger)
  seated as lore_block.py seats it (its numbers from tools/blender/data/lore_pilot_pose.json: scale, recline, thighs, shins,
  the eye on the cockpit eye), then:
    the arms reached onto the sticks (two-bone IK, the elbow out and down) so each hand closes on its D's back bar (the
      grip's position and frame from the same json: lore_block.py writes them);
    the hand turned to the grip (forward, the index on top), the four fingers curled round the bar, the thumb up over the
      top onto the hat switch;
    the head and neck cut away (first person: the eye sits inside them);
    the seated pose applied as the rig's rest pose, the transforms applied (cockpit space, identity), the mesh re-skinned.
  out: assets/cockpit/lore_fp_body.glb (the rig + the skinned body, its texture), assets/cockpit/src/lore_fp_body.blend.
"""
import bmesh
import bpy
import json
import math
import os
import sys
import mathutils

a = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
AVATAR = os.path.join(ROOT, "assets", "pilots", "set4", "hardsuit_hd_rigged.glb")
POSE = json.load(open(os.path.join(ROOT, "tools", "blender", "data", "lore_pilot_pose.json")))
OUT = os.path.join(ROOT, "assets", "cockpit", "lore_fp_body.glb" if "--hands=" not in " ".join(a) else "lore_fp_body_%s.glb" % next(x.split("=", 1)[1] for x in a if x.startswith("--hands=")))
HANDS = next((x.split("=", 1)[1] for x in a if x.startswith("--hands=")), "mitten")  # mitten (the pilot model's own, the Developer 2026-12-14: "replace the mangled hands in the lore cockpit ... just hands from the existing model (mitten ones), they dont need to work") | glove | ual | classic (2026-11-18: "try quaternius and old cockpit hands both, compare")
SHOTS = next((os.path.abspath(x.split("=", 1)[1]) for x in a if x.startswith("--shots=")), "")
V = mathutils.Vector
HEAD_K = 0.85
FINGERS = ("index", "middle", "ring", "pinky")
CURL = (55.0, 60.0, 45.0)  # degrees: each finger joint's bend, root to tip (relative to its parent: round a ~2 cm bar)


def bl(p):  # game -> Blender
    return V((p[0], -p[2], p[1]))


def gm(p):
    return [round(p[0], 4), round(p[2], 4), round(-p[1], 4)]


bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=AVATAR)
for o in list(bpy.context.scene.objects):
    if o.type == "MESH" and o.name.startswith("Icosphere"):
        bpy.data.objects.remove(o)
arm = next(o for o in bpy.context.scene.objects if o.type == "ARMATURE")
body = next(o for o in bpy.context.scene.objects if o.type == "MESH")

# (the hardsuit rig's thumb bones are misplaced: its chain runs ~0.4 m from the hand, down past the hip; the master rig's
# (apose_web_rigged: the same hand) thumb put in their place, mirrored for the right; the thumb's own Meshy mesh goes with
# the hand, and the glove's thumb is skinned to these)
THUMB_L = [(0.365, -0.075, 0.933), (0.365, -0.08, 0.911), (0.366, -0.083, 0.893), (0.366, -0.086, 0.877), (0.367, -0.09, 0.861)]
bpy.context.view_layer.objects.active = arm
bpy.ops.object.mode_set(mode="EDIT")
_inv = arm.matrix_world.inverted()
for s_, sxx in (("l", 1.0), ("r", -1.0)):
    pts_ = [V((sxx * x, y, z)) for (x, y, z) in THUMB_L]
    for i_, nm_ in enumerate(("thumb_01_", "thumb_02_", "thumb_03_", "thumb_04_leaf_")):
        eb = arm.data.edit_bones.get(nm_ + s_)
        if eb is None:
            continue
        eb.head = _inv @ pts_[i_]
        eb.tail = _inv @ pts_[i_ + 1]
bpy.ops.object.mode_set(mode="OBJECT")

if HANDS == "mitten":  # (the pilot model's own hand, all of it on the hand bone: modelled half closed, its fingers fused; bent on the finger bones it crumples)
    for s_ in ("l", "r"):
        hg = body.vertex_groups["hand_" + s_]
        fg = {g.index for g in body.vertex_groups if g.name.endswith("_" + s_) and g.name.split("_")[0] in FINGERS + ("thumb",)}
        for v_ in body.data.vertices:
            w_ = sum(g.weight for g in v_.groups if g.group in fg)
            if w_ > 0.0:
                w0_ = next((g.weight for g in v_.groups if g.group == hg.index), 0.0)
                for k_ in [g.group for g in v_.groups if g.group in fg]:
                    body.vertex_groups[k_].remove([v_.index])
                hg.add([v_.index], w_ + w0_, "REPLACE")


def world_verts(ob):
    dg = bpy.context.evaluated_depsgraph_get()
    ev = ob.evaluated_get(dg)
    me = ev.to_mesh()
    vs = [ob.matrix_world @ v.co for v in me.vertices]
    ev.to_mesh_clear()
    return vs


# --- seated exactly as lore_block.py seats it -----------------------------------------------------------------------
rest = world_verts(body)
EYE_H = 1.62
face = [v for v in rest if abs(v.x) < 0.04 and EYE_H - 0.04 < v.z < EYE_H + 0.04]
eye_rest = V((0.0, min(v.y for v in face) + 0.07, EYE_H))
head_rest = (arm.matrix_world @ arm.pose.bones["Head"].matrix).copy()
bpy.context.view_layer.objects.active = arm
bpy.ops.object.mode_set(mode="POSE")


def aim(name, d):
    pb = arm.pose.bones[name]
    bpy.context.view_layer.update()
    cur = arm.matrix_world @ pb.matrix
    head = cur.to_translation()
    y = (cur.to_3x3() @ V((0.0, 1.0, 0.0))).normalized()
    r = y.rotation_difference(V(d).normalized())
    new = mathutils.Matrix.Translation(head) @ r.to_matrix().to_4x4() @ cur.to_3x3().to_4x4()
    pb.matrix = arm.matrix_world.inverted() @ new
    bpy.context.view_layer.update()


def spin(name, axis, ang):
    """Turn a bone (and so its children) about a world axis through its head."""
    pb = arm.pose.bones[name]
    bpy.context.view_layer.update()
    cur = arm.matrix_world @ pb.matrix
    head = cur.to_translation()
    rot = mathutils.Matrix.Rotation(ang, 4, V(axis).normalized())
    new = mathutils.Matrix.Translation(head) @ rot @ mathutils.Matrix.Translation(-head) @ cur
    pb.matrix = arm.matrix_world.inverted() @ new
    bpy.context.view_layer.update()


rc = math.radians(POSE["recline"])
for b in ("pelvis", "spine_01", "spine_02", "spine_03"):
    aim(b, (0.0, math.sin(rc), math.cos(rc)))
aim("neck_01", (0.0, 0.04, 1.0))
aim("Head", (0.0, 0.0, 1.0))
arm.pose.bones["Head"].scale = (HEAD_K,) * 3
bpy.context.view_layer.update()
td, sd = math.radians(POSE["thigh_down"]), math.radians(POSE["shin_down"])
for s, sx in (("l", 1.0), ("r", -1.0)):
    aim("thigh_" + s, (sx * 0.06, -math.cos(td), -math.sin(td)))
    aim("calf_" + s, (sx * 0.02, -math.cos(sd), -math.sin(sd)))
    aim("foot_" + s, (0.0, -0.88, -0.48))
    aim("upperarm_" + s, (sx * 0.2, -0.55, -0.81))
    aim("lowerarm_" + s, (sx * 0.06, -0.97, -0.22))
    aim("hand_" + s, (sx * 0.02, -0.55, -0.83))
head_now = arm.matrix_world @ arm.pose.bones["Head"].matrix
eye_posed = head_now @ head_rest.inverted() @ eye_rest
target = bl(POSE["joints"]["eye"])
m = mathutils.Matrix.Rotation(math.pi, 4, "Z") @ mathutils.Matrix.Scale(POSE["scale"], 4)
arm.matrix_world = mathutils.Matrix.Translation(target - (m @ eye_posed)) @ m @ arm.matrix_world
bpy.context.view_layer.update()


def J(name, tail=False):
    pb = arm.pose.bones[name]
    return arm.matrix_world @ (pb.tail if tail else pb.head)


# --- the hands onto the grips ------------------------------------------------------------------------------------------
X, Y, Z = V((1, 0, 0)), V((0, 1, 0)), V((0, 0, 1))
HANDFRAME = {}
for s in ("l", "r"):
    g = POSE["grips"][s]
    bar, up, fwd = bl(g["bar"]), bl(g["up"]).normalized(), bl(g["fwd"]).normalized()
    hat = bl(g["hat"])
    sx = 1.0 if J("upperarm_" + s).x > 0 else -1.0
    hdir = (fwd - up * fwd.dot(up)).normalized()  # (wrist to knuckles: along the grip's forward, square to the bar)
    palm = (V((-sx, 0.0, 0.0)) - up * (-sx * up.x) - hdir * (-sx * hdir.x)).normalized()  # (the palm toward the body's middle)
    g_mcp = (J("middle_01_" + s) - J("hand_" + s)).length
    HANDFRAME[s] = (hdir, up, palm)
    wrist = bar - hdir * (g_mcp * 0.8) - palm * 0.024
    # two-bone IK: the shoulder fixed, the elbow out and down, the wrist on its target; then the hand turned along the grip
    # (the index on top); the wrist target corrected so the knuckles land just behind the bar, on the back-of-hand side
    # (the knuckles' offset from the wrist measured on the turned hand), and solved again
    def solve(wrist):
        s0 = J("upperarm_" + s)
        l1 = (J("lowerarm_" + s) - s0).length
        l2 = (J("hand_" + s) - J("lowerarm_" + s)).length
        d_ = wrist - s0
        dist = min(d_.length, (l1 + l2) * 0.999)
        dn = d_.normalized()
        pole = V((sx * 0.7, -0.4, -0.6)).normalized()
        p = (pole - dn * pole.dot(dn)).normalized()
        a_ = (l1 * l1 - l2 * l2 + dist * dist) / (2 * dist)
        h_ = math.sqrt(max(l1 * l1 - a_ * a_, 0.0))
        elbow = s0 + dn * a_ + p * h_
        aim("upperarm_" + s, elbow - s0)
        aim("lowerarm_" + s, wrist - J("lowerarm_" + s))
        aim("hand_" + s, hdir)
        kc = J("pinky_01_" + s) - J("index_01_" + s)
        kc = (kc - hdir * kc.dot(hdir)).normalized()
        kd = (-up - hdir * (-up).dot(hdir)).normalized()
        ang = kc.angle(kd)
        if kc.cross(kd).dot(hdir) < 0:
            ang = -ang
        spin("hand_" + s, hdir, ang)
    knuckle_at = bar - palm * 0.026 - hdir * 0.004
    solve(wrist)
    for _ in range(3):
        off = (J("middle_01_" + s) + J("index_01_" + s) + J("ring_01_" + s)) / 3 - J("hand_" + s)
        wrist = knuckle_at - off
        solve(wrist)
    # the fingers curled round the bar: each joint bent about its own hinge axis (the local axis nearest the knuckle line:
    # no twist), toward the palm, by its share of the curl (aiming the bones at points twisted them and wrecked the skin)
    k_ax = (J("pinky_01_" + s) - J("index_01_" + s)).normalized()
    hd_now = (J("middle_01_" + s) - J("hand_" + s)).normalized()

    _sg = 1.0 if ((mathutils.Matrix.Rotation(0.3, 3, k_ax) @ hd_now) - hd_now).dot(palm) > 0 else -1.0

    def bend(name, ang, _k=k_ax, _sg=_sg):  # (a hinge about the knuckle line, in world: the same sense on both hands)
        spin(name, _k, _sg * math.radians(ang))
    if HANDS != "mitten":
        for f in FINGERS:
            for i, c in enumerate(CURL):
                bend("%s_0%d_%s" % (f, i + 1, s), c)
        bend("thumb_02_" + s, 25.0)
        bend("thumb_03_" + s, 20.0)
    print("FP hand", s, "wrist miss %.3f" % (J("hand_" + s) - wrist).length, "knuckles to bar %.3f" % (((J("middle_01_" + s) + J("index_01_" + s) + J("ring_01_" + s)) / 3) - bar).length, "fingertip to bar %.3f" % (J("middle_03_" + s, True) - bar).length)

bpy.ops.object.mode_set(mode="OBJECT")

# --- first person: the head and neck off ---------------------------------------------------------------------------------
me = body.data
gi = {g.name: g.index for g in body.vertex_groups}
cut = {gi[n] for n in ("Head", "neck_01") if n in gi}
bm = bmesh.new()
bm.from_mesh(me)
dl = bm.verts.layers.deform.active
gone = [v for v in bm.verts if v[dl] and max(v[dl].items(), key=lambda kv: kv[1])[0] in cut]
bmesh.ops.delete(bm, geom=gone, context="VERTS")
bm.to_mesh(me)
bm.free()
print("FP head cut:", len(gone), "verts")

# --- the seated pose as the rest pose; the transforms applied; re-skinned -------------------------------------------------
bpy.ops.object.select_all(action="DESELECT")
body.select_set(True)
bpy.context.view_layer.objects.active = body
for md in list(body.modifiers):
    if md.type == "ARMATURE":
        bpy.ops.object.modifier_apply(modifier=md.name)

# --- THE GLOVES (the Developer 2026-11-18: "Better hands"): the Meshy hand's fingers are modelled fused (mitten-like), so
# each hand is rebuilt on the same finger bones, in the posed space: a palm block with a thumb-root mound, every finger and
# the thumb as three rounded segments (one per joint, real gaps between the fingers), grey knuckle plates on the back,
# a cuff over the wrist's seam; each piece skinned whole to its own bone; the Meshy hand's vertices removed ------------------
G_DARK = (0.05, 0.053, 0.064)
G_PLATE = (0.3, 0.32, 0.36)
GM = bmesh.new()
GCOL = GM.loops.layers.color.new("Col")
GDEF = GM.verts.layers.deform.verify()
GROUPS = []


def gidx(bone):
    if bone not in GROUPS:
        GROUPS.append(bone)
    return GROUPS.index(bone)


def gpiece(pts_rings, bone, col, cap=True):
    """A lofted piece (closed rings), every vertex wholly on `bone`."""
    gi_ = gidx(bone)
    rs = [[GM.verts.new(p) for p in r] for r in pts_rings]
    for r in rs:
        for v in r:
            v[GDEF][gi_] = 1.0
    n = len(pts_rings[0])
    for i in range(len(rs) - 1):
        for k in range(n):
            f = GM.faces.new([rs[i][k], rs[i][(k + 1) % n], rs[i + 1][(k + 1) % n], rs[i + 1][k]])
            for lp in f.loops:
                lp[GCOL] = (*col, 1.0)
    if cap:
        for r in (rs[0], rs[-1]):
            f = GM.faces.new(r)
            for lp in f.loops:
                lp[GCOL] = (*col, 1.0)


def gring(c, ax, r1, r2, up, n=8):
    ax = V(ax).normalized()
    u = (V(up) - ax * V(up).dot(ax)).normalized()
    w = ax.cross(u)
    return [V(c) + u * (math.cos(2 * math.pi * k / n) * r1) + w * (math.sin(2 * math.pi * k / n) * r2) for k in range(n)]


def capsule(a_, b_, r, bone, up, col, flat=0.85, tip=False):
    """A finger segment: rounded ends a touch past its joints (the joints read as knuckles, no gaps)."""
    a_, b_ = V(a_), V(b_)
    ax = (b_ - a_).normalized()
    ln = (b_ - a_).length
    rings = [gring(a_ - ax * r * 0.35, ax, r * 0.55, r * 0.55 * flat, up), gring(a_ + ax * ln * 0.12, ax, r, r * flat, up),
             gring(a_ + ax * ln * 0.55, ax, r * 0.97, r * 0.97 * flat, up), gring(b_ - ax * ln * 0.1, ax, r * (0.9 if tip else 0.95), r * (0.9 if tip else 0.95) * flat, up),
             gring(b_ + ax * r * (0.25 if tip else 0.35), ax, r * (0.45 if tip else 0.55), r * (0.45 if tip else 0.55) * flat, up)]
    gpiece(rings, bone, col)


def bone_head(n):
    return arm.matrix_world @ arm.pose.bones[n].head


def bone_tail(n):
    return arm.matrix_world @ arm.pose.bones[n].tail


hand_cut = set()
for s in ("l", "r"):
    hand_cut |= {"hand_" + s} | {"%s_0%d_%s" % (f, i, s) for f in FINGERS + ("thumb",) for i in (1, 2, 3)} | {"%s_04_leaf_%s" % (f, s) for f in FINGERS + ("thumb",)}
if HANDS == "glove":
    for s in ("l", "r"):
        hh = bone_head("hand_" + s)
        kn = {f: bone_head("%s_01_%s" % (f, s)) for f in FINGERS}
        kax = (kn["pinky"] - kn["index"]).normalized()
        hfw = ((kn["middle"] + kn["ring"]) / 2 - hh).normalized()
        pn = hfw.cross(kax).normalized()  # (the palm's normal: which side is the palm?)
        tb = bone_head("thumb_01_" + s)
        if (tb - hh).dot(pn) < 0:  # (the thumb sits on the palm side of the knuckle line's plane)
            pn = -pn
        width = (kn["pinky"] - kn["index"]).length
        th = width * 0.42  # (the palm's thickness)
        chain_len = {f: (bone_head("%s_02_%s" % (f, s)) - kn[f]).length + (bone_head("%s_03_%s" % (f, s)) - bone_head("%s_02_%s" % (f, s))).length +
                     (bone_tail("%s_04_leaf_%s" % (f, s)) - bone_head("%s_03_%s" % (f, s))).length for f in FINGERS}
        # the palm: a hull of the knuckle row and the wrist, thick on the palm side, the thumb's root mound
        pts = []
        for f in FINGERS:
            for d in (-0.45, 0.55):
                pts.append(kn[f] + pn * th * d - hfw * th * 0.15)
        for e in (-0.5, 0.5):
            for d in (-0.4, 0.5):
                pts.append(hh + kax * width * e * 0.85 + pn * th * d + hfw * th * 0.25)
        pts += [tb + pn * th * 0.35 + hfw * th * 0.2, tb - pn * th * 0.15 + hfw * th * 0.4]
        tbm = bmesh.new()
        vv = [tbm.verts.new(p) for p in pts]
        res = bmesh.ops.convex_hull(tbm, input=vv)
        bmesh.ops.delete(tbm, geom=list({e for e in res["geom_interior"] + res["geom_unused"] if isinstance(e, bmesh.types.BMVert)}), context="VERTS")
        bmesh.ops.recalc_face_normals(tbm, faces=tbm.faces[:])
        gi_ = gidx("hand_" + s)
        mm = {}
        for v in tbm.verts:
            nv = GM.verts.new(v.co)
            nv[GDEF][gi_] = 1.0
            mm[v] = nv
        for f in tbm.faces:
            nf = GM.faces.new([mm[v] for v in f.verts])
            for lp in nf.loops:
                lp[GCOL] = (*G_DARK, 1.0)
        tbm.free()
        # the wrist cuff
        fa = (hh - bone_head("lowerarm_" + s)).normalized()
        cr = width * 0.62
        gpiece([gring(hh - fa * width * dd, fa, cr * k_, cr * k_ * 0.8, pn, 12) for (dd, k_) in ((0.55, 1.0), (0.3, 1.06), (0.05, 1.04), (-0.05, 0.95))], "hand_" + s, G_DARK, cap=False)
        # the fingers: three segments each, the radius from the finger's length; a plate on each proximal segment's back
        for f in FINGERS:
            r = chain_len[f] * 0.115
            b1, b2, b3 = ("%s_0%d_%s" % (f, i, s) for i in (1, 2, 3))
            p1, p2, p3, tip = bone_head(b1), bone_head(b2), bone_head(b3), bone_tail("%s_04_leaf_%s" % (f, s))
            capsule(p1, p2, r, b1, -pn, G_DARK)
            capsule(p2, p3, r * 0.92, b2, -pn, G_DARK)
            capsule(p3, tip, r * 0.85, b3, -pn, G_DARK, tip=True)
            ax1 = (p2 - p1).normalized()
            up1 = (-pn - ax1 * (-pn).dot(ax1)).normalized()
            gpiece([gring(p1 + ax1 * (p2 - p1).length * t_ + up1 * r * 0.72, ax1, r * 0.55, r * 0.22, up1, 8) for t_ in (0.25, 0.75)], b1, G_PLATE)
        # the thumb: the metacarpal segment thicker, then two
        t1, t2, t3, ttip = bone_head("thumb_01_" + s), bone_head("thumb_02_" + s), bone_head("thumb_03_" + s), bone_tail("thumb_04_leaf_" + s)
        tl = (t2 - t1).length + (t3 - t2).length + (ttip - t3).length
        capsule(t1, t2, tl * 0.15, "thumb_01_" + s, -pn, G_DARK, 0.9)
        capsule(t2, t3, tl * 0.125, "thumb_02_" + s, -pn, G_DARK, 0.9)
        capsule(t3, ttip, tl * 0.115, "thumb_03_" + s, -pn, G_DARK, 0.9, tip=True)



def mlr(Mx):  # (a matrix's location and rotation only)
    lo, ro, _ = Mx.decompose()
    return mathutils.Matrix.LocRotScale(lo, ro, None)


if HANDS == "ual":
    # THE QUATERNIUS HANDS: the UAL mannequin's hands (the same bone names), each vertex carried from its rest bones onto
    # ours as posed (linear blend, the mannequin's own weights), scaled to our hand, its weights kept on our bones
    _before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.join(ROOT, "assets", "quaternius", "ual", "UAL1_Standard.glb"))
    _new = [o for o in bpy.data.objects if o not in _before]
    ua = next(o for o in _new if o.type == "ARMATURE")
    um = next(o for o in _new if o.type == "MESH" and not o.name.startswith("Icosphere"))
    ug = {g.index: g.name for g in um.vertex_groups}
    for s in ("l", "r"):
        chain = ["lowerarm_" + s, "hand_" + s] + ["%s_0%d_%s" % (f, i, s) for f in FINGERS + ("thumb",) for i in (1, 2, 3)] + ["%s_04_leaf_%s" % (f, s) for f in FINGERS + ("thumb",)]
        handset = set(chain[1:])
        mt = {b: mlr(ua.matrix_world @ ua.data.bones[b].matrix_local) for b in chain if b in ua.data.bones}
        mo = {b: mlr(arm.matrix_world @ arm.pose.bones[b].matrix) for b in chain if b in arm.pose.bones}
        k = (J("middle_01_" + s) - J("hand_" + s)).length / ((ua.matrix_world @ ua.data.bones["middle_01_" + s].head_local) - (ua.matrix_world @ ua.data.bones["hand_" + s].head_local)).length
        T = {b: mo[b] @ mathutils.Matrix.Scale(k, 4) @ mt[b].inverted() for b in chain if b in mt and b in mo}
        sel, newco, wts = {}, [], []
        for v in um.data.vertices:
            ws = [(ug[g.group], g.weight) for g in v.groups if ug.get(g.group) in T]
            hw = sum(w for (n, w) in ws if n in handset)
            if hw < 0.5:
                continue
            tot = sum(w for (_, w) in ws)
            p = um.matrix_world @ v.co
            q = V((0, 0, 0))
            for (n, w) in ws:
                q += (T[n] @ p) * (w / tot)
            sel[v.index] = len(newco)
            newco.append(q)
            wts.append([(n, w / tot) for (n, w) in ws])
        vmap = {}
        for vi, ni in sel.items():
            nv = GM.verts.new(newco[ni])
            for (n, w) in wts[ni]:
                nv[GDEF][gidx(n)] = w
            vmap[vi] = nv
        for poly in um.data.polygons:
            if all(vi in vmap for vi in poly.vertices):
                try:
                    f = GM.faces.new([vmap[vi] for vi in poly.vertices])
                except ValueError:
                    continue
                for lp in f.loops:
                    lp[GCOL] = (*G_DARK, 1.0)
        print("FP hands (ual)", s, "verts", len(sel), "scale %.3f" % k)
    for o in _new:
        bpy.data.objects.remove(o, do_unlink=True)

if HANDS == "classic":
    # THE OLD COCKPIT'S HANDS (CockpitDress._pose_hand): its palm (a rounded ovoid), the knuckle plate, two segments a finger
    # (six-sided, FINGER_Y / FINGER_W), two for the thumb, laid in the same hand frame, curled round the grip, scaled to our
    # hand; each piece on the matching bone
    FY = (0.056, 0.031, 0.006, -0.018)
    FW = (0.02, 0.021, 0.02, 0.018)
    CURL_C = 0.82

    def prism(a_, b_, w, h, upv, bone, col, n=6):
        a_, b_ = V(a_), V(b_)
        ax = (b_ - a_).normalized()
        u = (V(upv) - ax * V(upv).dot(ax)).normalized()
        wv = ax.cross(u)
        rings = []
        for p in (a_, b_):
            rings.append([p + u * (math.cos(2 * math.pi * (k_ + 0.5) / n) * h * 0.5) + wv * (math.sin(2 * math.pi * (k_ + 0.5) / n) * w * 0.5) for k_ in range(n)])
        gpiece(rings, bone, col)

    for s in ("l", "r"):
        hdir, up, palm = HANDFRAME[s]
        ln_ours = (bone_tail("index_04_leaf_" + s) - bone_head("hand_" + s)).length
        kc = ln_ours / 0.19
        kmid = sum((bone_head("%s_01_%s" % (f, s)) for f in FINGERS), V((0, 0, 0))) / 4

        def W(x, y, z, _h=hdir, _u=up, _p=palm, _k=kc):  # (the old hand's frame -> ours: -z along the hand, y the knuckle row up, -x into the palm)
            return O + _h * (-z * _k) + _u * (y * _k) + _p * (-x * _k)
        O = V((0, 0, 0))
        O = kmid - (W(0.05, 0.019, -0.04) - O)
        # the palm: an ovoid at (0.06, 0.018, 0.008), 0.038 x 0.105 x 0.108
        pc = W(0.06, 0.018, 0.008)
        rings = []
        for t_ in (-1.0, -0.8, -0.4, 0.0, 0.4, 0.8, 1.0):
            rr = math.sqrt(max(1 - t_ * t_, 0.02))
            rings.append([pc + hdir * (-t_ * 0.054 * kc) + up * (math.cos(2 * math.pi * k_ / 8) * 0.0525 * kc * rr) + palm * (math.sin(2 * math.pi * k_ / 8) * 0.019 * kc * rr) for k_ in range(8)])
        gpiece(rings, "hand_" + s, G_DARK)
        # the knuckle plate on the back
        kp = W(0.08, 0.02, -0.012)
        prism(kp - hdir * 0.029 * kc, kp + hdir * 0.029 * kc, 0.08 * kc, 0.008 * kc, palm, "hand_" + s, G_PLATE, 4)
        for fi, f in enumerate(FINGERS):
            y, w = FY[fi], FW[fi]
            ln = 0.85 if fi == 3 else 1.0
            kn_ = V((0.05, y, -0.04))
            mid = V((0.05, y, -0.04 - 0.045 * ln)).lerp(V((0.004, y, -0.074)), CURL_C)
            tip = V((0.05, y, -0.04 - 0.09 * ln)).lerp(V((-0.052, y, -0.036)), CURL_C)
            prism(W(*kn_), W(*mid), w * kc, w * 0.95 * kc, up, "%s_01_%s" % (f, s), G_DARK)
            prism(W(*mid), W(*tip), w * 0.92 * kc, w * 0.85 * kc, up, "%s_02_%s" % (f, s), G_DARK)
        tb_, tm_, tt_ = W(0.047, 0.048, 0.016), W(0.032, 0.084, -0.004), W(0.002, 0.113, -0.026)
        prism(tb_, tm_, 0.024 * kc, 0.022 * kc, palm, "thumb_01_" + s, G_DARK)
        prism(tm_, tt_, 0.021 * kc, 0.019 * kc, palm, "thumb_02_" + s, G_DARK)

# the Meshy hands out (mitten: kept, the pilot model's own)
if HANDS == "mitten":
    hand_cut = set()
gi2 = {g.index: g.name for g in body.vertex_groups}
bm2 = bmesh.new()
bm2.from_mesh(body.data)
dl2 = bm2.verts.layers.deform.active
gone2 = [v for v in bm2.verts if v[dl2] and gi2.get(max(v[dl2].items(), key=lambda kv: kv[1])[0]) in hand_cut]
bmesh.ops.delete(bm2, geom=gone2, context="VERTS")
bm2.to_mesh(body.data)
bm2.free()
# the glove mesh: its groups, subdivided once, its two colours as materials, joined into the body
gme = bpy.data.meshes.new("gloves")
GM.to_mesh(gme)
GM.free()
gob = bpy.data.objects.new("gloves", gme)
bpy.context.scene.collection.objects.link(gob)
for bname in GROUPS:
    gob.vertex_groups.new(name=bname)
bpy.ops.object.select_all(action="DESELECT")
gob.select_set(True)
bpy.context.view_layer.objects.active = gob
if HANDS == "glove":
    sub = gob.modifiers.new("sub", "SUBSURF")
    sub.levels = 1
    bpy.ops.object.modifier_apply(modifier=sub.name)
for poly in gme.polygons:
    poly.use_smooth = HANDS != "classic"
mats_g = []
for nm_, c_ in (("glove", G_DARK), ("glove_plate", G_PLATE)):
    mg_ = bpy.data.materials.new(nm_)
    mg_.use_nodes = True
    mg_.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (*c_, 1.0)
    mg_.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.78 if nm_ == "glove" else 0.5
    gme.materials.append(mg_)
    mats_g.append(c_)
gc = gme.color_attributes[0]
for poly in gme.polygons:
    c = gc.data[poly.loop_indices[0]].color
    _l = lambda v: v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4  # (the byte colours read back linear)
    poly.material_index = 1 if min(abs(c[0] - G_PLATE[0]), abs(c[0] - _l(G_PLATE[0]))) < min(abs(c[0] - G_DARK[0]), abs(c[0] - _l(G_DARK[0]))) else 0
print("FP gloves: Meshy hand verts removed", len(gone2), "glove tris", sum(len(p.vertices) - 2 for p in gme.polygons))
if HANDS == "mitten":
    bpy.data.objects.remove(gob)
else:
    bpy.ops.object.select_all(action="DESELECT")
    gob.select_set(True)
    body.select_set(True)
    bpy.context.view_layer.objects.active = body
    bpy.ops.object.join()
bpy.ops.object.select_all(action="DESELECT")
arm.select_set(True)
bpy.context.view_layer.objects.active = arm
bpy.ops.object.mode_set(mode="POSE")
bpy.ops.pose.select_all(action="SELECT")
bpy.ops.pose.armature_apply(selected=False)
bpy.ops.object.mode_set(mode="OBJECT")
bpy.ops.object.select_all(action="DESELECT")
arm.select_set(True)
body.select_set(True)
bpy.context.view_layer.objects.active = arm
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
md = body.modifiers.new("Armature", "ARMATURE")
md.object = arm
print("FP body tris", sum(len(p.vertices) - 2 for p in me.polygons))

bpy.ops.object.select_all(action="DESELECT")
arm.select_set(True)
body.select_set(True)
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", use_selection=True, export_skins=True, export_animations=False, export_reset_pose_bones=True)
print("WROTE", OUT)
os.makedirs(os.path.join(ROOT, "assets", "cockpit", "src"), exist_ok=True)
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(ROOT, "assets", "cockpit", "src", "lore_fp_body.blend"))

# --- shots: the body in the seat in the module ---------------------------------------------------------------------------
if SHOTS:
    os.makedirs(SHOTS, exist_ok=True)
    for f in ("lore_module.glb", "lore_block.glb"):
        bpy.ops.import_scene.gltf(filepath=os.path.join(ROOT, "assets", "cockpit", f))

    def img_mat(name, path, cull=False):
        mt = bpy.data.materials.new(name)
        mt.use_nodes = True
        mt.use_backface_culling = cull
        it = mt.node_tree.nodes.new("ShaderNodeTexImage")
        it.image = bpy.data.images.load(path)
        mt.node_tree.links.new(it.outputs[0], mt.node_tree.nodes["Principled BSDF"].inputs["Base Color"])
        return mt
    m_mod = img_mat("mod", os.path.join(ROOT, "assets", "cockpit", "lore_module_albedo.png"), True)
    m_blk = img_mat("blk", os.path.join(ROOT, "assets", "cockpit", "lore_block_albedo.png"))
    m_glow = bpy.data.materials.new("glow")
    m_glow.use_nodes = True
    cg = m_glow.node_tree.nodes.new("ShaderNodeVertexColor")
    eg = m_glow.node_tree.nodes.new("ShaderNodeEmission")
    eg.inputs[1].default_value = 2.5
    m_glow.node_tree.links.new(cg.outputs[0], eg.inputs[0])
    m_glow.node_tree.links.new(eg.outputs[0], m_glow.node_tree.nodes["Material Output"].inputs[0])
    m_vc = bpy.data.materials.new("vc")
    m_vc.use_nodes = True
    cv = m_vc.node_tree.nodes.new("ShaderNodeVertexColor")
    m_vc.node_tree.links.new(cv.outputs[0], m_vc.node_tree.nodes["Principled BSDF"].inputs["Base Color"])
    for ob in bpy.context.scene.objects:
        if ob.type != "MESH" or ob == body:
            continue
        ob.data.materials.clear()
        if ob.name.startswith("module"):
            ob.data.materials.append(m_mod)
        elif ob.name.startswith("glow"):
            ob.data.materials.append(m_glow)
        elif ob.name.startswith("block"):
            ob.data.materials.append(m_blk)
        else:
            pa = os.path.join(ROOT, "assets", "cockpit", "lore_%s_albedo.png" % ob.name.split(".")[0])
            ob.data.materials.append(img_mat("p_" + ob.name, pa) if os.path.exists(pa) else m_vc)
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_EEVEE"
    sc.render.resolution_x, sc.render.resolution_y = 1600, 1000
    sc.view_settings.view_transform = "Standard"
    w = bpy.data.worlds.new("w")
    w.use_nodes = True
    w.node_tree.nodes["Background"].inputs[0].default_value = (0.03, 0.03, 0.04, 1)
    sc.world = w
    for p, e in (((0, 0.25, -0.5), 30), ((0, -0.9, -0.9), 22), ((0, 0.25, 0.7), 18), ((0.6, -0.4, -0.6), 12), ((-0.6, -0.4, -0.6), 12), ((1.5, 0.5, 0.0), 40), ((-1.5, 0.5, 0.0), 25)):
        ld = bpy.data.lights.new("l", "POINT")
        ld.energy = e
        ld.color = (0.75, 0.82, 1.0)
        ld.use_shadow = False
        lo = bpy.data.objects.new("l", ld)
        lo.location = bl(p)
        sc.collection.objects.link(lo)
    cd = bpy.data.cameras.new("c")
    cd.clip_start = 0.01
    cam = bpy.data.objects.new("c", cd)
    sc.collection.objects.link(cam)
    sc.camera = cam

    def shot(name, pos, look, fov=80.0, hide=()):
        cam.location = bl(pos)
        d = bl(look) - bl(pos)
        cam.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()
        cd.angle = math.radians(fov)
        for ob in sc.objects:
            if ob.type == "MESH":
                ob.hide_render = any(ob.name.startswith(h) for h in hide)
        sc.render.filepath = os.path.join(SHOTS, name + ".png")
        bpy.ops.render.render(write_still=True)

    E = POSE["joints"]["eye"]
    gr = POSE["grips"]["r"]["bar"] if POSE["grips"]["r"]["bar"][0] > 0 else POSE["grips"]["l"]["bar"]
    shot("fp_ahead", E, (0, -0.4, -1.0), fov=80)
    shot("fp_down", E, (0.0, -1.0, -0.5), fov=90)
    shot("fp_right", E, (0.6, -0.8, -0.45), fov=80)
    shot("hand_close", (gr[0] + 0.22, gr[1] + 0.12, gr[2] - 0.2), (gr[0], gr[1], gr[2]), fov=40, hide=("module", "glass", "glow"))
    shot("hand_top", (gr[0] - 0.05, gr[1] + 0.3, gr[2] + 0.1), (gr[0], gr[1], gr[2]), fov=40, hide=("module", "glass", "glow"))
    shot("side", (2.4, -0.6, -0.2), (0, -0.75, -0.2), fov=45, hide=("module", "glass", "glow"))
    shot("hand_only", (gr[0] + 0.35, gr[1] + 0.2, gr[2] - 0.3), (gr[0], gr[1], gr[2]), fov=30, hide=("module", "glass", "glow"))
    shot("hand_bare", (gr[0] + 0.25, gr[1] + 0.15, gr[2] - 0.2), (gr[0], gr[1], gr[2]), fov=30, hide=("module", "glass", "glow", "block", "pedal", "trigger"))
