class_name EventLog
extends Node
## The always-on flight recorder for BUG NOTE reports (scripts/bug_note.gd): what happened in the
## last minute or so, and how smooth the frames were, so a Delete report can say "this is what led
## up to it". Nothing here is ever written to disk on its own; BugNote reads it at the press.
##
##   EVENTS  a fixed ring of N entries (preallocated parallel arrays: no allocation per event, none
##           per frame): radio lines (radio.gd), damage taken (pilot_mech.gd _hit_part, merged per
##           part and cause within a second and a half), and, from a 4 Hz poll of a few fields that
##           allocates nothing unless something changed: kills (merged), movement mode, phase
##           (pod / on foot), deaths and downs (you and the wing), clingers, overheat, low
##           propellant, the laser charge on you, weapons (pintles, safeties, fire selector),
##           the camera view and the tactical map, objective / prompt text, story beats, scenes,
##           players joining / leaving; key presses that matter (_input: the game's actions,
##           Esc, F-keys; not the movement keys, nothing while a text box has focus).
##   FRAMES  every frame's time (usec) in a PackedInt32Array ring (FT_N: ~30 s at 144 fps) and the
##           hitches (>= HITCH_MS) with when they came: fps, the 1% low, the worst frame.
##
## Cost: per frame, one ticks read, two array writes and a compare (~0.2 us); per event, a few
## array writes. The poll: a handful of property reads 4x a second. The test (--bugnote-test)
## measures it and prints EVENTLOG BENCH.

enum { RADIO, KILL, DAMAGE, DEATH, MODE, WEAPON, WARN, KEY, VIEW, OBJECTIVE, SCENE, NET, NOTE }
const CAT_NAMES := ["RADIO", "KILLS", "DAMAGE", "DEATH", "MODE", "WEAPON", "WARN", "KEY", "VIEW", "OBJECTIVE", "SCENE", "NET", "NOTE"]
const N := 256
const FT_N := 4096
const HITCH_MS := 50
const HITCH_N := 32
const POLL_S := 0.25
## Actions worth a line when pressed (movement, boost, fire are left out: too many, and the mode
## changes they cause are logged anyway).
const KEY_ACTIONS := ["stance", "haf", "assist", "jump", "descend", "weapon_toggle", "pintle_auto", "aux_auto", "chase_view", "controls", "tactical_map", "chaff",
	"safety_arms", "safety_pintles", "fire_mode", "weapons_order", "self_destruct", "eject", "reload", "zoom", "formation",
	"sys_voice", "embark", "feed", "flashlight", "pause", "walk_toggle", "low_res", "screen_look", "hud_style", "chat", "restart", "music_channel", "music_next",
	"mission_key_1", "mission_key_2", "mission_key_3", "mission_key_4"]

static var node: EventLog
static var _t := PackedInt32Array()  # ms (ticks) of the first of a merged run
static var _te := PackedInt32Array()  # ms of the last
static var _mt := PackedFloat32Array()  # mission time (-1: not in a mission)
static var _cat := PackedByteArray()
static var _a: Array = []  # String: who / what
static var _b: Array = []  # String: detail
static var _c: Array = []  # String: text (radio)
static var _v := PackedFloat32Array()
static var _v2 := PackedFloat32Array()
static var _n := PackedInt32Array()  # times merged
static var _head := 0
static var _count := 0
static var _in_mission := false

static var ft := PackedInt32Array()  # frame times, usec
static var ft_head := 0
static var ft_count := 0
static var _last_us := 0
static var hitch_ms := PackedInt32Array()  # [when (ticks ms), frame ms] pairs
static var hitch_mt := PackedFloat32Array()
static var hitch_head := 0
static var hitch_why := PackedStringArray()  # each hitch's frame: its biggest sections (main.gd's _prof), its physics ticks
## WHAT A HITCH WAS (perf 2026-11-18: a played run's 50-80 ms frames came with no clue): main.gd's _prof sections
## summed since the last frame (always on: a clock read and a dict add per section) and the physics ticks run in it;
## a hitch frame keeps its biggest three and the total, so the report names it without DETAILED or a test flag.
static var frame_us := {}
static var frame_ticks := 0
static var hitch_count := 0

