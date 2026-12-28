"""The Soldier-class v2's armature, its authored cycles, the VAT bake, its LODs, corpses and review media.

  blender -b --factory-startup --python tools/blender/soldier_v2_anim.py -- [--out PACK] [--tex PNG]
      [--render DIR] [--clip DIR] [--blend PATH]

The model is tools/blender/soldier_v2.py's; the armature comes from the joints it records (root, body,
a bone per abdomen lobe, the slit, chest -> neck1 -> neck2 -> head -> jaw, per side upperarm -> forearm
-> hand -> fingers, six stubby legs thigh -> shin), skinned by each piece's bone weights. The cycles
are poses in code (Godot's frame, metres; IK for the arms and legs) keyed on the armature through
vatlib.Rig, with the Tank-class v2's helpers (tank_v2_anim). Disposable infantry for rooting humans out
of small spaces (the Developer): it shambles in masses, searches, digs into openings, climbs a downed
TSF and bites; it does not leap.

  idle    breathing, the lobes pulsing, the dome swaying and snapping round, the mouth working,
          the fingers flexing on the ground                                                  (loop, 3 s)
  walk    the shamble: the bloated body carried on its six stubby legs (a ripple), the long arms
          knuckle-walking ahead of it, the dome bobbing                                (loop, 1 stride)
  run     the scuttle: low, lunging, the arms reaching far ahead and hauling                (loop)
  search  crouched, probing: the dome low and swinging, sniffing, an arm at a time reaching
          into a gap ahead and digging                                                    (loop, 3 s)
  strike  reaching up at its prey, the dome reared back, coiled and trembling, then snapping
          forward to bite (st 0: the bite; Swarm's bite cooldown, swarm.gdshader W_STRIKE_T)
                                                                                         (loop, 1.2 s)
  climb   clambering up a downed TSF: reared up against it, hand over hand, the bloated body
          heaved up, the stubby legs scrabbling, biting at it                             (loop, 1.5 s)
  death   a spasm, then the torso flops forward over the abdomen, arms and legs curl
                                                                           (one-shot, 1 s: DEATH_T)
  gape    the puppets' (BreachScene, CockpitDeath, SoldierInCam): arms reaching forward to grab,
          the mouth from shut (0) to gaping wide (1)                                       (one-shot)
"""
import json
import math
import os
import struct
import subprocess
import sys

import bpy
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import soldier_v2 as S  # noqa: E402
import laser_v2 as L  # noqa: E402
import tank_v2 as T  # noqa: E402
import tank_v2_anim as A  # noqa: E402
import tank_v2_extra as EX  # noqa: E402
import tank_v2_tex as TX  # noqa: E402
import vatlib  # noqa: E402

V = S.V
_arg = S._arg
FPS = 24
smooth = S.smooth
TAU = math.tau
SIDES = (1.0, -1.0)
sx = S.sx
WALK_STRIDE = 1.2
RUN_STRIDE = 3.0
STRIKE_T = 1.2  # swarm.gdshader W_STRIKE_T (Swarm's bite cooldown)


def bump(t, t0, w):
	d = min(abs(t - t0), abs(t - t0 + 1.0), abs(t - t0 - 1.0))
	return math.exp(-(d / w) ** 2)


class Pose:
	def __init__(self):
		self.off = V(0, 0, 0)
		self.pitch = self.yaw = self.roll = 0.0
		self.lobe = [1.0] * len(S.LOBES)
		self.slit = 1.0          # its width (1 rest)
		self.chest = [0.0, 0.0, 0.0]   # pitch, yaw, roll about the waist
		self.neck1 = [0.0, 0.0, 0.0]
		self.neck2 = [0.0, 0.0, 0.0]
		self.head = [0.0, 0.0, 0.0]
		self.jaw = 0.0           # + wider, - shut (about -0.38)
		self.wrist = {s: None for s in SIDES}    # world target (None: at rest relative to the ground)
		self.hand = {s: None for s in SIDES}     # the hand's direction wrist -> knuckles (None: rest)
		self.curl = {s: 0.0 for s in SIDES}
		self.feet = {}           # (k, s) -> world foot target


def scale_about(c, k):
	if isinstance(k, (int, float)):
		k = (k, k, k)
	return Matrix.Translation(c) @ Matrix.Diagonal((k[0], k[1], k[2], 1.0)) @ Matrix.Translation(-c)


def body_matrix(p):
	return Matrix.Translation(p.off) @ A.about(S.BODY_PIVOT, A.euler(p.pitch, p.yaw, p.roll))


def solve(p):
	J = S.JOINTS
	out = {"root": Matrix.Identity(4)}
	Mb = body_matrix(p)
	out["body"] = Mb
	for k, (c, r) in enumerate(S.LOBES):
		out["lobe.%d" % k] = Mb @ scale_about(c, p.lobe[k])
	out["slit"] = Mb @ scale_about(S.SLIT_C, (p.slit, 1.0 + 0.3 * (p.slit - 1.0), 1.0))
	Mc = Mb @ A.about(S.WAIST, A.euler(*p.chest))
	out["chest"] = Mc
	M1 = Mc @ A.about(S.NECK0, A.euler(*p.neck1))
	out["neck1"] = M1
	M2 = M1 @ A.about(S.NECK1, A.euler(*p.neck2))
	out["neck2"] = M2
	Mh = M2 @ A.about(S.NECK2, A.euler(*p.head))
	out["head"] = Mh
	out["jaw"] = Mh @ A.about(S.JAW_HINGE, A.euler(-p.jaw, 0.0, 0.0))
	for s in SIDES:
		X = sx(s)
		S0, E0, W0, K0 = S.SHOULDER[s], S.ELBOW[s], S.WRIST[s], S.KNUCKLE[s]
		sh = Mc @ S0
		w = p.wrist[s] if p.wrist[s] is not None else W0
		la = (E0 - S0).length
		lb = (W0 - E0).length
		el = vatlib.two_bone_ik(sh, w, la, lb, V(s, 0.25, -0.15))
		if (w - sh).length > la + lb:
			w = sh + (w - sh).normalized() * (la + lb - 1e-3)
		hint = V(0, 0, -1)
		out["upperarm." + X] = A.F(sh, el, hint) @ A.F(S0, E0, hint).inverted()
		out["forearm." + X] = A.F(el, w, hint) @ A.F(E0, W0, hint).inverted()
		hd = p.hand[s] if p.hand[s] is not None else (K0 - W0).normalized()
		k_ = w + hd.normalized() * (K0 - W0).length
		hh = V(s, 0, 0)
		Mhand = A.F(w, k_, hh) @ A.F(W0, K0, hh).inverted()
		out["hand." + X] = Mhand
		out["fing." + X] = Mhand @ A.about(K0, A.rot(V(1, 0, 0), -p.curl[s]))
	for (k, s), (hip0, knee0, foot0) in S.LEG_J.items():
		X = "%d.%s" % (k, sx(s))
		hip = Mb @ hip0
		ft = p.feet.get((k, s), foot0)
		la = (knee0 - hip0).length
		lb = (foot0 - knee0).length
		knee = vatlib.two_bone_ik(hip, ft, la, lb, V(s, 0.4, -0.3))
		hint = V(0, 0, -1)
		out["thigh." + X] = A.F(hip, knee, hint) @ A.F(hip0, knee0, hint).inverted()
		out["shin." + X] = A.F(knee, ft, hint) @ A.F(knee0, foot0, hint).inverted()
	return out


