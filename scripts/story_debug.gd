extends "res://scripts/story_endings.gd"
## Part of story.gd, split by layer (tools/split_gd.py; docs/architecture/README.md).
## Layer 12 of 12: debug presets and skips, audits and logs, test hooks and the --auto=story autopilot
## Holds no behaviour of its own beyond what was moved here verbatim; the finished
## object is story.gd, which extends the top layer.



## The flight lead's orders: mode (route / climb / flee: NOE toward "to"; fight: jump mode on
## the spot; hold), speed, NOE height.
func _set_lead(l: Dictionary) -> void:
	_op_own = l
	if not op_mark.is_empty() and not bool(data.get("open_map", false)) and not (String(l.get("mode", "hold")) == "hold" and String(beat.get("stage", "")) == "start"):
		# (A MISSION MAKER'S MARK: she flies to it whatever the stage's own orders are; parked at the start she waits for the off)
		l = {"mode": "plan", "to": "@waypoint" if str(op_mark["waypoint"]).begins_with("ally:") or OpStrains.is_ref(op_mark["waypoint"]) else op_mark["waypoint"], "speed": clampf(float(l.get("speed", 130.0)), 110.0, 160.0), "agl": 12.0, "end": "post", "op": true}
	_arrived = false
	_held = false
	_lead_mode = String(l.get("mode", "hold"))
	if l.has("to"):
		_lead_to = _wp_to_point() if _wp_to(l) else pt(l["to"])
		_lead_to_name = l["to"]
	_via.clear()
	_via_src.clear()
	_lead_spec = l
	if _lead_mode == "plan":
		_plan_start(l)
	_no_retreat = false
	if bool(l.get("no_retreat", false)) and _lead_mode == "route" and not l.has("via"):
		# "no_retreat": a route to a place short of the beat's waypoint (LASERJAGD's found beats: to the
		# go point 1.8 km short of the wave) isn't flown back out to when the flight is already closer
		# (it found them from 500 m: the SL turned and flew 1 km away from the marked wave): it holds there.
		var ref := _waypoint()
		if _flat(lead.pos, ref) < _flat(_lead_to, ref):
			# (flying: where she eases to a stop on her heading, not a U-turn back onto the spot she called it at:
			# that was a 20 g snap round at 70 m/s, the Developer 2026-10-23 #2)
			var hv0 := Vector3(lead.vel.x, 0.0, lead.vel.z)
			var ahead := minf(hv0.length_squared() / (2.0 * 12.0), 600.0) if hv0.length() > 20.0 else 0.0
			_lead_to = Vector3(lead.pos.x, 0.0, lead.pos.z) + (hv0.normalized() * ahead if ahead > 0.0 else Vector3.ZERO)
			_no_retreat = true
			if _log:
				LogBatch.out("STORY %.1f lead: already %.0f m from the waypoint, nearer than its 'to' (%.0f m): it holds here" % [m.mission_t, _flat(lead.pos, ref), _flat(pt(l["to"]), ref)])
	_lead_stop = float(l.get("stop", 0.0))
	_lead_land = bool(l.get("land", false))
	for v in (l.get("via", []) if _lead_mode != "plan" else []):  # (a plan's vias are its own: FlightRoute)
		_via.append(pt(v))
		_via_src.append(v)
	# (turn points already as good as behind the lead are skipped: a route picked up mid-way, e.g.
	# the run starting wherever the climb left the flight)
	while _via.size() >= 2 and _flat(lead.pos, _via[1]) < _flat(_via[0], _via[1]):
		_via_pop()
	if bool(l.get("pick_up", false)) and not _via.is_empty():
		# ("pick_up": a long route joined wherever the lead is on it (FIREFLIES' run: the laser
		# hit's point on the climb's course varies; a debug scene starts part-way): on from the leg
		# nearest the lead, never back round to a turn point it's already past)
		var path: Array = _via.duplicate()
		path.append(_lead_to)
		var best := 0
		var best_d := INF
		for i in path.size() - 1:
			var d := _seg_dist(lead.pos, path[i], path[i + 1])
			if d < best_d - 1.0:
				best_d = d
				best = i
		for i in best + 1:
			if not _via.is_empty():
				_via_pop()
		if bool(l.get("ahead", false)):
			# ("ahead": joined from off to the side (FIREFLIES' dive: the laser hit comes ~1 km west of the
			# run's first legs), the end of the nearest leg can lie behind her: on to the first turn point
			# that isn't behind the way she's going, so she never doubles back to reach the route)
			var hv := Vector3(lead.vel.x, 0, lead.vel.z)
			while hv.length() > 5.0 and _via.size() > 1:
				var v0: Vector3 = _via[0]
				if Vector3(v0.x - lead.pos.x, 0, v0.z - lead.pos.z).dot(hv) >= 0.0:
					break
				_via_pop()
	_lead_approach = l.get("approach", {})
	_lead_short_of = l.get("short_of", {})
	_lead_short_held = false
	_lead_speed = minf(float(l.get("speed", 90.0)), Wingman.wing_speed)  # (WINGMEN'S SPEED: an AI lead's too; the kill doctrine has its own)
	_lead_accel = float(l.get("accel", 0.0))
	_lead_ramp = Vector2(lead.vel.x, lead.vel.z).length()
	_ring_standoff = float(l.get("standoff", 250.0))
	var rd = l.get("ring_dir", [])
	_ring_back = rd is String and String(rd) == "back"  # ("back": behind the waypoint group's columns, whichever way they roll)
	var rdir: Array = rd if rd is Array else []
	_ring_dir = Vector3(float(rdir[0]), 0, float(rdir[1])).normalized() if rdir.size() == 2 else Vector3.ZERO
	# "give": {"to": place, "standoff": m}: a hold that gives ground (REFUGEE EXTRACTION's posts in
	# front of the town): while a formation's mass is within standoff m, or its broken-off ones are
	# close, the post slides back toward "to" (and creeps forward again once it's clear), so the
	# flight fights the front of the herd at its own range instead of being walked over by it.
	_icpt_called = false  # (the intercept: called once a beat)
	var gv: Dictionary = l.get("give", {}) if _lead_mode == "hold" else {}
	if gv.is_empty():
		_give_sd = 0.0
	else:
		var gto := pt(gv["to"])
		if _give_sd <= 0.0 or _flat(gto, _give_to) > 1.0 or _flat(_lead_to, _give_from) > 1.0:
			_give_t = 0.0
		_give_from = _lead_to
		_give_to = gto
		_give_sd = float(gv.get("standoff", 260.0))
	lead.agl = float(l.get("agl", 12.0))
	_noe_next = _lead_mode in ["route", "climb", "flee", "plan"]
	_pace_order()
	if not OrderPace.pending(_order_tk):
		lead.noe = _noe_next
	_plan_update("lead " + _lead_mode)


func _count_barks(dt: float) -> void:
	# Prompt or not at all (the Developer: "points scoring barks happen after kills, out of time"):
	# a rung crossed is called at once if the radio's free, over the chatter (never the plot) within
	# `wait` s, else dropped; a rung crossed inside the `gap` after the last call is skipped, never
	# said late. The count is read every tick, so the call is for the kill that just happened.
	var cb: Dictionary = data.get("count_barks", {})
	if cb.is_empty():
		return
	var cs := String(cb["cs"])
	if not flight.has(cs) or not flight[cs].alive or flight[cs]._end_t >= 0.0 or blow_on(flight[cs]) or (not _rush.is_empty() and _rush.get("wm") == flight[cs]):
		_count_pend = ""  # (dead, or dying: his scream is the last thing he says, never a score after it)
		return
	var kills := int(Game.stats.get(slots[cs], {}).get("kills", 0))
	var ladder: Array = cb["ladder"]
	var hit := -1
	while _count_i < ladder.size() and kills >= int(ladder[_count_i]):
		hit = _count_i
		_count_i += 1
	var live: bool = String(beat.get("id", "")) in cb.get("beats", [])
	if hit >= 0:
		if live and m.mission_t >= _count_next:
			_count_pend = String(cb["line"]) % int(ladder[hit])  # (a newer rung replaces one still waiting)
			_count_wait = 0.0
		elif _log:
			LogBatch.out("STORY %.1f count rung %d skipped (%s)" % [m.mission_t, int(ladder[hit]), "too soon after the last" if live else "not this beat"])
	if _count_pend == "":
		return
	_count_wait += dt
	if radio.current.is_empty() and radio.queue.is_empty() and _queue.is_empty():
		radio.step_on(_count_pend)  # (on the air now: not queued behind anything)
	elif _count_wait >= float(cb.get("wait", 1.5)) and radio._top_tier() < 2:
		radio.step_on(_count_pend)
	elif _count_wait >= float(cb.get("wait", 1.5)):
		if _log:
			LogBatch.out("STORY %.1f count bark %s dropped: the plot's on the air" % [m.mission_t, _count_pend])
		_count_pend = ""
		return
	else:
		return
	if _log:
		LogBatch.out("STORY %.1f count bark %s (%s at %d kills, %.1f s after the rung)" % [m.mission_t, _count_pend, cs, kills, _count_wait])
	_count_pend = ""
	_count_next = m.mission_t + float(cb.get("gap", 10.0))


