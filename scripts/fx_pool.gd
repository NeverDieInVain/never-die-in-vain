extends RefCounted
## A fixed pool of instances in one MultiMesh: short-lived effects (tracers, puffs, fireballs)
## without a node per effect. Slots are handed out from a free list; a released slot is shrunk
## to nothing far below the world. Physics-interpolated like a node would be, so update the
## transforms from _physics_process and reset() a slot whenever it jumps (spawn and release).
## (No class_name: preload it, so the game runs without an editor-built class cache.)

var mm: MultiMesh
var node: MultiMeshInstance3D
var _free: Array[int] = []
## each slot's count of releases: a holder that kept (slot, gen[slot]) at take() can tell its instance has since been put back
var gen := PackedInt32Array()
var _hidden := Transform3D(Basis().scaled(Vector3.ONE * 0.0001), Vector3(0, -9999, 0))


func _init(parent: Node3D, mesh: Mesh, mat: Material, capacity: int, colors := false) -> void:
	mm = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = colors
	mm.mesh = mesh
	mm.physics_interpolation_quality = MultiMesh.INTERP_QUALITY_FAST
	mm.instance_count = capacity
	gen.resize(capacity)
	for i in capacity:
		mm.set_instance_transform(i, _hidden)
		if colors:
			mm.set_instance_color(i, Color(1, 1, 1, 1))
		_free.append(capacity - 1 - i)
	node = MultiMeshInstance3D.new()
	node.multimesh = mm
	node.material_override = mat
	node.custom_aabb = AABB(Vector3(-40000, -12000, -40000), Vector3(80000, 24000, 80000))
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	mm.reset_instances_physics_interpolation()


## A free slot placed at xf (no interpolation from wherever it was), or -1 if the pool is full.
func take(xf: Transform3D) -> int:
	if _free.is_empty():
		return -1
	var i: int = _free.pop_back()
	mm.set_instance_transform(i, xf)
	mm.reset_instance_physics_interpolation(i)
	return i


func put(i: int) -> void:
	gen[i] += 1
	mm.set_instance_transform(i, _hidden)
	mm.reset_instance_physics_interpolation(i)
	_free.append(i)


func used() -> int:
	return mm.instance_count - _free.size()
