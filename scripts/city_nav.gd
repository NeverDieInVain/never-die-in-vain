class_name CityNav
## THE CITY'S ROUTES FOR THE AI (the Developer 2026-11-19: "create some AI routing for cities respecting vague city blocks,
## height etc"): a machine (the wing; anything that asks) going for a point in a city doesn't walk into the big blocks it
## can't go through (STURDY BUILDINGS, Props.sturdy): it goes by the streets.
##
## THE BLOCKS, VAGUELY: the sturdy buildings rasterised into a CELL m grid, each cell the tallest roof over it, grown by a
## TSF's half-width (GROW): what's in the way, and how high.
## HEIGHT: a machine flying higher than the roofs on its line (by CLEAR m) goes straight over; one lower is "in the
## streets" and routed: so a wing on the deck threads the town, one in jump mode over the roofs doesn't bother.
## THE STREETS: THE CITY PLANNER's road graph (each plan's nodes and edges, CityPlan): from the node nearest the machine it
## can get to in a straight line, A* to the node nearest the goal that sees the goal, then the furthest point along that
## path it can see from where it is now (string pulled). A goal inside a block (a formation slot, a flanking spot) is
## moved out to the nearest point clear of it.
##
## Per asker (its key: any int, the wing's slot): its path kept REPLAN s, or till its goal moves GOAL_MOVE m.
## Built per map: add_plan by CityBuild.build, build_grid by Props at the end of its build (the sturdy ones known),
## reset at the start of the next.

const CELL := 10.0
const GROW := 3.0  # m round each sturdy footprint (a cell counts when its middle is this near it: the streets stay open)
const CLEAR := 6.0  # m over a roof a machine's feet must be to go straight over it
const STEP := 6.0  # m between samples along a line
const REPLAN := 1.0  # s (a route's age before a point out of sight has it worked out again)
const GOAL_MOVE := 25.0  # m
## ...or this share of the way still to go, the more of the two: a goal 1.8 km off sliding 25-50 m with a fast lead (the wing's
## slots, THE SEAWALL's hold) had its whole street route worked out again every few ticks, 0.6-1.2 ms each, the A* a tick for
## seconds on end (perf pass 2026-12-01). The route's start is the same; nearer, the share shrinks to GOAL_MOVE again.
const GOAL_MOVE_K := 0.15

# Street IDs sorted by X for the eight-nearest lookup. Keep the graph's
# own order intact, including its tie breaks and A* point IDs.
static var _by_x: Array[int] = []
static var _xs := PackedFloat64Array()
static var _roof_rows := {}  # grid Z -> sorted X cells with a roof at build time
static var _occupants := {}  # cells with destructible routes, including overlapping roof margins
static var _top := {}  # Vector2i cell -> the tallest roof over it (world y)
static var _pts := PackedVector2Array()  # every plan's nodes (and edges' bend points), one graph
static var _adj: Array = []  # per point: [[other point, m], ...]
static var _cache := {}  # key -> [goal Vector3, path PackedVector2Array, t planned, place along it, last way Vector3, t asked]
static var _rects: Array[Rect2] = []  # each plan's bounds (CITY_PAD m out): only the buildings in a city go in the grid
static var _near := {}  # cell -> true: within a cell of any building's (the fine check's only where there's something to hit)
const CITY_PAD := 60.0
const ASK_EVERY := 0.2  # s: a machine's way worked out at most this often (between, the last one; at once when got to it)
static var routed := 0  # (tests: routes worked out)
static var _plan_tick := -1  # (the physics frame a route was last worked out again in: _route)


static func reset() -> void:
	_top.clear()
	_roof_rows.clear()
	_occupants.clear()
	_pts.clear()
	_by_x.clear()
	_xs.clear()
	_adj.clear()
	_cache.clear()
	_fail.clear()
	_out.clear()
	_rail_t.clear()
	_watch.clear()
	_comp.clear()
	_as = null
	_rects.clear()
	_near.clear()
	_plans.clear()
	RoadRails.reset()
	routed = 0
	railed = 0


