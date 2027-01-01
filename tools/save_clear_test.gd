extends SceneTree
## SaveClear (SETTINGS > CLEAR SAVE DATA) on a made-up save folder in recordings/: cleared, cleared again, a file that's held,
## a move cut short, one that has to be undone at the next start, another copy running. Windows (a held file is how it fails).
##   Godot --headless --path . -s tools/save_clear_test.gd      prints SAVE CLEAR TEST: PASS / FAIL

const SAVES := {"pilot.json": "me", "account.json": "acc", "Xinba_Quad_400.cfg": "x", ".hidden": "h", "memory/p1/yui.json": "m", "missions/mine.json": "op"}
const STAYS := {"settings.cfg": "keys", "xinba_light.cfg": "l", "render_fallback.cfg": "r", "mods/a.zip": "mod", "logs/godot.log": "log"}

var base := ""
var home := ""
var bad := 0


func _initialize() -> void:
	if "--hold" in OS.get_cmdline_user_args():
		OS.delay_msec(20000)
		quit()
		return
	base = ProjectSettings.globalize_path("res://recordings/save_clear_test_%d" % OS.get_process_id())
	home = base.path_join("NDIV")

	_fresh()
	_ok(_clear().is_empty() == false and _folders().size() == 1, "cleared: one folder beside the save")
	var first := base.path_join(_folders()[0])
	_ok(_has(first, SAVES) and _has(first, {"settings.cfg": "keys", "xinba_light.cfg": "l"}), "the old files and the settings are in it")
	_ok(_has(home, STAYS) and not SAVES.keys().any(func(f): return FileAccess.file_exists(home.path_join(f))), "the settings, mods and logs stay, the save is gone")
	_ok(FileAccess.file_exists(home.path_join(SaveClear.MIGRATED)), "the TSF Prototype saves aren't copied in again")
	_ok(SaveClear.new(home).take_result().is_empty() and SaveClear.new(home).at_start() == "" and _folders().size() == 1, "said once, done once")

	_put(home, {"pilot.json": "second"})
	var r := _clear()
	_ok(_folders().size() == 2 and _has(base.path_join(r[1]), {"pilot.json": "second"}) and _has(first, SAVES), "again (the same second): a new folder, the older one untouched")

	_fresh()
	var held := FileAccess.open(home.path_join("memory/p1/yui.json"), FileAccess.READ)
	r = _clear()
	held = null
	_ok(r == PackedStringArray(["kept", "file", "memory"]) and _folders().is_empty() and _has(home, SAVES) and _has(home, STAYS), "a held file: the save as it was, and why")

	for cut in ["moving\t999999\tNDIV-save-1\n", "moving\t999999\tNDIV-save-1\n\nmoving\t99"]:
		_fresh()
		_cut_short("\nasked\n\n" + cut)
		_ok(SaveClear.new(home).at_start() == "" and SaveClear.new(home).take_result() == PackedStringArray(["cleared", "NDIV-save-1"])
			and _has(base.path_join("NDIV-save-1"), SAVES) and not FileAccess.file_exists(home.path_join("account.json")), "a move cut short: finished")

	_fresh()
	_cut_short("\nasked\n\nmoving\t999999\tNDIV-save-1\n")
	_put(home, {"pilot.json": "newer"})
	SaveClear.new(home).at_start()
	_ok(_has(base.path_join("NDIV-save-1"), {"pilot.json": "me", "pilot.json_2": "newer"}), "... with a newer pilot saved since: both kept")

	_fresh()
	_cut_short("\nasked\n\nundoing\t999999\tNDIV-save-1\taccount.json\n")
	held = FileAccess.open(base.path_join("NDIV-save-1/pilot.json"), FileAccess.READ)
	_ok(SaveClear.new(home).at_start() == "pilot.json", "an undo that can't finish: the game is told not to start")
	held = null
	_ok(SaveClear.new(home).at_start() == "" and _has(home, SAVES) and _has(home, STAYS) and _folders().is_empty(), "... and the next start finishes it")

	_fresh()
	var pid := OS.create_process(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"), "-s", "tools/save_clear_test.gd", "--", "--hold"])
	_put(home, {"crash/session_20270101_120000_%d.lock" % pid: "{}"})
	_ok(SaveClear.new(home).other_copy(), "another copy running: seen")
	r = _clear()
	_ok(r == PackedStringArray(["kept", "running"]) and _has(home, SAVES) and _folders().is_empty(), "... and nothing moved")
	OS.kill(pid)
	OS.delay_msec(500)
	_ok(not SaveClear.new(home).other_copy(), "its lock left behind by a crash doesn't count")
	_ok(SaveClear.automated(), "a test run never moves the real save")

	_wipe(base)
	print("SAVE CLEAR TEST: %s" % ("PASS" if bad == 0 else "FAIL (%d)" % bad))
	quit(1 if bad else 0)


func _clear() -> PackedStringArray:
	SaveClear.new(home).ask()
	SaveClear.new(home).at_start()
	return SaveClear.new(home).take_result()


## As a crash leaves it with only pilot.json and a settings copy moved.
func _cut_short(journal: String) -> void:
	_put(base.path_join("NDIV-save-1"), {"settings.cfg": "keys"})
	DirAccess.rename_absolute(home.path_join("pilot.json"), base.path_join("NDIV-save-1/pilot.json"))
	_put(home, {SaveClear.JOURNAL: journal})


func _fresh() -> void:
	_wipe(base)
	_put(home, SAVES)
	_put(home, STAYS)


func _put(folder: String, files: Dictionary) -> void:
	for f: String in files:
		DirAccess.make_dir_recursive_absolute(folder.path_join(f).get_base_dir())
		var w := FileAccess.open(folder.path_join(f), FileAccess.WRITE)
		w.store_string(files[f])


func _has(folder: String, files: Dictionary) -> bool:
	return files.keys().all(func(f): return FileAccess.file_exists(folder.path_join(f)) and FileAccess.get_file_as_string(folder.path_join(f)) == files[f])


func _folders() -> PackedStringArray:
	return PackedStringArray(Array(DirAccess.get_directories_at(base)).filter(func(d): return d != "NDIV"))


func _wipe(folder: String) -> void:
	var d := DirAccess.open(folder)
	if d == null:
		return
	d.include_hidden = true
	for s in d.get_directories():
		_wipe(folder.path_join(s))
	for f in d.get_files():
		DirAccess.remove_absolute(folder.path_join(f))
	DirAccess.remove_absolute(folder)


func _ok(yes: bool, what: String) -> void:
	print("  %s  %s" % ["ok  " if yes else "FAIL", what])
	if not yes:
		bad += 1