## (tests, --auditlog: every 3 s the beat's sense in one line: the objective, the waypoint, where the
## lead is going and is, the player, the flight (alive, distance to the lead), and each awake BETA group
## (living, its middle, how far from the waypoint): does the marker match what's happening?)
func _audit_log() -> void:
	if not _audit_placed:
		_audit_placed = true
		# Once: every fixed place the beats send the flight to (start, waypoint, the lead's to / via):
		# on the map, on dry ground? (an arrival in the sea or off the map is nonsense)
		var seen := {}
		for id in order:
			var b: Dictionary = beats[id]
			var ps: Array = [b.get("start", null), b.get("waypoint", null)]
			var l: Dictionary = b.get("lead", {})
			ps.append(l.get("to", null))
			ps.append_array(l.get("via", []))
			for v in ps:
				if v == null or (v is String and (String(v) in ["lead", "@prev_exit"] or String(v).begins_with("group:") or String(v).begins_with("mass:") or String(v).begins_with("alive:") or String(v).begins_with("near:") or String(v).begins_with("lasers:") or String(v).begins_with("tracked:") or String(v).begins_with("fort:"))):
					continue
				var q := pt(v)
				var k := "%.0f,%.0f" % [q.x, q.z]
				if seen.has(k):
					continue
				seen[k] = true
				var wd := Terrain.water_depth(q.x, q.z)
				LogBatch.out("AUDIT place %s %s at (%.0f, %.0f): h %.1f m, %s%s%s" % [id, str(v), q.x, q.z, Terrain.height(q.x, q.z), Terrain.ground_kind(q.x, q.z),
					"" if Terrain.in_bounds(q.x, q.z) else ", OFF THE MAP", (", IN THE SEA %.1f m" % wd) if wd > 0.3 else ""])
	var wp := _waypoint()
	var s := "AUDIT %.0f %s t%.0f \"%s\" wp(%.0f,%.0f) lead %s at (%.0f,%.0f) to (%.0f,%.0f) %.0f m from wp; you (%.0f,%.0f) %.0f m from wp, %.0f m from lead" % [
		m.mission_t, beat.get("id", ""), beat_t, hud.objective, wp.x, wp.z, _lead_mode, lead.pos.x, lead.pos.z,
		_lead_to.x, _lead_to.z, _flat(lead.pos, wp), p.pos.x, p.pos.z, _flat(p.pos, wp), _flat(p.pos, lead.pos)]
	for cs in flight:
		var w: Wingman = flight[cs]
		s += "  %s:%s" % [cs, ("%.0fm" % _flat(w.pos, lead.pos)) if w.alive else "KIA"]
	for g in groups:
		var n := 0
		var c := Vector3.ZERO
		var awake := false
		var nd := 0
		for b in swarm.nest_blobs(int(groups[g])):
			if not b.get("asleep", false):
				awake = true
			for cr in b["creatures"]:
				if swarm._alive[cr["id"]] != 0:
					n += 1
					if swarm._det[cr["id"]] != 0:
						nd += 1
					c += (swarm._pos[cr["id"]] if swarm._det[cr["id"]] != 0 else (b["pos"] as Vector3) + Swarm.boff(cr))
		if n > 0:
			c /= n
			s += "  [%s%s %d (%d off the mass) at (%.0f,%.0f) %.0f m from wp, %.0f m from you]" % [g, "" if awake else " asleep", n, nd, c.x, c.z, _flat(c, wp), _flat(c, p.pos)]
	print(s)


## --pressurelog (tuning the pace): every 5 s, the BETA alive round the flight (hunting, or in a
## formation's mass whose centre is that close), by kind; who of the flight is down; the kills by slot.
func _pressure_log() -> void:
	var at := _flight_pos()
	var n3 := {}
	var n6 := 0
	for c in swarm._active:
		if swarm._alive[c["id"]] != 0 and swarm._ki[c["id"]] != Swarm.K_LASER:
			var d := _flat(swarm._pos[c["id"]], at)
			if d < 600.0:
				n6 += 1
				if d < 300.0:
					n3[Swarm.bkind(c)] = int(n3.get(Swarm.bkind(c), 0)) + 1
	var mass6 := 0
	for b in swarm.blobs:
		if b.get("asleep", false):
			continue
		var d := _flat(b["pos"], at)
		if d >= 600.0:
			continue
		for c in b["creatures"]:
			if swarm._alive[c["id"]] != 0 and swarm._det[c["id"]] == 0 and swarm._ki[c["id"]] != Swarm.K_LASER:
				mass6 += 1
	var down := []
	for cs in flight:
		var w: Wingman = flight[cs]
		if w.alive and w.downed:
			down.append(cs)
	var k := []
	for sl in Game.stats:
		k.append("%d:%d" % [sl, int(Game.stats[sl]["kills"])])
	var t3 := 0
	for kk in n3:
		t3 += int(n3[kk])
	var peels := 0
	var thrash := 0
	for cs in flight:
		peels += int(flight[cs].guard_peels)
		thrash += int(flight[cs]._swamp_thrash)
	LogBatch.out("PRESSURE %.0f %s %.0f  hunting<300 %d %s  hunting<600 %d  mass<600 %d  down [%s]  kills %s  guard peels %d  swamps thrashed off %d" % [m.mission_t, beat.get("id", ""), beat_t,
		t3, JSON.stringify(n3), n6, mass6, ",".join(down), " ".join(k), peels, thrash])


## (tests, --senselog: every 5 s, does the HUD make sense? The beat and its objective, the waypoint
## and its marker, where the lead is and is going (closing on the waypoint or not), the player, the
## BETA hunting and the Laser-class alive)
func _sense_log() -> void:
	var wp: Vector3 = hud.waypoint
	var lv := Vector2(lead.vel.x, lead.vel.z)
	var to_wp := Vector2(wp.x - lead.pos.x, wp.z - lead.pos.z)
	var closing := lv.dot(to_wp.normalized()) if to_wp.length() > 1.0 else 0.0
	var lz := 0
	for cr in swarm.lasers:
		if swarm._alive[cr["id"]] != 0:
			lz += 1
	LogBatch.out("SENSE %.0f %s | '%s' / '%s' %s | wp %s (%.0f, %.0f) %s r%.0f '%s' | lead %s (%.0f, %.0f) -> (%.0f, %.0f) %.0f m/s, %.0f m to wp, closing %+.0f | you (%.0f, %.0f) %.0f m to wp, %.0f m to lead | hunting %d, lasers %d" % [
		m.mission_t, beat.get("id", ""), hud.objective, hud.objective_key, hud.objective_note, str(wp_spec()) + (" (DETOUR)" if not detour.is_empty() else ""),
		wp.x, wp.z, hud.marker_kind, hud.marker_r, hud.marker_label, _lead_mode, lead.pos.x, lead.pos.z, _lead_to.x, _lead_to.z,
		lv.length(), to_wp.length(), closing, p.pos.x, p.pos.z, _flat(p.pos, wp), _flat(p.pos, lead.pos), swarm._active.size(), lz])
	# Once a holding beat: the ground round where the lead holds (trees standing within 60 / 150 m: the
	# coast's hold behind the trench was forest; the mission's "clearings" make it open ground).
	if _lead_mode == "hold" and m.props != null and _sense_hold_beat != String(beat.get("id", "")):
		_sense_hold_beat = String(beat.get("id", ""))
		var n60 := 0
		var n150 := 0
		for id in m.props.tree_solids.size():
			var box: AABB = m.props.tree_solids[id]
			if box.size.y <= 1.0 or m.props.is_building(id):
				continue
			var dd := Vector2(box.get_center().x - _lead_to.x, box.get_center().z - _lead_to.z).length()
			if dd < 150.0:
				n150 += 1
				if dd < 60.0:
					n60 += 1
		LogBatch.out("SENSE %.0f the hold at (%.0f, %.0f): %d trees within 60 m, %d within 150 m; forest density there %.2f" % [m.mission_t, _lead_to.x, _lead_to.z, n60, n150, Terrain.zone_at(_lead_to.x, _lead_to.z).a])
	# Where the flight stands still (parked at the start, holding): any tree or building standing in a
	# machine's footprint (a prop's box within 6 m of it, still standing)?
	if (_lead_mode == "hold" or m.mission_t < 6.0) and m.props != null:
		var who := {"you": p.pos}
		for w in Game.wing:
			if w.alive:
				who["%02d" % int(w.slot)] = w.pos
		var s := ""
		for k in who:
			var q: Vector3 = who[k]
			var n := 0
			var what := ""
			for id in m.props.tree_solids.size():
				var box: AABB = m.props.tree_solids[id]
				if box.size.y > 1.0 and absf(box.get_center().x - q.x) < box.size.x * 0.5 + 6.0 and absf(box.get_center().z - q.z) < box.size.z * 0.5 + 6.0:
					n += 1
					what = "%s kind %d %s" % ["building" if m.props.is_building(id) else "prop", int(m.props.prop_kind[id]), str(box.size.round())]
			if n > 0:
				s += " %s %d (%.0f m agl, at %.0f, %.0f; %s)" % [k, n, q.y - Terrain.height(q.x, q.z), q.x, q.z, what]
		if s != "":
			LogBatch.out("SENSE %.0f props in a parked / holding machine's footprint:%s" % [m.mission_t, s])


