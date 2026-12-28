class_name CarrierLaunch
extends Node
## The TSF carrier's launch sequence (2026-10-18), scripted and reusable: up to 10 TSFs (the game's own
## MechModels) brought up from the hangar deck on the CarrierShip's five elevators, stepped off to their launch
## pads, lifted off vertically on their jump units and flown off in formation.
##
##   var launch := CarrierLaunch.new()
##   add_child(launch)
##   launch.setup(ship, models, {"rise": 9.0, "player": 0})   # models: Array of MechModel (<= 10), unparented or not
##   launch.lifted_off.connect(...); launch.handed_off.connect(_take_control)
##   launch.start()
##
## Two waves: TSF i rides elevator i % 5; the first five start on the platforms down in the hangar, the
## second five wait in the scaffold bays behind them (CarrierShip.bay) and walk on when their platform comes
## back down. On the deck each turns, walks to its pad (wave 1 to port, wave 2 to starboard: CarrierShip.pad),
## the deflector behind the pad comes up, its units spool, it climbs straight up, then pitches into flight
## and forms on the first one off (a wedge, cfg "spacing") on cfg "heading" (0: over the bow).
## "from": "elevator" lifts off from the platform itself (no walk), quicker.
##
## MISSIONS: cfg "player" = the index of the player's TSF: at cfg "handoff" ("climb": its lift-off,
## "depart": as it pitches into flight) the launcher lets go of it and emits handed_off(i, model, velocity),
## world space; from then on it's the caller's. The others carry on to the formation and emit departed(i)
## once clear (cfg "clear" m from the ship); their models stay where they are for the caller to take over
## or free (release(i) stops driving one at any time).

signal elevator_up(i: int)  # TSF i's platform is flush with the deck
signal on_pad(i: int)
signal lifted_off(i: int, model: MechModel)
signal handed_off(i: int, model: MechModel, velocity: Vector3)
signal departed(i: int)
signal all_launched

## Timings (s) and distances (m); any of them can be overridden in setup's cfg.
const DEFAULTS := {
	"stagger": 1.6,  # between the elevators starting (bow first)
	"warn": 1.5,  # the beacons turn this long before a platform moves
	"rise": 9.0,  # the hangar floor to the deck
	"lower": 7.0,  # back down for the next
	"hold": 1.2,  # on the deck before stepping off
	"turn": 1.1,  # a quarter turn on the spot
	"walk": 9.0,  # walking speed (m/s; the game's walk is PilotMech.WALK_SPEED, 13)
	"settle": 0.8,  # on the pad, facing the course, before the units light
	"spool": 1.8,  # units lit, on its feet, building thrust
	"climb": 3.6,  # the vertical climb
	"climb_h": 42.0,  # how high it climbs straight up (above the deck)
	"cruise": 110.0,  # m/s once formed up
	"accel": 16.0,  # m/s2 as it pitches over
	"alt": 160.0,  # the formation's height above the water
	"heading": 0.0,  # degrees off the bow (+: to starboard)
	"spacing": 34.0,  # the wedge's step
	"board": 1.0,  # the second wave: on the platform before it moves
	"from": "pad",  # "pad" | "elevator"
	"count": 10,
	"player": -1,  # the player's TSF (missions): handed off at "handoff"
	"handoff": "climb",  # "climb" | "depart"
	"clear": 2500.0,  # departed() this far from the ship
	"form_time": 8.0,  # s the leader flies slow (0.4 x cruise) for the others to form on it
}

var ship: CarrierShip
var cfg := {}
var tsf: Array = []  # per TSF: its state (Dictionary)
var clock := 0.0
var running := false
var _leader := -1  # the first to depart: the formation forms on it
var _launched := 0
var _followers := 0  # slots handed out so far
var _all_sent := false
var _evade_until := -1.0  # (evade(): the flight breaking for the deck till then)
var _evade_alt := 18.0
var _gone := 0


