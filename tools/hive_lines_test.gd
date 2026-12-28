extends Node
## HiveLines (scripts/hive_lines.gd): the 64 clips are in the banks, and in a debug scene each of the 16 voices says its four on
## the radio (each wing pilot given each voice in turn), once each; a surge call queues behind one line, an older voice says nothing.
##   timeout 290 "$G" --headless --audio-driver Dummy --path . res://tools/hive_lines_test.tscn -- --debug-scene=hive_voxel_descent --gen-wing --radiolog
## Prints HIVE LINES PASS / FAIL.
var bad := []
var on_air := []


func _ready() -> void:
	if get_tree().current_scene != self:
		_run()
		return
	(func():  # (the scene change frees this one: a second node on the root runs the test)
		var n := Node.new()
		n.set_script(get_script())
		n.process_mode = Node.PROCESS_MODE_ALWAYS
		get_tree().root.add_child(n)
		get_tree().change_scene_to_file("res://menu.tscn")).call_deferred()


func _check(ok: bool, what: String) -> void:
	if not ok:
		bad.append(what)
		print("HIVE LINES bad: ", what)


func _run() -> void:
	var keys := []
	for g in ["m", "f"]:
		for i in range(1, 9):
			keys.append("tsf_%s%d" % [g, i])
	for k in keys:
		for s in HiveLines.SLOTS:
			var st := PilotVoice.clip(k, "line_%s.%s" % [s, k])
			_check(st != null and st.get_length() > 1.5 and st.get_length() < 8.0, "clip %s %s %s" % [k, s, st.get_length() if st != null else -1.0])
	var t0 := Time.get_ticks_msec()
	while (Game.radio == null or Game.wing.is_empty() or PilotGen.slots().is_empty()) and Time.get_ticks_msec() - t0 < 120000:
		await get_tree().process_frame
	for i in 60:
		await get_tree().process_frame
	var radio: Radio = Game.radio
	var ws: Array = Game.wing.filter(func(w): return w is Wingman and w.alive and PilotGen.covers("0%d" % w.slot))
	print("HIVE LINES wing: ", ws.map(func(w): return w.slot), " mission ", Game.mission_id)
	_check(not ws.is_empty(), "no generated wing")
	if ws.is_empty():
		return _end()
	radio.queue.clear()
	var w: Wingman = ws[0]
	var m := PilotGen.member_for_slot(w.slot)
	var was := String(m["voice"])
	for k in keys:
		m["voice"] = k
		HiveLines._said.clear()
		for s in HiveLines.SLOTS:
			radio.queue.clear()
			radio._end()
			radio._starts.fill(-100.0)  # (this test says 64 lines back to back: not the busy air it looks like)
			var t1 := radio.t
			var ok := HiveLines.say(w, s)
			_check(ok, "%s %s say" % [k, s])
			if not ok:
				print("  crisis %s closed %s mourning %s story %s panic '%s' downed %s phase %s" % [radio.crisis, radio.closed, radio.mourning, radio.story_only, w.panic, w.downed, w.phase])
			for i in 30:
				await get_tree().process_frame
				if not radio.current.is_empty():
					break
			var c: Array = radio.current
			var want := String(PilotGen.pool()["lines"]["%s.%s" % [s, k]]["en"])
			_check(not c.is_empty() and String(c[0]) == "%s_0%d" % [s, w.slot] and String(c[2]).contains(want) and c[5] != null, "%s %s on air: %s" % [k, s, c.slice(0, 3)])
			_check(not VoiceMute.muted("0%d" % w.slot), "%s muted" % k)
			_check(not HiveLines.say(w, "hive_vibe"), "%s talks over the air" % k)
			if radio.t - t1 > 0.0:
				on_air.append(k + s)
		radio.queue.clear()
		radio._end()
		_check(not HiveLines.say(w, "hive_vibe"), "%s says hive_vibe twice" % k)
	# the Hive's gate and the noise in the dark: each voice's own line, never the forest convoy's "Movement ... the trees!"
	for k in keys:
		m["voice"] = k
		for p in [["st_hl_02_gate_look", "hive_gate"], ["st_hl_03_hear", "hive_hear"]]:
			PilotRadio._said.clear()
			var st := PilotVoice.clip(k, "line_%s.%s" % [p[1], k])
			_check(st != null and st.get_length() > 1.0 and st.get_length() < 9.0, "clip %s %s %s" % [k, p[1], st.get_length() if st != null else -1.0])
			var b: Variant = PilotRadio.line_for(p[0], "0%d" % w.slot, false)
			_check(b is Array and b.size() > 2 and String(b[2]) == "%s.%s" % [p[1], k], "%s %s says %s" % [k, p[0], b])
	# a surge call waits behind the one line that's on
	HiveLines._said.clear()
	radio._starts.fill(-100.0)
	radio.say("contact_x", "CP", "x\nx", false)
	await get_tree().process_frame
	await get_tree().process_frame
	_check(HiveLines.say(w, "hive_surge") and radio.queue.size() == 1, "surge queues (%d)" % radio.queue.size())
	radio.queue.clear()
	radio._end()
	HiveLines._said.clear()
	for k in ["akari", "kaori"]:
		m["voice"] = k
		_check(not HiveLines.say(w, "hive_vibe"), "%s has no line" % k)
	m["voice"] = was
	print("HIVE LINES on air: %d" % on_air.size())
	_end()


func _end() -> void:
	print("HIVE LINES %s" % ("PASS" if bad.is_empty() else "FAIL (%d)" % bad.size()))
	get_tree().quit(0 if bad.is_empty() else 1)
