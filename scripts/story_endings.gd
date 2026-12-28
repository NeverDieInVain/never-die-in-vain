extends "res://scripts/story_doctrine.gd"
## Part of story.gd, split by layer (tools/split_gd.py; docs/architecture/README.md).
## Layer 11 of 12: protection, last stand, disabled, after death, epilogue and the end
## Holds no behaviour of its own beyond what was moved here verbatim; the finished
## object is story.gd, which extends the top layer.



func _protect(dt: float) -> void:
	var lr = Game.last_resort
	var gi := order.find(String(data.get("guard_from", "")))
	var guard := gi >= 0 and order.find(String(beat.get("id", ""))) >= gi and data.has("protect_until") and _the_end.is_empty() and ending == ""
	if guard:
		_guard(dt, lr)
		return
	var on := data.has("protect_until") and _the_end.is_empty() and ending == ""
	if on != _protecting:
		_protecting = on
		if lr != null:
			lr.story_lock = on
			lr.no_eject = bool(data.get("no_eject", false))
		p.invuln = on or _invuln_arg
		if _log:
			LogBatch.out("STORY %.1f protection %s (beat %s)" % [m.mission_t, "on: the pilot's machine can't be lost out of sequence" if on else "off: mortal from here", beat.get("id", "")])
	# (in the last stand a knock-down is real: the hull holds, the story takes it on to its end)
	p.invuln_downs = on and (beat.has("rescue") or bool(beat.get("stay_down", false)))
	if not on or not p.alive or p.phase != "mech":
		return
	for part in PROTECT_PARTS:
		if _jump_wrecked and part in ["l_jump", "r_jump"]:
			continue  # (torn out: they stay that way)
		if p.parts.has(part):
			p.parts[part] = maxf(float(p.parts[part]), p.part_max(part) * PROTECT_FLOOR)
	if p.jump_lost:
		p.jump_lost = false
	if lr != null:
		lr.doom_t = -1.0
		lr.breach_hold = true
		if not _sd_ok:
			lr.sd_t = -1.0
		else:
			# (the farmhouse, once CP's contact is in: K is his, as in the last stand: "sd_allow")
			lr.sd_allowed = true
			if lr.sd_t > 0.0 and not _sd_armed:
				_sd_arm(lr)
				p.invuln = _invuln_arg  # (the blast has to be able to take him)
	if p.latched >= 3:
		swarm.shake_off(p.slot, p.latched - 1)
	if p.downed and bool(beat.get("stay_down", false)):
		_prot_down_t = 0.0  # (down for good: the hull held till the scripted end)
	elif p.downed:
		_prot_down_t += dt
		if _prot_down_t >= PROTECT_UP:
			_prot_down_t = 0.0
			p.downed = false
			p.roll = 0.0
			p.pitch = 0.0
			if lr != null:
				lr.breach = -1.0
			_fol_n = maxi((data.get("follow", {}).get("say", []) as Array).size(), _fol_n)  # (left behind: the override, not the calls)
			if _log:
				LogBatch.out("STORY %.1f (protected) the machine is back on its feet, %.0f m from the flight" % [m.mission_t, _flat(p.pos, lead.pos)])
	else:
		_prot_down_t = 0.0


func _guard(_dt: float, lr) -> void:
	if not _guarding:
		_guarding = true
		_protecting = false
		p.invuln = _invuln_arg
		p.invuln_downs = false
		p.no_death = not _sd_armed  # (a countdown already running from the farm: the blast still takes him)
		_sd_ok = true
		if lr != null:
			lr.story_lock = true
			lr.breach_hold = false
			lr.no_eject = bool(data.get("no_eject", false))
			lr.sd_allowed = true  # (his own way out: K, armed, the countdown; never the eject)
		if _log:
			LogBatch.out("STORY %.1f the last stand's guard: everything real but death (beat %s)" % [m.mission_t, beat.get("id", "")])
	if lr != null:
		lr.story_lock = true
		lr.doom_t = -1.0
		if lr.sd_t > 0.0 and not _sd_armed:
			_sd_arm(lr)
		if p.downed and lr._breaching and float(lr.breach) < GUARD_HULL:
			lr.breach = GUARD_HULL
	var gone := true
	for cs in data.get("guard_while", []):
		if flight.has(String(cs)) and flight[String(cs)].alive:
			gone = false
	if _test_sd != "" and not _sd_armed and lr != null and lr.sd_allowed:
		# (tests: --story-sd=<s into the guard> or --story-sd=dead (once the others are gone): K, K)
		_test_sd_t += _dt
		if (_test_sd == "dead" and gone) or (_test_sd.is_valid_float() and _test_sd_t >= float(_test_sd)):
			lr.press_sd()
			lr.press_sd()
	if gone and p.alive and p.downed and p.phase == "mech" and not _sd_armed and not _end_cued():
		if _log:
			LogBatch.out("STORY %.1f the others are dead and Four is down: the end now" % m.mission_t)
		_start_end()


