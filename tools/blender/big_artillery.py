"""THE ARTILLERY BETA (0.7.12, the Developer 2026-12-23: "maybe do an artillery type beta, long range , and can create gas/ smoke
clouds or something"): a prototype model for a mod's big BETA, scripts/big_artillery.gd.

  blender -b --factory-startup --python tools/blender/big_artillery.py -- [--out assets/beta/artillery/artillery.glb] [--render DIR]

Metres, front +Y, up +Z (the game: -Z, +Y). Four meshes, no rig, the game moves them:
  body   the squat hull and its low blunt head, feet level at z 0
  sacs   the swollen sacs round the tubes' roots (UV u: how much of the wind-up's glow shows there)
  tube   one of the back's tubes, up +Z from its root, hollow at the mouth (the game draws TUBES of them; UV u as the sacs')
  leg    one thick leg down -Z from its hip, FOOT_UNDER m longer than it stands (for a slope) (the game draws four)
The shapes and colours are made by big_spitter.py's helpers.
"""
import math
import os
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector, noise

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from big_spitter import ROOT, ARGV, arg, mix, fbm, finish, blobs  # noqa: E402

# (weathered hide over the Tank-class's flesh)
HIDE = (0.47, 0.39, 0.35)
HIDE_LT = (0.63, 0.55, 0.48)
HIDE_DK = (0.21, 0.15, 0.14)
FLESH = (0.6, 0.24, 0.2)
FLESH_DK = (0.33, 0.09, 0.09)
PALE = (0.74, 0.55, 0.48)
SAC = (0.76, 0.5, 0.36)
VEIN = (0.4, 0.13, 0.2)
HOOF = (0.17, 0.12, 0.11)
THROAT = (0.1, 0.02, 0.02)
HIP_Z = 7.2
LOW = 1.8  # (m the whole hull is let down: squat)
FOOT_UNDER = 2.5
TUBE_L = 9.5
# [root (x, y, z), lean back (deg), lean out (deg), size]: as big_artillery.gd's TUBES
TUBES = [((-2.7, 3.2, 11.8), 2, -11, 0.85), ((2.9, 3.0, 11.8), 5, 8, 0.95), ((-3.9, -1.4, 12.0), 14, -17, 1.0), ((3.9, -1.6, 12.0), 10, 15, 0.9),
	((0.0, 0.2, 12.6), 7, 1, 1.15), ((0.3, -5.0, 11.8), 22, -2, 1.05)]


def mask(ob, f):
	"""UV u by vertex: f(co)."""
	me = ob.data
	uv = me.uv_layers["mask"]
	for p in me.polygons:
		for li in p.loop_indices:
			uv.data[li].uv = (f(me.vertices[me.loops[li].vertex_index].co), 0.0)


def plates(p):
	"""Where the hide has cracked: 0 in a plate, 1 in a crack between two."""
	d, _ = noise.voronoi(p * 0.27)
	return max(0.0, 1.0 - (d[1] - d[0]) / 0.16)


def hide(p, n):
	c = mix(HIDE, HIDE_LT, 0.45 + fbm(p, 0.35) + (n.z - 0.2) * 0.35)
	c = mix(c, HIDE_DK, plates(p) * 0.85)
	return mix(c, FLESH, (-n.z - 0.25) * 1.3)  # (raw flesh underneath)


def crag(me, k):
	"""The hide's slabs: pushed out by the plate, sunk along the cracks."""
	ns = [v.normal.copy() for v in me.vertices]
	for v, n in zip(me.vertices, ns):
		v.co += n * k * (0.5 * fbm(v.co, 0.3) - 0.7 * plates(v.co)) * (1.0 if n.z > -0.4 else 0.3)


