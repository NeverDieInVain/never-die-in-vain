extends RefCounted
## THE TEST PILOT of a custom mission's test run (the Developer 2026-12-22: "try some testing yourself with a fresh limited
## context AI agent ... and fix any problems"; its ASHFALL mission had three nests told to hold, and the pilot stood at the start
## for 20 minutes: nothing after the first event could fire). The story's own autopilot flies the mission's own stages; an open
## map has none, and no mission's stages know the events its maker added. So, as a player would, it goes where the next of those
## events needs the flight:
##   "enter" (your flight, or you)     to the point
##   "loss" of a herd that won't come  (it holds, or waits for a pilot to come near): to the nearest of it, and fights there
##   "kills", or nothing left to do    to the nearest herd that's on the field: always on an open map, and on any other only once
##                                     nothing has been near it for LULL_S (a horde landing at the far end of the wall)
##   "enter" of BETA, or the "loss" of a command post, that loses it
##                                     guards that point (an open map): the BETA nearest to it, or it stands there
##   a Heavy Laser-class or Fort-class (an open map's) counts as a herd: it goes for its eye, or its knees and then its body
##   nothing left but what waits for the pilots to go (OpStrains: a dead one due again): out of its way, so it can come
## Everything else (what comes to the flight, the clock) is left to the story's autopilot. It's unhurt either way, and it goes
## for rounds when it's low. Swamped, where a player would be lost, it comes back as one would (_swamped). Asked by main_debug.gd _autopilot_steer while a test run (test_run.gd) is on.
## The report says where it went (test_log.gd): "Your TSF heads for ...".

const Audit = preload("res://scripts/custom_missions/op_audit.gd")
const NEAR := 420.0  # m: closer than this it fights on its legs, further off it flies there
const LOOK_S := 1.0
const LULL_S := 25.0
const LULL_R := 900.0
const FAR := 9000.0  # m: no further than this for kills
const GUARD_R := 1500.0  # m: BETA this near a point it guards are met; else it waits there
const BIG_OFF := {"heavy": 300.0, "fort": 130.0}  # m: it stands this far off one
const BIG_FIRE := {"heavy": 450.0, "fort": 190.0}  # m: and shoots from inside this (the wing's own: HL_EYE_R, FORT_KNEE_R)
const BIG_BETA := 120.0  # m: BETA this near it are shot first (FORT_SWARM_FIRST)

const POST_LOW := 0.12  # rounds or propellant left (0..1): off to a command post
const POST_FULL := 0.6  # and it's been refitted
const SWAMPED_S := 10.0  # s: this long under PilotMech.SWAMP_N of them, it comes back (OpRespawn.WAIT)
const BRAKE_R := 1100.0  # m: from here it slows for a herd
const KEEP_R := 150.0  # m: a herd nearer than this, it backs away as it fires

var m  # main.gd
var log_: RefCounted  # test_log.gd
var names := {}  # "group:op_x" -> its name on the map
var can_be_lost := false  # (a watcher's TSF online, scripts/watch_along.gd: swamped, it's lost like anyone's)
var _goal := Vector3.INF
var _why := ""
var _told := ""
var _next := -1.0
var _to_post := false
var _busy_t := 0.0  # mission seconds BETA were last near it
var _under := -1.0  # mission seconds it was swamped at; -1: it isn't
var _foe = null  # the enemy TSF it's after
var _big = null  # the Heavy Laser-class or Fort-class it's after


func _init(main, test_log: RefCounted) -> void:
	m = main
	log_ = test_log


