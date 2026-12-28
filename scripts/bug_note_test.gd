extends Node
## The BUG NOTE's test (scripts/bug_note.gd), --bugnote-test=<mode>. Writes only
## user://bug_snapshots_test (and the per-process test saves). Prints BUGNOTE TEST <mode>: PASS / FAIL.
##   sortie  (with --mission=... --auto=story) Delete in a solo sortie: the window, the tree paused,
##           the clock stopped, typing, Ctrl+Enter: note.txt / state.json (its sections) /
##           log_tail.txt / screenshot (or skipped headless) / the zip; the voice-line flag into
##           dev_flags.jsonl; fake secrets seeded in the settings, the environment, the log and the
##           note are in none of the files (nor the zip), nor IPs or the home folder; Esc: resumed,
##           controls back; Delete + Esc (cancel): nothing written. Quits.
##           player-debug.txt (the per-process test file, never the real one): one SESSION header,
##           REPORT #1 and #2 (a second note) with their sections, no secrets; a copy is kept as
##           user://bug_snapshots_test/player-debug-sample-<mode>.txt. EVENTLOG BENCH: the event
##           ring's cost per frame / event / poll.
##   lounge  the same in the lounge (never paused; the pilot held still). Quits.
##   at      --bugnote-at=<t>[,<t>...] (any mission, windowed too: the screenshot is real): Delete at
##           each mission time, SAVE, close, and on. Prints BUGNOTE AT <t>: open <ms> ms, <n> BETA
##           clinging on you, saved <folder>. Doesn't quit (--quit / --quit-after ends the run).
##           A heavy moment's press must never hang or crash (2026-10-18: the last stand froze).
##   send    the reports saved, sent on closing the game (scripts/bug_quit.gd) to a stand-in server (run it with tools/bug_send_test.py, which checks what arrived): it answers
##           503, 200, 400, 429, 200, then 503, 200 for the menu's crash report. Never the real Sentry project.
##   sendone ONE report for real, in a solo sortie, to --bugsend-dsn=<a real DSN>: is the Sentry project getting them?
##           (the environment's BUGSEND_SHOT: a PNG to stand in for the screenshot, headless)
##   mp      (two copies: tools/sortie_test.sh, SORTIE_EXTRA) in a multiplayer sortie: the shared
##           world is NOT paused, only the controls are held; the snapshot says MP. Doesn't quit.

const FAKE_OR := "sk-or-v1-0123456789abcdef0123456789abcdef0123456789abcdef"
const FAKE_EL := "sk_9f8e7d6c5b4a39281706f5e4d3c2b1a09f8e7d6c5b4a3928"
const FAKE_PW := "hunter2-Zx9qWw"
const FAKE_DUCK := "a1b2c3d4-0000-4000-8000-123456789abc"
const FAKE_IP := "203.0.113.77"
const FAKE_IP2 := "198.51.100.4"

var mode := ""
var at_times: Array = []  # (mode "at") mission times to press Delete at
var _fails: Array = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()


func _run() -> void:
	print("BUGNOTE TEST %s: folder %s" % [mode, ProjectSettings.globalize_path(BugNote.dir)])
	_check("test folder, never the real one", BugNote.dir == "user://bug_snapshots_test", BugNote.dir)
	match mode:
		"sortie":
			await _sortie()
		"lounge":
			await _lounge()
		"send":
			await _send()
		"sendone":
			await _send_one()
		"mp":
			await _mp()
			_report()
			return  # (the other copy is still flying: sortie_test.sh ends the run)
		"at":
			await _at()
			_report()
			return  # (the mission flies on: the run's own --quit ends it)
		_:
			_fails.append("unknown mode " + mode)
	_report()
	get_tree().quit(0 if _fails.is_empty() else 1)


func _report() -> void:
	for f in _fails:
		print("BUGNOTE TEST FAIL: ", f)
	print("BUGNOTE TEST %s: %s" % [mode, "PASS" if _fails.is_empty() else "FAIL"])


func _check(what: String, ok: bool, detail := "") -> void:
	print("BUGNOTE TEST %s %s %s" % ["ok  " if ok else "FAIL", what, detail])
	if not ok:
		_fails.append(what)


func _wait(s: float) -> void:
	await get_tree().create_timer(s, true, false, true).timeout


func _until(f: Callable, timeout: float) -> bool:
	var t0 := Time.get_ticks_msec()
	while not f.call():
		if Time.get_ticks_msec() - t0 > timeout * 1000.0:
			return false
		await get_tree().process_frame
	return true


func _key(code: int, unicode := 0, ctrl := false) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.unicode = unicode
	e.ctrl_pressed = ctrl
	e.pressed = true
	Input.parse_input_event(e)
	var u: InputEventKey = e.duplicate()
	u.pressed = false
	Input.parse_input_event(u)
	await get_tree().process_frame
	await get_tree().process_frame


func _type(s: String) -> void:
	for ch in s:
		var c := ch.unicode_at(0)
		var code := c - 32 if c >= 97 and c <= 122 else c  # (a-z: the key is the capital's code)
		await _key(code, c)


func _scene() -> Node:
	return get_tree().current_scene


func _in(scene: String) -> bool:
	return _scene() != null and _scene().scene_file_path.ends_with(scene)


