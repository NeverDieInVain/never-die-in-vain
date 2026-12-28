extends RefCounted
## THE ROLLED GRADE, THE FINAL GRADE AND THE PAYOUT (scripts/sortie_grade.gd, scripts/sortie_payout.gd; LASERJAGD (NEW),
## docs/laserjagd_v2.md): samples the grade roll for several flights and histories and checks the distributions
## against the Developer's targets (four rookies: almost all C / B, S at most 1 %; aces: B / A heavy with a real S;
## never D; the streak / loss / new-pilot guardrails each pull A / S down without banning them), the briefed estimate
## (the truth or one step under, never over), the compiled briefing (the estimate's step and fact, no letter in the
## name), the final grade lifted by the bad rolls that happened, and the payout's maths against the commissary's prices.
##   godot --headless --audio-driver Dummy --path . -- --grade-roll-test [--n=6000]   (main.gd runs it)
## Prints GRADE ROLL TEST lines, then GRADE ROLL PASS / FAIL, HARDSHIP PASS / FAIL, PAYOUT PASS / FAIL.

static var bad: Array = []


static func _ok(what: String, cond: bool) -> void:
	print("GRADE ROLL TEST %s %s" % ["ok  " if cond else "FAIL", what])
	if not cond:
		bad.append(what)


static func _pilots(cls: String, n: int, sorties: int, kills := 0) -> Array:
	var out := []
	for i in n:
		out.append({"class": cls, "sorties": sorties, "kills": kills, "known": true})
	return out


## The draw's shares over n seeded picks.
static func _sample(gr: Dictionary, flight: Array, hist: Array, name: String, n: int) -> Dictionary:
	var res := SortieGrade.weights(gr, flight, hist, name)
	var got := {"D": 0, "C": 0, "B": 0, "A": 0, "S": 0}
	for i in n:
		var g := SortieGrade.pick(res["w"], SortieGrade.rng_for(7919 * i + 17))
		got[g] = int(got[g]) + 1
	var sh := {}
	for g in got:
		sh[g] = float(got[g]) / n
	var ws := " ".join(["C", "B", "A", "S"].map(func(g): return "%s %.1f%%" % [g, 100.0 * float(sh[g])]))
	print("GRADE ROLL TEST   score %.3f  weights %s  drawn %s  %s" % [float(res["score"]), " ".join((res["w"] as Dictionary).keys().map(func(g): return "%s %.3f" % [g, float(res["w"][g])])), ws, str(res["notes"])])
	sh["score"] = res["score"]
	return sh


