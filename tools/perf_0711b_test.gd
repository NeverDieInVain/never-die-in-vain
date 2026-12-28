extends SceneTree
## The 0.7.11 perf fixes, second round (2026-12-22), old against new: PilotRadio.cat_lines against the walk of every line, and HeavyLaser._pick
## (best first) against asking everyone. godot --headless --path . -s tools/perf_0711b_test.gd
const HL_SRC := """extends "res://scripts/heavy_laser.gd"
var prey := []
var ok := {}
var asked := 0
func _prey() -> Array: return prey
func _alive(who) -> bool: return who is ShipMark or who.live
func can_hit(who) -> bool:
	asked += 1
	return _alive(who) and ok.get(1000 + who.i if who is ShipMark else who.k, false)
func old_pick():
	var best = null
	var bs := INF
	var threat := ships_first and t - _hit_t < THREAT_T
	for who in _prey():
		if not can_hit(who): continue
		var g := _ground_of(who)
		var score := Vector2(g.x - pos.x, g.z - pos.z).length() - (100000.0 if g.y - Terrain.height(g.x, g.z) > DECK else 0.0) - (1000000.0 if threat else 0.0)
		if score < bs:
			bs = score
			best = who
	if ship_src != null:
		for e in ship_src.hl_ships():
			var sm := ShipMark.new()
			sm.i = int(e[0])
			sm.pos = e[1]
			if not can_hit(sm): continue
			var score := -50000.0 - float(e[2]) - (200000.0 if ships_first or (e.size() > 3 and bool(e[3])) else 0.0)
			if score < bs:
				bs = score
				best = sm
	return best
func key(w) -> int: return -1 if w == null else (1000 + w.i if w is ShipMark else w.k)
"""
class Prey extends RefCounted:
	var pos := Vector3.ZERO
	var live := true
	var k := 0
class Main extends RefCounted:
	var shots_dir := ""
class Ships extends Node:
	var l := []
	func hl_ships() -> Array: return l
	func hl_ship_pos(i: int) -> Vector3: return Vector3(i, 0, 0)
	func hl_ship_ok(_i: int) -> bool: return true

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	await process_frame
	var R = load("res://scripts/pilot_radio.gd")
	var lines: Dictionary = load("res://scripts/pilot_gen.gd").pool()["lines"]
	var cats := {"": 1, "nonsense": 1, "n_": 1}
	for lid in lines:
		cats[String(lid).get_slice(".", 0)] = 1
	var bad := 0
	var told := 0
	var tnew := 0
	R.cat_lines("")
	for cat in cats:
		var t0 := Time.get_ticks_usec()
		var a := []
		for lid in lines:
			if String(lid).begins_with(cat + "."):
				a.append(lid)
		var t1 := Time.get_ticks_usec()
		var b: Array = R.cat_lines(cat)
		tnew += Time.get_ticks_usec() - t1
		told += t1 - t0
		if a != b:
			bad += 1
	print("RADIO %d categories, %d lines: %d differ; %.1f -> %.2f us a look" % [cats.size(), lines.size(), bad, float(told) / cats.size(), float(tnew) / cats.size()])
	var S := GDScript.new()
	S.source_code = HL_SRC
	if S.reload() != OK:
		print("HEAVY LASER test script failed")
		quit(1)
		return
	var hl = S.new(Main.new(), Vector3.ZERO, 0.0)
	var ships := Ships.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var hbad := 0
	var some := 0
	var ao := 0
	var an := 0
	for n in 5000:
		hl.prey = []
		hl.ok = {}
		var p := rng.randf()
		for i in rng.randi_range(0, 14):
			var q := Prey.new()
			q.k = i
			q.live = rng.randf() < 0.85
			q.pos = Vector3(rng.randi_range(-4, 4) * 500.0, [0.0, 40.0, 400.0, 900.0][rng.randi() % 4], rng.randi_range(-4, 4) * 500.0)  # (a coarse grid: level scores too)
			hl.prey.append(q)
			hl.ok[i] = rng.randf() < p
		ships.l = []
		for i in rng.randi_range(0, 8):
			var e := [i, Vector3(i, 0, 0), rng.randi_range(0, 3) * 100]
			if rng.randf() < 0.3: e.append(rng.randf() < 0.5)
			ships.l.append(e)
			hl.ok[1000 + i] = rng.randf() < p
		S.ship_src = ships if rng.randf() < 0.8 else null
		hl.ships_first = rng.randf() < 0.4
		hl._hit_t = hl.t - (0.0 if rng.randf() < 0.5 else 1.0e6)
		hl.asked = 0
		var o: int = hl.key(hl.old_pick())
		ao += hl.asked
		hl.asked = 0
		hl._pick()
		an += hl.asked
		some += 1 if o >= 0 else 0
		if hl.key(hl.target) != o:
			hbad += 1
	print("HEAVY LASER 5000 picks (%d with a target): %d differ; sight asked %d -> %d" % [some, hbad, ao, an])
	print("PERF_0711B ", "PASS" if bad + hbad == 0 else "FAIL")
	S.ship_src = null
	hl.target = null
	hl.free()
	ships.free()
	quit(0 if bad + hbad == 0 else 1)
