extends Node3D
## Gore close-ups on the real terrain (autoloads up, no mission): a rifle burst into a Tank-class,
## a kill, a 120 mm AP slug through a column, a Destroyer-class death, and the ground after a
## running fight. Saves PNGs, then quits.
## Usage: godot --path . --fixed-fps 60 res://tools/gore_test.tscn -- <out dir>
##   GORE_BENCH=1: no shots; hammers Gore with a big fight's worth of hits for 10 s and prints
##   the CPU cost per call.

var out := "shots/gore"
var gore  # Gore (untyped: the bench runs against older versions too)
var cam: Camera3D
var t := 0.0
var _events: Array = []  # [time, Callable]
var _bench := false
var _tv: Node3D
var _bench_us := 0
var _bench_n := 0
const BASE := Vector3(2600.0, 0.0, -3000.0)
const TANK_COL := Color(0.62, 0.14, 0.1)


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	DirAccess.make_dir_recursive_absolute(out)
	_bench = OS.get_environment("GORE_BENCH") != ""
	get_viewport().scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	get_viewport().scaling_3d_scale = 0.5
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, 35, 0)
	add_child(sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.42, 0.55, 0.75)
	env.environment.ambient_light_color = Color(0.62, 0.64, 0.7)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	add_child(env)
	_tv = preload("res://scripts/terrain_view.gd").new()  # the game's own ground
	add_child(_tv)
	gore = Gore.new()
	add_child(gore)
	cam = Camera3D.new()
	cam.fov = 60.0
	add_child(cam)
	cam.current = true
	if _bench:
		return
	# 1. A rifle burst into a Tank-class's side (shooter off to the left).
	var a := _spot(0)
	var ta := _tank(a, 0.6)
	_look(a + Vector3(9, 4.5, 11), a + Vector3(0, 1.8, 0))
	for k in 6:
		_at(0.3 + k * 0.09, func():
			var dir := Vector3(-0.45, -0.08, -1).normalized()  # rounds coming in from behind the camera
			var hit := ta - dir * 1.3 + Vector3(randf_range(-0.6, 0.6), randf_range(-0.4, 0.5), randf_range(-0.3, 0.3))
			gore.spurt(hit, dir)
			gore.spurt(hit, -dir * 0.5 + Vector3.UP * 0.4))
	_shot(0.42, "rifle_hit_a")
	_shot(0.62, "rifle_hit_b")
	_shot(1.6, "rifle_hit_after")
	# 2. A kill (as Swarm._die: Tank-class h 3.5).
	var b := _spot(1)
	_at(2.0, func(): _look(b + Vector3(7, 3.5, 8), b + Vector3(0, 1.5, 0)))
	_at(2.3, func(): gore.burst(b + Vector3(0, 1.75, 0), clampf(3.5 * 0.55, 1.8, 7.0), TANK_COL, 14))
	_shot(2.4, "kill_a")
	_shot(2.6, "kill_b")
	_shot(2.95, "kill_c")
	_shot(4.5, "kill_settled")
	# 3. A 120 mm AP slug down a column of three Tank-class.
	var c := _spot(2)
	var dir := Vector3(0, -0.04, -1).normalized()
	for k in 3:
		_tank(c + Vector3(0, 0, -k * 9.0), 0.0)
	_at(4.6, func(): _look(c + Vector3(16, 6, -6), c + Vector3(0, 2, -16)))
	_at(4.9, func():
		for k in 3:
			var ctr := c + Vector3(0, 1.8, -k * 9.0)
			ctr.y = Terrain.height(ctr.x, ctr.z) + 1.8
			gore.punch(ctr + Vector3(0, 0, 1.5), ctr - Vector3(0, 0, 1.5), dir, true, true)
		gore.burst(c + Vector3(0, 1.8, 0), 1.9, TANK_COL, 14))
	_shot(4.98, "ap_punch_a")
	_shot(5.1, "ap_punch_b")
	_shot(5.35, "ap_punch_c")
	_shot(6.6, "ap_punch_after")
	# 4. A Destroyer-class dies (as Swarm._die).
	var d := _spot(3)
	_at(6.8, func(): _look(d + Vector3(26, 9, 30), d + Vector3(0, 6, 0)))
	_at(7.0, func():
		var fwd := Vector3(0, 0, -1)
		gore.burst(d - fwd * 3.0 + Vector3(0, 7.0, 0), 7.0, Color(0.44, 0.14, 0.15), 30)
		gore.burst(d + fwd * 12.0 + Vector3(0, 11.0, 0), 4.5, Color(0.42, 0.3, 0.48), 12))
	_shot(7.15, "destroyer_a")
	_shot(7.45, "destroyer_b")
	_shot(7.9, "destroyer_c")
	_shot(10.0, "destroyer_after")
	# 5. A running fight: kills and hits all over a patch, then the ground.
	var e := _spot(4)
	for k in 40:
		_at(10.2 + k * 0.08, func():
			var p := e + Vector3(randf_range(-30, 30), 0, randf_range(-30, 30))
			p.y = Terrain.height(p.x, p.z) + 1.75
			if randf() < 0.45:
				gore.burst(p, clampf(3.5 * 0.55, 1.8, 7.0), TANK_COL if randf() < 0.7 else Color(0.84, 0.76, 0.7), 14)
			else:
				for j in 4:
					gore.spurt(p, Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)).normalized()))
	_at(10.2, func(): _look(e + Vector3(0, 55, 48), e))
	_shot(11.5, "fight_wide")
	_shot(18.0, "splats_after")
	_at(18.2, func(): _look(e + Vector3(14, 10, 18), e + Vector3(0, 0, -4)))
	_shot(18.4, "splats_close")
	_at(18.6, func(): get_tree().quit())


