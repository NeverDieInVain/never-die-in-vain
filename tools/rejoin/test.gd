extends Node
## A guest that loses its host and gets back in by itself (scripts/rejoin.gd): one of the two copies tools/rejoin/run.sh starts.
## --rt=host:CASE | guest:CASE, --rt-port=N (the guest's end of the rig), --rt-cut=FILE (the rig passes nothing while it's
## there), --rt-list (join from the public list), --rt-pw=X, --rt-shot=DIR. Prints "RT <role> PASS / FAIL: ..." and an end line.

var role := ""
var case := ""
var fails := 0
var port := 0
var cut := ""
var pw := ""
var shots := ""
var by_list := false
var hang_up := false  # the host drops everyone who connects before they have a seat (as Net._drop_unseated does)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for a in OS.get_cmdline_user_args():
		var v := a.get_slice("=", 1)
		if a.begins_with("--rt="):
			role = v.get_slice(":", 0)
			case = v.get_slice(":", 1)
		elif a.begins_with("--rt-port="):
			port = int(v)
		elif a.begins_with("--rt-cut="):
			cut = v
		elif a.begins_with("--rt-pw="):
			pw = v
		elif a.begins_with("--rt-shot="):
			shots = v
		elif a.begins_with("--port="):
			Net.port = int(v)
		elif a == "--rt-list":
			by_list = true
	if get_parent() == get_tree().root and get_tree().current_scene == self:
		var t: Node = load("res://tools/rejoin/test.gd").new()  # (one that outlives the scenes)
		t.name = "RT"
		get_tree().root.add_child.call_deferred(t)
		return
	_go.call_deferred()


func _go() -> void:
	await get_tree().process_frame
	Game.mission_id = "open_coast"
	if role == "host":
		Pilots.create("HOSTY", "HOST", Chibi.default_look())
		await _host()
	else:
		Pilots.create("CLIENTO" if case != "slots2" else "SECONDO", "CLIENT", Chibi.default_look())
		await _guest()
	print("RT %s %s: %s" % [role, case, "PASS" if fails == 0 else "FAIL (%d)" % fails])
	get_tree().quit()


func _ok(what: String, cond: bool) -> void:
	print("RT %s %s: %s" % [role, "PASS" if cond else "FAIL", what])
	if not cond:
		fails += 1


func _s(t: float) -> void:
	await get_tree().create_timer(t, true).timeout


func _until(cond: Callable, secs: float) -> bool:
	var end := Time.get_ticks_msec() + int(secs * 1000.0)
	while not cond.call() and Time.get_ticks_msec() < end:
		await _s(0.1)
	return cond.call()


func _at(scene: String) -> bool:
	return get_tree().current_scene != null and get_tree().current_scene.scene_file_path.ends_with(scene)


func _shot(n: String) -> void:
	if shots != "" and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(shots.path_join(n + ".png"))


func _line(on: bool) -> void:
	print("RT the line is %s at %.1f" % ["cut" if not on else "back", fmod(Time.get_unix_time_from_system(), 100000.0)])
	if on:
		DirAccess.remove_absolute(cut)
	else:
		FileAccess.open(cut, FileAccess.WRITE).store_string("x")


# --- the host ---

