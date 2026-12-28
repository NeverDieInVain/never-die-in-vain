"""THE SEAWALL's industrial zones (the Developer 2026-11-04: "add in some more generic industrial areas, junkyards,
concreted areas with warehouses etc, factories"): the low-poly kit scripts/industry.gd draws, one MultiMesh per part.
The box buildings (halls, warehouses, sheds) are Props.add_building's breakables; this is everything else.

  "/c/Program Files/Blender Foundation/Blender 5.2/blender.exe" -b --factory-startup --python tools/blender/industry_kit.py

  -> assets/industry/<part>.glb (no materials: industry.gd gives each its skin, assets/industry/tex_<skin>.png, made by
     tools/blender/industry_tex.py; vertex colours tint some parts: the car stacks' paint, the pipes')

Parts (metres; base at the origin, Blender X = Godot x, Blender -Y = Godot z):
  stack       concrete smokestack, 45 m, red / white bands                              skin stack
  tank        storage tank 22 m across, 14 m high, cone roof, a stair up the side       skin tank
  container   one 40 ft container, 12.2 x 2.44 x 2.59 (tinted per instance)             skin container
  scrap_heap  a mound of scrap ~22 m across, 6 m high, beams sticking out               skin scrap
  car_stack   five crushed cars, each its own paint (vertex colours)                    skin car
  car_wreck   a wrecked car on its rims (tinted per instance)                           skin car
  gantry      rubber-tyred gantry crane, 26 m span (Y), 22 m high                       skin crane
  jib_crane   a scrapyard material handler with its grab                                skin crane
  pipe_rack   24 m of pipe rack along X: three portal frames, six pipes (tiles end to end)  skin steel
  fence       one 10 m corrugated sheet panel, 2.6 m high                               skin fence
  bund        one 10 m concrete bund wall, 1.6 m high                                   skin concrete
  wire_fence  one 10 m chain-link panel, 2.4 m, posts, a barbed-wire outrigger leaning +y  skin wire
  block_wall  one 10 m block wall, 2.2 m, piers and coping                                 skin concrete
  wire_top    the barbed-wire outrigger for a block wall's top (placed 2.3 m up), +y        skin wire
  truck       a tractor unit and a flatbed trailer (a container goes on it)             skin car
"""
import math
import os
import random

import bmesh
import bpy

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "assets", "industry")


