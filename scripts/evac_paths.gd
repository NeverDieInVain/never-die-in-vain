class_name EvacPaths
extends RefCounted
## REFUGEE EXTRACTION's ground plan of a town (scripts/evac.gd): where people can walk and where
## buses can drive, from the zone's own props (every building's turned footprint, fences, trees,
## telegraph poles, the hard solids like cranes and oil tanks), its water, and its streets (the
## village lanes and town streets Props laid, the main road, the builder's roads). Two grids over the
## town (CELL m): WALK (walls kept WALK_CLEAR m off a crowd's centre line) and DRIVE (DRIVE_CLEAR m
## off a vehicle's), searched with Godot's AStarGrid2D (native), streets and roads cheaper than open
## ground so crowds and convoys keep to them. Paths are string-pulled (a straight run while nothing's
## in the way) to a few waypoints.
##   build(props, centre, half)      the grids (once, at the evacuation's setup; ~tens of ms)
##   walk_path(a, b) / drive_path(a, b)   world xz waypoints (a, b snapped onto open ground)
##   route(pts)                      a road out: driven round the buildings inside the grid, along
##                                   the zone's roads (the main road's curve, a builder road) outside it
##   open_spot(p, clear, drive, search)   the nearest point with that much open ground round it
## Everything is deterministic from the zone (same props, same answer on every machine).
## Debug: tools/sortie/evac_layout.gd draws each town's plan to a PNG and checks every path
## against the footprints.

const CELL := 3.0
const WALK_CLEAR := 2.5  # m kept between a crowd's centre line and a wall (the crowd's a column ~6 m wide)
const DRIVE_CLEAR := 3.6  # m between a bus's centre line and a wall
const TREE_WALK := 0.6
const TREE_DRIVE := 2.4
const ROAD_COST := 1.0  # a street / road cell
const OPEN_WALK := 1.7  # open ground (yards, fields) for people: they'd rather keep to the streets
const OPEN_DRIVE := 3.0  # and for a bus: much rather
const ROAD_KEEP := 45.0  # outside the grid, a leg whose ends are this near a road follows the road

var props
var origin := Vector2.ZERO
var n := 0
var wblk := PackedByteArray()  # 1 = no walking here
var dblk := PackedByteArray()  # 1 = no driving here
var road := PackedByteArray()  # 1 = a street or lane, 2 = a road (the main road, a builder road: over water it's a bridge)
var walk: AStarGrid2D
var drive: AStarGrid2D
var build_ms := 0
var _clear_w := PackedFloat32Array()  # (coarse, lazily) metres of open walking ground round each 2x2 cell block
var _clear_d := PackedFloat32Array()
var _roads: Array = []  # [PackedVector2Array polyline, half width] of the zone's roads (builder roads; the main road sampled)


func build(p_props, c: Vector2, half: float) -> void:
	var t0 := Time.get_ticks_msec()
	props = p_props
	n = int(ceil(half * 2.0 / CELL))
	origin = c - Vector2(half, half)
	wblk.resize(n * n)
	dblk.resize(n * n)
	road.resize(n * n)
	wblk.fill(0)
	dblk.fill(0)
	road.fill(0)
	_collect_roads(c, half)
	_mark_roads()
	_mark_water()
	if props != null:
		_mark_props()
	walk = _grid(wblk, OPEN_WALK)
	drive = _grid(dblk, OPEN_DRIVE)
	build_ms = Time.get_ticks_msec() - t0


## (THE EVACUATION'S CACHE, Evac.setup: perf 2026-11-21) What build() marked, to keep in the build cache...
func pack() -> Dictionary:
	return {"n": n, "origin": origin, "wblk": wblk, "dblk": dblk, "road": road, "roads": _roads}


## ...and the grids from it on a later load (the walking grid only: the roads out were planned when it was made, so no
## driving search is needed; dblk is kept for clearance() and blocked()).
func restore(p_props, d: Dictionary) -> void:
	var t0 := Time.get_ticks_msec()
	props = p_props
	n = int(d["n"])
	origin = d["origin"]
	wblk = d["wblk"]
	dblk = d["dblk"]
	road = d["road"]
	_roads = d["roads"]
	walk = _grid(wblk, OPEN_WALK)
	drive = null
	build_ms = Time.get_ticks_msec() - t0


# --- the grid ---

func inside(p: Vector2, margin := 0.0) -> bool:
	return p.x >= origin.x + margin and p.y >= origin.y + margin and p.x < origin.x + n * CELL - margin and p.y < origin.y + n * CELL - margin


func cell_of(p: Vector2) -> Vector2i:
	return Vector2i(clampi(floori((p.x - origin.x) / CELL), 0, n - 1), clampi(floori((p.y - origin.y) / CELL), 0, n - 1))


func centre_of(c: Vector2i) -> Vector2:
	return origin + Vector2((c.x + 0.5) * CELL, (c.y + 0.5) * CELL)


func blocked(p: Vector2, by_drive: bool) -> bool:
	if not inside(p):
		return false
	var c := cell_of(p)
	return (dblk if by_drive else wblk)[c.y * n + c.x] != 0


func on_road(p: Vector2) -> bool:
	if not inside(p):
		return false
	var c := cell_of(p)
	return road[c.y * n + c.x] != 0


