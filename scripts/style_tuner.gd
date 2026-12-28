class_name StyleTuner
extends CanvasLayer
## MISSION STYLE tuning (F10 in a sortie): a small panel of sliders for the PAINTED look
## (MissionStyle.TUNE: stylisation, ambient occlusion, sunlight, fog, bloom, colour grade, SSAO), the
## CLASSIC / PAINTED switch, and RESET. Live (through Game.quality_changed, so every system re-reads
## it the normal way), saved with the settings ([mstyle]; never under --mstyle-tune). The mouse is
## freed while it's open and put back as it was on close; the arrows work too (up / down: a row,
## left / right: its value).

const CYAN := Color(0.55, 0.85, 1.0)
const AMBER := Color(1.0, 0.72, 0.3)

var _panel: PanelContainer
var _sliders := {}  # key -> HSlider
var _values := {}  # key -> Label
var _style_btn: Button
var _mouse_was := Input.MOUSE_MODE_VISIBLE
var _emit_t := -1.0


func _ready() -> void:
	layer = 60
	process_mode = Node.PROCESS_MODE_ALWAYS
	_panel = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.04, 0.06, 0.09, 0.9)
	sb.border_color = Color(CYAN, 0.6)
	sb.set_border_width_all(1)
	sb.set_content_margin_all(12)
	_panel.add_theme_stylebox_override("panel", sb)
	_panel.position = Vector2(24, 120)
	_panel.custom_minimum_size = Vector2(520, 0)
	add_child(_panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	_panel.add_child(v)
	v.add_child(_label("MISSION STYLE TUNING   (F10 closes)", 15, AMBER))
	_style_btn = Button.new()
	_style_btn.pressed.connect(func():
		Game.set_gfx("mstyle", "", 1)
		_refresh())
	v.add_child(_style_btn)
	for k in MissionStyle.TUNE:
		var spec: Array = MissionStyle.TUNE[k]
		var row := HBoxContainer.new()
		var name := _label(String(spec[4]), 13, CYAN)
		name.custom_minimum_size = Vector2(190, 0)
		name.tooltip_text = String(spec[5])
		row.add_child(name)
		var s := HSlider.new()
		s.min_value = float(spec[1])
		s.max_value = float(spec[2])
		s.step = float(spec[3])
		s.custom_minimum_size = Vector2(240, 20)
		s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		s.tooltip_text = String(spec[5])
		s.value_changed.connect(_changed.bind(k))
		row.add_child(s)
		var val := _label("", 13, Color(1, 1, 1, 0.9))
		val.custom_minimum_size = Vector2(56, 0)
		val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(val)
		v.add_child(row)
		_sliders[k] = s
		_values[k] = val
	var reset := Button.new()
	reset.text = "RESET TO DEFAULTS"
	reset.pressed.connect(func():
		for k in MissionStyle.TUNE:
			(_sliders[k] as HSlider).value = float(MissionStyle.TUNE[k][0]))
	v.add_child(reset)
	v.add_child(_label("Saved as you go. PAINTED only (CLASSIC ignores these).", 11, Color(1, 1, 1, 0.55)))
	visible = false
	if "--mstyle-tuner" in OS.get_cmdline_user_args():  # (tests and captures: open from the start)
		toggle.call_deferred()


func _label(t: String, size: int, c: Color) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", c)
	return l


func _refresh() -> void:
	_style_btn.text = "MISSION STYLE: %s" % ("PAINTED" if int(Game.gfx("mstyle")) > 0 else "CLASSIC")
	for k in _sliders:
		(_sliders[k] as HSlider).set_value_no_signal(MissionStyle.t(k))
		(_values[k] as Label).text = "%.2f" % MissionStyle.t(k)


func toggle() -> void:
	visible = not visible
	if visible:
		_refresh()
		_mouse_was = Input.mouse_mode
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		(_sliders[MissionStyle.TUNE.keys()[0]] as HSlider).grab_focus()
	else:
		Input.mouse_mode = _mouse_was


func _changed(v: float, k: String) -> void:
	MissionStyle.tune[k] = v
	(_values[k] as Label).text = "%.2f" % v
	MissionStyle.save_tune()
	_emit_t = 0.12  # (a drag: the systems re-read it once it pauses)


func _process(dt: float) -> void:
	if _emit_t > 0.0:
		_emit_t -= dt
		if _emit_t <= 0.0:
			Game.quality_changed.emit()


func _input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo and e.physical_keycode == KEY_F10:
		toggle()
		get_viewport().set_input_as_handled()
