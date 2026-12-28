class_name FpsBench
extends Node
## THE FPS BENCHMARK (the debug menu's FPS / PERFORMANCE scenes: data/debug_scenes.json, a preset's "bench").
## The Developer 2026-10-21: "a stress test level that loads me in, pause locked for a few seconds to allow
## everything to fully cache and load, then unpauses and allows me to benchmark".
##
## The flow (DebugScenes.setup adds this node when the preset has a "bench" block):
##   1. WARM-UP LOCK: the moment the mission has loaded the game is paused (get_tree().paused) and can't be
##      unpaused (Esc, P, F9 are swallowed; Delete, the bug note, still works). Meanwhile:
##        - the mission's pipeline warm-up (scripts/warmup.gd, main._warmup: one speck of every mesh and
##          material the mission can draw, every BETA kind, corpse, gore, laser, chaff, bomb, debris pool),
##          its specks run to their end although the game is paused;
##        - the world view's camera turned through a full circle (SWEEP_S), so everything already in the scene
##          (the herds, the town, the line, the army) is drawn from every side once;
##        - every background audio load (Prefetch: the radio's clips, the sfx takes) collected and the radio's
##          calls assembled (Radio._preload_step) as fast as they come;
##        - the renderer's pipeline count watched until it has stopped climbing (QUIET_FRAMES frames).
##      It lasts "warm" s (default HOLD; --bench-warm=<s>) or until all of that is done, whichever is later
##      (HOLD_MAX at most). The overlay: WARMING UP: CACHING SHADERS / ASSETS... and a countdown.
##   2. GO: unpaused, "GO" on screen, the same seed as every run (seed(), "seed"), and the benchmark runs.
##      A compact live panel (fps, frame ms, 1% low so far, worst so far; F11 hides / shows it).
##      AUTO ("auto": a fixed route): the player's machine flown on rails through the scene for "duration" s
##      (mission time), NOE at "alt" m over the ground at "speed" m/s, the same every run; then the results.
##      FREE PLAY (no "duration"): fly and fight; F10 ends it and shows the results.
##   3. RESULTS: paused again; average fps, 1% and 0.1% lows, median / p99 / worst frame, frames over
##      25 / 33 / 50 ms, CPU (process, physics, render submit) and GPU (window, world view) times, draw calls
##      and primitives, memory, and the worst frames by system (scripts/hitch.gd's sections, per frame). Saved
##      to <base>/benchmarks/bench_<date>_<scene>.txt (the player-debug folder's base: next to the exe in an
##      export, user:// in a dev run; tests: their own test folder) with the machine and graphics settings as
##      the bug report's header has them (BugNote.machine_info). F9 runs it again, F10 back to free play (a
##      new run), Esc the menu.
## Tests: --bench-test (the results file goes to the test folder; after the results BENCH FLOW PASS / FAIL and
## quit), --bench-warm=<s> (the lock's minimum), --bench-end=<s> (end the run that many s after GO).
## Cost: nothing outside these scenes (this node exists only in them; Hitch's per-frame tally is off).
## AUTO-CONFIGURE GRAPHICS (scripts/auto_config.gd) flies its passes here: AutoConfig.active() shortens the run
## (its pass length and warm-up), shows its banner (PASS n OF m, Esc cancels) and hands the numbers to
## AutoConfig.pass_done instead of the results screen.

const HOLD := 5.0
const HOLD_MAX := 90.0  # (a fresh machine compiles every shader under the lock: a 2017 laptop takes a while)
const SWEEP_S := 2.0
const QUIET_FRAMES := 30
const GO_SHOW := 1.2
const HIST_US := 200  # the live 1% low's histogram: 0.2 ms buckets
const HIST_N := 1250  # to 250 ms (longer ones counted in the last)
const WORST_KEEP := 8
const AMBER := Color(1.0, 0.68, 0.2)
const CYAN := Color(0.45, 0.85, 1.0)

enum { LOCK, RUN, RESULTS }

var m  # main.gd
var id := ""
var cfg := {}  # the preset's "bench"
var preset := {}
var state := LOCK
var hold := HOLD
var duration := 0.0  # s of mission time (0: free play, F10 ends it)
var seed_n := 1
var test := false
var end_at := -1.0  # (--bench-end) s after GO

# --- the lock
var _t0 := 0  # usec the lock began
var _frames := 0
var _sweep_t := -1.0
var _quiet := 0
var _pipes0 := 0
var _pipes_last := 0
var _prefetch: Array = []
var _cam_basis := Basis.IDENTITY
var _lock_report := ""
var _warm_ms := 0.0

# --- the run
var _go_t := 0.0  # mission time at GO
var _go_real := 0
var _skip := 0
var _last_us := 0
var _dts := PackedInt32Array()
var _hist := PackedInt32Array()
var _hist_sum := PackedInt64Array()
var _worst_us := 0
## --bench-no-rs: no render timing or render counters read (each read waits for a multi-threaded renderer to
## catch up, every frame: the render-thread A/B, 2026-10-21)
var _rs_timing := not ("--bench-no-rs" in OS.get_cmdline_user_args())
## (with a separate render thread: the render timing and counters read on the render thread, _rs_read)
var _rs_mutex := Mutex.new()
var _rs_last := PackedFloat64Array([0, 0, 0, 0, 0, 0, 0])
var _cpu := Vector4.ZERO  # summed ms: process pass, physics ticks, render cpu (window + world), frame setup
var _cpu_us := PackedInt32Array()  # each frame's CPU time: its process pass + its physics ticks (the game's own work, not the wait)
# (the passes timed by two marker nodes each, the first and the last to run: _Mark)
var _proc_a := 0
var _proc_span := 0
var _phys_a := 0
var _phys_acc := 0
var _phys_n := 0  # physics ticks since the last counted frame
var _ticks := 0  # physics ticks over the counted frames (the auto-configure's CPU model: a tick's cost)
var _poses0 := Vector2i.ZERO  # MechModel's pose counts (full, crude) when the run began
var _gpu := Vector2.ZERO  # summed ms: window, world view
var _draws := Vector2.ZERO  # sum, peak
var _prims := Vector2.ZERO
var _objs := Vector2.ZERO
var _mem0 := Vector4.ZERO  # static MB, video MB, nodes, objects at GO
var _mem1 := Vector4.ZERO  # the latest
var _mem_peak := Vector2.ZERO  # static, video
var _pipes_run := 0
var _worst: Array = []  # [us, mission t, {label: us}, process + physics us] the WORST_KEEP worst frames, worst first
## --bench-spikes=<ms> (a test flag, with --cpuprof or --hitchlog for the sections): EVERY frame at least that long, printed
## at the end as BENCHSPIKE lines: T, the frame, its process pass / physics ticks (how many) / the rest (render, engine,
## wait), the top-level sections and the sub-sections that ran in it, and the objects and static memory it added.
var _spike_ms := 0.0
var _spikes := PackedStringArray()
var _spike_o := -1.0
var _spike_m := -1.0
var _end_why := ""
var _hitch_was := false
var _measure_was := false
var _result_path := ""
var _result_text := ""
var _runs := 0
var _shot_times: Array = []  # (--bench-shot-times=8,20,35 with --bench-shots: clean shots that many s after GO, the panel hidden)
var _shots := ""  # (--bench-shots=DIR, a windowed test: the warm-up overlay, the live panel and the results saved there)
var _shot_n := 0
var summary := {}  # the last run's numbers (the BENCHJSON line)
var auto := false  # an AUTO-CONFIGURE GRAPHICS pass
var _ac_layer: CanvasLayer
var _ac_label: Label

