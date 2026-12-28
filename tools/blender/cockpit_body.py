"""The cockpit's first-person pilot body: the 3D pilot's hardsuit body, cut down and posed for the seat.

blender -b --python tools/blender/cockpit_body.py -- <female|male> [out_json]
  reads  assets/pilots/rigged/gel_<sex>.glb (the skinned pilot body: tools/blender/meshy_rig_pilot.py; the
           hardsuit textures tools/blender/hardsuit_tex.py paint on its UVs, kept as they are)
         tools/blender/data/cockpit_body_rest.json (the cockpit pose code's rest: its bone frames, joints, the
           eye, and the 3D figure's bust blend shape; written by the game with --ckbody-dump=<path>)
  writes assets/pilots/cockpit_body_<sex>.json (scripts/cockpit_body.gd, CockpitBody):
           v / n / uv / b / w (4 bones a vertex) / i, "bd" + "n1" (the bust at 1: offsets and normals; women),
           "rest" (the 17 bone frames the mesh is posed to, 12 floats each: basis x, y, z, origin)

One connected surface, the figure's own: the torso, the shoulders, the arms to just past the wrists (the cockpit's
articulated fingers and palm go on there), the legs to the boots. Nothing remodelled: the figure's vertices,
UVs and skin weights, the head (none: the figure's heads are separate) and hands cut off, the faces the eye can
never see (the back, under the seat) dropped. Posed in one linear-blend skin from the figure's rest to the
cockpit's rest: each of the cockpit's bones (CockpitBody.B_*) maps its figure bones' frame to its frame at
rest, with the figure scaled ~1.36x (the cockpit's body runs ~1.3x the 3D figure) and each limb stretched or
shortened along its axis to the cockpit's bone lengths. The game then skins from that rest by the same frames.
"""
import bpy, bmesh, sys, os, json, math
import numpy as np
from mathutils import Vector, Matrix

a = sys.argv[sys.argv.index("--") + 1:]
SEX = a[0]
MALE = SEX == "male"
ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
# the variant (CKVAR=ref, the Developer 2026-10-31: "try a variant that matches" GPT's proportion sheet,
# docs/gpt/images/cockpit-pilot-proportion-ref-20261031134514.png): a waist, tapered limbs, a fuller bust
VAR = os.environ.get("CKVAR", "")
OUT = a[1] if len(a) > 1 else os.path.join(ROOT, "assets", "pilots", "cockpit_body_%s%s.json" % (SEX, "_" + VAR if VAR else ""))
SRC = os.path.join(ROOT, "assets", "pilots", "rigged", "gel_%s.glb" % SEX)
REST = json.load(open(os.path.join(ROOT, "tools", "blender", "data", "cockpit_body_rest.json")))

# --- the fit (tuned by eye on the cockpit captures) ---
S = 1.36  # the figure -> the cockpit body
LEAN = 0.94 if not MALE else 1.0  # (the female a touch slimmer in the limbs)
ARM_G = 0.9 if MALE else 1.3 * LEAN  # the arms' girth (the male figure's arm is ~1.5x the female's: 1.3 still read beefy 2026-10-31, 0.9 ~6.5 cm radius) (they are stretched ~1.55x along: the cockpit's arms are long; 1.45 on 2026-10-31 read bodybuilder: athletic and lean)
LEG_G = 1.32 * LEAN  # (the thighs; the shins and boots SHIN_G; 1.5 / 1.32 read too hench, 1.05 spindly)
SHIN_G = 1.2 * LEAN
REF = VAR == "ref"
NEW_TORSO = os.environ.get("CKTORSO", "built") == "built"  # (CKTORSO=figure: the figure's own torso, the bust spheres)
# the built torso's rings (t: 0 the hip joints, 1 the shoulder joints; m: half width, half depth front, back; squareness)
TORSO_M = ((-0.12, 0.18, 0.10, 0.11, 2.4), (0.0, 0.168, 0.105, 0.11, 2.4), (0.15, 0.155, 0.10, 0.10, 2.3),
           (0.32, 0.145, 0.097, 0.095, 2.2), (0.5, 0.158, 0.103, 0.10, 2.2), (0.7, 0.178, 0.112, 0.105, 2.3),
           (0.86, 0.198, 0.108, 0.10, 2.5), (0.96, 0.222, 0.092, 0.095, 2.8), (1.03, 0.226, 0.07, 0.08, 2.8),
           (1.09, 0.15, 0.058, 0.068, 2.4), (1.14, 0.068, 0.052, 0.055, 2.0))
TORSO_F = ((-0.12, 0.188, 0.10, 0.115, 2.4), (0.0, 0.175, 0.105, 0.115, 2.4), (0.15, 0.152, 0.097, 0.10, 2.3),
           (0.32, 0.132, 0.09, 0.09, 2.2), (0.5, 0.143, 0.096, 0.095, 2.2), (0.7, 0.158, 0.1, 0.1, 2.3),
           (0.86, 0.18, 0.098, 0.097, 2.5), (0.96, 0.21, 0.088, 0.092, 2.8), (1.03, 0.222, 0.068, 0.078, 2.8),
           (1.09, 0.142, 0.055, 0.064, 2.4), (1.14, 0.062, 0.048, 0.05, 2.0))
JOINT_K = 1.05  # the shoulder balls' radius (of the sleeve's just below the pivot)
LEG_CULL = 0.35  # (the thighs and shins: as the torso's)
TORSO_CULL = 0.35  # (the built torso: a face dropped only if it clearly faces away from the eye)
BUST_X = 0.095  # m: each side's centre out from the midline ...
BUST_T = 0.76  # ... and up the spine (t; 0.66 read 'from mid ab', too small, 2026-10-31)
BUST_SX = 0.088  # m: its half width ...
BUST_SY_UP = 0.09  # ... its slope up to the collarbone ...
BUST_SY_DN = 0.065  # ... and its rounder underside
BUST_AMP = (0.22 if REF else 0.2) / 1.33  # m: its depth at the design size (the game's BUST_K 1.33 x the look's weight)
WAIST_K = (0.84 if MALE else 0.8) if REF else 1.0  # the torso's width at the waist (of the chest's) ...
WAIST_T = 0.42  # ... where between the hips and the shoulders
TAPER = {5: 0.22, 7: 0.3, 11: 0.36, 13: 0.0} if REF else {}  # a limb's girth, its root over its end (+k/2 .. -k/2)
CHEST_W = 0.97  # the torso's width ...
CHEST_D = 0.78  # ... and depth (front to back: the camera sits right above the chest)
BOOT_W = 1.2  # the boot's width (x S) ...
BOOT_L = 1.0  # ... and length: a flat boot (the figure's grafted boots: no heel)
BOOT_LONG = 0.29  # m: the boot, heel to toe, on the 0.33 m pedal plate ...
BOOT_WIDE = 0.115  # ... and its width (inside the heel cup's walls)
HEEL_Z = 0.075  # m: the boot's heel against the pedal's heel cup (pedal frame: +z back from the ankle)
FOOT_Y = 0.9  # the boot's height over the sole (the pedal's plate under it)
TORSO_OFF = (0.0, 0.0, 0.05)  # the torso's own pivot vs the hips' (m, cockpit)
WRIST_CUT = 0.014  # m (figure) past the wrist: the sleeve ends inside the cockpit palm
DECIMATE = float(os.environ.get("DECIMATE", "0.8"))  # (collapse: of the GLB body's 4.3k tris)
TOP_K = 0.35  # the high collar over the shoulder line: this much of its height kept
NECK_DROP = 0.01  # m (figure) under the shoulder line: the neck's cut
NECK_R = 0.105  # m (figure): the cut's half width (the collar and the yoke's top; the plates kept)
PLATE_R = np.array([0.062, 0.05, 0.06]) * 0.8  # m (figure): the plates' cap, across, up and front to back (x0.8 2026-10-31: the plain suit, no pauldron, the cap down onto the shoulder)
PLATE_PAINT = np.array([0.037, 0.04])  # m (figure): the painted plate's half sizes, across and front to back
PLATE_OUT = 0.0  # m: the cap's centre out from the shoulder joint ...
PLATE_UP = 0.004  # ... and up
WEIGHT_SMOOTH = 4  # passes over the limbs' skin weights
CUFF_LIFT = 0.005  # m: the boot cuff's collar, proud of the shin
MIN_SHELL = 40  # faces: a loose shell smaller than this is Meshy debris
ANKLE_SMOOTH = 20  # ... and harder round the ankles (12 cm of the cockpit's ankle joint)
LIMB_SMOOTH = 14  # Taubin passes over the posed sleeves, thighs and boots (8 till 2026-10-31, the thighs not smoothed)
CENTRE_SMOOTH = 10  # ... and again down the chest's centre front
TORSO_SMOOTH = 12  # ... and over the torso (the chest's facets; clear of the neck's cut)
PLATE_SMOOTH = 10  # Taubin passes over the plates (their spikes relaxed into a smooth cap)
BOOT_SMOOTH = 6  # ... and the boots
CAP_DOME = 0.03  # m (figure): the neck cap's dome over its rim (a soft fabric top, no flat lid)
PLATE_K = 0.55  # the shoulder plates' size (scaled whole toward the shoulder joint)
CULL = float(os.environ.get("CULL", "0.08"))  # a face is dropped if it faces this far away from the eye (cos), on the torso and legs

DRV = {"Hips": 0, "Spine02": 1, "Spine01": 2, "Spine": 2, "neck": 2, "Head": 2, "head_end": 2, "headfront": 2,
       "LeftShoulder": 3, "RightShoulder": 4, "LeftArm": 5, "RightArm": 6, "LeftForeArm": 7, "RightForeArm": 8,
       "LeftHand": 9, "RightHand": 10, "LeftUpLeg": 11, "RightUpLeg": 12, "LeftLeg": 13, "RightLeg": 14,
       "LeftFoot": 15, "LeftToeBase": 15, "RightFoot": 16, "RightToeBase": 16}
NB = 17


def g(v):  # Blender (Z up, facing -Y) -> the game's figure space (Y up, facing -Z, the pilot's left at -x)
    return np.array([-v[0], v[2], v[1]], dtype=np.float64)


def xf(r):  # 12 floats (basis x, y, z, origin) -> 4x4
    M = np.eye(4)
    M[:3, 0], M[:3, 1], M[:3, 2], M[:3, 3] = r[0:3], r[3:6], r[6:9], r[9:12]
    return M


def frame(o, z, hint):  # CockpitBody.frame
    z = z / np.linalg.norm(z)
    y = hint - z * hint.dot(z)
    y /= np.linalg.norm(y)
    M = np.eye(4)
    M[:3, 0], M[:3, 1], M[:3, 2], M[:3, 3] = np.cross(y, z), y, z, o
    return M


def T(o):
    M = np.eye(4)
    M[:3, 3] = o
    return M


def L3(m3):
    M = np.eye(4)
    M[:3, :3] = m3
    return M


bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=SRC)
ob = bpy.data.objects[SEX]
arm = ob.parent
J = {b.name: g(arm.matrix_world @ b.head_local) for b in arm.data.bones}
FR = [xf(r) for r in REST["frames"]]
JT = REST["joints"]  # per side: shoulder, elbow, wrist, hip, knee, ankle (cockpit)
EYE = np.array(REST["eye"])
FWD = np.array([0.0, 0.0, -1.0])

# --- each cockpit bone's map, figure -> cockpit rest: M = F_rest * G * R^-1 ---
M = [None] * NB
hipc = (J["LeftUpLeg"] + J["RightUpLeg"]) * 0.5
M[0] = FR[0] @ L3(np.diag([S, S, S])) @ T(-hipc)
lean = -0.6 * math.atan2(0.082, 0.548)  # (the cockpit's shoulders 8 cm ahead of its hips: the seat back's lean)
c, s_ = math.cos(lean), math.sin(lean)
RX = np.array([[1, 0, 0], [0, c, -s_], [0, s_, c]])
GT = RX @ np.diag([S * CHEST_W, S, S * CHEST_D])
M[2] = FR[2] @ T(TORSO_OFF) @ L3(GT) @ T(-hipc)
M[1] = (M[0] + M[2]) * 0.5
for i, side in enumerate(["Left", "Right"]):
    sh, el, wr, hp, kn, an = [np.array(p) for p in JT[i]]
    M[3 + i] = FR[3 + i] @ L3(GT) @ T(-J[side + "Arm"])
    for b, (j0, j1, t0, t1, gg) in ((5, ("Arm", "ForeArm", sh, el, ARM_G)), (7, ("ForeArm", "Hand", el, wr, ARM_G)),
                                    (11, ("UpLeg", "Leg", hp, kn, LEG_G)), (13, ("Leg", "Foot", kn, an, SHIN_G))):
        a0, a1 = J[side + j0], J[side + j1]
        R = frame(a0, a1 - a0, FWD)
        G = np.diag([S * gg, S * gg, np.linalg.norm(t1 - t0) / np.linalg.norm(a1 - a0)])
        M[b + i] = FR[b + i] @ L3(G) @ np.linalg.inv(R)
    fd = J[side + "Hand"] - J[side + "ForeArm"]
    Rh = frame(J[side + "Hand"], -fd, FWD)  # (the hand node's frame: the fingers -z, the thumb +y)
    M[9 + i] = FR[9 + i] @ T(REST["wofs"][i]) @ L3(np.diag([S * ARM_G, S * ARM_G, S])) @ np.linalg.inv(Rh)
    # the boot (the pedal's bone): the figure's own foot, straight; it is squared and sized on the pedal as
    # geometry (below), so the ankle's blend band is between two matching maps
    M[15 + i] = FR[15 + i] @ L3(np.diag([S * SHIN_G, S * FOOT_Y, S])) @ T(-J[side + "Foot"])

# --- the mesh: the bust (women: the 3D figure's blend shape at 1, matched onto the GLB's vertices) ---
me = ob.data
mw = ob.matrix_world


def verts():
    return np.array([g(mw @ v.co) for v in me.vertices])


VP0 = verts()
BD0 = np.zeros((len(VP0), 3))
if not MALE and REST.get("bust_female"):
    B = np.array(REST["bust_female"])
    bp = np.array([g(p) for p in np.stack([B[:, 0], -B[:, 2], B[:, 1]], 1)])  # (the GLB mesh's own space, Y up -> Blender -> game)
    bdl = np.array([g(p) for p in np.stack([B[:, 3], -B[:, 5], B[:, 4]], 1)])
    hit = 0
    for k in range(len(VP0)):
        dd = np.linalg.norm(bp - VP0[k], axis=1)
        j = int(dd.argmin())
        if dd[j] < 1e-4:
            BD0[k] = bdl[j]
            hit += 1
    print("CKB bust: %d verts matched" % hit)

