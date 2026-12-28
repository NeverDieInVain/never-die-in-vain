class_name PadInput
extends Node
## THE CONTROLLER (the Developer 2026-12-12: "add an option for whatever typical game controller and allow people to map inputs").
## Plug one in and it works: Xbox, PlayStation, Switch and whatever else Godot knows. A layer over the game's own actions: a
## button here presses the same InputMap action its key does, so nothing else in the game cares which it was.
##   IN A SORTIE   left stick: move (analog: fwd / back / left / right).  Right stick: aim, sent on as mouse movement, so zoom,
##                 free look, the blade cursor and formation lock all work as with a mouse.  Each button: its action (DEFAULTS,
##                 remapped on PadPage).  QUICK (A): the QUICK MENU (scripts/quick_menu.gd), every lesser switch in one list.
##                 QUICK HELD (WHEEL_HOLD s) is the RADIO WHEEL instead (the Developer 2026-12-23): the aiming stick points at a choice (it
##                 doesn't aim while the wheel's up) or the D-pad steps round, A picks, B goes back a ring, then shuts it.
##   EVERYWHERE ELSE  (menus, the base, the debrief) the D-pad / left stick walk the menus (Godot's own ui_ actions), A picks, the
##                 rest stand in for keys (MENU_KEYS), and the right stick moves the mouse cursor, RT / LT its buttons.
##   START         is Esc, always (never remapped).
## One button an action, one action a button: giving a button away swaps the two. A trigger's code is AXIS + its axis.
## Saved in the settings file: [pad] the options, [pad_buttons] the buttons that aren't the default. This PC's only.
##
## TESTS: --pad-test=<dir> in a sortie (run_test below; with --settings-file=<name>); --menu-test=<dir>:pad (PadPage.run_test).
## Any other test run ignores a real controller (a drifting stick mustn't fly it).

signal pressed(code: int)  # any button, wherever (PadPage's "last button")

const DEVICE := 77  # the device number on the mouse events made here (looks())
const AXIS := 100
const MENU := JOY_BUTTON_START
const QUICK := "quick_menu"
const DEFAULTS := {
	"quick_menu": JOY_BUTTON_A, "descend": JOY_BUTTON_B, "reload": JOY_BUTTON_X, "stance": JOY_BUTTON_Y,
	"jump": JOY_BUTTON_LEFT_SHOULDER, "boost": JOY_BUTTON_RIGHT_SHOULDER,
	"fire_l": AXIS + JOY_AXIS_TRIGGER_LEFT, "fire_r": AXIS + JOY_AXIS_TRIGGER_RIGHT,
	"dodge": JOY_BUTTON_LEFT_STICK, "zoom": JOY_BUTTON_RIGHT_STICK,
	"assist": JOY_BUTTON_DPAD_UP, "chaff": JOY_BUTTON_DPAD_DOWN, "roll_left": JOY_BUTTON_DPAD_LEFT, "roll_right": JOY_BUTTON_DPAD_RIGHT,
	"tactical_map": JOY_BUTTON_BACK,
}
## Never on PadPage: typing needs a keyboard, "restart" goes with RELOAD (they share R on the keyboard too), a stick moves you.
const NOT_HERE := ["chat", "restart", "fwd", "back", "left", "right"]
const ALSO := {"reload": "restart"}
## Out of a sortie: what a button stands in for (A only while nothing on screen has the focus).
const MENU_KEYS := {JOY_BUTTON_A: KEY_SPACE, JOY_BUTTON_B: KEY_ESCAPE, JOY_BUTTON_X: KEY_E, JOY_BUTTON_Y: KEY_R,
	JOY_BUTTON_LEFT_SHOULDER: KEY_SHIFT, JOY_BUTTON_RIGHT_SHOULDER: KEY_Q, JOY_BUTTON_BACK: KEY_TAB}
