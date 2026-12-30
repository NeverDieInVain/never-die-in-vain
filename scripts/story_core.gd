extends "res://scripts/story_state.gd"
## Part of story.gd, split by layer (tools/split_gd.py; docs/architecture/README.md).
## Layer 2 of 12: shared story helpers: places, radio queue, HUD, small lookups, and whatever the sections share
## Holds no behaviour of its own beyond what was moved here verbatim; the finished
## object is story.gd, which extends the top layer.



## Where the player (or, a modular sortie, wing slot `slot`) starts: [position, yaw].
static func start_of(mission: Dictionary, slot := -1) -> Array:
	var s: Dictionary = mission.get("story", {})
	if s.is_empty():
		return []
	if CarrierStart.wanted(s):
		return CarrierStart.start_spot(mission, Net.my_slot if slot < 0 else slot)  # (THE DECK START: on your elevator in the carrier's hangar)
	if s.has("hangar") and String(s["hangar"].get("start", "bays")) == "bays":
		return HangarBase.bay(s["hangar"], "ME")  # in your TSF's bay, facing the aisle
	var base := _pt_static(s, s.get("start", "base"))
	var head := _pt_static(s, s.get("start_heading", "base"))
	var me: Array = s.get("player_spot", [0.0, 0.0])
	if bool(s.get("sortie", false)):
		# A modular sortie's wing: line abreast on the start, each slot its own spot (co-op: every
		# human on their own, the AI wingmen beside them).
		me = SORTIE_PARK.get(Net.my_slot if slot < 0 else slot, [0.0, 0.0])
		if s.get("sortie_park") is Dictionary:  # (a type's own: THE SEAWALL's launch gallery, the four on its rails 18 m apart)
			me = (s["sortie_park"] as Dictionary).get(str(Net.my_slot if slot < 0 else slot), me)
	var b := Basis(Vector3.UP, atan2(-(head - base).x, -(head - base).z))
	var at := base + b * Vector3(float(me[0]), 0, float(me[1]))
	if bool(s.get("start_placed", false)):
		at = _clear_start(base, b, Vector2(float(me[0]), float(me[1])))
	at.y = Terrain.ground_top(at.x, at.z)  # (a deck's, THE SEAWALL's launch tubes' floor: not the hill over them)
	return [at, atan2(-(head - base).x, -(head - base).z)]


## A start the player put down (a custom mission's START POINT) can be on a town's street: the nearest place to this TSF's own
## spot (me, in the line's frame) with no building within CLEAR_R and no deep water, nearer to its spot than to any other's, so two
## never take the same one. The same on every machine. None: its spot as it is.
const CLEAR_R := 9.0
static var _clear_memo := {}  # [this map's props, the line, the spot] -> where: the first answer stands (a town falls down as it's fought over)
static func _clear_start(base: Vector3, b: Basis, me: Vector2) -> Vector3:
	var own := base + b * Vector3(me.x, 0, me.y)
	var pr = Game.props
	if pr == null or not is_instance_valid(pr):
		return own
	var key := [pr.get_instance_id(), base, me]
	if not _clear_memo.has(key):
		if _clear_memo.size() > 64:
			_clear_memo.clear()
		_clear_memo[key] = _clear_spot(own, base, b, me, pr)
	return _clear_memo[key]


static func _clear_spot(own: Vector3, base: Vector3, b: Basis, me: Vector2, pr) -> Vector3:
	for i in 16:
		for k in (12 if i > 0 else 1):
			var a := TAU * k / 12.0
			var q := me + Vector2(cos(a), sin(a)) * (i * 8.0)
			if i > 0 and SORTIE_PARK.values().any(func(o): return q.distance_to(Vector2(float(o[0]), float(o[1]))) + 6.0 < q.distance_to(me)):
				continue
			var w := base + b * Vector3(q.x, 0, q.y)
			if Terrain.water_depth(w.x, w.z) < 1.0 and [Vector2.ZERO, Vector2(CLEAR_R, 0), Vector2(-CLEAR_R, 0), Vector2(0, CLEAR_R), Vector2(0, -CLEAR_R)].all(
					func(o): return pr.roof_at(w.x + o.x, w.z + o.y, 1.0e4) == -INF):
				return w
	return own


## The story's premade pilot, if it's flown as one (the story block's "persona": a name in
## data/personas.json, or the block itself): {name, callsign, rank, look, tsf (a livery dictionary:
## a name in the story's "liveries" is looked up)}; {} = flown as the player's own pilot.
static func persona_of(mission: Dictionary) -> Dictionary:
	var s: Dictionary = mission.get("story", {})
	var pd = s.get("persona", null)
	if pd is String:
		var all = Mods.read_json("res://data/personas.json") if FileAccess.file_exists("res://data/personas.json") else null
		pd = (all as Dictionary).get(pd, null) if all is Dictionary else null
	if not (pd is Dictionary):
		return {}
	var out: Dictionary = (pd as Dictionary).duplicate(true)
	var tsf = out.get("tsf", null)
	if tsf is String:
		var liv = s.get("liveries", {}).get(tsf, null)
		if liv is Dictionary:
			out["tsf"] = liv
		else:
			out.erase("tsf")
	# The story's loadout for its premade pilot (data/loadouts.json: "player_loadout"), over the paint's weapons.
	if out.get("tsf") is Dictionary and String(s.get("player_loadout", "")) != "":
		out["tsf"] = Livery.with_loadout(out["tsf"], String(s["player_loadout"]))
	return out


