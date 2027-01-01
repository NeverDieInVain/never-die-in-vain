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
var _sharp_bar: HSlider
var _unscaled := "native"  # restore the previous unscaled resolution when leaving an upscaler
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
const SR_LABELS := {"upscaler": "UPSCALER", "srlevel": "QUALITY MODE", "srsize": "INPUT > OUTPUT"}
const SR_OPTIONS := ["srlevel", "srsize", "srsharp", "srmodel", "fgmodel", "dlssg", "srreflex"]
const DISPLAY_ROWS := ["window", "vsync", "fps_cap", "fps", "renderer", "upscaler"] + SR_OPTIONS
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
	get_viewport().size_changed.connect(_refresh_dimensions, CONNECT_DEFERRED)
	Game.sr_detail_changed.connect(refresh)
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
	var l_keys: Array = shown.filter(func(k): return not Game.GFX[k].get("display", false) and not k in CPU_ROWS) + GPU_SIDE + CPU_ROWS + CPU_SIDE
	var d_keys: Array = DISPLAY_ROWS.filter(func(k): return k in SR_LABELS or k in shown)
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
		if k == "upscaler":
			right.add_child(_spacer(6))
			right.add_child(_label("SUPER RESOLUTION  (world view)", 12, Color(CYAN, 0.8)))
		right.add_child(_row(k, String(SR_LABELS[k]) if k in SR_LABELS else String(Game.GFX[k]["label"]), 16))
		if k == "srsharp":
			_add_sharpness_bar(rows[k])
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
	_rebuild_chain()
	_layout.call_deferred()


func _rebuild_chain() -> void:
	_chain = []
	for b in _full_chain:
		if b.visible and not b.disabled:
			_chain.append(b)
	_link_chain()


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
	if _locked(key):
		return
	if key == "preset":
		Game.next_quality(d, false)
	elif key == "upscaler":
		var id := Game.gfx_pick("res")
		if Game.Upscale.family(id) == "":
			_unscaled = id
		Game.set_gfx("res", Game.Upscale.next_family(id, d, _unscaled))
	elif key == "srlevel":
		var id := Game.gfx_pick("res")
		var next := Game.Upscale.next_level(id, d)
		if next != id:
			Game.set_gfx("res", next)
	elif key == "srsharp":
		_set_sharpness(_sharpness() + d * 5)
	elif key == "dlssg":
		var blocked := _fg_block()
		# A player can save a 2x request alongside a new presentation
		# model. It cannot override VSync before the actual runtime accepts it.
		var limit := 2 if blocked == "RESTART" else (Game.Upscale.fg_limit(Game.Upscale.fg_status()) if blocked.is_empty() else 0)
		Game.set_gfx(key, Game.Upscale.fg_next(Game.gfx_pick(key), d, limit))
	elif key == "srreflex" and _reflex_required():
		Game.set_gfx("srreflex", "on" if Game.gfx_pick(key) == "boost" else "boost")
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
	if key == "res" and Game.gfx_pick(key) == "native" and d > 0:
		return true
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
		var locked := _locked(k)
		var b: Button = rows[k]
		b.disabled = locked
		b.focus_mode = Control.FOCUS_NONE if locked else Control.FOCUS_ALL
		b.modulate.a = 0.52 if locked and not (k == "srsize" and _method() != "") else 1.0
		(_values[k] as Label).text = ("%s" if locked or r.has("set") or k == "preset" else ("%s  >" if r.has("open") else "<  %s  >")) % _value_of(k)
		if (k == "upscaler" and Game.Upscale.sr_restart(Game.gfx_sel)) or (k == "fgmodel" and not locked and _fg_block() == "RESTART"):
			(_values[k] as Label).text = "RESTART  <  %s  >" % _value_of(k)
			(_values[k] as Label).offset_left = -260
		if (k == "renderthread" and RenderThread.restart_due()) or (k == "renderer" and RenderApi.restart_due()):
			(_values[k] as Label).text = "RESTART  <  %s  >" % Game.gfx_name(k)  # (picked, not running yet)
			(_values[k] as Label).offset_left = -260
	if _sharp_bar != null:  # SettingsPage inherits refresh and manages its own focus chain.
		_sharp_bar.editable = not _locked("srsharp")
		_sharp_bar.set_value_no_signal(_sharpness() if _method() != "" else 0)
		_rebuild_chain()
	var f := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	for k in rows:
		if rows[k] == f:
			_show_hint(k)


