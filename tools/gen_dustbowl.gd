extends SceneTree
## THE DUSTBOWL ZONE (the Developer 2026-11-14: "BETA territory but not directly near hives ... areas partially stripped
## down but not totally reduced to bedrock yet ... purely as its own map, all dusty desserty ... increase the
## verticality of the map, our maps so far are all a little flat"). Bakes data/zones/dustbowl_h.bin / dustbowl_map.bin /
## dustbowl_points.json from the "dustbowl" block of data/zones/dustbowl.json. Terrain version 1 (no relief overlay).
## Deterministic from the JSON and its seed.
##
##   godot --headless --path . -s tools/gen_dustbowl.gd -- [--preview=C:/path/top.png] [--stats]
##
## North is -z. The ground, in order (every height in metres; the relief is ~3x the older maps', see --stats):
##   the floor      a dusty plain at "floor" m, rolled by eroded badland hills (two octaves, ~90 m) and fine gullies
##   the massif     the north: a mountain range of ridged peaks to ~1,400 m, smoothed (no lone spikes), valleys between to fly
##   the mesas      the east: a high plateau (~380-520 m) broken into mesas by cliffs, its faces stepped in strata;
##                  loose buttes standing out in the basin
##   the scraped    the west: long ridges to ~600 m; in patches the BETA have planed their flanks into benches (the
##   ridges         start of the stripping: the hills not yet gone, their sides cut into steps)
##   the canyon     a dry river canyon from the massif round the city to the south-west edge, cut 80-200 m into the
##                  mesas, its walls steep
##   the basin      the dead city's ground: flattened round "city", the floor dunes drifting in round its edge
##   the rim        mountains along the map's edges (lower in the south, where the flight comes in), the horizon
## The zone map: R flat (detail bumps off) on the canyon floor, the city and the mesa tops; G, B, A zero (no fields,
## no water, no forest).

const N := 1025
const SIZE := 32000.0
const HALF := 16000.0
const CELL := SIZE / (N - 1)

var db: Dictionary
var floor_h := 160.0
var city := Vector2.ZERO
var city_r := 2600.0
var canyon: PackedVector2Array
var canyon_d := PackedFloat32Array()  # (cumulative length along the canyon's path, per point)
var buttes: Array = []


