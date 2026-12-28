"""The PILOT HARDSUIT repaint of the skinned pilot body (PilotFigure outfit "hardsuit"). docs/pilot_skinned.md, "The hardsuit".

blender -b --python tools/blender/hardsuit_tex.py -- <female|male> [out_dir]

A repaint, not a remodel: the mesh, its UVs, rig, skin and clips (assets/pilots/rigged/gel_<sex>.glb, from
tools/blender/meshy_rig_pilot.py) are read, never written. Two new textures for the same UVs:
  <out_dir>/hardsuit_<sex>.png       the albedo: the navy bodysuit (no chest plate), grey-blue knee, elbow and
                                      shin armour and spine plates with the back hardpoint, light grey shoulder plates and
                                      segmented high collar, dark knee plates with the small round red light,
                                      black gloves and boots (the gel suit's own panel lines kept faintly as
                                      shading detail);
  <out_dir>/hardsuit_<sex>_mask.png  R the piping (the TRIM lines down the torso, arms and legs; the game tints
                                      it by the look's trim colour), G the shoulder plates (0 off them; on them
                                      0.1 + 0.9 u, u running across the plate from the shoulder outward: the
                                      rank bars), B the gloss (off the plates) or, on the plates, v (front to
                                      back: KENSEI's mark).
Every texel is placed on the body by a map of the mesh's own rest pose (its UV triangles rasterised, each
texel's position, normal and skin weights interpolated, bled out past the islands), so the paint is
continuous across UV seams and follows the body; the regions come from the skeleton's joints.
Design: docs/gpt/images/v1-hardsuit-design-sheet-20261019084130.png, v1-hardsuit-male-sheet-20261019085008.png.
Env: TEX (1024: the gel atlas's own size), DEBUG=1 (the albedo painted by region, for calibration).
"""
import bpy, sys, os, math
import numpy as np
from mathutils import Vector

a = sys.argv[sys.argv.index("--") + 1:]
SEX = a[0]
ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
OUT = os.path.abspath(a[1]) if len(a) > 1 else os.path.join(ROOT, "assets", "pilots", "rigged")
SRC = os.path.join(ROOT, "assets", "pilots", "rigged", "gel_%s.glb" % SEX)
TEX = int(os.environ.get("TEX", "1024"))
DEBUG = os.environ.get("DEBUG", "") == "1"
MALE = SEX == "male"

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=SRC)
ob = bpy.data.objects[SEX]
arm = ob.parent
me = ob.data
mw = ob.matrix_world
nw = mw.to_3x3().inverted().transposed()
J = {b.name: arm.matrix_world @ b.head_local for b in arm.data.bones}  # joints, m, Z up, facing -Y

# ---------------------------------------------------------------- the rest-pose map
groups = [g.name for g in ob.vertex_groups]
NG = len(groups)
NV = len(me.vertices)
VP = np.array([(mw @ v.co)[:] for v in me.vertices], dtype=np.float32)
VN = np.array([(nw @ v.normal).normalized()[:] for v in me.vertices], dtype=np.float32)
VW = np.zeros((NV, NG), dtype=np.float32)
for v in me.vertices:
    for g in v.groups:
        VW[v.index, g.group] = g.weight
