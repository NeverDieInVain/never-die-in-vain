extends RefCounted
## WHERE THE AI TAKES A POD, checked (scripts/pod_carry.gd; the Developer 2026-12-22, a player's "he drop me outside the wall"). Host, solo.
##   --podnet=drop_audit   at DROP_T (then every 40 s) every wingman's drop-off as PodCarry would pick it for your pod where you are:
##                         dry or sea, the side of THE SEAWALL, how near the BETA are. PODDROP AUDIT lines.
##   --podnet=drop_run     your pod is put down at --podat=x,z (or, on a walled coast, --podseg=i --podoff=m: m out from the middle
##                         of the wall's segment i, minus = inland), a wingman beside it takes it: where it goes and where you end.
##                         PODDROP lines, one every 4 s. --poddown=S: that carrier is knocked down S s after the grab.
##                         --podcap=M: a laser ceiling M m over the ground for it.
## --podt=S: when (s of mission time; 8).

static var _next := 0.0
static var _out := false
static var _grab_t := -1.0
static var _who = null
static var _knocked := false
static var _spot := Vector3.INF
static var _done := false


static func _arg(k: String, d: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with(k + "="):
			return a.substr(k.length() + 1)
	return d


static func where(p: Vector3) -> String:
	var sw = SeawallSite.current
	var side := ""
	if sw != null and is_instance_valid(sw):
		side = ", BEHIND the wall" if PodCarry._behind_wall(sw, p) else ", OUTSIDE the wall"
	var bd := PodCarry._herd_d(p)
	return "(%.0f, %.0f) %s%s, clear %s, nearest formation's edge %.0f m" % [p.x, p.z, "dry" if PodCarry._dry(p) else "SEA", side, PodCarry._clear(p, PodCarry.SAFE_CLEAR), bd]


static func step(m, mode: String) -> void:
	var t: float = m.mission_t
	var t0 := float(_arg("--podt", "8"))
	if t < t0:
		return
	if mode == "drop_audit":
		if t < _next:
			return
		_next = t + 40.0
		LogBatch.out("PODDROP AUDIT %.0f you %s; your start %s" % [t, where(m.player.pos), where(PodCarry._hstart.get(int(m.player.slot), m.player.pos))])
		var seen := {}
		for w in Game.wing:
			if w is Wingman and w.alive and not seen.has((w._home_pt as Vector3).snapped(Vector3.ONE * 200.0)):  # (one line a place, not a pilot)
				seen[(w._home_pt as Vector3).snapped(Vector3.ONE * 200.0)] = true
				var h: Vector3 = PodCarry._goal_for(w._home_pt if w._home_pt != Vector3.INF else w.pos, m.player.pos)
				LogBatch.out("PODDROP AUDIT %.0f %s takes it to %s, %.0f m off (home %s)" % [t, w.callsign, where(h), Vector2(h.x - w.pos.x, h.z - w.pos.z).length(), where(w._home_pt)])
		return
	_run(m, t)


static func _run(m, t: float) -> void:
	var me = m.player
	if not _out:
		_out = true
		var sw = SeawallSite.current
		var at := _arg("--podat", "")
		if at != "":
			_spot = Vector3(float(at.get_slice(",", 0)), 0.0, float(at.get_slice(",", 1)))
		elif sw != null:
			var i := int(_arg("--podseg", str(sw.seg_a.size() / 2)))
			var c: Vector2 = (sw.seg_a[i] + sw.seg_b[i]) * 0.5 + sw.seg_n[i] * float(_arg("--podoff", "250"))
			_spot = Vector3(c.x, 0.0, c.y)
		else:
			_spot = me.pos
		_spot.y = Terrain.height(_spot.x, _spot.z)
		me.pos = _spot + Vector3(0.0, 2.0, 0.0)
		me.vel = Vector3.ZERO
		me.jump_lost = true
		LogBatch.out("PODDROP %.1f you eject at %s: phase %s" % [t, where(me.pos), me.phase])
	if me.phase == "mech" and PodCarry.grabs == 0:
		if t >= _next:
			var lr = m.last_resort
			LogBatch.out("PODDROP %.1f J: lock %s no_eject %s alive %s death %.1f crippled %s jump_lost %s fail %.1f" % [t, lr.story_lock, lr.no_eject, me.alive, lr._death_t, me.crippled(), me.jump_lost, lr._eject_fail_t])
		me.downed = true  # (J wants a machine that's lost: LastResort.can_eject)
		m.last_resort.press_eject()
	if PodCarry.grabs == 0 and PodCarry.grabbable(me):
		me.pos = _spot + Vector3(0.0, EjectPod.REST_H, 0.0)  # (the block's flight started at the machine as drawn: put where it was asked for)
		for w in Game.wing:
			if w is Wingman and w.alive and w.phase == "mech" and not w.hostile:
				w.scripted = false
				w.pos = (me.pos as Vector3) - Basis(Vector3.UP, float(w.yaw)) * PodCarry.HAND_AT
				w.pos.y = me.pos.y + 3.0
				w.agl = 3.0
				w.vel = Vector3.ZERO
				if PodCarry.grab(w, me, w._carry_hand()):
					_who = w
					_grab_t = t
					w.rescue_role = "carry"
					LogBatch.out("PODDROP %.1f %s takes it at %s, for %s" % [t, w.callsign, where(me.pos), where(PodCarry.home[w.get_instance_id()])])
					break
	var cap := _arg("--podcap", "")
	if cap != "" and _who != null and is_instance_valid(_who):
		_who._ceiling = Terrain.surface(_who.pos.x, _who.pos.z) + float(cap)  # (held there: LaserNet's own reading put off)
		_who._ceiling_t = 1.0
	var dn := float(_arg("--poddown", "-1"))
	if _who != null and is_instance_valid(_who) and dn >= 0.0 and not _knocked and t >= _grab_t + dn:
		_knocked = true
		_who.knock_down("TEST")
	if not _done and me.pod_saved:
		_done = true
		LogBatch.out("PODDROP %.1f RESULT saved after %.0f s at %s" % [t, t - _grab_t, where(me.pos)])
	if t >= _next:
		_next = t + 4.0
		LogBatch.out("PODDROP %.1f you %s %s%s" % [t, me.phase, where(me.pos), "" if _who == null or not is_instance_valid(_who) else "; %s %s at %s, %.0f m up, %s %s, down %s" % [
			_who.callsign, _who.rescue_role, "carrying" if PodCarry.carrying(_who) else "empty", _who.agl, _who.phase, _who.panic, _who.downed]])
