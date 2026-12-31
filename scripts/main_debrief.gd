extends "res://scripts/main_cameras.gd"
## Part of main.gd, split by layer (tools/split_gd.py; docs/architecture/README.md).
## Layer 6 of 9: return to base, results rows and screen, court martial, ranks, rewards, grade, payout; world stop and objectives
## Holds no behaviour of its own beyond what was moved here verbatim; the finished
## object is main.gd, which extends the top layer.

func _fury_me() -> void:
	if not player.alive or mission_t - _fury_me_t < FURY_ME_GAP or mission_t - _kill_bark_t < 4.0:
		return
	if _kill_times.size() < FURY_ME_STREAK and Wingman._pg_near(swarm, player.pos, Wingman.CROWD_R).size() < PilotRadio.FURY_N:
		return
	var ks := FURY_ME.duplicate()
	ks.shuffle()
	ks.sort_custom(func(a, b): return float(_me_said.get(a, -1.0e9)) < float(_me_said.get(b, -1.0e9)))
	_fury_me_t = mission_t
	_kill_bark_t = mission_t
	_me(ks[0], 0.0)


## The sortie has ended (the debrief is up or on its way): no after-action rolls the wing's fates
## again (they came home), whatever happens in the seconds behind the debrief.
func _sortie_over() -> bool:
	return not hud.results.is_empty() or (story != null and story.get("_end_t") != null and float(story._end_t) >= 0.0)


## Another human pilot still flying this sortie (host: then it goes on for real after my death).
func other_humans_alive() -> bool:
	for s in remotes:
		if s != Net.my_slot and Net.is_human(s) and remotes[s].alive and remotes[s].visible:
			return true
	return false


## Where a sortie's end goes: the base; the host lost (main_net's connection_failed): out of its game and to the menu.
func _home() -> String:
	if _host_lost:
		Net.menu_note = (Net.reject_reason if Net.reject_reason != "" else "The host was lost.") + " Your sortie is on your pilot's record."  # (the first: kicked)
		Net.leave()
		return "res://menu.tscn"
	return Game.lobby_scene if Game.lobby_scene != "" else LobbyLayout.scene()


## why: what sent the pilot home early, for a crash report (the pause menu's choices); "" = the sortie's end, the host's RTB.
## card: the loading screen first (LoadingScreen.home), the pause menu gone, and one frame drawn under it before the record
## and the change of scene: loading the base and freeing the mission stop the frames for seconds on most PCs, which looked
## like the game frozen on its pause menu (NDIV-1T, the "pause-menu freeze"). QUIT TO DESKTOP passes false: the game
## closes this same frame, so the record is written before this returns. Headless and test runs: no screen, no wait.
func _return_to_base(why := "", card := true) -> void:
	if _returned:
		return
	_returned = true
	# (On disk at once, with the log lines still held in memory: a game closed or stuck on the way home says so in its
	# crash report. Till 0.7.8 a pause-menu choice that went home left only "PAUSE menu open" as the last line.)
	Crash.note_doing("returning to the base" + ("" if why == "" else " (%s)" % why))
	if pause_menu != null:
		pause_menu.drop()
	if card and not (misconduct != null and misconduct.relieved) \
			and LoadingScreen.home(("BACK TO THE MISSION BUILDER" if free_cam != null and free_cam.run != null and free_cam.run.to_builder() else "BACK TO THE MAIN MENU") if _host_lost or Game.debug_flight else "RETURNING TO BASE"):
		_home_wait = true  # (the host lost meanwhile: main_net leaves the scene change to this, _home)
		await RenderThread.drawn(get_tree())  # (that frame drawn, the separate render thread's too: then the long part)
		await VrFront.shown()  # (and in the headset; nothing on a monitor)
		_home_wait = false
		if not is_inside_tree():
			return
	if after_action == null and player != null and not player.alive and not _sortie_over() and Net.is_host() and not other_humans_alive():
		AfterAction.trigger(self)  # (left while going down, before it could play: the wing's fate is still rolled)
	if after_action != null:
		after_action.finish_now()  # (left mid-sequence: every fate on the record all the same)
	if mission_data.has("sortie_roll"):
		SortieGen.forget(Game.mission_id)  # (flown: the next prime rolls a new sortie)
	if Game.debug_flight:
		# The menu's debug test flight: nothing on the record, straight back to the menu.
		Game.debug_flight = false
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		get_tree().change_scene_to_file("res://menu.tscn")
		return
	if preload("res://scripts/custom_missions/variant.gd").flying(mission_data):
		# A GAME OPERATION flown with the wing (MissionBoard: ORDERS): off the record, as the simulator and the solo
		# operation are. No sortie, no kills, never a death: a custom mission's odds mustn't cost anyone a pilot.
		Pilots.last_mission = {"returned": true, "kia": {}, "simulation": true}
		if Net.is_host():
			_post_result()  # (the wing's summary line: a guest who left early is waiting on it)
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		get_tree().change_scene_to_file(_home())
		return
	if training != null:
		# A simulation: no sortie, no kills, and never a death on the record.
		Pilots.last_mission = {"returned": true, "kia": {}, "simulation": true}
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		get_tree().change_scene_to_file(_home())
		return
	if not Pilots.persona.is_empty():
		# Flown as a story's premade pilot (FIREFLIES): their fate is theirs; my pilot's record is
		# untouched (no sortie, no kills, never KIA). The lounge still gets the flight's kills (the
		# Hall of Heroes, LoungeCast.on_return).
		var ks := {}
		for row in hud.results:
			ks[int(row[0])] = int(row[3])
		SortiesFlown.record(self)  # (the story flown as its premade pilot: on the base's history all the same)
		Pilots.persona = {}
		Pilots.last_mission = {"returned": true, "kia": {}, "kills_by_slot": ks, "prologue": true}
		if _story_id() == "story_01" and Pilots.prologue_pending() and not hud.results.is_empty():
			# The campaign's prologue is over (FIREFLIES' funeral and debrief): next, a new pilot
			# reports in (PilotEnlist.new_pilot_card), or your own sortie pilot is back (Pilots.finish_prologue).
			Pilots.finish_prologue()
			Pilots.last_mission["new_pilot"] = true
		if Net.is_host():
			_post_result()
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		get_tree().change_scene_to_file(_home())
		return
	var st: Dictionary = Game.stats.get(Net.my_slot, {})
	var my_kills := int(st.get("kills", 0))
	var my_lasers := int(st.get("lasers", 0))
	for row in hud.results:
		if int(row[0]) == Net.my_slot:
			my_kills = int(row[3])
	if misconduct.relieved:
		_court_martial()
		return
	var cause := "Laser strike" if player.cause == "LASER STRIKE" else DeathCause.hall(player.cause)
	if player.cause == "EATEN ALIVE":
		cause = "Ejected, then eaten alive on foot"
	var wing_report := CharMemory.sortie_report(self)  # who flew with me (their memories, the romance)
	var my_id := String(Pilots.me.get("id", ""))
	var mname := String(mission_data.get("name", "OPERATION: LASERJAGD"))
	var tier := String(mission_data.get("sortie_tier", ""))  # (a modular sortie's DIFFICULTY: kept with the grade for a future reward hook)
	var squad := Fallen.squad_of(self)  # (before finish_mission: who flew it, for a death record)
	# THE CAUSALITY GLITCH (scripts/causality.gd): dead in the mission, alive on the record, a GIDS note kept; no sortie or class credit.
	var glitch: bool = not player.alive and Causality.for_you() and Pilots.has_pilot() and not Pilots.is_stand_in()
	var back_alive: bool = player.alive or glitch
	var entry := Pilots.finish_mission(back_alive, my_kills, my_lasers, cause, mname, String(hud.grade.get("id", "")), tier, "" if glitch else class_letter(), not glitch)
	if glitch:
		Causality.note(Pilots.me, cause, mname, Causality.witnesses(squad))
		Pilots.save_pilot()
	if not entry.is_empty():
		entry["squad"] = squad  # (Pilots.memorialise moves it to the death record: scripts/fallen.gd)
	var fl := []
	for row in hud.results:
		fl.append([int(row[0]), bool(row[2])])
	Pilots.record_status(mname, hud.grade, fl, flight_record(), tier, _final_record())
	var by_slot := {}  # the debrief's kills per wing slot (a story's whole flight: the lounge's Hall of Heroes)
	for row in hud.results:
		by_slot[int(row[0])] = int(row[3])
	Pilots.last_mission = {"returned": back_alive, "kia": entry, "kills_by_slot": by_slot, "left_early": left_early}
	if glitch:
		Pilots.last_mission["glitch"] = {"cause": cause, "mission": mname}
	if not Net.is_host():
		PilotGen.take_host_news()  # (the host's news of it, if it came first)
	Awards.to_lobby(Pilots.last_mission)  # (a commendation: the captain's ceremony in the hangar corridor, scripts/awards_ceremony.gd)
	SortiesFlown.record(self)  # SORTIES FLOWN: the base's history (host; a client's own sortie: its report carries it)
	var gen_dead := PilotGen.finish_sortie(self)  # (host) generated wingmates: sorties, the KIA, their replacements
	if after_action != null and "--aa-test" in OS.get_cmdline_user_args():
		_aa_records_check(gen_dead)
		get_tree().quit()
		return
	Romance.after_sortie(wing_report, back_alive, mname)  # (after it: a fallen Zero pilot's hall entry exists)
	CharMemory.after_sortie(wing_report, back_alive, my_kills, mname, my_id)
	if Net.is_host():  # (the sortie's own machine) its result for the MISSION WATCH terminal
		_post_result()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if Game.mission_id == "intro_exercise" and Intro.pending():
		get_tree().change_scene_to_file("res://intro.tscn")  # (the intro's exercise flown: back for its end card)
		return
	get_tree().change_scene_to_file(_home())


