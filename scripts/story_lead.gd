extends "res://scripts/story_groups.gd"
## Part of story.gd, split by layer (tools/split_gd.py; docs/architecture/README.md).
## Layer 6 of 12: moving the lead point and its pace
## Holds no behaviour of its own beyond what was moved here verbatim; the finished
## object is story.gd, which extends the top layer.



## Each holed tank's vent this frame: what's left over the time it takes to get within dry_r of dry_at along the
## lead's route at the machine's own speed (40 m/s at least), so it runs dry there whatever the pace; never under
## min_rate %/s (a lead holding short doesn't keep it up forever).
func _leak_tick() -> void:
	for cs in _leak_sched:
		var wm = flight.get(cs)
		if wm == null or not wm.alive or wm.flamed_out:
			continue
		var sp: Dictionary = _leak_sched[cs]
		var left := _route_left(pt(sp.get("dry_at", "farm"))) - float(sp.get("dry_r", 700.0))
		if not sp.has("_t0"):
			sp["_t0"] = m.mission_t
		# (never sooner than min_t s after the hole's found: the talk about it, then the coughing, before she goes down)
		var t := maxf(maxf(left / maxf(Vector2(wm.vel.x, wm.vel.z).length(), 40.0), float(sp.get("min_t", 0.0)) - (m.mission_t - float(sp["_t0"]))), 0.5)
		var floor_rate := float(sp.get("min_rate", 0.25))
		if _held:
			floor_rate = maxf(floor_rate, 2.0)  # (the lead's holding short for the talk: no coughing along at a crawl, she's out in seconds)
		wm.leak_rate = maxf(wm.propellant / t, floor_rate)


## Metres left along the lead's route (its turn points, then its "to") to there.
func _route_left(there: Vector3) -> float:
	var d := 0.0
	var at := lead.pos
	for v in _via:
		d += _flat(at, v)
		at = v
	if _lead_mode in ["route", "flee", "climb"]:
		d += _flat(at, _lead_to)
		at = _lead_to
	return d + _flat(at, there)


## The intercept's spot (relative to the post), twice a second.
func _icpt_tick(dt: float) -> void:
	_icpt_t -= dt
	if _icpt_t > 0.0:
		return
	_icpt_t = 0.5
	var post := _lead_to
	if not Scan.nearest(swarm, lead.pos, ICPT_CONTACT).is_empty():
		_icpt_off = _icpt_off.move_toward(Vector3.ZERO, ICPT_BACK * 0.5)  # (in contact: a fighting withdrawal to the post)
		return
	var best := INF
	var dir := Vector3.ZERO
	for bi in _advancing.keys():
		var b: Dictionary = swarm.blobs[bi]
		if b.get("asleep", false) or b.get("gone", false):
			continue
		if not _blob_live(b):
			# (a formation wiped out earlier in the sortie stays in _advancing with its last place: THE
			# CAPTAIN'S WING's leak pack, killed at the guns 2 km behind the line, had Kurenai and the wing
			# "intercepting" it 650 m BEHIND the hold post, the Developer 2026-10-20 report #9: "we are meant
			# to hold but the squad is hanging out way far at the back")
			continue
		var bp: Vector3 = b["pos"]
		var d := _flat(bp, post)
		var edge := d - minf(float(b["rx"]), float(b["rz"]))
		if edge < best and d > 1.0:
			best = edge
			dir = Vector3(bp.x - post.x, 0.0, bp.z - post.z) / d
	if not _hold_fire:
		# Weapons free: an awake formation standing off the post (one that's stopped in the wire, been
		# engaged and halted, or never rolled: THE CAPTAIN'S WING's breach, the herds woken in front of a
		# hold) is gone out to as well (the Developer 2026-10-19, reports #20 / #23: "no one is doing
		# anything", "my wing is hiding at the back not doing anything"). Never a sleeping, hidden or
		# lurking one: the flight doesn't kick a nest awake on its own.
		for bi in swarm.blobs.size():
			var b: Dictionary = swarm.blobs[bi]
			if _advancing.has(bi) or b.get("asleep", false) or b.get("hidden", false) or b.get("lurk", false) or b.get("gone", false):
				continue
			var bp: Vector3 = b["pos"]
			var d := _flat(bp, post)
			var edge := d - minf(float(b["rx"]), float(b["rz"]))
			if edge < best and d > 1.0 and edge < ICPT_AWAKE_R and _blob_live(b):
				best = edge
				dir = Vector3(bp.x - post.x, 0.0, bp.z - post.z) / d
	if best > ICPT_R:
		_icpt_off = Vector3.ZERO  # (nothing rolling in: back on the post)
		return
	var want := dir * clampf(best - ICPT_STAND, 0.0, ICPT_OUT)
	if want.length() >= ICPT_MIN or _icpt_off != Vector3.ZERO:
		_icpt_off = want
	if not _icpt_called and want.length() >= ICPT_MIN:
		_icpt_called = true
		# (after whatever the SL is saying: never cutting it. THE CAPTAIN'S WING with Kurenai leading: her own
		# intercept order, st_cw_ku_intercept, through _lead_route; never 01's "on me!", and no toast in its place)
		_queue_line("st_sj_01_intercept", 0.3, false)
		if _log:
			LogBatch.out("STORY %.1f intercept: a formation %.0f m off the post, the lead goes %.0f m out to meet it" % [m.mission_t, best, want.length()])
	elif _log and m.mission_t - _icpt_log > 15.0 and _icpt_off != Vector3.ZERO:
		_icpt_log = m.mission_t
		LogBatch.out("STORY %.1f intercept: %.0f m out from the post (the formation's edge %.0f m off it)" % [m.mission_t, _icpt_off.length(), best])


