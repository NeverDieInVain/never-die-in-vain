extends Node
## THE TWO-FLIGHT WING (docs/two_flight_wing.md): a headless check of recruitment, the two flights and flight 2's
## turn-based off-screen sorties. Test saves only (any user argument puts Pilots on them); the clock is
## FlightTwo.skew, so nothing waits.
##   A  strength: a fresh base is 3 generated in flight 1 and Zero wing on the roster in neither flight (they don't fly
##      sorties: FlightTwo.in_wing), 3 of 7, four vacancies; the list (3 candidates, seeded); RECRUIT (a newcomer in
##      flight 2), the wing filled to 7 (3 + 4), then NO VACANCY
##   B  the roster tops up to 7 from the list (Zero wing fallen: 3 + 4); an 11-pilot roster trims to 7
##   C  command: below the floor it takes the list's first candidate (ASSIGNED BY COMMAND); nobody credible and
##      a vacancy: a transfer-in lead at once; a generated captain leads flight 1, Zero wing in neither flight
##   D  the turn: due `delay` after the player's flight comes home, never sooner than `gap` after flight 2's last
##      landing, OFF never, RARELY every 2nd, ASK ME FIRST asks; understrength stands down; not spammy (a long
##      simulated evening: never more launches than the player's sorties, never closer than fly + gap)
##   E  the sortie: deterministic, the status and log follow the clock, out of the lounge while flying; landing
##      writes the record (the KIA on the Hall of Heroes and the death record, SORTIES FLOWN's "f2" entry,
##      survivors' sorties), the debrief in the history; the odds (--two-flight-sweep: the full table)
##   F  co-op: a guest's copy of the record (the wire) shows the same flight 2 and crew, the news line, can't
##      recruit; the host takes the primed sortie's leader's request only
## Usage: godot --headless --audio-driver Dummy --path . res://tools/two_flight_test.tscn -- --two-flight-test
## Prints TWO ... lines and TWO FLIGHT TEST PASS / FAIL (n problems).

var probs: Array = []
var checks := 0
const CHECKS := 44


func _ok(cond: bool, what: String) -> void:
	checks += 1
	print("TWO %s  %s" % ["ok  " if cond else "FAIL", what])
	if not cond:
		probs.append(what)


func _ready() -> void:
	if not Pilots._testing:
		print("TWO FLIGHT TEST FAIL (not on the test saves: pass -- --two-flight-test)")
		get_tree().quit(1)
		return
	var saved_me: Dictionary = Pilots.me.duplicate(true)
	var saved_server: Dictionary = Pilots.server.duplicate(true)
	FlightTwo.set_freq("normal")
	FlightTwo.set_ask(false)
	_strength()
	_top_up()
	_command()
	_turn()
	_sortie()
	if "--two-flight-sweep" in OS.get_cmdline_user_args():
		_sweep(2000)
	else:
		_sweep(400)
	_coop()
	FlightTwo.set_freq("normal")
	FlightTwo.set_ask(false)
	FlightTwo.skew = 0.0
	Pilots.me = saved_me
	Pilots.server = saved_server
	SortiesFlown.reset_memory()
	if checks < CHECKS:
		probs.append("only %d of %d checks ran" % [checks, CHECKS])
	print("TWO FLIGHT TEST %s (%d problems)%s" % ["PASS" if probs.is_empty() else "FAIL", probs.size(), (": " + "; ".join(probs)) if not probs.is_empty() else ""])
	get_tree().quit()


func _me(rank: String, cls: String) -> void:
	Pilots.persona = {}
	Pilots.me = {"name": "TESTER", "callsign": "TESTER", "rank": rank, "class": cls, "class_done": {}, "sorties": 6, "kills": 40, "alive": true, "look": {}}


## A fresh base record (test saves), the history forgotten too.
func _base(seed: int, gens: Array, zero_alive: bool) -> Dictionary:
	SortiesFlown.reset_memory()
	if SortiesFlown.path().contains("test_") and FileAccess.file_exists(SortiesFlown.path()):
		DirAccess.remove_absolute(SortiesFlown.path())
	var r := {"seed": seed, "next": gens.size(), "members": [], "fallen": [], "zero_fallen": {}}
	if zero_alive:
		for zid in PilotGen.ZERO:
			(r["members"] as Array).append(PilotGen._zero_member(zid))
	else:
		for zid in PilotGen.ZERO:
			r["zero_fallen"][zid] = {"name": zid.to_upper(), "cause": "Test"}
	var k := 0
	for over in gens:
		var p := PilotGen.generate(seed, k, {})
		p.merge(over, true)
		p["class_done"] = {}
		(r["members"] as Array).append(p)
		k += 1
	Pilots.server = {"rooms": {}, "hall": [], PilotGen.KEY: r}
	PilotGen.picks = {}
	Net.classes = {}
	FlightTwo.skew = 0.0
	return r


