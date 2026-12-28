extends "res://scripts/story_music.gd"
## Part of story.gd, split by layer (tools/split_gd.py; docs/architecture/README.md).
## Layer 4 of 12: flight plan, route chain, lead path, overshoot and the PLAN lead mode
## Holds no behaviour of its own beyond what was moved here verbatim; the finished
## object is story.gd, which extends the top layer.



func pt(v) -> Vector3:
	if v is String and points.has(v):
		return points[v]
	if v is String and String(v) == "@waypoint":
		return _wp_to_point()  # (THE ONE POINT: the beat's own waypoint, _wp_to_tick)
	if v is String and String(v) == "@front":
		return _wave_front()  # (THE PERIMETER: where the wave pressing hardest meets it)
	if v is String and String(v) == "drift_cavern" and DriftCavern.on:
		# (made by the drift_squad cue; a start past it (a --beat / DEBUG SCENES jump to drift_in or drift_alpha) asked for it
		# every frame and pushed an error each time: 5,500 in 50 s)
		points[v] = DriftAmbush.cavern_point()
		return points[v]
	var q := _pt_static(data, v)
	if nest_shift != Vector3.ZERO and _moving(v):
		# (a place that belongs to the Laser-class wave: where it is now, the march carried on)
		q = Vector3(q.x + nest_shift.x, 0.0, q.z + nest_shift.z)
		q.y = Terrain.height(q.x, q.z)
	return q


func _lead_why(dt: float, why: String) -> void:
	if why != _why_want:
		_why_want = why
		_why_t = 0.0
	_why_t += dt
	if _why_want == lead_pace or (_why_t < 1.0 and _why_want != ""):
		return
	lead_pace = _why_want
	hud.lead_pace = lead_pace
	if _log:
		LogBatch.out("STORY %.1f lead pace: %s (%s, %.0f m/s, beat %s)" % [m.mission_t, lead_pace if lead_pace != "" else "the leg's own", _lead_mode,
			Vector2(lead.vel.x, lead.vel.z).length(), beat.get("id", "")])


func _wp_to_point() -> Vector3:
	var q := _waypoint()
	return Vector3(q.x, Terrain.height(q.x, q.z), q.z)


func _line_posts_on(bid: String, place: Vector3, line: Dictionary) -> void:
	var who: Array = []
	for cs in flight:
		var wm = flight[cs]
		# (one off at a supply as they go out gets one too, for when it's back (_lp_give): left out, it came back to the post it had
		# before, the last beat's or none, and held that for the whole beat: THE SEAWALL's surge put out 1 post, the lead's, with
		# Two at the bays and Three back to the beach off the wall (NDIV-3A))
		if wm.alive and wm.phase == "mech" and not wm.scripted and not wm.hostile and (wm.story_post == Vector3.INF and not wm.rearming or wm.rearming and FlightNav.Rearm.out.has(wm)):
			who.append(cs)
	var lead_cs := ""  # (the machine that flies the lead's own point, its slot offset nothing: the lead's post is hers)
	for cs in who:
		if (flight[cs].slot_offset as Vector3).length() < 1.0:
			lead_cs = cs
	who.erase(lead_cs)
	var ps := LinePosts.posts(line, who.size() + 1)
	if ps.is_empty():
		return
	# (across the line in the order they're spread over it: nobody crosses anybody; the lead the middle post)
	var tg := Vector2((ps[ps.size() - 1][0] as Vector3).x - (ps[0][0] as Vector3).x, (ps[ps.size() - 1][0] as Vector3).z - (ps[0][0] as Vector3).z).normalized()
	who.sort_custom(func(a, b): return Vector2(flight[a].pos.x, flight[a].pos.z).dot(tg) < Vector2(flight[b].pos.x, flight[b].pos.z).dot(tg))
	var mid := ps.size() / 2
	_lpst = {"beat": bid, "place": place, "line": line, "posts": {}, "t": m.mission_t, "stepped": {}}
	var k := 0
	for i in ps.size():
		if i == mid:
			_lpst["posts"]["LEAD"] = ps[i]
			if lead_cs != "":
				_lpst["posts"][lead_cs] = ps[i]
				if not _lp_off:
					_lp_give(flight[lead_cs], ps[i])
			continue
		var cs: String = who[k]
		k += 1
		_lpst["posts"][cs] = ps[i]
		if not _lp_off:
			_lp_give(flight[cs], ps[i])
	_line_posts_other(line, ps.size())
	if _lp_off:
		_lpst["given_up"] = false
		LogBatch.out("LINEPOSTS %.1f %s: --line-posts=off: the old wait (no posts handed out; the audit measures against them)" % [m.mission_t, bid])
	elif _lead_mode == "plan" and route != null:
		_lpst["lead_post"] = ps[mid][0]
		route.mode = "post"  # (down on the legs at her post, not circling over the line)
		var lp: Vector3 = ps[mid][0]
		route.build(lead.pos, lead.vel, maxf(_lead_speed, Vector2(lead.vel.x, lead.vel.z).length()), [], Vector3(lp.x, 0.0, lp.z), "%s: the line's posts" % bid)
		_plan_update("the line's posts", true)
	LinePosts.audit_note("holds")
	LogBatch.out("LINEPOSTS %.1f %s: the flight on %d firing positions along the line (%.0f m apart, %.0f m behind it, facing %.0f), the lead's at (%.0f, %.0f)" % [m.mission_t, bid, ps.size(),
		LinePosts.POST_GAP, 0.0 if SeawallSite.current != null else LinePosts.POST_BACK, rad_to_deg(float(ps[mid][1])), (ps[mid][0] as Vector3).x, (ps[mid][0] as Vector3).z])


