class_name Comms
extends Control
## The cockpit's text comms: pilots typing to each other over the data link (what's left when
## voice comms are jammed or out). Enter opens the line, Enter sends, Esc cancels. Messages
## print teletype-style in a small terminal at the bottom left and fade after a while.

const KEEP := 10
const SEAT_KEEP := 6  # the LORE layout from the seat: the newest rows only (they're over the view there, not under it)
const SHOW_FOR := 14.0
const TYPE_CPS := 70.0
const GREEN := Color(0.45, 1.0, 0.6)
const DIM := Color(0.3, 0.6, 0.4)
const RADIO_COL := Color(0.55, 0.85, 1.0)  # radio subtitles, vs GREEN typed chat
const BASE_COL := Color(1.0, 0.75, 0.3)  # the base typing in from the lounge's MISSION WATCH terminal

var player  # PilotMech: its controls are held while the pilot types
var hud  # Hud: pilot names
var typing := false
var _log: Array = []  # [time, prefix, text, shown chars]
var _t := 0.0
var _edit: LineEdit
var _under := false  # the F1 card is up over the log (a line being typed still shows)
var _font := Game.own_font()  # (its own shaped-text cache: Game.own_font)


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_edit = LineEdit.new()
	_edit.max_length = 140
	_edit.visible = false
	_edit.add_theme_font_override("font", Game.font)
	_edit.add_theme_font_size_override("font_size", 15)
	_edit.add_theme_color_override("font_color", GREEN)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.0, 0.06, 0.03, 0.85)
	sb.border_color = GREEN * Color(1, 1, 1, 0.6)
	sb.set_border_width_all(1)
	sb.set_content_margin_all(4)
	_edit.add_theme_stylebox_override("normal", sb)
	_edit.add_theme_stylebox_override("focus", sb)
	_edit.placeholder_text = "TX>  type to the wing ... (Enter send, Esc cancel)"
	_edit.text_submitted.connect(_send)
	_edit.gui_input.connect(func(e):
		if e is InputEventKey and e.pressed and e.keycode == KEY_ESCAPE:
			close()
			accept_event())
	add_child(_edit)
	Net.chat.connect(_on_chat)
	Net.watch_text.connect(_on_watch_text)
	if "--chattest" in OS.get_cmdline_user_args():  # test: a few lines over the datalink, and the open input line
		for i in 3:
			get_tree().create_timer(1.0 + i * 0.8).timeout.connect(Net.send_chat.bind(["Radio's jammed. Going to text.", "Copy. Laser-class at the herd's centre.", "Four, on your wing. Cannons up."][i]))
		get_tree().create_timer(3.6).timeout.connect(func(): open(); _edit.text = "lol cofefe after this"; queue_redraw())
	for a in OS.get_cmdline_user_args():  # the MISSION WATCH test's pilot: two lines to the base, a shot of the base's reply
		if a.begins_with("--lounge-test-sortie=clientw:") or a.begins_with("--lounge-test-sortie=hostv:"):
			_shot_dir = a.substr(a.find(":") + 1)
			for i in 2:
				get_tree().create_timer(10.0 + i * 6.0).timeout.connect(Net.send_chat.bind(["Base, Four. Contact soon, going NOE.", "Four: herd in sight. Engaging."][i]))


var _shot_dir := ""


func open() -> void:
	if typing or player == null:
		return  # (dead or alive: the datalink outlives the machine, players 2026-12-14 "can't type when dead")
	typing = true
	player.type_hold += 1  # the machine holds its course while the pilot types
	_edit.text = ""
	_edit.visible = true
	_edit.grab_focus()


func close() -> void:
	if not typing:
		return
	typing = false
	_edit.release_focus()
	_edit.visible = false
	if player:
		player.type_hold = maxi(player.type_hold - 1, 0)


func _send(text: String) -> void:
	# The flight lead's orders as commands: /hold, /free (WEAPONS HOLD / FREE, WeaponsOrder).
	var cmd := text.strip_edges().to_lower()
	if cmd in ["/hold", "/weapons hold", "/free", "/weapons free"]:
		WeaponsOrder.player_order(cmd.ends_with("hold"))
		close()
		return
	Net.send_chat(text)
	close()


func _on_chat(slot: int, text: String) -> void:
	var who: String = hud._pilot_name(slot) if hud else "0%d" % slot
	if _narrow():
		_wrapped("0%d %s>" % [slot, who], text, GREEN)
	else:
		_log.append([_t, "0%d %s>" % [slot, who], text, 0.0])
	while _log.size() > KEEP:
		_log.pop_front()
	queue_redraw()


## The base, from the lounge's MISSION WATCH terminal (Net._relay_base): "[BASE] SAKURA> good luck".
func _on_watch_text(_slot: int, kind: String, text: String) -> void:
	if kind != "base":
		return
	var parts := text.split("\n", true, 1)
	if parts.size() < 2:
		return
	if _narrow():
		_wrapped("[BASE] %s>" % parts[0], Net.clean_chat(parts[1]), BASE_COL)
	else:
		_log.append([_t, "[BASE] %s>" % parts[0], Net.clean_chat(parts[1]), 0.0, BASE_COL])
	if "--watchstats" in OS.get_cmdline_user_args():
		LogBatch.out("COMMS base chat: [BASE] %s> %s" % [parts[0], parts[1]])
	if _shot_dir != "":
		get_tree().create_timer(1.5).timeout.connect(func():
			if DisplayServer.get_name() != "headless":  # (nothing is drawn headless)
				get_viewport().get_texture().get_image().save_png(_shot_dir + "/cockpit_base_chat.png")
			LogBatch.out("shot cockpit_base_chat"))
	while _log.size() > KEEP:
		_log.pop_front()
	queue_redraw()