VW /= np.maximum(VW.sum(1, keepdims=True), 1e-6)
VA = np.concatenate([VP, VN, VW], 1)
NA = VA.shape[1]
me.calc_loop_triangles()
uvd = me.uv_layers.active.data
ATT = np.full((TEX, TEX, NA), np.nan, dtype=np.float32)
FID = np.full((TEX, TEX), -1, dtype=np.int32)  # each texel's triangle (per-face regions: the shoulder plates)
area3 = 0.0
areauv = 0.0
for t in me.loop_triangles:
    U = [uvd[li].uv for li in t.loops]
    ux = np.array([u.x * TEX for u in U])
    uy = np.array([u.y * TEX for u in U])
    vi = list(t.vertices)
    P = VP[vi]
    area3 += 0.5 * float(np.linalg.norm(np.cross(P[1] - P[0], P[2] - P[0])))
    d = (uy[1] - uy[2]) * (ux[0] - ux[2]) + (ux[2] - ux[1]) * (uy[0] - uy[2])
    areauv += 0.5 * abs(d)
    if abs(d) < 1e-9:
        continue
    x0, x1 = int(max(0, np.floor(ux.min()))), int(min(TEX - 1, np.ceil(ux.max())))
    y0, y1 = int(max(0, np.floor(uy.min()))), int(min(TEX - 1, np.ceil(uy.max())))
    if x1 < x0 or y1 < y0:
        continue
    gx, gy = np.meshgrid(np.arange(x0, x1 + 1) + 0.5, np.arange(y0, y1 + 1) + 0.5)
    l0 = ((uy[1] - uy[2]) * (gx - ux[2]) + (ux[2] - ux[1]) * (gy - uy[2])) / d
    l1 = ((uy[2] - uy[0]) * (gx - ux[2]) + (ux[0] - ux[2]) * (gy - uy[2])) / d
    l2 = 1.0 - l0 - l1
    inside = (l0 >= -0.01) & (l1 >= -0.01) & (l2 >= -0.01)
    if not inside.any():
        continue
    A = VA[vi]
    att = l0[..., None] * A[0] + l1[..., None] * A[1] + l2[..., None] * A[2]
    sub = ATT[y0:y1 + 1, x0:x1 + 1]
    sub[inside] = att[inside]
    FID[y0:y1 + 1, x0:x1 + 1][inside] = t.index
ISL = ~np.isnan(ATT[:, :, 0])  # (inside a UV island)
for _ in range(24):  # bleed past the islands (filtering and mips at the seams)
    miss = np.isnan(ATT[:, :, 0])
    if not miss.any():
        break
    for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1)):
        sh = np.roll(ATT, (dy, dx), axis=(0, 1))
        fill = miss & ~np.isnan(sh[:, :, 0])
        ATT[fill] = sh[fill]
        FID[fill] = np.roll(FID, (dy, dx), axis=(0, 1))[fill]
        miss = np.isnan(ATT[:, :, 0])
ATT = np.nan_to_num(ATT)
X, Y, Z = ATT[:, :, 0], ATT[:, :, 1], ATT[:, :, 2]
N = ATT[:, :, 3:6]
N = N / np.maximum(np.linalg.norm(N, axis=2, keepdims=True), 1e-6)
W = {g: ATT[:, :, 6 + i] for i, g in enumerate(groups)}
TEXEL_M = math.sqrt(area3 / max(areauv, 1e-9))  # m a texel, on average
print("HARDSUIT %s: %d tris, %.2f mm a texel (mean), %d%% of the atlas used" % (SEX, len(me.loop_triangles), TEXEL_M * 1000, int(100 * ISL.mean())))


def w(*names):
    s = np.zeros((TEX, TEX), dtype=np.float32)
    for n in names:
        if n in W:
            s += W[n]
    return s


