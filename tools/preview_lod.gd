extends SceneTree
## Near (top row) vs mid LOD (bottom row, forced with lod_bias) of every BETA kind and a TSF, from
## MeshLod, so a mesh change can be checked. godot --path . -s tools/preview_lod.gd
## LOD_OUT=<png> (default shots/lod_preview.png); LOD_FRAC / LOD_KB override the triangle share /
## keep_big (0: the per-kind values Swarm uses).
var cam: Camera3D
var frames := 0

func _init() -> void:
	var legs := {"tank": 0.6, "warrior": 0.35, "grappler": 3.0, "destroyer": 2.2, "laser": 0.6}
	var ms := {"tank": BetaMeshes.tank(), "warrior": BetaMeshes.warrior(), "grappler": BetaMeshes.grappler(), "destroyer": BetaMeshes.destroyer(), "laser": BetaMeshes.laser()}
	var frac := float(OS.get_environment("LOD_FRAC")) if OS.get_environment("LOD_FRAC") != "" else 0.0
	var root := Node3D.new()
	get_root().add_child(root)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 30, 0)
	root.add_child(sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.6, 0.66, 0.72)
	env.environment.ambient_light_color = Color(0.6, 0.6, 0.65)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	root.add_child(env)
	var x := -40.0
	var scl := {"tank": 3.0, "warrior": 3.0, "grappler": 1.0, "destroyer": 0.55, "laser": 3.0}
	for k in ms:
		var kb := float(OS.get_environment("LOD_KB")) if OS.get_environment("LOD_KB") != "" else 1.0
		var fr := {"tank": 0.35, "warrior": 0.35, "grappler": 0.45, "destroyer": 0.4, "laser": 0.45}  # = Swarm.MID_LOD_SHARE (Swarm needs the autoloads)

		var m := MeshLod.with_mid(ms[k], fr[k] if frac == 0.0 else frac, legs[k], kb)
		print(k, " ", MeshLod.stats(m))
		for row in 2:
			var mi := MeshInstance3D.new()
			mi.mesh = m
			var mat := StandardMaterial3D.new()
			mat.vertex_color_use_as_albedo = true
			mat.cull_mode = BaseMaterial3D.CULL_DISABLED
			mi.material_override = mat
			mi.lod_bias = 100.0 if row == 0 else 0.00001
			mi.scale = Vector3.ONE * scl[k]
			mi.position = Vector3(x, 22.0 if row == 0 else 0.0, 0)
			mi.rotation_degrees.y = 210
			root.add_child(mi)
		x += 20.0
	var mm = load("res://scripts/mech_model.gd").new()
	root.add_child(mm)
	mm.position = Vector3(x + 2, 22, 0)
	mm.rotation_degrees.y = 200
	var mm2 = load("res://scripts/mech_model.gd").new()
	root.add_child(mm2)
	mm2.position = Vector3(x + 2, -2, 0)
	mm2.rotation_degrees.y = 200
	for mi in mm2._part_mis:
		mi.lod_bias = 0.00001
	for f in mm2._fittings:
		f.visible = false
	cam = Camera3D.new()
	root.add_child(cam)
	cam.position = Vector3(10, 18, 90)
	cam.fov = 45
	cam.look_at_from_position(cam.position, Vector3(10, 16, 0))
	cam.current = true

func _process(_d: float) -> bool:
	frames += 1
	if frames == 30:
		var out := OS.get_environment("LOD_OUT") if OS.get_environment("LOD_OUT") != "" else "shots/lod_preview.png"
		get_root().get_texture().get_image().save_png(out)
		print("saved ", out)
		return true
	return false