static func run() -> void:
	var n := 6000
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--n="):
			n = int(a.substr(4))
	var def := SortieGen.definition("laserjagd_v2")
	var gr := SortieGrade.table(def)
	var tpl: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/missions/hunt_laser_v2.json"))
	var nm := String(tpl.get("name", ""))
	_ok("LASERJAGD (NEW) has a grade_roll table, the old LASERJAGD none", not gr.is_empty() and SortieGrade.table(SortieGen.definition("laserjagd")).is_empty())
	_ok("hunt_laser_v2 rolls its grade, hunt_laser doesn't", SortieGen.grade_rolled("hunt_laser_v2") and not SortieGen.grade_rolled("hunt_laser"))
	var m := 0.012 + 2.5 * sqrt(0.25 / n)  # (the sampling margin)
	print("GRADE ROLL TEST 4 rookies (5 sorties each)")
	var rk := _sample(gr, _pilots("ROOKIE", 4, 5, 40), [], nm, n)
	_ok("4 rookies: C + B >= 88 %% (%.1f %%)" % (100.0 * (rk["C"] + rk["B"])), rk["C"] + rk["B"] >= 0.88 - m)
	_ok("4 rookies: S <= 1 %% (%.2f %%)" % (100.0 * rk["S"]), rk["S"] <= 0.01 + 0.004)
	_ok("4 rookies: a small A chance (%.1f %%)" % (100.0 * rk["A"]), rk["A"] > 0.02 and rk["A"] < 0.12)
	print("GRADE ROLL TEST 4 fresh rookies (their first sorties)")
	var fr := _sample(gr, _pilots("ROOKIE", 4, 0), [], nm, n)
	_ok("4 fresh rookies: shielded, S <= 0.5 %%, A under the rookies' (%.2f %%, %.1f %%)" % [100.0 * fr["S"], 100.0 * fr["A"]], fr["S"] <= 0.005 + 0.003 and fr["A"] < rk["A"])
	print("GRADE ROLL TEST mixed: 1 ace among 3 rookies")
	var mx := _sample(gr, _pilots("ACE", 1, 25, 900) + _pilots("ROOKIE", 3, 5, 40), [], nm, n)
	_ok("1 ace + 3 rookies: lifted a bit (score %.3f over the rookies' %.3f, under 0.25)" % [mx["score"], rk["score"]], float(mx["score"]) > float(rk["score"]) and float(mx["score"]) < 0.25)
	_ok("1 ace + 3 rookies: S still rare (%.2f %%)" % (100.0 * mx["S"]), mx["S"] <= 0.03)
	print("GRADE ROLL TEST mixed: 2 veterans, 2 pilots")
	var vp := _sample(gr, _pilots("VETERAN", 2, 12, 300) + _pilots("PILOT", 2, 6, 120), [], nm, n)
	_ok("2 veterans + 2 pilots: between the rookies and the aces (A %.1f %%)" % (100.0 * vp["A"]), vp["A"] > rk["A"] and vp["S"] > rk["S"])
	print("GRADE ROLL TEST 4 aces")
	var ac := _sample(gr, _pilots("ACE", 4, 25, 900), [], nm, n)
	_ok("4 aces: B + A >= 60 %% (%.1f %%)" % (100.0 * (ac["B"] + ac["A"])), ac["B"] + ac["A"] >= 0.6 - m)
	_ok("4 aces: a real S chance (%.1f %%)" % (100.0 * ac["S"]), ac["S"] >= 0.12 - m)
	_ok("never D in any flight", rk["D"] == 0.0 and fr["D"] == 0.0 and mx["D"] == 0.0 and ac["D"] == 0.0)
	print("GRADE ROLL TEST 4 aces after a loss (a wingman KIA on the base's last sortie)")
	var ls := _sample(gr, _pilots("ACE", 4, 25, 900), [{"mission": "OPERATION: SEARCH AND DESTROY", "flight": [[4, true], [1, false]], "tier": "B"}], nm, n)
	_ok("after a loss: nudged easier (S %.1f %% < %.1f %%, C %.1f %% > %.1f %%)" % [100.0 * ls["S"], 100.0 * ac["S"], 100.0 * ls["C"], 100.0 * ac["C"]], ls["S"] < ac["S"] - m and ls["C"] > ac["C"])
	print("GRADE ROLL TEST 4 aces after an S")
	var sk := _sample(gr, _pilots("ACE", 4, 25, 900), [{"mission": nm, "flight": [[4, true]], "tier": "S"}], nm, n)
	_ok("after an S: A / S downweighted (S %.1f %%, A %.1f %%), not banned" % [100.0 * sk["S"], 100.0 * sk["A"]], sk["S"] < ac["S"] - m and sk["A"] < ac["A"] and sk["S"] > 0.02)
	var other := _sample(gr, _pilots("ACE", 4, 25, 900), [{"mission": nm, "flight": [[4, true]], "tier": "S"}, {"mission": "OPERATION: SEARCH AND DESTROY", "flight": [[4, true]], "tier": "B"}], nm, n)
	_ok("the streak is this sortie's own last flight (another sortie in between doesn't clear it)", other["S"] < ac["S"] - m)
	var old_b := _sample(gr, _pilots("ACE", 4, 25, 900), [{"mission": nm, "flight": [[4, true]], "tier": "B"}], nm, n)
	_ok("after a B: no streak downweight", absf(old_b["S"] - ac["S"]) < m)
	# The estimate: the truth or one step under.
	var lv: Dictionary = def["intel"]["levels"]
	var order: Array = def["intel"]["order"]
	for g in ["C", "B", "A", "S"]:
		var under := 0
		var wrong := 0
		for i in 2000:
			var it := SortieGrade.intel_for(def, g, SortieGrade.rng_for(31 * i + 5))
			var d: int = order.find(lv[g]) - order.find(it)
			if d == 1:
				under += 1
			elif d != 0:
				wrong += 1
		var u := under / 2000.0
		_ok("%s briefed %s: understated %.1f %%%s, never overstated or off by two" % [g, lv[g], 100.0 * u, " (C: never)" if g == "C" else ""],
			wrong == 0 and (under == 0 if g == "C" else absf(u - float(def["intel"]["understate"])) < 0.04))
	# The compiled briefing: the estimate's step after the opener and its fact; no letter in the name; the hardship.
	var r := SortieGen.roll(tpl, 4201, {"zone": "kitayama"}, "A")
	r["intel"] = "moderate"
	var cm := SortieGen.compile(tpl, r)
	var steps: Array = cm.get("briefing", [])
	var il := String(steps[1].get("line", "")) if steps.size() > 1 else ""
	_ok("the estimate is the briefing's 2nd step (%s)" % il, il.begins_with("sj_b_intel_moderate"))
	_ok("its fact is briefed", (cm.get("sortie_facts", []) as Array).any(func(f): return String(f.get("en", "")) == "INTEL: A MODERATE WAVE EXPECTED" and String(f.get("when", "")) == "brief"))
	_ok("the name has no letter (%s), the debrief title has (%s)" % [cm.get("name", ""), cm.get("story", {}).get("debrief_title", "")],
		not String(cm.get("name", "")).contains("TIER") and String(cm.get("story", {}).get("debrief_title", "")).ends_with("A TIER") and bool(cm.get("grade_rolled", false)) and String(cm.get("sortie_tier", "")) == "A")
	_ok("compiled with its hardship (%s)" % str(cm.get("hardship", {}).get("reasons", []).map(func(x): return x["id"])), String(cm.get("hardship", {}).get("grade", "")) == "A")
	var bl := {}
	for l in JSON.parse_string(FileAccess.get_file_as_string("res://data/briefing_lines.json"))["lines"]:
		bl[String(l["id"])] = true
	for k in order:
		var ln := String(def["intel"]["steps"][k]["line"])
		_ok("%s and %s_v2 are written and recorded" % [ln, ln], bl.has(ln) and bl.has(ln + "_v2") and FileAccess.file_exists("res://audio/briefing/%s.wav" % ln) and FileAccess.file_exists("res://audio/briefing/%s_v2.wav" % ln))
	print("GRADE ROLL %s" % ("PASS" if bad.is_empty() else "FAIL (%s)" % "; ".join(bad)))
	var nb := bad.size()
	_hardship(def, tpl)
	print("HARDSHIP %s" % ("PASS" if bad.size() == nb else "FAIL (%s)" % "; ".join(bad.slice(nb))))
	nb = bad.size()
	_payout()
	print("PAYOUT %s" % ("PASS" if bad.size() == nb else "FAIL (%s)" % "; ".join(bad.slice(nb))))


