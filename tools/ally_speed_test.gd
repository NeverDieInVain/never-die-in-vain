extends SceneTree
## SPEED in the MISSION BUILDER (0.8.1): convoys, a TSF flight and the player's AI wingmen kept to it, and the leg tanks' leak.
##   $G --headless --fixed-fps 60 --audio-driver Dummy --path . -s tools/ally_speed_test.gd -- --op-file=tools/ally_speed_op.json


func _initialize() -> void:
	await process_frame
	root.add_child(load("res://tools/ally_speed_watch.gd").new())
