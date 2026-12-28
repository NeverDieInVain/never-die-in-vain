extends RefCounted
## THE MISSILE SEEKER'S FAR LOOK (a modder 2026-12-23: "distant BETA still being simulated as part of a group cannot be locked
## onto, even when they're visible and within the configured lock range"). MissileLock looks through Swarm._active (the ones
## broken off, MAX_ACTIVE at most); this looks through everything else a missile may be sent at: the BETA still in their
## formation's mass (nothing breaks off further than Swarm.ACTIVE_R from a pilot, and past the cap not even there) and the ones
## left dormant. Read only: nobody is broken off or woken for a lock.
##
## COST: no walk over every BETA. The swarm's own draw chunks (blobs' "chunks": one kind, CHUNK m square) are the index:
## formations, then chunks, outside the cone or the range are passed over whole; the rest are looked through best class first,
## the nearest chunk first, and it stops as soon as no chunk left could hold a better one. At most UNITS looks a tick (a look: one
## BETA; a line of sight costs RAY of them): a bigger look goes on over the next ticks. Nothing runs unless a launcher's armed.
##
## SIGHT: unlike the broken-off ones (locked through a ridge, as before) these must be in sight over the ground and THE SEAWALL's
## concrete: one line for each SEE_CELL m square of ground, kept SEE_HOLD s.

const UNITS := 250
const RAY := 60
const SEE_CELL := 64.0
const SEE_HOLD := 1.0
const SEE_STEP := 25.0  # (m between a line of sight's ground samples, SEE_N at most)
const SEE_N := 64
const NEAR := 20.0  # (m: MissileLock's own least)

var busy := false
var best = null  # (the best found: a BETA's record)
var best_id := -1
var best_kind := 0
var best_k := INF  # (its score, lower first: the locks already on it x 1000, its class's rank x 10, its share of the range)
var looks := 0  # (this look's units so far: --mllog)

var _eye := Vector3.ZERO
var _dir := Vector3.FORWARD
var _cosc := 1.0
var _rng := 1.0
var _hx := 0.0  # (the sight line's heading, flat, and the cone's half-width round it)
var _hz := -1.0
var _az := PI
var _cosa := -1.0
var _rank := PackedInt32Array()
var _have := {}  # id -> locks on it already
var _most := 1
var _stage := 0  # 0 the formations, 1 their chunks, 2 the dormant
var _i := 0
var _j := 0
var _chs: Array = []  # [chunk, formation]
var _order := PackedFloat64Array()  # (each: its lowest score x 1000, floored, x 65536 + its place in _chs: sorted natively)
var _seen := {}  # Vector2i -> bool
var _seen_at := Vector3.INF
var _seen_t := -100.0


## A new look from `eye` down `dir`. `have`: the locks already made (id -> how many), `most` on one. `k`: the score to beat (the
## best of the broken-off ones, INF none).
func start(eye: Vector3, dir: Vector3, cone_deg: float, rng: float, rank: PackedInt32Array, have: Dictionary, most: int, k: float) -> void:
	_eye = eye
	_dir = dir
	_rng = maxf(rng, 1.0)
	_rank = rank
	_have = have
	_most = most
	var a := deg_to_rad(cone_deg)
	_cosc = cos(a)
	var flat := Vector2(dir.x, dir.z).length()
	_az = PI  # (looking steeply up or down: no telling by the heading alone)
	_cosa = -1.0
	if flat > 0.05 and a + absf(asin(clampf(dir.y, -1.0, 1.0))) < 1.4:
		_hx = dir.x / flat
		_hz = dir.z / flat
		_az = asin(minf(sin(a) / flat, 1.0))
		_cosa = cos(_az)
	best = null
	best_id = -1
	best_k = k
	looks = 0
	_stage = 0
	_i = 0
	_j = 0
	_chs.clear()
	_order.clear()
	var now := Time.get_ticks_msec() / 1000.0
	if now - _seen_t > SEE_HOLD or _seen_at.distance_squared_to(eye) > 400.0:
		_seen.clear()
		_seen_t = now
		_seen_at = eye
	busy = true


func stop() -> void:
	busy = false
	best = null
	_chs.clear()


## Up to `units` looks more. True once it's done (best: what it found, null nothing better).
func step(sw: Swarm, units := UNITS) -> bool:
	if not busy:
		return true
	var left := units
	if _stage == 0:
		left = _gather(sw, left)
	if _stage == 1:
		left = _chunks(sw, left)
	if _stage == 2:
		left = _dormants(sw, left)
	looks += units - left
	if _stage == 3:
		busy = false
		_chs.clear()
	return not busy


## Could a square of ground this far off the eye (its middle x, z; its reach r) have any of the cone in it?
func _in_view(x: float, z: float, r: float) -> bool:
	var d := sqrt(x * x + z * z)
	if d - r > _rng:
		return false
	if d <= r or _az >= PI:
		return true
	return acos(clampf((x * _hx + z * _hz) / d, -1.0, 1.0)) <= _az + asin(r / d)