## One line for the lounge's MISSION WATCH "recent results" (Net.post_result: here, and the lobby).
## "HAYATE FLIGHT": a sortie's FLIGHT CALLSIGN for the records ("" for a story: its flight is canon).
func flight_record() -> String:
	return "%s FLIGHT" % radio.flight_label() if radio != null and radio.sortie_flight else ""


func _post_result() -> void:
	var pilots := [player] + Game.wing.filter(func(w): return not OtherWing.owns(w.slot) and not TsfFight.owns(int(w.slot))) + _left_pilots.values()  # (THE OTHER FLIGHT's losses aren't this flight's)
	var lost := 0
	for p in pilots:
		if not p.alive:
			lost += 1
	var k := 0
	for s in Game.stats:
		k += int(Game.stats[s].get("kills", 0))
	k = maxi(k, kills)
	var outcome := "COMPLETE" if not hud.results.is_empty() or swarm.lasers_alive() == 0 else ("WING LOST" if lost == pilots.size() else "RTB")
	if not hud.grade.is_empty():
		outcome = MissionStatus.text(hud.grade)  # (the mission status: MISSION WATCH's recent results)
	elif training == null:
		# (left before the debrief: graded on how it stood)
		outcome = MissionStatus.text(MissionStatus.grade(_objective_done(), lost, pilots.size() - lost, pilots.size(), _objective_short(), _objective_reason()))
	Net.post_result(String(mission_data.get("name", Game.mission_id)), "%s%s   %d:%02d   KILLS %d   LOST %d/%d" % [
		(flight_record() + "   ") if flight_record() != "" else "", outcome, int(mission_t) / 60, int(mission_t) % 60, k, lost, pilots.size()])


func _laser_centre() -> Vector3:
	var c := Vector3.ZERO
	var n := 0
	var cur: Swarm = Swarm._cur  # (the store's arrays by id, read directly: an accessor call per BETA costs ~5x the old Dictionary read, perf 2026-12-08; every record here is a real one and nothing in this loop writes the arrays) (swarm.lasers holds real records only)
	for l in swarm.lasers:
		var id: int = l["id"]
		if cur._alive[id] != 0:
			c += cur._pos[id] if cur._det[id] != 0 else (swarm.blobs[cur._bl[id]]["pos"] as Vector3) + cur._off[id]
			n += 1
	return c / maxf(n, 1)


func _on_beta_killed(kind: String, pos: Vector3) -> void:
	kills += 1
	hud.kills = kills
	var d := pos.distance_to(player.pos)
	if bombing.active and bombing.eta() <= 0.0:
		return  # under the carpet bombing thousands die at once: the bombs are the sound
	if swarm.mute_kills:
		return  # a self-destruct: the blast is the sound
	if weapons != null and weapons.flesh != null:
		weapons.flesh.death(kind, d)  # (FleshAudio: on the Gore bus, under the guns, rate-limited and capped: playtest note #8)
	var mine := int(Game.stats.get(Net.my_slot, {}).get("kills", 0))
	if mine > _my_kills_seen:
		_my_kills_seen = mine
		CharMemory.my_kill_at(pos)  # (a wingmate down or being eaten nearby: you saved them; their memory of it)
		_kill_times.append(mission_t)
		while not _kill_times.is_empty() and mission_t - float(_kill_times[0]) > 5.0:
			_kill_times.pop_front()
		if mission_t - _kill_bark_t > KILL_BARK_GAP:
			# (no repeats: the Developer, 2026-10-11. The same words back within PilotRadio.REPEAT_GAP s: unsaid)
			if kind == "destroyer" and mission_t - float(_me_said.get("me_destroyer", -1000.0)) > PilotRadio.REPEAT_GAP:
				_kill_bark_t = mission_t
				_me("me_destroyer", 0.0)
			elif _kill_times.size() >= 8:  # a real streak, not a stray kill
				var ks := ["me_kill_a", "me_kill_b", "me_kill_c"]
				ks.shuffle()
				ks.sort_custom(func(a, b): return float(_me_said.get(a, -1.0e9)) < float(_me_said.get(b, -1.0e9)))  # (the one said longest ago)
				if mission_t - float(_me_said.get(ks[0], -1.0e9)) > PilotRadio.REPEAT_GAP:
					_kill_bark_t = mission_t
					_me(ks[0], 0.0)
		_fury_me()
	if kind == "laser":
		var left := swarm.lasers_alive()
		if int(Game.stats.get(Net.my_slot, {}).get("lasers", 0)) > _my_lasers_said:
			_my_lasers_said += 1
			if mission_t - float(_me_said.get("me_laser", -1000.0)) > PilotRadio.REPEAT_GAP:  # several lasers in a row: call the first (and never the same words twice in a breath)
				_me_said["me_laser"] = mission_t
				_kill_bark_t = mission_t
				radio.event("me_laser", true, true)
		if operation != null:
			operation.on_laser_killed()  # per-nest calls; the last nest calls the bombers
			return
		if story != null or showcase != null:
			return  # a story's Laser-class are the sky's, not an objective
		radio.event("laser_down_%d" % left, false, true)
		if left == 0 and Net.is_host() and not bombing.active:
			var seed := randi()
			Net.send_bombing(seed)
			_call_bombers(seed)


