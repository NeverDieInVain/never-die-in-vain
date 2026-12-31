extends RefCounted
## The zone BUILDER: bakes a zone from a design JSON made of reusable terrain features
## (archetypes) with parameters and the zone's seed. tools/gen_zone.gd runs it for any zone
## whose JSON has a "features" list (kitayama, which has none, keeps its own hand-written path
## byte for byte). See docs/zone_builder.md for every archetype, its parameters, and the
## named-point roles the sortie system picks places by. In scripts/ since 0.8.1: MAP IMPORT (scripts/map_import.gd) bakes a player's own map with it.
##
## Output (same formats as kitayama, so Terrain.set_zone loads it unchanged):
##   heights  float32 N*N (row = z), zstd           "heights" in the JSON
##   map      RGBA8 N*N: R flat, G farmland, B water, A forest, zstd   "map"
##   points   data/zones/<id>_points.json: the named places the features export (towns, FARPs,
##            posts, pads), merged under the JSON's own "waypoints" at load (those win)
##
## Stages run in a fixed order whatever the list order (within a stage, list order):
##   land   range, hills, valley, basin, plateau     (the ground's shape)
##   sea    coast, bay                                (one signed shore distance; reshapes it all)
##   isle   islands                                   (islands and shoals, out in the sea)
##   flat   town, industry, airfield, farp, post, pad, flatten  (levelled footprints)
##   road   road (+ the main road, "road" / "road_z") (embankments on smoothed profiles)
##   water  river, delta                              (channels cut last: fords, not dams)
## Everything is seeded from the JSON ("seed", plus each feature's index), so every machine that
## bakes it gets the same bytes; the bins are shipped baked anyway.

const N := 1025
const TERRAIN := preload("res://scripts/terrain.gd")  # (Terrain.town_edge_k, static: the town's rough edge)
const SIZE := 32000.0
const HALF := 16000.0
const CELL := SIZE / (N - 1)
const STAGES := {
	"land": ["range", "hills", "valley", "basin", "plateau"],
	"sea": ["coast", "bay"],
	"isle": ["islands"],
	"flat": ["town", "city", "industry", "airfield", "farp", "post", "pad", "flatten"],
	"road": ["road"],
	"water": ["river", "delta"],
	"wall": ["wall"],
}
const STAGE_ORDER := ["land", "sea", "isle", "flat", "road", "water", "wall"]

var zd := {}
var id := ""
var seed := 1
var sea := -1.0e6  # sea level (m); -1e6: no sea
var hts := PackedFloat32Array()
var water := PackedFloat32Array()  # rivers and channels (the sea is from the heights)
var floorness := PackedFloat32Array()  # 1 on valley / basin / plain floors (farmable)
var clear := PackedFloat32Array()  # 1 in levelled footprints and on roads: no farm, no forest
var settled := PackedFloat32Array()  # 1 in towns and on pads (the shader's packed earth / yards)
var marsh := PackedFloat32Array()  # 1 on a delta's marsh: reeds, no farm or forest
var dune_m := PackedFloat32Array()  # 1 on the dunes behind a beach (no fields); the pine belt on their landward side
var pine_m := PackedFloat32Array()
var sand_m := PackedFloat32Array()  # (THE BEACH PAINT: the wall's apron)
var near_sea := PackedFloat32Array()  # 1 within ~600 m inland of the shore, 0 past 900 (the sea pass)
var rock_m := PackedFloat32Array()  # (THE BEACH PAINT: the headlands' rock band)
var wall_foot := PackedFloat32Array()  # (THE BEACH PAINT: 1 on the sand along the wall's sea face: sand, never rock)
var shore_s := PackedFloat32Array()  # the sea pass's signed shore distance (m inland, < 0 at sea; INF where it didn't reach)
var beach := PackedByteArray()  # (THE BEACH PAINT, RGBA8 N^2: R sand, G rock, B wet; empty unless the zone has "beach_paint")
var points := {}  # auto-exported named places
var warnings: Array = []

var n_low := FastNoiseLite.new()
var n_ridge := FastNoiseLite.new()
var n_mid := FastNoiseLite.new()
var n_knoll := FastNoiseLite.new()
var n_farm := FastNoiseLite.new()
var n_wood := FastNoiseLite.new()
var n_forest := FastNoiseLite.new()
var n_shore := FastNoiseLite.new()
var n_dune := FastNoiseLite.new()
var n_bed := FastNoiseLite.new()


func _init(data: Dictionary, zone_id: String) -> void:
	zd = data
	id = zone_id
	seed = int(zd.get("seed", 1))
	if zd.has("sea"):
		sea = float(zd["sea"].get("level", 0.0))
	_noise(n_low, seed + 1, 1.0 / 7000.0, 3, FastNoiseLite.FRACTAL_FBM)
	_noise(n_ridge, seed + 2, 1.0 / 3400.0, 4, FastNoiseLite.FRACTAL_RIDGED)
	_noise(n_mid, seed + 3, 1.0 / 900.0, 3, FastNoiseLite.FRACTAL_FBM)
	_noise(n_knoll, seed + 4, 1.0 / 1300.0, 2, FastNoiseLite.FRACTAL_FBM)
	_noise(n_farm, seed + 5, 1.0 / 1500.0, 2, FastNoiseLite.FRACTAL_FBM)
	_noise(n_wood, seed + 6, 1.0 / 650.0, 2, FastNoiseLite.FRACTAL_FBM)
	_noise(n_forest, seed + 7, 1.0 / 1800.0, 3, FastNoiseLite.FRACTAL_FBM)
	_noise(n_shore, seed + 8, 1.0 / 900.0, 3, FastNoiseLite.FRACTAL_FBM)
	_noise(n_dune, seed + 9, 1.0 / 140.0, 2, FastNoiseLite.FRACTAL_FBM)
	_noise(n_bed, seed + 10, 1.0 / 600.0, 2, FastNoiseLite.FRACTAL_FBM)
	n_ridge.domain_warp_enabled = true
	n_ridge.domain_warp_amplitude = 700.0
	n_ridge.domain_warp_frequency = 1.0 / 4000.0


## Bakes it all; returns [heights, map] (and fills `points`).
func build() -> Array:
	var t0 := Time.get_ticks_msec()
	hts.resize(N * N)
	water.resize(N * N)  # (one by one: packed arrays copy when put in a list)
	floorness.resize(N * N)
	clear.resize(N * N)
	settled.resize(N * N)
	marsh.resize(N * N)
	dune_m.resize(N * N)
	pine_m.resize(N * N)
	sand_m.resize(N * N)
	near_sea.resize(N * N)
	shore_s.resize(N * N)
	rock_m.resize(N * N)
	wall_foot.resize(N * N)
	shore_s.fill(INF)
	_base()
	var feats: Array = zd.get("features", [])
	for stage in STAGE_ORDER:
		var types: Array = STAGES[stage]
		if stage == "road":
			_main_road()
		for fi in feats.size():
			var f: Dictionary = feats[fi]
			if not types.has(String(f["type"])):
				continue
			var t1 := Time.get_ticks_msec()
			call("_f_" + String(f["type"]), f, fi)
			print("  %-8s %-10s %s  %d ms" % [stage, f["type"], String(f.get("id", f.get("name", ""))), Time.get_ticks_msec() - t1])
	var map := _classify()
	if zd.has("beach_paint"):
		_beach_paint()
	_check_points()
	print("built %s in %d ms" % [id, Time.get_ticks_msec() - t0])
	for w in warnings:
		push_warning("zone %s: %s" % [id, w])
	return [hts, map]


# --- the base ------------------------------------------------------------------------

## "terrain": {"base": m, "roll": m (broad swells), "rough": m (small knolls)}.
func _base() -> void:
	var tb: Dictionary = zd.get("terrain", {})
	var b := float(tb.get("base", 20.0))
	var roll := float(tb.get("roll", 10.0))
	var rough := float(tb.get("rough", 3.0))
	for j in N:
		var z := _z(j)
		for i in N:
			var x := _x(i)
			hts[j * N + i] = b + roll * n_low.get_noise_2d(x, z) + rough * n_knoll.get_noise_2d(x, z)


