extends "res://scripts/story_route.gd"
## Part of story.gd, split by layer (tools/split_gd.py; docs/architecture/README.md).
## Layer 5 of 12: BETA group advance, creep, surge and the march
## Holds no behaviour of its own beyond what was moved here verbatim; the finished
## object is story.gd, which extends the top layer.



func _march_setup() -> void:
	_march = data.get("march", {})
	if "--march-off" in OS.get_cmdline_user_args() or DebugScenes.inspect:  # (INSPECT: the wave frozen where it stands)
		_march = {}  # (tests: the wave as it was before the march: standing still)
		LogBatch.out("MARCH off (--march-off)")
	for q in _march.get("pts", []):
		_march_pts[Vector2(float(q[0]), float(q[1]))] = true


func _march_tick(dt: float) -> void:
	if _march.is_empty():
		return
	for gi in _march_glide.keys():
		var g: Array = _march_glide[gi]
		if int(gi) >= swarm.blobs.size() or swarm.blobs[int(gi)] != g[0] or _advancing.has(gi):
			_march_glide.erase(gi)
			continue
		var gb: Dictionary = g[0]
		swarm.move_formation(gb, (gb["pos"] as Vector3) + (g[1] as Vector3) * dt)
	_march_acc += dt
	if _march_acc < MARCH_EVERY:
		return
	var step := _march_acc
	_march_acc = 0.0
	if bool(_march.get("assault_creep", false)) and (ss == null or ss.authority()):
		_assault_creep()
	var ni := int(groups.get(String(_march.get("group", "nest")), -1))
	if ni < 0:
		return
	var bl: Array = swarm.nest_blobs(ni)
	if bl.is_empty():
		return
	var c := Vector3.ZERO
	for b in bl:
		c += b["pos"]
	c /= float(bl.size())
	c.y = 0.0
	if _march_c0 == Vector3.INF:
		_march_c0 = c
		if _log:
			var tw0 := pt(_march.get("toward", [c.x, c.z]))
			LogBatch.out("MARCH %.1f the wave (%d herds) at (%.0f, %.0f), marching on (%.0f, %.0f) at %.1f m/s: %.1f km, at the line in ~%.0f min unless it's stopped" % [m.mission_t, bl.size(), c.x, c.z,
				tw0.x, tw0.z, float(_march.get("speed", 4.0)) * swarm.speed_k, _flat(c, tw0) / 1000.0,
				maxf(_flat(c, tw0) - float(_march.get("line_r", 2000.0)), 0.0) / maxf(float(_march.get("speed", 4.0)) * swarm.speed_k, 0.1) / 60.0])
	nest_shift = c - _march_c0
	_march_refresh()
	# (the Developer's LASERJAGD notes 2026-10-22 #1, "waypoint needed to be updated faster during this sequence":
	# the lead's "to" goes on with the marching wave every half second, but the flight plan (the ribbon, its LASERS
	# point, the minimap's WP) was drawn once at the beat's start and stood still for up to 80 s; it follows now,
	# every PLAN_MOVE_S at most, once the end has moved PLAN_MOVE_M)
	if _lead_mode == "route" and _plan_to != Vector3.INF and _flat(_lead_to, _plan_to) > PLAN_MOVE_M and m.mission_t - _plan_move_t > PLAN_MOVE_S and _plan_allowed():
		_plan_move_t = m.mission_t
		_plan_update("the wave moved", true)
	_march_log_t += step
	if _march_log_t >= MARCH_LOG and _log:
		_march_log_t = 0.0
		var sts := []
		for b in bl:
			var bi := swarm.blobs.find(b)
			sts.append("h%d %s (%.0f, %.0f)" % [bi, _march_state.get(bi, "halt" if march_halt else "march"), (b["pos"] as Vector3).x, (b["pos"] as Vector3).z])
		LogBatch.out("MARCH %.1f centre (%.0f, %.0f), come %.0f m; %s; flight %.0f m off" % [m.mission_t, c.x, c.z, Vector2(nest_shift.x, nest_shift.z).length(), ", ".join(sts), _flat(c, lead.pos)])
	if (ss != null and not ss.authority()) or march_halt:
		return
	var near: Array = [lead.pos]
	if p.alive and p.phase == "mech":
		near.append(p.pos)
	for cs in flight:
		if flight[cs].alive:
			near.append(flight[cs].pos)
	var sr := float(_march.get("surge_r", 1400.0))
	var tw := pt(_march.get("toward", [c.x, c.z]))
	for b in bl:
		var bi := swarm.blobs.find(b)
		_march_glide.erase(bi)  # (set again below if it marches on near a human)
		var st := String(_march_state.get(bi, "march"))
		if st == "line":
			continue
		var bp: Vector3 = b["pos"]
		var dmin := INF
		for q in near:
			dmin = minf(dmin, _flat(bp, q))
		if ss != null and ss.hunt_done:
			if st == "surge":
				_advancing.erase(bi)  # (the Laser-class are dead: the screen mills about them, the flight's away)
				_march_state[bi] = "march"
				if _log:
					LogBatch.out("MARCH %.1f herd %d: the hunt's done: no more surging, back on the march" % [m.mission_t, bi])
			st = "march"
			dmin = INF
		if st == "surge":
			if not _advancing.has(bi) and dmin > sr * 2.0:
				_march_state[bi] = "march"  # (left behind: on with the march)
				if _log:
					LogBatch.out("MARCH %.1f herd %d: the flight's %.0f m off: back on the march" % [m.mission_t, bi, dmin])
			elif not _advancing.has(bi) and dmin > float(_march.get("surge_stop", 240.0)) + 150.0 and dmin < sr:
				_advancing[bi] = [_flight_pos(), float(_march.get("surge_speed", 9.0)) * swarm.speed_k, true, float(_march.get("surge_stop", 240.0))]
			continue
		if dmin < sr:
			_march_state[bi] = "surge"
			_advancing[bi] = [_flight_pos(), float(_march.get("surge_speed", 9.0)) * swarm.speed_k, true, float(_march.get("surge_stop", 240.0))]
			if _log:
				LogBatch.out("MARCH %.1f herd %d aggro: the flight %.0f m off: surging at %.1f m/s" % [m.mission_t, bi, dmin, float(_march.get("surge_speed", 9.0)) * swarm.speed_k])
			continue
		if _advancing.has(bi):
			continue
		var d := Vector3(tw.x - bp.x, 0.0, tw.z - bp.z)
		if d.length() < float(_march.get("line_r", 2000.0)):
			_march_state[bi] = "line"
			var df = Game.defences
			if df != null and df.has_method("add_assault"):
				df.add_assault(bi, float(_march.get("line_speed", 11.0)) * swarm.speed_k)
			else:
				_advancing[bi] = [tw, float(_march.get("line_speed", 11.0)) * swarm.speed_k, false, 60.0]
			if not march_at_line:
				march_at_line = true
				if ss != null:
					ss.wave_at_line()
			if _log:
				LogBatch.out("MARCH %.1f herd %d at the line (%.0f m from it): it assaults" % [m.mission_t, bi, d.length()])
			continue
		# (a herd far off is stepped less often: moving one re-places its broken-off and its dead)
		var mfar := (b["pinned"] as Array).size() > 24 and not swarm.near_human(bp, 1500.0)  # (every human's: co-op)
		if mfar and int(m.mission_t / MARCH_EVERY) % 4 != bi % 4:
			continue
		var k := 4.0 if mfar else 1.0
		var mv := d.normalized() * float(_march.get("speed", 4.0)) * swarm.speed_k
		if not mfar and swarm.near_human(bp, Swarm.ROLL_NEAR):
			_march_glide[bi] = [b, mv]  # (THE MARCH'S GLIDE: moved every tick from the next one on)
			continue
		swarm.move_formation(b, bp + mv * step * k)
