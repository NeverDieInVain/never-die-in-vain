class_name StoryFront
extends RefCounted
## Story Mission 2 (data/missions/story_02.json, "THE MINAMIDA LINE"): the story sequencer's
## front-line extras, kept apart so scripts/story.gd only calls in (as with scripts/tutorial.gd).
##   setup  the story's "laser_far" block: the far Laser-class horizon rule (LaserNet.far_from,
##          far_elev, earth_k; the reasoning is in the mission's own _doc)
##   cues   [t, "army_loss", {"group": allies group, "n": vehicles} | {"at": place, "r": m,
##             "sections": n, "guns": n}]   scripted losses the army takes in front of the wing:
##             vehicles of an allies group go up; the trench sections / emplacements of the line
##             nearest a place are overrun (their soldiers fall, the guns burn)
##          [t, "mop_up", group, s]        the army finishes off what's left of a BETA group over
##                                         s seconds (the stragglers out in the wire)
##          [t, "beta_speed", k]           the BETA's pace from here (Swarm.set_speed_k)
##          [t, "dist_call", group, place, m, line(, "urgent")]  said once, the moment the
##                                         group's nearest living BETA is within m of the place
##                                         ("four kilometres to the line!"); looked at twice a second
##          [t, "dist_call_off"(, group)]  the distance calls still waiting (for that group) are dropped
##          [t, "mark", id]                remember an ending (the line held clean, or breached)
##          [t, "end_marked", s]           end with the remembered ending (debrief s later)
##          [t, "say_marked", {ending: line}]  the line for the remembered ending (queued)
##          [t, "holo", on]               the objective in the world and on the minimap (the story's
##                                         "holo": scripts/objective_holo.gd) fades in / out
##          [t, "front_life", on | "wind"] the front alive behind and round the line (the story's
##                                         "front_life": scripts/front_life.gd: the corps' guns, rocket
##                                         trucks, the posts' tracers, flares; cosmetic): on, off, dying down
##          [t, "army_net", "on" | "siege" | "calm" | "off"]  the line's own net faint under the radio
##                                         (the story's "army_net": ArmyNet over its takes): each soldier the
##                                         line loses and each vehicle that goes up a chance of a transmission
##                                         (screams and words); siege: it keeps coming; calm: back to deaths only
##          [t, "army_net", "fleet", gap_k?]  the fleet's channels instead (ArmyNet.fleet: ships' captains, the
##                                         CIC, the air boss and deck, landing-craft control, the A-6s), a
##                                         steady bed; the story needs no "army_net" of its own (one's made),
##                                         and it works before the beats run (CarrierStart's "deck" cues)
##          [t, "army_net", "army" | "beach" | "hive"]  back to the army's takes (ArmyNet.army), in that
##                                         context ("army": the plain ones only), paced by deaths again
##   beat   "chase": {"group", "behind": m} the lead's route point is kept `behind` m behind the
##                                         group's columns (they roll on; the flight gets round
##                                         onto their backs)
##          "chase" "round": "west"        the lead goes round that end of the group first (a point off
##                                         its end, level with its rear) rather than across its front
##          "live": {"group", "line", "goal"}  the objective key counts down: the group's nearest to the
##                                         line (the story's "lines") and how far it's been thinned of the goal
##                                         ("RED LINE 2.4 KM  -  THINNED 23/60%")
##          "watch_post": true             (with "watch") the test pilot stands on its perimeter post (ME)
##          "leash": true                  (story.gd) the follow calls and the slave override
##                                         hold in a "hold" beat too: the wing is held back
##   until  "past_line": [group(s), line, next beat]  any of the group alive past the line (a name in the
##                                         story's "lines": [[x, z], ...] west to east across a front
##                                         facing north: past = south of it), looked at twice a second
##          "near_line": [group(s), place, m(, next beat)]  any of the group alive within m of
##                                         the place (to the 4th element if given, else "next")
##          "facing": [group, deg]         the player is in jump mode (not NOE) and faces the group
##                                         (its formations' middle) within deg: come about done
##   pilot  "watch": the --auto=story test pilot stands by the lead on the overwatch, facing the
##          beat's waypoint (what the wing is watching)
##          "comeabout": out of NOE into the hover, swung round onto the beat's waypoint
## Tests: --ceilmap prints the far Laser-class ceiling (feet AGL, upright and NOE) on a grid over
## the line and the fight area once the sites are placed (CEILMAP lines), then quits.
## --story-shots=<beat>:<s>,... queues a screenshot (main.gd --shots=<dir>) s seconds into
## each of those beats (printed as STORY SHOT).
## Disabled with nobody to pick up: the story's "disabled" block's recover_s: the player's
## machine down (or jump units gone) and still in it, no BETA within 300 m, the wing over it, for
## that long: Zero-1 calls the recovery (recover line) and the story ends R (no soft-lock in a
## machine that can't fly home).

