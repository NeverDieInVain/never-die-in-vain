class_name CarrierOcean
extends Node3D
## The open sea round the TSF carrier (shaders/carrier_ocean.gdshader). ONE mesh: a square grid whose spacing
## grows smoothly outward from its centre (3 m under the camera to ~400 m at its 11 km edge), kept under the
## camera. One continuous surface, so no ring seams, T-junction cracks or overlapping rings to z-fight (the
## Developer 2026-10-18: "sea also has some clips/seams"); the swell fades out smoothly with distance in the
## shader rather than per ring. The shader also cuts the sea away inside the hull's waterline (the ship at this
## node's parent's origin, bow -Z) and draws the bow wave, Kelvin wake and churned wake.

const HALF := 80  # cells from the centre to an edge (161 x 161 vertices: ~51k triangles)
const SPACE := 3.0  # m: the spacing under the camera
const GROW := 0.07  # the spacing grows by e^GROW a cell: 11.5 km to the edge
const SNAP := 6.0  # m: the grid moves with the camera in steps of this (its inner vertices stay put in the world)

var mesh_i: MeshInstance3D
var _mat: ShaderMaterial


func _ready() -> void:
	mesh_i = MeshInstance3D.new()
	mesh_i.mesh = _grid()
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://shaders/carrier_ocean.gdshader")
	_mat.set_shader_parameter("ripple_tex", load("res://assets/naval/tsf_carrier/tex/ripple.png"))
	_mat.set_shader_parameter("water_tex", load(Sea.WATER_TEX))  # (WATER v2: shaders/water.gdshaderinc)
	_mat.set_shader_parameter("water_q", Sea.quality_for_gfx())
	mesh_i.material_override = _mat
	var r := _f(HALF)
	mesh_i.custom_aabb = AABB(Vector3(-r, -10.0, -r), Vector3(r * 2.0, 20.0, r * 2.0))
	mesh_i.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mesh_i)


## A shader parameter (sun_dir, light_tint, sky_col, deep_col, crest_col, ship_speed, waves...).
func set_param(p: String, v: Variant) -> void:
	_mat.set_shader_parameter(p, v)


## Keep the grid under the camera.
func follow(at: Vector3) -> void:
	mesh_i.global_position = Vector3(snappedf(at.x, SNAP), 0.0, snappedf(at.z, SNAP))


## Cell index -> metres from the centre (odd: the same both ways).
static func _f(u: float) -> float:
	var a := SPACE / GROW
	return signf(u) * a * (exp(GROW * absf(u)) - 1.0)


func _grid() -> ArrayMesh:
	var n := HALF * 2 + 1
	var verts := PackedVector3Array()
	var idx := PackedInt32Array()
	verts.resize(n * n)
	for j in n:
		var z := _f(j - HALF)
		for i in n:
			verts[j * n + i] = Vector3(_f(i - HALF), 0.0, z)
	for j in n - 1:
		for i in n - 1:
			var a := j * n + i
			var b := a + 1
			var c := a + n
			var d := c + 1
			idx.append_array([a, b, c, b, d, c])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return m
