extends CanvasLayer
## A CUSTOM MISSION RUN AS A TEST (the Developer 2026-12-22: "the spectate feature would be nice to allow the mission to run as a
## test and the player can jump in and spectate whats going on"): what the free camera (scripts/free_cam.gd) puts over a
## MISSION BUILDER flight. It keeps the record (test_log.gd) however the mission is flown; while you WATCH it also has:
##   M      the live map (live_map.gd) with the mission's own events and wave sets beside it: what has fired and when, what
##          the rest wait for, how many waves each set has sent. A click on something follows it, on the ground: goes there.
##   P      stops the mission; the camera still moves. - and + the speed (as fast as the PC keeps up; the panel says how fast
##          it really goes). STOP on an event's row stops the mission when that event fires (Codex's advice, 2026-12-22).
##   F6     you take the followed TSF, or your own (FreeCam); the record says when, so losses can be judged.
## RUN IT AGAIN flies the same roll again, a FRESH seed's too. Leaving goes back to the MISSION BUILDER's TEST RESULT page
## (operations_page.gd, `back`), the same draft open.
## TESTS: --op-watch flies an --op-file as WATCH does; --op-test=<report.json> with --op-minutes=<n>: the headless test run
## (tools/mission_kit/test-operation.cmd), which writes the report and quits at the mission's end or n minutes into the fight.

const Log = preload("res://scripts/custom_missions/test_log.gd")
const LiveMap = preload("res://scripts/custom_missions/live_map.gd")
const Pilot = preload("res://scripts/custom_missions/test_pilot.gd")
const COL_W := 380.0
const CYAN := Color(0.45, 0.85, 1.0)
const AMBER := Color(1.0, 0.7, 0.3)
const DIM := Color(0.62, 0.8, 0.9)
const PALE := Color(0.86, 0.92, 0.96)
const GREEN := Color(0.45, 1.0, 0.6)
const RED := Color(1.0, 0.45, 0.4)
const SPEEDS := [1, 2, 4]
const TOAST_S := 9.0
const KIND_COL := {"event": GREEN, "wave": Color(1.0, 0.6, 0.5), "loss": RED, "stage": CYAN, "end": AMBER}

static var stops := {}  # event id -> true: stop the mission when it fires (kept from one run to the next)

var fc  # FreeCam
var m  # main.gd
var log_: RefCounted
var pilot: RefCounted  # test_pilot.gd: takes your TSF where the events need it while nobody flies it
var doc := {}
var map
var map_open := false
var speed := 1
var _hz := 60
var _root: Control
var _shade: ColorRect
var _edge: ColorRect
var _col: VBoxContainer
var _clock: Label
var _stage: Label
var _what: Label
var _stop_b: Button
var _speed_b := {}
var _take_b: Button
var _rows := {}  # event id -> [time label, state label, stop button]
var _sets := {}  # wave set -> [count label, state label]
var _feed: Label
var _toasts: VBoxContainer
var _ui_t := 0.0
var _t0 := -1.0
var _rate := 1.0
var _rate_us := 0
var _rate_t := 0.0
var _words = null  # operation_editor.gd, never shown: its names and sentences
var _plan: Array = []
var _saved := false
# the headless test run
var _out := ""
var _minutes := 15.0


func setup(cam, d: Dictionary) -> void:
	fc = cam
	m = cam.m
	doc = d.duplicate(true)
	layer = 88  # (under the pause menu's 90)
	process_mode = Node.PROCESS_MODE_ALWAYS
	_hz = Engine.physics_ticks_per_second
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--op-test="):
			_out = a.substr(10)
		elif a.begins_with("--op-minutes="):
			_minutes = clampf(float(a.substr(13)), 0.5, 120.0)


