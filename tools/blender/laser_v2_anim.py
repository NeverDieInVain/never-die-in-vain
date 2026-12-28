"""The Laser-class v2's armature, its authored cycles, the VAT bake, its LODs, corpses and review media.

  blender -b --factory-startup --python tools/blender/laser_v2_anim.py -- [--out PACK] [--tex PNG]
      [--render DIR] [--clip DIR] [--blend PATH]

The model is tools/blender/laser_v2.py's; the armature comes from the joints it records (root, body,
trunk1 -> trunk2, per side the eye pod -> eyeball and the upper / lower lids, a bone per bubble sac,
two per tendril, thigh -> shin -> foot), skinned by each piece's bone weights. The cycles are poses
in code (Godot's frame, metres; IK for the legs) keyed on the armature through vatlib.Rig, using the
Tank-class v2's helpers (tank_v2_anim):

  idle   breathing, the trunk swaying, the eyes darting about (each its own way now and then) and
         blinking, the tendrils writhing, the sacs pulsing                                  (loop, 3 s)
  walk   the stilted gait on its two thin legs: high knees, the body bobbing and rolling, the
         trunk swinging behind the stride, the tendrils trailing                     (loop, 1 stride)
  fire   irradiation (LaserNet's charge): it sinks and braces, rears back, the eyes fix up on
         the sky and bulge, the lids pulled wide, the sacs swollen, the tendrils splayed stiff;
         its last frame the held pose the shader trembles and the eyes flare on  (one-shot, 1.5 s)
  death  a spasm (tendrils flailing, the eyes rolling up), the legs buckle and it topples onto
         its back, the eyes half-lidded and dull                      (one-shot, 1 s: Swarm DEATH_T)

The pack (vatlib's format, docs/art/beta/vat_pipeline.md) for tools/vat_import.gd: the split mesh with
its custom0 (texture uv, flags) and LOD index lists (lod_chain), every cycle frame's positions and
normals; corpse_deadN/ (static meshes: the death's last pose with parts blown off, decimated).
"""
import json
import math
import os
import struct
import subprocess
import sys

import bpy
from mathutils import Matrix, Vector
from mathutils.kdtree import KDTree

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import laser_v2 as L  # noqa: E402
import tank_v2 as T  # noqa: E402
import tank_v2_anim as A  # noqa: E402
import tank_v2_extra as EX  # noqa: E402
import tank_v2_tex as TX  # noqa: E402
import vatlib  # noqa: E402

V = L.V
_arg = L._arg
FPS = 24
smooth = L.smooth
TAU = math.tau
SIDES = (1.0, -1.0)
sx = L.sx
WALK_STRIDE = 1.1  # m a walk cycle (two steps)
FIRE_T = 1.5


def bump(t, t0, w):
	"""A blink's shape round t0 (looping)."""
	d = min(abs(t - t0), abs(t - t0 + 1.0), abs(t - t0 - 1.0))
	return math.exp(-(d / w) ** 2)


# --- posing -------------------------------------------------------------------------------------------
class Pose:
	def __init__(self):
		self.off = V(0, 0, 0)
		self.pitch = self.yaw = self.roll = 0.0
		self.trunk = [0.0, 0.0, 0.0, 0.0]  # pitch, roll of trunk1; of trunk2
		self.pod = {s: (0.0, 0.0) for s in SIDES}  # pitch, yaw
		self.look = {s: (0.0, 0.0) for s in SIDES}  # pitch (+ up), yaw (+ to its left: -x)
		self.blink = {s: 0.0 for s in SIDES}
		self.wide = {s: 0.0 for s in SIDES}
		self.bulge = {s: 0.0 for s in SIDES}
		self.pulse = {}  # (s, k) -> scale
		self.curl = {}   # (s, j) -> (a1, a2, raise)
		self.feet = {}   # s -> world ankle target
		self.foot_pitch = {s: 0.0 for s in SIDES}


TEN = {}  # (s, j) -> (root, mid, curl axis, raise axis)
LID_SIGN = {}


def rest_info():
	J = L.JOINTS
	for s in SIDES:
		for j in range(L.N_TEN):
			pts, _r = L.tendril_pts(s, j)
			d = (pts[1] - pts[0]).normalized()
			n = V(0, 0, 1) - d * d.z
			n.normalize()
			side = d.cross(n).normalized()
			TEN[(s, j)] = (pts[0], pts[L.TEN_MID], n, side)
		f, u, lat = L.eye_frame(s)
		LID_SIGN[s] = 1.0 if (A.rot(lat, 0.1).to_3x3() @ u).dot(f) > 0 else -1.0
	assert all(k in J for k in ("body", "trunk1", "trunk2"))


def scale_about(c, k):
	return Matrix.Translation(c) @ Matrix.Diagonal((k, k, k, 1.0)) @ Matrix.Translation(-c)


def body_matrix(p):
	return Matrix.Translation(p.off) @ A.about(L.BODY_PIVOT, A.euler(p.pitch, p.yaw, p.roll))