## Fake secrets where a careless snapshot would pick them up.
func _seed() -> void:
	OS.set_environment("ELEVENLABS_API_KEY", FAKE_EL)
	Crash.add_secret(FAKE_PW)
	Game.settings["duck_token"] = FAKE_DUCK
	Game.settings["openrouter_key"] = FAKE_OR
	Game.settings["bugnote_marker"] = "visible"
	print("BUGNOTE TEST seeding the log: key %s eleven %s pw %s duck %s peer %s home %s" % [FAKE_OR, FAKE_EL, FAKE_PW, FAKE_DUCK, FAKE_IP,
		OS.get_environment("USERPROFILE").path_join("Documents")])
	await _wait(1.2)  # (Crash flushes the session log once a second)


func _unseed() -> void:
	Game.settings.erase("duck_token")
	Game.settings.erase("openrouter_key")
	Game.settings.erase("bugnote_marker")
	OS.unset_environment("ELEVENLABS_API_KEY")


func _forbidden() -> Array:
	var out: Array = [FAKE_OR, FAKE_EL, FAKE_PW, FAKE_DUCK, FAKE_IP, FAKE_IP2, "Users\\Someone", "Users/Someone"]
	var home := OS.get_environment("USERPROFILE")
	if home.length() > 3:
		out.append(home)
		out.append(home.replace("\\", "/"))
		out.append(home.replace("\\", "\\\\"))
	out.append(OS.get_user_data_dir().get_base_dir())  # (.../AppData/Roaming/Godot/app_userdata: holds the user name)
	return out


## Delete -> type -> Ctrl+Enter -> checks -> Esc. Returns the folder.
func _note_cycle(where: String, solo_pause: bool) -> String:
	var tree := get_tree()
	var before := _dirs()
	var input_before: bool = Game.player.input_enabled if _in("main.tscn") and Game.player != null else true
	await _key(KEY_DELETE)
	_check("%s: Delete opened the window" % where, BugNote.is_open)
	if not BugNote.is_open:
		return ""
	var bn: BugNote = BugNote.inst
	if solo_pause:
		_check("%s: the tree paused" % where, tree.paused and bn.paused_by_me)
		var m := _scene()
		var t0 := float(m.get("mission_t"))
		await _wait(0.6)
		_check("%s: the mission clock stopped" % where, absf(float(m.get("mission_t")) - t0) < 0.001, "%.2f -> %.2f" % [t0, float(m.get("mission_t"))])
	else:
		_check("%s: not paused" % where, not tree.paused or bn._was_paused, "paused %s" % tree.paused)
	_check("%s: controls held" % where, bn.held_input)
	if _in("main.tscn") and Game.player != null:
		_check("%s: the player's input is off" % where, not Game.player.input_enabled)
	await _type("Hi ")
	_check("%s: typing goes to the text box" % where, bn._text.text == "Hi ", "'%s'" % bn._text.text)
	bn._text.insert_text_at_caret("saw the wingman clip the ridge. key=%s token %s %s peer %s / %s file C:\\Users\\Someone\\Desktop\\x.txt" % [
		FAKE_OR, FAKE_DUCK, FAKE_PW, FAKE_IP2, FAKE_EL])
	if bn._flag_box.visible:
		bn.flag_check.button_pressed = true
		bn._reason.select(2)  # LINE
	var flagged := bn._flag_box.visible
	var n_flags := _flag_count()
	await _key(KEY_ENTER, 0, true)  # Ctrl+Enter
	await _wait(0.3)
	var after := _dirs()
	_check("%s: Ctrl+Enter saved a folder" % where, bn.last_folder != "" and not before.has(bn.last_folder.get_file()) and after.has(bn.last_folder.get_file()), bn.last_folder)  # (its own new folder: another test copy may save into the same test dir meanwhile)
	_check("%s: still open on the SAVED page" % where, BugNote.is_open and bn._saved_page.visible)
	var folder := bn.last_folder
	_files(where, folder, flagged)
	if flagged:
		_check("%s: the voice flag went to dev_flags.jsonl" % where, _flag_count() == n_flags + 1)
		var last := _last_flag()
		_check("%s: the flag names the note and its reason" % where, String(last.get("bug_note", "")) == folder.get_file() and String(last.get("reason", "")) == "LINE",
			"%s %s" % [last.get("bug_note", ""), last.get("reason", "")])
		_check("%s: the flag's note is scrubbed" % where, not JSON.stringify(last).contains(FAKE_OR) and not JSON.stringify(last).contains(FAKE_PW))
	await _key(KEY_ESCAPE)
	_check("%s: Esc closed it" % where, not BugNote.is_open)
	if solo_pause:
		_check("%s: the tree resumed" % where, not tree.paused)
		var m := _scene()
		var t1 := float(m.get("mission_t"))
		await _wait(0.6)
		_check("%s: the clock runs again" % where, float(m.get("mission_t")) > t1 + 0.1)
		# (the Developer's LASERJAGD notes 2026-10-21 #3: after the note the laser alarm loop played on and on: the
		# unpause un-paused every primed alarm. Any alarm the cockpit's alarm level doesn't call for is held paused.)
		var au = m.get("audio")
		if au != null and au.get("_bk") != null:
			var bk = au.get("_bk")
			var lv := int(au.get("_f_level"))
			var stray: Array = []
			for k in bk.get("_alarms"):
				var al := (bk.get("_alarms") as Dictionary)[k] as AudioStreamPlayer
				var want: bool = (lv == 1 and k == "caution") or (lv == 2 and k == "warning") or (lv >= 3 and (k == "exposed" or k == "blocked"))
				if not want and not al.stream_paused:
					stray.append(k)
			_check("%s: no laser alarm loop left playing after the pause" % where, stray.is_empty(), "level %d, playing %s" % [lv, stray])
	if _in("main.tscn") and Game.player != null:
		_check("%s: the player's input is back as it was" % where, Game.player.input_enabled == input_before, str(input_before))
	# Cancel: Delete, Esc: nothing written.
	var n_before := _dirs().size()
	await _key(KEY_DELETE)
	_check("%s: Delete again" % where, BugNote.is_open)
	await _type("x")
	await _key(KEY_ESCAPE)
	await _wait(0.2)
	_check("%s: CANCEL wrote nothing" % where, not BugNote.is_open and _dirs().size() == n_before)
	if solo_pause:
		_check("%s: unpaused after cancel" % where, not tree.paused)
	return folder


