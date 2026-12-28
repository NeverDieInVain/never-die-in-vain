class_name FrameLog
extends Node
## Frame pacing anywhere (a test flag): --framelog[=<label>] records every frame's time from the
## start of the run (menu, lounge, briefing, mission, debrief alike) and, at exit (no print
## mid-run: that is a hitch of its own), prints
##   FRAMELOG <label> <scene> frames N  fps mean  1% low  min  frames over 17.5 / 25 ms
## per scene (the current scene's root name: a menu -> lounge -> mission run gets a line each),
## and the ten worst frames with the time they came at (FRAMELOG worst ...), so a hitch can be
## matched to what happened then (--hitchlog names the section). The first SKIP_S s of each
## scene are left out of the stats (its load) but still listed as worst frames, marked "load".
## Started by Game (scripts/game.gd) only with the flag.

const SKIP_S := 1.5

var label := ""
var _scene := ""
var _scene_t0 := 0
var _dts := {}  # scene -> Array of frame times (usec) (an Array: appended in place)
var _worst: Array = []  # [usec, scene, t since scene start, load?]
var _last := 0
var _done := false


static func start(parent: Node) -> void:
	for a in OS.get_cmdline_user_args():
		if a == "--framelog" or a.begins_with("--framelog="):
			var f := FrameLog.new()
			f.name = "FrameLog"
			f.label = a.substr(11) if a.length() > 11 else "run"
			f.process_mode = Node.PROCESS_MODE_ALWAYS
			f.process_priority = -1000
			parent.add_child(f)
			parent.get_tree().node_added.connect(f._on_added)
			return


func _process(_dt: float) -> void:
	var now := Time.get_ticks_usec()
	var cs := get_tree().current_scene
	var sn := String(cs.name) if cs else "-"
	if sn != _scene:
		_scene = sn
		_scene_t0 = now
		_last = now
		return
	var us := now - _last
	_last = now
	var added := _added_str()
	_added.clear()
	var pc := _pipes()
	var dp := pc - _pc if _pc >= 0 else 0
	_pc = pc
	_pipes_scene[sn] = int(_pipes_scene.get(sn, 0)) + dp
	var t := (now - _scene_t0) / 1e6
	var loading := t < SKIP_S
	if not loading:
		if not _dts.has(sn):
			_dts[sn] = []
		(_dts[sn] as Array).append(us)
	if _worst.size() < 10 or us > int(_worst[_worst.size() - 1][0]):
		_worst.append([us, sn, t, loading, dp, added])
		_worst.sort_custom(func(a, b): return a[0] > b[0])
		if _worst.size() > 10:
			_worst.pop_back()


var _pc := -1
var _added := {}  # class -> nodes added to the tree this frame (a worst frame's "new: ...")


func _on_added(n: Node) -> void:
	var c := n.get_class()
	if n is SubViewport or n is GeometryInstance3D or n is CanvasItem or n is AudioStreamPlayer:
		_added[c] = int(_added.get(c, 0)) + 1


func _added_str() -> String:
	if _added.is_empty():
		return ""
	var ks := _added.keys()
	ks.sort_custom(func(a, b): return _added[a] > _added[b])
	var out := PackedStringArray()
	for k in ks.slice(0, 4):
		out.append("%s x%d" % [k, _added[k]])
	return " new: " + ", ".join(out)
var _pipes_scene := {}  # scene -> pipelines compiled while it was up (after its first SKIP_S s too)


## The renderer's pipeline compilations so far, all kinds (a worst frame's "+n pipes": what it compiled).
static func _pipes() -> int:
	return int(Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_CANVAS) + Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_MESH)
		+ Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SURFACE) + Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_DRAW)
		+ Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SPECIALIZATION))


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE or what == NOTIFICATION_WM_CLOSE_REQUEST:
		report()


func _exit_tree() -> void:
	report()


func report() -> void:
	if _done:
		return
	_done = true
	for sn in _dts:
		var s := PackedInt32Array(_dts[sn])
		var n := s.size()
		if n < 10:
			continue
		s.sort()
		var total := 0
		for v in s:
			total += v
		var k1 := maxi(n / 100, 1)
		var low1 := 0
		for i in k1:
			low1 += s[n - 1 - i]
		var o17 := 0
		var o25 := 0
		for v in s:
			o17 += int(v > 17500)
			o25 += int(v > 25000)
		LogBatch.out("FRAMELOG %s %s frames %d  fps mean %.1f  1%% low %.1f  min %.1f  over 17.5ms %d (%.1f%%)  over 25ms %d  pipelines compiled %d" % [label, sn, n,
			1e6 * n / total, 1e6 * k1 / low1, 1e6 / s[n - 1], o17, 100.0 * o17 / n, o25, int(_pipes_scene.get(sn, 0))])
	var w := PackedStringArray()
	for e in _worst:
		w.append("%.1fms@%s+%.1fs%s%s%s" % [e[0] / 1000.0, e[1], e[2], " load" if e[3] else "", (" +%d pipes" % e[4]) if int(e[4]) > 0 else "", String(e[5]).replace(" ", "_")])
	LogBatch.out("FRAMELOG worst %s: %s" % [label, "  ".join(w)])
