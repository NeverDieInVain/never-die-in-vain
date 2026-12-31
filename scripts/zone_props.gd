extends RefCounted
## The scenery of a map zone (data/zones/<id>.json), built into a Props node at load: the
## airfield (hard: hangars, tower, gantries, tanks; breakable: prefab huts, the perimeter fence),
## the villages and farmsteads (every building breakable: houses, barns, sheds, storehouses,
## silos, greenhouses, fences), forests and hedgerow trees from the zone map, and the telegraph
## line along the road. Everything is seeded from the zone's seed, in a fixed order, so prop ids
## match on every machine (the network sends only ids).


var p  # the Props node
var rng := RandomNumberGenerator.new()
var zd: Dictionary
var _placed: Array = []  # [Vector2 centre, radius] of every building so far (no overlaps)

# Wall colours: weathered timber, dark cedar, cream and grey render, white plaster, prefab beige.
const TIMBER := [Color(0.50, 0.40, 0.29), Color(0.42, 0.33, 0.24), Color(0.36, 0.28, 0.21), Color(0.56, 0.47, 0.35)]
const RENDER := [Color(0.74, 0.71, 0.63), Color(0.66, 0.65, 0.61), Color(0.70, 0.64, 0.52), Color(0.60, 0.62, 0.60)]
const PLASTER := Color(0.86, 0.85, 0.80)
const PREFAB := [Color(0.62, 0.60, 0.50), Color(0.48, 0.52, 0.42), Color(0.66, 0.66, 0.62)]
const SILO_COL := [Color(0.72, 0.72, 0.70), Color(0.40, 0.50, 0.60), Color(0.62, 0.58, 0.50)]
const BARN_COL := [Color(0.50, 0.24, 0.18), Color(0.45, 0.38, 0.28), Color(0.40, 0.40, 0.38)]


func _init(props) -> void:
	p = props
	zd = Terrain.zone_data
	rng.seed = int(zd.get("seed", 1))


func build() -> void:
	build_a()
	build_b()


var _tz := PackedInt64Array([0, 0, 0, 0, 0])


## The buildings: the airfield, the villages, towns and sites, the farms, committed (Props.build_parts: a
## frame may be drawn between this and build_b).
func build_a() -> void:
	var t0 := Time.get_ticks_msec()
	for f in zd.get("features", []):
		if String(f.get("type", "")) == "city":
			CityBuild._preload()  # (THE CITY PLANNER's textures and cars loading from now, behind the zone's other building)
			break
	_airfield()
	HiveSite.attach(p)  # (THE HIVE: its monument, gates and wrecks, on a zone with a "hive" block; else nothing)
	HiveTunnels.attach(p)  # (THE HIVE'S TUNNELS: the stab's kit, its floors and walls, on a zone with a "tunnels" block; else nothing)
	SeawallSite.attach(p)  # (THE SEAWALL: its wall's sections, on a zone with a "wall" feature; else nothing)
	var t1 := Time.get_ticks_msec()
	CityBuild.trims.clear()  # (THE CITY PLANNER's gates: this zone's own, filled as its cities build)
	CityGrade.reset()  # (and its walking grids)
	for v in zd.get("villages", []):
		_village(v)
	# A built zone's towns and sites (scripts/zone_builder.gd features; kitayama has none).
	for f in zd.get("features", []):
		match String(f["type"]):
			"town":
				if String(f.get("style", "village")) == "village":
					_village({"id": f["id"], "x": f["c"][0], "z": f["c"][1], "r": f["r"], "houses": f.get("houses", 24)})
				else:
					_town(f)
			"farp", "post", "pad":
				_site(f)
			"city":
				# (THE CITY PLANNER, the Developer 2026-11-18: a plan's roads, junctions, pavements, lots and buildings, scripts/city_build.gd)
				CityBuild.build(p, f)
				if f.has("landmarks"):
					_landmarks(f, "city_" + String(f.get("id", "")))  # (SHIOMI's castle in its park block: the plan leaves it the block)
			"sado_terminal":
				load("res://scripts/sado_site.gd").new().build(p, f)
			"ashfall":
				load("res://scripts/ashfall.gd").new().build(p)
			"industry":
				# (an industrial zone: factories, warehouses, a junkyard, a tank farm or a concrete yard: scripts/industry.gd)
				if ResourceLoader.exists("res://scripts/industry.gd"):
					load("res://scripts/industry.gd").build(self, p, f)
	if bool(zd.get("arterial_streets", false)):
		# (THE ARTERIALS AS STREETS, Props.paved_street: THE SEAWALL's curved network roads in the streets' own mesh and look)
		var ai := 0
		for f in zd.get("features", []):
			if String(f.get("type", "")) != "road" or not bool(f.get("paved", false)):
				continue
			# (THE LINKS, _ring_links: an end carried on to a town's ring road)
			var nm := String(f.get("name", ""))
			var pts := Terrain.road_curve(f, 10.0)
			if String(f.get("class", "")) == "arterial":
				if p.road_ext.has(nm + ":0"):
					var pre: PackedVector2Array = (p.road_ext[nm + ":0"] as PackedVector2Array).duplicate()
					pre.reverse()
					pre.append_array(pts)
					pts = pre
				if p.road_ext.has(nm + ":1"):
					pts.append_array(p.road_ext[nm + ":1"])
				pts = CityBuild.trim_road(nm, pts)  # (THE CITY PLANNER: an end at a city's gate stops at its junction's edge)
				if pts.size() < 2:
					continue
				# (a road with "gate_w", KUNIHARA's: as wide as the city's own street at each gate it's trimmed to, Props.gate_width)
				var gates: Array = []
				if f.has("gate_w"):
					for end in 2:
						if float(CityBuild.trims.get("%s:%d" % [nm, end], 0.0)) > 0.0:
							gates.append([pts[0] if end == 0 else pts[pts.size() - 1], float(f["gate_w"])])
				p.paved_street(pts, Terrain.ARTERIAL_HW * 2.0, 0.2 + 0.02 * ai, gates)
				ai += 1
			else:
				for end in 2:  # (an expressway: a link street of the arterials' section from its end, under its own asphalt's edge)
					var key := nm + (":0" if end == 0 else ":1")
					if p.road_ext.has(key):
						var link := PackedVector2Array([pts[0] if end == 0 else pts[pts.size() - 1]])
						link.append_array(p.road_ext[key])
						p.paved_street(link, Terrain.ARTERIAL_HW * 2.0, 0.2 + 0.02 * ai)
						ai += 1
		if p.country_cells > 0:
			LogBatch.out("COUNTRY ROADS %s: %d roads, %d quads" % [String(zd.get("id", "")), ai, p.country_cells])
	var t2 := Time.get_ticks_msec()
	_farms(int(zd.get("farms", 0)))
	_mission_farms()
	var t3 := Time.get_ticks_msec()
	p.commit_buildings()
	var t4 := Time.get_ticks_msec()
	_tz = PackedInt64Array([t1 - t0, t2 - t1, t3 - t2, t4 - t3, 0])


## The trees and the telegraph poles, and the log line.
func build_b() -> void:
	var t4 := Time.get_ticks_msec()
	_trees()
	_ttrees = _ttrees.filter(func(e): return not p.on_road(e[0], e[1], 1.1 * float(e[3])))  # (NO TREE IN THE ROAD)
	if not _ttrees.is_empty():  # (DRESS: the dressed towns' street, garden and grove trees)
		p.cosmetic_trees(p, _ttrees)
		LogBatch.out("ZONE town trees: %d" % _ttrees.size())
		_ttrees.clear()
	var t5 := Time.get_ticks_msec()
	p.zone_poles()
	LogBatch.out("ZONE props: airfield %d ms, villages %d, farms %d, commit %d, trees %d, poles %d ms | %d breakables (%d buildings)" % [
		_tz[0], _tz[1], _tz[2], _tz[3], t5 - t4, Time.get_ticks_msec() - t5, p.tree_solids.size(), p.building_count])


# --- placement helpers ---------------------------------------------------------------

## Free ground for a footprint of radius r at (x, z): off the road and the telegraph line, out
## of the water, not too steep, clear of everything placed.
## (TOWN SCALE: a town's "block_scale" k, the Developer 2026-11-04 "one city block is too small to be realistic ...
## maybe double it", "bigger buildings, so theres less models, TSFs seem to dwarf them"): the town is laid out as ever
## round its centre _tc with its radius / k, then everything it places is spread out k times from the centre (the
## blocks k times as big, so a quarter of them at 2), its buildings' footprints k times as big and their heights times
## _th ("height_scale"), its streets wider. _free / _claim / _put / _town_tree and the grid streets map through _w;
## world-placed things (landmarks, the grove, the old quarter, the main road's trees) are placed with it off.
var _ts := 1.0
var _th := 1.0
var _tc := Vector2.ZERO


func _w(v: Vector2) -> Vector2:
	return v if _ts == 1.0 else _tc + (v - _tc) * _ts


## (ROUGH EDGE, the Developer 2026-11-04 "give Shiomi an irregular, natural outline instead of a circle": a town's "rough"
## a, 0..~0.25) The town's edge as a radius toward d (from its centre, the layout's terms): r times one plus a few
## overlapping waves round it (3, 5 and 9 to the turn, their phases from the town's id: the same on every machine): bays
## cut in up to a fraction a of r, never out past r. 0: the circle, r, exactly as before.
var _rough := 0.0
var _rough_f := {}


func _edge_r(d: Vector2, r: float) -> float:
	return r if _rough <= 0.0 else r * Terrain.town_edge_k(_rough_f, d)


## THE WALL ROAD (THE SEAWALL, the Developer 2026-11-11: "roads still mis matched here"): Shiomi's rough edge reached past the
## paved road along the back of the wall, so its ring road ran alongside and across it and its grid streets crossed it, leaving
## stubs between it and the wall. A town's streets and ring stop at that road: it is the town's edge on the wall's side.
## _wr_d: the road's mean distance behind the wall's line (< 0: no wall, or no paved road along it).
var _wr_d := -2.0
var _wr_wall := PackedVector2Array()
var _wr_sea := Vector2.ZERO


## How far world point q is landward of the wall road's centre line (m; < 0 between it and the wall; INF: no wall road).
func _landward(q: Vector2) -> float:
	if _wr_d < -1.5:
		_wr_d = -1.0
		for f in zd.get("features", []):
			if String(f.get("type", "")) == "wall":
				for w in f["pts"]:
					_wr_wall.append(Vector2(float(w[0]), float(w[1])))
				_wr_sea = Vector2(float(f["sea"][0]), float(f["sea"][1]))
		if _wr_wall.size() >= 2:
			for f in zd.get("features", []):
				if String(f.get("type", "")) == "road" and bool(f.get("paved", false)):
					var lo := INF
					var hi := -INF
					var sum := 0.0
					var pts := Terrain.road_curve(f, 50.0)
					for q2 in pts:
						var ws := Terrain._wall_side(q2, _wr_wall, _wr_sea)
						lo = minf(lo, ws)
						hi = maxf(hi, ws)
						sum += ws
					if lo > 40.0 and hi < 400.0:
						_wr_d = sum / pts.size()
	if _wr_d < 0.0:
		return INF
	return Terrain._wall_side(q, _wr_wall, _wr_sea) - _wr_d


## The point between world points a and b where _landward crosses `at` (one side each), by halving.
func _wr_cross(a: Vector2, b: Vector2, at: float) -> Vector2:
	var sa := _landward(a) > at
	for i in 14:
		var m := (a + b) * 0.5
		if (_landward(m) > at) == sa:
			a = m
		else:
			b = m
	return (a + b) * 0.5


## (TOWN SCALE) Is a building of half-size `half` (layout metres) at v clear of the main road and its pole line? A big
## block beside the road would otherwise build its street front out over it (the road is far wider than a street).
func _off_road(v: Vector2, half: float) -> bool:
	if _ts == 1.0:
		return true
	var wv := _w(v)
	var rd := wv.x - Terrain.road_x(wv.y)
	var rz: Array = Terrain.zone_data.get("road_z", [-1.0e9, 1.0e9])
	if wv.y < float(rz[0]) or wv.y > float(rz[1]):
		return true
	return absf(rd) >= 19.0 + half * _ts and absf(rd - Props.POLE_SIDE) >= 3.0 + half * _ts


func _free(x: float, z: float, r: float) -> bool:
	if _ts != 1.0:
		var wv := _w(Vector2(x, z))
		x = wv.x
		z = wv.y
		r *= _ts
	if not Terrain.in_bounds(x, z):
		return false
	var rd := x - Terrain.road_x(z)
	var clear := 20.0 + r if _ts == 1.0 else 17.0 + r * 0.75  # (TOWN SCALE: a big block's building up to the pavement)
	if absf(rd) < clear or absf(rd - Props.POLE_SIDE) < 4.0 + r:
		return false
	if Terrain.paved_img != null and absf(Terrain.paved_sd(x, z)) < Terrain.paved_hw(x, z) + 6.0 + (r if _ts == 1.0 else r * 0.75):
		return false  # (THE ROAD NETWORK: off every paved road too, its asphalt and pavement)
	var zm := Terrain.zone_at(x, z)
	if zm.b > 0.05:
		return false
	if Terrain.normal(x, z).y < 0.94:
		return false
	var c := Vector2(x, z)
	for e in _placed:
		if c.distance_to(e[0]) < r + float(e[1]):
			return false
	return true


## One of a palette, from the seeded generator (never the global one: every machine must agree).
func _pick(list: Array) -> Color:
	return list[rng.randi() % list.size()]


func _claim(x: float, z: float, r: float) -> void:
	_placed.append([_w(Vector2(x, z)), r * _ts])


## A building of `kind` with footprint w x d (x, z before yaw) and height h, standing at (x, z).
func _put(kind: int, x: float, z: float, yaw: float, w: float, d: float, h: float, wall: Color, roof: int, group: String) -> void:
	if _ts != 1.0:
		var wv := _w(Vector2(x, z))
		x = wv.x
		z = wv.y
		w *= _ts
		d *= _ts
		h *= _th
	var g: float = p.ground_under(x, z, yaw, w * 0.5, d * 0.5)
	p.add_building(kind, Vector3(x, g, z), yaw, Vector3(w, h, d), wall, roof, group)


# --- villages ------------------------------------------------------------------------