func setup(p_ship: CarrierShip, models: Array, p_cfg := {}) -> void:
	ship = p_ship
	cfg = DEFAULTS.duplicate()
	for k in p_cfg:
		cfg[k] = p_cfg[k]
	var n := mini(models.size(), mini(int(cfg["count"]), 10))
	var world := ship.get_parent() as Node3D
	tsf.clear()
	for i in n:
		var m: MechModel = models[i]
		if m.get_parent() == null:
			world.add_child(m)
		m.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		var e := i % 5
		var wave := i / 5
		var s := {"i": i, "m": m, "e": e, "wave": wave, "pad": e * 2 + wave, "phase": "", "t": 0.0,
			"pos": Vector3.ZERO, "yaw": 0.0, "vel": Vector3.ZERO, "gpos": Vector3.ZERO, "free": false}
		if wave == 0:
			s["phase"] = "ride"
			s["pos"] = ship.elevator_top(e)
		else:
			s["phase"] = "bay"
			s["pos"] = ship.bay(e)
		tsf.append(s)
		_pose_ground(s, 0.0)
		_place(s)
	for e in 5:
		ship.set_elevator(e, 0.0)


func start() -> void:
	running = true
	clock = 0.0


## Stop driving TSF i (its model stays where it is, the caller's now).
func release(i: int) -> void:
	tsf[i]["free"] = true
	_check_all()


func state(i: int) -> String:
	return String(tsf[i]["phase"])


## Where TSF i is, world space (for cameras).
func world_pos(i: int) -> Vector3:
	return (tsf[i]["m"] as Node3D).global_position


func _process(dt: float) -> void:
	if not running or ship == null:
		return
	clock += dt
	for s: Dictionary in tsf:
		if not s["free"]:
			_step(s, dt)


func _f(k: String) -> float:
	return float(cfg[k])


# --- Each TSF's script --------------------------------------------------------------------------------------