const DPAD := [JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT]
const ZONES := {"SMALL": 0.08, "MEDIUM": 0.16, "LARGE": 0.28}
## code: [Xbox, PlayStation, Switch] (Godot's A is the bottom button whatever is printed on it)
const NAMES := {
	JOY_BUTTON_A: ["A", "CROSS", "B"], JOY_BUTTON_B: ["B", "CIRCLE", "A"], JOY_BUTTON_X: ["X", "SQUARE", "Y"], JOY_BUTTON_Y: ["Y", "TRIANGLE", "X"],
	JOY_BUTTON_BACK: ["VIEW", "SHARE", "MINUS"], JOY_BUTTON_GUIDE: ["XBOX", "PS", "HOME"], JOY_BUTTON_START: ["START", "OPTIONS", "PLUS"],
	JOY_BUTTON_LEFT_STICK: ["L3", "L3", "L3"], JOY_BUTTON_RIGHT_STICK: ["R3", "R3", "R3"],
	JOY_BUTTON_LEFT_SHOULDER: ["LB", "L1", "L"], JOY_BUTTON_RIGHT_SHOULDER: ["RB", "R1", "R"],
	JOY_BUTTON_DPAD_UP: ["D-PAD UP", "D-PAD UP", "D-PAD UP"], JOY_BUTTON_DPAD_DOWN: ["D-PAD DOWN", "D-PAD DOWN", "D-PAD DOWN"],
	JOY_BUTTON_DPAD_LEFT: ["D-PAD LEFT", "D-PAD LEFT", "D-PAD LEFT"], JOY_BUTTON_DPAD_RIGHT: ["D-PAD RIGHT", "D-PAD RIGHT", "D-PAD RIGHT"],
	JOY_BUTTON_MISC1: ["SHARE", "MIC", "CAPTURE"], JOY_BUTTON_PADDLE1: ["P1", "P1", "P1"], JOY_BUTTON_PADDLE2: ["P3", "P3", "P3"],
	JOY_BUTTON_PADDLE3: ["P2", "P2", "P2"], JOY_BUTTON_PADDLE4: ["P4", "P4", "P4"], JOY_BUTTON_TOUCHPAD: ["TOUCHPAD", "TOUCHPAD", "TOUCHPAD"],
	AXIS + JOY_AXIS_TRIGGER_LEFT: ["LT", "L2", "ZL"], AXIS + JOY_AXIS_TRIGGER_RIGHT: ["RT", "R2", "ZR"],
}
const PULL := Vector2(0.25, 0.4)  # a trigger lets go under x, is pulled over y
const WAKE := 0.5  # a stick pushed this far takes over from the keyboard (a drifting one never does)
const WHEEL_HOLD := 0.35  # s of the quick menu's button held: the radio wheel
const POINT := 0.5  # the stick this far over points at a choice on the wheel
const STEP_IN := 0.12  # a stick's part along one way counts from here
const YAW := deg_to_rad(30.0)  # a second, for each step of AIM SPEED, the stick hard over
const PITCH_K := 0.6
const CURVE := 1.8
const CURSOR := 0.9  # of the window's height a second: the right stick's mouse cursor

static var me: PadInput
static var using := false  # the last thing touched was the controller: the key hints name its buttons (KeyBinds.short)
static var kind := 0  # 0 Xbox, 1 PlayStation, 2 Switch: which names
static var binds := {}  # action -> code (no entry: on no button)
static var on := true
static var speed := 5  # 1..10
static var invert := false
static var swap_sticks := false
static var zone := "MEDIUM"

var quick: QuickMenu
var capture := Callable()  # PadPage waiting for a button: it gets the next one
var device := 0
var _ax := {}  # axis -> value
var _down := {}  # code -> what to do when it's let go (a Callable)
var _walk := {}  # the movement actions the stick holds
var _fly := false
var _hold := -1  # the quick menu's button, down since it opened the menu
var _hold_t := 0.0
var _aim_off := false  # the aiming stick is the wheel's till it's let go
var _told := false
var _test := ""


static func setup(parent: Node) -> void:
	load_settings()
	me = PadInput.new()
	me.name = "PadInput"
	parent.add_child(me)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var layer := CanvasLayer.new()
	layer.layer = 5
	add_child(layer)
	quick = QuickMenu.new()
	layer.add_child(quick)
	Input.joy_connection_changed.connect(_plugged)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--pad-test="):
			_test = a.substr(11)
			run_test.call_deferred(_test)
		elif a.begins_with("--menu-test=") and a.ends_with(":pad"):
			_test = a


# --- settings and buttons ---

static func load_settings() -> void:
	on = bool(Game.get_setting("pad", "on", true))
	speed = clampi(int(Game.get_setting("pad", "speed", 5)), 1, 10)
	invert = bool(Game.get_setting("pad", "invert", false))
	swap_sticks = bool(Game.get_setting("pad", "swap_sticks", false))
	zone = String(Game.get_setting("pad", "zone", "MEDIUM"))
	if not ZONES.has(zone):
		zone = "MEDIUM"
	binds = DEFAULTS.duplicate()
	var cf := ConfigFile.new()
	if cf.load(Game._settings_file) == OK and cf.has_section("pad_buttons"):
		for a in cf.get_section_keys("pad_buttons"):
			var c := int(cf.get_value("pad_buttons", a, -1))
			if a != QUICK and not KeyBinds.defaults().has(a) or c == MENU:
				continue
			if c < 0:
				binds.erase(a)
			else:
				binds[a] = c


static func save_option(key: String, v: Variant) -> void:
	match key:
		"on":
			on = v
		"speed":
			speed = v
		"invert":
			invert = v
		"swap_sticks":
			swap_sticks = v
		"zone":
			zone = v
	Game.save_setting("pad", key, v)
	if not on and me != null:
		me.let_go()
		_use(false)


static func _save_binds() -> void:
	var cf := ConfigFile.new()
	cf.load(Game._settings_file)
	if cf.has_section("pad_buttons"):
		cf.erase_section("pad_buttons")
	for a in actions():
		if code_of(a) != int(DEFAULTS.get(a, -1)):
			cf.set_value("pad_buttons", a, code_of(a))
	cf.save(Game._settings_file)
	KeyBinds.bump()