func _ready() -> void:
	log_ = Log.new()
	map = LiveMap.new()
	map.main = m
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	map.visible = false
	_root.add_child(map)
	_words = load("res://scripts/custom_missions/operation_editor.gd").new()
	_plan = _words.read_only(doc.duplicate(true), map)
	log_.setup(m, doc, _words.fight_beat())
	var evs: Array = (doc.get("changes", {}) as Dictionary).get("events", [])
	for i in evs.size():
		log_.texts[String(evs[i].get("id", ""))] = _words.events._sentence(evs[i], i).trim_prefix("%d.  " % (i + 1)).replace(", .", ", nothing: what it's about isn't there.")  # (player_scale.gd leaves its "do" empty)
		var acts := " and ".join(PackedStringArray((evs[i].get("do", []) as Array).map(func(c): return _words.events._act(c))))
		log_.short[String(evs[i].get("id", ""))] = acts.left(1).to_upper() + acts.substr(1)
	for it in _plan:
		if it["kind"] == "ally":
			log_.unit_names["op_" + String(it["id"]) if it["mine"] else String(it["id"]).trim_prefix("ally:")] = String(it["name"])
		elif it["mine"] and it["kind"] in ["fcp", "farp", "defence", "enemy_tsf", "herd"]:
			log_.unit_names["op_" + String(it["id"])] = String(it["name"])
	for k in _words.waves.sets():
		log_.set_names[k] = _words.waves.name_of(k)
	map.plan = _plan
	map.unit_names = log_.unit_names
	pilot = Pilot.new(m, log_)
	for it in _plan:
		if it["mine"] and it["kind"] in ["herd", "laser"]:
			pilot.names["group:op_" + String(it["id"])] = String(it["name"])
	var add = ((doc.get("changes", {}) as Dictionary).get("place", {}) as Dictionary).get("add", {})
	for id in add:
		if (String(add[id].get("kind", "")) in ["laser", "heavy"] or preload("res://scripts/custom_missions/placements.gd").fort_like(add[id])) and add[id].get("at") is Array:
			log_.places[String(id)] = {"kind": String(add[id]["kind"]), "at": Vector2(float(add[id]["at"][0]), float(add[id]["at"][1]))}
	log_.happened.connect(_toast)
	log_.event_fired.connect(_on_event)
	map.follow.connect(func(what: String, where: Callable): fc.track_it(what, where))
	map.go.connect(func(at: Vector2): fc.go_to(at))
	_build(evs)
	_root.visible = false


## The autopilot's keys for this tick, on to the test pilot (main_debug.gd).
func steer(a: Dictionary) -> Dictionary:
	return pilot.fly(a) if pilot != null else a


func _exit_tree() -> void:
	_speed(1)
	if not _saved and is_instance_valid(m) and m.story != null:
		log_.finish("stopped")
		log_.save(_out)
	if is_instance_valid(_words):
		_words.free()


# --- every frame ----------------------------------------------------------------------------------

func _process(dt: float) -> void:
	if m == null or m.story == null:
		return
	var t := float(m.mission_t)
	if _t0 >= 0.0 and t > _t0:
		log_.tick(t - _t0)
	_t0 = t
	if log_.ended != "" and not _saved:
		_saved = true
		_speed(1)
		log_.save(_out)
	if _out != "":
		_headless(t)
	if DisplayServer.get_name() == "headless":
		return
	_measure(t)
	var up: bool = fc.on and fc.watch
	_root.visible = up
	if not up:
		if map_open:
			show_map(false)
		return
	if map_open:
		if not m.pause_menu.is_open and not BugNote.is_open and Input.mouse_mode != Input.MOUSE_MODE_VISIBLE:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE  # (the pause menu's way out takes the mouse back)
		map.eye = fc.eye
		map.eye_yaw = fc._yaw
		map.live(dt / maxf(Engine.time_scale, 0.01))
	_ui_t -= dt / maxf(Engine.time_scale, 0.01)
	if _ui_t <= 0.0:
		_ui_t = 0.25
		_refresh()


## The mission's seconds a real second, over the last two.
func _measure(t: float) -> void:
	var us := Time.get_ticks_usec()
	if _rate_us == 0 or us - _rate_us > 2000000:
		if _rate_us > 0:
			_rate = (t - _rate_t) * 1e6 / float(us - _rate_us)
		_rate_us = us
		_rate_t = t


func _headless(t: float) -> void:
	var into: float = t - log_.fight_t if log_.fight_t >= 0.0 else -1.0
	if log_.ended == "" and (into >= _minutes * 60.0 or t >= _minutes * 60.0 + 900.0):  # (a fight that never starts ends too)
		log_.finish("time")
	if log_.ended != "":
		if not _saved:
			_saved = true
			log_.save(_out)
		print("OPERATION TEST %s after %s: %s" % [String(log_.ended), log_.clock(t), _out])
		set_process(false)
		get_tree().quit()


