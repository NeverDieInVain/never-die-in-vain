class_name BoardWingTabs
extends RefCounted
## The MISSION BOARD's two wing tabs (docs/two_flight_wing.md): RECRUITMENT (the wing's strength, command's
## assignments, the candidates: RECRUIT / VOICE SAMPLE; THE CAPTAIN'S WINGMATES: Kagari, Tsukikage and Hayabusa,
## RECRUIT / BACK TO THE BASE) and FLIGHT 2 (the other flight: its pilots, its turn,
## its sortie in progress with a live status and radio log, its debriefs, and the host's schedule settings).
## Content only: the lounge's board (lounge.gd _open_board) builds the frame and the tab row and hands this a
## container. Everyone reads; the host acts (a guest leading the primed sortie may ask the host to recruit).

const TABS := ["recruit", "flight2"]
const NAMES := {"recruit": "RECRUITMENT  /  補充", "flight2": "FLIGHT 2  /  第2小隊"}
const AMBER := Color(1, 0.7, 0.3)
const CYAN := Color(0.55, 0.85, 1.0)
const DIM := Color(0.6, 0.65, 0.7)
const GOOD := Color(0.6, 1.0, 0.7)
const RED := Color(1.0, 0.45, 0.35)
const COLS := {"cyan": Color(0.6, 0.9, 1.0), "amber": Color(1.0, 0.75, 0.4), "red": Color(1.0, 0.5, 0.42)}
const W := 1000.0

static var _voice: AudioStreamPlayer
static var note := ""  # a one-off line (a refused recruit)


static func build(L, box: VBoxContainer, tab: String) -> void:
	var c := VBoxContainer.new()
	c.name = "wing_tab_" + tab
	c.custom_minimum_size = Vector2(W, 0)
	c.add_theme_constant_override("separation", 6)
	box.add_child(c)
	if PilotGen.roster().is_empty() and Net.role != "client":
		PilotGen.ensure()
	if tab == "recruit":
		if Net.role != "client" and Recruitment.refresh():
			Pilots.save_server()
			if Net.online():
				Net.send_lounge("server", Pilots.server)
		_recruit(L, c)
	else:
		_flight2(L, c)
	if note != "":
		c.add_child(_lbl(L, note, 13, RED))
		note = ""


static func _lbl(L, t: String, size: int, col: Color, wrap := false) -> Label:
	var l: Label = L._label(t, size, col)
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size = Vector2(W - 120.0, 0)
	return l


static func _face(L, m: Dictionary, px := 64) -> TextureRect:
	var tr := TextureRect.new()
	tr.texture = L._wing_face(m)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.custom_minimum_size = Vector2(px, px)
	return tr


static func _pers(m: Dictionary) -> String:
	return String(PilotGen.pool()["personalities"].get(String(m.get("pers", "")), {}).get("label", "")).to_upper()


static func _origin(m: Dictionary) -> String:
	return String(Recruitment.cfg().get("recruitment", {}).get("origins", {}).get(String(m.get("origin", "jp")), "abroad")).to_upper()


static func _strength_line() -> String:
	return "THE WING: %d OF %d AI PILOTS   FLIGHT 1: %d / %d  +  YOU   FLIGHT 2 (%s): %d / %d   VACANCIES: %d" % [Recruitment.strength(), Recruitment.max_ai(),
		FlightTwo.members(1).size(), int(Recruitment.cfg().get("wing", {}).get("flight1_ai", 3)), FlightTwo.callsign(), FlightTwo.members(2).size(),
		int(Recruitment.cfg().get("wing", {}).get("flight2", 4)), Recruitment.vacancies()]


# --- RECRUITMENT ---

