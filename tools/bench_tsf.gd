extends Node3D
## TSF model render benchmark: a grid of animated MechModels of one style in view, timed.
## Run as a scene (the models read the Game autoload, which a -s script can't see):
## Usage: godot --path . --resolution 1280x720 --disable-vsync --audio-driver Dummy res://tools/bench_tsf.tscn -- [k89|v2|...] [count] [frames] [pintles] [walk|run=33] [rifle=<type>]
## pintles: every machine has its cannons out and fires them (both, 2.4 rounds a second each).
## walk: every machine walks on its legs (a 6 m circle at 13 m/s, run=33 for the run) instead of the mix of
## standing, hovering and NOE (the skinned t89n's walk: its own gait phase, MechModel.planted_gait).
## Prints BENCH style, count, mean frame ms, GPU ms (measured), draw calls, objects, and the
## triangles one model builds.

var style := "v1"
var count := 24
var frames := 600
var mechs: Array[MechModel] = []
var _f := 0
var _t0 := 0
var _gpu := 0.0
var _draws := 0.0
var _objs := 0.0
var _posing := 0
var _pintles := false
var _walk := 0.0  # m/s on the legs (0: the stance / hover / NOE mix)
var _base: Array[Vector3] = []


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		style = args[0]
	if args.size() > 1:
		count = int(args[1])
	if args.size() > 2:
		frames = int(args[2])
	_pintles = args.size() > 3 and args[3] == "pintles"
	for a in args:
		if a == "walk":
			_walk = 13.0
		elif a.begins_with("run="):
			_walk = float(a.substr(4))
	var root := Node3D.new()
	add_child(root)
	var liv := Livery.normalize(Livery.DEFAULT)
	liv["rifle"] = WeaponMeshes.DEFAULT_RIFLE
	for a in args:  # rifle=<type>: A/B a rifle model (e.g. rifle=type18mk1)
		if a.begins_with("rifle="):
			liv["rifle"] = WeaponMeshes.parse_type(a.substr(6))
	var cols := ceili(sqrt(count * 1.6))
	for i in count:
		var m := MechModel.new(Color.WHITE, Color.WHITE, true, liv, 1 + i % 4, style)
		m.position = Vector3((i % cols - cols * 0.5) * 16.0, 0, -(i / cols) * 18.0)
		m.stance = 1.0 if i % 3 == 2 else 0.0
		m.throttle = 0.6
		m.grounded = i % 3 == 0
		m.pintles_out = _pintles
		if _walk > 0.0:
			m.stance = 0.0
			m.throttle = 0.0
			m.grounded = true
		_base.append(m.position)
		root.add_child(m)
		mechs.append(m)
		if "nopylons" in args:  # (A/B: what the V3 / k89 weapon pylons cost to draw)
			for pm: Dictionary in m.style_state.get("v3_pint", []):
				(pm["base"] as Node3D).visible = false
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-45, 200, 0)
	root.add_child(sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.6, 0.66, 0.72)
	root.add_child(env)
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.look_at_from_position(Vector3(0, 40, 70), Vector3(0, 6, -40))
	cam.current = true
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	var tris := 0
	for c in mechs[0].find_children("*", "MeshInstance3D", true, false):
		var mi := c as MeshInstance3D
		if mi.mesh == null or not mi.is_visible_in_tree():
			continue
		for s in mi.mesh.get_surface_count():
			var a := mi.mesh.surface_get_arrays(s)
			var ix = a[Mesh.ARRAY_INDEX]
			tris += (ix as PackedInt32Array).size() / 3 if ix != null and (ix as PackedInt32Array).size() > 0 else (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
	print("BENCH %s: one model draws ~%d triangles (visible meshes)" % [style, tris])


func _process(_dt: float) -> void:
	_f += 1
	if _f == 1:
		Engine.max_fps = 0  # (the graphics settings' cap and vsync off: uncapped, so the frame time means something)
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var tt := _f / 60.0
	for i in mechs.size():
		var m := mechs[i]
		m.aim = Vector2(sin(tt + i) * 0.3, cos(tt * 0.7 + i) * 0.5)
		if _pintles and (_f + i * 7) % 25 == 0:
			m.fire_pintle((_f / 25 + i) % 2)
		m.stride = tt * 3.0 + i
		if _walk > 0.0:  # round a 6 m circle, facing along it
			var th := tt * _walk / 6.0 + i
			m.position = _base[i] + Vector3(cos(th), 0.0, sin(th)) * 6.0
			m.rotation.y = PI - th
			m.stride = tt * _walk / 7.0 + i
	if _f == 120:
		_t0 = Time.get_ticks_usec()
		MechModel.prof_usec = 0
	elif _f > 120:
		_gpu += RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid())
		_draws += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		_objs += Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)
	if _f == 120 + frames:
		var n := float(frames)
		print("BENCH %s%s x%d: frame %.3f ms  gpu %.3f ms  draws %.0f  objs %.0f  posing %.3f ms" % [style, (" walk %.0f" % _walk) if _walk > 0.0 else "", count,
			(Time.get_ticks_usec() - _t0) / 1000.0 / n, _gpu / n, _draws / n, _objs / n, MechModel.prof_usec / 1000.0 / n])
		get_tree().quit()