# the poll's last seen values
var _poll_t := 0.0
var _scene := ""
var _mode := ""
var _phase := ""
var _alive := true
var _flags := 0
var _wpn := 0
var _fire_mode := ""
var _view := 0
var _kills := 0
var _objective := ""
var _prompt := ""
var _haf_msg := ""
var _beat := ""
var _wing := PackedInt32Array()
var _peers := 0
var _player_id := 0


static func setup(parent: Node) -> void:
	_alloc()
	node = EventLog.new()
	node.name = "EventLog"
	node.process_mode = Node.PROCESS_MODE_ALWAYS
	node.process_priority = -999
	parent.add_child(node)
	var late := _Late.new()
	late.name = "EventLogLate"
	late.process_mode = Node.PROCESS_MODE_ALWAYS
	late.process_priority = 1000000
	parent.add_child(late)
	RenderingServer.frame_pre_draw.connect(_mark_draw)


static func _alloc() -> void:
	if _t.size() == N:
		return
	_t.resize(N)
	_te.resize(N)
	_mt.resize(N)
	_cat.resize(N)
	_v.resize(N)
	_v2.resize(N)
	_n.resize(N)
	_a.resize(N)
	_b.resize(N)
	_c.resize(N)
	_a.fill("")
	_b.fill("")
	_c.fill("")
	ft.resize(FT_N)
	hitch_ms.resize(HITCH_N * 2)
	hitch_mt.resize(HITCH_N)
	hitch_why.resize(HITCH_N)


## One event. merge_ms > 0: the same (cat, a, b) as the last entry within merge_ms adds to it
## (v summed, v2 replaced, counted) instead of taking a new slot.
static func add(cat: int, a: String, b := "", c := "", v := 0.0, v2 := 0.0, merge_ms := 0) -> void:
	if _t.size() != N:
		_alloc()
	var now := Time.get_ticks_msec()
	if merge_ms > 0 and _count > 0:
		var l := (_head - 1 + N) % N
		if _cat[l] == cat and now - _te[l] <= merge_ms and _a[l] == a and _b[l] == b:
			_te[l] = now
			_v[l] += v
			_v2[l] = v2
			_n[l] += 1
			return
	var i := _head
	_t[i] = now
	_te[i] = now
	_mt[i] = Hitch.mission_t if _in_mission else -1.0
	_cat[i] = cat
	_a[i] = a
	_b[i] = b
	_c[i] = c
	_v[i] = v
	_v2[i] = v2
	_n[i] = 1
	_head = (_head + 1) % N
	_count = mini(_count + 1, N)


## radio.gd: a line went on the air ([id, speaker, text, ...]).
static func radio(line: Array) -> void:
	if line.size() >= 3:
		add(RADIO, String(line[1]), String(line[0]), String(line[2]))


## pilot_mech.gd: the player's machine took a hit (merged per part and cause).
static func damage(part: String, amount: float, what: String, left: float) -> void:
	add(DAMAGE, part, what, "", amount, left, 1500)


static func clear() -> void:
	_head = 0
	_count = 0


## The events of the last `secs` seconds (at least `min_n` of the newest), oldest first:
## [{t_ms, te_ms, mt, cat, a, b, c, v, v2, n}].
static func recent(secs: float, min_n := 0) -> Array:
	var out: Array = []
	var now := Time.get_ticks_msec()
	for k in _count:
		var i := (_head - 1 - k + N * 2) % N
		if now - _te[i] > secs * 1000.0 and k >= min_n:
			break
		out.append({"t": _t[i], "te": _te[i], "mt": _mt[i], "cat": int(_cat[i]), "a": _a[i], "b": _b[i], "c": _c[i], "v": _v[i], "v2": _v2[i], "n": _n[i]})
	out.reverse()
	return out