func _field_log(dt: float) -> void:
	_field_t -= dt
	if _field_t > 0.0:
		return
	_field_t = 1.0
	var n300 := 0
	var n600 := 0
	var gr600 := 0
	var gr_mass := 0
	var gr_still := 0
	var gr_seen2 := {}
	var gr_md := INF
	var gr_mi := ""
	var inbound := 0
	var roll_d := INF
	for bi in swarm.blobs.size():
		var b: Dictionary = swarm.blobs[bi]
		if b.get("asleep", false):
			continue
		var bp: Vector3 = b["pos"]
		var rolling := _advancing.has(bi)
		if rolling:
			roll_d = minf(roll_d, _flat(bp, p.pos))
		for c in b["creatures"]:
			if swarm._alive[c["id"]] == 0 or swarm._ki[c["id"]] == Swarm.K_LASER:
				continue
			var cp: Vector3 = swarm._pos[c["id"]] if swarm._det[c["id"]] != 0 else bp + Swarm.boff(c)
			var d := _flat(cp, p.pos)
			if d < 300.0:
				n300 += 1
			if d < 600.0:
				n600 += 1
				if swarm._ki[c["id"]] == Swarm.K_GRAPPLER:
					gr600 += 1
					# (Grapplers standing still: still in their formation's mass, or broken off and not moving;
					# the Developer 2026-10-21, FIREFLIES report #11)
					if swarm._det[c["id"]] == 0:
						gr_mass += 1
						if d < gr_md:
							gr_md = d
							gr_mi = "#%d %s%s" % [bi, "rolling" if rolling else "parked", " column" if b.has("column") else ""]
					else:
						var last = _gr_seen.get(int(c["id"]))
						if last != null and _flat(cp, last) < 2.0 and not Swarm.blatched(c) and not c.has("swing"):
							gr_still += 1
						gr_seen2[int(c["id"])] = cp
			if rolling and swarm._det[c["id"]] == 0:
				inbound += 1
	var alts := ""
	for cs in flight:
		if flight[cs].alive:
			alts += " %s:%.0f" % [cs, flight[cs].agl]
	_gr_seen = gr_seen2
	LogBatch.out("FIELD %.0f %s t%.0f  <300m %d  <600m %d (grap %d: %d in a mass (nearest %.0f m, %s), %d broken off standing)  hunting %d%s  rolling %d (%d BETA, nearest %.0f m)  kills %d  agl you:%.0f%s" % [
		m.mission_t, beat.get("id", ""), beat_t, n300, n600, gr600, gr_mass, gr_md, gr_mi, gr_still, swarm._active.size(), " (FULL: masses held)" if swarm.mass_held else "", _advancing.size(), inbound, roll_d, m.kills, p.agl, alts])


func _tide(dt: float) -> void:
	if _stream.is_empty():
		return
	if m.mission_t < lull_until:
		return
	if _stream["dyn"]:
		_stream["to"] = _flight_pos()
	_stream["t"] = float(_stream["t"]) - dt
	_stream["since"] = float(_stream["since"]) + dt
	if int(_stream["low"]) > 0 and float(_stream["t"]) > 0.0 and float(_stream["since"]) >= float(_stream["gap"]):
		# (the lull check: twice a second)
		_stream["look"] = float(_stream["look"]) - dt
		if float(_stream["look"]) <= 0.0:
			_stream["look"] = 0.5
			var tq := Time.get_ticks_usec()
			var n := _beta_within(_stream["to"], float(_stream["r"]))
			if _prof_on and randf() < 0.1:
				LogBatch.out("PROF story: lull check %.3f ms (%d within)" % [(Time.get_ticks_usec() - tq) / 1000.0, n])
			if n < int(_stream["low"]):
				_stream["why"] = " (a lull: %d within %.0f m)" % [n, float(_stream["r"])]
				_stream["t"] = 0.0
	if float(_stream["t"]) > 0.0:
		return
	if _advancing.size() >= 6 or swarm._active.size() >= 260:
		_stream["t"] = 1.0  # (the field's full: the next one as soon as there's room)
		return
	_stream["t"] = float(_stream["every"])
	var why: String = _stream.get("why", "")
	_stream["why"] = ""
	var bl: Array = []
	for g in _stream["groups"]:
		bl.append_array(swarm.nest_blobs(int(groups[String(g)])))
	var to: Vector3 = _stream["to"]
	for k in bl.size():
		var b: Dictionary = bl[(int(_stream["i"]) + k) % bl.size()]
		var bi := swarm.blobs.find(b)
		if not _stream_dir.has(bi):
			var bp: Vector3 = b["pos"]
			var brg: Array = _stream["bearings"]
			if _flat(bp, to) > 3000.0 and b.has("column"):
				# (another fight's stream: it comes in the way it's built, head first)
				_stream_dir[bi] = b["column"]
			elif _flat(bp, to) > 3000.0 and not brg.is_empty():
				var a := deg_to_rad(float(brg[int(_stream["bi"]) % brg.size()]))
				_stream["bi"] = int(_stream["bi"]) + 1
				_stream_dir[bi] = Vector3(sin(a), 0, -cos(a))
			else:
				_stream_dir[bi] = Vector3(bp.x - to.x, 0, bp.z - to.z).normalized()
		if b.get("asleep", false):
			b["asleep"] = false
			(b["node"] as Node3D).visible = true
		elif _advancing.has(bi) or _flat(p.pos, b["pos"]) < 900.0 or not _spent(b):
			continue  # still coming, or the wing's still near what's left of it
		else:
			var n := swarm.story_revive(b)
			if _log:
				LogBatch.out("STORY %.1f tide: formation %d recycled (%d back)" % [m.mission_t, bi, n])
		swarm.move_formation(b, to + _stream_dir[bi] * float(_stream["dist"]))
		_advancing[bi] = [to, float(_stream["speed"]) * swarm.speed_k, _stream["dyn"]]
		_rolls[bi] = int(_rolls.get(bi, 0)) + 1
		_stream["since"] = 0.0
		_stream["i"] = (int(_stream["i"]) + k + 1) % bl.size()
		if _log:
			LogBatch.out("STORY %.1f tide: formation %d rolls in%s" % [m.mission_t, bi, why])
		return
	if int(_stream["low"]) > 0:
		# No lulls, and nothing left to send: the wing has stood its ground over every one of
		# them. The spent formation with the most to give is taken back, all but its dead (and
		# hunters) within TIDE_KEEP_R of the player, which stay where they are: what comes back
		# was lying far out, among the smoke and the rest of the carpet.
		var best := {}
		var best_n := 0
		for b in bl:
			var bi := swarm.blobs.find(b)
			if b.get("asleep", false) or _advancing.has(bi):
				continue
			var live := 0
			var back := 0
			for c in b["creatures"]:
				if swarm._alive[c["id"]] != 0 and swarm._det[c["id"]] == 0:
					live += 1
				elif swarm._ki[c["id"]] != Swarm.K_LASER and not Swarm.blatched(c) and _flat(swarm._pos[c["id"]], p.pos) > TIDE_KEEP_R:
					back += 1
			if live < (b["creatures"] as Array).size() / 3 and back > best_n:
				best = b
				best_n = back
		if best_n >= 20:
			var bi := swarm.blobs.find(best)
			var n := swarm.story_revive(best, p.pos, TIDE_KEEP_R)
			swarm.move_formation(best, to + _stream_dir[bi] * float(_stream["dist"]))
			_advancing[bi] = [to, float(_stream["speed"]) * swarm.speed_k, _stream["dyn"]]
			_rolls[bi] = int(_rolls.get(bi, 0)) + 1
			_stream["since"] = 0.0
			if _log:
				LogBatch.out("STORY %.1f tide: formation %d taken back from out there (%d back) and rolls in%s" % [m.mission_t, bi, n, why])
		else:
			_stream["t"] = 2.0  # (nothing to give yet: look again soon)
			_stream["since"] = 0.0


## Living BETA (not the Laser-class) within r of a point: hunting, or still in the mass of a
## formation that reaches inside r.
func _beta_within(at: Vector3, r: float) -> int:
	var n := 0
	for c in swarm._active:
		if swarm._alive[c["id"]] != 0 and swarm._ki[c["id"]] != Swarm.K_LASER and _flat(swarm._pos[c["id"]], at) < r:
			n += 1
	for b in swarm.blobs:
		# A formation's mass, whole, if its centre is inside r (the ones that left it, broken off
		# or dead, are its "pinned"): no per-creature sums (this runs twice a second mid-fight).
		if not b.get("asleep", false) and _flat(b["pos"], at) < r:
			n += (b["creatures"] as Array).size() - (b["pinned"] as Array).size()
	return n


