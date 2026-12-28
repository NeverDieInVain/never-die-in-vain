extends SceneTree
## tools/update_rehearsal.py's saves: made (no save there yet) or read back. No arguments, so these are the saves a player's own launch
## uses: only ever run with APPDATA pointing at the rehearsal's own folder (checked).
func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	if not OS.get_user_data_dir().contains("update_rehearsal"):
		print("REHEARSAL refused: these are somebody's real saves")
		quit(2)
		return
	var P = root.get_node("Pilots")
	var G = root.get_node("Game")
	if not FileAccess.file_exists("user://pilot.json"):
		P.create("SAKURA", "BLOSSOM", load("res://scripts/chibi.gd").default_look())
		P.save_pilot()
		P.save_account()
		G.save_setting("gameplay", "update_check", false)  # (no question to the real server from a test)
		G.save_setting("display", "language", "fr")
		G.save_setting("mods", "enabled", ["example_callsigns", "example_patch", "example_equipment", "example_beta_class"])
		print("REHEARSAL saves made")
	print("REHEARSAL pilot %s, language %s, mods %s, check for updates %s" % [P.me.get("callsign", "NONE"), G.get_setting("display", "language", "?"),
		G.get_setting("mods", "enabled", []), G.get_setting("gameplay", "update_check", "?")])
	quit(0)