# --- PS2-era: the GLB's seams welded (its UVs kept per corner) and the body thinned (collapse, weights and UVs
# carried) to the cockpit's budget ---
bm = bmesh.new()
bm.from_mesh(me)
bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
bm.to_mesh(me)
bm.free()
if DECIMATE < 1.0:
    # the limbs (arms, legs, boots) kept at full resolution: the thinning goes to the torso, half of it never
    # seen (the back's culled below); thinned limbs crumpled when the cockpit stretched and bent them
    LIMB = {"LeftArm", "LeftForeArm", "LeftHand", "RightArm", "RightForeArm", "RightHand", "LeftUpLeg", "LeftLeg",
            "LeftFoot", "LeftToeBase", "RightUpLeg", "RightLeg", "RightFoot", "RightToeBase"}
    gi = {gr.index: gr.name for gr in ob.vertex_groups}
    dg = ob.vertex_groups.new(name="thin")
    for v in me.vertices:
        lw = sum(gr.weight for gr in v.groups if gi.get(gr.group) in LIMB)
        dg.add([v.index], float(max(0.0, 1.0 - 2.0 * lw)), "REPLACE")
    mod = ob.modifiers.new("dec", "DECIMATE")
    mod.ratio = DECIMATE
    mod.use_collapse_triangulate = True
    mod.vertex_group = "thin"
    mod.vertex_group_factor = 1.0
    for o in bpy.context.scene.objects:
        o.select_set(o == ob)
    bpy.context.view_layer.objects.active = ob
    for m_ in list(ob.modifiers):
        if m_.type == "ARMATURE":
            ob.modifiers.remove(m_)
    bpy.ops.object.modifier_apply(modifier="dec")
NV = len(me.vertices)
VP = verts()
BD = np.array([BD0[int(np.linalg.norm(VP0 - p, axis=1).argmin())] for p in VP])
# the bust's place (the Developer 2026-10-31: "redo the bust completely"): the figure's blend shape only says where; the
# chest itself left flat (its offsets dented and folded the thinned mesh) and the bust built as its own shapes below
BUST_C = None  # (figure: the right side's centre on the chest; mirrored for the left)
BUST_RAD = 0.09 if REF else 0.078  # m (cockpit): each shape's radius (0.06 too small to read female; sunk deeper so it stays round, not a cone)
BUST_SINK = -0.4  # its centre this far (of the radius) ahead of the chest's surface: ~0.9 radii stand out, its base in the chest
BUST_FWD = 0.8  # its forward depth vs its radius (a broad base, less of a ball)
BUST_SQ = 0.94  # its height vs width (a touch of weight, still round)
BUST_TOP = 0.55  # its upper pole sunk back into the chest (of the radius): a slope from the collarbone, not a ball's top
BUST_LOW = 0.15  # its lower root buried this much more
BUST_INNER = 0.3  # its inner side this much broader (toward the midline)
BUST_MID = 0.004  # m: the closest either side comes to the midline
if not MALE and np.abs(BD).sum() > 0.0:
    mag = np.linalg.norm(BD, axis=1)
    cs = []
    for sd in (-1.0, 1.0):
        on = (np.sign(VP[:, 0]) == sd) & (mag > 0.25 * mag.max())
        c_ = (VP[on] * mag[on, None]).sum(0) / mag[on].sum()
        cs.append(c_ * np.array([sd, 1.0, 1.0]))
    BUST_C = np.mean(cs, 0)  # (the two sides mirrored: the figure's were uneven)
    print("CKB bust centre %s (figure)" % np.round(BUST_C, 3))
BD = np.zeros_like(BD)
gidx = {gr.index: gr.name for gr in ob.vertex_groups}
W = np.zeros((NV, NB))
for v in me.vertices:
    for gr in v.groups:
        nm = gidx[gr.group]
        if nm in DRV:
            W[v.index, DRV[nm]] += gr.weight
W /= np.maximum(W.sum(1, keepdims=True), 1e-9)
W = W[:, :NB]
# the limbs' weights smoothed over the surface (Meshy's auto-rig weights are blotchy at the elbows, wrists and
# knees: under the cockpit's big bends they crumpled the sleeves): a few passes of each vertex toward its
# neighbours' average, on the limbs only
adj = [[] for _ in range(NV)]
for e in me.edges:
    a_, b_ = e.vertices
    adj[a_].append(b_)
    adj[b_].append(a_)
limbv = W[:, 5:].sum(1) > 0.05
li_ = np.nonzero(limbv)[0]
for _ in range(WEIGHT_SMOOTH):
    W[li_] = 0.5 * W[li_] + 0.5 * np.array([W[adj[v]].mean(0) if adj[v] else W[v] for v in li_])
W /= np.maximum(W.sum(1, keepdims=True), 1e-9)
# The boots: the rig's weights leave the grafted boots mostly on the shins (they would stretch with the shin
# into thin stubs). Below the ankle every vertex is the foot's (the pedal's), blended over a band at the ankle
# (one connected surface, no gap).
for i, side in enumerate(["Left", "Right"]):
    ja = J[side + "Foot"]
    near_ = np.abs(VP[:, 0] - ja[0]) < 0.16
    t_ = np.clip((ja[1] + 0.01 - VP[:, 1]) / 0.07, 0.0, 1.0) * near_
    t_ = t_ * t_ * (3.0 - 2.0 * t_)
    oh = np.zeros(NB)
    oh[15 + i] = 1.0
    W = W * (1.0 - t_[:, None]) + t_[:, None] * oh[None, :]
cut = np.zeros(NV, bool)
for side in ["Left", "Right"]:
    fd = J[side + "Hand"] - J[side + "ForeArm"]
    fd /= np.linalg.norm(fd)
    t = (VP - J[side + "Hand"]) @ fd
    near = np.linalg.norm(VP - J[side + "Hand"], axis=1) < 0.25
    cut |= near & (t > WRIST_CUT)
print("CKB %d verts after the weld and thinning; cut %d (the hands)" % (NV, cut.sum()))
# --- the top. The shoulder plates (the hardsuit mask's G: the plates' own region) scaled down whole toward the
# shoulder joints, smoothly into the suit round them (no squash: their shape kept, smaller and lower, at the
# frame's edges); the high collar (only it, round the neck) pressed down (the eye sits where the head was);
# and the neck's opening capped (the head seals onto it on the 3D figure) ---
z0 = J["LeftArm"][1]
MK = bpy.data.images.load(os.path.join(ROOT, "assets", "pilots", "rigged", "hardsuit_%s_mask.png" % SEX))
mw_, mh_ = MK.size
MP = np.array(MK.pixels[:], dtype=np.float32).reshape(mh_, mw_, 4)
uvl = me.uv_layers.active.data
plate = np.zeros(NV)
for lp in me.loops:
    u, v = uvl[lp.index].uv
    gx = MP[min(int(v * mh_), mh_ - 1), min(int(u * mw_), mw_ - 1), 1]
    plate[lp.vertex_index] = max(plate[lp.vertex_index], 1.0 if gx > 0.03 else 0.0)
nbr = [[] for _ in range(NV)]
for e in me.edges:
    a_, b_ = e.vertices
    nbr[a_].append(b_)
    nbr[b_].append(a_)


def taubin(sel, iters, lam=0.5, mu=-0.53):
    """Smooths the vertices `sel` (their neighbours held): the Meshy pauldrons' and boots' spikes and folds
    relaxed into a smooth surface, without the plain Laplacian's shrink."""
    global VP
    idx = np.nonzero(sel)[0]
    for _ in range(iters):
        for f_ in (lam, mu):
            avg = np.array([VP[nbr[v]].mean(0) if nbr[v] else VP[v] for v in idx])
            VP[idx] += f_ * (avg - VP[idx])


core = plate > 0.99
rim = core & np.array([any(plate[n] < 0.99 for n in nb) for nb in nbr])
taubin(core & ~rim, PLATE_SMOOTH)  # (the plates' rims held: they stay seated on the suit)
for _ in range(2):  # (the plate's rim eased into the suit round it: two rings)
    plate = np.maximum(plate, np.array([0.5 * max([plate[n] for n in nb] + [0.0]) for nb in nbr]))
boots = (W[:, 15] + W[:, 16]) > 0.9
taubin(boots, BOOT_SMOOTH)
for side in ["Left", "Right"]:
    # each plate laid onto a smooth cap hugging the shoulder: an ellipsoid round the shoulder joint (a little
    # proud of the deltoid), every plate vertex moved onto it along its direction from the joint (its rim eased
    # in by the dilated weights): the Meshy pauldron's wing and spikes become one small rounded plate
    sd = np.sign(J[side + "Arm"][0])
    c_ = J[side + "Arm"] + np.array([sd * PLATE_OUT, PLATE_UP, 0.0])
    m_ = plate * (np.sign(VP[:, 0]) == sd)
    d_ = VP - c_
    e_ = d_ / PLATE_R
    t_ = VP + d_ * (1.0 / np.maximum(np.linalg.norm(e_, axis=1), 1e-6) - 1.0)[:, None]
    VP += m_[:, None] * (t_ - VP)
# the plates as painted: a clean ellipse on top of each cap (the texture's own plate region has ragged edges),
# per vertex: PW the plate (the shader cuts it at 0.5: a smooth curved edge), PU across it from the neck
# outward and PV front to back (the rank bars, as the texture's mask G / B)
PW = np.zeros(len(VP))
PU = np.zeros(len(VP))
PV = np.zeros(len(VP))
for side in ["Left", "Right"]:
    sd = np.sign(J[side + "Arm"][0])
    c_ = J[side + "Arm"] + np.array([sd * PLATE_OUT, PLATE_UP, 0.0])
    q = VP - c_
    rho = np.sqrt((q[:, 0] / PLATE_PAINT[0]) ** 2 + (q[:, 2] / PLATE_PAINT[1]) ** 2)
    on = (np.sign(VP[:, 0]) == sd) & (q[:, 1] > -0.012)
    w_ = np.clip((1.15 - rho) / 0.3, 0.0, 1.0) * on
    PW = np.maximum(PW, w_)
    PU = np.where(on, np.clip(0.5 + q[:, 0] * sd / (2.0 * PLATE_PAINT[0]), 0.0, 1.0), PU)
    PV = np.where(on, np.clip(0.5 + q[:, 2] / (2.0 * PLATE_PAINT[1]), 0.0, 1.0), PV)
OLDPLATE = plate > 0.0
print("CKB shoulder plates: %d verts onto %s caps, %d painted" % ((plate > 0.99).sum(), PLATE_R, (PW > 0.5).sum()))
# The neck: everything the eye (where the head was) sees from inside or right over it, the high collar ring, the
# neck opening's inside and the yoke's top round it, cut away flat at the shoulder line (no plate), the rim
# snapped onto the cut's plane (a clean edge), then capped flat (below).
ycut = z0 - NECK_DROP
neckz = (VP[:, 1] > ycut) & (np.abs(VP[:, 0]) < NECK_R) & (plate < 0.5)
me.calc_loop_triangles()
uvl = me.uv_layers.active.data
tris = []
ncut = 0
for t in me.loop_triangles:
    vi = list(t.vertices)
    if cut[vi].any():
        continue
    if neckz[vi].any():
        ncut += 1
        continue
    tris.append((vi, [tuple(uvl[li].uv) for li in t.loops]))
print("CKB neck: %d faces cut over the shoulder line (y %.3f, |x| < %.2f)" % (ncut, ycut, NECK_R))
edges = {}
canon = {}  # (the GLB's vertices are split at the UV seams: the edges by position)
cid = [canon.setdefault(tuple(np.round(p, 5)), k) for k, p in enumerate(VP)]
for vi, uvs in tris:
    for j in range(3):
        a_, b_ = vi[j], vi[(j + 1) % 3]
        ca, cb = cid[a_], cid[b_]
        edges.setdefault((min(ca, cb), max(ca, cb)), []).append((a_, b_, uvs[j], uvs[(j + 1) % 3]))
