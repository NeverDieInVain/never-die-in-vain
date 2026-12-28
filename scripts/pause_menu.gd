class_name PauseMenu
extends CanvasLayer
## The escape menu and the pause key, in a mission (main.gd) and in the lounge (lounge.gd).
##
## Mission, solo: Esc opens the menu and the whole game stops (get_tree().paused: the radio, music
## and every sound pause where they are and carry on after); P pauses with a PAUSED card and no
## menu. Multiplayer: the shared world can't stop: Esc opens the menu over the live game (your
## machine holds its course, as while typing) and P only says so.
## Leaving a sortie early (ABANDON SORTIE, QUIT TO DESKTOP) goes on the record the way returning to
## base does (main._return_to_base): never a way out of a death. Going down (knocked down, pinned,
## swarmed, ejected, the jump units gone, a self-destruct counting) and quitting = killed in action.
## RESTART MISSION is solo only, and only where it can't undo a loss.
## Lounge: Esc with nothing else open: RESUME / SETTINGS / MAIN MENU / QUIT TO DESKTOP (never paused).
##
## TEST: --pause-test=<dir> (a mission, solo or not): opens the menu, the settings, the confirm,
## P, and checks the clock stops; shots in <dir>; prints PAUSE TEST: PASS / FAIL.
## --pause-test-at=S with it: only the trip home, ABANDON SORTIE at S s into the sortie (_trip_home_test).

const CYAN := Color(0.45, 0.85, 1.0)
const AMBER := Color(1.0, 0.68, 0.2)
const RED := Color(1.0, 0.42, 0.32)
const DIM := Color(0.62, 0.8, 0.9)

var host: Node  # main.gd or lounge.gd
var mission := true
var is_open := false
var key_paused := false  # P (solo): paused with the PAUSED card, no menu
var _root: Control
var _box: VBoxContainer
var _header: Label
var _card: Control  # the PAUSED card
var _page := ""
var _was_input := true
var _held_input := false  # multiplayer: my machine's controls held while the menu is up
var gfx: GfxOptions
var ai_key: AiKeyPanel  # SETTINGS > AI CHAT > AI CHAT KEY in the lounge (scripts/ai_key_panel.gd)
var options: SettingsPage
var _set_at := 0  # the SETTINGS category last opened: the keyboard goes back to it
var pad_page: PadPage  # SETTINGS > CONTROLLER > BUTTONS (scripts/pad_page.gd)
var keybinds: KeyBindsPage  # SETTINGS > CONTROLS (scripts/key_binds_page.gd)
var net_panel: NetPanel  # MULTIPLAYER (F2, or this menu, online only): ping and loss per pilot (scripts/net_panel.gd)


func open_gfx() -> void:
	gfx.open()


func setup(h: Node, is_mission: bool) -> void:
	host = h
	mission = is_mission


func _ready() -> void:
	layer = 90
	process_mode = Node.PROCESS_MODE_ALWAYS  # it runs the paused game's menu
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.visible = false
	add_child(_root)
	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.01, 0.02, 0.62)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(center)
	var panel := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.01, 0.03, 0.05, 0.94)
	sb.border_color = Color(CYAN, 0.5)
	sb.set_border_width_all(1)
	sb.border_width_left = 3
	sb.set_content_margin_all(18)
	panel.add_theme_stylebox_override("panel", sb)
	panel.custom_minimum_size = Vector2(400, 0)
	center.add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	panel.add_child(col)
	_header = _label("", 15, AMBER)
	col.add_child(_header)
	var rule := ColorRect.new()
	rule.color = Color(CYAN, 0.45)
	rule.custom_minimum_size = Vector2(0, 1)
	col.add_child(rule)
	_box = VBoxContainer.new()
	_box.add_theme_constant_override("separation", 4)
	col.add_child(_box)

	_card = PanelContainer.new()  # P: a small card, top centre, the game frozen behind it
	var cs := StyleBoxFlat.new()
	cs.bg_color = Color(0.0, 0.02, 0.04, 0.85)
	cs.border_color = AMBER
	cs.set_border_width_all(1)
	cs.set_content_margin_all(14)
	_card.add_theme_stylebox_override("panel", cs)
	_card.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_card.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_card.offset_top = 250  # (below the radio pane)
	_card.visible = false
	var cv := VBoxContainer.new()
	cv.alignment = BoxContainer.ALIGNMENT_CENTER
	_card.add_child(cv)
	var big := _label("PAUSED  一時停止", 30, AMBER)
	big.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cv.add_child(big)
	var small := _label("P  resume      Esc  menu", 14, DIM)
	small.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cv.add_child(small)
	add_child(_card)
	gfx = GfxOptions.new()  # SETTINGS > GRAPHICS, over the menu (scripts/gfx_options.gd)
	_root.add_child(gfx)
	gfx.closed.connect(func(): if is_open: _show("settings"))
	options = SettingsPage.new()  # SETTINGS > AUDIO, GAMEPLAY, CAMERA, AI CHAT (scripts/settings_page.gd)
	options.where = "mission" if mission else "base"
	_root.add_child(options)
	options.closed.connect(func(): if is_open: _show("settings"))
	options.open_requested.connect(func(id: String): MyMusic.open_folder() if id == "my_music_folder" else (ChatLog.open_folder() if id == "chat_logs_folder" else (pad_page.open() if id == "pad_buttons" else ai_key.open())))
	ai_key = AiKeyPanel.new()  # (over the AI CHAT page)
	_root.add_child(ai_key)
	ai_key.closed.connect(func(): if is_open: options.refocus())
	pad_page = PadPage.new()  # (over the CONTROLLER page)
	_root.add_child(pad_page)
	pad_page.closed.connect(func(): if is_open: options.refocus())
	keybinds = KeyBindsPage.new()
	_root.add_child(keybinds)
	keybinds.closed.connect(func(): if is_open: _show("settings"))
	net_panel = NetPanel.new()
	net_panel.setup(host, mission)
	add_child(net_panel)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--pause-test=") and mission:
			_run_test.call_deferred(a.substr(13))
		elif a.begins_with("--pause-test-lounge=") and not mission:  # (the lounge's Esc menu)
			_run_test.call_deferred(a.substr(20))


