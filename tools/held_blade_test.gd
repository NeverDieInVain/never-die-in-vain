extends Node
## THE HELD BLADE (SwordCqb.held_catches; the Developer 2026-12-27). godot --headless --audio-driver Dummy --path .
## res://tools/held_blade_test.tscn -- --debug-scene=held_blade --shieldlog
## Round the machine every 5 degrees: which bearings a sword held in each hand covers, one sword, none while it's swung; then the
## scene's leaps: what came down on a blade is dead, the rest got on the hull. HELDBLADE lines.

var t := 0.0
var step := 0
var fails := 0
var _dead0 := 0


func _ready() -> void:
	if get_tree().current_scene == self:
		_go.call_deferred()


func _go() -> void:
	var tr := get_tree()
	var k: Node = (get_script() as GDScript).new()
	tr.root.add_child(k)
	tr.change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))


func _ok(yes: bool, what: String) -> void:
	if not yes:
		fails += 1
	print("HELDBLADE %s  %s" % ["PASS" if yes else "FAIL", what])


## The bearings covered: degrees right of the nose.
func _arc(p: PilotMech) -> Array:
	var out: Array = []
	for d in range(-180, 180, 5):
		if SwordCqb.held_catches(p, p.sim_pos + Basis(Vector3.UP, p.yaw - deg_to_rad(d)) * Vector3(0, 9, -6)):
			out.append(d)
	return out


func _physics_process(dt: float) -> void:
	if get_tree().current_scene == self or Game.player == null or Swarm._cur == null or ShieldBlock.me == null:
		return
	t += dt
	var p: PilotMech = Game.player
	var mo := ShieldBlock.me.model
	if step == 0 and t > 0.3:
		step = 1
		for id in Swarm._cur._alive.size():
			_dead0 += 1 if Swarm._cur._alive[id] == 0 and Swarm._cur._ki[id] == Swarm.K_TANK else 0
		var both := _arc(p)
		var left := both.filter(func(d): return d < 0).size()
		_ok(mo.sword_held and mo.sword2_held, "two swords in hand (act '%s', '%s')" % [mo.sword_act, mo.sword2_act])
		_ok(left > 5 and both.size() - left > 5, "both sides covered: %s" % [both])
		_ok(both.size() < 40, "a modest arc: %d of 360 degrees" % (both.size() * 5))
		var was := mo.sword2_act
		mo.sword2_act = "slash"
		var one := _arc(p)
		mo.sword2_act = was
		_ok(one.size() > 5 and one.size() < both.size(), "the left one swung: only the right one's side: %s" % [one])
	elif step == 1 and t > 12.0:
		step = 2
		var dead := 0
		for id in Swarm._cur._alive.size():
			dead += 1 if Swarm._cur._alive[id] == 0 and Swarm._cur._ki[id] == Swarm.K_TANK else 0
		dead -= _dead0
		_ok(dead > 0, "leaps that met a blade: %d dead of the 24 that leapt" % dead)
		_ok(dead < 24, "not every one of them: %d on the hull or missed" % (24 - dead))
		print("HELD BLADE TEST: %s" % ("PASS" if fails == 0 else "FAIL"))
		get_tree().quit(1 if fails else 0)