func _swarm_targets() -> Array:
	if training != null:
		return training.swarm_targets()
	# The BETA hunt the pilots, and the allied ground units in contact (Allies.swarm_targets).
	var out := [] if allies.spectator else [player]
	for slot in remotes:
		if Net.is_human(slot):
			out.append(remotes[slot])
	for wm in Game.wing:
		if wm is Wingman and wm.alive and after_action == null:
			out.append(wm)
	var tq := Hitch.ts()  # (--cpuprof: ally.targets, the registry's walk; of the swarm's section)
	allies.swarm_targets(out)
	Hitch.lap_s("ally.targets", tq)
	return out


## Tests (--kia): did the test kill this wing slot?
func _test_kia_slot(slot: int) -> bool:
	return _kia_slots.has(slot)


func _on_swarm_latched(slot: int, count: int) -> void:
	if allies.on_swarm_latched(slot, count):
		return  # an allied unit (slot >= Allies.SLOT_BASE)
	var lq := Hitch.t()
	var parts := swarm.latched_parts(slot)  # (where each holds on: what it eats, where it's drawn)
	Net.send_latched_display(slot, count, parts)
	lq = Hitch.lap2("latch.net", lq)
	if slot == Net.my_slot:
		_on_latched(count, parts)
		lq = Hitch.lap2("latch.me", lq)
	elif _wingman(slot):
		_wingman(slot).set_latched(count, parts)
		lq = Hitch.lap2("latch.wing", lq)
	else:
		Net.send_latched(slot, count, parts)
		if remotes.has(slot):
			remotes[slot].set_latched(count, parts)


## Lasers dead: the sky is open. CP calls the bombers; everyone has 30 s to climb.
func _call_bombers(seed: int) -> void:
	if operation != null:
		operation.call_bombers(seed)  # every nest, while the wing falls back to the rally point
		return
	var herd: Dictionary = swarm.blobs[swarm.blobs.size() - 1]
	bombing.start(herd["pos"], Vector2(float(herd["rx"]), float(herd["rz"])), seed)
	radio.event("bombers_inbound")
	_me("me_climb", 9999.0)


func _on_bombing_done() -> void:
	if story != null and story.ss != null:
		# (a modular sortie's bombers: its own beats say it (CP's payoff, the SL's) and go on, to the
		# hold at the line or another order: not the stock "BETA swarm eliminated... Return to base."
		# and the player's "RTB", which came first and contradicted them)
		return
	radio.event("bombing_done", false, true)
	_me("me_rtb", 9999.0)
	if story != null:
		return  # (a story's bombers: its own beats go on to the debrief)
	_results_t = 8.0 if operation == null else 16.0  # let CP (and the wing) finish, then fade to the debrief


## The debrief: one row per TSF in the wing.
## Relieved of command (scripts/misconduct.gd): the pilot is dead on the record (Pilots.finish_mission's
## bookkeeping, like a KIA) but struck from the roll, not memorialised (Pilots.strike_from_roll: no Hall
## of Heroes); then the court-martial and the firing squad (firing_squad.tscn), then the lounge (the
## EXECUTED card and a new pilot).
func _court_martial() -> void:
	var st: Dictionary = Game.stats.get(Net.my_slot, {})
	var mname := String(mission_data.get("name", "OPERATION: LASERJAGD"))
	var rec := misconduct.record.duplicate()
	rec.merge(Misconduct.accused(), true)
	rec["mission"] = String(rec.get("mission", mname))
	var wing_report := CharMemory.sortie_report(self)
	var my_id := String(Pilots.me.get("id", ""))
	var romance := Romance.mine().duplicate()  # (taken before the pilot is gone: who they were seeing)
	var squad := Fallen.squad_of(self)
	var entry := Pilots.finish_mission(false, int(st.get("kills", 0)), int(st.get("lasers", 0)), "Executed by firing squad", mname,
		String(hud.grade.get("id", "")), String(mission_data.get("sortie_tier", "")), "", false)
	var fl := []
	for row in hud.results:
		fl.append([int(row[0]), bool(row[2])])
	Pilots.record_status(mname, hud.grade, fl, flight_record(), String(mission_data.get("sortie_tier", "")))
	entry["executed"] = true
	entry["squad"] = squad  # (Pilots.strike_from_roll moves it to the death record)
	entry["charges"] = Misconduct.charges(rec, "%s %s" % [rec["rank"], rec["name"]], Misconduct.pronouns(String(rec["body"]))).map(func(c): return c["title"])
	rec["entry"] = entry
	var by_slot := {}
	for row in hud.results:
		by_slot[int(row[0])] = int(row[3])
	Pilots.last_mission = {"returned": false, "kia": {}, "executed": rec, "kills_by_slot": by_slot}
	SortiesFlown.record(self)
	PilotGen.finish_sortie(self)
	Romance.after_sortie(wing_report, false, mname)
	CharMemory.after_sortie(wing_report, false, 0, mname, my_id)
	Pilots.record_execution(rec, wing_report, romance)  # (struck from the roll; the cast hear of it)
	if Net.is_host():
		_post_result()
	LogBatch.out("COURT-MARTIAL: %s %s \"%s\" (%s) - the firing squad" % [rec["rank"], rec["name"], rec["callsign"], rec.get("trigger", "")])
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().change_scene_to_file("res://firing_squad.tscn")


func _results_rows() -> Array:
	var rows := []
	var slots: Array = story.result_slots() if story != null else Net.flight_slots()  # (01-04, and 05-08 where a human flew: WING SIZE 8)
	for slot in slots:
		var alive := true
		var why := ""
		var ph := "mech"
		if slot == Net.my_slot:
			alive = player.alive
			why = player.cause
			ph = player.phase
		else:
			for w in Game.wing + _left_pilots.values():
				if (w is Wingman and w.slot == slot) or (w is RemotePilot and w.slot == slot):
					alive = w.alive
					why = w.cause
					ph = w.phase
		if story != null and alive:
			var fate := story.fate_of(slot)  # (a story where nobody comes home: FIREFLIES)
			if fate != "":
				alive = false
				why = fate
		var st: Dictionary = Game.stats.get(slot, {"kills": 0.0, "shots": 0.0, "hits": 0.0, "dmg": 0.0})
		var nm: String = PilotGen.full_name(PilotGen.flying(slot)) if PilotGen.name_of(slot) != "" else hud._pilot_name(slot)
		var hcs := ""  # a human's callsign beside the name: SAKURA "REAPER" (docs/player_callsigns.md)
		if slot == Net.my_slot and (Pilots.has_pilot() or not Pilots.persona.is_empty()):
			hcs = Pilots.flying_callsign()
		else:
			hcs = String(Net.flew(slot).get("cs", ""))  # (one who left the sortie early too)
		if hcs != "" and hcs != nm.to_upper():
			nm = "%s \"%s\"" % [nm, hcs]
		var tag := "EJECTED" if ph != "mech" else ""
		if why == Misconduct.CAUSE:
			tag = "ARRESTED"  # (relieved of command: scripts/misconduct.gd)
		if alive and after_action != null and after_action.row_status(slot) != "":
			tag = after_action.row_status(slot)  # (the after-action: got out without you)
		rows.append([slot, nm, alive, int(st["kills"]), int(st["shots"]), int(st["hits"]), int(st["dmg"]),
			why, tag, _face_desc(slot), int(st.get("lasers", 0)),  # ([10] the Laser-class bagged: the debrief's LASER-CLASS column)
			int(st.get("destroyers", 0)), int(st.get("blade", 0))])  # ([11] Destroyer-class, [12] blade kills: the AWARDS, scripts/awards.gd)
	return rows


