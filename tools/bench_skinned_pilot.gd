extends SceneTree
## Bench: N PilotFigures in the default outfit ("meshy_gel_full"), skinned (Meshy's skeleton and
## clips, docs/pilot_skinned.md) vs rigid (the pieces on pivots it replaced: PilotFigure.force_rigid,
## --pilot-rigid), in the same view, all walking; "uni" all one look, "mix" mixed looks (both sexes,
## the Meshy heads, our head, meme heads, different busts). docs/pilot_skinned.md has the numbers.
##
## Two CPU numbers per case:
##  - anim_us: the figures' own step (PilotFigure._process, timed here: the engine's ticking of them
##    is off), skinned = the clip stepped + the bone update, rigid = the GDScript pose on 11 pivots;
##  - frame_ms: the whole frame's wall time, uncapped (vsync off, max_fps 0), minus the empty scene's
##    (frame_us_per_fig). Only meaningful windowed: headless, Godot sleeps to a fixed frame time.
## Draw calls / primitives from the renderer (windowed only; 0 headless).
## Usage: godot [--headless] --path . -s tools/bench_skinned_pilot.gd --audio-driver Dummy -- [1,32,64] [frames] [kinds]
##   kinds: comma list of skinned_uni, skinfull_uni (skinned, every clip stepped every frame: no distance
##   tiers), rigid_uni, skinned_mix, rigid_mix (default all)
## Prints "BENCH <kind> n=<N> anim_ms=.. anim_us_per_fig=.. frame_ms=.. frame_us_per_fig=.. draws=.. prims=..".

var ns: Array = [1, 32, 64]
var measure := 300
var warm := 60
var kinds: Array = ["skinned_uni", "skinfull_uni", "rigid_uni", "skinned_mix", "rigid_mix"]
var PF
var cases: Array = []
var ci := -1
var holder: Node3D
var figs: Array = []
var f := 0
var acc := {}
var last_us := 0
var base_frame := 0.0


func _init() -> void:
	var a := OS.get_cmdline_user_args()
	if a.size() > 0 and a[0] != "" and a[0] != "-":
		ns = Array(a[0].split(",")).map(func(s): return int(s))
	if a.size() > 1 and a[1] != "-":
		measure = int(a[1])
	if a.size() > 2:
		kinds = Array(a[2].split(","))
	cases.append(["empty", 0])
	for n in ns:
		for k in kinds:
			cases.append([k, n])


func _setup_view() -> void:
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.look_at_from_position(Vector3(0, 5, 10), Vector3(0, 0.8, -3))
	cam.current = true
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-45, -30, 0)
	root.add_child(sun)


func _look(i: int, mix: bool) -> Dictionary:
	var lk: Dictionary = PF.look_for("01").duplicate()
	lk["body"] = "female"
	lk["outfit"] = "meshy_gel_full"
	if mix:
		lk["body"] = "male" if i % 2 == 1 else "female"
		lk["bust"] = 0.3 + 0.1 * (i % 5)
		match i % 6:
			2:
				lk["outfit"] = "meshy_gel"  # (our head and hair)
				lk["hair"] = ["#3b2a22", "#d0b070", "#202020"][i % 3]
			4:
				lk["head"] = ["frog", "doge", "chad"][i % 3]
	return lk


func _build(kind: String, n: int) -> void:
	holder = Node3D.new()
	root.add_child(holder)
	figs.clear()
	PF.force_rigid = kind.begins_with("rigid")
	PF.skin_lod = not kind.begins_with("skinfull")
	var cols := int(ceil(sqrt(float(maxi(n, 1)))))
	for i in n:
		var fig = PF.make(_look(i, kind.ends_with("mix")))
		fig.anim = "walk"
		fig.set("_ph", 0.4 * i)
		fig.set_process(false)
		figs.append(fig)
		fig.position = Vector3((i % cols - cols * 0.5) * 1.1, 0, -(i / cols) * 1.1)
		holder.add_child(fig)
	PF.force_rigid = false


func _process(dt: float) -> bool:
	if ci == -1:
		Engine.max_fps = 0
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		PF = load("res://scripts/pilot_figure.gd")
		_setup_view()
		ci = 0
		_build(cases[0][0], cases[0][1])
		f = 0
		last_us = Time.get_ticks_usec()
		return false
	var t0 := Time.get_ticks_usec()
	for fg in figs:
		fg._process(dt)
	var t1 := Time.get_ticks_usec()
	f += 1
	if f > warm:
		acc["anim"] = acc.get("anim", 0.0) + (t1 - t0) / 1000.0
		acc["frame"] = acc.get("frame", 0.0) + (t0 - last_us) / 1000.0
		acc["draws"] = acc.get("draws", 0.0) + Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		acc["prims"] = acc.get("prims", 0.0) + Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
	last_us = t0
	if f >= warm + measure:
		var kind: String = cases[ci][0]
		var n: int = cases[ci][1]
		var m := float(measure)
		var an: float = acc["anim"] / m
		var fr: float = acc["frame"] / m
		if kind == "empty":
			base_frame = fr
		var nn := float(maxi(n, 1))
		print("BENCH %-12s n=%-3d anim_ms=%.3f anim_us_per_fig=%.1f frame_ms=%.3f frame_us_per_fig=%.1f draws=%d prims=%d" % [
			kind, n, an, an * 1000.0 / nn, fr, (fr - base_frame) * 1000.0 / nn, int(acc["draws"] / m), int(acc["prims"] / m)])
		holder.queue_free()
		acc = {}
		ci += 1
		if ci >= cases.size():
			return true
		_build(cases[ci][0], cases[ci][1])
		f = 0
	return false
