extends Node
## THE CAPTAIN'S WINGMATES (the Developer 2026-12-21: "kagari, tsuki hayabusa all quite popular and people want them in their
## general multiplayer sorties ... can you add them so they can be recruited"; docs/two_flight_wing.md section 2). A headless
## check on the test saves (any user argument puts Pilots on them; nothing of the real saves is touched):
##   A  a fresh base: the RECRUITMENT tab lists the three, none in the wing (3 of 7), each waits at home (romance)
##   B  RECRUIT Tsukikage: in the wing, flight 1, the board's WING flies her in 02 (her own slot only); a guest's copy of the
##      record agrees; a guest can't recruit or send her back; the tab shows her flight and BACK TO THE BASE
##   C  RECRUIT Kagari under a generated senior lead: flight 2 (she flies 01 only); a base where she's the senior: flight 1, 01
##   D  BACK TO THE BASE: out of the flights, the vacancy back, waits at home again; not while she's out with flight 2
##   E  a full wing: RECRUIT greyed NO VACANCY on the tab, and refused
##   F  the dead aren't listed, nor recruitable
##   G  a save from before (Zero wing holding flights, nobody recruited): as today, generated pilots only
## Usage: godot --headless --audio-driver Dummy --path . res://tools/zero_recruit_test.tscn -- --zero-recruit-test
## Prints ZR ... lines and ZERO RECRUIT TEST PASS / FAIL.
## Windowed: ... res://tools/zero_recruit_test.tscn -- --zero-recruit-shot=<dir>: the base on a fresh test base, the MISSION
## BOARD's RECRUITMENT tab (recruit_zero_before.png), then RECRUIT Tsukikage (recruit_zero_after.png). Quits.

var probs: Array = []


func _ok(cond: bool, what: String) -> void:
	print("ZR %s  %s" % ["ok  " if cond else "FAIL", what])
	if not cond:
		probs.append(what)


## The lobby the board's tab is built for, as little of it as BoardWingTabs uses.
class StubL extends Node:
	var primed := false
	var roster_npcs = null

	func _label(t: String, _size: int, _col: Color) -> Label:
		var l := Label.new()
		l.text = t
		return l

	func _small_button(t: String, cb: Callable) -> Button:
		var b := Button.new()
		b.text = t
		b.pressed.connect(cb)
		return b

	func _button(t: String, cb: Callable) -> Button:
		return _small_button(t, cb)

	func _wing_face(_m: Dictionary) -> Texture2D:
		return null

	func _is_leader() -> bool:
		return false

	func _open_board() -> void:
		pass


func _ready() -> void:
	if not Pilots._testing:
		print("ZERO RECRUIT TEST FAIL (not on the test saves: pass -- --zero-recruit-test)")
		get_tree().quit(1)
		return
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--zero-recruit-shot="):
			_shots(a.substr(20))
			return
	var saved_me: Dictionary = Pilots.me.duplicate(true)
	var saved_server: Dictionary = Pilots.server.duplicate(true)
	_fresh()
	_kagari()
	_release()
	_full()
	_dead()
	_old_save()
	Pilots.me = saved_me
	Pilots.server = saved_server
	PilotGen.picks = {}
	FlightTwo.skew = 0.0
	print("ZERO RECRUIT TEST %s%s" % ["PASS" if probs.is_empty() else "FAIL", (": " + "; ".join(probs)) if not probs.is_empty() else ""])
	get_tree().quit()


func _me(rank: String, cls: String) -> void:
	Pilots.persona = {}
	Pilots.me = {"name": "TESTER", "callsign": "TESTER", "rank": rank, "class": cls, "class_done": {}, "sorties": 2, "kills": 30, "alive": true, "look": {}}


## A brand-new base (founding: Zero wing and command's first three, a transfer-in lead among them: a rank above the
## player's, a VETERAN with 14+ sorties, so senior to Kagari).
func _founding() -> void:
	Pilots.server = {"rooms": {}, "hall": [], FlightTwo.KEY: {"cs": "SHIDEN", "f1": 0}}
	PilotGen.picks = {}
	Net.classes = {}
	FlightTwo.skew = 0.0
	PilotGen.ensure(false)
	print("ZR   founded base seed %d: %s" % [int(PilotGen.roster().get("seed", 0)), ", ".join(PilotGen.living().map(func(m): return "%s %s %s %d" % [m["callsign"], m["rank"], PilotRanks.of(m), int(m.get("sorties", 0))]))])


