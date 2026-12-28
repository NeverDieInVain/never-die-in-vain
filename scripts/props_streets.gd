extends "res://scripts/props_damage.gd"
## Part of props.gd, split by layer (tools/split_gd.py; docs/architecture/README.md).
## Layer 4 of 7: lanes, paved streets, street paths and road clearing
## Holds no behaviour of its own beyond what was moved here verbatim; the finished
## object is props.gd, which extends the top layer.



## NO HOUSE IN THE ROAD (the Developer 2026-11-12: "random roads that criss cross and have houses in the middle of the road"): once
## everything's built, a building standing on a lane or street (Props.lanes, sampled every 3 m, its footprint reaching 0.6 m into
## the way) or on a paved road (Terrain's: its middle or an inset corner) is taken away (remove_building: the same on every machine,
## the build being). --road-clash logs them first as ROADCLASH lines (by kind of road, by 250 m area, a building and its lane).
func _clear_roads() -> void:
	var t0 := Time.get_ticks_msec()
	var ids := _road_clash("--road-clash" in OS.get_cmdline_user_args())
	for id in ids:
		remove_building(id)
	LogBatch.out("PROPS no house in the road: %d taken off lanes and roads in %d ms" % [ids.size(), Time.get_ticks_msec() - t0])


func _road_clash(log_them: bool) -> Array:
	var on_lane := {}
	var lane_of := {}
	for ln in lanes:
		var a: Vector2 = ln[0]
		var b: Vector2 = ln[1]
		var w: float = ln[2]
		var n := maxi(1, ceili(a.distance_to(b) / 3.0))
		for i in n + 1:
			var q := a.lerp(b, float(i) / n)
			var g := Terrain.height(q.x, q.y)
			for id in hits(Vector3(q.x, g, q.y), maxf(w * 0.5 - 0.6, 0.5), 40.0):
				if id < prop_hx.size() and prop_hx[id] > 0.0:
					on_lane[id] = q
					if not lane_of.has(id):
						lane_of[id] = "%.0f,%.0f -> %.0f,%.0f w %.1f" % [a.x, a.y, b.x, b.y, w]
	var on_road := {}
	for id in tree_solids.size():
		if id >= prop_hx.size() or prop_hx[id] <= 0.0 or broken[id] != 0:
			continue
		var c := (tree_solids[id] as AABB).get_center()
		var a := prop_yaw[id]
		var ex := Vector2(cos(a), -sin(a)) * maxf(prop_hx[id] - 1.0, 0.0)
		var ez := Vector2(sin(a), cos(a)) * maxf(prop_hz[id] - 1.0, 0.0)
		for o: Vector2 in [Vector2.ZERO, ex + ez, ex - ez, -ex + ez, -ex - ez]:
			var q: Vector2 = Vector2(c.x, c.z) + o
			# (THE CITY PLANNER's ground left out: it keeps its buildings off its own roads, and its walking grid counts the lots
			# under them hard ground too: with the grid from the city cache at load, all 4,202 of Shiomi's were taken, 2026-11-21)
			if CityGrade.kind(q.x, q.y) == "" and Terrain.ground_kind(q.x, q.y) == "asphalt":
				on_road[id] = q
				break
	var all := on_lane.keys()
	for id in on_road:
		if not on_lane.has(id):
			all.append(id)
	if not log_them:
		return all
	for pair in [["lane", on_lane], ["road", on_road]]:
		var cells := {}
		for id in pair[1]:
			var q: Vector2 = pair[1][id]
			var k := Vector2i(floori(q.x / 250.0), floori(q.y / 250.0))
			if not cells.has(k):
				cells[k] = [0, q, int(prop_kind[id]), String(lane_of.get(id, ""))]
			cells[k][0] += 1
		LogBatch.out("ROADCLASH %s: %d buildings on one, in %d areas" % [pair[0], (pair[1] as Dictionary).size(), cells.size()])
		for k in cells:
			LogBatch.out("ROADCLASH %s  %d at (%.0f, %.0f) kind %d  %s" % [pair[0], cells[k][0], cells[k][1].x, cells[k][1].y, cells[k][2], cells[k][3]])
	return all


