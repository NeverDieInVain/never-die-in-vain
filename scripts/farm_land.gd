class_name FarmLand
## FARM FIELDS (part of GROUND PAINTERLY: shaders/farm_land.gdshaderinc paints them, this is the same
## layout on the CPU): which part of the land is farmed, and how.
##
## The zone map's farmland (its G: the valley floors, the coastal strip) is where fields CAN be. Only
## part of it is farmed (FARM_SHARE): a district score baked once per zone (bake()) picks the farming
## districts: near the villages and the farmsteads, the roads and the water, on flat low ground, in big
## clusters (a ~2 km noise). The rest of the farmland is meadow, scrub and wild grass, with a fringe of
## fallow plots (old boundaries gone to grass) between the two.
## Inside a district the plots: blocks of 430 m (the micro-relief's farm tracks run along their edges:
## Terrain.micro), each turned a little, cut into columns of uneven width and each column into rows of
## its own (a brick layout, never a grid); a share of them warped (curved, skewed edges) or split by a
## slanting line into a trapezoid and a wedge (PLOT_IRREG). Estates (a few adjacent columns) farm alike:
## paddies on the low wet ground (PADDY_SHARE of the farmland), elsewhere the estate's crop (USE).
##
## Deterministic and identical on every machine (integer hashes, the zone's data, the farmsteads):
## nothing is networked, and the CPU's Terrain.height is untouched (paint and cosmetic props only).
##
## THE QUERY for anything placed on the ground (scattered rocks, fences, clutter...): landuse_at(x, z)
## -> OPEN (not farmland: meadow, scrub, forest, water, villages, the corridor), FALLOW (an old plot gone
## to grass), FIELD (a farmed dry plot: crop, ploughed, stubble, pasture), PADDY, EDGE (within ~2.5 m of
## a farmed or fallow plot's boundary: dikes, hedgerows, ditches), TRACK (a farm track and its ditches).
## is_field(x, z): FIELD or PADDY (keep things off them). Valid once the zone and its props are loaded
## (the bake uses the farmsteads: it runs on the first call); ~10 us a call.

## THE TUNABLE: the share of the zone's farmland (its map's G) that is farmed. 0: no fields at all,
## 1: every bit of it (the old patchwork: too much).
const FARM_SHARE := 0.42
## The paddies' share of the farmed land (the Developer: a minority, ~20-30%, on the low flat ground by
## water, in blocks).
const PADDY_SHARE := 0.25
## ~The share of plots that aren't rectangles (warped, or split into a trapezoid and a wedge).
const PLOT_IRREG := 0.38
## The dry estates' crops (relative shares): green crop (vegetables, young grain), ploughed earth, ripe
## gold, hay / stubble, pasture.
const USE := {"green": 0.42, "plough": 0.16, "gold": 0.08, "hay": 0.08, "pasture": 0.26}
## The fallow fringe: plots this far under the district's threshold are fallow (old edges, rough grass).
const FALLOW_BAND := 0.06

const OPEN := 0
const FALLOW := 1
const FIELD := 2
const PADDY := 3
const EDGE := 4
const TRACK := 5

# Plot uses (the shader's too).
const U_PADDY := 0
const U_GREEN := 1
const U_PLOUGH := 2
const U_GOLD := 3
const U_HAY := 4
const U_PASTURE := 5

const BLOCK := 430.0  # (Terrain.micro's farm tracks: keep the two the same)
const M := 257  # the bake: 257 x 257 cells of 125 m
const ST := 4

static var texture: ImageTexture  # R district score, G paddy fit, B near a settlement, A 255 (nearest)
static var threshold := 0.5  # the district score a plot needs (FARM_SHARE)
static var paddy_threshold := 0.6
static var _lu := PackedByteArray()
static var _key := ""
static var _with_farms := false
static var report := ""


## The shader's parameters (farm_land.gdshaderinc): x the district threshold, y the paddies', z the
## irregular share, w the fallow band; and the dry crops' cumulative shares.
static func params() -> Array:
	var tot: float = USE["green"] + USE["plough"] + USE["gold"] + USE["hay"] + USE["pasture"]
	var c1: float = USE["green"] / tot
	var c2: float = c1 + USE["plough"] / tot
	var c3: float = c2 + USE["gold"] / tot
	var c4: float = c3 + USE["hay"] / tot
	return [Vector4(threshold, paddy_threshold, PLOT_IRREG, FALLOW_BAND), Vector4(c1, c2, c3, c4)]


