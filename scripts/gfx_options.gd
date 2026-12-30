class_name GfxOptions
extends Control
## SETTINGS > GRAPHICS: the page over the main menu (menu.gd) and the Esc menu's
## SETTINGS (pause_menu.gd), the menus' terminal style. A PRESET row (LOW / RETRO / SHARP / NATIVE,
## CUSTOM once anything is changed) over two columns: QUALITY (the knobs a preset sets) and DISPLAY
## (vsync, FPS cap, window, FOV, FPS counter: the presets leave them alone). The focused row's
## one-line hint (what it costs, whether it waits for the next mission) sits along the bottom.
## Every row: Enter / click steps it on, left / right (or right-click, or a click on its "<") step either way; up / down
## walk the rows (one chain: preset, quality, display, BACK); Esc / BACK closes. Everything is
## Game.set_gfx / Game.next_quality: saved at once, applied live (main.gd _apply_quality).
## The camera, HUD and cockpit options of the same table are on SETTINGS > CAMERA and GAMEPLAY (SettingsRows.PAGES, SettingsPage: this
## page's frame and rows with its own list); 36 MM CASINGS and TSF TEXTURES are on SETTINGS > AESTHETICS.

signal closed
signal autoconfig_requested  # AUTO-CONFIGURE GRAPHICS (the main menu's page only: with_autoconfig)

const CYAN := Color(0.45, 0.85, 1.0)
const AMBER := Color(1.0, 0.68, 0.2)
const DIM := Color(0.62, 0.8, 0.9)
const COL_W := 420.0

var presets := {}  # preset -> its Button in the PRESET row's list
var rows := {}  # key ("preset" too) -> Button
var _values := {}  # key -> the value Label on its row
var _back_click := false  # the click being let go is on the row's "<"
var _panel: PanelContainer
var _hint: Label
var _back: Button
var _chain: Array[Button] = []
var _full_chain: Array[Button] = []
var _heads: Array[Control] = []
## The main menu sets it: an AUTO-CONFIGURE GRAPHICS button over BACK (never in a sortie's Esc menu: it flies a test).
var with_autoconfig := false
## STYLE OPTIONS SIMPLE: the LOOK & STYLE rows shown (the rest only in ADVANCED). The performance and display rows always show.
## The QUALITY rows that spend CPU, not GPU: under their own heading, CPU PERFORMANCE (they sit together in Game.GFX_ORDER).
## A new CPU option goes here and next to these in GFX_ORDER.
const CPU_ROWS := ["cpufx", "tsfanim", "treehits"]
const SIMPLE_ROWS := ["look", "gfxmenu"]  # (of LOOK & STYLE: the rest of it only in ADVANCED)
const DISPLAY_ROWS := ["window", "vsync", "fps_cap", "fps", "renderer"]  # ("renderer": the release branch's DIRECTX 12 / VULKAN row)
const GPU_SIDE := ["streettrees", "armymodels", "mblur", "smear", "speedfx"]  # (the models with a light version; the rest from HUD & CAMERA, the Developer 2026-12-15: "move motion blur, smear and speed fx to graphics too"; display options by their table, GPU ones by their cost)
const CPU_SIDE := ["renderthread"]  # (a display option by its table, a CPU one by what it does: with the CPU rows)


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
	_build(col)
	resized.connect(_layout)
	get_viewport().size_changed.connect(_layout)
	Game.quality_changed.connect(refresh)  # (F6, or the other menu)


