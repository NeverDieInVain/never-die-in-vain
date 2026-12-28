class_name FleetDamage
extends Node3D
## THE FLEET UNDER FIRE (the Developer 2026-11-03: "is there a good naval presence ... battleships firing periodically
## etc. Heavy laser class firing back at the ships etc"): the fleet offshore (scripts/zone_fleet.gd) is in the war, not
## a painting. Owned by ZoneFleet (its "damage" block); every ship is in `ships` in the fleet's build order (the same
## on every machine).
##   * THE LASER-CLASS: every LASE_EVERY s one of the fleet's ships is a target: a point on her superstructure goes
##     to LaserNet.intercept, the game's own rule (the nearest charged Laser-class with a clear line over the terrain
##     burns it and must recharge: a beam at a ship is one fewer at the flight for RECHARGE s). Out of every real
##     Laser-class's reach (the far ships down the coast) the beam is the front's cosmetic one, from the "far_lasers".
##     A hit: the flash, a fire on her (FIRES_MAX at most a ship), the smoke column standing over it.
##   * CRIPPLED: a ship that has taken CRIPPLE_AT hits, or a Heavy Laser-class's first, is gutted: the blast, fires
##     along her, her guns silent (a battleship's bombardment stops), a list LIST_DEG and down by the head over a
##     minute. At most one crippling every CRIPPLE_GAP s from the lasers (the Heavy Laser-class's don't wait).
##   * SUNK: the Heavy Laser-class's last hit (HeavyLaser.ship_hits, the mission's "heavy_ship"): she rolls over and
##     goes under in SINK_T s, her smoke and steam staying a while.
##   * PROTECTED ("protect": the ship indices): our carrier takes scars (the fires) but is never crippled, never in
##     the Heavy Laser-class's choice (the flight lands on her: THE DECK START and the deck landing).
## THE HEAVY LASER-CLASS's SHIPS: this is HeavyLaser.ship_src (hl_ships ... hl_sink, scripts/heavy_laser.gd) while a
## fleet has ships to lose.
## The host decides (the lasers', the Heavy Laser-class's); each event goes to the rest as Net fx "flt"
## (a: (ship, code, n), b: the point on her, her frame), applied the same way there. CP's words: the first hit on
## the fleet, the first ship crippled, the Heavy Laser-class charging on a ship (each once), a ship sunk.
## Perf: nothing per frame but the hurt ships' few fires (a smoke puff and a flicker each FIRE_PUFF / FIRE_FLICK s
## into DefenceFx's GPU-animated rings) and the crippled ships' slow roll.
## Tests: --fleetlog prints every event; --fleet-lase=<s> the first hit that soon (default LASE_FIRST).

const LASE_FIRST := 35.0
const LASE_EVERY := Vector2(12.0, 24.0)
const FIRES_MAX := 4
const PROTECT_FIRES := 2  # (our carrier: a couple of scars, never a pyre: the flight lands on her)
const CRIPPLE_AT := 5
const CRIPPLE_GAP := 150.0
const CRIPPLE_FIRST := 200.0  # (s of mission: not while the flight is still on the water)
const LIST_DEG := Vector2(8.0, 14.0)
const SETTLE := Vector2(3.0, 6.0)  # m down by the head
const SINK_T := 75.0
const FIRE_PUFF := 0.3
const FIRE_FLICK := 0.14
const SMOKE_RISE := 5.5  # m/s: her smoke climbs into a column a few hundred metres tall (read from the strand, 3-5 km off)
## Her size for picking a point on her (half beam, superstructure height, half length), by kind.
const SHAPE := {"carrier": Vector3(36, 24, 170), "battleship": Vector3(13, 22, 110), "escort": Vector3(6, 14, 58)}
const CODE_SCAR := 1
const CODE_CRIPPLE := 2
const CODE_SINK := 3
const CODE_CHARGE := 4