## Frame stats over the last `secs` seconds: {frames, secs, fps, low1, worst_ms, over33, over50, median_ms}.
static func frame_stats(secs: float) -> Dictionary:
	var us_lim := int(secs * 1e6)
	var sum := 0
	var arr := PackedInt32Array()
	for k in ft_count:
		var i := (ft_head - 1 - k + FT_N * 2) % FT_N
		var f := ft[i]
		arr.append(f)
		sum += f
		if sum >= us_lim:
			break
	if arr.is_empty() or sum <= 0:
		return {}
	arr.sort()
	var n := arr.size()
	var over33 := 0
	var over50 := 0
	for f in arr:
		if f > 33333:
			over33 += 1
		if f > 50000:
			over50 += 1
	var p99: int = arr[clampi(int(ceil(n * 0.99)) - 1, 0, n - 1)]
	# the 1% low: the mean fps of the slowest 1% of frames
	var slow := maxi(n / 100, 1)
	var slow_sum := 0
	for k in slow:
		slow_sum += arr[n - 1 - k]
	return {"frames": n, "secs": sum / 1e6, "fps": n / (sum / 1e6), "low1": 1e6 / (slow_sum / float(slow)), "p99_ms": p99 / 1000.0,
		"worst_ms": arr[n - 1] / 1000.0, "median_ms": arr[n / 2] / 1000.0, "over33": over33, "over50": over50}


## The newest hitches, newest first: [[ticks ms, frame ms, mission time, what it was]].
static func hitches(max_n := 12) -> Array:
	var out: Array = []
	for k in mini(hitch_count, max_n):
		var i := (hitch_head - 1 - k + HITCH_N * 2) % HITCH_N
		out.append([hitch_ms[i * 2], hitch_ms[i * 2 + 1], hitch_mt[i], hitch_why[i]])
	return out


## A hitch frame's own sections: "2 ticks; wingmen 31.0, swarm 4.2, mission 2.1 (game 40.3 ms)" ("" outside a mission).
static func _frame_why() -> String:
	if frame_us.is_empty():
		return ""
	var keys := frame_us.keys()
	keys.sort_custom(func(a, b): return frame_us[a] > frame_us[b])
	var total := 0
	for k in keys:
		total += int(frame_us[k])
	var parts := PackedStringArray()
	for k in mini(keys.size(), 3):
		parts.append("%s %.1f" % [keys[k], frame_us[keys[k]] / 1000.0])
	# (the rest of the frame: the engine's own process / physics pass times (every node's callbacks), the renderer's
	# CPU setup, and pipelines (shaders) built: when all of it is small too, the stall was the GPU / the present / the OS)
	var pipes := _pipelines()
	var dp := pipes - _pipes_last
	# (our own marks: the engine's TIME_* monitors are a frame behind and missed a 439 ms tick)
	var pre := (_phys0_us - _last_us) / 1000.0 if _phys0_us > 0 else -1.0
	var phy := (Time.get_ticks_usec() - _phys0_us) / 1000.0 if _phys0_us > 0 else -1.0
	return "%d tick%s; %s (game %.1f ms) | before the ticks %.1f ms (%s), the ticks %.1f ms, render setup %.1f ms%s" % [
		frame_ticks, "" if frame_ticks == 1 else "s", ", ".join(parts), total / 1000.0, pre, _pre_why(), phy,
		RenderingServer.get_frame_setup_time_cpu(), (", %d pipelines built" % dp) if dp > 0 else ""]


## WHAT "BEFORE THE TICKS" WAS (2026-12-10: HIVE BEACH: HORDE's 63-114 ms frames, ~50 ms of each before the ticks and
## nothing to say what). Three clock reads a frame, after the last node's _process of the frame before:
##   _late_us   every node's _process done (the _Late node: the last of the pass)
##   _free_us   the render thread done drawing the frame before that (a call queued to it at _late_us, run on it: the main
##              thread waits for it there; with the renderer on the main thread it runs at once)
##   _draw_us   past that wait, the new frame's draw about to be queued (RenderingServer.frame_pre_draw)
## so the span splits into the scripts, the wait for the render thread (its drawing, the GPU, the screen), the timers, tweens,
## deferred calls and freed nodes, and the rest (the window's events; the drawing too when it's on the main thread).
static var _late_us := 0
static var _free_us := 0
static var _draw_us := 0
## --stall-log=<ms> (a test flag): every frame that long as a STALL line, with the render thread's own side of it (read on it,
## _mark_end): how long its last draw took, the GPU's and the screen's wait in it, and what the frame added (nodes, memory).
static var _stall_ms := _stall_arg()
## --rt-slow=<ms> (a test flag, with --stall-log and --render-thread separate): the render thread held that long ahead of every
## draw, as a slow graphics card holds it: whatever on the main thread waits for the renderer then waits in full, on any GPU.
static var _rt_slow := Hitch._arg_f("--rt-slow=", 0.0)
static var _rt0_us := 0  # (on the render thread) its draw began
static var _rt_mutex := Mutex.new()
static var _rt := PackedFloat64Array([0, 0, 0, 0, 0, 0, 0])  # its last draw: ms, the setup, the window's / the world view's CPU, their GPU, video MB
static var _rt_rids: Array = [RID(), RID()]  # the window's viewport, the world view's
static var _was := PackedFloat64Array([0, 0, 0, 0])  # last frame's objects, nodes, static MB, video MB


