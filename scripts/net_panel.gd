class_name NetPanel
extends CanvasLayer
## The MULTIPLAYER panel: who's connected and how good each link is. F2 anywhere online (the lounge or
## a sortie), or MULTIPLAYER in the Esc menu. Never blocks: in a sortie you fly on with it up.
##
## Shows: our role (HOST / CLIENT), the server (the DuckDNS name or the host name a client joined by;
## never an address, a token or a password), the game version and NET_PROTOCOL, then one row per
## human in the lobby: slot, callsign, class, ping to the host (ms, smoothed: Net.ping_ms), loss %, a
## quality pip, and where they are (LOUNGE / IN SORTIE; in my own sortie FLYING / KIA / RELIEVED / LEFT).
## Then our own bandwidth up / down (ENet's wire bytes: Net.wire_totals). The host measures every
## client itself; a client measures its own link and learns the others' from the host (Net._link_q,
## 1 Hz, NET_PROTOCOL 35).
##
## KICK (the host only, on every other pilot's row): press it, then SURE? within KICK_SURE seconds: Net.kick. In a sortie the
## mouse is the machine's, so the button shows only with the Esc menu open (Esc > MULTIPLAYER); the foot of the panel says so.
##
## Cost: a Timer refreshes it 3 times a second, only while it's open; nothing at all while closed.
##
## TEST: --netpanel-test: in the lounge (once online with another pilot in) and in a sortie (5 s in) it
## opens the panel and prints "NETPANEL <scene> <role> ..." rows every second; after 4 refreshes with
## every other pilot's ping measured: "NETPANEL TEST <scene> <role>: PASS" (it stays open, logging every
## 2 s, so a co-op test sees the statuses change).

const CYAN := Color(0.45, 0.85, 1.0)
const AMBER := Color(1.0, 0.68, 0.2)
const RED := Color(1.0, 0.42, 0.32)
const GREEN := Color(0.45, 0.95, 0.5)
const DIM := Color(0.62, 0.8, 0.9)
const GOOD_MS := 80  # green below this ...
const FAIR_MS := 160  # ... amber below this, red above (or loss over 5%: red; over 1.5%: amber)
const COLS := ["", "SLOT", "CALLSIGN", "CLASS", "PING", "LOSS", "STATUS", ""]  # (the last: KICK)
const KICK_SURE := 4.0

var host: Node  # main.gd or lounge.gd
var mission := true
var _root: PanelContainer
var _head: Label
var _sub: Label
var _grid: GridContainer
var _bw: Label
var _foot: Label
var _sure_peer := 0  # KICK pressed once on this peer ...
var _sure_until := 0  # ... and good until this tick (ms)
var _timer: Timer
var _rows: Array = []  # [pip ColorRect, labels ...] per row
var _last_wire := Vector2.ZERO
var _last_us := 0
var _up := 0.0
var _down := 0.0
var _test := false
var _test_n := 0
var _test_done := false


func setup(h: Node, is_mission: bool) -> void:
	host = h
	mission = is_mission


func _ready() -> void:
	layer = 91
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.01, 0.03, 0.05, 0.9)
	sb.border_color = Color(CYAN, 0.5)
	sb.set_border_width_all(1)
	sb.border_width_left = 3
	sb.set_content_margin_all(14)
	_root.add_theme_stylebox_override("panel", sb)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	_root.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_root.grow_vertical = Control.GROW_DIRECTION_BOTH
	_root.offset_right = -24
	_root.visible = false
	add_child(_root)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 5)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(col)
	_head = _label("// MULTIPLAYER", 15, AMBER)
	col.add_child(_head)
	_sub = _label("", 13, DIM)
	col.add_child(_sub)
	var rule := ColorRect.new()
	rule.color = Color(CYAN, 0.45)
	rule.custom_minimum_size = Vector2(0, 1)
	col.add_child(rule)
	_grid = GridContainer.new()
	_grid.columns = COLS.size()
	_grid.add_theme_constant_override("h_separation", 14)
	_grid.add_theme_constant_override("v_separation", 3)
	col.add_child(_grid)
	for c in COLS:
		_grid.add_child(_label(c, 12, Color(DIM, 0.7)))
	var rule2 := rule.duplicate()
	col.add_child(rule2)
	_bw = _label("", 13, DIM)
	col.add_child(_bw)
	_foot = _label("", 12, Color(DIM, 0.6))
	col.add_child(_foot)
	_timer = Timer.new()
	_timer.wait_time = 0.33
	_timer.timeout.connect(_refresh)
	add_child(_timer)
	_test = "--netpanel-test" in OS.get_cmdline_user_args()
	if _test:
		_test_wait.call_deferred()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--kick-test=") and not get_tree().root.has_node("KickTest"):
			var t: Node = load("res://scripts/kick_test.gd").new()  # (tools/kick_test.sh)
			t.name = "KickTest"
			t.set("mode", a.substr(12))
			get_tree().root.add_child.call_deferred(t)


