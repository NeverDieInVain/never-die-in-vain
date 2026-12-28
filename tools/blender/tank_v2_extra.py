"""The Tank-class v2's mid LOD and its corpses (tools/blender/tank_v2_anim.py calls these).

Mid LOD: what the swarm mostly draws. The live mesh decimated in Blender (collapse, ~360 triangles),
each of its corners snapped back to one of the live mesh's own vertices (so the LOD is an index list
over the same vertex buffer: the VAT, the texture and the rig all work on it unchanged), picking per
triangle the corners whose UVs sit together (no smeared texture across a seam). Written into the
pack's mesh.json as "lod_mid" (+ "lod_key"); MeshLod.with_mid uses it instead of its own pass.

Corpses (BetaMeshes.tank_dead(1..4), Swarm's prebuilt corpse chunks): the live mesh skinned into a
dead sprawl by our own linear-blend skinning (any matrix, so the slumped body can also deflate),
parts blown off left out (a ragged gory stump and a splintered bone at the break: vertex-colour
pieces, alpha 0.2 = CORPSE_WOUND_A so the shader keeps them pale), the back torn open (a gore pit,
broken ribs), laid flat (<= ~1.3 m) on y = 0. Same UVs: the same texture.
  1 limbs  the left arm and the two front left legs gone (heavy kills: 120 mm, 57 mm, blasts)
  2 split  the back torn open, the right hand and a middle leg gone (rifle fire)
  3 stalk  the sensor stalk snapped (the pod gone), a hind leg gone (rifle fire)
  4 blown  split open, the stalk snapped, the right arm and both hind legs gone (heavy)
"""
import math

import bmesh
import bpy
from mathutils import Matrix, Vector
from mathutils.kdtree import KDTree

import tank_v2 as T
import tank_v2_tex as TX

V = T.V


