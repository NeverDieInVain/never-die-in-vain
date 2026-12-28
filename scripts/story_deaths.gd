extends "res://scripts/story_rescue.gd"
## Part of story.gd, split by layer (tools/split_gd.py; docs/architecture/README.md).
## Layer 9 of 12: scripted deaths and kills: gallop, blind, blow, mop, shred, laser kills, jump wrecks, depot blast
## Holds no behaviour of its own beyond what was moved here verbatim; the finished
## object is story.gd, which extends the top layer.



## The depot has gone up (Depot._main_blast), behind the flight as it pulls out: anyone still within
## kill_r goes with it (whatever they're in); further out, the shockwave rocks the cockpit.
## far: the pilot was already dead.
func depot_blast(at: Vector3, kill_r: float, _shock_r: float, far: bool) -> void:
	if far or not p.alive:
		return
	var d := _flat(p.pos, at)
	m.cockpit.jolt(clampf(2.0 - d / 1500.0, 0.3, 2.0))
	m.audio.static_burst()
	if d < kill_r and _protecting:
		# (the story isn't done with him: thrown about and scorched, still flying)
		hud.white = 1.0
		m.cockpit.flash = 1.0
		p.take_damage("back", 60.0, "DEPOT DETONATION")
		p.vel += Vector3(p.pos.x - at.x, 0, p.pos.z - at.z).normalized() * 25.0 + Vector3(0, 12.0, 0)
		if _log:
			LogBatch.out("STORY %.1f the depot goes up %.0f m from Four: a hard knock (protected)" % [m.mission_t, d])
	elif d < kill_r:
		hud.white = 1.0
		m.cockpit.flash = 1.0
		if _log:
			LogBatch.out("STORY %.1f the depot takes Four with it (%.0f m from it, %s)" % [m.mission_t, d, p.phase])
		radio.cut("ME")
		p.invuln = false
		p.kill("DEPOT DETONATION")
	elif _log:
		LogBatch.out("STORY %.1f the depot goes up %.0f m behind Four" % [m.mission_t, d])


func _stray_tick(dt: float) -> void:
	var sr: Dictionary = beat.get("stray", {})
	if _stray_t >= 0.0:
		_stray_t += dt
		if p.latched > 0 or _stray_t >= STRAY_T:
			if _log:
				LogBatch.out("STORY %.1f stray: the Tank-class on him (%d latched, %.1f s after they came)" % [m.mission_t, p.latched, _stray_t])
			_stray_t = -1.0
			stray_wrecked = true
			_jump_wreck(String(_stray_lines[0]), String(_stray_lines[1]), true)
		return
	if sr.is_empty() or _jump_wrecked or not p.alive or p.phase != "mech" or p.jump_lost:
		_stray_out = 0.0
		return
	var who = flight.get(String(sr.get("from", "")))
	if who == null or not who.alive or who.phase != "mech":
		_stray_out = 0.0
		return
	_stray_out = _stray_out + dt if _flat(p.pos, who.pos) > float(sr.get("r", 350.0)) else 0.0
	if _stray_out < float(sr.get("after", 3.0)):
		return
	# (the beat's nag warns first: its line out in this beat before the Tank-class come, up to 8 s more for it;
	# a full run's 'Get back in the perimeter!' waited 5.8 s behind the fire order and went out after they were
	# sent, 2026-10-20 audit)
	var warn := String(beat.get("nag", {}).get("say", ""))
	if warn != "" and float(radio.started.get(warn, -INF)) < _beat_radio_t and _stray_out < float(sr.get("after", 3.0)) + 8.0:
		return
	_stray_out = 0.0
	_stray_lines = [String(sr.get("me", "")), String(sr.get("line", ""))]
	_stray_t = 0.0
	var fw := p.flat_forward()
	var rt := Vector3(-fw.z, 0, fw.x)
	for i in STRAY_N:
		var at := p.pos + fw * STRAY_AT + rt * (float(i) - 1.0) * 9.0
		at.y = Terrain.height(at.x, at.z)
		var c := swarm.story_bring("tank", at, p.pos - at)
		if not c.is_empty():
			swarm.story_prey(c, p)
	if _log:
		LogBatch.out("STORY %.1f stray: Four %.0f m from %s: %d Tank-class sent at him from %.0f m ahead" % [m.mission_t, _flat(p.pos, who.pos), who.callsign, STRAY_N, STRAY_AT])


func _jump_wreck(me_line: String, lead_line: String, brought := false) -> void:
	if _jump_wrecked or not p.alive or p.phase != "mech" or p.jump_lost:
		return
	_jump_wrecked = true
	if not brought:
		var behind := p.pos + Basis(Vector3.UP, p.yaw) * Vector3(0, 0, 12.0)
		var c := swarm.story_bring("tank", behind, p.pos - behind)
		if not c.is_empty():
			swarm.story_prey(c, p)
	var n: int = p.latched
	if n < 2 and swarm.has_method("test_latch"):
		n += int(swarm.test_latch(p, 2 - n))  # (the stray's are on him already, or brought on now)
	m.audio.thump(1.0)
	Game.sfx.play("g_swipe_hit", 2.0, 0.05)  # (the jump units torn off: steel ripping)
	if Game.last_resort != null:
		Game.last_resort.hull_sound("metal_twist", 6.0)
	var keep := "l_jump" if randf() < 0.5 else "r_jump"
	p.break_part("r_jump" if keep == "l_jump" else "l_jump")
	p.parts[keep] = p.part_max(keep) * 0.12
	p.propellant = minf(p.propellant, 2.0)
	if p.hover:
		p.set_hover(false)
	# Her answer goes on the radio's own queue right behind his line, not the story queue (that waits for a quiet
	# radio: the Developer 2026-10-17, report #6, her "your jump units—!" came ~11 s late, the clinger and rescue
	# barks, "Thanks, Four. I'm back in it.", taking the air first). The pair are critical for the moment, and
	# the flight's clinger / rescue calls ("I'm down!", "they're on me", "thanks") yield to them (Radio.yield_to):
	# they wait their turn behind instead of cutting his line off; CP or an order on the air keeps its
	# protection (his line waits, hers behind it).
	if me_line != "":
		# (the story's own line is Four's answer to the wreck: the generic "my jump units are gone!" (me_jumplost) the
		# loss itself raises would cut it, and then her line, off a second after they began; playtest #6)
		radio.alias["me_jumplost"] = []
		_base_alias["me_jumplost"] = []
	for id in [me_line, lead_line]:
		if id != "":
			radio.critical[id] = true
			radio.yield_to[id] = true
	if me_line != "":
		_say(me_line, true)
	if lead_line != "":
		_say(lead_line, false)
		# (his first, hers straight after, however the air was when they went in)
		var qi := -1
		var li := -1
		for i in radio.queue.size():
			if String(radio.queue[i][0]) == me_line:
				qi = i
			elif String(radio.queue[i][0]) == lead_line:
				li = i
		if qi > li and li >= 0:
			var ln: Array = radio.queue[li]
			radio.queue.remove_at(li)
			radio.queue.insert(qi, ln)
	if _log:
		LogBatch.out("STORY %.1f jump_wreck: a Tank-class on Four's back (%d latched), the jump units torn out (%s left at 12%%), propellant %.0f" % [m.mission_t, n, keep, p.propellant])


