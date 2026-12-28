extends SceneTree
## Starts tools/big_tunneler_watch.gd (it names the game's autoloads, so it can't be the main script itself).
##   godot --headless --fixed-fps 60 --audio-driver Dummy --path . -s tools/big_tunneler_test.gd -- --mods-dir=... --debug-scenes-file=...
##     --debug-scene=... --big=<a>,0,0 --big=<half size>,0,1500 --big=<twice the size>,0,-1500


func _initialize() -> void:
	await process_frame
	root.add_child(load("res://tools/big_tunneler_watch.gd").new())
	change_scene_to_file("res://main.tscn")