def lobe_life(p, t, amp=1.0, n=1):
	for k in range(len(S.LOBES)):
		ph = T.hash1(k * 3.7) * TAU
		p.lobe[k] = 1.0 + amp * 0.035 * math.sin(TAU * t * (n + (k % 2)) + ph)


def leg_phase(k, s):
	return (k * 0.36 + (0.5 if s < 0 else 0.0)) % 1.0


def legs_gait(p, t, d, L, h, steps=1):
	for (k, s), (hip0, knee0, foot0) in S.LEG_J.items():
		dz, lift = A.stance_swing(t * steps + leg_phase(k, s), d, L, h)
		p.feet[(k, s)] = V(foot0.x, foot0.y + lift, foot0.z + dz)


# --- the cycles -------------------------------------------------------------------------------------------
def pose_idle(t):
	p = Pose()
	br = math.sin(TAU * t)
	p.off = V(0.01 * math.sin(TAU * t + 2.0), -0.01 + 0.015 * br, 0)
	p.roll = 0.015 * math.sin(TAU * t * 2 + 1.0)
	lobe_life(p, t)
	p.slit = 1.0 + 0.2 * max(0.0, math.sin(TAU * t * 2 + 1.0)) ** 2
	p.chest = [0.03 * br, 0.05 * A.snap(t, 3, 4.0), 0.03 * math.sin(TAU * t + 0.4)]
	p.neck1 = [0.05 * math.sin(TAU * t + 1.0), 0.06 * math.sin(TAU * t + 0.2), 0.04 * math.sin(TAU * t * 2)]
	p.neck2 = [0.06 * math.sin(TAU * t + 1.6), 0.1 * A.snap(t, 4, 9.0), 0.0]
	p.head = [0.06 * A.snap(t, 3, 13.0), 0.22 * A.snap(t, 4, 3.0), 0.07 * math.sin(TAU * t + 0.7)]
	p.jaw = 0.12 * math.sin(TAU * t * 2) - 0.32 * max(bump(t, 0.3, 0.035), bump(t, 0.72, 0.03))
	for s in SIDES:
		W0 = S.WRIST[s]
		p.wrist[s] = W0 + V(0, 0.03 * max(0.0, math.sin(TAU * t + s)), 0)
		p.curl[s] = 0.1 + 0.15 * math.sin(TAU * t * 2 + s * 1.3)
	return p


def arm_step(p, s, t, d, L, h, reach=0.0):
	"""A knuckle-walking arm: planted for d of its phase t, swung forward (lifted, curled) the rest."""
	W0 = S.WRIST[s]
	dz, lift = A.stance_swing(t, d, L, h)
	p.wrist[s] = V(W0.x, W0.y + lift + reach * 0.2, W0.z + dz - reach)
	sw = 1.0 if lift > 0.001 else 0.0
	p.curl[s] = 0.15 + 0.5 * sw * min(1.0, lift / max(h, 1e-3) * 2.0)
	p.hand[s] = (V(0, -0.8, -0.6) if sw < 0.5 else V(0, -0.5, -0.86)).normalized()


def pose_walk(t):
	p = Pose()
	legs_gait(p, t, 0.62, WALK_STRIDE * 0.62, 0.12)
	for s in SIDES:
		arm_step(p, s, t + (0.0 if s > 0 else 0.5), 0.58, WALK_STRIDE * 0.58, 0.3)
	p.off = V(0.02 * math.sin(TAU * t), -0.02 + 0.035 * math.cos(2 * TAU * t), 0)
	p.roll = 0.05 * math.sin(TAU * t)
	p.yaw = 0.035 * math.sin(TAU * t + 0.5)
	p.pitch = -0.02 + 0.02 * math.sin(2 * TAU * t)
	lobe_life(p, t * 2, 1.4)
	p.chest = [-0.1 + 0.03 * math.sin(2 * TAU * t), 0.1 * math.sin(TAU * t), 0.08 * math.sin(TAU * t)]
	p.neck1 = [0.04 + 0.05 * math.sin(2 * TAU * t - 0.8), -0.04 * math.sin(TAU * t), 0.0]
	p.neck2 = [0.05 * math.sin(2 * TAU * t - 1.4), -0.05 * math.sin(TAU * t), 0.0]
	p.head = [0.04 + 0.06 * math.sin(2 * TAU * t - 2.0), -0.08 * math.sin(TAU * t) + 0.1 * A.snap(t, 2, 5.0), -0.06 * math.sin(TAU * t)]
	p.jaw = 0.06 + 0.06 * math.sin(2 * TAU * t)
	return p


