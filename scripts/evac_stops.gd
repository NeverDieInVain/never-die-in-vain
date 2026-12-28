class_name EvacStops
extends RefCounted
## THE SEAWALL's evacuation by bus stop (docs/seawall_civilians.md "Rehaul"; the Developer 2026-12-05: "civilians just path to a
## nearby bus collection point to try and get on a bus. Since they first come from an EVAC shelter, it should limit the amount of
## pathing required"; "one bus = 100 civvies or whatever is realistic"). Evac's cfg "stops" turns it on (Evac.stops).
##
##   STOPS: one per shelter, on the nearest street a bus can reach within STOP_REACH m of its door; two bays along the kerb. The
##     people waiting there are ONE clump of Evac's (state "stop"), drawn as 6-20 figures each standing for a share of the queue
##     (figs_for), a registered target like every crowd: a BETA blow kills people off the queue and drops a figure where it stood
##     (corpses stay; the queue closes up again, a figure every REFILL_S); BETA within SCATTER_R and part of the queue bolts back
##     toward the shelter's door (a straight run, Evac._run_from) and comes back once it's clear.
##   SHELTERS: from "evac_start" the people below come up a door at a time (round the doors, none while BETA are at one), a clump of
##     40-120 walking the few tens of metres to its stop in a straight line: no search at all, nothing per person.
##   BUSES: BUSES_PER_STOP a stop (Allies "bus", BUS_CAP aboard, crush-loaded): BAYS of them at its bays from the start, the rest
##     staged on the expressway outside the gate, sent in to whichever stop has a queue and a bay free. Each stop's route is worked
##     out once at setup (stop -> its streets -> the EXPRESSWAY gate -> the drop-off DROP_D m down it) and driven both ways: load
##     (LOAD_RATE a second), go when full or the queue's empty, unload at the drop-off (OUT), come back for more. A bus lost kills
##     everyone aboard (Evac._on_unit_destroyed); still aboard at the end counts as saved (Evac.debrief).
## Every machine builds the stops and spawns the buses in the same order (the Allies state stream moves them); the host runs it,
## clients get the queues in Evac's state ("sp") and the stops' clumps with the rest.

const STOP_REACH := 80.0  # m from a shelter's door its stop may be
const BAYS := 2
const BUSES_PER_STOP := 4
const MAX_SPARE := 12  # (cfg "spare_buses": _spawn_buses)
const BUS_CAP := 90  # (a Japanese city bus crush-loaded; 100 at a squeeze)
const LOAD_RATE := 2.5  # people a second up one bus's doors (a full bus ~36 s)
const LOAD_MIN := 10.0  # s at the bay before it goes part-full with nobody left in the queue
const PANIC_GO := 20  # aboard at least this many and BETA at the bay: it goes
const DROP_D := 2600.0  # m down the expressway from the gate: the army's checkpoint
## (tests: --evac-stops-drop=<m>: the drop-off that far out of the gate instead, for the round trips in a short run; not cached)
static var drop_arg := _arg_f("--evac-stops-drop=", -1.0)
const DROP_WAIT := 8.0  # s unloading there
const BUS_TOP := 15.0  # m/s (54 km/h, a loaded bus in a town)
const BAY_GAP := 16.0  # m between the bays
const STOP_R := 14.0  # the queue's proxy radius
const SCATTER_R := 60.0  # m: BETA this near a queue and part of it bolts
const SCATTER_SHARE := 0.3
const SCATTER_CD := 8.0
const DOOR_BLOCK_R := 70.0  # m: BETA this near a shelter's door and nobody comes up it
const REFILL_S := 1.2  # s a figure takes to step up into a gap (a queue of 200 or fewer)
const REFILL_MIN := 0.25
const DISPATCH_GAP := 3.0  # s between buses sent in from the staging line
const CHECK_EVERY := 0.5
const WALK_FLEE_R := 45.0  # m: BETA this near a clump on its way to its stop and it runs (Evac._crowd_check; 150 for the town's crowds)
const RUN_D := 30.0  # m a clump dashes from BETA at its stop (straight: no search; crowds don't collide with the houses)
const HOLD_MAX := 15.0  # s a clump that ran from its stop waits for it to clear before it goes back anyway

var ev  # Evac
var stops: Array = []  # {i, kerb, spot, door, bays: [Vector3], out: PackedVector3Array, back: PackedVector3Array, queue, c, scatter_cd, panic, refill_t, hot_t, said_t, cam}
var buses: Array = []  # {id, u, stop, bay, state: stage|in|load|out|drop|back|spare|lost, aboard, t, acc, trips, route}
var drop_pt := Vector3.ZERO
var trips := 0  # bus-loads unloaded at the drop-off
var lost_buses := 0
var _rel_acc := 0.0
var _rel_rate := 0.0
var _rel_next := 60
var _rel_i := 0
var _chk_t := 0.0
var _dispatch_t := 0.0
var _rng := RandomNumberGenerator.new()
var _log := true


