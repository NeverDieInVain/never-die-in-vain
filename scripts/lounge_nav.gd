class_name LoungeNav
extends RefCounted
## Pathing for everyone the lounge walks itself (the roster pilots and AI wingmates, LoungeWalk; the
## romance walk-over): an AStarGrid2D per area over its floor (the area's walk rects, less its
## furniture grown by a pilot's footprint, plus the doorways), built once, routes smoothed to the
## corners you can see between (string-pulled). And local avoidance: a walker about to bump into
## someone (another walker, a pilot, the captain, the cast) steps round them, or waits a moment and
## then squeezes past (never a deadlock).
##
## Cheap: the grids are a few hundred thousand cells of C++ (AStarGrid2D), built on first use; a
## route is one A* query; avoidance is a handful of distance checks per walker per frame.

const CELL := 8.0
## In a route: the next point is through a door within the area (the lobby's bathroom and classroom
## doors, MAPS "links"): there at once, no walking between (LoungeWalk.legs makes it a door leg).
const JUMP := Vector2(-9999999, -9999999)
const BODY := 15.0  # a walker's radius for avoidance (a little over the footprint R)
const PATIENCE := 1.4  # s blocked before squeezing past

var L  # the lounge
var _g := {}  # area -> {"a": AStarGrid2D, "o": Vector2 (the grid's top-left), "w": int, "h": int}
var _blocked := {}  # walker key -> seconds held up
var _figs: Array = []  # [[key, area, pos]] this frame
var _figs_frame := -1


func _init(lounge) -> void:
	L = lounge


func clear() -> void:
	_g.clear()


## One area's grid is stale (the hub's bedrooms: each room its own furniture): built again on next use.
func forget(area: String) -> void:
	_g.erase(area)


func _grid(area: String) -> Dictionary:
	if _g.has(area):
		return _g[area]
	var m: Dictionary = L.MAPS[area]
	var bounds := Rect2()
	for r in m["walk"]:
		bounds = (r as Rect2) if bounds.size == Vector2.ZERO else bounds.merge(r)
	for id in m["doors"]:
		var d: Dictionary = m["doors"][id]
		if d.has("gate"):
			bounds = bounds.merge(d["gate"])
	bounds = bounds.grow(CELL * 2.0)
	var o := bounds.position.floor()
	var w := int(ceil(bounds.size.x / CELL))
	var h := int(ceil(bounds.size.y / CELL))
	var a := AStarGrid2D.new()
	a.region = Rect2i(0, 0, w, h)
	a.cell_size = Vector2(CELL, CELL)
	a.offset = o + Vector2(CELL, CELL) * 0.5  # (point positions are the cells' centres)
	a.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	a.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	a.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	a.jumping_enabled = true  # (jump point search: a uniform grid, many times faster)
	a.update()
	a.fill_solid_region(a.region, true)
	var g := {"a": a, "o": o, "w": w, "h": h}
	if L._room3d(area) != null or String(m.get("walk_mask", "")) != "":
		# a 3D room (or a dressed room drawn flat): the model's collision, its walk mask, cell by cell - the layout
		# file's rects don't know its pillars or its new furniture
		for cy in h:
			for cx in w:
				if L._floor_free_in(area, a.offset + Vector2(cx, cy) * CELL):
					a.set_point_solid(Vector2i(cx, cy), false)
	else:
		for r in m["walk"]:
			_fill(g, r, false)
		for r in m["block"]:
			_fill(g, (r as Rect2).grow(L.R), true)
	for id in m["doors"]:  # doorways: open to walkers (a bedroom's only to its owner, but the lounge never routes anyone in there)
		var d: Dictionary = m["doors"][id]
		if d.has("gate") and not d.get("locked", false):
			_fill(g, d["gate"], false)
	_g[area] = g
	return g


## Cells whose centres are inside r.
func _fill(g: Dictionary, r: Rect2, solid: bool) -> void:
	var o: Vector2 = g["o"]
	var x0 := maxi(0, int(ceil((r.position.x - o.x) / CELL - 0.5)))
	var y0 := maxi(0, int(ceil((r.position.y - o.y) / CELL - 0.5)))
	var x1 := mini(int(g["w"]) - 1, int(floor((r.end.x - o.x) / CELL - 0.5)))
	var y1 := mini(int(g["h"]) - 1, int(floor((r.end.y - o.y) / CELL - 0.5)))
	if x1 < x0 or y1 < y0:
		return
	(g["a"] as AStarGrid2D).fill_solid_region(Rect2i(x0, y0, x1 - x0 + 1, y1 - y0 + 1), solid)


func _cell(g: Dictionary, p: Vector2) -> Vector2i:
	var o: Vector2 = g["o"]
	return Vector2i(clampi(int(floor((p.x - o.x) / CELL)), 0, int(g["w"]) - 1), clampi(int(floor((p.y - o.y) / CELL)), 0, int(g["h"]) - 1))