## The page's own contents (SettingsPage has its own).
func _build(col: VBoxContainer) -> void:
	col.add_child(_label("// GRAPHICS", 15, AMBER))
	col.add_child(_rule())
	var pr := _row("preset", "PRESET", 19)
	_preset_list(pr)
	col.add_child(pr)
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 22)
	col.add_child(cols)
	var left := VBoxContainer.new()
	var right := VBoxContainer.new()
	for v in [left, right]:
		v.add_theme_constant_override("separation", 2)
		v.custom_minimum_size = Vector2(COL_W, 0)
		cols.add_child(v)
	# THE LAYOUT (the Developer 2026-12-15: "re-organise the menu, so its easy to find anything that will affect GPU / CPU
	# performance, people didnt even know there was an advanced setting"): the left column is PERFORMANCE, GPU then CPU,
	# every row always shown; the right is DISPLAY, then LOOK & STYLE, whose extra layers are the only rows STYLE OPTIONS
	# SIMPLE puts away.
	left.add_child(_label("PERFORMANCE: GPU  (set by the preset)", 12, Color(CYAN, 0.8)))
	right.add_child(_label("DISPLAY  (the presets leave these)", 12, Color(CYAN, 0.8)))
	_chain = [pr]
	var shown: Array = Game.GFX_ORDER.filter(func(k): return not SettingsRows.on_a_page(k))
	if OS.get_name() != "Windows":  # (Linux: Vulkan only; RENDER THREAD stays, the patched Linux template has the render-thread fixes)
		shown = shown.filter(func(k): return k != "renderer")
	var l_keys: Array = shown.filter(func(k): return not Game.GFX[k].get("display", false) and not k in CPU_ROWS) + GPU_SIDE + CPU_ROWS + CPU_SIDE
	var d_keys: Array = DISPLAY_ROWS.filter(func(k): return k in shown)
	var s_keys: Array = shown.filter(func(k): return Game.GFX[k].get("display", false) and not k in DISPLAY_ROWS and not k in CPU_SIDE and not k in GPU_SIDE) + SettingsRows.EXTRA_GFX
	for k in l_keys:
		if k == GPU_SIDE[0]:
			left.add_child(_spacer(6))
			left.add_child(_label("GPU: MODELS AND MOTION  (the presets leave these)", 12, Color(CYAN, 0.8)))
		if k == CPU_ROWS[0]:
			left.add_child(_spacer(6))
			left.add_child(_label("PERFORMANCE: CPU  (looks only, except tree destruction)", 12, Color(CYAN, 0.8)))
		left.add_child(_row(k, String(Game.GFX[k]["label"]), 16))
	for k in d_keys:
		right.add_child(_row(k, String(Game.GFX[k]["label"]), 16))
	right.add_child(_spacer(6))
	right.add_child(_label("LOOK & STYLE", 12, Color(CYAN, 0.8)))
	for k in s_keys:
		right.add_child(_row(k, String(Game.GFX[k]["label"]) if Game.GFX.has(k) else String(SettingsRows.row(k)["label"]), 16))
	for k in l_keys + d_keys + s_keys:  # (the chain: the left column, then the right)
		_chain.append(rows[k])
	left.add_child(_spacer(10))  # (the keys under the shorter QUALITY column: the DISPLAY one is the long one)
	var keys := _label("Left / right: change    Enter / click: next    Right-click or \"<\": back one\nEsc: close    In a sortie, F6: next preset, Shift+F6: back one\nSaved as you go. Multiplayer: your machine only.", 12, Color(DIM, 0.7))
	keys.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	keys.custom_minimum_size = Vector2(COL_W - 10.0, 0)
	left.add_child(keys)
	col.add_child(_rule())
	_hint = _label("", 13, Color(1.0, 0.93, 0.8))
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint.custom_minimum_size = Vector2(COL_W * 2.0 + 22.0, 70)  # (the longest, four lines: the page never grows under the pointer)
	col.add_child(_hint)
	if with_autoconfig:
		var ac := _button("AUTO-CONFIGURE (A 4 MINUTE TEST FLIGHT)", 18)
		ac.pressed.connect(func(): autoconfig_requested.emit())
		ac.focus_entered.connect(func(): _hint.text = "AUTO-CONFIGURE GRAPHICS: a short test flight measures this PC, then picks the best settings for a steady frame rate. Nothing is saved until you press APPLY.")
		col.add_child(ac)
		_chain.append(ac)
	_back = _button("BACK", 18)
	_back.pressed.connect(close)
	_back.focus_entered.connect(func(): _hint.text = "Back to the settings.")
	col.add_child(_back)
	_chain.append(_back)
	_full_chain = _chain.duplicate()
	_apply_mode()


