class_name KeyBindsPage
extends Control
## SETTINGS > CONTROLS: the page over the main menu (menu.gd) and the Esc menu's SETTINGS (pause_menu.gd),
## the menus' terminal style (as GfxOptions). Every action in KeyBinds.GROUPS with its PRIMARY and SECONDARY
## binding: click one (or Enter on it), then press the key or mouse button for it (the mouse's side buttons
## and the wheel too); Esc cancels. Right-click a binding: cleared. A key another action already uses asks:
## SWAP (that action takes this one's old key) / KEEP BOTH / CANCEL. DEFAULT per row, RESET ALL TO DEFAULTS.
## Along the top: PRESS ANY BUTTON TO SEE ITS NAME (the Developer 2026-11-11: "I have these two MB on my mouses
## side but im not sure which they register as"). Saved at once (KeyBinds.save: the settings file's [keys]).
##
## TEST: --keybinds-test=<dir> (the main menu; with --settings-file=...): drives the page with synthetic
## events, checks the InputMap, the file and a reload; shots in <dir>; prints KEYBINDS TEST: PASS / FAIL.

signal closed

const CYAN := Color(0.45, 0.85, 1.0)
const AMBER := Color(1.0, 0.68, 0.2)
const DIM := Color(0.62, 0.8, 0.9)
const RED := Color(1.0, 0.42, 0.32)
const LIGHT := Color(1.0, 0.93, 0.8)
const NAME_W := 300.0
const SLOT_W := 250.0

var rows := {}  # action -> [primary Button, secondary Button, DEFAULT Button]
var _panel: PanelContainer
var _scroll: ScrollContainer
var _tester: Label
var _sens: HSlider  # MOUSE SENSITIVITY, in percent (Game.mouse_sens)
var _sens_val: Label
var _status: Label
var _ask: HBoxContainer  # the conflict's SWAP / KEEP BOTH / CANCEL
var _back: Button
var _reset_all: Button
var cap_action := ""  # capturing: the action and slot waiting for a press
var cap_slot := -1
var _pending := {}  # a conflict being asked: {action, slot, code, others}


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS  # (the paused sortie's Esc menu)
	visible = false
	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.01, 0.02, 0.72)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	_panel = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.01, 0.03, 0.05, 0.96)
	sb.border_color = Color(CYAN, 0.5)
	sb.set_border_width_all(1)
	sb.border_width_left = 3
	sb.set_content_margin_all(16)
	_panel.add_theme_stylebox_override("panel", sb)
	add_child(_panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	_panel.add_child(col)
	col.add_child(_label("// CONTROLS", 15, AMBER))
	col.add_child(_rule())
	var tr := HBoxContainer.new()
	tr.add_theme_constant_override("separation", 12)
	tr.add_child(_label("PRESS ANY BUTTON TO SEE ITS NAME:", 15, DIM))
	_tester = _label("-", 17, AMBER)
	tr.add_child(_tester)
	col.add_child(tr)
	col.add_child(_mouse_row())
	var help := _label("Click a binding (or Enter on it), then press the key or mouse button for it: Esc cancels.  Right-click a binding: clear it.\nSaved as you go, on this PC only (multiplayer: your controls only).  Esc, F12 (screenshot) and Delete (bug report) are fixed.", 12, Color(DIM, 0.75))
	col.add_child(help)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	for h in [["ACTION", NAME_W], ["PRIMARY", SLOT_W], ["SECONDARY", SLOT_W]]:
		var l := _label(h[0], 12, Color(CYAN, 0.8))
		l.custom_minimum_size = Vector2(h[1], 0)
		head.add_child(l)
	col.add_child(head)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.follow_focus = true
	_scroll.custom_minimum_size = Vector2(NAME_W + SLOT_W * 2 + 110 + 40, 400)
	col.add_child(_scroll)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 2)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(list)
	for g in KeyBinds.GROUPS:
		var gl := _label(String(g[0]), 14, AMBER)
		list.add_child(_spacer(4))
		list.add_child(gl)
		for r in g[1]:
			list.add_child(_row(String(r[0]), String(r[1])))
	col.add_child(_rule())
	_status = _label("", 15, LIGHT)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.custom_minimum_size = Vector2(NAME_W + SLOT_W * 2 + 110, 22)
	col.add_child(_status)
	_ask = HBoxContainer.new()
	_ask.add_theme_constant_override("separation", 10)
	_ask.visible = false
	for b in [["SWAP", _ask_swap], ["KEEP BOTH", _ask_keep], ["CANCEL", _ask_cancel]]:
		var bt := _button(String(b[0]), 16)
		bt.pressed.connect(b[1])
		bt.custom_minimum_size = Vector2(150, 0)
		_ask.add_child(bt)
	col.add_child(_ask)
	var bot := HBoxContainer.new()
	bot.add_theme_constant_override("separation", 10)
	_reset_all = _button("RESET ALL TO DEFAULTS", 17)
	_reset_all.pressed.connect(func():
		_cancel_capture()
		KeyBinds.reset_all()
		_sens.value = 100.0
		refresh()
		_say("Every binding back to its default.", AMBER))
	bot.add_child(_reset_all)
	_back = _button("BACK", 17)
	_back.pressed.connect(close)
	_back.custom_minimum_size = Vector2(140, 0)
	bot.add_child(_back)
	col.add_child(bot)
	resized.connect(_layout)
	get_viewport().size_changed.connect(_layout)


