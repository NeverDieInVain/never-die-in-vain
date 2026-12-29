class_name AutoConfigPanel
extends Control
## AUTO-CONFIGURE GRAPHICS' two screens over the main menu (scripts/auto_config.gd runs the passes):
##   INTRO    what to do before, during and after (up to three flights, nothing saved until APPLY, Esc cancels), anything
##            wrong it can see already (the wrong graphics card, an earlier crash), START TEST FLIGHT / USE SAFE SETTINGS
##            (weak integrated graphics, or a test that crashed: AutoConfig.safe) / CANCEL;
##   RESULTS  before (measured, pass 1; predicted when pass 1 flew lighter: AutoConfig.plan) and after (predicted;
##            measured too once verified), the biggest missions' estimate, the target, what holds this PC back, what the
##            player can do about it (AutoConfig.advice_lines), the settings it would change (from -> to), APPLY / FLY ONCE
##            MORE TO CHECK / KEEP MY CURRENT SETTINGS; the reasoning behind SHOW DETAILS.
## The menus' terminal style (GfxOptions'). Esc: CANCEL on the intro, KEEP on the results.

signal start_requested
signal closed

const CYAN := Color(0.45, 0.85, 1.0)
const AMBER := Color(1.0, 0.68, 0.2)
const DIM := Color(0.62, 0.8, 0.9)
const GREEN := Color(0.6, 1.0, 0.65)
const W := 720.0

var page := ""  # "intro" / "results"
var buttons := {}  # "start", "safe", "cancel", "apply", "verify", "again", "keep", "details" -> Button
var _panel: PanelContainer
var _col: VBoxContainer


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.01, 0.02, 0.78)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	_panel = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.01, 0.03, 0.05, 0.96)
	sb.border_color = Color(CYAN, 0.5)
	sb.set_border_width_all(1)
	sb.border_width_left = 3
	sb.set_content_margin_all(18)
	_panel.add_theme_stylebox_override("panel", sb)
	add_child(_panel)
	resized.connect(_layout)
	get_viewport().size_changed.connect(_layout)


const PALE := Color(1.0, 0.93, 0.8)
## What holds the PC back (AutoConfigLogic's "limit"), for the results.
const LIMITS := {
	"cpu": "Your processor is what holds this PC back in big fights. Lowering the resolution won't make those any smoother, so the picture stays as good as it can be for free.",
	"gpu": "Your graphics card is what holds this PC back, so the picture is set to what it can draw in time.",
	"both": "Your processor and your graphics card are both at their limit in big fights, so the picture is cut back to keep things moving.",
	"cap": "The picture is kept light on purpose: heavier settings have crashed PCs with graphics like yours.",
	"cap_card": "Your graphics card has little memory of its own, so the picture stops short of filling it.",
	"none": "This PC has room to spare, so everything can go up.",
}