neck = [e[0] for k, e in edges.items() if len(e) == 1 and all(VP[v, 1] > ycut - 0.08 and abs(VP[v, 0]) < NECK_R + 0.06 for v in k)]
if neck and not os.environ.get("NOCAP"):
    ring = np.unique([v for e in neck for v in e[:2]])
    for v in ring:  # (every copy of a rim vertex: the seams' too)
        VP[np.array(cid) == cid[v], 1] = ycut
    ci = len(VP)
    cen = VP[ring].mean(0)
    # a soft domed fabric top: the centre lifted CAP_DOME, a middle ring (one vertex a rim vertex, 55% in)
    # lifted 70% of it, so the cap curves up from the yoke's slope and has no flat lid or hard edge
    mid_of = {}
    newp = [cen + np.array([0.0, CAP_DOME, 0.0])]
    for v in ring:
        mid_of[int(v)] = ci + len(newp)
        p = VP[v] + (cen - VP[v]) * 0.55
        newp.append(p + np.array([0.0, CAP_DOME * 0.7, 0.0]))
    VP = np.vstack([VP, np.array(newp)])
    wc = np.zeros((len(newp), NB))
    wc[:, 2] = 1.0
    W = np.vstack([W, wc])
    BD = np.vstack([BD, np.zeros((len(newp), 3))])
    cut = np.append(cut, np.zeros(len(newp), bool))
    PW, PU, PV = [np.append(x_, np.zeros(len(newp))) for x_ in (PW, PU, PV)]
    OLDPLATE = np.append(OLDPLATE, np.zeros(len(newp), bool))
    # the cap's UVs: one plain texel (no piping, no plate: the shader paints the upper torso navy), every corner
    plain = None
    for yy in range(mh_ // 2, mh_ - 8, 4):
        for xx in range(8, mw_ - 8, 4):
            blk = MP[yy - 3:yy + 4, xx - 3:xx + 4]
            if blk[..., 0].max() < 0.01 and blk[..., 1].max() < 0.01 and blk[..., 3].min() > 0.5:
                plain = ((xx + 0.5) / mw_, (yy + 0.5) / mh_)
                break
        if plain:
            break
    pp = [plain, plain, plain]
    for a_, b_, ua, ub in neck:  # (the neighbour face runs a -> b: the cap b -> a)
        ma, mb = mid_of[int(a_)], mid_of[int(b_)]
        tris.append(([b_, a_, ma], pp))
        tris.append(([b_, ma, mb], pp))
        tris.append(([mb, ma, ci], pp))
NV = len(VP)

for i, side in enumerate(["Left", "Right"]):
    # each boot squared and sized on its pedal as geometry, eased in by the boot's own weight (0 at the ankle,
    # 1 in the boot), so the ankle stays one smooth surface: turned by its plan's principal axis to point
    # straight ahead (the rig's toe joint is off: the left foot stood 27-37 degrees out), centred across the
    # pedal, one even scale in plan to the pedal's boot length, and the sole set down on the plate
    ja = J[side + "Foot"]
    tw = W[:, 15 + i]
    bt = tw > 0.8
    q = VP[bt] - ja
    pl = q[:, [0, 2]] - q[:, [0, 2]].mean(0)
    ev, evec = np.linalg.eigh(pl.T @ pl)
    ax = evec[:, 1]
    th = math.atan2(ax[0], ax[1])
    th = (th + math.pi * 0.5) % math.pi - math.pi * 0.5
    sel = tw > 0.0
    d_ = VP[sel] - ja
    a_ = -th * tw[sel]
    ca, sa = np.cos(a_), np.sin(a_)
    x2 = ca * d_[:, 0] + sa * d_[:, 2]
    z2 = -sa * d_[:, 0] + ca * d_[:, 2]
    VP[sel, 0] = ja[0] + x2
    VP[sel, 2] = ja[2] + z2
    q = VP[bt] - ja
    cx = (np.percentile(q[:, 0], 3) + np.percentile(q[:, 0], 97)) * 0.5
    ln = np.percentile(q[:, 2], 97) - np.percentile(q[:, 2], 3)
    kk = BOOT_LONG / (S * ln)
    d_ = VP[sel] - ja
    w_ = tw[sel]
    VP[sel, 0] = ja[0] + (d_[:, 0] - cx * w_) * (1.0 + (kk - 1.0) * w_)
    VP[sel, 2] = ja[2] + d_[:, 2] * (1.0 + (kk - 1.0) * w_)
    Ph = np.concatenate([VP[bt], np.ones((bt.sum(), 1))], 1)
    loc = (Ph @ (np.linalg.inv(FR[15 + i]) @ M[15 + i]).T)[:, :3]
    dy = -0.112 - loc[:, 1].min()
    VP[sel, 1] += w_ * dy / (S * FOOT_Y)
    print("CKB boot %d: turned %.1f deg, centred %.3f, scaled %.2f in plan, sole %+.3f m" % (i, math.degrees(th), cx, kk, dy))
for i in range(2):  # (a check: the ankle band's two maps, the shin's and the boot's, should agree)
    bandm = (W[:, 15 + i] > 0.25) & (W[:, 15 + i] < 0.75)
    Ph = np.concatenate([VP[bandm], np.ones((bandm.sum(), 1))], 1)
    print("CKB ankle %d band: %d verts, shin vs boot maps %.4f m apart" % (i, bandm.sum(), np.linalg.norm((Ph @ M[13 + i].T - Ph @ M[15 + i].T)[:, :3], axis=1).mean()))


def deform(P):
    Ph = np.concatenate([P, np.ones((len(P), 1))], 1)
    out = np.zeros((len(P), 3))
    for b in range(NB):
        out += W[:, b:b + 1] * (Ph @ M[b].T)[:, :3]
    return out


# the limbs' muscle (the Developer 2026-10-31: "muscular and athletic, not spindly mangled noodles"): the cockpit stretches
# the figure's limbs ~1.5x along and only so much round, so a straight tube; each limb's girth swelled along its bone by
# a profile (1 at both joints: the shoulder cap, the elbow, the wrist's cut, the knee and the gaiter stay fitted): the
# biceps mid upper arm, the forearm's mass high by the elbow, the quads high on the thigh, the calf high on the shin
def _swell(t, k, peak):
    t = np.clip(t, 0.0, 1.0)
    return 1.0 + k * np.sin(np.pi * t ** (math.log(0.5) / math.log(peak)))


MUSCLE = ((5, "Arm", "ForeArm", 0.12, 0.5), (7, "ForeArm", "Hand", 0.15, 0.3), (11, "UpLeg", "Leg", 0.1, 0.35),
          (13, "Leg", "Foot", 0.16, 0.3))  # (bone, from, to joint, swell, where along its peak)
fs = np.ones(len(VP))
for i, side in enumerate(["Left", "Right"]):
    for b, j0, j1, k, pk in MUSCLE:
        a0, a1 = J[side + j0], J[side + j1]
        d_ = a1 - a0
        t_ = (VP - a0) @ d_ / (d_ @ d_)
        fs += W[:len(VP), b + i] * (_swell(t_, k, pk) - 1.0)
ax = np.zeros_like(VP)
for i, side in enumerate(["Left", "Right"]):
    for b, j0, j1, k, pk in MUSCLE:
        a0, a1 = J[side + j0], J[side + j1]
        d_ = a1 - a0
        t_ = np.clip((VP - a0) @ d_ / (d_ @ d_), 0.0, 1.0)
        ax += W[:len(VP), b + i:b + i + 1] * (a0 + t_[:, None] * d_ - VP)
if TAPER:  # (the variant: each limb full at its root and narrowing to the joint: the knees and elbows read)
    for i, side in enumerate(["Left", "Right"]):
        for b, j0, j1, _, _ in MUSCLE:
            if TAPER.get(b, 0.0) == 0.0:
                continue
            a0, a1 = J[side + j0], J[side + j1]
            d_ = a1 - a0
            t_ = np.clip((VP - a0) @ d_ / (d_ @ d_), 0.0, 1.0)
            fs += W[:len(VP), b + i] * TAPER[b] * (0.5 - t_)
VP = VP - ax * (fs - 1.0)[:, None]  # (each vertex out from its limb's axis by the swell)
if WAIST_K < 1.0:  # (the variant: the torso drawn in at the waist, the chest and the hips kept)
    y0, y1 = hipc[1], 0.5 * (J["LeftArm"][1] + J["RightArm"][1])
    tw = (VP[:, 1] - y0) / (y1 - y0)
    wk = 1.0 - (1.0 - WAIST_K) * np.exp(-((tw - WAIST_T) / 0.2) ** 2)
    tor_w = np.clip(W[:len(VP), 0:3].sum(1), 0.0, 1.0)
    k_ = 1.0 - tor_w * (1.0 - wk)
    VP[:, 0] = VP[:, 0] * k_
    VP[:, 2] = hipc[2] + (VP[:, 2] - hipc[2]) * (1.0 - 0.4 * (1.0 - k_))
    print("CKB waist: x%.2f at its narrowest" % k_.min())
print("CKB muscle: girth x%.2f at most" % fs.max())
V0 = deform(VP)
V1 = deform(VP + BD)
# the posed limbs relaxed (the rest the game skins from): the linear blend's pinches at the elbows, wrists and
# ankles and the stretch's ripples smoothed out of the sleeves and boots (Taubin: no shrink), the bust's
# offsets carried along
adj += [[] for _ in range(NV - len(adj))]
dom0 = W.argmax(1)
sm = np.isin(dom0, [5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16]) & ~cut
si = np.nonzero(sm)[0]
V0b = V0.copy()
for _ in range(LIMB_SMOOTH):
    for f_ in (0.5, -0.53):
        avg = np.array([V0[adj[v]].mean(0) if adj[v] else V0[v] for v in si])
        V0[si] += f_ * (avg - V0[si])
# the ankles: the shin's end into the boot's cuff relaxed harder (the boot's heel tab and the join's folds
# poked out as spikes), the boots' upper halves with them
for i in range(2):
    fa = (np.linalg.norm(V0 - np.array(JT[i][5]), axis=1) < 0.12) & ~cut
    ai = np.nonzero(fa)[0]
    for _ in range(ANKLE_SMOOTH):
        for f_ in (0.5, -0.53):
            avg = np.array([V0[adj[v]].mean(0) if adj[v] else V0[v] for v in ai])
            V0[ai] += f_ * (avg - V0[ai])
# the torso's facets (the decimation thins it): relaxed, its edge by the neck's cut held (the cap's rim stays flat)
tv = np.zeros(len(V0), bool)
tv[:NV] = np.isin(dom0[:NV], [0, 1, 2, 3, 4]) & ~cut[:NV] & (VP[:NV, 1] < ycut - 0.04)
ti = np.nonzero(tv)[0]
for _ in range(TORSO_SMOOTH):
    for f_ in (0.5, -0.53):
        avg = np.array([V0[adj[v]].mean(0) if adj[v] else V0[v] for v in ti])
        V0[ti] += f_ * (avg - V0[ti])
# the torso made symmetric (the Developer 2026-10-31: "the left side looks mangled"): the figure's left chest and armpit
# came through the pose crumpled (the right smooth); each left torso vertex laid onto the right half's surface mirrored
# (the nearest point on it), eased in from the midline so the middle stays one seam-free surface
from mathutils.bvhtree import BVHTree
rt = [vi for vi, _ in tris if all(int(dom0[v]) in (0, 1, 2, 3, 4) for v in vi) and V0[vi, 0].mean() > 0.0]
mir = V0 * np.array([-1.0, 1.0, 1.0])
bvh = BVHTree.FromPolygons([Vector(p) for p in mir], [list(vi) for vi in rt])
lv = np.nonzero((np.isin(dom0[:len(V0)], [0, 1, 2, 3, 4])) & (V0[:, 0] < 0.0) & ~cut[:len(V0)])[0]
nmv = 0
for v in lv:
    hit = bvh.find_nearest(Vector(V0[v]))
    if hit[0] is None:
        continue
    k = float(np.clip((-V0[v, 0] - 0.02) / 0.04, 0.0, 1.0))
    V0[v] += k * (np.array(hit[0]) - V0[v])
    nmv += 1
print("CKB torso symmetric: %d left verts onto the right half's mirror" % nmv)
# the chest's centre front (GPT's pass 4 review: "sharp triangular folds converge below the bust"): the decimated
# front's thin triangles meet in a V down the middle; relaxed further there, a broader sternum and upper belly
fz = np.median(V0[ti, 2])
fc = ti[(np.abs(V0[ti, 0]) < 0.12) & (V0[ti, 2] < fz)]
for _ in range(CENTRE_SMOOTH):
    for f_ in (0.5, -0.53):
        avg = np.array([V0[adj[v]].mean(0) if adj[v] else V0[v] for v in fc])
        V0[fc] += f_ * (avg - V0[fc])
V0[fc] = np.where(np.abs(V0[fc, :1]) < 0.003, V0[fc] * np.array([0.0, 1.0, 1.0]), V0[fc])  # (the midline held)
print("CKB chest centre relaxed: %d verts" % len(fc))
V1 += V0 - V0b
# the legs made symmetric (the Developer 2026-10-23: "the right foot isn't placed symmetrically and is a bit lower down
# than the left"): the source figure's right leg came through the pose a few cm lower and further back than the left
# (the male's boot 3 cm down and 5 cm back, its shin 6 cm down). Each right leg part (thigh, shin, boot) moved onto the
# mirror of its left twin's centre, blended by its skinning weight (the knee and the ankle stay smooth); the soles are
# flattened onto the pedals after.
dom1 = W.argmax(1)
for lb in (11, 13, 15):
    rb = lb + 1
    ml = (dom1 == lb) & (W[:, lb] > 0.6)
    mr = (dom1 == rb) & (W[:, rb] > 0.6)
    if ml.sum() == 0 or mr.sum() == 0:
        continue
    want = V0[ml].mean(0) * np.array([-1.0, 1.0, 1.0])
    d = want - V0[mr].mean(0)
    d[0] = 0.0  # (side to side as fitted: only the height and the reach)
    V0 += W[:, rb:rb + 1] * d
    V1 += W[:, rb:rb + 1] * d
    print("CKB leg %d moved %s m onto the left's mirror" % (rb, np.round(d, 3)))
# the legs straightened (the Developer 2026-10-31: "female legs look a bit bowlegged"): the figure's knee came through
# ~3 cm outboard of the hip-to-ankle line (the female's; the male's shin 2 cm); each (left) leg bone's vertices moved
# side to side so its middle runs along its joints' line (the right leg is the left's mirror, below)
for b_, j0_, j1_ in ((11, 3, 4), (13, 4, 5)):
    a_, c_ = np.array(JT[0][j0_]), np.array(JT[0][j1_])
    L_ = np.linalg.norm(c_ - a_)
    ax_ = (c_ - a_) / L_
    m_ = (dom1 == b_)
    t_ = (V0[m_] - a_) @ ax_ / L_
    off_ = V0[m_, 0] - (a_[0] + t_ * L_ * ax_[0])
    ts_ = np.linspace(0.05, 0.95, 10)
    of_ = np.array([off_[np.abs(t_ - x_) < 0.1].mean() if (np.abs(t_ - x_) < 0.1).any() else 0.0 for x_ in ts_])
    of_ = np.convolve(np.pad(of_, 1, mode="edge"), [0.25, 0.5, 0.25], "valid")
    ta_ = np.clip((V0 - a_) @ ax_ / L_, 0.0, 1.0)
    sh_x = W[:, b_] * np.interp(ta_, ts_, of_)
    V0[:, 0] -= sh_x
    V1[:, 0] -= sh_x
    print("CKB leg %d straightened: %s mm" % (b_, np.round(of_ * 1000).astype(int).tolist()))
# ... and its shape (the Developer 2026-10-31: "male right leg still has the chunky boot extra, should look like the
# left side"): the figure's right shin and knee came through thicker, a flap at the knee and a flared calf; the right
# leg (thigh, shin, boot) replaced by the left's mirror image, the left's own faces copied over with their vertices
# mirrored, the bones swapped side for side (the hip's mixed faces keep the old right verts: inside the torso)
SWAP = list(range(NB))
for a_ in (3, 5, 7, 9, 11, 13, 15):
    SWAP[a_], SWAP[a_ + 1] = a_ + 1, a_
MX = np.array([-1.0, 1.0, 1.0])
lf = [k for k, (vi, _) in enumerate(tris) if all(int(dom1[v]) in (11, 13, 15) for v in vi)]
rf = set(k for k, (vi, _) in enumerate(tris) if all(int(dom1[v]) in (12, 14, 16) for v in vi))
lv_ = sorted(set(v for k in lf for v in tris[k][0]))
nmap = {v: NV + j for j, v in enumerate(lv_)}
V0 = np.vstack([V0, V0[lv_] * MX])
V1 = np.vstack([V1, V1[lv_] * MX])
VP = np.vstack([VP, VP[lv_] * MX])
BD = np.vstack([BD, BD[lv_] * MX])
W = np.vstack([W, W[lv_][:, SWAP]])
cut = np.append(cut, cut[lv_])
PW, PU, PV = [np.append(x_, x_[lv_]) for x_ in (PW, PU, PV)]
OLDPLATE = np.append(OLDPLATE, OLDPLATE[lv_])
adj += [[nmap[u] for u in adj[v] if u in nmap] for v in lv_]
NV = len(V0)
tris = [t for k, t in enumerate(tris) if k not in rf] + [([nmap[tris[k][0][0]], nmap[tris[k][0][2]], nmap[tris[k][0][1]]], [tris[k][1][0], tris[k][1][2], tris[k][1][1]]) for k in lf]
print("CKB right leg: %d faces dropped, the left's %d faces mirrored (%d verts)" % (len(rf), len(lf), len(lv_)))
for i in range(2):  # (the boots' soles flat on the pedal plates: the smoothing rounds them)
    mf = W[:, 15 + i] > 0.8
    Fi = np.linalg.inv(FR[15 + i])
    for V_ in (V0, V1):
        loc = np.concatenate([V_[mf], np.ones((mf.sum(), 1))], 1) @ Fi.T
        y = loc[:, 1]
        loc[:, 1] = np.where(y < -0.098, -0.112, y)  # (the sole's bottom 14 mm: one plane)
        V_[mf] = (loc @ FR[15 + i].T)[:, :3]

# --- the faces kept ---
TN = []
for vi, _ in tris:
    p = V0[vi]
    TN.append(np.cross(p[1] - p[0], p[2] - p[0]))
TN = np.array(TN)
# the outward sign: the torso's faces point away from the spine on average
cen = np.array([V0[vi].mean(0) for vi, _ in tris])
spine = np.array([0.0, -0.6, 0.12])
sgn = 1.0 if (np.einsum("ij,ij->i", TN, cen - spine) > 0).mean() > 0.5 else -1.0
TN *= sgn
print("CKB outward normal sign %+.0f" % sgn)
keep = []
dom = W.argmax(1)


for k, (vi, lo) in enumerate(tris):
    d = cen[k] - EYE
    nn = TN[k] / max(np.linalg.norm(TN[k]), 1e-12)
    away = nn.dot(d / np.linalg.norm(d))
    body = all(int(dom[v]) in (0, 1, 2, 11, 12, 13, 14) for v in vi)
    legs = all(int(dom[v]) in (11, 12, 13, 14) for v in vi)  # (the legs' sides are near edge-on: only clearly away ones, the Developer 2026-10-31 \"missing ... on the sides of the legs\")
    if body and away > (LEG_CULL if legs else CULL):
        continue
    keep.append(k)
print("CKB faces: %d kept of %d (after the cut), %d culled" % (len(keep), len(tris), len(tris) - len(keep)))
# the Meshy debris dropped: small loose shells (a boot's heel tab, flecks round the ankles) that poked out as
# spikes; only the connected body (and pieces over MIN_SHELL faces) kept
par_ = list(range(NV))


def find_(x):
    while par_[x] != x:
        par_[x] = par_[par_[x]]
        x = par_[x]
    return x


for k in keep:
    vi, _ = tris[k]
    cv = [cid[v] if v < len(cid) else v for v in vi]
    r0 = find_(cv[0])
    for v in cv[1:]:
        par_[find_(v)] = r0
cnt = {}
for k in keep:
    r_ = find_(cid[tris[k][0][0]] if tris[k][0][0] < len(cid) else tris[k][0][0])
    cnt[r_] = cnt.get(r_, 0) + 1
before_ = len(keep)
keep = [k for k in keep if cnt[find_(cid[tris[k][0][0]] if tris[k][0][0] < len(cid) else tris[k][0][0])] >= MIN_SHELL]
print("CKB loose shells: %d faces in %d small pieces dropped" % (before_ - len(keep), sum(1 for c in cnt.values() if c < MIN_SHELL)))


def vnormals(V):
    N = np.zeros((NV, 3))
    for k in keep:
        vi, _ = tris[k]
        p = V[vi]
        n = np.cross(p[1] - p[0], p[2] - p[0]) * sgn
        for v in vi:
            N[v] += n
    return N / np.maximum(np.linalg.norm(N, axis=1, keepdims=True), 1e-12)


for i in range(2):  # (a check: the sleeve's open end round the cockpit's wrist)
    w_ = np.array(JT[i][2])
    rim = [v for k_, e in edges.items() if len(e) == 1 for v in e[0][:2] if np.linalg.norm(V0[v] - w_) < 0.15]
    if rim:
        print("CKB sleeve end %d: %.3f m from the wrist, radius %.3f" % (i, np.linalg.norm(V0[rim].mean(0) - w_), np.linalg.norm(V0[rim] - V0[rim].mean(0), axis=1).mean()))
N0 = vnormals(V0)
# the boots' cuffs: a collar round the top of each boot, lifted a few mm proud of the shin (the shin tucked
# inside it, never through it) and painted the gloves' near-black (CUFF, the shader: one clean ring where the
# boot meets the shin, not the texture's ragged seam)
wf = W[:, 15] + W[:, 16]
CUFF = np.clip((wf - 0.12) / 0.2, 0.0, 1.0)
ring = np.exp(-((wf - 0.3) / 0.12) ** 2) * (wf > 0.02)
V0 += N0 * (CUFF_LIFT * ring)[:, None]
V1 += N0 * (CUFF_LIFT * ring)[:, None]
N0 = vnormals(V0)
wf = W[:, 15] + W[:, 16]
CUFF = np.clip((wf - 0.12) / 0.2, 0.0, 1.0)
ring = np.exp(-((wf - 0.3) / 0.12) ** 2) * (wf > 0.02)
V0 += N0 * (CUFF_LIFT * ring)[:, None]
V1 += N0 * (CUFF_LIFT * ring)[:, None]
N0 = vnormals(V0)
N1 = vnormals(V1)
# The ankle gaiters (2026-10-20, the Developer's playtest #1: "see-through area where the leg joins the boot").
# The figure's grafted boots are their own open shells: the shin ran down into the boot's open top, and its
# ragged rim, flaps and slivers left gaps the pedal showed through (the boot's inside is a back face, culled).
# Each join is now one closed, authored collar: the faces in the band round the ankle (the shin's end, the boot's
# top) dropped, and a padded gaiter in their place, a tube on the shin's axis from the boot's top (its own
# section, a few mm proud) tapering up to the shin (a rolled bead, then a lip turned in under the shin's surface,
# so the eye never looks into it), capped below; skinned from the nearest kept vertices' weights (the shin's at
# the top, the boot's at the bottom: it bends at the ankle as the join did), painted the boot's near-black.
G_S0, G_S1 = -0.03, 0.075  # m along the shin from the ankle joint (cockpit): the gaiter's foot and top
G_CUT0, G_CUT1 = -0.022, 0.071  # the band whose faces (all three corners in it) are dropped
G_N = 16  # sides
G_FIT = 0.014  # m: the boot's top drawn in to the shin's girth plus this
NV0 = NV
tri_c = {k: V0[tris[k][0]].mean(0) for k in keep}
drop = set()
gverts, gtris = [], []  # (positions; [(vi, outward)])
for i in range(2):
    an_, kn_ = np.array(JT[i][5]), np.array(JT[i][4])
    u_ = kn_ - an_
    u_ /= np.linalg.norm(u_)
    f_ = np.array([0.0, 0.0, -1.0]) - u_ * (-u_[2])
    f_ /= np.linalg.norm(f_)
    s_ = np.cross(u_, f_)

    def axial(P):
        d = P - an_
        sa = d @ u_
        q = d - sa[..., None] * u_
        return sa, np.linalg.norm(q, axis=-1), np.arctan2(q @ s_, q @ f_)
    sd = np.sign(an_[0])
    lv = np.unique([v for k in keep for v in tris[k][0]])
    lv = lv[np.sign(V0[lv, 0]) == sd]
    # the axis through the shin's own middle (its sections' box centres just over the ankle: the figure's shin
    # sits a little off the cockpit's knee-ankle line)
    sl, rl, _ = axial(V0[lv])
    cs = []
    for s0 in np.arange(0.08, 0.2, 0.02):
        m = (sl >= s0) & (sl < s0 + 0.02) & (rl < 0.12)
        if m.sum() >= 3:
            q = V0[lv[m]] - an_
            qf, qs = q @ f_, q @ s_
            cs.append(((qf.min() + qf.max()) * 0.5, (qs.min() + qs.max()) * 0.5))
    # (the Developer 2026-11-01: "the legs need to go into the ankle straight, they still look offset": the shin's
    # lower half drawn over onto the boot's shaft, its middle just under the gaiter, so one line runs on into the boot)
    mb_ = (sl >= G_CUT0 - 0.05) & (sl < G_CUT0 - 0.015) & (rl < 0.12)
    if cs and mb_.sum() >= 3:
        qb_ = V0[lv[mb_]] - an_
        bc_ = np.array([((qb_ @ f_).min() + (qb_ @ f_).max()) * 0.5, ((qb_ @ s_).min() + (qb_ @ s_).max()) * 0.5])
        dsh_ = bc_ - np.median(np.array(cs), axis=0)
        sv_ = np.nonzero((np.sign(V0[:, 0]) == sd) & (dom == 13 + i))[0]
        ss_ = (V0[sv_] - an_) @ u_
        k_ = np.clip((0.32 - ss_) / 0.22, 0.0, 1.0)
        k_ = k_ * k_ * (3.0 - 2.0 * k_)
        mv_ = (f_ * dsh_[0] + s_ * dsh_[1])[None, :] * k_[:, None]
        V0[sv_] += mv_
        V1[sv_] += mv_
        cs = [tuple(bc_)]
        print("CKB shin %d: its lower half drawn %.0f mm over onto the boot's shaft" % (i, np.linalg.norm(dsh_) * 1e3))
    if cs:
        cf, cside = np.median(np.array(cs), axis=0)
        an_ = an_ + f_ * cf + s_ * cside
    sl, rl, thl = axial(V0[lv])
    r_shin = float(np.median(rl[(sl > 0.1) & (sl < 0.18) & (rl < 0.12)]))
    # the boot's top fitted to the ankle: its shaft and the flaps flaring out behind and to the sides drawn in
    # round the shin (radially, to the shin's girth + G_FIT) from G_CUT0 up, eased in over 5 cm below; the instep
    # in front left as it is (the gaiter's foot follows it)
    av = np.nonzero(np.sign(V0[:, 0]) == sd)[0]
    sa_, ra_, th_ = axial(V0[av])
    bfit = np.clip((sa_ - (G_CUT0 - 0.05)) / 0.05, 0.0, 1.0) * (sa_ < G_CUT1 + 0.06) * (ra_ < 0.3)
    bfit = bfit * bfit * (3.0 - 2.0 * bfit)
    afit = np.clip((np.abs(th_) - math.radians(40.0)) / math.radians(35.0), 0.0, 1.0)
    shrink = afit * bfit * np.maximum(0.0, ra_ - (r_shin + G_FIT))
    qd = V0[av] - an_
    qd = qd - (qd @ u_)[:, None] * u_
    mv = -qd / np.maximum(ra_, 1e-6)[:, None] * shrink[:, None]
    V0[av] += mv
    V1[av] += mv
    print("CKB boot top %d: %d verts drawn in round the shin (up to %.0f mm), axis moved %.0f mm" % (
        i, (shrink > 0.001).sum(), shrink.max() * 1e3, (np.hypot(cf, cside) if cs else 0.0) * 1e3))
    tri_c.update({k: V0[tris[k][0]].mean(0) for k in keep})
    for k in keep:
        sa, ra, _ = axial(V0[tris[k][0]])
        # (and the boot's shaft flaps standing out past the shin just over the band: the gaiter's top hugs the shin)
        if np.sign(tri_c[k][0]) == sd and sa.min() >= G_CUT0 and sa.max() <= G_CUT1 + 0.05 and ra.mean() > r_shin * 1.4 and ra.max() < 0.3:
            drop.add(k)
        # (only the faces wholly inside the band: the shin's faces across the gaiter's top run on through its
        # closed lip, so the shin keeps one unbroken surface above it, no ragged cut edge)
        if np.sign(tri_c[k][0]) == sd and sa.min() >= G_CUT0 and sa.max() <= G_CUT1 and ra.max() < 0.3:
            drop.add(k)
    kv = np.unique([v for k in keep if k not in drop for v in tris[k][0]])
    kv = kv[np.sign(V0[kv, 0]) == sd]
    sa, ra, th = axial(V0[kv])

    def section(lo, hi, pad):  # the kept surface's outer radius per side, between lo and hi along the shin
        out = np.full(G_N, np.nan)
        for j in range(G_N):
            a0 = -math.pi + 2.0 * math.pi * j / G_N
            dth = np.angle(np.exp(1j * (th - a0)))
            m = (sa >= lo) & (sa <= hi) & (np.abs(dth) < 2.0 * math.pi / G_N) & (ra < 0.12)
            if m.any():
                out[j] = ra[m].max() + pad
        ok = ~np.isnan(out)
        if not ok.any():
            return np.zeros(G_N)
        idx = np.arange(G_N)
        out = np.interp(idx, idx[ok], out[ok], period=G_N)
        return (np.roll(out, 1) + 2.0 * out + np.roll(out, -1)) / 4.0  # (one smoothing pass round)
    r_bot = section(G_CUT0 - 0.03, G_CUT0, 0.005)
    r_top = section(G_S1 - 0.015, G_S1 + 0.015, 0.004)
    r_in = section(G_S1 + 0.005, G_S1 + 0.035, -0.009)  # (the lip's inner edge: under the shin's surface)
    prof = []  # (s, radius per side)
    for t in np.linspace(0.0, 1.0, 5):
        e_ = t * t * (3.0 - 2.0 * t)
        sv = G_S0 + (G_S1 - 0.012 - G_S0) * t
        # (never inside a kept vertex: the shin's end and the boot's top stay enclosed)
        prof.append((sv, np.maximum(r_bot + (r_top - r_bot) * e_, section(sv - 0.014, sv + 0.014, 0.004))))
    r_top = np.maximum(r_top, prof[-1][1] - 0.002)
    prof.append((G_S1 - 0.004, r_top + 0.004))  # the rolled bead
    prof.append((G_S1, r_top + 0.002))
    prof.append((G_S1 + 0.004, (r_top + r_in) * 0.5))  # the lip turned in
    prof.append((G_S1 + 0.003, r_in))  # (then closed to the axis: the eye never looks down into the gaiter)
    base = NV + len(gverts)
    GUV = globals().setdefault("GUV", [])
    for r_i, (sv, rv) in enumerate(prof):
        GUV.extend([(0.5, min(1.0, r_i / (len(prof) - 3)))] * G_N)  # (the shader's bevel: its foot and its bead)
        for j in range(G_N):
            a0 = -math.pi + 2.0 * math.pi * j / G_N
            gverts.append(an_ + u_ * sv + (f_ * math.cos(a0) + s_ * math.sin(a0)) * rv[j])
    nr = len(prof)
    for r_ in range(nr - 1):
        for j in range(G_N):
            j2 = (j + 1) % G_N
            a, b, c, d = base + r_ * G_N + j, base + r_ * G_N + j2, base + (r_ + 1) * G_N + j2, base + (r_ + 1) * G_N + j
            gtris.append(((a, b, c), None))
            gtris.append(((a, c, d), None))
    cb = NV + len(gverts)  # the cap under the gaiter (inside the boot) ...
    gverts.append(an_ + u_ * G_S0)
    GUV.append((0.0, 0.0))
    for j in range(G_N):
        gtris.append(((base + j, base + (j + 1) % G_N, cb), -u_))
    ct = NV + len(gverts)  # ... and the lip's (inside the shin)
    gverts.append(an_ + u_ * (G_S1 + 0.003))
    GUV.append((0.0, 0.0))
    lt = base + (nr - 1) * G_N
    for j in range(G_N):
        gtris.append(((lt + j, lt + (j + 1) % G_N, ct), u_))
    print("CKB gaiter %d (shin %.0f mm): %.0f..%.0f mm round at its foot, %.0f..%.0f mm at the top, lip in to %.0f..%.0f mm" % (
        i, r_shin * 1e3, r_bot.min() * 1e3, r_bot.max() * 1e3, r_top.min() * 1e3, r_top.max() * 1e3, r_in.min() * 1e3, r_in.max() * 1e3))
    GAX = globals().setdefault("GAX", [])
    GAX.append((an_, u_))
keep = [k for k in keep if k not in drop]
GV = np.array(gverts)
NG = len(GV)
# the gaiter's skin: the nearest kept vertices' weights (inverse distance, 6 of them)
kvv = np.unique([v for k in keep for v in tris[k][0]])
WG = np.zeros((NG, NB))
for g_ in range(NG):
    dd = np.linalg.norm(V0[kvv] - GV[g_], axis=1)
    nn_ = np.argsort(dd)[:6]
    ww_ = 1.0 / np.maximum(dd[nn_], 0.004)
    WG[g_] = (W[kvv[nn_]] * ww_[:, None]).sum(0) / ww_.sum()
V0 = np.vstack([V0, GV])
V1 = np.vstack([V1, GV])
W = np.vstack([W, WG])
dom = W.argmax(1)
PW = np.append(PW, np.zeros(NG))
PU = np.append(PU, np.array([u for u, _ in GUV]))
PV = np.append(PV, np.array([v for _, v in GUV]))
GAITER_V = list(range(NV, NV + NG))  # (the old metal ankle cuff: the armour's gunmetal, the Developer 2026-11-01)
OLDPLATE = np.append(OLDPLATE, np.zeros(NG, bool))
CUFF = np.append(CUFF, np.ones(NG))
NV = len(V0)
gp = plain if "plain" in globals() and plain else (0.5, 0.5)
for vi, outw in gtris:
    p = V0[list(vi)]
    n_ = np.cross(p[1] - p[0], p[2] - p[0]) * sgn
    c_ = p.mean(0)
    if outw is None:  # (the tube: outward from the leg's axis; the lip: up the shin)
        an_, u_ = min(GAX, key=lambda q: np.linalg.norm(c_ - q[0]))
        d_ = c_ - an_
        outw = d_ - u_ * d_.dot(u_)
        if np.linalg.norm(outw) < 1e-6 or abs(n_.dot(u_)) > abs(n_.dot(outw / np.linalg.norm(outw))):
            outw = u_
    if n_.dot(outw) < 0:
        vi = (vi[0], vi[2], vi[1])
    tris.append((list(vi), [gp, gp, gp]))
    keep.append(len(tris) - 1)
print("CKB gaiters: %d faces of the ankle band dropped, %d verts and %d faces added" % (len(drop), NG, len(gtris)))
NV_PRE = NV  # (the figure and the gaiters: the bust spheres and the fills come after)
# THE BUST, its own geometry (the Developer 2026-10-31: "redo the bust completely ... the left looks like it collapsed"):
# offsets on the figure's thinned chest could only dent and fold it; now two clean round shapes on the torso's bone,
# where the figure's blend shape put the bust, mirrored one size, each a slightly squashed sphere sunk into the chest
# (its back inside, hidden), tilted a little out and down. Its "bd" (the game's bust weight) grows it from a small
# sphere deep inside the chest (bust 0: hidden) to the full shape.
if BUST_C is not None:
    Mt = M[2]
    fwd_ = Mt[:3, :3] @ np.array([0.0, 0.0, -1.0])
    fwd_ /= np.linalg.norm(fwd_)
    bverts0, bverts1, btris = [], [], []
    for sd in (-1.0, 1.0):
        cs_ = (Mt @ np.append(BUST_C * np.array([sd, 1.0, 1.0]), 1.0))[:3]
        f_ = fwd_ + np.array([sd * 0.18, -0.25, 0.0])  # (out ~10 degrees, down ~14)
        f_ /= np.linalg.norm(f_)
        x_ = np.cross(np.array([0.0, 1.0, 0.0]), f_)
        x_ /= np.linalg.norm(x_)
        y_ = np.cross(f_, x_)
        cen_ = cs_ + f_ * (BUST_SINK * BUST_RAD)
        deep_ = cs_ - f_ * (0.9 * BUST_RAD)
        base = NV + len(bverts1)
        nseg, nring = 14, 10
        for r_i in range(nring + 1):
            th = math.pi * r_i / nring  # (0 at the front pole)
            for s_i in range(nseg):
                ph = 2.0 * math.pi * s_i / nseg
                u_, lx_, ly_ = math.cos(th) * BUST_FWD, math.sin(th) * math.cos(ph), math.sin(th) * math.sin(ph) * BUST_SQ
                # (rooted into the chest, GPT's pass 4 review: "two balls attached"): the top sloped back into the
                # chest (a teardrop's upper pole), the inner side broadened toward the midline (a soft cleavage, not a
                # split) and the lower root buried a little; the front and the lower curve keep their roundness
                inn_ = lx_ * sd  # (x_ points to -X: + is toward the midline)
                u_ -= BUST_TOP * max(ly_, 0.0) ** 1.5 + BUST_LOW * min(ly_, 0.0) ** 2
                if inn_ > 0.0:
                    lx_ *= 1.0 + BUST_INNER
                    u_ -= 0.35 * inn_ ** 2
                d_ = f_ * u_ + x_ * lx_ + y_ * ly_
                q_ = cen_ + d_ * BUST_RAD
                if sd * q_[0] < BUST_MID:  # (no reach past the midline: the two sides meet in a cleavage line)
                    q_[0] = sd * BUST_MID
                bverts1.append(q_)
                bverts0.append(deep_ + d_ * BUST_RAD * 0.25)
        for r_i in range(nring):
            for s_i in range(nseg):
                a = base + r_i * nseg + s_i
                b = base + r_i * nseg + (s_i + 1) % nseg
                btris.append(((a, b, b + nseg), cen_))
                btris.append(((a, b + nseg, a + nseg), cen_))
    NB_ = len(bverts1)
    V0 = np.vstack([V0, np.array(bverts0)])
    V1 = np.vstack([V1, np.array(bverts1)])
    WB = np.zeros((NB_, NB))
    WB[:, 2] = 1.0
    W = np.vstack([W, WB])
    dom = W.argmax(1)
    PW, PU, PV = [np.append(x_, np.zeros(NB_)) for x_ in (PW, PU, PV)]
    OLDPLATE = np.append(OLDPLATE, np.zeros(NB_, bool))
    CUFF = np.append(CUFF, np.zeros(NB_))
    NV = len(V0)
    for vi, c_ in btris:
        p = V1[list(vi)]
        n_ = np.cross(p[1] - p[0], p[2] - p[0]) * sgn
        if np.linalg.norm(n_) < 1e-12:
            continue  # (the poles' degenerate triangles)
        if n_.dot(p.mean(0) - c_) < 0:
            vi = (vi[0], vi[2], vi[1])
        tris.append((list(vi), [gp, gp, gp]))
        keep.append(len(tris) - 1)
    print("CKB bust: two shapes, radius %.3f m, %d verts" % (BUST_RAD, NB_))
# THE SHOULDER FILLS (the Developer 2026-10-31: "hide the seams where the arm joins the body so we don't see inside
# ourselves"): the arms reach well forward to the sticks and the figure's armpit opened, the suit's inside showing
# past the chest's cut. A closed ball at each shoulder joint, the upper arm's girth there, on the shoulder's bone: the
# gap always has suit behind it.
SH_K = 0.85  # of the upper arm's radius at the shoulder (1.0 bulged out as a ball)
SH_FLAT = 0.82  # their front (-z) and lower halves this flat
SH_IN = 0.015  # m: its centre pulled in toward the torso (only filling the gap, no second shoulder contour)
sverts, stris = [], []
sside = []
rads = []
for i in range(2):
    sj = np.array(JT[i][0])
    ej = np.array(JT[i][1])
    ua = (ej - sj) / np.linalg.norm(ej - sj)
    m_ = (dom[:len(V0)] == 5 + i) & (np.abs((V0 - sj) @ ua) < 0.08)
    rr = np.linalg.norm((V0[m_] - sj) - np.outer((V0[m_] - sj) @ ua, ua), axis=1)
    rads.append(float(np.median(rr)) if m_.sum() > 5 else 0.05)
rad0 = SH_K * max(rads)  # (both one size: the larger side's)
# (and a second, hidden one: the armpit, down and in from the joint, mostly inside the chest; the seat showed through
# pale wedges between the arm and the chest, GPT's round 2 review)
for i, (dx, dy, k_) in [(i, f) for f in ((SH_IN, 0.0, 1.0), (0.045, -0.06, 1.35)) for i in range(2)]:
    sj = np.array(JT[i][0])
    sj = sj - np.array([np.sign(sj[0]) * dx, -dy, 0.0])
    rad = rad0 * k_
    base = NV + len(sverts)
    nseg, nring = 12, 8
    for r_i in range(nring + 1):
        th = math.pi * r_i / nring
        for s_i in range(nseg):
            ph = 2.0 * math.pi * s_i / nseg
            o_ = np.array([math.sin(th) * math.cos(ph), math.cos(th), math.sin(th) * math.sin(ph)])
            o_[1] *= SH_FLAT if o_[1] < 0.0 else 1.0  # (the front and lower faces flattened: the lumps GPT's pass 4
            o_[2] *= SH_FLAT if o_[2] < 0.0 else 1.0  # review saw under the arm roots; the hidden overlap kept)
            sverts.append(sj + rad * o_)
    for r_i in range(nring):
        for s_i in range(nseg):
            a = base + r_i * nseg + s_i
            b = base + r_i * nseg + (s_i + 1) % nseg
            stris.append(((a, b, b + nseg), sj, i))
            stris.append(((a, b + nseg, a + nseg), sj, i))
    sside += [i] * ((nring + 1) * nseg)
    print("CKB shoulder fill %d: radius %.3f m at %s" % (i, rad, np.round(sj, 3)))
NS_ = len(sverts)
SV = np.array(sverts)
V0 = np.vstack([V0, SV])
V1 = np.vstack([V1, SV])
WS = np.zeros((NS_, NB))
WS[np.arange(NS_), 3 + np.array(sside)] = 1.0  # (the clavicles: the shoulder joints turn with the torso)
W = np.vstack([W, WS])
dom = W.argmax(1)
PW, PU, PV = [np.append(x_, np.zeros(NS_)) for x_ in (PW, PU, PV)]
OLDPLATE = np.append(OLDPLATE, np.zeros(NS_, bool))
CUFF = np.append(CUFF, np.zeros(NS_))
NV = len(V0)
for vi, c_, _ in stris:
    p = V0[list(vi)]
    n_ = np.cross(p[1] - p[0], p[2] - p[0]) * sgn
    if np.linalg.norm(n_) < 1e-12:
        continue
    if n_.dot(p.mean(0) - c_) < 0:
        vi = (vi[0], vi[2], vi[1])
    tris.append((list(vi), [gp, gp, gp]))
    keep.append(len(tris) - 1)
# THE TORSO, BUILT (the Developer 2026-10-31: "remove it all and just build a vaguely normal looking human torso"):
# the figure's torso (Meshy's thinned chest, its plates, the bust spheres, the shoulder and armpit fills) all dropped;
# one lofted surface from below the hip joints to the neck: superellipse rings up the spine (hips, waist, ribs,
# chest, the shoulders out over the arm roots, the trapezius in to the neck), smoothed up its length; the female's
# bust shaped into the same surface (two soft domes, fuller below, a shallow cleavage), carried as "bd" so the
# look's bust weight grows it. The sleeves and thighs run into it (their roots inside).


def _ray_out(O, D, T_):  # (the farthest hit out along each ray, Moller-Trumbore; nan for a miss)
    e1, e2 = T_[:, 1] - T_[:, 0], T_[:, 2] - T_[:, 0]
    out_ = np.full(len(O), np.nan)
    for j in range(len(O)):
        p_ = np.cross(D[j], e2)
        det = np.einsum("ij,ij->i", e1, p_)
        ok = np.abs(det) > 1e-12
        inv = np.where(ok, 1.0 / np.where(ok, det, 1.0), 0.0)
        s_ = O[j] - T_[:, 0]
        u = np.einsum("ij,ij->i", s_, p_) * inv
        q_ = np.cross(s_, e1)
        v = (q_ @ D[j]) * inv
        t = np.einsum("ij,ij->i", e2, q_) * inv
        hit = ok & (u >= 0) & (v >= 0) & (u + v <= 1) & (t > 0.0) & (t < 0.2)
        if hit.any():
            out_[j] = t[hit].max()
    return out_


if NEW_TORSO:
    keep = [k for k in keep if max(tris[k][0]) < NV_PRE]  # (the bust spheres and the fills)
    hipy = JT[0][3][1]

    def _old_torso(vi):
        n_t = sum(1 for v in vi if int(dom[v]) in (1, 2, 3, 4))
        return n_t >= 2 or (all(int(dom[v]) == 0 for v in vi) and V0[vi, 1].mean() > hipy - 0.01)

    nk_ = len(keep)
    keep = [k for k in keep if not _old_torso(tris[k][0])]
    print("CKB torso: the figure's %d faces dropped" % (nk_ - len(keep)))
    H_ = 0.5 * (np.array(JT[0][3]) + np.array(JT[1][3]))
    S_ = 0.5 * (np.array(JT[0][0]) + np.array(JT[1][0]))
    up_ = (S_ - H_) / np.linalg.norm(S_ - H_)
    LEN_ = np.linalg.norm(S_ - H_)
    fw_ = np.array([0.0, 0.0, -1.0])
    fw_ = fw_ - up_ * up_.dot(fw_)
    fw_ /= np.linalg.norm(fw_)
    sx_ = np.cross(up_, fw_)  # (+x: the pilot's right)
    sx_ *= np.sign(sx_[0])
    KEYS = TORSO_M if MALE else TORSO_F
    kt = np.array([k_[0] for k_ in KEYS])
    nr_ = int(round((kt[-1] - kt[0]) / 0.025)) + 1
    tt = np.linspace(kt[0], kt[-1], nr_)
    prof = np.stack([np.interp(tt, kt, [k_[j] for k_ in KEYS]) for j in range(1, 5)], 1)
    for _ in range(4):  # (the keys' corners eased: no ridges between the rings)
        prof[1:-1] = 0.25 * prof[:-2] + 0.5 * prof[1:-1] + 0.25 * prof[2:]


    def _inside(q, shrink=0.004):  # (a point inside the built torso: the figure's buried bits found)
        t = (q - H_) @ up_ / LEN_
        if t < tt[0] or t > tt[-1]:
            return False
        a_, bf_, bb_, e_ = [np.interp(t, tt, prof[:, j]) for j in range(4)]
        c_ = H_ + up_ * (t * LEN_)
        x = abs((q - c_) @ sx_) / max(a_ - shrink, 1e-3)
        f = (q - c_) @ fw_
        f = abs(f) / max((bf_ if f > 0 else bb_) - shrink, 1e-3)
        return x ** e_ + f ** e_ < 1.0

    nk_ = len(keep)
    keep = [k for k in keep if not (all(int(dom[v]) in (0, 5, 6, 11, 12) for v in tris[k][0]) and all(_inside(V0[v]) for v in tris[k][0]))]
    print("CKB torso: %d buried faces of the arm and leg roots dropped" % (nk_ - len(keep)))
    NSEG = 36
    tv0, tv1, tw_, ttr = [], [], [], []
    base = NV
    for r_i, t in enumerate(tt):
        a_, bf_, bb_, e_ = prof[r_i]
        c_ = H_ + up_ * (t * LEN_)
        for s_i in range(NSEG):
            ph = 2.0 * math.pi * s_i / NSEG  # (0: the right side, pi/2: the front)
            cx, cz = math.cos(ph), math.sin(ph)
            x = a_ * math.copysign(abs(cx) ** (2.0 / e_), cx)
            f = (bf_ if cz > 0 else bb_) * math.copysign(abs(cz) ** (2.0 / e_), cz)
            p = c_ + sx_ * x + fw_ * f
            bd_ = np.zeros(3)
            if not MALE and f > 0.0:  # (the bust: a soft dome each side, on the chest's front)
                g_ = 0.0
                for sd in (-1.0, 1.0):
                    dx = (x - sd * BUST_X) / BUST_SX
                    dy = (t - BUST_T) * LEN_
                    dy /= BUST_SY_UP if dy > 0 else BUST_SY_DN
                    g_ = max(g_, math.exp(-(dx * dx + dy * dy) ** 1.3))
                out_ = fw_ + sx_ * (0.2 * math.copysign(1.0, x))
                bd_ = out_ / np.linalg.norm(out_) * (BUST_AMP * g_)
            tv0.append(p)
            tv1.append(p + bd_)
            w_ = np.zeros(NB)
            if t < 0.3:
                k_ = float(np.clip(t / 0.3, 0.0, 1.0))
                w_[0], w_[1] = 1.0 - k_, k_
            elif t < 0.55:
                k_ = (t - 0.3) / 0.25
                w_[1], w_[2] = 1.0 - k_, k_
            else:
                w_[2] = 1.0
            kc = float(np.clip((abs(x) - 0.12) / 0.1, 0.0, 1.0) * np.clip((t - 0.8) / 0.15, 0.0, 1.0))
            if kc > 0.0:
                w_ *= 1.0 - kc
                w_[3 if x < 0 else 4] += kc
            tw_.append(w_)
        if r_i > 0:
            for s_i in range(NSEG):
                a = base + (r_i - 1) * NSEG + s_i
                b = base + (r_i - 1) * NSEG + (s_i + 1) % NSEG
                ttr += [(a, b, b + NSEG), (a, b + NSEG, a + NSEG)]
    ctop = base + nr_ * NSEG  # (the neck's top: a low dome over the last ring)
    c_ = H_ + up_ * (tt[-1] * LEN_ + CAP_DOME)
    tv0.append(c_)
    tv1.append(c_)
    tw_.append(tw_[-1])
    for s_i in range(NSEG):
        a = base + (nr_ - 1) * NSEG + s_i
        b = base + (nr_ - 1) * NSEG + (s_i + 1) % NSEG
        ttr.append((a, b, ctop))
    NT_ = len(tv0)
    V0 = np.vstack([V0, np.array(tv0)])
    V1 = np.vstack([V1, np.array(tv1)])
    W = np.vstack([W, np.array(tw_)])
    dom = W.argmax(1)
    PW, PU, PV = [np.append(x_, np.zeros(NT_)) for x_ in (PW, PU, PV)]
    OLDPLATE = np.append(OLDPLATE, np.zeros(NT_, bool))
    CUFF = np.append(CUFF, np.zeros(NT_))
    NV = len(V0)
    nc_ = 0

    def _faces_eye(V_, vi):
        p = V_[list(vi)]
        n_ = np.cross(p[1] - p[0], p[2] - p[0]) * sgn
        d = p.mean(0) - EYE
        return (n_ / max(np.linalg.norm(n_), 1e-12)).dot(d / np.linalg.norm(d))

    for vi in ttr:
        p = V0[list(vi)]
        n_ = np.cross(p[1] - p[0], p[2] - p[0]) * sgn
        if np.linalg.norm(n_) < 1e-12:
            continue
        cen_ = p.mean(0)
        axp = H_ + up_ * ((cen_ - H_) @ up_)  # (outward: away from the spine; the cap: up)
        if n_.dot(cen_ - axp if ctop not in vi else up_) < 0:
            vi = (vi[0], vi[2], vi[1])
        if _faces_eye(V0, vi) > TORSO_CULL and _faces_eye(V1, vi) > TORSO_CULL:  # (only its back: the chest's front is edge-on to the eye, kept)
            nc_ += 1
            continue
        tris.append((list(vi), [gp, gp, gp]))
        keep.append(len(tris) - 1)
    print("CKB torso: built, %d rings x %d, %d verts, %d faces culled" % (nr_, NSEG, NT_, nc_))
    # THE SHOULDER JOINTS (the Developer 2026-10-31: "needs some kind of joint for the shoulder so you don't see
    # through"): the sleeve's root pinched to a stalk where it met the torso, a gap over it; a ball at each
    # shoulder pivot, the sleeve's own girth there (it turns about its centre with the arm: always round, no lump)
    # (and the hips the same, the Developer 2026-10-31: "slight see-through areas on hips": the thigh's root out of the
    # torso's bottom)
    for i_, b_, j0_, j1_ in ((0, 5, 0, 1), (1, 6, 0, 1), (0, 11, 3, 4), (1, 12, 3, 4)):
        sh_ = np.array(JT[i_][j0_])
        el_ = np.array(JT[i_][j1_])
        ax_ = (el_ - sh_) / np.linalg.norm(el_ - sh_)
        av_ = [v for v in range(NV) if int(dom[v]) == b_]
        d_ = (V0[av_] - sh_) @ ax_
        rr_ = np.linalg.norm((V0[av_] - sh_) - np.outer(d_, ax_), axis=1)
        L_ = float(np.linalg.norm(el_ - sh_))
        sel_ = (d_ > 0.2 * L_) & (d_ < 0.45 * L_) if b_ < 11 else (d_ > 0.45 * L_) & (d_ < 0.7 * L_)  # (the sleeve's upper arm: its root's pinched; the thigh's root runs into the hip)
        if sel_.any():  # (round its own centre: the sleeve sits off the joints' line)
            q_ = V0[av_][sel_]
            q_ = q_ - np.outer((q_ - sh_) @ ax_, ax_)
            rad_ = float(np.percentile(np.linalg.norm(q_ - q_.mean(0), axis=1), 75)) * JOINT_K
            sh_ = q_.mean(0)  # (the ball on the sleeve's own axis at the pivot; it turns with the arm's bone)
        else:
            rad_ = 0.05
        if b_ < 11:
            globals().setdefault("ARM_BALL", []).append((sh_, rad_))
        jb_ = NV
        jv_ = []
        NLA, NLO = 9, 16
        for la in range(1, NLA):
            th = math.pi * la / NLA
            for lo in range(NLO):
                ph = 2.0 * math.pi * lo / NLO
                jv_.append(sh_ + rad_ * np.array([math.sin(th) * math.cos(ph), math.cos(th), math.sin(th) * math.sin(ph)]))
        jv_ += [sh_ + np.array([0.0, rad_, 0.0]), sh_ - np.array([0.0, rad_, 0.0])]
        jt_ = []
        for la in range(NLA - 2):
            for lo in range(NLO):
                a = jb_ + la * NLO + lo
                b = jb_ + la * NLO + (lo + 1) % NLO
                jt_ += [(a, b, b + NLO), (a, b + NLO, a + NLO)]
        top_, bot_ = jb_ + (NLA - 1) * NLO, jb_ + (NLA - 1) * NLO + 1
        for lo in range(NLO):
            jt_.append((top_, jb_ + lo, jb_ + (lo + 1) % NLO))
            jt_.append((bot_, jb_ + (NLA - 2) * NLO + (lo + 1) % NLO, jb_ + (NLA - 2) * NLO + lo))
        n_j = len(jv_)
        V0 = np.vstack([V0, np.array(jv_)])
        V1 = np.vstack([V1, np.array(jv_)])
        wj = np.zeros((n_j, NB))
        wj[:, b_] = 1.0
        W = np.vstack([W, wj])
        dom = W.argmax(1)
        PW, PU, PV = [np.append(x_, np.zeros(n_j)) for x_ in (PW, PU, PV)]
        OLDPLATE = np.append(OLDPLATE, np.zeros(n_j, bool))
        CUFF = np.append(CUFF, np.zeros(n_j))
        NV = len(V0)
        nj_c = 0
        for vi in jt_:
            p = V0[list(vi)]
            n_ = np.cross(p[1] - p[0], p[2] - p[0]) * sgn
            if n_.dot(p.mean(0) - sh_) < 0:
                vi = (vi[0], vi[2], vi[1])
            if _faces_eye(V0, vi) > TORSO_CULL:
                nj_c += 1
                continue
            tris.append((list(vi), [gp, gp, gp]))
            keep.append(len(tris) - 1)
        print("CKB joint %d (bone %d): radius %.3f m, %d faces culled" % (i_, b_, rad_, nj_c))
    # THE UPPER SLEEVES (a player's report 2026-12-24, "shoulders aren't attached in first person view"): the figure's
    # sleeve was torn open from the shoulder ball to a quarter of the way down the upper arm (its outer side missing, fins
    # flaring off the rest), so looking down the arm hung clear of the shoulder. That root dropped, and a closed sleeve lofted
    # in its place: from the ball's own round out to the sleeve's section where it is whole, tucked just inside it there.
    US_T, US_IN = 0.3, 0.4  # (along the upper arm: where the figure's sleeve takes over, and how far the loft runs on inside it)
    for i_ in range(2):
        b_ = 5 + i_
        s0_, e0_ = np.array(JT[i_][0]), np.array(JT[i_][1])
        L_ = float(np.linalg.norm(e0_ - s0_))
        ax_ = (e0_ - s0_) / L_
        u_ = np.cross(ax_, np.array([0.0, 1.0, 0.0]))
        u_ /= np.linalg.norm(u_)
        w2_ = np.cross(ax_, u_)
        bc_, br_ = ARM_BALL[i_]
        arm_k = [k for k in keep if max(tris[k][0]) < NV_PRE and all(int(dom[v]) in (3 + i_, 5 + i_) for v in tris[k][0])]
        T_ = np.array([V0[tris[k][0]] for k in arm_k])
        ts_ = np.linspace(US_T, US_T + US_IN, 6)
        NSG = 16
        phs = 2.0 * math.pi * np.arange(NSG) / NSG
        dirs = np.cos(phs)[:, None] * u_ + np.sin(phs)[:, None] * w2_
        secs = []  # (the whole sleeve's sections: centre and radius per side)
        for t in ts_:
            o_ = s0_ + ax_ * (t * L_)
            r_ = _ray_out(np.repeat(o_[None], NSG, 0), dirs, T_)
            ok_ = ~np.isnan(r_)
            r_ = np.interp(np.arange(NSG), np.arange(NSG)[ok_], r_[ok_], period=NSG)
            pts = o_ + dirs * r_[:, None]
            c_ = pts.mean(0)
            r_ = _ray_out(np.repeat(c_[None], NSG, 0), dirs, T_)
            ok_ = ~np.isnan(r_)
            secs.append((c_, np.interp(np.arange(NSG), np.arange(NSG)[ok_], r_[ok_], period=NSG)))
        rings = []
        for t in np.linspace(0.0, US_T, 8)[:-1]:  # (off the ball: its round, its centre, eased into the first section)
            k_ = t / US_T
            k_ = k_ * k_ * (3.0 - 2.0 * k_)
            rings.append((bc_ + (secs[0][0] - ax_ * (US_T * L_) - bc_) * k_ + ax_ * (t * L_), br_ * (1.0 - k_) + (secs[0][1] - 0.001) * k_))
        for j, (c_, r_) in enumerate(secs):
            rings.append((c_, r_ - (0.001, 0.002, 0.002, 0.002, 0.004, 0.008)[j]))
        # the torn root dropped; what's left of the sleeve over the loft laid onto it, and all of it on the arm's own bone
        tt_ = (V0 - s0_) @ ax_ / L_
        nk_ = len(keep)
        arm_s = set(arm_k)
        keep = [k for k in keep if not (k in arm_s and (tt_[tris[k][0]].min() < US_T - 0.08 or tt_[tris[k][0]].max() < US_T))]
        # (and its shreds that ran on to the waist and hips: the built torso is whole without them)
        keep = [k for k in keep if not (max(tris[k][0]) < NV_PRE and any(int(dom[v]) in (3 + i_, b_) for v in tris[k][0]) and any(int(dom[v]) in (0, 1, 2) for v in tris[k][0]))]
        nk_ -= len(keep)
        rt_ = np.array([(c_ - s0_) @ ax_ / L_ for c_, _ in rings])
        for v in sorted(set(v for k in keep if k in arm_s for v in tris[k][0])):
            for side_b in (1, 2, 3 + i_):
                W[v, b_] += W[v, side_b]
                W[v, side_b] = 0.0
            if tt_[v] < US_T:
                c_ = np.array([np.interp(tt_[v], rt_, [q[0][a] for q in rings]) for a in range(3)])
                q_ = V0[v] - c_
                q_ = q_ - ax_ * (q_ @ ax_)
                a_ = math.atan2(q_ @ w2_, q_ @ u_) / (2.0 * math.pi) * NSG
                r_ = np.interp(tt_[v], rt_, [np.interp(a_ % NSG, np.arange(NSG), q[1], period=NSG) for q in rings])
                V1[v] -= V0[v]
                V0[v] = c_ + q_ / max(np.linalg.norm(q_), 1e-6) * (r_ + 0.001)
                V1[v] += V0[v]
        # the elbow's point: the forearm's map, stretched along its bone, threw the back of the elbow out behind it in long fins;
        # whatever stands out past both bones there is drawn in onto a round of the sleeve's own girth
        fa_ = np.array(JT[i_][2]) - e0_
        fa_ /= np.linalg.norm(fa_)
        el_r = float(np.median(secs[0][1])) * 1.15
        nel_ = 0
        for v in sorted(set(v for k in keep if max(tris[k][0]) < NV_PRE for v in tris[k][0] if int(dom[v]) in (b_, 7 + i_))):
            q_ = V0[v] - e0_
            r_ = float(np.linalg.norm(q_))
            if q_ @ fa_ < 0.0 and q_ @ ax_ > -0.35 * L_ and r_ > el_r:
                on_ = e0_ + ax_ * min(0.0, float(q_ @ ax_))  # (the nearest point of the upper arm's bone)
                o2_ = V0[v] - on_
                l2_ = float(np.linalg.norm(o2_))
                if l2_ > el_r:
                    mv_ = o2_ * (el_r / l2_ - 1.0)
                    V0[v] += mv_
                    V1[v] += mv_
                    nel_ += 1
        print("CKB elbow %d: %d verts drawn in to %.3f m" % (i_, nel_, el_r))
        ub_ = NV
        uv0_ = [c_ + dirs[j] * r_[j] for c_, r_ in rings for j in range(NSG)]
        n_u = len(uv0_)
        V0 = np.vstack([V0, np.array(uv0_)])
        V1 = np.vstack([V1, np.array(uv0_)])
        wu_ = np.zeros((n_u, NB))
        wu_[:, b_] = 1.0
        W = np.vstack([W, wu_])
        dom = W.argmax(1)
        PW, PU, PV = [np.append(x_, np.zeros(n_u)) for x_ in (PW, PU, PV)]
        OLDPLATE = np.append(OLDPLATE, np.zeros(n_u, bool))
        CUFF = np.append(CUFF, np.zeros(n_u))
        NV = len(V0)
        for r_i in range(len(rings) - 1):
            for j in range(NSG):
                a, b = ub_ + r_i * NSG + j, ub_ + r_i * NSG + (j + 1) % NSG
                for vi in ((a, b, b + NSG), (a, b + NSG, a + NSG)):
                    p = V0[list(vi)]
                    n_ = np.cross(p[1] - p[0], p[2] - p[0]) * sgn
                    if n_.dot(p.mean(0) - 0.5 * (rings[r_i][0] + rings[r_i + 1][0])) < 0:
                        vi = (vi[0], vi[2], vi[1])
                    tris.append((list(vi), [gp, gp, gp]))  # (none culled: the arm swings, so any side may face the eye)
                    keep.append(len(tris) - 1)
        print("CKB upper sleeve %d: ball %.3f m, section %.3f..%.3f m, %d torn faces dropped" % (i_, br_, secs[0][1].min(), secs[0][1].max(), nk_))
    # THE THIGH FILLERS (the Developer 2026-11-01: "the leg is SEE THROUGH where it shouldn't be"; GPT: "the outer
    # hip-to-upper-thigh shells terminate too early, leaving the seat visible through wedge-shaped holes"): past the
    # chest the eye sees the thigh from midway to the knee, where the figure's (decimated) thigh had its outer side
    # only ~5 cm off the bone (~9 cm inside), a few long faces stepping in from the wide hip; the seat showed in the
    # notch. A smooth thigh lofted inside it (elliptical rings round its own centre line, fuller on the outer side,
    # tapering to the knee); wherever the figure's is thinner, this one shows.
    TF_T = (0.2, 0.45, 0.7, 0.95)
    TF_OUT = (0.118, 0.108, 0.094, 0.066)  # m: half widths, outside ...
    TF_IN = (0.09, 0.085, 0.075, 0.058)  # ... inside ...
    TF_UP = (0.08, 0.078, 0.07, 0.06)  # ... the top ...
    TF_DN = (0.075, 0.07, 0.062, 0.055)  # ... and under
    tf_k = 1.0 if MALE else 0.92
    for i_ in range(2):
        b_ = 11 + i_
        h_, kn_ = np.array(JT[i_][3]), np.array(JT[i_][4])
        L_ = float(np.linalg.norm(kn_ - h_))
        ax_ = (kn_ - h_) / L_
        ou_ = np.array([np.sign(h_[0]), 0.0, 0.0]) - ax_ * np.sign(h_[0]) * ax_[0]
        ou_ /= np.linalg.norm(ou_)
        up2_ = np.cross(ax_, ou_)
        if up2_[1] < 0.0:
            up2_ = -up2_
        m_ = np.array([int(dom[v]) == b_ for v in range(NV)])
        q_ = V0[m_] - h_
        tq_ = q_ @ ax_ / L_
        cs_ = []  # (its centre line: the middle of the figure's thigh, band by band, smoothed)
        for t in TF_T:
            mb = np.abs(tq_ - t) < 0.15
            uu, vv = q_[mb] @ ou_, q_[mb] @ up2_
            cs_.append((0.5 * (uu.max() + uu.min()), 0.5 * (vv.max() + vv.min())) if mb.sum() > 2 else (0.0, 0.0))
        cs_ = np.array(cs_)
        NSG, rts = 14, np.arange(TF_T[0], TF_T[-1] + 1e-6, 0.075)
        fb_ = NV
        fv_ = []
        for t in rts:
            cu, cv = np.interp(t, TF_T, cs_[:, 0]), np.interp(t, TF_T, cs_[:, 1])
            ao, ai = np.interp(t, TF_T, TF_OUT) * tf_k, np.interp(t, TF_T, TF_IN) * tf_k
            bu, bd = np.interp(t, TF_T, TF_UP) * tf_k, np.interp(t, TF_T, TF_DN) * tf_k
            for s_i in range(NSG):
                ph = 2.0 * math.pi * s_i / NSG
                cx, cy = math.cos(ph), math.sin(ph)
                fv_.append(h_ + ax_ * (t * L_) + ou_ * (cu + cx * (ao if cx > 0 else ai)) + up2_ * (cv + cy * (bu if cy > 0 else bd)))
        ft_ = []
        for r_i in range(len(rts) - 1):
            for s_i in range(NSG):
                a = fb_ + r_i * NSG + s_i
                b = fb_ + r_i * NSG + (s_i + 1) % NSG
                ft_ += [(a, b, b + NSG), (a, b + NSG, a + NSG)]
        n_f = len(fv_)
        V0 = np.vstack([V0, np.array(fv_)])
        V1 = np.vstack([V1, np.array(fv_)])
        wf_ = np.zeros((n_f, NB))
        wf_[:, b_] = 1.0
        W = np.vstack([W, wf_])
        dom = W.argmax(1)
        PW, PU, PV = [np.append(x_, np.zeros(n_f)) for x_ in (PW, PU, PV)]
        OLDPLATE = np.append(OLDPLATE, np.zeros(n_f, bool))
        CUFF = np.append(CUFF, np.zeros(n_f))
        NV = len(V0)
        nf_c = 0
        for vi in ft_:
            p = V0[list(vi)]
            n_ = np.cross(p[1] - p[0], p[2] - p[0]) * sgn
            cen_ = p.mean(0)
            if n_.dot(cen_ - (h_ + ax_ * ((cen_ - h_) @ ax_))) < 0:
                vi = (vi[0], vi[2], vi[1])
            if _faces_eye(V0, vi) > TORSO_CULL:
                nf_c += 1
                continue
            tris.append((list(vi), [gp, gp, gp]))
            keep.append(len(tris) - 1)
        print("CKB thigh filler %d: %d rings x %d, %d faces culled; centre line %s" % (b_, len(rts), NSG, nf_c, np.round(cs_, 3).tolist()))
# THE KNEE PLATES AND WRIST CUFFS (the Developer 2026-11-01: "add more detail to the suit, its all a bit bland now";
# "try the knee plates and wrist cuffs first"; "they should fit tightly"; "a better look and texture per the
# reference"): the hardsuit reference's grey armour, built shells fitted to the suit (ARM: vertex alpha, the shader's
# grey; uv2: across and along the piece, the shader's bevelled edge and seam). Each point of a piece sits a few mm off
# the suit's own surface (a ray out from the limb's axis to the outermost suit face there, smoothed), and a wall at its
# rim runs down onto the suit: seated, no gap under it. A knee plate: a rounded shield over the kneecap, up the thigh
# and down the shin round the bend, a low dome on the cap. A wrist cuff: a band round each forearm short of the glove.
ARM_V = []
ARM_UV = []
KP_UP, KP_DN = 0.075, 0.055  # m: the knee plate up the thigh, down the shin (GPT pass 2: a compact patella guard) ...
KP_TH = math.radians(72.0)  # ... round the knee each side of its front (at its widest) ...
KP_FLAT = 0.6  # its front face flattened toward a plane (0 the suit's own curve)
KP_CHAMFER = (0.35, 0.18)  # its corners clipped (of its width): the top's, the bottom's (squarer, GPT pass 4)
ARM_GAP = 0.0025  # m: a piece's thickness off the suit
WC_T = (0.84, 0.965)  # the wrist cuff along the forearm (0 the elbow, 1 the wrist)
ak_ = 1.0 if MALE else 0.92


def _surf(bones):  # (the suit's kept faces on these bones, rest pose: what the pieces fit to)
    T_ = [V0[tris[k][0]] for k in keep if all(int(dom[v]) in bones for v in tris[k][0])]
    return np.array(T_)


def _fill_smooth(R, passes=3):  # (misses from their row; then eased, never in below the suit)
    R = R.copy()
    for r in range(R.shape[0]):
        if np.isnan(R[r]).all():
            R[r] = np.nanmedian(R)
        R[r] = np.where(np.isnan(R[r]), np.nanmedian(R[r]), R[r])
    S = R.copy()
    for _ in range(passes):
        P = np.pad(S, 1, mode="edge")
        S = (P[1:-1, 1:-1] * 4 + P[:-2, 1:-1] + P[2:, 1:-1] + P[1:-1, :-2] + P[1:-1, 2:]) / 8.0
        S = np.maximum(S, R)
    return S, R


def _skin_like(P_, bones, k=6):  # (a piece's weights: the suit's under it, inverse-distance from its nearest verts)
    cand = np.array([v for v in range(NV) if int(dom[v]) in bones and v not in ARM_SET])
    out_ = []
    for p in P_:
        d_ = np.linalg.norm(V0[cand] - p, axis=1)
        nb = np.argsort(d_)[:k]
        wk = 1.0 / np.maximum(d_[nb], 0.004) ** 2
        w_ = (W[cand[nb]] * wk[:, None]).sum(0) / wk.sum()
        out_.append(w_ / w_.sum())
    return out_


ARM_SET = set()


def _arm_add(av_, groups_, wts_, uv_):  # (groups_: (faces, the point each faces away from))
    global V0, V1, W, dom, PW, PU, PV, OLDPLATE, CUFF, NV
    b0_ = NV
    n_a = len(av_)
    V0 = np.vstack([V0, np.array(av_)])
    V1 = np.vstack([V1, np.array(av_)])
    W = np.vstack([W, np.array(wts_)])
    dom = W.argmax(1)
    PW = np.append(PW, np.zeros(n_a))
    PU = np.append(PU, np.array([u for u, _ in uv_]))
    PV = np.append(PV, np.array([v for _, v in uv_]))
    OLDPLATE = np.append(OLDPLATE, np.zeros(n_a, bool))
    CUFF = np.append(CUFF, np.zeros(n_a))
    NV = len(V0)
    ARM_V.extend(range(b0_, NV))
    ARM_SET.update(range(b0_, NV))
    nc_ = 0
    for vi, centre_fn in [(f_, fn_) for at_, fn_ in groups_ for f_ in at_]:
        vi = tuple(b0_ + x for x in vi)
        p = V0[list(vi)]
        n_ = np.cross(p[1] - p[0], p[2] - p[0]) * sgn
        if np.linalg.norm(n_) < 1e-14:
            continue
        if n_.dot(p.mean(0) - centre_fn(p.mean(0))) < 0:
            vi = (vi[0], vi[2], vi[1])
        if _faces_eye(V0, vi) > TORSO_CULL:
            nc_ += 1
            continue
        tris.append((list(vi), [gp, gp, gp]))
        keep.append(len(tris) - 1)
    return nc_


def _grid_tris(nr, nc, base=0):
    t_ = []
    for r in range(nr - 1):
        for c in range(nc - 1):
            a = base + r * nc + c
            t_ += [(a, a + 1, a + nc + 1), (a, a + nc + 1, a + nc)]
    return t_


def _rim_walls(nr, nc, nn_):  # (the outer grid's border down to its copy at nn_ on, the suit)
    wt_ = []
    border = [(0, c) for c in range(nc)] + [(r, nc - 1) for r in range(1, nr)] + \
        [(nr - 1, c) for c in range(nc - 2, -1, -1)] + [(r, 0) for r in range(nr - 2, 0, -1)]
    for k in range(len(border)):
        a = border[k][0] * nc + border[k][1]
        b = border[(k + 1) % len(border)][0] * nc + border[(k + 1) % len(border)][1]
        wt_ += [(a, b, nn_ + b), (a, nn_ + b, nn_ + a)]
    return wt_


for i_ in range(2):
    h_, kn_, an_ = [np.array(JT[i_][j]) for j in (3, 4, 5)]
    a_ = (kn_ - h_) / np.linalg.norm(kn_ - h_)  # (down the thigh)
    s_ = (an_ - kn_) / np.linalg.norm(an_ - kn_)  # (down the shin)
    fd_ = a_ - s_  # (the knee's front: out of the bend)
    fd_ /= np.linalg.norm(fd_)
    hg_ = np.cross(a_, s_)
    hg_ /= np.linalg.norm(hg_)  # (the hinge, across the knee)
    T_ = _surf((11 + i_, 13 + i_))
    NVv, NTh = 15, 19
    O_, D_, F_ = [], [], []
    for r in range(NVv):
        v = -1.0 + 2.0 * r / (NVv - 1)
        k_ = 0.5 + 0.5 * math.sin(0.5 * math.pi * max(-1.0, min(1.0, v / 0.5)))  # (the thigh's line into the shin's)
        ax_ = a_ * (1.0 - k_) + s_ * k_  # (down the leg)
        ax_ /= np.linalg.norm(ax_)
        f_ = fd_ - ax_ * fd_.dot(ax_)
        f_ /= np.linalg.norm(f_)
        sp_ = kn_ + (a_ * v * KP_UP * ak_ if v < 0 else s_ * v * KP_DN * ak_)
        thm = KP_TH * (1.0 - KP_CHAMFER[v > 0] * max(0.0, (abs(v) - 0.55) / 0.45))  # (a guard with clipped corners)
        for c in range(NTh):
            u = -1.0 + 2.0 * c / (NTh - 1)
            th = u * thm
            O_.append(sp_)
            D_.append(math.cos(th) * f_ + math.sin(th) * hg_)
            F_.append((u, v))
    O_, D_ = np.array(O_), np.array(D_)
    Rk_ = _ray_out(O_, D_, T_).reshape(NVv, NTh)
    Rs, Rh = _fill_smooth(Rk_)
    for r in range(NVv - 4, NVv):  # (its lower rim levelled: the shin's notch eased out across it, GPT pass 4)
        row = Rs[r].copy()
        for _ in range(6):
            row[1:-1] = 0.25 * row[:-2] + 0.5 * row[1:-1] + 0.25 * row[2:]
        Rs[r] = np.maximum(row, Rs[r] - 0.0015)
    av_, wts_, uv_ = [], [], []
    for wall in (0, 1):
        for j in range(len(O_)):
            u, v = F_[j]
            rr, cc = divmod(j, NTh)
            r_ = Rs[rr, cc] + ARM_GAP if wall == 0 else Rh[rr, cc] - 0.003
            p_ = O_[j] + D_[j] * r_
            if wall == 0:  # (the front face flattened: lifted out toward its middle's plane, the rim still on the suit)
                fr_ = D_[rr * NTh + NTh // 2]
                lift = (Rs[rr, NTh // 2] + ARM_GAP) - (p_ - O_[j]) @ fr_
                p_ = p_ + fr_ * max(0.0, lift) * KP_FLAT * (1.0 - abs(u) ** 4)
            av_.append(p_)
            w_ = np.zeros(NB)
            ks_ = float(np.clip((v + 0.35) / 0.5, 0.0, 1.0))  # (strapped to the shin; its top follows the thigh)
            w_[11 + i_], w_[13 + i_] = 1.0 - ks_, ks_
            wts_.append(w_)
            uv_.append((0.5 + 0.5 * u, 0.5 + 0.5 * v) if wall == 0 else (0.0, 0.0))  # (the wall: the edge's dark)
    nn_ = NVv * NTh
    at_ = _grid_tris(NVv, NTh)
    wt_ = _rim_walls(NVv, NTh, nn_)

    def _kc(p, kn_=kn_, a_=a_, s_=s_):  # (outward: away from the leg's line through the knee)
        d_ = p - kn_
        ax_ = -a_ if d_ @ -a_ > 0 else s_
        return kn_ + ax_ * (d_ @ ax_)

    pm_ = kn_ + fd_ * float(np.median(Rs))
    wts_ = _skin_like(av_, (0, 11 + i_, 13 + i_))  # (it rides the suit as the knee bends to the pedals)
    nc_ = _arm_add(av_, [(at_, _kc), (wt_, lambda p, pm_=pm_: pm_)], wts_, uv_)
    print("CKB knee plate %d: off the suit %.3f..%.3f m from the axis, %d faces culled" % (i_, Rh.min(), Rh.max(), nc_))

for i_ in range(2):
    el_, wr_ = np.array(JT[i_][1]), np.array(JT[i_][2])
    L_ = float(np.linalg.norm(wr_ - el_))
    ax_ = (wr_ - el_) / L_
    u_ = np.cross(ax_, np.array([0.0, 1.0, 0.0]))
    u_ /= np.linalg.norm(u_)
    w2_ = np.cross(ax_, u_)
    T_ = _surf((7 + i_, 9 + i_))
    NSG = 10  # (a close polygonal band, GPT pass 2)
    ds_ = np.linspace(WC_T[0], WC_T[1], 5) * L_
    O_, D_ = [], []
    for d_ in ds_:
        for s_i in range(NSG + 1):
            ph = 2.0 * math.pi * s_i / NSG
            O_.append(el_ + ax_ * d_)
            D_.append(math.cos(ph) * u_ + math.sin(ph) * w2_)
    O_, D_ = np.array(O_), np.array(D_)
    Rraw = _ray_out(O_, D_, T_).reshape(len(ds_), NSG + 1)
    # (and the suit's own verts in each sector: a sleeve point between two rays never pokes through the band)
    m_ = np.array([int(dom[v]) in (7 + i_, 9 + i_) and v not in ARM_SET for v in range(NV)])
    q_ = V0[m_] - el_
    dq_ = q_ @ ax_
    rq_ = q_ - np.outer(dq_, ax_)
    phq = np.arctan2(rq_ @ w2_, rq_ @ u_) % (2.0 * math.pi)
    rr_ = np.linalg.norm(rq_, axis=1)
    inb = (dq_ > ds_[0] - 0.008) & (dq_ < ds_[-1] + 0.004)
    for s_i in range(NSG + 1):
        dphi = np.abs((phq - 2.0 * math.pi * s_i / NSG + math.pi) % (2.0 * math.pi) - math.pi)
        sec = inb & (dphi < 1.5 * math.pi / NSG)
        if sec.any():
            Rraw[:, s_i] = np.fmax(Rraw[:, s_i], rr_[sec].max())
    Rs, Rh = _fill_smooth(Rraw)
    for r in range(Rs.shape[0]):  # (its rings eased round: no scallops off single sleeve verts, GPT pass 4)
        ring = Rs[r, :-1].copy()
        for _ in range(4):
            ring = 0.25 * np.roll(ring, 1) + 0.5 * ring + 0.25 * np.roll(ring, -1)
        Rs[r, :-1] = np.maximum(ring, Rs[r, :-1] - 0.0015)
    Rs[:, -1] = Rs[:, 0]
    Rh[:, -1] = Rh[:, 0]
    # (the band: the same girth along its length, the suit's widest there: a clean cylinder-ish ring, not a sock)
    Rs = np.maximum(Rs, np.median(Rs, 0, keepdims=True))  # (one even band along its length, no flare)
    av_, wts_, uv_ = [], [], []
    nr_ = len(ds_)
    for wall in (0, 1):
        for j in range(len(O_)):
            rr, cc = divmod(j, NSG + 1)
            bev = 0.0018 if rr in (0, nr_ - 1) else 0.0
            r_ = Rs[rr, cc] + ARM_GAP + 0.0015 - bev if wall == 0 else Rh[rr, cc] - 0.003
            av_.append(O_[j] + D_[j] * r_)
            w_ = np.zeros(NB)
            w_[7 + i_] = 1.0
            wts_.append(w_)
            uv_.append((0.5, rr / (nr_ - 1)) if wall == 0 else (0.0, 0.0))  # (round the band: no edge)
    nn_ = nr_ * (NSG + 1)
    at_ = _grid_tris(nr_, NSG + 1)
    wt_ = []
    for rr in (0, nr_ - 1):  # (the ends' walls, down onto the sleeve)
        for cc in range(NSG):
            a, b = rr * (NSG + 1) + cc, rr * (NSG + 1) + cc + 1
            wt_ += [(a, b, nn_ + b), (a, nn_ + b, nn_ + a)]
    mid_ = el_ + ax_ * float(ds_.mean())
    wts_ = _skin_like(av_, (5 + i_, 7 + i_, 9 + i_))
    nc_ = _arm_add(av_, [(at_, lambda p, el_=el_, ax_=ax_: el_ + ax_ * ((p - el_) @ ax_)), (wt_, lambda p, m_=mid_: m_)], wts_, uv_)
    print("CKB wrist cuff %d: suit %.3f..%.3f m from the axis (%d misses), %d faces culled" % (i_, np.nanmin(Rraw), np.nanmax(Rraw), int(np.isnan(Rraw).sum()), nc_))
N0 = vnormals(V0)
N1 = vnormals(V1)
# (a check: the torso's normals point out from its axis, the chest's forward)
tor = np.array([int(dom[v]) in (1, 2) and V0[v, 1] > -0.75 and V0[v, 1] < -0.3 for v in range(NV)]) & (np.linalg.norm(N0, axis=1) > 0.5)
ax = V0[tor] - np.array([0.0, 0.0, 0.1])
ax[:, 1] = 0.0
print("CKB torso normals pointing out: %.1f%% of %d; chest front facing forward: %.1f%%" % (
    100.0 * (np.einsum("ij,ij->i", N0[tor], ax) > 0).mean(), tor.sum(),
    100.0 * (N0[tor & (V0[:, 2] < -0.02)][:, 2] < 0).mean()))

# the stray triangles dropped (the Developer 2026-11-01: "check the thighs, they still have see through areas"): the
# eye's cull left a few lone triangles on the thighs' outer sides (a corner that no other kept face shares), thin
# dark fins out past the leg's outline; pass by pass, a leg or hip face with such a corner goes
for _ in range(3):
    vc_ = np.zeros(NV, int)
    for k in keep:
        for v in tris[k][0]:
            vc_[v] += 1
    nk_ = len(keep)
    keep = [k for k in keep if not (all(int(dom[v]) in (0, 11, 12, 13, 14) for v in tris[k][0]) and min(vc_[v] for v in tris[k][0]) == 1)]
    print("CKB stray leg faces dropped: %d" % (nk_ - len(keep)))
# --- the export: one vertex per (vertex, uv) ---
remap = {}
# the upper torso (the shader's lift: its near-black throat panel and pale yoke toned to the suit's navy and armour grey)
UP = np.array([1.0 if (int(dom[v]) in (1, 2, 3, 4) and V0[v, 1] > -0.75) or (V0[v, 1] > -0.45 and abs(V0[v, 0]) < 0.28) or OLDPLATE[v] else 0.0 for v in range(NV)])
oc2, ouv2, oc3, oc4 = [], [], [], []
ARM = np.zeros(NV)
ARM[ARM_V] = 1.0
ARM[GAITER_V] = 1.0
oc = []
ov, on, on1, obd, ouv, ob_, ow, oi = [], [], [], [], [], [], [], []
for k in keep:
    vi, lo = tris[k]
    order = [0, 1, 2] if sgn < 0 else [0, 2, 1]  # (Godot's front faces wind clockwise)
    for j in order:
        v = vi[j]
        uv = lo[j]
        key = (v, round(uv[0], 5), round(uv[1], 5))
        if key not in remap:
            remap[key] = len(ov)
            ov.append(V0[v])
            on.append(N0[v])
            on1.append(N1[v])
            obd.append(V1[v] - V0[v])
            ouv.append((uv[0], 1.0 - uv[1]))
            oc.append(UP[v])
            oc2.append(PW[v])
            oc3.append(CUFF[v])
            oc4.append(ARM[v])
            ouv2.append((PU[v], PV[v]))
            top = np.argsort(-W[v])[:4]
            ww = W[v][top]
            ww = ww / max(ww.sum(), 1e-9)
            ob_.extend(int(b) for b in top)
            ow.extend(float(x) for x in ww)
        oi.append(remap[key])
R4 = lambda a, n=5: [round(float(x), n) for x in np.asarray(a).reshape(-1)]
out = {"sex": SEX, "v": R4(ov), "n": R4(on, 4), "uv": R4(ouv), "b": ob_, "w": R4(ow, 4), "i": oi, "c": R4(oc, 2), "c2": R4(oc2, 3), "c3": R4(oc3, 3), "c4": R4(oc4, 1), "uv2": R4(ouv2, 3), "rest": REST["frames"]}
if not MALE:
    out["bd"] = R4(obd)
    out["n1"] = R4(on1, 4)
json.dump(out, open(OUT, "w"), separators=(",", ":"))
lo_ = np.array(ov).min(0)
hi_ = np.array(ov).max(0)
print("CKB wrote %s: %d verts, %d tris; bbox %s .. %s" % (OUT, len(ov), len(oi) // 3, np.round(lo_, 3), np.round(hi_, 3)))