func _assault_creep() -> void:
	var df = Game.defences
	if df == null or not ("_assault" in df):
		return
	var fp := _flight_pos()
	for a in df._assault:
		if (a as Array).size() < 4:
			continue  # (still driven at the line)
		var bi := int(a[0])
		if _creep.has(bi) or _advancing.has(bi) or bi >= swarm.blobs.size():
			continue
		var b: Dictionary = swarm.blobs[bi]
		if b.get("asleep", false) or bool(b.get("assault_crept", false)):
			continue
		var bp: Vector3 = b["pos"]
		var dmin := _flat(bp, lead.pos)
		if p.alive and p.phase == "mech":
			dmin = minf(dmin, _flat(bp, p.pos))
		if dmin > ASSAULT_CREEP_R:
			continue
		# (the Developer's LASERJAGD notes 2026-10-22 #2, "destroyers were running away from line here": the flight
		# coming home from the far side, 1.5 km out past the line, drew a spent assault back off the line toward it,
		# away from the trench it was attacking. It only creeps on the way it came at the line: through it, at a
		# flight holding behind it; a flight still out on the BETA's side is left to the ones that break off.)
		var adir: Vector3 = b.get("assault_dir", Vector3.ZERO)
		if adir != Vector3.ZERO and Vector3(fp.x - bp.x, 0, fp.z - bp.z).dot(adir) < 0.0:
			continue
		b["assault_crept"] = true
		_creep[bi] = [fp, float(a[1]), true]
		if _log:
			LogBatch.out("STORY %.1f creep: assault formation %d spent at the line %.0f m from the flight: its mass creeps on at it" % [m.mission_t, bi, dmin])


## The bombers are on their way: the wave stops where it is (the bombs fall where the call saw it).
func march_stop(why: String) -> void:
	if _march.is_empty() or march_halt:
		return
	march_halt = true
	var ni := int(groups.get(String(_march.get("group", "nest")), -1))
	for b in swarm.nest_blobs(ni):
		_advancing.erase(swarm.blobs.find(b))
	if _log:
		LogBatch.out("MARCH %.1f the wave halts (%s): come %.0f m in all" % [m.mission_t, why, Vector2(nest_shift.x, nest_shift.z).length()])


func _near_wp() -> bool:
	var w = wp_spec()
	return w is String and (String(w).begins_with("near:") or String(w).begins_with("ally:") or OpStrains.is_ref(w))


func _wp_to(l: Dictionary) -> bool:
	return l.get("to") is String and String(l["to"]) == "@waypoint"


func _wp_to_tick(dt: float) -> void:
	if _lead_spec.is_empty() or not _wp_to(_lead_spec) or not (_lead_mode == "route" or (_lead_mode == "plan" and _near_wp())) or _no_retreat:
		return  # (a plan lead follows it only on an ENGAGE beat ("near:"): the nearest pack moves on as it dies)
	_wp_to_t += dt
	if _wp_to_t < WP_TO_S:
		return
	_wp_to_t = 0.0
	if _plan_target() == Vector3.INF:
		return  # (the target's gone: the beat moves on, StorySortie.objective_gone)
	_lead_to = _wp_to_point()
	if _plan_to != Vector3.INF and _flat(_lead_to, _plan_to) > PLAN_MOVE_M and m.mission_t - _plan_move_t > PLAN_MOVE_S and _plan_allowed():
		_plan_move_t = m.mission_t
		_plan_update("the Laser-class point moved", true)


func _line_wait_place() -> Vector3:
	if not sortie or _cover or (not detour.is_empty() and not detour.has("op_mark")):
		return Vector3.INF
	if _op_led():
		return _waypoint()  # (a maker's mark: posts only if it's on a line)
	var w = beat.get("waypoint", "lead")
	if w is String and (String(w) == "lead" or String(w).contains(":") and not String(w).begins_with("role:")):
		return Vector3.INF  # (a BETA group, the lead herself: not a place on the line)
	var l := _lead_spec
	var waits := _lead_mode == "hold" or (_lead_mode == "plan" and String(l.get("end", "orbit")) in ["orbit", "post"])
	if not waits:
		return Vector3.INF
	return pt(l["to"]) if l.has("to") else _waypoint()


