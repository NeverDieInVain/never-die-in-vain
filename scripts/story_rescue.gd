extends "res://scripts/story_follow.gd"
## Part of story.gd, split by layer (tools/split_gd.py; docs/architecture/README.md).
## Layer 8 of 12: reinforcements and rescues
## Holds no behaviour of its own beyond what was moved here verbatim; the finished
## object is story.gd, which extends the top layer.



func _zoom_check() -> void:
	if _zoom_wait.is_empty():
		return
	var t0: float = radio.started.get(String(_zoom_wait[1]), -1.0)
	if t0 >= float(_zoom_wait[3]) and radio.t - t0 >= float(_zoom_wait[2]):
		var c: Array = _zoom_wait[0]
		var o: Dictionary = _zoom_wait[5] if _zoom_wait.size() > 5 else {}
		_zoom_wait = []
		_zoom_show(c.slice(0, 5) + ([o] if not o.is_empty() else []))
	elif beat_t - float(_zoom_wait[4]) > 25.0:
		_zoom_wait = []  # (the line never went out)


func _zoom_show(c: Array) -> void:
	var opts: Dictionary = {}
	if not c.is_empty() and c.back() is Dictionary:
		opts = c.back()
		c = c.slice(0, c.size() - 1)
	if c.size() > 5:
		_zoom_wait = [c, String(c[5]), float(c[6]) if c.size() > 6 else 0.0, radio.t, beat_t, opts]
		return
	var z = Game.get("zoom")
	if z == null or not is_instance_valid(z) or not z.has_method("force"):
		if _log:
			LogBatch.out("STORY %.1f zoom_show: no zoom feature yet (Game.zoom.force), skipped" % m.mission_t)
		return
	var at: Vector3
	var who := _optics_who()  # (whose optics slave everyone's: the story's lead)
	if c[2] is String and flight.has(String(c[2])):
		# A wingmate (her machine, followed as it moves): the datalink puts her up in the corner (FIREFLIES'
		# Iwasaki climbing into the beam: the Developer 2026-10-21, report #6, "Iwasaki's death wasn't clear").
		var wm = flight[String(c[2])]
		if not wm.alive:
			return
		if _log:
			LogBatch.out("STORY %.1f zoom_show: x%.0f on %s's machine for %.1f s%s" % [m.mission_t, float(c[3]) if c.size() > 3 else 10.0, c[2], float(c[4]) if c.size() > 4 else 4.0,
				" (locked)" if bool(opts.get("locked", false)) else ""])
		z.force(wm, float(c[3]) if c.size() > 3 else 4.0, float(c[4]) if c.size() > 4 else 4.0, "DATALINK - " + String(c[2]), bool(opts.get("locked", false)))
		return
	if c[2] is String and String(c[2]) == "laser":
		# The first of the "lasers_down" cue's kills (the nearest Laser-class): the rescue's
		# opening shot, seen going up in the distance.
		if _laser_kills.is_empty():
			return
		var first: Array = _laser_kills[0]
		for lk in _laser_kills:
			if float(lk[0]) < float(first[0]):
				first = lk
		at = _cpos(first[1])
		at = Vector3(at.x, Terrain.height(at.x, at.z) + 6.0, at.z)
		who = "DATALINK"
	elif c[2] is String and groups.has(String(c[2])):
		# The nearest living Grappler-class (or anything) of that group: what she's showing them.
		var best := INF
		at = Vector3.INF
		for b in swarm.nest_blobs(int(groups[String(c[2])])):
			for cr in b["creatures"]:
				if Swarm.balive(cr) and (Swarm.bkind(cr) == "grappler" or at == Vector3.INF):
					var cp := _cpos(cr)  # (one still in the mass: where the formation has carried it, not where it was laid out)
					var d := _flat(cp, p.pos)
					if Swarm.bkind(cr) == "grappler" and d < best:
						best = d
						at = cp
					elif at == Vector3.INF:
						at = cp
		if at == Vector3.INF:
			return
		at = Vector3(at.x, Terrain.height(at.x, at.z) + 6.0, at.z)  # (one still in the mass carries no height)
	else:
		at = pt(c[2]) + Vector3(0, 6, 0)
	if _log:
		LogBatch.out("STORY %.1f zoom_show: x%.0f on %s for %.1f s%s" % [m.mission_t, float(c[3]) if c.size() > 3 else 10.0, at.round(), float(c[4]) if c.size() > 4 else 4.0,
			" (locked: Z can't close it)" if bool(opts.get("locked", false)) else ""])
	z.force(at, float(c[3]) if c.size() > 3 else 10.0, float(c[4]) if c.size() > 4 else 4.0, who, bool(opts.get("locked", false)))


