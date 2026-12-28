"""The Laser-class BETA, v2 (2026-10-12): modelled from scratch after the Developer's chosen reference
(docs/art/beta/refs/laser_ref_dev.png), on the Tank-class v2's pipeline (tank_v2.py's pieces and
tubes, tank_v2_tex.py's join / unwrap / split / computed texture, vatlib; docs/art/beta/vat_pipeline.md).

  blender -b --factory-startup --python tools/blender/laser_v2_anim.py -- ...   (this module builds the model)

What it is: two HUGE bulging eyes on top (wet, lidded, hazel-red irises with a teal core and a slit
pupil, veined whites), each in a fleshy pod, joined to a wrinkled, ridged, two-lobed trunk hanging down
between them; massed clusters of glossy pale-green bubble sacs on both flanks; thin curling tendrils
radiating out all round, tipped with little bulbs; a dark-red ribbed cavity for an underbelly; two long,
thin, human legs (knees, shins) on clawed three-toed feet with red-tipped toes. Pale sickly mint skin,
red veins, wet. Tank-class size: ~3.55 m tall to the top of the eye pods (Swarm KINDS "laser" h).

Godot's frame (x right, +y up, -z its front; metres, full size), converted with vatlib (x, z, y). Each
vertex carries for the game (tank_v2_tex's Model attributes): Col (sRGB), part (UV.x: 0 body, 1 eye
pods / eyes / lids, 3 tendrils, 10 / 11 the legs), surf (UV.y: 1 skin, 4 the eyes: plain, glassy),
kind (tank_v2_tex numbering, for its custom0 / unwrap: 0 body + lids, 2 the bubble sacs, 3 eyes,
5 tendrils, 6 the underbelly, 8 legs), fib / ten / fs / wet (this model's texture inputs), and its
bone weights (bone groups) for laser_v2_anim's armature.
"""
import math
import os
import sys

import bmesh
import bpy
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import tank_v2 as T  # noqa: E402
import tank_v2_tex as TX  # noqa: E402
import vatlib  # noqa: E402

ROOT = T.ROOT
argv = T.argv
_arg = T._arg
V = T.V
BL = T.BL
smooth = T.smooth
hash1 = T.hash1
mixc = T.mixc
lerp = T.lerp

# --- Palette (sRGB; the reference's pale sickly mint, red veins, dark red underbelly) ----------------
SKIN = (0.6, 0.72, 0.6)
SKIN_HI = (0.8, 0.88, 0.79)
SKIN_SH = (0.4, 0.52, 0.43)
CREASE = (0.26, 0.34, 0.28)
VEIN = (0.62, 0.13, 0.13)
VEIN_DK = (0.36, 0.06, 0.07)
NOD_HI = (0.82, 0.92, 0.85)
NOD = (0.66, 0.8, 0.7)
NOD_SH = (0.36, 0.5, 0.42)
BELLY_DK = (0.22, 0.03, 0.04)
BELLY = (0.42, 0.07, 0.08)
BELLY_HI = (0.66, 0.17, 0.16)
SCLERA = (0.88, 0.88, 0.83)
IRIS_OUT = (0.42, 0.27, 0.22)
IRIS_IN = (0.3, 0.46, 0.46)
LIMBAL = (0.16, 0.1, 0.09)
PUPIL = (0.025, 0.025, 0.035)
LID_RIM = (0.72, 0.56, 0.5)
CLAW = (0.66, 0.09, 0.09)
TIP = (0.74, 0.84, 0.74)

SURF_SKIN, SURF_PLAIN = 1.0, 4.0
K_BODY, K_NOD, K_EYE, K_TEN, K_BELLY, K_LEG = 0.0, 2.0, 3.0, 5.0, 6.0, 8.0

# --- Anatomy (Godot frame, metres) --------------------------------------------------------------------
POD_C = {s: V(s * 0.46, 3.14, 0.06) for s in (-1.0, 1.0)}
POD_R = (0.47, 0.48, 0.45)
EYE_C = {s: V(s * 0.47, 3.14, -0.19) for s in (-1.0, 1.0)}
EYE_R = 0.385
LID_R = EYE_R + 0.03
EYE_FWD = {s: V(s * 0.14, 0.04, -1.0).normalized() for s in (-1.0, 1.0)}
LID_UP_EDGE = math.radians(50.0)    # the upper lid's edge (elevation off the eye's axis), open
LID_LO_EDGE = math.radians(-50.0)
IRIS_A = 0.55                        # the iris's angular radius (rad)
CLUS_C = {s: V(s * 0.64, 2.0, -0.1) for s in (-1.0, 1.0)}
CLUS_R = (0.36, 0.64, 0.42)
TRUNK_TOP = V(0, 2.66, -0.26)
TRUNK_MID = V(0, 2.04, -0.32)
TRUNK_END = V(0, 1.5, -0.32)
BODY_PIVOT = V(0, 1.62, 0.08)
HIP = {s: V(s * 0.27, 1.5, -0.16) for s in (-1.0, 1.0)}
KNEE = {s: V(s * 0.33, 0.84, -0.33) for s in (-1.0, 1.0)}
ANKLE = {s: V(s * 0.31, 0.17, -0.13) for s in (-1.0, 1.0)}
TOE_TIP = V(0.0, 0.0, -0.33)        # (relative to the ankle, the middle toe; the others splay)

JOINTS = {}


def joint(name, h, t, hint, parent):
	JOINTS[name] = (Vector(h), Vector(t), Vector(hint), parent)


def eye_frame(s):
	f = EYE_FWD[s]
	u = V(0, 1, 0) - f * f.y
	u.normalize()
	lat = u.cross(f).normalized()
	return f, u, lat