## MOUSE SENSITIVITY: aiming, looking round and the free camera; saved as it's let go of (and on leaving the page).
func _mouse_row() -> HBoxContainer:
	var r := HBoxContainer.new()
	r.add_theme_constant_override("separation", 12)
	var l := _label("MOUSE SENSITIVITY", 17, DIM)
	l.custom_minimum_size = Vector2(NAME_W, 0)
	r.add_child(l)
	_sens = HSlider.new()
	_sens.min_value = Game.MOUSE_SENS_LO * 100.0
	_sens.max_value = Game.MOUSE_SENS_HI * 100.0
	_sens.step = 5.0
	_sens.scrollable = false
	_sens.custom_minimum_size = Vector2(SLOT_W + 90, 24)
	_sens.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_sens.value = Game.mouse_sens * 100.0
	r.add_child(_sens)
	_sens_val = _label("%d%%" % roundi(_sens.value), 17, AMBER)
	_sens_val.custom_minimum_size = Vector2(70, 0)
	r.add_child(_sens_val)
	_sens.value_changed.connect(func(v: float):
		Game.mouse_sens = v / 100.0
		_sens_val.text = "%d%%" % roundi(v))
	_sens.drag_ended.connect(func(_moved: bool): _save_sens())
	var d := _button("DEFAULT", 14)
	d.pressed.connect(func():
		_sens.value = 100.0
		_save_sens())
	r.add_child(d)
	return r


func _save_sens() -> void:
	Game.save_setting("controls", "mouse_sens", Game.mouse_sens)


func open() -> void:
	visible = true
	_sens.set_value_no_signal(Game.mouse_sens * 100.0)
	_sens_val.text = "%d%%" % roundi(Game.mouse_sens * 100.0)
	_cancel_capture()
	_ask_cancel()
	_tester.text = "-"
	refresh()
	_say("", LIGHT)
	_layout()
	(rows[KeyBinds.GROUPS[0][1][0][0]][0] as Button).grab_focus.call_deferred()
	LogBatch.out("KEYBINDS page open")


func close() -> void:
	if not visible:
		return
	_cancel_capture()
	_pending = {}
	_save_sens()
	visible = false
	closed.emit()


func refresh() -> void:
	for a in rows:
		var c: Array = KeyBinds.codes(a)
		for i in 2:
			var b: Button = rows[a][i]
			if a == cap_action and i == cap_slot:
				b.text = ">  PRESS A KEY  <"
				b.add_theme_color_override("font_color", AMBER)
			else:
				b.text = KeyBinds.code_name(int(c[i])) if i < c.size() else "-"
				b.add_theme_color_override("font_color", DIM if i < c.size() else Color(DIM, 0.4))
		(rows[a][2] as Button).disabled = KeyBinds.is_default(a)
		if c.size() > 2:  # (more than two: the rest shown on the secondary)
			(rows[a][1] as Button).text += "  +%d" % (c.size() - 2)


## Click / Enter on a binding: wait for the next press.
func begin_capture(action: String, slot: int) -> void:
	if not _pending.is_empty():
		return
	var c: Array = KeyBinds.codes(action)
	cap_action = action
	cap_slot = mini(slot, c.size())  # (an empty secondary with no primary: fills the primary)
	refresh()
	_say("%s: PRESS A KEY OR MOUSE BUTTON (ESC CANCELS)" % KeyBinds.action_name(action), AMBER)


