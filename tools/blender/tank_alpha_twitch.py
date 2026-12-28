"""The Alpha Tank-class's feelers twitching: a preview clip (the Developer 2026-11-13: "show me them animated").

  blender -b --factory-startup --python tools/blender/tank_alpha_twitch.py -- --out DIR [--secs 4] [--fps 24] [--view face_head_q]

The Alpha (tank_alpha.py) rigged from its recorded joints (tank_v2_anim.build_armature / skin), the body at rest, each
feeler's chain keyed on its own (twitch_angles): a slow writhing sway (two sines a joint, its own rates and phases,
growing toward the tip), and now and then a sudden jerk - a fast flick off the line and an easing back - at random
times per feeler, so they never move as one. Frames to DIR/f####.png (ffmpeg makes the clip).
The same twitch_angles are meant for the Alpha's VAT bake (its idle / walk / run cycles), so the game moves them the same.
"""
import math
import os
import random
import sys

import bpy
from mathutils import Euler

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import tank_alpha as A  # noqa: E402
import tank_v2 as T  # noqa: E402
import vatlib  # noqa: E402


def twitch_angles(i, k, t, segs=A.FEELER_SEGS):
	"""(x, z) rotation in radians of feeler i's joint k (0 at the root) at time t (s): the SENSING - each feeler on its
	own, slowly feeling round the air (slow sines, its own rates and phases, more toward the tip), a fine tremor on it."""
	rng = random.Random(1000 + i * 17 + k)
	g = 0.45 + 0.55 * (k / max(segs - 1, 1))  # (more toward the tip)
	f1, f2 = rng.uniform(0.12, 0.3), rng.uniform(0.35, 0.6)
	p1, p2, p3 = rng.uniform(0, math.tau), rng.uniform(0, math.tau), rng.uniform(0, math.tau)
	ax = g * (0.28 * math.sin(math.tau * f1 * t + p1) + 0.1 * math.sin(math.tau * f2 * t + p2))
	az = g * (0.26 * math.sin(math.tau * f1 * 0.83 * t + p3) + 0.09 * math.sin(math.tau * f2 * 1.3 * t + p1))
	tr = 0.012 * g * math.sin(math.tau * rng.uniform(7.0, 11.0) * t + p2)  # (the tremor)
	return ax + tr, az - tr


# The LOCK-ON (the Developer 2026-11-13: "generally moving around slowly sensing the air, then sudden coordinated
# movements together (indicating theyve tracked something)"): at LOCKS' times all the feelers snap round together to
# point the same way (in LOCK_IN s), hold there quivering, then let go and drift back to sensing (LOCK_OUT s).
LOCKS = [(1.3, (-0.75, 0.3, -1.0), 0.9), (3.4, (0.85, 0.15, -0.6), 0.7)]  # (start s, toward (Godot frame), hold s)
LOCK_IN = 0.14
LOCK_OUT = 0.7


def lock_weight(t):
	"""(weight 0..1 of the lock-on, its direction) at time t."""
	for t0, d, hold in LOCKS:
		if t0 <= t < t0 + LOCK_IN + hold + LOCK_OUT:
			u = t - t0
			if u < LOCK_IN:
				w = math.sin(u / LOCK_IN * math.pi * 0.5)  # (sudden)
			elif u < LOCK_IN + hold:
				w = 1.0
			else:
				w = 1.0 - smooth01((u - LOCK_IN - hold) / LOCK_OUT)
			return w, T.V(*d).normalized()
	return 0.0, None


def neck_angles(k, t, w=0.0):
	"""(x, z) rotation of the neck's bone k (0 stalk, 1 stalk2) at time t: a slow sway, the upper bending against the
	lower a little (a curve, not a pole); stiller while the feelers are locked on (w)."""
	rng = random.Random(77 + k)
	f, p = rng.uniform(0.18, 0.3), rng.uniform(0, math.tau)
	ax = 0.09 * math.sin(math.tau * f * t + p) + 0.035 * math.sin(math.tau * f * 2.3 * t + p * 1.7)
	az = 0.08 * math.sin(math.tau * f * 0.77 * t + p * 0.6) + 0.03 * math.sin(math.tau * f * 1.9 * t)
	if k == 1:
		ax, az = ax * 0.8, -az * 0.6
	return ax * (1.0 - 0.6 * w), az * (1.0 - 0.6 * w)