## Most of a formation dead, and none of its corpses anywhere near the wing (so nobody sees
## them taken back).
func _spent(b: Dictionary) -> bool:
	var live := 0
	for c in b["creatures"]:
		if swarm._alive[c["id"]] != 0:
			live += 1
			continue
		if _flat(swarm._pos[c["id"]], p.pos) < 700.0:
			return false
	return live < (b["creatures"] as Array).size() / 3


## Lines the beat repeats while the player hasn't done what it asks.
func _nag(dt: float) -> void:
	var n: Dictionary = beat.get("nag", {})
	if n.is_empty():
		return
	_nag_t -= dt
	if _nag_t > 0.0:
		return
	# (once it's been 'every' s, the nag goes the moment its condition holds, then waits 'every' again: it used to
	# look only every 'every' s, so FIREFLIES' 'Get back in the perimeter!' came up to 10 s late, after the stray's
	# Tank-class were already on him; 2026-10-20 audit)
	_nag_t = 0.0
	var cond := String(n.get("if", ""))
	var due := false
	match cond:
		"grounded":
			due = p.phase == "mech" and not p.noe and p.agl < 8.0
		"far":
			var gap := _flat(p.pos, lead.pos)
			# (further out than the drift calls start: those have it)
			due = gap > float(n.get("r", 700.0)) and (data.get("drift", {}).is_empty() or gap < float(data["drift"].get("r", 1500.0)))
		"high":
			due = p.agl > float(n.get("agl", 60.0))
	if due:
		_nag_t = float(n.get("every", 20.0))
		var nid := String(n["say"])
		if radio.queue.any(func(q): return String(q[0]) == nid):
			return  # (the last one's still waiting its turn: not two back to back)
		_say(nid)


## Too far from the flight, in any leg where it's flying: the lead calls you back in ("drift":
## r metres, after s seconds out there, the calls at least `every` s apart, growing sharper
## each time you ignore them; back within r/2 and the next is calm again).
func _drift_bark(dt: float) -> void:
	var dr: Dictionary = data.get("drift", {})
	if dr.is_empty() or p.tsa_low or not p.alive or p.phase != "mech" or not (_lead_mode in ["route", "climb", "flee", "plan"]) or beat.get("no_drift", false):
		_drift_t = 0.0
		return
	if rs != null and rs.at_frames(p):
		_drift_t = 0.0  # (rearming at the frames isn't out of position, the Developer 2026-11-06: "kagari thinks im out of position here")
		_drift_n = 0
		return
	var gap := _flat(p.pos, lead.pos)
	if gap < float(beat.get("drift_r", dr.get("r", 1500.0))) * 0.5:
		_drift_n = 0
	if gap < float(beat.get("drift_r", dr.get("r", 1500.0))):
		_drift_t = 0.0
		return
	_drift_t += dt
	if _drift_t < float(dr.get("after", 3.0)) or m.mission_t < _drift_next:
		return
	var says: Array = dr["say"]
	var id := String(says[mini(_drift_n, says.size() - 1)])
	if _queued(id):
		return
	_drift_n += 1
	_drift_next = m.mission_t + float(dr.get("every", 14.0)) * (1.0 if _drift_n < says.size() else 1.8)  # (the last, sharpest call: not on a loop)
	if _log:
		LogBatch.out("STORY %.1f drift: %.0f m from the flight, call %d (%s)" % [m.mission_t, gap, _drift_n, id])
	_say(id, _drift_n > 2)


func _herd_audit(dt: float) -> void:
	var mode := _pilot if _pilot != "" else String(beat.get("pilot", "follow"))
	audit.sample(dt, lead, _lead_mode in ["route", "plan"] and not _cover, flight, mode == "follow", String(beat.get("id", "")), _audit_detail)


func _route_audits(dt: float) -> void:
	if not FlightNav.audit_on:
		return
	_ra_t += dt
	if _ra_t < 0.5:
		return
	var step := _ra_t
	_ra_t = 0.0
	var fp: FlightPlan = hud.flight_plan if hud != null else null
	var shown := fp != null and fp.active and _plan_allowed()
	var flying := _lead_mode == "route" and not _cover and not detour.has("pt") and lead.noe and lead.alive and not OrderPace.pending(_order_tk) and _lp.size() >= 2 and _lp.cum[-1] - _lp.s > 600.0
	if _lead_mode != "plan":  # (the plan's own: _plan_audit)
		nav.off_route = INF
		if flying:
			nav.off_route = maxf(_lp.off, fp.off_route(lead.pos) if shown else 0.0)
	var mode := _pilot if _pilot != "" else String(beat.get("pilot", "follow"))
	FlightNav.wing_sample(step, flight, lead, mode == "follow" and _lead_mode == "route" and not _cover)
	var w = wp_spec()
	var group := false
	var n := 0
	var c := Vector3.ZERO
	var wpp := _waypoint()
	if w is String and (String(w).begins_with("group:") or String(w).begins_with("alive:") or String(w).begins_with("lasers:") or String(w).begins_with("tracked:") or String(w).begins_with("mass:")):
		var gi := int(groups.get(String(w).get_slice(":", 1), -1))
		if gi >= 0:
			group = true
			for b in swarm.nest_blobs(gi):
				for cr in b["creatures"]:
					if swarm._alive[cr["id"]] != 0:
						c += (swarm._pos[cr["id"]] if swarm._det[cr["id"]] != 0 else (b["pos"] as Vector3) + Swarm.boff(cr))
						n += 1
			c = c / n if n > 0 else c
			if String(w).begins_with("mass:") and n > 0:
				c = wpp  # (one formation of a broad line: not the whole line's middle)
			if (String(w).begins_with("lasers:") or String(w).begins_with("tracked:")) and n > 0:
				# (a Laser-class herd point: one herd's living Laser-class once revealed (LaserNet.reveal_on_fire), the
				# satellites' tracked area while none is: either is the target's real place, not the whole group's middle;
				# a group with nobody alive still fails)
				c = wpp
	var hud_off := INF
	# (her point within the plan as drawn: FlightPlan.MAX_LEN m of it; a longer leg's end is off the drawn plan)
	if shown and _lead_mode == "route" and not _rt_ch.is_empty() and _lp.size() >= 2 and _lp.cum[-1] < FlightPlan.MAX_LEN * 0.9:
		hud_off = INF
		for i in fp.pts.size():
			if fp.wp[i] == 1:
				hud_off = minf(hud_off, _flat(fp.rawp[i], _rt_ch[0][int(_rt_ch[4])]))  # (her leg's end as routed: the standoff off a herd)
	# (THE ONE POINT: on a Laser-class beat flown as a route, her leg's "to" against the HUD's marker for it)
	var mark_off := INF
	if w is String and (String(w).begins_with("lasers:") or String(w).begins_with("tracked:")) and _lead_mode == "route" and not _no_retreat 			and not _cover and hud != null and _plan_target() != Vector3.INF:
		mark_off = _flat(_lead_to, hud.waypoint)
	FlightNav.place_sample(step, String(beat.get("id", "")), group, wpp, n, c, hud_off, mark_off)
	# THE WAYPOINT AUDIT (FlightNav.waypoint_sample): what the waypoint is on, and the Laser-class groups
	var key := String(w) if w is String else "%s@point" % String(beat.get("id", ""))
	var hunt: bool = w is String and (String(w).begins_with("lasers:") or String(w).begins_with("tracked:"))
	if hunt:
		var pk := int(_lhp_pick.get(int(groups.get(String(w).get_slice(":", 1), -1)), -1))
		key += "@herd %d" % pk if pk >= 0 else "@area"
	var lg: Array = []
	if hunt and lasers != null:
		var by := {}
		for cr in swarm.lasers:
			if swarm._alive[cr["id"]] != 0:
				var bi := swarm._bl[cr["id"]]
				var e: Array = by.get(bi, [Vector3.ZERO, 0])
				e[0] += _cpos(cr)
				e[1] += 1
				by[bi] = e
		for bi in by:
			lg.append({"pos": by[bi][0] / float(by[bi][1]), "blob": bi, "revealed": lasers.blob_shown(bi)})
	FlightNav.wp_orbiting = _lead_mode == "plan" and route != null and route.orbiting  # (laps round her own waypoint: its bearing swings by design)
	FlightNav.waypoint_sample(step, String(beat.get("id", "")), lead.pos, lead.vel, Vector3.INF if w is String and String(w) == "lead" else Vector3(wpp.x, 0.0, wpp.z), key, hunt, lg)


func _audit_detail(wm) -> String:
	return "she %s, %s, %.0f m up, latched %d, melee %s, panic '%s', %.0f m from the lead; the lead %s %s at %.0f m/s" % [
		"fighting" if wm._fight else "in formation", "NOE" if wm.noe else "jump mode", wm.agl, wm.latched, str(wm.melee != null and wm.melee.engaged), wm.panic,
		_flat(wm.pos, lead.pos), _lead_mode, "NOE" if lead.noe else "on the legs", Vector2(lead.vel.x, lead.vel.z).length()]