func _grid(blk: PackedByteArray, open_cost: float) -> AStarGrid2D:
	var g := AStarGrid2D.new()
	g.region = Rect2i(0, 0, n, n)
	g.cell_size = Vector2(CELL, CELL)
	g.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	g.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	g.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	g.update()
	g.fill_weight_scale_region(Rect2i(0, 0, n, n), open_cost)
	# (in runs along each row, not cell by cell: perf 2026-11-21, 400,000 cells a grid in THE SEAWALL's Shiomi. The streets'
	# weight first, then the walls solid over it: the same grid as weighting only the open street cells)
	var rr := _runs(road)
	for i in range(0, rr.size(), 2):
		g.fill_weight_scale_region(Rect2i(rr[i] % n, rr[i] / n, rr[i + 1] - rr[i], 1), ROAD_COST)
	var br := _runs(blk)
	for i in range(0, br.size(), 2):
		g.fill_solid_region(Rect2i(br[i] % n, br[i] / n, br[i + 1] - br[i], 1), true)
	return g


## The runs of non-zero cells (values 1 and 2), as [start, end) cell indices, each within one row.
func _runs(a: PackedByteArray) -> PackedInt32Array:
	var out := PackedInt32Array()
	var total := n * n
	var k := 0
	var n1 := a.find(1, 0)
	var n2 := a.find(2, 0)
	while k < total:
		if n1 >= 0 and n1 < k:
			n1 = a.find(1, k)
		if n2 >= 0 and n2 < k:
			n2 = a.find(2, k)
		var st := n1 if n2 < 0 else (n2 if n1 < 0 else mini(n1, n2))
		if st < 0:
			break
		var en := a.find(0, st)
		if en < 0:
			en = total
		var r := st
		while r < en:
			var stop := mini(en, (r / n + 1) * n)
			out.append(r)
			out.append(stop)
			r = stop
		k = en
	return out


func _mark(i: int, j: int, w: bool, d: bool) -> void:
	if i < 0 or j < 0 or i >= n or j >= n:
		return
	var k := j * n + i
	if w:
		wblk[k] = 1
	if d:
		dblk[k] = 1


# --- what's in the way ---

func _mark_water() -> void:
	# (sampled every other cell: water edges are soft anyway)
	for j in range(0, n, 2):
		for i in range(0, n, 2):
			var q := centre_of(Vector2i(i, j)) + Vector2(CELL * 0.5, CELL * 0.5)
			if Terrain.zone_at(q.x, q.y).b > 0.3 or Terrain.water_depth(q.x, q.y) > 0.4:
				for dj in 2:
					for di in 2:
						if j + dj < n and i + di < n and road[(j + dj) * n + i + di] == 2:
							continue  # (a road over it: a bridge, a ford)
						if j + dj < n and i + di < n:
							road[(j + dj) * n + i + di] = 0
						_mark(i + di, j + dj, true, true)


func _mark_props() -> void:
	var lo := origin - Vector2(30, 30)
	var hi := origin + Vector2(n * CELL + 30, n * CELL + 30)
	var c0 := Vector2i(floori(lo.x / Props.TREE_CELL), floori(lo.y / Props.TREE_CELL))
	var c1 := Vector2i(floori(hi.x / Props.TREE_CELL), floori(hi.y / Props.TREE_CELL))
	var seen := {}
	for cz in range(c0.y, c1.y + 1):
		for cx in range(c0.x, c1.x + 1):
			for id in props._tree_grid.get(Vector2i(cx, cz), []):
				if seen.has(id) or props.broken[id] != 0:
					continue
				seen[id] = true
				var box: AABB = props.tree_solids[id]
				var ctr := box.get_center()
				if props.prop_hx[id] > 0.0:
					_fill_obb(Vector2(ctr.x, ctr.z), props.prop_hx[id], props.prop_hz[id], props.prop_yaw[id])
				else:
					var r: float = props.trunk_radius(id)
					_fill_disc(Vector2(ctr.x, ctr.z), r + TREE_WALK, true, false)
					_fill_disc(Vector2(ctr.x, ctr.z), r + TREE_DRIVE, false, true)
	# The hard props (a port's cranes and oil tanks; the quay and piers are decks: walked on).
	for box in props.solids:
		var bc: Vector3 = box.get_center()
		if box.end.y < Terrain.height(bc.x, bc.z) + 3.0:
			continue
		if box.end.x < lo.x or box.position.x > hi.x or box.end.z < lo.y or box.position.z > hi.y:
			continue
		_fill_rect(Vector2(box.position.x, box.position.z) - Vector2.ONE * WALK_CLEAR, Vector2(box.end.x, box.end.z) + Vector2.ONE * WALK_CLEAR, true, false)
		_fill_rect(Vector2(box.position.x, box.position.z) - Vector2.ONE * DRIVE_CLEAR, Vector2(box.end.x, box.end.z) + Vector2.ONE * DRIVE_CLEAR, false, true)


## A building's (or a fence panel's) turned footprint, grown by each grid's clearance.
func _fill_obb(c: Vector2, hx: float, hz: float, a: float) -> void:
	var e := maxf(hx, hz) * 1.415 + DRIVE_CLEAR
	var i0 := floori((c.x - e - origin.x) / CELL)
	var i1 := floori((c.x + e - origin.x) / CELL)
	var j0 := floori((c.y - e - origin.y) / CELL)
	var j1 := floori((c.y + e - origin.y) / CELL)
	if i1 < 0 or j1 < 0 or i0 >= n or j0 >= n:
		return
	var ca := cos(a)
	var sa := sin(a)
	for j in range(maxi(j0, 0), mini(j1, n - 1) + 1):
		for i in range(maxi(i0, 0), mini(i1, n - 1) + 1):
			var q := centre_of(Vector2i(i, j))
			var rx := q.x - c.x
			var rz := q.y - c.y
			var lx := absf(rx * ca - rz * sa) - hx
			var lz := absf(rx * sa + rz * ca) - hz
			var out := Vector2(maxf(lx, 0.0), maxf(lz, 0.0)).length()  # (from the footprint's edge)
			var k := j * n + i
			if out <= WALK_CLEAR:
				wblk[k] = 1
			if out <= DRIVE_CLEAR:
				dblk[k] = 1


