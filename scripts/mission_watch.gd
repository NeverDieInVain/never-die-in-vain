class_name MissionWatch
extends Control
## MISSION WATCH, the lounge terminal beside the MISSION BOARD: follow a sortie flown from this
## lobby on a green-phosphor tactical map. Not video: the sortie's machine sends a small tactical
## feed (scripts/watch_feed.gd) only while someone here has this open (a "watch" keepalive every
## KEEPALIVE seconds; closing it sends "off"). Shows:
##   the map (follow-cam on one pilot, or the whole area: M), the formations as amber masses with
##   head-counts, broken-off BETA, Laser-class sites, the waypoint; pilot cards (portrait, status,
##   integrity, kills); the objective; the mission clock; a scrolling datalink of the radio's
##   subtitles; a "signal" that flickers, and drops out when the feed stops.
## Keys: A / D (or click a card) follow the previous / next pilot, M map mode, W / S zoom (follow),
## TAB next sortie (if several are out), ENTER type to the wing (the line at the foot of the
## datalink: it reaches their cockpit datalink as "[BASE] NAME> ..."; their datalink chat shows
## here too), E or ESC close. No sortie out: NO ACTIVE SORTIE and the
## recent results (Net.recent_results).
## Flight 2 out on its own sortie (FlightTwo, flown off-screen: the Developer 2026-11-02, "i cant watch them on mission
## console"): with no live sortie, its page instead (_flight2): the mission, the status and how far through, the crew,
## and the flight's radio log so far, as the MISSION BOARD's FLIGHT 2 tab has it.

signal closed

const KEEPALIVE := 4.0
const GREEN := Color(0.35, 1.0, 0.5)
const GREEN_DIM := Color(0.2, 0.55, 0.3)
const GREEN_DARK := Color(0.05, 0.16, 0.08)
const AMBER := Color(1.0, 0.72, 0.2)
const AMBER_DIM := Color(0.6, 0.4, 0.1)
const RED := Color(1.0, 0.3, 0.2)
const BG := Color(0.01, 0.04, 0.02, 0.97)
const RANGES := [2000.0, 4000.0, 8000.0, 16000.0]  # follow-cam radius (m)
const LOG_KEEP := 40

var look_of: Callable  # slot -> look Dictionary (the lounge's pilots), for a human's portrait
var sortie_key := -1  # Net.sorties key (the sortie machine's lobby slot) being watched
var follow := -1  # slot followed (-1: the first)
var area_mode := false
var range_i := 1
var snap := {}  # latest unpacked snapshot
var _prev := {}  # slot -> Vector2 position in the previous snapshot (interpolation)
var _snap_ms := 0
var _roster := {}  # slot -> [label, name, portrait, human]
var _mission := ""
var _obj := ""
var _facts := ""  # a modular sortie's revealed facts (StorySortie: what's been briefed or has happened)
var _log: Array = []  # [mission secs, who, colour, text]
var _keep_t := 0.0
var _t := 0.0
var _glitch := 0.0
var _glitch_y := 0.0
var _faces := {}
var _cards: Array = []  # [Rect2, slot] for clicks
var _font: Font
var _rx_bytes := 0
var _rx_t := 0.0
var rx_rate := 0.0  # feed bytes/s received (tests log it)
var _stats := "--netstats" in OS.get_cmdline_user_args() or "--watchstats" in OS.get_cmdline_user_args()
var _edit: LineEdit  # type to the wing
var _overlay_was := false
# The terminal speaker: the sortie's radio, heard here from the lounge's own copies of the takes
# (the feed says which clips played). A lo-fi bus; one line at a time with a short queue, plus one
# channel for lines that went out over the top. Only while the terminal is open; V mutes it.
const RADIO_BUS := "WatchTerminal"
const RADIO_DB := -7.0
const QUEUE_MAX := 3
const LEAD_IN := 0.2  # a take's baked click and hiss (Radio.LEAD_IN)
var radio_on := true
var _sp_main: AudioStreamPlayer
var _sp_over: AudioStreamPlayer
var _hear_q: Array = []  # [clips, id, dB]
var _cur: Array = []  # clips still to play in the line on the main channel
var _radio_btn := Rect2()
var played: Array = []  # (tests) the line ids heard here, in order
var _note := ""  # a one-off word under the line ("slow down")
var _note_t := 0.0


func _ready() -> void:
	_font = Game.font
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	Net.watch_feed.connect(_on_feed)
	Net.watch_text.connect(_on_text)
	Net.chat.connect(_on_chat)
	_ensure_bus()
	_sp_main = AudioStreamPlayer.new()
	_sp_over = AudioStreamPlayer.new()
	for sp in [_sp_main, _sp_over]:
		sp.bus = RADIO_BUS
		sp.volume_db = RADIO_DB
		add_child(sp)
	_sp_main.finished.connect(_next_clip)
	_edit = LineEdit.new()
	_edit.max_length = Net.CHAT_MAX
	_edit.placeholder_text = "ENTER  type to the wing..."
	_edit.add_theme_font_override("font", Game.font)
	_edit.add_theme_font_size_override("font_size", 13)
	_edit.add_theme_color_override("font_color", AMBER)
	_edit.add_theme_color_override("font_placeholder_color", GREEN_DIM)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.0, 0.08, 0.03)
	sb.border_color = GREEN_DIM
	sb.set_border_width_all(1)
	sb.set_content_margin_all(4)
	_edit.add_theme_stylebox_override("normal", sb)
	_edit.add_theme_stylebox_override("focus", sb)
	_edit.visible = false
	add_child(_edit)
	_edit.text_submitted.connect(_send_chat)
	_edit.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventKey and e.pressed and e.keycode == KEY_ESCAPE:
			_edit.release_focus()
			_edit.accept_event())
	_pick_sortie(0)
	if Net.hosting and Net.hosting._overlay and Net.hosting._overlay.visible:
		_overlay_was = true
		Net.hosting._overlay.visible = false