## Every action a button can have, the quick menu first.
static func actions() -> Array:
	var out: Array = [QUICK]
	for a in KeyBinds.defaults():
		if not a in NOT_HERE:
			out.append(a)
	return out


static func action_name(a: String) -> String:
	return "QUICK MENU" if a == QUICK else KeyBinds.action_name(a)


## An action's button (-1: none; the quick menu has most of those).
static func code_of(a: String) -> int:
	return int(binds.get(a, -1))


static func action_on(code: int) -> String:
	for a in binds:
		if int(binds[a]) == code:
			return a
	return ""


## Put an action on a button. The action that had it takes the old one (or none). Returns that action ("": nobody had it).
static func bind(a: String, code: int) -> String:
	var other := action_on(code)
	var old := code_of(a)
	if other == a:
		return ""
	if other != "":
		if old >= 0:
			binds[other] = old
		else:
			binds.erase(other)
	binds[a] = code
	_save_binds()
	return other


static func unbind(a: String) -> void:
	binds.erase(a)
	_save_binds()


static func reset_all() -> void:
	binds = DEFAULTS.duplicate()
	_save_binds()


static func code_name(code: int) -> String:
	if code < 0:
		return "-"
	if NAMES.has(code):
		return String(NAMES[code][kind])
	return "BUTTON %d" % code if code < AXIS else "AXIS %d" % (code - AXIS)


## An action's button for the HUD's [ ] hints: KeyBinds.short() asks here while the controller is in use.
static func short(a: String) -> String:
	if a == "restart":
		a = "reload"
	var c := code_of(a)
	if c >= 0:
		return code_name(c)
	return "QUICK MENU" if QuickMenu.has(a) else "--"


## The first controller's own name ("": none plugged in).
static func pad_name() -> String:
	var p := Input.get_connected_joypads()
	return Input.get_joy_name(p[0]) if not p.is_empty() else ""


## An action's button in two letters, for the HUD's little boxes ("": on none).
static func tiny(a: String) -> String:
	var c := code_of(a)
	return {JOY_BUTTON_DPAD_UP: "\u2191", JOY_BUTTON_DPAD_DOWN: "\u2193", JOY_BUTTON_DPAD_LEFT: "\u2190", JOY_BUTTON_DPAD_RIGHT: "\u2192"}.get(c,
		code_name(c).left(2)) if c >= 0 else ""


static var _keys: RegEx

## A message on the HUD written for the keys ("[5] SHEATHE", "LMB CUT"), in this controller's buttons while it's in use (Hud.toast).
static func keys(t: String) -> String:
	if not using or not (t.contains("[") or t.contains("MB")):
		return t
	if _keys == null:
		_keys = RegEx.create_from_string("\\[(5|H|F|9|MMB)( \\+ [A-Z%s /]+)?\\]|\\b(LMB|RMB)\\b")
	var out := ""
	var at := 0
	for m in _keys.search_all(t):
		var k := m.get_string(1)
		out += t.substr(at, m.get_start() - at) + (short("fire_l" if m.get_string(3) == "LMB" else "fire_r") if k == "" else
			"[%s]" % short({"5": "sword", "H": "holster", "F": "formation", "9": "jump_style", "MMB": "grip"}[k]))
		at = m.get_end()
	return out + t.substr(at)


static var _words: RegEx
static var _word := {}
static var _words_v := -1

## A training hint written for the keyboard ("SPACE / C  climb - dive"), in this controller's buttons while it's in use.
static func words(t: String) -> String:
	if not using:
		return t
	if _words_v != KeyBinds.version:
		_words_v = KeyBinds.version
		var menu := "%s  QUICK MENU" % code_name(code_of(QUICK))
		_word = {"hold H + LEFT and RIGHT CLICK": menu, "LEFT / RIGHT CLICK": short("fire_l") + " / " + short("fire_r"),
			"W / A / S / D": "LEFT STICK", "W / S": "LEFT STICK", "A / D": "LEFT STICK SIDEWAYS", "WASD": "LEFT STICK",
			"W": "STICK UP", "S": "STICK DOWN", "A": "STICK LEFT", "D": "STICK RIGHT", "WHEEL": "LEFT STICK", "MOUSE": "RIGHT STICK"}
		for k in [["LEFT CLICK", "fire_l"], ["RIGHT CLICK", "fire_r"], ["LEFT ALT", "dodge"], ["SPACE", "jump"], ["SHIFT", "boost"], ["CTRL", "stance"],
				["Q", "roll_left"], ["E", "roll_right"], ["C", "descend"], ["X", "assist"], ["Y", "chaff"], ["R", "reload"], ["T", "weapon_toggle"],
				["G", "alt_weapon"], ["J", "eject"], ["F", "formation"], ["5", "sword"], ["6", "radio_wheel"]]:
			_word[k[0]] = short(k[1]) if code_of(k[1]) >= 0 else menu
		var long := _word.keys()
		long.sort_custom(func(a: String, b: String): return a.length() > b.length())
		_words = RegEx.create_from_string("(?<![\\w-])(" + "|".join(long.map(func(w: String): return ("^" + w) if w in ["5", "6"] else w.replace("+", "\\+"))) + ")(?![\\w-])")
	var out := ""
	var at := 0
	for m in _words.search_all(t):
		out += t.substr(at, m.get_start() - at) + String(_word[m.get_string(1)])
		at = m.get_end()
	return out + t.substr(at)


