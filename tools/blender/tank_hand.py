"""The Tank-class v2's close-up reaching arm (HatchCam's: the arm that comes in through the breached
hatch or pod, BetaMeshes.tank_reach), modelled for the camera a metre away.

  blender -b --factory-startup --python tools/blender/tank_hand.py -- --out <pack> [--render DIR] [--blend PATH]

Before (2026-10-26, the Developer: "big gaps and seams"): the parts were cut out of the swarm mesh by
each vertex's strongest bone (tank_v2_extra.export_hand), so every triangle that spanned two parts was
dropped: the forearm ended in an open hexagon, the wrist ring and the palm's heel were gone (a gap
between the arm and the hand), the palm's wrist cap sat orphaned at the end of the forearm, and the
fingers were 3-sided sticks whose roots opened up as HatchCam curled them on their knuckles.

Now each part is its own closed, welded solid, built from the same joints and palette as the swarm
model (tank_v2: the right arm's elbow, wrist and knuckles, the fingers' curve, the thumb), with more
sides for the close-up:
  forearm   12 round, the flayed forearm's profile and bulges; a dome at the elbow (the upper arm, the
            same mesh, meets it there) and one at the wrist that sinks into the palm's heel
  palm      10 round, a rounded heel wrapping the wrist, the thenar swelling, knuckle bumps, closed
            ends; the thumb (7 round, a claw) part of it
  finger i  7 round, a knuckle ball centred on its pivot, sunk in the palm (HatchCam curls it about
            that point: no gap opens at any curl), a closed tip and its claw
Each part in its own frame exactly as before (the forearm elbow at the origin to the tip at z -1; the
palm the wrist at the origin, fingers -Z, X across the knuckles; each finger about its knuckle, meta
"base"), so HatchCam poses it unchanged. Its own 512 albedo baked from the same limb texels as the
swarm model's (tank_v2_tex.limb_texels: flayed fibre bands along the limb, pale tendon).
Pack: <out>/hand_<part>/mesh.json (static) and <out>/hand_albedo.png; tools/vat_import.gd turns each
into res://assets/beta/vat/tank_hand_<part>_mesh.res (and --albedo: tank_hand_albedo.res).
"""
import math
import os
import sys

import bpy
from mathutils import Matrix

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import tank_v2 as T  # noqa: E402
import tank_v2_tex as TX  # noqa: E402

V = T.V
SIDE = -1.0  # the right arm (the rest pose's -x): the one HatchCam uses
SX = "R"
MUSCLE, MUSCLE_HI, RIDGE, RECESS2, TENDON, CLAW = T.MUSCLE, T.MUSCLE_HI, T.RIDGE, T.RECESS2, T.TENDON, T.CLAW
mixc = T.mixc
TEX = 512


def _m(p):
	return V(p.x * SIDE, p.y, p.z)


def frames():
	"""The arm's joints and the hand's axes, as tank_v2.arm_pieces makes them (rest pose, curl 0)."""
	E, W, K = _m(T.ELBOW), _m(T.WRIST), _m(T.KNUCKLE)
	pd = (K - W).normalized()
	across = pd.cross(V(0, 1, 0)).normalized()
	if across.x * SIDE < 0:
		across = -across
	pnorm = across.cross(pd).normalized()
	if pnorm.y < 0:
		pnorm = -pnorm
	return E, W, K, pd, across, pnorm


def fingers(W, K, pd, across, down):
	"""(base, k1, k2, k3, d0, d2, cols) per finger: tank_v2.arm_pieces's, curl 0."""
	out = []
	for i, (off, ln, spread) in enumerate([(-0.13, 0.72, -0.28), (-0.045, 0.82, -0.08), (0.045, 0.8, 0.1), (0.13, 0.66, 0.3)]):
		base = K + across * off - pd * 0.05
		cv = 0.12 * T.hash1(i * 3.3 + SIDE)
		d0 = (pd * math.cos(0.35 + cv * 0.6) + down * math.sin(0.35 + cv * 0.6) + across * spread).normalized()
		k1 = base + d0 * ln * 0.42
		d1 = (pd * math.cos(0.85 + cv * 0.9) + down * math.sin(0.85 + cv * 0.9) + across * spread * 0.6).normalized()
		k2 = k1 + d1 * ln * 0.33
		d2 = (pd * math.cos(1.25 + cv * 0.8) + down * math.sin(1.25 + cv * 0.8) + across * spread * 0.3).normalized()
		k3 = k2 + d2 * ln * 0.2
		out.append((base, k1, k2, k3, d0, d2))
	return out