static var _k := Vector4(-1.0, 0.0, 0.0, 0.0)


static func _shares() -> Vector4:
	if _k.x < 0.0:
		_k = params()[1]
	return _k


static func active() -> bool:
	return not Terrain.zone_map.is_empty() and FARM_SHARE > 0.0


# --- the hashes (farm_land.gdshaderinc fl_h / fl_vn: keep identical) -----------------------------

const _MASK := 0xFFFFFFFF


static func _mul(a: int, b: int) -> int:  # (a * b) mod 2^32, a and b 32-bit unsigned
	return ((a * (b & 0xFFFF)) + (((a * (b >> 16)) & 0xFFFF) << 16)) & _MASK


static func h(x: int, y: int, s: int) -> float:
	var v := _mul(x & _MASK, 0x8da6b343) ^ _mul(y & _MASK, 0xd8163841) ^ _mul(s & _MASK, 0xcb1ab31f)
	v ^= v >> 16
	v = _mul(v, 0x7feb352d)
	v ^= v >> 15
	v = _mul(v, 0x846ca68b)
	v ^= v >> 16
	return float(v >> 8) / 16777216.0


static func vn(px: float, pz: float, s: int) -> float:
	var ix := floorf(px)
	var iz := floorf(pz)
	var fx := px - ix
	var fz := pz - iz
	fx = fx * fx * (3.0 - 2.0 * fx)
	fz = fz * fz * (3.0 - 2.0 * fz)
	var cx := int(ix)
	var cz := int(iz)
	var a := lerpf(h(cx, cz, s), h(cx + 1, cz, s), fx)
	var b := lerpf(h(cx, cz + 1, s), h(cx + 1, cz + 1, s), fx)
	return lerpf(a, b, fz)


# --- the plot at a point (farm_land.gdshaderinc fl_plot: keep identical) -------------------------

## The plot under (x, z): a Dictionary {state (OPEN / FALLOW / FIELD), use (U_*), c (its centre, world),
## ang (the block's turn), lo, hi (its rectangle in the block's frame), q (the point in that frame),
## edge (m to its nearest boundary, the split line too), key (Vector3i: unique per plot), bk, i, j,
## half, S (district score), track (m to the block's edge: the farm track's centre line)}.
static func plot(x: float, z: float) -> Dictionary:
	var bcx := floori(x / BLOCK)
	var bcz := floori(z / BLOCK)
	var bk := bcx * 7919 + bcz * 104729
	var hb1 := h(bcx, bcz, 1)
	var hb2 := h(bcx, bcz, 2)
	var a := (hb1 - 0.5) * 0.5
	var ca := cos(a)
	var sa := sin(a)
	var qx := ca * x - sa * z
	var qz := sa * x + ca * z
	var wk := smoothstep(0.62 - 0.5 * PLOT_IRREG, 0.78 - 0.5 * PLOT_IRREG, vn(x / 700.0 + 2.3, z / 700.0 + 2.3, 3))
	if wk > 0.0:
		var wx := (vn(qx / 95.0, qz / 95.0, 4) - 0.5) * 18.0 * wk
		var wz := (vn(qx / 95.0 + 5.7, qz / 95.0 + 5.7, 5) - 0.5) * 26.0 * wk
		qx += wx
		qz += wz
	var r := _cell(qx, qz, bcx, bcz, bk)
	var i: int = r[0]
	var j: int = r[1]
	var lo: Vector2 = r[2]
	var hi: Vector2 = r[3]
	var size := hi - lo
	var fx := (qx - lo.x) / size.x
	var fz := (qz - lo.y) / size.y
	var s0 := bk * 16
	var half := 0
	var split_m := 1.0e3
	if h(i, j, s0 + 11) < PLOT_IRREG * 0.5:
		var ang := (h(i, j, s0 + 12) - 0.5) * 2.2
		var ox := (h(i, j, s0 + 13) - 0.5) * 0.4
		var oz := (h(i, j, s0 + 14) - 0.5) * 0.4
		var s := ((fx - 0.5 - ox) * size.x) * cos(ang) + ((fz - 0.5 - oz) * size.y) * sin(ang)
		split_m = absf(s)
		half = 1 if s > 0.0 else 0
	var cq := (lo + hi) * 0.5
	var c := Vector2(ca * cq.x + sa * cq.y, -sa * cq.x + ca * cq.y)
	var st := _state(c, i, j * 2 + half, s0)
	var ex := minf(fx, 1.0 - fx) * size.x
	var ez := minf(fz, 1.0 - fz) * size.y
	var bx := x / BLOCK - floorf(x / BLOCK)
	var bz := z / BLOCK - floorf(z / BLOCK)
	return {"state": st[0], "use": st[1], "S": st[2], "c": c, "ang": a, "lo": lo, "hi": hi, "q": Vector2(qx, qz),
		"edge": minf(minf(ex, ez), split_m), "key": Vector3i(bk, i, j * 2 + half), "bk": bk, "i": i, "j": j, "half": half,
		"track": minf(minf(bx, 1.0 - bx), minf(bz, 1.0 - bz)) * BLOCK}


