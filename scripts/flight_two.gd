class_name FlightTwo
extends RefCounted
## THE TWO-FLIGHT WING (the Developer 2026-10-22, docs/two_flight_wing.md): Kurenai's wing is two flights of
## four. Flight 1 is the player's (01 the flight lead, 02, 03, the player in 04); flight 2 is four AI pilots
## under their own FLIGHT CALLSIGN (SHIDEN...) and lead (the most senior of them). Flight 2 flies its own
## sorties, by TURN, off-screen:
##
##   * the turn: every `every` sorties the player's flight brings home (note_sortie: SortiesFlown.append), it's
##     flight 2's turn, due `delay` minutes after the player's flight came home and never sooner than `gap`
##     after flight 2's last landing; one sortie per turn, one at a time (turn_due_at). The schedule is the
##     host's setting: SETTINGS > GAMEPLAY > FLIGHT 2 SORTIES (OFF / RARELY / NORMAL / OFTEN) and FLIGHT 2: ASK ME FIRST
##     (settings.cfg [wing] flight2 / flight2_ask).
##   * launch (tick, the host in the lounge): flight 2's pilots at home; fewer than min_crew: stood down. The
##     mission from the sortie pool (data/two_flight_wing.json flight2.missions), its grade, its roll
##     (SortieGen.roll: the map, the stages, the threat), resolved at once (resolve: pure, seeded; the
##     after-action machinery, AfterAction._risk / _cause) into the fates, the outcome and a timed radio log.
##   * airborne for `fly_min` minutes (wall clock): out_crew() are off the lounge and greyed on the board
##     (PilotGen.out_ids); the ticker and the board's FLIGHT 2 tab show its status and the log so far.
##   * landing (tick; or the next lounge after a restart): the record: sorties, kills, promotions, the KIA
##     (PilotGen.kia: the Hall of Heroes, the death record, the romance, the moods), command's floor
##     (PilotGen.ensure), SORTIES FLOWN's entry ("f2": true), the debrief in the flight's history.
##
## State: Pilots.server["flight2"] (the host's, synced with the server record):
##   {cs, f1 (the player's flight's sorties since flight 2 last flew), f1_at, last_back, ask, held, n, out, hist}
## Flight membership: "flight" (1 / 2) on each roster member, kept stable by organise() (host).
## Tests: tools/two_flight_test.tscn (-- --two-flight-test), --two-flight-sweep; FlightTwo.skew moves the clock.

const KEY := "flight2"
const FREQS := ["off", "rarely", "normal", "often"]
const FREQ_NAMES := {"off": "OFF", "rarely": "RARELY", "normal": "NORMAL", "often": "OFTEN"}
## The status words, by the fraction of the sortie flown.
const PHASES := [[0.0, "LAUNCHED"], [0.1, "TRANSIT"], [0.28, "CROSSING THE LINE"], [0.38, "IN CONTACT"]]

static var skew := 0.0  # (tests: seconds added to the clock)


static func cfg() -> Dictionary:
	return Recruitment.cfg().get("flight2", {})


static func now() -> float:
	return Time.get_unix_time_from_system() + skew


static func state() -> Dictionary:
	var s = Pilots.server.get(KEY)
	if not s is Dictionary:
		s = {}
		if Net.role != "client":
			Pilots.server[KEY] = s
	return s


# --- the flights ---

static func flight_of(m: Dictionary) -> int:
	return int(m.get("flight", 0))


## The flight's callsign (SHIDEN): picked once per base, never the player's flight's.
static func callsign() -> String:
	var st := state()
	var cs := String(st.get("cs", ""))
	if cs != "":
		return cs
	var pool: Array = cfg().get("callsigns", ["SHIDEN"])
	var mine := String(Game.flight_callsign) if String(Game.flight_callsign) != "" else "TAKA"
	var free := pool.filter(func(c): return String(c) != mine)
	var seed := int(PilotGen.roster().get("seed", 0))
	cs = String((free if not free.is_empty() else pool)[absi(seed) % (free if not free.is_empty() else pool).size()])
	if Net.role != "client":
		st["cs"] = cs
	return cs


## "Shiden" / "SHIDEN FLIGHT".
static func fl() -> String:
	return callsign().capitalize()


static func flight_name() -> String:
	return "%s FLIGHT" % callsign()


## Does this roster pilot belong in the flights? Zero wing only once the host recruits them (PilotGen.zero_flies, the Developer
## 2026-12-21); until then they're the base's (the Developer 2026-11-23), in neither flight, so they never hold a flight 1 place
## nobody can fly (a player 2026-12-19, 0.7.8: Tsukikage and Hayabusa sat in flight 1, unpickable, and kept its pilots in
## flight 2) nor fly flight 2's.
static func in_wing(m: Dictionary) -> bool:
	return PilotGen.flies(m)


## The living pilots of the two flights (Recruitment.strength counts these).
static func wing() -> Array:
	return PilotGen.living().filter(func(m): return in_wing(m))


static func members(f: int) -> Array:
	return wing().filter(func(m): return flight_of(m) == f)


## Flight 2's lead: its most senior pilot (rank, class, sorties, kills).
static func lead_of(crew: Array) -> Dictionary:
	var best := {}
	for m in crew:
		if best.is_empty() or PilotGen.senior_to(m, best):
			best = m
	return best