def smooth01(x):
	x = max(0.0, min(1.0, x))
	return x * x * (3.0 - 2.0 * x)


def main():
	import tank_v2_anim as AN
	import tank_v2_tex as TX
	out = T._arg("--out")
	secs = float(T._arg("--secs", "5.5"))
	fps = int(T._arg("--fps", "24"))
	view = T._arg("--view", "face_head_q")
	os.makedirs(out, exist_ok=True)
	bpy.ops.wm.read_factory_settings(use_empty=True)
	A.tex_shift()
	A.alpha_views()
	m, img = T.build(480)
	ob = TX.to_object("tank_alpha", m, material=TX.tex_material(img))
	arm = AN.build_armature(T.JOINTS, "alpha_rig")
	AN.skin(ob, arm)
	if A.HEAD == "glass":
		sh = A.glass_shell()
		bpy.context.view_layer.update()
		mw = sh.matrix_world.copy()
		sh.parent = arm
		sh.parent_type = 'BONE'
		sh.parent_bone = "bulb"
		bpy.context.view_layer.update()
		sh.matrix_world = mw  # (rides the bulb bone)
	cam = T.setup_scene()
	sc = bpy.context.scene
	sc.render.resolution_x, sc.render.resolution_y = 720, 640
	sc.render.fps = fps
	e, a, lens = T.VIEWS[view]
	T.look(cam, e, a, lens)
	pbs = []
	for pb in arm.pose.bones:
		if pb.name.startswith("feeler"):
			i, k = pb.name[6:].split("_")
			pb.rotation_mode = 'XYZ'
			pbs.append((pb, int(i), int(k) - 1))
	n = int(secs * fps)
	necks = [(arm.pose.bones[b], k) for k, b in enumerate(("stalk", "stalk2")) if b in arm.pose.bones]
	for pb, _k in necks:
		pb.rotation_mode = 'XYZ'
	print("TWITCH neck bones %d, feelers %d" % (len(necks), len(pbs)))
	from mathutils import Matrix, Quaternion
	roots = [(pb, i) for pb, i, k in pbs if k == 0]
	for f in range(n):
		t = f / fps
		w, aim = lock_weight(t)
		for pb, k in necks:
			ax, az = neck_angles(k, t, w)
			pb.rotation_euler = Euler((ax, 0.0, az), 'XYZ')
		for pb, i, k in pbs:
			ax, az = twitch_angles(i, k, t)
			if w > 0.0:
				# (locked: the sensing stilled, the joints straightened, a fast shared quiver)
				q = 0.02 * math.sin(math.tau * 9.0 * t + i)
				ax, az = ax * (1.0 - 0.85 * w) + q * w, az * (1.0 - 0.85 * w) - q * w
			pb.rotation_euler = Euler((ax, 0.0, az), 'XYZ')
		bpy.context.view_layer.update()
		if w > 0.0:
			tb = T.BL(aim).normalized()
			for pb, i in roots:
				M = pb.matrix.copy()
				y = M.col[1].xyz.normalized()
				rq = Quaternion((1, 0, 0, 0)).slerp(y.rotation_difference(tb), w * 0.8)
				h = M.translation.copy()
				pb.matrix = Matrix.Translation(h) @ rq.to_matrix().to_4x4() @ Matrix.Translation(-h) @ M
			bpy.context.view_layer.update()
		vatlib.render_still(os.path.join(out, "f%04d.png" % f))
	print("TWITCH %d frames -> %s" % (n, out))


if __name__ == "__main__":
	main()
