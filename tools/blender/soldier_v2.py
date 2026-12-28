"""The Soldier-class BETA ("warrior"), v2 (2026-10-12): modelled from scratch after the Developer's
reference (docs/art/beta/refs/soldier_ref_dev.png), keeping the lore design (the mushroom-dome head, the
grafted toothy mouth, the body opening), on the Tank- and Laser-class v2's pipeline (tank_v2.py's pieces
and tubes, tank_v2_tex.py's join / unwrap / split / computed texture, laser_v2.py's metaball forms and
noise; docs/art/beta/vat_pipeline.md).

  blender -b --factory-startup --python tools/blender/soldier_v2_anim.py -- ...   (this module builds the model)

What it is: a pale pinkish-cream fleshy creature. A wide, flattened MUSHROOM / hammerhead DOME for a head,
small black beady eyes (two in front under its brim, two a side round it), joined by a narrow chin to a
wide-open mouth packed with orange-yellow pointed teeth; a long, ribbed, wrinkled neck rising from a slim
humanoid chest; long sinewy human arms (shoulders, elbows, long fingers) reaching down to the ground like
extra legs; a HUGE bloated lower body of bulbous lobes (pitted with pores) sitting low on six stubby
rounded legs; on its front, between the two big front lobes, the vertical red ribbed wet slit (lore: it
stays). Pale cream-pink flesh, red-pink creases, lavender and red veins, wet. ~2.8 m to the top of the
dome (Swarm KINDS "warrior" h).

Godot's frame (x right, +y up, -z its front; metres, full size), converted with vatlib (x, z, y). Each
vertex carries for the game (tank_v2_tex's Model attributes): Col (sRGB), part (UV.x, the procedural rig's
part for the --soldier-vat=off fallback: 0 body, 1 neck + head, 2 an upper arm, 3 a forearm + hand), surf
(UV.y: 1 skin, 4 the eyes, 5 teeth, 6 the mouth's inside), kind (0 body, 1 teeth / cavity, 2 lips,
4 eyes, 5 arms, 6 the slit, 7 hands, 8 legs), fib / ten / wet (texture inputs), and its bone weights.
"""
import math
import os
import sys

import bmesh
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import laser_v2 as L  # noqa: E402
import tank_v2 as T  # noqa: E402
import tank_v2_tex as TX  # noqa: E402
import vatlib  # noqa: E402
import bpy  # noqa: E402

ROOT = T.ROOT
_arg = T._arg
V = T.V
smooth = T.smooth
hash1 = T.hash1
mixc = T.mixc

# --- Palette (sRGB; the reference's pale cream-pink, red-pink creases, orange teeth) -----------------
SKIN = (0.9, 0.8, 0.75)
SKIN_HI = (0.97, 0.92, 0.86)
SKIN_PINK = (0.84, 0.6, 0.62)
SKIN_SH = (0.7, 0.5, 0.54)
CREASE = (0.62, 0.27, 0.33)
VEIN = (0.58, 0.5, 0.72)      # lavender
VEIN_R = (0.72, 0.3, 0.34)    # red
LIP = (0.78, 0.42, 0.42)
GUM = (0.72, 0.2, 0.12)
CAVITY = (0.24, 0.03, 0.04)
TOOTH = (0.96, 0.62, 0.2)
TOOTH_TIP = (1.0, 0.84, 0.5)
TOOTH_ROOT = (0.78, 0.32, 0.1)
EYE = (0.025, 0.02, 0.025)
EYE_HI = (0.2, 0.18, 0.2)
SLIT = (0.86, 0.26, 0.3)
SLIT_DK = (0.4, 0.04, 0.07)
FOOT = (0.8, 0.55, 0.56)

SURF_SKIN, SURF_PLAIN, SURF_TOOTH, SURF_GUM = 1.0, 4.0, 5.0, 6.0
K_BODY, K_TEETH, K_LIP, K_EYE, K_ARM, K_SLIT, K_HAND, K_LEG = 0.0, 1.0, 2.0, 4.0, 5.0, 6.0, 7.0, 8.0
P_BODY, P_HEAD, P_UPPER, P_FORE = 0.0, 1.0, 2.0, 3.0

# --- Anatomy (Godot frame, metres) --------------------------------------------------------------------
H = 2.8
BODY_PIVOT = V(0, 0.62, 0.25)
WAIST = V(0, 1.1, -0.12)
NECK0 = V(0, 1.64, -0.3)
NECK1 = V(0, 1.86, -0.42)
NECK2 = V(0, 2.07, -0.5)
DOME_C = V(0, 2.58, -0.38)
DOME_R = (0.64, 0.26, 0.4)
FACE_C = V(0, 2.21, -0.52)
MOUTH = V(0, 2.2, -0.665)
MOUTH_W, MOUTH_H = 0.12, 0.078
JAW_HINGE = V(0, 2.22, -0.46)
SHOULDER = {s: V(s * 0.4, 1.55, -0.3) for s in (-1.0, 1.0)}
ELBOW = {s: V(s * 0.86, 1.14, -0.46) for s in (-1.0, 1.0)}
WRIST = {s: V(s * 0.88, 0.3, -0.92) for s in (-1.0, 1.0)}
KNUCKLE = {s: V(s * 0.86, 0.08, -1.08) for s in (-1.0, 1.0)}
SLIT_C = V(0.0, 0.64, -1.06)
SLIT_Y = (0.24, 1.04)
# the six stubby legs: (x, z) of the foot, front to back (the +x side; mirrored): the front pair out of
# the creases beside the front lobe, the middle pair under the side lobes' outer bulge, the rear pair
# out from under their backs
LEGS = [(0.74, -0.62), (1.3, 0.36), (0.66, 1.34)]
LEG_HIP_Y = 0.4
# the abdomen (the Developer, 2026-10-12: three distinct bulging lobes, not a ball dress): (centre,
# radii) of each: one large front lobe carrying the slit, two side / rear lobes behind it, each its
# own mesh, so where they meet is a deep crease; each pulses on its own bone
LOBES = [
	(V(0.06, 0.7, -0.5), (0.66, 0.64, 0.58)),      # the front lobe, the slit down its middle
	(V(-0.8, 0.72, 0.52), (0.62, 0.66, 0.78)),     # the side / rear lobes, lopsided (its left a little the bigger)
	(V(0.78, 0.68, 0.6), (0.6, 0.62, 0.74)),
]
# each lobe's form: its main mass and a few lumps on it (metaball elements: centre, radii, negative, stiffness)
LOBE_FORMS = [
	[(LOBES[0][0], LOBES[0][1], False, 2.0),
		(V(0.3, 1.0, -0.42), (0.3, 0.26, 0.3), False, 2.0),        # (a lump up its right shoulder)
		(V(-0.34, 0.42, -0.66), (0.32, 0.3, 0.3), False, 2.0),     # (sagging low on its left)
		(V(SLIT_C.x, 0.64, -1.14), (0.05, 0.42, 0.18), True, 3.0)],  # (the cleft the slit sits in)
	[(LOBES[1][0], LOBES[1][1], False, 2.0),
		(V(-1.14, 0.58, 0.2), (0.34, 0.36, 0.38), False, 2.0),     # (bulging out its flank)
		(V(-0.6, 0.98, 0.88), (0.34, 0.3, 0.36), False, 2.0)],
	[(LOBES[2][0], LOBES[2][1], False, 2.0),
		(V(1.08, 0.6, 0.98), (0.34, 0.34, 0.34), False, 2.0),
		(V(0.62, 1.0, 0.3), (0.3, 0.26, 0.3), False, 2.0)],
]