func _line_posts_tick(dt: float) -> void:
	_lp_t += dt
	if _lp_t < LinePosts.TICK:
		return
	var step := _lp_t
	_lp_t = 0.0
	if _wwlog and SeawallSite.current != null and fmod(m.mission_t, 5.0) < step:
		_wall_wing_log()
	var bid := String(beat.get("id", ""))
	if not _lpst.is_empty() and str(_lpst["beat"]) != bid:
		_line_posts_off("the beat moved on")
	elif not _lpst.is_empty() and str(_lpst.get("op", "")) != _op_at():
		_line_posts_off("the maker's mark")
	elif not _lpst.is_empty() and str(_lead_spec.get("to", "")) == "@front" and SeawallSite.current == null and _flat(_lpst["place"], _line_wait_place()) > 300.0:
		_line_posts_off("the front moved")  # (THE PERIMETER: the next wave comes at another side; the posts go out there)
	if _lpst.is_empty():
		if not bool(beat.get("line_posts", true)):
			return  # (a beat's "line_posts": false: THE SEAWALL's breach, the fight's in the streets behind the wall, not on it)
		var place := _line_wait_place()
		if place == Vector3.INF or _flat(lead.pos, place) > LinePosts.ARRIVE_R or not lead.alive:
			return
		var line := LinePosts.line_near(place)
		if line.is_empty() or (_op_led() and float(line["d"]) > float(op_mark["marker_r"])):
			return  # (a maker's mark back from the line: the flight's wanted at the mark, not on the wall 500 m on)
		_line_posts_on(bid, place, line)
		if not _lpst.is_empty():
			_lpst["op"] = _op_at()
		return
	if bool(_lpst.get("given_up", false)):
		return
	# (each post: the BETA at it or across the line there: it steps back, and back up once it's clear)
	var across_all := 0
	var on := 0
	var circling := 0
	var n := 0
	# (where "across the line" starts, off a post along its front: the line itself, POST_BACK on from a post behind it. THE SEAWALL's
	# posts are on the wall's middle line, so across is past its land face, in the town: measured POST_BACK on from them it was the
	# beach at the wall's foot, and the Destroyer-class ramming it and the Tank-class climbing it counted as through: a wave in, the
	# posts were given up for the rest of the beat and the wing went off with the lead through the streets, long before any breach
	# (NDIV-3A))
	var across_k := -float(SeawallSite.current._hw) if SeawallSite.current != null else LinePosts.POST_BACK
	for cs in (_lpst["posts"] as Dictionary):
		var e: Array = _lpst["posts"][cs]
		var lp2 := Vector2((e[0] as Vector3).x, (e[0] as Vector3).z) + (e[2] as Vector2) * across_k
		var th := LinePosts.threat_at(e[0], e[2], lp2, LinePosts.BREACH_R)
		across_all += int(th[1])
		var wm = _lp_wm(cs)
		if wm == null:
			continue
		if not wm.alive or wm.phase != "mech":
			continue
		if String(cs).begins_with("OTHER:") and ss != null and ss.other != null and ss.other.on_job():
			continue  # (THE HUNT: off its post on a job of its own; back on it after: OtherWing._hunt_posts)
		if LeadOrders.wants(wm):
			# (THE FLIGHT LEAD'S ORDER, scripts/lead_orders.gd: a line post is what it does with none. Off it, the order has it;
			# back on it when that's over)
			if not _lpst.has("ordered"):
				_lpst["ordered"] = {}
			if not _lpst["ordered"].has(cs):
				_lpst["ordered"][cs] = true
				_lpst["stepped"][cs] = false
			if wm.story_post != Vector3.INF:
				wm.story_post = Vector3.INF
				wm.story_hover = 0.0
				wm.focus_c = {}
			continue
		if (_lpst.get("ordered", {}) as Dictionary).has(cs):
			_lpst["ordered"].erase(cs)
			_lp_give(wm, e)
		var stepped: bool = bool(_lpst["stepped"].get(cs, false))
		if SeawallSite.current != null:
			# (THE SEAWALL: off the wall and behind whatever's ramming it; on the walkway only with nothing to go after. Off to
			# rearm, dry or cracked: the walkway. It kept the rear job's spot in the air off the beach, facing the wall, with
			# the Destroyer-class long dead: dry, it held up there; back from the bays, it went back out to it (NDIV-3A))
			var rp: Array = [] if wm.rearming or wm.dry() or wm.panic != "" else SeawallSite.current.rear_post(wm.pos, int(wm.slot) % 3)
			if not rp.is_empty():
				wm.story_post = rp[0]
				wm.story_hover = SeawallSite.REAR_HOVER
				var rd: Vector3 = Swarm.bpos(rp[1]) - (rp[0] as Vector3)
				wm.story_face = atan2(-rd.x, -rd.z)
				wm.focus_c = rp[1]
				if _log and int(m.mission_t * 2.0) % 40 == 0:
					LogBatch.out("LINEPOSTS %.1f %s: the rear job, %.0f m off its post, %.0f m up" % [m.mission_t, cs, _flat(wm.pos, wm.story_post), wm.pos.y - Terrain.height(wm.pos.x, wm.pos.z)])
			elif wm.rearming:
				_lp_give(wm, e)  # (its post for when it's back)
			else:
				wm.story_post = _wall_way(cs, wm, e)
				if (_lpst.get("since", {}) as Dictionary).has(cs):
					wm.far_look = Engine.get_physics_frames() + 90  # (off along the wall on its own: it looks out as far as beside its lead)
				wm.story_face = float(e[1])  # (to the sea again: the rear job's facing was the wall's, so back on the walkway it stood facing the town)
				wm.story_hover = 0.0
				wm.focus_c = {}
		if _lp_off:
			if wm.rearming or wm.dry() or wm.panic != "":
				continue
			n += 1
			if _flat(wm.pos, e[0]) < LinePosts.ON_POST_R:
				on += 1
			elif wm.noe and Vector2(wm.vel.x, wm.vel.z).length() > 45.0 and _flat(wm.pos, e[0]) > 200.0:
				circling += 1
			continue
		if int(th[0]) > 0 and not stepped and SeawallSite.current == null and not wm.rearming:  # (on THE SEAWALL's walkway they stand and fight it: stepping back is off the wall)
			# (never one off to rearm: its post is the supply's till it's back, and moving it there cut the trip short with it still
			# marked out to rearm, its bay held from its mates till the claim ran out)
			_lpst["stepped"][cs] = true
			var back: Vector3 = (e[0] as Vector3) - Vector3((e[2] as Vector2).x, 0.0, (e[2] as Vector2).y) * LinePosts.STEP_BACK
			wm.story_post = Vector3(back.x, Terrain.height(back.x, back.z), back.z)
			LinePosts.audit_note("steps")
			LogBatch.out("LINEPOSTS %.1f %s steps back %.0f m: %d BETA at its post (%d across the line)" % [m.mission_t, cs, LinePosts.STEP_BACK, int(th[0]), int(th[1])])
		elif int(th[0]) == 0 and stepped and not wm.rearming:
			_lpst["stepped"][cs] = false
			wm.story_post = e[0]
		if not wm.rearming and not wm.dry() and wm.panic == "":  # (off to rearm, dry and holding up out of reach, cracked: not the post's fault)
			n += 1
			if _flat(wm.pos, wm.story_post) < LinePosts.ON_POST_R:
				on += 1
			elif wm.noe and Vector2(wm.vel.x, wm.vel.z).length() > 45.0 and _flat(wm.pos, wm.story_post) > 200.0:
				circling += 1
	if m.mission_t - float(_lpst["t"]) > 30.0:
		LinePosts.audit_sample(step, on, circling, n)
	if SeawallSite.current != null and not _lp_off and not _ws_shift_off:
		_wall_shift(step)
	if across_all >= LinePosts.BREACH_N:
		_lpst["given_up"] = true
		LinePosts.audit_note("breach")
		LogBatch.out("LINEPOSTS %.1f the line's breached (%d BETA across it at the posts): the wing off its posts, fighting round the lead" % [m.mission_t, across_all])
		for cs in (_lpst["posts"] as Dictionary):
			var bw = _lp_wm(cs)
			if bw == null:
				continue
			_lp_forget(bw)  # (off at a supply: back from it into the fight, not to a post that's gone)
			if not bw.rearming:
				bw.story_post = Vector3.INF
			if bw.story_hover > 0.0:  # (THE SEAWALL's rear job's height and Destroyer-class: off with it, not left for its next post)
				bw.story_hover = 0.0
				bw.focus_c = {}
		_lpst.erase("lead_post")


## THE SHIFT (scripts/line_posts.gd): a quiet machine's post on THE SEAWALL moves along the wall to the live landing.
var _ws_shift_off := "--wall-shift=off" in OS.get_cmdline_user_args()  # (tests: the old posts, held whatever comes)
var _ws_t := 0.0


## Its post, or on its way to one further along the wall the spot on the walkway SHIFT_AHEAD m on (straight at it, the chord cut the
## bend: off the wall's edge). It keeps to the land side of the middle line, where the posts are, one lane each way, and to the
## other side of a human standing in it. A hole ahead: it stops short of it, and that's its post.
func _wall_way(cs: String, wm, e: Array) -> Vector3:
	var way: Dictionary = _lpst.get("way", {})
	if not way.has(cs):
		return e[0]
	var ch: Dictionary = _lpst["chart"]
	var here := LinePosts.locate(ch, Vector2(wm.pos.x, wm.pos.z))
	var to := LinePosts.locate(ch, Vector2((e[0] as Vector3).x, (e[0] as Vector3).z)).x
	var left := to - here.x
	if absf(left) < LinePosts.SHIFT_AHEAD:
		if absf(left) < 40.0:
			way.erase(cs)
		return e[0]
	if not _on_walkway(wm):
		return e[0]  # (off it, the rear job's: back up to its post as ever)
	var dir := signf(left)
	if not _wall_whole(here.x, here.x + dir * LinePosts.SHIFT_AHEAD):
		var stop := LinePosts.post_at(_lpst["line"], here.x)
		_lpst["posts"][cs] = stop
		way.erase(cs)
		return stop[0]
	var off := -8.0 if dir > 0.0 else -14.0
	for h in _wall_humans():
		var q := LinePosts.locate(ch, Vector2(h.pos.x, h.pos.z))
		if (q.x - here.x) * dir > -10.0 and absf(q.x - here.x) < LinePosts.SHIFT_AHEAD and absf(q.y - off) < 10.0:
			off = 2.0 if q.y < -8.0 else -16.0
	var p := LinePosts.post_at(_lpst["line"], here.x + dir * LinePosts.SHIFT_AHEAD)
	var nm: Vector2 = p[2]
	return (p[0] as Vector3) + Vector3(nm.x, 0.0, nm.y) * off


func _on_walkway(w) -> bool:
	var top: float = SeawallSite.current.top_at(w.pos.x, w.pos.z)
	return top > -INF and w.pos.y > top - SeawallSite.WALL_STEP


## The wall standing all the way between two places along it.
func _wall_whole(a: float, b: float) -> bool:
	var n := maxi(int(absf(b - a) / LinePosts.SHIFT_BIN), 1)
	for i in n + 1:
		var q := Defences._at(_lpst["line"]["pts"], _lpst["line"]["cum"], lerpf(a, b, float(i) / float(n)))
		if SeawallSite.current.top_at(q.x, q.y) == -INF:
			return false
	return true