# --- input ---

func _unhandled_input(e: InputEvent) -> void:
	if (e is InputEventMouseButton or e is InputEventAction) and e.pressed and (e.is_action_pressed("net_panel") or (mission and e.is_action_pressed("pause"))):
		get_viewport().set_input_as_handled()  # (rebound to a mouse button: SETTINGS > CONTROLS; or the controller's)
		if e.is_action_pressed("net_panel"):
			net_panel.toggle()
		elif not is_open:
			press_pause()
		return
	if not (e is InputEventKey and e.pressed and not e.echo):
		return
	if e.is_action_pressed("net_panel"):  # F2: the MULTIPLAYER panel, over the menu or the live game
		get_viewport().set_input_as_handled()
		net_panel.toggle()
		return
	if e.keycode == KEY_ESCAPE and net_panel.is_open():
		get_viewport().set_input_as_handled()
		net_panel.close()
		return
	if mission and e.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		if not is_open:
			press_pause()
		return
	if e.keycode != KEY_ESCAPE:
		if is_open:
			get_viewport().set_input_as_handled()  # (nothing behind the menu acts on keys meanwhile)
		return
	if is_open:
		get_viewport().set_input_as_handled()
		if gfx.visible:
			gfx.close()
		elif ai_key.visible:
			ai_key.close()
		elif pad_page.visible:
			pad_page.close()
		elif options.visible:
			options.close()
		elif keybinds.visible:
			keybinds.close()
		elif _page != "main":
			_show("main")
		else:
			close()
	elif can_open():
		get_viewport().set_input_as_handled()
		open()


## Nothing else is using Esc right now (the lounge's panels, chat and briefing close on it first).
func can_open() -> bool:
	if host == null:
		return false
	if mission:
		return not (host.comms and host.comms.typing)
	return host.panel == null and not host.chat_edit.visible and host._screen == null


## P: pause / resume (solo). Multiplayer can't stop the shared world.
func press_pause() -> void:
	if Net.online():
		if host.hud:
			host.hud.toast("CAN'T PAUSE IN MULTIPLAYER", 2.0)
		print("PAUSE refused: multiplayer")
		return
	key_paused = not key_paused
	_card.visible = key_paused
	get_tree().paused = key_paused
	if key_paused:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	else:
		_recapture()
	print("PAUSE %s (P)" % ("on" if key_paused else "off"))


func open() -> void:
	if is_open:
		return
	is_open = true
	_card.visible = false
	_root.visible = true
	if mission and not Net.online():
		get_tree().paused = true
	elif mission and host.player != null and not _held_input:
		_held_input = true
		host.player.type_hold += 1  # (the machine holds its course, as while typing: on its own count, so a launch / start-up that sets input_enabled meanwhile stands when the menu closes: NDIV-3B)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_show("main")
	print("PAUSE menu open (%s, %s)" % ["mission" if mission else "lounge", "paused" if get_tree().paused else "live"])


func close() -> void:
	if not is_open:
		return
	is_open = false
	gfx.visible = false
	ai_key.visible = false
	pad_page.close()
	options.visible = false
	keybinds.visible = false
	_root.visible = false
	key_paused = false
	if mission:
		get_tree().paused = false
		if _held_input and host.player != null:
			host.player.type_hold = maxi(host.player.type_hold - 1, 0)
		_held_input = false
		_recapture()
	print("PAUSE menu closed")


