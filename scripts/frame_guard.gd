class_name FrameGuard
extends Node
## The catch-up guard (2026-10-21, the Developer's laptop benchmark: an i7-7700HQ spent 13-16 ms on one
## 60 Hz physics tick in the full battle, so a long frame made Godot run 2-3 ticks in the next one, which
## made that frame longer still: 72-84 ms frames, "swarm 30 ms" being three ticks summed).
##
## Engine.max_physics_steps_per_frame is how many ticks one frame may run to catch up with the wall
## clock; the rest of the debt is dropped (game time slows for that moment instead of a slideshow).
## Catching up only helps when the ticks are cheap (a frame slow for the GPU's sake: the ticks cost
## little, run them and keep game time true). When the ticks themselves are what's slow, every tick
## run to catch up makes the next frame later still: a spiral. So the cap adapts:
##   the mean physics tick (an average over ~0.5 s) at or under SPIRAL_TICK_MS: CAP_CHEAP (3, as before);
##   over it: CAP_HEAVY (2).
## --max-steps=N pins the cap (tests, A/B).
##
## Test flags (with any mission or debug scene):
##   --cpu-scale=K   a slower CPU, roughly: every physics tick and every process pass is stretched to K
##                   times its own cost by spinning at its end (K 2.0-2.3 ~ the laptop against the
##                   i5-12400 here: its benchmark files against this PC's). Only for measuring.
##   --spiral-test[=S]  at S s of mission time (default 12) one frame is stalled STALL_MS; the frames
##                   before and after are counted (physics ticks each) and judged: SPIRAL TEST PASS / FAIL.
##                   Must run in real time (not --fixed-fps: that is one tick a frame by definition).

## THE JITTER FIX (perf 2026-11-28, THE SEAWALL at the Developer's settings, "fps still dips sometimes"): with physics
## interpolation on, Godot runs the jitter fix at 0, so at ~60 fps the ticks drift against the frames and a frame now and then
## runs two (~16 ms of game work there: it misses the refresh, a visible hitch) and the next none. A jitter fix snaps them back
## to one a frame: 0.5 (Godot's own default without interpolation) took the bench's frames over 25 ms from 63-146 to 13-87 (5
## runs, mean 46); 1.5 to 19-38 (3 runs, mean 25), 1% low 37-39 fps (2026-11-29). Game time still keeps to the clock over a
## second; interpolation still smooths what's drawn. --jitter-fix=0: as before.
const JITTER_FIX := 1.5
const SPIRAL_TICK_MS := 7.0  # a tick over ~40% of its 16.7 ms period: catching up costs more than it repays
const CAP_CHEAP := 3
const CAP_HEAVY := 2
static var cap_k := 1  # (a test run at x2 / x4 needs that many more ticks a frame: scripts/custom_missions/test_run.gd)
const AVG_K := 0.03  # per tick (~0.5 s at 60 Hz)
const STALL_MS := 200
const WATCH_FRAMES := 90
const TAIL_MAX := 2.0

## HALF-RATE AI BY ITSELF (perf 2026-12-27: 0.7.12's THE SEAWALL sends ~50% more waves than 0.7.11's did, 21.5 -> 27.4 ms a frame
## late on with two CPU threads; "its pretty dramatic for lower end players"): a PC that has fallen behind (frames over HALF_FRAME_MS
## and heavy ticks, HALF_AFTER_S running) gets the BETA, the army and the line's guns on one tick and the AI wing and the mission on
## the next (Swarm.half_ai's, main.gd), each with both ticks' time: the same BETA and waves, ~1.5 ms less a tick. A tick saved counts
## about double there. It stays on for the rest of the mission (never back and forth). A PC that keeps up never sees it. Not where
## it hasn't been tried: co-op, VR, the Hive's tunnels (half_ok), a benchmark's or AUTO-CONFIGURE's measuring, headless runs.
## --half-auto-off: never; --half-ai: from the start, as before.
const HALF_FRAME_MS := 20.0
const HALF_AFTER_S := 12.0  # (at 5 a moment's load from another program on a fast PC turned it on for the whole mission)
const HALF_FROM_S := 10.0  # s into the mission: the load's own slow frames don't count
static var half_auto := false
static var half_hold := false  # (a benchmark's running: FpsBench)
var _half_may := true
var _half_t := 0.0
var _half_ms := 0.0  # the mean frame lately (ms)
var _half_us := 0

static var tick_ms_avg := 0.0  # the mean physics tick lately (ms): main's _physics_process and every other node's
static var cap := CAP_CHEAP

var _pin := 0
var _scale := 1.0
var _spiral_at := -1.0
var _first: _Mark
var _last: _Mark
var _pfirst: _Mark
var _plast: _Mark
var _main: Node
var _end_us := 0  # the last tick's end
var _end_frame := -1
var gap_us := 0  # (diagnostic) summed time between two ticks of one frame: the engine's own per-tick work
var gap_n := 0
var tick_us := 0
var tick_n := 0