## The humans' machines: the player's, and in co-op the others'.
func _wall_humans() -> Array:
	var out: Array = []
	if p.alive:
		out.append(p)
	for sl in m.remotes:
		var r = m.remotes[sl]
		if is_instance_valid(r) and r.alive:
			out.append(r)
	return out


## Every LinePosts.TICK on the host: how long each has had nothing to shoot; every SHIFT_EVERY s, with one that's been quiet long
## enough, where they're landing (one walk of the BETA broken off, and the masses), and the one post that's wanted most.
func _wall_shift(step: float) -> void:
	if not _lpst.has("chart"):
		_lpst["chart"] = LinePosts.chart(_lpst["line"])
		_lpst["way"] = {}
		_lpst["quiet"] = {}
		_lpst["since"] = {}
		_lpst["home"] = (_lpst["posts"] as Dictionary).duplicate()
	var ch: Dictionary = _lpst["chart"]
	var quiet: Dictionary = _lpst["quiet"]
	var free: Array = []
	var held: Array = []  # [callsign, its post's place along the wall] of every machine up (and the humans')
	var up := [0, 0]  # (the flight's, SHIDEN's)
	var away := [0, 0]
	for cs in (_lpst["posts"] as Dictionary):
		var wm = _lp_wm(cs)
		if wm == null or not wm.alive or wm.phase != "mech":
			continue
		var e: Array = _lpst["posts"][cs]
		var s := LinePosts.locate(ch, Vector2((e[0] as Vector3).x, (e[0] as Vector3).z)).x
		held.append([cs, s])
		up[int(String(cs).begins_with("OTHER:"))] += 1
		if _flat(e[0], _lpst["home"][cs][0]) > LinePosts.SHIFT_COVER:
			away[int(String(cs).begins_with("OTHER:"))] += 1
		# (on its post, up on the walkway, its own to move: not off to rearm, on the rear job, the hunt's or the flight lead's order's,
		# holding fire, a story's or a maker's own place for it)
		if wm.rearming or wm.dry() or wm.panic != "" or wm.scripted or wm.puppet != null or wm.story_hover > 0.0 or wm.latched > 0 or WeaponsOrder.held_for(wm) \
				or not wm.focus_c.is_empty() or LeadOrders.wants(wm) or (_lpst["way"] as Dictionary).has(cs) or _flat(wm.story_post, e[0]) > 1.0 \
				or _flat(wm.pos, e[0]) > 40.0 or not _on_walkway(wm) or (String(cs).begins_with("OTHER:") and ss != null and ss.other != null and ss.other.on_job()):
			quiet[cs] = 0.0
			continue
		if not wm._target.is_empty() and Swarm.balive_or(wm._target, false):
			quiet[cs] = 0.0
			continue
		quiet[cs] = float(quiet.get(cs, 0.0)) + step
		if float(quiet[cs]) >= LinePosts.SHIFT_QUIET and m.mission_t - float(_lpst["since"].get(cs, -INF)) >= LinePosts.SHIFT_KEEP:
			free.append([cs, s])
	_ws_t -= step
	if free.is_empty() or _ws_t > 0.0 or _op_led():
		return
	_ws_t = LinePosts.SHIFT_EVERY
	var bins := PackedFloat32Array()
	bins.resize(int(float(ch["total"]) / LinePosts.SHIFT_BIN) + 1)
	for c: Dictionary in swarm._active:
		if Swarm.balive(c) and Swarm.bkind(c) != "laser" and not Swarm.binert(c):
			var q := LinePosts.locate(ch, Vector2(Swarm.bpos(c).x, Swarm.bpos(c).z))
			if q.y > LinePosts.SHIFT_FOOT and q.y < LinePosts.SHIFT_OFF:
				bins[int(q.x / LinePosts.SHIFT_BIN)] += 1.0
	for bi in swarm.blobs.size():
		var b: Dictionary = swarm.blobs[bi]
		if b.get("asleep", false) or not _advancing.has(bi):
			continue
		var bq := LinePosts.locate(ch, Vector2((b["pos"] as Vector3).x, (b["pos"] as Vector3).z))
		if bq.y > 0.0 and bq.y < LinePosts.SHIFT_OFF_MASS:
			bins[int(bq.x / LinePosts.SHIFT_BIN)] += LinePosts.SHIFT_MASS * float(Scan.mass_n(swarm, b))
	var humans := _wall_humans()
	for h in humans:
		var hq := LinePosts.locate(ch, Vector2(h.pos.x, h.pos.z))
		if absf(hq.y) < 60.0:
			held.append(["", hq.x])
	var best := 0.0
	var who := ""
	var at_s := 0.0
	var r := int(LinePosts.SHIFT_COVER / LinePosts.SHIFT_BIN)
	var near := PackedFloat32Array()  # (the BETA by each place, SHIFT_COVER m either side)
	near.resize(bins.size())
	for i in bins.size():
		if bins[i] > 0.0:
			for k in range(maxi(i - r, 0), mini(i + r + 1, bins.size())):
				near[k] += bins[i]
	for i in bins.size():
		var n := near[i]
		if n < LinePosts.SHIFT_MIN:
			continue
		var s := (float(i) + 0.5) * LinePosts.SHIFT_BIN
		for f in free:
			# (the posts there already, not counting this one's own: the landing it's at is no reason to move along it)
			var there := 0
			var go := absf(s - float(f[1]))
			var ok := go > LinePosts.SHIFT_COVER
			for h in held:
				if String(h[0]) == String(f[0]):
					continue
				var d := absf(float(h[1]) - s)
				if d < (LinePosts.SHIFT_GAP if h[0] != "" else LinePosts.SHIFT_HUMAN):
					ok = false
					break
				if d < LinePosts.SHIFT_COVER:
					there += 1
			if not ok or there >= clampi(ceili(n / LinePosts.SHIFT_PER), 1, LinePosts.SHIFT_CAP):
				continue
			var home: Array = _lpst["home"][f[0]]
			var hs := LinePosts.locate(ch, Vector2((home[0] as Vector3).x, (home[0] as Vector3).z)).x
			if absf(s - hs) > LinePosts.SHIFT_FAR:
				continue
			if absf(s - hs) > LinePosts.SHIFT_COVER and absf(float(f[1]) - hs) <= LinePosts.SHIFT_COVER \
					and up[int(String(f[0]).begins_with("OTHER:"))] - away[int(String(f[0]).begins_with("OTHER:"))] <= 1:
				continue  # (the last of them on their first stretch)
			var each := n / float(1 + there)
			if each < go / LinePosts.SHIFT_WORTH:
				continue  # (a long way for a few: not worth leaving its stretch)
			var score := minf(each, 60.0) * (1.0 - 0.7 * go / (1.5 * LinePosts.SHIFT_FAR)) + bins[i] * 0.01  # (the nearest quiet one; the middle of them)
			if score > best and _wall_whole(float(f[1]), s):
				best = score
				who = String(f[0])
				at_s = s
	if who == "":
		for f in free:
			if float(quiet[f[0]]) >= LinePosts.SHIFT_BACK and _flat(_lpst["posts"][f[0]][0], _lpst["home"][f[0]][0]) > LinePosts.SHIFT_COVER:
				var home2: Array = _lpst["home"][f[0]]
				var hs2 := LinePosts.locate(ch, Vector2((home2[0] as Vector3).x, (home2[0] as Vector3).z)).x
				if held.all(func(h): return String(h[0]) == String(f[0]) or absf(float(h[1]) - hs2) > LinePosts.SHIFT_HUMAN) and _wall_whole(float(f[1]), hs2):
					who = String(f[0])
					at_s = hs2
					break
	if who == "":
		return
	var was: Vector3 = _lpst["posts"][who][0]
	_lpst["posts"][who] = LinePosts.post_at(_lpst["line"], at_s)
	_lpst["way"][who] = true
	_lpst["since"][who] = m.mission_t + _flat(was, _lpst["posts"][who][0]) / 60.0  # (from when it's about there)
	quiet[who] = 0.0
	LogBatch.out("LINEPOSTS %.1f %s shifts %.0f m along the wall to (%.0f, %.0f): %s" % [m.mission_t, who, _flat(was, _lpst["posts"][who][0]),
		(_lpst["posts"][who][0] as Vector3).x, (_lpst["posts"][who][0] as Vector3).z, "they're landing there" if best > 0.0 else "quiet: back to its first post"])