## A village: houses fronting the main road and a few lanes off it, storehouses and sheds in
## the gaps, greenhouses and a barn or two round the edge; lanes drawn as gravel strips.
func _village(v: Dictionary) -> void:
	var c := Vector2(float(v["x"]), float(v["z"]))
	var r := float(v["r"])
	var want := int(v["houses"])
	var group := "v_" + String(v["id"])
	var lanes: Array = []  # [start, end] in world xz
	# Along the main road where it passes, else a spine through the centre.
	var rz0 := c.y - r
	var rz1 := c.y + r
	var road_near := absf(Terrain.road_x(c.y) - c.x) < r
	if road_near:
		lanes.append([Vector2(Terrain.road_x(rz0), rz0), Vector2(Terrain.road_x(rz1), rz1), true])
	else:
		var a := rng.randf() * PI
		var dir := Vector2(cos(a), sin(a))
		lanes.append([c - dir * r, c + dir * r, false])
	# Side lanes off the spine.
	var spine: Array = lanes[0]
	for k in rng.randi_range(2, 4):
		var t := rng.randf_range(0.2, 0.8)
		var from: Vector2 = (spine[0] as Vector2).lerp(spine[1], t)
		var sd: Vector2 = ((spine[1] as Vector2) - (spine[0] as Vector2)).normalized()
		var side := 1.0 if k % 2 == 0 else -1.0
		var dir := sd.rotated(side * rng.randf_range(1.2, 1.9))
		var length := r * rng.randf_range(0.6, 1.0)
		var start := from + dir * (26.0 if (spine[2] as bool) else 4.0)
		lanes.append([start, start + dir * length, false])
	for i in range(1, lanes.size()):
		p.lane(lanes[i][0], lanes[i][1], 4.0)
	if not road_near:
		p.lane(lanes[0][0], lanes[0][1], 5.0)
	var placed := 0
	# Houses face the lanes, both sides, every 15-24 m.
	for pass_i in 2:
		for ln in lanes:
			var a: Vector2 = ln[0]
			var b: Vector2 = ln[1]
			var dir := (b - a).normalized()
			var nrm := Vector2(-dir.y, dir.x)
			var length := a.distance_to(b)
			var s := rng.randf_range(4.0, 14.0) + pass_i * 9.0
			var off_road: float = 32.0 if (ln[2] as bool) else 13.0
			while s < length and placed < want:
				for side in [-1.0, 1.0]:
					if placed >= want:
						break
					var setback: float = off_road + rng.randf_range(0.0, 6.0) + pass_i * 22.0
					var q: Vector2 = a + dir * s + nrm * side * setback
					if q.distance_to(c) > r * 1.08:
						continue
					placed += _plot(q, atan2(-dir.y, dir.x) + (0.0 if side > 0.0 else PI), group, pass_i)  # front (-z) to the lane
				s += rng.randf_range(15.0, 24.0)
	# Round the edge: greenhouses in rows, a barn or two, sheds.
	for k in 10:
		var a := rng.randf() * TAU
		var q := c + Vector2(cos(a), sin(a)) * r * rng.randf_range(0.95, 1.3)
		var yaw := rng.randf() * TAU
		if rng.randf() < 0.55:
			_greenhouses(q, yaw, rng.randi_range(2, 4), group)
		elif _free(q.x, q.y, 14.0):
			_claim(q.x, q.y, 14.0)
			_put(Props.KIND_BARN, q.x, q.y, yaw, rng.randf_range(10.0, 14.0), rng.randf_range(16.0, 22.0), rng.randf_range(9.0, 12.0), _pick(BARN_COL), rng.randi_range(0, 7), group)
	# A community hall / school in the big villages.
	if want >= 40:
		for attempt in 30:
			var q := c + Vector2(rng.randf_range(-0.6, 0.6), rng.randf_range(-0.6, 0.6)) * r
			if _free(q.x, q.y, 24.0):
				_claim(q.x, q.y, 24.0)
				_put(Props.KIND_HALL, q.x, q.y, rng.randf() * TAU, 34.0, 12.0, 10.0, RENDER[rng.randi() % RENDER.size()], 1, group)
				break


## One house plot: a house (one or two storeys), sometimes a storehouse or shed beside it and a
## fence along the front. Returns 1 if a house went up.
func _plot(q: Vector2, yaw: float, group: String, pass_i: int) -> int:
	var two := rng.randf() < 0.35
	var w := rng.randf_range(8.5, 11.5)
	var d := rng.randf_range(7.0, 9.0)
	if not _free(q.x, q.y, maxf(w, d) * 0.6):
		return 0
	_claim(q.x, q.y, maxf(w, d) * 0.6)
	var wall: Color = _pick(TIMBER) if rng.randf() < 0.55 else _pick(RENDER)
	var roof: int = [0, 0, 0, 1, 1, 2, 3, 4, 5][rng.randi() % 9]
	if two:
		_put(Props.KIND_HOUSE2, q.x, q.y, yaw, w, d, rng.randf_range(8.0, 9.0), wall, roof, group)
	else:
		_put(Props.KIND_HOUSE1, q.x, q.y, yaw, w, d, rng.randf_range(5.2, 6.2), wall, roof, group)
	var bx := Basis(Vector3.UP, yaw)
	var right := bx * Vector3(1, 0, 0)
	var back := bx * Vector3(0, 0, 1)
	var extra := rng.randf()
	if extra < 0.18:
		var s := q + Vector2(right.x, right.z) * (w * 0.5 + 5.5) + Vector2(back.x, back.z) * 3.0
		if _free(s.x, s.y, 5.0):
			_claim(s.x, s.y, 5.0)
			_put(Props.KIND_KURA, s.x, s.y, yaw, 5.5, 7.5, rng.randf_range(7.0, 8.0), PLASTER, 0 if rng.randf() < 0.7 else 5, group)
	elif extra < 0.5:
		var s := q - Vector2(right.x, right.z) * (w * 0.5 + 3.5) + Vector2(back.x, back.z) * 2.0
		if _free(s.x, s.y, 3.0):
			_claim(s.x, s.y, 3.0)
			_put(Props.KIND_SHED, s.x, s.y, yaw, rng.randf_range(3.5, 5.0), rng.randf_range(3.0, 4.0), rng.randf_range(2.8, 3.4), _pick(TIMBER), 6 if rng.randf() < 0.6 else 7, group)
	if pass_i == 0 and rng.randf() < 0.4:
		# A low fence along the front of the plot.
		var front := -back
		var fc := q + Vector2(front.x, front.z) * (d * 0.5 + 4.0)
		_fence_run(fc - Vector2(right.x, right.z) * (w * 0.5 + 2.0), fc + Vector2(right.x, right.z) * (w * 0.5 + 2.0), group)
	return 1


func _greenhouses(q: Vector2, yaw: float, n: int, group: String) -> void:
	var bx := Basis(Vector3.UP, yaw)
	var across := bx * Vector3(1, 0, 0)
	for i in n:
		var s := q + Vector2(across.x, across.z) * (i * 7.5)
		if not _free(s.x, s.y, 9.0):
			continue
		_claim(s.x, s.y, 9.0)
		_put(Props.KIND_GREENHOUSE, s.x, s.y, yaw, 5.6, rng.randf_range(18.0, 26.0), 3.0, Color(1, 1, 1), 0, group)


## Fence panels (~10 m) from a to b.
func _fence_run(a: Vector2, b: Vector2, group: String) -> void:
	var length := a.distance_to(b)
	var n := maxi(1, roundi(length / 10.0))
	var dir := (b - a) / n
	var yaw := atan2(-dir.y, dir.x)  # the panel's local x runs along the line
	for i in n:
		var m := a + dir * (i + 0.5)
		if absf(m.x - Terrain.road_x(m.y)) < 18.0 or Terrain.zone_at(m.x, m.y).b > 0.05:
			continue
		p.add_building(Props.KIND_FENCE, Vector3(m.x, Terrain.height(m.x, m.y), m.y), yaw, Vector3(dir.length(), 1.4, 0.3), TIMBER[1], 0, group)


# --- farmsteads ----------------------------------------------------------------------

## Farmsteads out in the fields: a farmhouse, a barn, a shed or two, often a silo and a run of
## greenhouses, and a fenced yard. Spread out, never inside a village.
func _farms(count: int) -> void:
	var made := 0
	var villages: Array = zd.get("villages", [])
	var flat: Array = zd["base"]["flat"] if zd.has("base") else [0, 0, 0, 0]
	for attempt in count * 40:
		if made >= count:
			break
		var x := rng.randf_range(-15000.0, 15000.0)
		var z := rng.randf_range(-15000.0, 15000.0)
		var zm := Terrain.zone_at(x, z)
		if zm.g < 0.6:
			continue
		var ok := true
		for v in villages:
			if Vector2(x - float(v["x"]), z - float(v["z"])).length() < float(v["r"]) + 380.0:
				ok = false
				break
		if not ok or (x > float(flat[0]) - 300.0 and x < float(flat[2]) + 300.0 and z > float(flat[1]) - 300.0 and z < float(flat[3]) + 300.0):
			continue
		for e in _placed:
			if Vector2(x, z).distance_to(e[0]) < 320.0:
				ok = false
				break
		if not ok or not _free(x, z, 30.0):
			continue
		var fyaw := _farmstead(Vector2(x, z), "f_%d_%d" % [floori(x / 2000.0), floori(z / 2000.0)])
		p.farmsteads.append(Vector2(x, z))
		p.farmstead_yaws.append(fyaw)
		made += 1
	if "--farmlog" in OS.get_cmdline_user_args():
		for i in p.farmsteads.size():
			LogBatch.out("FARMSTEAD %d %.0f %.0f %.3f" % [i, p.farmsteads[i].x, p.farmsteads[i].y, p.farmstead_yaws[i]])


## A story's own farmsteads (its story block's "farmsteads": [{"at": [x, z], "yaw_deg": d}], that mission only, on
## its zone): FIREFLIES' Nishi-sawa farmhouse, moved off its hill onto open ground (the Developer 2026-10-20).
## The zone's own house, barn, sheds and yard, each from its own seed (its place), built after the zone's
## farms: nothing the zone placed moves. Listed in Props.farmsteads as the zone's are ("farm:x,z" finds it).
func _mission_farms() -> void:
	var mid := String(Game.mission_id)
	var path := "res://data/missions/%s.json" % mid
	if mid == "" or not FileAccess.file_exists(path):
		return
	var md = Mods.read_json(path)
	if not (md is Dictionary) or String(md.get("zone", "")) != Terrain.zone or not (md.get("story") is Dictionary):
		return
	var keep := rng.state
	for f in md["story"].get("farmsteads", []):
		if not (f is Dictionary) or not (f.get("at") is Array):
			continue
		var q := Vector2(float(f["at"][0]), float(f["at"][1]))
		rng.seed = hash("%s|%d|%d" % [mid, roundi(q.x), roundi(q.y)])
		var fyaw := _farmstead(q, "f_story_%d_%d" % [roundi(q.x), roundi(q.y)], deg_to_rad(float(f.get("yaw_deg", -1.0))) if f.has("yaw_deg") else -1.0)
		p.farmsteads.append(q)
		p.farmstead_yaws.append(fyaw)
		LogBatch.out("ZONE story farmstead %.0f %.0f yaw %.2f (%s)" % [q.x, q.y, fyaw, mid])
	rng.state = keep


func _farmstead(q: Vector2, group: String, fixed_yaw := -1.0) -> float:
	var yaw := rng.randf() * TAU
	if fixed_yaw >= 0.0:
		yaw = fixed_yaw
	var bx := Basis(Vector3.UP, yaw)
	var r3 := bx * Vector3(1, 0, 0)
	var b3 := bx * Vector3(0, 0, 1)
	var right := Vector2(r3.x, r3.z)
	var back := Vector2(b3.x, b3.z)
	_claim(q.x, q.y, 8.0)
	var wall: Color = _pick(TIMBER) if rng.randf() < 0.6 else _pick(RENDER)
	if rng.randf() < 0.5:
		_put(Props.KIND_HOUSE2, q.x, q.y, yaw, rng.randf_range(9.0, 12.0), rng.randf_range(7.5, 9.0), rng.randf_range(8.0, 9.0), wall, rng.randi_range(0, 5), group)
	else:
		_put(Props.KIND_HOUSE1, q.x, q.y, yaw, rng.randf_range(11.0, 14.0), rng.randf_range(8.0, 10.0), rng.randf_range(5.5, 6.5), wall, rng.randi_range(0, 5), group)
	var barn := q + right * rng.randf_range(20.0, 26.0) + back * rng.randf_range(4.0, 12.0)
	if _free(barn.x, barn.y, 13.0):
		_claim(barn.x, barn.y, 13.0)
		_put(Props.KIND_BARN, barn.x, barn.y, yaw + PI * 0.5, rng.randf_range(11.0, 14.0), rng.randf_range(18.0, 24.0), rng.randf_range(10.0, 12.5), _pick(BARN_COL), rng.randi_range(0, 7), group)
		if rng.randf() < 0.55:
			var silo := barn + back * 15.0 + right * 4.0
			if _free(silo.x, silo.y, 4.0):
				_claim(silo.x, silo.y, 4.0)
				var sr := rng.randf_range(2.6, 3.4)
				_put(Props.KIND_SILO, silo.x, silo.y, 0.0, sr * 2.0, sr * 2.0, rng.randf_range(12.0, 16.0), _pick(SILO_COL), 6, group)
	for k in rng.randi_range(1, 2):
		var s := q - right * rng.randf_range(13.0, 18.0) + back * (k * 9.0 - 2.0)
		if _free(s.x, s.y, 3.5):
			_claim(s.x, s.y, 3.5)
			_put(Props.KIND_SHED, s.x, s.y, yaw, rng.randf_range(4.0, 6.0), rng.randf_range(3.5, 4.5), rng.randf_range(2.8, 3.4), _pick(TIMBER), 6 if rng.randf() < 0.5 else 7, group)
	if rng.randf() < 0.45:
		_greenhouses(q - back * 34.0 - right * 10.0, yaw + PI * 0.5, rng.randi_range(2, 5), group)
	# The yard fence: a rectangle round the buildings, with a gate gap at the front.
	var hw := 34.0
	var hd := 24.0
	var cn := q + right * 6.0 + back * 4.0
	var corners := [cn - right * hw - back * hd, cn + right * hw - back * hd, cn + right * hw + back * hd, cn - right * hw + back * hd]
	for i in 4:
		var a: Vector2 = corners[i]
		var b: Vector2 = corners[(i + 1) % 4]
		if i == 0:
			var mid := (a + b) * 0.5
			_fence_run(a, mid - (b - a).normalized() * 5.0, group)
			_fence_run(mid + (b - a).normalized() * 5.0, b, group)
		else:
			_fence_run(a, b, group)
	return yaw


# --- the airfield --------------------------------------------------------------------

