class_name Scan
## THE MISSIONS' QUESTIONS ABOUT THE BETA (THE BETA STORE stage 3, docs/beta_store_plan.md "AreaScan").
##
## The missions, THE SEAWALL, the wave director and the evacuation ask the same few things about the BETA, and asked
## them by walking hundreds of records in GDScript: is any awake one near this point (Swarm.nearest_active), which
## (Swarm.near), how many of a formation are alive / still in its mass / Destroyer-class. The native AreaScan
## (native/swarm/src/area_scan.cpp) answers each in one pass over the store's arrays (Swarm._pos / _alive / _det /
## _bl / _ki) and hands back ids or packed results; this is its GDScript face.
##
##   if Scan.on(sw): ...the native answer (Scan.nearest, Scan.tally ...)   else: ...the GDScript loop, as it was
##
## A client (not the host) keeps the GDScript loops: its _active is the host's snapshot list.

## blob_tally's columns
const T_ALL := 0
const T_ALIVE := 1
const T_MASS := 2  # alive, still in the formation's mass
const T_HUNT := 3  # alive, broken off
const T_DESTROYER := 4  # alive Destroyer-class
const T_DEAD_NL := 5  # dead, not Laser-class
const T_LASER := 6  # alive Laser-class
const T_N := 7
## kinds masks (1 << Swarm.K_*)
const M_DESTROYER := 1 << 3
const M_LASER := 1 << 4
const M_NOT_LASER := 0x0F

static var _core = null
static var _tried := false
static var _sw_id := 0
static var _frame := -1


static func _start() -> void:
	_tried = true
	if not ClassDB.class_exists("AreaScan"):
		LogBatch.out("AREA SCAN: GDScript (the native swarm dll has no AreaScan: tools/build_native.sh)")
		return
	_core = ClassDB.instantiate("AreaScan")
	LogBatch.out("AREA SCAN: native")


## The native scan ready for this swarm? (false: the caller's own GDScript loop)
static func on(sw) -> bool:
	if not _tried:
		_start()
	if _core == null or sw == null or not sw.authority:
		return false
	var id: int = sw.get_instance_id()
	if id != _sw_id:
		_core.bind(sw)
		_sw_id = id
		_frame = -1
	return true


## The active list's ids as Swarm._active holds them now (read again once a tick, and whenever it changed since).
static func _act(sw) -> void:
	var f := Engine.get_physics_frames()
	if f != _frame or not _core.fresh(sw._active):
		_frame = f
		_core.sync(sw._active)


# --- the awake BETA (Swarm._active) ---

## Swarm.nearest_active: the nearest living awake BETA within r of p ({} none).
static func nearest(sw, p: Vector3, r: float) -> Dictionary:
	var t0 := Hitch.ts()  # (--cpuprof: scan.nearest)
	var out: Dictionary = _nearest(sw, p, r)
	Hitch.lap_s("scan.nearest", t0)
	return out


static func _nearest(sw, p: Vector3, r: float) -> Dictionary:
	if not on(sw):
		return sw.nearest_active(p, r)
	_act(sw)
	var id: int = _core.nearest(p, r)
	return sw.creatures[id] if id >= 0 else {}


## not Swarm.nearest_active(p, r).is_empty()
static func any(sw, p: Vector3, r: float) -> bool:
	if not on(sw):
		return not sw.nearest_active(p, r).is_empty()
	_act(sw)
	return _core.nearest(p, r) >= 0


## Swarm.near: the living awake BETA within r of p.
static func near(sw, p: Vector3, r: float) -> Array:
	var t0 := Hitch.ts()  # (--cpuprof: scan.near)
	var out: Array = _near(sw, p, r)
	Hitch.lap_s("scan.near", t0)
	return out


static func _near(sw, p: Vector3, r: float) -> Array:
	if not on(sw):
		return sw.near(p, r)
	_act(sw)
	var out: Array = []
	var cs: Array = sw.creatures
	for id in _core.near(p, r):
		out.append(cs[id])
	return out


## Swarm.near(p, r).size()
static func near_n(sw, p: Vector3, r: float) -> int:
	if not on(sw):
		return sw.near(p, r).size()
	_act(sw)
	return _core.near_count(p, r)


## The living awake BETA of those kinds (a M_* mask, 0 all), as ids in Swarm._active's order. Only with on(sw).
static func alive_ids(sw, kinds: int) -> PackedInt32Array:
	_act(sw)
	return _core.alive_ids(kinds)


## The awake BETA a walk for those kinds should look at: the living ones of those kinds (a M_* mask), in Swarm._active's
## order; a client: all of Swarm._active (the walk's own tests pick them out, as before).
static func awake_of(sw, kinds: int) -> Array:
	if not on(sw):
		return sw._active
	_act(sw)
	var out: Array = []
	var cs: Array = sw.creatures
	for id in _core.alive_ids(kinds):
		out.append(cs[id])
	return out


