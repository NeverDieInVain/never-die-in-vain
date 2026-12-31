class_name CallsignPicker
extends VBoxContainer
## The callsign chooser (docs/player_callsigns.md), used by the lounge's enlist step and the main
## menu's PILOTS page.
##   a sortie pilot         (whole = true):  the whole pool (data/pilot_pool.json, 274), filterable by style and
##                                           searchable
##   the campaign character (whole = false): the curated picks, data/player_callsigns.json, under their headings
## Either way: RANDOM, and a box to type your own (a CUSTOM callsign: shown everywhere as text, but
## the radio voices call you by your wing slot, since only list callsigns have name clips).
## Callsigns in `taken` (another pilot holds them) are greyed out.

signal changed(cs: String)

const CYAN := Color(0.45, 0.85, 1.0)
const AMBER := Color(1.0, 0.68, 0.2)
const DIM := Color(0.55, 0.62, 0.7)
const STYLES := [["ALL", ""], ["MILITARY", "mil"], ["GRIM", "grim"], ["JAPANESE", "jp"], ["ANIMAL", "animal"], ["FOOD", "food"], ["MEME", "meme"]]
const COLS := 5

var whole := true
var value := ""
var taken := {}
var _style := ""
var _query := ""
var _now: Label
var _note: Label
var _list: VBoxContainer
var _custom: LineEdit
var _buttons := {}  # cs -> Button
var _filter_btns := []


func setup(whole_list: bool, current: String, taken_cs: Dictionary, list_h := 250.0) -> CallsignPicker:
	whole = whole_list
	taken = taken_cs
	value = Pilots.clean_callsign(current)
	add_theme_constant_override("separation", 6)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 12)
	add_child(top)
	top.add_child(_label("CALLSIGN", 15, AMBER))
	_now = _label("", 24, CYAN)
	_now.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED  # (a callsign: never translated, e.g. BUNKER or JOKER)
	top.add_child(_now)
	_note = _label("", 12, DIM)
	_note.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED  # (Lang.t round its words, the callsign in it literal)
	add_child(_note)
	if whole:
		var fr := HBoxContainer.new()
		fr.add_theme_constant_override("separation", 4)
		add_child(fr)
		for st in STYLES:
			var b := _button(String(st[0]), 13)
			b.toggle_mode = true
			b.button_pressed = String(st[1]) == _style
			var key := String(st[1])
			b.pressed.connect(func(): _style = key; _rebuild())
			fr.add_child(b)
			_filter_btns.append([b, key])
		var search := LineEdit.new()
		search.placeholder_text = "search"
		search.custom_minimum_size = Vector2(130, 0)
		search.add_theme_font_override("font", Game.font)
		search.text_changed.connect(func(t: String): _query = t.strip_edges().to_upper(); _rebuild())
		fr.add_child(search)
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(COLS * 128, list_h)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(sc)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(_list)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	add_child(row)
	var rnd := _button("RANDOM", 15)
	rnd.pressed.connect(func():
		var t := taken.duplicate()
		t[value] = true
		pick(Pilots.random_callsign(whole, t)))
	row.add_child(rnd)
	row.add_child(_label("OR TYPE YOUR OWN", 13, AMBER))
	_custom = LineEdit.new()
	_custom.max_length = Pilots.CALLSIGN_MAX
	_custom.custom_minimum_size = Vector2(170, 0)
	_custom.placeholder_text = "12 letters max"
	_custom.add_theme_font_override("font", Game.font)
	_custom.text_changed.connect(func(t: String):
		var c := Pilots.clean_callsign(t)
		if c != "":
			_choose(c))
	row.add_child(_custom)
	if value == "":
		pick(Pilots.random_callsign(whole, taken))
	else:
		_choose(value)
	_rebuild()
	return self


## Choose a callsign (a button, RANDOM, or a test).
func pick(cs: String) -> void:
	if _custom:
		_custom.text = ""
	_choose(Pilots.clean_callsign(cs))