func _init() -> void:
	var t0 := Time.get_ticks_msec()
	var preview := ""
	var stats := false
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--preview="):
			preview = a.substr(10)
		elif a == "--stats":
			stats = true
	var zd: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/zones/dustbowl.json"))
	db = zd["dustbowl"]
	floor_h = float(db.get("floor", 160.0))
	city = Vector2(float(db["city"][0]), float(db["city"][1]))
	city_r = float(db.get("city_r", 2600.0))
	var seed0 := int(zd.get("seed", 1))
	var rng := RandomNumberGenerator.new()
	rng.seed = seed0
	_canyon_path(db["canyon"], rng)
	for b in db.get("buttes", []):
		buttes.append({"c": Vector2(float(b[0]), float(b[1])), "r": float(b[2]), "h": float(b[3])})

	var n_hill := _noise(seed0, FastNoiseLite.TYPE_PERLIN, 1.0 / 2200.0, 3)
	var n_gully := _noise(seed0 + 1, FastNoiseLite.TYPE_PERLIN, 1.0 / 380.0, 2)
	n_gully.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	var n_mtn := _noise(seed0 + 2, FastNoiseLite.TYPE_PERLIN, 1.0 / 6000.0, 5)
	n_mtn.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	var n_warp := _noise(seed0 + 3, FastNoiseLite.TYPE_PERLIN, 1.0 / 5000.0, 2)
	var n_mesa := _noise(seed0 + 4, FastNoiseLite.TYPE_PERLIN, 1.0 / 2600.0, 3)
	var n_plat := _noise(seed0 + 5, FastNoiseLite.TYPE_PERLIN, 1.0 / 9000.0, 2)
	var n_ridge := _noise(seed0 + 6, FastNoiseLite.TYPE_PERLIN, 1.0 / 3400.0, 4)
	n_ridge.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	var n_scrape := _noise(seed0 + 7, FastNoiseLite.TYPE_PERLIN, 1.0 / 2400.0, 2)
	var n_mask := _noise(seed0 + 8, FastNoiseLite.TYPE_PERLIN, 1.0 / 7000.0, 2)
	var n_dune := _noise(seed0 + 9, FastNoiseLite.TYPE_PERLIN, 1.0 / 900.0, 1)
	var n_crag := _noise(seed0 + 10, FastNoiseLite.TYPE_PERLIN, 1.0 / 1800.0, 4)
	n_crag.fractal_type = FastNoiseLite.FRACTAL_RIDGED

	var hts := PackedFloat32Array()
	hts.resize(N * N)
	var mw := PackedFloat32Array()  # (per cell: how much it's the massif or the rim: the smoothing pass's weight)
	mw.resize(N * N)
	var map := PackedByteArray()
	map.resize(N * N * 4)
	map.fill(0)
	for j in N:
		var z := -HALF + j * CELL
		for i in N:
			var x := -HALF + i * CELL
			var wx := x + 1400.0 * n_warp.get_noise_2d(x, z)
			var wz := z + 1400.0 * n_warp.get_noise_2d(x + 9100.0, z - 4300.0)
			var msk := n_mask.get_noise_2d(x, z) * 0.5 + 0.5  # (0..1: where each region's border wanders)
			# The floor: badland hills and gullies.
			var h := floor_h + 150.0 * maxf(n_hill.get_noise_2d(wx, wz), -0.3) + 22.0 * (n_gully.get_noise_2d(x, z) * 0.5 + 0.5)
			# The massif (north): ridged peaks.
			var north := _ss(-1500.0 - 2500.0 * msk, -7500.0, z)
			var r := n_mtn.get_noise_2d(wx, wz) * 0.5 + 0.5
			var crag := n_crag.get_noise_2d(wx * 1.0, wz * 1.0) * 0.5 + 0.5
			h += north * (pow(r, 2.4) * 1250.0 + pow(crag, 2.0) * 140.0 * smoothstep(0.25, 0.6, r) + 60.0)  # (ridges and some crag at the summits: a skyline, not a rounded rise; crag 320 -> 140 m, the Developer 2026-11-15: "looks all spiky as it goes up the mountains")
			# The scraped ridges (west): long ridges, planed into benches in patches.
			var west := _ss(-2500.0 - 2000.0 * msk, -8000.0, x) * (1.0 - north * 0.7)
			var rr := n_ridge.get_noise_2d(wx, wz) * 0.5 + 0.5
			var ridge := pow(rr, 2.0) * 620.0 * west + pow(rr, 2.5) * 170.0 * (1.0 - west) * (1.0 - north)  # (and lower ridges across the middle: no flat floor)
			var sc := _ss(0.5, 0.62, n_scrape.get_noise_2d(x, z) * 0.5 + 0.5) * west
			if sc > 0.0:
				var step := 18.0
				var benched: float = floorf(ridge / step) * step + step * pow(fmod(ridge, step) / step, 6.0)
				ridge = lerpf(ridge, benched, sc)
			h += ridge
			# The mesas (east): a plateau broken by cliffs, strata steps on the faces.
			var east := _ss(2500.0 + 2000.0 * msk, 7500.0, x) * (1.0 - north * 0.8)
			if east > 0.0:
				var plat := 300.0 + 170.0 * (n_plat.get_noise_2d(x, z) * 0.5 + 0.5)
				var m := n_mesa.get_noise_2d(wx * 1.3, wz * 1.3) * 0.5 + 0.5
				var top := _ss(0.47, 0.52, m)
				var mh := plat * top
				mh = floorf(mh / 40.0) * 40.0 + 40.0 * pow(fmod(mh, 40.0) / 40.0, 4.0)  # (the strata: 40 m courses)
				h += mh * east
				if top > 0.98 and east > 0.6:
					map[(j * N + i) * 4] = 255
			# Buttes in the basin: flat tops, steep sides, a talus skirt.
			for b in buttes:
				var d := Vector2(x, z).distance_to(b["c"]) + 90.0 * n_hill.get_noise_2d(x * 3.0, z * 3.0)
				var br: float = b["r"]
				var bt := 1.0 - _ss(br * 0.92, br, d)
				var talus := 1.0 - _ss(br, br * 1.7, d)
				h = maxf(h, floor_h + float(b["h"]) * maxf(bt, talus * 0.28))
			# The rim: mountains along the edges (lower in the south, where the flight comes in).
			var edge := minf(minf(x + HALF, HALF - x), z + HALF)  # (west, east and north; the south has its own, lower)
			var rim := 1.0 - _ss(600.0, 3200.0, edge)
			var south := 1.0 - _ss(600.0, 2200.0, HALF - z)
			h += rim * (pow(r, 1.4) * 380.0 + 120.0) + south * (pow(r, 1.4) * 180.0 + 40.0)
			mw[j * N + i] = maxf(north, maxf(rim, south)) * (1.0 - _ss(city_r, city_r + 900.0, Vector2(x, z).distance_to(city)))
			if h > 1300.0:
				h = 1300.0 + (h - 1300.0) * 0.35  # (the peaks eased off: the ops ceiling's world stays flyable)
			# The basin: the dead city's ground, dunes drifting round its edge.
			var cd := Vector2(x, z).distance_to(city)
			var flat_k := 1.0 - _ss(city_r, city_r + 900.0, cd)
			h = lerpf(h, floor_h + 6.0 * n_hill.get_noise_2d(x * 4.0, z * 4.0), flat_k)
			if cd < city_r:
				map[(j * N + i) * 4] = 255
			var dune_band := _ss(city_r * 0.9, city_r * 1.2, cd) * (1.0 - _ss(city_r * 1.6, city_r * 2.4, cd))
			if dune_band > 0.0:
				var dv := n_dune.get_noise_2d(x, z)
				var crest := pow(0.5 + 0.5 * sin((x * 0.8 + z * 0.6) / 140.0 + 4.0 * dv), 3.0)
				h += dune_band * crest * 14.0 * (0.6 + 0.4 * dv)
			# The canyon: cut down to its bed.
			var cq := _canyon_at(Vector2(x, z))
			if cq.x < 900.0:
				var bed := cq.y
				var depth := maxf(h - bed, 0.0)
				var half_floor := 80.0
				var wall := 30.0 + depth * 0.35  # (steep: ~70 degrees)
				var w := 1.0 - _ss(half_floor, half_floor + wall, cq.x)
				if w > 0.0:
					h = lerpf(h, minf(h, bed), w)
					if w > 0.95:
						map[(j * N + i) * 4] = 255
			hts[j * N + i] = h
		if j % 128 == 0:
			print("row %d / %d" % [j, N])

	# The smoothing (the massif and the rim only): two 3x3 passes weighted by mw, no lone spikes, the ridges rounded;
	# the mesas' cliffs, the benches and the canyon are left sharp.
	for _p in 2:
		var src := hts.duplicate()
		for j in range(1, N - 1):
			for i in range(1, N - 1):
				var k := j * N + i
				var w := mw[k]
				if w <= 0.01:
					continue
				var sum := 0.0
				for dj in range(-1, 2):
					for di in range(-1, 2):
						sum += src[k + dj * N + di]
				hts[k] = lerpf(src[k], sum / 9.0, w)
	_save("res://data/zones/dustbowl_h.bin", hts.to_byte_array())
	_save("res://data/zones/dustbowl_map.bin", map)
	_points(hts)
	var lo := 1.0e9
	var hi := -1.0e9
	for v in hts:
		lo = minf(lo, v)
		hi = maxf(hi, v)
	print("DUSTBOWL heights %.0f .. %.0f m, %s" % [lo, hi, _relief(hts)])
	if stats:
		for zn in ["kitayama_v3", "asagiri_v3", "coast", "seawall", "hive_naval"]:
			var zj: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/zones/%s.json" % zn))
			var f := FileAccess.open_compressed(String(zj["heights"]), FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
			if f == null:
				continue
			var o := f.get_buffer(f.get_length()).to_float32_array()
			print("  %-12s %s" % [zn, _relief(o)])
	if preview != "":
		_preview(hts, preview)
	print("done in %d ms" % (Time.get_ticks_msec() - t0))
	quit()


func _noise(sd: int, kind: int, freq: float, oct: int) -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.seed = sd
	n.noise_type = kind
	n.frequency = freq
	n.fractal_octaves = oct
	return n


func _ss(a: float, b: float, v: float) -> float:
	return smoothstep(a, b, v) if a < b else 1.0 - smoothstep(b, a, v)


## The canyon's centre line: the JSON's control points, subdivided and wandered, each with its cumulative length.
func _canyon_path(pts: Array, rng: RandomNumberGenerator) -> void:
	var raw := PackedVector2Array()
	for p in pts:
		raw.append(Vector2(float(p[0]), float(p[1])))
	canyon = PackedVector2Array()
	for k in raw.size() - 1:
		var a := raw[k]
		var b := raw[k + 1]
		var segs := int(a.distance_to(b) / 120.0) + 1
		var nrm := (b - a).normalized().orthogonal()
		var ph := rng.randf() * TAU
		for s in segs:
			var t := float(s) / segs
			var off := 260.0 * sin(t * TAU * 2.0 + ph) * sin(t * PI)  # (meanders between the control points)
			canyon.append(a.lerp(b, t) + nrm * off)
	canyon.append(raw[raw.size() - 1])
	canyon_d.resize(canyon.size())
	canyon_d[0] = 0.0
	for k in range(1, canyon.size()):
		canyon_d[k] = canyon_d[k - 1] + canyon[k].distance_to(canyon[k - 1])


var _cdist := PackedFloat32Array()  # (per cell: distance to the canyon's centre line; rasterised once)
var _cbed := PackedFloat32Array()  # (per cell: the bed's height at the nearest point)


## (distance to the canyon's centre line, its bed's height there): the bed falls from 300 m at the massif to 60 m at
## the south-west edge, so it always runs downhill.
func _canyon_at(p: Vector2) -> Vector2:
	if _cdist.is_empty():
		_canyon_raster()
	var k := clampi(int(round((p.y + HALF) / CELL)), 0, N - 1) * N + clampi(int(round((p.x + HALF) / CELL)), 0, N - 1)
	return Vector2(_cdist[k], _cbed[k])


func _canyon_raster() -> void:
	_cdist.resize(N * N)
	_cdist.fill(1.0e9)
	_cbed.resize(N * N)
	var total := canyon_d[canyon_d.size() - 1]
	var reach := 1000.0
	for k in canyon.size() - 1:
		var a := canyon[k]
		var b := canyon[k + 1]
		var ab := b - a
		var i0 := clampi(int((minf(a.x, b.x) - reach + HALF) / CELL), 0, N - 1)
		var i1 := clampi(int((maxf(a.x, b.x) + reach + HALF) / CELL) + 1, 0, N - 1)
		var j0 := clampi(int((minf(a.y, b.y) - reach + HALF) / CELL), 0, N - 1)
		var j1 := clampi(int((maxf(a.y, b.y) + reach + HALF) / CELL) + 1, 0, N - 1)
		for j in range(j0, j1 + 1):
			for i in range(i0, i1 + 1):
				var p := Vector2(-HALF + i * CELL, -HALF + j * CELL)
				var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 1.0), 0.0, 1.0)
				var d := p.distance_to(a + ab * t)
				var c := j * N + i
				if d < _cdist[c]:
					_cdist[c] = d
					_cbed[c] = lerpf(300.0, 60.0, (canyon_d[k] + ab.length() * t) / maxf(total, 1.0))


