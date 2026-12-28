class_name CityGrade
extends RefCounted
## THE CITY PLANNER's grading (scripts/city_plan.gd, built by scripts/city_build.gd): how high each city surface lies on the land.
## FILL ONLY: nothing the city lays is ever under the ground (the heightmap can't be cut: its cells are 31 m), so nothing pokes
## through; where a surface stands above the land, a wall drops from it.
##   the roads: on the land along their length, tilted across no more than MAX_CROSS (a built road, not a hillside): filled up
##     on the low side where the land falls across them harder than that;
##   a junction: a plane fitted to the land under it, raised till none of the land is above it; its roads ease from it over
##     EASE m to their own line; a gate's junction and road lie on the land itself (the map's own street does);
##   the pavements: KERB_H over the road beside them, or over the land, whichever is higher (dropped to flush round a gate);
##   the lots and yards: KERB_H over the land: where the pavement stands higher, a retaining wall down to the lot;
##   the buildings (CityBuild): level on their highest corner, a plinth down to the land where it falls away.
## The finished surfaces go into a 2 m height and kind grid (top / kind): Terrain.ground() walks on them, Terrain.ground_kind()
## answers "asphalt" / "grass" on them.

const ROAD_LIFT := 0.2
const KERB_H := 0.16
const MAX_CROSS := 0.06  # a road's steepest tilt across
const EASE := 18.0  # m: a road easing from its junction's plane to its own line
const DROP := 4.0  # m: a dropped kerb's run beside a gate road
const PROFILE_STEP := 2.5
const CELL := 2.0  # the walking grid's cell

enum { FREE, PLANE, LAND }

var cp: CityPlan
var _node_box: Array = []  # per node: its junction's bounds, a little grown (the quick no before the polygon test)
var _edge_box: Array[Rect2] = []  # per edge: its centre line's bounds (road_h skips one that can't be nearer than the best yet)
var _gate_box := Rect2()  # every gate band's bounds, grown by DROP (outside it the kerb is the whole KERB_H)
var mode: PackedInt32Array  # per node
var plane: Array = []  # per node (PLANE): Vector3(a, b, c): h = a x + b z + c
var prof: Array = []  # per edge: [centres PackedVector2Array, across PackedVector2Array, mid PackedFloat32Array, tilt PackedFloat32Array]


static func _bounds(poly: PackedVector2Array) -> Rect2:
	if poly.is_empty():
		return Rect2(Vector2(INF, INF), Vector2.ZERO)
	var r := Rect2(poly[0], Vector2.ZERO)
	for q in poly:
		r = r.expand(q)
	return r


static func _t(q: Vector2) -> float:
	return Terrain.height(q.x, q.y)


## (each block's and each outside face's junctions, worked out once: road_h asked thousands of times a block)
var bnodes: Array = []  # per block: PackedInt32Array
var onodes: Array = []  # per outside face
var _all_edges: Array = []


func _init(plan: CityPlan) -> void:
	cp = plan
	for n in cp.nodes:
		_node_box.append(_bounds(n.poly).grow(0.1))
	for e in cp.edges:
		_edge_box.append(_bounds(e.pts))
	_all_edges = range(cp.edges.size())
	for b in cp.blocks:
		bnodes.append(nodes_of(b.edges))
	for o in cp.outside:
		onodes.append(nodes_of(o[3]))
	var gb_all := PackedVector2Array()
	for gb in cp.gate_bands:
		gb_all.append_array(gb)
	_gate_box = _bounds(gb_all).grow(DROP + 0.1) if not gb_all.is_empty() else Rect2(Vector2(INF, INF), Vector2.ZERO)
	mode.resize(cp.nodes.size())
	plane.resize(cp.nodes.size())
	for ni in cp.nodes.size():
		var n := cp.nodes[ni]
		var gate := false
		for ei in n.edges:
			gate = gate or cp.edges[ei].ext_key != ""
		if gate:
			mode[ni] = LAND
		elif n.poly.size() >= 3:
			mode[ni] = PLANE
		else:
			mode[ni] = FREE
	# (each junction's plane and each road's profile on the worker threads: each its own, from the land alone)
	CityBuild._par(func(ni: int) -> void:
		if mode[ni] == PLANE:
			plane[ni] = _fit(CityBuild.region(cp.nodes[ni].poly, [])), cp.nodes.size())
	prof.resize(cp.edges.size())
	CityBuild._par(func(ei: int) -> void:
		prof[ei] = _profile(ei), cp.edges.size())


