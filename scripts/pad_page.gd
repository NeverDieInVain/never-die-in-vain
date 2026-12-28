class_name PadPage
extends GfxOptions
## SETTINGS > CONTROLLER > BUTTONS: which button does what (PadInput.binds), over the main menu and the Esc menu. Pick a row (A on
## the controller, Enter or a click), then press the button for it; START (or Esc) leaves it as it was. An action a button already
## had takes the old button of this one, so nothing is ever lost by it. CLEAR: on no button (the quick menu still has most of them).
## Along the top: the controller that's plugged in, and the last button pressed with what it does.
##
## TEST: --menu-test=<dir>:pad --settings-file=<name> (the main menu): run_test below.

const NAME_W := 330.0
const SLOT_W := 210.0

var acts := {}  # action -> [its button, CLEAR]
var _last: Label
var _status: Label
var _cap := ""


func _build(col: VBoxContainer) -> void:
	col.add_child(_label("// CONTROLLER BUTTONS", 15, AMBER))
	col.add_child(_rule())
	_last = _label("", 15, DIM)
	col.add_child(_last)
	col.add_child(_label("Pick a row, then press the button for it. START leaves it as it was. The sticks are set: one moves, one aims.", 13, Color(DIM, 0.8)))
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	scroll.custom_minimum_size = Vector2(NAME_W + SLOT_W + 130, 420)
	col.add_child(scroll)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 2)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	_add(list, PadInput.QUICK)
	var can := PadInput.actions()
	for g in KeyBinds.GROUPS:
		list.add_child(_spacer(4))
		list.add_child(_label(String(g[0]), 14, AMBER))
		for r in g[1]:
			if r[0] in can:
				_add(list, r[0])
	col.add_child(_rule())
	_status = _label("", 15, Color(1.0, 0.93, 0.8))
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.custom_minimum_size = Vector2(NAME_W + SLOT_W + 130, 40)
	col.add_child(_status)
	var bot := HBoxContainer.new()
	bot.add_theme_constant_override("separation", 10)
	var reset := _button("ALL BACK TO DEFAULT", 17)
	reset.pressed.connect(func():
		PadInput.reset_all()
		refresh()
		_status.text = "Every button back to its default.")
	bot.add_child(reset)
	_back = _button("BACK", 17)
	_back.pressed.connect(close)
	_back.custom_minimum_size = Vector2(140, 0)
	bot.add_child(_back)
	col.add_child(bot)


func _add(list: VBoxContainer, a: String) -> void:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	var n := _label(PadInput.action_name(a), 15, Color(1.0, 0.93, 0.8))
	n.custom_minimum_size = Vector2(NAME_W, 0)
	n.clip_text = true
	h.add_child(n)
	var b := _button("", 15)
	b.custom_minimum_size = Vector2(SLOT_W, 0)
	b.pressed.connect(_ask.bind(a))
	h.add_child(b)
	var c := _button("CLEAR", 13)
	c.custom_minimum_size = Vector2(90, 0)
	c.pressed.connect(func():
		PadInput.unbind(a)
		refresh()
		_status.text = "%s: on no button.%s" % [PadInput.action_name(a), "  It's in the quick menu." if QuickMenu.has(a) else ""])
	h.add_child(c)
	list.add_child(h)
	acts[a] = [b, c]


func open() -> void:
	visible = true
	_status.text = ""
	_show_last(-1)
	if PadInput.me != null and not PadInput.me.pressed.is_connected(_show_last):
		PadInput.me.pressed.connect(_show_last)
	refresh()
	_layout()
	(acts[PadInput.QUICK][0] as Button).grab_focus.call_deferred()


func close() -> void:
	_done_asking()
	super()


func refresh() -> void:
	for a in acts:
		var b: Button = acts[a][0]
		var c := PadInput.code_of(a)
		b.text = ">  PRESS A BUTTON  <" if a == _cap else PadInput.code_name(c)
		b.add_theme_color_override("font_color", AMBER if a == _cap else (DIM if c >= 0 else Color(DIM, 0.4)))


func _show_last(code: int) -> void:
	var n := PadInput.pad_name()
	var t := "CONTROLLER: " + (n.to_upper() if n != "" else "NONE PLUGGED IN")
	if code >= 0:
		var a := PadInput.action_on(code)
		t += "      LAST BUTTON: %s%s" % [PadInput.code_name(code), "  (%s)" % PadInput.action_name(a) if a != "" else ""]
	_last.text = t


func _ask(a: String) -> void:
	_cap = a
	PadInput.me.capture = _got
	_status.text = "%s: press a button on the controller  (START or Esc: leave it)" % PadInput.action_name(a)
	refresh()


func _done_asking() -> void:
	_cap = ""
	if PadInput.me != null:
		PadInput.me.capture = Callable()
	refresh()