JOINTS = {}


def joint(name, h, t, hint, parent):
	JOINTS[name] = (Vector(h), Vector(t), Vector(hint), parent)


def sx(s):
	return "L" if s > 0 else "R"


def piece(name, kind, part=0.0, surf=SURF_SKIN):
	pc = T.Piece(name, part, surf)
	pc.kind = kind
	return pc


def dome_point(x, y):
	"""A point on the dome's front surface (the ellipsoid) at x, y, and its outward normal."""
	rx, ry, rz = DOME_R
	q = 1.0 - (x / rx) ** 2 - ((y - DOME_C.y) / ry) ** 2
	z = DOME_C.z - rz * math.sqrt(max(q, 0.0))
	p = V(x, y, z)
	n = V(x / rx ** 2, (y - DOME_C.y) / ry ** 2, (z - DOME_C.z) / rz ** 2).normalized()
	return p, n


EYES = []  # (centre, normal, radius): place_eyes, on the built dome


# --- forms (metaballs) -----------------------------------------------------------------------------------
UPPER_FORM = [
	(V(0, 0.98, -0.02), (0.36, 0.26, 0.4), False, 2.0),     # the waist, sunk into the lobes where they meet
	(V(0, 1.16, -0.12), (0.27, 0.24, 0.24), False, 2.0),    # the slim ribbed belly
	(V(0, 1.38, -0.2), (0.3, 0.24, 0.22), False, 2.0),      # the ribcage
	(V(0, 1.54, -0.27), (0.44, 0.15, 0.2), False, 2.0),     # shoulders
	(V(0.4, 1.54, -0.3), (0.16, 0.15, 0.15), False, 2.0),
	(V(-0.4, 1.54, -0.3), (0.16, 0.15, 0.15), False, 2.0),
	(V(0, 1.66, -0.32), (0.25, 0.17, 0.2), False, 2.0),     # the neck: a long ribbed stalk, leaning forward,
	(V(0, 1.81, -0.4), (0.2, 0.15, 0.17), False, 2.0),      # thick at its root, narrowing to the chin
	(V(0, 1.96, -0.46), (0.165, 0.14, 0.155), False, 2.0),
	(V(0, 2.08, -0.5), (0.15, 0.12, 0.15), False, 2.0),
	(FACE_C, (0.18, 0.2, 0.17), False, 2.0),                # the narrow chin round the mouth
	(V(0, 2.42, -0.44), (0.26, 0.14, 0.24), False, 2.0),    # flaring up into the dome's underside
	(MOUTH + V(0, 0.0, -0.025), (0.115, 0.075, 0.1), True, 3.0),  # (the mouth: cut in)
]

# the dome's profile: (radial fraction, height over DOME_C), from the crown out over the rim and in under it
DOME_PROFILE = [(0.0, 0.24), (0.3, 0.228), (0.56, 0.18), (0.78, 0.105), (0.93, 0.02), (1.0, -0.06), (0.9, -0.14), (0.62, -0.17), (0.34, -0.16)]
DOME_SEG = 12


def dome_surf(rho, y, a):
	"""A point on the dome at profile (rho, y), azimuth a (0: its right, +x; pi/2: its front)."""
	ca, sa = math.cos(a), math.sin(a)
	x = ca * rho * DOME_R[0]
	z = -sa * rho * DOME_R[2]
	yy = y - 0.05 * (rho * ca) ** 2 * smooth(0.5, 1.0, rho)  # (the hammerhead's ends drooping a little)
	yy -= 0.018 * math.exp(-(x / 0.05) ** 2) * smooth(0.6, 0.0, rho) * (y > 0.1)  # (a soft crease along the top)
	return V(DOME_C.x + x, DOME_C.y + yy, DOME_C.z + z)


def dome_piece():
	"""The mushroom / hammerhead dome: a smooth broad cap, built ring by ring (a decimated metaball faceted it)."""
	pc = piece("dome", K_BODY, P_HEAD)
	top = pc.v(dome_surf(0.0, DOME_PROFILE[0][1], 0.0), SKIN_HI, 0, 0, 0, 1.0, 0, 0.45, {"head": 1.0})
	rings = []
	for j, (rho, y) in enumerate(DOME_PROFILE[1:]):
		ring = []
		for k in range(DOME_SEG):
			a = math.tau * (k + 0.5 * (j % 2)) / DOME_SEG
			q = dome_surf(rho, y, a)
			col = mixc(SKIN_HI, SKIN, smooth(0.0, -0.15, y) * 0.8)
			ring.append(pc.v(q, col, 0, 0, 0, 1.0, 0, 0.45, {"head": 1.0}))
		rings.append(ring)
	n = DOME_SEG
	for k in range(n):
		pc.face(top, rings[0][k], rings[0][(k + 1) % n])
	for j in range(len(rings) - 1):
		A_, B_ = rings[j], rings[j + 1]
		for k in range(n):
			k1 = (k + 1) % n
			if j % 2 == 0:
				pc.face(A_[k], B_[k], A_[k1])
				pc.face(A_[k1], B_[k], B_[k1])
			else:
				pc.face(A_[k], B_[k1], A_[k1])
				pc.face(A_[k], B_[k], B_[k1])
	last = rings[-1]
	ctr = pc.v(dome_surf(0.0, -0.16, 0.0), SKIN, 0, 0, 0, 1.0, 0, 0.45, {"head": 1.0})
	for k in range(n):
		pc.face(last[k], ctr, last[(k + 1) % n])
	return pc