## The stops, their routes and the buses (every machine, the same). doors: the shelters' doors (Evac._shelter_pts).
## cached: the stops' places and routes from a load before ({} none: worked out here on the driving grid).
func build(p_ev, doors: Array, cached: Dictionary) -> Dictionary:
	ev = p_ev
	_rng.seed = hash([ev.town_name, "stops"])
	var t0 := Time.get_ticks_msec()
	var data := cached if drop_arg < 0.0 else {}
	if data.is_empty():
		data = _plan(doors)
	drop_pt = ev._v3(data["drop"])
	for i in (data["stops"] as Array).size():
		var sd: Dictionary = data["stops"][i]
		var out := PackedVector3Array()
		for q in sd["out"]:
			out.append(ev._v3([q.x, q.y]))
		var back := out.duplicate()
		back.reverse()
		var bays: Array = []
		for q in sd["bays"]:
			bays.append(ev._v3([q.x, q.y]))
		var spot: Vector3 = ev._v3([sd["spot"].x, sd["spot"].y])
		var st := {"i": i, "kerb": bays[0], "spot": spot, "door": ev._v3([sd["door"].x, sd["door"].y]), "bays": bays, "out": out, "back": back,
			"queue": 0, "scatter_cd": 0.0, "panic": false, "refill_t": 0.0, "hot_t": -100.0, "said_t": -100.0, "cam": false}
		var c: Dictionary = ev._new_clump(spot, 0, "stop", [], 0.0)
		c["stop_i"] = i
		if ev.authority and Game.allies != null:
			var p := Evac.Crowd.new()  # (registered now: a clump made with nobody in it isn't)
			p.ev = ev
			p.c = c
			p.pos = spot
			p.sim_pos = spot
			p.radius = STOP_R
			p.alive = false  # (nobody waiting: nothing to hunt)
			Game.allies.register(p)
			c["proxy"] = p
		st["c"] = c
		stops.append(st)
	_spawn_buses(data.get("stage", []))
	if _log:
		LogBatch.out("EVAC STOPS %d stops, %d buses (%d aboard each), drop-off (%.0f, %.0f); %s in %d ms%s" % [stops.size(), buses.size(), BUS_CAP, drop_pt.x, drop_pt.z,
			", ".join(stops.map(func(st): return "stop %d (%.0f, %.0f) %.0f m from its door, route %.0f m" % [int(st["i"]) + 1, st["kerb"].x, st["kerb"].z,
				Vector2(st["kerb"].x - st["door"].x, st["kerb"].z - st["door"].z).length(), Evac._pl_len(st["out"])])),
			Time.get_ticks_msec() - t0, " (cached)" if not cached.is_empty() else ""])
	return data


## Where the stops go and the way each drives out (xz Vector2s, for the build cache). Needs the driving grid (ev.paths.drive).
func _plan(doors: Array) -> Dictionary:
	var paths: EvacPaths = ev.paths
	var lot := Vector2(ev.lot.x, ev.lot.z)
	var main: PackedVector2Array = ev.layout["routes"]["main"]
	# (the expressway from the gate to the drop-off: the main road out, cut DROP_D m down it)
	var road := PackedVector2Array([main[0]])
	var dd := 0.0
	for k in range(1, main.size()):
		var seg := main[k - 1].distance_to(main[k])
		var drop_d := DROP_D if drop_arg < 0.0 else drop_arg
		if dd + seg >= drop_d:
			road.append(main[k - 1].lerp(main[k], (drop_d - dd) / maxf(seg, 0.01)))
			dd = drop_d
			break
		dd += seg
		road.append(main[k])
	var out := {"drop": road[road.size() - 1], "stops": [], "stage": []}
	for d in doors:
		var door := Vector2((d as Vector3).x, (d as Vector3).z)
		var kerb := _kerb(paths, door)
		var way := paths.route(PackedVector2Array([kerb, lot]))
		way.append_array(road.slice(1))
		var b1: Vector2 = EvacPaths.along(way, BAY_GAP)[0]
		var spot := kerb + (door - kerb).normalized() * minf(7.0, kerb.distance_to(door) * 0.5) if kerb.distance_to(door) > 1.0 else kerb
		if paths.blocked(spot, false):
			spot = paths.snap(spot, false, 20.0)
		(out["stops"] as Array).append({"door": door, "spot": spot, "bays": [kerb, b1], "out": way})
	# The staging line: the old convoy queue's spots on the expressway outside the gate (EvacPaths.plan), the nearest the gate first.
	var q: Array = ev.layout.get("queue", [])
	for i in range(q.size() - 1, -1, -1):
		for spot in q[i]:
			(out["stage"] as Array).append(spot)
	return out


## The street a bus pulls up at for a shelter's door: the nearest street cell a bus fits within STOP_REACH m, else the nearest
## ground it can drive at all.
func _kerb(paths: EvacPaths, door: Vector2) -> Vector2:
	var best := Vector2.INF
	var bd := INF
	var r := 6.0
	while r <= STOP_REACH:
		for k in 16:
			var a := TAU * k / 16.0
			var q := door + Vector2(cos(a), sin(a)) * r
			if paths.on_road(q) and not paths.blocked(q, true) and paths.clearance(q, true) >= EvacPaths.DRIVE_CLEAR + 0.5:
				var dq := q.distance_to(door)
				if dq < bd:
					bd = dq
					best = q
		if best != Vector2.INF:
			return best
		r += 6.0
	return paths.snap(door, true, STOP_REACH)


