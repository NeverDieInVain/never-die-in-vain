class_name LivePilot
extends RefCounted
## --auto=live (tools/trailer: "live flight" footage only): a capture autopilot that flies the way a
## skilled human plays, from the seat, in a story mission's real fight (the mission's own radio, wing
## and cues keep running; e.g. -- --debug-scene=lj_nest --auto=live). Never used in play or tests.
##   - NOE on the deck the whole way: hugs the ground, hops what's in the way (trees, roofs, a
##     Destroyer-class line), boost held in long stretches (never flickered: main._gate_boost).
##   - smooth lines: the steer is eased (no snap-turns), a lazy weave on the long run-in.
##   - firing passes: at the nearest Laser-class in sight (else the BETA ahead), guns laid on it
##     smoothly, pintles on the big ones; past it, it extends, then comes round for the next pass.
##   - the laser warning: chaff (Y, the hand's jab) and straight down on the deck.
##   - head glances (free-look) at the wing now and then, and at whatever's beside the pass.
##   - the first seconds with the wing (FORM_T): their pace, no guns; then it breaks forward.
## Flags: --live-chaff=<s> earliest mission time for the chaff (default 0: on the first warning);
## --live-end=<s>: from then on mortal (--invuln off) and it pops up over the ceiling after the
## nearest Laser-class, the mistake that kills (the desperate ending); --live-form=<s> (FORM_T).

var m: Node
var _turn := 0.0
var _pitch := 0.0
var _last_t := -1.0
var _extend_t := -10.0  # mission_t the last pass went by: fly on straight for a bit
var _extend_yaw := 0.0
var _chaffed := false
var _chaff_at := 0.0
var _look := Vector2.INF
var _look_until := -1.0
var _next_glance := 4.0
var _rng := RandomNumberGenerator.new()
var _log_t := -10.0
var _end_t := INF
var _form_t := 3.5
var _ended := false


func _init(main: Node) -> void:
	m = main
	_rng.seed = 18
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--live-chaff="):
			_chaff_at = float(a.substr(13))
		elif a.begins_with("--live-end="):
			_end_t = float(a.substr(11))
		elif a.begins_with("--live-form="):
			_form_t = float(a.substr(12))


static func _lpos(sw: Swarm, l: Dictionary) -> Vector3:
	return Swarm.bpos(l) if Swarm.bdet(l) else (sw.blobs[Swarm.bblob(l)]["pos"] as Vector3) + Swarm.boff(l)


