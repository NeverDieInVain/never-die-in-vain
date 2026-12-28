"""Kagari, the upgraded chibi (docs/art/pilots/kagari/kagari_chibi_sheet.webp): a hand-built low-poly model.

Proportions measured off the sheet's front view (about 4 heads tall), authored at 1.10 m like the current chibi
(scripts/chibi.gd) so she drops in at the same scale. Flat colours per material; the face is the sheet's own pixel
face, projected from the front onto the head. Origin at the feet, facing -Y (Blender front).

  blender -b -P tools/blender/kagari_build.py -- [--render]
Writes assets/pilots/kagari/src/kagari.blend + kagari.glb; --render also shots/kagari/kagari_{front,34,side,back}.png.
"""
import math
import os
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "assets", "pilots", "kagari")
SHOTS = os.path.join(ROOT, "shots", "kagari")
FACE_TEX = os.path.join(OUT, "kagari_face.png")

# sheet front view: 633 px from the hair top to the soles = 1.10 m; centre line x = 125 px, soles y = 655 px
S = 1.10 / 633.0
def Z(py): return (655 - py) * S
def X(px): return px * S  # (offsets from the centre line)

COL = {
	"skin": "#f2c4a0", "hair": "#8c1f2e", "hair_hi": "#b8505e", "hair_in": "#5e1420", "top": "#1b1b20",
	"jeans": "#2d3c66", "jeans_dk": "#222e52", "boot": "#1d1d22", "sole": "#2e2e34", "belt": "#141416",
	"metal": "#b8bcc6",
}


def hexcol(h):
	h = h.lstrip("#")
	c = [int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4)]
	return [((v + 0.055) / 1.055) ** 2.4 if v > 0.04045 else v / 12.92 for v in c] + [1.0]  # sRGB -> linear


def material(name, image=None):
	m = bpy.data.materials.new(name)
	m.use_nodes = True
	bsdf = m.node_tree.nodes["Principled BSDF"]
	bsdf.inputs["Roughness"].default_value = 0.9
	if image:
		tex = m.node_tree.nodes.new("ShaderNodeTexImage")
		tex.image = bpy.data.images.load(image)
		tex.interpolation = "Closest"
		m.node_tree.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
		m.diffuse_color = hexcol(COL["skin"])
	else:
		bsdf.inputs["Base Color"].default_value = hexcol(COL[name])
		m.diffuse_color = hexcol(COL[name])
	return m


def new_obj(name, bm, mats):
	me = bpy.data.meshes.new(name)
	bm.to_mesh(me)
	bm.free()
	ob = bpy.data.objects.new(name, me)
	bpy.context.collection.objects.link(ob)
	for m in mats:
		me.materials.append(m)
	return ob


def loft(bm, rings, n=12, cap_top=True, cap_bot=True, mat=0, phase=0.0):
	"""rings: [(cx, cy, cz, rx, ry_front, ry_back)] bottom to top; horizontal ellipses joined into a tube."""
	loops = []
	for r in rings:
		cx, cy, cz, rx, ryf = r[:5]
		ryb = r[5] if len(r) > 5 else ryf
		loop = []
		for i in range(n):
			a = phase + 2 * math.pi * i / n
			s, c = math.sin(a), math.cos(a)  # a = 0: the front (-Y)
			ry = ryf if c > 0 else ryb
			loop.append(bm.verts.new((cx + rx * s, cy - ry * c, cz)))
		loops.append(loop)
	faces = []
	for a, b in zip(loops, loops[1:]):
		for i in range(n):
			faces.append(bm.faces.new((a[i], a[(i + 1) % n], b[(i + 1) % n], b[i])))
	if cap_bot:
		faces.append(bm.faces.new(list(reversed(loops[0]))))
	if cap_top:
		faces.append(bm.faces.new(loops[-1]))
	for f in faces:
		f.material_index = mat
	return loops, faces


