class_name ImpactPits
extends Node3D
## THE ARMY'S CRATERS (the Developer 2026-12-10: "explosions from allied units e.g. artillery, rockets produce a small low
## performance cost impact crater with a bit of debris"): where a 155 mm shell, a rocket or a mortar bomb lands, a small 3D
## crater is left in the ground (a raised, ragged lip of thrown-out earth round a scorched floor) with a few bits of debris
## lying round it (clods, stones, a scrap of casing). Game.gore.pit(at, kind) -> pit().
##
## Cheap: two MultiMeshes (one draw call each), written once when a round lands and never touched again; a fixed ring of
## MAX_PITS (the oldest recycled), each pit owning DEB_PER debris slots. Nothing per frame. The shader drops a pit past
## PIT_CULL m from the camera and its debris past DEB_CULL m (its vertices collapsed: nothing rasterised). PARTICLES (Gore.fx_k)
## shortens the ring (POTATO ~a fifth of the pits) and the debris per pit. The lip can't dig into the ground (the terrain
## would hide it), so the crater is all above: the lip stands up round a floor at ground level, shaded so it reads as a bowl.
## Under the world root (world coordinates, as Gore).

const MAX_PITS := 160
const DEB_PER := 8
const PIT_CULL := 1600.0
const DEB_CULL := 520.0
const MAKE_R := 2600.0  # m from the camera: a round landing further off leaves no pit (nobody would see it made)
## Per kind (ShellImpact.SHELL / ROCKET / MORTAR / NAVAL): the lip's radius (m), its height (m), debris pieces (FULL), the debris'
## size (m), and how far out they lie (x the radius).
const KINDS := {
	# (a little over life size: at a TSF's eye height a true 155 mm hole, 4 m across, is a speck among the map's own shell holes)
	1: {"r": 3.6, "h": 0.9, "deb": 8, "ds": 0.8, "out": 2.4},  # 155 mm HE: a deep, wide bowl, heavy clods
	2: {"r": 2.9, "h": 0.6, "deb": 7, "ds": 0.65, "out": 2.8},  # a rocket: shallower and scorched, more scrap flung wider
	3: {"r": 1.7, "h": 0.4, "deb": 4, "ds": 0.45, "out": 2.0},  # a mortar bomb: small
	4: {"r": 9.0, "h": 2.4, "deb": 8, "ds": 1.8, "out": 2.5},  # a 46 cm battleship shell: a great bowl, boulders of earth
}
const EARTH := Color(0.36, 0.28, 0.18)  # (the pit mesh's crest colour: the shader keeps each vertex's brightness against it, in the ground's colour)
const HIDDEN := Transform3D(Basis(Vector3(0.0001, 0, 0), Vector3(0, 0.0001, 0), Vector3(0, 0, 0.0001)), Vector3(0, -10000, 0))

var _pit_mm: MultiMesh
var _deb_mm: MultiMesh
var _next := 0
var _n := MAX_PITS  # the ring in use (PARTICLES)
var made := 0  # (tests: pits made so far)
static var log_on := "--pitlog" in OS.get_cmdline_user_args()


func _ready() -> void:
	var sh := Shader.new()
	sh.code = SHADER
	_pit_mm = _new_mm(_pit_mesh(), MAX_PITS, sh, PIT_CULL)
	_deb_mm = _new_mm(_debris_mesh(), MAX_PITS * DEB_PER, sh, DEB_CULL)


func _new_mm(mesh: Mesh, n: int, sh: Shader, cull: float) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true  # (a pit's ground colour, _ground_look: rgb linear, a 1 to use it)
	mm.mesh = mesh
	mm.instance_count = n
	for i in n:
		mm.set_instance_transform(i, HIDDEN)
		mm.set_instance_color(i, Color.WHITE)
		mm.set_instance_custom_data(i, Color(0, 0, 0, 0))
	var mat := ShaderMaterial.new()
	mat.shader = sh
	mat.set_shader_parameter("cull", cull)
	var el := EARTH.srgb_to_linear()
	mat.set_shader_parameter("earth_l", el.r * 0.2126 + el.g * 0.7152 + el.b * 0.0722)
	mat.set_shader_parameter("ragged", 1.0 if mesh.get_meta("pit", false) else 0.0)
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = mat
	mi.custom_aabb = AABB(Vector3(-20000, -1000, -20000), Vector3(40000, 3000, 40000))
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(mi)
	return mm


