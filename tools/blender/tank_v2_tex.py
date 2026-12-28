"""The Tank-class v2's mesh as data, its UVs and its texture (tools/blender/tank_v2.py builds the
pieces; this joins them, unwraps, splits along the UV seams and bakes the flayed-muscle albedo).

The texture is computed, not painted: each texel's 3D point on the creature is coloured from the same
analytic muscle field the body's relief was swelled from (tank_v2.MUSCLES): which muscle it belongs
to, how far up its swell (lighter, lit from above), broad fibre bands across its own axis with finer
streaks, dark fascia grooves where two meet, pale tendon sheets at their ends; the limbs from their
vertex colours with fibre bands along them (their `fib`). RGBA: sRGB albedo, a = wetness.
"""
import math

import os

import bpy
from mathutils import Vector

import tank_v2 as T

ATTRS = ("part", "surf", "rigw", "fib", "ten", "fs", "crease", "wet", "kind")
KINDS = (("body", 0), ("teeth", 1), ("cavity", 1), ("lip", 2), ("sensor", 3), ("pits", 4), ("arm", 5), ("palm", 6), ("fingers", 7), ("leg", 8),
	("stump", 9), ("bone", 10), ("gore", 11))
TEX = 2048  # (1024 before the GPT tiles: their detail wants the room)

# THE GPT TILES (the Developer 2026-11-13: "the tank class needs its own proper GPT texture e.g. like we did for fort class,
# texture for the red body area, and another one for the white teeth"): docs/art/beta/tank_tiles/flesh.png (raw crimson
# muscle bundles) on the body and limbs, teeth.png (stained aged enamel) on the teeth, each laid on in 3D (triplanar on
# the rest pose: no UV seams) by tile_texels. The flesh takes over the pattern and hue (TILE_MIX), the analytic field's
# shading, grooves and recesses kept under it as the brightness; the teeth keep each tooth's own colour, the enamel's
# grain multiplied in.
TILES = {"teeth_rot": ("teeth_rot.png", 0.4, 0.8), "rock": ("rockmetal.png", 0.9, 0.85), "flesh": ("flesh.png", 1.3, 0.9), "teeth": ("teeth.png", 0.35, 1.0), "pit": ("pit.png", 0.3, 1.0), "hoof": ("hoof.png", 0.6, 1.0)}  # name: (file, metres a tile, mix)
TILE_CONTRAST = {"flesh": 1.5}  # (the tile's own detail pushed: at game distance its fine striations blurred into the old look)
# (2026-11-13, the Developer: "texture the black sensor nubs as well on the stalk", "and its feet hooves": pit.png on the
# bulb's pits, hoof.png on the hooves - the leg's near-black end - laid along the leg so its growth ridges ring it)
_tile_cache = {}


def _tile(name):
	np = _np()
	if name not in _tile_cache:
		fn = os.path.join(T.ROOT, "docs", "art", "beta", "tank_tiles", TILES[name][0])
		if not os.path.exists(fn):
			_tile_cache[name] = None
		else:
			im = bpy.data.images.load(fn, check_existing=True)
			w, h = im.size
			a = np.array(im.pixels[:], dtype=np.float32).reshape(h, w, 4)[..., :3]
			k = TILE_CONTRAST.get(name, 1.0)
			if k != 1.0:
				mu = a.reshape(-1, 3).mean(0)
				a = np.clip(mu + (a - mu) * k, 0.0, 1.0)
			_tile_cache[name] = a
	return _tile_cache[name]


def tile_texels(name, P, N):
	"""The tile's colour at points P (normals N), triplanar: three planar lookups blended by the normal (^4)."""
	np = _np()
	a = _tile(name)
	if a is None:
		return None
	h, w = a.shape[:2]
	m = TILES[name][1]
	wts = np.abs(N) ** 4
	wts /= np.maximum(wts.sum(1, keepdims=True), 1e-6)
	out = np.zeros((P.shape[0], 3), np.float32)
	for ax, (u, v) in enumerate(((1, 2), (0, 2), (0, 1))):
		x = (np.mod(P[:, u] / m, 1.0) * w).astype(int) % w
		y = (np.mod(P[:, v] / m, 1.0) * h).astype(int) % h
		out += a[y, x] * wts[:, ax:ax + 1]
	return out


