"""The Tank-class v2's armature, its authored cycles, the VAT bake and the review clip.

  blender -b --factory-startup --python tools/blender/tank_v2_anim.py -- [--out DIR] [--clip DIR] [--blend PATH]

The armature comes from the joints tank_v2 records as it builds the live model (root, body, jaw,
stalk -> bulb, per arm upperarm -> forearm -> hand -> four two-bone fingers and a thumb, six legs
thigh -> shin), the mesh skinned by the bone weights each piece carries. The cycles are authored as
poses in code (Godot's frame, metres; the body's rigid move, IK for the legs and the arms, curls for
the fingers) and keyed on the armature through vatlib.Rig:

  idle    breathing, the sensor stalk snapping round, the jaw working, the fingers flexing      (loop)
  walk    the scuttle: two tripods of legs, the arms pawing, a twice-a-stride bob              (loop)
  run     the charge: low, nose down, the six legs in a fast front-to-back ripple, the arms
          reaching and clawing forward, the body surging, the mouth open                        (loop)
  crouch  the pounce's wind-up: down low, knees up, arms drawn back, the jaw opening           (one-shot)
  air     the leap, by reach 0..1: tucked off the launch -> arms, legs and mouth flung wide    (one-shot)
  land    the impact: slammed down, then up                                                    (one-shot)
  cling   clinging to a hull (mesh -y) and eating it, on BetaMeshes.chew_s's clock: the lunge
          (jaw gaping), the bite (0.27), the tear (worried, 0.30-0.60, scraps at 0.37), chewing   (loop)
  death   thrashing, then curling up dead                                                       (one-shot)

The bake (data/tank_v2_*.bin/json, read by BetaMeshes): the rest mesh split along its UV seams, each
vertex keeping its VAT column (the vertex it was split from), and per cycle frame every column's
position (half floats) and normal (bytes), Godot's frame, divided by TANK_SCALE like the mesh.
"""
import json
import math
import os
import struct
import sys

import bpy
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import tank_v2 as T  # noqa: E402
import tank_v2_tex as TX  # noqa: E402
import vatlib  # noqa: E402

ROOT = T.ROOT
argv = T.argv
_arg = T._arg
V = T.V
FPS = 24
TANK_SCALE = 1.25

