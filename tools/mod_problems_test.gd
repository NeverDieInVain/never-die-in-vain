extends Node
## tools/mod_problems_check.py's half in the game: the loaded mods looked over (Mods.look_over), a PROBLEM <mod id> <line> each.


func _ready() -> void:
	Mods.look_over()
	for id: String in Mods.problems:
		for s: String in Mods.problems[id]:
			print("PROBLEM %s %s" % [id, s])
	print("PROBLEMS DONE")
	get_tree().quit()
