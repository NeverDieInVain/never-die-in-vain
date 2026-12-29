class_name QuickMenu
extends Control
## THE QUICK MENU (the Developer 2026-12-12: "press A button, get a little sub menu you can navigate for various misc options like
## all the non-important features like toggling screen on/off, safety weapons"): the controller's list of every lesser switch, so
## its few buttons stay free for flying and fighting. The machine flies on under it: only the D-pad, A and B are the menu's while
## it's up. Up / down choose, left / right turn the page, A does it (a switch shows its new state and stays up; what opens a view
## of its own shuts the menu), B or the quick menu's button closes it, and so does IDLE_CLOSE untouched. It opens where it was left.
## Each row presses the game's own action (PadInput.tap), so it does exactly what the key does. PAGES: [action, name on the menu].
## What the moment asks for (CALL RTB, a supply container's shield, a question on the radio) goes on top of the first page (_now).

const PAGES := [
	["WEAPONS", [["safety_arms", "HAND GUNS"], ["safety_pintles", "PINTLE GUNS"], ["fire_mode", "FIRE SELECTOR"], ["alt_weapon", "BARREL"],
		["weapon_toggle", "PINTLES OUT / IN"], ["pintle_auto", "PINTLE AUTO"], ["aux_auto", "EXTRA PYLONS"], ["holster", "HOLSTER / DRAW RIFLES"], ["drop_l", "DROP LEFT HAND"], ["drop_r", "DROP RIGHT HAND"], ["sword", "TYPE-79 SWORD"],
		["grip", "SWORD GRIP"], ["weapons_order", "THE WING'S WEAPONS"]]],
	["FLIGHT", [["haf", "HIGH ALTITUDE FLIGHT"], ["formation", "FORMATION LOCK"], ["walk_toggle", "ON THE LEGS"], ["jump_style", "JUMP MODE STYLE"],
		["cruise_up", "NOE THROTTLE UP"], ["cruise_down", "NOE THROTTLE DOWN"], ["embark", "GET OUT / BACK IN"]]],
	["SCREENS", [["feed", "SENSOR FEED"], ["flashlight", "FLASHLIGHT"], ["chase_view", "CAMERA"], ["high_view", "HIGH CAMERA"], ["shoulder_swap", "CAMERA SHOULDER"],
		["zoom", "OPTICAL ZOOM"], ["laser_cam", "LASER-CLASS CAMERA"], ["screen_look", "SCREEN LOOK"], ["hud_style", "HUD STYLE"],
		["counters", "KILL / FPS COUNTERS"], ["low_res", "GRAPHICS"]]],
	["COMMS", [["radio_wheel", "RADIO WHEEL"], ["sys_voice", "SYSTEM VOICE"], ["music_channel", "MUSIC CHANNEL"], ["music_next", "NEXT SONG"], ["controls", "CONTROLS CARD"], ["net_panel", "MULTIPLAYER PANEL"]]],
	["LAST RESORT", [["eject", "EJECT"], ["self_destruct", "SELF-DESTRUCT (TWICE)"], ["replay", "FLIGHT RECORDER"], ["skip_debrief", "SKIP TO THE DEBRIEF"]]],
]
## These open something of their own, or end it: the menu shuts.
const SHUTS := ["radio_wheel", "controls", "net_panel", "eject", "embark", "replay", "skip_debrief"]
const IDLE_CLOSE := 8.0
const CYAN := Color(0.45, 0.85, 1.0)
const CYAN_DIM := Color(0.45, 0.85, 1.0, 0.45)
const AMBER := Color(1.0, 0.68, 0.2)
const PANEL := Color(0.02, 0.06, 0.1, 0.8)
const W := 300.0
const ROW := 22.0

var page := 0
var row := 0
var _rows: Array = []  # this page's: [action, name] or [Callable, name]
var _idle := 0.0
var _redraw := 0.0
var _font: Font


## Is an action on the menu?
static func has(action: String) -> bool:
	for p in PAGES:
		for r in p[1]:
			if r[0] == action:
				return true
	return false


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	set_process(false)


func toggle() -> void:
	if visible:
		close()
		return
	if _font == null:
		_font = Game.own_font()
	if not _now().is_empty():
		page = 0
		row = 0
	visible = true
	set_process(true)
	_build()


func close() -> void:
	visible = false
	set_process(false)


func _build() -> void:
	var m = PadInput.mission()
	_rows = (_now() if page == 0 else []) + (PAGES[page][1] as Array).filter(func(r): return r[0] != "net_panel" or Net.online())
	if Game.vr_on:
		_rows = VrControls.list_rows(page, _rows)
	if m != null and (m.weapons.guns["pintles"] as Array).is_empty():
		_rows = _rows.filter(func(r): return not (r[0] is String and r[0] in ["safety_pintles", "weapon_toggle", "pintle_auto"]))
	if m == null or m.weapons.aux == null:
		_rows = _rows.filter(func(r): return not (r[0] is String and r[0] == "aux_auto"))  # (THE EXTRA PYLON ARMS: a machine that has them)
	row = clampi(row, 0, _rows.size() - 1)
	_idle = 0.0
	queue_redraw()