class Mesh:
	def __init__(self):
		self.v = []
		self.f = []  # (indices, uvs, colour)

	def quad(self, pts, uvs, colr=(1, 1, 1, 1)):
		i0 = len(self.v)
		self.v += [tuple(p) for p in pts]
		self.f.append((tuple(range(i0, i0 + len(pts))), list(uvs), colr))

	def box(self, c, s, yaw=0.0, uv=None, colr=(1, 1, 1, 1), tilt=0.0):
		"""A box centred at c, size s, turned yaw round Z (and tilted round its own Y first). uv(n, p) -> (u, v), with n
		the face's local axis ('x+', 'x-', 'y+', ...) and p the corner in the box's local frame (centred)."""
		hx, hy, hz = s[0] / 2, s[1] / 2, s[2] / 2
		ca, sa = math.cos(yaw), math.sin(yaw)
		ct, st = math.cos(tilt), math.sin(tilt)

		def w(p):
			x, y, z = p
			x, z = x * ct + z * st, -x * st + z * ct
			return (c[0] + x * ca - y * sa, c[1] + x * sa + y * ca, c[2] + z)

		faces = {
			"z+": [(-hx, -hy, hz), (hx, -hy, hz), (hx, hy, hz), (-hx, hy, hz)],
			"z-": [(-hx, hy, -hz), (hx, hy, -hz), (hx, -hy, -hz), (-hx, -hy, -hz)],
			"x+": [(hx, -hy, -hz), (hx, hy, -hz), (hx, hy, hz), (hx, -hy, hz)],
			"x-": [(-hx, hy, -hz), (-hx, -hy, -hz), (-hx, -hy, hz), (-hx, hy, hz)],
			"y+": [(hx, hy, -hz), (-hx, hy, -hz), (-hx, hy, hz), (hx, hy, hz)],
			"y-": [(-hx, -hy, -hz), (hx, -hy, -hz), (hx, -hy, hz), (-hx, -hy, hz)],
		}
		for n, ps in faces.items():
			if uv is None:
				uvs = [metric(n, p, 4.0) for p in ps]
			else:
				uvs = [uv(n, p) for p in ps]
			self.quad([w(p) for p in ps], uvs, colr)

	def tube(self, r0, r1, z0, z1, segs, u_rep=1.0, v0=0.0, v1=1.0, colr=(1, 1, 1, 1), c=(0, 0, 0), axis="z", ang0=0.0):
		for i in range(segs):
			a0 = ang0 + 2 * math.pi * i / segs
			a1 = ang0 + 2 * math.pi * (i + 1) / segs
			u0, u1 = u_rep * i / segs, u_rep * (i + 1) / segs
			ps = [(r0, a0, z0), (r0, a1, z0), (r1, a1, z1), (r1, a0, z1)]
			pts = []
			for r, a, z in ps:
				if axis == "z":
					pts.append((c[0] + r * math.cos(a), c[1] + r * math.sin(a), c[2] + z))
				else:  # along X
					pts.append((c[0] + z, c[1] + r * math.cos(a), c[2] + r * math.sin(a)))
			self.quad(pts, [(u0, v0), (u1, v0), (u1, v1), (u0, v1)], colr)

	def build(self, name):
		me = bpy.data.meshes.new(name)
		me.from_pydata(self.v, [], [f[0] for f in self.f])
		me.update()
		uvl = me.uv_layers.new(name="UVMap")
		ca = me.color_attributes.new(name="Col", type="BYTE_COLOR", domain="CORNER")
		li = 0
		for pi, poly in enumerate(me.polygons):
			_, uvs, colr = self.f[pi]
			for k, l in enumerate(poly.loop_indices):
				uvl.data[l].uv = uvs[k]
				ca.data[l].color = colr
		me.color_attributes.active_color = ca
		me.validate()
		ob = bpy.data.objects.new(name, me)
		bpy.context.scene.collection.objects.link(ob)
		return ob, len([t for f in self.f for t in range(len(f[0]) - 2)])


def metric(n, p, scale):
	"""Planar UVs in metres / scale, by the face's axis."""
	x, y, z = p
	if n[0] == "z":
		return (x / scale, y / scale)
	if n[0] == "x":
		return (y / scale, z / scale)
	return (x / scale, z / scale)


def m_world(scale, off=(0, 0, 0)):
	return lambda n, p: metric(n, (p[0] + off[0], p[1] + off[1], p[2] + off[2]), scale)


# --- the parts ----------------------------------------------------------------------------------------------

def stack():
	m = Mesh()
	m.tube(2.6, 1.7, 0.0, 45.0, 12, 2.0, 0.0, 1.0)
	# the lip: a short collar out and back in, and the dark mouth
	m.tube(1.95, 1.7, 45.0, 45.0, 12, 2.0, 0.99, 0.995)
	m.tube(1.95, 1.95, 44.2, 45.0, 12, 2.0, 0.97, 0.99)
	m.tube(1.5, 0.0, 44.6, 44.6, 12, 2.0, 0.999, 0.999)
	# the plinth
	m.box((0, 0, 0.9), (7.0, 7.0, 2.2), uv=lambda n, p: (p[0] / 16 + 0.5 + (p[1] / 16 if n[0] == "z" else 0), (p[2] + 1.1) / 45.0))
	return m