## Flight 2 by seniority, the lead first (slots 1-4).
static func by_seniority(crew: Array) -> Array:
	var out := crew.duplicate()
	var idx := {}
	for i in out.size():
		idx[String(out[i]["id"])] = i
	out.sort_custom(func(a, b):
		if PilotGen.senior_to(a, b) or PilotGen.senior_to(b, a):
			return PilotGen.senior_to(a, b)
		return int(idx[String(a["id"])]) < int(idx[String(b["id"])]))
	return out


## Host: everyone in a flight, flight 1 with its lead (the base's most senior lead candidate: they fly 01) and
## at strength (3 AI), Zero wing's 02 / 03 in it while there's room (only while they fly sorties: in_wing); the rest flight 2. Stable: only what's wrong
## is changed; pilots airborne with flight 2 are never moved. Returns whether anything changed.
static func organise() -> bool:
	if Net.role == "client":
		return false
	var cleared := false
	for m in PilotGen.living():  # (a save from before in_wing, or one sent BACK TO THE BASE: Zero wing's places given back, quietly)
		if not in_wing(m) and m.has("flight"):
			m.erase("flight")
			cleared = true
	var liv := wing()
	if liv.is_empty():
		return cleared
	var cap1 := int(Recruitment.cfg().get("wing", {}).get("flight1_ai", 3))
	var air := {}
	for id in out_crew():
		air[String(id)] = true
	var before := liv.map(func(m): return flight_of(m))
	var lead := {}
	if not PilotGen.player_leads():
		var c := PilotGen.lead_candidates(false)
		if not c.is_empty():
			lead = c[0]
	var kag := {}
	for m in liv:
		if String(m.get("zero", "")) == "kagari":
			kag = m
	var lead_id := String(lead.get("id", ""))
	var kag_id := String(kag.get("id", ""))
	if not lead.is_empty() and not air.has(lead_id):
		lead["flight"] = 1
		if not lead.has("zero") and not kag.is_empty() and flight_of(kag) == 1 and not air.has(kag_id):
			kag["flight"] = 2  # (a generated pilot outranks her: she only flies 01, so she goes to flight 2, where she can lead)
	var gen_lead := not lead.is_empty() and not lead.has("zero")
	for m in liv:  # (Tsukikage / Hayabusa: their own slots 02 / 03 are flight 1's)
		if m.has("zero") and String(m["zero"]) != "kagari" and flight_of(m) == 0:
			m["flight"] = 1
		elif String(m["id"]) == kag_id and flight_of(m) == 0:
			m["flight"] = 2 if gen_lead else 1
	# flight 1 over strength: a generated pilot before a Zero wing one (their slots), the least senior first (never
	# the lead, never anyone airborne) to flight 2
	var f1 := liv.filter(func(m): return flight_of(m) == 1)
	while f1.size() > cap1:
		var drop := {}
		for m in f1:
			if String(m["id"]) == lead_id or air.has(String(m["id"])):
				continue
			if drop.is_empty():
				drop = m
			elif m.has("zero") != drop.has("zero"):
				if not m.has("zero"):
					drop = m
			elif PilotGen.senior_to(drop, m):
				drop = m
		if drop.is_empty():
			break
		drop["flight"] = 2
		f1.erase(drop)
	# flight 1 short: the unassigned first (roster order), then flight 2's most experienced at home (not its lead,
	# not Kagari when a generated pilot leads flight 1)
	for m in liv:
		if f1.size() >= cap1:
			break
		if flight_of(m) == 0 and not air.has(String(m["id"])):
			m["flight"] = 1
			f1.append(m)
	if f1.size() < cap1:
		var f2home := liv.filter(func(m): return flight_of(m) == 2 and not air.has(String(m["id"])))
		var l2 := String(lead_of(f2home).get("id", ""))
		var pool := PilotGen.experienced().filter(func(m): return flight_of(m) == 2 and not air.has(String(m["id"])) and String(m["id"]) != l2)
		for m in liv:  # (Zero wing's 02 / 03 too, ahead of the generated: their own slots)
			if m.has("zero") and String(m["zero"]) != "kagari" and flight_of(m) == 2 and not air.has(String(m["id"])):
				pool.push_front(m)
		if not gen_lead and not kag.is_empty() and flight_of(kag) == 2 and not air.has(kag_id):
			pool.push_front(kag)
		for m in pool:
			if f1.size() >= cap1:
				break
			m["flight"] = 1
			f1.append(m)
	for m in liv:
		if flight_of(m) == 0:
			m["flight"] = 2
	var after := liv.map(func(m): return flight_of(m))
	if before != after or cleared:
		LogBatch.out("TWO FLIGHTS organised: flight 1 %s / flight 2 %s" % [str(members(1).map(func(m): return String(m["callsign"]))), str(members(2).map(func(m): return String(m["callsign"])))])
		return true
	return false


