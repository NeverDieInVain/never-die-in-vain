extends SceneTree
## The hangar's OS tab (scripts/os_config.gd): its buttons pressed and checked, and with --shots=<folder> photographed. On test saves.
##   godot --headless --path . -s tools/tsf_os_shots.gd -- --auto=none
##   godot --path . --resolution 1280x720 --audio-driver Dummy -s tools/tsf_os_shots.gd -- --auto=none --shots=<folder>
var bad := 0


func _initialize():
	root.set_flag(Window.FLAG_NO_FOCUS, true)
	_run.call_deferred()


func ck(what: String, ok: bool) -> void:
	bad += 0 if ok else 1
	print("TSF OS TAB %s: %s" % ["PASS" if ok else "FAIL", what])


func press(ed, text: String, nth := 0) -> void:
	var bs: Array = ed.find_children("*", "Button", true, false).filter(func(b): return b.text == text and not b.is_queued_for_deletion())
	if nth < bs.size():
		bs[nth].pressed.emit()
	else:
		ck("a button \"%s\" (%d)" % [text, nth], false)
	await process_frame
	await process_frame


func shot(name: String) -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots=") and DisplayServer.get_name() != "headless":
			await create_timer(0.8).timeout
			root.get_texture().get_image().save_png(a.get_slice("=", 1).path_join(name + ".png"))


func _run():
	var pilots = root.get_node("Pilots")
	if not pilots._testing:
		ck("on test saves", false)
		quit(1)
		return
	if DisplayServer.get_name() == "headless":
		root.size = Vector2i(1280, 720)
	var os = load("res://scripts/tsf_os.gd")
	pilots.account.erase("tsf_os")
	var liv = load("res://scripts/livery.gd")
	var ed = load("res://scripts/loadout_editor.gd").new(liv.normalize(liv.DEFAULT), 4)
	root.add_child(ed)
	await create_timer(1.0).timeout
	ed._show_tab("os")
	await process_frame
	await shot("os_tab_start")
	await press(ed, "BURST", 0)
	await press(ed, "300 M", 0)
	await press(ed, "TANK", 0)
	await press(ed, "GRAPPLER", 1)
	await press(ed, "LASER", 1)
	await press(ed, "ON")
	ed.os_tab._name_it("raijin of the north")
	await process_frame
	await process_frame
	ck("named", os.own_name() == "RAIJIN OF THE NORTH")
	await shot("os_tab_pylon")
	await press(ed, "2 RIGHT")
	await press(ed, "AS HAND GUNS")
	var st: Array = os.saved()["start"]
	ck("start-up saved", str(st[0]) == str({"mode": "burst", "range": 300, "targets": ["tank"], "first": ["grappler", "laser"], "big": ["laser", "grappler", "tank", "destroyer"]}) and st[1]["mode"] == "follow" and st[1]["range"] == 0)
	await press(ed, "MACHINE")
	await press(ed, "X10")
	await press(ed, "OUT")
	await press(ed, "30%", 0)
	ck("the machine's saved", os.saved()["sys"]["zoom"] == 10 and os.saved()["sys"]["out"] == "out" and os.saved()["sys"]["ammo"] == 30)
	ck("machine page on screen", ed._right.position.y + ed._right.get_combined_minimum_size().y <= ed._root.size.y - 40.0)
	await shot("os_tab_machine")
	ed.os_tab._keep("laser rush")
	await process_frame
	await process_frame
	await press(ed, "TURN ON")
	await press(ed, "2 RIGHT")
	await press(ed, "TANK", 0)
	var p: Dictionary = os.saved()["presets"][0]
	ck("preset saved", p["name"] == "LASER RUSH" and p["autofire"] == "on" and p["sides"][1]["targets"] == ["tank"] and p["sides"][0]["mode"] == "burst")
	ck("the start-up left alone", (os.saved()["start"][1]["targets"] as Array).is_empty())
	for col in [ed._left, ed._right]:
		ck("on screen", col.position.y + col.get_combined_minimum_size().y <= ed._root.size.y - 40.0)
	await shot("os_tab_preset")
	for i in 7:
		ed.os_tab._keep("preset number %d" % i)
		await process_frame
		await process_frame
	ck("eight presets on screen", ed._left.position.y + ed._left.get_combined_minimum_size().y <= ed._root.size.y - 40.0)
	await press(ed, "X", 0)
	ck("one X doesn't delete", os.saved()["presets"].size() == 8)
	await press(ed, "X", 0)
	ck("the second does", os.saved()["presets"].size() == 7 and os.preset_index(os.saved()["presets"], "laser rush") < 0)
	print("TSF OS TAB: %s" % ("PASS" if bad == 0 else "FAIL"))
	quit(1 if bad > 0 else 0)