## How many living awake BETA of those kinds stand within r of p on the map (x, z). Only with on(sw).
static func flat_n(sw, p: Vector3, r: float, kinds: int) -> int:
	_act(sw)
	return _core.flat_count(p, r, kinds)


## The nearest living awake one of those kinds within r of p on the map (x, z): its id, -1 none. Only with on(sw).
static func nearest_flat(sw, p: Vector3, r: float, kinds: int) -> int:
	_act(sw)
	return _core.nearest_flat(p, r, kinds)


## SeawallSite._gun_aim's pick: the nearest living awake one within r of p on the map, more than min_out m out along
## (nx, nz) and in the arc (out * out > arc2 * d2); its id, -1 none. Only with on(sw).
static func nearest_arc(sw, p: Vector3, r: float, nx: float, nz: float, min_out: float, arc2: float) -> int:
	_act(sw)
	return _core.nearest_arc(p, r, nx, nz, min_out, arc2)


## EvacStops' grid of the awake BETA: built now (the living ones, by the cell they stand in). Only with on(sw).
static func grid_build(sw, cell: float) -> void:
	_act(sw)
	_core.grid_build(cell)


## ...and asked: the nearest living one within r of p (x, z) of those bucketed then; its id, -1 none. Only with on(sw).
static func grid_nearest(p: Vector3, r: float) -> int:
	return _core.grid_nearest(p, r)


# --- a formation's own ---

## A formation's index in Swarm.blobs (a BETA's "blob"), from the formation itself; -1: it has no BETA.
static func bi_of(b: Dictionary) -> int:
	var cs: Array = b["creatures"]
	return Swarm.bblob(cs[0]) if not cs.is_empty() else -1


## A formation's head counts (T_* columns). Only with on(sw).
static func tally(bi: int) -> PackedInt32Array:
	return _core.blob_tally(bi)


## How many of a formation are alive (the native tally; a client: the walk of its records).
static func alive_n(sw, b: Dictionary) -> int:
	if on(sw):
		return _core.blob_col(bi_of(b), T_ALIVE)
	var n0 := 0
	for c in b["creatures"]:
		if Swarm.balive(c):
			n0 += 1
	return n0


## How many of a formation are alive and still in its mass.
static func mass_n(sw, b: Dictionary) -> int:
	if on(sw):
		return _core.blob_col(bi_of(b), T_MASS)
	var n0 := 0
	for c in b["creatures"]:
		if Swarm.balive(c) and not Swarm.bdet(c):
			n0 += 1
	return n0


## Any of a formation alive (the walk: the first found).
static func live(sw, b: Dictionary) -> bool:
	if on(sw):
		return _core.blob_live(bi_of(b))
	var hit0 := false
	for c in b["creatures"]:
		if Swarm.balive(c):
			hit0 = true
			break
	return hit0


## Any of a formation alive and still in its mass (the walk: the first found).
static func massed(sw, b: Dictionary) -> bool:
	if on(sw):
		return _core.blob_massed(bi_of(b))
	var hit0 := false
	for c in b["creatures"]:
		if Swarm.balive(c) and not Swarm.bdet(c):
			hit0 = true
			break
	return hit0


## The same for several formations, T_N a formation. Only with on(sw).
static func tallies(bis: PackedInt32Array) -> PackedInt32Array:
	return _core.blobs_tally(bis)


## A formation's living of those kinds (0 all) as ids, in its own order. Only with on(sw).
static func blob_alive_ids(bi: int, kinds: int) -> PackedInt32Array:
	return _core.blob_alive_ids(bi, kinds)


## The sum of where a formation's living broken-off ones stand. Only with on(sw).
static func hunt_sum(bi: int) -> Vector3:
	return _core.blob_hunt_sum(bi)


## A formation's living within r (flat) of `at`, one in the mass counted at the formation's bp. Only with on(sw).
static func blob_near(bi: int, bp: Vector3, at: Vector3, r: float) -> int:
	return _core.blob_near(bi, bp, at, r)


## The least of that distance over its living (INF none). Only with on(sw).
static func blob_nearest_d(bi: int, bp: Vector3, at: Vector3) -> float:
	return _core.blob_nearest_d(bi, bp, at)


## Any of a formation alive. Only with on(sw).
static func blob_live(bi: int) -> bool:
	return _core.blob_live(bi)


## Any of a formation alive and still in its mass. Only with on(sw).
static func blob_massed(bi: int) -> bool:
	return _core.blob_massed(bi)


## Swarm.awake_count: the living of every formation not asleep.
static func awake_count(sw) -> int:
	var t0 := Hitch.ts()  # (--cpuprof: scan.awake_count)
	var n: int = _awake_count(sw)
	Hitch.lap_s("scan.awake_count", t0)
	return n


static func _awake_count(sw) -> int:
	if not on(sw):
		return sw.awake_count()
	var aw := PackedByteArray()
	var bl: Array = sw.blobs
	aw.resize(bl.size())
	for i in bl.size():
		aw[i] = 0 if bl[i].get("asleep", false) else 1
	return _core.awake_count(aw)