def pose_run(t):
	p = Pose()
	legs_gait(p, t, 0.5, RUN_STRIDE * 0.5 / 2, 0.16, steps=2)
	for s in SIDES:
		arm_step(p, s, t + (0.0 if s > 0 else 0.18), 0.45, RUN_STRIDE * 0.45, 0.45, reach=0.25)
	sv = math.sin(TAU * t)
	p.off = V(0.02 * sv, -0.03 + 0.07 * abs(math.sin(TAU * t + 0.4)), -0.06 * sv)
	p.pitch = -0.08 + 0.05 * math.sin(TAU * t + 1.0)
	p.roll = 0.04 * math.sin(2 * TAU * t)
	lobe_life(p, t * 2, 2.0)
	p.chest = [-0.38 + 0.08 * math.sin(TAU * t + 0.5), 0.06 * sv, 0.06 * sv]
	p.neck1 = [0.18 + 0.05 * math.sin(TAU * t - 0.6), 0.0, 0.0]
	p.neck2 = [0.12 + 0.05 * math.sin(TAU * t - 1.2), 0.0, 0.0]
	p.head = [0.1 + 0.06 * math.sin(TAU * t - 1.8), 0.05 * math.sin(TAU * t * 2), 0.0]
	p.jaw = 0.18 + 0.06 * math.sin(2 * TAU * t)
	return p


def pose_search(t):
	p = Pose()
	p.off = V(0, -0.09 + 0.01 * math.sin(TAU * t * 2), -0.03)
	p.pitch = -0.07
	lobe_life(p, t)
	p.slit = 1.0 + 0.12 * max(0.0, math.sin(TAU * t * 3)) ** 2
	sweep = 0.55 * math.sin(TAU * t) + 0.2 * A.snap(t, 5, 21.0)
	sniff = max(bump(t, 0.12, 0.02), bump(t, 0.2, 0.02), bump(t, 0.47, 0.025), bump(t, 0.63, 0.02), bump(t, 0.86, 0.02))
	p.chest = [-0.62 + 0.04 * math.sin(TAU * t * 2), 0.22 * math.sin(TAU * t + 0.3), 0.05 * math.sin(TAU * t)]
	p.neck1 = [-0.12, 0.25 * math.sin(TAU * t + 0.1), 0.0]
	p.neck2 = [-0.12 - 0.08 * sniff, 0.3 * math.sin(TAU * t - 0.1), 0.0]
	p.head = [0.12 - 0.22 * sniff, sweep, 0.12 * math.sin(TAU * t)]
	p.jaw = -0.25 + 0.3 * sniff + 0.08 * math.sin(TAU * t * 4)
	for s in SIDES:
		W0 = S.WRIST[s]
		# each arm in turn reaches out low ahead into a gap and digs about in it
		t0 = 0.08 if s > 0 else 0.58
		u = ((t - t0) % 1.0) / 0.4
		r = math.sin(math.pi * min(u, 1.0)) if u < 1.0 else 0.0
		dig = math.sin(TAU * t * 9.0 + s) * r
		p.wrist[s] = W0.lerp(V(s * 0.45, 0.22, -1.75), r) + V(0, 0.05 * dig, 0.04 * dig)
		p.hand[s] = V(0, -0.35 - 0.25 * (1 - r), -1.0).normalized()
		p.curl[s] = 0.1 + r * (0.45 + 0.4 * dig)
	legs_gait(p, t * 0.0, 0.6, 0.0, 0.0)
	for (k, s), (hip0, knee0, foot0) in S.LEG_J.items():
		sh = 0.03 * max(0.0, math.sin(TAU * t * 2 + k + s))
		p.feet[(k, s)] = V(foot0.x, foot0.y + sh, foot0.z)
	return p


def pose_strike(t):
	p = Pose()
	st = t * STRIKE_T
	snap = smooth(0.0, 0.05, st) * (1.0 - smooth(0.12, 0.5, st))
	rear = max(smooth(0.55, 1.05, st), 1.0 - smooth(0.0, 0.06, st))
	coil = rear * math.sin(TAU * t * 14.0)
	lobe_life(p, t, 1.0)
	p.off = V(0, 0.02 * rear, -0.06 * snap)
	p.pitch = 0.06 * rear - 0.06 * snap
	p.chest = [0.1 * rear - 0.2 * snap, 0.0, 0.0]
	p.neck1 = [0.2 * rear - 0.22 * snap + 0.015 * coil, 0.0, 0.0]
	p.neck2 = [0.24 * rear - 0.2 * snap + 0.02 * coil, 0.0, 0.01 * coil]
	p.head = [0.16 * rear - 0.12 * snap, 0.03 * coil, 0.0]
	p.jaw = 0.36 * rear - 0.4 * snap + 0.05 * coil
	for s in SIDES:
		# both arms up and out at the prey, clutching as it bites
		p.wrist[s] = V(s * 0.6, 1.75 + 0.18 * rear - 0.1 * snap, -1.25 - 0.35 * snap) + V(0, 0.02 * coil, 0)
		p.hand[s] = V(s * 0.1, 0.1 - 0.6 * snap, -1.0).normalized()
		p.curl[s] = -0.25 * rear + 0.75 * snap
	for (k, s), (hip0, knee0, foot0) in S.LEG_J.items():
		p.feet[(k, s)] = foot0 + V(0, 0, -0.04 * (k == 0))
	return p


def pose_climb(t):
	p = Pose()
	# reared up against the hull: the abdomen's front up, its haunches on the ground
	heave = 0.5 - 0.5 * math.cos(TAU * t * 2)
	p.pitch = 0.42 + 0.06 * heave
	p.off = V(0, 0.32 + 0.14 * heave, 0.12)
	lobe_life(p, t * 2, 1.6)
	p.slit = 1.0 + 0.15 * heave
	p.chest = [-0.25 - 0.1 * heave, 0.08 * math.sin(TAU * t), 0.07 * math.sin(TAU * t)]
	bite = max(bump(t, 0.3, 0.04), bump(t, 0.8, 0.04))
	p.neck1 = [-0.05 - 0.15 * bite, 0.05 * math.sin(TAU * t), 0.0]
	p.neck2 = [0.05 - 0.2 * bite, -0.05 * math.sin(TAU * t), 0.0]
	p.head = [0.15 - 0.25 * bite, 0.12 * math.sin(TAU * t + 0.5), 0.0]
	p.jaw = 0.3 - 0.65 * bite
	for s in SIDES:
		# hand over hand: reaching up high, gripping, hauling down
		u = (t + (0.0 if s > 0 else 0.5)) % 1.0
		if u < 0.4:
			k = smooth(0.0, 1.0, u / 0.4)
			p.wrist[s] = V(s * 0.55, 1.9 + 1.25 * k, -1.05 - 0.15 * k)
			p.curl[s] = -0.2 * k
		else:
			k = smooth(0.0, 1.0, (u - 0.4) / 0.6)
			p.wrist[s] = V(s * 0.55, 3.15 - 1.25 * k, -1.2 + 0.15 * k)
			p.curl[s] = 0.8
		p.hand[s] = V(0, 0.2, -1.0).normalized()
	for (k, s), (hip0, knee0, foot0) in S.LEG_J.items():
		u = (t * 3 + leg_phase(k, s)) % 1.0
		sc = math.sin(math.pi * u) if u < 0.5 else 0.0
		p.feet[(k, s)] = V(foot0.x, foot0.y + 0.05 + 0.18 * sc + (0.25 if k == 0 else 0.0), foot0.z - 0.12 * sc - (0.15 if k == 0 else 0.0))
	return p


