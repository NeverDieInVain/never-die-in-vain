class_name SimCity
extends Node3D
## THE SIMULATOR'S MOCK CITY (the new intro's 4 v 4, docs/story/intro_v2_design.md; the Developer 2026-11-06: "larger and look
## more like a crude computer generated city"): flat-filled wireframe blocks (tools/blender/sim_city_kit.py, shaders/sim_city.gdshader) on the simulator's grid, streets
## between them wide enough for a TSF, the odd empty lot for a square. Solid to the machines (Props.collide calls collide),
## to sight (Wingman._sight calls blocks) and to rounds (SimBout.step_round calls trace).
## The streets are a lattice: next_node walks an AI along them from crossing to crossing.

const N := 12  # plots a side
const CELL := 150.0  # m, plot to plot
const MAX_HALF := 52.0  # (so the streets stay at least 46 m wide)
const KIT := "res://assets/sim/sim_city_kit.glb"
const SHADER := "res://shaders/sim_city.gdshader"
const KINDS := ["box", "step", "wedge"]
const SEED := 19981
## The crude palette a block is flat-filled with (the shader's three tones of it).
const FILLS := [Color(0.1, 0.24, 0.36), Color(0.14, 0.3, 0.34), Color(0.2, 0.2, 0.36), Color(0.26, 0.28, 0.34), Color(0.1, 0.32, 0.3)]

static var current: SimCity = null

var centre := Vector2.ZERO
var _boxes: Array[AABB] = []
var _mat: ShaderMaterial


## The boot and the shutdown: how far the blocks have risen, 0..1.
func set_rise(k: float) -> void:
	if _mat != null:
		_mat.set_shader_parameter("rise", maxf(k, 0.001))


## The city at `at` (world x, z): plots laid out from a fixed seed, tall in the middle, low at the edge, the odd square.
func build(at: Vector2) -> void:
	current = self
	centre = at
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	var by_kind := {}
	for row in N:
		for col in N:
			var p := _cell_centre(col, row)
			var from_mid := (p - at).length() / (N * 0.5 * CELL)
			var empty := rng.randf() < 0.1
			var hx := rng.randf_range(24.0, MAX_HALF)
			var hz := rng.randf_range(24.0, MAX_HALF)
			var tall: float = lerpf(130.0, 18.0, clampf(from_mid, 0.0, 1.0)) * rng.randf_range(0.55, 1.15)
			var pick := rng.randf()
			var fill: Color = FILLS[rng.randi() % FILLS.size()]
			if empty:
				continue
			var k := 1 if tall > 60.0 and pick < 0.6 else (2 if pick > 0.8 else 0)
			var y := minf(minf(Terrain.height(p.x - hx, p.y - hz), Terrain.height(p.x + hx, p.y - hz)), minf(Terrain.height(p.x - hx, p.y + hz), Terrain.height(p.x + hx, p.y + hz))) - 4.0
			if not by_kind.has(k):
				by_kind[k] = []
			(by_kind[k] as Array).append([Transform3D(Basis.from_scale(Vector3(hx * 2.0, tall + 4.0, hz * 2.0)), Vector3(p.x, y, p.y)), fill])
			_boxes.append(AABB(Vector3(p.x - hx, y, p.y - hz), Vector3(hx * 2.0, tall + 4.0, hz * 2.0)))
	var glb: Node = (load(KIT) as PackedScene).instantiate()
	var mat := ShaderMaterial.new()
	mat.shader = load(SHADER)
	_mat = mat
	for k in by_kind:
		var src := glb.find_child(String(KINDS[k]), true, false) as MeshInstance3D
		if src == null:
			push_warning("sim_city: no %s in the kit" % KINDS[k])
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = src.mesh
		var list: Array = by_kind[k]
		mm.instance_count = list.size()
		for i in list.size():
			mm.set_instance_transform(i, list[i][0])
			mm.set_instance_custom_data(i, list[i][1])
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
	glb.free()
	LogBatch.out("SIMCITY built at (%.0f, %.0f): %d blocks" % [at.x, at.y, _boxes.size()])


func _exit_tree() -> void:
	if current == self:
		current = null


func _cell_centre(col: int, row: int) -> Vector2:
	return centre + Vector2((col - N * 0.5 + 0.5) * CELL, (row - N * 0.5 + 0.5) * CELL)


## The crossing nearest p (world), in lattice steps from the city's corner, clamped to the lattice.
func _node_of(p: Vector3) -> Vector2i:
	return Vector2i(clampi(roundi((p.x - centre.x) / CELL + N * 0.5), 0, N), clampi(roundi((p.z - centre.y) / CELL + N * 0.5), 0, N))


func node_pos(n: Vector2i) -> Vector3:
	var x := centre.x + (n.x - N * 0.5) * CELL
	var z := centre.y + (n.y - N * 0.5) * CELL
	return Vector3(x, Terrain.height(x, z), z)


## The next crossing on the way from `from` to `to` along the streets: first to the street it's nearest, then a step
## along whichever axis is further off. `to`'s own crossing when already beside it.
func next_node(from: Vector3, to: Vector3) -> Vector3:
	var a := _node_of(from)
	var b := _node_of(to)
	var here := node_pos(a)
	if Vector2(here.x - from.x, here.z - from.z).length() > CELL * 0.4:
		return here
	if a == b:
		return here
	var d := b - a
	if absi(d.x) >= absi(d.y):
		a.x += signi(d.x)
	else:
		a.y += signi(d.y)
	return node_pos(a)


## A start line's crossing: column `col`, four streets out from the middle (edge -1 north, +1 south): 1200 m apart.
func start_at(col: int, edge: int) -> Vector3:
	var x := centre.x + (col - N * 0.5) * CELL
	var z := centre.y + edge * 4.0 * CELL
	return Vector3(x, Terrain.height(x, z), z)


## The push-out for a machine with its feet at p (Props.collide), ZERO if it's clear.
func collide(p: Vector3, radius: float) -> Vector3:
	for b in _boxes:
		if p.y >= b.end.y:
			continue
		var c := b.get_center()
		var dx := p.x - c.x
		var dz := p.z - c.z
		var px := b.size.x * 0.5 + radius - absf(dx)
		var pz := b.size.z * 0.5 + radius - absf(dz)
		if px > 0.0 and pz > 0.0:
			return Vector3(signf(dx) * px, 0.0, 0.0) if px < pz else Vector3(0.0, 0.0, signf(dz) * pz)
	return Vector3.ZERO


## Where the segment a -> b first meets a block, or Vector3.INF.
func trace(a: Vector3, b: Vector3) -> Vector3:
	var best := Vector3.INF
	var bd := INF
	for box in _boxes:
		var h = box.intersects_segment(a, b)
		if h != null:
			var d: float = a.distance_squared_to(h)
			if d < bd:
				bd = d
				best = h
	return best


## A block between a and b? (Wingman._sight)
func blocks(a: Vector3, b: Vector3) -> bool:
	for box in _boxes:
		if box.intersects_segment(a, b) != null:
			return true
	return false