## A MISSION MAKER'S MARK (a custom mission's event, scripts/story_events.gd: ["mark"], or an ["objective"] with a place): the
## waypoint, the flight lead's orders and the maker's words, till they change it. The mission's own stages go on under it: they used
## to wipe it, and the lead flew on to the mission's next place ("no matter what the OBJ marker just goes a bit inland",
## 2026-12-22). A win, a loss or the way home ends it (_enter). d: {"waypoint", "marker_r", "marker_label"(, "objective")}; {}: off.
func set_op_mark(d: Dictionary) -> void:
	if d.is_empty() and op_mark.is_empty():
		return
	var same: bool = str(d.get("waypoint", "")) == str(op_mark.get("waypoint", ""))
	op_mark = {} if d.is_empty() else d.merged({"op_mark": true, "marker": "near"})
	if not detour.has("pt"):  # (the flight's off to defend a convoy, or to rearm: the mark after it, set_detour)
		detour = op_mark.duplicate()
	if op_mark.has("objective"):
		_op_words()
	if not same and not _op_own.is_empty():  # (its words or its ring changed: she's on her way already)
		_set_lead(_op_own)
	if _log:
		LogBatch.out("STORY %.1f maker's mark %s" % [m.mission_t, ("'%s' at %s, the lead %s" % [op_mark.get("marker_label", ""), str(op_mark["waypoint"]), "to it" if _op_led() else "stays (%s)" % _lead_mode]) if not op_mark.is_empty() else "off, the lead %s" % _lead_mode])


func _op_words() -> void:
	hud.objective = String(op_mark["objective"])
	hud.objective_key = ""
	hud.objective_note = ""


## While the lead's at a maker's mark: is the flight at the mission's OWN place all the same (its beat waits for it to "arrive")? The
## host's own machine there counts too.
func _op_there(r: float) -> bool:
	var was := detour
	detour = {}
	var own = beat.get("waypoint", "lead")
	var at := _waypoint() if not (own is String and String(own) == "lead") else (pt(_op_own["to"]) if _op_own.has("to") else Vector3.INF)
	detour = was
	return at != Vector3.INF and (_flat(lead.pos, at) < r or (p.alive and _flat(p.pos, at) < r))


func set_detour(d: Dictionary) -> void:
	if d.is_empty() and (detour.is_empty() or detour.has("op_mark")):
		return
	var was_lead := detour.has("pt")
	detour = d.duplicate() if not d.is_empty() else op_mark.duplicate()  # (the marker's worked out again: _marker sees the change)
	var over := d.is_empty()
	if detour.has("pt"):
		detour["waypoint"] = detour["pt"]
		detour["marker"] = "near"
		detour["marker_r"] = float(detour.get("r", 300.0))
		detour["marker_label"] = String(detour.get("label", ""))
		if not was_lead:
			# (ORDER PACE: "Cover both sides of the convoy!": the lead goes once it's been said, the rest after her)
			_noe_next = lead.noe
			_order_tk = OrderPace.merge(_order_tk, "detour %s" % String(detour.get("label", detour.get("kind", ""))))
	var src: Dictionary = detour if not over or detour.has("objective") else beat
	if src.has("objective") or over:
		hud.objective = String(src.get("objective", hud.objective))
		hud.objective_key = String(src.get("key", ""))
		hud.objective_note = String(src.get("note", ""))
	if over and was_lead and beat.has("lead"):
		_set_lead(beat["lead"])
	if was_lead or detour.has("pt"):
		_plan_update("detour over" if over else "detour")
	if _log:
		LogBatch.out("STORY %.1f detour %s" % [m.mission_t, ("on: %s '%s' / '%s'" % [str(detour.get("waypoint", "-")), detour.get("objective", ""), detour.get("key", "")]) if not detour.is_empty() else "off: back to %s's '%s'" % [beat.get("id", ""), beat.get("objective", "")]])


func result_slots() -> Array:
	if sortie:
		return Net.flight_slots()  # (the base's own wing, as any sortie: 01-04, and 05-08 where a human flew)
	var out := [p.slot]
	for wm in flight.values():
		out.append(wm.slot)
	out.sort()
	return out


## How far p is from the leg a-b (on the ground).
func _seg_dist(p: Vector3, a: Vector3, b: Vector3) -> float:
	var ab := Vector2(b.x - a.x, b.z - a.z)
	var ap := Vector2(p.x - a.x, p.z - a.z)
	var t := clampf(ap.dot(ab) / maxf(ab.length_squared(), 0.001), 0.0, 1.0)
	return (ap - ab * t).length()


func _ff_thin(b: Dictionary, fought: float) -> void:
	var share := clampf(fought / FF_FIGHT_S, 0.0, 1.0 - FF_KEEP)
	if share <= 0.0:
		return
	var live: Array = (b["creatures"] as Array).filter(func(c): return swarm._alive[c["id"]] != 0 and swarm._ki[c["id"]] != Swarm.K_LASER)
	live.shuffle()
	var k := int(round(live.size() * share))
	for c in live.slice(0, k):
		swarm.hit(c, 99999.0, swarm._pos[c["id"]])
	if _log:
		LogBatch.out("STORY debug scene: formation %d in the fight %.0f s already: %d of %d dead" % [swarm.blobs.find(b), fought, k, live.size()])


## A scripted death that happened before the scene: dead, off screen, gone from the radio.
func _ff_dead(cs: String, ago: float) -> void:
	var wm = flight.get(cs)
	if wm == null or not wm.alive:
		return
	wm.story_tough = false
	wm.alive = false
	wm.visible = false
	wm.cause = fate_of(int(slots[cs])) if fate_of(int(slots[cs])) != "" else "KILLED IN ACTION"
	radio.gone[cs] = true
	_dead_seen[cs] = beat_t - ago  # ("dead:<cs>+s" cues still to come count from then)


func _check_dead(dt: float) -> void:
	_dead_t -= dt
	if _dead_t > 0.0:
		return
	_dead_t = 2.0
	var worst := 0.0
	var moved := 0
	for c in swarm.creatures:
		if swarm._alive[c["id"]] != 0 or Swarm.blatched(c):
			if swarm._alive[c["id"]] != 0 and _dead_at.has(c["id"]):
				_dead_at.erase(c["id"])  # (taken back into a formation by the tide)
			continue
		var node: Node3D = swarm.blobs[swarm._bl[c["id"]]]["node"]
		var tf: Transform3D = (swarm._mmv[c["id"]] as MultiMesh).get_instance_transform(swarm._idx[c["id"]])
		if tf.basis.x.length() < 0.01:
			continue  # hidden (eaten by a swing, or on a hull): not drawn anywhere
		var o: Vector3 = (Vector3.ZERO if Swarm.bch(c).has("mv") else node.position) + tf.origin  # (corpse chunks: world space)
		var at := Vector2(o.x, o.z)
		if not _dead_at.has(c["id"]):
			_dead_at[c["id"]] = [at, swarm._pos[c["id"]], node.position, tf.origin, m.mission_t]
			continue
		# Moved since the last look (where it's drawn, or where it says it is)?
		var prev: Array = _dead_at[c["id"]]
		var dv: float = at.distance_to(prev[0])
		var dp: float = swarm._pos[c["id"]].distance_to(prev[1])
		var d := maxf(dv, dp)
		_dead_at[c["id"]] = [at, swarm._pos[c["id"]], node.position, tf.origin, m.mission_t]
		if d > 0.1:
			moved += 1
			if dv > 5.0:
				var lst: Array = Swarm.bch(c)["list"]
				LogBatch.out("  DEADCHECK slot: list size %d, list[idx] is it: %s, mm is chunk's: %s, soa idx %d" % [lst.size(),
					swarm._idx[c["id"]] < lst.size() and is_same(lst[swarm._idx[c["id"]]], c), is_same(swarm._mmv[c["id"]], Swarm.bch(c)["mm"]), swarm._idx[c["id"]]])
				LogBatch.out("  DEADCHECK debug: node %s tf %s (before: node %s tf %s at %.1f) pos %s" % [node.position, tf.origin, prev[2], prev[3], prev[4], swarm._pos[c["id"]]])
			LogBatch.out("  DEADCHECK moved: %s #%d detached %s drawn %.2f m, pos %.2f m (dy %.2f) pinned %s mm %s idx %d" % [Swarm.bkind(c), c["id"], swarm._det[c["id"]] != 0, dv, dp,
				swarm._pos[c["id"]].y - (prev[1] as Vector3).y, swarm.blobs[swarm._bl[c["id"]]]["pinned"].has(c), str(swarm._mmv[c["id"]]).right(12), swarm._idx[c["id"]]])
		worst = maxf(worst, d)
	LogBatch.out("DEADCHECK %.1f corpses %d moved %d worst %.2f m (stale slots %d)" % [m.mission_t, _dead_at.size(), moved, worst, swarm.stale_slots])


