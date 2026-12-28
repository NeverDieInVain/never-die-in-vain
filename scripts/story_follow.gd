extends "res://scripts/story_lead.gd"
## Part of story.gd, split by layer (tools/split_gd.py; docs/architecture/README.md).
## Layer 7 of 12: follow/slave, easy follow and drills
## Holds no behaviour of its own beyond what was moved here verbatim; the finished
## object is story.gd, which extends the top layer.



## How far behind the flight the player is: flat, or twice the height short of a lead climbing away.
func _lag_gap() -> float:
	var gap := _flat(p.pos, lead.pos)
	if nav.alt > 100.0:
		gap = maxf(gap, (nav.alt - p.agl) * 2.0)
	return gap


## THE FALL-IN CALLS AND THE SLAVE OVERRIDE ARE GONE (the Developer's playtest 2026-11-06: "remove this slaving shit its so
## annoying", "get the out of formation thing to STFU im right by her, and she spams it all mission"): everywhere but the
## training missions, where following her is the lesson.
func _fall_in_off() -> bool:
	if p.tsa_low:
		return true  # (an A-10 can't keep up: no calls for it)
	var id := String(Game.mission_id)
	return not (id.begins_with("tutorial") or id.begins_with("intro") or id == "training")


func _follow_easy(fo: Dictionary, gap: float, no_haf: bool, dt: float) -> void:
	var far: Dictionary = fo["far"]
	var to_lead := Vector2(lead.pos.x - p.pos.x, lead.pos.z - p.pos.z)
	var heading_in: bool = to_lead.length() > 1.0 and Vector2(p.vel.x, p.vel.z).dot(to_lead.normalized()) >= float(far.get("heading", 35.0))
	var far_r := float(far.get("r", 3500.0))
	var wander_r := float(far.get("wander_r", 1800.0))
	_far_t = 0.0 if gap < far_r else (_far_t if heading_in else _far_t + dt)
	_wander_t = 0.0 if gap < wander_r * 0.85 else (_wander_t if heading_in else _wander_t + dt)
	var far_after := float(far.get("after", 10.0))
	var wander_after := float(far.get("wander_after", 60.0))
	var capped := gap > float(far.get("cap_r", 10000.0))
	var lead_t := float(far.get("warn_lead", 8.0))
	if gap < float(fo.get("back_r", 400.0)) and not no_haf:
		_far_warned = false
		_fol_t = 0.0
		_fol_ok += dt
		if _fol_ok >= float(fo.get("forgive", 60.0)):
			_fol_n = 0  # (back in long enough: the next lag can have its reminder again)
		return
	_fol_ok = 0.0
	var sl: Dictionary = fo.get("slave", {}) if _link() else {}
	var can_slave: bool = not sl.is_empty() and not p.downed and not p.pinned and not (p.haf and not _haf_story())
	if can_slave and (capped or _far_t >= far_after or _wander_t >= wander_after):
		_far_warned = false
		var bp := String(beat.get("pilot", ""))
		if _log:
			LogBatch.out("STORY %.1f follow: REALLY far (%.0f m from the flight; %.1f s past %.0f m, %.1f s past %.0f m%s)" % [m.mission_t, gap, _far_t, far_r, _wander_t, wander_r, ", past the cap" if capped else ""])
		_far_t = 0.0
		_wander_t = 0.0
		_slave_req(fo, sl, gap, bp if bp in Tutorial.PILOT_MODES else "")
		return
	if not _far_warned and (capped or _far_t >= far_after - lead_t or _wander_t >= wander_after - lead_t):
		_far_warned = true
		var wid := _pick(far.get("warn", []))
		if wid != "":
			_say(wid, true)
		_fol_next = m.mission_t + float(fo.get("every", 30.0))
		if _log:
			LogBatch.out("STORY %.1f follow: last warning, %.0f m from the flight (%s)" % [m.mission_t, gap, wid])
		return
	if (gap < float(fo.get("r", 1200.0)) or bool(fo.get("haf", false))) and not no_haf:  # (a HAF beat's reminder is the call to engage it: never to one who has, ahead of her or not)
		_fol_t = 0.0
		return
	_fol_t += dt
	if _fol_t < float(fo.get("after", 12.0)) or m.mission_t < _fol_next:
		return
	var says: Array = fo.get("say", [])
	if _fol_n < says.size():
		var id := _pick(says[_fol_n])
		_fol_n += 1
		_fol_next = m.mission_t + float(fo.get("every", 30.0))
		if id != "":
			_say(id)
		if _log:
			LogBatch.out("STORY %.1f follow: %.0f m from the flight%s, a reminder (%s)" % [m.mission_t, gap, " (not in HAF)" if no_haf else "", id])