static var _plans: Array[CityPlan] = []  # (THE ROAD RAILS: built from them with the grid)
static var railed := 0  # (tests: ways given by the rails, no search)
static var _no_rails := "--no-rails" in OS.get_cmdline_user_args()  # (A/B: the streets' A* as before)
static var _off := "--nonav" in OS.get_cmdline_user_args()  # (A/B: the wing straight at its goals, as before)


static func on() -> bool:
	return (not _top.is_empty() or HiveSpireShape.current != null) and not _off


## (streets to go by, not only a Hive's spire to go round)
static func city() -> bool:
	return not _top.is_empty() and not _off


## A city plan's streets into the graph: its nodes, and its edges through their bend points.
static func add_plan(cp: CityPlan) -> void:
	_plans.append(cp)
	var r := Rect2(cp.nodes[0].p, Vector2.ZERO) if not cp.nodes.is_empty() else Rect2()
	for n in cp.nodes:
		r = r.expand(n.p)
	_rects.append(r.grow(CITY_PAD))
	var base := _pts.size()
	for n in cp.nodes:
		_pts.append(n.p)
		_adj.append([])
	for e in cp.edges:
		if e.ext_key != "":
			continue  # (a gate's map road: the city's own streets only)
		var prev := base + e.a
		for i in range(1, e.pts.size() - 1):
			_pts.append(e.pts[i])
			_adj.append([])
			_link(prev, _pts.size() - 1)
			prev = _pts.size() - 1
		_link(prev, base + e.b)


## Each street point's connected part of the graph (rebuilt once the graph's grown): A* between two parts never finds a way.
static var _comp := PackedInt32Array()


static func _comp_of(i: int) -> int:
	if _comp.size() != _pts.size():
		_comp.resize(_pts.size())
		_comp.fill(-1)
		var nid := 0
		for st in _pts.size():
			if _comp[st] >= 0:
				continue
			var stack := [st]
			_comp[st] = nid
			while not stack.is_empty():
				var cur: int = stack.pop_back()
				for nb in _adj[cur]:
					var j: int = nb[0]
					if _comp[j] < 0:
						_comp[j] = nid
						stack.append(j)
			nid += 1
	return _comp[i]


static func _link(i: int, j: int) -> void:
	var d := _pts[i].distance_to(_pts[j])
	(_adj[i] as Array).append([j, d])
	(_adj[j] as Array).append([i, d])


## The buildings into the grid (Props, its build done): every one (a machine on foot can't walk through a house either: it
## pushes it out, Wingman._houses), each at its own height, so a low one is no bar to a machine flying over it.
static func build_grid(props) -> void:
	_top.clear()
	_roof_rows.clear()
	_occupants.clear()
	var track := Terrain.zone == "sado"
	for id in range(props.prop_kind.size()):
		if not props.is_building(id) or props.prop_hx[id] <= 0.0 or int(props.prop_kind[id]) == Props.KIND_FENCE or props.broken[id] != 0:
			continue
		var bc: Vector3 = (props.tree_solids[id] as AABB).get_center()
		var inside := false
		for rc in _rects:
			inside = inside or rc.has_point(Vector2(bc.x, bc.z))
		if not inside:
			continue  # (a village's, a town's of the old kind: no streets to go by; as ever)
		var box: AABB = props.tree_solids[id]
		var c := box.get_center()
		var a: float = props.prop_yaw[id]
		var hx: float = props.prop_hx[id] + GROW
		var hz: float = props.prop_hz[id] + GROW
		var roof: float = box.end.y
		var ca := cos(a)
		var sa := sin(a)
		var ex := absf(ca) * hx + absf(sa) * hz
		var ez := absf(sa) * hx + absf(ca) * hz
		for gz in range(floori((c.z - ez) / CELL), floori((c.z + ez) / CELL) + 1):
			for gx in range(floori((c.x - ex) / CELL), floori((c.x + ex) / CELL) + 1):
				var q := Vector2((gx + 0.5) * CELL - c.x, (gz + 0.5) * CELL - c.z)
				var lx := q.x * ca - q.y * sa
				var lz := q.x * sa + q.y * ca
				if absf(lx) <= hx and absf(lz) <= hz:
					var k := Vector2i(gx, gz)
					if track:
						if not _occupants.has(k):
							_occupants[k] = []
						_occupants[k].append(id)
					_top[k] = maxf(float(_top.get(k, -INF)), roof)
					for dz in range(-1, 2):
						for dx in range(-1, 2):
							_near[Vector2i(gx + dx, gz + dz)] = true
	# THE ROAD RAILS: each city's big roads, and its tallest roof (over it, plus CLEAR, a machine goes straight)
	_index_roofs()
	for i in _plans.size():
		var roof := -INF
		for k: Vector2i in _top:
			if _rects[i].has_point(Vector2((k.x + 0.5) * CELL, (k.y + 0.5) * CELL)):
				roof = maxf(roof, float(_top[k]))
		RoadRails.add_city(_plans[i], roof if roof > -INF else 0.0)
	if not _top.is_empty():
		LogBatch.out("CITYNAV %d cells of buildings (%.0f m), %d street points" % [_top.size(), CELL, _pts.size()])


