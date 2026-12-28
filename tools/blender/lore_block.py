"""THE LORE COCKPIT: MY OWN SEAT, A ROUGH BLOCKOUT ROUND THE 3D AVATAR (the Developer 2026-11-18: "have a go a your own
lore cockpit attempt, do a rough blocking out first, note we would need a new pilot anyway since ours doesnt have
anatomically correct proportions. We can seat our 3d avatar model and use that as a reference to build around").

blender -b --python tools/blender/lore_block.py -- [--shots=<dir>]
  the avatar: assets/pilots/set4/hardsuit_hd_rigged.glb (the lobby's female hardsuit body) as the boarding pilot
  (Set4Figure: 1.56 m, the head at 85%; the Developer 2026-11-18 "are you using the boarding (in game) pilot with the
  reduced head"), x1.36 into the cockpit's space, posed in Blender into the seat: the torso reclined RECLINE, the
  thighs THIGH_DOWN below level, the shins SHIN_DOWN, the forearms forward to sticks beside the thighs; its eye at the
  cockpit eye (game (0, 0, EYE_Z): EYE_Z behind the classic eye point, so the feet clear the module's front).
  the blockout, grey, built off the posed body's real surfaces (its skinned mesh, evaluated): the seat pan under the
  thighs, the backrest behind the torso, the headrest, the shoulder hinge pods and links down to the console arms, the
  console arms under the forearms with a stick at each hand, the leg cradles under the calves, the pedals under the
  soles, the pedestal and rails.
  out: assets/cockpit/lore_block.glb ("block": the seat, vertex-coloured; "pilot": the posed avatar, for reference),
       tools/blender/data/lore_pilot_pose.json (the joints in game space: eye, hips, knees, ankles, shoulders, elbows,
       hands/grips), assets/cockpit/src/lore_block.blend.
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
OUT = os.path.join(ROOT, "assets", "cockpit", "lore_block.glb")
POSE_JSON = os.path.join(ROOT, "tools", "blender", "data", "lore_pilot_pose.json")
SHOTS = next((os.path.abspath(x.split("=", 1)[1]) for x in a if x.startswith("--shots=")), "")
CK_SCALE = 1.36  # (the cockpit's space: the classic body ran ~1.36x the world figure)
FIG_H = 1.56  # m: the boarding pilot's height in the world (Set4Figure.HEIGHT_F)
HEAD_K = 0.85  # its head, as out in the world (Set4Figure.HEAD_K: the Developer 2026-11-02 "try 85%")
EYE_Z = 0.2  # game z of the eye: 20 cm behind the classic eye point
RECLINE = 12.0  # degrees back from upright
THIGH_DOWN = 5.0  # degrees below level
SHIN_DOWN = 60.0
STICK_K = 0.5  # the stick's size against its first blockout
PEDAL_TRAVEL = 15.0  # degrees: a pedal's full press, its toe down about the heel hinge
ARM_ROLL = 12.0  # degrees: the console arms' tops and the grips rolled in toward the body
V = mathutils.Vector


def bl(p):  # game -> Blender
    return V((p[0], -p[2], p[1]))


def gm(p):  # Blender -> game
    return [round(p[0], 4), round(p[2], 4), round(-p[1], 4)]


bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=AVATAR)
for o in list(bpy.context.scene.objects):
    if o.type == "MESH" and o.name.startswith("Icosphere"):
        bpy.data.objects.remove(o)
arm = next(o for o in bpy.context.scene.objects if o.type == "ARMATURE")
body = next(o for o in bpy.context.scene.objects if o.type == "MESH")
dg = bpy.context.evaluated_depsgraph_get()


def world_verts(ob):
    dg = bpy.context.evaluated_depsgraph_get()
    ev = ob.evaluated_get(dg)
    me = ev.to_mesh()
    vs = [ob.matrix_world @ v.co for v in me.vertices]
    ev.to_mesh_clear()
    return vs


# --- the eye, from the rest mesh: the face's front at eye height, a little in ---------------------------------------
rest = world_verts(body)
EYE_H = 1.62
AV_SCALE = CK_SCALE * FIG_H / (max(v.z for v in rest) - min(v.z for v in rest))  # (the boarding pilot's size, in the cockpit's space)
print("BLOCK avatar scale", round(AV_SCALE, 3))
face = [v for v in rest if abs(v.x) < 0.04 and EYE_H - 0.04 < v.z < EYE_H + 0.04]
eye_rest = V((0.0, min(v.y for v in face) + 0.07, EYE_H))
head_rest = (arm.matrix_world @ arm.pose.bones["Head"].matrix).copy()

# --- the pose: each bone aimed along a world direction, parents first (the avatar faces -y here) --------------------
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


rc = math.radians(RECLINE)
up = (0.0, math.sin(rc), math.cos(rc))  # (back is +y)
for b in ("pelvis", "spine_01", "spine_02", "spine_03"):
    aim(b, up)
aim("neck_01", (0.0, 0.04, 1.0))
aim("Head", (0.0, 0.0, 1.0))
arm.pose.bones["Head"].scale = (HEAD_K,) * 3  # (the boarding pilot's smaller head; the hair's in the Head group too)
bpy.context.view_layer.update()
td, sd = math.radians(THIGH_DOWN), math.radians(SHIN_DOWN)
for s, sx in (("l", 1.0), ("r", -1.0)):
    aim("thigh_" + s, (sx * 0.06, -math.cos(td), -math.sin(td)))
    aim("calf_" + s, (sx * 0.02, -math.cos(sd), -math.sin(sd)))
    aim("foot_" + s, (0.0, -0.88, -0.48))
    aim("upperarm_" + s, (sx * 0.2, -0.55, -0.81))
    aim("lowerarm_" + s, (sx * 0.06, -0.97, -0.22))
    aim("hand_" + s, (sx * 0.02, -0.55, -0.83))
bpy.ops.object.mode_set(mode="OBJECT")
bpy.context.view_layer.update()
head_now = arm.matrix_world @ arm.pose.bones["Head"].matrix
eye_posed = head_now @ head_rest.inverted() @ eye_rest

# --- into the cockpit: turned to face game forward (Blender +y), scaled, the eye on the cockpit eye ------------------
target = bl((0.0, 0.0, EYE_Z))
rot = mathutils.Matrix.Rotation(math.pi, 4, "Z")
sc = mathutils.Matrix.Scale(AV_SCALE, 4)
m = rot @ sc
off = target - (m @ eye_posed)
arm.matrix_world = mathutils.Matrix.Translation(off) @ m @ arm.matrix_world
bpy.context.view_layer.update()
EYE = target
# (the pose baked into the mesh: the glTF exporter and importer reset pose bones, and the reference body must stay seated)
bpy.ops.object.select_all(action="DESELECT")
body.select_set(True)
bpy.context.view_layer.objects.active = body
for md in list(body.modifiers):
    if md.type == "ARMATURE":
        bpy.ops.object.modifier_apply(modifier=md.name)


def J(name, tail=False):
    pb = arm.pose.bones[name]
    return arm.matrix_world @ (pb.tail if tail else pb.head)


joints = {"eye": EYE, "pelvis": J("pelvis"), "neck": J("neck_01"), "head": J("Head"), "chest": J("spine_03")}
for s in ("l", "r"):
    joints.update({"hip_" + s: J("thigh_" + s), "knee_" + s: J("calf_" + s), "ankle_" + s: J("foot_" + s), "ball_" + s: J("ball_" + s),
                   "shoulder_" + s: J("upperarm_" + s), "elbow_" + s: J("lowerarm_" + s), "wrist_" + s: J("hand_" + s),
                   "grip_" + s: (J("hand_" + s) + J("hand_" + s, True)) * 0.5})
vs = world_verts(body)
print("BLOCK joints (game):", {k: gm(v) for k, v in joints.items()})

# --- the blockout ---------------------------------------------------------------------------------------------------
C_BLOCK = (0.5, 0.52, 0.56)
C_PAD = (0.3, 0.38, 0.6)
C_DARK = (0.16, 0.17, 0.2)
C_STICK = (0.12, 0.12, 0.14)
C_LAMP = (0.25, 0.8, 1.0)
C_RED = (0.72, 0.07, 0.05)
C_BLUE = (0.23, 0.33, 0.64)  # (Rossi's shoulder blocks: his Tinkercad blue)
TRIGGERS = []  # (the triggers: their own nodes, built with the pedals)
DECKS = {}  # (each console slab's top: the stick's mount)
GRIPS = {}  # (each D's back bar, where the hand closes: lore_fp_body.py reaches for it)
BM = bmesh.new()
COL = BM.loops.layers.color.new("Col")


def hull(pts, c):
    tb = bmesh.new()
    vv = [tb.verts.new(V(p)) for p in pts]
    res = bmesh.ops.convex_hull(tb, input=vv)
    bmesh.ops.delete(tb, geom=list({e for e in res["geom_interior"] + res["geom_unused"] if isinstance(e, bmesh.types.BMVert)}), context="VERTS")
    bmesh.ops.recalc_face_normals(tb, faces=tb.faces[:])
    mm = {v: BM.verts.new(v.co) for v in tb.verts}
    for f in tb.faces:
        nf = BM.faces.new([mm[v] for v in f.verts])
        for lp in nf.loops:
            lp[COL] = (*c, 1.0)
    tb.free()


def slab(o, u, v, w, h, d, n, c):
    """A box: centre o, u (width w) and v (height h) in its face, d thick along n."""
    o, u, v, n = V(o), V(u).normalized(), V(v).normalized(), V(n).normalized()
    hull([o + u * (su * w / 2) + v * (sv * h / 2) + n * (sn * d / 2) for su in (-1, 1) for sv in (-1, 1) for sn in (-1, 1)], c)


def cyl(p0, p1, r, c, n=14):
    p0, p1 = V(p0), V(p1)
    ax = (p1 - p0).normalized()
    u = ax.orthogonal().normalized()
    w = ax.cross(u)
    hull([p + (u * math.cos(2 * math.pi * k / n) + w * math.sin(2 * math.pi * k / n)) * r for p in (p0, p1) for k in range(n)], c)


# ===================================================================================================================
# THE SLEEK PASS (the Developer 2026-11-18: "keep refining everything until its seamless, sleek, then we add in buttons
# ... GPT panels etc"): the seat, the leg cradles, the arms, the pods and links and the pedestal as lofted shells (cross-
# sections along a path, one continuous surface each), subdivided smooth; the stick and the rails bevelled hard parts.
# ===================================================================================================================
SM = bmesh.new()
SCOL = SM.loops.layers.color.new("Col")


CREASE = SM.edges.layers.float.new("crease_edge")


def loft(sections, cols, cap=True, crease=0.0):
    """Quads between consecutive rings (each a closed list of points, all the same count), the ends capped; crease: the
    end rings' edges held crisp through the subdivision."""
    vs_ = [[SM.verts.new(V(p)) for p in rg] for rg in sections]
    n = len(sections[0])
    for i in range(len(vs_) - 1):
        c = cols[i] if isinstance(cols, list) else cols
        for k in range(n):
            f = SM.faces.new([vs_[i][k], vs_[i][(k + 1) % n], vs_[i + 1][(k + 1) % n], vs_[i + 1][k]])
            for lp in f.loops:
                lp[SCOL] = (*c, 1.0)
    if cap:
        for rg, c in ((vs_[0], cols[0] if isinstance(cols, list) else cols), (vs_[-1], cols[-1] if isinstance(cols, list) else cols)):
            f = SM.faces.new(rg)
            for lp in f.loops:
                lp[SCOL] = (*c, 1.0)
            if crease:
                for e in f.edges:
                    e[CREASE] = crease