## A story that flies HAF itself (Tutorial 2): the override can fly it (and out of it) too.
func _haf_story() -> bool:
	return p.haf_allowed or p.haf


## The player's done their part of the drill already (its "done": {"landed": r}: down on the legs,
## stopped, within r of the beat's waypoint): waiting on the others is no reason for a reprimand.
func _drill_done(dr: Dictionary) -> bool:
	var d: Dictionary = dr.get("done", {})
	if d.has("landed"):
		return p.grounded and not p.noe and not p.hover and p.speed_kmh() < 12.0 and _flat(p.pos, _waypoint()) < float(d["landed"])
	return false


func _drill_ok(fo: Dictionary) -> bool:
	var who := String(fo.get("who", "S1"))
	if not flight.has(who) or not flight[who].alive:
		return false
	if Net.online() and Net.is_human(flight[who].slot):
		return false
	return p.alive and p.phase == "mech" and not p.jump_lost and not _cover and not (m.embark != null and m.embark.busy())


func _follow_active(fo: Dictionary) -> bool:
	if beat.get("no_follow", false) or not (_lead_mode in ["route", "climb", "ring", "flee", "plan"] or (_lead_mode == "hold" and beat.get("leash", false))):
		return false
	var who := String(fo.get("who", "S1"))
	if not flight.has(who) or not flight[who].alive or flight[who]._end_t >= 0.0:
		return false
	if Net.online() and Net.is_human(flight[who].slot):
		return false  # (a human flies the lead: no override from an AI)
	return p.alive and p.phase == "mech" and not p.jump_lost and not _cover and not (m.embark != null and m.embark.holding())


## Only a commander with link authority slaves a wingmate's TSF (Formation.has_command_link:
## the flight's commander alive in her machine; an acting leader has no link).
func _link() -> bool:
	return m.formation == null or m.formation.has_command_link()


func _slave_req(fo: Dictionary, sl: Dictionary, gap: float, mode := "", drill := false) -> void:
	_slave_wait = 0.0
	if _radio_busy_for(fo, 0.0):
		_slave_pend = [fo, sl, mode, drill]
		if _log:
			LogBatch.out("STORY %.1f SLAVE OVERRIDE due (%.0f m from the flight): waiting for the radio (%s on air)" % [m.mission_t, gap,
				radio.current[1] if not radio.current.is_empty() else "queue"])
		return
	_slave_on(fo, sl, gap, mode, drill)


## Is the slaver talking (or about to: next in the radio's queue), or anyone at all? Held up to
## SLAVE_WAIT_OWN s for their own line, SLAVE_WAIT_ANY s for others (own_only: only theirs).
func _radio_busy_for(fo: Dictionary, dt: float, own_only := false) -> bool:
	var who := String(fo.get("who", "S1"))
	var own: bool = (not radio.current.is_empty() and String(radio.current[1]) == who) 		or (not radio.queue.is_empty() and String(radio.queue[0][1]) == who)
	var any: bool = not radio.current.is_empty() or not radio.queue.is_empty()
	if not own and (own_only or not any):
		_slave_wait = 0.0
		return false
	_slave_wait += dt
	return _slave_wait < (SLAVE_WAIT_OWN if own else SLAVE_WAIT_ANY)


func _slave_contact() -> bool:
	return swarm != null and not Wingman._pg_near(swarm, p.pos, SLAVE_CONTACT_R).is_empty()


func _slave_danger() -> String:
	if swarm == null or float(p.agl) > SLAVE_DANGER_AGL:
		return ""
	var v := Vector3(p.vel.x, 0.0, p.vel.z)
	var vn := v.normalized() if v.length() > 5.0 else Vector3.ZERO
	for c in Wingman._pg_near(swarm, p.pos, SLAVE_DANGER_R):
		if not Swarm.balive(c):
			continue
		var d := Vector3(Swarm.bpos(c).x - p.pos.x, 0.0, Swarm.bpos(c).z - p.pos.z)
		if d.length() < SLAVE_TOUCH_R:
			return "BETA"
		var k := String(Swarm.bkind(c))
		if (k == "destroyer" or k == "grappler") and vn != Vector3.ZERO and d.length() > 1.0 and d.normalized().dot(vn) > 0.7:
			return "Destroyer-class" if k == "destroyer" else "Grappler-class"
	return ""