def tank():
	m = Mesh()
	R, H = 11.0, 14.0
	m.tube(R, R, 0.0, H, 16, 1.0, 0.0, 0.78)
	# the cone roof (v 0.78 rim .. 1 apex), slightly overhanging
	m.tube(R + 0.2, 0.0, H, H + 1.8, 16, 1.0, 0.8, 1.0)
	# a stair winding up a quarter of the shell: tilted flights on the outside
	steps = 6
	for i in range(steps):
		a = math.radians(200 + i * 14)
		r = R + 0.7
		zc = H * (i + 0.5) / steps
		m.box((r * math.cos(a), r * math.sin(a), zc), (3.2, 1.0, 0.25), yaw=a + math.pi / 2, tilt=math.atan2(H / steps, 2.7),
			uv=lambda n, p: (p[0] / 8 + 0.3, 0.86 + p[1] / 20))
	# the top landing's handrail
	m.box((R * math.cos(math.radians(290)), R * math.sin(math.radians(290)), H + 0.7), (4.0, 0.12, 1.1), yaw=math.radians(290) + math.pi / 2,
		uv=lambda n, p: (p[0] / 8, 0.9))
	return m


def container():
	m = Mesh()
	L, W, H = 12.19, 2.44, 2.59

	def uv(n, p):
		x, y, z = p
		if n[0] == "y":
			return (x / L + 0.5, (z / H + 0.5) * 0.5)
		if n[0] == "x":
			return (y / W + 0.5, 0.5 + (z / H + 0.5) * 0.25)
		return (x / L + 0.5, 0.75 + (y / W + 0.5) * 0.25)

	m.box((0, 0, H / 2), (L, W, H), uv=uv)
	return m


def scrap_heap():
	rnd = random.Random(31)
	m = Mesh()
	R, PEAK = 11.0, 6.0
	rings = [0.0, 0.35, 0.7, 1.0]
	segs = 12
	hts = {}
	for ri, rf in enumerate(rings):
		for s in range(segs):
			a = 2 * math.pi * s / segs + (0.13 if ri % 2 else 0)
			rr = R * rf * (0.85 + 0.3 * rnd.random()) if ri < 3 else R * (0.9 + 0.2 * rnd.random())
			h = 0.0 if ri == 3 else PEAK * (1 - rf ** 1.6) * (0.75 + 0.5 * rnd.random())
			hts[(ri, s)] = (rr * math.cos(a), rr * math.sin(a), h)
	for ri in range(len(rings) - 1):
		for s in range(segs):
			s1 = (s + 1) % segs
			if ri == 0:
				ps = [hts[(0, 0)], hts[(1, s)], hts[(1, s1)]]
				ps = [(0, 0, PEAK)] + ps[1:]
			else:
				ps = [hts[(ri, s)], hts[(ri + 1, s)], hts[(ri + 1, s1)], hts[(ri, s1)]]
			uvs = [(p[0] / 7.0, (p[1] + p[2]) / 7.0) for p in ps]
			m.quad(ps, uvs)
	# girders and sheets sticking out of it
	for i in range(5):
		a = rnd.random() * 2 * math.pi
		r = R * rnd.uniform(0.25, 0.55)
		m.box((r * math.cos(a), r * math.sin(a), PEAK * rnd.uniform(0.35, 0.6)), (rnd.uniform(5, 9), rnd.uniform(0.3, 1.6), rnd.uniform(0.25, 0.5)),
			yaw=rnd.random() * math.pi, tilt=rnd.uniform(-0.6, 0.6), uv=m_world(5.0))
	return m


CAR_PAINT = [(0.80, 0.80, 0.78, 1), (0.28, 0.40, 0.62, 1), (0.66, 0.16, 0.13, 1), (0.30, 0.30, 0.32, 1), (0.60, 0.62, 0.62, 1),
	(0.30, 0.46, 0.30, 1), (0.78, 0.66, 0.36, 1), (0.20, 0.24, 0.40, 1)]


def _car_uv(n, p, L=4.2):
	if n[0] == "z":
		# the top: crumpled roof paint (the glass band is only on the sides); the underside rust
		return (p[0] / L + 0.5, 0.08 + (p[1] / 2.0 + 0.5) * 0.3 if n == "z+" else 0.8 + (p[1] / 2.0 + 0.5) * 0.15)
	if n[0] == "y":
		return (p[0] / L + 0.5, (p[2] / 1.0 + 0.5) * 0.5)
	return (p[1] / 2.0 + 0.5, 0.05 + (p[2] + 0.5) * 0.4)  # (the ends: paint, the bumper and the boot lid)