## A post of the line's to a machine: its post now, or (off at a supply) the one it goes back to (FlightNav.Rearm's).
func _lp_give(wm, e: Array) -> void:
	var re: Dictionary = FlightNav.Rearm.out.get(wm, {}) if wm.rearming else {}
	if not re.is_empty():
		re["post"] = e[0]
		re["face"] = float(e[1])
		return
	wm.story_post = e[0]
	wm.story_face = float(e[1])


# --- the last stand: posts, the fire order, contact calls ---

## Where a creature is (one still in its formation's mass carries the formation's position).
func _cpos(c: Dictionary) -> Vector3:
	return Swarm.bpos(c) if Swarm.bdet(c) else (swarm.blobs[Swarm.bblob(c)]["pos"] as Vector3) + Swarm.boff(c)


func _waypoint() -> Vector3:
	var w = wp_spec()
	if w is String and String(w) == "lead":
		return lead.pos
	if w is String and String(w).begins_with("group:"):
		var c := Vector3.ZERO
		var n := 0
		for b in swarm.nest_blobs(int(groups[String(w).substr(6)])):
			c += b["pos"]
			n += 1
		if n == 0:
			return _group_wp.get(String(w), lead.pos)  # (the group's gone: where it last was, never the map's origin)
		_group_wp[String(w)] = c / n
		return c / n
	if w is String and String(w).begins_with("mass:"):
		return _mass_point(String(w).substr(5))
	if w is String and String(w).begins_with("near:"):
		return _near_point(String(w).substr(5))
	if w is String and String(w).begins_with("alive:"):
		return _alive_point(String(w).substr(6))
	if w is String and String(w).begins_with("lasers:"):
		return _laser_herd_point(int(groups.get(String(w).substr(7), -1)))
	if w is String and String(w).begins_with("tracked:"):
		return _laser_herd_point(int(groups.get(String(w).substr(8), -1)))
	if OpStrains.is_ref(w):
		# (a mission maker's own Fort-class or Heavy Laser-class, an objective's marker: it goes with it, StoryObjectives.where)
		var fm := OpStrains.spot_of(String(w), _group_wp.get(String(w), lead.pos))
		if fm != Vector3.INF:
			_group_wp[String(w)] = fm
		return _group_wp.get(String(w), lead.pos)
	if w is String and String(w).begins_with("fort:"):
		return _fort_point(String(w))
	if w is String and String(w).begins_with("ally:"):
		# (a mission maker's mark on a unit of theirs, StoryEvents' "mark": it goes with it; the last of it gone: where it was)
		var am: Vector3 = Game.allies.middle(String(w).substr(5)) if Game.allies != null else Vector3.INF
		if am != Vector3.INF:
			_group_wp[String(w)] = am
		return _group_wp.get(String(w), lead.pos)
	return pt(w)


## "fort:marching": the live Fort-class nearest the lead of those the story sent marching ("fort_go"; HIVE BEACH: HORDE's
## push), followed as it walks; none left: where the last one was (the beat's "fort_down" moves on), never the map's origin.
func _fort_point(w: String) -> Vector3:
	var best := Vector3.INF
	for f in FortClass.all:
		if is_instance_valid(f) and not f.dead and f.marching and f.goal != Vector3.INF:
			var q := Vector3(f.pos.x, 0.0, f.pos.z)
			if best == Vector3.INF or _flat(q, lead.pos) < _flat(best, lead.pos):
				best = q
	if best == Vector3.INF:
		return _group_wp.get(w, lead.pos)
	_group_wp[w] = best
	return best