## The sortie's going home (main._return_to_base): the menu and the PAUSED card gone, the game running, and nothing handed
## back (no controls, no captured mouse) to a mission that's leaving.
func drop() -> void:
	is_open = false
	key_paused = false
	_card.visible = false
	_root.visible = false
	if is_inside_tree():
		get_tree().paused = false


func _recapture() -> void:
	if mission and host.shots_dir == "" and not Game.automated():
		if host.get("hud") != null and not host.hud.results.is_empty():
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE  # (the debrief keeps its cursor: its buttons are clicked)
			return
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


# --- pages ---

func _show(page: String, arg := {}) -> void:
	_page = page
	for c in _box.get_children():
		c.queue_free()
	match page:
		"main":
			_header.text = "// SORTIE PAUSED" if mission and get_tree().paused else ("// SORTIE  -  LIVE (MULTIPLAYER)" if mission else "// MENU")
			_add(_button("RESUME", close))
			_set_at = 0
			_add(_button("SETTINGS", func(): _show("settings")))
			if Net.online():
				_add(_button("MULTIPLAYER", func(): net_panel.open()))
			if mission:
				var why := restart_block()
				if not Net.online():
					var rb := _button("RESTART MISSION", func(): _confirm("Restart the mission from the start?", restart))
					rb.disabled = why != ""
					_add(rb)
					if why != "":
						_add(_note(why, DIM))
				var lead_rtb := Net.online() and Net.is_host()
				var dying := is_dying()
				if host.can_return_to_lobby():  # (dead, a client: back to the lobby for a new pilot; the others fly on)
					_add(_button("RETURN TO LOBBY", ask_return_to_lobby))
				else:
					_add(_button("RETURN WING TO BASE" if lead_rtb else ("END TEST" if _testing() else "ABANDON SORTIE"), func():
						_confirm(_abandon_text(lead_rtb), abandon)))
				if lead_rtb and _host_down_others_flying():
					_add(_note("HOST: your game runs this sortie - you'll return when it ends.", AMBER))
				if dying:
					_add(_note("You're going down: leaving now counts as killed in action.", RED))
				_add(_button("QUIT TO DESKTOP", func(): _confirm(_quit_text(), func(): BugQuit.leave(quit_desktop))))
			else:
				_add(_button("MAIN MENU", func(): _confirm("Back to the main menu?" + ("\nYou leave the wing." if Net.online() else ""), to_main_menu)))
				_add(_button("QUIT TO DESKTOP", func(): _confirm("Quit the game?" + ("\nYou leave the wing." if Net.online() else ""), func(): BugQuit.leave())))
		"settings":
			_header.text = "// SETTINGS"
			_settings()
		"confirm":
			_header.text = "// CONFIRM"
			_add(_note(String(arg["text"]), Color(1.0, 0.93, 0.8)))
			_add(_button("YES", arg["yes"]))
			_add(_button("NO", func(): _show("main")))
	_focus.call_deferred()


## A MISSION BUILDER flight (scripts/custom_missions/test_run.gd): it goes back there.
func _testing() -> bool:
	return mission and host.free_cam != null and host.free_cam.run != null and host.free_cam.run.to_builder()


func _confirm(text: String, yes: Callable) -> void:
	_show("confirm", {"text": text, "yes": yes})


func _abandon_text(lead_rtb: bool) -> String:
	if _testing():
		return "End the test and go back to the MISSION BUILDER?"
	var t := "The whole wing returns to base with you." if lead_rtb else "Leave the sortie and return to the lounge?"
	if lead_rtb and _host_down_others_flying():
		t = "Your game runs this sortie: this ENDS IT for the pilots still flying.
The whole wing returns to base."
	if mission and host.player != null and not host.player.alive:
		t += "
You're down: it goes on your record as killed in action."
	elif is_dying():
		t += "\nYou're going down: this counts as KILLED IN ACTION."
	elif _on_record():
		t += "\nIt goes on your record as a sortie flown."
	return t


## The host is dead and another human still flies: its game must keep running (no ending it on R).
func _host_down_others_flying() -> bool:
	return mission and Net.online() and Net.role == "host" and host.player != null and not host.player.alive 		and host.hud.results.is_empty() and host.other_humans_alive()