# --- the auto route
var _route := PackedVector3Array()  # world (x, 0, z)
var _cum := PackedFloat32Array()
var _route_len := 0.0
var _rail_y := NAN
var _rail_prev := Vector3.INF
var _speed := 70.0
var _alt := 40.0

# --- the screens
var _layer: CanvasLayer
var _dim: ColorRect
var _big: Label
var _small: Label
var _panel_layer: CanvasLayer
var _panel: Label
var _panel_on := true
var _panel_t := 0.0
var _res_box: PanelContainer
var _res_label: Label


static func make(main, preset_id: String, p: Dictionary) -> FpsBench:
	var b := FpsBench.new()
	b.name = "FpsBench"
	b.m = main
	b.id = preset_id
	b.preset = p
	b.cfg = p.get("bench", {})
	return b


func _ready() -> void:
	FrameGuard.half_hold = true  # (half-rate AI never comes on by itself in a measured run: every PC's results are of the same game)
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = 1000001  # Read this frame's process span after the closing _Mark.
	process_physics_priority = 1001  # (after main.gd's tick and DebugScenes': the rail has the last word)
	var args := OS.get_cmdline_user_args()
	test = "--bench-test" in args
	hold = float(cfg.get("warm", HOLD))
	duration = float(cfg.get("duration", 0.0))
	seed_n = int(cfg.get("seed", 1))
	for a in args:
		if a.begins_with("--bench-warm="):
			hold = float(a.get_slice("=", 1))
		elif a.begins_with("--bench-end="):
			end_at = float(a.get_slice("=", 1))
		elif a.begins_with("--bench-duration="):
			duration = float(a.get_slice("=", 1))
		elif a.begins_with("--bench-shots="):
			_shots = a.get_slice("=", 1)
		elif a.begins_with("--bench-spikes="):
			_spike_ms = float(a.get_slice("=", 1))
		elif a.begins_with("--bench-shot-times="):
			for v in a.get_slice("=", 1).split(","):
				_shot_times.append(float(v))
	auto = AutoConfig.active()
	if auto:
		test = false
		end_at = -1.0
		hold = AutoConfig.warm_secs()
		duration = AutoConfig.pass_secs()
		AutoConfig.note("warming up")
		# (integrated graphics lost their device while the shaders were still being made, 0.7.7-0.7.11: the paused scene
		# drawn at 30 a second leaves the chip and the driver room; a precaution, not a proven cure. Off again at GO)
		if AutoConfig.integrated and DisplayServer.get_name() != "headless":
			Engine.max_fps = 30
	_hist.resize(HIST_N)
	_hist_sum.resize(HIST_N)
	if cfg.has("auto"):
		var au: Dictionary = cfg["auto"]
		for a in args:
			if a.begins_with("--bench-path="):  # (tests, an A/B somewhere else in the scene: world "x:z,x:z,...", the preset's speed and height)
				au = au.duplicate()
				au["world"] = true
				au["path"] = Array(a.substr(13).split(",")).map(func(q): return [float(q.get_slice(":", 0)), float(q.get_slice(":", 1))])
		_build_route(au)
	_make_screens()
	for first in [true, false]:
		var mk := _Mark.new()
		mk.bench = self
		mk.first = first
		mk.process_mode = Node.PROCESS_MODE_PAUSABLE
		mk.process_priority = -1000000 if first else 1000000
		mk.process_physics_priority = -1000000 if first else 1000000
		add_child(mk)
	_t0 = Time.get_ticks_usec()
	_pipes0 = _pipelines()
	_pipes_last = _pipes0
	get_tree().paused = true
	print("BENCH %s: warm-up lock (at least %.1f s), seed %d, %s" % [id, hold, seed_n,
		("AUTO %.0f s" % duration) if duration > 0.0 else "FREE PLAY (F10 ends it)"])


func _exit_tree() -> void:
	Hitch.frame_on = false
	LogBatch.hold = false
	LogBatch.flush()
	if state == RUN:
		Hitch.on = _hitch_was
	if get_tree().paused:
		get_tree().paused = false  # (left by a scene change or a quit: never a paused menu)


# ============================================================ the lock