func _near_point(spec: String) -> Vector3:
	if _near_t >= 0.0 and m.mission_t - _near_t < 0.5 and _near_key == spec:
		return _near_at
	_near_t = m.mission_t
	_near_key = spec
	var best_bi := -1
	var best_sc := INF
	var best_at := Vector3.INF
	var cur_sc := INF
	var cur_at := Vector3.INF
	# ("near:*": any awake formation (the beach's, the director's waves and streams), within the beat's "near_r" m of its
	# "near_c" [x, z] when it has one: the flight fights round its ground, it doesn't chase off to the Hive)
	var nc = beat.get("near_c", null)
	var nr := float(beat.get("near_r", 1.0e9))
	var cands: Array = []
	if spec == "*":
		for b in swarm.blobs:
			if not b.get("asleep", false) and not b.get("gone", false) and not b.get("hidden", false):
				cands.append(b)
	else:
		for g in spec.split("+"):
			if groups.has(g):
				cands.append_array(swarm.nest_blobs(int(groups[g])))
	for b in cands:
		if nc is Array and Vector2((b["pos"] as Vector3).x - float(nc[0]), (b["pos"] as Vector3).z - float(nc[1])).length() > nr:
			continue
		# (sampled: ~NEAR_SAMPLE of its creatures, not every one twice a second: perf first)
		var crs: Array = b["creatures"]
		var step := maxi(crs.size() / NEAR_SAMPLE, 1)
		var c := Vector3.ZERO
		var n := 0
		var i := 0
		while i < crs.size():
			var cr: Dictionary = crs[i]
			if Swarm.balive(cr):
				c += (Swarm.bpos(cr) if Swarm.bdet(cr) else (b["pos"] as Vector3) + Swarm.boff(cr))
				n += 1
			i += step
		n *= step
		if n < NEAR_MIN:
			continue
		c /= float(n / step)
		var sc := _flat(c, lead.pos) - (NEAR_DENSE * float(n) / 10.0 if float(b.get("rx", 100.0)) < 300.0 else 0.0)  # (a dense pack's pull; a thin layer's just where it is)
		var bi := swarm.blobs.find(b)
		if bi == _near_bi:
			cur_sc = sc
			cur_at = c
		if sc < best_sc:
			best_sc = sc
			best_bi = bi
			best_at = c
	if cur_at != Vector3.INF and (cur_sc < best_sc + NEAR_SWITCH or m.mission_t - _near_since < NEAR_HOLD):
		_near_at = cur_at  # (kept: no flip-flopping between two packs; and held NEAR_HOLD s once picked)
	elif best_at != Vector3.INF:
		if best_bi != _near_bi:
			_near_since = m.mission_t
		_near_bi = best_bi
		_near_at = best_at
		if _log:
			LogBatch.out("STORY %.1f engage: the nearest pack, formation %d at (%.0f, %.0f)" % [m.mission_t, best_bi, best_at.x, best_at.z])
	else:
		_near_bi = -1
		_near_at = lead.pos
	return _near_at
func _mass_point(g: String) -> Vector3:
	var blobs_g: Array = swarm.nest_blobs(int(groups[g]))
	if blobs_g.is_empty():
		return lead.pos
	if m.mission_t - _mass_t > 0.5 or _mass_n.is_empty():
		_mass_t = m.mission_t
		var best := -1
		var best_s := -INF
		for b in blobs_g:
			var bi := swarm.blobs.find(b)
			var n := Scan.mass_n(swarm, b)  # (THE BETA STORE stage 3: the native head count)
			_mass_n[bi] = n
			if not _mass_n0.has(bi):
				_mass_n0[bi] = maxi(n, 1)
			var sc := float(n) - _flat(lead.pos, b["pos"]) / 30.0
			if sc > best_s:
				best_s = sc
				best = bi
		var cur := int(_mass_n.get(_mass_pick, 0))
		if _mass_pick < 0 or not _mass_n.has(_mass_pick) or (cur < 25 or cur < int(_mass_n0[_mass_pick]) / 5):
			if best != _mass_pick and _log:
				LogBatch.out("STORY %.1f the ring moves to formation %d (%d left in its mass)" % [m.mission_t, best, int(_mass_n.get(best, 0))])
			_mass_pick = best
	return swarm.blobs[_mass_pick]["pos"] if _mass_pick >= 0 else (blobs_g[0]["pos"] as Vector3)