FIELD_DY = 0.0  # (a model lifted off the Tank-class's own field: its points put back down this much for it - tank_alpha)
ROCK_TILE = False  # (the Alpha's rock parts - kind 12, its own vertex colours otherwise - take rockmetal.png: the Developer 2026-11-13,
# "give his big claws a proper rockymetallo texture along with his spikes and hoof talons")
TEETH_TILE = "teeth"  # (the Alpha: "teeth_rot" - its yellow crooked rotten teeth, the Developer 2026-11-13)
HOOF_GAIN = 3.0  # (the hoof tile brightened by this: the Alpha keeps its black talons, 1.0)
LIMB_M = 2.6  # m: a limb's chain (rigw 0..1) laid along the tile's length this long


def _sample(a, u, v, m):
	np = _np()
	h, w = a.shape[:2]
	x = (np.mod(u / m, 1.0) * w).astype(int) % w
	y = (np.mod(v / m, 1.0) * h).astype(int) % h
	return a[y, x]


def fibre_tile(name, P, N, Kd, fib, rigw):
	"""The flesh tile laid ALONG the muscle (its bundles run down the tile): on the body, each point's own muscle's fibre
	axis and its across axis (tank_v2's muscle field); on the limbs, round the limb (fib) and along its chain (rigw);
	anywhere else (the bare patches between muscles), triplanar."""
	np = _np()
	a = _tile(name)
	if a is None:
		return None
	m = TILES[name][1]
	out = tile_texels(name, P, N)
	body = Kd == 0
	if body.any():
		Q = P[body] - np.array([0.0, FIELD_DY, 0.0])
		C, A, U, Nm, R, H, TO, TE, TD = _muscle_arrays()
		_b, bi, _q, _x, _g, _e = relief(Q)
		ok = bi >= 0
		if ok.any():
			idx = np.where(body)[0][ok]
			b = bi[ok]
			u = np.einsum("ij,ij->i", Q[ok], U[b])
			v = np.einsum("ij,ij->i", Q[ok], A[b])
			out[idx] = _sample(a, u + b * 0.37, v + b * 0.61, m)  # (each muscle its own part of the tile)
	lm = np.isin(Kd, (2, 3, 5, 6, 7, 8))
	if lm.any():
		out[lm] = _sample(a, fib[lm] * 2.2, rigw[lm] * LIMB_M, m)
	return out


def _lum(c):
	return c[:, 0] * 0.3 + c[:, 1] * 0.59 + c[:, 2] * 0.11


def _kind(name):
	for k, v in KINDS:
		if name.startswith(k):
			return float(v)
	return 0.0


class Model:
	"""Every piece joined: Godot-frame positions, triangles (CCW out, Godot frame), per-vertex
	attributes, colours and bone weights; uv per face corner once unwrapped."""

	def __init__(self, ps):
		self.p, self.col, self.alpha, self.bw, self.f = [], [], [], [], []
		self.att = {k: [] for k in ATTRS}
		base = 0
		for pc in ps:
			T.orient(pc)
			kd = float(pc.kind) if hasattr(pc, "kind") else _kind(pc.name)  # (another model's pieces: their own kind)
			self.p += [Vector(q) for q in pc.p]
			self.col += pc.col
			self.alpha += [pc.alpha] * len(pc.p)
			self.bw += pc.bw
			for k, src in (("part", pc.partv), ("surf", pc.surfv), ("rigw", pc.rigw), ("fib", pc.fib), ("ten", pc.ten), ("fs", pc.fs), ("crease", pc.cr), ("wet", pc.wet)):
				self.att[k] += src
			self.att["kind"] += [kd] * len(pc.p)
			for f in pc.f:
				for i in range(1, len(f) - 1):
					self.f.append((base + f[0], base + f[i], base + f[i + 1]))
			base += len(pc.p)
		self.uv = None

	def tris(self):
		return len(self.f)