func _fill_disc(c: Vector2, r: float, w: bool, d: bool) -> void:
	var i0 := floori((c.x - r - origin.x) / CELL)
	var i1 := floori((c.x + r - origin.x) / CELL)
	var j0 := floori((c.y - r - origin.y) / CELL)
	var j1 := floori((c.y + r - origin.y) / CELL)
	for j in range(maxi(j0, 0), mini(j1, n - 1) + 1):
		for i in range(maxi(i0, 0), mini(i1, n - 1) + 1):
			if centre_of(Vector2i(i, j)).distance_to(c) <= r + CELL * 0.5:
				_mark(i, j, w, d)


func _fill_rect(a: Vector2, b: Vector2, w: bool, d: bool) -> void:
	var ca := cell_of(a)
	var cb := cell_of(b)
	if not inside(a) and not inside(b) and (b.x < origin.x or a.x > origin.x + n * CELL or b.y < origin.y or a.y > origin.y + n * CELL):
		return
	for j in range(ca.y, cb.y + 1):
		for i in range(ca.x, cb.x + 1):
			_mark(i, j, w, d)


# --- the streets and roads ---

func _collect_roads(c: Vector2, half: float) -> void:
	var zd: Dictionary = Terrain.zone_data
	for f in zd.get("features", []):
		if String(f.get("type", "")) == "road":
			var pl := PackedVector2Array()
			for q in f["pts"]:
				pl.append(Vector2(float(q[0]), float(q[1])))
			_roads.append([pl, float(f.get("w", 8.0)) * 0.5])
	if zd.has("road"):
		# The main road (x = road_x(z)), sampled every 30 m where it's drawn, as far as anything could need.
		var rz: Array = zd.get("road_z", [-16000.0, 16000.0])
		var pl := PackedVector2Array()
		var z := maxf(float(rz[0]), -16000.0)
		while z <= minf(float(rz[1]), 16000.0):
			pl.append(Vector2(Terrain.road_x(z), z))
			z += 30.0
		if pl.size() > 1:
			_roads.append([pl, 5.0])


## The nearest point on the zone's roads (builder roads, the main road) to p within `search` m:
## [point, unit side normal, half width], or [] with none that near.
func road_near(p: Vector2, search := 600.0) -> Array:
	var best := search
	var out := []
	for rd in _roads:
		var pl: PackedVector2Array = rd[0]
		for i in pl.size() - 1:
			var a := pl[i]
			var ab := pl[i + 1] - a
			var l2 := ab.length_squared()
			if l2 < 0.01:
				continue
			var q := a + ab * clampf((p - a).dot(ab) / l2, 0.0, 1.0)
			var d := q.distance_to(p)
			if d < best:
				best = d
				var nrm := Vector2(-ab.y, ab.x).normalized()
				out = [q, nrm, float(rd[1])]
	return out


func _mark_roads() -> void:
	for rd in _roads:
		var pl: PackedVector2Array = rd[0]
		for i in pl.size() - 1:
			_mark_strip(pl[i], pl[i + 1], float(rd[1]) + 1.5, 2)
	if props != null:
		for ln in props.lanes:
			_mark_strip(ln[0], ln[1], float(ln[2]) * 0.5 + 1.0, 1)


func _mark_strip(a: Vector2, b: Vector2, hw: float, kind: int) -> void:
	var lo := Vector2(minf(a.x, b.x), minf(a.y, b.y)) - Vector2(hw, hw)
	var hi := Vector2(maxf(a.x, b.x), maxf(a.y, b.y)) + Vector2(hw, hw)
	if hi.x < origin.x or hi.y < origin.y or lo.x > origin.x + n * CELL or lo.y > origin.y + n * CELL:
		return
	var ca := cell_of(lo)
	var cb := cell_of(hi)
	var ab := b - a
	var l2 := maxf(ab.length_squared(), 0.001)
	for j in range(ca.y, cb.y + 1):
		for i in range(ca.x, cb.x + 1):
			var q := centre_of(Vector2i(i, j))
			var t := clampf((q - a).dot(ab) / l2, 0.0, 1.0)
			if q.distance_to(a + ab * t) <= hw:
				road[j * n + i] = maxi(road[j * n + i], kind)


# --- finding ground ---

## The nearest open cell to p (within max_r m), or p itself if there's none / it's outside the grid.
func snap(p: Vector2, by_drive: bool, max_r := 80.0) -> Vector2:
	if not inside(p):
		return p
	var blk := dblk if by_drive else wblk
	var c := cell_of(p)
	if blk[c.y * n + c.x] == 0:
		return p
	var best := Vector2.INF
	var bd := INF
	for r in range(1, int(max_r / CELL) + 1):
		for j in range(c.y - r, c.y + r + 1):
			for i in range(c.x - r, c.x + r + 1):
				if maxi(absi(i - c.x), absi(j - c.y)) != r or i < 0 or j < 0 or i >= n or j >= n:
					continue
				if blk[j * n + i] == 0:
					var q := centre_of(Vector2i(i, j))
					if q.distance_to(p) < bd:
						bd = q.distance_to(p)
						best = q
		if best != Vector2.INF:
			return best
	return p