const PILOT_MODES := ["watch", "comeabout"]
const ObjectiveHolo := preload("res://scripts/objective_holo.gd")
const FrontLife := preload("res://scripts/front_life.gd")

static var _mop := {}  # group -> [creatures left to finish, s left, cd]
static var _near_t := 0.0
static var _near_hit := {}  # until key -> bool (looked at twice a second)
static var _rec_t := 0.0
static var _rec_said := false
static var _calls: Array = []  # [group, place, m, line, urgent]
static var _call_t := 0.0
static var mark := ""
static var _shots: Array = []  # [beat, s] still to take (--story-shots)
static var _ceil_t := 0.0
static var _ceilmap := 0  # --ceilmap: ticks till the map is printed (0 off)
static var holo = null  # the objective in the world (scripts/objective_holo.gd)
static var front = null  # the front alive (scripts/front_life.gd)
static var net: ArmyNet = null  # the line's own net under the radio
static var _lost_seen := -1  # Defences.stats soldiers_lost last looked at
static var _imp_t := 0.0
static var _live_t := 0.0
static var _rounded := false  # (chase "round": the turn point off the front's end is behind us)


static func setup(s: Story) -> void:
	ArmyNet.pool_for(["~"])  # (the radio folder listed now, while loading: not when a beat's "army_net" first starts one)
	ArmyNet.pool_for(["fn_"])  # (and the two pools the "army_net" cue makes its own net from: worked out now, cached)
	ArmyNet.pool_for(["an_f_", "an_m_"])
	_mop = {}
	_near_t = 0.0
	_near_hit = {}
	_rec_t = 0.0
	_rec_said = false
	_calls = []
	_call_t = 0.0
	mark = ""
	_shots = []
	_ceilmap = 30 if "--ceilmap" in OS.get_cmdline_user_args() else 0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--story-shots="):
			for q in a.substr(14).split(","):
				_shots.append([q.get_slice(":", 0), float(q.get_slice(":", 1)) if ":" in q else 1.0])
	_lost_seen = -1
	_imp_t = 0.0
	_live_t = 0.0
	holo = null
	front = null
	net = null
	var hs: Dictionary = s.data.get("holo", {})
	if not hs.is_empty():
		holo = ObjectiveHolo.new()
		s.m.world_root.add_child(holo)
		holo.setup(s.m, hs, line_of(s, hs.get("line", [])))
	var fl: Dictionary = s.data.get("front_life", {})
	if not fl.is_empty() and not ("--no-frontlife" in OS.get_cmdline_user_args()):
		front = FrontLife.new()
		s.m.world_root.add_child(front)
		front.setup(s, fl, {})
		front.on = bool(fl.get("on", false))
	var an: Dictionary = s.data.get("army_net", {})
	if not an.is_empty() and s.radio != null:
		var pool := ArmyNet.pool_for(an.get("takes", ["an_", "death_"]), an.get("ctx", ArmyNet.ctx_of_zone(Terrain.zone)))
		if not pool.is_empty():
			net = ArmyNet.new(s.radio, pool)
			s.add_child(net)
			net.on = bool(an.get("on", false))
			net.gap_k = float(an.get("gap_k", 1.0))
			net.siege_death_p = float(an.get("siege_death_p", ArmyNet.SIEGE_DEATH_P))
			if Game.allies != null:
				Game.allies.unit_destroyed.connect(func(_u): if net != null and is_instance_valid(net): net.death(true))
			if s._log:
				LogBatch.out("STORY army net: %d takes (%d death screams)" % [pool.size(), pool.filter(func(x): return String(x).begins_with("death_")).size()])
	var lf: Dictionary = s.data.get("laser_far", {})
	if not lf.is_empty():
		s.lasers.far_from = float(lf.get("from", 8000.0))
		s.lasers.far_elev = deg_to_rad(float(lf.get("min_elev_deg", 0.0)))
		s.lasers.earth_k = float(lf.get("earth_k", 1.0))
		s.lasers.max_range = float(lf.get("range", LaserNet.EFFECTIVE_RANGE))  # (a story's far nest that reaches further)