# --- land ----------------------------------------------------------------------------

## A mountain range along a spine: "pts" [[x, z] ...], "w" half-width (m), "h" peak height
## added at the spine, "rough" 0..1 (how much the ridged noise breaks it up; default 0.5), "wild"
## true: its slopes are never farmland, even inside a basin's or valley's floor (wooded instead).
func _f_range(f: Dictionary, _fi: int) -> void:
	var pl := _pl(f["pts"])
	var w := float(f["w"])
	var hh := float(f["h"])
	var rough := float(f.get("rough", 0.5))
	var wild := bool(f.get("wild", false))
	var r := _cells(pl[2].grow(w))
	for j in range(r[2], r[3] + 1):
		var z := _z(j)
		for i in range(r[0], r[1] + 1):
			var x := _x(i)
			var q := _polyline(pl[0], pl[1], Vector2(x, z))
			var t := 1.0 - float(q[0]) / w
			if t <= 0.0:
				continue
			var prof := smoothstep(0.0, 1.0, t)
			var ridge := clampf(0.5 + 0.5 * n_ridge.get_noise_2d(x, z), 0.0, 1.0)
			var k := j * N + i
			var dh := hh * prof * (1.0 - rough + rough * ridge * ridge * 1.6) + 30.0 * prof * n_mid.get_noise_2d(x, z)
			hts[k] += dh
			if wild:
				floorness[k] *= 1.0 - smoothstep(8.0, 35.0, dh)


## Rolling hills over an area: "rect" [x0, z0, x1, z1] (or "c" [x, z] + "r"), "h" amplitude,
## "edge" fade-in (m inside the area's edge; default 1500), "scale" (feature size, default 1800),
## "wild" true: not farmland (on a basin's or valley's floor the hills are wooded, not fields).
func _f_hills(f: Dictionary, fi: int) -> void:
	var area := _area(f)
	var hh := float(f["h"])
	var edge := float(f.get("edge", 1500.0))
	var wild := bool(f.get("wild", false))
	var nz := FastNoiseLite.new()
	_noise(nz, seed + 100 + fi, 1.0 / float(f.get("scale", 1800.0)), 4, FastNoiseLite.FRACTAL_FBM)
	var r := _cells(area[1])
	for j in range(r[2], r[3] + 1):
		var z := _z(j)
		for i in range(r[0], r[1] + 1):
			var x := _x(i)
			var inside := _area_in(area, x, z)
			if inside <= 0.0:
				continue
			var m := smoothstep(0.0, edge, inside)
			var dh := hh * m * (0.5 + 0.5 * nz.get_noise_2d(x, z))
			hts[j * N + i] += dh
			if wild:
				floorness[j * N + i] *= 1.0 - smoothstep(4.0, 18.0, dh)


## A valley cut along "pts": floor "w" half-width, "floor" [h at the first point, h at the last],
## sides rising back to the ground over "side" m (default 1800). Its floor is farmable.
func _f_valley(f: Dictionary, _fi: int) -> void:
	var pl := _pl(f["pts"])
	var w := float(f["w"])
	var side := float(f.get("side", 1800.0))
	var fl: Array = f["floor"]
	var total: float = (pl[1] as PackedFloat32Array)[(pl[1] as PackedFloat32Array).size() - 1]
	var r := _cells(pl[2].grow(w + side))
	for j in range(r[2], r[3] + 1):
		var z := _z(j)
		for i in range(r[0], r[1] + 1):
			var x := _x(i)
			var q := _polyline(pl[0], pl[1], Vector2(x, z))
			var d: float = q[0] - w + n_knoll.get_noise_2d(x, z) * 160.0
			if d > side:
				continue
			var floor_h := lerpf(float(fl[0]), float(fl[1]), clampf(float(q[1]) / total, 0.0, 1.0)) + n_knoll.get_noise_2d(x, z) * 4.0
			var k := j * N + i
			hts[k] = minf(hts[k], lerpf(floor_h, hts[k], _ramp(d, side)))
			floorness[k] = maxf(floorness[k], 1.0 - smoothstep(-250.0, 80.0, d))


## A round basin: "c" [x, z], "r", "floor" height, "side" (default 1500).
func _f_basin(f: Dictionary, _fi: int) -> void:
	var c := _v2(f["c"])
	var rr := float(f["r"])
	var side := float(f.get("side", 1500.0))
	var fh := float(f["floor"])
	var r := _cells(Rect2(c, Vector2.ZERO).grow(rr + side))
	for j in range(r[2], r[3] + 1):
		var z := _z(j)
		for i in range(r[0], r[1] + 1):
			var x := _x(i)
			var d := Vector2(x, z).distance_to(c) - rr + n_knoll.get_noise_2d(x, z) * 200.0
			if d > side:
				continue
			var k := j * N + i
			hts[k] = minf(hts[k], lerpf(fh + n_knoll.get_noise_2d(x, z) * 3.0, hts[k], _ramp(d, side)))
			floorness[k] = maxf(floorness[k], 1.0 - smoothstep(-250.0, 80.0, d))


## A flat-topped rise (a mesa, a bluff, a hill to put a post on): "c", "r" (the top), "h" (the
## top's height, absolute), "edge" (the slope down, default 400), "wild" (on a basin's floor):
## "all" a wooded knoll (no fields on it), "edge" a river terrace (fields on top, its scarp wooded);
## "wobble" (m, default 0): lobes and bays that far in and out of the round rim (a ragged terrace).
func _f_plateau(f: Dictionary, _fi: int) -> void:
	var c := _v2(f["c"])
	var rr := float(f["r"])
	var edge := float(f.get("edge", 400.0))
	var top := float(f["h"])
	var wild := String(f.get("wild", ""))
	var wob := float(f.get("wobble", 0.0))  # m: lobes and bays in the rim (a terrace's ragged edge)
	var r := _cells(Rect2(c, Vector2.ZERO).grow(rr + edge + wob))
	for j in range(r[2], r[3] + 1):
		var z := _z(j)
		for i in range(r[0], r[1] + 1):
			var x := _x(i)
			var d := Vector2(x, z).distance_to(c) - rr + n_mid.get_noise_2d(x, z) * edge * 0.25
			if wob > 0.0:
				d += wob * n_forest.get_noise_2d(x * 1.7, z * 1.7)
			var m := 1.0 - smoothstep(0.0, edge, d)
			if m <= 0.0:
				continue
			var k := j * N + i
			var t := top + n_knoll.get_noise_2d(x, z) * 5.0
			hts[k] = lerpf(hts[k], maxf(hts[k], t), m * m * (3.0 - 2.0 * m))
			if wild == "all":
				floorness[k] *= 1.0 - smoothstep(0.05, 0.4, m)
			elif wild == "edge":
				floorness[k] *= 1.0 - clampf(4.0 * m * (1.0 - m) * 1.6, 0.0, 1.0)


# --- the sea -------------------------------------------------------------------------

var _sea_done := false


## The sea: every "coast" and "bay" makes one signed shore distance (s, metres inland; < 0 out
## to sea), then the whole map is reshaped by it at once (the first coast / bay feature does it).
## coast: "pts" the shoreline (run it past the map's edges), "sea" [x, z] any point out at sea,
##   "beach" (m of sand above the water, default 70), "dunes" (m high, default 5), "dune_w"
##   (default 260), "plain" (m inland to blend back into the land, default 1600), "shelf" (m of
##   shallows before the drop, default 800), "shelf_depth" (default 7), "depth" (default 55),
##   "wiggle" (m of shoreline noise, default 120), "cliffs" [{"c": [x, z], "r": m, "h": m}]
##   (cliffs instead of beach within r of c: a cliff of h m; the sea deep at its foot).
## bay: "c", "r" (and "rz" for an ellipse): the sea inside it.
## The JSON's "sea" block: {"level": 0.0} (and the look: see Sea.gd).
func _f_coast(_f: Dictionary, _fi: int) -> void:
	_sea_pass()