func _step(s: Dictionary, dt: float) -> void:
	s["t"] = float(s["t"]) + dt
	var t: float = s["t"]
	var e: int = s["e"]
	var m: MechModel = s["m"]
	match String(s["phase"]):
		"bay":
			# The second wave: waiting in the scaffold bay until its platform is back down and clear.
			_pose_ground(s, dt)
			if _platform_free(e, s) and ship.elevator_k(e) <= 0.001 and not ship.elevator_moving(e) and clock > 2.0:
				_go(s, "walk_on")
		"walk_on":
			var to := ship.elevator_top(e)
			if _walk_to(s, to, dt):
				_go(s, "board")
		"board":
			_pose_ground(s, dt)
			if t >= _f("board"):
				ship.move_elevator(e, true, _f("rise"), _f("warn"))
				_go(s, "ride")
		"ride":
			if int(s["wave"]) == 0 and not s.get("sent", false) and clock >= e * _f("stagger"):
				s["sent"] = true
				ship.move_elevator(e, true, _f("rise"), _f("warn"))
			s["pos"] = ship.elevator_top(e)
			_pose_ground(s, dt)
			if s.get("sent", false) or int(s["wave"]) == 1:
				if ship.elevator_k(e) >= 0.999 and not ship.elevator_moving(e):
					elevator_up.emit(int(s["i"]))
					_go(s, "hold")
		"hold":
			_pose_ground(s, dt)
			if t >= _f("hold"):
				if String(cfg["from"]) == "elevator":
					_go(s, "settle")
				else:
					ship.raise_deflector(int(s["pad"]), true)
					s["yaw0"] = s["yaw"]
					var to: Vector3 = ship.pad(int(s["pad"]))
					s["yaw1"] = atan2(-(to.x - (s["pos"] as Vector3).x), -(to.z - (s["pos"] as Vector3).z))
					_go(s, "turn_out")
		"turn_out":
			_turn(s, float(s["yaw1"]), dt)
			if t >= _f("turn"):
				_go(s, "walk_off")
		"walk_off":
			var to: Vector3 = ship.pad(int(s["pad"]))
			if not s.get("left_platform", false) and _off_platform(s):
				s["left_platform"] = true
				ship.move_elevator(e, false, _f("lower"), 0.6)  # (back down for the next)
			if _walk_to(s, to, dt):
				s["yaw0"] = s["yaw"]
				_go(s, "turn_in")
		"turn_in":
			_turn(s, _course_yaw(), dt)
			if t >= _f("turn"):
				on_pad.emit(int(s["i"]))
				_go(s, "settle")
		"settle":
			_pose_ground(s, dt)
			if String(cfg["from"]) == "elevator":
				s["yaw"] = lerp_angle(float(s["yaw"]), _course_yaw(), minf(dt * 2.0, 1.0))
			if t >= _f("settle"):
				_go(s, "spool")
		"spool":
			# On its feet, the units lit and building: a crouch into it at the end.
			m.grounded = true
			m.stance = 0.0
			m.throttle = clampf(t / _f("spool"), 0.0, 1.0) * 0.8
			m.thrust_dir = Vector3(0, 1, 0) * clampf(t / _f("spool"), 0.0, 1.0) * 0.6
			ship.pad_blast(int(s["pad"]) if String(cfg["from"]) == "pad" else -1 - e, true)
			_place(s)
			if t >= _f("spool"):
				s["y0"] = (s["pos"] as Vector3).y
				_go(s, "climb")
				_launched += 1
				lifted_off.emit(int(s["i"]), m)
				if int(s["i"]) == int(cfg["player"]) and String(cfg["handoff"]) == "climb":
					_hand_off(s, Vector3(0, 8.0, 0))
					return
		"climb":
			# Straight up on the units: fast off the pad, easing to a hover at climb_h.
			var k := clampf(t / _f("climb"), 0.0, 1.0)
			var h := _f("climb_h") * (k * k * (3.0 - 2.0 * k) * 0.6 + k * 0.4)  # (heavy off the pad, building, easing to the hover)
			var p: Vector3 = s["pos"]
			p.y = float(s["y0"]) + h
			s["pos"] = p
			m.grounded = false
			m.throttle = 1.0
			m.stance = 0.0
			m.thrust_dir = Vector3(0, 1.0, 0)
			if t > 0.9:
				ship.pad_blast(int(s["pad"]) if String(cfg["from"]) == "pad" else -1 - e, false)
			if String(cfg["from"]) == "elevator" and t > 1.2 and not s.get("left_platform", false):
				s["left_platform"] = true
				ship.move_elevator(e, false, _f("lower"), 0.5)
			if String(cfg["from"]) == "pad" and t > 1.5:
				ship.raise_deflector(int(s["pad"]), false)
			_place(s)
			if k >= 1.0:
				# Into the world frame for the flight (the ship may move under it).
				s["gpos"] = ship.global_transform * (s["pos"] as Vector3)
				s["vel"] = ship.global_transform.basis * Vector3(0, 2.0, 0)
				if _leader < 0:
					_leader = int(s["i"])
					s["slot"] = Vector3.ZERO
				else:
					_followers += 1
					s["slot"] = _slot(_followers)
				_go(s, "depart")
				if int(s["i"]) == int(cfg["player"]) and String(cfg["handoff"]) == "depart":
					_hand_off(s, s["vel"])
					return
		"depart":
			_fly(s, dt)
			var d := ((s["gpos"] as Vector3) - ship.global_position).length()
			if d > _f("clear") and not s.get("gone", false):
				s["gone"] = true
				departed.emit(int(s["i"]))
				_gone += 1
				_check_all()


## Tests: --carrier-log prints each TSF's steps as it takes them.
static var _log := "--carrier-log" in OS.get_cmdline_user_args()


func _go(s: Dictionary, ph: String) -> void:
	if _log:
		LogBatch.out("CARRIER LAUNCH t %6.2f  TSF %d (elevator %d) -> %s" % [clock, int(s["i"]) + 1, int(s["e"]) + 1, ph])
	s["phase"] = ph
	s["t"] = 0.0


func _hand_off(s: Dictionary, vel_local: Vector3) -> void:
	s["free"] = true
	s["handed"] = true
	var v := ship.global_transform.basis * vel_local
	handed_off.emit(int(s["i"]), s["m"], v)
	_check_all()