func _dirs() -> Array:
	var g := ProjectSettings.globalize_path(BugNote.dir)
	return Array(DirAccess.get_directories_at(g)) if DirAccess.dir_exists_absolute(g) else []


func _flag_count() -> int:
	if not FileAccess.file_exists(DevFlags.log_path):
		return 0
	return FileAccess.get_file_as_string(DevFlags.log_path).split("\n", false).size()


func _last_flag() -> Dictionary:
	var ls := FileAccess.get_file_as_string(DevFlags.log_path).split("\n", false)
	var d = JSON.parse_string(ls[-1]) if not ls.is_empty() else null
	return d if d is Dictionary else {}


func _files(where: String, folder: String, flagged: bool) -> void:
	var g := ProjectSettings.globalize_path(folder)
	var names := Array(DirAccess.get_files_at(g))
	print("BUGNOTE TEST %s files: %s" % [where, names])
	var note := FileAccess.get_file_as_string(folder.path_join("note.txt"))
	_check("%s: note.txt has the text and the context" % where, note.contains("Hi saw the wingman") and note.contains("Version:") and note.contains("Build:")
		and note.contains("Mission:") and note.contains("Multiplayer:"))
	if _in("main.tscn"):
		_check("%s: note.txt has the mission time and beat" % where, note.contains("Mission time:") and note.contains("Beat:"))
	if flagged:
		_check("%s: note.txt lists the flagged line" % where, note.contains("Voice line flagged"))
	var js = JSON.parse_string(FileAccess.get_file_as_string(folder.path_join("state.json")))
	_check("%s: state.json parses" % where, js is Dictionary)
	if js is Dictionary:
		var want := ["version", "net", "settings", "perf"]
		if _in("main.tscn"):
			want += ["mission", "player", "wing", "beta", "story", "lasers", "radio"]
		elif _in("chibi_lobby.tscn"):
			want += ["iso"]
		var missing := want.filter(func(k): return not js.has(k) or (k != "version" and js[k] is String))
		_check("%s: state.json sections" % where, missing.is_empty(), "missing %s" % str(missing))
		var settings_txt := JSON.stringify(js.get("settings", {}))
		_check("%s: secret settings keys left out" % where, not settings_txt.contains("duck_token") and not settings_txt.contains("openrouter_key")
			and settings_txt.contains("bugnote_marker"))
		if _in("main.tscn"):
			_check("%s: player / wing / BETA filled" % where, (js["player"] as Dictionary).has("pos") and (js["player"] as Dictionary).has("propellant")
				and js["wing"] is Array and (js["beta"] as Dictionary).has("alive_by_kind"), "wing %d" % (js["wing"] as Array).size() if js["wing"] is Array else "")
			_check("%s: radio recent lines" % where, (js["radio"] as Dictionary).has("recent"))
	var tail := FileAccess.get_file_as_string(folder.path_join("log_tail.txt"))
	_check("%s: log_tail.txt" % where, tail.split("\n").size() > 10 and tail.contains("BUGNOTE"), "%d lines" % tail.split("\n").size())
	_check("%s: log tail capped" % where, tail.split("\n", false).size() <= BugNote.LOG_LINES + 1)
	if DisplayServer.get_name() == "headless":
		_check("%s: screenshot skipped headless (said so)" % where, not names.has("screenshot.png") and note.contains("skipped"))
	else:
		_check("%s: screenshot.png" % where, names.has("screenshot.png"))
	# The zip: the same files, one to send.
	var zp := folder + ".zip"
	_check("%s: the zip" % where, FileAccess.file_exists(zp), ProjectSettings.globalize_path(zp))
	var texts := {}
	for fn in names:
		texts[fn] = FileAccess.get_file_as_bytes(folder.path_join(fn)).get_string_from_utf8() if fn.ends_with(".txt") or fn.ends_with(".json") else ""
	var z := ZIPReader.new()
	if z.open(ProjectSettings.globalize_path(zp)) == OK:
		var zf := Array(z.get_files()).filter(func(f): return not String(f).ends_with("/"))
		_check("%s: the zip holds every file" % where, zf.size() == names.size(), str(zf))
		for f in zf:
			texts["zip:" + f] = z.read_file(f).get_string_from_utf8() if not f.ends_with(".png") else ""
		z.close()
	var leaks: Array = []
	for fn in texts:
		for bad in _forbidden():
			if bad != "" and String(texts[fn]).contains(bad):
				leaks.append("%s has %s" % [fn, bad.left(14) + "..."])
	_check("%s: no secrets / IPs / home folder in any file or the zip" % where, leaks.is_empty(), str(leaks))
	_check("%s: redaction marks present" % where, note.contains("[REDACTED]") and note.contains("<HOME>") and note.contains("[IP]"))