func _f_bay(_f: Dictionary, _fi: int) -> void:
	_sea_pass()


func _sea_pass() -> void:
	if _sea_done:
		return
	_sea_done = true
	var coasts: Array = []
	var bays: Array = []
	var cliffs: Array = []
	var cfg := {}
	for f in zd.get("features", []):
		if String(f["type"]) == "coast":
			var pl := _pl(f["pts"])
			var sp := _v2(f["sea"])
			var q := _polyline_signed(pl[0], sp)
			coasts.append([pl[0], 1.0 if q < 0.0 else -1.0])  # (so the sea point's side is < 0)
			cfg = f
			for c in f.get("cliffs", []):
				cliffs.append([_v2(c["c"]), float(c["r"]), float(c["h"])])
		elif String(f["type"]) == "bay":
			bays.append([_v2(f["c"]), float(f["r"]), float(f.get("rz", f["r"]))])
	var beach := float(cfg.get("beach", 70.0))
	var dunes := float(cfg.get("dunes", 5.0))
	var dune_w := float(cfg.get("dune_w", 260.0))
	var plain := float(cfg.get("plain", 1600.0))
	var shelf := float(cfg.get("shelf", 800.0))
	var shelf_d := float(cfg.get("shelf_depth", 7.0))
	var deep := float(cfg.get("depth", 55.0))
	var wig := float(cfg.get("wiggle", 120.0))
	for j in N:
		var z := _z(j)
		for i in N:
			var x := _x(i)
			var p := Vector2(x, z)
			var s := INF
			for c in coasts:
				s = minf(s, _polyline_signed(c[0], p) * float(c[1]))
			for b in bays:
				var bc: Vector2 = b[0]
				var e := Vector2((x - bc.x) / float(b[1]), (z - bc.y) / float(b[2]))
				s = minf(s, (e.length() - 1.0) * minf(float(b[1]), float(b[2])))
			s += n_shore.get_noise_2d(x, z) * wig
			if s > plain + 200.0:
				continue
			var k := j * N + i
			var land := hts[k]
			# The cliff share here (1 at a headland's heart).
			var ck := 0.0
			var ch := 0.0
			for c in cliffs:
				var m := 1.0 - smoothstep(float(c[1]) * 0.6, float(c[1]), p.distance_to(c[0]))
				if m > ck:
					ck = m
					ch = float(c[2])
			# Beach profile: seabed, the swash, the sand, the dunes, then the plain behind.
			var bed := sea - (1.2 + shelf_d * pow(smoothstep(0.0, shelf, -s), 0.7) + (deep - shelf_d) * smoothstep(shelf, shelf * 3.0, -s))
			bed += n_bed.get_noise_2d(x, z) * 2.5 * smoothstep(0.0, 300.0, -s)
			var t: float
			if s <= 0.0:
				t = bed
			elif s <= beach:
				t = lerpf(sea - 1.2, sea + 2.6, s / beach)
			else:
				var dn := clampf(0.5 + 0.7 * n_dune.get_noise_2d(x, z), 0.0, 1.0)
				var bump := sin(PI * clampf((s - beach) / dune_w, 0.0, 1.0))
				t = sea + 2.6 + dunes * dn * bump + 3.0 * smoothstep(beach, beach + dune_w, s)
			var w_land := smoothstep(beach + dune_w * 0.6, plain, s)
			var hb := lerpf(t, maxf(land, sea + 4.0), w_land) if s > 0.0 else t
			# Cliffs: deep water right at the foot, a wall up to h, then the land.
			if ck > 0.0:
				var tc: float
				if s <= 0.0:
					tc = sea - (9.0 + shelf_d) - (deep - shelf_d) * smoothstep(0.0, shelf * 2.0, -s) + n_bed.get_noise_2d(x, z) * 4.0
				else:
					tc = sea + ch * smoothstep(-5.0, 45.0, s) + n_mid.get_noise_2d(x, z) * 6.0 * smoothstep(0.0, 60.0, s)
				var hc := lerpf(tc, maxf(land, sea + ch * 0.7), smoothstep(220.0, plain, s)) if s > 0.0 else tc
				hb = lerpf(hb, hc, ck)
			hts[k] = hb
			near_sea[k] = 1.0 - smoothstep(600.0, 900.0, s)
			shore_s[k] = s
			if s > 0.0:
				var bk := 1.0 - ck  # (not under a cliff)
				dune_m[k] = bk * (1.0 - smoothstep(beach + dune_w * 0.9, beach + dune_w * 1.4, s))
				pine_m[k] = bk * smoothstep(beach + dune_w * 0.45, beach + dune_w * 0.75, s) * (1.0 - smoothstep(beach + dune_w * 1.4, beach + dune_w * 1.9, s))
			if s > 0.0 and s < plain:
				floorness[k] = maxf(floorness[k], 1.0 - smoothstep(plain * 0.5, plain, s))


## Islands and shoals: "list" [{"c": [x, z], "r": m, "h": m}] (h < 0: a shoal, that far under the
## surface), and / or "area" [x0, z0, x1, z1] + "count" + "r" [min, max] + "h" [min, max]
## (seeded). Only raises the seabed: islands never sink land.
func _f_islands(f: Dictionary, fi: int) -> void:
	var list: Array = (f.get("list", []) as Array).duplicate()
	if f.has("area"):
		var rng := RandomNumberGenerator.new()
		rng.seed = seed * 31 + fi
		var a: Array = f["area"]
		for n in int(f.get("count", 3)):
			list.append({"c": [rng.randf_range(float(a[0]), float(a[2])), rng.randf_range(float(a[1]), float(a[3]))],
				"r": rng.randf_range(float(f["r"][0]), float(f["r"][1])), "h": rng.randf_range(float(f["h"][0]), float(f["h"][1]))})
	for isl in list:
		var c := _v2(isl["c"])
		var rr := float(isl["r"])
		var top := float(isl["h"])
		var reach := rr * 1.5
		var r := _cells(Rect2(c, Vector2.ZERO).grow(reach))
		for j in range(r[2], r[3] + 1):
			var z := _z(j)
			for i in range(r[0], r[1] + 1):
				var x := _x(i)
				var d := Vector2(x, z).distance_to(c) + n_shore.get_noise_2d(x * 2.0, z * 2.0) * rr * 0.25
				var t := clampf(1.0 - d / reach, 0.0, 1.0)
				if t <= 0.0:
					continue
				var prof := pow(t, 1.3)
				var ih := sea - 10.0 + (top + 10.0) * prof
				if top > 0.0:
					ih += n_mid.get_noise_2d(x, z) * top * 0.25 * smoothstep(0.3, 0.8, t)
				var k := j * N + i
				hts[k] = maxf(hts[k], ih)


# --- levelled footprints -------------------------------------------------------------

## A town: "id", "name", "c", "r", "style" village | city | port, "houses" (village / city: how
## many buildings), "level" (its height; default the ground at c, at least sea + 3), "edge"
## (default 160). Exported as town_<id>; zone_props.gd builds it.
func _f_town(f: Dictionary, _fi: int) -> void:
	var c := _v2(f["c"])
	var lvl := float(f["level"]) if f.has("level") else maxf(_h_at(c), sea + 3.0)
	_level(c, float(f["r"]), float(f.get("edge", 160.0)), lvl, true, f)
	if bool(f.get("export", true)):  # (false: a works yard or depot, not a town the sorties pick)
		_export("town_" + String(f["id"]), c, "town", {"name": f.get("name", ""), "r": f["r"], "style": f.get("style", "village")})