## A crater of `kind` (1 a 155 mm shell, 2 a rocket, 3 a mortar bomb, 4 a 46 cm shell) where a round landed at `at` (the ground under it).
## `dir`: the way it was flying (the debris thrown more that way); zero: any way.
## Returns false if it made none (too far off, in water, on a roof): the caller's flat scorch decal instead.
func pit(at: Vector3, kind: int, dir := Vector3.ZERO) -> bool:
	if not KINDS.has(kind):
		return false
	var c := ShellImpact.cam_pos()
	if Vector2(at.x - c.x, at.z - c.z).length() > MAKE_R:
		return false
	if Terrain.water_depth(at.x, at.z) > 0.0:
		return false  # (into the sea or a river: no crater)
	var gh := Terrain.ground(Vector3(at.x, at.y + 1.0, at.z))
	var h0 := Terrain.height(at.x, at.z)
	if gh > h0 + 1.5:
		return false  # (on a roof, a deck, a bridge: not a hole in the ground)
	var q := clampf(Gore.fx_k, 0.0, 1.0)
	var n := clampi(int(round(MAX_PITS * q)), 24, MAX_PITS)
	if n != _n:
		_resize(n)
	var k: Dictionary = KINDS[kind]
	var r := float(k["r"]) * randf_range(0.85, 1.15)
	var h := float(k["h"]) * randf_range(0.8, 1.2)
	var nrm := Terrain.normal(at.x, at.z)
	var f := Vector3(cos(randf() * TAU), 0.0, sin(randf() * TAU))
	var z := (f - nrm * f.dot(nrm)).normalized()
	var x := nrm.cross(z)
	var i := _next
	_next = (_next + 1) % _n
	var s := randf_range(0.9, 1.1)  # (a little out of round)
	_pit_mm.set_instance_transform(i, Transform3D(Basis(x * r * s, nrm * h, z * r / s), Vector3(at.x, gh + 0.03, at.z)))
	var look := _ground_look(at, nrm)
	var tint := randf_range(0.85, 1.1)
	var col := Color(1.0, 1.0, 1.0) * tint
	_pit_mm.set_instance_custom_data(i, look[0])  # (the ground it was dug out of: sand, rock, concrete, loam; earth its own palette)
	if kind == 2:
		col = Color(0.72, 0.68, 0.64) * tint  # (a rocket's: more scorched)
	col.a = 1.0
	_pit_mm.set_instance_color(i, col)
	# The debris: clods and stones thrown out over the lip, a scrap of the casing; more of it the way the round came in
	var nd := int(round(float(k["deb"]) * maxf(q, 0.25)))
	var flat := Vector3(dir.x, 0.0, dir.z)
	var lean := flat.normalized() if flat.length() > 0.1 else Vector3.ZERO
	for j in DEB_PER:
		var di := i * DEB_PER + j
		if j >= nd:
			_deb_mm.set_instance_transform(di, HIDDEN)
			continue
		var a := randf() * TAU
		var o := Vector3(cos(a), 0.0, sin(a))
		if lean != Vector3.ZERO and randf() < 0.45:
			o = (o * 0.6 + lean).normalized()
		var dd := r * randf_range(0.95, float(k["out"]))
		var p := Vector3(at.x, 0.0, at.z) + o * dd
		var ds := float(k["ds"]) * randf_range(0.5, 1.3)
		var what := randf()
		var dc: Color
		var sc: Vector3
		if what < (0.28 if kind == 2 else 0.12):
			# a scrap of casing: flat, long, dark and burnt
			var g := randf_range(0.12, 0.18)
			dc = Color(g * 1.1, g, g * 0.9)
			sc = Vector3(ds * 1.4, ds * 0.18, ds * 0.6)
		elif what < float(look[2]):
			# a stone: greyer, squarer (on rock and in town most of what's thrown out)
			var g := randf_range(0.3, 0.4)
			dc = Color(g, g * 0.96, g * 0.9)
			sc = Vector3(ds * 0.8, ds * 0.6, ds * 0.7)
		else:
			# a clod of what the ground is: dark, lumpy
			dc = (look[1] as Color) * randf_range(0.8, 1.15)
			sc = Vector3(ds, ds * 0.55, ds * 0.85)
		var b := Basis(Quaternion(Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)).normalized(), randf() * TAU)).scaled(sc)
		_deb_mm.set_instance_transform(di, Transform3D(b, Vector3(p.x, Terrain.height(p.x, p.z) + sc.y * 0.25, p.z)))
		_deb_mm.set_instance_color(di, dc.srgb_to_linear())
	made += 1
	if log_on:
		LogBatch.out("PIT %d kind %d at (%.0f, %.1f, %.0f) r %.1f h %.2f, %d debris, ring %d" % [made, kind, at.x, gh, at.z, r, h, nd, _n])
	return true


