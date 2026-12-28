"""THE SPITTER (0.7.12, the Developer 2026-12-23: "a ranged beta of some kind, maybe it spits a projectile, or has a long
range tentacle whip like fort class"): a prototype model for a mod's big BETA, scripts/big_spitter.gd.

  blender -b --factory-startup --python tools/blender/big_spitter.py -- [--out assets/beta/spitter/spitter.glb] [--render DIR]

Metres, front +Y, up +Z (the game: -Z, +Y). Five meshes, no rig, the game moves them:
  body      the hull, the head and its teeth, feet level at z 0
  sac       the throat's sac, its origin where it hangs from (the game swells it)
  thigh, shin   one leg's two halves along +Y from their joint (the game draws six)
  tentacle  the whip, straight along +Y: CORD m, then the barb (bent by shaders/fort_tentacle.gdshader, as the Fort-class's:
            its lengths are FortClass.TENT_LEN and STING_LEN, UV u 1 on the barb)
"""
import math
import os
import random
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector, noise

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
ARGV = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []


def arg(name, default):
	return ARGV[ARGV.index(name) + 1] if name in ARGV else default


# (beta_meshes.gd's Tank-class flesh, the Soldier-class's pale hide and its veins)
FLESH = (0.6, 0.2, 0.17)
FLESH_DK = (0.33, 0.08, 0.08)
BACK = (0.3, 0.1, 0.1)
PALE = (0.8, 0.56, 0.5)
SAC = (0.84, 0.66, 0.46)
SAC_HI = (0.92, 0.8, 0.5)
VEIN = (0.46, 0.16, 0.3)
BONE = (0.88, 0.84, 0.74)
HOOF = (0.16, 0.1, 0.09)
THROAT = (0.12, 0.02, 0.03)
THIGH = 8.0
SHIN = 11.5
CORD = 40.0
BARB = 7.71


def mix(a, b, k):
	k = max(0.0, min(1.0, k))
	return tuple(x + (y - x) * k for x, y in zip(a, b))


def fbm(p, s):
	return noise.noise(p * s) * 0.65 + noise.noise(p * s * 2.3) * 0.35


def finish(name, me, colour, origin=Vector((0, 0, 0)), smooth=True, barb=None):
	"""Colours by point (colour(co, normal) -> sRGB), the UV mask, one material."""
	ca = me.color_attributes.new("Col", 'FLOAT_COLOR', 'POINT')
	for i, v in enumerate(me.vertices):
		c = colour(v.co.copy(), v.normal.copy(), i)
		ca.data[i].color = (max(c[0], 0) ** 2.2, max(c[1], 0) ** 2.2, max(c[2], 0) ** 2.2, 1.0)
	uv = me.uv_layers.new(name="mask")
	for p in me.polygons:
		p.use_smooth = smooth
		for li in p.loop_indices:
			uv.data[li].uv = (1.0 if barb and me.loops[li].vertex_index >= barb else 0.0, 0.0)
	me.transform(Matrix.Translation(-origin))
	ob = bpy.data.objects.new(name, me)
	bpy.context.scene.collection.objects.link(ob)
	mat = bpy.data.materials.get("flesh")
	if mat is None:
		mat = bpy.data.materials.new("flesh")
		mat.use_nodes = True
		vc = mat.node_tree.nodes.new("ShaderNodeVertexColor")
		vc.layer_name = "Col"
		bs = mat.node_tree.nodes["Principled BSDF"]
		mat.node_tree.links.new(vc.outputs["Color"], bs.inputs["Base Color"])
		bs.inputs["Roughness"].default_value = 0.45
	me.materials.append(mat)
	ob.location = origin
	return ob