## Every lead order (_set_lead): an order the flight takes up once it's been said (ORDER PACE)? A paced
## route? A move order?
func _pace_order() -> void:
	var own: Dictionary = {} if _pace_disabled else (data.get("pace", {}) as Dictionary)
	_pace_full = not own.is_empty() and _lead_mode == "route"
	_pace = own if _pace_full else ({} if OrderPace.off or _lead_mode != "route" else ORDER_PACE)
	for wm in flight.values():
		wm.pace_catch = float(_pace.get("catch", 0.0))
	_pace_walk = false
	_pace_jump_t = 0.0
	# The order's ticket: not for an emergency (fleeing, climbing out), nor for a leg that carries straight
	# on at speed (no new order to take in: a route picked up where the last left off).
	var ls0 := Vector2(lead.vel.x, lead.vel.z).length()
	var aim0: Vector3 = _via[0] if not _via.is_empty() else _lead_to
	var nd0 := Vector3(aim0.x - lead.pos.x, 0, aim0.z - lead.pos.z)
	var hd0 := atan2(-lead.vel.x, -lead.vel.z) if ls0 > 2.0 else lead.yaw
	var turn0 := absf(angle_difference(hd0, atan2(-nd0.x, -nd0.z))) if nd0.length() > 1.0 else 0.0
	# (a ring on the group she's already flying at (LASERJAGD's kill beat after the run in): straight on too, not 10 s
	# coasting or standing while it's said: the Developer 2026-10-24 #3, "WHY ARE WE SLOWING DOWN AGAIN")
	var carry_on: bool = _lead_mode in ["route", "ring", "plan"] and ls0 >= _lead_speed * 0.6 and turn0 <= deg_to_rad(float(ORDER_PACE["order_turn"]))
	# (a new leg well round from the way she's going: she eases off while the order's said, not on for 10 s
	# and a kilometre the wrong way before turning back: the Developer 2026-10-19, report #22, "zigzagging
	# back and forth to the line")
	_order_brake = turn0 > deg_to_rad(ORDER_BRAKE_TURN)
	# (the plan with BETA in reach: no coasting while it's said, she flies it at speed at once: MISSION_RULES 2.1; FlightRoute)
	var plan_hot := _lead_mode == "plan" and route != null and route.hot_check(lead.pos, lead.vel)
	if OrderPace.off or _lead_mode in ["climb", "flee"] or carry_on or plan_hot or not lead.alive:
		OrderPace.cancel(_order_tk, "lead %s (%s): at once" % [_lead_mode, beat.get("id", "")])  # (an emergency, or straight on)
		_order_tk = {}
	else:
		_order_tk = OrderPace.merge(_order_tk, "lead %s %s (%s)" % [_lead_mode, _lead_to_name if _lead_to_name is String else "", beat.get("id", "")])
	if _pace.is_empty():
		_pace_head = INF
		if _pace_disabled and _pace_log and _lead_mode == "route" and data.has("pace"):
			# (--pace-off --pacelog: the same order log for the before, the flight off at once)
			_pace_order_t = m.mission_t
			_pace_off_t = m.mission_t
			_pace_moved.clear()
			_pace_top = 0.0
			_pace_top_p = 0.0
			_pace_done = false
			LogBatch.out("PACE %.1f ORDER %s (pace off): %.0f m/s now, cruise %.0f m/s" % [m.mission_t, beat.get("id", ""), Vector2(lead.vel.x, lead.vel.z).length(), _lead_speed])
		return
	var ls := Vector2(lead.vel.x, lead.vel.z).length()
	var aim: Vector3 = _via[0] if not _via.is_empty() else _lead_to
	var nd := Vector3(aim.x - lead.pos.x, 0, aim.z - lead.pos.z)
	_pace_head = atan2(-lead.vel.x, -lead.vel.z) if ls > 2.0 else lead.yaw
	var turn := absf(angle_difference(_pace_head, atan2(-nd.x, -nd.z))) if nd.length() > 1.0 else 0.0
	_lead_accel = maxf(_lead_accel, float(_pace.get("accel", 25.0)))
	_lead_ramp = ls
	if ls < _lead_speed * 0.6 or turn > deg_to_rad(float(_pace.get("order_turn", 45.0))):
		_pace_order_t = m.mission_t
		_pace_off_t = -1.0
		_pace_moved.clear()
		_pace_top = 0.0
		_pace_top_p = 0.0
		_pace_done = false
		if _pace_log:
			LogBatch.out("PACE %.1f ORDER %s: %.0f m/s now, the leg %.0f deg round, cruise %.0f m/s: the flight carries on till it's been said (the call, the marker: ORDER PACE)" % [m.mission_t,
				beat.get("id", ""), ls, rad_to_deg(turn), _lead_speed])