func _method() -> String:
	return Game.Upscale.family(Game.gfx_pick("res"))


func _locked(key: String) -> bool:
	match key:
		"vsync": return Game.fg_vsync_override
		"res": return _method() != ""
		"aa": return _temporal()
		"srlevel": return _method() in ["", "fsr1"]
		"srsize": return true
		"srsharp": return _method() == ""
		"srmodel": return _method() != "dlss" or Game.vr_on
		"srreflex": return _reflex_block() != ""
		"fgmodel": return _method() not in ["dlss", "fsr31"] or Game.vr_on
		"dlssg": return _method() not in ["dlss", "fsr31"] or (Game.gfx_pick(key) == "off" and _fg_block() not in ["", "RESTART"])
	return false


func _reflex_required() -> bool:
	return Game.gfx_pick("fgmodel") == "dlss" and Game.gfx("dlssg") and _fg_block().is_empty()


func _reflex_block() -> String:
	if Game.vr_on or _method() not in ["dlss", "fsr31"]:
		return "-"
	if Game.gfx_pick("fgmodel") == "xess" and _fg_block() != "USE DX12":
		return "XeLL WITH FG"
	if _method() != "dlss" or Game.gfx_pick("fgmodel") != "dlss":
		return "-"
	if Game.Upscale.fg_pending(Game.gfx_sel):
		return ""
	if RenderApi.running() == "d3d12":
		if not Game.Upscale.dx_status().get("reflex", {}).get("supported", false):
			return "UNAVAILABLE"
	else:
		var api := Engine.get_singleton("LatencyUpscaling") if Engine.has_singleton("LatencyUpscaling") else null
		if not api or not api.has_method("is_reflex_supported") or not api.is_reflex_supported():
			return "UNAVAILABLE"
	return ""


func _sharpness() -> int:
	return Game.Upscale.sharpness(Game.gfx_pick("res"), int(Game.gfx("srsharp")))


func _set_sharpness(percent: float) -> void:
	var n := clampi(roundi(percent / 5.0) * 5, 0, 100)
	if not _locked("srsharp") and _sharpness() != n:
		Game.set_gfx("srsharp", str(n))
		_show_hint("srsharp")


func _add_sharpness_bar(row: Button) -> void:
	_sharp_bar = HSlider.new()
	_sharp_bar.name = "WorldSharpness"
	_sharp_bar.min_value = 0
	_sharp_bar.max_value = 100
	_sharp_bar.step = 5
	_sharp_bar.focus_mode = Control.FOCUS_NONE
	_sharp_bar.scrollable = false
	_sharp_bar.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
	_sharp_bar.offset_left = -239
	_sharp_bar.offset_right = -112
	_sharp_bar.offset_top = 1
	_sharp_bar.offset_bottom = -1
	for k in ["slider", "grabber_area", "grabber_area_highlight"]:
		var track := StyleBoxFlat.new()
		track.bg_color = Color(CYAN, 0.26) if k == "slider" else AMBER
		track.content_margin_top = 2
		track.content_margin_bottom = 2
		_sharp_bar.add_theme_stylebox_override(k, track)
	_sharp_bar.mouse_entered.connect(func():
		if not row.disabled:
			row.grab_focus())
	_sharp_bar.value_changed.connect(_set_sharpness)
	row.add_child(_sharp_bar)


func _refresh_dimensions() -> void:
	if is_inside_tree() and _values.has("srsize"):
		(_values["srsize"] as Label).text = _value_of("srsize")
		if Game.gfx_pick("res").ends_with("auto"):
			(_values["srlevel"] as Label).text = "<  %s  >" % _value_of("srlevel")


func _temporal() -> bool:
	return Game.gfx("res").get("fsr", 0) == 2


