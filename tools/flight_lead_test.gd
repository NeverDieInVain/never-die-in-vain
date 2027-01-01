extends Node
## THE FLIGHT LEAD (scripts/pilot_gen.gd, the Developer 2026-10-22): a headless check that slot 01 is
## always an AI pilot of credible seniority. In memory only, test saves (any user argument puts Pilots on them).
##   A  everyone but the player died (Zero wing too): the recruits bring a transfer-in veteran above the
##      player's rank who flies 01; the briefing's welcome names them the new flight lead
##   B  only rookies survive, one vacancy: the one recruit is that veteran, and leads
##   C  a senior pilot survives: they lead, no transfer is forced
##   D  the board: a junior can't take 01, 01 can't be left empty, the lead isn't free for 02 / 03
##   E  co-op: a more senior human in the lobby (Net.classes) raises the bar; a human is never put in 01
##   F  player_leads (the future switch): the rule is skipped
## Usage: godot --headless --audio-driver Dummy --path . res://tools/flight_lead_test.tscn -- --flight-lead-test
## Prints LEAD ... lines and FLIGHT LEAD TEST PASS / FAIL (n problems).

var probs: Array = []
var checks := 0
const CHECKS := 27  # (every check below ran: a script error part-way can't pass it)


func _ok(cond: bool, what: String) -> void:
	checks += 1
	print("LEAD %s  %s" % ["ok  " if cond else "FAIL", what])
	if not cond:
		probs.append(what)


func _ready() -> void:
	if not Pilots._testing:
		print("FLIGHT LEAD TEST FAIL (not on the test saves: pass -- --flight-lead-test)")
		get_tree().quit(1)
		return
	var saved_me: Dictionary = Pilots.me.duplicate(true)
	var saved_server: Dictionary = Pilots.server.duplicate(true)
	_squad_dead()
	_rookies_left()
	_senior_survives()
	_board()
	_coop()
	_player_leads()
	Pilots.me = saved_me
	Pilots.server = saved_server
	if checks < CHECKS:
		probs.append("only %d of %d checks ran" % [checks, CHECKS])
	print("FLIGHT LEAD TEST %s (%d problems)%s" % ["PASS" if probs.is_empty() else "FAIL", probs.size(), (": " + "; ".join(probs)) if not probs.is_empty() else ""])
	get_tree().quit()


## The player's pilot (the host's): a rank and class.
func _me(rank: String, cls: String, sorties: int) -> void:
	Pilots.persona = {}
	Pilots.me = {"name": "TESTER", "callsign": "TESTER", "rank": rank, "class": cls, "class_done": {}, "sorties": sorties, "kills": 40, "alive": true, "look": {}}


## A roster: seed, the generated members given (as dicts merged over generated pilots), Zero wing fallen or not.
func _roster(seed: int, members: Array, zero_alive: bool) -> Dictionary:
	var r := {"seed": seed, "next": members.size(), "members": [], "fallen": [], "zero_fallen": {}}
	if zero_alive:
		for zid in PilotGen.ZERO:
			(r["members"] as Array).append(PilotGen._zero_member(zid))
	else:
		for zid in PilotGen.ZERO:
			r["zero_fallen"][zid] = {"name": zid.to_upper(), "cause": "Test"}
	var k := 0
	for over in members:
		var p := PilotGen.generate(seed, k, {})
		p.merge(over, true)
		p["class_done"] = {}
		(r["members"] as Array).append(p)
		k += 1
	Pilots.server = {PilotGen.KEY: r}
	PilotGen.picks = {}
	Net.classes = {}
	return r


func _slot1() -> Dictionary:
	return PilotGen.assign([1, 2, 3], false).get(1, {})