func _choose(cs: String) -> void:
	value = cs
	if _now:
		_now.text = "\"%s\"" % cs
		_now.add_theme_color_override("font_color", AMBER if taken.has(cs) else CYAN)
	_refresh_note()
	for k in _buttons:
		(_buttons[k] as Button).button_pressed = k == cs
	changed.emit(cs)


func _refresh_note() -> void:
	if _note == null:
		return
	var cs := value
	if taken.has(cs):
		_note.text = Lang.t("Another pilot already flies as %s.") % cs
	elif Pilots.is_voiced(cs):
		_note.text = Lang.t("On the list: your wingmates will call you %s on the radio.") % cs.capitalize()
	else:
		_note.text = Lang.t("Custom callsign: on your tag and records; on the radio you're called by your slot (\"Zero-4\").")


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and _note != null:
		_refresh_note()


func is_valid() -> bool:
	return value != "" and not taken.has(value)


func _groups() -> Array:
	if not whole:
		return Pilots.curated_groups()
	var by := {}
	for en in Pilots.pool_callsigns():
		var c: Dictionary = Pilots.pool_callsigns()[en]
		var st := String(c.get("style", ""))
		if _style != "" and st != _style:
			continue
		if _query != "" and not String(en).contains(_query):
			continue
		if not by.has(st):
			by[st] = []
		by[st].append(en)
	var out := []
	for st in STYLES:
		if by.has(String(st[1])):
			var l: Array = by[String(st[1])]
			l.sort()
			out.append({"name": String(st[0]), "callsigns": l})
	return out


func _rebuild() -> void:
	for pair in _filter_btns:
		(pair[0] as Button).button_pressed = pair[1] == _style
	for c in _list.get_children():
		c.queue_free()
	_buttons.clear()
	for g in _groups():
		_list.add_child(_label("%s  (%d)" % [g["name"], (g["callsigns"] as Array).size()], 12, DIM))
		var grid := GridContainer.new()
		grid.columns = COLS
		grid.add_theme_constant_override("h_separation", 4)
		grid.add_theme_constant_override("v_separation", 4)
		_list.add_child(grid)
		for cs in g["callsigns"]:
			var b := _button(String(cs), 14)
			b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED  # (a callsign, not a word to translate)
			b.custom_minimum_size = Vector2(122, 28)
			b.toggle_mode = true
			b.button_pressed = cs == value
			if taken.has(cs):
				b.disabled = true
				b.tooltip_text = "Taken by another pilot"
			var c := String(cs)
			b.pressed.connect(func(): pick(c))
			grid.add_child(b)
			_buttons[c] = b


func _label(t: String, size: int, col: Color) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_override("font", Game.font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	return l


func _button(t: String, size: int) -> Button:
	var b := Button.new()
	b.text = t
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_override("font", Game.font)
	b.add_theme_font_size_override("font_size", size)
	for st in [["normal", Color(0.04, 0.08, 0.12, 0.8), Color(CYAN, 0.18)], ["hover", Color(0.07, 0.14, 0.2, 0.9), Color(CYAN, 0.5)],
			["pressed", Color(0.1, 0.3, 0.4, 0.95), CYAN], ["hover_pressed", Color(0.12, 0.34, 0.45, 0.95), CYAN],
			["disabled", Color(0.03, 0.04, 0.05, 0.6), Color(0.3, 0.3, 0.3, 0.3)]]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = st[1]
		sb.border_color = st[2]
		sb.set_border_width_all(1)
		sb.set_content_margin_all(4)
		b.add_theme_stylebox_override(String(st[0]), sb)
	b.add_theme_color_override("font_pressed_color", Color(1, 1, 1))
	b.add_theme_color_override("font_hover_pressed_color", Color(1, 1, 1))
	b.add_theme_color_override("font_disabled_color", Color(0.4, 0.4, 0.42))
	return b