## The swarm blobs (formations) of a story group (its nest number, `groups`).
## The cue laser_salvo: staggered shots from the living Laser-class, each ending in the chaff on its way to cs.
func _laser_salvo(n: int, gap: float, cs: String) -> void:
	if not flight.has(cs) or lasers.sites.is_empty():
		return
	for i in n:
		get_tree().create_timer(gap * i).timeout.connect(func():
			if lasers.sites.is_empty() or not is_instance_valid(flight[cs]):
				return
			var site: Vector3 = lasers.sites[randi() % lasers.sites.size()]
			var to: Vector3 = flight[cs].pos + Vector3(randf_range(-70.0, 70.0), 5.0 + randf_range(-25.0, 35.0), randf_range(-70.0, 70.0))
			var hit: Dictionary = Game.chaff.entry(site, to) if Game.chaff != null else {}
			var end: Vector3 = hit["at"] if hit.has("at") else site.lerp(to, 0.94)
			lasers.refract_fx(site, end)
			Net.send_fx("refract", site, end))


## The cue laser_wing: a beam that clips cs on its way past: the part burns off, she flies on.
func _laser_wing(cs: String, part: String) -> void:
	var w = flight.get(cs)
	var i := lasers.nearest_site(w.pos) if w != null else -1
	if i < 0 or not w.alive:
		return
	var site: Vector3 = lasers.eye_at(i)
	var side := -1.0 if part.begins_with("l_") else 1.0
	var off: Vector3 = Basis(Vector3.UP, w.yaw) * Vector3(side * 6.0, 9.0, 0.0)
	lasers.beam(site, w.pos + off + w.vel * LaserNet.BEAM_TIME, w, false)
	Net.send_fx("beam", site, w.pos + off)
	var ref: WeakRef = weakref(w)  # (not the node: the mission left inside the beam's time, "Lambda capture at index 0 was freed", list item 76)
	get_tree().create_timer(LaserNet.BEAM_TIME).timeout.connect(func():
		var w2 = ref.get_ref()
		if w2 != null and w2.alive:
			if w2.parts.has(part) and float(w2.parts[part]) > 0.0:
				w2.parts[part] = 0.0  # (past a protected pilot's floor: the story took it)
				w2._part_lost(part)
			w2.story_hurt = true  # (the torn shoulder smokes from now on)
			w2.model.impact(1.0, Vector3.UP)
			LogBatch.out("STORY laser_wing %s: %s now %s" % [cs, part, str(w2.parts.get(part))]))


func _rush_start(cs: String, n: int, dist: float, line: String, timeout: float) -> void:
	if not flight.has(cs) or not flight[cs].alive or (Net.online() and Net.is_human(flight[cs].slot)):
		return
	var wm: Wingman = flight[cs]
	var cam: Camera3D = m.get_viewport().get_camera_3d()
	var others: Array = [p.pos]
	for o in flight.values():
		if o != wm and o.alive:
			others.append(o.pos)
	var base := Vector3(wm.pos.x - p.pos.x, 0, wm.pos.z - p.pos.z)
	var a0 := atan2(base.x, base.z) if base.length() > 1.0 else wm.yaw
	var best := Vector3.INF
	var best_s := -INF
	for k in 16:
		var a := a0 + TAU * k / 16.0 * (1.0 if k % 2 == 0 else -1.0) * 0.5  # (fanning out from straight on past them)
		var dir := Vector3(sin(a), 0, cos(a))
		var at := wm.pos + dir * dist
		at.y = Terrain.height(at.x, at.z)
		var score := 0.0
		var nearest_other := INF
		for o in others:
			nearest_other = minf(nearest_other, _flat(o, at))
		if nearest_other < dist + 35.0:
			score -= 5.0  # (someone else nearer: they go for him anyway (story_prey), but it reads better this way)
		var seen: bool = cam != null and cam.is_position_in_frustum(at + Vector3(0, 8, 0) - Game.origin)
		if seen and not _ground_hides(cam.global_position + Game.origin, at + Vector3(0, 8, 0)):
			score -= 50.0
		score -= absf(angle_difference(a, a0)) * 0.1  # (behind them from the player: in the end the player sees them come)
		if score > best_s:
			best_s = score
			best = at
	var side := Vector3(best.x - wm.pos.x, 0, best.z - wm.pos.z).normalized()
	var across := Vector3(-side.z, 0, side.x)
	var crs: Array = []
	for i in n:
		var at := best + across * (float(i) - (n - 1) * 0.5) * 16.0 + side * randf_range(0.0, 20.0)
		var c := swarm.story_bring("grappler", at, wm.pos - at, crs.map(func(o): return int(o["id"])))  # (three of them: never the same one again)
		if c.is_empty():
			break
		Swarm.set_bhp(c, float(Swarm.bhp(c)) * 40.0)
		swarm.story_prey(c, wm)  # (him, whoever's nearer)
		swarm.story_claws(c, true)  # (its claws whole, and nobody's fire takes them off on the way in: the blow is seen)
		swarm.story_hold_attack(c, timeout + 6.0)  # (no swing of its own on him: the blow is the story's, _blow_start)
		c["rush_on"] = wm  # (the rest of the flight leave them to him: Wingman._pick_target; a thinner field put every gun on them)
		crs.append(c)
	if crs.is_empty():
		_kill(cs, "grappler", line)  # (no Grappler-class awake to bring: the old claw)
		return
	# "One more!": out of the ring toward them, guns up.
	var meet := wm.pos + side * 28.0
	wm.story_post = Vector3(meet.x, Terrain.height(meet.x, meet.z), meet.z)
	wm.story_face = atan2(-side.x, -side.z)
	wm.hold_fire = false
	_rush = {"wm": wm, "cs": cs, "c": crs, "t": 0.0, "line": line, "timeout": timeout}
	if _log:
		LogBatch.out("STORY %.1f rush: %d Grappler-class brought %.0f m out on %s (score %.0f: %s), %.0f m from the player" % [m.mission_t, crs.size(), dist, cs, best_s,
			"unseen" if best_s > -50.0 else "in view", _flat(best, p.pos)])


func _rush_tick(dt: float) -> void:
	if _rush.is_empty():
		return
	var wm: Wingman = _rush["wm"]
	_rush["t"] = float(_rush["t"]) + dt
	if not wm.alive or wm._end_t >= 0.0:
		_rush_done()
		return
	var hit := {}
	for c in _rush["c"]:
		if Swarm.balive(c) and _flat(Swarm.bpos(c), wm.pos) < RUSH_REACH:
			hit = c
			break
	if _log and floori(float(_rush["t"])) != floori(float(_rush["t"]) - dt):
		var s := ""
		for c in _rush["c"]:
			s += "  #%d %.0f m%s%s%s" % [int(c["id"]), _flat(Swarm.bpos(c), wm.pos), "" if Swarm.balive(c) else " DEAD", " swinging" if c.has("swing") else "", " down" if Swarm.bfx(c, Swarm.X_DN, "dn") else ""]
		LogBatch.out("STORY %.1f rush: +%.0f s on %s (%s, agl %.0f, %.0f m/s):%s" % [m.mission_t, float(_rush["t"]), wm.callsign, "downed" if wm.downed else "up", wm.agl,
			Vector2(wm.vel.x, wm.vel.z).length(), s])
	if hit.is_empty() and float(_rush["t"]) < float(_rush["timeout"]):
		return
	var cs := String(_rush["cs"])
	var line := String(_rush["line"])
	if hit.is_empty():
		if _log:
			LogBatch.out("STORY %.1f rush: no contact in %.0f s: the claw" % [m.mission_t, float(_rush["t"])])
		_rush_done()
		_kill(cs, "grappler", line)
		return
	if _log:
		LogBatch.out("STORY %.1f rush: contact on %s %.1f s after they were brought, %.0f m from the player: #%d (claws lost %d)" % [m.mission_t, cs, float(_rush["t"]),
			_flat(wm.pos, p.pos), int(hit["id"]), Swarm.bcl(hit)])
	var others: Array = (_rush["c"] as Array).filter(func(o): return o != hit)
	_rush_done()
	var hold := _blow_start(wm, hit, line, "rush")
	for o in others:
		if Swarm.balive(o):
			swarm.story_hold_attack(o, hold + 2.0)  # (the others don't get a blow in on him first)


