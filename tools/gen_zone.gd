extends SceneTree
## Bakes a map zone from data/zones/<id>.json: the heightmap (float32 N*N, row = z) and the zone
## map (RGBA8 N*N: R flat = detail damping, G farmland, B water, A forest), both zstd-compressed
## (Terrain.set_zone loads them). The JSON is the design: the road, the main valley and its
## river, side valleys with their streams, the southern basin and the airfield's flat, villages.
## Usage: godot --headless --path . -s tools/gen_zone.gd -- --zone=kitayama

const N := 1025
const SIZE := 32000.0
const HALF := 16000.0
const CELL := SIZE / (N - 1)

var z_data := {}
var road := []
var n_low := FastNoiseLite.new()
var n_ridge := FastNoiseLite.new()
var n_mid := FastNoiseLite.new()
var n_knoll := FastNoiseLite.new()
var n_farm := FastNoiseLite.new()
var n_wood := FastNoiseLite.new()
var n_forest := FastNoiseLite.new()
var n_edge := FastNoiseLite.new()
var n_spur := FastNoiseLite.new()
var tribs: Array = []  # [points: PackedVector2Array, half width, rise, bbox Rect2, cumulative lengths]


func _init() -> void:
	var id := "kitayama"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--zone="):
			id = a.substr(7)
	z_data = JSON.parse_string(FileAccess.get_file_as_string("res://data/zones/%s.json" % id))
	if z_data.has("features"):
		_build(id)  # a zone made of archetypes (scripts/zone_builder.gd); kitayama keeps the path below
		quit()
		return
	road = z_data["road"]
	var seed := int(z_data.get("seed", 1))
	_noise(n_low, seed + 1, 1.0 / 7000.0, 3, FastNoiseLite.FRACTAL_FBM)
	_noise(n_ridge, seed + 2, 1.0 / 3400.0, 4, FastNoiseLite.FRACTAL_RIDGED)
	_noise(n_mid, seed + 3, 1.0 / 900.0, 3, FastNoiseLite.FRACTAL_FBM)
	_noise(n_knoll, seed + 4, 1.0 / 1300.0, 2, FastNoiseLite.FRACTAL_FBM)
	_noise(n_farm, seed + 5, 1.0 / 1500.0, 2, FastNoiseLite.FRACTAL_FBM)
	_noise(n_wood, seed + 6, 1.0 / 650.0, 2, FastNoiseLite.FRACTAL_FBM)
	_noise(n_forest, seed + 7, 1.0 / 1800.0, 3, FastNoiseLite.FRACTAL_FBM)
	_noise(n_edge, seed + 8, 1.0 / 90.0, 1, FastNoiseLite.FRACTAL_NONE)
	_noise(n_spur, seed + 9, 1.0 / 2300.0, 2, FastNoiseLite.FRACTAL_FBM)
	n_ridge.domain_warp_enabled = true
	n_ridge.domain_warp_amplitude = 700.0
	n_ridge.domain_warp_frequency = 1.0 / 4000.0
	for t in z_data["tributaries"]:
		var pts := PackedVector2Array()
		for p in t["pts"]:
			pts.append(Vector2(float(p[0]), float(p[1])))
		var w := float(t["w"])
		var bb := Rect2(pts[0], Vector2.ZERO)
		var cum := PackedFloat32Array([0.0])
		for i in range(1, pts.size()):
			bb = bb.expand(pts[i])
			cum.append(cum[i - 1] + pts[i].distance_to(pts[i - 1]))
		tribs.append([pts, w, float(t["rise"]), bb.grow(w + 2600.0), cum])

	var t0 := Time.get_ticks_msec()
	var hts := PackedFloat32Array()
	hts.resize(N * N)
	var water := PackedByteArray()
	water.resize(N * N)
	var floorness := PackedFloat32Array()  # 1 on a valley floor, 0 up on the slopes
	floorness.resize(N * N)
	var v: Dictionary = z_data["valley"]
	var riv: Dictionary = z_data["river"]
	var basin: Dictionary = z_data["basin"]
	var base: Dictionary = z_data["base"]
	var bflat: Array = base["flat"]
	var bh := float(base["height"])
	for j in N:
		var z := -HALF + SIZE * j / (N - 1)
		var rx := road_x(z)
		var floor_h := lerpf(float(v["floor_south"]), float(v["floor_north"]), (HALF - z) / SIZE)
		var vc := rx + float(v["offset"])
		var vw := float(v["width"]) + float(v["width_swing"]) * sin(z / 5300.0 + 2.0)
		var xr := rx + float(riv["offset"]) + float(riv["swing"]) * sin(z / float(riv["period"]) + 1.0)
		var road_h := floor_h + 1.5
		for i in N:
			var x := -HALF + SIZE * i / (N - 1)
			var m := mountains(x, z)
			var knoll := n_knoll.get_noise_2d(x, z) * 5.0
			var spur := n_spur.get_noise_2d(x, z) * 520.0  # spurs run out into the floor, bays cut back
			# The main valley (and the southern basin), as a distance outside the floor.
			var d := absf(x - vc) - vw
			d = minf(d, Vector2(x - float(basin["x"]), z - float(basin["z"])).length() - float(basin["r"])) + spur
			var h := floor_h + knoll + ramp(d) * m
			var fl := 1.0 - smoothstep(-300.0, 100.0, d)
			# Side valleys: each a floor rising up the valley, cut into the same mountains.
			var stream := INF
			var stream_floor := 0.0
			for t in tribs:
				if not (t[3] as Rect2).has_point(Vector2(x, z)):
					continue
				var q := _polyline(t[0], t[4], Vector2(x, z))  # [distance, metres along]
				var total: float = t[4][t[4].size() - 1]
				var tf := floor_h + float(t[2]) * pow(clampf(q[1] / total, 0.0, 1.0), 1.4)
				var dt: float = q[0] - float(t[1]) * 0.5 + spur * 0.6
				h = smin(h, tf + knoll * 0.6 + ramp(dt) * m, 60.0)
				fl = maxf(fl, 1.0 - smoothstep(-200.0, 60.0, dt))
				if q[0] < stream:
					stream = q[0]
					stream_floor = tf
			# Streams down the side valleys: a shallow bed, water in its core.
			if stream < 60.0:
				var bed := stream_floor + knoll * 0.6 - 4.0 * (1.0 - smoothstep(8.0, 40.0, stream))
				h = minf(h, lerpf(h, bed, 1.0 - smoothstep(20.0, 60.0, stream)))
			# The river: banks levelled to the floor, a bed cut in the middle.
			var dxr := absf(x - xr)
			var hw := float(riv["half_width"])
			if dxr < 160.0:
				h = lerpf(h, floor_h - 1.0, 1.0 - smoothstep(50.0, 160.0, dxr))
				h -= float(riv["depth"]) * (1.0 - smoothstep(hw * 0.5, hw * 2.6, dxr))
			# The airfield: one level, with a soft margin.
			var out := _rect_out(x, z, bflat)
			if out < 320.0:
				h = lerpf(h, bh, 1.0 - smoothstep(0.0, 320.0, out))
			# The national road: on a low embankment along the floor.
			var rd := 1.0 - smoothstep(16.0, 90.0, absf(x - rx))
			h = lerpf(h, road_h, rd)
			var k := j * N + i
			hts[k] = h
			floorness[k] = fl
			var wv := 0.0
			if dxr < hw + 6.0:
				wv = 1.0 - smoothstep(hw - 6.0, hw + 6.0, dxr + n_edge.get_noise_2d(x, z) * 5.0)
			if stream < 22.0 and absf(x - rx) > 30.0:
				wv = maxf(wv, 1.0 - smoothstep(9.0, 20.0, stream + n_edge.get_noise_2d(x, z) * 4.0))
			water[k] = int(clampf(wv, 0.0, 1.0) * 255.0)
		if j % 128 == 0:
			print("heights row %d / %d" % [j, N])

	# The zone map, from the finished heights.
	var map := PackedByteArray()
	map.resize(N * N * 4)
	var villages: Array = z_data["villages"]
	for j in N:
		var z := -HALF + SIZE * j / (N - 1)
		var rx := road_x(z)
		var xr := rx + float(riv["offset"]) + float(riv["swing"]) * sin(z / float(riv["period"]) + 1.0)
		for i in N:
			var x := -HALF + SIZE * i / (N - 1)
			var k := j * N + i
			var h := hts[k]
			var gx := (hts[j * N + mini(i + 1, N - 1)] - hts[j * N + maxi(i - 1, 0)]) / (2.0 * CELL)
			var gz := (hts[mini(j + 1, N - 1) * N + i] - hts[maxi(j - 1, 0) * N + i]) / (2.0 * CELL)
			var slope := Vector2(gx, gz).length()
			var wv := water[k] / 255.0
			var dxr := absf(x - xr)
			var vil := 0.0  # 1 in a village's core
			var vil_edge := INF
			for vg in villages:
				var dv := Vector2(x - float(vg["x"]), z - float(vg["z"])).length() - float(vg["r"])
				vil = maxf(vil, 1.0 - smoothstep(-40.0, 60.0, dv))
				vil_edge = minf(vil_edge, dv)
			var base_out := _rect_out(x, z, bflat)
			var on_base := 1.0 - smoothstep(0.0, 120.0, base_out)
			var fl := floorness[k]
			# Woodlots and shrine groves on the floor; forest everywhere up the slopes.
			var wood := smoothstep(0.42, 0.55, n_wood.get_noise_2d(x, z) + 0.15 * n_forest.get_noise_2d(x, z))
			var hill := smoothstep(0.35, 0.8, 1.0 - fl) * maxf(smoothstep(0.02, 0.06, slope), 0.5)
			var forest := maxf(wood * fl, hill * smoothstep(-0.45, -0.2, n_forest.get_noise_2d(x, z)))
			forest *= 1.0 - smoothstep(780.0, 900.0, h)  # bare tops on the high ridges
			forest *= (1.0 - wv) * (1.0 - on_base) * (1.0 - vil) * smoothstep(22.0, 60.0, absf(x - rx))
			forest *= smoothstep(30.0, 70.0, dxr)
			# Farmland: the flat valley floors, around the villages, not in the river or the woods.
			var farm := fl * (1.0 - smoothstep(0.045, 0.08, slope)) * smoothstep(-0.25, -0.05, n_farm.get_noise_2d(x, z))
			farm *= (1.0 - wv) * smoothstep(55.0, 90.0, dxr) * (1.0 - on_base)
			farm *= smoothstep(-90.0, -30.0, vil_edge)  # gardens, not paddies, inside a village
			farm *= 1.0 - smoothstep(0.3, 0.6, forest)
			if forest > 0.5:
				farm = 0.0
			var flat := maxf(farm, maxf(vil, on_base))
			flat = maxf(flat, 1.0 - smoothstep(60.0, 140.0, dxr))  # the river's banks
			flat = maxf(flat, wv)
			var o := k * 4
			map[o] = int(clampf(flat, 0.0, 1.0) * 255.0)
			map[o + 1] = int(clampf(farm, 0.0, 1.0) * 255.0)
			map[o + 2] = water[k]
			map[o + 3] = int(clampf(forest, 0.0, 1.0) * 255.0)
		if j % 128 == 0:
			print("map row %d / %d" % [j, N])
	_save(String(z_data["heights"]), hts.to_byte_array())
	_save(String(z_data["map"]), map)
	var lo := INF
	var hi := -INF
	for h in hts:
		lo = minf(lo, h)
		hi = maxf(hi, h)
	print("zone %s baked in %d ms: heights %.0f to %.0f m" % [id, Time.get_ticks_msec() - t0, lo, hi])
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--preview="):
			_preview(a.substr(10), hts, map)
	quit()


