"""The TUNNELER (a template big BETA for mods, scripts/big_tunneler.gd): the Carrier-class of the lore, a huge blind worm.

  blender -b --factory-startup --python tools/blender/big_tunneler.py -- [--out assets/beta/tunneler/tunneler.glb] [--render DIR]

Parts, each its own mesh, put together and bent by the game (no skeleton): "segment" (one ring of the body), "head" (the
mouth's ring, the throat and its three rows of teeth), "petal" (one of six jaw plates, its origin on its hinge), "mound" (the
earth thrown up round the hole). Metres at size 1; the body runs along +Y here (-Z in the game, its front).
Vertex colours only (linear), alpha: 1 dry hide, 0 wet flesh (shaders/big_tunneler.gdshader).
"""
import math
import os
import random
import sys

import bpy
from mathutils import Matrix, Vector, noise

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
R = 13.0  # m: the body (BigTunneler.BODY_R)
HINGE_R = 14.2  # (BigTunneler.HINGE)
HINGE_Y = 15.0
SIDES = 24

# (the game's own BETA colours: scripts/beta_meshes.gd, sRGB)
OCHRE = (0.62, 0.46, 0.33)
PINK = (0.56, 0.31, 0.27)
FOLD = (0.27, 0.09, 0.08)
RED = (0.58, 0.16, 0.15)
WET = (0.27, 0.03, 0.04)
THROAT = (0.10, 0.012, 0.02)
GUM = (0.74, 0.42, 0.41)
TOOTH = (0.88, 0.83, 0.70)
ROCK = (0.19, 0.16, 0.14)
ROCK_EDGE = (0.36, 0.31, 0.27)
EARTH = (0.34, 0.27, 0.19)
EARTH2 = (0.23, 0.18, 0.13)


def mix(a, b, k):
	k = max(0.0, min(1.0, k))
	return tuple(a[i] + (b[i] - a[i]) * k for i in range(3))


def lin(c):
	return tuple((x / 12.92) if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4 for x in c)


class M:
	def __init__(self):
		self.v, self.f, self.c = [], [], []

	def vert(self, p, col, wet=1.0):
		self.v.append(tuple(p))
		n = noise.noise(Vector(p) * 0.35) * 0.5 + noise.noise(Vector(p) * 0.09) * 0.7
		self.c.append((*[max(0.0, x * (1.0 + 0.28 * n)) for x in lin(col)], wet))
		return len(self.v) - 1

	def face(self, *i):
		self.f.append(i)

	def obj(self, name, angle=38.0):
		me = bpy.data.meshes.new(name)
		me.from_pydata(self.v, [], self.f)
		me.validate()
		ca = me.color_attributes.new("Col", 'FLOAT_COLOR', 'POINT')
		for i, c in enumerate(self.c):
			ca.data[i].color = c
		me.color_attributes.active_color = ca
		for p in me.polygons:
			p.use_smooth = True
		me.set_sharp_from_angle(angle=math.radians(angle))
		ob = bpy.data.objects.new(name, me)
		bpy.context.collection.objects.link(ob)
		ob.data.materials.append(MAT)
		me.calc_loop_triangles()
		print("TUNNELER %s: %d verts, %d triangles" % (name, len(me.vertices), len(me.loop_triangles)))
		return ob


def lathe(m, prof, wob, inside=False, close=False):
	"""prof: [(y, r, colour, wet)], turned about Y. inside: seen from within."""
	rows = []
	for y, r, col, wet in prof:
		row = []
		for i in range(SIDES):
			a = 2 * math.pi * i / SIDES
			rr = r * wob(a, y)
			row.append(m.vert((math.cos(a) * rr, y, math.sin(a) * rr), col, wet))
		rows.append(row)
	for j in range(len(rows) - 1):
		for i in range(SIDES):
			k = (i + 1) % SIDES
			q = (rows[j][i], rows[j + 1][i], rows[j + 1][k], rows[j][k])
			m.face(*(q if not inside else q[::-1]))
	if close:
		m.face(*(rows[-1] if inside else rows[-1][::-1]))
	return rows