func _exit_tree() -> void:
	_subscribe(false)
	if _overlay_was:  # (the host's HOSTING status, tucked away while the terminal has the screen)
		Net.hosting._overlay.visible = true


## The sorties out right now (Net.sorties keys), in a stable order.
static func sortie_keys() -> Array:
	var out := []
	for k in Net.sorties:
		if not (Net.sorties[k]["slots"] as Array).is_empty() and k != Net.my_slot:
			out.append(k)
	out.sort()
	return out


func _pick_sortie(step: int) -> void:
	var keys := sortie_keys()
	var k := -1
	if not keys.is_empty():
		var i := keys.find(sortie_key)
		k = keys[posmod((i if i >= 0 else 0) + step, keys.size())]
	if k == sortie_key:
		return
	_subscribe(false)
	sortie_key = k
	snap = {}
	_prev = {}
	_roster = {}
	_log.clear()
	_obj = ""
	_facts = ""
	_mission = String(Net.sorties[k]["name"]) if k >= 0 else ""
	_subscribe(true)


func _subscribe(on: bool) -> void:
	if sortie_key >= 0 and Net.online():
		Net.send_lounge("watch", {"on": on}, sortie_key)
	_keep_t = KEEPALIVE


func _on_feed(slot: int, data: PackedByteArray) -> void:
	if slot != sortie_key:
		return
	_rx_bytes += data.size()
	var d := WatchFeed.unpack(data)
	if d.is_empty():
		return
	_prev.clear()
	for p in snap.get("pilots", []):
		_prev[p["slot"]] = _pilot_pos(p)
	snap = d
	_snap_ms = Time.get_ticks_msec()
	if follow < 0 or not _has(follow):
		follow = -1
		for p in d["pilots"]:
			if p["fl"] & WatchFeed.FL_ME:
				follow = p["slot"]
		if follow < 0 and not (d["pilots"] as Array).is_empty():
			follow = d["pilots"][0]["slot"]


func _on_text(slot: int, kind: String, text: String) -> void:
	if slot != sortie_key:
		return
	_rx_bytes += text.length()
	match kind:
		"roster":
			var r = JSON.parse_string(text)
			if r is Dictionary:
				_mission = String(r.get("mission", _mission))
				_roster.clear()
				for row in r.get("pilots", []):
					if row is Array and row.size() >= 5:
						_roster[int(row[0])] = [String(row[1]), String(row[2]), String(row[3]), bool(row[4])]
		"obj":
			_obj = text
		"facts":
			_facts = text
		"chat":  # the pilot flying a local sortie, on their datalink
			var names: Array = Net.sorties[sortie_key]["names"] if Net.sorties.has(sortie_key) else []
			_add_log(String(names[0]) if not names.is_empty() else "PILOT", GREEN, Net.clean_chat(text))
		"base":  # the base (this terminal, or another one) to the wing
			var parts := text.split("\n", true, 1)
			if parts.size() == 2:
				_add_log("[BASE] " + parts[0], AMBER, Net.clean_chat(parts[1]))
		"radio":
			var r = JSON.parse_string(text)
			if r is Array and r.size() >= 4:
				_log.append([int(snap.get("t", 0)), String(r[0]), Color.html(String(r[2])) if Color.html_is_valid(String(r[2])) else GREEN, String(r[3]), String(r[1])])
				if _log.size() > LOG_KEEP:
					_log.pop_front()
				if r.size() >= 7 and r[4] is Array:
					_hear(r[4], int(r[5]) == 1, String(r[6]), float(r[7]) if r.size() > 7 else 0.0)


## A pilot in the watched sortie typing on their datalink (a host-run group: their usual chat).
func _on_chat(slot: int, text: String) -> void:
	if sortie_key < 0 or not Net.sorties.has(sortie_key) or not slot in (Net.sorties[sortie_key]["slots"] as Array):
		return
	_add_log(String(Net.roster[slot]["name"]) if Net.roster.has(slot) else "0%d" % slot, GREEN, Net.clean_chat(text))


func _add_log(who: String, col: Color, text: String) -> void:
	_log.append([int(snap.get("t", 0)), who + ">", col, text, ""])
	if _stats:
		LogBatch.out("WATCH datalink: %s> %s" % [who, text])
	if _log.size() > LOG_KEEP:
		_log.pop_front()


func _send_chat(text: String) -> void:
	if sortie_key >= 0 and Net.send_watch_chat(sortie_key, text):
		_edit.clear()
		if _stats:
			LogBatch.out("WATCH chat sent to slot %d: %s" % [sortie_key, Net.clean_chat(text)])
	elif Net.clean_chat(text) != "":
		_note = "(the link is busy: slow down)"
		_note_t = 2.5
	_edit.release_focus()


## The terminal's lo-fi speaker bus: narrower and grittier than the cockpit radio.
static func _ensure_bus() -> void:
	if AudioServer.get_bus_index(RADIO_BUS) >= 0:
		return
	AudioServer.add_bus()
	var i := AudioServer.bus_count - 1
	AudioServer.set_bus_name(i, RADIO_BUS)
	AudioServer.set_bus_send(i, Game.radio_bus())  # (VOICE ACTING, RADIO VOICES: muted with the settings)
	var hp := AudioEffectHighPassFilter.new()
	hp.cutoff_hz = 520.0
	AudioServer.add_bus_effect(i, hp)
	var lp := AudioEffectLowPassFilter.new()
	lp.cutoff_hz = 2900.0
	AudioServer.add_bus_effect(i, lp)
	var d := AudioEffectDistortion.new()
	d.mode = AudioEffectDistortion.MODE_LOFI
	d.drive = 0.22
	d.post_gain = -2.0
	AudioServer.add_bus_effect(i, d)


func set_radio(on: bool) -> void:
	radio_on = on
	if not on:
		_hear_q.clear()
		_cur.clear()
		_sp_main.stop()
		_sp_over.stop()