## Skipped to a beat (--beat, a debug scene): the front's standing cues of the beats before it, as a
## playthrough would have left them (the front alive or not, the objective holo; the net stays quiet).
static func skip_to(s: Story, id: String) -> void:
	var last := {}
	for i in maxi(s.order.find(id), 0):
		for c in s.beats[s.order[i]].get("cues", []):
			if String(c[1]) in ["front_life", "holo"]:
				last[String(c[1])] = c
	for k in last:
		cue(s, last[k])


static func cue(s: Story, c: Array) -> bool:
	match String(c[1]):
		"army_loss":
			_army_loss(s, c[2])
		"mop_up":
			var left: Array = []
			for b in s.swarm.nest_blobs(int(s.groups[String(c[2])])):
				for cr in b["creatures"]:
					if Swarm.balive(cr):
						left.append(cr)
			_mop[String(c[2])] = [left, float(c[3]) if c.size() > 3 else 8.0, 0.0]
		"beta_speed":
			s.swarm.set_speed_k(float(c[2]))
		"dist_call":
			_calls.append([String(c[2]), s.pt(c[3]), float(c[4]), String(c[5]), c.size() > 6 and String(c[6]) == "urgent"])
		"dist_call_off":
			# [t, "dist_call_off"(, group)]: the distance calls still waiting (for that group) are dropped:
			# the fight's moved past them ("two kilometres to the line!" after the charge is thinned or
			# already in the trench is nonsense)
			for i in range(_calls.size() - 1, -1, -1):
				if c.size() < 3 or String(_calls[i][0]) == String(c[2]):
					_calls.remove_at(i)
		"mark":
			# (its case label had gone missing in a merge, its body left under dist_call_off: every "mark"
			# was an unknown cue, so a breached line still got ending A's thanks and debrief)
			mark = String(c[2])
		"say_marked":
			var id := String((c[2] as Dictionary).get(mark if mark != "" else "A", ""))
			if id != "":
				s._queue_line(id, 0.0, false)
		"holo":
			if holo != null:
				holo.show_holo(bool(c[2]))
				if s._log:
					LogBatch.out("STORY %.1f objective holo %s" % [s.m.mission_t, "on" if bool(c[2]) else "off"])
		"front_life":
			if front != null:
				if c[2] is String and String(c[2]) == "wind":
					front.wind_down()
				else:
					front.on = bool(c[2])
		"army_net":
			if net == null and String(c[2]) in ["fleet", "army"] and s.radio != null:
				# (the story has no army net of its own: the fleet's channels, or (THE SEAWALL, 2026-11-05) the army's general
				# takes: the soldiers on the wall and the batteries under it, a bed of their voices through the siege)
				net = ArmyNet.new(s.radio, ArmyNet.pool_for(["fn_"] if String(c[2]) == "fleet" else ["an_f_", "an_m_"]))
				s.add_child(net)
				if Game.allies != null:
					Game.allies.unit_destroyed.connect(func(_u): if net != null and is_instance_valid(net): net.death(true))
			if net != null:
				match String(c[2]):
					"fleet":
						net.fleet()
						if c.size() > 3:
							net.gap_k = float(c[3])  # (its pace: x the gap, ArmyNet.FLEET_GAP_K by default)
					"army", "beach", "hive":
						net.army([] if String(c[2]) == "army" else [String(c[2])])
					"on":
						net.on = true
						net.poke()
					"siege":
						net.on = true
						net.siege()
					"calm":
						net.sieged = false
					"off":
						net.stop()
		"end_marked":
			s._cue([s.beat_t, "end", mark if mark != "" else "A", float(c[2]) if c.size() > 2 else 8.0])
		_:
			return false
	return true