func _deaths_react() -> void:
	if radio == null or radio.react_dead.is_empty():
		return
	for cs in flight:
		var wm = flight[cs]
		if wm.alive or _react_done.has(cs):
			continue
		_react_done[cs] = true
		var first: Array = []
		var early: Array = []
		for c in beat.get("cues", []):
			if not (c is Array) or c.size() < 3 or not (c[0] is String) or not String(c[0]).begins_with("dead:%s+" % cs):
				continue
			if not (String(c[1]) in ["say", "urgent", "over", "urgent_once", "say_once"]):
				continue
			var dt_c := float(String(c[0]).get_slice("+", 1))
			var id := String(c[2])
			if not radio.EVENTS.has(id):
				continue
			var sp := String(radio.EVENTS[id][0])
			if sp == cs or not sp.begins_with("S"):
				continue
			if dt_c <= 2.0 and not first.has(sp):
				first.append(sp)
			if dt_c <= 5.0 and not early.has(sp):
				early.append(sp)
		# Their own reaction still to come, chained on after those ("after:<line>+s" off a "dead:" line, and so on:
		# Tachibana's st_s1_broken after Morishita's scream for Ogata): never a generic scream from them too, before
		# it (the Developer 2026-10-18, report #1: "two reactions to Ogata's death one after another, one calm one
		# panicked").
		for sp in _chained_voices(cs, DEATH_CHAIN_S):
			if sp != cs and not early.has(sp):
				early.append(sp)
		radio.death_burst(cs, first, early)
		if _log:
			LogBatch.out("STORY %.1f %s gone: authored voices in the first 2 s %s, in 5 s %s" % [m.mission_t, cs, str(first), str(early)])


func _chained_voices(cs: String, within: float) -> Array:
	var at := {}  # line id -> s after the death (at least)
	var cues: Array = beat.get("cues", [])
	for c in cues:
		if c is Array and c.size() > 2 and c[0] is String and String(c[0]).begins_with("dead:%s+" % cs) and c[2] is String:
			at[String(c[2])] = float(String(c[0]).get_slice("+", 1))
	var grew := true
	while grew:
		grew = false
		for c in cues:
			if not (c is Array) or c.size() < 3 or not (c[0] is String) or not (c[2] is String) or not String(c[0]).begins_with("after:"):
				continue
			var q := String(c[0]).substr(6)
			var src := q.get_slice("+", 0)
			if not at.has(src) or at.has(String(c[2])):
				continue
			var t := float(at[src]) + float(q.get_slice("+", 1))
			if t <= within:
				at[String(c[2])] = t
				grew = true
	var out := []
	for id in at:
		if radio.EVENTS.has(id):
			var sp := String(radio.EVENTS[id][0])
			if sp.begins_with("S") and not out.has(sp):
				out.append(sp)
	return out