def pose_death(t):
	p = Pose()
	sp = 1.0 - smooth(0.3, 0.6, t)
	fall = smooth(0.12, 0.92, t) ** 1.3
	w = math.sin(TAU * t * 5.0)
	p.off = V(0.0, 0.2 * fall, 0.0)  # (the roll dips a flank: kept on the ground, not through it)
	p.roll = 0.22 * fall + 0.06 * sp * w
	p.pitch = -0.04 * fall
	for k in range(len(S.LOBES)):
		p.lobe[k] = 1.0 - 0.08 * fall + 0.04 * sp * math.sin(TAU * t * 7.0 + k)
	p.slit = 1.0 + 0.35 * sp * max(0.0, w) - 0.2 * fall
	p.chest = [-0.95 * fall + 0.25 * sp * w, 0.3 * sp * math.sin(TAU * t * 3.0), 0.3 * fall]
	p.neck1 = [-0.3 * fall + 0.35 * sp * math.sin(TAU * t * 4.0 + 1.0), 0.3 * sp * math.sin(TAU * t * 3.5) + 0.25 * fall, 0.0]
	p.neck2 = [-0.2 * fall + 0.3 * sp * math.sin(TAU * t * 4.4 + 2.0), 0.25 * fall, 0.0]
	p.head = [0.1 * fall + 0.25 * sp * w, 0.4 * sp * math.sin(TAU * t * 6.0), 0.45 * fall]
	p.jaw = 0.45 * sp * (0.5 + 0.5 * math.sin(TAU * t * 9.0)) + 0.3 * fall
	for s in SIDES:
		W0 = S.WRIST[s]
		fl = sp * math.sin(TAU * t * 4.0 + s * 2.0)
		p.wrist[s] = W0.lerp(V(s * 0.6, 0.32, -0.6), fall) + V(0, 0.5 * max(0.0, fl), -0.3 * fl)
		p.curl[s] = 0.2 + 0.9 * fall
		p.hand[s] = V(-s * 0.5, -0.4 + 0.3 * fall, -0.5 + 0.5 * fall).normalized()
	for (k, s), (hip0, knee0, foot0) in S.LEG_J.items():
		kick = sp * max(0.0, math.sin(TAU * t * 5.0 + k * 1.7 + s))
		p.feet[(k, s)] = V(foot0.x * (1.0 - 0.15 * fall), foot0.y + 0.12 * kick + 0.08 * fall, foot0.z * (1.0 - 0.1 * fall))
	return p


def pose_gape(t):
	p = Pose()
	lobe_life(p, 0.0, 0.0)
	p.chest = [-0.15 - 0.1 * t, 0.0, 0.0]
	p.neck1 = [0.1, 0.0, 0.0]
	p.neck2 = [0.1 + 0.05 * t, 0.0, 0.0]
	p.head = [0.05 + 0.1 * t, 0.0, 0.0]
	p.jaw = -0.38 + 0.9 * t
	for s in SIDES:
		p.wrist[s] = V(s * 0.38, 1.55, -1.2)
		p.hand[s] = V(-s * 0.3, 0.0, -1.0).normalized()
		p.curl[s] = 0.55
	return p


# THE FEEDING (the Developer 2026-11-12: "they grab them by the arms and feed them into their mouth chomping away for ~3
# chomps. The body should not be visible after"): the long arms reach out and close round a person's chest, lift them,
# tip them head first up at the mouth, and the dome lunges down on them three times; then the arms drop back to the
# ground. The game holds the person between the hands (BetaFeed: cycles.json "feed", as the Tank-class's) and bites a
# third off at each chomp.
FEED_FRAMES = 96  # (4 s at 24)
FEED_GRAB = 0.17
FEED_BITES = (0.5, 0.65, 0.8)
FEED_AT = V(0.0, 1.05, -1.6)   # the person's chest where the hands close (standing in front)
FEED_UP = V(0.0, 1.7, -1.3)    # lifted
FEED_IN = V(0.0, 1.85, -1.0)   # fed in, by the last chomp


def feed_tilt(t):
	return A.smooth(0.22, 0.4, t)


def feed_grip(t):
	if t < FEED_GRAB:
		return FEED_AT
	if t < 0.4:
		return FEED_AT.lerp(FEED_UP, A.smooth(FEED_GRAB + 0.02, 0.4, t))
	k = 0.0
	for b in FEED_BITES:
		k += A.smooth(b - 0.07, b, t) / len(FEED_BITES)
	return FEED_UP.lerp(FEED_IN, k)