func _got(code: int) -> void:
	var a := _cap
	_done_asking()
	if code == PadInput.MENU:
		_status.text = "%s: unchanged." % PadInput.action_name(a)
		return
	var other := PadInput.bind(a, code)
	refresh()
	_status.text = "%s: %s." % [PadInput.action_name(a), PadInput.code_name(code)]
	if other != "":
		var now := PadInput.code_of(other)
		_status.text += "   %s: %s." % [PadInput.action_name(other), PadInput.code_name(now) if now >= 0 else "on no button now"]


func _unhandled_input(e: InputEvent) -> void:
	if visible and _cap != "" and e.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_got(PadInput.MENU)
		return
	super(e)


# --- test ---

## --menu-test=<dir>:pad --settings-file=<name>: made-up controller presses: the D-pad and A walk the menu, a button captured and
## swapped, START leaves one alone, the file read back, CLEAR and ALL BACK TO DEFAULT, B out to the settings. Shots <dir>/pad_*.png
## (windowed). Prints PAD PAGE TEST: PASS / FAIL.
func run_test(menu: Control, dir: String) -> void:
	var fails: Array = []
	var pad := PadInput.me
	if not Game._settings_file.contains("test_settings_"):
		print("PAD PAGE TEST: FAIL (needs --settings-file=<name>: never the real settings)")
		return
	PadInput.reset_all()
	var wait := func(s: float): await get_tree().create_timer(s).timeout
	menu._show_page("settings")
	await wait.call(0.5)
	var f0 := get_viewport().gui_get_focus_owner()
	await pad._tap_test(JOY_BUTTON_DPAD_DOWN)
	if get_viewport().gui_get_focus_owner() == f0:
		fails.append("the D-pad doesn't walk the menu")
	menu.settings_page.open_page("pad")
	await wait.call(0.4)
	await pad._shot(dir, "settings")
	var s0 := PadInput.speed
	await pad._tap_test(JOY_BUTTON_DPAD_DOWN)
	await pad._tap_test(JOY_BUTTON_DPAD_RIGHT)
	if PadInput.speed != s0 + 1:
		fails.append("the D-pad doesn't step AIM SPEED: %d" % PadInput.speed)
	(menu.settings_page.rows["pad_buttons"] as Button).grab_focus()
	await pad._tap_test(JOY_BUTTON_A)
	await wait.call(0.4)
	if not visible:
		fails.append("A on BUTTONS didn't open the page")
		open()
		await wait.call(0.3)
	await pad._shot(dir, "buttons")
	# BOOST to the left trigger: FIRE LEFT takes RB
	(acts["boost"][0] as Button).grab_focus()
	await pad._tap_test(JOY_BUTTON_A)
	if _cap != "boost":
		fails.append("A on a row doesn't ask for the button")
	await pad._shot(dir, "asking")
	await pad._tap_test(PadInput.AXIS + JOY_AXIS_TRIGGER_LEFT)
	if PadInput.code_of("boost") != PadInput.AXIS + JOY_AXIS_TRIGGER_LEFT or PadInput.code_of("fire_l") != JOY_BUTTON_RIGHT_SHOULDER:
		fails.append("swap: boost %s, fire left %s" % [PadInput.short("boost"), PadInput.short("fire_l")])
	await pad._shot(dir, "swapped")
	# START leaves it; Esc on the keyboard too
	(acts["zoom"][0] as Button).grab_focus()
	await pad._tap_test(JOY_BUTTON_A)
	await pad._tap_test(PadInput.MENU)
	if _cap != "" or PadInput.code_of("zoom") != JOY_BUTTON_RIGHT_STICK or not visible:
		fails.append("START while asking: asking '%s', zoom %s, page %s" % [_cap, PadInput.short("zoom"), visible])
	_ask("zoom")
	PadInput.key(KEY_ESCAPE, true)
	PadInput.key(KEY_ESCAPE, false)
	await wait.call(0.2)
	if _cap != "" or not visible:
		fails.append("Esc while asking: asking '%s', page %s" % [_cap, visible])
	PadInput.load_settings()
	if PadInput.code_of("boost") != PadInput.AXIS + JOY_AXIS_TRIGGER_LEFT or PadInput.speed != s0 + 1:
		fails.append("not saved: boost %s, speed %d" % [PadInput.short("boost"), PadInput.speed])
	(acts["chaff"][1] as Button).pressed.emit()
	PadInput.load_settings()
	if PadInput.code_of("chaff") != -1:
		fails.append("CLEAR wasn't saved")
	PadInput.reset_all()
	PadInput.load_settings()
	if PadInput.binds != PadInput.DEFAULTS:
		fails.append("ALL BACK TO DEFAULT: %s" % PadInput.binds)
	await pad._tap_test(JOY_BUTTON_B)
	if visible or not menu.settings_page.visible:
		fails.append("B: buttons page %s, settings page %s" % [visible, menu.settings_page.visible])
	await pad._tap_test(JOY_BUTTON_B)
	if menu.settings_page.visible:
		fails.append("B again didn't shut the CONTROLLER page")
	print("PAD PAGE TEST: %s %s" % ["PASS" if fails.is_empty() else "FAIL", str(fails)])