## NO TREE IN THE ROAD (a player 2026-12-23: "spawns trees on the highway"): does a trunk r m thick at (x, z) stand on a paved
## road's asphalt (Terrain's) or on a lane or street (Props.lanes)? Asked as the trees are laid (zone_trees, the towns' own):
## one that does is never made, neither its picture nor its hit. (The main road has its own, wider rule there.)
const WAY_CELL := 16.0
const WAY_N := 2000  # (the map's 32 km in WAY_CELLs)
var _way := {}  # a cell's index -> indices into lanes
var _way_near := PackedByteArray()  # by cell: 1 where any way comes near (zone_trees looks here first: ~110,000 trees)


func on_road(x: float, z: float, r: float) -> bool:
	if _way_near.is_empty():
		_ways()
	var k := way_cell(x, z)
	if _way_near[k] == 0:
		return false
	if Terrain.paved_img != null and Terrain.paved_dist(x, z) < Terrain.paved_hw(x, z) + r:
		return true
	var q := Vector2(x, z)
	for i in _way.get(k, []):
		var ln: Array = lanes[i]
		if q.distance_to(Geometry2D.get_closest_point_to_segment(q, ln[0], ln[1])) < float(ln[2]) * 0.5 + r:
			return true
	return false


func way_cell(x: float, z: float) -> int:
	return clampi(int((z + Terrain.HALF) / WAY_CELL), 0, WAY_N - 1) * WAY_N + clampi(int((x + Terrain.HALF) / WAY_CELL), 0, WAY_N - 1)


## The cells the ways come near, once every lane and street is laid (zone_props' build_b on).
func _ways() -> void:
	_way_near.resize(WAY_N * WAY_N)
	for i in lanes.size():
		_way_mark(lanes[i][0], lanes[i][1], float(lanes[i][2]) * 0.5 + 6.0, i)
	for f in Terrain.zone_data.get("features", []):
		if String(f.get("type", "")) == "road" and bool(f.get("paved", false)):
			var pts := Terrain.road_curve(f)
			for i in pts.size() - 1:
				_way_mark(pts[i], pts[i + 1], Terrain.road_hw(f) + 16.0, -1)  # (and a texel of the paved map)


func _way_mark(a: Vector2, b: Vector2, m: float, lane_i: int) -> void:
	var n := maxi(1, ceili(a.distance_to(b) / 8.0))
	for i in n + 1:
		var q := a.lerp(b, float(i) / n)
		var k0 := way_cell(q.x - m, q.y - m)
		var k1 := way_cell(q.x + m, q.y + m)
		for row in range(k0 / WAY_N, k1 / WAY_N + 1):
			for k in range(row * WAY_N + k0 % WAY_N, row * WAY_N + k1 % WAY_N + 1):
				_way_near[k] = 1
				if lane_i < 0:
					continue
				if not _way.has(k):
					_way[k] = [lane_i]
				elif _way[k][-1] != lane_i:
					_way[k].append(lane_i)


## Lowest ground under a turned footprint (centre and corners), so nothing floats.
func ground_under(x: float, z: float, yaw: float, hw: float, hd: float) -> float:
	var g := Terrain.height(x, z)
	var c := cos(yaw)
	var s := sin(yaw)
	for o in [Vector2(-hw, -hd), Vector2(hw, -hd), Vector2(hw, hd), Vector2(-hw, hd)]:
		g = minf(g, Terrain.height(x + o.x * c + o.y * s, z - o.x * s + o.y * c))
	return g