def pose_feed(t):
	p = Pose()
	sm = A.smooth
	reach = sm(0.0, FEED_GRAB, t)
	back = sm(0.84, 1.0, t)
	lunge = 0.0
	snap = 0.0
	for b in FEED_BITES:
		lunge = max(lunge, sm(b - 0.07, b - 0.01, t) * (1.0 - sm(b + 0.01, b + 0.08, t)))
		snap = max(snap, sm(b - 0.03, b, t) * (1.0 - sm(b, b + 0.05, t)))
	hold = sm(FEED_GRAB - 0.03, FEED_GRAB + 0.02, t) * (1.0 - back)
	lift = sm(FEED_GRAB, 0.4, t) * (1.0 - back)
	lobe_life(p, t * 3.0, 1.0 + 1.5 * lunge)
	p.slit = 1.0 + 0.25 * lunge
	p.off = V(0, 0.03 * lift - 0.04 * lunge, -0.05 * lunge)
	p.pitch = -0.05 * reach * (1.0 - lift) + 0.04 * lift - 0.06 * lunge
	p.chest = [-0.25 * reach * (1.0 - lift) + 0.08 * lift - 0.12 * lunge, 0.04 * math.sin(TAU * t * 5.0) * hold, 0.0]
	p.neck1 = [0.1 * lift - 0.22 * lunge, 0.0, 0.0]
	p.neck2 = [0.12 * lift - 0.25 * lunge, 0.04 * math.sin(TAU * t * 7.0) * lunge, 0.0]
	p.head = [0.1 * lift - 0.3 * lunge, 0.06 * math.sin(TAU * t * 9.0) * lunge, 0.05 * math.sin(TAU * t * 6.0) * lunge]
	gape = sm(0.25, 0.42, t) * (1.0 - sm(FEED_BITES[-1], FEED_BITES[-1] + 0.04, t))
	chew = sm(0.82, 0.86, t) * (1.0 - sm(0.96, 1.0, t)) * abs(math.sin((t - 0.82) * math.pi * 12.0)) ** 2
	p.jaw = -0.2 + 0.72 * gape * (1.0 - snap) - 0.15 * snap + 0.3 * chew
	g = feed_grip(t)
	for s in SIDES:
		W0 = S.WRIST[s]
		w = g + V(s * 0.3, -0.05, 0.22)  # (the wrist behind and outside the hold, the hand round the person's side)
		p.wrist[s] = W0.lerp(w, reach * (1.0 - back))
		p.hand[s] = V(-s * 0.75 * hold, 0.05, -1.0).normalized() if reach > 0.01 else None
		p.curl[s] = -0.2 * reach * (1.0 - hold) + 0.8 * hold + 0.1 * back
	return p


CYCLES = [
	# name, fn, frames, fps, loop, extra
	("idle", pose_idle, 72, FPS, True, {}),
	("walk", pose_walk, 24, FPS, True, {"stride": WALK_STRIDE}),
	("run", pose_run, 16, FPS, True, {"stride": RUN_STRIDE}),
	("search", pose_search, 72, FPS, True, {}),
	("strike", pose_strike, 30, 25, True, {"len": STRIKE_T}),
	("climb", pose_climb, 36, FPS, True, {}),
	("death", pose_death, 24, FPS, False, {}),
	("gape", pose_gape, 12, FPS, False, {}),
	("feed", pose_feed, FEED_FRAMES, FPS, False, {}),  # (swarm.gdshader SV_FEED)
]


def key_cycles(arm):
	rig = vatlib.Rig(arm)
	acts = {}
	for name, fn, frames, fps, loop, _x in CYCLES:
		act = vatlib.new_action(arm, "soldier_" + name)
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
	if k == S.K_BODY:
		return "upper" if m.p[i].y > 1.0 and abs(m.p[i].x) < 0.5 and m.p[i].z < 0.1 else "abd"
	if k == S.K_TEETH:
		return "teeth" if m.att["surf"][i] == S.SURF_TOOTH else "cavity"
	if k == S.K_LIP:
		return "lips"
	if k == S.K_EYE:
		return "eyes"
	if k in (S.K_ARM, S.K_HAND):
		return "arm" if k == S.K_ARM else "hand"
	if k == S.K_SLIT:
		return "slit"
	if k == S.K_LEG:
		return "legs"
	return "other"