## The debrief's second block: THE OTHER FLIGHT's pilots ([slot, label, name, alive, kills, dmg, fate]; fate "KIA" / "EJECTED" / "OK").
## Not in `results`: the grade, awards and rewards read only the player's own flight. TSF FIGHT's hostiles aren't a flight of ours.
func _other_flight_rows() -> Array:
	var out := []
	var seen := {}
	for w in Game.wing:
		var sl := int(w.slot)
		if not OtherWing.owns(sl) or TsfFight.owns(sl) or seen.has(sl):
			continue
		seen[sl] = true
		var st: Dictionary = Game.stats.get(sl, {})
		var fate := "KIA" if not w.alive else ("EJECTED" if w.phase != "mech" else "OK")
		out.append([sl, hud._pilot_label(sl), hud._pilot_name(sl), bool(w.alive), int(st.get("kills", 0)), int(st.get("dmg", 0)), fate])
	out.sort_custom(func(a, b): return a[0] < b[0])
	return out


## Who flew a slot, as a FACE descriptor (PilotPortrait.face): the debrief shows the dead's faces as
## the Hall of Heroes does. Made on the host (the rows go to the clients as they are).
func _face_desc(slot: int) -> Dictionary:
	if slot == Net.my_slot:
		if not Pilots.persona.is_empty() and Pilots.persona.has("portrait"):
			return {"portrait": String(Pilots.persona["portrait"])}
		return {"look": Pilots.flying_look()}
	if Net.online() and Net.is_human(slot):
		return {"look": Net.looks.get(slot, {})}  # (their lounge hello's look: the roster carries none)
	if Net.left_flight.has(slot):
		return {"look": Net.left_flight[slot]["look"]}
	var gm := PilotGen.flying(slot)
	if not gm.is_empty():
		return PilotPortrait.desc_of(gm)
	var lab := hud._pilot_label(slot)  # (a story's own flight: its painted portrait)
	if Radio.SPEAKERS.has(lab) or Radio.CAST.has(lab):
		return {"portrait": String(Radio.speaker_info(lab).get("portrait", lab))}
	return {}


func _show_results(rows: Array) -> void:
	if shots_dir != "":
		LogBatch.out("TEST debrief at %.1f s: %s" % [mission_t, rows])
	hud.results = rows
	hud.other_rows = _other_flight_rows() if Net.is_host() or not Net.online() else []  # (host / solo only: a guest has no stats for them)
	hud.mission_time = mission_t
	if player != null and player.alive:
		player.no_death = true  # (the debrief is up: the mission's over, nothing kills the pilot now; StorySortie._end)
	# The mission status (scripts/mission_status.gd): the objective and who came back.
	if training == null:
		if story != null and story.ss != null and story.ss.evac != null and aa_objective < 0:
			story.ss.evac.debrief_now()  # (the ledger as it stands now: convoys reach the line while the debrief fades up)
		hud.grade = MissionStatus.from_rows(_objective_done(), rows, _objective_short(), _objective_reason())
		if misconduct.relieved and not Net.online():
			# Alone and relieved of command: that's the mission's end (scripts/misconduct.gd).
			hud.grade = hud.grade.duplicate()
			hud.grade.merge({"title": "RELIEVED OF COMMAND", "title_ja": "指揮権剥奪・拘束", "sub": "ARRESTED - REMOTE LOCKOUT", "colour": Color(1.0, 0.22, 0.17), "completed": false}, true)
		misconduct.summary()
		var tier := String(mission_data.get("sortie_tier", ""))
		LogBatch.out("MISSION STATUS %s: %s%s" % [_story_id(), MissionStatus.text(hud.grade), ("  [%s TIER]" % tier) if tier != "" else ""])
		if story != null and story._wingmode != null:
			story._wingmode.final(story)  # (tests, --wingmode-log: the wing's movement modes' verdict)
		if story != null and story._holdpos != null:
			story._holdpos.final(story)  # (tests, --holdpos-log: the AI flight on the hold beats' line)
		# (CP's word on it is said before the fade now: the sortie's wind-down, StorySortie)
	_stop_world()
	AudioLog.dump(get_tree(), "debrief at %.1f s" % mission_t)
	if "--test-rtb-debrief" in OS.get_cmdline_user_args() and _test_rtb < 0.0:
		_test_rtb = mission_t + 2.5  # tests: back to base from the debrief (the new game's flow test)
		quit_at = 0.0
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if story != null and not story.sortie and not _story_recorded and not Game.debug_flight:
		_story_recorded = true  # (once: a client can be sent the rows again)
		Pilots.story_result(_story_id(), story.success(), story.ending, String(hud.grade.get("id", "")))
	_award_rewards()
	if training == null:
		_class_promotions(rows)
		if not _victory_music_done and not hud.grade.is_empty():
			_victory_music_done = true  # (once: a client can be sent the rows again)
			VictoryMusic.play(hud, String(hud.grade.get("id", "")))  # (a clean VICTORY: the heroic track, LJ round 3 #9)
	_rank_log()


## PILOT CLASS (scripts/pilot_ranks.gd): the letter this mission's XP goes by: its final roll (sortie_final: lifted by what went
## wrong), else its DIFFICULTY ("" = none: training, a
## debug flight, a premade pilot's story).
func class_letter() -> String:
	if training != null or Game.debug_flight or preload("res://scripts/custom_missions/variant.gd").flying(mission_data):
		return ""
	var fin := String(sortie_final.get("grade", ""))
	return fin if fin in PilotRanks.LETTERS else PilotRanks.letter_for(_story_id(), mission_data)


## Tests (--rank-log): each AI wingman's PILOT CLASS and how it flew, at the debrief: kills, accuracy,
## damage taken, its hull, the Destroyer dashes, combat quick-dashes and chains, and whether it lived.
func _rank_log() -> void:
	if not "--rank-log" in OS.get_cmdline_user_args():
		return
	for w in Game.wing:
		if not w is Wingman:
			continue
		var st: Dictionary = Game.stats.get(int(w.slot), {})
		var shots := int(st.get("shots", 0))
		LogBatch.out("WINGRANK %s slot %d %-8s %s kills %d shots %d hits %d acc %s dmg %d hull %.0f%% dz_dash %d qd %d chains %d slam_jinks %d" % [_story_id(), int(w.slot),
			w.pilot_class if w.pilot_class != "" else "-", "ALIVE" if w.alive else "KIA(%s)" % w.cause, int(st.get("kills", 0)), shots, int(st.get("hits", 0)),
			("%d%%" % roundi(100.0 * float(st.get("hits", 0)) / shots)) if shots > 0 else "-", int(st.get("dmg", 0)), SortieCaptain.hull_of(w) * 100.0,
			w.dz_dodges, w.qd_count, w.chain_count, w.slam_jinks])