## Tests (--wall-wing-log, THE SEAWALL): every 5 s, each of the flight's machines against the wall: m off its middle line
## (+ the sea side, - the town), up, its post (where, and on which side), the posts' state.
var _wwlog := "--wall-wing-log" in OS.get_cmdline_user_args()


func _wall_wing_log() -> void:
	var sw: SeawallSite = SeawallSite.current
	var side := func(q: Vector3) -> float:
		var bd := INF
		var sd := 0.0
		for i in sw.seg_a.size():
			var a: Vector2 = sw.seg_a[i]
			var ab: Vector2 = sw.seg_b[i] - a
			var q2 := Vector2(q.x, q.z)
			var d := q2.distance_to(a + ab * clampf((q2 - a).dot(ab) / maxf(ab.length_squared(), 0.01), 0.0, 1.0))
			if d < bd:
				bd = d
				sd = (q2 - a).dot(sw.seg_n[i])
		return sd
	var st := "none" if _lpst.is_empty() else ("given up" if bool(_lpst.get("given_up", false)) else "%d posts" % (_lpst["posts"] as Dictionary).size())
	var out := "WALLWING %.0f %s (posts: %s)" % [m.mission_t, beat.get("id", ""), st]
	for cs in flight:
		var w = flight[cs]
		if not w.alive:
			out += "  %s KIA" % cs
			continue
		out += "  %s %+.0f m up %.0f %s" % [cs, side.call(w.pos), w.pos.y - Terrain.height(w.pos.x, w.pos.z), "noe" if w.noe else "jump"]
		if w.story_post != Vector3.INF:
			out += " post %.0f m off (%+.0f) hover %.0f%s%s" % [_flat(w.pos, w.story_post), side.call(w.story_post), w.story_hover,
				"" if _lpst.is_empty() or (_lpst["posts"] as Dictionary).has(cs) else " NOT ON THE LINE'S", " REARMING" if w.rearming else ""]
		else:
			out += " free%s" % (" REARMING" if w.rearming else "")
	LogBatch.out(out)


func _line_posts_off(why: String) -> void:
	for cs in (_lpst.get("posts", {}) as Dictionary):
		var wm = _lp_wm(cs)
		if wm == null:
			continue
		var e: Array = _lpst["posts"][cs]
		_lp_forget(wm)
		if not wm.rearming and wm.story_post != Vector3.INF and (_flat(wm.story_post, e[0]) < 1.0 or _flat(wm.story_post, e[0]) <= LinePosts.STEP_BACK + 1.0 or wm.story_hover > 0.0 \
				or (_lpst.get("way", {}) as Dictionary).has(cs)):
			# (THE SEAWALL's rear job too, in the air off the beach behind a Destroyer-class, up to REAR_R along the wall: it stayed
			# on it for good, hovering at the sea face facing it with nothing there, and the next beat's posts passed it by (NDIV-3A))
			wm.story_post = Vector3.INF
			if wm.story_hover > 0.0:
				wm.story_hover = 0.0
				wm.focus_c = {}
	LogBatch.out("LINEPOSTS %.1f off the posts (%s)" % [m.mission_t, why])
	_lpst = {}


## A post of the line's held for a machine off at a supply (FlightNav.Rearm keeps it for its return; the resupply's escort
## and hunt team too): forgotten once the posts are off or given up. It came back to it, alone at a line the flight had left or
## at the beach off the wall, and stood there for good: nothing hands a post out again to one that has one (list item 24,
## NDIV-3A).
func _lp_forget(wm) -> void:
	var re: Dictionary = FlightNav.Rearm.out.get(wm, {})
	if not re.is_empty():
		re["post"] = Vector3.INF
	if rs != null:
		rs.post_gone(wm)


## The lead's orders, the wave moved: a "to" / "via" that belongs to it is looked up again.
func _march_refresh() -> void:
	if _march_pts.is_empty() or _lead_spec.is_empty() or _lead_mode == "ring" or _no_retreat:
		return
	if _lead_spec.has("to") and _moving(_lead_spec["to"]):
		_lead_to = pt(_lead_spec["to"])
	for i in mini(_via.size(), _via_src.size()):
		if _moving(_via_src[i]):
			_via[i] = pt(_via_src[i])


func _creep_groups(dt: float, fp: Vector3) -> void:
	for bi in _creep.keys():
		if _advancing.has(bi) or int(bi) >= swarm.blobs.size():
			_creep.erase(bi)
			continue
		var b: Dictionary = swarm.blobs[bi]
		var cr: Array = _creep[bi]
		var tgt: Vector3 = (_surge_at(b["pos"], fp) if cr[2] else cr[0])
		var bp: Vector3 = b["pos"]
		var d := Vector3(tgt.x - bp.x, 0, tgt.z - bp.z)
		var k := 1.0
		if not swarm.near_human(bp, Swarm.ROLL_NEAR) and not swarm.in_zoom(bp):  # (every human's, not just this machine's pilot: 600 m till 2026-10-22, report #1)
			if (_adv_tick + int(bi)) % 3 != 0:
				continue
			k = 3.0
		# (the farthest of it still in the mass, from the target: twice a second)
		b["creep_tail_t"] = float(b.get("creep_tail_t", 0.0)) - dt * k
		if float(b["creep_tail_t"]) <= 0.0:
			b["creep_tail_t"] = 0.5
			var far := -1.0
			for c in b["creatures"]:
				if Swarm.balive(c) and not Swarm.bdet(c):
					far = maxf(far, _flat(bp + Swarm.boff(c), tgt))
			b["creep_tail"] = far
			if cr[2] and swarm.authority:
				_creep_send(b)
		var tail := float(b.get("creep_tail", -1.0))
		if tail < 0.0:
			_creep.erase(bi)  # (all of it broken off or dead)
			continue
		# (on toward the target; once its middle is about on it, on the way it was going: the tail follows through)
		if cr.size() < 5:
			cr.append_array([d.normalized(), false])
		if d.length() <= 150.0:
			cr[4] = true  # (its middle's on them: the way it's going is set, no turning back and forth)
		elif not cr[4]:
			cr[3] = d.normalized()
		var fwd: Vector3 = cr[3]
		if tail > CREEP_TAIL and d.dot(fwd) > -400.0:
			swarm.move_formation(b, bp + fwd * float(cr[1]) * CREEP_K * dt * k)
			if _log and m.mission_t - float(b.get("creep_log", -99.0)) > 5.0:
				b["creep_log"] = m.mission_t
				LogBatch.out("STORY %.1f creep: formation %d's tail %.0f m out, creeping on (%.0f m from the target)" % [m.mission_t, int(bi), tail, d.length()])


## The flight's pilots a creeping herd's mass is sent at (THE CREEP SENDS THEM ON): in their machines, not panicking.
func _creep_pilots() -> Array:
	var ps: Array = []
	if p.alive and p.phase == "mech":
		ps.append(p)
	for cs in flight:
		var w = flight[cs]
		if w != p and w.alive and String(w.get("phase")) == "mech" and String(w.get("panic")) == "":
			ps.append(w)
	return ps


