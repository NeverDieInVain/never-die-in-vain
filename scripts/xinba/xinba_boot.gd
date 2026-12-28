extends Node
## XINBA'S MOD, BUILT IN: the autoload "Xinba" (after Pilots: the account is read). With the switch on (XinbaContent) it holds his two
## controllers, which were autoloads of their own through override.cfg: XinbaResearch (research, weapons, board, co-op) and FrameStats
## (flight tuning). Off, it holds nothing and none of his scripts is loaded.


func _ready() -> void:  # (not _enter_tree: his A-10C reads a model, whose silhouette asks Terrain, ready by now)
	start()


## (Again: tools/xinba_check.gd's "restart of the game", on another test account.)
func start() -> void:
	for c in get_children():
		remove_child(c)
		c.free()
	if not XinbaContent.on():
		return
	for n: Array in [["XinbaResearch", "research/Pilot.gd"], ["FrameStats", "performance/Flight.gd"]]:
		var c: Node = load("res://scripts/xinba/" + n[1]).new()
		c.name = n[0]
		add_child(c)
