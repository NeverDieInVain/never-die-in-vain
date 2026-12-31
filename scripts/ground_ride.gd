class_name GroundRide
extends RefCounted
## THE RIDE HOME (the Developer 2026-11-09, playing OPERATION: BEACHHEAD: "if im on foot, and this tank dude drives by, can
## he come and auto collect me, and then attempt to drive to a home point e.g. in this mission the FOB on the beachhead to
## rescue me"). ONE shared system; a mission only names where home is: "ride_home": {"x", "z", "name"} in its mission data.
## A mission with none has no ride.
##   - WHO: a human pilot out of a lost machine, on foot. Not one who got out of a working TSF by choice (G): it's right there.
##   - COMES: the nearest tank / IFV / engineer carrier within NOTICE_R m turns aside, drives up and stops by the pilot.
##   - CLIMBS ON: within BOARD_R m for BOARD_S s; automatic. The pilot rides on the engine deck, on the outside.
##   - DRIVES HOME: straight at the home point at its top speed, guns firing as ever. Story orders given to its group
##     meanwhile wait: they're kept and it goes back to them if the ride ends early.
##   - NOT A SAFE ROOM: still a pilot on foot to the swarm (Swarm._on_foot): a Tank-class landing, any blow, a Destroyer-class
##     going over it: dead, by the on-foot rules (LastResort.eaten). The vehicle knocked out: thrown clear, winded, on foot.
##   - J: waves it off or jumps off. It goes back to what it was doing, and no vehicle comes for COOL_S s.
##   - HOME: set down on foot beside it, still a normal target, the mission plays on. Alive at the end counts as extracted.
## The host decides everything (Allies are the host's) and tells the rider's game ("gride" fx; a client's J: "gridj").
## Log: GROUNDRIDE lines. Tests: the debug scenes foot_tank_rescue and foot_tank_rescue_killed.

const NOTICE_R := 150.0  # m: a vehicle this near comes
const BOARD_R := 13.0  # m from the vehicle's middle: near enough to climb on
const BOARD_S := 3.0  # s stopped beside you
const HOME_R := 200.0  # m: this near home, nobody needs a lift
const ARRIVE_R := 10.0  # m from the home point
const COME_MAX := 75.0  # s to reach the pilot before it gives up on a pilot who keeps running
const STUCK_S := 30.0  # s in which a ride must have moved STUCK_M m, or it gives up
const STUCK_M := 8.0
const COOL_S := 30.0  # s with no pickup after one ends early
const BRAKE := 3.9  # m/s2 (Allies._drive: accel x 1.5, a tank's)
const SEATS := {"mbt": Vector3(0.0, 1.75, 3.3), "ifv": Vector3(0.0, 2.08, 2.2), "eng": Vector3(0.0, 2.08, 2.2)}  # the deck, hull frame (-z ahead)
const NAMES := {"mbt": "TANK", "ifv": "IFV", "eng": "CARRIER"}
const SAY_S := 4.0

# the rider's stages, on the wire
const S_NONE := 0
const S_COME := 1
const S_RIDE := 2
const S_HOME := 3
const S_THROWN := 4
const S_GAVE_UP := 5

static var home := Vector3.INF
static var home_name := ""
static var jobs := {}  # host: slot -> the job
static var riders := {}  # slot -> vehicle id, on every machine (RemotePilot's seated figure)
static var _cool := {}  # host: slot -> no pickup until
static var _main = null
static var _t := 0.0
static var _scan := 0.0
static var _stage := S_NONE  # this machine's own pilot
static var _kind := ""
static var _say := ""
static var _say_t := 0.0
static var _off := "--ground-ride=off" in OS.get_cmdline_user_args()