static func _stall_arg() -> float:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--stall-log"):
			return float(a.get_slice("=", 1)) if "=" in a else 30.0
	return 0.0


class _Late extends Node:
	func _process(_dt: float) -> void:
		EventLog._late_us = Time.get_ticks_usec()
		if EventLog._stall_ms > 0.0:
			EventLog._gap("the last nodes")
		RenderingServer.call_on_render_thread(EventLog._mark_free)


## (on the render thread)
static func _mark_free() -> void:
	_free_us = Time.get_ticks_usec()


## (on the render thread, just ahead of a frame's draw)
static func _mark_rt0() -> void:
	_rt0_us = Time.get_ticks_usec()
	if _rt_slow > 0.0:
		OS.delay_usec(int(_rt_slow * 1000.0))


static func _mark_draw() -> void:
	_draw_us = Time.get_ticks_usec()
	if _stall_ms > 0.0:
		RenderingServer.call_on_render_thread(EventLog._mark_rt0)


## (--stall-log, on the render thread: its draw is done, or was by this frame's first tick)
static func _mark_end(win: RID, world: RID) -> void:
	var r := PackedFloat64Array([(Time.get_ticks_usec() - _rt0_us) / 1000.0, RenderingServer.get_frame_setup_time_cpu(),
		RenderingServer.viewport_get_measured_render_time_cpu(win), RenderingServer.viewport_get_measured_render_time_cpu(world) if world.is_valid() else 0.0,
		RenderingServer.viewport_get_measured_render_time_gpu(win), RenderingServer.viewport_get_measured_render_time_gpu(world) if world.is_valid() else 0.0,
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576.0])
	_rt_mutex.lock()
	_rt = r
	_rt_mutex.unlock()


## (--stall-log) WHOSE _process it was: a marker node after every child of the tree's root, the scene and its world, so the
## longest stretch between two of them names the node whose branch ran in it.
static var _gap_last := 0
static var _gap_worst := 0
static var _gap_who := ""
var _gap_t := 0.0


class _Gap extends Node:
	var who := ""
	func _process(_dt: float) -> void:
		EventLog._gap(who)


static func _gap(who: String) -> void:
	var now := Time.get_ticks_usec()
	var d := now - (_gap_last if _gap_last > 0 else _last_us)
	_gap_last = now
	if d > _gap_worst:
		_gap_worst = d
		_gap_who = who


func _gap_marks() -> void:
	var under: Array = [get_tree().root, get_tree().current_scene, Game.world_root]
	for p in under:
		if not (p is Node) or not is_instance_valid(p) or not (p as Node).is_inside_tree():
			continue
		for c: Node in (p as Node).get_children():
			if c is _Gap or c is _Late or c.has_meta("_gap"):
				continue
			c.set_meta("_gap", true)
			var g := _Gap.new()
			var sc = c.get_script()
			g.who = "%s %s" % [c.get_class(), (sc as Script).resource_path.get_file() if sc is Script and (sc as Script).resource_path != "" else String(c.name)]
			g.process_mode = Node.PROCESS_MODE_ALWAYS
			(p as Node).add_child(g)
			(p as Node).move_child(g, c.get_index() + 1)
			c.tree_exited.connect(g.queue_free)