func _kill(cs: String, how: String, line, extra: Array = []) -> void:
	if not flight.has(cs):
		return
	var wm: Wingman = flight[cs]
	if not wm.alive or (Net.online() and Net.is_human(wm.slot)):
		return
	wm.down_fatal = true  # (killed by the story: the flight reacts to a death, never to a pilot who might get up)
	wm.story_tough = false  # (its scripted end: nothing gets it back up now)
	wm.set_meta("story_kill", how)  # (THE FAIR DEATH AUDIT: the story's own scripted death, judged apart)
	match how:
		"gallop":
			# A Destroyer-class at full gallop, out of one side (in the player's view: they see it
			# come), slams straight through: `line` (a scream) is cut off dead by the impact
			# (_gallop_check). No Destroyer awake to bring: a Grappler-class's claw instead.
			if not _gallop.is_empty() or wm._end_t >= 0.0:
				return
			if not _gallop_pre.is_empty():
				# Brought early (_gallop_bring): it's already out there charging in. Close enough to be on
				# her within the gallop's 6 s: flat out the rest of the way. Too far (it was held up, or the
				# cue came early): no rushed Destroyer, the claw.
				var pc: Dictionary = _gallop_pre["c"]
				var pd := _flat(Swarm.bpos(pc), wm.pos)
				if Swarm.balive(pc) and _gallop_pre["wm"] == wm and pd < GALLOP_REACH:
					_gallop_pre = {}
					# (not the swarm's to finish: knocked down out there, she'd be breached on the spot (no
					# story_tough) and the Destroyer would come for nobody; it runs her over where she lies)
					wm.down_fatal = false
					wm.story_tough = true
					wm.story_alt = 0.0
					if wm.berserk:
						wm.berserk = false
						wm.story_post = Vector3(wm.pos.x, wm.pos.y, wm.pos.z)
						wm.hold_fire = false
					Game.sfx.play("trample", 2.0, 0.05, Swarm.bpos(pc).distance_to(p.pos))
					if String(line) != "":
						_say(String(line), true)
					_gallop = {"wm": wm, "c": pc, "t": 0.0, "n": 1, "line": String(line), "pre": true}
					if _log:
						LogBatch.out("STORY %.1f gallop: the early Destroyer-class #%d %.0f m off %s, flat out the rest of the way; %.0f m from the player" % [m.mission_t,
							int(pc["id"]), pd, cs, _flat(Swarm.bpos(pc), p.pos)])
					return
				if _log:
					LogBatch.out("STORY %.1f gallop: the early Destroyer-class %s (%.0f m off %s): the claw instead" % [m.mission_t, "too far out" if Swarm.balive(pc) else "dead", pd, cs])
				_gallop_pre_release()
				_kill(cs, "grappler", line)
				return
			var fwd := Vector3(wm.pos.x - p.pos.x, 0, wm.pos.z - p.pos.z)
			fwd = fwd.normalized() if fwd.length() > 1.0 else Basis(Vector3.UP, wm.yaw) * Vector3(0, 0, -1)
			var side := Vector3(-fwd.z, 0, fwd.x) * (1.0 if randf() < 0.5 else -1.0)
			var at := wm.pos + (fwd * 0.55 + side * 0.85).normalized() * 95.0
			# Never brought into existence where the player is looking: try bearings round her and
			# ranges out to 150 m for a spot off-screen (or hidden by the ground), then let it gallop
			# in from there, faster for the extra distance so it still arrives on the scream.
			var cam: Camera3D = m.get_viewport().get_camera_3d()
			var g_dist := 95.0
			var g_how := "no camera"
			if cam != null:
				var found := false
				for dist in [95.0, 120.0, 150.0]:
					for k in 12:
						var a := TAU * k / 12.0
						var dir := (fwd * 0.55 + side * 0.85).normalized().rotated(Vector3.UP, a)
						var cand: Vector3 = wm.pos + dir * float(dist)
						cand.y = Terrain.height(cand.x, cand.z)
						var head := cand + Vector3(0, 9, 0)
						if not cam.is_position_in_frustum(head - Game.origin) or _ground_hides(cam.global_position + Game.origin, head):
							at = cand
							g_dist = float(dist)
							g_how = "off-screen" if not cam.is_position_in_frustum(head - Game.origin) else "behind the ground"
							found = true
							break
					if found:
						break
				if not found:
					g_how = "in view: nowhere hidden within 150 m"
			var cr := swarm.story_bring("destroyer", at, wm.pos - at)
			if cr.is_empty():
				if _log:
					LogBatch.out("STORY %.1f gallop: no Destroyer-class awake, the claw instead" % m.mission_t)
				_kill(cs, "grappler", line)
				return
			Swarm.set_bv(cr, 40.0 * g_dist / 95.0)  # already at a full gallop (faster from further out: same arrival)
			Swarm.set_bhp(cr, float(Swarm.bhp(cr)) * 40.0)  # (nothing stops this one before it gets there: _gallop_check puts it back)
			swarm.story_prey(cr, wm)
			wm.story_alt = 0.0  # (feet on the ground: no hopping this one)
			if wm.berserk:
				wm.berserk = false  # (she's stopped out there, standing her ground, still firing)
				wm.story_post = Vector3(wm.pos.x, wm.pos.y, wm.pos.z)
				wm.hold_fire = false
			Game.sfx.play("trample", 2.0, 0.05, at.distance_to(p.pos))
			if String(line) != "":
				_say(String(line), true)
			_gallop = {"wm": wm, "c": cr, "t": 0.0, "n": 0, "line": String(line)}
			if _log:
				LogBatch.out("STORY %.1f gallop: Destroyer-class #%d brought %.0f m out on %s's %s, charging; %.0f m from the player (%s)" % [m.mission_t, int(cr["id"]),
					_flat(at, wm.pos), cs, "right" if side.dot(Vector3(-fwd.z, 0, fwd.x)) > 0.0 else "left", _flat(at, p.pos), g_how])
		"blindside":
			# [.., "kill", cs, "blindside", scream, s]: a Grappler-class she never sees. Brought on her
			# blind side (behind her), out of sight of the player's view if it can be, close: s seconds
			# at its run plus its reach. It charges straight in, rears over her, and the clubs come down
			# on the machine: her scream goes out as it rears (s after this cue), cut off dead by the
			# blow (_blind_tick).
			_blind_start(wm, String(line), float(extra[0]) if extra.size() > 0 else 2.5)
		"laser":
			# The nearest Laser-class group burns it out of the sky (needs the lasers awake).
			# The nearest Laser-class group that can see it (the beam has to reach it, not go
			# through a hill), else the nearest.
			var best := -1
			var bd := INF
			for pass_i in 2:
				for i in lasers.sites.size():
					if pass_i == 0 and wm.pos.y + 4.0 < lasers.site_ceiling(i, wm.pos.x, wm.pos.z):
						continue
					var d: float = lasers.sites[i].distance_to(wm.pos)
					if d < bd:
						bd = d
						best = i
				if best >= 0:
					break
			if best >= 0:
				if is_instance_valid(Game.laser_audio):
					Game.laser_audio.sync_next = true  # (the BWAAA with the beam, not trailing it)
				lasers.fire_at_wingman(wm, best, false, true)  # (sure: no chaff or shield saves them from the story)
			else:
				wm.lasered(Vector3.INF, false, true)
		"grappler":
			# A Grappler-class is suddenly there, rearing over the machine, and the claw comes down.
			var fwd := Basis(Vector3.UP, wm.yaw) * Vector3(0, 0, -1)
			var at := wm.pos + fwd * 14.0 + Basis(Vector3.UP, wm.yaw) * Vector3(6.0, 0, 0)
			var c := swarm.story_bring("grappler", at, wm.pos - at)
			if c.is_empty():
				wm.vel = Vector3.ZERO
				wm.story_alt = 0.0
				wm.story_end("GRAPPLER-CLASS", String(line), 1.2, 3.0)  # (no Grappler-class awake at all)
			else:
				_blow_start(wm, c, String(line), "claw")
		"crash":
			wm.story_crash(String(line))
		"destroyer":
			var away := (wm.pos - p.pos)
			away.y = 0.0
			var at := wm.pos + (away.normalized() if away.length() > 1.0 else Vector3.FORWARD) * 70.0
			var c := swarm.story_bring("destroyer", at, wm.pos - at)
			if not c.is_empty():
				Swarm.set_bv(c, 40.0)  # already at a full charge
			Game.sfx.play("trample", 2.0, 0.05, wm.pos.distance_to(p.pos))
			wm.story_end("DESTROYER-CLASS", String(line), 1.6, 4.0)
		"breach":
			# Down, swarmed, the hull opening: Tank-class pile on, and the scream is the end.
			wm.story_alt = -1.0
			wm.leaking = 0.0
			if extra.size() > 2 and bool(extra[2]):
				radio.alias["downed_" + cs] = []  # (her own lines tell it: the stock "I'm down!" bark would talk over them)
			wm.knock_down("SWAMPED")
			wm.model.set_clingers(6)
			for i in 8:
				var a := TAU * i / 8.0
				swarm.story_bring("tank", wm.pos + Vector3(cos(a), 0, sin(a)) * 9.0, -Vector3(cos(a), 0, sin(a)))
			wm._breach = float(line) if (line is float or line is int) else 6.0
			if extra.size() > 0:
				wm.breach_line = String(extra[0])  # [.., "breach", s, scream, cut]: the story's scream, cut off dead
				wm.breach_cut = float(extra[1]) if extra.size() > 1 else 0.0
			if extra.size() > 2 and bool(extra[2]):
				wm.test_rate = 1.0  # ([.., cut, true]: the hatch goes in exactly s, whatever the crew: her lines fit before it)


func _gallop_bring(cs: String, group: String, dist: float, eta: float) -> void:
	var wm = flight.get(cs)
	var why := ""
	if wm == null or not wm.alive or wm._end_t >= 0.0 or wm.down_fatal:
		why = "she's going already"
	elif String(beat.get("id", "")) != "laststand" or _cover or not p.alive or p.downed:
		why = "Four's down (no time)"
	elif not _gallop.is_empty() or not _gallop_pre.is_empty():
		why = "one's under way"
	elif not groups.has(group):
		why = "no group " + group
	if why != "":
		if _log:
			LogBatch.out("STORY %.1f gallop_bring: none (%s): the claw at her cue" % [m.mission_t, why])
		return
	swarm.wake_nest(int(groups[group]))
	# Straight out beyond her post from the farm (her lane: the open ground she faces), a little off it.
	var c0 := pt("farm")
	var out := Vector3(wm.pos.x - c0.x, 0, wm.pos.z - c0.z)
	out = out.normalized() if out.length() > 2.0 else Basis(Vector3.UP, wm.yaw) * Vector3(0, 0, -1)
	out = out.rotated(Vector3.UP, deg_to_rad(randf_range(-20.0, 20.0)))
	var at: Vector3 = wm.pos + out * dist
	at.y = Terrain.height(at.x, at.z)
	var cr := swarm.story_bring("destroyer", at, wm.pos - at)
	if cr.is_empty():
		if _log:
			LogBatch.out("STORY %.1f gallop_bring: no Destroyer-class in %s: the claw at her cue" % [m.mission_t, group])
		return
	Swarm.set_bhp(cr, float(Swarm.bhp(cr)) * 40.0)
	swarm.story_prey(cr, wm)
	_gallop_pre = {"wm": wm, "c": cr, "t": 0.0, "eta": eta}
	_gallop_pre_tick(0.0)
	if _log:
		LogBatch.out("STORY %.1f gallop_bring: Destroyer-class #%d brought %.0f m out beyond %s, due ~%.0f m off her in %.0f s; %.0f m from the player" % [m.mission_t,
			int(cr["id"]), _flat(at, wm.pos), cs, GALLOP_HOLD, eta, _flat(at, p.pos)])


