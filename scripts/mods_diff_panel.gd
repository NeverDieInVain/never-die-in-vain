extends GfxOptions
## MODS DON'T MATCH (the Developer 2026-12-24): over the menu after a host turned this player away over their mods: each mod that
## keeps the two games apart, THEIRS and YOURS side by side, and what to do about it. The comparing: scripts/mods_diff.gd.
## With everything it takes already in the mods folder, one button ticks and unticks the player's own mods to match (asked
## first; it restarts the game). It never fetches a mod, and shows no address or link: those would be a stranger's.
## Their mods' names are a stranger's text: plain labels, cleaned and cut (ModsDiff.clean), never translated.
## Left / right pick a button, up / down scroll the list.

signal mods_requested  # OPEN MODS
signal restart_requested

const Diff := preload("res://scripts/mods_diff.gd")
const GREEN := Color(0.45, 1.0, 0.6)
const RED := Color(1.0, 0.45, 0.35)
const COLS := [270.0, 130.0, 150.0, 330.0]  # MOD, THEIRS, YOURS, WHAT TO DO
const GAP := 12
const LIST_H := 330.0  # the list's most, at 720 lines
## kind -> [THEIRS, YOURS, WHAT TO DO, colour]; %s: the version (or the place in the order)
const KINDS := {
	"get": ["%s", "Not installed", "Get this mod and turn it on.", RED],
	"broken": ["%s", "%s, can't load", "Your copy can't load. MODS says why.", RED],
	"version": ["%s", "%s", "Different version. Use the same one.", RED],
	"contents": ["%s", "%s, different", "Same version, different files. Use the same copy.", RED],
	"on": ["%s", "%s, off", "You have it. Turn it on.", AMBER],
	"off": ["Not on", "%s", "Turn it off.", AMBER],
	"restart": ["%s", "%s", "Restart the game to finish changing this.", AMBER],
	"order": ["%s", "%s", "Same mod, different place in the list.", AMBER],
}

var theirs := {}
var diff := {}
var plan := {}
var _scroll: ScrollContainer
var _list: VBoxContainer
var _todo: Label
var _switch: Button
var _mods: Button
var _sure := false  # SWITCH pressed: asking


func _build(col: VBoxContainer) -> void:
	var w: float = COLS[0] + COLS[1] + COLS[2] + COLS[3] + GAP * 3 + 14
	col.custom_minimum_size = Vector2(w, 0)
	col.add_child(_label("// MODS DON'T MATCH", 19, AMBER))
	col.add_child(_rule())
	col.add_child(_wrapped("You can't join this game yet. You both need the same mods that change the game's data.", 15, DIM, w))
	col.add_child(_line([["MOD", CYAN], ["THEIRS", CYAN], ["YOURS", CYAN], ["WHAT TO DO", CYAN]], 13))
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col.add_child(_scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 5)
	_scroll.add_child(_list)
	col.add_child(_rule())
	_todo = _wrapped("", 16, AMBER, w)
	_todo.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	col.add_child(_todo)
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 10)
	col.add_child(bar)
	_switch = _button("", 17)
	_switch.pressed.connect(_on_switch)
	_mods = _button("OPEN MODS", 17)
	_mods.pressed.connect(func():
		visible = false
		mods_requested.emit())
	_back = _button("CLOSE", 17)
	_back.pressed.connect(func():
		if _sure:
			_ask(false)
			_switch.grab_focus()
		else:
			close())
	for b: Button in [_switch, _mods, _back]:
		b.gui_input.connect(_scroll_keys.bind(b))
		bar.add_child(b)


## their: ModsDiff.clean()'s, from the host's refusal.
func open_with(their: Dictionary) -> void:
	theirs = their
	diff = Diff.against(theirs)
	show_diff(diff, Diff.plan(theirs), Diff.looks_only())


func show_diff(d: Dictionary, p: Dictionary, looks: Array) -> void:
	diff = d
	plan = p
	for c in _list.get_children():
		_list.remove_child(c)
		c.queue_free()
	for r: Dictionary in diff["rows"]:
		_list.add_child(_row_of(r))
	if int(diff["more"]) > 0:
		_note("They have %d more that this list has no room for.", [int(diff["more"])], AMBER)
	if not (diff["same"] as Array).is_empty() and not diff["rows"].any(func(r): return r["kind"] == "order"):
		_note("The same on both: %s", [", ".join(diff["same"])], Color(DIM, 0.6))
	if not looks.is_empty():
		_note("Looks and sounds only, so never a problem: %s", [", ".join(looks)], Color(DIM, 0.6))
	visible = true
	_ask(false)
	_scroll.scroll_vertical = 0
	(_switch if _switch.visible else _mods).grab_focus.call_deferred()
	var kinds := {}
	for r: Dictionary in diff["rows"]:
		kinds[r["kind"]] = int(kinds.get(r["kind"], 0)) + 1
	LogBatch.out("MODS don't match the host's: %s, %d the same%s" % [kinds, diff["same"].size(), ", mine can be switched to match" if not plan.is_empty() else ""])