# --- the body --------------------------------------------------------------------------------------------------
def torso(M):
	bm = bmesh.new()
	# (y px, half width px, depth front m, depth back m, forward shift m)
	rows = [(412, 52, 0.068, 0.072, 0.0), (385, 57, 0.072, 0.080, 0.0), (362, 58, 0.070, 0.078, 0.0),
		(345, 51, 0.064, 0.068, 0.0), (330, 49, 0.062, 0.064, 0.0), (312, 44, 0.058, 0.058, 0.0),
		(290, 46, 0.064, 0.060, 0.0), (268, 52, 0.092, 0.060, 0.0), (250, 54, 0.090, 0.062, 0.0),
		(235, 58, 0.066, 0.062, 0.0), (220, 60, 0.056, 0.056, 0.0), (210, 40, 0.046, 0.048, 0.0),
		(203, 22, 0.038, 0.040, 0.0)]
	rings = [(0, -f, Z(y), X(w), d, b) for (y, w, d, b, f) in rows]
	_, faces = loft(bm, rings, n=16)
	# the jeans' waist and the belt band: the rings below the belt line take the jeans / belt material
	for f in faces:
		z = f.calc_center_median().z
		f.material_index = 1 if z < Z(346) else (2 if z < Z(330) else 0)
	ob = new_obj("Torso", bm, [M["top"], M["jeans"], M["belt"]])
	return ob


def neck(M):
	bm = bmesh.new()
	loft(bm, [(0, 0.004, Z(212), 0.034, 0.034), (0, 0.004, Z(190), 0.032, 0.032)], n=12, mat=0)  # the turtleneck collar
	loft(bm, [(0, 0.006, Z(192), 0.024, 0.024), (0, 0.008, Z(168), 0.023, 0.023)], n=10, mat=1)  # the neck
	return new_obj("Neck", bm, [M["top"], M["skin"]])


def leg(M, side):
	bm = bmesh.new()
	k = side  # -1 = her right (screen left), +1 = her left
	# (y px, centre x px, half width px, forward)
	rows = [(405, 30, 34), (425, 33, 31), (460, 37, 27), (500, 42, 21), (520, 43, 22), (540, 45, 20), (558, 47, 18)]
	rings = [(X(k * cx), 0.0, Z(y), X(w), X(w) * 0.95) for (y, cx, w) in rows]
	loft(bm, rings, n=12, mat=0)
	# the jeans' hem flares over the boot top
	loft(bm, [(X(k * 47), 0.0, Z(566), X(23), X(23) * 0.95), (X(k * 47), 0.0, Z(548), X(21), X(21) * 0.95)], n=12, mat=0)
	ob = new_obj("Leg_" + ("L" if side > 0 else "R"), bm, [M["jeans"]])
	return ob


def boot(M, side):
	bm = bmesh.new()
	cx = X(side * 47)
	w = X(27)
	# the shaft: from the ankle up to the boot top, then the foot block, then the chunky flat sole
	loft(bm, [(cx, -0.004, 0.040, w, 0.046, 0.042), (cx, 0.0, Z(568), w * 0.95, w, w)], n=12, mat=0)
	foot = bmesh.ops.create_cube(bm, size=1.0)["verts"]
	for v in foot:
		v.co = Vector((cx + v.co.x * w * 2.0, -0.022 + v.co.y * 0.122, 0.042 + v.co.z * 0.054))
		if v.co.y < -0.06:  # the rounded, raised toe
			v.co.z -= 0.006 if v.co.z < 0.04 else 0.012
			v.co.x = cx + (v.co.x - cx) * 0.85
	sole = bmesh.ops.create_cube(bm, size=1.0)["verts"]
	for v in sole:
		v.co = Vector((cx + v.co.x * (w * 2.0 + 0.010), -0.022 + v.co.y * 0.134, 0.010 + v.co.z * 0.020))
	for f in bm.faces:
		if f.material_index == 0 and all(v in sole for v in f.verts):
			f.material_index = 1
	return new_obj("Boot_" + ("L" if side > 0 else "R"), bm, [M["boot"], M["sole"]])


