class_name SupportCarry
extends RefCounted
## THE SUPPORT CARRY (a player's suggestion the Developer passed on 2026-12-22: "Allow wingmates to perform a supporting carry
## on you during a withdrawal"): with a withdrawal called and the machine in no state to make it alone (propellant at joker, or
## critical damage), a second call to CP or the flight lead brings one or two AI wingmen, who take the TSF between them, arms
## round it, and haul it home. docs/support_carry.md.
##   - ASK: the radio wheel, 6 > CP (or the flight lead) > SUPPORT CARRY (RadioWheel.cmd_ok "carry" -> can_ask, _cp_answer -> ask).
##   - COME: the nearest one or two able wingmen (able) fly to your sides. Low and slow (LOCK_*): they take hold. The first one
##     there starts hauling; the second closes up on the other side.
##   - HAUL: the first is the ANCHOR: it flies (this script's drive, as the Wingman's puppet), everyone else's place is worked
##     out from it. V_ONE with one, V_TWO with two, x FLAT with no power of your own (tanks dry). Upright,
##     HAUL_H m up, under the laser ceiling whatever's in the way: nobody's carried up into a Laser-class's sight.
##   - WHAT IT COSTS: the carriers don't fire at all; the arm you have over a carrier's shoulders has its gun on the hip, the
##     other hand and the pintles still fire (ahead, the mouse swings the head and guns: PilotMech.haul).
##   - IT ENDS: home (set down on your feet); I (either way: waved off / let go); a carrier lost, down, cracked, swarmed
##     (SWARMED on its hull), dry or without a unit; you swarmed, down or out of the machine; STUCK_S without getting anywhere.
##     All of it lets go at once: with two on you, losing one drops you. No new carry for COOL_S.
## CO-OP: the host runs it (`jobs`), for any human in its sortie. Each change is one "scar" fx to everyone (`held`, by the carried
## slot), and every screen then draws the carried machine and the second carrier from the anchor it already sees: nothing per
## frame on the wire. A guest's own game moves its own machine (PilotMech.haul -> ride) and its state goes out as ever. A
## guest's I: "scag". An older client ignores both kinds, so NET_PROTOCOL stays.
## HUMANS CARRYING HUMANS (the second round): docs/support_carry.md says what's missing; `held` and the drawing don't care who
## the carriers are.
## Cost: nothing while nobody's carried (two empty-dictionary checks a tick). Log: SUPPORTCARRY lines. Tests: the debug scenes
## support_carry_*.

static var GAP := 7.6 if CarryPose.old else 9.5  # m between the carried machine's middle and a carrier's
const V_TWO := 75.0  # m/s (270 km/h) with two
const V_ONE := 47.0  # m/s (170 km/h) with one: a Destroyer-class runs as fast
const FLAT := 0.6  # x with no power of your own
const ACC := 14.0  # m/s2: three machines on two machines' units
const TURN := deg_to_rad(35.0)  # rad/s
const HAUL_H := 8.0  # m over the ground ahead
const HAUL_H_FLAT := 5.0
const CLIMB := 12.0  # m/s
const SINK := 16.0
const HAUL_BURN := 0.06  # % a second on top of the carrier's own
const OWN_BURN := 0.04  # % a second: the carried machine's units helping, while it has any
const GO_S := 3.5  # s after the answer that they set off (once CP has said it)
const COME_R := 2500.0  # m: no wingman further off than this comes
const COME_V := 130.0
const COME_MAX := 60.0  # s to get hold of you
const LOCK_R := 9.0  # m from its place at your side
const LOCK_V := 45.0  # m/s: you at most this fast
const LOCK_AGL := 20.0  # m: and this low
const FUEL_MIN := 30.0  # % propellant a carrier needs
const SWARMED := 2  # clinging to a carrier
const SWARMED_ME := 4  # clinging to the carried machine
const LOOK_S := 4.0  # s ahead it looks for what stands in the way (_look)
const LANES := [0.0, 0.35, -0.35, 0.7, -0.7, 1.1, -1.1, 1.5, -1.5]
const CLEAR := 4.0  # m over a top
const BLEND := 1.0  # s to close up into place
const ARRIVE_R := 40.0  # m from home: put down here
const BRAKE := 8.0  # m/s2 it slows at for that
const STUCK_S := 25.0
const NEAR_R := 150.0  # m from home: crawling here (NEAR_V, for NEAR_S), it's put down where it is
const NEAR_V := 5.0
const NEAR_S := 4.0
const STOP_V := 1.5  # hanging still against something this long: no way through
const STOP_S := 10.0
const PUT_MAX := 12.0  # s to be put down where it is, or it's let go of all the same
const STUCK_M := 40.0
const COOL_S := 20.0
const APART_S := 2.5  # s after letting go in which the machines don't bump each other (TsfBodies)
const TELL_S := 5.0
const LOW_MAX := 4.0  # m under its carriers it's let down onto lower ground
const PART_S := 1.5  # s the carriers step out to their own sides before they're the wing's again (they crossed through you)

const S_COME := 1  # the "scar" stages
const S_HAUL := 2
const S_HOME := 3
const S_OFF := 4  # waved off / let go
const S_LOST := 5  # a carrier lost or in trouble
const S_SWARMED := 6
const S_STUCK := 7
const S_LATE := 8  # they never got hold
const S_NONE := 10  # asked, and nobody to spare
const S_GONE := 9  # nothing to say (you're out of the machine)

static var jobs := {}  # (host) carried slot -> the job
static var held := {}  # (every machine) carried slot -> {"w": [left slot, right slot] (-1 none), "a": the anchor's side, "t": s, "off": {slot: Vector3}}
static var granted := {}  # (host) guests CP let go home (RadioWheel._cp_answer)
static var _main = null
static var _cool := {}  # (every machine) slot -> no new carry until
static var _apart := {}  # carried slot -> [the carriers, until] (paired)
static var _t := 0.0
static var _stage := 0  # this machine's own pilot
static var _goal := Vector3.INF
static var _say := ""
static var _say_t := 0.0
static var _was_hint := false
static var test_goal := Vector3.INF  # (debug scenes: where home is)
static var ended := 0  # (tests) the last carry's end stage


static func reset(m) -> void:
	_main = m
	jobs = {}
	held = {}
	granted = {}
	_cool = {}
	_apart = {}
	_t = 0.0
	_stage = 0
	_goal = Vector3.INF
	_say_t = 0.0
	_was_hint = false
	test_goal = Vector3.INF
	ended = 0


# --- who, and whether ---

## No power of its own: the tanks dry (flamed out). Both jump units gone isn't this: that machine's about to go up (LastResort's doom_t).
static func flat_out(p) -> bool:
	if p is PilotMech:
		return float(p.propellant) <= 0.0
	var ss = _ss()
	if ss != null and ss.reports.has(int(p.slot)) and float(ss.reports[int(p.slot)][0]) <= 0.0:
		return true
	return false


## Both jump units gone: it blows in seconds, nobody holds on to that.
static func _doomed(p) -> bool:
	if p is PilotMech:
		return p.jump_lost
	var mdl = PodCarry.model_of(p)
	var units := (1 << PilotMech.PART_BITS.find("l_jump")) | (1 << PilotMech.PART_BITS.find("r_jump"))
	return mdl != null and int(mdl.broken) & units == units


static func _ss():
	var st = _main.story if _main != null else null
	return st.ss if st != null and is_instance_valid(st) else null


## Critical damage: a jump unit gone, both legs gone, or the torso nearly through.
static func critical(p) -> bool:
	return p.one_jump_lost() or p.legless() or p.part_ratio("torso") < 0.3


## This machine's own pilot: is SUPPORT CARRY on the wheel now? A withdrawal called or ordered first, then the state of the machine.
static func can_ask(m, slot: int, loose := false) -> bool:
	if m != _main:
		reset(m)
	var ss = _ss()
	if ss == null or String(m.story.ending) != "":
		return false
	var out: bool = ss._withdrawn or ss.aborted or ss.recalled or ss.solo_gone() or granted.has(slot)
	if slot != Net.my_slot:
		return out  # (the host, for a guest: its own wheel offered it on its own numbers)
	var p = m.player
	if String(ss.solo.get("state", "")) == "settled":
		return false  # (home already)
	if not out or not _fit(p) or p.haul or _stage != 0 or _t < float(_cool.get(slot, 0.0)):
		return false
	return loose or critical(p) or float(p.propellant) <= float(ss.joker)