func _cs(arr: Array) -> String:
	return ", ".join(arr.map(func(m): return String(m["callsign"])))


func _z(zid: String) -> Dictionary:
	return PilotGen.by_id("zero:" + zid)


func _wing() -> String:
	var who := PilotGen.board_wing([1, 2, 3])
	return ", ".join([1, 2, 3].map(func(s): return "0%d %s" % [s, String((who[s] as Dictionary).get("callsign", "(EMPTY)"))]))


## The tab built on a stub lobby: its Zero wing rows and buttons by name.
func _tab(as_guest := false) -> Dictionary:
	var L := StubL.new()
	add_child(L)
	var box := VBoxContainer.new()
	L.add_child(box)
	var was: String = Net.role
	if as_guest:
		Net.role = "client"
	BoardWingTabs.build(L, box, "recruit")
	Net.role = was
	var out := {}
	for n in box.find_children("*", "", true, false):
		if String(n.name).begins_with("zero_row_") or String(n.name).begins_with("recruit_zero_") or String(n.name).begins_with("release_zero_"):
			out[String(n.name)] = n
	var heads := box.find_children("*", "Label", true, false).filter(func(l): return (l as Label).text == "THE CAPTAIN'S WINGMATES")
	out["_heading"] = not heads.is_empty()
	var lines := []
	for k in out:
		if k.begins_with("zero_row_"):
			for l in (out[k] as Node).find_children("*", "Label", true, false):
				lines.append((l as Label).text)
			for b in (out[k] as Node).find_children("*", "Button", true, false):
				lines.append("[%s%s]" % [(b as Button).text, " greyed" if (b as Button).disabled else ""])
	print("ZR   tab%s: %s" % [" (guest)" if as_guest else "", " | ".join(lines) if not lines.is_empty() else "no wingmates group"])
	L.queue_free()
	return out