## What the ground here is, for a crater dug out of it (the Developer 2026-12-10: "some places are more rocky, probably match
## them"): [the pit's ground colour (linear, the crest's; a 0: the earth palette as it is), a clod's colour (sRGB), the share of the debris that's stones].
## As the ground's shaders paint it, near enough: the town's paving, the desert's and the beach's sand, bare rock on the
## steep ground (from a gentler slope up a mountain zone's heights, as terrain_pl's mtn_paint), forest loam, else earth.
static func _ground_look(at: Vector3, nrm: Vector3) -> Array:
	var zd: Dictionary = Terrain.zone_data
	var slope := 1.0 - nrm.y
	var mt: Dictionary = zd.get("mountain", {})
	var alt := smoothstep(float(mt.get("alt0", 150.0)), float(mt.get("alt1", 500.0)), at.y) if not mt.is_empty() else 0.0
	var want: Color  # (the crest's colour, sRGB: thrown-out ground, a little darker and fresher than the top)
	var clod: Color
	var stones := 0.55
	if slope > lerpf(0.3, 0.17, alt) or Terrain.beach_rock_at(at.x, at.z) > 0.5:
		want = Color(0.5, 0.49, 0.46)  # (rock: grey broken stone)
		clod = Color(0.36, 0.35, 0.33)
		stones = 0.85
	elif Terrain.ground_kind(at.x, at.z) == "asphalt":
		want = Color(0.52, 0.51, 0.48)  # (paving, a road: concrete rubble round a dark hole)
		clod = Color(0.42, 0.41, 0.39)
		stones = 0.8
	elif zd.has("dustbowl"):
		want = Color(0.6, 0.48, 0.32)  # (the desert: ochre dust)
		clod = Color(0.5, 0.4, 0.27)
		stones = 0.3
	elif Terrain.sand_at(at.x, at.z) > 0.4 or (Terrain.has_sea() and at.y - Terrain.sea_level < 6.0 and Terrain.zone_at(at.x, at.z).g < 0.5):
		want = Color(0.66, 0.6, 0.45)  # (the beach: pale sand)
		clod = Color(0.55, 0.5, 0.37)
		stones = 0.2
	elif Terrain.zone_at(at.x, at.z).a > 0.5:
		want = Color(0.27, 0.21, 0.13)  # (under the trees: dark loam)
		clod = Color(0.17, 0.13, 0.08)
	else:
		return [Color(0, 0, 0, 0), Color(0.22, 0.176, 0.132), 0.55]  # (earth: the pit's own palette)
	var w := want.srgb_to_linear()
	w.a = 1.0
	return [w, clod, stones]


func _resize(n: int) -> void:
	for i in range(n, _n):
		_pit_mm.set_instance_transform(i, HIDDEN)
		for j in DEB_PER:
			_deb_mm.set_instance_transform(i * DEB_PER + j, HIDDEN)
	_n = n
	_next = _next % _n


## The crater: a ragged lip of thrown-out earth round a scorched floor (unit radius at the crest, unit height), its outer
## skirt going down under the ground. Colours in the vertex colour: the floor burnt black-brown, the inner wall dark earth,
## the crest fresh pale earth, the apron fading darker.
static func _pit_mesh() -> ArrayMesh:
	const SEG := 18
	# rings: radius, height, colour
	var rings := [
		[0.0, 0.02, Color(0.07, 0.055, 0.04)],
		[0.42, 0.03, Color(0.1, 0.08, 0.06)],
		[0.72, 0.3, Color(0.2, 0.15, 0.1)],
		[1.0, 1.0, Color(0.36, 0.28, 0.18)],
		[1.25, 0.36, Color(0.29, 0.23, 0.14)],
		[1.55, 0.06, Color(0.25, 0.21, 0.11)],
		[1.85, -0.3, Color(0.23, 0.2, 0.1)],
	]
	var rng := RandomNumberGenerator.new()
	rng.seed = 155
	var jr := PackedFloat32Array()  # per segment: a ragged lip (radius and height)
	var jh := PackedFloat32Array()
	for s in SEG:
		jr.append(rng.randf_range(0.88, 1.12))
		jh.append(rng.randf_range(0.7, 1.25))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pts := []  # [ring][seg] -> [pos, col]
	for ri in rings.size():
		var row := []
		var rr: float = rings[ri][0]
		var hh: float = rings[ri][1]
		for s in SEG:
			var a := TAU * float(s) / SEG
			var rad := rr * (jr[s] if ri >= 2 else 1.0)
			var y := hh * (jh[s] if ri >= 2 and ri <= 5 else 1.0)
			var cj: Color = (rings[ri][2] as Color).srgb_to_linear() * rng.randf_range(0.85, 1.12)
			cj.a = 1.0
			row.append([Vector3(cos(a) * rad, y, sin(a) * rad), cj])
		pts.append(row)
	for ri in rings.size() - 1:
		for s in SEG:
			var s2 := (s + 1) % SEG
			var a0: Array = pts[ri][s]
			var a1: Array = pts[ri][s2]
			var b0: Array = pts[ri + 1][s]
			var b1: Array = pts[ri + 1][s2]
			_tri(st, a0, b0, b1)  # (Godot's front faces: clockwise seen from the front)
			if ri > 0:
				_tri(st, a0, b1, a1)
	st.generate_normals()
	var m := st.commit()
	m.set_meta("pit", true)
	return m