## (--stall-log) once a frame: the viewports timed, a long frame's line.
func _stall_tick(us: int) -> void:
	var cs := get_tree().current_scene
	var wvp = cs.get("world_vp") if cs != null else null
	var win := get_viewport().get_viewport_rid()
	var world: RID = (wvp as Viewport).get_viewport_rid() if wvp is Viewport and is_instance_valid(wvp) else RID()
	if _rt_rids[0] != win or _rt_rids[1] != world:
		_rt_rids = [win, world]
		for r: RID in _rt_rids:
			if r.is_valid():
				RenderingServer.viewport_set_measure_render_time(r, true)
	_rt_mutex.lock()
	var r := _rt.duplicate()
	_rt_mutex.unlock()
	var now := PackedFloat64Array([Performance.get_monitor(Performance.OBJECT_COUNT), Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
		Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0, r[6]])
	if us >= _stall_ms * 1000.0:
		LogBatch.out("STALL %.2f frame %d  %.1f ms  longest _process %.1f ms: %s  [%s]  render thread's draw %.1f ms (setup %.1f, window cpu %.1f gpu %.1f, world cpu %.1f gpu %.1f)  objects %+d nodes %+d memory %+.1f MB video %+.1f MB" % [
			_hitch_tag(), Engine.get_process_frames(), us / 1000.0, _gap_worst / 1000.0, _gap_who, _frame_why(), r[0], r[1], r[2], r[4], r[3], r[5],
			int(now[0] - _was[0]), int(now[1] - _was[1]), now[2] - _was[2], now[3] - _was[3]])
	_was = now
	_gap_last = 0
	_gap_worst = 0
	_gap_t -= get_process_delta_time()
	if _gap_t <= 0.0:
		_gap_t = 1.0
		_gap_marks()


## "last frame's scripts 3.1, the wait for the render thread 46.0, timers and freed nodes 0.2, the rest 1.6"
static func _pre_why() -> String:
	if _phys0_us == 0 or _late_us < _last_us or _phys0_us < _late_us:
		return "last frame's other nodes, render, present"
	if _draw_us < _late_us or _phys0_us < _draw_us:  # (nothing drawn: headless)
		return "last frame's scripts %.1f, the rest %.1f" % [(_late_us - _last_us) / 1000.0, (_phys0_us - _late_us) / 1000.0]
	var free := clampi(_free_us, _late_us, _draw_us)
	return "last frame's scripts %.1f, the wait for the render thread %.1f, timers and freed nodes %.1f, the rest %.1f" % [
		(_late_us - _last_us) / 1000.0, (free - _late_us) / 1000.0, (_draw_us - free) / 1000.0, (_phys0_us - _draw_us) / 1000.0]


static var _pipes_last := 0
static var _phys0_us := 0  # this frame's first physics tick began (EventLog's _physics_process runs first)


static func _pipelines() -> int:
	return int(Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_CANVAS) + Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_MESH)
		+ Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SURFACE) + Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_DRAW)
		+ Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SPECIALIZATION))


# ---- per frame: the frame time; 4 Hz: the poll ----

func _enter_tree() -> void:
	process_physics_priority = -100000  # (first of every tick's callbacks: _phys0_us marks where the ticks began)


func _physics_process(_dt: float) -> void:
	if _phys0_us == 0:
		_phys0_us = Time.get_ticks_usec()
		if _stall_ms > 0.0 and _rt0_us > 0 and (_rt_rids[0] as RID).is_valid():
			RenderingServer.call_on_render_thread(EventLog._mark_end.bind(_rt_rids[0], _rt_rids[1]))


func _process(dt: float) -> void:
	var now := Time.get_ticks_usec()
	if _last_us > 0:
		var us := mini(now - _last_us, 2000000000)
		ft[ft_head] = us
		ft_head = (ft_head + 1) % FT_N
		if ft_count < FT_N:
			ft_count += 1
		if us >= HITCH_MS * 1000:
			hitch_ms[hitch_head * 2] = int(now / 1000)
			hitch_ms[hitch_head * 2 + 1] = us / 1000
			hitch_mt[hitch_head] = _hitch_tag()
			hitch_why[hitch_head] = _frame_why()
			hitch_head = (hitch_head + 1) % HITCH_N
			hitch_count = mini(hitch_count + 1, HITCH_N)
		if _stall_ms > 0.0:
			_stall_tick(us)
	_last_us = now
	frame_us.clear()
	frame_ticks = 0
	_pipes_last = _pipelines()
	_phys0_us = 0
	_poll_t += dt
	if _poll_t >= POLL_S:
		_poll_t = 0.0
		_poll()