func _sortie() -> void:
	var ok := await _until(func(): return _in("main.tscn") and Game.radio != null and is_instance_valid(Game.radio) and Game.radio.t > 3.0 and Game.player != null, 120.0)
	_check("a solo sortie came up", ok)
	if not ok:
		return
	_check("solo", not Net.online())
	await _seed()
	await _note_cycle("sortie", true)
	# Delete over the Esc menu's pause: stays paused after.
	var pm = _scene().get("pause_menu")
	if pm != null:
		pm.open()
		await _wait(0.2)
		await _key(KEY_DELETE)
		_check("over the Esc menu: open, not its pause", BugNote.is_open and not BugNote.inst.paused_by_me)
		await _key(KEY_ESCAPE)
		_check("over the Esc menu: still paused under it", get_tree().paused and pm.is_open)
		pm.close()
		await _wait(0.2)
		_check("the Esc menu closed: running", not get_tree().paused)
	await _second_note("sortie")
	_debug_file("sortie", ["WHEN / WHERE", "PLAYER", "Position:", "Health:", "Propellant:", "Weapons:", "VIEW", "Camera:", "WING", "BETA", "Nearest of each class",
		"Herds:", "LASER-CLASS / CEILING", "OBJECTIVES", "PERFORMANCE", "1% low", "Draw calls", "EVENTS", "RADIO", "ENGINE LOG", "Mission time:", "Sortie:"])
	_unseed()
	_bench()


## Delete at set mission times, in whatever the mission is doing then (a windowed run: the real
## screenshot too). Each press: how long the open took, the BETA on the player, SAVE, close.
func _at() -> void:
	var ok := await _until(func(): return _in("main.tscn") and Game.player != null, 200.0)
	_check("a mission came up", ok)
	if not ok:
		return
	for t in at_times:
		var tt := float(t)
		await _until(func(): return _in("main.tscn") and float(_scene().get("mission_t")) >= tt, 3600.0)
		if not _in("main.tscn"):
			return
		var m := _scene()
		var sw = m.get("swarm")
		var cling := 0
		if sw != null and Game.player != null:
			cling = ((sw.latched as Dictionary).get(Game.player.slot, []) as Array).size()
		var t0 := Time.get_ticks_usec()
		await _key(KEY_DELETE)
		var ms := (Time.get_ticks_usec() - t0) / 1000.0
		var opened := BugNote.is_open
		_check("at %.1f: Delete opened the note" % tt, opened, "(%.0f ms, %d clinging)" % [ms, cling])
		if not opened:
			continue
		var bn: BugNote = BugNote.inst
		bn._text.text = "auto note at %.1f (--bugnote-at)" % tt
		var folder := bn.save()
		bn.close()
		print("BUGNOTE AT %.1f: open %.0f ms, %d BETA clinging on you, alive %d, saved %s" % [tt, ms, cling,
			(sw.creatures as Array).size() if sw != null else -1, folder])
		await _wait(0.3)


func _lounge() -> void:
	var ok := await _until(func(): return _in("chibi_lobby.tscn"), 60.0)  # (the iso base: the old lounge retired 2026-11-16)
	_check("the base came up", ok)
	if not ok:
		return
	await _wait(0.6)
	var l := _scene()
	if not Pilots.has_pilot():
		Pilots.create("SAKURA", "BLOSSOM", Chibi.default_look())
	if l.has_method("_close_panel"):
		l._close_panel()
	if l.has_method("_enter_pilot"):
		l._enter_pilot()
	await _wait(1.5)
	await _seed()
	await _note_cycle("lounge", false)
	await _second_note("lounge")
	_debug_file("lounge", ["WHEN / WHERE", "ISO BASE", "PERFORMANCE", "EVENTS", "SCENE", "ENGINE LOG"])
	_unseed()