func fly(a: Dictionary) -> Dictionary:
	var s = m.story
	if s == null or s.events == null or s.p.phase != "mech" or s.p.downed or not s.p.alive:
		return a
	if not can_be_lost:
		_swamped(s)
	if m.mission_t >= _next:
		_next = m.mission_t + LOOK_S
		_look(s)
	var rearm: Array = s._rearm_spot()
	if rearm[0] == Vector3.INF:
		rearm = [_post(s), 4.0]
	if _goal == Vector3.INF and not _to_post:
		return a
	var out := {}
	var steer := _goal
	if rearm[0] != Vector3.INF:
		out = s._ap_rearm(out, rearm[0], float(rearm[1]))
		steer = out.get("_steer", rearm[0])
	elif _why == "big" and FlightNav.flat(s.p.pos, _goal) < 700.0:
		out = _fight_big(s, s._ap_fight(out, _goal, true))
		steer = out.get("_steer", _goal)
	elif _why == "tsf" and FlightNav.flat(s.p.pos, _goal) < 900.0:
		out = _fight_tsf(s, s._ap_fight(out, _goal, true))
		steer = out.get("_steer", _goal)
	elif FlightNav.flat(s.p.pos, _goal) > NEAR:
		out = s._ap_rearm(out, _goal, 30.0) if FlightNav.flat(s.p.pos, _goal) > 700.0 else s._ap_fight(out, _goal, true)
		steer = out.get("_steer", _goal)
	else:
		out = s._ap_fight(out, _goal, _why == "point")
		steer = out.get("_steer", _goal)
	if _why == "herd" and rearm[0] == Vector3.INF:
		_keep_off(s, out)
	out.erase("_steer")
	var d: Vector3 = steer - s.p.pos
	out["turn"] = clampf(wrapf(atan2(-d.x, -d.z) - s.p.yaw, -PI, PI), -0.6, 0.6)
	return out


## SWAMP_N of them on it is a pilot's end (main_cameras.gd: knocked down for good), but a test run's can't be hurt: it lay under 480
## BETA on SADO ISLAND to the end of the test, and nothing that waited for the flight could happen (2026-12-22). So it comes back
## where a lost pilot would, in a fresh TSF if the mission has respawns, and the report counts it. The BETA let go alive.
func _swamped(s) -> void:
	var p: PilotMech = s.p
	if p.latched < PilotMech.SWAMP_N:
		_under = -1.0
		return
	if _under < 0.0:
		_under = m.mission_t
	if m.mission_t - _under < SWAMPED_S:
		return
	_under = -1.0
	var rsp := OpRespawn.live
	var fresh := rsp != null and is_instance_valid(rsp)
	var to: Array = rsp._spawn_for(Net.my_slot) if fresh else Story.start_of(m.mission_data) + ["the flight's start"]
	if to.size() < 3:
		return
	log_.swamp(p.latched, String(to[2]).get_slice(" (", 0))
	s.swarm.release(Net.my_slot, p.pos)
	p.stun_t = 0.0
	p.unpin()
	p.latched = 0
	p.vel = Vector3.ZERO
	p.hover = false
	p.noe = false
	p.yaw = float(to[1])
	p.yaw_target = p.yaw
	p.pos = to[0]
	p.grounded = true
	p.prev_pos = p.pos
	p.prev_basis = p.basis()
	if fresh:
		p.propellant = p.prop_cap()
		if m.weapons != null:
			m.weapons.set_loadout(m.weapons.loadout_name)
	_next = -1.0


## On its way to a herd or in front of one: it slows in time, and backs away from what's close (it flew in at 860 km/h, came down in
## the middle of 400 BETA and was under them ten seconds later). Not while it's dodging a Destroyer-class.
func _keep_off(s, a: Dictionary) -> void:
	if s.swarm.destroyer_escape(s.p.pos) != Vector3.ZERO:
		return
	var d := FlightNav.flat(s.p.pos, _goal)
	var to: Vector3 = _goal - s.p.pos
	var closing: float = (Vector3(to.x, 0, to.z) / maxf(d, 1.0)).dot(s.p.vel)
	if d < BRAKE_R and closing > maxf((d - KEEP_R) * 0.25, 20.0):
		a["w"] = -1.0
		a["boost"] = false
	elif d < KEEP_R:
		a["w"] = -1.0
		a["boost"] = d < KEEP_R * 0.5 and s.p.heat < 60.0


## Low, with a forward command post or FARP of the mission's standing (OpRespawn): the nearest one's bay, till it's been refitted there.
func _post(s) -> Vector3:
	var rsp := OpRespawn.live
	var ups: Array = rsp.refits() if rsp != null and is_instance_valid(rsp) else []
	var low: float = minf(float(s.ss.player_ammo) if s.ss != null else 1.0, float(s.p.propellant) / 100.0)
	_to_post = not ups.is_empty() and low < (POST_FULL if _to_post else POST_LOW)
	if not _to_post:
		return Vector3.INF
	ups.sort_custom(func(x, y): return FlightNav.flat(x["at"], s.p.pos) < FlightNav.flat(y["at"], s.p.pos))
	return ups[0]["at"]