func open_intro() -> void:
	_clear("intro")
	var p := AutoConfig.plan()
	_col.add_child(_label("// AUTO-CONFIGURE GRAPHICS", 17, AMBER))
	_col.add_child(_rule())
	_col.add_child(_para("Your TSF flies itself through a big battle while the game measures your processor and graphics card. Then it suggests the settings that look best and still run smoothly on this PC. It takes about 4 minutes, longer on a slow PC.", 15, PALE))
	if String(p["other_gpu"]) != "":
		_col.add_child(_para("WRONG GRAPHICS CARD?  The game is running on the chip built into your processor, but Windows also lists another card, %s. In Windows, open Settings > System > Display > Graphics, add the game, set it to High performance and restart it before you run this." % p["other_gpu"], 14, AMBER))
	if not (p["died"] as Dictionary).is_empty():
		_col.add_child(_para("The game crashed or froze during an earlier test on this PC. " + (
			"Your graphics card was barely working at the time, so first update your graphics driver, and your BIOS if you have an Intel 13th or 14th gen i7 or i9." if p["odd_death"]
			else "This test will be gentler. If you'd rather not risk it, USE SAFE SETTINGS picks light settings without flying."), 14, AMBER))
	elif p["safe"]:
		_col.add_child(_para("This PC has integrated graphics, so the test uses light settings. If it crashes, or you'd rather skip it, USE SAFE SETTINGS picks light settings without flying.", 14, AMBER))
	_col.add_child(_label("BEFORE YOU START", 14, CYAN))
	_col.add_child(_para("1.  Close browsers, other games and anything that's recording.\n2.  If this is a laptop, plug it in.", 14, DIM))
	_col.add_child(_label("DURING THE TEST", 14, CYAN))
	_col.add_child(_para("3.  Press START TEST FLIGHT, then leave the mouse and keyboard alone.\n4.  Each flight begins with a warm-up. The first one can take a few minutes and the picture may stop moving. That's normal: leave it running.\n5.  There are up to %s flights. %s The last one tries out the settings it picked. ESC cancels at any time." % ["four" if XinbaLighting.can() else "three", AutoConfig.pass1_words(p)], 14, DIM))
	_col.add_child(_label("AFTERWARDS", 14, CYAN))
	_col.add_child(_para("6.  You'll see what it suggests. Press APPLY to use it. Nothing is saved until you do.\nIt never changes your LOOK, VSYNC, FPS CAP, WINDOW MODE or FIELD OF VIEW.", 14, DIM))
	_col.add_child(_spacer(6))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	_col.add_child(row)
	buttons["start"] = _button("START TEST FLIGHT", 19)
	buttons["start"].pressed.connect(func(): start_requested.emit())
	row.add_child(buttons["start"])
	if p["safe"]:
		buttons["safe"] = _button("USE SAFE SETTINGS", 19)
		buttons["safe"].tooltip_text = "Light settings for this kind of PC, without a test flight. You'll see them before anything is saved."
		buttons["safe"].pressed.connect(func():
			AutoConfig.safe()
			open_results())
		row.add_child(buttons["safe"])
	buttons["cancel"] = _button("CANCEL", 19)
	buttons["cancel"].pressed.connect(close)
	row.add_child(buttons["cancel"])
	_show(buttons["safe"] if p["safe"] and not (p["died"] as Dictionary).is_empty() else buttons["start"])
	LogBatch.out("AUTOCONFIG screen: intro")


