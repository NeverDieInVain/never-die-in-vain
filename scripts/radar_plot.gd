class_name RadarPlot
extends RefCounted
## The minimap's BETA picture (hud.gd _radar draws it, top right, north up):
##   a herd in formation is one merged red mass: the swarm's chunk cells (each formation's
##   creatures in CHUNK-sized cells) summed into a coarse world grid around the pilot, each
##   occupied cell a filled red disc sized by its count, so neighbours run together into a blob
##   that grows and shrinks with the mass;
##   BETA broken off the herd (the active ones: near the wing, fighting) are single red dots.
## Cheap by construction: rebuilt at REBUILD_HZ, never per frame; chunk head-counts are refreshed
## a slice at a time (RECOUNT_PER chunks a rebuild, a full pass every few seconds); every array
## is allocated once. Drawing walks the prepared arrays only.
## DRAWING (2026-10-13): the mass discs and the dots are two MultiMeshes (mm_mass, mm_dots) whose
## instances carry the world x, z (and the disc's fullness) in their custom data, written here at
## the rebuild; the projection onto the radar (or the tactical map) is done on the GPU by
## shaders/radar_mass.gdshader. So the HUD's redraw costs the same with 1 creature or 10 000: one
## draw call each, nothing walked per redraw.

const REBUILD_HZ := 4.0
const CELL := 400.0  # m: the mass grid (the radar shows 12 km at ~126 m a pixel: ~3 px a cell)
const GRID := 64  # cells a side, centred on the pilot (25.6 km: the whole radar disc)
const MAX_MASS := 900  # discs drawn
const MAX_DOTS := 400  # individuals drawn (the swarm caps its active ones at 320)
const RECOUNT_PER := 6  # chunk head-counts refreshed a frame (a full pass every few seconds)
const FULL := 40.0  # a cell with this many reads as solid

var _acc := 1.0
var _cells := PackedInt32Array()
var _touched := PackedInt32Array()  # which cells got counts this rebuild (to clear only those)
var _n_touched := 0
var mass_pos := PackedVector2Array()  # world x, z of each mass disc
var mass_k := PackedFloat32Array()  # 0..1 how full
var mass_n := 0
var dot_pos := PackedVector2Array()
var dot_n := 0
var _chunks: Array = []  # every formation chunk (its Dictionary), in the order of the arrays below
var _ch_bi := PackedInt32Array()  # its formation (blob index)
var _ch_off := PackedVector2Array()  # its centre in formation space (x, z)
var _ch_n := PackedInt32Array()  # its last head-count
var _ch_rect: Array[Rect2] = []  # its rect in formation space (the map's outlines)
var _bpos := PackedVector2Array()  # each formation's x, z this rebuild
var _bsleep := PackedByteArray()
var _blob_n := -1
var _next := 0
var _counted := false
var prof_us := 0  # (tests: the last rebuild's cost)
var rev := 0  # +1 each rebuild
## The GPU side: one instance per mass disc / per dot (INSTANCE_CUSTOM = world x, world z, k, kind),
## the identity transform; a unit quad (-1..1) the shader scales and places.
var mm_mass := MultiMesh.new()
var mm_dots := MultiMesh.new()
var _mbuf := PackedFloat32Array()
var _dbuf := PackedFloat32Array()
## FSR 2 / TAA is on (main._apply_quality). The engine then swaps a MultiMesh's buffer for one twice the size at the first send and
## leaves its 2D drawing on the old one: no BETA on the radar or the map for the rest of the mission (NDIV-9T). Later sends go to the
## buffer's two halves in turn, and 2D only ever draws the first. So with it on every rebuild starts from a new buffer (_send).
static var motion := false
var _doubled := true  # the buffers may still be the double ones: one more new pair once it's off
const STRIDE := 12  # floats an instance: a 2D transform (8) and the custom data (4)
## Each formation's extent this rebuild (the tactical map's herd outlines): the union of its live
## chunks' rects in world x, z (size 0 = nothing live). Only kept while `want_extents` (the map is up).
var want_extents := false
var blob_ext: Array[Rect2] = []
var blob_live := PackedInt32Array()  # (and each one's head-count still in the mass)
## The Destroyer-class charging (its run's speed over 8 m/s), also only while `want_extents`: x, z,
## yaw, speed each (the map's charge lines).
var charges := PackedFloat32Array()
var charge_n := 0