static func _recruit(L, c: VBoxContainer) -> void:
	c.add_child(_lbl(L, "RECRUITMENT  /  補充", 20, AMBER))
	c.add_child(_lbl(L, _strength_line(), 14, CYAN))
	c.add_child(_lbl(L, "Captain Kurenai's wing: two flights of four, you the fourth of flight 1. Command keeps at least %d generated pilots on the roster and assigns a flight lead when nobody is fit to lead; every other vacancy is yours to fill from the candidates below. The list changes after every sortie: the ones you pass over are posted to other units." % PilotGen.target_size(), 12, DIM, true))
	var asg := Recruitment.assigned()
	if not asg.is_empty():
		c.add_child(_lbl(L, "ASSIGNED BY COMMAND", 14, AMBER))
		for m in asg:
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 10)
			c.add_child(row)
			row.add_child(_face(L, m, 56))
			var v := VBoxContainer.new()
			row.add_child(v)
			var lead: bool = String(m.get("assigned", "")) == "lead"
			v.add_child(_lbl(L, "%s   %s   %s %s   %s" % [PilotGen.shown_callsign(m), PilotGen.full_name(m), String(m.get("rank", "")), PilotRanks.name(PilotRanks.of(m)),
				"ASSIGNED BY COMMAND: FLIGHT LEAD" if lead else "ASSIGNED BY COMMAND"], 14, Color(1.0, 0.85, 0.5)))
			var tr = m.get("transfer")
			v.add_child(_lbl(L, String(tr.get("line", "")) if tr is Dictionary else "A replacement: the wing fell below its floor.", 12, DIM, true))
	c.add_child(_lbl(L, "CANDIDATES", 14, AMBER))
	var cands := Recruitment.candidates()
	var vac := Recruitment.vacancies()
	if cands.is_empty():
		c.add_child(_lbl(L, "No candidates listed: the wing is at full strength." if vac <= 0 else "No candidates yet: the list is drawn when the host opens this board.", 13, DIM))
	var who_why := ""
	if Net.role == "client" and not (L.primed and L._is_leader()):
		who_why = "THE HOST RECRUITS"
	for p in cands:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		c.add_child(row)
		row.add_child(_face(L, p, 72))
		var v := VBoxContainer.new()
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(v)
		var tr = p.get("transfer")
		v.add_child(_lbl(L, "%s   %s%s" % [String(p["callsign"]), PilotGen.full_name(p), "   (TRANSFER)" if tr is Dictionary else ""], 16, Color(0.9, 0.95, 1.0)))
		v.add_child(_lbl(L, "%s   %s   %s   AGE %d   FROM %s%s" % [String(p.get("rank", "")), PilotRanks.name(PilotRanks.of(p)), _pers(p), int(p.get("age", 19)), _origin(p),
			("   %d SORTIES  %d KILLS" % [int(p.get("sorties", 0)), int(p.get("kills", 0))]) if int(p.get("sorties", 0)) > 0 else ""], 13, CYAN))
		v.add_child(_lbl(L, String(p.get("record", "")), 12, Color(0.8, 0.82, 0.75), true))
		v.add_child(_lbl(L, String(PilotGen.pool()["personalities"].get(String(p.get("pers", "")), {}).get("bio", "")), 11, DIM, true))
		var bx := VBoxContainer.new()
		row.add_child(bx)
		var rb: Button = L._small_button("RECRUIT", _do_recruit.bind(L, String(p["id"])))
		rb.name = "recruit_%s" % String(p["id"])
		var why := "NO VACANCY" if vac <= 0 else who_why
		if why != "":
			rb.disabled = true
			rb.text = "RECRUIT  (%s)" % why
		bx.add_child(rb)
		var vb: Button = L._small_button("VOICE SAMPLE", _sample.bind(L, String(p.get("voice", ""))))
		vb.disabled = not PilotGen.voice_ready(String(p.get("voice", "")))
		bx.add_child(vb)
	_captains(L, c, vac, who_why)
	c.add_child(_lbl(L, "THE ROSTER", 14, AMBER))
	for f in [1, 2]:
		var names := FlightTwo.members(f).map(func(m): return "%s%s" % [PilotGen.shown_callsign(m), " (NEW)" if bool(m.get("new", false)) else ""])
		c.add_child(_lbl(L, "%s:  %s" % ["FLIGHT 1 (YOURS)" if f == 1 else "FLIGHT 2 (%s)" % FlightTwo.callsign(), ", ".join(names) if not names.is_empty() else "-"], 13, Color(0.75, 0.85, 0.95), true))