## --skycam (tests): the main view is a camera up over the nearest stream of BETA coming in,
## looking along it (set after main.gd places the sensor camera each frame).
func _process(_dt: float) -> void:
	if _cam_cs != "" and m != null and flight.has(_cam_cs):
		# --storycam=<cs> (tests): the main view hangs behind and above that pilot, looking at
		# them (and on where they fell): who reaches them, from where.
		process_priority = 1000
		var wm: Wingman = flight[_cam_cs]
		var look := wm.pos + Vector3(0, 8.0, 0)
		var back := Basis(Vector3.UP, wm.yaw) * Vector3(0, 0, 1)
		var cam_at := wm.pos + back * 70.0 + Vector3(0, 38.0, 0)
		var near := INF
		for c in _rush.get("c", []):
			if swarm._alive[c["id"]] != 0 and _flat(swarm._pos[c["id"]], wm.pos) < near:
				near = _flat(swarm._pos[c["id"]], wm.pos)
				look = (wm.pos + swarm._pos[c["id"]]) * 0.5 + Vector3(0, 8.0, 0)
		if near < INF:
			# (the rush: side on to the line between them, both in frame)
			var line: Vector3 = look - wm.pos
			line.y = 0.0
			var side := Vector3(-line.z, 0, line.x).normalized()
			cam_at = look + side * maxf(near * 0.9, 45.0) + Vector3(0, 22.0, 0)
		cam_at.y = maxf(cam_at.y, Terrain.height(cam_at.x, cam_at.z) + 20.0)
		var cam1: Camera3D = m.sensor_cam
		cam1.global_position = cam_at - Game.origin
		cam1.look_at(look - Game.origin)
		return
	if not _skycam or m == null or not p.alive:
		return
	process_priority = 1000
	if _farmcam == "":
		for x in OS.get_cmdline_user_args():
			if String(x).begins_with("--skycam="):
				_farmcam = String(x).substr(9).get_slice(":", 0)
				_farcam = String(x).ends_with(":far")
	if _farmcam != "":
		var f := pt(_farmcam)
		var cam0: Camera3D = m.sensor_cam
		cam0.global_position = f + (Vector3(-260.0, 170.0, 520.0) if _farcam else Vector3(0, 75.0, 70.0)) - Game.origin
		cam0.look_at(f + Vector3(0, 4.0, 0) - Game.origin)
		return
	var c := Vector3(p.pos.x, 0, p.pos.z)
	var aim := c + Vector3(0, 0, -600.0)
	var bd := INF
	for b in swarm.blobs:
		if b.has("column") and not b.get("asleep", false):
			var d := _flat(b["pos"], c)
			if d < bd and d > 150.0:
				bd = d
				aim = b["pos"]
	var dir := Vector3(aim.x - c.x, 0, aim.z - c.z).normalized()
	var at := Vector3(aim.x, Terrain.height(aim.x, aim.z), aim.z)
	var cam: Camera3D = m.sensor_cam
	cam.global_position = at - dir * 170.0 + Vector3(0, 95.0, 0) - Game.origin
	cam.look_at(at + dir * 220.0 - Game.origin)


func _test_hooks() -> void:
	if _ace and p.alive and p.phase == "mech":
		# --ace: a strong player who kills fast (a BETA within 250 m dies every 0.2 s on top of
		# the test pilot's own fire): does the tide still keep up?
		_ace_t -= get_physics_process_delta_time()
		if _ace_t <= 0.0:
			_ace_t = 0.2
			var c: Dictionary = swarm.nearest_active(p.pos, 250.0)
			if not c.is_empty() and swarm._ki[c["id"]] != Swarm.K_LASER:
				swarm.hit(c, 9999.0, p.pos, p.slot)
	if _deadcheck:
		_check_dead(get_physics_process_delta_time())
	if tough and p.alive and p.phase == "mech" and p.downed and not _story_down and rescuers.is_empty():
		# (beat coverage: knocked over, the test pilot gets back up, or it lies there the rest of
		# the story; ending B is for --story-down)
		_tough_up += get_physics_process_delta_time()
		if _tough_up > 2.0:
			_tough_up = 0.0
			p.downed = false
			p.roll = 0.0
			p.pitch = 0.0
			Game.last_resort.breach = -1.0
			LogBatch.out("STORY %.1f (tough) the test pilot's machine is back on its feet" % m.mission_t)
	if tough and p.alive and p.phase == "mech":
		_tough_t -= get_physics_process_delta_time()
		if _tough_t <= 0.0:
			# (beat coverage: no Grappler-class gets to stand over the test pilot and claw it to death)
			_tough_t = 0.3
			for c in swarm.near(p.pos, 35.0):
				if swarm._ki[c["id"]] == Swarm.K_GRAPPLER:
					swarm.hit(c, 999.0, Vector3.ZERO, p.slot)
		if p.latched >= 3 and not p.downed:
			swarm.shake_off(p.slot, p.latched - 1)  # (beat coverage: never swamped and knocked down)
		for part in ["torso", "back"]:
			p.parts[part] = maxf(float(p.parts[part]), p.part_max(part) * 0.5)
		if p.downed and Game.last_resort.breach > 0.0:
			Game.last_resort.breach = maxf(Game.last_resort.breach, 6.0)
	if _down_at >= 0.0 and String(beat.get("id", "")) == String(data.get("last_stand", "")) and beat_t >= _down_at and not p.downed:
		_down_at = -1.0
		p.knock_down("TEST")


func watch_auto(a: Dictionary) -> Dictionary:
	if _watch_cs == "" or not flight.has(_watch_cs) or p.phase != "mech" or slave:
		return a
	var w: Wingman = flight[_watch_cs]
	var to := w.pos - p.pos
	a["turn"] = wrapf(atan2(-to.x, -to.z) - p.yaw, -PI, PI)
	a["fire"] = false
	a["boost"] = false
	a["w"] = 0.6 if _watch_r > 0.0 and _flat(w.pos, p.pos) > _watch_r + 30.0 else 0.0
	a["jump"] = p.agl < 25.0  # (up out of the crowd: a clear view over it)
	p.aim_pitch = clampf(atan2(w.pos.y + 8.0 - (p.pos.y + 15.0), _flat(w.pos, p.pos)), deg_to_rad(-40), deg_to_rad(30))  # (the view on her)
	return a


