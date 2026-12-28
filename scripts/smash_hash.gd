class_name SmashHash
extends RefCounted
## The client-side SMASH's lookup (GROUND DETAIL's items, FARM ITEMS' small ones; the Developer,
## 2026-10-13: the small cosmetic things a TSF just crushes, no damage, nothing networked). Every
## smashable item's world box in a hash of CELL m cells (each item in every cell its box touches), so
## a machine's query is the 1-4 cells under it and a handful of boxes: nothing scanned, nothing per
## frame but those few lookups. An item hit once is gone (never returned again).

const CELL := 24.0

var _lo := PackedVector3Array()
var _hi := PackedVector3Array()
var _tag := PackedInt32Array()
var _gone := PackedByteArray()
var _grid := {}  # Vector2i -> Array of ids
var n_gone := 0


func size() -> int:
	return _lo.size()


## An item's world box; tag: the layer's own (its kind, its slot...). Returns its id.
func add(box: AABB, tag: int) -> int:
	var id := _lo.size()
	_lo.append(box.position)
	_hi.append(box.end)
	_tag.append(tag)
	_gone.append(0)
	var c0 := Vector2i(floori(box.position.x / CELL), floori(box.position.z / CELL))
	var c1 := Vector2i(floori(box.end.x / CELL), floori(box.end.z / CELL))
	for cz in range(c0.y, c1.y + 1):
		for cx in range(c0.x, c1.x + 1):
			var k := Vector2i(cx, cz)
			var l = _grid.get(k)
			if l == null:
				l = []
				_grid[k] = l
			(l as Array).append(id)
	return id


## FROZEN (a layer's whole set at once: GroundDetail's 70-340 thousand items, from its build or the build
## cache): the boxes and a dense cell index over them, FCELL m cells, a CSR (each cell's ids are
## _f_ids[_f_off[c] .. _f_off[c + 1]]): made by a counting sort (no dictionary of arrays), packed arrays all
## through, so it goes into the build cache as it is and comes back with nothing to rebuild. add() after
## it still works (those go in the dictionary).
const FCELL := 48.0
var _f_off := PackedInt32Array()
var _f_ids := PackedInt32Array()
var _f_dim := PackedInt32Array([0, 0, 0, 0])  # x0, z0 (cells), width, height


## Every item at once (replaces what was there). Pure: a worker thread may run it.
func set_all(lo: PackedVector3Array, hi: PackedVector3Array, tag: PackedInt32Array) -> void:
	_lo = lo
	_hi = hi
	_tag = tag
	_gone = PackedByteArray()
	_gone.resize(lo.size())
	_grid = {}
	n_gone = 0
	var n := lo.size()
	if n == 0:
		_f_dim = PackedInt32Array([0, 0, 0, 0])
		_f_off = PackedInt32Array()
		_f_ids = PackedInt32Array()
		return
	var mn := Vector2(INF, INF)
	var mx := Vector2(-INF, -INF)
	for i in n:
		mn = Vector2(minf(mn.x, lo[i].x), minf(mn.y, lo[i].z))
		mx = Vector2(maxf(mx.x, hi[i].x), maxf(mx.y, hi[i].z))
	var x0 := floori(mn.x / FCELL)
	var z0 := floori(mn.y / FCELL)
	var w := floori(mx.x / FCELL) - x0 + 1
	var h := floori(mx.y / FCELL) - z0 + 1
	var cnt := PackedInt32Array()
	cnt.resize(w * h + 1)
	for i in n:
		var a := lo[i]
		var b := hi[i]
		var cx0 := floori(a.x / FCELL) - x0
		var cx1 := floori(b.x / FCELL) - x0
		for cz in range(floori(a.z / FCELL) - z0, floori(b.z / FCELL) - z0 + 1):
			for cx in range(cx0, cx1 + 1):
				cnt[cz * w + cx + 1] += 1
	for c in w * h:
		cnt[c + 1] += cnt[c]
	var fill := cnt.duplicate()
	var ids := PackedInt32Array()
	ids.resize(cnt[w * h])
	for i in n:
		var a := lo[i]
		var b := hi[i]
		var cx0 := floori(a.x / FCELL) - x0
		var cx1 := floori(b.x / FCELL) - x0
		for cz in range(floori(a.z / FCELL) - z0, floori(b.z / FCELL) - z0 + 1):
			for cx in range(cx0, cx1 + 1):
				var c := cz * w + cx
				ids[fill[c]] = i
				fill[c] += 1
	_f_off = cnt
	_f_ids = ids
	_f_dim = PackedInt32Array([x0, z0, w, h])


