class_name IgpuPage
extends GfxOptions
## THE INTEGRATED GRAPHICS POPUP (the Developer 2026-12-23: "maybe add a popup to integrated graphics users that its nuts to be
## playing this game on integrated graphics and good luck"): a joke, once ever, over the main menu of a release build, before
## the WELCOME message. Never in a run from the project folder, nor in a test (--igpu-popup shows it there).
##
## A PC with a graphics card of its own that the game isn't using gets WRONG_* instead (the Developer 2026-12-23: "Add it"): one
## Windows setting may be all it needs.
##
## TEST: --menu-test=<dir>:igpu --settings-file=<name> [--igpu-popup --welcome] [--igpu-other=<card>] (the main menu): run_test
## below. --igpu-other: that card taken as the one Windows lists.

const TITLE := "Integrated graphics? You're nuts."
const LINES := [
	"This game puts thousands of BETA on screen, and you're running it on the chip inside your processor. We respect it.",
	"AUTO-CONFIGURE GRAPHICS on the main menu will find the settings that give you the best chance.",
	"Good luck, pilot.",
]
const BUTTON := "I'LL NEED IT"
const WRONG_TITLE := "You have a better graphics card than this."
const WRONG_LINES := [  # (%s: the chip in use, the other card)
	"The game is running on %s, the chip built into your processor, but Windows also lists %s.",
	"In Windows, open Settings > System > Display > Graphics, add the game, set it to High performance and restart the game.",
	"Then run AUTO-CONFIGURE GRAPHICS on the main menu to set the game up for that card.",
]
const WRONG_BUTTON := "GOT IT"
const WIDTH := 560.0
const SEEN_KEY := "igpu_popup_seen"

static var _done := false  # once a launch at most
var _title: Label
var _lines: Array[Label] = []


## Is it due? Asked once by the main menu as it opens.
static func due() -> bool:
	var first := not _done
	_done = true
	if "--igpu-popup" in OS.get_cmdline_user_args():
		return first
	return first and OS.has_feature("template") and not Game.automated() and not bool(Game.get_setting("menu", SEEN_KEY, false)) and AutoConfig._integrated()


## The graphics card this PC has besides the chip the game runs on ("": none). Windows only.
static func other_card() -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--igpu-other="):
			return a.get_slice("=", 1)
	if OS.get_name() != "Windows":
		return ""
	var reg := []
	OS.execute("reg", ["query", "HKLM\\SYSTEM\\CurrentControlSet\\Control\\Class\\{4d36e968-e325-11ce-bfc1-08002be10318}", "/s", "/v", "DriverDesc"], reg)  # (its exit code: 1 when it may not read a key)
	var pnp := []
	OS.execute("pnputil", ["/enum-devices", "/connected", "/class", "Display"], pnp)
	return pick_other("".join(reg), "".join(pnp), RenderingServer.get_video_adapter_name())


## `reg_text`: reg.exe's DriverDesc lines. `pnp_text`: pnputil's connected display devices (the registry keeps a card that was
## taken out; a Windows whose pnputil can't say, so `mine` isn't in it either: the registry's word is taken).
static func pick_other(reg_text: String, pnp_text: String, mine: String) -> String:
	for line in reg_text.split("\n"):
		if not line.contains("REG_SZ"):
			continue
		var n := line.get_slice("REG_SZ", 1).strip_edges()
		if AutoConfigLogic._re("nvidia|geforce|radeon|\\barc\\b").search(n.to_lower()) == null or n == mine \
				or AutoConfigLogic.integrated_gpu(RenderingDevice.DEVICE_TYPE_DISCRETE_GPU, "", n):
			continue
		if pnp_text.contains(n) or not pnp_text.contains(mine):
			return n
	return ""


func _build(col: VBoxContainer) -> void:
	col.custom_minimum_size = Vector2(WIDTH, 0)
	col.add_child(_label("// " + RenderingServer.get_video_adapter_name().to_upper(), 15, AMBER))
	col.add_child(_rule())
	_title = _label(TITLE, 26, Color(1.0, 0.93, 0.8))
	col.add_child(_title)
	col.add_child(_spacer(4))
	for i in LINES.size():
		var l := _label(LINES[i], 17, AMBER if i == LINES.size() - 1 else DIM)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size = Vector2(WIDTH, 0)
		col.add_child(l)
		_lines.append(l)
		col.add_child(_spacer(6))
	col.add_child(_rule())
	_back = _button(BUTTON, 18)
	_back.pressed.connect(close)
	col.add_child(_back)
	_chain.append(_back)
	_link_chain()