func _lock_tick() -> void:
	_frames += 1
	var el := (Time.get_ticks_usec() - _t0) / 1e6
	if _frames == 1:
		# The mission's first frame, drawn under the lock: its warm-up made (main._warmup via its first
		# _process: the cameras put where the player sits), the warm-up's specks and the HUD's canvas let run.
		m._process(1.0 / 120.0)
		_free_warmers(m)
		for st in _find(m, "StyleTuner"):
			st.set_process_input(false)  # (its F10 panel: F10 ends the benchmark here, and the tuner, later in the tree, heard it first)
		_prefetch = _find(get_tree().root, "Prefetch")
		if auto and get_parent().get("_tag") is Label:
			(get_parent()._tag as Label).visible = false  # (the debug scene's F9 RESTART / ESC MENU line: not in AUTO-CONFIGURE)
		if m.sensor_cam != null:
			_cam_basis = m.sensor_cam.global_basis
		_sweep_t = 0.0
		return
	# The radio and the sfx: their background loads collected, every call assembled.
	var pending := 0
	for p in _prefetch:
		if is_instance_valid(p) and not (p._pending as Array).is_empty():
			p._process(0.0)
			pending += (p._pending as Array).size()
	var calls := 0
	if m.radio != null and not (m.radio._pre_jobs as Array).is_empty():
		m.radio._preload_step(4000.0)
		calls = (m.radio._pre_jobs as Array).size() - int(m.radio._pre_i)
	# The world view turned through a full circle: everything in the scene drawn from every side.
	if _sweep_t >= 0.0 and m.sensor_cam != null:
		_sweep_t += get_process_delta_time()
		if _sweep_t >= SWEEP_S:
			_sweep_t = -1.0
			m.sensor_cam.global_basis = _cam_basis
		else:
			var a := TAU * _sweep_t / SWEEP_S
			m.sensor_cam.global_basis = Basis(Vector3.UP, a) * _cam_basis
	var pc := _pipelines()
	_quiet = 0 if pc != _pipes_last else _quiet + 1
	_pipes_last = pc
	var warming := _warmers_left()
	var headless := DisplayServer.get_name() == "headless"
	var done := _sweep_t < 0.0 and pending == 0 and calls == 0 and warming == 0 and (_quiet >= QUIET_FRAMES or headless)
	var left := maxf(hold - el, 0.0)
	_big.text = "WARMING UP: CACHING SHADERS / ASSETS…  %d" % ceili(left) if left > 0.0 else "WARMING UP: FINISHING…"
	_small.text = ("AUTO-CONFIGURE GRAPHICS: FLIGHT %d OF %d\n" % [AutoConfig.pass_n, AutoConfig.pass_of] if auto else "") + "%s\nshaders / pipelines compiled %d   audio clips loading %d   radio calls to build %d   %s\n%s" % [
		String(preset.get("name", id)), pc - _pipes0, pending, calls, "sweeping the view" if _sweep_t >= 0.0 else ("settling" if not done else "ready"),
		"The first time can take a few minutes, and the picture may stop moving. That's normal: leave it running." if auto else "the game is paused until it's done: then GO"]
	if (el >= hold and done) or el >= HOLD_MAX:
		_warm_ms = el * 1000.0
		_lock_report = "%.1f s held (minimum %.1f s), %d pipelines compiled during it%s" % [el, hold, pc - _pipes0, "" if done else ", cut off at the limit"]
		print("BENCH %s: warm-up done: %s" % [id, _lock_report])
		_go()


## The warm-up's specks (Warmup, its canvas corner) run their few frames although the game is paused.
func _free_warmers(root: Node) -> void:
	for n in _find(root, "Warmup"):
		n.process_mode = Node.PROCESS_MODE_ALWAYS
	if m.hud != null:
		for c in m.hud.get_children():
			if c is Warmup._Canvas:
				c.process_mode = Node.PROCESS_MODE_ALWAYS


func _warmers_left() -> int:
	var n := 0
	if m.sensor_cam != null and m.sensor_cam.get_node_or_null("Warmup") != null:
		n += 1
	var cc := get_viewport().get_camera_3d()
	if cc != null and cc.get_node_or_null("Warmup") != null:
		n += 1
	return n


## Every node of a class_name under root (once, at the lock: a few thousand nodes, a few ms).
func _find(root: Node, cls: String) -> Array:
	var out := []
	var stack: Array = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		var s: Script = n.get_script()
		if s != null and s.get_global_name() == cls:
			out.append(n)
		stack.append_array(n.get_children())
	return out


func _pipelines() -> int:
	return int(Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_CANVAS) + Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_MESH)
		+ Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SURFACE) + Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_DRAW)
		+ Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SPECIALIZATION))


# ============================================================ GO and the run

func _go() -> void:
	if auto:
		Engine.max_fps = 0  # (every pass flies uncapped)
		AutoConfig.note("flying")
	if m.sensor_cam != null:
		m.sensor_cam.global_basis = _cam_basis
	m._process(1.0 / 120.0)  # (the cameras back where the player sits)
	_dim.visible = false
	_big.text = "GO"
	_big.add_theme_font_size_override("font_size", 64)
	_small.text = ("AUTO-CONFIGURE GRAPHICS: FLIGHT %d OF %d   your TSF flies itself, just watch   ESC CANCELS" % [AutoConfig.pass_n, AutoConfig.pass_of]) if auto else ("AUTO BENCHMARK: %d s on a fixed route   F10 ends it early" % roundi(duration)) if duration > 0.0 else "FREE PLAY: fly and fight   F10 ends the benchmark and shows the results   F11 the panel"
	get_tree().create_timer(GO_SHOW, true, false, true).timeout.connect(func():
		if state == RUN:
			_layer.visible = false)
	seed(seed_n)  # (the same draws from here every run)
	_start_run()
	get_tree().paused = false


func _start_run() -> void:
	state = RUN
	_runs += 1
	_go_t = float(m.mission_t)
	_go_real = Time.get_ticks_usec()
	_skip = 3  # (the first frames after the unpause: their times span the paused ones)
	_last_us = 0
	_dts = PackedInt32Array()
	_hist.fill(0)
	_hist_sum.fill(0)
	_worst_us = 0
	_cpu = Vector4.ZERO
	_cpu_us = PackedInt32Array()
	_phys_acc = 0
	_phys_n = 0
	_ticks = 0
	_poses0 = Vector2i(MechModel.poses_full, MechModel.poses_crude)
	_gpu = Vector2.ZERO
	_draws = Vector2.ZERO
	_prims = Vector2.ZERO
	_objs = Vector2.ZERO
	_worst = []
	_spikes = PackedStringArray()
	_end_why = ""
	_mem0 = _mem_now()
	_mem1 = _mem0
	_mem_peak = Vector2(_mem0.x, _mem0.y)
	_pipes_run = _pipelines()
	_hitch_was = Hitch.on
	Hitch.on = true
	Hitch.frame_on = true
	Hitch.frame.clear()
	Hitch.cpu_restart()
	LogBatch.hold = true  # (the log held till the results: a print mid-run is a hitch that isn't the game's)
	var vp := get_viewport().get_viewport_rid()
	_measure_was = m._prof_live or m._profiling
	if _rs_timing:
		RenderingServer.viewport_set_measure_render_time(vp, true)
		RenderingServer.viewport_set_measure_render_time(m.world_vp.get_viewport_rid(), true)
	_panel_layer.visible = _panel_on