def usec(c, sd, n, w, wing, t):
    """A shell's cross-section: its inner face a U opening toward n (the bolsters, wing, at the edges), rolled lips,
    its back t behind; one closed ring."""
    c, sd, n = V(c), V(sd).normalized(), V(n).normalized()
    us = (-1.0, -0.6, -0.2, 0.2, 0.6, 1.0)
    inner = [c + sd * (u * w) + n * (wing * u * u) for u in us]
    lip_r = c + sd * (w + 0.018) + n * (wing - 0.025)
    outer = [c + sd * (u * w * 0.97) + n * (wing * u * u * 0.55 - t) for u in reversed(us)]
    lip_l = c - sd * (w + 0.018) + n * (wing - 0.025)
    return inner + [lip_r] + outer + [lip_l]


def rsec(c, sd, up, hw, h, k=0.25):
    """A rounded box's cross-section (c the top's middle, hw half width, h height down), its corners eased by k."""
    c, sd, up = V(c), V(sd).normalized(), V(up).normalized()
    r = min(hw, h) * k  # (the corner's radius: a support point either side of each corner keeps the box's size through the
    # subdivision; the six-point ring melted to a flat lozenge)
    bw = hw * 0.92  # (the bottom a touch narrower)
    pts = [(-hw, -r), (-hw + r, 0.0), (hw - r, 0.0), (hw, -r), (hw * 0.97, -h * 0.5), (bw, -h + r), (bw - r, -h), (-bw + r, -h), (-bw, -h + r), (-hw * 0.97, -h * 0.5)]
    return [c + sd * a + up * b for (a, b) in pts]


def ring(c, axis, r, n=12):
    c, axis = V(c), V(axis).normalized()
    u = axis.orthogonal().normalized()
    w = axis.cross(u)
    return [c + (u * math.cos(2 * math.pi * k / n) + w * math.sin(2 * math.pi * k / n)) * r for k in range(n)]




def cbox(c, a1, a2, h1, h2, k=0.3):
    """A centred rounded box's ring in the plane of a1, a2 (half extents h1, h2), a support point either side of each
    corner so it keeps its size through the subdivision."""
    c, a1, a2 = V(c), V(a1).normalized(), V(a2).normalized()
    r = min(h1, h2) * k
    pts = [(-h1, -h2 + r), (-h1, h2 - r), (-h1 + r, h2), (h1 - r, h2), (h1, h2 - r), (h1, -h2 + r), (h1 - r, -h2), (-h1 + r, -h2)]
    return [c + a1 * a + a2 * b for (a, b) in pts]


def strut(p0, p1, h1, h2, col, mids=1, crease=0.6, a1=None):
    """A rounded bar from p0 to p1 (h1 along a1, X by default, h2 across), its ends crisp."""
    p0, p1 = V(p0), V(p1)
    d = (p1 - p0).normalized()
    a1 = V(a1 or (1.0, 0.0, 0.0))
    a1 = (a1 - d * a1.dot(d)).normalized()
    a2 = d.cross(a1).normalized()
    loft([cbox(p0.lerp(p1, t), a1, a2, h1, h2) for t in [i / (mids + 1) for i in range(mids + 2)]], col, crease=crease)

X, Y, Z = V((1, 0, 0)), V((0, 1, 0)), V((0, 0, 1))  # (Blender: +y forward, +z up)
pel = joints["pelvis"]
neck = joints["neck"]
spine_ax = (neck - pel).normalized()
back = (-Y - spine_ax * (-Y).dot(spine_ax)).normalized()  # (behind the torso, square to the spine)
side = X
torso = [v for v in vs if abs(v.x) < 0.3 and -0.05 < (v - pel).dot(spine_ax) < (neck - pel).length]
bd = max((v - pel).dot(back) for v in torso)
hv = [v for v in vs if (v - neck).dot(spine_ax) > 0.0 and abs(v.x) < 0.25]
hd = max((v - neck).dot(back) for v in hv)
htop = max((v - neck).dot(spine_ax) for v in hv)
L = (neck - pel).length
hipm = (joints["hip_l"] + joints["hip_r"]) / 2
kneem = (joints["knee_l"] + joints["knee_r"]) / 2
under = [v for v in vs if abs(v.x) < 0.27 and kneem.y - 0.12 > v.y > hipm.y - 0.25 and v.z < hipm.z + 0.05]
pan_back_z = min(v.z for v in under if v.y < hipm.y + 0.05)
pan_front_z = min(v.z for v in under if v.y > kneem.y - 0.3)
yb, yf = hipm.y - 0.2, kneem.y - 0.12


def pan_z(y):
    t = max(0.0, min(1.0, (y - (hipm.y - 0.05)) / (yf - (hipm.y - 0.05))))
    return pan_back_z + (pan_front_z - pan_back_z) * t - 0.006


# --- the seat: an articulated connect seat (GPT 2026-11-18, against the Codex sheet: "a slim articulated spine with
# separate pelvis, lumbar, shoulder, and head supports"): each support its own crisp-ended shell with a gel pad, on a
# central spine column behind them ----------------------------------------------------------------------------------------
def back_pt(h, d_off=0.008):
    if h <= L:
        return pel + spine_ax * h + back * (bd + d_off)
    return neck + spine_ax * (h - L) + back * (hd + d_off)


def support(hs, ws, wings, t, padk=0.6):
    secs = [usec(back_pt(h), side, -back, w, wg, t) for h, w, wg in zip(hs, ws, wings)]
    loft(secs, C_BLOCK, crease=0.9)
    loft([usec(back_pt(h, -0.004), side, -back, w * padk, wg * 0.4, 0.02) for h, w, wg in zip(hs[1:-1], ws[1:-1], wings[1:-1])], C_PAD, crease=0.9)


# the pelvis support: the pan, its bolsters along the thighs, curling up behind the hips
pan_secs, pan_pads = [], []
for (y, w, wing, t) in ((yf, 0.22, 0.04, 0.07), (yf - 0.03, 0.235, 0.05, 0.075), ((yf + hipm.y) / 2, 0.255, 0.065, 0.08), (hipm.y - 0.05, 0.26, 0.065, 0.08), (hipm.y - 0.15, 0.25, 0.05, 0.08)):
    c = V((0.0, y, pan_z(y)))
    pan_secs.append(usec(c, side, Z, w, wing, t))
    pan_pads.append(usec(c + Z * 0.01, side, Z, w * 0.6, wing * 0.4, 0.02))