func autopilot(a: Dictionary) -> Dictionary:
	var mode := _pilot if _pilot != "" else String(beat.get("pilot", "follow"))
	if slave:
		# Slaved to the lead's machine: flown into formation (or through the drill), nothing else
		# (no guns, no keys).
		# (a flying override: this beat's own mode if it's a tutorial one: the climb, HAF, out of HAF)
		var bp := String(beat.get("pilot", ""))
		if _slave_drill:
			mode = _slave_mode
		elif bp in Tutorial.PILOT_MODES:
			mode = bp
		else:
			mode = "climb" if mode == "climb" else "follow"
		if p.haf and not (mode in ["haf", "haf_climb"]):
			mode = "haf_exit"  # (out of HAF first: the link brings it down to the flight)
		a["fire"] = false
		a["dodge"] = false
	elif _wander and _lag and p.phase == "mech" and (String(beat.get("id", "")) in _wander_beat.split(",") or _wander_beat == "all") \
			and (_lag_for < 0.0 or beat_t < _lag_for):
		# --lag=<beat>[,<beat>...] (or all): the test pilot dawdles: NOE, throttle off, drifting to a stop (the
		# follow calls, then the slave override); in a drill on the ground it just stands there
		# (or stays in HAF, never pressing H; --lag=haf: never presses H at all).
		var ground := String(beat.get("pilot", "")) in ["wait", "walk", "hover", "file", "land"] and not p.noe
		a["noe"] = p.noe and not ground  # (as it is: up in jump mode it hangs there, NOE stays NOE)
		a["w"] = -0.4 if Vector2(p.vel.x, p.vel.z).length() > 25.0 else 0.0
		a["turn"] = 0.0
		return a
	elif _wander and p.phase == "mech" and String(beat.get("id", "")) == _wander_beat:
		# --wander=<beat>: the test pilot flies off the wrong way (the drift calls).
		var away := p.pos - lead.pos
		a["noe"] = true
		a["w"] = 1.0
		a["turn"] = clampf(wrapf(atan2(-away.x, -away.z) - p.yaw, -PI, PI), -0.6, 0.6)
		a["jump"] = p.agl < 45.0  # (high enough to clear what it meets)
		return a
	if not _rush_test.is_empty() and not slave and p.phase == "mech":
		# --rush=<beat>:<point>[@s]: in that beat (after s seconds) the test pilot ignores the order and flies straight at a
		# named point of the mission (or x;z), NOE, over what's in the way, shooting what's in front (sequence-break tests)
		for r in _rush_test:
			if String(r[0]) != String(beat.get("id", "")) or beat_t < float(r[2]):
				continue
			var rp := Vector3.INF
			if points.has(String(r[1])):
				rp = points[String(r[1])]
			elif String(r[1]).contains(";"):
				rp = Vector3(float(String(r[1]).get_slice(";", 0)), 0, float(String(r[1]).get_slice(";", 1)))
			if not _rush_said.has(r[0]):
				_rush_said[r[0]] = true
				LogBatch.out("RUSH %.1f beat %s: off to %s %s (points: %s)" % [m.mission_t, r[0], r[1], str(rp), ",".join(points.keys())])
			if rp == Vector3.INF:
				break
			var rd := rp - p.pos
			a["noe"] = true
			a["w"] = 1.0 if Vector2(rd.x, rd.z).length() > 150.0 else 0.0
			a["boost"] = Vector2(rd.x, rd.z).length() > 800.0 and p.heat < 60.0
			a["turn"] = clampf(wrapf(atan2(-rd.x, -rd.z) - p.yaw, -PI, PI), -0.6, 0.6)
			var rtop: float = m._obstacle_top(Vector3(rd.x, 0, rd.z), minf(Vector2(rd.x, rd.z).length(), 600.0))
			a["jump"] = p.agl < rtop - p.ground_h + 10.0
			a["descend"] = p.agl > 14.0 and not a["jump"]
			return a
	if mode in StoryFront.PILOT_MODES:
		return StoryFront.autopilot(self, a, mode)
	if mode in Tutorial.PILOT_MODES and not (mode == "climb" and _lead_mode == "climb"):
		# (Prologue I's "climb" drill is a Tutorial mode too; a story climbing out behind its lead
		# (FIREFLIES' pull-out) is the story's own "climb" below: the test pilot follows her up)
		return Tutorial.autopilot(self, a, mode)
	if _pace_test != "" and mode == "follow" and _lead_mode == "route" and p.phase == "mech":
		return _pace_auto(a)
	var wp: Vector3 = hud.waypoint
	var target := lead.pos if mode in ["follow", "climb", "flee"] else wp
	var to := target - p.pos
	var dist := Vector2(to.x, to.z).length()
	var steer := target
	# THE RESUPPLY APPROACH (FlightNav.Rearm's, for the test pilot): low on rounds with a supply in reach (the
	# REFUGEE ammunition truck; a reloading frame's bay, a landed canister) it goes and rearms, on a follow
	# stretch too (it used to only in a fight: a dry pilot following the lead never got to the truck)
	var rearm := _rearm_spot() if mode in ["follow", "fight", "stand"] and not slave and p.phase == "mech" else [Vector3.INF, 0.0]
	if mode == "follow" and rearm[0] != Vector3.INF:
		a = _ap_rearm(a, rearm[0], float(rearm[1]))
		var st: Vector3 = a.get("_steer", rearm[0])
		a.erase("_steer")
		var d3 := st - p.pos
		a["turn"] = clampf(wrapf(atan2(-d3.x, -d3.z) - p.yaw, -PI, PI), -0.6, 0.6)
		if hud.results.size() > 0 and m.quit_at <= 0.0:
			m.quit_at = m.mission_t + 6.0
		return a
	match mode:
		"wait":
			a["noe"] = false
			a["w"] = 0.0
			steer = p.pos + Basis(Vector3.UP, p.yaw) * Vector3(0, 0, -100)
		"follow", "flee":
			a["noe"] = true
			# Close up on the lead, then hold station a little behind and to the left.
			var spot := lead.pos + Basis(Vector3.UP, lead.yaw) * Vector3(-120, 0, 140)
			var ds := Vector2(spot.x - p.pos.x, spot.z - p.pos.z)
			steer = spot + Vector3(lead.vel.x, 0, lead.vel.z) * 2.0
			var hs := Vector2(p.vel.x, p.vel.z).length()
			var want := Vector2(lead.vel.x, lead.vel.z).length() + clampf(ds.length() * 0.3, -40.0, 80.0)
			a["w"] = 1.0 if hs < want - 5.0 else (-0.6 if hs > want + 15.0 else 0.0)
			# (nobody waits: falling back, it boosts to catch up; hysteresis, so Shift is held, never flickered)
			a["boost"] = (ds.length() > (250.0 if p.boosting else 380.0) and p.heat < 60.0) or (mode == "flee" and hs < want and p.heat < 85.0)  # (running: flat out)
			var hv := Vector3(p.vel.x, 0, p.vel.z)
			var top: float = m._obstacle_top(hv, 900.0 if mode == "flee" else 600.0)
			# (turning onto the spot, the path curves off the straight line ahead: what's on the
			# way to the spot counts too, e.g. the airfield's tower on the run-in at 400 km/h)
			var ts := Vector3(steer.x - p.pos.x, 0, steer.z - p.pos.z)
			if ts.length() > 1.0:
				top = maxf(top, m._obstacle_top(ts, minf(ts.length(), 600.0)))
			var need: float = top - p.ground_h + 10.0
			a["jump"] = p.agl < need and (lasers.margin > 12.0 or mode == "flee")  # (running on the deck: a ridge kills surer than a beam)
			a["descend"] = (need <= 0.0 and p.agl > 14.0) or lasers.level >= 2
			if mode == "flee":
				a["descend"] = p.agl > maxf(need, 0.0) + 14.0  # running: right down on the deck with the others
		"climb":
			a["noe"] = true
			var spot := lead.pos + Basis(Vector3.UP, lead.yaw) * Vector3(-120, 0, 140)
			steer = spot + Vector3(lead.vel.x, 0, lead.vel.z) * 2.0
			var hs := Vector2(p.vel.x, p.vel.z).length()
			a["w"] = 1.0 if hs < 80.0 else 0.0
			a["jump"] = p.agl < lead.agl - 20.0
		"dive":
			a["noe"] = true
			a["w"] = 1.0
			a["descend"] = p.agl > 12.0
			steer = lead.pos
		"fight", "stand":
			if rearm[0] != Vector3.INF:
				a = _ap_rearm(a, rearm[0], float(rearm[1]))
				steer = a.get("_steer", rearm[0])
				a.erase("_steer")
			else:
				var goal := wp
				if _pn_test and not _pn_test_ok and beat.get("until", {}).has("posted") and points.has("post"):
					# (--postnudge-test: down 70 m short of the post till the nudge has told it so, then onto it)
					goal = (points["post"] as Vector3) + Vector3(0, 0, 70.0)
					if _pn_on and _pn_n >= 1:
						_pn_test_ok = true
						LogBatch.out("POST NUDGE TEST %.1f: nudged ('%s', the line out): onto the post now" % [m.mission_t, hud.objective_key])
				a = _ap_fight(a, goal, mode == "stand")
				steer = a.get("_steer", goal)
				a.erase("_steer")
				# (tests: --stray-test=<s>: that far into a beat with a "stray" rule, the test pilot walks off away from
				# the one it mustn't leave, to see the punishment come)
				var sr: Dictionary = beat.get("stray", {})
				if _stray_test >= 0.0 and beat_t >= _stray_test and not sr.is_empty() and not _jump_wrecked and flight.has(String(sr.get("from", ""))):
					var fw: Vector3 = flight[String(sr["from"])].pos
					steer = p.pos + Vector3(p.pos.x - fw.x, 0, p.pos.z - fw.z).normalized() * 200.0
					a["w"] = 1.0
					a["fire"] = false
	if SeawallSite.hangar and ss != null and SeawallHangar.my_lane >= 0 and SeawallHangar.inside(p.pos) and not ss.hangar_locked() \
			and SeawallHangar.seq >= 2 and "--hangar-stay" not in OS.get_cmdline_user_args():
		# (THE SEAWALL's box hangar: the test pilot walks up its lane onto its plates once the first four have gone;
		# --hangar-stay: it doesn't, the flight goes without it; --hangar-off=<m>: it stops that far to the side of the spot;
		# --hangar-late=<s>: it sets off only then)
		var hs := SeawallHangar.spot(SeawallHangar.my_lane)
		var late := 0.0
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--hangar-off="):
				hs += Vector3(SeawallSite.tube_lat.x, 0.0, SeawallSite.tube_lat.y) * float(arg.substr(13))
			elif arg.begins_with("--hangar-late="):
				late = float(arg.substr(14))  # (it only sets off at this mission time: a pilot stepping on after the flight has gone)
		if m.mission_t >= late:
			steer = hs
			a["noe"] = false
			a["fire"] = false
			var hd := Vector2(hs.x - p.pos.x, hs.z - p.pos.z).length()
			a["w"] = 1.0 if hd > 6.0 else (0.35 if hd > 0.8 else 0.0)
			if absf(wrapf(atan2(-(hs.x - p.pos.x), -(hs.z - p.pos.z)) - p.yaw, -PI, PI)) > 0.35 and hd > 0.8:
				a["w"] = 0.0  # (turned to face its spot first, on the spot: at a run it circled it and walked into the wall)
		else:
			a["noe"] = false  # (till then it stands where it is)
			a["w"] = 0.0
	var d2 := steer - p.pos
	a["turn"] = clampf(wrapf(atan2(-d2.x, -d2.z) - p.yaw, -PI, PI), -0.6, 0.6)
	if slave and p.noe:
		# The remote link flies it carefully: no flat-out run into rising ground.
		var hv := Vector3(p.vel.x, 0, p.vel.z)
		if hv.length() > 1.0:
			var q := p.pos + hv.normalized() * 400.0
			if Terrain.height(q.x, q.z) - p.ground_h > 25.0:
				a["boost"] = false
				if hv.length() > 95.0:
					a["w"] = -0.6
				a["jump"] = true
	if hud.results.size() > 0 and m.quit_at <= 0.0:
		m.quit_at = m.mission_t + 6.0
	return a