def arm(M, side):
	bm = bmesh.new()
	k = side
	# shoulder ball, upper arm, elbow, forearm, wrist (y px, centre x px, radius m)
	rows = [(210, 58, 0.024), (222, 63, 0.034), (250, 68, 0.032), (300, 73, 0.027), (330, 76, 0.024),
		(355, 79, 0.026), (392, 82, 0.020)]
	rings = [(X(k * cx), 0.004, Z(y), r, r) for (y, cx, r) in rows]
	loft(bm, rings, n=10, mat=0)
	# the hand: a small rounded mitten hanging from the wrist, the thumb a bump forward
	hx = X(k * 83)
	loft(bm, [(hx, 0.003, Z(393), 0.019, 0.020), (hx, 0.002, Z(402), 0.022, 0.026), (hx, 0.001, Z(415), 0.020, 0.025),
		(hx, 0.002, Z(426), 0.012, 0.016)], n=8, mat=0)
	loft(bm, [(hx - k * 0.004, -0.020, Z(400), 0.008, 0.008), (hx - k * 0.004, -0.024, Z(412), 0.006, 0.006)], n=6, mat=0)
	return new_obj("Arm_" + ("L" if side > 0 else "R"), bm, [M["skin"]])


# --- the head ----------------------------------------------------------------------------------------------------
EYE_Z = Z(145)
HEAD_TILT = 12.0  # degrees back
def head(M):
	bm = bmesh.new()
	rows = [(0.000, Z(181), 0.012, 0.012, 0.012), (-0.008, Z(176), 0.040, 0.040, 0.030), (-0.004, Z(165), 0.062, 0.062, 0.050),
		(0.0, Z(150), 0.074, 0.074, 0.066), (0.0, Z(130), 0.080, 0.078, 0.078), (0.004, Z(100), 0.082, 0.080, 0.084),
		(0.006, Z(70), 0.076, 0.074, 0.080), (0.008, Z(48), 0.058, 0.056, 0.062), (0.008, Z(36), 0.030, 0.030, 0.034)]
	rings = [(0, cy, z, rx, ryf, ryb) for (cy, z, rx, ryf, ryb) in rows]
	_, faces = loft(bm, rings, n=20)
	ob = new_obj("Head", bm, [M["face"]])
	# the face: the sheet's front head view projected straight on (its eyes on EYE_Z, its chin on the chin)
	me = ob.data
	uv = me.uv_layers.new(name="UVMap")
	tex_w, tex_h = 420.0, 467.0  # kagari_face.png: the sheet's head panel
	k = 2.45  # head panel px per body px (the sheet: 2.75, eye line to chin 100 vs 36; drawn a little bigger so the eyes read at iso size)
	for poly in me.polygons:
		for li in poly.loop_indices:
			co = me.vertices[me.loops[li].vertex_index].co
			px = 215 + (co.x / S) * k
			py = 325 + ((EYE_Z - co.z) / S) * k
			uv.data[li].uv = (px / tex_w, 1.0 - py / tex_h)
	return ob