## The column and row (brick layout) holding the block-frame point (qx, qz): [i, j, lo, hi].
static func _cell(qx: float, qz: float, bcx: int, bcz: int, bk: int) -> Array:
	var sx := 32.0 + 34.0 * h(bcx, bcz, 2)
	var sy := 60.0 + 70.0 * h(bcx, bcz, 6)
	var s0 := bk * 16
	var i := floori(qx / sx)
	var x0 := (i + 0.4 * (h(i, 0, s0 + 7) - 0.5)) * sx
	if qx < x0:
		i -= 1
	else:
		var x1 := (i + 1 + 0.4 * (h(i + 1, 0, s0 + 7) - 0.5)) * sx
		if qx >= x1:
			i += 1
	x0 = (i + 0.4 * (h(i, 0, s0 + 7) - 0.5)) * sx
	var x1b := (i + 1 + 0.4 * (h(i + 1, 0, s0 + 7) - 0.5)) * sx
	var syi := sy * (0.75 + 0.5 * h(i, 0, s0 + 8))
	var oy := h(i, 0, s0 + 9) * syi
	var j := floori((qz - oy) / syi)
	var y0 := oy + (j + 0.4 * (h(i, j, s0 + 10) - 0.5)) * syi
	if qz < y0:
		j -= 1
	else:
		var y1 := oy + (j + 1 + 0.4 * (h(i, j + 1, s0 + 10) - 0.5)) * syi
		if qz >= y1:
			j += 1
	y0 = oy + (j + 0.4 * (h(i, j, s0 + 10) - 0.5)) * syi
	var y1b := oy + (j + 1 + 0.4 * (h(i, j + 1, s0 + 10) - 0.5)) * syi
	return [i, j, Vector2(x0, y0), Vector2(x1b, y1b)]


## A plot's state and use from its centre (world) and its key: [state, use, district score].
static func _state(c: Vector2, i: int, jh: int, s0: int) -> Array:
	var g := Terrain.zone_map[_zk(c) + 1]
	var t := _texel(c)
	var S := _lu[t] / 255.0
	var P := _lu[t + 1] / 255.0
	if g < 128:
		return [OPEN, U_GREEN, S]
	var score := S + 0.07 * (h(i, jh, s0 + 3) - 0.5)
	var state := FIELD if score >= threshold else (FALLOW if score >= threshold - FALLOW_BAND else OPEN)
	# The estate: a few adjacent columns, ~230 m of rows.
	var ei := floori((i + floorf(h(0, 0, s0 + 1) * 3.0)) / 3.0)
	var ej := floori(c.y / 230.0)
	var he := h(ei, ej, s0 + 4)
	var use := U_GREEN
	if P + 0.3 * (he - 0.5) >= paddy_threshold and h(i, jh, s0 + 15) >= 0.12:
		use = U_PADDY
	else:
		var u := h(ei, ej, s0 + 5) if h(i, jh, s0 + 16) >= 0.3 else h(i, jh, s0 + 17)
		var k := _shares()
		use = U_GREEN if u < k.x else (U_PLOUGH if u < k.y else (U_GOLD if u < k.z else (U_HAY if u < k.w else U_PASTURE)))
	return [state, use, S]