## THE CREEP SENDS THEM ON (story_state.gd): the ones of b's mass (and the zoom's promoted, who only keep with it)
## between Swarm.ACTIVE_R and CREEP_SEND_R of a pilot, nearest first, sent at that pilot.
func _creep_send(b: Dictionary) -> void:
	if b.get("asleep", false) or b.get("lurk", false) or not (b["node"] as Node3D).visible:
		return  # (asleep and hidden: nothing of it goes out undrawn, Swarm.story_loose)
	var room := mini(CREEP_SEND_CAP - _creep_sent.size(), swarm.max_active - Swarm.HUMAN_RESERVE - swarm._active.size())
	if room <= 0:
		return
	var ps := _creep_pilots()
	if ps.is_empty():
		return
	var bp: Vector3 = b["pos"]
	var cand: Array = []
	for c in b["creatures"]:
		if not Swarm.balive(c) or Swarm.bkind(c) == "laser" or Swarm.binert(c) or Swarm.blatched(c) or c.has("swing") or c.has("prey"):
			continue
		if Swarm.bdet(c) and not c.has("zp"):
			continue  # (broken off already: the usual rules have it)
		var q: Vector3 = Swarm.bpos(c) if Swarm.bdet(c) else bp + Swarm.boff(c)
		var bd := INF
		var who = null
		for w in ps:
			var d := _flat(q, w.pos)
			if d < bd:
				bd = d
				who = w
		if bd > Swarm.ACTIVE_R and bd < CREEP_SEND_R:
			cand.append([bd, c, who])
	if cand.is_empty():
		return
	cand.sort_custom(func(x, y): return float(x[0]) < float(y[0]))
	var n := 0
	for e in cand:
		if n >= mini(room, CREEP_SEND_N):
			break
		var c: Dictionary = e[1]
		if not swarm.story_loose(c):
			continue
		swarm.story_prey(c, e[2])
		_creep_sent.append([c, e[2]])
		n += 1
	creep_sent_n += n
	if n > 0 and _log and m.mission_t - float(b.get("creep_send_log", -99.0)) > 5.0:
		b["creep_send_log"] = m.mission_t
		LogBatch.out("STORY %.1f creep: formation %d sends %d of its mass on at the flight (%.0f m off the nearest; %d out, %d sent in all)" % [
			m.mission_t, swarm.blobs.find(b), n, float(cand[0][0]), _creep_sent.size(), creep_sent_n])


## The sent ones within CREEP_SEND_FREE of their pilot (or dead, or their pilot gone or got well away) go back to the
## usual rules.
func _creep_free() -> void:
	for i in range(_creep_sent.size() - 1, -1, -1):
		var c: Dictionary = _creep_sent[i][0]
		var w = _creep_sent[i][1]
		var free: bool = not Swarm.balive(c) or not c.has("prey") or not is_instance_valid(w) or not w.alive or String(w.get("phase")) != "mech"
		if not free:
			var dw := _flat(Swarm.bpos(c), w.pos)
			free = dw < CREEP_SEND_FREE or dw > CREEP_SEND_R * 1.4  # (in reach: the usual rules; or it got away)
		if free:
			if Swarm.balive(c) and c.has("prey") and (not is_instance_valid(w) or is_same(c["prey"], w)):
				swarm.story_prey(c, null)
			_creep_sent.remove_at(i)


## THE LAST OF THEM COME ON (story_state.gd).
func _last_tick(dt: float) -> void:
	if not bool(beat.get("stragglers", false)) or not swarm.authority:
		return
	_last_t -= dt
	if _last_t > 0.0:
		return
	_last_t = LAST_EVERY
	var ps := _creep_pilots()
	if ps.is_empty():
		return
	var was := _last_at
	_last_at = {}
	var cand: Array = []
	var out := 0
	var gs = beat["until"]["cleared"][0]  # (a group, or several)
	for g in (gs if gs is Array else [gs]):
		for b in swarm.nest_blobs(int(groups[String(g)])):
			var bi := swarm.blobs.find(b)
			if b.get("asleep", false) or not _rolls.has(bi) or _advancing.has(bi) or _creep.has(bi):
				continue  # (yet to come, or still rolling in)
			var bp: Vector3 = b["pos"]
			for c in b["creatures"]:
				if not Swarm.balive(c) or Swarm.bkind(c) == "laser" or Swarm.binert(c) or Swarm.blatched(c) or c.has("swing"):
					continue
				if c.has("prey"):
					out += 1
					continue
				var q: Vector3 = Swarm.bpos(c) if Swarm.bdet(c) else bp + Swarm.boff(c)
				var id := int(c["id"])
				_last_at[id] = q
				if not was.has(id) or _flat(was[id], q) > LAST_STILL:
					continue
				var bd := INF
				var who = null
				for w in ps:
					var d := _flat(q, w.pos)
					if d < bd:
						bd = d
						who = w
				if bd > LAST_NEAR:
					cand.append([bd, c, who])
	var room := mini(mini(LAST_N, LAST_CAP - out), swarm.max_active - swarm._active.size())
	if cand.is_empty() or room <= 0:
		return
	cand.sort_custom(func(x, y): return float(x[0]) < float(y[0]))
	var n := 0
	for e in cand:
		if n >= room:
			break
		var c: Dictionary = e[1]
		if not swarm.story_loose(c):
			continue
		swarm.story_prey(c, e[2])
		n += 1
	last_sent_n += n
	if n > 0 and _log:
		LogBatch.out("STORY %.1f stragglers: %d standing %.0f m off and more sent at the flight (%d out, %d sent in all)" % [m.mission_t, n, float(cand[0][0]), out + n, last_sent_n])


