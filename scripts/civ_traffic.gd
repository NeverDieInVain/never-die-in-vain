class_name CivTraffic
extends RefCounted
## THE FLEEING CARS (REFUGEE (NEW), the Developer 2026-11-02: "maybe civilian cars beetling off out of the town in panic
## (but likely doomed)"). One shared behaviour for any evacuation whose config has a "traffic" block (Evac owns it):
##   {"route": [[x, z], ...] (the road out, from the car park), "cap": n (cars in all), "kinds": [allies types] (the cars
##    picked from; default KINDS: THE SEAWALL's brings Quaternius' too), "roadblock": "<group>" (BETA
##    sitting on the road from the start: the reason the roads are "cut"), "wake_r": m}.
## Every car is parked in the town's car park from the start, the same on every machine (Allies.spawn_group, as the
## old convoys were). burst(n) sends the next n off down the road in a column, nose to tail (Allies.drive: the host's
## call; the clients see them move in the vehicles' state stream). They drive flat out for the road's end; most run
## into the roadblock, which wakes as the first car gets within wake_r of it, and are eaten there (hunted only within
## "prey_r" of the roadblock: Unit.prey_at; as plain prey a car drew a passing wave off down the road, stranding it). A car that reaches the road's end got out (Allies.retire). Not in the evacuation's
## ledger: the people in them never came to the quay. Logged: CIVCARS lines.
## Cues: [t, "civ_cars", n] (Evac.cue); a lull's end sends a few (EvacPressure._lull_end).
const KINDS := ["civ_sedan_w", "civ_sedan_n", "civ_sedan_r", "civ_kei_w", "civ_kei_y", "civ_van_w", "civ_van_b"]
const GAP := 16.0  # m between parked cars, and nose to tail on the road
const TICK := 0.5

var ev  # Evac
var route := PackedVector3Array()
var parked: Array = []  # Allies units still in the car park
var out: Array = []  # sent down the road
var escaped := 0
var killed := 0
var _rb := ""
var _rb_at := Vector3.INF
var _rb_woken := false
var _wake_r := 450.0
var _t := 0.0


func setup(p_ev, tr: Dictionary) -> void:
	ev = p_ev
	for q in tr.get("route", []):
		route.append(ev._g(Vector2(float(q[0]), float(q[1]))))
	if route.size() < 2 or Game.allies == null:
		return
	_rb = String(tr.get("roadblock", ""))
	_wake_r = float(tr.get("wake_r", 450.0))
	if tr.has("roadblock_at"):
		_rb_at = ev._g(Vector2(float(tr["roadblock_at"][0]), float(tr["roadblock_at"][1])))
	var rng := RandomNumberGenerator.new()
	rng.seed = 4411
	var dir := (route[1] - route[0]).normalized()
	var side := Vector3(-dir.z, 0.0, dir.x)
	var face := rad_to_deg(atan2(dir.x, -dir.z))
	var n := int(tr.get("cap", 16))
	var kinds: Array = tr.get("kinds", KINDS)
	for i in n:
		# (the car park: two rows back from the road's start, behind the first)
		var at: Vector3 = route[0] - dir * (12.0 + float(i / 2) * GAP) + side * (4.0 if i % 2 == 0 else -4.0)
		var gi: int = Game.allies.spawn_group({"type": kinds[rng.randi() % kinds.size()], "count": 1, "at": [at.x, at.z], "face": face,
			"name": "civcar_%d" % i, "orders": "hold"})
		if gi >= 0 and not (Game.allies.groups[gi]["units"] as Array).is_empty():
			var u = Game.allies.groups[gi]["units"][0]
			if _rb_at != Vector3.INF:
				u.prey_at = _rb_at  # (hunted only at the cut road: a car never drags a wave off the town)
				u.prey_r = float(tr.get("prey_r", 700.0))
			parked.append(u)
	if ev._log:
		LogBatch.out("CIVCARS setup: %d cars parked, the road out %d pts (%.0f m), roadblock %s" % [parked.size(), route.size(), _len(), _rb if _rb != "" else "none"])


## The next n cars off down the road, nose to tail (the host's).
func burst(n: int) -> void:
	if not ev.authority:
		return
	var lead = null
	var sent := 0
	while sent < n and not parked.is_empty():
		var u = parked.pop_front()
		if not u.alive:
			continue
		var pts := PackedVector3Array([u.pos])
		pts.append_array(route)
		Game.allies.drive(u, pts, lead, GAP, 0.0)
		lead = u
		out.append(u)
		sent += 1
	if ev._log and sent > 0:
		LogBatch.out("CIVCARS %.1f burst: %d cars off down the road (%d left parked)" % [ev.m.mission_t, sent, parked.size()])


func tick(dt: float) -> void:
	_t += dt
	if _t < TICK or not ev.authority:
		return
	_t = 0.0
	var end: Vector3 = route[route.size() - 1] if route.size() > 0 else Vector3.INF
	for u in out.duplicate():
		if not u.alive:
			out.erase(u)
			killed += 1
			if ev._log:
				LogBatch.out("CIVCARS %.1f a car destroyed at (%.0f, %.0f) (%d lost, %d out)" % [ev.m.mission_t, u.pos.x, u.pos.z, killed, escaped])
			continue
		if FlightNav.flat(u.pos, end) < 40.0:
			out.erase(u)
			escaped += 1
			Game.allies.retire(u)
			if ev._log:
				LogBatch.out("CIVCARS %.1f a car got out (%d out, %d lost)" % [ev.m.mission_t, escaped, killed])
			continue
		if not _rb_woken and _rb != "" and _rb_at != Vector3.INF and FlightNav.flat(u.pos, _rb_at) < _wake_r:
			_rb_woken = true
			ev.s._cue([0.0, "wake", _rb])
			if ev._log:
				LogBatch.out("CIVCARS %.1f the roadblock %s wakes: a car %.0f m off it" % [ev.m.mission_t, _rb, FlightNav.flat(u.pos, _rb_at)])


func _len() -> float:
	var d := 0.0
	for i in range(1, route.size()):
		d += route[i].distance_to(route[i - 1])
	return d