## The end is on a beat's own clock: it has a "the_end" cue still to come (FIREFLIES' down_b: "They're all
## dead!" at dead:S5+2, the end at +6), or he's just gone down in a beat whose "rescue" beat is about to take
## over (_rescue, later this frame). The guard's "at once" waits for it, so his last line isn't dropped
## (2026-10-20 audit: in every mortal run the jump wreck or the tide put him down as Kurosawa died, the end
## began that frame, st_me_alone was dropped and her last line cut). The guard still holds the hull.
func _end_cued() -> bool:
	if String(beat.get("rescue", "")) != "" and not _downed_seen and not (tough and not _story_down):
		return true
	var cues: Array = beat.get("cues", [])
	for i in range(_cue_i, cues.size()):
		if cues[i] is Array and (cues[i] as Array).size() > 1 and String(cues[i][1]) in ["the_end", "final_surge"]:
			return true
	return false


func _sd_arm(lr) -> void:
	_sd_armed = true
	p.no_death = false
	_sd_alive = []
	for cs in data.get("guard_while", []):
		if flight.has(String(cs)) and flight[String(cs)].alive:
			_sd_alive.append(String(cs))
	var line := "st_me_sd_alone"
	if _sd_alive.size() >= 2:
		line = "st_me_sd_both"
	elif _sd_alive.has("S2"):
		line = "st_me_sd_kaede"
	elif _sd_alive.has("S5"):
		line = "st_me_sd_rin"
	_queue.clear()
	radio.purge()
	if not radio.current.is_empty():
		radio._end()
	if radio.me_only.get("_on", false):
		# (armed in the scripted end, under the hatch: his own words still get out)
		for id in [line, "st_me_sd_last", "me_sd"]:
			radio.me_only[id] = true
	radio.step_on(line)
	var d := 1.6
	for cs in _sd_alive:
		var cs_l := String(cs)
		get_tree().create_timer(d, false).timeout.connect(func(): radio.step_on("st_%s_sd_no" % cs_l.to_lower()))
		d += 1.3
	if not _sd_alive.is_empty():
		# (alone, his arming line is the last word: it runs to the blast)
		get_tree().create_timer(maxf(LastResort.SD_COUNT - 1.7, 0.5), false).timeout.connect(func(): radio.step_on("st_me_sd_last"))
	if _log:
		LogBatch.out("STORY %.1f SELF-DESTRUCT armed in the last stand (%s alive): %s" % [m.mission_t, ", ".join(_sd_alive) if not _sd_alive.is_empty() else "nobody", line])


## After the blast: whoever was still alive grieves him, then the surge takes them too.
func _sd_after() -> void:
	var d := 1.0
	for cs in _sd_alive:
		if not flight.has(cs) or not flight[cs].alive:
			continue
		var cs_g := String(cs)
		get_tree().create_timer(d, false).timeout.connect(func(): radio.step_on("grief_%s_sd" % cs_g))
		d += 1.5
	d = 1.5  # (the surge: all of them before the epilogue's funeral)
	var k := 0
	for cs in _sd_alive:
		if not flight.has(cs) or not flight[cs].alive:
			continue
		var c2 := String(cs)
		var how := "breach" if c2 == "S2" else "grappler"
		get_tree().create_timer(d + 2.5 + k * 3.0, false).timeout.connect(func():
			if how == "breach":
				_kill(c2, "breach", 3.0, ["st_s2_breach", 0.82])
			else:
				_kill(c2, "grappler", "st_s5_rage_end"))
		k += 1
	if _log:
		LogBatch.out("STORY %.1f the self-destruct's blast: %d of the flight left for the surge" % [m.mission_t, k])