## A machine that can be taken hold of: its pilot in it, up on its feet or its units.
static func _fit(p) -> bool:
	return p != null and is_instance_valid(p) and p.alive and p.phase == "mech" and not p.downed and not p.pinned and not _doomed(p) and not PodCarry.carrying(p)


## Kept where it stands by the story (Wingman.story_post): not free to come. A firing position on a defended line (LinePosts) doesn't
## count: the whole wing has one all through a hold, so on THE SEAWALL's wall nobody was ever free (a player 2026-12-24: asked three
## times, "nobody to spare"). It goes back to it after.
static func _posted(w) -> bool:
	if w.story_post == Vector3.INF:
		return false
	var st = _main.story if _main != null else null
	return st == null or not is_instance_valid(st) or not (st._lpst.get("posts", {}) as Dictionary).has(w.callsign) or st._lp_wm(w.callsign) != w


static func able(w, p) -> bool:
	return w is Wingman and w.alive and w.phase == "mech" and not w.downed and not w.pinned and w.panic == "" and not w.going_home \
		and not w.scripted and not w.hostile and not w.berserk and not w.rearming and not w.story_park and w.puppet == null and not _posted(w) \
		and not OtherWing.owns(w.slot) and not ReliefFlight.owns(w.slot) and w.latched == 0 and not w.flamed_out and not w.jump_lost \
		and float(w.parts["l_jump"]) > 0.0 and float(w.parts["r_jump"]) > 0.0 and float(w.parts["l_arm"]) + float(w.parts["r_arm"]) > 0.0 \
		and w.propellant >= FUEL_MIN and w.rescue_role != "rescue" and not PodCarry.carrying(w) and _flat(w.pos, p.pos) < COME_R


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


## (host) The call's answer: who's coming for `slot`: the carriers' slots, nearest first ([]: nobody can). The flight's acting lead
## only comes with the whole flight on its way home, or when there's no one else.
static func ask(m, slot: int) -> Array:
	if m != _main:
		reset(m)
	var p = PodCarry.pilot(slot)
	if not _fit(p) or jobs.has(slot) or _t < float(_cool.get(slot, 0.0)):
		return []
	var ss = _ss()
	var lead := -1
	if ss != null and not (ss._withdrawn or ss.aborted or ss.recalled):
		lead = int(ss.sl()[0])
	var ws := Game.wing.filter(func(w): return able(w, p))
	ws.sort_custom(func(a, b): return _flat(a.pos, p.pos) < _flat(b.pos, p.pos))
	if ws.size() > 1:
		ws = ws.filter(func(w): return int(w.slot) != lead)
	ws = ws.slice(0, 2)
	if ws.is_empty():
		LogBatch.out("SUPPORTCARRY slot %d asks: no wingman free to come" % slot)
		return []
	var h: Vector3 = test_goal
	if h == Vector3.INF:
		h = PodCarry._goal_for(ss.solo_home() if ss != null else (ws[0] as Wingman)._home_pt, p.pos)
	var j := {"p": p, "w": [null, null], "on": [false, false], "a": -1, "goal": h, "go": _t + GO_S, "t": 0.0, "st_t": 0.0, "st_at": p.pos, "away": Vector3.ZERO,
		"hop": false, "lit": true, "v_max": 0.0, "haul_t": 0.0}
	# (each to the side it's on; both on one side: the nearer keeps it)
	for w in ws:
		var side := 1 if ((w.pos as Vector3) - (p.pos as Vector3)).dot(Basis(Vector3.UP, float(p.yaw)).x) > 0.0 else 0
		if j["w"][side] != null:
			side = 1 - side
		j["w"][side] = w
		var pup := Hauler.new()
		pup.job = j
		pup.side = side
		w.puppet = pup
		w.haf = false
	jobs[slot] = j
	LogBatch.out("SUPPORTCARRY slot %d: %s coming, %.0f m to go (home %.0f, %.0f)" % [slot, " and ".join(ws.map(func(w): return "%s (%.0f m)" % [w.callsign, _flat(w.pos, p.pos)])),
		_flat(p.pos, h), h.x, h.z])
	_tell(slot, j, S_COME)
	return ws.map(func(w): return int(w.slot))


## (host) CP's answer when ask found nobody: said on the asker's HUD (no line for it yet).
static func refuse(slot: int) -> void:
	_apply(slot, [-1, -1], 0, S_NONE, Vector3.INF)
	Net.send_fx("scar", Vector3(slot * 1000, -1, -1), Vector3(S_NONE, 0, 0))


## The wingman's puppet (Wingman.puppet): flies it to your side, then hauls.
class Hauler:
	extends RefCounted
	var job := {}
	var side := 0
	var think := 0.0
	var over := -INF  # (_look) the height that clears what's ahead
	var lane := Vector3.ZERO  # the clear way round it
	var slow := false  # neither
	var part := -1.0  # letting go: stepping clear till then

	func drives(_w) -> bool:
		return SupportCarry._t >= float(job["go"])

	func drive(w, dt: float) -> void:
		if not SupportCarry._cost_test:
			SupportCarry._drive(w, job, side, dt)
			return
		var t0 := Time.get_ticks_usec()
		SupportCarry._drive(w, job, side, dt)
		SupportCarry._cost_drive += Time.get_ticks_usec() - t0


# --- the host: flying them ---

static func _drive(w: Wingman, j: Dictionary, side: int, dt: float) -> void:
	var hv := Vector3(w.vel.x, 0.0, w.vel.z)
	var pup: Hauler = w.puppet
	if pup.part >= 0.0:
		_part(w, j, side, dt)
		if _t >= pup.part:
			_free(w)
		return
	if w.melee != null and w.melee.engaged:
		w.melee._disengage("a support carry")
	var noe := false
	if j["on"][side] and int(j["a"]) != side:
		pass  # (the second one: tick puts it in its place)
	elif j["on"][side]:
		_haul(w, j, dt)
	else:
		noe = _come(w, j, side, hv, dt)
	w.noe = noe
	w._check_t -= dt
	if w._check_t <= 0.0:
		w._check_t = 1.0
		w._stress_tick(1.0, Game.swarm)
		if w._armed():  # (out of rounds is no reason to drop anyone: it isn't firing)
			w._maybe_break()
	if not (j["on"][side] and int(j["a"]) != side):
		w._exposure(dt, Game.lasers)
		w._solids()
		w._houses(dt)
	w._speed_tear(dt)
	_pose(w, noe, j["on"][side], dt)


## Let go of: out to its own side, at the same height.
static func _part(w: Wingman, j: Dictionary, side: int, dt: float) -> void:
	var out := Basis(Vector3.UP, w.yaw).x * (9.0 if side == 1 else -9.0)
	var dv := (out - Vector3(w.vel.x, 0.0, w.vel.z)).limit_length(ACC * dt)
	w.vel.x += dv.x
	w.vel.z += dv.z
	w.pos.x += w.vel.x * dt
	w.pos.z += w.vel.z * dt
	_height(w, j, dt, maxf(w.agl, 1.5), 4.0, 4.0)
	w._solids()
	w._houses(dt)
	_pose(w, false, true, dt)


static func _pose(w: Wingman, noe: bool, on: bool, dt: float) -> void:
	var mo: MechModel = w.model
	mo.stance = move_toward(mo.stance, 1.0 if noe else 0.0, dt * 2.5)
	mo.haf = 0.0
	mo.throttle = 1.0 if on and w.agl > 1.0 else 0.6
	mo.sliding = false
	mo.crouch = 0.0
	mo.grounded = not noe and w.agl < 1.0
	if mo.grounded:
		mo.stride += Vector2(w.vel.x, w.vel.z).length() * dt / 7.0
	mo.aim = Vector2.ZERO
	mo.arms_up = 0.0
	mo.broken = PilotMech.mask_of(w.parts)
	mo.pintle_state = PilotMech.pintle_bits_of(w.parts)
	mo.unit_health = [float(w.parts["l_jump"]) / 100.0, float(w.parts["r_jump"]) / 100.0]
	var acc := (w.vel - w._prev_vel) / maxf(dt, 0.001) + Vector3(0, 11.0, 0)
	w._prev_vel = w.vel
	mo.thrust_dir = mo.thrust_dir.lerp(Basis(Vector3.UP, w.yaw).inverse() * acc / 30.0 if w.agl > 1.0 else Vector3.ZERO, minf(dt * 4.0, 1.0))
	w._place(Vector3(0, w.yaw, 0))