func _open(g: Dictionary, c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < int(g["w"]) and c.y < int(g["h"]) and not (g["a"] as AStarGrid2D).is_point_solid(c)


## Is p on the walkable grid (footprint clear of the furniture)?
func walkable(area: String, p: Vector2) -> bool:
	var g := _grid(area)
	return _open(g, _cell(g, p))


## The nearest walkable cell to p (rings outward), or the cell under p if there's none near.
func _near(g: Dictionary, p: Vector2) -> Vector2i:
	var c0 := _cell(g, p)
	if _open(g, c0):
		return c0
	var a: AStarGrid2D = g["a"]
	for r in range(1, 14):
		var best := Vector2i(-1, -1)
		var bd := INF
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if absi(dx) != r and absi(dy) != r:
					continue
				var c := c0 + Vector2i(dx, dy)
				if _open(g, c):
					var d := (a.offset + Vector2(c) * CELL).distance_squared_to(p)
					if d < bd:
						bd = d
						best = c
		if best.x >= 0:
			return best
	return c0


## A walkable route from a to b (b itself last, even inside a seat: you walk to the nearest floor and
## step into it). [b] if there's none. Through a door within the area when a and b are on either side
## of one (the lobby's "links"): ... the door's near side, JUMP, the far side, ...
func path(area: String, a: Vector2, b: Vector2) -> Array:
	if not _same(area, a, b):
		for lk in L.MAPS[area].get("links", []):
			for k in 2:
				var p: Vector2 = lk[k]
				var q: Vector2 = lk[1 - k]
				if _same(area, a, p) and _same(area, q, b):
					return _path(area, a, p) + [JUMP, q] + _path(area, q, b)
	return _path(area, a, b)


## Are a and b on one connected floor? (Every area of the lobby build is one floor: the old layout v2's
## bathroom and classroom behind doors within the lobby, MAPS "links", are retired.)
func _same(_area: String, _a: Vector2, _b: Vector2) -> bool:
	return true


func _path(area: String, a: Vector2, b: Vector2) -> Array:
	var g := _grid(area)
	var ast: AStarGrid2D = g["a"]
	var ca := _near(g, a)
	var cb := _near(g, b)
	if not _open(g, ca) or not _open(g, cb):
		return [b]
	var pts := ast.get_point_path(ca, cb)
	if pts.is_empty():
		return [b]
	# String-pull: from each kept point on along the path while the next one is still in sight;
	# keep the last one that was (one pass: each look is a short straight line on the grid).
	var out: Array = []
	var start := a if _clear(g, a, pts[0]) else pts[0]
	if start != a:
		out.append(pts[0])
	var cur := start
	var last := 0
	var i := 1
	while i < pts.size():
		if i - last > 40 or not _clear(g, cur, pts[i]):  # (a look ahead 40 cells at most: cheap, and long runs are straight anyway)
			cur = pts[i - 1] if i - 1 > last else pts[i]
			last = i - 1 if i - 1 > last else i
			out.append(cur)
			if last == i:
				i += 1
			continue
		i += 1
	out.append(pts[pts.size() - 1])
	if out.is_empty() or (out[out.size() - 1] as Vector2).distance_to(b) > 0.5:
		out.append(b)
	return out


## Can you walk the straight line a-b (every cell under it open)?
func _clear(g: Dictionary, a: Vector2, b: Vector2) -> bool:
	var n := int(ceil(a.distance_to(b) / (CELL * 0.75)))
	for k in range(n + 1):
		if not _open(g, _cell(g, a.lerp(b, float(k) / maxf(1.0, n)))):
			return false
	return true


## Can you walk from a to b (through a door within the area if need be)?
func reachable(area: String, a: Vector2, b: Vector2) -> bool:
	for lk in ([] if _same(area, a, b) else L.MAPS[area].get("links", [])):
		for k in 2:
			if _same(area, a, lk[k]) and _same(area, lk[1 - k], b):
				return _reach(area, a, lk[k]) and _reach(area, lk[1 - k], b)
	return _reach(area, a, b)


func _reach(area: String, a: Vector2, b: Vector2) -> bool:
	var g := _grid(area)
	var ca := _near(g, a)
	var cb := _near(g, b)
	return _open(g, ca) and _open(g, cb) and not (g["a"] as AStarGrid2D).get_id_path(ca, cb).is_empty()


# --- local avoidance ---

## Everyone standing or walking in the lounge this frame: [key, area, position] (seated pilots are in
## their seats, inside the furniture: walkers can't reach them anyway).
func figures() -> Array:
	var f := Engine.get_process_frames()
	if f == _figs_frame:
		return _figs
	_figs_frame = f
	_figs = L.standing_figures()
	return _figs


## One step for a walker (key: anything unique to it) at p heading to `to`: the step, bent round
## anyone in the way, or held (then squeezed through after PATIENCE). Returns the new position.
func steer(key, area: String, p: Vector2, to: Vector2, step: float, dt: float) -> Vector2:
	var d := to - p
	var dist := d.length()
	if dist < 0.01:
		return p
	var dir := d / dist
	var push := Vector2.ZERO
	var blocked := false
	for fg in figures():
		if fg[0] == key or fg[1] != area:
			continue
		var q: Vector2 = fg[2]
		var rel := q - p
		var rd := rel.length()
		if rd > BODY * 3.0 or rd < 0.01:
			continue
		var ahead := rel.dot(dir)
		if ahead <= 0.0 or ahead > dist + BODY:  # behind us, or past where we're going
			continue
		var side := rel - dir * ahead
		if side.length() < BODY * 2.0:
			blocked = true
			var away := -side.normalized() if side.length() > 0.5 else Vector2(-dir.y, dir.x)
			push += away * (1.0 - side.length() / (BODY * 2.0)) * (1.0 - rd / (BODY * 3.0) * 0.5)
	if not blocked:
		_blocked.erase(key)
		return p + dir * minf(step, dist)
	var held := float(_blocked.get(key, 0.0)) + dt
	_blocked[key] = held
	if held > PATIENCE:  # squeeze past
		return p + dir * minf(step * 0.6, dist)
	var bent := (dir + push * 1.6).normalized()
	var np := p + bent * step * 0.85
	if walkable(area, np):
		return np
	return p  # (held: wait for them to pass)