## The plane best fitting the land at pts (least squares), raised till the land is nowhere above it, plus ROAD_LIFT.
static func _fit(tri: PackedVector2Array) -> Vector3:
	var pts := PackedVector2Array()
	var seen := {}
	for q in tri:
		var k := Vector2i(roundi(q.x * 10.0), roundi(q.y * 10.0))
		if not seen.has(k):
			seen[k] = true
			pts.append(q)
	var n := float(pts.size())
	var m := Vector2.ZERO
	var mh := 0.0
	var hs := PackedFloat32Array()
	for q in pts:
		var h := _t(q)
		hs.append(h)
		m += q
		mh += h
	m /= n
	mh /= n
	var sxx := 0.0
	var sxz := 0.0
	var szz := 0.0
	var sxh := 0.0
	var szh := 0.0
	for i in pts.size():
		var d := pts[i] - m
		var dh := hs[i] - mh
		sxx += d.x * d.x
		sxz += d.x * d.y
		szz += d.y * d.y
		sxh += d.x * dh
		szh += d.y * dh
	var det := sxx * szz - sxz * sxz
	var a := 0.0
	var b := 0.0
	if absf(det) > 0.0001:
		a = (sxh * szz - szh * sxz) / det
		b = (szh * sxx - sxh * sxz) / det
	var c := mh - a * m.x - b * m.y
	var lift := 0.0
	for i in pts.size():
		lift = maxf(lift, hs[i] - (a * pts[i].x + b * pts[i].y + c))
	return Vector3(a, b, c + lift + ROAD_LIFT)


## An edge's line every PROFILE_STEP: its centre, its across (left), the height at its centre and its tilt across (both from
## the land: the tilt clamped to MAX_CROSS, the whole raised till the land across it is nowhere above it).
func _profile(ei: int) -> Array:
	var e := cp.edges[ei]
	var n := ceili(e.length / PROFILE_STEP) + 1
	var cs := PackedVector2Array()
	var ns := PackedVector2Array()
	var mid := PackedFloat32Array()
	var tilt := PackedFloat32Array()
	var h := e.kind.w * 0.5
	for i in n:
		var s := minf(i * PROFILE_STEP, e.length)
		var at := _along(e.pts, s)
		var c: Vector2 = at[0]
		var nv := CityPlan._left(at[1])
		var g := clampf((_t(c + nv * h) - _t(c - nv * h)) / (2.0 * h), -MAX_CROSS, MAX_CROSS)
		var base := _t(c)
		var up := 0.0
		for k: float in [-1.0, -0.5, 0.0, 0.5, 1.0]:  # (typed: worker threads, CityBuild._floor_of)
			up = maxf(up, _t(c + nv * h * k) - (base + g * h * k))
		cs.append(c)
		ns.append(nv)
		mid.append(base + up + ROAD_LIFT)
		tilt.append(g)
	return [cs, ns, mid, tilt]


## [point, heading] s m along the polyline.
static func _along(pts: PackedVector2Array, s: float) -> Array:
	var at := 0.0
	for i in range(1, pts.size()):
		var ln := pts[i].distance_to(pts[i - 1])
		if at + ln >= s or i == pts.size() - 1:
			return [pts[i - 1].lerp(pts[i], clampf((s - at) / maxf(ln, 0.001), 0.0, 1.0)), (pts[i] - pts[i - 1]).normalized()]
		at += ln
	return [pts[0], Vector2.RIGHT]