## To the machine's side: in NOE from far off, up on the units for the last of it. Returns NOE?
static func _come(w: Wingman, j: Dictionary, side: int, hv: Vector3, dt: float) -> bool:
	var p = j["p"]
	var at := _side_at(p.pos, float(p.yaw), side)
	var to := Vector3(at.x - w.pos.x, 0.0, at.z - w.pos.z)
	var d := to.length()
	var pv := Vector3(p.vel.x, 0.0, p.vel.z)
	# (round it, not through it: from the other side, first out past its tail)
	var lx := (w.pos - (p.pos as Vector3)).dot(Basis(Vector3.UP, float(p.yaw)).x) * (1.0 if side == 1 else -1.0)
	if lx < GAP * 0.6 and d < 60.0:
		to += Basis(Vector3.UP, float(p.yaw)).z * GAP * 2.0
	var pup: Hauler = w.puppet
	pup.think -= dt
	if pup.think <= 0.0:
		pup.think = 0.4
		_look(w, pup, hv, w.pos, to if d > 60.0 else Vector3.ZERO, 6.0)
	if pup.lane != Vector3.ZERO:
		to = pup.lane * d
	var want := pv + to.limit_length(1.0) * minf(to.length() * 0.9, COME_V) * (0.4 if pup.slow else 1.0)
	var dv := (want - hv).limit_length(45.0 * w._thrust() * dt)
	w.vel.x += dv.x
	w.vel.z += dv.z
	w.pos.x += w.vel.x * dt
	w.pos.z += w.vel.z * dt
	var noe := d > 220.0
	var face := atan2(-w.vel.x, -w.vel.z) if noe and Vector2(w.vel.x, w.vel.z).length() > 8.0 else float(p.yaw)
	w.yaw = rotate_toward(w.yaw, face, 1.6 * dt)
	_height(w, j, dt, 14.0 if d > 60.0 else NAN, 30.0, 30.0)
	return noe


## The anchor: home, at what three machines on two machines' units (or one's) can do.
static func _haul(w: Wingman, j: Dictionary, dt: float) -> void:
	var pup: Hauler = w.puppet
	pup.think -= dt
	if pup.think <= 0.0:
		pup.think = 0.4
		var near: Dictionary = Game.swarm.nearest_active(w.pos, 220.0) if Game.swarm != null else {}
		j["away"] = Vector3.ZERO
		if not near.is_empty():
			var a := Vector3(w.pos.x - Swarm.bpos(near).x, 0.0, w.pos.z - Swarm.bpos(near).z)
			j["away"] = a.normalized() * clampf(1.4 - a.length() / 160.0, 0.0, 1.0)
		var hv0 := Vector3(w.vel.x, 0.0, w.vel.z)
		j["hop"] = Game.swarm != null and hv0.length() > 1.0 and Game.swarm.destroyer_ahead(w.pos, hv0.normalized(), hv0.length() * 2.0 + 40.0) < INF
		var way := w._street_way(j["goal"])
		_look(w, pup, hv0, _body_of(w, int(j["a"]), w.pos), way if way.length() > ARRIVE_R else Vector3.ZERO, GAP + 5.0)
	var goal: Vector3 = j["goal"]
	var to := w._street_way(goal)
	var d := to.length()
	var two: bool = j["on"][0] and j["on"][1]
	var top := (V_TWO if two else V_ONE) * (1.0 if j["lit"] else FLAT)
	var th := 1.0
	for i in 2:
		if j["on"][i]:
			th = minf(th, (j["w"][i] as Wingman)._thrust())
			(j["w"][i] as Wingman).propellant = maxf((j["w"][i] as Wingman).propellant - HAUL_BURN * dt, 0.0)
	top *= th
	var dir := to / maxf(d, 0.1)
	if j["away"] != Vector3.ZERO:
		dir = (dir + (j["away"] as Vector3)).normalized()
	if pup.lane != Vector3.ZERO:
		dir = pup.lane
	if d < ARRIVE_R or j.has("put"):
		top = 0.0
	else:
		if d < 500.0:
			top = minf(top, sqrt(2.0 * BRAKE * (d - ARRIVE_R)) + 6.0)
		if pup.slow:
			top *= 0.4
	# (turned as one body: slowly, and it goes where it's facing)
	if d >= ARRIVE_R and not j.has("put") and dir.length_squared() > 0.1:
		w.yaw = rotate_toward(w.yaw, atan2(-dir.x, -dir.z), TURN * dt)
	var f := Vector3(-sin(w.yaw), 0.0, -cos(w.yaw))
	var hv := Vector3(w.vel.x, 0.0, w.vel.z)
	var dv := (f * top * clampf(f.dot(dir), 0.3, 1.0) - hv).limit_length(ACC * th * dt)
	w.vel.x += dv.x
	w.vel.z += dv.z
	w.pos.x += w.vel.x * dt
	w.pos.z += w.vel.z * dt
	_walls(w, j)
	j["v_max"] = maxf(float(j["v_max"]), Vector2(w.vel.x, w.vel.z).length())
	var h := HAUL_H if j["lit"] else HAUL_H_FLAT
	if j["hop"]:
		h = 26.0  # (over a Destroyer-class, as far as the ceiling lets them)
	if top == 0.0:
		h = 0.0  # (home: down onto their feet)
	_height(w, j, dt, h, CLIMB * th, SINK if top > 0.0 else clampf(w.agl * 0.9, 1.2, 9.0))  # (set down gently: the feet come under it first)


## The machines hanging off the anchor against the solid things too (the anchor's own: Wingman._solids): any of them into a wall and
## all of it is pushed off, sliding along.
static func _walls(w: Wingman, j: Dictionary) -> void:
	if Game.props == null:
		return
	var body := _body_of(w, int(j["a"]), w.pos)
	var o := 1 - int(j["a"])
	for q in ([body, _side_at(body, w.yaw, o)] if j["on"][o] else [body]):
		var push: Vector3 = Game.props.collide(q, 4.0, LaserNet.body_top(0.0))
		push.y = 0.0
		if push == Vector3.ZERO:
			continue
		w.pos += push
		var n := push.normalized()
		w.vel -= n * minf(w.vel.dot(n), 0.0)


## What stands in the way along `to` (trees, buildings, rocks), `half` m either side of `from`: over it if that's under the laser
## ceiling and it can climb that in time, else round it by the nearest clear lane, else slowly.
static func _look(w: Wingman, pup: Hauler, hv: Vector3, from: Vector3, to: Vector3, half: float) -> void:
	pup.over = -INF
	pup.lane = Vector3.ZERO
	pup.slow = false
	if Game.props == null or to.length() < 1.0:
		return
	var ahead := minf(maxf(hv.length(), 20.0) * LOOK_S, to.length())
	var cap := w.pos.y + CLIMB * w._thrust() * (LOOK_S - 1.0)
	var d := to.normalized()
	var ceil_y := w._laser_cap(Terrain.decked(w.pos, Terrain.surface(w.pos.x, w.pos.z)))
	var straight := INF
	for a in LANES:
		var dd := d.rotated(Vector3.UP, float(a))
		var top: float = Game.props.obstacle_top(from, dd, ahead, half)
		if top + CLEAR <= minf(cap, ceil_y):
			pup.over = top + CLEAR
			pup.lane = dd if float(a) != 0.0 else Vector3.ZERO
			return
		straight = minf(straight, top)
		if float(a) == 0.0 and top + CLEAR <= ceil_y:
			break  # (too tall to clear in time, but nothing sees over it: up its face, slowly)
	pup.slow = true
	if straight + CLEAR <= ceil_y:
		pup.over = straight + CLEAR


