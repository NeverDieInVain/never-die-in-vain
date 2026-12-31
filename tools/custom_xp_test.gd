extends SceneTree
## XP FOR CUSTOM MISSIONS (0.8.1), end to end: a MISSION BUILDER file flown to its win with a few kills on the books, and the
## debrief's XP read back. The file needs a ["win"] event within a minute.
##   $G --headless --fixed-fps 60 --audio-driver Dummy --path . -s tools/custom_xp_test.gd -- --op-file=<file> [--kills=50]


func _initialize() -> void:
	await process_frame
	root.add_child(load("res://tools/custom_xp_watch.gd").new())