## The debrief's PROMOTED notices (every machine works out the same from the synced roster; my own
## pilot from my record): slot -> the class they're promoted to. A completed mission (VICTORY or
## PYRRHIC VICTORY) the pilot came home from counts (PilotRanks.credit, applied on the way home:
## Pilots.finish_mission, PilotGen.finish_sortie). A small fanfare for a promotion.
var _xp_said := false
func _class_promotions(rows: Array) -> void:
	hud.promotions.clear()
	var letter := class_letter()
	if _custom_up != "":
		hud.promotions[Net.my_slot] = _custom_up  # (a MISSION BUILDER mission's: _custom_xp has credited it)
		if not _custom_fanfare:
			_custom_fanfare = true  # (once: a client can be sent the rows again)
			_promotion_fanfare()
	if letter == "" or hud.grade.is_empty() or Misconduct.CAUSE in rows.map(func(r): return String(r[7])):
		return
	var ok := bool(hud.grade.get("completed", false))
	var flawless := String(hud.grade.get("id", "")) == MissionStatus.VICTORY
	for r in rows:
		var slot := int(r[0])
		var up := ""
		if not bool(r[2]):
			continue
		if slot == Net.my_slot:
			if Pilots.persona.is_empty() and Pilots.has_pilot() and not Pilots.is_stand_in():
				var kl := int(Pilots.me.get("kills", 0)) + int(r[3])
				up = PilotRanks.preview(Pilots.me, letter, ok, flawless, kl)
				hud.class_after = PilotRanks.after(Pilots.me, letter, ok, flawless, kl)
				if ok and not _xp_said:  # (promoted too: the banner has the new class, not what the mission gave; a player's report on 0.7.11)
					_xp_said = true  # (once: a client can be sent the rows again)
					hud.debrief_lines.append(["+%d XP    %s" % [PilotRanks.xp_of(letter), PilotRanks.progress_shown(hud.class_after)], Color(0.6, 0.85, 1.0)])
		else:
			var m := PilotGen.flying(slot)
			if not m.is_empty():
				up = PilotRanks.preview(m, letter, ok, flawless, int(m.get("kills", 0)) + int(r[3]))
		if up != "":
			hud.promotions[slot] = up
	LogBatch.out("PILOTRANKS debrief %s (%s grade, %s): %s" % [_story_id(), letter, String(hud.grade.get("id", "")),
		", ".join(rows.map(func(r): return "%d %s%s" % [int(r[0]), PilotRanks.slot_class(int(r[0]), hud._pilot_label(int(r[0]))),
			(" -> PROMOTED " + String(hud.promotions[int(r[0])])) if hud.promotions.has(int(r[0])) else ""]))])
	if not hud.promotions.is_empty():
		_promotion_fanfare()


func _promotion_fanfare() -> void:
	if sfx != null:
		var st := load("res://audio/sfx/promotion_fanfare.wav") as AudioStream
		if st != null:
			var ap := AudioStreamPlayer.new()
			ap.stream = st
			ap.volume_db = -6.0
			ap.bus = Game.sfx_bus()
			hud.add_child(ap)
			get_tree().create_timer(2.3).timeout.connect(ap.play)  # (as the table fades up)


## The WARDROBE's rewards (scripts/cosmetics.gd), this machine's player's own (every player in a co-op
## sortie rolls on their own debrief): a sortie's DIFFICULTY tier on a VICTORY (2 rolls) or a PYRRHIC
## VICTORY (1), cosmetics and Beta-Bash cards, kept by the account whatever happened to the pilot; a story
## mission's signature item on its first completion. Shown over the debrief (RewardStrip).
func _award_rewards() -> void:
	if not _rewards_done and training == null and not hud.grade.is_empty() and preload("res://scripts/custom_missions/variant.gd").flying(mission_data):
		_rewards_done = true
		_custom_rewards()
		return
	if _rewards_done or training != null or Game.debug_flight or hud.grade.is_empty():
		return
	_rewards_done = true
	var is_story := story != null and not story.sortie
	var tier := String(mission_data.get("sortie_tier", ""))
	_final_grade()
	_payout()
	Research.debrief(self)  # (a mod's research trees: this player's own points, a line a tree under the payout: scripts/research.gd)
	Awards.debrief(self)  # (the AWARDS: ribbons, badges, a commendation; debrief lines, the ceremony for the way home)
	_drops(tier, is_story)


## A MISSION BUILDER mission's rewards (the Developer 2026-12-22: "can you allow rewards for custom missions, could be exploited with
## cheap easy missions but eh", "so commisary credits and cards"): credits by your own kills (SortiePayout.compute_custom) and
## the drops of its DIFFICULTY for a win, flown alone or with the wing. XP since 2026-12-30 (_custom_xp). No medals, research or
## fates: off the record still.
## WATCH pays nothing: the test pilot flew it (online too: scripts/watch_along.gd).
func _custom_rewards() -> void:
	if bool((mission_data["sortie_roll"]["variant"] as Dictionary).get("watch", false)) or free_cam.along:
		LogBatch.out("REWARDS none: watched")
		return
	var kills := 0
	for r in hud.results:
		if int(r[0]) == Net.my_slot:
			kills = int(r[3])
	var p := SortiePayout.compute_custom(SortiePayout.data(), kills, String(hud.grade.get("id", "")), int((Game.stats.get(Net.my_slot, {}) as Dictionary).get("tsf", 0)))
	if int(p["total"]) > 0:
		p = _merc_pay(p)
	if int(p["total"]) > 0:
		_pay_in(p, String(p["text"]))
	if JoinRun.guest_live != null and JoinRun.guest_live.arrived_t > mission_t * 0.5:
		LogBatch.out("REWARDS joined at %.0f s of %.0f: under half the operation flown, no drops" % [JoinRun.guest_live.arrived_t, mission_t])
		return
	_custom_xp(kills)
	_drops(String(mission_data.get("sortie_tier", "")), false)


## A MISSION BUILDER mission's XP (the Developer 2026-12-30: "also enable XP for custom missions for 0.8.1"): your own pilot's, for a
## win you came back from, by the mission's grade and your kills (PilotRanks.custom_letter). Written now, as the credits are: the
## way home from one keeps nothing.
var _custom_up := ""
var _custom_fanfare := false
func _custom_xp(kills: int) -> void:
	if not bool(hud.grade.get("completed", false)) or not Pilots.persona.is_empty() or not Pilots.has_pilot() or Pilots.is_stand_in():
		return
	if not hud.results.any(func(r): return int(r[0]) == Net.my_slot and bool(r[2])):
		return
	var grade := PilotRanks.letter_for(_story_id(), mission_data)
	var tsf := int((Game.stats.get(Net.my_slot, {}) as Dictionary).get("tsf", 0))
	var letter := PilotRanks.custom_letter(grade, kills, tsf)
	if letter == "":
		LogBatch.out("PILOTRANKS custom mission: no XP (%d kills, %d TSFs, %s grade)" % [kills, tsf, grade])
		return
	_custom_up = PilotRanks.credit_custom(Pilots.me, letter)
	if _custom_up != "":
		Cosmetics.apply_to_me()  # (the new class's suit, as Pilots.finish_mission)
	Pilots.save_pilot()
	hud.class_after = Pilots.me.duplicate(true)
	hud.debrief_lines.append(["+%d XP    %s" % [PilotRanks.xp_of(letter), PilotRanks.progress_shown(Pilots.me)], Color(0.6, 0.85, 1.0)])
	LogBatch.out("PILOTRANKS custom mission: +%d XP (%s of %s, %d kills, %d TSFs)%s" % [PilotRanks.xp_of(letter), letter, grade, kills, tsf, " PROMOTED " + _custom_up if _custom_up != "" else ""])


## The drops of a mission of this DIFFICULTY, shown over the debrief.
func _drops(tier: String, is_story: bool) -> void:
	var rw := Cosmetics.debrief_rewards(tier, String(hud.grade.get("id", "")), _story_id(), is_story and story.success(), is_story)
	LogBatch.out("REWARDS %s [%s TIER, %s]: %s" % [_story_id(), tier if tier != "" else "-", String(hud.grade.get("id", "")),
		", ".join(rw.map(func(e): return "%s (%s)" % [e["uid"], e["tier"]])) if not rw.is_empty() else "none"])
	if not rw.is_empty():
		var lk: Dictionary = Pilots.me.get("look", {}) if not Pilots.me.is_empty() else Pilots.flying_look()
		hud.add_child(RewardStrip.new(hud, rw, lk))