static func reset(m) -> void:
	_main = m
	jobs = {}
	riders = {}
	_cool = {}
	_t = 0.0
	_scan = 0.0
	_stage = S_NONE
	_kind = ""
	_say = ""
	_say_t = 0.0
	home = Vector3.INF
	home_name = ""
	var d = m.mission_data.get("ride_home")
	if d is Dictionary and not _off:
		home = Vector3(float(d["x"]), 0.0, float(d["z"]))
		home_name = String(d.get("name", "HOME"))
		LogBatch.out("GROUNDRIDE home is %s at (%.0f, %.0f)" % [home_name, home.x, home.z])


## Every physics tick (main.gd).
static func tick(m, dt: float) -> void:
	if m != _main:
		reset(m)
	if home == Vector3.INF:
		return
	_t += dt
	if Net.is_host():
		_host(m, dt)
	_hint(m, dt)


static func riding(slot: int) -> bool:
	return riders.has(slot)


## A vehicle by id, or null.
static func unit(id: int):
	var al = Game.allies
	if al == null or not is_instance_valid(al) or id < 0 or id >= al.vehicles.size():
		return null
	return al.vehicles[id]


## Where a rider's feet are on this vehicle (world, game coordinates).
static func seat_world(u) -> Vector3:
	var n: Vector3 = u.up
	var f := Vector3(-sin(float(u.yaw)), 0.0, -cos(float(u.yaw)))
	var fz := (f - n * f.dot(n)).normalized()
	return (u.pos as Vector3) + Basis(fz.cross(n), n, -fz) * (SEATS.get(String(u.type), Vector3(0.0, 2.0, 2.0)) as Vector3)


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


# --- the host ---

static func _host(m, dt: float) -> void:
	var al = Game.allies
	if al == null or not is_instance_valid(al):
		return
	for k in jobs.keys():
		_step(m, al, k, jobs[k], dt)
	_scan -= dt
	if _scan > 0.0:
		return
	_scan = 1.0
	for p in _humans(m):
		if not jobs.has(int(p.slot)) and _wants_one(m, p):
			var u = _find(al, p.pos)
			if u != null:
				_begin(m, al, p, u)


static func _humans(m) -> Array:
	var out: Array = [m.player]
	for s in m.remotes:
		if s != Net.my_slot and Net.is_human(s) and is_instance_valid(m.remotes[s]):
			out.append(m.remotes[s])
	return out


static func _wants_one(m, p) -> bool:
	if not p.alive or p.phase != "foot" or p.scooter != null or p.carried_by != null or p.pod_saved or _t < float(_cool.get(int(p.slot), 0.0)) or _flat(p.pos, home) < HOME_R or m.training != null:
		return false
	if p is PilotMech:
		return not p.dismounted and p.ride_unit < 0 and not m.embark.busy()
	return p.get("_pod") is EjectPod  # (a co-op pilot: a pod flew, so there's no machine standing by)


static func _find(al, at: Vector3):
	var best = null
	var bd := NOTICE_R
	for u in al.vehicles:
		if not u.alive or not SEATS.has(String(u.type)) or u.walker != null or u.held_back or u.top <= 0.0 or u.pos.y < Terrain.sea_level or _claimed(u):
			continue
		var d := _flat(u.pos, at)
		if d < bd:
			bd = d
			best = u
	return best


static func _claimed(u) -> bool:
	for k in jobs:
		if jobs[k]["u"] == u:
			return true
	return false


static func _save(u) -> Dictionary:
	return {"route": u.route.duplicate(), "wi": u.wi, "loop": u.loop, "dest": u.dest, "face": u.face, "lead": u.lead, "spacing": u.spacing,
		"order": u.order, "top": u.top}


static func _restore(u, s: Dictionary) -> void:
	if not u.alive:
		return
	u.route = s["route"]
	u.wi = s["wi"]
	u.loop = s["loop"]
	u.dest = s["dest"]
	u.face = s["face"]
	u.lead = s["lead"]
	u.spacing = s["spacing"]
	u.order = s["order"]
	u.top = s["top"]
	u.parked = false


static func _steer(al, u, j: Dictionary, to: Vector3) -> void:
	al.drive(u, PackedVector3Array([to]), null, u.spacing, 0.0)
	j["dest"] = u.dest