def sstep(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def jv(n):
    return np.array(J[n][:], dtype=np.float32)


def seg_frame(p0, p1, P):
    """Each texel's place about the limb segment p0 -> p1: t along it (0..1, unclamped), the radial
    vector from the axis (3) and its length."""
    d = p1 - p0
    L = float(np.linalg.norm(d))
    dn = d / L
    rel = P - p0
    t = (rel @ dn) / L
    radial = rel - (t * L)[..., None] * dn
    return t, radial, np.linalg.norm(radial, axis=-1), dn


P = np.stack([X, Y, Z], 2)
side = np.where(X >= 0, 1.0, -1.0).astype(np.float32)  # +X: the figure's left
AX = np.abs(X)
orig = None
for m in me.materials:
    for n in m.node_tree.nodes:
        if n.type == "TEX_IMAGE":
            im = n.image
            if tuple(im.size) != (TEX, TEX):
                im.scale(TEX, TEX)
            orig = np.array(im.pixels[:], dtype=np.float32).reshape(TEX, TEX, 4)[:, :, :3]
lum = orig.mean(2)
mx_, mn_ = orig.max(2), orig.min(2)
sat = np.where(mx_ > 1e-3, (mx_ - mn_) / np.maximum(mx_, 1e-3), 0.0)
magenta = (orig[:, :, 0] > 0.35) & (orig[:, :, 2] > 0.3) & (orig[:, :, 1] < 0.6 * orig[:, :, 0])
# the gel chest panel (the gel suit's own mask, R): the bust / pecs, never a plate
gm = bpy.data.images.load(os.path.join(ROOT, "assets", "pilots", "rigged", "gel_%s_gel.png" % SEX))
if tuple(gm.size) != (TEX, TEX):
    gm.scale(TEX, TEX)
gel = np.array(gm.pixels[:], dtype=np.float32).reshape(TEX, TEX, 4)[:, :, 0] > 0.3

# ---------------------------------------------------------------- the regions
# the limbs: each texel's own side's joints
def side_j(nm):
    L, R = jv("Left" + nm), jv("Right" + nm)
    return np.where((side > 0)[..., None], L, R)


sh_j, el_j, wr_j = side_j("Arm"), side_j("ForeArm"), side_j("Hand")
hip_j, kn_j, an_j = side_j("UpLeg"), side_j("Leg"), side_j("Foot")
neck_j, spine_j = jv("neck"), jv("Spine")
w_hand = w("LeftHand", "RightHand")
w_arm = w("LeftArm", "RightArm", "LeftForeArm", "RightForeArm") + w_hand
w_leg = w("LeftUpLeg", "RightUpLeg", "LeftLeg", "RightLeg")
w_foot = w("LeftFoot", "RightFoot", "LeftToeBase", "RightToeBase")
w_shin = w("LeftLeg", "RightLeg")
w_head = w("neck", "Head", "head_end", "headfront")

# the upper arm's axis (shoulder -> elbow): t from the shoulder joint, r off the axis
def per_side_seg(j0, j1):
    out_t = np.zeros((TEX, TEX), np.float32)
    out_r = np.zeros((TEX, TEX), np.float32)
    out_rad = np.zeros((TEX, TEX, 3), np.float32)
    dirs = {}
    for s, pre in ((1.0, "Left"), (-1.0, "Right")):
        t, rad, r, dn = seg_frame(jv(pre + j0), jv(pre + j1), P)
        k = side == s
        out_t[k], out_r[k], out_rad[k] = t[k], r[k], rad[k]
        dirs[s] = dn
    return out_t, out_r, out_rad, dirs


ua_t, ua_r, ua_rad, ua_dir = per_side_seg("Arm", "ForeArm")
fa_t, fa_r, fa_rad, fa_dir = per_side_seg("ForeArm", "Hand")
th_t, th_r, th_rad, th_dir = per_side_seg("UpLeg", "Leg")
sn_t, sn_r, sn_rad, sn_dir = per_side_seg("Leg", "Foot")

SH_Z = float((J["LeftArm"].z + J["RightArm"].z) / 2)
SH_X = float((J["LeftArm"].x - J["RightArm"].x) / 2)
NECK_Z = float(J["neck"].z)
KNEE_Z = float((J["LeftLeg"].z + J["RightLeg"].z) / 2)
ANKLE_Z = float((J["LeftFoot"].z + J["RightFoot"].z) / 2)
TOP_Z = float(Z.max())
print("HARDSUIT joints: shoulder z %.3f x %.3f, neck %.3f, knee %.3f, ankle %.3f, top %.3f" % (SH_Z, SH_X, NECK_Z, KNEE_Z, ANKLE_Z, TOP_Z))

# the shoulder plates (the pointed pauldrons): over the shoulder joint, standing off the upper arm
# (the arm's own sleeve is within ~5 cm of its axis), from the yoke out past the joint
r_neck = np.hypot(X - neck_j[0], Y - neck_j[1])
pl_lo = SH_Z - (0.075 if MALE else 0.07)
PLATE_DOWN = -0.3  # a plate face's normal z: turned further down than this is its underside
# Decided per TRIANGLE (its centre, its skin weights), not per texel, so each plate is a set of the
# mesh's own faces with clean edges along them: no speckle where a texel test flickers.
TRI = np.array([list(t.vertices) for t in me.loop_triangles], dtype=np.int64)
TC = VP[TRI].mean(1)
TW = VW[TRI].mean(1)
TUV = np.array([[sum(uvd[li].uv[k] for li in t.loops) / 3.0 for k in (0, 1)] for t in me.loop_triangles], dtype=np.float32)
gi = {g: i for i, g in enumerate(groups)}
t_side = np.where(TC[:, 0] >= 0, 1.0, -1.0)
t_t = np.zeros(len(TC), np.float32)
t_r = np.zeros(len(TC), np.float32)
for s_, pre in ((1.0, "Left"), (-1.0, "Right")):
    tt, _, rr, _ = seg_frame(jv(pre + "Arm"), jv(pre + "ForeArm"), TC)
    k = t_side == s_
    t_t[k], t_r[k] = tt[k], rr[k]
t_gel = gel[np.clip((TUV[:, 1] * TEX).astype(int), 0, TEX - 1), np.clip((TUV[:, 0] * TEX).astype(int), 0, TEX - 1)]
t_hand = TW[:, gi["LeftHand"]] + TW[:, gi["RightHand"]]
t_rn = np.hypot(TC[:, 0] - neck_j[0], TC[:, 1] - neck_j[1])
t_plate = (TC[:, 2] > pl_lo) & (np.abs(TC[:, 0]) > SH_X - 0.045) & (t_t < 0.42) & ((t_r > (0.06 if MALE else 0.052)) | (TC[:, 2] > SH_Z + 0.015))
t_plate &= (t_hand < 0.2) & ~t_gel & ~(t_rn < (0.085 if MALE else 0.075))
# (not its underside: faces turned down are the plate's inner rim over the arm, where its outline went
# ragged; they stay the suit, so the plate's edge is the fold of the mesh itself)
TN = np.cross(VP[TRI[:, 1]] - VP[TRI[:, 0]], VP[TRI[:, 2]] - VP[TRI[:, 0]])
TN /= np.maximum(np.linalg.norm(TN, axis=1, keepdims=True), 1e-12)
TN *= np.sign(np.sum(TN * VN[TRI].mean(1), axis=1, keepdims=True) + 1e-12)  # (wound as the vertex normals)
t_plate &= TN[:, 2] > PLATE_DOWN
# smoothed over the faces' neighbours (welded by position: glTF split the mesh at its UV seams): a face
# with two or three neighbours the other way goes their way, so the outline runs clean
key = {}
VK = [key.setdefault(tuple(np.round(p * 1e5).astype(np.int64)), len(key)) for p in VP]
emap = {}
for ti, tri in enumerate(TRI):
    for a_, b_ in ((0, 1), (1, 2), (2, 0)):
        ka, kb = VK[tri[a_]], VK[tri[b_]]
        emap.setdefault((min(ka, kb), max(ka, kb)), []).append(ti)
NB = [[] for _ in TRI]
for ts in emap.values():
    for x_ in ts:
        NB[x_] += [y_ for y_ in ts if y_ != x_]
for _ in range(3):
    nxt = t_plate.copy()
    for ti, nb in enumerate(NB):
        if len(nb) >= 2:
            other = sum(1 for y_ in nb if t_plate[y_] != t_plate[ti])
            if other >= 2:
                nxt[ti] = not t_plate[ti]
    t_plate = nxt
plate = (FID >= 0) & t_plate[np.maximum(FID, 0)]
print("HARDSUIT %s: %d of %d triangles in the shoulder plates" % (SEX, int(t_plate.sum()), len(TRI)))


def box(a, r):
    """A (2r+1)^2 box mean in texel space (the islands are bled, so it reads across their edges)."""
    acc = np.zeros_like(a, dtype=np.float32)
    for dy in range(-r, r + 1):
        for dx in range(-r, r + 1):
            acc += np.roll(a, (dy, dx), axis=(0, 1))
    return acc / float((2 * r + 1) ** 2)


def clean(m, r=2, n=2):
    """A region's mask cleaned: specks dropped and pin holes filled (a (2r+1)^2 majority, n times), so
    its edge runs smooth rather than ragged where the geometric tests flicker texel to texel."""
    for _ in range(n):
        m = box(m.astype(np.float32), r) > 0.5
    return m


plate = clean(plate, 3, 2)  # (the faces' zigzag outline rounded off into a smooth edge)
# the collar: round the neck, over the top of the chest and back (the gel suit's neckline ring)
collar = (Z > NECK_Z - (0.04 if MALE else 0.035)) & (r_neck < (0.105 if MALE else 0.09)) & ~plate
# (its front: the gel suit's open neckline, a scoop well forward of the neck: its rim, round the throat;
# no high collar in front without new geometry, and the head's own neck rises out of it)
collar |= (Y < neck_j[1]) & (Z > NECK_Z - (0.04 if MALE else 0.03)) & (r_neck < (0.15 if MALE else 0.125)) & (AX < SH_X - 0.05) & ~plate & ~gel
collar |= (w_head > 0.5) & (r_neck < 0.08)  # (the neck cap: under the head)
collar = clean(collar) & ~plate
# gloves: the hands and the cuff just above the wrist
glove = (w_hand > 0.5) | ((fa_t > 0.93) & (w_arm > 0.5))
cuff = (fa_t > 0.80) & (fa_t <= 0.93) & (w_arm > 0.5) & ~glove
# boots: under the shin's cuff
boot = ((Z < ANKLE_Z + (0.07 if MALE else 0.065)) | (w_foot > 0.5)) & (Z < KNEE_Z - 0.1)
sole = boot & (Z < 0.075)
# the knee plates: round the knee, its front
front = -N[:, :, 1]
knee_d = np.linalg.norm(P - kn_j, axis=2)
knee = (np.abs(Z - KNEE_Z - 0.01) < 0.075) & (front > 0.05) & (w_leg > 0.5) & (knee_d < 0.11) & ~boot
# the knee light: a small disc on the plate's front, a little over the joint
klc = []
for s in (1.0, -1.0):
    k = knee & (side == s) & (np.abs(Z - KNEE_Z - 0.02) < 0.012) & (np.abs(X - kn_j[..., 0]) < 0.02)
    yy = np.where(k, Y, 9.0)
    i = np.unravel_index(np.argmin(yy), yy.shape)
    klc.append(np.array([X[i], Y[i] - 0.0, KNEE_Z + 0.02], np.float32))
kl_d = np.minimum(np.linalg.norm(P - klc[0], axis=2), np.linalg.norm(P - klc[1], axis=2))
klight = knee & (kl_d < 0.014)
klight_ring = knee & (kl_d >= 0.014) & (kl_d < 0.021)

# ---------------------------------------------------------------- the piping (TRIM)
HW = 0.0034 if MALE else 0.003  # the piping's half width (m)
torso = (w_arm < 0.5) & (w_leg + w_foot < 0.5) & ~collar & ~plate
zs = np.linspace(0.8, TOP_Z, 60)


def half_width_profile(mask, front_side):
    """The torso's half width at each height (front or back half), smoothed."""
    hw = []
    for z in zs:
        k = mask & (np.abs(Z - z) < 0.012) & ((Y < jv("Spine")[1]) if front_side else (Y >= jv("Spine")[1]))
        hw.append(float(np.percentile(AX[k], 97)) if k.sum() > 20 else np.nan)
    hw = np.array(hw)
    good = ~np.isnan(hw)
    hw = np.interp(zs, zs[good], hw[good])
    return np.convolve(np.pad(hw, 2, mode="edge"), np.ones(5) / 5, mode="valid")


hw_f = half_width_profile(torso, True)
hw_b = half_width_profile(torso, False)


def line_k(zk):
    """A line's |x| as a fraction of the half width, by height (zk: [(z, k)...])."""
    zz = np.array([p[0] for p in zk])
    kk = np.array([p[1] for p in zk])
    return lambda z: np.interp(z, zz, kk)


CROTCH = float(J["Hips"].z) - (0.1 if MALE else 0.085)
WAIST = float(J["Spine01"].z) - 0.04
CHEST = float(J["Spine"].z) - 0.05
# the front pair: from the collar's base round the chest's outer side, in to the waist, down to the groin
kf = line_k([(CROTCH, 0.32), (CROTCH + 0.1, 0.5), (WAIST, 0.62), (CHEST, 0.74), (SH_Z - 0.02, 0.6), (TOP_Z, 0.55)])
# the back pair: from the shoulder blades in to the small of the back, out over the seat
kb = line_k([(CROTCH, 0.55), (WAIST - 0.06, 0.32), (WAIST + 0.06, 0.34), (CHEST, 0.55), (TOP_Z, 0.55)])
xf = kf(Z) * np.interp(Z, zs, hw_f)
xb = kb(Z) * np.interp(Z, zs, hw_b)
oblique = np.maximum(np.sqrt(np.maximum(1.0 - N[:, :, 0] ** 2, 0.0)), 0.25)  # (a side-facing surface: x moves slowly)
d_front = np.abs(AX - xf) / oblique
d_back = np.abs(AX - xb) / oblique
ycen = jv("Spine")[1]
torso_pipe = np.where(Y < ycen, d_front, d_back)
torso_pipe = np.where(torso & (Z > CROTCH - 0.02), torso_pipe, 9.0)
# the side seams: down each side of the torso (where it faces out), carried on down the outer leg
side_n = side * N[:, :, 0]
d_side = np.abs(Y - ycen - 0.005) / np.maximum(np.abs(N[:, :, 0]), 0.25)
side_pipe = np.where(torso & (side_n > 0.35) & (Z < SH_Z - 0.08), d_side, 9.0)


def azimuth_lines(t, rad, dirs, mask, angs, r):
    """Lines along a limb at fixed angles round its axis (0 = the front, +90 = the outside)."""
    out = np.full((TEX, TEX), 9.0, np.float32)
    for s in (1.0, -1.0):
        dn = dirs[s]
        fwd = np.array([0.0, -1.0, 0.0], np.float32)
        fwd = fwd - dn * float(fwd @ dn)
        fwd /= np.linalg.norm(fwd)
        outv = np.cross(fwd, dn)
        if float(outv[0]) * s < 0:
            outv = -outv
        k = mask & (side == s)
        ang = np.degrees(np.arctan2(rad[..., 0] * outv[0] + rad[..., 1] * outv[1] + rad[..., 2] * outv[2],
                                    rad[..., 0] * fwd[0] + rad[..., 1] * fwd[1] + rad[..., 2] * fwd[2]))
        for a0 in angs:
            da = np.abs((ang - a0 + 180.0) % 360.0 - 180.0)
            dd = np.radians(da) * r
            out = np.where(k, np.minimum(out, dd), out)
    return out


limb_ok = ~plate & ~collar & ~glove & ~boot & ~knee & ~cuff
arm_m = limb_ok & (w_arm > 0.5)
leg_m = limb_ok & (w_leg > 0.5)
ua = (ua_t < 1.0) & arm_m
fa = (ua_t >= 1.0) & arm_m
# arms: one line down the outer front of the upper arm and forearm
arm_pipe = np.minimum(azimuth_lines(ua_t, ua_rad, ua_dir, ua, [55.0], ua_r), azimuth_lines(fa_t, fa_rad, fa_dir, fa, [55.0], fa_r))
# legs: down the front of the thigh (from the groin, where the torso's front pair meets) to the knee plate and on
# down the shin; and the outer seam (on from the side seams)
th = (th_t < 1.0) & leg_m
sn = (th_t >= 1.0) & leg_m
leg_pipe = np.minimum(azimuth_lines(th_t, th_rad, th_dir, th, [-8.0, 95.0], th_r), azimuth_lines(sn_t, sn_rad, sn_dir, sn, [-8.0, 95.0], sn_r))
dist = np.minimum.reduce([torso_pipe, side_pipe, arm_pipe, leg_pipe])
pipe = np.clip((HW - dist) / TEXEL_M + 0.5, 0.0, 1.0)

# ---------------------------------------------------------------- the rank coordinates on the plates
# u: across the plate from the shoulder outward (along the upper arm); v: front to back
u = np.zeros((TEX, TEX), np.float32)
v = np.zeros((TEX, TEX), np.float32)
for s in (1.0, -1.0):
    k = plate & (side == s)
    if not k.any():
        continue
    pre = "Left" if s > 0 else "Right"
    d = jv(pre + "ForeArm") - jv(pre + "Arm")
    d /= np.linalg.norm(d)
    pu = (P - jv(pre + "Arm")) @ d
    lo, hi = np.percentile(pu[k], 2), np.percentile(pu[k], 98)
    u[k] = np.clip((pu[k] - lo) / (hi - lo), 0.0, 1.0)
    lo, hi = np.percentile(Y[k], 2), np.percentile(Y[k], 98)
    v[k] = np.clip((Y[k] - lo) / (hi - lo), 0.0, 1.0)
    # (v runs on unbroken over every face of the plate: a jump in it, filtered, drew stray marks)

# ---------------------------------------------------------------- the paint
def C(h):
    h = h.lstrip("#")
    return np.array([int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4)], np.float32) ** 2.2  # (sRGB -> linear)