func _final_grade() -> void:
	var h: Dictionary = mission_data.get("hardship", {})
	if h.is_empty() or story == null:
		return
	sortie_final = SortieGrade.final(h, story.beats_seen, mission_t)
	if sortie_final.is_empty():
		return
	var fg := String(sortie_final["grade"])
	var rg := String(sortie_final["rolled"])
	var why: Array = sortie_final["reasons"]
	var txt := "THAT WAS %s %s-GRADE SORTIE" % ["AN" if fg in ["A", "S"] else "A", fg]
	if fg != rg:
		txt += "  (ROLLED %s, HARDER THAN BRIEFED)" % rg
	if not why.is_empty():
		txt += ":  " + " / ".join(why)
	if SHOW_GRADE:
		hud.debrief_lines.append([txt, Color(1.0, 0.78, 0.35)])  # (THE D-S RATING kept off the screen: SHOW_GRADE)
	LogBatch.out("FINAL GRADE %s: rolled %s -> %s (%.1f pts: %s)" % [_story_id(), rg, fg, float(sortie_final["pts"]), ", ".join(why) if not why.is_empty() else "none"])


func _final_record() -> Dictionary:
	return {} if sortie_final.is_empty() else {"final": String(sortie_final["grade"]), "why": sortie_final["reasons"]}


## THE SORTIE PAYOUT (scripts/sortie_payout.gd, data/sortie_payout.json): this machine's player's own chits, by the
## final grade (else the sortie's DIFFICULTY) and the outcome; a line on the debrief; the account's, whatever happened
## to the pilot.
func _payout() -> void:
	var rw := SortiePayout.row(_story_id())
	if rw.is_empty() or Pilots.is_stand_in():
		return
	var g := String(sortie_final.get("grade", mission_data.get("sortie_tier", "")))
	var p := SortiePayout.compute(SortiePayout.data(), g, String(hud.grade.get("id", "")), bool(rw.get("bonus", true)))
	if int(p["total"]) <= 0:
		return
	p = _merc_pay(p)
	if int(p["total"]) <= 0:
		return
	var full := String(p["text"])
	if not SHOW_GRADE:
		p["text"] = "+%d COMMISSARY CREDITS" % int(p["total"])  # (the grade's letter kept off the debrief and the COMMISSARY's line)
	_pay_in(p, full)


## THE MERC ACE (list item 39, the Developer: "more aces the less credits you earn"): 1 hired half the pay, 2 a quarter, 3 none.
func _merc_pay(p: Dictionary) -> Dictionary:
	var mercs := PilotGen.merc_flown
	if mercs <= 0:
		return p
	var was := int(p["total"])
	p = PilotGen.merc_cut(p, mercs)
	hud.debrief_lines.append([PilotGen.merc_line(mercs, int(p["total"]), was), Color(1.0, 0.72, 0.4)])
	LogBatch.out("PAYOUT %s: MERC CONTRACT, %d flew: %d -> %d" % [_story_id(), mercs, was, int(p["total"])])
	return p


## Into the account, and its line on the debrief.
func _pay_in(p: Dictionary, full: String) -> void:
	var bal := SortiePayout.pay(p, "%s, %s" % [String(mission_data.get("name", _story_id())).trim_prefix("OPERATION: "), MissionStatus.TITLES.get(String(hud.grade.get("id", "")), "")])
	hud.debrief_lines.append(["%s   (BALANCE: %d)" % [p["text"], bal], Color(0.6, 1.0, 0.7)])
	LogBatch.out("PAYOUT %s: %s [%s] -> balance %d" % [_story_id(), full, String(hud.grade.get("id", "")), bal])


func _stop_world() -> void:
	if _world_stop_at >= 0.0 or world_stopped:
		return
	radio.close()
	MissionHush.hush(self, null, [], 2.0, "the debrief")
	_world_stop_at = mission_t + WORLD_STOP_AFTER
	LogBatch.out("DEBRIEF %.1f: the radio closed, the world's audio fading; the simulation stops in %.1f s" % [mission_t, WORLD_STOP_AFTER])


## What fights from a loop of its own (_process), not from _physics_process here: stopping that one leaves these going.
## THE SEAWALL's wall, towers and hangar, the fleet and its guns, the Fort-class, the Heavy Laser-class, the bombing, the
## wing. (2026-12-17, a player's 0.7.6 report: the fleet went on shelling and the wall ticking for 100 s behind the debrief.)
## Anything new with a loop like that goes in here; tools/debrief_stop_check.gd lists what's still running.
func _own_loops() -> Array:
	var out: Array = [bombing, SeawallSite.current, SeawallTowers.current, SeawallHangar.current, ZoneFleet.current]
	out.append_array(Game.wing)
	out.append_array(FortClass.all)
	out.append_array(HeavyLaser.all)
	return out


## The world behind the debrief, stopped: only the clock and the test hooks (back to base, quitting) are left.
func _stopped_tick(_dt: float) -> void:
	if not world_stopped:
		world_stopped = true
		for n in _own_loops():
			if is_instance_valid(n) and n is Node:
				(n as Node).process_mode = Node.PROCESS_MODE_DISABLED
		LogBatch.out("DEBRIEF %.1f: the simulation behind the debrief stopped" % mission_t)
	_test_hooks()
	if hud.results.size() > 0 and auto_name != "" and not free_cam.spectating and (quit_at <= 0.0 or quit_at > mission_t + 6.0):
		quit_at = mission_t + 6.0  # (a later --quit too: a test pilot killed early sat on the stopped debrief till then)


## Was the mission's objective done (the mission status)? A modular sortie: its own (the nest
## dead); a story: the story block's "status_objective" if it has one (FIREFLIES: false: the depot
## fell, whatever ending was played), else its success(); an operation: every nest down and the
## strike not aborted; the demo sortie: the Laser-class dead.
func _objective_done() -> bool:
	if aa_objective >= 0:
		return aa_objective == 1  # (the after-action's word: the wing finished it without you, or didn't)
	if story != null:
		if story.ss != null:
			return story.ss.objective_done()
		var sd: Dictionary = mission_data.get("story", {})
		if sd.has("status_objective"):
			return bool(sd["status_objective"])
		return story.success()
	if operation != null:
		return operation.nest >= operation.nests.size() and not operation.aborted
	return swarm.lasers_alive() == 0


## Done, but short of its mark ("" = no): REFUGEE EXTRACTION's evacuation run to its end with too
## few out ("48% SAVED": a PYRRHIC VICTORY, not a withdrawal).
func _objective_short() -> String:
	if aa_objective < 0 and story != null and story.ss != null:
		return story.ss.objective_short()
	return ""


## Why a withdrawal happened, when it had a reason worth the debrief ("" = none): THE CAPTAIN'S
## WING's early recall ("RECALLED BY CAPT. KURENAI").
func _objective_reason() -> String:
	if aa_objective < 0 and story != null and story.ss != null:
		return story.ss.objective_reason()
	return ""