func fly() -> Dictionary:
	var p: PilotMech = m.player
	var t: float = m.mission_t
	var dt := clampf(t - _last_t, 0.0, 0.1) if _last_t >= 0.0 else 1.0 / 60.0
	_last_t = t
	if p.phase != "mech" or p.downed or not p.alive:
		_set_look(Vector2.INF)
		return m.story.autopilot({}) if m.story != null else {}
	var sw: Swarm = m.swarm
	var ln: LaserNet = m.lasers
	var a := {"noe": true, "w": 1.0}
	var hv := Vector3(p.vel.x, 0, p.vel.z)
	var fwd := Vector3(-sin(p.yaw), 0, -cos(p.yaw))
	var eye := p.pos + Vector3(0, 6.0, 0)

	# The goal: the nearest living Laser-class (the run-in aims at the group's middle).
	var goal := Vector3.INF
	var gd := INF
	var shot := {}  # what the guns go for
	var sd := INF
	for l in sw.lasers:
		if not Swarm.balive(l):
			continue
		var lp := _lpos(sw, l)
		var d := Vector2(lp.x - p.pos.x, lp.z - p.pos.z).length()
		if d < gd:
			gd = d
			goal = lp
		if Swarm.bdet(l) and d < 520.0 and d < sd:
			var to := (lp - p.pos)
			if fwd.dot(Vector3(to.x, 0, to.z).normalized()) > 0.6 and Wingman._sight(eye, Wingman._aim_point(l)):
				sd = d
				shot = l
	if goal == Vector3.INF:
		goal = m.hud.waypoint if m.hud.waypoint != Vector3.ZERO else p.pos + fwd * 500.0
		gd = Vector2(goal.x - p.pos.x, goal.z - p.pos.z).length()
	if shot.is_empty():
		# Whatever is in front within reach: the guns churn through it on the way.
		var best := 330.0
		for c in sw.near(p.pos + fwd * 160.0, 200.0):
			var to: Vector3 = Swarm.bpos(c) - p.pos
			var fl := Vector3(to.x, 0, to.z)
			var d := fl.length()
			if d < best and d > 25.0 and fwd.dot(fl.normalized()) > 0.8:
				best = d
				shot = c
		sd = best

	# Steering: a lazy weave on the run-in; at the target a pass, then extend, then round again.
	var steer := goal
	if gd > 650.0:
		var side := Vector3(-fwd.z, 0, fwd.x)
		steer = goal + side * 90.0 * sin(t * 0.45)
	var to_goal := Vector3(goal.x - p.pos.x, 0, goal.z - p.pos.z)
	if gd < 90.0 and t - _extend_t > 6.0:
		_extend_t = t
		_extend_yaw = p.yaw + _rng.randf_range(-0.35, 0.35)
	var want_yaw := atan2(-(steer.x - p.pos.x), -(steer.z - p.pos.z))
	if t - _extend_t < 3.2:
		want_yaw = _extend_yaw  # past it: on through, out the far side, then round
	elif not shot.is_empty() and sd < 260.0:
		var sp: Vector3 = Swarm.bpos(shot)
		want_yaw = atan2(-(sp.x - p.pos.x), -(sp.z - p.pos.z))  # nose onto it for the burst
	var want := clampf(wrapf(want_yaw - p.yaw, -PI, PI), -0.55, 0.55)
	_turn = move_toward(_turn, want, dt * 1.6)  # the hand on the mouse: eased, never a snap
	a["turn"] = _turn

	# Height: on the deck; over what's in the way; a hop over a Destroyer-class line.
	var top: float = m._obstacle_top(hv, clampf(hv.length() * 2.5 + 60.0, 120.0, 420.0))
	var need := top - p.ground_h + 9.0
	var dline: float = sw.destroyer_ahead(p.pos, hv.normalized(), 220.0) if hv.length() > 1.0 else INF
	if dline < INF:
		need = maxf(need, 26.0)
	var warned := ln.level >= 2
	a["jump"] = p.agl < need and not (warned and dline == INF)
	a["descend"] = (need <= 0.0 and p.agl > 6.5) or (warned and dline == INF and p.agl > 3.0)

	# Boost: long burns on the run-in and through the pass (main gates it: held, never flickered).
	var hs := hv.length()
	a["boost"] = p.heat < 70.0 and (gd > 300.0 or warned) and hs < 125.0
	if hs > 150.0:
		a["w"] = 0.0  # (off the throttle: fast, not a blur)
	if t < _form_t:
		# With the wing at the start: their pace, guns cold, then the break forward.
		a["boost"] = false
		a["w"] = 0.5 if hs < 45.0 else 0.0

	# The laser warning: chaff out (the hand's jab on the button), on the deck.
	if warned and not _chaffed and t >= _chaff_at and Game.chaff != null and Game.chaff.loads > 0:
		_chaffed = true
		m.cockpit.gesture("chaff")
		if Game.chaff.deploy(p):
			m.radio.event("chaff", false, true)
		LogBatch.out("LIVE %.1f chaff (laser level %d, charge %.2f)" % [t, ln.level, ln.charge])

	# Guns: laid on the target smoothly, fire while it's in front.
	var want_p := deg_to_rad(-4.0)
	var firing := false
	if not shot.is_empty():
		var tp: Vector3 = Wingman._aim_point(shot) if Swarm.bkind_or(shot, "") == "laser" else Swarm.bpos(shot) + Vector3(0, 1.5, 0)
		var dd := tp - eye
		want_p = clampf(atan2(dd.y, Vector2(dd.x, dd.z).length()), deg_to_rad(-30), deg_to_rad(20))
		var fl := Vector3(dd.x, 0, dd.z).normalized()
		firing = fwd.dot(fl) > 0.93
	if t < _form_t:
		firing = false
	if t >= _end_t:
		# The end: mortal, and up over the line after the nearest Laser-class (it sees you first).
		if not _ended:
			_ended = true
			p.invuln = false
			p.invuln_downs = false
			if m.story != null:
				m.story._invuln_arg = false
			LogBatch.out("LIVE %.1f the end: mortal, popping up over the ceiling" % t)
		if p.alive:
			p.invuln = false
		a["jump"] = p.agl < 70.0
		a["descend"] = false
		a["boost"] = false
		a["w"] = 0.4
		if goal != Vector3.INF:
			var dd2 := (goal + Vector3(0, 4.0, 0)) - eye
			want_p = clampf(atan2(dd2.y, Vector2(dd2.x, dd2.z).length()), deg_to_rad(-30), deg_to_rad(20))
			firing = true
			shot = {"kind": "laser"}
	_pitch = lerpf(_pitch, want_p, 1.0 - exp(-5.0 * dt))
	p.aim_pitch = _pitch
	a["fire"] = firing
	m.weapons.use_pintles = firing and (Swarm.bkind_or(shot, "") in ["laser", "grappler", "destroyer", "fort"] or sd < 120.0)

	_glances(t, p)
	if t - _log_t > 1.0:
		_log_t = t
		LogBatch.out("LIVE %.1f goal %.0f m shot %s %.0f m agl %.0f speed %.0f heat %.0f laser %d fire %s turn %.2f" % [t, gd,
			Swarm.bkind_or(shot, "-"), sd, p.agl, hv.length(), p.heat, ln.level, firing, _turn])
	return a


## Free-look glances: at a wingman out to the side now and then (as a pilot checks the wing).
func _glances(t: float, p: PilotMech) -> void:
	if t < _look_until:
		return
	if _look != Vector2.INF:
		_set_look(Vector2.INF)
		_next_glance = t + _rng.randf_range(3.5, 6.0)
		return
	if t < _next_glance:
		return
	var best := Vector2.INF
	var bd := 600.0
	for w in Game.wing:
		if w is Wingman and w.alive:
			var to: Vector3 = w.pos - p.pos
			var d := Vector2(to.x, to.z).length()
			var rel := wrapf(atan2(-to.x, -to.z) - p.yaw, -PI, PI)
			if d < bd and absf(rel) > deg_to_rad(25.0) and absf(rel) < deg_to_rad(110.0):
				bd = d
				best = Vector2(clampf(rel, deg_to_rad(-80), deg_to_rad(80)), deg_to_rad(-4.0))
	if best == Vector2.INF:
		best = Vector2(deg_to_rad(_rng.randf_range(35.0, 55.0)) * (1.0 if _rng.randf() < 0.5 else -1.0), deg_to_rad(-6.0))
	_set_look(best)
	_look_until = t + _rng.randf_range(0.9, 1.5)


func _set_look(v: Vector2) -> void:
	_look = v
	m.cockpit.auto_look = v