# (the Developer 2026-10-19: not all black, hard to read in game: the chibi's navy and greys, as
# ChibiOutfits "hardsuit": suit Chibi.SUIT_NAVY, armour grey-blue, plates and collar a lighter grey)
SUIT = C("#262e40")  # the suit cloth: navy (Chibi.SUIT_NAVY)
PANEL = C("#2c3549")  # the gel suit's own panels (gauntlets, hips): a shade off the navy
ARMOUR = C("#56627a")  # knee, elbow and shin armour, the spine plates: grey-blue
SILVER = C("#8f97a6")  # shoulder plates
SILVER_EDGE = C("#6e7584")  # their bevel line
COLLAR = C("#7d8596")  # the collar / yoke
KNEEP = ARMOUR
GLOVE = C("#121318")
BOOT = C("#14151a")
SOLE = C("#2a2b31")
HARDPOINT = C("#1b1f29")  # the hardpoint's rim
RED = C("#ff2a1e")
alb = np.zeros((TEX, TEX, 3), np.float32)
gloss = np.zeros((TEX, TEX), np.float32)
# the gel suit's panel lines and plate edges, faintly, as shading detail (its baked shading ~ x0.75..1.3)
med = float(np.median(lum[ISL]))
detail = np.clip(0.8 + 0.9 * (lum - med), 0.75, 1.25)[..., None]
detail = np.where(gel[..., None], 1.0, detail)  # NO chest plate: the gel panel is plain suit (its baked sheen gone)
grey = (lum > med + 0.07) & (sat < 0.3) & ~gel  # (the gel suit's lighter armour panels)
alb[:] = SUIT
gloss[:] = 0.5  # (satin cloth: no gloss panel anywhere)
alb[grey] = PANEL
alb = alb * detail
# the armour: elbow cops (round the elbow, its outside), shin guards (the shin's front, knee to boot),
# the spine plates (a segmented strip down the back) and the seat hardpoint (a dark block, low on the back)
el_d = np.linalg.norm(P - el_j, axis=2)
elbow = (el_d < 0.055) & (w_arm > 0.5) & (w_hand < 0.2) & ~plate
shin = (th_t > 1.0) & (sn_t > 0.12) & (sn_t < 0.8) & (front > 0.35) & (w_leg > 0.5)
back = (Y > ycen) & (N[:, :, 1] > 0.3) & torso
spine = back & (AX < 0.026) & (Z > WAIST + 0.03) & (Z < SH_Z - 0.04)
spine_seg = np.abs(((Z - WAIST) / 0.045) % 1.0 - 0.5) > 0.44
hp_dz = np.abs(Z - (WAIST - 0.03))
hardpoint = back & (AX < 0.055) & (hp_dz < 0.04)
hp_rim = hardpoint & ((AX > 0.044) | (hp_dz > 0.03))
for m_ in (elbow, shin):
    alb[m_] = (ARMOUR * np.clip(detail, 0.85, 1.15))[m_]
    gloss[m_] = 0.6
