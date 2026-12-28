class_name Hitch
## Hitch hunting (--hitchlog, a test flag): every section main.gd's profiler times (player, wingmen,
## swarm, mission...) and any other one wrapped in t()/lap() that takes HITCH_US or more is noted as
##   HITCH <physics frame> <mission time> <label> <ms>
## and every frame over 25 ms as HITCHFRAME (its process pass, physics ticks and the rest); all of
## it is held in memory and printed at --quit (a print mid-run is a hitch of its own: a few ms when
## stdout goes to a pipe or a file), with HITCHAGG lines: each label's ms per frame, calls, worst.
##   var t0 := Hitch.t()  ...  Hitch.lap("swarm.wake", t0)
## Reading it: a headless story run is nearly deterministic, so a section that spikes on the same
## physics frame in two or three runs is real work (a spawn, a load, a rebuild); one that spikes at
## random is the machine (another process took the core). Headless, the "other" part of a frame is
## mostly the engine's own idle sleep (it caps a window-less run at ~145 fps) and means nothing;
## judge headless runs on the process pass + physics ticks.
## enter(label) at the top of a _process / _physics_process charges the time since the previous
## enter() to the previous label: sprinkled over every script's callbacks (temporarily) it names a
## stall anywhere in the passes, the engine's work between them included.
## Off (no flag): one bool test per call.
## --cpuprof (a test flag; with or without --hitchlog): the same sections timed, silently (no HITCH
## lines, no periodic prints: a print is a hitch of its own), counted from CPUPROF_WARM s into the
## mission, and printed at --quit as CPUPROF lines: each section's ms per frame, then the frame's
## passes (process, physics ticks, render + wait for the screen) and PERF's frame times (main.gd).
## A per-system CPU breakdown for a benchmark run (median several runs on a busy machine).

const HITCH_US := 3000
static var hitch_us := int(_arg_f("--hitch-us=", HITCH_US))  # (--hitch-us=1000: note the smaller ones too, a tick's parts)
const CPUPROF_WARM := 6.0  # (s) the first seconds of the mission (the load, the first pipelines) left out
## --cpuprof-from=<s>: the tally starts that far into the mission instead (a late moment of a long story run, e.g. the
## LASERJAGD hold wave at T+5:18: --cpuprof-from=318 --quit=360)
static var cpuprof_from := _arg_f("--cpuprof-from=", CPUPROF_WARM)


static func _arg_f(key: String, dflt: float) -> float:
	for a in OS.get_cmdline_user_args():
		if a.begins_with(key):
			return float(a.substr(key.length()))
	return dflt

static var cpuprof := "--cpuprof" in OS.get_cmdline_user_args()
static var hitchlog := "--hitchlog" in OS.get_cmdline_user_args()
static var on := hitchlog or cpuprof
static var _f0 := 0  # (--cpuprof) the process frame the tally started over on
static var mission_t := 0.0  # (main.gd keeps it)

static var _out := PackedStringArray()
static var _last_us := 0
static var _last_label := ""
static var _agg := {}  # label -> [us total, calls, worst us]
## (the FPS benchmark, scripts/fps_bench.gd) each section's us since FpsBench last took it: the worst frames'
## per-system breakdown. Off (frame_on false): untouched.
static var frame_on := false
static var frame := {}


static func t() -> int:
	return Time.get_ticks_usec() if on else 0


static func lap(label: String, t0: int) -> void:
	if on:
		var us := Time.get_ticks_usec() - t0
		_add("=" + label, us)
		if us >= hitch_us and hitchlog:
			_out.append("HITCH %d %.2f %s %.1f" % [Engine.get_physics_frames(), mission_t, label, us / 1000.0])


## SUB-SECTIONS (swarm.*, wing.*, weap.*: the perf pass 2026-10-21): only with --cpuprof or --hitchsub, never in a
## plain benchmark run (a dozen laps per wingman per tick cost ~0.2 ms a tick on their own).
## --cpuprof-nosub: --cpuprof with the top-level sections only (an A/B's totals without the sub-laps' own cost: the allies'
## per-unit laps are ~0.15 ms a tick of it; stage 4 of docs/multicore_plan.md).
static var sub := ("--cpuprof" in OS.get_cmdline_user_args() and not "--cpuprof-nosub" in OS.get_cmdline_user_args()) or "--hitchsub" in OS.get_cmdline_user_args()


static func ts() -> int:
	return Time.get_ticks_usec() if on and sub else 0


static func lap_s(label: String, t0: int) -> void:
	if on and sub:
		lap(label, t0)


## lap_s() that hands back the next lap's start (a chain of sub-sections through one function).
static func lap2(label: String, t0: int) -> int:
	if not (on and sub):
		return 0
	lap(label, t0)
	return Time.get_ticks_usec()


## A sub-section's time summed by its caller over many small pieces (e.g. per round in Weapons._move_tracers: a lap
## each would cost more than the piece), charged once as one call.
static func add_s(label: String, us: int) -> void:
	if on and sub:
		_add("=" + label, us)


## (--hitchlog) A line of its own in the dump, stamped like a HITCH (e.g. a blocking load that should
## have been in the background: Radio's COLD lines).
static func note(text: String) -> void:
	if hitchlog:
		_out.append("%s %d %.2f %s" % ["NOTE", Engine.get_physics_frames(), mission_t, text])