## The frozen set as packed arrays (for the build cache).
func frozen() -> Dictionary:
	return {"h_lo": _lo, "h_hi": _hi, "h_tag": _tag, "h_off": _f_off, "h_ids": _f_ids, "h_dim": _f_dim}


## Back from frozen() (nothing smashed yet).
func load_frozen(d: Dictionary) -> void:
	_lo = d["h_lo"]
	_hi = d["h_hi"]
	_tag = d["h_tag"]
	_f_off = d["h_off"]
	_f_ids = d["h_ids"]
	_f_dim = d["h_dim"]
	_gone = PackedByteArray()
	_gone.resize(_lo.size())
	_grid = {}
	n_gone = 0


## The items a TSF (feet at pos, r its reach either side, top tall) touches that weren't hit before:
## marked gone and returned. Skimming over an item's top (the feet above it) leaves it.
func hit(pos: Vector3, r: float, top: float) -> PackedInt32Array:
	var out := PackedInt32Array()
	if _f_dim[2] > 0:
		var w := _f_dim[2]
		var fx0 := maxi(floori((pos.x - r) / FCELL) - _f_dim[0], 0)
		var fx1 := mini(floori((pos.x + r) / FCELL) - _f_dim[0], w - 1)
		var fz0 := maxi(floori((pos.z - r) / FCELL) - _f_dim[1], 0)
		var fz1 := mini(floori((pos.z + r) / FCELL) - _f_dim[1], _f_dim[3] - 1)
		for cz in range(fz0, fz1 + 1):
			for cx in range(fx0, fx1 + 1):
				var c := cz * w + cx
				for k in range(_f_off[c], _f_off[c + 1]):
					var id := _f_ids[k]
					if _gone[id] != 0:
						continue
					var lo := _lo[id]
					var hi := _hi[id]
					if pos.y > hi.y - 0.2 or pos.y + top < lo.y:
						continue
					var dx := maxf(maxf(lo.x - pos.x, pos.x - hi.x), 0.0)
					var dz := maxf(maxf(lo.z - pos.z, pos.z - hi.z), 0.0)
					if dx * dx + dz * dz > r * r:
						continue
					_gone[id] = 1
					n_gone += 1
					out.append(id)
	if _grid.is_empty():
		return out
	var c0 := Vector2i(floori((pos.x - r) / CELL), floori((pos.z - r) / CELL))
	var c1 := Vector2i(floori((pos.x + r) / CELL), floori((pos.z + r) / CELL))
	for cz in range(c0.y, c1.y + 1):
		for cx in range(c0.x, c1.x + 1):
			var ids = _grid.get(Vector2i(cx, cz))
			if ids == null:
				continue
			for id: int in ids:
				if _gone[id] != 0:
					continue
				var lo := _lo[id]
				var hi := _hi[id]
				if pos.y > hi.y - 0.2 or pos.y + top < lo.y:
					continue
				var dx := maxf(maxf(lo.x - pos.x, pos.x - hi.x), 0.0)
				var dz := maxf(maxf(lo.z - pos.z, pos.z - hi.z), 0.0)
				if dx * dx + dz * dz > r * r:
					continue
				_gone[id] = 1
				n_gone += 1
				out.append(id)
	return out


func box(id: int) -> AABB:
	return AABB(_lo[id], _hi[id] - _lo[id])


func tag(id: int) -> int:
	return _tag[id]


# --- the effect -----------------------------------------------------------------------------------

static var _snd_t := 0  # (one crunch at a time: a fence line is a dozen items in a second)


## An item (its world box) crushed: rubble of its colour kicked along vel, dust, its sound (name,
## level dB, pitch: look = [colour, sound, dB, pitch]), the faintest jolt for a big one under the
## player's own machine (mine).
static func fx(b: AABB, look: Array, vel: Vector3, mine: bool) -> void:
	var size := maxf(maxf(b.size.x, b.size.z), b.size.y)
	var at := Vector3(b.get_center().x, b.position.y + b.size.y * 0.45, b.get_center().z)
	if Game.gore != null:
		Game.gore.rubble(at, minf(size, 3.0), look[0], vel)
	var me = Game.player
	var d := 0.0 if mine or me == null else (me.pos as Vector3).distance_to(at)
	var now := Time.get_ticks_msec()
	if Game.sfx != null and d < 500.0 and now >= _snd_t:
		_snd_t = now + 110
		Game.sfx.play(String(look[1]), float(look[2]) + clampf(size - 1.0, 0.0, 2.0) * 2.0, 0.1, d, float(look[3]))
	if mine and size > 1.6 and me != null:
		me.jolt.emit(clampf(0.06 + size * 0.03, 0.08, 0.16))  # (a big stone underfoot: felt, barely)