## What a hitch frame was: the mission time (>= 0), -1 the menus / lounge, -2 under the loading
## screen (a stage of the build), -3 the BUG NOTE itself (its screenshot read-back, its save),
## -4 a scene change (mission -> lounge: the frame the old scene went and the new one came).
func _hitch_tag() -> float:
	if LoadingScreen.showing() and not LoadingScreen.homeward_up():  # (the way home's: the scene change below, as before it)
		return -2.0
	if BugNote.is_open:
		return -3.0
	var cs := get_tree().current_scene
	var sp := cs.scene_file_path if cs != null else ""
	if sp != _scene:
		return -4.0  # (the 4 Hz poll hasn't seen the new scene yet: the old one's clock would be stale)
	return Hitch.mission_t if _in_mission else -1.0


func _poll() -> void:
	var cs := get_tree().current_scene
	var sp := cs.scene_file_path if cs != null else ""
	if sp != _scene:
		_scene = sp
		DeathLog.clear()
		_in_mission = sp.ends_with("main.tscn")
		add(SCENE, sp.get_file().get_basename(), String(Game.mission_id) if _in_mission else "")
		_mode = ""
		_phase = ""
		_alive = true
		_flags = 0
		_wpn = 0
		_fire_mode = ""
		_view = 0
		_kills = 0
		_objective = ""
		_prompt = ""
		_haf_msg = ""
		_beat = ""
		_wing.resize(0)
		_player_id = 0
	var peers := Net.roster.size() if Net.online() else 0
	if peers != _peers:
		add(NET, "pilots", "%s, %d pilots" % [Net.role, peers] if Net.online() else "solo")
		_peers = peers
	if _in_mission and cs != null:
		_poll_mission(cs)


func _poll_mission(m: Node) -> void:
	var p = m.get("player")
	if not (p is PilotMech) or not is_instance_valid(p):
		return
	if p.get_instance_id() != _player_id:
		_player_id = p.get_instance_id()
		_mode = ""
		_phase = ""
		_alive = true
		_flags = 0
	var mode := Hud.mode_text(p)
	if mode != _mode:
		if _mode != "":
			add(MODE, mode, _mode)
		_mode = mode
	var ph := String(p.phase)
	if ph != _phase:
		if _phase != "":
			add(MODE, "phase " + ph, _phase)
		_phase = ph
	if bool(p.alive) != _alive:
		_alive = bool(p.alive)
		if not _alive:
			add(DEATH, "YOU", String(p.cause))
	var fl := 0
	if bool(p.downed):
		fl |= 1
	if bool(p.pinned):
		fl |= 2
	if bool(p.overheated):
		fl |= 4
	if float(p.propellant) < 15.0:
		fl |= 8
	if int(p.latched) > 0:
		fl |= 16
	if bool(p.jump_lost):
		fl |= 32
	var ln = m.get("lasers")
	if ln != null and is_instance_valid(ln) and float(ln.get("charge")) > 0.25:
		fl |= 64
	if fl != _flags:
		var names := ["KNOCKED DOWN", "PINNED", "OVERHEATED", "PROPELLANT LOW", "BETA CLINGING", "JUMP UNITS LOST", "LASER CHARGE ON YOU"]
		for k in names.size():
			var bit := 1 << k
			if (fl & bit) != (_flags & bit):
				add(WARN, names[k], "on" if fl & bit else "off", "", float(p.latched) if bit == 16 else 0.0)
		_flags = fl
	var w = m.get("weapons")
	if w != null and is_instance_valid(w):
		var safe: Dictionary = w.safe
		var wb := (1 if w.use_pintles else 0) | (2 if safe.get("arms", false) else 0) | (4 if safe.get("pintles", false) else 0)
		if wb != _wpn:
			add(WEAPON, "pintles %s" % ("DEPLOYED" if wb & 1 else "stowed"), "arms %s, pintles %s" % ["SAFE" if wb & 2 else "ARMED", "SAFE" if wb & 4 else "ARMED"])
			_wpn = wb
		var fm: String = w.mode_text()
		if fm != _fire_mode:
			if _fire_mode != "":
				add(WEAPON, "fire selector " + fm)
			_fire_mode = fm
	var hud = m.get("hud")
	var vb := (1 if m.get("chase") else 0) | (2 if m.get("_chase_front") else 0) | (4 if m.get("_outside") else 0)
	if hud != null and is_instance_valid(hud):
		var tac = hud.get("tac")
		if tac != null and is_instance_valid(tac) and tac.get("held"):
			vb |= 8
		var ob: String = hud.objective_text()
		if ob != _objective:
			_objective = ob
			if _objective != "":
				add(OBJECTIVE, _objective.replace("\n", " / "))
		if hud.prompt_text != _prompt:
			_prompt = hud.prompt_text
			if _prompt != "":
				add(WARN, "prompt", _prompt.replace("\n", " / "))
		if hud.haf_msg != _haf_msg:
			_haf_msg = hud.haf_msg
			if _haf_msg != "":
				add(WARN, "HAF", MyMusic.scrub(_haf_msg))  # (never the name of a song of the player's)
	if vb != _view:
		add(VIEW, view_name(vb))
		_view = vb
	var k := int(m.get("kills")) if m.get("kills") != null else 0
	if k != _kills:
		if k > _kills:
			add(KILL, "BETA killed (all pilots)", "", "", float(k - _kills), float(k), 3000)
		_kills = k
	var st = m.get("story")
	if st != null and is_instance_valid(st) and st.beat is Dictionary:
		var bid := String(st.beat.get("id", ""))
		if bid != _beat:
			_beat = bid
			add(OBJECTIVE, "story beat " + bid)
	_poll_wing()