# Godot <-> Blender (a swap of y and z: its own inverse; a reflection, so conjugating keeps rotations proper)
C4 = Matrix(((1, 0, 0, 0), (0, 0, 1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))


def to_bl(M):
	return C4 @ M @ C4


def F(h, t, hint):
	return vatlib.frame(Vector(h), Vector(t), Vector(hint))


def rot(axis, ang):
	return Matrix.Rotation(ang, 4, Vector(axis).normalized())


def about(p, R):
	return Matrix.Translation(p) @ R @ Matrix.Translation(-p)


def euler(pitch=0.0, yaw=0.0, roll=0.0):
	"""Godot frame: pitch about x (+: the front, -z, up), yaw about y (+: turning to -x... its left),
	roll about z."""
	return rot((0, 1, 0), yaw) @ rot((1, 0, 0), pitch) @ rot((0, 0, 1), roll)


def smooth(e0, e1, x):
	return T.smooth(e0, e1, x)


def lerp(a, b, t):
	return a + (b - a) * t


def snap(t, n, seed):
	"""A held value that flicks to a new one n times a cycle (looping), -1..1."""
	x = t * n
	i = math.floor(x)
	f = x - i
	a = T.hash1(seed + (i % n) * 7.31) * 2 - 1
	b = T.hash1(seed + ((i + 1) % n) * 7.31) * 2 - 1
	return lerp(a, b, smooth(0.0, 0.18, f))


# --- the armature ---------------------------------------------------------------------------------------
def build_armature(J=None, name="tank_v2_rig"):
	"""The armature from recorded joints (name -> (head, tail, roll hint, parent), Godot frame): the
	Tank-class's (tank_v2.JOINTS) by default; another model passes its own (laser_v2_anim)."""
	J = T.JOINTS if J is None else J
	ad = bpy.data.armatures.new(name)
	ao = bpy.data.objects.new(name, ad)
	bpy.context.scene.collection.objects.link(ao)
	bpy.context.view_layer.objects.active = ao
	ao.select_set(True)
	bpy.ops.object.mode_set(mode='EDIT')
	eb = {}
	for name, (h, t, hint, parent) in J.items():
		b = ad.edit_bones.new(name)
		b.head = T.BL(h)
		b.tail = T.BL(t)
		b.align_roll(T.BL(hint))
		eb[name] = b
	for name, (h, t, hint, parent) in J.items():
		if parent:
			eb[name].parent = eb[parent]
			eb[name].use_connect = False
	bpy.ops.object.mode_set(mode='OBJECT')
	return ao


def skin(mesh_ob, arm_ob):
	md = mesh_ob.modifiers.new("arm", 'ARMATURE')
	md.object = arm_ob
	mesh_ob.parent = arm_ob


# --- posing (Godot frame) ---------------------------------------------------------------------------------
class Pose:
	"""One frame's pose: the body's rigid move, the jaw, the sensor, each foot's target (world), each
	wrist's target and hand direction (in the body's frame), the finger curls."""

	def __init__(self):
		self.off = V(0, 0, 0)
		self.pitch = self.yaw = self.roll = 0.0
		self.jaw = 0.0
		self.stalk = (0.0, 0.0)  # pitch, yaw
		self.bulb = (0.0, 0.0)
		self.feet = {}           # (k, side) -> world target (default: rest)
		self.lift_pole = {}      # (k, side) -> extra knee lift
		self.wrist = {}          # side -> body-frame target
		self.hand_pitch = {1.0: 0.0, -1.0: 0.0}
		self.hand_yaw = {1.0: 0.0, -1.0: 0.0}
		self.fore_roll = {1.0: 0.0, -1.0: 0.0}
		self.thumb_swing = {1.0: 0.0, -1.0: 0.0}  # (the thumb swung across the palm, opposing the fingers: the grasp's)
		self.thumb_curl = {1.0: 0.0, -1.0: 0.0}  # (its tip curled on top of what the curl gives it)  # (the forearm turned about its own axis: the palm round, THE FEEDING's grasp)
		self.curl = {1.0: 0.0, -1.0: 0.0}
		self.spread = {1.0: 0.0, -1.0: 0.0}
		self.elbow_pole = {1.0: V(0.6, 1.0, 0.15), -1.0: V(-0.6, 1.0, 0.15)}


def sx(side):
	return "L" if side > 0 else "R"


REST = {}


def rest_info():
	J = T.JOINTS
	for side in (1.0, -1.0):
		s = sx(side)
		for k in range(3):
			REST[("hip", k, side)] = J["thigh%d.%s" % (k, s)][0]
			REST[("knee", k, side)] = J["thigh%d.%s" % (k, s)][1]
			REST[("foot", k, side)] = J["shin%d.%s" % (k, s)][1]
		REST[("sh", side)] = J["upperarm." + s][0]
		REST[("el", side)] = J["upperarm." + s][1]
		REST[("wr", side)] = J["forearm." + s][1]
		REST[("kn", side)] = J["hand." + s][1]


def body_matrix(p):
	return Matrix.Translation(p.off) @ about(T.BODY_PIVOT + Vector((0, T.LEG_LIFT, 0)), euler(p.pitch, p.yaw, p.roll))


def solve(p):
	"""-> {bone: 4x4 rest->posed, Godot frame}"""
	J = T.JOINTS
	out = {"root": Matrix.Identity(4)}
	Mb = body_matrix(p)
	out["body"] = Mb
	out["jaw"] = Mb @ about(J["jaw"][0], rot((1, 0, 0), -p.jaw))
	Ms = Mb @ about(J["stalk"][0], euler(p.stalk[0], p.stalk[1], 0.0))
	out["stalk"] = Ms
	out["bulb"] = Ms @ about(J["bulb"][0], euler(p.bulb[0], p.bulb[1], 0.0))
	R3 = Mb.to_3x3()
	for side in (1.0, -1.0):
		s = sx(side)
		# legs: IK from the (moved) hip to the foot's target, the knee up and out
		for k in range(3):
			hip0, knee0, foot0 = REST[("hip", k, side)], REST[("knee", k, side)], REST[("foot", k, side)]
			hip = Mb @ hip0
			foot = p.feet.get((k, side), foot0)
			la = (knee0 - hip0).length
			lb = (foot0 - knee0).length
			pole = (V(side, 1.4 + p.lift_pole.get((k, side), 0.0), 0.0)).normalized()
			knee = vatlib.two_bone_ik(hip, foot, la, lb, pole)
			th, sh_ = "thigh%d.%s" % (k, s), "shin%d.%s" % (k, s)
			out[th] = F(hip, knee, V(0, 1, 0)) @ F(hip0, knee0, V(0, 1, 0)).inverted()
			hint = V(side, 0, 0)
			out[sh_] = F(knee, foot, hint) @ F(knee0, foot0, hint).inverted()
		# arms: IK from the shoulder to the wrist's target (body frame), the elbow up and out
		sh0, el0, wr0, kn0 = REST[("sh", side)], REST[("el", side)], REST[("wr", side)], REST[("kn", side)]
		shw = Mb @ sh0
		wrw = Mb @ p.wrist.get(side, wr0)
		la = (el0 - sh0).length
		lb = (wr0 - el0).length
		elw = vatlib.two_bone_ik(shw, wrw, la, lb, R3 @ p.elbow_pole[side])
		ua, fa, hd = "upperarm." + s, "forearm." + s, "hand." + s
		out[ua] = F(shw, elw, V(0, 0, -1)) @ F(sh0, el0, V(0, 0, -1)).inverted()
		hint = V(side, 0, 0)
		hint_p = R3 @ hint
		if p.fore_roll[side] != 0.0:
			hint_p = Matrix.Rotation(p.fore_roll[side] * side, 3, (wrw - elw).normalized()) @ hint_p
		out[fa] = F(elw, wrw, hint_p) @ F(el0, wr0, hint).inverted()
		# the hand: the forearm's carried on, pitched (+: the fingers up) and turned
		Mf = out[fa]
		Mh = Mf @ about(wr0, euler(p.hand_pitch[side], p.hand_yaw[side] * side, 0.0))
		out[hd] = Mh
		across = J["finger0_1." + s][2]
		for i in range(4):
			f1, f2 = "finger%d_1.%s" % (i, s), "finger%d_2.%s" % (i, s)
			b0, k1 = J[f1][0], J[f1][1]
			c = p.curl[side] * (0.9 + 0.2 * T.hash1(i * 3.7 + side))
			spr = p.spread[side] * (i - 1.5) * 0.25
			M1 = Mh @ about(b0, rot(across, CURL_SIGN[side] * c * 0.8) @ rot(J[hd][0] - J[hd][1], 0.0) @ rot((0, 1, 0), spr * side))
			out[f1] = M1
			out[f2] = M1 @ about(k1, rot(across, CURL_SIGN[side] * c * 1.0))
		t1, t2 = "thumb_1." + s, "thumb_2." + s
		palm_ax = (J[hd][1] - J[hd][0]).normalized()
		Mt = Mh @ about(J[t1][0], rot(palm_ax, p.thumb_swing[side] * side) @ rot(across, CURL_SIGN[side] * p.curl[side] * 0.6))
		out[t1] = Mt
		out[t2] = Mt @ about(J[t2][0], rot(across, CURL_SIGN[side] * (p.curl[side] * 0.7 + p.thumb_curl[side])))
	return out


CURL_SIGN = {1.0: 1.0, -1.0: 1.0}


def find_curl_sign():
	"""Which way round the knuckle axis closes a finger toward the palm (the palm's down side)."""
	J = T.JOINTS
	for side in (1.0, -1.0):
		s = sx(side)
		b0, k1, hint, _p = J["finger1_1." + s]
		k3 = J["finger1_2." + s][1]
		wr, kn = J["hand." + s][0], J["hand." + s][1]
		pd = (kn - wr).normalized()
		across = hint
		pn = across.cross(pd).normalized()
		if pn.y < 0:
			pn = -pn
		down = -pn
		tip = k3 - b0
		moved = rot(across, 0.3).to_3x3() @ tip
		CURL_SIGN[side] = 1.0 if (moved - tip).dot(down) > 0 else -1.0


# --- the cycles ---------------------------------------------------------------------------------------------
def stance_swing(ph, d, L, h):
	"""A foot's offset along z (+: back) and its lift, ph 0..1 its own phase: planted (sliding back
	under the moving body) for the first d, then swung forward through the air."""
	ph %= 1.0
	if ph < d:
		return -L * 0.5 + L * (ph / d), 0.0
	u = (ph - d) / (1.0 - d)
	return L * 0.5 - L * smooth(0.0, 1.0, u), h * math.sin(math.pi * u)


def feet_gait(p, t, d, L, h, phase_of, spread=0.0):
	L *= T.LEG_K  # (longer legs, longer steps: the swarm then plays the cycle slower for the same speed)
	h *= T.LEG_K
	for side in (1.0, -1.0):
		for k in range(3):
			dz, lift = stance_swing(t + phase_of(k, side), d, L, h)
			f0 = REST[("foot", k, side)]
			p.feet[(k, side)] = V(f0.x + side * spread, lift, f0.z + dz)


def pose_idle(t):
	p = Pose()
	br = math.sin(t * math.tau)
	p.off = V(0, 0.035 * br, 0)
	p.pitch = 0.025 * br
	p.roll = 0.015 * math.sin(t * math.tau * 2 + 1.0)
	p.stalk = (0.22 * snap(t, 5, 1.0), 0.45 * snap(t, 4, 7.0))
	p.bulb = (0.15 * snap(t, 6, 3.0), 0.25 * snap(t, 7, 9.0))
	p.jaw = 0.08 + 0.12 * max(0.0, math.sin(t * math.tau * 3)) ** 2
	for side in (1.0, -1.0):
		w0 = REST[("wr", side)]
		sw = math.sin(t * math.tau + (0 if side > 0 else 2.0))
		p.wrist[side] = w0 + V(side * 0.05 * sw, 0.06 * sw, -0.06 * sw)
		p.curl[side] = 0.2 + 0.25 * (0.5 + 0.5 * math.sin(t * math.tau * 2 + side))
		p.hand_pitch[side] = 0.1 * sw
	return p


def pose_walk(t):
	p = Pose()
	feet_gait(p, t, 0.5, 0.8, 0.32, lambda k, side: 0.5 * ((k + (0 if side > 0 else 1)) % 2))
	p.off = V(0, 0.045 * math.cos(t * math.tau * 2), 0)
	p.roll = 0.05 * math.sin(t * math.tau)
	p.yaw = 0.035 * math.sin(t * math.tau + 0.6)
	p.pitch = 0.02 * math.sin(t * math.tau * 2)
	p.stalk = (0.08 * math.sin(t * math.tau * 2 + 1.3), 0.2 * snap(t, 2, 4.0))
	p.bulb = (0.06 * math.sin(t * math.tau * 2 + 2.0), 0.0)
	p.jaw = 0.1 + 0.18 * max(0.0, math.sin(t * math.tau * 4)) ** 3
	for side in (1.0, -1.0):
		w0 = REST[("wr", side)]
		ph = t * math.tau + (0.0 if side > 0 else math.pi)
		p.wrist[side] = w0 + V(0, 0.18 * max(0.0, math.cos(ph)), -0.22 * math.sin(ph))
		p.hand_pitch[side] = -0.15 * math.sin(ph)
		p.curl[side] = 0.3 + 0.25 * max(0.0, -math.sin(ph))
	return p


def pose_run(t):
	p = Pose()
	feet_gait(p, t, 0.42, 1.25, 0.42, lambda k, side: -k * 0.2 + (0.0 if side > 0 else 0.5), spread=0.12)
	p.off = V(0, -0.2 + 0.07 * math.cos(t * math.tau * 2), -0.1 * math.sin(t * math.tau * 2))
	p.pitch = -0.14 + 0.04 * math.sin(t * math.tau * 2 + 0.5)
	p.roll = 0.06 * math.sin(t * math.tau)
	p.stalk = (0.25 + 0.06 * math.sin(t * math.tau * 2 + 1.0), 0.0)  # (the pod held up, level)
	p.bulb = (0.1, 0.0)
	p.jaw = 0.35 + 0.15 * math.sin(t * math.tau * 2)
	for side in (1.0, -1.0):
		w0 = REST[("wr", side)]
		ph = t * math.tau + (0.0 if side > 0 else math.pi)
		reach = V(side * 0.1, -0.15, -0.6)
		p.wrist[side] = w0 + reach + V(0, 0.22 * max(0.0, math.cos(ph)), -0.35 * math.sin(ph))
		p.hand_pitch[side] = 0.25 - 0.35 * max(0.0, math.sin(ph))
		p.curl[side] = 0.15 + 0.6 * max(0.0, -math.sin(ph))  # (clawing at the ground ahead)
		p.spread[side] = 0.5
	return p


def pose_crouch(t):
	p = Pose()
	k = smooth(0.0, 0.85, t)
	p.off = V(0, -0.5 * k, 0.12 * k)
	p.pitch = -0.08 * k
	for side in (1.0, -1.0):
		for j in range(3):
			f0 = REST[("foot", j, side)]
			p.feet[(j, side)] = V(f0.x + side * 0.25 * k, 0.0, f0.z)
			p.lift_pole[(j, side)] = 1.5 * k
		w0 = REST[("wr", side)]
		p.wrist[side] = w0 + V(side * 0.15, 0.25, 0.45) * k
		p.curl[side] = 0.6 * k
		p.hand_pitch[side] = 0.3 * k
	p.jaw = 0.35 * k
	p.stalk = (-0.25 * k, 0.0)
	return p


def pose_air(t):
	"""t: the leap's progress (Swarm._air_pose, 0..1 over its first AIR_POSE_T s off the ground): a jumping
	spider's (the Developer 2026-11-15: "so it doesnt just look like he started hovering at you, maybe arms
	outstretched, legs together ... think jumping spider"):
	  push   (0 - ~0.2)   the legs straight down and back off the launch, the arms drawn in, nose up
	  glide  (~0.2 - 0.65) streamlined: both arms thrust out ahead together, hands open; the six legs drawn
	                       in together and trailing straight back under it; the body flat along the arc
	  grab   (0.65 - 1)   the arms thrown wide, fingers splayed, the front legs swung forward to grab,
	                       the mouth gaping, nose down onto the prey (held from here to the hit)."""
	p = Pose()
	wp = 1.0 - smooth(0.06, 0.3, t)
	wg = smooth(0.62, 0.95, t)
	wl = max(0.0, 1.0 - wp - wg)
	p.pitch = 0.22 * wp + 0.04 * wl - 0.24 * wg
	p.off = V(0, 0.0, 0.0)
	Mb = body_matrix(p)
	for side in (1.0, -1.0):
		for j in range(3):
			hip = REST[("hip", j, side)]
			L = (REST[("knee", j, side)] - hip).length + (REST[("foot", j, side)] - REST[("knee", j, side)]).length
			push = hip + V(side * 0.3 * L, -0.78 * L, (0.35 + 0.12 * j) * L)  # (straight down and back: the spring)
			trail = V(side * (0.32 + 0.06 * j), hip.y - 0.3 * L, hip.z + (0.72 + 0.04 * j) * L)  # (together, straight back)
			if j == 0:
				grab = hip + V(side * 0.55 * L, -0.35 * L, -0.62 * L)  # (the front pair swung forward to hook on)
			elif j == 1:
				grab = hip + V(side * 0.82 * L, -0.4 * L, -0.05 * L)
			else:
				grab = hip + V(side * 0.45 * L, -0.38 * L, 0.68 * L)
			p.feet[(j, side)] = Mb @ (push * wp + trail * wl + grab * wg)
			p.lift_pole[(j, side)] = 0.6 * wl
		sh0, w0 = REST[("sh", side)], REST[("wr", side)]
		A = (REST[("el", side)] - sh0).length + (w0 - REST[("el", side)]).length
		tuck = w0 + V(-side * 0.3, -0.2, 0.5)  # (drawn in to the chest off the launch)
		out = sh0 + V(-side * 0.12 * A, 0.22 * A, -1.0 * A)  # (outstretched ahead, together, a little up)
		wide = sh0 + V(side * 0.62 * A, 0.05 * A, -0.78 * A)  # (thrown wide to grab)
		p.wrist[side] = tuck * wp + out * wl + wide * wg
		p.curl[side] = 0.75 * wp + 0.1 * wl - 0.35 * wg
		p.spread[side] = 0.35 * wl + 1.0 * wg
		p.hand_pitch[side] = -0.1 * wl + 0.45 * wg
	p.jaw = 0.2 * wp + 0.35 * wl + 1.0 * wg
	p.stalk = (0.2 * wp - 0.2 * wl - 0.1 * wg, 0.0)
	return p


def pose_land(t):
	p = Pose()
	hit = smooth(0.0, 0.18, t) * (1.0 - smooth(0.25, 1.0, t))
	p.off = V(0, -0.42 * hit, -0.1 * hit)
	p.pitch = -0.15 * hit
	for side in (1.0, -1.0):
		for j in range(3):
			f0 = REST[("foot", j, side)]
			p.feet[(j, side)] = V(f0.x + side * 0.3 * hit, 0.0, f0.z - 0.1 * hit)
			p.lift_pole[(j, side)] = 1.2 * hit
		w0 = REST[("wr", side)]
		p.wrist[side] = w0 + V(side * 0.2, -0.5, -0.45) * hit
		p.curl[side] = 0.2 + 0.6 * hit
	p.jaw = 0.6 * (1.0 - smooth(0.0, 0.7, t)) + 0.1
	return p


HULL_Y = -0.85  # (the clingers' hull, in the mesh's own metres: BetaMeshes.CHEW_MOUTH's y)


def pose_cling(s):
	"""s: BetaMeshes.chew_s, the eating cycle: lunge, bite (CHEW_BITE 0.27), tear (scraps at
	CHEW_TEAR 0.37), chew. Mesh -y is the hull."""
	p = Pose()
	lunge = smooth(0.0, 0.25, s) * (1.0 - smooth(0.29, 0.5, s))
	tear = smooth(0.29, 0.4, s) * (1.0 - smooth(0.58, 0.95, s))
	gape = smooth(0.03, 0.22, s) * (1.0 - smooth(0.25, 0.285, s))
	chewing = smooth(0.6, 0.66, s) * (1.0 - smooth(0.93, 1.0, s))
	worry = tear * smooth(0.33, 0.4, s) * math.sin(s * math.tau * 9.0)
	p.off = V(0.03 * math.sin(s * math.tau * 23.0), -0.86 - 0.18 * lunge + 0.22 * tear, 0.2 * tear - 0.2 * lunge)
	p.pitch = -0.42 - 0.22 * lunge + 0.38 * tear + 0.08 * chewing
	p.yaw = 0.16 * worry
	p.roll = 0.05 * worry
	p.jaw = max(gape * 1.05, chewing * 0.35 * abs(math.sin((s - 0.6) * math.pi * 8.0)) ** 2) + 0.03
	p.stalk = (-0.35 * lunge + 0.3 * tear - 0.2, 0.0)
	for side in (1.0, -1.0):
		for j in range(3):
			f0 = REST[("foot", j, side)]
			p.feet[(j, side)] = V(f0.x * 0.95 + side * 0.2, HULL_Y - 0.05, f0.z * 0.8 + 0.1)
			p.lift_pole[(j, side)] = 1.6 + 0.4 * tear
		# the hands clamped on the hull either side of the mouth (they hold while the body heaves)
		Mb = body_matrix(p)
		target = V(side * 1.35, HULL_Y + 0.12, -1.15)
		p.wrist[side] = Mb.inverted() @ target
		p.hand_pitch[side] = -0.5
		p.curl[side] = 0.95 + 0.3 * tear
	return p

# --- the clingers' holds by where they are (the Developer 2026-10-16: "wrap around in a more interesting
# way depending on location"): the same eating clock as cling (BetaMeshes.chew_s: lunge, bite, tear,
# chew) on a hull of another shape, still with the plating's top at HULL_Y under the mouth. MechModel /
# FpArms pick one per spot (BetaMeshes.CLING_POSES). In the mesh's own metres; reach: legs ~2.1 m from
# the hip, arms ~2.5 m from the shoulder.
LIMB_R = 0.6        # cling_limb: round an arm, its axis along z, R under the top (the Kagerou's upper arm ~0.64 m / 1.125)
LEG_R = 1.0         # cling_leg: round a thigh or a shin (~1.0-1.2 m)
HEAD_W = 0.9        # cling_head: astride a head box this half-wide, its front face (the visor) at z HEAD_E
HEAD_E = -0.85
EDGE_E = -1.0       # cling_edge: on a wall (hull -y) hooked over its top edge, at z EDGE_E in front;
                    # the world's down is +z (behind it): the hind legs hang that way


def _chew(s):
	"""The eating cycle's beats (as pose_cling): lunge, tear, gape, chewing, worry."""
	lunge = smooth(0.0, 0.25, s) * (1.0 - smooth(0.29, 0.5, s))
	tear = smooth(0.29, 0.4, s) * (1.0 - smooth(0.58, 0.95, s))
	gape = smooth(0.03, 0.22, s) * (1.0 - smooth(0.25, 0.285, s))
	chewing = smooth(0.6, 0.66, s) * (1.0 - smooth(0.93, 1.0, s))
	worry = tear * smooth(0.33, 0.4, s) * math.sin(s * math.tau * 9.0)
	return lunge, tear, gape, chewing, worry


def _chew_body(p, s):
	lunge, tear, gape, chewing, worry = _chew(s)
	p.off = V(0.03 * math.sin(s * math.tau * 23.0), -0.86 - 0.18 * lunge + 0.22 * tear, 0.2 * tear - 0.2 * lunge)
	p.pitch = -0.42 - 0.22 * lunge + 0.38 * tear + 0.08 * chewing
	p.yaw = 0.16 * worry
	p.roll = 0.05 * worry
	p.jaw = max(gape * 1.05, chewing * 0.35 * abs(math.sin((s - 0.6) * math.pi * 8.0)) ** 2) + 0.03
	p.stalk = (-0.35 * lunge + 0.3 * tear - 0.2, 0.0)
	return lunge, tear, gape, chewing, worry


def _leg_len(k, side, slack):
	return ((REST[("knee", k, side)] - REST[("hip", k, side)]).length + (REST[("foot", k, side)] - REST[("knee", k, side)]).length) * slack


def _reach_leg(p, k, side, target, slack=0.96):
	"""target pulled back toward the hip until the leg can reach it (never a locked-straight leg)."""
	hip = body_matrix(p) @ REST[("hip", k, side)]
	L = _leg_len(k, side, slack)
	d = target - hip
	return hip + d * (L / d.length) if d.length > L else target


def _reach_arm(p, side, target_world, slack=0.97):
	"""A wrist target (world) -> the body frame, pulled in to the arm's reach."""
	Mb = body_matrix(p)
	sh = Mb @ REST[("sh", side)]
	L = ((REST[("el", side)] - REST[("sh", side)]).length + (REST[("wr", side)] - REST[("el", side)]).length) * slack
	d = target_world - sh
	t = sh + d * (L / d.length) if d.length > L else target_world
	return Mb.inverted() @ t


def _round(R, A, phi, x_sign, z, pad=0.04):
	"""A point on a cylinder (axis along z at height A, radius R + pad), phi from its top."""
	return V(x_sign * (R + pad) * math.sin(phi), A + (R + pad) * math.cos(phi), z)


def pose_cling_flat(s):
	"""On a broad plate (the chest, the back): spread-eagled, the legs splayed wide and high-kneed
	like a spider's, the claws dug in wide either side and kneading as it tears."""
	p = Pose()
	lunge, tear, gape, chewing, worry = _chew_body(p, s)
	p.off = p.off + V(0, -0.36, 0)  # (plastered on: the belly near the plate, the grin down on it)
	p.roll = p.roll + 0.06
	p.yaw = p.yaw + 0.08
	splay = ((-1.75, 2.0), (0.45, 2.3), (2.2, 1.95))
	for side in (1.0, -1.0):
		for j in range(3):
			z, x = splay[j]
			grip = 0.06 * math.sin(s * math.tau * 2.0 + j * 2.1 + side)  # (the feet shifting their grip)
			p.feet[(j, side)] = _reach_leg(p, j, side, V(side * x, HULL_Y - 0.03, z + grip))
			p.lift_pole[(j, side)] = 2.2 + 0.3 * tear
		knead = max(0.0, math.sin(s * math.tau * 2.0 + (0.0 if side > 0 else math.pi)))
		fwd = -0.45 if side > 0 else 0.35  # (one claw reached forward, one dug in by its face)
		p.wrist[side] = _reach_arm(p, side, V(side * (1.8 if side > 0 else 1.55), HULL_Y + 0.08 + 0.2 * knead * (1.0 - tear), -1.4 + fwd))
		p.hand_pitch[side] = -0.6 - 0.3 * tear
		p.curl[side] = 1.05 + 0.25 * tear - 0.3 * knead
		p.spread[side] = 0.6 * knead
		p.elbow_pole[side] = V(side * 1.0, 0.8, 0.2)
	return p


def _pose_wrap(s, R):
	"""Round a limb (axis along z under it, R): straddling its top, the six legs wrapped round under
	it (the knees bowed out), the arms hugging its sides, the claws curled under; squeezing as it tears."""
	p = Pose()
	lunge, tear, gape, chewing, worry = _chew_body(p, s)
	A = HULL_Y - R
	thick = R > 0.8
	p.off = p.off + V(0, -0.32 - (0.15 if thick else 0.0), 0)  # (the belly down on the limb: the plain cling's floats ~0.6 over its plate)
	p.pitch += 0.1
	p.roll = 0.09 * worry + 0.05 * math.sin(s * math.tau * 2.0)
	phis = (150.0, 178.0, 146.0) if not thick else (128.0, 132.0, 120.0)  # (thin: the middle pair right round under, the claws out the far side)
	zs = (-1.05, 0.4, 1.55)
	for side in (1.0, -1.0):
		for j in range(3):
			phi = math.radians(phis[j] + 8.0 * tear + 4.0 * math.sin(s * math.tau * 3.0 + j + side))
			z = zs[j] + 0.05 * math.sin(s * math.tau * 2.0 + j * 1.7)
			t = _round(R, A, phi, side, z)
			# (as far round as the leg reaches: the angle walked back up until it does)
			hip = body_matrix(p) @ REST[("hip", j, side)]
			L = _leg_len(j, side, 0.99 if j == 1 else 0.95)
			for _ in range(16):
				if (t - hip).length <= L:
					break
				phi -= math.radians(6.0)
				t = _round(R, A, phi, side, z)
			p.feet[(j, side)] = t
			p.lift_pole[(j, side)] = -1.3 if not thick else -1.8  # (thick: the knees out wide, the legs down its sides squeezing)
		# the arms round its sides ahead of the mouth, the claws closing under
		ang = math.radians((95.0 if not thick else 80.0) + 10.0 * tear)
		w = _round(R + (0.22 if not thick else 0.12), A, ang, side, -1.05)
		p.wrist[side] = _reach_arm(p, side, w)
		p.hand_pitch[side] = -1.15 - 0.2 * tear
		p.hand_yaw[side] = 0.35
		p.curl[side] = 1.3 + 0.2 * tear
		p.elbow_pole[side] = V(side * 1.0, 0.5, 0.0)
	return p


def pose_cling_limb(s):
	return _pose_wrap(s, LIMB_R)


def pose_cling_leg(s):
	return _pose_wrap(s, LEG_R)


def pose_cling_head(s):
	"""Astride a head: sat on its top, the legs draped down both sides gripping (the hind ones
	scrabbling), the hands hooked over the front edge raking down the visor, the mouth on the edge."""
	p = Pose()
	lunge, tear, gape, chewing, worry = _chew_body(p, s)
	p.pitch -= 0.3  # (hunched over the front, the shoulders down to the visor)
	p.off = p.off + V(0, -0.12, 0.25)
	drape = ((-0.45, 0.55), (0.35, 0.85), (1.15, 0.6))
	rake = smooth(0.3, 0.6, s) * (1.0 - smooth(0.75, 1.0, s))
	for side in (1.0, -1.0):
		for j in range(3):
			z, dn = drape[j]
			sc = 0.0
			if j == 2:
				sc = 0.14 * math.sin(s * math.tau * 4.0 + (0.0 if side > 0 else 1.9))  # (the hind feet scrabbling)
			p.feet[(j, side)] = _reach_leg(p, j, side, V(side * (HEAD_W + 0.07), HULL_Y - dn + sc, z))
			p.lift_pole[(j, side)] = 0.6
		ph = 0.0 if side > 0 else 0.25
		down = 0.35 * rake * (1.0 + 0.4 * math.sin(s * math.tau * 2.0 + ph * math.tau)) + (0.35 if side < 0 else 0.0)
		p.wrist[side] = _reach_arm(p, side, V(side * 0.42, HULL_Y - 0.3 - down, HEAD_E - 0.1))
		p.hand_pitch[side] = -1.55
		p.hand_yaw[side] = -0.55  # (the claws across the visor, in and down)
		p.curl[side] = 0.55 + 0.45 * rake
		p.spread[side] = 0.5 * (1.0 - rake)
		p.elbow_pole[side] = V(side * 1.2, 0.9, -0.3)
	return p


def pose_cling_edge(s):
	"""On a wall (the hull -y) under its top edge (z EDGE_E ahead): the hands hooked over the edge, the
	fore legs braced under it, the middle ones scrabbling on the face, the hind ones hanging (the
	world's down: +z) and kicking; the mouth on the edge."""
	p = Pose()
	lunge, tear, gape, chewing, worry = _chew_body(p, s)
	p.off = p.off + V(0, -0.1, 0.75)  # (hung below the lip: only the hands and forearms over it)
	p.pitch -= 0.05
	for side in (1.0, -1.0):
		o = 0.0 if side > 0 else 1.0
		p.feet[(0, side)] = _reach_leg(p, 0, side, V(side * 1.7, HULL_Y - 0.02, 0.1))
		p.lift_pole[(0, side)] = 1.2
		sc = math.sin(s * math.tau * 3.0 + o * 2.4)
		p.feet[(1, side)] = _reach_leg(p, 1, side, V(side * 2.0, HULL_Y + 0.25 * max(0.0, math.cos(s * math.tau * 3.0 + o * 2.4)), 1.3 + 0.35 * sc))
		p.lift_pole[(1, side)] = 1.6
		kick = math.sin(s * math.tau * 4.0 + o * 1.3)
		p.feet[(2, side)] = _reach_leg(p, 2, side, V(side * 1.0, HULL_Y + 0.4 + 0.25 * kick, 3.5 + 0.2 * math.sin(s * math.tau * 3.0 + o)), slack=0.99)
		p.lift_pole[(2, side)] = -0.6
		pull = 0.08 * tear
		p.wrist[side] = _reach_arm(p, side, V(side * 0.75, HULL_Y - 0.35 - pull, EDGE_E - 0.12), slack=0.995)
		p.hand_pitch[side] = -1.45
		p.curl[side] = 1.3 + 0.2 * tear
		p.elbow_pole[side] = V(side * 1.0, 1.0, 0.2)
	return p


# The hull each hold sits on (the review renders: tools/blender/tank_v2_anim.py --cling-render DIR),
# in the mesh's metres: ("plane" | "cyl" R | "head" | "edge").
CLING_HULLS = {"cling": ("plane",), "cling_flat": ("plane",), "cling_limb": ("cyl", LIMB_R), "cling_leg": ("cyl", LEG_R),
	"cling_head": ("head",), "cling_edge": ("edge",)}


def hull_object(kind):
	"""A grey stand-in for the plating the clinger is on (Godot frame -> Blender)."""
	k = kind[0]
	vs, fs = [], []
	if k == "plane":
		vs = [V(-4, HULL_Y, -4), V(4, HULL_Y, -4), V(4, HULL_Y, 4), V(-4, HULL_Y, 4)]
		fs = [(0, 1, 2, 3)]
	elif k == "cyl":
		R = kind[1]
		A = HULL_Y - R
		n = 32
		for i in range(n):
			a = math.tau * i / n
			for z in (-2.6, 3.4):
				vs.append(V(R * math.sin(a), A + R * math.cos(a), z))
		for i in range(n):
			j = (i + 1) % n
			fs.append((i * 2, j * 2, j * 2 + 1, i * 2 + 1))
	else:
		if k == "head":
			x0, x1, y0, y1, z0, z1 = -HEAD_W, HEAD_W, HULL_Y - 2.4, HULL_Y, HEAD_E, HEAD_E + 2.2
		else:
			x0, x1, y0, y1, z0, z1 = -3.5, 3.5, HULL_Y - 1.6, HULL_Y, EDGE_E, 4.5
		vs = [V(x, y, z) for x in (x0, x1) for y in (y0, y1) for z in (z0, z1)]
		fs = [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)]
	me = bpy.data.meshes.new("hull")
	me.from_pydata([tuple(T.BL(v)) for v in vs], [], fs)
	ob = bpy.data.objects.new("hull", me)
	bpy.context.scene.collection.objects.link(ob)
	mat = bpy.data.materials.new("hull")
	mat.use_nodes = True
	mat.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.32, 0.34, 0.36, 1)
	mat.node_tree.nodes["Principled BSDF"].inputs["Metallic"].default_value = 0.4
	mat.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.55
	me.materials.append(mat)
	return ob