def body():
	balls = [((0, -4.5, 9.8), (7.4, 7.6, 5.0)), ((0, 3.0, 9.8), (6.8, 6.6, 4.7)), ((0, -1.0, 12.4), (5.6, 7.4, 2.6)),
		((0, 9.6, 7.6), (3.9, 4.0, 2.9)), ((0, 12.6, 6.5), (2.7, 2.7, 1.9)), ((0, -11.0, 8.4), (3.8, 3.2, 2.9)),
		((-6.0, -2.0, 11.0), (2.4, 5.0, 2.2)), ((6.0, -2.0, 11.0), (2.4, 5.0, 2.2))]
	for y in LEG_Y:
		for s in (-1, 1):
			balls.append(((s * 6.3, y, 9.0), (3.2, 3.3, 3.4)))
	for x, y, z, r in ((-4.3, 7.0, 12.2, 1.3), (4.6, 6.2, 12.4, 1.1), (-6.6, 2.4, 12.6, 1.2), (6.7, -5.0, 12.6, 1.4), (-5.6, -8.6, 12.2, 1.3), (2.2, 9.8, 10.2, 1.0), (-1.6, 10.6, 9.9, 0.8)):
		balls.append(((x, y, z), (r, r * 1.2, r)))  # (boulders of hide)
	me = blobs("body", balls, 0.5, 2100, 0.4, 0.4)
	crag(me, 0.75)

	def col(p, n, i):
		c = hide(p, n)
		if p.y > 13.3 and p.z < 6.9:
			c = mix(c, THROAT if p.z < 6.2 else PALE, 0.8)  # (a blunt slit of a mouth)
		return c
	ob = finish("body", me, col)
	ob.data.transform(Matrix.Translation((0, 0, -LOW)))
	return ob


LEG_Y = (6.0, -7.0)


def sacs():
	balls = []
	for (x, y, z), _, _, s in TUBES:
		balls.append(((x * 1.12, y, z + 0.1), (2.3 * s, 2.3 * s, 2.0 * s)))
	balls += [((-4.6, 1.2, 11.4), (1.8, 1.9, 1.5)), ((4.6, 1.2, 11.4), (1.8, 1.9, 1.5)), ((0, 4.6, 11.8), (1.7, 1.6, 1.4))]
	me = blobs("sacs", balls, 0.42, 900, 0.18, 0.8)

	def col(p, n, i):
		c = mix(SAC, FLESH, 0.35 + fbm(p, 0.6) - (p.z - 12.2) * 0.2)
		return mix(c, VEIN, max(0.0, 0.1 - abs(noise.noise(p * 0.7))) / 0.1 * 0.9)
	ob = finish("sacs", me, col, Vector((0, 0, 11.2)))
	mask(ob, lambda c: 1.0)
	return ob


def tube():
	"""Ringed like a windpipe, a lip at the mouth, hollow."""
	bm = bmesh.new()
	sides = 12
	rows = [(-1.2, 1.7), (0.0, 1.9), (0.9, 1.75)]
	n = 7
	for i in range(n):
		z = 1.6 + i * 0.95
		r = 1.75 - 0.05 * i
		rows += [(z, r * 1.08), (z + 0.5, r * (0.96 if i % 3 else 0.9))]
	rows += [(TUBE_L - 1.1, 1.3), (TUBE_L - 0.35, 1.75), (TUBE_L, 1.6), (TUBE_L - 0.15, 1.15), (TUBE_L - 2.6, 0.8)]
	rs = []
	for z, r in rows:
		ring = []
		for j in range(sides):
			a = math.tau * j / sides
			k = 1.0 + 0.3 * noise.noise(Vector((math.cos(a) * 1.3, math.sin(a) * 1.3, z * 0.35)))
			ring.append(bm.verts.new((math.cos(a) * r * k + 0.25 * math.sin(z * 0.45), math.sin(a) * r * k, z + 0.18 * noise.noise(Vector((a, z, 3.0))))))
		rs.append(ring)
	for a, b in zip(rs, rs[1:]):
		for j in range(sides):
			j2 = (j + 1) % sides
			bm.faces.new((a[j], a[j2], b[j2], b[j]))
	bm.faces.new(rs[-1])
	inner = len(bm.verts) - sides * 2
	me = bpy.data.meshes.new("tube")
	bm.to_mesh(me)
	bm.free()

	def col(p, n, i):
		if i >= inner:
			return THROAT if i >= inner + sides else FLESH_DK
		c = mix(FLESH, FLESH_DK, 0.35 + 1.1 * noise.noise(p * 0.6))
		r = math.hypot(p.x, p.y)
		c = mix(c, HIDE_DK, 0.55 if r < 1.5 and p.z < TUBE_L - 1.5 else 0.0)  # (dark between the rings)
		c = mix(c, HIDE, (2.6 - p.z) * 0.35)
		return mix(c, PALE, (p.z - TUBE_L + 0.9) * 0.9)
	ob = finish("tube", me, col)
	mask(ob, lambda c: 1.0 if math.hypot(c.x, c.y) < 1.3 and c.z > TUBE_L - 3.0 else max(0.0, 0.55 - 0.05 * c.z))
	return ob


