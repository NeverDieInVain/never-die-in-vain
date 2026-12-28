extends Node3D
## The funeral's clips on the models, side by side (scenes/funeral_drill_test.tscn), for a look: --shot=<png> saves and quits.
## --row=<models,comma separated, in assets/pilots/set4/> ; --cam=iso|front|side ; --size=<ortho size>

var _shot := ""
var _t := 0.0


func _ready() -> void:
	var cam_kind := "iso"
	var size := 3.2
	var row := "mu_crewcut"
	var poses := ["attention", "salute", "port", "present", "aim"]
	var hat := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shot="):
			_shot = a.substr(7)
		elif a.begins_with("--cam="):
			cam_kind = a.substr(6)
		elif a.begins_with("--size="):
			size = float(a.substr(7))
		elif a.begins_with("--row="):
			row = a.substr(6)
		elif a.begins_with("--poses="):
			poses = Array(a.substr(8).split(","))
		elif a.begins_with("--hat="):
			hat = a.substr(6)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.45, 0.47, 0.5)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.9, 0.92, 1.0)
	env.ambient_light_energy = 0.8
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 40, 0)
	add_child(sun)
	var models := row.split(",")
	var x := 0.0
	for m in models:
		for p in poses:
			var f := FuneralFigure.new(Set4Pilot.DIR + m + ".glb")
			add_child(f)
			f.position = Vector3(x, 0, 0)
			if p in ["port", "present", "aim", "fire"]:
				f.give_rifle()
			if hat != "":
				f.wear_hat(hat)
			f.set_pose(p, 0.0)
			x += 1.1
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = size
	add_child(cam)
	var c := Vector3((x - 1.1) * 0.5, 0.8, 0)
	match cam_kind:
		"front":
			cam.look_at_from_position(c + Vector3(0, 0, -10), c)  # (they face -Z)
		"side":
			cam.look_at_from_position(c + Vector3(-10, 0, -0.01), c)
		_:
			cam.look_at_from_position(c + Vector3(-7, 7, -7), c)
	cam.current = true


func _process(dt: float) -> void:
	_t += dt
	if _shot != "" and _t > 1.2:
		get_viewport().get_texture().get_image().save_png(_shot)
		get_tree().quit()