## Only revisit cells touched by this footprint. Keep the neighbouring roof
## if two grown margins overlap. _near remains a conservative broad phase.
static func building_down(props, id: int) -> void:
	if _occupants.is_empty():
		return
	var b: AABB = props.tree_solids[id]
	var area := b.grow(GROW * 1.42)
	for z in range(floori(area.position.z / CELL), floori(area.end.z / CELL) + 1):
		for x in range(floori(area.position.x / CELL), floori(area.end.x / CELL) + 1):
			var k := Vector2i(x,z)
			if not _occupants.has(k) or not _occupants[k].has(id):
				continue
			var roof := -INF
			for other in _occupants[k]:
				if props.broken[other] == 0:
					roof = maxf(roof, (props.tree_solids[other] as AABB).end.y)
			if roof == -INF:
				_top.erase(k)
			else:
				_top[k] = roof


## The tallest roof over (x, z), -INF none.
# Demolition only lowers or removes roofs. Read each remaining height
# from _top when planning so overlapping roofs and rubble stay current.
static func _index_roofs() -> void:
	_roof_rows.clear()
	for k: Vector2i in _top:
		if not _roof_rows.has(k.y):
			_roof_rows[k.y] = []
		_roof_rows[k.y].append(k.x)
	for row: Array in _roof_rows.values():
		row.sort()


static func top(x: float, z: float) -> float:
	return float(_top.get(Vector2i(floori(x / CELL), floori(z / CELL)), -INF))


## Whether a machine at a (feet) gets to b in a straight line at its height: no cell on the way with a roof less than
## CLEAR under it.
## The grid first (quick), then the buildings themselves along it (Props.house_push, a BODY_R m body every STEP_FINE m: the
## grid's cells are coarse at a block's corners).
const BODY_R := 3.0
const STEP_FINE := 3.0


static func clear(a: Vector3, b: Vector3) -> bool:
	var d := Vector2(b.x - a.x, b.z - a.z)
	var distance := d.length()
	var n := maxi(1, ceili(distance / STEP))
	var y := minf(a.y, b.y)
	for i in range(1, n + 1):
		var t := float(i) / n
		if top(a.x + d.x * t, a.z + d.y * t) > y - CLEAR:
			return false
	var pr = Props.roof_src
	if pr == null:
		return true
	# (the buildings along it gathered once, then house_push's own test at each sample: the same answer, perf 2026-11-28)
	var hy := y + CLEAR * 0.5
	var cand: PackedInt32Array = pr.houses_on_segment(a, b, hy, BODY_R)
	if cand.is_empty():
		return true
	n = maxi(1, ceili(distance / STEP_FINE))
	for i in range(1, n + 1):
		var t := float(i) / n
		var x := a.x + d.x * t
		var z := a.z + d.y * t
		if not _near.has(Vector2i(floori(x / CELL), floori(z / CELL))):
			continue
		var q := Vector3(x, hy, z)
		for id in cand:
			if pr.house_hit(id, q, BODY_R):
				return false
	return true