## Every machine: BAYS a stop at its bays, the rest on the staging line (the same Allies vehicles in the same order everywhere).
func _spawn_buses(stage: Array) -> void:
	if Game.allies == null:
		return
	var hk := float((ev.cfg.get("knobs", {}) as Dictionary).get("bus_hp", 1.0))
	var si := 0
	for st in stops:
		for b in BUSES_PER_STOP:
			var at: Vector3
			var dv: Vector2
			if b < BAYS:
				at = st["bays"][b]
				var nx: Vector3 = (st["out"] as PackedVector3Array)[mini(3, (st["out"] as PackedVector3Array).size() - 1)]
				dv = Vector2(nx.x - at.x, nx.z - at.z).normalized()
			elif si < stage.size():
				var sp: Array = stage[si]
				si += 1
				at = ev._v3([(sp[0] as Vector2).x, (sp[0] as Vector2).y])
				dv = -(sp[1] as Vector2)  # (facing back up the road, into the town)
			else:
				at = ev.lot + Vector3(float(si % 6) * 10.0, 0.0, float(si / 6) * 14.0)
				si += 1
				dv = Vector2(0, -1)
			var face := rad_to_deg(atan2(-dv.x, -dv.y))
			var id := buses.size() + 1
			var gi: int = Game.allies.spawn_group({"type": "bus", "count": 1, "at": [at.x, at.z], "face": face, "name": "evac_s%d_%d" % [int(st["i"]) + 1, b], "orders": "hold"})
			if gi < 0:
				continue
			var u = Game.allies.groups[gi]["units"][0]
			u.hp *= hk
			u.hp_max *= hk
			u.top = 0.0  # (Allies doesn't drive it: _move does)
			buses.append({"id": id, "u": u, "stop": int(st["i"]), "bay": b if b < BAYS else -1, "state": "load" if b < BAYS else "stage", "aboard": 0, "t": 0.0,
				"acc": 0.0, "trips": 0, "route": PackedVector3Array(), "wi": 0, "acc_t": 0.0})
	# SPARE BUSES (cfg "spare_buses", GAME OPERATIONS' EVACUATION: UNTIL EVERYONE IS OUT, list item 44): more on the staging line,
	# sent in as any stop wants one, so the buses the BETA burn are made up. Here with the rest, on every machine in the same
	# order (no bus is ever spawned mid-mission: the Allies' groups must match on every machine).
	for k in clampi(int(ev.cfg.get("spare_buses", 0)), 0, MAX_SPARE):
		var at: Vector3
		var dv := Vector2(0, -1)
		if si < stage.size():
			var sp: Array = stage[si]
			at = ev._v3([(sp[0] as Vector2).x, (sp[0] as Vector2).y])
			dv = -(sp[1] as Vector2)
		else:
			at = ev.lot + Vector3(float(si % 6) * 10.0, 0.0, float(si / 6) * 14.0)
		si += 1
		var gi: int = Game.allies.spawn_group({"type": "bus", "count": 1, "at": [at.x, at.z], "face": rad_to_deg(atan2(-dv.x, -dv.y)), "name": "evac_x%d" % (k + 1), "orders": "hold"})
		if gi < 0:
			continue
		var u = Game.allies.groups[gi]["units"][0]
		u.hp *= hk
		u.hp_max *= hk
		u.top = 0.0
		buses.append({"id": buses.size() + 1, "u": u, "stop": 0, "bay": -1, "state": "stage", "aboard": 0, "t": 0.0,
			"acc": 0.0, "trips": 0, "route": PackedVector3Array(), "wi": 0, "acc_t": 0.0})


static func _arg_f(pre: String, def: float) -> float:
	for a in OS.get_cmdline_user_args():
		if a.begins_with(pre):
			return float(a.substr(pre.length()))
	return def


# --- the host's ---

func start() -> void:
	_rel_rate = float(ev.in_town + ev.shelter_walking) / maxf(ev._shelter_out_s, 30.0)
	_rel_next = _rng.randi_range(Evac.CLUMP_MIN, Evac.CLUMP_MAX)


func tick(dt: float) -> void:
	var hq := Hitch.t()
	_chk_t -= dt
	var check := _chk_t <= 0.0
	if check:
		_chk_t = CHECK_EVERY
		_grid_build()  # (before the order too: the walk down to the shelters asks it)
	if ev.clock < 0.0:
		return
	_release(dt, check)
	hq = Hitch.lap2("evac.stops_up", hq)
	for st in stops:
		_stop_tick(st, dt, check)
	hq = Hitch.lap2("evac.stops_queue", hq)
	_dispatch_t -= dt
	if check:
		_spacing()
	var eye: Vector3 = ev.m.player.pos if ev.m.player != null else ev.centre
	for b in buses:
		_bus_tick(b, dt, check)
		if b["u"].alive and String(b["state"]) in ["in", "back", "out"]:
			_move(b, dt, eye)
	Hitch.lap2("evac.stops_bus", hq)


