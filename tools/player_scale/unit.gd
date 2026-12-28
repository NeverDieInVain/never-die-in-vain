extends Node
## SCALE TO PLAYERS and MINIMUM PLAYERS (scripts/custom_missions/player_scale.gd): the factors, the numbers a mission gets with 1 to 8
## players, what happens to events about units that aren't there, the checks, TEST's warnings, saving and loading, and that a mission
## without them (the examples too) compiles as it did.
##   tools/player_scale/test.sh unit

const S := preload("res://scripts/custom_missions/player_scale.gd")
const Ops := preload("res://scripts/custom_missions/variant.gd")
const Audit := preload("res://scripts/custom_missions/op_audit.gd")
const OD := preload("res://scripts/custom_missions/op_director.gd")
var bad := 0
var dir := ""
var args := {}


func ok(cond: bool, what: String) -> void:
	bad += 0 if cond else 1
	print("PSCALE TEST %s  %s" % ["ok" if cond else "WRONG", what])


func _ready() -> void:
	print("PSCALE saves in %s" % OS.get_user_data_dir())
	_factors()
	_open_map()
	_tunnels()
	_absent()
	_stock()
	_checks()
	_warnings()
	_round()
	print("PSCALE UNIT: %s" % ("PASS" if bad == 0 else "FAIL (%d)" % bad))
	get_tree().quit(1 if bad else 0)


## An open map with herds, wave sets and events, built for 4.
static func doc_of(changes: Dictionary, base := "open_kitayama", zone := "kitayama") -> Dictionary:
	return {"format": Ops.FORMAT, "title": "PLAYERS TEST", "base": base, "zone": zone, "grade": "", "seed": 1, "changes": changes}


static func big() -> Dictionary:
	return doc_of({"scale_players": 4, "director": {"sets": {
			"push": {"size": 600, "max_alive": 800, "every": 60}, "small": {"size": 300, "max_alive": 600, "waves": 4},
			"extra": {"size": 400, "waves": 2, "min_players": 3, "start": false}}},
		"place": {"add": {"p1": {"kind": "spawn", "at": [0, -3000], "pace": ""}, "p2": {"kind": "spawn", "at": [900, -3000], "pace": "extra"},
			"h1": {"kind": "herd", "at": [-2000, -2500], "count": 1000}, "h2": {"kind": "herd", "at": [2000, -2500], "count": 200},
			"h3": {"kind": "herd", "at": [2500, -4000], "count": 600, "ramp": {"add": 100, "every": 60, "max": 1000}},
			"h4": {"kind": "herd", "at": [-4000, -4000], "count": 2000, "min_players": 2},
			"g1": {"kind": "generator", "at": [-3000, 1000], "count": 100, "rate": 60, "total": 1000},
			"lz": {"kind": "laser", "at": [0, -5000], "count": 4}, "fort_1": {"kind": "fort", "at": [500, -5000], "count": 1},
			"fort_2": {"kind": "fort", "at": [1500, -5000], "count": 1, "min_players": 4},
			"tanks": {"kind": "ally", "type": "mbt", "at": [100, 0], "count": 4}}},
		"events": [{"id": "k", "when": {"kills": 1000}, "do": [["waves", "extra", "on"], ["objective", "HOLD"]], "show": "KILLS"},
			{"id": "w", "after": ["k"], "when": {"kills": 40}, "do": [["win"]]}]})


func _factors() -> void:
	var ch := {"scale_players": 4}
	var got := range(1, 9).map(func(n): return S.factor(ch, n))
	print("PSCALE built for 4, 1 to 8 players: ", got)
	ok(got == [0.5, 0.71, 0.87, 1.0, 1.12, 1.22, 1.32, 1.41], "the factors")
	ok(S.factor({"scale_players": 1}, 8) == 2.0 and S.factor({}, 1) == 1.0, "x2 at most, and x1 without it")
	ok(S.wave_factor({"scale_players": 4, "wave_size": 2.0}, 8) == 1.0 and S.wave_factor({"scale_players": 4, "wave_size": 2.0}, 1) == 0.5, "WAVE SIZE and it together x2 at most")


