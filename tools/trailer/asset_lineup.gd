extends SceneTree
## A quick look at models in their game materials, outdoors: one PNG per model, no mission.
##   godot --path . --position 1900,600 --resolution 1280x720 --audio-driver Dummy --script res://tools/trailer/asset_lineup.gd -- <out_dir>

const ITEMS := [
	# [out name, model, PropDetail kind ("@skin": the industry kit's), metres a tile, camera distance / the model's size]
	["ferry", "res://assets/naval/evac_ship/evac_ferry.glb", "", 0.0, 0.85],
	["bomber", "res://assets/aircraft/bombers.glb", "aircraft", 8.0, 0.22],
	["landing_craft", "res://assets/naval/landing_craft/landing_craft.glb", "hull", 12.0, 0.38],
	["ind_tank", "res://assets/industry/tank.glb", "@tank", 0.0, 1.4],
	["ind_stack", "res://assets/industry/stack.glb", "@stack", 0.0, 1.1],
	["ind_gantry", "res://assets/industry/gantry.glb", "@crane", 0.0, 1.2],
	["ind_container", "res://assets/industry/container.glb", "@container", 0.0, 1.4],
	["ind_scrap", "res://assets/industry/scrap_heap.glb", "@scrap", 0.0, 1.3],
	["ind_fence", "res://assets/industry/fence.glb", "@fence", 0.0, 0.9],
]
var _out := "."


func _init() -> void:
	var a := OS.get_cmdline_user_args()
	if a.size() > 0:
		_out = a[0]
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _run() -> void:
	var w := Node3D.new()
	root.add_child(w)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.55, 0.68, 0.85)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.75, 0.8, 0.9)
	env.environment.ambient_light_energy = 0.55
	w.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48.0, -35.0, 0.0)
	sun.light_energy = 1.25
	w.add_child(sun)
	var cam := Camera3D.new()
	cam.far = 4000.0
	w.add_child(cam)
	cam.current = true
	for it in ITEMS:
		var n: Node3D = (load(it[1]) as PackedScene).instantiate()
		w.add_child(n)
		var box := AABB()
		var first := true
		for mi: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
			if String(it[2]).begins_with("@"):
				mi.material_override = load("res://scripts/industry.gd").mat_of(String(it[2]).substr(1))
			elif String(it[2]) != "":
				mi.material_override = PropDetail.vc(String(it[2]), float(it[3]), false, 900.0)
			var b: AABB = mi.global_transform * mi.get_aabb()
			box = b if first else box.merge(b)
			first = false
		var r := box.size.length()
		var c := box.get_center()
		cam.look_at_from_position(c + Vector3(-0.55, 0.28, -0.75).normalized() * r * float(it[4]), c)
		await _frames(12)
		root.get_texture().get_image().save_png("%s/%s.png" % [_out, it[0]])
		n.free()
		await _frames(2)
	quit()
