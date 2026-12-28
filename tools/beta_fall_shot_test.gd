extends SceneTree
## Starts tools/beta_fall_shot_watch.gd (it names the game's autoloads, so it can't be the main script itself).
##   godot --headless --fixed-fps 60 --audio-driver Dummy --path . -s tools/beta_fall_shot_test.gd -- --no-mods --op-watch --op-file=tools/mission_kit/op_examples/ashfall-from-above.json


func _initialize() -> void:
	await process_frame
	root.add_child(load("res://tools/beta_fall_shot_watch.gd").new())