LOD_MID = {"abd": 120, "upper": 100, "lips": 16, "cavity": 8, "slit": 14}
LOD_LOW = {"abd": 34, "upper": 28, "lips": 0, "cavity": 4, "slit": 4}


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
					n = max(2 if low else 4, int(round(want * len(c) / tot)))
					keep += EX.decimate_onto(m.p, c, m.vuv, n) if n < len(c) else c
			elif g == "teeth":
				continue
			elif g == "eyes":
				if low:
					continue
				comps = EX._components(m, tris)
				comps.sort(key=lambda c: min(m.p[i].z for t in c for i in t))
				for c in comps[:2]:  # (the two in front)
					keep += c[:4]
			elif g == "arm":
				for c in EX._components(m, tris):
					keep += EX.ribbon(m, c, 2 if low else 4, cross=not low)
			elif g == "hand":
				if low:
					continue
				for c in EX._components(m, tris):
					vs = [m.p[i] for t in c for i in t]
					span = max((q - vs[0]).length for q in vs)
					keep += EX.ribbon(m, c, 1 if span < 0.4 else 2, cross=False)
			elif g == "legs":
				for c in EX._components(m, tris):
					vs = [m.p[i] for t in c for i in t]
					span = max((q - vs[0]).length for q in vs)
					if span < 0.2:  # (a toe)
						continue
					keep += EX.ribbon(m, c, 1 if low else 2, cross=not low)
			for a, b, c in keep:
				idx += [a, c, b]
		res.append(idx)
		print("SOLDIER v2 LOD %s %d tris" % ("low" if low else "mid", len(idx) // 3))
	return res


# --- the bake ----------------------------------------------------------------------------------------------
def mouth_point(m, pos):
	"""The middle of the mouth (the lips' vertices' mean) in this frame."""
	acc = Vector((0, 0, 0))
	n = 0
	for i in range(len(m.p)):
		if m.att["kind"][i] == S.K_LIP:
			acc += pos[i]
			n += 1
	return acc / max(n, 1)


def feed_meta(mouth_at):
	"""THE FEEDING's track for the game (BetaFeed): as tank_v2_anim.feed_meta."""
	grip, mouths, tilt = [], [], []
	for k in range(FEED_FRAMES):
		t = A.sample_t(k, FEED_FRAMES, False)
		out = solve(pose_feed(t))
		kn = [out["hand." + sx(s)] @ S.KNUCKLE[s] for s in SIDES]
		g = (kn[0] + kn[1]) * 0.5
		grip.append([round(g.x, 3), round(g.y, 3), round(g.z, 3)])
		q = mouth_at(k)
		mouths.append([round(q.x, 3), round(q.y, 3), round(q.z, 3)])
		tilt.append(round(feed_tilt(t), 3))
	return {"len": FEED_FRAMES / FPS, "grab": FEED_GRAB, "bites": list(FEED_BITES), "grip": grip, "mouth": mouths, "tilt": tilt}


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
	gape_m = {}
	feed_m = {}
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
				if name == "gape":
					gape_m[k] = mouth_point(m, pos)
				if name == "feed":
					feed_m[k] = mouth_point(m, pos)
			cy = {"name": name, "start": row, "frames": frames, "fps": fps, "loop": loop}
			cy.update(extra)
			meta.append(cy)
			row += frames
	ys = [q.y for q in last["death"]]
	info = {"vertex_count": len(m.p), "total_frames": row, "cycles": meta, "mouth": list(S.MOUTH),
		"gape_mouth": list(gape_m[6]), "death_h": [min(ys), max(ys)]}
	info["feed"] = feed_meta(lambda k: feed_m[k])
	with open(os.path.join(out_dir, "cycles.json"), "w") as fh:
		json.dump(info, fh, indent=1)
	print("SOLDIER v2 VAT pack %d vertices x %d frames -> %s; death's end y %.2f..%.2f; gape mouth %s" % (len(m.p), row, out_dir, min(ys), max(ys), info["gape_mouth"]))
	return last["death"]


# --- corpses: the death's last pose, parts blown off, decimated ----------------------------------------
GORE = EX.GORE
GORE2 = EX.GORE2
WOUND_A = EX.WOUND_A
DULL = (0.5, 0.42, 0.4)

CORPSES = [
	# 0 (rifle): the dome shot off, a forearm gone; 1 (AP): the abdomen burst open through the front
	# (the slit and the front lobes torn away); 2 (blast): the head and both arms gone, two legs;
	# 3 (rifle, AP): an arm gone at the shoulder, a flank torn open. (Swarm.CORPSE_PICK warrior:
	# rifle [0, 3], AP [1, 3], blast [2].)
	{"name": "dead1", "seed": 1, "head": True, "fore": [1.0], "tris": 520},
	{"name": "dead2", "seed": 2, "hole": [(V(0.06, 0.7, -0.8), 0.55)], "slit": True, "tris": 520},
	{"name": "dead3", "seed": 3, "head": True, "arms": [1.0, -1.0], "legs": [(0, 1.0), (1, -1.0)], "tris": 420},
	{"name": "dead4", "seed": 4, "arms": [-1.0], "hole": [(V(1.05, 0.75, 0.6), 0.45)], "tris": 480},
]


def _gone(bone, o):
	if o.get("head") and bone in ("head", "jaw"):
		return True
	for s in o.get("fore", []):
		if bone in ("forearm." + sx(s), "hand." + sx(s), "fing." + sx(s)):
			return True
	for s in o.get("arms", []):
		if bone in ("upperarm." + sx(s), "forearm." + sx(s), "hand." + sx(s), "fing." + sx(s)):
			return True
	for k, s in o.get("legs", []):
		if bone in ("thigh.%d.%s" % (k, sx(s)), "shin.%d.%s" % (k, sx(s))):
			return True
	if o.get("slit") and bone == "slit":
		return True
	return False


def _pit(extra, c, n, rx, ry, col=GORE2):
	"""A gory hollow: a fan of raw red round c facing n."""
	u, vv = T.ring_frame(n, None, V(0, 1, 0) if abs(n.y) < 0.9 else V(1, 0, 0))
	base = len(extra["p"])
	EX._add(extra, c - n * 0.06, GORE, WOUND_A)
	for k in range(8):
		a = TAU * k / 8
		EX._add(extra, c + u * math.cos(a) * rx + vv * math.sin(a) * ry + n * 0.03, col, WOUND_A)
	for k in range(8):
		extra["f"].append((base, base + 1 + k, base + 1 + (k + 1) % 8))


def corpse(m, P, mats, o):
	keep_v = [True] * len(m.p)
	for i in range(len(m.p)):
		if _gone(_dom(m, i), o):
			keep_v[i] = False
		for c, r in o.get("hole", []):
			if m.att["kind"][i] in (S.K_BODY, S.K_SLIT) and (m.p[i] - c).length < r:
				keep_v[i] = False
	tris = [f for f in m.f if keep_v[f[0]] and keep_v[f[1]] and keep_v[f[2]]]
	extra = {"p": [], "c": [], "a": [], "f": []}
	sd = o["seed"]
	if o.get("head"):
		Mn = mats["neck2"]
		at = Mn @ S.NECK2
		EX.stump(extra, at, (Mn.to_3x3() @ V(0, 1, -0.3)), 0.12, sd * 7)
	for s in o.get("fore", []):
		Mu = mats["upperarm." + sx(s)]
		at = Mu @ S.ELBOW[s]
		EX.stump(extra, at, (mats["forearm." + sx(s)].to_3x3() @ (S.WRIST[s] - S.ELBOW[s])), 0.06, sd * 11 + int(s + 1))
	for s in o.get("arms", []):
		Mc = mats["chest"]
		at = Mc @ S.SHOULDER[s]
		EX.stump(extra, at, Mc.to_3x3() @ V(s, -0.3, 0), 0.09, sd * 13 + int(s + 1))
	for k, s in o.get("legs", []):
		Mb = mats["body"]
		hip, knee, foot = S.LEG_J[(k, s)]
		EX.stump(extra, Mb @ hip, Mb.to_3x3() @ (knee - hip), 0.14, sd * 17 + k)
	for c, r in o.get("hole", []):
		Mb = mats["body"]
		cc = Mb @ c
		nn = (Mb.to_3x3() @ (c - V(0, 0.66, 0.3))).normalized()
		_pit(extra, cc - nn * r * 0.35, nn, r * 0.85, r * 0.7)
		# a broken pale rib or two out of it
		for q in range(2):
			uu, vv = T.ring_frame(nn, None, V(0, 1, 0))
			b0 = cc - nn * r * 0.2 + uu * (q - 0.5) * r * 0.6
			tip = b0 + nn * 0.25 + vv * 0.1
			bb = len(extra["p"])
			for j in range(3):
				a = TAU * j / 3
				EX._add(extra, b0 + (uu * math.cos(a) + vv * math.sin(a)) * 0.03, EX.BONE, WOUND_A)
			EX._add(extra, tip, EX.BONE, WOUND_A)
			extra["f"] += [(bb, bb + 1, bb + 3), (bb + 1, bb + 2, bb + 3), (bb + 2, bb, bb + 3)]
	used = sorted({i for f in tris for i in f})
	ys = [P[i].y for i in used] + [q.y for q in extra["p"]]
	y0, y1 = min(ys), max(ys)
	kh = min(1.0, 1.05 / max(y1 - y0, 1e-3))
	out = {"p": [], "c": [], "a": [], "part": [], "surf": [], "uv": [], "vc": [], "f": []}
	remap = {}
	for i in used:
		remap[i] = len(out["p"])
		q = P[i]
		out["p"].append(V(q.x, (q.y - y0) * kh, q.z))
		eye = m.att["kind"][i] == S.K_EYE
		vc = m.att["kind"][i] in (S.K_TEETH, S.K_EYE)
		out["c"].append(T.mixc(m.col[i], DULL, 0.5) if eye else m.col[i])
		out["a"].append(m.alpha[i])
		out["part"].append(m.att["part"][i])
		out["surf"].append(S.SURF_SKIN if eye else m.att["surf"][i])
		out["uv"].append(m.vuv[i])
		out["vc"].append(1.0 if vc else 0.0)
	out["f"] = [(remap[a], remap[b], remap[c]) for a, b, c in tris]
	base = len(out["p"])
	for j, q in enumerate(extra["p"]):
		out["p"].append(V(q.x, (q.y - y0) * kh, q.z))
		out["c"].append(extra["c"][j])
		out["a"].append(extra["a"][j])
		out["part"].append(0.0)
		out["surf"].append(S.SURF_SKIN)
		out["uv"].append(Vector((0, 0)))
		out["vc"].append(1.0)
	out["f"] += [(base + a, base + b, base + c) for a, b, c in extra["f"]]
	skin = [t for t in out["f"] if max(t) < base]
	gore = [t for t in out["f"] if max(t) >= base]
	skin = EX.decimate_onto(out["p"], skin, out["uv"], o["tris"])
	out["f"] = skin + gore
	print("SOLDIER v2 corpse %s: %d tris, %.2f m high" % (o["name"], len(out["f"]), (y1 - y0) * kh))
	return out


def death_mats():
	return solve(pose_death(1.0))


# --- review media ------------------------------------------------------------------------------------------
def BL3(p):
	return Vector((p.x, p.z, p.y))


def tsf_standin(at):
	"""An 18 m TSF silhouette (grey blocks) for scale (as destroyer_v2's), at `at` (Godot frame)."""
	import bmesh
	bm = bmesh.new()
	parts = [((0, 4.5, 0), (3.0, 9.0, 2.2), 2.2), ((0, 9.6, 0), (5.0, 2.2, 3.0), 0.0), ((0, 12.6, 0), (5.4, 4.2, 3.4), 0.0),
		((0, 15.6, 0), (1.6, 1.8, 1.8), 0.0), ((0, 13.6, 0), (2.2, 2.6, 2.6), 4.0), ((0, 10.0, 0), (1.4, 6.0, 1.6), 4.2),
		((0, 17.3, 0), (1.2, 1.4, 1.4), 0.0)]
	for c, sz, off in parts:
		for s in ((-1, 1) if off > 0 else (0,)):
			ctr = at + V(c[0] + s * off * (0.5 if sz[1] == 9.0 else 1.0), c[1], c[2])
			mt = Matrix.Translation(BL3(ctr)) @ Matrix.Diagonal((sz[0], sz[2], sz[1], 1.0))
			bmesh.ops.create_cube(bm, size=1.0, matrix=mt)
	me = bpy.data.meshes.new("TSF_standin")
	bm.to_mesh(me)
	bm.free()
	ob = bpy.data.objects.new("TSF_standin", me)
	bpy.context.scene.collection.objects.link(ob)
	mat = bpy.data.materials.new("tsf")
	mat.use_nodes = True
	mat.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.35, 0.37, 0.4, 1)
	me.materials.append(mat)
	return ob


def hull_block(at, size):
	import bmesh
	bm = bmesh.new()
	bmesh.ops.create_cube(bm, size=1.0, matrix=Matrix.Translation(BL3(at)) @ Matrix.Diagonal((size.x, size.z, size.y, 1.0)))
	me = bpy.data.meshes.new("hull")
	bm.to_mesh(me)
	bm.free()
	ob = bpy.data.objects.new("hull", me)
	bpy.context.scene.collection.objects.link(ob)
	mat = bpy.data.materials.new("hull")
	mat.use_nodes = True
	mat.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.3, 0.32, 0.34, 1)
	me.materials.append(mat)
	return ob