## Someone else gave it orders (a story cue on its group): kept for afterwards, the ride goes on.
static func _ordered_away(u, j: Dictionary) -> bool:
	if u.order == "move" and (u.dest as Vector3).distance_to(j["dest"]) < 1.0:
		return false
	j["saved"] = _save(u)
	return true


static func _begin(m, al, p, u) -> void:
	var j := {"p": p, "u": u, "stage": S_COME, "t": 0.0, "board": 0.0, "re": 0.0, "stopping": false, "saved": _save(u), "dest": Vector3.INF,
		"st_t": 0.0, "st_at": u.pos}
	_steer(al, u, j, p.pos)
	jobs[int(p.slot)] = j
	LogBatch.out("GROUNDRIDE %s #%d comes for slot %d, %.0f m off" % [u.type, u.id, p.slot, _flat(u.pos, p.pos)])
	_status(m, int(p.slot), int(u.id), S_COME)


static func _step(m, al, k: int, j: Dictionary, dt: float) -> void:
	var p = j["p"]
	var u = j["u"]
	if not is_instance_valid(p) or not p.alive or p.phase != "foot" or p.scooter != null or p.carried_by != null:
		_end(m, k, j, S_NONE, true, "its passenger's gone")
	elif not u.alive:
		_end(m, k, j, S_THROWN if j["stage"] == S_RIDE else S_NONE, false, "the vehicle's knocked out")
	elif j["stage"] == S_COME:
		_come(m, al, k, j, dt)
	else:
		_ride(m, al, k, j, dt)


static func _come(m, al, k: int, j: Dictionary, dt: float) -> void:
	var p = j["p"]
	var u = j["u"]
	j["t"] += dt
	if j["t"] > COME_MAX:
		_end(m, k, j, S_NONE, true, "it can't catch the pilot")
		return
	if _ordered_away(u, j):
		j["stopping"] = false
		j["re"] = 0.0
	var d := _flat(u.pos, p.pos)
	if d < BOARD_R + (3.0 if j["stopping"] else 0.0):
		if not j["stopping"]:
			j["stopping"] = true
			u.face = u.yaw  # (stops as it is, no swinging round)
			var fwd := Vector3(-sin(float(u.yaw)), 0.0, -cos(float(u.yaw)))
			_steer(al, u, j, u.pos + fwd * float(u.speed) * float(u.speed) / (2.0 * BRAKE))
		j["board"] += dt
		if j["board"] >= BOARD_S:
			j["stage"] = S_RIDE
			j["st_t"] = 0.0
			j["st_at"] = u.pos
			_steer(al, u, j, home)
			LogBatch.out("GROUNDRIDE slot %d climbs on %s #%d, %.0f m from %s" % [p.slot, u.type, u.id, _flat(u.pos, home), home_name])
			_status(m, k, int(u.id), S_RIDE)
		return
	j["stopping"] = false
	j["board"] = 0.0
	j["re"] -= dt
	if j["re"] <= 0.0:
		j["re"] = 0.7
		_steer(al, u, j, p.pos)


static func _ride(m, al, k: int, j: Dictionary, dt: float) -> void:
	var u = j["u"]
	if _ordered_away(u, j):
		_steer(al, u, j, home)
	var left := _flat(u.pos, home)
	if left < ARRIVE_R:
		_arrive(m, k, j)
		return
	j["st_t"] += dt
	if j["st_t"] >= STUCK_S:
		if _flat(u.pos, j["st_at"]) >= STUCK_M:
			j["st_t"] = 0.0
			j["st_at"] = u.pos
		elif left < HOME_R:
			_arrive(m, k, j)  # (parked in the crowd at home)
		else:
			_end(m, k, j, S_GAVE_UP, true, "it's stuck")


static func _arrive(m, k: int, j: Dictionary) -> void:
	var u = j["u"]
	u.order = "hold"  # (stays at home now: its old post is a long way off)
	_end(m, k, j, S_HOME, false, "home")