def leg():
	L = HIP_Z + FOOT_UNDER
	me = blobs("leg", [((0.2, 0, -0.4), (3.0, 3.1, 3.3)), ((1.1, 0.4, -3.4), (2.3, 2.5, 3.0)), ((1.3, 0.1, -5.0), (2.1, 2.2, 2.4)),
		((1.4, 0.3, -6.6), (2.7, 2.9, 1.6)), ((1.4, 0.3, -L + 1.0), (2.5, 2.7, 1.6))] + [((1.4 + 2.0 * math.sin(a), 0.3 + 2.4 * math.cos(a), -6.7), (0.9, 0.9, 1.0)) for a in (-0.9, 0.0, 0.9)],
		0.5, 420, 0.3, 0.45)
	crag(me, 0.45)

	def col(p, n, i):
		return mix(hide(p + Vector((11, 3, 0)), n), HOOF, (-p.z - 5.6) * 0.6)
	return finish("leg", me, col)


def tube_xf(t):
	(x, y, z), back, out, s = t
	return Matrix.Translation((x, y, z)) @ Matrix.Rotation(math.radians(out), 4, 'Y') @ Matrix.Rotation(math.radians(back), 4, 'X') @ Matrix.Scale(s, 4)


def render(d):
	os.makedirs(d, exist_ok=True)
	sc = bpy.context.scene
	tb, lg = bpy.data.objects["tube"], bpy.data.objects["leg"]
	mats = [(tb, tube_xf(t)) for t in TUBES]
	for y in LEG_Y:
		for s in (-1, 1):
			mats.append((lg, Matrix.Translation((s * 6.6, y, HIP_Z)) @ (Matrix.Rotation(math.pi, 4, 'Z') if s < 0 else Matrix.Identity(4))))
	for src, mx in mats:
		o = src.copy()
		sc.collection.objects.link(o)
		o.matrix_world = mx
	tb.hide_render = lg.hide_render = True
	bpy.data.materials["flesh"].node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.9
	bpy.ops.mesh.primitive_plane_add(size=300)
	w = bpy.data.worlds.new("w")
	sc.world = w
	w.use_nodes = True
	w.node_tree.nodes["Background"].inputs[0].default_value = (0.5, 0.55, 0.6, 1)
	w.node_tree.nodes["Background"].inputs[1].default_value = 0.6
	sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", 'SUN'))
	sun.data.energy = 3.0
	sun.rotation_euler = (0.8, 0.2, 0.7)
	sc.collection.objects.link(sun)
	cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
	sc.collection.objects.link(cam)
	sc.camera = cam
	sc.render.engine = 'CYCLES'
	sc.cycles.samples = 24
	sc.cycles.device = 'CPU'
	sc.render.resolution_x, sc.render.resolution_y = 960, 640
	for name, at in (("front34", (32, 44, 22)), ("side", (56, 0, 16))):
		cam.location = at
		cam.rotation_euler = (Vector((0, 0, 11)) - Vector(at)).to_track_quat('-Z', 'Y').to_euler()
		sc.render.filepath = os.path.join(d, "artillery_%s.png" % name)
		bpy.ops.render.render(write_still=True)


def main():
	bpy.ops.wm.read_factory_settings(use_empty=True)
	body()
	sacs()
	tube()
	leg()
	for o in bpy.data.objects:
		o.data.calc_loop_triangles()
		print("ARTILLERY %s: %d tris" % (o.name, len(o.data.loop_triangles)))
	out = os.path.abspath(arg("--out", os.path.join(ROOT, "assets", "beta", "artillery", "artillery.glb")))
	os.makedirs(os.path.dirname(out), exist_ok=True)
	bpy.ops.export_scene.gltf(filepath=out, export_format='GLB', export_animations=False, export_yup=True)
	print("ARTILLERY -> " + out)
	if "--render" in ARGV:
		render(arg("--render", ""))


if __name__ == "__main__":
	main()