VIEWS = {
	"front": (V(0, 1.6, -7.6), V(0, 1.35, 0), 50),
	"three_q": (V(-5.0, 2.4, -5.6), V(0, 1.3, 0), 50),
	"side": (V(-7.6, 1.6, 0.0), V(0, 1.35, 0.1), 50),
	"back": (V(3.2, 2.4, 6.6), V(0, 1.3, 0), 50),
	"head": (V(-0.75, 2.45, -2.2), V(0, 2.3, -0.45), 50),
	"head_front": (V(0.0, 2.3, -1.9), V(0, 2.3, -0.45), 50),
	"slit": (V(-0.5, 0.75, -2.5), V(0, 0.55, -0.8), 50),
}


def render_views(rd):
	cam = bpy.context.scene.camera
	for k, (e, a, lens) in VIEWS.items():
		T.look(cam, e, a, lens)
		vatlib.render_still(os.path.join(rd, k + ".png"))
	# the reference's camera: in front, a little to its right and above, a long lens, white-ish
	sc = bpy.context.scene
	g = bpy.data.objects.get("ground")
	if g:
		g.hide_render = True
	rx, ry = sc.render.resolution_x, sc.render.resolution_y
	sc.render.resolution_x, sc.render.resolution_y = 950, 1000
	w = sc.world.node_tree.nodes["Background"].inputs[0]
	old = tuple(w.default_value)
	w.default_value = (0.75, 0.74, 0.73, 1)
	T.look(cam, V(2.6, 2.3, -6.6), V(0.0, 1.38, 0), 62)
	vatlib.render_still(os.path.join(rd, "match.png"))
	w.default_value = old
	sc.render.resolution_x, sc.render.resolution_y = rx, ry
	if g:
		g.hide_render = False