## [distance, s] of q to the edge's centre line.
static func _project(pts: PackedVector2Array, q: Vector2) -> Vector2:
	var best := Vector2(INF, 0.0)
	var at := 0.0
	for i in range(1, pts.size()):
		var a := pts[i - 1]
		var b := pts[i]
		var ab := b - a
		var ln := ab.length()
		var t := clampf((q - a).dot(ab) / maxf(ln * ln, 0.0001), 0.0, 1.0)
		var dd := q.distance_to(a + ab * t)
		if dd < best.x:
			best = Vector2(dd, at + t * ln)
		at += ln
	return best


## The road's height at q on edge ei, s m along it.
func strip_h(ei: int, s: float, q: Vector2) -> float:
	var e := cp.edges[ei]
	var land := _t(q) + ROAD_LIFT
	if e.ext_key != "":
		return land  # (a gate road: the map's own street, on the land)
	var pr: Array = prof[ei]
	var cs: PackedVector2Array = pr[0]
	var f := clampf(s / PROFILE_STEP, 0.0, cs.size() - 1.001)
	var i := int(f)
	var u := f - i
	var c := cs[i].lerp(cs[i + 1], u)
	var nv: Vector2 = (pr[1][i] as Vector2).lerp(pr[1][i + 1], u)
	var own := lerpf(pr[2][i], pr[2][i + 1], u) + lerpf(pr[3][i], pr[3][i + 1], u) * (q - c).dot(nv)
	var h := own
	for end in 2:
		var ni := e.a if end == 0 else e.b
		if mode[ni] == FREE:
			continue
		var from := (s - cp._cut_of(ei, ni)) if end == 0 else (e.length - s - cp._cut_of(ei, ni))
		var w := smoothstep(0.0, EASE, from)
		if w < 1.0:
			h = lerpf(node_h(ni, q), h, w)
	return maxf(h, land)


func node_h(ni: int, q: Vector2) -> float:
	if mode[ni] == PLANE:
		var pl: Vector3 = plane[ni]
		return maxf(pl.x * q.x + pl.y * q.y + pl.z, _t(q) + ROAD_LIFT)
	return _t(q) + ROAD_LIFT


## The road under or beside q: in a junction its square's; else the nearest of `among` (edge ids; all when empty).
## The junctions (with a square) at the ends of `among`'s edges, each once.
func nodes_of(among: Array) -> PackedInt32Array:
	var out := PackedInt32Array()
	for ei in among:
		for ni in [cp.edges[ei].a, cp.edges[ei].b]:
			if cp.nodes[ni].poly.size() >= 3 and not out.has(ni):
				out.append(ni)
	return out


## (`nodes`: among's junctions, nodes_of(among), when the caller has them: else worked out here)
func road_h(q: Vector2, among: Array = [], nodes := PackedInt32Array()) -> float:
	var list: Array = among if not among.is_empty() else _all_edges
	if nodes.is_empty():
		nodes = nodes_of(list)
	for ni in nodes:
		if (_node_box[ni] as Rect2).has_point(q) and _near_poly(q, cp.nodes[ni].poly, 0.05):
			return node_h(ni, q)
	var best := INF
	var be := -1
	var bs := 0.0
	for ei in list:
		var bx := _edge_box[ei]
		var dx := maxf(maxf(bx.position.x - q.x, q.x - bx.end.x), 0.0)
		var dy := maxf(maxf(bx.position.y - q.y, q.y - bx.end.y), 0.0)
		if dx * dx + dy * dy >= best * best:
			continue  # (its box no nearer than the nearest yet: nor it)
		var pr := _project(cp.edges[ei].pts, q)
		if pr.x < best:
			best = pr.x
			be = ei
			bs = pr.y
	return strip_h(be, bs, q) if be >= 0 else _t(q) + ROAD_LIFT


