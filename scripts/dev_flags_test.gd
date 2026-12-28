extends Node
## The DEV FLAG key's test (scripts/dev_flags.gd), --devflags-test=<mode>. Writes only
## user://test_dev_flags.jsonl. Prints DEVFLAGS TEST <mode>: PASS / FAIL and quits.
## A plain flag goes through the BUG NOTE (scripts/bug_note.gd): Delete opens it (capturing the
## lines on the air at the press), FLAG THIS VOICE LINE ticked, Ctrl+Enter saves, Esc closes.
##   radio     (in a mission: the menu launches one) a call on the air (its callsign clip + body
##             files), a plain take flagged ~1 s AFTER it ended (the late press), Shift+Delete
##             cycled to the LINE reason, and a press with nothing on the air ("no line")
##   off       with --no-devflags: a line on the air, Delete pressed: the bug note has no flag
##             box, nothing logged, no toast
##   briefing  with --briefing-test=<mission>:<dir>: Delete during the first briefing line

var mode := ""
var _fails: Array = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if DevFlags.log_path.begins_with("user://test"):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(DevFlags.log_path))
	_run.call_deferred()


func _run() -> void:
	print("DEVFLAGS TEST %s: features template=%s editor=%s debug=%s release=%s -> on %s, log %s" % [mode,
		OS.has_feature("template"), OS.has_feature("editor"), OS.has_feature("debug"), OS.has_feature("release"), DevFlags.on,
		ProjectSettings.globalize_path(DevFlags.log_path)])
	match mode:
		"radio":
			await _radio()
		"off":
			await _off()
		"briefing":
			await _briefing()
		_:
			_fails.append("unknown mode " + mode)
	_finish()


func _finish() -> void:
	for f in _fails:
		print("DEVFLAGS TEST FAIL: ", f)
	print("DEVFLAGS TEST %s: %s" % [mode, "PASS" if _fails.is_empty() else "FAIL"])
	get_tree().quit(0 if _fails.is_empty() else 1)


func _check(what: String, ok: bool, detail := "") -> void:
	print("DEVFLAGS TEST %s %s %s" % ["ok  " if ok else "FAIL", what, detail])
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


func _key(code: int, shift := false, ctrl := false) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.pressed = true
	e.shift_pressed = shift
	e.ctrl_pressed = ctrl
	Input.parse_input_event(e)
	var u: InputEventKey = e.duplicate()
	u.pressed = false
	Input.parse_input_event(u)
	await get_tree().process_frame
	await get_tree().process_frame


## Shift+Delete: the quick key. Plain: Delete -> the BUG NOTE, the box ticked, Ctrl+Enter, Esc.
func _press(shift := false) -> void:
	await _key(KEY_DELETE, shift)
	if shift:
		return
	if not BugNote.is_open:
		_check("Delete opened the BUG NOTE", false)
		return
	var bn: BugNote = BugNote.inst
	if bn._flag_box.visible:
		bn._text.insert_text_at_caret("dev flag test")
		bn.flag_check.button_pressed = true
		await _key(KEY_ENTER, false, true)
		await _wait(0.2)
	await _key(KEY_ESCAPE)
	_check("the BUG NOTE closed", not BugNote.is_open)


func _entries() -> Array:
	var out := []
	if not FileAccess.file_exists(DevFlags.log_path):
		return out
	for ln in FileAccess.get_file_as_string(DevFlags.log_path).split("\n", false):
		var d = JSON.parse_string(ln)
		if d is Dictionary:
			out.append(d)
	return out


func _last() -> Dictionary:
	var es := _entries()
	return es[-1] if not es.is_empty() else {}


func _line_in(e: Dictionary, id: String) -> Dictionary:
	for l in e.get("lines", []):
		if String(l["id"]) == id:
			return l
	return {}


func _radio_up() -> Radio:
	var ok := await _until(func(): return Game.radio != null and is_instance_valid(Game.radio) and Game.radio.t > 2.0, 90.0)
	return Game.radio if ok else null


## A recorded line by `speaker` (a call with its body clip, or a plain take), short enough.
func _pick(r: Radio, call: bool) -> String:
	var ids := r.EVENTS.keys()
	ids.sort()
	for sp in ["CP", "01", "02", "03"]:
		if not r.speaker_ok(sp) or PilotGen.covers(sp):
			continue
		for id in ids:
			if String(r.EVENTS[id][0]) != sp or r.story_blocks(id) or r.tier(id) == 0:
				continue
			if call:
				if r.CALLS.has(id) and r._call(id)[0] != null:
					var s: AudioStream = r._call(id)[0]
					if s.get_length() > 1.5 and s.get_length() < 6.0:
						return id
			elif not r.CALLS.has(id) and r._take_path(id) != "":
				var len := r.line_length(id)
				if len > 1.5 and len < 5.0:
					return id
	return ""


func _air(r: Radio, id: String) -> bool:
	r.purge()
	r.cut()
	r.event(id, true, true)
	return await _until(func(): return not r.current.is_empty() and String(r.current[0]) == id and r._player.playing, 6.0)