static func _pt_static(s: Dictionary, v) -> Vector3:
	if v is Array:
		return Vector3(float(v[0]), Terrain.height(float(v[0]), float(v[1])), float(v[1]))
	var name := String(v)
	var pts: Dictionary = s.get("points", {})
	if pts.has(name):
		return _pt_static(s, pts[name])  # the story's own name for a place
	if name.begins_with("farm_open:"):
		# "farm_open:x,z,d": d m behind the farmstead nearest (x, z), past its yard, on the open ground (the last
		# stand's ring: the Developer 2026-10-18, FIREFLIES #11, "they step on the farmhouse destroying the barn").
		var fq := name.substr(10).split(",")
		var fat := Vector2(float(fq[0]), float(fq[1]))
		var fbest := fat
		var fyaw := 0.0
		var fbd := INF
		if Game.props != null:
			for i in Game.props.farmsteads.size():
				var f: Vector2 = Game.props.farmsteads[i]
				if f.distance_to(fat) < fbd:
					fbd = f.distance_to(fat)
					fbest = f
					fyaw = Game.props.farmstead_yaws[i] if i < Game.props.farmstead_yaws.size() else 0.0
		var back := Basis(Vector3.UP, fyaw) * Vector3(0, 0, 1)
		var at := fbest + Vector2(back.x, back.z) * float(fq[2])
		return Vector3(at.x, Terrain.height(at.x, at.y), at.y)
	if name.begins_with("farm:"):
		# The zone's farmstead nearest (x, z): "farm:900,6900".
		var q := name.substr(5).split(",")
		var at := Vector2(float(q[0]), float(q[1]))
		var best := at
		var bd := INF
		if Game.props != null:
			for f in Game.props.farmsteads:
				if f.distance_to(at) < bd:
					bd = f.distance_to(at)
					best = f
		return Vector3(best.x, Terrain.height(best.x, best.y), best.y)
	# A named place in the map zone: a waypoint (pad, alpha...), a village, "base".
	var zp: Dictionary = Terrain.point(name.trim_prefix("zone:"))
	if not zp.is_empty():
		return Vector3(float(zp["x"]), float(zp["y"]), float(zp["z"]))
	push_error("story: no point %s in zone %s" % [name, Terrain.zone])
	return Vector3.ZERO


## Is this place one of the moving wave's (SortieGen._moving: the compile's "march" "pts")?
func _moving(v) -> bool:
	return v is Array and (v as Array).size() >= 2 and _march_pts.has(Vector2(float(v[0]), float(v[1])))


## A flight member's paint: "livery" names one of the story's "liveries" (or is a livery
## dictionary itself); none = the wing's usual AI paint for that slot.
func _livery(f: Dictionary, slot: int) -> Dictionary:
	var l = f.get("livery", null)
	var out: Dictionary
	if l is String:
		l = data.get("liveries", {}).get(l, null)
	if l is float or l is int:
		out = Livery.ai(int(l))  # (a slot's usual AI paint: Story Mission 2's Kurenai)
	else:
		out = Livery.normalize(l) if l is Dictionary else Livery.ai(slot)
	# Its named loadout (data/loadouts.json: GUN SWEEPER / HEAVY SWEEPER / STORM VANGUARD) over the paint's weapons.
	if String(f.get("loadout", "")) != "":
		out = Livery.with_loadout(out, String(f["loadout"]))
	elif slot >= 1 and slot <= 4 and not (l is Dictionary and ((l as Dictionary).has("pintle") or (l as Dictionary).has("shield") or (l as Dictionary).has("hands") or (l as Dictionary).has("hand_sword"))):
		out = Livery.with_wing_loadout(out, slot)  # (none named, the player's own flight: its position's fit, THE WING'S OWN LOADOUTS)
	return out


## A flight member's skill block (Wingman.VETERAN keys; none = a veteran). A "class" (PILOT CLASS,
## data/pilot_ranks.json: Kurenai is an ACE) gives the class's block and moves, its own "skill" on top.
func _skill(f: Dictionary) -> Dictionary:
	var s = f.get("skill", {})
	s = s if s is Dictionary else {}
	if String(f.get("class", "")) in PilotRanks.ids() and not "--no-flight-class" in OS.get_cmdline_user_args():  # (tests: the A/B)
		var b := PilotRanks.skill(String(f["class"]))
		b.merge(s, true)
		return b
	return s


## Did this run succeed (Pilots.story_result at the debrief)? The player came through alive with
## one of the story's "success_endings" (any ending at all if the block doesn't list them). Dying
## is the only failure: the endings themselves are all ways of living through it.
func success() -> bool:
	# ("none_return": a story everyone dies in, FIREFLIES: its endings are ways of dying, and played
	# to one of them it's complete)
	if ending == "" or (not p.alive and not bool(data.get("none_return", false))):
		return false
	var ok: Array = data.get("success_endings", [])
	return ok.is_empty() or ending in ok


## G (Embark): may the pilot get out of the machine now? On the pad before the launch (a "wait"
## beat), in a beat that says so ("disembark": true / false overrides), or once it's over.
func disembark_ok() -> bool:
	return bool(beat.get("disembark", String(beat.get("pilot", "")) == "wait")) or ending != ""


## A line nobody can say (dead, or a human flies that slot) is skipped; a line is queued so the
## story's calls follow each other in order, each when the radio is free.
## expire > 0 ([t, "say", id, delay, expire]): dropped if it hasn't gone out that long after it was due (a line
## about a moment that's passed: FIREFLIES' "Keep it tight!" after the ring's gone).
func _queue_line(id: String, delay: float, urgent: bool, expire := -1.0) -> void:
	if expire > 0.0:
		_queue.append([m.mission_t + delay, id, urgent, m.mission_t + delay + expire])
	else:
		_queue.append([m.mission_t + delay, id, urgent])


func _say(id: String, urgent := false) -> void:
	id = _lead_route(id)
	if not radio.EVENTS.has(id):
		push_warning("story: no radio line %s" % id)
		return
	if String(radio.EVENTS[id][0]) == "ME":
		m._me(id, 0.0, urgent)
		return
	if Net.online():
		# (docs/MP_AUDIT.md 2: a line only the host's game knows to say - the supply rules' bingo and joker, the wall's
		# radio, how a beat ended, the captain's warnings - never reached a guest. Every story line the host says goes to the
		# guests; a line both machines say (a beat's own cue) goes out once here, whichever copy comes first)
		if Net.is_host():
			Net.send_sortie_ev("say", {"id": id, "u": urgent})
		elif not _net_say_ok(id):
			return
	radio.event(id, true, urgent)


const NET_SAY_SAME := 30.0  # s: the same line from the host and from this machine's own cue within this is one line
var _net_said := {}  # (a guest) line id -> when it last went out here (s, the clock's)
func _net_say_ok(id: String) -> bool:
	var now := Time.get_ticks_msec() * 0.001
	if now - float(_net_said.get(id, -1000.0)) < NET_SAY_SAME:
		return false
	_net_said[id] = now
	return true


## (a guest) The host's story said this line.
func net_say(id: String, urgent: bool) -> void:
	if radio == null or not radio.EVENTS.has(id) or String(radio.EVENTS[id][0]) == "ME" or not _net_say_ok(id):
		return
	radio.event(id, true, urgent)


