extends Node
## (tools/beta_fall_shot_test.gd starts it) BETA shot while they fall (0.7.12, Swarm.fall_b): the example's first herd met by sight lines, real
## rounds, a burst and the missile seeker while it's in the air; its dead down with it as corpses; what it costs a tick. Headless.
var bad := 0


func _ready() -> void:
	_run.call_deferred()


func ok(yes: bool, what: String) -> void:
	print("%s  %s" % ["PASS" if yes else "FAIL", what])
	if not yes:
		bad += 1


func there(c: Dictionary) -> Vector3:
	return Swarm.bwhere(c) + Vector3(0, float(Swarm._HALF_H[Swarm.bkind(c)]), 0)


## The rounds flown for n ticks (the game's own pass isn't run while the flight's still on its way in).
func _fly(w, n: int) -> void:
	for i in n:
		await get_tree().physics_frame
		w._move_tracers(1.0 / 60.0)


func _run() -> void:
	get_tree().change_scene_to_file("res://main.tscn")
	await get_tree().scene_changed
	var m = get_tree().current_scene
	while m.get("story") == null or m.story == null or BetaDrop.live == null:
		await get_tree().physics_frame
	var sw: Swarm = Game.swarm
	var b: Dictionary = sw.nest_blobs(int(m.story.groups["op_first_fall"]))[0]
	var bi: int = sw.blobs.find(b)
	while not sw.fall_b.has(bi):
		await get_tree().physics_frame
	for i in 240:
		await get_tree().physics_frame
	var w = Game.weapons
	var up: Array = sw.fall_b[bi]
	ok(float(up[0]) > 200.0, "in the air: the lowest %.0f m up, spread %.0f m" % [up[0], up[1]])
	var alive := (b["creatures"] as Array).filter(func(c): return Swarm.balive(c))
	var hi := 0.0
	for c in alive:
		hi = maxf(hi, sw.fall_y(c))
	# sight lines from the ground, 700 m off: onto each of 60, and past the lot of them
	var met := 0
	var us := 0
	for k in 60:
		var c: Dictionary = alive[k * alive.size() / 60]
		var to := there(c)
		var eye := Vector3(b["pos"].x + 700.0, b["pos"].y + 20.0, b["pos"].z)
		var t0 := Time.get_ticks_usec()
		var got: Dictionary = sw.trace(eye, to + (to - eye).normalized() * 30.0)
		us += Time.get_ticks_usec() - t0
		if not got.is_empty() and sw.hit_point.distance_to(to) < 30.0 or is_same(got, c) or not got.is_empty():
			met += 1
	ok(met == 60, "%d of 60 sight lines meet a BETA in the air (%.0f us each)" % [met, us / 60.0])
	ok(sw.trace(b["pos"] + Vector3(700, 5, 0), b["pos"] + Vector3(-700, 5, 0)).is_empty(), "nothing on the ground under them yet")
	# the seeker
	var c0: Dictionary = alive[alive.size() / 2]
	var eye2 := there(c0) + Vector3(600, -100, 0)
	var sk = load("res://scripts/missile_seek.gd").new()
	var rk := PackedInt32Array()
	rk.resize(16)
	sk.start(eye2, (there(c0) - eye2).normalized(), 12.0, 2500.0, rk, {}, 1, INF)
	for i in 400:
		if sk.step(sw):
			break
	ok(sk.best != null and sw.fall_y(sk.best) > 100.0 and Swarm.bthere(sk.best), "the missile seeker finds one %.0f m up" % (sw.fall_y(sk.best) if sk.best != null else 0.0))
	# real rounds: 36 mm at 40 Tank-class, 120 m out
	var n0 := alive.size()
	var small := alive.filter(func(c): return Swarm.bkind(c) == "tank").slice(0, 40)
	for r in 8:
		for c in small:
			if Swarm.balive(c):
				var at := there(c)
				w._spawn(at + Vector3(0, 0, 60), Vector3(0, -60, -1100), 3.0, 0.0, 1.0, true, Game.player.slot)
		await _fly(w, 6)
	var left := alive.filter(func(c): return Swarm.balive(c)).size()
	ok(n0 - left >= 20, "36 mm rounds: %d of 40 aimed at killed, still %.0f m up" % [n0 - left, sw.fall_b[bi][0]])
	# a 120 mm slug and an HE burst
	var big := alive.filter(func(c): return Swarm.balive(c) and Swarm.bkind(c) == "grappler")
	if not big.is_empty():
		var g: Dictionary = big[0]
		var hp: float = Swarm.bhp(g)
		w._spawn(there(g) + Vector3(0, 0, 60), Vector3(0, -60, -1500), 14.0, 0.0, 3.0, true, Game.player.slot, Color(0, 0, 0, 0), 2.2, 1.0)
		await _fly(w, 6)
		ok(not Swarm.balive(g) or Swarm.bhp(g) < hp, "a slug into a Grappler-class in the air: hp %.1f -> %.1f" % [hp, Swarm.bhp(g) if Swarm.balive(g) else 0.0])
	left = alive.filter(func(c): return Swarm.balive(c)).size()
	var mid: Dictionary = alive.filter(func(c): return Swarm.balive(c))[left / 2]
	sw.splash_hit(there(mid), 60.0, 50.0, Game.player.slot)
	var left2 := alive.filter(func(c): return Swarm.balive(c)).size()
	ok(left2 < left and not Swarm.balive(mid), "a burst among them: %d killed" % (left - left2))
	# the cost: 300 rounds in the herd's box, a tick of the test
	var bp: Vector3 = b["pos"]
	for i in 300:
		w._spawn(bp + Vector3(randf_range(-150, 150), float(sw.fall_b[bi][0]) - 60.0, randf_range(-150, 150)), Vector3(0, 900, 0), 1.0, 0.0, 1.0, true, Game.player.slot)
	var worst := 0
	for i in 5:
		var t0 := Time.get_ticks_usec()
		w._move_tracers(1.0 / 60.0)
		worst = maxi(worst, Time.get_ticks_usec() - t0)
	ok(worst < 3000, "300 rounds under the herd: %.2f ms a tick at worst" % (worst / 1000.0))
	var dead := alive.filter(func(c): return not Swarm.balive(c))
	var early := dead.filter(func(c): return c.has("mv")).size()
	ok(early == 0, "%d of %d killed lie as corpses before they've landed" % [early, dead.size()])
	while sw.fall_b.has(bi):
		early = maxi(early, dead.filter(func(c): return c.has("mv")).size())
		await get_tree().physics_frame
	ok(early == 0, "the dead stay with the herd all the way down (%d early)" % early)
	for i in 240:
		await get_tree().physics_frame
	var down := dead.filter(func(c): return c.has("mv") or Swarm.bkind(c) in ["grappler", "destroyer"]).size()
	ok(down == dead.size() and not b.has("air_dead"), "%d of %d dead lie on the ground as corpses 4 s after" % [down, dead.size()])
	ok(not b.get("asleep", false) and sw.fall_b.get(bi) == null, "the rest woke")
	print("FALL SHOT TEST: %s" % ("PASS" if bad == 0 else "FAIL (%d)" % bad))
	get_tree().quit(1 if bad > 0 else 0)
