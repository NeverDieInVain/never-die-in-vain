extends SceneTree
## Trees (graphics): finds Kitayama's biggest low forest stands (for the tree look cameras), and
## with --map=x,z an ASCII map of the forest round a point (# forest, . open, ~ water, ^ high).
##   godot --headless --path . -s tools/style/tree_find.gd -- --x [--map=x,z]
func _initialize() -> void:
	var T = root.get_node("Terrain")
	T.set_zone("kitayama")
	var zd: Dictionary = T.zone_data
	var fs := float(zd["valley"]["floor_south"])
	var fn := float(zd["valley"]["floor_north"])
	var n: int = T.N
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--map="):
			var cx := float(a.substr(6).get_slice(",", 0))
			var cz := float(a.substr(6).get_slice(",", 1))
			for r in range(-24, 25):
				var line := ""
				for c in range(-40, 41):
					var x := cx + c * 62.5
					var z := cz + r * 62.5
					var zm: Color = T.zone_at(x, z)
					var fl := lerpf(fs, fn, (T.HALF - z) / T.SIZE)
					var ch := "."
					if zm.b > 0.3:
						ch = "~"
					elif zm.a > 0.16:
						ch = "#" if T.height(x, z) - fl < 140.0 else "^"
					if r == 0 and c == 0:
						ch = "@"
					line += ch
				print("MAP %6.0f %s" % [cz + r * 62.5, line])
			quit()
			return
	var best := []
	for bj in range(2, n / 10 - 2):
		for bi in range(2, n / 10 - 2):
			var s := 0.0
			for j in range(bj * 10, bj * 10 + 10):
				for i in range(bi * 10, bi * 10 + 10):
					var k := j * n + i
					var z: float = -T.HALF + j * T.CELL
					var fl := lerpf(fs, fn, (T.HALF - z) / T.SIZE)
					if T.zone_map[k * 4 + 3] > 40 and T.heights[k] - fl < 140.0:
						s += T.zone_map[k * 4 + 3] / 255.0
			best.append([s, -T.HALF + (bi * 10 + 5) * T.CELL, -T.HALF + (bj * 10 + 5) * T.CELL])
	best.sort_custom(func(a, b): return a[0] > b[0])
	for e in best.slice(0, 14):
		var nr: Vector3 = T.normal(e[1], e[2])
		print("STAND %.0f at (%.0f, %.0f) h %.0f normal %s" % [e[0], e[1], e[2], T.height(e[1], e[2]), str(nr)])
	quit()