def hair(M):
	"""The bob: a shell around the skull with clump ridges, a ragged hem, straight ragged bangs, the face window open."""
	bm = bmesh.new()
	n = 40
	# (z, half width, front depth, back depth): the poofy bob, widest at the cheeks
	prof = [(Z(22), 0.020, 0.016, 0.020), (Z(30), 0.080, 0.066, 0.090), (Z(50), 0.120, 0.090, 0.120),
		(Z(80), 0.140, 0.092, 0.136), (Z(90), 0.143, 0.092, 0.139), (Z(104), 0.146, 0.092, 0.141), (Z(118), 0.147, 0.090, 0.142), (Z(140), 0.146, 0.090, 0.140),
		(Z(170), 0.138, 0.088, 0.134), (Z(196), 0.126, 0.084, 0.124)]
	BANG_Z = Z(119)
	WIN = math.radians(60)  # the face window's half angle
	grid = []
	for j, (z, rx, ryf, ryb) in enumerate(prof):
		row = []
		for i in range(n):
			a = 2 * math.pi * i / n  # 0 = the front
			s, c = math.sin(a), math.cos(a)
			ridge = 1.0 + 0.045 * (abs(math.sin(a * 9.0)) ** 0.6 - 0.5) * (j / len(prof))  # clumps grow towards the hem
			ry = ryf if c > 0 else ryb
			cy = 0.010
			back = min(max((Z(104) - z) / (Z(104) - Z(140)), 0.0), 1.0)  # below the bangs the bob's sides ease back behind
			cy = 0.010 + 0.025 * back  # the cheeks (the face reads at 3/4), from the brow line down
			ry = ry - (0.018 if c > 0 else 0.025) * back
			zz = z
			if j == len(prof) - 1:  # the ragged hem: points and notches
				zz += (0.0 if i % 2 == 0 else 0.020) + (0.008 if i % 4 == 1 else 0.0)
			row.append(bm.verts.new((rx * s * ridge, cy - ry * c * ridge, zz)))
		grid.append(row)
	faces = []
	for j in range(len(grid) - 1):
		for i in range(n):
			a = 2 * math.pi * (i + 0.5) / n
			front = abs(math.atan2(math.sin(a), math.cos(a))) < WIN
			zc = (prof[j][0] + prof[j + 1][0]) / 2
			if front and zc < BANG_Z:
				continue  # the face window
			faces.append(bm.faces.new((grid[j][i], grid[j][(i + 1) % n], grid[j + 1][(i + 1) % n], grid[j + 1][i])))
	top = bm.verts.new((0, 0.012, Z(18)))
	for i in range(n):
		faces.append(bm.faces.new((grid[0][(i + 1) % n], grid[0][i], top)))
	bm.normal_update()
	# the bangs: a curtain from the shell down to just above the eyes, ragged straight cut, curving with the forehead
	bn = 14
	brow = []
	for i in range(bn + 1):
		t = -1 + 2 * i / bn
		a = t * WIN * 1.05
		up, low = [], []
		x = 0.098 * math.sin(a)
		y = 0.010 - 0.090 * math.cos(a)
		cut = Z(119) - (0.006 if i % 2 else 0.0) - (0.004 if i % 3 == 0 else 0.0) + 0.010 * abs(t) ** 2
		brow.append((bm.verts.new((x, y, Z(70))), bm.verts.new((x * 0.97, y + 0.004, cut))))
	for a, b in zip(brow, brow[1:]):
		faces.append(bm.faces.new((a[0], b[0], b[1], a[1])))
	# the side locks: two flat clumps in front of the cheeks, down to the chin
	for k in (-1, 1):
		v = [bm.verts.new(p) for p in [(k * 0.100, -0.050, Z(104)), (k * 0.124, -0.026, Z(104)),
			(k * 0.116, -0.028, Z(188)), (k * 0.098, -0.044, Z(180))]]
		faces.append(bm.faces.new(v if k > 0 else list(reversed(v))))
	# the highlight band: the clumps' upper front catch the light
	for f in faces:
		c = f.calc_center_median()
		f.material_index = 1 if (Z(92) < c.z < Z(80) and c.y < -0.03) else 0
	ob = new_obj("Hair", bm, [M["hair"], M["hair_hi"]])
	# one double-sided shell, no solidify: a thickened shell's inner wall grew the game's outline mesh (Mesh.create_outline)
	# inwards, over the face
	return ob


def ahoge(M):
	bm = bmesh.new()
	pts = [(0.000, 0.012, Z(26), 0.012), (0.006, 0.018, Z(12), 0.010), (0.018, 0.020, Z(4), 0.008), (0.032, 0.016, Z(6), 0.006),
		(0.038, 0.010, Z(14), 0.002)]
	loft(bm, [(x, y, z, r, r * 0.6) for (x, y, z, r) in pts], n=6, mat=0)
	return new_obj("Ahoge", bm, [M["hair"]])


def details(M):
	bm = bmesh.new()
	# the belt buckle and the dog tag on its chain
	for (cx, cy, cz, sx, sy, sz) in [(0.0, -0.066, Z(338), 0.026, 0.006, 0.016), (0.0, -0.094, Z(252), 0.016, 0.006, 0.026)]:
		for v in bmesh.ops.create_cube(bm, size=1.0)["verts"]:
			v.co = Vector((cx + v.co.x * sx, cy + v.co.y * sy, cz + v.co.z * sz))
	chain = []
	for i in range(11):
		t = -1 + 2 * i / 10
		chain.append((t * 0.034, -0.040 - 0.050 * (1 - t * t), Z(205) - (Z(205) - Z(240)) * (1 - t * t)))
	for a, b in zip(chain, chain[1:]):
		va = [bm.verts.new((a[0], a[1], a[2] + d)) for d in (0.0015, -0.0015)]
		vb = [bm.verts.new((b[0], b[1], b[2] + d)) for d in (0.0015, -0.0015)]
		bm.faces.new((va[0], vb[0], vb[1], va[1]))
	return new_obj("Details", bm, [M["metal"]])