## Up out of the shelters: a clump at a time from the next door that's clear, to its stop (a straight walk: it's on the same street).
func _release(dt: float, check: bool) -> void:
	if ev.closed or ev.in_town <= 0 or stops.is_empty():
		return
	_rel_acc += _rel_rate * (3.0 if ev._last_called else 1.0) * dt
	if _rel_acc < _rel_next or (_rel_acc >= float(_rel_next) * 2.0 and not check):
		return  # (every door was blocked last time: looked at again on the next check, not every tick)
	for k in stops.size():
		var st: Dictionary = stops[(_rel_i + k) % stops.size()]
		var door: Vector3 = st["door"]
		if Game.swarm != null and not (near_beta(door, DOOR_BLOCK_R)).is_empty():
			continue  # (BETA at the door: they stay below)
		_rel_i = (_rel_i + k + 1) % stops.size()
		var n := mini(ev.in_town, _rel_next)
		ev.in_town -= n
		_rel_acc = maxf(_rel_acc - n, 0.0)
		_rel_next = _rng.randi_range(Evac.CLUMP_MIN, Evac.CLUMP_MAX)
		var to: Vector3 = st["spot"] + Vector3(_rng.randf_range(-4.0, 4.0), 0.0, _rng.randf_range(-4.0, 4.0))
		var c: Dictionary = ev._new_clump(door, n, "walk", [to], ev._shelter_run * _rng.randf_range(0.85, 1.15))
		c["stop"] = int(st["i"])
		st["up"] = int(st.get("up", 0)) + n
		return
	_rel_acc = minf(_rel_acc, float(_rel_next) * 2.0)  # (every door's got BETA at it: no flood when one clears)


## THE BETA NEAR THE STOPS, cheaply (perf: Swarm.nearest_active scans every active BETA, ~0.1 ms a call with the city full of them,
## and the stops, their doors, their buses and their people asked it dozens of times a second): the active ones bucketed on a
## GRID m grid every CHECK_EVERY s, asked by cell. Positions up to CHECK_EVERY s old (a few metres).
## (THE BETA STORE stage 3: the grid is the native AreaScan's, by BETA id: the same BETA in the same cells, asked the same
## way; a client: this GDScript one.)
const GRID := 64.0
var _bg := {}  # Vector2i -> Array[creature]
var _bg_nat := false  # the native grid was built (for this swarm)


func _grid_build() -> void:
	var t0 := Hitch.ts()  # (--cpuprof: scan.grid_build)
	_grid_fill()
	Hitch.lap_s("scan.grid_build", t0)


func _grid_fill() -> void:
	_bg.clear()
	_bg_nat = false
	if Game.swarm == null:
		return
	if Scan.on(Game.swarm):
		_bg_nat = true
		Scan.grid_build(Game.swarm, GRID)
		return
	for c in Game.swarm._active:
		if not Swarm.balive(c):
			continue
		var p: Vector3 = Swarm.bpos(c)
		var k := Vector2i(floori(p.x / GRID), floori(p.z / GRID))
		if _bg.has(k):
			(_bg[k] as Array).append(c)
		else:
			_bg[k] = [c]


## The nearest active BETA within r of p ({} none), off the grid.
func near_beta(p: Vector3, r: float) -> Dictionary:
	var t0 := Hitch.ts()  # (--cpuprof: scan.near_beta)
	var hit := _near_beta(p, r)
	Hitch.lap_s("scan.near_beta", t0)
	return hit


func _near_beta(p: Vector3, r: float) -> Dictionary:
	if _bg_nat and Scan.on(Game.swarm):
		var id := Scan.grid_nearest(p, r)
		return Game.swarm.creatures[id] if id >= 0 else {}
	return _near_beta_gd(p, r)


func _near_beta_gd(p: Vector3, r: float) -> Dictionary:
	var best := {}
	var bd := r * r
	var x0 := floori((p.x - r) / GRID)
	var x1 := floori((p.x + r) / GRID)
	var z0 := floori((p.z - r) / GRID)
	var z1 := floori((p.z + r) / GRID)
	for gx in range(x0, x1 + 1):
		for gz in range(z0, z1 + 1):
			var cell = _bg.get(Vector2i(gx, gz))
			if cell == null:
				continue
			for c in cell:
				if not Swarm.balive(c):
					continue
				var q: Vector3 = Swarm.bpos(c)
				var d := (q.x - p.x) * (q.x - p.x) + (q.z - p.z) * (q.z - p.z)
				if d < bd:
					bd = d
					best = c
	return best


## A walking clump reached its stop: into the queue.
func join(c: Dictionary) -> void:
	var st: Dictionary = stops[int(c["stop"])]
	var n := int(c["people"])
	st["queue"] = int(st["queue"]) + n
	ev.waiting += n
	ev._arrived += n
	_sync(st)


## A clump that ran from the queue: back to it once nothing's at the stop, else it stays where it ran to.
func can_return(c: Dictionary) -> bool:
	var st: Dictionary = stops[int(c["stop"])]
	return Game.swarm == null or near_beta(st["spot"], SCATTER_R).is_empty()


## Where a dash from p along dir ends (RUN_D m, on the walking grid's open ground near there).
func run_to(p: Vector3, dir: Vector3) -> Vector3:
	var q := p + Vector3(dir.x, 0.0, dir.z).normalized() * RUN_D
	return ev._g(ev.paths.snap(Vector2(q.x, q.z), false, 12.0)) if ev.paths != null else q


func spot_of(c: Dictionary) -> Vector3:
	return stops[int(c["stop"])]["spot"]