## Tests (--aa-test): the after-action's KIA against what went on the record (the debrief's rows,
## PilotGen's hall entries, the roster, the sortie log's grade). Prints AA RECORDS PASS / FAIL.
func _aa_records_check(gen_dead: Array) -> void:
	var probs := []
	var dead_ids := {}
	for e in gen_dead:
		dead_ids[String(e.get("id", ""))] = String(e.get("cause", ""))
	for f in after_action.res.get("fates", []):
		var slot := int(f["slot"])
		var gm := PilotGen.flying(slot)
		var row := []
		for r in hud.results:
			if int(r[0]) == slot:
				row = r
		if row.is_empty():
			probs.append("%02d: no debrief row" % slot)
		elif bool(row[2]) == bool(f["kia"]):
			probs.append("%02d: debrief says %s, the resolution %s" % [slot, "alive" if row[2] else "KIA", "KIA" if f["kia"] else "alive"])
		elif bool(f["kia"]) and String(row[7]) != String(f["cause"]):
			probs.append("%02d: debrief cause %s, resolution %s" % [slot, row[7], f["cause"]])
		elif not bool(f["kia"]) and String(row[8]) != "EXTRACTED":
			probs.append("%02d: debrief status %s, not EXTRACTED" % [slot, row[8]])
		if gm.is_empty():
			continue
		var id := String(gm.get("id", ""))
		var in_hall := false
		for h in Pilots.server.get("hall", []):
			if String(h.get("id", "")) == id:
				in_hall = true
		var on_roster := false
		for x in PilotGen.living():
			if String(x["id"]) == id:
				on_roster = true
		if bool(f["kia"]) and (not dead_ids.has(id) or not in_hall or on_roster):
			probs.append("%02d %s: KIA but hall %s, roster %s, finish_sortie %s" % [slot, id, in_hall, on_roster, dead_ids.has(id)])
		if not bool(f["kia"]) and (dead_ids.has(id) or in_hall or not on_roster):
			probs.append("%02d %s: extracted but hall %s, roster %s" % [slot, id, in_hall, on_roster])
		if bool(f["kia"]) and dead_ids.has(id) and not DeathCause.same(String(dead_ids[id]), String(f["cause"])):
			probs.append("%02d: hall cause %s, resolution %s" % [slot, dead_ids[id], f["cause"]])
	var want := MissionStatus.from_rows(bool(after_action.res.get("objective_done", false)), hud.results)
	if String(hud.grade.get("id", "")) != String(want["id"]):
		probs.append("grade %s, the resolution makes it %s" % [hud.grade.get("id", ""), want["id"]])
	var slog: Array = Pilots.server.get("sortie_log", [])
	if slog.is_empty() or String(slog[slog.size() - 1].get("grade", "")) != String(hud.grade.get("id", "")):
		probs.append("sortie log grade missing / different")
	LogBatch.out("AA RECORDS %s: grade %s; %d recruits, %d living on the roster%s" % ["PASS" if probs.is_empty() else "FAIL", MissionStatus.text(hud.grade),
		(Pilots.last_mission.get("gen_new", []) as Array).size(), PilotGen.living().size(), ("; " + "; ".join(probs)) if not probs.is_empty() else ""])
func _apply_view() -> void:
	var ext := chase or _outside or cinema
	# (out of the machine, in the pod or on foot, the Developer 2026-10-28: "i ejected but main cockpit still visible
	# with guns out": the machine's own arms and guns stayed drawn round the pod's seat. Out of it, they go, and the
	# machine you left is drawn where it stands)
	var out: bool = player.phase != "mech"
	var body: bool = cockpit.body and not ext and not out  # (COCKPIT LAYOUT's trial, THE TSF'S OWN BODY: the machine itself, not FpArms' stand-ins)
	fp_arms.visible = not ext and not out and not body
	chase_view.visible = ext
	player_model.visible = ext or out or body
	if cockpit.body:
		cockpit.body_show(player_model, body)
	chase_cam.current = ext
	sensor_cam.current = not ext
	chase_cam.near = 0.08 if (_outside or cinema) else 0.5
	chase_cam.fov = 78.0 if _outside else 70.0
	_sync_views()


func toggle_feed() -> void:
	feed_off = not feed_off
	if player.phase == "mech" and not embark.busy():
		cockpit.set_screens("off" if feed_off else "video")
		if not feed_off:
			_feed_static = 0.7
		if feed_off and sys_voice:
			sys_voice.say("sys_feed_off", 2.0)  # "eizou, teishi" (no line for coming back: the picture says it)
	hud.toast(("SENSOR FEED OFF  映像停止   [%s]" if feed_off else "SENSOR FEED ON   [%s]") % KeyBinds.short("feed"))
	_sync_views()
	if shots_dir != "":
		LogBatch.out("FEED %s at %.1f s" % ["off" if feed_off else "on", mission_t])


func _toggle_chase() -> void:
	if _outside or cinema:
		return
	chase = not chase
	if not chase:
		_chase_front = false
		_chase_side = false
		_chase_high = false
	_apply_view()


## The cockpit (its own 3D and its side and chin sensors) only renders while it's on screen. With
## the sensor feed off (or the screens booting / dark) the world view and the side and chin
## sensors stop rendering too: nothing would show them.
func _sync_views() -> void:
	var in_cockpit := not (chase or _outside or cinema)
	var video: bool = cockpit.screens == "video"
	cockpit.side_feeds = in_cockpit and video
	get_viewport().disable_3d = not in_cockpit and cockpit.vr == null  # (VR: the headset's own room, with the sheet these views are shown on)
	if cockpit.vr != null:
		cockpit.vr.inside = in_cockpit
	world_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if (not in_cockpit or video) else SubViewport.UPDATE_DISABLED
	_views_synced = true
	if hud:
		hud.os_k = Weapons.TsfOs.hud_k  # (HUD BRIGHTNESS at the TSF OS)
		hud.modulate.a = (1.0 if video or not in_cockpit else 0.85) * hud.os_k