pan_secs.append(usec(pel - spine_ax * 0.07 + back * (bd + 0.008) - Z * 0.03, side, (Z - back).normalized(), 0.235, 0.045, 0.08))
loft(pan_secs, C_BLOCK, crease=0.9)
loft(pan_pads[1:4], C_PAD, crease=0.9)
# the lumbar, the shoulders (wider, its wings round the shoulder blades), the head
support((0.03, 0.06, 0.15, 0.18), (0.17, 0.2, 0.2, 0.18), (0.03, 0.045, 0.045, 0.03), 0.06)
support((0.24, 0.27, 0.36, L - 0.04, L + 0.0), (0.21, 0.24, 0.26, 0.26, 0.22), (0.03, 0.05, 0.06, 0.05, 0.03), 0.065)
support((L + htop * 0.22, L + htop * 0.3, L + htop * 0.62, L + htop * 0.9, L + htop * 0.97), (0.11, 0.14, 0.15, 0.13, 0.1), (0.03, 0.07, 0.085, 0.05, 0.02), 0.06, 0.55)
# THE HEAD BLOCKS (the Developer 2026-12-09: "use his blocks and check the reference art", the Codex's art cropped, then a
# paint-over on the review shot): Giovanni Rossi's ("Nemo") Type XX blue block, his mesh as he made it
# (assets/cockpit/src/rossi_shoulder_block.obj), one each side of the head at its height, lying with its length front to
# back, its two ports forward near the face, an arm back from each into the head support
ROSSI_BLOCK = os.path.join(ROOT, "assets", "cockpit", "src", "rossi_shoulder_block.obj")
SB_LEN = 0.3  # m: its length front to back (the size the Developer's paint-over kept)
_rv, _rf = [], []
for ln in open(ROSSI_BLOCK):
    p_ = ln.split()
    if p_ and p_[0] == "v":
        _rv.append(V(tuple(map(float, p_[1:4]))))
    elif p_ and p_[0] == "f":
        _rf.append([int(t.split("/")[0]) - 1 for t in p_[1:]])
_rk = SB_LEN / (max(v.x for v in _rv) - min(v.x for v in _rv))
SB_W = (max(v.y for v in _rv) - min(v.y for v in _rv)) * _rk  # (front to back)
SB_T = (max(v.z for v in _rv) - min(v.z for v in _rv)) * _rk  # (across)
headv = [v for v in vs if (v - neck).dot(spine_ax) > htop * 0.3 and abs(v.x) < 0.25]
head_hw = max(abs(v.x) for v in headv)
head_mid = (max((v - neck).dot(spine_ax) for v in headv) + min((v - neck).dot(spine_ax) for v in headv)) / 2
face_f = min((v - neck).dot(back) for v in headv)  # (the face's front, along back: negative)
SHOULDER_BLOCKS = []
for sx in (1.0, -1.0):
    sbc = V((sx * (head_hw + 0.03 + SB_T / 2), neck.y, neck.z)) + spine_ax * head_mid + back * (face_f + 0.03 + SB_LEN / 2)
    mm = [BM.verts.new(sbc + (-back * v.x + spine_ax * v.y + V((sx, 0.0, 0.0)) * v.z) * _rk) for v in _rv]  # (his x, ports first, forward; his wide way up the spine; his thin way across)
    for fi in _rf:
        try:
            nf = BM.faces.new([mm[i] for i in (fi if sx > 0 else list(reversed(fi)))])  # (mirrored: the winding turned)
        except ValueError:
            continue
        for lp in nf.loops:
            lp[COL] = (*C_BLUE, 1.0)
    hb = sbc + back * (SB_LEN / 2 - 0.06) - V((sx * SB_T / 2, 0.0, 0.0))  # (its inner face, near the back)
    tgt = V((sx * 0.1, neck.y, neck.z)) + spine_ax * (hb - neck).dot(spine_ax) + back * (hd + 0.03)  # (inside the head support's edge, its depth)
    strut(hb, tgt, 0.03, 0.025, C_DARK, a1=spine_ax)
    SHOULDER_BLOCKS.append(gm(sbc))
print("BLOCK head blocks (game):", SHOULDER_BLOCKS, "head half width", round(head_hw, 3))
# THE FRAME (the Developer 2026-11-18: "beef up the chair frame and around it"): a heavier spine column behind the supports,
# its foot into the mount; side rails behind the supports' edges from the pan's rear corners to the shoulders; cross braces
col = []
for h in (-0.16, -0.05, 0.12, 0.3, L - 0.02, L + htop * 0.3, L + htop * 0.6):
    p = back_pt(h, 0.07) if h >= 0 else pel + spine_ax * h + back * (bd + 0.07)
    col.append(cbox(p, side, back, 0.07, 0.05))
loft(col, C_DARK, crease=0.6)
# (the side rails and cross braces removed: the Developer 2026-11-18 "random black frame bits now everywhere")

# --- THE LEG ENCLOSURES (the Developer 2026-11-18: "sort out some nice looking pedals / leg enclosures", "I still want
# visually depressable pedals"): each shin in a shell, its walls up past the shin's middle, a guard plate over the shin's
# front; the foot in a walled housing, heel cup and toe stop, open over the pedal (its own object, hinged at the heel, so
# the game can press it down); a strut from the housing to the floor; the knee pivot drum bridged back to the pan --------
sole = 0.0
FLOOR = -1.65
PEDALS = []
for s in ("l", "r"):
    sx = 1.0 if joints["knee_" + s].x > 0 else -1.0  # (turned to face game forward: the pilot's left is -x)
    k, an, ball = joints["knee_" + s], joints["ankle_" + s], joints["ball_" + s]
    ax = (an - k).normalized()
    calf = [v for v in vs if 0.0 < (v - k).dot(ax) < (an - k).length and (v - k - ax * (v - k).dot(ax)).length < 0.2 and v.x * sx > 0]
    down = (-Z - ax * (-Z).dot(ax)).normalized()
    cr = max((v - k).dot(down) for v in calf)
    ctop = max((v - k).dot(-down) for v in calf)  # (the shin's front, above its axis)
    foot = [v for v in vs if (v - an).length < 0.4 and v.z < an.z + 0.02 and v.x * sx > 0 and v.y > an.y - 0.12]
    sole = min(v.z for v in foot)
    fy0, fy1 = min(v.y for v in foot) - 0.02, max(v.y for v in foot) + 0.03
    fx = (an.x + ball.x) / 2
    ptop = sole - 0.003  # (the pedal plate's top, under the sole: the housing's floor below its travel)
    secs = []
    for (p, w, wing) in ((k + ax * 0.0, 0.095, 0.06), (k + ax * 0.05, 0.105, 0.12), ((k + an) / 2, 0.11, 0.13), (an - ax * 0.08, 0.11, 0.13)):
        secs.append(usec(p + down * (cr + 0.008), side, -down, w, wing, 0.055))
    for (y, w, wing, dz) in ((fy0 + 0.02, 0.115, 0.13, -0.06), ((fy0 + fy1) / 2, 0.12, 0.15, -0.11), (fy1 - 0.02, 0.118, 0.15, -0.12), (fy1 + 0.04, 0.1, 0.12, -0.115), (fy1 + 0.065, 0.06, 0.06, -0.1), (fy1 + 0.075, 0.02, 0.015, -0.09)):  # (tapered shut at the toe: a flat concave cap shaded badly)
        secs.append(usec(V((fx, y, ptop + dz)), side, Z, w, wing, 0.05))
    loft(secs, C_BLOCK, crease=0.9)
    loft([usec(p + down * (cr - 0.002), side, -down, 0.07, 0.035, 0.015) for p in (k + ax * 0.06, ((k + an) / 2), an - ax * 0.1)], C_PAD, crease=0.9)
    # the shin guard: a curved plate over the shin's front, a little clear of it
    loft([usec(p - down * (ctop + 0.008), side, down, w, 0.065, 0.016) for (p, w) in ((k + ax * 0.16, 0.055), ((k + an) / 2, 0.065), (an - ax * 0.12, 0.06))], C_BLOCK, crease=0.9)  # (curved round the shin, the lower two thirds)
    # the strut from the housing to the floor, its foot plate on the floor
    fm = V((fx, (fy0 + fy1) / 2 - 0.02, ptop - 0.08))
    loft([cbox(V((fx, fm.y, z)), X, Y, 0.05, 0.075) for z in (fm.z, (fm.z + FLOOR) / 2, FLOOR + 0.045)], C_DARK, crease=0.6)
    loft([cbox(V((fx, fm.y, z)), X, Y, 0.085, 0.11) for z in (FLOOR + 0.03, FLOOR + 0.004)], C_DARK, crease=0.8)
    # the knee pivot: a drum outboard of the knee, bridged back to the pan's flank
    kp = k + down * (cr * 0.4) + V((sx * 0.14, 0.0, 0.0))
    pa = V((sx, 0.0, 0.0))
    loft([ring(kp - pa * 0.035, pa, 0.045), ring(kp - pa * 0.03, pa, 0.068), ring(kp + pa * 0.03, pa, 0.068), ring(kp + pa * 0.035, pa, 0.045)], C_DARK, crease=0.5)
    PEDALS.append((s, sx, V((fx, fy0 + 0.035, ptop - 0.012)), fy1 - 0.02, ptop))