static func _army_loss(s: Story, spec: Dictionary) -> void:
	var lost := []
	if spec.has("group") and Game.allies != null:
		var n := int(spec.get("n", 99))
		for g in Game.allies.groups:
			if String(g["name"]) != String(spec["group"]):
				continue
			for u in g["units"]:
				if n <= 0:
					break
				if u.alive:
					Game.allies._destroy(u, "story")
					n -= 1
					lost.append(u.type)
	var d = Game.defences
	if spec.has("at") and d != null:
		var at := s.pt(spec["at"])
		var r := float(spec.get("r", 250.0))
		# The trench sections nearest the place: every soldier in them falls.
		var secs: Array = []
		for i in d.s_pos.size():
			var q: Vector3 = d.s_pos[i]
			var dd := s._flat(q, at)
			if dd < r and d.s_alive[i] > 0:
				secs.append([dd, i])
		secs.sort_custom(func(a, b): return a[0] < b[0])
		for k in mini(int(spec.get("sections", 0)), secs.size()):
			var si: int = secs[k][1]
			d._lose(si, d.s_alive[si])
			lost.append("section %d" % si)
		# The emplacements nearest it burn.
		var gs: Array = []
		for i in d.g_pos.size():
			var dd := s._flat(d.g_pos[i], at)
			if dd < r and d.g_alive[i] == 1 and Defences.KINDS[d.g_kind[i]] in ["hmg", "autocannon", "mortar", "pillbox", "bunker"]:
				gs.append([dd, i])
		gs.sort_custom(func(a, b): return a[0] < b[0])
		for k in mini(int(spec.get("guns", 0)), gs.size()):
			d._destroy(gs[k][1])
			lost.append(Defences.KINDS[d.g_kind[gs[k][1]]])
	if s._log:
		LogBatch.out("STORY %.1f army loss: %s" % [s.m.mission_t, str(lost)])


static func until(s: Story, u: Dictionary, to: String) -> String:
	if u.has("facing") and s.p.phase == "mech" and not s.p.noe:
		var q: Array = u["facing"]
		var c := Vector3.ZERO
		var n := 0
		for b in s.swarm.nest_blobs(int(s.groups[String(q[0])])):
			c += b["pos"]
			n += 1
		if n > 0:
			c /= n
			var want := atan2(-(c.x - s.p.pos.x), -(c.z - s.p.pos.z))
			if absf(rad_to_deg(angle_difference(s.p.yaw, want))) <= float(q[1]):
				if s._log:
					LogBatch.out("STORY %.1f come about: facing %s (%.0f deg off)" % [s.m.mission_t, q[0], absf(rad_to_deg(angle_difference(s.p.yaw, want)))])
				return to
	if u.has("past_line"):
		var q: Array = u["past_line"]
		var key := str(q)
		if _near_t <= 0.0 or not _near_hit.has(key):
			_near_t = 0.5
			_near_hit[key] = _ahead_of(s, q[0], line_of(s, q[1])) <= 0.0
		if bool(_near_hit.get(key, false)):
			if s._log:
				LogBatch.out("STORY %.1f %s past the line %s (%.0f%% of it still alive)" % [s.m.mission_t, str(q[0]), str(q[1]), s._alive_fraction(q[0]) * 100.0])
			return String(q[2]) if q.size() > 2 else to
	if u.has("near_line"):
		var key := str(u["near_line"])
		if _near_t <= 0.0 or not _near_hit.has(key):
			_near_t = 0.5
			var q: Array = u["near_line"]
			var at := s.pt(q[1])
			var r := float(q[2])
			var hit := false
			for g in (q[0] if q[0] is Array else [q[0]]):
				for b in s.swarm.nest_blobs(int(s.groups[String(g)])):
					if b.get("asleep", false):
						continue
					if float(s._nearest_of(b, at)[0]) < r:
						hit = true
						break
			_near_hit[key] = hit
		if bool(_near_hit.get(key, false)):
			if s._log:
				LogBatch.out("STORY %.1f %s within %.0f m of %s" % [s.m.mission_t, str(u["near_line"][0]), float(u["near_line"][2]), str(u["near_line"][1])])
			return String(u["near_line"][3]) if (u["near_line"] as Array).size() > 3 else to
	return ""