## The queue's people and its proxy (who the BETA hunt) after it changed.
func _sync(st: Dictionary) -> void:
	var c: Dictionary = st["c"]
	ev._touch(c)  # (its row for the crowds' tick is read again: Evac._cs_*)
	c["people"] = int(st["queue"])
	if c["proxy"] != null:
		c["proxy"].alive = int(st["queue"]) > 0


## How many figures a stop's queue of q is drawn with (each a share of it).
static func figs_for(q: int) -> int:
	if q <= 0:
		return 0
	return mini(q, clampi(ceili(q / 30.0), 6, 20))


func _stop_tick(st: Dictionary, dt: float, check: bool) -> void:
	var c: Dictionary = st["c"]
	var h := int(c["h"])
	st["scatter_cd"] = maxf(float(st["scatter_cd"]) - dt, 0.0)
	figs_tick(ev.crowd, c, int(st["queue"]), dt)
	if not check or Game.swarm == null:
		return
	var near: Dictionary = near_beta(st["spot"], SCATTER_R)
	var panic := not near.is_empty()
	if panic != bool(st["panic"]):
		st["panic"] = panic
		ev._touch(c)
		c["panic"] = panic
	if panic and int(st["queue"]) > 30 and float(st["scatter_cd"]) <= 0.0 and not ev.closed:
		# Part of the queue bolts: away from it, back toward the shelter's door (a straight run), to come back when it's clear.
		st["scatter_cd"] = SCATTER_CD
		var n := mini(roundi(int(st["queue"]) * SCATTER_SHARE), Evac.CLUMP_MAX)
		st["queue"] = int(st["queue"]) - n
		ev.waiting -= n
		_sync(st)
		ev.crowd.clump_figs(h, figs_for(int(st["queue"])), false)
		var spot: Vector3 = st["spot"]
		var bp: Vector3 = Swarm.bpos(near)
		var away := Vector3(spot.x - bp.x, 0.0, spot.z - bp.z).normalized()
		var to_door := Vector3(st["door"].x - spot.x, 0.0, st["door"].z - spot.z).normalized()
		var dir := (away + to_door * 0.6).normalized() if away.length() > 0.1 else to_door
		var f: Dictionary = ev._new_clump(spot, n, "flee", [run_to(spot, dir)], Evac.RUN)
		f["flee_t"] = 6.0
		f["away"] = true
		f["stop"] = int(st["i"])
		if _log:
			LogBatch.out("EVAC STOPS %.1f stop %d breaks: %d run (a %s %.0f m off), %d still queuing" % [ev.m.mission_t, int(st["i"]) + 1, n, String(Swarm.bkind_or(near, "?")),
				Vector2(bp.x - spot.x, bp.z - spot.z).length(), int(st["queue"])])


## Every machine: a stop's figures close up into the gaps the dead left (a figure every REFILL_S), and go when people board.
static func figs_tick(crowd: EvacCrowd, c: Dictionary, q: int, dt: float) -> void:
	var h := int(c["h"])
	var want := figs_for(q)
	var have := crowd.fig_count(h)
	if have > want:
		crowd.clump_figs(h, want, false)  # (aboard, or gone running: no corpses)
	elif have < want:
		c["refill_t"] = float(c.get("refill_t", 0.0)) - dt
		if float(c["refill_t"]) <= 0.0:
			# (a big queue closes up fast: thousands pressing forward, the figures never thinned to a handful by the dying)
			c["refill_t"] = clampf(REFILL_S * 200.0 / maxf(float(q), 1.0), REFILL_MIN, REFILL_S)
			crowd.clump_figs(h, have + 1, false)


## A BETA blow on a stop's queue (Evac._crowd_hit, the ledger's dead already counted): off the queue, figures fall where they stood.
func on_hit(c: Dictionary, n: int, kind: String, flat: bool) -> void:
	var st: Dictionary = stops[int(c["stop_i"])]
	st["queue"] = maxi(int(st["queue"]) - n, 0)
	ev.waiting = maxi(ev.waiting - n, 0)
	_sync(st)
	hit_figs(ev.crowd, c, n, flat)
	if kind in ["tsf", "stomp"]:
		return
	var now: float = ev.m.mission_t
	if now - float(st["hot_t"]) > 20.0:
		ev._alert("STOP %d - BETA ON THE QUEUE" % (int(st["i"]) + 1))
		if not bool(st["cam"]):
			st["cam"] = true
			ev._cam(st["spot"], "BUS STOP %d - %s" % [int(st["i"]) + 1, ev.town_name], "BETA ON THE QUEUE", 6.0)
		ev._say_throttled("stop", ["st_sw_ev_city"], 40.0, true)
	st["hot_t"] = now
	ev._hot = st["spot"]


## Figures dropped for n killed off a stop's queue (every machine: the host's blow, a client's drop in the count): at least one.
static func hit_figs(crowd: EvacCrowd, c: Dictionary, n: int, flat: bool) -> void:
	var h := int(c["h"])
	var have := crowd.fig_count(h)
	var kf := mini(1 + (1 if n >= 5 else 0) + (1 if n >= 12 else 0), have)
	if kf > 0:
		crowd.clump_figs(h, have - kf, true, flat)
		c["refill_t"] = REFILL_S * 1.5


