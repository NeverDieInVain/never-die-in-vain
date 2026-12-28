class_name Rejoin
extends PanelContainer
## GETTING BACK IN AFTER A LOST CONNECTION (0.7.11; a player's 8-pilot game: five guests lost the host in the same second and
## none could get back). When a guest's host goes silent (Net._note_lost: not a kick, a refusal or a goodbye), the menu opens
## with this panel: it asks where the host is, waits while they're out on the sortie, and joins once they're in the lobby,
## through the JOIN panel's own code (a hidden ServerBrowser). It never joins a running sortie.
##
##   * joined by an address (saved, LAN, direct): asks the host's status port every ADDRESS_EVERY. A host whose status port
##     says nothing (only the game's port forwarded) is tried with an ordinary join every TRY_EVERY; its game answers itself.
##   * joined from the public list: asks the list every LIST_EVERY, by the game's sid. Only once the list says LOUNGE does it
##     ask where the host is, knock, or go by the relay, and the relay at most RELAY_GOES times, with the key it already has.
##   * the waits are random within their range: seven guests lost in one second don't come back in one second.
##
## It ends with: in; CANCEL; the player hosting, joining or leaving the menu (Menu.drop_rejoin; the panel goes with the scene);
## a refusal other than "on a sortie" / "full"; the game gone from the list for GONE_AFTER; no answer for SILENT_AFTER; LIMIT.
## What it needs is in memory only (Net.rejoin), and gone with it.
##
## Tests (tools/rejoin_test.sh): --rejoin-pace=F multiplies every time here.

const LIMIT := 45.0 * 60.0  # s: the longest operations are planned at 25-35 minutes, plus the flight in and the debrief
const LIST_EVERY := [15.0, 25.0]
const ADDRESS_EVERY := [8.0, 14.0]
const TRY_EVERY := [35.0, 55.0]
const FIRST := [6.0, 18.0]  # (the host's end may take as long again to notice we've gone)
const GONE_AFTER := 180.0  # s off the list: it forgets a game when it restarts, till the host's next minute
const SILENT_AFTER := 600.0  # s with no answer at all from an address
const RELAY_GOES := 2
const TRIES := 8  # joins that failed with the host in the lobby
const CYAN := Color(0.45, 0.85, 1.0)
const AMBER := Color(1.0, 0.68, 0.2)
const DIM := Color(0.62, 0.8, 0.9)

var trying := false  # a join is under way: what comes of it is ours, not the menu's
var over := false
var asks := 0  # (tests)
var tries := 0
var _menu: Node
var _way := {}
var _b: ServerBrowser
var _t := 0.0
var _good := 0.0  # _t when the host's game was last heard of
var _result := ""  # of the join under way: "in", "failed", or the host's refusal
var _pace := 1.0
var _title: Label
var _what: Label
var _say_l: Label
var _time: Label
var _btn: Button


func start(menu: Node, way: Dictionary) -> void:
	_menu = menu
	_way = way
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--rejoin-pace="):
			_pace = float(a.substr(14))


func _ready() -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.01, 0.03, 0.05, 0.88)
	sb.border_color = Color(AMBER, 0.6)
	sb.set_border_width_all(1)
	sb.border_width_left = 3
	sb.set_content_margin_all(14)
	add_theme_stylebox_override("panel", sb)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 7)
	add_child(v)
	_title = _label("CONNECTION LOST", 18, AMBER)
	_what = _label("The game will put you back in %s's wing once they're in the lobby." % _way["name"], 15, DIM)
	_say_l = _label("Finding out where they are ...", 15, CYAN)
	_time = _label("", 13, Color(DIM, 0.7))
	_btn = _menu._button("CANCEL", _menu.drop_rejoin)
	for c in [_title, _what, _say_l, _time, _btn]:
		v.add_child(c)
	_b = ServerBrowser.new()
	add_child(_b)
	_b.top_level = true  # (never shown; and not laid out in the panel)
	_b.open_background()
	_b.join_requested.connect(_connect_to)
	Net.rejected.connect(func(msg: String): _came(msg))
	Net.connection_failed.connect(func(): _came("failed"))
	Net.roster_changed.connect(func():
		if Net.role == "client" and Net._seated:
			_came("in"))
	LogBatch.out("REJOIN waiting for the host (%s)" % ("public list" if _way["sid"] != "" else "address"))
	_run()


func place(size_: Vector2, k: float) -> void:
	UiFrame.sharp(self, k)
	custom_minimum_size.x = 400.0
	reset_size()
	position = Vector2(28.0 * k, size_.y * 0.44)


func _label(t: String, size_: int, col: Color) -> Label:
	var l: Label = _menu._label(t, size_, col)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 370.0
	return l


## Off, without a word: CANCEL, or the player has begun something else.
func stop() -> void:
	if not over:
		LogBatch.out("REJOIN stopped by the player")
	over = true
	if trying and Net.role == "client":
		Net.leave()
	trying = false
	queue_free()


## Off, saying why.
func _end(why: String) -> void:
	LogBatch.out("REJOIN given up: " + why)
	over = true
	_title.text = "NOT REJOINING"
	_what.text = why
	_say_l.visible = false
	_time.visible = false
	_btn.text = "CLOSE"
	reset_size.call_deferred()
	_way = {}


func _process(dt: float) -> void:
	if over:
		return
	_t += dt
	_time.text = "Waited %d min. Stops after %d min." % [int(_t / 60.0), int(LIMIT / 60.0)]
	if _menu._leaving and _result != "in":
		_menu.drop_rejoin()
	elif _menu.browser and _menu.browser._knocking:  # (JOIN on another game)
		_menu.drop_rejoin()