func _cs(arr: Array) -> Array:
	return arr.map(func(m): return String(m["callsign"]))


func _strength() -> void:
	_me("1ST LT.", "PILOT")
	_base(3101, [], true)
	Pilots.server.erase(PilotGen.KEY)  # (a brand-new base: founding)
	PilotGen.ensure(false)
	var f1 := FlightTwo.members(1)
	var f2 := FlightTwo.members(2)
	print("TWO fresh base: flight 1 %s / flight 2 %s" % [_cs(f1), _cs(f2)])
	_ok(Recruitment.strength() == 3 and Recruitment.vacancies() == 4, "A: a fresh base: 3 of 7 AI pilots, 4 vacancies (%d, %d)" % [Recruitment.strength(), Recruitment.vacancies()])
	_ok(f1.size() == 3 and f2.is_empty() and not (f1 + f2).any(func(m): return m.has("zero")) and PilotGen.living().filter(func(m): return m.has("zero")).size() == 3,
		"A: flight 1 is the generated pilots, flight 2 waits for recruits, Zero wing on the roster in neither flight")
	_ok(Recruitment.refresh() and Recruitment.candidates().size() == 3, "A: the list: 3 candidates (%s)" % str(_cs(Recruitment.candidates())))
	var names := _cs(Recruitment.candidates())
	_ok(not names.any(func(c): return _cs(PilotGen.living()).has(c)) and Recruitment.candidates().all(func(p): return String(p.get("record", "")) != ""),
		"A: no candidate shares a callsign with the roster; each has a service record")
	for p in Recruitment.candidates():
		print("TWO candidate: %s | %s" % [PilotGen.describe(p), p["record"]])
	_ok(not Recruitment.refresh(), "A: the list stays put until the next base sortie")
	var pick: Dictionary = Recruitment.candidates()[1]
	_ok(Recruitment.recruit(String(pick["id"])) == "", "A: RECRUIT %s" % pick["callsign"])
	var m := PilotGen.by_id(String(pick["id"]))
	_ok(not m.is_empty() and bool(m.get("new", false)) and FlightTwo.flight_of(m) == 2 and Recruitment.vacancies() == 3, "A: on the roster, a newcomer, in flight 2 (flight %d), 3 vacancies left" % FlightTwo.flight_of(m))
	var more := 0
	while Recruitment.vacancies() > 0 and more < 6:
		if Recruitment.candidates().is_empty():
			Recruitment.refresh(true)
		Recruitment.recruit(String(Recruitment.candidates()[0]["id"]))
		more += 1
	if Recruitment.candidates().is_empty():
		Recruitment.refresh(true)
	_ok(Recruitment.vacancies() == 0 and FlightTwo.members(1).size() == 3 and FlightTwo.members(2).size() == 4 and Recruitment.recruit(String(Recruitment.candidates()[0]["id"])) == "NO VACANCY",
		"A: the wing filled (flight 1 %d, flight 2 %d): the next is refused: NO VACANCY" % [FlightTwo.members(1).size(), FlightTwo.members(2).size()])
	# deterministic: the same base offers the same people
	_base(3111, [{}, {}, {}], true)
	PilotGen.ensure(false)
	Recruitment.refresh()
	var once := _cs(Recruitment.candidates())
	_base(3111, [{}, {}, {}], true)
	PilotGen.ensure(false)
	Recruitment.refresh()
	_ok(_cs(Recruitment.candidates()) == once and once.size() == 3, "A: deterministic (%s)" % str(once))