def car_stack():
	rnd = random.Random(32)
	m = Mesh()
	z = 0.0
	paints = rnd.sample(CAR_PAINT, 5)  # (five different cars)
	for i in range(5):
		t = rnd.uniform(0.45, 0.65)
		m.box((rnd.uniform(-0.3, 0.3), rnd.uniform(-0.15, 0.15), z + t / 2), (rnd.uniform(3.9, 4.5), rnd.uniform(1.7, 1.9), t),
			yaw=rnd.uniform(-0.12, 0.12), colr=paints[i], uv=lambda n, p, t=t: _car_uv(n, (p[0], p[1], p[2] / t * 0.9)))
		z += t
	return m


def car_wreck():
	m = Mesh()
	m.box((0, 0, 0.55), (4.3, 1.75, 0.75), uv=lambda n, p: _car_uv(n, (p[0], p[1], p[2] / 0.75)))
	# the crushed cabin: lower and pushed back
	m.box((-0.3, 0, 1.15), (2.1, 1.55, 0.5), uv=lambda n, p: (p[0] / 4.2 + 0.5, 0.5 + (p[2] + 0.25) * 0.22) if n[0] != "z" else (p[0] / 4.2 + 0.5, 0.15 + (p[1] / 1.6 + 0.5) * 0.25))
	# rims / tyres
	for x in (-1.35, 1.35):
		m.box((x, 0, 0.25), (0.7, 1.85, 0.5), uv=lambda n, p: (p[0] + 0.5, 0.66), colr=(0.5, 0.5, 0.5, 1))
	return m


def gantry():
	m = Mesh()
	SPAN, LEGX, H = 13.0, 6.5, 22.0
	uv = m_world(6.0)
	for y in (-SPAN, SPAN):
		for x in (-LEGX, LEGX):
			m.box((x, y, H / 2), (1.3, 1.3, H), uv=uv)
		# the sill beam with its wheel bogies
		m.box((0, y, 1.6), (LEGX * 2 + 3.0, 1.6, 1.2), uv=uv)
		for x in (-LEGX, LEGX):
			m.box((x, y, 0.6), (3.0, 1.2, 1.2), uv=uv, colr=(0.35, 0.35, 0.35, 1))
		# the top cross-beam
		m.box((0, y, H - 0.8), (LEGX * 2 + 1.3, 1.6, 1.6), uv=uv)
	# the two girders across the span
	for x in (-2.0, 2.0):
		m.box((x, 0, H + 0.9), (1.0, SPAN * 2 + 2.0, 1.8), uv=uv)
	# the trolley and its hanging cab, the spreader beam below
	m.box((0, 3.0, H + 2.4), (5.6, 4.0, 1.6), uv=uv)
	m.box((2.6, 3.0, H - 2.2), (1.8, 2.2, 2.4), uv=uv, colr=(0.85, 0.85, 0.85, 1))
	m.box((0, 3.0, 9.0), (6.5, 1.0, 0.6), uv=uv, colr=(0.6, 0.6, 0.6, 1))
	m.box((0, 3.0, 15.5), (0.15, 0.15, 13.0), uv=uv, colr=(0.3, 0.3, 0.3, 1))
	return m