static func _zk(c: Vector2) -> int:
	var i := clampi(roundi((c.x + Terrain.HALF) / Terrain.CELL), 0, Terrain.N - 1)
	var j := clampi(roundi((c.y + Terrain.HALF) / Terrain.CELL), 0, Terrain.N - 1)
	return (j * Terrain.N + i) * 4


static func _texel(c: Vector2) -> int:
	var cs := Terrain.CELL * ST
	var i := clampi(roundi((c.x + Terrain.HALF) / cs), 0, M - 1)
	var j := clampi(roundi((c.y + Terrain.HALF) / cs), 0, M - 1)
	return (j * M + i) * 4


## The district score at a point, bilinear (the tracks' on / off: shader fl_district).
static func district(x: float, z: float) -> float:
	var cs := Terrain.CELL * ST
	var fx := clampf((x + Terrain.HALF) / cs, 0.0, M - 1.001)
	var fz := clampf((z + Terrain.HALF) / cs, 0.0, M - 1.001)
	var i := int(fx)
	var j := int(fz)
	var tx := fx - i
	var tz := fz - j
	var k := (j * M + i) * 4
	var a := lerpf(_lu[k], _lu[k + 4], tx)
	var b := lerpf(_lu[k + M * 4], _lu[k + M * 4 + 4], tx)
	return lerpf(a, b, tz) / 255.0


# --- the query ------------------------------------------------------------------------------------

## What the ground at (x, z) is farmed as: OPEN, FALLOW, FIELD, PADDY, EDGE or TRACK (see the top).
static func landuse_at(x: float, z: float) -> int:
	if not ensure():
		return OPEN
	var zc := Terrain.zone_at(x, z)
	if zc.g < 0.3 or zc.b > 0.3 or zc.a > 0.5:
		return OPEN
	var pl := plot(x, z)
	var tr: float = pl["track"]
	if tr < 6.5 and district(x, z) >= threshold - 0.16:
		return TRACK
	var st: int = pl["state"]
	if st == OPEN:
		return OPEN
	if float(pl["edge"]) < 2.5:
		return EDGE
	if st == FALLOW:
		return FALLOW
	return PADDY if int(pl["use"]) == U_PADDY else FIELD


## The baked land use's bytes (the build cache's keys: what GroundDetail / FarmItems read of it).
static func lu_bytes() -> PackedByteArray:
	return _lu


## A farmed plot (crop, ploughed, stubble, pasture or paddy): keep scattered things off it.
static func is_field(x: float, z: float) -> bool:
	var k := landuse_at(x, z)
	return k == FIELD or k == PADDY


# --- the bake -------------------------------------------------------------------------------------

## Bake the zone's land use if it isn't (once per zone; after the props, for the farmsteads). False on
## a zone without a map (the corridor) or with FARM_SHARE 0.
static func ensure() -> bool:
	if not active():
		return false
	if OS.get_thread_caller_id() != OS.get_main_thread_id():
		return not _lu.is_empty()  # (a loading worker reads the bake the main thread made before it started)
	var farms_now: bool = Game.props != null and not Game.props.farmsteads.is_empty()
	var key := "%s|%d|%s" % [Terrain.zone, Terrain.loaded_version, FrontBand.key()]  # (THE FRONT: the districts yield to it)
	if key == _key and (_with_farms or not farms_now):
		return true
	_key = key
	_with_farms = farms_now
	bake()
	return true