## The zone builder (scripts/zone_builder.gd): heights, map and the exported points.
func _build(id: String) -> void:
	var t0 := Time.get_ticks_msec()
	var b = load("res://scripts/zone_builder.gd").new(z_data, id)
	var out: Array = b.build()
	var hts: PackedFloat32Array = out[0]
	_save(String(z_data["heights"]), hts.to_byte_array())
	_save(String(z_data["map"]), out[1])
	if z_data.has("beach_paint") and (b.beach as PackedByteArray).size() == N * N * 4:
		_save(String(z_data["beach_paint"]), b.beach)  # (THE BEACH PAINT: zone_builder _beach_paint)
	var pf := FileAccess.open("res://data/zones/%s_points.json" % id, FileAccess.WRITE)
	pf.store_string(JSON.stringify({"_doc": "Baked by tools/gen_zone.gd from %s.json (zone builder): the places its features export. Terrain.set_zone merges these under the JSON's own waypoints." % id, "waypoints": b.points}, " ", true))
	pf.close()
	var lo := INF
	var hi := -INF
	for h in hts:
		lo = minf(lo, h)
		hi = maxf(hi, h)
	print("zone %s baked in %d ms: heights %.0f to %.0f m, %d exported points, %d warnings" % [id, Time.get_ticks_msec() - t0, lo, hi, b.points.size(), b.warnings.size()])
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--preview="):
			var wps: Dictionary = (b.points as Dictionary).duplicate()
			wps.merge(z_data.get("waypoints", {}), true)
			z_data["waypoints"] = wps
			_preview(a.substr(10), hts, out[1])