def cling_render(mesh_ob, arm, acts, out_dir, frac=(0.3, 0.7)):
	"""Stills of each hold on its stand-in hull: three-quarter front, side, from behind-above and the
	front, at the bite and the chew."""
	cam = T.setup_scene()
	sc = bpy.context.scene
	sc.render.resolution_x = 800
	sc.render.resolution_y = 700
	g = bpy.data.objects.get("ground")
	if g:
		g.hide_render = True
	os.makedirs(out_dir, exist_ok=True)
	views = {"tq": (V(-5.4, 2.6, -5.6), V(0, -0.6, -0.2), 40), "side": (V(-7.5, 0.0, 0.0), V(0, -0.7, 0.2), 40),
		"back": (V(2.6, 4.6, 5.4), V(0, -0.6, 0.0), 40), "front": (V(0, 0.2, -7.5), V(0, -0.8, 0), 40)}
	wall_views = {"out": (V(-3.2, 0.4, 7.4), V(0, -0.4, 0), 40), "side": (V(-7.5, -0.4, 1.2), V(0, -0.5, 0), 40),
		"top": (V(-1.0, 6.5, 4.5), V(0, -0.4, 0), 40), "below": (V(-2.0, -7.0, 3.5), V(0, -0.6, 0), 40)}
	only = _arg("--cling-only")
	for name, hk in CLING_HULLS.items():
		if name not in acts or (only and name not in only.split(",")):
			continue
		h = hull_object(hk)
		vw = dict(views)
		if hk[0] == "cyl":
			vw["front"] = (V(0, HULL_Y - hk[1] + 0.3, -22.0), V(0, HULL_Y - hk[1] + 0.3, 0), 120)
			vw["rear"] = (V(0, HULL_Y - hk[1] + 0.3, 22.0), V(0, HULL_Y - hk[1] + 0.3, 0), 120)
		if hk[0] == "edge":
			# (stood up as on a wall: the creature's +z the world's down, its up out of the wall)
			M = to_bl(rot((1, 0, 0), math.pi * 0.5))
			arm.matrix_world = M
			h.matrix_world = M
			vw = wall_views
		cy = [c for c in CYCLES if c[0] == name][0]
		vatlib.use_action(arm, acts[name])
		for f in frac:
			sc.frame_set(int(round(f * cy[2])) % cy[2] + 1)
			for vn, (e, a, lens) in vw.items():
				T.look(cam, e, a, lens)
				T.render(os.path.join(out_dir, "%s_%02d_%s.png" % (name, int(f * 100), vn)))
		arm.matrix_world = Matrix.Identity(4)
		bpy.data.objects.remove(h)