## ORDER PACE: while the lead's order is still being said (or the beat after it), she carries on as she
## was (her speed and heading, her height over the ground); released, her NOE flag goes over, she ramps up
## from where she is and turns at the pace's rate (_pace_dir), and the rest go after her (_pace_go).
## True while holding (the caller skips the rest of the move).
func _order_hold(dt: float) -> bool:
	if _order_tk.is_empty():
		return false
	if OrderPace.pending(_order_tk):
		# (the new leg's well round: she comes off the power and slows, holding her heading, while it's said;
		# with BETA in reach at NOE never: FlightNav.coast, every lead mode, the plan's too)
		if _noe_next and not lead.noe and nav.hot:
			lead.noe = true  # (on the legs in among them and the leg's flown at NOE: up and away at once, not stood there while it's said)
		nav.coast(dt, _order_brake)
		return true
	if not bool(_order_tk.get("applied", false)):
		_order_tk["applied"] = true
		lead.noe = _noe_next
		_lead_ramp = Vector2(lead.vel.x, lead.vel.z).length()
		_lead_accel = maxf(_lead_accel, float(ORDER_PACE["accel"]))
		if _pace_head == INF and Vector2(lead.vel.x, lead.vel.z).length() > 2.0:
			_pace_head = atan2(-lead.vel.x, -lead.vel.z)
		OrderPace.took(_order_tk, "the lead")
		_pace_go()
		if _lead_mode in ["route", "climb", "flee"]:
			# (she held her course while it was said: the route from here, where she really is, shown and flown)
			_lead_path_build(false)
			_plan_show("the order's out", false, true)
	return false


## The beat's wait out: she leads off; the rest go after her, one by one.
func _pace_go() -> void:
	_pace_off_t = m.mission_t
	var st: Array = _pace.get("stagger", OrderPace.STAGGER) if _pace_full else OrderPace.STAGGER
	var others: Array = []
	for wm in flight.values():
		if wm.alive and wm.slot_offset != Vector3.ZERO:
			others.append(wm)
	others.sort_custom(func(a, b): return int(a.slot) < int(b.slot))
	for i in others.size():
		var f := float(i) / maxf(others.size() - 1, 1)
		others[i].go_delay = lerpf(float(st[0]), float(st[1]), f) + randf() * 0.25
		others[i].go_ticket = _order_tk
	if _pace_log:
		LogBatch.out("PACE %.1f LEAD OFF (%.1f s after the order): the wing after her in %.1f-%.1f s" % [m.mission_t, m.mission_t - _pace_order_t, float(st[0]), float(st[1])])


func _pace_auto(a: Dictionary) -> Dictionary:
	var aim: Vector3 = _via[0] if not _via.is_empty() else _lead_to
	var to := Vector3(aim.x - p.pos.x, 0, aim.z - p.pos.z)
	a["turn"] = clampf(wrapf(atan2(-to.x, -to.z) - p.yaw, -PI, PI), -0.6, 0.6)
	var pv := Vector2(p.vel.x, p.vel.z).length()
	a["w"] = 1.0 if to.length() > maxf(300.0, pv * 2.5) else (-0.6 if pv > 30.0 else 0.0)  # (there: easing off, not flying past)
	if p.heat < 35.0:
		_pt_boost = true  # (Shift held in stretches: on till the units run hot, off till they've cooled)
	elif p.heat > 70.0:
		_pt_boost = false
	match _pace_test:
		"walk", "run":
			a["noe"] = false
			a["boost"] = false
			if _pace_test == "walk":
				a["w"] = minf(float(a["w"]), PilotMech.WALK_SPEED / PilotMech.RUN_SPEED)
		"hover":
			a["noe"] = false
			a["jump"] = p.agl < 14.0
			a["boost"] = _pt_boost and float(a["w"]) > 0.0
		_:
			a["noe"] = true
			a["boost"] = _pace_test == "boost" and _pt_boost and float(a["w"]) > 0.0
			var hv := Vector3(p.vel.x, 0, p.vel.z)
			var top: float = m._obstacle_top(hv, 600.0)
			var need: float = top - p.ground_h + 10.0
			a["jump"] = p.agl < need and lasers.margin > 12.0
			a["descend"] = (need <= 0.0 and p.agl > 14.0) or lasers.level >= 2
	return a