# --- the console arms: slimmer tapered shells, crisp-edged, rolled in; a recessed deck round each grip; the arm rests;
# the hinge pods and their links ------------------------------------------------------------------------------------------
for s in ("l", "r"):
    sx = 1.0 if joints["elbow_" + s].x > 0 else -1.0
    el, wr, gp = joints["elbow_" + s], joints["wrist_" + s], joints["grip_" + s]
    _rot = mathutils.Matrix.Rotation(math.radians(-sx * ARM_ROLL), 4, "Y")
    _piv = V(gp)

    def tr(q, _r=_rot, _p=_piv):
        return _p + (_r @ (V(q) - _p))
    # THE CONSOLE ARM AT FOREARM HEIGHT (the Developer 2026-11-18: "the ACTUAL joystick, where its sat on and mounted, that
    # needed to come up", "its thigh level, too low"): its top follows the forearm's underside: high at the back under the
    # elbow (the arm rest), ramping down to the stick's mount under the hand (the stick's own height, STICK_K of the first
    # blockout's, above it: its grip in the hand)
    _fa = (wr - el).normalized()

    def _near_fore(v, _e=el, _w=wr, _d=_fa):
        t = max(-0.08, min((v - _e).dot(_d), (_w - _e).length))
        return (v - (_e + _d * t)).length < 0.07
    arm_v = [v for v in vs if v.x * sx > 0.12 and _near_fore(v) and v.z < el.z + 0.03]  # (the forearm and elbow only: the thigh lies just below)

    def under_z(y, _a=arm_v):
        near = [v.z for v in _a if abs(v.y - y) < 0.035]
        return min(near) if near else None
    # (then, the Developer's paint-over: a level slab at forearm height, the stick on its top at the front, nothing under it)
    rz = [z for z in (under_z(el.y - 0.02), under_z(el.y + 0.04), under_z((el.y + wr.y) / 2)) if z is not None]
    deck = (min(rz) if rz else el.z - 0.06) - 0.025  # (the slab's top: under the forearm, the stick's mount on it)
    DECKS[s] = deck
    SLAB = 0.14
    y0, y1 = el.y - 0.2, gp.y + 0.14  # (its back to the seat's back support)
    cx = gp.x + sx * 0.02
    secs = []
    for (y, hw, k_, dz) in ((y0, 0.05, 0.3, -0.01), (y0 + 0.012, 0.062, 0.18, -0.002), (y0 + 0.05, 0.07, 0.16, 0.0), (gp.y + 0.08, 0.07, 0.16, 0.0), (y1 - 0.012, 0.066, 0.18, -0.002), (y1, 0.052, 0.3, -0.01)):
        secs.append([tr(q) for q in rsec(V((cx, y, deck + dz)), side, Z, hw, SLAB + dz * 2, k_)])
    loft(secs, C_BLOCK, crease=0.7)
    # the recessed control deck round the stick's pivot (dark, a hair under the top)
    py = gp.y + (0.0825 - 0.07) * STICK_K + 0.07
    loft([[tr(q) for q in rsec(V((cx, y, deck + 0.002)), side, Z, 0.058, 0.01, 0.3)] for y in (py - 0.075, py + 0.075)], C_DARK, crease=0.9)
    # the arm rest's gel cushion on the slab's top, under the elbow and forearm, behind the stick
    loft([[tr(q) for q in rsec(V((cx - sx * 0.004, y, deck + 0.016)), side, Z, 0.046, 0.02, 0.45)] for y in (y0 + 0.03, el.y, py - 0.1)], C_PAD, crease=0.9)
    # ITS WEB (the Developer 2026-11-18: "rework the sides of the armrest to make them more solid ... open spaces"): under the
    # slab's back half, solid down into the seat's thigh bolster: the arm one piece with the seat; its front overhangs
    wsecs = []
    for y in (y0 + 0.01, y0 + 0.05, el.y + 0.02, el.y + 0.1, el.y + 0.15):
        wt = deck - SLAB + 0.03
        wb = pan_z(min(max(y, hipm.y - 0.15), yf)) - 0.06
        wsecs.append([tr(q) for q in rsec(V((cx - sx * 0.01, y, wt)), side, Z, 0.062 if y < el.y + 0.12 else 0.05, max(0.05, wt - wb), 0.2)])
    loft(wsecs, C_BLOCK, crease=0.7)
    rear = deck
    # THE UPPER ARM (the Developer 2026-11-18: "beef up ... the upper arm bit"): the exoskeleton's master arm: the shoulder
    # pod, an upper link down to an elbow drum outboard behind the pilot's elbow, a lower link into the console's back
    sh = joints["shoulder_" + s]
    pa = V((sx, 0.0, 0.0))
    hp = sh + back * 0.19 + V((sx * 0.1, 0.0, -0.05))
    loft([ring(hp - pa * 0.07, pa, 0.06), ring(hp - pa * 0.065, pa, 0.088), ring(hp + pa * 0.065, pa, 0.088), ring(hp + pa * 0.07, pa, 0.06)], C_BLOCK, crease=0.6)
    loft([ring(hp + pa * 0.068, pa, 0.05), ring(hp + pa * 0.078, pa, 0.042)], C_DARK, crease=0.6)
    ep = V((sx * (abs(el.x) + 0.11), el.y - 0.07, el.z - 0.09))
    loft([ring(ep - pa * 0.045, pa, 0.04), ring(ep - pa * 0.04, pa, 0.062), ring(ep + pa * 0.04, pa, 0.062), ring(ep + pa * 0.045, pa, 0.04)], C_BLOCK, crease=0.6)
    loft([ring(ep + pa * 0.043, pa, 0.034), ring(ep + pa * 0.05, pa, 0.028)], C_DARK, crease=0.6)
    strut(hp + V((0, 0.0, -0.03)), ep + V((0, 0.0, 0.02)), 0.04, 0.055, C_BLOCK, mids=2)
    strut(ep + V((0, 0.02, -0.02)), tr(V((cx + sx * 0.03, y0 + 0.08, rear - 0.07))), 0.038, 0.05, C_BLOCK, mids=1)

# --- THE SEAT MOUNT (the Developer 2026-11-18: "the seats mount"): a sled across the floor rails, a chunky waisted column,
# a yoke under the pan, two diagonal struts from the sled's front up to the yoke ------------------------------------------
ped_top = pan_back_z - 0.08
pcy = hipm.y - 0.1
loft([cbox(V((0.0, y, FLOOR + 0.04)), X, Z, 0.3, 0.035) for y in (yb - 0.16, (yb + yf) / 2, yf + 0.16)], C_DARK, crease=0.8)  # the sled
loft([cbox(V((0.0, pcy, z)), X, Y, a, b) for (z, a, b) in ((FLOOR + 0.07, 0.13, 0.16), (FLOOR + 0.2, 0.1, 0.12), ((FLOOR + ped_top) / 2 + 0.05, 0.09, 0.11), (ped_top - 0.06, 0.11, 0.14))], C_DARK, crease=0.7)
loft([cbox(V((0.0, y, pan_z(y) - 0.11)), X, Z, 0.2, 0.03) for y in (hipm.y - 0.2, (hipm.y + yf) / 2, yf - 0.06)], C_DARK, crease=0.8)  # the yoke
for sx in (-1, 1):
    strut(V((sx * 0.16, yf + 0.12, FLOOR + 0.07)), V((sx * 0.17, yf - 0.08, pan_z(yf - 0.08) - 0.13)), 0.025, 0.03, C_DARK, mids=1)