## Kitayama Forward Airfield: hangars and gantries along the apron's west side, the tower, fuel
## tanks, prefab barracks (breakable), runway edge lights, the TSF launch pad, a perimeter fence.
func _airfield() -> void:
	if not zd.has("base"):
		return
	var b: Dictionary = zd["base"]
	var ap: Array = b["apron"]
	var flat: Array = b["flat"]
	var rw: Dictionary = b["runway"]
	var gy := float(b["height"])
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hangar_wall := Color(0.47, 0.49, 0.45)
	var hangar_roof := Color(0.38, 0.41, 0.38)
	var steel := Color(0.30, 0.30, 0.32)
	var yellow := Color(0.66, 0.54, 0.18)
	var bst: SurfaceTool = p.begin_bst()  # the buildings: hangars, the tower, the tanks (building shader)
	# The base kit (scripts/base_kit.gd): where it has a model, the old geometry goes to a throwaway builder (the
	# collision boxes are still made here, exactly as before) and the kit's model is placed instead.
	var kb := BaseKit.Batch.new()
	var junk_st := SurfaceTool.new()
	junk_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var junk_bst: SurfaceTool = p.begin_bst()
	var used_st := false
	var used_bst := false
	# Hangars: arched roofs, doors facing the apron (east): two stand open, lit inside; the rest are shut.
	var hx := float(ap[0]) + 4.0
	for i in 5:
		var z0 := float(ap[1]) + 40.0 + i * 64.0
		var hk := "hangar_arch" if i == 1 or i == 3 else "hangar_arch_shut"
		var hxf := Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(hx - 23.0, gy, z0 + 27.0))
		if kb.add(hk, hxf):
			kb.add_digits(str(i + 1), hxf * Transform3D(Basis(Vector3.UP, PI).scaled(Vector3(4.0, 4.0, 4.0)), Vector3(-23.9, 5.0, -23.04)))
			_hangar(junk_bst, Vector3(hx - 46.0, gy, z0), 46.0, 54.0, 17.0, hangar_wall, hangar_roof)
		else:
			_hangar(bst, Vector3(hx - 46.0, gy, z0), 46.0, 54.0, 17.0, hangar_wall, hangar_roof)
			used_bst = true
	# Maintenance gantries (TSF cages) along the apron north of the hangars.
	for i in 4:
		var gz := float(ap[1]) + 380.0 + i * 46.0
		var gx := float(ap[0]) + 30.0
		if kb.add("gantry_cage", Transform3D(Basis(), Vector3(gx, gy, gz))):
			_gantry(junk_st, Vector3(gx, gy, gz), steel, yellow)
		else:
			_gantry(st, Vector3(gx, gy, gz), steel, yellow)
			used_st = true
	# Control tower on the apron's north-east corner (its door toward the apron).
	var tx := float(ap[2]) - 30.0
	var tz := float(ap[1]) - 40.0
	if b.get("tower") is Array:
		# (a base's own tower spot: kitayama v3's field is flown out of to the north-west, across the apron's
		# north-east corner, so its tower stands at the south-east one)
		tx = float(b["tower"][0])
		tz = float(b["tower"][1])
	var tw := Props.BS.CONCRETE
	var tp := Props.BP.TOWER
	var tower_kit := kb.add("control_tower", Transform3D(Basis(Vector3.UP, PI), Vector3(tx, gy, tz)))
	var keep_bst := bst
	var keep_st := st
	if tower_kit:
		bst = junk_bst
		st = junk_st
	else:
		used_bst = true
		used_st = true
	p._fbox(bst, AABB(Vector3(tx - 6.0, gy - 2.0, tz - 6.0), Vector3(12.0, 26.0, 12.0)), Color(0.66, 0.64, 0.58, 0.0), {"f": [tw, tp, Color(tx - 6.0, tx + 6.0, gy, gy + 24.0)],
		"b": [tw, tp, Color(tx - 6.0, tx + 6.0, gy, gy + 24.0)], "r": [tw, tp, Color(tz - 6.0, tz + 6.0, gy, gy + 24.0)], "l": [tw, tp, Color(tz - 6.0, tz + 6.0, gy, gy + 24.0)]})
	p._nofc(bst)
	p._box(st, AABB(Vector3(tx - 8.0, gy + 24.0, tz - 8.0), Vector3(16.0, 5.0, 16.0)), Color(0.32, 0.42, 0.46))  # glass cab
	p._box(st, AABB(Vector3(tx - 8.6, gy + 29.0, tz - 8.6), Vector3(17.2, 0.8, 17.2)), Color(0.4, 0.4, 0.38))
	p._box(st, AABB(Vector3(tx - 0.3, gy + 29.8, tz - 0.3), Vector3(0.6, 7.0, 0.6)), steel)  # mast
	p._box(st, AABB(Vector3(tx - 2.5, gy + 36.0, tz - 0.6), Vector3(5.0, 1.2, 1.2)), steel)  # radar bar
	p.solids.append(AABB(Vector3(tx - 8.0, gy - 2.0, tz - 8.0), Vector3(16.0, 32.0, 16.0)))
	bst = keep_bst
	st = keep_st
	# Fuel farm south of the hangars.
	for i in 3:
		var fx := float(ap[0]) + 20.0 + i * 26.0
		var fz := float(ap[3]) + 60.0
		var tb := bst
		if kb.add("fuel_tank", Transform3D(Basis().scaled(Vector3(1.5, 1.15, 1.5)), Vector3(fx, gy - 0.5, fz))):
			tb = junk_bst
		else:
			used_bst = true
		p._fc(tb, Color(fx - 9.0, fx + 9.0, gy, gy + 10.0), Color(Props.BS.STEEL, 0, 1, 0.5))
		p._prism(tb, Vector3(fx, gy - 1.0, fz), 9.0, 9.0, 11.0, 10, Color(0.62, 0.62, 0.58, 0.0), Color(), false)
		p._nofc(tb)
		p._prism(tb, Vector3(fx, gy + 10.0, fz), 9.0, 2.0, 2.2, 10, Color(0.55, 0.55, 0.52, 0.0), Color(0.5, 0.5, 0.48, 0.0), true)
		p.solids.append(AABB(Vector3(fx - 9.0, gy - 1.0, fz - 9.0), Vector3(18.0, 13.2, 18.0)))
	# The launch pad: a raised concrete square with a yellow ring and cross.
	var pad: Dictionary = zd["waypoints"].get("pad", {})
	if not pad.is_empty():
		var px := float(pad["x"])
		var pz := float(pad["z"])
		var py := Terrain.height(px, pz)
		if kb.add("launch_pad", Transform3D(Basis(), Vector3(px, py, pz))):
			st = junk_st
		else:
			used_st = true
		p._box(st, AABB(Vector3(px - 22.0, py - 1.0, pz - 22.0), Vector3(44.0, 1.25, 44.0)), Color(0.6, 0.6, 0.57))
		for k in 16:
			var a := TAU * k / 16.0
			var c := Vector3(px + cos(a) * 15.0, py + 0.26, pz + sin(a) * 15.0)
			p._box(st, AABB(c - Vector3(1.6, 0.0, 1.6), Vector3(3.2, 0.05, 3.2)), yellow)
		p._box(st, AABB(Vector3(px - 8.0, py + 0.26, pz - 0.6), Vector3(16.0, 0.05, 1.2)), yellow)
		p._box(st, AABB(Vector3(px - 0.6, py + 0.26, pz - 8.0), Vector3(1.2, 0.05, 16.0)), yellow)
		_claim(px, pz, 30.0)
		st = keep_st
	# Runway edge lights every 60 m.
	var hw := float(rw["half_width"]) + 2.0
	var z := float(rw["z0"])
	while z <= float(rw["z1"]):
		for s in [-1.0, 1.0]:
			var lx: float = float(rw["x"]) + s * hw
			if not kb.add("runway_light", Transform3D(Basis(), Vector3(lx, Terrain.height(lx, z), z))):
				p._box(st, AABB(Vector3(lx - 0.25, Terrain.height(lx, z), z - 0.25), Vector3(0.5, 0.7, 0.5)), Color(0.85, 0.8, 0.5))
				used_st = true
		z += 60.0
	# The prefab barracks and offices behind the tower, from the kit (barracks_18x7_1 / _2: the old huts' size;
	# the Developer 2026-10-19 "concrete blocks of the military base have no texture": they were the town's
	# breakable hut, plain pale panels). Hard now, as the other base buildings (a collision box each).
	var huts_kit := BaseKit.has("barracks_18x7_1") and BaseKit.has("barracks_18x7_2")
	if huts_kit:
		for i in 6:
			var hp := _hut_spot(ap, i)
			var hb := Basis(Vector3.UP, PI * 0.5)
			var hg: float = p.ground_under(hp.x, hp.y, PI * 0.5, 9.0, 3.5)
			kb.add("barracks_18x7_1" if i < 3 else "barracks_18x7_2", Transform3D(hb, Vector3(hp.x, hg, hp.y)))
			p.solids.append(AABB(Vector3(hp.x - 3.8, hg - 0.5, hp.y - 9.3), Vector3(7.6, (3.4 if i < 3 else 6.8) + 2.1, 18.6)))
	if used_st:
		p._add(st)
	if used_bst:
		p.add_bst(bst)
	kb.build(p)
	for i in 5:
		_claim(hx - 23.0, float(ap[1]) + 67.0 + i * 64.0, 36.0)
	for i in 4:
		_claim(float(ap[0]) + 30.0, float(ap[1]) + 380.0 + i * 46.0, 16.0)
	# Prefab barracks and offices behind the tower (breakable: thin panels on a steel frame).
	# (No kit: the town's breakable prefab hut.)
	for i in 6:
		var hp := _hut_spot(ap, i)
		_claim(hp.x, hp.y, 10.0)
		if not huts_kit:
			_put(Props.KIND_HUT, hp.x, hp.y, PI * 0.5, 18.0, 7.0, 3.6 if i < 3 else 6.8, PREFAB[i % PREFAB.size()], 6, "base")
	# The perimeter fence.
	var fx0 := float(flat[0]) + 40.0
	var fz0 := float(flat[1]) + 40.0
	var fx1 := float(flat[2]) - 40.0
	var fz1 := float(flat[3]) - 40.0
	var corners := [Vector2(fx0, fz0), Vector2(fx1, fz0), Vector2(fx1, fz1), Vector2(fx0, fz1)]
	for i in 4:
		_fence_run(corners[i], corners[(i + 1) % 4], "base")


## Where the airfield's i-th prefab barracks stands (x, z): two rows of three behind the tower.
func _hut_spot(ap: Array, i: int) -> Vector2:
	return Vector2(float(ap[0]) + 60.0 + (i % 3) * 30.0, float(ap[1]) - 120.0 - (i / 3) * 26.0)


## A TSF hangar at `o` (its south-west corner on the ground): w along x, d along z, arched roof.
## (st: a building-shader SurfaceTool, Props.begin_bst: corrugated sheet walls and roof, a band of
## high windows down the sides.)
func _hangar(st: SurfaceTool, o: Vector3, w: float, d: float, h: float, wall: Color, roof: Color) -> void:
	wall.a = 0.0
	roof.a = 0.0
	var side := Color(o.x, o.x + w, o.y, o.y + h * 0.55)  # (the walls laid out from the ground)
	p._fbox(st, AABB(o - Vector3(0, 2.0, 0), Vector3(w, h * 0.55 + 2.0, d)), wall, {"f": [Props.BS.CORR_WALL, Props.BP.HANGAR_SIDE, side],
		"b": [Props.BS.CORR_WALL, Props.BP.HANGAR_SIDE, side], "l": [Props.BS.CORR_WALL, 0, Color(o.z, o.z + d, o.y, o.y + h * 0.55)]})
	# The arch: segments across z (the doors face east, +x).
	var segs := 8
	var r := d * 0.5
	var rise := h * 0.45
	var y0 := o.y + h * 0.55
	var cz := o.z + r
	for k in segs:
		var a0 := PI * k / segs
		var a1 := PI * (k + 1) / segs
		var p0 := Vector3(o.x, y0 + sin(a0) * rise, cz - cos(a0) * r)
		var p1 := Vector3(o.x, y0 + sin(a1) * rise, cz - cos(a1) * r)
		var sh := 0.85 + 0.15 * sin((a0 + a1) * 0.5)
		var hi := p0 if p0.y > p1.y else p1
		var lo := p1 if p0.y > p1.y else p0
		p._fc(st, Color(o.x, o.x + w + 1.0, hi.z, lo.z), Color(Props.BS.CORR_ROOF, 0, 3, maxf(hi.y - lo.y, 0.05)))
		p._quad(st, p0, p1, p1 + Vector3(w + 1.0, 0, 0), p0 + Vector3(w + 1.0, 0, 0), roof * sh, Vector3(o.x + w * 0.5, y0, cz))
		# Gable ends.
		p._fc(st, Color(o.z, o.z + d, o.y, y0 + rise), Color(Props.BS.CORR_WALL, 0, 2, 0.3))
		p._tri(st, Vector3(o.x, y0, cz), p0, p1, wall * 0.9, Vector3(o.x + 1.0, y0, cz))
		p._fc(st, Color(o.z, o.z + d, o.y, y0 + rise), Color(Props.BS.CORR_WALL, 0, -2, 0.6))
		p._tri(st, Vector3(o.x + w + 1.0, y0, cz), p0 + Vector3(w + 1.0, 0, 0), p1 + Vector3(w + 1.0, 0, 0), wall * 0.9, Vector3(o.x + w, y0, cz))
	p._nofc(st)
	# Open doors: a dark mouth on the east face, the door leaves pushed aside.
	p._box(st, AABB(Vector3(o.x + w - 0.2, o.y, o.z + 4.0), Vector3(0.6, h * 0.55 + rise * 0.6, d - 8.0)), Color(0.08, 0.08, 0.09, 0.0))
	p._box(st, AABB(Vector3(o.x + w + 0.2, o.y, o.z - 1.0), Vector3(1.2, h * 0.55, 6.0)), wall * 0.8)
	p._box(st, AABB(Vector3(o.x + w + 0.2, o.y, o.z + d - 5.0), Vector3(1.2, h * 0.55, 6.0)), wall * 0.8)
	p.solids.append(AABB(o - Vector3(0, 2.0, 0), Vector3(w + 1.0, h + 2.0, d)))


## A maintenance gantry: four lattice towers and walkways round a TSF-sized bay.
func _gantry(st: SurfaceTool, o: Vector3, steel: Color, yellow: Color) -> void:
	var hw := 7.0
	var tall := 22.0
	for c in [Vector2(-hw, -hw), Vector2(hw, -hw), Vector2(hw, hw), Vector2(-hw, hw)]:
		var leg := AABB(Vector3(o.x + c.x - 0.7, o.y - 1.0, o.z + c.y - 0.7), Vector3(1.4, tall + 1.0, 1.4))
		p._box(st, leg, steel)
		p.solids.append(leg)
	for y in [7.0, 14.0, 21.0]:
		p._box(st, AABB(Vector3(o.x - hw - 1.0, o.y + y, o.z - hw - 1.0), Vector3(2.0 * hw + 2.0, 0.6, 2.0)), yellow)
		p._box(st, AABB(Vector3(o.x - hw - 1.0, o.y + y, o.z + hw - 1.0), Vector3(2.0 * hw + 2.0, 0.6, 2.0)), yellow)
	p.solids.append(AABB(Vector3(o.x - hw - 1.0, o.y + 7.0, o.z - hw - 1.0), Vector3(2.0 * hw + 2.0, 14.6, 2.0)))
	p.solids.append(AABB(Vector3(o.x - hw - 1.0, o.y + 7.0, o.z + hw - 1.0), Vector3(2.0 * hw + 2.0, 14.6, 2.0)))


# --- built zones: towns, ports, FARPs, posts, pads -----------------------------------

const BLOCK := 58.0  # a town's street grid
const CONCRETE := Color(0.58, 0.57, 0.53)