static func _near_poly(q: Vector2, poly: PackedVector2Array, tol: float) -> bool:
	if Geometry2D.is_point_in_polygon(q, poly):
		return true
	for i in poly.size():
		if (Geometry2D.get_closest_point_to_segment(q, poly[i], poly[(i + 1) % poly.size()]) - q).length() <= tol:
			return true
	return false


## The kerb's height here: dropped to nothing at a gate road, back to KERB_H over DROP m.
func kerb(q: Vector2) -> float:
	if not _gate_box.has_point(q):
		return KERB_H  # (nowhere near a gate: the whole of it, without measuring)
	var d := INF
	for gb in cp.gate_bands:
		var pb: PackedVector2Array = gb
		if Geometry2D.is_point_in_polygon(q, pb):
			return 0.0
		for i in pb.size():
			d = minf(d, (Geometry2D.get_closest_point_to_segment(q, pb[i], pb[(i + 1) % pb.size()]) - q).length())
	return KERB_H * clampf(d / DROP, 0.0, 1.0)


func lot_h(q: Vector2) -> float:
	return _t(q) + ROAD_LIFT + kerb(q)


func pav_h(q: Vector2, among: Array = [], nodes := PackedInt32Array()) -> float:
	var k := kerb(q)
	return maxf(road_h(q, among, nodes) + k, _t(q) + ROAD_LIFT + k)


## The grass under foot: a park, garden, meadow or shrine yard, a suburb's plots (the rest hard).
static func grassy(b: CityPlan.Block, yard: bool) -> bool:
	return CityBuild.yard_key(b.yard_kind if yard else "", b.zone) in ["lawn", "park"]


# ---- the walking grid -----------------------------------------------------------------------------------------------------

## One city's finished surfaces every CELL m: [origin, size, heights (-INF off the city), kinds (0 none, 1 hard, 2 grass)].
static var grids: Array = []


## The walking grid, built on a worker thread off the load's path (nothing walks the city while the map loads) and taken into
## `grids` on the main thread when it's done; dropped if the zone has changed since (reset()).
var cache_dir := ""  # (CityBuild's surface cache: the grid kept there too, grid.bin)


func make_grid() -> void:
	var g := gen
	_busy.append(self)  # (kept alive till its grid's taken)
	var cf := cache_dir + "/grid.bin" if cache_dir != "" else ""
	_task = WorkerThreadPool.add_task(func() -> void:
		var t0 := Time.get_ticks_msec()
		if cf != "" and FileAccess.file_exists(cf):
			var fa := FileAccess.open(cf, FileAccess.READ)
			var got = fa.get_var() if fa != null else null
			if got is Array and (got as Array).size() == 2:
				_publish.call_deferred(g, got, Time.get_ticks_msec() - t0)
				return
		var out := _grid_data()
		if cf != "" and not out.is_empty() and not abort:
			var fw := FileAccess.open(cf, FileAccess.WRITE)
			if fw != null:
				fw.store_var(out)
		_publish.call_deferred(g, out, Time.get_ticks_msec() - t0))


static var _busy: Array = []
static var abort := false  # (set as the game closes: a grid still building stops at its next row)


## The game closing (Terrain._exit_tree): any grid still building told to stop and collected (a worker task never waited on
## crashed the exit, SHIOMI's perf runs 2026-11-21: quit 37 s in, its grid 35 s long).
static func shutdown() -> void:
	abort = true
	reset()
	abort = false
static var gen := 0  # (bumped by reset(): a grid finished for an older zone is dropped)


static func reset() -> void:
	# A grid still building for the old zone is told to stop at its next row, then waited for and dropped (never left
	# uncollected). It used to be waited out in full: leaving THE SEAWALL early on a slow PC with no grid cache, the next
	# mission's load (ZoneProps.build_a) sat through the rest of a 40 s+ build it then threw away (NDIV-1W, 2026-12-18).
	var was := abort
	abort = true
	for gr in _busy:
		if gr._task >= 0:
			WorkerThreadPool.wait_for_task_completion(gr._task)
			gr._task = -1
	_busy.clear()
	grids.clear()
	gen += 1
	abort = was