func _laser_herd_point(ni: int) -> Vector3:
	var best := -1
	var bd := INF
	var rv: bool = lasers != null and lasers.reveal_on_fire
	var per := {}  # blob -> its nearest living Laser-class's range from the lead
	var elig := _lhp_eligible(ni)
	for cr in swarm.lasers:
		if not Swarm.balive(cr) or not elig.has(int(Swarm.bblob(cr))):
			continue
		if rv and not lasers.blob_revealed(int(Swarm.bblob(cr))):
			continue
		var d := _flat(_cpos(cr), lead.pos)
		per[int(Swarm.bblob(cr))] = minf(float(per.get(int(Swarm.bblob(cr)), INF)), d)
		if d < bd:
			bd = d
			best = int(Swarm.bblob(cr))
	var was := int(_lhp_pick.get(ni, -1))
	if best >= 0 and was >= 0 and was != best and per.has(was):
		var dw := float(per[was])
		if not (bd < dw * LHP_SWITCH and dw - bd > LHP_SWITCH_M):
			best = was  # (the herd she's going for is still about as near: she keeps on at it)
	if best >= 0 and was >= 0 and was != best and per.has(was) and kd.active() and kd.choice != KillDoctrine.GRIND:
		best = was  # (THE KILL DOCTRINE's strike laps: her range to each herd swings round every lap; she keeps her herd till it's done)
	if best != was and _log:
		LogBatch.out("STORY %.1f the Laser-class point moves to %s (was %s)" % [m.mission_t, ("herd %d, %.0f m" % [best, float(per[best])]) if best >= 0 else "the tracked area", ("herd %d" % was) if was >= 0 else "the tracked area"])
	_lhp_pick[ni] = best
	var c := Vector3.ZERO
	var n := 0
	if best >= 0:
		for cr in swarm.lasers:
			if Swarm.balive(cr) and int(Swarm.bblob(cr)) == best:
				c += _cpos(cr)
				n += 1
		return c / float(n)
	if rv:
		var live := {}
		for cr in swarm.lasers:
			if Swarm.balive(cr) and elig.has(int(Swarm.bblob(cr))) and not bool(swarm.blobs[Swarm.bblob(cr)].get("unreported", false)):
				live[int(Swarm.bblob(cr))] = true
		for bi in live:
			c += swarm.blobs[bi]["pos"]
			n += 1
		if n > 0:
			return c / float(n)
	for b in swarm.nest_blobs(ni):
		c += b["pos"]
		n += 1
	return c / maxf(n, 1)


func _plan_update(why: String, moved := false, force := false) -> void:
	_plan_to = _lead_to
	var hz := Hitch.t()
	_lead_path_build(false)  # (the lead flies the same curved route the plan shows: the one built here)
	Hitch.lap("story.lead_path", hz)
	_plan_show(why, moved, force)


func _plan_show(why: String, moved := false, force := false) -> void:
	var fp: FlightPlan = hud.flight_plan if hud != null else null
	if fp == null:
		return
	var reason := "%s: %s" % [String(beat.get("id", "")), why]
	if not _plan_allowed():
		fp.clear(reason)
		return
	if _lead_mode == "plan":
		# (the plan: the very route she was given (FlightRoute.rt, FlightPlan.route's), drawn as she flies it)
		if route == null or route.pts.size() < 2:
			fp.clear(reason)
			return
		var lb: Array = []
		var al: Array = []
		for i in route.raw.size():
			lb.append(_plan_label(_lead_to_name, beat) if i == route.raw.size() - 1 else "")
			al.append(lead.agl)
		fp.set_plan(route.raw, lb, al, reason, [], moved, Vector2.ZERO, route.built_v, [route.raw.size() - 1], route.rt, true)
		return
	var ch: Array = _rt_ch if not _rt_ch.is_empty() else _route_chain()
	fp.set_plan(ch[0], ch[1], ch[2], reason, ch[3], moved, _lead_head(), _path_v(), ch[5], _rt if not _rt_ch.is_empty() else {}, force)


## The lead's route as briefed: [points, labels, agls, caps (FlightPlan.route: how far each corner may
## be cut and curve in), the index of the lead's "to"]. From the lead, through its "via" turn points to
## its "to", and on through the beats after it while each moves on when the lead arrives
## ("until": {"arrive"}) and the next is another route lead. A corner at a beat's "to" is curved only
## inside its arrive radius (the curve passes well within it, and ends inside it: the beat still moves on
## when the lead gets there); a "to" the lead stops, lands or eases in at stays a point.
func _route_chain() -> Array:
	var pts: Array = [lead.pos]
	var labs: Array = [""]
	var agls: Array = [lead.agl]
	var caps: Array = [Vector2.ZERO]
	for v in _via:
		pts.append(v)
		labs.append("")
		agls.append(lead.agl)
		caps.append(Vector2(FlightPlan.CUT, INF))
	# (her leg's end on a herd: the herd guard's standoff is where she goes (nav.hg_to), so that's where the route
	# shown and flown ends, not on top of them)
	pts.append(nav.hg_to if nav.hg_to != Vector3.INF and _via.is_empty() else _lead_to)
	labs.append(_plan_label(_lead_to_name, beat))
	agls.append(lead.agl)
	caps.append(_to_cap(beat, _lead_spec))
	var to_i := pts.size() - 1
	var tos := [to_i]  # (each beat's "to": FlightPlan.route never skips one)
	# On through the beats the flight's been briefed: each moves on when the lead arrives, and the
	# next is another route lead.
	var bt: Dictionary = beat
	for n in 3:
		var u: Dictionary = bt.get("until", {})
		var nx := String(bt.get("next", ""))
		if not u.has("arrive") or not beats.has(nx):
			break
		var nb: Dictionary = beats[nx]
		var l = nb.get("lead", null)
		if (nb.has("flightplan") and not bool(nb["flightplan"])) or not (l is Dictionary) \
				or String(l.get("mode", "hold")) != "route" or not l.has("to"):
			break
		var nw = nb.get("waypoint", "")
		if nw is String and (String(nw).begins_with("group:") or String(nw).begins_with("mass:") or String(nw).begins_with("lasers:") or String(nw).begins_with("tracked:")):
			break  # (a beat about a BETA group is a reaction to them, not the briefed route: not given away)
		for v in l.get("via", []):
			pts.append(pt(v))
			labs.append("")
			agls.append(float(l.get("agl", 12.0)))
			caps.append(Vector2(FlightPlan.CUT, INF))
		pts.append(pt(l["to"]))
		labs.append(_plan_label(l["to"], nb))
		agls.append(float(l.get("agl", 12.0)))
		caps.append(_to_cap(nb, l))
		tos.append(pts.size() - 1)
		bt = nb
	return [pts, labs, agls, caps, to_i, tos]