var fleet  # ZoneFleet
var story  # Story (its radio queue, the HUD)
var fx
var ships: Array = []  # {node, kind, protect, hits, hl, state ("ok" | "crippled" | "sinking" | "sunk"), fires: [local], base: Transform3D, k, list, settle, t, puff, flick}
var far_lasers: Array = []  # [Vector3] the cosmetic beams' origins for the ships out of every Laser-class's reach
var on := true
var _next := LASE_FIRST
var _last_cripple := -INF
var _clock := 0.0
var _rng := RandomNumberGenerator.new()
var _said := {}
var _log := "--fleetlog" in OS.get_cmdline_user_args()


func setup(p_fleet, cfg: Dictionary) -> void:
	fleet = p_fleet
	_rng.seed = int(cfg.get("seed", 77))
	for q in cfg.get("far_lasers", []):
		far_lasers.append(Vector3(float(q[0]), 0.0, float(q[1])))
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--fleet-lase="):
			_next = float(a.substr(13))
	fx = preload("res://scripts/defence_fx.gd").new()
	fx.flash_fog_free = true  # (a ship burning 6 km out reads through the haze)
	add_child(fx)
	fx._smoke_mat.set_shader_parameter("rise", SMOKE_RISE)
	if not ships.is_empty():
		HeavyLaser.ship_src = self


func add_ship(node: Node3D, kind: String, protect: bool) -> void:
	ships.append({"node": node, "kind": kind, "protect": protect, "hits": 0, "hl": 0, "state": "ok", "fires": [],
		"base": node.transform, "k": 0.0, "list": 0.0, "settle": 0.0, "t": 0.0, "puff": 0.0, "flick": 0.0})


func _exit_tree() -> void:
	if HeavyLaser.ship_src == self:
		HeavyLaser.ship_src = null


## (--cpuprof / --hitchlog / the benchmark: its own section, summed over every one of them)
func _process(dt: float) -> void:
	var h0 := Hitch.t()
	_process_body(dt)
	Hitch.lap("fleet_damage", h0)


func _process_body(dt: float) -> void:
	_clock += dt
	if on and authority() and _clock >= _next:
		_next = _clock + _rng.randf_range(LASE_EVERY.x, LASE_EVERY.y)
		_lase_one()
	for sh: Dictionary in ships:
		if sh["state"] != "ok" or not (sh["fires"] as Array).is_empty():
			_ship_step(sh, dt)


static func authority() -> bool:
	return not Net.online() or Net.is_host()


# --- the host's choices ----------------------------------------------------------------------------------------------

## One ship as the Laser-class's target: a real Laser-class's beam if one can see her, else (out of every one's reach)
## the front's cosmetic beam, now and then.
func _lase_one() -> void:
	if not LaserNet.SHIPS:
		return  # (a mod's laser.fire.targets.ships 0)
	var cand: Array = []
	for i in ships.size():
		var sh: Dictionary = ships[i]
		if sh["state"] in ["sinking", "sunk"]:
			continue
		if sh["protect"] and (sh["fires"] as Array).size() >= PROTECT_FIRES:
			continue
		if sh["protect"] and story != null and is_instance_valid(story) and story.carrier != null and story.carrier.busy():
			continue  # (our carrier, the flight still aboard: never lased while you wait, the Developer 2026-11-04: "our ship got lasered whilst we are still holding")
		cand.append(i)
	if cand.is_empty():
		return
	var i: int = cand[_rng.randi() % cand.size()]
	var p := _point_on(i)
	var w := _world(i, p)
	if Game.lasers != null and Game.lasers.intercept(w):
		_event(i, CODE_SCAR, p)
		return
	# (out of reach: the far ships, the cosmetic front's beams; a near one no Laser-class could see goes unhit)
	if far_lasers.is_empty() or Game.lasers == null:
		return
	var best := Vector3.INF
	for q: Vector3 in far_lasers:
		if best == Vector3.INF or q.distance_to(w) < best.distance_to(w):
			best = q
	if Vector2(best.x - w.x, best.z - w.z).length() > 16000.0:
		return
	var eye := Vector3(best.x, Terrain.height(best.x, best.z) + LaserNet.EYE, best.z)
	Game.lasers.beam(eye, w, null, false)
	Net.send_fx("beam", eye, w)
	_event(i, CODE_SCAR, p)