def spike(m, base, tip, w, up, c0, c1, wet=1.0, sides=4):
	b, t = Vector(base), Vector(tip)
	d = (t - b).normalized()
	s = d.cross(Vector(up)).normalized()
	u = s.cross(d)
	ring = [m.vert(b + (s * math.cos(a) + u * math.sin(a) * 0.7) * w, c0, wet) for a in (2 * math.pi * i / sides for i in range(sides))]
	ti = m.vert(t, c1, wet)
	for i in range(sides):
		m.face(ring[i], ring[(i + 1) % sides], ti)


def lumps(a, y):
	return 1.0 + 0.035 * math.cos(6 * a + 0.4) + 0.02 * math.sin(11 * a + y)


def scute(m, a, y, w, ln, h, rnd):
	"""A dark rock plate lying on the hide, its edge raised to the front (the Grappler-class's rock)."""
	out = Vector((math.cos(a), 0, math.sin(a)))
	sd = Vector((-math.sin(a), 0, math.cos(a)))
	o = out * (R * 0.99)
	j = lambda k: rnd.uniform(-k, k)
	b = [m.vert(o + sd * (w * sx) + Vector((0, y + ln * sy, 0)) - out * 0.8, ROCK) for sx, sy in ((-1, -0.8 + j(0.2)), (1, -0.8 + j(0.2)), (1.1, 0.5 + j(0.2)), (-1.1, 0.5 + j(0.2)))]
	t = [m.vert(o + sd * (w * sx) + Vector((0, y + ln * sy, 0)) + out * hh, ROCK_EDGE if hh > h * 0.6 else ROCK) for sx, sy, hh in ((-0.35, -0.3, h * 0.5), (0.35, -0.3, h * 0.5), (0.3 + j(0.2), 1.0 + j(0.2), h + j(0.5)), (-0.3 + j(0.2), 1.0 + j(0.2), h + j(0.5)))]
	m.face(*t)
	for i in range(4):
		k = (i + 1) % 4
		m.face(b[i], b[k], t[k], t[i])


def segment():
	m = M()
	rnd = random.Random(5)
	prof = [(-8.5, R * 0.80, WET, 0.2), (-6.0, R * 0.90, FOLD, 0.5), (-3.5, R * 0.99, PINK, 1), (0.5, R * 1.04, OCHRE, 1), (3.6, R * 1.05, OCHRE, 1),
		(5.2, R * 1.0, PINK, 1), (5.6, R * 0.90, FOLD, 0.4)]
	lathe(m, prof, lumps)
	for i in range(12):
		a = 2 * math.pi * (i + 0.5) / 12 + rnd.uniform(-0.06, 0.06)
		scute(m, a, 1.0 + rnd.uniform(-0.6, 0.6), rnd.uniform(1.4, 3.0), rnd.uniform(2.8, 4.6), rnd.uniform(1.6, 3.6), rnd)
	return m.obj("segment")


def head():
	m = M()
	rnd = random.Random(9)
	lathe(m, [(-9.0, R * 0.80, WET, 0.2), (-6.0, R * 0.92, FOLD, 0.5), (-2.0, R * 1.02, PINK, 1), (4.0, R * 1.08, OCHRE, 1), (6.0, R * 1.02, FOLD, 0.6), (8.0, R * 1.09, PINK, 1),
		(12.5, R * 1.12, mix(PINK, FOLD, 0.4), 0.8), (15.0, R * 1.09, GUM, 0.2), (15.6, R * 1.0, GUM, 0.1), (14.6, R * 0.92, WET, 0)], lumps)
	# the throat, seen from within: ringed, darker the deeper
	pr = []
	for i in range(9):
		k = i / 8.0
		pr.append((14.6 - 30.0 * k, R * (0.92 - 0.12 * k - (0.07 if i % 2 else 0.0)), mix(RED if i % 2 else WET, THROAT, k * 1.15), 0.0))
	lathe(m, pr, lumps)
	# (its far end shut, near black)
	c = m.vert((0, -17.0, 0), THROAT, 0.0)
	n = len(m.v) - 1 - SIDES
	for i in range(SIDES):
		m.face(n + i, c, n + (i + 1) % SIDES)
	# three rows of inner teeth, pointing in and a little back down the throat
	for ry, n_t, ln, w in ((13.6, 22, 4.4, 0.95), (8.6, 18, 4.0, 0.95), (3.4, 14, 3.6, 0.95)):
		for i in range(n_t):
			a = 2 * math.pi * (i + (0.5 if n_t == 18 else 0.0)) / n_t
			o = Vector((math.cos(a), 0, math.sin(a)))
			l2 = ln * rnd.uniform(0.75, 1.15)
			spike(m, o * (R * 0.90) + Vector((0, ry, 0)), o * (R * 0.90 - l2) + Vector((0, ry - 0.8, 0)), w, (0, 1, 0), GUM, TOOTH, 0.4)
	for i in range(10):
		a = 2 * math.pi * (i + 0.5) / 10
		scute(m, a, 0.5, rnd.uniform(2.0, 3.0), rnd.uniform(3.2, 4.2), rnd.uniform(1.6, 2.6), rnd)
	return m.obj("head")