## A line the sortie's radio played: queue it on the main channel, or (heard over the top there)
## on the second channel if it's free, else let it go.
func _hear(clips: Array, over: bool, id: String, db: float) -> void:
	if not radio_on or clips.is_empty():
		return  # (muted, or nothing recorded: the subtitle is all there is)
	if over:
		if not _sp_over.playing:
			if _play(_sp_over, String(clips[-1]), db):  # (its last part: the body of a call)
				_heard(id, clips)
		return
	_hear_q.append([clips, id, db])
	while _hear_q.size() > QUEUE_MAX:
		_hear_q.pop_front()  # (fallen behind: the oldest goes)
	if not _sp_main.playing and _cur.is_empty():
		_next_clip()


func _next_clip() -> void:
	if not radio_on:
		return
	if _cur.is_empty():
		if _hear_q.is_empty():
			return
		var item: Array = _hear_q.pop_front()
		_cur = (item[0] as Array).duplicate()
		_cur.append(item[2])  # (its dB rides at the end)
		_heard(String(item[1]), item[0])
	if _cur.size() <= 1:
		_cur.clear()
		return
	var db: float = _cur[-1]
	var clip := String(_cur.pop_front())
	if not _play(_sp_main, clip, db) and _cur.size() > 1:
		_next_clip()


func _play(sp: AudioStreamPlayer, clip: String, db: float) -> bool:
	var path := ""
	for ext in ["wav", "ogg", "mp3"]:
		var p := "res://audio/radio/%s.%s" % [clip, ext]
		if ResourceLoader.exists(p):
			path = p
			break
	if path == "":
		return false
	var s: AudioStream = load(path)
	sp.stream = s
	sp.volume_db = RADIO_DB + db
	DevFlags.note("mission_watch", clip, sp)
	sp.play(LEAD_IN if not clip.contains("/") and s.get_length() > LEAD_IN + 0.5 else 0.0)  # (a whole take: skip its baked click)
	return true


func _heard(id: String, clips: Array) -> void:
	played.append(id)
	if _stats:
		LogBatch.out("WATCH audio played: %s %s" % [id, clips])


func _has(slot: int) -> bool:
	for p in snap.get("pilots", []):
		if p["slot"] == slot:
			return true
	return false


func _pilot(slot: int) -> Dictionary:
	for p in snap.get("pilots", []):
		if p["slot"] == slot:
			return p
	return {}


## Where a pilot is drawn: between the last two snapshots, then dead-reckoned a little on.
func _pilot_pos(p: Dictionary) -> Vector2:
	var cur: Vector2 = p["pos"]
	var k := clampf((Time.get_ticks_msec() - _snap_ms) / (WatchFeed.RATE * 1000.0), 0.0, 1.6)
	if _prev.has(p["slot"]) and k <= 1.0:
		return (_prev[p["slot"]] as Vector2).lerp(cur, k)
	var fd := Vector2(-sin(float(p["hd"])), -cos(float(p["hd"])))
	return cur + fd * float(p["spd"]) * WatchFeed.RATE * (k - 1.0) * 0.8 if k > 1.0 else cur


func _process(dt: float) -> void:
	_t += dt
	_keep_t -= dt
	if _keep_t <= 0.0:
		_subscribe(true)  # keepalive (also picks the sortie up again after a reconnect)
	var keys := sortie_keys()
	if not keys.has(sortie_key) and (sortie_key >= 0 or not keys.is_empty()):
		sortie_key = -2  # (gone, or a new one up: pick again)
		_pick_sortie(0)
	_rx_t += dt
	if _rx_t >= 2.0:
		rx_rate = _rx_bytes / _rx_t
		if _stats and sortie_key >= 0:
			LogBatch.out("WATCH rx: %.0f B/s from slot %d (%d pilots, %d formations)" % [rx_rate, sortie_key, (snap.get("pilots", []) as Array).size(), (snap.get("blobs", []) as Array).size()])
		_rx_bytes = 0
		_rx_t = 0.0
	if randf() < dt * 0.35:
		_glitch = 0.18
		_glitch_y = randf()
	_glitch = maxf(_glitch - dt, 0.0)
	_note_t = maxf(_note_t - dt, 0.0)
	if not _sp_main.playing:
		_next_clip()
	_edit.visible = sortie_key >= 0 and Net.online()
	queue_redraw()


func cycle(step: int) -> void:
	var ps: Array = snap.get("pilots", [])
	if ps.is_empty():
		return
	var i := 0
	for j in ps.size():
		if ps[j]["slot"] == follow:
			i = j
	follow = ps[posmod(i + step, ps.size())]["slot"]
	area_mode = false


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	var used := true
	match event.keycode:
		KEY_A, KEY_LEFT:
			cycle(-1)
		KEY_D, KEY_RIGHT:
			cycle(1)
		KEY_M:
			area_mode = not area_mode
		KEY_W, KEY_UP:
			range_i = maxi(range_i - 1, 0)
		KEY_S, KEY_DOWN:
			range_i = mini(range_i + 1, RANGES.size() - 1)
		KEY_V:
			set_radio(not radio_on)
		KEY_TAB:
			_pick_sortie(1)
		KEY_E:
			closed.emit()
		KEY_ENTER, KEY_KP_ENTER:
			if _edit.visible:
				_edit.grab_focus()
		_:
			used = false
	if used:
		get_viewport().set_input_as_handled()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if _radio_btn.has_point(event.position):
			set_radio(not radio_on)
			accept_event()
		for c in _cards:
			if (c[0] as Rect2).has_point(event.position):
				follow = c[1]
				area_mode = false
				accept_event()


# --- drawing ---

func _face(portrait: String) -> Texture2D:
	if _faces.has(portrait):
		return _faces[portrait]
	var tex: Texture2D = null
	if portrait.begins_with("@"):
		var look = look_of.call(int(portrait.substr(1))) if look_of.is_valid() else {}
		if look is Dictionary and not look.is_empty():
			tex = PilotPortrait.texture(look)
	else:
		var path := "res://assets/portraits/%s.png" % portrait.to_lower()
		if ResourceLoader.exists(path):
			tex = load(path)
	_faces[portrait] = tex
	return tex


