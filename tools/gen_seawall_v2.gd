extends SceneTree
## THE SEAWALL's terrain version 2 (docs/terrain_versions.md): the launch hangar's site made to look like a mountainside and
## not a carving. The Developer, 2026-12-06, of the three sharp grey cones on the flat ground under the mouth: "remove these
## and make the terrain look more sensible"; then: "and try to make it stick out less in the mountain side, the mountaisdie
## looks a bit crude and the whole area could do with some work nicening it".
##
##   godot --headless --path . -s tools/gen_seawall_v2.gd [-- --dry]
##
## Reads the zone's own bins (data/zones/seawall_h.bin, seawall_map.bin: never written) and writes a PATCH, not a whole copy:
## data/zones/seawall_v2_patch_h.bin / _map.bin, the window WIN's cells only, and the overlay data/zones/seawall_v2.json
## ({"patch": {"rect", "heights", "map"}}, "micro": {"off": true}: no paddy micro-relief, this zone has none). Terrain.set_zone
## lays the window over the zone's bins as it loads them (Terrain._apply_patch), so a re-bake of the rest of the zone (Shiomi,
## the beach) still shows under it. Re-run this after a re-bake that touches the window (the "tubes" features of seawall.json).
##
## WHAT THE CONES WERE: heightmap, not a drawing fault. The tube site's first apron was a plateau at 300 m (the zone's "tubes
## cutting" flattens, out to x 6715); the later "tubes drop" took it down to a shelf at 150 m with discs 35 m in radius 50 to
## 60 m apart, which reached only to x 6740 and left the old apron's west rim standing between them: three peaks to 273 m.
## Over them the "tubes crag" flattens had stepped the cliff in three level ledges (470, 540, 610) up to a dead-flat top.
##
## THE NEW GROUND (x east, v = z + 13125 across the mouth; m), inside WIN, faded into the zone's own ground over its last
## 100 m (and from 250 m either side of the mouth) and round the gun position at (6900, -13400):
##   THE FOOT: the 150 m shelf rises in a hummocked talus apron to the cliff's foot (~190 m), its line wavering; no cones.
##   THE FACE: a steep rock band from the foot to a shoulder ~400 m (the mouth in it), ledges in it, and over the shoulder
##     the mountain laid back to a ridge ~620 m (+-42, knolls on it): the upper slope catches the light and takes the
##     ground's scree and grass. Away from the mouth the foot line wanders (+-55 m, ~200 m apart), gullies meander down the
##     face and the band widens into the hill's own gentler slope; either side of the mouth a buttress (its foot 14 m further
##     out) so the rock stands at the frame's face and the mouth sits in a recess.
##   THE MOUTH: the cells round it set by hand: under the lip 214 to 278 (the drop's face; the flight's way out clear below
##     the floor at 300), beside it 326 to 352 (up round the frame), over the hall >= 360 (the hall kept under the hill).
##   THE MAP: where the foot was the levelled shelf ("flat", the orange) goes to 0 so the ground's own grass and rock by
##     slope come back, with patches of wood on the gentler talus.

const N := 1025
const CELL := 32000.0 / 1024.0
const HALF := 16000.0
const SITE := Vector2(7000.0, -13125.0)
const WIN := Rect2(6560.0, -13560.0, 820.0, 880.0)  # (x, z, w, h): nothing outside it changes
const FADE := 100.0  # m inside the window's edge over which the new ground fades into the zone's own
const KEEP := [[Vector2(6900.0, -13400.0), 60.0]]  # (the zone's defence position: its pad (18 m, its edge 35) as it is)
const OUT_H := "res://data/zones/seawall_v2_patch_h.bin"
const OUT_M := "res://data/zones/seawall_v2_patch_map.bin"