func _top_up() -> void:
	_me("1ST LT.", "PILOT")
	_base(3202, [{"rank": "1ST LT.", "class": "VETERAN", "sorties": 9}, {"class": "PILOT", "sorties": 3}, {"class": "ROOKIE"}], false)
	PilotGen.ensure(false)
	var rounds := 0
	while Recruitment.vacancies() > 0 and rounds < 8:
		Recruitment.refresh(true)
		Recruitment.recruit(String(Recruitment.candidates()[0]["id"]))
		rounds += 1
	print("TWO topped up: flight 1 %s / flight 2 %s" % [_cs(FlightTwo.members(1)), _cs(FlightTwo.members(2))])
	_ok(Recruitment.strength() == 7 and rounds == 4, "B: Zero wing fallen, 3 left: 4 recruits fill the wing to 7 (%d in %d)" % [Recruitment.strength(), rounds])
	_ok(FlightTwo.members(1).size() == 3 and FlightTwo.members(2).size() == 4, "B: two flights: 3 + you, and 4")
	_ok(String(PilotGen.assign([1, 2, 3], false)[1]["id"]) == String(FlightTwo.lead_of(PilotGen.living())["id"]) and FlightTwo.flight_of(PilotGen.assign([1, 2, 3], false)[1]) == 1,
		"B: the most senior flies 01 and is in flight 1")
	var def := PilotGen.assign([1, 2, 3], false)
	_ok([1, 2, 3].all(func(s): return FlightTwo.flight_of(def.get(s, {})) == 1), "B: the board's default WING is flight 1's own")
	# an older, larger roster trims to the wing's strength (7)
	var gens := []
	for i in 11:
		gens.append({"sorties": i})
	_base(3303, gens, false)
	PilotGen.ensure(false)
	_ok(PilotGen.generated().size() == 7, "B: 11 generated pilots trim to 7 (%d)" % PilotGen.generated().size())


func _command() -> void:
	_me("1ST LT.", "PILOT")
	_base(3404, [{"rank": "1ST LT.", "class": "VETERAN", "sorties": 9}, {"class": "PILOT"}, {"class": "PILOT"}], false)
	PilotGen.ensure(false)
	Recruitment.refresh(true)
	var first := String(Recruitment.candidates()[0]["id"])
	PilotGen.kia(PilotGen.generated()[2], "Overrun", "TEST", [])
	var added := PilotGen.ensure(false)
	_ok(added.size() == 1 and String(added[0]["id"]) == first and String(added[0].get("assigned", "")) == "command" and Recruitment.assigned().size() == 1,
		"C: below the floor: command takes the list's first candidate (ASSIGNED BY COMMAND)")
	# nobody credible, a vacancy: a transfer-in lead at once
	_base(3505, [{"class": "ROOKIE"}, {"class": "ROOKIE"}, {"class": "ROOKIE"}], false)
	added = PilotGen.ensure(false)
	_ok(added.size() == 1 and String(added[0].get("assigned", "")) == "lead" and added[0].has("transfer") and PilotGen.has_lead(),
		"C: three rookies, no credible lead, a vacancy: a transfer-in lead assigned (%s)" % (PilotGen.describe(added[0]) if not added.is_empty() else "none"))
	_ok(FlightTwo.flight_of(added[0]) == 1 if not added.is_empty() else false, "C: the transfer-in lead is in flight 1")
	# a generated captain leads flight 1 (01); Zero wing, alive, are in neither flight
	_base(3606, [{"rank": "CAPT.", "class": "ACE", "sorties": 20}, {"class": "PILOT"}, {"class": "PILOT"}], true)
	PilotGen.ensure(false)
	var zw := PilotGen.living().filter(func(m): return m.has("zero"))
	var capt: Dictionary = PilotGen.generated()[0]
	_ok(FlightTwo.flight_of(capt) == 1 and zw.size() == 3 and zw.all(func(m): return FlightTwo.flight_of(m) == 0) and FlightTwo.members(1).size() == 3,
		"C: a CAPT. ACE leads: flight 1 %s, flight 2 %s, Zero wing in neither" % [_cs(FlightTwo.members(1)), _cs(FlightTwo.members(2))])


## A base for the turn checks: Zero wing alive (in neither flight), 7 generated: flight 1 a CAPT. ACE lead and two, flight 2
## a VETERAN lead, two PILOTs and a ROOKIE.
func _turn_base() -> void:
	_me("1ST LT.", "PILOT")
	_base(3707, [{"class": "ACE", "rank": "CAPT.", "sorties": 20}, {"class": "PILOT", "sorties": 6}, {"class": "PILOT", "sorties": 4},
		{"class": "PILOT", "sorties": 3}, {"class": "PILOT", "sorties": 5}, {"class": "VETERAN", "rank": "1ST LT.", "sorties": 8}, {"class": "ROOKIE"}], true)
	PilotGen.ensure(false)


