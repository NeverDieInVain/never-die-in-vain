class_name RadioGatingTest
extends RefCounted
## -- --radio-gating-test: the radio's "said only when it's true" rules, checked from the data and the
## static gates (the Developer's playtest 2026-10-19, SEARCH AND DESTROY reports #2-#17). Prints
## "RADIO GATING <check>: PASS|FAIL" lines, then "RADIO GATING PASS|FAIL", and quits.
##   #2   the latched cry ("They're on me! Somebody shoot them off!", pool "onme") is the clinger bark's
##        alone: no other game line maps to it
##   #3   no civilian speaker shows a soldier's portrait
##   #4/5 the civilians' calls: several, all different
##   #6   "you still alive?!" needs a fight first
##   #15  "Wait, there's MORE?!" never once the job's done; "taking them home with us" only after a loss;
##        the SL's end-of-hunt call isn't a relief line
##   #16  every Laser-class line / exchange gated on Laser-class in the sortie
##   #17  CP's "not everyone came back" only with a pilot lost
##   the convoy escort's lines and the new ones exist, recorded


static func run(tree: SceneTree) -> void:
	var fails := []
	var n := [0]
	var ok := func(what: String, cond: bool, info := ""):
		n[0] += 1
		print("RADIO GATING %s: %s%s" % [what, "PASS" if cond else "FAIL", ("  (" + info + ")") if info != "" else ""])
		if not cond:
			fails.append(what)
	var pool: Dictionary = PilotGen.pool()
	var lines: Dictionary = pool["lines"]
	var map: Dictionary = pool["map"]
	# 2
	var onme := []
	for k in map:
		# (THE KILL PRESSURE's drag-down, "They're dragging me down!", is a clinger call too: kill_pressure.gd)
		if (String(map[k]["cat"]) == "onme" or String(map[k].get("alt", "")) == "onme") and not String(k) in ["onme_0{n}", "st_sj_0{n}_kp_drag"]:
			onme.append(k)
	ok.call("#2 only the clinger bark maps to the latched cry", onme.is_empty(), str(onme))
	ok.call("#2 S&D's launch is the SL's own call", String(map.get("st_sd_01_launch", {}).get("cat", "")) == "sl_launch" and lines.has("sl_launch.a"))
	ok.call("#2 line_for's guard: no clinger, no 'onme' (needs no PilotGen: the gate itself)", not PilotRadio.clung(1))
	# 3
	var sp: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/radio_lines.json"))["speakers"]
	var bad := []
	for k in ["CV1", "CV2", "CV3", "CV4", "DR", "PO", "KD", "MO"]:
		var por := String(sp.get(k, {}).get("portrait", ""))
		if por == "" or por.begins_with("army") or not ResourceLoader.exists("res://assets/portraits/%s.png" % por):
			bad.append("%s=%s" % [k, por])
	ok.call("#3 civilians' portraits are civilian (and exist)", bad.is_empty(), str(bad))
	# 4/5
	var civ: Array = SortieHunt.CIVIL
	var snd: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/radio_lines_snd.json"))["lines"]
	var texts := {}
	for id in civ:
		texts[String(snd.get(id, {}).get("en", id))] = true
	ok.call("#4 at least six different civilian calls", civ.size() >= 6 and texts.size() == civ.size(), "%d calls, %d texts" % [civ.size(), texts.size()])
	var paddies := civ.filter(func(id): return String(snd.get(id, {}).get("en", "")).to_lower().contains("rice") or String(snd.get(id, {}).get("en", "")).to_lower().contains("padd"))
	ok.call("#5 most of them aren't about the paddies", paddies.size() <= 2, str(paddies))
	# 6, 15, 16
	ok.call("#6 'you still alive?!' needs a fight", String(lines.get("n_alive.a", {}).get("need", "")) == "fought" and not PilotRadio.need_ok("fought"))
	ok.call("#15 'Wait, there's MORE?!' needs the job not done", String(lines.get("relief.b", {}).get("need", "")) == "not_done")
	ok.call("#15 'taking them home with us' needs a loss", String(lines.get("home.b", {}).get("need", "")) == "lost" and not PilotRadio.need_ok("lost"))
	var clr: Dictionary = map.get("st_sd_01_clear", {})
	ok.call("#15 the SL's end-of-hunt call isn't relief", String(clr.get("cat", "")) == "sl_clear" and String(clr.get("alt", "")) != "relief")
	var laser := []
	# (a category reached only from story lines' own ids, st_*, is that beat's stand-in: the story says when, not a gate;
	# e.g. THE SEAWALL's "It dropped Laser-class", said as its st_sw_01_lz)
	var by_story := {}
	for k in map:
		for c in [String(map[k]["cat"]), String(map[k].get("alt", ""))]:
			if c != "":
				by_story[c] = bool(by_story.get(c, true)) and String(k).begins_with("st_")
	for k in lines:
		var en := String(lines[k].get("en", "")).to_lower()
		if bool(by_story.get(String(k).get_slice(".", 0), false)):
			continue
		if (en.contains("laser") and not en.contains("laundry") and not String(k).begins_with("chaff_") and not String(k).begins_with("c_exposure")
				and not String(k).begins_with("intro_sky") and not String(k).begins_with("bt_m_")) and not String(lines[k].get("need", "")).contains("lasers"):
			laser.append(k)
	ok.call("#16 Laser-class lines need Laser-class", laser.is_empty() and not PilotRadio.need_ok("lasers"), str(laser))
	var nest := (pool["banter"] as Array).filter(func(b): return String(b.get("id", "")) == "m_nest")
	ok.call("#16 'we wiped out the Laser-class' exchange needs Laser-class", not nest.is_empty() and bool(nest[0]["when"].get("lasers", false)))
	# 17
	var never := []
	for gid in [MissionStatus.VICTORY, MissionStatus.PYRRHIC]:
		for bomb in [false, true]:
			for cv in [false, true]:
				for hit in [false, true]:
					for lost in [0, 1]:
						var g := MissionStatus.grade(true, lost, 4 - lost, 4, "1 TARGET HIT" if gid == MissionStatus.PYRRHIC and lost == 0 else "")
						var l := StorySortie.grade_line_for(g, bomb, cv, hit)
						var says_loss := l in ["st_sj_cp_grade_pyrrhic", "st_sj_cp_grade_pyrrhic_bomb", "st_sj_cp_grade_pyrrhic_both", "st_sj_cp_grade_pyrrhic_hit_both"]
						if says_loss != (int(g["lost"]) > 0):
							never.append("%s lost %d bomb %s civ %s hit %s -> %s" % [g["id"], lost, bomb, cv, hit, l])
	ok.call("#17 'not everyone came back' (any take) only with a pilot lost", never.is_empty(), str(never))
	var g17 := MissionStatus.grade(true, 0, 4, 4, "1 TARGET HIT")
	ok.call("#17 the report's case: S&D, everyone home, the convoy hit", StorySortie.grade_line_for(g17, false, false, true) == "st_sj_cp_grade_pyrrhic_hit")
	# LJ round 3 #5 (2026-10-20): the grim "if I don't make it back" takes need real danger, the job not done
	var grim := []
	for k in lines:
		var en := String(lines[k].get("en", "")).to_lower()
		if (en.contains("make it back") and not en.begins_with("if i make it")) or en.contains("if anything happens") or en.contains("not coming home"):
			if not String(lines[k].get("need", "")).contains("danger"):
				grim.append(k)
	ok.call("LJ3 #5 the grim lines need danger", grim.is_empty() and lines.has("n_locker.b"), str(grim))
	ok.call("LJ3 #5 no danger with no fight, no Laser-class, nobody lost (a test run)", not PilotRadio.need_ok("danger"))
	# LJ round 3 #4: BETA don't sleep - no herd / BETA / Laser-class line says they wake or sleep
	var sleepy := []
	var rx := RegEx.create_from_string("(?i)\\b(wak(e|es|ing|en|ened)|woke|woken|awake|asleep|sleep(ing|s)?)\\b")
	var subj := RegEx.create_from_string("(?i)(herd|beta|laser|grappler|tank-class|destroyer|wave|they're|the next)")
	var texts_all := {}
	for k in lines:
		texts_all["pool:" + String(k)] = String(lines[k].get("en", ""))
	for f in ["radio_lines.json", "radio_lines_sortie.json", "radio_lines_captain.json", "radio_lines_snd.json", "radio_lines_refugee.json", "radio_lines_otherwing.json", "radio_lines_variants.json"]:
		var d = JSON.parse_string(FileAccess.get_file_as_string("res://data/" + f))
		if d is Dictionary:
			for k in d.get("lines", {}):
				texts_all[f + ":" + String(k)] = String(d["lines"][k].get("en", "")) if d["lines"][k] is Dictionary else ""
	for k in texts_all:
		var en: String = texts_all[k]
		if rx.search(en) != null and subj.search(en) != null:
			sleepy.append(k)
	ok.call("LJ3 #4 no line has the BETA waking or sleeping", sleepy.is_empty(), str(sleepy))
	# LJ round 3 #7: the generic relief take isn't "One down" (it stands in for the end-of-job payoff too)
	ok.call("LJ3 #7 the relief take says what it means", not String(lines.get("relief.a", {}).get("en", "")).to_lower().contains("one down"))
	# LJ round 3 #9: the debrief's victory music, a clean VICTORY only, the two tracks taking turns
	var vm := [VictoryMusic.pick(MissionStatus.VICTORY), VictoryMusic.pick(MissionStatus.VICTORY), VictoryMusic.pick(MissionStatus.VICTORY)]
	var vm_none := [MissionStatus.PYRRHIC, MissionStatus.WITHDRAWN, MissionStatus.TOTAL_LOSS].all(func(g): return VictoryMusic.pick(g) == "")
	ok.call("LJ3 #9 victory music: both tracks, in turn, on a VICTORY only", vm[0] != vm[1] and vm[0] == vm[2] and vm_none
		and VictoryMusic.TRACKS.all(func(t): return ResourceLoader.exists(String(t[0]))), str(vm))
	# the new lines exist, recorded
	var missing := []
	var ids := ["st_sd_dr_see", "st_sd_kd_wow", "st_sd_mo_window", "st_sd_02_escort", "st_sd_03_kids", "st_sd_dr_scare", "st_sd_03_scare", "st_sd_01_steady",
		"st_sd_cp_convoy_more", "st_sd_dr_closing", "st_sd_01_convoy2", "st_sd_dr_safe", "st_sd_kd_bye"] + civ
	for id in ids:
		if not snd.has(id) or not ResourceLoader.exists("res://audio/radio/%s.wav" % id):
			missing.append(id)
	var sj: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/radio_lines_sortie.json"))["lines"]
	for id in ["st_sj_cp_grade_pyrrhic_hit", "st_sj_cp_grade_pyrrhic_hit_both", "st_sj_cp_grade_pyrrhic_short", "st_sj_bl_over"]:
		if not sj.has(id) or not ResourceLoader.exists("res://audio/radio/%s.wav" % id):
			missing.append(id)
	ok.call("the new lines exist and are recorded", missing.is_empty(), str(missing))
	var cats := []
	for k in ["st_sd_02_escort", "st_sd_03_kids", "st_sd_03_scare", "st_sd_01_back", "st_sd_01_convoy", "st_sd_01_cutoff"]:
		var c := String(map.get(k, {}).get("cat", ""))
		if c == "" or not lines.has(c + ".a"):
			cats.append(k)
	ok.call("the escort's generated-pilot stand-ins have their bark lines", cats.is_empty(), str(cats))
	# SHTF (the Developer 2026-10-20: "SHTF barks for the general cast"): every emergency line said only when true
	var xmap := []
	for k in map:
		if String(map[k]["cat"]).begins_with("x_") or String(map[k].get("alt", "")).begins_with("x_"):
			xmap.append(k)
	ok.call("SHTF x_jump / x_surround: no game line maps to them (PilotRadio._shtf only)", xmap.is_empty() and lines.has("x_jump.a") and lines.has("x_surround.a"), str(xmap))
	var u := {"l_jump": 100.0, "r_jump": 100.0}
	var mk := func(l: float, r: float, lost: bool): return {"parts": {"l_jump": l, "r_jump": r}, "jump_lost": lost}
	ok.call("SHTF x_jump: one unit gone only (not both, not none, not jump_lost)", PilotRadio.shtf_jump(mk.call(0.0, 80.0, false)) and PilotRadio.shtf_jump(mk.call(60.0, 0.0, false))
		and not PilotRadio.shtf_jump(mk.call(0.0, 0.0, false)) and not PilotRadio.shtf_jump(mk.call(80.0, 80.0, false)) and not PilotRadio.shtf_jump(mk.call(0.0, 80.0, true)) and not PilotRadio.shtf_jump(u))
	var sw := func(n: int, lat: int, down: bool): return {"_near_n": n, "latched": lat, "downed": down}
	ok.call("SHTF x_surround: 12+ close, none latched, not down; holds till under 5", PilotRadio.shtf_surround(sw.call(12, 0, false), false)
		and not PilotRadio.shtf_surround(sw.call(11, 0, false), false) and not PilotRadio.shtf_surround(sw.call(20, 1, false), false)
		and not PilotRadio.shtf_surround(sw.call(20, 0, true), false) and PilotRadio.shtf_surround(sw.call(7, 0, false), true) and not PilotRadio.shtf_surround(sw.call(5, 0, false), true))
	# (the Developer 2026-10-23 #1: "boxed in" flying over a herd: never high, never flying through, never with them on one side)
	var bx := func(agl: float, v: float, sides: int): return {"_near_n": 20, "latched": 0, "downed": false, "agl": agl, "vel": Vector3(v, 0, 0), "_box_sides": sides}
	ok.call("SHTF x_surround: low, slow and hemmed in on 3+ sides only (not flying over, not flying through, not one side)",
		PilotRadio.shtf_surround(bx.call(2.0, 3.0, 4), false) and PilotRadio.shtf_surround(bx.call(6.0, 10.0, 3), false)
		and not PilotRadio.shtf_surround(bx.call(32.0, 3.0, 4), false) and not PilotRadio.shtf_surround(bx.call(4.0, 140.0, 4), false)
		and not PilotRadio.shtf_surround(bx.call(2.0, 3.0, 2), false))
	var bad_need := []
	for k in lines:
		var c := String(k).get_slice(".", 0)
		var nd := String(lines[k].get("need", ""))
		if c == "more" and not nd.contains("not_done"):
			bad_need.append(k)
		if c == "n_alive" and not nd.contains("fought"):
			bad_need.append(k)
		var en := String(lines[k].get("en", "")).to_lower()
		if (en.contains("everybody's still here") or en.contains("everyone's still here") or en.contains("put the kettle on")) and not nd.contains("clean") and not c.begins_with("wd_"):
			bad_need.append(k)
		if en.contains("hangar's going to be quiet") and not nd.contains("lost"):
			bad_need.append(k)
		if en.contains("burned up there") and not nd.contains("lasers"):
			bad_need.append(k)
	ok.call("SHTF / chatter: the new takes carry their gates (more: not_done, n_alive: fought, clean / lost / lasers)", bad_need.is_empty() and not PilotRadio.need_ok("lost") and PilotRadio.need_ok("clean"), str(bad_need))
	var dry := []
	for k in lines:
		var c := String(k).get_slice(".", 0)
		var en := String(lines[k].get("en", "")).to_lower()
		if c == "c_ammo" and not (en.contains("out") or en.contains("empty") or en.contains("dry")):
			dry.append(k)  # (said only with every gun and magazine empty: wingman.gd)
		if c in ["downed", "c_downed"] and (en.contains("leg") or en.contains("arm ")):
			dry.append(k)  # (a knock-down: no claims about what's broken)
		if c == "x_jump" and (en.contains("both") or en.contains("going down")):
			dry.append(k)  # (one unit gone, still flying)
	ok.call("SHTF: the takes say only what their trigger knows (dry = all empty; down = knocked over; one jump unit)", dry.is_empty(), str(dry))
	var tight := []
	for k in lines:
		var c := String(k).get_slice(".", 0)
		if c in ["onme", "panic", "x_surround", "n_grief", "n_react_dead", "c_grief", "warning"] and PilotRadio._intensity(lines[k]) == "calm":
			tight.append(k)
		var letters := RegEx.create_from_string("[^a-z]").sub(String(lines[k]["en"]).to_lower(), "", true)
		if c in ["n_grief", "c_grief"] and not (String(k).ends_with(".a") or String(k).ends_with(".b")) and RegEx.create_from_string("[^no]").search(letters) == null:
			tight.append(k)  # (no new bare "nooo": the name scream, then a real reaction)
	ok.call("SHTF: the emergencies are urgent / screamed, no bare 'nooo' takes added", tight.is_empty(), str(tight))
	var vfile = JSON.parse_string(FileAccess.get_file_as_string("res://data/radio_lines_variants.json"))
	var rl: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/radio_lines.json"))["lines"]
	rl.merge(JSON.parse_string(FileAccess.get_file_as_string("res://data/radio_lines_sortie.json"))["lines"])  # (the Nakamura Line's call's takes)
	for f in DirAccess.get_files_at("res://data"):  # (and every other mission's: S&D's, THE SEAWALL's, the resupply's, REFUGEE's own CP takes)
		if f.begins_with("radio_lines_") and f.ends_with(".json") and f != "radio_lines_variants.json":
			var more = JSON.parse_string(FileAccess.get_file_as_string("res://data/" + f))
			if more is Dictionary and more.get("lines") is Dictionary:
				rl.merge(more["lines"])
	var vbad := []
	for k in (vfile["lines"] as Dictionary):
		var v: Dictionary = vfile["lines"][k]
		# (a call's take plays as itself, no callsign: Radio.say; a list: a take of each)
		for base in (v["variant_of"] if v["variant_of"] is Array else [v["variant_of"]]):
			if not rl.has(base) or String(rl[base]["speaker"]) != String(v["speaker"]) or not ResourceLoader.exists("res://audio/radio/%s.wav" % k):
				vbad.append(k)
		if v.has("follow") and not (vfile["lines"] as Dictionary).has("%s__%s" % [v["follow"], String(k).get_slice("__", 1)]):
			vbad.append(k)
	ok.call("Variant takes: the base's own speaker, recorded, a reply's joke exists", vbad.is_empty(), str(vbad))
	# THE CAPTAIN'S WING: the flight's lead orders are Kurenai's while she leads (Story._lead_route)
	var capl: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/radio_lines_captain.json"))["lines"]
	const CW_FILE := "res://data/sorties/captain/sortie.json"
	if not FileAccess.file_exists(CW_FILE):
		# (the mission was mothballed 2026-11-27, b4c692d26: archive/mothballed/2026-11-27/data/sorties/captain; this check
		# comes back with it. The checks below on its line file, still in data/, run as before.)
		print("RADIO GATING CAPTAIN'S WING: the intercept order is Kurenai's: SKIPPED (the mission is mothballed, no %s)" % CW_FILE)
	else:
		var cw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CW_FILE))
		var cwl: Dictionary = {}
		for k in cw:
			if cw[k] is Dictionary and (cw[k] as Dictionary).has("lines") and (cw[k]["lines"] is Dictionary) and cw[k]["lines"].has("warn"):
				cwl = cw[k]["lines"]
		var ku := String(cwl.get("lead:st_sj_01_intercept", ""))
		ok.call("CAPTAIN'S WING: the intercept order is Kurenai's (recorded), 01's charge order routed", ku != "" and String(capl.get(ku, {}).get("speaker", "")) == "KU"
			and ResourceLoader.exists("res://audio/radio/%s.wav" % ku) and cwl.has("lead:st_cw_01_charge"), ku)
	# THE CAPTAIN'S WING round 2 (the Developer 2026-10-20, report #3): a take about the speaker's own
	# damage ("Shot my machine full of holes again") needs that machine really hit
	var holes := []
	for k in lines:
		var en := String(lines[k].get("en", "")).to_lower()
		if (en.contains("full of holes") or en.contains("shot my machine")) and not String(lines[k].get("need", "")).contains("hurt"):
			holes.append(k)
	ok.call("#3(cw) damage takes need real damage", holes.is_empty() and String(lines.get("humour.c", {}).get("need", "")) == "hurt", str(holes))
	PilotRadio._need_slot = -1
	ok.call("#3(cw) the gate: no machine, no damage", not PilotRadio.need_ok("hurt") and not PilotRadio.slot_hurt(1))
	# #6: CP is a military professional under stress (her voice sheet, data/voice_sheets.json sheets.CP: tag_ban,
	# the stability band): none of her CAPTAIN'S WING lines asks for a banned delivery or a less stable take
	var vs = JSON.parse_string(FileAccess.get_file_as_string("res://data/voice_sheets.json"))
	var cpsheet: Dictionary = (vs["sheets"]["CP"] as Dictionary) if vs is Dictionary else {}
	var ban: Dictionary = cpsheet.get("tag_ban", {})
	var wild := []
	for k in capl:
		var l: Dictionary = capl[k]
		if String(l.get("speaker", "")) != "CP":
			continue
		var tg := String(l.get("tags", "")).to_lower()
		for b in ban:
			if tg.contains("[" + String(b) + "]"):
				wild.append("%s %s" % [k, b])
		var st: Dictionary = l.get("settings", {})
		if st.has("stability") and float(st["stability"]) < float(cpsheet.get("settings", {}).get("stability", {}).get("calm", [0.0])[0]):
			wild.append("%s stability" % k)
	ok.call("#6(cw) CP's voice sheet, and her lines keep to it", not ban.is_empty() and wild.is_empty(), str(wild))
	# #5: the army calls the flight by its FLIGHT CALLSIGN, not "TSF" (every choice's name clip recorded in
	# that speaker's voice, the body recorded name-free)
	var tsf := []
	var noclip := []
	var vocative := RegEx.create_from_string("(^|[.!?] )TSF,|, TSF[.!?]|[Tt]hank you, TSF")
	var choices: Array = Radio.flight_choices()
	var armyl: Dictionary = capl.duplicate()
	for k in sj:  # (LASERJAGD's line too: the coordinator's follow-up, st_sj_ln_*)
		if String(sj[k].get("speaker", "")) == "LN":
			armyl[k] = sj[k]
	for k in armyl:
		var l: Dictionary = armyl[k]
		if vocative.search(String(l.get("en", ""))) != null:
			tsf.append(k)
		if String(l.get("to", "")) == "flight" and String(l.get("speaker", "")) in ["AO", "LN"]:
			if not ResourceLoader.exists("res://audio/radio/body/%s.wav" % k):
				noclip.append(k + " body")
			for w in choices:
				var base := "res://audio/radio/cs/%s_%s_to_" % [String(l["speaker"]).to_lower(), String(w).to_lower()]
				if not (ResourceLoader.exists(base + "urgent.wav") or ResourceLoader.exists(base + "calm.wav")):
					noclip.append("%s %s" % [k, w])
	ok.call("#5(cw) the line calls the flight by its callsign, not 'TSF' (the captain's and LASERJAGD's)", tsf.is_empty(), str(tsf))
	ok.call("#5(cw) every flight callsign recorded for the army's calls", noclip.is_empty() and capl.has("st_cw_ln_relieved"), str(noclip))
	print("RADIO GATING %s (%d checks%s)" % ["PASS" if fails.is_empty() else "FAIL", n[0], (": " + ", ".join(fails)) if not fails.is_empty() else ""])
	tree.quit()