func _fresh() -> void:
	print("ZR ===== A/B: a fresh base, then RECRUIT Tsukikage")
	_me("2ND LT.", "PILOT")
	_founding()
	var at := Recruitment.zero_at_base()
	print("ZR fresh base: flight 1 %s / flight 2 %s / %s" % [_cs(FlightTwo.members(1)), _cs(FlightTwo.members(2)), BoardWingTabs._strength_line()])
	_ok(at.map(func(m): return String(m["zero"])) == ["kagari", "tsukikage", "hayabusa"], "A: RECRUITMENT lists Kagari, Tsukikage, Hayabusa (%s)" % _cs(at))
	_ok(Recruitment.strength() == 3 and Recruitment.vacancies() == 4 and not FlightTwo.wing().any(func(m): return m.has("zero")), "A: none in the wing: 3 of 7, 4 vacancies (%d, %d)" % [Recruitment.strength(), Recruitment.vacancies()])
	_ok(Pilots.ZERO_WING.all(func(c): return Romance.waits_at_home(c)), "A: each waits at home (romance)")
	_ok(not PilotGen.board_wing([1, 2, 3]).values().any(func(m): return (m as Dictionary).has("zero")), "A: the board's WING is generated pilots only (%s)" % _wing())
	var t := _tab()
	_ok(t["_heading"] and t.has("zero_row_kagari") and t.has("zero_row_tsukikage") and t.has("zero_row_hayabusa") and t.has("recruit_zero_tsukikage") and not (t["recruit_zero_tsukikage"] as Button).disabled,
		"A: the tab: THE CAPTAIN'S WINGMATES, three rows, RECRUIT open")
	# B: RECRUIT Tsukikage
	_ok(Recruitment.recruit("zero:tsukikage") == "", "B: RECRUIT Tsukikage")
	var ts := _z("tsukikage")
	print("ZR after: flight 1 %s / flight 2 %s / WING %s / %s" % [_cs(FlightTwo.members(1)), _cs(FlightTwo.members(2)), _wing(), BoardWingTabs._strength_line()])
	_ok(PilotGen.zero_flies(ts) and FlightTwo.flight_of(ts) == 1 and Recruitment.strength() == 4 and Recruitment.vacancies() == 3, "B: in the wing, flight 1, 4 of 7 (%d)" % Recruitment.strength())
	_ok(FlightTwo.members(1).size() == 3 and FlightTwo.members(2).size() == 1, "B: flight 1 kept at 3 (a generated pilot to flight 2)")
	var who := PilotGen.assign([1, 2, 3], false)
	_ok(String((who.get(2, {}) as Dictionary).get("id", "")) == "zero:tsukikage" and not (who.get(1, {}) as Dictionary).has("zero") and not (who.get(3, {}) as Dictionary).has("zero"), "B: the WING flies her in 02 (%s)" % _wing())
	_ok(PilotGen.choices(2)[0].get("id", "") == "zero:tsukikage" and not PilotGen.choices(3).any(func(m): return String(m["id"]) == "zero:tsukikage") and PilotGen.unavailable(ts, 3) == "FLIES 02 ONLY",
		"B: her own slot only (02's pick list has her first; 03: %s)" % PilotGen.unavailable(ts, 3))
	_ok(not Romance.waits_at_home("tsukikage") and Romance.waits_at_home("kagari"), "B: she's a wingmate now (romance: no longer waits at home); Kagari still waits")
	_ok(Recruitment.recruit("zero:tsukikage") == "ALREADY IN THE WING", "B: recruited once")
	_ok(Recruitment.zero_at_base().size() == 2, "B: the tab's at-the-base list is 2")
	t = _tab()
	_ok(t.has("release_zero_tsukikage") and not t.has("recruit_zero_tsukikage"), "B: the tab: her row shows BACK TO THE BASE, no RECRUIT")
	# the guest's copy (the "server" lounge message, as sent)
	var host_copy: Dictionary = Pilots.server.duplicate(true)
	var wire = JSON.parse_string(JSON.stringify(Pilots.server))
	var was: String = Net.role
	Net.role = "client"
	Pilots.server = wire
	var gw := PilotGen.assign([1, 2, 3], false)
	_ok(PilotGen.zero_flies(_z("tsukikage")) and String((gw.get(2, {}) as Dictionary).get("id", "")) == "zero:tsukikage" and Recruitment.strength() == 4, "B: a guest's copy: she flies 02 there too")
	_ok(Recruitment.recruit("zero:hayabusa") == "THE HOST RECRUITS" and Recruitment.release("zero:tsukikage") == "THE HOST DECIDES", "B: a guest neither recruits nor sends her back")
	Net.role = was
	Pilots.server = host_copy
	var gt := _tab(true)
	_ok(not gt.has("release_zero_tsukikage") and gt.has("recruit_zero_hayabusa") and (gt["recruit_zero_hayabusa"] as Button).disabled, "B: the guest's tab: RECRUIT greyed (THE HOST RECRUITS), no BACK TO THE BASE")
	_ok(Recruitment.host_request(3, {"id": "zero:hayabusa"}, 2) != "" and Recruitment.host_request(2, {"id": "zero:hayabusa"}, 2) == "" and PilotGen.zero_flies(_z("hayabusa")),
		"B: the host takes the primed sortie's leader's request for her (and only theirs)")
	print("ZR Hayabusa too: flight 1 %s / flight 2 %s / WING %s" % [_cs(FlightTwo.members(1)), _cs(FlightTwo.members(2)), _wing()])


func _kagari() -> void:
	print("ZR ===== C: Kagari")
	_me("2ND LT.", "PILOT")
	_founding()
	var lead := FlightTwo.lead_of(FlightTwo.members(1))
	_ok(Recruitment.recruit("zero:kagari") == "", "C: RECRUIT Kagari")
	var k := _z("kagari")
	print("ZR after: flight 1 %s / flight 2 %s / WING %s (the lead %s %s %s, %d sorties)" % [_cs(FlightTwo.members(1)), _cs(FlightTwo.members(2)), _wing(),
		lead.get("callsign", ""), lead.get("rank", ""), PilotRanks.of(lead), int(lead.get("sorties", 0))])
	_ok(FlightTwo.flight_of(k) == 2 and PilotGen.senior_to(lead, k) and FlightTwo.flight_of(lead) == 1, "C: a generated senior lead: Kagari to flight 2 (flight %d)" % FlightTwo.flight_of(k))
	_ok(String((PilotGen.assign([1, 2, 3], false).get(1, {}) as Dictionary).get("id", "")) == String(lead.get("id", "")), "C: 01 is the senior lead's")
	_ok(PilotGen.lead_candidates(false).any(func(m): return String(m["id"]) == "zero:kagari") and PilotGen.unavailable(k, 2) == "FLIES 01 ONLY", "C: she's a candidate for 01 only")
	# a base where Kagari is the senior: she leads flight 1 and flies 01
	_me("2ND LT.", "ROOKIE")
	Pilots.server = {"rooms": {}, "hall": [], FlightTwo.KEY: {"cs": "SHIDEN", "f1": 0}}
	var r := {"seed": 5303, "next": 3, "members": [], "fallen": [], "zero_fallen": {}}
	for zid in PilotGen.ZERO:
		(r["members"] as Array).append(PilotGen._zero_member(zid))
	for i in 3:
		var p := PilotGen.generate(5303, i, {})
		p["rank"] = "2ND LT."
		p["class"] = "PILOT"
		p["class_done"] = {}
		p["sorties"] = 3 + i
		(r["members"] as Array).append(p)
	Pilots.server[PilotGen.KEY] = r
	PilotGen.picks = {}
	PilotGen.ensure(false)
	_ok(Recruitment.recruit("zero:kagari") == "", "C: RECRUIT Kagari (the base's senior)")
	print("ZR after: flight 1 %s / flight 2 %s / WING %s" % [_cs(FlightTwo.members(1)), _cs(FlightTwo.members(2)), _wing()])
	_ok(FlightTwo.flight_of(_z("kagari")) == 1 and String((PilotGen.assign([1, 2, 3], false).get(1, {}) as Dictionary).get("id", "")) == "zero:kagari", "C: the senior: she leads flight 1 and flies 01")


