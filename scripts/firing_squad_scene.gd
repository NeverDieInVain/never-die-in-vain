extends Node
## The court-martial and the firing squad as its own scene (firing_squad.tscn: scripts/firing_squad.gd).
## In the game: main.gd _court_martial leaves the mission for it with Pilots.last_mission["executed"]
## (the court's record); at its end, the lounge (which shows the EXECUTED card and the enlist). As a
## debug scene (SETTINGS > DEBUG SCENES > MISCONDUCT: FIRING SQUAD, data/debug_scenes.json, or
## `-- --debug-scene=firing_squad`): a sample record (--fs-kind=ob | ff), back to the menu at the end;
## off the record (nothing here touches a save).
## Tests: --shots=<dir>, --quit=<s>, --fs-kind=ff, --fs-skip-at=<s> (a key press, as a returning player's).

var fs: FiringSquad
var _t := 0.0
var _quit := -1.0
var _skip_at := -1.0
var _debug := false
var _leaving := false


func _ready() -> void:
	var shots := ""
	var kind := "ob"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="):
			shots = a.substr(8)
		elif a.begins_with("--quit="):
			_quit = float(a.substr(7))
		elif a.begins_with("--fs-kind="):
			kind = a.substr(10)
		elif a.begins_with("--fs-skip-at="):
			_skip_at = float(a.substr(13))
		elif a.begins_with("--fs-time-scale="):
			Engine.time_scale = float(a.substr(16))  # (tests: a capture run in less wall time)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var rec: Dictionary = Pilots.last_mission.get("executed", {})
	_debug = rec.is_empty()
	if _debug:
		rec = Misconduct.sample_record(kind)
		rec.merge({"name": "SATO KENJI" if kind == "ob" else "MORI AKANE", "rank": "2ND LT.", "callsign": "REAPER" if kind == "ob" else "VESPER",
			"body": "male" if kind == "ob" else "female", "look": {}}, true)
	fs = FiringSquad.new()
	add_child(fs)
	fs.setup(rec, shots, _debug)
	fs.finished.connect(_back)
	LogBatch.out("FIRING SQUAD SCENE: %s" % ("debug (%s)" % kind if _debug else "the court-martial"))


func _process(dt: float) -> void:
	_t += dt
	if _quit > 0.0 and _t >= _quit:
		get_tree().quit()
	if _skip_at > 0.0 and _t >= _skip_at:
		_skip_at = -1.0
		var ev := InputEventKey.new()
		ev.pressed = true
		ev.keycode = KEY_SPACE
		LogBatch.out("FIRING SQUAD SCENE: test key SPACE at %.1f s" % _t)
		Input.parse_input_event(ev)


func _back() -> void:
	if _leaving:
		return
	_leaving = true
	if _debug:
		LogBatch.out("FIRING SQUAD SCENE: back to the menu")
		DebugScenes.clear()
		DebugScenes.menu_page = true
		get_tree().change_scene_to_file.call_deferred("res://menu.tscn")
	else:
		LogBatch.out("FIRING SQUAD SCENE: to the lounge (a new pilot)")
		get_tree().change_scene_to_file.call_deferred(LobbyLayout.scene())  # (the base, or the old lounge if chosen)