func _draw() -> void:
	var vs := get_viewport_rect().size
	var r := Rect2(vs * 0.04, vs * 0.92)
	var flick := 0.9 + 0.1 * sin(_t * 31.0) * sin(_t * 7.3)
	var lost := sortie_key >= 0 and (snap.is_empty() or Time.get_ticks_msec() - _snap_ms > 3000)
	draw_rect(r, BG)
	draw_rect(r, GREEN_DIM, false, 2.0)
	var fs := clampi(int(vs.y / 40.0), 11, 18)  # type scales with the window
	var x0 := r.position.x + 14
	var y := r.position.y + fs + 10
	_text(Vector2(x0, y), "MISSION WATCH  /  作戦監視", fs + 4, GREEN * flick)
	var keys := sortie_keys()
	var head := "NO ACTIVE SORTIE"
	if sortie_key < 0 and FlightTwo.is_out():
		head = "FLIGHT 2: %s" % FlightTwo.flight_name()
	if sortie_key >= 0:
		head = "%s   %s" % [_mission if _mission != "" else "SORTIE", "(%d/%d)" % [keys.find(sortie_key) + 1, keys.size()] if keys.size() > 1 else ""]
	_text(Vector2(r.position.x + r.size.x * 0.42, y), head, fs + 2, AMBER * flick)
	_signal(Vector2(r.end.x - 120, y - fs), lost, fs)
	var rt := "RADIO ON  (V)" if radio_on else "RADIO MUTED  (V)"
	var rw := _font.get_string_size(Lang.t(rt), HORIZONTAL_ALIGNMENT_LEFT, -1, fs - 3).x
	_radio_btn = Rect2(Vector2(r.end.x - 136 - rw - 12, y - fs), Vector2(rw + 10, fs + 6))
	draw_rect(_radio_btn, GREEN_DARK if radio_on else Color(0.2, 0.08, 0.02))
	_text(_radio_btn.position + Vector2(5, fs), rt, fs - 3, GREEN if radio_on else AMBER)
	if radio_on and (_sp_main.playing or _sp_over.playing):  # the speaker grille, lit while it talks
		for i in 3:
			draw_rect(Rect2(_radio_btn.position + Vector2(-8 - i * 5, 4 + i * 2), Vector2(3, fs - 2 - i * 4)), Color(GREEN, 0.4 + 0.5 * absf(sin(_t * 9.0 + i))))
	var body := Rect2(r.position + Vector2(12, fs * 2 + 22), r.size - Vector2(24, fs * 2 + 22 + fs + 18))
	if sortie_key < 0 and FlightTwo.is_out():
		_flight2(body, fs, flick)
	elif sortie_key < 0:
		_idle(body, fs, flick)
	else:
		_live(body, fs, flick, lost)
	var help := "A / D  FOLLOW PILOT     M  %s     W / S  ZOOM     ENTER  TYPE TO THE WING     V  RADIO     %sE / ESC  CLOSE" % ["WHOLE AREA" if not area_mode else "FOLLOW CAM", "TAB  NEXT SORTIE     " if keys.size() > 1 else ""]
	_text(Vector2(x0, r.end.y - 10), help if sortie_key >= 0 else "E / ESC  CLOSE", fs - 2, GREEN_DIM)
	# The CRT: scanlines, a rolling bright band, now and then a torn line.
	for yy in range(int(r.position.y), int(r.end.y), 3):
		draw_line(Vector2(r.position.x, yy), Vector2(r.end.x, yy), Color(0, 0, 0, 0.22))
	var band := r.position.y + fmod(_t * 60.0, r.size.y)
	draw_rect(Rect2(r.position.x, band, r.size.x, 22), Color(GREEN, 0.035))
	if _glitch > 0.0:
		var gy := r.position.y + _glitch_y * r.size.y
		draw_rect(Rect2(r.position.x, gy, r.size.x, 3 + 6 * _glitch), Color(GREEN, 0.18))
		draw_rect(Rect2(r.position.x + 30, gy + 8, r.size.x * 0.6, 2), Color(0, 0, 0, 0.6))


func _text(at: Vector2, s: String, sz: int, col: Color, w := -1.0) -> void:
	draw_string(_font, at, Lang.t(s), HORIZONTAL_ALIGNMENT_LEFT, w, sz, col)


func _signal(at: Vector2, lost: bool, fs: int) -> void:
	var live := sortie_key >= 0 and not lost
	var bars := 0 if not live else (4 if _glitch <= 0.0 else 2)
	for i in 4:
		var h := 4.0 + i * 4.0
		draw_rect(Rect2(at + Vector2(i * 7, 18 - h), Vector2(5, h)), GREEN if i < bars else GREEN_DARK)
	var tag := "LIVE" if live else ("NO SIGNAL" if sortie_key >= 0 else "STANDBY")
	var col := RED if live and int(_t * 2.0) % 2 == 0 else (AMBER if not live else GREEN)
	if live:
		draw_circle(at + Vector2(38, 12), 4.0, col)
	_text(at + Vector2(46, 17), tag, fs - 2, col)