func _point_on(i: int) -> Vector3:
	var s: Vector3 = SHAPE.get(String(ships[i]["kind"]), SHAPE["escort"])
	return Vector3(_rng.randf_range(-s.x, s.x) * 0.6, s.y * _rng.randf_range(0.45, 1.0), _rng.randf_range(-s.z, s.z) * 0.8)


func _world(i: int, local: Vector3) -> Vector3:
	return (ships[i]["node"] as Node3D).transform * local


## The host's event: applied here, sent to the rest.
func _event(i: int, code: int, local: Vector3, n := 0) -> void:
	apply(i, code, local, n)
	if Net.online():
		Net.send_fx("flt", Vector3(i, code, n), local)


## Net fx "flt" (main.gd): the host's event on this machine.
static func on_fx(a: Vector3, b: Vector3) -> void:
	var f = ZoneFleet.current
	if f == null or not is_instance_valid(f) or f.damage == null:
		return
	f.damage.apply(int(a.x), int(a.y), b, int(a.z))


# --- what happens to a ship (every machine) -----------------------------------------------------------------------------

func apply(i: int, code: int, local: Vector3, _n := 0) -> void:
	if i < 0 or i >= ships.size():
		return
	var sh: Dictionary = ships[i]
	var w := _world(i, local)
	match code:
		CODE_SCAR:
			sh["hits"] = int(sh["hits"]) + 1
			_hit_fx(w, 1.0)
			if (sh["fires"] as Array).size() < FIRES_MAX:
				(sh["fires"] as Array).append(local)
			_say_once("lased", "st_hl_cp_fleet_lased")
			if authority() and not sh["protect"] and sh["state"] == "ok" and int(sh["hits"]) >= CRIPPLE_AT \
					and _clock >= CRIPPLE_FIRST and _clock - _last_cripple >= CRIPPLE_GAP:
				_event(i, CODE_CRIPPLE, _point_on(i))
		CODE_CRIPPLE:
			if sh["state"] != "ok":
				return
			_last_cripple = _clock
			_cripple(sh, w)
			_say_once("crippled", "st_hl_cp_fleet_crippled")
			_toast("%s HIT - SHE'S BURNING" % _name(sh))
		CODE_SINK:
			if sh["state"] in ["sinking", "sunk"]:
				return
			if sh["state"] == "ok":
				_cripple(sh, w)
			sh["state"] = "sinking"
			sh["t"] = 0.0
			_hit_fx(w, 2.4)
			_say_once("sunk", "st_hl_cp_fleet_sunk", true)  # (once: the Heavy Laser-class sank five in one run and CP said it five times, the 2026-11-04 audio audit)
			_toast("%s IS GOING DOWN" % _name(sh))
		CODE_CHARGE:
			# (CP's call is StrainWatch's, on its first charge: st_hl_cp_hl_fleet with this fleet)
			_toast("HEAVY LASER-CLASS CHARGING ON THE %s - HIT IT!" % _name(sh))
	if _log:
		LogBatch.out("FLEET %.1f ship %d (%s) %s, %d hits, %d fires, %s" % [_clock, i, sh["kind"], ["", "lased", "crippled", "sinking", "hl charging"][code], int(sh["hits"]), (sh["fires"] as Array).size(), sh["state"]])