func _home() -> void:
	SortiesFlown.append({"date": "", "mid": "hunt_laser", "mission": "OPERATION: LASERJAGD", "type": "laserjagd", "zone": "kitayama", "tier": "B", "seed": 1, "flight": "TAKA",
		"grade": MissionStatus.VICTORY, "outcome": "", "ending": "", "flew": [], "dead": [], "kills": 0, "lasers": 0, "events": [], "sum": "LASERJAGD: victory."})


func _turn() -> void:
	_turn_base()
	FlightTwo.set_freq("normal")
	_ok(FlightTwo.turn_due_at() == INF and FlightTwo.tick().is_empty(), "D: no turn before the player's flight has flown")
	_home()
	var due := FlightTwo.turn_due_at()
	_ok(absf(due - (FlightTwo.now() + 6 * 60.0)) < 5.0, "D: NORMAL: due 6 min after the player's flight is home (%.0f s)" % (due - FlightTwo.now()))
	FlightTwo.skew += 5 * 60.0
	_ok(FlightTwo.tick().is_empty(), "D: not before it's due")
	FlightTwo.skew += 70.0
	var ev := FlightTwo.tick()
	_ok(ev.has("launched") and FlightTwo.is_out(), "D: due: flight 2 launches (%s)" % str(ev.keys()))
	_ok(FlightTwo.tick().is_empty(), "D: one at a time: nothing more while it's out")
	_home()
	_home()
	FlightTwo.skew += 20 * 60.0
	ev = FlightTwo.tick()
	_ok(ev.has("landed") and not FlightTwo.is_out(), "D: it lands at its ETA")
	var due2 := FlightTwo.turn_due_at()
	_ok(due2 >= FlightTwo.now() + 15 * 60.0 - 5.0, "D: the next turn waits the gap after the landing (%.0f s)" % (due2 - FlightTwo.now()))
	FlightTwo.set_freq("off")
	_ok(FlightTwo.turn_due_at() == INF, "D: OFF: never")
	FlightTwo.set_freq("rarely")
	FlightTwo.skip_turn()
	_home()
	_ok(FlightTwo.turn_due_at() == INF, "D: RARELY: not after one sortie of yours")
	_home()
	_ok(FlightTwo.turn_due_at() != INF, "D: RARELY: their turn after two")
	# ASK ME FIRST
	FlightTwo.set_freq("normal")
	FlightTwo.set_ask(true)
	FlightTwo.skew += 60 * 60.0
	ev = FlightTwo.tick()
	_ok(ev.has("ask") and not FlightTwo.is_out() and FlightTwo.tick().is_empty(), "D: ASK ME FIRST: asks once, doesn't launch")
	FlightTwo.skip_turn()
	_ok(FlightTwo.turn_due_at() == INF and not bool(FlightTwo.state().get("ask", false)), "D: NOT THIS TIME: the turn passes")
	FlightTwo.set_ask(false)
	# understrength: two of flight 2 dead
	var f2 := FlightTwo.members(2)
	PilotGen.kia(f2[0], "Overrun", "TEST", [])
	PilotGen.kia(f2[1], "Overrun", "TEST", [])
	_home()
	FlightTwo.skew += 60 * 60.0
	ev = FlightTwo.tick()
	_ok(ev.has("held") and not FlightTwo.is_out() and FlightTwo.tick().is_empty(), "D: understrength (%d at base): stood down, said once (%s)" % [FlightTwo.crew_now().size(), str(ev)])
	# not spammy: an evening of sorties, one every 9-14 min, for 4 hours; flight 2 at NORMAL
	_turn_base()
	FlightTwo.set_freq("normal")
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var t_end := FlightTwo.now() + 4 * 3600.0
	var next_home := FlightTwo.now() + 600.0
	var launches := []
	var mine := 0
	while FlightTwo.now() < t_end:
		FlightTwo.skew += 30.0
		if FlightTwo.now() >= next_home:
			_home()
			mine += 1
			next_home = FlightTwo.now() + rng.randf_range(540.0, 840.0)
		var e := FlightTwo.tick()
		if e.has("launched"):
			launches.append(FlightTwo.now())
		if e.has("landed"):
			PilotGen.ensure(false)
			while Recruitment.vacancies() > 0 and Recruitment.refresh(true):
				Recruitment.recruit(String(Recruitment.candidates()[0]["id"]))
	var min_gap := INF
	for i in range(1, launches.size()):
		min_gap = minf(min_gap, launches[i] - launches[i - 1])
	print("TWO evening: %d sorties of yours, %d of flight 2; closest launches %.1f min apart" % [mine, launches.size(), min_gap / 60.0])
	_ok(launches.size() >= 3 and launches.size() <= mine and min_gap >= (8 + 15) * 60.0 - 31.0, "D: not spammy: %d launches for %d of yours, never closer than flight + gap" % [launches.size(), mine])


