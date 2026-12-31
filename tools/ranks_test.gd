extends Node
## PILOT CLASS (scripts/pilot_ranks.gd, data/pilot_ranks.json): a headless check of the thresholds, the
## player's and a roster pilot's promotions through simulated debriefs (grades x outcomes), the
## migration of old records, the hidden class, the recruit classes given the player's, and the skill
## / move blocks a Wingman gets per class. Test saves only (any user argument puts Pilots on them).
## Usage: godot --headless --audio-driver Dummy --path . res://tools/ranks_test.tscn -- --ranks-test
## Prints RANKS ... lines and RANKS TEST PASS / FAIL (n problems).

var probs: Array = []


func _ok(cond: bool, what: String) -> void:
	print("RANKS %s  %s" % ["ok  " if cond else "FAIL", what])
	if not cond:
		probs.append(what)


func _ready() -> void:
	Pilots.account.erase("legend_seen")
	Pilots.server.erase("legend_seen")
	_thresholds()
	_player()
	_roster()
	_migration()
	_recruits()
	_skills()
	_chat()
	print("RANKS TEST %s (%d problems)%s" % ["PASS" if probs.is_empty() else "FAIL", probs.size(), (": " + "; ".join(probs)) if not probs.is_empty() else ""])
	get_tree().quit()