## (on the render thread: RenderingServer reads there wait for nothing)
func _rs_read(win: RID, world: RID) -> void:
	var r := PackedFloat64Array([
		RenderingServer.viewport_get_measured_render_time_cpu(win) + RenderingServer.viewport_get_measured_render_time_cpu(world),
		RenderingServer.get_frame_setup_time_cpu(),
		RenderingServer.viewport_get_measured_render_time_gpu(win), RenderingServer.viewport_get_measured_render_time_gpu(world),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME)])
	_rs_mutex.lock()
	_rs_last = r
	_rs_mutex.unlock()


func _run_tick() -> void:
	var now := Time.get_ticks_usec()
	if get_tree().paused or BugNote.is_open:
		_last_us = 0  # (the bug note's pause: not a frame of the game)
		_skip = 2
		Hitch.frame.clear()
		return
	var t: float = float(m.mission_t) - _go_t
	if _skip > 0:
		# Discard physics ticks that belong to the skipped frame too.
		_phys_acc = 0
		_phys_n = 0
		_skip -= 1
		_last_us = now
		Hitch.frame.clear()
		if _skip == 0:
			Hitch.cpu_restart()
		return
	var dt := now - _last_us
	_last_us = now
	_dts.append(dt)
	var bi := mini(dt / HIST_US, HIST_N - 1)
	_hist[bi] += 1
	_hist_sum[bi] += dt
	_cpu_us.append(_proc_span + _phys_acc)
	var dc := 0.0
	var pr := 0.0
	var ob := 0.0
	if _rs_timing and RenderThread.separate:
		# (a separate render thread: each RenderingServer read from here would wait for it to catch up. The
		# reads are made on the render thread instead, a frame or two behind: the last ones it made are used.)
		RenderingServer.call_on_render_thread(_rs_read.bind(get_viewport().get_viewport_rid(), m.world_vp.get_viewport_rid()))
		_rs_mutex.lock()
		var r := _rs_last.duplicate()
		_rs_mutex.unlock()
		_cpu += Vector4(_proc_span / 1000.0, _phys_acc / 1000.0, r[0], r[1])
		_gpu += Vector2(r[2], r[3])
		dc = r[4]
		pr = r[5]
		ob = r[6]
	elif _rs_timing:
		_cpu += Vector4(_proc_span / 1000.0, _phys_acc / 1000.0,
			RenderingServer.viewport_get_measured_render_time_cpu(get_viewport().get_viewport_rid()) + RenderingServer.viewport_get_measured_render_time_cpu(m.world_vp.get_viewport_rid()),
			RenderingServer.get_frame_setup_time_cpu())
		_gpu += Vector2(RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid()),
			RenderingServer.viewport_get_measured_render_time_gpu(m.world_vp.get_viewport_rid()))
		dc = Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		pr = Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
		ob = Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)
	else:
		_cpu += Vector4(_proc_span / 1000.0, _phys_acc / 1000.0, 0.0, 0.0)
	var phys_was := _phys_acc
	var ticks_was := _phys_n
	_phys_acc = 0
	_ticks += _phys_n
	_phys_n = 0
	_draws = Vector2(_draws.x + dc, maxf(_draws.y, dc))
	_prims = Vector2(_prims.x + pr, maxf(_prims.y, pr))
	_objs = Vector2(_objs.x + ob, maxf(_objs.y, ob))
	if _dts.size() % 30 == 0:
		_mem1 = _mem_now()
		_mem_peak = Vector2(maxf(_mem_peak.x, _mem1.x), maxf(_mem_peak.y, _mem1.y))
	_worst_us = maxi(_worst_us, dt)
	if _worst.size() < WORST_KEEP or dt > int(_worst[-1][0]):
		var secs := {}
		for k in Hitch.frame:
			if int(Hitch.frame[k]) >= 300:
				secs[k] = int(Hitch.frame[k])
		# Sections can nest (wingmen includes wing.all_updates). Use the same
		# non-overlapping spans as --bench-spikes for time outside the passes.
		_worst.append([dt, t, secs, _proc_span + phys_was])
		_worst.sort_custom(func(a, b): return int(a[0]) > int(b[0]))
		if _worst.size() > WORST_KEEP:
			_worst.resize(WORST_KEEP)
	if _spike_ms > 0.0:
		_spike_note(t, dt, ticks_was, phys_was)
	Hitch.frame.clear()
	_panel_t -= get_process_delta_time()
	if _panel_t <= 0.0 and _panel_on:
		_panel_t = 0.25
		_panel_text(t)
	if (duration > 0.0 and t >= duration) or (end_at > 0.0 and t >= end_at):
		_finish("the auto route's %d s" % roundi(duration) if duration > 0.0 and t >= duration else "--bench-end")


## (--bench-spikes) One frame's line if it was at least _spike_ms long; the objects / static memory it added either way.
func _spike_note(t: float, dt: int, ticks: int, phys: int) -> void:
	var o := Performance.get_monitor(Performance.OBJECT_COUNT)
	var mem := Performance.get_monitor(Performance.MEMORY_STATIC) / 1024.0
	var d_o := o - _spike_o if _spike_o >= 0.0 else 0.0
	var d_m := mem - _spike_m if _spike_m >= 0.0 else 0.0
	_spike_o = o
	_spike_m = mem
	if dt < _spike_ms * 1000.0:
		return
	var top := []
	var subs := []
	for k in Hitch.frame:
		if int(Hitch.frame[k]) >= 300:
			(subs if "." in String(k) else top).append([String(k).trim_prefix("="), int(Hitch.frame[k])])
	top.sort_custom(func(a, b): return a[1] > b[1])
	subs.sort_custom(func(a, b): return a[1] > b[1])
	var tp := PackedStringArray()
	for e in top.slice(0, 8):
		tp.append("%s %.1f" % [e[0], e[1] / 1000.0])
	var sp := PackedStringArray()
	for e in subs.slice(0, 6):
		sp.append("%s %.1f" % [e[0], e[1] / 1000.0])
	_spikes.append("BENCHSPIKE T+%6.2f  %5.1f ms  process %5.1f  physics %5.1f (%d ticks)  rest %5.1f  | +%d objects +%.0f KB | %s | sub: %s" % [
		t, dt / 1000.0, _proc_span / 1000.0, phys / 1000.0, ticks, (dt - _proc_span - phys) / 1000.0, int(d_o), d_m,
		", ".join(tp), ", ".join(sp)])


func _mem_now() -> Vector4:
	return Vector4(Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0, Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0,
		Performance.get_monitor(Performance.OBJECT_NODE_COUNT), Performance.get_monitor(Performance.OBJECT_COUNT))


