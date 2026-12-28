extends SceneTree
## Probe the ground under THE CAPTAIN'S WING's wide line (SortieGen roles "front.wide": the core and the flanks,
## data/sorties/zones/<zone>.json's own or SortieGen.wide_line's from the zone's front points) on every zone the
## template flies: each polyline sampled every 50 m (height, sea depth, the worst slope across 40 m), its
## length and how much of it is WET (in the sea: Defences skips those stretches) or STEEP (> 30 degrees: a trench
## up a cliff). Prints LINE PROBE PASS / FAIL (FAIL: over 15% of a line unusable, or a line under 800 m).
##   godot --headless --audio-driver Dummy --path . -s tools/sortie/line_probe.gd
## --zones=a,b probes those zones instead.

func _initialize() -> void:
	var T = root.get_node("Terrain")
	var tpl = JSON.parse_string(FileAccess.get_file_as_string("res://data/missions/captain_wing.json"))
	var zones: Array = (tpl.get("zones", {"kitayama": 1}) as Dictionary).keys()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--zones="):
			zones = Array(a.substr(8).split(","))
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--grid="):
			# (--grid=zone,x0,x1,z0,z1,step: the ground's height on a grid, for laying a line by hand)
			var g := a.substr(7).split(",")
			T.set_zone(g[0])
			var z := float(g[3])
			while z <= float(g[4]):
				var row := "z %6.0f:" % z
				var x := float(g[1])
				while x <= float(g[2]):
					row += " %4.0f" % T.height(x, z) if T.water_depth(x, z) < 0.5 else "  ~~"
					x += float(g[5])
				print(row)
				z += float(g[5])
			quit()
			return
	var bad := 0
	for zone in zones:
		T.set_zone(String(zone))
		var rt: Dictionary = load("res://scripts/sortie_gen.gd").roles(String(zone))  # (loaded now: compiled with the -s script it lacks the autoloads)
		var wide: Dictionary = (rt.get("front", {}) as Dictionary).get("wide", {})
		if wide.is_empty():
			print("ZONE %s: NO front.wide" % zone)
			bad += 1
			continue
		for part in ["left", "core", "right"]:
			var pl: Array = wide.get(part, [])
			var length := 0.0
			var n := 0
			var wet := 0
			var steep := 0
			var hmin := INF
			var hmax := -INF
			for i in range(1, pl.size()):
				var p0 := Vector2(float(pl[i - 1][0]), float(pl[i - 1][1]))
				var p1 := Vector2(float(pl[i][0]), float(pl[i][1]))
				var seg := p0.distance_to(p1)
				length += seg
				var k := 0.0
				while k < seg:
					var q := p0.lerp(p1, k / seg)
					var h: float = T.height(q.x, q.y)
					hmin = minf(hmin, h)
					hmax = maxf(hmax, h)
					var sl := 0.0
					for j in 4:
						var ang := TAU * j / 4.0
						sl = maxf(sl, rad_to_deg(atan(absf(T.height(q.x + cos(ang) * 40.0, q.y + sin(ang) * 40.0) - h) / 40.0)))
					if T.water_depth(q.x, q.y) > 0.5:
						wet += 1
					elif sl > 30.0:
						steep += 1
					n += 1
					k += 50.0
			var unusable := float(wet + steep) / maxf(n, 1)
			var ok := unusable <= 0.15 and length >= 800.0
			if not ok:
				bad += 1
			print("ZONE %s %-5s %5.0f m, %d points, ground %.0f-%.0f m, wet %d / steep %d of %d samples (%.0f%%)%s  %s" % [zone, part, length, pl.size(),
				hmin, hmax, wet, steep, n, unusable * 100.0, "" if ok else "  BAD", str(pl)])
	print("LINE PROBE %s: %d lines flagged" % ["PASS" if bad == 0 else "FAIL", bad])
	quit()
