extends Node
## Interactive shortcut. The normal --debug-scene testing flag suppresses audio
## and keyboard focus. Use the menu's solo playtest path for the shortcut.
func _ready() -> void:
	Net.leave()
	var id := "ashfall_dive"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--dive-map="):
			id = arg.trim_prefix("--dive-map=") + "_dive"
			if not DebugScenes.preset(id).get("orbital_insertion",false):
				push_error("Unknown orbital drop map: " + arg)
				get_tree().quit(1)
				return
	DebugScenes.menu_cat = DebugScenes.category_of(id)
	DebugScenes.select(id)
	get_tree().change_scene_to_file.call_deferred("res://main.tscn")