def piece(name, kind, part=0.0, surf=SURF_SKIN):
	pc = T.Piece(name, part, surf)
	pc.kind = kind
	return pc


# --- bubbles (the sacs on the flanks): the metaball's elements, the bones' centres, the texture's field --
N_BUB = 30


def bubbles(s):
	"""Distinct glossy sacs over the flank's front and outer side, big and small, packed but apart:
	(centre, radius, outward direction)."""
	out = []
	cc = CLUS_C[s]
	n_try = 400
	for ii in range(n_try):
		i = (ii * 137) % n_try  # (all over the flank, not top first)
		y = 1.0 - 2.0 * (i + 0.5) / n_try
		r = math.sqrt(max(0.0, 1.0 - y * y))
		th = i * 2.39996 + (0.9 if s > 0 else 0.25)
		d = V(r * math.cos(th), y, r * math.sin(th))
		if d.x * s < -0.5 or d.z > 0.3 or abs(d.y) > 0.93 or (d.x * s < 0.0 and d.z > -0.3):
			continue
		h = hash1(i * 5.31 + s * 17.0)
		rad = (0.075 + 0.11 * h * h) * (1.0 + 0.4 * smooth(0.1, -0.7, d.y))
		q = V(d.x * CLUS_R[0], d.y * CLUS_R[1], d.z * CLUS_R[2])
		n = V(d.x / CLUS_R[0], d.y / CLUS_R[1], d.z / CLUS_R[2]).normalized()
		c = cc + q + n * rad * 0.25
		if any((c - c2).length < 0.8 * (rad + r2) for c2, r2, _n in out):
			continue
		out.append((c, rad, n))
		if len(out) >= N_BUB:
			break
	return out


BUB = {s: bubbles(s) for s in (-1.0, 1.0)}


# --- tendrils: (root, points, radii), 5 a side radiating out from behind the sacs and the pods --------
N_TEN = 8
TEN_EL = [84.0, 62.0, 40.0, 18.0, -4.0, -26.0, -48.0, -70.0]


def tendril_pts(s, j):
	"""A tendril radiating out from behind the sacs (the top one from behind the pod): a wavy S, its
	tip curling over. 5 points."""
	el = math.radians(TEN_EL[j] + 8.0 * (hash1(j * 2.7 + s) - 0.5))
	cc = CLUS_C[s]
	root = cc + V(s * math.cos(el) * 0.22, math.sin(el) * 0.55, 0.14)
	if j == 0:
		root = V(s * 0.7, 2.92, 0.16)  # (up behind the pod)
	d = V(s * math.cos(el), math.sin(el), 0.12 - 0.05 * j).normalized()
	L = 0.85 + 0.35 * hash1(j * 3.1 + s)
	n = V(0, 0, 1) - d * d.z
	n.normalize()
	side = d.cross(n).normalized()
	sg = 1 if (j + (s > 0)) % 2 else -1
	amp = (0.45 + 0.25 * hash1(j * 7.7 + s * 3.0)) * sg
	ph0 = hash1(j * 1.3 + s * 5.0) * 1.2
	curl = -1.5 * sg * (0.8 + 0.4 * hash1(j * 4.1 + s))
	pts = [root]
	p = root.copy()
	for k in range(1, 6):
		t = k / 5.0
		a = amp * math.sin(math.pi * 1.6 * t + ph0) - amp * math.sin(ph0) + curl * t ** 3  # (a wave, the tip curling over)
		dirk = d * math.cos(a) + side * math.sin(a)
		p = p + dirk * (L / 5.0)
		p = p + V(0, -0.04 * t * t, 0)  # (a little droop)
		pts.append(p.copy())
	return pts, [0.07, 0.052, 0.039, 0.028, 0.019, 0.012]


TEN_MID = 3  # (the tendril's second bone starts at this point)


# --- metaball forms -----------------------------------------------------------------------------------
def meta_mesh(name, elems, res=0.028, thr=0.6):
	"""elems: (centre, (rx, ry, rz) Godot axes, negative, stiffness) -> a welded mesh (Blender frame)."""
	mb = bpy.data.metaballs.new(name)
	mb.resolution = res
	mb.render_resolution = res
	mb.threshold = thr
	ob = bpy.data.objects.new(name, mb)
	bpy.context.scene.collection.objects.link(ob)
	for c, r, neg, stiff in elems:
		e = mb.elements.new(type='ELLIPSOID')
		e.co = BL(c)
		e.radius = 1.0
		e.size_x, e.size_y, e.size_z = r[0] / T.MB_K, r[2] / T.MB_K, r[1] / T.MB_K
		e.stiffness = stiff
		e.use_negative = neg
	dg = bpy.context.evaluated_depsgraph_get()
	me = bpy.data.meshes.new_from_object(ob.evaluated_get(dg))
	bpy.data.objects.remove(ob)
	bm = bmesh.new()
	bm.from_mesh(me)
	bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=0.0008)
	bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
	bm.to_mesh(me)
	bm.free()
	me.update()
	return me


