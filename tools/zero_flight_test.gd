extends Node
## Zero wing in the flights (a player's report, 0.7.8: "Senbei and Gecko are hard locked to Flight 2 and I can't fill slots into
## Flight 1 using Hayabusa and Tsukikage"; deleting those two from the save was the only way out). A headless check on the test
## saves: a base record as 0.7.x left it (Tsukikage and Hayabusa in flight 1, Kagari, Senbei and Gecko in flight 2), then the
## base's load (PilotGen.ensure, as ChibiLobby does on arrival). BEFORE / AFTER: the flights, the MISSION BOARD's WING (who fills
## 01-03) and, for each of flight 1's slots, the roster pilots its pick list lets you put there; BEFORE also while flight 2 is out
## on its turn. Then the same record with Kagari fallen. Nothing is saved to disk.
## Usage: godot --headless --audio-driver Dummy --path . res://tools/zero_flight_test.tscn -- --zero-flight-test
## Prints ZF ... lines and ZERO FLIGHT TEST PASS / FAIL.

var probs: Array = []


func _ok(cond: bool, what: String) -> void:
	print("ZF %s  %s" % ["ok  " if cond else "FAIL", what])
	if not cond:
		probs.append(what)


func _ready() -> void:
	if not Pilots._testing:
		print("ZERO FLIGHT TEST FAIL (not on the test saves: pass -- --zero-flight-test)")
		get_tree().quit(1)
		return
	var saved_me: Dictionary = Pilots.me.duplicate(true)
	var saved_server: Dictionary = Pilots.server.duplicate(true)
	var saved_persona: Dictionary = Pilots.persona.duplicate(true)
	_case("THEIR SAVE (Kagari alive, in flight 2)", true)
	_case("THEIR SAVE WITH KAGARI FALLEN", false)
	Pilots.me = saved_me
	Pilots.server = saved_server
	Pilots.persona = saved_persona
	PilotGen.picks = {}
	print("ZERO FLIGHT TEST %s%s" % ["PASS" if probs.is_empty() else "FAIL", (": " + "; ".join(probs)) if not probs.is_empty() else ""])
	get_tree().quit()


func _cs(m: Dictionary) -> String:
	return PilotGen.shown_callsign(m) if not m.has("zero") else String(m["callsign"])


## The record as an older version stored it: Zero wing members (their 0.7.x shape) with the flight organise() gave them then.
func _record(kagari_alive: bool) -> void:
	Pilots.persona = {}
	Pilots.me = {"name": "TESTER", "callsign": "TESTER", "rank": "2ND LT.", "class": "ROOKIE", "class_done": {}, "sorties": 2, "kills": 30, "alive": true, "look": {}}
	var r := {"seed": 4242, "next": 3, "members": [], "fallen": [], "zero_fallen": {}}
	if kagari_alive:
		var k := PilotGen._zero_member("kagari")
		k["flight"] = 2
		(r["members"] as Array).append(k)
	else:
		r["zero_fallen"]["kagari"] = {"name": "KAGARI", "callsign": "ZERO-1", "cause": "Killed in action", "mission": "OPERATION: LASERJAGD - HORDE (SHIDEN FLIGHT)"}
	for zid in ["tsukikage", "hayabusa"]:
		var z := PilotGen._zero_member(zid)
		z["flight"] = 1
		z["sorties"] = 3
		(r["members"] as Array).append(z)
	var gens := [["RAIDEN", "1ST LT.", "VETERAN", 14, 600, 1], ["SENBEI", "2ND LT.", "PILOT", 6, 210, 2], ["GECKO", "2ND LT.", "ROOKIE", 3, 90, 2]]
	for i in gens.size():
		var g: Array = gens[i]
		var p := PilotGen.generate(4242, i, {})
		p["callsign"] = g[0]
		p["rank"] = g[1]
		p["class"] = g[2]
		p["class_done"] = {}
		p["sorties"] = g[3]
		p["kills"] = g[4]
		p["flight"] = g[5]
		(r["members"] as Array).append(p)
	Pilots.server = {"rooms": {}, "hall": [], PilotGen.KEY: r, FlightTwo.KEY: {"cs": "SHIDEN", "f1": 0}}
	PilotGen.picks = {}
	Net.classes = {}


## The board's WING and, per slot, who its pick list lets you put there.
func _board(tag: String) -> Dictionary:
	var who := PilotGen.board_wing(PilotGen.ai_slots())
	print("ZF %s WING: %s" % [tag, ", ".join(PilotGen.ai_slots().map(func(s): return "0%d %s" % [s, _cs(who[s]) if not (who[s] as Dictionary).is_empty() else "(EMPTY)"]))])
	var can := {}
	for s in PilotGen.ai_slots():
		var ok := []
		var no := []
		for m in PilotGen.choices(s):
			var why := PilotGen.unavailable(m, s)
			if why == "":
				ok.append(_cs(m))
				can[String(m["id"])] = true
			else:
				no.append("%s (%s)" % [_cs(m), why])
		print("ZF %s   pick list for 0%d: can fill %s%s" % [tag, s, ", ".join(ok) if not ok.is_empty() else "nobody", ("; greyed " + ", ".join(no)) if not no.is_empty() else ""])
	return {"who": who, "can": can}