## all_launched once every TSF has departed (or been handed off / released).
func _check_all() -> void:
	if _all_sent:
		return
	for o: Dictionary in tsf:
		if not (o.get("gone", false) or o["free"]):
			return
	_all_sent = true
	all_launched.emit()


## Nobody else is on (or walking onto) elevator e.
func _platform_free(e: int, me: Dictionary) -> bool:
	for o: Dictionary in tsf:
		if o == me or int(o["e"]) != e:
			continue
		if String(o["phase"]) in ["ride", "hold", "board", "walk_on"]:
			return false
		if String(o["phase"]) in ["turn_out", "walk_off"] and not o.get("left_platform", false):
			return false
		if String(cfg["from"]) == "elevator" and String(o["phase"]) in ["settle", "spool"]:
			return false
		if String(cfg["from"]) == "elevator" and String(o["phase"]) == "climb" and not o.get("left_platform", false):
			return false
	return true


func _off_platform(s: Dictionary) -> bool:
	var p: Vector3 = s["pos"]
	var c := ship.elevator_top(int(s["e"]))
	return absf(p.x - c.x) > CarrierShip.ELEV_HALF + 3.0 or absf(p.z - c.z) > CarrierShip.ELEV_HALF + 3.0


func _course_yaw() -> float:
	return -deg_to_rad(_f("heading"))


## The wedge: slot n (1..) alternately right and left of the leader, a step back and out per pair, a little higher.
func _slot(n: int) -> Vector3:
	var row := (n + 1) / 2
	var side := 1.0 if n % 2 == 1 else -1.0
	var sp := _f("spacing")
	return Vector3(side * row * sp, row * 4.0, row * sp * 0.9)  # (course frame: x right, z back)


# --- Walking, turning, flying ----------------------------------------------------------------------------------

## Walk toward `to` (ship frame) facing the way it goes; true on arrival.
func _walk_to(s: Dictionary, to: Vector3, dt: float) -> bool:
	var m: MechModel = s["m"]
	var p: Vector3 = s["pos"]
	var d := Vector3(to.x - p.x, 0.0, to.z - p.z)
	var dist := d.length()
	var v := _f("walk") * clampf(dist / 4.0 + 0.35, 0.0, 1.0)
	if dist < 0.15:
		s["pos"] = Vector3(to.x, to.y, to.z)
		_pose_ground(s, dt)
		return true
	var step := minf(v * dt, dist)
	p += d / dist * step
	p.y = to.y
	s["pos"] = p
	s["yaw"] = lerp_angle(float(s["yaw"]), atan2(-d.x, -d.z), minf(dt * 5.0, 1.0))
	m.stride += step / 7.0
	m.grounded = true
	m.throttle = 0.0
	m.thrust_dir = Vector3.ZERO
	m.stance = 0.0
	_place(s)
	return false


func _turn(s: Dictionary, to_yaw: float, dt: float) -> void:
	var k := clampf(float(s["t"]) / _f("turn"), 0.0, 1.0)
	var a := lerp_angle(float(s["yaw0"]), to_yaw, MechModel.servo_ease(k))
	var m: MechModel = s["m"]
	m.stride += absf(angle_difference(float(s["yaw"]), a)) * 0.6  # (the feet shuffle round)
	s["yaw"] = a
	_pose_ground(s, dt)


func _pose_ground(s: Dictionary, _dt: float) -> void:
	var m: MechModel = s["m"]
	m.grounded = true
	m.throttle = 0.0
	m.thrust_dir = Vector3.ZERO
	m.stance = 0.0
	_place(s)


func _place(s: Dictionary) -> void:
	var m: MechModel = s["m"]
	m.global_transform = ship.global_transform * Transform3D(Basis(Vector3.UP, float(s["yaw"])), s["pos"])