def solve(p):
	J = L.JOINTS
	out = {"root": Matrix.Identity(4)}
	Mb = body_matrix(p)
	out["body"] = Mb
	M1 = Mb @ A.about(L.TRUNK_TOP, A.euler(p.trunk[0], 0.0, p.trunk[1]))
	out["trunk1"] = M1
	out["trunk2"] = M1 @ A.about(L.TRUNK_MID, A.euler(p.trunk[2], 0.0, p.trunk[3]))
	for s in SIDES:
		S = sx(s)
		Mp = Mb @ A.about(J["pod." + S][0], A.euler(p.pod[s][0], p.pod[s][1], 0.0))
		out["pod." + S] = Mp
		f, u, lat = L.eye_frame(s)
		c = L.EYE_C[s]
		bg = p.bulge[s]
		out["eye." + S] = Mp @ Matrix.Translation(f * 0.045 * bg) @ A.about(c, A.euler(p.look[s][0], p.look[s][1], 0.0)) @ scale_about(c, 1.0 + 0.07 * bg)
		sg = LID_SIGN[s]
		lp = p.look[s][0]
		up_a = sg * (p.blink[s] * 0.98 - p.wide[s] * 0.3 - 0.45 * lp)
		lo_a = -sg * (p.blink[s] * 0.6 - p.wide[s] * 0.22 + 0.25 * lp)
		out["lidU." + S] = Mp @ Matrix.Translation(f * 0.03 * bg) @ A.about(c, A.rot(lat, up_a))
		out["lidD." + S] = Mp @ Matrix.Translation(f * 0.03 * bg) @ A.about(c, A.rot(lat, lo_a))
		for k, (bc, _r, _n) in enumerate(L.BUB[s]):
			out["bub.%s.%d" % (S, k)] = Mb @ scale_about(bc, p.pulse.get((s, k), 1.0))
		for j in range(L.N_TEN):
			root, mid, n, side = TEN[(s, j)]
			a1, a2, ra = p.curl.get((s, j), (0.0, 0.0, 0.0))
			M1t = Mb @ A.about(root, A.rot(n, a1) @ A.rot(side, ra))
			out["ten.%s.%d.1" % (S, j)] = M1t
			out["ten.%s.%d.2" % (S, j)] = M1t @ A.about(mid, A.rot(n, a2))
		# the leg: IK from the (moved) hip to the ankle's target, the knee forward (a human's)
		hip0, knee0, ank0 = L.HIP[s], L.KNEE[s], L.ANKLE[s]
		hip = Mb @ hip0
		ank = p.feet.get(s, ank0)
		la = (knee0 - hip0).length
		lb = (ank0 - knee0).length
		knee = vatlib.two_bone_ik(hip, ank, la, lb, V(s * 0.12, 0.05, -1.0))
		hint = V(1, 0, 0)
		out["thigh." + S] = A.F(hip, knee, hint) @ A.F(hip0, knee0, hint).inverted()
		out["shin." + S] = A.F(knee, ank, hint) @ A.F(knee0, ank0, hint).inverted()
		out["foot." + S] = Matrix.Translation(ank - ank0) @ A.about(ank0, A.euler(p.foot_pitch[s], 0.0, 0.0))
	return out


def _common_life(p, t, k_amp=1.0):
	"""The sacs pulsing, each on its own beat (whole beats a cycle: it loops)."""
	for s in SIDES:
		for k in range(len(L.BUB[s])):
			ph = L.hash1(k * 3.3 + s * 11.0) * TAU
			n = 1 + (k % 3 == 0)
			p.pulse[(s, k)] = 1.0 + k_amp * 0.085 * max(0.0, math.sin(TAU * t * n + ph)) ** 2


def pose_idle(t):
	p = Pose()
	br = math.sin(TAU * t)
	p.off = V(0.015 * math.sin(TAU * t + 2.0), -0.03 + 0.022 * br, 0)
	p.pitch = 0.018 * math.sin(TAU * t + 0.5)
	p.roll = 0.022 * math.sin(TAU * t * 2 + 1.0)
	p.trunk = [0.06 * math.sin(TAU * t + 1.2), 0.07 * math.sin(TAU * t * 2 + 0.3), 0.09 * math.sin(TAU * t + 2.0), 0.11 * math.sin(TAU * t * 2 + 1.1)]
	for s in SIDES:
		p.pod[s] = (0.04 * math.sin(TAU * t * 2 + s), 0.05 * A.snap(t, 3, 5.0 + s))
		# the eyes: darting together, each wandering off on its own now and then (uncanny)
		p.look[s] = (0.16 * A.snap(t, 5, 11.0) + 0.06 * A.snap(t, 3, 17.0 + s), 0.3 * A.snap(t, 4, 3.0) + 0.12 * A.snap(t, 3, 7.0 + 3 * s))
		p.blink[s] = max(bump(t, 0.78, 0.022), bump(t, 0.33, 0.02) if s > 0 else 0.0)
		for j in range(L.N_TEN):
			ph = L.hash1(j * 5.1 + s * 2.0) * TAU
			p.curl[(s, j)] = (0.32 * math.sin(TAU * t * (1 + j % 2) + ph), 0.55 * math.sin(TAU * t * (1 + (j + 1) % 2) + ph * 1.7), 0.1 * math.sin(TAU * t + ph))
	_common_life(p, t)
	return p