def blender_mesh(name, m, with_uv=True):
	me = bpy.data.meshes.new(name)
	# (the frame swap mirrors: reverse the winding so the faces still face out in Blender)
	me.from_pydata([tuple(T.BL(q)) for q in m.p], [], [(f[0], f[2], f[1]) for f in m.f])
	me.update()
	if with_uv and m.uv is not None:
		uvl = me.uv_layers.new(name="UVMap")
		for pi, pl in enumerate(me.polygons):
			fu = m.uv[pi]
			for li, o in zip(pl.loop_indices, (0, 2, 1)):
				uvl.data[li].uv = fu[o]
	return me


def _ctx(ob):
	return bpy.context.temp_override(active_object=ob, object=ob, selected_objects=[ob], selected_editable_objects=[ob])


def unwrap(m, margin=0.004, face_boost=1.6, boost_fn=None):
	"""UVs: Blender's smart project; the face (the body's front, the grin, the bulb) given more of the sheet.
	boost_fn(kind, front) -> scale: another model's own choice of what gets more of the sheet."""
	me = blender_mesh("unwrap_tmp", m, with_uv=False)
	ob = bpy.data.objects.new("unwrap_tmp", me)
	bpy.context.scene.collection.objects.link(ob)
	bpy.context.view_layer.objects.active = ob
	ob.select_set(True)
	bpy.ops.object.mode_set(mode='EDIT')
	bpy.ops.mesh.select_all(action='SELECT')
	bpy.ops.uv.smart_project(angle_limit=math.radians(80.0), island_margin=margin, area_weight=0.0, correct_aspect=True, scale_to_bounds=False)
	bpy.ops.object.mode_set(mode='OBJECT')
	uvl = me.uv_layers.active
	kind = m.att["kind"]
	for pl in me.polygons:
		vs = list(pl.vertices)
		k = kind[vs[0]]
		front = sum(m.p[v].z for v in vs) / 3.0 < -0.2
		if boost_fn is not None:
			b = boost_fn(k, front)
			if b != 1.0:
				for li in pl.loop_indices:
					uvl.data[li].uv *= b
		elif (k in (0.0, 1.0, 2.0) and front) or k in (3.0, 4.0):
			for li in pl.loop_indices:
				uvl.data[li].uv *= face_boost
	bpy.ops.object.mode_set(mode='EDIT')
	bpy.ops.mesh.select_all(action='SELECT')
	bpy.ops.uv.select_all(action='SELECT')
	print("pack", bpy.ops.uv.pack_islands(margin=margin, rotate=True))
	bpy.ops.object.mode_set(mode='OBJECT')
	uvl = me.uv_layers.active  # (the edit-mode round trip rewrote the layer: fetch it again)
	m.uv = []
	for pl in me.polygons:
		lu = [uvl.data[li].uv.copy() for li in pl.loop_indices]
		m.uv.append((lu[0], lu[2], lu[1]))  # (back to our winding)
	us = [u.x for f in m.uv for u in f]
	vs_ = [u.y for f in m.uv for u in f]
	print("unwrap: uv x %.3f..%.3f y %.3f..%.3f" % (min(us), max(us), min(vs_), max(vs_)))
	bpy.data.objects.remove(ob)
	bpy.data.meshes.remove(me)


def split_uv(m):
	"""One vertex per (vertex, uv) pair: a vertex on a UV seam becomes one per side."""
	key = {}
	out = Model([])
	out.att["src"] = []
	out.uv = []
	for fi, f in enumerate(m.f):
		ids = []
		for j in range(3):
			v = f[j]
			uv = m.uv[fi][j]
			k = (v, round(uv.x * 8192), round(uv.y * 8192))
			if k not in key:
				key[k] = len(out.p)
				out.p.append(m.p[v].copy())
				out.col.append(m.col[v])
				out.alpha.append(m.alpha[v])
				out.bw.append(m.bw[v])
				for a in ATTRS:
					out.att[a].append(m.att[a][v])
				out.att["src"].append(v)
			ids.append(key[k])
		out.f.append(tuple(ids))
		out.uv.append(tuple(m.uv[fi]))
	# per-vertex uv (one per vertex now)
	vuv = [None] * len(out.p)
	for fi, f in enumerate(out.f):
		for j in range(3):
			vuv[f[j]] = out.uv[fi][j]
	out.vuv = vuv
	return out