## Where the machine (key) at `from` should head for `goal` now: the goal itself when the way's clear (or there's no city),
## else the furthest point it can see along the streets' route to it.
static func route(key: int, from: Vector3, goal: Vector3) -> Vector3:
	if HiveSpireShape.current != null:
		goal = HiveSpireShape.current.way_round(from, goal)  # (a Hive's spire: round it, as round a block, 2026-12-24)
	if _top.is_empty():
		return goal
	# THE ROAD RAILS (the Developer 2026-12-10: "if they are below a certain altitude they also use the cheap pathfinding
	# rails"): far from its goal, under the city's roofs, down the big roads (one look-up); over the roofs straight; near
	# its goal the streets' route as before (a short one)
	if not _no_rails and RoadRails.any():
		if RoadRails.over_roofs(from.x, from.z, from.y):
			return goal  # (over every roof in the city: nothing to go round, no checks)
		var g2 := Vector2(goal.x - from.x, goal.z - from.z)
		var gl := g2.length()
		if gl > RoadRails.NEAR:
			var w := RoadRails.way(from.x, from.z, from.y, g2.x / gl, g2.y / gl, fposmod(float(key) * 0.618034, 1.0))
			var o := _out_of_block(key, from, goal, w)
			if o != Vector3.INF:
				return o
			if w != Vector2.ZERO:
				railed += 1
				_rail_t[key] = Engine.get_physics_frames()
				return Vector3(from.x + w.x * RAIL_LOOK, from.y, from.z + w.y * RAIL_LOOK)
		else:
			_out.erase(key)
	return _ask(key, from, goal)


## The lead's velocity (lv) as a machine keeping up with it by a street should match it: as fast, but along its own way there (`way`,
## route's answer for `spot`), slowing for the next corner off the big roads, faster far behind. Matched as it was, a lead leaving
## at 130 m/s pulled 20 times as hard as a street's point 10 m off, straight at the building between them: the wingmen left
## behind in the city on every withdrawal (a player's report 2026-12-24). lv itself with a clear way, or by its slot.
const CORNER_A := 30.0  # m/s2
const BY_SLOT := 65.0  # m from its slot the way's point can be and still be the slot's own (free_spot's reach)
static var _rail_t := {}  # key -> the tick it was last sent along a rail


static func pace(key: int, from: Vector3, spot: Vector3, way: Vector3, lv: Vector3) -> Vector3:
	if _top.is_empty() or Vector2(way.x - spot.x, way.z - spot.z).length() < BY_SLOT:
		return lv
	var d := Vector2(way.x - from.x, way.z - from.z)
	var l := d.length()
	if l < 0.5:
		return lv
	var v := Vector2(lv.x, lv.z).length()
	if int(_rail_t.get(key, -1)) != Engine.get_physics_frames():
		v = minf(maxf(v, Vector2(spot.x - from.x, spot.z - from.z).length() * 0.5), sqrt(2.0 * CORNER_A * l))
	return Vector3(d.x / l * v, 0.0, d.y / l * v)


## The streets' route's next point (_route), worked out at most every ASK_EVERY s.
static func _ask(key: int, from: Vector3, goal: Vector3) -> Vector3:
	var now := Time.get_ticks_msec() / 1000.0
	var c = _cache.get(key)
	if c != null and (c as Array).size() > 5 and now - float(c[5]) < ASK_EVERY and (c[0] as Vector3).distance_to(goal) < GOAL_MOVE 			and Vector2(from.x, from.z).distance_to(Vector2((c[4] as Vector3).x, (c[4] as Vector3).z)) > REACHED:
		return c[4]  # (asked a moment ago: the same way)
	var w := _route(key, from, goal, now)
	c = _cache.get(key)
	if c == null:
		c = [goal, PackedVector2Array(), now, 0]
		_cache[key] = c
	while (c as Array).size() < 6:
		c.append(null)
	c[4] = w
	c[5] = now
	return w