def build():
	bpy.ops.wm.read_factory_settings(use_empty=True)
	M = {k: material(k) for k in COL}
	M["face"] = material("face", FACE_TEX)
	parts = [torso(M), neck(M), head(M), hair(M), ahoge(M), details(M)]
	for s in (-1, 1):
		parts += [leg(M, s), boot(M, s), arm(M, s)]
	for ob in parts:
		for p in ob.data.polygons:
			p.use_smooth = False
	# the head leans back a little about the neck (HEAD_TILT): the iso camera looks down 30 degrees, and upright the bangs
	# hid the eyes (the old chibi's face plane leans back for the same reason, Chibi.FACE_TILT)
	pivot = Matrix.Translation((0, 0, Z(180)))
	tilt = pivot @ Matrix.Rotation(math.radians(-HEAD_TILT), 4, "X") @ pivot.inverted()
	for ob in parts:
		if ob.name in ("Head", "Hair", "Ahoge"):
			ob.data.transform(tilt)
	root = bpy.data.objects.new("Kagari", None)
	bpy.context.collection.objects.link(root)
	for ob in parts:
		ob.parent = root
	return root, parts


def tri_count(parts):
	dg = bpy.context.evaluated_depsgraph_get()
	t = 0
	for ob in parts:
		me = ob.evaluated_get(dg).to_mesh()
		t += sum(len(p.vertices) - 2 for p in me.polygons)
		ob.evaluated_get(dg).to_mesh_clear()
	return t


def render(parts):
	os.makedirs(SHOTS, exist_ok=True)
	sc = bpy.context.scene
	sc.render.engine = "BLENDER_WORKBENCH"
	sh = sc.display.shading
	sh.light = "STUDIO"
	sh.color_type = "TEXTURE"
	sh.show_object_outline = True
	sh.object_outline_color = (0.05, 0.04, 0.06)
	sc.render.resolution_x, sc.render.resolution_y = 600, 900
	sc.render.film_transparent = False
	sc.world = bpy.data.worlds.new("w")
	sh.background_type = "VIEWPORT"
	sh.background_color = (0.09, 0.09, 0.10)
	cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
	sc.collection.objects.link(cam)
	cam.data.type = "ORTHO"
	cam.data.ortho_scale = 1.30
	sc.camera = cam
	for name, yaw in [("front", 0), ("34", 35), ("side", 90), ("back", 180)]:
		a = math.radians(yaw)
		cam.location = (4 * math.sin(a), -4 * math.cos(a), 0.62)
		cam.rotation_euler = (math.radians(90), 0, a)
		sc.render.filepath = os.path.join(SHOTS, "kagari_%s.png" % name)
		bpy.ops.render.render(write_still=True)
	cam.data.ortho_scale = 0.50
	for name, yaw, pitch in [("head_front", 0, 0), ("head_34", 35, 0), ("head_iso", 45, 30)]:
		a, b = math.radians(yaw), math.radians(pitch)
		cam.location = (4 * math.sin(a) * math.cos(b), -4 * math.cos(a) * math.cos(b), Z(110) + 4 * math.sin(b))
		cam.rotation_euler = (math.radians(90 - pitch), 0, a)
		sc.render.filepath = os.path.join(SHOTS, "kagari_%s.png" % name)
		bpy.ops.render.render(write_still=True)


if __name__ == "__main__":
	args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
	os.makedirs(OUT, exist_ok=True)
	root, parts = build()
	print("KAGARI tris:", tri_count(parts))
	bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, "src", "kagari.blend"))
	bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, "kagari.glb"), export_apply=True)
	if "--render" in args:
		render(parts)