def frozen_copy(mesh_ob, name, loc, yaw=0.0):
	dg = bpy.context.evaluated_depsgraph_get()
	me = bpy.data.meshes.new_from_object(mesh_ob.evaluated_get(dg))
	ob = bpy.data.objects.new(name, me)
	bpy.context.scene.collection.objects.link(ob)
	ob.location = loc
	ob.rotation_euler = (0, 0, yaw)
	return ob


def review(mesh_ob, arm, acts, rd):
	cam = T.setup_scene()
	sc = bpy.context.scene
	sc.render.resolution_x, sc.render.resolution_y = 900, 900
	os.makedirs(rd, exist_ok=True)
	vatlib.use_action(arm, acts["idle"])
	sc.frame_set(1)
	render_views(rd)
	# poses: the strike's rear and its bite, searching, climbing a downed hull, the death's end
	for name, fr, e, a, fn in (("strike", 22, V(-3.6, 2.4, -4.6), V(0, 1.7, -0.3), "strike_rear"), ("strike", 2, V(-3.6, 2.4, -4.6), V(0, 1.7, -0.3), "strike_bite"),
			("search", 20, V(-3.8, 2.2, -4.6), V(0, 0.9, -0.5), "search"), ("death", 24, V(-3.8, 2.8, -3.8), V(0, 0.5, 0), "death_end"),
			("gape", 12, V(-0.6, 2.3, -2.6), V(0, 2.1, -0.6), "gape")):
		vatlib.use_action(arm, acts[name])
		sc.frame_set(fr)
		T.look(cam, e, a, 50)
		vatlib.render_still(os.path.join(rd, fn + ".png"))
	hull = hull_block(V(0, 1.45, -2.45), V(6.0, 2.9, 2.4))
	vatlib.use_action(arm, acts["climb"])
	sc.frame_set(8)
	T.look(cam, V(-5.6, 2.6, 1.8), V(0, 1.8, -1.0), 45)
	vatlib.render_still(os.path.join(rd, "climb.png"))
	bpy.data.objects.remove(hull)
	# beside the Tank-class v2 and an 18 m TSF for scale
	vatlib.use_action(arm, acts["idle"])
	sc.frame_set(1)
	tank = L_tank_beside(os.path.join(S.ROOT, "docs/art/beta/blender/tank_v2.blend"), BL3(V(4.6, 0, 0.6)))
	tsf = tsf_standin(V(-9.5, 0, 3.0))
	sc.render.resolution_x, sc.render.resolution_y = 1400, 800
	T.look(cam, V(-2.0, 5.0, -30.0), V(-2.0, 6.0, 0), 40)
	vatlib.render_still(os.path.join(rd, "scale.png"))
	tsf.hide_render = True
	T.look(cam, V(1.2, 2.2, -10.5), V(2.3, 1.6, 0), 45)
	vatlib.render_still(os.path.join(rd, "scale_tank.png"))
	if tank is not None:
		(tank.parent or tank).hide_render = True
		tank.hide_render = True
	# a swarm of them, each at its own moment
	mesh_ob.hide_render = True
	cps = []
	spots = [(-3.0, 0.8, "walk", 3, 0.3), (0.2, 0.0, "strike", 22, -0.1), (3.2, 1.4, "run", 5, 0.2), (-1.4, 4.0, "walk", 15, -0.25),
		(2.0, 4.8, "idle", 50, 0.5), (-4.6, 5.6, "search", 30, 0.1), (5.4, 5.0, "walk", 9, -0.3), (0.8, 8.4, "run", 11, 0.05), (-3.2, 9.4, "idle", 20, 0.4)]
	for i, (x, z, cy, fr, yaw) in enumerate(spots):
		vatlib.use_action(arm, acts[cy])
		sc.frame_set(fr)
		cps.append(frozen_copy(mesh_ob, "grp%d" % i, BL3(V(x, 0, z)), yaw))
	sc.render.resolution_x, sc.render.resolution_y = 1200, 800
	T.look(cam, V(-3.0, 3.6, -10.0), V(0, 1.2, 3.5), 42)
	vatlib.render_still(os.path.join(rd, "swarm.png"))
	for o in cps:
		bpy.data.objects.remove(o)
	mesh_ob.hide_render = False


def L_tank_beside(path, at):
	import laser_v2_anim as LA
	return LA.tank_beside(path, at)


def clip(mesh_ob, arm, acts, out_dir, seq, res=(800, 600)):
	cam = T.setup_scene() if bpy.context.scene.camera is None else bpy.context.scene.camera
	sc = bpy.context.scene
	sc.render.resolution_x, sc.render.resolution_y = res
	T.look(cam, V(-4.6, 2.3, -5.6), V(0, 1.3, 0), 45)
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
	mp4 = os.path.join(out_dir, "soldier_v2_cycles.mp4")
	subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-framerate", str(FPS), "-i", os.path.join(fr_dir, "f%04d.png"),
		"-c:v", "libx264", "-pix_fmt", "yuv420p", "-crf", "20", mp4])
	print("clip", mp4, n, "frames")


def main():
	bpy.ops.wm.read_factory_settings(use_empty=True)
	m, img = S.build(_arg("--tex"))
	print("SOLDIER v2 vertices %d (split), tris %d, bones %d" % (len(m.p), m.tris(), len(S.JOINTS)))
	mesh_ob = TX.to_object("soldier_v2", m, material=TX.tex_material(img, "soldier_v2"))
	arm = A.build_armature(S.JOINTS, "soldier_v2_rig")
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
		seq = [("idle", 1, 0), ("walk", 2, 0), ("run", 2, 0), ("search", 1, 0), ("strike", 2, 0), ("climb", 1, 0), ("death", 1, 12)]
		clip(mesh_ob, arm, acts, cd, seq)
	bl = _arg("--blend")
	if bl:
		os.makedirs(os.path.dirname(bl), exist_ok=True)
		img.pack()
		bpy.ops.wm.save_as_mainfile(filepath=bl)


if __name__ == "__main__":
	main()