## Each class's needs, on a bare record: XP by the letter (D 1, C 2, B 4, A 7, S 10), the promotion on the exact debrief.
func _thresholds() -> void:
	for c in PilotRanks.classes():
		print("RANKS class %-8s needs %s" % [c["id"], PilotRanks.needs_text(String(c["id"]))])
	# grinding one letter: how many completions to each class
	for l in PilotRanks.LETTERS:
		var g := {"class": "ROOKIE", "kills": 0}
		var at := {}
		for i in 120:
			var up := PilotRanks.credit(g, l, true)
			if up != "":
				at[up] = i + 1
		print("RANKS only %s missions: %s" % [l, JSON.stringify(at)])
		_ok(at.has("ACE") and not at.has("KENSEI"), "%s missions alone make an ACE (after %d), never the hidden class" % [l, int(at.get("ACE", 0))])
		_ok(int(at["ACE"]) == ceili(100.0 / PilotRanks.xp_of(l)), "%s: ACE on the debrief that reaches 100 XP" % l)
	var r := {"class": "ROOKIE", "kills": 0}
	for i in 5:
		PilotRanks.credit(r, "S", false)
	_ok(PilotRanks.of(r) == "ROOKIE" and PilotRanks.xp(r) == 0, "5 S-grade FAILURES: no XP")
	var ups := []
	for i in 3:
		ups.append(PilotRanks.credit(r, "C", true))
	_ok(ups == ["", "", "PILOT"], "3rd C completion: PROMOTED PILOT (%s)" % PilotRanks.progress_text(r))
	_ok(PilotRanks.progress_text(r) == "NEXT: VETERAN  6/30 XP", "the progress line")
	# a pilot from before XP: 19 completions at B, still a PILOT: a class a debrief, nothing lost
	var old := {"class": "PILOT", "kills": 0, "class_done": {"C": 3, "B": 16}}
	_ok(PilotRanks.xp(old) == 70, "an old record's completions count as XP (%d)" % PilotRanks.xp(old))
	_ok(PilotRanks.credit(old, "B", true) == "VETERAN" and PilotRanks.xp(old) == 74, "and the next completed mission makes them a VETERAN")
	var ace := {"class": "ACE", "kills": 0, "class_done": {"S": 5}}
	PilotRanks.credit(ace, "B", true)
	_ok(PilotRanks.of(ace) == "ACE", "an ACE of the old rules stays one")
	# one who joined as a VETERAN starts on its XP; their own missions add to it from there
	var rec := {"class": "VETERAN", "kills": 0, "class_done": {}}
	_ok(PilotRanks.xp(rec) == 30, "a VETERAN recruit starts on 30 XP")
	for i in 10:
		var was := PilotRanks.xp(rec)
		PilotRanks.credit(rec, "B", true)
		if PilotRanks.xp(rec) != was + 4:
			_ok(false, "a recruit's XP goes up by 4 a B mission (%d -> %d)" % [was, PilotRanks.xp(rec)])
	_ok(PilotRanks.xp(rec) == 70 and PilotRanks.of(rec) == "VETERAN", "10 B missions on: 70 XP")
	# MISSION BUILDER missions: XP by the grade, held down by your own kills; no completions
	_ok(PilotRanks.custom_letter("S", 0) == "" and PilotRanks.custom_letter("S", 14) == "", "custom: an empty S mission gives nothing")
	_ok(PilotRanks.custom_letter("S", 100) == "B" and PilotRanks.custom_letter("S", 240) == "S" and PilotRanks.custom_letter("D", 900) == "D", "custom: the lower of the grade and the kills")
	_ok(PilotRanks.custom_letter("A", 0, 8) == "A", "custom: 8 enemy TSFs count as 160 kills")
	var cu := {"class": "ROOKIE", "kills": 0}
	_ok(PilotRanks.credit_custom(cu, "S") == "PILOT" and PilotRanks.xp(cu) == 10 and PilotRanks.count_at(cu, "D") == 0, "custom: +10 XP, PROMOTED PILOT, no completion counted")
	PilotRanks.credit(cu, "B", true)
	_ok(PilotRanks.xp(cu) == 14, "custom: a sortie adds to it (%d)" % PilotRanks.xp(cu))
	var cv := {"class": "VETERAN", "kills": 0, "class_done": {}}
	for i in 12:
		var was := PilotRanks.xp(cv)
		if i % 2 == 0:
			PilotRanks.credit_custom(cv, "A")
		else:
			PilotRanks.credit(cv, "A", true)
		_ok(PilotRanks.xp(cv) == was + 7, "custom: a VETERAN recruit's XP goes up by 7 (%d -> %d)" % [was, PilotRanks.xp(cv)])
	# KENSEI is closed for now: everything it asks for, and still an ACE; one who has it already keeps it
	r = {"class": "ACE", "kills": 1600, "class_done": {"S": 14, "S_flawless": 6}}
	_ok(PilotRanks.credit(r, "S", true, true) == "" and PilotRanks.preview(r, "S", true, true) == "" and PilotRanks.of(PilotRanks.after(r, "S", true, true)) == "ACE" and not PilotRanks.revealed(), "KENSEI closed: an ACE with all it needs stays an ACE")
	_ok(PilotRanks.progress_text(r) == "TOP CLASS", "KENSEI closed: an ACE's record reads TOP CLASS (%s)" % PilotRanks.progress_text(r))
	r["class"] = "KENSEI"
	PilotRanks.credit(r, "S", true, true)
	_ok(PilotRanks.of(r) == "KENSEI", "KENSEI closed: one who has it keeps it")
	# opened again, the rest is as it was
	PilotRanks.def("KENSEI").erase("closed")
	r = {"class": "ACE", "kills": 900, "class_done": {"C": 3, "A": 4, "S": 4}}
	_ok(PilotRanks.progress_text(r) == "NEXT: ???  ???", "the hidden class's needs read ??? (%s)" % PilotRanks.progress_text(r))
	_ok(PilotRanks.name("KENSEI") == "???", "the hidden class's name reads ??? before anyone has reached it")
	# the hidden class, as it was: 10 S completions, 5 flawless, the kills
	for i in 10:
		PilotRanks.credit(r, "S", true, i % 3 == 0)  # (4 flawless)
	_ok(PilotRanks.of(r) == "ACE", "14 S completions but 4 flawless, 900 kills: still ACE")
	PilotRanks.credit(r, "S", true, true)
	_ok(PilotRanks.of(r) == "ACE", "5 flawless but 900 kills: still ACE")
	r["kills"] = 1600
	var u := PilotRanks.credit(r, "S", true, true)
	_ok(u == "KENSEI" and PilotRanks.revealed() and PilotRanks.name("KENSEI") == "KENSEI", "the kills too: PROMOTED %s, its name revealed (%s)" % [u, PilotRanks.name(u)])
	_ok(PilotRanks.credit(r, "S", true, true) == "" and PilotRanks.of(r) == "KENSEI", "the top class stays put")
	Pilots.account.erase("legend_seen")
	Pilots.server.erase("legend_seen")
	PilotRanks.def("KENSEI")["closed"] = true


