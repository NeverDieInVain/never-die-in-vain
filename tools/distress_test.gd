extends SceneTree
## THE DISTRESS BEACONS (scripts/distress.gd) and a pilot on foot carried off (scripts/pod_carry.gd).
##   $G --headless --fixed-fps 60 --audio-driver Dummy --path . -s tools/distress_test.gd [-- --distress-shots=<folder>]  (in a window: pictures)


func _initialize() -> void:
	await process_frame
	root.add_child(load("res://tools/distress_watch.gd").new())
