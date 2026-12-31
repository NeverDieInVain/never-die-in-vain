extends SceneTree
## AUTO TERRAIN FOLLOW (GAMEPLAY > FLYING): Ctrl into NOE and out into jump mode, with the option on and off, and X after it.
##   $G --headless --fixed-fps 60 --audio-driver Dummy --path . -s tools/auto_assist_test.gd


func _initialize() -> void:
	await process_frame
	root.add_child(load("res://tools/auto_assist_watch.gd").new())