def pose_walk(t):
	p = Pose()
	for s in SIDES:
		dz, lift = A.stance_swing(t + (0.0 if s > 0 else 0.5), 0.55, WALK_STRIDE, 0.34)
		a0 = L.ANKLE[s]
		p.feet[s] = V(a0.x, a0.y + lift, a0.z + dz)
		p.foot_pitch[s] = -1.1 * lift
	p.off = V(0.045 * math.sin(TAU * t), -0.13 + 0.05 * math.cos(2 * TAU * t), 0)
	p.roll = 0.07 * math.sin(TAU * t)
	p.yaw = 0.05 * math.sin(TAU * t + 0.5)
	p.pitch = -0.05 + 0.03 * math.sin(2 * TAU * t)
	p.trunk = [0.05 + 0.12 * math.sin(2 * TAU * t - 1.2), 0.12 * math.sin(TAU * t - 1.0), 0.15 * math.sin(2 * TAU * t - 2.0), 0.16 * math.sin(TAU * t - 1.8)]
	for s in SIDES:
		p.pod[s] = (0.06 * math.sin(2 * TAU * t - 0.8 + s), 0.04 * math.sin(TAU * t))
		p.look[s] = (0.05 * math.sin(2 * TAU * t), 0.1 * A.snap(t, 2, 9.0))
		for j in range(L.N_TEN):
			ph = j * 1.3 + s
			p.curl[(s, j)] = (0.22 * math.sin(2 * TAU * t + ph), 0.42 * math.sin(2 * TAU * t + ph + 1.0), -0.12)
	_common_life(p, t, 0.7)
	return p


def pose_fire(t):
	p = Pose()
	k = smooth(0.0, 0.35, t)
	h = smooth(0.3, 1.0, t)
	qv = math.sin(TAU * t * 9.0) * h  # (the quiver building)
	p.off = V(0, -0.17 * k, 0.04 * k)
	p.pitch = 0.15 * k + 0.01 * qv
	for s in SIDES:
		a0 = L.ANKLE[s]
		st = smooth(0.0, 0.3, t - (0.0 if s > 0 else 0.08))
		p.feet[s] = V(a0.x + s * 0.14 * st, a0.y + 0.16 * math.sin(math.pi * st), a0.z + 0.02 * st)
		p.foot_pitch[s] = -0.4 * math.sin(math.pi * st)
		p.pod[s] = (0.13 * k, s * 0.07 * k)
		p.look[s] = (0.34 * k + 0.012 * qv, s * 0.1 * k)
		p.wide[s] = k
		p.bulge[s] = k
		for j in range(L.N_TEN):
			p.curl[(s, j)] = (0.06 * math.sin(TAU * t * 10.0 + j) * h, 0.1 * math.sin(TAU * t * 11.0 + j * 2.0) * h, 0.45 * k)
	p.trunk = [0.16 * k + 0.03 * qv, 0.0, 0.1 * k, 0.03 * qv]
	_common_life(p, 0.0, 0.0)
	for key in list(p.pulse):
		p.pulse[key] = 1.0 + 0.11 * k + 0.025 * math.sin(TAU * t * 12.0 + key[1]) * h
	return p


def pose_death(t):
	p = Pose()
	sp = 1.0 - smooth(0.3, 0.6, t)          # the spasm
	fall = smooth(0.12, 0.92, t) ** 1.3     # the collapse onto its back
	w = math.sin(TAU * t * 5.0)
	p.off = V(0.0, -1.08 * fall, 0.55 * fall)
	p.pitch = 1.3 * fall + 0.12 * sp * w
	p.roll = 0.22 * fall + 0.1 * sp * math.sin(TAU * t * 3.0)
	p.trunk = [-0.6 * fall + 0.35 * sp * math.sin(TAU * t * 4.0), 0.3 * sp * math.sin(TAU * t * 3.0) + 0.25 * fall, -0.5 * fall, 0.2 * fall]
	for s in SIDES:
		a0 = L.ANKLE[s]
		kick = sp * math.sin(TAU * t * 4.5 + s)
		p.feet[s] = V(a0.x + s * 0.4 * fall, a0.y + 0.25 * max(0.0, kick) + 0.12 * fall, a0.z - 0.55 * fall + 0.15 * kick)
		p.foot_pitch[s] = 0.6 * fall
		p.pod[s] = (-0.2 * fall + 0.2 * sp * math.sin(TAU * t * 4 + s), s * 0.15 * fall)
		p.look[s] = (0.95 * smooth(0.05, 0.45, t), 0.3 * sp * math.sin(TAU * t * 7.0 + 2 * s))
		p.blink[s] = 0.55 * smooth(0.4, 1.0, t)
		p.bulge[s] = -0.4 * fall
		for j in range(L.N_TEN):
			ph = j * 1.7 + s
			p.curl[(s, j)] = (1.0 * sp * math.sin(TAU * t * 6.0 + ph) + 0.4 * fall * (1 if j % 2 else -1), 0.9 * sp * math.sin(TAU * t * 7.0 + ph) + 0.6 * fall, -0.5 * fall)
	_common_life(p, 0.0, 0.0)
	for key in list(p.pulse):
		p.pulse[key] = 1.0 - 0.1 * fall + 0.05 * sp * math.sin(TAU * t * 9.0 + key[1])
	return p


