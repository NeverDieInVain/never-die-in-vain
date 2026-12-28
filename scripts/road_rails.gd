class_name RoadRails
## THE ROAD RAILS (the Developer 2026-12-10: "optimise the pathfinding so that beta know to basically travel down the major
## roads (which are open), to save their pathfinding costs. TSFs also need sorting out, maybe if they are below a certain
## altitude they also use the cheap pathfinding rails"): a city's big roads (CityPlan kinds MAJOR_W m wide and up: the
## avenue, the ring, the front road, the works roads) worked out once per map into a CELL m grid, so a machine in the city
## gets its way in one look-up, no search:
##  - on a big road: along it, whichever way is nearer its goal's (at a junction, the better of the two roads), with a
##    little pull back to the middle of it;
##  - off one (in a block's streets, a yard): towards the nearest big road, unless that's back the way it's come (then
##    straight at its goal: the sturdy push slides it round what's in the way, as before).
## Near its goal (NEAR m) a machine goes straight at it as before. The whole of it is for the BETA on the ground (Swarm
## _behave) and the wing below the city's roofs (CityNav.route); above them, or outside a city, nothing changes.
## Built per map by CityNav.build_grid (its plans, its roofs); cleared by CityNav.reset.

const CELL := 16.0
const MAJOR_W := 14.0  # m: a road this wide or wider is a rail
const NEAR := 140.0  # m from its goal: straight at it
const CENTRE_K := 0.04  # the pull back to a rail's middle, per m off it

## one per city: [Rect2i cells, ax1 PackedVector2Array, ax2, pull PackedVector2Array, on PackedByteArray, roof float]
static var _f: Array = []
static var _src: Array = []  # each city's cells' nearest rail cell (an index into its grid, -1 none), as _f


static func reset() -> void:
	_f.clear()
	_src.clear()


static func fields() -> Array:
	return _f


static func any() -> bool:
	return not _f.is_empty()


## A city's rails from its plan; `roof` the tallest roof in it (world y: a machine above it plus a margin flies straight).
static func add_city(cp: CityPlan, roof: float) -> void:
	if cp.nodes.is_empty():
		return
	var r := Rect2(cp.nodes[0].p, Vector2.ZERO)
	for n in cp.nodes:
		r = r.expand(n.p)
	r = r.grow(80.0)
	var x0 := floori(r.position.x / CELL)
	var z0 := floori(r.position.y / CELL)
	var nx := ceili(r.end.x / CELL) - x0 + 1
	var nz := ceili(r.end.y / CELL) - z0 + 1
	var cnt := nx * nz
	var ax1 := PackedVector2Array()
	var ax2 := PackedVector2Array()
	var pull := PackedVector2Array()
	var on := PackedByteArray()
	var dmin := PackedFloat32Array()
	ax1.resize(cnt)
	ax2.resize(cnt)
	pull.resize(cnt)
	on.resize(cnt)
	dmin.resize(cnt)
	dmin.fill(INF)
	var rails := 0
	for e in cp.edges:
		if e.kind == null or e.kind.w < MAJOR_W or e.pts.size() < 2:
			continue
		rails += 1
		var hw: float = e.kind.w * 0.5
		for i in e.pts.size() - 1:
			var a: Vector2 = e.pts[i]
			var b: Vector2 = e.pts[i + 1]
			var seg := b - a
			var sl := seg.length()
			if sl < 0.01:
				continue
			var dir := seg / sl
			var bx := Rect2(a, Vector2.ZERO).expand(b).grow(hw + CELL)
			for gz in range(maxi(floori(bx.position.y / CELL) - z0, 0), mini(floori(bx.end.y / CELL) - z0, nz - 1) + 1):
				for gx in range(maxi(floori(bx.position.x / CELL) - x0, 0), mini(floori(bx.end.x / CELL) - x0, nx - 1) + 1):
					var c := Vector2((gx + x0 + 0.5) * CELL, (gz + z0 + 0.5) * CELL)
					var t := clampf((c - a).dot(dir), 0.0, sl)
					var q := a + dir * t
					var dd := c.distance_to(q)
					if dd > hw + CELL * 0.35:
						continue
					var k := gz * nx + gx
					if on[k] == 0:
						ax1[k] = dir
						on[k] = 1
					elif absf(ax1[k].dot(dir)) < 0.7 and ax2[k] == Vector2.ZERO:
						ax2[k] = dir  # (a junction: two roads' ways)
					if dd < dmin[k]:
						dmin[k] = dd
						pull[k] = (q - c) * CENTRE_K
	# off the rails: each cell towards its nearest rail cell (a breadth-first spread from every rail cell at once)
	var src := PackedInt32Array()
	src.resize(cnt)
	src.fill(-1)
	var queue := PackedInt32Array()
	for k in cnt:
		if on[k] != 0:
			src[k] = k
			queue.append(k)
	var head := 0
	while head < queue.size():
		var k := queue[head]
		head += 1
		var gx := k % nx
		var gz := k / nx
		for o: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var ux := gx + o.x
			var uz := gz + o.y
			if ux < 0 or uz < 0 or ux >= nx or uz >= nz:
				continue
			var j := uz * nx + ux
			if src[j] < 0:
				src[j] = src[k]
				queue.append(j)
	for k in cnt:
		if on[k] == 0 and src[k] >= 0:
			var s := src[k]
			pull[k] = Vector2(float(s % nx - k % nx), float(s / nx - k / nx)).normalized()
	_f.append([Rect2i(x0, z0, nx, nz), ax1, ax2, pull, on, roof])
	_src.append(src)
	LogBatch.out("ROAD RAILS %s: %d big roads, %d of %d cells on them (%.0f m), roofs to %.0f m" % [cp.id, rails, on.count(1), cnt, CELL, roof])