## The land use, from the zone (heights, map, villages, main road) and its farmsteads: 257 x 257 cells
## of 125 m. R the district score: how much a farming district wants this ground (big ~2 km clusters,
## near the villages and the farmsteads, the roads, the water, flat and low); G the paddy fit (the flat
## low valley floor by water); B near a settlement. Then the thresholds that give FARM_SHARE and
## PADDY_SHARE, measured over the zone's own plots.
static func bake() -> void:
	FrontBand.ensure()
	# The build cache (BuildCache): the same zone, front and farmsteads give the same bake, byte for byte.
	var t0 := Time.get_ticks_msec()
	var key := ""
	if BuildCache.enabled():
		key = BuildCache.digest(BuildCache.code_key("farm_land", CODE, ["res://scripts/farm_land.gd", "res://scripts/front_band.gd", "res://scripts/terrain.gd"]) + [
			Terrain.zone, Terrain.loaded_version, Terrain.heights, Terrain.zone_map, Terrain.zone_data, Terrain.sea_level, Terrain.road_a1, Terrain.road_p1,
			Terrain.road_a2, Terrain.road_p2, Terrain.road_ph, Terrain.road_x0, Game.props.farmsteads if Game.props != null else [],
			FrontBand.has, FrontBand.pts, FrontBand.cum, FrontBand.fwd, FrontBand.trench])
		var d := BuildCache.fetch("farm_land", key)
		if d.get("lu") is PackedByteArray and (d["lu"] as PackedByteArray).size() == M * M * 4:
			_lu = d["lu"]
			threshold = float(d["threshold"])
			paddy_threshold = float(d["paddy_threshold"])
			report = String(d["report"])
			texture = ImageTexture.create_from_image(Image.create_from_data(M, M, false, Image.FORMAT_RGBA8, _lu))
			LogBatch.out("FARM FIELDS %s: land use from the build cache in %d ms: %s" % [Terrain.zone, Time.get_ticks_msec() - t0, report])
			return
	_bake()
	if key != "":
		BuildCache.store("farm_land", key, {"lu": _lu, "threshold": threshold, "paddy_threshold": paddy_threshold, "report": report})


## The build cache's key (BuildCache): bump when the bake's output changes.
const CODE := 1