## The player's pilot through Pilots.finish_mission: grades x outcomes, alive / dead.
func _player() -> void:
	Pilots.create("RANKTEST", "BASED", Chibi.default_look())
	_ok(PilotRanks.of(Pilots.me) == "ROOKIE", "a new pilot is a ROOKIE")
	var runs := [
		["victory", "C", true, ""],
		["withdrawn", "S", true, ""],  # a withdrawal: not counted
		["pyrrhic", "B", true, "PILOT"],  # 2 + 4 XP
		["total_loss", "A", true, ""],
		["victory", "C", true, ""],  # 8
		["victory", "A", true, ""],
		["pyrrhic", "S", true, ""],
		["victory", "A", true, "VETERAN"],  # 32
		["victory", "S", true, ""],
	]
	for i in runs.size():
		var rr: Array = runs[i]
		Pilots.finish_mission(bool(rr[2]), 12, 0, "", "TEST %d" % i, String(rr[0]), String(rr[1]), String(rr[1]))
		_ok(Pilots.last_promotion == String(rr[3]), "player debrief %d: %s %s -> %s (%s; %s)" % [i + 1, rr[1], rr[0], Pilots.last_promotion if Pilots.last_promotion != "" else "-",
			PilotRanks.of(Pilots.me), PilotRanks.progress_text(Pilots.me)])
	# the debrief's preview agrees with what the record does
	var pv := PilotRanks.preview(Pilots.me, "A", true)
	var aft := PilotRanks.after(Pilots.me, "A", true)
	_ok(pv == "" and PilotRanks.xp(Pilots.me) == 42 and PilotRanks.xp(aft) == 49, "preview and after write nothing (42 XP still; 49 after)")
	# a KIA: no credit (the record ends)
	var e := Pilots.finish_mission(false, 3, 0, "Killed in action", "TEST KIA", "pyrrhic", "S", "S")
	_ok(Pilots.last_promotion == "" and Pilots.me.is_empty(), "killed in action: no promotion, the pilot's gone")
	_ok(String(e.get("class", "")) == "VETERAN", "the Hall of Heroes entry keeps the class (%s)" % e.get("class", "-"))


## A roster pilot: PilotGen._credit (finish_sortie / host_report's path).
func _roster() -> void:
	var m := {"id": "t1", "callsign": "TEST", "given": "Test", "surname": "Pilot", "class": "ROOKIE", "class_done": {}, "kills": 0}
	Pilots.last_mission = {}
	var seq := [["C", true, false], ["C", false, false], ["C", true, true], ["C", true, false]]
	for s in seq:
		PilotGen._credit(m, String(s[0]), bool(s[1]), bool(s[2]))
	_ok(PilotRanks.of(m) == "PILOT" and (Pilots.last_mission.get("gen_promoted", []) as Array).size() == 1,
		"roster pilot: C, C(failed), C, C -> PILOT, the PERSONNEL notice has it (%s)" % JSON.stringify(Pilots.last_mission.get("gen_promoted", [])))
	var z := PilotGen._zero_member("kagari")
	_ok(PilotRanks.of(z) == "VETERAN", "Zero wing join the roster as VETERAN")
	_ok(PilotRanks.cast_class("kurenai") == "ACE" and PilotRanks.is_officer("kurenai"), "Kurenai: ACE, an officer")


## Records from before classes.
func _migration() -> void:
	var me := {"name": "OLD", "tier_grades": {"A": {"victory": 3, "pyrrhic": 1, "withdrawn": 5}, "C": {"victory": 2}, "S": {"total_loss": 3}},
		"story": {"story_02": {"completed": 1}}}
	PilotRanks.migrate_player(me)
	_ok(PilotRanks.of(me) == "VETERAN", "an old pilot with 4 A + 2 C + story_02 (B) completions migrates to VETERAN (%s)" % JSON.stringify(me["class_done"]))
	var old := {"sorties": 9}
	PilotRanks.migrate_member(old)
	var mid := {"sorties": 4}
	PilotRanks.migrate_member(mid)
	var newb := {"sorties": 1}
	PilotRanks.migrate_member(newb)
	_ok(old["class"] == "VETERAN" and mid["class"] == "PILOT" and newb["class"] == "ROOKIE", "old generated pilots by sorties: 9 VETERAN, 4 PILOT, 1 ROOKIE")
	_ok(PilotRanks.letter_for("story_02", {}) == "B" and PilotRanks.letter_for("hunt_laser", {}) == "C" and PilotRanks.letter_for("x", {"sortie_tier": "S"}) == "S",
		"letters: story_02 B, an untiered sortie C, a modular sortie its DIFFICULTY")


## A new recruit's class, 2000 draws per player class.
func _recruits() -> void:
	for mine in PilotRanks.ids().slice(0, PilotRanks.ids().size()):
		var h := {}
		for k in 2000:
			var c := PilotRanks.recruit_class(777 + k / 50, k, mine)
			h[c] = int(h.get(c, 0)) + 1
		var mi := PilotRanks.index(mine)
		var above := 0
		var way := 0
		for c in h:
			if PilotRanks.index(c) > mi:
				above += int(h[c])
			if absi(PilotRanks.index(c) - mi) > 1:
				way += int(h[c])
		var line := ", ".join(PilotRanks.ids().filter(func(c): return h.has(c)).map(func(c): return "%s %.1f%%" % [c, h[c] / 20.0]))
		print("RANKS recruits for a %-8s player: %s" % [mine, line])
		var odds: Dictionary = PilotRanks.data()["recruits"][mine]
		var off := 0.0
		for c in PilotRanks.ids():
			off = maxf(off, absf(int(h.get(c, 0)) / 2000.0 - float(odds.get(c, 0.0))))
		_ok(off < 0.04 and not h.has("KENSEI"), "recruits for a %s: the data's odds (worst %.1f%% off), never the hidden class" % [mine, off * 100.0])
		if mine == "ROOKIE":
			_ok(not h.has("VETERAN") and not h.has("ACE") and h.has("PILOT"), "a rookie base: rookies and some PILOTs, never VETERAN or ACE")
		if mine == "ACE":
			_ok(int(h.get("VETERAN", 0)) > int(h.get("ACE", 0)) * 4 and h.has("ACE") and not h.has("ROOKIE"), "an ACE base: mostly VETERANs, rarely an ACE, no rookies")