def _bw(n):
	return [{"hand." + SX: 1.0}] * n


def build():
	"""-> (pieces, {part: [piece names]}, joints dict)."""
	E, W, K, pd, across, pnorm = frames()
	down = -pnorm
	ps = []
	# --- the forearm: elbow (a ball: the upper arm meets it) to the wrist, a dome into the palm's heel
	fd = (W - E).normalized()
	inner = V(-SIDE, 0.2, -0.3)
	ff = [0.0, 0.13, 0.25, 0.36, 0.5, 0.62, 0.75, 0.86, 1.0]
	pts = [E - fd * 0.16, E - fd * 0.1] + [E.lerp(W, f) for f in ff] + [W + fd * 0.035, W + fd * 0.06]
	radii = [0.1, 0.17, 0.21, 0.29, 0.285, 0.26, 0.225, 0.19, 0.165, 0.15, 0.115, 0.095, 0.06]
	bulge = [None, None, None, (inner, 0.35), (inner, 0.3), (V(SIDE, 0.4, 0), 0.25), (V(SIDE, 0.4, 0), 0.15), (inner, 0.2), (inner, 0.1), None, None, None, None]
	cols = [mixc(MUSCLE, TENDON, 0.6), mixc(MUSCLE, TENDON, 0.6), mixc(MUSCLE, TENDON, 0.5),
		[RIDGE, MUSCLE_HI, MUSCLE, RECESS2, MUSCLE, MUSCLE_HI, RIDGE], [MUSCLE_HI, MUSCLE, RECESS2, MUSCLE, MUSCLE_HI, RIDGE],
		MUSCLE_HI, [MUSCLE, MUSCLE_HI, RECESS2, MUSCLE], mixc(MUSCLE, RECESS2, 0.4), mixc(MUSCLE, TENDON, 0.25),
		mixc(MUSCLE, TENDON, 0.4), mixc(MUSCLE, TENDON, 0.6), mixc(MUSCLE, TENDON, 0.7), mixc(MUSCLE, TENDON, 0.7)]
	ten = [0.6, 0.6, 0.4, 0, 0, 0, 0.1, 0.2, 0.35, 0.5, 0.8, 0.8, 0.8]
	wet = [0.3, 0.3, 0.2, 0, 0, 0, 0, 0, 0.1, 0.2, 0.35, 0.35, 0.35]
	fa = T.Piece("armR", 4.0, T.SURF_SKIN)
	T.tube(fa, pts, radii, 12, cols, _bw(len(pts)), [i / len(pts) for i in range(len(pts))], ten=ten, wet=wet, bulge=bulge, caps=(True, True), ref=pnorm)
	ps.append(fa)
	# --- the palm: a rounded heel round the wrist, wide and flat to the knuckles, closed ends
	ppts = [W - pd * 0.13, W - pd * 0.06, W + pd * 0.02, W.lerp(K, 0.35), W.lerp(K, 0.7), K + pd * 0.0, K + pd * 0.06, K + pd * 0.095]
	pr = [0.08, 0.135, 0.155, 0.185, 0.205, 0.22, 0.19, 0.12]
	pys = [0.8, 0.72, 0.62, 0.5, 0.45, 0.44, 0.42, 0.42]
	thenar = (-across + down * 0.6).normalized()
	pbul = [None, None, (thenar, 0.15), (thenar, 0.32), (thenar, 0.18), (pnorm, 0.14), (pnorm, 0.1), None]
	pcols = [mixc(MUSCLE, TENDON, 0.5), mixc(MUSCLE, TENDON, 0.45), mixc(MUSCLE, TENDON, 0.4), [MUSCLE_HI, MUSCLE, RECESS2, MUSCLE],
		[MUSCLE, MUSCLE_HI, RECESS2], [mixc(MUSCLE, TENDON, 0.5), MUSCLE], mixc(MUSCLE, TENDON, 0.4), mixc(MUSCLE, TENDON, 0.45)]
	palm = T.Piece("palmR", 4.0, T.SURF_SKIN)
	T.tube(palm, ppts, pr, 10, pcols, _bw(len(ppts)), [0.6 + 0.02 * i for i in range(len(ppts))], ys=pys, ref=pnorm,
		ten=[0.6, 0.5, 0.4, 0.2, 0.2, 0.5, 0.5, 0.4], wet=[0.2] * len(ppts), bulge=pbul, caps=(True, True))
	ps.append(palm)
	# --- the thumb (part of the palm's mesh): its root deep in the thenar swelling, a claw
	tb = W.lerp(K, 0.4) - across * 0.13
	td = (pd * 0.55 - across * 0.6 + down * 0.5).normalized()
	t1 = tb + td * 0.24
	t2d = (pd * 0.6 + down * 0.7 - across * 0.2).normalized()
	t2 = t1 + t2d * 0.18
	thumb = T.Piece("fingersT", 5.0, T.SURF_SKIN)
	tpts = [tb + across * 0.03 - td * 0.02, tb + across * 0.02 + td * 0.02, tb + td * 0.07, tb.lerp(t1, 0.6), t1, t1.lerp(t2, 0.55), t2]  # (the root inside the palm, clear of its back)
	T.tube(thumb, tpts, [0.04, 0.06, 0.075, 0.07, 0.064, 0.054, 0.042], 7,
		[MUSCLE, MUSCLE, MUSCLE, MUSCLE_HI, mixc(MUSCLE_HI, TENDON, 0.5), MUSCLE, MUSCLE], _bw(len(tpts)), [0.7] * len(tpts),
		ten=[0.3, 0.3, 0.3, 0.4, 0.7, 0.3, 0.2], wet=[0.1] * len(tpts), phase=0.5, caps=(True, True))
	T.cone(thumb, t2 - t2d * 0.015, t2 + (pd * 0.4 + down).normalized() * 0.12, 0.034, 6, CLAW, {"hand." + SX: 1.0}, 0.8)
	ps.append(thumb)
	parts = {"forearm": ["armR"], "palm": ["palmR", "fingersT"]}
	bases = {}
	# --- the fingers: each on a knuckle ball centred on its pivot (sunk in the palm), a closed tip, a claw
	for i, (base, k1, k2, k3, d0, d2) in enumerate(fingers(W, K, pd, across, down)):
		fg = T.Piece("fingers%d" % i, 5.0, T.SURF_SKIN)
		fpts = [base - d0 * 0.075, base - d0 * 0.04, base, base.lerp(k1, 0.5), k1, k1.lerp(k2, 0.5), k2, k2.lerp(k3, 0.6), k3]
		fr = [0.045, 0.074, 0.082, 0.072, 0.07, 0.063, 0.06, 0.054, 0.046]
		fcols = [mixc(MUSCLE, TENDON, 0.45), mixc(MUSCLE, TENDON, 0.45), mixc(MUSCLE, TENDON, 0.5), MUSCLE, mixc(MUSCLE_HI, TENDON, 0.5),
			MUSCLE, mixc(MUSCLE, TENDON, 0.45), MUSCLE, MUSCLE]
		T.tube(fg, fpts, fr, 7, fcols, _bw(len(fpts)), [0.75 + 0.03 * j for j in range(len(fpts))],
			ten=[0.5, 0.5, 0.6, 0.3, 0.75, 0.3, 0.6, 0.3, 0.2], wet=[0.2, 0.2, 0.3, 0.2, 0.4, 0.2, 0.3, 0.2, 0.1], phase=0.5, caps=(True, True))
		T.cone(fg, k3 - d2 * 0.015, k3 + d2 * 0.14 + down * 0.02, 0.038, 6, CLAW, {"hand." + SX: 1.0}, 1.0)
		ps.append(fg)
		parts["finger%d" % i] = [fg.name]
		bases["finger%d" % i] = base
	return ps, parts, {"E": E, "W": W, "K": K, "pd": pd, "across": across, "bases": bases, "fd": fd}