func _cancel_capture() -> void:
	cap_action = ""
	cap_slot = -1
	if rows.size() > 0:
		refresh()


func _input(e: InputEvent) -> void:
	if not visible:
		return
	var press: bool = (e is InputEventKey and e.pressed and not e.echo) or (e is InputEventMouseButton and e.pressed)
	if not press:
		if cap_action != "" and (e is InputEventKey or e is InputEventMouseButton):
			get_viewport().set_input_as_handled()  # (a release while waiting: nothing behind acts on it)
		return
	var code := KeyBinds.code_of(e)
	if code == 0:
		return
	_show_tester(code)
	if cap_action == "":
		return
	get_viewport().set_input_as_handled()
	if code == KEY_ESCAPE:
		var a := cap_action
		_cancel_capture()
		_say("%s: unchanged." % KeyBinds.action_name(a), DIM)
		_refocus(a, 0)
		return
	if (code & ~KeyBinds.FLAGS) in KeyBinds.RESERVED and not (code & KeyBinds.MOUSE):
		_say("%s is fixed (Esc menus, F12 screenshot, Delete bug report): press another." % KeyBinds.code_name(code), RED)
		return
	captured(code)


## The press for the waiting binding (tests call it through _input with synthetic events).
func captured(code: int) -> void:
	var a := cap_action
	var slot := cap_slot
	_cancel_capture()
	var others := KeyBinds.conflicts(code, a)
	if others.is_empty():
		KeyBinds.set_slot(a, slot, code)
		refresh()
		_say("%s: %s" % [KeyBinds.action_name(a), KeyBinds.label(a)], CYAN)
		_refocus(a, slot)
		LogBatch.out("KEYBINDS %s slot %d = %s" % [a, slot, KeyBinds.code_name(code)])
		return
	var names: Array = []
	for o in others:
		names.append(KeyBinds.action_name(o))
	_pending = {"action": a, "slot": slot, "code": code, "others": others}
	_say("%s is already %s.  SWAP (%s takes %s's old key), KEEP BOTH, or CANCEL?" % [KeyBinds.code_name(code), " and ".join(names),
		" and ".join(names), KeyBinds.action_name(a)], AMBER)
	_ask.visible = true
	(_ask.get_child(0) as Button).grab_focus.call_deferred()


func _ask_swap() -> void:
	if _pending.is_empty():
		return
	var a := String(_pending["action"])
	var slot := int(_pending["slot"])
	var code := int(_pending["code"])
	var c: Array = KeyBinds.codes(a)
	var old := int(c[slot]) if slot < c.size() else 0
	for o in _pending["others"]:
		KeyBinds.replace_code(String(o), code, old)
	KeyBinds.set_slot(a, slot, code)
	var msg := "%s: %s.  " % [KeyBinds.action_name(a), KeyBinds.code_name(code)]
	for o in _pending["others"]:
		msg += "%s: %s.  " % [KeyBinds.action_name(String(o)), KeyBinds.label(String(o))]
	_end_ask(a, slot, msg)


func _ask_keep() -> void:
	if _pending.is_empty():
		return
	var a := String(_pending["action"])
	var slot := int(_pending["slot"])
	KeyBinds.set_slot(a, slot, int(_pending["code"]))
	_end_ask(a, slot, "%s: %s (shared with %s)." % [KeyBinds.action_name(a), KeyBinds.code_name(int(_pending["code"])),
		", ".join((_pending["others"] as Array).map(func(o): return KeyBinds.action_name(String(o))))])


func _ask_cancel() -> void:
	if _pending.is_empty():
		_ask.visible = false
		return
	var a := String(_pending["action"])
	var slot := int(_pending["slot"])
	_end_ask(a, slot, "%s: unchanged." % KeyBinds.action_name(a))


func _end_ask(a: String, slot: int, msg: String) -> void:
	_pending = {}
	_ask.visible = false
	refresh()
	_say(msg, CYAN)
	_refocus(a, slot)
	LogBatch.out("KEYBINDS " + msg)


func _refocus(a: String, slot: int) -> void:
	if rows.has(a):
		(rows[a][clampi(slot, 0, 1)] as Button).grab_focus.call_deferred()