var _task := -1


func _publish(g: int, out: Array, ms: int) -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)  # (finished: the pool's own record of it collected)
		_task = -1
	_busy.erase(self)
	if g != gen or out.is_empty():
		return
	grids.append(out[0])
	LogBatch.out(String(out[1]) + " (built in %d ms off the main thread)" % ms)


## [[origin, size, heights, kinds], its log line], or [] for no city.
func _grid_data() -> Array:
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for o in cp.outside:
		for q in (o[0] as PackedVector2Array):
			lo = lo.min(q)
			hi = hi.max(q)
	for b in cp.blocks:
		for q in b.kerb:
			lo = lo.min(q)
			hi = hi.max(q)
	if lo.x == INF:
		return []
	lo -= Vector2.ONE * CELL
	var size := Vector2i(ceili((hi.x - lo.x) / CELL) + 2, ceili((hi.y - lo.y) / CELL) + 2)
	# what's where: by scanline, later fills over earlier (-1 none; >= 0 an id per class)
	var what := PackedInt32Array()
	what.resize(size.x * size.y)
	what.fill(-1)
	var to_c := func(q: Vector2) -> Vector2: return (q - lo) / CELL
	# classes: 0 + block (pavement), 10000 + block (lot), 20000 + block (yard), 30000 + edge (road), 40000 + node (junction),
	# 50000 + outside face (pavement)
	for oi in cp.outside.size():
		_scan(what, size, cp.outside[oi][0], to_c, 50000 + oi)
		_scan(what, size, cp.outside[oi][1], to_c, -1)
	for bi in cp.blocks.size():
		var b := cp.blocks[bi]
		_scan(what, size, b.kerb, to_c, bi)
		_scan(what, size, b.lot, to_c, 10000 + bi)
		if b.yard.size() >= 3:
			_scan(what, size, b.yard, to_c, 20000 + bi)
	for ei in cp.strips.size():
		if cp.edges[ei].ext_key != "":
			continue
		var st: Array = cp.strips[ei]
		var poly := PackedVector2Array()
		poly.append_array(st[0])
		poly.append_array(CityPlan._reversed(st[1]))
		_scan(what, size, poly, to_c, 30000 + ei)
	for ni in cp.nodes.size():
		if cp.nodes[ni].poly.size() >= 3:
			_scan(what, size, cp.nodes[ni].poly, to_c, 40000 + ni)
	for gb in cp.gate_bands:
		_scan(what, size, gb, to_c, -1)  # (the map's own street there: the land's)
	var hts := PackedFloat32Array()
	hts.resize(size.x * size.y)
	var kinds := PackedByteArray()
	kinds.resize(size.x * size.y)
	# (the rows on the worker threads: each its own row, everything it reads fixed by now; joined before it's used)
	_g_lo = lo
	_g_size = size
	_g_what = what
	_g_rows.resize(size.y)
	for j in size.y:
		if abort:
			_g_rows.clear()
			_g_what = PackedInt32Array()
			return []  # (the game's closing: stopped, so the exit needn't wait out a 35 s grid)
		_grid_row(j)
	for j in size.y:
		var r: Array = _g_rows[j]
		var rh: PackedFloat32Array = r[0]
		var rk: PackedByteArray = r[1]
		for i in size.x:
			hts[j * size.x + i] = rh[i]
			kinds[j * size.x + i] = rk[i]
	_g_rows.clear()
	_g_what = PackedInt32Array()
	var grid := [lo, size, hts, kinds]
	var over := 0.0
	var on := 0
	for k in hts.size():
		if hts[k] > -INF:
			on += 1
			var q := lo + Vector2(k % size.x + 0.5, k / size.x + 0.5) * CELL
			over = maxf(over, hts[k] - _t(q))
	return [grid, "CITY %s walking grid: %d x %d cells of %.0f m, %d on the city, its surfaces up to %.1f m over the land" % [cp.id, size.x, size.y, CELL, on, over]]


