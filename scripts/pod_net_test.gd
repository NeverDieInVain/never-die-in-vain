extends RefCounted
## Forced two-process checks of THE POD CARRY in co-op (scripts/pod_carry.gd, NET_PROTOCOL 92). Both games get the same
## --podnet=<mode> and --staypod; tools/mp_test.sh runs them, e.g.
##   HEADLESS=1 tools/mp_test.sh -t 45 -a cruise -x "--podnet=guest_ai --staypod" -y "--podnet=guest_ai --staypod"
## Modes (the grabbing ones want -y "... --wing-rescue=off" so that the AI leaves the pod to the human):
##   guest_ai    the guest ejects; the AI wing comes for the pod. The guest presses J once in the hand: nothing happens.
##   host_grab   the guest ejects; the host is put beside the pod, grabs it and is put back at its start: set down.
##   guest_grab  the host ejects; the guest is put beside the pod, grabs it (HandGrab, the real button's path), set down.
##   guest_drop  the same; the guest is knocked down with the pod in its hand: dropped.
##   cling       the guest ejects; the host keeps three Tank-class latching onto it, the J, the flight and all, till the pod's down:
##               none may be on it when it lands. (A mission with Tank-class in it: THE LINE's --beat=kill_push1.)
##   host_grab_foot, guest_grab_foot, guest_drop_foot   the same with the ejected pilot out of the pod and on foot (its FOOT_AT s).
## PODNET lines on both logs, once a second.

const T0 := 6.0  # s of mission time: the J
static var _start := Vector3.INF
static var _ejected := false
static var _j_tried := false
static var _got_at := -1.0
static var _next_log := 0.0
static var _next_try := 0.0
static var _knocked := false


const FOOT_AT := T0 + 9.0
static var _foot := false
static var _left := false


static func step(m, mode: String) -> void:
	var me = m.player
	var lr = m.last_resort
	var t: float = m.mission_t
	_foot = mode.ends_with("_foot")
	mode = mode.trim_suffix("_foot")
	if _foot and _ejected and not _left and t >= FOOT_AT and lr.can_leave_pod():
		_left = true
		lr.leave_pod()
		LogBatch.out("PODNET %.1f out of the pod: phase %s" % [t, me.phase])
	if _start == Vector3.INF and t >= 3.0:
		_start = me.pos  # (not the very first tick: a guest isn't at its start yet)
	var host: bool = Net.is_host()
	var ejector_is_guest: bool = mode in ["guest_ai", "guest_force", "host_grab", "cling"]
	if t >= T0 and not _ejected and host != ejector_is_guest and me.phase == "mech":
		_ejected = true
		me.jump_lost = true
		lr.press_eject()
		LogBatch.out("PODNET %.1f J: phase %s" % [t, me.phase])
	if mode == "cling":
		_cling(m, me, lr, t, host)
	if mode == "guest_force" and host and t >= T0 + 7.0 and PodCarry.grabs == 0:  # (the AI's grab with both guns in hand, put there rather than waited for)
		var pod = PodCarry.nearest_pod(me.pos, 1.0e7)
		for w in Game.wing:
			if pod != null and w is Wingman and w.alive and w.phase == "mech" and not w.scripted:
				w.pos = (pod.pos as Vector3) - Basis(Vector3.UP, float(w.yaw)) * PodCarry.HAND_AT
				w.pos.y = pod.pos.y + 5.0
				w.agl = 5.0
				w.vel = Vector3.ZERO
				LogBatch.out("PODNET %.1f %s put beside the pod: %s" % [t, w.callsign, PodCarry.grab(w, pod, w._carry_hand())])
				break
	if mode == "guest_ai" and not host and me.carried_by != null and not _j_tried:
		_j_tried = true
		lr.press_eject()
		LogBatch.out("PODNET %.1f J pressed in the hand: phase %s, can leave %s" % [t, me.phase, lr.can_leave_pod()])
	if mode == "guest_grab" and host and t >= T0 + 10.0:
		for e in PodCarry.carried.values():
			PodCarry.home[e[0].get_instance_id()] = e[0].pos  # (a guest doesn't know where the host holds its home: bring home to it, the host's own check then sets it down)
	if (mode == "host_grab" and host) or (mode in ["guest_grab", "guest_drop"] and not host):
		_grabber(m, me, mode, t)
	if t >= _next_log:
		_next_log = t + 1.0
		_log_state(m, me, lr, t, host)


static var _cl_was := ""
static var _cl_done := false