func _open_map() -> void:
	var d := big()
	ok(Ops.check(d) == "", "the test mission checks (%s)" % Ops.check(d))
	var ch: Dictionary = d["changes"]
	var st: Dictionary = Ops.stock(d)
	for n in [1, 2, 4, 8]:
		var f := S.fit(ch, n, st)
		var add: Dictionary = f["place"]["add"]
		print("PSCALE n=%d  herds %s ramp %s  gen %s/%s  push %d/%d small %d/%d  kills %s" % [n, ["h1", "h2", "h3", "h4"].map(func(k): return add[k]["count"] if add.has(k) else "-"), add["h3"]["ramp"],
			add["g1"]["rate"], add["g1"]["total"], f["director"]["sets"]["push"]["size"], f["director"]["sets"]["push"]["max_alive"], f["director"]["sets"]["small"]["size"], f["director"]["sets"]["small"]["max_alive"],
			f["events"].map(func(e): return e["when"]["kills"])])
		for id in add:
			var was := int(ch["place"]["add"][id].get("count", 0))
			var now := int(add[id].get("count", 0))
			if add[id]["kind"] == "herd":
				ok(now >= mini(was, 300) and now <= 2000, "n=%d %s %d -> %d: floor and ceiling" % [n, id, was, now])
			elif add[id]["kind"] != "generator":
				ok(now == was, "n=%d %s stays" % [n, id])
		var whole := d.duplicate(true)
		whole["changes"] = f
		ok(Ops.check(whole) == "", "n=%d what it makes is a good mission (%s)" % [n, Ops.check(whole)])
		var m := _compiled(d, n)
		ok(m["formations"].any(func(q): return int(q["count"]) == int(add["h1"]["count"])), "n=%d compiled with it" % n)
		ok(S.wins(f, st), "n=%d can be won" % n)
	var same := S.fit(ch, 4, st)
	var bare: Dictionary = ch.duplicate(true)
	bare.erase("scale_players")
	for id in ["h4", "fort_2"]:
		bare["place"]["add"][id].erase("min_players")
	bare["director"]["sets"]["extra"].erase("min_players")
	ok(same == bare, "with as many as it's built for, nothing changes")
	ok(S.fit(ch, 1, st) == S.fit(ch, 1, st) and ch == big()["changes"], "the same each time, and the file isn't touched")
	# wave sets as big as they go: what they keep ready stays within the builder's own limit
	var w := {"scale_players": 1, "director": {"sets": {"a": {"size": 800, "max_alive": 1600}, "b": {"size": 700, "max_alive": 700}}}}
	ok(OD.pool_beta(w["director"]) <= OD.POOL_BETA_MAX and OD.pool_beta(S.fit(w, 8)["director"]) <= OD.POOL_BETA_MAX, "8 players: %d BETA kept ready, from %d" % [OD.pool_beta(S.fit(w, 8)["director"]), OD.pool_beta(w["director"])])


## Compiled as a launch with n players does it (0: not launched).
func _compiled(d: Dictionary, n: int) -> Dictionary:
	var r: Dictionary = Ops.roll_for(d)
	r["variant"]["luck"] = 7
	SortieGen.rolls[d["base"]] = r
	if n > 0:
		S.stamp(d["base"], n)
	return (SortieGen.compiled(SortieGen._json("res://data/missions/%s.json" % d["base"])) as Dictionary).duplicate(true)


## BLACK MARROW: the BETA in its tunnels.
func _tunnels() -> void:
	var d := doc_of({"scale_players": 4, "events": [{"id": "k", "when": {"kills": 400}, "do": [["win"]]}]}, "black_marrow", "hive_spire")
	ok(Ops.check(d) == "", "BLACK MARROW takes it (%s)" % Ops.check(d))
	var own := float(_compiled(d, 4)["tunnels"]["swarm"].get("scale", 1.0))
	for n in [1, 4, 8]:
		var m := _compiled(d, n)
		var k: float = {1: 0.5, 4: 1.0, 8: 1.41}[n]
		ok(is_equal_approx(float(m["tunnels"]["swarm"].get("scale", 1.0)), own * k) and int(m["story"]["events"][-1]["when"]["kills"]) == roundi(400 * k / 10.0 - 0.4) * 10, "tunnels, %d players: x%s, %s kills" % [n, m["tunnels"]["swarm"].get("scale", 1.0), m["story"]["events"][-1]["when"]["kills"]])
	d["changes"]["tunnel_beta"] = 1.8
	ok(is_equal_approx(float(_compiled(d, 8)["tunnels"]["swarm"]["scale"]), own * 2.0), "never past x2 of the mission's own")
	d["changes"]["tunnel_beta"] = 0
	ok(not _compiled(d, 8)["tunnels"].has("swarm"), "none stays none")
	d["changes"].erase("tunnel_beta")
	ok(not _said(d, "It changes nothing") and not _said(d, "win"), "and TEST has nothing against it")