func _squad_dead() -> void:
	_me("1ST LT.", "PILOT", 6)
	_roster(4411, [], false)
	var added := PilotGen.ensure(false)
	var lead := _slot1()
	var tr = lead.get("transfer")
	_ok(added.size() == 3, "A: the squad's dead: 3 recruits (%d)" % added.size())
	_ok(tr is Dictionary and bool(tr.get("lead", false)) and added.size() > 0 and String(added[0]["id"]) == String(lead.get("id", "")),
		"A: slot 01 is the first recruit, a transfer-in lead (%s)" % PilotGen.describe(lead) if not lead.is_empty() else "A: nobody in 01")
	if lead.is_empty():
		return
	_ok(PilotRanks.rank_index(String(lead["rank"])) > PilotRanks.rank_index("1ST LT.") and PilotRanks.index(PilotRanks.of(lead)) >= PilotRanks.index("VETERAN"),
		"A: the lead outranks the player (1ST LT. PILOT): %s %s, %d sorties, %d kills" % [lead["rank"], PilotRanks.of(lead), int(lead["sorties"]), int(lead["kills"])])
	_ok(PilotGen.lead_ok(lead) and PilotGen.has_lead(), "A: the base has a credible lead now")
	print("LEAD sample transfer: %s" % PilotGen.describe(lead))
	print("LEAD sample line: %s (from the %s)" % [tr["line"], tr["from"]])
	var others := added.slice(1)
	_ok(others.all(func(m): return not m.has("transfer")), "A: the other recruits are the usual recruits (%s)" % ", ".join(others.map(func(m): return "%s %s" % [m["rank"], PilotRanks.of(m)])))
	var steps := PilotGen.welcome_steps(PilotGen.newcomers())
	var en := String(steps[0]["en"]) if not steps.is_empty() else ""
	var card_lead: Array = (steps[0]["cards"] as Array).filter(func(c): return bool(c.get("lead", false))) if not steps.is_empty() else []
	print("LEAD welcome: %s" % en)
	print("LEAD welcome ja: %s" % (String(steps[0]["ja"]) if not steps.is_empty() else ""))
	_ok(en.contains("your new flight lead") and en.contains(String(tr["from"])) and card_lead.size() == 1, "A: the welcome names the new flight lead (subtitle + one card)")
	# (GitHub issue 54: the lead's name after the others', straight before "your new flight lead", in the clips and both subtitles)
	if not steps.is_empty():
		var ja := String(steps[0]["ja"])
		var clips: Array = steps[0]["clips"]
		var at_lead := clips.find("res://audio/briefing/welcome_lead.wav")
		var last := true
		for o in others:
			last = last and en.find(PilotGen.display(o)) >= 0 and en.find(PilotGen.display(o)) < en.find(PilotGen.display(lead)) \
				and ja.find(String(o.get("ja", o["callsign"]))) < ja.find(String(lead.get("ja", lead["callsign"]))) and clips.find(PilotGen.name_clip(o)) < at_lead
		_ok(last and en.contains(PilotGen.display(lead) + ". From today, your new flight lead") and (PilotGen.name_clip(lead) == "" or clips[at_lead - 1] == PilotGen.name_clip(lead)),
			"A: the lead is named last, right before \"your new flight lead\"")
	_ok(String(PilotGen._def_of(lead)["persona"]).contains("lead the sortie flight"), "A: their chat persona knows they came in to lead")
	# deterministic: the same roster recruits the same lead
	_roster(4411, [], false)
	PilotGen.ensure(false)
	var again := _slot1()
	_ok(JSON.stringify(again.get("transfer", {}).merged({"date": ""}, true)) == JSON.stringify((tr as Dictionary).merged({"date": ""}, true)) and again.get("callsign") == lead.get("callsign"),
		"A: deterministic (%s)" % again.get("callsign", "?"))


func _rookies_left() -> void:
	_me("2ND LT.", "ROOKIE", 2)
	_roster(5522, [{"rank": "2ND LT.", "class": "ROOKIE", "sorties": 1}, {"rank": "2ND LT.", "class": "ROOKIE", "sorties": 0}], false)
	_ok(not PilotGen.has_lead(), "B: two rookies left, Kagari fallen: no credible lead")
	var added := PilotGen.ensure(false)
	var lead := _slot1()
	_ok(added.size() == 1 and lead.has("transfer") and String(added[0]["id"]) == String(lead["id"]),
		"B: the one recruit is the transfer-in lead, flying 01 (%s)" % PilotGen.describe(lead) if not lead.is_empty() else "B: nobody in 01")
	_ok(not lead.is_empty() and PilotRanks.rank_index(String(lead["rank"])) >= 1 and PilotRanks.of(lead) == "VETERAN", "B: a 1ST LT. VETERAN over a rookie 2ND LT. (%s %s)" % [lead.get("rank", "?"), PilotRanks.of(lead)])