## A top-down check picture (north up): hillshade, tinted by the zone map; villages and
## waypoints marked.
func _preview(path: String, hts: PackedFloat32Array, map: PackedByteArray) -> void:
	var img := Image.create(N, N, false, Image.FORMAT_RGB8)
	for j in N:
		for i in N:
			var k := j * N + i
			var gx := hts[j * N + mini(i + 1, N - 1)] - hts[j * N + maxi(i - 1, 0)]
			var gz := hts[mini(j + 1, N - 1) * N + i] - hts[maxi(j - 1, 0) * N + i]
			var n := Vector3(-gx, 2.0 * CELL, -gz).normalized()
			var lit := clampf(n.dot(Vector3(-0.5, 0.7, -0.5).normalized()), 0.0, 1.0)
			var c := Color(0.55, 0.5, 0.42).lerp(Color(0.85, 0.82, 0.78), clampf((hts[k] - 50.0) / 900.0, 0.0, 1.0))
			c = c.lerp(Color(0.62, 0.7, 0.35), map[k * 4 + 1] / 255.0)
			c = c.lerp(Color(0.12, 0.3, 0.12), map[k * 4 + 3] / 255.0 * 0.8)
			if z_data.has("sea"):
				var sl := float(z_data["sea"].get("level", 0.0))
				if hts[k] > sl and hts[k] < sl + 5.0 and map[k * 4 + 1] == 0:
					c = Color(0.82, 0.76, 0.58)  # sand
				c = c.lerp(Color(0.15, 0.3, 0.6).darkened(clampf((sl - hts[k]) / 60.0, 0.0, 0.6)), map[k * 4 + 2] / 255.0)
			else:
				c = c.lerp(Color(0.15, 0.3, 0.6), map[k * 4 + 2] / 255.0)
			img.set_pixel(i, j, c * (0.35 + 0.8 * lit))
	var marks: Array = []
	for vg in z_data.get("villages", []):
		marks.append([float(vg["x"]), float(vg["z"]), Color(1, 0.2, 0.2)])
	const ROLE_COL := {"start": Color(0.2, 1, 0.2), "laser": Color(1, 0, 1), "landing": Color(1, 0.4, 0), "front": Color(0, 1, 1),
		"extract": Color(1, 1, 1), "resupply": Color(0.3, 0.6, 1), "safe_line": Color(0.6, 0.6, 0.6)}
	for w in z_data.get("waypoints", {}):
		var wp: Dictionary = z_data["waypoints"][w]
		marks.append([float(wp["x"]), float(wp["z"]), ROLE_COL.get(String(wp.get("role", "")), Color(1, 1, 0))])
	for m in marks:
		var ci := int((float(m[0]) + HALF) / CELL)
		var cj := int((float(m[1]) + HALF) / CELL)
		for d in range(-4, 5):
			for e in [-1, 0, 1]:
				img.set_pixel(clampi(ci + d, 0, N - 1), clampi(cj + e, 0, N - 1), m[2])
				img.set_pixel(clampi(ci + e, 0, N - 1), clampi(cj + d, 0, N - 1), m[2])
	img.save_png(path)
	print("preview: %s" % path)