## The live panel: the last quarter second's fps and frame time, the 1% low and the worst so far.
func _panel_text(t: float) -> void:
	var n := _dts.size()
	if n < 2:
		return
	var k := mini(n, 60)
	var s := 0
	for i in range(n - k, n):
		s += _dts[i]
	var mean_ms := s / 1000.0 / k
	var low1 := _low_hist(maxi(n / 100, 1))
	_panel.text = "BENCHMARK %s\n%5.0f FPS  %5.2f ms\n1%% LOW %5.0f   WORST %5.1f ms\n%s" % [
		("%d / %d s" % [int(t), roundi(duration)]) if duration > 0.0 else ("%d s  F10 RESULTS" % int(t)),
		1000.0 / maxf(mean_ms, 0.001), mean_ms, low1, _worst_us / 1000.0, "F11 HIDE"]


## The mean fps of the worst k frames, from the histogram (the live 1% low: no sort).
func _low_hist(k: int) -> float:
	var got := 0
	var sum := 0
	for i in range(HIST_N - 1, -1, -1):
		var c := _hist[i]
		if c == 0:
			continue
		var take := mini(c, k - got)
		sum += int(_hist_sum[i] * take / c)
		got += take
		if got >= k:
			break
	return 1e6 * got / maxf(sum, 1.0)


# ============================================================ the auto route

func _build_route(a: Dictionary) -> void:
	var anchor: Vector3 = DebugScenes._anchors.get("me", Vector3.ZERO)
	var yaw := float(DebugScenes._mission.get("start", {}).get("yaw", 0.0))
	var world := bool(a.get("world", false))  # (a story scene's route: world x, z, not the start frame's [right, ahead])
	for q in a.get("path", []):
		var w := Vector3(float(q[0]), 0.0, float(q[1])) if world else DebugScenes._rel(anchor, yaw, q)
		_route.append(Vector3(w.x, 0.0, w.z))
	_speed = float(a.get("speed", 70.0))
	_alt = float(a.get("alt", 40.0))
	_cum.append(0.0)
	for i in range(1, _route.size()):
		_route_len += _route[i].distance_to(_route[i - 1])
		_cum.append(_route_len)


func _route_at(s: float) -> Vector3:
	if _route.size() < 2:
		return _route[0] if _route.size() == 1 else Vector3.ZERO
	s = fposmod(s, _route_len)
	var i := 1
	while i < _cum.size() - 1 and _cum[i] < s:
		i += 1
	var f := (s - _cum[i - 1]) / maxf(_cum[i] - _cum[i - 1], 0.001)
	return _route[i - 1].lerp(_route[i], clampf(f, 0.0, 1.0))


func _physics_process(dt: float) -> void:
	if _route.is_empty() or get_tree().paused or state == LOCK:
		return
	var p = m.player
	if p == null or not p.alive:
		return
	var t: float = float(m.mission_t) - _go_t if state == RUN else 0.0
	var s := _speed * t
	var at := _route_at(s)
	var ahead := _route_at(s + 90.0)
	var g := Terrain.height(at.x, at.z)
	for d in [30.0, 60.0, 120.0]:
		var q := _route_at(s + d)
		g = maxf(g, Terrain.height(q.x, q.z))
	var want := g + _alt
	_rail_y = want if is_nan(_rail_y) else _rail_y + (want - _rail_y) * minf(dt * 1.5, 1.0)
	_rail_y = maxf(_rail_y, Terrain.height(at.x, at.z) + _alt * 0.6)
	var to := Vector3(ahead.x - at.x, 0.0, ahead.z - at.z)
	var npos := Vector3(at.x, _rail_y, at.z)
	if not p.noe:
		p.set_noe(true)
	p.vel = (npos - _rail_prev) / maxf(dt, 0.001) if _rail_prev.is_finite() and _rail_prev.distance_to(npos) < 50.0 else to.normalized() * _speed
	_rail_prev = npos
	p.pos = npos
	if to.length() > 0.1:
		var y := atan2(-to.x, -to.z)
		p.yaw = lerp_angle(float(p.yaw), y, minf(dt * 2.5, 1.0))
		p.yaw_target = p.yaw
	p.aim_pitch = deg_to_rad(-4.0)
	p.grounded = false
	p.auto["fire"] = bool(cfg["auto"].get("fire", true)) and state == RUN


# ============================================================ the results

func _finish(why: String) -> void:
	if state != RUN:
		return
	state = RESULTS
	_end_why = why
	LogBatch.hold = false
	LogBatch.flush()
	Hitch.frame_on = false
	Hitch.on = _hitch_was
	if not _measure_was:
		RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), false)
		RenderingServer.viewport_set_measure_render_time(m.world_vp.get_viewport_rid(), false)
	get_tree().paused = true
	_mem1 = _mem_now()
	_result_text = _results()
	_result_path = _save(_result_text)
	_show_results()
	print("BENCH %s: results (%s), saved to %s" % [id, why, _result_path])
	print("BENCHJSON " + JSON.stringify(summary))
	if _spike_ms > 0.0:
		print("BENCHSPIKES %d frames of %.0f ms or more" % [_spikes.size(), _spike_ms])
		if not _spikes.is_empty():
			print("\n".join(_spikes))
	if auto:
		_ac_label.text = "AUTO-CONFIGURE GRAPHICS   FLIGHT %d OF %d DONE" % [AutoConfig.pass_n, AutoConfig.pass_of]
		AutoConfig.pass_done(self, summary)
		return
	for l in _result_text.split("\n"):
		if l.begins_with("Average") or l.begins_with("Lows") or l.begins_with("Frame times") or l.begins_with("Frames over"):
			print("BENCH   " + l)
	if test:
		for l in _result_text.split("\n"):
			print("BENCHFILE " + l)  # (the test folder goes with the run: its text in the log)
		var ok := _dts.size() >= 10 and _result_path != "" and FileAccess.file_exists(_result_path) and _lock_report != ""
		print("BENCH FLOW %s: warm-up (%s) -> GO -> %d frames -> results -> file %s" % ["PASS" if ok else "FAIL", _lock_report, _dts.size(), _result_path])
		if _shots == "":
			get_tree().paused = false
			get_tree().quit.call_deferred()