## Height `h` over the ground ahead (NAN: the carried machine's own height), over the treetops, never over the laser ceiling, here or
## where it'll be (Wingman._vertical's clamp with none of its ways over it).
static func _height(w: Wingman, j: Dictionary, dt: float, h: float, up: float, down: float) -> void:
	var ground := Terrain.decked(w.pos, Terrain.surface(w.pos.x, w.pos.z))
	var hv := Vector3(w.vel.x, 0.0, w.vel.z)
	var ahead := ground
	for t in [0.5, 1.2]:
		ahead = maxf(ahead, Terrain.ground_look(w.pos + hv * t))
	ahead = maxf(ahead, Terrain.deck_ahead(w.pos, hv))
	var want: float = ahead + h if not is_nan(h) else maxf(float(j["p"].pos.y), ahead)
	if h > 0.0:
		want = maxf(want, (w.puppet as Hauler).over)
	w._ceiling_t -= dt
	if w._ceiling_t <= 0.0 and Game.lasers != null:
		w._ceiling_t = 0.25
		w._ceil_res = Game.lasers.feet_both(w.pos.x, w.pos.z, LaserNet.body_top(0.0))
		w._ceiling = w._ceil_res[0]
		if hv.length() > 20.0:
			var q := w.pos + hv * 1.0
			w._ceiling = minf(w._ceiling, float(Game.lasers.feet_ceiling(q.x, q.z, LaserNet.body_top(0.0))[0]))
	want = maxf(minf(want, w._laser_cap(ground)), ground)
	w.vel.y = lerpf(w.vel.y, clampf((want - w.pos.y) * 2.0, -down, up), minf(dt * 4.0, 1.0))
	w.pos.y = maxf(w.pos.y + w.vel.y * dt, ground)
	if w.pos.y <= ground:
		w.vel.y = maxf(w.vel.y, 0.0)
	w.agl = w.pos.y - ground


# --- the places (every machine) ---

static func _side_at(body: Vector3, yaw: float, side: int) -> Vector3:
	return body + Basis(Vector3.UP, yaw) * Vector3(GAP if side == 1 else -GAP, 0.0, 0.0)


## Where the carried machine is, from the anchor `a` on `side` of it (at `at`: the anchor's place, as simulated or as drawn).
static func _body_of(a, side: int, at: Vector3) -> Vector3:
	return at - Basis(Vector3.UP, float(a.yaw)) * Vector3(GAP if side == 1 else -GAP, 0.0, 0.0)


## The carried machine hangs a little lower than its carriers (CarryPose.place), and level with them near the ground, its feet under it.
static func _sag(h: Dictionary, yaw: float) -> Vector3:
	var k := float(h.get("sag", 0.0))
	var low := Vector3(0.0, -float(h.get("low", 0.0)), 0.0)
	if k <= 0.0:
		return low
	var one: bool = int(h["w"][0]) < 0 or int(h["w"][1]) < 0
	var at: Vector3 = CarryPose.place["one" if one else "two"]
	return Basis(Vector3.UP, yaw) * Vector3(at.x * (1.0 if int(h["w"][1]) >= 0 else -1.0), at.y, at.z) * smoothstep(0.0, 1.0, k) + low


## What's left of the way from where it was when it was taken hold of (`off`) to its place.
static func _ease(h: Dictionary, slot: int) -> Vector3:
	var o = h["off"].get(slot)
	if o == null:
		return Vector3.ZERO
	var k := clampf((_t - float(o[1])) / BLEND, 0.0, 1.0)
	if k >= 1.0:
		h["off"].erase(slot)
	return (o[0] as Vector3) * (1.0 - smoothstep(0.0, 1.0, k))


static func _anchor(h: Dictionary):
	return PodCarry.pilot(int(h["w"][int(h["a"])]))


## RemotePilot: this machine's place on this screen if it's the carried one or the second carrier (INF: its own state's).
static func place(r) -> Vector3:
	for k in held:
		var h: Dictionary = held[k]
		var s := int(r.slot)
		var side: int = (h["w"] as Array).find(s)
		if int(k) != s and (side < 0 or side == int(h["a"])):
			continue
		var a = _anchor(h)
		if a == null or not is_instance_valid(a):
			return Vector3.INF
		var at: Vector3 = a.pos
		if a is Wingman and a.is_inside_tree():
			at = a.get_global_transform_interpolated().origin + Game.origin  # (as drawn: the host's own are drawn between ticks)
		var body := _body_of(a, int(h["a"]), at)
		if int(k) != s:
			body = _side_at(body, float(a.yaw), side)
		else:
			body += _sag(h, float(a.yaw))
		return body + _ease(h, s)
	return Vector3.INF


static func _held_now(slot: int) -> bool:
	return arm_busy(slot, 0) or arm_busy(slot, 1)


## Is this arm round someone's back, or over someone's shoulders? (RemotePilot: its gun's on the hip.)
static func arm_busy(slot: int, i: int) -> bool:
	for k in held:
		var h: Dictionary = held[k]
		if int(k) == slot and int(h["w"][i]) >= 0:
			return true
		if int(h["w"][1 - i]) == slot:
			return true  # (the left carrier's right arm, the right one's left)
	return false


## TsfBodies: two machines in one carry (or just out of it, or closing up for one) don't bump or give way.
static func paired(a, b) -> bool:
	for k in held:
		if _in(int(k), held[k]["w"], a, b):
			return true
	for k in _apart:
		if _t < float(_apart[k][1]) and _in(int(k), _apart[k][0], a, b):
			return true
	for k in jobs:
		if _in(int(k), jobs[k]["w"].map(func(w): return int(w.slot) if w != null else -1), a, b):
			return true
	return false


static func _in(k: int, ws: Array, a, b) -> bool:
	return (int(a.slot) == k or int(a.slot) in ws) and (int(b.slot) == k or int(b.slot) in ws)


## Is one coming for this machine's own pilot, or on? (StorySortie: gone home alone.)
static func busy() -> bool:
	return _stage == S_COME or _stage == S_HAUL


static func idle() -> bool:
	return held.is_empty() and jobs.is_empty() and _apart.is_empty()


# --- the carried pilot's own machine ---

## PilotMech.step while held (its `haul`): it hangs between them, upright; the head and the guns are the pilot's.
static func ride(p: PilotMech, dt: float) -> void:
	var h: Dictionary = held.get(int(p.slot), {})
	var a = _anchor(h) if not h.is_empty() else null
	if a == null or not is_instance_valid(a):
		p.haul = false
		return
	p.stance = move_toward(p.stance, 0.0, dt / 0.35)
	p.roll = move_toward(wrapf(p.roll, -PI, PI), 0.0, dt * 2.0)
	p.pitch = move_toward(p.pitch, 0.0, dt * 1.2)
	p.vel = a.vel
	p.pos = _body_of(a, int(h["a"]), a.pos) + _sag(h, float(a.yaw)) + _ease(h, int(p.slot)) + p.vel * dt  # (the host: tick puts it exactly there once they've moved)
	p.yaw = rotate_toward(p.yaw, float(a.yaw), 1.5 * dt)
	p.yaw_target = p.yaw
	p.yaw_rate = 0.0
	p.ground_h = Terrain.ground(p.pos)
	p.pos.y = maxf(p.pos.y, p.ground_h)
	p.agl = p.pos.y - p.ground_h
	p.grounded = p.agl < 0.5
	var lit := not flat_out(p) and not p.grounded
	p.throttle = 0.35 if lit else 0.0
	p.thrust_local = Vector3(0.0, 0.8, -0.4) if lit else Vector3.ZERO
	p.boosting = false
	p.heat = maxf(p.heat - p.mv_cool * dt, 0.0)
	if p.overheated and p.heat <= PilotMech.HEAT_UNLOCK:
		p.overheated = false
	if lit:
		p._burn(OWN_BURN * dt)
	var f := (p.vel - p._prev_vel) / maxf(dt, 0.001)
	p.accel = p.basis().inverse() * f
	p._prev_vel = p.vel


# --- every tick ---