## On its way in: dead on her, paced to be GALLOP_HOLD m off her when it's due; there before her cue, it
## slows to a menacing trot and stops short. She's gone some other way, or it's down: let go.
func _gallop_pre_tick(dt: float) -> void:
	if _gallop_pre.is_empty():
		return
	var wm: Wingman = _gallop_pre["wm"]
	var cr: Dictionary = _gallop_pre["c"]
	_gallop_pre["t"] = float(_gallop_pre["t"]) + dt
	if not wm.alive or wm._end_t >= 0.0 or not Swarm.balive(cr):
		if _log:
			LogBatch.out("STORY %.1f gallop_bring: let go (%s)" % [m.mission_t, "the Destroyer-class is down" if not Swarm.balive(cr) else "she's gone"])
		_gallop_pre_release()
		return
	var to := Vector3(wm.pos.x - Swarm.bpos(cr).x, 0, wm.pos.z - Swarm.bpos(cr).z)
	var d := to.length()
	var left := maxf(float(_gallop_pre["eta"]) - float(_gallop_pre["t"]), 0.0)
	var v := 0.0
	if d > GALLOP_HOLD:
		v = clampf((d - GALLOP_HOLD) / maxf(left - 1.5, 1.5), 12.0, GALLOP_TOP)  # (aimed a little early: it has to wind up to it)
	elif d > 70.0:
		v = 5.0
	cr["dfy"] = atan2(-to.x, -to.z)
	var cur := float(cr.get("dfv", 0.0))
	cr["dfv"] = move_toward(cur, v, (20.0 if v > cur else 35.0) * dt)
	if _log and fmod(float(_gallop_pre["t"]), 4.0) < dt:
		LogBatch.out("STORY %.1f gallop_bring: %.0f m off her, %.0f m/s, %.1f s to its time" % [m.mission_t, d, float(cr["dfv"]), left])


func _gallop_pre_release() -> void:
	if _gallop_pre.is_empty():
		return
	var cr: Dictionary = _gallop_pre["c"]
	cr.erase("dfv")
	cr.erase("dfy")
	swarm.story_prey(cr, null)
	if Swarm.balive(cr):
		Swarm.set_bhp(cr, minf(float(Swarm.bhp(cr)), float(Swarm.KINDS["destroyer"]["hp"])))
	_gallop_pre = {}


## The gallop kill: the moment the Destroyer reaches the pilot, the transmission dies with them.
func _gallop_check(dt: float) -> void:
	if not _gallop_ff.is_empty():
		var gf := _gallop_ff
		_gallop_ff = []
		_gallop_bring(gf[0], gf[1], gf[2], gf[3])
	_gallop_pre_tick(dt)
	if _gallop.is_empty():
		return
	var wm: Wingman = _gallop["wm"]
	var cr: Dictionary = _gallop["c"]
	_gallop["t"] = float(_gallop["t"]) + dt
	if not wm.alive or wm._end_t >= 0.0:
		if _gallop.has("pre"):
			cr.erase("dfv")
			cr.erase("dfy")
			swarm.story_prey(cr, null)
		_gallop = {}
		return
	if not Swarm.balive(cr) and int(_gallop["n"]) < 1:
		# Shot down on the way in: the next one is already coming.
		var side := (Vector3(Swarm.bpos(cr).x - wm.pos.x, 0, Swarm.bpos(cr).z - wm.pos.z)).normalized()
		var at := wm.pos + side * 110.0
		var c2 := swarm.story_bring("destroyer", at, wm.pos - at)
		if not c2.is_empty():
			Swarm.set_bv(c2, 40.0)
			Swarm.set_bhp(c2, float(Swarm.bhp(c2)) * 40.0)
			swarm.story_prey(c2, wm)
			_gallop["c"] = c2
			_gallop["n"] = 1
			if _log:
				LogBatch.out("STORY %.1f gallop: that one went down, another's coming" % m.mission_t)
			return
	var d := _flat(Swarm.bpos(cr), wm.pos)
	# (its body is 31 m long: within 24 m of her it's on her; or it came within 36 m and is
	# past her, going away: it clipped her at full gallop, which is the same)
	var past: bool = Swarm.balive(cr) and float(_gallop.get("min", INF)) < 36.0 and d > float(_gallop.get("min", INF)) + 2.0
	_gallop["min"] = minf(float(_gallop.get("min", INF)), d)
	if Swarm.balive(cr) and d >= 24.0 and not past:
		# Dead on her, flat out: it doesn't miss.
		var to := Vector3(wm.pos.x - Swarm.bpos(cr).x, 0, wm.pos.z - Swarm.bpos(cr).z)
		Swarm.set_byaw(cr, atan2(-to.x, -to.z))
		Swarm.set_bv(cr, maxf(float(Swarm.bv_or(cr, 0.0)), 40.0))
		if _gallop.has("pre"):
			# (the early one: held on her and at the pace that lands it in ~4 s, its top speed at most)
			cr["dfy"] = Swarm.byaw(cr)
			cr["dfv"] = clampf((d - 15.0) / 4.0, maxf(float(cr.get("dfv", 0.0)), 40.0), GALLOP_TOP)
	if (Swarm.balive(cr) and (d < 24.0 or past)) or float(_gallop["t"]) > 6.0 or not Swarm.balive(cr):
		cr.erase("dfv")
		cr.erase("dfy")
		if _log:
			LogBatch.out("STORY %.1f gallop: %s at %.0f m, %.1f s after it was brought (speed %.0f, %s): the line dies with %s" % [m.mission_t,
				"IMPACT" if d < 24.0 or past else "no contact", d, float(_gallop["t"]), float(Swarm.bv_or(cr, 0.0)), "alive" if Swarm.balive(cr) else "dead", wm.callsign])
		swarm.story_prey(cr, null)
		if Swarm.balive(cr):
			Swarm.set_bhp(cr, minf(float(Swarm.bhp(cr)), float(Swarm.KINDS["destroyer"]["hp"])))  # (killable again)
		radio.cut(wm.callsign)
		m.audio.static_burst()
		var push := Vector3(wm.pos.x - Swarm.bpos(cr).x, 0, wm.pos.z - Swarm.bpos(cr).z).normalized()
		wm.vel += push * 30.0
		wm.story_end("DESTROYER-CLASS", "", 0.05)
		_gallop = {}