func _init() -> void:
	var dry := "--dry" in OS.get_cmdline_user_args()
	var h1 := _load_f32("res://data/zones/seawall_h.bin")
	var m1 := _load_bytes("res://data/zones/seawall_map.bin")
	if h1.size() != N * N or m1.size() != N * N * 4:
		push_error("gen_seawall_v2: the zone's bins are missing or the wrong size")
		quit(1)
		return
	var h := h1.duplicate()
	var m := m1.duplicate()
	var i0 := int(ceil((WIN.position.x + HALF) / CELL))
	var i1 := int(floor((WIN.end.x + HALF) / CELL))
	var j0 := int(ceil((WIN.position.y + HALF) / CELL))
	var j1 := int(floor((WIN.end.y + HALF) / CELL))
	var changed := 0
	var dmax := 0.0
	var dmin := 0.0
	var bx0 := INF
	var bx1 := -INF
	var bz0 := INF
	var bz1 := -INF
	for j in range(j0, j1 + 1):
		for i in range(i0, i1 + 1):
			var x := i * CELL - HALF
			var z := j * CELL - HALF
			var v := z - SITE.y
			var av := absf(v)
			var k := j * N + i
			var old := h1[k]
			var edge := minf(minf(x - WIN.position.x, WIN.end.x - x), minf(z - WIN.position.y, WIN.end.y - z))
			var w := smoothstep(0.0, FADE, edge - 20.0) * (1.0 - smoothstep(250.0, 400.0, av))
			for kp in KEEP:
				w *= smoothstep(float(kp[1]), float(kp[1]) + 70.0, Vector2(x, z).distance_to(kp[0]))
			var t_info := _target(x, v)
			var nh := lerpf(old, float(t_info[0]), w)
			nh = _mouth(i, j, x, av, nh)
			if absf(nh - old) > 0.005:
				h[k] = nh
				changed += 1
				dmax = maxf(dmax, nh - old)
				dmin = minf(dmin, nh - old)
				bx0 = minf(bx0, x)
				bx1 = maxf(bx1, x)
				bz0 = minf(bz0, z)
				bz1 = maxf(bz1, z)
			# THE MAP: the levelled shelf back to open ground on the talus and below the face, woods in patches on what's gentle
			var foot_k: float = float(t_info[1]) * w
			if foot_k > 0.02:
				# (hugging the cliff's foot, its edge out on the shelf ragged: no block of new ground)
				var reach := smoothstep(6640.0, 6800.0, x + 110.0 * (_fbm(x / 95.0, z / 95.0, 59) - 0.5))
				var keep_flat := 1.0 - smoothstep(0.2, 0.8, foot_k * reach * (0.6 + 0.8 * _fbm(x / 60.0, z / 60.0, 41)))
				m[k * 4] = int(round(float(m1[k * 4]) * keep_flat))
				var wood := smoothstep(0.62, 0.78, _fbm(x / 110.0 + 9.0, z / 110.0 + 4.0, 53)) * smoothstep(0.4, 0.8, foot_k * reach) * (1.0 - smoothstep(6880.0, 6930.0, x)) * smoothstep(110.0, 170.0, av)  # (none under the mouth: a lone sunlit tree there read as a spike)
				m[k * 4 + 3] = maxi(int(m1[k * 4 + 3]), int(round(200.0 * wood)))
	# CHECK: what stands in the window, and that nothing outside it moved
	var outside := 0
	for k in N * N:
		if h[k] != h1[k] or m[k * 4] != m1[k * 4] or m[k * 4 + 3] != m1[k * 4 + 3]:
			var ii := k % N
			var jj := k / N
			if ii < i0 or ii > i1 or jj < j0 or jj > j1:
				outside += 1
	var zj = JSON.parse_string(FileAccess.get_file_as_string("res://data/zones/seawall.json"))
	var pj = JSON.parse_string(FileAccess.get_file_as_string("res://data/zones/seawall_points.json"))
	var named: Array = []
	for src in [zj, pj]:
		if src is Dictionary and src.get("waypoints") is Dictionary:
			for wn in src["waypoints"]:
				var wp = src["waypoints"][wn]
				if wp is Dictionary and wp.has("x") and WIN.has_point(Vector2(float(wp["x"]), float(wp["z"]))):
					named.append("waypoint %s (%.0f, %.0f): ground %.2f -> %.2f" % [wn, float(wp["x"]), float(wp["z"]), _at(h1, float(wp["x"]), float(wp["z"])), _at(h, float(wp["x"]), float(wp["z"]))])
	if zj is Dictionary:
		for f in zj.get("features", []):
			if f is Dictionary and f.has("c") and not String(f.get("name", "")).begins_with("tubes") and WIN.has_point(Vector2(float(f["c"][0]), float(f["c"][1]))):
				named.append("feature %s (%.0f, %.0f): ground %.2f -> %.2f" % [f.get("name", f.get("type", "")), float(f["c"][0]), float(f["c"][1]), _at(h1, float(f["c"][0]), float(f["c"][1])), _at(h, float(f["c"][0]), float(f["c"][1]))])
		var dp: Array = (zj.get("defences", {}) as Dictionary).get("positions", [])
		for d in dp:
			if d is Dictionary and d.has("c") and WIN.has_point(Vector2(float(d["c"][0]), float(d["c"][1]))):
				named.append("defence position (%.0f, %.0f): ground %.2f -> %.2f" % [float(d["c"][0]), float(d["c"][1]), _at(h1, float(d["c"][0]), float(d["c"][1])), _at(h, float(d["c"][0]), float(d["c"][1]))])
	print("SEAWALL V2: %d cells changed, all inside x %.0f..%.0f, z %.0f..%.0f (%.0f x %.0f m); the largest rise %.1f m, the largest fall %.1f m; cells changed outside the window: %d" % [
		changed, bx0, bx1, bz0, bz1, bx1 - bx0, bz1 - bz0, dmax, -dmin, outside])
	print("SEAWALL V2 CHECK: in the window: %s" % ("; ".join(named) if not named.is_empty() else "no waypoint, no defence position"))
	for zz in [-13250.0, -13187.5, -13125.0, -13062.5, -12900.0]:
		var row := []
		var row1 := []
		for xx in range(6600, 7400, 31):
			row.append(int(round(_at(h, float(xx), zz))))
			row1.append(int(round(_at(h1, float(xx), zz))))
		print("SEAWALL V2 section z %.0f, x 6600..7400: was %s" % [zz, str(row1)])
		print("SEAWALL V2 section z %.0f, x 6600..7400: now %s" % [zz, str(row)])
	if dry:
		quit()
		return
	var ph := PackedFloat32Array()
	var pm := PackedByteArray()
	for j in range(j0, j1 + 1):
		for i in range(i0, i1 + 1):
			ph.append(h[j * N + i])
			for c in 4:
				pm.append(m[(j * N + i) * 4 + c])
	_save(OUT_H, ph.to_byte_array())
	_save(OUT_M, pm)
	var out := {
		"_doc": "THE SEAWALL's terrain version 2 (tools/gen_seawall_v2.gd; docs/terrain_versions.md): the launch hangar's site remade (the Developer 2026-12-06: \"remove these and make the terrain look more sensible\"; \"the mountaisdie looks a bit crude and the whole area could do with some work nicening it\"): the cones and the levelled shelf under the mouth a talus apron, the stepped cliff one face with spurs, gullies and ledges, buttresses either side of the mouth, a ridge for the flat top. A patch over the zone's own bins: %d cells changed in x %.0f..%.0f, z %.0f..%.0f; everything else is the zone's own. No micro-relief (\"micro\".\"off\"). --terrain=v1 is the old ground." % [changed, bx0, bx1, bz0, bz1],
		"version": 2,
		"patch": {"rect": [i0, j0, i1 - i0 + 1, j1 - j0 + 1], "heights": OUT_H, "map": OUT_M},
		"micro": {"off": true},
	}
	var f := FileAccess.open("res://data/zones/seawall_v2.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(out, " ", false) + "\n")
	f.close()
	print("SEAWALL V2: wrote data/zones/seawall_v2.json, %s, %s (%d x %d cells)" % [OUT_H, OUT_M, i1 - i0 + 1, j1 - j0 + 1])
	quit()


## The new ground at (x, v), and how much of it is the foot (0..1: the talus and the shelf below the face).
func _target(x: float, v: float) -> Array:
	var av := absf(v)
	var away := smoothstep(90.0, 160.0, av)  # (the spurs and gullies only away from the mouth)
	# (the across-the-face coordinate wanders with the height, so spurs and gullies meander down it, not ruled lines)
	var vm := v + 26.0 * (_fbm(x / 130.0, v / 260.0, 3) * 2.0 - 1.0)
	var n1 := _fbm(vm / 210.0, 1.3, 5) * 2.0 - 1.0
	var n3 := _fbm(vm / 130.0, 3.3, 9) - 0.5
	var butt := smoothstep(62.0, 96.0, av) * (1.0 - smoothstep(190.0, 300.0, av))  # (a buttress either side of the mouth)
	var g := smoothstep(130.0, 300.0, av)  # (0 by the mouth: the steep band; 1 out to the sides: the hill's own gentler slope)
	var xc := 6948.0 + 55.0 * n1 * away - 14.0 * butt - 45.0 * g
	var wid := 270.0 + 80.0 * n3 * away
	var hum := 5.0 * (_fbm(x / 85.0, v / 85.0, 11) * 2.0 - 1.0) * smoothstep(6620.0, 6700.0, x)
	var foot_at := func(xx: float) -> float: return 150.0 + 42.0 * pow(clampf((xx - 6640.0) / maxf(xc - 6640.0, 1.0), 0.0, 1.0), 1.6)
	var foot: float = foot_at.call(minf(x, xc)) + hum * (1.0 - smoothstep(xc - 30.0, xc + 10.0, x))
	if x <= xc:
		return [foot, 1.0 - smoothstep(xc - 20.0, xc + 15.0, x)]
	var top := 622.0 + 42.0 * (_fbm(vm / 170.0, 7.7, 13) * 2.0 - 1.0) + 24.0 * (_fbm(x / 100.0, v / 100.0, 17) * 2.0 - 1.0) * smoothstep(7120.0, 7220.0, x)
	# (two parts: a steep rock band from the foot to a shoulder ~400 m, the mouth in it, and over the shoulder the mountain
	# laid back to its ridge: the upper slope catches the light and takes scree and grass, not one dark slab)
	var fh: float = foot_at.call(xc)
	var band_w := lerpf(90.0, 230.0, g) + 30.0 * n3 * away
	var hb := lerpf(398.0, 440.0, g) + 22.0 * (_fbm(vm / 140.0, 5.5, 31) * 2.0 - 1.0)
	var t1 := clampf((x - xc) / band_w, 0.0, 1.0)
	var f1 := t1 * t1 * (3.0 - 2.0 * t1)
	f1 += 0.04 * sin(TAU * (t1 * 2.2 + 0.5 * _fbm(vm / 120.0, x / 300.0, 19))) * 4.0 * t1 * (1.0 - t1)  # (ledges in the band)
	var t2 := clampf((x - xc - band_w * 0.85) / wid, 0.0, 1.0)
	var f2 := t2 * (2.0 - t2)  # (steepest just over the shoulder, easing to the ridge)
	f2 += 0.05 * sin(TAU * (t2 * 1.6 + _fbm(vm / 150.0, x / 250.0, 37))) * t2 * (1.0 - t2) * 4.0  # (benches and hollows up it)
	var hh := fh + (hb - fh) * clampf(f1, 0.0, 1.0)
	hh += (top - hb) * clampf(f2, 0.0, 1.0)
	# (the face's own: rock-scale roughness on the band; on the slope over it knolls, and gullies cut down it, meandering,
	# deepest mid-slope, none by the mouth)
	var mid := 4.0 * t1 * (1.0 - t1) + 2.4 * t2 * (1.0 - t2)
	hh += 6.0 * (_fbm(x / 45.0, v / 45.0, 23) * 2.0 - 1.0) * mid
	var upper := smoothstep(0.6, 1.1, (x - xc) / band_w) * (1.0 - smoothstep(7270.0, 7340.0, x))
	hh += 14.0 * (_fbm(x / 85.0 + 2.0, v / 85.0, 43) * 2.0 - 1.0) * upper
	var gul := 1.0 - absf(sin(vm / 48.0 + 1.7 * _fbm(x / 160.0, v / 160.0, 47)))
	hh -= 16.0 * pow(gul, 3.0) * mid * smoothstep(80.0, 150.0, av)
	return [hh, 1.0 - smoothstep(xc - 20.0, xc + 15.0, x)]


## The cells round the mouth, set by hand (the 31 m grid can't step there by formula): the drop's face under the lip, the
## rock up round the frame beside it, the hall's cover over it (THE BOX HANGAR: the floor 300, the frame's top 341, its face
## at x 6997; the terrain's cut takes the ground out between the lip's foot, 293.5 m, and the frame's top, 340.5 m, from x 6997
## to 7072 within 66 m of the middle: TerrainView._zone_params).
func _mouth(i: int, j: int, x: float, av: float, nh: float) -> float:
	var ic := int(round((SITE.x + HALF) / CELL))  # 737: x 7000
	var jc := int(round((SITE.y + HALF) / CELL))
	var dj := absi(j - jc)
	if dj > 3 or i < ic - 1 or i > ic + 2:
		return nh
	var under := [[214.0, 218.0, 240.0, -INF], [276.0, 278.0, 326.0, 352.0]]  # (x 6969 / 7000 at v 0, 31, 62, 94)
	if i <= ic:
		var want: float = under[i - (ic - 1)][dj]
		if dj < 3:
			return want
		return maxf(nh, want)
	return maxf(nh, 360.0 + 12.0 * (i - ic - 1)) if dj <= 3 else nh


func _at(hh: PackedFloat32Array, x: float, z: float) -> float:
	var fx := clampf((x + HALF) / CELL, 0.0, N - 1.001)
	var fz := clampf((z + HALF) / CELL, 0.0, N - 1.001)
	var i := int(fx)
	var j := int(fz)
	var k := j * N + i
	return lerpf(lerpf(hh[k], hh[k + 1], fx - i), lerpf(hh[k + N], hh[k + N + 1], fx - i), fz - j)


func _hash(ix: int, iz: int, seed: int) -> float:
	var n := (ix * 374761393 + iz * 668265263 + seed * 1442695041) & 0x7fffffff
	n = ((n ^ (n >> 13)) * 1274126177) & 0x7fffffff
	return float((n ^ (n >> 16)) & 0xffff) / 65535.0


func _vnoise(x: float, z: float, seed: int) -> float:
	var ix := int(floor(x))
	var iz := int(floor(z))
	var fx := x - ix
	var fz := z - iz
	fx = fx * fx * (3.0 - 2.0 * fx)
	fz = fz * fz * (3.0 - 2.0 * fz)
	return lerpf(lerpf(_hash(ix, iz, seed), _hash(ix + 1, iz, seed), fx), lerpf(_hash(ix, iz + 1, seed), _hash(ix + 1, iz + 1, seed), fx), fz)


## 0..1, two octaves.
func _fbm(x: float, z: float, seed: int) -> float:
	return _vnoise(x, z, seed) * 0.65 + _vnoise(x * 2.1 + 5.3, z * 2.1 - 2.7, seed + 7) * 0.35


func _load_f32(path: String) -> PackedFloat32Array:
	var f := FileAccess.open_compressed(path, FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
	if f == null:
		return PackedFloat32Array()
	return f.get_buffer(f.get_length()).to_float32_array()


func _load_bytes(path: String) -> PackedByteArray:
	var f := FileAccess.open_compressed(path, FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
	if f == null:
		return PackedByteArray()
	return f.get_buffer(f.get_length())


func _save(path: String, bytes: PackedByteArray) -> void:
	var f := FileAccess.open_compressed(path, FileAccess.WRITE, FileAccess.COMPRESSION_ZSTD)
	f.store_buffer(bytes)
	f.close()