# --- the buses ---

func _bus_tick(b: Dictionary, dt: float, check: bool) -> void:
	var u = b["u"]
	if not u.alive or String(b["state"]) in ["lost", "spare"]:
		return
	match String(b["state"]):
		"stage":
			if ev.closed or _dispatch_t > 0.0 or not check:
				return
			var si := _stop_wanting(-1)
			if si < 0:
				return
			_dispatch_t = DISPATCH_GAP
			_send_to(b, si)
		"in", "back":
			if _arrived(b):
				b["state"] = "load"
				b["t"] = 0.0
				b["acc"] = 0.0
		"load":
			var st: Dictionary = stops[int(b["stop"])]
			b["t"] = float(b["t"]) + dt
			var q := int(st["queue"])
			if q > 0 and int(b["aboard"]) < BUS_CAP and not ev.closed:
				b["acc"] = float(b["acc"]) + LOAD_RATE * dt * (ev.pressure.board_k() if ev.pressure != null else 1.0)
				var n := mini(mini(int(floor(float(b["acc"]))), q), BUS_CAP - int(b["aboard"]))
				if n > 0:
					b["acc"] = float(b["acc"]) - n
					b["aboard"] = int(b["aboard"]) + n
					st["queue"] = q - n
					ev.waiting = maxi(ev.waiting - n, 0)
					_sync(st)
			var ab := int(b["aboard"])
			var go: bool = ab >= BUS_CAP or (ab > 0 and int(st["queue"]) <= 0 and float(b["t"]) >= LOAD_MIN) or (ab > 0 and ev.closed)
			if not go and check and ab >= PANIC_GO and bool(st["panic"]) and Game.swarm != null:
				go = not near_beta(u.pos, 35.0).is_empty()
			if go:
				_leave(b, st)
			elif ab == 0 and ev.closed:
				b["state"] = "spare"
		"out":
			if _arrived(b):
				ev.saved += int(b["aboard"])
				ev.released += int(b["aboard"])
				if _log:
					LogBatch.out("EVAC STOPS %.1f bus %d at the drop-off: %d off (trip %d); saved %d of %d" % [ev.m.mission_t, int(b["id"]), int(b["aboard"]), int(b["trips"]) + 1, ev.saved, ev.total])
				b["aboard"] = 0
				b["trips"] = int(b["trips"]) + 1
				trips += 1
				ev._out_convoys += 1
				ev._say_throttled("out", ["st_rf_ev_out_a", "st_rf_ev_out_b"], 40.0)
				b["state"] = "drop"
				b["t"] = DROP_WAIT
		"drop":
			b["t"] = float(b["t"]) - dt
			if float(b["t"]) > 0.0:
				return
			if ev.closed:
				b["state"] = "spare"
				return
			var si := _stop_wanting(int(b["stop"]))
			_send_to(b, si if si >= 0 else int(b["stop"]))


## The stop that most wants a bus: a queue and a bay free (prefer: the biggest queue; `own` if it ties). -1: none.
func _stop_wanting(own: int) -> int:
	var best := -1
	var bq := 0
	for st in stops:
		var i := int(st["i"])
		var q := int(st["queue"])
		if q < 20 and not (q > 0 and i == own):
			continue
		var used := 0
		for b in buses:
			if int(b["stop"]) == i and String(b["state"]) in ["in", "back", "load"] and b["u"].alive:
				used += 1
		if used >= BAYS:
			continue
		var score := q + (30 if i == own else 0)
		if score > bq:
			bq = score
			best = i
	return best


func _free_bay(si: int) -> int:
	var taken := {}
	for b in buses:
		if int(b["stop"]) == si and String(b["state"]) in ["in", "back", "load"] and b["u"].alive:
			taken[int(b["bay"])] = true
	for k in BAYS:
		if not taken.has(k):
			return k
	return 0


## Off to a stop: back up its route from wherever the bus is (the expressway or the drop-off), to a free bay.
func _send_to(b: Dictionary, si: int) -> void:
	var st: Dictionary = stops[si]
	b["stop"] = si
	b["bay"] = _free_bay(si)
	var pts: PackedVector3Array = ev._route_from(st["back"], b["u"].pos)
	var bay: Vector3 = st["bays"][int(b["bay"])]
	if int(b["bay"]) == 0 and pts.size() > 1:
		pts.remove_at(pts.size() - 1)  # (the kerb point is bay 0 itself)
	pts.append(bay)
	b["route"] = pts
	_go(b, pts)
	b["state"] = "in" if String(b["state"]) == "stage" else "back"


func _leave(b: Dictionary, st: Dictionary) -> void:
	var pts: PackedVector3Array = ev._route_from(st["out"], b["u"].pos)
	pts.append(drop_pt + Vector3(_rng.randf_range(-20.0, 20.0), 0.0, _rng.randf_range(-20.0, 20.0)))
	b["route"] = pts
	_go(b, pts)
	b["state"] = "out"
	if _log:
		LogBatch.out("EVAC STOPS %.1f bus %d leaves stop %d with %d aboard (%.0f s loading); %d still queuing there, waiting %d, in town %d" % [ev.m.mission_t, int(b["id"]),
			int(st["i"]) + 1, int(b["aboard"]), float(b["t"]), int(st["queue"]), ev.waiting, ev.in_town])
	if not ev._first_said:
		ev._first_said = true
		ev._say_t["go"] = ev.m.mission_t
		ev._say("st_rf_ev_first")
	else:
		ev._say_throttled("go", ["st_rf_dr_go_a", "st_rf_dr_go_b", "st_rf_dr_go_c"], 30.0)