static func tick(s: Story, dt: float) -> void:
	_near_t -= dt
	# The lead keeps behind the columns it's chasing.
	var ch: Dictionary = s.beat.get("chase", {})
	if ch.is_empty():
		_rounded = false
	if not ch.is_empty() and s._lead_mode in ["route", "flee"]:
		var c := Vector3.ZERO
		var back := Vector3.ZERO
		var n := 0
		for b in s.swarm.nest_blobs(int(s.groups[String(ch["group"])])):
			c += b["pos"]
			back += b.get("column", Vector3(0, 0, -1))
			n += 1
		if n > 0:
			c /= n
			back = back.normalized() if back.length() > 0.01 else Vector3(0, 0, -1)
			s._lead_to = Vector3(c.x, 0, c.z) + back * float(ch.get("behind", 700.0))
			if String(ch.get("round", "")) == "near":
				# (columns rolling any way (THE CAPTAIN'S WING's charge, its places mirrored and on any
				# zone): round the end of the group nearest the lead, in the group's own frame (its
				# columns' back and their side), level with its tail ("tail": the columns' length
				# behind their heads), "clear" m off its side, before cutting in behind it. Never across
				# the columns' flank.)
				var sd := Vector3(-back.z, 0, back.x)
				var lp := Vector3(s.lead.pos.x, 0, s.lead.pos.z)
				var sgn := 1.0 if (lp - Vector3(c.x, 0, c.z)).dot(sd) >= 0.0 else -1.0
				var side_end := 0.0
				var rear := 0.0
				for b in s.swarm.nest_blobs(int(s.groups[String(ch["group"])])):
					var off: Vector3 = Vector3(b["pos"].x - c.x, 0, b["pos"].z - c.z)
					side_end = maxf(side_end, off.dot(sd) * sgn)
					rear = maxf(rear, off.dot(back))
				rear += float(ch.get("tail", 0.0))
				if (lp - Vector3(c.x, 0, c.z)).dot(back) < rear + 60.0 and not _rounded:
					var corner := Vector3(c.x, 0, c.z) + back * (rear + 150.0) + sd * sgn * (side_end + float(ch.get("clear", 400.0)))
					corner.y = Terrain.height(corner.x, corner.z)
					if s._via.is_empty() and s._flat(lp, corner) < 130.0:
						_rounded = true
					else:
						s._via = [corner]
						s._via_src = [[corner.x, corner.z]]
				elif not s._via.is_empty():
					_rounded = true
					s._via.clear()
					s._via_src.clear()
			elif ch.has("round"):
				# (a broad front: round its end, level with its rear, before cutting across behind it)
				var west := String(ch["round"]) == "west"
				var end_x := INF if west else -INF
				var rear := -INF
				for b in s.swarm.nest_blobs(int(s.groups[String(ch["group"])])):
					var bp: Vector3 = b["pos"]
					end_x = minf(end_x, bp.x - float(b["rx"])) if west else maxf(end_x, bp.x + float(b["rx"]))
					rear = maxf(rear, (bp - c).dot(back) + float(b["rz"]))
				var lp := Vector3(s.lead.pos.x, 0, s.lead.pos.z)
				if (lp - Vector3(c.x, 0, c.z)).dot(back) < rear + 60.0 and not _rounded:
					# (a turn point on the way (story _via: the beat's "arrive" waits for it), kept off
					# the end as the front rolls on; passed within 120 m)
					var corner := Vector3(c.x, 0, c.z) + back * (rear + 150.0)
					corner.x = end_x + (-1.0 if west else 1.0) * float(ch.get("clear", 500.0))  # (off its end)
					corner.y = Terrain.height(corner.x, corner.z)
					if s._via.is_empty() and s._flat(lp, corner) < 130.0:
						_rounded = true  # (it's been and gone)
					else:
						s._via = [corner]
						s._via_src = [[corner.x, corner.z]]
				elif not s._via.is_empty():
					_rounded = true
					s._via.clear()
					s._via_src.clear()
	_front_tick(s, dt)
	# The army finishing off what's left out in the wire.
	for g in _mop.keys():
		var mp: Array = _mop[g]
		mp[1] = float(mp[1]) - dt
		mp[2] = float(mp[2]) - dt
		if float(mp[2]) > 0.0:
			continue
		mp[2] = 0.25
		var left: Array = mp[0]
		var k := maxi(1, ceili(left.size() * 0.25 / maxf(float(mp[1]), 0.25)))
		while k > 0 and not left.is_empty():
			var cr: Dictionary = left.pop_back()
			if Swarm.balive(cr):
				s.swarm.hit(cr, 9999.0, Vector3.ZERO, 0)
				k -= 1
		if left.is_empty():
			_mop.erase(g)
	_recover(s, dt)
	if s._fieldlog and String(s.beat.get("id", "")) in ["behind", "comeabout", "intercept", "thinned", "breach"]:
		_ceil_t -= dt
		if _ceil_t <= 0.0:
			_ceil_t = 2.0
			var L: LaserNet = s.lasers
			LogBatch.out("CEIL %.0f %s  agl %.0f  %s  ceiling %.0f m AGL  margin %+.0f  level %d" % [s.m.mission_t, s.beat.get("id", ""), s.p.agl,
				"NOE" if s.p.noe else ("HOVER" if s.p.hover else "LEGS"), L.ceiling - s.p.ground_h, L.margin, L.level])
	if _ceilmap > 0:
		_ceilmap -= 1
		if _ceilmap == 0:
			_print_ceilmap(s)
	for i in range(_shots.size() - 1, -1, -1):
		if String(s.beat.get("id", "")) == String(_shots[i][0]) and s.beat_t >= float(_shots[i][1]):
			LogBatch.out("STORY SHOT %s+%.0f at %.1f" % [_shots[i][0], float(_shots[i][1]), s.m.mission_t])
			s.m.shot_times.push_front(s.m.mission_t)
			_shots.remove_at(i)
	_call_t -= dt
	if not _calls.is_empty() and _call_t <= 0.0:
		_call_t = 0.5
		for i in range(_calls.size() - 1, -1, -1):
			var cl: Array = _calls[i]
			var best := INF
			for b in s.swarm.nest_blobs(int(s.groups[String(cl[0])])):
				if not b.get("asleep", false):
					best = minf(best, float(s._nearest_of(b, cl[1])[0]))
			if best < float(cl[2]):
				_calls.remove_at(i)
				if s._log:
					LogBatch.out("STORY %.1f %s %.0f m from the line: %s" % [s.m.mission_t, cl[0], best, cl[3]])
				if bool(cl[4]):
					s._say(String(cl[3]), true)
				else:
					s._queue.insert(0, [s.m.mission_t, String(cl[3]), false, s.m.mission_t + 8.0])


