class_name SaveClear
extends RefCounted
## SETTINGS > CLEAR SAVE DATA (issue #67): the player's progress set aside, never deleted. Everything in user:// but KEEP goes
## to a new folder beside it, NDIV-save-<unix time>, with a copy of the SETTINGS files, so swapping the two folders back
## restores it all.
##
## The button only asks (ask()) and restarts. The move is made at the next start by StartCheck, the first autoload, before any
## script reads a save (at_start()). Each step is a line added to JOURNAL, so a start that finds a move cut short finishes it. An
## entry that can't be moved: everything goes back. The main menu then says how it went, once (take_result()).
##
## Names no other game script: it runs before the mods are in (mods.gd's header).
## TEST: tools/save_clear_test.gd.

const JOURNAL := "clear_save.journal"  # (start_check.gd looks for it by name)
const SETTINGS := ["settings.cfg", "xinba_light.cfg", "iso_props.cfg"]
const MIGRATED := "migrated_from_tsf_prototype.txt"  # (crash.gd: without it, the old saves could be copied in again)
const KEEP := [
	JOURNAL, MIGRATED,
	"render_fallback.cfg", "autoconfig_state.json", "shader_sets.cfg", "mods_starting.flag",  # about this PC
	"mods", "decals", "custom_pilots", "user-dropbox",  # installed by the player (here in a dev run)
	"shader_cache", "vulkan", "build_cache", "city_cache", "mods_built", "mods_checked.cfg",
	"logs", "crash", "bug_outbox",  # (the engine holds logs open)
	"crash_test", "test_saves",  # (a test run may be going)
]
const TRIES := 10  # a file held for a moment (a virus scanner, the copy that's closing), 0.1 s apart
const WAIT := 50  # another start is making the move: that many times 0.1 s

var root := ""  # the save folder


func _init(save_folder := "") -> void:
	root = save_folder if save_folder != "" else OS.get_user_data_dir()


## A test, a tool or a headless run: it never moves the real save.
static func automated() -> bool:
	var args := OS.get_cmdline_args()
	return not OS.get_cmdline_user_args().is_empty() or DisplayServer.get_name() == "headless" or "-s" in args or "--script" in args


## Clear at the next start. False: it couldn't be written down.
func ask() -> bool:
	return _note(["asked"])


## Another copy of the game on this save folder: its session lock (crash.gd), with its process still running. (Its save files
## are only open while they're read or written, so a move would succeed and it would write its old pilot back.)
func other_copy() -> bool:
	var locks := root.path_join("crash")
	for f in DirAccess.get_files_at(locks) if DirAccess.dir_exists_absolute(locks) else PackedStringArray():
		if f.begins_with("session_") and f.ends_with(".lock"):
			var pid := int(f.get_basename().get_slice("_", f.get_basename().get_slice_count("_") - 1))
			if pid != OS.get_process_id() and pid_alive(pid):
				return true
	return false


## Makes, finishes or undoes the move. "" and the game can start, or the entry that is stuck in the other folder: it can't.
func at_start() -> String:
	var st := _state()
	for i in WAIT:
		if not st[0] in ["moving", "undoing"] or int(st[1]) == OS.get_process_id() or not pid_alive(int(st[1])):
			break
		OS.delay_msec(100)
		st = _state()
	match st[0]:
		"asked":
			return _begin()
		"moving":
			return _move(st[2])
		"undoing":
			return _undo(st[2], st[3])
	return ""


## How the last clear went, once: ["cleared", folder], ["kept", "running"], ["kept", "folder"], ["kept", "file", its name], or [].
func take_result() -> PackedStringArray:
	var st := _state()
	if not st[0] in ["cleared", "kept"]:
		return PackedStringArray()
	DirAccess.remove_absolute(root.path_join(JOURNAL))
	return st


func _begin() -> String:
	if other_copy():
		_note(["kept", "running"])
		return ""
	var stem := "NDIV-save-%d" % int(Time.get_unix_time_from_system())
	var folder := stem
	var n := 2
	var err := DirAccess.make_dir_absolute(_beside(folder))  # (fails on a folder that's there: never an older save's)
	while err == ERR_ALREADY_EXISTS:
		folder = "%s_%d" % [stem, n]
		n += 1
		err = DirAccess.make_dir_absolute(_beside(folder))
	if err != OK or not _note(["moving", str(OS.get_process_id()), folder]):
		DirAccess.remove_absolute(_beside(folder))
		_note(["kept", "folder"])
		return ""
	return _move(folder)