static func _hardship(def: Dictionary, tpl: Dictionary) -> void:
	var gsB := {"director": {}}
	var gsA := {"director": {"setpiece": {}}}
	# B, bombers late and the convoy ambushed (the Developer's example; the reasons as the table has them) -> A.
	var hB := SortieGrade.hardship_spec(def, {"grade": "B", "picks": {"exit": "late"}, "subs": {"ambush": true, "nest_groups": 2}}, gsB)
	var seen := {"exit_late": 300.0, "exit_hold": 330.0}
	var f := SortieGrade.final(hB, seen, 500.0)
	_ok("B + BOMBERS LATE + CONVOY AMBUSHED -> %s (%s)" % [f.get("grade", "?"), str(f.get("reasons", []))], String(f["grade"]) == "A" and "BOMBERS LATE" in f["reasons"] and "CONVOY AMBUSHED" in f["reasons"])
	# The same roll, but the flight never got to the hold: nothing happened, it stays B.
	f = SortieGrade.final(hB, {}, 500.0)
	_ok("the same roll, the hold never reached -> %s" % f["grade"], String(f["grade"]) == "B" and (f["reasons"] as Array).is_empty())
	# B with a briefed hold only: one point, stays B.
	var hB2 := SortieGrade.hardship_spec(def, {"grade": "B", "picks": {"exit": "hold"}, "subs": {"ambush": false, "nest_groups": 2}}, gsB)
	f = SortieGrade.final(hB2, {"exit_hold": 300.0}, 450.0)
	_ok("B + a briefed hold alone -> %s" % f["grade"], String(f["grade"]) == "B" and f["reasons"] == ["HELD THE LINE"])
	# B, a hold and three groups: 1.5, stays B; with a heavy Laser-class too: 2.5 -> A.
	var hB3 := SortieGrade.hardship_spec(def, {"grade": "B", "picks": {"exit": "hold"}, "subs": {"nest_groups": 3, "strain": "heavy"}}, gsB)
	f = SortieGrade.final(hB3, {"exit_hold": 300.0}, 450.0)
	_ok("B + hold + three groups + a heavy Laser-class -> %s (%.1f pts)" % [f["grade"], f["pts"]], String(f["grade"]) == "A" and absf(float(f["pts"]) - 2.5) < 0.01)
	# A, the briefed hold with its Destroyer-class charge: 2 points, stays A; and the convoy ambushed too: 3 -> S.
	var hA := SortieGrade.hardship_spec(def, {"grade": "A", "picks": {"exit": "hold"}, "subs": {"ambush": false}}, gsA)
	f = SortieGrade.final(hA, {"exit_hold": 300.0}, 450.0)
	_ok("A + hold + DESTROYER-CLASS CHARGE -> %s" % f["grade"], String(f["grade"]) == "A" and "DESTROYER-CLASS CHARGE" in f["reasons"])
	f = SortieGrade.final(hA, {"exit_hold": 300.0}, 320.0)
	_ok("the charge doesn't count before it comes (20 s into the hold)", not "DESTROYER-CLASS CHARGE" in f["reasons"])
	var hA2 := SortieGrade.hardship_spec(def, {"grade": "A", "picks": {"exit": "hold"}, "subs": {"ambush": true}}, gsA)
	f = SortieGrade.final(hA2, {"exit_hold": 300.0}, 450.0)
	_ok("A + hold + charge + CONVOY AMBUSHED -> %s" % f["grade"], String(f["grade"]) == "S")
	# S stays S; C, a hold and a heavy Laser-class -> B.
	var hS := SortieGrade.hardship_spec(def, {"grade": "S", "picks": {"exit": "late"}, "subs": {"ambush": true, "strain": "both"}}, gsA)
	f = SortieGrade.final(hS, {"exit_late": 100.0, "exit_hold": 130.0}, 450.0)
	_ok("S never goes past S (%s, %.1f pts)" % [f["grade"], f["pts"]], String(f["grade"]) == "S")
	var hC := SortieGrade.hardship_spec(def, {"grade": "C", "picks": {"exit": "hold"}, "subs": {"strain": "heavy"}}, gsB)
	f = SortieGrade.final(hC, {"exit_hold": 300.0}, 450.0)
	_ok("C + hold + a heavy Laser-class -> %s" % f["grade"], String(f["grade"]) == "B")
	# The real compile: a seeded A with the hold forced carries the hold and the charge.
	var r := SortieGen.roll(tpl, 4302, {"zone": "kitayama", "exit": "hold", "ambush": "yes"}, "A")
	var cm := SortieGen.compile(tpl, r)
	var ids: Array = (cm.get("hardship", {}).get("reasons", []) as Array).map(func(x): return String(x["id"]))
	_ok("a compiled A hold with the ambush: hold, ambush, charge (%s)" % str(ids), "hold" in ids and "ambush" in ids and "charge" in ids)
	_ok("the old LASERJAGD has no hardship", SortieGen.compile(JSON.parse_string(FileAccess.get_file_as_string("res://data/missions/hunt_laser.json")),
		SortieGen.roll(JSON.parse_string(FileAccess.get_file_as_string("res://data/missions/hunt_laser.json")), 909, {}, "B")).get("hardship", {}).is_empty())