# --- the hard parts: the sticks (bevelled), the rails ---------------------------------------------------------------------
for s in ("l", "r"):
    sx = 1.0 if joints["elbow_" + s].x > 0 else -1.0
    gp = joints["grip_" + s]
    _rot = mathutils.Matrix.Rotation(math.radians(-sx * ARM_ROLL), 4, "Y")
    deck = gp.z - 0.17
    _sp = V((gp.x, gp.y + 0.07, deck))
    _lift = DECKS[s] - deck  # (the stick built about its first pivot, then raised onto the slab)

    def stf(q, _r=_rot, _p=V(gp), _s=_sp, _lift=_lift):
        return _p + (_r @ ((_s + (V(q) - _s) * STICK_K + V((0.0, 0.0, _lift))) - _p))  # (lifted onto its slab's top)

    def hulls(pts, c):
        hull([stf(q) for q in pts], c)

    def cyls(p0, p1, r, c, n=14):
        cyl(stf(p0), stf(p1), r * STICK_K, c, n)
    GRIPS[s] = {"bar": gm(stf(V((gp.x, gp.y - 0.032, gp.z)))), "up": gm((stf(V((gp.x, gp.y - 0.032, gp.z + 0.05))) - stf(V((gp.x, gp.y - 0.032, gp.z)))).normalized()),
                "fwd": gm((stf(V((gp.x, gp.y + 0.05, gp.z))) - stf(V((gp.x, gp.y, gp.z)))).normalized()), "hat": gm(stf(V((gp.x, gp.y, gp.z + 0.095))))}
    # THE STICK (the Developer's paint-over on the Codex frame: a closed D standing fore and aft, the hand inside the D on
    # its curved back, a ridged flat front, a thumb knob): at STICK_K about its pivot, rolled in with the arm
    DW = 0.026
    zt, zb = gp.z + 0.085, deck + 0.055
    yf0, yf1 = gp.y + 0.115, gp.y + 0.165
    for kk in range(5):
        zr = zb + 0.03 + kk * 0.032
        hulls([V((gp.x + dx, yf1 + dy, zr + dz)) for dx in (-DW * 1.15, DW * 1.15) for dy in (0.0, 0.008) for dz in (-0.009, 0.009)], C_DARK)
    # the D itself: one closed tube round its centreline (thicker down the front slab), subdivided smooth with the seat
    dpath = [(0.14, zt, 0.026), (0.14, gp.z + 0.03, 0.026), (0.14, gp.z - 0.03, 0.026), (0.14, zb + 0.005, 0.024), (0.09, zb - 0.002, 0.016), (0.03, zb, 0.016),
             (-0.015, zb + 0.022, 0.017), (-0.032, gp.z - 0.03, 0.018), (-0.032, gp.z + 0.03, 0.018), (-0.018, zt - 0.018, 0.017), (0.03, zt, 0.016), (0.09, zt + 0.003, 0.018)]
    dpts = [stf(V((gp.x, gp.y + dy, z))) for (dy, z, th) in dpath]
    dsecs = []
    for i_, (dy, z, th) in enumerate(dpath):
        tng = (dpts[(i_ + 1) % len(dpts)] - dpts[i_ - 1]).normalized()
        ax1 = (_rot @ X).normalized()
        dsecs.append(cbox(dpts[i_], ax1, tng.cross(ax1).normalized(), DW * STICK_K, th * STICK_K, 0.45))
    loft(dsecs + [dsecs[0]], C_STICK, cap=False)
    # THE FIRE CONTROLS (the Developer 2026-11-18: "add fire control buttons to the joysticks", our cockpit's style): a red
    # fire button in a guard ring on the top, a four-way hat where the thumb sits at the top-back, a weapon-select button
    # beside it; the trigger under the index finger inside the D (its own node, pulled by the game like the old sticks')
    # (each sits on the D's top as built: its centreline's height plus its half thickness at that point, within its width;
    # the Developer 2026-11-18 "check buttons on the joystick they float")
    _top = [(-0.018, zt - 0.018, 0.017), (0.03, zt, 0.016), (0.09, zt + 0.003, 0.018), (0.14, zt, 0.026)]

    def top_z(dy):
        for (ya, za, ta), (yb_, zb_, tb_) in zip(_top, _top[1:]):
            if ya <= dy <= yb_:
                t = (dy - ya) / (yb_ - ya)
                return za + (zb_ - za) * t + ta + (tb_ - ta) * t - 0.003
        return zt + 0.015
    zf, zs, zh = top_z(0.095), top_z(0.05), top_z(0.0)
    cyls(V((gp.x, gp.y + 0.095, zf - 0.004)), V((gp.x, gp.y + 0.095, zf + 0.006)), 0.023, C_DARK, 16)  # the guard ring
    cyls(V((gp.x, gp.y + 0.095, zf)), V((gp.x, gp.y + 0.095, zf + 0.016)), 0.016, C_RED, 16)  # the fire button
    cyls(V((gp.x, gp.y, zh - 0.004)), V((gp.x, gp.y, zh + 0.007)), 0.02, C_DARK, 14)  # the hat's base
    for (ax_, ay_) in ((0.0, 1.0), (1.0, 0.0)):  # its cross cap
        hulls([V((gp.x + ax_ * dd + ay_ * ww, gp.y + ay_ * dd + ax_ * ww, z)) for dd in (-0.017, 0.017) for ww in (-0.005, 0.005) for z in (zh + 0.006, zh + 0.015)], C_STICK)
    hulls([V((gp.x + dx, gp.y + 0.05 + dy, z)) for dx in (-0.01, 0.01) for dy in (-0.01, 0.01) for z in (zs - 0.004, zs + 0.01)], C_LAMP)  # the weapon-select button
    tp = V((gp.x, gp.y - 0.012, gp.z + 0.05))  # (the trigger's pivot, at its root under the top)
    TRIGGERS.append((s, stf(tp), [stf(V((gp.x + dx, y, z))) for dx in (-0.011, 0.011) for (y, z) in ((gp.y - 0.012, gp.z + 0.05), (gp.y + 0.012, gp.z + 0.05), (gp.y + 0.03, gp.z + 0.02), (gp.y + 0.026, gp.z - 0.01), (gp.y + 0.012, gp.z + 0.0))]))
    py = (gp.y + yf1) * 0.5
    hulls([V((gp.x + dx, py + dy, deck + dz)) for dx in (-0.065, 0.065) for dy in (-0.09, 0.09) for dz in (-0.01, 0.022)], C_DARK)
    cyls(V((gp.x, py, deck + 0.022)), V((gp.x, py, deck + 0.04)), 0.05, C_BLOCK, 20)
    cyls(V((gp.x, py, deck + 0.04)), V((gp.x, py, zb - 0.005)), 0.036, C_DARK, 16)
for sx in (-1, 1):  # the floor rails under the sled
    hull([V((sx * x, y, z)) for x in (0.22, 0.3) for y in (yb - 0.25, yf + 0.3) for z in (FLOOR, FLOOR + 0.02)], C_DARK)