func _arrived(b: Dictionary) -> bool:
	return int(b["wi"]) >= (b["route"] as PackedVector3Array).size()


## THE BUSES' OWN DRIVING (perf, the Performance session 2026-12-05: Allies' drive, its column keeping and its shoulder-clear pass
## over every vehicle, was ~0.3 ms a frame for the 24 of them): each is an Allies vehicle with no top speed of its own (Allies
## doesn't drive it: still a target, still burns, its crew, its sound, the clients' copies from the state stream), moved here
## along its precomputed route: up to BUS_TOP, slowed for the corners and the stop at the end, held behind a bus close ahead
## (looked at every CHECK_EVERY s). Far from you it's stepped every few ticks with the time gathered (FAR_STEP).
const ACCEL := 2.0
const CORNER_V := 6.0  # m/s round a right-angle turn
const NEAR_D := 250.0  # m: nearer you, every tick; to FAR_D every 2nd
const FAR_D := 600.0
const FAR_STEP := 3
const VERY_FAR_D := 1500.0
const VERY_FAR_STEP := 6
const GAP := 20.0  # m kept behind a bus ahead on the road


func _go(b: Dictionary, pts: PackedVector3Array) -> void:
	b["route"] = pts
	b["wi"] = 0
	b["acc_t"] = 0.0
	var u = b["u"]
	u.parked = false
	u.order = "hold"


func _move(b: Dictionary, dt: float, eye: Vector3) -> void:
	var u = b["u"]
	var pts: PackedVector3Array = b["route"]
	var wi := int(b["wi"])
	if wi >= pts.size():
		return
	var up: Vector3 = u.pos
	var d2 := (up.x - eye.x) * (up.x - eye.x) + (up.z - eye.z) * (up.z - eye.z)
	var every := 1 if d2 < NEAR_D * NEAR_D else (2 if d2 < FAR_D * FAR_D else (FAR_STEP if d2 < VERY_FAR_D * VERY_FAR_D else VERY_FAR_STEP))
	b["acc_t"] = float(b["acc_t"]) + dt
	if every > 1 and (Engine.get_physics_frames() + int(b["id"])) % every != 0:
		return
	var sdt := float(b["acc_t"])
	b["acc_t"] = 0.0
	var p: Vector3 = u.pos
	var tgt := pts[wi]
	var to := Vector2(tgt.x - p.x, tgt.z - p.z)
	var dist := to.length()
	# (how fast: the corner at the next point, the stop at the last, a bus close ahead)
	var want := BUS_TOP
	if wi < pts.size() - 1:
		var nx := pts[wi + 1]
		var a := to.normalized() if dist > 0.01 else Vector2.ZERO
		var bdir := Vector2(nx.x - tgt.x, nx.z - tgt.z).normalized()
		var turn := acos(clampf(a.dot(bdir), -1.0, 1.0))
		var vc := lerpf(BUS_TOP, CORNER_V, clampf(turn / (PI * 0.5), 0.0, 1.0))
		want = minf(want, sqrt(vc * vc + 2.0 * ACCEL * dist))
	else:
		want = minf(want, sqrt(2.0 * ACCEL * dist) + 0.5)
	if bool(b.get("held", false)):
		want = minf(want, float(b.get("held_v", 0.0)))
	var v := move_toward(float(u.speed), want, ACCEL * sdt * (2.0 if want < float(u.speed) else 1.0))
	var step := v * sdt
	while step > 0.0 and wi < pts.size():
		tgt = pts[wi]
		to = Vector2(tgt.x - p.x, tgt.z - p.z)
		dist = to.length()
		if dist <= step:
			p = Vector3(tgt.x, p.y, tgt.z)
			step -= dist
			wi += 1
		else:
			var dn := to / dist
			p += Vector3(dn.x, 0.0, dn.y) * step
			step = 0.0
	b["wi"] = wi
	var mv := Vector2(p.x - u.pos.x, p.z - u.pos.z)
	if mv.length_squared() > 0.0001:
		u.yaw = lerp_angle(u.yaw, atan2(-mv.x, -mv.y), minf(sdt * 4.0, 1.0))
	p.y = maxf(Terrain.height(p.x, p.z), CityGrade.top(p.x, p.z))  # (the streets: no decks or pads on its way)
	u.vel = (p - u.pos) / maxf(sdt, 0.001)
	u.pos = p
	u.sim_pos = p
	u.speed = v if wi < pts.size() else 0.0
	u.dirty = true
	u.hull_dirty = true  # The bus moves outside the Allies driver. Refresh its rendered transform too.
	if wi >= pts.size():
		u.vel = Vector3.ZERO
		u.parked = true