## A town on a street grid ("city" or "port" style; a zone_builder "town" feature): blocks of
## flats, shops, works sheds and houses (breakable: Props.KIND_FLATS / SHOP / WAREHOUSE / HOUSE1-2), gravel streets; a port
## also gets warehouses on the waterfront, a concrete quay, piers, cranes, oil tanks and fishing
## boats tied up (hard, one static mesh).
func _town(f: Dictionary) -> void:
	var c := Vector2(float(f["c"][0]), float(f["c"][1]))
	var r := float(f["r"])
	var tk := maxf(float(f.get("block_scale", 1.0)), 0.25)  # (TOWN SCALE, _w)
	var want := int(f.get("houses", 60))
	var group := "v_" + String(f["id"])
	var port := String(f.get("style", "city")) == "port"
	# (optional, asagiri: "lots" share of the blocks left open, "flats" share of blocks of flats, "tall" [m at
	# the edge, m at the centre] of the flats; "style": "works" an industrial estate / freight yard of long
	# sheds, "long": true their long side along the grid's z (a rail yard's sheds along the track). The
	# defaults keep every existing town exactly as it was.)
	var works := String(f.get("style", "city")) == "works"
	var lot_k := float(f.get("lots", 0.12))
	var flats_k := float(f.get("flats", 0.30))
	var tall_m: Array = f.get("tall", [11.0, 19.0])
	var long_z := bool(f.get("long", false))
	var sea_dir := _sea_dir(c, r) if port else Vector2.ZERO
	var a := 0.0
	if port and sea_dir != Vector2.ZERO:
		a = atan2(sea_dir.x, -sea_dir.y)  # the grid squared to the waterfront
	else:
		a = rng.randf_range(-0.4, 0.4)
	# (an asphalt-street town the main road runs through: its grid squared to the road's line at the centre and slid
	# across so the road runs down one of its street lines: every street meets it square (THE SEAWALL's Shiomi, the
	# Developer 2026-11-04: "because the town sits at an angle to the highway the roads dont join correctly"))
	# (THE ROAD NETWORK: or a paved road of it, whichever runs nearer the centre: the grid fits round the town's own road)
	var rz: Array = Terrain.zone_data.get("road_z", [-1.0e9, 1.0e9])
	var asph_t := String(f.get("streets", "")) == "asphalt"
	var main_d := absf(Terrain.road_x(c.y) - c.x) if c.y > float(rz[0]) and c.y < float(rz[1]) else INF
	var pav_d := absf(Terrain.paved_sd(c.x, c.y)) if Terrain.paved_img != null else INF
	var on_road := asph_t and minf(main_d, pav_d) < r
	var road_pt := Vector2(Terrain.road_x(c.y), c.y)
	if on_road and main_d <= pav_d:
		a = -atan((Terrain.road_x(c.y + 50.0) - Terrain.road_x(c.y - 50.0)) / 100.0)
	elif on_road:
		var e := 20.0
		var g := Vector2(Terrain.paved_sd(c.x + e, c.y) - Terrain.paved_sd(c.x - e, c.y), Terrain.paved_sd(c.x, c.y + e) - Terrain.paved_sd(c.x, c.y - e)).normalized()
		var t := Vector2(-g.y, g.x)  # (along the road)
		a = atan2(-t.x, t.y)
		road_pt = c - g * Terrain.paved_sd(c.x, c.y)
	var ax := Vector2(cos(a), sin(a))  # the grid's x
	var az := Vector2(-ax.y, ax.x)  # and z
	if on_road:
		var o := (road_pt - c).dot(ax)
		c += ax * (o - (roundf(o / (BLOCK * tk) - 0.5) + 0.5) * BLOCK * tk)
	var r_world := r
	r /= tk  # (TOWN SCALE: laid out at the old size round c, spread out tk times by _w)
	_rough = clampf(float(f.get("rough", 0.0)), 0.0, 0.4)
	_rough_f = f
	var nb := int(r / BLOCK) + 1
	# (DRESS, asagiri 2026-10-19 "a SimCity grid of identical pale boxes": "dress": true varies the walls and roofs,
	# plants street trees, garden trees and pocket parks, and with "old": {"c", "r"} an old quarter of curved lanes
	# lined with wooden houses under dark kawara replaces the grid there, with "grove": {"c", "r"} a temple in its
	# grove of cedars and zelkovas. Every town without "dress" is exactly as it was: none of this draws from rng then.)
	var dress := bool(f.get("dress", false))
	var asph := String(f.get("streets", "")) == "asphalt"  # (asphalt streets with their paint, not gravel: Props._street)
	# (URBAN, THE SEAWALL's city 2026-11-03, "a proper urban environment": "urban": {"core": m, "mid": m} on a dressed
	# town: inside "core" each block is office towers over a podium of shops; inside "mid" a perimeter block, its
	# street fronts built up solid with shops, offices and flats round a courtyard; past it the dressed town as before.)
	_urban = (f.get("urban", {}) as Dictionary).duplicate() if dress else {}
	for uk in _urban:
		_urban[uk] = float(_urban[uk]) / tk
	var holes: Array = []  # [centre, radius]: the grid keeps out (the old quarter, the grove) (TOWN SCALE: in the layout's terms)
	for key in ["old", "grove"]:
		if dress and f.get(key) is Dictionary:
			holes.append([c + (Vector2(float(f[key]["c"][0]), float(f[key]["c"][1])) - c) / tk, float(f[key]["r"]) / tk])
	# (the streets also keep out of the castle's moat and rampart, the Developer 2026-11-09, "road flickering, remove it": a grid street ran
	# through the rampart's stone and z-fought it; the buildings' own cells stay as they were, so the town's layout is unchanged)
	var st_holes: Array = holes.duplicate()
	for lm in f.get("landmarks", []):
		if String(lm.get("kind", "")) == "castle":
			st_holes.append([c + (Vector2(float(lm["at"][0]), float(lm["at"][1])) - c) / tk, 130.0 / tk])
	_ts = tk
	_th = float(f.get("height_scale", 1.0)) if tk != 1.0 else 1.0
	_tc = c
	# Streets: chords of the circle along the grid lines.
	for k in range(-nb, nb + 1):
		var off := (k + 0.5) * BLOCK
		if absf(off) >= r or dress:  # (a dressed town draws its streets after, only as far out as it's built)
			continue
		var half := sqrt(r * r - off * off)
		if asph:
			_grid_street(c + az * off - ax * half, c + az * off + ax * half, c, st_holes, Color(0.31, 0.31, 0.31))
			_grid_street(c + ax * off - az * half, c + ax * off + az * half, c, st_holes, Color(0.31, 0.31, 0.31))
		elif holes.is_empty() and tk == 1.0:
			p.lane(c + az * off - ax * half, c + az * off + ax * half, 7.0)
			p.lane(c + ax * off - az * half, c + ax * off + az * half, 7.0)
		else:
			_lane_outside(c + az * off - ax * half, c + az * off + ax * half, 7.0, st_holes)
			_lane_outside(c + ax * off - az * half, c + ax * off + az * half, 7.0, st_holes)
	_ts = 1.0  # (TOWN SCALE: these are placed where they are in the world)
	_th = 1.0
	if f.has("landmarks"):
		_landmarks(f, group)  # (first: the grid keeps off them)
	if dress:
		if f.get("grove") is Dictionary:
			var toward: Vector2 = c
			if f.get("old") is Dictionary:
				toward = Vector2(float(f["old"]["c"][0]), float(f["old"]["c"][1]))
			_grove(Vector2(float(f["grove"]["c"][0]), float(f["grove"]["c"][1])), float(f["grove"]["r"]), group, toward)
		if f.get("old") is Dictionary:
			_old_quarter(Vector2(float(f["old"]["c"][0]), float(f["old"]["c"][1])), float(f["old"]["r"]), group)
		_street_trees(c, r_world)
	_ts = tk
	_th = float(f.get("height_scale", 1.0)) if tk != 1.0 else 1.0
	var placed := 0
	var r_built := 0.0  # (DRESS: how far out the town got built: its streets end there)
	var cells: Array = []
	for gz in range(-nb, nb + 1):
		for gx in range(-nb, nb + 1):
			cells.append(Vector2i(gx, gz))
	cells.sort_custom(func(u: Vector2i, v: Vector2i): return u.length_squared() < v.length_squared())  # the centre first
	var yaw := -a
	for cell in cells:
		if placed >= want:
			break
		var q: Vector2 = c + ax * (cell.x * BLOCK) + az * (cell.y * BLOCK)
		if q.distance_to(c) > (r - 10.0 if _rough <= 0.0 else _edge_r(q - c, r) - BLOCK * 0.75):  # (ROUGH: whole blocks inside the edge)
			continue
		var in_hole := false
		for hl in holes:
			if q.distance_to(hl[0]) < float(hl[1]) + BLOCK * 0.4:
				in_hole = true
		if in_hole:
			continue
		var water_front := port and _water_near(q, BLOCK * 1.6)
		var roll := rng.randf()
		if dress and not works:
			var got := _dressed_block(q, roll, lot_k, flats_k, tall_m, c, r, yaw, ax, az, cell, group, want - placed)
			placed += got
			if got > 0:
				r_built = maxf(r_built, q.distance_to(c) + BLOCK * 0.75)
			continue
		if works:
			# An industrial estate: long works sheds and warehouses, prefab colours, with yards between.
			if roll < lot_k:
				continue
			if roll < 0.8:
				if _free(q.x, q.y, 24.0):
					_claim(q.x, q.y, 24.0)
					var ln := rng.randf_range(38.0, 52.0)
					_put(Props.KIND_WAREHOUSE, q.x, q.y, yaw + (0.0 if long_z else PI * 0.5), rng.randf_range(20.0, 26.0), ln,
						rng.randf_range(8.0, 12.0), _pick(PREFAB) if rng.randf() < 0.75 else _pick(RENDER), 6, group)
					placed += 1
			elif _free(q.x, q.y, 14.0):
				_claim(q.x, q.y, 14.0)
				_put(Props.KIND_SHOP if rng.randf() < 0.4 else Props.KIND_SHED, q.x, q.y, yaw, rng.randf_range(12.0, 18.0), rng.randf_range(10.0, 14.0),
					rng.randf_range(5.5, 8.0), _pick(PREFAB), 6, group)
				placed += 1
			continue
		if water_front:
			# Warehouses: long, low, prefab colours.
			for s in [-1.0, 1.0]:
				var w: Vector2 = q + ax * (s * BLOCK * 0.22)
				if _free(w.x, w.y, 13.0):
					_claim(w.x, w.y, 13.0)
					_put(Props.KIND_WAREHOUSE, w.x, w.y, yaw + PI * 0.5, 20.0, 36.0, rng.randf_range(8.0, 11.0), _pick(PREFAB), 6, group)
					placed += 1
		elif roll < lot_k:
			continue  # an open lot: a car park, a garden, a shrine's yard
		elif roll < lot_k + flats_k:
			# A block of flats / offices: four or five storeys (the tallest near the centre).
			if _free(q.x, q.y, 20.0):
				_claim(q.x, q.y, 20.0)
				var storeys := lerpf(float(tall_m[1]), float(tall_m[0]), clampf(q.distance_to(c) / r, 0.0, 1.0)) + rng.randf_range(-2.0, 2.0)
				_put(Props.KIND_FLATS, q.x, q.y, yaw + (PI * 0.5 if rng.randf() < 0.5 else 0.0), 34.0, 14.0, storeys, _pick(RENDER), rng.randi_range(0, 2), group)
				placed += 1
		elif roll < lot_k + flats_k + 0.18:
			# A shop or works shed with its yard.
			if _free(q.x, q.y, 14.0):
				_claim(q.x, q.y, 14.0)
				_put(Props.KIND_WAREHOUSE, q.x, q.y, yaw, 22.0, 16.0, rng.randf_range(6.5, 9.0), _pick(PREFAB) if rng.randf() < 0.5 else _pick(RENDER), 6, group)
				placed += 1
		else:
			# Shops and houses at two or three corners of the block.
			var corners := [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]
			var skip := rng.randi() % 4
			for ci in 4:
				if ci == skip or (ci == (skip + 2) % 4 and rng.randf() < 0.5):
					continue
				var corner: Vector2 = corners[ci]
				if placed >= want:
					break
				var h: Vector2 = q + ax * (corner.x * BLOCK * 0.24) + az * (corner.y * BLOCK * 0.24)
				if not _free(h.x, h.y, 7.0):
					continue
				_claim(h.x, h.y, 7.0)
				var tall := rng.randf() < 0.6
				# (a shop at about half the two-storey corners: picked from the plot, no extra draws
				# from rng, so the town's layout is as it was)
				var shop := tall and posmod(cell.x * 3 + cell.y * 5 + ci, 2) == 0
				_put(Props.KIND_SHOP if shop else (Props.KIND_HOUSE2 if tall else Props.KIND_HOUSE1), h.x, h.y, yaw + (0.0 if corner.y < 0.0 else PI), rng.randf_range(9.0, 12.0), rng.randf_range(8.0, 10.0),
					rng.randf_range(8.0, 10.5) if tall else rng.randf_range(5.2, 6.2), _pick(RENDER) if rng.randf() < 0.6 else _pick(TIMBER), rng.randi_range(0, 5), group)
				placed += 1
	if dress and r_built > 0.0 and _rough > 0.0 and asph:
		# (ROUGH) its streets: every grid line wherever it lies inside the edge (out to the ring road on it), in runs
		# (THE RING'S GAP, the Developer 2026-11-12 "there is still a lot of mismatching": a grid line running near the edge for a stretch
		# ran alongside the ring road, a second street a few metres inside it: a run keeps `gap` inside the edge, and where it leaves
		# it carries on to the ring's centre line if that's near along it (a street meeting the ring at a fair angle: its mouth, for
		# the ring's kerb to open at, Props.street_mouths); a line grazing the edge stops short of the ring instead)
		var gap := 24.0 / _ts
		for k in range(-nb, nb + 1):
			var off := (k + 0.5) * BLOCK
			var reach := r + BLOCK
			for dirs in [[az, ax], [ax, az]]:
				var o: Vector2 = c + (dirs[0] as Vector2) * off
				var along: Vector2 = dirs[1]
				var run_a := Vector2.INF
				var prev := Vector2.INF
				var t := -reach
				while t <= reach:
					var q := o + along * t
					# (THE WALL ROAD: nothing past it; a run cut by it runs on to its centre line, Props.lane stops it at the kerb)
					var land := _landward(_w(q)) > 0.0
					var inside := land and q.distance_to(c) < _edge_r(q - c, r) - gap
					if inside and run_a == Vector2.INF:
						run_a = q
						if prev != Vector2.INF and _landward(_w(prev)) <= 0.0:
							run_a = _unw(_wr_cross(_w(prev), _w(q), 0.0))
						elif prev != Vector2.INF:
							run_a = _to_edge(q, -along, c, r, gap * 2.0)
					elif not inside and run_a != Vector2.INF:
						var end := prev if land else _unw(_wr_cross(_w(prev), _w(q), 0.0))
						if land:
							end = _to_edge(prev, along, c, r, gap * 2.0)
						if run_a.distance_to(end) > 8.0:
							_grid_street(run_a, end, c, st_holes, Color(0.24, 0.24, 0.245))
						run_a = Vector2.INF
					prev = q
					t += 4.0
				if run_a != Vector2.INF and run_a.distance_to(prev) > 8.0:
					_grid_street(run_a, prev, c, st_holes, Color(0.24, 0.24, 0.245))
	elif dress and r_built > 0.0:
		# Its streets: the grid's lines as far out as it's built (no empty grid of streets round its edge), dark
		# asphalt, round the old quarter and the grove.
		var rb := minf(r_built, r)
		for k in range(-nb, nb + 1):
			var off := (k + 0.5) * BLOCK
			if absf(off) >= rb:
				continue
			var half := sqrt(rb * rb - off * off)
			for ln in [[c + az * off - ax * half, c + az * off + ax * half], [c + ax * off - az * half, c + ax * off + az * half]]:
				if asph:
					_grid_street(ln[0], ln[1], c, st_holes, Color(0.24, 0.24, 0.245))
				else:
					_lane_outside(ln[0], ln[1], 7.0, st_holes, Color(0.24, 0.24, 0.245) if String(f.get("ground", "")) == "paved" else Color(0.31, 0.31, 0.31))  # (a paved town: darker, to read against its pale slabs)
	if asph and dress and r_built > 0.0 and bool(f.get("ring", r * _ts >= 600.0)):  # (a city, not its small districts: a ring round each read as circles)
		# THE RING ROAD (the Developer 2026-11-04: "build curved roads yourself"): round the built-up edge, where the grid's
		# streets end (they'd dead-end in the fields): a circle through their ends, out where no building reaches (a big
		# block's corners stop ~0.17 of a block inside it), one curved street (Props.street_path), stopping at the main road.
		var rr := minf(r_built, r)
		var ring := PackedVector2Array()
		var segs := maxi(48, int(TAU * rr * _ts / 24.0))
		for i in segs + 1:
			var ang := TAU * float(i) / segs
			var dv := Vector2(cos(ang), sin(ang))
			ring.append(_w(c + dv * (rr if _rough <= 0.0 else _edge_r(dv, r))))  # (ROUGH: on the edge itself)
		var parts := _ring_off_wall_road(ring)
		_ring_links(f, c, r * _ts, parts)
		for part in parts:
			p.street_path(part, 7.0 * (1.0 + (_ts - 1.0) * 0.4))
	_ts = 1.0
	_th = 1.0
	_rough = 0.0
	LogBatch.out("ZONE town %s (%s): %d buildings, the sea %s%s" % [f["id"], f.get("style", "city"), placed, sea_dir, "" if tk == 1.0 else " (blocks x%.1f)" % tk])
	if port and sea_dir != Vector2.ZERO:
		_harbour(c, r, sea_dir, f)


## (THE RING'S GAP) From layout point q, `gap` inside the town's edge, along dir to the edge itself (the ring road's centre line) if
## that's within `most` (layout m): the street's end there, its mouth on the ring noted (Props.street_mouths); else q.
func _to_edge(q: Vector2, dir: Vector2, c: Vector2, r: float, most: float) -> Vector2:
	var s := 0.0
	while s <= most:
		var x := q + dir * s
		if x.distance_to(c) >= _edge_r(x - c, r):
			p.street_mouths.append(_w(x))
			return x
		s += 1.0
	return q