func _absent() -> void:
	var add := {"boss": {"kind": "fort", "at": [0, -5000], "min_players": 2}, "herd": {"kind": "herd", "at": [0, -4000], "count": 400, "reserve": true, "min_players": 2},
		"herd2": {"kind": "herd", "at": [900, -4000], "count": 400}, "cv": {"kind": "ally", "type": "truck", "orders": "convoy", "route": [[500, 500]], "at": [100, 0], "count": 4, "min_players": 2},
		"fl": {"kind": "flight", "at": [300, 0], "orders": "attack", "target": "herd"}, "foe": {"kind": "enemy_tsf", "at": [0, -6000], "count": 2, "min_players": 2},
		"sp": {"kind": "spawn", "at": [0, -3000], "pace": "more"}}
	var evs := [{"id": "start", "when": {"t": 30}, "do": [["release", "op_herd"], ["ally_order", "op_cv", "stop"], ["waves", "more", "on"], ["objective", "GO"], ["mark", "ally:op_cv"], ["wake", "op_herd2"]]},
		{"id": "only", "when": {"t": 40}, "do": [["release", "op_herd"]], "show": "HERD"},
		{"id": "chain", "after": ["only"], "when": {"t": 5}, "do": [["objective", "CHAIN"]]},
		{"id": "gone", "when": {"loss": {"of": "ally:op_cv", "pct": 100}}, "do": [["lose"]]},
		{"id": "there", "when": {"arrive": {"of": "ally:op_cv", "pct": 50}}, "do": [["win"]]},
		{"id": "foes", "when": {"loss": {"of": "tsf", "pct": 100}}, "do": [["win"]]},
		{"id": "in", "when": {"enter": {"who": "tsf:op_foe", "at": [0, 0], "r": 500}}, "do": [["lose"]]},
		{"id": "late", "after": ["there"], "when": {"t": 5}, "do": [["objective", "NEVER"]]},
		{"id": "both", "after": ["start", "there"], "when": {"t": 5}, "do": [["objective", "BOTH"]]}]
	var d := doc_of({"director": {"sets": {"more": {"min_players": 2, "start": false}}}, "place": {"add": add}, "events": evs})
	ok(Ops.check(d) == "", "the mission with minimums checks (%s)" % Ops.check(d))
	var st: Dictionary = Ops.stock(d)
	var f := S.fit(d["changes"], 1, st)
	ok(f["place"]["add"].keys() == ["herd2", "fl"], "1 player: %s are there" % [f["place"]["add"].keys()])
	ok(f["place"]["add"]["fl"]["orders"] == "hold" and not f["place"]["add"]["fl"].has("target"), "the flight sent at a herd that isn't there holds")
	ok(f["events"].map(func(e): return e["id"]) == ["start", "only", "chain", "both"], "events left: %s" % [f["events"].map(func(e): return e["id"])])
	ok(f["events"][0]["do"] == [["objective", "GO"], ["wake", "op_herd2"]], "actions on what isn't there are left out")
	ok(f["events"][1]["do"] == [] and not f["events"][1].has("show"), "one with nothing left to do still happens")
	ok(f["events"][3]["after"] == ["start"], "one after two waits for the one there is")
	ok(S.fit(d["changes"], 2, st)["events"].size() == evs.size() and S.fit(d["changes"], 2, st)["place"]["add"].size() == add.size(), "2 players: everything")
	for n in [0, 1, 2]:
		var m := _compiled(d, n)
		ok(m["story"].has("events") and (m.get("forts", []) as Array).size() == (0 if n == 1 else 1), "n=%d compiles, %d Fort-class" % [n, (m.get("forts", []) as Array).size()])
	ok(not SortieGen.rolls["open_kitayama"].is_empty() and SortieGen.roll_issue("open_kitayama", SortieGen.rolls["open_kitayama"]) == "", "the roll with the count passes a guest's check")
	# the same one with a win at the end of the chain, for a flight (test.sh win)
	var w: Dictionary = d.duplicate(true)
	w["changes"]["events"].append({"id": "end", "after": ["both", "late"], "when": {"t": 10}, "do": [["win"]]})
	ok(Ops.save_doc(w, dir + "/absent.json") != "" and S.wins(S.fit(w["changes"], 1, st), st), "with most of it away it can still be won")
	for v in [0, 9, "2", 2.5, true, -1, null, [1]]:
		var r: Dictionary = SortieGen.rolls["open_kitayama"].duplicate(true)
		r["variant"]["players"] = v
		ok(SortieGen.roll_issue("open_kitayama", r) != "", "a count of %s is refused" % str(v))


