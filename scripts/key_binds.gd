class_name KeyBinds
extends RefCounted
## KEY BINDINGS (the Developer 2026-11-11: "add one, and include a 'press <key>' to set"): the game's input
## actions, their default keys and the player's own, in one place. Game.setup_inputs -> KeyBinds.setup(): the
## defaults (DEFAULTS), then the saved [keys] section of the settings file on top, once per run (the actions
## live on across scenes). SETTINGS > CONTROLS (scripts/key_binds_page.gd) changes them; the HUD's key
## hints read short() so they follow a rebind. Bindings are this PC's only (co-op never sees them).
##
## A binding is an int CODE: a key's physical keycode (LEFT / RIGHT flags for a modifier's side: the hard
## dash is LEFT Alt only, right Alt is AltGr on many layouts), or MOUSE | a mouse button index. Saved as
## [keys] <action> = [codes...], only for actions that differ from the defaults.
##
## Fixed, never rebindable: Esc (menus), F12 (screenshot), Delete (BUG NOTE), the RADIO WHEEL's digits
## (its menu choices), the tactical map's wheel zoom.
##
## TEST: --rebind=<action>:<key>[,...] (tests: a binding for this run, never saved; key names as
## OS.find_keycode_from_string, or LMB / RMB / MMB / M4 / M5 / WHEELUP / WHEELDOWN).

const MOUSE := 1 << 28
const LEFT := 1 << 27
const RIGHT := 1 << 26
const FLAGS := MOUSE | LEFT | RIGHT
const SEC := "keys"
## Never bindable: Esc cancels the capture; F12 and Delete are the screenshot and the BUG NOTE everywhere.
const RESERVED := [KEY_ESCAPE, KEY_F12, KEY_DELETE]

## The page's groups: [title, [[action, name], ...]]. Every action here is rebindable.
const GROUPS := [
	["MOVEMENT", [
		["fwd", "FORWARD / THRUST"], ["back", "BACK / BRAKE"], ["left", "LEFT"], ["right", "RIGHT"],
		["jump", "CLIMB / JUMP"], ["descend", "DESCEND / CUT UNITS"], ["boost", "BOOST (HOLD)"],
		["dodge", "HARD DASH (HOLD + DIRECTION)"], ["stance", "NOE"], ["assist", "JUMP MODE + TERRAIN ASSIST"],
		["haf", "HAF (HIGH ALTITUDE FLIGHT)"], ["roll_left", "ROLL / HOP LEFT"], ["roll_right", "ROLL / HOP RIGHT"],
		["walk_toggle", "WALK / RUN"], ["cruise_up", "NOE THROTTLE UP"], ["cruise_down", "NOE THROTTLE DOWN"],
		["formation", "FORMATION"], ["jump_style", "JUMP MODE STYLE (STANDARD / FOREFRONT)"]]],
	["WEAPONS", [
		["fire_l", "FIRE LEFT / LEFT HAND"], ["fire_r", "FIRE RIGHT / RIGHT HAND"], ["reload", "RELOAD"],
		["weapon_toggle", "SHOULDER PINTLES"], ["pintle_auto", "PINTLE AUTO (THEY PICK AND FIRE)"], ["aux_auto", "EXTRA PYLONS: AUTO / FORWARD"], ["safety_arms", "SAFETY: ARM WEAPONS"], ["safety_pintles", "SAFETY: PINTLES"],
		["fire_mode", "FIRE SELECTOR"], ["alt_weapon", "120 MM BARREL"], ["holster", "HOLSTER / DROP (HOLD + CLICK)"],
		["sword", "TYPE-79 SWORD"], ["grip", "SWORD GRIP (ONE / TWO HANDS)"], ["chaff", "CHAFF"], ["rack_fire", "PAULDRON RACKS: SALVO"],
		["gear_shield", "SUPPLY CONTAINER: OPEN THE RACK"]]],
	["VIEW", [
		["freelook", "FREE LOOK (HOLD)"], ["chase_view", "CHASE CAMERA"], ["high_view", "HIGH CHASE CAMERA"], ["shoulder_swap", "CHASE CAMERA SHOULDER"], ["zoom", "OPTICAL ZOOM"],
		["free_camera", "FREE CAMERA (SPECTATING, WATCH)"],
		["tactical_map", "TACTICAL MAP (HOLD)"], ["laser_cam", "LASER-CLASS CAMERA"], ["feed", "SENSOR FEED OFF / ON"], ["radar_zoom", "RADAR RANGE"], ["flashlight", "FLASHLIGHT"],
		["controls", "CONTROLS CARD"], ["low_res", "NEXT GRAPHICS PRESET"], ["screen_look", "NEXT SCREEN LOOK"], ["hud_style", "NEXT HUD STYLE"], ["counters", "KILL / BETA / FPS COUNTERS"]]],
	["COMMS", [
		["chat", "CHAT"], ["radio_wheel", "RADIO WHEEL"], ["weapons_order", "WEAPONS HOLD / FREE (LEAD)"],
		["sys_voice", "SYSTEM VOICE ON / OFF"], ["music_channel", "MUSIC CHANNEL"], ["music_next", "MY MUSIC: NEXT SONG"], ["net_panel", "MULTIPLAYER PANEL"]]],
	["OTHER", [
		["embark", "GET OUT / BACK IN"], ["self_destruct", "SELF-DESTRUCT"], ["eject", "EJECT"],
		["os_terminal", "TSF OS TERMINAL"], ["replay", "FLIGHT RECORDER"], ["pause", "PAUSE (SOLO)"],
		["skip_debrief", "SKIP TO DEBRIEF (HOST)"], ["restart", "NEW SORTIE (AFTER A SORTIE)"],
		["mission_key_1", "MISSION KEY 1 (CUSTOM MISSIONS)"], ["mission_key_2", "MISSION KEY 2 (CUSTOM MISSIONS)"],
		["mission_key_3", "MISSION KEY 3 (CUSTOM MISSIONS)"], ["mission_key_4", "MISSION KEY 4 (CUSTOM MISSIONS)"]]],
]
## Pairs that share a key by design (one works in the machine, the other once the sortie's over, or once you're spectating): no warning.
const SHARED_OK := [["reload", "restart"], ["low_res", "free_camera"]]