## THE CAPTAIN'S WING: while Kurenai leads, the flight's orders are hers (the coordinator 2026-10-19: Kagari's
## "All units, on me! We meet them out front!" with Kurenai leading). An 01 order with a Kurenai take in the
## captain's "lines" ("lead:<id>") goes out as hers; with her down (or not leading) 01 says it as written.
func _lead_route(id: String) -> String:
	if ss == null or ss.captain == null or not id.begins_with("st_") or not ss.captain.leads():
		return id
	var ku: String = ss.captain.line("lead:" + id)
	return ku if ku != "" and radio.EVENTS.has(ku) else id


func _flush_queue() -> void:
	# (a beat's lull chatter on the air never holds up the story's line: it goes out and cuts it, StoryLulls)
	if _queue.is_empty() or (not radio.current.is_empty() and not lulls.on_air()) or not radio.queue.is_empty():
		return
	var q: Array = _queue[0]
	if m.mission_t < float(q[0]):
		return
	_queue.pop_front()
	var id := _lead_route(String(q[1]))
	if q.size() > 3 and m.mission_t > float(q[3]):
		if _log:
			LogBatch.out("STORY %.1f %s dropped: too late to be true (%.1f s waiting)" % [m.mission_t, id, m.mission_t - float(q[0])])
		_flush_queue()
		return
	if radio.EVENTS.has(id) and not radio.speaker_ok(String(radio.EVENTS[id][0])):
		_flush_queue()  # that one can't talk any more: straight on to the next
		return
	_say(id, bool(q[2]))


## Call and response: a reply never goes before its prompt. It waits for the prompt to actually
## go out (on the pane or over the top), then comes `s` seconds after that start, cutting in
## (or, "over", on top of it). A prompt that never goes out takes its reply with it (dropped
## when the beat ends). Each pair is logged with when both really started.
func _check_interrupts() -> void:
	for i in range(_interrupts.size() - 1, -1, -1):
		var it: Array = _interrupts[i]
		var t0: float = radio.started.get(it[0], -1.0)
		if t0 < float(it[5]) or radio.t - t0 < float(it[1]):
			continue
		_interrupts.remove_at(i)
		if it[3]:
			radio.step_on(String(it[2]))  # ("over": on top of it, both heard)
		else:
			_say(String(it[2]), true)
		_pairs.append([String(it[0]), t0, String(it[2])])


func _check_pairs() -> void:
	for i in range(_pairs.size() - 1, -1, -1):
		var pr: Array = _pairs[i]
		var t1: float = radio.started.get(pr[2], -1.0)
		if t1 < 0.0:
			continue
		_pairs.remove_at(i)
		LogBatch.out("PAIR %s @%.1f -> %s @%.1f %s" % [pr[0], pr[1], pr[2], t1, "OK" if t1 >= float(pr[1]) else "OUT OF ORDER"])


func _queued(id: String) -> bool:
	for q in _queue:
		if q[1] == id:
			return true
	return radio.playing(id)


func _laser_hold_check() -> void:
	if _laser_hold.is_empty():
		return
	var id := String(_laser_hold[0])
	var t0: float = radio.started.get(id, -1.0)
	var len := radio.line_length(id)
	var due := t0 >= float(_laser_hold[3]) and radio.t - t0 >= float(_laser_hold[1]) * maxf(len, 1.0)
	if due or beat_t > 10.0 or not p.alive:  # (a line that never went out: not held for ever)
		lasers.blind = false
		lasers.charge_scale = float(_laser_hold[2])
		_laser_ambush = true  # (the warning's on, the ceiling still not: nobody's said Laser-class yet)
		if _log:
			LogBatch.out("STORY %.1f laser warning released (%s on the air %.1f of %.1f s)" % [m.mission_t, id, radio.t - t0 if t0 >= 0.0 else -1.0, len])
		_laser_hold = []


## The funeral is over (or skipped, or off): the debrief.
func funeral_done() -> void:
	if _end_t < 0.0 or _end_t > 0.5:
		_end_t = 0.5
	hud.after_funeral = true
	if _log:
		LogBatch.out("STORY %.1f the funeral's over: the debrief (ending %s)" % [m.mission_t, ending])


func _shot_lines_tick() -> void:
	if _shot_lines.is_empty() or m.shots_dir == "":
		return
	if not _beat_start.has(String(beat.get("id", ""))):
		_beat_start[String(beat.get("id", ""))] = m.mission_t
	if _stray_t >= 0.0 and _stray_sent_t < 0.0:
		_stray_sent_t = m.mission_t
	for i in _shot_lines.size():
		if _shot_done.has(i):
			continue
		var id := String(_shot_lines[i][0])
		var due := INF
		if id == "stray":
			due = _stray_sent_t + float(_shot_lines[i][1]) if _stray_sent_t >= 0.0 else INF
		elif id.begins_with("beat:"):
			due = float(_beat_start.get(id.substr(5), INF)) + float(_shot_lines[i][1])
		elif radio.started.has(id):
			due = m.mission_t + float(_shot_lines[i][1]) - (radio.t - float(radio.started[id]))
		if m.mission_t < due:
			continue
		_shot_done[i] = true
		if bool(_shot_lines[i][2]) and m.hud.tac != null:
			m.hud.tac._hold_win.append([m.mission_t, m.mission_t + 7.0])
			m.hud.tac.set_process(true)
			m.shot_times.append(m.mission_t + 2.5)
			m.shot_times.sort()
		else:
			m.shot_times.push_front(m.mission_t)
		LogBatch.out("SHOTLINE %s at %.1f" % [id, m.mission_t])


func _group_blobs(name: String) -> Array[int]:
	var out: Array[int] = []
	if not groups.has(name):
		return out
	var nest := int(groups[name])
	for bi in swarm.blobs.size():
		if int(swarm.blobs[bi].get("nest", -1)) == nest:
			out.append(bi)
	return out


func ceil_holo_ref():
	return m.get("ceil_holo")


func _advisory_tick() -> void:
	hud.lasers_unknown = not _laser_known
	if not _laser_known:
		lasers.margin = INF
		lasers.margin_ahead = INF
		lasers.ceiling = INF
		if not _laser_ambush:
			lasers.level = 0
			lasers.in_sight = false
		return
	if _advisory <= 0.0 or not p.alive or p.phase != "mech":
		return
	var margin := _advisory - p.agl
	if margin < lasers.margin:
		lasers.margin = margin
		lasers.margin_ahead = minf(lasers.margin_ahead, margin)
		lasers.ceiling = minf(lasers.ceiling, p.ground_h + _advisory)
		var lv := 2 if margin < LaserNet.MARGIN_WARN else (1 if margin < LaserNet.MARGIN_EXPOSURE else 0)
		if lv > lasers.level:
			lasers.level = lv
			lasers.adv = true  # (the level is the report's, not a Laser-class's: nothing to designate)
	if _advisory_note != "":
		hud.objective_note = "%s   ALT %d m" % [_advisory_note, roundi(p.agl)]