func _radio() -> void:
	var r := await _radio_up()
	if r == null:
		_check("a mission's radio came up", false)
		return
	_check("dev flags on, quick key (not an export: no 'template' feature)", DevFlags.on and DevFlags.quick)
	# 1. A call on the air: its callsign clip and body.
	var cid := _pick(r, true)
	_check("picked a call", cid != "", cid)
	if cid != "" and await _air(r, cid):
		await _wait(0.4)
		await _press()
		var e := _last()
		var l := _line_in(e, cid)
		var files: Array = l.get("files", [])
		var body := "res://audio/radio/body/%s.wav" % cid
		_check("call flagged while audible", not l.is_empty() and bool(l["audible"]), str(l.get("files", [])))
		_check("call: body file", files.has(body), body)
		_check("call: callsign clip file", files.any(func(f): return String(f).begins_with("res://audio/radio/cs/")))
		_check("call: speaker / voice / text", String(l.get("speaker", "")) != "" and String(l.get("voice", "")) != "" and String(l.get("en", "")) != "",
			"%s %s %s" % [l.get("speaker_name", ""), l.get("voice", ""), l.get("en", "")])
		_check("call: context", String(e.get("context", {}).get("mission", "")) != "" and e.has("build") and e.has("wall"), str(e.get("context", {})))
	elif cid != "":
		_check("call went on the air", false, cid)
	# 2. A plain take, flagged ~1.2 s after its audio ended (the late press).
	var pid := _pick(r, false)
	_check("picked a plain take", pid != "", pid)
	if pid != "" and await _air(r, pid):
		var take: AudioStream = r._player.stream
		await _until(func(): return not r._player.playing or r._player.stream != take, 10.0)
		r.purge()
		await _wait(1.2)
		await _press()
		var l := _line_in(_last(), pid)
		_check("late press catches the ended line", not l.is_empty() and not bool(l["audible"]) and float(l["ended_s_ago"]) > 0.8 and float(l["ended_s_ago"]) <= 3.0,
			"ended %s s ago" % l.get("ended_s_ago", "?"))
		_check("plain take: its file", (l.get("files", []) as Array).has(r._take_path(pid)), str(l.get("files", [])))
	elif pid != "":
		_check("plain take went on the air", false, pid)
	# 3. Shift+Delete, then again: the reason cycles VOICE -> LINE; written once it settles.
	var n := _entries().size()
	await _press(true)
	await _press(true)
	_check("reason pick waits", _entries().size() == n)
	await _wait(DevFlags.REASON_S + 0.5)
	var er := _last()
	_check("Shift+Delete x2 -> reason LINE", _entries().size() == n + 1 and String(er.get("reason", "")) == "LINE", String(er.get("reason", "")))
	# 4. Nothing on the air: a "no line" entry, with the context.
	r.purge()
	r.cut()
	DevFlags._recent.clear()
	await _press()
	var en := _last()
	_check("no line entry", bool(en.get("no_line", false)) and (en.get("lines", [1]) as Array).is_empty() and en.has("context"), str(en.get("context", {})))
	_check("toast shown", DevFlags.node._panel.visible and String(DevFlags.node._toast.text).begins_with("FLAGGED"), DevFlags.node._toast.text)
	print("DEVFLAGS TEST log: %d entries in %s" % [_entries().size(), ProjectSettings.globalize_path(DevFlags.log_path)])


func _off() -> void:
	_check("dev flags off (--no-devflags)", not DevFlags.on)
	var r := await _radio_up()
	if r == null:
		_check("a mission's radio came up", false)
		return
	var pid := _pick(r, false)
	_check("a line on the air", pid != "" and await _air(r, pid), pid)
	await _wait(0.3)
	await _press()
	await _press(true)  # (no quick key: Shift+Delete opens the BUG NOTE too)
	await _key(KEY_ESCAPE)
	await _wait(DevFlags.REASON_S + 0.5)
	_check("nothing noted", DevFlags._recent.is_empty())
	_check("no log written", not FileAccess.file_exists(DevFlags.log_path))
	_check("no toast", DevFlags.node == null or not DevFlags.node._panel.visible)
	_check("no flag box in the BUG NOTE", BugNote.inst != null and (BugNote.inst._flag_box == null or not BugNote.inst._flag_box.visible))


func _briefing() -> void:
	var ok := await _until(func(): return DevFlags._recent.any(func(x): return x["where"] == "briefing"), 150.0)
	_check("a briefing line went out", ok)
	if not ok:
		return
	var rec: Dictionary = DevFlags._recent.filter(func(x): return x["where"] == "briefing")[-1]
	await _wait(0.5)
	await _press()
	var id := String(rec["id"])
	var l := _line_in(_last(), id)
	_check("briefing line flagged", not l.is_empty() and String(l["where"]) == "briefing", id)
	_check("briefing: its file", (l.get("files", []) as Array).has("res://audio/briefing/%s.wav" % id), str(l.get("files", [])))
	_check("briefing: speaker / voice / text", String(l.get("speaker_name", "")) != "" and String(l.get("voice", "")) != "" and String(l.get("en", "")) != "",
		"%s / %s / %s" % [l.get("speaker_name", ""), l.get("voice", ""), l.get("en", "")])
	var ctx: Dictionary = _last().get("context", {})  # (the old lounge's area, or the iso base's room)
	_check("briefing: lounge context", String(ctx.get("area", "")) == "briefing" or String(ctx.get("room", "")).begins_with("briefing"), str(ctx))