func is_open() -> bool:
	return _root.visible


func toggle() -> void:
	if _root.visible:
		close()
	else:
		open()


func open() -> bool:
	if not Net.online():
		LogBatch.out("NETPANEL refused: not online")
		if mission and host and host.get("hud"):
			host.hud.toast("MULTIPLAYER ONLY", 1.5)
		return false
	_root.visible = true
	_sure_peer = 0
	_last_wire = Net.wire_totals()
	_last_us = Time.get_ticks_usec()
	_up = 0.0
	_down = 0.0
	_timer.start()
	_refresh()
	LogBatch.out("NETPANEL open (%s, %s)" % ["sortie" if mission else "lounge", Net.role])
	return true


func close() -> void:
	if not _root.visible:
		return
	_root.visible = false
	_timer.stop()
	LogBatch.out("NETPANEL closed")


# --- the rows ---

func _refresh() -> void:
	if not Net.online():
		close()
		return
	var me := Net.lobby_slot()
	var server := ""
	if Net.role == "host":
		var dom := Hosting.duck_domain()
		server = "%s  :%d" % [(dom + ".duckdns.org") if dom != "" else "THIS PC", Net.port]
	else:
		server = "%s  :%d" % [Net.server_label.to_upper() if Net.server_label != "" else "DIRECT ADDRESS", Net.port]
	_head.text = "// MULTIPLAYER  -  %s" % Net.role.to_upper()
	_sub.text = "SERVER %s\nBUILD %s  -  NET PROTOCOL %d" % [server, Version.number(), Net.NET_PROTOCOL]
	var pilots := Net.lobby_pilots()
	var slots: Array = pilots.keys()
	slots.sort()
	slots = Net.seat_order(slots)  # (the host first, 04 or 01, then the slots humans fill in turn: list items 26 / 27)
	while _rows.size() < slots.size():
		var row := []
		var pip := ColorRect.new()
		pip.custom_minimum_size = Vector2(10, 10)
		pip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_grid.add_child(pip)
		row.append(pip)
		for i in COLS.size() - 2:
			var l := _label("", 14, DIM)
			_grid.add_child(l)
			row.append(l)
		var kb := _kick_button()
		kb.pressed.connect(_kick_pressed.bind(kb))
		_grid.add_child(kb)
		row.append(kb)
		_rows.append(row)
	var can_kick := Net.role == "host" and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED
	_foot.text = "F2 / Esc  close" + ("      To remove a pilot: Esc > MULTIPLAYER" if Net.role == "host" and not can_kick and slots.size() > 1 else "")
	if Time.get_ticks_msec() > _sure_until:
		_sure_peer = 0
	for i in _rows.size():
		var row: Array = _rows[i]
		for c in row:
			(c as Control).visible = i < slots.size()
		if i >= slots.size():
			continue
		var s: int = slots[i]
		var d: Dictionary = pilots[s]
		var cs := String(d.get("cs", ""))
		var who := cs if cs != "" else String(d.get("name", "?"))
		var cls := PilotRanks.player_class() if s == me else String(Net.classes.get(s, ""))
		var link := Net.link_of(s)
		var ms: int = link[0]
		var loss: float = link[1]
		var is_host := int(d.get("peer", 0)) == 1
		var q := _quality(ms, loss) if not is_host else GREEN
		(row[0] as ColorRect).color = q if (ms >= 0 or is_host) else Color(DIM, 0.3)
		var st := _status(s)
		var texts := ["%02d" % s, who.substr(0, 14) + ("  (YOU)" if s == me else ""), PilotRanks.short(cls) if cls != "" else "-",
			"HOST" if is_host else ("%d ms" % ms if ms >= 0 else "..."), "-" if is_host else "%.1f%%" % loss, st]
		for k in texts.size():
			(row[k + 1] as Label).text = texts[k]
		(row[4] as Label).add_theme_color_override("font_color", q if not is_host and ms >= 0 else DIM)
		(row[6] as Label).add_theme_color_override("font_color", RED if st in ["KIA", "RELIEVED", "LEFT"] else (CYAN if st == "FLYING" else DIM))
		var b: Button = row[7]
		var kick := can_kick and s != me and not is_host
		b.disabled = not kick  # (never hidden: the grid counts its cells)
		b.text = "" if not kick else ("SURE?" if _sure_peer == int(d.get("peer", 0)) else "KICK")
		b.custom_minimum_size.x = 58.0 if kick else 0.0  # (KICK and SURE? the same width: the panel stays put under the mouse)
		b.set_meta("slot", s if kick else 0)
		b.set_meta("peer", int(d.get("peer", 0)))
	var w := Net.wire_totals()
	var now := Time.get_ticks_usec()
	var dt := maxf((now - _last_us) / 1000000.0, 0.05)
	_up = lerpf(_up, (w.x - _last_wire.x) / dt / 1024.0, 0.5)
	_down = lerpf(_down, (w.y - _last_wire.y) / dt / 1024.0, 0.5)
	_last_wire = w
	_last_us = now
	_bw.text = "YOU  UP %.1f kB/s   DOWN %.1f kB/s" % [_up, _down]
	if _test:
		_test_log(slots, pilots)


