class_name InventoryPanel
extends PanelContainer
## THE INVENTORY's panel (I in the lobby; Inventory): a slot per item held, its pixel icon and count; hover for its
## name and line, click to use it. The lobby (L) does the using: L.use_item(name) -> what to say (shown here).
## While a cigarette's going: STUB OUT (a drink or a snack in hand: PUT AWAY).

const SLOT := 64

var L: Object
var _grid: GridContainer
var _info: Label
var _stub: Button


func _init(lobby: Object) -> void:
	L = lobby
	set_meta("closable", true)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.03, 0.06, 0.04, 0.92)
	sb.border_color = Color("#4caa2e")
	sb.set_border_width_all(2)
	sb.set_content_margin_all(14)
	add_theme_stylebox_override("panel", sb)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	add_child(box)
	box.add_child(_lbl("INVENTORY", 22, Color("#7cd04a")))
	_grid = GridContainer.new()
	_grid.columns = 6
	_grid.add_theme_constant_override("h_separation", 6)
	_grid.add_theme_constant_override("v_separation", 6)
	box.add_child(_grid)
	_info = _lbl("", 15, Color(0.8, 0.85, 0.8))
	_info.custom_minimum_size = Vector2(6 * (SLOT + 6), 44)
	_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_info)
	var row := HBoxContainer.new()
	box.add_child(row)
	_stub = Button.new()
	_stub.text = "STUB OUT"
	_stub.add_theme_font_override("font", Game.font)
	_stub.pressed.connect(func():
		_info.text = L.use_item("")
		refresh())
	row.add_child(_stub)
	var hint := _lbl("   I / Esc to close", 13, Color(0.5, 0.55, 0.5))
	row.add_child(hint)
	refresh()


func _lbl(t: String, size: int, c: Color) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_override("font", Game.font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", c)
	return l


func _process(_d: float) -> void:
	var vs := get_viewport_rect().size
	position = Vector2(floorf((vs.x - size.x) * 0.5), vs.y - size.y - 24)
	var held: String = L.smoking()
	_stub.visible = held != ""
	_stub.text = "PUT AWAY" if held == "can" or held == "packet" else "STUB OUT"


func refresh() -> void:
	for c in _grid.get_children():
		c.queue_free()
	var names := Inventory.names()
	if names.is_empty():
		_info.text = "Nothing on you. The PEEPMASTER in the rec room is free for pilots."
	for n in names:
		_grid.add_child(_slot(n))
	for i in maxi(0, 6 - names.size()):
		_grid.add_child(_slot(""))


func _slot(n: String) -> Control:
	var s := Control.new()
	s.custom_minimum_size = Vector2(SLOT, SLOT)
	s.mouse_filter = Control.MOUSE_FILTER_STOP if n != "" else Control.MOUSE_FILTER_IGNORE
	var it: Array = Inventory.info(n) if n != "" else []
	s.draw.connect(func():
		var hov := s.get_global_rect().has_point(s.get_global_mouse_position()) and n != ""
		s.draw_rect(Rect2(Vector2.ZERO, s.size), Color("#1c1a22"))
		s.draw_rect(Rect2(Vector2(2, 2), s.size - Vector2(4, 4)), Color("#2c3a2a") if hov else Color("#18221a"))
		if it.is_empty():
			return
		var iw := {"can": 8, "packet": 10, "smokes": 9, "lighter": 6}.get(it[1], 8) as int
		Inventory.draw_icon(s, it[1], Color.html(it[2]), Vector2(floorf((SLOT - iw * 4) * 0.5), 6), 4.0)
		var c := Inventory.count(n)
		if it[1] != "lighter" and c > 1:
			s.draw_string(Game.font, Vector2(SLOT - 40, SLOT - 5), "x%d" % c, HORIZONTAL_ALIGNMENT_RIGHT, 36, 14, Color.WHITE))
	s.mouse_entered.connect(func():
		_info.text = "%s  —  %s  (click to use)" % [n, _use_hint(it)] if not it.is_empty() else ""
		s.queue_redraw())
	s.mouse_exited.connect(s.queue_redraw)
	s.gui_input.connect(func(e: InputEvent):
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT and n != "":
			_info.text = L.use_item(n)
			refresh())
	return s


func _use_hint(it: Array) -> String:
	match it[1]:
		"smokes":
			return "%d left. Click: one between the lips." % Inventory.count(it[0])
		"lighter":
			return "Click: light what's in your mouth."
		"can":
			return "Click: crack it open and sip it."
		_:
			return "Click: open it and snack on it."