## What the moment asks for.
func _now() -> Array:
	var out: Array = []
	var m = PadInput.mission()
	if m == null:
		return out
	var k := func(code: Key) -> Callable: return func():
		PadInput.key(code, true)
		PadInput.key(code, false)
	var pp = m.last_resort.pod_pistol if m.last_resort != null else null
	if pp != null and pp.usable():  # (in the pod, BETA at it: PodPistol)
		out.append([pp.toggle, "HOLSTER THE SIDEARM" if pp.drawn else "DRAW THE SIDEARM"])
	if m.hud.prompt_text.ends_with("CALL RTB"):
		out.append([k.call(KEY_O), "CALL RTB"])
	if m.story != null and m.story.events != null and m.player.alive:
		for r in m.story.events.keys_now():  # (a custom mission's own keys, while they do something)
			out.append([m.story.events.press_key.bind(r[0]), r[1]])
	if SimBout.live != null and SimBout.live.asking:
		for l in SimBout.live._ask_lbl.text.split("\n"):
			if l.begins_with("[8]") or l.begins_with("[9]"):
				out.append([k.call(KEY_8 if l.begins_with("[8]") else KEY_9), l.substr(3).strip_edges()])
	var take: Array = m.hud.supply.get("take", [])  # (what the open supply container's rack has for this machine: Resupply._gear_note;
	# its panel line also says why the rest can't be taken, so the words alone won't do)
	if "shield" in take:
		out.append([Resupply.take_now.bind("shield"), "TAKE THE SHIELD"])
	if "rifle_l" in take:
		out.append([Resupply.take_now.bind("rifle_l"), "TAKE A RIFLE: LEFT HAND"])
	if "rifle_r" in take:
		out.append([Resupply.take_now.bind("rifle_r"), "TAKE A RIFLE: RIGHT HAND"])
	if "sword" in take:
		out.append([Resupply.take_now.bind("sword"), "TAKE A TYPE-79"])
	if m.sword != null and m.player_model != null:
		for i in 2:
			var it := GearGround.reach(m, i)
			if not it.is_empty():
				out.append([GearGround.take.bind(m, i), "PICK UP THE %s: %s HAND" % [GearGround.WORDS[it["k"]], ["LEFT", "RIGHT"][i]]])
	return out


## The button's the menu's? (PadInput, while it's up.)
func press(code: int) -> bool:
	match code:
		JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN:
			row = posmod(row + (1 if code == JOY_BUTTON_DPAD_DOWN else -1), _rows.size())
			_build()
		JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT:
			page = posmod(page + (1 if code == JOY_BUTTON_DPAD_RIGHT else -1), PAGES.size())
			row = 0
			_build()
		JOY_BUTTON_A:
			_do()
		JOY_BUTTON_B:
			close()
		_:
			return false
	return true


func _do() -> void:
	var a = _rows[row][0]
	_idle = 0.0
	if a is Callable:
		close()
		a.call()
	elif a == "holster":  # (its key is held with a click on each hand: here both at once, SwordCqb.toggle_rifles)
		var m = PadInput.mission()
		if m.sword != null and m.player.input_enabled and m.player.phase == "mech":
			m.sword.toggle_rifles(3)
	elif a == "drop_l" or a == "drop_r":  # (H + the click held: SwordCqb.drop_hand)
		var m = PadInput.mission()
		if m.sword != null and m.player.input_enabled and m.player.phase == "mech":
			close()
			m.sword.drop_hand(0 if a == "drop_l" else 1)
	elif a == "vr_menu":  # (VrControls.LISTED: the headset has no Esc)
		var m = PadInput.mission()
		close()
		if m.pause_menu != null and m.pause_menu.can_open():
			m.pause_menu.open()
	else:
		if a in SHUTS:
			close()
		PadInput.me.tap(a)
	queue_redraw()


## (tests) the row under the cursor, and the cursor to a row.
func picked() -> String:
	return String(_rows[row][0]) if not _rows[row][0] is Callable else String(_rows[row][1])


func go(action: String) -> void:
	for p in PAGES.size():
		for r in PAGES[p][1]:
			if r[0] == action:
				page = p
				_build()
				row = _rows.find(r)


func _process(dt: float) -> void:
	_idle += dt
	if _idle > IDLE_CLOSE or not (PadInput.using or Game.vr_on) or not PadInput.me.flying():
		close()
		return
	_redraw -= dt
	if _redraw <= 0.0:  # (the states on the right follow the game)
		_redraw = 0.15
		queue_redraw()