func open_results() -> void:
	var r: Dictionary = AutoConfig.result
	if r.is_empty():
		return
	_clear("results")
	var safe: bool = r.get("safe", false)
	var t := int(r["target_fps"])
	var keep: bool = r.get("keep", false)  # (the pick flew slower than the player's own settings: theirs stay)
	_col.add_child(_label("// AUTO-CONFIGURE GRAPHICS: " + ("SAFE SETTINGS" if safe else "RESULTS"), 17, AMBER))
	_col.add_child(_rule())
	if safe:
		_col.add_child(_para("Light settings for this kind of PC, picked without a test flight. If they run well you can turn things up one at a time in SETTINGS > GRAPHICS.", 15, PALE))
	else:
		if keep:
			_col.add_child(_label("KEEP YOUR CURRENT SETTINGS: they ran faster than the ones picked", 16, GREEN))
		else:
			_col.add_child(_label(("TARGET  a steady %d fps%s" % [t, ", even in the biggest missions" if r.get("reserved", false) else ""]) if t > 0 else "TARGET  as smooth as this PC goes (it can't hold 30 fps in big fights)", 16, GREEN))
			if LIMITS.has(r.get("limit", "")):
				_col.add_child(_para(LIMITS["cap_card" if r["limit"] == "cap" and not AutoConfig.integrated else r["limit"]], 14, PALE))
		_frame_rates(r, keep)
	var tips := AutoConfig.advice_lines(get_tree())
	if not tips.is_empty():
		_col.add_child(_label("WHAT YOU CAN DO", 15, AMBER))
		for s in tips:
			_col.add_child(_para("-  " + s, 14, PALE))
	_col.add_child(_rule())
	var ch: Array = []  # [the option, "from  ->  to"]
	for c in r["changes"]:
		ch.append([String(Game.GFX[c[0]]["label"]), "%s  ->  %s" % [_choice(c[0], c[1]), _choice(c[0], c[2])]])
	if AutoConfig.light != AutoConfig.light_own:
		ch.append([String(SettingsRows.row("xinba_light")["label"]), "ON  ->  OFF" if AutoConfig.light_own else "OFF  ->  ON"])
	_col.add_child(_label("CHANGES  (%d)" % ch.size() if not ch.is_empty() else "NO CHANGES" if keep else "NO CHANGES: your settings already fit this PC", 15, AMBER))
	if not ch.is_empty():
		var two := ch.size() > 9  # (side by side: a long list still fits a small window)
		var cg := GridContainer.new()
		cg.columns = 4 if two else 2
		cg.add_theme_constant_override("h_separation", 22)
		cg.add_theme_constant_override("v_separation", 0)
		_col.add_child(cg)
		for c in ch:
			cg.add_child(_label(c[0], 12 if two else 14, DIM))
			cg.add_child(_label(c[1], 12 if two else 14, PALE))
	var why := PackedStringArray()
	for s in r["reasons"]:
		why.append(s)
	if AutoConfig.light_cut:
		why.append("Xinba's lighting stays off: with it on, the check flight fell short.")
	var details := _para("\n".join(why), 12, Color(DIM, 0.75))
	details.visible = false
	_col.add_child(details)
	_col.add_child(_spacer(4))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	_col.add_child(row)
	if keep:
		buttons["again"] = _button("RUN THE TEST AGAIN", 17)
		buttons["again"].pressed.connect(func(): start_requested.emit())  # (the whole test: menu.gd begins a new run)
		row.add_child(buttons["again"])
	else:
		buttons["apply"] = _button("APPLY", 17)
		buttons["apply"].pressed.connect(func():
			AutoConfig.apply()
			close())
		row.add_child(buttons["apply"])
		if not safe:
			buttons["verify"] = _button("FLY ONCE MORE TO CHECK", 17)
			buttons["verify"].tooltip_text = "One more flight with the new settings, to measure them again. Still nothing saved."
			buttons["verify"].pressed.connect(func():
				AutoConfig.begin_verify()
				start_requested.emit())
			row.add_child(buttons["verify"])
	buttons["keep"] = _button("KEEP MY CURRENT SETTINGS", 17)
	buttons["keep"].pressed.connect(func():
		AutoConfig.keep()
		close())
	row.add_child(buttons["keep"])
	buttons["details"] = _button("SHOW DETAILS", 17)
	buttons["details"].pressed.connect(func():
		details.visible = not details.visible
		(buttons["details"] as Button).text = "HIDE DETAILS" if details.visible else "SHOW DETAILS"
		_layout.call_deferred())
	row.add_child(buttons["details"])
	_show(buttons["apply"] if not ch.is_empty() and not keep else buttons["keep"])
	LogBatch.out("AUTOCONFIG screen: results (%d change(s), target %d fps%s)" % [ch.size(), t, ", verified" if not AutoConfig.verified.is_empty() else ""])
	for s in tips:
		LogBatch.out("AUTOCONFIG   advice: " + s)


## The results' frame rates: before, after, the biggest missions, and the size they're for.
func _frame_rates(r: Dictionary, keep: bool) -> void:
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 26)
	grid.add_theme_constant_override("v_separation", 2)
	_col.add_child(grid)
	for c in ["IN THE TEST FLIGHT", "FPS AVERAGE", "1% LOW"]:
		grid.add_child(_label(c, 13, Color(CYAN, 0.8)))
	var b: Dictionary = r["before"]
	var a: Dictionary = r["after"]
	_grid_row(grid, "BEFORE  your settings (%s), %s" % [_quality_of(AutoConfig.own), "predicted" if b.get("predicted", false) else "measured"], b["fps"], b["low1"], DIM)
	if not AutoConfig.stepped.is_empty():
		var st: Dictionary = AutoConfig.stepped
		_grid_row(grid, ("PICKED (%s)  measured: slower than yours" if keep else "FIRST PICK (%s)  measured: slower than expected, so lighter settings below") % String(st["tier"]).to_upper(), float(st["fps"]), float(st["low1"]), AMBER)
	if not keep and (AutoConfig.verified.is_empty() or r.get("pass_window") != r.get("play_window")):  # (measured at the size played at: that one alone)
		_grid_row(grid, "AFTER  predicted", a["fps"], a["low1"], PALE)
	if not AutoConfig.verified.is_empty():
		var v: Dictionary = AutoConfig.verified
		_grid_row(grid, "AFTER  measured", float(v.get("fps", 0.0)), float(v.get("low1_fps", 0.0)), GREEN)
	if not keep and r.has("mission"):
		_grid_row(grid, "AFTER  in the biggest missions, estimated", float(r["mission"]["fps"]), float(r["mission"]["low1"]), DIM)
	var hz := float(AutoConfig.env_now(get_tree()).get("refresh", -1.0))
	_col.add_child(_label("Measured with no frame limit. With VSYNC on you see at most your monitor's %s." % ("%d Hz" % roundi(hz) if hz > 0.0 else "refresh rate"), 12, Color(DIM, 0.7)))
	# (the resolution: the passes' window, and the size the AFTER is predicted for, the one played at)
	var pw: Vector2i = r.get("pass_window", Vector2i.ZERO)
	var qw: Vector2i = r.get("play_window", Vector2i.ZERO)
	if qw.y > 0:
		var what := ("MEASURED  %dx%d   PREDICTED FOR  %dx%d" % [pw.x, pw.y, qw.x, qw.y]) if pw != qw and pw.y > 0 else ("MEASURED AND PREDICTED AT  %dx%d" % [qw.x, qw.y])
		_col.add_child(_label("WINDOW  " + what + (("  (%s)" % String(r["window_note"])) if String(r.get("window_note", "")) != "" else ""), 13, CYAN))