## main.gd, every machine, after the wing has moved.
static func tick(m, dt: float) -> void:
	if m != _main:
		reset(m)
	_t += dt
	var t0 := Time.get_ticks_usec() if _cost_test else 0
	if not jobs.is_empty():
		for k in jobs.keys():
			_step(m, int(k), jobs[k], dt)
	if not held.is_empty():
		for k in held:
			_arms(int(k), held[k], dt)
	if not _apart.is_empty():
		for k in _apart.keys():
			_arms_off(_apart[k][0] + [k], dt)
			if _t >= float(_apart[k][1]):
				_arms_done(_apart[k][0] + [k])
				_apart.erase(k)
	if _stage != 0 or _say_t > 0.0 or _was_hint:
		_hint(m, dt)
	if _stage != 0 and not Net.is_host() and m.player.sd_hold:
		let_go(m, Net.my_slot)  # (the host doesn't see a guest's countdown)
	if _stage != 0 and not Net.is_host():
		var ss = _ss()
		if ss != null and String(ss.solo.get("state", "")) == "settled":
			let_go(m, Net.my_slot)  # (a guest home alone: its sortie's done, the host's goes on)
	if _wheel_test:
		_test_wheel(m)
	if _view_log:
		var cam: Camera3D = m.get_viewport().get_camera_3d() if m.cockpit == null or not "cam" in m.cockpit else m.cockpit.cam
		if cam != null:
			_view_roll = maxf(_view_roll, absf(rad_to_deg(asin(clampf(cam.global_basis.x.y, -1.0, 1.0)))))
			var rel: Vector3 = cam.global_position - Game.to_render(m.player.pos)
			if _view_at != Vector3.INF:
				_view_step = maxf(_view_step, absf(rel.y - _view_at.y))
			_view_at = rel
	if _net_test:
		_test_net(m)
	if _cost_test:
		_test_cost(m, t0)


static func _trouble(w) -> int:
	if not is_instance_valid(w) or not w.alive or w.phase != "mech" or w.downed or w.pinned or w.panic != "" or w.held_by != null:
		return S_LOST
	if w.flamed_out or w.propellant <= 0.0 or w.jump_lost or float(w.parts["l_jump"]) <= 0.0 or float(w.parts["r_jump"]) <= 0.0:
		return S_LOST
	return S_SWARMED if w.latched >= SWARMED else 0


static func _step(m, k: int, j: Dictionary, dt: float) -> void:
	var p = j["p"]
	if not _fit(p):
		_end(k, j, S_GONE, "it's down, done for, or its pilot's out of it")
		return
	if p.get("sd_hold") == true:
		_end(k, j, S_OFF, "its self-destruct is running")  # (they get clear of the blast)
		return
	if m.after_action != null or (m.story != null and is_instance_valid(m.story) and String(m.story.ending) != ""):
		_end(k, j, S_GONE, "the sortie's over")
		return
	var hauling: bool = int(j["a"]) >= 0
	if int(p.latched) >= SWARMED_ME and hauling:
		_end(k, j, S_SWARMED, "the carried machine's swarmed (%d on it)" % p.latched)
		return
	j["t"] += dt
	for i in 2:
		var w = j["w"][i]
		if w == null:
			continue
		var bad := _trouble(w)
		if bad == 0:
			continue
		var who: String = w.callsign if is_instance_valid(w) else "a carrier"
		if j["on"][i] or j["w"][1 - i] == null:
			_end(k, j, bad, "%s %s" % [who, "is swarmed" if bad == S_SWARMED else "is lost or can't go on"])
			return
		_free(w)  # (one still on its way: the other comes alone)
		j["w"][i] = null
		LogBatch.out("SUPPORTCARRY slot %d: %s can't come after all" % [k, who])
		_tell(k, j, S_HAUL if hauling else S_COME)
	j["lit"] = not flat_out(p)
	for i in 2:
		if j["w"][i] != null and not j["on"][i] and _t >= float(j["go"]):
			_try_lock(m, k, j, i)
	if int(j["a"]) < 0:
		if j["t"] > COME_MAX:
			_end(k, j, S_LATE, "nobody could get hold in %.0f s" % COME_MAX)
		return
	# Everyone in their place, from the anchor.
	var a: Wingman = j["w"][int(j["a"])]
	var h: Dictionary = held[k]
	var body := _body_of(a, int(j["a"]), a.pos)
	var o := 1 - int(j["a"])
	if j["on"][o]:
		var w2: Wingman = j["w"][o]
		w2.pos = _side_at(body, a.yaw, o) + _ease(h, w2.slot)
		w2.vel = a.vel
		w2.yaw = rotate_toward(w2.yaw, a.yaw, 1.5 * dt)
		w2.agl = a.agl
		w2._ceil_res = a._ceil_res
		w2._ceiling = a._ceiling
		w2._place(Vector3(0, w2.yaw, 0))
	if p is PilotMech:
		p.pos = body + _sag(h, a.yaw) + _ease(h, k)
		p.vel = a.vel
		p.ground_h = Terrain.ground(p.pos)
		p.pos.y = maxf(p.pos.y, p.ground_h)
		p.agl = p.pos.y - p.ground_h
	j["haul_t"] += dt
	if _landed(j, a, p, h):
		_end(k, j, int(j.get("put", S_HOME)), "home" if int(j.get("put", S_HOME)) == S_HOME else "it's stuck: put down where it is")
		return
	if j.has("put"):
		j["put_t"] = float(j.get("put_t", 0.0)) + dt
		if j["put_t"] > PUT_MAX:
			_end(k, j, int(j["put"]), "nowhere to put it down")
		return
	var left := _flat(a.pos, j["goal"])
	j["near_t"] = float(j.get("near_t", 0.0)) + dt if left < NEAR_R and left > ARRIVE_R and Vector2(a.vel.x, a.vel.z).length() < NEAR_V else 0.0
	if j["near_t"] > NEAR_S:
		j["put"] = S_HOME  # (as good as home)
		return
	j["stop_t"] = float(j.get("stop_t", 0.0)) + dt if left > NEAR_R and Vector2(a.vel.x, a.vel.z).length() < STOP_V else 0.0
	if j["stop_t"] > STOP_S:
		j["put"] = S_STUCK
		return
	j["st_t"] += dt
	if j["st_t"] >= STUCK_S:
		if _flat(a.pos, j["st_at"]) < STUCK_M:
			j["put"] = S_STUCK
			return
		j["st_t"] = 0.0
		j["st_at"] = a.pos


## Home, on the ground and still, all of them.
static func _landed(j: Dictionary, a: Wingman, p, h: Dictionary) -> bool:
	return (j.has("put") or _flat(a.pos, j["goal"]) < ARRIVE_R + 30.0) and a.agl < 0.6 and Vector2(a.vel.x, a.vel.z).length() < 4.0 \
			and (float(p.agl) < 0.5 or float(h.get("low", 0.0)) >= LOW_MAX or CarryPose.old)


static func _try_lock(m, k: int, j: Dictionary, i: int) -> void:
	var p = j["p"]
	var w: Wingman = j["w"][i]
	var at := _side_at(p.pos, float(p.yaw), i)
	if _flat(w.pos, at) > LOCK_R or absf(w.pos.y - p.pos.y) > 5.0 or (Vector3(w.vel) - Vector3(p.vel)).length() > 15.0:
		return
	if int(j["a"]) < 0:
		if Vector2(p.vel.x, p.vel.z).length() > LOCK_V or float(p.agl) > LOCK_AGL or float(p.get("stance")) > 0.5:
			return
		j["a"] = i
		j["st_t"] = 0.0
		j["st_at"] = w.pos
		w.vel = p.vel
	j["on"][i] = true
	LogBatch.out("SUPPORTCARRY slot %d: %s has hold on the %s, %.0f m to go" % [k, w.callsign, ["left", "right"][i], _flat(p.pos, j["goal"])])
	_tell(k, j, S_HAUL)


# --- letting go ---

static func _free(w) -> void:
	if is_instance_valid(w) and w is Wingman and w.puppet is Hauler:
		w.puppet = null
		w._think = 0.0