func _results() -> String:
	var L := PackedStringArray()
	var s := _dts.duplicate()
	s.sort()
	var n := s.size()
	var span := 0
	for v in s:
		span += v
	L.append("NEVER DIE IN VAIN  -  FPS BENCHMARK\n")
	L.append("Scene       %s   (%s)\n" % [String(preset.get("name", id)), id])
	L.append("Mode        %s   seed %d   ended by %s\n" % [("AUTO, a fixed route, %d s" % roundi(duration)) if duration > 0.0 else "FREE PLAY", seed_n, _end_why])
	L.append("When        %s\n" % Time.get_datetime_string_from_system(false, true).replace("T", " "))
	L.append("Warm-up     %s\n" % _lock_report)
	L.append("Renderer    render thread %s\n" % ("SEPARATE (multi-threaded)" if RenderThread.separate else "single (the main thread)"))
	if n < 2:
		L.append("\n(too few frames to measure)\n")
		return "".join(L)
	var fps := 1e6 * n / maxf(span, 1.0)
	var k1 := maxi(n / 100, 1)
	var k01 := maxi(n / 1000, 1)
	var w1 := 0
	for i in k1:
		w1 += s[n - 1 - i]
	var w01 := 0
	for i in k01:
		w01 += s[n - 1 - i]
	L.append("\n--- FRAMES (%d over %.1f s) ---\n" % [n, span / 1e6])
	L.append("Average     %.1f fps   (%.2f ms a frame)\n" % [fps, span / 1000.0 / n])
	L.append("Lows        1%% low %.1f fps   0.1%% low %.1f fps\n" % [1e6 * k1 / maxf(w1, 1.0), 1e6 * k01 / maxf(w01, 1.0)])
	L.append("Frame times median %.2f ms   99th %.2f ms   worst %.2f ms\n" % [s[n / 2] / 1000.0, s[mini(int(n * 0.99), n - 1)] / 1000.0, s[n - 1] / 1000.0])
	L.append("Frames over 25 ms: %d   over 33 ms: %d   over 50 ms: %d\n" % [_over(s, 25000), _over(s, 33333), _over(s, 50000)])
	L.append("\n--- WHERE THE TIME GOES (ms a frame, mean) ---\n")
	var cs := _cpu_us.duplicate()
	cs.sort()
	var cn := maxi(cs.size(), 1)
	L.append("CPU frame   mean %.2f ms   median %.2f   99th %.2f   worst %.2f   (process pass + physics ticks: the game's work, no vsync wait)\n" % [
		_cpu.x / n + _cpu.y / n, cs[cn / 2] / 1000.0 if not cs.is_empty() else 0.0, cs[mini(int(cn * 0.99), cn - 1)] / 1000.0 if not cs.is_empty() else 0.0,
		cs[cn - 1] / 1000.0 if not cs.is_empty() else 0.0])
	L.append("CPU         process pass %.2f   physics ticks %.2f (%.2f ticks a frame)   render submit %.2f   frame setup %.2f\n" % [_cpu.x / n, _cpu.y / n, float(_ticks) / n, _cpu.z / n, _cpu.w / n])
	if _gpu.x + _gpu.y > 0.0:
		L.append("GPU         window %.2f   world view %.2f\n" % [_gpu.x / n, _gpu.y / n])
	else:
		L.append("GPU         not measurable here (no renderer timing: headless or the Compatibility renderer)\n")
	L.append("TSF poses   %.1f a frame full, %.1f crude (MODEL DETAIL and the animation LOD: the 'model' section's work)\n" % [float(MechModel.poses_full - _poses0.x) / n,
		float(MechModel.poses_crude - _poses0.y) / n])
	L.append("Draw calls  %.0f a frame (peak %.0f)   primitives %.0fk (peak %.0fk)   objects %.0f (peak %.0f)\n" % [_draws.x / n, _draws.y,
		_prims.x / n / 1000.0, _prims.y / 1000.0, _objs.x / n, _objs.y])
	L.append("Memory      static %.0f -> %.0f MB (peak %.0f)   video %.0f -> %.0f MB (peak %.0f)   nodes %d -> %d   objects %d -> %d\n" % [_mem0.x, _mem1.x,
		_mem_peak.x, _mem0.y, _mem1.y, _mem_peak.y, int(_mem0.z), int(_mem1.z), int(_mem0.w), int(_mem1.w)])
	L.append("Pipelines   %d compiled during the run (0: the warm-up caught them all)\n" % (_pipelines() - _pipes_run))
	var sc := get_parent()
	var m_world := Vector2i(sc.world_vp.size) if sc != null and sc.get("world_vp") is SubViewport else Vector2i.ZERO
	L.append("Scene       BETA awake %d at the end   herds recycled (tides) %d   army units alive %d\n" % [Game.swarm.awake_count() if Game.swarm != null else 0,
		int(sc.get("_tides")) if sc != null and sc.get("_tides") != null else 0, _allies_alive()])
	# (machine-readable, for tools/perf_guard.py: the BENCHJSON line; CPU lows = the worst 1% / 0.1% CPU frames' mean, ms)
	var c1 := 0
	var c01 := 0
	var ck1 := maxi(cs.size() / 100, 1)
	var ck01 := maxi(cs.size() / 1000, 1)
	for i in mini(ck1, cs.size()):
		c1 += cs[cs.size() - 1 - i]
	for i in mini(ck01, cs.size()):
		c01 += cs[cs.size() - 1 - i]
	summary = {"scene": id, "render_thread": "separate" if RenderThread.separate else "single", "frames": n, "fps": fps, "low1_fps": 1e6 * k1 / maxf(w1, 1.0), "low01_fps": 1e6 * k01 / maxf(w01, 1.0),
		"frame_median_ms": s[n / 2] / 1000.0, "frame_p99_ms": s[mini(int(n * 0.99), n - 1)] / 1000.0, "frame_worst_ms": s[n - 1] / 1000.0,
		"over25": _over(s, 25000), "over33": _over(s, 33333), "over50": _over(s, 50000),
		"cpu_mean_ms": _cpu.x / n + _cpu.y / n, "cpu_p99_ms": cs[mini(int(cn * 0.99), cn - 1)] / 1000.0 if not cs.is_empty() else 0.0,
		"cpu_low1_ms": c1 / 1000.0 / ck1, "cpu_low01_ms": c01 / 1000.0 / ck01, "cpu_worst_ms": cs[cn - 1] / 1000.0 if not cs.is_empty() else 0.0,
		"cpu_over25": _over(cs, 25000), "cpu_over33": _over(cs, 33333),
		"gpu_world_ms": _gpu.y / n, "gpu_window_ms": _gpu.x / n, "draws": _draws.x / n, "prims": _prims.x / n,
		"mem_static_mb": _mem1.x, "mem_static_peak_mb": _mem_peak.x, "mem_video_mb": _mem1.y, "mem_video_peak_mb": _mem_peak.y, "nodes": int(_mem1.z), "objects": int(_mem1.w),
		"warm_ms": _warm_ms, "pipelines_run": _pipelines() - _pipes_run, "render_cpu_ms": _cpu.z / n,
		"process_ms": _cpu.x / n, "physics_ms": _cpu.y / n, "ticks": float(_ticks) / n,  # (the auto-configure's CPU model: per-frame work, a tick's cost)
		"poses_full": float(MechModel.poses_full - _poses0.x) / n, "poses_crude": float(MechModel.poses_crude - _poses0.y) / n,
		"window": UiScale.win_px(self), "world": m_world}
	L.append("\n--- THE WORST FRAMES, BY SYSTEM (ms; scripts/hitch.gd's sections) ---\n")
	for i in _worst.size():
		var w: Array = _worst[i]
		var secs: Dictionary = w[2]
		var keys := secs.keys()
		keys.sort_custom(func(a, b): return secs[a] > secs[b])
		var parts := PackedStringArray()
		for kk in keys.slice(0, 5):
			parts.append("%s %.1f" % [String(kk).trim_prefix("="), secs[kk] / 1000.0])
		L.append("%d. %6.1f ms at T+%5.1f s:  %s%s\n" % [i + 1, int(w[0]) / 1000.0, float(w[1]), ", ".join(parts) if not parts.is_empty() else "no game section over 0.3 ms (render / the OS)",
			("   (rest %.1f: render, engine, wait)" % ((int(w[0]) - int(w[3])) / 1000.0)) if not parts.is_empty() else ""])
	L.append("\n--- SECTIONS OVER THE RUN (ms a frame / worst) ---\n")
	var agg: Dictionary = Hitch._agg
	var ks := agg.keys()
	ks.sort_custom(func(a, b): return agg[a][0] > agg[b][0])
	var f := maxf(float(n), 1.0)
	var row := PackedStringArray()
	for kk in ks.slice(0, 16):
		var a: PackedInt64Array = agg[kk]
		row.append("%s %.2f / %.1f" % [String(kk).trim_prefix("="), a[0] / 1000.0 / f, a[2] / 1000.0])
		if row.size() == 4:
			L.append("  " + "    ".join(row) + "\n")
			row = PackedStringArray()
	if not row.is_empty():
		L.append("  " + "    ".join(row) + "\n")
	L.append("\n--- THE MACHINE AND THE SETTINGS ---\n")
	if BugNote.inst != null:
		L.append(BugNote.inst.machine_info())
	return "".join(L)