func _start_end() -> void:
	if not _the_end.is_empty() or not p.alive:
		return
	if _sd_armed and Game.last_resort != null and Game.last_resort.sd_t > 0.0:
		# (his own countdown's already running: the blast is the end. Begun over it, the end's no_death swallowed the blast
		# and then waited for it for good: a player 2026-12-29, NDIV-9G, K at 3.8 s before down_b's "the_end")
		if _log:
			LogBatch.out("STORY %.1f the end waits for the self-destruct (%.1f s to go)" % [m.mission_t, Game.last_resort.sd_t])
		return
	_the_end = {"t": 0.0, "stage": 1, "reg": radio.t}
	# (K stays his to the last: armed while they're at the hatch, the end holds the hull for the
	# blast: _end_tick. The Developer: "I should be allowed to self destruct at any point".)
	tough = false
	_surge_t = -1.0
	_guarding = false
	var lr = Game.last_resort
	# (nothing else gets him now: no_death, the lock and the held hull stay on; the story runs the hull
	# down itself, in step with his words, and opens the hatch on their last syllable)
	_protecting = false
	p.invuln = false
	p.no_death = true
	if lr != null:
		lr.story_lock = true
		lr.breach_hold = true
	_queue.clear()
	radio.purge()
	if p.phase == "mech" and not p.downed:
		Game.sfx.play("trample", 4.0, 0.05)
		p.knock_down("OVERRUN")
	if lr != null:
		lr._breaching = true
		lr.breach = END_HULL
		lr._breach_said = true  # (no stock breach bark: his own words are on the mic)
		lr._getoff_t = 1.0e9
	var n := 0
	for k in 10:
		var a := TAU * k / 10.0
		var q := p.pos + Vector3(sin(a), 0, cos(a)) * randf_range(16.0, 28.0)
		var c := swarm.story_bring("tank" if k < 9 else "grappler", q, p.pos - q)
		if not c.is_empty():
			swarm.story_prey(c, p)
			n += 1
	var latched: int = swarm.test_latch(p, 3) if swarm.has_method("test_latch") else 0
	radio.purge()
	# Nothing stale on the air: what he (or anyone) was saying stops; from now on his only lines are the
	# end's own (the drag, the bite), grief from whoever's alive still gets through.
	if not radio.current.is_empty():
		radio._end()
	radio.me_only = {"_on": true, "me_breached": true, "me_breached_drag": true, "me_breached_drag__b": true, "me_breached_drag__c": true, "me_breached_drag__d": true, "me_breached_bite": true}
	var line := _end_line()
	if line != "":
		radio.me_only[line] = true
		_say(line, true)
		_duck(true)
	BreachScene.blog("story end: down, %d at the hull (%d on it), last words %.1f s" % [n, latched, _end_len()])
	if _log:
		LogBatch.out("STORY %.1f THE END begins: Four down, %d BETA at the hull (%d on it); %s" % [m.mission_t, n, latched,
			("his last words (%.1f s) as the hull goes" % _end_len()) if line != "" else ("no words: %.1f s at the hatch" % END_SILENT)])


func _end_line() -> String:
	return String(data.get("end_line", END_LINE))


func _end_len() -> float:
	return radio.line_length(_end_line()) if _end_line() != "" else END_SILENT


## The world's sound (the "World" bus: guns, BETA, hull) ducked under his last words.
func _duck(on: bool) -> void:
	var bi := AudioServer.get_bus_index("World")
	if bi < 0:
		return
	if on:
		_duck_db = AudioServer.get_bus_volume_db(bi)
		AudioServer.set_bus_volume_db(bi, _duck_db - 12.0)
	else:
		AudioServer.set_bus_volume_db(bi, _duck_db)


func _exit_tree() -> void:
	kd.close_beat()
	var kr := KillDoctrine.report()
	if kr != "":
		print(kr)  # (THE KILL DOCTRINE: WING GROUNDED IN HERD AUDIT)
	if kp != null:
		kp.close()
		for ln in KillPressure.report():
			print(ln)  # (THE KILL PRESSURE: its numbers, the kills' times, the FAIR DEATH AUDIT)
		if lasers != null and is_instance_valid(lasers):
			LogBatch.out("LASER SCREEN: %d rounds at a Laser-class taken by its screen, %d AI picks passed over for a screened one, %d sight-line checks" % [lasers.screen_hits, lasers.screen_skips, lasers.screen_checks])
		var shr: String = swarm.shield_report() if swarm != null else ""
		if shr != "":
			print(shr)  # (THE SHIELDS: SHIELD AUDIT)
	if not _the_end.is_empty() and int(_the_end["stage"]) == 1 and _end_line() != "":
		_duck(false)
	var ha := audit.report()
	if ha != "":
		print(ha)
		print(audit.dry_report())
	var lp := audit.pace_report()
	if lp != "":
		print(lp)
	var fa := FlightNav.flown_report()
	if fa != "":
		print(fa)  # (THE FLIGHT AUDITS, every flown point and every plan: PATH / SLOW / FOLLOW / PLACE / LOOP, scripts/flight_nav.gd)
	if lasers != null and is_instance_valid(lasers):
		var rr: String = lasers.reveal_report()
		if rr != "":
			print(rr)  # (REVEAL ON FIRE: LaserNet's REVEAL AUDIT)
	var lpr: String = LinePosts.report()
	if lpr != "":
		print(lpr)  # (THE LINE POSTS: THE LINE AUDIT)
	if ss != null:
		var alr: String = ss.al_report()
		if alr != "":
			print(alr)  # (THE AL SHELLS: StorySortie.al_report)
	if ss != null and ss.director != null:
		for ln in ss.director.report():
			print(ln)  # (THE WAVE DIRECTOR: DESTROYER CAP, HOLD AUDIT, RELIEF AUDIT)


## A story nobody comes home from ("none_return": FIREFLIES): how a pilot the story didn't get to
## kill on screen died (the flight entry's "fate"; the player's: "player_fate"). "" = as they are.
func fate_of(slot: int) -> String:
	if not bool(data.get("none_return", false)):
		return ""
	if slot == p.slot:
		return String(data.get("player_fate", "KILLED IN ACTION"))
	for f in data["flight"]:
		if int(f["slot"]) == slot:
			return String(f.get("fate", "KILLED IN ACTION"))
	return ""