static func _end(k: int, j: Dictionary, stage: int, why: String) -> void:
	jobs.erase(k)
	for i in 2:
		var w = j["w"][i]
		if stage in [S_HOME, S_OFF, S_STUCK] and j["on"][i] and _trouble(w) == 0 and w.puppet is Hauler:
			w.puppet.part = _t + PART_S
		else:
			_free(w)
	ended = stage
	LogBatch.out("SUPPORTCARRY slot %d over after %.0f s carried: %s (top %.0f km/h, %.0f m from home)" % [k, float(j["haul_t"]), why, float(j["v_max"]) * 3.6,
		_flat(j["p"].pos, j["goal"]) if is_instance_valid(j["p"]) else -1.0])
	_tell(k, j, stage)


## I in the machine (PodPickup.press): waves them off, or lets go. True: I was for this.
static func press(m) -> bool:
	if m != _main or _stage == 0:
		return false
	let_go(m, int(m.player.slot))
	return true


## Either side's: this pilot's carry ends now (a guest asks the host, and is let go on its own screen at once).
static func let_go(m, slot: int) -> void:
	if Net.is_host():
		if jobs.has(slot):
			_end(slot, jobs[slot], S_OFF, "let go")
	else:
		Net.send_fx("scag", Vector3(slot, 0, 0), Vector3.ZERO)
		_apply(slot, [-1, -1], -1, S_OFF, Vector3.INF)


# --- what every machine keeps of it ---

static func _tell(k: int, j: Dictionary, stage: int) -> void:
	var ws := [-1, -1]
	var on := 0
	for i in 2:
		if j["w"][i] != null and is_instance_valid(j["w"][i]):
			ws[i] = int(j["w"][i].slot)
			on |= (1 << i) if j["on"][i] else 0
	var g: Vector3 = j["goal"]
	_apply(k, ws, on | (maxi(int(j["a"]), 0) << 2), stage, g)
	Net.send_fx("scar", Vector3(k * 1000 + (on | (maxi(int(j["a"]), 0) << 2)), ws[0], ws[1]), Vector3(stage, g.x, g.z))


## main.gd _on_fx: "scar" the host's word, "scag" a guest's I.
static func on_fx(m, kind: String, a: Vector3, b: Vector3) -> void:
	if m != _main:
		reset(m)
	if kind == "scag":
		if Net.is_host():
			let_go(m, int(a.x))
	elif not Net.is_host():
		_apply(int(a.x) / 1000, [int(a.y), int(a.z)], int(a.x) % 1000, int(b.x), Vector3(b.y, 0.0, b.z))


## bits: 1 the left one has hold, 2 the right one, 4 the anchor's the right one.
static func _apply(k: int, ws: Array, bits: int, stage: int, goal: Vector3) -> void:
	var p = PodCarry.pilot(k)
	var mine: bool = p != null and p is PilotMech
	if stage == S_HAUL:
		var h: Dictionary = held.get(k, {})
		var fresh := h.is_empty()
		if fresh:
			h = {"w": [-1, -1], "a": (bits >> 2) & 1, "off": {}, "arms": {}}
			held[k] = h
			h["w"][int(h["a"])] = ws[int(h["a"])]
			var a = _anchor(h)
			if a != null and p != null:
				h["off"][k] = [(p.pos as Vector3) - _body_of(a, int(h["a"]), a.pos), _t]
			_apart.erase(k)
		for i in 2:
			var s: int = ws[i] if bits & (1 << i) else -1
			if s == int(h["w"][i]) and not fresh:
				continue
			h["w"][i] = s
			var w = PodCarry.pilot(s) if s >= 0 else null
			var a2 = _anchor(h)
			if w != null and a2 != null and i != int(h["a"]):
				h["off"][s] = [(w.pos as Vector3) - _side_at(_body_of(a2, int(h["a"]), a2.pos), float(a2.yaw), i), _t]
			if w != null:
				_guns(h, w, 1 - i, true)
				if w is RemotePilot:
					w.process_priority = 5  # (placed from the anchor, so after it)
			if p != null and s >= 0:
				_guns(h, p, i, true)
		if p is RemotePilot:
			p.process_priority = 5
		if mine and fresh:
			_take(p)
	elif stage != S_COME and held.has(k):
		var h: Dictionary = held[k]
		held.erase(k)
		_apart[k] = [(h["w"] as Array).duplicate(), _t + APART_S]
		for s in h["w"] + [k]:
			var q = PodCarry.pilot(int(s)) if int(s) >= 0 else null
			if q is RemotePilot:
				q.process_priority = 0
		for key in h["arms"]:
			var q2 = PodCarry.pilot(int(key) / 2)
			var mo = PodCarry.model_of(q2)
			if mo != null and mo == h["arms"][key]:
				mo.holster_hand(int(key) % 2, false)
		if mine:
			_drop(p, stage)
	if stage in [S_HOME, S_OFF, S_LOST, S_SWARMED, S_STUCK, S_LATE]:
		_cool[k] = _t + COOL_S
	if k == Net.my_slot:
		_stage = stage if stage in [S_COME, S_HAUL] else 0
		_goal = goal
		if _main != null and stage > S_HAUL:
			_say = String(SAYS.get(stage, ""))
			_say_t = TELL_S if _say != "" else 0.0


## An arm's gun to the hip while the arm's busy (a blade in that hand stays in it).
static func _guns(h: Dictionary, who, i: int, on: bool) -> void:
	var mo = PodCarry.model_of(who)
	if mo == null or i >= mo.rifles.size() or (int(mo.hand_sword) & (1 << i)) != 0 or mo.holster_arm[i] or mo.gun_dropped[i]:
		return
	mo.holster_hand(i, on)
	h["arms"][int(who.slot) * 2 + i] = mo


## This machine's own pilot: taken hold of, and let go.
static func _take(p: PilotMech) -> void:
	if _main.formation != null:
		_main.formation.release("a support carry")
	if p.haf:
		p._end_haf("off")
	if p.noe:
		p.set_noe(false)
	p._hd_abort()
	p.set_hover(false)
	p.haul = true
	p.jolt.emit(0.5)
	if Game.sfx:
		Game.sfx.play("hull_bang", -6.0, 0.05)


static func _drop(p: PilotMech, stage: int) -> void:
	p.haul = false
	p.units_cut = false
	if p.phase != "mech" or not p.alive:
		return
	p.yaw_target = p.yaw
	if not p.grounded and not flat_out(p) and not (stage in [S_HOME, S_STUCK] and p.agl < 2.0):
		p.set_hover(true)  # (its own units catch it)
	if stage != S_HOME:
		p.jolt.emit(0.7)
		if Game.sfx:
			Game.sfx.play("hull_bang", -3.0, 0.08)


## (tests) --carry-wheel-test, in a sortie: at 14 s a jump unit goes, then the wheel by its keys: CP > WITHDRAWAL (BATTLE DAMAGE), and 14 s
## later CP > SUPPORT CARRY. Each ring and what came of it is logged.
static var _wheel_test := "--carry-wheel-test" in OS.get_cmdline_user_args()
static var _wt := 0
static var _wl := 0.0


static func _test_wheel(m) -> void:
	for x in OS.get_cmdline_user_args():
		if x.begins_with("--carry-end=") and float(m.mission_t) > float(x.substr(12)) and _ss() != null and Net.is_host() and String(m.story.ending) == "":
			LogBatch.out("CARRYWHEEL the sortie ends now: %s" % state_line(m))
			_ss()._end(6.0)
	var at := [14.0, 16.0, 16.5, 16.8, 31.0, 31.5, 31.8, 45.0, 60.0]
	if float(m.mission_t) > maxf(_wl, 38.0):
		_wl = float(m.mission_t) + 5.0
		LogBatch.out("CARRYWHEEL %s input %s, after-action %s" % [state_line(m), m.player.input_enabled, m.after_action != null])
	if _wt >= at.size() or RadioWheel.live == null or float(m.mission_t) < float(at[_wt]):
		return
	var rw = RadioWheel.live
	match _wt:
		0:
			m.player.break_part("l_jump")
			if "--carry-beside" in OS.get_cmdline_user_args():  # (a guest: beside the host's machine, wherever the sortie put it)
				for q in m.remotes.values():
					if Net.is_human(int(q.slot)):
						var by_it: Vector3 = q.pos + Vector3(60, 0, 60)
						m.player.pos = Vector3(by_it.x, Terrain.ground(by_it), by_it.z)
		4:
			m.auto_name = ""  # (hands off: it stands still for them)
			m.player.auto = {}
			for x in OS.get_cmdline_user_args():
				var to := _ss().solo_home() - m.player.pos as Vector3
				to.y = 0.0
				if x.begins_with("--carry-goal="):  # (home, that far off)
					test_goal = m.player.pos + to.normalized() * float(x.substr(13))
				elif x.begins_with("--carry-near="):  # (all of them that far from the real one)
					var by := to - to.normalized() * float(x.substr(13))
					for q in [m.player] + Game.wing:
						q.pos = Vector3(q.pos.x + by.x, Terrain.ground(q.pos + by), q.pos.z + by.z)
						q.vel = Vector3.ZERO
		1:
			rw._key(KEY_6)
			rw._key(KEY_9)
		2, 5:
			LogBatch.out("CARRYWHEEL %.1f CP's ring: %s" % [m.mission_t, rw._ring()])
		3:
			rw._key(KEY_5)
		6:
			rw._key(KEY_9)
		_:
			LogBatch.out("CARRYWHEEL %s" % state_line(m))
	if _wt == 4:
		rw._key(KEY_6)
		rw._key(KEY_9)
	_wt += 1