## Her speed on a paced route (see PACE above).
func _pace_speed(dt: float, to: Vector3) -> float:
	var dir := Vector3(to.x, 0, to.z).normalized() if Vector2(to.x, to.z).length() > 1.0 else Vector3(-sin(lead.yaw), 0, -cos(lead.yaw))
	var ok_p: bool = p.alive and p.phase == "mech" and not slave and not p.jump_lost
	var rel := Vector3(p.pos.x - lead.pos.x, 0, p.pos.z - lead.pos.z)
	var along := rel.dot(dir)
	var behind := maxf(-along, absf(rel.cross(dir).y) - 300.0)  # (well out to one side counts as behind too; out ahead never does)
	var pv := Vector2(p.vel.x, p.vel.z).length()
	var lag := float(_pace.get("lag", 350.0))
	var stop := float(_pace.get("stop", 700.0))
	_pace_jump_t = _pace_jump_t + dt if ok_p and not p.noe else 0.0
	# (THE MODE only with the pace's "mode_t": since the Developer's 2026-10-19 reports #21 / #25 ("no one is
	# moving in NOE just walking slowly", "walking home again") the captain's pace has none: in transit and on
	# the way home she flies NOE whatever the player does, at their pace when they're up with her or ahead, and
	# waits for one lagging (stopped, the wing's NOE goes over to jump mode: Wingman._noe_slow))
	var walk: bool = _pace.has("mode_t") and _pace_jump_t >= float(_pace["mode_t"]) and behind < lag
	if walk != _pace_walk:
		_pace_walk = walk
		if _pace_log:
			LogBatch.out("PACE %.1f the player %s: she %s" % [m.mission_t, "in jump mode" if walk else "back in NOE (or lagging)", "drops to jump mode, at their pace" if walk else "flies NOE again"])
	lead.noe = not walk
	# (the player's pace along the leg counts once they're up with her or ahead: one coming up from
	# behind faster than her is catching up, not setting the pace, or the two would wind each other up)
	var pa := maxf(Vector3(p.vel.x, 0, p.vel.z).dot(dir), 0.0)
	var level: bool = ok_p and along > -float(_pace.get("level", 60.0))
	var target := _lead_speed
	if walk:
		target = clampf(pa, PilotMech.WALK_SPEED, PilotMech.HOVER_TOP)
	elif level:
		target = maxf(_lead_speed, pa)
	if level and along > 0.0:
		target += minf(along * 0.15, 30.0)  # (one out ahead: a little more, to come up with them)
	target = minf(target, PilotMech.HOVER_TOP if walk else float(_pace.get("top", 215.0)))
	_pace_lagging = ok_p and behind > lag and not (ss != null and ss.solo_gone())  # (home alone: nobody waits for them)
	if _pace_lagging:
		target *= clampf(1.0 - (behind - lag) / maxf(stop - lag, 1.0), 0.0, 1.0)  # (lagging: she eases off, then waits)
	return target


## Her heading on a paced route: kept through the order's beat, then turned onto the leg at "turn" deg/s.
func _pace_dir(dt: float, dir: Vector3, dist: float) -> Vector3:
	if _pace_head == INF:
		_pace_head = lead.yaw
	if not OrderPace.pending(_order_tk) and dir != Vector3.ZERO:
		var want := atan2(-dir.x, -dir.z)
		# (at speed no faster than a banked turn at FlightPlan.A_PATH: 50 deg/s at 145 m/s was a 13 g snap round,
		# the Developer 2026-10-23 #2 "they go left right when they should curve")
		var rate := minf(deg_to_rad(float(_pace.get("turn", 50.0))), FlightNav.TURN_A / maxf(Vector2(lead.vel.x, lead.vel.z).length(), 1.0))
		# (on the spot only when she's slow: at speed the turn's banked, right to the end of the leg)
		_pace_head = want if dist < 80.0 and Vector2(lead.vel.x, lead.vel.z).length() < FlightNav.FREE_TURN_V else rotate_toward(_pace_head, want, rate * dt)
	return Vector3(-sin(_pace_head), 0, -cos(_pace_head))


