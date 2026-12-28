extends Node
## A frame-time / draw-call window for A/B benches (tests): --perf-window=<from s>:<for s> (wall-clock seconds
## after the node starts). Over the window: every frame's time, the draw calls, primitives and objects drawn; at the
## end one line:
##   PERFWIN frames N  mean X ms (Y fps)  p95 P ms  p99 Q ms  draws D  prims M  objects O
## (scripts/base_kit.gd adds it when the argument is there; no cost otherwise.)

var from := 8.0
var span := 20.0
var _t0 := 0
var _last := 0
var _dts: Array = []
var _draws := 0.0
var _prims := 0.0
var _objs := 0.0
var _done := false


static func arg() -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--perf-window="):
			return a.substr(14)
	return ""


func _ready() -> void:
	var v := arg().split(":")
	if v.size() >= 2:
		from = float(v[0])
		span = float(v[1])
	_t0 = Time.get_ticks_usec()
	_last = _t0
	process_mode = Node.PROCESS_MODE_ALWAYS


func _process(_dt: float) -> void:
	if _done:
		return
	var now := Time.get_ticks_usec()
	var dt := now - _last
	_last = now
	var t := (now - _t0) / 1e6
	if t < from:
		return
	if t > from + span:
		_report()
		return
	_dts.append(dt)
	_draws += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
	_prims += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
	_objs += Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)


func _report() -> void:
	_done = true
	var n := _dts.size()
	if n < 10:
		LogBatch.out("PERFWIN too few frames (%d)" % n)
		return
	var s := _dts.duplicate()
	s.sort()
	var sum := 0
	for x in s:
		sum += x
	var mean := sum / 1000.0 / n
	LogBatch.out("PERFWIN frames %d  mean %.3f ms (%.1f fps)  p95 %.3f ms  p99 %.3f ms  draws %.0f  prims %.0f  objects %.0f" % [n, mean, 1000.0 / mean,
		s[int(n * 0.95)] / 1000.0, s[int(n * 0.99)] / 1000.0, _draws / n, _prims / n, _objs / n])
