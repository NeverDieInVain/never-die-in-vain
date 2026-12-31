extends Node
## (tools/pintle_all_test.gd starts it: it names the game's autoloads.) The player stands 220 m from each in turn with PINTLE AUTO on: is it
## the guns' mark, do they fire, does it lose anything.
var bad := 0


func _ready() -> void:
	_run.call_deferred()


func _say(ok: bool, what: String) -> void:
	bad += 0 if ok else 1
	print("PINTLEALL %s %s" % ["ok  " if ok else "BAD ", what])


func _left(b) -> float:
	if b is FortClass:
		var s := float(b.body_hp)
		for k in 8:
			s += float(b.knee_hp[k]) if not b.severed & (1 << k) else 0.0
		return s
	return float(b.hp)


func _run() -> void:
	var doc = JSON.parse_string(FileAccess.get_file_as_string("res://tools/pintle_all_op.json"))
	var why: String = load("res://scripts/custom_missions/variant.gd").check(doc)
	_say(why == "", "the mission passes the builder's check %s" % why)
	get_tree().change_scene_to_file("res://main.tscn")
	await get_tree().scene_changed
	var m = get_tree().current_scene
	while m.mission_t < 3.0:
		await get_tree().physics_frame
	var p: PilotMech = m.player
	p.input_enabled = false
	p.auto["fire"] = false  # (the guns run with the controls off only for an autopilot)
	p.invuln = true
	var w = Game.weapons
	var marks: Array = []
	for f in FortClass.all:
		marks.append(["Fort-Laser" if f is BigFortLaser else "Fort-class", f, "fort"])
	for h in HeavyLaser.all:
		marks.append(["Heavy Laser-class", h, "heavy_laser"])
	for r in Reaver.all:
		marks.append(["the Reaver", r, "reaver"])
	for b in BigCreature.all + AlphaTank.all:
		marks.append([b.get_script().resource_path.get_file(), b, "big"])
	print("PINTLEALL      ", marks.map(func(x): return x[0]))
	_say(marks.size() >= 7, "%d big ones on the map" % marks.size())
	if not w.pintle_auto:
		w.toggle_pintle_auto()
	for x in marks:
		var b = x[1]
		if not is_instance_valid(b):
			_say(false, "%s is gone before its turn" % x[0])
			continue
		await _stand(m, b.pos)
		var had := _left(b)
		var on := 0
		var fire := 0
		var seen := {}
		for i in 600:
			await get_tree().physics_frame
			_full(w)
			for g in 2:
				var c: Dictionary = w._auto_tgt[g]
				if not c.is_empty():
					seen[Swarm.bkind_or(c, "")] = int(seen.get(Swarm.bkind_or(c, ""), 0)) + 1
					if c.get("auto") == b:
						on += 1
						fire += 1 if w.auto_firing(g) else 0
			if not is_instance_valid(b) or _left(b) <= 0.0:
				break
		var lost := had - (_left(b) if is_instance_valid(b) else 0.0)
		if is_instance_valid(b):
			var to: Vector3 = Weapons.big_at(b.get_meta("auto_rec"), p.origin()) - p.origin()
			print("PINTLEALL      %s from the machine: %.0f m, %.0f deg off the nose, %.0f deg up; machine %.0f m up" % [x[0], to.length(), rad_to_deg(absf(angle_difference(p.yaw, atan2(-to.x, -to.z)))), rad_to_deg(asin(to.normalized().y)), p.agl])
		_say(on > 60 and fire > 30 and lost > 0.0, "%s: gun ticks on it %d, firing %d, it lost %.0f of %.0f; marks %s" % [x[0], on, fire, lost, had, seen])
		# killed: let go of at once
		if x[0] == "Fort-class" and is_instance_valid(b):
			b._die()
			for i in 20:
				await get_tree().physics_frame
			_say(not w._auto_tgt.any(func(c): return c.get("auto") == b), "a dead one is let go of")
	# the Soldier-class
	var mid := Vector3.INF
	for bl in Game.swarm.blobs:
		for c in bl["creatures"]:
			if Swarm.bkind(c) == "warrior" and Swarm.balive(c):
				mid = Swarm.bwhere(c)
				break
		if mid.is_finite():
			break
	_say(mid.is_finite(), "a herd of Soldier-class")
	await _stand(m, mid, 120.0)
	var n := 0
	var fired := 0
	for i in 900:
		await get_tree().physics_frame
		_full(w)
		for g in 2:
			if Swarm.bkind_or(w._auto_tgt[g], "") == "warrior":
				n += 1
				fired += 1 if w.auto_firing(g) else 0
	_say(n > 60 and fired > 30, "Soldier-class: gun ticks on them %d, firing %d" % [n, fired])
	# told to leave the big ones: the pilot's word
	var os = Weapons.TsfOs
	os.run("pylon ignore big beta", null)
	_say(not os.allows(0, {"kind": "fort", "alive": true, "pos": p.pos}, p.pos) and os.allows(0, {"kind": "heavy_laser", "alive": true, "pos": p.pos}, p.pos), "IGNORE BIG BETA leaves a Fort-class, not a Heavy Laser-class")
	os.run("pylon target lasers", null)
	_say(os.allows(0, {"kind": "heavy_laser", "alive": true, "pos": p.pos}, p.pos), "TARGET LASERS takes a Heavy Laser-class")
	os.run("pylon reset", null)
	# what it costs a scan
	var t0 := Time.get_ticks_usec()
	for i in 200:
		Weapons.auto_bigs(p.origin())
	print("PINTLEALL      auto_bigs %.0f us a look, %d of them" % [(Time.get_ticks_usec() - t0) / 200.0, marks.size()])
	print("PINTLEALL %s, %d bad" % ["PASS" if bad == 0 else "FAIL", bad])
	get_tree().quit(1 if bad else 0)


func _full(w) -> void:
	for g in w.guns["pintles"]:
		g["left"] = maxi(int(g["left"]), 200)
	Game.player.propellant = 100.0


func _stand(m, at: Vector3, d := 220.0) -> void:
	var p: PilotMech = m.player
	var best := Vector3.INF
	var flat := INF
	for k in 16:
		var q := at + Vector3(sin(k * TAU / 16.0), 0, cos(k * TAU / 16.0)) * d
		q.y = Terrain.height(q.x, q.z)
		if Wingman.los_exact(q + Vector3(0, 14, 0), at + Vector3(0, 12, 0)):
			if absf(q.y - at.y) < flat:  # (the most level: the arms bear only so far up and down)
				flat = absf(q.y - at.y)
				best = q
	if not best.is_finite():
		best = at + Vector3(0, 0, d)
		best.y = Terrain.height(best.x, best.z)
	p.pos = best
	p.vel = Vector3.ZERO
	p.yaw = atan2(-(at.x - best.x), -(at.z - best.z))
	p.yaw_target = p.yaw
	for i in 60:
		await get_tree().physics_frame