## A gravel lane from a to b, w wide, laid on the ground (part of one static mesh).
func lane(a: Vector2, b: Vector2, w: float, tint := Color(0.5, 0.47, 0.4), asphalt := false) -> void:  # (tint: a dressed town's asphalt streets darker; asphalt: a proper street, _street)
	# (stopped at the kerb where it crosses the main road or a paved road (Terrain.ground_kind "asphalt"): a town's
	# street grid was laid straight over the highway's lanes, THE SEAWALL's Shiomi, the Developer 2026-11-04)
	var length := a.distance_to(b)
	if length < 0.5:
		return
	var n := maxi(1, ceili(length / 2.0))
	var near := false
	for i in range(0, n + 1, 6):
		var q := a.lerp(b, float(i) / n)
		if absf(q.x - Terrain.road_x(q.y)) < 80.0 or (Terrain.paved_img != null and absf(Terrain.paved_sd(q.x, q.y)) < 80.0):
			near = true
			break
	if not near:
		_lane(a, b, w, tint, asphalt)
		return
	# (each run carried up to one 2 m step onto the asphalt: it meets the road's own surface, a junction, not the kerb)
	var run_a := Vector2.INF
	var last := a
	for i in n + 1:
		var q := a.lerp(b, float(i) / n)
		var on := Terrain.ground_kind(q.x, q.y) == "asphalt"
		if not on and run_a == Vector2.INF:
			run_a = last if i > 0 else q
			if asphalt and i > 0:
				_junctions.append([last, (a - b).normalized(), w])
		elif on and run_a != Vector2.INF:
			if run_a.distance_to(q) > 3.0:
				_lane(run_a, q, w, tint, asphalt)
				if asphalt:
					_junctions.append([q, (b - a).normalized(), w])
			run_a = Vector2.INF
		last = q
	if run_a != Vector2.INF and run_a.distance_to(b) > 3.0:
		_lane(run_a, b, w, tint, asphalt)


func _lane(a: Vector2, b: Vector2, w: float, tint: Color, asphalt := false) -> void:
	if asphalt:
		_street(a, b, w)
		return
	lanes.append([a, b, w])
	var length := a.distance_to(b)
	var n := maxi(1, ceili(length / 12.0))
	var dir := (b - a) / length
	var side := Vector2(-dir.y, dir.x) * w * 0.5
	var col := tint
	for i in n:
		var p0 := a + (b - a) * (float(i) / n)
		var p1 := a + (b - a) * (float(i + 1) / n)
		var q := [p0 - side, p0 + side, p1 + side, p1 - side]
		var v: Array[Vector3] = []
		for e in q:
			var pt: Vector2 = e
			v.append(Vector3(pt.x, Terrain.height(pt.x, pt.y) + 0.12, pt.y))
		# (the vertex alpha runs 0 -> 1 across the lane: the gravel material's wheel ruts and verges)
		var up := (v[1] - v[0]).cross(v[2] - v[0]).y > 0.0
		for k in ([0, 1, 2, 0, 2, 3] if up else [0, 2, 1, 0, 3, 2]):
			_lane_st.set_color(Color(col, 0.0 if k == 0 or k == 3 else 1.0))
			_lane_st.add_vertex(v[k])


func _traffic_lights() -> void:
	if _junctions.is_empty() or not ResourceLoader.exists(TRAFFIC_LIGHT):
		return
	var xfs: Array[Transform3D] = []
	for j in _junctions:
		var at: Vector2 = j[0]
		var d: Vector2 = j[1]
		var right := Vector2(-d.y, d.x)
		var p: Vector2 = at - d * 4.0 - right * (float(j[2]) * 0.5 + 0.8)
		var arm := Vector3(right.x, 0.0, right.y)
		var b := Basis.looking_at(arm, Vector3.UP) * Basis.from_scale(Vector3(-1.0, 1.0, 1.0))  # (the model's arm along its -z; mirrored: its lamps to the street, not the road; its material two-sided)
		xfs.append(Transform3D(b, Vector3(p.x, Terrain.height(p.x, p.y), p.y)))
	var sc: Node = (load(TRAFFIC_LIGHT) as PackedScene).instantiate()
	for n in sc.find_children("*", "MeshInstance3D", true, false):
		var mesh: Mesh = (n as MeshInstance3D).mesh
		var local := (n as Node3D).transform
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = xfs.size()
		for i in xfs.size():
			mm.set_instance_transform(i, xfs[i] * local)
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = 1600.0
		add_child(mi)
	sc.free()
	LogBatch.out("PROPS traffic lights: %d at the main road's junctions" % xfs.size())

