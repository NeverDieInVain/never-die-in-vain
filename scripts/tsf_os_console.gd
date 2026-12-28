class_name TsfOsConsole
extends Control
## THE TSF OPERATING SYSTEM'S CONSOLE (the Developer 2026-11-09: a keyboard that pops out from the side of the arm rest and "brings up a
## console type screen on the main view", "like a direct interface with the TSF operating system"). O opens it (the left hand goes to the keyboard:
## CockpitDress.keyboard), Esc closes it. As with Comms the machine holds its course while the pilot types. What it understands: scripts/tsf_os.gd. The LORE cockpit has
## no keyboard: there it's this screen alone (MainCore._open_terminal).

signal closed
signal typed  # (each keystroke: the hand on the keyboard, CockpitDress.key_tap)

const GREEN := Color(0.45, 1.0, 0.6)
const DIM := Color(0.3, 0.65, 0.42)
const KEEP := 22
const TYPE_CPS := 260.0

var player  # PilotMech
var weapons  # Weapons (the pylon commands: scripts/tsf_os.gd)
var is_open := false
var _panel: PanelContainer
var _text: Label
var _edit: LineEdit
var _lines: PackedStringArray = []
var _shown := 0.0  # characters printed so far
var _demo := "--terminal-demo" in OS.get_cmdline_user_args()
var _demo_wait := 2.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel = PanelContainer.new()
	_panel.anchor_left = 0.19
	_panel.anchor_right = 0.81
	_panel.anchor_top = 0.14
	_panel.anchor_bottom = 0.74
	_panel.visible = false
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.0, 0.04, 0.02, 0.93)
	sb.border_color = GREEN * Color(1, 1, 1, 0.7)
	sb.set_border_width_all(2)
	sb.set_content_margin_all(14)
	_panel.add_theme_stylebox_override("panel", sb)
	add_child(_panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	_panel.add_child(v)
	_text = Label.new()
	_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_text.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_text.clip_text = true
	_text.add_theme_font_override("font", Game.font)
	_text.add_theme_font_size_override("font_size", 17)
	_text.add_theme_color_override("font_color", GREEN)
	v.add_child(_text)
	_edit = LineEdit.new()
	_edit.max_length = 120
	_edit.keep_editing_on_text_submit = true
	_edit.add_theme_font_override("font", Game.font)
	_edit.add_theme_font_size_override("font_size", 17)
	_edit.add_theme_color_override("font_color", GREEN)
	_edit.add_theme_color_override("font_placeholder_color", DIM)
	_edit.add_theme_color_override("caret_color", GREEN)
	var eb := StyleBoxFlat.new()
	eb.bg_color = Color(0.0, 0.1, 0.05, 1.0)
	eb.border_color = DIM
	eb.set_border_width_all(1)
	eb.set_content_margin_all(5)
	_edit.add_theme_stylebox_override("normal", eb)
	_edit.add_theme_stylebox_override("focus", eb)
	_edit.placeholder_text = ">"
	_edit.text_submitted.connect(_run)
	_edit.text_changed.connect(func(_t: String): typed.emit())
	_edit.gui_input.connect(func(e):
		if e is InputEventKey and e.pressed and e.keycode == KEY_ESCAPE:
			close()
			accept_event())
	v.add_child(_edit)


func open() -> void:
	if is_open or player == null or not player.alive:
		return
	is_open = true
	player.type_hold += 1  # the machine holds its course while the pilot types
	var nm: String = Weapons.TsfOs.os_name
	_lines = [(nm + "  -  " if nm != "" else "") + "TSF OPERATING SYSTEM", "DIRECT INTERFACE OPEN", "", "TYPE HELP FOR COMMANDS.  ESC TO CLOSE.", ""]
	_shown = 0.0
	_edit.text = ""
	_panel.visible = true
	_edit.grab_focus()
	_edit.edit()


func close() -> void:
	if not is_open:
		return
	is_open = false
	_edit.release_focus()
	_panel.visible = false
	if player:
		player.type_hold = maxi(player.type_hold - 1, 0)
	closed.emit()


## One line typed at the prompt.
func run(line: String) -> void:
	_run(line)


func _run(line: String) -> void:
	typed.emit()  # (the Enter key)
	_edit.text = ""
	var cmd := line.strip_edges().to_upper()
	if cmd == "":
		return
	_print("> " + cmd)
	var r: Dictionary = Weapons.TsfOs.run(line, weapons)
	var ws: Array = r["words"]
	match String(r["do"]):
		"clear":
			_lines.clear()
			_shown = 0.0
		"exit":
			close()
		"camera":
			# (the Developer 2026-12-15: "add something in via the keyboard command line OS as well e.g. 'ext camera off'"; the bare
			# command flips it. GAMEPLAY > SWORD EXT CAMERA is the same switch.)
			Game.sword_cam = "ON" in ws or (not "OFF" in ws and not Game.sword_cam)
			Game.save_setting("gameplay", "sword_cam", Game.sword_cam)
			_print("SWORD EXT CAMERA: %s" % ("ON" if Game.sword_cam else "OFF"))
		"aim":
			# (the Developer 2026-12-15: "a computer console command to toggle it off 'aim assist <>'", "or on"; the bare command
			# flips it, a grade's name sets that grade. GAMEPLAY > AIM ASSIST is the same switch.)
			var grade := 0
			for g in range(1, Game.AIM_NAMES.size()):
				if String(Game.AIM_NAMES[g]) in ws:
					grade = g
			if grade > 0:
				Game.set_aim_level(grade)
			else:
				Game.set_aim_level(Game.aim_grade if "ON" in ws or (not "OFF" in ws and not Game.aim_on) else 0)
			_print("AIM ASSIST: %s" % Game.AIM_NAMES[Game.aim_level()])
	for l in r["lines"]:
		_print(String(l))


func _print(s: String) -> void:
	_lines.append(s)
	while _lines.size() > KEEP:
		_shown = maxf(_shown - float(_lines[0].length() + 1), 0.0)
		_lines.remove_at(0)


func _process(dt: float) -> void:
	if not is_open:
		return
	if player == null or not player.alive or player.phase != "mech":
		close()
		return
	if _demo:  # (tests: --terminal-demo types by itself)
		_demo_wait -= dt
		if _demo_wait <= 0.0:
			_demo_wait = randf_range(0.09, 0.2)
			if _edit.text.length() >= 10:
				_run("help")
			else:
				_edit.text += "HELPSTATUS"[_edit.text.length()]
				typed.emit()
	var all := "\n".join(Array(_lines).map(func(l): return Lang.t(String(l))))
	_shown = minf(_shown + TYPE_CPS * dt, float(all.length()))
	_text.text = all.substr(0, int(_shown))