func _prebuild_reinforcements() -> void:
	if not data.has("reinforce"):
		return
	for f in data["reinforce"]["wing"]:
		var off: Array = f.get("offset", [0.0, 0.0, 0.0])
		var o := Vector3(float(off[0]), float(off[1]), float(off[2]))
		var wm: Wingman = m.make_wingman(int(f["slot"]), String(f["cs"]), o, Vector3(p.pos.x, -500.0, p.pos.z), Color(0.62, 0.66, 0.74), Livery.ai(int(f.get("livery", 1))))
		wm.visible = false
		wm.process_mode = Node.PROCESS_MODE_DISABLED
		wm.position = wm.pos
		m.world_root.add_child(wm)
		_prebuilt[int(f["slot"])] = wm


## The main wing comes in from the south, flat out, and wades in around the player.
func _reinforce(eta: float, from_m := 0.0) -> void:
	if not rescuers.is_empty():
		_rescue_due = minf(_rescue_due, m.mission_t + eta)  # (ending B: they push the throttles)
		return
	var r: Dictionary = data["reinforce"]
	var from := pt(r["from"])
	if from_m > 0.0:
		# Out of nowhere: flat out at NOE, already this close on the base's side of the player.
		var spot := _rescue_spot()
		var dir := Vector3(from.x - spot.x, 0, from.z - spot.z).normalized()
		from = spot + dir * from_m
		from.y = Terrain.height(from.x, from.z)
	_rescue_due = m.mission_t + eta
	rescue_lead.pos = from + Vector3(0, 20, 0)
	rescue_lead.noe = true
	rescue_lead.agl = 20.0
	for f in r["wing"]:
		var off: Array = f.get("offset", [0.0, 0.0, 0.0])
		var o := Vector3(float(off[0]), float(off[1]), float(off[2]))
		var wm: Wingman = _prebuilt.get(int(f["slot"]))
		if wm != null and is_instance_valid(wm):
			_prebuilt.erase(int(f["slot"]))
			m.add_wingman_built(wm, from + o + Vector3(0, 20, 0))
		else:
			wm = m.add_wingman(int(f["slot"]), String(f["cs"]), o, from + o + Vector3(0, 20, 0), Color(0.62, 0.66, 0.74), Livery.ai(int(f.get("livery", 1))))
		wm.scripted = true
		wm.label = String(f.get("label", f["cs"]))
		var fl: Array = f.get("flank", [])
		if fl.size() == 3:
			wm.flank = Vector3(float(fl[0]), float(fl[1]), float(fl[2]))
		rescuers.append(wm)
		hud.names[wm.slot] = [wm.label, String(f.get("name", f["cs"]))]
	if _log:
		LogBatch.out("STORY %.1f reinforcements launched, over the player in %.0f s" % [m.mission_t, eta])


func _move_rescue(dt: float) -> void:
	if rescuers.is_empty():
		return
	var to := _rescue_spot() - rescue_lead.pos
	to.y = 0.0
	var d := to.length()
	var left := maxf(_rescue_due - m.mission_t, 0.5)
	# (FlightNav.rush: in at NOE on the promised ETA, then down over the player into jump mode to fight)
	rescue_lead.navi("STORY", "the reinforcements").rush(_rescue_spot(), clampf(d / left, 60.0, 300.0 if _pod_guard else 220.0), 400.0, 120.0, dt)