func _show_tester(code: int) -> void:
	var on: Array = KeyBinds.actions_for(code)
	var t := KeyBinds.code_name(code)
	if not on.is_empty():
		t += "   (%s)" % ", ".join(on.map(func(o): return KeyBinds.action_name(String(o))))
	else:
		t += "   (not bound)"
	_tester.text = t


func _say(t: String, c: Color) -> void:
	_status.text = t
	_status.add_theme_color_override("font_color", c)


func _unhandled_input(e: InputEvent) -> void:
	if visible and e.is_action_pressed("ui_cancel") and cap_action == "":
		get_viewport().set_input_as_handled()
		if not _pending.is_empty():
			_ask_cancel()
		else:
			close()


## Sized off the window like the main menu (720 lines = 1:1), centred.
func _layout() -> void:
	if _panel == null or not is_inside_tree():
		return
	var area := get_viewport_rect().size
	var k := clampf(area.y / 720.0, 0.6, 3.0)
	_panel.reset_size()
	k = clampf(minf(k, minf(area.x * 0.96 / maxf(_panel.size.x, 1.0), area.y * 0.96 / maxf(_panel.size.y, 1.0))), 0.3, 3.0)
	UiFrame.sharp(_panel, k)
	_panel.position = ((area - _panel.size * k) * 0.5).floor()


# --- widgets (the menus' terminal style) ---

func _row(action: String, text: String) -> Control:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	var n := _label(text, 15, LIGHT)
	n.custom_minimum_size = Vector2(NAME_W, 0)
	n.clip_text = true
	h.add_child(n)
	var bs: Array = []
	for i in 2:
		var b := _button("", 15)
		b.custom_minimum_size = Vector2(SLOT_W, 0)
		b.clip_text = true
		b.button_mask = MOUSE_BUTTON_MASK_LEFT
		b.pressed.connect(begin_capture.bind(action, i))
		b.gui_input.connect(func(e: InputEvent):
			if cap_action == "" and _pending.is_empty() and e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_RIGHT:
				b.accept_event()
				if i < KeyBinds.codes(action).size():
					KeyBinds.clear_slot(action, i)
					refresh()
					_say("%s: %s" % [KeyBinds.action_name(action), KeyBinds.label(action)], CYAN))
		h.add_child(b)
		bs.append(b)
	var d := _button("DEFAULT", 13)
	d.custom_minimum_size = Vector2(100, 0)
	d.pressed.connect(func():
		_cancel_capture()
		KeyBinds.reset(action)
		refresh()
		_say("%s: back to %s" % [KeyBinds.action_name(action), KeyBinds.label(action)], CYAN)
		_refocus(action, 0))
	h.add_child(d)
	bs.append(d)
	rows[action] = bs
	return h


func _label(t: String, sz: int, c: Color) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_override("font", Game.font)
	l.add_theme_font_size_override("font_size", sz)
	l.add_theme_color_override("font_color", c)
	return l


func _rule() -> ColorRect:
	var r := ColorRect.new()
	r.color = Color(CYAN, 0.45)
	r.custom_minimum_size = Vector2(0, 1)
	return r


func _spacer(h: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, h)
	return c


func _button(t: String, font: int) -> Button:
	var b := Button.new()
	b.text = t
	b.add_theme_font_override("font", Game.font)
	b.add_theme_font_size_override("font_size", font)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.focus_mode = Control.FOCUS_ALL
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0, 0, 0, 0)
	normal.border_color = Color(CYAN, 0.22)
	normal.border_width_left = 2
	normal.content_margin_left = 12
	normal.content_margin_right = 8
	normal.content_margin_top = 2
	normal.content_margin_bottom = 2
	var lit := normal.duplicate()
	lit.bg_color = Color(CYAN, 0.13)
	lit.border_color = AMBER
	lit.border_width_left = 4
	var down := lit.duplicate()
	down.bg_color = Color(AMBER, 0.25)
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", lit)
	b.add_theme_stylebox_override("focus", lit)
	b.add_theme_stylebox_override("pressed", down)
	b.add_theme_stylebox_override("hover_pressed", down)
	b.add_theme_stylebox_override("disabled", normal)
	b.add_theme_color_override("font_color", DIM)
	b.add_theme_color_override("font_hover_color", LIGHT)
	b.add_theme_color_override("font_focus_color", LIGHT)
	b.add_theme_color_override("font_pressed_color", AMBER)
	b.add_theme_color_override("font_hover_pressed_color", AMBER)
	b.add_theme_color_override("font_disabled_color", Color(DIM, 0.3))
	b.mouse_entered.connect(func(): if not b.disabled: b.grab_focus())
	return b


