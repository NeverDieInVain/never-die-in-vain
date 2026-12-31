extends SceneTree
## THE FORT-CLASS'S LEGS AGAINST BLASTS, a Fort-Laser an event can watch, and NOE on an empty tank (0.8.1, the players' Discord
## 2026-12-30). A custom mission with one Fort-class and one Fort-Laser: heavy rockets on each one's body, FORTBLAST lines.
##   $G --headless --fixed-fps 60 --audio-driver Dummy --path . -s tools/fort_blast_test.gd -- --op-file=tools/fort_blast_op.json [--xinba=off]


func _initialize() -> void:
	await process_frame
	root.add_child(load("res://tools/fort_blast_watch.gd").new())
