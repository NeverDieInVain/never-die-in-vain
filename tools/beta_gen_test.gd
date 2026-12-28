extends SceneTree
## Starts tools/beta_gen_watch.gd (it names the game's autoloads, so it can't be the main script itself).
##   godot --headless --fixed-fps 60 --audio-driver Dummy --path . -s tools/beta_gen_test.gd -- --no-mods --op-watch --invuln --genlog --op-file=tools/mission_kit/op_examples/ashfall-beta-generator.json


func _initialize() -> void:
	await process_frame
	root.add_child(load("res://tools/beta_gen_watch.gd").new())
