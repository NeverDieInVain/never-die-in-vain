extends RefCounted
## THE DESTROYER CENSUS (the Developer 2026-10-25: "there are FAR TOO MANY DESTROYERS by an insane margin ... not
## EVERY wave needs to be a huge wall of destroyers"; "a normal wave has only a handful, roughly 2-5"). Rolls N seeds
## of every modular sortie at every grade it offers, compiles each, and counts the Destroyer-class each wave (a
## group: its formations together, as the swarm builds them: int(count x mix)) and each sortie brings. A wave is a
## SET-PIECE when the compile marked it one (SortieGen._destroyer_budget: "d_charge"). Fails when:
##   * a wave that isn't a set-piece brings more than WAVE_CAP Destroyer-class;
##   * a sortie has more than one set-piece;
##   * a set-piece is bigger than CHARGE_CAP.
## Also prints the supply convoy's ambush odds and make-up (SortieGen._convoy_ambush) per grade.
##   godot --headless --audio-driver Dummy --path . -- --destroyer-census [--n=120] [--census-raw]
## (--census-raw: no verdict, the numbers only; for the before / after comparison.)
## Prints DCENSUS <type> <grade>: ... lines and DESTROYER CENSUS PASS / FAIL.

const TYPES := {"laserjagd": "hunt_laser", "laserjagd_v2": "hunt_laser_v2", "snd": "search_destroy", "refugee": "refugee_evac", "captain": "captain_wing"}
const WAVE_CAP := 5
const CHARGE_CAP := 40


static func run() -> void:
	var n := 120
	var raw := "--census-raw" in OS.get_cmdline_user_args()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--n="):
			n = int(a.substr(4))
	var bad: Array = []
	var t0 := Time.get_ticks_msec()
	if "--census-one" in OS.get_cmdline_user_args():
		# One sortie (--mission=<id> --sortie-seed= --sortie-grade= --sortie-roll=): its waves, set-piece and convoy ambush.
		var tpl1: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/missions/%s.json" % Game.mission_id))
		var r1 := SortieGen.roll(tpl1, SortieGen._arg_seed(), SortieGen._arg_forced(), SortieGen._arg_tier())
		var m1 := SortieGen.compile(tpl1, r1)
		var nm1 := {}
		var sg1: Dictionary = (m1.get("story", {}) as Dictionary).get("groups", {})
		for k in sg1:
			nm1[int(sg1[k])] = String(k)
		print("DCENSUS ONE %s: budget %s" % [SortieGen.picks_string(r1), str(m1.get("d_budget", {}))])
		for f in m1.get("formations", []):
			print("DCENSUS ONE  %-14s count %4d  Destroyer-class %2d%s  %s" % [nm1.get(int(f.get("nest", -1)), "-"), int(f.get("count", 0)),
				int(int(f.get("count", 0)) * float((f.get("mix", {}) as Dictionary).get("destroyer", 0.0))), "  SET-PIECE" if f.get("d_charge", false) else "", str(f.get("mix", {}))])
		print("DCENSUS ONE convoy: %s" % str((m1.get("resupply", {}) as Dictionary).get("convoy", {}).get("ambush", "none")))
		return
	for type in TYPES:
		var tpl: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/missions/%s.json" % TYPES[type]))
		var def := SortieGen.definition(type)
		var gr: Dictionary = def.get("grades", {})
		for g in gr.get("order", []):
			if not (gr.get(g, {}) as Dictionary).get("allowed", true):
				continue
			var sortie_tot := 0
			var sortie_max := 0
			var waves := 0
			var wave_tot := 0
			var wave_max := 0
			var big := 0  # waves over WAVE_CAP
			var pieces := 0  # set-pieces
			var piece_max := 0
			var with_piece := 0
			var worst := {}  # group name -> its biggest count
			var conv := 0
			var amb := 0
			var amb_kinds := {}
			for i in n:
				var r := SortieGen.roll(tpl, 7919 * i + 101, {}, String(g))
				var m := SortieGen.compile(tpl, r)
				var names := {}
				var sg: Dictionary = (m.get("story", {}) as Dictionary).get("groups", {})
				for k in sg:
					names[int(sg[k])] = String(k)
				var per := {}
				var piece := {}
				var k_solo := 0
				for f in m.get("formations", []):
					var nd := int(f.get("nest", -1))
					var key = nd if nd >= 0 else "solo%d" % k_solo
					if nd < 0:
						k_solo += 1
					var dn := int(int(f.get("count", 0)) * float((f.get("mix", {}) as Dictionary).get("destroyer", 0.0)))
					per[key] = int(per.get(key, 0)) + dn
					if bool(f.get("d_charge", false)):
						piece[key] = true
				var tot := 0
				var np := 0
				for key in per:
					var dn: int = per[key]
					tot += dn
					var nm := String(names.get(key, str(key)))
					if piece.has(key):
						np += 1
						pieces += 1
						piece_max = maxi(piece_max, dn)
						if dn > CHARGE_CAP:
							bad.append("%s %s seed %d: the set-piece %s brings %d Destroyer-class (cap %d)" % [type, g, r["seed"], nm, dn, CHARGE_CAP])
						continue
					if dn <= 0:
						continue
					waves += 1
					wave_tot += dn
					wave_max = maxi(wave_max, dn)
					worst[nm] = maxi(int(worst.get(nm, 0)), dn)
					if dn > WAVE_CAP:
						big += 1
						bad.append("%s %s seed %d: the wave %s brings %d Destroyer-class (cap %d)" % [type, g, r["seed"], nm, dn, WAVE_CAP])
				if np > 1:
					bad.append("%s %s seed %d: %d Destroyer-class set-pieces in one sortie" % [type, g, r["seed"], np])
				if np > 0:
					with_piece += 1
				sortie_tot += tot
				sortie_max = maxi(sortie_max, tot)
				var cv: Dictionary = (m.get("resupply", {}) as Dictionary).get("convoy", {})
				if not cv.is_empty():
					conv += 1
					var am: Dictionary = cv.get("ambush", {})
					if not am.is_empty():
						amb += 1
						var kd := String(am.get("kind", "?"))
						amb_kinds[kd] = int(amb_kinds.get(kd, 0)) + 1
			var top: Array = worst.keys()
			top.sort_custom(func(a, b): return int(worst[a]) > int(worst[b]))
			var tops := ", ".join(top.slice(0, 5).map(func(k): return "%s %d" % [k, worst[k]]))
			print("DCENSUS %s %s: per sortie %.1f (max %d) | per wave %.1f (max %d), %d of %d waves over %d | set-pieces in %.0f%% of sorties (biggest %d) | worst waves: %s" % [
				type, g, float(sortie_tot) / n, sortie_max, float(wave_tot) / maxi(waves, 1), wave_max, big, waves, WAVE_CAP,
				100.0 * with_piece / n, piece_max, tops])
			if conv > 0:
				print("DCENSUS %s %s: convoys %d, ambushed %d (%.0f%%) %s" % [type, g, conv, amb, 100.0 * amb / conv, str(amb_kinds)])
	if not raw:
		var shown := 0
		for b in bad:
			if shown < 40:
				print("DESTROYER CENSUS BAD: " + b)
			shown += 1
	print("DESTROYER CENSUS %s (%d seeds a grade, %d problems, %d ms)" % ["PASS" if bad.is_empty() or raw else "FAIL", n, bad.size(), Time.get_ticks_msec() - t0])