## A radio transmission's subtitle, logged so the pilot can catch up on what was said when it
## all gets too loud (the radio pane only ever shows one line). Bilingual text is joined on one line.
func add_radio(speaker: String, text: String) -> void:
	var sp: Dictionary = Radio.speaker_info(speaker)
	var who := String(sp.get("name", speaker))
	if who != speaker and not sp.get("solo", false) and speaker.is_valid_int():  # "03 HAYABUSA"; story cast ids stay hidden
		who = "%s %s" % [speaker, who]
	_wrapped("[%s]" % Lang.who(who), Lang.t(text).replace("\n", "  /  "), RADIO_COL)
	while _log.size() > KEEP:
		_log.pop_front()
	queue_redraw()


## A radio line's rows taken off the log again (OpRespawn: "signal lost" about a pilot who's back).
func drop_radio(text: String) -> void:
	var said := Lang.t(text).replace("\n", "  /  ")
	_log = _log.filter(func(e: Array) -> bool: return e.size() < 5 or e[4] != RADIO_COL or not said.contains(String(e[2])))
	queue_redraw()


## A line word-wrapped to the log's width: continuation rows carry an indent instead of the name.
func _wrapped(prefix: String, text: String, col: Color) -> void:
	var max_w := _width(_narrow()) - 8.0
	var row := ""
	for word in Lang.pieces(text, false):
		var next := row + word if row != "" else word.trim_prefix(" ")
		if row != "" and _font.get_string_size(prefix + " " + next, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x > max_w:
			_log.append([_t, prefix, row, 0.0, col])
			prefix = "   "
			row = word.trim_prefix(" ")
		else:
			row = next
	if row != "":
		_log.append([_t, prefix, row, 0.0, col])


func _process(dt: float) -> void:
	_t += dt
	var vs := get_viewport_rect().size
	if size != vs:
		size = vs  # parented to a CanvasLayer: anchors don't fill it, so follow the viewport
	var dirty := typing
	for e in _log:
		var full := float(String(e[1]).length() + String(e[2]).length() + 1)
		if float(e[3]) < full:
			e[3] = minf(float(e[3]) + dt * TYPE_CPS, full)
			dirty = true
	while not _log.is_empty() and _t - float(_log[0][0]) > SHOW_FOR:
		_log.pop_front()
		dirty = true
	var under: bool = hud != null and hud.card != null and hud.card.up
	if under != _under:
		_under = under
		dirty = true
	if dirty or (not _log.is_empty() and fmod(_t, 0.5) < dt):
		queue_redraw()


func _seat() -> bool:
	return hud != null and hud.lore


## The seat's narrower log is a view change away: the rows are wrapped for it in third person too.
func _narrow() -> bool:
	return hud != null and (hud.lore or hud._seat_lore())


## The log's width; with the LORE layout from the seat it stops short of the AIRSPEED tape and its box.
func _width(narrow: bool) -> float:
	var sw := get_viewport_rect().size.x
	var w := minf(560.0, sw * 0.45)
	return minf(w, sw * 0.5 - HudLore.tape_dx(sw) - 185.0) if narrow else w


func _draw() -> void:
	var h := size.y
	var x := 30.0
	var w := _width(_seat())
	var line_h := 19.0
	var base_y := h - 64.0  # bottom left, under the gauges and the X chip
	if _seat():
		base_y = HudLore.panel_rect(size.x, h, 0, 1).position.y - 40.0  # (over the weapon rows, room for the typed line between)
	_edit.position = Vector2(x, base_y + 6.0)
	_edit.size = Vector2(w, 28.0)
	if SimBout.live != null and not typing:
		return  # (the simulator: the radio box up top has it, not twice)
	if ((_log.is_empty() or _under) and not typing) or (hud != null and not hud.results.is_empty()):
		return  # (nothing to show, or the debrief's table or the F1 card has the screen)
	# The portrait already carries the radio subtitles. Retain them in expanded history.
	var lines := _log
	if _seat() and not typing:
		lines = _log.filter(func(row: Array) -> bool: return row.size() < 5 or row[4] != RADIO_COL)
		if lines.is_empty():
			return
	var keep := SEAT_KEEP if typing else 2
	var skip := maxi(lines.size() - keep, 0) if _seat() else 0
	var n := lines.size() - skip
	var top := base_y - n * line_h - 8.0
	if n == 0:
		return  # (typing, nothing said yet)
	draw_rect(Rect2(x - 6, top, w + 12, n * line_h + 12), Color(0.0, 0.05, 0.03, 0.55))
	draw_string(_font, Vector2(x, top - 4), Lang.t("DATALINK  データリンク"), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, DIM)
	for i in n:
		var e: Array = lines[i + skip]
		var age := _t - float(e[0])
		var fade := clampf((SHOW_FOR - age) / 3.0, 0.0, 1.0)
		var full := String(e[1]) + " " + String(e[2])
		var shown := full.substr(0, int(e[3]))
		var cursor := "_" if int(e[3]) < full.length() or (i == n - 1 and fmod(_t, 0.8) < 0.4 and age < 3.0) else ""
		var col: Color = e[4] if e.size() > 4 else GREEN
		draw_string(_font, Vector2(x, top + 18 + i * line_h), shown + cursor, HORIZONTAL_ALIGNMENT_LEFT, w, 15, Color(col, fade))