func _sortie() -> void:
	_turn_base()
	var crew := FlightTwo.by_seniority(FlightTwo.crew_now())
	var a := FlightTwo.plan(crew, 4242)
	var b := FlightTwo.plan(crew, 4242)
	_ok(JSON.stringify(a) == JSON.stringify(b), "E: deterministic (the same crew and seed: the same sortie)")
	# a seed whose sortie loses someone
	var seed := 0
	for s in range(1, 400):
		var p := FlightTwo.plan(crew, s)
		if int(p["res"]["lost"]) >= 1 and int(p["res"]["lost"]) < crew.size():
			seed = s
			break
	_ok(seed > 0, "E: a seed with a loss (%d)" % seed)
	_home()
	var st := FlightTwo.state()
	var n0 := SortiesFlown.seq()
	var hall0 := (Pilots.server.get("hall", []) as Array).size()
	var ev := FlightTwo.launch()
	var o: Dictionary = st["out"]
	o.merge(FlightTwo.plan(crew, seed), true)  # (this seed's sortie, the launch's times kept)
	o["log"] = FlightTwo.build_log(o)
	print("TWO sortie: %s %s [%s] %s: %s" % [o["mid"], o["mission"], o["grade"], o["zone_name"], FlightTwo.summary(o["res"])])
	for e in o["log"]:
		print("TWO   log %.2f %s" % [float(e[0]), e[1]])
	var out_ids := PilotGen.out_ids()
	_ok(ev.has("launched") and crew.all(func(m): return out_ids.has(String(m["id"]))), "E: airborne: off the lounge (out_ids: %s)" % str(out_ids.values().slice(0, 1)))
	var gm: Dictionary = crew.filter(func(m): return not m.has("zero"))[0]
	_ok(PilotGen.unavailable(gm, 2).begins_with("OUT WITH %s" % FlightTwo.flight_name()), "E: greyed on the board (%s)" % PilotGen.unavailable(gm, 2))
	var span := float(o["eta"]) - float(o["t0"])
	FlightTwo.skew += span * 0.5
	var mid_log := FlightTwo.log_now().size()
	_ok(FlightTwo.status() in ["IN CONTACT", "CROSSING THE LINE"] and mid_log > 2 and mid_log < (o["log"] as Array).size(), "E: half way: %s, %d of %d log lines" % [FlightTwo.status(), mid_log, (o["log"] as Array).size()])
	_ok(FlightTwo.ticker_line().begins_with("FLIGHT 2 (%s)" % FlightTwo.flight_name()), "E: the ticker: %s" % FlightTwo.ticker_line())
	_ok(FlightTwo.prompt_block("kagari").contains("out on a sortie"), "E: the chat knows they're out")
	FlightTwo.skew += span * 0.6
	var dead_ids: Array = (o["res"]["fates"] as Array).filter(func(f): return bool(f["kia"])).map(func(f): return String(f["id"]))
	var alive_ids: Array = (o["res"]["fates"] as Array).filter(func(f): return not bool(f["kia"])).map(func(f): return String(f["id"]))
	var s_before := {}
	for id in alive_ids:
		s_before[id] = int(PilotGen.by_id(id).get("sorties", 0))
	ev = FlightTwo.tick()
	var deb: Dictionary = ev.get("landed", {})
	print("TWO landed: %s" % FlightTwo.landing_text(deb).replace("\n", " | "))
	_ok(not deb.is_empty() and dead_ids.all(func(id): return PilotGen.by_id(id).is_empty()), "E: the dead are off the roster (%s)" % str(dead_ids))
	var hall: Array = Pilots.server.get("hall", [])
	_ok(hall.size() == hall0 + dead_ids.size() and (Fallen.records().slice(0, dead_ids.size()) as Array).all(func(r): return String(r.get("mission", "")).contains(FlightTwo.flight_name())),
		"E: on the Hall of Heroes and the death record (%d)" % (hall.size() - hall0))
	_ok(alive_ids.all(func(id): return int(PilotGen.by_id(id).get("sorties", 0)) == int(s_before[id]) + int(bool(o["res"]["completed"]))), "E: the survivors' sorties counted, if completed (%s)" % o["res"]["completed"])
	var last: Dictionary = SortiesFlown.entries()[-1] if not SortiesFlown.entries().is_empty() else {}
	_ok(SortiesFlown.seq() == n0 + 1 and bool(last.get("f2", false)) and (last.get("flew", []) as Array).size() == crew.size() and (last.get("dead", []) as Array).size() == dead_ids.size(),
		"E: SORTIES FLOWN: %s" % String(last.get("sum", "")))
	_ok(int(FlightTwo.state().get("f1", -1)) == 0 and (FlightTwo.state().get("hist", []) as Array).size() == 1, "E: flight 2's own sortie isn't the player's turn count; the debrief is in its history")
	_ok(Recruitment.strength() == 7 - dead_ids.size(), "E: the roster after: %d of 7, %d lost (command's floor kept)" % [Recruitment.strength(), dead_ids.size()])


