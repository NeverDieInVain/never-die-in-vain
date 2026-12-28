extends Node
## The host's KICK (scripts/net_panel.gd, Net.kick), two copies: tools/kick_test.sh. A child of the root, so it lives on when
## the removed guest's scene changes to the menu. Started by NetPanel for --kick-test=host|client (the iso base: hosts / joins
## by itself) or --kick-test=sortie (a co-op sortie already under way, tools/mp_test.sh: the host kicks 8 s in).
## --kick-shot=<dir>: pictures of the panel (windowed only). Prints "KICK TEST <role> PASS / FAIL: ..." and the end line.

var mode := ""
var fails := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()


func _ok(what: String, cond: bool) -> void:
	print("KICK TEST %s %s: %s" % [mode, "PASS" if cond else "FAIL", what])
	if not cond:
		fails += 1


func _until(cond: Callable, secs: float) -> bool:
	while not cond.call() and secs > 0.0:
		await get_tree().create_timer(0.2, true).timeout
		secs -= 0.2
	return cond.call()


func _panel() -> NetPanel:
	var found := get_tree().root.find_children("*", "NetPanel", true, false)
	return found[0] if not found.is_empty() else null


func _shot(n: String) -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--kick-shot=") and DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(a.substr(12).path_join(n + ".png"))


func _run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--port="):
			Net.port = int(a.substr(7))
	if mode == "sortie":
		mode = "sortie-host" if Net.role == "host" else "sortie-client"
	elif mode == "host":
		Pilots.create("HOSTY", "HOST", Chibi.default_look())
		Net.host("HOSTY")
	else:
		Pilots.create("CLIENTO", "CLIENT", Chibi.default_look())
		await get_tree().create_timer(2.0).timeout
		Net.join("127.0.0.1", "CLIENTO")
	_ok("two pilots online", await _until(func(): return Net.lobby_pilots().size() >= 2, 40.0))
	if mode.ends_with("host"):
		await _host()
	else:
		await _client()
	print("KICK TEST %s: %s" % [mode, "PASS" if fails == 0 else "FAIL (%d)" % fails])
	get_tree().quit()


func _host() -> void:
	await get_tree().create_timer(8.0, true).timeout
	var p := _panel()
	if mode == "sortie-host":
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE  # (as the Esc menu leaves it)
	p.open()
	await get_tree().create_timer(0.6, true).timeout
	var slot := 3
	var b: Button = null
	var mine: Button = null
	for row in p._rows:
		if int((row[7] as Button).get_meta("slot", 0)) == slot:
			b = row[7]
		else:
			mine = row[7]
	_ok("KICK on the guest's row, none on mine", b != null and b.text == "KICK" and mine != null and mine.disabled and mine.text == "")
	if b == null:
		return
	await _shot("%s_1" % mode)
	if DisplayServer.get_name() == "headless":  # (no window of any size: the press by hand)
		b.pressed.emit()
	else:
		var mv := InputEventMouseMotion.new()
		mv.position = b.get_global_rect().get_center()
		mv.global_position = mv.position
		get_viewport().push_input(mv, true)
		await get_tree().process_frame
		var over := get_viewport().gui_get_hovered_control()
		print("KICK TEST the mouse at %s is over %s" % [mv.position, over])
		for down in [true, false]:  # (a real click: the panel around it lets the mouse through)
			var e := InputEventMouseButton.new()
			e.button_index = MOUSE_BUTTON_LEFT
			e.pressed = down
			e.position = b.get_global_rect().get_center()
			e.global_position = e.position
			get_viewport().push_input(e, true)
	_ok("one press only asks", b.text == "SURE?" and Net.lobby_pilots().has(slot) and Net._kicked.is_empty())
	await get_tree().create_timer(0.5, true).timeout
	await _shot("%s_2" % mode)
	await get_tree().create_timer(NetPanel.KICK_SURE + 0.6, true).timeout
	_ok("unanswered, it goes back to KICK", b.text == "KICK" and Net.lobby_pilots().has(slot))
	b.pressed.emit()
	b.pressed.emit()
	_ok("the guest is gone from the lobby", await _until(func(): return not Net.lobby_pilots().has(slot), 12.0))
	_ok("can't kick myself or an empty slot", not Net.kick(4) and not Net.kick(slot))
	# (stay up for the guest's try to come back)
	await get_tree().create_timer(16.0, true).timeout
	_ok("still alone", Net.lobby_pilots().size() == 1)


func _client() -> void:
	_ok("told why", await _until(func(): return Net.reject_reason == Net.KICKED, 60.0))
	_ok("kick refused from a guest", not Net.kick(4))
	_ok("on the menu", await _until(func(): return get_tree().current_scene != null and get_tree().current_scene.scene_file_path.ends_with("menu.tscn"), 30.0))
	await get_tree().create_timer(1.0, true).timeout
	if mode == "client":
		_ok("off the line", not Net.online())
		await _shot("kick_menu")
		Net.join("127.0.0.1", "CLIENTO")
	# (a sortie's client comes from mp_test.sh's --join=: the menu reads it again and tries to rejoin by itself)
	_ok("turned away on rejoining", await _until(func(): return Net.reject_reason == Net.KICKED_BACK, 10.0))
