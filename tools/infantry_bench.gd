extends Node
## A trench-line micro-bench for the line's infantry (scripts/infantry.gd, shaders/soldier.gdshader):
## a 1.5 km front of 1500 soldiers (fire trench, support line, runners; firing, aiming, idle,
## kneeling, leaning, walking) in groups of 100 as defences.gd builds them, the game's own LOD choice
## (near / mid / far cards), and a camera flying along the line at a TSF's height 40 m behind it,
## looking along and across. Prints the frame, the GPU and render CPU times, primitives and draw
## calls a frame, then quits. A/B: --soldier=v1 (the old figure), --lod=off (everything at the near
## figure: the worst case for the figure itself), --no-infantry (none: the floor).
## Usage: godot --path . --resolution 1600x900 --position 1900,600 --audio-driver Dummy tools/infantry_bench.tscn -- [secs] [warm] [flags]
## (windowed: the GPU is the point)

const Infantry := preload("res://scripts/infantry.gd")

var secs := 12.0
var warm := 3.0
var cam: Camera3D
var inf: Infantry
var _t := 0.0
var _n := 0
var _acc := {"frame": 0.0, "gpu": 0.0, "cpu": 0.0, "prims": 0.0, "draws": 0.0}
var _vp: RID


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0 and not args[0].begins_with("--"):
		secs = float(args[0])
	if args.size() > 1 and not args[1].begins_with("--"):
		warm = float(args[1])
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	if Terrain.heights.is_empty():
		Terrain.heights.resize(Terrain.N * Terrain.N)
	var top := Node3D.new()
	add_child(top)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, -35, 0)
	top.add_child(sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.6, 0.64, 0.68)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.55, 0.57, 0.6)
	top.add_child(env)
	cam = Camera3D.new()
	cam.far = 4000.0
	top.add_child(cam)
	cam.current = true
	inf = Infantry.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var poses := [Infantry.POSE_FIRE, Infantry.POSE_AIM, Infantry.POSE_IDLE, Infantry.POSE_KNEEL_FIRE, Infantry.POSE_LEAN, Infantry.POSE_KNEEL_AIM]
	var count := 1500
	for a in args:
		if a.begins_with("--n="):
			count = int(a.substr(4))  # (a heavier line: the soldiers packed closer)
	for i in count:
		var g := i * 15 / count
		var row := i % 3
		var x := -750.0 + i * 1500.0 / count + rng.randf_range(-0.3, 0.3)
		var z := float(row) * 12.0 + rng.randf_range(-0.4, 0.4)
		var pose: int = poses[rng.randi() % poses.size()]
		var run := 0.0
		if row == 2 and i % 7 == 0:
			pose = Infantry.POSE_RUN if i % 2 == 0 else Infantry.POSE_WALK
			run = 9.0
		inf.add(g, Vector3(x, 0, z), PI + rng.randf_range(-0.3, 0.3), pose, rng.randf(), run, 0.0)
	inf.commit(top)
	_vp = get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(_vp, true)


func _process(dt: float) -> void:
	_t += dt
	# Along the line, 40 m behind it at a TSF's eye height, turning to look along it and across it.
	var x := -600.0 + fmod(_t * 40.0, 1200.0)
	var h := Terrain.height(x, 50.0)
	var look := Vector3(x + 120.0 * cos(_t * 0.4), h, -30.0 + 20.0 * sin(_t * 0.4))
	cam.look_at_from_position(Vector3(x, h + 18.0, 50.0), look)
	if _t < warm:
		return
	_n += 1
	_acc["frame"] += dt * 1000.0
	_acc["gpu"] += RenderingServer.viewport_get_measured_render_time_gpu(_vp)
	_acc["cpu"] += RenderingServer.viewport_get_measured_render_time_cpu(_vp) + RenderingServer.get_frame_setup_time_cpu()
	_acc["prims"] += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
	_acc["draws"] += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
	if _t >= warm + secs:
		var k := 1.0 / maxi(_n, 1)
		print("INFANTRY BENCH v1=%s lod_off=%s frames %d  frame %.3f ms  gpu %.3f ms  render_cpu %.3f ms  prims %.0f  draws %.0f" % [
			Infantry.v1, not Game.mid_lod, _n, _acc["frame"] * k, _acc["gpu"] * k, _acc["cpu"] * k, _acc["prims"] * k, _acc["draws"] * k])
		get_tree().quit()