alb[spine] = (ARMOUR * np.where(spine_seg, 0.5, 1.0)[..., None])[spine]
gloss[spine] = 0.6
alb[hardpoint] = ARMOUR * 0.85
alb[hp_rim] = HARDPOINT
gloss[hardpoint] = 0.55
# collar: grey, segmented (dark grooves round it every ~2 cm of height)
seg = (np.abs(((Z - NECK_Z) / 0.024) % 1.0 - 0.5) > 0.41)
alb[collar] = (COLLAR * np.where(seg, 0.45, 1.0)[..., None] * np.clip(detail, 0.85, 1.15))[collar]
gloss[collar] = 0.6
# the plates: flat light grey (no baked shading, no noise), a slightly darker bevel line ~2 texels in
# along their edge, both blended in over ~1 texel (crisp but anti-aliased)
pf = plate.astype(np.float32)
bevel = plate & ~(box(pf, 2) > 0.999)
pcol = np.where((bevel | ~plate)[..., None], SILVER_EDGE, SILVER)
pcol = box(pcol, 1)
plate_s = box(pf, 1)[..., None]
alb = alb * (1.0 - plate_s) + pcol * plate_s
alb[cuff] = (COLLAR * 0.8 * np.clip(detail, 0.85, 1.15))[cuff]
gloss[cuff] = 0.6
alb[knee] = (KNEEP * detail)[knee]
gloss[knee] = 0.7
alb[klight_ring] = C("#55585f")
alb[klight] = RED
gloss[klight] = 0.95
alb[glove] = (GLOVE * detail)[glove]
gloss[glove] = 0.35
alb[boot] = (BOOT * detail)[boot]
gloss[boot] = 0.6
alb[sole] = SOLE
gloss[sole] = 0.2
# the gel suit's magenta lights and blue trim gone: the suit (their shape stays as panels)
# (the piping's own texels: dark under the trim colour the game puts on)
alb = alb * (1.0 - 0.6 * pipe[..., None])
gloss = np.where(pipe > 0.5, 0.9, gloss)
if DEBUG:
    dbg = np.full((TEX, TEX, 3), 0.15, np.float32)
    for m_, c in ((torso, (0.3, 0.3, 0.6)), (w_arm > 0.5, (0.3, 0.6, 0.3)), (w_leg > 0.5, (0.6, 0.6, 0.3)), (collar, (1, 0.6, 0)),
                  (plate, (0.9, 0.9, 0.9)), (glove, (0.1, 0.1, 0.1)), (cuff, (0.6, 0.3, 0.6)), (boot, (0.4, 0.2, 0.1)), (knee, (0, 0.8, 0.8)),
                  (klight, (1, 0, 0))):
        dbg[m_] = c
    dbg = dbg * (1 - pipe[..., None]) + pipe[..., None] * np.array([1, 0.1, 0.1])
    pl = plate
    dbg[pl] = np.stack([u, v, np.zeros_like(u)], 2)[pl]
    alb = dbg ** 2.2

