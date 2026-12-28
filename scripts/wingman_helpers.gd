extends "res://scripts/wingman_state.gd"
## Part of wingman.gd, split by layer (tools/split_gd.py; docs/architecture/README.md).
## Layer 2 of 6: the static BETA grid (_pg_*, native WingGrid mirror) and pure aim/sight geometry
## Holds no behaviour of its own beyond what was moved here verbatim; the finished
## object is wingman.gd, which extends the top layer.

static var _acc_log := _acc_log_arg()  # (tests: --wingacclog=<slot>: that wingman's speed and acceleration 10 times a second, WINGACC)


static func _acc_log_arg() -> int:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--wingacclog="):
			return int(a.substr(13))
	return -1  # (the wing's machines in the order they were made: their thinks' phases)


## Tests: --wing-climb=<slot>@<s>[,<slot>@<s>...]: that wingman pulls up to 150 m over the ground at s seconds
## (its own clock) and holds it: the Laser-class must see it and burn it down (several: the trailer's flight lased
## one after another).
static var _climb_test: Dictionary = _climb_arg()


static func _climb_arg() -> Dictionary:
	var out := {}
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--wing-climb="):
			for e in a.substr(13).split(","):
				out[int(e.get_slice("@", 0))] = float(e.get_slice("@", 1))
	return out


static func _pgn_start() -> void:
	_pgn_tried = true
	var args := OS.get_cmdline_user_args()
	_pgn_par = "--wing-pick-parity" in args
	if Swarm.swarm_mode() != "cpp" or "--wing-pick=gd" in args:
		LogBatch.out("WING PICK: GDScript (--swarm=gd / --wing-pick=gd)")
		_pgn_par = false
		return
	if not ClassDB.class_exists("WingGrid"):
		LogBatch.out("WING PICK: GDScript (the native swarm dll has no WingGrid: tools/build_native.sh)")
		_pgn_par = false
		return
	var core = ClassDB.instantiate("WingGrid")
	if not core.bind(PG_CELL, PG_PAD):
		LogBatch.out("WING PICK: GDScript (WingGrid.bind failed)")
		_pgn_par = false
		return
	_pgn = core
	LogBatch.out("WING PICK: native grid%s" % (" (the parity test: both run, compared)" if _pgn_par else ""))
	if not core.has_method("pick_bind"):
		LogBatch.out("WINGPICK: GDScript (the native swarm dll is older: tools/build_native.sh)")
		return
	var hh := PackedFloat64Array()
	hh.resize(Swarm.KIND_I.size())
	for k in Swarm.KIND_I:
		hh[int(Swarm.KIND_I[k])] = float(Swarm.KINDS[k]["h"]) * 0.5
	if not core.pick_bind(hh, PackedInt32Array([Swarm.K_GRAPPLER, Swarm.K_DESTROYER, Swarm.K_LASER, Swarm.K_TANK])):
		LogBatch.out("WINGPICK: GDScript (WingGrid.pick_bind failed)")
		return
	_pk = core
	LogBatch.out("WINGPICK: native")


static func _pg_fresh(swarm: Swarm) -> void:
	var f := Engine.get_physics_frames()
	if swarm == _pg_swarm and f >= _pg_frame and f - _pg_frame < PG_FRAMES:
		return
	_pg_frame = f
	_pg_swarm = swarm
	if not _pgn_tried:
		_pgn_start()
	var hb := Hitch.ts()
	if _pgn != null:
		_pgn.build(swarm._active, swarm)
		Hitch.lap_s("wing.pg.build", hb)
		if not _pgn_par:
			return
		_pgn_pn[0] += 1
	_pg.clear()
	for c in swarm._active:
		if Swarm.balive(c):
			var cp: Vector3 = Swarm.bpos(c)
			var k := Vector2i(floori(cp.x / PG_CELL), floori(cp.z / PG_CELL))
			var a = _pg.get(k)
			if a == null:
				a = []
				_pg[k] = a
			a.append(c)
	if _pgn == null:
		Hitch.lap_s("wing.pg.build", hb)


## The living active BETA within r of `at` (as Swarm.near, from the grid).
static func _pg_near(swarm: Swarm, at: Vector3, r: float) -> Array:
	_pg_fresh(swarm)
	if _pgn != null:
		var got: Array = _pgn.near(at, r)
		if _pgn_par:
			var want := _pg_near_gd(at, r)
			_pgn_pn[1] += 1
			_pgn_pn[2] += want.size()
			var same := want.size() == got.size()
			if same:
				for i in want.size():
					if not is_same(want[i], got[i]):
						same = false
						break
			if not same:
				_pgn_pn[3] += 1
				if _pgn_pfirst == "":
					_pgn_pfirst = "near %s r %s: GDScript %d, native %d (ids %s / %s)" % [at, r, want.size(), got.size(),
						want.slice(0, 6).map(func(c): return c["id"]), got.slice(0, 6).map(func(c): return c["id"])]
			return want
		return got
	return _pg_near_gd(at, r)


