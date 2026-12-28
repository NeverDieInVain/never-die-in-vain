extends RefCounted
## -- --lounge-test-moods=DIR (test saves; no AI calls: run with --chat-nokey, or --chat-mock for the prompt's
## echo): SORTIES FLOWN and the pilot moods (scripts/sorties_flown.gd, scripts/pilot_mood.gd).
##   * the record: append, prune (keep 5 here), the remembered dead, the test file only, the client's copy;
##   * a human pilot dating a generated pilot dies: the generated pilot GRIEVES, holds it for 3 sorties,
##     goes SUBDUED, then is themselves again; the grief's trait roll at its hold (seeded: the same twice);
##   * a squadmate's death (LOW), a win (UP), a narrow escape (SHAKEN), the only one back (HAUNTED);
##   * dating the player 4 sorties together: the happier trait's roll (forced here: the grant and its cause);
##   * the chat prompt's digest and state of mind, the canned lines naming the dead, the dating receptiveness;
##   * shots: a grieving pilot's chat, a happily dating one's, the hub with mood words.
## MOODS TEST PASS / FAIL lines; MOODS TEST DONE n failed.

## --chat-test's --mood-seed=grief (CharChat.test_steps): this pilot's partner KESTREL died beside them on the
## last sortie (a death record and the sortie on the history), so their prompt has the grief and the memory.
static func seed_grief(cid: String) -> void:
	var m := PilotMood.member_of(cid)
	if m.is_empty():
		return
	var cs := PilotMood.callsign_of(m)
	var e := {"date": Time.get_date_string_from_system(), "mid": "hunt_laser", "mission": "OPERATION: LASERJAGD", "type": "laserjagd", "zone": "kitayama",
		"tier": "B", "seed": 4242, "flight": "HAYATE FLIGHT", "grade": MissionStatus.PYRRHIC, "outcome": "", "ending": "", "kills": 61, "lasers": 4,
		"flew": [{"key": "", "cs": Pilots.session_callsign(), "name": String(Pilots.me.get("name", "")), "human": true, "alive": true, "kills": 20, "ej": false},
			{"key": cid, "cs": cs, "name": PilotGen.full_name(m), "human": false, "alive": true, "kills": 14, "ej": false},
			{"key": "", "cs": "KESTREL", "name": "Aoi Mori", "human": true, "alive": false, "kills": 9, "ej": false}],
		"dead": [{"key": "", "cs": "KESTREL", "name": "Aoi Mori", "cause": "tank-class, latched on at the ridge", "human": true}],
		"events": ["the bombers were late", "4 Laser-class killed"]}
	e["sum"] = SortiesFlown.summary(e)
	SortiesFlown.append(e)
	Fallen.record({"id": "p-seed-kestrel", "name": "MORI", "callsign": "KESTREL", "rank": "2ND LT.", "mission": "OPERATION: LASERJAGD", "cause": "Tank-class"}, "kia",
		[{"name": "KESTREL", "key": "", "human": true, "alive": false}, {"name": cs, "key": cid, "human": false, "alive": true}], cid)
	print("MOOD SEED %s: %s" % [cid, str(PilotMood.state(m))])


