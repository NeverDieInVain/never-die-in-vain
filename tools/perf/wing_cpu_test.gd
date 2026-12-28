extends Node
## godot --headless --path . res://tools/perf/wing_cpu_test.tscn -- --bench-test
## Check ammunition conservation and the order of contacts in a crowded flight.

var player: PilotMech
var failures := 0


func _check(ok: bool, label: String) -> void:
	if not ok:
		push_error(label)
		failures += 1


func _ready() -> void:
	if not Pilots._testing or not Game.wing.is_empty():
		push_error("Run this scene alone with --bench-test")
		get_tree().quit(1)
		return
	player = PilotMech.new()
	player.pos = Vector3(1000, 0, 0)
	var model := MechModel.new(Color.WHITE, Color.WHITE, true, Livery.normalize(Livery.DEFAULT), 1, "f4")
	for i in 3:
		var w := Wingman.new()
		w.model = model  # only the stance and loadout are read
		Game.wing.append(w)
	_check_mags(Game.wing[0])
	_check_contacts(Game.wing[0], Game.wing[1], Game.wing[2])
	for w in Game.wing:
		w.free()
	Game.wing.clear()
	model.free()
	player.free()
	print("WING CPU TEST ", "PASS" if failures == 0 else "FAIL")
	get_tree().quit(int(failures > 0))


func _check_mags(w: Wingman) -> void:
	for cap in [0, 1, 3, 5]:
		w.rspares = cap
		for mask in 4:
			w.gun_lost = [bool(mask & 1), bool(mask & 2)]
			var l := w.spare_cap(0)
			var r := w.spare_cap(1)
			for left in 13:
				for right in 13:
					w.spare_mags = [left, right]
					w.ammo["rifle"] = [15, 16]
					w._pool_hip_mags()
					var a := int(w.spare_mags[0])
					var b := int(w.spare_mags[1])
					_check(a + b == mini(left + right, l + r), "lost or duplicated spare magazines")
					_check(a == mini(l, left + maxi(0, right - r)) and b == mini(r, right + maxi(0, left - l)), "wrong hip")
					_check(w.ammo["rifle"] == [0 if w.gun_lost[0] else 15, 0 if w.gun_lost[1] else 16], "wrong loaded rounds")


func _check_contacts(a: Wingman, b: Wingman, c: Wingman) -> void:
	var bodies := TsfBodies.new(self)
	a.pos = Vector3.ZERO
	b.pos = Vector3.RIGHT * (TsfBodies.AVOID + 1.0)
	c.pos = Vector3.RIGHT * 200.0
	_check(bodies._broad(1.0 / 60.0) == -1, "broad phase missed the boundary")
	b.pos.x += 1.0
	_check(bodies._broad(1.0 / 60.0) >= 0, "well separated flight")
	# A and B overlap. The first shove must carry either of them into C
	# before its pair with C is tested, even though C was initially clear.
	var gap := TsfBodies.NEAR
	for side in [-1, 1]:
		a.pos = Vector3.ZERO
		b.pos = Vector3.RIGHT * (gap - 4.0)
		c.pos = Vector3.RIGHT * (-gap - 1.0 if side < 0 else b.pos.x + gap + 1.0)
		var start := c.pos.x
		bodies._pairs(0.0)
		_check(is_equal_approx(c.pos.x, start + side * 0.5), "stale position after contact")