def pose_death(t):
	p = Pose()
	th = 1.0 - smooth(0.4, 0.62, t)  # the thrash
	cu = smooth(0.42, 1.0, t)        # the curl
	w = math.sin(t * math.tau * 5.5)
	p.off = V(0.0, -0.75 * cu + 0.12 * th * abs(w), 0.0)
	p.roll = 0.3 * th * math.sin(t * math.tau * 3.0) + 0.28 * cu
	p.pitch = 0.15 * th * math.sin(t * math.tau * 4.0 + 1.0) - 0.12 * cu
	p.jaw = 0.9 * th * (0.6 + 0.4 * abs(math.sin(t * 30))) + 0.45 * cu
	p.stalk = (0.4 * th * math.sin(t * math.tau * 4.5) - 1.0 * cu, 0.35 * th * math.sin(t * math.tau * 3.1))
	p.bulb = (-0.3 * cu, 0.0)
	for side in (1.0, -1.0):
		for j in range(3):
			f0 = REST[("foot", j, side)]
			kick = th * math.sin(t * math.tau * (4.0 + j) + j * 1.7 + side)
			folded = V(side * 1.1, 0.25, 0.2 + 0.3 * j)
			alive = V(f0.x, 0.35 * max(0.0, kick), f0.z + 0.3 * kick)
			p.feet[(j, side)] = alive.lerp(folded, cu)
			p.lift_pole[(j, side)] = 1.0 * cu
		w0 = REST[("wr", side)]
		fl = th * math.sin(t * math.tau * 3.5 + side * 1.3)
		over = V(side * 0.75, 1.2, -1.25)  # (curled over the face)
		p.wrist[side] = (w0 + V(side * 0.4 * fl, 0.35 * fl, -0.3 * fl)).lerp(over, cu)
		p.curl[side] = 0.3 + 0.5 * th * abs(fl) + 0.9 * cu
	return p