func _blind_start(wm: Wingman, line: String, due: float) -> void:
	if not _blind.is_empty() or wm._end_t >= 0.0:
		return
	var dist := float(Swarm.KINDS["grappler"]["speed"]) * due + BLIND_REACH
	var cam: Camera3D = m.get_viewport().get_camera_3d()
	var face := Basis(Vector3.UP, wm.yaw) * Vector3(0, 0, -1)  # (where she's looking)
	var look := Vector3(wm.pos.x - p.pos.x, 0, wm.pos.z - p.pos.z)  # (the player looking at her)
	look = look.normalized() if look.length() > 1.0 else face
	var best := Vector3.INF
	var best_s := -INF
	var best_how := ""
	for k in 24:
		var a := TAU * k / 24.0
		var dir := Vector3(sin(a), 0, cos(a))
		var at := wm.pos + dir * dist
		at.y = Terrain.height(at.x, at.z)
		# Behind her (her blind side), and past her from the player, off to one side: the player
		# looking her way sees it come in across the picture, over her shoulder; she doesn't.
		var score := -face.dot(dir) * 3.0
		score += 2.0 - 3.0 * absf(look.dot(dir) - 0.45)
		if _flat(at, p.pos) < _flat(wm.pos, p.pos):
			score -= 4.0  # (not out of the player's lap)
		var how := "in view"
		if cam != null:
			var head := at + Vector3(0, 9, 0)
			if not cam.is_position_in_frustum(head - Game.origin):
				how = "off-screen"
				score += 1.5
			elif _ground_hides(cam.global_position + Game.origin, head):
				how = "behind the ground"
				score += 1.5
		if score > best_s:
			best_s = score
			best = at
			best_how = how
	var c := swarm.story_bring("grappler", best, wm.pos - best)
	if c.is_empty():
		if _log:
			LogBatch.out("STORY %.1f blindside: no Grappler-class awake, the claw instead" % m.mission_t)
		_kill(String(wm.callsign), "grappler", line)
		return
	Swarm.set_bhp(c, 1.0e6)  # (nothing stops this one before it gets there: _blind_done puts it back)
	c["sneak"] = wm  # (she never picks it as a target: Wingman._pick_target)
	swarm.story_claws(c, true)  # (and nobody else's fire takes its claws off on the way in)
	swarm.story_prey(c, wm)
	swarm.story_hold_attack(c, due + BLIND_LATE + 1.0)  # (the blow is the story's: no swing of its own on the way in)
	wm.story_alt = 0.0  # (feet on the ground: no hop out of it)
	wm.story_post = Vector3(wm.pos.x, Terrain.height(wm.pos.x, wm.pos.z), wm.pos.z)  # (standing there, laughing at him: going nowhere)
	wm.story_face = wm.yaw
	_blind = {"wm": wm, "c": c, "t": 0.0, "due": due, "line": line, "swing": -1.0, "lt": 0.0, "at": wm.pos}
	if _log:
		LogBatch.out("STORY %.1f blindside: Grappler-class #%d brought %.0f m out on %s, %.0f deg off where she's looking (%s from the player's view), %.0f m from the player; due on her in %.1f s" % [
			m.mission_t, int(c["id"]), dist, wm.callsign, rad_to_deg(face.angle_to((best - wm.pos) * Vector3(1, 0, 1))), best_how, _flat(best, p.pos), due])


## Test runs: where the Grappler-class is, seen from her and from the player's view.
func _blind_log() -> void:
	var wm: Wingman = _blind["wm"]
	var c: Dictionary = _blind["c"]
	var cp: Vector3 = Swarm.bpos(c)
	var to := Vector3(cp.x - wm.pos.x, 0, cp.z - wm.pos.z)
	var face := Basis(Vector3.UP, wm.yaw) * Vector3(0, 0, -1)
	var cam: Camera3D = m.get_viewport().get_camera_3d()
	var view := "no camera"
	if cam != null:
		var fwd := -cam.global_transform.basis.z
		var head := cp + Vector3(0, 9, 0) - Game.origin
		var her := wm.pos + Vector3(0, 9, 0) - Game.origin
		view = "it %s, %.0f deg off the view's centre; %s %.0f deg off" % ["IN VIEW" if cam.is_position_in_frustum(head) else "out of view",
			rad_to_deg(fwd.angle_to(head - cam.global_position)), wm.callsign, rad_to_deg(fwd.angle_to(her - cam.global_position))]
	LogBatch.out("STORY %.1f blindside: +%.1f s  #%d %.1f m from %s, %.0f deg off her heading (180: dead behind)%s; from the player %.0f m (%s; %s %.0f m away)" % [m.mission_t,
		float(_blind["t"]), int(c["id"]), to.length(), wm.callsign, rad_to_deg(face.angle_to(to)), " SWINGING" if float(_blind["swing"]) >= 0.0 else "",
		_flat(cp, p.pos), view, wm.callsign, _flat(wm.pos, p.pos)])


func _blind_tick(dt: float) -> void:
	if _blind.is_empty():
		return
	var wm: Wingman = _blind["wm"]
	var c: Dictionary = _blind["c"]
	_blind["t"] = float(_blind["t"]) + dt
	var t := float(_blind["t"])
	if not wm.alive or wm._end_t >= 0.0:
		_blind_done()
		return
	if _log:
		_blind["lt"] = float(_blind["lt"]) - dt
		if float(_blind["lt"]) <= 0.0:
			_blind["lt"] = 0.5
			_blind_log()
	var sw := float(_blind["swing"])
	if sw < 0.0:
		if not Swarm.balive(c):
			if _log:
				LogBatch.out("STORY %.1f blindside: it went down on the way in: the claw instead" % m.mission_t)
			var line := String(_blind["line"])
			_blind_done()
			_kill(String(wm.callsign), "grappler", line)
			return
		var d := _flat(Swarm.bpos(c), wm.pos)
		if t < float(_blind["due"]) or (d > BLIND_REACH + 6.0 and t < float(_blind["due"]) + BLIND_LATE):
			return
		if d > BLIND_REACH + 6.0:
			# Held up on the way (the crowd, the ground): it's on her anyway, out of her blind side.
			var dir := Vector3(Swarm.bpos(c).x - wm.pos.x, 0, Swarm.bpos(c).z - wm.pos.z).normalized()
			var at: Vector3 = wm.pos + dir * BLIND_REACH
			Swarm.set_bpos(c, Vector3(at.x, Terrain.height(at.x, at.z), at.z))
			if _log:
				LogBatch.out("STORY %.1f blindside: still %.0f m off %.1f s past due: put at her side" % [m.mission_t, d, t - float(_blind["due"])])
		var to := Vector3(wm.pos.x - Swarm.bpos(c).x, 0, wm.pos.z - Swarm.bpos(c).z)
		Swarm.set_byaw(c, atan2(-to.x, -to.z))
		wm.vel = Vector3.ZERO
		swarm.story_swing(c, wm)  # (the slam: it rears up over her, the clubs high)
		if c.has("swing"):
			(c["swing"] as Dictionary)["hit"] = true  # (the blow is ours, below: not the swarm's hit on the machine)
		_say(String(_blind["line"]), true)  # she sees it now
		_blind["swing"] = 0.0
		_blind["at"] = wm.pos
		if _log:
			LogBatch.out("STORY %.1f blindside: #%d rears over %s at %.1f m, %.1f s after it was brought: %s" % [m.mission_t, int(c["id"]), wm.callsign, d, t, _blind["line"]])
		return
	sw += dt
	# (planted where it caught her: nothing shoves her out from under the clubs, the body push included)
	var at: Vector3 = _blind["at"]
	wm.pos = Vector3(at.x, wm.pos.y, at.z)
	wm.vel = Vector3.ZERO
	wm.position = wm.pos
	_blind["swing"] = sw
	if sw < Swarm.SLAM_WINDUP + Swarm.SLAM_STRIKE * 0.75:  # (the swarm's slam lands, and is heard, then)
		return
	if _log:
		LogBatch.out("STORY %.1f blindside: IMPACT: #%d's clubs come down on %s (%.1f m off her, %.0f m from the player, claws lost %d): the line dies with her" % [m.mission_t, int(c["id"]), wm.callsign,
			_flat(Swarm.bpos(c), wm.pos), _flat(wm.pos, p.pos), Swarm.bcl(c)])
		_blind_log()
	_claw_impact(wm, c)
	_blind_done()


## The mop-up's groups' living BETA (in the mass or out of it).
func _mop_left(gs: Array) -> Array:
	var out: Array = []
	for g in gs:
		if not groups.has(String(g)):
			continue
		for b in swarm.nest_blobs(int(groups[String(g)])):
			for c in b["creatures"]:
				if Swarm.balive(c) and Swarm.bkind(c) != "laser":
					out.append(c)
	return out


