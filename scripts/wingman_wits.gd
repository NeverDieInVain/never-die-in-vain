extends "res://scripts/wingman_core.gd"
## Part of wingman.gd, split by layer (docs/architecture/README.md). Layer 7: WITS (0.8.0): reading the ground and what's on it.
##   the ground to stay off   a big BETA's shells, gas, globs, tail, the hole it's coming up from (WingHazards): out of them, round
##                            them, or waiting beside them till they're over; across the tail's line as across a Fort-class's
##   where it fights from     not on a cliff or out over deep water; from a big BETA, where its weapon is weakest (stand_off)
##   no line of sight         a ridge, a block or smoke in the way: up over it for a burst, else a step to where it can see
##   a steep face on foot     up it on the units, not run straight up it
## Every think (0.3 s), after the tactics' own; the moves are here too. How soon and how well is the pilot's skill, as
## everywhere. --wing-wits=off (WingHazards.off): none of it.

const WIT_NOTICE := 0.5  # s (x sk react) in the way of something before it's read
const WIT_AGAIN := 0.9  # s till a pilot who missed it looks again
const WIT_READ := Vector2(0.4, 0.97)  # the chance a look reads it, at hd 0 / 1
const WIT_FEEL := 25.0  # m on its way it looks at before it walks in
const NOE_WIT_V := 60.0  # m/s in NOE: over this it steers round, it doesn't stop
const NOE_WIT_ACC := 38.0
const LOOK_WAIT := Vector2(2.4, 0.9)  # s with nothing in sight before it does something about it, at hd 0 / 1
const LOOK_UP_S := 3.0
const LOOK_UP_MAX := 8.0
const LOOK_SHIFT_S := 15.0
const LOOK_LEASH := 450.0  # m from the lead at most
const SPOT_STEEP := 0.77  # the ground's normal y: steeper (40 deg) is no place to stand
const SPOT_DEEP := 8.0  # m of water
const RISE_SLOPE := 0.78  # (38 deg)
const RISE_FUEL := 8.0

static var _wit_log := "--witslog" in OS.get_cmdline_user_args()

var _haz_t := 0.0  # s in the way of it, not read yet
var _haz_to := Vector3.INF  # where it's going to be out of it (its own place: it's waiting)
var _haz_run := Vector3.ZERO  # across a big BETA's blow
var _haz_side := Vector3.ZERO  # NOE: steering round
var _haz_aim: Object = null  # the big BETA whose blow it has looked at
var _haz_aim_ok := false
var _blind_t := 0.0
var _look_i := 0
var _look_t := 0.0  # s left up looking over
var _look_held := 0.0
var _look_hold := 0.0  # s left on the stepped-out spot
var _rise_y := -INF
var _rise_left := 0.0
var _deck_y := -INF  # Terrain.deck_ahead, looked at every DECK_EVERY s
var _deck_age := INF
const DECK_EVERY := 0.1
var wits_n := {}  # (tests) what it did, how often


func _wit(what: String) -> void:
	wits_n[what] = int(wits_n.get(what, 0)) + 1
	if _wit_log:
		LogBatch.out("WITS %.1f %s (%s) %s at (%.0f, %.0f, %.0f) agl %.0f fuel %.0f" % [_t, callsign, pilot_class, what, pos.x, pos.y, pos.z, agl, propellant])


func _wits_think(leader) -> void:
	if WingHazards.off:
		return
	_haz_think(leader)
	_spot_think(leader)
	_look_think(leader)
	_rise_think()


# --- the ground to stay off ---

