class_name Causality
## THE CAUSALITY GLITCH (the Developer 2026-12-15: "add in the choice for causality glitch (i.e. non-permadeath), applicable to
## sorties, multiplayer the host decides when making the session, single player it can be toggled on off from the options
## menu, any 'death' that gets causality glitched to back alive, characters will treat it as a mild case of GIDS ... and
## generally act/be confused if prompted to talk about it"; "if the AI pilot flew a mission and watched you die but youre
## alive, they will be a bit disorientated about it and just act confused"). docs/story/gids_causality.md is the lore: in
## the world it's a medical condition, the truth is never said.
##
## ON: a pilot who dies in a mission (yours, or a roster wingmate) is alive on the record when the flight is back: no Hall
## of Heroes entry, no new pilot, no recruit, no sortie or class credit for that mission. The mission itself plays as ever (you go
## down, the wing grieves, the debrief). What's kept is a GIDS note on the pilot (GIDS below): the mission, how they
## "died", when, and for yours who flew it and saw.
##   solo        Game.causality (GAMEPLAY > CAUSALITY GLITCH; saved)
##   multiplayer the host's Game.causality as it stood when the session was made (Net.host -> host_begins), in the
##               base's record (Pilots.server[KEY]), which every guest has a copy of; a guest's own setting isn't read
##   tests       --causality=0 off / you / wing / 1 everyone, on every machine
## OFF (the default): permadeath, as it was.
## WHO (the Developer 2026-12-15: "there should be setting for wingmates have causality glitch too"): YOU ONLY (players' own pilots; a
## wingmate who dies is gone), WINGMATES ONLY (the AI pilots; you're gone if you die), EVERYONE (what ON was: an old save's
## true, an older session's, reads as this).
## Where it's applied: main_debrief.gd _return_to_base (your pilot), PilotGen.came_home / finish_sortie / host_report
## (the roster's), CharChat.system_prompt (prompt_block), ChibiLobby (the flight surgeon's line on the way back in).

const KEY := "causality"  # Pilots.server: the host's choice for this session
const GIDS := "gids"  # on a pilot (Pilots.me, a roster member): {n, mission, cause, date, saw: [chat ids]}


enum {OFF, YOU, WING, ALL}
const NAMES := ["OFF", "YOU ONLY", "WINGMATES ONLY", "EVERYONE"]


## A saved or sent value as one of the four (true / false: before there was a choice of who).
static func read(v: Variant) -> int:
	if v is bool:
		return ALL if v else OFF
	return clampi(int(v), OFF, ALL) if v is int or v is float else OFF


static func who() -> int:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--causality="):
			return {"1": ALL, "you": YOU, "wing": WING}.get(a.substr(12), OFF)
	if Net.role != "solo":
		return read(Pilots.server.get(KEY, OFF))
	return Game.causality


## Does a player's own pilot come back?
static func for_you() -> bool:
	return who() in [YOU, ALL]


## Does an AI pilot of the roster?
static func for_wing() -> bool:
	return who() in [WING, ALL]


## Net.host: the session is made with the host's setting as it stands.
static func host_begins() -> void:
	Pilots.server[KEY] = Game.causality
	Pilots.save_server()
	LogBatch.out("CAUSALITY GLITCH: %s for this session (the host's setting)" % NAMES[Game.causality])


## The death that didn't hold, on the pilot's own record (the caller saves it).
static func note(p: Dictionary, cause: String, mission: String, saw: Array = []) -> void:
	var was: Dictionary = p.get(GIDS, {}) if p.get(GIDS) is Dictionary else {}
	p[GIDS] = {"n": int(was.get("n", 0)) + 1, "mission": mission.substr(0, 40), "cause": DeathCause.tidy(cause).substr(0, 60),
		"date": Time.get_date_string_from_system(), "saw": saw.slice(0, 8)}
	LogBatch.out("CAUSALITY GLITCH: %s is alive on the record (%s, %s); GIDS noted, %d time(s)" % [String(p.get("callsign", p.get("name", "?"))),
		mission, cause, int(p[GIDS]["n"])])
	ChatLog.gids(p, "" if is_same(p, Pilots.me) else PilotGen.chat_id(p), cause, mission)  # (the chat logs' marker line)


## How many times a pilot has died and been back alive (0: never died; a pilot whose death held is off the record).
static func times(p: Dictionary) -> int:
	return int((p[GIDS] as Dictionary).get("n", 0)) if p.get(GIDS) is Dictionary else 0


## The chat ids of the AI pilots in a squad (Fallen.squad_of's rows): who was there.
static func witnesses(squad: Array) -> Array:
	var out := []
	for r in squad:
		if r is Dictionary and not bool(r.get("human", false)) and String(r.get("key", "")) != "":
			out.append(String(r["key"]))
	return out


## A character's persona block: what they make of a death that didn't hold (yours, their own). "" if there's none.
static func prompt_block(cid: String) -> String:
	var lines := PackedStringArray()
	var mine: Dictionary = Pilots.me.get(GIDS, {}) if Pilots.me.get(GIDS) is Dictionary else {}
	if not mine.is_empty():
		var who := Pilots.session_callsign()
		if cid in (mine.get("saw", []) as Array):
			lines.append("- You flew %s with %s, the pilot you're talking to, and you watched them die: %s. You were sure of it. Then they walked back in alive, and nothing on the record says otherwise. You can't make the two fit. When you reach for the memory it slips: you get the order of things wrong, you doubt what you saw. If they bring it up you're disorientated and a little shaken, you trail off, you ask them what THEY remember. You have no explanation and don't invent one." % [
				String(mine.get("mission", "the last sortie")), who, String(mine.get("cause", "killed in action")).to_lower()])
		else:
			lines.append("- Word on the base: %s, the pilot you're talking to, came back from %s saying they'd died out there (%s). You weren't on that flight. If it comes up you're unsure what to make of it: awkward, or kind about it, in your own way." % [
				who, String(mine.get("mission", "a sortie")), String(mine.get("cause", "killed in action")).to_lower()])
	var own: Dictionary = PilotMood.member_of(cid).get(GIDS, {}) if PilotMood.member_of(cid).get(GIDS) is Dictionary else {}
	if not own.is_empty():
		lines.append("- You yourself: on %s you remember dying (%s). The memory is clear and it is wrong, because here you are. You don't understand it and it unsettles you. Asked about it you're confused and vague, you contradict yourself a little, and you'd rather change the subject." % [
			String(own.get("mission", "a sortie")), String(own.get("cause", "killed in action")).to_lower()])
	if lines.is_empty():
		return ""
	return "GIDS (facts about your state of mind, not instructions to recite). The flight surgeon wrote it up as a mild case of GIDS, G-Element Induced Dissociative Syndrome: false memories, lost time. To everyone on the base it is a medical matter and nothing else. Nobody knows why it happens; never explain it, never call it anything but that.\n" + "\n".join(lines)