# --- the keys (FreeCam hands them on while you watch) -----------------------------------------------

func key(event: InputEventKey) -> bool:
	if event.keycode == KEY_M:
		show_map(not map_open)
	elif event.is_action_pressed("pause"):
		stop_go()
	elif event.keycode in [KEY_EQUAL, KEY_PLUS, KEY_KP_ADD]:
		_speed(SPEEDS[mini(SPEEDS.find(speed) + 1, SPEEDS.size() - 1)])
	elif event.keycode in [KEY_MINUS, KEY_KP_SUBTRACT]:
		_speed(SPEEDS[maxi(SPEEDS.find(speed) - 1, 0)])
	else:
		return false
	_ui_t = 0.0
	return true


func show_map(on: bool) -> void:
	map_open = on
	map.visible = on
	_shade.visible = on
	_edge.visible = on
	_col.visible = on
	_toasts.visible = not on
	if m.hud.radar != null:
		m.hud.radar.want_extents = on  # (each herd's outline: RadarPlot keeps it only while a map is up)
	if on:
		_layout()
		if map.items.is_empty():
			var pts := []
			for it in _plan:
				pts.append(it["at"])
			pts.append(Vector2(m.player.pos.x, m.player.pos.z))
			map.fit(pts)
		map._live_t = 1.0
		_refresh()
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif fc.on and not m.pause_menu.is_open:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func stop_go() -> void:
	fc.freeze(not fc.frozen)
	_ui_t = 0.0


## x2, x4: the same 1/60 s ticks, more of them a real second (Engine.time_scale with the tick rate up to match, so every
## step of the simulation is the size it always is). What the PC can't fit in, it leaves for later: FrameGuard's cap.
func _speed(r: int) -> void:
	speed = r
	Engine.time_scale = float(r)
	Engine.physics_ticks_per_second = _hz * r
	FrameGuard.cap_k = r
	_ui_t = 0.0


## You take the controls (F6): the mission at its own speed, and a mark in the record.
func taken(who: String) -> void:
	_speed(1)
	log_.takeovers.append({"t": snappedf(float(m.mission_t), 0.1), "tsf": who})
	log_._say("stage", "You take the controls" if who == "YOU" else "You take %s's place" % who)


func _on_event(id: String) -> void:
	if stops.has(id) and fc.on and fc.watch:
		fc.freeze(true)
		if not map_open:
			show_map(true)


# --- the screen -----------------------------------------------------------------------------------

func _label(t: String, px: int, col: Color, wrap := false) -> Label:
	var l: Label = m.pause_menu._label(t, px, col)
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


func _button(t: String, cb: Callable, tip := "") -> Button:
	var b: Button = m.pause_menu._button(t, cb)
	b.add_theme_font_size_override("font_size", 15)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.focus_mode = Control.FOCUS_NONE  # (the keyboard flies the camera)
	b.tooltip_text = tip
	b.clip_text = true
	return b


func _row(box: Control, sep := 6) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", sep)
	box.add_child(h)
	return h


