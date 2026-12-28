class_name WaypointMarker
extends Node3D
## The waypoint holograms in the world (shaders/hologram.gdshader), driven by the HUD each frame:
##   SPOT  (go there and stop / land): a column of chevrons running down onto the spot, a landing
##         reticle on the ground and a faint wall at the tolerance radius; green and throbbing
##         when the machine is on it.
##   NEAR  (stay within r of a place or a unit): a soft wall round the allowed radius, stood on
##         the ground all the way round (the terrain height in the shader); cyan inside, amber
##         outside. A unit's ring follows the unit (the HUD hands it the unit's position).
## Three pooled MeshInstance3Ds, built once; per frame only their positions and a few shader
## numbers change. The node lives under the world root (Game.world_root, positioned at
## -Game.origin), so its children take absolute world positions and ride the floating origin.

const CYAN := Color(0.45, 0.85, 1.0)
const AMBER := Color(1.0, 0.68, 0.2)
const GREEN := Color(0.3, 1.0, 0.72)
const RING_SEG := 160
const SHOW_NEAR_RING := false  # NEAR areas: no ring on the ground (the Developer 2026-11-22: "the big circles are so annoying")
const SPOT_RING_MAX := 40.0  # m: a SPOT wider than this gets its column and pad but no ground ring
const SHOW_RANGE := 6000.0  # m: a SPOT's column further off than this isn't drawn (the HUD diamond is)

var _wall: MeshInstance3D
var _pad: MeshInstance3D
var _col: MeshInstance3D
var _wall_m: ShaderMaterial
var _pad_m: ShaderMaterial
var _col_m: ShaderMaterial
var _appear := 1.0


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var sh := load("res://shaders/hologram.gdshader") as Shader
	_wall = _inst(_ring_mesh(), sh, 0)
	_pad = _inst(_pad_mesh(), sh, 1)
	_col = _inst(_column_mesh(), sh, 2)
	_wall_m = _wall.material_override
	_pad_m = _pad.material_override
	_col_m = _col.material_override
	hide_all()


func _inst(mesh: ArrayMesh, sh: Shader, mode: int) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("mode", mode)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	# The shader moves the vertices (radius, terrain, the camera-facing column): a generous box.
	mi.custom_aabb = AABB(Vector3(-4000, -1000, -4000), Vector3(8000, 6000, 8000))
	add_child(mi)
	return mi


## A unit ring band: RING_SEG quads round the circle, y 0 (foot) to 1 (top); UV (round, up).
func _ring_mesh() -> ArrayMesh:
	var v := PackedVector3Array()
	var uv := PackedVector2Array()
	var idx := PackedInt32Array()
	for i in RING_SEG + 1:
		var a := TAU * i / RING_SEG
		var x := cos(a)
		var z := sin(a)
		v.append(Vector3(x, 0, z))
		v.append(Vector3(x, 1, z))
		uv.append(Vector2(float(i) / RING_SEG, 0))
		uv.append(Vector2(float(i) / RING_SEG, 1))
	for i in RING_SEG:
		var b := i * 2
		idx.append_array([b, b + 1, b + 2, b + 1, b + 3, b + 2])
	return _mesh(v, uv, idx)


func _pad_mesh() -> ArrayMesh:
	var v := PackedVector3Array([Vector3(-1, 0, -1), Vector3(1, 0, -1), Vector3(1, 0, 1), Vector3(-1, 0, 1)])
	var uv := PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
	return _mesh(v, uv, PackedInt32Array([0, 1, 2, 0, 2, 3]))


## Four downward chevrons stacked over the spot and a thin beam to the ground (metres; the
## shader turns it to the camera and scales it with distance). UV.x 0 beam, 1 chevron; UV.y the
## chevron's place up the stack (the descending wave).
func _column_mesh() -> ArrayMesh:
	var v := PackedVector3Array()
	var uv := PackedVector2Array()
	var idx := PackedInt32Array()
	var top := 26.0
	_quad(v, uv, idx, Vector3(-0.12, 0, 0), Vector3(0.12, 0, 0), Vector3(0.12, top, 0), Vector3(-0.12, top, 0), Vector2(0, 0), Vector2(0, 1))
	var hw := 2.6  # chevron half-width
	var hh := 2.0  # arm drop
	var th := 0.7  # arm thickness (vertical)
	for k in 4:
		var y := 7.0 + k * 4.5  # the chevron's tip
		var f := float(k) / 4.0
		var u := Vector2(1, 1.0 - f)  # (the top one first in the wave)
		# Left arm: tip (0, y) up to (-hw, y + hh); right arm mirrored.
		_quad(v, uv, idx, Vector3(0, y, 0), Vector3(-hw, y + hh, 0), Vector3(-hw, y + hh + th, 0), Vector3(0, y + th, 0), u, u)
		_quad(v, uv, idx, Vector3(0, y, 0), Vector3(hw, y + hh, 0), Vector3(hw, y + hh + th, 0), Vector3(0, y + th, 0), u, u)
	return _mesh(v, uv, idx)