func _process(dt: float) -> void:
	t += dt
	_tv.follow(cam.global_position)
	if _bench:
		_bench_step()
		return
	while not _events.is_empty() and t >= float(_events[0][0]):
		var ev: Array = _events.pop_front()
		(ev[1] as Callable).call()


## Big-fight load: 300 rifle hits/s (two spurts each, as _weak_hit), 6 kills/s, 4 AP punches/s,
## spread over 600 m round the camera.
var _gpu := 0.0
var _gpu_n := 0
var _cpu_r := 0.0


func _bench_step() -> void:
	var vp := get_viewport().get_viewport_rid()
	if _gpu_n == 0 and t < 0.1:
		RenderingServer.viewport_set_measure_render_time(vp, true)
	if t > 2.0:  # (skip the warm-up)
		_gpu += RenderingServer.viewport_get_measured_render_time_gpu(vp)
		_cpu_r += RenderingServer.viewport_get_measured_render_time_cpu(vp)
		_gpu_n += 1
	if t > 12.0:
		print("GOREBENCH %d calls, %.2f us/call, %.3f ms/frame of calls; gibs flying %d; gpu %.3f ms render cpu %.3f ms; draws %d prims %d" % [_bench_n, float(_bench_us) / maxf(_bench_n, 1), _bench_us / 1000.0 / (Engine.get_process_frames()), gore._gibs.size(),
			_gpu / _gpu_n, _cpu_r / _gpu_n, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)])
		get_tree().quit()
		return
	_look(BASE + Vector3(0, 80, 160), BASE)
	var t0 := Time.get_ticks_usec()
	var n := 0
	for k in 5:
		var p := BASE + Vector3(randf_range(-300, 300), 0, randf_range(-300, 300))
		p.y = Terrain.height(p.x, p.z) + 1.7
		var d := Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)).normalized()
		gore.spurt(p, d)
		gore.spurt(p, -d * 0.5 + Vector3.UP * 0.4)
		n += 2
	if randf() < 0.1:
		var p := BASE + Vector3(randf_range(-300, 300), 0, randf_range(-300, 300))
		p.y = Terrain.height(p.x, p.z) + 1.7
		gore.burst(p, 1.9, TANK_COL, 14)
		n += 1
	if randf() < 0.066:
		var p := BASE + Vector3(randf_range(-300, 300), 0, randf_range(-300, 300))
		p.y = Terrain.height(p.x, p.z) + 1.7
		if gore.has_method("punch"):
			gore.punch(p, p + Vector3(0, 0, -3), Vector3(0, 0, -1), true, randf() < 0.3)
		else:  # the old _slug_wound: an entry spurt, two exit spurts
			var d := Vector3(0, 0, -1)
			gore.spurt(p, -d * 0.5 + Vector3.UP * 0.4)
			gore.spurt(p + d * 3.0, d)
			gore.spurt(p + d * 3.0, (d + Vector3(randf_range(-0.3, 0.3), 0.25, randf_range(-0.3, 0.3))).normalized())
		n += 1
	_bench_us += Time.get_ticks_usec() - t0
	_bench_n += n


func _at(when: float, f: Callable) -> void:
	_events.append([when, f])
	_events.sort_custom(func(x, y): return x[0] < y[0])


func _shot(when: float, name: String) -> void:
	_at(when, func():
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, name]))


func _look(from: Vector3, to: Vector3) -> void:
	from.y = maxf(from.y, Terrain.height(from.x, from.z) + 2.5)
	cam.global_position = from
	cam.look_at(to)


func _spot(k: int) -> Vector3:
	var p := BASE + Vector3(k * 220.0, 0, 0)
	p.y = Terrain.height(p.x, p.z)
	return p


## A Tank-class standing there (the plain mesh: no rig), facing yaw. Returns its body centre.
func _tank(p: Vector3, yaw: float) -> Vector3:
	var mi := MeshInstance3D.new()
	mi.mesh = BetaMeshes.tank()
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	mi.material_override = m
	add_child(mi)
	mi.global_position = p
	mi.rotation.y = yaw
	mi.scale = Vector3.ONE * BetaMeshes.TANK_SCALE
	return p + Vector3(0, 1.9, 0)