# --- mid LOD -------------------------------------------------------------------------------------------
def mid_lod(m, target=360):
	col_of = m.att["src"]
	ncol = max(col_of) + 1
	src_p = [None] * ncol
	splits = [[] for _ in range(ncol)]
	for i, c in enumerate(col_of):
		src_p[c] = m.p[i]
		splits[c].append(i)
	faces = []
	seen = set()
	for f in m.f:
		t = (col_of[f[0]], col_of[f[1]], col_of[f[2]])
		if len(set(t)) == 3 and t not in seen:
			seen.add(t)
			faces.append(t)
	me = bpy.data.meshes.new("lod_tmp")
	me.from_pydata([tuple(T.BL(q)) for q in src_p], [], [(a, c, b) for a, b, c in faces])
	me.update()
	ob = bpy.data.objects.new("lod_tmp", me)
	bpy.context.scene.collection.objects.link(ob)
	md = ob.modifiers.new("dec", 'DECIMATE')
	md.ratio = target / max(len(faces), 1)
	md.use_symmetry = True
	md.symmetry_axis = 'X'
	md.use_collapse_triangulate = True
	bpy.context.view_layer.update()
	dg = bpy.context.evaluated_depsgraph_get()
	lo = bpy.data.meshes.new_from_object(ob.evaluated_get(dg))
	kd = KDTree(ncol)
	for c, q in enumerate(src_p):
		kd.insert(q, c)
	kd.balance()
	lo_tris = []
	part = m.att["part"]
	for pl in lo.polygons:
		vs = [Vector((lo.vertices[v].co.x, lo.vertices[v].co.z, lo.vertices[v].co.y)) for v in pl.vertices]
		cs = [kd.find(q)[1] for q in vs]
		if len(set(cs)) < 3:
			continue
		lo_tris.append((cs[0], cs[2], cs[1]))  # (back to our winding)
	idx = []
	err = 0.0
	for t in lo_tris:
		best = None
		for a in splits[t[0]]:
			for b in splits[t[1]]:
				for c in splits[t[2]]:
					ua, ub, uc = m.vuv[a], m.vuv[b], m.vuv[c]
					d = (ua - ub).length + (ub - uc).length + (uc - ua).length
					if best is None or d < best[0]:
						best = (d, a, b, c)
		idx += [best[1], best[3], best[2]]  # (Godot's clockwise front faces)
	for q in lo.vertices:
		p = Vector((q.co.x, q.co.z, q.co.y))
		err = max(err, (p - src_p[kd.find(p)[1]]).length)
	bpy.data.objects.remove(ob)
	bpy.data.meshes.remove(me)
	bpy.data.meshes.remove(lo)
	print("TANK v2 mid LOD %d tris (from %d), snap error %.3f m" % (len(idx) // 3, len(m.f), err))
	return idx


# --- corpses -------------------------------------------------------------------------------------------
GORE = (0.3, 0.02, 0.02)
GORE2 = (0.46, 0.05, 0.04)
BONE = (0.86, 0.82, 0.72)
WOUND_A = 0.2  # BetaMeshes.CORPSE_WOUND_A
CUT_MEAT = (0.78, 0.36, 0.34)  # (a clean cut's face: BetaMeshes._TISSUE2-ish)
CUT_FAT = (0.9, 0.72, 0.6)


def skin_points(m, mats):
	"""Linear-blend skinning of the live mesh's rest points by {bone: 4x4} (Godot frame)."""
	out = []
	for i, q in enumerate(m.p):
		acc = Vector((0, 0, 0))
		tw = 0.0
		for b, w in m.bw[i].items():
			M = mats.get(b, Matrix.Identity(4))
			acc += (M @ q) * w
			tw += w
		out.append(acc / tw if tw > 0 else q.copy())
	return out


def dominant(m, i):
	best = max(m.bw[i].items(), key=lambda kv: kv[1])
	return best[0]


def corpse_pose(A, seed, face_up):
	"""The sprawl: the body slumped onto the ground (tipped back face-up or rolled onto its side),
	legs splayed out flat, arms flopped out to the sides, the stalk toppled with the pod on the ground."""
	p = A.Pose()
	h = lambda k: T.hash1(seed * 31.0 + k)
	p.off = V(0, -0.3, 0)
	p.pitch = 0.55 if face_up else -0.15
	p.roll = (h(1) - 0.5) * 0.5 + (0.0 if face_up else 0.35)
	p.jaw = 0.45 + 0.3 * h(2)
	p.stalk = (-1.25 if face_up else -1.0, (h(3) - 0.5) * 1.2)
	p.bulb = (-0.4, 0.0)
	for side in (1.0, -1.0):
		for k in range(3):
			f0 = A.REST[("foot", k, side)]
			spread = 0.35 + 0.3 * h(10 + k + side)
			p.feet[(k, side)] = V(f0.x * (1.0 + spread), 0.05, f0.z * (1.0 + 0.3 * h(20 + k)))
			p.lift_pole[(k, side)] = -0.8
		w0 = A.REST[("wr", side)]
		p.wrist[side] = V(side * (2.1 + 0.4 * h(30 + side)), 0.6, -0.4 - 0.9 * h(40 + side))
		p.curl[side] = 0.5 + 0.5 * h(50 + side)
		p.elbow_pole[side] = V(side, -0.2, 0.3)
	return p


LOSE = {
	"la": ("upperarm.L", "forearm.L", "hand.L", "finger", "thumb"),
	"ra": ("upperarm.R", "forearm.R", "hand.R", "finger", "thumb"),
	"rh": ("hand.R", "finger", "thumb"),
}


def _lost(bone, lose):
	for key in lose:
		if key in ("la", "ra", "rh"):
			s = "L" if key[0] == "l" else "R"
			names = LOSE[key]
			if bone in names[:3] or ((bone.startswith("finger") or bone.startswith("thumb")) and bone.endswith("." + s)):
				return True
		else:  # a leg: "l0".."r2"
			s = "L" if key[0] == "l" else "R"
			k = key[1]
			if bone in ("thigh%s.%s" % (k, s), "shin%s.%s" % (k, s)):
				return True
	return False


def _chop(m, mats, P):
	"""The sword's cut: across the body's middle (rest z = the body's mid), from the back down to just above
	the belly. Everything ahead of it (the head, the arms, the front legs) swung open on a hinge along the
	belly (CHOP_OPEN rad), P moved in place. -> {"front": per-vertex bool, the cut's frame (posed)}."""
	zs = [m.p[i].z for i in range(len(m.p)) if dominant(m, i) == "body"]
	zc = (min(zs) + max(zs)) * 0.5 + 0.1
	Mb = mats["body"]
	ys = [m.p[i].y for i in range(len(m.p)) if dominant(m, i) == "body"]
	yb = min(ys) + 0.18  # (the hinge: the belly's skin left whole)
	hinge = Mb @ V(0, yb, zc)
	axis = (Mb.to_3x3() @ V(1, 0, 0)).normalized()
	R = Matrix.Rotation(-CHOP_OPEN, 3, axis)
	front = []
	for i in range(len(m.p)):
		f = m.p[i].z < zc
		front.append(f)
		if f:
			P[i] = hinge + R @ (P[i] - hinge)
	up = (Mb.to_3x3() @ V(0, 1, 0)).normalized()
	fwd = (Mb.to_3x3() @ V(0, 0, -1)).normalized()
	xs = [abs(m.p[i].x) for i in range(len(m.p)) if dominant(m, i) == "body" and abs(m.p[i].z - zc) < 0.2]
	half_w = max(xs) * 0.92 if xs else 0.8
	top = max([m.p[i].y for i in range(len(m.p)) if dominant(m, i) == "body" and abs(m.p[i].z - zc) < 0.2] or [yb + 1.2])
	return {"front": front, "hinge": hinge, "axis": axis, "R": R, "up": up, "fwd": fwd, "half_w": half_w,
		"h": top - yb, "Mb": Mb, "zc": zc, "yb": yb}


CHOP_OPEN = 0.85


def _chop_faces(out, ch, seed):
	"""The two raw faces of the cut, an oval of meat each (the front one swung with its half), the spine's
	bone and broken ribs in them, gore running down."""
	for side in (0, 1):
		c = ch["hinge"] + ch["up"] * ch["h"] * 0.5
		up = ch["up"]
		n = ch["fwd"] * (1.0 if side == 1 else -1.0)  # (the rear face looks forward, the front one back)
		if side == 0:
			c = ch["hinge"] + ch["R"] @ (c - ch["hinge"])
			up = ch["R"] @ up
			n = ch["R"] @ n
		rt = up.cross(n).normalized()
		base = len(out["p"])
		_add(out, c, GORE2, WOUND_A)
		ring = 12
		for k in range(ring):
			a = math.tau * k / ring
			wob = 0.85 + 0.25 * T.hash1(seed * 3 + k + side * 17)
			q = c + rt * math.cos(a) * ch["half_w"] * wob + up * math.sin(a) * ch["h"] * 0.5 * wob
			_add(out, q, CUT_FAT if k % 2 else CUT_MEAT, WOUND_A)  # (the cut's edge: pale fat and meat, stays pale dead)
		for k in range(ring):
			a, b = base + 1 + k, base + 1 + (k + 1) % ring
			out["f"].append((base, a, b) if side == 1 else (base, b, a))
		# the spine (a bone stub through the face) and a few ribs' broken ends
		sp = c + up * ch["h"] * 0.32
		bb = len(out["p"])
		for j in range(4):
			a = math.tau * j / 4
			_add(out, sp + rt * math.cos(a) * 0.09 + up * math.sin(a) * 0.09, BONE, WOUND_A)
		tip = sp + n * 0.22
		_add(out, tip, BONE, WOUND_A)
		for j in range(4):
			out["f"].append((bb + j, bb + (j + 1) % 4, bb + 4))
		for r in range(3):
			for sd in (-1.0, 1.0):
				b0 = c + rt * sd * ch["half_w"] * (0.35 + 0.15 * r) + up * ch["h"] * (0.2 - 0.12 * r)
				t2 = b0 + n * (0.12 + 0.1 * T.hash1(seed + r + sd)) + rt * sd * 0.08
				b1 = len(out["p"])
				_add(out, b0 + up * 0.04, BONE, WOUND_A)
				_add(out, b0 - up * 0.04, BONE, WOUND_A)
				_add(out, t2, BONE, WOUND_A)
				out["f"].append((b1, b1 + 1, b1 + 2))
				out["f"].append((b1 + 1, b1, b1 + 2))


def stump(out, at, d, r, rng_seed):
	"""A ragged gory stump out along d at `at` (r thick) and a splintered bone out of it."""
	d = d.normalized()
	u, vv = T.ring_frame(d, None, V(0, 1, 0) if abs(d.y) < 0.9 else V(1, 0, 0))
	end = at + d * r * 1.1
	ring0 = [at + (u * math.cos(a) + vv * math.sin(a)) * r for a in (math.tau * k / 5 for k in range(5))]
	ring1 = [end + (u * math.cos(a) + vv * math.sin(a)) * r * (0.75 + 0.4 * T.hash1(rng_seed + k)) for k, a in enumerate(math.tau * k / 5 for k in range(5))]
	tip = end + d * r * 0.3
	base = len(out["p"])
	for q in ring0:
		_add(out, q, GORE, 1.0)
	for q in ring1:
		_add(out, q, GORE2, WOUND_A)
	_add(out, tip, GORE, WOUND_A)
	for k in range(5):
		k2 = (k + 1) % 5
		out["f"] += [(base + k, base + k2, base + 5 + k2), (base + k, base + 5 + k2, base + 5 + k), (base + 5 + k, base + 5 + k2, base + 10)]
	b0 = at + d * r * 0.5
	b1 = end + d * r * 1.6 + u * r * 0.3
	bb = len(out["p"])
	for k in range(3):
		a = math.tau * k / 3
		_add(out, b0 + (u * math.cos(a) + vv * math.sin(a)) * r * 0.3, BONE, WOUND_A)
	_add(out, b1, BONE, WOUND_A)
	out["f"] += [(bb, bb + 1, bb + 3), (bb + 1, bb + 2, bb + 3), (bb + 2, bb, bb + 3)]


def _add(out, q, col, a):
	out["p"].append(q.copy())
	out["c"].append(col)
	out["a"].append(a)


def corpse(A, m, o):
	"""One corpse variant -> a Model-like dict for write_static (Godot frame, metres, on y = 0)."""
	seed = o["seed"]
	lose = o.get("lose", [])
	if o.get("death"):
		fn = [c[1] for c in A.CYCLES if c[0] == o["death"]][0]
		pose = fn(1.0)
	else:
		pose = corpse_pose(A, seed, o.get("face_up", True))
	mats = A.solve(pose)
	P = skin_points(m, mats)
	chop = _chop(m, mats, P) if o.get("chop") else None
	keep_v = [True] * len(m.p)
	J = T.JOINTS
	for i in range(len(m.p)):
		b = dominant(m, i)
		if _lost(b, lose):
			keep_v[i] = False
		if o.get("snap") and b in ("bulb",) or (o.get("snap") and b == "stalk" and m.p[i].y > T.STALK[1].y):
			keep_v[i] = False
		if o.get("split") and b == "body" and m.p[i].y > 1.65 and m.p[i].z > -0.25 and abs(m.p[i].x) < 0.85:
			keep_v[i] = False  # (the back torn open)
	tris = [f for f in m.f if keep_v[f[0]] and keep_v[f[1]] and keep_v[f[2]]]
	# (the Developer 2026-11-16: the swap from the dying body to this one "very sudden and jarring") the parts it
	# loses are kept on their own copy of their vertices, custom0.z 2, and dissolve out after the swap while the
	# stumps, bone and gore (custom0.z 3) dissolve in: swarm.gdshader xfade
	lost_t = [] if o.get("chop") else [f for f in m.f if not (keep_v[f[0]] and keep_v[f[1]] and keep_v[f[2]])]
	extra = {"p": [], "c": [], "a": [], "f": []}
	if chop:
		front = chop["front"]
		tris = [f for f in tris if len({front[f[0]], front[f[1]], front[f[2]]}) == 1]  # (the cut: nothing spans it)
		_chop_faces(extra, chop, seed)
	# stumps at the breaks
	for key in lose:
		s = "L" if key[0] == "l" else "R"
		if key in ("la", "ra"):
			jn = "upperarm." + s
			h0, t0 = J[jn][0], J[jn][1]
			at = mats[jn] @ h0.lerp(t0, 0.18)
			stump(extra, at, (mats[jn] @ t0) - at, 0.28, seed * 7)
		elif key == "rh":
			jn = "hand.R"
			at = mats["forearm.R"] @ J[jn][0]
			stump(extra, at, (mats["forearm.R"] @ J[jn][0]) - (mats["forearm.R"] @ J["forearm.R"][0]), 0.12, seed * 11)
		else:
			k = key[1]
			jn = "thigh%s.%s" % (k, s)
			h0, t0 = J[jn][0], J[jn][1]
			at = mats[jn] @ h0.lerp(t0, 0.22)
			stump(extra, at, (mats[jn] @ t0) - at, 0.26, seed * 13 + int(k))
	if o.get("snap"):
		jn = "stalk"
		at = mats[jn] @ T.STALK[1]
		stump(extra, at, (mats[jn] @ T.STALK[2]) - at, 0.2, seed * 17)
	if o.get("split"):
		# the pit: a dark gory floor in the hole, the spine down it, broken ribs jutting up and out
		Mb = mats["body"]
		c = Mb @ V(0, 1.55, 0.35)
		up = (Mb.to_3x3() @ V(0, 1, 0)).normalized()
		fwd = (Mb.to_3x3() @ V(0, 0, -1)).normalized()
		rt = up.cross(fwd).normalized()
		base = len(extra["p"])
		ring = []
		for k in range(8):
			a = math.tau * k / 8
			ring.append(c + rt * math.cos(a) * 0.8 + fwd * math.sin(a) * 0.7 - up * 0.05)
		_add(extra, c - up * 0.25, GORE, WOUND_A)
		for q in ring:
			_add(extra, q, GORE2, WOUND_A)
		for k in range(8):
			extra["f"].append((base, base + 1 + k, base + 1 + (k + 1) % 8))
		for k in range(4):
			z = -0.45 + k * 0.3
			for sd in (-1.0, 1.0):
				hh = T.hash1(seed * 5 + k * 3 + sd)
				b0 = c + fwd * z * -1.0 + rt * sd * 0.12
				tip = b0 + rt * sd * (0.6 + 0.3 * hh) + up * (0.35 + 0.25 * hh)
				bb = len(extra["p"])
				u, vv = T.ring_frame((tip - b0).normalized(), None, V(0, 1, 0))
				for j in range(3):
					a = math.tau * j / 3
					_add(extra, b0 + (u * math.cos(a) + vv * math.sin(a)) * 0.06, BONE, WOUND_A)
				_add(extra, tip, BONE, WOUND_A)
				extra["f"] += [(bb, bb + 1, bb + 3), (bb + 1, bb + 2, bb + 3), (bb + 2, bb, bb + 3)]
	# lay it on the ground, flat: the lowest point on y = 0, deflated to <= 1.3 m
	used = sorted({i for f in tris for i in f})
	ys = [P[i].y for i in used] + [q.y for q in extra["p"]]
	# (a death's corpse: in the dying body's own frame, y = 0 its ground, so it is that death's last frame exactly; the
	# death leaves arms and the belly sunk in the dirt, and lifting the lowest point to the ground stood the body on
	# its buried arms like stilts: the Developer 2026-11-16, "some tanks are standing on limbs dead")
	y0 = 0.0 if o.get("death") else min(ys)
	y1 = max(ys)
	# (a death's corpse: never squashed: the dying body ends at its full height and the corpse swapped in must match it;
	# the Developer 2026-11-16, the swap "very sudden and jarring": capped at MAX_H it dropped flat at the swap)
	k = 1.0 if o.get("death") else min(1.0, 1.3 / max(y1 - y0, 1e-3))
	remap = {}
	out = {"p": [], "c": [], "a": [], "part": [], "surf": [], "uv": [], "vc": [], "xf": [], "f": []}
	def _vert(i, xf):
		q = P[i]
		out["p"].append(V(q.x, (q.y - y0) * k, q.z))
		out["c"].append(m.col[i])
		out["a"].append(m.alpha[i])
		out["part"].append(m.att["part"][i])
		out["surf"].append(m.att["surf"][i])
		out["uv"].append(m.vuv[i])
		out["vc"].append(1.0 if (m.att["kind"][i] >= 9.0 or m.att["kind"][i] in (1.0, 4.0)) else 0.0)
		out["xf"].append(xf)
		return len(out["p"]) - 1
	for i in used:
		remap[i] = _vert(i, 0.0)
	out["f"] = [(remap[a], remap[b], remap[c]) for a, b, c in tris]
	remap_l = {}
	for f in lost_t:
		for i in f:
			if i not in remap_l:
				remap_l[i] = _vert(i, 2.0)
	lost_f = [(remap_l[a], remap_l[b], remap_l[c]) for a, b, c in lost_t]
	base = len(out["p"])
	for j, q in enumerate(extra["p"]):
		out["p"].append(V(q.x, (q.y - y0) * k, q.z))
		out["c"].append(extra["c"][j])
		out["a"].append(extra["a"][j])
		out["part"].append(0.0)
		out["surf"].append(T.SURF_SKIN)
		out["uv"].append(Vector((0, 0)))
		out["vc"].append(1.0)
		out["xf"].append(3.0)
	out["f"] += [(base + a, base + b, base + c) for a, b, c in extra["f"]]
	# cheaper than the live one: the textured skin decimated onto its own vertices (the gore kept)
	n_skin = base
	skin = [t for t in out["f"] if t[0] < n_skin and t[1] < n_skin and t[2] < n_skin]
	gore = [t for t in out["f"] if not (t[0] < n_skin and t[1] < n_skin and t[2] < n_skin)]
	n_sk = len(skin)
	skin = decimate_onto(out["p"], skin, out["uv"], o.get("tris", 820))
	if lost_f:  # (at the same rate as the rest)
		lost_f = decimate_onto(out["p"], lost_f, out["uv"], max(8, int(len(lost_f) * o.get("tris", 820) / max(n_sk, 1))))
	# (the decimation snaps a corner to any vertex at its spot: the leaving parts keep their own copies, the rest theirs)
	k2l = {remap[i]: remap_l[i] for i in remap_l if i in remap}
	l2k = {v: kk for kk, v in k2l.items()}
	skin = [tuple(l2k.get(x, x) for x in t) for t in skin]
	lost_f = [tuple(k2l.get(x, x) for x in t) for t in lost_f]
	out["f"] = skin + gore + lost_f
	print("TANK v2 corpse %s: %d tris (%d leaving), %.2f m high" % (o["name"], len(out["f"]), len(lost_f), (y1 - y0) * k))
	return out


def decimate_onto(pts, tris, uvs, target):
	"""Blender's collapse decimation of a triangle list, every corner snapped back onto one of the
	mesh's own vertices (the one at that spot whose UV sits with the triangle's others)."""
	key = lambda q: (round(q.x * 2000), round(q.y * 2000), round(q.z * 2000))
	weld = {}
	wid = []
	wp = []
	for q in pts:
		k = key(q)
		if k not in weld:
			weld[k] = len(wp)
			wp.append(q)
		wid.append(weld[k])
	splits = [[] for _ in wp]
	for i, w in enumerate(wid):
		splits[w].append(i)
	faces = []
	for a, b, c in tris:
		t = (wid[a], wid[b], wid[c])
		if len(set(t)) == 3:
			faces.append(t)
	if len(faces) <= target:
		return tris
	me = bpy.data.meshes.new("dec_tmp")
	me.from_pydata([tuple(T.BL(q)) for q in wp], [], [(a, c, b) for a, b, c in faces])
	me.update()
	ob = bpy.data.objects.new("dec_tmp", me)
	bpy.context.scene.collection.objects.link(ob)
	md = ob.modifiers.new("dec", 'DECIMATE')
	md.ratio = target / len(faces)
	md.use_collapse_triangulate = True
	bpy.context.view_layer.update()
	lo = bpy.data.meshes.new_from_object(ob.evaluated_get(bpy.context.evaluated_depsgraph_get()))
	kd = KDTree(len(wp))
	for i, q in enumerate(wp):
		kd.insert(q, i)
	kd.balance()
	out = []
	for pl in lo.polygons:
		cs = [kd.find(Vector((lo.vertices[v].co.x, lo.vertices[v].co.z, lo.vertices[v].co.y)))[1] for v in pl.vertices]
		if len(set(cs)) < 3:
			continue
		cs = [cs[0], cs[2], cs[1]]
		best = None
		for a in splits[cs[0]]:
			for b in splits[cs[1]]:
				for c in splits[cs[2]]:
					d = (uvs[a] - uvs[b]).length + (uvs[b] - uvs[c]).length + (uvs[c] - uvs[a]).length
					if best is None or d < best[0]:
						best = (d, a, b, c)
		out.append((best[1], best[2], best[3]))
	bpy.data.objects.remove(ob)
	bpy.data.meshes.remove(me)
	bpy.data.meshes.remove(lo)
	return out


def write_static(cm, path):
	"""A static mesh (no VAT) in the pack's mesh.json format (+ custom0: uv, 0, vertex-colour flag)."""
	import json
	n = len(cm["p"])
	# normals from the faces, welded by position
	key = lambda q: (round(q.x * 1000), round(q.y * 1000), round(q.z * 1000))
	acc = {}
	for a, b, c in cm["f"]:
		nn = (cm["p"][b] - cm["p"][a]).cross(cm["p"][c] - cm["p"][a])
		for i in (a, b, c):
			acc[key(cm["p"][i])] = acc.get(key(cm["p"][i]), Vector((0, 0, 0))) + nn
	nrm = [acc.get(key(q), Vector((0, 1, 0))) for q in cm["p"]]  # (a vertex the decimation left unused: any normal)
	nrm = [q.normalized() if q.length > 1e-12 else Vector((0, 1, 0)) for q in nrm]
	data = {"vertex_count": n, "static": True,
		"verts": [round(c, 5) for q in cm["p"] for c in (q.x, q.y, q.z)],
		"normals": [round(c, 4) for q in nrm for c in (q.x, q.y, q.z)],
		"colors": [round(x, 4) for i in range(n) for x in (cm["c"][i][0], cm["c"][i][1], cm["c"][i][2], cm["a"][i])],
		"uv": [x for i in range(n) for x in (cm["part"][i], cm["surf"][i])],
		"groups": [0] * n,
		"tris": [i for a, b, c in cm["f"] for i in (a, c, b)],
		"custom0": [x for i in range(n) for x in (round(cm["uv"][i].x, 5), round(1.0 - cm["uv"][i].y, 5), cm["xf"][i] if "xf" in cm else 0.0, cm["vc"][i])]}
	with open(path, "w") as fh:
		json.dump(data, fh)


# Each corpse lies in the last pose of its own death cycle ("death": tank_v2_anim CYCLES; the game plays
# that death into it: Swarm._corpse, swarm.gdshader TANK_DEATH_CYC), so it never snaps to another sprawl
# (the Developer 2026-10-17: "tank class still falls over to one side when dying"). dead5: the sword's
# (Swarm.CAUSE_SWORD): hacked almost in two across the middle, the halves gaping on the belly's hinge.
CORPSES = [
	{"name": "dead1", "seed": 1, "lose": ["la", "l0", "l1"], "death": "death"},
	{"name": "dead2", "seed": 2, "lose": ["rh", "l1"], "split": True, "death": "death_fwd"},
	{"name": "dead3", "seed": 3, "lose": ["r2"], "snap": True, "death": "death_back"},
	{"name": "dead4", "seed": 4, "lose": ["ra", "l2", "r2"], "split": True, "snap": True, "death": "death_crumple"},
	{"name": "dead5", "seed": 5, "lose": [], "chop": True, "death": "death_crumple"},
	# (2026-11-16: three more deaths, each its own corpse: BetaMeshes.TANK_DEAD_VARIANTS 8)
	{"name": "dead6", "seed": 6, "lose": ["l2"], "death": "death_spin"},
	{"name": "dead7", "seed": 7, "lose": ["r0"], "snap": True, "death": "death_sit"},
	{"name": "dead8", "seed": 8, "lose": ["la", "l1"], "death": "death_reach"},
]
MAX_H = 1.9  # (m: a corpse no taller: the death's own last pose kept, not flattened onto another)


# --- the reaching hand (HatchCam: the arm that comes in through the breached hatch) ------------------------
def _write_part(path, pts, cols, uvs, tris, meta):
	import json
	key = lambda q: (round(q.x * 1000), round(q.y * 1000), round(q.z * 1000))
	acc = {}
	for a, b, c in tris:
		nn = (pts[b] - pts[a]).cross(pts[c] - pts[a])
		for i in (a, b, c):
			acc[key(pts[i])] = acc.get(key(pts[i]), Vector((0, 0, 0))) + nn
	nrm = [acc[key(q)].normalized() if acc[key(q)].length > 1e-12 else Vector((0, 1, 0)) for q in pts]
	n = len(pts)
	data = {"vertex_count": n, "static": True, "meta": meta,
		"verts": [round(c, 5) for q in pts for c in (q.x, q.y, q.z)],
		"normals": [round(c, 4) for q in nrm for c in (q.x, q.y, q.z)],
		"colors": [round(x, 4) for c in cols for x in (c[0], c[1], c[2], 1.0)],
		"uv": [x for u in uvs for x in (round(u.x, 5), round(1.0 - u.y, 5))],
		"groups": [0] * n,
		"tris": [i for a, b, c in tris for i in (a, c, b)]}
	with open(path, "w") as fh:
		json.dump(data, fh)


def export_hand(m, out_dir, side="R"):
	"""HatchCam's reaching arm: tools/blender/tank_hand.py builds it (closed, welded parts for the close-up,
	from the same joints and palette; its own albedo). The old cut-out of this mesh's right arm by each
	vertex's strongest bone dropped every triangle across two parts: an open forearm, a gap at the wrist,
	3-sided fingers opening at the knuckles (the Developer 2026-10-26: "big gaps and seams")."""
	import tank_hand
	tank_hand.export(out_dir)


# --- the LOD chain: per part, so what reads at a distance survives (the red mass, the white grin,
# the pod, the arms raised, the legs' ring) -------------------------------------------------------------
# (part group -> triangles) for the mid LOD (~350) and the low LOD (~100); "grin" rows are bands of
# quads across the teeth (on their own vertices); every other group decimated onto its own vertices.
LOD_MID = {"body": 150, "lips": 16, "sensor": 40, "pits": 12, "armL": 34, "armR": 34, "legs": 48, "grin": 4}
LOD_LOW = {"body": 40, "lips": 0, "sensor": 10, "pits": 0, "armL": 8, "armR": 8, "legs": 14, "grin": 2}


def _group_of(m, i):
	k = m.att["kind"][i]
	if k == 0.0:
		return "body"
	if k == 1.0:
		return "teeth" if m.att["surf"][i] == T.SURF_TOOTH else "cavity"
	if k == 2.0:
		return "lips"
	if k == 3.0:
		return "sensor"
	if k == 4.0:
		return "pits"
	if k in (5.0, 6.0, 7.0):
		return "armL" if m.p[i].x > 0 else "armR"
	if k == 8.0:
		return "legs"
	return "other"


def _grin_band(m, segs):
	"""Each row of teeth as `segs` quads across its fronts (roots to biting edges): CW (Godot) indices."""
	out = []
	for row_part in (0.0, 2.0):
		vs = [i for i in range(len(m.p)) if m.att["surf"][i] == T.SURF_TOOTH and m.att["part"][i] == row_part]
		if not vs:
			continue
		far = lambda i: abs(m.p[i].y - (T.MOUTH.y + T.MOUTH_SMILE * min((m.p[i].x / T.MOUTH_W) ** 2, 1.0)))
		mid_d = sorted(far(i) for i in vs)[len(vs) // 2]
		roots = [i for i in vs if far(i) >= mid_d]
		tips = [i for i in vs if far(i) < mid_d]
		xs = [m.p[i].x for i in vs]
		x0, x1 = min(xs), max(xs)
		cols = []
		for s in range(segs + 1):
			x = x0 + (x1 - x0) * s / segs
			r = min(roots, key=lambda i: abs(m.p[i].x - x))
			t = min(tips, key=lambda i: abs(m.p[i].x - x))
			cols.append((r, t))
		for s in range(segs):
			(r0, t0), (r1, t1) = cols[s], cols[s + 1]
			for a, b, c in ((r0, r1, t1), (r0, t1, t0)):
				n = (m.p[b] - m.p[a]).cross(m.p[c] - m.p[a])
				if n.z < 0:  # (CCW facing -z, out of the face)
					out += [a, c, b]
				else:
					out += [a, b, c]
	return out


def _components(m, tris):
	"""The triangles split into connected pieces (welded by position): an arm, a leg, the pod..."""
	key = lambda q: (round(q.x * 2000), round(q.y * 2000), round(q.z * 2000))
	wid = {}
	for t in tris:
		for i in t:
			wid.setdefault(key(m.p[i]), len(wid))
	par = list(range(len(wid)))

	def root(x):
		while par[x] != x:
			par[x] = par[par[x]]
			x = par[x]
		return x
	for t in tris:
		a = root(wid[key(m.p[t[0]])])
		for j in (1, 2):
			b = root(wid[key(m.p[t[j]])])
			if a != b:
				par[b] = a
	comp = {}
	for t in tris:
		comp.setdefault(root(wid[key(m.p[t[0]])]), []).append(t)
	return list(comp.values())


def ribbon(m, tris, segs, cross=True):
	"""A limb piece's stand-in on its own vertices: slices along its length, in each the vertices
	furthest out to either side (and, crossed, up and down), joined slice to slice into a flat
	ribbon (two, crossed): its silhouette from any side, 2 (4) triangles a slice. CCW (Godot)."""
	vs = sorted({i for t in tris for i in t})
	pts = [m.p[i] for i in vs]
	# the main axis: the two vertices furthest apart
	a0 = max(vs, key=lambda i: (m.p[i] - pts[0]).length)
	a1 = max(vs, key=lambda i: (m.p[i] - m.p[a0]).length)
	ax = (m.p[a1] - m.p[a0])
	L = ax.length
	if L < 1e-4:
		return []
	ax = ax / L
	side = ax.cross(Vector((0, 1, 0)))
	if side.length < 0.2:
		side = ax.cross(Vector((1, 0, 0)))
	side.normalize()
	up = side.cross(ax).normalized()
	bins = [[] for _ in range(segs + 1)]
	for i in vs:
		t = (m.p[i] - m.p[a0]).dot(ax) / L
		bins[min(segs, max(0, int(round(t * segs))))].append(i)
	rows = []
	for b in bins:
		if not b:
			continue
		c = sum((m.p[i] for i in b), Vector((0, 0, 0))) / len(b)
		rows.append((max(b, key=lambda i: (m.p[i] - c).dot(side)), min(b, key=lambda i: (m.p[i] - c).dot(side)),
			max(b, key=lambda i: (m.p[i] - c).dot(up)), min(b, key=lambda i: (m.p[i] - c).dot(up))))
	out = []
	for r0, r1 in zip(rows, rows[1:]):
		for (p0, q0), (p1, q1) in ([(r0[0], r0[1]), (r1[0], r1[1])], [(r0[2], r0[3]), (r1[2], r1[3])])[:2 if cross else 1]:
			for t in ((p0, q0, q1), (p0, q1, p1)):
				if len(set(t)) == 3:
					out.append(t)
	return out


def lod_chain(m):
	"""-> (mid indices, low indices), each over the live mesh's own vertices (Godot's clockwise).
	The body and the pod decimated onto their own vertices (each piece's share of its group's budget,
	never below a few triangles); the limbs (arms, fingers, legs) as crossed ribbons of their own
	vertices (the low LOD: flat ones, the fingers dropped); the grin as bands of quads."""
	groups = {}
	for f in m.f:
		g = _group_of(m, f[0])
		groups.setdefault(g, []).append(f)
	res = []
	for budget, floor_n, low in ((LOD_MID, 6, False), (LOD_LOW, 3, True)):
		idx = []
		for g, tris in groups.items():
			if g in ("teeth", "cavity", "other"):
				continue
			want = budget.get(g, 0)
			if want <= 0:
				continue
			keep = []
			if g == "pits":
				keep = tris[::max(1, len(tris) // want)][:want]
			elif g in ("armL", "armR", "legs"):
				for c in _components(m, tris):
					n = len(c)
					vs = [m.p[i] for t in c for i in t]
					span = max((q - vs[0]).length for q in vs)
					if span < 0.75:  # (a finger, the palm, a claw: the mid LOD a flat ribbon, the low none)
						if not low and n >= 12:
							keep += ribbon(m, c, 2, cross=False)
						continue
					keep += ribbon(m, c, 2 if low else 4, cross=not low)
			else:
				comps = _components(m, tris)
				tot = sum(len(c) for c in comps)
				for c in comps:
					n = max(floor_n, int(round(want * len(c) / tot)))
					keep += decimate_onto(m.p, c, m.vuv, n) if n < len(c) else c
			for a, b, c in keep:
				idx += [a, c, b]
		idx += _grin_band(m, budget["grin"])
		res.append(idx)
		print("TANK v2 LOD %d tris" % (len(idx) // 3))
	return res