## Where the flight's needed now (_goal; INF: nowhere, the story's own autopilot flies).
func _look(s) -> void:
	_goal = Vector3.INF
	_why = ""
	_big = null
	_foe = null
	var ev = s.events
	if log_.fight_t < 0.0 or s.hud.results.size() > 0:
		return  # (its own start and its own end)
	var open := bool(s.data.get("open_map", false))
	var what := ""
	for e in ev.events:
		if not _due(ev, e):
			continue
		var w: Dictionary = e.get("when", {})
		if w.get("enter") is Dictionary and String(w["enter"].get("who", "player")) in ["player", "flight"]:
			var at: Array = w["enter"]["at"]
			_goal = Vector3(float(at[0]), Terrain.height(float(at[0]), float(at[1])), float(at[1]))
			_why = "point"
			what = "[%d, %d]" % [int(at[0]), int(at[1])]
		elif w.get("loss") is Dictionary and String(w["loss"].get("of", "")).begins_with("group:"):
			var g := String(w["loss"]["of"]).substr(6)
			if open or _stays(g):
				_goal = _herd(s, g)
				_why = "herd"
				what = String(names.get("group:" + g, g))
		elif w.get("loss") is Dictionary and OpStrains.is_ref(w["loss"].get("of")):
			for f in OpStrains.of_ref(String(w["loss"]["of"])):
				if not _dead(f) and (_goal == Vector3.INF or FlightNav.flat(f.pos, s.p.pos) < FlightNav.flat(_goal, s.p.pos)):
					_big = f
					_goal = f.pos
					_why = "big"
					what = "the Heavy Laser-class" if f is HeavyLaser else "the Fort-class"
		if _goal != Vector3.INF:
			break
	if not Scan.nearest(s.swarm, s.p.pos, LULL_R).is_empty():
		_busy_t = m.mission_t
	if open and _goal == Vector3.INF:
		what = _guard(s)
	# (enemy TSFs: any near what it guards, or, with nothing to guard, the nearest)
	var foe = _nearest_foe(s, _goal if _goal != Vector3.INF else s.p.pos)
	if foe != null and (_goal == Vector3.INF or (_why == "point" and FlightNav.flat(foe.pos, _goal) < GUARD_R)):
		_foe = foe
		_goal = foe.pos
		_why = "tsf"
		what = "the enemy TSFs"
	var hunt: bool = open or (m.mission_t - _busy_t > LULL_S and ev.events.any(func(e): return (e.get("when", {}) as Dictionary).has("kills") and _due(ev, e)))
	if _goal == Vector3.INF and hunt:
		var best := INF if open else FAR
		var parked := _parked(s)
		for g in s.groups:
			if parked.has(String(g)) or (not open and not _awake(s, String(g))):
				continue
			var at := _herd(s, String(g))
			if at != Vector3.INF and FlightNav.flat(at, s.p.pos) < best:
				best = FlightNav.flat(at, s.p.pos)
				_goal = at
				_why = "herd"
				what = String(names.get("group:" + String(g), "the nearest BETA"))
		if open:
			for b in HeavyLaser.all + FortClass.all:
				if is_instance_valid(b) and not _dead(b) and FlightNav.flat(b.pos, s.p.pos) < best:
					best = FlightNav.flat(b.pos, s.p.pos)
					_big = b
					_goal = b.pos
					_why = "big"
					what = "the Heavy Laser-class" if b is HeavyLaser else "the Fort-class"
			if _goal == Vector3.INF:
				_goal = _clear_of(s)
				if _goal != Vector3.INF:
					_why = "point"
					what = "a place clear of the ones due again"
	if what != "" and what != _told:
		log_._say("stage", "Your TSF heads for %s" % what)
	_told = what


## A point that loses the mission once BETA are in it, or have destroyed the command post there (_holds_at): the herd nearest to it, the
## most threatened one's first; none near: the point itself. It went off after the nearest BETA to itself, 3 km away, and the
## others walked onto the mark it had been told to hold (2026-12-22). What it heads for, in words; "": nothing to guard.
func _guard(s) -> String:
	var best := INF
	var what := ""
	var parked := _parked(s)
	for e in s.events.events:
		var at := _holds_at(s.events, e)
		if at == Vector3.INF:
			continue
		var of := String((e["when"].get("loss", {}) as Dictionary).get("of", ""))
		var guarded := "[%d, %d], to guard it" % [int(at.x), int(at.z)]
		if of.begins_with("ally:"):  # (it may be on the move)
			guarded = "%s, to guard them" % String(log_.unit_names.get(of.substr(5), "a unit of yours"))
		if what == "":
			_goal = at
			_why = "point"
			what = guarded
		for g in s.groups:
			if parked.has(String(g)):
				continue
			var b := _herd(s, String(g), at)
			if b != Vector3.INF and FlightNav.flat(b, at) < minf(best, GUARD_R):
				best = FlightNav.flat(b, at)
				_goal = b
				_why = "herd"
				what = guarded
	return what