## Out of the machine with nobody coming ("disabled": "doom"): the BETA are sent for the pod or
## the pilot on foot (the story never leaves them alone out there for ever).
func _doom_out() -> void:
	_doomed = true
	var lr = Game.last_resort
	if lr != null:
		lr.pod_safe = false
	var n := 0
	for k in 7:
		var a := TAU * k / 7.0
		var q := p.pos + Vector3(sin(a), 0, cos(a)) * randf_range(30.0, 55.0)
		var c := swarm.story_bring("tank" if k < 6 else "grappler", q, p.pos - q)
		if not c.is_empty():
			swarm.story_prey(c, p)
			n += 1
	if _log:
		LogBatch.out("STORY %.1f Four out of the machine %.0f s, nobody can reach them: %d BETA sent for them (%s)" % [m.mission_t, _out_t, n, p.phase])


## The follow block for this beat: the story's, with the beat's own "follow" over it (made
## once a beat).
func _fo() -> Dictionary:
	if not is_same(_fo_beat, beat):
		_fo_beat = beat
		_fo_c = data.get("follow", {})
		var bf: Dictionary = beat.get("follow", {})
		if not bf.is_empty() and not _fo_c.is_empty():
			_fo_c = _fo_c.duplicate()
			_fo_c.merge(bf, true)
		if sortie and not _fo_c.is_empty() and not _fo_c.has("far"):
			# A sortie's SL doesn't nag (the Developer, 2026-10-10: "SL needs to have a cooldown on the
			# 'rejoin formation' bark"): FOL_SORTIE_EVERY s between calls at least, none while the pilot
			# is already closing in, and the sharper calls only for a pilot who keeps drifting (back in
			# formation FOL_SORTIE_RESET s: the next lag starts from the first, mild call again).
			_fo_c = _fo_c.duplicate()
			_fo_c["every"] = maxf(float(_fo_c.get("every", 9.0)), FOL_SORTIE_EVERY)
			if not _fo_c.has("closing"):
				_fo_c["closing"] = FOL_CLOSING
			if not _fo_c.has("reset_after"):
				_fo_c["reset_after"] = FOL_SORTIE_RESET
	return _fo_c


## A line from a pool: a string (said every time), or a list: the first not said yet this run
## ("" when they all have been).
func _pick(pool) -> String:
	if not (pool is Array):
		return String(pool)
	for id in pool:
		if not _used.has(String(id)):
			_used[String(id)] = true
			return String(id)
	return ""


## The way back down the waypoint group's columns ("group:<name>" with "column" formations: the mean of
## their back vectors), or ZERO.
func _group_back() -> Vector3:
	var w = beat.get("waypoint", "")
	if not (w is String and String(w).begins_with("group:")) or not groups.has(String(w).substr(6)):
		return Vector3.ZERO
	var back := Vector3.ZERO
	for b in swarm.nest_blobs(int(groups[String(w).substr(6)])):
		back += b.get("column", Vector3.ZERO)
	back.y = 0.0
	return back.normalized() if back.length() > 0.01 else Vector3.ZERO


func ring_standoff_now(dt: float) -> float:
	var w := str(beat.get("waypoint", ""))
	if not w.begins_with("lasers:"):
		return _ring_standoff
	var left := int(lasers.nest_state(int(groups.get(w.substr(7), -1)))[0])
	if left != _ring_left:
		_ring_left = left
		_ring_still = 0.0
		_ring_press = 0.0
	_ring_still += dt
	if _ring_still > RING_PRESS_AFTER:
		_ring_press = minf(_ring_press + RING_PRESS * dt, maxf(_ring_standoff - RING_PRESS_MIN, 0.0))
	return _ring_standoff - _ring_press


## Is the line from a to b under the ground anywhere along it (the far end hidden by a hill)?
func _ground_hides(a: Vector3, b: Vector3) -> bool:
	for i in range(1, 12):
		var q := a.lerp(b, i / 12.0)
		if Terrain.height(q.x, q.z) > q.y + 1.0:
			return true
	return false


func _rush_done() -> void:
	for c in _rush.get("c", []):
		c.erase("rush_on")
		swarm.story_prey(c, null)
		swarm.story_claws(c, false)
		swarm.story_hold_attack(c, 0.0)
		if Swarm.balive(c):
			Swarm.set_bhp(c, minf(float(Swarm.bhp(c)), float(Swarm.KINDS["grappler"]["hp"])))  # (killable again)
	var wm = _rush.get("wm")
	if wm != null and is_instance_valid(wm):
		wm.story_post = Vector3.INF
	_rush = {}


## Who slaved the optics, for the feed's tag ("OPTICS SLAVED - <who>"): a story's own "zoom_who", else
## the flight's lead as the HUD names it (THE CAPTAIN'S WING: CAPT. KURENAI; a sortie: its SL), else the
## lead's slot callsign. (Was a fixed "HOTARU-1": the Developer's round-2 shots, Kurenai's zoom under
## FIREFLIES' callsign.)
func _optics_who() -> String:
	if data.has("zoom_who"):
		return String(data["zoom_who"])
	var c = m.formation.commander() if m.formation != null and m.formation.m != null else null
	if c != null and c != p and "slot" in c and m.hud != null:
		var nm := String(m.hud._pilot_name(int(c.slot))).to_upper()
		if nm != "":
			return nm
	return "LEAD"


# --- the flight lead and the wing ---

func _set_leader(cs: String) -> void:
	if not flight.has(cs):
		return
	var wm: Wingman = flight[cs]
	radio.leader_slot = wm.slot
	lead.pos = Vector3(wm.pos.x, lead.pos.y, wm.pos.z)
	var old := wm.slot_offset
	for other in flight.values():
		if other != wm and other.slot_offset == Vector3.ZERO:
			other.slot_offset = old  # (the old leader's place goes to whoever had theirs)
	wm.slot_offset = Vector3.ZERO