## A CITY PLANNER city ("city": "plan", "outline" [[x, z], ...] its ground's edge, "c", "r", "id", "name"; scripts/city_plan.gd,
## SHIOMI 2026-11-21): not levelled (CityGrade fills under its streets and lots), but cleared inside its outline (no field,
## no forest: its own ground, streets and lots cover it) and feathered EDGE m out; exported as town_<id> like a town.
const CITY_EDGE := 40.0
func _f_city(f: Dictionary, _fi: int) -> void:
	var poly := PackedVector2Array()
	for q in f.get("outline", []):
		poly.append(_v2(q))
	if poly.size() < 3:
		return
	var box := Rect2(poly[0], Vector2.ZERO)
	for q in poly:
		box = box.expand(q)
	var r := _cells(box.grow(CITY_EDGE))
	for j in range(r[2], r[3] + 1):
		var z := _z(j)
		for i in range(r[0], r[1] + 1):
			var x := _x(i)
			var d := _poly_dist(poly, Vector2(x, z))
			var m := 1.0 - smoothstep(0.0, CITY_EDGE, d)
			if m <= 0.0:
				continue
			var k := j * N + i
			clear[k] = maxf(clear[k], m)
	var c := _v2(f.get("c", [box.get_center().x, box.get_center().y]))
	_export("town_" + String(f["id"]), c, "town", {"name": f.get("name", ""), "r": float(f.get("r", box.size.length() * 0.35)), "style": "city"})


## How far p lies outside poly (0 inside).
static func _poly_dist(poly: PackedVector2Array, p: Vector2) -> float:
	if Geometry2D.is_point_in_polygon(p, poly):
		return 0.0
	var best := INF
	for i in poly.size():
		var a := poly[i]
		var b := poly[(i + 1) % poly.size()]
		best = minf(best, p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b)))
	return best


## An industrial zone ("industry": c, r, kind; THE SEAWALL's strip behind the wall, the Developer 2026-11-04 "remove the mini
## towns and make it industrial zones"): levelled and settled (concreted: Terrain's town ground paints it), its buildings by
## scripts/industry.gd. Exported as an "industry" point (not a town: no evacuation picks it).
func _f_industry(f: Dictionary, _fi: int) -> void:
	var c := _v2(f["c"])
	var lvl := float(f["level"]) if f.has("level") else maxf(_h_at(c), sea + 3.0)
	_level(c, float(f["r"]), float(f.get("edge", 120.0)), lvl, true)
	_export("industry_" + String(f["id"]), c, "industry", {"name": f.get("name", ""), "r": f["r"], "kind": f.get("kind", "factory")})


## The airfield (the JSON's "base" block: "flat" rect, "height", "runway", "apron"): levelled,
## with a soft margin (as kitayama's).
func _f_airfield(_f: Dictionary, _fi: int) -> void:
	var b: Dictionary = zd["base"]
	var fl: Array = b["flat"]
	var bh := float(b["height"])
	var r := _cells(Rect2(float(fl[0]), float(fl[1]), float(fl[2]) - float(fl[0]), float(fl[3]) - float(fl[1])).grow(340.0))
	for j in range(r[2], r[3] + 1):
		var z := _z(j)
		for i in range(r[0], r[1] + 1):
			var x := _x(i)
			var out := _rect_out(x, z, fl)
			var k := j * N + i
			hts[k] = lerpf(hts[k], bh, 1.0 - smoothstep(0.0, 320.0, out))
			clear[k] = maxf(clear[k], 1.0 - smoothstep(0.0, 120.0, out))


## A FARP (forward arming and refuelling point) clearing: "id", "c", "r" (default 110), "level"
## (default the ground at c), "start" true: also a start point. Exports resupply_<id>.
func _f_farp(f: Dictionary, _fi: int) -> void:
	var c := _v2(f["c"])
	var rr := float(f.get("r", 110.0))
	_level(c, rr, 120.0, float(f["level"]) if f.has("level") else _h_at(c), true)
	_export("resupply_" + String(f["id"]), c, "resupply", {"kind": "farp", "r": rr})
	if bool(f.get("start", false)):
		_export("start_" + String(f["id"]), c, "start", {"ground": true, "yaw": float(f.get("yaw", 0.0))})


## A mountain resupply post on a summit: "id", "c", "r" (default 55), "level" (default the
## ground at c). Exports resupply_<id> and overwatch_<id>.
func _f_post(f: Dictionary, _fi: int) -> void:
	var c := _v2(f["c"])
	var rr := float(f.get("r", 55.0))
	_level(c, rr, 70.0, float(f["level"]) if f.has("level") else _h_at(c), true)
	_export("resupply_" + String(f["id"]), c, "resupply", {"kind": "post", "r": rr})
	_export("overwatch_" + String(f["id"]), c + Vector2(0, rr * 0.5), "overwatch", {"yaw": float(f.get("yaw", 0.0))})


## A landing pad: "id", "c", "r" (default 50), "yaw" (the way a start faces). Exports start_<id>.
func _f_pad(f: Dictionary, _fi: int) -> void:
	var c := _v2(f["c"])
	_level(c, float(f.get("r", 50.0)), 60.0, float(f["level"]) if f.has("level") else _h_at(c), true)
	_export("start_" + String(f["id"]), c, "start", {"ground": true, "yaw": float(f.get("yaw", 0.0))})


## Any levelled patch: "c", "r", "level", "edge" (no props, no point).
func _f_flatten(f: Dictionary, _fi: int) -> void:
	var c := _v2(f["c"])
	_level(c, float(f["r"]), float(f.get("edge", 100.0)), float(f["level"]) if f.has("level") else _h_at(c), bool(f.get("settled", false)))


## (shape: a town feature with "rough": its edge's bays, Terrain.town_edge_k: its levelled, settled ground follows its outline)
func _level(c: Vector2, rr: float, edge: float, lvl: float, is_settled: bool, shape := {}) -> void:
	var r := _cells(Rect2(c, Vector2.ZERO).grow(rr + edge))
	for j in range(r[2], r[3] + 1):
		var z := _z(j)
		for i in range(r[0], r[1] + 1):
			var x := _x(i)
			var d := Vector2(x, z).distance_to(c) - (rr if shape.is_empty() else rr * TERRAIN.town_edge_k(shape, Vector2(x, z) - c))
			var m := 1.0 - smoothstep(0.0, edge, d)
			if m <= 0.0:
				continue
			var k := j * N + i
			hts[k] = lerpf(hts[k], lvl, m)
			var core := 1.0 - smoothstep(-10.0, 30.0, d)
			clear[k] = maxf(clear[k], core)
			if is_settled:
				settled[k] = maxf(settled[k], core)


# --- roads ---------------------------------------------------------------------------

## The main road (Terrain.road_x: the JSON's "road" coefficients) between "road_z" [z0, z1]:
## an embankment like any other road. (It's drawn as asphalt by the terrain shader there.)
func _main_road() -> void:
	if not zd.has("road_z"):
		return
	var rz: Array = zd["road_z"]
	var road: Array = zd["road"]
	var pts: Array = []
	var z := float(rz[0])
	while z <= float(rz[1]) + 1.0:
		pts.append([float(road[0]) * sin(z / float(road[1])) + float(road[2]) * sin(z / float(road[3]) + float(road[4])) + float(road[5]), z])
		z += 60.0
	_f_road({"pts": pts, "w": 14.0, "main": true}, -1)


## A road: "pts", "w" (half-width of the flat, default 9): an embankment on the ground's own
## profile, smoothed (~500 m) and kept above the sea; gravel (settled ground) unless it's the
## main road.
func _f_road(f: Dictionary, _fi: int) -> void:
	var cv := TERRAIN.road_curve(f)  # (THE ROAD NETWORK: "smooth" roads graded along their curve)
	var ca: Array = []
	for q in cv:
		ca.append([q.x, q.y])
	var pl := _pl(ca)
	var w := float(f.get("w", 9.0))
	var prof := _profile(pl, 40.0, 500.0, false)
	var main := bool(f.get("main", false))
	var r := _cells(pl[2].grow(w + 90.0))
	for j in range(r[2], r[3] + 1):
		var z := _z(j)
		for i in range(r[0], r[1] + 1):
			var x := _x(i)
			var q := _polyline(pl[0], pl[1], Vector2(x, z))
			var d: float = q[0]
			if d > w + 80.0:
				continue
			var k := j * N + i
			var rh := _prof_at(prof, q[1], 40.0)
			hts[k] = lerpf(hts[k], rh, 1.0 - smoothstep(w, w + 80.0, d))
			var core := 1.0 - smoothstep(w - 2.0, w + 4.0, d)
			clear[k] = maxf(clear[k], core)
			if not main:
				settled[k] = maxf(settled[k], core)