## Actions added since the release, on keys that were free till then (apply_saved).
const ADDED := ["music_channel", "music_next", "rack_fire", "radar_zoom", "aux_auto", "free_camera", "flashlight", "mission_key_1", "mission_key_2", "mission_key_3", "mission_key_4"]

static var _done := false
static var _short := {}  # action -> its short label (cleared on any change)
static var _names := {}  # action -> its page name
## Bumped on every change (the HUD's cached texts can check it).
static var version := 0


## The default bindings, action -> [codes] (Game.setup_inputs' table until 2026-11-11).
static func defaults() -> Dictionary:
	return {
		"fwd": [KEY_W], "back": [KEY_S], "left": [KEY_A], "right": [KEY_D],
		"jump": [KEY_SPACE], "descend": [KEY_C], "stance": [KEY_CTRL], "boost": [KEY_SHIFT],
		"roll_left": [KEY_Q], "roll_right": [KEY_E], "weapon_toggle": [KEY_T],
		"chat": [KEY_ENTER, KEY_KP_ENTER], "assist": [KEY_X], "controls": [KEY_F1], "tactical_map": [KEY_TAB], "chaff": [KEY_Y],
		"restart": [KEY_R], "low_res": [KEY_F6], "screen_look": [KEY_F7],
		"hud_style": [KEY_INSERT],  # the HUD STYLE: STANDARD / RING SIGHT / LORE (the Developer 2026-12-09; every F key is taken: F9 restarts the test scenes)
		"safety_arms": [KEY_1], "safety_pintles": [KEY_2],
		"fire_mode": [KEY_4],  # the arm rifles' fire selector: AUTO / SEMI / BURST (Weapons.cycle_fire_mode)
		"holster": [KEY_H],  # held with LMB / RMB / both: that hand's rifle to its hip holster / back (SwordCqb)
		"alt_weapon": [KEY_G],  # the hand guns' other barrel: the Type-87's 120 mm (Weapons.toggle_alt; not an alt fire)
		"sword": [KEY_5],  # the Type-79: its pylon draws it into the hand (a gun there to the hip first) / takes it back, the gun with it (SwordCqb)
		"weapons_order": [KEY_0],  # the flight lead: WEAPONS HOLD / FREE for the AI wing (WeaponsOrder; was 3 until 2026-11-17)
		"aux_auto": [KEY_MINUS],  # THE EXTRA PYLON ARMS: AUTO (their own targets all round) <-> FORWARD (with the pylons, on their triggers); only a machine that has them (Weapons.toggle_aux_mode)
		"pintle_auto": [KEY_3],  # PINTLE AUTO: the gun pylons deploy and pick, track and fire on threats themselves (Weapons.toggle_pintle_auto, the Developer 2026-11-17)
		"self_destruct": [KEY_K], "eject": [KEY_J], "haf": [KEY_U],
		"reload": [KEY_R],  # in the machine; once dead or debriefed R is "restart"
		"zoom": [KEY_Z],  # optical zoom inset: on at x5 / off; the wheel zooms it (ZoomView)
		"laser_cam": [KEY_M],  # the LASER-CLASS camera feed: recall / close (LaserCam)
		"formation": [KEY_F],  # formation lock on / off
		"sys_voice": [KEY_B],  # the onboard system voice on / off
		"music_channel": [KEY_COMMA], "music_next": [KEY_PERIOD],  # the game's music / your own / off, and your own's next song: a sortie and the base (MyMusic, the Developer 2026-12-16)
		"embark": [KEY_I],  # get out of the TSF (stopped, out of combat) / back in beside it; skips a boarding
		"walk_toggle": [KEY_CAPSLOCK],  # walk / run on the legs (was ~: the Developer 2026-10-18)
		"feed": [KEY_N],  # the cockpit's sensor feed off / on
		"pause": [KEY_P],  # solo: pause (PAUSED card); multiplayer can't (PauseMenu)
		"replay": [KEY_L],  # the FLIGHT RECORDER (FlightRecorder.press)
		"skip_debrief": [KEY_BACKSPACE],  # the host: straight to the debrief (R is the reload while you fly)
		"net_panel": [KEY_F2],  # the MULTIPLAYER panel (scripts/net_panel.gd), online only
		"gear_shield": [KEY_7],  # (at an open supply container: its rack's panel, RackPanel; till 0.7.11 7 / 8 took a thing each)
		# a mod's pauldron racks: hold to lock, let go to fire (PauldronRack, MissileLock; list item 32, 0.7.10). The mouse's
		# forward side button M5 (free till then), and ` (the key left of 1) as the second (the Developer 2026-12-21)
		"rack_fire": [MOUSE | MOUSE_BUTTON_XBUTTON2, KEY_QUOTELEFT],
		"os_terminal": [KEY_O],  # the TSF operating system's console (TsfOsConsole)
		"jump_style": [KEY_9],  # JUMP MODE STYLE: standard <-> the TSF Forefront-style branch (Game.jump_style_ff, the Developer 2026-11-16)
		"radio_wheel": [KEY_6],  # the RADIO WHEEL: WHO, then WHAT (scripts/radio_wheel.gd)
		"radar_zoom": [KEY_EQUAL],  # the radar's next range: 12 / 6 / 3 / 1.5 km (Hud.radar_zoom_next, the players' suggestion 2026-12-21; the = / + key, free in every mode)
		"flashlight": [KEY_8],  # the TSF's flashlight on / off (scripts/flashlight.gd, the Developer 2026-12-24)
		# THE MISSION KEYS: what they do is the custom mission's own (an event's "when": {"key": 1}, StoryEvents; a modder's request 2026-12-28)
		"mission_key_1": [KEY_KP_1], "mission_key_2": [KEY_KP_2], "mission_key_3": [KEY_KP_3], "mission_key_4": [KEY_KP_4],
		"freelook": [KEY_V],  # held: the pilot's head looks about, the TSF flies on
		"chase_view": [KEY_F3],
		"free_camera": [KEY_F6],  # spectating: the watched cockpit <-> the free camera (FreeCam.lost); the graphics preset's key, which waits meanwhile
		"shoulder_swap": [KEY_F5],  # the rear / high chase camera over the other shoulder (the Developer 2026-11-16)
		"counters": [KEY_F11],  # the big BETA KILLED / BETA ON FIELD / FPS counters (ShortsHud) on / off, any mission (the Developer 2026-11-17)
		"high_view": [KEY_F4],  # cockpit <-> the high chase camera, up behind and looking down over the machine (the Developer 2026-11-16)
		# The HARD DASH: LEFT Alt (+ W / A / S / D, Space, C: HardDash), and the mouse's side button M4 as its backup
		# (the Developer 2026-11-11: "M4 can be an ALT key backup / alternative key").
		"dodge": [KEY_ALT | LEFT, MOUSE | MOUSE_BUTTON_XBUTTON1],
		"fire_l": [MOUSE | MOUSE_BUTTON_LEFT], "fire_r": [MOUSE | MOUSE_BUTTON_RIGHT],
		"grip": [MOUSE | MOUSE_BUTTON_MIDDLE],  # the sword's grip, one hand / two (SwordCqb)
		# The NOE throttle (was the raw wheel in PilotMech: an action from 2026-11-11 so it can move)
		"cruise_up": [MOUSE | MOUSE_BUTTON_WHEEL_UP], "cruise_down": [MOUSE | MOUSE_BUTTON_WHEEL_DOWN],
	}


