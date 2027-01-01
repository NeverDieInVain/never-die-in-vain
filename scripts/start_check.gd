extends Node
## START CHECK (autoload "StartCheck", before even Mods; players' reports 2026-12-30, NDIV-A4): a code mod's override.cfg beside
## NDIV.exe can put its own file in place of one of the game's autoloads. With that file gone (the mod's folder deleted, or
## unzipped somewhere else) no script that names the autoload compiles, and the game crashed at every start without a word.
## Now it says so in a box and closes. It changes nothing: override.cfg is the player's to delete.
## CLEAR SAVE DATA's move is made here too (scripts/save_clear.gd), before Mods and Crash touch the save folder.
## A replacement that's there is left alone. This script names no other game script (mods.gd's header: no mod is in yet).

const OURS := ["Mods", "Crash", "Terrain", "Game", "Net", "Pilots", "Xinba"]  # project.godot's [autoload], without this one


func _init() -> void:
	var gone := missing()
	if not gone.is_empty():
		_close("the game can't start, override.cfg asks for files that aren't there: " + ", ".join(gone), text(gone))
	elif FileAccess.file_exists("user://clear_save.journal"):
		var clear: RefCounted = load("res://scripts/save_clear.gd").new()
		if clear.automated():
			return
		var stuck: String = clear.at_start()
		if stuck != "":
			_close("the save is half moved, %s can't be put back" % stuck, text_stuck(stuck))


func _close(why: String, say: String) -> void:
	printerr("START CHECK: " + why)
	if DisplayServer.get_name() != "headless":
		OS.alert(say, "NEVER DIE IN VAIN")
	OS.kill(OS.get_process_id())  # (nothing is open yet: no saves, no session, and a normal quit would first load the rest)


## The files that stand in for the game's own autoloads and don't exist.
static func missing() -> PackedStringArray:
	var out := PackedStringArray()
	for n: String in OURS:
		var path := String(ProjectSettings.get_setting("autoload/" + n, "")).trim_prefix("*")
		if path != "" and not ResourceLoader.exists(path) and not path in out:
			out.append(path)
	return out


static func text(gone: PackedStringArray) -> String:
	var files := "\n".join(Array(gone).map(func(p: String) -> String: return p.trim_prefix("res://")))
	return ("The game can't start because a mod's files are missing.\n\n"
		+ "override.cfg, in the game's folder, tells the game to load this, and it isn't there:\n%s\n\n" % files
		+ "To play without the mod, delete override.cfg. To play with it, install the mod again.\n\n"
		+ "Deleting override.cfg also puts RENDERER and RENDER THREAD back to their defaults. Your saves stay as they are.\n\n"
		+ "The game's folder: %s" % OS.get_executable_path().get_base_dir())


static func text_stuck(entry: String) -> String:
	return ("CLEAR SAVE DATA couldn't finish, and part of your save is still in the NDIV-save folder.\n\n"
		+ "Windows won't let the game move this back: %s\n\n" % entry
		+ "Nothing is lost. Close any program that is using it (or restart the PC), then start the game again: it puts the rest back by itself.\n\n"
		+ "The folder: %s" % OS.get_user_data_dir().get_base_dir())