## The player down in a machine that will never fly home, the fight gone from round them, the
## wing over them: recovered (ending R).
static func _recover(s: Story, dt: float) -> void:
	var dd: Dictionary = s.data.get("disabled", {})
	var p: PilotMech = s.p
	if not dd.has("recover_s") or s.ending != "" or not s._cover or not p.alive or p.phase != "mech" or not (p.downed or p.jump_lost):
		_rec_t = 0.0
		return
	if not Scan.near(s.swarm, p.pos, 300.0).is_empty():
		_rec_t = 0.0
		return
	_rec_t += dt
	if _rec_t < float(dd["recover_s"]):
		return
	if not _rec_said:
		_rec_said = true
		var line := String(dd.get("recover", ""))
		if line != "" and s.radio.EVENTS.has(line):
			s._say(line, true)
		if s._log:
			LogBatch.out("STORY %.1f Four's machine recovered where it lies (%.0f s clear): ending R" % [s.m.mission_t, _rec_t])
		var lr = Game.last_resort
		if lr != null:
			lr.breach_hold = true  # (nothing on the hull now and the wing over it: it holds till they're there)
			lr.breach = maxf(lr.breach, 5.0)
		s.hud.objective = "RECOVERED"
		s.hud.objective_key = "THE WING HOLDS OVER YOU TILL THE RECOVERY TEAM ARRIVES"
		s.ending = "R"
		s._end_t = float(dd.get("end_s", 9.0))