func _mp() -> void:
	var ok := await _until(func(): return _in("main.tscn") and Net.online() and Game.player != null and float(_scene().get("mission_t")) > 3.0, 200.0)
	_check("a multiplayer sortie came up (%s)" % Net.role, ok)
	if not ok:
		return
	var m := _scene()
	var input_before: bool = Game.player.input_enabled
	await _key(KEY_DELETE)
	_check("mp: Delete opened the window", BugNote.is_open)
	if not BugNote.is_open:
		return
	var bn: BugNote = BugNote.inst
	_check("mp: the tree NOT paused", not get_tree().paused and not bn.paused_by_me)
	_check("mp: the player's controls held", not Game.player.input_enabled and bn.held_input)
	var t0 := float(m.get("mission_t"))
	await _wait(0.6)
	_check("mp: the shared clock runs on", float(m.get("mission_t")) > t0 + 0.2, "%.2f -> %.2f" % [t0, float(m.get("mission_t"))])
	await _type("Hi mp")
	await _key(KEY_ENTER, 0, true)
	await _wait(0.3)
	var folder := bn.last_folder
	_check("mp: saved", folder != "" and FileAccess.file_exists(folder.path_join("state.json")), folder)
	if folder != "":
		var js = JSON.parse_string(FileAccess.get_file_as_string(folder.path_join("state.json")))
		var net: Dictionary = js.get("net", {}) if js is Dictionary else {}
		_check("mp: the snapshot says MP", bool(net.get("online", false)) and String(net.get("role", "")) == Net.role, str(net))
		var note := FileAccess.get_file_as_string(folder.path_join("note.txt"))
		_check("mp: the note says it wasn't paused", note.contains("NOT paused"))
		var dbg := FileAccess.get_file_as_string(BugNote.debug_file())
		_check("mp: player-debug.txt has the report with the MP section", dbg.contains("REPORT #1") and dbg.contains("MULTIPLAYER") and dbg.contains("Role: " + Net.role)
			and dbg.contains("NOT paused") and dbg.contains("Hi mp"))
		_check("mp: no IPs in player-debug.txt", not _rx_ip().search(dbg.replace("127.0.0.1", "").replace("0.0.0.0", "")) and dbg.contains("slot"))
		_keep_sample("mp")
	await _key(KEY_ESCAPE)
	_check("mp: closed, controls back as they were", not BugNote.is_open and Game.player.input_enabled == input_before)