def vertex_normals(m):
	"""Smooth normals, welded by position (a UV seam doesn't show)."""
	key = lambda q: (round(q.x * 1000), round(q.y * 1000), round(q.z * 1000))
	acc = {}
	for f in m.f:
		n = (m.p[f[1]] - m.p[f[0]]).cross(m.p[f[2]] - m.p[f[0]])
		for i in f:
			k = key(m.p[i])
			acc[k] = acc.get(k, Vector((0, 0, 0))) + n
	return [(acc.get(key(q), Vector((0, 1, 0)))).normalized() for q in m.p]


# --- the texture ------------------------------------------------------------------------------------
def _np():
	import numpy as np
	return np


def _muscle_arrays():
	np = _np()
	M = T.MUSCLES
	return (np.array([list(mu[1]) for mu in M]), np.array([list(mu[2]) for mu in M]), np.array([list(mu[3]) for mu in M]),
		np.array([list(mu[4]) for mu in M]), np.array([list(mu[5]) for mu in M]), np.array([mu[6] for mu in M]),
		np.array([mu[7] for mu in M]), np.array([mu[8] for mu in M]), np.array([mu[9] for mu in M]))


def noise3(P, f, seed=0.0):
	"""Cheap smooth value-ish noise from sines (P: (n, 3)), about -1..1."""
	np = _np()
	x, y, z = P[:, 0] * f, P[:, 1] * f, P[:, 2] * f
	return (np.sin(x * 1.7 + y * 0.6 + seed) * np.sin(y * 1.3 - z * 0.9 + seed * 1.3) + np.sin(z * 1.9 + x * 0.7 + seed * 2.1) * 0.5) / 1.5


def relief(P):
	"""Per point: (best swell, its muscle index (-1 the ring round the grin, -2 bare), q, along, groove g, ring e)."""
	np = _np()
	C, A, U, N, R, H, TO, TE, TD = _muscle_arrays()
	n = P.shape[0]
	best = np.zeros(n)
	sec = np.zeros(n)
	bi = np.full(n, -2)
	bq = np.full(n, 9.0)
	bx = np.zeros(n)
	for i in range(len(T.MUSCLES)):
		d = P - C[i]
		x = d @ A[i] / R[i, 0]
		y = d @ U[i] / R[i, 1]
		z = d @ N[i] / 0.42
		q = x * x + y * y + z * z
		b = np.where(q < 1.0, H[i] * (1.0 - np.minimum(q, 1.0)) ** 2, 0.0)
		up = b > best
		sec = np.where(up, best, np.maximum(sec, b))
		best = np.where(up, b, best)
		bi = np.where(up, i, bi)
		bq = np.where(up, q, bq)
		bx = np.where(up, x, bx)
	xr = P[:, 0] / (T.MOUTH_W + 0.12)
	yb = T.MOUTH.y + T.MOUTH_SMILE * np.minimum(xr * xr, 1.0)
	e = np.sqrt(xr * xr + ((P[:, 1] - yb) / 0.3) ** 2)
	t = (e - 1.08) / 0.3
	ob = np.where((np.abs(t) < 1.0) & (P[:, 2] < T.MOUTH.z + 0.6), T.ORBIC_H * (1.0 - np.minimum(t * t, 1.0)) ** 2, 0.0)
	up = ob > best
	sec = np.where(up, best, np.maximum(sec, ob))
	best = np.where(up, ob, best)
	bi = np.where(up, -1, bi)
	bq = np.where(up, np.abs(t), bq)
	g = np.where(best > 1e-6, sec / np.maximum(best, 1e-6), 1.0)
	return best, bi, bq, bx, g, e