# --spiral-test state
var _st_phase := 0  # 0 waiting, 1 counting before, 2 stalled, 3 counting after, 4 done
var _st_before := PackedInt32Array()
var _st_after := PackedInt32Array()
var _st_after_ms := PackedFloat32Array()
var _st_phys := 0
var _st_t0 := 0
var _st_tick0 := 0
var _st_heavy := 0.0
var _st_cap := 0


func _init(main: Node) -> void:
	_main = main
	name = "FrameGuard"
	Engine.physics_jitter_fix = JITTER_FIX
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--max-steps="):
			_pin = clampi(int(a.substr(12)), 1, 8)
		elif a.begins_with("--cpu-scale="):
			_scale = clampf(float(a.substr(12)), 1.0, 8.0)
		elif a == "--spiral-test":
			_spiral_at = 12.0
		elif a.begins_with("--spiral-test="):
			_spiral_at = float(a.substr(14))
		elif a.begins_with("--jitter-fix="):
			Engine.physics_jitter_fix = float(a.substr(13))
	if _spiral_at >= 0.0 and Engine.max_fps == 0:
		Engine.max_fps = 60  # (the test paces frames as a 60 Hz display would: one tick a frame when all is well; headless runs uncapped otherwise)
	cap = _pin if _pin > 0 else CAP_CHEAP
	tick_ms_avg = 0.0
	half_auto = false
	half_hold = false
	_half_may = DisplayServer.get_name() != "headless" and not "--half-auto-off" in OS.get_cmdline_user_args()
	Engine.max_physics_steps_per_frame = cap
	# first and last in the physics pass and in the process pass
	_first = _Mark.new(self, true, true)
	_last = _Mark.new(self, true, false)
	_pfirst = _Mark.new(self, false, true)
	_plast = _Mark.new(self, false, false)
	for m in [_first, _last, _pfirst, _plast]:
		add_child(m)


func _tick_done(us: int) -> void:
	if _scale > 1.0:
		_spin(us)
		us = int(us * _scale)
	tick_ms_avg += (us / 1000.0 - tick_ms_avg) * AVG_K
	tick_us += us
	tick_n += 1
	if _pin == 0:
		# (VR's ticks follow the headset, scripts/vr_pace.gd: the same share of a shorter period, 4.7 ms at 90)
		var spiral := SPIRAL_TICK_MS * 60.0 / Engine.physics_ticks_per_second if VrPace.on else SPIRAL_TICK_MS
		var want := (CAP_HEAVY if tick_ms_avg > spiral else CAP_CHEAP) * cap_k
		if want != cap:
			cap = want
			Engine.max_physics_steps_per_frame = cap


func _process_done(us: int) -> void:
	if _scale > 1.0:
		_spin(us)
	if _spiral_at >= 0.0:
		_spiral_step()
	elif _half_may and not half_auto:
		_half_watch()


func _half_watch() -> void:
	var now := Time.get_ticks_usec()
	var ms := (now - _half_us) / 1000.0
	_half_us = now
	if ms > 250.0 or _main == null or float(_main.get("mission_t")) < HALF_FROM_S:
		return  # (a pause, a load, the window dragged)
	_half_ms = lerpf(_half_ms, ms, 0.05)
	# (slower than the player's own FPS CAP or screen allows, too: a frame held to 30 fps on purpose isn't one that fell behind)
	var want := HALF_FRAME_MS
	if Engine.max_fps > 0:
		want = maxf(want, 1150.0 / Engine.max_fps)
	var hz := DisplayServer.screen_get_refresh_rate() if DisplayServer.window_get_vsync_mode() != DisplayServer.VSYNC_DISABLED else -1.0
	if hz > 0.0:
		want = maxf(want, 1150.0 / hz)
	_half_t = _half_t + ms / 1000.0 if _half_ms > want and tick_ms_avg > SPIRAL_TICK_MS and half_ok(_main) else 0.0
	if _half_t >= HALF_AFTER_S:
		half_auto = true
		LogBatch.out("FRAMEGUARD %.1f half-rate AI on: frames %.1f ms, a tick %.1f ms" % [float(_main.get("mission_t")), _half_ms, tick_ms_avg])


## Where half-rate AI may come on by itself (asked every tick by main.gd too: down in the tunnels, or with a guest in, it's off again).
static func half_ok(main: Node) -> bool:
	return not half_hold and not Net.online() and not VrPace.on and Terrain.interior == null and AutoConfig.state == AutoConfig.IDLE \
			and Game.swarm != null and Game.swarm.native_on and (main.get("remotes") as Dictionary).is_empty()


func _spin(us: int) -> void:
	var until := Time.get_ticks_usec() + int(us * (_scale - 1.0))
	while Time.get_ticks_usec() < until:
		pass