def _death_thrash(p, t, th, side_legs=True):
	"""The shared thrash (death's first 40%): legs kicking, arms flailing, the jaw snapping, the stalk whipping."""
	w = math.sin(t * math.tau * 5.5)
	p.jaw = 0.9 * th * (0.6 + 0.4 * abs(math.sin(t * 30)))
	p.stalk = (0.4 * th * math.sin(t * math.tau * 4.5), 0.35 * th * math.sin(t * math.tau * 3.1))
	return w


def pose_death_fwd(t):
	"""(the Developer 2026-10-17: "tank class still falls over to one side when dying") Pitched forward onto
	its face: the forelegs buckle under it, the hind legs shove the rump up and slide out behind, the arms
	thrown out ahead and flat on the dirt, the jaw driven open into the ground, the stalk flopped forward."""
	p = Pose()
	th = 1.0 - smooth(0.4, 0.62, t)
	cu = smooth(0.38, 1.0, t)
	_death_thrash(p, t, th)
	p.off = V(0.0, -0.95 * cu, -0.35 * cu)
	p.pitch = -0.55 * cu + 0.12 * th * math.sin(t * math.tau * 4.0)
	p.roll = 0.06 * cu + 0.2 * th * math.sin(t * math.tau * 3.0)
	p.jaw += 0.75 * cu
	p.stalk = (p.stalk[0] + 0.9 * cu, p.stalk[1] + 0.25 * cu)
	p.bulb = (0.4 * cu, 0.0)
	for side in (1.0, -1.0):
		for j in range(3):
			f0 = REST[("foot", j, side)]
			kick = th * math.sin(t * math.tau * (4.0 + j) + j * 1.7 + side)
			alive = V(f0.x, 0.35 * max(0.0, kick), f0.z + 0.3 * kick)
			if j == 0:
				dead = V(f0.x * 0.75, 0.15, f0.z + 0.5)  # (buckled under the chest)
			else:
				dead = V(f0.x * (1.15 + 0.1 * j), 0.05, f0.z + 0.5 + 0.35 * j)  # (slid out behind)
			p.feet[(j, side)] = alive.lerp(dead, cu)
			p.lift_pole[(j, side)] = 0.6 * cu if j == 0 else -0.5 * cu
		w0 = REST[("wr", side)]
		fl = th * math.sin(t * math.tau * 3.5 + side * 1.3)
		ahead = V(side * 1.15, -0.9, -2.0)  # (flung out in front, flat on the ground)
		p.wrist[side] = (w0 + V(side * 0.4 * fl, 0.35 * fl, -0.3 * fl)).lerp(ahead, cu)
		p.curl[side] = 0.2 + 0.5 * th * abs(fl) + 0.35 * cu
	return p


def pose_death_back(t):
	"""Rearing up in the thrash and going over backwards: belly to the sky, the six legs curling up and in
	over it like a dead spider's, the arms folded across the chest, the head lolled back, the jaw slack."""
	p = Pose()
	th = 1.0 - smooth(0.4, 0.62, t)
	rear = smooth(0.15, 0.45, t) * (1.0 - smooth(0.45, 0.7, t))
	cu = smooth(0.45, 1.0, t)
	_death_thrash(p, t, th)
	p.off = V(0.0, -0.2 * cu + 0.3 * rear, 0.75 * cu)
	p.pitch = 0.35 * rear + 1.85 * cu  # (all the way over: belly up)
	p.roll = 0.12 * cu + 0.25 * th * math.sin(t * math.tau * 3.0)
	p.jaw += 0.55 * cu
	p.stalk = (p.stalk[0] - 0.9 * cu, p.stalk[1] - 0.3 * cu)
	p.bulb = (-0.5 * cu, 0.0)
	Mb = body_matrix(p)
	for side in (1.0, -1.0):
		for j in range(3):
			f0 = REST[("foot", j, side)]
			kick = th * math.sin(t * math.tau * (4.0 + j) + j * 1.7 + side)
			alive = V(f0.x, 0.35 * max(0.0, kick), f0.z + 0.3 * kick)
			# (curled up over the belly: a point above the hips, in the body's posed frame)
			hip = REST[("hip", j, side)]
			up = Mb @ V(hip.x * 1.1, hip.y - 1.3, hip.z * 0.9)  # (out of the belly, now facing the sky)
			dead = V(up.x, max(up.y, 0.6), up.z)
			p.feet[(j, side)] = alive.lerp(dead, cu)
			p.lift_pole[(j, side)] = 1.2 * cu
		w0 = REST[("wr", side)]
		fl = th * math.sin(t * math.tau * 3.5 + side * 1.3)
		fold = V(side * 0.35, 0.7, -0.9)  # (folded across the chest, body frame)
		p.wrist[side] = (w0 + V(side * 0.4 * fl, 0.35 * fl, -0.3 * fl)).lerp(fold, cu)
		p.curl[side] = 0.3 + 0.5 * th * abs(fl) + 0.7 * cu
	return p


def pose_death_crumple(t):
	"""The legs give all at once: it drops flat where it stands, the legs splayed out to the sides on the
	dirt, the arms flopped out wide, level, the stalk sagging down over its back."""
	p = Pose()
	th = 1.0 - smooth(0.32, 0.55, t)
	cu = smooth(0.3, 0.8, t)
	_death_thrash(p, t, th)
	p.off = V(0.0, -1.05 * cu + 0.06 * th * abs(math.sin(t * 40.0)), 0.0)
	p.pitch = -0.05 * cu + 0.1 * th * math.sin(t * math.tau * 4.0 + 1.0)
	p.roll = 0.05 * cu + 0.15 * th * math.sin(t * math.tau * 3.0)
	p.jaw += 0.5 * cu
	p.stalk = (p.stalk[0] - 0.6 * cu, p.stalk[1])
	p.bulb = (-0.2 * cu, 0.0)
	for side in (1.0, -1.0):
		for j in range(3):
			f0 = REST[("foot", j, side)]
			kick = th * math.sin(t * math.tau * (4.0 + j) + j * 1.7 + side)
			alive = V(f0.x, 0.35 * max(0.0, kick), f0.z + 0.3 * kick)
			dead = V(f0.x * 1.55, 0.05, f0.z * 1.2)  # (splayed flat)
			p.feet[(j, side)] = alive.lerp(dead, cu)
			p.lift_pole[(j, side)] = -0.9 * cu
		w0 = REST[("wr", side)]
		fl = th * math.sin(t * math.tau * 3.5 + side * 1.3)
		wide = V(side * 2.3, -0.75, -0.9)
		p.wrist[side] = (w0 + V(side * 0.4 * fl, 0.35 * fl, -0.3 * fl)).lerp(wide, cu)
		p.curl[side] = 0.3 + 0.5 * th * abs(fl) + 0.4 * cu
	return p


