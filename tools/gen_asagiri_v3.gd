extends SceneTree
## TERRAIN v3 for asagiri (docs/terrain_versions.md "Asagiri"): version 2's ground with the HIGASHIYAMA range
## steepened (the Developer 2026-10-19: the range didn't read as an 880 m range over the basin; it rose too
## gently, ~0.1 for 3 km). Over the east of the map (a 3 km blend in from x 3500 to x 6500) every cell's height over
## the basin's floor (62 m) is lifted by a factor that falls from 1.95 at the foot to 1.05 at the crests:
##   e' = e * (1.95 - 0.9 * smoothstep(0, 700, e))
## so the foot and the lower slopes rise about twice as steeply, the crests stay near 880 m, and the gorge's walls
## stand up from its floor. Monotonic in height, so rivers still run downhill and a level town or post stays level
## (it moves as one); nothing west of x 3500 changes, byte for byte. The zone map: farmland too steep now becomes
## wood. Versions 1 and 2 are only read.
##
##   godot --headless --path . -s tools/gen_asagiri_v3.gd
##
## Writes data/zones/asagiri_v3_h.bin / asagiri_v3_map.bin and asagiri_v3.json (version 2's keys, the new bins).

const N := 1025
const SIZE := 32000.0
const HALF := 16000.0
const CELL := SIZE / (N - 1)
const FLOOR := 62.0
const BLEND := [3500.0, 6500.0]


func _init() -> void:
	var t0 := Time.get_ticks_msec()
	var v2: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/zones/asagiri_v2.json"))
	var hts := _load_f32(String(v2["heights"]))
	var map := _load_bytes(String(v2["map"]))
	if hts.size() != N * N or map.size() != N * N * 4:
		push_error("gen_asagiri_v3: version 2's bins missing")
		quit(1)
		return
	var h0 := hts.duplicate()
	var changed := 0
	var top := 0.0
	for j in N:
		for i in N:
			var x := -HALF + i * CELL
			var m := smoothstep(BLEND[0], BLEND[1], x)
			if m <= 0.0:
				continue
			var k := j * N + i
			var e := maxf(hts[k] - FLOOR, 0.0)
			if e <= 0.0:
				continue
			var e2 := e * (1.95 - 0.9 * smoothstep(0.0, 700.0, e))
			hts[k] = hts[k] + (e2 - e) * m
			changed += 1
			top = maxf(top, hts[k])
	# The zone map: fields on ground too steep now go to wood (the rest as version 2 painted it).
	var farm_lost := 0
	for j in range(1, N - 1):
		for i in range(1, N - 1):
			var k := j * N + i
			if hts[k] == h0[k]:
				continue
			var o := k * 4
			if map[o + 1] < 30:
				continue
			var gx := (hts[k + 1] - hts[k - 1]) / (2.0 * CELL)
			var gz := (hts[k + N] - hts[k - N]) / (2.0 * CELL)
			var s := Vector2(gx, gz).length()
			if s > 0.12:
				var keep := 1.0 - smoothstep(0.12, 0.2, s)
				var g := int(map[o + 1] * keep)
				map[o + 3] = maxi(map[o + 3], int((map[o + 1] - g) * 0.9))
				map[o + 1] = g
				farm_lost += 1
	_save("res://data/zones/asagiri_v3_h.bin", hts.to_byte_array())
	_save("res://data/zones/asagiri_v3_map.bin", map)
	var out: Dictionary = v2.duplicate(true)
	out["_doc"] = "TERRAIN v3 (docs/terrain_versions.md \"Asagiri\", tools/gen_asagiri_v3.gd): version 2's ground and keys with the Higashiyama range steepened (the height over the basin's floor lifted x1.95 at the foot to x1.05 at the crests, blended in from x 3500 to 6500); the zone map's fields too steep now wood."
	out["version"] = 3
	out["heights"] = "res://data/zones/asagiri_v3_h.bin"
	out["map"] = "res://data/zones/asagiri_v3_map.bin"
	var f := FileAccess.open("res://data/zones/asagiri_v3.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(out, " ", false))
	f.close()
	print("asagiri v3: %d cells lifted, highest %.0f m, %d field cells turned to wood, in %d ms" % [changed, top, farm_lost, Time.get_ticks_msec() - t0])
	for z in [-9000.0, -3000.0, 1000.0, 6000.0]:
		var j := int((z + HALF) / CELL)
		var row := "  z %6.0f:" % z
		for x in range(2000, 16001, 700):
			row += " %4.0f" % hts[j * N + int((x + HALF) / CELL)]
		print(row)
	quit()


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
	print("wrote %s (%d bytes raw)" % [path, bytes.size()])