## Once a run: every action with its defaults, the saved bindings over them, then a test's --rebind.
static func setup() -> void:
	if "--layout-test=" in " ".join(OS.get_cmdline_user_args()):
		layout_words.call_deferred("-")  # (the check's LAYOUT TEST lines)
	if _done:
		return
	_done = true
	var d := defaults()
	for a in d:
		if not InputMap.has_action(a):
			InputMap.add_action(a)
		_write(a, d[a])
	apply_saved()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--rebind="):
			for s in arg.substr(9).split(","):
				var c := parse_name(s.get_slice(":", 1))
				if d.has(s.get_slice(":", 0)) and c != 0:
					_write(s.get_slice(":", 0), [c])
					print("KEYBINDS --rebind %s = %s" % [s.get_slice(":", 0), code_name(c)])


## The saved [keys] section over the defaults (startup; tests: again, to prove a reload).
static func apply_saved() -> void:
	var cf := ConfigFile.new()
	if cf.load(Game._settings_file) != OK or not cf.has_section(SEC):
		return
	var d := defaults()
	for a in cf.get_section_keys(SEC):
		if not d.has(a):
			continue
		var codes: Array = []
		var v = cf.get_value(SEC, a, [])
		if v is Array:
			for c in v:
				if (c is int or c is float) and int(c) != 0 and not codes.has(int(c)):
					codes.append(int(c))
		_write(a, codes)
	for a in ADDED:  # (a key this player already gave to something else stays that: the new action keeps only its free ones, none till they pick one if all are taken; e.g. M5 on CHAFF leaves the rack salvo on `)
		if not cf.has_section_key(SEC, a) and codes(a).any(func(c): return not conflicts(int(c), a).is_empty()):
			_write(a, codes(a).filter(func(c): return conflicts(int(c), a).is_empty()))