func _host() -> void:
	Net.host("HOSTY")
	var met := {}
	multiplayer.peer_connected.connect(func(id: int):
		met[id] = Time.get_ticks_msec()
		print("RT host: someone connects; seats taken: %s" % [Net.lobby_pilots().keys()])
		if hang_up:
			print("RT host hangs up on them")
			multiplayer.multiplayer_peer.disconnect_peer(id))
	Net.roster_changed.connect(func():
		for id in met.keys():
			if Net.slot_of_peer(id) > 0:
				print("RT host: slot %d has its seat %d ms after it connected" % [Net.slot_of_peer(id), Time.get_ticks_msec() - int(met[id])])
				met.erase(id))
	get_tree().change_scene_to_file(LobbyLayout.scene())
	var n := 3 if case == "slots" else 2
	if case == "badpw":
		await _s(25.0)
		return
	_ok("the guest is in", await _until(func(): return Net.lobby_pilots().size() >= n, 70.0))
	await _s(12.0)  # (the guest's base has loaded)
	var sortie := case.begins_with("sortie") or case in ["closed_sortie", "limit", "crash", "cancel", "other", "leave"]
	if sortie:
		Net.begin()
		_ok("in the sortie", await _until(func(): return _at("main.tscn") and Net.phase() == "sortie", 60.0))
		await _s(12.0)
	match case:
		"kick":
			Net.kick(3)
			await _s(8.0)
			return
		"closed":
			Net.leave()
			await _s(12.0)
			return
		"closed_sortie":
			print("RT host quits to the desktop")
			return
		"crash":
			print("RT host the game dies")
			OS.kill(OS.get_process_id())
	_line(false)
	if case == "ghost":  # (the guest puts the line back as soon as it has noticed: this end may still hold its dead seat)
		var was := int(Net.lobby_pilots()[3]["peer"])
		(multiplayer.multiplayer_peer as ENetMultiplayerPeer).get_peer(was).set_timeout(32, 75000, 75000)  # (slow to give up on it)
		_ok("back in their own seat", await _until(func(): return Net.lobby_pilots().has(3) and int(Net.lobby_pilots()[3]["peer"]) != was, 90.0))
		_ok("the dead link goes in its time", await _until(func(): return multiplayer.get_peers().size() == 1, 85.0))
		await _s(3.0)
		_ok("and the new seat stays", Net.lobby_pilots().size() == 2)
		return
	_ok("the host notices", await _until(func(): return Net.lobby_pilots().size() == 1, 75.0))
	print("RT host still in the lobby's seats: %s; kept: %s" % [Net.lobby_pilots().keys(), Net._lost_pilots])
	await _s(3.0)
	_line(true)
	if case == "newpw":
		Net._password = "changed"
	hang_up = case == "hangup"
	if case in ["limit", "hangup"]:
		await _s(75.0)
		return
	if sortie:
		await _s(60.0 if case == "cancel" else 16.0)
		_ok("nobody let in during the sortie", Net.lobby_pilots().size() == 1)
		print("RT host goes home at %.1f" % fmod(Time.get_unix_time_from_system(), 100000.0))
		get_tree().current_scene.call("_return_to_base")
		_ok("home", await _until(func(): return not _at("main.tscn") and Net.phase() == "lounge", 30.0))
	await _s(2.0)
	print("RT host status: %s" % Net.hosting._label.text.replace("\n", " | "))
	if case in ["cancel", "newpw", "other", "leave"]:
		await _s(20.0)
		_ok("nobody came", Net.lobby_pilots().size() == 1)
		return
	_ok("everyone's back by themselves", await _until(func(): return Net.lobby_pilots().size() >= n, 100.0))
	print("RT host roster: %s at %.1f" % [Net.lobby_pilots(), fmod(Time.get_unix_time_from_system(), 100000.0)])
	await _s(25.0)  # (their base loads)
	_ok("nobody named as lost any more", Net.lost_line() == "")


# --- the guest ---

func _menu() -> Node:
	return get_tree().current_scene if _at("menu.tscn") else null


func _panel() -> Rejoin:
	return _menu().rejoin if _menu() else null