# --- weights ---------------------------------------------------------------------------------------------
def lobe_weights(p, k=None, base=0.4):
	"""The one sac's vertex: the body, and each lobe's bone (its swelling) by how far into that lobe's
	bulge it is, blended smoothly across the shallow folds between them (one skin)."""
	ws = {}
	for i, (c, r) in enumerate(LOBES):
		d = V((p.x - c.x) / r[0], (p.y - c.y) / r[1], (p.z - c.z) / r[2]).length
		g = smooth(1.35, 0.55, d)
		if g > 0.001:
			ws["lobe.%d" % i] = g
	tot = sum(ws.values())
	if tot < 0.001:
		return {"body": 1.0}
	k_ = (1.0 - base) / max(tot, 1.0)
	bw = {n: g * k_ for n, g in ws.items()}
	bw["body"] = 1.0 - sum(bw.values())
	return bw


# --- warts: the distended sac's knobbly growths (the geometry's bumps and the texture's, from one field) --
WART_CELL = 0.19


def wart_field(P):
	"""(n, 3) Godot points -> (height 0..1 of the nearest wart's dome, its rim ring 0..1). A hash grid of
	nodules, some cells empty, each its own size."""
	import numpy as np
	q = P / WART_CELL
	best_h = np.zeros(P.shape[0])
	best_r = np.zeros(P.shape[0])
	base = np.floor(q)
	for dx in (-1, 0, 1):
		for dy in (-1, 0, 1):
			for dz in (-1, 0, 1):
				ci = base + np.array([dx, dy, dz])
				hh = np.sin(ci[:, 0] * 127.1 + ci[:, 1] * 311.7 + ci[:, 2] * 74.7) * 43758.5453
				hh = hh - np.floor(hh)
				h2 = np.sin(ci[:, 0] * 269.5 + ci[:, 1] * 183.3 + ci[:, 2] * 246.1) * 43758.5453
				h2 = h2 - np.floor(h2)
				off = np.stack([np.sin(ci[:, 0] * 12.9 + ci[:, 2] * 7.1), np.sin(ci[:, 1] * 4.3 + ci[:, 0] * 9.7), np.sin(ci[:, 2] * 8.1 + ci[:, 1] * 3.3)], 1) * 0.3
				d = np.linalg.norm(q - (ci + 0.5 + off), axis=1)
				rad = 0.28 + 0.3 * h2
				on = hh > 0.42
				t = np.clip(1.0 - (d / rad) ** 2, 0.0, 1.0) ** 1.5 * on * (0.55 + 0.45 * h2)
				best_h = np.maximum(best_h, t)
				ring = np.clip(1.0 - np.abs(d / rad - 1.05) / 0.2, 0.0, 1.0) * on
				best_r = np.maximum(best_r, ring)
	return best_h, best_r


def sac_mask(P):
	"""Where the sac is warty (numpy): the lobes' upper and outer surfaces, not the slit nor the waist."""
	import numpy as np
	sm = TX.sm
	near_slit = sm(0.25, 0.08, np.abs(P[:, 0] - SLIT_C.x)) * sm(-0.75, -0.95, P[:, 2])
	return sm(0.12, 0.35, P[:, 1]) * sm(1.32, 1.1, P[:, 1]) * (1.0 - near_slit)


def slit_w(p):
	return smooth(0.22, 0.1, abs(p.x - SLIT_C.x)) * smooth(-0.85, -1.02, p.z) * smooth(0.14, 0.28, p.y) * smooth(1.14, 1.0, p.y)


def abd_vertex(p, k=0):
	col = SKIN
	col = mixc(col, SKIN_PINK, 0.45 * smooth(0.5, 0.0, p.y) + 0.3 * smooth(0.3, 1.0, p.z))
	col = mixc(col, SKIN_HI, 0.3 * smooth(0.6, 1.0, p.y) * smooth(0.2, -0.6, p.z))
	bw = lobe_weights(p, k)
	sw = slit_w(p)
	if sw > 0.01:
		bw = {k: v * (1.0 - sw) for k, v in bw.items()}
		bw["slit"] = sw
		col = mixc(col, SKIN_PINK, sw * 0.6)
	if p.y > 0.95:
		w = smooth(0.95, 1.15, p.y) * (1.0 - smooth(0.3, 0.45, abs(p.x)))
		if w > 0.01:
			bw = {k: v * (1.0 - w) for k, v in bw.items()}
			bw["chest"] = bw.get("chest", 0.0) + w * 0.4
			bw["body"] = bw.get("body", 0.0) + w * 0.6
	return col, {k: v for k, v in bw.items() if v > 0.001}, {"wet": 0.5, "part": P_BODY}


def upper_weights(p):
	"""The chain: body (the waist) -> chest -> neck1 -> neck2 -> head; the jaw under the mouth."""
	y = p.y
	e = [smooth(1.1, 1.26, y), smooth(1.62, 1.72, y), smooth(1.84, 1.92, y), smooth(2.04, 2.12, y)]
	names = ["body", "chest", "neck1", "neck2", "head"]
	ws = [1.0 - e[0], e[0] - e[1], e[1] - e[2], e[2] - e[3], e[3]]
	bw = {n: w for n, w in zip(names, ws) if w > 0.001}
	jw = jaw_w(p)
	if jw > 0.001:
		bw = {k: v * (1.0 - jw) for k, v in bw.items()}
		bw["jaw"] = jw
	return bw


def jaw_w(p):
	"""The chin under the mouth moves with the jaw."""
	return smooth(MOUTH.y + 0.0, MOUTH.y - 0.05, p.y) * smooth(2.0, 2.08, p.y) * smooth(-0.5, -0.6, p.z) * (1.0 - smooth(0.13, 0.2, abs(p.x)))


def upper_vertex(p):
	col = SKIN
	head = smooth(2.3, 2.42, p.y)
	col = mixc(col, SKIN_HI, 0.45 * head)
	col = mixc(col, SKIN_PINK, 0.35 * (1.0 - head) * smooth(2.2, 1.6, p.y))
	col = mixc(col, SKIN_SH, 0.25 * smooth(-0.15, 0.05, p.z) * (1.0 - head))
	bw = upper_weights(p)
	part = P_HEAD if p.y > 1.62 else P_BODY
	return col, bw, {"wet": 0.45, "part": part}