## A named line of the story's "lines" (or the points themselves): [[x, z], ...].
static func line_of(s: Story, v) -> Array:
	if v is String:
		return s.data.get("lines", {}).get(String(v), [])
	return v if v is Array else []


## How far the group's foremost (alive) is still short of the line (m, along z: the line faces north
## and runs west to east; <= 0: past it). INF: none alive. Twice a second at most (its callers).
static func _ahead_of(s: Story, group, pts: Array) -> float:
	if pts.size() < 2:
		return INF
	var best := INF
	for g in (group if group is Array else [group]):
		for b in s.swarm.nest_blobs(int(s.groups[String(g)])):
			if b.get("asleep", false):
				continue
			var base: Vector3 = b["pos"]
			for c in b["creatures"]:
				if not Swarm.balive(c):
					continue
				var w: Vector3 = Swarm.bpos(c) if Swarm.bdet(c) else base + Swarm.boff(c)
				best = minf(best, _line_z(pts, w.x) - w.z)
	return best


## The line's z at x (straight on past its ends).
static func _line_z(pts: Array, x: float) -> float:
	var n := pts.size()
	var i := 0
	while i < n - 2 and x > float(pts[i + 1][0]):
		i += 1
	var a: Array = pts[i]
	var b: Array = pts[i + 1]
	var k := (x - float(a[0])) / maxf(float(b[0]) - float(a[0]), 0.001)
	return lerpf(float(a[1]), float(b[1]), k)


## The front's living extras: each soldier the line loses a chance on its net; the corps' shells
## walked onto the BETA that are up; the objective key's countdown.
static func _front_tick(s: Story, dt: float) -> void:
	if net != null and net.on and Game.defences != null:
		var lost := int(Game.defences.stats.get("soldiers_lost", 0))
		if _lost_seen < 0:
			_lost_seen = lost
		elif lost > _lost_seen:
			for i in mini(lost - _lost_seen, 3):
				net.death()
			_lost_seen = lost
	_imp_t -= dt
	if front != null and front.on and _imp_t <= 0.0:
		_imp_t = 2.0
		var rows: Array = []
		for g in s.data.get("front_life", {}).get("follow", []):
			if not s.groups.has(String(g)):
				continue
			for b in s.swarm.nest_blobs(int(s.groups[String(g)])):
				if b.get("asleep", false) or not s._alive_fraction(String(g)) > 0.05:
					continue
				rows.append([Vector3((b["pos"] as Vector3).x, 0, (b["pos"] as Vector3).z), float(b["rx"]) * 1.1])
		front.set_impact(rows)
	var lv: Dictionary = s.beat.get("live", {})
	_live_t -= dt
	if not lv.is_empty() and _live_t <= 0.0 and not s._cover and s.ending == "":  # (not over Four disabled's own keys)
		_live_t = 0.5
		var ahead := _ahead_of(s, lv["group"], line_of(s, lv.get("line", "")))
		var thinned := 1.0 - s._alive_fraction(lv["group"])
		var goal := 1.0 - float(lv.get("goal", 0.4))
		if ahead < INF:
			s.hud.objective_key = "RED LINE %.1f KM  -  THINNED %d/%d%%" % [maxf(ahead, 0.0) / 1000.0, roundi(thinned * 100.0), roundi(goal * 100.0)]