func _guest() -> void:
	get_tree().change_scene_to_file("res://menu.tscn")
	await _until(func(): return _menu() != null, 20.0)
	await _s(4.0 if case != "slots2" else 12.0)
	var b: ServerBrowser = _menu().browser
	b.open()
	var e := {"name": "THE GAME", "host": "127.0.0.1", "port": port, "info": {}}
	if by_list:
		for i in 20:
			await _s(2.0)
			var found := b.entries.filter(func(x): return x["src"] == "public")
			if not found.is_empty():
				e = found[0]
				break
			b.refresh()
	b.test_join(e, pw)
	if case == "badpw":
		_ok("turned away", await _until(func(): return Net.reject_reason == "Wrong password", 15.0))
		await _s(4.0)
		_ok("no rejoining", _panel() == null and Net.rejoin.is_empty())
		return
	_ok("in", await _until(func(): return Net._seated and not _at("menu.tscn"), 60.0))
	var slot := Net.my_slot
	if case.begins_with("sortie") or case in ["closed_sortie", "limit", "crash", "cancel", "other", "leave"]:
		_ok("in the sortie", await _until(func(): return _at("main.tscn"), 60.0))
	if case == "stall":  # (the line dies while this end's main thread is busy, as in a load: few frames count the silence)
		await _until(func(): return FileAccess.file_exists(cut), 60.0)
		OS.delay_msec(20000)
	_ok("back on the menu", await _until(func(): return _menu() != null, 110.0))
	await _s(1.0)
	var no_panel := case in ["kick", "closed", "closed_sortie"]
	_ok("rejoin offered" if not no_panel else "no rejoining", (_panel() != null) != no_panel)
	print("RT guest the menu says: %s" % _menu().status.text)
	if no_panel or _panel() == null:
		await _shot(case)
		return
	var p := _panel()
	await _shot(case + "_1")
	print("RT guest panel: %s" % _said(p))
	if case == "ghost":
		_line(true)
	match case:
		"cancel", "other", "leave":
			await _until(func(): return p.asks >= 1 and p._say_l.get_meta("ph", "") == "sortie", 80.0)
			_ok("it was waiting for them", p._say_l.get_meta("ph", "") == "sortie")
			await _shot(case + "_2")
			print("RT guest focus: window %s, panel %s, CANCEL %s, PILOT %s, neighbours %s" % [_menu().size, p.get_global_rect(), p._btn.get_global_rect(), _menu().callsign_btn.get_global_rect(),
				[SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM].map(func(s): return _menu().callsign_btn.find_valid_focus_neighbor(s))])
			if DisplayServer.get_name() != "headless":  # (headless: a 64x64 window, the buttons over each other)
				_ok("CANCEL can be reached with the keys or a controller", [SIDE_LEFT, SIDE_BOTTOM].any(func(s): return _menu().callsign_btn.find_valid_focus_neighbor(s) == p._btn))
			if case == "cancel":
				p._btn.pressed.emit()
			elif case == "leave":
				_menu()._sorties()
			else:
				_menu()._host("CLIENTO")
			await _s(1.0)
			_ok("the panel's gone", not is_instance_valid(p) and (_menu() == null or _menu().rejoin == null))
			await _s(20.0)
			_ok("and it stays out of their game", Net.role != "client")
			return
		"newpw", "limit", "crash", "hangup":
			_ok("it gives up", await _until(func(): return p.over, 230.0 if by_list else 110.0))
			print("RT guest panel: %s" % _said(p))
			await _shot(case + "_2")
			var n := p.asks
			await _s(5.0)
			_ok("and asks no more", p.asks == n)
			return
	var said := ""
	var t := Time.get_ticks_msec() + 130000
	while _menu() != null and Time.get_ticks_msec() < t:
		if is_instance_valid(p) and _said(p) != said:
			said = _said(p)
			print("RT guest panel: %s" % said)
			await _shot(case + "_" + str(p.asks + 1))
		await _s(0.1)
	_ok("back in the base by itself", _menu() == null and Net.role == "client" and Net._seated)
	await _s(3.0)
	_ok("in the slot it had (%d)" % slot, Net.my_slot == slot)
	print("RT guest back in at %.1f" % fmod(Time.get_unix_time_from_system(), 100000.0))
	await _s(95.0 if case == "ghost" else 30.0 if case.begins_with("slots") else 3.0)  # (both stay till the other's back)


func _said(p: Rejoin) -> String:
	return " / ".join([p._title, p._what, p._say_l, p._time, p._btn].filter(func(c): return c.visible).map(func(c): return c.text))
