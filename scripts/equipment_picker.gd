extends Control
## THE EQUIPMENT PICKER (0.7.10, list item 87: moistbobo's "Improved hanger equipment selection menu"; the Developer 2026-12-21:
## "Build both"). THE TSF HANGAR's (LoadoutEditor) hands, pylons, extra pylon arms and pauldron racks pick from this window over
## the hangar instead of a short list under their card (grip and the pylon gun layout keep theirs). Every pick is a text tile (no
## models: nothing more goes into VRAM, the weakest PCs run it), in a grid as wide as the window allows, in the order of the name
## shown (the "nothing" pick first; the game's own aren't put first), under tabs ALL / FAVOURITES / ONE-HANDED / TWO-HANDED /
## BLADE / SHIELD / OTHER (only those with picks: FAVOURITES once one is starred, the type tabs when the slot has two kinds or more),
## with a search over the name, the line about it and the id, in English and the language on (Lang.t), every word typed
## somewhere in them, case, full-width letters and spaces - _ . ignored ("87p" finds "AC TYPE 87-P"). A tile says what the
## slot's list said: FITTED, what else the pick changes (ALSO ..., amber), why it can't go (greyed). A star keeps it in
## FAVOURITES: the account's (Pilots.account[FAVS]), one list for every slot ("gun:<id>" the same gun in a hand or on a pylon).
##
## A pick's tab: its equipment file's "picker" (Equipment.PICKER_TABS: docs/MODDING.md), else the game's own (tab_of).
## Built once an open (a tab or the search shows and hides the tiles, never builds them again), a tile one drawn Button whose
## lines are shaped once it's in the scroll's sight (186 picks: 35 ms); nothing runs a frame but a held stick's or D-pad's repeat. Keys: arrows move, ENTER / SPACE fit, F favourite, TAB / SHIFT+TAB the tabs, typing searches, ESC
## closes. Controller (its own buttons, read before PadInput's stand-in keys): D-pad / left stick move, A fits, Y favourite,
## LB / RB the tabs, X the search box, B / START close. The wheel scrolls the grid and goes no further (not the hangar's zoom, not
## the base's: 56c941d24). Tests: menu.gd --menu-test=<dir>:picker.

signal chosen(e: Dictionary)  # a tile picked (LoadoutEditor fits it: its "cb")
signal dismissed  # closed without a pick

const FAVS := "fav_gear"  # Pilots.account: the starred picks' keys (fav_of)
const FAVS_MAX := 300
const TABS := [["all", "ALL"], ["fav", "FAVOURITES"], ["one_handed", "ONE-HANDED"], ["two_handed", "TWO-HANDED"], ["blade", "BLADE"],
	["shield", "SHIELD"], ["other", "OTHER"]]
const TILE_W := 250.0  # (LoadoutEditor's units: its 1280 x 720 layout, scaled with the window's height)
const TILE_H := 74.0
const GAP := 6.0
const MAX_W := 1640.0  # (16:9: 4 columns; an ultrawide: 6)
const EDGE := Vector2(40, 24)  # the panel's distance from the window's edges, at least
const PAD_L := 12.0  # a tile's text from its left edge
const STAR := 23.0  # the star's square, top right
const NAME_PX := 15
const ABOUT_PX := 11
const SMALL_PX := 10
const DROP := [" ", "-", "_", ".", "/", "\\", "'", "\"", "(", ")", "[", "]", "\u00b7", "\u30fb", "\u0001"]  # (left out of the search on both sides; \u0001 parts the fields)
const STICK := Vector2(0.5, 0.6)  # the left stick: lets go under x (a worn one can rest at 0.4), steps over y
const REPEAT := Vector2(0.38, 0.09)  # s: a held direction's first repeat, then each one after
const DIRS := {JOY_BUTTON_DPAD_UP: Vector2i(0, -1), JOY_BUTTON_DPAD_DOWN: Vector2i(0, 1), JOY_BUTTON_DPAD_LEFT: Vector2i(-1, 0),
	JOY_BUTTON_DPAD_RIGHT: Vector2i(1, 0)}
const KEY_DIRS := {KEY_UP: Vector2i(0, -1), KEY_DOWN: Vector2i(0, 1), KEY_LEFT: Vector2i(-1, 0), KEY_RIGHT: Vector2i(1, 0)}

static var last_tab := {}  # a slot's kind (group_of) -> the tab it was left on, this session