# --- rivers --------------------------------------------------------------------------

## A river down "pts" (source first): "hw" half-width (default 18), "depth" (default 5), "bank"
## (m levelled either side, default 140). Its bed only ever runs downhill; reaching the sea, it
## runs out under it.
## "levee" (m, default 0): an embankment either side, its crown that far over the water's level,
## "levee_at" m from the centre line (default hw + 110), "levee_w" its half-width at the crown
## (default 30; the slopes 3:1 down to the ground), along "levee_span" [from, to] (shares of the
## river's length, default the whole of it): the flood corridor between the levees stays low.
func _f_river(f: Dictionary, _fi: int) -> void:
	var pl := _pl(f["pts"])
	var hw := float(f.get("hw", 18.0))
	_channel(pl, hw, float(f.get("depth", 5.0)), float(f.get("bank", 140.0)))
	var lv := float(f.get("levee", 0.0))
	if lv > 0.0:
		_levee(pl, lv, float(f.get("levee_at", hw + 110.0)), float(f.get("levee_w", 30.0)), f.get("levee_span", [0.0, 1.0]))


func _levee(pl: Array, lv: float, at: float, lw: float, span: Array) -> void:
	var prof := _profile(pl, 30.0, 300.0, true)
	var cum: PackedFloat32Array = pl[1]
	var total: float = cum[cum.size() - 1]
	var foot := lw + lv * 3.0
	var r := _cells(pl[2].grow(at + foot + 40.0))
	for j in range(r[2], r[3] + 1):
		var z := _z(j)
		for i in range(r[0], r[1] + 1):
			var x := _x(i)
			var q := _polyline(pl[0], pl[1], Vector2(x, z))
			var s: float = float(q[1]) / total
			# (fade in and out over 4 % of the length at the span's ends)
			var on := smoothstep(float(span[0]), float(span[0]) + 0.04, s) * (1.0 - smoothstep(float(span[1]) - 0.04, float(span[1]), s))
			if on <= 0.0:
				continue
			var off := absf(float(q[0]) - at)
			if off > foot:
				continue
			var k := j * N + i
			var crown := _prof_at(prof, q[1], 30.0) + 0.6 + lv
			var t := 1.0 - smoothstep(lw, foot, off)
			var want := lerpf(hts[k], maxf(hts[k], crown), t * on)
			if want > hts[k]:
				hts[k] = want
				clear[k] = maxf(clear[k], t * on)


## A river delta: "c" (the mouth), "r" (the fan), "dir" [x, z] (out to sea), "channels" (default
## 4), "hw" (default 14): a reed marsh levelled to just above the sea, cut by channels fanning
## out to it.
func _f_delta(f: Dictionary, fi: int) -> void:
	var c := _v2(f["c"])
	var rr := float(f["r"])
	var dir := _v2(f["dir"]).normalized()
	var r := _cells(Rect2(c, Vector2.ZERO).grow(rr * 1.2))
	for j in range(r[2], r[3] + 1):
		var z := _z(j)
		for i in range(r[0], r[1] + 1):
			var x := _x(i)
			var d := Vector2(x, z).distance_to(c) + n_shore.get_noise_2d(x, z) * rr * 0.2
			var m := 1.0 - smoothstep(rr * 0.6, rr, d)
			if m <= 0.0:
				continue
			var k := j * N + i
			if hts[k] > sea:
				hts[k] = lerpf(hts[k], sea + 0.9 + n_knoll.get_noise_2d(x, z) * 0.8, m)
				marsh[k] = maxf(marsh[k], m)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed * 17 + fi
	var nch := int(f.get("channels", 4))
	var side := Vector2(-dir.y, dir.x)
	for n in nch:
		var a := lerpf(-0.9, 0.9, (n + 0.5) / nch) + rng.randf_range(-0.15, 0.15)
		var from := c - dir * rr * 0.9
		var to := c + dir.rotated(a) * rr * 1.5
		var mid := from.lerp(to, 0.5) + side * rng.randf_range(-0.25, 0.25) * rr
		_channel(_pl([[from.x, from.y], [mid.x, mid.y], [to.x, to.y]]), float(f.get("hw", 14.0)), 3.0, 30.0)


func _channel(pl: Array, hw: float, depth: float, bank: float) -> void:
	var prof := _profile(pl, 30.0, 300.0, true)
	var r := _cells(pl[2].grow(hw * 2.6 + bank))
	for j in range(r[2], r[3] + 1):
		var z := _z(j)
		for i in range(r[0], r[1] + 1):
			var x := _x(i)
			var q := _polyline(pl[0], pl[1], Vector2(x, z))
			var d: float = q[0]
			if d > hw * 2.6 + bank:
				continue
			var k := j * N + i
			var level := _prof_at(prof, q[1], 30.0)
			var bk := 1.0 - smoothstep(hw * 1.4, hw * 1.4 + bank, d)
			if hts[k] > level:
				hts[k] = lerpf(hts[k], level + 0.6, bk)
			hts[k] = minf(hts[k], level + 0.6 - depth * (1.0 - smoothstep(hw * 0.5, hw * 2.6, d)))
			water[k] = maxf(water[k], 1.0 - smoothstep(hw - 5.0, hw + 5.0, d + n_shore.get_noise_2d(x * 9.0, z * 9.0) * 4.0))
			clear[k] = maxf(clear[k], 1.0 - smoothstep(hw, hw + 30.0, d))


## The ground's height along a polyline every `step` m, smoothed over `win` m; `downhill`: only
## ever falling (a river: the running minimum), and under the sea once it's reached it.
func _profile(pl: Array, step: float, win: float, downhill: bool) -> PackedFloat32Array:
	var cum: PackedFloat32Array = pl[1]
	var total: float = cum[cum.size() - 1]
	var n := int(total / step) + 2
	var raw := PackedFloat32Array()
	raw.resize(n)
	for s in n:
		raw[s] = _h_at(_along(pl, s * step))
	var out := PackedFloat32Array()
	out.resize(n)
	var half := maxi(1, int(win / step / 2.0))
	for s in n:
		var acc := 0.0
		var cnt := 0
		for t in range(maxi(0, s - half), mini(n, s + half + 1)):
			acc += raw[t]
			cnt += 1
		out[s] = acc / cnt
	if downhill:
		for s in range(1, n):
			out[s] = minf(out[s], out[s - 1])
	elif sea > -1.0e5:
		for s in n:
			out[s] = maxf(out[s], sea + 2.5)
	return out


func _prof_at(prof: PackedFloat32Array, along: float, step: float) -> float:
	var f := clampf(along / step, 0.0, prof.size() - 1.001)
	var i := int(f)
	return lerpf(prof[i], prof[i + 1], f - i)


func _along(pl: Array, dist: float) -> Vector2:
	var pts: PackedVector2Array = pl[0]
	var cum: PackedFloat32Array = pl[1]
	for i in pts.size() - 1:
		if dist <= cum[i + 1] or i == pts.size() - 2:
			var seg := cum[i + 1] - cum[i]
			return pts[i].lerp(pts[i + 1], clampf((dist - cum[i]) / maxf(seg, 0.001), 0.0, 1.0))
	return pts[pts.size() - 1]


# --- the zone map ----------------------------------------------------------------------