func refresh() -> void:
	pass  # (no rows)


func open() -> void:
	var other := other_card()
	_title.text = TITLE if other == "" else WRONG_TITLE
	_back.text = BUTTON if other == "" else WRONG_BUTTON
	for i in _lines.size():
		_lines[i].text = LINES[i] if other == "" else String(WRONG_LINES[i])
	if other != "":
		_lines[0].text = WRONG_LINES[0] % [RenderingServer.get_video_adapter_name(), other]
	print("MENU integrated graphics popup: %s" % (other if other != "" else "no other card"))
	visible = true
	Game.save_setting("menu", SEEN_KEY, true)
	_layout.call_deferred()  # (the wrapped lines' height comes a frame later)
	_back.grab_focus.call_deferred()


# --- test ---

## The popup as it opens (shot <dir>/igpu.png, windowed), remembered as seen, its button and Esc closing it.
## Prints IGPU TEST: PASS / FAIL.
func run_test(menu: Control, dir: String) -> void:
	var fails: Array = []
	if not Game._settings_file.contains("test_settings_"):
		print("IGPU TEST: FAIL (needs --settings-file=<name>: never the real settings)")
		return
	if due():
		fails.append("due in a test run")
	if "--igpu-popup" in OS.get_cmdline_user_args():  # (as a player gets it: with --welcome, that message comes after it)
		if not visible or menu.welcome.visible:
			fails.append("the menu didn't open on it alone")
		close()
		if menu.welcome.visible != ("--welcome" in OS.get_cmdline_user_args()):
			fails.append("WELCOME after it: %s" % menu.welcome.visible)
		menu.welcome.close()
	var intel := "Intel(R) Iris(R) Xe Graphics"
	var two := "    DriverDesc    REG_SZ    %s\r\n    DriverDesc    REG_SZ    NVIDIA GeForce RTX 3050 Laptop GPU\r\n" % intel
	for c in [[two, intel + "\r\nNVIDIA GeForce RTX 3050 Laptop GPU\r\n", "NVIDIA GeForce RTX 3050 Laptop GPU"],  # both there
			[two, intel + "\r\n", ""],  # the card was taken out
			[two, "", "NVIDIA GeForce RTX 3050 Laptop GPU"],  # an old pnputil
			["    DriverDesc    REG_SZ    %s\r\n    DriverDesc    REG_SZ    Meta Virtual Monitor\r\n    DriverDesc    REG_SZ    AMD Radeon(TM) Graphics\r\n" % intel, "", ""]]:
		var got := pick_other(c[0], c[1], intel)
		if got != c[2]:
			fails.append("other card '%s', not '%s'" % [got, c[2]])
	Game.save_setting("menu", SEEN_KEY, false)
	var shut := [0]
	closed.connect(func(): shut[0] += 1)
	open()
	await get_tree().create_timer(2.0).timeout
	if DisplayServer.get_name() != "headless":
		DirAccess.make_dir_recursive_absolute(dir)
		get_viewport().get_texture().get_image().save_png(dir.path_join("igpu.png"))
	if (_title.text == WRONG_TITLE) != (other_card() != ""):
		fails.append("the wrong words: %s" % _title.text)
	if not bool(Game.get_setting("menu", SEEN_KEY, false)):
		fails.append("not remembered as seen")
	_back.pressed.emit()
	if visible:
		fails.append("the button didn't close it")
	open()
	var esc := InputEventAction.new()
	esc.action = "ui_cancel"
	esc.pressed = true
	Input.parse_input_event(esc)
	await get_tree().create_timer(0.2).timeout
	if visible:
		fails.append("Esc didn't close it")
	if shut[0] != 2:
		fails.append("closed %d times, not 2 (the WELCOME message opens on it)" % shut[0])
	print("IGPU TEST: %s %s" % ["PASS" if fails.is_empty() else "FAIL", str(fails)])