def blobs(name, balls, voxel, tris, bump=0.0, bump_s=0.4):
	"""Ellipsoids [(centre, radii)] melted into one skin, roughened, brought down to about `tris`."""
	bm = bmesh.new()
	for c, r in balls:
		bmesh.ops.create_icosphere(bm, subdivisions=3, radius=1.0, matrix=Matrix.Translation(Vector(c)) @ Matrix.Diagonal((*r, 1.0)))
	me = bpy.data.meshes.new(name)
	bm.to_mesh(me)
	bm.free()
	ob = bpy.data.objects.new(name + "_t", me)
	bpy.context.scene.collection.objects.link(ob)
	m = ob.modifiers.new("r", 'REMESH')
	m.mode = 'VOXEL'
	m.voxel_size = voxel
	m = ob.modifiers.new("s", 'SMOOTH')
	m.factor = 0.6
	m.iterations = 7
	dg = bpy.context.evaluated_depsgraph_get()
	me2 = bpy.data.meshes.new_from_object(ob.evaluated_get(dg))
	if bump:
		ns = [v.normal.copy() for v in me2.vertices]
		for v, n in zip(me2.vertices, ns):
			f = fbm(v.co, bump_s)
			v.co += n * bump * (f - 0.6 * max(0.0, 0.12 - abs(f)) / 0.12)  # (lumps, with creases where they meet)
	ob.modifiers.clear()
	ob.data = me2
	me2.calc_loop_triangles()
	m = ob.modifiers.new("d", 'DECIMATE')
	m.ratio = min(1.0, tris / max(len(me2.loop_triangles), 1))
	dg = bpy.context.evaluated_depsgraph_get()
	me3 = bpy.data.meshes.new_from_object(ob.evaluated_get(dg))
	bpy.data.objects.remove(ob)
	return me3


def body():
	balls = [((0, -5.0, 9.6), (4.7, 5.6, 3.9)), ((0, 1.0, 10.0), (4.6, 4.6, 3.6)), ((0, -2.6, 13.0), (2.9, 4.4, 1.9)),
		((0, 5.2, 11.9), (2.9, 3.2, 2.7)), ((0, 9.2, 14.3), (2.5, 3.6, 1.5)), ((0, 8.4, 11.3), (2.1, 3.1, 0.95)),
		((0, 6.2, 14.6), (2.2, 2.4, 1.5)), ((0, -7.6, 13.2), (1.9, 2.0, 2.2)), ((0, -9.8, 9.0), (2.6, 2.4, 2.3))]
	for y in LEG_Y:
		for s in (-1, 1):
			balls.append(((s * 4.4, y, 9.4), (1.9, 1.7, 1.8)))
	for i, y in enumerate((3.4, 0.6, -2.4, -5.2)):
		balls.append(((0, y, 14.2 + (0.7 if i in (1, 2) else 0.0)), (0.75, 0.9, 1.2)))  # (knobs down the back)
	me = blobs("body", balls, 0.42, 1900, 0.42, 0.42)
	bm = bmesh.new()
	bm.from_mesh(me)
	n0 = len(bm.verts)
	kinds = {}

	def add(kind, make):
		a = len(bm.verts)
		make()
		bm.verts.ensure_lookup_table()
		for i in range(a, len(bm.verts)):
			kinds[i] = kind
	# the mouth's inside, and two rows of blunt teeth
	add("throat", lambda: bmesh.ops.create_icosphere(bm, subdivisions=2, radius=1.0, matrix=Matrix.Translation((0, 8.0, 12.75)) @ Matrix.Diagonal((1.75, 3.0, 1.1, 1.0))))
	rnd = random.Random(7)
	for up in (0, 1):
		n = 11
		for i in range(n):
			a = math.pi * (0.04 + 0.92 * i / (n - 1))
			at = Vector((math.cos(a) * (1.75 if up else 1.6), 8.2 + math.sin(a) * (3.55 if up else 2.75), 13.05 if up else 12.25))
			w = 0.27 * rnd.uniform(0.85, 1.15)
			h = 0.55 * rnd.uniform(0.8, 1.3)
			rot = Matrix.Rotation(a, 4, 'Z') @ Matrix.Rotation(rnd.uniform(-0.15, 0.15), 4, 'Y')
			add("tooth", lambda: bmesh.ops.create_cone(bm, segments=5, radius1=w, radius2=w * 0.6, depth=h * 2.0, cap_ends=True, cap_tris=True,
				matrix=Matrix.Translation(at) @ rot @ (Matrix.Rotation(math.pi, 4, 'X') if up else Matrix.Identity(4))))
	bm.to_mesh(me)
	bm.free()

	def col(p, n, i):
		if i >= n0:
			return THROAT if kinds.get(i) == "throat" else mix(BONE, (0.6, 0.45, 0.32), rnd.random() * 0.5)
		f = fbm(p, 0.42)
		c = mix(FLESH, BACK, (n.z - 0.1) * 0.9 + (p.z - 12.0) * 0.12)
		c = mix(c, PALE, (-n.z - 0.05) * 0.95)
		c = mix(c, FLESH_DK, max(0.0, 0.14 - abs(f)) / 0.14 * 0.8)
		c = mix(c, PALE, max(0.0, fbm(p + Vector((9, 3, 1)), 0.3) - 0.22) * 1.3)
		if p.y > 6.5 and 11.9 < p.z < 13.5:
			c = mix(c, (0.72, 0.36, 0.35), 0.8)  # (the lips)
		return c
	return finish("body", me, col)


