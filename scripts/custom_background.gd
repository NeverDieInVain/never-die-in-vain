extends Control
## MODS > CUSTOM PILOTS > BACKGROUND: a full-screen box to type who a character is and how they talk, for the AI chat
## (CustomPilots.who_block; the Developer 2026-12-12: "an area to type a background prompt"). DONE and Esc save it, CANCEL doesn't.

signal closed

const CYAN := Color(0.45, 0.85, 1.0)
const AMBER := Color(1.0, 0.68, 0.2)
const RED := Color(1, 0.35, 0.3)

var _id := ""
var _title: Label
var _ai: Label
var _edit: TextEdit
var _count: Label
var _result: Label


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = false
	var dim := ColorRect.new()
	dim.color = Color(0.01, 0.02, 0.035, 0.97)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var m := MarginContainer.new()
	m.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		m.add_theme_constant_override("margin_" + side, 40)
	add_child(m)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	m.add_child(v)
	_title = _label("", 26, CYAN)
	v.add_child(_title)
	v.add_child(_label("Who is this character, and how do they talk? The AI chat reads this before every reply.\nA character with a background can't be dated.", 14, CYAN * 0.85))
	_ai = _label("AI chat is off. Turn it on in SETTINGS > AI CHAT.", 14, AMBER)
	v.add_child(_ai)
	_edit = TextEdit.new()
	_edit.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_edit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_edit.placeholder_text = "This character is a retired swordsman. He talks slowly, hates coffee and has a story for everything."
	_edit.add_theme_font_override("font", Game.font)
	_edit.add_theme_font_size_override("font_size", 18)
	_edit.text_changed.connect(_typed)
	v.add_child(_edit)
	_count = _label("", 13, CYAN * 0.7)
	v.add_child(_count)
	_result = _label("", 15, RED)
	v.add_child(_result)
	var b := HBoxContainer.new()
	b.add_theme_constant_override("separation", 10)
	v.add_child(b)
	b.add_child(_button("DONE", close))
	b.add_child(_button("CANCEL", _leave))


func open(id: String, who: String, text: String) -> void:
	_id = id
	_title.text = "BACKGROUND: " + who
	_ai.visible = AiShare.mode() == "off"
	_edit.text = text
	_result.text = ""
	_typed()
	visible = true
	_edit.grab_focus()
	_edit.set_caret_line(_edit.get_line_count() - 1)
	_edit.set_caret_column(_edit.get_line(_edit.get_line_count() - 1).length())


## Saves, then closes; stays open with the reason if it couldn't.
func close() -> void:
	var why := CustomPilots.set_background(_id, _edit.text)
	if why != "":
		_result.text = why.left(1).to_upper() + why.substr(1) + "."
		return
	_leave()


func _leave() -> void:
	visible = false
	closed.emit()


func _typed() -> void:
	if _edit.text.length() > CustomPilots.BACKGROUND_MAX:
		var l := _edit.get_caret_line()
		var c := _edit.get_caret_column()
		_edit.text = _edit.text.left(CustomPilots.BACKGROUND_MAX)
		_edit.set_caret_line(l)
		_edit.set_caret_column(c)
	_count.text = "%d / %d" % [_edit.text.length(), CustomPilots.BACKGROUND_MAX]


func _label(t: String, size: int, col: Color) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_override("font", Game.font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	return l


func _button(t: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = t
	b.add_theme_font_override("font", Game.font)
	b.add_theme_font_size_override("font_size", 16)
	b.pressed.connect(cb)
	return b