static func view_name(vb: int) -> String:
	var v := "outside (pod / on foot)" if vb & 4 else ("front chase" if vb & 2 else ("rear chase" if vb & 1 else "cockpit"))
	return v + (" + TACTICAL MAP" if vb & 8 else "")


func _poll_wing() -> void:
	var wing: Array = Game.wing
	if _wing.size() != wing.size():
		_wing.resize(wing.size())
		_wing.fill(-1)
	for i in wing.size():
		var w = wing[i]
		if w == null or not is_instance_valid(w):
			continue
		var s := 0
		if w.get("alive"):
			s |= 1
		var ph = w.get("phase")
		if ph == "pod":
			s |= 2
		elif ph == "foot":
			s |= 4
		if w.get("downed"):
			s |= 8
		if w.get("pinned"):
			s |= 16
		var pn = w.get("panic")
		if pn is String and pn != "":
			s |= 32
		if s != _wing[i]:
			if _wing[i] != -1:
				var cs := String(w.get("callsign")) if w.get("callsign") != null else str(i)
				var why = w.get("cause")
				add(DEATH if not (s & 1) else WARN, "wing " + cs, wing_state(s, pn if pn is String else ""), why if why is String else "")
			_wing[i] = s


static func wing_state(s: int, panic := "") -> String:
	if not (s & 1):
		return "KIA"
	var bits: Array = []
	bits.append("EJECTED (pod)" if s & 2 else ("ON FOOT" if s & 4 else "in the machine"))
	if s & 8:
		bits.append("DOWN")
	if s & 16:
		bits.append("PINNED")
	if s & 32:
		bits.append("panic: " + panic)
	return ", ".join(bits)


func _input(e: InputEvent) -> void:
	if e is InputEventAction and e.pressed and String(e.action) in KEY_ACTIONS:  # (the controller's: PadInput.act)
		add(KEY, "PAD", String(e.action), "", 0.0, 0.0, 600)
		return
	if not (e is InputEventKey) or not e.pressed or e.echo:
		return
	var f := get_viewport().gui_get_focus_owner()
	if f is LineEdit or f is TextEdit:
		return
	for a in KEY_ACTIONS:
		if InputMap.has_action(a) and e.is_action_pressed(a):
			add(KEY, OS.get_keycode_string((e as InputEventKey).get_physical_keycode_with_modifiers()), a, "", 0.0, 0.0, 600)
			return
	var kc: int = (e as InputEventKey).physical_keycode
	if kc == KEY_ESCAPE or kc == KEY_DELETE or (kc >= KEY_F1 and kc <= KEY_F12):
		add(KEY, OS.get_keycode_string(kc), "", "", 0.0, 0.0, 600)
