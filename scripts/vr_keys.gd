class_name VrKeys
extends CanvasLayer
## VR: a keyboard for the pointer. It comes up over the window by itself while a text box has the keys and the headset's on, at the
## half of the screen the box isn't in. Its keys never take the focus, so what's pressed goes to the box, as typed.

const ROWS := ["1234567890-", "qwertyuiop'", "asdfghjkl:/", "zxcvbnm,.?@"]

var _panel: PanelContainer
var _caps := false
var _letters: Array[Button] = []
var _shut: Control  # the box HIDE was pressed for


func _init() -> void:
	layer = 126
	visible = false
	process_mode = Node.PROCESS_MODE_ALWAYS


func tick(on: bool) -> void:
	var f: Control = get_tree().root.gui_get_focus_owner() if on else null
	if f != null and not TypingGuard.active():
		f = null
	if f == null or f != _shut:
		_shut = null
	var show_it := f != null and f != _shut
	if show_it != visible:
		visible = show_it
		if show_it and _panel == null:
			_build()
	if visible:
		var vs := get_viewport().get_visible_rect().size if is_inside_tree() else Vector2(1280, 720)
		var low := f.get_global_rect().get_center().y > vs.y * 0.5
		_panel.reset_size()
		_panel.position = Vector2((vs.x - _panel.size.x) * 0.5, 12.0 if low else vs.y - _panel.size.y - 12.0)


func _build() -> void:
	_panel = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.03, 0.05, 0.07, 0.96)
	sb.set_content_margin_all(8)
	_panel.add_theme_stylebox_override("panel", sb)
	add_child(_panel)
	var col := VBoxContainer.new()
	_panel.add_child(col)
	for r: String in ROWS:
		var row := HBoxContainer.new()
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		col.add_child(row)
		for ch in r:
			var b := _key(ch, 52, func(): _type(ch.to_upper() if _caps else ch))
			_letters.append(b)
			row.add_child(b)
	var last := HBoxContainer.new()
	last.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_child(last)
	last.add_child(_key("SHIFT", 92, func():
		_caps = not _caps
		for b in _letters:
			b.text = b.text.to_upper() if _caps else b.text.to_lower()))
	last.add_child(_key("SPACE", 200, func(): _type(" ")))
	last.add_child(_key("DELETE", 100, func(): _send(KEY_BACKSPACE, 0)))
	last.add_child(_key("ENTER", 100, func(): _send(KEY_ENTER, 0)))
	last.add_child(_key("HIDE", 80, func(): _shut = get_tree().root.gui_get_focus_owner()))


func _key(t: String, w: float, f: Callable) -> Button:
	var b := Button.new()
	b.text = t
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(w, 46)
	b.add_theme_font_override("font", Game.font)
	b.add_theme_font_size_override("font_size", 20)
	b.pressed.connect(f)
	return b


func _type(ch: String) -> void:
	_send(OS.find_keycode_from_string(ch.to_upper()) if ch != " " else KEY_SPACE, ch.unicode_at(0))


func _send(k: Key, u: int) -> void:
	for d: bool in [true, false]:
		var e := InputEventKey.new()
		e.keycode = k
		e.physical_keycode = k
		e.unicode = u if d else 0
		e.pressed = d
		e.set_meta("pad", true)
		Input.parse_input_event(e)