## RETURN TO LOBBY (a dead client): the confirm page.
func ask_return_to_lobby() -> void:
	_confirm("Return to the lobby?
Your pilot is killed in action: their name goes on the wall, and you can enlist a new pilot.
The flight fights on without you; you'll hear how it ends.", return_to_lobby)


func return_to_lobby() -> void:
	if not host.can_return_to_lobby():
		return
	print("PAUSE return to lobby (dead client: the sortie goes on)")
	is_open = false
	_root.visible = false
	host.left_early = true
	host.spectate.stop(true)
	host._return_to_base("RETURN TO LOBBY on the pause menu, dead, the sortie flown on")


func _quit_text() -> String:
	var t := "Quit to the desktop?"
	if Net.online():
		t += "\nYou leave the wing" + (" (you're the host: the session ends for everyone)." if Net.role == "host" else ".")
	if is_dying():
		t += "\nYou're going down: this counts as KILLED IN ACTION."
	elif _on_record():
		t += "\nThe sortie goes on your record as flown."
	return t


## A button a category, as the main menu's SETTINGS: what's in each is scripts/settings_rows.gd, shared by the two.
func _settings() -> void:
	var cats := [["GRAPHICS  (%s)" % Game.quality_label(), open_gfx]]
	for p in SettingsRows.PAGES:
		if p[0] == "pad":
			cats.append(["CONTROLS", func(): keybinds.open()])
		if SettingsRows.page_shown(p[0], options.where):
			cats.append([p[1], func(): options.open_page(p[0])])
	for i in cats.size():
		var b := _button(cats[i][0], cats[i][1])
		b.pressed.connect(func(): _set_at = i)
		_add(b)
	_add(_note("Keys: %s shows the controls card in a sortie, hold %s for the tactical map. %s pauses (solo). %s cycles the graphics presets. Delete: bug report (saved in the game's bugreports folder)." % [
		KeyBinds.short("controls"), KeyBinds.short("tactical_map"), KeyBinds.short("pause"), KeyBinds.short("low_res")], DIM))
	_add(_button("BACK", func(): _show("main")))


# --- what the choices do ---

## Is my machine going down (leaving now must not cheat the death)?
func is_dying() -> bool:
	if not mission or host.player == null:
		return false
	var p: PilotMech = host.player
	if not p.alive:
		return false  # (already dead: the ordinary path records it)
	if p.phase == "pod" and p.pod_saved:
		return false  # (THE POD CARRY: set down safe at home, out of the fight; leaving was recorded as KILLED IN ACTION)
	if p.downed or p.pinned or p.latched >= 2 or p.jump_lost:
		return true
	if p.phase != "mech" and not p.dismounted:
		return true  # ejected: on foot among them
	var lr: LastResort = host.last_resort
	return lr != null and (lr.sd_t > 0.0 or lr.doom_t > 0.0 or lr._death_t > 0.0)


## Does this sortie go on my pilot's record (not the simulator, a story's premade pilot, a debug flight)?
func _on_record() -> bool:
	return mission and host.training == null and Pilots.persona.is_empty() and not Game.debug_flight and DebugScenes.current == ""


## "" if RESTART MISSION is allowed, else why not.
func restart_block() -> String:
	if Net.online():
		return "Multiplayer: no restarts."
	if not _on_record():
		return ""
	var p: PilotMech = host.player
	if p != null and (not p.alive or is_dying()):
		return "Not while you're going down: that's on the record."
	if host.story == null:
		for w in Game.wing:
			if not w.alive:
				return "Wingmates lost this sortie: no do-overs."
	return ""


func restart() -> void:
	if restart_block() != "":
		return
	print("PAUSE restart mission")
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().reload_current_scene.call_deferred()


## Going down and leaving: the death goes on the record (and the wing hears of it).
func _mark_dead() -> void:
	var p: PilotMech = host.player
	var lr: LastResort = host.last_resort
	var cause := "OVERRUN"
	if p.phase != "mech":
		cause = "EATEN ALIVE"
	elif lr != null and lr.sd_t > 0.0:
		cause = "SELF-DESTRUCT"
	elif lr != null and lr.doom_t > 0.0:
		cause = "CRASHED"
	p.alive = false
	p.cause = cause
	Net.send_died(Net.my_slot, cause)
	print("PAUSE left while going down: KIA (%s)" % cause)


func abandon() -> void:
	var dying := is_dying()
	print("PAUSE abandon sortie (dying %s, online %s)" % [dying, Net.online()])
	get_tree().paused = false
	is_open = false
	_root.visible = false
	if dying:
		_mark_dead()
	if Net.online() and Net.is_host():
		Net.send_rtb()  # (the host's sortie is the wing's: everyone comes home)
	else:
		host._return_to_base("ABANDON SORTIE on the pause menu")


func quit_desktop() -> void:
	print("PAUSE quit to desktop")
	var tree := Engine.get_main_loop() as SceneTree  # (not get_tree(): this menu can be out of the tree by now)
	tree.paused = false
	if is_dying():
		_mark_dead()
	host._return_to_base("QUIT TO DESKTOP on the pause menu: the record first", false)  # (the record first: a sortie flown, or a death; no loading screen, it's written now)
	Crash.note_doing("closing the game (QUIT TO DESKTOP on the pause menu)")
	tree.quit()


func to_main_menu() -> void:
	if Net.online():
		Net.leave()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().change_scene_to_file("res://menu.tscn")


# --- widgets (the main menu's terminal style) ---

func _add(c: Control) -> void:
	_box.add_child(c)


func _focus() -> void:
	var kids := _box.get_children().filter(func(c): return not c.is_queued_for_deletion())  # (the last page's are still there)
	if _page == "settings" and _set_at < kids.size() and kids[_set_at] is Button:
		kids[_set_at].grab_focus()
		return
	if _page == "confirm":
		kids.reverse()  # (NO first: a stray Enter never quits)
	for c in kids:
		if c is Button and not c.disabled:
			c.grab_focus()
			return


func _label(t: String, size: int, col: Color) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_override("font", Game.font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	return l


func _note(t: String, col: Color) -> Label:
	var l := _label(t, 14, col)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(380, 0)
	return l


func _button(t: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = t
	b.add_theme_font_override("font", Game.font)
	b.add_theme_font_size_override("font_size", 19)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.focus_mode = Control.FOCUS_ALL
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0, 0, 0, 0)
	normal.border_color = Color(CYAN, 0.22)
	normal.border_width_left = 2
	normal.content_margin_left = 16
	normal.content_margin_right = 10
	normal.content_margin_top = 5
	normal.content_margin_bottom = 5
	var lit := normal.duplicate()
	lit.bg_color = Color(CYAN, 0.13)
	lit.border_color = AMBER
	lit.border_width_left = 4
	var down := lit.duplicate()
	down.bg_color = Color(AMBER, 0.25)
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", lit)
	b.add_theme_stylebox_override("focus", lit)
	b.add_theme_stylebox_override("pressed", down)
	b.add_theme_stylebox_override("hover_pressed", down)
	b.add_theme_stylebox_override("disabled", normal)
	b.add_theme_color_override("font_color", DIM)
	b.add_theme_color_override("font_hover_color", Color(1.0, 0.93, 0.8))
	b.add_theme_color_override("font_focus_color", Color(1.0, 0.93, 0.8))
	b.add_theme_color_override("font_pressed_color", AMBER)
	b.add_theme_color_override("font_disabled_color", Color(DIM, 0.35))
	b.mouse_entered.connect(func(): if not b.disabled: b.grab_focus())
	if cb.is_valid():
		b.pressed.connect(cb)
	return b


# --- test ---

func _key(code: int) -> void:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.physical_keycode = code
	ev.pressed = true
	Input.parse_input_event(ev)
	var up := ev.duplicate()
	up.pressed = false
	Input.parse_input_event(up)


func _shot(dir: String, name: String) -> void:
	if DisplayServer.get_name() == "headless":
		print("shot %s skipped (headless: nothing is drawn)" % name)  # (frame_post_draw never comes)
		return
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(dir)
	get_viewport().get_texture().get_image().save_png("%s/pause_%s.png" % [dir, name])
	print("shot ", name)


func _wait(s: float) -> void:
	await get_tree().create_timer(s, true).timeout


func _run_test(dir: String) -> void:
	var fails: Array = []
	if mission and Pilots.me.is_empty() and "--pause-test-abandon" in OS.get_cmdline_user_args():
		Pilots.create("SAKURA", "BLOSSOM", Chibi.default_look())  # (the test save: a pilot to put it on the record of)
	if not mission:
		await _wait(0.6)
		if not Pilots.has_pilot():
			Pilots.create("SAKURA", "BLOSSOM", Chibi.default_look())
		host._close_panel()
		host.call("_enter_pilot" if host.has_method("_enter_pilot") else "_enter")  # (the iso base / the old lounge)
	await _wait(4.0)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--pause-test-at=") and mission:
			await _trip_home_test(float(a.get_slice("=", 1)))
			return
	# The radio check needs a line on the air when the menu opens, with enough of it left to be heard
	# carrying on after: wait for one (up to 15 s more; a modular sortie's opening talk has gaps).
	var wait_r := 0.0
	var left := func() -> float:  # (seconds of the playing line still to come: it must outlast the menu)
		var pl: AudioStreamPlayer = host.radio._player
		return pl.stream.get_length() - pl.get_playback_position() if pl.playing and pl.stream != null else 0.0
	while mission and left.call() < 2.5 and wait_r < 15.0:
		await _wait(0.1)
		wait_r += 0.1
	var clock := func() -> float: return float(host.mission_t) if mission else 0.0
	if mission and "--pause-test-p-esc" in OS.get_cmdline_user_args():  # P, then Esc over the PAUSED card, a while on the menu, Esc: back in the sortie
		_key(KEY_P)
		await _wait(0.6)
		_key(KEY_ESCAPE)
		await _wait(0.5)
		var f0 := Engine.get_process_frames()
		await _wait(6.0)
		var drawn := Engine.get_process_frames() - f0
		var was_open := is_open
		_key(KEY_ESCAPE)
		await _wait(0.6)
		print("PAUSE TEST P then Esc: menu open %s, %d frames in 6 s under it; after Esc open %s, paused %s" % [was_open, drawn, is_open, get_tree().paused])
		if not was_open or drawn < 30 or is_open or get_tree().paused:
			fails.append("P then Esc: the menu didn't open, run and close")
	var r_id: String = String(host.radio.current[0]) if mission and not host.radio.current.is_empty() else ""
	var r_pos: float = host.radio._player.get_playback_position() if mission else 0.0
	_key(KEY_ESCAPE)
	await _wait(0.5)
	if not is_open:
		fails.append("Esc didn't open the menu")
	var t0: float = clock.call()
	await _wait(1.0)
	var stopped: bool = absf(clock.call() - t0) < 0.001
	if mission and not Net.online() and not stopped:
		fails.append("the mission clock ran under the solo menu")
	if mission and Net.online() and stopped:
		fails.append("multiplayer froze under the menu")
	print("PAUSE TEST menu: open %s, clock stopped %s (radio playing %s)" % [is_open, stopped, host.radio._player.playing if mission else false])
	await _shot(dir, "menu")
	_show("settings")
	await _wait(0.3)
	await _shot(dir, "settings")
	for p in SettingsRows.PAGES:  # each category's page over the paused sortie, Esc back to the settings
		if not SettingsRows.page_shown(p[0], options.where):
			continue
		options.open_page(p[0])
		await _wait(0.4)
		await _shot(dir, "settings_" + String(p[0]))
		_key(KEY_ESCAPE)
		await _wait(0.3)
		if options.visible or _page != "settings" or not is_open:
			fails.append("Esc on SETTINGS > %s didn't go back to the settings" % p[1])
	for pair in [["Radio", Game.RADIO_BUS], ["Music", Game.MUSIC_BUS]]:  # RADIO VOICES and MUSIC reach the sortie's own buses
		var bi := AudioServer.get_bus_index(pair[0])
		if mission and (bi < 0 or AudioServer.get_bus_send(bi) != pair[1] or AudioServer.get_bus_index(pair[1]) > bi):
			fails.append("the %s bus doesn't go through %s" % pair)
	for l in Game.loose_sounds(get_tree().root):  # (every sound here under MUSIC, VOICE or EFFECTS VOLUME)
		fails.append("no volume slider reaches %s" % l)
	keybinds.open()  # SETTINGS > CONTROLS (KeyBindsPage): over the paused sortie, Esc back to the settings
	await _wait(0.4)
	await _shot(dir, "keys")
	_key(KEY_ESCAPE)
	await _wait(0.3)
	if keybinds.visible or _page != "settings":
		fails.append("Esc on CONTROLS didn't go back to the settings")
	_key(KEY_ESCAPE)  # back to the main page
	await _wait(0.3)
	if _page != "main":
		fails.append("Esc on settings didn't go back")
	if mission:
		_confirm(_abandon_text(Net.online() and Net.is_host()), abandon)
		await _wait(0.3)
		await _shot(dir, "confirm")
		_show("main")
	_key(KEY_ESCAPE)  # close
	await _wait(0.5)
	if is_open:
		fails.append("Esc didn't close the menu")
	if mission:
		var t1: float = clock.call()
		await _wait(0.5)
		if absf(clock.call() - t1) < 0.001:
			fails.append("the clock didn't resume")
		var r_now: String = String(host.radio.current[0]) if not host.radio.current.is_empty() else ""
		print("PAUSE TEST radio: '%s' at %.2f s before the menu; after it '%s' at %.2f s, playing %s" % [r_id, r_pos, r_now, host.radio._player.get_playback_position(), host.radio._player.playing])
		if r_id != "" and not Net.online() and (r_now != r_id or not host.radio._player.playing or host.radio._player.get_playback_position() > r_pos + 1.6):
			fails.append("the radio line didn't pause and carry on")
		_key(KEY_P)
		await _wait(0.4)
		var t2: float = clock.call()
		await _wait(1.0)
		var p_stopped: bool = absf(clock.call() - t2) < 0.001
		if not Net.online():
			if not (key_paused and p_stopped):
				fails.append("P didn't pause")
			await _shot(dir, "paused")
			_key(KEY_P)
			await _wait(0.5)
			if key_paused or get_tree().paused:
				fails.append("P didn't resume")
		elif p_stopped or key_paused:
			fails.append("P paused a multiplayer sortie")
		if "--pause-test-down" in OS.get_cmdline_user_args():
			host.player.knock_down("OVERRUN")
			await _wait(0.5)
			print("PAUSE TEST down: dying %s, restart block '%s'" % [is_dying(), restart_block()])
			if not is_dying() or restart_block() == "":
				fails.append("going down didn't count")
	if "--gfx-test" in OS.get_cmdline_user_args():
		await _gfx_test(dir, fails)
	print("PAUSE TEST: %s %s" % ["PASS" if fails.is_empty() else "FAIL", str(fails)])
	if "--pause-test-abandon" in OS.get_cmdline_user_args():
		var before := int(Pilots.me.get("sorties", 0))
		abandon()
		print("PAUSE TEST abandoned: last mission %s; sorties %d -> %d; pilot %s" % [str(Pilots.last_mission.get("kia", {})), before, int(Pilots.me.get("sorties", 0)), "KIA (gone)" if Pilots.me.is_empty() or Pilots.me.get("kia", false) else "alive"])
		var tree := Engine.get_main_loop() as SceneTree
		tree.create_timer(4.0, true).timeout.connect(func(): tree.quit())
		return
	if "--pause-test-quit" in OS.get_cmdline_user_args():
		print("PAUSE TEST quit to desktop")
		quit_desktop()  # (it must quit on its own, with no error, even once _return_to_base has run)
		return
	get_tree().quit()


## --pause-test=DIR --pause-test-at=S: the trip home from a sortie well under way (its waves, crowds and pour up), as a
## player takes it: the menu opened once the mission clock reaches S s (opened here, not by Esc: a debug scene's Esc leaves
## to the menu), a few seconds on it, ABANDON SORTIE. A debug scene goes home to the base with its record, as a real sortie
## does, not straight back to the menu. Quits 4 s after the base is up. The trip's stall: the STALL line (Crash's watchdog).
func _trip_home_test(at: float) -> void:
	while float(host.mission_t) < at:
		await _wait(0.5)
	open()
	print("PAUSE TEST trip home: the menu open at %.1f s (paused %s)" % [float(host.mission_t), get_tree().paused])
	await _wait(3.0)
	if Pilots.me.is_empty():
		Pilots.create("SAKURA", "BLOSSOM", Chibi.default_look())  # (the test save: a pilot to put it on the record of)
	Game.debug_flight = false  # (a debug scene's sortie: home to the base with its record, as a real one goes)
	var tree := Engine.get_main_loop() as SceneTree
	var t0 := Time.get_ticks_msec()
	tree.scene_changed.connect(func():
		print("PAUSE TEST trip home: %s up %d ms after ABANDON SORTIE" % [tree.current_scene.scene_file_path, Time.get_ticks_msec() - t0])
		tree.create_timer(4.0, true).timeout.connect(func(): tree.quit()), CONNECT_ONE_SHOT)
	abandon()


## --pause-test=DIR --gfx-test --settings-file=gfxtest (after the menu's --menu-test=DIR:gfx run, the
## same file): the settings that run saved came back and are applied to the mission (the world
## view's size, the sensors, the effects, the FPS counter); then the page opened from the Esc menu's
## SETTINGS, presets stepped with the keys and checked live; F6 with the menu closed. The test's
## settings file is removed at the end. Shots: DIR/pause_gfx.png (windowed).
func _gfx_test(dir: String, fails: Array) -> void:
	var m = host
	if not Game._settings_file.contains("test_settings_"):
		fails.append("gfx test needs --settings-file=<name>")
		return
	if Game.quality != "custom":  # (no menu run's settings: what it would have left)
		var left := (Game.PRESETS["low"] as Dictionary).duplicate()
		left.merge({"gore": "minimal", "trees": "far", "fps": "simple", "fov": "78"}, true)
		Game.set_gfx_many(left)
		await _wait(0.5)
	var sel := Game.gfx_sel
	print("GFX TEST pause: loaded %s %s" % [Game.quality_label(), sel])
	if Game.quality != "custom" or sel.get("res") != "low" or sel.get("gore") != "minimal" or sel.get("trees") != "far" or sel.get("fps") != "simple" or sel.get("fov") != "78":
		fails.append("the menu run's settings didn't come back: %s %s" % [Game.quality, sel])
	if m.world_vp.size != Vector2i(640, 360):
		fails.append("world view %s, not 640x360 (LOW)" % m.world_vp.size)
	if (m.sensor_vps[0] as SubViewport).size != Vector2i(240, 240) or m.cockpit.side_hz != 20.0:
		fails.append("sensors %s @ %s Hz, not 240x240 @ 20 (LOW)" % [(m.sensor_vps[0] as SubViewport).size, m.cockpit.side_hz])
	if Gore.gore_k != 0.3 or Gore.fx_k != 0.6 or BetaDust.rate_k != 0.6 or Props.tree_far != 3500.0 or m.cockpit.fov_base != 78.0:
		fails.append("effects / trees / fov not applied: gore %s fx %s dust %s trees %s fov %s" % [Gore.gore_k, Gore.fx_k, BetaDust.rate_k, Props.tree_far, m.cockpit.fov_base])
	if m.sensor_cam.far != 14000.0:
		fails.append("view distance %s, not 14 km (LOW)" % m.sensor_cam.far)
	if Game.fps_counter == null or not Game.fps_counter.visible:
		fails.append("the FPS counter isn't up")
	_key(KEY_ESCAPE)  # the menu again: SETTINGS > GRAPHICS
	await _wait(0.4)
	_show("settings")
	await _wait(0.3)
	for c in _box.get_children():
		if c is Button and c.text.begins_with("GRAPHICS"):
			c.grab_focus()
	_key(KEY_ENTER)
	await _wait(0.4)
	if not gfx.visible:
		fails.append("GRAPHICS didn't open from the Esc menu")
	_key(KEY_RIGHT)  # CUSTOM -> the nearest preset: LOW, never SHARP at once
	await _wait(1.4)
	if Game.quality != "low":
		fails.append("right from CUSTOM gave %s, not LOW" % Game.quality)
	_key(KEY_RIGHT)  # RETRO, passed by
	await _wait(0.1)
	_key(KEY_RIGHT)  # MEDIUM: smooth, about half the window
	await _wait(1.4)
	if Game.quality != "medium" or m.world_vp.size.y != clampi(roundi(UiScale.win_px(self).y * 0.5), mini(600, UiScale.win_px(self).y), UiScale.win_px(self).y):
		fails.append("MEDIUM not applied live: %s world %s" % [Game.quality, m.world_vp.size])
	_key(KEY_RIGHT)  # SHARP
	await _wait(1.4)
	if Game.quality != "sharp" or m.world_vp.msaa_3d != Viewport.MSAA_2X or (m.sensor_vps[0] as SubViewport).size != Vector2i(480, 480):
		fails.append("SHARP not applied live: %s msaa %d sensors %s" % [Game.quality, m.world_vp.msaa_3d, (m.sensor_vps[0] as SubViewport).size])
	_key(KEY_RIGHT)  # NATIVE
	await _wait(0.1)
	_key(KEY_RIGHT)  # (it stops there: never round to POTATO)
	await _wait(1.4)
	var win := UiScale.win_px(self)
	if Game.quality != "native" or m.world_vp.msaa_3d != Viewport.MSAA_4X or m.world_vp.size != win or m.sensor_cam.far != 24000.0 or Gore.gore_k != 1.0:
		fails.append("NATIVE not applied live: %s msaa %d world %s (window %s) far %s gore %s" % [Game.quality, m.world_vp.msaa_3d, m.world_vp.size, win, m.sensor_cam.far, Gore.gore_k])
	gfx.rows["shadows"].grab_focus()
	_key(KEY_RIGHT)  # off -> low
	await _wait(0.3)
	if not m.sun.shadow_enabled or Game.quality != "custom":
		fails.append("SHADOWS LOW not applied (sun %s, %s)" % [m.sun.shadow_enabled, Game.quality])
	gfx.rows["fps"].grab_focus()
	_key(KEY_RIGHT)  # ON -> DETAILED
	await _wait(0.3)
	await _shot(dir, "gfx")
	_key(KEY_ESCAPE)  # the page
	await _wait(0.3)
	if gfx.visible or _page != "settings":
		fails.append("Esc didn't close the page back to SETTINGS")
	_key(KEY_ESCAPE)  # settings -> main
	await _wait(0.3)
	_key(KEY_ESCAPE)  # close
	await _wait(0.5)
	var ev := InputEventKey.new()  # F6 (the mission's own key): CUSTOM (NATIVE and SHADOWS) -> the nearest: NATIVE
	ev.keycode = KEY_F6
	ev.physical_keycode = KEY_F6
	ev.pressed = true
	Input.parse_input_event(ev)
	await _wait(0.3)
	if Game.quality != "custom" or Game.preset_label() != "NATIVE":
		fails.append("F6 from CUSTOM: %s in use, %s picked, not CUSTOM and NATIVE" % [Game.quality, Game.preset_label()])
	await _shot(dir, "f6")
	for shift in [false, true, true, true, true, true]:  # (round to POTATO, then back down to LOW: nothing passed on the way is loaded)
		var e2 := ev.duplicate() as InputEventKey
		e2.shift_pressed = shift
		Input.parse_input_event(e2)
		await _wait(0.1)
		if Game.quality != "custom":
			fails.append("a preset passed by was loaded: %s" % Game.quality)
	await _wait(1.4)
	if Game.quality != "low" or m.world_vp.size != Vector2i(640, 360):
		fails.append("F6 didn't step to LOW: %s world %s" % [Game.quality, m.world_vp.size])
	await _wait(1.2)
	var counter: String = Game.fps_counter._label.text if Game.fps_counter else ""
	print("GFX TEST pause: counter reads %s" % counter.replace("\n", " | "))
	if not counter.contains("MISSION ms/frame"):
		fails.append("the DETAILED counter has no mission breakdown")
	print("GFX TEST pause: %s %s" % ["PASS" if fails.is_empty() else "FAIL", str(fails)])
	DirAccess.remove_absolute(Game._settings_file)  # (the test's own file)