SAC_FORM = [e for f in LOBE_FORMS for e in f] + [
	(V(0, 0.62, 0.3), (0.78, 0.48, 0.85), False, 2.0),     # the sac's middle, filling between the lobes
]


def sac_piece(target):
	"""The bloated lower body (the Developer, v3: one body, distinct lobular swellings, distended, warty):
	ONE metaball sac of the three lobes' forms, shallow folds where they swell apart; its voxel skin
	pushed out along the normals by the wart field and a lumpy noise before it is decimated."""
	import numpy as np
	me = L.meta_mesh("soldier_sac", SAC_FORM, res=0.04)
	ob = bpy.data.objects.new("tmp_sac", me)
	bpy.context.scene.collection.objects.link(ob)
	vm = ob.modifiers.new("vox", 'REMESH')
	vm.mode = 'VOXEL'
	vm.voxel_size = 0.028
	dg = bpy.context.evaluated_depsgraph_get()
	vme = bpy.data.meshes.new_from_object(ob.evaluated_get(dg))
	ob.modifiers.remove(vm)
	bpy.data.objects.remove(ob)
	n = len(vme.vertices)
	co = np.zeros(n * 3)
	vme.vertices.foreach_get("co", co)
	co = co.reshape(n, 3)
	nr = np.zeros(n * 3)
	vme.vertices.foreach_get("normal", nr)
	nr = nr.reshape(n, 3)
	P = co[:, [0, 2, 1]]  # (Godot)
	h, _ring = wart_field(P)
	lump = L.fbm(P, 2.2, 71.0, 2) - 0.5
	disp = (0.075 * h + 0.05 * lump) * sac_mask(P)
	co = co + nr * disp[:, None]
	vme.vertices.foreach_set("co", co.ravel())
	vme.update()
	pc = piece("sac", K_BODY)
	ob = bpy.data.objects.new("tmp_sac2", vme)
	bpy.context.scene.collection.objects.link(ob)
	nt = sum(len(pl.vertices) - 2 for pl in vme.polygons)
	md = ob.modifiers.new("dec", 'DECIMATE')
	md.ratio = min(1.0, target / max(nt, 1))
	md.use_collapse_triangulate = True
	bpy.context.view_layer.update()
	lo = bpy.data.meshes.new_from_object(ob.evaluated_get(bpy.context.evaluated_depsgraph_get()))
	bm = bmesh.new()
	bm.from_mesh(lo)
	bmesh.ops.triangulate(bm, faces=bm.faces[:])
	bm.verts.ensure_lookup_table()
	for bv in bm.verts:
		p = Vector((bv.co.x, bv.co.z, bv.co.y))
		col, bw, ex = abd_vertex(p)
		pc.v(p, col, 0.0, 0.0, 0.0, 1.0, 0.0, ex.get("wet", 0.5), bw, part=ex.get("part"))
	for f in bm.faces:
		pc.face(*[v.index for v in f.verts])
	bm.free()
	bpy.data.objects.remove(ob)
	for m_ in (me, vme, lo):
		if m_.users == 0:
			bpy.data.meshes.remove(m_)
	return pc


def upper_piece(target=200):
	me = L.meta_mesh("soldier_upper", UPPER_FORM, res=0.022)
	pc = piece("upper", K_BODY)
	return L.reduce_to_piece(me, target, pc, upper_vertex, sym=True, voxel=0.02)

# --- the mouth ---------------------------------------------------------------------------------------------
MOUTH_N = V(0, -0.15, -1).normalized()


def mouth_frame():
	f = MOUTH_N
	u = V(0, 1, 0) - f * f.y
	u.normalize()
	r = u.cross(f).normalized()
	return f, u, r


def oval(a, k=1.0):
	"""The mouth's outline: a wide rounded rectangle (a superellipse), k its scale."""
	f, u, r = mouth_frame()
	c, s = math.cos(a), math.sin(a)
	c = math.copysign(abs(c) ** 0.6, c)
	s = math.copysign(abs(s) ** 0.75, s)
	return MOUTH + r * (c * MOUTH_W * k) + u * (s * MOUTH_H * k)


def mouth_bw(a):
	"""Above the corners: the head; below: the jaw (blended round the corners)."""
	s = math.sin(a)
	j = smooth(0.25, -0.25, s)
	return {k: v for k, v in (("head", 1.0 - j), ("jaw", j)) if v > 0.001}