func _noise(n: FastNoiseLite, s: int, f: float, oct: int, type: int) -> void:
	n.seed = s
	n.frequency = f
	n.fractal_octaves = oct
	n.fractal_type = type


func road_x(z: float) -> float:
	return float(road[0]) * sin(z / float(road[1])) + float(road[2]) * sin(z / float(road[3]) + float(road[4])) + float(road[5])


## Height of the mountains above a valley floor at full ramp: broad massifs, sharp ridgelines,
## rougher hills, and a higher rim round the map's edge.
func mountains(x: float, z: float) -> float:
	var broad := 0.5 + 0.5 * n_low.get_noise_2d(x, z)
	var ridge := clampf(0.5 + 0.5 * n_ridge.get_noise_2d(x, z), 0.0, 1.0)  # (domain-warped: ridgelines bend and branch)
	var m := 140.0 + 210.0 * broad + 420.0 * ridge * ridge * ridge + 30.0 * n_mid.get_noise_2d(x, z)
	m += 180.0 * smoothstep(12500.0, 15800.0, maxf(absf(x), absf(z)))
	return m


## 0 on the floor, 1 well up the mountainside (d = metres outside the floor).
func ramp(d: float) -> float:
	var t := smoothstep(-150.0, 2600.0, d)
	return t * t * (1.6 - 0.6 * t)