def petal():
	"""Shut, it runs from its hinge (the origin) forward and in to the middle. Seen: out = +Z here."""
	m = M()
	tip = Vector((0, 11.0, -HINGE_R + 0.3))
	w0 = HINGE_R * math.tan(math.pi / 6) * 0.99
	outn = Vector((0, HINGE_R, 11.0)).normalized()
	rows_o, rows_i = [], []
	n = 5
	for j in range(n):
		k = j / n
		c = tip * k
		w = w0 * (1 - k) ** 0.9
		bulge = 3.0 * math.sin(math.pi * min(1.0, k * 0.85 + 0.12))
		ro, ri = [], []
		for i in range(5):
			s = -1 + i * 0.5
			b = bulge * (1 - s * s) + 0.5
			p = c + Vector((w * s, 0, 0)) + outn * b
			ro.append(m.vert(p, mix(mix(OCHRE, PINK, k), ROCK, 0.75 if abs(s) < 0.1 else (0.35 if abs(s) == 1 else 0.0)), 1))
			ri.append(m.vert(c + Vector((w * s, 0, 0)) * 0.98 + outn * (b * 0.5 - 0.9), mix(RED, WET, k + (0.4 if i % 2 else 0)), 0))
		rows_o.append(ro)
		rows_i.append(ri)
	to = m.vert(tip + outn * 0.4, ROCK, 1)
	ti = m.vert(tip - outn * 0.5, WET, 0)
	for j in range(n - 1):
		for i in range(4):
			m.face(rows_o[j][i], rows_o[j][i + 1], rows_o[j + 1][i + 1], rows_o[j + 1][i])
			m.face(rows_i[j][i], rows_i[j + 1][i], rows_i[j + 1][i + 1], rows_i[j][i + 1])
		m.face(rows_o[j][0], rows_o[j + 1][0], rows_i[j + 1][0], rows_i[j][0])
		m.face(rows_o[j][4], rows_i[j][4], rows_i[j + 1][4], rows_o[j + 1][4])
	for i in range(4):
		m.face(rows_o[-1][i], rows_o[-1][i + 1], to)
		m.face(rows_i[-1][i], ti, rows_i[-1][i + 1])
		m.face(rows_o[0][i], rows_i[0][i], rows_i[0][i + 1], rows_o[0][i + 1])
	m.face(rows_o[-1][0], to, ti, rows_i[-1][0])
	m.face(rows_o[-1][4], rows_i[-1][4], ti, to)
	# teeth down its inner face, by both edges
	for j in range(1, 5):
		k = j / 5.4
		for s in (-0.72, 0.72):
			c = tip * k + Vector((w0 * (1 - k) ** 0.9 * s, 0, 0)) - outn * 0.5
			spike(m, c, c - outn * (3.6 - 2.0 * k), 0.8, (0, 1, 0), GUM, TOOTH, 0.4)
	return m.obj("petal")