## What a switch is at now ("": not a switch).
static func state(a: String, m: Node) -> String:
	var onoff := func(b: bool) -> String: return "ON" if b else "OFF"
	match a:
		"safety_arms":
			return "SAFE" if m.weapons.safe["arms"] else "ARMED"
		"safety_pintles":
			return "SAFE" if m.weapons.safe["pintles"] else "ARMED"
		"fire_mode":
			return m.weapons.mode_text()
		"alt_weapon":
			return "120 MM" if m.weapons.alt_mode else "36 MM"
		"weapon_toggle":
			return "OUT" if m.weapons.use_pintles else "IN"
		"pintle_auto":
			return onoff.call(m.weapons.pintle_auto)
		"aux_auto":
			return "AUTO" if m.weapons.aux_mode == "auto" else "FORWARD"
		"weapons_order":
			return "HOLD" if WeaponsOrder.hold else "FREE"
		"haf":
			return onoff.call(m.player.haf)
		"formation":
			return onoff.call(Game.formation_on)
		"walk_toggle":
			return "WALK" if m.player.walk_slow else "RUN"
		"jump_style":
			return "FOREFRONT" if Game.jump_style_ff else "STANDARD"
		"cruise_up", "cruise_down":
			return "%d%%" % roundi(m.player.cruise * 100.0)
		"feed":
			return onoff.call(not m.feed_off)
		"flashlight":
			return onoff.call(Weapons.TsfOs.lamps)
		"chase_view":
			return "COCKPIT" if not m.chase else ("HIGH" if m._chase_high else ("SIDE" if m._chase_side else ("FRONT" if m._chase_front else "REAR")))
		"high_view":
			return onoff.call(m.chase and m._chase_high)
		"shoulder_swap":
			return "RIGHT" if m._chase_sh > 0.0 else ("BEHIND" if m._chase_sh == 0.0 else "LEFT")
		"zoom":
			return "x%d" % roundi(m.zoom.magnification()) if m.zoom.pilot_zoomed() else "OFF"
		"screen_look":
			return Game.gfx_name("screenlook")
		"hud_style":
			return Game.gfx_name("hudstyle")
		"low_res":
			return Game.preset_label()
		"counters":
			var sh = m.get_node_or_null("ShortsHud")
			return onoff.call(sh != null and sh.visible)
		"sys_voice":
			return onoff.call(Game.sys_voice_on)
		"music_channel":
			return MyMusic.channel_name(MyMusic.on_air("mission"))
		"music_next":
			return MyMusic.me.place()
	return ""


## Right of the reticle, short of the altitude: the gauges on the left (propellant, heat, speed) stay in sight.
func _draw() -> void:
	var m = PadInput.mission()
	if m == null or _rows.is_empty():
		return
	var vs := get_viewport_rect().size
	var k := clampf(vs.y / 860.0, 1.0, 2.5)
	if Game.vr_on:
		k *= 1.25  # (the headset's sheet: fewer of its pixels a degree)
	var most := 0
	for p in PAGES:
		most = maxi(most, p[1].size())
	var h := 62.0 + maxi(most, _rows.size()) * ROW + 26.0
	var at := Vector2(minf(vs.x * 0.5 + 150.0 * k, vs.x - 200.0 - W * k), clampf(vs.y * 0.55 - h * k * 0.5, 8.0, vs.y - h * k - 8.0))
	draw_set_transform(at, 0.0, Vector2(k, k))
	draw_rect(Rect2(0, 0, W, h), PANEL)
	draw_rect(Rect2(0, 0, W, h), CYAN_DIM, false, 1.0)
	draw_string(_font, Vector2(14, 22), Lang.t("QUICK MENU"), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, CYAN_DIM)
	draw_string(_font, Vector2(14, 44), "<", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, CYAN)
	draw_string(_font, Vector2(0, 44), Lang.t(String(PAGES[page][0])), HORIZONTAL_ALIGNMENT_CENTER, W, 16, AMBER)
	draw_string(_font, Vector2(W - 24, 44), ">", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, CYAN)
	for i in PAGES.size():
		draw_rect(Rect2(W - 14 - (PAGES.size() - i) * 12.0, 14, 8, 4), AMBER if i == page else CYAN_DIM)
	draw_line(Vector2(10, 54), Vector2(W - 10, 54), CYAN_DIM, 1.0)
	for i in _rows.size():
		var y := 62.0 + i * ROW
		var now := not (_rows[i][0] is String) or String(_rows[i][0]).begins_with("gear_")
		if i == row:
			draw_rect(Rect2(6, y, W - 12, ROW - 2), Color(CYAN, 0.18))
			draw_rect(Rect2(6, y, 3, ROW - 2), AMBER)
		draw_string(_font, Vector2(18, y + 15), Lang.t(String(_rows[i][1])), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(1.0, 0.93, 0.8) if i == row else (AMBER if now else CYAN))
		if not now:
			var st := state(_rows[i][0], m)
			var room := W - 44.0 - _font.get_string_size(Lang.t(String(_rows[i][1])), HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
			var fs := 14
			while fs > 9 and _font.get_string_size(Lang.t(st), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > room:
				fs -= 1
			draw_string(_font, Vector2(W - 14 - room, y + 15), Lang.t(st), HORIZONTAL_ALIGNMENT_RIGHT, room, fs, AMBER)
	draw_string(_font, Vector2(0, h - 10), Lang.t("%s: DO IT     %s: CLOSE" % [PadInput.code_name(JOY_BUTTON_A), PadInput.code_name(JOY_BUTTON_B)]),
		HORIZONTAL_ALIGNMENT_CENTER, W, 12, CYAN_DIM)