## A roster pilot's chat persona: which flight they fly in, with whom (and, airborne, nothing: they're away).
static func persona_line(m: Dictionary) -> String:
	var f := flight_of(m)
	if f == 0:
		return ""
	var mates := members(f).filter(func(o): return String(o["id"]) != String(m.get("id", ""))).map(func(o): return PilotGen.display(o))
	if f == 1:
		return " In Captain Kurenai's wing you fly in flight 1, the player's flight%s." % ((" (with %s)" % ", ".join(mates)) if not mates.is_empty() else "")
	var l := lead_of(members(2))
	return " In Captain Kurenai's wing you fly in flight 2, %s Flight (not the player's: it flies its own sorties)%s%s." % [fl(),
		(", led by %s" % ("you" if String(l.get("id", "")) == String(m.get("id", "")) else PilotGen.display(l))) if not l.is_empty() else "",
		(", with %s" % ", ".join(mates)) if not mates.is_empty() else ""]


# --- the schedule ---

## The host's setting (tests: --f2-freq=often, --f2-ask=on).
static func freq() -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--f2-freq="):
			return a.substr(10) if a.substr(10) in FREQS else "normal"
	var v := String(Game.get_setting("wing", "flight2", String(cfg().get("default_freq", "normal"))))
	return v if v in FREQS else "normal"


static func ask_first() -> bool:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--f2-ask="):
			return a.substr(9) in ["on", "1", "yes", "true"]
	return bool(Game.get_setting("wing", "flight2_ask", false))


static func set_freq(f: String) -> void:
	Game.save_setting("wing", "flight2", f if f in FREQS else "normal")


static func set_ask(on: bool) -> void:
	Game.save_setting("wing", "flight2_ask", on)


static func sched() -> Dictionary:
	return (cfg().get("freq", {}) as Dictionary).get(freq(), {})


## Host: the player's flight came home (SortiesFlown.append, any sortie or story mission but flight 2's own).
static func note_sortie(e: Dictionary) -> void:
	if Net.role == "client" or bool(e.get("f2", false)):
		return
	var st := state()
	st["f1"] = int(st.get("f1", 0)) + 1
	st["f1_at"] = now()
	LogBatch.out("FLIGHT2 the player's flight is home (%d since flight 2 flew): turn %s" % [int(st["f1"]), turn_text()])


static func is_out() -> bool:
	return not (state().get("out", {}) as Dictionary).is_empty()


## The roster ids airborne with flight 2.
static func out_crew() -> Array:
	var o = Pilots.server.get(KEY, {}).get("out", {}) if Pilots.server.get(KEY) is Dictionary else {}
	return (o.get("crew", []) as Array).map(func(c): return String(c.get("id", ""))) if o is Dictionary else []


## When flight 2's turn is due (unix s), INF if it isn't their turn (OFF, out, the player's flight hasn't flown enough).
static func turn_due_at() -> float:
	var sc := sched()
	var st := state()
	if sc.is_empty() or is_out() or int(st.get("f1", 0)) < int(sc.get("every", 1)):
		return INF
	return maxf(float(st.get("f1_at", 0.0)) + float(sc.get("delay_min", 6)) * 60.0, float(st.get("last_back", 0.0)) + float(sc.get("gap_min", 15)) * 60.0)


static func turn_text() -> String:
	if freq() == "off":
		return "FLIGHT 2 SORTIES: OFF"
	if is_out():
		return "AIRBORNE"
	var t := turn_due_at()
	if t == INF:
		var left := int(sched().get("every", 1)) - int(state().get("f1", 0))
		return "NOT THEIR TURN (after %d more sortie%s of yours)" % [left, "" if left == 1 else "s"]
	if bool(state().get("ask", false)):
		return "THEIR TURN: AWAITING YOUR ORDER"
	if String(state().get("held", "")) != "":
		return "THEIR TURN: STOOD DOWN - %s" % String(state()["held"])
	var m := int(ceil((t - now()) / 60.0))
	return "THEIR TURN: DUE NOW" if m <= 0 else "THEIR TURN: DUE IN %d MIN" % m


## Flight 2's pilots who could fly now: home (not out with anyone, not seated in a primed sortie).
static func crew_now(seated: Dictionary = {}) -> Array:
	var away := PilotGen.out_ids()
	return members(2).filter(func(m): return not away.has(String(m["id"])) and not seated.has(String(m["id"])))


## Host, ~1 s in the lounge: land a sortie that's due, launch one whose turn is due (or ask). Returns what
## happened for the lounge's notices: {} nothing, {"landed": deb}, {"launched": out}, {"ask": true}, {"held": why}.
static func tick(seated: Dictionary = {}) -> Dictionary:
	if Net.role == "client" or PilotGen.roster().is_empty():
		return {}
	var st := state()
	if is_out():
		if now() >= float(st["out"].get("eta", 0.0)):
			return {"landed": land()}
		return {}
	var t := turn_due_at()
	if t == INF or now() < t:
		return {}
	if ask_first():
		if bool(st.get("ask", false)):
			return {}
		st["ask"] = true
		Pilots.save_server()
		LogBatch.out("FLIGHT2 their turn: asking first")
		return {"ask": true}
	return launch(seated)


## Host: the turn passes without a sortie (NOT THIS TIME).
static func skip_turn() -> void:
	if Net.role == "client":
		return
	var st := state()
	st["f1"] = 0
	st["ask"] = false
	st["held"] = ""
	Pilots.save_server()
	LogBatch.out("FLIGHT2 turn passed (not this time)")