## Back to the defaults and the saved file (tests: a reload, as the next start would see it).
static func reload_saved() -> void:  # (not reload(): that name is the Script resource's own)
	_done = false
	setup()


# --- reading ---

static func codes(action: String) -> Array:
	var out: Array = []
	if not InputMap.has_action(action):
		return out
	for ev in InputMap.action_get_events(action):
		var c := code_of(ev)
		if c != 0 and not out.has(c):
			out.append(c)
	return out


static func is_default(action: String) -> bool:
	return codes(action) == Array(defaults().get(action, []))


## Every action whose bindings take this code (not `except`, not a SHARED_OK partner of it).
static func conflicts(code: int, except := "") -> Array:
	var out: Array = []
	for a in defaults():
		if a == except or _shared_ok(a, except):
			continue
		for c in codes(a):
			if same(c, code):
				out.append(a)
				break
	return out


static func _shared_ok(a: String, b: String) -> bool:
	for p in SHARED_OK:
		if a in p and b in p:
			return true
	return false


## The same button (a modifier's side only counts if both name one).
static func same(a: int, b: int) -> bool:
	if a & MOUSE or b & MOUSE:
		return a == b
	if (a & ~FLAGS) != (b & ~FLAGS):
		return false
	var sa := a & (LEFT | RIGHT)
	var sb := b & (LEFT | RIGHT)
	return sa == 0 or sb == 0 or sa == sb