## OUT OF A BLOCK (a player's report 2026-12-24: "Sometimes your allies will get stuck on the buildings when its time to
## retreat, ive lost 2 ai due to this"). Off the big roads a rail's way is straight at the nearest one, whatever stands between,
## and where that's backwards the streets' route is taken instead: from a yard behind the wall those two turned a wingman round
## every few metres, or held it against a building's side, for the rest of the mission. So with a building in that line it goes
## by the streets' route to that road, and keeps to it till it's on the road. And one that's got nowhere for WATCH_S s, on a road
## or off (a rail along a building's side; streets with no way between), goes round by the grid to an open spot WAY_ON m on, the
## nearest to its goal's direction it can get to; shut in on every side (a yard it came down in), over the roofs its feet clear
## (WAY_LIFTS: less over them than CLEAR, no lower than the buildings' own collision lets it by). Vector3.INF: nothing in its way, the rails as they were.
const WATCH_S := 3.0
const WATCH_M := 15.0  # m: less than this in WATCH_S is nowhere
const WAY_ON := 180.0  # (inside NEAR: the grid's own search)
const WAY_TURNS := [0.0, 0.6, -0.6, 1.2, -1.2, 1.9, -1.9]  # rad off its goal's direction, in turn
const WAY_LIFTS := [0.0, CLEAR, CLEAR + 4.0]
const OUT_S := 20.0  # s at most on one way out
const TICKS := 60.0
static var _out := {}  # key -> [the point it's making for, tick, which of WAY_TURNS (-1: a road's), its lift]
static var _watch := {}  # key -> [where it was, tick, tick last asked]


static func _out_of_block(key: int, from: Vector3, goal: Vector3, w: Vector2) -> Vector3:
	var tick := Engine.get_physics_frames()
	var p := Vector2(from.x, from.z)
	var o = _out.get(key)
	var wa = _watch.get(key)
	if wa == null or tick - int(wa[2]) > 30 or p.distance_to(wa[0]) > WATCH_M:
		_watch[key] = [p, tick, tick]
	else:
		wa[2] = tick
		if tick - int(wa[1]) > WATCH_S * TICKS:
			_watch[key] = [p, tick, tick]
			o = _way_round(p, from.y, goal, tick, int(o[2]) + 1 if o != null else 0)
			_cache.erase(key)
			_fail.erase(key)
			if o == null:
				_out.erase(key)
				return Vector3.INF
			_out[key] = o
	if o == null:
		if w == Vector2.ZERO or RoadRails.on_road(p.x, p.y):
			return Vector3.INF
		var r := RoadRails.nearest(p.x, p.y)
		if r == Vector2.INF or clear(from, Vector3(r.x, from.y, r.y)):
			return Vector3.INF
		o = [r, tick, -1, 0.0]
		_out[key] = o
	var to: Vector2 = o[0]
	if tick - int(o[1]) > OUT_S * TICKS or (RoadRails.on_road(p.x, p.y) if int(o[2]) < 0 else p.distance_to(to) < 20.0):
		_out.erase(key)
		return Vector3.INF
	var y := from.y + float(o[3])
	var at := _ask(key, Vector3(from.x, y, from.z), Vector3(to.x, y, to.y))
	return Vector3(at.x, from.y, at.z)


## The first of WAY_TURNS (from the `first`) with an open spot WAY_ON m that way and a way to it over the grid, as _out's: null if none.
static func _way_round(p: Vector2, y: float, goal: Vector3, tick: int, first: int):
	var dir := (Vector2(goal.x, goal.z) - p).normalized()
	for lift: float in WAY_LIFTS:
		var h := y + lift
		for i in WAY_TURNS.size():
			var k := (first + i) % WAY_TURNS.size()
			var q := p + dir.rotated(float(WAY_TURNS[k])) * WAY_ON
			var s := free_spot(Vector3(q.x, h, q.y))
			if top(s.x, s.z) <= h - CLEAR and not _grid_path(p, Vector2(s.x, s.z), h).is_empty():
				return [Vector2(s.x, s.z), tick, k, lift]
	return null