## In flight (world frame): the leader pitches over onto the course, accelerating and climbing to the
## formation's height; the others chase their slot on it.
func _fly(s: Dictionary, dt: float) -> void:
	var m: MechModel = s["m"]
	var basis := ship.global_transform.basis * Basis(Vector3.UP, _course_yaw())
	var fwd := -basis.z
	var right := basis.x
	var vel: Vector3 = s["vel"]
	var p: Vector3 = s["gpos"]
	var ev := evading()
	var alt := ship.global_position.y + (_evade_alt if ev else _f("alt"))
	var want: Vector3
	var cr := _f("cruise")
	var t: float = s["t"]
	if int(s["i"]) == _leader or not _leader_flying():
		# The leader holds a slow climb-out while the rest come up on its wing ("form_time"), then opens up.
		var lead_cr := cr * clampf((t - _f("form_time")) / 6.0 + 0.4, 0.4, 1.0)
		if ev:
			lead_cr = maxf(lead_cr, cr * 0.8)  # (breaking: full power, down to the deck)
		var sp := move_toward(Vector2(vel.x, vel.z).length(), lead_cr, _f("accel") * dt * (2.0 if ev else 1.0))
		want = fwd * sp + Vector3(0, clampf((alt - p.y) * (0.6 if ev else 0.25), -38.0 if ev else -6.0, 14.0), 0)
	else:
		var L: Dictionary = tsf[_leader]
		var lp: Vector3 = L["gpos"]
		var lv: Vector3 = L["vel"]
		var sl: Vector3 = s["slot"]
		var target := lp + right * sl.x + Vector3.UP * sl.y - fwd * sl.z
		if ev:
			target.y = minf(target.y, alt + sl.y * 0.25)  # (the wing goes down with the leader, not to its slot's height)
		var to := target - p
		want = lv + to * (0.8 if ev else 0.45)
		var mx := cr * 1.45
		if want.length() > mx:
			want = want.normalized() * mx
	if ev:
		# Jinking: each machine weaving its own way across the line of sight, hard.
		var i := float(s["i"])
		want += right * sin(clock * 2.3 + i * 1.9) * 32.0 + Vector3(0, sin(clock * 3.1 + i * 2.7) * 6.0, 0)
	# Out of the climb: ease from the hover into the chase over ~2.5 s (the units swinging back).
	var ease_k := clampf(t / 2.5, 0.0, 1.0)
	var acc := _f("accel") * (0.4 + 0.6 * ease_k) * (2.4 if ev else 1.0)
	vel = vel.move_toward(want, acc * dt * 1.6)
	p += vel * dt
	s["vel"] = vel
	s["gpos"] = p
	var hv := Vector2(vel.x, vel.z)
	m.grounded = false
	m.throttle = clampf(0.6 + hv.length() / 160.0, 0.0, 1.0)
	m.stance = move_toward(m.stance, 1.0 if hv.length() > 40.0 else 0.0, dt * 0.9)
	var local := Basis(Vector3.UP, float(s["yaw"])).inverse() * (ship.global_transform.basis.inverse() * vel)
	m.thrust_dir = m.thrust_dir.lerp(Vector3(local.x / 40.0, 0.35 + vel.y / 20.0, local.z / 40.0).limit_length(1.0), minf(dt * 3.0, 1.0))
	if hv.length() > 3.0:
		var wy := atan2(-vel.x, -vel.z)
		s["yaw"] = lerp_angle(float(s["yaw"]), wy - ship.global_rotation.y, minf(dt * 2.0, 1.0))
	m.global_transform = Transform3D(Basis(Vector3.UP, float(s["yaw"]) + ship.global_rotation.y), p)


## Under fire (a Laser-class has them): the flight breaks for the deck for `seconds`, down to `noe_alt` m over
## the water (NOE), at full power, each machine jinking across the line of sight; then climbs back to its height.
func evade(seconds := 6.0, noe_alt := 18.0) -> void:
	_evade_until = clock + seconds
	_evade_alt = noe_alt


func evading() -> bool:
	return clock < _evade_until


func _leader_flying() -> bool:
	return _leader >= 0 and String(tsf[_leader]["phase"]) == "depart" and not tsf[_leader]["free"]