func _wait(range_: Array) -> void:
	await get_tree().create_timer(randf_range(range_[0], range_[1]) * _pace).timeout


## Until cond, or s seconds -> cond.
func _until(cond: Callable, s: float) -> bool:
	var end := Time.get_ticks_msec() + int(s * 1000.0)
	while not cond.call() and Time.get_ticks_msec() < end and not over:
		await get_tree().process_frame
	return cond.call()


func _run() -> void:
	await _wait(FIRST)
	while not over:
		var e := await _where()
		if over:
			return
		var ph := String(e.get("at", ""))
		if ph != "gone" and ph != "silent" and ph != "nolist":
			_good = _t
		if asks == 1 or _say_l.get_meta("ph", "") != ph:
			LogBatch.out("REJOIN the host: " + ph)
		_say_l.set_meta("ph", ph)
		var next := LIST_EVERY if _way["sid"] != "" else ADDRESS_EVERY
		match ph:
			"sortie":
				_say("They're still out on the sortie. You can't rejoin until they're back.")
			"full":
				_say("They're in the lobby, but the wing is full. Still trying.")
			"nolist":
				_say("Can't reach the server list. Check your internet connection. Still trying.")
			"gone":
				_say("Their game isn't on the server list just now. Still trying.")
				if _t - _good > GONE_AFTER * _pace:
					_end("%s isn't hosting any more." % _way["name"])
			"silent":
				_say("No answer from their game yet. Still trying.")
				if _t - _good > SILENT_AFTER * _pace:
					_end("%s's game doesn't answer." % _way["name"])
				else:
					await _try(e)  # (its status port may be shut: the game's own then says)
					next = TRY_EVERY
			_:
				_say("They're in the lobby. Joining ...")
				tries += 1
				await _try(e)
				next = TRY_EVERY
		if over or _result == "in":
			return
		if _t > LIMIT * _pace:
			_end("%s wasn't back in the lobby within %d minutes." % [_way["name"], int(LIMIT / 60.0)])
		elif tries >= TRIES or (_b.relay_goes >= RELAY_GOES and ph == "lounge"):
			_end("Couldn't get back into %s's game. JOIN WING may still work." % _way["name"])
		else:
			await _wait(next)


func _say(t: String) -> void:
	_say_l.text = t


## Asks -> the entry to join by, "at": sortie | full | lounge, or silent (an address), gone / nolist (the public list).
func _where() -> Dictionary:
	asks += 1
	if _way["host"] != "":
		var e := _b._entry(_way["name"], _way["host"], _way["port"], _way["src"])
		_b.entries = [e]
		_b._query(e)
		await _until(func(): return not e["state"] in ["resolving", "querying"], 10.0)
		if e["state"] == "online":
			e["at"] = _at(e["info"])
			return e
		if _way["sid"] == "":
			e["at"] = "silent"
			e["state"] = "offline"
			return e
	_b.entries = []
	_b._public_tries = 0
	_b._public_hops = 0
	_b._fetch_public()
	await _until(func(): return _b.listed != 0, 40.0)
	if _b.listed != 1:
		return {"at": "nolist"}
	for e in _b.entries:
		if e["sid"] == _way["sid"]:
			e["at"] = _at(e["st"]) if not e["st"].is_empty() else "lounge"
			return e
	return {"at": "gone"}


static func _at(i: Dictionary) -> String:
	if i["ph"] == "sortie":
		return "sortie"
	return "full" if int(i["c"]) >= int(i["m"]) else "lounge"


## One join, by the JOIN panel's code.
func _try(e: Dictionary) -> void:
	_result = ""
	trying = true
	_b.test_join(e, _way["pw"])
	await _until(func(): return _result != "" or _b.turned_back != "", 90.0)
	if over or _result == "in":
		return  # (the menu walks into the lobby: Menu._refresh)
	trying = false
	if Net.role == "client":
		Net.leave()
	var no := _result if _b.turned_back == "" else _b.turned_back
	if _b.turned_back == "":
		if no.begins_with(Net.WING_FULL):
			_say("They're in the lobby, but the wing is full. Still trying.")
			_free_go()
		elif no == Net.OUT_ON_SORTIE:
			_say("They're still out on the sortie. You can't rejoin until they're back.")
			_good = _t
			_free_go()
		elif no != "failed" and no != "":
			_end(no)  # (the host's own words: kicked, wrong password, version, mods)
			return
	elif no == "mods" or no == "limit":
		_end(_b.status.text)
		return
	elif no == "sortie":
		_say("They're still out on the sortie. You can't rejoin until they're back.")
		_free_go()
	elif e["at"] == "lounge":
		_say("They're in the lobby, but the connection didn't open. Still trying.")
	LogBatch.out("REJOIN not in yet (%s)" % ("no answer" if no in ["", "failed", "shut"] else no))


## The host answered and there's no trouble with the way there: that one doesn't count.
func _free_go() -> void:
	tries = maxi(0, tries - 1)
	_b.relay_goes = maxi(0, _b.relay_goes - 1)


func _connect_to(host: String, port: int, pw: String, _name: String, local_port: int, via: Relay) -> void:
	if over:
		if via:
			via.close()
		return
	Net.next_way = _way.duplicate()  # (lost again: the same way again)
	Net.decals.joined_public = _way["pub"]
	if Net.join(host, String(_menu._net_name()).strip_edges().to_upper(), pw, port, local_port, via) != OK:
		_came("failed")


func _came(what: String) -> void:
	if trying and _result == "":
		_result = what
		if what == "in":
			LogBatch.out("REJOIN back in, slot %d" % Net.my_slot)