def pose_death_spin(t):
	"""Struck hard on one side: spun round a quarter turn on scrabbling legs as they give, it goes over onto its
	side, the legs underneath folded, the upper ones curling up in the air, the top arm flopped across its chest."""
	p = Pose()
	sp = smooth(0.0, 0.5, t)            # the spin
	go = smooth(0.25, 0.7, t)           # over onto its side
	cu = smooth(0.45, 1.0, t)           # the legs curling, settling
	scr = (1.0 - smooth(0.3, 0.55, t))  # scrabbling
	p.yaw = 1.5 * sp
	p.roll = -1.25 * go
	p.off = V(-0.55 * go, -0.55 * go + 0.1 * scr * abs(math.sin(t * 38.0)), 0.0)
	p.pitch = -0.08 * go
	p.jaw = 0.7 * (1.0 - cu) * (0.6 + 0.4 * abs(math.sin(t * 25.0))) + 0.45 * cu
	p.stalk = (-0.5 * cu, -0.6 * go)
	p.bulb = (-0.25 * cu, -0.2 * cu)
	Mb = body_matrix(p)
	for side in (1.0, -1.0):
		for j in range(3):
			f0 = REST[("foot", j, side)]
			step = scr * max(0.0, math.sin(t * math.tau * 5.0 + j * 2.1 + side))
			alive = Mb @ V(f0.x, f0.y, f0.z) + V(0, 0.4 * step, 0)
			hip = REST[("hip", j, side)]
			if side > 0:  # (the upper side: curled up in the air over it)
				dead = Mb @ V(hip.x + 0.5, hip.y - 0.9, hip.z * 0.8)
			else:  # (underneath: folded in on the ground)
				dead = Mb @ V(hip.x - 0.6, hip.y - 1.1, hip.z * 0.9)
			dead = V(dead.x, max(dead.y, 0.08), dead.z)
			p.feet[(j, side)] = alive.lerp(dead, cu)
			p.lift_pole[(j, side)] = 1.2 * cu
		w0 = REST[("wr", side)]
		top = V(-0.2, 0.9, -1.0) if side > 0 else V(-1.6, -0.6, -1.1)  # (flopped across the chest / out under it)
		p.wrist[side] = w0.lerp(top, go)
		p.curl[side] = 0.3 + 0.6 * cu
	return p


def pose_death_sit(t):
	"""No thrash, a slow death: it staggers back a step on shaking legs, the hind legs fold and it sits back on its
	haunches, nose up, arms hanging; then the forelegs give and it slumps forward, chin on the dirt, arms limp."""
	p = Pose()
	stg = smooth(0.0, 0.25, t) * (1.0 - smooth(0.25, 0.45, t))
	sit = smooth(0.2, 0.5, t)
	slp = smooth(0.55, 0.95, t)
	shake = (1.0 - sit) * math.sin(t * 60.0) * 0.05
	p.off = V(shake, -0.55 * sit - 0.5 * slp, 0.35 * smooth(0.0, 0.3, t) + 0.35 * sit - 0.35 * slp)
	p.pitch = 0.62 * sit * (1.0 - slp) - 0.3 * slp
	p.roll = 0.06 * slp + 0.05 * math.sin(t * 9.0) * stg
	p.jaw = 0.25 + 0.2 * sit + 0.3 * slp
	p.stalk = (-0.3 * sit * (1.0 - slp) + 0.85 * slp, 0.15 * slp)
	p.bulb = (0.35 * slp, 0.0)
	for side in (1.0, -1.0):
		for j in range(3):
			f0 = REST[("foot", j, side)]
			wob = stg * math.sin(t * math.tau * 3.0 + j + side) * 0.25
			alive = V(f0.x, 0.0, f0.z + 0.35 * smooth(0.0, 0.3, t) + wob)
			if j == 2:
				sat = V(f0.x * 1.15, 0.05, f0.z - 0.2)
			elif j == 1:
				sat = V(f0.x * 1.3, 0.05, f0.z + 0.1)
			else:
				sat = V(f0.x * 0.9, 0.0, f0.z + 0.2)
			slumped = V(f0.x * 1.35, 0.05, f0.z + (0.6 if j == 0 else 0.25))
			p.feet[(j, side)] = alive.lerp(sat, sit).lerp(slumped, slp)
			p.lift_pole[(j, side)] = (1.3 if j == 2 else 0.5) * sit - 0.6 * slp
		w0 = REST[("wr", side)]
		hang = w0 + V(-side * 0.15, -0.55, 0.15)
		limp = V(side * 0.7, -0.85, -1.55)  # (in front, between the forelegs, on the ground)
		p.wrist[side] = w0.lerp(hang, sit).lerp(limp, slp)
		p.curl[side] = 0.3 + 0.35 * sit
	return p


def pose_death_reach(t):
	"""Dying on its last lunge: a step forward reaching out with one arm, grasping at its prey; the legs fold under it
	on the far side and it goes down forward and over, the reaching arm left stretched out flat ahead, the fingers
	clutching once on the dirt."""
	p = Pose()
	lg = smooth(0.0, 0.3, t)
	dn = smooth(0.3, 0.7, t)
	cu = smooth(0.55, 1.0, t)
	clutch = smooth(0.72, 0.8, t) * (1.0 - smooth(0.82, 0.95, t))
	p.off = V(0.15 * dn, 0.12 * lg * (1.0 - dn) - 0.95 * dn, -0.55 * lg - 0.2 * dn)
	p.pitch = -0.12 * lg - 0.3 * dn
	p.roll = 0.42 * dn
	p.yaw = -0.18 * dn
	p.jaw = 0.5 * lg * (1.0 - dn) + 0.6 * dn
	p.stalk = (0.3 * lg + 0.4 * dn, 0.45 * dn)
	p.bulb = (0.25 * dn, 0.15 * dn)
	for side in (1.0, -1.0):
		for j in range(3):
			f0 = REST[("foot", j, side)]
			stp = lg * (1.0 - dn) * (0.45 if (j + (side > 0)) % 2 == 0 else 0.0)
			alive = V(f0.x, 0.3 * stp * (1.0 - lg), f0.z - 0.6 * lg)
			if side > 0:  # (the near side it falls onto: folded under)
				dead = V(f0.x * 0.8, 0.1, f0.z - 0.3 + 0.3 * j)
			else:
				dead = V(f0.x * 1.4, 0.05, f0.z - 0.1 + 0.35 * j)
			p.feet[(j, side)] = alive.lerp(dead, dn)
			p.lift_pole[(j, side)] = (0.9 if side > 0 else -0.6) * dn
		w0 = REST[("wr", side)]
		if side < 0:  # (the reaching arm)
			reach = V(-0.5, 1.0, -2.9)
			flat = V(-0.9, -0.7, -2.7)
			p.wrist[side] = w0.lerp(reach, lg).lerp(flat, dn)
			p.curl[side] = 0.6 * lg * (1.0 - dn) + 0.1 * dn + 0.75 * clutch
			p.spread[side] = 0.8 * lg * (1.0 - dn) + 0.5 * dn
			p.hand_pitch[side] = 0.2 * lg - 0.2 * dn
		else:  # (the other: under it as it falls)
			p.wrist[side] = w0.lerp(V(0.6, -0.8, -0.7), dn)
			p.curl[side] = 0.3 + 0.4 * cu
	return p


# THE FEEDING (the Developer 2026-11-12: "they grab them by the arms and feed them into their mouth chomping away for ~3
# chomps. The body should not be visible after"): one person grabbed round the chest from in front, lifted, tipped head
# first at the grin and fed in over three chomps, the body lunging into each; then the hands open and come back. The
# game holds the person between the hands (BetaFeed, scripts/beta_feed.gd: cycles.json "feed": the grip and the mouth
# per frame, when the hands close, the person's tilt, the bites) and bites a third off at each chomp.
FEED_FRAMES = 96  # (4 s at 24)
FEED_GRAB = 0.17
FEED_BITES = (0.5, 0.65, 0.8)
FEED_AT = V(0.0, 1.15, -2.5)   # the person's chest where the hands close (standing in front)
FEED_UP = V(0.0, 1.55, -2.15)  # lifted
FEED_IN = V(0.0, 1.2, -1.75)   # fed in, by the last chomp
# The grasp (the Developer 2026-11-12: "have the tanks hands actually grasp the body properly"): a hand each side of the
# chest, the wrist out and behind it so the hand runs forward along the flank, the forearm rolled so the palm faces
# the body, the fingers curled round its front.
GRASP_W = V(0.37, 0.05, 0.04)  # the wrist from the hold (x out to its side)
GRASP_ROLL = 1.1  # (the Developer 2026-11-12: "like its holding a can of coke but its a person"; "it looks like its scooping water": GPT's fix)
GRASP_YAW = -0.25
GRASP_PITCH = 0.7
GRASP_THUMB = 0.0  # (the thumb swung round the near side, opposing the fingers: the Developer's paint-over)
GRASP_THUMB_CURL = 0.0