## (tests) --carry-cost: the script's own microseconds a tick (the tick and the carriers' drive) and the physics step's ms, hauled and not.
static var _cost_test := "--carry-cost" in OS.get_cmdline_user_args()
static var _cost := {}
static var _cost_drive := 0
static var _twitch := {}
static var _view_log := false
static var _view_roll := 0.0
static var _view_step := 0.0
static var _view_at := Vector3.INF


static func _test_cost(m, t0: int) -> void:
	if float(m.mission_t) < 5.0:
		return
	var k := "hauled" if m.player.haul else "not"
	var c: Array = _cost.get(k, [0, 0.0, 0.0, 0.0])
	_cost[k] = c
	var us := Time.get_ticks_usec() - t0 + _cost_drive
	_cost_drive = 0
	c[0] += 1
	c[1] += us
	c[2] = maxf(c[2], us)
	c[3] += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
	if m.player.haul and _stage == S_HAUL and float(jobs[Net.my_slot]["haul_t"] if jobs.has(Net.my_slot) else 0.0) > 3.0:  # (and does anything twitch: the most a joint turns in a tick)
		for q in [m.player] + Game.wing:
			var mo = PodCarry.model_of(q)
			if mo == null or mo.carry_pose == null:
				continue
			for n in [mo.hips, mo.torso, mo.arms[0], mo.arms[1], mo.forearms[0], mo.forearms[1], mo.legs[0], mo.shins[1]]:
				var r: Quaternion = n.basis.orthonormalized().get_rotation_quaternion()
				if _twitch.has(n):
					_twitch["max"] = maxf(float(_twitch.get("max", 0.0)), rad_to_deg(r.angle_to(_twitch[n])))
				_twitch[n] = r
		if (int(c[0]) % 300) == 0:
			LogBatch.out("CARRYCOST the most any joint turned in a tick: %.2f deg" % float(_twitch.get("max", 0.0)))
			_twitch["max"] = 0.0
	if (int(c[0]) % 300) == 0:
		LogBatch.out("CARRYCOST %s over %d ticks: %.0f us a tick (worst %.0f), the physics step %.2f ms" % [k, c[0], c[1] / c[0], c[2], c[3] / c[0]])


## (tests) --carry-net-test: where everyone is, every 4 s, on either machine; --carry-net-letgo=S: I pressed at S.
static var _net_test := "--carry-net-test" in OS.get_cmdline_user_args()
static var _nt := 0.0


static func _test_net(m) -> void:
	if float(m.mission_t) < _nt:
		return
	_nt = float(m.mission_t) + 4.0
	if "--carry-goal-net" in OS.get_cmdline_user_args() and test_goal == Vector3.INF and m.mission_t > 8.0:  # (the host: it and its wing 5 km from home, and the carry's own end 1500 m off)
		var hm: Vector3 = _ss().solo_home()
		var off: Vector3 = hm - hm.normalized() * 5000.0 - m.player.pos
		for q in [m.player] + Game.wing:
			q.pos = Vector3(q.pos.x + off.x, Terrain.ground(q.pos + off), q.pos.z + off.z)
			q.vel = Vector3.ZERO
		test_goal = m.player.pos + Vector3(0, 0, 1500)
	LogBatch.out("CARRYNET %s held %s" % [state_line(m), held.keys()])
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--carry-net-letgo=") and m.mission_t > float(a.substr(18)) and _stage == S_HAUL:
			LogBatch.out("CARRYNET let go: %s" % press(m))


## (tests, the "support_carry_do" trigger) busy a wingman, give the lead's order, press a key, end the pilot.
static func test_do(m, who, e: Dictionary) -> void:
	match String(e.get("what", "")):
		"rearm":
			FlightNav.Rearm.send(who, who.pos + Vector3(0, 0, 200), who.yaw, "a test")
		"rescue":
			who.rescue_role = "rescue"
		"ask_when":  # (asks once a wingman's "role" is so: "rescue", or "pod" in its hand)
			for n in 400:
				await m.get_tree().create_timer(0.1).timeout
				var by := Game.wing.filter(func(w): return PodCarry.carrying(w) if String(e["role"]) == "pod" else w.rescue_role == String(e["role"]))
				if not by.is_empty():
					test_goal = m.player.pos + Vector3(0, 0, -3000)
					LogBatch.out("CARRYTEST %.1f s: %s is busy (%s), asked: %s come" % [m.mission_t, by.map(func(w): return w.callsign), e["role"], ask(m, int(m.player.slot))])
					return
			LogBatch.out("CARRYTEST nobody took the role %s" % e["role"])
		"look":  # (the pilot's eyes "yaw", "pitch" deg off ahead; "roll": the most the view tilted since the last one)
			m.cockpit.auto_look = Vector2(deg_to_rad(float(e.get("yaw", 0.0))), deg_to_rad(float(e.get("pitch", 0.0))))
			_view_log = true
			LogBatch.out("CARRYVIEW %.1f s: the view tilted %.2f deg at the most, moved %.3f m a frame at the most" % [m.mission_t, _view_roll, _view_step])
			_view_roll = 0.0
			_view_step = 0.0
		"order":
			LogBatch.out("CARRYTEST order %s: '%s'" % [e["order"], LeadOrders.player_give(String(e["order"]))])
		"kill":
			who.kill("TEST") if who == m.player else who._die("TEST")
		"press":  # ("key" an action, held "s")
			m.player.input_enabled = true
			var act := String(e["key"])
			var before := _rounds(m)
			Input.action_press(act)
			await m.get_tree().create_timer(float(e.get("s", 0.8))).timeout
			Input.action_release(act)
			LogBatch.out("CARRYTEST %.1f s %s held: rounds L %d -> %d, R %d -> %d; hauled %s, pos moved to %.0f, %.0f, act '%s'" % [m.mission_t, act, before[0], _rounds(m)[0],
				before[1], _rounds(m)[1], m.player.haul, m.player.pos.x, m.player.pos.z, m.sword.act if m.sword != null else ""])


static func _rounds(m) -> Array:
	return m.weapons.guns["arms"].map(func(g): return int(g.get("left", 0)))


## (tests) One line: the speed, heights and gaps now.
static func state_line(m) -> String:
	var p = m.player
	var out := "%.1f s, %.0f km/h, agl %.1f, fuel %.0f%%, haul %s, stage %d, home %.0f m, latched %d" % [m.mission_t, Vector2(p.vel.x, p.vel.z).length() * 3.6, p.agl,
		p.propellant, p.haul, _stage, _flat(p.pos, _goal) if _goal != Vector3.INF else -1.0, p.latched]
	for w in Game.wing + m.remotes.values():
		var g: Vector3 = Basis(Vector3.UP, p.yaw).inverse() * ((w.pos as Vector3) - (p.pos as Vector3))
		out += " | %s (%.1f, %.1f, %.1f) %s%s" % [w.callsign, g.x, g.y, g.z, "hauler agl %.1f vy %.1f cap %.1f " % [w.agl, w.vel.y, w._laser_cap(0.0) - w.pos.y] if w is Wingman and w.puppet is Hauler else "", "" if w.alive else "KIA"]
		if w is Wingman:
			out += " {v %.0f%s%s%s%s arms %.1f %.1f}" % [Vector2(w.vel.x, w.vel.z).length(), " puppet" if w.puppet != null else "", " order " + w.order_mode if w.order_mode != "" else "",
				" rearming" if w.rearming else "", " holstered" if w.model.holster_arm[0] or w.model.holster_arm[1] else "", w.model.arm_ovr_w[0], w.model.arm_ovr_w[1]]
	return out