func _quad(v: PackedVector3Array, uv: PackedVector2Array, idx: PackedInt32Array, a: Vector3, b: Vector3, c: Vector3, d: Vector3, ua: Vector2, ub: Vector2) -> void:
	var n := v.size()
	v.append_array([a, b, c, d])
	uv.append_array([ua, ua, ub, ub])
	idx.append_array([n, n + 1, n + 2, n, n + 2, n + 3])


func _mesh(v: PackedVector3Array, uv: PackedVector2Array, idx: PackedInt32Array) -> ArrayMesh:
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


func hide_all() -> void:
	_wall.visible = false
	_pad.visible = false
	_col.visible = false


## A new marker: the designation animation (the column drops in, the rings open out).
func designate() -> void:
	_appear = 0.0


## SPOT at `at` (absolute; y the ground there), tolerance r; `on`: the machine is on it.
func show_spot(at: Vector3, r: float, on: bool, dist: float, dt: float) -> void:
	_appear = minf(_appear + dt * 1.6, 1.0)
	var c := GREEN if on else AMBER
	var pulse := 1.0 if on else 0.0
	_col.visible = dist < SHOW_RANGE
	_col.position = at
	_col_m.set_shader_parameter(&"col", c)
	_col_m.set_shader_parameter(&"appear", _appear)
	_col_m.set_shader_parameter(&"pulse", pulse)
	_col_m.set_shader_parameter(&"strength", 1.1)
	var near := dist < 900.0  # (the ground parts: only once it's close enough to matter)
	_pad.visible = near
	_wall.visible = near and r <= SPOT_RING_MAX  # (a landing spot's small tolerance ring only: no big circles, 2026-11-22)
	if near:
		_pad.position = at + Vector3(0, 0.25, 0)
		_pad_m.set_shader_parameter(&"r", clampf(r, 6.0, 11.0))
		_pad_m.set_shader_parameter(&"col", GREEN if on else CYAN)
		_pad_m.set_shader_parameter(&"appear", _appear)
		_pad_m.set_shader_parameter(&"pulse", pulse)
		_pad_m.set_shader_parameter(&"strength", 1.0)
		_wall.position = at
		_wall_m.set_shader_parameter(&"r", r)
		_wall_m.set_shader_parameter(&"wall_h", 2.5)
		_wall_m.set_shader_parameter(&"conform", true)
		_wall_m.set_shader_parameter(&"col", GREEN if on else CYAN)
		_wall_m.set_shader_parameter(&"appear", _appear)
		_wall_m.set_shader_parameter(&"pulse", pulse)
		_wall_m.set_shader_parameter(&"strength", 0.55)


## THE GOAL MARK (Hud.set_goal): the SPOT's column of chevrons alone, down onto `at`; after show_near (which hides it).
func show_goal(at: Vector3, dist: float) -> void:
	_col.visible = dist < SHOW_RANGE
	_col.position = at
	_col_m.set_shader_parameter(&"col", AMBER)
	_col_m.set_shader_parameter(&"appear", _appear)
	_col_m.set_shader_parameter(&"pulse", 0.0)
	_col_m.set_shader_parameter(&"strength", 1.1)


## NEAR: the allowed radius r round `at` (absolute); `inside`: the machine is within it.
func show_near(at: Vector3, r: float, inside: bool, dt: float) -> void:
	_appear = minf(_appear + dt * 1.2, 1.0)
	_col.visible = false
	_pad.visible = false
	# (NO GROUND RING, every mission: the Developer's playtest 2026-11-22, CULL: "can you stop with the obnoxous ground markers
	# everywerhe the big circles are so annoying". The HUD's diamond, edge arrow and TO <AREA> distance chip still lead there.)
	_wall.visible = false
	if not SHOW_NEAR_RING:
		return
	_wall.visible = true
	_wall.position = at
	_wall_m.set_shader_parameter(&"r", r)
	_wall_m.set_shader_parameter(&"wall_h", clampf(r * 0.04, 5.0, 24.0))
	_wall_m.set_shader_parameter(&"conform", true)
	_wall_m.set_shader_parameter(&"col", CYAN if inside else AMBER)
	_wall_m.set_shader_parameter(&"appear", _appear)
	_wall_m.set_shader_parameter(&"pulse", 0.0)
	_wall_m.set_shader_parameter(&"strength", 0.6 if inside else 0.9)