## Actions this event triggers (the page's tester line).
static func actions_for(code: int) -> Array:
	return conflicts(code, "")


static func action_name(action: String) -> String:
	if _names.is_empty():
		for g in GROUPS:
			for r in g[1]:
				_names[r[0]] = r[1]
	return String(_names.get(action, action.to_upper()))


## An event's CODE (0: not a key or a mouse button).
static func code_of(ev: InputEvent) -> int:
	if ev is InputEventMouseButton:
		return MOUSE | int((ev as InputEventMouseButton).button_index)
	if ev is InputEventKey:
		var k := ev as InputEventKey
		var c := int(k.physical_keycode) if k.physical_keycode != KEY_NONE else int(k.keycode)
		if c == 0:
			return 0
		if c == KEY_ALT:  # (a side for Alt only: right Alt is AltGr on many layouts; Shift / Ctrl either side)
			if k.location == KEY_LOCATION_LEFT:
				c |= LEFT
			elif k.location == KEY_LOCATION_RIGHT:
				c |= RIGHT
		return c
	return 0


static func event_of(code: int) -> InputEvent:
	if code & MOUSE:
		var mb := InputEventMouseButton.new()
		mb.button_index = (code & ~FLAGS) as MouseButton
		return mb
	var ev := InputEventKey.new()
	ev.physical_keycode = (code & ~FLAGS) as Key
	if code & LEFT:
		ev.location = KEY_LOCATION_LEFT
	elif code & RIGHT:
		ev.location = KEY_LOCATION_RIGHT
	return ev


const MOUSE_NAMES := {
	MOUSE_BUTTON_LEFT: ["LEFT MOUSE", "LMB"], MOUSE_BUTTON_RIGHT: ["RIGHT MOUSE", "RMB"], MOUSE_BUTTON_MIDDLE: ["MIDDLE MOUSE", "MMB"],
	MOUSE_BUTTON_WHEEL_UP: ["WHEEL UP", "WHEEL UP"], MOUSE_BUTTON_WHEEL_DOWN: ["WHEEL DOWN", "WHEEL DOWN"],
	MOUSE_BUTTON_WHEEL_LEFT: ["WHEEL TILT LEFT", "WHEEL L"], MOUSE_BUTTON_WHEEL_RIGHT: ["WHEEL TILT RIGHT", "WHEEL R"],
	MOUSE_BUTTON_XBUTTON1: ["MOUSE 4 (SIDE BACK)", "M4"], MOUSE_BUTTON_XBUTTON2: ["MOUSE 5 (SIDE FORWARD)", "M5"],
}
const KEY_PRETTY := {"CAPSLOCK": "CAPS LOCK", "KP ENTER": "NUMPAD ENTER", "PAGEUP": "PAGE UP", "PAGEDOWN": "PAGE DOWN",
	"QUOTELEFT": "`", "BACKSPACE": "BACKSPACE", "KP ADD": "NUMPAD +", "KP SUBTRACT": "NUMPAD -", "KP MULTIPLY": "NUMPAD *",
	"KP DIVIDE": "NUMPAD /", "KP PERIOD": "NUMPAD .", "BACK": "BROWSER BACK", "FORWARD": "BROWSER FORWARD"}