func _haz_think(leader) -> void:
	var was := _haz_to != Vector3.INF
	_haz_to = Vector3.INF
	_haz_side = Vector3.ZERO
	_haz_shift = Vector3.ZERO
	if BigCreature.all.is_empty():
		_haz_run = Vector3.ZERO
		_haz_t = 0.0
		return
	_haz_blow()
	if not WingHazards.live():
		_haz_t = 0.0
		return
	var post := story_post != Vector3.INF
	if not post and tac != "" and _tac_off_v != Vector3.INF:
		var sp: Vector3 = leader.pos + _tac_off_v
		sp.y = Terrain.surface(sp.x, sp.z)
		var clear := WingHazards.way_out(sp, Vector3.ZERO, _threat_p, true)
		if clear != Vector3.INF:
			_haz_shift = Vector3(clear.x - sp.x, 0.0, clear.z - sp.z)
	if rescue_role != "":
		return  # (a pilot down in it: in all the same)
	var hv := Vector3(vel.x, 0.0, vel.z)
	if noe and hv.length() > NOE_WIT_V:
		for t in [0.8, 1.8]:
			var q: Vector3 = pos + hv * t
			var o := WingHazards.way_out(q, hv, Vector3.INF, false)
			if o != Vector3.INF and _haz_read():
				var n := hv.normalized()
				var off := Vector3(o.x - q.x, 0.0, o.z - q.z)
				off -= n * off.dot(n)
				_haz_side = off.normalized() if off.length() > 1.0 else Vector3(-n.z, 0.0, n.x) * (1.0 if slot % 2 == 0 else -1.0)
				return
		return
	var own := WingHazards.way_out(pos, hv, _threat_p, false)
	if own != Vector3.INF:
		if was or _haz_read():
			_haz_to = own
			if not was:
				_wit("out")
		return
	# (clear here: and the next few metres of its way?)
	var goal: Vector3 = story_post if post else (leader.pos + _tac_off_v + _haz_shift + _look_shift if _fight and tac != "" and _tac_off_v != Vector3.INF else _slot_now)
	if goal == Vector3.INF:
		return
	var way := Vector3(goal.x - pos.x, 0.0, goal.z - pos.z).limit_length(WIT_FEEL)
	if way.length() < 3.0 or WingHazards.depth(pos + way, false) <= 0.0:
		_haz_t = 0.0
		return
	if not was and not _haz_read():
		return
	_haz_to = pos  # (it waits for it to be over, or goes round)
	for a in [0.9, -0.9, 1.6, -1.6]:
		var q := pos + way.rotated(Vector3.UP, a if slot % 2 == 0 else -a)
		if WingHazards.depth(q, false) <= 0.0:
			_haz_to = q
			break
	if not was:
		_wit("round" if _haz_to != pos else "wait")


## Read yet? (Each think it's in the way of something.)
func _haz_read() -> bool:
	_haz_t += 0.3
	if _haz_t < WIT_NOTICE * float(sk["react"]):
		return false
	if randf() < lerpf(WIT_READ.x, WIT_READ.y, _dza_skill()):
		return true
	_haz_t -= WIT_AGAIN
	return false


## A big BETA's blow coming down on it: across its line, as the Fort-class's (_fort_dodge).
func _haz_blow() -> void:
	var by: BigCreature = null
	for c in BigCreature.all:
		if is_instance_valid(c) and c.aims_at(self):
			by = c
			break
	if by == null:
		_haz_run = Vector3.ZERO
		_haz_aim = null
		return
	if not is_same(by, _haz_aim):
		_haz_aim = by
		_haz_aim_ok = randf() < clampf(FORT_READ + FORT_HD * float(sk["hd"]), 0.0, 0.95)  # (one look a blow)
		if _haz_aim_ok:
			_wit("blow")
		return  # (seen; the next think it moves)
	if not _haz_aim_ok or _legless():
		return
	var line := Vector3(pos.x - by.pos.x, 0.0, pos.z - by.pos.z)
	line = line.normalized() if line.length() > 0.5 else Vector3(sin(yaw), 0.0, cos(yaw))
	var side := Vector3(-line.z, 0.0, line.x)
	var go := _haz_run if _haz_run != Vector3.ZERO else Vector3(vel.x, 0.0, vel.z)
	var first := _haz_run == Vector3.ZERO
	_haz_run = -side if go.dot(side) < 0.0 else side
	if first and _hd_ready(true, true) and propellant > HardDash.ai_reserve(float(sk["hd"])) and randf() < HardDash.ai_chance(float(sk["hd"]), 0.8):
		_start_hd((_haz_run + line * 0.4).normalized(), "big")