func _move(folder: String) -> String:
	var to := _beside(folder)
	DirAccess.make_dir_recursive_absolute(to)
	for f in SETTINGS:
		if FileAccess.file_exists(root.path_join(f)) and DirAccess.copy_absolute(root.path_join(f), to.path_join(f)) != OK:
			return _undo(folder, f)
	for e in _entries(root):
		if e in KEEP or e in SETTINGS:
			continue
		var name := e
		var n := 2
		while _exists(to.path_join(name)):  # (an older version of the game ran after a move cut short, and saved)
			name = "%s_%d" % [e, n]
			n += 1
		if not _rename(root.path_join(e), to.path_join(name)):
			return _undo(folder, e)
	if not FileAccess.file_exists(root.path_join(MIGRATED)):
		var m := FileAccess.open(root.path_join(MIGRATED), FileAccess.WRITE)
		if m:
			m.store_string("Nothing was copied: the save was cleared, and the old one is in %s.\n" % to)
			m.close()
	_note(["cleared", folder])
	print("SAVE CLEAR: the old save is in %s" % to)
	return ""


## Everything back where it was, because `stuck` couldn't be moved.
func _undo(folder: String, stuck: String) -> String:
	_note(["undoing", str(OS.get_process_id()), folder, stuck])
	var from := _beside(folder)
	for e in _entries(from):
		if e in SETTINGS:  # (a copy)
			DirAccess.remove_absolute(from.path_join(e))
		elif _exists(root.path_join(e)):  # (see _move: the newer one stays, the older one is kept in the folder)
			print("SAVE CLEAR: %s left in %s, there is a newer one" % [e, from])
		elif not _rename(from.path_join(e), root.path_join(e)):
			return e
	DirAccess.remove_absolute(from)  # (only an empty one goes)
	_note(["kept", "file", stuck])
	print("SAVE CLEAR: not cleared, %s couldn't be moved; the save is as it was" % stuck)
	return ""


func _beside(folder: String) -> String:
	return root.get_base_dir().path_join(folder)


static func _entries(folder: String) -> PackedStringArray:
	var d := DirAccess.open(folder)
	if d == null:
		return PackedStringArray()
	d.include_hidden = true
	return d.get_directories() + d.get_files()


static func _exists(path: String) -> bool:
	return FileAccess.file_exists(path) or DirAccess.dir_exists_absolute(path)


## (the callers make sure nothing is at `to`: Godot's rename would replace it)
static func _rename(from: String, to: String) -> bool:
	for i in TRIES:
		if DirAccess.rename_absolute(from, to) == OK:
			return true
		OS.delay_msec(100)
	return false


## The journal's last whole line, in its parts. Lines are only ever added, so one cut short by a crash loses nothing before it.
func _state() -> PackedStringArray:
	var out := PackedStringArray([""])
	if not FileAccess.file_exists(root.path_join(JOURNAL)):
		return out
	var lines := FileAccess.get_file_as_string(root.path_join(JOURNAL)).split("\n")
	for i in lines.size() - 1:  # (what follows the last line end isn't whole)
		var p := lines[i].split("\t")
		if p.size() == {"asked": 1, "moving": 3, "undoing": 4, "cleared": 2}.get(p[0], 0) or (p[0] == "kept" and p.size() > 1):
			out = p
	return out


func _note(parts: PackedStringArray) -> bool:
	var path := root.path_join(JOURNAL)
	var f := FileAccess.open(path, FileAccess.READ_WRITE if FileAccess.file_exists(path) else FileAccess.WRITE)
	if f == null:
		return false
	f.seek_end()
	f.store_string("\n" + "\t".join(parts) + "\n")
	f.flush()
	return f.get_error() == OK


## Is another copy of the game still running as this process? (OS.is_process_running only
## knows processes this one started.) Startup and CLEAR SAVE DATA only, once per leftover lock.
static func pid_alive(pid: int) -> bool:
	match OS.get_name():
		"Windows":
			var out := []
			if OS.execute("tasklist", ["/FI", "PID eq %d" % pid, "/NH", "/FO", "CSV"], out) != 0 or out.is_empty():
				return false
			var line := String(out[0]).strip_edges()
			if not line.contains("\"%d\"" % pid):
				return false
			var image := line.get_slice(",", 0).replace("\"", "").to_lower()
			return image == OS.get_executable_path().get_file().to_lower() or image.contains("godot")  # not a reused PID
		"macOS":
			return OS.execute("ps", ["-p", str(pid)], []) == 0
		_:
			return DirAccess.dir_exists_absolute("/proc/%d" % pid)