## THE LINKS (the Developer 2026-11-12, "do a pass on all the roads there, there is still a lot of mismatching"): a paved road whose
## end stopped in the fields short of the town's ring road (THE SEAWALL's arterials and the expressway at Shiomi's gates, 100-250 m
## out) carried on along its own heading to the ring (Props.road_ext: the arterial's street mesh runs on over it, an expressway
## gets a link street of the arterial's section), its mouth on the ring noted (the ring's kerb opens there). c the town's centre,
## rw its radius (world), parts the ring's pieces (world).
func _ring_links(f: Dictionary, c: Vector2, rw: float, parts: Array) -> void:
	for rf in zd.get("features", []):
		if String(rf.get("type", "")) != "road" or not bool(rf.get("paved", false)):
			continue
		var pts := Terrain.road_curve(rf, 10.0)
		if pts.size() < 2:
			continue
		for end in 2:
			var e := pts[0] if end == 0 else pts[pts.size() - 1]
			var e2 := pts[1] if end == 0 else pts[pts.size() - 2]
			var dv := e - c
			if dv.length() > rw * 1.6 or dv.length() <= rw * Terrain.town_edge_k(f, dv):
				continue  # (far off, or already inside the town)
			var dir := (e - e2).normalized()
			var best := INF
			for part in parts:
				var pp: PackedVector2Array = part
				for i in pp.size() - 1:
					var a := pp[i]
					var ab := pp[i + 1] - a
					var den := dir.cross(ab)
					if absf(den) < 0.0001:
						continue
					var t := (a - e).cross(ab) / den
					var u := (a - e).cross(dir) / den
					if t > 0.0 and t < 600.0 and u >= 0.0 and u <= 1.0:
						best = minf(best, t)
			var ext := PackedVector2Array()
			var h := e + dir * best
			if best == INF:
				# (its heading misses the ring (the expressway, running past the town's flank): a curve from its heading to the
				# ring's nearest point, if that's near)
				var near := INF
				for part in parts:
					var pp: PackedVector2Array = part
					for i in pp.size() - 1:
						var ab := pp[i + 1] - pp[i]
						var q := pp[i] + ab * clampf((e - pp[i]).dot(ab) / maxf(ab.length_squared(), 0.001), 0.0, 1.0)
						if e.distance_to(q) < near:
							near = e.distance_to(q)
							h = q
				if near > 450.0:
					continue
				var ctl := e + dir * near * 0.55
				var n2 := maxi(2, ceili(near * 1.2 / 10.0))
				for k in range(1, n2 + 1):
					var u := float(k) / n2
					ext.append(e.lerp(ctl, u).lerp(ctl.lerp(h, u), u))
				best = near
			else:
				var n := maxi(1, ceili(best / 10.0))
				for k in range(1, n + 1):
					ext.append(e + dir * best * float(k) / n)
			p.road_ext[String(rf.get("name", "")) + (":0" if end == 0 else ":1")] = ext
			p.street_mouths.append(h)
			LogBatch.out("ZONE link: %s's %s end carried %.0f m on to %s's ring road" % [rf.get("name", ""), "first" if end == 0 else "last", best, f.get("id", "")])


## The world point v back in the town's layout terms (_w's inverse).
func _unw(v: Vector2) -> Vector2:
	return v if _ts == 1.0 else _tc + (v - _tc) / _ts


## (THE WALL ROAD) The ring road (world points) in pieces: none of it within RING_OFF of the wall road or past it (it ran
## alongside the road and across it, the Developer 2026-11-11 "roads still mis matched here"); each piece that stops for it
## turns down to meet it on a short curve (Props.street_path stops it at the kerb, a junction). The whole ring if it never comes near.
const RING_OFF := 70.0


func _ring_off_wall_road(ring: PackedVector2Array) -> Array:
	var keep := PackedByteArray()
	var any_cut := false
	for q in ring:
		var k := _landward(q) > RING_OFF
		keep.append(1 if k else 0)
		any_cut = any_cut or not k
	if not any_cut:
		return [ring]
	# (start the walk at a cut point, so a piece never wraps round the ring's seam)
	var n := ring.size() - 1  # (the last point is the first again)
	var s0 := 0
	while keep[s0] == 1:
		s0 += 1
	var parts: Array = []
	var cur := PackedVector2Array()
	for o in range(1, n + 1):
		var i := (s0 + o) % n
		var pi := (s0 + o - 1) % n
		if keep[i] == 1:
			if cur.is_empty():
				var e := _wr_cross(ring[pi], ring[i], RING_OFF)
				cur = _wr_spur(e, ring[pi] - ring[i], true)
			cur.append(ring[i])
		elif not cur.is_empty():
			var e := _wr_cross(ring[pi], ring[i], RING_OFF)
			cur.append(e)
			cur.append_array(_wr_spur(e, ring[i] - ring[pi], false))
			parts.append(cur)
			cur = PackedVector2Array()
	if cur.size() >= 2:
		parts.append(cur)
	LogBatch.out("ZONE ring road: %d pieces off the wall road" % parts.size())
	return parts


## A short curve from e (the ring's cut, RING_OFF landward of the wall road) down onto the wall road's centre line, bending from
## the ring's own heading `dir` (toward the road): its points from e outward (rev false: e first, excluded; true: road end first).
func _wr_spur(e: Vector2, dir: Vector2, rev: bool) -> PackedVector2Array:
	var g := Vector2(_landward(e + Vector2(5.0, 0.0)) - _landward(e - Vector2(5.0, 0.0)), _landward(e + Vector2(0.0, 5.0)) - _landward(e - Vector2(0.0, 5.0))).normalized()
	var t := dir.normalized()
	t = (t - g * t.dot(g)).normalized() if absf(t.dot(g)) < 0.99 else Vector2.ZERO  # (the heading along the road)
	var dl := _landward(e)
	var ctl := e + t * dl * 0.5
	var end := e + t * dl * 0.7 - g * dl  # (on the centre line)
	var out := PackedVector2Array()
	for k in range(1, 7):
		var u := float(k) / 6.0
		out.append(e.lerp(ctl, u).lerp(ctl.lerp(end, u), u))
	if rev:
		out.reverse()
		out.append(e)
	return out


## (DRESS) The walls of a dressed town's blocks of flats and offices: cream, light and dark grey, tan, dusty
## pink, a pale green-grey, brick (no longer all pale render: the Developer 2026-10-19).
const FLATS_COL := [Color(0.70, 0.64, 0.52), Color(0.56, 0.56, 0.55), Color(0.55, 0.46, 0.34), Color(0.62, 0.48, 0.44),
	Color(0.50, 0.55, 0.48), Color(0.45, 0.30, 0.23), Color(0.40, 0.40, 0.40), Color(0.66, 0.60, 0.48), Color(0.44, 0.48, 0.54)]
var _ttrees: Array = []  # (DRESS) the town's cosmetic trees: [x, z, species, scale, tint, rotation] for Props.cosmetic_trees


## (DRESS) One cosmetic tree (no collider, as the farmsteads' belts): a zelkova, a cedar or a pine, about h m tall.
func _town_tree(q: Vector2, h: float, sp: int) -> void:
	if not _free(q.x, q.y, 2.5):
		return
	_claim(q.x, q.y, 2.5)
	var tk := rng.randf_range(0.82, 1.05)
	q = _w(q)
	_ttrees.append([q.x, q.y, sp, h / float(Props.SPECIES_H[sp]), Color(tk * 0.96, tk, tk * 0.9), rng.randf() * TAU])


## A grid street as asphalt (a town's "streets": "asphalt"), split at every crossing of the grid (its lines (k + 0.5) *
## BLOCK from the centre c), so each piece runs junction to junction and its paint stops short of them.
func _grid_street(a: Vector2, b: Vector2, c: Vector2, holes: Array, tint: Color) -> void:
	var d := (b - a).normalized()
	var t0 := (a - c).dot(d)
	var t1 := (b - c).dot(d)
	var cuts: Array = [t0]
	for k in range(ceili(t0 / BLOCK - 0.5), floori(t1 / BLOCK - 0.5) + 1):
		var t := (k + 0.5) * BLOCK
		if t > t0 + 1.0 and t < t1 - 1.0:
			cuts.append(t)
	cuts.append(t1)
	for i in cuts.size() - 1:
		_lane_outside(a + d * (float(cuts[i]) - t0), a + d * (float(cuts[i + 1]) - t0), 7.0, holes, tint, true)


## A street piece laid (TOWN SCALE: mapped out from the layout, and wider: 7 m -> ~10 m at twice the size).
func _lay(a: Vector2, b: Vector2, w: float, tint: Color, asphalt: bool) -> void:
	p.lane(_w(a), _w(b), w * (1.0 + (_ts - 1.0) * 0.4), tint, asphalt)


## A grid street as lanes, leaving out the holes (the old quarter, the grove) it would cross.
func _lane_outside(a: Vector2, b: Vector2, w: float, holes: Array, tint := Color(0.5, 0.47, 0.4), asphalt := false) -> void:
	var n := maxi(1, int(a.distance_to(b) / 20.0))
	var run_a := Vector2.INF
	for i in n + 1:
		var q := a.lerp(b, float(i) / n)
		var inside := false
		for hl in holes:
			if q.distance_to(hl[0]) < float(hl[1]):
				inside = true
		if not inside and run_a == Vector2.INF:
			run_a = q
		elif inside and run_a != Vector2.INF:
			if run_a.distance_to(q) > 5.0:
				_lay(run_a, q, w, tint, asphalt)
			run_a = Vector2.INF
	if run_a != Vector2.INF and run_a.distance_to(b) > 5.0:
		_lay(run_a, b, w, tint, asphalt)


## (DRESS) One grid block of a dressed town: as the plain town's (an open lot, flats, a shop or works shed,
## houses at the corners) but the walls from FLATS_COL, the houses under dark kawara or glazed blue-grey, garden
## trees in the corners left empty, open lots as pocket parks or bare car parks (the ground's grey patches).
func _dressed_block(q: Vector2, roll: float, lot_k: float, flats_k: float, tall_m: Array, c: Vector2, r: float, yaw: float, ax: Vector2, az: Vector2, cell: Vector2i, group: String, left: int) -> int:
	var placed := 0
	if left <= 0:
		return 0
	if not _urban.is_empty():
		var dq := q.distance_to(c)
		if dq < float(_urban.get("core", 0.0)):
			return _urban_core(q, dq / float(_urban["core"]), yaw, ax, az, group)
		if dq < float(_urban.get("mid", 0.0)):
			return _urban_block(q, (dq - float(_urban.get("core", 0.0))) / maxf(float(_urban["mid"]) - float(_urban.get("core", 0.0)), 1.0), yaw, ax, az, group, roll)
	if _ts != 1.0:
		return _big_block(q, roll, lot_k, tall_m, c, r, yaw, ax, az, group, left)
	if roll < lot_k:
		if rng.randf() < 0.55:  # a pocket park: a few trees round the block
			for k in rng.randi_range(3, 5):
				_town_tree(q + Vector2(rng.randf_range(-18.0, 18.0), rng.randf_range(-18.0, 18.0)), rng.randf_range(7.0, 11.0), Props.SP_KEYAKI if rng.randf() < 0.7 else Props.SP_PINE)
		return 0
	if roll < lot_k + flats_k:
		if _free(q.x, q.y, 20.0):
			_claim(q.x, q.y, 20.0)
			var storeys := lerpf(float(tall_m[1]), float(tall_m[0]), clampf(q.distance_to(c) / r, 0.0, 1.0)) + rng.randf_range(-3.0, 3.0)
			var wide := rng.randf_range(24.0, 38.0)
			_put(Props.KIND_FLATS, q.x, q.y, yaw + (PI * 0.5 if rng.randf() < 0.5 else 0.0), wide, rng.randf_range(11.0, 15.0), storeys, _pick(FLATS_COL), rng.randi_range(0, 2), group)
			placed += 1
			if rng.randf() < 0.5:  # a tree or two in the flats' forecourt
				_town_tree(q + az * 21.0 + ax * rng.randf_range(-12.0, 12.0), rng.randf_range(7.0, 10.0), Props.SP_KEYAKI)
		return placed
	if roll < lot_k + flats_k + 0.18:
		if _free(q.x, q.y, 14.0):
			_claim(q.x, q.y, 14.0)
			_put(Props.KIND_SHOP if rng.randf() < 0.5 else Props.KIND_WAREHOUSE, q.x, q.y, yaw, rng.randf_range(16.0, 22.0), rng.randf_range(12.0, 16.0), rng.randf_range(6.5, 9.0),
				_pick(FLATS_COL) if rng.randf() < 0.6 else _pick(PREFAB), 6, group)
			placed += 1
		return placed
	# Houses round the block's corners (a garden tree in the ones left empty).
	var corners := [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]
	for ci in 4:
		var corner: Vector2 = corners[ci]
		var h: Vector2 = q + ax * (corner.x * BLOCK * 0.24) + az * (corner.y * BLOCK * 0.24)
		if rng.randf() < 0.3 or placed >= left:
			_town_tree(h, rng.randf_range(6.0, 10.0), Props.SP_KEYAKI if rng.randf() < 0.6 else Props.SP_PINE)
			continue
		if not _free(h.x, h.y, 7.0):
			continue
		_claim(h.x, h.y, 7.0)
		var tall := rng.randf() < 0.65
		var shop := tall and posmod(cell.x * 3 + cell.y * 5 + ci, 3) == 0
		_put(Props.KIND_SHOP if shop else (Props.KIND_HOUSE2 if tall else Props.KIND_HOUSE1), h.x, h.y, yaw + (0.0 if corner.y < 0.0 else PI), rng.randf_range(8.5, 12.5), rng.randf_range(7.5, 10.5),
			rng.randf_range(7.5, 10.5) if tall else rng.randf_range(5.0, 6.2), _pick(RENDER) if rng.randf() < 0.45 else (_pick(TIMBER) if rng.randf() < 0.6 else _pick(FLATS_COL)),
			0 if rng.randf() < 0.7 else 2, group)
		placed += 1
	return placed



## (TOWN SCALE) A big block (the town's "block_scale" over 1): four buildings, one on each corner up to the street (the
## Developer 2026-11-04: "4 big buildings per block"), blocks of flats mostly (taller toward the centre), shops and
## offices among them, now and then a corner left to a tree; or, a lot's share of the time, a pocket park.
func _big_block(q: Vector2, roll: float, lot_k: float, tall_m: Array, c: Vector2, r: float, yaw: float, ax: Vector2, az: Vector2, group: String, left: int) -> int:
	if roll < lot_k:
		for k in rng.randi_range(3, 5):
			_town_tree(q + Vector2(rng.randf_range(-18.0, 18.0), rng.randf_range(-18.0, 18.0)), rng.randf_range(8.0, 12.0), Props.SP_KEYAKI if rng.randf() < 0.7 else Props.SP_PINE)
		return 0
	var placed := 0
	var corners := [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]
	var hi := lerpf(float(tall_m[1]), float(tall_m[0]), clampf(q.distance_to(c) / r, 0.0, 1.0))
	for ci in 4:
		var corner: Vector2 = corners[ci]
		var h: Vector2 = q + ax * (corner.x * BLOCK * 0.3) + az * (corner.y * BLOCK * 0.3)
		if rng.randf() < 0.1 or placed >= left:
			_town_tree(h, rng.randf_range(8.0, 12.0), Props.SP_KEYAKI)
			continue
		if not _free(h.x, h.y, 8.0):
			continue
		_claim(h.x, h.y, 8.0)
		var face := yaw + (0.0 if corner.y < 0.0 else PI)
		var w := rng.randf_range(10.0, 13.5)
		var d := rng.randf_range(9.0, 12.0)
		if rng.randf() < 0.7:
			_put(Props.KIND_FLATS, h.x, h.y, face, w, d, hi * rng.randf_range(0.45, 1.0), _pick(FLATS_COL) if rng.randf() < 0.7 else _pick(OFFICE_COL), rng.randi_range(0, 2), group)
		else:
			_put(Props.KIND_SHOP, h.x, h.y, face, w, d, rng.randf_range(6.5, 9.5), _pick(FLATS_COL), rng.randi_range(0, 7), group)
		placed += 1
	return placed

var _urban := {}  # (URBAN: the town being built's "urban" block, {} = none)
## (URBAN) Office walls: glass-and-panel greys, blue-greys, a bronze, a tile brown.
const OFFICE_COL := [Color(0.42, 0.46, 0.52), Color(0.55, 0.57, 0.58), Color(0.34, 0.38, 0.42), Color(0.62, 0.60, 0.55),
	Color(0.47, 0.42, 0.36), Color(0.70, 0.69, 0.66), Color(0.38, 0.44, 0.47)]


