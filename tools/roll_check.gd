extends SceneTree
## Rolls from other players (SortieGen.roll_issue): every sortie's own rolls and the game's custom missions pass, tampered ones
## don't; and a shot through a big BETA gives its point (BigCreature.trace_marks). Prints ROLL CHECK: PASS | FAIL.
##   godot --headless --audio-driver Dummy --path . -s tools/roll_check.gd -- --no-mods


func _initialize() -> void:
	await process_frame
	root.add_child(load("res://tools/roll_check_run.gd").new())