var E: LoadoutEditor
var slot := ""
var built_ms := 0.0  # (tests: the last open's build)
var _rows: Array = []  # {e, shown, k, hay, tile, tx (its lines, shaped: _texts)}, in the grid's order
var _shown: Array = []  # the tiles on show, in order
var _tab := "all"
var _tab_ids: Array = []  # the tabs on show
var _favs := {}  # key -> true
var _panel: PanelContainer
var _title: Label
var _title_jp: Label
var _count: Label
var _close: Button
var _tabs: HFlowContainer
var _search: LineEdit
var _none: Label
var _scroll: ScrollContainer
var _grid: GridContainer
var _hint: Label
var _hint_pad := -1
var _dir := Vector2i.ZERO  # the direction held (D-pad, stick)
var _by_stick := false
var _rep := 0.0
var _stick := Vector2.ZERO
var _st := {}  # the tiles' style boxes, made once
var _sorted := false  # the grid laid out since the open (a tile drawn before it has no place yet)
var _late := {}  # row -> true: tiles drawn without their lines, out of the scroll's sight (_wake draws them when they come in)


func _init(editor: LoadoutEditor) -> void:
	E = editor
	name = "EquipmentPicker"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_styles()
	var back := ColorRect.new()
	back.color = Color(0.0, 0.01, 0.02, 0.62)
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	back.mouse_filter = Control.MOUSE_FILTER_STOP
	back.mouse_force_pass_scroll_events = false
	back.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and (ev as InputEventMouseButton).pressed and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			shut(true))  # (a click beside the window closes it)
	add_child(back)
	_panel = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.01, 0.03, 0.05, 0.96)
	sb.border_color = Color(LoadoutEditor.CYAN, 0.45)
	sb.set_border_width_all(1)
	sb.border_width_left = 3
	sb.set_content_margin_all(14)
	_panel.add_theme_stylebox_override("panel", sb)
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_panel.mouse_force_pass_scroll_events = false  # (the wheel at the grid's end stops here)
	add_child(_panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	_panel.add_child(v)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	_title = E._label("", 16, LoadoutEditor.AMBER)
	h.add_child(_title)
	_title_jp = E._label("", 11, Color(LoadoutEditor.AMBER, 0.5))
	_title_jp.size_flags_vertical = Control.SIZE_SHRINK_END
	h.add_child(_title_jp)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(sp)
	_count = E._label("", 11, Color(LoadoutEditor.DIM, 0.8))
	_count.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(_count)
	_close = E._chip("CLOSE  [ESC]", false, func(): shut(true))
	_close.name = "PickerClose"
	h.add_child(_close)
	v.add_child(h)
	_tabs = HFlowContainer.new()
	_tabs.add_theme_constant_override("h_separation", 4)
	_tabs.add_theme_constant_override("v_separation", 4)
	v.add_child(_tabs)
	_search = LineEdit.new()
	_search.name = "PickerSearch"
	_search.placeholder_text = Lang.t("search: name, description or id")
	_search.clear_button_enabled = true
	_search.custom_minimum_size = Vector2(0, 28)
	_search.add_theme_font_override("font", Game.font)
	_search.add_theme_font_size_override("font_size", 13)
	var box := E._sb(LoadoutEditor.BG, Color(LoadoutEditor.CYAN, 0.22), 1, 1)
	box.content_margin_left = 10
	box.content_margin_top = 2
	box.content_margin_bottom = 2
	var lit := box.duplicate() as StyleBoxFlat
	lit.border_color = LoadoutEditor.CYAN
	_search.add_theme_stylebox_override("normal", box)
	_search.add_theme_stylebox_override("focus", lit)
	_search.text_changed.connect(func(_t: String): _refilter())
	_search.text_submitted.connect(func(_t: String): _focus_tile(0))
	v.add_child(_search)
	_none = E._label("NOTHING MATCHES", 13, Color(LoadoutEditor.DIM, 0.75))
	_none.visible = false
	v.add_child(_none)
	_scroll = ScrollContainer.new()
	_scroll.name = "PickerScroll"
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.follow_focus = true
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	E._style_bar(_scroll.get_v_scroll_bar())
	_grid = GridContainer.new()
	_grid.name = "PickerGrid"
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid.add_theme_constant_override("h_separation", int(GAP))
	_grid.add_theme_constant_override("v_separation", int(GAP))
	_scroll.add_child(_grid)
	v.add_child(_scroll)
	_grid.sort_children.connect(func() -> void:
		_sorted = true
		_wake())
	_scroll.get_v_scroll_bar().value_changed.connect(func(_v: float) -> void: _wake())
	_hint = E._label("", 11, Color(LoadoutEditor.FAINT, 0.95))
	_hint.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS  # (never wider than the panel on a narrow window)
	v.add_child(_hint)
	resized.connect(_layout)
	Input.joy_connection_changed.connect(_let_go.unbind(2))  # (unplugged with a direction held: no release comes)


## Off till a direction's held. Here, not in _init: a node with a _process has it switched on as it becomes ready, and until the
## first shut the choice ran down to the last tile by itself.
func _ready() -> void:
	set_process(false)


# ============================================================ what goes where

## A pick's tab: its equipment file's "picker", else the game's own: a gun one- or two-handed (WeaponMeshes.two_handed), a shield
## SHIELD, the sword BLADE, a rack OTHER. Picks: "gun:<id>", "pg:<id>" (a gun on a pylon), "shield:<id>", "rack:<id>", "sword",
## "p87" / "ac57" (the game's pylon guns). Anything else (EMPTY, NONE, AS THE SHOULDER PYLON): "" (ALL only, at the top).
static func tab_of(item: String) -> String:
	var id := item.get_slice(":", 1) if item.contains(":") else ""
	match item.get_slice(":", 0):
		"gun", "pg":
			var t := Equipment.picker_tab("guns", id)
			return t if t != "" else ("two_handed" if WeaponMeshes.two_handed(id) else "one_handed")
		"shield":
			return Equipment.picker_tab("shields", id) if Equipment.has("shields", id) else "shield"
		"rack":
			return Equipment.picker_tab("racks", id) if Equipment.has("racks", id) else "other"
		"sword":
			return "blade"
		"p87", "ac57":
			return "one_handed"
	return ""


## A pick's favourite key ("": no star): the item, a pylon's gun as the hand gun ("pg:x" -> "gun:x").
static func fav_of(item: String) -> String:
	if tab_of(item) == "":
		return ""
	return "gun:" + item.substr(3) if item.begins_with("pg:") else item


static func group_of(s: String) -> String:
	return s.trim_suffix("_l").trim_suffix("_r")


static func favs() -> Array:
	var a = Pilots.account.get(FAVS, [])
	return a if a is Array else []


static func set_fav(k: String, on: bool) -> void:
	var a: Array = favs().filter(func(x): return String(x) != k)
	if on:
		a.append(k)
	Pilots.account[FAVS] = a.slice(-FAVS_MAX)
	Pilots.save_account()


## A text as the search compares it: full-width letters as plain ones, lower case, DROP's marks and spaces left out.
static func fold(s: String) -> String:
	var t := s
	if t.to_utf8_buffer().size() != t.length():  # (not plain ASCII: each letter looked at, full-width ones made plain)
		var out := PackedStringArray()
		for i in t.length():
			var c := t.unicode_at(i)
			if c >= 0xFF01 and c <= 0xFF5E:
				c -= 0xFEE0
			elif c == 0x3000:
				c = 0x20
			out.append(String.chr(c))
		t = "".join(out)
	t = t.to_lower()
	for ch: String in DROP:
		t = t.replace(ch, "")
	return t


## The words typed, each folded: a tile shows when its text holds every one.
static func terms(q: String) -> Array:
	var out: Array = []
	for w in q.replace("\u3000", " ").split(" ", false):
		var f := fold(w)
		if f != "":
			out.append(f)
	return out


# ============================================================ open / shut

## Shows the window for a slot: names [English, Japanese], entries LoadoutEditor._entries' (one a pick). keep: the same slot built
## again (its livery changed under it): the tab, the search and the scroll kept.
func open(p_slot: String, names: Array, entries: Array, keep := false) -> void:
	var t0 := Time.get_ticks_usec()
	var at := _scroll.scroll_vertical
	var fi := _shown.find(get_viewport().gui_get_focus_owner()) if is_inside_tree() else -1
	_clear()
	slot = p_slot
	_title.text = String(names[0])
	_title_jp.text = String(names[1]) if names.size() > 1 else ""
	_favs = {}
	for k in favs():
		_favs[String(k)] = true
	var rows: Array = []
	for k in entries.size():
		var e: Dictionary = entries[k]
		var shown := Lang.t(String(e["name"])) if Lang.on else String(e["name"])
		var parts: Array = [e["name"], e["about"], e["id"], e["item"]]
		if Lang.on:
			parts += [shown, Lang.t(String(e["about"]))]
		rows.append({"e": e, "shown": shown, "k": k, "hay": "\u0001".join(parts.map(func(x): return fold(String(x))))})
	rows.sort_custom(_before)
	_rows = rows
	_sorted = false
	for i in _rows.size():
		var b := _tile(i, _rows[i]["e"])
		_rows[i]["tile"] = b
		_grid.add_child(b)
	if not keep:
		_tab = String(last_tab.get(group_of(slot), "all"))
		_search.text = ""
	visible = true
	_hint_pad = -1
	_hints()
	_refilter()
	_layout()
	built_ms = (Time.get_ticks_usec() - t0) / 1000.0
	_start(keep, at, fi)


## Where the focus starts, once the grid is laid out: the controller on the fitted tile (or the first), the keys in the search box
## with the fitted tile scrolled into view; built again: as it was.
func _start(keep: bool, at: int, fi: int) -> void:
	await get_tree().process_frame
	if not visible:
		return
	_layout()  # (the tabs' row laid out: its height known)
	if keep:
		_scroll.scroll_vertical = at
		if fi >= 0:
			_focus_tile(fi)
		return
	var cur := -1
	for i in _shown.size():
		if bool(_row_of(_shown[i])["e"]["current"]):
			cur = i
	if PadInput.using:
		_focus_tile(maxi(cur, 0))
	else:
		_search.grab_focus()
		if cur >= 0:
			_scroll.ensure_control_visible(_shown[cur])


func shut(by_player := false) -> void:
	if not visible:
		return
	visible = false
	_let_go()
	var f := get_viewport().gui_get_focus_owner()
	if f != null and is_ancestor_of(f):
		f.release_focus()
	_clear()
	if by_player:
		dismissed.emit()


func _clear() -> void:
	for c in _grid.get_children():
		_grid.remove_child(c)
		c.queue_free()
	_rows.clear()
	_shown.clear()
	_late.clear()


## The "nothing" picks first, as the slot gives them; then by the name shown (numbers in order: TYPE 87 before TYPE 100).
func _before(a: Dictionary, b: Dictionary) -> bool:
	var pa := String(a["e"]["tab"]) == ""
	var pb := String(b["e"]["tab"]) == ""
	if pa != pb:
		return pa
	if pa:
		return int(a["k"]) < int(b["k"])
	var c := String(a["shown"]).naturalnocasecmp_to(String(b["shown"]))
	return c < 0 if c != 0 else String(a["e"]["item"]) < String(b["e"]["item"])


## As wide as the window allows (MAX_W), as tall as every tile's row needs (a short list, a short window; kept as the search
## narrows it), in the middle.
func _layout() -> void:
	if not visible:
		return
	var w := minf(size.x - EDGE.x * 2.0, MAX_W)
	var inner := w - 28.0 - 14.0  # (the panel's margins, the scroll bar)
	_grid.columns = maxi(1, int((inner + GAP) / (TILE_W + GAP)))
	var rows := ceili(float(maxi(_rows.size(), 1)) / _grid.columns)
	var h := minf(_panel.get_combined_minimum_size().y + rows * (TILE_H + GAP), size.y - EDGE.y * 2.0)
	_panel.size = Vector2(w, h)
	_panel.position = (size - _panel.size) * 0.5


# ============================================================ the tiles

func _styles() -> void:
	var mk := func(bg: Color, border: Color, left: int) -> StyleBoxFlat:
		var s := StyleBoxFlat.new()
		s.bg_color = bg
		s.border_color = border
		s.border_width_left = left
		s.border_width_top = 1
		s.border_width_right = 1
		s.border_width_bottom = 1
		return s
	_st["normal"] = mk.call(Color(0.02, 0.06, 0.09, 0.9), Color(LoadoutEditor.CYAN, 0.18), 3)
	_st["hover"] = mk.call(Color(0.06, 0.16, 0.22, 0.95), LoadoutEditor.CYAN, 3)
	_st["cur"] = mk.call(Color(LoadoutEditor.AMBER, 0.12), LoadoutEditor.AMBER, 4)
	_st["off"] = mk.call(Color(0.02, 0.04, 0.06, 0.7), Color(LoadoutEditor.FAINT, 0.15), 3)
	var f := StyleBoxFlat.new()
	f.draw_center = false
	f.border_color = LoadoutEditor.CYAN
	f.set_border_width_all(2)
	f.set_expand_margin_all(2)
	_st["focus"] = f
	_st["none"] = StyleBoxEmpty.new()


## A pick's tile: ONE node, a Button drawn by _draw_tile (a tile of labels in containers was eight: 200 picks took a quarter of a
## second to open): its name (FITTED or why it can't go beside it), the line about it (two rows), what else it changes; the star
## (_tile_input).
func _tile(i: int, e: Dictionary) -> Button:
	var cur := bool(e["current"])
	var off := String(e["why_not"]) != ""
	var b := Button.new()
	b.name = String(e["node"])
	b.set_meta("row", i)
	b.custom_minimum_size = Vector2(TILE_W, TILE_H)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.focus_mode = Control.FOCUS_ALL
	var n: StyleBox = _st["cur"] if cur else (_st["off"] if off else _st["normal"])
	b.add_theme_stylebox_override("normal", n)
	b.add_theme_stylebox_override("hover", n if cur or off else _st["hover"])
	b.add_theme_stylebox_override("pressed", n if off else _st["hover"])
	b.add_theme_stylebox_override("hover_pressed", n if off else _st["hover"])
	b.add_theme_stylebox_override("disabled", n)
	b.add_theme_stylebox_override("focus", _st["focus"])
	if String(e["about"]) != "":
		b.tooltip_text = String(e["about"])
	if off:
		b.disabled = true  # (still reached by the keys and the pad: it says why)
	b.draw.connect(_draw_tile.bind(b, i))
	if String(e["fav"]) != "":
		b.gui_input.connect(_tile_input.bind(b, i))
	b.pressed.connect(_pick.bind(i))
	return b


func _star_rect(b: Control) -> Rect2:
	return Rect2(b.size.x - STAR - 5.0, 5.0, STAR, STAR)


## A click on the star: the favourite flipped, the tile not pressed (a greyed tile can be starred too).
func _tile_input(ev: InputEvent, b: Button, i: int) -> void:
	var mb := ev as InputEventMouseButton
	if mb != null and mb.button_index == MOUSE_BUTTON_LEFT and _star_rect(b).grow(3.0).has_point(mb.position):
		if mb.pressed:
			_toggle_fav(i)
		b.accept_event()


## The tile's lines, shaped once for its width (TextLine / TextParagraph: what a Label does inside, without the node).
func _texts(r: Dictionary, w: float) -> Dictionary:
	var e: Dictionary = r["e"]
	var f: Font = Game.font
	var tx := {"w": w, "tag": null, "about": null, "also": null}
	var tw := 0.0
	var cur := bool(e["current"])
	if cur or String(e["why_not"]) != "":
		var tg := TextLine.new()
		tg.add_string(Lang.t("FITTED" if cur else String(e["why_not"])), f, SMALL_PX)
		tw = minf(tg.get_size().x, w * 0.5)
		tg.width = tw
		tg.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		tx["tag"] = tg
	var nm := TextLine.new()
	nm.add_string(String(r["shown"]), f, NAME_PX)
	nm.width = maxf(w - (tw + 6.0 if tw > 0.0 else 0.0), 10.0)
	nm.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS  # (a mod's 32-character name ends in ..., the tag kept)
	tx["name"] = nm
	var also := String(e["also"])
	if String(e["about"]) != "":
		var ab := TextParagraph.new()
		ab.add_string(Lang.t(String(e["about"])), f, ABOUT_PX)
		ab.width = w
		ab.break_flags = TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE
		ab.max_lines_visible = 1 if also != "" else 2
		ab.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		tx["about"] = ab
	if also != "":
		var al := TextLine.new()
		al.add_string(Lang.t(also), f, SMALL_PX)
		al.width = w
		al.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		tx["also"] = al
	return tx


func _draw_tile(b: Button, i: int) -> void:
	if i >= _rows.size():
		return
	var r: Dictionary = _rows[i]
	var e: Dictionary = r["e"]
	var cur := bool(e["current"])
	var off := String(e["why_not"]) != ""
	var star := String(e["fav"]) != ""
	if not _sorted or not _sight().intersects(Rect2(b.position, b.size)):
		_late[i] = true  # (its lines shaped once it's in sight: an open shapes a screenful, not 200 tiles)
		return
	_late.erase(i)
	var w := b.size.x - PAD_L - (STAR + 8.0 if star else 10.0)
	var tx: Dictionary = r.get("tx", {})
	if tx.is_empty() or absf(float(tx["w"]) - w) > 0.5:
		tx = _texts(r, w)
		r["tx"] = tx
	var ci := b.get_canvas_item()
	var nm: TextLine = tx["name"]
	var y := 6.0
	nm.draw(ci, Vector2(PAD_L, y), LoadoutEditor.AMBER if cur else (LoadoutEditor.TEXT if not off else Color(LoadoutEditor.FAINT, 0.7)))
	if tx["tag"] != null:
		var tg: TextLine = tx["tag"]
		tg.draw(ci, Vector2(PAD_L + w - tg.width, y + (nm.get_size().y - tg.get_size().y) * 0.5),
			Color(LoadoutEditor.AMBER, 0.85) if cur else Color(1, 0.45, 0.35, 0.85))
	y += nm.get_size().y + 1.0
	if tx["about"] != null:
		var ab: TextParagraph = tx["about"]
		ab.draw(ci, Vector2(PAD_L, y), Color(LoadoutEditor.DIM, 0.7))
		y += ab.get_size().y + 1.0
	if tx["also"] != null:
		(tx["also"] as TextLine).draw(ci, Vector2(PAD_L, y), Color(LoadoutEditor.AMBER, 0.85))
	if star:
		_draw_star(b, _star_rect(b), _favs.has(String(e["fav"])))


## The grid's part in the scroll's view, a row more each way (the grid's coordinates).
func _sight() -> Rect2:
	return Rect2(Vector2(0.0, _scroll.scroll_vertical), _scroll.size).grow(TILE_H + GAP)


## The tiles drawn out of sight that are in it now (scrolled, a tab or the search moved them): drawn again, lines and all.
func _wake() -> void:
	if _late.is_empty() or not visible:
		return
	var view := _sight()
	for i: int in _late:
		var b: Control = _rows[i]["tile"]
		if b.visible and view.intersects(Rect2(b.position, b.size)):
			b.queue_redraw()


## The star: filled amber when it's a favourite, an outline otherwise (amber under the pointer). Drawn: no font needs the glyph.
func _draw_star(b: Button, rc: Rect2, on: bool) -> void:
	var c := rc.get_center()
	var rr := minf(rc.size.x, rc.size.y) * 0.5 - 2.0
	var pts := PackedVector2Array()
	for k in 10:
		var a := -PI * 0.5 + k * PI / 5.0
		pts.append(c + Vector2(cos(a), sin(a)) * (rr if k % 2 == 0 else rr * 0.45))
	if on:
		b.draw_colored_polygon(pts, LoadoutEditor.AMBER)
	else:
		pts.append(pts[0])
		b.draw_polyline(pts, Color(LoadoutEditor.AMBER, 0.9) if b.is_hovered() or b.has_focus() else Color(LoadoutEditor.DIM, 0.45), 1.3, true)


func _row_of(tile: Control) -> Dictionary:
	return _rows[int(tile.get_meta("row"))]


# ============================================================ tabs and search

## Each tile shown or hidden by the tab and the search; the tabs' counts (what the search leaves in each).
func _refilter() -> void:
	var ts := terms(_search.text)
	var has := {}
	for r: Dictionary in _rows:
		has[String(r["e"]["tab"])] = true
		if _favs.has(String(r["e"]["fav"])):
			has["fav"] = true
	var kinds := TABS.slice(2).filter(func(t): return has.has(t[0]))
	_tab_ids = ["all"] + (["fav"] if has.has("fav") else []) + (kinds.map(func(t): return t[0]) if kinds.size() >= 2 else [])
	if not _tab in _tab_ids:
		_tab = "all"
	var f := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	var fi := _shown.find(f)
	var n := {}
	_shown.clear()
	for r: Dictionary in _rows:
		var hay := String(r["hay"])
		var hit := true
		for t: String in ts:
			if not hay.contains(t):
				hit = false
				break
		var tb := String(r["e"]["tab"])
		var fav := _favs.has(String(r["e"]["fav"]))
		if hit:
			n["all"] = int(n.get("all", 0)) + 1
			n[tb] = int(n.get(tb, 0)) + 1
			if fav:
				n["fav"] = int(n.get("fav", 0)) + 1
		var on := hit and (_tab == "all" or tb == _tab or (_tab == "fav" and fav))
		(r["tile"] as Control).visible = on
		if on:
			_shown.append(r["tile"])
	for c in _tabs.get_children():
		_tabs.remove_child(c)
		c.queue_free()
	for t: Array in TABS:
		if t[0] in _tab_ids:
			var b := E._chip("%s  %d" % [Lang.t(String(t[1])), int(n.get(t[0], 0))], _tab == t[0], _set_tab.bind(String(t[0])))
			b.name = "PTab_" + String(t[0])
			_tabs.add_child(b)
	_count.text = "%d / %d" % [_shown.size(), _rows.size()]
	_none.visible = _shown.is_empty()
	if fi >= 0 and not _shown.has(f):
		_focus_tile(mini(fi, _shown.size() - 1))  # (a favourite taken off on FAVOURITES: the next one)


func _set_tab(t: String) -> void:
	var grid_focus := _shown.has(get_viewport().gui_get_focus_owner())
	_tab = t
	last_tab[group_of(slot)] = t
	_refilter()
	_scroll.scroll_vertical = 0
	if grid_focus or PadInput.using:
		_focus_tile(0)


func _step_tab(d: int) -> void:
	_set_tab(String(_tab_ids[posmod(_tab_ids.find(_tab) + d, _tab_ids.size())]))


func _toggle_fav(i: int) -> void:
	var k := String(_rows[i]["e"]["fav"])
	if k == "":
		return
	set_fav(k, not _favs.has(k))
	if _favs.has(k):
		_favs.erase(k)
	else:
		_favs[k] = true
	(_rows[i]["tile"] as Control).queue_redraw()
	_refilter()


func _pick(i: int) -> void:
	var e: Dictionary = _rows[i]["e"]
	if String(e["why_not"]) == "":
		chosen.emit(e)


# ============================================================ keys and the controller

func _focus_tile(i: int) -> void:
	if _shown.is_empty():
		_search.grab_focus()
		return
	var b: Control = _shown[clampi(i, 0, _shown.size() - 1)]
	if b.has_focus():
		_scroll.ensure_control_visible(b)
	else:
		b.grab_focus()  # (follow_focus scrolls to it: asked for twice in a frame, it goes twice as far)


func _focused() -> int:
	return _shown.find(get_viewport().gui_get_focus_owner())


## A step on the grid: across the row (on into the next), up and down a column; up off the top row, the search box.
func _move(d: Vector2i) -> void:
	var i := _focused()
	if i < 0:
		if _search.has_focus() and d.y <= 0:
			return
		_focus_tile(0 if _search.has_focus() else maxi(_shown.find(_fitted()), 0))
		return
	var c := _grid.columns
	if d.x != 0:
		_focus_tile(clampi(i + d.x, 0, _shown.size() - 1))
	elif d.y < 0:
		if i < c:
			_search.grab_focus()
		else:
			_focus_tile(i - c)
	elif i + c < _shown.size() or i / c < (_shown.size() - 1) / c:
		_focus_tile(mini(i + c, _shown.size() - 1))  # (a short last row: its last tile)


func _fitted() -> Control:
	for t: Control in _shown:
		if bool(_row_of(t)["e"]["current"]):
			return t
	return null


func _press() -> void:
	var i := _focused()
	if i >= 0:
		_pick(int(_shown[i].get_meta("row")))


func _hold(d: Vector2i, stick := false) -> void:
	_dir = d
	_by_stick = stick
	if d != Vector2i.ZERO:
		_move(d)
		_rep = REPEAT.x
	set_process(d != Vector2i.ZERO)


func _let_go() -> void:
	_hold(Vector2i.ZERO)
	_stick = Vector2.ZERO


func _process(dt: float) -> void:
	_rep -= dt
	if _rep <= 0.0:
		_rep = REPEAT.y
		_move(_dir)


## The hints: the keys, or the controller's buttons while it's the one in use (PadInput.using: its names, Xbox / PlayStation /
## Switch).
func _hints() -> void:
	var pad := 1 if PadInput.using else 0
	if pad == _hint_pad:
		return
	_hint_pad = pad
	if pad == 1:
		var c := func(b: int) -> String: return PadInput.code_name(b)
		_hint.text = Lang.t("%s  fit      %s  favourite      %s / %s  filter      %s  search      %s  close") % [c.call(JOY_BUTTON_A),
			c.call(JOY_BUTTON_Y), c.call(JOY_BUTTON_LEFT_SHOULDER), c.call(JOY_BUTTON_RIGHT_SHOULDER), c.call(JOY_BUTTON_X), c.call(JOY_BUTTON_B)]
		_close.text = Lang.t("CLOSE  [%s]") % c.call(JOY_BUTTON_B)  # (a template: translated before the button's name goes in)
	else:
		_hint.text = "CLICK / ENTER  fit      STAR / F  favourite      TAB  filter      ARROWS  move      TYPE  search      ESC  close"
		_close.text = "CLOSE  [ESC]"


## Ahead of everything behind the window (LoadoutEditor's keys, PadInput's stand-in keys, Godot's own focus moves): this window's.
func _input(ev: InputEvent) -> void:
	if XinbaMake.board_open():
		return
	if not visible or not is_visible_in_tree():
		return
	if ev is InputEventJoypadButton:
		get_viewport().set_input_as_handled()
		_pad_button(ev as InputEventJoypadButton)
	elif ev is InputEventJoypadMotion and (ev as InputEventJoypadMotion).axis in [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y]:
		get_viewport().set_input_as_handled()  # (the right stick and the triggers go on: PadInput's cursor and its clicks)
		_pad_stick((ev as InputEventJoypadMotion).axis, (ev as InputEventJoypadMotion).axis_value)
	elif ev is InputEventKey and ev.pressed and _key(ev as InputEventKey):
		get_viewport().set_input_as_handled()


## The controller seen: its hints (PadInput would have said so, had it seen the button).
func _pad_used() -> void:
	if PadInput.me != null and not PadInput.using:
		PadInput._use(true)
	_hints()


func _pad_button(ev: InputEventJoypadButton) -> void:
	var b := ev.button_index
	if not ev.pressed:
		if DIRS.has(b) and _dir == DIRS[b] and not _by_stick:
			_hold(Vector2i.ZERO)
		return
	_pad_used()
	if DIRS.has(b):
		_hold(DIRS[b])
		return
	match b:
		JOY_BUTTON_A:
			if _focused() < 0:
				_focus_tile(maxi(_shown.find(_fitted()), 0))
			else:
				_press()
		JOY_BUTTON_B, JOY_BUTTON_START:
			if _search.has_focus() and b == JOY_BUTTON_B:
				_focus_tile(0)
			else:
				shut(true)
		JOY_BUTTON_Y:
			if _focused() >= 0:
				_toggle_fav(int(_shown[_focused()].get_meta("row")))
		JOY_BUTTON_X:
			if _search.has_focus():
				_focus_tile(0)
			else:
				_search.grab_focus()
		JOY_BUTTON_LEFT_SHOULDER:
			_step_tab(-1)
		JOY_BUTTON_RIGHT_SHOULDER:
			_step_tab(1)


func _pad_stick(axis: int, v: float) -> void:
	if axis == JOY_AXIS_LEFT_X:
		_stick.x = v
	else:
		_stick.y = v
	var a := _stick.abs()
	var d := Vector2i.ZERO
	if maxf(a.x, a.y) >= STICK.y:
		d = Vector2i(int(signf(_stick.x)), 0) if a.x > a.y else Vector2i(0, int(signf(_stick.y)))
	elif maxf(a.x, a.y) > STICK.x and _by_stick:
		d = _dir  # (on its way back: still held)
	if d != Vector2i.ZERO:
		_pad_used()
	if d != _dir and (_by_stick or d != Vector2i.ZERO):
		_hold(d, true)


## A key: true when it's this window's (nothing behind it sees it).
func _key(ev: InputEventKey) -> bool:
	if not ev.has_meta("pad") and PadInput.using and PadInput.me != null:
		PadInput._use(false)  # (the keyboard's again: as PadInput does when it sees a key)
	_hints()
	var k := ev.physical_keycode
	var typing := _search.has_focus()
	if KEY_DIRS.has(k):
		var d: Vector2i = KEY_DIRS[k]
		if typing and d.x != 0:
			return false  # (the caret)
		_move(d)
		return true
	if ev.echo:
		return not typing and k in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_F, KEY_TAB]
	match k:
		KEY_ESCAPE:
			shut(true)
			return true
		KEY_TAB:
			_step_tab(-1 if ev.shift_pressed else 1)
			return true
		KEY_ENTER, KEY_KP_ENTER:
			if typing:
				_focus_tile(0)
			else:
				_press()
			return true
	if typing:
		return false  # (the search box's letters)
	match k:
		KEY_SPACE:
			_press()
			return true
		KEY_F:
			if _focused() >= 0:
				_toggle_fav(int(_shown[_focused()].get_meta("row")))
			return true
	if ev.unicode >= 32 and not (ev.ctrl_pressed or ev.alt_pressed or ev.meta_pressed):  # (typing on the grid: into the search)
		_search.grab_focus()
		_search.insert_text_at_caret(String.chr(ev.unicode))
		_refilter()
		return true
	return k in [KEY_Q, KEY_E, KEY_R, KEY_B]  # (the hangar's own: not while this is open)