def reduce_to_piece(me, target, pc, vfn, sym=True, voxel=0.024):
	"""Voxel remesh (an even skin), collapse-decimate to `target` triangles, then each vertex into the
	piece through vfn(p) -> (colour, bone weights, extras dict)."""
	ob = bpy.data.objects.new("tmp_" + pc.name, me)
	bpy.context.scene.collection.objects.link(ob)
	vm = ob.modifiers.new("vox", 'REMESH')
	vm.mode = 'VOXEL'
	vm.voxel_size = voxel
	dg = bpy.context.evaluated_depsgraph_get()
	vme = bpy.data.meshes.new_from_object(ob.evaluated_get(dg))
	ob.modifiers.remove(vm)
	ob.data = vme
	nt = sum(len(pl.vertices) - 2 for pl in vme.polygons)
	md = ob.modifiers.new("dec", 'DECIMATE')
	md.ratio = min(1.0, target / max(nt, 1))
	md.use_symmetry = sym
	md.symmetry_axis = 'X'
	md.use_collapse_triangulate = True
	bpy.context.view_layer.update()
	dg = bpy.context.evaluated_depsgraph_get()
	lo = bpy.data.meshes.new_from_object(ob.evaluated_get(dg))
	bm = bmesh.new()
	bm.from_mesh(lo)
	bmesh.ops.triangulate(bm, faces=bm.faces[:])
	bm.verts.ensure_lookup_table()
	for bv in bm.verts:
		p = Vector((bv.co.x, bv.co.z, bv.co.y))
		col, bw, ex = vfn(p)
		pc.v(p, col, 0.0, ex.get("fib", 0.0), ex.get("ten", 0.0), ex.get("fs", 1.0), 0.0, ex.get("wet", 0.4), bw, part=ex.get("part"), surf=ex.get("surf"))
	for f in bm.faces:
		pc.face(*[v.index for v in f.verts])
	bm.free()
	bpy.data.objects.remove(ob)
	for m_ in (me, vme, lo):
		if m_.users == 0:
			bpy.data.meshes.remove(m_)
	return pc


BODY_FORM = [
	(V(0, 2.24, 0.18), (0.36, 0.52, 0.4), False, 2.0),        # the torso behind the trunk (narrow: the sacs hang off its sides)
	(V(0, 2.8, 0.1), (0.3, 0.26, 0.32), False, 2.0),          # between the pods
	(V(0, 2.6, -0.22), (0.22, 0.2, 0.2), False, 2.0),         # the trunk's root, narrow under the eyes
	(V(0, 1.78, 0.22), (0.3, 0.2, 0.26), False, 2.0),         # the pelvis
	(V(0.42, 2.24, 0.1), (0.22, 0.4, 0.26), False, 2.0),      # the flanks under the sacs
	(V(-0.42, 2.24, 0.1), (0.22, 0.4, 0.26), False, 2.0),
	(V(0.27, 1.52, -0.14), (0.17, 0.17, 0.17), False, 2.0),   # the hips
	(V(-0.27, 1.52, -0.14), (0.17, 0.17, 0.17), False, 2.0),
	(V(0.12, 2.4, -0.28), (0.15, 0.32, 0.2), False, 2.2),     # the trunk: two lobes, narrow at the top,
	(V(-0.12, 2.4, -0.28), (0.15, 0.32, 0.2), False, 2.2),
	(V(0.21, 1.98, -0.36), (0.25, 0.38, 0.27), False, 2.2),   # swelling down
	(V(-0.21, 1.98, -0.36), (0.25, 0.38, 0.27), False, 2.2),
	(V(0.21, 1.7, -0.38), (0.26, 0.24, 0.26), False, 2.2),    # to bulbous ends
	(V(-0.21, 1.7, -0.38), (0.26, 0.24, 0.26), False, 2.2),
	(V(0, 1.98, -0.66), (0.07, 0.62, 0.22), True, 3.0),       # (the cleft between the lobes)
]
for _s in (-1.0, 1.0):
	BODY_FORM.append((POD_C[_s], POD_R, False, 2.0))
	BODY_FORM.append((POD_C[_s] + V(_s * -0.16, -0.34, -0.06), (0.24, 0.24, 0.26), False, 2.0))  # the pod's root into the trunk
	BODY_FORM.append((EYE_C[_s] + EYE_FWD[_s] * 0.1, (0.26, 0.26, 0.2), True, 3.0))  # (the socket: the eye sits in it)


def trunk_w(p):
	"""The trunk's share of a body vertex (hanging down in front, between the pods) and its lower part's."""
	w = smooth(2.74, 2.42, p.y) * smooth(-0.06, -0.2, p.z) * (1.0 - smooth(0.32, 0.44, abs(p.x)))
	return w, smooth(2.2, 1.86, p.y)


def pod_w(p, s):
	return smooth(2.72, 2.9, p.y) * smooth(0.08, 0.2, p.x * s)


def body_vertex(p):
	col = SKIN
	col = mixc(col, SKIN_HI, 0.35 * smooth(-0.1, -0.35, p.z) * smooth(1.8, 2.6, p.y))  # (the trunk's front: paler)
	col = mixc(col, SKIN_SH, smooth(1.9, 1.45, p.y) * 0.7 + smooth(0.2, 0.5, p.z) * 0.4)
	col = mixc(col, CREASE, (1.0 - smooth(0.0, 0.07, abs(p.x))) * smooth(-0.2, -0.3, p.z) * smooth(2.6, 2.3, p.y) * 0.7)
	tw, low = trunk_w(p)
	bw = {"body": 1.0 - tw}
	if tw > 0.001:
		bw["trunk1"] = tw * (1.0 - low)
		bw["trunk2"] = tw * low
	part = 0.0
	for s in (-1.0, 1.0):
		pw = pod_w(p, s)
		if pw > 0.001:
			col = mixc(col, SKIN_HI, 0.3 * pw)
			bw = {k: v * (1.0 - pw) for k, v in bw.items()}
			bw["pod." + sx(s)] = pw
			part = 1.0 if pw > 0.5 else part
	return col, {k: v for k, v in bw.items() if v > 0.001}, {"wet": 0.45, "part": part}


def sx(s):
	return "L" if s > 0 else "R"


def body_piece(target=340):
	me = meta_mesh("laser_form", BODY_FORM)
	pc = piece("body", K_BODY)
	return reduce_to_piece(me, target, pc, body_vertex, sym=True)