func _slave_on(fo: Dictionary, sl: Dictionary, gap: float, mode := "", drill := false) -> void:
	_slave_pend = []
	_slave_wait = 0.0
	if _slave_contact():
		_fol_next = m.mission_t + 5.0  # (in contact: the override waits till you're clear)
		if _log:
			LogBatch.out("STORY %.1f SLAVE OVERRIDE held: BETA within %.0f m of the player" % [m.mission_t, SLAVE_CONTACT_R])
		return
	slave = true
	_slave_mode = mode
	_slave_drill = drill
	_slave_beat = String(beat.get("id", ""))
	_slave_t = 0.0
	_slave_in = 0.0
	_slave_n += 1
	_slave_input = p.input_enabled
	p.input_enabled = false
	if m.formation != null and m.formation.locked():
		m.formation.release("slave")  # (her link replaces the formation lock)
	hud.slave_text = "SLAVE CONTROL - %s" % String(sl.get("label", "HOTARU 01"))
	hud.slave_on = true
	var id := _pick(sl.get("say", ""))
	if id != "":
		_say(id, true)
	m.audio.static_burst()
	# While she flies it: her dig, then the rookies' (each once a run).
	# (ahead of the beat's own chatter: this is what the flight's talking about now)
	_slave_q.clear()
	var ride := _pick(sl.get("ride", []))
	if ride != "":
		_slave_q.append(ride)
	for i in int(sl.get("tease_n", 1)):
		var tease := _pick(sl.get("tease", []))
		if tease != "":
			_slave_q.append(tease)
	for i in _slave_q.size():
		_queue.insert(i, [m.mission_t + 1.0, _slave_q[i], false])
	if _log:
		LogBatch.out("STORY %.1f SLAVE OVERRIDE%s: %.0f m from the flight after %d calls: the lead takes the player's machine (%s; %s %s)" % [m.mission_t,
			" (drill %s)" % _slave_beat if drill else "", gap, _drill_n if drill else _fol_n, mode if mode != "" else "follow", id, ride])


func _slave_off(sl: Dictionary, why: String) -> void:
	slave = false
	p.input_enabled = _slave_input
	if m.auto_name == "":
		p.auto = {}
	hud.slave_on = false
	_wander = false  # (tests: the wandering test pilot has learnt its lesson)
	_fol_t = 0.0
	_fol_ok = 0.0
	# Handed back with a breath before she watches again; lag again and it's the last warning,
	# then the link again.
	_fol_next = m.mission_t + float(sl.get("grace", 15.0))
	_fol_n = maxi((data.get("follow", {}).get("say", []) as Array).size() - 1, 0)
	_slave_mode = ""
	_slave_drill = false
	# Over before her dig or the rookies' got out: they keep for another time.
	for i in range(_queue.size() - 1, -1, -1):
		if String(_queue[i][1]) in _slave_q:
			_used.erase(String(_queue[i][1]))
			_queue.remove_at(i)
	_slave_q.clear()
	if why in ["in formation", "drill done"]:
		var id := _pick(sl.get("release", ""))
		if id != "":
			_queue.push_front([m.mission_t, id, false])
	if _log:
		LogBatch.out("STORY %.1f slave override released (%s) after %.1f s, %.0f m from the flight" % [m.mission_t, why, _slave_t, _flat(p.pos, lead.pos)])


## How far behind a group's column heads the lead is (along the columns' back; -INF: no such group or
## no columns): Prologue.when's "behind:<group>:<m>".
func lead_behind(g: String) -> float:
	if not groups.has(g):
		return -INF
	var c := Vector3.ZERO
	var back := Vector3.ZERO
	var n := 0
	for b in swarm.nest_blobs(int(groups[g])):
		c += b["pos"]
		back += b.get("column", Vector3.ZERO)
		n += 1
	back.y = 0.0
	if n == 0 or back.length() < 0.01:
		return -INF
	c /= n
	return Vector3(lead.pos.x - c.x, 0, lead.pos.z - c.z).dot(back.normalized())