# THE PEDALS (the Developer 2026-11-18: "I still want visually depressable pedals"): each its own object, its origin on its
# hinge at the heel (game: rotate it about its local x to press it); a treaded plate, a toe strap, the hinge barrel
PEDAL_OBS = []
for (s, sx, hinge, ytoe, ptop) in PEDALS:
    pb = bmesh.new()
    pc = pb.loops.layers.color.new("Col")

    def phull(pts, c, _b=pb, _c=pc):
        tb = bmesh.new()
        vv = [tb.verts.new(V(p) - hinge) for p in pts]
        res = bmesh.ops.convex_hull(tb, input=vv)
        bmesh.ops.delete(tb, geom=list({e for e in res["geom_interior"] + res["geom_unused"] if isinstance(e, bmesh.types.BMVert)}), context="VERTS")
        bmesh.ops.recalc_face_normals(tb, faces=tb.faces[:])
        mm = {v: _b.verts.new(v.co) for v in tb.verts}
        for f in tb.faces:
            nf = _b.faces.new([mm[v] for v in f.verts])
            for lp in nf.loops:
                lp[_c] = (*c, 1.0)
        tb.free()
    # (proper pedals, the Developer 2026-11-18: "proper pedals, that depress visibly": a plate a little wider than the boot
    # with a raised rim so it shows past the sole, treads, a toe strap; the hinge barrel at the heel on fixed brackets; a
    # damper under the toe, its rod on the pedal, its cylinder fixed in the well; PEDAL_TRAVEL down at the toe, the well
    # deep enough for it)
    x0, x1 = hinge.x - 0.078, hinge.x + 0.078
    phull([V((x, y, z)) for x in (x0, x1) for y in (hinge.y - 0.012, ytoe + 0.012) for z in (ptop - 0.02, ptop - 0.004)], C_BLOCK)  # the plate
    for xa, xb in ((x0, x0 + 0.012), (x1 - 0.012, x1)):  # its rim, down each side
        phull([V((x, y, z)) for x in (xa, xb) for y in (hinge.y, ytoe + 0.012) for z in (ptop - 0.004, ptop + 0.012)], C_DARK)
    phull([V((x, y, z)) for x in (x0, x1) for y in (ytoe, ytoe + 0.012) for z in (ptop - 0.004, ptop + 0.02)], C_DARK)  # the toe lip
    for kk in range(7):  # the treads
        y = hinge.y + 0.035 + kk * (ytoe - hinge.y - 0.06) / 6
        phull([V((x, y + dy, z)) for x in (x0 + 0.016, x1 - 0.016) for dy in (-0.005, 0.005) for z in (ptop - 0.004, ptop)], C_DARK)
    for dx in (x0 + 0.004, x1 - 0.004):  # the toe strap's posts and its arch over the instep
        phull([V((dx + ddx, ytoe - 0.09 + dy, z)) for ddx in (-0.005, 0.005) for dy in (-0.012, 0.012) for z in (ptop, ptop + 0.07)], C_DARK)
    phull([V((x, ytoe - 0.09 + dy, ptop + 0.065 + dz)) for x in (x0 - 0.002, x1 + 0.002) for dy in (-0.016, 0.016) for dz in (0.0, 0.01)], C_DARK)
    phull([V((x, y, z)) for x in (x0 + 0.02, x1 - 0.02) for y in (hinge.y - 0.004, hinge.y + 0.02) for z in (ptop - 0.03, ptop - 0.018)], C_DARK)  # the heel lug onto the barrel
    phull(ring(hinge + V((-0.06, 0.0, 0.0)), X, 0.017, 12) + ring(hinge + V((0.06, 0.0, 0.0)), X, 0.017, 12), C_DARK)  # the barrel
    dy_ = ytoe - 0.07  # (the damper, under the toe)
    phull(ring(V((hinge.x, dy_, ptop - 0.03)), Z, 0.009, 10) + ring(V((hinge.x, dy_, ptop - 0.085)), Z, 0.009, 10), C_STICK)  # its rod (moves)
    phull([V((hinge.x + dx, dy_ + ddy, z)) for dx in (-0.025, 0.025) for ddy in (-0.012, 0.012) for z in (ptop - 0.03, ptop - 0.02)], C_DARK)  # its clevis
    # the fixed parts, in the seat's own mesh: the hinge brackets either side of the barrel, the damper's cylinder
    for dx in (-0.075, 0.075):
        hull([V((hinge.x + dx + ddx, hinge.y + dy, z)) for ddx in (-0.01, 0.01) for dy in (-0.025, 0.025) for z in (hinge.z - 0.06, hinge.z + 0.01)], C_DARK)
    hull(ring(V((hinge.x, dy_, ptop - 0.07)), Z, 0.018, 12) + ring(V((hinge.x, dy_, ptop - 0.125)), Z, 0.018, 12), C_DARK)
    me_ = bpy.data.meshes.new("pedal_" + s)
    pb.to_mesh(me_)
    pb.free()
    ob = bpy.data.objects.new("pedal_" + s, me_)
    ob.location = hinge
    bpy.context.scene.collection.objects.link(ob)
    md = ob.modifiers.new("bev", "BEVEL")
    md.width = 0.002
    md.segments = 2
    md.limit_method = "ANGLE"
    bpy.context.view_layer.objects.active = ob
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    bpy.ops.object.modifier_apply(modifier=md.name)
    PEDAL_OBS.append(ob)


TRIGGER_OBS = []
for (s, piv, pts) in TRIGGERS:  # (each its own node, its origin on its pivot: the game pulls it back about its local x)
    tb = bmesh.new()
    tc = tb.loops.layers.color.new("Col")
    vv = [tb.verts.new(V(p) - piv) for p in pts]
    res = bmesh.ops.convex_hull(tb, input=vv)
    bmesh.ops.delete(tb, geom=list({e for e in res["geom_interior"] + res["geom_unused"] if isinstance(e, bmesh.types.BMVert)}), context="VERTS")
    bmesh.ops.recalc_face_normals(tb, faces=tb.faces[:])
    for f in tb.faces:
        for lp in f.loops:
            lp[tc] = (*C_STICK, 1.0)
    me_ = bpy.data.meshes.new("trigger_" + s)
    tb.to_mesh(me_)
    tb.free()
    ob = bpy.data.objects.new("trigger_" + s, me_)
    ob.location = piv
    bpy.context.scene.collection.objects.link(ob)
    TRIGGER_OBS.append(ob)


def to_obj(b, name, smooth_levels=0, bevel=0.0):
    me_ = bpy.data.meshes.new(name)
    b.to_mesh(me_)
    b.free()
    ob = bpy.data.objects.new(name, me_)
    bpy.context.scene.collection.objects.link(ob)
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    if smooth_levels:
        md = ob.modifiers.new("sub", "SUBSURF")
        md.levels = md.render_levels = smooth_levels
        bpy.ops.object.modifier_apply(modifier=md.name)
    if bevel:
        md = ob.modifiers.new("bev", "BEVEL")
        md.width = bevel
        md.segments = 2
        md.limit_method = "ANGLE"
        bpy.ops.object.modifier_apply(modifier=md.name)
    for p in ob.data.polygons:
        p.use_smooth = True
    return ob


bmesh.ops.recalc_face_normals(SM, faces=SM.faces[:])


def overlap_report(bms):
    """--overlaps: every separate part (each loft and hull is its own piece) tested against every other (their surfaces
    intersecting); the pairs printed with where they meet (game space) and their colours."""
    from mathutils.bvhtree import BVHTree
    parts = []
    for b, cl in bms:
        b.verts.ensure_lookup_table()
        seen = set()
        for f0 in b.faces:
            if f0.index in seen:
                continue
            stack, comp = [f0], []
            seen.add(f0.index)
            while stack:
                f = stack.pop()
                comp.append(f)
                for e in f.edges:
                    for g in e.link_faces:
                        if g.index not in seen:
                            seen.add(g.index)
                            stack.append(g)
            vmap, polys = {}, []
            for f in comp:
                polys.append([vmap.setdefault(v.index, len(vmap)) for v in f.verts])
            co = [None] * len(vmap)
            for vi, k in vmap.items():
                co[k] = b.verts[vi].co.copy()
            col = tuple(round(x, 2) for x in comp[0].loops[0][cl][:3])
            parts.append((BVHTree.FromPolygons(co, polys), sum(co, V((0, 0, 0))) / len(co), col))
    names = {tuple(round(x, 2) for x in c): n for n, c in (("block", C_BLOCK), ("pad", C_PAD), ("dark", C_DARK), ("stick", C_STICK), ("red", C_RED), ("lamp", C_LAMP))}
    hits = 0
    for i in range(len(parts)):
        for j in range(i + 1, len(parts)):
            ov = parts[i][0].overlap(parts[j][0])
            if ov:
                hits += 1
                print("OVERLAP %s@%s  x  %s@%s  (%d face pairs)" % (names.get(parts[i][2], parts[i][2]), gm(parts[i][1]), names.get(parts[j][2], parts[j][2]), gm(parts[j][1]), len(ov)))
    print("OVERLAPS", hits, "pairs among", len(parts), "parts")


if "--overlaps" in a:
    overlap_report([(SM, SCOL), (BM, COL)])
smooth_ob = to_obj(SM, "block", smooth_levels=2)
hard_ob = to_obj(BM, "block_hard", bevel=0.003)
bpy.ops.object.select_all(action="DESELECT")
smooth_ob.select_set(True)
hard_ob.select_set(True)
bpy.context.view_layer.objects.active = smooth_ob
bpy.ops.object.join()
blk = smooth_ob
me = blk.data
# THE SEAT'S TEXTURE (the Developer 2026-11-18: "texture and refine"): the GPT tiles (assets/cockpit/src/tex/: seat-shell
# 0.6 m, seat-gel 0.4 m, frame-metal 0.3 m, stick-grip 0.12 m) laid on in the UVs at their real sizes, red and the lamps
# plain; ambient occlusion over all; darkened to the pod's (SEAT_DARK); assets/cockpit/lore_block_albedo.png.
import numpy as np
SEAT_DARK = 0.6
TEXDIR = os.path.join(ROOT, "assets", "cockpit", "src", "tex")
bpy.ops.object.select_all(action="DESELECT")
blk.select_set(True)
bpy.context.view_layer.objects.active = blk
bpy.ops.object.mode_set(mode="EDIT")
bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.uv.smart_project(angle_limit=math.radians(50.0), island_margin=0.003, scale_to_bounds=False)
bpy.ops.object.mode_set(mode="OBJECT")
_uvl = me.uv_layers.active
_ua = _wa = 0.0
for poly in me.polygons:
    uv = [_uvl.data[li].uv for li in poly.loop_indices]
    n_ = len(uv)
    _ua += abs(sum(uv[i].x * uv[(i + 1) % n_].y - uv[(i + 1) % n_].x * uv[i].y for i in range(n_))) * 0.5
    _wa += poly.area
UVM = math.sqrt(_ua / _wa)
_col = me.color_attributes[0]
TILES = {C_BLOCK: ("seat-shell.png", 0.6), C_PAD: ("seat-gel.png", 0.4), C_DARK: ("frame-metal.png", 0.3), C_STICK: ("stick-grip.png", 0.12), C_RED: (None, 0), C_LAMP: (None, 0), C_BLUE: ("seat-shell.png", 0.6, C_BLUE)}
KEYS = list(TILES.keys())


def _lin(v):
    return v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4