static func _bake() -> void:
	var t0 := Time.get_ticks_msec()
	var hts: PackedFloat32Array = Terrain.heights
	var zm: PackedByteArray = Terrain.zone_map
	var n := Terrain.N
	var h0 := PackedFloat32Array()
	h0.resize(M * M)
	var dw := PackedFloat32Array()  # m to water
	dw.resize(M * M)
	var hw := PackedFloat32Array()  # that water's height
	hw.resize(M * M)
	var dv := PackedFloat32Array()  # m to a village, settled ground or a farmstead
	dv.resize(M * M)
	var big := 1.0e7
	var lows: Array = []
	for j in M:
		for i in M:
			var c := j * M + i
			var k := (j * ST) * n + i * ST
			h0[c] = hts[k]
			if (c % 97) == 0:
				lows.append(hts[k])
			var water := zm[k * 4 + 2] > 120
			var settled := zm[k * 4] > 150 and zm[k * 4 + 1] < 60 and zm[k * 4 + 3] < 60
			dw[c] = 0.0 if water else big
			hw[c] = hts[k] if water else 0.0
			dv[c] = 0.0 if settled else big
	var cs := Terrain.CELL * ST
	var seeds: Array[Vector2] = []
	for v in Terrain.zone_data.get("villages", []):
		seeds.append(Vector2(float(v["x"]), float(v["z"])))
	for f in Terrain.zone_data.get("features", []):
		if f is Dictionary and String(f.get("type", "")) == "town":
			seeds.append(Vector2(float(f["c"][0]), float(f["c"][1])))
	if Game.props != null:
		for f in Game.props.farmsteads:
			seeds.append(f)
	for q in seeds:
		var vi := clampi(roundi((q.x + Terrain.HALF) / cs), 0, M - 1)
		var vj := clampi(roundi((q.y + Terrain.HALF) / cs), 0, M - 1)
		dv[vj * M + vi] = 0.0
	var sea := Terrain.has_sea()
	var no_water := true
	for c in M * M:
		if dw[c] == 0.0:
			no_water = false
			break
	lows.sort()
	var low_ref: float = lows[lows.size() / 10] if not lows.is_empty() else 0.0
	# Chamfer distance transforms (forward and back), the water's height carried with its distance.
	# (the border cells skipped: they keep their own; the neighbours as index steps, inlined: it's hot)
	var s1 := cs
	var s2 := cs * 1.4142
	for pass_i in 2:
		var sg := 1 if pass_i == 0 else -1
		var nb := PackedInt32Array([-(M + 1) * sg, -M * sg, -(M - 1) * sg, -sg])
		var st := PackedFloat32Array([s2, s1, s2, s1])
		for jj0 in range(1, M - 1):
			var j := jj0 if pass_i == 0 else M - 1 - jj0
			for ii0 in range(1, M - 1):
				var c: int = j * M + (ii0 if pass_i == 0 else M - 1 - ii0)
				var bw := dw[c]
				var bh := hw[c]
				var bv := dv[c]
				for k in 4:
					var cc := c + nb[k]
					var d := dw[cc] + st[k]
					if d < bw:
						bw = d
						bh = hw[cc]
					d = dv[cc] + st[k]
					if d < bv:
						bv = d
				dw[c] = bw
				hw[c] = bh
				dv[c] = bv
	# The farmsteads farm the land round them (each a district's heart).
	var fb := PackedFloat32Array()
	fb.resize(M * M)
	if Game.props != null:
		for f in Game.props.farmsteads:
			var fi := roundi((f.x + Terrain.HALF) / cs)
			var fj := roundi((f.y + Terrain.HALF) / cs)
			for j in range(maxi(fj - 7, 0), mini(fj + 8, M)):
				for i in range(maxi(fi - 7, 0), mini(fi + 8, M)):
					var d := Vector2(i * cs - Terrain.HALF - f.x, j * cs - Terrain.HALF - f.y).length()
					fb[j * M + i] = maxf(fb[j * M + i], 1.0 - smoothstep(250.0, 850.0, d))
	var nz := FastNoiseLite.new()
	nz.noise_type = FastNoiseLite.TYPE_VALUE_CUBIC
	nz.seed = int(Terrain.zone_data.get("seed", 1))
	nz.fractal_type = FastNoiseLite.FRACTAL_NONE
	nz.frequency = 1.0
	var rz := Vector2(-1.0e9, 1.0e9)
	if Terrain.zone_data.get("road_z") is Array:
		rz = Vector2(float(Terrain.zone_data["road_z"][0]), float(Terrain.zone_data["road_z"][1]))
	_lu.resize(M * M * 4)
	for j in M:
		for i in M:
			var c := j * M + i
			var x := i * cs - Terrain.HALF
			var z := j * cs - Terrain.HALF
			var hx := h0[j * M + mini(i + 1, M - 1)] - h0[j * M + maxi(i - 1, 0)]
			var hz := h0[mini(j + 1, M - 1) * M + i] - h0[maxi(j - 1, 0) * M + i]
			var slope := Vector2(hx, hz).length() / (2.0 * cs)
			var above := h0[c] - (low_ref if no_water else hw[c])
			if sea and h0[c] < Terrain.sea_level + 1.0:
				above = 999.0  # (the sea isn't a paddy)
			var near_w := 1.0 if no_water else 1.0 - smoothstep(1500.0, 3500.0, dw[c])
			var flat := 1.0 - smoothstep(0.03, 0.09, slope)
			var low := 1.0 - smoothstep(8.0, 70.0, above)
			var settle := 1.0 - smoothstep(250.0, 1600.0, dv[c])
			var road := 0.0
			if z > rz.x and z < rz.y:
				road = 1.0 - smoothstep(150.0, 1400.0, absf(x - Terrain.road_x(z)))
			# The districts: a ~2 km clustering (two octaves), pulled toward the settlements and the
			# roads, the flat low ground.
			var cl := (nz.get_noise_2d(x / 2800.0 + 11.3, z / 2800.0 + 4.1) * 0.75 + nz.get_noise_2d(x / 950.0 + 103.7, z / 950.0 + 9.2) * 0.25) * 0.5 + 0.5
			var S := clampf(0.66 * cl + 0.16 * settle + 0.04 * road + 0.05 * flat + 0.05 * low * near_w + 0.28 * fb[c], 0.0, 1.0)
			# THE FRONT (scripts/front_band.gd): nobody farms the band; the fields go fallow toward it
			var fwar := FrontBand.war(Vector2(x, z)) if zm[((j * ST) * n + i * ST) * 4 + 1] > 60 else 0.0  # (only the farmland's matters)
			if fwar > 0.0:
				S *= 1.0 - smoothstep(0.08, 0.45, fwar)
			var paddy := (1.0 - smoothstep(4.0, 16.0, above)) * flat * near_w
			paddy = clampf(paddy * (0.85 + 0.15 * (nz.get_noise_2d(x / 600.0 + 51.0, z / 600.0 - 7.0) + 1.0)), 0.0, 1.0)
			_lu[c * 4] = clampi(roundi(S * 255.0), 0, 255)
			_lu[c * 4 + 1] = clampi(roundi(paddy * 255.0), 0, 255)
			_lu[c * 4 + 2] = clampi(roundi(settle * 255.0), 0, 255)
			_lu[c * 4 + 3] = 255
	var t1 := Time.get_ticks_msec()
	# The thresholds, measured on the zone's own plots: one sample per farmland cell (every 4th of the
	# map's: 125 m), each the plot it falls in (its centre on the farmland).
	var scores := PackedFloat32Array()
	var cells: Array[Vector2] = []
	for j in M:
		for i in M:
			var k := ((j * ST) * n + i * ST) * 4
			if zm[k + 1] < 128:
				continue
			var x := i * cs - Terrain.HALF + (h(i, j, 90) - 0.5) * cs * 0.8
			var z := j * cs - Terrain.HALF + (h(i, j, 91) - 0.5) * cs * 0.8
			cells.append(Vector2(x, z))
	threshold = 2.0
	paddy_threshold = 2.0
	var plots: Array = []
	for q in cells:
		var pl := plot(q.x, q.y)
		var c: Vector2 = pl["c"]
		if Terrain.zone_map[_zk(c) + 1] < 128:
			continue
		var s0: int = int(pl["bk"]) * 16
		var key: Vector3i = pl["key"]
		scores.append(float(pl["S"]) + 0.07 * (h(key.y, key.z, s0 + 3) - 0.5))
		plots.append(pl)
	var farm_cells := scores.size()
	if farm_cells > 0:
		var sorted := scores.duplicate()
		sorted.sort()
		threshold = sorted[clampi(roundi((1.0 - FARM_SHARE) * farm_cells), 0, farm_cells - 1)] if FARM_SHARE < 1.0 else -1.0
	# The paddies: of the farmed samples, PADDY_SHARE (12% of a paddy estate's plots are something else).
	var pv := PackedFloat32Array()
	var farmed := 0
	for idx in plots.size():
		if scores[idx] < threshold:
			continue
		farmed += 1
		var pl: Dictionary = plots[idx]
		var c: Vector2 = pl["c"]
		var t := _texel(c)
		var s0: int = int(pl["bk"]) * 16
		var i: int = pl["i"]
		var ei := floori((i + floorf(h(0, 0, s0 + 1) * 3.0)) / 3.0)
		var ej := floori(c.y / 230.0)
		pv.append(_lu[t + 1] / 255.0 + 0.3 * (h(ei, ej, s0 + 4) - 0.5))
	if not pv.is_empty():
		pv.sort()
		var want := clampf(PADDY_SHARE / 0.88, 0.0, 1.0)
		paddy_threshold = maxf(pv[clampi(roundi((1.0 - want) * pv.size()), 0, pv.size() - 1)], 0.42)
	# The texture (the shader fetches its texels: no filtering).
	texture = ImageTexture.create_from_image(Image.create_from_data(M, M, false, Image.FORMAT_RGBA8, _lu))
	# The report: how much is farmed, of the farmland and of the whole map, and the paddies' share.
	var paddies := 0
	var fallow := 0
	for idx in plots.size():
		if scores[idx] >= threshold:
			var st := _state(plots[idx]["c"], int(plots[idx]["i"]), int((plots[idx]["key"] as Vector3i).z), int(plots[idx]["bk"]) * 16)
			if st[1] == U_PADDY:
				paddies += 1
		elif scores[idx] >= threshold - FALLOW_BAND:
			fallow += 1
	report = "farmed %d%% of the farmland (%.1f%% of the map), fallow %d%%, paddies %d%% of the farmed; thresholds %.3f / %.3f" % [
		roundi(100.0 * farmed / maxf(farm_cells, 1)), 100.0 * farmed / float(M * M), roundi(100.0 * fallow / maxf(farm_cells, 1)),
		roundi(100.0 * paddies / maxf(farmed, 1)), threshold, paddy_threshold]
	LogBatch.out("FARM FIELDS %s: land use baked in %d ms (+%d ms the shares): %s" % [Terrain.zone, t1 - t0, Time.get_ticks_msec() - t1, report])