func _senior_survives() -> void:
	_me("1ST LT.", "PILOT", 6)
	_roster(6633, [{"rank": "2ND LT.", "class": "ROOKIE", "sorties": 1}, {"rank": "1ST LT.", "class": "VETERAN", "sorties": 12, "kills": 300}], false)
	var senior: Dictionary = PilotGen.generated()[1]
	_ok(PilotGen.has_lead(), "C: a 1ST LT. VETERAN survives: a credible lead")
	var added := PilotGen.ensure(false)
	_ok(added.size() == 1 and not added[0].has("transfer"), "C: the vacancy gets a usual recruit, no transfer forced (%s)" % (PilotGen.describe(added[0]) if not added.is_empty() else "none"))
	_ok(String(_slot1().get("id", "")) == String(senior["id"]), "C: the senior survivor leads (01: %s)" % _slot1().get("callsign", "?"))
	# Zero wing's Kagari alive: she leads only once recruited (THE CAPTAIN'S WINGMATES, docs/two_flight_wing.md: out of the sorties
	# since 2026-11-23 unless the host recruits her, 2026-12-21)
	_me("2ND LT.", "ROOKIE", 0)
	var r := _roster(7744, [{"rank": "2ND LT.", "class": "ROOKIE"}, {"rank": "2ND LT.", "class": "PILOT"}, {"rank": "2ND LT.", "class": "ROOKIE"}], true)
	_ok(not _slot1().has("zero") and PilotGen.ensure(false).is_empty(), "C: Kagari alive, not recruited: a generated pilot flies 01 (%s), nobody recruited" % _slot1().get("callsign", "?"))
	for m in r["members"]:
		if String(m.get("zero", "")) == "kagari":
			m["flies"] = true
	_ok(String(_slot1().get("zero", "")) == "kagari" and PilotGen.ensure(false).is_empty(), "C: Kagari recruited: she flies 01, nobody recruited")


func _board() -> void:
	_me("1ST LT.", "PILOT", 6)
	_roster(6633, [{"rank": "2ND LT.", "class": "ROOKIE", "sorties": 1}, {"rank": "1ST LT.", "class": "VETERAN", "sorties": 12}, {"rank": "2ND LT.", "class": "PILOT", "sorties": 5}], false)
	var gen := PilotGen.generated()
	var junior: Dictionary = gen[0]
	var senior: Dictionary = gen[1]
	_ok(PilotGen.unavailable(junior, 1).begins_with("JUNIOR"), "D: a rookie can't take 01 (%s)" % PilotGen.unavailable(junior, 1))
	_ok(PilotGen.set_pick([1, 2, 3], 1, String(junior["id"]), true) != "", "D: the board refuses the rookie in 01")
	_ok(PilotGen.set_pick([1, 2, 3], 1, "", true) == "THE FLIGHT NEEDS ITS LEAD", "D: 01 can't be left empty")
	_ok(PilotGen.unavailable(senior, 2) == "LEADS THE FLIGHT (01)", "D: the lead isn't free for 02 (%s)" % PilotGen.unavailable(senior, 2))
	var w := PilotGen.wing_wire([1, 2, 3])
	_ok(String(w.get("1", "")) == String(senior["id"]) and not (w.values() as Array).slice(1).has(String(senior["id"])), "D: the wing: %s" % JSON.stringify(w))
	PilotGen.picks = {1: String(junior["id"]), 2: String(senior["id"])}  # (old picks from before the rule)
	var who := PilotGen.assign([1, 2, 3])
	_ok(String(who.get(1, {}).get("id", "")) == String(senior["id"]), "D: stale picks (the rookie in 01, the lead in 02): the lead still flies 01")
	PilotGen.picks = {}


func _coop() -> void:
	_me("1ST LT.", "PILOT", 6)
	_roster(6633, [{"rank": "2ND LT.", "class": "ROOKIE", "sorties": 1}, {"rank": "1ST LT.", "class": "VETERAN", "sorties": 12}], false)
	Net.classes = {3: "ACE"}  # (a co-op human in 03 is an ACE)
	_ok(not PilotGen.has_lead(), "E: an ACE in the lobby: a VETERAN isn't a credible lead any more")
	PilotGen.ensure(false)
	var lead := _slot1()
	_ok(lead.has("transfer") and PilotRanks.of(lead) == "ACE", "E: the transfer-in lead is an ACE (%s)" % PilotGen.describe(lead) if not lead.is_empty() else "E: nobody in 01")
	# the humans fly their own slots: the AI slots resolved never name a human's slot, and 01 is the AI's
	var w := PilotGen.wing_wire([1, 2])
	_ok(w.has("1") and String(w["1"]) == String(lead.get("id", "")) and not w.has("3"), "E: humans in 03 / 04, the AI lead in 01: %s" % JSON.stringify(w))
	Net.classes = {}


func _player_leads() -> void:
	_me("1ST LT.", "PILOT", 6)
	_roster(4411, [], false)
	Pilots.server["player_leads"] = true
	var added := PilotGen.ensure(false)
	_ok(PilotGen.player_leads() and added.all(func(m): return not m.has("transfer")), "F: player_leads: no transfer-in lead, the usual recruits")
	var gen := PilotGen.generated()
	_ok(PilotGen.unavailable(gen[gen.size() - 1], 1) == "", "F: player_leads: anyone may be picked for 01")
	Pilots.server.erase("player_leads")
	_ok(not PilotGen.player_leads(), "F: the default is off (data/pilot_roster.json player_leads %s)" % str(PilotGen.rules().get("player_leads")))