## Whether (x, y, z) is inside a city's rails and over all its roofs (plus CityNav.CLEAR): nothing in its way there.
static func over_roofs(x: float, z: float, y: float) -> bool:
	var cx := floori(x / CELL)
	var cz := floori(z / CELL)
	for f in _f:
		if (f[0] as Rect2i).has_point(Vector2i(cx, cz)):
			return y > float(f[5]) + CityNav.CLEAR
	return false


## The middle of the big road's cell nearest (x, z): its own on a road. Vector2.INF outside every city.
static func nearest(x: float, z: float) -> Vector2:
	var c := Vector2i(floori(x / CELL), floori(z / CELL))
	for i in _f.size():
		var rc: Rect2i = _f[i][0]
		if not rc.has_point(c):
			continue
		var s: int = (_src[i] as PackedInt32Array)[(c.y - rc.position.y) * rc.size.x + c.x - rc.position.x]
		if s < 0:
			return Vector2.INF
		return Vector2((rc.position.x + s % rc.size.x + 0.5) * CELL, (rc.position.y + s / rc.size.x + 0.5) * CELL)
	return Vector2.INF


static func on_road(x: float, z: float) -> bool:
	var c := Vector2i(floori(x / CELL), floori(z / CELL))
	for f in _f:
		var rc: Rect2i = f[0]
		if rc.has_point(c):
			return (f[4] as PackedByteArray)[(c.y - rc.position.y) * rc.size.x + c.x - rc.position.x] != 0
	return false


## The way (unit, xz) a machine at (x, z) on the ground or under the roofs (y) should go for its goal, `gx, gz` the unit way
## straight at it, `bias` 0..1 its own (which of two near-equal ways at a junction): Vector2.ZERO when the rails don't
## apply (outside every city, over its roofs, or the rail's no help: go straight).
static func way(x: float, z: float, y: float, gx: float, gz: float, bias: float, fields_ := _f) -> Vector2:
	var cx := floori(x / CELL)
	var cz := floori(z / CELL)
	for f in fields_:
		var rc: Rect2i = f[0]
		var ux := cx - rc.position.x
		var uz := cz - rc.position.y
		if ux < 0 or uz < 0 or ux >= rc.size.x or uz >= rc.size.y:
			continue
		if y > float(f[5]) + CityNav.CLEAR:
			return Vector2.ZERO
		var k := uz * rc.size.x + ux
		var g := Vector2(gx, gz)
		var pull: Vector2 = (f[3] as PackedVector2Array)[k]
		if (f[4] as PackedByteArray)[k] == 0:
			# off the rails: to the nearest one, unless that's back the way it's come
			if pull == Vector2.ZERO or pull.dot(g) < -0.2:
				return Vector2.ZERO
			return (pull + g * 0.35).normalized()
		var a1: Vector2 = (f[1] as PackedVector2Array)[k]
		var a2: Vector2 = (f[2] as PackedVector2Array)[k]
		var d1 := a1.dot(g)
		var a := a1
		var d := d1
		if a2 != Vector2.ZERO:
			var d2 := a2.dot(g)
			if absf(d2) > absf(d1) * (0.85 + 0.3 * bias):
				a = a2
				d = d2
		var s := 1.0 if d > 0.0 or (absf(d) < 0.05 and bias > 0.5) else -1.0
		return (a * s + pull).normalized()
	return Vector2.ZERO