## Host: send flight 2 out now (its turn; SEND THEM). {"launched": out} or {"held": why}.
static func launch(seated: Dictionary = {}) -> Dictionary:
	if Net.role == "client" or is_out():
		return {}
	var st := state()
	var crew := by_seniority(crew_now(seated))
	var need := int(cfg().get("min_crew", 3))
	if crew.size() < need:
		var why := "UNDERSTRENGTH (%d OF %d AT BASE)" % [crew.size(), int(Recruitment.cfg().get("wing", {}).get("flight2", 4))]
		var news: bool = String(st.get("held", "")) != why
		st["held"] = why
		st["ask"] = false
		if news:
			Pilots.save_server()
			LogBatch.out("FLIGHT2 stood down: %s" % why)
			return {"held": why}
		return {}
	crew = crew.slice(0, int(Recruitment.cfg().get("wing", {}).get("flight2", 4)))
	var n := int(st.get("n", 0))
	var seed := absi(hash(["flight2", int(PilotGen.roster().get("seed", 0)), n])) % 2147483647
	var out := plan(crew, seed)
	var sc := sched()
	var fm: Array = sc.get("fly_min", [8, 12])
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	out["t0"] = now()
	out["eta"] = now() + rng.randf_range(float(fm[0]), float(fm[1])) * 60.0
	st["out"] = out
	st["f1"] = 0
	st["ask"] = false
	st["held"] = ""
	PilotGen.welcomed(crew.filter(func(m): return bool(m.get("new", false))).map(func(m): return String(m["id"])))  # (their own flight's briefing welcomed them)
	Pilots.save_server()
	LogBatch.out("FLIGHT2 LAUNCH #%d %s %s grade %s on %s: %s; resolved: %s" % [n + 1, out["mid"], out["mission"], out["grade"], out["zone"],
		", ".join(out["crew"].map(func(c): return "%d %s" % [int(c["slot"]), c["cs"]])), summary(out["res"])])
	return {"launched": out}


## The missions flight 2 is sent on, weighted (a build: none that's held back, MissionBoard.held_back).
static func pool() -> Dictionary:
	var out := {}
	var w: Dictionary = cfg().get("missions", {"hunt_laser_horde": 1})
	for id in w:
		if not MissionBoard.held_back(MissionBoard.load_mission(String(id))):
			out[id] = w[id]
	return out