def kind_of(poly):
    c = _col.data[poly.loop_indices[0]].color
    return min(range(len(KEYS)), key=lambda i: min(sum((c[j] - KEYS[i][j]) ** 2 for j in range(3)), sum((c[j] - _lin(KEYS[i][j])) ** 2 for j in range(3))))


def tile_mat(i, uvm=None):
    fname, metres = TILES[KEYS[i]][:2]
    tint = TILES[KEYS[i]][2] if len(TILES[KEYS[i]]) > 2 else None
    m = bpy.data.materials.new("seat%d" % i)
    m.use_nodes = True
    nt = m.node_tree
    for n in list(nt.nodes):
        nt.nodes.remove(n)
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    em = nt.nodes.new("ShaderNodeEmission")
    if fname:
        tc = nt.nodes.new("ShaderNodeTexCoord")
        mp = nt.nodes.new("ShaderNodeMapping")
        mp.inputs["Scale"].default_value = (1.0 / ((uvm or UVM) * metres),) * 3
        nt.links.new(tc.outputs["UV"], mp.inputs[0])
        it = nt.nodes.new("ShaderNodeTexImage")
        it.image = bpy.data.images.load(os.path.join(TEXDIR, fname), check_existing=True)
        it.interpolation = "Cubic"
        nt.links.new(mp.outputs[0], it.inputs["Vector"])
        if tint:  # (the shell's plating, its grey turned to the tint)
            mx = nt.nodes.new("ShaderNodeMix")
            mx.data_type = "RGBA"
            mx.blend_type = "MULTIPLY"
            mx.inputs["Factor"].default_value = 1.0
            nt.links.new(it.outputs["Color"], mx.inputs["A"])
            mx.inputs["B"].default_value = (*[c_ * 1.6 for c_ in tint], 1.0)
            nt.links.new(mx.outputs["Result"], em.inputs["Color"])
        else:
            nt.links.new(it.outputs["Color"], em.inputs["Color"])
    else:
        em.inputs["Color"].default_value = (*KEYS[i], 1.0)
    nt.links.new(em.outputs[0], out.inputs["Surface"])
    return m


_mats = [tile_mat(i) for i in range(len(KEYS))]
for m in _mats:
    me.materials.append(m)
for poly in me.polygons:
    poly.material_index = kind_of(poly)
_sc = bpy.context.scene
_sc.render.engine = "CYCLES"
_sc.cycles.device = "CPU"
_sc.cycles.samples = 12
_sc.render.bake.margin = 6
STEX = 4096


def _bake(kind, img):
    for m in _mats:
        tn = m.node_tree.nodes.new("ShaderNodeTexImage")
        tn.image = img
        m.node_tree.nodes.active = tn
    bpy.ops.object.bake(type=kind)
    for m in _mats:
        m.node_tree.nodes.remove(m.node_tree.nodes.active)


_emit = bpy.data.images.new("s_emit", STEX, STEX, alpha=False, float_buffer=True)
_ao = bpy.data.images.new("s_ao", STEX, STEX, alpha=False, float_buffer=True)
_hide = [o for o in _sc.objects if o != blk and o.type == "MESH" and o != body]
_bake("EMIT", _emit)
_sc.world = bpy.data.worlds.new("w_bake")
_sc.world.light_settings.distance = 0.08
_bake("AO", _ao)
E_ = np.array(_emit.pixels[:], dtype=np.float32).reshape(STEX, STEX, 4)
A_ = np.array(_ao.pixels[:], dtype=np.float32).reshape(STEX, STEX, 4)
F_ = E_.copy()
F_[..., :3] = np.clip(E_[..., :3] * (0.45 + 0.55 * A_[..., :1]) * SEAT_DARK, 0.0, 1.0)
F_[..., :3] = np.where(F_[..., :3] <= 0.0031308, F_[..., :3] * 12.92, 1.055 * np.power(F_[..., :3], 1 / 2.4) - 0.055)
SEAT_ALB = bpy.data.images.new("lore_block_albedo", STEX, STEX, alpha=False)
SEAT_ALB.pixels[:] = F_.reshape(-1)
SEAT_ALB.filepath_raw = os.path.join(ROOT, "assets", "cockpit", "lore_block_albedo.png")
SEAT_ALB.file_format = "PNG"
SEAT_ALB.save()


# THE NORMAL MAP (the Developer 2026-11-18: "KEEP TEXTURING"): each tile's luminance taken as height (the seams, the gel's
# quilt, the grip's stipple, the frame's grain recessed), baked through the same materials, its slopes turned to
# tangent-space normals (OpenGL, Y up: glTF's and Godot's); assets/cockpit/lore_block_normal.png
NSTR = 1.6  # (5 made every tile's grain a hammered, lumpy surface)


def height_mode(mats):
    for m in mats:
        nt = m.node_tree
        em = next(n for n in nt.nodes if n.type == "EMISSION")
        it = next((n for n in nt.nodes if n.type == "TEX_IMAGE" and n.image and n.image.name != "s_emit"), None)
        if it is None:
            em.inputs["Color"].default_value = (0.5, 0.5, 0.5, 1.0)
            continue
        bw = nt.nodes.new("ShaderNodeRGBToBW")
        nt.links.new(it.outputs["Color"], bw.inputs[0])
        nt.links.new(bw.outputs[0], em.inputs["Color"])


def to_normal(img, size, path):
    H = np.array(img.pixels[:], dtype=np.float32).reshape(size, size, 4)[..., 0]
    for _ in range(2):  # (a soft box blur: the tiles' fine grain out, the seams and the quilt's channels kept)
        H = (H + np.roll(H, 1, 0) + np.roll(H, -1, 0) + np.roll(H, 1, 1) + np.roll(H, -1, 1)) / 5.0
    dv, du = np.gradient(H)
    k = NSTR * size / 4096.0
    n = np.stack([-du * k * 8.0, -dv * k * 8.0, np.ones_like(H)], axis=-1)
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    out = np.ones((size, size, 4), dtype=np.float32)
    out[..., :3] = n * 0.5 + 0.5
    im = bpy.data.images.new(os.path.basename(path), size, size, alpha=False)
    im.colorspace_settings.name = "Non-Color"
    im.pixels[:] = out.reshape(-1)
    im.filepath_raw = path
    im.file_format = "PNG"
    im.save()
    return im


height_mode(_mats)
_hgt = bpy.data.images.new("s_hgt", STEX, STEX, alpha=False, float_buffer=True)
_bake("EMIT", _hgt)
SEAT_NRM = to_normal(_hgt, STEX, os.path.join(ROOT, "assets", "cockpit", "lore_block_normal.png"))
me.materials.clear()
print("BLOCK texture baked", SEAT_ALB.filepath_raw)

# THE PARTS' TEXTURES (the pedals and the triggers, their own nodes): each unwrapped and baked the same way to its own map,
# assets/cockpit/lore_<pedal_l|pedal_r|trigger_l|trigger_r>_albedo.png (and _normal)
PART_TEX = {}


def bake_part(ob, size):
    global _mats
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(50.0), island_margin=0.01, scale_to_bounds=False)
    bpy.ops.object.mode_set(mode="OBJECT")
    pm = ob.data
    ul = pm.uv_layers.active
    ua = wa = 0.0
    for poly in pm.polygons:
        uv = [ul.data[li].uv for li in poly.loop_indices]
        n_ = len(uv)
        ua += abs(sum(uv[i].x * uv[(i + 1) % n_].y - uv[(i + 1) % n_].x * uv[i].y for i in range(n_))) * 0.5
        wa += poly.area
    uvm = math.sqrt(ua / max(wa, 1e-9))
    pc = pm.color_attributes[0]
    mats = [tile_mat(i, uvm) for i in range(len(KEYS))]
    for m in mats:
        pm.materials.append(m)
    for poly in pm.polygons:
        c = pc.data[poly.loop_indices[0]].color
        poly.material_index = min(range(len(KEYS)), key=lambda i: min(sum((c[j] - KEYS[i][j]) ** 2 for j in range(3)), sum((c[j] - _lin(KEYS[i][j])) ** 2 for j in range(3))))
    saved = _mats
    _mats = mats
    e = bpy.data.images.new(ob.name + "_e", size, size, alpha=False, float_buffer=True)
    a_ = bpy.data.images.new(ob.name + "_a", size, size, alpha=False, float_buffer=True)
    h = bpy.data.images.new(ob.name + "_h", size, size, alpha=False, float_buffer=True)
    _bake("EMIT", e)
    _bake("AO", a_)
    height_mode(mats)
    _bake("EMIT", h)
    _mats = saved
    E2 = np.array(e.pixels[:], dtype=np.float32).reshape(size, size, 4)
    A2 = np.array(a_.pixels[:], dtype=np.float32).reshape(size, size, 4)
    F2 = E2.copy()
    F2[..., :3] = np.clip(E2[..., :3] * (0.45 + 0.55 * A2[..., :1]) * SEAT_DARK, 0.0, 1.0)
    F2[..., :3] = np.where(F2[..., :3] <= 0.0031308, F2[..., :3] * 12.92, 1.055 * np.power(F2[..., :3], 1 / 2.4) - 0.055)
    alb = bpy.data.images.new("lore_%s_albedo" % ob.name, size, size, alpha=False)
    alb.pixels[:] = F2.reshape(-1)
    alb.filepath_raw = os.path.join(ROOT, "assets", "cockpit", "lore_%s_albedo.png" % ob.name)
    alb.file_format = "PNG"
    alb.save()
    nrm = to_normal(h, size, os.path.join(ROOT, "assets", "cockpit", "lore_%s_normal.png" % ob.name))
    pm.materials.clear()
    PART_TEX[ob.name] = (alb, nrm)