func _release() -> void:
	print("ZR ===== D: BACK TO THE BASE")
	_me("2ND LT.", "PILOT")
	_founding()
	Recruitment.recruit("zero:tsukikage")
	Recruitment.recruit("zero:kagari")
	var f1 := _cs(FlightTwo.members(1))
	_ok(Recruitment.release("zero:tsukikage") == "", "D: BACK TO THE BASE: Tsukikage")
	var ts := _z("tsukikage")
	print("ZR after: flight 1 %s (was %s) / flight 2 %s / WING %s / %s" % [_cs(FlightTwo.members(1)), f1, _cs(FlightTwo.members(2)), _wing(), BoardWingTabs._strength_line()])
	_ok(not PilotGen.zero_flies(ts) and not ts.has("flight") and not FlightTwo.wing().has(ts) and Recruitment.strength() == 4, "D: out of the flights, her vacancy back (4 of 7: Kagari's still in)")
	_ok(Romance.waits_at_home("tsukikage") and Recruitment.zero_at_base().has(ts), "D: she waits at the base again (romance waits_at_home, listed to recruit)")
	_ok(not PilotGen.board_wing([1, 2, 3]).values().any(func(m): return String((m as Dictionary).get("id", "")) == "zero:tsukikage") and FlightTwo.members(1).size() == 3, "D: the WING without her; flight 1 back to 3 (%s)" % _wing())
	_ok(Recruitment.release("zero:tsukikage") == "NOT IN THE WING", "D: only a recruited one can be sent back")
	# Kagari out with flight 2: not now
	var st := FlightTwo.state()
	st["out"] = {"crew": [{"id": "zero:kagari"}], "eta": FlightTwo.now() + 600.0}
	var why := Recruitment.release("zero:kagari")
	_ok(why.begins_with("OUT WITH") and PilotGen.zero_flies(_z("kagari")), "D: not while she's out with flight 2 (%s)" % why)
	var t := _tab()
	_ok(t.has("release_zero_kagari") and (t["release_zero_kagari"] as Button).disabled, "D: the tab greys BACK TO THE BASE while she's out")
	st["out"] = {}


func _full() -> void:
	print("ZR ===== E: a full wing")
	_me("2ND LT.", "PILOT")
	_founding()
	var n := 0
	while Recruitment.vacancies() > 0 and n < 8:
		if Recruitment.candidates().is_empty():
			Recruitment.refresh(true)
		Recruitment.recruit(String(Recruitment.candidates()[0]["id"]))
		n += 1
	_ok(Recruitment.vacancies() == 0 and Recruitment.recruit("zero:hayabusa") == "NO VACANCY" and not PilotGen.zero_flies(_z("hayabusa")), "E: full (7 of 7): RECRUIT Hayabusa refused, NO VACANCY")
	var t := _tab()
	_ok(t.has("recruit_zero_hayabusa") and (t["recruit_zero_hayabusa"] as Button).disabled and (t["recruit_zero_hayabusa"] as Button).text.contains("NO VACANCY"), "E: greyed on the tab: %s" % (t["recruit_zero_hayabusa"] as Button).text if t.has("recruit_zero_hayabusa") else "no row")


