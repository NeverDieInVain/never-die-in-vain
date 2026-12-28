extends SceneTree
## Prints a standing TSF's (MechModel) size against the Grappler-class (BetaMeshes.grappler()):
## widths across, heights, the Grappler's span with and without its claws, and the triangle
## counts (near, mid LOD, far).
## Usage: godot --headless --path . -s tools/measure_grappler.gd

var frames := 0
var m: Node3D


func _init() -> void:
	var stub := GDScript.new()
	stub.source_code = "extends Node\nvar origin := Vector3.ZERO\n"
	stub.reload()
	var game: Node = stub.new()
	game.name = "Game"
	get_root().add_child(game)
	Engine.register_singleton("Game", game)
	m = load("res://scripts/mech_model.gd").new()
	get_root().add_child(m)


func _process(_dt: float) -> bool:
	frames += 1
	if frames < 3:
		return false
	var box := AABB()
	var first := true
	for n in _all(m):
		if n is MeshInstance3D and (n as MeshInstance3D).mesh != null and (n as MeshInstance3D).is_visible_in_tree():
			var b: AABB = (n as MeshInstance3D).global_transform * (n as MeshInstance3D).get_aabb()
			box = b if first else box.merge(b)
			first = false
	print("TSF  width %.1f m  depth %.1f m  height %.1f m" % [box.size.x, box.size.z, box.size.y])
	var g := BetaMeshes.grappler()
	var gb := g.get_aabb()
	print("GRAPPLER  width %.1f m (x %.1f..%.1f)  length %.1f m (z %.1f..%.1f)  height %.1f m  = %.2f x the TSF's width" % [
		gb.size.x, gb.position.x, gb.end.x, gb.size.z, gb.position.z, gb.end.z, gb.size.y, gb.size.x / box.size.x])
	# (Swarm can't load in a -s tool: MID_LOD_SHARE["grappler"] 0.45 and KINDS leg 3.75, kept in step)
	var lm := MeshLod.with_mid(BetaMeshes.grappler(), 0.45, 3.75)
	print("GRAPPLER tris near %d, mid %d, far %d" % [MeshLod.stats(lm)[0], MeshLod.stats(lm)[1], _tris(BetaMeshes.grappler_far())])
	quit()
	return true


func _all(n: Node) -> Array:
	var out := [n]
	for c in n.get_children():
		out.append_array(_all(c))
	return out


static func _tris(mesh: ArrayMesh) -> int:
	var t := 0
	for s in mesh.get_surface_count():
		var a := mesh.surface_get_arrays(s)
		var idx = a[Mesh.ARRAY_INDEX]
		t += (idx.size() if idx != null else (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()) / 3
	return t
