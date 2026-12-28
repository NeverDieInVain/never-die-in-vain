extends SceneTree
## TERRAIN v3 for kitayama (docs/terrain_versions.md): version 2's ground with KITAYAMA FORWARD AIRFIELD moved
## south-east onto the open valley floor east of the Kitagawa (the Developer 2026-10-18: FIREFLIES "flew in
## circles around the base"; the airfield moves for every mission), its new site levelled the way gen_zone.gd
## levelled the old one (one height over the "flat" rect, a 320 m smoothstep margin into the ground round it).
## Nothing else changes: outside the new site's margin every cell is version 2's, byte for byte; the old site
## stays the levelled field it was (no buildings on it now). Versions 1 and 2 are only read.
##
##   godot --headless --path . -s tools/gen_kitayama_v3.gd
##
## Writes data/zones/kitayama_v3_h.bin / kitayama_v3_map.bin and kitayama_v3.json (version 2's keys, the new
## "base" and the airfield's waypoints: Terrain merges the overlay over kitayama.json).

const N := 1025
const SIZE := 32000.0
const HALF := 16000.0
const CELL := SIZE / (N - 1)
const MARGIN := 320.0  # (gen_zone.gd's airfield margin)

## The old airfield (kitayama.json "base") moved by this much: every part of it keeps its place on the field.
const MOVE := Vector2(3650.0, 500.0)
## The airfield's waypoints (kitayama.json): moved with it.
const AIR_POINTS := ["pad", "base", "runway_n", "start_1", "extract_1", "resupply_1"]


func _init() -> void:
	var t0 := Time.get_ticks_msec()
	var v2: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/zones/kitayama_v2.json"))
	var zone: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/zones/kitayama.json"))
	var hts := _load_f32(String(v2["heights"]))
	var map := _load_bytes(String(v2["map"]))
	if hts.size() != N * N or map.size() != N * N * 4:
		push_error("gen_kitayama_v3: version 2's bins missing")
		quit(1)
		return
	var ob: Dictionary = zone["base"]
	var b: Dictionary = (ob as Dictionary).duplicate(true)
	b["x"] = float(ob["x"]) + MOVE.x
	b["z"] = float(ob["z"]) + MOVE.y
	b["runway"]["x"] = float(ob["runway"]["x"]) + MOVE.x
	b["runway"]["z0"] = float(ob["runway"]["z0"]) + MOVE.y
	b["runway"]["z1"] = float(ob["runway"]["z1"]) + MOVE.y
	var ap: Array = ob["apron"]
	b["apron"] = [float(ap[0]) + MOVE.x, float(ap[1]) + MOVE.y, float(ap[2]) + MOVE.x, float(ap[3]) + MOVE.y]
	# The tower at the apron's south-east corner (zone_props: a base's "tower"), out of the way of every departure
	# north-west to Asahi (on the north-east corner, as at the old field, it stood in the climb-out: QA 2026-10-18,
	# the training flight's pilot flew into it).
	b["tower"] = [float(b["apron"][2]) - 30.0, float(b["apron"][3]) + 40.0]
	var of: Array = ob["flat"]
	var flat := [float(of[0]) + MOVE.x, float(of[1]) + MOVE.y, float(of[2]) + MOVE.x, float(of[3]) + MOVE.y]
	b["flat"] = flat
	# The level: the middle of the ground the flat covers (half the field cut, half filled).
	var inside := PackedFloat32Array()
	for j in N:
		var z := -HALF + j * CELL
		if z < float(flat[1]) or z > float(flat[3]):
			continue
		for i in N:
			var x := -HALF + i * CELL
			if x >= float(flat[0]) and x <= float(flat[2]):
				inside.append(hts[j * N + i])
	inside.sort()
	var bh := snappedf(inside[inside.size() / 2], 0.5)
	b["height"] = bh
	var changed := 0
	var dmax := 0.0
	for j in N:
		var z := -HALF + j * CELL
		if z < float(flat[1]) - MARGIN - CELL or z > float(flat[3]) + MARGIN + CELL:
			continue
		for i in N:
			var x := -HALF + i * CELL
			var out := _rect_out(x, z, flat)
			if out >= MARGIN:
				continue
			var k := j * N + i
			var h0 := hts[k]
			hts[k] = lerpf(h0, bh, 1.0 - smoothstep(0.0, MARGIN, out))
			if hts[k] != h0:
				changed += 1
				dmax = maxf(dmax, absf(hts[k] - h0))
			# The zone map as gen_zone.gd paints an airfield: flat (no detail), no farmland, no woods.
			var on_base := 1.0 - smoothstep(0.0, 120.0, out)
			if on_base > 0.0:
				var o := k * 4
				map[o] = maxi(map[o], int(on_base * 255.0))
				map[o + 1] = int(map[o + 1] * (1.0 - on_base))
				map[o + 3] = int(map[o + 3] * (1.0 - on_base))
	_save("res://data/zones/kitayama_v3_h.bin", hts.to_byte_array())
	_save("res://data/zones/kitayama_v3_map.bin", map)
	var out: Dictionary = v2.duplicate(true)
	out["_doc"] = "TERRAIN v3 (docs/terrain_versions.md, tools/gen_kitayama_v3.gd): version 2's ground and keys, KITAYAMA FORWARD AIRFIELD moved %.0f m east and %.0f m south onto the valley floor east of the Kitagawa (the Developer 2026-10-18), its new site levelled at %.1f m; its waypoints moved with it." % [MOVE.x, MOVE.y, bh]
	out["version"] = 3
	out["heights"] = "res://data/zones/kitayama_v3_h.bin"
	out["map"] = "res://data/zones/kitayama_v3_map.bin"
	out["base"] = b
	var wps := {}
	for id in AIR_POINTS:
		var w: Dictionary = (zone["waypoints"][id] as Dictionary).duplicate(true)
		w["x"] = float(w["x"]) + MOVE.x
		w["z"] = float(w["z"]) + MOVE.y
		wps[id] = w
	out["waypoints"] = wps
	var f := FileAccess.open("res://data/zones/kitayama_v3.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(out, " ", false))
	print("kitayama v3: the airfield at (%.0f, %.0f), level %.1f m; %d cells changed (max %.1f m) in %d ms" % [float(b["x"]), float(b["z"]), bh, changed, dmax, Time.get_ticks_msec() - t0])
	quit()


func _rect_out(x: float, z: float, r: Array) -> float:
	var dx := maxf(maxf(float(r[0]) - x, x - float(r[2])), 0.0)
	var dz := maxf(maxf(float(r[1]) - z, z - float(r[3])), 0.0)
	return Vector2(dx, dz).length()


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