def cluster_piece(s, target=56):
	"""The flank's mass under the sacs (dark: what shows between them), then each sac a dome of its own."""
	cc = CLUS_C[s]
	els = [(cc + V(s * -0.04, 0.0, 0.04), (CLUS_R[0] * 0.92, CLUS_R[1] * 0.95, CLUS_R[2] * 0.9), False, 2.0),
		(cc + V(s * 0.04, -0.3, 0.0), (0.26, 0.3, 0.3), False, 2.0)]
	me = meta_mesh("laser_sacs" + sx(s), els, res=0.04)
	pc = piece("sacs" + sx(s), K_NOD)
	reduce_to_piece(me, target, pc, lambda p: (NOD, {"body": 1.0}, {"wet": 0.7, "fib": 1.0}), sym=False, voxel=0.04)
	pc.recalc = False  # (open domes: oriented here, each face out from its own centre)
	core = []
	for f in pc.f:
		a, b, c_ = (pc.p[i] for i in f[:3])
		nrm = (b - a).cross(c_ - a)
		core.append(f if nrm.dot((a + b + c_) / 3.0 - cc) >= 0 else tuple(reversed(f)))
	pc.f = core
	for k, (c, r, n) in enumerate(BUB[s]):
		bn = "bub.%s.%d" % (sx(s), k)
		u, vv = T.ring_frame(n, None, V(0, 1, 0) if abs(n.y) < 0.9 else V(1, 0, 0))
		seg = 5
		top = pc.v(c + n * r, NOD_HI, 0, 0.0, 1.0, 1.0, 0, 0.95, {bn: 1.0})
		rings = []
		for j, (pa, cl) in enumerate(((1.0, NOD), (1.95, NOD_SH))):
			ring = []
			for q in range(seg):
				th = math.tau * (q + 0.5 * j + hash1(k * 1.7)) / seg
				d = n * math.cos(pa) + (u * math.cos(th) + vv * math.sin(th)) * math.sin(pa)
				ring.append(pc.v(c + d * r, cl, 0, pa / 1.95, 1.0 - pa / 1.95, 1.0, 0, 0.9, {bn: 1.0}))
			rings.append(ring)
		for q in range(seg):
			a0, a1 = rings[0][q], rings[0][(q + 1) % seg]
			b0, b1 = rings[1][q], rings[1][(q + 1) % seg]
			for tri in ((top, a0, a1), (a0, b0, a1), (a1, b0, b1)):
				pc.face(*tri, out=(pc.p[tri[0]] + pc.p[tri[1]] + pc.p[tri[2]]) / 3.0 - c)
	return pc


# --- the eyes --------------------------------------------------------------------------------------------
def eye_piece(s):
	"""The eyeball: a cap round its axis to 100 degrees off it (the rest is in the pod), 9 round."""
	pc = piece("eye" + sx(s), K_EYE, 1.0, SURF_PLAIN)
	f, u, lat = eye_frame(s)
	c = EYE_C[s]
	bn = "eye." + sx(s)
	joint(bn, c, c + f * EYE_R, u, "pod." + sx(s))
	seg = 9
	angs = [0.0, 0.28, 0.55, 0.85, 1.2, 1.75]
	cols = [mixc(IRIS_IN, PUPIL, 0.55), IRIS_IN, IRIS_OUT, SCLERA, SCLERA, mixc(SCLERA, LID_RIM, 0.5)]
	pole = pc.v(c + f * EYE_R, cols[0], 0, 0, 0, 0, 0, 1.0, {bn: 1.0})
	rings = []
	for j in range(1, len(angs)):
		a = angs[j]
		ring = []
		for k in range(seg):
			th = math.tau * (k + 0.5 * (j % 2)) / seg
			d = f * math.cos(a) + (u * math.cos(th) + lat * math.sin(th)) * math.sin(a)
			ring.append(pc.v(c + d * EYE_R, cols[j], 0, 0, 0, 0, 0, 1.0, {bn: 1.0}))
		rings.append(ring)
	out = f
	for k in range(seg):
		pc.face(pole, rings[0][k], rings[0][(k + 1) % seg], out=out)
	for j in range(len(rings) - 1):
		A, B = rings[j], rings[j + 1]
		for k in range(seg):
			k1 = (k + 1) % seg
			if j % 2 == 0:
				pc.face(A[k], A[k1], B[k], out=(pc.p[A[k]] - c))
				pc.face(B[k], A[k1], B[k1], out=(pc.p[B[k]] - c))
			else:
				pc.face(B[k], B[k1], A[k], out=(pc.p[B[k]] - c))
				pc.face(A[k], B[k1], A[k1], out=(pc.p[A[k]] - c))
	pc.recalc = False
	return pc


def lid_piece(s, upper):
	"""A lid: a fleshy shell over the eyeball, from its rim (folded under: some thickness) back into the
	pod; blinking it rotates about the eye's centre (laser_v2_anim)."""
	f, u, lat = eye_frame(s)
	c = EYE_C[s]
	bn = ("lidU." if upper else "lidD.") + sx(s)
	joint(bn, c, c + (u if upper else -u) * LID_R, f, "pod." + sx(s))
	pc = piece(("lidU" if upper else "lidD") + sx(s), K_BODY, 1.0)
	sg = 1.0 if upper else -1.0
	edge = LID_UP_EDGE if upper else LID_LO_EDGE
	rows = [(edge + sg * -0.07, LID_R - 0.035, 1.0), (edge, LID_R + 0.012, 1.0)]
	rows += [(math.radians(100.0), LID_R + 0.01, 0.2), (math.radians(140.0), LID_R - 0.03, 0.0)] if upper else [(math.radians(-105.0), LID_R - 0.01, 0.0)]
	azs = [math.radians(a) for a in (-112, -72, -34, 0, 34, 72, 112)]
	grid = []
	for e, rr, rim in rows:
		row = []
		for a in azs:
			ce = math.cos(e)
			d = (f * math.cos(a) + lat * math.sin(a)) * ce + u * math.sin(e)
			col = mixc(SKIN_HI, LID_RIM, rim * 0.4)
			if abs(a) > 1.5:
				col = mixc(col, SKIN, 0.5)
			row.append(pc.v(c + d * rr, col, 0, 0, rim, 0.6, 0, 0.5 + 0.4 * rim, {bn: 1.0}))
		grid.append(row)
	for j in range(len(grid) - 1):
		for k in range(len(azs) - 1):
			a, b, cc, d = grid[j][k], grid[j][k + 1], grid[j + 1][k + 1], grid[j + 1][k]
			mid = (pc.p[a] + pc.p[cc]) * 0.5
			o = (mid - c) if j > 0 else -(mid - c)  # (the folded-under rim faces in)
			pc.face(a, b, cc, d, out=o)
	pc.recalc = False
	return pc


