extends SceneTree
## PINTLE AUTO on every BETA class (0.8.1): the Soldier-, Heavy Laser- and Fort-class, the Fort-Laser and mods' big BETA too.
##   $G --headless --fixed-fps 60 --audio-driver Dummy --path . -s tools/pintle_all_test.gd -- --op-file=tools/pintle_all_op.json


func _initialize() -> void:
	await process_frame
	root.add_child(load("res://tools/pintle_all_watch.gd").new())
