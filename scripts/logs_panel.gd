class_name LogsPanel
extends Control
## The main menu's LOGS / BUG REPORTS panel: crash reports, F8 bug reports and the error logs
## of sessions that quit normally (see Crash), newest first. Pick one to read it; OPEN FOLDER,
## COPY TO CLIPBOARD (to paste into a message for the Developer) or DELETE it.

const CYAN := Color(0.45, 0.85, 1.0)
const AMBER := Color(1.0, 0.68, 0.2)

var list: ItemList
var text: TextEdit
var info: Label
var _reports: Array = []


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = false
	var dim := ColorRect.new()
	dim.color = Color(0.01, 0.02, 0.035)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var m := MarginContainer.new()
	m.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		m.add_theme_constant_override("margin_" + side, 28)
	add_child(m)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	m.add_child(v)
	v.add_child(_label("LOGS / BUG REPORTS", 26, CYAN))
	v.add_child(_label("Crash reports are saved automatically when a session ends unexpectedly. Press F8 at any time to save a bug report with a screenshot.\n"
		+ "Reports hold your version, machine (OS, CPU, GPU), game state and recent log. No personal information is collected or sent.", 13, CYAN * 0.85))
	var h := HBoxContainer.new()
	h.size_flags_vertical = Control.SIZE_EXPAND_FILL
	h.add_theme_constant_override("separation", 12)
	v.add_child(h)
	list = ItemList.new()
	list.custom_minimum_size = Vector2(330, 0)
	list.add_theme_font_size_override("font_size", 14)
	list.item_selected.connect(_show)
	h.add_child(list)
	text = TextEdit.new()
	text.editable = false
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.add_theme_font_size_override("font_size", 12)
	text.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.03, 0.06, 0.09)
	sb.set_content_margin_all(10)
	text.add_theme_stylebox_override("read_only", sb)
	text.add_theme_color_override("font_readonly_color", Color(0.8, 0.9, 0.95))
	h.add_child(text)
	var b := HBoxContainer.new()
	b.add_theme_constant_override("separation", 10)
	v.add_child(b)
	b.add_child(_button("OPEN FOLDER", func(): OS.shell_open(Crash.folder_global())))
	b.add_child(_button("COPY TO CLIPBOARD", _copy))
	b.add_child(_button("DELETE", _delete))
	b.add_child(_button("CLOSE", func(): visible = false))
	info = _label("", 14, AMBER)
	info.autowrap_mode = TextServer.AUTOWRAP_OFF
	b.add_child(info)
	if Game.font:
		for n in find_children("*", "Control", true, false):
			n.add_theme_font_override("font", Game.font)


func open() -> void:
	visible = true
	refresh()


func refresh(select := 0) -> void:
	_reports = Crash.list_reports()
	list.clear()
	for r in _reports:
		list.add_item("%-6s  %s   %s" % [r["kind"], r["time"], String(r["version"]).get_slice(" ", 0)])
	if _reports.is_empty():
		text.text = "No reports yet.\n\nFolder: %s" % Crash.folder_global()
		info.text = ""
		return
	select = clampi(select, 0, _reports.size() - 1)
	list.select(select)
	_show(select)


func _selected() -> int:
	var s := list.get_selected_items()
	return s[0] if not s.is_empty() else -1


func _show(i: int) -> void:
	if i < 0 or i >= _reports.size():
		return
	var r: Dictionary = _reports[i]
	var t := Crash.read_report(r["path"])
	if r["kind"] == "BUG":
		t = "Screenshot: %s\n\n%s" % [ProjectSettings.globalize_path(String(r["path"]).path_join("screenshot.png")), t]
	text.text = t
	info.text = ""


func _copy() -> void:
	var i := _selected()
	if i < 0:
		return
	DisplayServer.clipboard_set(text.text)
	info.text = "Copied."


func _delete() -> void:
	var i := _selected()
	if i < 0:
		return
	Crash.delete_report(_reports[i]["path"])
	refresh(i)
	info.text = "Deleted."


func _label(t: String, size: int, col: Color) -> Label:
	var l := Label.new()
	l.text = t
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	return l


func _button(t: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = t
	b.add_theme_font_size_override("font_size", 16)
	b.pressed.connect(cb)
	return b