static func steps(L) -> Array:
	var t := [0.0]
	var s := []
	var at := func(dt: float, f: Callable): t[0] += dt; s.append([t[0], f])
	var box := {"fails": 0}
	var ok := func(what: String, cond: bool):
		print("MOODS TEST %s: %s" % ["PASS" if cond else "FAIL", what])
		if not cond:
			box["fails"] = int(box["fails"]) + 1
	var mk := func(mid: String, flew: Array, dead: Array, grade: String, events := []) -> Dictionary:
		var e := {"date": Time.get_date_string_from_system(), "mid": mid, "mission": "OPERATION: " + mid.to_upper(), "type": "laserjagd", "zone": "kitayama",
			"tier": "B", "seed": 1000 + SortiesFlown.seq(), "flight": "HAYATE FLIGHT", "grade": grade, "outcome": "", "ending": "", "kills": 40, "lasers": 2,
			"flew": flew, "dead": dead, "events": events}
		e["sum"] = SortiesFlown.summary(e)
		return e
	var row := func(m: Dictionary, alive := true, ej := false) -> Dictionary:
		return {"key": PilotGen.chat_id(m), "cs": String(m["callsign"]) if not m.has("zero") else String(Romance.NAMES[m["zero"]]).to_upper(),
			"name": PilotGen.full_name(m), "human": false, "alive": alive, "kills": 7, "ej": ej}
	var me_row := func(alive := true) -> Dictionary:
		return {"key": "", "cs": Pilots.session_callsign(), "name": String(Pilots.me.get("name", "")), "human": true, "alive": alive, "kills": 12, "ej": false}
	at.call(0.6, func():
		ok.call("test saves only (%s)" % SortiesFlown.path(), SortiesFlown.path().contains("test_") and SortiesFlown.path() != SortiesFlown.FILE)
		var real_before := FileAccess.get_modified_time(SortiesFlown.FILE) if FileAccess.file_exists(SortiesFlown.FILE) else -1
		box["real"] = real_before
		Pilots.create("SAKURA", "BLOSSOM", Chibi.default_look())
		L._close_panel(); L._enter()
		PilotGen.ensure()
		SortiesFlown.reset_memory()
		SortiesFlown._keep = 5
		var gens := PilotGen.generated()
		box["g1"] = gens[0]; box["g2"] = gens[1]; box["g3"] = gens[2] if gens.size() > 2 else gens[1]
		var g1: Dictionary = box["g1"]
		var g2: Dictionary = box["g2"]
		var g3: Dictionary = box["g3"]
		print("MOODS TEST cast: g1 %s (%s), g2 %s (%s), g3 %s (%s)" % [g1["callsign"], g1["pers"], g2["callsign"], g2["pers"], g3["callsign"], g3["pers"]])
		# --- the record: append, prune, the remembered dead ---
		var dead_row := {"key": "", "cs": "LOVER", "name": "Ren Ishida", "cause": "laser strike", "human": true}
		# sortie 1: the player, g1 and g3 fly; a human "LOVER" (dating g1) dies beside g3
		var e1 := SortiesFlown.append(mk.call("laserjagd", [me_row.call(), row.call(g1), row.call(g3), {"key": "", "cs": "LOVER", "name": "Ren Ishida", "human": true, "alive": false, "kills": 3, "ej": false}],
			[dead_row], MissionStatus.PYRRHIC, ["the bombers were late", "2 Laser-class killed"]))
		ok.call("append: entry #1 with its summary", int(e1.get("n", 0)) == 1 and String(e1["sum"]).contains("LOVER lost (laser strike)") and String(e1["sum"]).contains("the bombers were late"))
		# the death record, as Pilots.memorialise would make it: LOVER was dating g1 (the claim's partner), g3 flew it
		Fallen.record({"id": "p-test-lover", "name": "ISHIDA", "callsign": "LOVER", "rank": "2ND LT.", "mission": "OPERATION: LASERJAGD", "cause": "Laser strike"}, "kia",
			[{"name": "LOVER", "key": "", "human": true, "alive": false}, {"name": String(g1["callsign"]), "key": PilotGen.chat_id(g1), "human": false, "alive": true},
			{"name": String(g3["callsign"]), "key": PilotGen.chat_id(g3), "human": false, "alive": true}], PilotGen.chat_id(g1))
		var st1 := PilotMood.state(g1)
		print("MOODS TEST g1 after LOVER's death: %s" % str(st1))
		ok.call("partner died: g1 GRIEVING (%s)" % st1["label"], st1["label"] == "grieving" and String(st1["why"]).contains("LOVER"))
		var st3 := PilotMood.state(g3)
		ok.call("squadmate died: g3 LOW (%s)" % st3["label"], st3["label"] == "sad")
		var labels := [st1["label"]]
		# sorties 2..8: g1 doesn't fly; g2 and the player do (a win, then a close one...)
		for i in 7:
			var flew := [me_row.call(), row.call(g2)]
			var dead := []
			var grade := MissionStatus.VICTORY
			if i == 2:  # sortie 4: g2 ejects and walks out (a narrow escape)
				flew = [me_row.call(), row.call(g2, true, true)]
			SortiesFlown.append(mk.call("op_%d" % (i + 2), flew, dead, grade))
			labels.append(PilotMood.state(g1)["label"])
			if i == 0:
				ok.call("a win, everyone home: g2 UP (%s)" % PilotMood.state(g2)["label"], PilotMood.state(g2)["label"] == "buoyant")
			if i == 2:
				ok.call("ejected and walked out: g2 SHAKEN (%s)" % PilotMood.state(g2)["label"], PilotMood.state(g2)["label"] == "shaken")
		print("MOODS TEST g1's mood over sorties 1..8: %s" % str(labels))
		ok.call("grief holds ~3 sorties, then subdued, then themselves: %s" % str(labels),
			labels.slice(0, 4) == ["grieving", "grieving", "grieving", "grieving"] and labels[4] == "subdued" and labels[6] == "subdued" and labels[7] == "")
		var d := SortiesFlown.data()
		ok.call("prune: seq 8, 5 kept, the oldest gone (#4..#8 kept)", int(d["seq"]) == 8 and (d["list"] as Array).size() == 5 and int(d["list"][0]["n"]) == 4)
		ok.call("the remembered dead keep LOVER after the prune", (d["remembered"] as Array).any(func(x): return x["cs"] == "LOVER" and int(x["n"]) == 1))
		ok.call("the file is written (test folder)", FileAccess.file_exists(SortiesFlown.path()))
		var disk = JSON.parse_string(FileAccess.get_file_as_string(SortiesFlown.path()))
		ok.call("the file round-trips (seq %s)" % (disk.get("seq") if disk is Dictionary else "?"), disk is Dictionary and int(disk["seq"]) == 8 and (disk["list"] as Array).size() == 5)
		# --- the grief's trait roll: done at its hold, seeded ---
		var grief: Array = (g1.get("mood", []) as Array).filter(func(p): return p["k"] == "grief")
		ok.call("the grief's trait roll is done", not grief.is_empty() and bool(grief[0].get("rolled", false)))
		var r1 := PilotMood._rng([PilotGen.roster().get("seed", 0), g1["id"], "death:LOVER", "trait"]).randf()
		var r2 := PilotMood._rng([PilotGen.roster().get("seed", 0), g1["id"], "death:LOVER", "trait"]).randf()
		ok.call("the roll is seeded (%.3f == %.3f)" % [r1, r2], is_equal_approx(r1, r2))
		var tr1 := PilotMood.traits_of(PilotGen.chat_id(g1))
		print("MOODS TEST g1's traits after the roll (%.2f vs 0.5): %s" % [r1, str(tr1)])
		var from_grief := tr1.filter(func(x): return String(x["cause"]).begins_with("lost LOVER"))
		ok.call("the roll's outcome follows the seed (%.2f < 0.5 -> a grief trait)" % r1, (r1 < 0.5) == (not from_grief.is_empty()))
		if from_grief.is_empty():  # (granted by hand, so the card and prompt show one either way)
			PilotMood.grant(g1, "sombre", "lost LOVER", 1)
			from_grief = PilotMood.traits_of(PilotGen.chat_id(g1)).filter(func(x): return String(x["cause"]).begins_with("lost LOVER"))
		ok.call("the trait line: %s" % PilotMood.trait_line(from_grief[0]), PilotMood.trait_line(from_grief[0]).contains(": lost LOVER, sortie 1"))
		ok.call("g1 remembers LOVER as a partner lost for good", PilotMood.partner_dead_keys(PilotGen.chat_id(g1)).has("LOVER"))
		# --- the client's copy ---
		var w := SortiesFlown.wire().duplicate(true)
		var host_copy := SortiesFlown.data().duplicate(true)
		SortiesFlown.on_full(w)
		ok.call("a client's copy: the same record", JSON.stringify(SortiesFlown.data()["list"]) == JSON.stringify(host_copy["list"]) and SortiesFlown._foreign)
		SortiesFlown.reset_memory()
		ok.call("back to this machine's own record", SortiesFlown.seq() == 8))
	at.call(0.5, func():
		var g1: Dictionary = box["g1"]
		var g2: Dictionary = box["g2"]
		var g3: Dictionary = box["g3"]
		var g1c := PilotGen.chat_id(g1)
		var g2c := PilotGen.chat_id(g2)
		ok.call("g1 is themselves again before the next death (%s)" % PilotMood.state(g1)["label"], PilotMood.state(g1)["label"] == "")
		# --- dating the player: g2, 4 sorties together, still dating ---
		var claims: Dictionary = Romance._rec()["claims"]
		claims[g2c] = {"pilot": String(Pilots.me["id"]), "callsign": Pilots.session_callsign(), "state": "dating", "since": Time.get_date_string_from_system()}
		Pilots.me["romance"] = {"with": g2c, "stage": "dating", "asked": Time.get_date_string_from_system(), "since": Time.get_date_string_from_system(), "sorties_together": 1}
		Pilots.save_pilot()
		ok.call("dating: g2 HAPPY (%s)" % PilotMood.state(g2)["label"], PilotMood.state(g2)["label"] == "happy")
		PilotMood.force_all = true
		for i in 4:
			SortiesFlown.append(mk.call("date_%d" % i, [me_row.call(), row.call(g2)], [], MissionStatus.PYRRHIC if i % 2 == 0 else MissionStatus.WITHDRAWN))
		PilotMood.force_all = false
		var c2: Dictionary = claims[g2c]
		var tr2 := PilotMood.traits_of(g2c)
		print("MOODS TEST g2 dating: %d sorties flown together while dating, traits %s" % [int(c2.get("flown_dating", 0)), str(tr2)])
		ok.call("dating count: 4 sorties together", int(c2.get("flown_dating", 0)) == 4)
		ok.call("dating 4 sorties: a happier trait with its cause (%s)" % (PilotMood.trait_line(tr2[0]) if not tr2.is_empty() else "none"),
			not tr2.is_empty() and String(PilotMood.trait_def(String(tr2[0]["id"])).get("kind", "")) == "love" and String(tr2[0]["cause"]).contains("4 sorties together"))
		ok.call("g2 still HAPPY", PilotMood.state(g2)["label"] == "happy")
		# --- a fresh death for g1, so they're grieving now (the shots, the prompt) ---
		Fallen.record({"id": "p-test-lover2", "name": "MORI", "callsign": "KESTREL", "rank": "2ND LT.", "mission": "OPERATION: SEARCH AND DESTROY", "cause": "Tank-class"}, "kia",
			[{"name": "KESTREL", "key": "", "human": true, "alive": false}, {"name": String(g3["callsign"]), "key": PilotGen.chat_id(g3), "human": false, "alive": true}], g1c)
		SortiesFlown.append(mk.call("search_destroy", [me_row.call(), row.call(g3), {"key": "", "cs": "KESTREL", "name": "Aoi Mori", "human": true, "alive": false, "kills": 1, "ej": false}],
			[{"key": "", "cs": "KESTREL", "name": "Aoi Mori", "cause": "tank-class", "human": true}], MissionStatus.PYRRHIC, ["a convoy was caught in it"]))
		ok.call("g1 grieving again (KESTREL)", PilotMood.state(g1)["label"] == "grieving" and String(PilotMood.state(g1)["who"]) == "KESTREL")
		# --- the dating receptiveness: grieving takes it down ---
		var p1 := RomanceGen.profile(g1c)
		print("MOODS TEST g1's dating profile: %s" % str(p1))
		ok.call("grieving: far less open to being asked out (%.2f)" % float(p1["mood_open"]), float(p1["mood_open"]) <= -0.3 and p1["mood"] == "grieving")
		# --- the prompt (the player's own romance set aside for this one: "you're dating someone" would come first) ---
		box["rom"] = Pilots.me.get("romance", {}).duplicate()
		Pilots.me.erase("romance")
		var c := L._open_char_chat(g1c, "...", null) as CharChat
		var sp := c.system_prompt() if c != null else ""
		var i0 := sp.find("WHAT YOU REMEMBER")
		var i1 := sp.find("YOUR STATE OF MIND")
		print("MOODS TEST g1's prompt (%d chars): digest + state of mind:\n%s" % [sp.length(), sp.substr(i0, sp.length() - i0).get_slice("\n\nRULES", 0) if i0 >= 0 else "(none)"])
		ok.call("the prompt has WHAT YOU REMEMBER with the partner", i0 >= 0 and sp.contains("YOUR PARTNER: KESTREL"))
		ok.call("the digest still knows LOVER (partner, sortie 1, pruned from the list)", sp.contains("YOUR PARTNER: LOVER"))
		var d3 := SortiesFlown.digest_for(PilotGen.chat_id(g3))
		print("MOODS TEST g3's digest:\n" + d3)
		ok.call("g3's digest: KESTREL died beside them, the convoy, their last sorties", d3.contains("flew beside you: KESTREL") and d3.contains("a convoy was caught in it"))
		ok.call("the prompt has the state of mind (grieving) and the earned trait", i1 >= 0 and sp.contains("You are grieving") and sp.contains("WHO YOU'VE BECOME"))
		ok.call("the prompt has the lounge talk guidance", sp.contains("LOUNGE TALK") and sp.contains("Eight Minutes of Death"))
		var dg := SortiesFlown.digest_for(g1c)
		ok.call("the digest within its cap (%d <= %d)" % [dg.length(), SortiesFlown.DIGEST_CAP + 200], dg.length() <= SortiesFlown.DIGEST_CAP + 200)
		ok.call("the whole prompt within budget (%d <= %d)" % [sp.length(), CharChat.PROMPT_BUDGET], sp.length() <= CharChat.PROMPT_BUDGET)
		ok.call("the card: the mood line and the trait line", c != null and c.find_child("mood_line", true, false) != null and c.find_child("trait_line", true, false) != null)
		var ab: Button = c._choices.get_node_or_null("AskOut") if c != null else null
		var pr := RomanceGen.pron(g1c)
		print("MOODS TEST g1's ask-out button: %s" % (("\"%s\" disabled %s, tooltip \"%s\"" % [ab.text, ab.disabled, ab.tooltip_text]) if ab != null else "none"))
		ok.call("grieving: the ask-out button greyed with why, in their pronoun", ab != null and ab.disabled and ab.text.begins_with("Not now: %s" % ("%s's" % pr["they"] if pr["they"] != "they" else "they're"))
			and ab.text.contains("grieving (lost KESTREL)") and ab.tooltip_text == ab.text)
		ok.call("ask_block says grieving", Romance.ask_block(g1c) == "grieving")
		box["c"] = c)
	at.call(1.4, func(): L._shot("moods_chat_grieving"))
	at.call(0.2, func():
		var c: CharChat = box["c"]
		if c != null:
			box["tries"] = JSON.stringify(RomanceGen.tries_of(c.id))
			c.submit("be my gf?"))  # (a typed ask-out while grieving: deflected, no roll)
	at.call(1.6, func():
		var c: CharChat = box["c"]
		var said := String(c._history.get(c.id, [{}])[-1].get("content", "")) if c != null and not c._history.get(c.id, []).is_empty() else ""
		print("MOODS TEST g1 asked out while grieving: %s" % said)
		ok.call("a typed ask-out while grieving: deflected in character, no roll, nothing claimed",
			said != "" and Romance.stage_with(c.id) == "" and JSON.stringify(RomanceGen.tries_of(c.id)) == String(box["tries"]) and Romance.claim_of(c.id).is_empty())
		L._shot("moods_chat_grieving_ask")
		CharChat._last_send = -100.0
		c.submit("How are you holding up?"))
	at.call(1.5, func():
		var c: CharChat = box["c"]
		var said := String(c._history.get(c.id, [{}])[-1].get("content", "")) if c != null and not c._history.get(c.id, []).is_empty() else ""
		print("MOODS TEST g1 answers (%s): %s" % ["mock" if "--chat-mock" in OS.get_cmdline_user_args() else "canned", said])
		L._shot("moods_chat_grieving_reply")
		L._close_panel()
		# --- the canned lines: a death the pilot knew, by name ---
		var g3c := PilotGen.chat_id(box["g3"])
		var rng := RandomNumberGenerator.new()
		rng.seed = 77
		var hits := 0
		var some := []
		for i in 80:
			var l := PilotMood.canned_line(g3c, rng)
			if l.contains("Kestrel"):
				hits += 1
			if some.size() < 6 and not l in some:
				some.append(l)
		print("MOODS TEST g3's canned lines (%s, %d of 80 name Kestrel): %s" % [PilotMood.state(box["g3"])["label"], hits, " | ".join(some)])
		ok.call("canned lines reference the recent death (%d of 80)" % hits, hits >= 3)
		var g1c := PilotGen.chat_id(box["g1"])
		var gl := []
		for i in 12:
			gl.append(PilotMood.canned_line(g1c, rng))
		print("MOODS TEST g1 (grieving) canned: %s" % " | ".join(gl.slice(0, 5)))
		ok.call("grieving canned lines are mostly the grief's", gl.filter(func(l): return String(l).begins_with("[sad]") or String(l).begins_with("[serious]")).size() >= 7)
		ok.call("no template left unfilled", not gl.any(func(l): return String(l).contains("{")))
		var g2c := PilotGen.chat_id(box["g2"])
		Pilots.me["romance"] = box["rom"]
		box["c"] = L._open_char_chat(g2c, "...", null))
	at.call(1.4, func(): L._shot("moods_chat_dating"))
	at.call(0.2, func():
		L._close_panel()
		L.roster_npcs.refresh_moods()
		var real_after := FileAccess.get_modified_time(SortiesFlown.FILE) if FileAccess.file_exists(SortiesFlown.FILE) else -1
		ok.call("the real sorties_flown.json untouched", real_after == int(box["real"])))
	at.call(1.2, func():
		var tags := 0
		for n in L.roster_npcs.npcs:
			if (n["spr"] as Node).find_child("mood_tag", true, false) != null:
				tags += 1
		print("MOODS TEST hub: %d of %d roster pilots wear a mood word" % [tags, L.roster_npcs.npcs.size()])
		if L.roster_npcs.npcs.is_empty():  # (the iso base: its roster walkers don't wear mood words yet)
			print("MOODS TEST NOT IN THE ISO BASE: mood words over the roster pilots")
		else:
			ok.call("the hub shows mood words", tags >= 1)
		var near: Array = L.roster_npcs.npcs.filter(func(n): return String(n["member"]["id"]) == String(box["g1"]["id"]))
		if near.is_empty():
			near = L.roster_npcs.npcs
		if not near.is_empty():
			var p: Vector2 = (near[0]["spr"] as Node2D).position + Vector2(90, 60)
			L.pos = p; L.me.position = p)
	at.call(1.0, func(): L._shot("moods_hub"))
	at.call(0.3, func():
		# --- the cost: a full record (100 kept, 2000 remembered dead) in memory, the prompt's parts timed ---
		var g1c := PilotGen.chat_id(box["g1"])
		var d := SortiesFlown.data()
		var fake := []
		for i in 100:
			fake.append({"n": 1000 + i, "mission": "OPERATION: LASERJAGD", "zone": "kitayama", "grade": "pyrrhic", "sum": "LASERJAGD: pyrrhic victory; X%d lost." % i,
				"flew": [{"key": g1c if i % 3 == 0 else "", "cs": "X%d" % i, "name": "", "human": i % 3 != 0, "alive": true, "kills": 3, "ej": false},
					{"key": "", "cs": "Y%d" % (i % 7), "name": "", "human": true, "alive": false, "kills": 1, "ej": false}],
				"dead": [{"key": "", "cs": "Y%d" % (i % 7), "name": "", "cause": "laser strike", "human": true}], "events": ["the bombers were late"]})
		var rem := []
		for i in 2000:
			rem.append({"n": i, "key": "", "cs": "Z%d" % i, "name": "", "cause": "tank-class", "mission": "OPERATION: LASERJAGD", "zone": "kitayama", "with": ["Q%d" % i]})
		d["list"] = fake
		d["remembered"] = rem
		d["seq"] = 1100
		var t0 := Time.get_ticks_usec()
		var dg := SortiesFlown.digest_for(g1c)
		var t1 := Time.get_ticks_usec()
		var cl := PilotMood.canned_line(g1c)
		var t2 := Time.get_ticks_usec()
		var pb := PilotMood.prompt_block(g1c)
		var t3 := Time.get_ticks_usec()
		print("MOODS TEST cost on a full record: digest %.2f ms (%d chars), canned line %.2f ms, state of mind %.2f ms" % [(t1 - t0) / 1000.0, dg.length(), (t2 - t1) / 1000.0, (t3 - t2) / 1000.0])
		ok.call("the prompt's parts are cheap on a full record (%.2f ms < 8 ms)" % ((t3 - t0) / 1000.0), (t3 - t0) < 8000 and cl != "" and pb != "")
		SortiesFlown.reset_memory()
		print("MOODS TEST DONE %d failed" % int(box["fails"]))
		L.get_tree().quit())
	return s