## Is any of them still alive (_mop_left, without the list)?
func _mop_any(gs: Array) -> bool:
	for g in gs:
		if not groups.has(String(g)):
			continue
		for b in swarm.nest_blobs(int(groups[String(g)])):
			for c in b["creatures"]:
				if Swarm.balive(c) and Swarm.bkind(c) != "laser":
					return true
	return false


func _mop_tick(dt: float) -> void:
	if _mop.is_empty():
		return
	_mop["t"] = float(_mop["t"]) + dt
	_mop["cd"] = float(_mop["cd"]) - dt
	if float(_mop["cd"]) > 0.0:
		return
	_mop["cd"] = MOP_EVERY
	var left := _mop_left(_mop["groups"])
	var late := float(_mop["t"]) >= float(_mop["max"])
	var shooters: Array = []
	for wm in flight.values():
		if wm.alive and wm.phase == "mech" and not (Net.online() and Net.is_human(wm.slot)):
			shooters.append(wm)
	var used := {}
	var gone := 0
	# (a thousand left after a horde: the nearest pilot found on bare numbers, and no sight line asked where the answer changes nothing;
	# it was 8-10 ms a turn, perf 2026-12-22)
	var sx := PackedFloat32Array()
	var sz := PackedFloat32Array()
	for wm in shooters:
		sx.append(wm.pos.x)
		sz.append(wm.pos.z)
	var ns := shooters.size()
	for c in left:
		if gone >= MOP_GONE_MAX and (late or used.size() >= ns):
			break  # (nobody left to fire this turn, and no more may go)
		var w := _cpos(c)
		var bi := -1
		var bd := INF
		for i in ns:
			var dx := sx[i] - w.x
			var dz := sz[i] - w.z
			var d := dx * dx + dz * dz
			if d < bd:
				bd = d
				bi = i
		bd = sqrt(bd)
		var best: Wingman = shooters[bi] if bi >= 0 else null
		var out_of_it := best == null or bd > MOP_REACH or late
		if (out_of_it or used.has(best)) and (gone >= MOP_GONE_MAX or (not out_of_it and _flat(w, p.pos) <= 450.0)):
			continue
		if out_of_it or not Wingman.los_exact(best.pos + Vector3(0, 9, 0), w + Vector3(0, 2.0, 0)):
			# (nobody can get at it, or out of time: it goes where nobody's looking)
			if (out_of_it or _flat(w, p.pos) > 450.0) and gone < MOP_GONE_MAX:
				swarm.hit(c, 999.0, Vector3.ZERO, 0)  # (nobody's: no kill, no hit in anyone's debrief; it was 03's 106 "kills" and 109% accuracy, report #26)
				_mop["gone"] = int(_mop["gone"]) + 1
				gone += 1
			continue
		if used.has(best):
			continue  # (one burst each a turn)
		used[best] = true
		m.weapons.wingman_fire(best.pos + Vector3(0, 9, 0), w + Vector3(0, 1.5, 0), 0.0, best.slot)
		swarm.hit(c, 999.0, Vector3.ZERO, best.slot)
		_mop["shot"] = int(_mop["shot"]) + 1
	if not _mop_any(_mop["groups"]):
		if _log:
			LogBatch.out("STORY %.1f mop-up: done in %.1f s (%d shot down by the flight, %d out of reach); BETA left of %s: 0" % [m.mission_t, float(_mop["t"]),
				int(_mop["shot"]), int(_mop["gone"]), str(_mop["groups"])])
		_mop = {}
		_mop_end = beat_t


## The clubs come down on the cockpit block: the machine caves in and goes over, the scream dies
## with it, and its end (story_end: the cockpit block bursts, it goes up).
func _claw_impact(wm: Wingman, c: Dictionary) -> void:
	var hd: float = wm.pos.distance_to(p.pos)
	Game.sfx.play("g_slam_hit", 4.0, 0.06, hd, 1.0, 90.0)
	Game.sfx.play("metal_twist", 2.0, 0.08, hd)
	radio.cut(wm.callsign)
	m.audio.static_burst()
	var dir := Vector3(Swarm.bpos(c).x - wm.pos.x, 0, Swarm.bpos(c).z - wm.pos.z).normalized()
	wm.model.impact(1.0, Basis(Vector3.UP, wm.yaw).inverse() * dir)
	if Game.gore:
		Game.gore.dirt(wm.pos, 3.0, 10)
	wm.story_end("GRAPPLER-CLASS", "", 0.05)


## A scripted Grappler-class kill that has its pilot (Ogata's rush, the "grappler" kill; the
## Developer, 2026-10-11: "the Grappler supposed to kill Ogata had no claws, so he just walked off
## OK, then exploded"). The pilot is held where it caught them, face to face with it: its claws
## whole and guarded (Swarm.story_claws), no swing of its own; the slam is timed so the clubs come
## down when the line was always cut (Wingman._cut, as before: the lines' timing stays), the scream
## cut dead by the blow, then the machine's end. Returns the seconds to the blow.
func _blow_start(wm: Wingman, c: Dictionary, line: String, tag: String) -> float:
	var land := Swarm.SLAM_WINDUP + Swarm.SLAM_STRIKE * 0.75  # (the swarm's slam lands, and is heard, then)
	var due := wm._cut(line, 1.2, 3.0) if line != "" else land
	var swing_at := maxf(due - land, 0.0)
	Swarm.set_bhp(c, 1.0e6)  # (nothing stops this one now: _blow_done puts it back)
	swarm.story_claws(c, true)
	swarm.story_prey(c, wm)
	swarm.story_hold_attack(c, swing_at + 6.0)
	wm.vel = Vector3.ZERO
	wm.story_alt = 0.0
	wm.berserk = false
	var to := Vector3(Swarm.bpos(c).x - wm.pos.x, 0, Swarm.bpos(c).z - wm.pos.z)
	wm.story_post = Vector3(wm.pos.x, Terrain.height(wm.pos.x, wm.pos.z), wm.pos.z)  # (caught: going nowhere)
	wm.story_face = atan2(-to.x, -to.z) if to.length() > 0.5 else wm.yaw
	if line != "":
		wm._say(line, 0.0)
	_blows.append({"wm": wm, "c": c, "t": 0.0, "swing_at": swing_at, "at": wm.pos, "sw": -1.0, "line": line, "tag": tag})
	if _log:
		LogBatch.out("STORY %.1f blow (%s): #%d on %s at %.1f m, claws lost %d (guarded); the swing in %.2f s, the blow in %.2f s" % [m.mission_t, tag, int(c["id"]), wm.callsign,
			to.length(), Swarm.bcl(c), swing_at, maxf(due, land)])
	return maxf(due, land)


## Is a scripted blow coming down on this pilot (the death cam's picture)?
func blow_on(wm) -> bool:
	for b in _blows:
		if b["wm"] == wm:
			return true
	return false