def mouth_pieces():
	"""Lips: a ring round the open mouth (flesh-pink outside rolling in to the orange-red gum); the dark
	red cavity behind; two packed rows of long orange pointed teeth along the gums, meeting in the middle."""
	f, u, r = mouth_frame()
	n = 12
	lips = piece("lips", K_LIP, P_HEAD)
	rings = []
	for i in range(n):
		a = math.tau * i / n
		c = oval(a, 1.06)
		radial = (oval(a, 1.2) - oval(a, 1.0)).normalized()
		ring = []
		for j, (ra, fa, col) in enumerate(((1.3, -0.6, mixc(LIP, SKIN, 0.6)), (0.3, 1.0, mixc(LIP, SKIN_PINK, 0.35)), (-1.0, 0.2, GUM), (-0.3, -0.9, mixc(GUM, CAVITY, 0.4)))):
			q = c + radial * (ra * 0.02) + f * (fa * 0.018)
			ring.append(lips.v(q, col, 0, 0, 1.0 if j >= 2 else 0.0, 1.0, 0, 0.95, mouth_bw(a)))
		rings.append(ring)
	for i in range(n):
		A, B = rings[i], rings[(i + 1) % n]
		for j in range(4):
			j2 = (j + 1) % 4
			mid = (lips.p[A[j]] + lips.p[B[j2]]) * 0.5
			ctr = oval(math.tau * (i + 0.5) / n, 1.06)
			lips.face(A[j], B[j], B[j2], A[j2], out=mid - ctr)
	lips.recalc = False
	# the cavity: a cup from just inside the gums back into the head
	cav = piece("cavity", K_TEETH, P_HEAD, SURF_GUM)
	back = cav.v(MOUTH - f * 0.14 + u * 0.01, CAVITY, 0, 0, 0, 0, 0, 1.0, {"head": 1.0})
	throat = cav.v(MOUTH - f * 0.18 - u * 0.02, (0.08, 0.0, 0.01), 0, 0, 0, 0, 0, 1.0, {"head": 0.5, "jaw": 0.5})
	rim, mid = [], []
	nc = 12
	for i in range(nc):
		a = math.tau * i / nc
		rim.append(cav.v(oval(a, 0.98) - f * 0.01, mixc(GUM, CAVITY, 0.5), 0, 0, 0, 0, 0, 1.0, mouth_bw(a)))
		mid.append(cav.v(oval(a, 0.72) - f * 0.08, CAVITY, 0, 0, 0, 0, 0, 1.0, mouth_bw(a)))
	for i in range(nc):
		i2 = (i + 1) % nc
		cav.face(rim[i], rim[i2], mid[i2], mid[i], out=f)
		cav.face(mid[i], mid[i2], back if math.sin(math.tau * (i + 0.5) / nc) >= 0 else throat, out=f)
	cav.face(back, throat, mid[nc // 2], out=f)
	cav.face(throat, back, mid[0], out=f)
	cav.recalc = False
	# the teeth: long pointed cones from the gums to past the bite line, packed, a little ragged
	teeth = piece("teeth", K_TEETH, P_HEAD, SURF_TOOTH)
	for upper in (True, False):
		nt = 13
		for i in range(nt):
			t = (i + 0.5) / nt
			a = (math.pi * (0.04 + 0.92 * t)) * (1 if upper else -1)
			base = oval(a, 0.94) - f * 0.008
			h = hash1(i * 3.1 + (7.0 if upper else 1.0))
			bite = MOUTH + r * (r.dot(base - MOUTH) * 0.92) + u * (0.008 if upper else -0.008)
			tip = base.lerp(bite, 0.85 + 0.25 * h) + f * 0.012 + r * (0.01 * (h - 0.5))
			bw = {"head": 1.0} if upper else {"jaw": 1.0}
			ax = (tip - base).normalized()
			uu, vv = T.ring_frame(ax, None, f)
			rad = 0.017 + 0.006 * h
			ids = [teeth.v(base + (uu * math.cos(k * math.tau / 3) + vv * math.sin(k * math.tau / 3)) * rad, TOOTH_ROOT, 0, 0, 0, 0, 0, 1.0, bw) for k in range(3)]
			tp = teeth.v(tip, TOOTH_TIP, 0, 0, 0, 0, 0, 1.0, bw)
			for k in range(3):
				teeth.face(ids[k], ids[(k + 1) % 3], tp, out=(teeth.p[ids[k]] + teeth.p[ids[(k + 1) % 3]]) * 0.5 - base)
	teeth.recalc = False
	for i, c in enumerate(teeth.col):
		if c == TOOTH_ROOT:
			teeth.col[i] = mixc(TOOTH_ROOT, TOOTH, 0.55)
	return [lips, cav, teeth]


# --- surfaces: rays onto a built piece --------------------------------------------------------------------
def bvh_of(pc):
	from mathutils.bvhtree import BVHTree
	return BVHTree.FromPolygons([tuple(q) for q in pc.p], [tuple(f) for f in pc.f])


def ray(bvh, o, d):
	loc, n, i, dist = bvh.ray_cast(o, d)
	return loc


# --- the eyes: black beads on the dome ----------------------------------------------------------------------
def place_eyes(bvh):
	EYES.clear()
	for s in (-1.0, 1.0):
		for x, y, rr in ((0.17, 2.46, 0.03), (0.58, 2.52, 0.027)):
			p, n = dome_point(s * x, y)
			hit = ray(bvh, p + n * 0.6, -n)
			if hit is not None:
				p = hit
			EYES.append((p + n * rr * 0.25, n, rr))


def eye_piece():
	pc = piece("eyes", K_EYE, P_HEAD, SURF_PLAIN)
	for c, n, r in EYES:
		u, vv = T.ring_frame(n, None, V(0, 1, 0) if abs(n.y) < 0.9 else V(1, 0, 0))
		ring = [pc.v(c + (u * math.cos(k * math.tau / 6) + vv * math.sin(k * math.tau / 6)) * r, EYE, 0, 0, 0, 0, 0, 1.0, {"head": 1.0}) for k in range(6)]
		top = pc.v(c + n * r * 0.75, EYE_HI, 0, 0, 0, 0, 0, 1.0, {"head": 1.0})
		bot = pc.v(c - n * r * 0.7, EYE, 0, 0, 0, 0, 0, 1.0, {"head": 1.0})
		for k in range(6):
			pc.face(ring[k], ring[(k + 1) % 6], top, out=n)
			pc.face(ring[(k + 1) % 6], ring[k], bot, out=-n)
	pc.recalc = False
	return pc


# --- arms, hands -------------------------------------------------------------------------------------------
def arm_pieces(s):
	S_, E_, W_, K_ = SHOULDER[s], ELBOW[s], WRIST[s], KNUCKLE[s]
	ua, fa, hd, fg = "upperarm." + sx(s), "forearm." + sx(s), "hand." + sx(s), "fing." + sx(s)
	joint(ua, S_, E_, V(0, 0, -1), "chest")
	joint(fa, E_, W_, V(0, 0, -1), ua)
	joint(hd, W_, K_, V(s, 0, 0), fa)
	joint(fg, K_, K_ + V(s * 0.02, -0.04, -0.2), V(s, 0, 0), hd)
	arm = piece("arm" + sx(s), K_ARM, P_UPPER)
	out = V(s, 0, 0)
	pts = [S_ + V(s * -0.06, 0.03, 0.02), S_.lerp(E_, 0.3) + V(0, 0.02, 0), S_.lerp(E_, 0.7), E_ + V(s * 0.02, 0, 0.03),
		E_.lerp(W_, 0.22), E_.lerp(W_, 0.5), E_.lerp(W_, 0.8), W_]
	radii = [0.17, 0.14, 0.11, 0.09, 0.11, 0.095, 0.072, 0.062]
	bulge = [None, (out, 0.5), (V(0, 0, -1), 0.45), (V(0, 0, 1), 0.55), (out, 0.55), (V(0, 0, -1), 0.4), None, None]
	bws = [{"chest": 0.5, ua: 0.5}, {ua: 1.0}, {ua: 1.0}, {ua: 0.5, fa: 0.5}, {fa: 1.0}, {fa: 1.0}, {fa: 1.0}, {fa: 0.5, hd: 0.5}]
	parts = [P_UPPER, P_UPPER, P_UPPER, P_UPPER, P_FORE, P_FORE, P_FORE, P_FORE]
	cols = [SKIN, SKIN_HI, SKIN, [SKIN_PINK, SKIN, SKIN_PINK, SKIN, SKIN, SKIN], SKIN_HI, SKIN, SKIN, SKIN_PINK]
	rings = T.tube(arm, pts, radii, 6, cols, bws, [0.0] * 8, wet=[0.5] * 8, bulge=bulge, phase=0.5)
	for i, ring in enumerate(rings):
		for vi in ring:
			arm.partv[vi] = parts[i]
	# the hand: a flattened palm from the wrist to the knuckles, four long fingers and a thumb gripping the ground
	hand = piece("hand" + sx(s), K_HAND, P_FORE)
	T.tube(hand, [W_, W_.lerp(K_, 0.55), K_], [0.062, 0.085, 0.075], 5, [SKIN_PINK, SKIN, SKIN_PINK], [{hd: 1.0}] * 2 + [{hd: 0.5, fg: 0.5}], [0, 0, 0],
		ys=[1.0, 0.55, 0.5], ref=V(0, 1, 0), wet=[0.5] * 3)
	side = V(s, 0, 0)
	for i, spread in enumerate((-0.5, -0.17, 0.17, 0.5)):
		root = K_ + side * (spread * 0.14) + V(0, -0.01, 0)
		L_ = 0.26 + 0.06 * (1.0 - abs(spread))
		d = (V(0, 0, -1) + side * spread * 0.35).normalized()
		kn = root + d * L_ * 0.45 + V(0, 0.06, 0)
		tip = root + d * L_ + V(0, -0.06, 0)
		T.tube(hand, [root, kn, tip], [0.03, 0.026, 0.018], 3, [SKIN, SKIN_HI, SKIN_PINK], [{fg: 1.0}] * 3, [0, 0, 0], cap1=(tip + d * 0.035 + V(0, -0.01, 0), FOOT), wet=[0.5] * 3)
	th0 = W_.lerp(K_, 0.4) + side * -0.07
	tht = th0 + V(0, -0.09, -0.11) + side * -0.09
	T.tube(hand, [th0, th0.lerp(tht, 0.5) + V(0, 0.03, 0), tht], [0.032, 0.026, 0.017], 3, [SKIN, SKIN, SKIN_PINK], [{hd: 1.0}] * 3, [0, 0, 0], cap1=(tht + (tht - th0).normalized() * 0.035, FOOT))
	return [arm, hand]


# --- legs: six stubby rounded ones under the bloated body ---------------------------------------------------
LEG_J = {}  # (k, s) -> (hip, knee, foot)


def leg_piece(k, s):
	fx, fz = LEGS[k]
	foot = V(s * fx, 0.13, fz)
	hip = V(s * fx * 0.7, LEG_HIP_Y, fz * 0.8)
	knee = hip.lerp(foot, 0.5) + V(s * 0.08, 0.05, -0.03)
	LEG_J[(k, s)] = (hip, knee, foot)
	th, sh = "thigh.%d.%s" % (k, sx(s)), "shin.%d.%s" % (k, sx(s))
	joint(th, hip, knee, V(0, 0, -1), "body")
	joint(sh, knee, foot, V(0, 0, -1), th)
	pc = piece("leg%d%s" % (k, sx(s)), K_LEG, P_BODY)
	T.tube(pc, [hip, knee, foot], [0.24, 0.21, 0.17], 5,[SKIN_PINK, SKIN, SKIN], [{"body": 0.4, th: 0.6}, {th: 0.5, sh: 0.5}, {sh: 1.0}], [0, 0, 0],
		wet=[0.5] * 3, phase=0.5, bulge=[None, (V(s, 0, -0.5), 0.3), None])
	# the foot: a fat rounded pad on the ground, two blunt rounded toes bulging off its front
	c = foot
	ring = [pc.v(c + V(math.cos(a) * 0.2, -0.07, math.sin(a) * 0.21), FOOT, 0, 0, 0, 0, 0, 0.6, {sh: 1.0}) for a in (math.tau * q / 6 for q in range(6))]
	bot = pc.v(c + V(0, -0.13, 0), mixc(FOOT, SKIN_SH, 0.5), 0, 0, 0, 0, 0, 0.6, {sh: 1.0})
	for q in range(6):
		pc.face(ring[q], ring[(q + 1) % 6], bot, out=V(0, -1, 0))
	for tx in (0.0,):
		b = c + V(s * tx, -0.05, -0.16)
		T.tube(pc, [b + V(0, 0.02, 0.06), b, b + V(0, -0.03, -0.05)], [0.1, 0.085, 0.05], 3,[FOOT, FOOT, mixc(FOOT, SKIN_HI, 0.3)], [{sh: 1.0}] * 3, [0, 0, 0], wet=[0.6] * 3)
	return pc


# --- the body opening: the vertical red ribbed slit between the front lobes ---------------------------------
def slit_piece(bvh):
	pc = piece("slit", K_SLIT, P_BODY)
	n = 8
	y0, y1 = SLIT_Y
	x0 = SLIT_C.x

	def zat(x, y):
		h = ray(bvh, V(x, y, -4.0), V(0, 0, 1))
		return h.z if h is not None else SLIT_C.z

	for side in (-1.0, 1.0):
		pts, radii, cols = [], [], []
		for i in range(n):
			t = i / (n - 1)
			y = y0 + (y1 - y0) * t
			w = 0.075 * math.sin(math.pi * (0.04 + 0.92 * t)) + 0.015
			x = x0 + side * w
			pts.append(V(x, y, zat(x, y) + 0.012))
			radii.append(0.03 + 0.03 * math.sin(math.pi * t))
			cols.append([mixc(SLIT, SKIN_PINK, 0.55), SLIT, mixc(SLIT, SLIT_DK, 0.5), SLIT])
		T.tube(pc, pts, radii, 4, cols, [{"slit": 1.0}] * n, [0.0] * n, wet=[0.95] * n, phase=0.5)
	# between the folds: the wet dark-red ribbed inside, recessed
	rows = []
	for i in range(n):
		t = i / (n - 1)
		y = y0 + (y1 - y0) * t
		w = 0.075 * math.sin(math.pi * (0.04 + 0.92 * t)) + 0.015
		zc = zat(x0, y)
		rows.append([pc.v(V(x0 - w, y, zat(x0 - w, y) + 0.01), SLIT, 0, -1.0, 1.0, 1.0, 0, 1.0, {"slit": 1.0}),
			pc.v(V(x0, y, zc + 0.02), SLIT_DK, 0, 0.0, 1.0, 1.0, 0, 1.0, {"slit": 1.0}),
			pc.v(V(x0 + w, y, zat(x0 + w, y) + 0.01), SLIT, 0, 1.0, 1.0, 1.0, 0, 1.0, {"slit": 1.0})])
	for i in range(n - 1):
		for j in range(2):
			pc.face(rows[i][j], rows[i][j + 1], rows[i + 1][j + 1], rows[i + 1][j], out=V(0, 0, -1))
	pc.recalc = False
	return pc


# --- assembly --------------------------------------------------------------------------------------------
def live_pieces(abd_tris=380, upper_tris=225):
	JOINTS.clear()
	joint("root", V(0, 0, 0), V(0, 0.6, 0), V(0, 0, -1), None)
	joint("body", BODY_PIVOT, BODY_PIVOT + V(0, 0.6, 0), V(0, 0, -1), "root")
	for k, (c, r) in enumerate(LOBES):
		joint("lobe.%d" % k, c, c + V(0, r[1], 0), V(0, 0, -1), "body")
	joint("slit", SLIT_C, SLIT_C + V(0, 0, -0.3), V(0, 1, 0), "body")
	joint("chest", WAIST, NECK0, V(0, 0, -1), "body")
	joint("neck1", NECK0, NECK1, V(0, 0, -1), "chest")
	joint("neck2", NECK1, NECK2, V(0, 0, -1), "neck1")
	joint("head", NECK2, DOME_C + V(0, 0.2, 0), V(0, 0, -1), "neck2")
	joint("jaw", JAW_HINGE, MOUTH + V(0, -0.08, 0), V(1, 0, 0), "head")
	sac = sac_piece(abd_tris)
	up = upper_piece(upper_tris)
	dm = dome_piece()
	place_eyes(bvh_of(dm))
	ps = [sac, up, dm]
	ps += mouth_pieces()
	ps.append(eye_piece())
	ps.append(slit_piece(bvh_of(sac)))
	for s in (-1.0, 1.0):
		ps += arm_pieces(s)
		for k in range(len(LEGS)):
			ps.append(leg_piece(k, s))
	return ps

def tri_count(ps):
	return sum(p.tris() for p in ps)


# --- the texture: computed from each texel's 3D point -----------------------------------------------------
def texels(Kd, P, N, C, att):
	import numpy as np
	mix = TX.mix
	sm = TX.sm
	fbm = L.fbm
	veins = L.veins
	n = P.shape[0]
	rgb = np.array(C, dtype=float)
	wet = np.full(n, 0.5)
	mott = fbm(P, 3.0, 2.0)
	v_lav = veins(P, 4.2, 15.0, 0.035) * (fbm(P, 1.5, 17.0, 1) > 0.38)
	v_fine = veins(P, 10.0, 19.0, 0.05) * (fbm(P, 2.0, 23.0, 1) > 0.5)
	v_red = veins(P, 6.0, 27.0, 0.03) * (fbm(P, 1.6, 29.0, 1) > 0.55)
	cr = 1.0 - np.abs(fbm(P, 4.5, 33.0, 2) - 0.5) * 2.0  # (folds: near 1 along them)
	# the abdomen's lobes: where two meet (their ellipsoid distances alike), a deep red-pink crease
	dl = []
	for c0, r0 in LOBES:
		q = (P - np.array(list(c0))) / np.array(r0)
		dl.append(np.linalg.norm(q, axis=1))
	dl = np.sort(np.stack(dl, 1), 1)
	seam = (1.0 - sm(0.0, 0.16, dl[:, 1] - dl[:, 0])) * sm(1.6, 1.1, dl[:, 0])

	m = (Kd == K_BODY)
	if m.any():
		p = P[m]
		c = rgb[m] * (0.9 + 0.2 * mott[m])[:, None]
		# soft red-pink in the folds between the lobes (the occlusion), a crazed network of fine lines
		ab = sm(1.1, 0.95, p[:, 1]) + (p[:, 2] > 0.2) * sm(1.3, 1.1, p[:, 1])
		ab = np.clip(ab, 0, 1)
		sg = seam[m] * ab
		c = mix(c, SKIN_PINK, sm(0.0, 0.5, sg) * 0.7 + sm(0.75, 0.95, cr[m]) * 0.3)
		c = mix(c, CREASE, sm(0.5, 0.95, sg) * 0.75)
		c = mix(c, SKIN_PINK, sm(0.45, 0.1, p[:, 1]) * 0.45)  # (pinker toward the ground, shaded)
		cell = 1.0 - np.abs(fbm(p, 11.0, 37.0, 1) - 0.5) * 2.0
		c = c * (1.0 - 0.1 * sm(0.88, 0.97, cell))[:, None]
		# the neck and slim torso: tight horizontal ribbing (ring after ring), wrinkled, pinker
		rib_m = sm(1.05, 1.2, p[:, 1]) * sm(2.16, 2.04, p[:, 1]) * (1.0 - sm(0.3, 0.45, np.abs(p[:, 0])))
		ph = p[:, 1] * 80.0 + 7.0 * fbm(p * np.array([2.5, 0.6, 2.5]), 2.5, 41.0, 2) + 6.0 * np.abs(p[:, 0])
		rib = 0.5 + 0.5 * np.sin(ph)
		rib = rib * (0.6 + 0.4 * fbm(p, 9.0, 43.0, 1))  # (broken up: wrinkles, not stripes)
		c = mix(c, SKIN_PINK, rib_m * 0.4)
		c = mix(c, CREASE, rib_m * sm(0.6, 0.95, rib) * 0.35)
		c = mix(c, SKIN_HI, rib_m * sm(0.15, 0.0, rib) * 0.35)
		# pores: pitted all over the bloated lobes (a hash grid of little dark dimples with pale rims)
		cs = 0.11
		q = p / cs
		ci = np.floor(q)
		hh = np.sin(ci[:, 0] * 127.1 + ci[:, 1] * 311.7 + ci[:, 2] * 74.7) * 43758.5453
		hh = hh - np.floor(hh)
		off = np.stack([np.sin(ci[:, 0] * 12.9 + ci[:, 2] * 7.1), np.sin(ci[:, 1] * 4.3 + ci[:, 0] * 9.7), np.sin(ci[:, 2] * 8.1 + ci[:, 1] * 3.3)], 1) * 0.2
		d = np.linalg.norm(q - ci - 0.5 - off, axis=1)
		pm = (hh > 0.62) * sm(1.0, 0.85, p[:, 1]) * (1.0 - sm(-0.55, -0.8, p[:, 2]) * (np.abs(p[:, 0]) < 0.25))
		pore = (1.0 - sm(0.08, 0.13, d)) * pm
		prim = sm(0.1, 0.15, d) * (1.0 - sm(0.17, 0.24, d)) * pm
		c = mix(c, SKIN_HI, prim * 0.5)
		c = mix(c, (0.62, 0.36, 0.38), pore * 0.85)
		# the distended sac: warts and nodules (the geometry's own field): pale taut crowns going yellowish
		# at the tip, a darker pink ring where each pinches into the skin; between them the skin stretched
		# thin, pinker, veins showing through
		wh, wr = wart_field(p)
		wm = sac_mask(p)
		c = mix(c, (0.9, 0.62, 0.62), wm * 0.25 * (1.0 - wh))
		c = mix(c, SKIN_HI, TX.sm(0.0, 0.5, wh) * wm * 0.55)
		c = mix(c, (0.96, 0.84, 0.7), TX.sm(0.65, 1.0, wh) * wm * 0.4)
		c = mix(c, (0.72, 0.44, 0.47), wr * wm * (1.0 - wh) * 0.28)
		c = mix(c, VEIN_R, v_fine[m] * wm * 0.25)
		# the dome: paler, smoother, its crease along the top
		dm = sm(2.32, 2.42, p[:, 1])
		c = mix(c, SKIN_HI, dm * 0.35)
		c = mix(c, CREASE, dm * (1.0 - sm(0.0, 0.035, np.abs(p[:, 0]))) * sm(2.66, 2.74, p[:, 1]) * 0.45)
		# veins: lavender all over the pale skin, red ones here and there
		c = mix(c, VEIN, v_lav[m] * 0.4)
		c = mix(c, mix(VEIN, VEIN_R, 0.4), v_fine[m] * 0.22)
		c = mix(c, VEIN_R, v_red[m] * 0.3 * (1.0 - dm * 0.5))
		# round the slit: flushed red
		sw = sm(0.3, 0.06, np.abs(p[:, 0] - SLIT_C.x)) * sm(-0.8, -1.0, p[:, 2]) * sm(0.18, 0.34, p[:, 1]) * sm(1.12, 0.92, p[:, 1])
		c = mix(c, (0.85, 0.42, 0.44), sw * 0.6)
		rgb[m] = c
		wet[m] = np.clip(0.45 + 0.3 * rib_m * rib + 0.3 * sw + 0.15 * v_lav[m] - 0.2 * pore + 0.25 * sg + 0.25 * wm + 0.2 * wh * wm, 0, 1)

	# lips: pink outside, the orange-red gums inside (ten)
	m = (Kd == K_LIP)
	if m.any():
		p = P[m]
		g = np.clip(att["ten"][m], 0, 1)
		c = mix(mix(LIP, SKIN_PINK, 0.3), GUM, g)
		c = c * (0.85 + 0.25 * fbm(p, 20.0, 51.0, 2))[:, None]
		wr = 0.5 + 0.5 * np.sin(np.arctan2(p[:, 1] - MOUTH.y, p[:, 0]) * 40.0)
		c = c * (1.0 - 0.18 * wr * (1.0 - g))[:, None]
		rgb[m] = c
		wet[m] = 0.9

	# the slit: wet red ribbed folds, darker in the depth
	m = (Kd == K_SLIT)
	if m.any():
		p = P[m]
		rb = 0.5 + 0.5 * np.sin(p[:, 1] * 110.0 + 6.0 * fbm(p, 6.0, 61.0, 2))
		deep = sm(0.03, 0.0, np.abs(p[:, 0] - SLIT_C.x))  # (the inside, between the folds: ribbed hardest)
		k = 0.35 + 0.65 * deep
		c = rgb[m] * (0.88 - 0.15 * k + 0.3 * k * rb)[:, None]
		c = mix(c, SLIT_DK, sm(0.7, 1.0, rb) * 0.45 * k)
		c = mix(c, (0.95, 0.55, 0.55), sm(0.0, 0.2, rb) * 0.25)
		c = c * (0.9 + 0.2 * fbm(p, 14.0, 63.0, 2))[:, None]
		rgb[m] = c
		wet[m] = 1.0

	# arms, hands, legs: the vertex colour, sinewy streaks along the limb, veins
	for kk, vb in ((K_ARM, 0.5), (K_HAND, 0.35), (K_LEG, 0.45)):
		m = (Kd == kk)
		if not m.any():
			continue
		p = P[m]
		c = rgb[m] * (0.88 + 0.24 * mott[m])[:, None]
		st = 0.5 + 0.5 * np.sin(att["fib"][m] * 160.0 + 2.0 * fbm(p, 5.0, 71.0, 1))
		c = c * (1.0 - 0.14 * sm(0.6, 1.0, st))[:, None]
		c = mix(c, SKIN_HI, sm(0.0, 0.2, st) * 0.2)
		c = c * (1.0 - 0.2 * sm(0.88, 0.98, cr[m]))[:, None]
		c = mix(c, VEIN, v_lav[m] * vb)
		c = mix(c, VEIN_R, v_red[m] * vb * 0.5)
		if kk == K_LEG:
			c = mix(c, SKIN_PINK, sm(0.25, 0.0, p[:, 1]) * 0.6)
		rgb[m] = c
		wet[m] = 0.5 + 0.2 * st
	return np.clip(rgb, 0, 1), np.clip(wet, 0, 1)


def boost(kind, front):
	"""More of the texture sheet for the face, the slit and the front."""
	if kind in (K_LIP, K_SLIT):
		return 1.8
	if kind == K_BODY and front:
		return 1.25
	return 1.0


def build(tex_path=None, size=1024):
	ps = live_pieces()
	print("SOLDIER v2 live tris %d" % tri_count(ps))
	for p in ps:
		print("  %-10s %4d" % (p.name, p.tris()))
	m = TX.Model(ps)
	TX.unwrap(m, boost_fn=boost)
	m = TX.split_uv(m)
	img = TX.bake_texture(m, size, tex_path, texel_fn=texels, name="soldier_v2_albedo")
	return m, img