# --- test ---

static func _mb(b: MouseButton, down := true) -> InputEventMouseButton:
	var e := InputEventMouseButton.new()
	e.button_index = b
	e.pressed = down
	return e


static func _kev(k: Key, down := true) -> InputEventKey:
	var e := InputEventKey.new()
	e.keycode = k
	e.physical_keycode = k
	e.pressed = down
	return e


func _feed(e: InputEvent) -> void:
	Input.parse_input_event(e)
	await get_tree().process_frame
	await get_tree().process_frame


func _shot(dir: String, n: String) -> void:
	if DisplayServer.get_name() == "headless":
		print("KEYBINDS shot %s skipped (headless)" % n)
		return
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(dir)
	get_viewport().get_texture().get_image().save_png(dir.path_join("keybinds_%s.png" % n))
	print("KEYBINDS shot " + dir.path_join("keybinds_%s.png" % n))


## --keybinds-test=<dir>: the page driven with synthetic presses, the InputMap, the file and a reload checked.
func run_test(dir: String) -> void:
	var fails: Array = []
	var cfg_path := String(Game._settings_file)
	if not cfg_path.contains("test"):
		print("KEYBINDS TEST: FAIL (not a test settings file: %s)" % cfg_path)
		get_tree().quit()
		return
	KeyBinds.reset_all()
	KeyBinds.clear_slot("rack_fire", 0)  # (M5 is the rack salvo's by default since 2026-12-21: freed, so the M5 captures below take a free button)
	open()
	await get_tree().create_timer(0.5).timeout
	await _shot(dir, "page")
	# MOUSE SENSITIVITY: the slider sets it, leaving the page saves it, opening it shows it, DEFAULT and RESET ALL put it back
	_sens.value = 50.0
	close()
	var saved := float(Game.get_setting("controls", "mouse_sens", 1.0))
	open()
	if not is_equal_approx(Game.mouse_sens, 0.5) or not is_equal_approx(saved, 0.5) or _sens_val.text != "50%":
		fails.append("mouse sensitivity at 50%%: %s, saved %s, shown %s" % [Game.mouse_sens, saved, _sens_val.text])
	await _shot(dir, "mouse50")
	_reset_all.pressed.emit()
	KeyBinds.clear_slot("rack_fire", 0)  # (as above)
	if not is_equal_approx(Game.mouse_sens, 1.0):
		fails.append("RESET ALL left the mouse at %s" % Game.mouse_sens)
	# the tester: the side buttons by name
	await _feed(_mb(MOUSE_BUTTON_XBUTTON1))
	await _feed(_mb(MOUSE_BUTTON_XBUTTON1, false))
	if not _tester.text.begins_with("MOUSE 4 (SIDE BACK)") or not _tester.text.contains("HARD DASH"):
		fails.append("tester after XBUTTON1: '%s'" % _tester.text)
	await _feed(_mb(MOUSE_BUTTON_XBUTTON2))
	await _feed(_mb(MOUSE_BUTTON_XBUTTON2, false))
	if not _tester.text.begins_with("MOUSE 5 (SIDE FORWARD)"):
		fails.append("tester after XBUTTON2: '%s'" % _tester.text)
	print("KEYBINDS tester: " + _tester.text)
	await _shot(dir, "tester")
	# capture: CHAFF's primary from the mouse's side button M5 (clicked as a player would: the button's own press)
	(rows["chaff"][0] as Button).grab_focus()
	(rows["chaff"][0] as Button).pressed.emit()
	await get_tree().process_frame
	if cap_action != "chaff" or not _status.text.contains("PRESS A KEY OR MOUSE BUTTON (ESC CANCELS)"):
		fails.append("capture didn't start: '%s'" % _status.text)
	await _shot(dir, "capture")
	await _feed(_mb(MOUSE_BUTTON_XBUTTON2))
	await _feed(_mb(MOUSE_BUTTON_XBUTTON2, false))
	if KeyBinds.codes("chaff") != [KeyBinds.MOUSE | MOUSE_BUTTON_XBUTTON2]:
		fails.append("chaff after M5: %s" % KeyBinds.label("chaff"))
	if not _mb(MOUSE_BUTTON_XBUTTON2).is_action_pressed("chaff") or _kev(KEY_Y).is_action_pressed("chaff"):
		fails.append("InputMap: M5 isn't chaff (or Y still is)")
	# Esc cancels a capture
	(rows["zoom"][0] as Button).pressed.emit()
	await _feed(_kev(KEY_ESCAPE))
	await _feed(_kev(KEY_ESCAPE, false))
	if cap_action != "" or KeyBinds.codes("zoom") != [KEY_Z] or not visible:
		fails.append("Esc during a capture: cap '%s', zoom %s, page %s" % [cap_action, KeyBinds.label("zoom"), visible])
	# a conflict: CLIMB / JUMP on K (the self-destruct's): SWAP
	(rows["jump"][0] as Button).pressed.emit()
	await _feed(_kev(KEY_K))
	await _feed(_kev(KEY_K, false))
	if _pending.is_empty() or not _status.text.contains("SELF-DESTRUCT"):
		fails.append("no conflict asked for K: '%s'" % _status.text)
	await _shot(dir, "conflict")
	_ask_swap()
	await get_tree().process_frame
	if KeyBinds.codes("jump") != [KEY_K] or KeyBinds.codes("self_destruct") != [KEY_SPACE]:
		fails.append("swap: jump %s, self-destruct %s" % [KeyBinds.label("jump"), KeyBinds.label("self_destruct")])
	# a secondary: HARD DASH's (M4) to the M5 the chaff has: KEEP BOTH
	(rows["dodge"][1] as Button).pressed.emit()
	await _feed(_mb(MOUSE_BUTTON_XBUTTON2))
	await _feed(_mb(MOUSE_BUTTON_XBUTTON2, false))
	_ask_keep()
	await get_tree().process_frame
	if KeyBinds.codes("dodge") != [KEY_ALT | KeyBinds.LEFT, KeyBinds.MOUSE | MOUSE_BUTTON_XBUTTON2]:
		fails.append("dodge secondary: %s" % KeyBinds.label("dodge"))
	await _shot(dir, "after")
	# the file, then a reload as the next start would do it
	var cf := ConfigFile.new()
	cf.load(cfg_path)
	print("KEYBINDS file [keys]: %s" % (", ".join(cf.get_section_keys("keys")) if cf.has_section("keys") else "none"))
	if not cf.has_section("keys") or Array(cf.get_value("keys", "jump", [])) != [KEY_K]:
		fails.append("not saved: jump = %s" % [cf.get_value("keys", "jump", "none")])
	KeyBinds.reset_all.call()  # (the InputMap to its defaults behind the file's back...)
	cf.save(cfg_path)  # (...and the file as it was)
	KeyBinds.reload_saved()
	if KeyBinds.codes("jump") != [KEY_K] or KeyBinds.codes("chaff") != [KeyBinds.MOUSE | MOUSE_BUTTON_XBUTTON2] or KeyBinds.codes("self_destruct") != [KEY_SPACE]:
		fails.append("reload: jump %s, chaff %s, self-destruct %s" % [KeyBinds.label("jump"), KeyBinds.label("chaff"), KeyBinds.label("self_destruct")])
	print("KEYBINDS after reload: jump=%s chaff=%s self_destruct=%s dodge=%s  F1: %s" % [KeyBinds.label("jump"), KeyBinds.label("chaff"),
		KeyBinds.label("self_destruct"), KeyBinds.label("dodge"), KeyBinds.rebound_summary()])
	# DEFAULT on one row, then RESET ALL
	(rows["chaff"][2] as Button).pressed.emit()
	if KeyBinds.codes("chaff") != [KEY_Y]:
		fails.append("chaff DEFAULT: %s" % KeyBinds.label("chaff"))
	_reset_all.pressed.emit()
	cf = ConfigFile.new()
	cf.load(cfg_path)
	if KeyBinds.codes("jump") != [KEY_SPACE] or cf.has_section("keys"):
		fails.append("RESET ALL: jump %s, [keys] left in the file: %s" % [KeyBinds.label("jump"), cf.has_section("keys")])
	close()
	print("KEYBINDS TEST: %s" % ("PASS" if fails.is_empty() else "FAIL " + "; ".join(fails)))
	get_tree().quit()