func close() -> void:
	if not visible:
		return
	if page == "results" and AutoConfig.state == AutoConfig.DONE:
		AutoConfig.keep()  # (Esc on the results: KEEP)
	visible = false
	closed.emit()


func _unhandled_input(e: InputEvent) -> void:
	if visible and e.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()


func _grid_row(grid: GridContainer, what: String, fps: float, low: float, col: Color) -> void:
	grid.add_child(_label(what, 15, col))
	grid.add_child(_label("%.0f" % fps, 18, col))
	grid.add_child(_label("%.0f" % low, 18, col))


func _quality_of(sel: Dictionary) -> String:
	for q in Game.QUALITIES:
		var same := true
		for k in Game.PRESETS[q]:
			if String(sel.get(k, "")) != String(Game.PRESETS[q][k]):
				same = false
				break
		if same:
			return String(Game.QUALITY[q]["label"])
	return "CUSTOM"


func _choice(key: String, id: String) -> String:
	for c in Game.GFX[key]["choices"]:
		if String(c[0]) == id:
			return String(c[1])
	return id.to_upper()


func _clear(p: String) -> void:
	page = p
	buttons = {}
	if _col != null:
		_col.queue_free()
		_panel.remove_child(_col)
	_col = VBoxContainer.new()
	_col.add_theme_constant_override("separation", 7)
	_col.custom_minimum_size = Vector2(W, 0)
	_panel.add_child(_col)


func _show(focus: Button) -> void:
	visible = true
	var list: Array[Button] = []
	for k in buttons:
		list.append(buttons[k])
	for i in list.size():
		var b := list[i]
		b.focus_neighbor_left = b.get_path_to(list[posmod(i - 1, list.size())])
		b.focus_neighbor_right = b.get_path_to(list[(i + 1) % list.size()])
		b.focus_neighbor_top = b.get_path()
		b.focus_neighbor_bottom = b.get_path()
	_layout.call_deferred()
	focus.grab_focus.call_deferred()


## Sized off the window like the menus (720 lines = 1:1), centred.
func _layout() -> void:
	if _panel == null or not is_inside_tree():
		return
	var area := get_viewport_rect().size
	_panel.reset_size()
	var k := clampf(area.y / 720.0, 0.6, 3.0)
	k = clampf(minf(k, minf(area.x * 0.96 / maxf(_panel.size.x, 1.0), area.y * 0.96 / maxf(_panel.size.y, 1.0))), 0.3, 3.0)
	UiFrame.sharp(_panel, k)
	_panel.position = ((area - _panel.size * k) * 0.5).floor()


# --- widgets (the menus' terminal style) ---

func _label(t: String, sz: int, c: Color) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_override("font", Game.font)
	l.add_theme_font_size_override("font_size", sz)
	l.add_theme_color_override("font_color", c)
	return l


func _para(t: String, sz: int, c: Color) -> Label:
	var l := _label(t, sz, c)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(W, 0)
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
	b.focus_mode = Control.FOCUS_ALL
	b.button_mask = MOUSE_BUTTON_MASK_LEFT
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0, 0, 0, 0)
	normal.border_color = Color(CYAN, 0.22)
	normal.border_width_left = 2
	normal.content_margin_left = 14
	normal.content_margin_right = 12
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