## Metres of open ground round p (walking or driving), up to ~60 (coarse: 2 x 2 cells).
func clearance(p: Vector2, by_drive: bool) -> float:
	if not inside(p):
		return 60.0
	var cl := _clear_d if by_drive else _clear_w
	if cl.is_empty():
		cl = _clearance_field(dblk if by_drive else wblk)
		if by_drive:
			_clear_d = cl
		else:
			_clear_w = cl
	var m := (n + 1) / 2
	var c := cell_of(p)
	return cl[(c.y / 2) * m + c.x / 2]


## A chamfer distance field over the 2 x 2 blocks (a block is blocked if any of its cells is).
func _clearance_field(blk: PackedByteArray) -> PackedFloat32Array:
	var m := (n + 1) / 2
	var s := CELL * 2.0
	var d := PackedFloat32Array()
	d.resize(m * m)
	for j in m:
		for i in m:
			var b := false
			for dj in 2:
				for di in 2:
					var ii := i * 2 + di
					var jj := j * 2 + dj
					if ii < n and jj < n and blk[jj * n + ii] != 0:
						b = true
			d[j * m + i] = 0.0 if b else 60.0
	var dg := s * 1.4142
	for j in m:
		for i in m:
			var k := j * m + i
			var v := d[k]
			if v == 0.0:
				continue
			if i > 0:
				v = minf(v, d[k - 1] + s)
			if j > 0:
				v = minf(v, d[k - m] + s)
				if i > 0:
					v = minf(v, d[k - m - 1] + dg)
				if i < m - 1:
					v = minf(v, d[k - m + 1] + dg)
			d[k] = v
	for j in range(m - 1, -1, -1):
		for i in range(m - 1, -1, -1):
			var k := j * m + i
			var v := d[k]
			if v == 0.0:
				continue
			if i < m - 1:
				v = minf(v, d[k + 1] + s)
			if j < m - 1:
				v = minf(v, d[k + m] + s)
				if i < m - 1:
					v = minf(v, d[k + m + 1] + dg)
				if i > 0:
					v = minf(v, d[k + m - 1] + dg)
			d[k] = v
	return d


## The nearest point to p (within search m) with `clear` m of open ground round it (walking, or
## driving); the most open point found if none has that much.
func open_spot(p: Vector2, clear: float, by_drive: bool, search := 150.0) -> Vector2:
	if not inside(p):
		return p
	if clearance(p, by_drive) >= clear:
		return p
	var c := cell_of(p)
	var best := p
	var best_cl := clearance(p, by_drive)
	for r in range(1, int(search / (CELL * 2.0)) + 1):
		var found := Vector2.INF
		var fd := INF
		for j in range(c.y - r * 2, c.y + r * 2 + 1, 2):
			for i in range(c.x - r * 2, c.x + r * 2 + 1, 2):
				if maxi(absi(i - c.x), absi(j - c.y)) != r * 2 or i < 0 or j < 0 or i >= n or j >= n:
					continue
				var q := centre_of(Vector2i(i, j))
				var cl := clearance(q, by_drive)
				if cl >= clear and q.distance_to(p) < fd:
					fd = q.distance_to(p)
					found = q
				if cl > best_cl:
					best_cl = cl
					best = q
		if found != Vector2.INF:
			return found
	return best


# --- paths ---

func walk_path(a: Vector2, b: Vector2) -> PackedVector2Array:
	return _path(a, b, false)


func drive_path(a: Vector2, b: Vector2) -> PackedVector2Array:
	return _path(a, b, true)


func _path(a: Vector2, b: Vector2, by_drive: bool) -> PackedVector2Array:
	var g := drive if by_drive else walk
	var sa := snap(a, by_drive)
	var sb := snap(b, by_drive)
	var ca := cell_of(sa)
	var cb := cell_of(sb)
	if g == null or g.is_point_solid(ca) or g.is_point_solid(cb):
		return PackedVector2Array([a, b])
	var ids := g.get_id_path(ca, cb)
	if ids.is_empty():
		return PackedVector2Array([sa, sb])
	var out := PackedVector2Array([sa])
	var blk := dblk if by_drive else wblk
	var i := 0
	var last := ids.size() - 1
	while i < last:
		var j := mini(i + 48, last)
		while j > i + 1 and not _los(centre_of(ids[i]) if i > 0 else sa, centre_of(ids[j]), blk, not by_drive and _road_at(ids[i]) and _road_at(ids[j])):
			j -= 1
		i = j
		out.append(centre_of(ids[i]) if i < last else sb)
	return out


## On foot, nothing in the way from a to b (a crowd's straight run: no search).
func clear_walk(a: Vector2, b: Vector2) -> bool:
	return wblk.size() > 0 and _los(a, b, wblk)


## Nothing in the way from a to b (every metre checked)? keep_road: and on the street all the way
## (a crowd on a street keeps to it: no cutting across the yards between).
func _los(a: Vector2, b: Vector2, blk: PackedByteArray, keep_road := false) -> bool:
	var steps := maxi(1, ceili(a.distance_to(b) / 1.2))
	for k in steps + 1:
		var q := a.lerp(b, float(k) / steps)
		if inside(q):
			var c := cell_of(q)
			if blk[c.y * n + c.x] != 0 or (keep_road and road[c.y * n + c.x] == 0):
				return false
	return true


func _road_at(c: Vector2i) -> bool:
	return road[c.y * n + c.x] != 0