def jib_crane():
	m = Mesh()
	uv = m_world(4.0)
	dark = (0.4, 0.4, 0.4, 1)
	for y in (-1.6, 1.6):
		m.box((0, y, 0.6), (5.5, 1.0, 1.2), uv=uv, colr=dark)
	m.box((0, 0, 1.5), (3.0, 3.0, 0.8), uv=uv, colr=dark)
	m.box((-1.0, 0, 3.0), (5.0, 3.4, 2.4), uv=uv)
	m.box((1.6, 1.1, 5.4), (1.8, 1.4, 2.4), uv=uv, colr=(0.9, 0.9, 0.9, 1))  # the raised cab
	# the boom up at ~48 degrees, 14 m, then the stick down, then the grab
	bl, ba = 14.0, math.radians(48)
	bx, bz = 0.8, 4.0
	ex, ez = bx + bl * math.cos(ba), bz + bl * math.sin(ba)
	m.box(((bx + ex) / 2, -0.6, (bz + ez) / 2), (bl, 0.9, 1.0), uv=uv, tilt=-ba)
	sl = 8.0
	m.box((ex + 0.6, -0.6, ez - sl / 2), (0.7, 0.7, sl), uv=uv)
	m.box((ex + 0.6, -0.6, ez - sl - 0.8), (2.2, 2.2, 1.6), uv=uv, colr=dark)
	return m


def pipe_rack():
	m = Mesh()
	uv = m_world(4.0)
	L = 24.0
	for x in (-8.0, 0.0, 8.0):
		for y in (-3.0, 3.0):
			m.box((x, y, 3.5), (0.45, 0.45, 7.0), uv=uv)
		m.box((x, 0, 6.8), (0.5, 7.0, 0.5), uv=uv)
		m.box((x, 0, 3.8), (0.4, 6.6, 0.4), uv=uv)
	pipes = [(-2.4, 0.45, 7.05, (0.85, 0.85, 0.82, 1)), (-1.1, 0.7, 7.05, (0.95, 0.80, 0.30, 1)), (0.6, 0.55, 7.05, (0.55, 0.62, 0.52, 1)),
		(2.1, 0.9, 7.05, (0.80, 0.80, 0.80, 1)), (-1.5, 0.4, 4.0, (0.70, 0.50, 0.40, 1)), (1.2, 0.5, 4.0, (0.75, 0.75, 0.75, 1))]
	for y, d, z, colr in pipes:
		r = d / 2
		m.tube(r, r, -L / 2, L / 2, 6, 1.0, 0.0, L / 4.0, colr=colr, c=(0, y, z + r), axis="x")
	return m


def fence():
	m = Mesh()
	m.box((0, 0, 1.3), (10.0, 0.08, 2.6), uv=lambda n, p: (p[0] / 10 * 2.0 if n[0] != "x" else 0.0, (p[2] / 2.6 + 0.5)))
	return m


def bund():
	m = Mesh()
	m.box((0, 0, 0.8), (10.0, 0.5, 1.6), uv=m_world(5.0))
	return m


# (the wire skin's bands, as image fractions from the top: Blender's v is 1 - that)
def _wb(t):
	return 1.0 - t


SOLID = lambda n, p: (p[0] * 0.5, _wb(0.04))


def _outrigger(m, z0, lean=0.42):
	"""Two slanted arms (at the panel's posts, x -5 and 0) and the barbed strands between them, leaning out to +y."""
	for x in (-5.0, 0.0):
		m.quad([(x - 0.03, 0, z0), (x + 0.03, 0, z0), (x + 0.03, lean, z0 + lean), (x - 0.03, lean, z0 + lean)], [(0, _wb(0.02)), (0.1, _wb(0.02)), (0.1, _wb(0.06)), (0, _wb(0.06))])
	m.quad([(-5, 0, z0), (5, 0, z0), (5, lean, z0 + lean), (-5, lean, z0 + lean)], [(-2.5, _wb(0.40)), (2.5, _wb(0.40)), (2.5, _wb(0.10)), (-2.5, _wb(0.10))])


def wire_fence():
	m = Mesh()
	for x in (-5.0, 0.0):
		m.box((x, 0, 1.4), (0.08, 0.08, 2.8), uv=SOLID)
	m.box((0, 0, 2.4), (10.0, 0.05, 0.05), uv=SOLID)
	m.box((0, 0, 0.08), (10.0, 0.04, 0.04), uv=SOLID)
	m.quad([(-5, 0, 0.05), (5, 0, 0.05), (5, 0, 2.4), (-5, 0, 2.4)], [(-1.25, _wb(1.0)), (1.25, _wb(1.0)), (1.25, _wb(0.42)), (-1.25, _wb(0.42))])
	_outrigger(m, 2.75)
	return m