func _advance_groups(dt: float) -> void:
	_adv_tick += 1
	var fp := _flight_pos()
	if not _creep_sent.is_empty() and _adv_tick % 6 == 0:
		_creep_free()
	if not _creep.is_empty():
		var cq := Hitch.ts()
		_creep_groups(dt, fp)
		Hitch.lap_s("mission.adv.creep", cq)
	var lull: bool = m.mission_t < lull_until
	for bi in _advancing.keys():
		var b: Dictionary = swarm.blobs[bi]
		if b.has("drop"):
			continue  # (still in the air: it walks on from where it lands, BetaDrop)
		var adv: Array = _advancing[bi]
		if lull and _flat(b["pos"], lull_at) > lull_r:
			continue  # (a lull: regrouping out there)
		if adv.size() > 2 and adv[2]:
			adv[0] = _surge_at(b["pos"], fp)  # (rolling on the flight: it follows them)
		var tgt: Vector3 = adv[0]
		if swarm._spire != null:
			tgt = swarm._spire.stand(b, tgt)  # (a place at a Hive's spire: the nearest its mass comes to it, and it has arrived)
		var sp := float(adv[1])
		var stop := float(adv[3]) if adv.size() > 3 else 0.0
		var bp: Vector3 = b["pos"]
		var d := Vector3(tgt.x - bp.x, 0, tgt.z - bp.z)
		# (far off, a formation's roll is stepped every third tick: moving one re-places all its
		# broken-off and dead, and an endless tide has a lot of them)
		var k := 1.0
		if not swarm.near_human(bp, ROLL_CLOSE) and swarm.near_human(bp, Swarm.ROLL_NEAR) and not swarm.in_zoom(bp):
			# (500 m to ROLL_NEAR: every other tick, a 0.2-0.4 m step. Each roll re-places everyone that left the mass and
			# its dead: with THE SEA in the fight that was 30,000 a second, the Developer's "fps NUKED" 2026-10-28)
			if (_adv_tick + bi) % 2 != 0:
				continue
			k = 2.0
		elif not swarm.near_human(bp, Swarm.ROLL_NEAR) and not swarm.in_zoom(bp):  # (magnified in the zoom inset: every tick; every human's ROLL_NEAR, 600 m from this machine's pilot till 2026-10-22, report #1)
			# (beyond ROLL_FAR of everyone, every ninth: THE SEA's 44 bands down the valley, 2026-10-28)
			var far := not swarm.near_human(bp, ROLL_FAR)
			if (_adv_tick + bi) % (9 if far else 3) != 0:
				continue
			k = 9.0 if far else 3.0
		if b.has("column"):
			# A stream rolls on till its head (the foremost still in the mass) is on the wing (or
			# its front is right on them): the ones ahead break off and hunt as they come within
			# reach, the rest keep coming.
			var head := _column_head(b, dt * k)
			if head == INF or d.length() - head < maxf(60.0, stop) or d.length() < maxf(150.0, stop):
				if head != INF and stop <= 0.0 and bool(data.get("column_creep", false)):
					_creep[bi] = [adv[0], sp, adv.size() > 2 and adv[2]]  # (its tail creeps on: _creep_groups)
					if _log:
						LogBatch.out("STORY %.1f creep: formation %d stopped rolling with %s still in its mass: its tail creeps on" % [m.mission_t, bi, "some" if head != INF else "none"])
				_advancing.erase(bi)
				continue
			var mq := Hitch.ts()
			swarm.move_formation(b, bp + d.normalized() * sp * dt * k)
			Hitch.lap_s("mission.adv.move", mq)
			continue
		if d.length() < maxf(60.0, stop):
			# (the Developer's LASERJAGD notes 2026-10-21 #11 / 2026-10-22 #2, "beta not moving in the herd here": a
			# surge that stops short of the flight left its mass standing, none of it in reach (Swarm.ACTIVE_R) to break
			# off: march "surge_creep": its tail creeps on through the flight, _creep_groups, so all of it comes on)
			if stop > 0.0 and adv.size() > 2 and adv[2] and bool(_march.get("surge_creep", false)):
				_creep[bi] = [adv[0], sp, true]
			_advancing.erase(bi)
			continue
		var dir := d.normalized()
		if adv.size() > 4:
			# (a line charge's meander: the heading swings either side of straight on, slowly)
			var wv: Array = adv[4]
			dir = dir.rotated(Vector3.UP, float(wv[0]) * sin(TAU * m.mission_t / float(wv[1]) + float(wv[2])))
		var mq2 := Hitch.ts()
		swarm.move_formation(b, bp + dir * minf(sp * dt * k, d.length()))
		Hitch.lap_s("mission.adv.move", mq2)


## How far ahead of the formation's centre (toward where it's going) the foremost of its mass
## is; INF when none are left in it. Looked at twice a second.
func _column_head(b: Dictionary, dt: float) -> float:
	b["head_t"] = float(b.get("head_t", 0.0)) - dt
	if float(b["head_t"]) > 0.0:
		return float(b.get("head", INF))
	b["head_t"] = 0.5
	var back: Vector3 = b["column"]
	var best := INF
	for c in b["creatures"]:
		if Swarm.balive(c) and not Swarm.bdet(c):
			best = minf(best, Swarm.boff(c).dot(back))
	b["head"] = -best if best < INF else INF
	return float(b["head"])


## Where the flight is now (the lead point, on the ground): what "flight" waves roll on.
func _flight_pos() -> Vector3:
	return Vector3(lead.pos.x, 0.0, lead.pos.z)


## What a formation rolling on the flight rolls at: the lead point, or with march "surge_nearest" the pilot nearest
## it (the Developer's LASERJAGD notes 2026-10-22 #2: with the lead point ringing the nest, the herds the player was
## fighting rolled at that point, not at the pilots in among them, and stood off them).
func _surge_at(bp: Vector3, fp: Vector3) -> Vector3:
	if not bool(_march.get("surge_nearest", false)):
		return fp
	var best := fp
	var bd := _flat(bp, fp)
	var near: Array = []
	if p.alive and p.phase == "mech":
		near.append(p.pos)
	for cs in flight:
		var w = flight[cs]
		if w.alive and String(w.get("panic")) == "":
			near.append(w.pos)
	for q in near:
		var d := _flat(bp, q)
		if d < bd:
			bd = d
			best = Vector3(q.x, 0.0, q.z)
	return best


func _alive_fraction(group) -> float:
	var key := str(group)
	var fc: Array = _frac_cache.get(key, [-1.0, 1.0])
	if m.mission_t - float(fc[0]) < 0.25 and float(fc[0]) >= 0.0:
		return float(fc[1])
	var f := _alive_fraction_now(group)
	_frac_cache[key] = [m.mission_t, f]
	return f


## How many BETA the group (or groups) started with (counted once: the HUD asks every frame).
func _group_size(group) -> int:
	var key := str(group)
	if _size_cache.has(key):
		return int(_size_cache[key])
	var n := 0
	for g in (group if group is Array else [group]):
		for b in swarm.nest_blobs(int(groups[String(g)])):
			n += (b["creatures"] as Array).size()
	_size_cache[key] = n
	return n


func _alive_fraction_now(group) -> float:
	var total := 0
	var live := 0
	for g in (group if group is Array else [group]):
		for b in swarm.nest_blobs(int(groups[String(g)])):
			total += (b["creatures"] as Array).size()
			live += Scan.alive_n(swarm, b)  # (THE BETA STORE stage 3: the native head count)
	return float(live) / maxf(total, 1)


## The living creature of a formation nearest `at` (flat): [distance, position].
func _nearest_of(b: Dictionary, at: Vector3) -> Array:
	var bd := INF
	var bp := Vector3.ZERO
	var base: Vector3 = b["pos"]
	for c in b["creatures"]:
		if not Swarm.balive(c):
			continue
		var w: Vector3 = Swarm.bpos(c) if Swarm.bdet(c) else base + Swarm.boff(c)
		var d := _flat(w, at)
		if d < bd:
			bd = d
			bp = w
	return [bd, bp]


## The flight down for the "landed" cue: every living wingman on the ground at its post (or by
## the lead's spot), the pilot on the ground near theirs (knocked down or out of the machine counts:
## they're down). Keeps the land_wait calls going at a pilot who isn't.
func _all_landed(dt: float) -> bool:
	var lw: Dictionary = beat.get("land_wait", {})
	var r := float(lw.get("r", 150.0))
	var rest := true
	for cs in flight:
		var wm = flight[cs]
		if not wm.alive:
			continue
		var at: Vector3 = wm.story_post if wm.story_post != Vector3.INF else _lead_to
		var down: bool = wm.agl < 3.0 and _flat(wm.pos, at) < (40.0 if wm.story_post != Vector3.INF else r)
		if down and not _landed_at.has(cs):
			_landed_at[cs] = beat_t
			LogBatch.out("STORY %.1f LANDED %s (%.1f s into %s, %.0f m from its post, %.0f m from %s)" % [m.mission_t, cs, beat_t, beat.get("id", ""), _flat(wm.pos, at), _flat(wm.pos, _lead_to), "the lead's spot"])
		rest = rest and down
	var post: Vector3 = points.get("post", _lead_to)
	var me := p.downed or p.phase != "mech" or (not p.noe and p.agl < 3.0 and _flat(p.pos, post) < r)
	if me and not _landed_at.has("ME"):
		_landed_at["ME"] = beat_t
		LogBatch.out("STORY %.1f LANDED ME (%.1f s into %s, %.0f m from the post)" % [m.mission_t, beat_t, beat.get("id", ""), _flat(p.pos, post)])
	if rest and me:
		LogBatch.out("STORY %.1f the flight's all down (%.1f s into %s)" % [m.mission_t, beat_t, beat.get("id", "")])
		return true
	if not rest:
		return false
	# The rest are down, the pilot isn't: Kurosawa's calls, sharper each time; then on without them.
	_land_wait_t += dt
	var says: Array = lw.get("say", [])
	if _land_n < says.size() and _land_wait_t >= float(lw.get("after", 4.0)) and beat_t >= _land_next \
			and _queue.is_empty() and radio.current.is_empty():
		_say(String(says[_land_n]), true)  # (each once, in order)
		_land_n += 1
		_land_next = beat_t + float(lw.get("every", 8.0))
	if _land_wait_t >= float(lw.get("max", 45.0)):
		LogBatch.out("STORY %.1f the pilot's still not down after %.0f s: on without them" % [m.mission_t, _land_wait_t])
		return true
	return false