static func _pg_near_gd(at: Vector3, r: float) -> Array:
	var out := []
	var x0 := floori((at.x - r - PG_PAD) / PG_CELL)
	var x1 := floori((at.x + r + PG_PAD) / PG_CELL)
	var z0 := floori((at.z - r - PG_PAD) / PG_CELL)
	var z1 := floori((at.z + r + PG_PAD) / PG_CELL)
	for gx in range(x0, x1 + 1):
		for gz in range(z0, z1 + 1):
			var cell = _pg.get(Vector2i(gx, gz))
			if cell == null:
				continue
			for c in cell:
				if Swarm.balive(c) and Swarm.bpos(c).distance_to(at) < r:
					out.append(c)
	return out


## The distance to the nearest living active BETA within maxr of `at` (INF: none), ring by ring outward.
static func _pg_nearest(swarm: Swarm, at: Vector3, maxr: float) -> float:
	_pg_fresh(swarm)
	if _pgn != null:
		var got: float = _pgn.nearest(at, maxr)
		if _pgn_par:
			var want := _pg_nearest_gd(at, maxr)
			_pgn_pn[1] += 1
			if not is_same(want, got):
				_pgn_pn[3] += 1
				if _pgn_pfirst == "":
					_pgn_pfirst = "nearest %s maxr %s: GDScript %s, native %s" % [at, maxr, var_to_str(want), var_to_str(got)]
			return want
		return got
	return _pg_nearest_gd(at, maxr)


static func pgn_parity_line() -> String:
	if _pgn_pn[1] == 0:
		return ""
	return "WING PICK PARITY %s: %d grid rebuilds, %d queries compared (%d creatures), %d different%s" % [
		"PASS" if _pgn_pn[3] == 0 else "FAIL", _pgn_pn[0], _pgn_pn[1], _pgn_pn[2], _pgn_pn[3], ("; first: " + _pgn_pfirst) if _pgn_pfirst != "" else ""]


static func _pg_nearest_gd(at: Vector3, maxr: float) -> float:
	var cx := floori(at.x / PG_CELL)
	var cz := floori(at.z / PG_CELL)
	var best := INF
	var kmax := int(ceil((maxr + PG_PAD) / PG_CELL)) + 1
	for k in kmax + 1:
		if best < (float(k) - 1.0) * PG_CELL - PG_PAD:
			break  # (a ring this far out can't hold anything nearer)
		for gx in range(cx - k, cx + k + 1):
			for gz in range(cz - k, cz + k + 1):
				if maxi(absi(gx - cx), absi(gz - cz)) != k:
					continue
				var cell = _pg.get(Vector2i(gx, gz))
				if cell == null:
					continue
				for c in cell:
					if Swarm.balive(c):
						best = minf(best, Swarm.bpos(c).distance_to(at))
	return best if best <= maxr else INF


## Where it aims on a creature: the middle of its body.
static func _aim_point(c: Dictionary) -> Vector3:
	if c.has("fort") or c.has("hl") or c.has("rv") or c.has("bb") or c.has("tun") or c.has("def"):
		return Swarm.bpos(c)  # (a Fort-class's knee: _fort_pick; a Heavy Laser-class's eye: _hl_pick)
	return Swarm.bpos(c) + Vector3(0, float(Swarm.KINDS[Swarm.bkind(c)]["h"]) * 0.5 + float(Swarm.blift_or(c, 0.0)), 0)


## A creature its rounds can really reach: alive, broken off from its formation's mass (the mass
## is a far representation, not bodies on the ground), its formation awake, and not on a hull
## (the clingers are shot off by main.gd's peel, at the machine).
static func _real(c: Dictionary, swarm: Swarm) -> bool:
	if c.has("fort") or c.has("hl") or c.has("rv") or c.has("bb") or c.has("tun") or c.has("def"):
		return Swarm.balive(c)
	return Swarm.balive(c) and Swarm.bdet_or(c, true) and not Swarm.blatched(c) \
		and not swarm.blobs[int(Swarm.bblob(c))].get("asleep", false)


