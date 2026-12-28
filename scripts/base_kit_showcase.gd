extends Node3D
## The base kit's look-round (tests and review stills): every kit model on a grey-green field under a midday sun,
## in a row. Run: godot --path . res://scenes/base_kit_showcase.tscn -- --shots=<dir> [--only=a,b] [--far]
## (each model from its front three-quarter and its back three-quarter, then quits); with no --shots, a slow
## turntable along the row.

var _shots := ""
var _only: PackedStringArray = []
var _far := false
var _items: Array = []  # [name, centre, radius]
var _cam: Camera3D
var _i := 0
var _k := 0
var _wait := 0


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="):
			_shots = a.substr(8)
		elif a.begins_with("--only="):
			_only = a.substr(7).split(",")
		elif a == "--far":
			_far = true
	var env := WorldEnvironment.new()
	var e := Environment.new()
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.36, 0.52, 0.78)
	sm.sky_horizon_color = Color(0.72, 0.78, 0.84)
	sm.ground_horizon_color = Color(0.5, 0.52, 0.5)
	sky.sky_material = sm
	e.background_mode = Environment.BG_SKY
	e.sky = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.ambient_light_energy = 0.9
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	e.fog_enabled = true
	e.fog_density = 0.00012
	e.fog_light_color = Color(0.72, 0.76, 0.82)
	env.environment = e
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, -35, 0)
	sun.light_energy = 1.25
	sun.light_color = Color(1.0, 0.96, 0.9)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 400.0
	add_child(sun)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(4000, 4000)
	ground.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.42, 0.45, 0.34)
	gm.roughness = 1.0
	ground.material_override = gm
	add_child(ground)
	_cam = Camera3D.new()
	_cam.far = 8000.0
	_cam.fov = 50.0
	add_child(_cam)
	BaseKit.available()
	var names: Array = BaseKit._meshes.keys()
	names.sort()
	var x := 0.0
	for n: String in names:
		if n.ends_with("_far") or n.begins_with("digit_"):
			continue
		if not _only.is_empty() and not _only.has(n):
			continue
		var box := BaseKit.aabb(n)
		var r := maxf(box.size.length() * 0.5, 2.0)
		x += r + 6.0
		var mesh_name := n + "_far" if _far and BaseKit.has(n + "_far") else n
		var mi := MeshInstance3D.new()
		mi.mesh = BaseKit.mesh(mesh_name)
		mi.position = Vector3(x, 0, 0)
		add_child(mi)
		_items.append([n, Vector3(x, box.get_center().y, 0), r])
		x += r + 6.0
	LogBatch.out("SHOWCASE %d models" % _items.size())


func _process(dt: float) -> void:
	if _items.is_empty():
		return
	if _shots == "":
		var t := Time.get_ticks_msec() / 1000.0
		var it: Array = _items[int(t / 8.0) % _items.size()]
		_frame(it, -35.0 + t * 20.0)
		return
	if _i >= _items.size():
		get_tree().quit()
		return
	var it: Array = _items[_i]
	_frame(it, [-35.0, 145.0, -90.0][_k])
	_wait += 1
	if _wait < 4:
		return
	_wait = 0
	var img := get_viewport().get_texture().get_image()
	DirAccess.make_dir_recursive_absolute(_shots)
	if img != null:
		img.save_png("%s/%s_%s%s.png" % [_shots, it[0], ["front", "back", "side"][_k], "_far" if _far else ""])
	_k += 1
	if _k >= 3:
		_k = 0
		_i += 1


func _frame(it: Array, az: float) -> void:
	var c: Vector3 = it[1]
	var r: float = it[2]
	var a := deg_to_rad(az)
	var d := Vector3(sin(a), 0.42, -cos(a)).normalized()
	_cam.global_position = c + d * r * (2.1 if not _far else 9.0)
	_cam.look_at(c)