func _test_hooks() -> void:
	_glance_tick()
	Awards.test_tick(self)  # (--awards-test: the debrief forced up with awards, then home for the ceremony)
	if _sword_at >= 0.0 and mission_t >= _sword_at and sword != null:
		_sword_at = -1.0
		sword.draw()
	if _down_log:
		_log_downed()
	while not _keys.is_empty() and mission_t >= float(String(_keys[0]).get_slice("@", 1)):
		var k := String(_keys.pop_front()).get_slice("@", 0).to_upper()
		LogBatch.out("KEY %s at %.2f s" % [k, mission_t])
		var held := k.get_slice("*", 0).split("+")
		if HOLD_KEYS.has(held[0]):
			var dur := float(k.get_slice("*", 1)) if k.contains("*") else 0.25
			for h in held:
				_key_holds[h] = mission_t + dur
			continue
		if k == "G":
			embark.press()
		elif k == "N":
			toggle_feed()
		elif k == "CHASE":
			_toggle_chase()
		elif k == "FRONT" or k == "SIDE" or k == "BEHIND" or k == "COCKPIT":  # (captures: the chase camera from the front / side / behind, or the seat)
			if (k == "COCKPIT") == chase:
				_toggle_chase()
			_chase_front = k == "FRONT"
			_chase_side = k == "SIDE"
			_chase_high = false
		elif k == "HIGH":  # (F4's high chase view)
			if not chase:
				_toggle_chase()
			_chase_front = false
			_chase_side = false
			_chase_high = true
		elif k == "CENTRE":  # (the chase camera directly behind: F5's middle stop)
			_chase_sh = 0.0
		elif k == "SPACE":
			embark.skip()
	_wd_keys_tick()
	if not _dmgtest_done and mission_t > 2.0 and "--dmgtest" in OS.get_cmdline_user_args():
		# Front vs back armour: the same 40-point torso blow from ahead, then from behind (x3).
		_dmgtest_done = true
		var fwd := player.basis() * Vector3(0, 0, -1)
		var t0 := float(player.parts["torso"])
		player.take_damage("torso", 40.0, "TEST", fwd * 10.0)
		LogBatch.out("DMGTEST front: torso %.0f -> %.0f" % [t0, player.parts["torso"]])
		for k in 3:
			var b0 := [player.parts["torso"], player.parts["back"], player.parts["l_jump"], player.parts["r_jump"]]
			player.take_damage("torso", 40.0, "TEST", -fwd * 10.0)
			LogBatch.out("DMGTEST back #%d: torso %.0f->%.0f back %.0f->%.0f jumps %.0f/%.0f -> %.0f/%.0f" % [k + 1, b0[0], player.parts["torso"], b0[1], player.parts["back"], b0[2], b0[3], player.parts["l_jump"], player.parts["r_jump"]])
	for i in range(_breaks.size() - 1, -1, -1):
		var e: String = _breaks[i]
		var target := ""
		if e.contains(":"):
			target = e.get_slice(":", 1)
			e = e.get_slice(":", 0)
		var part := e.get_slice("@", 0)
		var at := float(e.get_slice("@", 1)) if e.contains("@") else 1.0
		if mission_t < at:
			continue
		_breaks.remove_at(i)
		if target == "":
			player.break_part(part)
		else:
			var wm := _wingman(int(target))
			if wm:
				wm.break_part(part)
	for i in range(_pins.size() - 1, -1, -1):
		var e: String = _pins[i]
		var at := float(e.get_slice("@", 1)) if e.contains("@") else 6.0
		if mission_t < at:
			continue
		var who := e.get_slice("@", 0)
		var t = player if who == "me" else _wingman(int(who))
		if t == null:
			_pins.remove_at(i)
			continue
		# Six of the nearest Tank-class leap on together, and the machine goes down under them.
		var got: int = swarm.test_latch(t, 6)
		LogBatch.out("PINTEST %s: %d latched on at %.1f s" % [who, got, mission_t])
		if got > 0:
			_pins.remove_at(i)
			t.pin()
	for i in range(_breach_tests.size() - 1, -1, -1):
		var e: String = _breach_tests[i]
		var wm := _wingman(int(e.get_slice("@", 0)))
		if wm == null:
			_breach_tests.remove_at(i)
			continue
		if not wm.downed:
			if mission_t >= (float(e.get_slice("@", 1)) if e.contains("@") else 6.0):
				wm.knock_down("TEST")
				wm._decide_t = -1.0  # (no self-destruct or ejecting: this one gets breached)
		elif wm.model._dn_t > 2.5 or mission_t > 30.0:
			_breach_tests.remove_at(i)
			wm._breach = 0.01  # (lying there now: they're in)
	if _aa_after_end == 1 and player.alive and _sortie_over():
		# (tests, --aa-die-after-end: the Developer's 0.6.7 report #4, a lethal landing just after the end:
		# the hull smashed, the pilot must live and no after-action may roll the wing's fates)
		_aa_after_end = 2
		player.invuln = false
		player.take_damage("torso", 99999.0, "IMPACT")
		player.kill("IMPACT")
		get_tree().create_timer(1.0).timeout.connect(func() -> void:
			var ok: bool = player.alive and after_action == null
			LogBatch.out("TEST aa after the end: pilot alive %s, after-action %s: AA AFTER END %s" % [player.alive, after_action != null, "PASS" if ok else "FAIL"]))
	if _aa_die != "" and story != null and player.alive:
		var stg := String(story.beat.get("stage", ""))
		if not _aa_stage_t.has(stg):
			_aa_stage_t[stg] = mission_t
		if stg == _aa_die and mission_t - float(_aa_stage_t[stg]) >= _aa_die_s:
			_aa_die = ""
			LogBatch.out("TEST aa: the test pilot dies %.0f s into stage %s (beat %s) at %.1f s" % [_aa_die_s, stg, story.beat.get("id", ""), mission_t])
			player.invuln = false
			player.no_death = false
			player.kill("OVERRUN")
	for i in range(_kias.size() - 1, -1, -1):
		var e: String = _kias[i]
		if mission_t < (float(e.get_slice("@", 1)) if e.contains("@") else 4.0):
			continue
		_kias.remove_at(i)
		var who := e.get_slice("@", 0)
		LogBatch.out("TEST kia: %s at %.1f s" % [who, mission_t])
		if who.begins_with("laser:"):  # (--kia=laser:me@t / laser:<slot>@t: a Laser-class beam's kill, LaserKill's, from far ahead and below)
			var lw := who.substr(6)
			if lw == "me":
				last_resort.lasered()
			elif _wingman(int(lw)):
				_wingman(int(lw)).lasered()
		elif who == "me":
			player.kill("TEST")
		elif who == "wall":
			_test_wall_run()  # (a real death by flying into a building: the KIA camera's test, report #1 2026-10-19)
		elif _wingman(int(who)):
			_kia_slots[int(who)] = true
			_wingman(int(who))._die("TEST")
	if _test_rtb > 0.0 and mission_t >= _test_rtb:
		_test_rtb = -1.0
		LogBatch.out("TEST sortie: returning to base at %.1f s" % mission_t)
		_return_to_base.call_deferred()
	for i in range(_downs.size() - 1, -1, -1):
		var e: String = _downs[i]
		var at := float(e.get_slice("@", 1)) if e.contains("@") else 6.0
		if mission_t < at:
			continue
		_downs.remove_at(i)
		var who := e.get_slice("@", 0)
		if who == "me":
			player.knock_down("TEST")
		elif _wingman(int(who)):
			_wingman(int(who)).knock_down("TEST")
	for i in range(_panics.size() - 1, -1, -1):
		var e: String = _panics[i]
		var at := float(e.get_slice("@", 1)) if e.contains("@") else -1.0
		var wm := _wingman(int(e.get_slice(":", 0)))
		if wm == null:
			_panics.remove_at(i)
			continue
		# By default: once that wingman is in the thick of it (or after 60 s regardless).
		var ready := mission_t >= at if at >= 0.0 else (wm._near_n >= 6 or mission_t > 60.0)
		if ready:
			_panics.remove_at(i)
			wm.start_panic(e.get_slice(":", 1).get_slice("@", 0), true)  # (forced: the test's choice, wherever it is)
	if _sd_hammer:
		_sd_hammer_tick()


func _sd_hammer_tick() -> void:
	_sd_hammer_t -= get_physics_process_delta_time()
	if _sd_hammer_t > 0.0:
		return
	_sd_hammer_t = 0.5
	if player.alive and player.sd_hold:
		player.take_damage("torso", 999.0, "OVERRUN")
		player.take_damage("legs", 999.0, "OVERRUN")
		player.crash(80.0, "CRASHED")
		player.kill("DESTROYER-CLASS")
		last_resort.lasered()
		_on_player_hit("torso", 999.0, "destroyer")
		LogBatch.out("SDHOLD me: alive %s torso %.2f legs %.2f/%.2f sd %.1f" % [player.alive, player.parts["torso"], player.parts["l_leg"], player.parts["r_leg"], last_resort.sd_t])
	for w in Game.wing:
		if w is Wingman and w.alive and w._sd_holding():
			w.take_damage("torso", 999.0, "OVERRUN")
			w.take_damage("torso", 999.0, "destroyer")
			w.take_damage("torso", 999.0, "bomb")
			w.lasered()
			LogBatch.out("SDHOLD %s: alive %s torso %.2f sd %.1f" % [w.callsign, w.alive, w.parts["torso"], w._sd_t])