def block_wall():
	m = Mesh()
	m.box((0, 0, 1.1), (10.0, 0.24, 2.2), uv=m_world(2.5))
	for x in (-5.0, 0.0):
		m.box((x, 0, 1.2), (0.45, 0.4, 2.4), uv=m_world(2.5))
	m.box((0, 0, 2.25), (10.0, 0.32, 0.1), uv=m_world(2.5), colr=(0.85, 0.85, 0.85, 1))
	return m


def wire_top():
	m = Mesh()
	_outrigger(m, 0.0, 0.45)
	return m


def truck():
	m = Mesh()
	dark = (0.32, 0.32, 0.32, 1)
	# the cab (front at +X), paint from the instance colour
	m.box((6.6, 0, 2.3), (2.3, 2.45, 2.8), uv=lambda n, p: (p[1] / 2.5 + 0.5, (p[2] / 2.8 + 0.5) * 0.48) if n != "x+" else (p[1] / 2.5 + 0.5, 0.5 + (p[2] / 2.8 + 0.5) * 0.12))
	m.box((6.6, 0, 0.75), (2.4, 2.3, 0.7), uv=lambda n, p: (p[0] / 3, 0.66), colr=dark)
	# the trailer's flatbed and the wheels
	m.box((-0.8, 0, 1.25), (12.6, 2.45, 0.35), uv=lambda n, p: (p[0] / 6, 0.85), colr=dark)
	for x in (-5.6, -4.3, 4.6):
		m.box((x, 0, 0.5), (1.0, 2.5, 1.0), uv=lambda n, p: (p[0] + 0.5, 0.68), colr=(0.5, 0.5, 0.5, 1))
	return m


PARTS = {
	"stack": stack, "tank": tank, "container": container, "scrap_heap": scrap_heap, "car_stack": car_stack,
	"car_wreck": car_wreck, "gantry": gantry, "jib_crane": jib_crane, "pipe_rack": pipe_rack, "fence": fence,
	"bund": bund, "truck": truck, "wire_fence": wire_fence, "block_wall": block_wall, "wire_top": wire_top,
}


def export(ob, path):
	bpy.ops.object.select_all(action="DESELECT")
	ob.select_set(True)
	bpy.context.view_layer.objects.active = ob
	kw = dict(filepath=path, export_format="GLB", use_selection=True, export_materials="NONE", export_yup=True,
		export_apply=False, export_normals=True, export_texcoords=True)
	try:
		bpy.ops.export_scene.gltf(**kw, export_vertex_color="ACTIVE")
	except TypeError:
		bpy.ops.export_scene.gltf(**kw, export_colors=True)


def main():
	os.makedirs(OUT, exist_ok=True)
	for o in list(bpy.data.objects):
		bpy.data.objects.remove(o)
	total = 0
	for name, fn in PARTS.items():
		ob, tris = fn().build(name)
		# shared corners welded; smooth round the curved shells, hard edges over 35 degrees (a box stays a box)
		bm = bmesh.new()
		bm.from_mesh(ob.data)
		bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.001)
		bmesh.ops.dissolve_degenerate(bm, edges=bm.edges, dist=0.0001)
		for f in bm.faces:
			f.smooth = True
		for e in bm.edges:
			e.smooth = not (len(e.link_faces) != 2 or e.calc_face_angle(0.0) > math.radians(35))
		bm.to_mesh(ob.data)
		bm.free()
		tris = sum(len(p.vertices) - 2 for p in ob.data.polygons)
		export(ob, os.path.join(OUT, name + ".glb"))
		print("INDUSTRY part %-11s %4d tris" % (name, tris))
		total += tris
	print("INDUSTRY kit: %d parts, %d tris" % (len(PARTS), total))


main()