## The controls card (F1, or the quick menu's CONTROLS CARD) while the controller is in use: [what, how] lines (ControlsCard draws it: scripts/controls_card.gd).
static func card() -> Array:
	var b := func(list: Array) -> String:
		var out: Array = []
		for p in list:
			if code_of(p[0]) >= 0:
				out.append("%s: %s" % [short(p[0]), p[1]])
		return "   ".join(out)
	var out := [
		["STICKS", "%s: move   %s: aim" % ["RIGHT" if swap_sticks else "LEFT", "LEFT" if swap_sticks else "RIGHT"]],
		["FLYING", b.call([["jump", "climb / jump"], ["descend", "descend (twice: cut the units)"], ["boost", "boost"]])],
		["", b.call([["stance", "NOE flight"], ["assist", "jump mode + terrain assist"]])],
		["", b.call([["dodge", "hard dash, the way the stick points"]])],
		["", b.call([["roll_left", "roll / hop left"], ["roll_right", "roll / hop right"]])],
		["WEAPONS", b.call([["fire_l", "left hand"], ["fire_r", "right hand"], ["reload", "reload"], ["chaff", "chaff"]])],
		["VIEW", b.call([["zoom", "optical zoom"], ["tactical_map", "tactical map (hold)"], ["freelook", "free look (hold)"]])],
		["QUICK MENU", "%s: every other switch (safeties, screens, cameras, sword, radio, eject ...)" % short(QUICK)],
		["RADIO WHEEL", "hold %s, then point with the %s stick   %s: say it   %s: back" % [short(QUICK), "left" if swap_sticks else "right", code_name(JOY_BUTTON_A), code_name(JOY_BUTTON_B)]],
		["", "D-pad: choose and turn the page   %s: do it   %s: close it" % [code_name(JOY_BUTTON_A), code_name(JOY_BUTTON_B)]],
		["GAME MENU", "%s.  Change the buttons: SETTINGS > CONTROLLER" % code_name(MENU)],
	]
	return out.filter(func(r): return r[1] != "")


# --- where we are ---

## The mission on screen (null: the menus, the base).
static func mission() -> Node:
	var w = RadioWheel.live  # (every mission has one, and it knows its mission)
	if w == null or not is_instance_valid(w) or not w.is_inside_tree():
		return null
	return w.main


## The player has the machine (or their legs) under them: nothing paused, open, or being typed into.
func flying() -> bool:
	var m = mission()
	if m == null or m.player == null or get_tree().paused or (m.pause_menu != null and m.pause_menu.is_open):
		return false
	return m.hud != null and m.hud.results.is_empty() and get_viewport().gui_get_focus_owner() == null


## A mouse movement that may steer: the captured mouse's, or the stick's (made here).
static func looks(e: InputEvent) -> bool:
	return Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or e.device == DEVICE


## Is this action held down on the controller? (PilotMech._held asks for the boost.)
static func holds(action: String) -> bool:
	return me != null and me._down.has(code_of(action))


func _live() -> bool:
	return on and (_test != "" or (not Game.automated() and get_window().has_focus()))


# --- events in ---

func _input(e: InputEvent) -> void:
	if e is InputEventJoypadButton or e is InputEventJoypadMotion:
		if not _live():
			get_viewport().set_input_as_handled()  # (switched off, another window in front, a test: nothing moves)
			return
		device = e.device
		if e is InputEventJoypadButton:
			_button(e.button_index, e.pressed)
		else:
			_axis(e.axis, e.axis_value)
	elif using and e.is_pressed() and not e.has_meta("pad") and e.device != DEVICE and (e is InputEventKey or e is InputEventMouseButton):
		let_go()
		_use(false)


func _axis(axis: int, v: float) -> void:
	_ax[axis] = v
	if axis < JOY_AXIS_TRIGGER_LEFT:
		if absf(v) > WAKE:
			_use(true)
		if flying() or capture.is_valid() or axis >= JOY_AXIS_RIGHT_X:
			get_viewport().set_input_as_handled()  # (else the left stick walks the menus: Godot's ui_ actions)
		return
	var was := _down.has(AXIS + axis)
	if was and v < PULL.x or not was and v > PULL.y:
		_button(AXIS + axis, not was)
	else:
		get_viewport().set_input_as_handled()


func _button(code: int, down: bool) -> void:
	if not down:
		var up: Callable = _down.get(code, Callable())
		_down.erase(code)
		if up.is_valid():
			get_viewport().set_input_as_handled()
			up.call()
		return
	if _down.has(code):
		return
	_use(true)
	pressed.emit(code)
	if capture.is_valid():
		get_viewport().set_input_as_handled()
		_down[code] = func(): pass
		capture.call(code)
	elif code == MENU:
		_stand_in(code, KEY_ESCAPE)
	elif flying():
		get_viewport().set_input_as_handled()
		_down[code] = func(): pass
		_press_flying(code)
	else:
		_press_menu(code)