var _g_lo := Vector2.ZERO
var _g_size := Vector2i.ZERO
var _g_what := PackedInt32Array()
var _g_rows: Array = []


## One row of the walking grid (a worker thread's): [heights, kinds].
func _grid_row(j: int) -> void:
	var rh := PackedFloat32Array()
	rh.resize(_g_size.x)
	var rk := PackedByteArray()
	rk.resize(_g_size.x)
	for i in _g_size.x:
		var w := _g_what[j * _g_size.x + i]
		var q := _g_lo + Vector2(i + 0.5, j + 0.5) * CELL
		if w < 0:
			rh[i] = -INF
			continue
		rk[i] = 1
		if w >= 50000:
			rh[i] = pav_h(q, cp.outside[w - 50000][3], onodes[w - 50000])
		elif w >= 40000:
			rh[i] = node_h(w - 40000, q)
		elif w >= 30000:
			rh[i] = strip_h(w - 30000, _project(cp.edges[w - 30000].pts, q).y, q)
		elif w >= 20000:
			rh[i] = lot_h(q)
			rk[i] = 2 if grassy(cp.blocks[w - 20000], true) else 1
		elif w >= 10000:
			rh[i] = lot_h(q)
			rk[i] = 2 if grassy(cp.blocks[w - 10000], false) else 1
		else:
			rh[i] = pav_h(q, cp.blocks[w].edges, bnodes[w])
	_g_rows[j] = [rh, rk]


static func _scan(what: PackedInt32Array, size: Vector2i, poly: PackedVector2Array, to_c: Callable, id: int) -> void:
	if poly.size() < 3:
		return
	var pp := PackedVector2Array()
	var y0 := INF
	var y1 := -INF
	for q in poly:
		var v: Vector2 = to_c.call(q)
		pp.append(v)
		y0 = minf(y0, v.y)
		y1 = maxf(y1, v.y)
	for y in range(maxi(0, floori(y0)), mini(size.y, ceili(y1) + 1)):
		var yc := y + 0.5
		var xs: Array[float] = []
		for i in pp.size():
			var a := pp[i]
			var b := pp[(i + 1) % pp.size()]
			if (a.y <= yc) != (b.y <= yc):
				xs.append(a.x + (yc - a.y) / (b.y - a.y) * (b.x - a.x))
		xs.sort()
		for k in range(0, xs.size() - 1, 2):
			for x in range(maxi(0, roundi(xs[k])), mini(size.x, roundi(xs[k + 1]))):
				what[y * size.x + x] = id


static func _cell(x: float, z: float) -> Array:
	for g in grids:
		var o: Vector2 = g[0]
		var sz: Vector2i = g[1]
		var i := floori((x - o.x) / CELL)
		var j := floori((z - o.y) / CELL)
		if i >= 0 and j >= 0 and i < sz.x and j < sz.y:
			return [g, j * sz.x + i]
	return []


## The city's surface under (x, z), -INF off every city (Terrain.ground: the feet stand on the road, not the land under it).
static func top(x: float, z: float) -> float:
	if grids.is_empty():
		return -INF
	var c := _cell(x, z)
	if c.is_empty():
		return -INF
	return (c[0][2] as PackedFloat32Array)[c[1]]


## "asphalt" on the city's roads, pavements and yards, "grass" in its parks and gardens, "" off it (Terrain.ground_kind).
static func kind(x: float, z: float) -> String:
	if grids.is_empty():
		return ""
	var c := _cell(x, z)
	if c.is_empty():
		return ""
	match (c[0][3] as PackedByteArray)[c[1]]:
		1:
			return "asphalt"
		2:
			return "grass"
	return ""