static func _do_recruit(L, id: String) -> void:
	if Net.role == "client":
		Net.send_lounge("recruit", {"id": id}, Net.slot_of_peer(1))
		note = "Asked the host to recruit them."
	else:
		var why := Recruitment.recruit(id)
		if why != "":
			note = why
		else:
			if Net.online():
				Net.send_lounge("server", Pilots.server)
			if L.roster_npcs != null:
				L.roster_npcs.refresh()
	L._open_board()


## THE CAPTAIN'S WINGMATES (the Developer 2026-12-21: Kagari, Tsukikage and Hayabusa recruitable into the sorties; PilotGen.ZERO_RECRUIT):
## the living ones in their own group. At the base: RECRUIT (takes a vacancy, as a candidate's) and VOICE SAMPLE. Recruited: her
## flight and, for the host, BACK TO THE BASE. The dead aren't listed.
static func _captains(L, c: VBoxContainer, vac: int, who_why: String) -> void:
	var zs: Array = Recruitment.zero_at_base() + PilotGen.living().filter(func(m): return PilotGen.zero_flies(m))
	if zs.is_empty():
		return
	zs.sort_custom(func(a, b): return int(PilotGen.ZERO[String(a["zero"])]["slot"]) < int(PilotGen.ZERO[String(b["zero"])]["slot"]))
	c.add_child(_lbl(L, "THE CAPTAIN'S WINGMATES", 14, AMBER))
	c.add_child(_lbl(L, "Captain Kurenai's own. Recruited, each flies only her own slot and takes a vacancy. They can be lost like anyone else.", 12, DIM, true))
	var out := PilotGen.out_ids()
	var host := Net.role != "client"
	for m in zs:
		var zid := String(m["zero"])
		var id := String(m["id"])
		var flies := PilotGen.zero_flies(m)
		var row := HBoxContainer.new()
		row.name = "zero_row_" + zid
		row.add_theme_constant_override("separation", 12)
		c.add_child(row)
		row.add_child(_face(L, m, 72))
		var v := VBoxContainer.new()
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(v)
		v.add_child(_lbl(L, "%s   %s   %s   %s" % [String(m["callsign"]), String(m.get("rank", "")), PilotRanks.name(PilotRanks.of(m)), _pers(m)], 16, Color(0.9, 0.95, 1.0)))
		var where := "AT THE BASE"
		if flies:
			where = "IN FLIGHT 1 (YOURS)" if FlightTwo.flight_of(m) == 1 else "IN FLIGHT 2 (%s)" % FlightTwo.callsign()
			if out.has(id):
				where += "   OUT WITH %s" % String(out[id])
		v.add_child(_lbl(L, "FLIES %02d ONLY   %s%s" % [int(PilotGen.ZERO[zid]["slot"]), where,
			("   %d SORTIES  %d KILLS" % [int(m.get("sorties", 0)), int(m.get("kills", 0))]) if int(m.get("sorties", 0)) > 0 else ""], 13, GOOD if flies else CYAN))
		var bx := VBoxContainer.new()
		row.add_child(bx)
		if not flies:
			var rb: Button = L._small_button("RECRUIT", _do_recruit.bind(L, id))
			rb.name = "recruit_zero_" + zid
			var why := "NO VACANCY" if vac <= 0 else who_why
			if why != "":
				rb.disabled = true
				rb.text = "RECRUIT  (%s)" % why
			bx.add_child(rb)
		elif host:
			var bb: Button = L._small_button("BACK TO THE BASE", _do_release.bind(L, id))
			bb.name = "release_zero_" + zid
			if out.has(id):
				bb.disabled = true
				bb.text = "BACK TO THE BASE  (OUT)"
			bx.add_child(bb)
		var vb: Button = L._small_button("VOICE SAMPLE", _sample_zero.bind(L, zid))
		vb.disabled = _zero_take(zid) == ""
		bx.add_child(vb)