func _overshoot() -> bool:
	if beat_t - _ovs_t < 0.5 and _ovs_t >= 0.0 and beat_t >= _ovs_t:
		return _ovs
	_ovs_t = beat_t
	_ovs = false
	var nx := String(beat.get("next", ""))
	if not beats.has(nx):
		return false
	var nb: Dictionary = beats[nx]
	var l = nb.get("lead", null)
	if (nb.has("flightplan") and not bool(nb["flightplan"])) or not (l is Dictionary) or String(l.get("mode", "hold")) != "route" or not l.has("to"):
		return false
	var nw = nb.get("waypoint", "")
	if nw is String and (String(nw).begins_with("group:") or String(nw).begins_with("mass:") or String(nw).begins_with("lasers:") or String(nw).begins_with("tracked:")):
		return false
	var vias: Array = l.get("via", []) if l.get("via", []) is Array else []
	var nt := pt(vias[0] if not vias.is_empty() else l["to"])
	var to_n := _flat(_lead_to, nt)
	var me_n := _flat(lead.pos, nt)
	if me_n >= to_n or _flat(lead.pos, _lead_to) < 50.0:
		return false
	var a := Vector2(_lead_to.x - lead.pos.x, _lead_to.z - lead.pos.z)
	var b := Vector2(nt.x - _lead_to.x, nt.z - _lead_to.z)
	if a.length() < 1.0 or b.length() < 1.0:
		return false
	_ovs = rad_to_deg(absf(a.angle_to(b))) > OVERSHOOT_DEG
	if _ovs and _log:
		LogBatch.out("STORY %.1f overshoot: %s's 'to' (%.0f, %.0f) is past %s's (%.0f, %.0f), %.0f m on: moving on rather than turn back %.0f°" % [m.mission_t,
			beat.get("id", ""), _lead_to.x, _lead_to.z, nx, nt.x, nt.z, _flat(lead.pos, _lead_to), rad_to_deg(absf(a.angle_to(b)))])
	return _ovs


## How far a beat's "to" corner may be curved (FlightPlan.route caps): inside its arrive radius.
func _to_cap(bt: Dictionary, l: Dictionary) -> Vector2:
	var u: Dictionary = bt.get("until", {})
	if not u.has("arrive") or float(l.get("stop", 0.0)) > 0.0 or bool(l.get("land", false)) or not (l.get("approach", {}) as Dictionary).is_empty():
		return Vector2.ZERO
	var r := float(u["arrive"])
	return Vector2(minf(FlightPlan.CUT, r * 0.5), r * 0.8)


func _lead_path_build(show := true) -> void:
	_lp.clear()
	_lp.key = _lead_path_key()
	_rt = {}
	_rt_ch = []
	if not (_lead_mode in ["route", "climb", "flee"]):
		return
	var ch := _route_chain()
	var v := _path_v()
	var head := _lead_head()
	var rt := FlightPlan.route(ch[0], ch[3], head, v, ch[5])
	_lp_v = v
	_rt = rt
	_rt_ch = ch
	_lp.build(rt, int(ch[4]), _via.size())
	if _lp.size() >= 2:
		var stops := PackedInt32Array()
		for i in rt["stops"]:
			if i < _lp.size():
				stops.append(i)
		var mk := PackedInt32Array()
		for i in rt["apex"]:
			if i < _lp.size():
				mk.append(i)
		FlightNav.path_check("STORY", String(beat.get("id", "")), _lp.pts, head, v, stops, mk)
	if _log and _lp.size() >= 2:
		LogBatch.out("STORY %.1f lead path: %d points, %.0f m, turns at %.0f m/s r%.0fm, corners [%s]" % [m.mission_t, _lp.size(), _lp.cum[-1], v, float(rt["r"]),
			", ".join(FlightPlan.turns_text(rt["turns"]))])
		if _path_log:
			var q := PackedStringArray()
			for pp in _lp.pts:
				q.append("%.0f,%.0f" % [pp.x, pp.z])
			var raw := PackedStringArray()
			for pp in ch[0]:
				raw.append("%.0f,%.0f" % [pp.x, pp.z])
			LogBatch.out("PATHLOG %.1f %s raw %s | pts %s" % [m.mission_t, beat.get("id", ""), ";".join(raw), ";".join(q)])
	if show:
		_plan_dirty = true
		_plan_push()