func leader_for(wm: Wingman):
	if rescuers.has(wm):
		return rescue_lead
	if TsfFight.live != null and TsfFight.owns(wm.slot):
		return TsfFight.live.lead_of(wm.slot)  # (THE TSF FIGHT's machines fly behind their own lead: scripts/tsf_fight.gd)
	if ss != null and ss.relief != null and ReliefFlight.owns(wm.slot):
		return ss.relief.lead  # (THE RELIEF FLIGHT: scripts/relief_flight.gd)
	if ss != null and ss.divers != null and OrbitalDivers.owns(wm.slot):
		return ss.divers.lead  # (THE ORBITAL DIVERS: scripts/orbital_divers.gd)
	if ss != null and ss.drift != null and DriftAmbush.owns(wm.slot):
		return ss.drift.lead  # (SHIDEN Flight, BEACHHEAD's drift: scripts/drift_ambush.gd)
	if OpFlights.live != null and OpFlights.owns(wm.slot):
		var ol = OpFlights.live.lead_of(wm.slot)
		if ol != null:
			return ol  # (a game operation's TSF FLIGHT: scripts/op_flights.gd)
	if ss != null and ss.other != null and OtherWing.owns(wm.slot):
		return ss.other.lead  # (THE OTHER FLIGHT flies on its own lead: scripts/other_wing.gd)
	if ss != null and ss.evac != null:
		var el = ss.evac.lead_for(wm)  # (REFUGEE EXTRACTION's second element: Two and Three on a job of their own, Evac._element_tick)
		if el != null:
			return el
	if ss != null and ss.cw_el != null:
		var ce = ss.cw_el.lead_for(wm)  # (THE CAPTAIN'S WING's second element: scripts/captain_element.gd)
		if ce != null:
			return ce
	return flight_lead()


## Who the flight's own AI fly on: the story's lead point, or (a modular sortie, HOST SETTINGS > LEAD: YOU, list item 27) the
## host's machine while they're up in it: the wing forms on them as it does on the player outside a story. Down or out, the
## point again (StorySortie.sl: the acting SL). The story's beats and its route still move the point.
## AN OPEN MAP ("open_map" in the story: ASHFALL, SADO ISLAND) has no route and nobody to lead it: the point stood at the start
## for the whole mission and the wing with it, 2 km behind a pilot fighting alone (a custom mission's test run, 2026-12-22). The
## wing flies on the host's machine there, whichever slot it is; the point follows it (story.gd _move_lead), for while it's down.
func flight_lead():
	if p != null and Net.is_host() and p.alive and p.phase == "mech" and bool(data.get("open_map", false)):
		return p
	if Terrain.interior != null and p != null and Net.is_host() and bool(data.get("open_map", false)):
		return _hive_lead()
	if sortie and p != null and p.slot == PilotGen.LEAD_SLOT and Net.is_host() and Net.host_leads() and p.alive and p.phase == "mech":
		return p
	return lead


func _icpt_on() -> bool:
	if not sortie or ss == null or swarm == null or _lead_mode != "hold" or String(beat.get("pilot", "")) != "fight":
		return false
	if not bool((beat.get("lead", {}) as Dictionary).get("intercept", true)):
		return false
	var sl: Array = ss.sl()
	return sl.size() > 1 and bool(sl[1])  # (an AI squad lead: a human SL leads the flight himself)


## Inside a Hive with the host out of his machine: the wing goes on with the nearest other player still in one (Hive review
## 2026-12-26: it flew off to the story's lead point, which stands on the heightmap far under the rock). Nobody left: the point,
## and Wingman._tunnel_move holds where it is.
func _hive_lead():
	var best = null
	for w in Game.wing:
		if w is RemotePilot and Net.is_human(w.slot) and w.alive and w.phase == "mech" and not w.downed \
				and (best == null or w.pos.distance_squared_to(p.pos) < best.pos.distance_squared_to(p.pos)):
			best = w
	return best if best != null else lead


## Any of a formation's creatures alive (first found: cheap).
static func _blob_live(b: Dictionary) -> bool:
	return b.has("creatures") and Scan.live(Swarm._cur, b)


## A post's machine: our flight's by callsign, the other flight's by its "OTHER:<slot>" key; null for "LEAD" / gone.
func _lp_wm(key: String):
	if key == "LEAD":
		return null
	if key.begins_with("OTHER:"):
		var sl := int(key.trim_prefix("OTHER:"))
		if ss != null and ss.other != null:
			for w in ss.other.pilots:
				if w is Wingman and int(w.slot) == sl:
					return w
		return null
	return flight.get(key, null)


## THE OTHER FLIGHT ON THE LINE (the Developer 2026-10-30, LASERJAGD: "shiden dont face the line and dont do much": through
## the hold it sat on its escort station off our lead, parked, nothing to shoot): its machines take posts too, the same
## LinePosts, a block of their own beside ours (POST_GAP on, on the side of ours the other flight stands), facing the
## line; the same step back from a breach and the same giving-up. Off with ours (_line_posts_off).
func _line_posts_other(line: Dictionary, ours_n: int) -> void:
	if ss == null or ss.other == null:
		return
	var who: Array = []
	for w in ss.other.pilots:
		if w is Wingman and w.alive and w.phase == "mech" and not w.rearming and w.story_post == Vector3.INF:
			who.append(w)
	if who.is_empty():
		return
	var pts: PackedVector2Array = line["pts"]
	var cum: PackedFloat32Array = line["cum"]
	var s0 := float(line["s"])
	var here := Defences._at(pts, cum, s0)
	var ahead := Defences._at(pts, cum, minf(s0 + 10.0, cum[cum.size() - 1]))
	var tg := (ahead - here).normalized()
	var c := Vector2.ZERO
	for w in who:
		c += Vector2(w.pos.x, w.pos.z)
	c /= who.size()
	var side := 1.0 if (c - here).dot(tg) >= 0.0 else -1.0
	var l2 := line.duplicate()
	l2["s"] = s0 + side * LinePosts.POST_GAP * (float(ours_n - 1) * 0.5 + 1.0 + float(who.size() - 1) * 0.5)
	var ps := LinePosts.posts(l2, who.size())
	var tv := Vector2((ps[ps.size() - 1][0] as Vector3).x - (ps[0][0] as Vector3).x, (ps[ps.size() - 1][0] as Vector3).z - (ps[0][0] as Vector3).z).normalized()
	who.sort_custom(func(a, b): return Vector2(a.pos.x, a.pos.z).dot(tv) < Vector2(b.pos.x, b.pos.z).dot(tv))
	for i in ps.size():
		var w = who[i]
		var key := "OTHER:%d" % int(w.slot)
		_lpst["posts"][key] = ps[i]
		if not _lp_off:
			w.story_post = ps[i][0]
			w.story_face = float(ps[i][1])
	LogBatch.out("LINEPOSTS %.1f the other flight on %d posts beside ours (%s of them along the line)" % [m.mission_t, ps.size(), "past the far end" if side > 0.0 else "before the near end"])