static func enter(label: String) -> void:
	if on:
		var now := Time.get_ticks_usec()
		if _last_us > 0:
			var us := now - _last_us
			_add(_last_label, us)
			if us >= HITCH_US * 3 and hitchlog:
				_out.append("HITCH %d %.2f >%s %.1f" % [Engine.get_physics_frames(), mission_t, _last_label, us / 1000.0])
		_last_us = now
		_last_label = label


static func _add(label: String, us: int) -> void:
	var a: PackedInt64Array = _agg.get(label, PackedInt64Array([0, 0, 0]))
	a[0] += us
	a[1] += 1
	a[2] = maxi(a[2], us)
	_agg[label] = a
	if frame_on:
		frame[label] = int(frame.get(label, 0)) + us


## (--cpuprof) Start the tally over (main.gd, CPUPROF_WARM s into the mission).
static func cpu_restart() -> void:
	_agg.clear()
	_last_us = 0
	_f0 = Engine.get_process_frames()


## Print what was caught (main.gd, at --quit).
static func dump() -> void:
	if on:
		if not _out.is_empty():
			print("\n".join(_out))
		_out.clear()
		var keys := _agg.keys()
		keys.sort_custom(func(a, b): return _agg[a][0] > _agg[b][0])
		var f := maxf(Engine.get_process_frames() - _f0, 1.0)
		for k in (keys if "--cpuprof-all" in OS.get_cmdline_user_args() else keys.slice(0, 80)):  # (--cpuprof-all: every section, not the top 80)
			var a: PackedInt64Array = _agg[k]
			print("%s %-34s %7.3f ms/frame  %6d calls  worst %.1f ms" % ["CPUPROF" if cpuprof else "HITCHAGG", k, a[0] / 1000.0 / f, a[1], a[2] / 1000.0])


# --- pipeline compiles (--pipelog, with --hitchlog; a window, not --headless) ------------------
## Each frame the renderer compiled pipelines: a PIPE line with the counts by kind and the drawable
## nodes added to the tree in the 2 s before (their meshes and materials), the usual suspects.
static var pipelog := "--pipelog" in OS.get_cmdline_user_args()
static var _added: Array = []  # [process frame, WeakRef]
static var _pc := PackedInt64Array([-1, 0, 0, 0, 0])
const _PMON := [Performance.PIPELINE_COMPILATIONS_CANVAS, Performance.PIPELINE_COMPILATIONS_MESH, Performance.PIPELINE_COMPILATIONS_SURFACE,
	Performance.PIPELINE_COMPILATIONS_DRAW, Performance.PIPELINE_COMPILATIONS_SPECIALIZATION]


static func watch_tree(tree: SceneTree) -> void:
	if pipelog:
		tree.node_added.connect(_on_added)


static func _on_added(n: Node) -> void:
	if n is GeometryInstance3D:
		_added.append([Engine.get_process_frames(), weakref(n)])
		if _added.size() > 3000:
			_added = _added.slice(1500)


static func pipes() -> void:
	if not pipelog:
		return
	var now := PackedInt64Array([0, 0, 0, 0, 0])
	var any := false
	for i in 5:
		now[i] = int(Performance.get_monitor(_PMON[i]))
		if _pc[0] >= 0 and now[i] != _pc[i]:
			any = true
	if any:
		var f := Engine.get_process_frames()
		var s := "PIPE t %.2f frame %d: canvas +%d mesh +%d surface +%d draw +%d spec +%d |" % [mission_t, f, now[0] - _pc[0], now[1] - _pc[1],
			now[2] - _pc[2], now[3] - _pc[3], now[4] - _pc[4]]
		var seen := {}
		for e in _added:
			if f - int(e[0]) > 120:
				continue
			var n = (e[1] as WeakRef).get_ref()
			if n == null or not (n as Node).is_inside_tree():
				continue
			var d := describe(n)
			if not seen.has(d):
				seen[d] = true
				s += " [" + d + "]"
		_out.append(s)
	_pc = now


static func _mat(m: Material) -> String:
	if m == null:
		return "-"
	if m is ShaderMaterial:
		var sh := (m as ShaderMaterial).shader
		return sh.resource_path.get_file() if sh and sh.resource_path != "" else "shader?"
	if m is BaseMaterial3D:
		var b := m as BaseMaterial3D
		return "std(tr%d sh%d bb%d vc%d tex%d)" % [b.transparency, b.shading_mode, b.billboard_mode, int(b.vertex_color_use_as_albedo), int(b.albedo_texture != null)]
	return m.get_class()


static func describe(n: Node) -> String:
	var mesh: Mesh = null
	if n is MeshInstance3D:
		mesh = (n as MeshInstance3D).mesh
	elif n is MultiMeshInstance3D and (n as MultiMeshInstance3D).multimesh:
		mesh = (n as MultiMeshInstance3D).multimesh.mesh
	var mats := []
	var mo := (n as GeometryInstance3D).material_override
	if mo:
		mats.append("ovr " + _mat(mo))
	elif mesh:
		for i in mesh.get_surface_count():
			var sm: Material = (n as MeshInstance3D).get_surface_override_material(i) if n is MeshInstance3D else null
			mats.append(_mat(sm if sm else mesh.surface_get_material(i)))
	return "%s %s %s" % [n.get_class(), String(n.name).left(24), ",".join(mats)]