func _disabled(dt: float) -> void:
	var dd: Dictionary = data.get("disabled", {})
	if dd.is_empty() or ending != "" or _protecting:
		return
	var st := ""
	if p.phase != "mech":
		st = "out"
	elif p.jump_lost:
		st = "jump"
	elif p.downed:
		st = "down"
	if st == "" or beat.get("story_radio", false):
		if _cover:
			# Back on its feet (a test pilot's --tough), or the last
			# stand has it now: the flight goes back to its own orders.
			_cover = false
			_dis = ""
			if _log:
				LogBatch.out("STORY %.1f Four %s: the cover ends" % [m.mission_t, "back up" if st == "" else "at the farm"])
		return
	var who := _leader_cs()
	if st != _dis:
		if _log:
			LogBatch.out("STORY %.1f Four disabled: %s (beat %s; %s leads; the wing covers)" % [m.mission_t, st, beat.get("id", ""), who])
		_dis = st
		_dis_t = 0.0
		if slave:
			_slave_off(data.get("follow", {}).get("slave", {}), "Four disabled")
		if not _cover:
			_cover = true
			_queue.clear()  # (the chatter of the moment goes: this is the moment)
			_say_once("%s:down" % who, String(dd.get("down", {}).get(who, "")), true)
			_say_once("S2:down", String(dd.get("rookie", "")), false)
	_dis_t += dt
	if st in ["down", "jump"] and _dis_t >= (0.8 if st == "jump" else float(dd.get("eject_after", 5.0))):
		_say_once("%s:eject" % who, String(dd.get("eject", {}).get(who, "")), true)
	if st == "out" and dd.has("doom_after"):
		# Nobody comes (FIREFLIES): the lead tries ("fail": said within 160 m, she can't get
		# through), and after doom_after s out there the BETA are sent for them. Never a pickup.
		_out_t += dt
		var fw = flight.get(who)
		if fw != null and fw.alive:
			var fd := _flat(fw.pos, p.pos)
			if fd < 400.0 and (p.grounded or p.phase == "foot"):
				var side := Vector3(fw.pos.x - p.pos.x, 0, fw.pos.z - p.pos.z)
				side = side.normalized() if side.length() > 1.0 else Vector3.FORWARD
				var spot := p.pos + side * 70.0  # (she gets this close, and no closer)
				fw.story_post = Vector3(spot.x, Terrain.height(spot.x, spot.z), spot.z)
				fw.story_face = atan2(side.x, side.z)
			if fd < 160.0 or _out_t > float(dd["doom_after"]):
				_say_once("%s:fail" % who, String(dd.get("fail", {}).get(who, "")), true)
		if not _doomed and _out_t >= float(dd["doom_after"]):
			_doom_out()
		return
	if st == "out":
		var lr = Game.last_resort
		var wm = flight.get(who)
		if wm == null or not wm.alive:
			return  # (nobody left to come for them: the BETA, or the rescue's ending)
		var d := _flat(wm.pos, p.pos)
		if _log and fmod(m.mission_t, 5.0) < dt:
			LogBatch.out("STORY %.1f pickup: %s %.0f m from Four (%s, %s; agl %.0f)" % [m.mission_t, who, d, p.phase, "down" if p.grounded else "in the air", wm.agl])
		if d < 400.0 and (p.grounded or p.phase == "foot"):
			# In close: she goes right to it (her post: beside the pod, facing it), the rest ring them.
			var side := Vector3(wm.pos.x - p.pos.x, 0, wm.pos.z - p.pos.z)
			side = side.normalized() if side.length() > 1.0 else Vector3.FORWARD
			var at := p.pos + side * 14.0
			wm.story_post = Vector3(at.x, Terrain.height(at.x, at.z), at.z)
			wm.story_face = atan2(side.x, side.z)
		if d < 160.0:
			_say_once("%s:pick" % who, String(dd.get("pick", {}).get(who, "")), true)
			if lr != null:
				lr.pod_safe = true  # (she's over the pod: nothing gets in now)
		var grounded: bool = p.phase == "foot" or p.grounded
		_pick_t = _pick_t + dt if d < float(dd.get("pick_r", 45.0)) and grounded else 0.0
		if _pick_t >= float(dd.get("pick_s", 2.5)):
			if _log:
				LogBatch.out("STORY %.1f Four picked up by %s: ending R" % [m.mission_t, who])
			hud.objective = "RECOVERED"
			hud.objective_key = "PICKED UP BY %s" % String(hud.names.get(wm.slot, ["", who])[1])
			ending = "R"
			_end_t = float(dd.get("end_s", 7.0))