## THE ARTERIALS AS STREETS (THE SEAWALL, the Developer 2026-11-08: "can you marry the curved road sections they need texturing and
## still stand out too much"): a paved network road painted by the terrain alone (its ~16 m paved map: soft, flat, unlike the
## streets) laid over with the streets' own mesh and look (city_street.gdshader: tarmac, kerbs, edge and centre lines) along its
## curve, a little above the town's streets so its paint runs through their junctions. Broken where the main road or an
## expressway crosses it (their own paint), a few metres short of their asphalt. Split too at every street that meets it (the
## town's junctions, laid before it): each piece runs junction to junction like a grid street, so its kerb and pavement open at
## the street's mouth and its paint pauses there (it ran on unbroken across them, the Developer 2026-11-11 "roads still mis
## matched here").
func paved_street(pts: PackedVector2Array, w: float, lift: float, gates: Array = []) -> void:
	var runs: Array = []
	var cur := PackedVector2Array()
	var since := 0.0
	var last := pts[0] if pts.size() > 0 else Vector2.ZERO
	for i in range(1, pts.size()):
		var a: Vector2 = pts[i - 1]
		var b: Vector2 = pts[i]
		var n := maxi(1, ceili(a.distance_to(b) / 2.0))
		for k in range(1, n + 1):
			var q := a.lerp(b, float(k) / n)
			var main_on := Terrain.zone_data.has("road_z") and q.y >= float(Terrain.zone_data["road_z"][0]) - 2.0 and q.y <= float(Terrain.zone_data["road_z"][1]) and absf(q.x - Terrain.road_x(q.y)) < 13.0 + w * 0.5
			var exp_on := Terrain.paved_hw(q.x, q.y) > Terrain.ARTERIAL_HW + 0.1 and absf(Terrain.paved_sd(q.x, q.y)) < Terrain.EXPRESSWAY_HW + w * 0.5
			if main_on or exp_on:
				if cur.size() >= 3:
					runs.append(cur)
				cur = PackedVector2Array()
				since = 0.0
			else:
				if cur.is_empty():
					cur.append(q)
				elif since >= 10.0:
					cur.append(q)
					since = 0.0
				since += last.distance_to(q)
			last = q
	if cur.size() >= 2:
		cur.append(last)
		runs.append(cur)
	for run in runs:
		for piece in _split_mouths(run, w):
			if bool(Terrain.zone_data.get("far_roads", false)):
				_country_poly(piece, w, lift, gates)
			else:
				_street_poly(piece, w, lift)


## A country road's asphalt width at q: `w`, widening over its last GATE_TAPER m to each of its gates' own ([the gate's place, its
## width]): it had met a 27 m avenue at 13 m wide (GPT's review 2026-12-13, "two road systems pushed together").
const GATE_TAPER := 130.0


static func gate_width(q: Vector2, w: float, gates: Array) -> float:
	var out := w
	for g in gates:
		out = maxf(out, lerpf(float(g[1]), w, smoothstep(0.0, GATE_TAPER, q.distance_to(g[0]))))
	return out


## A piece of a map's country road ("far_roads", KUNIHARA): _street_poly's, its width its gates' (above), its kerbs and paint up to a
## gate's junction (not paused as at a crossing), and where the ground would stand up through a stretch (one flat quad every 10 m: it
## did, in pale ragged patches: the Developer 2026-12-13, "road looks a little broken in places") that stretch laid on it in finer cells.
const FIT_POKE := 0.14  # m the ground may stand over a plain quad (its lift is 0.2 and up)
const FIT_ROWS := 2
const FIT_COLS := 4