static func _tri(st: SurfaceTool, a: Array, b: Array, c: Array) -> void:
	for v in [a, b, c]:
		st.set_color(v[1])
		st.add_vertex(v[0])


## A lump (a squashed, jittered octahedron, flat-shaded: 8 faces): clods, stones and scrap are this scaled per instance.
static func _debris_mesh() -> ArrayMesh:
	var v := [Vector3(1, 0.1, 0.1), Vector3(-0.9, -0.05, 0.15), Vector3(0.1, 1, -0.1), Vector3(-0.05, -0.8, 0.05), Vector3(0.15, 0.05, 1), Vector3(-0.1, 0.1, -0.95)]
	var faces := [[0, 2, 4], [2, 1, 4], [1, 3, 4], [3, 0, 4], [2, 0, 5], [1, 2, 5], [3, 1, 5], [0, 3, 5]]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for f in faces:
		var a: Vector3 = v[f[0]] * 0.5
		var b: Vector3 = v[f[1]] * 0.5
		var c: Vector3 = v[f[2]] * 0.5
		var nn := (c - a).cross(b - a).normalized()
		for p in [a, b, c]:
			st.set_normal(nn)
			st.set_color(Color.WHITE)
			st.add_vertex(p)
	return st.commit()


## Unshaded with its own light (as Gore's marks): the engine's sky ambient washed the dark earth out to a pale blue-grey,
## and the painterly ground isn't lit by it either. A key light from high up, a soft fill.
const SHADER := """shader_type spatial;
render_mode cull_back, unshaded;
global uniform vec4 wx_ground;  // z: how dark it is (Weather.dark)
uniform float cull = 1500.0;
uniform vec3 key = vec3(0.35, 0.85, 0.4);
uniform float earth_l = 0.06;  // (EARTH's luminance, linear: a vertex's brightness against the crest's)
uniform float ragged = 0.0;  // (the crater: its thrown-earth apron broken off raggedly into the ground, not a clean rim)
varying vec3 v_n;
varying vec3 v_w;
varying float v_r;
float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
void vertex() {
	if (INSTANCE_CUSTOM.a > 0.5) {  // (a pit in sand, rock, paving, loam: the mesh's light and dark, in that ground's colour)
		COLOR.rgb = INSTANCE_CUSTOM.rgb * (dot(COLOR.rgb, vec3(0.2126, 0.7152, 0.0722)) / earth_l);
	}
	v_n = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_r = length(VERTEX.xz);
	vec3 o = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	if (distance(o, CAMERA_POSITION_WORLD) > cull) {
		VERTEX = vec3(0.0);  // (past its range: collapsed, nothing drawn)
	}
}
void fragment() {
	float l = 0.5 + 0.7 * max(dot(normalize(v_n), normalize(key)), 0.0);
	// (clods and grit: a little lumpy colour, so the thrown earth isn't one smooth plastic sheet)
	float g = 0.62 * vnoise(v_w.xz * 1.7) + 0.38 * vnoise(v_w.xz * 5.3 + v_w.y);
	if (ragged > 0.5 && v_r > 1.05 + 0.7 * vnoise(v_w.xz * 0.6) + 0.25 * g) {
		discard;
	}
	ALBEDO = COLOR.rgb * l * (0.7 + 0.6 * g) * (1.0 - wx_ground.z);
}
"""