func smin(a: float, b: float, k: float) -> float:
	var h := clampf(0.5 + 0.5 * (b - a) / k, 0.0, 1.0)
	return lerpf(b, a, h) - k * h * (1.0 - h)


## Distance from p to a polyline, and how far along it the nearest point is.
func _polyline(pts: PackedVector2Array, cum: PackedFloat32Array, p: Vector2) -> Array:
	var best := INF
	var along := 0.0
	for i in pts.size() - 1:
		var a := pts[i]
		var ab := pts[i + 1] - a
		var t := clampf((p - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
		var d := p.distance_to(a + ab * t)
		if d < best:
			best = d
			along = cum[i] + t * ab.length()
	return [best, along]


## Metres outside an axis-aligned rect [x0, z0, x1, z1] (0 inside).
func _rect_out(x: float, z: float, r: Array) -> float:
	var dx := maxf(maxf(float(r[0]) - x, x - float(r[2])), 0.0)
	var dz := maxf(maxf(float(r[1]) - z, z - float(r[3])), 0.0)
	return Vector2(dx, dz).length()


func _save(path: String, bytes: PackedByteArray) -> void:
	var f := FileAccess.open_compressed(path, FileAccess.WRITE, FileAccess.COMPRESSION_ZSTD)
	f.store_buffer(bytes)
	f.close()
	print("wrote %s (%d bytes raw)" % [path, bytes.size()])