func _press_flying(code: int) -> void:
	var m = mission()
	var wheel: RadioWheel = RadioWheel.live
	if wheel.step != 0 and action_on(code) != "radio_wheel" and (code in DPAD or code == JOY_BUTTON_A or code == JOY_BUTTON_B):  # (its own button shuts it)
		match code:
			JOY_BUTTON_A:
				wheel.pad(0)
			JOY_BUTTON_B:
				wheel.pad_back()
			_:
				wheel.pad(1 if code in [JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_RIGHT] else -1)
		return
	if quick.visible and quick.press(code):
		return
	if m.hud.tac != null and m.hud.tac.held and code in [JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN]:  # (the tactical map's zoom)
		_click(MOUSE_BUTTON_WHEEL_UP if code == JOY_BUTTON_DPAD_UP else MOUSE_BUTTON_WHEEL_DOWN, true)
		return
	var a := action_on(code)
	if a == QUICK:
		quick.toggle()
		_hold = code if quick.visible else -1
		_hold_t = 0.0
	elif a != "":
		act(a, true)
		_down[code] = func(): act(a, false)


func _press_menu(code: int) -> void:
	if code == AXIS + JOY_AXIS_TRIGGER_RIGHT or code == AXIS + JOY_AXIS_TRIGGER_LEFT:  # the cursor's buttons
		var b := MOUSE_BUTTON_LEFT if code == AXIS + JOY_AXIS_TRIGGER_RIGHT else MOUSE_BUTTON_RIGHT
		get_viewport().set_input_as_handled()
		_click(b, true)
		_down[code] = func(): _click(b, false)
		return
	var m = mission()
	var focus := get_viewport().gui_get_focus_owner()
	if m != null and not m.hud.results.is_empty() and not m.pause_menu.is_open and focus == null:  # the debrief
		var a: String = {JOY_BUTTON_A: "restart", JOY_BUTTON_X: "restart", JOY_BUTTON_Y: "replay"}.get(code, "")
		if a != "":
			get_viewport().set_input_as_handled()
			act(a, true)
			_down[code] = func(): act(a, false)
			return
	if code == JOY_BUTTON_A and focus != null:
		_stand_in(code, KEY_ENTER)  # (press what has the focus)
	elif MENU_KEYS.has(code):
		_stand_in(code, MENU_KEYS[code])


# --- events out ---

## A button that is a key: Esc, E ... down now, up with the button.
func _stand_in(code: int, k: Key) -> void:
	get_viewport().set_input_as_handled()
	key(k, true)
	_down[code] = func(): key(k, false)