## MENU SIMPLE / ADVANCED: which rows show, and the up / down chain through the shown ones.
func _apply_mode() -> void:
	var simple := String(Game.gfx_sel.get("gfxmenu", "simple")) == "simple"
	for k in rows:
		if k == "preset":
			continue
		var style: bool = not (k in DISPLAY_ROWS or k in CPU_SIDE or k in GPU_SIDE) and (not Game.GFX.has(k) or Game.GFX[k].get("display", false))
		(rows[k] as Button).visible = not simple or not style or k in SIMPLE_ROWS
	_chain = []
	for b in _full_chain:
		if b.visible:
			_chain.append(b)
	_link_chain()
	_layout.call_deferred()


func _link_chain() -> void:
	for i in _chain.size():  # up / down walk one chain; left / right are the rows' own
		var b := _chain[i]
		b.focus_neighbor_top = b.get_path_to(_chain[posmod(i - 1, _chain.size())])
		b.focus_neighbor_bottom = b.get_path_to(_chain[(i + 1) % _chain.size()])
		b.focus_neighbor_left = b.get_path()
		b.focus_neighbor_right = b.get_path()
		b.focus_previous = b.focus_neighbor_top
		b.focus_next = b.focus_neighbor_bottom


func open() -> void:
	visible = true
	refresh()
	_layout()
	rows["preset"].grab_focus.call_deferred()
	LogBatch.out("GFX page open: %s" % Game.quality_label())


func close() -> void:
	if not visible:
		return
	visible = false
	Game.preset_settle()
	closed.emit()


## Step one row (d: +1 / -1). Tests drive the page through the same keys the player uses.
func step(key: String, d: int) -> void:
	if key == "preset":
		Game.next_quality(d, false)
	elif _at_end(key, d):
		pass
	elif Game.GFX.has(key):
		Game.set_gfx(key, "", d)
	else:
		var r := SettingsRows.row(key)
		if r.has("set"):
			r["set"].call(clampf(snappedf(float(r["get"].call()), 5.0) + 5.0 * d, 0.0, 100.0))
		elif r.has("step"):
			r["step"].call(d)
	if key == "gfxmenu":
		_apply_mode()
	refresh()
	_show_hint(key)


## A quality option (light to heavy) stops at its ends: one step under the lightest used to be the heaviest. ON / OFF ones and
## the display's go round.
func _at_end(key: String, d: int) -> bool:
	if not Game.PRESETS["low"].has(key):
		return false
	var n: int = (Game.GFX[key]["choices"] as Array).size()
	return n > 2 and not Game.gfx_index(key) + d in range(n)


func refresh() -> void:
	if _values.is_empty():
		return
	for q in presets:
		(presets[q] as Button).set_pressed_no_signal(q == Game.preset_picked())
	for k in _values:
		var r := SettingsRows.row(k)
		(_values[k] as Label).text = ("%s" if r.has("set") or k == "preset" else ("%s  >" if r.has("open") else "<  %s  >")) % _value_of(k)
		if (k == "renderthread" and RenderThread.restart_due()) or (k == "renderer" and RenderApi.restart_due()):
			(_values[k] as Label).text = "RESTART  <  %s  >" % Game.gfx_name(k)  # (picked, not running yet)
			(_values[k] as Label).offset_left = -260
	var f := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	for k in rows:
		if rows[k] == f:
			_show_hint(k)


func _value_of(key: String) -> String:
	if key == "preset":
		return "CUSTOM" if Game.preset_picked() == "custom" else ""
	if Game.GFX.has(key):
		return Game.gfx_name(key)
	var r := SettingsRows.row(key)
	return "%d%%" % roundi(float(r["get"].call())) if r.has("get") else String(r["value"].call())


## Is this place on a row (its own coordinates) on the value's "<"? From the letters as drawn (any value, language or size): a
## letter's height of room before it, up to the value after it, the whole row high.
func _on_back_arrow(b: Button, v: Label, at: Vector2) -> bool:
	var t := v.atr(v.text)
	var i := t.find("<")
	if i < 0:
		return false
	var to := i + 1
	while to < t.length() - 1 and t[to] == " ":
		to += 1
	var x0 := v.position.x + v.get_character_bounds(i).position.x - v.get_theme_font_size("font_size")
	var x1 := v.position.x + v.get_character_bounds(to).position.x
	return at.x >= x0 and at.x < x1 and at.y >= 0.0 and at.y < b.size.y