## (URBAN) A downtown block (k: 0 at the town's centre, 1 at the core's edge): one or two office towers, the tallest
## at the centre (60 m down to 28 m), a podium of shops along the street fronts round them.
func _urban_core(q: Vector2, k: float, yaw: float, ax: Vector2, az: Vector2, group: String) -> int:
	if not _free(q.x, q.y, 20.0 if _ts == 1.0 else 6.0):
		return 0
	_claim(q.x, q.y, 24.0)
	var placed := 0
	var top := lerpf(62.0, 28.0, k)
	if rng.randf() < 0.55:
		var ty := yaw + (PI * 0.5 if rng.randf() < 0.5 else 0.0)
		var tw := rng.randf_range(24.0, 32.0)
		var td := rng.randf_range(20.0, 26.0)
		var th := top * rng.randf_range(0.75, 1.1)
		var tc := _pick(OFFICE_COL)
		var tr := rng.randi_range(0, 2)
		if _off_road(q, maxf(tw, td) * 0.5):
			_put(Props.KIND_FLATS, q.x, q.y, ty, tw, td, th, tc, tr, group)
			placed += 1
	else:
		for sx in [-1.0, 1.0]:
			var t: Vector2 = q + ax * (sx * 10.5) + az * rng.randf_range(-3.0, 3.0)
			var tw := rng.randf_range(28.0, 36.0)
			var td := rng.randf_range(16.0, 19.0)
			var th := top * rng.randf_range(0.55, 0.95)
			var tc := _pick(OFFICE_COL)
			var tr := rng.randi_range(0, 2)
			if _off_road(t, maxf(tw, td) * 0.5):
				_put(Props.KIND_FLATS, t.x, t.y, yaw + PI * 0.5, tw, td, th, tc, tr, group)
				placed += 1
	# The podium: shops along the two longer street fronts.
	for sz in [-1.0, 1.0]:
		var x := -19.0
		while x < 17.0:
			var w := rng.randf_range(8.0, 13.0)
			var b: Vector2 = q + ax * (x + w * 0.5) + az * (sz * 19.5)
			var bh := rng.randf_range(7.0, 11.0)
			var bc := _pick(FLATS_COL)
			var br := rng.randi_range(0, 7)
			if _off_road(b, w * 0.5):
				_put(Props.KIND_SHOP, b.x, b.y, yaw + (0.0 if sz < 0.0 else PI), w, 5.0, bh, bc, br, group)
				placed += 1
			x += w + rng.randf_range(0.0, 1.5)
	return placed


## (URBAN) A perimeter block (k: 0 at the core's edge, 1 at the urban ring's): its four street fronts built up solid
## with shops (two or three storeys), offices and flats (four to eight, lower further out) round an open courtyard;
## now and then a car park or a pocket park instead (the lot share, half as often as a plain town's).
func _urban_block(q: Vector2, k: float, yaw: float, ax: Vector2, az: Vector2, group: String, roll: float) -> int:
	if not _free(q.x, q.y, 20.0 if _ts == 1.0 else 6.0):
		return 0
	if roll < 0.06:
		if rng.randf() < 0.5:
			for t in rng.randi_range(3, 6):
				_town_tree(q + Vector2(rng.randf_range(-18.0, 18.0), rng.randf_range(-18.0, 18.0)), rng.randf_range(7.0, 11.0), Props.SP_KEYAKI)
		_claim(q.x, q.y, 24.0)
		return 0
	_claim(q.x, q.y, 24.0)
	var placed := 0
	var hi := lerpf(26.0, 12.0, k)
	# North and south fronts across the block, east and west between them (the corners belong to the first two).
	for side in 4:
		var along: Vector2 = ax if side < 2 else az
		var out: Vector2 = (az if side < 2 else ax) * (-1.0 if side % 2 == 0 else 1.0)
		var span := 20.5 if side < 2 else 8.5
		var x := -span
		while x < span - 5.0:
			var w := minf(rng.randf_range(9.0, 17.0), span - x)
			var dp := rng.randf_range(10.0, 14.0)
			var b: Vector2 = q + along * (x + w * 0.5) + out * (21.0 - dp * 0.5)
			var tall := rng.randf() < 0.55
			var h := rng.randf_range(hi * 0.55, hi) if tall else rng.randf_range(7.0, 10.5)
			var face := yaw + (0.0 if side < 2 else PI * 0.5) + (0.0 if (side % 2 == 0) else PI)
			var bc := _pick(OFFICE_COL) if tall and rng.randf() < 0.5 else _pick(FLATS_COL)
			var br := rng.randi_range(0, 7)
			if _off_road(b, maxf(w, dp) * 0.5):
				_put(Props.KIND_FLATS if tall else Props.KIND_SHOP, b.x, b.y, face, w, dp, h, bc, br, group)
				placed += 1
			x += w + (rng.randf_range(0.0, 2.5) if rng.randf() < 0.3 else 0.0)
	return placed


## (DRESS) The old quarter by the station: three curved lanes through it, lined both sides with wooden houses
## and shops under dark kawara (the town before the war grew its grid round it).
## (2026-11-12, the Developer: "random roads that criss cross and have houses in the middle of the road": each lane was laid and
## lined in turn, the later lanes run straight through the earlier ones' houses, 34 in THE SEAWALL's Shiomi. Now the three lanes are
## laid out first, then the houses, each only where it stands clear of every lane: where they cross, a junction, not a house in it.)
const OLD_LANE_CLEAR := 10.8  # m from a house's middle to any other lane's centre line (half a house's diagonal, half the lane, a margin)
func _old_quarter(oc: Vector2, orr: float, group: String) -> void:
	var paths: Array = []  # each lane: [points, dirs]
	for li in 3:
		var a0 := rng.randf_range(0.0, TAU)
		var bend := rng.randf_range(0.25, 0.6) * (1.0 if li % 2 == 0 else -1.0)
		var start := oc + Vector2(cos(a0), sin(a0)) * orr
		var dir := (oc - start).normalized().rotated(rng.randf_range(-0.35, 0.35))
		var q := start
		var pts := PackedVector2Array([q])
		var dirs := PackedVector2Array([dir])
		for s in int(orr * 2.0 / 13.0):
			dir = dir.rotated(bend * 13.0 / orr)
			q += dir * 13.0
			if q.distance_to(oc) > orr + 10.0:
				break
			pts.append(q)
			dirs.append(dir)
		paths.append([pts, dirs])
	for pd in paths:
		var pts: PackedVector2Array = pd[0]
		for i in range(2, pts.size(), 2):
			p.lane(pts[i - 2], pts[i], 6.0)
		if pts.size() > 1 and (pts.size() - 1) % 2 == 1:
			p.lane(pts[pts.size() - 2], pts[pts.size() - 1], 6.0)
	for pd in paths:
		var pts: PackedVector2Array = pd[0]
		var dirs: PackedVector2Array = pd[1]
		for i in range(1, pts.size()):
			var nrm := Vector2(-dirs[i].y, dirs[i].x)
			for side in [-1.0, 1.0]:
				var h: Vector2 = pts[i] + nrm * side * 11.5
				if rng.randf() < 0.12:
					continue
				if not _free(h.x, h.y, 6.0) or not _off_lanes(h, paths, OLD_LANE_CLEAR):
					continue
				_claim(h.x, h.y, 6.0)
				var tall := rng.randf() < 0.55
				var yaw := atan2(nrm.x * side, nrm.y * side)
				_put(Props.KIND_SHOP if tall and rng.randf() < 0.35 else (Props.KIND_HOUSE2 if tall else Props.KIND_HOUSE1), h.x, h.y, yaw, rng.randf_range(8.0, 11.0), rng.randf_range(7.0, 9.0),
					rng.randf_range(7.0, 9.0) if tall else rng.randf_range(4.8, 5.8), _pick(TIMBER) if rng.randf() < 0.7 else PLASTER, 0, group)


## Is h at least `clear` m from every lane's centre line?
func _off_lanes(h: Vector2, paths: Array, clear: float) -> bool:
	for pd in paths:
		var pts: PackedVector2Array = pd[0]
		for i in range(1, pts.size()):
			if Geometry2D.get_closest_point_to_segment(h, pts[i - 1], pts[i]).distance_to(h) < clear:
				return false
	return true


## (DRESS) A shrine in its grove (the Developer 2026-11-12, "the temple looks suss": it was a school hall's box in timber, alone in
## the wood): Landmarks.shrine_compound's shrine on its stone base, the honden in its red fence behind, two torii down the gravel
## approach with its stone lanterns, facing `toward` (the old quarter, or the town) on the nearer axis, the approach run on out to
## the grove's edge; the cedars and zelkovas kept off the shrine and its approach. Hard: the shrine's and each torii's boxes.
func _grove(gc: Vector2, gr: float, group: String, toward: Vector2) -> void:
	var to := toward - gc
	var face := Vector2(signf(to.x), 0.0) if absf(to.x) > absf(to.y) else Vector2(0.0, signf(to.y))
	if face == Vector2.ZERO:
		face = Vector2(0.0, 1.0)
	var side := face.orthogonal()
	var made := _free(gc.x, gc.y, 14.0)
	if made:
		_claim(gc.x, gc.y, 24.0)
		var reach := maxf(gr - 4.0, 24.0)
		Landmarks.shrine_compound(p, gc, face, reach)
		var g := Terrain.height(gc.x, gc.y)
		var a := gc + face * 6.0 + side * 7.5
		var b := gc - face * 17.0 - side * 7.5
		p.solids.append(AABB(Vector3(minf(a.x, b.x), g - 1.0, minf(a.y, b.y)), Vector3(absf(a.x - b.x), 11.0, absf(a.y - b.y))))
		for t: Array in Landmarks.shrine_torii(reach):
			var tq: Vector2 = gc + face * float(t[0])
			for sg: float in [-1.0, 1.0]:
				var pq := tq + side * sg * 2.6 * float(t[1])
				p.solids.append(AABB(Vector3(pq.x - 0.5, Terrain.height(pq.x, pq.y) - 0.6, pq.y - 0.5), Vector3(1.0, 6.6 * float(t[1]) + 1.2, 1.0)))
	var n := int(gr * gr / 140.0)
	for k in n:
		var a := rng.randf() * TAU
		var d := sqrt(rng.randf()) * gr
		var q := gc + Vector2(cos(a), sin(a)) * maxf(d, 18.0)
		var h := rng.randf_range(14.0, 22.0)
		var sp := Props.SP_SUGI if rng.randf() < 0.55 else Props.SP_KEYAKI
		if made:
			var rel := q - gc
			var along := rel.dot(face)
			if (along > -24.0 and along < gr + 4.0 and absf(rel.dot(side)) < 10.0) or rel.length() < 26.0:
				continue  # (off the shrine and its approach)
		_town_tree(q, h, sp)


## (DRESS) Street trees: zelkovas along the main road where it runs through the town, both sides.
func _street_trees(c: Vector2, r: float) -> void:
	var z := c.y - r
	while z <= c.y + r:
		var x := Terrain.road_x(z)
		if Vector2(x, z).distance_to(c) < r - 20.0:
			for side in [-1.0, 1.0]:
				_town_tree(Vector2(x + side * 24.0, z), rng.randf_range(7.0, 9.5), Props.SP_KEYAKI)
		z += 22.0


## Which way the sea is from c (a unit axis: the waterfront is squared to it), ZERO if none near.
func _sea_dir(c: Vector2, r: float) -> Vector2:
	var best := Vector2.ZERO
	var most := 0
	for d in [Vector2(0, -1), Vector2(1, 0), Vector2(0, 1), Vector2(-1, 0)]:
		var n := 0
		for k in range(1, 9):
			if Terrain.zone_at(c.x + d.x * r * 0.3 * k, c.y + d.y * r * 0.3 * k).b > 0.5:
				n += 1
		if n > most:
			most = n
			best = d
	return best


func _water_near(q: Vector2, reach: float) -> bool:
	for d in [Vector2(0, -1), Vector2(1, 0), Vector2(0, 1), Vector2(-1, 0)]:
		if Terrain.zone_at(q.x + d.x * reach, q.y + d.y * reach).b > 0.5:
			return true
	return false


## The harbour: a quay along the shore, three piers out into the water, cranes, oil tanks and
## a few boats. Hard (solids), one static mesh.
func _harbour(c: Vector2, r: float, dir: Vector2, f: Dictionary) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sea := Terrain.sea_level
	var top := float(f.get("level", sea + 4.0))
	var bst: SurfaceTool = p.begin_bst()  # the oil tanks (building shader)
	# The shore straight out from the centre.
	var shore := c
	for k in 200:
		shore = c + dir * (k * 10.0)
		if Terrain.zone_at(shore.x, shore.y).b > 0.5:
			break
	var side := Vector2(-dir.y, dir.x)
	# The quay: a concrete apron along the waterline.
	var q0 := shore - side * r * 0.8 - dir * 25.0
	var q1 := shore + side * r * 0.8 + dir * 8.0
	var quay := AABB(Vector3(minf(q0.x, q1.x), sea - 6.0, minf(q0.y, q1.y)), Vector3(absf(q1.x - q0.x), top + 0.3 - (sea - 6.0), absf(q1.y - q0.y)))
	p._box(st, quay, CONCRETE)
	p.solids.append(quay)
	# Piers.
	for k in [-1, 0, 1]:
		var base: Vector2 = shore + side * (k * r * 0.45)
		var tip: Vector2 = base + dir * 170.0
		if Terrain.water_depth(tip.x, tip.y) < 2.0:
			continue
		var lo := Vector2(minf(base.x, tip.x), minf(base.y, tip.y)) - side.abs() * 7.0
		var hi := Vector2(maxf(base.x, tip.x), maxf(base.y, tip.y)) + side.abs() * 7.0
		var deck := AABB(Vector3(lo.x, top - 1.2, lo.y), Vector3(hi.x - lo.x, 1.5, hi.y - lo.y))
		p._box(st, deck, CONCRETE * 0.95)
		p.solids.append(deck)
		for t in range(0, 171, 34):
			var pp: Vector2 = base + dir * float(t)
			for s in [-1.0, 1.0]:
				var pc: Vector2 = pp + side * s * 5.5
				p._box(st, AABB(Vector3(pc.x - 0.8, sea - 12.0, pc.y - 0.8), Vector3(1.6, top - 1.2 - (sea - 12.0), 1.6)), CONCRETE * 0.7)
		# A fishing boat or two tied up alongside.
		for b in rng.randi_range(1, 2):
			var bp: Vector2 = base + dir * rng.randf_range(40.0, 150.0) + side * (12.0 if rng.randf() < 0.5 else -12.0)
			_boat(st, bp, dir, sea)
	# Cranes on the quay: a lattice tower, the cab, the boom out over the water.
	for k in [-1, 1]:
		var cp: Vector2 = shore + side * (k * r * 0.25) - dir * 10.0
		var tower := AABB(Vector3(cp.x - 2.5, top, cp.y - 2.5), Vector3(5.0, 30.0, 5.0))
		p._box(st, tower, Color(0.62, 0.42, 0.18))
		p.solids.append(tower)
		p._box(st, AABB(Vector3(cp.x - 4.0, top + 30.0, cp.y - 4.0), Vector3(8.0, 5.0, 8.0)), Color(0.55, 0.55, 0.5))
		var tipc: Vector2 = cp + dir * 34.0
		var lo := Vector2(minf(cp.x, tipc.x), minf(cp.y, tipc.y)) - side.abs() * 1.2
		var hi := Vector2(maxf(cp.x, tipc.x), maxf(cp.y, tipc.y)) + side.abs() * 1.2
		p._box(st, AABB(Vector3(lo.x, top + 32.0, lo.y), Vector3(hi.x - lo.x, 2.0, hi.y - lo.y)), Color(0.62, 0.42, 0.18))
	# Oil tanks at the quay's end.
	for k in 3:
		var tp := shore + side * (r * 0.95 + k * 26.0) - dir * 40.0
		var g := Terrain.height(tp.x, tp.y)
		p._fc(bst, Color(tp.x - 10.0, tp.x + 10.0, g, g + 11.0), Color(Props.BS.STEEL, 0, 1, 0.5))
		p._prism(bst, Vector3(tp.x, g - 1.0, tp.y), 10.0, 10.0, 12.0, 10, Color(0.66, 0.66, 0.62, 0.0), Color(), false)
		p._nofc(bst)
		p._prism(bst, Vector3(tp.x, g + 11.0, tp.y), 10.0, 2.0, 2.0, 10, Color(0.58, 0.58, 0.55, 0.0), Color(0.5, 0.5, 0.48, 0.0), true)
		p.solids.append(AABB(Vector3(tp.x - 10.0, g - 1.0, tp.y - 10.0), Vector3(20.0, 14.0, 20.0)))
	# Boats moored out in the harbour.
	for k in 4:
		var bp := shore + dir * rng.randf_range(220.0, 520.0) + side * rng.randf_range(-r, r)
		if Terrain.water_depth(bp.x, bp.y) > 3.0:
			_boat(st, bp, dir.rotated(rng.randf_range(-0.6, 0.6)), sea)
	if bool(f.get("harbour_extra", false)):
		_harbour_extra(st, shore, dir, side, r, sea, top)
	p._add(st)
	p.add_bst(bst)
	_claim(shore.x, shore.y, 40.0)