func _dead() -> void:
	print("ZR ===== F: the dead")
	_me("2ND LT.", "PILOT")
	_founding()
	Recruitment.recruit("zero:kagari")
	PilotGen.kia(_z("kagari"), "Killed in action", "TEST", [])
	PilotGen.kia(_z("hayabusa"), "Killed in action", "TEST", [])
	_ok(Recruitment.zero_at_base().map(func(m): return String(m["zero"])) == ["tsukikage"] and Recruitment.recruit("zero:kagari") == "NOT ON THE LIST" and Recruitment.recruit("zero:hayabusa") == "NOT ON THE LIST",
		"F: Kagari (recruited) and Hayabusa (at the base) fallen: neither listed nor recruitable")
	var t := _tab()
	_ok(not t.has("zero_row_kagari") and not t.has("zero_row_hayabusa") and t.has("zero_row_tsukikage"), "F: the tab lists Tsukikage only")
	_ok(not Pilots.zero_alive("kagari") and not FlightTwo.wing().any(func(m): return m.has("zero")), "F: Kagari on the Zero record as fallen, out of the wing")
	PilotGen.kia(_z("tsukikage"), "Killed in action", "TEST", [])
	_ok(not _tab()["_heading"], "F: all three fallen: no group at all")


func _old_save() -> void:
	print("ZR ===== G: a save from before (nobody recruited)")
	_me("2ND LT.", "ROOKIE")
	var r := {"seed": 4242, "next": 3, "members": [], "fallen": [], "zero_fallen": {}}
	var k := PilotGen._zero_member("kagari")
	k["flight"] = 2
	(r["members"] as Array).append(k)
	for zid in ["tsukikage", "hayabusa"]:
		var z := PilotGen._zero_member(zid)
		z["flight"] = 1
		(r["members"] as Array).append(z)
	var gens := [["RAIDEN", "1ST LT.", "VETERAN", 14, 2], ["SENBEI", "2ND LT.", "PILOT", 6, 2], ["GECKO", "2ND LT.", "ROOKIE", 3, 2]]
	for i in gens.size():
		var p := PilotGen.generate(4242, i, {})
		p["callsign"] = gens[i][0]
		p["rank"] = gens[i][1]
		p["class"] = gens[i][2]
		p["class_done"] = {}
		p["sorties"] = gens[i][3]
		p["flight"] = gens[i][4]
		(r["members"] as Array).append(p)
	Pilots.server = {"rooms": {}, "hall": [], PilotGen.KEY: r, FlightTwo.KEY: {"cs": "SHIDEN", "f1": 0}}
	PilotGen.picks = {}
	PilotGen.ensure(false)
	print("ZR loaded: flight 1 %s / flight 2 %s / WING %s" % [_cs(FlightTwo.members(1)), _cs(FlightTwo.members(2)), _wing()])
	_ok(not PilotGen.living().any(func(m): return m.has("zero") and (m.has("flight") or PilotGen.zero_flies(m))), "G: no Zero wing pilot in a flight, none recruited")
	_ok(not PilotGen.board_wing([1, 2, 3]).values().any(func(m): return (m as Dictionary).has("zero")) and not PilotGen.lead_candidates(false).any(func(m): return m.has("zero")), "G: the WING and 01's candidates: generated only")
	_ok(Recruitment.strength() == 3 and Recruitment.zero_at_base().size() == 3 and Pilots.ZERO_WING.all(func(c): return Romance.waits_at_home(c)), "G: 3 of 7; the three listed at the base, waiting at home")


## The windowed shots: the base on a fresh test base, the board's RECRUITMENT tab before and after RECRUIT Tsukikage.
func _shots(dir: String) -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	_me("2ND LT.", "PILOT")
	Pilots.server.erase(PilotGen.KEY)
	PilotGen.ensure()
	var lobby: Node = load("res://scenes/chibi_lobby.tscn").instantiate()
	get_tree().root.add_child.call_deferred(lobby)
	await get_tree().create_timer(6.0).timeout
	get_tree().current_scene = lobby
	lobby.open_recruitment()
	await get_tree().create_timer(1.5).timeout
	get_viewport().get_texture().get_image().save_png(dir.path_join("recruit_zero_before.png"))
	print("ZR SHOT %s" % dir.path_join("recruit_zero_before.png"))
	print("ZR recruit: %s" % Recruitment.recruit("zero:tsukikage"))
	lobby._open_board()
	await get_tree().create_timer(1.5).timeout
	get_viewport().get_texture().get_image().save_png(dir.path_join("recruit_zero_after.png"))
	print("ZR SHOT %s" % dir.path_join("recruit_zero_after.png"))
	get_tree().quit()