func _allies_alive() -> int:
	var n := 0
	if m.allies != null:
		for u in m.allies.units:
			if u != null and u.alive:
				n += 1
	return n


static func _over(s: PackedInt32Array, us: int) -> int:
	var c := 0
	for i in range(s.size() - 1, -1, -1):
		if s[i] <= us:
			break
		c += 1
	return c


## Where the results go: <base>/benchmarks/, the bugreports folder's base (next to the exe in an export,
## Documents/NeverDieInVain if that isn't writable; user:// in a dev run). Tests: their own test folder.
static func folder() -> String:
	var args := OS.get_cmdline_user_args()
	if Crash.testing or Game.automated() or "--bench-test" in args:
		return ProjectSettings.globalize_path(Crash.test_path("benchmarks"))
	if not OS.has_feature("template"):
		return ProjectSettings.globalize_path("user://benchmarks")
	var dbg := BugNote.debug_file()  # (<base>/bugreports/player-debug_<session>.txt)
	return dbg.get_base_dir().get_base_dir().path_join("benchmarks")


func _save(text: String) -> String:
	var d := folder()
	DirAccess.make_dir_recursive_absolute(d)
	var t := Time.get_datetime_dict_from_system()
	var p := d.path_join("bench_%04d-%02d-%02d_%02d-%02d-%02d_%s.txt" % [t.year, t.month, t.day, t.hour, t.minute, t.second, id])
	var f := FileAccess.open(p, FileAccess.WRITE)
	if f == null:
		push_warning("BENCH can't write %s (%s)" % [p, error_string(FileAccess.get_open_error())])
		return ""
	f.store_string(text)
	f.close()
	return p


# ============================================================ the screens

func _make_screens() -> void:
	_layer = CanvasLayer.new()
	_layer.layer = 124  # (over the HUD and the loading screen's fade, under the bug note: 126)
	add_child(_layer)
	_dim = ColorRect.new()
	_dim.color = Color(0.0, 0.02, 0.04, 0.62)
	_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(_dim)
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_CENTER)
	box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	box.grow_vertical = Control.GROW_DIRECTION_BOTH
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(box)
	_big = _label(30, AMBER)
	_big.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_big)
	_small = _label(15, CYAN)
	_small.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_small)
	_big.text = "WARMING UP: CACHING SHADERS / ASSETS…"
	_panel_layer = CanvasLayer.new()
	_panel_layer.layer = 121
	_panel_layer.visible = false
	add_child(_panel_layer)
	var pc := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0, 0, 0, 0.62)
	sb.set_content_margin_all(6)
	pc.add_theme_stylebox_override("panel", sb)
	pc.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	pc.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	pc.offset_right = -8
	pc.offset_top = 64
	pc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel_layer.add_child(pc)
	_panel = _label(13, Color(0.75, 1.0, 0.7))
	_panel.text = "BENCHMARK"
	pc.add_child(_panel)
	if auto:
		# AUTO-CONFIGURE's banner along the top, the whole pass: which pass, its settings, how far, Esc.
		_ac_layer = CanvasLayer.new()
		_ac_layer.layer = 125
		add_child(_ac_layer)
		var bar := PanelContainer.new()
		var bs := StyleBoxFlat.new()
		bs.bg_color = Color(0.01, 0.03, 0.05, 0.85)
		bs.border_color = AMBER
		bs.border_width_bottom = 1
		bs.set_content_margin_all(8)
		bar.add_theme_stylebox_override("panel", bs)
		bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_ac_layer.add_child(bar)
		_ac_label = _label(16, AMBER)
		_ac_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		bar.add_child(_ac_label)
		_ac_tick()