## A click (or Enter) on a row: the next choice (PRESET's: its list is what's clicked; Enter: the one picked, without the wait).
func _press(key: String) -> void:
	if key == "preset":
		Game.preset_settle()
	else:
		step(key, 1)


## The PRESET row's presets side by side, each clicked to pick it (the Developer 2026-12-23: "a simple menu instead where you
## click to choose"). CUSTOM shows before them while it's none of them.
func _preset_list(row: Button) -> void:
	var h := HBoxContainer.new()
	h.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
	h.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	h.offset_right = -6
	h.add_theme_constant_override("separation", 6)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(h)
	(_values["preset"] as Label).reparent(h, false)
	(_values["preset"] as Label).size_flags_vertical = Control.SIZE_EXPAND_FILL
	for q in Game.QUALITIES:
		var b := _button(String(Game.QUALITY[q]["label"]), 17)
		b.focus_mode = Control.FOCUS_NONE  # (the keys stay on the row: left / right)
		b.alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.toggle_mode = true
		for st in ["normal", "hover", "pressed", "hover_pressed"]:
			var sb := StyleBoxFlat.new()
			sb.bg_color = Color(AMBER, 0.22) if st.ends_with("pressed") else Color(CYAN, 0.16 if st == "hover" else 0.0)
			sb.border_color = AMBER if st.ends_with("pressed") else Color(CYAN, 0.35)
			sb.set_border_width_all(1)
			sb.content_margin_left = 10
			sb.content_margin_right = 10
			b.add_theme_stylebox_override(st, sb)
		b.pressed.connect(func():
			row.grab_focus()
			Game.pick_preset(q)
			refresh()
			_show_hint("preset"))
		b.mouse_entered.connect(func(): _hint.text = _preset_words(q))
		b.mouse_exited.connect(func(): _show_hint("preset"))
		h.add_child(b)
		presets[q] = b


func _preset_words(q: String) -> String:
	return "%s: %s. Click a preset, or use left / right. It sets the GPU and CPU options on the left (not the models, the motion effects or RENDER THREAD); change any of them and it reads CUSTOM." % [
		Game.QUALITY[q]["label"] if Game.QUALITY.has(q) else "CUSTOM", Game.QUALITY[q]["blurb"] if Game.QUALITY.has(q) else "your own settings"]


func _show_hint(key: String) -> void:
	if key != "preset" and not Game.GFX.has(key):
		var r := SettingsRows.row(key)
		_hint.text = "%s: %s" % [r["label"], r["hint"]]
		return
	if key == "preset":
		_hint.text = _preset_words(Game.preset_picked())
		return
	var g: Dictionary = Game.GFX[key]
	var when := "" if g.get("next", false) else "  Applies at once."
	if g.get("restart", false):
		when = "  Applies the next time the game starts (running now: %s)." % (RenderThread.running().to_upper() if key == "renderthread" else "OPENGL, as this graphics card can start neither" if RenderApi.on_opengl() else "DIRECTX 12" if RenderApi.running() == "d3d12" else "VULKAN")
	_hint.text = "%s: %s%s" % [g["label"], g["hint"], when]


func _unhandled_input(e: InputEvent) -> void:
	if visible and e.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()


## Sized off the window like the main menu (720 lines = 1:1), centred.
func _layout() -> void:
	if _panel == null or not is_inside_tree():
		return
	var area := get_viewport_rect().size  # (the page covers the window; its own size can lag behind)
	var k := clampf(area.y / 720.0, 0.6, 3.0)
	_panel.reset_size()
	k = clampf(minf(k, minf(area.x * 0.96 / maxf(_panel.size.x, 1.0), area.y * 0.97 / maxf(_panel.size.y, 1.0))), 0.3, 3.0)  # (the whole page in the window: ADVANCED ran off a 720p one)
	UiFrame.sharp(_panel, k)
	_panel.position = ((area - _panel.size * k) * 0.5).floor()


