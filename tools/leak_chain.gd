extends Node
## Tests only: missions one after another in ONE session, by way of the menu, to see what stays in memory (a player's report
## 2027-01-01: THE SEAWALL takes more video memory after LASERJAGD than on its own). Windowed (headless has no video memory):
##   godot --path . res://tools/leak_chain.tscn -- --chain=hunt_laser_horde,menu,seawall,menu --hold=40 --auto=story --invuln
## Each stop: LEAK lines once it's been up --hold s: the totals, and at the menu what every script's static vars hold.

var _steps: PackedStringArray = []
var _hold := 40.0
var _seen := {}  # resource path -> true, at the stop before
var _was := {}  # static var -> MB at the menu before


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--chain="):
			_steps = a.substr(8).split(",")
		elif a.begins_with("--hold="):
			_hold = float(a.substr(7))
	_go.call_deferred()


func _go() -> void:
	var me: Node = Node.new()
	me.set_script(load("res://tools/leak_chain_run.gd"))
	me.name = "LeakChain"
	me.steps = _steps
	me.hold = _hold
	get_tree().root.add_child(me)