## (HARBOUR EXTRA, Minato 2026-11-02: "a bit of everything ... but remember performance": all in the harbour's one static
## mesh, no draw call of its own; its own seeded rng, so the rest of the zone's draws are as they were.) A breakwater
## across the harbour mouth with a gap and a red light at its end, a fish market (an open roof on posts) and two boat
## sheds on the quay's ends, crates, fish boxes and net heaps along it, clear of the evacuation point in the middle.
func _harbour_extra(st: SurfaceTool, shore: Vector2, dir: Vector2, side: Vector2, r: float, sea: float, top: float) -> void:
	var hr := RandomNumberGenerator.new()
	hr.seed = 90210
	var ax := absf(side.x) > absf(side.y)  # (boxes are axis-aligned: the quay's run is along the nearer axis)
	var span := func(a: Vector2, b: Vector2, wd: float, y0: float, hgt: float) -> AABB:
		var lo := Vector2(minf(a.x, b.x), minf(a.y, b.y)) - (Vector2(0, wd) if ax else Vector2(wd, 0))
		var hi := Vector2(maxf(a.x, b.x), maxf(a.y, b.y)) + (Vector2(0, wd) if ax else Vector2(wd, 0))
		return AABB(Vector3(lo.x, y0, lo.y), Vector3(hi.x - lo.x, hgt, hi.y - lo.y))
	# The breakwater: two arms across the mouth, the gap in the middle for the ships.
	var bw := shore + dir * 560.0
	for arm in [[-r * 1.3, -50.0], [130.0, r * 1.1]]:  # (the gap on the ships' way out: Evac's sail route, x +65 off the shore's middle)
		var a: Vector2 = bw + side * float(arm[0])
		var b: Vector2 = bw + side * float(arm[1])
		var box: AABB = span.call(a, b, 7.0, sea - 8.0, 11.0)
		p._box(st, box, Color(0.50, 0.49, 0.46))
		p.solids.append(box)
		# the tetrapods' broken line along its sea side
		var n := int(a.distance_to(b) / 9.0)
		for k in n:
			var tq: Vector2 = a.lerp(b, (k + 0.5) / n) + dir * 9.0
			var s := hr.randf_range(2.2, 3.2)
			p._box(st, AABB(Vector3(tq.x - s, sea - 2.0, tq.y - s), Vector3(s * 2.0, s + hr.randf_range(0.5, 1.8), s * 2.0)), Color(0.56, 0.55, 0.52) * hr.randf_range(0.9, 1.05))
	var lt: Vector2 = bw - side * 50.0
	p._box(st, AABB(Vector3(lt.x - 2.0, sea + 3.0, lt.y - 2.0), Vector3(4.0, 9.0, 4.0)), Color(0.75, 0.16, 0.12))
	p._box(st, AABB(Vector3(lt.x - 1.4, sea + 12.0, lt.y - 1.4), Vector3(2.8, 1.6, 2.8)), Color(0.92, 0.9, 0.82))
	# The fish market: an open roof on posts at the quay's west end, the boat sheds at its east end.
	var fm := shore - side * r * 0.55 - dir * 12.0
	var roof: AABB = span.call(fm - side * 24.0, fm + side * 24.0, 9.0, top + 6.0, 1.0)
	p._box(st, roof, Color(0.45, 0.52, 0.56))
	for t in 5:
		for sd in [-1.0, 1.0]:
			var pc: Vector2 = fm + side * (-22.0 + t * 11.0) + dir * sd * 8.0
			p._box(st, AABB(Vector3(pc.x - 0.3, top, pc.y - 0.3), Vector3(0.6, 6.0, 0.6)), Color(0.4, 0.4, 0.4))
	p.solids.append(AABB(roof.position - Vector3(0, 6.0, 0), roof.size + Vector3(0, 6.0, 0)))
	for k in 2:
		var bs: Vector2 = shore + side * (r * 0.5 + k * 22.0) - dir * 10.0
		var shed: AABB = span.call(bs - dir * 10.0, bs + dir * 10.0, 8.0, top, 7.0)
		if ax:
			shed = AABB(Vector3(bs.x - 8.0, top, bs.y - 10.0), Vector3(16.0, 7.0, 20.0))
		p._box(st, shed, [Color(0.62, 0.5, 0.36), Color(0.48, 0.55, 0.6)][k])
		p._box(st, AABB(shed.position + Vector3(-0.5, 7.0, -0.5), Vector3(shed.size.x + 1.0, 0.8, shed.size.z + 1.0)), Color(0.35, 0.36, 0.38))
		p.solids.append(shed)
	# Crates, fish boxes and net heaps along the quay, never within 70 m of the evacuation point (the quay's middle).
	for k in 26:
		var along := hr.randf_range(-r * 0.75, r * 0.75)
		if absf(along) < 70.0:
			continue
		var cq: Vector2 = shore + side * along - dir * hr.randf_range(4.0, 20.0)
		var kind := hr.randi() % 3
		if kind == 2:
			p._box(st, AABB(Vector3(cq.x - 1.6, top, cq.y - 1.6), Vector3(3.2, 0.9, 3.2)), Color(0.26, 0.36, 0.30))  # a net heap
			continue
		var col: Color = [Color(0.2, 0.42, 0.7), Color(0.85, 0.45, 0.12), Color(0.55, 0.42, 0.28)][hr.randi() % 3]
		for lvl in hr.randi_range(1, 3):
			p._box(st, AABB(Vector3(cq.x - 1.0, top + lvl * 0.7 - 0.7, cq.y - 0.7), Vector3(2.0, 0.66, 1.4)), col * hr.randf_range(0.85, 1.05))


## (LANDMARKS, Minato 2026-11-02: a few tall things to know the town by) A town feature's "landmarks": [{"kind", "at"}]:
## "water_tower" (a tank on four legs), "mast" (a red-and-white radio mast), "fire_tower" (a hinomi yagura, the old
## quarter's lattice fire-watch tower with its bell), "school" (a three-storey school, its yard left open: a breakable
## KIND_HALL), "castle" (THE SEAWALL's city: assets/seawall/castle.glb in its park). Built first, their ground claimed, so
## the grid keeps off them; the static parts in one mesh.
func _landmarks(f: Dictionary, group: String) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var any := false
	for lm in f.get("landmarks", []):
		var q := Vector2(float(lm["at"][0]), float(lm["at"][1]))
		var g := Terrain.height(q.x, q.y)
		match String(lm.get("kind", "")):
			"water_tower":
				_claim(q.x, q.y, 12.0)
				for lx in [-1.0, 1.0]:
					for lz in [-1.0, 1.0]:
						p._box(st, AABB(Vector3(q.x + lx * 4.0 - 0.4, g, q.y + lz * 4.0 - 0.4), Vector3(0.8, 22.0, 0.8)), Color(0.5, 0.5, 0.48))
				p._box(st, AABB(Vector3(q.x - 4.4, g + 10.0, q.y - 4.4), Vector3(8.8, 0.4, 8.8)), Color(0.45, 0.45, 0.43))
				p._prism(st, Vector3(q.x, g + 22.0, q.y), 6.0, 6.0, 7.0, 10, Color(0.80, 0.80, 0.76), Color(0.6, 0.6, 0.58), true)
				p.solids.append(AABB(Vector3(q.x - 6.0, g, q.y - 6.0), Vector3(12.0, 29.0, 12.0)))
			"mast":
				_claim(q.x, q.y, 6.0)
				for k in 6:
					p._box(st, AABB(Vector3(q.x - 0.8, g + k * 8.0, q.y - 0.8), Vector3(1.6, 8.0, 1.6)), Color(0.78, 0.2, 0.15) if k % 2 == 0 else Color(0.92, 0.92, 0.9))
				p.solids.append(AABB(Vector3(q.x - 1.0, g, q.y - 1.0), Vector3(2.0, 48.0, 2.0)))
			"fire_tower":
				_claim(q.x, q.y, 5.0)
				for lx in [-1.0, 1.0]:
					for lz in [-1.0, 1.0]:
						p._box(st, AABB(Vector3(q.x + lx * 1.6 - 0.2, g, q.y + lz * 1.6 - 0.2), Vector3(0.4, 14.0, 0.4)), Color(0.32, 0.26, 0.2))
				for k in 4:
					p._box(st, AABB(Vector3(q.x - 1.8, g + 2.5 + k * 3.2, q.y - 1.8), Vector3(3.6, 0.25, 3.6)), Color(0.32, 0.26, 0.2))
				p._box(st, AABB(Vector3(q.x - 2.0, g + 14.0, q.y - 2.0), Vector3(4.0, 0.6, 4.0)), Color(0.3, 0.3, 0.3))
				p._box(st, AABB(Vector3(q.x - 0.5, g + 12.4, q.y - 0.5), Vector3(1.0, 1.2, 1.0)), Color(0.55, 0.42, 0.2))  # (the bell)
				p.solids.append(AABB(Vector3(q.x - 2.0, g, q.y - 2.0), Vector3(4.0, 15.0, 4.0)))
			"castle":
				# (THE SEAWALL's city, 2026-11-03: the old castle in the city's heart, tools/blender/seawall_castle.py: its
				# moat and rampart 184 x 168 m, the keep ~49 m; a park of cedars and pines round it, the grid kept off)
				_claim(q.x, q.y, 96.0)
				var cs: Node3D = (load("res://assets/seawall/castle.glb") as PackedScene).instantiate()
				cs.position = Vector3(q.x, g, q.y)
				_castle_detail(cs)
				p.add_child(cs)
				p.solids.append(AABB(Vector3(q.x - 31.0, g - 1.0, q.y - 27.0), Vector3(62.0, 15.0, 54.0)))  # (the ishigaki)
				p.solids.append(AABB(Vector3(q.x - 19.0, g + 14.0, q.y - 15.0), Vector3(38.0, 40.0, 30.0)))  # (the keep: round 2, 2026-11-12)
				for k in 26:
					var ta := TAU * k / 26.0 + rng.randf_range(-0.08, 0.08)
					_town_tree(q + Vector2(cos(ta), sin(ta)) * rng.randf_range(102.0, 140.0), rng.randf_range(9.0, 14.0), Props.SP_PINE if k % 3 == 0 else Props.SP_KEYAKI)
				_claim(q.x, q.y, 150.0)  # (the park: the grid keeps off it)
			"school":
				if _free(q.x, q.y, 34.0):
					_claim(q.x, q.y, 34.0)
					_put(Props.KIND_HALL, q.x, q.y - 12.0, 0.0, 56.0, 13.0, 12.0, Color(0.86, 0.84, 0.78), 0, group)
		any = true
	if any:
		p._add(st)


## The castle's flat-coloured stone, plaster, roofs and gravel given the shared detail tiles the town's props wear (PropDetail.std: no new art;
## the Developer 2026-11-09, "texture building": it was bare flat colour beside the textured blocks). The moat's water is left as it is.
## 2026-11-12 (the Developer: "hunt down any crude or non textured areas"): its stone, roofs and plaster were still near-flat at any
## distance (a 6 m mottle): now the painterly set's own dressed stone (the ishigaki's and the rampart's blocks), kawara and plaster
## (assets/seawall/castle_*.png, its layers), each at its own colour; the moat a dark rippled water, not a flat sky-blue sheet.
const CASTLE_TEX := {"stone": ["res://assets/seawall/castle_stone.png", 4.5, Color(1.0, 0.98, 0.94)],
	"roof": ["res://assets/seawall/castle_kawara.png", 2.2, Color(0.86, 1.0, 0.96)],
	"plaster": ["res://assets/seawall/castle_plaster.png", 4.0, Color(1.0, 1.0, 1.0)]}
const MOAT_SHADER := preload("res://shaders/castle_moat.gdshader")
const BAILEY_SHADER := preload("res://shaders/castle_bailey.gdshader")
func _castle_detail(n: Node) -> void:
	var kinds := {"wood": "wood", "gold": "metal", "gravel": "gravel"}
	var ripples: NoiseTexture2D = null
	for ch in n.find_children("*", "MeshInstance3D", true, false):
		var mi := ch as MeshInstance3D
		for si in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(si) as StandardMaterial3D
			if m == null:
				continue
			var nm := String(m.resource_name)
			if CASTLE_TEX.has(nm) and m.albedo_texture == null:
				var spec: Array = CASTLE_TEX[nm]
				m.albedo_texture = load(String(spec[0]))
				m.albedo_color = spec[2]
				m.uv1_triplanar = true
				m.uv1_triplanar_sharpness = 4.0
				m.uv1_scale = Vector3.ONE / float(spec[1])
				m.roughness = 1.0
			elif nm == "moat" and m.normal_texture == null:
				# (the Developer 2026-11-16: "water in the castle looks bad": a moat of its own, shaders/castle_moat.gdshader: murky, algae in
				# the corners, lotus pads, slow ripples, a dull reflection)
				if ripples == null:
					var fn := FastNoiseLite.new()
					fn.frequency = 0.045
					ripples = NoiseTexture2D.new()
					ripples.width = 256
					ripples.height = 256
					ripples.seamless = true
					ripples.as_normal_map = true
					ripples.bump_strength = 3.0
					ripples.noise = fn
				m.normal_texture = ripples  # (marks the shared material done: the glb's copies are one resource)
				var sm := ShaderMaterial.new()
				sm.shader = MOAT_SHADER
				sm.set_shader_parameter("ripples", ripples)
				mi.mesh.surface_set_material(si, sm)
			elif nm == "gravel":
				# (the bailey: a lawn, gravel walks and apron, a stone coping: shaders/castle_bailey.gdshader)
				var bm := ShaderMaterial.new()
				bm.shader = BAILEY_SHADER
				mi.mesh.surface_set_material(si, bm)
			elif kinds.has(nm):
				PropDetail.std(m, String(kinds[nm]), 4.0)


## A fishing boat (~18 m) lying along `along`, afloat.
func _boat(st: SurfaceTool, at: Vector2, along: Vector2, sea: float) -> void:
	var ax := absf(along.x) > absf(along.y)  # (boxes are axis-aligned: it lies along the nearer axis)
	var hl := 9.0
	var hw := 2.6
	var ext := Vector3(hl if ax else hw, 0, hw if ax else hl)
	var hull_col: Color = [Color(0.72, 0.72, 0.68), Color(0.25, 0.32, 0.45), Color(0.55, 0.2, 0.16)][rng.randi() % 3]
	p._box(st, AABB(Vector3(at.x - ext.x, sea - 1.2, at.y - ext.z), Vector3(ext.x * 2.0, 2.6, ext.z * 2.0)), hull_col)
	var cab := Vector3(ext.x * 0.3, 0, ext.z * 0.3)
	p._box(st, AABB(Vector3(at.x - cab.x - 1.0, sea + 1.4, at.y - cab.z - 1.0), Vector3(cab.x * 2.0 + 2.0, 2.4, cab.z * 2.0 + 2.0)), Color(0.85, 0.85, 0.82))
	p._box(st, AABB(Vector3(at.x - 0.15, sea + 3.8, at.y - 0.15), Vector3(0.3, 4.0, 0.3)), Color(0.3, 0.3, 0.3))