func _beta(m: Dictionary) -> Array:
	var out := []
	for fs in S._nests(m).values():
		var n := 0
		for f in fs:
			n += int(f["count"])
		out.append(n)
	return out


func _stock() -> void:
	for b in Ops.bases():
		var d: Dictionary = Ops.new_doc(b["id"])
		d["seed"] = 1
		var was := _compiled(d, 0)
		var was2 := _compiled(d, 3)
		was.erase("sortie_roll")
		was2.erase("sortie_roll")
		ok(str(was) == str(was2) and not was2.has("op_players"), "%s without them compiles the same whatever the players" % b["id"])
		d["changes"]["scale_players"] = 4
		ok(Ops.check(d) == "", "%s takes SCALE TO PLAYERS (%s)" % [b["id"], Ops.check(d)])
		var row := []
		var a4: Array = []
		for n in [4, 1, 2, 8]:
			var m := _compiled(d, n)
			var a := _beta(m)
			if n == 4:
				a4 = a
				var plain: Dictionary = d.duplicate(true)
				plain["changes"].erase("scale_players")
				ok(a == _beta(_compiled(plain, 0)), "%s with 4 is as it is" % b["id"])
			for i in a.size():
				if int(a[i]) < mini(int(a4[i]), 297) or int(a[i]) > int(a4[i]) * 2:
					ok(false, "%s n=%d herd %d: %d -> %d" % [b["id"], n, i, a4[i], a[i]])
			var p := {}
			var dr = m["story"].get("director")
			for k in (dr["pace"] if dr is Dictionary else {}):
				var q: Dictionary = dr["pace"][k]
				p[k] = [q.get("max_alive", "-"), q.get("max_total", "-"), q["stream"].get("max_alive", "-") if q.has("stream") else "-", q["stream"].get("max_total", "-") if q.has("stream") else "-"]
			row.append("n=%d: %d BETA, paces %s" % [n, a.reduce(func(x, y): return x + y, 0), JSON.stringify(p).left(170)])
		print("PSCALE %s\n    %s" % [b["id"], "\n    ".join(PackedStringArray(row))])
	for path in DirAccess.get_files_at(Ops.EXAMPLES):
		var d: Dictionary = Ops.load_doc(Ops.EXAMPLES.path_join(path))
		ok(Ops.check(d) == "" and not S.used(d["changes"]), "example %s is good" % path)
		if d.get("seed") is String:
			d["seed"] = 3
		var x := _compiled(d, 0)
		var y := _compiled(d, 5)
		x.erase("sortie_roll")
		y.erase("sortie_roll")
		ok(str(x) == str(y), "example %s compiles the same whatever the players" % path)


func _checks() -> void:
	for v in [0, 9, 2.5, "4", null, true]:
		ok(Ops.check(doc_of({"scale_players": v})) != "", "scale_players %s is refused" % str(v))
		ok(Ops.check(doc_of({"place": {"add": {"f": {"kind": "fort", "at": [0, 0], "min_players": v}}}})) != "", "min_players %s is refused" % str(v))
		ok(Ops.check(doc_of({"director": {"sets": {"a": {"min_players": v}}}, "place": {"add": {"s": {"kind": "spawn", "at": [0, 0]}}}})) != "", "a wave set's min_players %s is refused" % str(v))
	ok(Ops.check(doc_of({"place": {"add": {"f": {"kind": "start", "at": [0, 0], "min_players": 2}}}})).contains("has no"), "a START POINT has none")
	var fix: Dictionary = Audit.audit(doc_of({"scale_players": 12, "place": {"add": {"f": {"kind": "fort", "at": [0, 0], "min_players": 20}}}}))
	print("PSCALE audit ", JSON.stringify(fix["problems"]))
	ok(fix["problems"].size() == 2 and fix["problems"].all(func(p): return int(p.get("try", 0)) == 8), "the kit's check says what to put there")


func _said(d: Dictionary, bit: String) -> bool:
	var a: Dictionary = Audit.audit(d)
	for p in a["problems"]:
		print("    problem ", p)
	for w in a["warnings"]:
		if String(w["warning"]).contains(bit):
			print("    ", w["path"], ": ", w["warning"])
			return true
	return false