## --pacelog: after an order, each wingman's delay to moving off (going 15 m/s or more within 35 deg of
## her new heading), the wing's top speed (and the player's) in the PACE_WATCH s after; every 2 s the pace.
func _pace_watch(dt: float) -> void:
	if not _pace_log:
		return
	if not _pace_done and _pace_off_t >= 0.0:
		var aim: Vector3 = _via[0] if not _via.is_empty() else _lead_to
		var hv := Vector3(aim.x - lead.pos.x, 0, aim.z - lead.pos.z).normalized()  # (the new leg's way)
		for cs in flight:
			var wm = flight[cs]
			if not wm.alive:
				continue
			var v := Vector3(wm.vel.x, 0, wm.vel.z)
			_pace_top = maxf(_pace_top, v.length())
			if not _pace_moved.has(cs) and v.length() > 15.0 and v.normalized().dot(hv) > cos(deg_to_rad(35.0)):
				_pace_moved[cs] = m.mission_t - _pace_order_t
		_pace_top_p = maxf(_pace_top_p, Vector2(p.vel.x, p.vel.z).length())
		if m.mission_t - _pace_order_t > PACE_WATCH:
			_pace_done = true
			var ds := []
			for cs in flight:
				ds.append("%s %s" % [cs, "%.1f s" % float(_pace_moved[cs]) if _pace_moved.has(cs) else "-"])
			LogBatch.out("PACE ORDER SUMMARY %s: moved off after the order: %s | the wing's top speed in %.0f s: %.0f m/s (the player's %.0f)" % [beat.get("id", ""),
				", ".join(ds), PACE_WATCH, _pace_top, _pace_top_p])
	_pace_log_t -= dt
	if _pace_log_t <= 0.0:
		_pace_log_t = 2.0
		var ws := 0.0
		var wn := 0
		var wgap := 0.0
		for wm in flight.values():
			if wm.alive and wm.phase == "mech":
				ws += Vector2(wm.vel.x, wm.vel.z).length()
				wgap += _flat(wm.pos, p.pos)
				wn += 1
		LogBatch.out("PACE %.1f %s lead %.0f m/s %s, wing %.0f m/s (%.0f m from the player on average), player %.0f m/s %s, %.0f m from her%s" % [m.mission_t, beat.get("id", ""),
			Vector2(lead.vel.x, lead.vel.z).length(), "NOE" if lead.noe else "JUMP", ws / maxf(wn, 1), wgap / maxf(wn, 1),
			Vector2(p.vel.x, p.vel.z).length(), "NOE" if p.noe else "JUMP", _flat(p.pos, lead.pos), " (the order's beat)" if OrderPace.pending(_order_tk) else ""])


## Does the flight's route go on from this beat's "to" (the beat moves on as the lead arrives, into another
## route lead: _route_chain's test)? Then there's no stop at it to ease into.
func _leg_goes_on() -> bool:
	var nx := String(beat.get("next", ""))
	if not beats.has(nx):
		return false
	var nb: Dictionary = beats[nx]
	var l = nb.get("lead", null)
	return l is Dictionary and String(l.get("mode", "hold")) == "route" and l.has("to")


## --- THE HERD GUARD (FlightNav.guard; the Developer 2026-10-23 #2, PRIORITY: "Pilots should never stop and
## just do nothing above a herd"): the story says where the lead STOPS (a route's end the beat doesn't move on
## from as she gets there, or a follow beat's post), the layer moves it out to the standoff if it's on a herd
## (nav.hg_to) and holds her speed and height over one (nav.hg, nav.hg_agl).
func _hg_tick() -> void:
	var u: Dictionary = beat.get("until", {})
	var stops := (_lead_mode == "route" and (not u.has("arrive") or float(u["arrive"]) < 200.0)) \
		or (_lead_mode == "hold" and String(beat.get("pilot", "follow")) == "follow" and _give_sd <= 0.0)
	# (a pilot-only detour, S&D's hunt marker, leaves her own leg: the guard too; a lead detour moves her: not hers)
	var stop_at := _lead_to if stops and not _lead_land and not _cover and not detour.has("pt") else Vector3.INF
	if _op_led() and not _cover and not detour.has("pt"):
		var mk := _waypoint()  # (a mark on a herd, "DESTROY NEST 1": she fights it from its edge: _plan_post)
		stop_at = Vector3(mk.x, 0.0, mk.z)
	nav.guard(stop_at, String(beat.get("id", "")))
	if _op_led():
		_op_press()


## A maker's mark on a herd ("DESTROY NEST 1"): her post is OP_EDGE m off its edge and closes in as they die, back only from the big
## ones (THE KILL DOCTRINE's grind). At the guard's own standoff, for waiting, a marked nest of 400 lost 21 in two minutes (2026-12-22).
const OP_EDGE := 200.0
func _op_press() -> void:
	if nav.hg_to == Vector3.INF:
		_op_sd = -1.0
		return
	if _op_sd < 0.0:
		_op_sd = nav.hg_ext + OP_EDGE
		_op_sd_t = m.mission_t
	var dt: float = m.mission_t - _op_sd_t
	if dt < 0.5:
		return
	_op_sd_t = m.mission_t
	if _flat(lead.pos, nav.hg_c) > _op_sd + 60.0:
		return  # (not at it yet)
	var near: Dictionary = Scan.nearest(swarm, lead.pos, KillDoctrine.GRIND_GAP)
	if not near.is_empty() and Swarm.bkind(near) in ["grappler", "destroyer"]:
		_op_sd = minf(_op_sd + KillDoctrine.GRIND_GIVE * dt, nav.hg_ext + FlightNav.HG_STANDOFF)
	else:
		_op_sd = maxf(_op_sd - (KillDoctrine.GRIND_PUSH if near.is_empty() else KillDoctrine.GRIND_CREEP) * dt, KillDoctrine.GRIND_SD_MIN)