func _via_pop() -> void:
	_via.pop_front()
	if not _via_src.is_empty():
		_via_src.pop_front()


## That BETA (beta_nearest) can be seen: a clear line to it from the pilot's head, or from any of the flight's.
func beta_seen(bp: Vector3) -> bool:
	if bp == Vector3.INF:
		return false
	var eyes: Array = []
	if p.alive and p.phase == "mech":
		eyes.append(p.pos + Vector3(0, 16, 0))
	for cs in flight:
		if flight[cs].alive:
			eyes.append((flight[cs].pos as Vector3) + Vector3(0, 16, 0))
	for e in eyes:
		if Wingman.los_exact(e, bp):
			return true
	return false


## The waypoint as it stands: the detour's, else the beat's.
func wp_spec():
	var w = detour.get("waypoint", beat.get("waypoint", "lead"))
	if w is String and (String(w).begins_with("group:") or String(w).begins_with("alive:")):
		return _wp_live(String(w))
	return w


## Is the lead flying to a mission maker's mark (set_op_mark), in place of the mission's own orders?
func _op_led() -> bool:
	return bool(_lead_spec.get("op", false))


## Where that mark is, as text; "": she isn't.
func _op_at() -> String:
	return str(op_mark.get("waypoint", "")) if _op_led() else ""


func _wp_live(w: String):
	if _wpl_in == w and _wpl_t >= 0.0 and m.mission_t - _wpl_t < 0.5 and m.mission_t >= _wpl_t:
		return _wpl_out
	_wpl_t = m.mission_t
	_wpl_in = w
	var g := w.get_slice(":", 1)
	_wpl_out = "alive:" + g
	if not groups.has(g) or _group_alive_n(g) > 0:
		return _wpl_out
	var u = (beat.get("until", {}) as Dictionary).get("cleared", [])
	if u is Array and not (u as Array).is_empty() and u[0] is Array:
		for g2 in u[0]:
			if String(g2) != g and groups.has(String(g2)) and _group_alive_n(String(g2)) > 0:
				_wpl_out = "alive:" + String(g2)
				return _wpl_out
	_wpl_out = "lead"
	return _wpl_out


## A beat's kill count (its "until": {"kills"}, its "tally"): the flights' own kills; a beat with "kills_all": every BETA
## killed on the map, the artillery's and the line's guns' too (the Developer 2026-11-28, the cull: "yes they should count").
## A beat's "fort_kills": n: each Fort-class killed this sortie counts n more ("taking down a fort counts as 100 kills").
func _kills_now() -> int:
	var forts := int(beat.get("fort_kills", 0)) * int(m.fort_kills)
	return (int(m.kills) if bool(beat.get("kills_all", false)) else _flight_kills()) + forts


func _flight_kills() -> int:
	var n := 0
	for sl in Game.stats:
		n += int(Game.stats[sl].get("kills", 0))
	return n


func _group_alive_n(g: String) -> int:
	var n := 0
	for b in swarm.nest_blobs(int(groups[g])):
		n += Scan.alive_n(swarm, b)  # (THE BETA STORE stage 3: the native head count, scripts/area_scan.gd)
	return n


func _wave_front() -> Vector3:
	if front_override != Vector3.INF:
		return front_override
	var q: Vector3 = ss.director.front_point() if sortie and ss != null and ss.director != null else Vector3.INF
	if q == Vector3.INF:
		var rg: Dictionary = data.get("director", {}).get("ring", {})
		q = _pt_static(data, rg.get("rest", rg.get("c", [0.0, 0.0])))
	return Vector3(q.x, Terrain.height(q.x, q.z), q.z)


func _alive_point(g: String) -> Vector3:
	if m.mission_t - _alive_t < 0.5 and _alive_t >= 0.0 and _alive_g == g:
		return _alive_at
	_alive_t = m.mission_t
	var c := Vector3.ZERO
	var n := 0
	var bc := Vector3.ZERO
	var nb := 0
	for b in swarm.nest_blobs(int(groups.get(g, -1))):
		bc += b["pos"]
		nb += 1
		for cr in b["creatures"]:
			if Swarm.balive(cr):
				c += (Swarm.bpos(cr) if Swarm.bdet(cr) else (b["pos"] as Vector3) + Swarm.boff(cr))
				n += 1
	_alive_at = c / n if n > 0 else (bc / nb if nb > 0 else lead.pos)
	_alive_g = g
	return _alive_at


## "lasers:<group>": where that group's nearest living Laser-class are (nearest the lead): the middle
## of the living Laser-class of the herd that one sits in (a nest of several herds is taken one herd
## at a time, not aimed at the empty ground between them). None left: the group's middle.
## REVEAL ON FIRE (LaserNet.reveal_on_fire; also "tracked:<group>", the same point for a beat that isn't the
## hunt itself): only the herds that have given themselves away count, nearest first; none yet: the tracked
## area, the middle of the group's herds that still have living Laser-class (where the satellites have the wave).
## HYSTERESIS (the WAYPOINT AUDIT, the Developer 2026-10-26: "no back-and-forth zig-zagging"): the herd picked stays
## picked while it has living Laser-class (and is revealed) unless another is LHP_SWITCH nearer and LHP_SWITCH_M m
## nearer: two herds at about the same range no longer swap the waypoint between them as the lead's range to each
## changes. _lhp_pick: nest -> the herd's blob (-1: the tracked area).
## WHICH GROUPS ARE THE FLIGHT'S (_lhp_eligible: blob -> true): the group's herds with living Laser-class, less
## THE SPLIT's (the other flight's claimed groups, OtherWing.claimed_list, while it lives and there's another), and with
## THE PACKS ("kd_packs", LASERJAGD (NEW) 2026-10-29) the main wave (more than strike_max) only once no pack's left
## to it: the packs first, then the main wave together.
func _lhp_eligible(ni: int) -> Dictionary:
	var lz := {}
	for cr in swarm.lasers:
		if Swarm.balive(cr) and int(swarm.blobs[Swarm.bblob(cr)].get("nest", -1)) == ni:
			lz[int(Swarm.bblob(cr))] = int(lz.get(int(Swarm.bblob(cr)), 0)) + 1
	var claims: Array = ss.other.claimed_list() if ss != null and ss.other != null else []
	var out := {}
	for bi in lz:
		if not claims.has(bi):
			out[bi] = true
	if out.is_empty():
		for bi in lz:
			out[bi] = true  # (theirs are the last ones left: everyone on them)
	if data.has("kd_packs"):
		var smax := int(data["kd_packs"].get("strike_max", 6))
		var packs := {}
		for bi in out:
			if int(lz[bi]) <= smax:
				packs[bi] = true
		if not packs.is_empty():
			out = packs
	return out