func _country_poly(pts: PackedVector2Array, w: float, lift: float, gates: Array) -> void:
	var n := pts.size()
	var cum := PackedFloat32Array()
	cum.resize(n)
	var at_gate := [0.0, 0.0]
	for g in gates:
		for end in 2:
			if (g[0] as Vector2).distance_to(pts[0] if end == 0 else pts[n - 1]) < 4.0:
				pts[0 if end == 0 else n - 1] = g[0]  # (paved_street starts 2 m in)
				at_gate[end] = float(g[1]) * 0.5 + STREET_WALK + 3.5  # (past the shader's plain square at a piece's end)
	cum[0] = at_gate[0]
	for i in range(1, n):
		cum[i] = cum[i - 1] + pts[i].distance_to(pts[i - 1])
	var length: float = cum[n - 1] + at_gate[1]
	if cum[n - 1] - cum[0] < 6.0:
		return
	var wd := PackedFloat32Array()
	var lv := PackedVector2Array()
	var rv := PackedVector2Array()
	for i in n:
		var t := (pts[mini(i + 1, n - 1)] - pts[maxi(i - 1, 0)]).normalized()
		wd.append(gate_width(pts[i], w, gates))
		var side := Vector2(-t.y, t.x) * (wd[i] * 0.5 + STREET_WALK)
		lv.append(pts[i] - side)
		rv.append(pts[i] + side)
	# which stretches need the finer cells: the ground over the plain quad anywhere on its finer grid
	var hgt := func(q: Vector2) -> float: return Terrain.height(q.x, q.y) + lift
	var fine := PackedByteArray()
	fine.resize(n - 1)
	for i in n - 1:
		var c := [hgt.call(lv[i]), hgt.call(rv[i]), hgt.call(rv[i + 1]), hgt.call(lv[i + 1])]
		for a in FIT_ROWS + 1:
			var u := float(a) / FIT_ROWS
			for b in FIT_COLS + 1:
				var v := float(b) / FIT_COLS
				var plain := lerpf(lerpf(c[0], c[1], v), lerpf(c[3], c[2], v), u)
				if fine[i] == 0 and float(hgt.call(lv[i].lerp(lv[i + 1], u).lerp(rv[i].lerp(rv[i + 1], u), v))) > plain + FIT_POKE:
					fine[i] = 1
	for i in n - 1:
		var rows := FIT_ROWS if fine[i] else 1
		var cols := FIT_COLS if fine[i] else 1
		var grid: Array = []
		for a in rows + 1:
			var u := float(a) / rows
			var l := lv[i].lerp(lv[i + 1], u)
			var r := rv[i].lerp(rv[i + 1], u)
			# (its edge to a plain stretch lies on that one's straight edge: no crack between them)
			var flat := (a == 0 and (i == 0 or not fine[i - 1])) or (a == rows and (i == n - 2 or not fine[i + 1]))
			var row: Array = []
			for b in cols + 1:
				var v := float(b) / cols
				var q := l.lerp(r, v)
				row.append([Vector3(q.x, lerpf(hgt.call(l), hgt.call(r), v) if flat else float(hgt.call(q)), q.y), Vector2(lerpf(cum[i], cum[i + 1], u), v), Vector2(lerpf(wd[i], wd[i + 1], u), length)])
			grid.append(row)
		for a in rows:
			for b in cols:
				var q4 := [grid[a][b], grid[a][b + 1], grid[a + 1][b + 1], grid[a + 1][b]]
				var up := ((q4[1][0] as Vector3) - (q4[0][0] as Vector3)).cross((q4[2][0] as Vector3) - (q4[0][0] as Vector3)).y > 0.0
				for k in ([0, 1, 2, 0, 2, 3] if up else [0, 2, 1, 0, 3, 2]):
					_road_st.set_uv(q4[k][1])
					_road_st.set_uv2(q4[k][2])
					_road_st.set_normal(Vector3.UP)
					_road_st.add_vertex(q4[k][0])
		lanes.append([pts[i], pts[i + 1], w])
		country_cells += rows * cols
	_road_n += 1