## The re-planned route onto the HUD (she re-planned from where she is: the plan shown is redrawn from the same route,
## so the line on the HUD is the line she flies), at most every PLAN_MOVE_S s (the ribbon's rebuild): one held back
## by that goes up as soon as it may (_lead_path_aim, every frame), never left showing an older line.
func _plan_push() -> void:
	if _plan_dirty and m.mission_t - _plan_push_t >= PLAN_MOVE_S:
		_plan_dirty = false
		_plan_push_t = m.mission_t
		_plan_show("re-planned", false, true)


## The speed a lead's route is built for (FlightPlan.route's turns): her leg's pace or what she's doing now,
## whichever is faster, and with BETA in reach at NOE at least the floor she'll be held to (FlightNav.HOT_V).
func _path_v() -> float:
	var v := maxf(_lead_speed, Vector2(lead.vel.x, lead.vel.z).length())
	if lead.noe and nav.hot:
		v = maxf(v, FlightNav.HOT_V)
	return v


## The lead's flat velocity for the route's first turn (FlightPlan.route's head): flying a route, the new
## leg starts with a banked turn off the way she's going, not a snap onto it (the Developer 2026-10-23 #2).
func _lead_head() -> Vector2:
	if not (_lead_mode in ["route", "climb", "flee"]) or _cover:
		return Vector2.ZERO
	return Vector2(lead.vel.x, lead.vel.z)


func _lead_path_key() -> String:
	var k := "%s|%d,%d" % [_lead_mode, roundi(_lead_to.x / 20.0), roundi(_lead_to.z / 20.0)]
	if nav.hg_to != Vector3.INF:
		k += "|hg%d,%d" % [roundi(nav.hg_to.x / 40.0), roundi(nav.hg_to.z / 40.0)]
	for v in _via:
		k += "|%d,%d" % [roundi(v.x / 20.0), roundi(v.z / 20.0)]
	return k


## Where the lead steers for on its curved route (flat), or INF with no path. Pops the vias it's passed.
func _lead_path_aim(speed: float) -> Vector3:
	if _lp.size() < 2:
		return Vector3.INF
	_plan_push()
	if _lead_path_key() != _lp.key or Vector2(lead.vel.x, lead.vel.z).length() > _lp_v * 1.05:
		_lead_path_build()  # (the wave moved a place on it, a via dropped, or she's flying faster than it was built for (the captain's pace): from here on)
		if _lp.size() < 2:
			return Vector3.INF
	var aim := _lp.aim(lead.pos, speed)
	if _lp.far:
		_lead_path_build()  # (the lead was put somewhere else (a scene's start, the cover over): from there)
		aim = _lp.aim(lead.pos, speed)
	for i in _lp.passed:
		_via_pop()
		_lp.key = _lead_path_key()
	return aim


func _plan_start(l: Dictionary) -> void:
	if route == null:
		route = FlightRoute.new("STORY", "the lead")
	route.mode = String(l.get("end", "orbit"))
	_plan_vias = (l.get("via", []) as Array).duplicate()
	_plan_vias_left = _plan_vias.size()
	route.pts = PackedVector2Array()  # (built on the beat's first frame if there's no target yet)
	var tg := _plan_target()
	if tg != Vector3.INF:
		route.target = tg
		_lead_to = _plan_post(tg)
		var v := maxf(float(l.get("speed", 120.0)), Vector2(lead.vel.x, lead.vel.z).length())
		route.build(lead.pos, lead.vel, v, _plan_via_pts(), _lead_to, "%s: the order" % beat.get("id", ""))
	_plan_said = false  # (ORDER PACE: while the order's said she carries on as she was; then the plan again from there)


## The plan's live target: the beat's waypoint (a Laser-class group, the line, a place) or, when the marker is on the
## lead herself, its "to". INF: gone (a dead group's).
func _plan_target() -> Vector3:
	var w = wp_spec()
	if w is String and (String(w).begins_with("lasers:") or String(w).begins_with("tracked:")):
		var ni := int(groups.get(String(w).get_slice(":", 1), -1))
		if ni < 0 or lasers == null or int(lasers.nest_state(ni)[0]) <= 0:
			return Vector3.INF
	if w is String and String(w) == "lead":
		return pt(_lead_spec["to"]) if _lead_spec.has("to") else Vector3.INF
	var q := _waypoint()
	return Vector3(q.x, 0.0, q.z)