## Saved reports, closing the game (scripts/bug_quit.gd): couldn't / try again / refused / closed while sending / the menu's offer
## / after a crash / CANCEL and QUIT WITHOUT SENDING / no connection / off.
func _send() -> void:
	_check("send: an address", BugSend.parse_dsn("https://abc123@o1.ingest.de.sentry.io/42") == {"url": "https://o1.ingest.de.sentry.io/api/42/envelope/", "key": "abc123"})
	_check("send: no plain http off this PC", BugSend.parse_dsn("http://abc@example.com/1").is_empty() and BugSend.parse_dsn("").is_empty() and BugSend.parse_dsn("junk").is_empty())
	_check("send: the stand-in server is set", BugSend.available() and String(BugSend.target().get("url", "")).begins_with("http://127.0.0.1"), "(run tools/bug_send_test.py)")
	if not BugSend.available():
		return
	var ok := await _until(func(): return _scene() != null, 60.0)
	await _wait(3.0)
	_check("send: a scene came up", ok, BugNote.inst._where())
	BugSend.forget(BugSend.unsent())  # (from an empty outbox: the first menu may have put by earlier test runs' crash reports)
	Crash.crash_reports.clear()  # (and none of theirs in the menu's crash offer: step 4 makes its own)
	await _seed()
	var bn: BugNote = BugNote.inst
	var q: BugQuit = BugQuit.inst
	var closed := [0]  # (how often the game would have closed)
	var then := func(): closed[0] += 1
	# 0. Nothing saved: it just closes.
	BugQuit.leave(then)
	_check("close: nothing saved, not asked", closed[0] == 1 and not BugQuit.is_open)
	_check("close: the window's X is ours", not get_tree().auto_accept_quit)
	# 1. Two reports; the server is down (503): it says so, TRY AGAIN, 200. One upload, not two.
	await _send_open("send one key=%s peer %s v6 fe80:1:2:3:4:5:6:7 and 2a00:23c7::1f host myname.duckdns.org" % [FAKE_OR, FAKE_IP2], false)
	await _send_shot("edit", "The wingman's gun fired through the hangar wall.")
	_check("send: the notice", bn._priv.text == BugNote.PRIVACY_SEND)
	bn.save()
	await _send_shot("saved")
	_check("send: saved, not sent", bn._saved_page.visible and bn._saved_label.text.contains("When you close the game") and BugSend.unsent().size() == 1)
	bn.close()
	await _send_open("send two\nits second line", true)
	bn.save()
	bn.close()
	_check("send: two put by, none offered on the menu yet", BugSend.notes().size() == 2 and BugSend.left_over().is_empty())
	BugQuit.leave(then)
	await _wait(0.3)
	_check("close: asks", BugQuit.is_open and q._line.text == "You saved 2 bug reports. Send them to the Developer?" and q._list.text.contains("send two") and not q._list.text.contains("second line")
		and not q._list.text.contains(FAKE_OR), q._list.text)
	_check("close: CANCEL is the one a stray Enter presses", q._btns["CANCEL"].has_focus())
	q._list.text = "-  The wingman's gun fired through the hangar wall.\n-  Radio talks over the briefing." if DisplayServer.get_name() != "headless" else q._list.text
	await _send_shot("close")
	q._btns["SEND AND QUIT"].pressed.emit()
	_check("close: says sending", q._line.text == "Sending..." and q._btns["QUIT NOW"].visible and not q._btns["SEND AND QUIT"].visible)
	var r: Array = await BugSend.inst.finished
	_check("close: 503 = couldn't, worth trying again", r[1] == BugSend.LATER and (r[0] as Array).size() == 2 and q._btns["TRY AGAIN"].visible and BugSend.unsent().size() == 2, q._line.text)
	await _send_shot("couldnt")
	q._btns["TRY AGAIN"].pressed.emit()
	r = await BugSend.inst.finished
	_check("close: try again = sent, both", r[1] == BugSend.SENT and q._line.text.begins_with("Sent") and BugSend.unsent().is_empty(), q._line.text)
	await _wait(2.0)
	_check("close: sent, then the game closes", closed[0] == 2 and not BugQuit.is_open)
	# 2. Refused (400): never offered again. With a screenshot.
	await _send_open("send three", true)
	bn.save()
	bn.close()
	BugQuit.leave(then)
	_check("close: one report", q._line.text.begins_with("You saved a bug report."), q._line.text)
	q._btns["SEND AND QUIT"].pressed.emit()
	r = await BugSend.inst.finished
	_check("close: 400 = refused, dropped, the copy kept", r[1] == BugSend.REFUSED and BugSend.unsent().is_empty() and FileAccess.file_exists(String(r[0][0]).path_join("note.txt")), q._line.text)
	q._btns["QUIT"].pressed.emit()
	_check("close: QUIT closes it", closed[0] == 3 and not BugQuit.is_open)
	# 3. QUIT NOW while it sends, told to wait (429): the next launch's menu offers it, SEND.
	await _send_open("", true)
	bn.save()
	bn.close()
	BugQuit.leave(then)
	_check("close: nothing typed is said", q._list.text.contains("(nothing typed)"), q._list.text)
	q._btns["SEND AND QUIT"].pressed.emit()
	q._btns["QUIT NOW"].pressed.emit()
	_check("close: QUIT NOW closes at once", closed[0] == 4 and not BugQuit.is_open)
	r = await BugSend.inst.finished
	_check("close: 429 = later", r[1] == BugSend.LATER and BugSend.unsent().size() == 1)
	var rec := BugSend._record(r[0][0])
	rec["launch"] = "an earlier one"
	var rf := FileAccess.open(BugSend._rec_path(r[0][0]), FileAccess.WRITE)
	rf.store_string(JSON.stringify(rec))
	rf.close()
	get_tree().change_scene_to_file("res://menu.tscn")
	await _until(func(): return _in("menu.tscn") and not _scene().find_children("*", "HBoxContainer", true, false).filter(func(x): return x is BugSend.Banner).is_empty(), 30.0)
	var found: Array = _scene().find_children("*", "HBoxContainer", true, false).filter(func(x): return x is BugSend.Banner) if _in("menu.tscn") else []
	_check("send: the menu offers it", found.size() == 1)
	if found.is_empty():
		return
	var b: BugSend.Banner = found[0]
	await _wait(2.0)
	await _send_shot("banner")
	_check("send: the menu's offer", b._line.text == "1 bug report wasn't sent.", b._line.text)
	await _wait(1.3)  # (the stand-in's Retry-After: 1)
	b._btns[0].pressed.emit()
	r = await BugSend.inst.finished
	await get_tree().process_frame
	_check("send: the menu's SEND = sent", r[1] == BugSend.SENT and BugSend.unsent().is_empty() and b._line.text.begins_with("Sent"), b._line.text)
	b.queue_free()
	# 4. After a crash the menu has SEND REPORT: couldn't, TRY AGAIN, sent; not offered again.
	var cr := Crash.dir.path_join("report_bugsend_%d.txt" % OS.get_process_id())
	var cf := FileAccess.open(cr, FileAccess.WRITE)
	cf.store_string("TSF PROTOTYPE  -  CRASH REPORT\nThe session below did not shut down cleanly.\n\nVersion: 0.6.9-alpha (build abc1234)\nMods: none\nSession: 1\n"
		+ "Last scene: res://main.tscn\nMission: line_cull\nNetwork: solo\nPilot: HOTDOG\n\nOS: Windows 10\nCPU: a cpu\nGPU: a gpu\n\n--- Session log tail ---\n"
		+ "key=%s token %s pw %s peer %s file C:\\Users\\Someone\\Desktop\\x.txt %s\n" % [FAKE_OR, FAKE_DUCK, FAKE_PW, FAKE_IP2, FAKE_EL])
	cf.close()
	Crash.crash_report = cr
	var offer := await _menu_offer()
	_check("send: after a crash the menu has SEND REPORT", offer != null)
	if offer != null:
		await _wait(1.0)
		await _send_shot("crash")
		_click(offer._send_b)  # (a real click: nothing on the menu may lie over it)
		await get_tree().process_frame
		var hov := get_viewport().gui_get_hovered_control()
		_check("send: it says sending", offer._line.visible and offer._line.text == "Sending..." and not offer._send_b.visible,
			"the button at %s, the mouse on %s" % [offer._send_b.get_global_rect(), hov.get_path() if hov else "nothing"])
		if not offer._line.visible:
			return
		r = await BugSend.inst.finished
		_check("send: the crash report couldn't go", r[1] == BugSend.LATER and offer._send_b.visible and offer._send_b.text == "TRY AGAIN", offer._line.text)
		_check("send: kept for next time", BugSend.unsent() == [cr] and not BugSend.crash_to_offer())
		offer._send_b.pressed.emit()
		r = await BugSend.inst.finished
		_check("send: the crash report went", r[1] == BugSend.SENT and offer._line.text.begins_with("Sent") and BugSend.unsent().is_empty() and FileAccess.file_exists(cr), offer._line.text)
		_check("send: not offered again", not BugSend.crash_to_offer() and await _menu_offer() == null)
	BugSend.crash_done = false
	Crash.delete_report(cr)
	# 5. The window's X asks; CANCEL: back to the game, still put by. QUIT WITHOUT SENDING: nothing goes, the copy kept.
	await _send_open("left alone", false)
	var kept := bn.save()
	bn.close()
	get_tree().root.close_requested.emit()
	await _wait(0.3)
	_check("close: the window's X asks", BugQuit.is_open)
	await _key(KEY_DELETE)
	_check("close: no bug note over it", not BugNote.is_open)
	q._btns["CANCEL"].pressed.emit()
	_check("close: CANCEL", not BugQuit.is_open and closed[0] == 4 and BugSend.unsent().size() == 1 and not get_tree().paused)
	BugQuit.leave(then)
	q._btns["QUIT WITHOUT SENDING"].pressed.emit()
	await _wait(1.0)
	_check("close: QUIT WITHOUT SENDING sends nothing, the copy kept", closed[0] == 5 and BugSend.unsent().is_empty() and FileAccess.file_exists(kept.path_join("note.txt")))
	# 6. No connection at all; the menu's DON'T SEND.
	var was := BugSend._target
	BugSend._target = BugSend.parse_dsn("http://k@127.0.0.1:9/1")
	await _send_open("no connection", false)
	bn.save()
	bn.close()
	BugQuit.leave(then)
	q._btns["SEND AND QUIT"].pressed.emit()
	r = await BugSend.inst.finished
	_check("close: no connection = later", r[1] == BugSend.LATER and BugSend.unsent().size() == 1)
	q._btns["QUIT"].pressed.emit()
	Crash.session_id += "x"  # (a launch later)
	b = BugSend.Banner.new()
	add_child(b)
	b._btns[1].pressed.emit()
	_check("send: DON'T SEND forgets it, the copy kept", BugSend.unsent().is_empty() and not b.visible and FileAccess.file_exists(String(r[0][0]).path_join("note.txt")))
	b.queue_free()
	Crash.session_id = Crash.session_id.trim_suffix("x")
	# 7. Off (no address): saved on this PC, never asked.
	BugSend._target = {}
	await _send_open("off", false)
	_check("send: off = the old notice", bn._priv.text == BugNote.PRIVACY)
	bn.save()
	bn.close()
	BugQuit.leave(then)
	_check("close: off, not asked", closed[0] == 7 and not BugQuit.is_open and BugSend.unsent().is_empty(), str(closed[0]))
	BugSend._target = was
	_unseed()