## Every CHECK_EVERY s: a bus with another close ahead on its way (within GAP m, in front of it) keeps to that one's pace.
func _spacing() -> void:
	for b in buses:
		b["held"] = false
		var u = b["u"]
		if not u.alive or int(b["wi"]) >= (b["route"] as PackedVector3Array).size():
			continue
		var fwd := Vector2(-sin(u.yaw), -cos(u.yaw))
		for o in buses:
			if o == b or not o["u"].alive or int(o["wi"]) >= (o["route"] as PackedVector3Array).size():
				continue  # (only a bus on the move, going the same way: one standing at a bay is passed, one coming the other way too)
			var ou = o["u"]
			var dv := Vector2(ou.pos.x - u.pos.x, ou.pos.z - u.pos.z)
			var dl := dv.length()
			if dl < GAP and dl > 0.01 and dv.dot(fwd) > dl * 0.7 and Vector2(-sin(ou.yaw), -cos(ou.yaw)).dot(fwd) > 0.5:
				b["held"] = true
				b["held_v"] = maxf(float(ou.speed) * clampf((dl - 8.0) / (GAP - 8.0), 0.0, 1.0), 0.0)
				break


## A bus destroyed (Evac._on_unit_destroyed): everyone aboard. False: not one of ours.
func on_destroyed(u) -> bool:
	for b in buses:
		if b["u"] != u:
			continue
		var lost := int(b["aboard"])
		b["aboard"] = 0
		var was := String(b["state"])
		b["state"] = "lost"
		lost_buses += 1
		ev.dead += lost
		if ev._log:
			LogBatch.out("EVAC STOPS %.1f bus %d DESTROYED (%s, stop %d): %d aboard killed; dead %d" % [ev.m.mission_t, int(b["id"]), was, int(b["stop"]) + 1, lost, ev.dead])
		if lost > 0:
			if ev.pressure != null:
				ev.pressure.scream_at(u.pos, lost)
			ev._alert("BUS %d HIT - %d ABOARD" % [int(b["id"]), lost])
			if lost_buses == 1:
				ev._cam(u.pos, "BUS %d" % int(b["id"]), "UNDER ATTACK", 6.0, null, "CONTACT LOST")
			ev._say_throttled("hit", ["st_rf_dr_hit_a", "st_rf_dr_hit_b", "st_rf_dr_hit_c"], 14.0, true)
			ev._say_throttled("lost", ["st_rf_ev_lost_a", "st_rf_ev_lost_b"], 30.0)
			ev._poke_net(true)
			ev._music_dip()
		elif not ev.closed and was in ["load", "stage", "in", "back"]:
			ev._say_throttled("lot", ["st_rf_ev_lot"], 40.0)
		return true
	return false


## People aboard a bus (loading or on the road): the ledger's ON THE ROAD.
func aboard() -> int:
	var n := 0
	for b in buses:
		n += int(b["aboard"])
	return n


## The evacuation's closed: the queues are left behind (Evac._close counts them), the buses with anyone aboard go.
func close() -> void:
	for st in stops:
		st["queue"] = 0
		_sync(st)
		var c: Dictionary = st["c"]
		if c["proxy"] != null:
			c["proxy"].alive = true  # (still standing there: the BETA come for them; Evac._left_hit)
			c["proxy"].exposed = true
	for b in buses:
		if String(b["state"]) == "load" and int(b["aboard"]) > 0 and b["u"].alive:
			_leave(b, stops[int(b["stop"])])


## The wing held the town without you (Evac.after_action): the queues are counted there, everyone aboard is out.
func held() -> void:
	for st in stops:
		st["queue"] = 0
		_sync(st)
	for b in buses:
		b["aboard"] = 0


## The stop nearest p with anyone queuing (else the nearest): the evacuation camera's, the crowd murmur's.
func focus(p: Vector3) -> Vector3:
	var best: Vector3 = ev.muster
	var bd := INF
	for st in stops:
		var d := Vector2(st["spot"].x - p.x, st["spot"].z - p.z).length() + (0.0 if int(st["queue"]) > 0 else 2000.0)
		if d < bd:
			bd = d
			best = st["spot"]
	return best


## People queuing within r of p, and the nearest stop's distance (the misery chorus: EvacPressure).
func near(p: Vector3, r: float) -> int:
	var n := 0
	for st in stops:
		if Vector2(st["spot"].x - p.x, st["spot"].z - p.z).length() < r:
			n += int(st["queue"])
	return n


# --- network ---

func state() -> Array:
	return stops.map(func(st): return [int(st["queue"]), 1 if bool(st["panic"]) else 0])


func from_state(a: Array) -> void:
	for i in mini(a.size(), stops.size()):
		stops[i]["queue"] = int(a[i][0])
		stops[i]["panic"] = int(a[i][1]) != 0
		stops[i]["c"]["panic"] = stops[i]["panic"]


func log_line() -> String:
	return "stops (queue/up) %s; buses %s; trips %d, lost %d" % [",".join(stops.map(func(st): return "%d:%d/%d%s" % [int(st["i"]) + 1, int(st["queue"]), int(st.get("up", 0)),
		"!" if bool(st["panic"]) else ""])),
		_bus_states(), trips, lost_buses]


func _bus_states() -> String:
	var n := {}
	for b in buses:
		var k := String(b["state"])
		n[k] = int(n.get(k, 0)) + 1
	return str(n)