func _idle(body: Rect2, fs: int, flick: float) -> void:
	var c := body.get_center() - Vector2(0, body.size.y * 0.18)
	var rad := minf(body.size.y * 0.22, 110.0)
	draw_arc(c, rad, 0, TAU, 48, GREEN_DIM, 1.5)
	draw_arc(c, rad * 0.5, 0, TAU, 32, GREEN_DARK, 1.0)
	var a := _t * 1.6
	for i in 10:
		draw_line(c, c + Vector2(cos(a - i * 0.05), sin(a - i * 0.05)) * rad, Color(GREEN, 0.5 - i * 0.05), 2.0)
	var s := "NO ACTIVE SORTIE"
	var w := _font.get_string_size(Lang.t(s), HORIZONTAL_ALIGNMENT_LEFT, -1, fs + 10).x
	if int(_t * 1.5) % 3 != 0:
		_text(Vector2(c.x - w * 0.5, c.y + rad + fs + 22), s, fs + 10, AMBER * flick)
	var y := c.y + rad + fs * 2 + 40
	var x := body.position.x + body.size.x * 0.2
	_text(Vector2(x, y), "RECENT RESULTS  /  戦果記録", fs, GREEN)
	y += fs + 10
	if Net.recent_results.is_empty():
		_text(Vector2(x, y), "(none since you came on shift)", fs - 2, GREEN_DIM)
	for res in Net.recent_results:
		if y > body.end.y - 4:
			break
		_text(Vector2(x, y), "%s  %s" % [res["at"], res["name"]], fs - 1, AMBER)
		_text(Vector2(x + body.size.x * 0.32, y), String(res["line"]), fs - 1, GREEN)
		y += fs + 6


## Flight 2's page: no feed (it's flown off-screen), only what the base hears of it.
func _flight2(body: Rect2, fs: int, flick: float) -> void:
	var o: Dictionary = FlightTwo.state().get("out", {})
	var x := body.position.x + 6
	var y := body.position.y + fs
	_text(Vector2(x, y), "MISSION:  %s   (%s, GRADE %s)" % [String(o.get("mission", "")), String(o.get("zone_name", "")), String(o.get("grade", ""))], fs, AMBER * flick, body.size.x - 12)
	y += fs + 10
	var stt := FlightTwo.status(o)
	_text(Vector2(x, y), "STATUS:  %s" % stt, fs + 2, (RED if stt == "NO CONTACT" else GREEN) * flick)
	y += 10
	var bar := Rect2(x, y, body.size.x * 0.5, fs * 0.7)
	draw_rect(bar, GREEN_DARK)
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * FlightTwo.progress(o), bar.size.y)), GREEN * flick)
	var left := maxi(int(float(o.get("eta", 0.0)) - FlightTwo.now()), 0)
	_text(Vector2(bar.end.x + 12, bar.end.y), "BACK IN ~%d MIN" % ceili(left / 60.0) if left > 0 else "INBOUND", fs - 2, GREEN_DIM)
	y = bar.end.y + fs + 14
	_text(Vector2(x, y), "CREW  /  搭乗員", fs, GREEN)
	y += fs + 6
	for c in o.get("crew", []):
		_text(Vector2(x + 8, y), "%s-%d   %s   %s" % [FlightTwo.fl().to_upper(), int(c.get("slot", 0)), String(c.get("cs", "")).to_upper(), String(c.get("name", ""))], fs - 1, AMBER * flick)
		y += fs + 4
	y += 8
	_text(Vector2(x, y), "RADIO LOG  /  無線記録", fs, GREEN)
	y += fs + 6
	var cols := {"cyan": GREEN, "amber": AMBER, "red": RED}
	var lg := FlightTwo.log_now(o)
	var room := maxi(int((body.end.y - y) / (fs + 5)), 1)
	for e in lg.slice(maxi(lg.size() - room, 0)):
		_text(Vector2(x + 8, y), String(e[1]), fs - 1, cols.get(String(e[2]), GREEN) * flick, body.size.x - 20)
		y += fs + 5
	if lg.is_empty():
		_text(Vector2(x + 8, y), "(nothing on the net yet)", fs - 2, GREEN_DIM)


