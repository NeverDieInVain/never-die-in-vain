extends SceneTree
## DeathLog check (the BUG NOTE's DEATHS section): a stub machine takes a Grappler swipe, a body contact, a Tank pile-on, is pinned and dies.
## godot --headless --audio-driver Dummy -s tools/_dbg/death_log_check.gd
class Stub:
	extends Node
	var callsign := "KITE"
	var slot := 3
	var agl := 12.0
	var vel := Vector3(0, 0, -30)
	var phase := "mech"
	var pinned := false
	var downed := false
	var latched := 0


func _init() -> void:
	var m := Stub.new()
	Hitch.mission_t = 100.0
	DeathLog.hit(m, "swipe_l", 30.0, "grappler")
	DeathLog.hit(m, "l_arm", 10.0, "grappler_part")
	DeathLog.hit(m, "torso", 8.0, "grappler")
	m.agl = 0.5
	m.latched = 3
	Hitch.mission_t = 104.5
	DeathLog.note(m, "DRAGGED DOWN by 3 Tank-class")
	DeathLog.hit(m, "torso", 5.0, "tank")
	m.pinned = true
	DeathLog.note(m, "PINNED (pounce)")
	Hitch.mission_t = 107.0
	DeathLog.died(m, "DEVOURED: TANK-CLASS")
	print(DeathLog.report())
	quit()
