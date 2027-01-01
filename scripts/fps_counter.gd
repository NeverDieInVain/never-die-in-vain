extends CanvasLayer
## SETTINGS > GRAPHICS > FPS COUNTER (Game.gfx("fps")): a small readout along the
## top, just right of the HUD's wing roster (in the base: bottom right, and the COUNTERS key, F11, turns it on / off), on a dark backing so it reads over anything, over every
## scene (it lives under the Game autoload). ON: frames a second, the mean frame time and the worst
## frame of the last half second. DETAILED adds the CPU's process and physics time, the GPU time of
## the window (and of the mission's world view), draw calls and objects, and the mission's own
## profiler breakdown (main.gd's _prof sections, the costliest first: Game.prof_detail). Refreshed
## twice a second. Both modes show measured FG and original FPS together when requested.
## DETAILED also shows the actual world upscaler, Reflex and presentation data.

var _label: Label
var _box: PanelContainer
var _mode := 0
var _frames := 0
var _sum_us := 0
var _worst_us := 0
var _last_us := 0
## The window's GPU time, read on the render thread and shown on the next refresh: with a separate render thread
## (scripts/render_thread.gd) a RenderingServer read from here waits for it, 8-16 ms twice a second (docs/perf_audit.md 2026-12-11).
static var _gpu_ms := 0.0


func _ready() -> void:
	layer = 120
	process_mode = Node.PROCESS_MODE_ALWAYS
	_box = PanelContainer.new()
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.0, 0.0, 0.0, 0.6)
	sb.set_content_margin_all(3)
	sb.content_margin_left = 6
	sb.content_margin_right = 6
	_box.add_theme_stylebox_override("panel", sb)
	add_child(_box)
	_label = Label.new()
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.add_theme_font_override("font", Game.font)
	_label.add_theme_font_size_override("font_size", 12)
	_label.add_theme_color_override("font_color", Color(0.75, 1.0, 0.7))
	_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	_label.add_theme_constant_override("shadow_offset_x", 1)
	_label.add_theme_constant_override("shadow_offset_y", 1)
	_box.add_child(_label)
	_label.text = "-- FPS"
	_box.position = Vector2(240.0, 4.0)
	set_mode(_mode)


func set_mode(m: int) -> void:
	_mode = m
	visible = m > 0
	set_process(m > 0)
	if m == 0:
		_last_us = 0  # (the time it was off isn't a frame)
	if m >= 2 and is_inside_tree():
		RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)


## Out of the way of the F1 card (scripts/controls_card.gd) while it's up; still counting.
func set_aside(on: bool) -> void:
	_box.visible = not on


## (on the render thread)
static func _read_gpu(vp: RID) -> void:
	_gpu_ms = RenderingServer.viewport_get_measured_render_time_gpu(vp)


## Timed by the wall clock alone: Godot holds _process's delta to the physics ticks it may run in one frame
## (scripts/frame_guard.gd: 2 or 3), so frames over 33 or 50 ms would read as 30 or 20 FPS.
func _process(_dt: float) -> void:
	var now := Time.get_ticks_usec()
	if _last_us > 0:
		var f := now - _last_us
		_sum_us += f
		_worst_us = maxi(_worst_us, f)
		_frames += 1
	_last_us = now
	if _sum_us < 500000:
		return
	var mean := _sum_us / 1000.0 / _frames
	var requested := bool(Game.gfx("dlssg")) and Game.sr_detail.is_valid()
	var graphics := {}
	if Game.sr_detail.is_valid() and (_mode >= 2 or requested):
		graphics = Game.sr_detail.call(_mode >= 2)
	var fps := Game.Upscale.fps_line(roundi(1000.0 / mean), requested, graphics.get("rates", {}))
	var txt := "%s  %.1f ms  (worst %.1f)" % [fps, mean, _worst_us / 1000.0]
	if _mode >= 2:
		txt += "\nCPU process %.1f  physics %.1f ms   GPU %.1f ms   draws %d  objects %d" % [
			Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
			_gpu_ms,
			Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)]
		RenderingServer.call_on_render_thread(_read_gpu.bind(get_viewport().get_viewport_rid()))
		if Game.prof_detail.is_valid():
			var extra := String(Game.prof_detail.call())
			if extra != "":
				txt += "\n" + extra
		txt += "\nGRAPHICS %s  /  %s" % [Game.quality_label(), RenderingServer.get_current_rendering_driver_name().to_upper()]
		if not graphics.is_empty():
			txt += "\n" + str(graphics.text)
		else:
			var id := Game.gfx_pick("res")
			var alg := Game.Upscale.family(id)
			var sr := "OFF" if alg == "" else Game.gfx_name("res")
			if alg in ["dlss", "fsr31"]:
				sr += " (waiting for world)"
			txt += "\nSR  %s    FG  OFF" % sr
	_label.text = txt
	var vs := get_viewport().get_visible_rect().size
	_box.reset_size()
	var cs := get_tree().current_scene
	if cs != null and cs.scene_file_path == LobbyLayout.ISO_SCENE:
		_box.position = vs - _box.size - Vector2(4.0, 4.0)  # (the base: bottom right, its keys are along the top; a player's report on 0.7.11)
	else:
		_box.position = Vector2(clampf(roundf(240.0 * vs.y / 720.0), 4.0, maxf(4.0, vs.x - _box.size.x - 4.0)), 4.0)  # (clear of the HUD's roster, top left)
	_frames = 0
	_sum_us = 0
	_worst_us = 0