static func _end(m, k: int, j: Dictionary, stage: int, restore: bool, why: String) -> void:
	jobs.erase(k)
	var u = j["u"]
	if restore:
		_restore(u, j["saved"])
	if stage != S_HOME:
		_cool[k] = _t + COOL_S
	LogBatch.out("GROUNDRIDE slot %d off %s #%d: %s, at (%.0f, %.0f)" % [k, u.type, u.id, why, u.pos.x, u.pos.z])
	_status(m, k, int(u.id), stage)


# --- the rider's own machine ---

static func _status(m, slot: int, uid: int, stage: int) -> void:
	Net.send_fx("gride", Vector3(slot, uid, stage), Vector3.ZERO)
	_apply(m, slot, uid, stage)


## main.gd _on_fx: the host's word on a rider, and a client's J.
static func on_fx(m, kind: String, a: Vector3) -> void:
	if m != _main:
		reset(m)
	if kind == "gride":
		_apply(m, int(a.x), int(a.y), int(a.z))
	elif Net.is_host() and jobs.has(int(a.x)):
		_let_go(m, int(a.x))


static func _apply(m, slot: int, uid: int, stage: int) -> void:
	if stage == S_RIDE:
		riders[slot] = uid
	else:
		riders.erase(slot)
	if slot != int(m.player.slot):
		return
	var p = m.player
	var u = unit(uid)
	_stage = stage if stage == S_COME or stage == S_RIDE else S_NONE
	_kind = String(NAMES.get(String(u.type), "VEHICLE")) if u != null else "VEHICLE"
	match stage:
		S_RIDE:
			p.ride_start(uid)
			if Game.sfx:
				Game.sfx.play("hull_bang", -8.0, 0.05)
		S_HOME:
			dismount(p, false)
			_tell("SET DOWN AT %s" % home_name)
		S_THROWN:
			dismount(p, true)
			_tell("%s KNOCKED OUT" % _kind)
		S_GAVE_UP:
			dismount(p, false)
			_tell("THE %s CAN'T GET THROUGH" % _kind)
		S_NONE:
			dismount(p, false)


## Off the vehicle, on the ground beside it (idempotent: PilotMech's own step finds a dead vehicle too).
static func dismount(p, thrown: bool) -> void:
	if p.ride_unit < 0:
		return
	var u = unit(p.ride_unit)
	var at: Vector3 = p.pos
	if u != null:
		var right := Basis(Vector3.UP, float(u.yaw)) * Vector3.RIGHT
		at = (u.pos as Vector3) + right * (float(u.radius) + (3.0 if thrown else 1.5))
	p.ride_off(at, thrown)
	if thrown and _main != null:
		_stage = S_NONE
		_main.cockpit.jolt(1.0)
		if Game.sfx:
			Game.sfx.play("ground_hit", 0.0, 0.05)


## J on foot: waves off the one coming, or jumps off. True: J was for this.
static func press_j(m) -> bool:
	if _stage == S_NONE:
		return false
	var slot := int(m.player.slot)
	if Net.is_host():
		_let_go(m, slot)
	else:
		Net.send_fx("gridj", Vector3(slot, 0, 0), Vector3.ZERO)
		_apply(m, slot, -1, S_NONE)
	return true


static func _let_go(m, slot: int) -> void:
	var j: Dictionary = jobs[slot]
	_end(m, slot, j, S_NONE, true, "waved off" if j["stage"] == S_COME else "the pilot jumped off")


static func _tell(text: String) -> void:
	_say = text
	_say_t = SAY_S


static func _hint(m, dt: float) -> void:
	_say_t = maxf(_say_t - dt, 0.0)
	var text := ""
	if _stage == S_COME:
		text = "%s COMING FOR YOU  -  J: WAVE OFF" % _kind
	elif _stage == S_RIDE:
		text = "RIDING TO %s  -  J: JUMP OFF" % home_name
	elif _say_t > 0.0:
		text = _say
	m.hud.ride_hint = text