func _live(body: Rect2, fs: int, flick: float, lost: bool) -> void:
	# The objective and the clock.
	var t := int(snap.get("t", 0))
	_text(body.position + Vector2(2, fs), "OBJECTIVE:  %s" % (_obj if _obj != "" else "-"), fs, AMBER * flick, body.size.x * 0.66)
	var st := "T+%02d:%02d   KILLS %d   LASER-CLASS %d" % [t / 60, t % 60, int(snap.get("kills", 0)), int(snap.get("lasers_alive", 0))]
	var sw := _font.get_string_size(Lang.t(st), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	_text(Vector2(body.end.x - sw - 4, body.position.y + fs), st, fs, GREEN * flick)
	var top := body.position.y + fs + 10
	if _facts == "" and Net.sorties.has(sortie_key):
		_facts = String(Net.sorties[sortie_key].get("facts", ""))
	if _facts != "":
		_text(Vector2(body.position.x + 2, top + fs - 6), "REPORTS:  %s" % _facts, fs - 1, GREEN * flick, body.size.x - 6)
		top += fs + 4
	var side := minf(body.size.y - (top - body.position.y), body.size.x * 0.56)
	var map := Rect2(body.position.x, top, side, side)
	_map(map, fs, flick)
	var right := Rect2(map.end.x + 14, top, body.end.x - map.end.x - 14, side)
	var log_top := _pilot_cards(right, fs, flick)
	_datalink(Rect2(right.position.x, log_top + 6, right.size.x, right.end.y - log_top - 6), fs)
	if lost:
		_static(map)
		var s := "SIGNAL LOST - REACQUIRING" if not snap.is_empty() else "ACQUIRING SIGNAL..."
		var w := _font.get_string_size(Lang.t(s), HORIZONTAL_ALIGNMENT_LEFT, -1, fs + 4).x
		if int(_t * 2.0) % 2 == 0:
			_text(map.get_center() - Vector2(w * 0.5, 0), s, fs + 4, AMBER)


func _static(r: Rect2) -> void:
	for i in 140:
		var p := r.position + Vector2(randf() * r.size.x, randf() * r.size.y)
		draw_rect(Rect2(p, Vector2(2 + randf() * 6, 2)), Color(GREEN, randf() * 0.35))


## World (x, z: north up, +z down the screen) to the map.
func _to(r: Rect2, centre: Vector2, sc: float, w: Vector2) -> Vector2:
	return r.get_center() + (w - centre) * sc


func _map(r: Rect2, fs: int, flick: float) -> void:
	if r.size.x < 24.0 or r.size.y < 24.0:
		return  # (no room for it: a tiny window, or headless; has_point on a negative rect errors every frame)
	draw_rect(r, Color(0.0, 0.07, 0.03))
	var pilots: Array = snap.get("pilots", [])
	var centre := Vector2.ZERO
	var radius: float = RANGES[range_i]
	var fp := _pilot(follow)
	if area_mode or fp.is_empty():
		var bb := Rect2()
		var first := true
		for p in pilots:
			bb = Rect2(p["pos"], Vector2.ZERO) if first else bb.expand(p["pos"])
			first = false
		for b in snap.get("blobs", []):
			bb = Rect2(b["pos"], Vector2.ZERO) if first else bb.expand(b["pos"])
			first = false
		for l in snap.get("lasers", PackedVector2Array()):
			bb = bb.expand(l)
		centre = bb.get_center()
		radius = maxf(maxf(bb.size.x, bb.size.y) * 0.5 + 1500.0, 3000.0)
	else:
		centre = _pilot_pos(fp)
	var sc := r.size.x * 0.5 / radius
	# A grid every km (every 5 km when wide), labelled, and the range.
	var step := 1000.0 if radius <= 8000.0 else 5000.0
	var gx := floorf((centre.x - radius) / step) * step
	while gx <= centre.x + radius:
		var x := _to(r, centre, sc, Vector2(gx, 0)).x
		if x >= r.position.x and x <= r.end.x:
			draw_line(Vector2(x, r.position.y), Vector2(x, r.end.y), GREEN_DARK, 1.0)
		gx += step
	var gz := floorf((centre.y - radius) / step) * step
	while gz <= centre.y + radius:
		var yy := _to(r, centre, sc, Vector2(0, gz)).y
		if yy >= r.position.y and yy <= r.end.y:
			draw_line(Vector2(r.position.x, yy), Vector2(r.end.x, yy), GREEN_DARK, 1.0)
		gz += step
	_text(r.position + Vector2(6, r.size.y - 6), "GRID %d km   %s" % [int(step / 1000.0), "WHOLE AREA" if area_mode or fp.is_empty() else "FOLLOW %s" % _label(follow)], fs - 3, GREEN_DIM)
	_text(r.position + Vector2(r.size.x * 0.5 - 4, fs), "N", fs - 2, GREEN_DIM)
	# The formations: soft amber masses (rotated with their march), head-counts beside them.
	for b in snap.get("blobs", []):
		var q := _to(r, centre, sc, b["pos"])
		var rx := maxf(float(b["rx"]) * sc, 3.0)
		var rz := maxf(float(b["rz"]) * sc, 3.0)
		if q.x < r.position.x - rx or q.x > r.end.x + rx or q.y < r.position.y - rz or q.y > r.end.y + rz:
			_edge_tick(r, q, AMBER)
			continue
		var pts := PackedVector2Array()
		var rot := -float(b["hd"])
		for i in 20:
			var a := TAU * i / 20.0
			pts.append(q + Vector2(cos(a) * rx, sin(a) * rz).rotated(rot))
		pts = _clip_poly(pts, r)
		if pts.size() >= 3:
			draw_colored_polygon(pts, Color(AMBER, 0.16 + (0.1 if b["engaged"] else 0.0)))
			pts.append(pts[0])
			draw_polyline(pts, Color(AMBER, 0.7) * flick, 1.5)
		if r.has_point(q):
			_text(q + Vector2(-14, 4), str(b["n"]), fs - 3, AMBER)
	for d in snap.get("dots", PackedVector2Array()):
		var q := _to(r, centre, sc, d)
		if r.has_point(q):
			draw_rect(Rect2(q - Vector2(1.5, 1.5), Vector2(3, 3)), RED)
	for l in snap.get("lasers", PackedVector2Array()):
		var q := _to(r, centre, sc, l)
		if r.grow(-4).has_point(q):
			var tri := PackedVector2Array([q + Vector2(0, -7), q + Vector2(6, 5), q + Vector2(-6, 5)])
			draw_colored_polygon(tri, RED if int(_t * 3.0) % 2 == 0 else AMBER)
	var wp: Vector2 = snap.get("waypoint", Vector2.ZERO)
	if wp != Vector2.ZERO:
		var q := _to(r, centre, sc, wp)
		if r.grow(-6).has_point(q):
			draw_polyline(PackedVector2Array([q + Vector2(0, -6), q + Vector2(6, 0), q + Vector2(0, 6), q + Vector2(-6, 0), q + Vector2(0, -6)]), AMBER, 1.5)
		else:
			_edge_tick(r, q, AMBER)
	# The wing: arrowheads on their heading; the followed one bright, with a trail of its heading.
	for p in pilots:
		var q := _to(r, centre, sc, _pilot_pos(p))
		var fl: int = p["fl"]
		if not r.grow(-4).has_point(q):
			_edge_tick(r, q, GREEN)
			continue
		if not fl & WatchFeed.FL_ALIVE:
			draw_line(q - Vector2(4, 4), q + Vector2(4, 4), Color(0.5, 0.6, 0.5), 1.5)
			draw_line(q - Vector2(4, -4), q + Vector2(4, -4), Color(0.5, 0.6, 0.5), 1.5)
			continue
		var bad := fl & (WatchFeed.FL_DOWNED | WatchFeed.FL_PINNED | WatchFeed.FL_POD | WatchFeed.FL_FOOT)
		var col := (AMBER if int(_t * 4.0) % 2 == 0 else RED) if bad else GREEN
		var hd := float(p["hd"])
		var f := Vector2(-sin(hd), -cos(hd))
		var big := 1.5 if p["slot"] == follow else 1.0
		draw_colored_polygon(PackedVector2Array([q + f * 8 * big, q + f.orthogonal() * 4.5 * big - f * 4 * big, q - f.orthogonal() * 4.5 * big - f * 4 * big]), col)
		if p["slot"] == follow:
			draw_line(q, q + f * clampf(float(p["spd"]) * 0.25, 10.0, 40.0), Color(col, 0.6), 1.0)
			draw_arc(q, 13.0, 0, TAU, 20, Color(col, 0.7), 1.0)
		_text(q + Vector2(9, -6), _label(p["slot"]), fs - 4, col)
	draw_rect(r, GREEN_DIM, false, 1.5)


## Keep a polygon on the map (a formation half off it).
static func _clip_poly(pts: PackedVector2Array, r: Rect2) -> PackedVector2Array:
	var box := PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])
	var out := Geometry2D.intersect_polygons(pts, box)
	return out[0] if not out.is_empty() else PackedVector2Array()