## The move while it's getting out of it (false: the usual move).
func _haz_move(dt: float) -> bool:
	if _haz_to == Vector3.INF and _haz_run == Vector3.ZERO:
		return false
	if (melee != null and melee.engaged) or _d_esc != Vector3.ZERO or rescue_role != "" or haf:
		return false
	var hv := Vector3(vel.x, 0.0, vel.z)
	if noe and hv.length() > NOE_WIT_V and _haz_run == Vector3.ZERO:
		return false
	if _dz_step(dt):
		return true  # (the hard dash)
	var want := Vector3.ZERO
	if _haz_run != Vector3.ZERO:
		want = _haz_run * FORT_RUN_V * _thrust()
	else:
		var to := Vector3(_haz_to.x - pos.x, 0.0, _haz_to.z - pos.z)
		var d := to.length()
		if d > 2.0:
			var top := D_JINK * _thrust() if _thrust() > 0.3 and propellant > 5.0 else RUN_SPEED_AI * _legs()
			want = to / d * minf(top, d * 1.5 + 6.0)
	if _legless():
		want *= 0.15
	var dv := (want - hv).limit_length(FORT_ACCEL * (0.5 if _crippled() else 1.0) * dt)
	vel.x += dv.x
	vel.z += dv.z
	pos.x += vel.x * dt
	pos.z += vel.z * dt
	return true


# --- where it fights from ---

static func _bad_ground(p: Vector3) -> bool:
	return Terrain.water_depth(p.x, p.z) > SPOT_DEEP or Terrain.normal(p.x, p.z).y < SPOT_STEEP


## A freshly planned spot on a cliff or out over deep water: the nearest good one round the lead, or nearer it.
func _spot_think(leader) -> void:
	if _tac_plan_t != ENGAGE_REPLAN or _tac_off_v == Vector3.INF or not _cf_c.is_empty() or Terrain.interior != null or Terrain.deck != null:
		return
	var lp: Vector3 = leader.pos
	if not _bad_ground(lp + _tac_off_v) or Terrain.water_depth(lp.x, lp.z) > SPOT_DEEP:
		return
	for k in [[0.35, 1.0], [-0.35, 1.0], [0.0, 0.65], [0.7, 0.9], [-0.7, 0.9], [0.0, 0.35]]:
		var o := _tac_off_v.rotated(Vector3.UP, k[0]) * float(k[1])
		if not _bad_ground(lp + o):
			_tac_off_v = o
			_wit("spot")
			return


# --- no line of sight ---

func _look_think(leader) -> void:
	_look_t -= 0.3
	_look_hold -= 0.3
	if _look_hold <= 0.0 or tac != "engage":
		_look_shift = Vector3.ZERO
	var seen := not _target.is_empty()
	if seen and _look_t <= 0.0:
		_blind_t = 0.0
		_look_i = 0
		return
	if _look_t > 0.0:
		_look_held += 0.3
		if seen and _sight_ok and _look_held < LOOK_UP_MAX and propellant > FLY_FUEL:
			_look_t = maxf(_look_t, 0.6)  # (it has one from up here: as long as it lasts)
	if seen or tac != "engage" or idle or latched > 0 or noe or not _tac_able() or not _cf_c.is_empty() or _threat_p == Vector3.INF \
			or _t - crest_hold_t < 1.0 or Terrain.interior != null or (melee != null and melee.engaged):
		_blind_t = 0.0
		_look_i = 0
		return
	var to := Vector3(_threat_p.x - pos.x, 0.0, _threat_p.z - pos.z)
	var d := to.length()
	if d > PICK_R or d < 50.0:
		_blind_t = 0.0
		return
	_blind_t += 0.3
	if _blind_t < lerpf(LOOK_WAIT.x, LOOK_WAIT.y, _dza_skill()) or _look_t > 0.0:
		return
	# (one sight line a think, paid for by looking for a target half as often while it's blind: _shoot)
	var at := _threat_p + Vector3(0, 3.0, 0)
	var i := _look_i
	_look_i = (_look_i + 1) % 7
	if i == 0:
		if _sight(pos + Vector3(0, 13.0, 0), at):
			_blind_t = 0.0  # (nothing in the way: it's something else that keeps its guns quiet)
			_look_i = 0
		return
	if i == 1:
		if not _low_ceil and _thrust() > 0.6 and propellant > FLY_FUEL and _sight(pos + Vector3(0, 13.0 + FLY_H, 0), at):
			_look_t = LOOK_UP_S
			_look_held = 0.0
			_look_i = 0
			_wit("look_over")
		return
	if order_push >= 0.0:
		_look_i = 0
		return  # (told to hold: it keeps its place)
	var f := to / d
	var s := Vector3(-f.z, 0.0, f.x) * (1.0 if slot % 2 == 0 else -1.0)
	var step: Vector3 = [s * 50.0, -s * 50.0, f * 45.0, s * 100.0, -s * 100.0][i - 2]
	var q := pos + step
	if f.dot(step) > d - 80.0 or Vector2(q.x - leader.pos.x, q.z - leader.pos.z).length() > LOOK_LEASH:
		return
	q.y = Terrain.surface(q.x, q.z)
	if _sight(q + Vector3(0, 13.0, 0), at) and not _bad_ground(q):
		_look_shift = Vector3(q.x - leader.pos.x, 0.0, q.z - leader.pos.z) - _tac_off_v
		_look_hold = LOOK_SHIFT_S
		_look_i = 0
		_blind_t = 0.0
		_wit("step")