## The polyline pts (a street w wide) cut at every mouth beside it (within its pavement across it); no piece under 12 m.
func _split_mouths(pts: PackedVector2Array, w: float) -> Array:
	if _mouth_n != street_mouths.size() + _junctions.size():
		_mouth_n = street_mouths.size() + _junctions.size()
		_mouth_b.clear()
		var all: Array = street_mouths.duplicate()
		for j in _junctions:
			all.append(j[0])
		for m in all:
			var mp: Vector2 = m
			var key := Vector2i(floori(mp.x / 64.0), floori(mp.y / 64.0))
			if not _mouth_b.has(key):
				_mouth_b[key] = []
			(_mouth_b[key] as Array).append(mp)
	if _mouth_b.is_empty() or pts.size() < 2:
		return [pts]
	var total := 0.0
	for i in range(1, pts.size()):
		total += pts[i].distance_to(pts[i - 1])
	var reach := w * 0.5 + STREET_WALK
	var out: Array = []
	var cur := PackedVector2Array([pts[0]])
	var at := 0.0  # (along the whole line)
	var last_cut := 0.0
	for i in range(1, pts.size()):
		var a := pts[i - 1]
		var b := pts[i]
		var ln := a.distance_to(b)
		if ln < 0.01:
			continue
		var d := (b - a) / ln
		var hits: Array = []
		var k0 := Vector2i(floori((minf(a.x, b.x) - reach) / 64.0), floori((minf(a.y, b.y) - reach) / 64.0))
		var k1 := Vector2i(floori((maxf(a.x, b.x) + reach) / 64.0), floori((maxf(a.y, b.y) + reach) / 64.0))
		for kz in range(k0.y, k1.y + 1):
			for kx in range(k0.x, k1.x + 1):
				var bk := Vector2i(kx, kz)
				if not _mouth_b.has(bk):
					continue
				for m in (_mouth_b[bk] as Array):
					var o: Vector2 = (m as Vector2) - a
					var t := o.dot(d)
					if t >= 0.0 and t < ln and absf(o.cross(d)) < reach:
						hits.append(t)
		hits.sort()
		for th in hits:
			var ta: float = at + float(th)
			if ta - last_cut >= 12.0 and total - ta >= 12.0:
				var q: Vector2 = a + d * float(th)
				cur.append(q)
				out.append(cur)
				cur = PackedVector2Array([q])
				last_cut = ta
		cur.append(b)
		at += ln
	if cur.size() >= 2:
		out.append(cur)
	return out


## A CURVED asphalt street along the polyline pts (world xz), w wide (THE SEAWALL's ring road round Shiomi, the Developer
## 2026-11-04 "build curved roads yourself"): one continuous piece (its paint runs on round the bends; the ends fade as a
## straight street's), its corners mitred (each point's side across the mean of the two segments' directions). Stopped
## at the kerb where it crosses the main road or a paved one (as lane): a traffic light at each crossing.
func street_path(pts: PackedVector2Array, w: float) -> void:
	if pts.size() < 2:
		return
	# (the line sampled every ~2 m to find the asphalt; each run off it kept at ~10 m points, its ends exact)
	var runs: Array = []
	var cur := PackedVector2Array()
	var last := pts[0]
	var since := 0.0
	for i in range(1, pts.size()):
		var a: Vector2 = pts[i - 1]
		var b: Vector2 = pts[i]
		var n := maxi(1, ceili(a.distance_to(b) / 2.0))
		for k in range(1, n + 1):
			var q := a.lerp(b, float(k) / n)
			var on := Terrain.ground_kind(q.x, q.y) == "asphalt"
			if on:
				if cur.size() >= 1:
					cur.append(q)  # (one step onto the road's surface: it meets it, not its kerb)
					if cur.size() >= 3:
						runs.append(cur)
						_junctions.append([q, (q - last).normalized(), w])
				cur = PackedVector2Array()
				since = 0.0
			else:
				if cur.is_empty():
					cur.append(last)
					if Terrain.ground_kind(last.x, last.y) == "asphalt":
						_junctions.append([last, (last - q).normalized(), w])
					since = 0.0
				since += last.distance_to(q)
				if since >= 10.0 or (k == n and i == pts.size() - 1):
					cur.append(q)
					since = 0.0
			last = q
	if cur.size() >= 2:
		runs.append(cur)
	for run in runs:
		for piece in _split_mouths(run, w):
			_street_poly(piece, w)