static func _payout() -> void:
	var d := SortiePayout.data()
	var cases := [["B", "victory", true, 45], ["C", "victory", true, 40], ["A", "victory", true, 65], ["S", "victory", true, 90],
		["A", "pyrrhic", true, 51], ["B", "withdrawn", true, 19], ["S", "total_loss", true, 25], ["A", "victory", false, 30]]
	for c in cases:
		var p := SortiePayout.compute(d, String(c[0]), String(c[1]), bool(c[2]))
		_ok("%s %s%s pays %d (%s)" % [c[0], c[1], "" if c[2] else " (the base only)", int(p["total"]), p["text"]], int(p["total"]) == int(c[3]))
	_ok("a failure still pays something", int(SortiePayout.compute(d, "C", "total_loss")["total"]) > 0 and int(SortiePayout.compute(d, "C", "withdrawn")["total"]) > 0)
	_ok("the line reads as the Developer's example", SortiePayout.compute(d, "A", "victory")["text"] == "+65 COMMISSARY CREDITS: base 30, A grade +35")
	_ok("LASERJAGD (NEW) pays with the bonus, the old LASERJAGD the base only, others nothing",
		bool(SortiePayout.row("hunt_laser_v2").get("bonus", false)) and not SortiePayout.row("hunt_laser").is_empty() and not bool(SortiePayout.row("hunt_laser").get("bonus", true)) and SortiePayout.row("search_destroy").is_empty())
	# Against the commissary's prices: the typical item a few average (B victory) sorties away, nothing like 10,000.
	var cat: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/bedroom_catalog.json"))
	var prices := []
	for k in ["furniture", "rugs", "posters"]:
		for id in cat[k]:
			if int(cat[k][id].get("price", 0)) > 0:
				prices.append(int(cat[k][id]["price"]))
	prices.sort()
	var med := float(prices[prices.size() / 2])
	var avg := float(SortiePayout.compute(d, "B", "victory")["total"])
	_ok("the median commissary item (%d credits) is %.1f average sorties away (3-6); the dearest (%d) %.1f" % [int(med), med / avg, int(prices[-1]), float(prices[-1]) / avg],
		med / avg >= 3.0 and med / avg <= 6.0 and float(prices[-1]) / avg <= 15.0)
	# Paid into a test save (never the real one), kept: the balance grows, the commissary's line follows.
	var path := SortiePayout.save_path()
	_ok("tests pay into a test save (%s)" % path, path != SortiePayout.SAVE)
	var b0 := SortiePayout.pay({"total": 0, "text": "+0"}, "test")
	var b1 := SortiePayout.pay(SortiePayout.compute(d, "A", "victory"), "LASERJAGD (NEW), VICTORY")
	_ok("paid: %d -> %d, the commissary shows '%s'" % [b0, b1, SortiePayout.last_text()], b1 == b0 + 65 and SortiePayout.last_text().begins_with("+65 COMMISSARY CREDITS"))