## R flat, G farmland, B water, A forest, from the finished heights and the feature masks.
## "cover": {"farm": 0..1 (how much of the floor is fields, default 0.6), "forest": 0..1
## (slopes, default 0.7), "treeline": m above the sea / base (default 850), "farm_max": m (no
## fields above this, default 220), "hill_min": the forest on gentle hill ground (default 0.5: half, dithered; 1.0 solid)}.
func _classify() -> PackedByteArray:
	var cv: Dictionary = zd.get("cover", {})
	var farm_k := float(cv.get("farm", 0.6))
	var forest_k := float(cv.get("forest", 0.7))
	var treeline := float(cv.get("treeline", 850.0))
	var farm_max := float(cv.get("farm_max", 220.0))
	var hill_min := float(cv.get("hill_min", 0.5))  # (the forest's floor on gentle hill ground; 1.0: solid wood, no half-dithered shoulders)
	var zero := sea if sea > -1.0e5 else 0.0
	# ("city_farm": [m, m] (THE SEAWALL, the Developer 2026-11-11: "since this is right close to the big city, it can still be
	# farmland further out in the sticks"): no fields within the first m past a "city" town's (rough) edge, full fields
	# from the second on; none: fields up to the towns as before)
	var city_farm: Array = cv.get("city_farm", [])
	var cities: Array = []  # [centre, r, feature]
	if city_farm.size() >= 2:
		for f in zd.get("features", []):
			if String(f.get("type", "")) == "town" and String(f.get("style", "village")) == "city":
				cities.append([_v2(f["c"]), float(f["r"]), f])
			elif String(f.get("type", "")) == "city" and f.has("outline"):
				var op := PackedVector2Array()
				for q in f["outline"]:
					op.append(_v2(q))
				var ob := Rect2(op[0], Vector2.ZERO)
				for q in op:
					ob = ob.expand(q)
				cities.append([op, ob, f])  # (THE CITY PLANNER's: by its outline)
	var cf0 := float(city_farm[0]) if city_farm.size() >= 2 else 0.0
	var cf1 := float(city_farm[1]) if city_farm.size() >= 2 else 0.0
	var map := PackedByteArray()
	map.resize(N * N * 4)
	for j in N:
		var z := _z(j)
		for i in N:
			var x := _x(i)
			var k := j * N + i
			var h := hts[k]
			var gx := (hts[j * N + mini(i + 1, N - 1)] - hts[j * N + maxi(i - 1, 0)]) / (2.0 * CELL)
			var gz := (hts[mini(j + 1, N - 1) * N + i] - hts[maxi(j - 1, 0) * N + i]) / (2.0 * CELL)
			var slope := Vector2(gx, gz).length()
			var e := h - zero
			var wv := water[k]
			if sea > -1.0e5:
				wv = maxf(wv, 1.0 - smoothstep(sea - 0.6, sea + 0.4, h))
			var fl := floorness[k]
			if sea > -1.0e5:
				# A coastal zone: any low, gentle ground is plain (paddies), not just the features' floors.
				fl = maxf(fl, (1.0 - smoothstep(30.0, 70.0, e)) * (1.0 - smoothstep(0.03, 0.07, slope)))
			var cl := clear[k]
			var mr := marsh[k]
			var shore := 1.0 - smoothstep(5.0, 9.0, e) if sea > -1.0e5 else 0.0  # sand and dunes
			var wood := smoothstep(0.42, 0.55, n_wood.get_noise_2d(x, z) + 0.15 * n_forest.get_noise_2d(x, z))
			var hill := smoothstep(0.35, 0.8, 1.0 - fl) * maxf(smoothstep(0.02, 0.06, slope), hill_min)
			var forest := maxf(wood * fl, hill * smoothstep(-0.45, -0.2 - (forest_k - 0.7), n_forest.get_noise_2d(x, z)))
			forest *= 1.0 - smoothstep(treeline - 70.0, treeline + 50.0, e)
			forest *= (1.0 - wv) * (1.0 - cl) * (1.0 - shore) * (1.0 - mr)
			# The black-pine windbreak along the back of the dunes (gaps where the noise says).
			forest = maxf(forest, pine_m[k] * smoothstep(-0.35, -0.1, n_wood.get_noise_2d(x, z)) * (1.0 - wv) * (1.0 - cl) * (1.0 - mr))
			var farm := fl * (1.0 - smoothstep(0.045, 0.08, slope)) * smoothstep(-0.25 - (farm_k - 0.6), -0.05 - (farm_k - 0.6), n_farm.get_noise_2d(x, z))
			farm *= (1.0 - wv) * (1.0 - cl) * (1.0 - shore) * (1.0 - mr) * (1.0 - smoothstep(farm_max - 30.0, farm_max, e))
			farm *= (1.0 - smoothstep(0.3, 0.6, forest)) * (1.0 - dune_m[k])
			for ct in cities:
				if ct[0] is PackedVector2Array:
					if farm > 0.0 and (ct[1] as Rect2).grow(cf1).has_point(Vector2(x, z)):
						farm *= smoothstep(cf0, cf1, _poly_dist(ct[0], Vector2(x, z)))
					continue
				var dv := Vector2(x, z) - (ct[0] as Vector2)
				var dl := dv.length()
				if farm > 0.0 and dl < float(ct[1]) + cf1:
					farm *= smoothstep(cf0, cf1, dl - float(ct[1]) * TERRAIN.town_edge_k(ct[2], dv))
			if forest > 0.5:
				farm = 0.0
			var flat := maxf(farm, maxf(settled[k], cl))
			flat = maxf(flat, maxf(wv, maxf(mr, shore)))
			var o := k * 4
			map[o] = int(clampf(flat, 0.0, 1.0) * 255.0)
			map[o + 1] = int(clampf(farm, 0.0, 1.0) * 255.0)
			map[o + 2] = int(clampf(wv, 0.0, 1.0) * 255.0)
			map[o + 3] = int(clampf(forest, 0.0, 1.0) * 255.0)
	return map


# --- the beach paint -------------------------------------------------------------------

## THE BEACH PAINT ("beach_paint": the bin's path; shaders/beach_ground.gdshaderinc): R sand on the wall's apron and on
## the shore's low flat ground, G rock on every steep slope near the sea (the headlands' cliffs: too sheer for a landing)
## and toward the beach's ends (shingle and boulders where it meets the rock), B wet sand at the waterline.
func _beach_paint() -> void:
	beach.resize(N * N * 4)
	for j in range(1, N - 1):
		var z := _z(j)
		for i in range(1, N - 1):
			var x := _x(i)
			var k := j * N + i
			var h := hts[k]
			if h <= sea - 0.3:
				continue
			var gx := (hts[k + 1] - hts[k - 1]) / (2.0 * CELL)
			var gz := (hts[k + N] - hts[k - N]) / (2.0 * CELL)
			var slope := Vector2(gx, gz).length()
			var e := h - sea
			var sand := maxf(sand_m[k], near_sea[k] * (1.0 - smoothstep(2.5, 5.0, e)) * (1.0 - smoothstep(0.06, 0.12, slope)))
			sand *= 1.0 - settled[k]  # (levelled built-up ground (THE SEAWALL's industrial strip) is no beach)
			var rock := near_sea[k] * smoothstep(0.22, 0.4, slope) * (1.0 - smoothstep(380.0, 500.0, e))
			rock = maxf(rock, sand * near_sea[k] * smoothstep(0.03, 0.1, slope))
			rock = maxf(rock, sand * smoothstep(0.42, 0.6, n_wood.get_noise_2d(x * 1.7, z * 1.7)) * 0.8)
			# (THE WALL'S FOOT, the Developer 2026-11-11: "no sand texture where im looking": the heightmap's envelope under the
			# wall made the cells along its sea face steep, painted rock (pale stones) for 60-90 m out from the concrete; the
			# beach runs right up to the wall. The headlands' rock band (rock_m, past the beach's ends) stays.)
			rock *= 1.0 - wall_foot[k]
			sand = maxf(sand, wall_foot[k])
			rock = maxf(rock, rock_m[k])
			var wet := sand * (1.0 - smoothstep(0.6, 1.4, e))
			var o := k * 4
			beach[o] = int(clampf(sand, 0.0, 1.0) * 255.0)
			beach[o + 1] = int(clampf(rock, 0.0, 1.0) * 255.0)
			beach[o + 2] = int(clampf(wet, 0.0, 1.0) * 255.0)


# --- the seawall ----------------------------------------------------------------------

