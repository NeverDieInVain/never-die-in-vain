extends SceneTree
## Dumps a zone's heights and zone map (zstd bins) to raw files for tools/map_plan.py and
## tools/map_views.py: DIR/<id>_heights.raw (float32 N*N) and DIR/<id>_map.raw (RGBA8 N*N).
##   godot --headless --audio-driver Dummy --path . -s tools/zone_dump.gd -- --zone=<id> --out=DIR [--json=PATH]

func _init() -> void:
	var id := ""
	var out := ""
	var jp := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--zone="):
			id = a.substr(7)
		elif a.begins_with("--out="):
			out = a.substr(6)
		elif a.begins_with("--json="):
			jp = a.substr(7)
	if jp == "":
		jp = "res://data/zones/%s.json" % id
	var zd: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(jp))
	for key in ["heights", "map"]:
		var f := FileAccess.open_compressed(String(zd[key]), FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
		var b := f.get_buffer(f.get_length())
		var o := FileAccess.open("%s/%s_%s.raw" % [out, id, key], FileAccess.WRITE)
		o.store_buffer(b)
		o.close()
		print("dumped %s %s (%d bytes)" % [id, key, b.size()])
	quit()