CYCLES = [
	# name, fn, frames, fps, loop, extra
	("idle", pose_idle, 72, FPS, True, {}),
	("walk", pose_walk, 24, FPS, True, {"stride": WALK_STRIDE}),
	("fire", pose_fire, 36, FPS, False, {"len": FIRE_T}),
	("death", pose_death, 24, FPS, False, {}),
]


def key_cycles(arm):
	rig = vatlib.Rig(arm)
	acts = {}
	for name, fn, frames, fps, loop, _x in CYCLES:
		act = vatlib.new_action(arm, "laser_" + name)
		rig.reset()
		for k in range(frames + (1 if loop else 0)):
			p = fn(A.sample_t(k % frames if loop else k, frames, loop))
			for b, M in solve(p).items():
				rig.set(b, A.to_bl(M))
			rig.key(k + 1)
		acts[name] = act
	return rig, acts


# --- the LOD chain (index lists over the live mesh's own vertices) ------------------------------------
def _dom(m, i):
	return max(m.bw[i].items(), key=lambda kv: kv[1])[0]


def _group(m, i):
	k = m.att["kind"][i]
	if k == L.K_EYE:
		return "eye" + ("L" if m.p[i].x > 0 else "R")
	if k == L.K_BODY:
		return "lids" if _dom(m, i).startswith("lid") else "body"
	if k == L.K_NOD:
		return "sacs"
	if k == L.K_TEN:
		return "ten"
	if k == L.K_LEG:
		return "legs"
	if k == L.K_BELLY:
		return "belly"
	return "other"


def eye_disc(m, s, rings):
	"""An eye as a fan from its pupil vertex out to one ring (and bands out to more): ring angles from
	its axis (rad). CCW (Godot) triangles over the eyeball's own vertices."""
	f, u, lat = L.eye_frame(s)
	c = L.EYE_C[s]
	vs = [i for i in range(len(m.p)) if m.att["kind"][i] == L.K_EYE and m.p[i].x * s > 0]
	ang = {i: math.acos(max(-1.0, min(1.0, (m.p[i] - c).normalized().dot(f)))) for i in vs}
	pole = min(vs, key=lambda i: ang[i])
	rows = []
	for a in rings:
		r = {}
		for i in vs:
			if abs(ang[i] - a) < 0.06:
				d = (m.p[i] - c)
				az = round(math.atan2(d.dot(u), d.dot(lat)), 3)
				r.setdefault(az, i)
		rows.append([r[k] for k in sorted(r)])
	tris = []

	def tri(a, b, cc):
		n = (m.p[b] - m.p[a]).cross(m.p[cc] - m.p[a])
		tris.append((a, b, cc) if n.dot(m.p[a] - c) > 0 else (a, cc, b))
	r0 = rows[0]
	for k in range(len(r0)):
		tri(pole, r0[k], r0[(k + 1) % len(r0)])
	for A_, B_ in zip(rows, rows[1:]):
		# (rings alternate their offsets: zip each to the nearest round)
		for k in range(len(A_)):
			a0, a1 = A_[k], A_[(k + 1) % len(A_)]
			b0 = min(B_, key=lambda i: (m.p[i] - m.p[a0]).length)
			b1 = min(B_, key=lambda i: (m.p[i] - m.p[a1]).length)
			if b0 != b1:
				tri(a0, a1, b1)
				tri(a0, b1, b0)
			else:
				tri(a0, a1, b0)
	return tris


LOD_MID = {"body": 120, "lids": 24, "belly": 16}
LOD_LOW = {"body": 30, "lids": 0, "belly": 4}
SACS_MID = (24, 5, 20)  # (the biggest sacs kept, each a fan of this many triangles; the mass under them)
SACS_LOW = (8, 3, 8)


def dome_fan(m, c, n):
	"""A sac (a dome component) as a fan from its crown to n of its base ring's vertices. CCW (Godot)."""
	vs = sorted({i for t in c for i in t})
	cap = max(vs, key=lambda i: m.att["ten"][i])
	ring = {}
	for i in vs:
		if m.att["fib"][i] > 0.9:
			ring.setdefault((round(m.p[i].x, 4), round(m.p[i].y, 4), round(m.p[i].z, 4)), i)
	ring = list(ring.values())
	if len(ring) < 3:
		return []
	ctr = sum((m.p[i] for i in ring), Vector((0, 0, 0))) / len(ring)
	ax = (m.p[cap] - ctr).normalized()
	u = (m.p[ring[0]] - ctr)
	u = (u - ax * u.dot(ax)).normalized()
	w = ax.cross(u)
	ring.sort(key=lambda i: math.atan2((m.p[i] - ctr).dot(w), (m.p[i] - ctr).dot(u)))
	pick = [ring[int(k * len(ring) / n)] for k in range(n)]
	out = []
	for k in range(n):
		a, b = pick[k], pick[(k + 1) % n]
		nn = (m.p[a] - m.p[cap]).cross(m.p[b] - m.p[cap])
		out.append((cap, a, b) if nn.dot(ax) > 0 else (cap, b, a))
	return out