## A road out (pts: the authored points, the first where the vehicles start, the last the exit):
## driven round the buildings inside the grid; outside it each leg is found over the zone's own
## ground (country: an A* over the zone map that keeps to the roads, the main road, the builder
## roads, the villages' lanes, and only leaves them where it must, round the forest and the deep
## water). avoid / avoid_r: ground it may not use (the alt route: round the downed bridge).
## Returns the xz points.
func route(pts: PackedVector2Array, avoid := Vector2.INF, avoid_r := 0.0) -> PackedVector2Array:
	var out := PackedVector2Array()
	if pts.is_empty():
		return out
	var margin := CELL * 3.0
	for k in pts.size() - 1:
		var a := pts[k]
		var b := pts[k + 1]
		var seg := PackedVector2Array()
		var ina := inside(a, margin)
		var inb := inside(b, margin)
		if ina and inb:
			seg = drive_path(a, b)
		else:
			var cp := country(a, b, avoid, avoid_r)
			if cp.size() < 2:
				cp = follow(a, b)  # (no way over the ground: the old straight / along-a-road leg)
			if ina or inb:
				# Where the country path crosses the grid's edge: the streets inside, the country outside.
				var q := _edge_cross(cp, margin, ina)
				var qi: int = q[1]
				if ina:
					seg = drive_path(a, q[0])
					if seg[seg.size() - 1].distance_to(q[0]) > 1.0:
						seg.append(q[0])
					seg.append_array(cp.slice(qi + 1))
				else:
					seg = cp.slice(0, qi + 1)
					seg.append(q[0])
					seg.append_array(drive_path(q[0], b).slice(1))
			else:
				seg = cp
		if out.is_empty():
			out.append_array(seg)
		else:
			out.append_array(seg.slice(1))
	return _nudge(_dedupe(out))


## Where a path leaves the grid (from_start: walking it from its start; else walking it back from its
## end: where it comes in): [the point (on the edge, margin in), the index of the path point before
## it (from_start) / after it (not)].
func _edge_cross(pl: PackedVector2Array, margin: float, from_start: bool) -> Array:
	var n_pl := pl.size()
	for kk in n_pl - 1:
		var i := kk if from_start else n_pl - 1 - kk
		var j := i + 1 if from_start else i - 1
		var a := pl[i]
		var b := pl[j]
		if inside(b, margin):
			continue
		var q := a
		var steps := maxi(1, ceili(a.distance_to(b) / CELL))
		for s in steps + 1:
			var x := a.lerp(b, float(s) / steps)
			if not inside(x, margin):
				break
			q = x
		return [q, i if from_start else j]
	return [pl[n_pl - 1] if from_start else pl[0], n_pl - 1 if from_start else 0]


# --- the country: the zone's ground between the towns ---

const C_ROAD := 1.0  # a road (or a village lane): the convoys keep to them
const C_OPEN := 7.0  # fields, open ground: a bus can, but would much rather not
const C_FOREST := 60.0  # scaled by the zone map's forest: through the trees only if there's nothing else
const C_FORD := 90.0  # shallow water off a road (a ford)
const C_DEEP := 1.6  # m: deeper than this off a road (a bridge) is no way at all
const C_MARGIN := 1200.0  # m round the leg's ends the search may wander