## The odds: n sorties per grade, a crew of 4 (2 PILOT, a VETERAN lead, a ROOKIE).
func _sweep(n: int) -> void:
	_turn_base()
	var crew := FlightTwo.by_seniority(FlightTwo.crew_now())
	var rows := []
	for i in crew.size():
		var m: Dictionary = crew[i]
		rows.append({"id": m["id"], "cs": m["callsign"], "slot": i + 1, "cls": PilotRanks.of(m), "sorties": int(m.get("sorties", 0)), "zero": false})
	var means := {}
	for g in ["C", "B", "A", "S"]:
		var lost := 0
		var won := 0
		var wiped := 0
		var grades := {}
		for k in n:
			var r := FlightTwo.resolve(rows, g, {}, absi(hash([g, k, 99])))
			lost += int(r["lost"])
			won += 1 if bool(r["completed"]) else 0
			wiped += 1 if int(r["lost"]) == rows.size() else 0
			grades[r["grade_id"]] = int(grades.get(r["grade_id"], 0)) + 1
		means[g] = float(lost) / n
		print("TWO SWEEP grade %s n %d: objective %.0f%%, mean lost %.2f of %d, wiped out %.1f%% | %s" % [g, n, 100.0 * won / n, float(lost) / n, rows.size(), 100.0 * wiped / n,
			", ".join(grades.keys().map(func(k): return "%s %.0f%%" % [MissionStatus.TITLES[k], 100.0 * grades[k] / n]))])
	_ok(float(means["C"]) > 0.15 and float(means["C"]) < float(means["B"]) and float(means["B"]) < float(means["A"]) and float(means["A"]) < float(means["S"]) and float(means["S"]) < 2.2,
		"E: losses matter and climb with the grade (C %.2f, B %.2f, A %.2f, S %.2f)" % [means["C"], means["B"], means["A"], means["S"]])


func _coop() -> void:
	_turn_base()
	_home()
	FlightTwo.skew += 60 * 60.0
	FlightTwo.tick()
	Recruitment.refresh(true)
	var host_copy: Dictionary = Pilots.server.duplicate(true)
	var host_crew := JSON.stringify(FlightTwo.out_crew())
	var wire = JSON.parse_string(JSON.stringify(Pilots.server))  # (the "server" lounge message: as sent)
	var old: Dictionary = Pilots.server.duplicate(true)
	old["flight2"] = {}
	var was_role: String = Net.role
	Net.role = "client"
	Pilots.server = wire
	var news := FlightTwo.news_between(old, wire)
	_ok(FlightTwo.is_out() and JSON.stringify(FlightTwo.out_crew()) == host_crew and news.contains("is out"), "F: a guest's copy: flight 2 out (%s)" % news)
	_ok(FlightTwo.status() != "" and FlightTwo.callsign() == String(host_copy["flight2"]["cs"]) and Recruitment.candidates().size() == 3, "F: the same flight, status and list on the guest")
	_ok(Recruitment.recruit(String(Recruitment.candidates()[0]["id"])) == "THE HOST RECRUITS" and FlightTwo.tick().is_empty(), "F: a guest neither recruits nor schedules")
	Net.role = was_role
	Pilots.server = host_copy
	FlightTwo.skew += 60 * 60.0
	FlightTwo.tick()  # (lands: a vacancy, maybe)
	if Recruitment.vacancies() == 0:
		PilotGen.kia(FlightTwo.members(2)[0], "Overrun", "TEST", [])
	Recruitment.refresh(true)
	var id := String(Recruitment.candidates()[0]["id"])
	_ok(Recruitment.host_request(3, {"id": id}, 2) != "" and Recruitment.host_request(2, {"id": id}, 2) == "", "F: the host takes a recruit request from the sortie's leader only")