LEG_Y = (3.8, -1.2, -6.2)
SAC_AT = Vector((0, 6.4, 10.6))


def sac():
	me = blobs("sac", [((0, 6.9, 7.6), (3.1, 3.3, 3.2)), ((0, 6.5, 9.8), (2.0, 2.2, 1.7))], 0.34, 620, 0.16, 0.9)

	def col(p, n, i):
		c = mix(SAC, SAC_HI, (n.y * 0.5 + 0.3))
		c = mix(c, FLESH, (p.z - 8.7) * 0.6)
		v = abs(noise.noise(p * 0.75 + Vector((4, 0, 2))))
		return mix(c, VEIN, max(0.0, 0.085 - v) / 0.085)
	return finish("sac", me, col, SAC_AT)


def limb(name, length, rings, sides, colour):
	"""A tube along +Y: rings [(share of the length, radius)]."""
	bm = bmesh.new()
	rs = []
	for k, r in rings:
		rs.append([bm.verts.new((math.cos(math.tau * j / sides) * r, k * length, math.sin(math.tau * j / sides) * r * 1.12)) for j in range(sides)])
	for a, b in zip(rs, rs[1:]):
		for j in range(sides):
			j2 = (j + 1) % sides
			bm.faces.new((a[j2], a[j], b[j], b[j2]))
	bm.faces.new(rs[0])
	bm.faces.new(list(reversed(rs[-1])))
	bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
	me = bpy.data.meshes.new(name)
	bm.to_mesh(me)
	bm.free()
	return finish(name, me, colour)


def legs():
	def thigh(p, n, i):
		k = p.y / THIGH
		c = mix(FLESH, FLESH_DK, 0.5 + 1.2 * noise.noise(Vector((p.x * 0.9, p.y * 0.35, p.z * 0.9))))
		return mix(c, PALE, (k - 0.86) * 6.0)  # (a pale knee, as the Fort-class's)

	def shin(p, n, i):
		k = p.y / SHIN
		c = mix(PALE, FLESH, k * 7.0) if k < 0.14 else mix(FLESH, FLESH_DK, (k - 0.2) * 1.3 + 0.4 * noise.noise(p * 0.7))
		return mix(c, HOOF, (k - 0.68) * 7.0)
	limb("thigh", THIGH, [(-0.08, 0.7), (0.0, 1.45), (0.2, 1.75), (0.45, 1.5), (0.7, 1.05), (0.88, 1.0), (1.0, 1.2), (1.08, 0.7)], 9, thigh)
	limb("shin", SHIN, [(-0.05, 0.7), (0.0, 1.1), (0.1, 0.95), (0.25, 1.1), (0.45, 0.85), (0.68, 0.55), (0.74, 0.75), (0.85, 0.5), (1.0, 0.09)], 9, shin)