## A way not found (A* through every street and the grid's fallback: ~20 ms in GDScript, THE SEAWALL's hold, the wing over the beach
## with its lead behind the wall): not looked for again for FAIL_WAIT s while its goal stays within GOAL_MOVE m: it went straight
## at it. It was worked out again every ASK_EVERY s for each of the wing, ~20 ms frames for seconds on end (perf pass 2026-11-28).
const FAIL_WAIT := 2.0
static var _fail := {}  # key -> [goal, t]


static func _route(key: int, from: Vector3, goal: Vector3, now: float) -> Vector3:
	goal = free_spot(goal)
	if clear(from, goal) or _pts.is_empty():
		return goal
	var fl = _fail.get(key)
	if fl != null and now - float(fl[1]) < FAIL_WAIT and (fl[0] as Vector3).distance_to(goal) < GOAL_MOVE:
		return goal
	var c = _cache.get(key)
	# its route kept (the place along it too: it only goes on, never back, so it doesn't swing between two ways round a
	# block) till the goal moves GOAL_MOVE m, or REPLAN s on, the point it's going for out of its sight
	var fresh: bool = c == null or (c[1] as PackedVector2Array).is_empty()
	if fresh or (_plan_tick != Engine.get_physics_frames() and ((c[0] as Vector3).distance_to(goal) >= maxf(GOAL_MOVE, GOAL_MOVE_K * Vector2(goal.x - from.x, goal.z - from.z).length()) or (now - float(c[2]) >= REPLAN 			and not clear(from, _at(c[1], int(c[3]), from.y))))):
		# (one route worked out again a tick at most (~0.5 ms each): another machine due one this tick keeps the one it has a
		# tick longer, so the wing's three don't all land in one frame; one with no route at all gets its own at once)
		_plan_tick = Engine.get_physics_frames()
		var path0 := _astar(from, goal)
		if path0.is_empty():
			_fail[key] = [goal, now]
			return goal
		_fail.erase(key)
		var near := 0
		var origin := Vector2(from.x, from.z)
		var best := origin.distance_squared_to(path0[0])
		for i: int in range(1, path0.size()):
			var d := origin.distance_squared_to(path0[i])
			if d < best:
				best = d
				near = i
		c = [goal, path0, now, near, Vector3.ZERO, 0.0]
		_cache[key] = c
		routed += 1
	var path: PackedVector2Array = c[1]
	var idx := int(c[3])
	if path.is_empty():
		return goal
	while idx < path.size() - 1 and Vector2(from.x, from.z).distance_to(path[idx]) < REACHED:
		idx += 1  # (got there: on to the next)
	# (string pulled, on ahead only: the furthest point it can see, of the next few)
	for i in range(mini(idx + LOOK, path.size() - 1), idx, -1):
		if clear(from, _at(path, i, from.y)):
			idx = i
			break
	c[3] = idx
	return _at(path, idx, from.y)


const REACHED := 8.0  # m from a route's point it's counted got to
const RAIL_LOOK := 60.0  # m ahead along a rail: the point a machine on one heads for
const LOOK := 6  # route points looked ahead for the furthest it can see


static func _at(path: PackedVector2Array, i: int, y: float) -> Vector3:
	var q := path[clampi(i, 0, path.size() - 1)]
	return Vector3(q.x, y, q.y)


## A goal inside a block moved out to the nearest clear point (rings out to 60 m), at its own height.
static func free_spot(p: Vector3) -> Vector3:
	if top(p.x, p.z) <= p.y - CLEAR:
		return p
	for r in [CELL, CELL * 2.0, CELL * 3.0, CELL * 4.0, CELL * 6.0]:
		for k in 12:
			var a := TAU * k / 12.0
			var q := Vector3(p.x + cos(a) * r, p.y, p.z + sin(a) * r)
			if top(q.x, q.z) <= q.y - CLEAR:
				return q
	return p