func _warnings() -> void:
	var fort := {"kind": "fort", "at": [500, -5000], "min_players": 4}
	var d := doc_of({"place": {"add": {"boss": fort}}, "events": [{"id": "w", "when": {"loss": {"of": "tsf", "pct": 100}}, "do": [["win"]]}]})
	d["changes"]["place"]["add"]["foe"] = {"kind": "enemy_tsf", "at": [0, -6000], "count": 2}
	ok(not _said(d, "nothing can win"), "a win on units always there: no warning")
	d["changes"]["place"]["add"]["foe"]["min_players"] = 3
	ok(_said(d, "With 1 or 2 players nothing can win this mission: a win waits for foe, which needs 3 players"), "a win on units that need 3")
	d["changes"]["place"]["add"]["cv"] = {"kind": "ally", "type": "truck", "orders": "convoy", "route": [[500, 500]], "at": [100, 0], "count": 4, "min_players": 2}
	d["changes"]["events"] = [{"id": "c", "when": {"arrive": {"of": "ally:op_cv", "pct": 50}}, "do": [["objective", "GO"]]}, {"id": "w", "after": ["c"], "when": {"t": 10}, "do": [["win"]]}]
	ok(_said(d, "With 1 player nothing can win this mission: a win waits for cv, which needs 2 players"), "a win after one about a unit that needs 2")
	d["changes"]["events"].append({"id": "w2", "when": {"t": 600}, "do": [["win"]]})
	ok(not _said(d, "nothing can win"), "another way to win: no warning")
	var k := doc_of({"place": {"add": {"a": {"kind": "herd", "at": [0, -4000], "count": 600}, "b": {"kind": "herd", "at": [900, -4000], "count": 600, "min_players": 2, "reserve": true}}},
		"events": [{"id": "r", "when": {"kills": 500}, "do": [["release", "op_b"]]}, {"id": "w", "after": ["r"], "when": {"kills": 1000}, "do": [["win"]]}]})
	ok(Ops.check(k) == "", "the mission of two herds checks (%s)" % Ops.check(k))
	var f := S.fit(k["changes"], 1, Ops.stock(k))
	ok(int(f["events"][1]["when"]["kills"]) == 500 and int(f["events"][0]["when"]["kills"]) == 500 and S.wins(f, Ops.stock(k)), "a herd away: 1,000 of 1,200 kills is %s of 600, and 500 stays %s" % [f["events"][1]["when"]["kills"], f["events"][0]["when"]["kills"]])
	k["changes"]["scale_players"] = 4
	k["briefing"] = "Kill 1,000 of them."
	ok(_said(k, "It says 1,000"), "a number in the briefing")
	for n in range(1, 9):
		ok(S.wins(S.fit(k["changes"], n, Ops.stock(k)), Ops.stock(k)), "scaled, it can be won with %d" % n)
	ok(_said(doc_of({"scale_players": 4, "place": {"add": {"a": {"kind": "herd", "at": [0, -4000], "count": 300}}}}), "It changes nothing"), "nothing to scale")


func _round() -> void:
	var d := big()
	ok(Ops.save_doc(d, dir + "/op.json") != "", "the mission the flights use")
	var path := Ops.save_doc(d)
	Ops._loaded.clear()
	var back: Dictionary = Ops.load_doc(path)
	ok(back == JSON.parse_string(JSON.stringify(d)) and Ops.check(back) == "", "saved and opened again: %s" % path.get_file())
	ok(S.fit(back["changes"], 2, Ops.stock(back)).hash() == S.fit(back["changes"], 2, Ops.stock(back)).hash() and S.minimums(back["changes"]) == {"h4": 2, "fort_2": 4, "set:extra": 3}, "its minimums are there")
	var plain := doc_of({"director": {"sets": {"a": {"size": 300}}}, "place": {"add": {"s": {"kind": "spawn", "at": [0, -2000]}}}})
	var text := JSON.stringify(plain)
	Ops.launch(plain, false, 3)
	ok(JSON.stringify(plain) == text and not SortieGen.rolls["open_kitayama"]["variant"].has("players"), "one without them: file and roll as before")
	Ops.launch(back, false, 3)
	ok(SortieGen.rolls["open_kitayama"]["variant"]["players"] == 3 and Ops.flying_doc["changes"]["events"].size() == 2, "TEST as 3 players")
	print("PSCALE says: ", Ops.summary(back)[1], " | ", Ops.describe(back).replace("\n", " | "))
	for n in [1, 4]:
		print("PSCALE says: ", S.says(back["changes"], n, func(k): return k))
	for p in Ops.PlayerScale.minimums(plain["changes"]):
		ok(false, p)