## Where the plan ends for a target: the target, or a post `standoff` m off it on her side.
func _plan_post(tg: Vector3) -> Vector3:
	if _op_led() and not _lpst.has("lead_post"):
		# (a maker's mark; on a herd, off its edge: _op_press)
		return FlightNav.ring_post(nav.hg_c, nav.hg_to, _op_sd) if _op_sd >= 0.0 else Vector3(tg.x, 0.0, tg.z)
	if _lpst.has("lead_post"):
		return _lpst["lead_post"]  # (THE LINE POSTS: her own firing position on the line)
	var so := float(_lead_spec.get("standoff", 0.0))
	if kd.live and kd.choice == KillDoctrine.GRIND:
		so = kd.grind_sd  # (THE KILL DOCTRINE's grind: the post closes on the group as the herd's edge allows)
	return FlightNav.ring_post(tg, lead.pos, so) if so > 0.0 else Vector3(tg.x, 0.0, tg.z)


func _plan_via_pts() -> Array:
	var out: Array = []
	for i in range(_plan_vias.size() - _plan_vias_left, _plan_vias.size()):
		out.append(pt(_plan_vias[i]))
	return out


func _plan_move(dt: float) -> void:
	var pq := Hitch.ts()  # (--cpuprof: mission.plan.* sub-sections)
	var tg := _plan_target()
	var dead := tg == Vector3.INF
	if not dead:
		route.target = tg
	if route.target == Vector3.INF:
		route.target = Vector3(lead.pos.x, 0.0, lead.pos.z)  # (no target yet and none now: where she is, never the map's origin)
	var post := _plan_post(route.target)
	_lead_to = post
	var pace := _lead_speed
	var hot := route.hot_check(lead.pos, lead.vel)
	var why := ""
	var d_post := _flat(lead.pos, post)
	if kd.active() and kd.choice != KillDoctrine.GRIND and route.mode == "orbit" and not route.orbiting and d_post < KillDoctrine.STRIKE_ORBIT_R:
		route.start_orbit(lead.pos, lead.vel, maxf(pace, FlightNav.HOT_V))  # (THE KILL DOCTRINE's strike: the runs over the group start now)
	var on_legs := route.mode == "post" and (d_post < FlightNav.RING_NOE_R or (not lead.noe and d_post < FlightNav.RING_NOE_R + 140.0))
	if on_legs and kd.live and kd.choice == KillDoctrine.GRIND:
		# (THE KILL DOCTRINE's grind: off the deck in jump mode onto her post, low on the units; the post closes on the
		# group or gives ground (KillDoctrine.grind_tick); her flight round her on its flanks)
		if lead.noe:
			LogBatch.out("STORY %.1f plan: the lead into jump mode for the grind (%s, %.0f m from her post, %.0f m off the group)" % [m.mission_t, beat.get("id", ""), d_post, kd.grind_sd])
		lead.noe = false
		var tg_ := Vector3(post.x - lead.pos.x, 0.0, post.z - lead.pos.z)
		var sg := minf(KillDoctrine.GRIND_V, maxf(tg_.length() - 5.0, 0.0) * 0.6)
		nav.steer(tg_.normalized() if tg_.length() > 0.5 else Vector3.ZERO, sg, tg_.length(), dt, false, INF, "dir")
		_lead_why(dt, "GRINDING: PUSHING IN")
		_plan_audit(dt, Vector3.INF if dead else route.built_end, dead)
		return
	if on_legs:
		# (her post in the fight: down onto the legs and in to it; the post moves with its target)
		if lead.noe:
			LogBatch.out("STORY %.1f plan: the lead down on the legs at her post (%s, %.0f m)" % [m.mission_t, beat.get("id", ""), d_post])
		lead.noe = false
		var tp := Vector3(post.x - lead.pos.x, 0.0, post.z - lead.pos.z)
		var sp := minf(pace, maxf(tp.length() - 10.0, 0.0) * 0.6)
		# (she comes off the route at 100 m/s: her turn capped as on it, slow enough to make the post; uncapped it was
		# up to 7.4 g when the post had just moved to her side: HERD AUDIT FAIL, the Play update of 2026-12-11)
		nav.steer(tp.normalized() if tp.length() > 0.5 else Vector3.ZERO, nav.turn_speed(tp, sp), tp.length(), dt, true, INF, "dir")
		_lead_why(dt, "ON THE LEGS: INTO THE FIGHT")
		_plan_audit(dt, Vector3.INF if dead else route.built_end, dead)
		return
	if not lead.noe and not OrderPace.pending(_order_tk):
		lead.noe = true
	var land := route.mode == "land" and not hot
	if route.mode == "land" and hot:
		route.mode = "orbit"  # (BETA in reach: she won't set down among them; she waits round it at speed)
		why = "ORBITING: BETA AT THE LANDING"
	var want_v := maxf(pace, FlightNav.HOT_V) if hot else pace
	pq = Hitch.lap2("mission.plan.target", pq)
	var st := route.stale(post, lead.pos, Vector2(lead.vel.x, lead.vel.z).length())
	if not _plan_said:
		_plan_said = true
		if route.off_plan(lead.pos) > 30.0:
			st = "the order's been said"  # (she carried on while it was: from where she is now)
	if st != "":
		# (her plan again from where she is and the way she's going: the vias still ahead, the target where it is now)
		var left := 0
		for i in route.marks.size() - 1:
			if route.cum[route.marks[i]] > route.path.s + 5.0:
				left += 1
		_plan_vias_left = mini(_plan_vias_left, left)
		route.build(lead.pos, lead.vel, maxf(want_v, Vector2(lead.vel.x, lead.vel.z).length()), _plan_via_pts(), post, "%s: %s" % [beat.get("id", ""), st])
		_plan_update("the plan moved", true)
	else:
		route.shift_end(post)
	pq = Hitch.lap2("mission.plan.build", pq)
	var aim := route.aim(lead.pos, lead.vel, want_v)
	pq = Hitch.lap2("mission.plan.aim", pq)
	var to := Vector3(aim.x - lead.pos.x, 0.0, aim.z - lead.pos.z)
	var speed := want_v
	var end_d := INF
	if land:
		var cap_end := sqrt(2.0 * FlightNav.STOP_A * maxf(d_post - 15.0, 0.0)) + 3.0
		if cap_end < speed:
			speed = cap_end
			why = "EASING IN: THE LEG ENDS HERE"
		end_d = d_post
		if d_post < 60.0:
			lead.noe = false
	if route.orbiting and why == "":
		why = "ORBITING: WAITING AT SPEED"
	nav.steer(to.normalized() if to.length() > 0.5 else Vector3.ZERO, speed, minf(to.length(), d_post + 1.0) if land else maxf(to.length(), 1.0), dt, true, end_d, "vel")
	pq = Hitch.lap2("mission.plan.steer", pq)
	_lead_why(dt, why if speed < maxf(pace * 0.75, 20.0) or route.orbiting else "")
	audit.pace(dt, lead, d_post, why, not land and not route.orbiting, String(beat.get("id", "")))
	_plan_audit(dt, Vector3.INF if dead else post, dead)