# --- test ---

## Real mouse clicks on every shown row with arrows, at this window and scale: "<" back, ">" on, the row's name and the value on, right-click
## (on the ">") back, each against what step() does. n: rows clicked. (SettingsPage.run_test: --menu-test=<dir>:settings)
func click_test(fails: Array, tag: String) -> int:
	var n := 0
	for k in rows.keys():
		var b: Button = rows[k]
		var v: Label = _values[k]
		if not b.is_visible_in_tree() or not v.atr(v.text).contains("<") or k in ["window", "renderthread", "language", "gfxmenu"]:  # (they change the page or the window under the test)
			continue
		n += 1
		var was := _value_of(k)
		for c in [["<", MOUSE_BUTTON_LEFT, -1], [">", MOUSE_BUTTON_LEFT, 1], ["", MOUSE_BUTTON_LEFT, 1], ["value", MOUSE_BUTTON_LEFT, 1], [">", MOUSE_BUTTON_RIGHT, -1]]:
			step(k, c[2])
			var want := _value_of(k)
			step(k, -c[2])
			if _value_of(k) != was:  # (PRESET from CUSTOM: no way back to it)
				break
			await get_tree().process_frame
			await get_tree().process_frame
			var t := v.atr(v.text)
			var at := Vector2(30.0, b.size.y * 0.5)
			if c[0] == "value":  # (its first letter)
				at.x = v.position.x + v.get_character_bounds(t.find("<") + 3).get_center().x
			elif c[0] != "":
				at.x = v.position.x + v.get_character_bounds(t.find("<") if c[0] == "<" else t.rfind(">")).get_center().x
			var ev := InputEventMouseButton.new()
			ev.button_index = c[1]
			ev.position = b.get_global_transform_with_canvas() * at
			ev.global_position = ev.position
			for down in [true, false]:
				ev = ev.duplicate()
				ev.pressed = down
				get_viewport().push_input(ev, true)
			if _value_of(k) != want:
				fails.append("%s %s: button %d on '%s' of '%s' gave %s, not %s" % [tag, k, c[1], c[0], t, _value_of(k), want])
			step(k, -c[2])
	return n


# --- widgets (the menus' terminal style) ---

func _row(key: String, text: String, font: int) -> Button:
	var b := _button(text, font)
	var v := _label("", font, AMBER)
	v.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
	v.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	v.offset_left = -200
	v.offset_right = -10
	v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	v.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(v)
	_values[key] = v
	rows[key] = b
	b.pressed.connect(func():
		if _back_click:
			_back_click = false
			step(key, -1)
		else:
			_press(key))
	b.focus_entered.connect(_show_hint.bind(key))
	b.gui_input.connect(func(e: InputEvent):
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_RIGHT:
			step(key, -1)
			b.accept_event()
			return
		# A left click on the "<" goes back (a player's report 2026-12-24: the arrows did nothing, only which button was clicked).
		if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
			_back_click = not e.pressed and _on_back_arrow(b, v, e.position)
		for dir in [["ui_left", -1], ["ui_right", 1]]:
			if e.is_action_pressed(dir[0], true):
				step(key, dir[1])
				b.accept_event())
	return b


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
	b.button_mask = MOUSE_BUTTON_MASK_LEFT
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0, 0, 0, 0)
	normal.border_color = Color(CYAN, 0.22)
	normal.border_width_left = 2
	normal.content_margin_left = 14
	normal.content_margin_right = 10
	normal.content_margin_top = 3
	normal.content_margin_bottom = 3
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
	b.add_theme_color_override("font_color", DIM)
	b.add_theme_color_override("font_hover_color", Color(1.0, 0.93, 0.8))
	b.add_theme_color_override("font_focus_color", Color(1.0, 0.93, 0.8))
	b.add_theme_color_override("font_pressed_color", AMBER)
	b.add_theme_color_override("font_hover_pressed_color", AMBER)
	b.mouse_entered.connect(b.grab_focus)
	return b