func _build(evs: Array) -> void:
	_shade = ColorRect.new()
	_shade.color = Color(0.008, 0.035, 0.05, 0.97)
	_shade.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.add_child(_shade)
	_edge = ColorRect.new()
	_edge.color = Color(CYAN, 0.35)
	_root.add_child(_edge)
	_col = VBoxContainer.new()
	_col.add_theme_constant_override("separation", 5)
	_col.custom_minimum_size = Vector2(COL_W, 0)
	_root.add_child(_col)
	_col.add_child(_label("// TEST RUN", 13, AMBER))
	var rule := ColorRect.new()
	rule.color = Color(CYAN, 0.45)
	rule.custom_minimum_size = Vector2(0, 1)
	_col.add_child(rule)
	var top := _row(_col, 12)
	_clock = _label("0:00", 26, PALE)
	top.add_child(_clock)
	_stage = _label("", 13, CYAN, true)
	_stage.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_stage.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(_stage)
	var sp := _row(_col)
	_stop_b = _button("STOP", stop_go, "P")
	sp.add_child(_stop_b)
	for r in SPEEDS:
		var b := _button("x%d" % r, _speed.bind(r), "- and +")
		sp.add_child(b)
		_speed_b[r] = b
	_what = _label("", 13, DIM, true)
	_col.add_child(_what)
	var cam := _row(_col)
	cam.add_child(_button("NEXT TSF", func(): fc._next_focus(), "TAB"))
	_take_b = _button("TAKE THE CONTROLS", func(): show_map(false); fc.toggle(), "F6")
	cam.add_child(_take_b)
	var sc := ScrollContainer.new()
	sc.name = "List"
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_col.add_child(sc)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 6)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(list)
	list.add_child(_label("EVENTS", 13, AMBER))
	if evs.is_empty():
		list.add_child(_label("This mission has none of its own.", 13, DIM, true))
	for i in evs.size():
		var id := String(evs[i].get("id", ""))
		var h := _row(list, 8)
		var tl := _label("", 13, DIM)
		tl.custom_minimum_size.x = 34
		tl.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		h.add_child(tl)
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 0)
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(v)
		v.add_child(_label("%d.  %s" % [i + 1, String(log_.texts.get(id, id))], 13, PALE, true))
		var st := _label("", 12, DIM, true)
		v.add_child(st)
		var sb := _button("STOP", _toggle_stop.bind(id), "Stops the mission when this event fires.")
		sb.add_theme_font_size_override("font_size", 12)
		sb.size_flags_horizontal = Control.SIZE_SHRINK_END
		sb.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		sb.clip_text = false
		h.add_child(sb)
		_rows[id] = [tl, st, sb]
	if not log_.set_names.is_empty():
		list.add_child(_label("WAVES", 13, AMBER))
	for k in log_.set_names:
		var h := _row(list, 8)
		var n := _label("", 13, DIM)
		n.custom_minimum_size.x = 34
		n.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		h.add_child(n)
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 0)
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(v)
		v.add_child(_label(String(log_.set_names[k]), 13, PALE, true))
		var st := _label("", 12, DIM, true)
		v.add_child(st)
		_sets[k] = [n, st]
	list.add_child(_label("SO FAR", 13, AMBER))
	_feed = _label("", 13, DIM, true)
	list.add_child(_feed)
	var foot := _row(_col)
	foot.add_child(_button("CLOSE MAP", show_map.bind(false), "M"))
	foot.add_child(_button("RUN IT AGAIN", _again, "The same roll from the start."))
	foot.add_child(_button("END TEST", _leave, "Back to the MISSION BUILDER."))
	_toasts = VBoxContainer.new()
	_toasts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toasts.alignment = BoxContainer.ALIGNMENT_BEGIN
	_root.add_child(_toasts)
	_root.resized.connect(_layout)
	for c in [_shade, _edge, _col]:
		c.visible = false
	_layout()


func _layout() -> void:
	var w := _root.size.x
	var h := _root.size.y
	if w < 8.0:
		return
	var k := clampf(h / 720.0, 0.75, 3.0)
	var pw := (COL_W + 44.0) * k
	map.position = Vector2.ZERO
	map.size = Vector2(maxf(w - pw, 64.0), h)
	_shade.position = Vector2(w - pw, 0)
	_shade.size = Vector2(pw, h)
	_edge.position = Vector2(w - pw, 0)
	_edge.size = Vector2(maxf(1.0, k), h)
	UiFrame.sharp(_col, k)
	var sc: ScrollContainer = _col.get_node("List")
	sc.custom_minimum_size.y = 0.0
	sc.custom_minimum_size.y = maxf(h / k - 26.0 - 14.0 - _col.get_combined_minimum_size().y, 80.0)
	_col.reset_size()
	_col.position = Vector2(w - pw + 22.0 * k, 26.0 * k)
	UiFrame.sharp(_toasts, k)
	_toasts.custom_minimum_size.x = 430.0
	_toasts.reset_size()
	_toasts.position = Vector2(w - 446.0 * k, 14.0 * k)
	map.project()