## Ejected while the reinforcements are on their way (ending B): once the pod is down they make
## straight for it and ring it, and everything that comes near it is shot to pieces. The pod is
## where the story ends, not the BETA (LastResort.pod_safe).
func _guard_pod(dt: float) -> void:
	var lr = Game.last_resort
	if lr == null or not p.alive:
		return
	if _pod_eject_at >= 0.0 and (p.downed or p.jump_lost) and p.phase == "mech":
		_down_t = maxf(_down_t, 0.0) + dt
		if _down_t >= _pod_eject_at:
			_pod_eject_at = -1.0
			lr.press_eject()
	if _pod_out_at >= 0.0 and lr.can_leave_pod():
		# --story-podout=<s>: the test pilot opens the landed pod and gets out s seconds after it's down.
		_pod_out_t += dt
		if _pod_out_t >= _pod_out_at:
			_pod_out_at = -1.0
			lr.press_eject()
	if (rescuers.is_empty() and not _rescue_hold) or p.phase == "mech":
		return
	if not _pod_guard:
		lr.pod_safe = true  # (a rescue is committed: nothing gets to the pod, in the air or down, while they come)
		if p.phase == "pod" and not p.grounded:
			return  # (still in the air)
		if rescuers.is_empty():
			return
		_pod_guard = true
		lr.pod_safe = true
		_rescue_due = minf(_rescue_due, m.mission_t + 6.0)  # (they push the throttles)
		for i in rescuers.size():
			var a := TAU * i / rescuers.size()
			rescuers[i].flank = Vector3(sin(a), 0, cos(a)) * 45.0
		var pl: Array = data.get("pod_lines", [])
		for k in pl.size():  # (next on the air, ahead of the story's queued lines; the urgent calls of the moment still go first)
			_queue.insert(k, [m.mission_t, String(pl[k]), false])
		for k in data.get("pod_swap", {}):
			radio.alias[String(k)] = [String(data["pod_swap"][k])]
		if _log:
			LogBatch.out("STORY %.1f pod down: the reinforcements ring it (due over it in %.1f s)" % [m.mission_t, _rescue_due - m.mission_t])
	# They shoot from the moment they're in range: the nearest to the pod first, a few at a time.
	var spot := _rescue_spot()
	if _flat(rescue_lead.pos, spot) > 1600.0:
		return
	_pod_fire_t -= dt
	if _pod_fire_t > 0.0:
		return
	_pod_fire_t = 0.12
	var near := Scan.near(swarm, spot, 170.0)
	near.sort_custom(func(x, y): return _flat(Swarm.bpos(x), spot) < _flat(Swarm.bpos(y), spot))
	var n := 0
	for c in near:
		if not Swarm.balive(c):
			continue
		var shooter: Wingman = rescuers[n % rescuers.size()]
		if not shooter.alive:
			continue
		m.weapons.wingman_fire(shooter.pos + Vector3(0, 9, 0), Swarm.bpos(c) + Vector3(0, 1.5, 0), 0.0, shooter.slot)
		swarm.hit(c, 999.0, Vector3.ZERO, shooter.slot)
		n += 1
		if n >= 5:
			break


func beta_nearest(at: Vector3) -> Array:
	var key := "%d,%d" % [roundi(at.x), roundi(at.z)]
	var hit = _bn_cache.get(key)
	if hit != null and m.mission_t - float(hit[0]) < 0.25:
		return hit[1]
	var near := INF
	var bp := Vector3.INF
	for bi in _advancing:
		if int(bi) < 0 or int(bi) >= swarm.blobs.size():
			continue
		var r := _nearest_of(swarm.blobs[bi], at)
		if float(r[0]) < near:
			near = float(r[0])
			bp = r[1]
	var c := Scan.nearest(swarm, at, 1500.0)
	if not c.is_empty() and String(Swarm.bkind_or(c, "")) != "laser" and _flat(Swarm.bpos(c), at) < near:
		near = _flat(Swarm.bpos(c), at)
		bp = Swarm.bpos(c)
	if bp != Vector3.INF:
		bp = Vector3(bp.x, Terrain.height(bp.x, bp.z) + 3.0, bp.z)
	var res := [near, bp]
	_bn_cache[key] = [m.mission_t, res]
	return res