## Where this event says the mission is lost, if it could fire next: BETA at a point, or a command post destroyed. INF: it doesn't.
func _holds_at(ev, e: Dictionary) -> Vector3:
	if not (e.get("do", []) as Array).any(func(c): return c is Array and not c.is_empty() and String(c[0]) == "lose") or not _due(ev, e):
		return Vector3.INF
	var w: Dictionary = e.get("when", {})
	if w.get("enter") is Dictionary and String(w["enter"].get("who", "")) == "beta":
		var at: Array = w["enter"]["at"]
		return Vector3(float(at[0]), Terrain.height(float(at[0]), float(at[1])), float(at[1]))
	if w.get("loss") is Dictionary and String(w["loss"].get("of", "")).begins_with("ally:") and Game.allies != null:
		return Game.allies.middle(String(w["loss"]["of"]).substr(5))  # (a convoy that must get through: along with it)
	if w.get("loss") is Dictionary and String(w["loss"].get("of", "")).begins_with("post:") and OpRespawn.live != null and is_instance_valid(OpRespawn.live):
		for f in OpRespawn.live.fcps:
			if String(f["id"]) == String(w["loss"]["of"]).substr(5):
				return f["at"]
	return Vector3.INF


## The waves that haven't set off yet: stowed 14 km out, but inside the map, and the nearest BETA there were on ASHFALL (the pilot
## flew off after them, and what had set off followed it: 900 BETA and no kills in 8 minutes, 2026-12-22).
func _parked(s) -> Dictionary:
	var out := {}
	if s.ss != null and s.ss.director != null:
		for e in s.ss.director.pool:
			if String(e["state"]) != "out" and float(e["t"]) <= 0.0:
				out[String(e["group"])] = true
	return out


static func _dead(b) -> bool:
	return OpStrains.is_dead(b)


## At a Heavy Laser-class or a Fort-class: its eye, or the knee it can best bring it down by (its body once it's slumped), when no
## BETA is close. The story's own autopilot (_ap_fight, `a`) shoots only at the swarm's.
func _fight_big(s, a: Dictionary) -> Dictionary:
	if not is_instance_valid(_big) or _dead(_big) or not Scan.nearest(s.swarm, s.p.pos, BIG_BETA).is_empty():
		return a
	var kind := "heavy" if _big is HeavyLaser else "fort"
	var from: Vector3 = s.p.pos + Vector3(0, 13.0, 0)
	var at: Vector3 = _big.eye_world() if kind == "heavy" else _knee(_big, from)
	var off := FlightNav.flat(at, s.p.pos)
	var sees := Wingman._sight(from, at)
	if not a.get("boost", false):  # (not while it's dodging)
		a["w"] = 1.0 if off > float(BIG_OFF[kind]) or not sees else (-1.0 if off < float(BIG_OFF[kind]) * 0.5 else 0.0)
	var d := at - from
	s.p.aim_pitch = clampf(atan2(d.y, Vector2(d.x, d.z).length()), deg_to_rad(-40), deg_to_rad(30))
	a["_steer"] = at
	a["fire"] = sees and off < float(BIG_FIRE[kind])
	return a


func _nearest_foe(s, to: Vector3):
	var best = null
	for w in (s.ss.fight.hostiles if s.ss != null and s.ss.fight != null else []):
		if is_instance_valid(w) and w.alive and (best == null or FlightNav.flat(w.pos, to) < FlightNav.flat(best.pos, to)):
			best = w
	return best


