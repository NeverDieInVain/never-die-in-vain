extends RefCounted
## THE NEW STRAINS' rarity (data/sorties/strains.json; SortieGen STRAINS): rolls N seeds of every modular sortie at every
## grade it offers, counts the strains the roll drew (subs "strain": heavy / fort / both) and checks them against the
## table (within a binomial margin), that a grade with no row never draws one, that a compiled roll with one has its
## Heavy Laser-class / Fort-class placed, its fact briefed and its briefing step, and its Fort-class as many as the type's
## fort "count" at that grade allows (none: one), each "spacing" m clear of the others.
##   godot --headless --audio-driver Dummy --path . -- --strain-odds [--n=400]   (main.gd runs it, the autoloads up)
## Prints STRAIN ODDS <type> <grade>: ... lines and STRAIN ODDS PASS / FAIL.

const TYPES := {"laserjagd": "hunt_laser", "snd": "search_destroy", "refugee": "refugee_evac", "captain": "captain_wing", "hive_landing": "hive_landing"}


static func run() -> void:
	var n := 400
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--n="):
			n = int(a.substr(4))
	var table: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/sorties/strains.json"))["types"]
	var bad: Array = []
	for type in TYPES:
		var tpl: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/missions/%s.json" % TYPES[type]))
		var def := SortieGen.definition(type)
		var gr: Dictionary = def.get("grades", {})
		for g in gr.get("order", []):
			if not (gr.get(g, {}) as Dictionary).get("allowed", true):
				continue
			var want: Dictionary = (table.get(type, {}).get("grades", {}) as Dictionary).get(g, {})
			var got := {"heavy": 0, "fort": 0, "both": 0}
			var compiled_ok := 0
			var compiled_n := 0
			var fs: Dictionary = table.get(type, {}).get("fort", {})
			var cnt: Array = (fs.get("count", {}) as Dictionary).get(g, [1, 1])
			var forts_seen := {}
			for i in n:
				var r := SortieGen.roll(tpl, 7919 * i + 13, {}, String(g))
				var sx := String(r.get("subs", {}).get("strain", ""))
				if sx != "":
					got[sx] = int(got.get(sx, 0)) + 1
					if compiled_n < (40 if fs.has("count") else 6):
						compiled_n += 1
						var m := SortieGen.compile(tpl, r)
						var hl := (m.get("heavy_lasers", []) as Array).size()
						var ft := (m.get("forts", []) as Array).size()
						var facts := (m.get("sortie_facts", []) as Array).filter(func(f): return String(f.get("en", "")) in ["HEAVY LASER SIGNATURE REPORTED", "FORT-CLASS SIGHTED"]).size()
						var steps := (m.get("briefing", []) as Array).filter(func(b): return b is Dictionary and String(b.get("line", "")).begins_with("sx_b_")).size()
						var need := 2 if sx == "both" else 1
						var fts: Array = m.get("forts", [])
						var apart := true
						for a in fts.size():
							for b in range(a + 1, fts.size()):
								if Vector2(float(fts[a]["x"]) - float(fts[b]["x"]), float(fts[a]["z"]) - float(fts[b]["z"])).length() < float(fs.get("spacing", 400.0)) - 2.0:
									apart = false
						if sx != "heavy":
							forts_seen[ft] = true
						var ft_ok := ft == 0 if sx == "heavy" else (ft >= int(cnt[0]) and ft <= int(cnt[cnt.size() - 1]))
						need = (1 if hl > 0 else 0) + (1 if ft > 0 else 0)  # (a count of none: no Fort-class fact or step)
						if hl == (0 if sx == "fort" else 1) and ft_ok and apart and facts == need and steps == need:
							compiled_ok += 1
						else:
							bad.append("%s %s seed %d strain %s: %d heavy, %d fort, %d facts, %d briefing steps" % [type, g, r["seed"], sx, hl, ft, facts, steps])
			var line := "STRAIN ODDS %s %s: " % [type, g]
			for k in ["heavy", "fort", "both"]:
				var p := float(want.get(k, 0.0))
				var f := float(got[k]) / n
				var tol := 3.0 * sqrt(maxf(p * (1.0 - p), 0.0001) / n) + 0.005
				line += "%s %.1f%% (table %.1f%%)  " % [k, f * 100.0, p * 100.0]
				if absf(f - p) > tol:
					bad.append("%s %s %s: %.3f, the table %.3f (tolerance %.3f)" % [type, g, k, f, p, tol])
			print(line + "; compiled %d of %d%s" % [compiled_ok, compiled_n, (", Fort-class counts %s" % str(forts_seen.keys())) if fs.has("count") else ""])
	for b in bad:
		print("STRAIN ODDS BAD: " + b)
	print("STRAIN ODDS %s (%d seeds a grade)" % ["PASS" if bad.is_empty() else "FAIL", n])