static func _cling(m, me, lr, t: float, host: bool) -> void:
	if not host:
		var s := "%s %s, %d on it" % [me.phase, "down" if me.grounded else "in the air", lr.pod_clingers if me.phase == "pod" else m.cling_parts.size()]
		if s != _cl_was:
			_cl_was = s
			LogBatch.out("PODNET %.2f CLING guest: %s" % [t, s])
		return
	var sw = Game.swarm
	for p in sw.targets:
		if not (p is RemotePilot) or _cl_done or t < T0 - 1.5:
			continue
		_cl_done = p.phase == "pod" and p.grounded
		var n: int = (sw.latched.get(p.slot, []) as Array).size()
		for b in sw.blobs:
			for c: Dictionary in b["creatures"]:
				if n >= 3 or _cl_done or sw._cling_full(p):
					break
				if sw.bkind(c) == "tank" and sw.balive(c) and not sw.bdet(c):
					sw._break_off(c, b)
					sw._latch_on(c, p, Vector3.ZERO, p.sim_pos + Vector3(0, 8.0, 0))
					n += 1
		var s := "%s %s, %d on it" % [p.phase, "down" if p.grounded else "in the air", n]
		if s != _cl_was:
			_cl_was = s
			LogBatch.out("PODNET %.2f CLING host sees the guest: %s" % [t, s])


static func _grabber(m, me, mode: String, t: float) -> void:
	var mine := -1
	for s in PodCarry.held:
		if int(PodCarry.held[s][0]) == int(me.slot):
			mine = int(s)
	if mine >= 0:
		if _got_at < 0.0:
			_got_at = t
			LogBatch.out("PODNET %.1f the pod of slot %d is in my hand" % [t, mine])
		if t < _got_at + 2.0:
			_hold(me, me.pos)
		elif mode == "guest_drop":
			if not _knocked:
				_knocked = true
				me.knock_down("TEST")
				LogBatch.out("PODNET %.1f knocked down, pod in hand: downed %s" % [t, me.downed])
		else:
			_hold(me, _start + Vector3(0, 6, 0))  # (home: PodCarry sets it down within DELIVER_R of where this pilot started)
		return
	if _got_at >= 0.0 or me.phase != "mech":
		return
	var o = PodCarry.nearest_pod(me.pos, 1.0e7)
	if o == null or (_foot and o.phase != "foot"):
		return
	var at: Vector3 = o.pos - Basis(Vector3.UP, float(me.yaw)) * PodCarry.HAND_AT
	at.y = o.pos.y + 5.0  # (from the pod, not the terrain: it may have come down under a roof)
	_hold(me, at)
	m.player_model.holster_hand(0, true, false)
	if t < _next_try:
		return
	_next_try = t + 1.5
	var cq = Game.sword
	var via := "HandGrab"
	if cq != null and cq.get("grab") != null:
		cq.grab._start(0)
	else:
		via = "player_grab"
		PodCarry.player_grab(me, 0)
	LogBatch.out("PODNET %.1f reaching for slot %d's pod through %s (host %s, can_grab %s; agl %.1f, %.0f m/s, downed %s, pinned %s, hand to pod %.1f m, pod agl %.2f, pod %s, terrain under the spot %.1f, mine %s)" % [t, int(o.slot), via, Net.is_host(), PodCarry.can_grab(me, o, 0), me.agl, Vector2(me.vel.x, me.vel.z).length(), me.downed, me.pinned, PodCarry.hand_pos(me, 0).distance_to(o.pos), o.agl, (o.pos as Vector3).round(), Terrain.height(at.x, at.z), (me.pos as Vector3).round()])


static func _hold(me, at: Vector3) -> void:
	me.pos = at
	me.prev_pos = at
	me.vel = Vector3.ZERO
	me.noe = false
	me.hover = true
	me.grounded = false
	me.agl = at.y - Terrain.height(at.x, at.z)


static func _log_state(m, me, lr, t: float, host: bool) -> void:
	var gaps := []
	for s in PodCarry.held:
		var o = PodCarry.pilot(int(s))
		var c = PodCarry.pilot(int(PodCarry.held[s][0]))
		if o != null and c != null:
			gaps.append("slot %d in %d's hand %d, gap %.1f m, %.0f m up, carrier at %s, home %s, start %s, arm %.2f, gun gone %s" % [int(s), int(c.slot), int(PodCarry.held[s][1]), (o.pos as Vector3).distance_to(PodCarry.pod_at(c, int(PodCarry.held[s][1]))), o.agl,
				(c.pos as Vector3).round(), str(PodCarry.home.get(c.get_instance_id(), "-")), _start.round(), PodCarry.model_of(c).arm_ovr_w[int(PodCarry.held[s][1])], PodCarry.model_of(c).gun_dropped[int(PodCarry.held[s][1])]])
	LogBatch.out("PODNET %.1f %s me slot %d %s grounded %s carried %s saved %s can leave %s armour %.0f clingers %d | held: %s | saved %d dropped %d grabs %d" % [t, "HOST" if host else "GUEST", int(me.slot), me.phase,
		me.grounded, me.carried_by != null, me.pod_saved, lr.can_leave_pod(), lr.pod_hull, lr.pod_clingers, "; ".join(gaps) if not gaps.is_empty() else "-", PodCarry.saved, PodCarry.dropped, PodCarry.grabs])