## The streets' route, from -> goal: A* on the graph between the nearest points each end sees (the nearest at all, if
## none does), the goal last; the bits off the streets at either end (into a block's yard, between its buildings) on the
## grid (_grid_path). Near (NEAR m), the grid alone. Empty if no way.
const NEAR := 220.0


static func _astar(from: Vector3, goal: Vector3) -> PackedVector2Array:
	var hq := Hitch.ts()  # (--cpuprof: nav.astar the whole, nav.grid the grid's part)
	var out := _astar2(from, goal)
	Hitch.lap_s("nav.astar", hq)
	return out


static func _astar2(from: Vector3, goal: Vector3) -> PackedVector2Array:
	var y := minf(from.y, goal.y)
	var f2 := Vector2(from.x, from.z)
	var g2 := Vector2(goal.x, goal.z)
	if f2.distance_to(g2) < NEAR:
		var gp0 := _grid_path(f2, g2, y)
		if not gp0.is_empty():
			return gp0
	var s := _nearest(from)
	var g := _nearest(goal)
	if s < 0 or g < 0:
		return _grid_path(f2, g2, y)
	if _comp_of(s) != _comp_of(g):
		# (two streets with no way between: no street search. Far apart, not the grid's either: a window that size cost 6-11 ms a
		# time for the wing over the beach (the bench, 2026-11-28); near, it was already tried above. It goes straight, the fail cached)
		return PackedVector2Array()
	var gp := _pts[g]
	# (Godot's own AStar2D over the street graph, perf 2026-11-28: the same search in GDScript, a Dictionary a step, up to
	# 4,000 points; each edge's cost its length, as AStar2D's own, so the same ways)
	if _as == null or _as.get_point_count() != _pts.size():
		_as = AStar2D.new()
		_as.reserve_space(_pts.size())
		for i in _pts.size():
			_as.add_point(i, _pts[i])
		for i in _pts.size():
			for nb in _adj[i]:
				if int(nb[0]) > i:
					_as.connect_points(i, int(nb[0]))
	var ids := _as.get_id_path(s, g)
	if ids.is_empty():
		return _grid_path(f2, g2, y)
	var mid := PackedVector2Array()
	for i in ids:
		mid.append(_pts[i])
	var out := PackedVector2Array()
	if not clear(from, Vector3(mid[0].x, y, mid[0].y)):
		out.append_array(_grid_path(f2, mid[0], y))  # (out of the yard it's in to the street)
	out.append_array(mid)
	if clear(Vector3(gp.x, y, gp.y), goal):
		out.append(g2)
	else:
		out.append_array(_grid_path(gp, g2, y))  # (off the street into the goal's yard)
	return out


## The way a -> b over the grid's open cells (8 ways round, in a window round the two, GRID_WIN m out), at height y:
## the cells' middles, b last. Empty if none.
const GRID_WIN := 80.0
const GRID_MAX := 600.0


static func _grid_path(a: Vector2, b: Vector2, y: float) -> PackedVector2Array:
	var hq := Hitch.ts()
	var out := _grid_path2(a, b, y)
	Hitch.lap_s("nav.grid", hq)
	return out