def sm(e0, e1, x):
	np = _np()
	t = np.clip((x - e0) / (e1 - e0), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


def mix(a, b, t):
	np = _np()
	a = np.asarray(a, dtype=float)
	b = np.asarray(b, dtype=float)
	t = np.asarray(t, dtype=float)
	if t.ndim:
		t = t[:, None]
	return a + (b - a) * t


def body_texels(P, Nr):
	np = _np()
	C, A, U, N, R, H, TO, TE, TD = _muscle_arrays()
	best, bi, q, x, g, e = relief(P)
	n = P.shape[0]
	sw = np.clip(1.0 - q, 0.0, 1.0)
	tone = np.where(bi >= 0, TO[np.maximum(bi, 0)], 0.0)
	col = mix(T.MUSCLE, T.MUSCLE_HI, np.clip(0.2 + 0.7 * sw + tone * 3.0, 0, 1))
	col = mix(col, T.RIDGE, sm(0.6, 0.97, sw) * 0.5)
	col = np.where((bi == -2)[:, None], mix(T.MUSCLE, T.RECESS2, np.full(n, 0.45)), col)
	# the relief lit from above: each swell's upper side lighter, its underside darker
	dlt = 0.03
	b_up = relief(P + np.array([0.0, dlt, 0.0]))[0]
	b_dn = relief(P - np.array([0.0, dlt, 0.0]))[0]
	slope = (b_dn - b_up) / (2 * dlt)
	col = col * np.clip(1.0 + 0.9 * slope, 0.6, 1.3)[:, None]
	# fibres: broad bands across each muscle's own axis, wobbling; finer streaks within
	ui = U[np.maximum(bi, 0)]
	s = np.einsum("ij,ij->i", P, ui)
	s = np.where(bi == -1, e * 0.32, s)
	wob = noise3(P, 5.0, 1.0) * 0.6
	band = 0.5 + 0.5 * np.sin(s * math.tau / 0.05 + wob)
	streak = 0.5 + 0.5 * np.sin(s * math.tau / 0.017 + wob * 2.3 + noise3(P, 13.0, 4.0))
	fib = (0.15 * band + 0.08 * sm(0.75, 1.0, streak)) * (bi != -2)
	col = col * (1.0 - fib)[:, None]
	col = mix(col, T.RIDGE, (band * sm(0.3, 0.9, sw) * 0.18) * (bi >= 0))
	# tendons: pale sheets at the muscles' ends
	te = np.where(bi >= 0, TE[np.maximum(bi, 0)], 0.0)
	td = np.where(bi >= 0, TD[np.maximum(bi, 0)], 0.0)
	tn = te * np.where(td != 0.0, sm(0.45, 0.92, x * td), sm(0.45, 0.95, q))
	cr = sm(0.7, 0.97, g) * (bi != -2)
	tn = tn * (1.0 - cr)
	col = mix(col, T.TENDON, tn * 0.85)
	col = mix(col, T.TENDON2, tn * band * 0.3)
	# the fascia: dark grooves where two muscles meet, a thin pale sheath beside some
	col = mix(col, T.RECESS, cr * 0.9)
	sheath = sm(0.55, 0.7, g) * (1.0 - sm(0.72, 0.8, g)) * (noise3(P, 3.0, 7.0) > 0.2)
	col = mix(col, T.TENDON, sheath * 0.25)
	# the grin's cut, the dark under the jaw
	sd = P - np.array(list(T.SLOT[0]))
	inside = (sd[:, 0] / (T.SLOT[2][0] + 0.05)) ** 2 + (sd[:, 1] / (T.SLOT[2][1] + 0.1)) ** 2 + (sd[:, 2] / (T.SLOT[2][2] + 0.05)) ** 2
	mi = 1.0 - sm(0.7, 1.15, inside)
	col = mix(col, T.CAVITY, mi)
	col = mix(col, T.RECESS2, sm(0.95, 0.3, P[:, 1]) * 0.5)
	col = col * (1.0 + 0.08 * noise3(P, 2.0, 3.0))[:, None]
	wet = np.clip(0.15 + 0.6 * tn + 0.5 * mi + 0.25 * (band > 0.85) * sw, 0, 1)
	return np.clip(col, 0, 1), wet


def limb_texels(P, col, fib, ten, fs, wet, Nr):
	np = _np()
	wob = noise3(P, 6.0, 2.0) * 0.7
	band = 0.5 + 0.5 * np.sin(fib * math.tau / 0.04 + wob)
	streak = 0.5 + 0.5 * np.sin(fib * math.tau / 0.014 + wob * 2.0)
	k = (0.16 * band + 0.08 * sm(0.75, 1.0, streak)) * fs
	c = col * (1.0 - k)[:, None]
	c = mix(c, T.TENDON2, ten * band * 0.25)
	c = c * np.clip(0.88 + 0.22 * Nr[:, 1], 0.7, 1.15)[:, None]
	c = c * (1.0 + 0.07 * noise3(P, 3.0, 5.0))[:, None]
	return np.clip(c, 0, 1), wet


def bake_texture(m, size=TEX, path=None, body_fn=None, texel_fn=None, name="tank_v2_albedo"):
	"""Rasterise every triangle into the UV sheet, colour each texel from its 3D point (body_fn for
	the body's, default body_texels), pad the islands. RGBA: sRGB albedo, a = wetness.
	texel_fn(kind, P, N, colour, {fib, ten, fs, wet}) -> (rgb, wet): another model's texels, every
	one of them (the Laser-class: tools/blender/laser_v2.py)."""
	np = _np()
	body_fn = body_fn or body_texels
	nrm = vertex_normals(m)
	img = np.zeros((size, size, 4))
	filled = np.zeros((size, size), bool)
	pix, Ps, Ns, Cs, Fb, Te, Fs, We, Kd, Rw = [], [], [], [], [], [], [], [], [], []
	P0 = np.array([list(q) for q in m.p])
	N0 = np.array([list(q) for q in nrm])
	C0 = np.array(m.col)
	att = {k: np.array(m.att[k]) for k in ("fib", "ten", "fs", "wet", "kind", "rigw")}
	for fi, f in enumerate(m.f):
		uv = np.array([[m.uv[fi][j].x * size - 0.5, m.uv[fi][j].y * size - 0.5] for j in range(3)])
		x0, y0 = (np.floor(uv.min(0)).astype(int) - 1)
		x1, y1 = (np.ceil(uv.max(0)).astype(int) + 1)
		x0, y0, x1, y1 = max(x0, 0), max(y0, 0), min(x1, size - 1), min(y1, size - 1)
		if x1 < x0 or y1 < y0:
			continue
		gx, gy = np.meshgrid(np.arange(x0, x1 + 1), np.arange(y0, y1 + 1))
		gx = gx.ravel().astype(float)
		gy = gy.ravel().astype(float)
		(ax, ay), (bx, by), (cx, cy) = uv
		den = (by - cy) * (ax - cx) + (cx - bx) * (ay - cy)
		if abs(den) < 1e-12:
			continue
		w0 = ((by - cy) * (gx - cx) + (cx - bx) * (gy - cy)) / den
		w1 = ((cy - ay) * (gx - cx) + (ax - cx) * (gy - cy)) / den
		w2 = 1.0 - w0 - w1
		eps = -0.6 / max(math.sqrt(abs(den)), 1.0)
		ok = (w0 >= eps) & (w1 >= eps) & (w2 >= eps)
		if not ok.any():
			continue
		w = np.clip(np.stack([w0[ok], w1[ok], w2[ok]], 1), 0, None)
		w /= w.sum(1, keepdims=True)
		ids = list(f)
		pix.append(np.stack([gy[ok].astype(int), gx[ok].astype(int)], 1))
		Ps.append(w @ P0[ids])
		Ns.append(w @ N0[ids])
		Cs.append(w @ C0[ids])
		for k, lst in (("fib", Fb), ("ten", Te), ("fs", Fs), ("wet", We), ("rigw", Rw)):
			lst.append(w @ att[k][ids])
		Kd.append(np.full(w.shape[0], att["kind"][ids[0]]))
	pix = np.concatenate(pix)
	P = np.concatenate(Ps)
	Nn = np.concatenate(Ns)
	Nn /= np.maximum(np.linalg.norm(Nn, axis=1, keepdims=True), 1e-6)
	Cc = np.concatenate(Cs)
	Fb, Te, Fs, We, Kd, Rw = (np.concatenate(x) for x in (Fb, Te, Fs, We, Kd, Rw))
	rgb = Cc.copy()
	wet = We.copy()
	if texel_fn is not None:
		rgb, wet = texel_fn(Kd, P, Nn, Cc, {"fib": Fb, "ten": Te, "fs": Fs, "wet": We})
	body = (Kd == 0) & (texel_fn is None)
	if body.any():
		r, wt = body_fn(P[body], Nn[body])
		rgb[body] = r
		wet[body] = wt
	lim = np.isin(Kd, (2, 3, 5, 6, 7, 8, 9)) & (texel_fn is None)
	if lim.any():
		r, wt = limb_texels(P[lim], Cc[lim], Fb[lim], Te[lim], Fs[lim], We[lim], Nn[lim])
		rgb[lim] = r
		wet[lim] = wt
	teeth = (Kd == 1) & (texel_fn is None)
	if teeth.any():
		rgb[teeth] = np.clip(Cc[teeth] * (1.0 + 0.05 * noise3(P[teeth], 20.0, 9.0))[:, None], 0, 1)
	if texel_fn is None:
		# (the GPT tiles over the field: the flesh's pattern and hue at the field's brightness; the enamel's grain on each tooth)
		fl = np.isin(Kd, (0, 2, 3, 5, 6, 7, 8))
		if fl.any():
			tl = fibre_tile("flesh", P[fl], Nn[fl], Kd[fl], Fb[fl], Rw[fl])
			if tl is not None:
				tm = _lum(tl.reshape(-1, 3)).mean()
				shade = (_lum(rgb[fl]) / max(float(_lum(np.array([[0.56, 0.145, 0.155]]))[0]), 1e-3))[:, None]
				k = TILES["flesh"][2]
				rgb[fl] = np.clip(rgb[fl] * (1.0 - k) + tl * (shade * _lum(np.array([[0.56, 0.145, 0.155]]))[0] / max(tm, 1e-3)) * k, 0, 1)
		rk = (Kd == 12) & ROCK_TILE
		if rk.any():
			tl = tile_texels("rock", P[rk], Nn[rk])
			if tl is not None:
				# (the tile's fractures and gunmetal at the facets' own light and dark, a little of their ochre cracks kept)
				g = (_lum(rgb[rk]) / max(float(_lum(tl).mean()), 1e-3))[:, None]
				k = TILES["rock"][2]
				rgb[rk] = np.clip(rgb[rk] * (1.0 - k) + tl * np.clip(g, 0.6, 1.8) * 1.15 * k, 0, 1)
		pt = Kd == 4
		if pt.any():
			tl = tile_texels("pit", P[pt], Nn[pt])
			if tl is not None:
				rgb[pt] = np.clip(Cc[pt] * (tl / np.maximum(tl.mean(0, keepdims=True), 1e-3)), 0, 1)  # (very black, the Developer 2026-11-13: the membrane only a grain in the crater's own colours)
		hf = (Kd == 8)
		if hf.any():
			hw = np.clip((0.09 - _lum(Cc[hf])) / 0.05, 0.0, 1.0)  # (the hoof: the leg's near-black end, faded in up its dark band)
			if (hw > 0).any():
				a = _tile("hoof")
				if a is not None:
					tl = _sample(a, Fb[hf] * 2.2, Rw[hf] * LIMB_M * 0.25, TILES["hoof"][1])
					rgb[hf] = np.clip(rgb[hf] * (1.0 - hw[:, None]) + tl * HOOF_GAIN * hw[:, None], 0, 1)  # (a lighter charcoal, so its ridges and dirt read)
		if teeth.any():
			tl = tile_texels(TEETH_TILE, P[teeth], Nn[teeth])
			if tl is not None:
				if TEETH_TILE == "teeth":
					g = tl / np.maximum(tl.mean(0, keepdims=True), 1e-3)
					rgb[teeth] = np.clip(rgb[teeth] * g, 0, 1)
				else:
					# (its own colour and grime: the tile at each tooth's own brightness - a rotted one stays dark - mostly the tile's)
					k = TILES[TEETH_TILE][2]
					sh = (_lum(rgb[teeth]) / max(float(_lum(tl).mean()), 1e-3))[:, None]
					rgb[teeth] = np.clip(rgb[teeth] * (1.0 - k) + tl * np.clip(sh, 0.15, 1.6) * k, 0, 1)
	img[pix[:, 0], pix[:, 1], :3] = rgb
	img[pix[:, 0], pix[:, 1], 3] = wet
	filled[pix[:, 0], pix[:, 1]] = True
	for _ in range(12):  # (pad the islands outward: mipmaps don't bleed the background in)
		acc = np.zeros_like(img)
		cnt = np.zeros((size, size))
		for dy, dx in ((-1, 0), (1, 0), (0, -1), (0, 1), (-1, -1), (1, 1), (-1, 1), (1, -1)):
			acc += np.roll(np.roll(img, dy, 0), dx, 1) * np.roll(np.roll(filled, dy, 0), dx, 1)[..., None]
			cnt += np.roll(np.roll(filled, dy, 0), dx, 1)
		grow = (~filled) & (cnt > 0)
		img[grow] = acc[grow] / cnt[grow][:, None]
		filled |= grow
	img[~filled] = [0.3, 0.06, 0.06, 0.2]
	im = bpy.data.images.new(name, size, size, alpha=True)
	im.colorspace_settings.name = 'sRGB'
	im.pixels.foreach_set(img.astype(np.float32).ravel())
	im.update()
	if path:
		im.filepath_raw = path
		im.file_format = 'PNG'
		im.save()
	return im


def to_object(name, m, coll=None, material=None):
	me = blender_mesh(name, m)
	ca = me.color_attributes.new("Col", 'FLOAT_COLOR', 'POINT')
	flat = []
	for i in range(len(m.p)):
		c = m.col[i]
		flat += [c[0], c[1], c[2], m.alpha[i]]
	ca.data.foreach_set("color", flat)
	for k in ATTRS:
		a = me.attributes.new(k, 'FLOAT', 'POINT')
		a.data.foreach_set("value", m.att[k])
	for pl in me.polygons:
		pl.use_smooth = True
	me.normals_split_custom_set_from_vertices([tuple(T.BL(n)) for n in vertex_normals(m)])  # (welded across the UV seams)
	ob = bpy.data.objects.new(name, me)
	(coll or bpy.context.scene.collection).objects.link(ob)
	if material:
		ob.data.materials.append(material)
	groups = {}
	for i, bw in enumerate(m.bw):
		for b, w in bw.items():
			if b not in groups:
				groups[b] = ob.vertex_groups.new(name=b)
			groups[b].add([i], w, 'REPLACE')
	return ob


def tex_material(img, name="tank_v2"):
	"""The preview of the game's look: the baked albedo, damp rough flesh, wet (alpha) glossier."""
	m = bpy.data.materials.new(name)
	m.use_nodes = True
	nt = m.node_tree
	for n in list(nt.nodes):
		nt.nodes.remove(n)
	out = nt.nodes.new("ShaderNodeOutputMaterial")
	bs = nt.nodes.new("ShaderNodeBsdfPrincipled")
	tx = nt.nodes.new("ShaderNodeTexImage")
	tx.image = img
	nt.links.new(tx.outputs["Color"], bs.inputs["Base Color"])
	mr = nt.nodes.new("ShaderNodeMapRange")
	mr.inputs["To Min"].default_value = 0.75
	mr.inputs["To Max"].default_value = 0.22
	nt.links.new(tx.outputs["Alpha"], mr.inputs["Value"])
	nt.links.new(mr.outputs["Result"], bs.inputs["Roughness"])
	try:
		bs.inputs["Specular IOR Level"].default_value = 0.45
	except KeyError:
		pass
	nt.links.new(bs.outputs[0], out.inputs[0])
	return m