def export(out_dir, render_dir=None, blend=None):
	import tank_v2_extra as EX
	if bpy.context.object is not None and bpy.context.object.mode != 'OBJECT':
		bpy.ops.object.mode_set(mode='OBJECT')
	for ob in bpy.context.scene.objects:
		ob.select_set(False)
	ps, parts, J = build()
	ranges = {}
	n0 = 0
	for pc in ps:
		ranges[pc.name] = (n0, n0 + len(pc.p))
		n0 += len(pc.p)
	m = TX.Model(ps)
	TX.unwrap(m, margin=0.01, boost_fn=lambda k, front: 1.0)
	m = TX.split_uv(m)
	os.makedirs(out_dir, exist_ok=True)
	img = TX.bake_texture(m, TEX, os.path.join(out_dir, "hand_albedo.png"), name="tank_hand_albedo")
	src = m.att["src"]

	def piece_of(i):
		s = src[i]
		for nm, (a, b) in ranges.items():
			if a <= s < b:
				return nm
		return None
	pv = [piece_of(i) for i in range(len(m.p))]
	# the hand's frame (export_hand's): Z = -fingers, X = across the knuckles, Y = Z x X
	Z = -J["pd"]
	X = J["across"]
	Y = Z.cross(X).normalized()
	inv = Matrix((X, Y, Z)).transposed().inverted()
	fz = -J["fd"]
	fx = (X - fz * X.dot(fz)).normalized()
	fy = fz.cross(fx).normalized()
	finv = Matrix((fx, fy, fz)).transposed().inverted()
	total = 0
	for part, names in parts.items():
		vids = [i for i in range(len(m.p)) if pv[i] in names]
		vs = set(vids)
		tris = [t for t in m.f if t[0] in vs and t[1] in vs and t[2] in vs]
		remap = {v: k for k, v in enumerate(vids)}
		meta = {}
		if part == "forearm":
			pts = [finv @ (m.p[i] - J["E"]) for i in vids]
			zmin = min(q.z for q in pts)
			pts = [V(q.x, q.y, q.z / -zmin) for q in pts]  # (the wrist's dome tip at z -1: HatchCam's _fore_end)
			meta = {"length": -zmin}
		elif part.startswith("finger"):
			b = J["bases"][part]
			pts = [inv @ (m.p[i] - b) for i in vids]
			bb = inv @ (b - J["W"])
			meta = {"base": [bb.x, bb.y, bb.z]}
		else:
			pts = [inv @ (m.p[i] - J["W"]) for i in vids]
		d = os.path.join(out_dir, "hand_" + part)
		os.makedirs(d, exist_ok=True)
		EX._write_part(os.path.join(d, "mesh.json"), pts, [m.col[i] for i in vids], [m.vuv[i] for i in vids],
			[(remap[x], remap[y], remap[z]) for x, y, z in tris], meta)
		total += len(tris)
		print("TANK hand %-8s %4d verts %4d tris" % (part, len(vids), len(tris)))
	print("TANK hand total %d tris -> %s" % (total, out_dir))
	if render_dir or blend:
		ob = TX.to_object("tank_hand", m, material=TX.tex_material(img))
		if render_dir:
			os.makedirs(render_dir, exist_ok=True)
			cam = T.setup_scene()
			c = J["W"].lerp(J["K"], 0.6)
			for nm, eye in (("side", c + V(-1.6, 0.3, 0.2)), ("front", c + V(0.2, 0.2, -1.8)), ("under", c + V(-0.6, -1.4, -0.9)),
					("back", c + V(0.3, 1.6, -0.6)), ("arm", c + V(-2.2, 0.6, 1.2))):
				T.look(cam, eye, c, 50)
				T.render(os.path.join(render_dir, nm + ".png"))
		if blend:
			img.pack()
			os.makedirs(os.path.dirname(blend), exist_ok=True)
			bpy.ops.wm.save_as_mainfile(filepath=blend)
	return m


def main():
	bpy.ops.wm.read_factory_settings(use_empty=True)
	export(T._arg("--out"), T._arg("--render"), T._arg("--blend"))


if __name__ == "__main__":
	main()
