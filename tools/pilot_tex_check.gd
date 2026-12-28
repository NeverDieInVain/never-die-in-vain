extends SceneTree
## (export_release.sh, after pilot_tex.py --exclude) No scene in the game may need a picture left out of the build: every
## .glb and .tscn's files against .godot/pilot_tex_dropped.txt, and no script or data file may name one.


func _init() -> void:
	var gone := {}
	for l in FileAccess.get_file_as_string("res://.godot/pilot_tex_dropped.txt").split("\n", false):
		gone["res://" + l.strip_edges()] = true
	var bad := 0
	var n := 0
	var todo: Array[String] = ["res://assets", "res://scripts", "res://data", "res://scenes", "res://shaders"]
	while not todo.is_empty():
		var d: String = todo.pop_back()
		for s in DirAccess.get_directories_at(d):
			todo.append(d + "/" + s)
		for f in DirAccess.get_files_at(d):
			var p := d + "/" + f
			var ext := f.get_extension()
			if ext in ["glb", "tscn", "tres", "gltf"]:
				n += 1
				for dep in ResourceLoader.get_dependencies(p):
					var q := dep.get_slice("::", dep.get_slice_count("::") - 1)
					if gone.has(q):
						bad += 1
						print("PILOT TEX CHECK: %s needs %s" % [p, q])
			elif ext in ["gd", "json"] and d.begins_with("res://scripts") or ext == "json" and d.begins_with("res://data"):
				var t := FileAccess.get_file_as_string(p)
				if "set4/" in t or "type92_" in t:
					for g: String in gone:
						if g in t:
							bad += 1
							print("PILOT TEX CHECK: %s names %s" % [p, g])
	print("PILOT TEX CHECK: %s (%d files left out, %d scenes looked at, %d wrong)" % ["PASS" if bad == 0 and n > 100 and not gone.is_empty() else "FAIL", gone.size(), n, bad])
	quit(0 if bad == 0 else 1)