func _click(b: Button) -> void:
	if DisplayServer.get_name() == "headless":  # (its screen is 64 pixels wide: the button's off it)
		b.pressed.emit()
		return
	var at := b.get_global_rect().get_center()
	var mv := InputEventMouseMotion.new()
	mv.position = at
	mv.global_position = at
	get_viewport().push_input(mv, true)
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		e.position = at
		e.global_position = at
		get_viewport().push_input(e, true)


## A fresh menu's crash offer (null: none).
func _menu_offer() -> BugSend.CrashOffer:
	var old := _scene()
	get_tree().change_scene_to_file("res://menu.tscn")
	await _until(func(): return _scene() != null and _scene() != old and _in("menu.tscn") and _scene().get("crash_banner") != null, 30.0)
	await get_tree().process_frame
	for c in _scene().get("crash_banner").get_children():
		if c is BugSend.CrashOffer:
			return c
	return null


func _send_one() -> void:
	var ok := await _until(func(): return _in("main.tscn") and Game.player != null, 120.0)
	_check("sendone: a sortie came up", ok and BugSend.available(), str(BugSend.target().get("url", "(no --bugsend-dsn)")))
	if not ok or not BugSend.available():
		return
	await _wait(2.0)
	await _send_open("Test report. If you can read this in Sentry, it works.", false)
	var shot := OS.get_environment("BUGSEND_SHOT")
	if shot != "":
		BugNote.inst._img = Image.load_from_file(shot)
	BugNote.inst.save()
	BugNote.inst.close()
	BugQuit.leave(func(): pass)
	BugQuit.inst._btns["SEND AND QUIT"].pressed.emit()
	var r: Array = await BugSend.inst.finished
	_check("sendone: it arrived", r[1] == BugSend.SENT, BugQuit.inst._line.text)


## (windowed) The window as it looks: user://bug_snapshots_test/send_<name>.png. `text` instead of the typed note meanwhile.
func _send_shot(shot_name: String, text := "") -> void:
	if DisplayServer.get_name() == "headless":
		return
	var t: TextEdit = BugNote.inst._text
	var was := t.text
	t.text = text if text != "" else was
	await _wait(0.5)
	get_viewport().get_texture().get_image().save_png(BugNote.dir.path_join("send_%s.png" % shot_name))
	t.text = was


func _send_open(text: String, shot: bool) -> void:
	await _key(KEY_DELETE)
	var bn: BugNote = BugNote.inst
	bn._text.text = text
	if shot:  # (headless draws nothing: a stand-in frame)
		bn._img = Image.create(2560, 1440, false, Image.FORMAT_RGBA8)
		for i in 60:
			bn._img.fill_rect(Rect2i(i * 40, i * 20, 300, 200), Color.from_hsv(i / 60.0, 0.7, 0.8))