## At an enemy TSF: its chest, a little ahead of it, from 250 to 500 m, when it can see it.
func _fight_tsf(s, a: Dictionary) -> Dictionary:
	if not is_instance_valid(_foe) or not _foe.alive:
		return a
	var from: Vector3 = s.p.pos + Vector3(0, 13.0, 0)
	var off := FlightNav.flat(_foe.pos, s.p.pos)
	var at: Vector3 = _foe.pos + Vector3(0, 11.0, 0) + _foe.vel * (off / 1100.0)  # (Weapons.BULLET_SPEED)
	var sees := Wingman._sight(from, at)
	if not a.get("boost", false):
		a["w"] = 1.0 if off > 500.0 or not sees else (-1.0 if off < 250.0 else 0.0)
	var d := at - from
	s.p.aim_pitch = clampf(atan2(d.y, Vector2(d.x, d.z).length()), deg_to_rad(-40), deg_to_rad(30))
	a["_steer"] = at
	a["fire"] = sees and off < 700.0
	return a


## The nearest knee it still has, on the side with the most gone (three on a side bring it down: Wingman._fort_pick).
func _knee(f: FortClass, from: Vector3) -> Vector3:
	if f.down:
		return f.body_at()
	var at := f.body_at()
	var best := INF
	for li in 8:
		if f.severed & (1 << li):
			continue
		var sc: float = f.knee_at(li).distance_to(from) - 60.0 * f._n_severed(-1 if li < 4 else 1)
		if sc < best:
			best = sc
			at = f.knee_at(li)
	return at


## Everything's dead and one that comes again is due, held by a pilot near its spot (OpStrains): 300 m past the distance it waits
## for, on the side of its spot the flight's on. INF: none held.
func _clear_of(s) -> Vector3:
	if OpStrains.live == null:
		return Vector3.INF
	for u in OpStrains.live.units:
		if not u["up"] or not u["held_said"]:
			continue
		var at: Vector3 = OpStrains.live._at(u)
		var r := (OpStrains.SEEN_R if u["kind"] == "laser" else OpStrains.BIG_SEEN_R) + 300.0
		var d := Vector2(s.p.pos.x - at.x, s.p.pos.z - at.z)
		d = d.normalized() if d.length() > 1.0 else Vector2(0, 1)
		for k in 8:
			var q := Vector2(at.x, at.z) + d.rotated(PI / 4.0 * float((k + 1) / 2) * (1.0 if k % 2 == 1 else -1.0)) * r
			if absf(q.x) < Terrain.HALF - 1500.0 and absf(q.y) < Terrain.HALF - 1500.0 and Audit.surface(q) == "":
				return Vector3(q.x, Terrain.height(q.x, q.y), q.y)
	return Vector3.INF


## Could this event fire next, but for what it waits on (its clock run down, the events before it fired)?
func _due(ev, e: Dictionary) -> bool:
	var id := String(e["id"])
	if ev.fired.has(id) or not ev._since.has(id):
		return false
	var w: Dictionary = (e.get("when", {}) as Dictionary).duplicate()
	w.erase("enter")
	w.erase("loss")
	w.erase("arrive")
	w.erase("kills")
	return ev._holds(w, m.mission_t - float(ev._since[id]))


## A herd with orders to hold, or asleep till a pilot comes near: it never comes to the flight.
func _stays(g: String) -> bool:
	if OpHerds.live != null:
		for h in OpHerds.live.herds:
			if String(h["group"]) == g:
				return String(h["orders"]) != "advance"
	return g.begins_with("op_")


func _awake(s, g: String) -> bool:
	return s.swarm.nest_blobs(int(s.groups.get(g, -1))).any(func(b): return not bool(b.get("asleep", false)))


## The nearest living BETA of that group on the field (to `from`; INF: to the pilot); INF: none (dead, or a reserve that hasn't come yet).
func _herd(s, g: String, from := Vector3.INF) -> Vector3:
	if from == Vector3.INF:
		from = s.p.pos
	if OpHerds.live != null:
		for h in OpHerds.live.herds:
			if String(h["group"]) == g and h["reserve"] and not h["on"]:
				return Vector3.INF
	var best := INF
	var at := Vector3.INF
	for b in s.swarm.nest_blobs(int(s.groups.get(g, -1))):
		if absf((b["pos"] as Vector3).x) > Terrain.HALF or absf((b["pos"] as Vector3).z) > Terrain.HALF:
			continue  # (a reserve formation, stowed off the map)
		var n: Array = s._nearest_of(b, from)
		if float(n[0]) < best:
			best = float(n[0])
			at = n[1]
	return at