## The Wingman's skill and moves per class.
func _skills() -> void:
	var prev := {}
	for c in PilotRanks.ids():
		var w := Wingman.new()
		w.set_skill(PilotRanks.skill(c))
		var sk: Dictionary = w.sk
		print("RANKS skill %-8s react %.2f aim_turn %.2f wobble %.2f spread %.3f cone %.1f hesitate %.2f | dash %.2f qd_chain %d qd_combat %.2f jink %.2f chaff_at %.2f flank %.1f shake %.2f" % [
			c, sk["react"], sk["aim_turn"], sk["wobble"], sk["spread"], sk["fire_cone"], sk["hesitate"], sk["dash"], int(sk["qd_chain"]), sk["qd_combat"], sk["jink"], sk["chaff_at"], sk["flank"], sk["shake"]])
		if not prev.is_empty():
			_ok(float(sk["react"]) <= float(prev["react"]) and float(sk["aim_turn"]) >= float(prev["aim_turn"]) and float(sk["qd_combat"]) >= float(prev["qd_combat"])
				and int(sk["qd_chain"]) >= int(prev["qd_chain"]) and float(sk["chaff_at"]) <= float(prev["chaff_at"]), "%s is at least as good as the class below in every move" % c)
		prev = sk
		w.free()
	var rk := PilotRanks.skill("ROOKIE")
	var pl := PilotRanks.skill("PILOT")
	var vt := PilotRanks.skill("VETERAN")
	var ac := PilotRanks.skill("ACE")
	_ok(float(rk["dash"]) < 0.5 and float(rk["qd_combat"]) == 0.0, "ROOKIE: rarely dashes, no combat quick-dashes")
	_ok(float(pl["dash"]) == 1.0 and int(pl.get("qd_chain", 1)) == 1, "PILOT: dashes reliably, no chains")
	_ok(int(vt["qd_chain"]) == 2 and float(vt["qd_combat"]) > float(pl["qd_combat"]), "VETERAN: quick-dash chains (2)")
	_ok(int(ac["qd_chain"]) == 3 and float(ac["qd_combat"]) >= 0.9 and float(ac["flank"]) == 1.0, "ACE: spams chains of 3, flanks")
	# a Wingman with no class is exactly the old veteran
	var w2 := Wingman.new()
	w2.set_skill({})
	_ok(float(w2.sk["qd_combat"]) == 0.0 and int(w2.sk["qd_chain"]) == 1 and float(w2.sk["chaff_at"]) == 0.6, "no class: the old behaviour (no quick-dashes, chaff at 0.6 s)")
	w2.free()


## The LLM's rank block at equal and unequal classes.
func _chat() -> void:
	Pilots.create("CHATTEST", "BASED", Chibi.default_look())
	Pilots.me["class"] = "ROOKIE"
	print("RANKS chat kurenai vs ROOKIE: %s" % PilotRanks.chat_block("kurenai"))
	_ok(PilotRanks.chat_block("kurenai").contains("may call them 'rookie'"), "Kurenai may call a ROOKIE 'rookie'")
	print("RANKS chat kagari (VETERAN) vs ROOKIE: %s" % PilotRanks.chat_block("kagari"))
	Pilots.me["class"] = "VETERAN"
	print("RANKS chat kagari (VETERAN) vs VETERAN: %s" % PilotRanks.chat_block("kagari"))
	_ok(PilotRanks.chat_block("kagari").contains("your equal"), "a VETERAN talking to a VETERAN: peers")
	_ok(PilotRanks.chat_block("s3").contains("senior to you"), "a ROOKIE cadet talking to a VETERAN: respectful")
	Pilots.me["class"] = "ACE"
	_ok(not PilotRanks.chat_block("kurenai").contains("may call them 'rookie'"), "Kurenai to an ACE: no 'rookie'")
	print("RANKS chat kurenai vs ACE: %s" % PilotRanks.chat_block("kurenai"))