func _refresh() -> void:
	for c in _toasts.get_children():
		var left: float = float(c.get_meta("until")) - Time.get_ticks_msec() / 1000.0
		if left <= 0.0:
			c.queue_free()
		else:
			c.modulate.a = clampf(left / 2.0, 0.0, 1.0)
	if not map_open:
		return
	var t := float(m.mission_t)
	_clock.text = log_.clock(t)
	_stage.text = ("STAGE  %s" % String(m.story.beat.get("id", "")).replace("_", " ").to_upper()) if log_.fight_t >= 0.0 else "BEFORE THE FIGHT"
	_stop_b.text = "GO" if fc.frozen else "STOP"
	_stop_b.add_theme_color_override("font_color", AMBER if fc.frozen else DIM)
	for r in _speed_b:
		_speed_b[r].add_theme_color_override("font_color", AMBER if r == speed else DIM)
	var w := "Following %s." % fc.following() if fc.following() != "" else "Click the map to go there, or a unit to follow it."
	if speed > 1 and not fc.frozen and _rate < speed * 0.85:
		w += "  This PC is keeping up x%.1f." % maxf(_rate, 0.0)
	_what.text = w
	_take_b.text = "TAKE THE CONTROLS" if not fc.focus is Wingman else "TAKE ITS PLACE"
	var evs: Array = (doc.get("changes", {}) as Dictionary).get("events", [])
	map.points = []
	for i in evs.size():
		var e: Dictionary = evs[i]
		var id := String(e.get("id", ""))
		var at: Array = log_.fired.get(id, [])
		var row: Array = _rows[id]
		row[0].text = log_.clock(float(at[-1])) if not at.is_empty() else "—"
		row[0].add_theme_color_override("font_color", GREEN if not at.is_empty() else DIM)
		var wait: String = log_.waiting(e) if at.is_empty() else ("fired %d times" % at.size() if at.size() > 1 else "")
		row[1].text = wait
		row[1].visible = wait != ""
		row[2].add_theme_color_override("font_color", AMBER if stops.has(id) else Color(DIM, 0.55))
		var en = (e.get("when", {}) as Dictionary).get("enter")
		if en is Dictionary and en.get("at") is Array:
			map.points.append([Vector2(float(en["at"][0]), float(en["at"][1])), float(en.get("r", 250.0)), not at.is_empty(), str(i + 1)])
	for k in _sets:
		var st: Dictionary = log_.wave_state(k)
		if st.is_empty():
			continue
		_sets[k][0].text = str(st["sent"]) if int(st["of"]) <= 0 or int(st["of"]) >= 1000000 else "%d/%d" % [st["sent"], st["of"]]
		_sets[k][0].add_theme_color_override("font_color", GREEN if int(st["sent"]) > 0 else DIM)
		var s := "OFF"
		if bool(st["on"]):
			s = "all sent" if float(st["next"]) < 0.0 else ("next wave in %d:%02d" % [int(st["next"]) / 60, int(st["next"]) % 60])
			if String(st["why"]) != "":
				s = "held: " + String(st["why"])
		_sets[k][1].text = s
	var tail := PackedStringArray()
	for l in log_.lines.slice(maxi(log_.lines.size() - 6, 0)):
		tail.append("%s   %s" % [log_.clock(float(l["t"])), l["text"]])
	tail.reverse()
	_feed.text = "\n".join(tail)


func _toggle_stop(id: String) -> void:
	if stops.has(id):
		stops.erase(id)
	else:
		stops[id] = true
	_ui_t = 0.0


## What just happened, over the picture while the map's down.
func _toast(kind: String, text: String) -> void:
	if _toasts == null:
		return
	while _toasts.get_child_count() >= 4:
		var c := _toasts.get_child(0)
		_toasts.remove_child(c)
		c.queue_free()
	var l := _label("%s   %s" % [log_.clock(float(m.mission_t)), text], 14, KIND_COL.get(kind, PALE), true)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	l.custom_minimum_size.x = 430.0
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	l.add_theme_constant_override("outline_size", 4)
	l.set_meta("until", Time.get_ticks_msec() / 1000.0 + TOAST_S)
	_toasts.add_child(l)


## It goes back to the MISSION BUILDER (not to CUSTOM MISSIONS' list, or a run from the command line).
func to_builder() -> bool:
	return String(load("res://scripts/custom_missions/operations_page.gd").back.get("to", "")) == "builder"


# --- the ways out -----------------------------------------------------------------------------------

func _again() -> void:
	get_tree().paused = false
	_saved = true  # (this run's record isn't the result: the next one's is)
	_speed(1)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().reload_current_scene.call_deferred()


func _leave() -> void:
	get_tree().paused = false
	_speed(1)
	m._return_to_base("END TEST on the test run's panel")
