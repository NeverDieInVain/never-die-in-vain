extends Node
## What THE REAVER costs (scripts/reaver.gd, --reaverprof): its script's parts in us a frame, and, windowed, its drawing: each
## of MODES in turn for SPAN s, round and round, so drift hits all alike. Its jets are held lit. Run with a "show" scene and
## a fixed camera, vsync off (--disable-vsync), twice: the medians are what to compare.
const MODES := ["all", "nojets", "nobody", "nolights", "hidden"]
const SPAN := 0.7
var r: Reaver
var vp: Viewport
var t := 0.0
var got := {}


func _ready() -> void:
	process_priority = 1000
	r = get_parent()
	vp = r.get_viewport()
	RenderingServer.viewport_set_measure_render_time(vp.get_viewport_rid(), true)


func _process(dt: float) -> void:
	t += dt
	if t > 3.0 + SPAN * MODES.size() * 4.0:
		_report()
		set_process(false)
		return
	if t < 3.0:
		return
	var k := int((t - 3.0) / SPAN)
	var into := fmod(t - 3.0, SPAN)
	var mode: String = MODES[k % MODES.size()]
	var jets: Array = r._units.main + r._units.reverse
	r._model.visible = mode != "hidden"
	(r._sk.get_node("Body") as Node3D).visible = mode != "nobody"
	for j in jets:
		if mode != "nojets":
			j.drive(dt, 0.8)
		j.visible = mode != "nojets"
		if j.light != null:
			j.light.visible = mode != "nolights" and mode != "nojets"
	if into < 0.15:
		return  # (settle: the GPU's figures come some frames late)
	if not got.has(mode):
		got[mode] = [[], [], [], []]
	got[mode][0].append(RenderingServer.viewport_get_measured_render_time_gpu(vp.get_viewport_rid()))
	got[mode][1].append(RenderingServer.viewport_get_measured_render_time_cpu(vp.get_viewport_rid()))
	got[mode][2].append(float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)))
	got[mode][3].append(dt * 1000.0)


func _report() -> void:
	for mode in got:
		var s := "REAVERPROF %-9s" % mode
		for i in 4:
			var a: Array = got[mode][i]
			a.sort()
			s += "  %s %.3f" % [["gpu", "rcpu", "draws", "frame"][i], a[a.size() / 2]]
		print(s, "  n ", got[mode][0].size())
	if r.prof_n > 0:
		var s := "REAVERPROF us a frame:"
		for k in r.prof:
			s += "  %s %.1f" % [k, float(r.prof[k]) / r.prof_n]
		print(s, "  n ", r.prof_n)
	print("REAVERPROF END")