## The host: BACK TO THE BASE (Recruitment.release), the record sent to everyone.
static func _do_release(L, id: String) -> void:
	var why := Recruitment.release(id)
	if why != "":
		note = why
	else:
		if Net.online():
			Net.send_lounge("server", Pilots.server)
		if L.roster_npcs != null:
			L.roster_npcs.refresh()
	L._open_board()


## A Zero wing pilot's VOICE SAMPLE: one of her own recorded radio takes (her slot's voice: data/radio_lines.json "01"-"03").
const ZERO_SAMPLE := {"kagari": "a1", "tsukikage": "a4", "hayabusa": "a5"}


static func _zero_take(zid: String) -> String:
	for ext in ["wav", "ogg", "mp3"]:
		var p := "res://audio/radio/%s.%s" % [String(ZERO_SAMPLE.get(zid, "")), ext]
		if ResourceLoader.exists(p):
			return p
	return ""


static func _sample_zero(L, zid: String) -> void:
	var p := _zero_take(zid)
	if p == "":
		return
	var pl := _player(L)
	pl.stream = load(p)
	pl.play()
	LogBatch.out("RECRUIT voice sample %s %s" % [zid, p])


static func _player(L) -> AudioStreamPlayer:
	if _voice == null or not is_instance_valid(_voice):
		_voice = AudioStreamPlayer.new()
		_voice.name = "RecruitVoice"
		_voice.bus = Game.voice_bus()  # (VOICE ACTING: muted with the setting)
		L.add_child(_voice)
	return _voice


## One bark in the candidate's own voice (their bank loads on the click: never before).
static func _sample(L, voice: String) -> void:
	if voice == "" or not PilotGen.voice_ready(voice):
		return
	var clip := ""
	for pre in ["line_intro_lead.", "line_ack.", "line_proceed.", "line_humour.", "line_kill."]:
		var cl := PilotVoice.clips_with(voice, pre)
		if not cl.is_empty():
			cl.sort()
			clip = String(cl[0])
			break
	if clip == "":
		return
	var pl := _player(L)
	pl.stream = PilotVoice.join([["_glue", "sq_1", 0.0], [voice, clip, 0.0], ["_glue", "sq_2", 0.0]])
	pl.play()
	LogBatch.out("RECRUIT voice sample %s %s" % [voice, clip])


# --- FLIGHT 2 ---