func _label(size: int, col: Color) -> Label:
	var l := Label.new()
	if Game.font != null:
		l.add_theme_font_override("font", Game.font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	l.add_theme_constant_override("shadow_offset_x", 1)
	l.add_theme_constant_override("shadow_offset_y", 1)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _show_results() -> void:
	_panel_layer.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if _res_box == null:
		_res_box = PanelContainer.new()
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.01, 0.03, 0.05, 0.93)
		sb.border_color = AMBER
		sb.set_border_width_all(1)
		sb.set_content_margin_all(16)
		_res_box.add_theme_stylebox_override("panel", sb)
		_res_box.set_anchors_preset(Control.PRESET_CENTER)
		_res_box.grow_horizontal = Control.GROW_DIRECTION_BOTH
		_res_box.grow_vertical = Control.GROW_DIRECTION_BOTH
		_layer.add_child(_res_box)
		_res_label = _label(13, Color(0.82, 0.92, 0.95))
		_res_box.add_child(_res_label)
	# The screen: the results (not the machine's long list: that's in the file), the file's path, the keys.
	var cut := _result_text.find("\n--- SECTIONS OVER THE RUN")
	var shown := _result_text.substr(0, cut) if cut > 0 else _result_text
	_res_label.text = "%s\nSaved: %s\n\nF9 RUN IT AGAIN    F10 BACK TO FREE PLAY (A NEW RUN)    ESC MENU" % [shown.strip_edges(), _result_path if _result_path != "" else "(couldn't write the file)"]
	_dim.visible = true
	_big.visible = false
	_small.visible = false
	_res_box.visible = true
	_layer.visible = true


# ============================================================ keys and the frame

## AUTO-CONFIGURE's banner: the pass, its settings, the warm-up or the seconds flown.
func _ac_tick() -> void:
	if _ac_label == null:
		return
	var at := "WARMING UP" if state == LOCK else ("%d / %d S" % [clampi(int(float(m.mission_t) - _go_t), 0, roundi(duration)), roundi(duration)] if state == RUN else "DONE")
	_ac_label.text = "AUTO-CONFIGURE GRAPHICS   FLIGHT %d OF %d   %s   %s   ESC CANCELS" % [AutoConfig.pass_n, AutoConfig.pass_of, AutoConfig.label, at]


var _ac_test_done := false  # (the test hooks below: once a pass)


func _process(_dt: float) -> void:
	if auto and state != RESULTS:
		_ac_tick()
		if state == RUN and not _ac_test_done and AutoConfig.pass_n == 1 and float(m.mission_t) - _go_t >= 5.0:
			if AutoConfig.shots_dir != "":
				_ac_test_done = true
				var img := get_viewport().get_texture().get_image()
				if img != null:
					img.save_png(AutoConfig.shots_dir.path_join("autoconfig_progress.png"))
				print("AUTOCONFIG shot autoconfig_progress.png")
			if AutoConfig.cancel_at > 0.0 and float(m.mission_t) - _go_t >= AutoConfig.cancel_at:
				_ac_test_done = true
				var ev := InputEventKey.new()
				ev.keycode = KEY_ESCAPE
				ev.physical_keycode = KEY_ESCAPE
				ev.pressed = true
				Input.parse_input_event(ev)
				print("AUTOCONFIG test: Esc in pass 1")
	match state:
		LOCK:
			_lock_tick()
			if _shots != "" and _frames == 40:
				_shot("1_warmup_overlay")
		RUN:
			_run_tick()
			if _shots != "" and _shot_n == 1 and float(m.mission_t) - _go_t >= 8.0:
				_shot("2_live_panel")
			if _shots != "" and not _shot_times.is_empty() and float(m.mission_t) - _go_t >= float(_shot_times[0]):
				var at := float(_shot_times.pop_front())
				var was := _panel_layer.visible
				_panel_layer.visible = false
				await RenderingServer.frame_post_draw
				var img := get_viewport().get_texture().get_image()
				if img != null:
					DirAccess.make_dir_recursive_absolute(_shots)
					img.save_png(_shots.path_join("run_%02ds.png" % roundi(at)))
				print("BENCH shot run_%02ds" % roundi(at))
				_panel_layer.visible = was
		RESULTS:
			if _shots != "" and _shot_n == 2:
				_shot_n = 3
				await RenderingServer.frame_post_draw
				await RenderingServer.frame_post_draw
				_shot("3_results")
				get_tree().paused = false
				get_tree().quit.call_deferred()


func _shot(name: String) -> void:
	_shot_n += 1
	DirAccess.make_dir_recursive_absolute(_shots)
	var img := get_viewport().get_texture().get_image()
	if img != null:
		img.save_png(_shots.path_join("%s.png" % name))
	print("BENCH shot %s" % name)


func _input(e: InputEvent) -> void:
	if not (e is InputEventKey and e.pressed and not e.echo):
		return
	var k: int = e.keycode
	if k == KEY_DELETE:
		return  # (the bug note: every scene, these too)
	if auto and state != RESULTS and k in [KEY_ESCAPE, KEY_F9]:
		get_viewport().set_input_as_handled()  # (F9 would restart the pass: not here)
		if k == KEY_ESCAPE:
			AutoConfig.cancel(get_tree())
		return
	match state:
		LOCK:
			get_viewport().set_input_as_handled()  # (the lock can't be dismissed)
		RUN:
			if k == KEY_F10:
				get_viewport().set_input_as_handled()
				_finish("F10")
			elif k == KEY_F11:
				get_viewport().set_input_as_handled()
				_panel_on = not _panel_on
				_panel_layer.visible = _panel_on
		RESULTS:
			get_viewport().set_input_as_handled()
			if k == KEY_F9:
				get_tree().paused = false
				print("DEBUG SCENE: restart (the benchmark again)")
				get_tree().reload_current_scene.call_deferred()
			elif k == KEY_F10:
				_res_box.visible = false
				_layer.visible = false
				_dim.visible = false
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
				_start_run()
				get_tree().paused = false
			elif k == KEY_ESCAPE:
				get_tree().paused = false
				DebugScenes.clear()
				DebugScenes.menu_page = true
				get_tree().change_scene_to_file.call_deferred("res://menu.tscn")


## The passes' edges: the first and the last node to run in each (process, physics).
class _Mark extends Node:
	var bench: FpsBench
	var first := true

	func _process(_d: float) -> void:
		var now := Time.get_ticks_usec()
		if first:
			bench._proc_a = now
		elif bench._proc_a > 0:
			bench._proc_span = now - bench._proc_a

	func _physics_process(_d: float) -> void:
		var now := Time.get_ticks_usec()
		if first:
			bench._phys_a = now
		elif bench._phys_a > 0:
			bench._phys_acc += now - bench._phys_a
			bench._phys_n += 1