## A leg across the zone (outside the town's grid): an A* over the zone map's cells (Terrain.CELL,
## ~31 m) weighted by what's there (C_*), the roads cheapest; then each point on a road laid onto the
## road's own line (its curve, its corners), and the straight runs thinned. Empty if there's no way.
func country(a: Vector2, b: Vector2, avoid := Vector2.INF, avoid_r := 0.0) -> PackedVector2Array:
	var cs: float = Terrain.CELL
	var hf: float = Terrain.HALF
	var lo := Vector2(minf(a.x, b.x), minf(a.y, b.y)) - Vector2.ONE * C_MARGIN
	var hi := Vector2(maxf(a.x, b.x), maxf(a.y, b.y)) + Vector2.ONE * C_MARGIN
	var i0 := clampi(floori((lo.x + hf) / cs), 0, Terrain.N - 1)
	var j0 := clampi(floori((lo.y + hf) / cs), 0, Terrain.N - 1)
	var i1 := clampi(ceili((hi.x + hf) / cs), 0, Terrain.N - 1)
	var j1 := clampi(ceili((hi.y + hf) / cs), 0, Terrain.N - 1)
	var w := i1 - i0 + 1
	var h := j1 - j0 + 1
	var org := Vector2(i0 * cs - hf, j0 * cs - hf)  # (cell (0, 0)'s centre)
	# The roads: each cell within reach of one, and which segment is nearest ([polyline, segment]).
	var lines: Array = []
	for rd in _roads:
		lines.append(rd[0])
	if props != null:
		for ln in props.lanes:
			lines.append(PackedVector2Array([ln[0], ln[1]]))
	var rd_d := PackedFloat32Array()
	rd_d.resize(w * h)
	rd_d.fill(INF)
	var rd_l := PackedInt32Array()
	rd_l.resize(w * h)
	var rd_s := PackedInt32Array()
	rd_s.resize(w * h)
	var reach := cs * 0.75
	for li in lines.size():
		var pl: PackedVector2Array = lines[li]
		for si in pl.size() - 1:
			var p0 := pl[si]
			var p1 := pl[si + 1]
			if maxf(p0.x, p1.x) < lo.x or minf(p0.x, p1.x) > hi.x or maxf(p0.y, p1.y) < lo.y or minf(p0.y, p1.y) > hi.y:
				continue
			var ab := p1 - p0
			var l2 := maxf(ab.length_squared(), 0.001)
			var ci0 := maxi(floori((minf(p0.x, p1.x) - reach - org.x) / cs), 0)
			var ci1 := mini(ceili((maxf(p0.x, p1.x) + reach - org.x) / cs), w - 1)
			var cj0 := maxi(floori((minf(p0.y, p1.y) - reach - org.y) / cs), 0)
			var cj1 := mini(ceili((maxf(p0.y, p1.y) + reach - org.y) / cs), h - 1)
			for j in range(cj0, cj1 + 1):
				for i in range(ci0, ci1 + 1):
					var q := org + Vector2(i * cs, j * cs)
					var t := clampf((q - p0).dot(ab) / l2, 0.0, 1.0)
					var d := q.distance_to(p0 + ab * t)
					var k := j * w + i
					if d <= reach and d < rd_d[k]:
						rd_d[k] = d
						rd_l[k] = li
						rd_s[k] = si
	var g := AStarGrid2D.new()
	g.region = Rect2i(0, 0, w, h)
	g.cell_size = Vector2(cs, cs)
	g.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	g.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	g.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	g.update()
	var ca := Vector2i(clampi(roundi((a.x - org.x) / cs), 0, w - 1), clampi(roundi((a.y - org.y) / cs), 0, h - 1))
	var cb := Vector2i(clampi(roundi((b.x - org.x) / cs), 0, w - 1), clampi(roundi((b.y - org.y) / cs), 0, h - 1))
	for j in h:
		for i in w:
			var k := j * w + i
			var q := org + Vector2(i * cs, j * cs)
			if avoid != Vector2.INF and q.distance_to(avoid) < avoid_r:
				g.set_point_solid(Vector2i(i, j), true)
				continue
			if rd_d[k] < INF:
				g.set_point_weight_scale(Vector2i(i, j), C_ROAD)
				continue
			var z: Color = Terrain.zone_at(q.x, q.y)
			var wet: float = Terrain.water_depth(q.x, q.y) if z.b > 0.05 else 0.0
			if wet > C_DEEP or (z.b > 0.6 and wet > 0.4):
				g.set_point_solid(Vector2i(i, j), true)
			elif wet > 0.3 or z.b > 0.3:
				g.set_point_weight_scale(Vector2i(i, j), C_FORD)
			else:
				g.set_point_weight_scale(Vector2i(i, j), C_OPEN + C_FOREST * z.a)
	g.set_point_solid(ca, false)
	g.set_point_solid(cb, false)
	var ids := g.get_id_path(ca, cb)
	if ids.is_empty():
		return PackedVector2Array()
	# Onto the roads' own lines: a road cell's point is laid on its segment, and where two in a row lie
	# on different segments of one line, the corners between go in too.
	var out := PackedVector2Array([a])
	var last_l := -1
	var last_s := -1
	for c in ids:
		var k := c.y * w + c.x
		var q := org + Vector2(c.x * cs, c.y * cs)
		if rd_d[k] < INF:
			var pl: PackedVector2Array = lines[rd_l[k]]
			var si := rd_s[k]
			var p0 := pl[si]
			var ab := pl[si + 1] - p0
			var on := p0 + ab * clampf((q - p0).dot(ab) / maxf(ab.length_squared(), 0.001), 0.0, 1.0)
			if rd_l[k] == last_l and si != last_s and absi(si - last_s) <= 8:
				var st := 1 if si > last_s else -1
				var v := last_s + (1 if st > 0 else 0)
				while v != si + (1 if st > 0 else 0):
					out.append(pl[v])
					v += st
			out.append(on)
			last_l = rd_l[k]
			last_s = si
		else:
			out.append(q)
			last_l = -1
			last_s = -1
	out.append(b)
	return _thin(_dedupe(out))


## Straight runs thinned: a point dropped when the line from the one before to the one after passes
## within a metre of it.
static func _thin(pl: PackedVector2Array) -> PackedVector2Array:
	if pl.size() < 3:
		return pl
	var out := PackedVector2Array([pl[0]])
	for i in range(1, pl.size() - 1):
		var a := out[out.size() - 1]
		var b := pl[i + 1]
		var ab := b - a
		var t := clampf((pl[i] - a).dot(ab) / maxf(ab.length_squared(), 0.001), 0.0, 1.0)
		if pl[i].distance_to(a + ab * t) > 1.0 or a.distance_to(pl[i]) > 250.0:
			out.append(pl[i])
	out.append(pl[pl.size() - 1])
	return out


## Outside the grid: along a road if both ends are on (near) the same one, else straight (every
## 100 m, so the ground's shape can be read along it).
func follow(a: Vector2, b: Vector2) -> PackedVector2Array:
	for rd in _roads:
		var pl: PackedVector2Array = rd[0]
		var pa := _project(pl, a)
		var pb := _project(pl, b)
		if pa[1] > ROAD_KEEP or pb[1] > ROAD_KEEP:
			continue
		var out := PackedVector2Array([a])
		var ia := int(pa[2])
		var ib := int(pb[2])
		if ia < ib:
			for i in range(ia + 1, ib + 1):
				out.append(pl[i])
		elif ia > ib:
			for i in range(ia, ib, -1):
				out.append(pl[i])
		out.append(b)
		return _dedupe(out)
	var out := PackedVector2Array([a])
	var steps := maxi(1, ceili(a.distance_to(b) / 100.0))
	for s in range(1, steps + 1):
		out.append(a.lerp(b, float(s) / steps))
	return out


## The nearest point of a polyline to p: [point, distance, the segment's index].
static func _project(pl: PackedVector2Array, p: Vector2) -> Array:
	var best := [pl[0], INF, 0]
	for i in pl.size() - 1:
		var a := pl[i]
		var ab := pl[i + 1] - a
		var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.001), 0.0, 1.0)
		var q := a + ab * t
		var d := q.distance_to(p)
		if d < float(best[1]):
			best = [q, d, i]
	return best