static func autopilot(s: Story, a: Dictionary, mode: String) -> Dictionary:
	var p: PilotMech = s.p
	match mode:
		"comeabout":
			a["noe"] = false
			a["fire"] = false
			if not p.hover and p.agl < 30.0:
				a["jump"] = p.grounded or (p._leg_air and p.vel.y < 9.0 and p.vel.y > 0.0)
			var to: Vector3 = s.hud.waypoint - p.pos
			a["turn"] = clampf(wrapf(atan2(-to.x, -to.z) - p.yaw, -PI, PI), -0.6, 0.6)
		"watch":
			# Beside the lead, on the legs, guns quiet, eyes on what the wing is watching.
			var tw: Vector3 = s.hud.waypoint - s.lead.pos
			tw.y = 0.0
			var spot := s.lead.pos + (tw.normalized() * 70.0 if tw.length() > 1.0 else Vector3.ZERO)  # (out in front of the wing: a clear view)
			if bool(s.beat.get("watch_post", false)) and s.points.has("post"):
				spot = s.points["post"]  # (its own post on the perimeter, with the wing)
			var d := s._flat(p.pos, spot)
			a["fire"] = false
			if d > 220.0:
				a["noe"] = true
				a["w"] = 1.0 if Vector2(p.vel.x, p.vel.z).length() < clampf(d * 0.3, 20.0, 90.0) else 0.0
				a["descend"] = p.agl > 16.0
				var to := spot - p.pos
				a["turn"] = clampf(wrapf(atan2(-to.x, -to.z) - p.yaw, -PI, PI), -0.6, 0.6)
			else:
				a["noe"] = false
				if p.hover and p.agl < 6.0:
					p.set_hover(false)
				a["w"] = 1.0 if d > 40.0 else 0.0
				var look: Vector3 = s.hud.waypoint if d <= 40.0 else spot
				var to := look - p.pos
				a["turn"] = clampf(wrapf(atan2(-to.x, -to.z) - p.yaw, -PI, PI), -0.6, 0.6)
	if s.hud.results.size() > 0 and s.m.quit_at <= 0.0:
		s.m.quit_at = s.m.mission_t + 6.0
	return a


## --ceilmap: the far ceiling over the line (z 6800) and the fight area (z 0-5000), feet above
## the ground for an upright (hovering) and an NOE machine, and how high an upright one can hover
## before the exposure warning (MARGIN_EXPOSURE under the ceiling).
static func _print_ceilmap(s: Story) -> void:
	var L: LaserNet = s.lasers
	LogBatch.out("CEILMAP sites %d (far_from %.0f, elev %.3f deg, k %.3f)" % [L.sites.size(), L.far_from, rad_to_deg(L.far_elev), L.earth_k])
	var up := LaserNet.body_top(0.0)
	var noe := LaserNet.body_top(1.0)
	for z in [6850, 5000, 4000, 3000, 2000, 1000, 0]:
		var row := "CEILMAP z %5d:" % z
		var lo := INF
		for x in range(-1500, 3001, 500):
			var g := Terrain.height(x, z)
			var c: float = L.ceiling_at(x, z)[0]
			var fu := c - up - g
			lo = minf(lo, fu)
			row += " %4.0f/%-4.0f" % [fu, c - noe - g]
		print(row + "   (upright/NOE feet AGL; lowest upright %.0f, hover-safe to %.0f m)" % [lo, lo - LaserNet.MARGIN_EXPOSURE])
	if s.points.has("overwatch"):
		# (the hill the wing watches from: standing on it, and the posts round it)
		var ow: Vector3 = s.points["overwatch"]
		var row := "CEILMAP overwatch (%.0f, %.0f) ground %.0f m:" % [ow.x, ow.z, Terrain.height(ow.x, ow.z)]
		for dx in [-150, 0, 150]:
			for dz in [-150, 0, 150]:
				var g := Terrain.height(ow.x + dx, ow.z + dz)
				row += " %4.0f" % (float(L.ceiling_at(ow.x + dx, ow.z + dz)[0]) - up - g)
		print(row + "   (upright feet AGL: a standing TSF is seen below 0)")
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--ceilpt="):
			# (candidate places: --ceilpt=x,z;x,z;...: ground, and a standing TSF's feet-AGL margin)
			for q in a.substr(9).split(";"):
				var xz := q.split(",")
				if xz.size() < 2:
					continue
				var x := float(xz[0])
				var z := float(xz[1])
				var g := Terrain.height(x, z)
				LogBatch.out("CEILPT (%.0f, %.0f) ground %.0f m: upright %.0f, NOE %.0f feet AGL" % [x, z, g, float(L.ceiling_at(x, z)[0]) - up - g, float(L.ceiling_at(x, z)[0]) - noe - g])
	s.m.get_tree().quit()
