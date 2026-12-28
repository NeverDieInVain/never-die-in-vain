class_name WelcomePage
extends GfxOptions
## THE WELCOME MESSAGE of a release build (the Developer 2026-12-12: "for the release build, add a startup prompt / messagebox
## saying Welcome to ..."): over the main menu when the game starts, till DON'T SHOW THIS AGAIN is ticked (a new version shows it
## again). Never in a run from the project folder, nor in a test (--welcome shows it there). The words: POINTS. Its first button,
## QUICK SETUP, asks a few first choices (scripts/quick_setup.gd; 2026-12-16).
##
## TEST: --menu-test=<dir>:welcome --settings-file=<name> (the main menu): run_test below.

signal setup_asked  # its QUICK SETUP button
signal playtesting  # its PLAYTESTING button

const TITLE := "Welcome to Never Die in Vain"
const POINTS := [
	["This is a pre-alpha.", "Expect bugs, missing pieces and big changes between versions."],
	["Best way to playtest: the PLAYTESTING menu.", "It takes you straight into a mission. Use that, not CAMPAIGN or SORTIES, which open the isometric base."],
	["The game now runs on DirectX 12.", "If it gives you trouble, switch to Vulkan in SETTINGS > GRAPHICS > RENDERER and restart."],
	["No bully.", "Fans are welcome to contribute and help improve things."],
]
const WIDTH := 600.0

static var _done := false  # once a launch: the menu comes back after every sortie
var _setup: Button
var _go: Button
var _tick: Button
var _hide := false


## Is it due? Asked once by the main menu as it opens.
static func due() -> bool:
	var first := not _done
	_done = true
	if "--welcome" in OS.get_cmdline_user_args():
		return first
	return first and OS.has_feature("template") and not Game.automated() and String(Game.get_setting("menu", "welcome_hidden", "")) != Version.number()


func _build(col: VBoxContainer) -> void:
	col.custom_minimum_size = Vector2(WIDTH, 0)
	col.add_child(_label("// PRE-ALPHA BUILD " + Version.number().get_slice("-", 0), 15, AMBER))
	col.add_child(_rule())
	col.add_child(_label(TITLE, 26, Color(1.0, 0.93, 0.8)))
	col.add_child(_spacer(4))
	for p in POINTS:
		for i in 2:
			var l := _label(p[i], 17 if i == 0 else 15, AMBER if i == 0 else DIM)
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			l.custom_minimum_size = Vector2(WIDTH, 0)
			col.add_child(l)
		col.add_child(_spacer(6))
	col.add_child(_rule())
	_setup = _button("QUICK SETUP", 18)
	_setup.pressed.connect(func():
		close()
		setup_asked.emit())
	_go = _button("PLAYTESTING", 18)
	_go.pressed.connect(func():
		close()
		playtesting.emit())
	_tick = _button("", 18)
	_tick.pressed.connect(func():
		_hide = not _hide
		Game.save_setting("menu", "welcome_hidden", Version.number() if _hide else "")
		refresh())
	_back = _button("MAIN MENU", 18)
	_back.pressed.connect(close)
	for b in [_setup, _go, _back, _tick]:
		col.add_child(b)
		_chain.append(b)
	_link_chain()


func refresh() -> void:
	_tick.text = "DON'T SHOW THIS AGAIN   [%s]" % ("X" if _hide else "  ")


func open() -> void:
	visible = true
	refresh()
	_layout.call_deferred()  # (the wrapped lines' height comes a frame later)
	_chain[0].grab_focus.call_deferred()


# --- test ---

## --menu-test=<dir>:welcome --settings-file=<name>: the box as it opens (shot <dir>/welcome.png, windowed), the tick saved and taken
## back, PLAYTESTING opening that page, Esc closing it. Prints WELCOME TEST: PASS / FAIL.
func run_test(menu: Control, dir: String) -> void:
	var fails: Array = []
	if not Game._settings_file.contains("test_settings_"):
		print("WELCOME TEST: FAIL (needs --settings-file=<name>: never the real settings)")
		return
	if due():
		fails.append("due in a test run")  # (it must never sit over another test's menu)
	open()
	await get_tree().create_timer(2.0).timeout
	if DisplayServer.get_name() != "headless":
		DirAccess.make_dir_recursive_absolute(dir)
		get_viewport().get_texture().get_image().save_png(dir.path_join("welcome.png"))
	_tick.pressed.emit()
	if String(Game.get_setting("menu", "welcome_hidden", "")) != Version.number():
		fails.append("DON'T SHOW THIS AGAIN wasn't saved")
	_tick.pressed.emit()
	if String(Game.get_setting("menu", "welcome_hidden", "")) != "":
		fails.append("the tick didn't come off")
	_go.pressed.emit()
	await get_tree().create_timer(0.2).timeout
	if visible or menu._page != "playtest":
		fails.append("PLAYTESTING went to %s" % menu._page)
	open()
	var esc := InputEventAction.new()
	esc.action = "ui_cancel"
	esc.pressed = true
	Input.parse_input_event(esc)
	await get_tree().create_timer(0.2).timeout
	if visible:
		fails.append("Esc didn't close it")
	print("WELCOME TEST: %s %s" % ["PASS" if fails.is_empty() else "FAIL", str(fails)])