## Where the reinforcements are headed: the player, or the ejected pod once it's down.
func _rescue_spot() -> Vector3:
	var lr = Game.last_resort
	if _pod_guard and lr != null and lr.pod != null and is_instance_valid(lr.pod):
		return lr.pod.position
	return p.pos


## The lead's orders for the kill (a plan through the route authority). now: the doctrine taken up (not the beat's
## own order): flown from where she is at once, no second ORDER PACE wait (the call's ticket was it).
func _kd_lead(spec: Dictionary, now: bool) -> void:
	_lead_mode = "plan"
	_lead_spec = spec
	_lead_speed = float(spec.get("speed", 130.0))
	lead.agl = float(spec.get("agl", 12.0))
	_plan_start(spec)
	if now:
		if not _order_tk.is_empty():
			OrderPace.cancel(_order_tk, "the kill doctrine: taken up")
			_order_tk = {}
		lead.noe = true
		_plan_update("the kill doctrine", true)


func _kd_wing() -> Array:
	var out := []
	for w in flight.values():
		if w is Wingman and w.alive and w.phase == "mech" and not OtherWing.owns(int(w.slot)) and not (ss != null and ss.relief != null and ReliefFlight.owns(int(w.slot))) and not rescuers.has(w):
			out.append(w)
	if ss != null and ss.other != null and ss.other.cfg.has("formation"):
		for w in ss.other.pilots:  # (THE OTHER FLIGHT IN FORMATION: the flight of 8 takes the one doctrine)
			if w is Wingman and w.alive and w.phase == "mech":
				out.append(w)
	return out