## A code's full name: "MOUSE 4 (SIDE BACK)", "LEFT ALT", "SPACE", "W" (the key as this keyboard's layout labels it).
static func code_name(code: int, short := false) -> String:
	if code == 0:
		return "-"
	if code & MOUSE:
		var b := code & ~FLAGS
		if MOUSE_NAMES.has(b):
			return String(MOUSE_NAMES[b][1 if short else 0])
		return ("M%d" if short else "MOUSE %d") % b
	var k := code & ~FLAGS
	var shown := k
	if DisplayServer.get_name() != "headless" and k < KEY_SPECIAL:  # (printable keys: the label on this layout's key)
		var lk := int(DisplayServer.keyboard_get_keycode_from_physical(k as Key))
		if lk != 0:
			shown = lk
	var s := OS.get_keycode_string(shown as Key).to_upper()
	if s.begins_with("KP ") and not KEY_PRETTY.has(s):
		s = "NUMPAD " + s.substr(3)
	s = String(KEY_PRETTY.get(s, s))
	if s == "":
		s = "KEY %d" % k
	if not short:
		if code & LEFT:
			s = "LEFT " + s
		elif code & RIGHT:
			s = "RIGHT " + s
	return s


## A hint written with a QWERTY keyboard's letters ("Q + D  or  A + E", "WASD  fly", "Z steps the optics"), in the letters
## on this keyboard's keys: the game reads keys by their place, so on an AZERTY keyboard the pivot is A + D or Q + E, and
## the hint said otherwise (players 2026-12-15: "tutorial on screen asks for Q+D and A+E but azerty is mapped
## differently"). Only letters standing alone (and WASD) are keys; "A" before a word is the article. A QWERTY layout:
## the text as it is. Not the bindings: a rebound action still reads as written.
static var _lay_re: RegEx
static var _lay_map := {}
static var _lay_ok := false

static func layout_words(t: String) -> String:
	if not _lay_ok:
		_lay_ok = true
		var test := ""  # (--layout-test=azerty: that layout's letters, to check the hints without the keyboard)
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--layout-test="):
				test = a.substr(14)
		if test == "azerty":
			_lay_map = {"A": "Q", "Q": "A", "W": "Z", "Z": "W", "M": ","}
		elif test == "qwertz":
			_lay_map = {"Y": "Z", "Z": "Y"}
		elif DisplayServer.get_name() != "headless":
			for k in range(KEY_A, KEY_Z + 1):
				var lk := int(DisplayServer.keyboard_get_keycode_from_physical(k as Key))
				if lk != 0 and lk != k:
					var n := code_name(k, true)
					if n != "" and n != OS.get_keycode_string(k as Key).to_upper():
						_lay_map[OS.get_keycode_string(k as Key).to_upper()] = n
		_lay_re = RegEx.create_from_string("(?<![\\w'-])(WASD|[A-Z])(?![\\w'-])")
		if test != "":
			for smp in ["Q + D  or  A + E   pressed together", "W / S  forward - back     A / D  strafe     Q / E  hop aside", "X  terrain assist     WASD  fly",
					"LEFT ALT + W / A / S / D", "R: EJECT THE MARKER MAG, SEAT A LIVE ONE", "Z steps the optics through x5, x10 and x20.", "T  the 87-P     FOLLOW TAKA-1",
					"Q+E pressed together spins the TSF a full turn. Q+D or A+E pivots 180."]:
				print("LAYOUT TEST %s: %s  ->  %s" % [test, smp, layout_words(smp)])
	if _lay_map.is_empty() or t == "":
		return t
	var out := ""
	var at := 0
	for m in _lay_re.search_all(t):
		var w := m.get_string(1)
		var rep := w
		if w == "WASD":
			rep = ""
			for ch in w:
				rep += String(_lay_map.get(ch, ch))
		elif _lay_map.has(w):
			var rest := t.substr(m.get_end(), 2)
			var article := w == "A" and rest.length() == 2 and rest[0] == " " and rest[1].to_lower() != rest[1].to_upper()
			if not article:
				rep = String(_lay_map[w])
		out += t.substr(at, m.get_start() - at) + rep
		at = m.get_end()
	return out + t.substr(at)