static func _flight2(L, c: VBoxContainer) -> void:
	var st := FlightTwo.state()
	c.add_child(_lbl(L, "FLIGHT 2: %s  /  第2小隊" % FlightTwo.flight_name(), 20, AMBER))
	c.add_child(_lbl(L, "The other flight of Captain Kurenai's wing. It flies its own sorties when it's its turn: after yours, never on top of each other.", 12, DIM, true))
	var crew := FlightTwo.by_seniority(FlightTwo.members(2))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	c.add_child(row)
	var away := PilotGen.out_ids()
	for i in crew.size():
		var m: Dictionary = crew[i]
		var v := VBoxContainer.new()
		row.add_child(v)
		v.add_child(_face(L, m, 64))
		v.add_child(_lbl(L, "%s%s" % [PilotGen.shown_callsign(m) if not m.has("zero") else String(Romance.NAMES.get(String(m["zero"]), m["callsign"])).to_upper(), "  LEAD" if i == 0 else ""], 13, Color(0.9, 0.95, 1.0)))
		var tag := "%s %s" % [String(m.get("rank", "")), PilotRanks.name(PilotRanks.of(m))]
		if FlightTwo.out_crew().has(String(m["id"])):
			tag += "  AIRBORNE"
		elif away.has(String(m["id"])):
			tag += "  OUT"
		elif bool(m.get("new", false)):
			tag += "  NEW"
		v.add_child(_lbl(L, tag, 11, CYAN))
	if crew.is_empty():
		row.add_child(_lbl(L, "Nobody: RECRUITMENT has candidates.", 13, RED))
	var o: Dictionary = st.get("out", {})
	var live := VBoxContainer.new()
	live.name = "f2_live"
	c.add_child(live)
	_live(L, live)
	var host := Net.role != "client"
	if host and not FlightTwo.is_out():
		var br := HBoxContainer.new()
		c.add_child(br)
		if bool(st.get("ask", false)):
			var sb: Button = L._button("SEND THEM", func():
				_send(L)
				L._open_board())
			sb.name = "f2_send"
			br.add_child(sb)
			br.add_child(L._button("NOT THIS TIME", func():
				FlightTwo.skip_turn()
				_sync()
				L._open_board()))
		elif FlightTwo.turn_due_at() != INF:
			var sn: Button = L._small_button("SEND THEM NOW", func():
				_send(L)
				L._open_board())
			sn.name = "f2_send"
			br.add_child(sn)
	var hist: Array = st.get("hist", []) if st.get("hist") is Array else []
	c.add_child(_lbl(L, "DEBRIEFS", 14, AMBER))
	if hist.is_empty():
		c.add_child(_lbl(L, "%s hasn't flown a sortie of its own yet." % FlightTwo.flight_name(), 12, DIM))
	for d in hist.slice(0, 5):
		var col: Color = MissionStatus.COLOURS.get(String(d.get("grade_id", "")), Color.WHITE)
		var dl: Array = d.get("dead", [])
		c.add_child(_lbl(L, "#%d  %s  [%s]  %s   %s   %s" % [int(d.get("n", 0)), SortiesFlown.short(String(d.get("mission", ""))), String(d.get("grade", "")), String(d.get("zone_name", "")),
			String(d.get("outcome", "")), String(d.get("date", ""))], 13, col))
		var ev: Array = d.get("events", [])
		c.add_child(_lbl(L, "    %s%s%s" % [("LOST: " + ", ".join(dl)) if not dl.is_empty() else "everyone came home", ("   %d KILLS" % int(d.get("kills", 0))),
			("   " + "; ".join(ev)) if not ev.is_empty() else ""], 11, DIM, true))
	# the schedule (the host's setting: the base is the host's)
	c.add_child(_lbl(L, "SCHEDULE", 14, AMBER))
	var sr := HBoxContainer.new()
	c.add_child(sr)
	sr.add_child(_lbl(L, "FLIGHT 2 SORTIES   ", 13, CYAN))
	for f in FlightTwo.FREQS:
		var b: Button = L._small_button(("> " if FlightTwo.freq() == f else "") + String(FlightTwo.FREQ_NAMES[f]), func():
			FlightTwo.set_freq(f)
			L._open_board())
		b.name = "f2_freq_" + f
		b.disabled = not host
		sr.add_child(b)
	sr.add_child(_lbl(L, "     ASK ME FIRST   ", 13, CYAN))
	var ab: Button = L._small_button("ON" if FlightTwo.ask_first() else "OFF", func():
		FlightTwo.set_ask(not FlightTwo.ask_first())
		L._open_board())
	ab.disabled = not host
	sr.add_child(ab)
	var sc := FlightTwo.sched()
	c.add_child(_lbl(L, ("OFF: flight 2 stays at base." if sc.is_empty() else "Their turn comes after every %s; due %d min after you're back, at least %d min after their last landing; out %d-%d min." % [
		"sortie of yours" if int(sc.get("every", 1)) == 1 else "%d sorties of yours" % int(sc.get("every", 1)), int(sc.get("delay_min", 0)), int(sc.get("gap_min", 0)),
		int((sc.get("fly_min", [0, 0]) as Array)[0]), int((sc.get("fly_min", [0, 0]) as Array)[1])]) + ("" if host else "  (the host's setting)"), 11, DIM, true))
	# live: the status and the log follow the clock (and the board rebuilds when it launches or lands)
	var tm := Timer.new()
	tm.wait_time = 1.0
	tm.autostart = true
	var was_out := String(o.get("sid", ""))
	tm.timeout.connect(func():
		var now_sid := String(FlightTwo.state().get("out", {}).get("sid", ""))
		if now_sid != was_out:
			L._open_board()
		elif is_instance_valid(live):
			_live(L, live))
	c.add_child(tm)


