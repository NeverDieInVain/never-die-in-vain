extends Node
## (tools/fort_blast_test.gd starts it: it names the game's autoloads.)
var bad := 0


func _ready() -> void:
	_run.call_deferred()


func _say(ok: bool, what: String) -> void:
	bad += 0 if ok else 1
	print("FORTBLAST %s %s" % ["ok  " if ok else "BAD ", what])


func _legs(f) -> int:
	return f._n_severed()


func _run() -> void:
	var doc = JSON.parse_string(FileAccess.get_file_as_string("res://tools/fort_blast_op.json"))
	var why: String = load("res://scripts/custom_missions/variant.gd").check(doc)
	_say(why == "", "the mission passes the builder's check %s" % why)
	doc["changes"]["place"]["add"]["laser_one"]["beta"] = "tunneler"
	_say(load("res://scripts/custom_missions/variant.gd").check(doc) != "", "the same with a tunneler is refused")
	get_tree().change_scene_to_file("res://main.tscn")
	await get_tree().scene_changed
	var m = get_tree().current_scene
	while m.mission_t < 3.0:
		await get_tree().physics_frame
	var ref := "fort:op_laser_one"
	_say(OpStrains.of_ref(ref).size() == 1 and OpStrains.of_ref(ref)[0] is BigFortLaser, "the event's name finds the Fort-Laser")
	_say(OpStrains.spot_of(ref, Vector3.ZERO).is_finite(), "its marker has a place")

	_say(OpStrains.killed_of(ref) == 0, "none killed yet")
	print("FORTBLAST swarm %s, fort %s" % [Game.swarm.get_script().resource_path.get_file(), FortClass.all.map(func(f): return f.get_script().resource_path.get_file())])
	for f in FortClass.all.duplicate():
		var name_ := "Fort-Laser" if f is BigFortLaser else "Fort-class"
		# (one ordinary rocket first, by a pilot, against its body; then the heavy ones)
		var b0: float = f.body_hp
		var n := 0
		var legs1 := -1
		var line := ""
		while not f.dead and n < 40:
			n += 1
			Game.swarm.splash_hit(f.body_at() + Vector3.UP * 10.0, 210.0, 290.0, m.player.slot)
			if legs1 < 0:
				legs1 = _legs(f)
				line = "after one: body %.0f of %.0f, legs lost %d, a knee %.0f%s" % [f.body_hp, b0, legs1, f.knee_hp[0], ", eyes lit %d" % f._alight() if f is BigFortLaser else ""]
			await get_tree().physics_frame
		print("FORTBLAST      %s: %s; dead after %d, legs lost %d" % [name_, line, n, _legs(f)])
		_say(legs1 == 0, "%s: one heavy rocket on the body takes no leg" % name_)
		_say(f.dead and n >= 4 and n <= 14, "%s: enough of them on the body kill it (%d)" % [name_, n])
	_say(OpStrains.killed_of(ref) == 1, "the Fort-Laser counts as killed")
	for i in 60:
		await get_tree().physics_frame
	var done := str(m.story.get("objectives")) if "objectives" in m.story else ""
	print("FORTBLAST      objectives: ", done.left(300))
	# a direct hit on a knee, and the army's guns as they were
	var g := FortClass.new(m, Vector3(2500, Terrain.height(2500, 1500), 1500), 0.0)
	g.net_id = 77
	m.world_root.add_child(g)
	g.set_physics_process(false)
	await get_tree().physics_frame
	Game.swarm.splash_hit(g.knee_at(0) + Vector3.UP * 3.0, 15.0, 200.0, m.player.slot)
	_say(_legs(g) == 1, "a rocket on one knee takes that leg only (%d)" % _legs(g))
	Game.swarm.splash_hit(g.body_at(), 100.0, 200.0, 0)
	_say(_legs(g) > 1, "the army's shell on it still takes legs (%d)" % _legs(g))
	# rounds: the widths, both traces
	var h := FortClass.new(m, Vector3(2500, Terrain.height(2500, 500), 500), 0.0)
	h.net_id = 78
	m.world_root.add_child(h)
	h.set_physics_process(false)
	await get_tree().physics_frame
	h._tr_prep_pose()
	for i in range(1, 8):  # (the other legs and the hide out of the way: this one leg's width alone)
		h._tr_kf[i * 2] = Vector3(0, -500, 0)
		h._tr_kf[i * 2 + 1] = Vector3(0, -510, 0)
	for i in h._tr_hc.size():
		h._tr_hc[i] = Vector3(0, -500, 0)
	for t in [["shin", 0.5, 1.7], ["thigh", -0.6, 2.3], ["knee", 0.0, 2.4]]:
		var kn: Vector3 = h.knee_at(0)
		var ft: Vector3 = h._xf() * h._tr_kf[1]
		var ax := (kn - ft).normalized()
		var c := kn - ax * kn.distance_to(ft) * float(t[1]) if float(t[1]) > 0.0 else kn - ax * 8.0 * float(t[1])
		var side := ax.cross(Vector3.FORWARD).normalized()
		var fwd := side.cross(ax).normalized()
		var wide := 0.0
		for k in 60:
			var q := c + side * (k * 0.1)
			var r: Array = h.trace(q - fwd * 6.0, q + fwd * 6.0)
			var r2: Array = h._trace_nx(q - fwd * 6.0, q + fwd * 6.0) if FortClass._ft != null else r
			if r.is_empty() != r2.is_empty() and not (r.is_empty() and (r2[0] as Dictionary).has("hide")):
				_say(false, "%s: the two traces differ at %.1f m" % [t[0], k * 0.1])
			if r.is_empty() or int(r[0].get("knee", r[0].get("leg", -1))) != 0:
				break
			wide = k * 0.1
		_say(absf(wide - float(t[2])) < 0.16, "%s is hit out to %.1f m (want %.1f), native %s" % [t[0], wide, t[2], FortClass._ft != null])
	# NOE on an empty tank
	var p: PilotMech = m.player
	for fuel in [0.0, 50.0]:
		p.set_noe(false)
		p.pos = Vector3(0, Terrain.height(0, 0) + 600.0, 0)
		p.grounded = false
		p.vel = Vector3.ZERO
		var top := 0.0
		for i in 60:
			p.propellant = fuel
			if p.noe:
				p.leave_noe_to_assist()
			else:
				p.set_noe(true)
			await get_tree().physics_frame
			top = maxf(top, Vector2(p.vel.x, p.vel.z).length() * 3.6)
		if fuel == 0.0:
			_say(top < 5.0, "NOE and jump mode spammed for a second on an empty tank: %.0f km/h at most" % top)
		else:
			_say(top > 20.0, "the same with propellant still goes: %.0f km/h" % top)
	print("FORTBLAST %s, %d bad" % ["PASS" if bad == 0 else "FAIL", bad])
	get_tree().quit(1 if bad else 0)