def mound():
	m = M()
	rnd = random.Random(3)
	n = 30
	rows = []
	for r, z in ((10.5, -9.0), (12.5, 2.2), (16.0, 4.6), (21.0, 2.2), (29.0, -4.5)):
		row = []
		for i in range(n):
			a = 2 * math.pi * i / n
			j = rnd.uniform(-1, 1)
			rr = r * (1 + 0.07 * j)
			row.append(m.vert((math.cos(a) * rr, math.sin(a) * rr, z + (rnd.uniform(-1.6, 1.8) if z > 0 else 0)), mix(EARTH, EARTH2, rnd.random())))
		rows.append(row)
	for j in range(len(rows) - 1):
		for i in range(n):
			k = (i + 1) % n
			m.face(rows[j][i], rows[j + 1][i], rows[j + 1][k], rows[j][k])
	for i in range(16):  # slabs of it standing on edge
		a = rnd.uniform(0, 6.283)
		r = rnd.uniform(14, 22)
		b = Vector((math.cos(a) * r, math.sin(a) * r, 0.5))
		spike(m, b, b + Vector((math.cos(a) * rnd.uniform(1, 5), math.sin(a) * rnd.uniform(1, 5), rnd.uniform(5, 9))), rnd.uniform(1.6, 3.2), (math.cos(a), math.sin(a), 0.1), EARTH2, EARTH, 1.0)
	return m.obj("mound", 20.0)


def arg(name, d):
	av = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
	return av[av.index(name) + 1] if name in av else d


def material():
	mt = bpy.data.materials.new("tunneler")
	mt.use_nodes = True
	nt = mt.node_tree
	b = nt.nodes["Principled BSDF"]
	a = nt.nodes.new("ShaderNodeVertexColor")
	a.layer_name = "Col"
	nt.links.new(a.outputs["Color"], b.inputs["Base Color"])
	b.inputs["Roughness"].default_value = 0.6
	return mt


bpy.ops.wm.read_factory_settings(use_empty=True)
MAT = material()
seg, hd, pt, md = segment(), head(), petal(), mound()
out = os.path.join(ROOT, arg("--out", "assets/beta/tunneler/tunneler.glb"))
os.makedirs(os.path.dirname(out), exist_ok=True)
bpy.ops.object.select_all(action='SELECT')
bpy.ops.export_scene.gltf(filepath=out, export_format='GLB', use_selection=True, export_yup=True, export_apply=True,
	export_animations=False, export_vertex_color='ACTIVE', export_all_vertex_colors=False)
print("TUNNELER exported", out)

rd = arg("--render", "")
if rd:
	os.makedirs(rd, exist_ok=True)
	pts = [Matrix.Rotation(math.pi / 3 * i, 4, 'Y') @ Matrix.Translation((0, HINGE_Y, HINGE_R)) for i in range(6)]
	base = Matrix.Translation((0, 0, 0))
	for i, mt in enumerate(pts):
		q = pt.copy()
		bpy.context.collection.objects.link(q)
		q.matrix_world = base @ mt @ Matrix.Rotation(1.75, 4, 'X')
		s = pt.copy()
		bpy.context.collection.objects.link(s)
		s.matrix_world = Matrix.Translation((60, 0, 0)) @ mt
	h2 = hd.copy()
	bpy.context.collection.objects.link(h2)
	h2.location = (60, 0, 0)
	for x in (0, 60):
		for i in range(1, 5):
			q = seg.copy()
			bpy.context.collection.objects.link(q)
			q.location = (x, -4 - 11 * i, 0)
	pt.hide_render = seg.hide_render = True
	md.location = (-55, 0, -10)
	cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
	bpy.context.collection.objects.link(cam)
	cam.data.lens = 38
	cam.location = (55, 125, 40)
	cam.rotation_euler = (Vector((15, 0, 0)) - cam.location).to_track_quat('-Z', 'Y').to_euler()
	cam.data.clip_end = 1000
	sc = bpy.context.scene
	sc.camera = cam
	sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", 'SUN'))
	sun.data.energy = 4
	sun.rotation_euler = (0.7, 0.2, 2.6)
	bpy.context.collection.objects.link(sun)
	w = bpy.data.worlds.new("w")
	sc.world = w
	w.use_nodes = True
	w.node_tree.nodes["Background"].inputs[0].default_value = (0.35, 0.38, 0.42, 1)
	sc.render.resolution_x, sc.render.resolution_y = 1280, 720
	sc.view_settings.view_transform = 'Standard'
	for e in ('BLENDER_EEVEE', 'BLENDER_EEVEE_NEXT', 'CYCLES'):
		try:
			sc.render.engine = e
			break
		except TypeError:
			pass
	sc.render.filepath = os.path.join(rd, "tunneler_parts.png")
	bpy.ops.render.render(write_still=True)