## KICK, then SURE?. The peer is checked again, not just the row: someone leaving moves the rows up under the mouse.
func _kick_pressed(b: Button) -> void:
	var s := int(b.get_meta("slot", 0))
	var peer := int(b.get_meta("peer", 0))
	if s <= 0 or peer <= 1 or int((Net.lobby_pilots().get(s, {}) as Dictionary).get("peer", 0)) != peer:
		return
	if _sure_peer != peer or Time.get_ticks_msec() > _sure_until:
		_sure_peer = peer
		_sure_until = Time.get_ticks_msec() + int(KICK_SURE * 1000.0)
	else:
		_sure_peer = 0
		Net.kick(s)
	_refresh()


func _kick_button() -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_override("font", Game.font)
	b.add_theme_font_size_override("font_size", 13)
	for c in ["font_color", "font_hover_color", "font_pressed_color"]:
		b.add_theme_color_override(c, RED)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(RED, 0.1)
	sb.border_color = Color(RED, 0.55)
	sb.set_border_width_all(1)
	sb.content_margin_left = 8
	sb.content_margin_right = 8
	var lit := sb.duplicate()
	lit.bg_color = Color(RED, 0.28)
	b.add_theme_stylebox_override("normal", sb)
	b.add_theme_stylebox_override("hover", lit)
	b.add_theme_stylebox_override("pressed", lit)
	b.add_theme_stylebox_override("disabled", StyleBoxEmpty.new())
	return b


static func _quality(ms: int, loss: float) -> Color:
	if ms < 0:
		return DIM
	if ms >= FAIR_MS or loss > 5.0:
		return RED
	if ms >= GOOD_MS or loss > 1.5:
		return AMBER
	return GREEN


## Where a lobby pilot is: in my sortie, their machine's state; else the lounge or out on another sortie.
func _status(s: int) -> String:
	var me := Net.lobby_slot()
	if mission and host and Net.roster.has(s):
		if s == me:
			var p = host.get("player")
			if p == null or p.alive:
				return "FLYING"
			return "RELIEVED" if String(p.cause) == Misconduct.CAUSE else "KIA"
		var r = (host.remotes as Dictionary).get(s)
		if r == null:
			return "FLYING"
		if not r.visible:
			return "LEFT"
		if not r.alive:
			return "RELIEVED" if String(r.cause) == Misconduct.CAUSE else "KIA"
		return "FLYING"
	for k in Net.sorties:
		if s in (Net.sorties[k].get("slots", []) as Array):
			return "IN SORTIE"
	return "LOUNGE"


func _label(t: String, size: int, col: Color) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_override("font", Game.font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


# --- test (--netpanel-test) ---

func _test_wait() -> void:
	var t := 0.0
	var start := 5.0 if mission else 0.0
	while is_inside_tree():
		await get_tree().create_timer(1.0, true, false, true).timeout
		t += 1.0
		if t >= start and Net.online() and Net.lobby_pilots().size() >= 2:
			break
		if t > 60.0:
			LogBatch.out("NETPANEL TEST %s %s: FAIL (never online with another pilot)" % [_scene(), Net.role])
			return
	if is_inside_tree() and not is_open():
		open()


func _scene() -> String:
	return "sortie" if mission else "lounge"


func _test_log(slots: Array, pilots: Dictionary) -> void:
	_test_n += 1
	if _test_n % (3 if _test_n <= 12 else 6) != 0:
		return  # (every ~1 s for the first 4, then every ~2 s)
	var parts := []
	var measured := true
	for s in slots:
		var link := Net.link_of(s)
		var is_host := int(pilots[s].get("peer", 0)) == 1
		if not is_host and int(link[0]) < 0:
			measured = false
		parts.append("%02d %s %s ping=%s loss=%.1f %s" % [s, String(pilots[s].get("cs", pilots[s].get("name", "?"))),
			String(Net.classes.get(s, "")) if s != Net.lobby_slot() else PilotRanks.player_class(),
			"host" if is_host else str(link[0]), float(link[1]), _status(s)])
	LogBatch.out("NETPANEL %s %s | %s | %s | %s" % [_scene(), Net.role, _sub.text.replace("\n", " / "), " ; ".join(parts), _bw.text])
	if not _test_done and _test_n >= 12:
		_test_done = true
		var ok := measured and slots.size() >= 2
		LogBatch.out("NETPANEL TEST %s %s: %s (rows %d, every ping measured %s)" % [_scene(), Net.role, "PASS" if ok else "FAIL", slots.size(), measured])