func _edge_tick(r: Rect2, q: Vector2, col: Color) -> void:
	var c := r.get_center()
	var d := q - c
	if d.length() < 1.0:
		return
	var k := minf((r.size.x * 0.5 - 3.0) / maxf(absf(d.x), 0.01), (r.size.y * 0.5 - 3.0) / maxf(absf(d.y), 0.01))
	var e := c + d * k
	draw_line(e - d.normalized() * 6.0, e, col, 3.0)


func _label(slot: int) -> String:
	return String(_roster[slot][0]) if _roster.has(slot) else "0%d" % slot


func _pilot_cards(r: Rect2, fs: int, flick: float) -> float:
	_cards.clear()
	var pilots: Array = snap.get("pilots", [])
	var n := maxi(pilots.size(), 1)
	var ch := clampf((r.size.y * 0.58) / n, fs * 2.6, fs * 4.6)
	var y := r.position.y
	for p in pilots:
		var slot: int = p["slot"]
		var cr := Rect2(r.position.x, y, r.size.x, ch - 4)
		_cards.append([cr, slot])
		var sel: bool = slot == follow
		draw_rect(cr, Color(0.02, 0.1, 0.05) if sel else Color(0.01, 0.05, 0.02))
		draw_rect(cr, GREEN if sel else GREEN_DARK, false, 1.5 if sel else 1.0)
		var ps := cr.size.y - 8
		var pr := Rect2(cr.position + Vector2(4, 4), Vector2(ps, ps))
		var ro: Array = _roster.get(slot, ["0%d" % slot, "", "0%d" % slot, false])
		var tex := _face(String(ro[2]))
		var fl: int = p["fl"]
		var alive := bool(fl & WatchFeed.FL_ALIVE)
		if tex:
			var g := (0.75 + 0.25 * flick) if alive else 0.3
			draw_texture_rect(tex, pr, false, Color(0.55 * g, 1.0 * g, 0.65 * g))
		else:
			draw_rect(pr, GREEN_DARK)
			_text(pr.position + Vector2(4, ps * 0.6), String(ro[0]), fs, GREEN)
		for yy in range(int(pr.position.y), int(pr.end.y), 3):
			draw_line(Vector2(pr.position.x, yy), Vector2(pr.end.x, yy), Color(0, 0, 0, 0.18))
		draw_rect(pr, GREEN_DIM, false, 1.0)
		var tx := pr.end.x + 8
		var col := GREEN if alive else Color(0.5, 0.55, 0.5)
		_text(Vector2(tx, cr.position.y + fs + 2), "%s  %s" % [ro[0], ro[1]], fs - 1, AMBER if sel else col, cr.end.x - tx - 4)
		var state := "KIA"
		if alive:
			if fl & WatchFeed.FL_PINNED:
				state = "PINNED (%d clinging)" % p["latched"]
			elif fl & WatchFeed.FL_DOWNED:
				state = "DOWN"
			elif fl & WatchFeed.FL_POD:
				state = "EJECTED - POD"
			elif fl & WatchFeed.FL_FOOT:
				state = "ON FOOT"
			else:
				state = "%s %d km/h  AGL %d m" % ["NOE" if fl & WatchFeed.FL_NOE else "JUMP", roundi(float(p["spd"]) * 3.6), int(p["agl"])]
				if int(p["latched"]) > 0:
					state += "  BETA ON (%d)" % p["latched"]
		var bad := alive and state.begins_with("PINNED") or state == "DOWN" or state.begins_with("EJECT") or state == "ON FOOT" or state.contains("BETA ON")
		if ch >= fs * 3.4:
			_text(Vector2(tx, cr.position.y + fs * 2 + 6), state, fs - 3, AMBER if bad else col, cr.end.x - tx - 4)
			var hp := int(p["hp"])
			var bw := cr.end.x - tx - 70
			if bw > 30 and hp <= 100:
				var by := cr.end.y - 10
				draw_rect(Rect2(tx, by, bw, 5), GREEN_DARK)
				draw_rect(Rect2(tx, by, bw * hp / 100.0, 5), GREEN if hp > 50 else (AMBER if hp > 25 else RED))
			_text(Vector2(cr.end.x - 64, cr.end.y - 4), "K %d" % p["kills"], fs - 3, col)
		else:
			_text(Vector2(tx, cr.position.y + fs * 2 + 2), state + "   K %d" % p["kills"], fs - 4, AMBER if bad else col, cr.end.x - tx - 4)
		y += ch
	return y