## A curtain wall (THE SEAWALL, docs/missions/seawall_design.md): "pts" its line, "top" the walkway's height
## (absolute, m), "hw" the walkway's half-width (default 20), "face" the seaward face's run (m, default 18),
## "back" the stepped back's run (default 30), "sea" [x, z] any point on the sea side. "env_hw" / "env_run" (m): the heightmap's
## envelope's crest half-width and run (default hw - 4 and 0.45 of the face's / back's run): a sheer-faced wall wants a
## bare ridge (0 / one cell) so the 31 m grid's interpolation stays inside the concrete. Raised last, over
## everything (a mesh will stand on it: the heights are its envelope for the flight, the lasers and the
## swarm). The ground under it is cleared (no fields, no trees). "apron" (m, optional): the beach in front of
## it: every cell on the sea side whose nearest point is along the wall (not past its ends) is cut down to a
## gentle sand slope, the sea's level at the shore up to that height at the wall's foot (the sand: low ground).
## "headland" (m, optional; THE SEAWALL 2026-11-03, "the sides rocky and impassable as they meet the water"): every
## shore on the sea side past the beach (the wall's ends and beyond) a sheer rock face that high straight out of deep
## water, nothing growing on it: the beach is the only landing.
## Exports wall_c (its middle) and wall_<n> every 1 km along it.
## THE BEACH, SHAPED (THE SEAWALL, the Developer 2026-11-13: "make the beach a bit more interesting and not perfectly flat"): the
## wall's sand apron was one smooth ramp to the sea. Over it: two dune ridges along the shore ~210 and ~345 m off the wall (~10 and
## ~7 m, meandering, broken by blowouts: n_dune), low hummocks behind them, broad swales over the open sand (+-1.5 m, ~400 m: n_mid), and down by the water a berm at the
## top of the swash with a runnel behind it, cusped along the shore (al: m along the wall). All of it fades out at the wall's
## foot (its ram face and the swarm's pile-up stay level, 40-110 m) and at the waterline (where it was). Every feature is a
## few cells across (the grid's 31 m), never a step.
func _beach_shape(x: float, z: float, d: float, ss: float, al: float) -> float:
	var wall_k := smoothstep(40.0, 110.0, d)
	var shore_k := smoothstep(4.0, 30.0, ss)
	if wall_k <= 0.0 or shore_k <= 0.0:
		return 0.0
	# (round 3, the Developer: "too lumpy" but "real actual differences in heights"; GPT: natural dunes are broad, asymmetric and
	# broken, the rest of a beach near flat) a main foredune ~8 m, its long gentle face to the sea (~110 m) and a steeper lee
	# (~45 m), broken along the shore into separate dunes ~700 m apart; a lower ridge behind (~4 m); between and in front the sand
	# near flat (+-0.5 m swales ~750 m across); down by the water a low shelf (the berm's top, ~0.8 m over ~70 m), the foreshore
	# a plane below it.
	var warp := n_mid.get_noise_2d(x * 1.2, z * 1.2) * 60.0
	var c1 := 230.0 + warp
	var u1 := d - c1
	var r1 := exp(-pow(u1 / (95.0 if u1 > 0.0 else 38.0), 2.0))
	var c2 := 420.0 + warp * 0.6
	var u2 := d - c2
	var r2 := exp(-pow(u2 / (65.0 if u2 > 0.0 else 32.0), 2.0))
	var b1 := smoothstep(-0.25, 0.3, n_dune.get_noise_2d(x * 0.18, z * 0.18)) * (0.8 + 0.2 * n_dune.get_noise_2d(x * 0.4 + 77.0, z * 0.4))
	var b2 := smoothstep(-0.1, 0.4, n_dune.get_noise_2d(x * 0.22 + 500.0, z * 0.22))
	var dunes := 14.0 * r1 * b1 + 7.0 * r2 * b2  # (round 4, "real actual differences in heights": ~14 and ~7 m)
	var swale := 0.5 * n_mid.get_noise_2d(x * 1.2 + 300.0, z * 1.2)
	var berm := 0.8 * smoothstep(40.0, 110.0, ss)
	return wall_k * shore_k * (dunes + swale + berm)


func _f_wall(f: Dictionary, _fi: int) -> void:
	var pl := _pl(f["pts"])
	var top := float(f["top"])
	var hw := float(f.get("hw", 20.0))
	var face := float(f.get("face", 18.0))
	var back := float(f.get("back", 30.0))
	var sp := _v2(f["sea"])
	var sgn := 1.0 if _polyline_signed(pl[0], sp) > 0.0 else -1.0  # (+: the sea side)
	var reach := hw + maxf(face, back) + CELL * 2.0
	var total: float = pl[1][pl[1].size() - 1]
	var apron := float(f.get("apron", -1.0))
	if apron > 0.0 and sea > -1.0e5:
		var ra := _cells(pl[2].grow(6000.0))
		for j in range(ra[2], ra[3] + 1):
			var z := _z(j)
			for i in range(ra[0], ra[1] + 1):
				var x := _x(i)
				var p := Vector2(x, z)
				if _polyline_signed(pl[0], p) * sgn <= 0.0:
					continue
				var q := _polyline(pl[0], pl[1], p)
				var al := float(q[1])
				var ends := smoothstep(0.0, 250.0, al) * smoothstep(0.0, 250.0, total - al)
				var k := j * N + i
				var hl := (1.0 - ends) * float(f.get("headland", 0.0))
				var ss := shore_s[k]
				if hl > 0.0 and ss < 900.0:
					if ss > 0.0:
						var face_h := sea + hl * smoothstep(-5.0, 55.0, ss) + n_mid.get_noise_2d(x * 3.0, z * 3.0) * 10.0 * smoothstep(20.0, 80.0, ss)
						hts[k] = maxf(hts[k], lerpf(hts[k], face_h, 1.0 - ends))
						clear[k] = maxf(clear[k], (1.0 - ends) * (1.0 - smoothstep(250.0, 400.0, ss)))  # (bare rock: no trees on the face)
						floorness[k] = 0.0
						rock_m[k] = maxf(rock_m[k], (1.0 - ends) * (1.0 - smoothstep(220.0, 380.0, ss)))
					elif ss > -120.0:
						hts[k] = minf(hts[k], lerpf(hts[k], sea - 16.0 - 10.0 * smoothstep(0.0, 120.0, -ss), 1.0 - ends))  # (deep water at its foot)
				if ends <= 0.0 or hts[k] <= sea:
					continue
				var d := float(q[0]) - hw - face
				var sand := sea + 0.8 + (apron - 0.8) * clampf(1.0 - d / 2500.0, 0.0, 1.0) + n_dune.get_noise_2d(x, z) * 0.6
				hts[k] = lerpf(hts[k], minf(hts[k], sand) + _beach_shape(x, z, d, ss, al), ends)
				floorness[k] = 0.0
				dune_m[k] = maxf(dune_m[k], ends)  # (sand: never paddies, though it's low and flat)
				sand_m[k] = maxf(sand_m[k], ends)
				clear[k] = maxf(clear[k], ends)  # (no trees, no fields on the sand)
	var r := _cells(pl[2].grow(reach))
	for j in range(r[2], r[3] + 1):
		var z := _z(j)
		for i in range(r[0], r[1] + 1):
			var x := _x(i)
			var p := Vector2(x, z)
			var q := _polyline(pl[0], pl[1], p)
			var d := float(q[0])
			if d > reach:
				continue
			var seaward := _polyline_signed(pl[0], p) * sgn > 0.0
			# (the envelope: a crest 4 m narrower than the walkway, faces at 0.45 of the mesh's run, so the 31 m grid's
			# interpolation never shows through the concrete: "the wall also has ground textures on it", 2026-11-03)
			var run := float(f.get("env_run", (face if seaward else back) * 0.45))
			var t := 1.0 - clampf((d - float(f.get("env_hw", hw - 4.0))) / maxf(run, 1.0), 0.0, 1.0)
			var k := j * N + i
			hts[k] = maxf(hts[k], lerpf(hts[k], float(f.get("env_top", top - 0.8)), t))  # (0.8 m under the walkway: the terrain's smoothing never pokes through the mesh)
			clear[k] = maxf(clear[k], 1.0 - clampf((d - hw - run) / CELL, 0.0, 1.0))
	# THE WALL'S FOOT (the beach paint: sand right up to the sea face, the envelope's run and three cells past it) and, with
	# "land_band" (m), THE LAND BAND (the Developer 2026-11-11: "at this point have the base of the wall not be farmland, it
	# doesnt make sense"): the ground behind the wall that far back from its back face cleared (no fields, no woods: the
	# settled ground; Terrain._build_town_ground lays its concrete apron and urban lots), faded out over its last 40%; both
	# along the wall, not past its ends (the headlands and the mountains).
	var foot := hw + float(f.get("env_run", maxf(face, 1.0) * 0.45)) + CELL * 3.0
	var band := float(f.get("land_band", 0.0))
	var rb := _cells(pl[2].grow(maxf(foot, hw + band) + CELL))
	for j in range(rb[2], rb[3] + 1):
		var z := _z(j)
		for i in range(rb[0], rb[1] + 1):
			var x := _x(i)
			var p := Vector2(x, z)
			var q := _polyline(pl[0], pl[1], p)
			var d := float(q[0])
			if d > maxf(foot, hw + band):
				continue
			var al := float(q[1])
			var ends := smoothstep(0.0, 250.0, al) * smoothstep(0.0, 250.0, total - al)
			if ends <= 0.0:
				continue
			var k := j * N + i
			if _polyline_signed(pl[0], p) * sgn > 0.0:
				if d < foot:
					wall_foot[k] = maxf(wall_foot[k], ends)
			elif band > 0.0:
				clear[k] = maxf(clear[k], ends * (1.0 - smoothstep(band * 0.6, band, d - hw)))
	_export("wall_c", _along(pl, total * 0.5), "wall", {"top": top})
	var n := 0
	var at := 500.0
	while at < total:
		_export("wall_%d" % n, _along(pl, at), "wall", {"top": top})
		n += 1
		at += 1000.0