func _kd_tick(dt: float) -> void:
	if not kd.active():
		return
	var now: float = m.mission_t
	var wing := _kd_wing()
	var all_ai := []
	for w in flight.values():
		if w is Wingman and not OtherWing.owns(int(w.slot)):
			all_ai.append(w)
	kd.audit(dt, now, all_ai, swarm)
	if kd.audit_only:
		return
	_kd_ack_tick(now)
	if kd.live and kd.choice == KillDoctrine.STRIKE and kd.strike_stale(now, swarm.lasers):
		# (the runs aren't killing them (a green wing's aim, a group the passes keep missing): the lead calls the grind
		# instead, said and paced as the first call)
		var who2: Array = ss.sl() if ss != null else [1, true]
		kd.switch_to(KillDoctrine.GRIND)
		_kd_announce(who2, int(who2[0]) == p.slot and not bool(who2[1]), "the strike's runs stopped killing them: the grind instead")
		return
	if kd.live and data.has("kd_packs") and KillDoctrine.forced == "":
		# (THE PACKS' DOCTRINE: on to the next group: its own call, the strike for a pack, the grind for the main wave)
		var tg := _kd_target()
		if int(tg[0]) >= 0 and int(tg[0]) != _kd_blob:
			_kd_blob = int(tg[0])
			var want := _kd_pack_choice(int(tg[1]))
			if want != kd.choice:
				var who3: Array = ss.sl() if ss != null else [1, true]
				kd.switch_to(want)
				_kd_announce(who3, int(who3[0]) == p.slot and not bool(who3[1]), "THE PACKS: the next group, %d Laser-class: the %s" % [int(tg[1]), want])
				return
	if kd.choice == "":
		if beat_t < KillDoctrine.CALL_AFTER:
			return
		var who: Array = ss.sl() if ss != null else [1, true]
		var human: bool = int(who[0]) == p.slot and not bool(who[1])
		if human and kd.player_pick == "" and KillDoctrine.forced == "" and beat_t < KillDoctrine.CALL_AFTER + KillDoctrine.PLAYER_WAIT:
			if hud.prompt_text == "" or _kd_prompt:
				hud.prompt_text = "KILL ORDER: 6 > 0 > 0, THEN 1 STRIKE / 2 GRIND"
				_kd_prompt = true
			return
		if _kd_prompt:
			hud.prompt_text = ""
			_kd_prompt = false
		_kd_decide(who, human)
		return
	if not kd.live:
		if kd.tk.is_empty() or OrderPace.since(kd.tk) >= 0.0 or OrderPace.dead(kd.tk):
			kd.released(now)
			OrderPace.took(kd.tk, "the lead")
			var l: Dictionary = beat.get("lead", {})
			if kd.choice == KillDoctrine.STRIKE:
				_kd_lead({"mode": "plan", "to": l.get("to", "lead"), "speed": KillDoctrine.STRIKE_V, "agl": KillDoctrine.STRIKE_AGL, "end": "orbit"}, true)
				_pilot = "follow"  # (the test pilot flies the runs with the flight)
			else:
				_kd_lead({"mode": "plan", "to": l.get("to", "lead"), "speed": maxf(float(l.get("speed", 130.0)), 130.0), "agl": 12.0,
					"end": "post", "standoff": kd.grind_sd}, true)
				_pilot = ""  # (the beat's own "fight": the test pilot in jump mode with the flight)
			if _log:
				LogBatch.out("KILLDOCTRINE %.1f the lead takes up %s (%.1f s after the call)" % [now, kd.choice.to_upper(), now - kd.call_t])
		return
	var ni := int(groups.get(String(wp_spec()).get_slice(":", 1), -1)) if wp_spec() is String else -1
	for w in kd.hand_out(now, wing):
		w.doctrine = kd.choice
		w.hunt_nest = ni  # (their Laser-class first, wherever they are: Wingman._pick_target)
		OrderPace.took(kd.tk, String(w.callsign))
		if _log:
			LogBatch.out("KILLDOCTRINE %.1f %s takes up %s" % [now, w.callsign, kd.choice.to_upper()])
	if kd.choice == KillDoctrine.GRIND:
		var gt0 := Hitch.t()
		kd.grind_tick(dt, lead.pos, wing, swarm)
		Hitch.lap("mission.kd_grind", gt0)
	if kd.live:
		# (the fight's front for the flank spots, and THE FRAY's clock: Wingman.face_at / fray_t)
		var fa := _laser_herd_point(ni) if ni >= 0 else Vector3.INF
		if fa == Vector3.ZERO:
			fa = Vector3.INF  # (none left: _laser_herd_point's empty answer)
		var own: bool = ss != null and ss.other != null and ss.other.claimed() >= 0
		for w in wing:
			if w.doctrine != "" and not (own and OtherWing.owns(int(w.slot))):  # (THE SPLIT: on their own group they face it)
				w.face_at = fa
				w.fray_t += dt
	if KillDoctrine.log_on:
		_kdform_t -= dt
		if _kdform_t <= 0.0:
			_kdform_t = 5.0
			# (--kdlog: where each machine of the flight is in the lead's frame, x right, z behind, and which carry a shield:
			# the ground formation, shields up front, as it holds and as it frays)
			var fy := lead.yaw
			for w in wing:
				if w.face_at != Vector3.INF:
					fy = w._frame_yaw(lead)  # (the fight's front: toward the group)
					break
			var inv := Basis(Vector3.UP, fy).inverse()
			var row := []
			for w in wing:
				var o: Vector3 = inv * (w.pos - lead.pos)
				row.append("%s %s(%+.0f, %+.0f) agl %.0f" % [w.label if String(w.label) != "" else String(w.callsign), "SHIELD " if int(w.shield_arm) >= 0 else "", o.x, o.z, float(w.agl)])
			LogBatch.out("KDFORM %.1f %s" % [m.mission_t, " | ".join(row)])


func _kd_target() -> Array:
	var ni := int(groups.get(String(wp_spec()).get_slice(":", 1), -1)) if wp_spec() is String else -1
	var bi := int(_lhp_pick.get(ni, -1))
	if bi < 0 or bi >= swarm.blobs.size():
		return [-1, 0, 0]
	var lz := 0
	for c in swarm.lasers:
		if Swarm.balive(c) and int(Swarm.bblob(c)) == bi:
			lz += 1
	var herd := Scan.alive_n(swarm, swarm.blobs[bi])  # (THE BETA STORE stage 3: the native head count)
	return [bi, lz, herd]


func _kd_pack_choice(lz: int) -> String:
	return KillDoctrine.STRIKE if lz <= int(data.get("kd_packs", {}).get("strike_max", 6)) else KillDoctrine.GRIND