# the regions' edges (hard per-texel tests: stair steps) softened: a 3x3 mean where the label changes
label = (collar * 2 + knee * 4 + klight * 8 + glove * 16 + boot * 32 + cuff * 64 + sole * 128).astype(np.int32)
edge = np.zeros_like(label, dtype=bool)
for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1)):
    edge |= np.roll(label, (dy, dx), axis=(0, 1)) != label
acc = np.zeros_like(alb)
for dy in (-1, 0, 1):
    for dx in (-1, 0, 1):
        acc += np.roll(alb, (dy, dx), axis=(0, 1))
alb = np.where(edge[..., None], acc / 9.0, alb)

if os.environ.get("PREVIEW", "") == "1":  # (a Blender check: red trim, VETERAN's three bars baked in)
    bars = np.zeros_like(u)
    for c_ in (0.35, 0.55, 0.75):
        bars = np.maximum(bars, (np.abs(u - c_) < 0.06).astype(np.float32))
    alb = alb * (1 - pipe[..., None]) + pipe[..., None] * C("#d0302c")
    alb = np.where((plate & (bars > 0) & (v > 0.12) & (v < 0.88))[..., None], C("#15151b"), alb)

# ---------------------------------------------------------------- write
def save(path, rgb, linear):
    img = bpy.data.images.new(os.path.basename(path), TEX, TEX, alpha=False)
    px = np.ones((TEX, TEX, 4), np.float32)
    px[:, :, :3] = np.clip(rgb ** (1 / 2.2) if linear else rgb, 0.0, 1.0)
    img.pixels[:] = px.ravel()
    img.filepath_raw = path
    img.file_format = "PNG"
    img.save()
    print("HARDSUIT wrote", path)


os.makedirs(OUT, exist_ok=True)
save(os.path.join(OUT, "hardsuit_%s.png" % SEX), alb, True)
G = np.where(plate, 0.1 + 0.9 * u, 0.0)
Bc = np.where(plate, v, gloss)
save(os.path.join(OUT, "hardsuit_%s_mask.png" % SEX), np.stack([pipe, G, Bc], 2), False)
print("HARDSUIT %s: plate %d, collar %d, knee %d, light %d, glove %d, boot %d, piping %d texels" % (
    SEX, int((plate & ISL).sum()), int((collar & ISL).sum()), int((knee & ISL).sum()), int((klight & ISL).sum()),
    int((glove & ISL).sum()), int((boot & ISL).sum()), int(((pipe > 0.5) & ISL).sum())))
