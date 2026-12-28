extends SceneTree
## Probe the ground for a refugee sortie's places (docs/sortie_modules.md: REFUGEE EXTRACTION):
## every point of the zone role table's "evac" block (data/sorties/zones/<zone>.json), its height and
## sea depth, and each route sampled every 100 m (the worst slope, any wet stretch).
##   godot --headless --audio-driver Dummy --path . -s tools/sortie/evac_probe.gd -- --zone=coast
## --at="x,z x,z ..." probes those points instead.

func _initialize() -> void:
	var zone := "kitayama"
	var at := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--zone="):
			zone = a.substr(7)
		elif a.begins_with("--at="):
			at = a.substr(5)
	var T = root.get_node("Terrain")
	T.set_zone(zone)
	if at != "":
		for q in at.split(" ", false):
			var xz := q.split(",")
			_walk(T, q, [float(xz[0]), float(xz[1])])
		quit()
		return
	var rt = JSON.parse_string(FileAccess.get_file_as_string("res://data/sorties/zones/%s.json" % zone))
	var ev: Dictionary = rt.get("evac", {}) if rt is Dictionary else {}
	for key in ev:
		var town: Dictionary = ev[key]
		print("TOWN %s (%s)" % [key, town.get("name", "?")])
		_walk(T, String(key), town)
	quit()


func _walk(T, path: String, v) -> void:
	if v is Array and v.size() == 2 and (v[0] is float or v[0] is int):
		var x := float(v[0])
		var z := float(v[1])
		print("  %-30s (%6.0f, %6.0f)  h %6.1f  sea %4.1f" % [path, x, z, T.height(x, z), T.water_depth(x, z)])
		return
	if v is Array and not v.is_empty() and v[0] is Array:
		var worst := 0.0
		var wet := 0.0
		var length := 0.0
		for i in v.size() - 1:
			var a := Vector2(float(v[i][0]), float(v[i][1]))
			var b := Vector2(float(v[i + 1][0]), float(v[i + 1][1]))
			var n := maxi(1, int(a.distance_to(b) / 100.0))
			var prev: float = T.height(a.x, a.y)
			for k in range(1, n + 1):
				var q := a.lerp(b, float(k) / n)
				var h: float = T.height(q.x, q.y)
				worst = maxf(worst, absf(h - prev) / (a.distance_to(b) / n))
				wet = maxf(wet, T.water_depth(q.x, q.y))
				prev = h
			length += a.distance_to(b)
		print("  %-30s route %d pts, %.0f m, worst slope %.2f, deepest water %.1f" % [path, v.size(), length, worst, wet])
		for i in v.size():
			_walk(T, "%s[%d]" % [path, i], v[i])
		return
	if v is Dictionary:
		for k in v:
			_walk(T, "%s.%s" % [path, k], v[k])