func _street_poly(pts: PackedVector2Array, w: float, lift := 0.15) -> void:
	var n := pts.size()
	var cum := PackedFloat32Array()
	cum.resize(n)
	for i in range(1, n):
		cum[i] = cum[i - 1] + pts[i].distance_to(pts[i - 1])
	var length := cum[n - 1]
	if length < 6.0:
		return
	var lv := PackedVector3Array()
	var rv := PackedVector3Array()
	for i in n:
		var t := (pts[mini(i + 1, n - 1)] - pts[maxi(i - 1, 0)]).normalized()
		var side := Vector2(-t.y, t.x) * (w * 0.5 + STREET_WALK)
		var l := pts[i] - side
		var r := pts[i] + side
		lv.append(Vector3(l.x, Terrain.height(l.x, l.y) + lift, l.y))
		rv.append(Vector3(r.x, Terrain.height(r.x, r.y) + lift, r.y))
	for i in n - 1:
		var v := [lv[i], rv[i], rv[i + 1], lv[i + 1]]
		var uv := [Vector2(cum[i], 0.0), Vector2(cum[i], 1.0), Vector2(cum[i + 1], 1.0), Vector2(cum[i + 1], 0.0)]
		var up := ((v[1] as Vector3) - (v[0] as Vector3)).cross((v[2] as Vector3) - (v[0] as Vector3)).y > 0.0
		for k in ([0, 1, 2, 0, 2, 3] if up else [0, 2, 1, 0, 3, 2]):
			_road_st.set_uv(uv[k])
			_road_st.set_uv2(Vector2(w, length))
			_road_st.set_normal(Vector3.UP)
			_road_st.add_vertex(v[k])
		lanes.append([pts[i], pts[i + 1], w])
	_road_n += 1

## An asphalt street from a to b, w wide (THE SEAWALL's Shiomi, the Developer 2026-11-04: "it looks like its all those
## gravel paths, it needs roads"): its own mesh and material (shaders/city_street.gdshader: tarmac, kerbs, white edge
## lines, a dashed centre line, the paint stopping short of each end: a town's grid splits its streets at every
## crossing, so the ends are the junctions). UV: x metres along, y 0..1 across; UV2: its width, its length.
func _street(a: Vector2, b: Vector2, w: float) -> void:
	lanes.append([a, b, w])
	var length := a.distance_to(b)
	var n := maxi(1, ceili(length / 12.0))
	var dir := (b - a) / length
	var side := Vector2(-dir.y, dir.x) * (w * 0.5 + STREET_WALK)
	for i in n:
		var s0 := length * float(i) / n
		var s1 := length * float(i + 1) / n
		var p0 := a + dir * s0
		var p1 := a + dir * s1
		var q := [p0 - side, p0 + side, p1 + side, p1 - side]
		var uv := [Vector2(s0, 0.0), Vector2(s0, 1.0), Vector2(s1, 1.0), Vector2(s1, 0.0)]
		var v: Array[Vector3] = []
		for e in q:
			var pt: Vector2 = e
			v.append(Vector3(pt.x, Terrain.height(pt.x, pt.y) + 0.15, pt.y))
		var up := (v[1] - v[0]).cross(v[2] - v[0]).y > 0.0
		for k in ([0, 1, 2, 0, 2, 3] if up else [0, 2, 1, 0, 3, 2]):
			_road_st.set_uv(uv[k])
			_road_st.set_uv2(Vector2(w, length))
			_road_st.set_normal(Vector3.UP)
			_road_st.add_vertex(v[k])
	_road_n += 1


## A building gone as if it was never built, no wreck (THE SEAWALL's shelters take the place of a house). Every machine, as the map's set up.
func remove_building(id: int) -> void:
	broken[id] = 1
	_bld_xf(id, _hidden)  # (the close-up twin too: it stood on, drawn out to NEAR_DETAIL)
	if _prop_far_mm[id] >= 0:
		(_mms[_prop_far_mm[id]] as MultiMesh).set_instance_transform(_prop_far_inst[id], _hidden)