def lod_chain(m):
	groups = {}
	for f in m.f:
		groups.setdefault(_group(m, f[0]), []).append(f)
	res = []
	for budget, low in ((LOD_MID, False), (LOD_LOW, True)):
		idx = []
		for g, tris in groups.items():
			keep = []
			if g in budget:
				want = budget[g]
				if want <= 0:
					continue
				comps = EX._components(m, tris)
				tot = sum(len(c) for c in comps)
				for c in comps:
					n = max(3 if low else 6, int(round(want * len(c) / tot)))
					keep += EX.decimate_onto(m.p, c, m.vuv, n) if n < len(c) else c
			elif g == "sacs":
				n_keep, n_fan, n_core = SACS_LOW if low else SACS_MID
				comps = EX._components(m, tris)
				core = [c for c in comps if len(c) > 20]
				domes = [c for c in comps if len(c) <= 20]
				size = lambda c: max((m.p[i] - m.p[c[0][0]]).length for t in c for i in t)
				domes.sort(key=size, reverse=True)
				for c in domes[:n_keep]:
					keep += dome_fan(m, c, n_fan)
				for c in core:
					keep += EX.decimate_onto(m.p, c, m.vuv, n_core // max(len(core), 1) or 3)
			elif g.startswith("eye"):
				s = 1.0 if g == "eyeL" else -1.0
				keep = eye_disc(m, s, [0.85] if low else [0.55, 1.2])  # (laser_v2.eye_piece's rings)
			elif g == "ten":
				if low:
					continue
				for c in EX._components(m, tris):
					keep += EX.ribbon(m, c, 2, cross=False)
			elif g == "legs":
				for c in EX._components(m, tris):
					vs = [m.p[i] for t in c for i in t]
					span = max((q - vs[0]).length for q in vs)
					if span < 0.45:  # (a toe, the spur)
						if not low:
							keep += EX.ribbon(m, c, 1, cross=False)
						continue
					keep += EX.ribbon(m, c, 2 if low else 4, cross=not low)
			for a, b, c in keep:
				idx += [a, c, b]
		res.append(idx)
		print("LASER v2 LOD %s %d tris" % ("low" if low else "mid", len(idx) // 3))
	return res


# --- the bake ----------------------------------------------------------------------------------------------
def bake(m, mesh_ob, arm, acts, out_dir):
	sc = bpy.context.scene
	os.makedirs(out_dir, exist_ok=True)
	col_of = m.att["src"]
	ncol = max(col_of) + 1
	mid, low = lod_chain(m)
	A.write_pack_mesh(m, os.path.join(out_dir, "mesh.json"), lod=mid, low=low)
	meta = []
	row = 0
	last = {}
	with open(os.path.join(out_dir, "pos.bin"), "wb") as fp, open(os.path.join(out_dir, "nrm.bin"), "wb") as fn:
		for name, _f, frames, fps, loop, extra in CYCLES:
			vatlib.use_action(arm, acts[name])
			for k in range(frames):
				sc.frame_set(k + 1)
				pos = A.evaluate(mesh_ob)
				cn = A.column_normals(m, pos, ncol, col_of)
				fp.write(struct.pack("<%df" % (len(pos) * 3), *[c for q in pos for c in (q.x, q.y, q.z)]))
				fn.write(struct.pack("<%df" % (len(pos) * 3), *[c for i in range(len(pos)) for c in (cn[col_of[i]].x, cn[col_of[i]].y, cn[col_of[i]].z)]))
				last[name] = pos
			cy = {"name": name, "start": row, "frames": frames, "fps": fps, "loop": loop}
			cy.update(extra)
			meta.append(cy)
			row += frames
	ys = [q.y for q in last["death"]]
	info = {"vertex_count": len(m.p), "total_frames": row, "cycles": meta,
		"eyes": [list(L.EYE_C[1.0]), list(L.EYE_C[-1.0])], "death_h": [min(ys), max(ys)]}
	with open(os.path.join(out_dir, "cycles.json"), "w") as fh:
		json.dump(info, fh, indent=1)
	print("LASER v2 VAT pack %d vertices x %d frames -> %s; death's end y %.2f..%.2f" % (len(m.p), row, out_dir, min(ys), max(ys)))
	return last["death"]


# --- corpses: the death's last pose, parts blown off, decimated ----------------------------------------
GORE = EX.GORE
GORE2 = EX.GORE2
JELLY = (0.78, 0.8, 0.66)
DULL = (0.52, 0.55, 0.5)
WOUND_A = EX.WOUND_A

CORPSES = [
	# variant 0 (rifle): an eye burst, a leg gone; 1 (AP): split open down the trunk, one side's tendrils
	# shot away; 2 (blast): both eye pods blown off, both legs gone; 3 (rifle, AP): the other eye burst,
	# a flank's sacs torn open, the other leg gone. (Swarm.CORPSE_PICK: rifle [0, 3], AP [1, 3], blast [2].)
	{"name": "dead1", "seed": 1, "burst": [1.0], "legs": [-1.0], "ten": [1.0], "tris": 700},
	{"name": "dead2", "seed": 2, "split": True, "ten": [-1.0], "tris": 700},
	{"name": "dead3", "seed": 3, "pods": True, "legs": [1.0, -1.0], "tris": 560},
	{"name": "dead4", "seed": 4, "burst": [-1.0], "legs": [1.0], "sacs": [1.0], "tris": 640},
]


def _gone(bone, o):
	for s in o.get("burst", []):
		if bone in ("eye." + sx(s), "lidU." + sx(s), "lidD." + sx(s)):
			return True
	if o.get("pods") and (bone.startswith("eye.") or bone.startswith("lid") or bone.startswith("pod.")):
		return True
	for s in o.get("legs", []):
		if bone in ("thigh." + sx(s), "shin." + sx(s), "foot." + sx(s)):
			return True
	for s in o.get("ten", []):
		if bone.startswith("ten.%s." % sx(s)):
			return True
	for s in o.get("sacs", []):
		if bone.startswith("bub.%s." % sx(s)):
			return True
	if o.get("split") and bone in ("trunk1", "trunk2"):
		return True
	return False


def corpse(m, P, mats, o):
	keep_v = [True] * len(m.p)
	for i in range(len(m.p)):
		b = _dom(m, i)
		if _gone(b, o):
			keep_v[i] = False
		if o.get("sacs") and m.att["kind"][i] == L.K_NOD and m.p[i].x * o["sacs"][0] > 0.0:
			keep_v[i] = False
	tris = [f for f in m.f if keep_v[f[0]] and keep_v[f[1]] and keep_v[f[2]]]
	extra = {"p": [], "c": [], "a": [], "f": []}
	sd = o["seed"]
	for s in o.get("burst", []):
		# a burst eye: a raw socket, pale jelly welling up, shreds of its white round it
		Me = mats["pod." + sx(s)]
		c = Me @ L.EYE_C[s]
		f = (Me.to_3x3() @ L.EYE_FWD[s]).normalized()
		u, vv = T.ring_frame(f, None, V(0, 1, 0) if abs(f.y) < 0.9 else V(1, 0, 0))
		base = len(extra["p"])
		EX._add(extra, c + f * 0.02, GORE, WOUND_A)
		for k in range(8):
			a = TAU * k / 8
			EX._add(extra, c + (u * math.cos(a) + vv * math.sin(a)) * 0.3 - f * 0.04, GORE2, WOUND_A)
		for k in range(8):
			extra["f"].append((base, base + 1 + k, base + 1 + (k + 1) % 8))
		bb = len(extra["p"])
		for k in range(3):
			a = TAU * k / 3
			EX._add(extra, c + (u * math.cos(a) + vv * math.sin(a)) * 0.12 + f * 0.02, JELLY, WOUND_A)
		EX._add(extra, c + f * 0.2, JELLY, WOUND_A)
		extra["f"] += [(bb, bb + 1, bb + 3), (bb + 1, bb + 2, bb + 3), (bb + 2, bb, bb + 3)]
		for k in range(4):
			a = TAU * (k + T.hash1(sd + k)) / 4
			d = u * math.cos(a) + vv * math.sin(a)
			q = c + d * 0.36 + f * 0.03
			sb = len(extra["p"])
			EX._add(extra, q - d * 0.08 + vv.cross(d) * 0.07, L.SCLERA, WOUND_A)
			EX._add(extra, q + d * 0.12, L.SCLERA, WOUND_A)
			EX._add(extra, q - d * 0.08 - vv.cross(d) * 0.07, (0.7, 0.5, 0.45), WOUND_A)
			extra["f"].append((sb, sb + 1, sb + 2))
	if o.get("pods"):
		Mb = mats["body"]
		for s in SIDES:
			at = Mb @ (L.JOINTS["pod." + sx(s)][0] + V(0, 0.12, 0))
			EX.stump(extra, at, Mb.to_3x3() @ V(s * 0.3, 1.0, 0.1), 0.24, sd * 7 + int(s + 1))
	for s in o.get("legs", []):
		Mb = mats["body"]
		at = Mb @ L.HIP[s]
		EX.stump(extra, at, (mats["thigh." + sx(s)] @ L.KNEE[s]) - at, 0.13, sd * 13 + int(s + 1))
	if o.get("split"):
		# the trunk torn away: a gory pit where it hung, broken pale ribs out of it
		Mb = mats["body"]
		c = Mb @ V(0, 2.15, -0.12)
		fwd = (Mb.to_3x3() @ V(0, 0, -1)).normalized()
		up = (Mb.to_3x3() @ V(0, 1, 0)).normalized()
		rt = up.cross(fwd).normalized()
		base = len(extra["p"])
		EX._add(extra, c + fwd * 0.05, GORE, WOUND_A)
		for k in range(8):
			a = TAU * k / 8
			EX._add(extra, c + rt * math.cos(a) * 0.36 + up * math.sin(a) * 0.55 - fwd * 0.08, GORE2, WOUND_A)
		for k in range(8):
			extra["f"].append((base, base + 1 + k, base + 1 + (k + 1) % 8))
		for k in range(3):
			for sd_ in (-1.0, 1.0):
				hh = T.hash1(sd * 5 + k * 3 + sd_)
				b0 = c + up * (-0.3 + 0.3 * k) + rt * sd_ * 0.08
				tip = b0 + rt * sd_ * (0.3 + 0.15 * hh) - fwd * (0.25 + 0.15 * hh)
				bb = len(extra["p"])
				uu, vv = T.ring_frame((tip - b0).normalized(), None, V(0, 1, 0))
				for j in range(3):
					a = TAU * j / 3
					EX._add(extra, b0 + (uu * math.cos(a) + vv * math.sin(a)) * 0.04, EX.BONE, WOUND_A)
				EX._add(extra, tip, EX.BONE, WOUND_A)
				extra["f"] += [(bb, bb + 1, bb + 3), (bb + 1, bb + 2, bb + 3), (bb + 2, bb, bb + 3)]
	if o.get("sacs"):
		# the burst sacs: a torn gory hollow on that flank
		s = o["sacs"][0]
		Mb = mats["body"]
		c = Mb @ (L.CLUS_C[s] + V(s * 0.05, 0, 0))
		out = (Mb.to_3x3() @ V(s, 0, 0)).normalized()
		u, vv = T.ring_frame(out, None, V(0, 1, 0))
		base = len(extra["p"])
		EX._add(extra, c - out * 0.05, GORE, WOUND_A)
		for k in range(8):
			a = TAU * k / 8
			EX._add(extra, c + (u * math.cos(a) * 0.3 + vv * math.sin(a) * 0.55) + out * 0.06, (0.5, 0.56, 0.4), WOUND_A)
		for k in range(8):
			extra["f"].append((base, base + 1 + k, base + 1 + (k + 1) % 8))
	used = sorted({i for f in tris for i in f})
	ys = [P[i].y for i in used] + [q.y for q in extra["p"]]
	y0, y1 = min(ys), max(ys)
	kh = min(1.0, 1.25 / max(y1 - y0, 1e-3))
	out = {"p": [], "c": [], "a": [], "part": [], "surf": [], "uv": [], "vc": [], "f": []}
	remap = {}
	for i in used:
		remap[i] = len(out["p"])
		q = P[i]
		out["p"].append(V(q.x, (q.y - y0) * kh, q.z))
		eye = m.att["kind"][i] == L.K_EYE
		out["c"].append(T.mixc(m.col[i], DULL, 0.65) if eye else m.col[i])  # (the eyes: dull, filmed over)
		out["a"].append(m.alpha[i])
		out["part"].append(m.att["part"][i])
		out["surf"].append(L.SURF_SKIN if eye else m.att["surf"][i])
		out["uv"].append(m.vuv[i])
		out["vc"].append(1.0 if eye else 0.0)
	out["f"] = [(remap[a], remap[b], remap[c]) for a, b, c in tris]
	base = len(out["p"])
	for j, q in enumerate(extra["p"]):
		out["p"].append(V(q.x, (q.y - y0) * kh, q.z))
		out["c"].append(extra["c"][j])
		out["a"].append(extra["a"][j])
		out["part"].append(0.0)
		out["surf"].append(L.SURF_SKIN)
		out["uv"].append(Vector((0, 0)))
		out["vc"].append(1.0)
	out["f"] += [(base + a, base + b, base + c) for a, b, c in extra["f"]]
	skin = [t for t in out["f"] if max(t) < base]
	gore = [t for t in out["f"] if max(t) >= base]
	skin = EX.decimate_onto(out["p"], skin, out["uv"], o["tris"])
	out["f"] = skin + gore
	print("LASER v2 corpse %s: %d tris, %.2f m high" % (o["name"], len(out["f"]), (y1 - y0) * kh))
	return out


def death_mats():
	return solve(pose_death(1.0))


# --- review media ------------------------------------------------------------------------------------------
def frozen_copy(mesh_ob, name, loc, yaw=0.0):
	"""A static copy of the deformed mesh as it is now (for groups and the scale line-up)."""
	dg = bpy.context.evaluated_depsgraph_get()
	me = bpy.data.meshes.new_from_object(mesh_ob.evaluated_get(dg))
	ob = bpy.data.objects.new(name, me)
	bpy.context.scene.collection.objects.link(ob)
	ob.location = loc
	ob.rotation_euler = (0, 0, yaw)
	return ob


def tank_beside(path, at):
	"""The Tank-class v2 from its .blend, for scale."""
	if not os.path.exists(path):
		return None
	with bpy.data.libraries.load(path, link=False) as (src, dst):
		dst.objects = [n for n in src.objects if n.startswith("tank_v2")]
	tank = None
	for ob in dst.objects:
		if ob is None:
			continue
		bpy.context.scene.collection.objects.link(ob)
		if ob.type == 'MESH':
			tank = ob
	if tank is not None:
		rig = tank.parent
		(rig or tank).location = at
	return tank


def review(mesh_ob, arm, acts, rd):
	cam = T.setup_scene()
	sc = bpy.context.scene
	sc.render.resolution_x, sc.render.resolution_y = 900, 900
	os.makedirs(rd, exist_ok=True)
	vatlib.use_action(arm, acts["idle"])
	sc.frame_set(1)
	L.render_views(rd)
	# the firing pose, the death's end
	vatlib.use_action(arm, acts["fire"])
	sc.frame_set(36)
	T.look(cam, V(-4.6, 2.4, -6.4), V(0, 2.0, 0), 50)
	vatlib.render_still(os.path.join(rd, "fire.png"))
	T.look(cam, V(-0.6, 3.1, -2.6), V(0, 3.0, -0.2), 50)
	vatlib.render_still(os.path.join(rd, "fire_eyes.png"))
	vatlib.use_action(arm, acts["death"])
	sc.frame_set(24)
	T.look(cam, V(-4.8, 3.2, -4.8), V(0, 0.6, 0.4), 50)
	vatlib.render_still(os.path.join(rd, "death_end.png"))
	# beside the Tank-class v2 for scale
	vatlib.use_action(arm, acts["idle"])
	sc.frame_set(1)
	tank = tank_beside(os.path.join(L.ROOT, "docs/art/beta/blender/tank_v2.blend"), BL3(V(4.4, 0, 0.4)))
	sc.render.resolution_x, sc.render.resolution_y = 1200, 800
	T.look(cam, V(-2.0, 2.4, -11.0), V(2.2, 1.7, 0), 45)
	vatlib.render_still(os.path.join(rd, "scale_tank.png"))
	if tank is not None:
		(tank.parent or tank).hide_render = True
		tank.hide_render = True
	# a group of six, each at its own moment (idle, walking, firing)
	mesh_ob.hide_render = True
	cps = []
	spots = [(-3.2, 1.0, "idle", 9, 0.3), (0.2, 0.0, "fire", 36, -0.1), (3.6, 1.6, "walk", 5, 0.2), (-1.6, 4.4, "walk", 15, -0.25),
		(2.2, 5.2, "idle", 50, 0.5), (-4.8, 6.0, "fire", 20, 0.1)]
	for i, (x, z, cy, fr, yaw) in enumerate(spots):
		vatlib.use_action(arm, acts[cy])
		sc.frame_set(fr)
		cps.append(frozen_copy(mesh_ob, "grp%d" % i, BL3(V(x, 0, z)), yaw))
	sc.render.resolution_x, sc.render.resolution_y = 1200, 800
	T.look(cam, V(-3.5, 3.4, -11.5), V(-0.2, 1.8, 3.0), 40)
	vatlib.render_still(os.path.join(rd, "group6.png"))
	for o in cps:
		bpy.data.objects.remove(o)
	mesh_ob.hide_render = False


def BL3(p):
	return Vector((p.x, p.z, p.y))


def clip(mesh_ob, arm, acts, out_dir, seq, res=(800, 600)):
	cam = T.setup_scene() if bpy.context.scene.camera is None else bpy.context.scene.camera
	sc = bpy.context.scene
	sc.render.resolution_x, sc.render.resolution_y = res
	T.look(cam, V(-5.2, 2.6, -6.8), V(0, 1.8, 0), 45)
	fr_dir = os.path.join(out_dir, "frames")
	os.makedirs(fr_dir, exist_ok=True)
	n = 0
	for name, loops, hold in seq:
		cy = [c for c in CYCLES if c[0] == name][0]
		vatlib.use_action(arm, acts[name])
		frames = cy[2]
		total = frames * loops if cy[4] else frames
		for k in list(range(total)) + [frames - 1] * hold:
			sc.frame_set((k % frames) + 1)
			vatlib.render_still(os.path.join(fr_dir, "f%04d.png" % n))
			n += 1
	mp4 = os.path.join(out_dir, "laser_v2_cycles.mp4")
	subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-framerate", str(FPS), "-i", os.path.join(fr_dir, "f%04d.png"),
		"-c:v", "libx264", "-pix_fmt", "yuv420p", "-crf", "20", mp4])
	print("clip", mp4, n, "frames")


def main():
	bpy.ops.wm.read_factory_settings(use_empty=True)
	m, img = L.build(_arg("--tex"))
	rest_info()
	print("LASER v2 vertices %d (split), tris %d, bones %d" % (len(m.p), m.tris(), len(L.JOINTS)))
	mesh_ob = TX.to_object("laser_v2", m, material=TX.tex_material(img, "laser_v2"))
	arm = A.build_armature(L.JOINTS, "laser_v2_rig")
	A.skin(mesh_ob, arm)
	rig, acts = key_cycles(arm)
	out = _arg("--out")
	if out:
		P = bake(m, mesh_ob, arm, acts, out)
		mats = death_mats()
		for o in CORPSES:
			cm = corpse(m, P, mats, o)
			d = os.path.join(out, "corpse_" + o["name"])
			os.makedirs(d, exist_ok=True)
			EX.write_static(cm, os.path.join(d, "mesh.json"))
	rd = _arg("--render")
	if rd:
		review(mesh_ob, arm, acts, rd)
	cd = _arg("--clip")
	if cd:
		seq = [("idle", 1, 0), ("walk", 3, 0), ("fire", 1, 18), ("death", 1, 12)]
		clip(mesh_ob, arm, acts, cd, seq)
	bl = _arg("--blend")
	if bl:
		os.makedirs(os.path.dirname(bl), exist_ok=True)
		img.pack()
		bpy.ops.wm.save_as_mainfile(filepath=bl)


if __name__ == "__main__":
	main()