# --- tendrils, legs, the underbelly ----------------------------------------------------------------------
def tendril_piece(s, j):
	pts, radii = tendril_pts(s, j)
	b1, b2 = "ten.%s.%d.1" % (sx(s), j), "ten.%s.%d.2" % (sx(s), j)
	joint(b1, pts[0], pts[TEN_MID], V(0, 0, 1), "body")
	joint(b2, pts[TEN_MID], pts[-1], V(0, 0, 1), b1)
	pc = piece("ten%s%d" % (sx(s), j), K_TEN, 3.0)
	bws = [{"body": 0.6, b1: 0.4}, {b1: 1.0}, {b1: 0.8, b2: 0.2}, {b1: 0.3, b2: 0.7}, {b2: 1.0}, {b2: 1.0}]
	cols = [SKIN_SH, SKIN, SKIN, SKIN, mixc(SKIN, SKIN_HI, 0.4), SKIN_HI]
	T.tube(pc, pts, radii, 3, cols, bws, [0, 0.2, 0.4, 0.6, 0.8, 1.0], wet=[0.5, 0.6, 0.6, 0.65, 0.7, 0.7], phase=0.25 * j)
	# the bulb on the tip: a little octahedron
	d = (pts[-1] - pts[-2]).normalized()
	cb = pts[-1] + d * 0.025
	u, vv = T.ring_frame(d, None, V(0, 1, 0) if abs(d.y) < 0.9 else V(1, 0, 0))
	r = 0.034
	ids = [pc.v(cb + q * r, TIP, 1, 0, 1.0, 0, 0, 0.9, {b2: 1.0}) for q in (u, vv, -u, -vv)]
	top = pc.v(cb + d * r * 1.2, TIP, 1, 0, 1.0, 0, 0, 0.9, {b2: 1.0})
	bot = pc.v(cb - d * r * 0.8, TIP, 1, 0, 1.0, 0, 0, 0.9, {b2: 1.0})
	for k in range(4):
		pc.face(ids[k], ids[(k + 1) % 4], top)
		pc.face(ids[(k + 1) % 4], ids[k], bot)
	return pc


def leg_piece(s):
	h, k, a = HIP[s], KNEE[s], ANKLE[s]
	th, sh, ft = "thigh." + sx(s), "shin." + sx(s), "foot." + sx(s)
	joint(th, h, k, V(1, 0, 0), "body")
	joint(sh, k, a, V(1, 0, 0), th)
	joint(ft, a, a + TOE_TIP * 0.7, V(1, 0, 0), sh)
	pc = piece("leg" + sx(s), K_LEG, 10.0 if s < 0 else 11.0)
	fwd = V(0, 0, -1)
	pts = [h, h.lerp(k, 0.25), h.lerp(k, 0.58), h.lerp(k, 0.88) + V(0, 0, -0.02), k + V(0, -0.04, -0.02), k.lerp(a, 0.3), k.lerp(a, 0.68), a + V(0, 0.03, 0)]
	radii = [0.22, 0.21, 0.17, 0.125, 0.11, 0.125, 0.085, 0.066]
	bulge = [None, (V(s, 0, 0), 0.2), (fwd, 0.18), (fwd, 0.25), (fwd, 0.35), (-fwd, 0.4), (-fwd, 0.15), None]
	Lt = (k - h).length
	Ls = (a - k).length
	ts = [0.0, Lt / (Lt + Ls), 1.0]
	acc = [0.0]
	for i in range(1, len(pts)):
		acc.append(acc[-1] + (pts[i] - pts[i - 1]).length)
	rw = [x / acc[-1] for x in acc]
	bws = [T._chain_w([th, sh], ts, r) for r in rw]
	bws[0] = {"body": 0.5, th: 0.5}
	bws[-1] = {sh: 0.5, ft: 0.5}
	cols = [SKIN_SH, SKIN, [SKIN_HI, SKIN, SKIN_SH, SKIN, SKIN_HI], SKIN, SKIN_HI, [SKIN, SKIN_SH, SKIN_SH, SKIN, SKIN_HI], SKIN, SKIN_SH]
	T.tube(pc, pts, radii, 5, cols, bws, rw, wet=[0.4] * 8, bulge=bulge, phase=0.5)
	# the foot: three long clawed toes splayed forward, a spur behind
	for i, spread in enumerate((-0.11, 0.0, 0.11)):
		tip = a + V(s * spread * (1.0 + 0.3 * i), -0.17, TOE_TIP.z + abs(spread) * 0.5)
		kn = a.lerp(tip, 0.5) + V(0, 0.05, 0)
		root = a + V(s * spread * 0.3, -0.05, -0.03)
		T.tube(pc, [root, kn, tip], [0.045, 0.036, 0.024], 3, [SKIN_SH, SKIN, mixc(SKIN, CLAW, 0.3)], [{ft: 1.0}] * 3, [1, 1, 1], phase=0.5)
		d = (tip - kn).normalized()
		T.cone(pc, tip - d * 0.005, tip + d * 0.075 + V(0, -0.02, 0), 0.022, 3, CLAW, {ft: 1.0}, 1.0, wet=0.8)
	T.cone(pc, a + V(0, -0.06, 0.02), a + V(0, -0.15, 0.16), 0.04, 3, SKIN_SH, {ft: 1.0}, 1.0)
	# (the claws: their vertices flagged (ten 1) so the texture keeps their red)
	for i, c in enumerate(pc.col):
		if c == CLAW:
			pc.ten[i] = 1.0
	return pc


