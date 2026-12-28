extends SceneTree
## TERRAIN v2 (graphics overhaul phase 4, the relief): bakes data/zones/<id>_v2_h.bin and
## <id>_v2_map.bin (and the overlay data/zones/<id>_v2.json) from the zone's version-1 bins, which
## it only reads (v1 stays byte-identical). Godot does the zstd I/O; the relief itself is
## tools/relief_v2.py (numpy: hills, ridges and gullies, an erosion pass, streams, the new zone map;
## see its docstring and docs/terrain_versions.md).
## Usage (from the project folder):
##   godot --headless --path . -s tools/gen_relief.gd -- --zone=kitayama [--zone=coast] [--preview=DIR] [--python=python]
## No --zone: both zones. --preview=DIR: v1 / v2 hillshade PNGs there (relief_v2.py draws them).

const N := 1025


func _init() -> void:
	var zones: Array[String] = []
	var preview := ""
	var py := "python"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--zone="):
			zones.append(a.substr(7))
		elif a.begins_with("--preview="):
			preview = a.substr(10)
		elif a.begins_with("--python="):
			py = a.substr(9)
	if zones.is_empty():
		zones = ["kitayama", "coast"]
	var root := ProjectSettings.globalize_path("res://")
	var tmp := ProjectSettings.globalize_path("user://relief_tmp")
	DirAccess.make_dir_recursive_absolute(tmp)
	var failed := false
	for id in zones:
		var zd = JSON.parse_string(FileAccess.get_file_as_string("res://data/zones/%s.json" % id))
		if not zd is Dictionary:
			push_error("gen_relief: no zone %s" % id)
			failed = true
			continue
		var hb := _load(String(zd["heights"]))
		var mb := _load(String(zd["map"]))
		if hb.size() != N * N * 4 or mb.size() != N * N * 4:
			push_error("gen_relief: zone %s's v1 bins missing or the wrong size" % id)
			failed = true
			continue
		_raw(tmp.path_join("%s_v1_h.raw" % id), hb)
		_raw(tmp.path_join("%s_v1_map.raw" % id), mb)
		var args := PackedStringArray([root.path_join("tools/relief_v2.py"), "--zone", id, "--root", root, "--tmp", tmp])
		if preview != "":
			args.append_array(["--preview", preview])
		var out: Array = []
		var t0 := Time.get_ticks_msec()
		var code := OS.execute(py, args, out, true)
		for line in out:
			print(String(line).strip_edges())
		if code != 0:
			push_error("gen_relief: relief_v2.py failed on %s (exit %d)" % [id, code])
			failed = true
			continue
		var h2 := FileAccess.get_file_as_bytes(tmp.path_join("%s_v2_h.raw" % id))
		var m2 := FileAccess.get_file_as_bytes(tmp.path_join("%s_v2_map.raw" % id))
		if h2.size() != N * N * 4 or m2.size() != N * N * 4:
			push_error("gen_relief: relief_v2.py wrote no v2 bins for %s" % id)
			failed = true
			continue
		_save("res://data/zones/%s_v2_h.bin" % id, h2)
		_save("res://data/zones/%s_v2_map.bin" % id, m2)
		print("zone %s v2 baked in %d ms" % [id, Time.get_ticks_msec() - t0])
	quit(1 if failed else 0)


func _load(path: String) -> PackedByteArray:
	var f := FileAccess.open_compressed(path, FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
	if f == null:
		return PackedByteArray()
	var b := f.get_buffer(f.get_length())
	f.close()
	return b


func _raw(path: String, b: PackedByteArray) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_buffer(b)
	f.close()


func _save(path: String, bytes: PackedByteArray) -> void:
	var f := FileAccess.open_compressed(path, FileAccess.WRITE, FileAccess.COMPRESSION_ZSTD)
	f.store_buffer(bytes)
	f.close()
	print("wrote %s (%d bytes raw)" % [path, bytes.size()])