static func _grid_path2(a: Vector2, b: Vector2, y: float) -> PackedVector2Array:
	var lo := a.min(b) - Vector2(GRID_WIN, GRID_WIN)
	var hi := a.max(b) + Vector2(GRID_WIN, GRID_WIN)
	if hi.x - lo.x > GRID_MAX or hi.y - lo.y > GRID_MAX:
		return PackedVector2Array()
	var c0 := Vector2i(floori(lo.x / CELL), floori(lo.y / CELL))
	var c1 := Vector2i(floori(hi.x / CELL), floori(hi.y / CELL))
	var sc := Vector2i(floori(a.x / CELL), floori(a.y / CELL))
	var gc := Vector2i(floori(b.x / CELL), floori(b.y / CELL))
	if sc.x < c0.x or sc.y < c0.y or sc.x > c1.x or sc.y > c1.y or gc.x < c0.x or gc.y < c0.y or gc.x > c1.x or gc.y > c1.y:
		return PackedVector2Array()
	# (Godot's own AStarGrid2D over the window, perf 2026-11-28, THE SEAWALL's hold: the same search in GDScript, a Dictionary
	# look a neighbour, was 7-10 ms a time for a wingman keeping its slot near the city (wing.mv.formation). The same rules:
	# 8 ways round, never cutting a block's corner, a diagonal step 1.414 a straight one 1, straight-line distance the guess;
	# a cell is a block when its roof is over y - CLEAR; the start's and the goal's own cells always open)
	if _ag == null:
		_ag = AStarGrid2D.new()
		_ag.cell_size = Vector2.ONE
		_ag.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
		_ag.default_compute_heuristic = AStarGrid2D.HEURISTIC_EUCLIDEAN
		_ag.default_estimate_heuristic = AStarGrid2D.HEURISTIC_EUCLIDEAN
	_ag.region = Rect2i(c0, c1 - c0 + Vector2i.ONE)
	_ag.update()
	var ylim := y - CLEAR
	for cz: int in range(c0.y, c1.y + 1):
		if not _roof_rows.has(cz):
			continue
		var row: Array = _roof_rows[cz]
		for j: int in range(row.bsearch(c0.x), row.size()):
			var cx: int = row[j]
			if cx > c1.x:
				break
			var k := Vector2i(cx, cz)
			if float(_top.get(k, -INF)) > ylim and k != sc and k != gc:
				_ag.set_point_solid(k, true)
	var ids: Array[Vector2i] = _ag.get_id_path(sc, gc)
	if ids.is_empty():
		return PackedVector2Array()
	var out := PackedVector2Array()
	for i in ids.size() - 1:
		out.append(Vector2((ids[i].x + 0.5) * CELL, (ids[i].y + 0.5) * CELL))
	out.append(b)
	return out


static var _ag: AStarGrid2D = null  # (the grid's search, reused: its window set each time)
static var _as: AStar2D = null  # (the streets' search: built from _pts / _adj the first time it's needed after they change)


## The street point nearest p it can get to in a straight line (of the 8 nearest), else the nearest.
static func _nearest(p: Vector3) -> int:
	if _by_x.size() != _pts.size():  # plans append nodes until the next reset
		_by_x.assign(range(_pts.size()))
		_by_x.sort_custom(func(a: int, b: int) -> bool: return _pts[a].x < _pts[b].x)
		_xs.resize(_pts.size())
		for j: int in _by_x.size():
			_xs[j] = _pts[_by_x[j]].x
	var cand: Array = []
	var p2 := Vector2(p.x, p.z)
	var start := _xs.bsearch(p.x)
	var worst := INF
	# Walk outwards on both sides. An X gap alone can rule out the
	# rest of that side. Equal distances still go to the lower point ID.
	for step: int in [-1, 1]:
		var j := start - 1 if step < 0 else start
		while j >= 0 and j < _by_x.size():
			var i := _by_x[j]
			j += step
			var offset := p2 - _pts[i]
			if cand.size() == 8 and Vector2(offset.x, 0.0).length_squared() > worst:
				break
			var d := offset.length_squared()
			if cand.size() == 8 and d > worst:
				continue
			var at := cand.size()
			while at > 0:
				var prev: Array = cand[at - 1]
				if float(prev[0]) < d or (float(prev[0]) == d and int(prev[1]) < i):
					break
				at -= 1
			cand.insert(at, [d, i])
			if cand.size() > 8:
				cand.pop_back()
			worst = float(cand[-1][0])
	for cd in cand:
		var q: Vector2 = _pts[int(cd[1])]
		if clear(p, Vector3(q.x, p.y, q.y)):
			return int(cd[1])
	return int(cand[0][1]) if not cand.is_empty() else -1
