extends RefCounted
## ASHFALL's distant city. Both belts and the low ground close in one opaque surface.
## Work in radians around a unit circle so the silhouette survives view-distance changes.
const SKYLINE := preload("res://shaders/ashfall_horizon.gdshader")
const QUAY := 96
var rng := RandomNumberGenerator.new()
var vertices := PackedVector3Array()
var faces := PackedVector2Array()
var values := PackedColorArray()
var indices := PackedInt32Array()


static func create(env: Environment) -> MeshInstance3D:
	var ring := MeshInstance3D.new()
	ring.name = "AshfallSkyline"
	ring.mesh = new()._build()
	var mat := ShaderMaterial.new()
	mat.shader = SKYLINE
	if env:
		mat.set_shader_parameter("haze_col", env.fog_light_color)
	ring.material_override = mat
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# The vertex shader follows the active camera, including the sensor view.
	ring.custom_aabb = AABB(Vector3(-1.0e6, -1.0e5, -1.0e6), Vector3(2.0e6, 2.0e5, 2.0e6))
	return ring


func _build() -> ArrayMesh:
	rng.seed = 0xA5FA11
	_belt(0)
	_belt(1)
	# A continuous bed of debris below the broken blocks. The skirt hides the
	# edge of the drawn terrain from high above the city.
	for i in QUAY:
		var a := TAU * i / QUAY
		var b := TAU * (i + 1) / QUAY
		var p := Vector3(sin(a), 0.0, -cos(a))
		var q := Vector3(sin(b), 0.0, -cos(b))
		_quad(p + Vector3.DOWN * 0.35, q + Vector3.DOWN * 0.35,
				q + Vector3.UP * 0.003, p + Vector3.UP * 0.003, Color(1, 1, 0), 0.0, 0.0)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_TEX_UV] = faces
	arrays[Mesh.ARRAY_COLOR] = values
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _belt(layer: int) -> void:
	# Offset the two district plans. The lower stretches leave clear gaps
	# between groups of towers, with a few long half-collapsed estates below.
	var a := -0.009
	while a < TAU:
		var core := pow(maxf(0.0, 0.54 + 0.30 * sin(11.0 * a + layer * 2.3)
				+ 0.22 * sin(23.0 * a + layer * 3.7) + 0.12 * cos(5.0 * a)), 1.6)
		var tall := rng.randf() < 0.11 + 0.49 * core
		var width := rng.randf_range(0.007, 0.017) if tall else rng.randf_range(0.012, 0.031)
		width *= 1.0 - layer * 0.25
		var height := rng.randf_range(0.006, 0.017) + core * 0.009
		if tall:
			height += rng.randf_range(0.007, 0.021) + 0.023 * core
		height *= 0.79 + layer * 0.45
		var lean := 0.0
		if rng.randf() < (0.26 if tall else 0.12):
			lean = rng.randf_range(0.08, 0.36) * (-1.0 if rng.randf() < 0.5 else 1.0)
		# Per-block value and depth break up overlapping buildings in the same belt.
		var tone := Color(layer, rng.randf(), rng.randf_range(0.1, 0.96))
		var side := rng.randf_range(0.14, 0.44) * (-1.0 if rng.randf() < 0.5 else 1.0)
		var dir := Vector3(sin(a), 0.0, -cos(a))
		var step_x := Vector3(cos(a), -lean, sin(a)) * width
		var step_y := Vector3(lean * cos(a), 1.0, lean * sin(a))
		var wall := Transform3D(step_x, step_y, dir, dir)
		var cut := rng.randf_range(0.09, 0.32) if rng.randf() < 0.7 else 0.0
		var h := height * (1.0 - cut)
		var slope := rng.randf_range(-0.13, 0.13) * h if cut > 0.0 else 0.0
		_panel(wall, -0.5, 0.5, -0.008, h + slope, h - slope, tone, side)
		if cut > 0.0:
			# Sheared roof, a remnant of one stair core, sometimes an exposed column.
			var sign_x := -1.0 if slope > 0.0 else 1.0
			var span := rng.randf_range(0.21, 0.72)
			_panel(wall, sign_x * (0.5 - span), sign_x * 0.5, h - absf(slope),
					height * rng.randf_range(0.87, 1.0), height, tone, side)
			if tall and rng.randf() < 0.48:
				var tip := height * rng.randf_range(0.8, 1.11)
				_panel(wall, -0.42 * sign_x, -0.32 * sign_x, h - absf(slope), tip, tip, tone, side)
		a += width * rng.randf_range(0.64, 1.06)


func _panel(wall: Transform3D, l: float, r: float, bottom: float, top_l: float,
		top_r: float, tone: Color, side: float) -> void:
	# Keep the side plane aligned through each piece of the broken top.
	var edge := signf(side) * (0.5 - absf(side))
	_quad(wall * Vector3(l, bottom, 0), wall * Vector3(r, bottom, 0),
			wall * Vector3(r, top_r, 0), wall * Vector3(l, top_l, 0), tone,
			(l - edge) * signf(side), (r - edge) * signf(side))


func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, tone: Color, l: float, r: float) -> void:
	var start := vertices.size()
	for point in [a, b, c, d]:
		vertices.append(point)
		values.append(tone)
		faces.append(Vector2(l if point == a or point == d else r, point.y))
	for corner in [0, 1, 2, 0, 2, 3]:
		indices.append(start + corner)