def feed_tilt(t):
	"""0 upright (stood, grabbed) .. 1 tipped head first at the mouth."""
	return smooth(0.22, 0.4, t)


def feed_grip(t):
	"""Where the hands hold the person (Godot model frame), before the arms' reach clamps it."""
	if t < FEED_GRAB:
		return FEED_AT
	if t < 0.4:
		return FEED_AT.lerp(FEED_UP, smooth(FEED_GRAB + 0.02, 0.4, t))
	k = 0.0
	for b in FEED_BITES:
		k += smooth(b - 0.07, b, t) / len(FEED_BITES)  # (pushed in a step with each chomp)
	return FEED_UP.lerp(FEED_IN, k)


def pose_feed(t):
	p = Pose()
	reach = smooth(0.0, FEED_GRAB, t)
	back = smooth(0.84, 1.0, t)  # (done: the hands open and come home)
	lunge = 0.0
	snap = 0.0
	for b in FEED_BITES:
		lunge = max(lunge, smooth(b - 0.07, b - 0.01, t) * (1.0 - smooth(b + 0.01, b + 0.08, t)))
		snap = max(snap, smooth(b - 0.03, b, t) * (1.0 - smooth(b, b + 0.05, t)))
	hold = smooth(FEED_GRAB - 0.03, FEED_GRAB + 0.02, t) * (1.0 - back)
	lift = smooth(FEED_GRAB, 0.4, t)
	p.off = V(0.0, -0.28 * reach * (1.0 - lift) - 0.08 * lunge, -0.16 * lunge)
	p.pitch = -0.2 * reach * (1.0 - lift) - 0.04 * lift - 0.16 * lunge + 0.02 * back
	p.roll = 0.03 * math.sin(t * math.tau * 5.0) * hold
	p.yaw = 0.05 * math.sin(t * math.tau * 7.0) * lunge
	gape = smooth(0.25, 0.42, t) * (1.0 - smooth(FEED_BITES[-1], FEED_BITES[-1] + 0.04, t))
	chew = smooth(0.82, 0.86, t) * (1.0 - smooth(0.96, 1.0, t)) * abs(math.sin((t - 0.82) * math.pi * 12.0)) ** 2
	p.jaw = 0.1 + 0.85 * gape * (1.0 - snap) + 0.28 * chew
	p.stalk = (0.12 * lift - 0.25 * lunge - 0.15 * reach * (1.0 - lift), 0.12 * math.sin(t * math.tau * 3.0))
	p.bulb = (-0.1 * lunge, 0.0)
	Mb = body_matrix(p)
	g = feed_grip(t)
	for side in (1.0, -1.0):
		rest = Mb @ REST[("wr", side)]
		# the wrist out and behind the hold, the hand along the person's flank, palm in, fingers round the front
		w = g + V(side * GRASP_W.x, GRASP_W.y, GRASP_W.z)
		w = rest.lerp(w, reach * (1.0 - back))
		p.wrist[side] = _reach_arm(p, side, w)
		k = reach * (1.0 - back)
		p.fore_roll[side] = GRASP_ROLL * k
		p.hand_pitch[side] = GRASP_PITCH * k
		p.hand_yaw[side] = GRASP_YAW * k
		p.thumb_swing[side] = GRASP_THUMB * hold
		p.thumb_curl[side] = GRASP_THUMB_CURL * hold
		p.curl[side] = -0.3 * reach * (1.0 - hold) + 1.0 * hold + 0.2 * back
		p.spread[side] = 0.5 * reach * (1.0 - hold)
	return p


CYCLES = [
	# name, fn, frames, fps, loop, stride (m travelled a cycle, the swarm scales the rate by speed)
	("idle", pose_idle, 48, FPS, True, 0.0),
	("walk", pose_walk, 20, FPS, True, 1.6 * T.LEG_K),
	("run", pose_run, 14, FPS, True, 1.25 / 0.42 * T.LEG_K),
	("crouch", pose_crouch, 10, FPS, False, 0.0),
	("air", pose_air, 20, FPS, False, 0.0),  # (20: the jumping spider's three phases, 2026-11-15)
	("land", pose_land, 10, FPS, False, 0.0),
	("cling", pose_cling, 40, FPS, True, 0.0),
	("death", pose_death, 30, FPS, False, 0.0),
	# (after death, so the shader's TV_* stay put) the holds by where they cling, on cling's clock
	("cling_flat", pose_cling_flat, 40, FPS, True, 0.0),
	("cling_limb", pose_cling_limb, 40, FPS, True, 0.0),
	("cling_leg", pose_cling_leg, 40, FPS, True, 0.0),
	("cling_head", pose_cling_head, 40, FPS, True, 0.0),
	("cling_edge", pose_cling_edge, 40, FPS, True, 0.0),
	# (2026-10-17) the other deaths, each ending in its own corpse's pose (tank_v2_extra CORPSES "death"):
	# swarm.gdshader TV_DEATH_FWD.. (Vat.MAX_CYCLES: 16, all used)
	("death_fwd", pose_death_fwd, 30, FPS, False, 0.0),
	("death_back", pose_death_back, 30, FPS, False, 0.0),
	("death_crumple", pose_death_crumple, 30, FPS, False, 0.0),
	# (2026-11-12, past the old 16: Vat.MAX_CYCLES 20) swarm.gdshader TV_FEED
	("feed", pose_feed, FEED_FRAMES, FPS, False, 0.0),
	# (2026-11-16, the Developer: "do some more death styles for tank class now") three without the thrash, each its own
	# corpse (tank_v2_extra CORPSES dead6..8): swarm.gdshader TV_DEATH_SPIN / SIT / REACH (Vat.MAX_CYCLES 20: all used)
	("death_spin", pose_death_spin, 30, FPS, False, 0.0),
	("death_sit", pose_death_sit, 30, FPS, False, 0.0),
	("death_reach", pose_death_reach, 30, FPS, False, 0.0),
]


def sample_t(k, frames, loop):
	return k / frames if loop else k / max(frames - 1, 1)


# --- keying + baking ------------------------------------------------------------------------------------
def key_cycles(arm):
	rig = vatlib.Rig(arm)
	acts = {}
	for name, fn, frames, fps, loop, stride in CYCLES:
		act = vatlib.new_action(arm, "tank_" + name)
		rig.reset()
		for k in range(frames + (1 if loop else 0)):
			p = fn(sample_t(k % frames if loop else k, frames, loop))
			for b, M in solve(p).items():
				rig.set(b, to_bl(M))
			rig.key(k + 1)
		acts[name] = act
	return rig, acts