## The live part: the turn or the sortie out (mission, map, grade, crew, times, status, the log so far).
static func _live(L, live: VBoxContainer) -> void:
	for ch in live.get_children():
		live.remove_child(ch)  # (out of the tree now: the new status label keeps its name)
		ch.queue_free()
	var st := FlightTwo.state()
	var o: Dictionary = st.get("out", {})
	if o.is_empty():
		var held := String(st.get("held", ""))
		live.add_child(_lbl(L, "STATUS: AT BASE.   " + FlightTwo.turn_text(), 15, RED if held != "" else GOOD))
		if held != "":
			live.add_child(_lbl(L, "Stood down until the flight is back to strength: RECRUITMENT has candidates.", 12, RED))
		return
	var el := int((FlightTwo.now() - float(o.get("t0", 0.0))) / 60.0)
	var eta := maxi(0, int(ceil((float(o.get("eta", 0.0)) - FlightTwo.now()) / 60.0)))
	live.add_child(_lbl(L, "ON SORTIE:  %s   [%s TIER]   MAP: %s" % [String(o.get("mission", "")), String(o.get("grade", "")), String(o.get("zone_name", ""))], 16, Color(1, 0.8, 0.4)))
	live.add_child(_lbl(L, "FLYING: %s" % ", ".join((o.get("crew", []) as Array).map(func(cr): return "%s-%d %s" % [FlightTwo.fl(), int(cr["slot"]), String(cr["cs"])])), 13, CYAN))
	live.add_child(_lbl(L, "LAUNCHED %d MIN AGO   ETA %s" % [el, ("%d MIN" % eta) if eta > 0 else "NOW"], 13, CYAN))
	var stl: Label = _lbl(L, "STATUS:  " + FlightTwo.status(o), 18, RED if FlightTwo.status(o) == "NO CONTACT" else GOOD)
	stl.name = "f2_status"
	live.add_child(stl)
	var bar := ProgressBar.new()
	bar.min_value = 0.0
	bar.max_value = 1.0
	bar.value = FlightTwo.progress(o)
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(W - 120.0, 8)
	live.add_child(bar)
	live.add_child(_lbl(L, "RADIO LOG", 13, AMBER))
	var lg := FlightTwo.log_now(o)
	for e in lg.slice(maxi(0, lg.size() - 10)):
		live.add_child(_lbl(L, "  " + String(e[1]), 12, COLS.get(String(e[2]), Color.WHITE), true))


static func _sync() -> void:
	if Net.online() and Net.role != "client":
		Net.send_lounge("server", Pilots.server)


## The lounge's word on a launch / hold (from the board's buttons or the schedule).
## SEND THEM: the iso base musters them first (ChibiLobby.send_flight2: IsoMuster); elsewhere straight off.
static func _send(L: Object) -> void:
	if L.has_method("send_flight2"):
		L.send_flight2()
	else:
		_notice(L, FlightTwo.launch(L.seated_ids()))


static func _notice(L, ev: Dictionary) -> void:
	_sync()
	if L != null and L.has_method("_flight2_notice"):
		L._flight2_notice(ev)