# --- a steep face on foot ---

func _rise_think() -> void:
	_rise_left -= 0.3
	var hv := Vector3(vel.x, 0.0, vel.z)
	var s := hv.length()
	if noe or s < 8.0 or agl > 20.0 or _thrust() <= 0.0 or propellant < RISE_FUEL or latched > 0 or Terrain.interior != null:
		return
	var n := hv / s
	var a := s * 0.5 + 10.0
	var b := s + 14.0
	var h0 := pos.y - agl
	var hb := Terrain.surface(pos.x + n.x * b, pos.z + n.z * b)
	if hb - h0 < RISE_SLOPE * (b - a):
		return  # (no face that steep in there)
	var ha := Terrain.surface(pos.x + n.x * a, pos.z + n.z * a)
	if ha - h0 > RISE_SLOPE * a or hb - ha > RISE_SLOPE * (b - a):
		if _rise_left <= 0.0:
			_wit("rise")
		_rise_y = maxf(ha, hb) + 2.0
		_rise_left = 0.7


## Terrain.deck_ahead, looked at ten times a second: between looks the ground ahead is nearer by the steepest it allows for.
func _deck_look(hv: Vector3, dt: float) -> float:
	if WingHazards.off:
		return Terrain.deck_ahead(pos, hv)
	_deck_age += dt
	if _deck_age >= DECK_EVERY:
		_deck_age = 0.0
		_deck_y = Terrain.deck_ahead(pos, hv)
	return _deck_y + Terrain.STEEP_RATE * _deck_age


# --- which one ---

## Two guns on one small BETA is a waste of one: a Tank- or Warrior-class a mate is on is worth less (not to a green pilot,
## who doesn't look).
const SPREAD := 45.0
const SPREAD_HD := 0.45
const MATES_EVERY := 6  # ticks between looks at what the rest of the wing is on, one look for all of them
static var _mates_at := -1000
static var _mates_on := PackedInt32Array()  # the Tank- and Warrior-class (store ids) they're shooting at
static var _mates_hurt: Array = []  # the ones down or with BETA on them (_pick_native: shot off them first)


static func _mates_look() -> void:
	var f := Engine.get_physics_frames()
	if f - _mates_at < MATES_EVERY and f >= _mates_at:
		return
	_mates_at = f
	_mates_on.clear()
	_mates_hurt.clear()
	for w in Game.wing:
		if not (w is Wingman) or not w.alive or w.phase != "mech":
			continue
		if w.downed or int(w.latched) > 0:
			_mates_hurt.append(w)
		var t: Dictionary = w._target
		if t.is_empty():
			continue
		var id := Wingman._bid(t)
		if id >= 0 and Swarm.bkind_or(t, "") in ["tank", "warrior"] and Swarm.balive_or(t, false):
			_mates_on.append(id)


func _spread_fire(ids: PackedInt32Array, scores: PackedFloat32Array, own: int) -> void:
	if WingHazards.off or _dza_skill() < SPREAD_HD:
		return
	for id in _mates_on:
		if id != own:
			var i := ids.find(id)
			if i >= 0:
				scores[i] -= SPREAD