def tentacle():
	bm = bmesh.new()
	sides, rows = 8, 28
	rs = []
	for i in range(rows + 1):
		k = i / rows
		r = (1.35 - 0.85 * k) * (1.0 + (0.14 if i % 2 else -0.06))
		rs.append([bm.verts.new((math.cos(math.tau * j / sides) * r, k * CORD, math.sin(math.tau * j / sides) * r)) for j in range(sides)])
	for a, b in zip(rs, rs[1:]):
		for j in range(sides):
			j2 = (j + 1) % sides
			bm.faces.new((a[j2], a[j], b[j], b[j2]))
	bm.faces.new(rs[0])
	n = len(bm.verts)
	# the barb: a flat hooked bone blade off the cord's end
	last = None
	for y, w, h, up in ((CORD - 0.8, 0.45, 0.45, 0.0), (CORD + 0.6, 0.95, 0.6, 0.0), (CORD + 2.4, 0.75, 0.45, 0.2), (CORD + 5.0, 0.42, 0.28, 0.15)):
		ring = [bm.verts.new((x * w, y, z * h + up)) for x, z in ((1, 0), (0.35, 1), (-0.35, 1), (-1, 0), (0, -1))]
		if last:
			for j in range(5):
				j2 = (j + 1) % 5
				bm.faces.new((last[j2], last[j], ring[j], ring[j2]))
		else:
			bm.faces.new(ring)
		last = ring
	tip = bm.verts.new((0, CORD + BARB, 0))
	for j in range(5):
		bm.faces.new((last[(j + 1) % 5], last[j], tip))
	bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
	me = bpy.data.meshes.new("tentacle")
	bm.to_mesh(me)
	bm.free()

	def col(p, nn, i):
		if i >= n:
			return mix(BONE, HOOF, (p.y - CORD - 1.0) / 4.0)
		k = p.y / CORD
		c = mix(FLESH, PALE, max(0.0, -nn.z) * 0.8)
		return mix(c, FLESH_DK, (0.45 if round(k * 28) % 2 == 0 else 0.0) + k * 0.25)
	return finish("tentacle", me, col, smooth=True, barb=n)


def render(d):
	"""A look at it stood up: the legs placed as the game does at rest."""
	os.makedirs(d, exist_ok=True)
	sc = bpy.context.scene
	g = bpy.data.objects
	th, sh, tn = g["thigh"], g["shin"], g["tentacle"]
	for y in LEG_Y:
		for s in (-1, 1):
			hip = Vector((s * 4.8, y, 9.6))
			foot = Vector((s * 12.5, y * 1.5 + 0.6, 0.0))
			dd = foot - hip
			l = dd.length
			a = math.acos((THIGH ** 2 + l * l - SHIN ** 2) / (2 * THIGH * l))
			ax = dd.cross(Vector((0, 0, 1))).normalized()
			knee = hip + (Matrix.Rotation(a, 3, ax) @ dd.normalized()) * THIGH
			for src, p, q in ((th, hip, knee), (sh, knee, foot)):
				o = src.copy()
				sc.collection.objects.link(o)
				o.matrix_world = Matrix.Translation(p) @ (q - p).to_track_quat('Y', 'Z').to_matrix().to_4x4()
	for o in (th, sh, tn):
		o.hide_render = True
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
	for name, at in (("front34", (24, 34, 14)), ("side", (42, 0, 12))):
		cam.location = at
		cam.rotation_euler = (Vector((0, 1, 8.5)) - Vector(at)).to_track_quat('-Z', 'Y').to_euler()
		sc.render.filepath = os.path.join(d, "spitter_%s.png" % name)
		bpy.ops.render.render(write_still=True)


def main():
	bpy.ops.wm.read_factory_settings(use_empty=True)
	body()
	sac()
	legs()
	tentacle()
	for o in bpy.data.objects:
		o.data.calc_loop_triangles()
		print("SPITTER %s: %d tris" % (o.name, len(o.data.loop_triangles)))
	out = os.path.abspath(arg("--out", os.path.join(ROOT, "assets", "beta", "spitter", "spitter.glb")))
	os.makedirs(os.path.dirname(out), exist_ok=True)
	bpy.ops.export_scene.gltf(filepath=out, export_format='GLB', export_animations=False, export_yup=True)
	print("SPITTER -> " + out)
	if "--render" in ARGV:
		render(arg("--render", ""))


if __name__ == "__main__":
	main()