def belly_piece():
	"""The exposed underbelly: a dark-red ribbed cavity hanging between the legs, under the trunk, its
	pleats running down; a few strings dripping off its lower edge."""
	pc = piece("belly", K_BELLY)
	cols = 9
	ys = [2.02, 1.72, 1.4, 1.04]
	grid = []
	for j, y in enumerate(ys):
		row = []
		for i in range(cols):
			u = -1.0 + 2.0 * i / (cols - 1)
			x = 0.82 * u * (1.0 - 0.06 * j)
			z = -0.34 + 0.26 * (1.0 - u * u) - 0.03 * j + (0.04 if i % 2 else 0.0)
			col = BELLY_HI if i % 2 == 0 else BELLY_DK
			col = mixc(col, BELLY, 0.3 * j / 3)
			row.append(pc.v(V(x, y, z), col, 0, u, 0, 1.0, 0, 0.85, {"body": 1.0}))
		grid.append(row)
	for j in range(len(ys) - 1):
		for i in range(cols - 1):
			pc.face(grid[j][i], grid[j][i + 1], grid[j + 1][i + 1], grid[j + 1][i], out=V(0, -0.3, -1))
	for i in (1, 3, 4, 6, 7):
		b = pc.p[grid[-1][i]]
		T.cone(pc, b + V(0, 0.02, 0), b + V(0.02 * (hash1(i) - 0.5), -0.12 - 0.12 * hash1(i * 3.3), -0.01), 0.022, 3, BELLY, {"body": 1.0}, 0.0, wet=0.95)
	return pc


# --- assembly --------------------------------------------------------------------------------------------
def live_pieces(body_tris=320, sac_tris=56):
	JOINTS.clear()
	joint("root", V(0, 0, 0), V(0, 0.6, 0), V(0, 0, -1), None)
	joint("body", BODY_PIVOT, BODY_PIVOT + V(0, 0.8, 0), V(0, 0, -1), "root")
	joint("trunk1", TRUNK_TOP, TRUNK_MID, V(1, 0, 0), "body")
	joint("trunk2", TRUNK_MID, TRUNK_END, V(1, 0, 0), "trunk1")
	for s in (-1.0, 1.0):
		joint("pod." + sx(s), POD_C[s] + V(s * -0.16, -0.36, 0.04), POD_C[s] + V(0, 0.4, 0), V(0, 0, -1), "body")
		for k, (c, r, n) in enumerate(BUB[s]):
			joint("bub.%s.%d" % (sx(s), k), c, c + n * r, V(0, 1, 0) if abs(n.y) < 0.9 else V(1, 0, 0), "body")
	ps = [body_piece(body_tris)]
	for s in (-1.0, 1.0):
		ps.append(cluster_piece(s, sac_tris))
		ps.append(eye_piece(s))
		ps.append(lid_piece(s, True))
		ps.append(lid_piece(s, False))
		for j in range(N_TEN):
			ps.append(tendril_piece(s, j))
		ps.append(leg_piece(s))
	ps.append(belly_piece())
	return ps


def tri_count(ps):
	return sum(p.tris() for p in ps)


# --- the texture: computed from each texel's 3D point -----------------------------------------------------
def _np():
	import numpy as np
	return np


def vnoise(P, f, seed=0.0):
	"""Smooth 3D value noise, 0..1 (P: (n, 3) metres, f per metre)."""
	np = _np()
	X = P * f + seed * 13.17
	i = np.floor(X)
	t = X - i
	t = t * t * (3.0 - 2.0 * t)

	def h(dx, dy, dz):
		v = np.sin((i[:, 0] + dx) * 127.1 + (i[:, 1] + dy) * 311.7 + (i[:, 2] + dz) * 74.7 + seed * 17.3) * 43758.5453
		return v - np.floor(v)
	x0 = h(0, 0, 0) * (1 - t[:, 0]) + h(1, 0, 0) * t[:, 0]
	x1 = h(0, 1, 0) * (1 - t[:, 0]) + h(1, 1, 0) * t[:, 0]
	x2 = h(0, 0, 1) * (1 - t[:, 0]) + h(1, 0, 1) * t[:, 0]
	x3 = h(0, 1, 1) * (1 - t[:, 0]) + h(1, 1, 1) * t[:, 0]
	y0 = x0 * (1 - t[:, 1]) + x1 * t[:, 1]
	y1 = x2 * (1 - t[:, 1]) + x3 * t[:, 1]
	return y0 * (1 - t[:, 2]) + y1 * t[:, 2]


def fbm(P, f, seed=0.0, octaves=3):
	tot = 0.0
	amp = 1.0
	acc = 0.0
	for o in range(octaves):
		acc = acc + vnoise(P, f * (2.0 ** o), seed + o * 3.1) * amp
		tot += amp
		amp *= 0.5
	return acc / tot