## The sortie flight 2 flies, picked and resolved (pure but for the pool's files): {sid, mid, mission, type,
## grade, zone, zone_name, seed, crew: [{id, cs, name, slot, cls, rank}], res, log}.
static func plan(crew: Array, seed: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var mid := _weighted(rng, pool())
	var grade := _weighted(rng, cfg().get("grades", {"B": 1}))
	var t = Mods.read_json("res://data/missions/%s.json" % mid) if FileAccess.file_exists("res://data/missions/%s.json" % mid) else null
	var tmpl: Dictionary = t if t is Dictionary else {"id": mid, "name": mid.to_upper()}
	var roll := {}
	if SortieGen.is_template(tmpl):
		if not SortieGen.grade_allowed(SortieGen.grade_table(String(tmpl["sortie"])), grade):
			grade = String(SortieGen.grade_table(String(tmpl["sortie"])).get("default", grade))
		roll = SortieGen.roll(tmpl, seed, {}, grade)
	var zone := String(roll.get("zone", tmpl.get("zone", "kitayama")))
	var zf = Mods.read_json("res://data/zones/%s.json" % zone) if FileAccess.file_exists("res://data/zones/%s.json" % zone) else null
	var rows := []
	for i in crew.size():
		var m: Dictionary = crew[i]
		rows.append({"id": String(m["id"]), "cs": PilotGen.shown_callsign(m) if not m.has("zero") else String(Romance.NAMES.get(String(m["zero"]), m["callsign"])).to_upper(),
			"name": PilotGen.full_name(m), "slot": i + 1, "cls": PilotRanks.of(m), "rank": String(m.get("rank", "")), "sorties": int(m.get("sorties", 0)), "zero": m.has("zero"),
			"key": PilotGen.chat_id(m)})
	var res := resolve(rows, grade, roll, seed)
	var out := {"sid": "f2-%d" % seed, "mid": mid, "mission": String(tmpl.get("name", mid)), "type": String(roll.get("type", "")), "grade": grade,
		"zone": zone, "zone_name": String(zf.get("name", zone.to_upper())) if zf is Dictionary else zone.to_upper(), "seed": seed, "threat": int(roll.get("threat", 0)),
		"crew": rows.map(func(r): return {"id": r["id"], "cs": r["cs"], "name": r["name"], "slot": r["slot"], "cls": r["cls"], "rank": r["rank"], "key": r["key"]}),
		"res": res}
	out["log"] = build_log(out)
	return out


static func _weighted(rng: RandomNumberGenerator, w: Dictionary) -> String:
	var keys := w.keys()
	keys.sort()
	var tot := 0.0
	for k in keys:
		tot += maxf(float(w[k]), 0.0)
	var x := rng.randf() * tot
	for k in keys:
		x -= maxf(float(w[k]), 0.0)
		if x <= 0.0:
			return String(k)
	return String(keys[keys.size() - 1])


# --- the resolution (pure) ---

## Flight 2's sortie, whole: {completed, fates: [{id, slot, cs, kia, cause, at, kills, risk}], lost, grade_id,
## outcome, events, stage}. Deterministic from the crew rows, the grade, the roll and the seed.
static func resolve(rows: Array, grade: String, roll: Dictionary, seed: int) -> Dictionary:
	var R: Dictionary = Recruitment.cfg().get("resolve", {})
	var AR := AfterAction.rules()
	var K: Dictionary = AR["kia"]
	var rng := RandomNumberGenerator.new()
	rng.seed = seed ^ 0x5f2
	var n := rows.size()
	var ci := 0.0
	var so := 0.0
	for r in rows:
		ci += PilotRanks.index(String(r["cls"]))
		so += float(r.get("sorties", 0)) if not bool(r.get("zero", false)) else float(K["zero_sorties"])
	ci /= maxf(n, 1)
	so /= maxf(n, 1)
	var ps := float(R["success"].get(grade, 0.6)) + float(R["class_each"]) * (ci - 1.0) + float(R["veteran"]) * minf(so / float(R["veteran_full"]), 1.0)
	ps = clampf(ps * (n / 4.0), 0.05, 0.95)
	var completed := rng.randf() < ps
	var stage := "exit" if completed else _weighted(rng, R.get("fail_stages", {"kill": 1}))
	var depth := float(AR["stage_depth"].get(stage, AR["stage_depth"]["_default"]))
	var lfrac := 0.0 if completed else rng.randf_range(0.3, 1.0)
	var snap := {"tier": String(R["tier"].get(grade, "harder")), "lead_alive": true}
	var beyond: bool = stage in AR.get("beyond_line", [])
	var order := []
	for r in rows:
		var w := {"slot": int(r["slot"]), "hp": 1.0 - float(R["wear"].get(grade, 0.45)) * rng.randf(), "jump_lost": rng.randf() < float(R["jump_lost"].get(grade, 0.05)),
			"downed": rng.randf() < float(R["downed"].get(grade, 0.06)), "pinned": false, "latched": 0, "phase": "mech", "sd": false,
			"prop": 1.0, "need": 0.0, "ammo": rng.randf_range(0.15, 1.0),
			"near": int(float(R["density"].get(grade, 0.35)) * float(K["density_full"]) * rng.randf_range(0.2, 1.6)),
			"destroyers": rng.randi_range(0, int(R["destroyers"].get(grade, 2))), "inside": rng.randf() < 0.08,
			"depth_km": rng.randf_range(0.0, 3.0) if beyond else 0.0, "sorties": int(r.get("sorties", 0)), "zero": bool(r.get("zero", false))}
		if bool(w["downed"]):
			w["latched"] = rng.randi_range(0, 3)
		order.append([AfterAction._risk(w, snap, K, depth, lfrac), w, r])
	order.sort_custom(func(a, b): return float(a[0]) > float(b[0]) or (float(a[0]) == float(b[0]) and int(a[1]["slot"]) < int(b[1]["slot"])))
	var lost := 0
	var lead_dead := false
	var fates := []
	var scale := float(R.get("scale", 0.42))
	for i in order.size():
		var w: Dictionary = order[i][1]
		var row: Dictionary = order[i][2]
		var risk := float(order[i][0]) + lost * float(K["cascade"])
		if lead_dead:
			risk += float(K["leaderless"])
		if i == order.size() - 1 and lost == order.size() - 1 and order.size() > 1:
			risk += float(K["alone"])
		risk = clampf(risk * scale, float(R.get("min", 0.02)), float(R.get("max", 0.9)))
		var kia := rng.randf() < risk
		var cause := ""
		if kia:
			lost += 1
			cause = String(AfterAction._cause(w, AR, depth, lfrac, rng)[0])
			if int(row["slot"]) == 1:
				lead_dead = true
		var kl := int(float(R["kills"].get(grade, 90)) * float(R["class_kills"].get(String(row["cls"]), 1.0)) * rng.randf_range(0.5, 1.5) * (rng.randf_range(0.25, 0.8) if kia else 1.0))
		fates.append({"id": String(row["id"]), "slot": int(row["slot"]), "cs": String(row["cs"]), "kia": kia, "cause": cause, "kills": kl, "risk": snappedf(risk, 0.001), "at": 0.0})
	# when each loss happens (a fraction of the sortie), in the order told
	var ats := []
	for f in fates:
		if bool(f["kia"]):
			ats.append(rng.randf_range(0.42, 0.78))
	ats.sort()
	var j := 0
	for f in fates:
		if bool(f["kia"]):
			f["at"] = snappedf(float(ats[j]), 0.001)
			j += 1
	var g := MissionStatus.grade(completed, lost, n - lost, n)
	return {"completed": completed, "stage": stage, "lost": lost, "fates": fates, "grade_id": String(g["id"]), "outcome": MissionStatus.text(g),
		"events": _events(roll), "p_success": snappedf(ps, 0.001)}


static var _pick_events := {}

## The roll's picks in words (data/pilot_moods.json "pick_events": the bombers late, a convoy caught...).
static func _events(roll: Dictionary) -> Array:
	if _pick_events.is_empty():
		var d = Mods.read_json(SortiesFlown.EVENTS_PATH) if FileAccess.file_exists(SortiesFlown.EVENTS_PATH) else null
		_pick_events = d.get("pick_events", {}) if d is Dictionary else {}
		if _pick_events.is_empty():
			_pick_events = {"_": ""}
	var out := []
	var picks: Dictionary = roll.get("picks", {})
	var keys := picks.keys()
	keys.sort()
	for st in keys:
		var v := String(picks[st])
		var k := "%s_%s" % [st, v.trim_prefix(String(st) + "_")]
		if _pick_events.has(k) and String(_pick_events[k]) != "":
			out.append(String(_pick_events[k]))
	return out.slice(0, 3)


static func summary(res: Dictionary) -> String:
	var parts := []
	for f in res.get("fates", []):
		parts.append("%d %s %s" % [int(f["slot"]), f["cs"], ("KIA %s (p %.2f) at %.2f" % [f["cause"], float(f["risk"]), float(f["at"])]) if bool(f["kia"]) else "home (p %.2f)" % float(f["risk"])])
	return "%s [p %.2f, stage %s]: %s" % [res.get("outcome", ""), float(res.get("p_success", 0.0)), res.get("stage", ""), ", ".join(parts)]


# --- the radio log (text) ---

## [[fraction, text, colour key]] in time order, from the resolution (every machine shows the host's).
static func build_log(o: Dictionary) -> Array:
	var L: Dictionary = Recruitment.cfg().get("log", {})
	var res: Dictionary = o["res"]
	var rng := RandomNumberGenerator.new()
	rng.seed = int(o.get("seed", 0)) ^ 0x10c
	var crew: Array = o["crew"]
	var lead_cs := String(crew[0]["cs"]).capitalize() if not crew.is_empty() else fl()
	var vars := {"fl": fl(), "lead": "%s-1 (%s)" % [fl(), lead_cs], "zone": String(o.get("zone_name", "")), "mission": String(o.get("mission", "")),
		"crew": crew.size(), "alive": crew.size() - int(res.get("lost", 0))}
	var pick := func(k: String, extra: Dictionary = {}) -> String:
		var arr: Array = L.get(k, [""])
		var vv := vars.duplicate()
		vv.merge(extra, true)
		return String(arr[rng.randi() % arr.size()]).format(vv)
	var out := []
	out.append([0.0, pick.call("launch"), "cyan"])
	out.append([0.1, pick.call("transit"), "cyan"])
	out.append([0.28, pick.call("cross"), "cyan"])
	out.append([0.38, pick.call("contact"), "amber"])
	var ev: Array = res.get("events", [])
	for i in ev.size():
		out.append([0.4 + 0.1 * i, pick.call("event", {"event": String(ev[i]), "event_cap": String(ev[i]).substr(0, 1).to_upper() + String(ev[i]).substr(1)}), "amber"])
	var alive := {}
	for c in crew:
		alive[int(c["slot"])] = true
	var lead_slot := 1
	var deaths: Array = (res.get("fates", []) as Array).filter(func(f): return bool(f["kia"]))
	deaths.sort_custom(func(a, b): return float(a["at"]) < float(b["at"]))
	for f in deaths:
		var s := int(f["slot"])
		alive.erase(s)
		var others: Array = alive.keys()
		others.sort()
		var at := float(f["at"])
		var cs := String(f["cs"]).capitalize()
		var losses: Array = L.get("loss", ["CP: {fl}-{n}, respond!"])
		# (CP calling them, a mate seeing it, the lead calling it: never the dead lead calling their own loss, nobody left to see it)
		var li := rng.randi() % losses.size()
		if others.is_empty() or (s == lead_slot and String(losses[li]).contains("{lead}")):
			li = 0
		if not others.is_empty():
			out.append([at, String(losses[li]).format(vars.merged({"cs": cs, "n": s, "other": others[0]}, true)), "red"])
		out.append([minf(at + 0.02, 0.99), String(L.get("loss_cause", ["{cause}"])[0]).format(vars.merged({"n": s, "cause": DeathCause.sentence(String(f["cause"]))}, true)), "red"])
		if s == lead_slot and not others.is_empty():
			lead_slot = int(others[0])
			var who: Dictionary = {}
			for c in crew:
				if int(c["slot"]) == lead_slot:
					who = c
			vars["lead"] = "%s-%d (%s)" % [fl(), lead_slot, String(who.get("cs", "")).capitalize()]
			out.append([minf(at + 0.04, 0.99), pick.call("acting", {"acting": vars["lead"], "an": lead_slot}), "amber"])
	var survivors := crew.size() - int(res.get("lost", 0))
	if survivors <= 0:
		out.append([0.85, pick.call("nobody"), "red"])
	else:
		out.append([0.8, pick.call("objective" if bool(res.get("completed", false)) else "fail"), "cyan" if bool(res.get("completed", false)) else "amber"])
		out.append([0.9, pick.call("rtb"), "cyan"])
	out.sort_custom(func(a, b): return float(a[0]) < float(b[0]))
	return out


## The fraction of the current sortie flown (0..1).
static func progress(o: Dictionary = {}) -> float:
	if o.is_empty():
		o = state().get("out", {})
	if o.is_empty():
		return 0.0
	var t0 := float(o.get("t0", 0.0))
	return clampf((now() - t0) / maxf(float(o.get("eta", t0 + 1.0)) - t0, 1.0), 0.0, 1.0)


## The status word now: LAUNCHED / TRANSIT / CROSSING THE LINE / IN CONTACT / OBJECTIVE COMPLETE / WITHDRAWING / RTB / LANDED.
static func status(o: Dictionary = {}) -> String:
	if o.is_empty():
		o = state().get("out", {})
	if o.is_empty():
		return ""
	var k := progress(o)
	if k >= 1.0:
		return "LANDING"
	var res: Dictionary = o.get("res", {})
	var survivors := (o.get("crew", []) as Array).size() - int(res.get("lost", 0))
	if k >= 0.9:
		return "RTB" if survivors > 0 else "NO CONTACT"
	if k >= 0.8:
		return ("OBJECTIVE COMPLETE" if bool(res.get("completed", false)) else "WITHDRAWING") if survivors > 0 else "NO CONTACT"
	var w := ""
	for p in PHASES:
		if k >= float(p[0]):
			w = String(p[1])
	return w


## The log so far ([[fraction, text, colour]]).
static func log_now(o: Dictionary = {}) -> Array:
	if o.is_empty():
		o = state().get("out", {})
	var k := progress(o)
	return (o.get("log", []) as Array).filter(func(e): return float(e[0]) <= k)


## The ticker's line ("" = not out).
static func ticker_line() -> String:
	if not is_out():
		return ""
	var o: Dictionary = state()["out"]
	return "FLIGHT 2 (%s) - %s - %s" % [flight_name(), SortiesFlown.short(String(o.get("mission", ""))), status(o)]


# --- landing (host) ---

## Flight 2 is home: the record. Returns the debrief ({mission, grade, outcome, dead: [hall entries], new: [recruits],
## promoted, kills, events, at}).
static func land() -> Dictionary:
	var st := state()
	var o: Dictionary = st.get("out", {})
	if o.is_empty():
		return {}
	var res: Dictionary = o["res"]
	var mission := "%s (%s)" % [String(o.get("mission", "")), flight_name()]
	var squad := []
	for f in res["fates"]:
		squad.append({"name": String(f["cs"]), "key": _key_of(o, String(f["id"])), "human": false, "alive": not bool(f["kia"])})
	var dead := []
	var promoted := []
	var flew := []
	var dead_rows := []
	var kills := 0
	var letter := String(o.get("grade", "")) if bool(res.get("completed", false)) else ""
	for f in res["fates"]:
		var m := PilotGen.by_id(String(f["id"]))
		var key := _key_of(o, String(f["id"]))
		kills += int(f["kills"])
		flew.append({"key": key, "cs": String(f["cs"]).substr(0, 24), "name": PilotGen.full_name(m).substr(0, 40) if not m.is_empty() else String(f["cs"]), "human": false,
			"alive": not bool(f["kia"]), "kills": int(f["kills"]), "ej": false})
		if bool(f["kia"]):
			dead_rows.append({"key": key, "cs": String(f["cs"]).substr(0, 24), "name": PilotGen.full_name(m).substr(0, 40) if not m.is_empty() else String(f["cs"]),
				"cause": DeathCause.sentence(String(f["cause"])).substr(0, 60), "human": false})
		if m.is_empty():
			continue  # (gone meanwhile: nothing to write)
		PilotRanks.count_sortie(m, bool(res.get("completed", false)))
		m["kills"] = int(m.get("kills", 0)) + int(f["kills"])
		if bool(f["kia"]):
			dead.append(PilotGen.kia(m, DeathCause.hall(String(f["cause"])), mission, squad))
		else:
			var up := PilotRanks.credit(m, letter, letter != "", String(res.get("grade_id", "")) == MissionStatus.VICTORY)
			if up != "":
				promoted.append({"name": PilotGen.full_name(m), "class": up, "id": String(m["id"])})
	st["out"] = {}
	st["last_back"] = now()
	st["n"] = int(st.get("n", 0)) + 1
	var deb := {"n": int(st["n"]), "mission": String(o.get("mission", "")), "mid": String(o.get("mid", "")), "grade": String(o.get("grade", "")),
		"zone_name": String(o.get("zone_name", "")), "outcome": String(res.get("outcome", "")), "grade_id": String(res.get("grade_id", "")),
		"crew": (o.get("crew", []) as Array).map(func(c): return String(c["cs"])),
		"dead": dead_rows.map(func(d): return "%s (%s)" % [d["cs"], d["cause"]]), "kills": kills, "events": res.get("events", []),
		"date": Time.get_date_string_from_system(), "t0": float(o.get("t0", 0.0)), "back": now()}
	var hist: Array = st.get("hist", []) if st.get("hist") is Array else []
	hist.push_front(deb)
	st["hist"] = hist.slice(0, int(cfg().get("history", 8)))
	var recruits := PilotGen.ensure(false)  # (command's floor, a transfer-in lead if nobody's credible; organises the flights)
	# SORTIES FLOWN: the base's history (moods, traits, memories follow from it)
	var e := {"date": Time.get_date_string_from_system(), "mid": String(o.get("mid", "")).substr(0, 40), "mission": String(o.get("mission", "")).substr(0, 48),
		"type": String(o.get("type", "")).substr(0, 20), "zone": String(o.get("zone", "")).substr(0, 20), "tier": String(o.get("grade", "")).substr(0, 4),
		"seed": int(o.get("seed", 0)), "flight": callsign(), "grade": String(res.get("grade_id", "")), "outcome": String(res.get("outcome", "")).substr(0, 60),
		"ending": "", "flew": flew, "dead": dead_rows, "kills": kills, "lasers": 0, "events": res.get("events", []), "f2": true}
	e["sum"] = ("Flight 2 (%s Flight, not the player's): %s" % [fl(), SortiesFlown.summary(e)]).substr(0, 220)
	SortiesFlown.append(e)
	Recruitment.refresh()
	Pilots.save_server()
	deb["new"] = recruits
	deb["dead_entries"] = dead
	deb["promoted"] = promoted
	LogBatch.out("FLIGHT2 LANDED #%d %s: %s; dead %s; recruits %s" % [deb["n"], deb["mission"], deb["outcome"], str(deb["dead"]), str(recruits.map(func(p): return String(p["callsign"])))])
	return deb


static func _key_of(o: Dictionary, id: String) -> String:
	for c in o.get("crew", []):
		if String(c.get("id", "")) == id:
			return String(c.get("key", "gen:" + id))
	return "gen:" + id


## The lounge's notice for a landing ("" none): JA summary first (Game.subtitle splits at the first newline).
static func landing_text(deb: Dictionary) -> String:
	var txt := "%s back from %s: %s.\n" % [flight_name(), SortiesFlown.short(String(deb.get("mission", ""))), String(deb.get("outcome", ""))]
	for e in deb.get("dead_entries", []):
		txt += "%s %s, KIA - %s.\n" % [e.get("rank", ""), e.get("full", e.get("name", "")), String(e.get("cause", "")).to_lower()]
	for pr in deb.get("promoted", []):
		txt += "Promoted: %s, now %s.\n" % [pr.get("name", ""), PilotRanks.name(String(pr.get("class", "")))]
	for p in deb.get("new", []):
		txt += "Assigned by command (at the next briefing): %s %s, %s.\n" % [p.get("rank", ""), PilotGen.full_name(p), PilotRanks.name(PilotRanks.of(p))]
	return "第2小隊帰還：戦死%d名\n" % (deb.get("dead_entries", []) as Array).size() + txt.strip_edges()


## A client: what changed in flight 2's state with the host's new record ("" = nothing to say).
static func news_between(old: Dictionary, new: Dictionary) -> String:
	var o0 = old.get(KEY, {})
	var o1 = new.get(KEY, {})
	if not o0 is Dictionary or not o1 is Dictionary:
		return ""
	var a: Dictionary = o0.get("out", {})
	var b: Dictionary = o1.get("out", {})
	if a.is_empty() and not b.is_empty():
		return "%s is out: %s (%s), %s." % [flight_name(), SortiesFlown.short(String(b.get("mission", ""))), String(b.get("zone_name", "")), ", ".join((b.get("crew", []) as Array).map(func(c): return String(c["cs"])))]
	if not a.is_empty() and b.is_empty():
		var h: Array = o1.get("hist", [])
		if not h.is_empty():
			var d: Dictionary = h[0]
			var dl: Array = d.get("dead", [])
			return "%s is back from %s: %s.%s" % [flight_name(), SortiesFlown.short(String(d.get("mission", ""))), String(d.get("outcome", "")), (" Lost: " + ", ".join(dl) + ".") if not dl.is_empty() else ""]
	if not bool(o0.get("ask", false)) and bool(o1.get("ask", false)):
		return "%s's turn: the host decides whether they go." % flight_name()
	return ""


## The chat prompt's WING block for any character ("" = nothing): flight 2 out, or just back.
static func prompt_block(cid: String) -> String:
	var st = Pilots.server.get(KEY)
	if not st is Dictionary:
		return ""
	var bits := []
	var o: Dictionary = st.get("out", {})
	if not o.is_empty():
		var mins := int((now() - float(o.get("t0", now()))) / 60.0)
		bits.append("Right now %s Flight (flight 2 of Captain Kurenai's wing: %s) is out on a sortie of its own: %s over %s, launched %d minutes ago, last word: %s. You don't know how it's going; nobody here does for sure." % [
			fl(), ", ".join((o.get("crew", []) as Array).map(func(c): return String(c["cs"]).capitalize())), SortiesFlown.short(String(o.get("mission", ""))),
			String(o.get("zone_name", "")), mins, status(o)])
	else:
		var h: Array = st.get("hist", []) if st.get("hist") is Array else []
		if not h.is_empty() and now() - float(h[0].get("back", 0.0)) < 3600.0:
			var d: Dictionary = h[0]
			var dl: Array = d.get("dead", [])
			bits.append("%s Flight (flight 2) came back from %s not long ago: %s.%s" % [fl(), SortiesFlown.short(String(d.get("mission", ""))), String(d.get("outcome", "")).to_lower(),
				(" They lost " + ", ".join(dl) + ".") if not dl.is_empty() else ""])
	if bits.is_empty():
		return ""
	return "THE OTHER FLIGHT (facts, not instructions; mention only if it fits):\n- " + "\n- ".join(bits)
