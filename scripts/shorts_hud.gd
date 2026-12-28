extends CanvasLayer
## A debug scene's "shorts_hud": true (the Developer 2026-11-15, horde_1500_dustbowl_a10: "add a kill count ... visible
## for youtube shorts, and turn on the in game FPS counter and make it also visible for YT shorts, big enough"): a
## big BETA KILLED count, the living BETA on the field (the Developer 2026-11-15: "a live beta counter") and the frame rate, top centre, inside the middle 9:16 column (a vertical Short's crop of
## a 16:9 recording), on a dark backing so they read over the dust. Counts every Swarm kill from the scene's start
## (the F9 restart makes a new one). The frame rate as the FPS counter measures it (scripts/fps_counter.gd), twice
## a second. Under main.gd: gone with the mission.

var kills := 0
var _kill_lbl: Label
var _fps_lbl: Label
var _alive_lbl: Label
var _swarm
var _box: VBoxContainer
var _t := 0.0
var _frames := 0
var _last_us := 0


func setup(swarm, start := 0) -> void:
	# start: the mission's kills so far (F11 pressed mid-mission counts the whole mission, not from the press: the
	# Developer 2026-11-18 "I dont think it logs my kills until ive actually turned it on"); the bombs' vaporised too.
	_swarm = swarm
	kills = start
	_kill_lbl.text = "BETA KILLED  %d" % kills
	swarm.killed.connect(func(_k, _pos): kills += 1; _kill_lbl.text = "BETA KILLED  %d" % kills)
	swarm.vaporised.connect(func(n: int): kills += n; _kill_lbl.text = "BETA KILLED  %d" % kills)


func _ready() -> void:
	layer = 121
	process_mode = Node.PROCESS_MODE_ALWAYS
	_box = VBoxContainer.new()
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(_box)
	_kill_lbl = _label(Color(1.0, 0.82, 0.45))
	_kill_lbl.text = "BETA KILLED  0"
	_alive_lbl = _label(Color(1.0, 0.55, 0.45))
	_alive_lbl.text = "BETA ON FIELD  --"
	_fps_lbl = _label(Color(0.75, 1.0, 0.7))
	_fps_lbl.text = "LIVE FPS: --"


func _label(col: Color) -> Label:
	var pc := PanelContainer.new()
	pc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pc.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.0, 0.0, 0.0, 0.6)
	sb.set_corner_radius_all(6)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 2
	sb.content_margin_bottom = 2
	pc.add_theme_stylebox_override("panel", sb)
	_box.add_child(pc)
	var l := Label.new()
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if Game.font:
		l.add_theme_font_override("font", Game.font)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.95))
	pc.add_child(l)
	return l


func _process(dt: float) -> void:
	var now := Time.get_ticks_usec()
	if _last_us > 0:
		_frames += 1
	_last_us = now
	_t += dt
	if _t >= 0.5 and _frames > 0:
		_fps_lbl.text = "LIVE FPS: %d" % roundi(_frames / _t)  # ("LIVE": the Developer 2026-11-17, "so people know its not just a static png")
		if _swarm != null:
			var n: int = _swarm.awake_count()  # (awake only: THE SEAWALL's reserve asleep far out at sea showed as 6,516 "on field", 2026-11-21)
			_alive_lbl.text = "BETA ON FIELD  %d" % n
		_t = 0.0
		_frames = 0
	# Sized to the window's height (the 9:16 column is 0.5625 of it wide): ~5.5% and ~4.5% of the height tall.
	var vs := get_viewport().get_visible_rect().size
	var fs := roundi(vs.y * 0.045)  # (was 0.055, and 0.13 down: the Developer 2026-11-17 "slightly smaller, move up a little bit")
	_kill_lbl.add_theme_font_size_override("font_size", fs)
	_kill_lbl.add_theme_constant_override("outline_size", maxi(2, fs / 8))
	_alive_lbl.add_theme_font_size_override("font_size", roundi(fs * 0.8))
	_alive_lbl.add_theme_constant_override("outline_size", maxi(2, fs / 10))
	_fps_lbl.add_theme_font_size_override("font_size", roundi(fs * 0.8))
	_fps_lbl.add_theme_constant_override("outline_size", maxi(2, fs / 10))
	_box.reset_size()
	_box.position = Vector2(roundf((vs.x - _box.size.x) * 0.5), roundf(vs.y * 0.09))