func _fg_block() -> String:
	if Game.vr_on:
		return "NO VR"
	var need := Game.Upscale.fg_requirement(Game.gfx_sel)
	if need != "":
		return need
	if not RenderApi.restart_due() and Game.Upscale.fg_api_missing(Game.gfx_sel, Game.Upscale.fg_status()):
		return "USE DX12"
	if Game.Upscale.fg_switching(Game.gfx_sel):
		return "SWITCHING"
	if Game.Upscale.fg_pending(Game.gfx_sel):
		return "SAVE FAILED" if Game.sr_boot_error else "RESTART"
	var reason := Game.Upscale.fg_reason(Game.Upscale.fg_status(), Game.gfx_pick("dlssg"))
	return "RETRY FG" if reason == "" and Game.fg_failed else reason


func _value_of(key: String) -> String:
	if key == "vsync" and Game.fg_vsync_override:
		return "OFF WITH FG"
	if key == "aa" and _temporal():
		return "BY UPSCALER"
	if key == "upscaler":
		if _method() in ["fsr1", "fsr2"]:
			return ("FSR 1" if _method() == "fsr1" else "FSR 2") + " (SAVED)"
		var name_text: String = Game.Upscale.LABELS[Game.Upscale.FAMILIES.find(_method())]
		if _method() == "dlss" and not RenderApi.restart_due():
			var version := str(Game.Upscale.versions().get("sr", ""))
			if not version.is_empty():
				return name_text + " " + version
		return name_text
	if key == "res" and _method() != "":
		return "BY UPSCALER"
	if key in SR_OPTIONS and _method() == "":
		return "-"
	if key == "srlevel":
		var id := Game.gfx_pick("res")
		return "AUTO (%s)" % Game.Upscale.level(Game.Upscale.effective(id, UiScale.win_px(self))) if id.ends_with("auto") else Game.Upscale.level(id)
	if key == "srsize":
		return Game.Upscale.pixels_text(Game.gfx_pick("res"), UiScale.win_px(self))
	if key == "srsharp":
		return "%d%%" % _sharpness()
	if key == "srmodel" and _method() != "dlss":
		return "-"
	if key == "srreflex":
		var reason := _reflex_block()
		if reason != "":
			return reason
		if _reflex_required() and Game.gfx_pick(key) == "off":
			return "ON WITH FG"
	if key == "dlssg":
		var need := _fg_block()
		if need == "RESTART":
			return Game.gfx_name(key)
		if need in ["SWITCHING", "USE DX12"]:
			return need
		if need == "GPU UNSUPPORTED" and Game.gfx_pick("fgmodel") == "dlss" and Game.gfx_pick("dlssg") == "off":
			return "TRY XeSS / FSR"
		if need != "":
			return need if Game.gfx_pick("dlssg") == "off" else Game.gfx_name(key) + " / INACTIVE"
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
	if (key in SR_OPTIONS or key in ["upscaler", "res"]) and Game.sr_boot_error:
		_hint.text = "Could not save the graphics choice. Check write access to the settings and the game folder."
		return
	if key == "vsync" and Game.fg_vsync_override:
		_hint.text = "Frame generation turns VSync off temporarily. Switch it off to restore the saved setting (%s)." % Game.gfx_name("vsync")
		return
	if key == "aa" and _temporal():
		_hint.text = "The upscaler handles anti-aliasing in the world. The cockpit uses MSAA 2x. Choose OFF to use your saved setting (%s)." % Game.gfx_name("aa")
		return
	if key == "srlevel":
		if Game.gfx_pick("res") == "dlssuq":
			_hint.text = "ULTRA QUALITY   NDIV renders at 75% of each output dimension with DLSS Quality. More detail and GPU work than Quality. DLAA uses the full resolution."
			return
		_hint.text = "QUALITY MODE   Changes the input resolution. AUTO chooses by output size. DLAA and NATIVE AA use full resolution. The ~ marks an estimate until the first matching frame."
		return
	if key == "upscaler":
		_hint.text = "UPSCALER   Select FSR 3.1 or DLSS (RTX), then choose quality, sharpness and frame generation. The built-in FSR 2 path is retained for fallback."
		if Game.Upscale.sr_restart(Game.gfx_sel):
			_hint.text += "  Restart to change the renderer."
		elif _method() == "dlss":
			_hint.text += Game.Upscale.version_note("sr", "SR DLL")
		return
	if key in ["fgmodel", "dlssg"]:
		var model := Game.gfx_pick("fgmodel")
		_hint.text = str(Game.GFX[key]["hint"])
		if key == "fgmodel":
			match model:
				"dlss": _hint.text = "DLSS Frame Generation needs DLSS or DLAA and Reflex. RTX 40 supports 2x. RTX 50 may also offer 3x and 4x."
				"xess": _hint.text = "XeSS uses XeLL. On Vulkan it shares GPU buffers with DirectX 12 for presentation. Use 2x on non-Intel GPUs."
				"fsr31": _hint.text = "FSR 3.1 adds one frame on compatible GPUs. Pair with DLSS or FSR 3.1 on Vulkan or DX12. Reflex is unavailable with this model."
		var blocked := _fg_block()
		if blocked == "USE DX12":
			_hint.text = "Select DIRECTX 12 under RENDERER for this model. " + _hint.text
		if blocked == "CHECK RUNTIME":
			_hint.text = "The driver or runtime did not enable frame generation. Check NDIV SR device in godot.log."
		elif blocked == "RETRY FG":
			_hint.text = "Frame generation stopped. Your VSync preference was restored. Turn frame generation off and on to retry."
		elif blocked == "ENABLE HAGS":
			_hint.text = "Enable Hardware-accelerated GPU scheduling in Windows Graphics settings, then restart Windows."
		elif blocked.begins_with("UPDATE ") or blocked == "GPU UNSUPPORTED":
			_hint.text = blocked + ".  " + _hint.text
		elif blocked == "SAVE FAILED":
			_hint.text = "Could not save the next launch choice. Check that the game folder is writable."
		elif blocked == "SWITCHING":
			_hint.text = "Switching the presentation method. The display may pause briefly. " + _hint.text
		elif blocked == "RESTART":
			_hint.text = ("Restart to apply this model. " if Game.gfx("dlssg") else "Select 2x and restart to use this model. ") + _hint.text
		elif blocked.begins_with("UP TO "):
			_hint.text = "This runtime supports " + blocked.to_lower() + ". Clear the saved choice, then select a supported multiplier."
		if Game.fg_vsync_override:
			_hint.text += "  Saved VSync: %s." % Game.gfx_name("vsync")
		if model == "dlss":
			_hint.text += Game.Upscale.version_note("fg", "FG DLL") + Game.Upscale.version_note("streamline", "Streamline")
		elif model == "xess":
			_hint.text += Game.Upscale.version_note("xess_fg", "XeSS-FG") + Game.Upscale.version_note("xell", "XeLL")
		return
	if key != "preset" and not Game.GFX.has(key):
		var r := SettingsRows.row(key)
		_hint.text = "%s: %s" % [r["label"], r["hint"]]
		return
	if key == "preset":
		_hint.text = _preset_words(Game.preset_picked())
		return
	var g: Dictionary = Game.GFX[key]
	var when := "" if g.get("next", false) else "  Applies at once."
	if key == "res" and Game.Upscale.sr_restart(Game.gfx_sel):
		when = "  Restart to change the renderer."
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
	v.offset_left = -260 if key in ["upscaler", "fgmodel"] else -200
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
		if b.disabled:
			return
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
	b.add_theme_stylebox_override("disabled", normal)
	b.add_theme_color_override("font_disabled_color", DIM)
	b.add_theme_stylebox_override("hover", lit)
	b.add_theme_stylebox_override("focus", lit)
	b.add_theme_stylebox_override("pressed", down)
	b.add_theme_stylebox_override("hover_pressed", down)
	b.add_theme_color_override("font_color", DIM)
	b.add_theme_color_override("font_hover_color", Color(1.0, 0.93, 0.8))
	b.add_theme_color_override("font_focus_color", Color(1.0, 0.93, 0.8))
	b.add_theme_color_override("font_pressed_color", AMBER)
	b.add_theme_color_override("font_hover_pressed_color", AMBER)
	b.mouse_entered.connect(func():
		if not b.disabled:
			b.grab_focus())
	return b