def veins(P, f, seed, w):
	"""Thin wandering lines (the noise's 0.5 isolines), 0..1."""
	np = _np()
	n = fbm(P, f, seed, 2)
	r = np.abs(n - 0.5) * 2.0
	return 1.0 - TX.sm(0.0, w, r)


def texels(Kd, P, N, C, att):
	np = _np()
	mix = TX.mix
	sm = TX.sm
	n = P.shape[0]
	rgb = np.array(C, dtype=float)
	wet = np.full(n, 0.45)
	mott = fbm(P, 3.5, 1.0)
	v_big = veins(P, 2.4, 5.0, 0.07)
	v_fine = veins(P, 7.5, 9.0, 0.09) * (fbm(P, 2.0, 21.0, 1) > 0.42)
	cr = 1.0 - np.abs(fbm(P, 5.5, 31.0, 2) - 0.5) * 2.0  # (folds: near 1 along them)

	# the skin (the body, the lids): mottled mint, folds, wrinkles round the trunk and the pods, veins
	m = (Kd == K_BODY)
	if m.any():
		p = P[m]
		c = rgb[m] * (0.84 + 0.32 * mott[m])[:, None]
		# the trunk's ridged, wrinkled folds: wavy horizontal ridges, each lit on top and dark under,
		# blood-dark in the deepest grooves (less round the back and sides)
		tm = sm(0.15, -0.2, p[:, 2]) * (1.0 - sm(0.42, 0.55, np.abs(p[:, 0]))) * sm(2.95, 2.62, p[:, 1]) * sm(1.35, 1.6, p[:, 1])
		# (knotted folds: the isolines of a noise squashed along y, so they wander, fork and pinch off)
		q = p * np.array([1.0, 3.2, 1.0])
		fn = fbm(q, 1.7, 3.0, 2)
		fd = np.abs(fn - 0.5)
		groove = (1.0 - sm(0.0, 0.06, fd)) * tm
		groove = np.maximum(groove, (1.0 - sm(0.0, 0.04, np.abs(fd - 0.2))) * tm * 0.85)
		lit = sm(0.05, 0.11, fd) * (1.0 - sm(0.11, 0.15, fd)) * tm * (fn > 0.5) + sm(0.2, 0.28, fd) * tm * 0.6
		c = c * (1.0 - 0.55 * groove)[:, None]
		c = mix(c, SKIN_HI, lit * 0.45)
		c = mix(c, VEIN_DK, sm(0.6, 1.0, groove) * 0.35)
		c = mix(c, CREASE, (1.0 - sm(0.0, 0.06, np.abs(p[:, 0]))) * sm(-0.2, -0.3, p[:, 2]) * sm(2.7, 2.4, p[:, 1]) * 0.8)
		for s in (-1.0, 1.0):
			d = p - np.array(list(EYE_C[s]))
			dl = np.linalg.norm(d, axis=1)
			f = np.array(list(EYE_FWD[s]))
			ca = (d @ f) / np.maximum(dl, 1e-6)
			ang = np.arccos(np.clip(ca, -1, 1))
			pm = (1.0 - sm(0.5, 0.62, np.linalg.norm(p - np.array(list(POD_C[s])), axis=1))) * (p[:, 0] * s > 0.0)
			ring = np.sin(ang * 26.0 + 5.0 * fbm(p, 3.0, 11.0 + s, 2))
			c = c * (1.0 - 0.34 * sm(0.5, 1.0, ring) * pm * sm(0.55, 0.8, ang))[:, None]
		c = c * (1.0 - 0.3 * sm(0.86, 0.98, cr[m]))[:, None]
		c = mix(c, VEIN, v_big[m] * (0.85 - 0.45 * tm))
		c = mix(c, mix(VEIN, VEIN_DK, 0.4), v_fine[m] * 0.45)
		rim = att["ten"][m]
		c = mix(c, LID_RIM, sm(0.5, 1.0, rim) * 0.35)
		rgb[m] = c
		wet[m] = np.clip(0.4 + 0.35 * groove + 0.3 * rim + 0.2 * v_big[m], 0, 1)

	# the sacs: glossy pale bubbles, dark creases between them, faint pink veins
	m = (Kd == K_NOD)
	if m.any():
		# (ten: 1 a sac's crown .. 0 round its base; fib 1 the dark mass between them)
		p = P[m]
		cap = np.clip(att["ten"][m], 0, 1)
		core = np.clip(att["fib"][m], 0, 1) * (cap < 0.05)
		c = mix(NOD_SH, NOD, sm(0.0, 0.5, cap))
		c = mix(c, NOD_HI, sm(0.45, 1.0, cap) * 0.85)
		c = mix(c, (0.3, 0.4, 0.33), core * 0.45)
		c = c * (0.92 + 0.16 * mott[m])[:, None]
		c = mix(c, (0.74, 0.4, 0.4), v_fine[m] * 0.5 * (1.0 - core))
		c = mix(c, VEIN, v_big[m] * 0.45)
		rgb[m] = c
		wet[m] = np.clip(0.75 + 0.25 * cap - 0.3 * core, 0, 1)

	# the eyes: slit pupil, a teal core in a hazel-red iris (radial streaks), a dark limbal ring,
	# veined whites going pink round the edge
	m = (Kd == K_EYE)
	if m.any():
		p = P[m]
		c = np.zeros((p.shape[0], 3))
		for s in (-1.0, 1.0):
			on = (p[:, 0] * s) > 0.0
			if not on.any():
				continue
			q = p[on]
			f, u, lat = eye_frame(s)
			d = q - np.array(list(EYE_C[s]))
			d = d / np.maximum(np.linalg.norm(d, axis=1, keepdims=True), 1e-6)
			cf = d @ np.array(list(f))
			cu = d @ np.array(list(u))
			cl = d @ np.array(list(lat))
			ang = np.arccos(np.clip(cf, -1, 1))
			az = np.arctan2(cu, cl)
			ua = np.arcsin(np.clip(cu, -1, 1))
			la = np.arcsin(np.clip(cl, -1, 1))
			nz = fbm(q, 9.0, 41.0 + s, 2)
			streak = 0.5 + 0.5 * np.sin(az * 46.0 + nz * 6.0)
			iris = mix(IRIS_IN, IRIS_OUT, sm(0.3, 0.52, ang + (nz - 0.5) * 0.08))
			iris = iris * (0.86 + 0.2 * streak)[:, None]
			iris = mix(iris, (0.7, 0.42, 0.26), sm(0.36, 0.5, ang) * streak * 0.4)
			iris = mix(iris, LIMBAL, sm(0.47, 0.56, ang))
			scl = mix(SCLERA, (0.8, 0.52, 0.46), sm(0.9, 1.5, ang) * 0.7)
			ve = veins(q, 11.0, 51.0 + s, 0.1) * sm(0.6, 1.25, ang)
			scl = mix(scl, (0.72, 0.14, 0.14), ve * 0.85)
			col = np.where((ang < IRIS_A)[:, None], iris, scl)
			col = mix(col, LIMBAL, sm(IRIS_A - 0.03, IRIS_A, ang) * (1.0 - sm(IRIS_A, IRIS_A + 0.05, ang)))
			ws = 0.075 * np.sqrt(np.clip(1.0 - (ua / 0.44) ** 2, 0, 1))
			pupil = sm(ws + 0.012, ws - 0.004, np.abs(la)) * (np.abs(ua) < 0.44)
			col = mix(col, PUPIL, pupil)
			c[on] = col
		rgb[m] = c
		wet[m] = 1.0

	# the underbelly: dark red pleats running down, glistening
	m = (Kd == K_BELLY)
	if m.any():
		p = P[m]
		u = att["fib"][m]
		pl = np.sin(u * math.pi * 8.0 + fbm(p, 4.0, 61.0, 2) * 3.0)
		c = mix(BELLY_DK, BELLY_HI, sm(-0.3, 0.9, pl))
		c = c * (0.8 + 0.35 * fbm(p, 9.0, 63.0, 2))[:, None]
		c = mix(c, BELLY_DK, sm(0.9, 0.98, cr[m]) * 0.6)
		rgb[m] = c
		wet[m] = 0.9

	# legs and tendrils: the vertex colour mottled, veined; the claws stay red
	for kk, vb, vf, wv in ((K_LEG, 0.55, 0.3, 0.4), (K_TEN, 0.35, 0.2, 0.65)):
		m = (Kd == kk)
		if not m.any():
			continue
		c = rgb[m] * (0.86 + 0.28 * mott[m])[:, None]
		c = c * (1.0 - 0.22 * sm(0.88, 0.98, cr[m]))[:, None]
		c = mix(c, VEIN, v_big[m] * vb)
		c = mix(c, VEIN_DK, v_fine[m] * vf)
		keep = np.clip(att["ten"][m], 0, 1) if kk == K_LEG else np.clip(att["ten"][m], 0, 1) * 0.6
		c = mix(c, rgb[m], keep)
		rgb[m] = c
		wet[m] = wv + 0.3 * keep
	return np.clip(rgb, 0, 1), np.clip(wet, 0, 1)