## The plan's audit feeds (FlightNav's, the one set): FOLLOW (how far off the plan she is, not while orbiting its end or
## down on the legs at her post) and the plan's PLACE (its end on the live target; a dead target's waypoint gone at once).
func _plan_audit(dt: float, live: Vector3, dead: bool) -> void:
	if not FlightNav.audit_on:
		return
	nav.off_route = route.off_plan(lead.pos) if not route.orbiting and lead.noe else INF
	FlightNav.place_plan_sample(dt, String(beat.get("id", "")), route.built_end, live, dead)


func _plan_allowed() -> bool:
	if not bool(data.get("flightplan", true)) or _cover or not p.alive:
		return false
	if _plan_cue is bool:
		return _plan_cue and _lead_mode in ["route", "climb", "flee", "plan"]
	return _lead_mode in ["route", "plan"]


## A plan waypoint's name on the HUD (see the header).
func _plan_label(v, bt: Dictionary) -> String:
	var id := String(bt.get("id", ""))
	if _op_led() and is_same(bt, beat):
		return String(op_mark.get("marker_label", ""))
	if v is String and String(v) == "@waypoint" and String(bt.get("marker_label", "")) != "":
		return String(bt["marker_label"])  # (THE ONE POINT: named as the marker it ends on)
	if String(bt.get("plan_label", "")) != "":
		return String(bt["plan_label"])  # (a beat's own name for its point: REFUGEE (NEW)'s dash, "MINATO" not "DEPART")
	if v is String:
		var s := String(v)
		var cfg: Dictionary = data.get("plan_labels", {})
		if cfg.has(s):
			return String(cfg[s])
		var place: Dictionary = data.get("markers", {}).get("places", {}).get(s, {})
		if place.has("label"):
			return String(place["label"])
		if s == "home" or s.begins_with("rtb") or id.begins_with("rtb"):
			return "RTB"
		if s == "start_heading":
			return "DEPART"
		return s.replace("_", " ").to_upper()
	# (a modular sortie's place: coordinates by now; named by what the beat's for)
	if id.begins_with("rtb") or id.ends_with("_recall"):
		return "RTB"
	if id.contains("divert"):
		return "ALT LZ"
	match String(bt.get("stage", "")):
		"start":
			return "DEPART"
		"front", "extra":
			return "THE LINE"
		"push":
			return "PUSH"
		"find":
			return "LASERS" if id.ends_with("_found") or id.ends_with("_fix") or id in ["find_exact", "find_tracked"] else "SEARCH"
		"arty", "kill":
			return "LASERS"
		"exit":
			if id == "exit_hold":
				return "THE LINE"
			return "SAFE LINE" if id in ["exit_bomb", "exit_comp"] else "LZ"
	return ""


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