def evaluate(mesh_ob):
	dg = bpy.context.evaluated_depsgraph_get()
	ev = mesh_ob.evaluated_get(dg)
	me = ev.to_mesh()
	co = [0.0] * (len(me.vertices) * 3)
	me.vertices.foreach_get("co", co)
	ev.to_mesh_clear()
	return [Vector((co[i * 3], co[i * 3 + 2], co[i * 3 + 1])) for i in range(len(co) // 3)]  # (-> Godot)


def column_normals(m, pos, ncol, col_of):
	"""Normals per VAT column from the deformed split mesh's faces (welded across seams)."""
	acc = [Vector((0, 0, 0)) for _ in range(ncol)]
	for f in m.f:
		n = (pos[f[1]] - pos[f[0]]).cross(pos[f[2]] - pos[f[0]])
		for i in f:
			acc[col_of[i]] += n
	return [a.normalized() if a.length > 1e-12 else Vector((0, 1, 0)) for a in acc]


def custom0(m):
	"""Per vertex (the pack's extra "custom0", ARRAY_CUSTOM0 in Godot): the texture's u, v (Godot's v
	runs down), the shader rig's weight (the --tank-vat=off fallback), 1 where the vertex colour is
	the colour (gore, stumps, bone: no texture)."""
	out = []
	for i in range(len(m.p)):
		uv = m.vuv[i]
		vc = m.att["kind"][i] >= 9.0  # (gore, stumps, bone; the teeth and pits textured since their GPT tiles, 2026-11-13 - they were vertex colour, "too small for texels")
		out += [round(uv.x, 5), round(1.0 - uv.y, 5), round(m.att["rigw"][i], 4), 1.0 if vc else 0.0]
	return out


def write_pack_mesh(m, path, nrm=None, lod=None, low=None):
	"""mesh.json in vatlib's pack format (tools/vat_import.gd), plus "custom0"."""
	nrm = nrm or TX.vertex_normals(m)
	n = len(m.p)
	data = {"vertex_count": n,
		"verts": [round(c, 5) for q in m.p for c in (q.x, q.y, q.z)],
		"normals": [round(c, 4) for q in nrm for c in (q.x, q.y, q.z)],
		"colors": [round(c, 4) for i in range(n) for c in (m.col[i][0], m.col[i][1], m.col[i][2], m.alpha[i])],
		"uv": [c for i in range(n) for c in (m.att["part"][i], m.att["surf"][i])],
		"groups": [0] * n,
		"tris": [i for t in m.f for i in (t[0], t[2], t[1])],  # (Godot's clockwise front faces)
		"custom0": custom0(m)}
	# The LOD keys (Godot's mesh LOD "edge length" error, in m): the renderer takes a LOD once its key is
	# under mesh_lod_threshold (1 px) on screen; at 1080p and a ~75 degree view a key k switches at
	# about 700 k m (zoomed in: further, the renderer's own camera). mid 0.14 -> ~100 m, low 0.36 -> ~250 m;
	# the swarm's mid node (lod_bias ~0, past beta_near) always takes the lowest: the low LOD.
	if lod:
		data["lod_mid"] = lod
		data["lod_key"] = 0.14
	if low:
		data["lod_low"] = low
		data["lod_low_key"] = 0.36
	with open(path, "w") as fh:
		json.dump(data, fh)


def bake(m, mesh_ob, arm, acts, out_dir):
	"""A VAT pack in vatlib's format (docs/art/beta/vat_pipeline.md) for tools/vat_import.gd: the
	split mesh (one vertex per VAT column), each frame's positions in the mesh's metres (the game's
	size: no TANK_SCALE to apply after) and normals welded across the UV seams."""
	sc = bpy.context.scene
	os.makedirs(out_dir, exist_ok=True)
	col_of = m.att["src"]
	ncol = max(col_of) + 1
	import tank_v2_extra as EX
	mid, low = EX.lod_chain(m)
	if _arg("--lod-render"):
		lod_render(m, mesh_ob, [("full", None), ("mid", mid), ("low", low)], _arg("--lod-render"))
	write_pack_mesh(m, os.path.join(out_dir, "mesh.json"), lod=mid, low=low)
	meta = []
	row = 0
	mouth = {}
	with open(os.path.join(out_dir, "pos.bin"), "wb") as fp, open(os.path.join(out_dir, "nrm.bin"), "wb") as fn:
		for name, fn_, frames, fps, loop, stride in CYCLES:
			vatlib.use_action(arm, acts[name])
			for k in range(frames):
				sc.frame_set(k + 1)
				pos = evaluate(mesh_ob)
				cn = column_normals(m, pos, ncol, col_of)
				fp.write(struct.pack("<%df" % (len(pos) * 3), *[c for q in pos for c in (q.x, q.y, q.z)]))
				fn.write(struct.pack("<%df" % (len(pos) * 3), *[c for i in range(len(pos)) for c in (cn[col_of[i]].x, cn[col_of[i]].y, cn[col_of[i]].z)]))
				if name.startswith("cling") or name == "feed":
					mouth[(name, k)] = mouth_point(m, pos)
			meta.append({"name": name, "start": row, "frames": frames, "fps": fps, "loop": loop, "stride": stride})
			row += frames
	# where the bite lands on the hull (BetaMeshes.CHEW_MOUTH): the mouth at CHEW_BITE in the cling
	kb = int(round(0.27 * 40)) % 40
	info = {"vertex_count": len(m.p), "total_frames": row, "cycles": meta, "hull_y": HULL_Y,
		"chew_mouth": list(mouth.get(("cling", kb), V(0, 0, 0))), "mouth": list(T.MOUTH),
		"chew_mouths": {c[0]: [round(x, 3) for x in mouth.get((c[0], kb), V(0, 0, 0))] for c in CYCLES if c[0].startswith("cling")}}
	info["feed"] = feed_meta(lambda k: mouth[("feed", k)])
	with open(os.path.join(out_dir, "cycles.json"), "w") as fh:
		json.dump(info, fh, indent=1)
	print("VAT pack %d vertices x %d frames -> %s; the bite at %s" % (len(m.p), row, out_dir, info["chew_mouth"]))
	return info


def feed_meta(mouth_at):
	"""THE FEEDING's track for the game (BetaFeed): per frame the hold (between the two hands' knuckles), the mouth
	and the person's tilt; when the hands close; the chomps (fractions of the cycle)."""
	grip, mouths, tilt = [], [], []
	for k in range(FEED_FRAMES):
		t = sample_t(k, FEED_FRAMES, False)
		out = solve(pose_feed(t))
		kn = [out["hand." + sx(side)] @ REST[("kn", side)] for side in (1.0, -1.0)]
		g = (kn[0] + kn[1]) * 0.5
		grip.append([round(g.x, 3), round(g.y, 3), round(g.z, 3)])
		q = mouth_at(k)
		mouths.append([round(q.x, 3), round(q.y, 3), round(q.z, 3)])
		tilt.append(round(feed_tilt(t), 3))
	return {"len": FEED_FRAMES / FPS, "grab": FEED_GRAB, "bites": list(FEED_BITES), "grip": grip, "mouth": mouths, "tilt": tilt}


def lod_render(m, mesh_ob, lods, out_dir):
	"""Review stills of each LOD (rest pose) from the front and three-quarter, close and at range."""
	os.makedirs(out_dir, exist_ok=True)
	cam = T.setup_scene() if bpy.context.scene.camera is None else bpy.context.scene.camera
	mat = mesh_ob.data.materials[0] if mesh_ob.data.materials else None
	mesh_ob.hide_render = True
	for name, idx in lods:
		mm = TX.Model([])
		mm.p, mm.col, mm.alpha, mm.bw, mm.att, mm.uv = m.p, m.col, m.alpha, [{} for _ in m.p], m.att, None
		mm.f = m.f if idx is None else [(idx[i], idx[i + 2], idx[i + 1]) for i in range(0, len(idx), 3)]
		me = TX.blender_mesh("lod_" + name, mm, with_uv=False)
		uvl = me.uv_layers.new(name="UVMap")
		for pl in me.polygons:
			for li in pl.loop_indices:
				uvl.data[li].uv = m.vuv[me.loops[li].vertex_index]
		ca = me.color_attributes.new("Col", 'FLOAT_COLOR', 'POINT')
		ca.data.foreach_set("color", [c for i in range(len(m.p)) for c in (m.col[i][0], m.col[i][1], m.col[i][2], 1.0)])
		for pl in me.polygons:
			pl.use_smooth = True
		ob = bpy.data.objects.new("lod_" + name, me)
		bpy.context.scene.collection.objects.link(ob)
		if mat:
			me.materials.append(mat)
		for view, (e, a, lens) in (("front", (V(0, 1.7, -9.5), V(0, 1.45, 0), 50)), ("tq", (V(-6.2, 2.8, -6.6), V(0, 1.4, 0), 50))):
			T.look(cam, e, a, lens)
			T.render(os.path.join(out_dir, "%s_%s.png" % (name, view)))
		bpy.data.objects.remove(ob)
	mesh_ob.hide_render = False


def mouth_point(m, pos):
	"""The middle of the lower teeth's biting edge (where the bite lands)."""
	best = None
	for i in range(len(m.p)):
		if m.att["surf"][i] == T.SURF_TOOTH and m.att["part"][i] == 2.0:
			q = m.p[i]
			if abs(q.x) < 0.12 and (best is None or abs(q.y - T.MOUTH.y) < abs(m.p[best].y - T.MOUTH.y)):
				best = i
	return pos[best] if best is not None else V(0, 0, 0)


# --- the review clip ------------------------------------------------------------------------------------
def clip(mesh_ob, arm, acts, out_dir, seq):
	"""Render seq [(cycle, n_frames_to_render, loops)] from a 3/4 front camera, then ffmpeg."""
	cam = T.setup_scene()
	sc = bpy.context.scene
	sc.render.resolution_x = 960
	sc.render.resolution_y = 600
	if _arg("--clip-cam") == "face":
		T.look(cam, V(-0.3, 1.45, -4.6), V(0, 1.1, -1.0), 45)
	elif _arg("--clip-cam") == "side":
		T.look(cam, V(-12.5, 3.0, -0.6), V(0, 2.3, -0.6), 45)
	else:
		T.look(cam, V(-6.0, 2.4, -7.2), V(0, 1.3, 0), 45)
	os.makedirs(out_dir, exist_ok=True)
	n = 0
	for name, loops in seq:
		cy = [c for c in CYCLES if c[0] == name][0]
		vatlib.use_action(arm, acts[name])
		arm.location = (0, 0, -HULL_Y if name == "cling" else (1.3 if name == "air" else 0.0))  # (the clinger on a hull at the ground; the leap off it)
		frames = cy[2]
		total = frames * loops if cy[4] else frames
		for k in range(total):
			sc.frame_set((k % frames) + 1)
			T.render(os.path.join(out_dir, "f%04d.png" % n))
			n += 1
	return n


def main():
	bpy.ops.wm.read_factory_settings(use_empty=True)
	out = _arg("--out")
	m, img = T.build(int(_arg("--body-tris", "560")), _arg("--tex"))
	rest_info()
	find_curl_sign()
	print("TANK v2 vertices %d (split), tris %d, bones %d" % (len(m.p), m.tris(), len(T.JOINTS)))
	mesh_ob = TX.to_object("tank_v2", m, material=TX.tex_material(img))
	arm = build_armature()
	skin(mesh_ob, arm)
	rig, acts = key_cycles(arm)
	if out:
		bake(m, mesh_ob, arm, acts, out)
		import tank_v2_extra as EX
		this = sys.modules[__name__]
		for o in EX.CORPSES:
			cm = EX.corpse(this, m, o)
			d = os.path.join(out, "corpse_" + o["name"])
			os.makedirs(d, exist_ok=True)
			EX.write_static(cm, os.path.join(d, "mesh.json"))
		EX.export_hand(m, out)
	cr = _arg("--cling-render")
	if cr:
		cling_render(mesh_ob, arm, acts, cr)
	cd = _arg("--clip")
	if cd:
		import subprocess
		seq = [("run", 3), ("crouch", 1), ("air", 1), ("land", 1), ("walk", 2), ("cling", 1), ("death", 1), ("idle", 1)]
		only = _arg("--clip-seq")
		if only:
			seq = [(x.split(":")[0], int(x.split(":")[1])) for x in only.split(",")]
		clip(mesh_ob, arm, acts, os.path.join(cd, "frames"), seq)
		mp4 = os.path.join(cd, "tank_v2_cycles.mp4")
		subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-framerate", str(FPS), "-i", os.path.join(cd, "frames", "f%04d.png"),
			"-c:v", "libx264", "-pix_fmt", "yuv420p", "-crf", "20", mp4])
		print("clip", mp4)
	bl = _arg("--blend")
	if bl:
		img.pack()
		bpy.ops.wm.save_as_mainfile(filepath=bl)


if __name__ == "__main__":
	main()