func _posted(r: float) -> bool:
	if not points.has("post") or _flat(p.pos, points["post"]) > r or p.noe or p.agl > 2.0:
		return false
	for wm in flight.values():
		if wm.alive and wm.story_post != Vector3.INF and (_flat(wm.pos, wm.story_post) > 25.0 or wm.agl > 2.0):
			return false
	return true


func _post_nudge(dt: float) -> void:
	var u: Dictionary = beat.get("until", {})
	if not u.has("posted") or not points.has("post") or not p.alive or p.phase != "mech":
		return
	var r := float(u["posted"])
	var d := _flat(p.pos, points["post"])
	var waiting := beat_t >= float(u.get("posted_after", 0.0)) and _cue_i >= (beat.get("cues", []) as Array).size() \
		and d > r and d < 400.0 and not p.noe and p.agl < 3.0
	if not waiting:
		_pn_t = 0.0
		if _pn_on:
			_pn_on = false
			hud.objective_key = _pn_key
			if _pn_test and _pn_test_ok and d <= r:
				LogBatch.out("POST NUDGE TEST PASS: on the post (%.0f m, needs %.0f) after the nudge" % [d, r])
		return
	_pn_t += dt
	if _pn_t >= 2.0:
		if not _pn_on:
			_pn_on = true
			_pn_key = hud.objective_key
			LogBatch.out("STORY %.1f post nudge: the pilot's down %.0f m from the post (needs %.0f): the key shows it" % [m.mission_t, d, r])
		hud.objective_key = "ON YOUR POST - %d m TO GO" % roundi(d - r + 1.0)
	var pn: Dictionary = beat.get("post_nudge", {})
	var says: Array = pn.get("say", [])
	if _pn_n < says.size() and _pn_t >= float(pn.get("after", 5.0)) and beat_t >= _pn_next and _queue.is_empty() and radio.current.is_empty():
		_say(String(says[_pn_n]), true)
		LogBatch.out("STORY %.1f post nudge: %.0f m from the post: %s" % [m.mission_t, d, says[_pn_n]])
		_pn_n += 1
		_pn_next = beat_t + float(pn.get("every", 10.0))


## A formation rolling in, its nearest now within r: called by the side it's really coming from.
func _call_contacts() -> void:
	var at: Vector3 = _callouts["at"]
	for bi in _advancing:
		var roll := int(_rolls.get(bi, 0))
		if int(_called.get(bi, -1)) == roll:
			continue
		var res := _nearest_of(swarm.blobs[bi], at)
		if float(res[0]) > float(_callouts["r"]):
			continue
		_called[bi] = roll
		var w: Vector3 = res[1]
		var brg := fposmod(rad_to_deg(atan2(w.x - at.x, -(w.z - at.z))), 360.0)
		var side: String = ["N", "E", "S", "W"][int(roundf(brg / 90.0)) % 4]
		if m.mission_t - float(_dir_said.get(side, -99.0)) < 14.0:
			if _log:
				LogBatch.out("STORY %.1f contact: formation %d from %03.0f (%s) %.0f m out, not called (that side was just called)" % [m.mission_t, bi, brg, side, res[0]])
			continue
		if m.mission_t < _callout_next:
			_called.erase(bi)  # (another call just went: this one in a moment, while it's still true)
			continue
		var lines: Array = _callouts["lines"].get(side, [])
		var pick := ""
		for k in lines.size():
			var id := String(lines[(_callout_n + k) % lines.size()])
			var who := String(radio.EVENTS[id][0]) if radio.EVENTS.has(id) else ""
			if flight.has(who) and flight[who].berserk:
				continue  # (past calling anything out)
			if who != "" and radio.speaker_ok(who):
				pick = id
				break
		if pick == "":
			continue
		_callout_n += 1
		_callout_next = m.mission_t + 5.0  # (4 s till 2026-10-18: the opening too compressed)
		_dir_said[side] = m.mission_t
		_queue.insert(0, [m.mission_t, pick, false, m.mission_t + 6.0])  # (time-critical: ahead of the talk)
		if ss != null and ss.evac != null:
			ss.evac.relay_say(pick)  # (a co-op client has no formations moving of its own to call: it hears the host's)
		if _log:
			LogBatch.out("STORY %.1f contact: formation %d from %03.0f (%s) %.0f m out: %s" % [m.mission_t, bi, brg, side, res[0], pick])


func _hud() -> void:
	_you_lead_tick()
	if Terrain.interior == null or not Terrain.interior.has_method("guides") or not Terrain.interior.guides():  # (BLACK MARROW marks its own way down: this put it back under the Hive every tick)
		hud.waypoint = _waypoint()
	hud.waypoint_hidden = bool(beat.get("no_mark", false)) and not detour.has("waypoint")  # (THE SEAWALL's wall: no marks, it's in front of you)
	if ss != null and ss.solo_gone():
		hud.waypoint = ss.solo_home()  # (home alone: the way home, whatever the flight's doing)
		hud.waypoint_hidden = false
		hud.objective = "RTB ALONE - BASE"
	if _cover != _plan_cover:
		_plan_cover = _cover
		_plan_update("covering a downed pilot" if _cover else "cover over")
	_marker()
	if _mk_say != "" and beat_t >= _mk_say_t:
		_queue.append([m.mission_t, _mk_say, false])  # (behind the beat's own opening lines)
		_mk_say = ""
	# (the tallies' text five times a second, not every tick: the HUD's static layer that shows it redraws on its own
	# slower clock anyway; perf 2026-11-08, ~0.25 ms a tick in THE SEAWALL's surge)
	if absf(m.mission_t - _hud_txt_at) < HUD_TXT_DT:
		return
	_hud_txt_at = m.mission_t
	var alive := 1 if p.alive else 0
	var total := flight.size() + 1
	if sortie:
		total = 1
		for w in Game.wing:
			if OtherWing.owns(w.slot) or TsfFight.owns(w.slot):
				continue  # (THE OTHER FLIGHT isn't in the flight's tally; nor are THE TSF FIGHT's)
			total += 1
			if w.alive:
				alive += 1
	for wm in flight.values():
		if wm.alive and not sortie:
			alive += 1
	var lz := 0
	for cr in swarm.lasers:
		# (not a hidden group's: a hunt's Laser-class nobody has found yet aren't on the tally; THE CULL's stand awake from
		# the start, and the count gave away how many there were)
		if Swarm.balive(cr) and not swarm.blobs[Swarm.bblob(cr)].get("asleep", false) and not swarm.blobs[Swarm.bblob(cr)].get("hidden", false):
			lz += 1
	var fname := String(data.get("flight_name", "FLIGHT"))
	if m.radio != null and (sortie or m.radio.sortie_flight):
		fname = m.radio.flight_label()  # (a sortie: its FLIGHT CALLSIGN, "HAYATE 4/4")
	hud.laser_text = "%s %d/%d" % [fname, alive, total]
	if not swarm.lasers.is_empty():  # (a story with no Laser-class at all, e.g. Tutorial 2: no laser tally)
		hud.laser_text += "   LASER %d" % lz
	if beat.get("show_km", true) and timer <= 0.0 and String(beat.get("key", "")) == "":
		hud.objective_key = "%.1f km" % (_flat(p.pos, hud.waypoint) / 1000.0)