static func _dedupe(pl: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for q in pl:
		if out.is_empty() or out[out.size() - 1].distance_to(q) > 2.0:
			out.append(q)
	return out


## Along a polyline: the point `d` m from its start, and the heading there ([Vector2, Vector2 dir]).
static func along(pl: PackedVector2Array, d: float) -> Array:
	var acc := 0.0
	for i in pl.size() - 1:
		var seg := pl[i + 1] - pl[i]
		var l := seg.length()
		if l > 0.001 and acc + l >= d:
			return [pl[i] + seg / l * (d - acc), seg / l]
		acc += l
	var dir := (pl[pl.size() - 1] - pl[pl.size() - 2]).normalized() if pl.size() > 1 else Vector2(0, -1)
	return [pl[pl.size() - 1], dir]


## Is a vehicle-sized spot free of every prop (anywhere on the map, the grid or not)?
func spot_clear(p: Vector2, r: float) -> bool:
	if inside(p) and clearance(p, true) < r:
		return false
	if props == null:
		return true
	var y := Terrain.height(p.x, p.y)
	return props.hits(Vector3(p.x, y, p.y), r, 6.0).is_empty() and Terrain.water_depth(p.x, p.y) < 0.3 and Terrain.zone_at(p.x, p.y).b < 0.3


## A town's evacuation laid out on its real ground (Evac.setup; tools/sortie/evac_layout.gd draws it).
## town: the evac block's places as [x, z] (c, r, muster, lot, districts, routes, trapped, exit);
## convoys / per: how many convoys, vehicles in each. Returns (xz Vector2s):
##   muster   the square: the nearest point with MUSTER_CLEAR m open all round the authored one
##   lot      where the queue starts (the authored lot, on drivable ground)
##   routes   name -> PackedVector2Array, from the lot, round the buildings, then along the roads
##   queue    [[pos, dir], ...] per convoy: [convoy 0 (the first away) .. the last], each a row of
##            `per` spots across the road out, the first convoy furthest down it, the last at the lot
##   queue_d  per convoy: its distance down the main route (where its vehicles join it)
##   districts, trapped   where crowds start (open street ground in each district)
##   ammo     the ammunition truck: ~650 m down the road out, off it, on clear ground
const MUSTER_CLEAR := 13.0
const QUEUE_ROW := 15.0
const QUEUE_SIDE := 9.0
const QUEUE_HEAD := 14.0
const BRIDGE_AVOID := 160.0  # m round the bridge the alt route keeps off


func plan(town: Dictionary, convoys: int, per: int) -> Dictionary:
	var v2 := func(q) -> Vector2: return Vector2(float(q[0]), float(q[1]))
	var c: Vector2 = v2.call(town.get("c", [0, 0]))
	var out := {}
	out["muster"] = open_spot(v2.call(town.get("muster", town["c"])), MUSTER_CLEAR, false, 170.0)
	var lot: Vector2 = snap(v2.call(town.get("lot", town["c"])), true)
	out["lot"] = lot
	var routes := {}
	for rn in town.get("routes", {}):
		var pts := PackedVector2Array([lot])
		var src: Array = town["routes"][rn]
		for q in range(1, src.size()):
			pts.append(v2.call(src[q]))
		# (the alt route: the detour round the bridge, wherever the bridge is down)
		var avoid: Vector2 = v2.call(town["bridge"]) if rn == "alt" and town.has("bridge") else Vector2.INF
		routes[rn] = route(pts, avoid, BRIDGE_AVOID)
	if not routes.has("main"):
		routes["main"] = route(PackedVector2Array([lot, v2.call(town.get("exit", town["c"]))]))
	out["routes"] = routes
	var main: PackedVector2Array = routes["main"]
	var queue := []
	var qd := []
	for i in convoys:
		var d := QUEUE_HEAD + float(convoys - 1 - i) * QUEUE_ROW
		var at: Array = along(main, d)
		var p: Vector2 = at[0]
		var dir: Vector2 = at[1]
		var right := Vector2(-dir.y, dir.x)
		var row := []
		for j in per:
			var off := (float(j) - (per - 1) * 0.5) * QUEUE_SIDE
			var spot := p + right * off
			for cand in [p + right * off, p + right * off * 0.5, p + right * off * 1.4, p + right * (off + 4.0), p + right * (off - 4.0)]:
				if spot_clear(cand, 3.0):
					spot = cand
					break
			row.append([spot, dir])
		queue.append(row)
		qd.append(d)
	out["queue"] = queue
	out["queue_d"] = qd
	# The districts: where people live. Each authored district's nearest houses, and the street in
	# front of them (a crowd comes out of its street, not out of a field).
	var ds := []
	for q in town.get("districts", []):
		ds.append(_district(v2.call(q), c, float(town.get("r", 300.0)), ds))
	if ds.is_empty():
		ds.append(open_spot(c, 5.0, false, 90.0))
	out["districts"] = ds
	out["trapped"] = _district(v2.call(town.get("trapped", town["c"])), c, float(town.get("r", 300.0)), ds)
	# The ammunition truck: ~650 m down the road out, 80 m off it (not in a charge's path down the road).
	var am: Array = along(main, 650.0)
	var ar := Vector2(-(am[1] as Vector2).y, (am[1] as Vector2).x)
	var ammo: Vector2 = am[0] + ar * 80.0
	for k in [80.0, 60.0, -80.0, 110.0, -60.0, 40.0, -110.0, 140.0]:
		var cand: Vector2 = am[0] + ar * k
		if spot_clear(cand, 6.0):
			ammo = cand
			break
	out["ammo"] = ammo
	return out


## A district's crowd start: the street in front of the nearest homes to the authored point (not
## within 60 m of another district's), else the nearest open ground.
const HOMES := [Props.KIND_HOUSE1, Props.KIND_HOUSE2, Props.KIND_FLATS, Props.KIND_SHOP, Props.KIND_KURA, Props.KIND_HALL]


func _district(p: Vector2, c: Vector2, r: float, taken: Array) -> Vector2:
	var best := Vector2.INF
	var bd := INF
	if props != null:
		for id in _props_near(p, 260.0):
			if props.prop_hx[id] <= 0.0 or not int(props.prop_kind[id]) in HOMES:
				continue
			var bc: Vector3 = (props.tree_solids[id] as AABB).get_center()
			var h := Vector2(bc.x, bc.z)
			if h.distance_to(c) > r * 1.25 or not inside(h, 20.0):
				continue
			var far := true
			for t in taken:
				if (t as Vector2).distance_to(h) < 60.0:
					far = false
			var d := h.distance_to(p)
			if far and d < bd:
				bd = d
				best = h
	if best == Vector2.INF:
		return open_spot(snap(p, false), 5.0, false, 90.0)
	# The nearest street cell to that house (within 45 m), else open ground by it.
	var hc := cell_of(best)
	var st := Vector2.INF
	var sd := INF
	var rr := int(45.0 / CELL)
	for j in range(hc.y - rr, hc.y + rr + 1):
		for i in range(hc.x - rr, hc.x + rr + 1):
			if i < 0 or j < 0 or i >= n or j >= n:
				continue
			var k := j * n + i
			if road[k] != 0 and wblk[k] == 0:
				var q := centre_of(Vector2i(i, j))
				if q.distance_to(best) < sd:
					sd = q.distance_to(best)
					st = q
	return st if st != Vector2.INF else snap(best, false)


## Every prop id bucketed within reach of p (Props' 100 m grid; each once).
func _props_near(p: Vector2, reach: float) -> Array:
	var out := []
	var seen := {}
	var c0 := Vector2i(floori((p.x - reach) / Props.TREE_CELL), floori((p.y - reach) / Props.TREE_CELL))
	var c1 := Vector2i(floori((p.x + reach) / Props.TREE_CELL), floori((p.y + reach) / Props.TREE_CELL))
	for cz in range(c0.y, c1.y + 1):
		for cx in range(c0.x, c1.x + 1):
			for id in props._tree_grid.get(Vector2i(cx, cz), []):
				if not seen.has(id):
					seen[id] = true
					out.append(id)
	return out


## Outside the grid nothing was planned round: a leg that runs into a tree, a pole or a farm
## building steps round it (a waypoint either side, off to whichever side is clear).
func _nudge(pl: PackedVector2Array) -> PackedVector2Array:
	if props == null or pl.size() < 2:
		return pl
	pl = pl.duplicate()
	for i in range(1, pl.size() - 1):
		# (a turn point in a tree: moved off it)
		if inside(pl[i], CELL * 2.0) or _clear(pl[i], 2.6):
			continue
		for rr in [6.0, 10.0, 15.0, 22.0]:
			var moved := false
			for k in 8:
				var q: Vector2 = pl[i] + Vector2(cos(TAU * k / 8.0), sin(TAU * k / 8.0)) * rr
				if _clear(q, 2.6):
					pl[i] = q
					moved = true
					break
			if moved:
				break
	var out := PackedVector2Array([pl[0]])
	for i in pl.size() - 1:
		var a := pl[i]
		var b := pl[i + 1]
		var l := a.distance_to(b)
		var dir := (b - a) / maxf(l, 0.001)
		var side := Vector2(-dir.y, dir.x)
		var s := 1.5
		while s < l - 1.5:
			var q := a + dir * s
			if inside(q, CELL * 2.0) or _clear(q, 2.6):
				s += 3.0
				continue
			var done := false
			for off in [7.0, -7.0, 11.0, -11.0, 16.0, -16.0, 24.0, -24.0]:
				var p0: Vector2 = q - dir * 10.0 + side * off
				var p1: Vector2 = q + dir * 10.0 + side * off
				if _clear(p0, 2.6) and _clear(q + side * off, 2.6) and _clear(p1, 2.6):
					if s > 10.0:
						out.append(p0)
					out.append(p1)
					s += 14.0
					done = true
					break
			if not done:
				s += 3.0
		out.append(b)
	return _dedupe(out)


func _clear(p: Vector2, r: float) -> bool:
	return props.hits(Vector3(p.x, Terrain.height(p.x, p.y), p.y), r, 6.0).is_empty()


## How many metres of a polyline cross something (walking or driving clearance): the layout check.
func crossings(pl: PackedVector2Array, by_drive: bool, where: Array = []) -> float:
	var bad := 0.0
	var blk := dblk if by_drive else wblk
	for i in pl.size() - 1:
		var steps := maxi(1, ceili(pl[i].distance_to(pl[i + 1]) / 1.0))
		for s in steps:
			var q := pl[i].lerp(pl[i + 1], (s + 0.5) / steps)
			if inside(q):
				var c := cell_of(q)
				if blk[c.y * n + c.x] != 0:
					bad += pl[i].distance_to(pl[i + 1]) / steps
					if where.size() < 6 and (where.is_empty() or (where[where.size() - 1] as Vector2).distance_to(q) > 20.0):
						where.append(q)
			elif props != null and not props.hits(Vector3(q.x, Terrain.height(q.x, q.y), q.y), 1.5 if by_drive else 0.5, 6.0).is_empty():
				bad += pl[i].distance_to(pl[i + 1]) / steps
				if where.size() < 6 and (where.is_empty() or (where[where.size() - 1] as Vector2).distance_to(q) > 20.0):
					where.append(q)
	return bad
