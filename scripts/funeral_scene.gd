extends Node
## FIREFLIES' funeral as its own scene (funeral.tscn): SETTINGS > DEBUG SCENES > FIREFLIES: FUNERAL
## (data/debug_scenes.json, a preset with "scene"; scripts/debug_scenes.gd), or
## `-- --debug-scene=fireflies_funeral`. The whole flight's coffins, as if the mission had just
## ended (scripts/funeral.gd). Esc: back to the menu's DEBUG SCENES page; F9: from the top; at the
## end, back to the menu. Off the record: nothing here touches a save.
## Tests: --shots=<dir> (the funeral's own shots), --quit=<s>, --debug-keys=F9@3,ESC@4 (as debug_scenes.gd).

var f  # Funeral3D (--old-funeral: Funeral)
var shots_dir := ""  # (--funeral-prep: standing in for main.gd)
var _t := 0.0
var _quit := -1.0
var _keys: Array = []  # [key, at s]
var _leaving := false


func _ready() -> void:
	var shots := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="):
			shots = a.substr(8)
		elif a.begins_with("--quit="):
			_quit = float(a.substr(7))
		elif a.begins_with("--debug-keys="):
			for k in a.substr(13).split(",", false):
				var q := String(k).split("@")
				if q.size() == 2:
					_keys.append([q[0], float(q[1])])
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	# (--funeral-stale-room, the old lounge's 3D hub left behind before the funeral, went with the old lounge: 2026-11-16)
	f = Funeral.make()
	add_child(f)
	if "--funeral-prep" in OS.get_cmdline_user_args():  # (a test: the story's way in, built ahead one a frame, then the cue, then funeral_done)
		var st := _StubStory.new()
		st.m = self
		f.prepare(st)
		get_tree().create_timer(2.0).timeout.connect(func(): f.setup(st))
	else:
		f.setup_standalone(shots)
	f.finished.connect(func(): _back("the end"))
	LogBatch.out("FUNERAL SCENE: %s" % DebugScenes.current)


func _process(dt: float) -> void:
	_t += dt
	if _quit > 0.0 and _t >= _quit:
		get_tree().quit()
	if not _keys.is_empty() and _t >= float(_keys[0][1]):
		var k: Array = _keys.pop_front()
		var ev := InputEventKey.new()
		ev.pressed = true
		ev.keycode = KEY_F9 if String(k[0]) == "F9" else KEY_ESCAPE
		LogBatch.out("FUNERAL SCENE: test key %s at %.1f s" % [k[0], _t])
		Input.parse_input_event(ev)


func _input(e: InputEvent) -> void:
	if _leaving or not (e is InputEventKey and e.pressed and not e.echo):
		return
	if e.keycode == KEY_F9:
		_leaving = true
		get_viewport().set_input_as_handled()
		LogBatch.out("FUNERAL SCENE: restart")
		get_tree().reload_current_scene.call_deferred()
	elif e.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		_back("Esc")


func _back(why: String) -> void:
	if _leaving:
		return
	_leaving = true
	LogBatch.out("FUNERAL SCENE: back to the menu (%s)" % why)
	DebugScenes.clear()
	DebugScenes.menu_page = true
	get_tree().change_scene_to_file.call_deferred("res://menu.tscn")


class _StubStory:
	var m
	var _log := true

	func funeral_done() -> void:
		LogBatch.out("FUNERAL SCENE: Story.funeral_done reached")