func _blow_tick(dt: float) -> void:
	for i in range(_blows.size() - 1, -1, -1):
		var b: Dictionary = _blows[i]
		var wm: Wingman = b["wm"]
		var c: Dictionary = b["c"]
		b["t"] = float(b["t"]) + dt
		var t := float(b["t"])
		if not is_instance_valid(wm) or not wm.alive or wm._end_t >= 0.0:
			_blow_done(b)
			_blows.remove_at(i)
			continue
		blow_view = {"wm": wm.pos, "c": Swarm.bpos(c), "t": m.mission_t}  # (tests: --blowcam frames it)
		# (held where it caught him: nothing shoves him out from under the clubs, the body push included)
		var at: Vector3 = b["at"]
		wm.pos = Vector3(at.x, wm.pos.y, at.z)
		wm.vel = Vector3.ZERO
		wm.position = wm.pos
		var to := Vector3(wm.pos.x - Swarm.bpos(c).x, 0, wm.pos.z - Swarm.bpos(c).z)
		var sw := float(b["sw"])
		if sw < 0.0:
			if to.length() > BLIND_REACH + 6.0:
				var put: Vector3 = wm.pos - to.normalized() * BLIND_REACH
				Swarm.set_bpos(c, Vector3(put.x, Terrain.height(put.x, put.z), put.z))  # (on him: in the clubs' reach)
				to = Vector3(wm.pos.x - Swarm.bpos(c).x, 0, wm.pos.z - Swarm.bpos(c).z)
			if t < float(b["swing_at"]):
				continue
			Swarm.set_byaw(c, atan2(-to.x, -to.z))
			swarm.story_swing(c, wm)  # (the slam: it rears up over him, the clubs high)
			var ok := c.has("swing")
			if ok:
				(c["swing"] as Dictionary)["hit"] = true  # (the blow is ours, below: not the swarm's hit on the machine)
			b["sw"] = 0.0
			if _log:
				LogBatch.out("STORY %.1f blow (%s): SWING: #%d rears over %s at %.1f m, claws lost %d%s" % [m.mission_t, b["tag"], int(c["id"]), wm.callsign, to.length(),
					Swarm.bcl(c), "" if ok else " (NO SWING: swing %s, down %s, alive %s)" % [c.has("swing"), Swarm.bfx(c, Swarm.X_DN, "dn"), Swarm.balive(c)]])
			continue
		sw += dt
		b["sw"] = sw
		if sw < Swarm.SLAM_WINDUP + Swarm.SLAM_STRIKE * 0.75:  # (the swarm's slam lands, and is heard, then)
			continue
		if _log:
			LogBatch.out("STORY %.1f blow (%s): IMPACT: #%d's clubs come down on %s (%.1f m off him, %.0f m from the player, claws lost %d): the line dies with him" % [m.mission_t,
				b["tag"], int(c["id"]), wm.callsign, to.length(), _flat(wm.pos, p.pos), Swarm.bcl(c)])
		_claw_impact(wm, c)
		_blow_done(b)
		_blows.remove_at(i)


func _blow_done(b: Dictionary) -> void:
	var c: Dictionary = b["c"]
	swarm.story_claws(c, false)
	swarm.story_prey(c, null)
	swarm.story_hold_attack(c, 0.0)
	if Swarm.balive(c):
		Swarm.set_bhp(c, minf(float(Swarm.bhp(c)), float(Swarm.KINDS["grappler"]["hp"])))  # (killable again)
	var wm = b["wm"]
	if is_instance_valid(wm):
		wm.story_post = Vector3.INF


## The "shake" cue's hold: whatever climbs on is knocked straight off again.
func _keep_clear_tick() -> void:
	if _keep_clear.is_empty():
		return
	for cs in _keep_clear.keys():
		var wm = flight.get(cs)
		if wm == null or not wm.alive:
			_keep_clear.erase(cs)
		elif (swarm.latched.get(wm.slot, []) as Array).size() > 0:
			var n: int = swarm.shake_off(wm.slot, 99)
			if _log:
				LogBatch.out("STORY %.1f shake: %d Tank-class knocked off %s as they climbed on" % [m.mission_t, n, cs])


func _blind_done() -> void:
	var c: Dictionary = _blind.get("c", {})
	if not c.is_empty():
		c.erase("sneak")
		swarm.story_claws(c, false)
		swarm.story_prey(c, null)
		swarm.story_hold_attack(c, 0.0)
		if Swarm.balive(c):
			Swarm.set_bhp(c, minf(float(Swarm.bhp(c)), float(Swarm.KINDS["grappler"]["hp"])))  # (killable again)
	_blind = {}


## The "lasers_down" cue's kills, as they fall due: each Laser-class goes up where it stands.
func _laser_kill_tick() -> void:
	for i in range(_laser_kills.size() - 1, -1, -1):
		if beat_t < float(_laser_kills[i][0]):
			continue
		var cr: Dictionary = _laser_kills[i][1]
		_laser_kills.remove_at(i)
		if not Swarm.balive(cr):
			continue
		var w := _cpos(cr)
		w.y = Terrain.height(w.x, w.z)
		swarm.hit(cr, 99999.0, Vector3.ZERO, 11)
		if _flat(w, p.pos) < 5000.0:  # (the far nests go unseen and unheard)
			Game.bombing.explosion(w + Vector3(0, 3, 0), 0.9)
			Net.send_fx("boom", w + Vector3(0, 3, 0), Vector3(0.9, 0, 0))
		if _log:
			LogBatch.out("STORY %.1f laser hunt: Laser-class #%d down, %.0f m from the player" % [m.mission_t, int(cr["id"]), _flat(w, p.pos)])


## The rescuers over the player: they tear into the tide (everything within r, and the mass of
## the nearest stream), a few at a time, tracers and all.
func _shred_tick(dt: float) -> void:
	if _shred.is_empty() or not _rescued:
		return
	_shred["t"] = float(_shred["t"]) - dt
	if float(_shred["t"]) <= 0.0:
		_shred = {}
		return
	_shred["cd"] = float(_shred["cd"]) - dt
	if float(_shred["cd"]) > 0.0:
		return
	_shred["cd"] = 0.15
	var spot := _rescue_spot()
	var r := float(_shred["r"])
	var hit: Array = Scan.near(swarm, spot, r)
	hit.sort_custom(func(x, y): return _flat(Swarm.bpos(x), spot) < _flat(Swarm.bpos(y), spot))
	hit = hit.slice(0, 4)
	# The nearest formation's mass (a stream still rolling in): its front ranks.
	var best := INF
	var bb: Dictionary = {}
	for b in swarm.blobs:
		if b.get("asleep", false):
			continue
		var d := _flat(b["pos"], spot)
		if d < best and d < r + 500.0:
			best = d
			bb = b
	if not bb.is_empty():
		var mass: Array = []
		for c in bb["creatures"]:
			if Swarm.balive(c) and not Swarm.bdet(c) and Swarm.bkind(c) != "laser":
				mass.append(c)
		mass.sort_custom(func(x, y): return _flat(_cpos(x), spot) < _flat(_cpos(y), spot))
		hit.append_array(mass.slice(0, 4))
	for k in hit.size():
		var shooter: Wingman = rescuers[k % rescuers.size()]
		if not shooter.alive:
			continue
		var w := _cpos(hit[k])
		m.weapons.wingman_fire(shooter.pos + Vector3(0, 9, 0), w + Vector3(0, 1.5, 0), 0.0, shooter.slot)
		swarm.hit(hit[k], 999.0, Vector3.ZERO, shooter.slot)


## Tests: the laser ceiling round the last stand (metres above the ground a mech's feet can be).
func _log_ceiling() -> void:
	var at := pt("farm")
	var s := ""
	for r in [0.0, 200.0, 400.0, 700.0]:
		for brg in ([0.0] if r == 0.0 else [0.0, 90.0, 180.0, 270.0]):
			var a := deg_to_rad(float(brg))
			var q: Vector3 = at + Vector3(sin(a), 0, -cos(a)) * float(r)
			var g := Terrain.height(q.x, q.z)
			s += "  %d m %03d: %.0f" % [r, brg, float(lasers.feet_ceiling(q.x, q.z, LaserNet.body_top(0.0), g)[0]) - g]
	LogBatch.out("STORY %.1f laser ceiling at the farm (feet AGL, upright; %d sites):%s" % [m.mission_t, lasers.sites.size(), s])