## The one line under the list.
func advice() -> String:
	var rows: Array = diff["rows"]
	var of := func(kinds: Array) -> Array: return rows.filter(func(r): return r["kind"] in kinds)
	var get_: Array = of.call(["get", "version", "contents", "broken"])
	if int(diff["more"]) > 0:
		return Lang.t("Ask them for their whole list of mods, then match it in MODS and restart the game.")
	if not get_.is_empty():
		var nm := Diff.names(get_.map(func(r): return r["name"]))
		if get_.size() == rows.size() and not diff["order"]:
			return Lang.t("Ask them for their copy of %s. Turn it on in MODS and restart the game.") % nm
		return Lang.t("Ask them for their copy of %s. Then change the rest in MODS and restart the game.") % nm
	if rows.is_empty():
		return Lang.t("The mods look the same, but some of the game's data is still different. Check for game files changed by hand.")
	if of.call(["restart"]).size() == rows.size() and not diff["order"]:
		return Lang.t("Restart the game to finish changing your mods, then join again.")
	if not plan.is_empty():
		return Lang.t("You have everything you need. MATCH THEIR MODS changes it for you and restarts the game.")
	if of.call(["order"]).size() == rows.size():
		return Lang.t("Put your mods in their order with UP and DN in MODS, then restart the game.")
	return Lang.t("Change these in MODS, then restart the game and join again.")


func _ask(sure: bool) -> void:
	_sure = sure
	_switch.visible = not plan.is_empty() and not diff["rows"].is_empty()
	_switch.text = "CHANGE AND RESTART" if sure else "MATCH THEIR MODS"
	_mods.visible = not sure
	_back.text = "CANCEL" if sure else "CLOSE"
	if sure:
		var out := PackedStringArray()
		if not plan["on"].is_empty():
			out.append(Lang.t("Turn on: %s.") % Diff.names(plan["on"], 6))
		if not plan["off"].is_empty():
			out.append(Lang.t("Turn off: %s.") % Diff.names(plan["off"], 6))
		if diff["order"]:
			out.append(Lang.t("Use their order."))
		out.append(Lang.t("Your other mods stay as they are. The game closes and starts again. Go ahead?"))
		_todo.text = " ".join(out)
	else:
		_todo.text = advice()
	_todo.add_theme_color_override("font_color", AMBER)
	_link_bar()
	_layout.call_deferred()


func _on_switch() -> void:
	if not _sure:
		_ask(true)
		_back.grab_focus()  # (a second press in a hurry doesn't restart the game)
		return
	var why := Diff.apply(plan)
	if why != "":
		plan = {}
		_ask(false)
		_todo.text = Lang.t("Nothing was changed. The game refused a mod: %s") % why
		_todo.add_theme_color_override("font_color", RED)
		_mods.grab_focus()
		return
	LogBatch.out("MODS: switched to match the host's (%d on, %d off)" % [plan["on"].size(), plan["off"].size()])
	restart_requested.emit()


func refresh() -> void:
	pass  # (GfxOptions': the graphics rows)


# --- rows ---

func _row_of(r: Dictionary) -> Control:
	var k: Array = KINDS[r["kind"]]
	var fill := func(s: String, v: String) -> String: return Lang.t(s) % v if s.contains("%s") else Lang.t(s)
	var t: String = fill.call(k[0], r["theirs"]) if r["theirs"] != "" else Lang.t("Not on")
	var y: String = fill.call(k[1], r["yours"])
	return _line([[r["name"], Color(1.0, 0.93, 0.8)], [t, DIM], [y, DIM], [Lang.t(k[2]), k[3]]], 15, true)


func _line(cells: Array, sz: int, ours_done := false) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", GAP)
	for i in cells.size():
		var l := _wrapped(cells[i][0], sz, cells[i][1], COLS[i])
		if ours_done:  # (translated already, or a mod's own name)
			l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		h.add_child(l)
	return h


func _note(s: String, with: Array, c: Color) -> void:
	var l := _wrapped(Lang.t(s) % with, 13, c, COLS[0] + COLS[1] + COLS[2] + COLS[3] + GAP * 3)
	l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_list.add_child(l)


func _wrapped(t: String, sz: int, c: Color, w: float) -> Label:
	var l := _label(t, sz, c)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(w, 0)
	return l


# --- keys and place ---

func _link_bar() -> void:
	var on: Array = [_switch, _mods, _back].filter(func(b): return b.visible)
	for i in on.size():
		var b: Button = on[i]
		b.focus_neighbor_left = b.get_path_to(on[posmod(i - 1, on.size())])
		b.focus_neighbor_right = b.get_path_to(on[(i + 1) % on.size()])
		b.focus_previous = b.focus_neighbor_left
		b.focus_next = b.focus_neighbor_right
		b.focus_neighbor_top = b.get_path_to(b)
		b.focus_neighbor_bottom = b.get_path_to(b)


func _scroll_keys(e: InputEvent, b: Button) -> void:
	for dir in [["ui_up", -48], ["ui_down", 48], ["ui_page_up", -280], ["ui_page_down", 280]]:
		if e.is_action_pressed(dir[0], true):
			_scroll.scroll_vertical += dir[1]
			b.accept_event()


func _layout() -> void:
	if _list != null:
		_scroll.custom_minimum_size.y = minf(LIST_H, _list.get_combined_minimum_size().y)
	super()