## An action's bindings for a hint: "Y", "LEFT ALT / M4".
static func label(action: String) -> String:
	var parts: Array = []
	for c in codes(action):
		parts.append(code_name(c))
	return " / ".join(parts) if not parts.is_empty() else "UNBOUND"


## An action's first binding, short, for the HUD's [key] hints ("Y", "M5", "SPACE").
static func short(action: String) -> String:
	if PadInput.using:
		return PadInput.short(action)  # (flying with a controller: its button)
	if Game.vr_on and PadInput.mission() != null:
		var v := VrControls.short(action)  # (in the headset: the hand's way of doing it)
		if v != "":
			return v
	if _short.has(action):
		return _short[action]
	var c: Array = codes(action)
	var s := code_name(int(c[0]), true) if not c.is_empty() else "--"
	_short[action] = s
	return s


## The actions the player changed, for the F1 card: "CLIMB / JUMP = K   CHAFF = M5".
static func rebound_summary() -> String:
	var parts: Array = []
	for g in GROUPS:
		for r in g[1]:
			if InputMap.has_action(r[0]) and not is_default(r[0]):
				parts.append("%s = %s" % [r[1], label(r[0])])
	return "   ".join(parts)


## A name to a code (tests: --rebind, --realkeys): LMB / RMB / MMB / M4 / M5 / WHEELUP / WHEELDOWN, else a key.
static func parse_name(n: String) -> int:
	match n.to_upper():
		"LMB": return MOUSE | MOUSE_BUTTON_LEFT
		"RMB": return MOUSE | MOUSE_BUTTON_RIGHT
		"MMB": return MOUSE | MOUSE_BUTTON_MIDDLE
		"M4": return MOUSE | MOUSE_BUTTON_XBUTTON1
		"M5": return MOUSE | MOUSE_BUTTON_XBUTTON2
		"WHEELUP": return MOUSE | MOUSE_BUTTON_WHEEL_UP
		"WHEELDOWN": return MOUSE | MOUSE_BUTTON_WHEEL_DOWN
		"LALT": return KEY_ALT | LEFT
	return int(OS.find_keycode_from_string(n))


# --- changing ---

## Bind slot (0 primary, 1 secondary) of an action to code; saved.
static func set_slot(action: String, slot: int, code: int) -> void:
	var c := codes(action)
	for i in range(c.size() - 1, -1, -1):  # (the same button in its other slot: just moved)
		if same(int(c[i]), code):
			c.remove_at(i)
	if slot < c.size():
		c[slot] = code
	elif slot == 0:
		c.push_front(code)
	else:
		c.append(code)
	_write(action, c)
	save()


static func clear_slot(action: String, slot: int) -> void:
	var c := codes(action)
	if slot < c.size():
		c.remove_at(slot)
	_write(action, c)
	save()


## Replace one code in an action's bindings (SWAP: the other action takes my old key, or loses it).
static func replace_code(action: String, old: int, new_code: int) -> void:
	var c := codes(action)
	for i in range(c.size() - 1, -1, -1):
		if same(int(c[i]), old):
			if new_code != 0 and not c.has(new_code):
				c[i] = new_code
			else:
				c.remove_at(i)
	_write(action, c)
	save()


static func reset(action: String) -> void:
	_write(action, defaults().get(action, []))
	save()


static func reset_all() -> void:
	var d := defaults()
	for a in d:
		_write(a, d[a])
	save()


static func _write(action: String, c: Array) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	InputMap.action_erase_events(action)
	for code in c:
		InputMap.action_add_event(action, event_of(int(code)))
	bump()


## The hints on screen are out of date (a binding changed, or the player went from keys to a controller or back).
static func bump() -> void:
	_short.clear()
	version += 1


## The [keys] section: every action that isn't on its defaults (none: no section).
static func save() -> void:
	var cf := ConfigFile.new()
	cf.load(Game._settings_file)
	if cf.has_section(SEC):
		cf.erase_section(SEC)
	for a in defaults():
		if not is_default(a):
			cf.set_value(SEC, a, codes(a))
	cf.save(Game._settings_file)