# --- the arms (placement and the arms' own IK: MechModel.arm_ovr; no clip yet) ---

const ROUND_BACK := Vector3(1.6, 9.6, 2.6)  # a carrier's near palm: from the carried machine's middle toward the carrier, up, behind it
const OVER_NECK := Vector3(1.4, 13.6, 1.6)  # the carried machine's palm: past the carrier's middle... (x: toward the carried one)
const ARM_IN := 0.8  # s


static func _arms(k: int, h: Dictionary, dt: float) -> void:
	if not CarryPose.old and CarryPose.ready():
		_feed_poses(k, h, dt)
		return
	var p = PodCarry.pilot(k)
	var pm = PodCarry.model_of(p) if p != null else null
	for i in 2:
		var s: int = h["w"][i]
		if s < 0:
			continue
		var w = PodCarry.pilot(s)
		var wm = PodCarry.model_of(w) if w != null else null
		var out := 1.0 if i == 1 else -1.0  # (the carrier's side of the carried machine)
		if wm != null:
			_arm(wm, 1 - i, Vector3(-out * (GAP - ROUND_BACK.x), ROUND_BACK.y, ROUND_BACK.z), Vector3(-out * 0.6, -0.5, 0.7), dt)
		if pm != null:
			_arm(pm, i, Vector3(out * (GAP - OVER_NECK.x), OVER_NECK.y, OVER_NECK.z), Vector3(out * 0.4, -0.3, 1.0), dt)


## Everyone's CarryPose fed: who's on which side, how fast, how near the ground, how the speed changes.
static func _feed_poses(k: int, h: Dictionary, dt: float) -> void:
	var p = PodCarry.pilot(k)
	var a = _anchor(h)
	if p == null or a == null or not is_instance_valid(a):
		return
	var v: Vector3 = a.vel
	var acc := Basis(Vector3.UP, float(a.yaw)).inverse() * ((v - Vector3(h.get("v0", v))) / maxf(dt, 0.001))
	h["v0"] = v
	h["acc"] = Vector3(h.get("acc", Vector3.ZERO)).lerp(acc.limit_length(40.0), minf(dt * 1.6, 1.0))
	var down := 1.0 - smoothstep(1.5, 5.0, float(a.agl))
	h["down"] = move_toward(float(h.get("down", 1.0)), down, dt / 0.9)
	if down >= 1.0 and float(a.agl) < 1.0:  # (they're down and it's over lower ground: let down onto it)
		h["low"] = minf(float(h.get("low", 0.0)) + clampf(float(p.agl), 0.0, 2.5 * dt), LOW_MAX)
	elif h.has("low"):
		h["low"] = move_toward(float(h["low"]), 0.0, 2.5 * dt)
	h["sag"] = move_toward(float(h.get("sag", 0.0)), 1.0 - down, dt / 1.2)
	var fast := clampf(Vector2(v.x, v.z).length() / CarryPose.FULL_V, 0.0, 1.0)
	h["fast"] = move_toward(float(h.get("fast", 0.0)), fast, dt / 1.2)
	var n := int(int(h["w"][0]) >= 0) + int(int(h["w"][1]) >= 0)
	var pm = PodCarry.model_of(p)
	var links := {}
	var pt := Transform3D(Basis(Vector3.UP, float(p.yaw)), p.pos)
	for i in 2:
		var s: int = h["w"][i]
		var w = PodCarry.pilot(s) if s >= 0 else null
		var wm = PodCarry.model_of(w) if w != null else null
		if wm == null:
			continue
		var wt := Transform3D(Basis(Vector3.UP, float(w.yaw)), w.pos)
		var c := _cp(wm)
		c.carrier = true
		c.side = 1 if i == 1 else -1
		c.links = {1 - i: [pm, wt.affine_inverse() * pt]} if pm != null else {}
		_feed(c, h)
		links[i] = [wm, pt.affine_inverse() * wt]
	if pm != null:
		var c := _cp(pm)
		c.carrier = false
		c.one = n < 2
		c.side = 1 if int(h["w"][1]) >= 0 else -1
		c.links = links
		_feed(c, h)


static func _cp(mo) -> CarryPose:
	if mo.carry_pose == null:
		mo.carry_pose = CarryPose.new()
	mo.carry_pose.on = true
	return mo.carry_pose


static func _feed(c: CarryPose, h: Dictionary) -> void:
	c.fast = h["fast"]
	c.down = h["down"]
	c.acc = h["acc"]


## A palm at `at` in the machine's own frame (feet, -z ahead), eased in.
static func _arm(mo, i: int, at: Vector3, hint: Vector3, dt: float) -> void:
	if mo._carry[i] or not mo.is_inside_tree():
		return
	mo.arm_ovr[i] = (mo.hips.transform * mo.torso.transform).affine_inverse() * at
	mo.arm_ovr_hint[i] = hint
	mo.arm_ovr_w[i] = move_toward(mo.arm_ovr_w[i], 1.0, dt / ARM_IN)


static func _arms_off(slots: Array, dt: float) -> void:
	for s in slots:
		var mo = PodCarry.model_of(PodCarry.pilot(int(s))) if int(s) >= 0 else null
		if mo == null:
			continue
		if mo.carry_pose != null:
			mo.carry_pose.on = _held_now(int(s))
			mo.carry_pose.links = mo.carry_pose.links if mo.carry_pose.on else {}
			continue
		for i in 2:
			if not mo._carry[i] and mo.arm_ovr_w[i] > 0.0 and not arm_busy(int(s), i):
				mo.arm_ovr_w[i] = move_toward(mo.arm_ovr_w[i], 0.0, dt / ARM_IN)


## The pose is eased out by the model's own posing, which waits while a machine isn't drawn: none of it is left over.
static func _arms_done(slots: Array) -> void:
	for s in slots:
		var mo = PodCarry.model_of(PodCarry.pilot(int(s))) if int(s) >= 0 else null
		if mo == null or mo.carry_pose == null or _held_now(int(s)):
			continue
		for i in 2:
			if not mo._carry[i]:
				mo.arm_ovr_w[i] = 0.0
		mo.carry_pose = null


# --- the HUD's line ---

const SAYS := {S_HOME: "SET DOWN - YOU'RE CLEAR", S_OFF: "CARRY RELEASED", S_LOST: "CARRY LOST - YOUR WINGMAN CAN'T HOLD YOU", S_SWARMED: "CARRY LOST - BETA ON THE HULL",
	S_STUCK: "CARRY OVER - NO WAY THROUGH", S_NONE: "NO WINGMAN FREE TO CARRY YOU", S_LATE: "CARRY OFF - THEY COULDN'T GET HOLD OF YOU"}


## Is the HUD's line at the bottom this script's now?
static func on_hint() -> bool:
	return _was_hint


static func _hint(m, dt: float) -> void:
	_say_t = maxf(_say_t - dt, 0.0)
	var p = m.player
	var text := ""
	var key := KeyBinds.short("embark")
	if not p.alive or p.phase != "mech":
		_stage = 0
	elif _stage == S_COME:
		var slow: bool = Vector2(p.vel.x, p.vel.z).length() > LOCK_V or p.agl > LOCK_AGL or p.stance > 0.5
		text = "%s  -  %s: WAVE OFF" % ["CARRY COMING: GET LOW AND SLOW" if slow else "CARRY COMING: HOLD STILL", key]
	elif _stage == S_HAUL:
		text = "CARRIED, %.1f KM TO GO  -  %s: LET GO" % [_flat(p.pos, _goal) / 1000.0, key]
	elif _say_t > 0.0:
		text = _say
	_was_hint = text != ""
	m.hud.pod_hint = text
	m.hud.pod_hint_a = 1.0