for ob in PEDAL_OBS:
    bake_part(ob, 1024)
for ob in TRIGGER_OBS:
    bake_part(ob, 256)
print("BLOCK parts baked", sorted(PART_TEX))
print("BLOCK tris", sum(len(p.vertices) - 2 for p in me.polygons), "pan top (game y)", round(pan_back_z, 3), round(pan_front_z, 3), "feet sole", round(sole, 3))

os.makedirs(os.path.dirname(POSE_JSON), exist_ok=True)
json.dump({"note": "lore_block.py: the avatar seated, game space (eye at (0,0,%.2f))" % EYE_Z, "recline": RECLINE, "thigh_down": THIGH_DOWN, "shin_down": SHIN_DOWN,
           "scale": AV_SCALE, "joints": {k: gm(v) for k, v in joints.items()}, "grips": GRIPS, "pedals": {o.name: gm(o.location) for o in PEDAL_OBS}}, open(POSE_JSON, "w"), indent=1)
bpy.ops.object.select_all(action="DESELECT")
blk.select_set(True)
for ob in PEDAL_OBS + TRIGGER_OBS:  # (the pedals and triggers, their own nodes: "pedal_l/r" on the heel hinges, "trigger_l/r" on their pivots)
    ob.select_set(True)
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", use_selection=True, export_apply=True, export_materials="NONE", export_vertex_color="ACTIVE", export_active_vertex_color_when_no_material=True, export_reset_pose_bones=False, export_animations=False, export_tangents=True)
print("WROTE", OUT)
os.makedirs(os.path.join(ROOT, "assets", "cockpit", "src"), exist_ok=True)
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(ROOT, "assets", "cockpit", "src", "lore_block.blend"))

# --- shots: in the module ----------------------------------------------------------------------------------------------
if SHOTS:
    os.makedirs(SHOTS, exist_ok=True)
    arm.data.pose_position = "POSE"  # (the glTF export leaves the armature at its rest position)
    bpy.ops.import_scene.gltf(filepath=os.path.join(ROOT, "assets", "cockpit", "lore_module.glb"))
    alb = bpy.data.images.load(os.path.join(ROOT, "assets", "cockpit", "lore_module_albedo.png"))
    mt = bpy.data.materials.new("modtex")
    mt.use_nodes = True
    mt.use_backface_culling = True
    it = mt.node_tree.nodes.new("ShaderNodeTexImage")
    it.image = alb
    mt.node_tree.links.new(it.outputs[0], mt.node_tree.nodes["Principled BSDF"].inputs["Base Color"])
    mg = bpy.data.materials.new("glow")
    mg.use_nodes = True
    cg = mg.node_tree.nodes.new("ShaderNodeVertexColor")  # (the imported glb's colour layer: its default name)
    eg = mg.node_tree.nodes.new("ShaderNodeEmission")
    eg.inputs[1].default_value = 2.5
    mg.node_tree.links.new(cg.outputs[0], eg.inputs[0])
    mg.node_tree.links.new(eg.outputs[0], mg.node_tree.nodes["Material Output"].inputs[0])
    mb = bpy.data.materials.new("seattex")
    mb.use_nodes = True
    ib = mb.node_tree.nodes.new("ShaderNodeTexImage")
    ib.image = SEAT_ALB
    mb.node_tree.links.new(ib.outputs[0], mb.node_tree.nodes["Principled BSDF"].inputs["Base Color"])
    mb.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.55

    def add_normal(mat, img):
        nt = mat.node_tree
        ni = nt.nodes.new("ShaderNodeTexImage")
        ni.image = img
        ni.image.colorspace_settings.name = "Non-Color"
        nm = nt.nodes.new("ShaderNodeNormalMap")
        nt.links.new(ni.outputs["Color"], nm.inputs["Color"])
        nt.links.new(nm.outputs["Normal"], nt.nodes["Principled BSDF"].inputs["Normal"])
    add_normal(mb, SEAT_NRM)
    PART_MAT = {}
    for nm_, (alb_, nrm_) in PART_TEX.items():
        pmat = bpy.data.materials.new("part_" + nm_)
        pmat.use_nodes = True
        pi = pmat.node_tree.nodes.new("ShaderNodeTexImage")
        pi.image = alb_
        pmat.node_tree.links.new(pi.outputs[0], pmat.node_tree.nodes["Principled BSDF"].inputs["Base Color"])
        add_normal(pmat, nrm_)
        PART_MAT[nm_] = pmat
    mv = bpy.data.materials.new("vc")
    mv.use_nodes = True
    cv = mv.node_tree.nodes.new("ShaderNodeVertexColor")
    cv.layer_name = "Col"  # (the block's own layer)
    mv.node_tree.links.new(cv.outputs[0], mv.node_tree.nodes["Principled BSDF"].inputs["Base Color"])
    mv.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.7
    for ob in bpy.context.scene.objects:
        if ob.type != "MESH" or ob == body:
            continue
        ob.data.materials.clear()
        ob.data.materials.append(mt if ob.name.startswith("module") else mg if ob.name.startswith("glow") else mb if ob == blk else PART_MAT.get(ob.name, mv))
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
    cd.clip_start = 0.02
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

    E = (0.0, 0.0, EYE_Z)
    shot("side", (3.2, -0.6, -0.2), (0, -0.75, -0.2), fov=45, hide=("module", "glass", "glow"))
    shot("front34", (1.9, 0.1, -2.6), (0, -0.7, 0.0), fov=45, hide=("module", "glass", "glow"))
    shot("back34", (-1.8, 0.5, 2.4), (0, -0.7, 0.0), fov=45, hide=("module", "glass", "glow"))
    shot("in_pod_side", (0.5, -0.3, -0.3), (-0.3, -0.75, -0.1), fov=95)  # (inside the side kit: 0.9 is in its housings now)
    shot("head_blocks", (0.75, 0.15, -0.75), (0.0, 0.0, 0.25), fov=45, hide=("module", "glass", "glow"))
    shot("head_blocks_back", (-0.7, 0.25, 1.0), (0.0, 0.0, 0.3), fov=45, hide=("module", "glass", "glow"))
    shot("eye_ahead", E, (0, -0.35, -1.0), fov=80, hide=(body.name,))  # (from the eye: the pilot's own head hidden)
    shot("eye_down", E, (0, -1.0, -0.45), fov=90, hide=(body.name,))
    gr = joints["grip_r"] if joints["grip_r"].x > 0 else joints["grip_l"]
    gg = gm(gr)
    sd_ = DECKS["r"] if joints["grip_r"].x > 0 else DECKS["l"]
    shot("stick", (gg[0] + 0.3, sd_ + 0.32, gg[2] + 0.3), (gg[0], sd_ + 0.05, gg[2] - 0.05), fov=30, hide=("module", "glass", "glow", body.name))
    el_ = gm(joints["elbow_r"] if joints["elbow_r"].x > 0 else joints["elbow_l"])
    shot("elbow_rest", (el_[0] + 0.45, el_[1] + 0.05, el_[2] + 0.35), (el_[0], el_[1] - 0.15, el_[2] - 0.05), fov=40, hide=("module", "glass", "glow"))
    shot("legs", (0.75, -0.95, -1.55), (0.0, -1.35, -0.75), fov=55, hide=("module", "glass", "glow"))
    PEDAL_OBS[0].rotation_euler.x = -math.radians(PEDAL_TRAVEL)  # (one pressed: the travel, for the review)
    shot("legs_pressed", (0.75, -0.95, -1.55), (0.0, -1.35, -0.75), fov=55, hide=("module", "glass", "glow"))
    shot("pedals_front", (0.05, -1.25, -1.6), (0.12, -1.47, -0.85), fov=50, hide=("module", "glass", "glow", body.name))
    PEDAL_OBS[0].rotation_euler.x = 0.0
    shot("frame_back", (-0.9, -0.2, 1.4), (0.0, -0.8, 0.1), fov=60, hide=("module", "glass", "glow"))
    shot("over_shoulder", (0.42, 0.38, EYE_Z - 0.05), (0.0, -0.9, -0.45), fov=75, hide=())