def boost(kind, front):
	"""More of the texture sheet for the eyes (the hero), the lids and the trunk's face."""
	if kind == K_EYE:
		return 2.6
	if kind == K_BODY and front:
		return 1.4
	if kind == K_NOD:
		return 1.1
	return 1.0


def build(tex_path=None, size=1024):
	ps = live_pieces()
	print("LASER v2 live tris %d" % tri_count(ps))
	for p in ps:
		print("  %-10s %4d" % (p.name, p.tris()))
	m = TX.Model(ps)
	TX.unwrap(m, boost_fn=boost)
	m = TX.split_uv(m)
	img = TX.bake_texture(m, size, tex_path, texel_fn=texels, name="laser_v2_albedo")
	return m, img


# --- review renders ----------------------------------------------------------------------------------------
VIEWS = {
	"front": (V(0, 2.0, -8.6), V(0, 1.8, 0), 50),
	"three_q": (V(-5.6, 2.9, -6.4), V(0, 1.75, 0), 50),
	"side": (V(-8.6, 2.0, 0.0), V(0, 1.8, 0), 50),
	"eyes": (V(-0.55, 3.15, -2.3), V(0, 2.95, -0.2), 50),
	"back": (V(3.0, 2.6, 7.6), V(0, 1.8, 0), 50),
}


def render_views(rd, only=None):
	cam = T.setup_scene() if bpy.context.scene.camera is None else bpy.context.scene.camera
	os.makedirs(rd, exist_ok=True)
	for k, (e, a, lens) in VIEWS.items():
		if only and k not in only:
			continue
		T.look(cam, e, a, lens)
		vatlib.render_still(os.path.join(rd, k + ".png"))
	if not only or "match" in only:
		# the reference's camera: nearly front-on, a touch from its right, a long lens, black, no ground
		sc = bpy.context.scene
		g = bpy.data.objects.get("ground")
		if g:
			g.hide_render = True
		rx, ry = sc.render.resolution_x, sc.render.resolution_y
		sc.render.resolution_x, sc.render.resolution_y = 1100, 1200
		T.look(cam, V(0.9, 1.95, -15.0), V(0.0, 1.78, 0), 85)
		vatlib.render_still(os.path.join(rd, "match.png"))
		sc.render.resolution_x, sc.render.resolution_y = rx, ry
		if g:
			g.hide_render = False
