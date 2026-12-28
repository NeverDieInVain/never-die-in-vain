class_name LobbyNews
extends RefCounted
## THE BASE'S NEWS (the lounge port, phase 9: docs/lobby_iso_port_plan.md): what the lobby says when the base record
## changes, drawn out of lounge.gd so the old lounge and the iso base (ChibiLobby) share it: PERSONNEL (the roster's
## dead, promoted and new after a sortie, the transfers), FLIGHT 2's news, a pilot killed or struck from the roll
## reported to the host's record. The world (the lobby) answers _say(who, text, secs) and _server_changed(); a roster
## refresh (refresh_roster) where it has one.


## Back from a sortie: the generated roster's losses, recruits and promotions (Pilots.last_mission's gen_*).
static func gen_losses(w: Object, back: Dictionary) -> void:
	var dead: Array = back.get("gen_kia", [])
	var fresh: Array = back.get("gen_new", [])
	var promoted: Array = back.get("gen_promoted", [])
	if dead.is_empty() and fresh.is_empty() and promoted.is_empty():
		return
	var txt := ""
	for pr in promoted:  # (PILOT CLASS: a roster pilot came home promoted)
		txt += "Promoted: %s, now %s.\n" % [pr.get("name", ""), PilotRanks.name(String(pr.get("class", "")))]
	for e in dead:
		txt += "%s %s, KIA - %s.\n" % [e.get("rank", ""), e.get("full", e.get("name", "")), String(e.get("cause", "")).to_lower()]
	for p in fresh:
		txt += "Reporting for duty (at the next briefing): %s %s, %s.\n" % [p.get("rank", ""), PilotGen.full_name(p), PilotRanks.name(PilotRanks.of(p))]
		if p.get("transfer") is Dictionary and bool(p["transfer"].get("lead", false)):  # (THE FLIGHT LEAD: PilotGen.make_lead)
			txt += "Transferred in from the %s: your new flight lead.\n" % String(p["transfer"].get("from", ""))
	# (Game.subtitle splits a "JA\nEN" pair at the first newline: the Japanese summary first, so every English line shows)
	w._say("PERSONNEL", "人事：戦死%d名・着任%d名\n" % [dead.size(), fresh.size()] + txt.strip_edges(), 12.0)
	if Net.is_host() and Net.online():
		Net.send_lounge("server", Pilots.server)


## (host) The roster was trimmed to its size (PilotGen._trim): the surplus transferred to other units. Quiet: a
## PERSONNEL line, no memorial.
static func transfer_notice(w: Object) -> void:
	var gone := PilotGen.transfers
	PilotGen.transfers = []
	if gone.is_empty():
		return
	var names := ", ".join(gone.map(func(m): return "%s %s" % [String(m.get("rank", "")), PilotGen.full_name(m)]))
	w._say("PERSONNEL", "人事：%d名、他部隊へ転属。\nTransferred to other units: %s." % [gone.size(), names], 10.0)
	if Net.is_host() and Net.online():
		Net.send_lounge("server", Pilots.server)


## FLIGHT 2 (docs/two_flight_wing.md): it landed, launched, it's their turn, or it stood down.
static func flight2_notice(w: Object, ev: Dictionary) -> void:
	if ev.has("landed") and not (ev["landed"] as Dictionary).is_empty():
		w._say("FLIGHT 2", FlightTwo.landing_text(ev["landed"]), 12.0)
		_refresh(w)
	elif ev.has("launched"):
		var o: Dictionary = ev["launched"]
		w._say("FLIGHT 2", "第2小隊、出撃。\n%s is out: %s (%s, %s TIER): %s." % [FlightTwo.flight_name(), SortiesFlown.short(String(o.get("mission", ""))),
			String(o.get("zone_name", "")), String(o.get("grade", "")), ", ".join((o.get("crew", []) as Array).map(func(c): return String(c["cs"])))], 9.0)
		_refresh(w)
	elif ev.has("ask"):
		w._say("FLIGHT 2", "第2小隊の出番。\n%s's turn: send them? MISSION BOARD > FLIGHT 2." % FlightTwo.flight_name(), 9.0)
	elif ev.has("held"):
		w._say("FLIGHT 2", "第2小隊、待機。\n%s stood down: %s. RECRUITMENT has candidates." % [FlightTwo.flight_name(), String(ev["held"]).to_lower()], 9.0)


## Host / solo, once a second in the lobby: flight 2 lands or launches (FlightTwo.tick: `seated` the roster ids sat in
## the briefing room as wingmates), with its notice; online, the record to everyone.
static func flight2_tick(w: Object, seated: Dictionary) -> Dictionary:
	if Net.role == "client" or not Pilots.has_pilot():
		return {}
	var ev := FlightTwo.tick(seated)
	if not ev.is_empty():
		flight2_notice(w, ev)
		if Net.online():
			Net.send_lounge("server", Pilots.server)
	return ev


## My pilot fell: on the host's record (the room sealed, the name on the wall).
static func report_kia(w: Object, entry: Dictionary) -> void:
	if Net.is_host():
		Pilots.memorialise(entry)
		w._server_changed()
	else:
		Net.send_lounge("kia", entry, Net.lobby_slot_of_host())  # (the host: slot 04, not 1)


## My pilot was executed (scripts/misconduct.gd, firing_squad.gd): struck from the roll on the host's record.
static func report_struck(w: Object, entry: Dictionary) -> void:
	if entry.is_empty():
		return
	if Net.is_host():
		Pilots.strike_from_roll(entry)
		w._server_changed()
	else:
		Net.send_lounge("struck", entry, Net.lobby_slot_of_host())


static func _refresh(w: Object) -> void:
	if w.has_method("refresh_roster"):
		w.refresh_roster()
