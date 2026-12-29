extends Node
## PILOT SAYS and CP's 130 general lines (scripts/pilot_says.gd, data/radio_lines_operations.json): every clip is there;
## in a debug scene each pilot line goes on the air in a wing pilot's own voice.
##   timeout 120 "$G" --headless --audio-driver Dummy --path . res://tools/pilot_says_test.tscn -- --debug-scene=hive_voxel_descent --gen-wing --radiolog
## Prints PILOT SAYS PASS / FAIL.
const Says := preload("res://scripts/pilot_says.gd")
const Place := preload("res://scripts/custom_missions/placements.gd")
var bad := []


func _ready() -> void:
	if get_tree().current_scene != self:
		_run()
		return
	(func():
		var n := Node.new()
		n.set_script(get_script())
		n.process_mode = Node.PROCESS_MODE_ALWAYS
		get_tree().root.add_child(n)
		get_tree().change_scene_to_file("res://menu.tscn")).call_deferred()


func _check(ok: bool, what: String) -> void:
	if not ok:
		bad.append(what)
		print("PILOT SAYS bad: ", what)


func _run() -> void:
	var cp: Dictionary = Place._op_lines()
	_check(cp.size() == 130, "%d CP lines" % cp.size())
	for id in cp:
		var st = load("res://audio/radio/body/%s.wav" % id)
		_check(st is AudioStream and st.get_length() > 0.4 and st.get_length() < 12.0, "CP clip %s" % id)
	_check(Says.lines().size() == 10, "%d pilot lines" % Says.lines().size())
	for g in ["m", "f"]:
		for i in range(1, 9):
			for id in Says.lines():
				var st := PilotVoice.clip("tsf_%s%d" % [g, i], "line_%s.a" % id)
				_check(st != null and st.get_length() > 0.4 and st.get_length() < 5.0, "clip tsf_%s%d %s" % [g, i, id])
	var t0 := Time.get_ticks_msec()
	while (Game.radio == null or Game.wing.is_empty() or PilotGen.slots().is_empty()) and Time.get_ticks_msec() - t0 < 60000:
		await get_tree().process_frame
	for i in 60:
		await get_tree().process_frame
	var radio: Radio = Game.radio
	if radio == null:
		_check(false, "no radio")
		return _end()
	for id in cp:
		_check(radio.EVENTS.has(id) and radio._call(id)[0] != null, "CP call %s" % id)
	for id in Says.lines():
		radio.queue.clear()
		radio._end()
		radio._starts.fill(-100.0)
		_check(Says.say(id), "%s said" % id)
		var t1 := Time.get_ticks_msec()  # (a voice's first line after the load can take over 60 quick frames)
		while Time.get_ticks_msec() - t1 < 5000:
			await get_tree().process_frame
			if not radio.current.is_empty():
				break
		var c: Array = radio.current
		_check(not c.is_empty() and String(c[0]).begins_with(id) and String(c[2]).contains(Says.lines()[id]) and c[5] != null, "%s on air: %s" % [id, c.slice(0, 3)])
		if not c.is_empty():
			print("PILOT SAYS heard ", c[0], ": ", String(c[2]).replace("\n", " / "))
	_check(not Says.say("pl_nonsense"), "a line that isn't there")
	_end()


func _end() -> void:
	print("PILOT SAYS ", "PASS" if bad.is_empty() else "FAIL %d" % bad.size())
	get_tree().quit(0 if bad.is_empty() else 1)