# --- named points ----------------------------------------------------------------------

func _export(name: String, p: Vector2, role: String, extra: Dictionary) -> void:
	var d := {"x": snappedf(p.x, 0.1), "z": snappedf(p.y, 0.1), "role": role, "auto": true}
	d.merge(extra)
	points[name] = d


## Every named point checked against the finished ground: places that must be dry land (starts,
## fronts, posts, Laser-class sites, extraction) warn if they're in the water; landing beaches
## warn if their "sea" spawn isn't under the sea.
func _check_points() -> void:
	var all: Dictionary = points.duplicate()
	all.merge(zd.get("waypoints", {}), true)
	var dry := ["start", "front", "resupply", "laser", "extract", "overwatch", "town", "help"]
	for name in all:
		var w: Dictionary = all[name]
		var role := String(w.get("role", ""))
		var p := Vector2(float(w["x"]), float(w["z"]))
		var h := _h_at(p)
		if dry.has(role) and sea > -1.0e5 and h < sea + 1.0:
			warnings.append("point %s (%s) is in the water (ground %.1f m)" % [name, role, h])
		if role == "landing" and w.has("sea"):
			var sp := _v2(w["sea"])
			if _h_at(sp) > sea - 4.0:
				warnings.append("landing %s: its sea spawn %s is only %.1f m deep" % [name, sp, sea - _h_at(sp)])
		print("  point %-16s %-10s (%7.0f, %7.0f) ground %6.1f m" % [name, role, p.x, p.y, h])


# --- helpers ---------------------------------------------------------------------------

func _x(i: int) -> float:
	return -HALF + SIZE * i / (N - 1)


func _z(j: int) -> float:
	return -HALF + SIZE * j / (N - 1)


func _v2(a) -> Vector2:
	return Vector2(float(a[0]), float(a[1]))


## The cell range [i0, i1, j0, j1] a world rect covers (clamped to the map).
func _cells(r: Rect2) -> Array:
	return [clampi(floori((r.position.x + HALF) / CELL), 0, N - 1), clampi(ceili((r.end.x + HALF) / CELL), 0, N - 1),
		clampi(floori((r.position.y + HALF) / CELL), 0, N - 1), clampi(ceili((r.end.y + HALF) / CELL), 0, N - 1)]


## The current height at a world point (bilinear).
func _h_at(p: Vector2) -> float:
	var fx := clampf((p.x + HALF) / CELL, 0.0, N - 1.001)
	var fz := clampf((p.y + HALF) / CELL, 0.0, N - 1.001)
	var i := int(fx)
	var j := int(fz)
	var k := j * N + i
	return lerpf(lerpf(hts[k], hts[k + 1], fx - i), lerpf(hts[k + N], hts[k + N + 1], fx - i), fz - j)


## [points, cumulative lengths, bounding rect] of a JSON polyline.
func _pl(a: Array) -> Array:
	var pts := PackedVector2Array()
	for p in a:
		pts.append(Vector2(float(p[0]), float(p[1])))
	var cum := PackedFloat32Array([0.0])
	var bb := Rect2(pts[0], Vector2.ZERO)
	for i in range(1, pts.size()):
		bb = bb.expand(pts[i])
		cum.append(cum[i - 1] + pts[i].distance_to(pts[i - 1]))
	return [pts, cum, bb]


## An area: "rect" [x0, z0, x1, z1] or "c" + "r". [kind, bounding rect, data].
func _area(f: Dictionary) -> Array:
	if f.has("rect"):
		var a: Array = f["rect"]
		return ["rect", Rect2(float(a[0]), float(a[1]), float(a[2]) - float(a[0]), float(a[3]) - float(a[1])), a]
	var c := _v2(f["c"])
	return ["circle", Rect2(c, Vector2.ZERO).grow(float(f["r"])), [c, float(f["r"])]]


## Metres inside an area (< 0 outside).
func _area_in(area: Array, x: float, z: float) -> float:
	if area[0] == "rect":
		var a: Array = area[2]
		return minf(minf(x - float(a[0]), float(a[2]) - x), minf(z - float(a[1]), float(a[3]) - z))
	return float(area[2][1]) - Vector2(x, z).distance_to(area[2][0])


func _noise(n: FastNoiseLite, s: int, f: float, oct: int, type: int) -> void:
	n.seed = s
	n.frequency = f
	n.fractal_octaves = oct
	n.fractal_type = type


## 0 on the floor, 1 at `side` m out (as gen_zone's ramp, scaled).
func _ramp(d: float, side: float) -> float:
	var t := smoothstep(-150.0, side, d)
	return t * t * (1.6 - 0.6 * t)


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


## Signed distance to a polyline: + on its left (looking along it), - on its right.
func _polyline_signed(pts: PackedVector2Array, p: Vector2) -> float:
	var best := INF
	var sgn := 1.0
	for i in pts.size() - 1:
		var a := pts[i]
		var ab := pts[i + 1] - a
		var t := clampf((p - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
		var d := p.distance_to(a + ab * t)
		if d < best - 0.001:
			best = d
			var cr := ab.x * (p.y - a.y) - ab.y * (p.x - a.x)
			if t <= 0.0 or t >= 1.0:
				# Off a segment's end (at a corner): judge by the corner's bisector, or a convex
				# corner flips the side.
				var nb := pts[i - 1] if t <= 0.0 and i > 0 else (pts[i + 2] if t >= 1.0 and i + 2 < pts.size() else Vector2.INF)
				if nb != Vector2.INF:
					var corner := a if t <= 0.0 else pts[i + 1]
					var d1 := (corner - (nb if t <= 0.0 else a)).normalized()
					var d2 := ((pts[i + 1] if t <= 0.0 else nb) - corner).normalized()
					var dir := (d1 + d2)
					cr = dir.x * (p.y - corner.y) - dir.y * (p.x - corner.x)
			sgn = 1.0 if cr >= 0.0 else -1.0
	return best * sgn


func _rect_out(x: float, z: float, r: Array) -> float:
	var dx := maxf(maxf(float(r[0]) - x, x - float(r[2])), 0.0)
	var dz := maxf(maxf(float(r[1]) - z, z - float(r[3])), 0.0)
	return Vector2(dx, dz).length()