func _cripple(sh: Dictionary, w: Vector3) -> void:
	sh["state"] = "crippled"
	sh["t"] = 0.0
	sh["list"] = deg_to_rad(_rng.randf_range(LIST_DEG.x, LIST_DEG.y)) * (1.0 if _rng.randf() < 0.5 else -1.0)
	sh["settle"] = _rng.randf_range(SETTLE.x, SETTLE.y)
	var s: Vector3 = SHAPE.get(String(sh["kind"]), SHAPE["escort"])
	var fires: Array = sh["fires"]
	for k in 3:
		if fires.size() >= FIRES_MAX + 3:
			break
		fires.append(Vector3(_rng.randf_range(-s.x, s.x) * 0.5, s.y * _rng.randf_range(0.3, 0.8), _rng.randf_range(-s.z, s.z) * 0.7))
	_hit_fx(w, 2.0)
	# (the magazine or the boilers going: a second, bigger blast a moment after)
	fx.explosion(w + Vector3(0, -4, 0), 70.0, 0.6)
	fx.flash(w, 30.0, 140.0, 1.1, Color(1.0, 0.6, 0.25, 1.0), 0.6)
	var node: Node3D = sh["node"]
	if node is Battleship:
		(node as Battleship).silenced = true
	if Game.boom:
		Game.boom.play_explosion("selfdestruct", w)


func _hit_fx(w: Vector3, k: float) -> void:
	fx.flash(w, 6.0 * k, 46.0 * k, 0.35, Color(1.0, 0.85, 0.6, 1.0))
	fx.flash(w, 10.0 * k, 64.0 * k, 0.8, Color(1.0, 0.42, 0.14, 0.9), 0.05)
	fx.smoke(w, 12.0 * k, 60.0 * k, 9.0, Color(0.18, 0.17, 0.16, 0.8), 0.1)
	for n in int(6 * k):
		var a := Vector3(_rng.randf_range(-1, 1), _rng.randf_range(0.1, 1.0), _rng.randf_range(-1, 1)).normalized()
		fx.arc(w, a * _rng.randf_range(30.0, 80.0), 9.8, _rng.randf_range(1.5, 3.0), 6.0, Color(1.0, 0.6, 0.25, 1.0))
	if Game.boom:
		Game.boom.play_explosion("distant", w)


## A hurt ship: her fires (a smoke puff and a flicker now and then), her list and settling, her going under.
func _ship_step(sh: Dictionary, dt: float) -> void:
	var node: Node3D = sh["node"]
	if sh["state"] == "sunk":
		return
	sh["t"] = float(sh["t"]) + dt
	var t: float = sh["t"]
	if sh["state"] == "crippled":
		sh["k"] = minf(t / 60.0, 1.0)
		var e := 1.0 - pow(1.0 - float(sh["k"]), 2.0)
		node.transform = _posed(sh, e * float(sh["list"]), e * float(sh["settle"]), e * 0.02)
	elif sh["state"] == "sinking":
		var u := clampf(t / SINK_T, 0.0, 1.0)
		var e := u * u
		var roll := lerpf(float(sh["list"]), signf(float(sh["list"])) * deg_to_rad(70.0), e)
		node.transform = _posed(sh, roll, float(sh["settle"]) + e * 60.0, 0.02 + e * 0.12)
		if u >= 1.0:
			sh["state"] = "sunk"
			node.visible = false
			(sh["fires"] as Array).clear()
			return
	var fires: Array = sh["fires"]
	if fires.is_empty():
		return
	var under := 0.0 if sh["state"] != "sinking" else clampf(float(sh["t"]) / SINK_T, 0.0, 1.0)
	sh["puff"] = float(sh["puff"]) - dt
	if float(sh["puff"]) <= 0.0:
		sh["puff"] = FIRE_PUFF * _rng.randf_range(0.7, 1.3)
		var f: Vector3 = fires[_rng.randi() % fires.size()]
		var w := node.transform * f
		var dark := Color(0.1, 0.095, 0.09, 0.85) if under < 0.7 else Color(0.8, 0.82, 0.84, 0.6)  # (going under: steam)
		fx.smoke(w + Vector3(0, 8, 0), 18.0, 150.0, 34.0, dark)
	sh["flick"] = float(sh["flick"]) - dt
	if float(sh["flick"]) <= 0.0 and under < 0.8:
		sh["flick"] = FIRE_FLICK * _rng.randf_range(0.6, 1.4)
		var f: Vector3 = fires[_rng.randi() % fires.size()]
		fx.flash(node.transform * f + Vector3(0, 3, 0), 10.0, 28.0, 0.45, Color(1.0, 0.45, 0.12, 0.9))