func _case(name: String, kagari_alive: bool) -> void:
	print("ZF ===== %s" % name)
	_record(kagari_alive)
	var keep := {}
	for m in PilotGen.living():
		keep[String(m["id"])] = [int(m.get("sorties", 0)), int(m.get("kills", 0)), PilotRanks.of(m), String(m.get("rank", ""))]
	var ids := PilotGen.living().map(func(m): return String(m["id"]))
	_ok(ids.size() == keep.size(), "%s: no duplicated ids on the roster (%d members)" % [name, ids.size()])
	# BEFORE: the flights as saved (what 0.7.8's roster lines showed), the board on that record
	var as_saved := func(f: int) -> String: return ", ".join(PilotGen.living().filter(func(m): return int(m.get("flight", 0)) == f).map(func(m): return _cs(m)))
	print("ZF BEFORE flights as saved: FLIGHT 1 (YOURS): %s / FLIGHT 2 (SHIDEN): %s / strength as 0.7.8 counted it: %d of 7, %d vacancies" % [
		as_saved.call(1), as_saved.call(2), PilotGen.living().size(), maxi(0, 7 - PilotGen.living().size())])
	var b0 := _board("BEFORE")
	var stuck := PilotGen.living().filter(func(m): return int(m.get("flight", 0)) > 0 and not b0["can"].has(String(m["id"]))).map(func(m): return _cs(m))
	print("ZF BEFORE in a flight but no slot will take them: %s" % (", ".join(stuck) if not stuck.is_empty() else "nobody"))
	if kagari_alive:  # (flight 2's turn: Kagari, Senbei and Gecko out on their own sortie)
		var st := FlightTwo.state()
		st["out"] = {"crew": PilotGen.living().filter(func(m): return int(m.get("flight", 0)) == 2).map(func(m): return {"id": String(m["id"])}), "eta": FlightTwo.now() + 600.0}
		_board("BEFORE, FLIGHT 2 OUT")
		st["out"] = {}  # (landed)
	# the base's load (ChibiLobby._ready: PilotGen.ensure)
	PilotGen.ensure(false)
	PilotGen.picks = {}
	var f1 := FlightTwo.members(1)
	var f2 := FlightTwo.members(2)
	print("ZF AFTER flights: FLIGHT 1 (YOURS): %s / FLIGHT 2 (SHIDEN): %s / %s" % [", ".join(f1.map(func(m): return _cs(m))), ", ".join(f2.map(func(m): return _cs(m))), BoardWingTabs._strength_line()])
	var b1 := _board("AFTER")
	var zf := PilotGen.living().filter(func(m): return m.has("zero") and m.has("flight")).map(func(m): return _cs(m))
	_ok(zf.is_empty(), "%s: no Zero wing pilot in a flight after the load (%s)" % [name, ", ".join(zf) if not zf.is_empty() else "none"])
	var stuck1 := (f1 + f2).filter(func(m): return not b1["can"].has(String(m["id"]))).map(func(m): return _cs(m))
	_ok(stuck1.is_empty(), "%s: everyone in the flights can be put in one of flight 1's slots (stuck: %s)" % [name, ", ".join(stuck1) if not stuck1.is_empty() else "nobody"])
	var who: Dictionary = b1["who"]
	var flying := PilotGen.ai_slots().map(func(s): return _cs(who[s]) if not (who[s] as Dictionary).is_empty() else "")
	_ok(flying == ["RAIDEN", "SENBEI", "GECKO"] or flying == ["RAIDEN", "GECKO", "SENBEI"], "%s: the WING flies RAIDEN, SENBEI, GECKO (%s)" % [name, str(flying)])
	_ok(f1.any(func(m): return _cs(m) in ["SENBEI", "GECKO"]) and not f1.any(func(m): return m.has("zero")) and not f2.any(func(m): return m.has("zero")),
		"%s: flight 1 has its generated pilots back, Zero wing in neither flight" % name)
	_ok(Recruitment.strength() == 3 and Recruitment.vacancies() == 4, "%s: strength 3 of 7, 4 vacancies (%d, %d)" % [name, Recruitment.strength(), Recruitment.vacancies()])
	var lost := []
	for id in keep:
		var m := PilotGen.by_id(String(id))
		if m.is_empty() or [int(m.get("sorties", 0)), int(m.get("kills", 0)), PilotRanks.of(m), String(m.get("rank", ""))] != keep[id]:
			lost.append(String(id))
	_ok(lost.is_empty() and PilotGen.living().size() == keep.size(), "%s: nobody lost, every record as it was (changed: %s)" % [name, str(lost)])
	if kagari_alive:
		_ok(not FlightTwo.crew_now().any(func(m): return m.has("zero")), "%s: Kagari isn't in flight 2's crew" % name)