func _relief(h: PackedFloat32Array) -> String:
	var mean := 0.0
	for v in h:
		mean += v
	mean /= h.size()
	var sd := 0.0
	var steep := 0
	for k in h.size():
		sd += (h[k] - mean) * (h[k] - mean)
		if k % N < N - 1 and absf(h[k + 1] - h[k]) > CELL * 0.7:
			steep += 1
	return "mean %.0f, spread (sd) %.0f m, cells steeper than 35 deg %.1f%%" % [mean, sqrt(sd / h.size()), 100.0 * steep / h.size()]


func _ground(hts: PackedFloat32Array, x: float, z: float) -> float:
	var i := clampi(int(round((x + HALF) / CELL)), 0, N - 1)
	var j := clampi(int(round((z + HALF) / CELL)), 0, N - 1)
	return hts[j * N + i]


func _points(hts: PackedFloat32Array) -> void:
	var wps := {
		"start_1": {"x": 0.0, "z": 14200.0, "role": "start", "yaw": 0.0, "ground": false, "note": "the south edge, the run in north over the badlands to the city"},
		"city": {"x": city.x, "z": city.y, "role": "town", "r": city_r, "name": "THE DEAD CITY", "style": "ruin"},
		"canyon_n": {"x": canyon[0].x, "z": canyon[0].y, "role": "landmark", "name": "THE CANYON (NORTH)"},
		"canyon_sw": {"x": canyon[canyon.size() - 1].x, "z": canyon[canyon.size() - 1].y, "role": "landmark", "name": "THE CANYON (SOUTH-WEST)"},
	}
	for k in wps:
		wps[k]["y"] = snappedf(_ground(hts, float(wps[k]["x"]), float(wps[k]["z"])), 0.1)
	var pf := FileAccess.open("res://data/zones/dustbowl_points.json", FileAccess.WRITE)
	pf.store_string(JSON.stringify({"_doc": "Baked by tools/gen_dustbowl.gd from data/zones/dustbowl.json.", "waypoints": wps}, " ", true))
	pf.close()