func _leader_cs() -> String:
	for cs in slots:
		if int(slots[cs]) == int(radio.leader_slot) and flight[cs].alive:
			return String(cs)
	for cs in ["S1", "S5", "S2"]:
		if flight.has(cs) and flight[cs].alive:
			return cs
	return "S1"


func _say_once(key: String, id: String, urgent: bool) -> void:
	if id == "" or _dis_said.has(key):
		return
	_dis_said[key] = true
	if radio.EVENTS.has(id) and radio.speaker_ok(String(radio.EVENTS[id][0])):
		_say(id, urgent)


## R on the SIGNAL LOST screen is held while the epilogue (and the funeral) are still to come.
func _input(e: InputEvent) -> void:
	if hud != null and hud.hold_return and hud.results.is_empty() and e.is_action_pressed("restart"):
		get_viewport().set_input_as_handled()


## The debrief comes up. Swallowed in a breach (HatchCam), the screen stays black under it: the
## cockpit is never seen again (the memorial, the funeral and the debrief are drawn over the black).
func _debrief_now() -> void:
	if HatchCam.inst != null and is_instance_valid(HatchCam.inst) and not HatchCam.inst.swallowing():
		HatchCam.inst.reset()
	m._results_t = 0.01


func _end_tick(dt: float) -> void:
	if _the_end.is_empty() or not p.alive:
		return
	var lr = Game.last_resort
	if lr != null and int(_the_end["stage"]) < 2:
		if lr.sd_t > 0.0 and not _sd_armed:
			_sd_arm(lr)  # (K in the end: the countdown runs, the hull holds till the blast)
		if _sd_armed:
			lr.breach = maxf(float(lr.breach), 1.0)
			return
	_the_end["t"] = float(_the_end["t"]) + dt
	var t := float(_the_end["t"])
	if int(_the_end["stage"]) < 2 and p.latched < 2:
		swarm.test_latch(p, 2)  # (they stay all over it)
	match int(_the_end["stage"]):
		1:
			var len := maxf(_end_len(), 1.0)
			var t0: float = radio.started.get(_end_line(), -1.0) if _end_line() != "" else -1.0
			var on_air: bool = t0 >= float(_the_end["reg"])
			# (not on the air within 1.5 s: run on the clock regardless, it's never held up; no words: the clock)
			var into := (radio.t - t0) if on_air else (t if _end_line() == "" else maxf(t - 1.5, 0.0))
			if lr != null:
				lr.breach = maxf(END_HULL * (1.0 - into / len), 0.05)
			if into >= len + 0.15:
				_the_end["stage"] = 2
				if _end_line() != "":
					_duck(false)
				BreachScene.blog("story end: words out, the hatch goes")
				if lr != null:
					lr._breached()  # (the hatch goes: the drag, the bite; the hull stays "held" so nothing else ends it first)
				if _log:
					LogBatch.out("STORY %.1f THE END: the words are out%s; the hatch goes" % [m.mission_t, "" if on_air else " (never went out: on the clock)"])
		2:
			# (still nothing else can end it: no_death lifts only for the bite itself, LastResort's kill)
			if lr != null and lr._death_t >= 0.0 and lr._death_t <= 0.3:
				p.no_death = false
			if t > END_MAX and lr != null and lr._death_t < 0.0:
				LogBatch.out("STORY %.1f THE END: the breach stalled: forced" % m.mission_t)
				lr._breached()
				_the_end["t"] = -1.0e9