## A modular sortie with the player as the SL (slot 01 theirs, or everyone above them dead): the
## beat's "FOLLOW TAKA-1 - ..." is about them, so the key says so ("YOU LEAD - ..."), and the marker
## is where they're to take the flight (the lead point the AI SL would have flown, the same place).
func _you_lead_tick() -> void:
	if ss == null or m.mission_t - _you_lead_t < 0.25:
		return
	_you_lead_t = m.mission_t
	var key := String(beat.get("key", ""))
	if key == "" or hud.objective_key == "HOLD FIRE" or hud.objective_key == "OPEN FIRE":
		return
	var sl_n := int(ss.sl()[0])
	var me_sl := sl_n == p.slot and p.alive
	var want := key
	if _re_follow == null:
		_re_follow = RegEx.create_from_string("FOLLOW [A-Z0-9]+-1")
		_re_hold = RegEx.create_from_string("HOLD ON [A-Z0-9]+-1")
		_re_lead_n = RegEx.create_from_string("(FOLLOW|HOLD ON|WAIT FOR) ([A-Z0-9]+)-1(?![0-9])")
	if me_sl:
		want = _re_follow.sub(key, "YOU LEAD", true)
		want = _re_hold.sub(want, "YOU LEAD: HOLD HERE", true)
	elif sl_n > 1:
		# (slot 01 empty or down: the acting lead is another slot; the key names who it is, not a
		# "-1" nobody flies: co-op with 01 left empty read FOLLOW HAYATE-1 all sortie)
		want = _re_lead_n.sub(key, "$1 $2-%d" % sl_n, true)
	if hud.objective_key != want and (hud.objective_key == key or hud.objective_key == _you_lead_key):  # (a beat with the same key as the last: the HUD's back to the raw one)
		hud.objective_key = want
		if _log and want != key:
			LogBatch.out("STORY %.1f %s: '%s' -> '%s'" % [m.mission_t, "you lead the flight" if me_sl else "the acting lead is slot %02d" % sl_n, key, want])
	_you_lead_key = want


## The waypoint's marker kind (hud.set_marker; scripts/waypoint_marker.gd), once per beat (and
## lead mode). A beat's own "marker": "spot" | "near" | "route" (+ "marker_r", "marker_label",
## "marker_say") or the story's "markers" block ({"places": {place: {kind, r, label}}, "say":
## {beat id: line}}) wins; else it's inferred: a place some beat waits to be reached at ("near":
## r) or landed on ("flight_down") is a SPOT, a "posted" one a NEAR area; "lead" while the
## flight's flying is a NEAR ring round it (the follow / drift radius); anything else a route point.
## "marker_say": a character designates it on the radio, and it appears as the line goes out.
## "marker_goal": [m up(, x, z)] (a "near" beat): THE GOAL MARK, up inside the area too (Hud.set_goal).
func _marker() -> void:
	var det := detour.hash() if not detour.is_empty() else 0
	if is_same(beat, _mk_beat) and _mk_mode == _lead_mode and _mk_det == det:
		return
	var fresh_beat := not is_same(beat, _mk_beat) and _mk_det == det and detour.is_empty()
	_mk_beat = beat
	_mk_mode = _lead_mode
	_mk_det = det
	var cfg: Dictionary = data.get("markers", {})
	if _mk_places.is_empty():
		for b in beats.values():
			var u: Dictionary = b.get("until", {})
			var bw = b.get("waypoint", "lead")
			if not (bw is String) or _mk_places.has(bw):
				continue
			if u.has("near"):
				_mk_places[bw] = ["spot", float(u["near"])]
			elif u.has("flight_down"):
				_mk_places[bw] = ["spot", float(u.get("r", 30.0))]
			elif u.has("posted"):
				_mk_places[bw] = ["near", float(u["posted"])]
	var w = wp_spec()
	var place: Dictionary = cfg.get("places", {}).get(String(w), {}) if w is String else {}
	var kind := String(detour.get("marker", beat.get("marker", place.get("kind", ""))))
	var r := 0.0
	var unit := false
	if w is String and String(w) == "lead":
		var fo: Dictionary = data.get("follow", {})
		var dr: Dictionary = data.get("drift", {})
		r = float(fo.get("ring_r" if _lead_mode == "ring" else "r", beat.get("drift_r", dr.get("r", 0.0))))
		unit = true
		if kind == "" and r > 0.0 and _lead_mode in ["route", "climb", "flee", "ring", "hold"]:
			kind = "near"
	elif w is String and _mk_places.has(w):
		if kind == "" or kind == String(_mk_places[w][0]):
			kind = String(_mk_places[w][0])
			r = float(_mk_places[w][1])
	r = float(detour.get("marker_r", beat.get("marker_r", place.get("r", r))))
	if kind == "" or (kind != "route" and r <= 0.0):
		kind = "route"
	# The line: an id (said now, ahead of the beat's own cues), or [id, s] (queued: after the
	# beat's opening lines, once the radio's quiet, s seconds in at the earliest).
	var sv = beat.get("marker_say", cfg.get("say", {}).get(String(beat.get("id", "")), ""))
	var say := String(sv[0]) if sv is Array else String(sv)
	if fresh_beat and say != "" and kind != "route" and radio.EVENTS.has(say):
		if sv is Array and String(sv[1]) == "cue":
			hud.designate(say, 12.0)  # (the beat's own cues say it, in their order)
		elif sv is Array:
			hud.designate(say, 20.0)
			_mk_say = say
			_mk_say_t = float(sv[1])
		else:
			hud.designate(say, 12.0)
			_say(say)
	var goal: Array = beat.get("marker_goal", []) if kind == "near" and detour.is_empty() else []
	hud.set_goal(float(goal[0]) if goal.size() > 0 else 0.0, Vector2(float(goal[1]), float(goal[2])) if goal.size() > 2 else Vector2.INF)
	hud.set_marker(kind, r, unit, String(detour.get("marker_label", beat.get("marker_label", place.get("label", "")))))