## The pick and the call (host / solo).
func _kd_decide(who: Array, human: bool) -> void:
	var lw = null
	for w in flight.values():
		if w is Wingman and int(w.slot) == int(who[0]):
			lw = w
	var herd := 0
	var lz := 0
	var gi := int(groups.get(String(wp_spec()).get_slice(":", 1), -1)) if wp_spec() is String else -1
	if gi >= 0:
		for b in swarm.nest_blobs(gi):
			herd += Scan.alive_n(swarm, b)
		for c in swarm.lasers:
			if Swarm.balive(c) and int(swarm.blobs[Swarm.bblob(c)].get("nest", -1)) == gi:
				lz += 1
	var cls := String(lw.pilot_class) if lw != null and String(lw.pilot_class) != "" else "VETERAN"
	var pers := String(PilotGen.member_for_slot(int(who[0])).get("pers", "steady"))
	var pk := KillDoctrine.pick(cls, pers, _kd_wing(), herd, lz, randf_range(-0.2, 0.2), lasers.near_skim_r > 0.0)
	if data.has("kd_packs"):
		var tg := _kd_target()
		_kd_blob = int(tg[0])
		if int(tg[0]) >= 0:
			pk = [_kd_pack_choice(int(tg[1])), 0.0, "THE PACKS: %d Laser-class in this group, %d BETA round them" % [int(tg[1]), int(tg[2])]]
		else:
			# (no group picked yet, the satellites' area: what's left to the flight first, a pack or the main wave)
			var ni0 := int(groups.get(String(wp_spec()).get_slice(":", 1), -1)) if wp_spec() is String else -1
			var fewest := 999
			var el := _lhp_eligible(ni0)
			for c in swarm.lasers:
				if Swarm.balive(c) and el.has(int(Swarm.bblob(c))):
					var n := 0
					for c2 in swarm.lasers:
						if Swarm.balive(c2) and int(Swarm.bblob(c2)) == int(Swarm.bblob(c)):
							n += 1
					fewest = mini(fewest, n)
			if fewest < 999:
				pk = [_kd_pack_choice(fewest), 0.0, "THE PACKS: the flight's next is a group of %d" % fewest]
	var choice := String(pk[0])
	var by := "ai"
	if KillDoctrine.forced in [KillDoctrine.STRIKE, KillDoctrine.GRIND]:
		choice = KillDoctrine.forced
		by = "forced"
	elif human and kd.player_pick != "":
		choice = kd.player_pick
		by = "player"
	elif human:
		by = "default"  # (the player led and didn't pick: the AI's suggestion)
	kd.choice = choice
	kd.by = by
	kd.why = String(pk[2])
	KillDoctrine.picks.append([choice, by])
	_kd_announce(who, human, "%s %s; score %+.2f: %s" % [cls, pers, float(pk[1]), pk[2]])


## The call (the pick, or the strike's switch to the grind): an AI lead's line, then the order's ticket, a wingmate's
## ack after it, the clients told, the key line.
func _kd_announce(who: Array, human: bool, why: String) -> void:
	var choice := kd.choice
	kd.call_t = m.mission_t
	# The call: an AI lead's own line (a human SL's is their own wheel call), then a wingmate's ack after it.
	var said := ""
	if not human:
		var id := "st_sj_%02d_kd_%s_%s" % [int(who[0]), choice, "a" if randf() < 0.5 else "b"]
		if radio.EVENTS.has(_lead_route(id)):
			_say(id, true)
			said = id
			if Net.online():
				Net.send_sortie_ev("say", {"id": id})
	kd.said = said
	kd.tk = OrderPace.issue("the kill doctrine %s" % choice.to_upper())
	var acker = null
	for w in _kd_wing():
		if int(w.slot) != int(who[0]) and (acker == null or int(w.slot) < int(acker.slot)):
			acker = w
	_kd_ack = ""
	_kd_ack_t = -1.0
	_kd_on_air = false
	if acker != null:
		var ack := "st_sj_%02d_kd_ack_%s" % [int(acker.slot), choice]
		if radio.EVENTS.has(ack):
			_kd_ack = ack  # (said as the call's words end: _kd_ack_tick)
	if Net.online():
		Net.send_sortie_ev("kd", {"d": choice})
	_kd_key(choice)
	LogBatch.out("KILLDOCTRINE %.1f %s: %s by %s (lead slot %d, %s)%s" % [m.mission_t, beat.get("id", ""), choice.to_upper(), kd.by, int(who[0]),
		why, "; said " + said if said != "" else ""])


## The wingmate's ack: once the lead's call is off the air (a human beat after it), or a few seconds after the call
## when there was none (a human SL's pick); dropped if the air never clears.
func _kd_ack_tick(now: float) -> void:
	if _kd_ack == "":
		return
	var on := not radio.current.is_empty() and String(radio.current[0]) == kd.said
	if on:
		_kd_on_air = true
		return
	if _kd_ack_t < 0.0 and (_kd_on_air or kd.said == "" or now - kd.call_t > 12.0):
		_kd_ack_t = now + randf_range(0.4, 0.9)
	if _kd_ack_t >= 0.0 and now >= _kd_ack_t:
		if radio.current.is_empty() or now - _kd_ack_t > 5.0:
			if radio.current.is_empty():
				_say(_kd_ack, true)
				if Net.online():
					Net.send_sortie_ev("say", {"id": _kd_ack})
			_kd_ack = ""


## The key line for the pick (every machine).
func _kd_key(choice: String) -> void:
	hud.objective_key = "STRIKE: NOE RUNS OVER THEM - SHOOT THE LASER-CLASS ON THE PASS" if choice == KillDoctrine.STRIKE \
		else "GRIND: JUMP MODE, LOW - PUSH IN WITH THE FLIGHT, KILL WHAT CLOSES"