## Her transform rolled `roll` about her keel, down `down` m, bow down `pitch` rad.
func _posed(sh: Dictionary, roll: float, down: float, pitch: float) -> Transform3D:
	var b: Transform3D = sh["base"]
	var r := Basis(Vector3.BACK, roll) * Basis(Vector3.RIGHT, -pitch)
	return Transform3D(b.basis * r, b.origin - Vector3(0, down, 0))


func _name(sh: Dictionary) -> String:
	match String(sh["kind"]):
		"carrier":
			return "CARRIER"
		"battleship":
			return "BATTLESHIP"
	return "DESTROYER"


# --- the words -----------------------------------------------------------------------------------------------------

## (the fleet's damage reports off the main radio but the first ship lost: the Developer 2026-11-04, "CP needs to SHUT
## THE FUCK UP ... every little detail or notification gets an entire radio bark")
const QUIET_KEYS := ["sunk"]


func _say_once(key: String, id: String, urgent := false) -> void:
	if _said.has(key) or not key in QUIET_KEYS:
		return
	if story != null and is_instance_valid(story) and story.carrier != null and story.carrier.busy():
		return  # (still on the deck, THE WAIT ON THE PADS: the deck's own lines; CP's call comes with a later hit, after the launch's)
	_said[key] = true
	_say(id, urgent)


func _say(id: String, urgent := false) -> void:
	if story == null or not is_instance_valid(story) or not story.radio.EVENTS.has(id):
		return
	if urgent:
		story._say(id, true)
	else:
		story._queue_line(id, 0.0, false)


func _toast(t: String) -> void:
	if story != null and is_instance_valid(story) and story.m != null and story.m.hud != null:
		story.m.hud.toast(t, 4.0)


# --- THE HEAVY LASER-CLASS's ships (HeavyLaser.ship_src) ----------------------------------------------------------------

## [ship index, a point on her, weight] the ones it could go for: not sunk, not going under, not our carrier; the
## battleships first (the guns it wants silent), then the rest.
func hl_ships() -> Array:
	var out: Array = []
	for i in ships.size():
		var sh: Dictionary = ships[i]
		if sh["protect"] or sh["state"] in ["sinking", "sunk"]:
			continue
		out.append([i, hl_ship_pos(i), 2 if sh["kind"] == "battleship" else 1])
	out.sort_custom(func(a, b): return int(a[2]) > int(b[2]))
	return out


func hl_ship_ok(i: int) -> bool:
	return i >= 0 and i < ships.size() and not ships[i]["protect"] and not ships[i]["state"] in ["sinking", "sunk"]


func hl_ship_pos(i: int) -> Vector3:
	if i < 0 or i >= ships.size():
		return Vector3.ZERO
	var s: Vector3 = SHAPE.get(String(ships[i]["kind"]), SHAPE["escort"])
	return _world(i, Vector3(0, s.y * 0.7, 0))


func hl_charging(i: int) -> void:
	_event(i, CODE_CHARGE, Vector3.ZERO)


func hl_spoiled(_i: int) -> void:
	_toast("HEAVY LASER-CLASS SHOT DISRUPTED")


## Its hit: `need` of them sink her; before that, the first guts her.
func hl_hit(i: int, need: int) -> void:
	if not authority() or i < 0 or i >= ships.size():
		return
	var sh: Dictionary = ships[i]
	sh["hl"] = int(sh["hl"]) + 1
	if int(sh["hl"]) >= need:
		hl_sink(i)
	elif sh["state"] == "ok":
		_event(i, CODE_CRIPPLE, Vector3(0, SHAPE.get(String(sh["kind"]), SHAPE["escort"]).y * 0.7, 0))
	else:
		_event(i, CODE_SCAR, _point_on(i))


func hl_sink(i: int) -> void:
	if not authority():
		return
	_event(i, CODE_SINK, Vector3(0, SHAPE.get(String(ships[i]["kind"]), SHAPE["escort"]).y * 0.5, 0))