## A second note (Delete, type, Ctrl+Enter, Esc): REPORT #2 in player-debug.txt.
func _second_note(where: String) -> void:
	await _key(KEY_DELETE)
	_check("%s: Delete for a second note" % where, BugNote.is_open)
	if not BugNote.is_open:
		return
	var bn: BugNote = BugNote.inst
	bn._text.insert_text_at_caret("second note: line one\nline two (multi-line) %s" % FAKE_EL)
	await _key(KEY_ENTER, 0, true)
	await _wait(0.3)
	_check("%s: the second note saved as report #2" % where, bn.last_report_n == 2, "#%d" % bn.last_report_n)
	await _key(KEY_ESCAPE)
	_check("%s: closed after the second note" % where, not BugNote.is_open)


## player-debug.txt: the test file (never the real one), one session header, two entries, the
## sections, no secrets.
func _debug_file(where: String, want: Array) -> void:
	var p := BugNote.debug_file()
	print("BUGNOTE TEST %s player-debug.txt: %s" % [where, p])
	var real_dev := ProjectSettings.globalize_path("user://" + BugNote.DEBUG_FILE)
	var real_exe := OS.get_executable_path().get_base_dir().path_join(BugNote.DEBUG_FILE)
	var home := BugNote._base(true)  # (--bugnote-home=<dir>: as a build in that folder)
	if home != "":
		_check("%s: the reports are in the game's bugreports folder" % where, p.begins_with(home.path_join("bugreports/player-debug_")) and BugNote.dir == home.path_join("bugreports"), p)
	else:
		_check("%s: player-debug.txt is the test file" % where, p != real_dev and p != real_exe and p.contains("test_saves"), p)
	_check("%s: player-debug.txt exists" % where, FileAccess.file_exists(p))
	var t := FileAccess.get_file_as_string(p)
	_check("%s: one session header" % where, t.count("PLAYER DEBUG  -  SESSION") == 1, "%d" % t.count("PLAYER DEBUG  -  SESSION"))
	for k in ["Game ", "Commit ", "OS ", "CPU ", "GPU ", "GPU driver", "Graphics ", "RENDER RESOLUTION", "Audio ", "Input "]:
		if not t.contains(k):
			_check("%s: header has %s" % [where, k], false)
	_check("%s: REPORT #1 and #2, in order" % where, t.contains("REPORT #1 ") and t.contains("REPORT #2 ") and t.find("REPORT #1 ") < t.find("REPORT #2 ")
		and not t.contains("REPORT #3 "))
	var e2 := t.substr(t.find("REPORT #2 "))
	var missing: Array = []
	for k in want + ["NOTE (typed by the player)", "Screenshot:", "Multiplayer:", "(end of report)"]:
		if not e2.contains(k):
			missing.append(k)
	_check("%s: report #2 has its sections" % where, missing.is_empty(), "missing %s" % str(missing))
	_check("%s: the multi-line note kept its lines" % where, e2.contains("  | second note: line one\n  | line two"))
	_check("%s: report #1 has the first note" % where, t.contains("Hi saw the wingman"))
	_check("%s: plain text, not a JSON dump" % where, not t.contains("\"alive_by_kind\""))
	var leaks: Array = []
	for bad in _forbidden():
		if bad != "" and t.contains(bad):
			leaks.append(bad.left(14) + "...")
	_check("%s: no secrets / IPs / home folder in player-debug.txt" % where, leaks.is_empty(), str(leaks))
	var bn: BugNote = BugNote.inst
	bn.open_folder()  # (tests: prints, never opens a window)
	_keep_sample(where)


func _keep_sample(where: String) -> void:
	var dst := BugNote.dir.path_join("player-debug-sample-%s.txt" % where)
	var f := FileAccess.open(dst, FileAccess.WRITE)
	if f:
		f.store_string(FileAccess.get_file_as_string(BugNote.debug_file()))
		f.close()
	print("BUGNOTE TEST %s sample kept: %s" % [where, ProjectSettings.globalize_path(dst)])


func _rx_ip() -> RegEx:
	var r := RegEx.new()
	r.compile("\\b(?:\\d{1,3}\\.){3}\\d{1,3}\\b")
	return r


## The event ring's cost: a frame (the frame-time write), an event (new / merged), the 4 Hz poll.
func _bench() -> void:
	var el: EventLog = EventLog.node
	if el == null:
		_check("EventLog running", false)
		return
	var n := 20000
	var t0 := Time.get_ticks_usec()
	for i in n:
		el._process(0.0)
	var per_frame := (Time.get_ticks_usec() - t0) / float(n)
	t0 = Time.get_ticks_usec()
	for i in n:
		EventLog.add(EventLog.NOTE, "bench", "x")
	var per_add := (Time.get_ticks_usec() - t0) / float(n)
	t0 = Time.get_ticks_usec()
	for i in n:
		EventLog.damage("torso", 1.0, "bench", 0.5)
	var per_merge := (Time.get_ticks_usec() - t0) / float(n)
	t0 = Time.get_ticks_usec()
	for i in 2000:
		el._poll()
	var per_poll := (Time.get_ticks_usec() - t0) / 2000.0
	print("EVENTLOG BENCH frame %.3f us   event %.3f us   merged event %.3f us   poll (4 Hz) %.2f us  = %.4f ms per second at 144 fps" % [per_frame, per_add, per_merge, per_poll,
		(per_frame * 144.0 + per_poll * 4.0) / 1000.0])
	_check("the event ring is cheap (frame < 5 us, poll < 200 us)", per_frame < 5.0 and per_poll < 200.0, "%.3f / %.2f us" % [per_frame, per_poll])
	EventLog.clear()