func _gather(sw: Swarm, left: int) -> int:
	var bl := sw.blobs
	while _i < bl.size() and left > 0:
		var b: Dictionary = bl[_i]
		_i += 1
		left -= 2
		if (b.get("asleep", false) and not sw.fall_b.has(_i - 1)) or b.get("gone", false) or b.get("hidden", false) or b.get("lurk", false):
			continue  # (not simulated at all, or on nobody's sensors yet)
		var bp: Vector3 = b["pos"]
		var ox := bp.x - _eye.x
		var oz := bp.z - _eye.z
		if not _in_view(ox, oz, float(b["er"]) + 30.0):
			continue
		var chunks: Dictionary = b["chunks"]
		for key in chunks:
			var ch: Dictionary = chunks[key]
			left -= 1
			if (ch["list"] as Array).is_empty() or ch.get("np", false):
				continue
			var r: Rect2 = ch["rect"]
			var x0 := ox + r.position.x
			var z0 := oz + r.position.y
			if not _in_view(x0 + r.size.x * 0.5, z0 + r.size.y * 0.5, r.size.length() * 0.5):
				continue
			var nx := clampf(0.0, x0, x0 + r.size.x)
			var nz := clampf(0.0, z0, z0 + r.size.y)
			var lo := _rank[sw._ki[(ch["list"] as Array)[0]["id"]]] * 10.0 + sqrt(nx * nx + nz * nz) / _rng
			if lo >= best_k or _chs.size() >= 65536:
				continue
			_order.append(floorf(lo * 1000.0) * 65536.0 + _chs.size())
			_chs.append([ch, b])
	if _i >= bl.size():
		_order.sort()
		_stage = 1
		_i = 0
	return left


func _chunks(sw: Swarm, left: int) -> int:
	while _i < _order.size():
		if left <= 0:
			return left
		var o := _order[_i]
		if floorf(o / 65536.0) / 1000.0 >= best_k:
			break  # (none of the rest can beat it)
		var e: Array = _chs[int(fmod(o, 65536.0))]
		var ch: Dictionary = e[0]
		var b: Dictionary = e[1]
		var list: Array = ch["list"]
		var k: int = sw._ki[list[0]["id"]] if not list.is_empty() else 0  # (a chunk holds one kind)
		var base := _rank[k] * 10.0
		var bp: Vector3 = b["pos"]
		var ox := bp.x - _eye.x
		var oz := bp.z - _eye.z
		var det := sw._det
		var al := sw._alive
		var off := sw._off
		var far2 := _far2(base)
		var n := list.size()
		while _j < n and left > 0:
			var c: Dictionary = list[_j]
			_j += 1
			left -= 1
			var id: int = c["id"]
			if det[id] != 0 or al[id] == 0:
				continue  # (broken off: MissileLock's own scan, or the dormant below)
			var x := ox + off[id].x
			var z := oz + off[id].z
			var d2 := x * x + z * z
			if d2 > far2 or x * _hx + z * _hz < _cosa * sqrt(d2):
				continue
			var was := best_k
			left -= _try(c, id, k, base, Vector3(_eye.x + x, 0.0, _eye.z + z))
			if best_k < was:
				far2 = _far2(base)
		if _j < n:
			return left
		_j = 0
		_i += 1
	_stage = 2
	_i = 0
	_j = 0
	return left


## The ones broken off once and left where they stood (the host's: a guest is told of those near it, its Swarm._active).
func _dormants(sw: Swarm, left: int) -> int:
	var dm := sw._dormant
	while _i < dm.size():
		if left <= 0:
			return left
		var c: Dictionary = dm[_i]
		_i += 1
		left -= 1
		var id: int = c["id"]
		if sw._alive[id] == 0:
			continue
		var k: int = sw._ki[id]
		var base := _rank[k] * 10.0
		var p := sw._pos[id]
		var x := p.x - _eye.x
		var z := p.z - _eye.z
		var d2 := x * x + z * z
		if d2 > _far2(base) or x * _hx + z * _hz < _cosa * sqrt(d2) or sw.blobs[sw._bl[id]].get("asleep", false):
			continue
		left -= _try(c, id, k, base, p)
	_stage = 3
	return left


## How far off one of a class (its score's base) may be and still beat the best, squared.
func _far2(base: float) -> float:
	var r := clampf((best_k - base) * _rng, 0.0, _rng)
	return r * r


## One inside the heading: the whole test, its line of sight last; the best so far if it passes. Returns the looks it cost.
func _try(c: Dictionary, id: int, k: int, base: float, at: Vector3) -> int:
	var got := int(_have.get(id, 0))
	if got >= _most:
		return 0
	at.y = Terrain.height(at.x, at.z) + float(Swarm._HALF_H[Swarm.KIND_OF[k]]) + (0.0 if Game.swarm.fall_b.is_empty() else Game.swarm.fall_y(c))
	var rel := at - _eye
	var l := rel.length()
	if l > _rng or l < NEAR or rel.dot(_dir) < _cosc * l:
		return 2
	var s := got * 1000.0 + base + l / _rng
	if s >= best_k:
		return 2
	var key := Vector2i(floori(at.x / SEE_CELL), floori(at.z / SEE_CELL))
	var see = _seen.get(key)
	var cost := 2
	if see == null:
		see = sight(_eye, at)
		_seen[key] = see
		cost = RAY
	if see:
		best = c
		best_id = id
		best_kind = k
		best_k = s
	return cost


## A clear line from a to b over the ground, THE SEAWALL's concrete and a Hive's spire (the last SEE_STEP / 2 m let off).
static func sight(a: Vector3, b: Vector3) -> bool:
	if SeawallSite.current != null and is_instance_valid(SeawallSite.current) and SeawallSite.current.cut(a, b) >= 0.0:
		return false
	if HiveSpireShape.hides(a, b):
		return false
	var n := clampi(int(a.distance_to(b) / SEE_STEP), 4, SEE_N)
	for i in range(1, n):
		var p := a.lerp(b, float(i) / n)
		if Terrain.height(p.x, p.z) > p.y:
			return false
	return true