func _save(path: String, bytes: PackedByteArray) -> void:
	var f := FileAccess.open_compressed(path, FileAccess.WRITE, FileAccess.COMPRESSION_ZSTD)
	f.store_buffer(bytes)
	f.close()
	print("wrote %s (%d bytes raw)" % [path, bytes.size()])


## A top-down hillshade in the dust palette (higher paler), the canyon's bed darker, a 2 km grid.
func _preview(hts: PackedFloat32Array, path: String) -> void:
	var img := Image.create(N, N, false, Image.FORMAT_RGB8)
	var sun := Vector3(-0.5, 0.8, -0.35).normalized()
	for j in N:
		for i in N:
			var k := j * N + i
			var hx := hts[mini(k + 1, N * N - 1)] - hts[maxi(k - 1, 0)]
			var hz := hts[mini(k + N, N * N - 1)] - hts[maxi(k - N, 0)]
			var nrm := Vector3(-hx, 2.0 * CELL, -hz).normalized()
			var l := clampf(nrm.dot(sun), 0.0, 1.0) * 0.85 + 0.25
			var e := clampf((hts[k] - floor_h) / 1100.0, 0.0, 1.0)
			img.set_pixel(i, j, Color(0.62, 0.50, 0.30).lerp(Color(0.86, 0.78, 0.58), e) * l)
	for gx in range(-16000, 16001, 2000):
		var ii := int((gx + HALF) / CELL)
		if ii < 0 or ii >= N:
			continue
		for t in N:
			img.set_pixel(ii, t, img.get_pixel(ii, t).lerp(Color(0.1, 0.2, 0.3), 0.2))
			img.set_pixel(t, ii, img.get_pixel(t, ii).lerp(Color(0.1, 0.2, 0.3), 0.2))
	img.save_png(path)
	print("preview %s" % path)