func _datalink(r: Rect2, fs: int) -> void:
	draw_rect(r, Color(0.0, 0.04, 0.02))
	draw_rect(r, GREEN_DARK, false, 1.0)
	_text(r.position + Vector2(6, fs), "DATALINK  /  通信記録", fs - 2, GREEN_DIM)
	var lsz := fs - 3
	var eh := float(lsz + 12)
	_edit.position = Vector2(r.position.x + 4, r.end.y - eh - 4)
	_edit.size = Vector2(r.size.x - 8, eh)
	_edit.add_theme_font_size_override("font_size", lsz)
	var y: float = r.end.y - (eh + 10 if _edit.visible else 6)
	if _note_t > 0.0:
		_text(Vector2(r.position.x + 8, y - 2), _note, lsz, RED)
		y -= lsz + 4
	var w := r.size.x - 12
	# Newest at the bottom, scrolling up: walk back from the end until the box is full.
	for i in range(_log.size() - 1, -1, -1):
		var e: Array = _log[i]
		var body := String(e[3]).replace("\n", "  /  ")
		var h := _font.get_multiline_string_size(Lang.t(body), HORIZONTAL_ALIGNMENT_LEFT, w, lsz).y
		var top := y - h - lsz - 2
		if top < r.position.y + fs + 4:
			break
		_text(Vector2(r.position.x + 6, top + lsz), "[%02d:%02d] %s" % [int(e[0]) / 60, int(e[0]) % 60, e[1]], lsz, e[2])
		draw_multiline_string(_font, Vector2(r.position.x + 6, top + lsz * 2 + 2), Lang.t(body), HORIZONTAL_ALIGNMENT_LEFT, w, lsz, -1, Color(0.75, 1.0, 0.8))
		y = top - 4


## The terminal itself, standing in the hub beside the MISSION BOARD: a painted sprite in the
## lounge art's style (assets/lounge/mission_watch.png, GPT, styled on hub.png; cut out with
## tools/lounge_props/cut_prop.py) with its screens brought to life on top: while a sortie is out
## the big CRT's radar sweeps, the side screens flicker and the amber lamps blink; with none out
## the CRTs sit dim on standby with a blinking cursor.
class Console extends Node2D:
	const TEX := "res://assets/lounge/mission_watch.png"
	## A tall, narrow cabinet in the hub's wall nook west of the MISSION BOARD (GPT render styled on
	## the lounge's authority sheet and the hub around the board, cut 1:1 with cut_prop.py: one
	## texture px = one world px, the hub's own pixel density). The cable trails off its east side.
	const H := 134.0  # height in the world (feet at (0, 0)); the PEEPMASTER is 150, the jukebox 135
	const RADAR := Vector2(21, 35)  # texture px: the big CRT's radar centre, its radius, its screen
	const RADAR_R := 9.0
	const SCREENS := [Rect2(8, 25, 27, 21), Rect2(7, 55, 9, 8), Rect2(26, 55, 8, 8)]
	const LAMPS := [Vector2(21.5, 72.5), Vector2(24.5, 72.5), Vector2(28.5, 72.5), Vector2(32.5, 72.5)]  # the amber ones
	var _tex: Texture2D
	var _s := 1.0
	var _t := 0.0
	var _acc := 0.0
	var live := false

	func _ready() -> void:
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		_tex = load(TEX)
		_s = H / _tex.get_height()

	func _process(dt: float) -> void:
		_t += dt
		_acc += dt
		if _acc >= 0.05:  # (20 Hz is plenty for a little screen)
			_acc = 0.0
			live = not MissionWatch.sortie_keys().is_empty()
			queue_redraw()

	## Texture px -> local (feet at the origin).
	func _p(t: Vector2) -> Vector2:
		return Vector2(-_tex.get_width() * 0.5, -_tex.get_height()) * _s + t * _s

	func _r(t: Rect2) -> Rect2:
		return Rect2(_p(t.position), t.size * _s)

	func _draw() -> void:
		var w := _tex.get_width() * _s
		var body := 41.0 * _s  # the cabinet (the cable hangs off the east of the texture)
		draw_rect(Rect2(-w * 0.5 - 1, -4, body + 2, 5), Color(0, 0, 0, 0.16))  # contact shadow on the floor
		draw_rect(Rect2(-w * 0.5 + 1, -2, body - 2, 2), Color(0.06, 0.07, 0.1, 0.5))
		draw_texture_rect(_tex, Rect2(-w * 0.5, -H, w, H), false)
		var scr := Color(0.35, 1.0, 0.5)
		var flick := 0.04 * sin(_t * 23.0) + 0.03 * sin(_t * 7.3)  # CRT shimmer
		if live:
			for r in SCREENS:
				draw_rect(_r(r), Color(scr, 0.07 + flick))
			var c := _p(RADAR)
			var rr := RADAR_R * _s
			var a := _t * 2.4
			for k in 6:  # the sweep and its fading wake
				var b := a - k * 0.12
				draw_line(c, c + Vector2(cos(b), sin(b)) * rr, Color(scr, 0.75 - k * 0.12), 1.0)
			var blip := fmod(_t, 2.6) < 1.3
			if blip:
				draw_rect(Rect2(c + Vector2(4, -3) * _s, Vector2(1.5, 1.5)), Color(1.0, 0.7, 0.25))
			for i in 2:  # side screens: a line of text scrolling in
				var sr := _r(SCREENS[i + 1])
				var y := sr.position.y + fmod(_t * 6.0 + i * 5.0, sr.size.y - 3) + 1.0
				draw_rect(Rect2(sr.position.x + 1, y, (sr.size.x - 2) * (0.4 + 0.5 * fmod(_t * 1.7 + i, 1.0)), 1.0), Color(scr, 0.6))
			var on := int(_t * 2.0) % 2 == 0
			for i in LAMPS.size():
				if (i % 2 == 0) == on:
					draw_rect(Rect2(_p(LAMPS[i]) - Vector2(1, 0.5), Vector2(2, 1.5)), Color(1.0, 0.8, 0.3, 0.9))
		else:
			for r in SCREENS:
				draw_rect(_r(r), Color(0.0, 0.05, 0.02, 0.55 - flick))
			if int(_t * 1.6) % 2 == 0:  # the standby cursor
				var c := _p(RADAR)
				draw_rect(Rect2(c + Vector2(-4, -0.5), Vector2(8, 1.0)), Color(scr, 0.55))
			for i in LAMPS.size():  # amber lamps out
				draw_rect(Rect2(_p(LAMPS[i]) - Vector2(1, 0.5), Vector2(2, 1.5)), Color(0.25, 0.18, 0.08, 0.85))