## Where the test pilot rearms now: [spot, how close it stands (the truck: beside it; a frame's bay / a canister:
## on it)], or [INF, 0]. The supplies' own rules (who's low, what's there): Evac.ap_rearm, Resupply.ap_rearm.
func _rearm_spot() -> Array:
	if rs != null and rs.all_on:  # (THE DIVERT: the flight's ordered through the frames, the frames first)
		var fw: Vector3 = rs.ap_rearm()
		if fw != Vector3.INF:
			return [fw, 4.0]
	var rw: Vector3 = ss.evac.ap_rearm() if ss != null and ss.evac != null else Vector3.INF
	if rw != Vector3.INF:
		return [rw, 22.0]
	if rs != null and (detour.is_empty() or int(rs.local_need()["mags"]) >= 2):  # (sent after the Laser-class: that first, unless it's nearly dry)
		rw = rs.ap_rearm()
		if rw != Vector3.INF:
			return [rw, 4.0]
	return [Vector3.INF, 0.0]


## The test pilot's approach to a supply (FlightNav.Rearm): from far off in at NOE, then on the legs (the fight's
## walk), boosting while it's a way off; standing still beside it, or a slow walk onto a bay's mark. a["_steer"]:
## where to turn for.
func _ap_rearm(a: Dictionary, rw: Vector3, stop_r: float) -> Dictionary:
	var dr := _flat(rw, p.pos)
	if dr > 700.0 or (rw.y - p.pos.y > 8.0 and dr > 25.0):  # (or up on a deck: THE SEAWALL's lift pad, 36 m up its tower; flown onto)
		# (a long way off: NOE straight to it, over what's in the way)
		a["noe"] = true
		a["w"] = 1.0
		a["boost"] = p.heat < 60.0
		var hv := Vector3(p.vel.x, 0, p.vel.z)
		var need: float = m._obstacle_top(hv, 600.0) - p.ground_h + 10.0
		a["jump"] = p.agl < need and lasers.margin > 12.0
		a["descend"] = (need <= 0.0 and p.agl > 14.0) or lasers.level >= 2
		a["_steer"] = rw
		return a
	a = _ap_fight(a, rw, true)
	if stop_r < 10.0 and dr < 60.0:
		# (into the bay: a slow walk onto the mark, then still; no hops in the frame)
		var hs := Vector2(p.vel.x, p.vel.z).length()
		a["w"] = (0.45 if hs < 5.0 else -0.3) if dr > stop_r else (-0.4 if hs > 1.0 else 0.0)
		a["jump"] = false
		a["descend"] = p.agl > 2.0  # (down onto it: hovering isn't standing in the bay)
		a["boost"] = false
	else:
		a["w"] = 1.0 if dr > stop_r else 0.0
		a["boost"] = dr > 400.0
		if dr < 150.0 and Vector2(p.vel.x, p.vel.z).length() < 2.0 and p.agl < 1.0:
			a["jump"] = true  # (walked into a lip, the lift tower's roof edge: a hop over it, as a pilot would)
	a["d"] = 0.0
	if dr > stop_r:
		a["_steer"] = rw
	return a


## Jump mode at a fight, on the legs (propellant is for getting home): walk up to the fight,
## strafe about, cannons on the big ones, jet-hop a Destroyer's charge, hop to throw clingers.
func _ap_fight(a: Dictionary, wp: Vector3, stand: bool) -> Dictionary:
	# (both legs gone, the jump units still there: on the jets (NOE), as a pilot would; in jump mode it
	# sits on its stumps where it landed, and a test run stood there till --quit)
	a["noe"] = p.legless() and not p.jump_lost
	if p.downed:
		return a
	if p.hover and p.agl < 6.0:
		p.set_hover(false)
	var to := wp - p.pos
	var dist := Vector2(to.x, to.z).length()
	var post := str(wp_spec()) == "post"
	var far := (10.0 if post else 160.0) if stand else 300.0
	a["w"] = 1.0 if dist > far else 0.0
	a["d"] = 1.0 if fmod(m.mission_t, 6.0) < 1.5 else (-1.0 if fmod(m.mission_t, 6.0) > 3.0 and fmod(m.mission_t, 6.0) < 4.5 else 0.0)
	if post:
		a["d"] = 0.0  # (holding the post)
	var hv := Vector3(p.vel.x, 0, p.vel.z)
	var dline := (hv.length() > 1.0 and swarm.destroyer_ahead(p.pos, hv.normalized(), 200.0) < INF) or swarm.destroyer_charging(p.pos)
	# (a hop never above the Laser-class' ceiling: near a nest that's a few metres; warned, straight back down)
	var hop_top := clampf(p.agl + lasers.margin - 4.0, 0.0, 24.0) if lasers.margin < INF else 24.0
	m._auto_jet_hop(a, dline and p.propellant > 3.0 and hop_top > 6.0 and lasers.level < 2, hop_top)
	var esc: Vector3 = swarm.destroyer_escape(p.pos)
	if esc != Vector3.ZERO:
		# A Destroyer charging down on it: off its line, sideways, flat out (what a pilot does first).
		var yb := Basis(Vector3.UP, p.yaw)
		a["d"] = signf(esc.dot(yb.x))
		a["w"] = signf(esc.dot(-yb.z)) if absf(esc.dot(-yb.z)) > 0.4 else 0.0
		a["boost"] = true
		if _log and m.mission_t - _dodge_log_t > 1.0:
			_dodge_log_t = m.mission_t
			LogBatch.out("APDODGE %.1f a Destroyer charging: sidestep d %.0f w %.0f (speed %.0f, agl %.0f, grounded %s, hover %s)" % [m.mission_t, a["d"], a["w"], Vector2(p.vel.x, p.vel.z).length(), p.agl, p.grounded, p.hover])
	if lasers.level >= 2 and not p.grounded and (esc == Vector3.ZERO or lasers.charge > 0.5):
		# (warned: down under the line; but not into a Destroyer's path while the beam's charge is
		# still young: the trample is certain, the beam takes its charge time)
		a["jump"] = false
		a["descend"] = true
		if p.hover:
			p.set_hover(false)
	if p.latched >= 2 and p.grounded:
		a["roll"] = 1.0 if fmod(m.mission_t, 1.6) < 0.1 else (-1.0 if fmod(m.mission_t, 1.6) > 0.8 and fmod(m.mission_t, 1.6) < 0.9 else 0.0)
	var tgt: Dictionary = swarm.nearest_active(p.pos, 260.0)
	var hunt := str(wp_spec()).begins_with("lasers:")
	if hunt:
		# A pilot after the Laser-class shoots them first: the nearest one out of the mass and in reach,
		# else what's in the way (the nearest), and closes on the herd's Laser-class.
		far = maxf(_ring_standoff - _ring_press - 50.0, 60.0)
		if esc == Vector3.ZERO:
			a["w"] = 1.0 if dist > far else 0.0
		var lz := {}
		var ld := 500.0
		for cr in swarm.lasers:
			if swarm._alive[cr["id"]] != 0 and swarm._det[cr["id"]] != 0 and not Swarm.blatched(cr):
				var d := _flat(swarm._pos[cr["id"]], p.pos)
				if d < ld and Wingman._sight(p.pos + Vector3(0, 13.0, 0), Wingman._aim_point(cr)):
					ld = d
					lz = cr
		if lz.is_empty() and lasers.charge < 0.35 and p.propellant > 3.0 and p.latched == 0:
			# Hidden in a fold of the ground: a pop-up (a hop over the line, a burst, down before the charge completes).
			ld = 450.0
			for cr in swarm.lasers:
				if swarm._alive[cr["id"]] != 0 and swarm._det[cr["id"]] != 0 and not Swarm.blatched(cr):
					var d := _flat(swarm._pos[cr["id"]], p.pos)
					if d < ld and Wingman._sight(p.pos + Vector3(0, 13.0 + Wingman.POP_H - p.agl, 0), Wingman._aim_point(cr)):
						ld = d
						lz = cr
			if not lz.is_empty():
				m._auto_jet_hop(a, true, Wingman.POP_H)
				a["descend"] = false
		if lasers.charge > 0.45 and not p.grounded:
			a["jump"] = false
			a["descend"] = true
		if not lz.is_empty():
			tgt = lz
		elif not tgt.is_empty() and _flat(swarm._pos[tgt["id"]], p.pos) > 150.0:
			tgt = {}  # (rounds kept for the Laser-class: only what's close is shot on the way in)
	m.weapons.use_pintles = not tgt.is_empty() and swarm._ki[tgt["id"]] in [Swarm.K_GRAPPLER, Swarm.K_DESTROYER]
	if not tgt.is_empty():
		var tp: Vector3 = swarm._pos[tgt["id"]] + Vector3(0, 1.5, 0)
		a["_steer"] = tp if dist <= far else wp
		var dd := tp - (p.pos + Vector3(0, 13.0, 0))
		p.aim_pitch = clampf(atan2(dd.y, Vector2(dd.x, dd.z).length()), deg_to_rad(-40), deg_to_rad(30))
		a["fire"] = not _hold_fire or _flat(swarm._pos[tgt["id"]], p.pos) < 70.0
	else:
		p.aim_pitch = 0.0
		a["fire"] = false
		a["_steer"] = wp
	return a
