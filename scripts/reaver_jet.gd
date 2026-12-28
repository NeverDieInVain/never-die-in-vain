class_name ReaverJet
extends Node3D
## One of the Reaver's exhausts (scripts/reaver.gd): the fleshy nozzle and its plume. Codex's, from its flight range
## (NDIV - Unreal/ReaverFlight/game/jet.gd, 2026-12-22); here the plume stops at the real ground (ground_y), and it's TWO meshes,
## the nozzle and the flame, the same two for all four exhausts (it was 16 each: 64 of the Reaver's 65 draws).
const MOUTH := 0.69
var output := 0.0
var age := 0.0
var flame: MeshInstance3D
var light: OmniLight3D
static var ground_y := -1.0e9  # (render space: the ground under it, Reaver._process)
static var _shell: ArrayMesh
static var _plume: ArrayMesh
static var _shell_mat: ShaderMaterial
static var _plume_mat: StandardMaterial3D


## A cylinder or a capsule along +Z, in the arrays, one colour (a: how much of it glows, or the flame's opacity).
static func _add(arr: Array, shape: PrimitiveMesh, at: Vector3, tint: Color, a: float) -> void:
	var src := shape.get_mesh_arrays()
	var turn := Basis(Vector3.RIGHT, PI * 0.5)
	var base: int = arr[0].size()
	var vs: PackedVector3Array = src[Mesh.ARRAY_VERTEX]
	var ns: PackedVector3Array = src[Mesh.ARRAY_NORMAL]
	var c := tint.srgb_to_linear()
	c.a = a
	for i in vs.size():
		arr[0].append(turn * vs[i] + at)
		arr[1].append(turn * ns[i])
		arr[2].append(c)
	for i in src[Mesh.ARRAY_INDEX]:
		arr[3].append(base + i)


static func _tube(arr: Array, z: float, h: float, r: float, r2: float, tint: Color, a: float) -> void:
	var m := CylinderMesh.new()
	m.height = h
	m.top_radius = r2
	m.bottom_radius = r
	m.radial_segments = 24
	m.rings = 1
	_add(arr, m, Vector3(0, 0, z), tint, a)


static func _mesh(arr: Array) -> ArrayMesh:
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = arr[0]
	out[Mesh.ARRAY_NORMAL] = arr[1]
	out[Mesh.ARRAY_COLOR] = arr[2]
	out[Mesh.ARRAY_INDEX] = arr[3]
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out)
	return m


static func _build() -> void:
	var rim := Color("6b2521")
	var enamel := Color("ba7351")
	var a := [PackedVector3Array(), PackedVector3Array(), PackedColorArray(), PackedInt32Array()]
	_tube(a, -0.15, 1.13, 0.43, 0.65, rim, 0.12 / 1.25)
	_tube(a, 0.4, 0.52, 0.66, 0.73, enamel, 0.09 / 1.25)
	_tube(a, 0.64, 0.08, 0.648, 0.646, Color("35151e"), 0.08 / 1.25)
	_tube(a, MOUTH - 0.02, 0.04, 0.522, 0.527, Color("f45127"), 1.0)
	var petal := CapsuleMesh.new()
	petal.radius = 0.109
	petal.height = 0.94
	petal.radial_segments = 6
	petal.rings = 2
	for i in 9:
		var an := TAU * i / 9.0
		_add(a, petal, Vector3(cos(an) * 0.65, sin(an) * 0.65, 0.22), rim if i % 3 == 0 else enamel, (0.12 if i % 3 == 0 else 0.09) / 1.25)
	_shell = _mesh(a)
	_shell_mat = ShaderMaterial.new()
	_shell_mat.shader = load("res://shaders/reaver_jet.gdshader")
	# The flame: three cones one in another, 1 long from the mouth (z 0), added up.
	var f := [PackedVector3Array(), PackedVector3Array(), PackedColorArray(), PackedInt32Array()]
	for j in 3:
		var h: float = [1.0, 0.74, 0.49][j]
		var w: float = [1.1, 0.96, 0.77][j]
		_tube(f, h * 0.5, h, 0.52 * w, 0.006 * w, [Color("ff3712"), Color("ff7929"), Color("fff9c8")][j], [0.25, 0.64, 1.0][j])
	_plume = _mesh(f)
	_plume_mat = StandardMaterial3D.new()
	_plume_mat.vertex_color_use_as_albedo = true
	_plume_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_plume_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_plume_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD


func _part(mesh: Mesh, mat: Material) -> MeshInstance3D:
	var o := MeshInstance3D.new()
	o.mesh = mesh
	o.material_override = mat
	o.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(o)
	return o


func _ready() -> void:
	if _shell == null:
		_build()
	_part(_shell, _shell_mat)
	flame = _part(_plume, _plume_mat)
	flame.position.z = MOUTH
	flame.visible = false
	light = OmniLight3D.new()
	add_child(light)
	light.position.z = 1.1
	light.light_color = Color("ff6523")
	light.omni_range = 5.5
	light.visible = false


func drive(dt: float, power: float) -> void:
	output = power
	age += dt
	var on := power > 0.015
	if flame.visible != on:
		flame.visible = on
		light.visible = on
	if not on:
		return
	light.light_energy = power * 2.5
	var g := global_transform
	var axis := g.basis.z
	var length := power * (12.4 + sin(age * 73.0) * 0.61 + cos(age * 51.0) * 0.62)
	if axis.y < -0.01:
		length = minf(length, maxf(0.06, (g.origin.y + axis.y * MOUTH - ground_y - 0.09) / -axis.y))
	var w := maxf(0.16, sqrt(power))
	flame.scale = Vector3(w, w, maxf(0.001, length))