static func key(k: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.physical_keycode = k
	e.pressed = down
	e.set_meta("pad", true)
	Input.parse_input_event(e)


static func act(a: String, down: bool) -> void:
	for n in [a, ALSO.get(a, "")]:
		if n != "" and InputMap.has_action(n):
			var e := InputEventAction.new()
			e.action = n
			e.pressed = down
			e.strength = 1.0 if down else 0.0
			Input.parse_input_event(e)


## Press and let go (the quick menu): down long enough for what reads it a tick at a time.
func tap(a: String) -> void:
	act(a, true)
	get_tree().create_timer(0.12).timeout.connect(func(): act(a, false))


func _click(b: MouseButton, down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.device = DEVICE
	e.button_index = b
	e.pressed = down
	e.position = get_viewport().get_mouse_position() * UiScale.k  # (the window's own pixels, as a real mouse's)
	e.global_position = e.position
	if down and b <= MOUSE_BUTTON_RIGHT:
		e.button_mask = (MOUSE_BUTTON_MASK_LEFT if b == MOUSE_BUTTON_LEFT else MOUSE_BUTTON_MASK_RIGHT) as int
	Input.parse_input_event(e)


# --- the sticks, every frame ---

func _stick(x: JoyAxis, y: JoyAxis) -> Vector2:
	var v := Vector2(_ax.get(x, 0.0), _ax.get(y, 0.0))
	var dead: float = ZONES[zone]
	var l := v.length()
	return v / l * minf((l - dead) / (0.96 - dead), 1.0) if l > dead else Vector2.ZERO


func _process(dt: float) -> void:
	if not using:
		return
	if not _live():
		let_go()
		return
	var fly := flying()
	if _hold >= 0:
		_hold_t += dt
		if not fly or not quick.visible or not _down.has(_hold):
			_hold = -1
		elif _hold_t >= WHEEL_HOLD:
			_hold = -1
			quick.close()
			RadioWheel.live.open()
	if fly != _fly:
		_fly = fly
		let_go()
		if fly and not _told:
			_told = true
			mission().hud.toast("%s: QUICK MENU (HOLD: RADIO WHEEL)     %s: GAME MENU" % [code_name(code_of(QUICK)), code_name(MENU)], 5.0)
	var l := _stick(JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y)
	var r := _stick(JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y)
	if fly and swap_sticks:
		var s := l
		l = r
		r = s
	if fly:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and _test == "":
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		for w in [["right", l.x], ["left", -l.x], ["back", l.y], ["fwd", -l.y]]:
			if w[1] > STEP_IN:
				Input.action_press(w[0], w[1])
				_walk[w[0]] = true
			elif _walk.has(w[0]):
				_walk.erase(w[0])
				Input.action_release(w[0])
	if fly and RadioWheel.live.step != 0:
		_aim_off = true
		if r.length() > POINT:
			RadioWheel.live.point(r)
		return
	if r == Vector2.ZERO:
		_aim_off = false
		return
	if fly and _aim_off:
		return  # (still over from the pick: the view doesn't swing off)
	if fly:
		var rate := r.normalized() * pow(r.length(), CURVE) * YAW * float(speed)
		var e := InputEventMouseMotion.new()
		e.device = DEVICE
		e.relative = Vector2(rate.x, rate.y * PITCH_K * (-1.0 if invert else 1.0)) * dt / PilotMech.MOUSE_SENS
		e.screen_relative = e.relative
		e.position = get_viewport().get_visible_rect().size * 0.5 * UiScale.k  # (the window's own pixels, as a real mouse's)
		e.global_position = e.position
		Input.parse_input_event(e)
	elif _test == "":
		Input.warp_mouse((get_viewport().get_mouse_position() + r * CURSOR * get_viewport().get_visible_rect().size.y * dt) * UiScale.k)


## Everything the controller holds, let go (a menu opens, the window loses the focus, the keyboard takes over).
func let_go() -> void:
	for w in _walk:
		Input.action_release(w)
	_walk.clear()
	var held := _down.values()
	_down.clear()
	for up: Callable in held:
		if up.is_valid():
			up.call()


static func _use(b: bool) -> void:
	if b:
		var n := Input.get_joy_name(me.device).to_lower()
		var k := 0
		for w in ["ps3", "ps4", "ps5", "dualsense", "dualshock", "playstation", "sony"]:
			if n.contains(w):
				k = 1
		for w in ["nintendo", "switch", "joy-con"]:
			if n.contains(w):
				k = 2
		if using and k == kind:
			return
		kind = k
	elif not using:
		return
	using = b
	KeyBinds.bump()  # (the hints on screen: its buttons, or the keys)


func _plugged(dev: int, there: bool) -> void:
	LogBatch.out("PAD %d %s: %s" % [dev, "plugged in" if there else "gone", Input.get_joy_name(dev) if there else ""])
	if there or not using or dev != device:
		return
	_ax.clear()
	let_go()
	if _live() and flying() and not Net.online():  # (it came loose or ran flat mid-fight: the game menu, so you're paused)
		key(KEY_ESCAPE, true)
		key(KEY_ESCAPE, false)


# --- test ---

static func feed(code: int, v: float) -> void:
	var e: InputEvent
	if code >= AXIS:
		e = InputEventJoypadMotion.new()
		e.axis = (code - AXIS) as JoyAxis
		e.axis_value = v
	else:
		e = InputEventJoypadButton.new()
		e.button_index = code as JoyButton
		e.pressed = v > 0.5
	Input.parse_input_event(e)


func _tap_test(code: int, hold := 0.1) -> void:
	feed(code, 1.0)
	await get_tree().create_timer(hold).timeout
	feed(code, 0.0)
	await get_tree().create_timer(0.15).timeout


func _shot(dir: String, n: String) -> void:
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		DirAccess.make_dir_recursive_absolute(dir)
		get_viewport().get_texture().get_image().save_png(dir.path_join("pad_%s.png" % n))


## --pad-test=<dir> --settings-file=<name> in a sortie: made-up controller events, start to finish: the sticks, the triggers, held
## buttons, the quick menu and what it switches, the radio wheel, the tactical map, the game menu, a swapped button, the hints.
## Shots <dir>/pad_*.png (windowed). Prints PAD TEST: PASS / FAIL and quits.
func run_test(dir: String) -> void:
	var fails: Array = []
	if not Game._settings_file.contains("test_settings_"):
		print("PAD TEST: FAIL (needs --settings-file=<name>: never the real settings)")
		get_tree().quit()
		return
	reset_all()
	var t0 := Time.get_ticks_msec()
	while not (flying() and mission().player.input_enabled and mission().player.phase == "mech" and mission().mission_t > 2.0):
		if flying() and mission().mission_t > 1.0:
			mission().player.input_enabled = true  # (off in a test run: main.gd)
		await get_tree().create_timer(0.25).timeout
		if Time.get_ticks_msec() - t0 > 120000:
			print("PAD TEST: FAIL (no sortie to fly after 120 s)")
			get_tree().quit()
			return
	var m = mission()
	var p = m.player
	var wait := func(s: float): await get_tree().create_timer(s).timeout
	# the left stick: full, then half
	feed(AXIS + JOY_AXIS_LEFT_Y, -1.0)
	await wait.call(0.4)
	if not using or Input.get_action_strength("fwd") < 0.99:
		fails.append("left stick up: fwd %.2f, using %s" % [Input.get_action_strength("fwd"), using])
	feed(AXIS + JOY_AXIS_LEFT_Y, -0.55)
	await wait.call(0.2)
	var half := Input.get_action_strength("fwd")
	if half < 0.3 or half > 0.7:
		fails.append("the stick half way: fwd %.2f" % half)
	feed(AXIS + JOY_AXIS_LEFT_Y, 0.0)
	await wait.call(0.2)
	if Input.is_action_pressed("fwd"):
		fails.append("fwd still held with the stick let go")
	# the right stick: right turns right, down looks down
	var yaw0: float = p.yaw_target
	var pit0: float = p.aim_pitch
	feed(AXIS + JOY_AXIS_RIGHT_X, 0.9)
	await wait.call(0.5)
	feed(AXIS + JOY_AXIS_RIGHT_X, 0.0)
	var turned := wrapf(p.yaw_target - yaw0, -PI, PI)
	feed(AXIS + JOY_AXIS_RIGHT_Y, 0.9)
	await wait.call(0.3)
	feed(AXIS + JOY_AXIS_RIGHT_Y, 0.0)
	if turned > -0.1 or p.aim_pitch >= pit0:
		fails.append("right stick: turned %.0f deg, pitch %.1f deg" % [rad_to_deg(turned), rad_to_deg(p.aim_pitch - pit0)])
	print("PAD TEST sticks: half %.2f, turned %.0f deg in 0.5 s, pitch %.0f deg in 0.3 s" % [half, rad_to_deg(turned), rad_to_deg(p.aim_pitch - pit0)])
	# held buttons
	for h in [["fire_l", AXIS + JOY_AXIS_TRIGGER_LEFT], ["jump", JOY_BUTTON_LEFT_SHOULDER], ["boost", JOY_BUTTON_RIGHT_SHOULDER], ["descend", JOY_BUTTON_B]]:
		feed(h[1], 1.0)
		await wait.call(0.15)
		var held: bool = p._held(h[0], "") if h[0] == "boost" else Input.is_action_pressed(h[0])
		feed(h[1], 0.0)
		await wait.call(0.15)
		if not held or Input.is_action_pressed(h[0]):
			fails.append("%s: held %s, still down after %s" % [h[0], held, Input.is_action_pressed(h[0])])
	# the quick menu: a safety, then the screens' page and the sensor feed, then B shuts it (and nothing dives)
	var was_safe: bool = m.weapons.safe["arms"]
	await _tap_test(JOY_BUTTON_A)
	if not quick.visible:
		fails.append("A didn't open the quick menu")
	await _shot(dir, "quick_weapons")
	await _tap_test(JOY_BUTTON_A)
	if m.weapons.safe["arms"] == was_safe:
		fails.append("the quick menu's first row didn't switch the arm safety")
	await _tap_test(JOY_BUTTON_DPAD_UP)  # (off the top: the last row)
	await _tap_test(JOY_BUTTON_DPAD_DOWN)
	if quick.row != 0:
		fails.append("up then down from the first row: row %d" % quick.row)
	await _tap_test(JOY_BUTTON_DPAD_RIGHT)
	await _tap_test(JOY_BUTTON_DPAD_RIGHT)
	var feed0: bool = m.feed_off
	if quick.picked() != "feed":
		fails.append("the screens' page doesn't start with the sensor feed: %s" % quick.picked())
	await _tap_test(JOY_BUTTON_A)
	if m.feed_off == feed0:
		fails.append("the quick menu didn't switch the sensor feed")
	await _shot(dir, "quick_screens")
	await _tap_test(JOY_BUTTON_A)
	feed(JOY_BUTTON_B, 1.0)
	await wait.call(0.1)
	if quick.visible or Input.is_action_pressed("descend"):
		fails.append("B: menu open %s, descend %s" % [quick.visible, Input.is_action_pressed("descend")])
	feed(JOY_BUTTON_B, 0.0)
	await wait.call(0.1)
	# every row of every page: one that does nothing at all is a mistake in the table
	for pg in QuickMenu.PAGES:
		for r in pg[1]:
			if not r[0] in ["holster", "drop_l", "drop_r"] and not InputMap.has_action(r[0]):
				fails.append("quick menu: no such action %s" % r[0])
	# the radio wheel from its row
	await _tap_test(JOY_BUTTON_A)
	quick.go("radio_wheel")
	await _tap_test(JOY_BUTTON_A)
	if RadioWheel.live.step == 0 or quick.visible:
		fails.append("the radio wheel didn't open (step %d)" % RadioWheel.live.step)
	var hl0: int = RadioWheel.live.hl
	await _tap_test(JOY_BUTTON_DPAD_DOWN)
	if RadioWheel.live.hl == hl0:
		fails.append("the D-pad doesn't move on the radio wheel")
	await _shot(dir, "radio_wheel")
	await _tap_test(JOY_BUTTON_B)
	if RadioWheel.live.step != 0:
		fails.append("B didn't shut the radio wheel")
	# ...and by the quick menu's button held: the stick points, A picks, B goes back a ring; the view stays put
	var rw: RadioWheel = RadioWheel.live
	await _tap_test(JOY_BUTTON_A, WHEEL_HOLD + 0.2)
	if rw.step != 1 or quick.visible or rw.hl < 0:
		fails.append("A held: wheel step %d, lit %d, quick menu %s" % [rw.step, rw.hl, quick.visible])
	var yaw1: float = p.yaw_target
	var di: int = range(rw._items.size()).filter(func(i): return int(rw._items[i]["val"]) == RadioWheel.DANCE)[0]
	var way: Vector2 = ((rw._items[di]["pos"] as Vector2) * RadioWheel.RING).normalized()
	feed(AXIS + JOY_AXIS_RIGHT_X, way.x)
	feed(AXIS + JOY_AXIS_RIGHT_Y, way.y)
	await wait.call(0.2)
	if rw.hl != di:
		fails.append("the stick pointed at %d, %d is lit" % [di, rw.hl])
	await _shot(dir, "radio_wheel_stick")
	await _tap_test(JOY_BUTTON_A)
	if rw.step != 5:
		fails.append("A on DANCE: step %d" % rw.step)
	await _shot(dir, "radio_wheel_dance")
	await _tap_test(JOY_BUTTON_B)
	if rw.step != 1:
		fails.append("B from the dances: step %d" % rw.step)
	await _tap_test(JOY_BUTTON_B)
	if rw.step != 0 or absf(wrapf(p.yaw_target - yaw1, -PI, PI)) > 0.01:
		fails.append("B again: step %d, the view turned %.2f rad" % [rw.step, wrapf(p.yaw_target - yaw1, -PI, PI)])
	feed(AXIS + JOY_AXIS_RIGHT_X, 0.0)
	feed(AXIS + JOY_AXIS_RIGHT_Y, 0.0)
	await wait.call(0.1)
	if _aim_off:
		fails.append("the stick didn't come back to the aim")
	# a button of its own opens it and shuts it
	bind("radio_wheel", JOY_BUTTON_DPAD_UP)
	await _tap_test(JOY_BUTTON_DPAD_UP)
	var own := rw.step
	rw.close()
	act("radio_wheel", true)
	act("radio_wheel", false)
	await wait.call(0.1)
	act("radio_wheel", true)
	act("radio_wheel", false)
	await wait.call(0.1)
	if own != 1 or rw.step != 0:
		fails.append("its own button: opened %d, then still %d" % [own, rw.step])
	reset_all()
	# the tactical map, held
	feed(JOY_BUTTON_BACK, 1.0)
	await wait.call(0.8)
	var map: bool = m.hud.tac.held
	feed(JOY_BUTTON_BACK, 0.0)
	await wait.call(0.3)
	if not map or m.hud.tac.held:
		fails.append("tactical map: held %s, after %s" % [map, m.hud.tac.held])
	# the card
	m.hud.show_controls = true
	await wait.call(0.2)
	await _shot(dir, "card")
	m.hud.show_controls = false
	# the game menu and back
	await _tap_test(MENU)
	var opened: bool = m.pause_menu.is_open
	await _tap_test(JOY_BUTTON_B)
	if not opened or m.pause_menu.is_open:
		fails.append("START: menu %s, B: still open %s" % [opened, m.pause_menu.is_open])
	# a swap, the hints, the training's words, the keyboard back
	var other := bind("zoom", JOY_BUTTON_Y)
	if other != "stance" or code_of("stance") != JOY_BUTTON_RIGHT_STICK or KeyBinds.short("zoom") != "Y" or KeyBinds.short("feed") != "QUICK MENU":
		fails.append("swap: other %s, NOE %s, hints %s / %s" % [other, short("stance"), KeyBinds.short("zoom"), KeyBinds.short("feed")])
	load_settings()
	if code_of("zoom") != JOY_BUTTON_Y:
		fails.append("the swap wasn't saved")
	reset_all()
	if words("SPACE / C  climb - dive") != "LB / B  climb - dive" or words("6  who, then what") != "A  QUICK MENU  who, then what":
		fails.append("words: '%s' '%s'" % [words("SPACE / C  climb - dive"), words("6  who, then what")])
	var msg := keys("ONE-HANDED   RMB CUT   [MMB] TWO HANDS   [5] SHEATHE   [H + LMB / RMB] the hands")
	if msg != "ONE-HANDED   RT CUT   [QUICK MENU] TWO HANDS   [QUICK MENU] SHEATHE   [QUICK MENU] the hands" or tiny("boost") != "RB":
		fails.append("a message's keys: '%s', box '%s'" % [msg, tiny("boost")])
	var k := InputEventKey.new()
	k.physical_keycode = KEY_F15
	k.keycode = KEY_F15
	k.pressed = true
	Input.parse_input_event(k)
	await wait.call(0.2)
	if using or KeyBinds.short("zoom") != "Z":
		fails.append("a key didn't bring the keyboard's hints back: %s" % KeyBinds.short("zoom"))
	print("PAD TEST: %s %s" % ["PASS" if fails.is_empty() else "FAIL", str(fails)])
	get_tree().quit()
