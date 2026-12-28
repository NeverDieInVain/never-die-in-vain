extends SceneTree
## Dumps a square crop of a zone's baked heights (data/zones/<zone>_h.bin) as raw little-endian float32 rows (north row
## first), for look-dev renders of a spot outside Godot (tools/blender/hive_drift.py's preview).
##   godot --headless --path . -s tools/dump_hts_crop.gd -- --zone=hive_naval --x=1735 --z=2068 --half=1500 --out=C:/p/crop.f32
const N := 1025
const HALF := 16000.0
const CELL := 32000.0 / (N - 1)


func _init() -> void:
	var a := {"zone": "hive_naval", "x": "0", "z": "0", "half": "1500", "out": ""}
	for s in OS.get_cmdline_user_args():
		var kv := s.trim_prefix("--").split("=", true, 1)
		if kv.size() == 2:
			a[kv[0]] = kv[1]
	var f := FileAccess.open_compressed("res://data/zones/%s_h.bin" % a["zone"], FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
	var hts := f.get_buffer(N * N * 4).to_float32_array()
	var cx := float(a["x"])
	var cz := float(a["z"])
	var hh := float(a["half"])
	var i0 := clampi(int((cx - hh + HALF) / CELL), 0, N - 1)
	var i1 := clampi(int((cx + hh + HALF) / CELL) + 1, 0, N - 1)
	var j0 := clampi(int((cz - hh + HALF) / CELL), 0, N - 1)
	var j1 := clampi(int((cz + hh + HALF) / CELL) + 1, 0, N - 1)
	var out := PackedFloat32Array()
	for j in range(j0, j1 + 1):
		for i in range(i0, i1 + 1):
			out.append(hts[j * N + i])
	var o := FileAccess.open(a["out"], FileAccess.WRITE)
	o.store_buffer(out.to_byte_array())
	o.close()
	print("CROP %d x %d  x0 %.2f z0 %.2f cell %.4f" % [i1 - i0 + 1, j1 - j0 + 1, -HALF + i0 * CELL, -HALF + j0 * CELL, CELL])
	quit()