## The AI's cheap sight line: from the muzzles' height (SIGHT_DROP under the eye: the rifles and
## the cannons sit lower) to the target, the ground sampled every ~SIGHT_STEP m along it (4 to
## SIGHT_N samples; the last few metres skipped, the target stands on it), then the buildings
## (rounds stop in them).
static func _sight(eye: Vector3, tp: Vector3) -> bool:
	var lo := eye - Vector3(0, SIGHT_DROP, 0)
	if not BetaSmoke.live.is_empty() and BetaSmoke.hides(lo, tp):
		return false  # (a BETA smoke bank on the line: BigArtillery)
	if Terrain.interior != null:
		return not Terrain.interior.ray(lo, tp).is_finite()  # (the Hive's tunnels: the rock, the hazards, a shut gate)
	var hs := Hitch.ts()  # (--cpuprof: wing.sg.*, the sight line's parts)
	if SimCity.current != null and SimCity.current.blocks(lo, tp):
		if hs: Hitch.lap_s("wing.sg.city", hs)
		return false
	if hs: hs = Hitch.lap2("wing.sg.city", hs)
	if SeawallSite.current != null and not _wall_open(eye, tp):
		if hs: Hitch.lap_s("wing.sg.wall", hs)
		return false  # (the Developer's playtest 2026-11-06, #6: "TSFs firing through the wall")
	if hs: hs = Hitch.lap2("wing.sg.wall", hs)
	var d := lo.distance_to(tp)
	var n := clampi(int(d / SIGHT_STEP) + 1, 4, SIGHT_N)
	for k in range(1, n):
		var t := float(k) / float(n)
		if d * (1.0 - t) < 6.0:
			break
		var q := lo.lerp(tp, t)
		if q.y < Terrain.height(q.x, q.z) + 0.3:
			if hs: Hitch.lap_s("wing.sg.ground", hs)
			return false
	if hs: hs = Hitch.lap2("wing.sg.ground", hs)
	if Game.props and not Game.props.trace_building(lo, lo.lerp(tp, maxf(0.0, 1.0 - 6.0 / maxf(d, 0.1)))).is_empty():
		if hs: Hitch.lap_s("wing.sg.bld", hs)
		return false
	if hs: Hitch.lap_s("wing.sg.bld", hs)
	return true


## THE SEAWALL's concrete out of the way, for guns under this eye: from the lowest muzzle, or from a hand's as it's aimed, out in
## front of the machine and higher. Up on the walkway the first alone is no answer: from its middle the edge hid every BETA within
## 225 m of the wall, with the guns held out over it and a clear line from 90 m (2026-12-25). Which gun may fire is each muzzle's own
## line still (_muzzle_blocked).
static func _wall_open(eye: Vector3, tp: Vector3) -> bool:
	if SeawallSite.current == null or Weapons.wall_clear(eye - Vector3(0, SIGHT_DROP, 0), tp):
		return true
	var f := Vector3(tp.x - eye.x, 0.0, tp.z - eye.z)
	var d := f.length()
	return Weapons.wall_clear(eye + f * (minf(SIGHT_GUN.x, d * 0.5) / maxf(d, 0.1)) + Vector3(0, SIGHT_GUN.y, 0), tp)


## main.gd's peel (BETA shot off a pilot they cling to): the nearest wingman on its feet in its
## machine that's within RIFLE_R of `at` with a clear line to it (null: nobody can make the shot).
## any_arc (a wingmate being eaten, not the player): one in jump mode needn't have it in its guns' arc
## already: it turns onto it (peel_shot) and makes the shot once it bears (peel_bears).
static func peel_helper(at: Vector3, not_slot: int, any_arc := false, busy_out := false) -> Wingman:
	var best: Wingman = null
	var bd := RIFLE_R
	for w in Game.wing:
		if not (w is Wingman) or not w.alive or w.phase != "mech" or w.downed or w.pinned or w.slot == not_slot:
			continue
		if busy_out and any_arc and w.peel_busy():
			continue  # (a player's clinger: not one that's on a big one close, or has its own on it)
		var eye: Vector3 = w.pos + Vector3(0, 8, 0)
		var d := eye.distance_to(at)
		if d < bd and _sight(eye, at) and ((any_arc and not w.noe) or w.peel_bears(at)):
			bd = d
			best = w
	return best


## The truth for the log: the line from `a` to `b` clear of the ground (every 5 m, the last 6 m
## ignored: the target stands on it) and of the buildings.
static func los_exact(a: Vector3, b: Vector3) -> bool:
	var d := a.distance_to(b)
	if Terrain.interior != null:
		return d < 3.0 or not Terrain.interior.ray(a, a.lerp(b, 1.0 - 3.0 / d)).is_finite()  # (a Hive: its rock and shut gates, not the bed under it)
	var n := int(d / 5.0)
	for k in range(1, n):
		var t := float(k) / float(n)
		if d * (1.0 - t) < 6.0:
			break
		var q := a.lerp(b, t)
		if q.y < Terrain.height(q.x, q.z) + 0.3:
			return false
	if Game.props and not Game.props.trace_building(a, a.lerp(b, maxf(0.0, 1.0 - 6.0 / maxf(d, 0.1)))).is_empty():
		return false
	return true


## The log's view of a creature: ok, or why rounds can't really reach it.
static func target_state(c: Dictionary, swarm: Swarm) -> String:
	if not Swarm.balive(c):
		return "dead"
	if not c.has("_b"):
		return "ok"  # (not in the swarm: a Fort-class, a Heavy Laser-class, the Reaver, a mod's big BETA)
	if swarm.blobs[int(Swarm.bblob(c))].get("asleep", false):
		return "asleep"
	if not Swarm.bdet_or(c, true):
		return "mass"
	if Swarm.blatched(c):
		return "latched"
	for a in swarm._active:
		if is_same(a, c):
			return "ok"
	return "dormant"