func _init() -> void:
	_cells.resize(GRID * GRID)
	_touched.resize(GRID * GRID)
	mass_pos.resize(MAX_MASS)
	mass_k.resize(MAX_MASS)
	dot_pos.resize(MAX_DOTS)
	var quad := ArrayMesh.new()
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = PackedVector2Array([Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)])
	arr[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
	arr[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
	quad.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	for m in [[mm_mass, _mbuf, MAX_MASS, 0.0], [mm_dots, _dbuf, MAX_DOTS, 1.0]]:
		var mm: MultiMesh = m[0]
		mm.transform_format = MultiMesh.TRANSFORM_2D
		mm.use_custom_data = true
		mm.mesh = quad
		mm.instance_count = int(m[2])
		mm.visible_instance_count = 0
		var buf: PackedFloat32Array = m[1]
		buf.resize(int(m[2]) * STRIDE)
		for i in int(m[2]):
			var o := i * STRIDE
			buf[o] = 1.0  # (the identity: x.x, y.y)
			buf[o + 5] = 1.0
			buf[o + 11] = m[3]  # the kind: 0 a mass disc, 1 a dot
	mm_mass.buffer = _mbuf
	mm_dots.buffer = _dbuf


func update(dt: float, centre: Vector3) -> void:
	var sw = Game.swarm
	if sw == null:
		return
	var blobs: Array = sw.blobs
	if blobs.size() != _blob_n:
		_index(blobs)
	_recount(_chunks.size() if not _counted else RECOUNT_PER)  # (a little every frame)
	_counted = true
	_acc += dt
	if _acc < 1.0 / REBUILD_HZ:
		return
	_acc = 0.0
	var t0 := Time.get_ticks_usec()
	# The mass: chunk head-counts into the grid round the pilot.
	for i in _n_touched:
		_cells[_touched[i]] = 0
	_n_touched = 0
	var gx0 := centre.x - CELL * GRID * 0.5
	var gz0 := centre.z - CELL * GRID * 0.5
	for bi in blobs.size():
		var b: Dictionary = blobs[bi]
		var bp: Vector3 = b["pos"]
		_bpos[bi] = Vector2(bp.x - gx0, bp.z - gz0)
		_bsleep[bi] = 1 if b.get("asleep", false) or b.get("hidden", false) else 0  # (not on anyone's sensors until it wakes; "hidden": SEARCH AND DESTROY's groups until found)
	if want_extents:
		blob_ext.resize(blobs.size())
		blob_ext.fill(Rect2())
		blob_live.resize(blobs.size())
		blob_live.fill(0)
	for j in _ch_n.size():
		var n := _ch_n[j]
		var bi := _ch_bi[j]
		if n <= 0 or _bsleep[bi] == 1:
			continue
		if want_extents:
			var r := Rect2(_ch_rect[j].position + _bpos[bi] + Vector2(gx0, gz0), _ch_rect[j].size)
			blob_ext[bi] = r if blob_ext[bi].size == Vector2.ZERO else blob_ext[bi].merge(r)
			blob_live[bi] += n
		var q := _bpos[bi] + _ch_off[j]
		var ix := floori(q.x / CELL)
		var iz := floori(q.y / CELL)
		if ix < 0 or iz < 0 or ix >= GRID or iz >= GRID:
			continue
		var k := iz * GRID + ix
		if _cells[k] == 0:
			_touched[_n_touched] = k
			_n_touched += 1
		_cells[k] += n
	mass_n = 0
	for i in _n_touched:
		if mass_n >= MAX_MASS:
			break
		var k := _touched[i]
		var mp := Vector2(gx0 + (k % GRID + 0.5) * CELL, gz0 + (k / GRID + 0.5) * CELL)
		var mk := clampf(float(_cells[k]) / FULL, 0.0, 1.0)
		mass_pos[mass_n] = mp
		mass_k[mass_n] = mk
		var o := mass_n * STRIDE + 8
		_mbuf[o] = mp.x
		_mbuf[o + 1] = mp.y
		_mbuf[o + 2] = mk
		mass_n += 1
	# The individuals: those broken off the mass.
	dot_n = 0
	charge_n = 0
	var al := Swarm._cur._alive  # (the store's arrays by id, read directly: an accessor call per BETA costs ~5x the old Dictionary read, perf 2026-12-08; every record here is a real one and nothing in this loop writes the arrays)
	var pa := Swarm._cur._pos
	for c in sw._active:
		if dot_n >= MAX_DOTS:
			break
		var id: int = c["id"]
		if al[id] == 0:
			continue
		var q: Vector3 = pa[id]
		if want_extents and Swarm.bkind(c) == "destroyer" and float(Swarm.bv_or(c, 0.0)) > 8.0:
			if charges.size() < (charge_n + 1) * 4:
				charges.resize((charge_n + 1) * 4 + 64)
			charges[charge_n * 4] = q.x
			charges[charge_n * 4 + 1] = q.z
			charges[charge_n * 4 + 2] = float(Swarm.byaw(c))
			charges[charge_n * 4 + 3] = float(Swarm.bv(c))
			charge_n += 1
		dot_pos[dot_n] = Vector2(q.x, q.z)
		var o := dot_n * STRIDE + 8
		_dbuf[o] = q.x
		_dbuf[o + 1] = q.z
		dot_n += 1
	_tunnels(centre)
	if _stress:
		_stress_fill(centre)
	_send()
	rev += 1
	prof_us = Time.get_ticks_usec() - t0


func _send() -> void:
	if motion or _doubled:
		_doubled = motion
		mm_mass.instance_count = 0  # (the same count again would be ignored)
		mm_mass.instance_count = MAX_MASS
		mm_dots.instance_count = 0
		mm_dots.instance_count = MAX_DOTS
	mm_mass.buffer = _mbuf
	mm_mass.visible_instance_count = mass_n
	mm_dots.buffer = _dbuf
	mm_dots.visible_instance_count = dot_n


## A Hive's own BETA (TunnelSwarm: not the surface's store): those on the pilot's level, not the passages over and under.
const TUN_R := 900.0
const TUN_DY := 45.0
func _tunnels(centre: Vector3) -> void:
	var ts := TunnelSwarm.live
	if not is_instance_valid(ts) or ts.nav == null or Terrain.interior == null:
		return
	for i in ts.n:
		if dot_n >= MAX_DOTS:
			return
		if ts.alive[i] == 0 or ts.released[i] == 0 or ts._stale[i] == 1 or ts.nav.a_mode[i] == TunnelNav.M_OFF:
			continue
		var q := ts.nav.a_pos[i]
		if absf(q.y - centre.y) > TUN_DY or absf(q.x - centre.x) > TUN_R or absf(q.z - centre.z) > TUN_R:
			continue
		dot_pos[dot_n] = Vector2(q.x, q.z)
		var o := dot_n * STRIDE + 8
		_dbuf[o] = q.x
		_dbuf[o + 1] = q.z
		dot_n += 1


## --radar-stress (tests): the radar's worst case, whatever the mission: MAX_MASS discs (a 30 x 30
## cell herd 2-14 km north of the pilot, its fullness varying) and MAX_DOTS dots round it.
var _stress := "--radar-stress" in OS.get_cmdline_user_args()


func _stress_fill(centre: Vector3) -> void:
	mass_n = 0
	for j in 30:
		for i in 30:
			if mass_n >= MAX_MASS:
				break
			mass_pos[mass_n] = Vector2(centre.x + (i - 15) * CELL, centre.z - 2000.0 - j * CELL)
			mass_k[mass_n] = 0.2 + 0.8 * absf(sin(i * 0.7 + j * 0.3))
			var o := mass_n * STRIDE + 8
			_mbuf[o] = mass_pos[mass_n].x
			_mbuf[o + 1] = mass_pos[mass_n].y
			_mbuf[o + 2] = mass_k[mass_n]
			mass_n += 1
	dot_n = 0
	for i in MAX_DOTS:
		var a := TAU * i / MAX_DOTS
		dot_pos[dot_n] = Vector2(centre.x + sin(a) * (1500.0 + 40.0 * (i % 7)), centre.z - cos(a) * (1500.0 + 40.0 * (i % 7)))
		var o := dot_n * STRIDE + 8
		_dbuf[o] = dot_pos[dot_n].x
		_dbuf[o + 1] = dot_pos[dot_n].y
		dot_n += 1


## Every formation chunk, once (and again if the swarm's formations change).
func _index(blobs: Array) -> void:
	_chunks.clear()
	var bis: Array[int] = []
	for bi in blobs.size():
		var chunks = blobs[bi].get("chunks")
		if chunks == null:
			continue
		for key in chunks:
			_chunks.append(chunks[key])
			bis.append(bi)
	_ch_bi.resize(_chunks.size())
	_ch_off.resize(_chunks.size())
	_ch_n.resize(_chunks.size())
	_ch_rect.resize(_chunks.size())
	for j in _chunks.size():
		var r: Rect2 = _chunks[j]["rect"]
		_ch_rect[j] = r
		_ch_bi[j] = bis[j]
		_ch_off[j] = r.get_center()
		_ch_n[j] = 0
	_blob_n = blobs.size()
	_bpos.resize(_blob_n)
	_bsleep.resize(_blob_n)
	_next = 0
	_counted = false


## Head-count the next `n` chunks: those still in the mass (alive, not broken off).
func _recount(n: int) -> void:
	var total := _chunks.size()
	if total == 0:
		return
	var al := Swarm._cur._alive  # (the store's arrays by id, read directly: an accessor call per BETA costs ~5x the old Dictionary read, perf 2026-12-08; every record here is a real one and nothing in this loop writes the arrays)
	var dt := Swarm._cur._det
	for i in mini(n, total):
		var ch: Dictionary = _chunks[_next]
		var cnt := 0
		for c in ch["list"]:
			var id: int = c["id"]
			if al[id] != 0 and dt[id] == 0:
				cnt += 1
		_ch_n[_next] = cnt
		_next = (_next + 1) % total