func _spiral_step() -> void:
	var mt: float = _main.get("mission_t") if _main != null else 0.0
	var phys := Engine.get_physics_frames()
	var ticks := phys - _st_phys
	_st_phys = phys
	match _st_phase:
		0:
			if mt >= _spiral_at - 2.0:
				_st_phase = 1
		1:
			_st_before.append(ticks)
			if mt >= _spiral_at:
				_st_phase = 2
				LogBatch.out("SPIRAL TEST stalling one frame %d ms at %.1f s (cap %d, tick %.2f ms avg, cpu-scale %.2f)" % [STALL_MS, mt, cap, tick_ms_avg, _scale])
				_st_t0 = Time.get_ticks_usec()
				_st_tick0 = phys
				_st_heavy = tick_ms_avg
				_st_cap = Engine.max_physics_steps_per_frame
				OS.delay_msec(STALL_MS)
		2, 3:
			_st_phase = 3
			_st_after.append(ticks)
			_st_after_ms.append(tick_ms_avg)
			if _st_after.size() >= WATCH_FRAMES:
				_st_phase = 4
				_spiral_verdict()


func _spiral_verdict() -> void:
	var real_s := (Time.get_ticks_usec() - _st_t0) / 1e6
	var game_s := (Engine.get_physics_frames() - _st_tick0) / float(Engine.physics_ticks_per_second)
	var mean_before := 0.0
	for t in _st_before:
		mean_before += t
	mean_before /= maxf(_st_before.size(), 1)
	var max_t := 0
	for t in _st_after:
		max_t = maxi(max_t, t)
	# The stall owed ~STALL_MS / 16.7 ticks: the first frame after it runs up to the cap and the rest is dropped (game
	# time slows a moment). The spiral is what follows: that catch-up frame, long with heavy ticks, owes more ticks to
	# the next, and so on. The tail: the ticks frames 2-6 ran over their usual share (TAIL_MAX at most).
	var extra := 0.0
	for i in range(1, mini(6, _st_after.size())):
		extra += _st_after[i] - mean_before
	var tail := 0.0  # frames 15.. after: back to normal?
	var tn := 0
	for i in range(15, _st_after.size()):
		tail += _st_after[i]
		tn += 1
	tail /= maxf(tn, 1)
	var first := PackedStringArray()
	for i in mini(12, _st_after.size()):
		first.append(str(_st_after[i]))
	var bef := PackedStringArray()
	for i in range(maxi(_st_before.size() - 12, 0), _st_before.size()):
		bef.append(str(_st_before[i]))
	var heavy := _st_heavy > SPIRAL_TICK_MS
	LogBatch.out("SPIRAL TEST ticks a frame: before %.2f mean (... %s) | after the stall: %s ... | catch-up tail (frames 2-6) %.1f ticks over the usual | frames 15+ %.2f mean | max %d | game time %.2f s over %.2f s real (%.0f ms dropped)" % [
		mean_before, " ".join(bef), " ".join(first), extra, tail, max_t, game_s, real_s, maxf(real_s - game_s, 0.0) * 1000.0])
	LogBatch.out("SPIRAL TEST ticks %.2f ms mean (%d), the engine between two ticks of a frame %.2f ms mean (%d); at the stall %.2f ms a tick (%s), cap %d" % [
		tick_us / 1000.0 / maxf(tick_n, 1), tick_n, gap_us / 1000.0 / maxf(gap_n, 1), gap_n, _st_heavy, "heavy" if heavy else "cheap", _st_cap])
	var why := PackedStringArray()
	if max_t > _st_cap:
		why.append("a frame ran %d ticks, over the cap %d" % [max_t, _st_cap])
	if extra > TAIL_MAX:
		why.append("a catch-up tail of %.1f extra ticks over frames 2-6" % extra)
	if tail > mean_before + 0.35:
		why.append("not back to normal (%.2f ticks a frame against %.2f)" % [tail, mean_before])
	if _st_cap > CAP_HEAVY and mean_before >= _st_cap - 0.1:
		why.append("every frame already ran the cap (%d) before the stall: the spiral, game time slowing" % _st_cap)
	if heavy and _pin == 0 and _st_cap != CAP_HEAVY:
		why.append("heavy ticks but the cap was %d" % _st_cap)
	LogBatch.out("SPIRAL TEST %s" % ("PASS" if why.is_empty() else "FAIL: " + "; ".join(why)))


class _Mark extends Node:
	var g: FrameGuard
	var phys: bool
	var first: bool
	var t := 0

	func _init(p_g: FrameGuard, p_phys: bool, p_first: bool) -> void:
		g = p_g
		phys = p_phys
		first = p_first
		var pr := -1000000 if first else 1000000
		if phys:
			process_physics_priority = pr
		else:
			process_priority = pr

	func _ready() -> void:
		# (a script with both callbacks gets both turned on at ready: each mark keeps only its own pass)
		set_process(not phys)
		set_physics_process(phys)

	func _physics_process(_d: float) -> void:
		if first:
			t = Time.get_ticks_usec()
			if g._end_frame == Engine.get_process_frames():
				g.gap_us += t - g._end_us
				g.gap_n += 1
		elif g._first.t > 0:
			g._tick_done(Time.get_ticks_usec() - g._first.t)
			g._end_us = Time.get_ticks_usec()
			g._end_frame = Engine.get_process_frames()

	func _process(_d: float) -> void:
		if first:
			t = Time.get_ticks_usec()
		elif g._pfirst.t > 0:
			g._process_done(Time.get_ticks_usec() - g._pfirst.t)