## A FARP, a mountain post or a landing pad (zone_builder "farp" / "post" / "pad").
## FARP: two TSF pads, fuel bladders, ammunition containers, tents (breakable), a mast.
## Post: one pad, a sandbag ring, containers and a hut, a tall comms mast and dish.
## Pad: one pad. All hard apart from the tents and huts.
func _site(f: Dictionary) -> void:
	var kind := String(f["type"])
	var c := Vector2(float(f["c"][0]), float(f["c"][1]))
	var group := "site_" + String(f["id"])
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var g := Terrain.height(c.x, c.y)
	var olive := Color(0.36, 0.38, 0.26)
	var steel := Color(0.30, 0.30, 0.32)
	if kind == "farp":
		_pad_mark(st, c + Vector2(-35, 0), g)
		_pad_mark(st, c + Vector2(35, 0), g)
		for k in 3:
			var b := c + Vector2(-50.0 + k * 22.0, 60.0)
			p._box(st, AABB(Vector3(b.x - 7.0, Terrain.height(b.x, b.y) - 0.3, b.y - 4.5), Vector3(14.0, 1.6, 9.0)), Color(0.18, 0.2, 0.16))  # fuel bladders
		# Ammunition containers: the base kit's (the Developer 2026-10-30, "old assets here re cargo containers": the
		# flat olive boxes read as bare concrete blocks), its 12 m container at half length, a 20-footer; the old box
		# where the kit is off. The collision boxes as before.
		var kb := BaseKit.Batch.new()
		for k in 4:
			var b := c + Vector2(40.0 + (k % 2) * 8.0, 58.0 + (k / 2) * 4.0)
			var box := AABB(Vector3(b.x - 3.0, Terrain.height(b.x, b.y) - 0.3, b.y - 1.3), Vector3(6.0, 2.6, 2.6))
			var gy := minf(Terrain.height(b.x - 3.0, b.y), Terrain.height(b.x + 3.0, b.y)) - 0.05
			var _ok := kb.add(["container_green", "container_sand"][k % 2], Transform3D(Basis().scaled(Vector3(0.5, 1.0, 1.0)), Vector3(b.x, gy, b.y)))
			if not _ok:
				p._box(st, box, olive)
			p.solids.append(box)
		kb.build(p)
		for k in 3:
			var t := c + Vector2(-60.0 + k * 20.0, -62.0)
			_claim(t.x, t.y, 8.0)
			_put(Props.KIND_HUT, t.x, t.y, 0.0, 12.0, 6.0, 3.4, olive, 6, group)
		_mast(st, c + Vector2(70, -50), 18.0, steel)
		_claim(c.x, c.y, 90.0)
	elif kind == "post":
		_pad_mark(st, c, g)
		var rr := float(f.get("r", 55.0)) - 6.0
		for k in 20:
			var a := TAU * k / 20.0
			if k == 0 or k == 10:
				continue  # (gaps in the ring)
			var q := c + Vector2(cos(a), sin(a)) * rr
			p._box(st, AABB(Vector3(q.x - 2.0, Terrain.height(q.x, q.y) - 0.4, q.y - 2.0), Vector3(4.0, 1.6, 4.0)), Color(0.55, 0.5, 0.38))  # sandbags
		for k in 2:
			var b := c + Vector2(-rr * 0.6, -10.0 + k * 6.0)
			var box := AABB(Vector3(b.x - 3.0, Terrain.height(b.x, b.y) - 0.3, b.y - 1.3), Vector3(6.0, 2.6, 2.6))
			p._box(st, box, olive)
			p.solids.append(box)
		var hq := c + Vector2(rr * 0.55, 8.0)
		_claim(hq.x, hq.y, 6.0)
		_put(Props.KIND_HUT, hq.x, hq.y, PI * 0.5, 10.0, 5.0, 3.4, olive, 6, group)
		_mast(st, c + Vector2(rr * 0.55, -14.0), 32.0, steel)
		_claim(c.x, c.y, rr)
	else:
		_pad_mark(st, c, g)
		_claim(c.x, c.y, 30.0)
	p._add(st)


## A TSF pad: a concrete square with a yellow ring and cross (as the airfield's).
## (the Developer's LASERJAGD notes 2026-10-21 #1, "this concrete pad still clipping into the ground": it was one
## level 44 m slab at the site centre's height, and the coast FARP's pads sit on the farp track's graded ramp (the
## zone builder's road stage runs after its levelling), so the uphill edge was buried and the downhill one stood
## proud. It is laid in PAD_TILES x PAD_TILES slabs now, each at the ground under it (its corners' mean + 0.25 m,
## down to below its lowest corner), the marks on the slab under them: a pad on a slope steps with it. The same
## boxes as before, only placed per slab: no new geometry.)
## (the Developer 2026-10-25 #1, "the textures for the pads here look messed up": the 121 stepped slabs showed as a
## patchwork, every slab's lit riser and shaded edge a stripe across the pad, and the ring's 16 separate 3.2 m squares
## and the cross's per-slab bars read as random yellow tiles. Now the pad is ONE draped concrete surface: a
## PAD_TILES x PAD_TILES grid whose corners sit PAD_LIFT over the ground, so it bends with the slope with no steps,
## a skirt round its edge down below the ground, and a continuous painted ring and cross laid on it. Fewer
## triangles than the slabs; the same SurfaceTool and material.)
const PAD_TILES := 16
const PAD_HALF := 22.0
const PAD_LIFT := 0.25
const PAD_PAINT := 0.06  # the ring and the cross over the concrete


func _pad_mark(st: SurfaceTool, at: Vector2, _g: float) -> void:
	var yellow := Color(0.66, 0.54, 0.18)
	var conc := Color(0.53, 0.53, 0.5)  # (a shade under the old slabs: one sunlit top glared next to the frames' grey footings)
	var n := PAD_TILES
	var w := PAD_HALF * 2.0 / n
	var top := PackedFloat32Array()
	top.resize((n + 1) * (n + 1))
	for j in n + 1:
		for i in n + 1:
			top[j * (n + 1) + i] = Terrain.height(at.x - PAD_HALF + i * w, at.y - PAD_HALF + j * w) + PAD_LIFT
	var v := func(i: int, j: int) -> Vector3:
		return Vector3(at.x - PAD_HALF + i * w, top[j * (n + 1) + i], at.y - PAD_HALF + j * w)
	for j in n:
		for i in n:
			p._quad(st, v.call(i, j), v.call(i + 1, j), v.call(i + 1, j + 1), v.call(i, j + 1), conc)
	# The skirt: each edge cell's side down to below the ground under it (no gap on the downhill side).
	var mid := Vector3(at.x, top[(n / 2) * (n + 1) + n / 2] - 3.0, at.y)
	for k in n:
		for e in [[k, 0, k + 1, 0], [n, k, n, k + 1], [k + 1, n, k, n], [0, k + 1, 0, k]]:
			var a: Vector3 = v.call(e[0], e[1])
			var b: Vector3 = v.call(e[2], e[3])
			var lo := minf(Terrain.height(a.x, a.z), Terrain.height(b.x, b.z)) - 0.75
			p._quad(st, a, b, Vector3(b.x, lo, b.z), Vector3(a.x, lo, a.z), conc * 0.9, mid)
	# The ring: one band, 1.2 m wide at 15 m, in 48 draped pieces.
	var segs := 48
	for k in segs:
		var a0 := TAU * k / segs
		var a1 := TAU * (k + 1) / segs
		var pts: Array[Vector3] = []
		for q in [[a0, 14.4], [a0, 15.6], [a1, 15.6], [a1, 14.4]]:
			var x: float = at.x + cos(q[0]) * q[1]
			var z: float = at.y + sin(q[0]) * q[1]
			pts.append(Vector3(x, pad_top(at, x, z) + PAD_PAINT, z))
		_paint(st, pts, yellow)
	# The cross: two bars 16 m long, 1.2 m wide, in 2 m draped pieces.
	for k in 8:
		var u0 := -8.0 + k * 2.0
		var u1 := u0 + 2.0
		for bar in 2:
			var pts: Array[Vector3] = []
			for q in [[u0, -0.6], [u0, 0.6], [u1, 0.6], [u1, -0.6]]:
				var x: float = at.x + (q[0] if bar == 0 else q[1])
				var z: float = at.y + (q[1] if bar == 0 else q[0])
				pts.append(Vector3(x, pad_top(at, x, z) + PAD_PAINT + 0.005 * bar, z))
			_paint(st, pts, yellow)


## A flat painted quad on the pad, facing up whatever order its corners come in.
func _paint(st: SurfaceTool, pts: Array[Vector3], col: Color) -> void:
	var c := (pts[0] + pts[1] + pts[2] + pts[3]) * 0.25 - Vector3(0, 5.0, 0)
	p._quad(st, pts[0], pts[1], pts[2], pts[3], col, c)


## The top of _pad_mark's concrete under (x, z): the grid's corners (the ground there + PAD_LIFT), interpolated
## over the cell's two triangles as drawn (corner 00-10-11 and 00-11-01). tools/pad_ground_check.gd keeps a copy.
func pad_top(at: Vector2, x: float, z: float) -> float:
	var w := PAD_HALF * 2.0 / PAD_TILES
	var fx := clampf((x - (at.x - PAD_HALF)) / w, 0.0, PAD_TILES - 0.0001)
	var fz := clampf((z - (at.y - PAD_HALF)) / w, 0.0, PAD_TILES - 0.0001)
	var i := floorf(fx)
	var j := floorf(fz)
	var u := fx - i
	var t := fz - j
	var x0 := at.x - PAD_HALF + i * w
	var z0 := at.y - PAD_HALF + j * w
	var h00 := Terrain.height(x0, z0)
	var h10 := Terrain.height(x0 + w, z0)
	var h11 := Terrain.height(x0 + w, z0 + w)
	var h01 := Terrain.height(x0, z0 + w)
	var h := h00 + (h10 - h00) * u + (h11 - h10) * t if u >= t else h00 + (h11 - h01) * u + (h01 - h00) * t
	return h + PAD_LIFT


## A lattice comms mast `h` m tall with a dish (hard).
func _mast(st: SurfaceTool, at: Vector2, h: float, steel: Color) -> void:
	var g := Terrain.height(at.x, at.y)
	var m := AABB(Vector3(at.x - 0.8, g - 0.5, at.y - 0.8), Vector3(1.6, h + 0.5, 1.6))
	p._box(st, m, steel)
	p.solids.append(m)
	p._box(st, AABB(Vector3(at.x - 1.6, g + h * 0.7, at.y + 0.8), Vector3(3.2, 3.2, 0.6)), Color(0.75, 0.75, 0.72))


# --- trees ---------------------------------------------------------------------------

## Forests from the zone map: dense on the lower slopes round the valleys (where the fighting
## is), thin up on the mountains (the terrain's canopy shading carries those from a distance);
## hedgerow and garden trees scattered over the floor.
## The build cache's key (BuildCache "zone_trees"): bump when the tree list's rules change.
const TREES_CODE := 1


## The forests' and hedgerows' trees: the list from the zone map (~0.5 s of GDScript over a million cells),
## kept in the build cache by a hash of everything it reads (the map, the heights, the zone's data, the
## buildings placed before it): a hit is the very same list, so every prop id comes out the same.
func _trees() -> void:
	var key := ""
	if BuildCache.enabled():
		key = BuildCache.digest(BuildCache.code_key("zone_trees", TREES_CODE, ["res://scripts/zone_props.gd", "res://scripts/terrain.gd"]) + [
			Terrain.zone, Terrain.loaded_version, Terrain.zone_map, Terrain.heights, zd, _placed])
		var d := BuildCache.fetch("zone_trees", key)
		if d.get("t") is PackedFloat64Array and (d["t"] as PackedFloat64Array).size() % 6 == 0:
			var f: PackedFloat64Array = d["t"]
			var cached: Array = []
			cached.resize(f.size() / 6)
			for i in cached.size():
				var o := i * 6
				cached[i] = [f[o], f[o + 1], f[o + 2], f[o + 3], f[o + 4], int(f[o + 5])]
			if "--build-cache-verify" in OS.get_cmdline_user_args():
				var fresh := _tree_list()
				LogBatch.out("BUILDCACHE zone_trees verify %s (%d trees)" % ["PASS" if var_to_bytes(fresh) == var_to_bytes(cached) else "FAIL", cached.size()])
			p.zone_trees(cached)
			return
	var list := _tree_list()
	if key != "":
		var f := PackedFloat64Array()
		f.resize(list.size() * 6)
		for i in list.size():
			var e: Array = list[i]
			for k in 6:
				f[i * 6 + k] = float(e[k])
		BuildCache.store("zone_trees", key, {"t": f})
	p.zone_trees(list)


func _tree_list() -> Array:
	var map: PackedByteArray = Terrain.zone_map
	var hts: PackedFloat32Array = Terrain.heights
	var n := Terrain.N
	var cell := Terrain.CELL
	# (a built zone has no one valley: its trees are measured from its base level)
	var floor_s := float(zd["valley"]["floor_south"]) if zd.has("valley") else float(zd.get("terrain", {}).get("base", 0.0))
	var floor_n := float(zd["valley"]["floor_north"]) if zd.has("valley") else floor_s
	var trng := RandomNumberGenerator.new()
	trng.seed = int(zd.get("seed", 1)) + 101
	var list: Array = []  # [x, z, kind roll, scale, metres above the floor, open floor (not forest)]
	var x0 := -Terrain.HALF
	# Keep trees off the buildings and the airfield.
	var occ := {}
	for e in _placed:
		var c: Vector2 = e[0]
		var r := float(e[1]) + 5.0
		for gz in range(floori((c.y - r) / 10.0), floori((c.y + r) / 10.0) + 1):
			for gx in range(floori((c.x - r) / 10.0), floori((c.x + r) / 10.0) + 1):
				occ[Vector2i(gx, gz)] = true
	var flat: Array = zd["base"]["flat"] if zd.has("base") else [0, 0, 0, 0]
	# A built zone can thin its forests ("cover": {"trees": share, "tree_near": m, "tree_mid": m}:
	# full density up to tree_near m over the floor, a fifth of it to tree_mid, a trace above).
	var cov: Dictionary = zd.get("cover", {})
	var t_k := float(cov.get("trees", 1.0))
	var t_near := float(cov.get("tree_near", 140.0))
	var t_mid := float(cov.get("tree_mid", 300.0))
	var t_lone := float(cov.get("lone_trees", 1.0))  # (the open floor's lone trees and hedgerows: 0 on the Hive's bare rock)
	for j in range(1, n - 1):
		var z := x0 + j * cell
		var floor_h := lerpf(floor_s, floor_n, (Terrain.HALF - z) / Terrain.SIZE)
		for i in range(1, n - 1):
			var k := j * n + i
			var fo := map[k * 4 + 3]
			var farm := map[k * 4 + 1]
			var want := 0.0
			if fo > 40:
				var above := hts[k] - floor_h
				want = fo / 255.0 * (1.0 if above < t_near else (0.22 if above < t_mid else 0.03)) * t_k
			elif farm < 30 and map[k * 4 + 2] == 0 and map[k * 4] < 200:
				want = 0.035 * t_lone  # lone trees and hedgerows on the open floor
			elif farm >= 30:
				want = 0.006 * t_lone
			if want <= 0.0:
				continue
			var cnt := int(want) + (1 if trng.randf() < want - int(want) else 0)
			for t in cnt:
				var x := x0 + (i + trng.randf() - 0.5) * cell
				var tz := z + (trng.randf() - 0.5) * cell
				var roll := trng.randf()
				var sc := trng.randf_range(0.75, 1.35)
				if occ.has(Vector2i(floori(x / 10.0), floori(tz / 10.0))):
					continue
				if x > float(flat[0]) - 20.0 and x < float(flat[2]) + 20.0 and tz > float(flat[1]) - 20.0 and tz < float(flat[3]) + 20.0:
					continue
				list.append([x, tz, roll, sc, hts[k] - floor_h, 0 if fo > 40 else 1])
	return list
