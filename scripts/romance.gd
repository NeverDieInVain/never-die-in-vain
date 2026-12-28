class_name Romance
extends RefCounted
## Dating v1: asking out Zero wing's pilots (Kagari, Tsukikage, Hayabusa) and, since 2026-10-19, the
## GENERATED pilots (chat id "gen:<id>", any gender either way: scripts/romance_gen.gd decides their
## answers, which aren't always yes, and writes their lines) from the VN chat window
## (scripts/char_chat.gd). Lines: data/romance.json (Zero wing), data/romance_gen.json (generated).
## Memory notes: scripts/char_memory.gd. "Her" below is Zero wing's; a generated pilot's pronouns
## follow their body (RomanceGen.pron). The chat prompt's DATING block (prompt_block) tells every
## datable character where you stand, so free chat never contradicts the game's state.
##
## The flow:
##   * ASK ("Ask her out" in her chat): she says she'll think about it -> stage "pending".
##   * Fly a SORTIE with her in the wing and BOTH come back (main.gd _return_to_base ->
##     after_sortie) -> stage "answer_due". Any sortie class counts, a withdrawal too, and so does a
##     Zero wing story mission (Story Mission 2: _story_rows); she counts as home if she's alive at
##     the end, ejected and walked out included (PilotGen.came_home).
##   * Back in the lounge she comes over and answers (LoungeRomance scene; always yes in v1)
##     -> stage "dating" (romance stage 1).
##   * She's KIA: it ends, she's gone (me["romance_past"], her hall entry notes it).
##     The player's pilot is KIA: the romance was theirs and dies with them (it lives in the
##     pilot's save, Pilots.me["romance"]); the new pilot starts fresh.
##
## One at a time, both ways: a pilot has ONE pending or active romance (me["romance"]); each of
## the three considers ONE request at a time across the whole lobby. The second rule is the
## host's (it arbitrates): Pilots.server["romance"]["claims"]: her id -> {pilot, callsign, state,
## since}; clients ask the host ("romance_ask" / "romance_reply" lounge messages) and get the
## claims with the rest of the server record. Solo, you are the host.
##
## Save fields (per pilot, user://pilot.json):
##   me["romance"] = {"with": id, "stage": "pending"|"answer_due"|"dating", "asked": date,
##     "since": date (dating), "sorties_together": n (since asking), "answered_after": mission}
##   me["romance_past"] = [{"with", "stage", "ended": "kia", "date", "mission"}]
## Server (host, user://server.json): server["romance"] = {"claims": {...}}
## Alive or not is Zero wing's own record (Pilots.zero_alive / zero_fallen / the zero_kia signal,
## scripts/pilot_gen.gd); who flew which slot is PilotGen.flying(slot).
##
## Stage 2+ (docs/romance_stage2.md, the Developer 2026-10-21): once dating, me["romance"]["level"] climbs
## 1 DATING -> 2 CLOSE -> 3 PROMISED. The claim's state and stage stay "dating" throughout (moods, the
## hall, the host only need "together or not"); the level is the pilot's own. Gates (data/romance.json
## "levels"): sorties together since the yes (both home), dates (step 2: me["romance"]["dates"]) and,
## for PROMISED, one crisis come through together at CLOSE (after_sortie: you covered her, or someone
## else in the wing died). CLOSE: she brings it up herself (level_due -> she comes over in the lounge:
## LoungeRomance). PROMISED: you ask (promise()). Either can be "not yet": she's grieving, or (a
## generated pilot) the roll says wait (tried again after the next sortie together).
## BREAK-UPS (break_up): you end it ("We need to talk", or typed: detect_breakup): her reaction is
## rolled from her temper, her claim goes (the host pushes HEARTBREAK on her mood), you wait
## "you_wait" sorties before asking anyone, and "ask_again" before asking her again (ask_block:
## you_cooldown / ex_cooldown). She stays in the wing: stage_key "ex".

const CANDIDATES := {"kagari": 1, "tsukikage": 2, "hayabusa": 3}  # her id (Pilots.ZERO_WING) -> her slot (PilotGen.ZERO)
const NAMES := {"kagari": "Kagari", "tsukikage": "Tsukikage", "hayabusa": "Hayabusa"}
const STAGE_NUM := {"pending": 0, "answer_due": 0, "dating": 1}  # (dating's own levels: LEVELS)
const LEVELS := {1: "dating", 2: "close", 3: "promised"}
const DATA := "res://data/romance.json"

static var _data := {}
static var _reply_cb := Callable()  # a client waiting on the host's answer to "romance_ask"


static func data() -> Dictionary:
	if _data.is_empty():
		var d = Mods.read_json(DATA)
		_data = d if d is Dictionary else {}
	return _data


## Zero wing's three, or a generated pilot ("gen:<id>", alive or not: alive() says which).
static func can_date(cid: String) -> bool:
	return CANDIDATES.has(cid) or RomanceGen.is_gen(cid)


## May my pilot ask this one out at all? data/romance.json "pairings" (the one place the rule lives):
## [my body, theirs] must be listed; an unknown body on either side counts as allowed.
static func pairing_ok(cid: String) -> bool:
	if CustomPilots.no_dating(cid):
		return false  # (a player's own character who could be anyone: comrades only)
	var mine_b := String((Pilots.me.get("look", {}) as Dictionary).get("body", "")) if Pilots.has_pilot() else ""
	var p := RomanceGen.pron(cid)
	var theirs := "female" if p["they"] == "she" else ("male" if p["they"] == "he" else "")
	if mine_b == "" or theirs == "":
		return true
	for pr in (data().get("pairings", {}) as Dictionary).get("allowed", [["male", "female"], ["female", "male"], ["female", "female"]]):
		if pr is Array and pr.size() == 2 and String(pr[0]) == mine_b and String(pr[1]) == theirs:
			return true
	return false


## Her name as the UI says it: "Kagari", "Pepe" (a fallen generated pilot's from the wall).
static func name_of(cid: String) -> String:
	if NAMES.has(cid):
		return String(NAMES[cid])
	var m := RomanceGen.member(cid)
	if m.is_empty():
		m = RomanceGen.fallen_entry(cid)
	return String(m.get("callsign", cid.trim_prefix("gen:"))).capitalize()


## Lines for her: data/romance.json characters.<id>.<what> -> [[mood, text], ...] (a generated
## pilot: one canned variant from data/romance_gen.json, filled in: RomanceGen.canned).
static func lines(cid: String, what: String) -> Array:
	if RomanceGen.is_gen(cid):
		return RomanceGen.canned(cid, what)
	return (data().get("characters", {}).get(cid, {}) as Dictionary).get(what, []).map(func(l): return [String(l[0]), fill(String(l[1]))])


## {you} -> the player's callsign ("Blossom"), in Zero wing's authored lines.
static func fill(t: String) -> String:
	return t.replace("{you}", String(Pilots.session_callsign() if Pilots.has_pilot() else "pilot").capitalize())


## The greeting for where you stand with her (none: []): [mood, text].
static func greet(cid: String) -> Array:
	var st := stage_with(cid)
	if st == "" or not can_date(cid):
		return []
	var lk := "pending_greet"
	if st == "dating":
		var lv := level_of(cid)
		lk = "dating_greet" if lv <= 1 or lines(cid, level_name(lv) + "_greet").is_empty() else level_name(lv) + "_greet"
	var ls := lines(cid, lk)
	if ls.is_empty():
		return []
	return ls[0] if RomanceGen.is_gen(cid) else ls[randi() % ls.size()]  # (Zero wing: each line is a variant; generated: one variant's beats)


## The ask-out button's text: "Ask her out" / "Ask him out".
static func choice_ask(cid: String) -> String:
	if RomanceGen.is_gen(cid):
		return RomanceGen.fill(String(RomanceGen.data().get("choice_ask", "Ask {them} out")), cid)
	return String(data().get("choice_ask", "Ask her out"))


# --- my side (the pilot's save) ---

static func mine() -> Dictionary:
	return Pilots.me.get("romance", {}) if Pilots.has_pilot() else {}


## My stage with her: "" (nothing), "pending", "answer_due" or "dating". (On hold, "", while a player's own character
## stands in for her: CustomPilots.no_dating. What's saved stays, for when she's back.)
static func stage_with(cid: String) -> String:
	var r := mine()
	return String(r.get("stage", "")) if cid != "" and String(r.get("with", "")) == cid and not CustomPilots.no_dating(cid) else ""


static func _set_mine(cid: String, stage: String) -> void:
	if not Pilots.has_pilot():
		return
	var r: Dictionary = Pilots.me.get("romance", {})
	if String(r.get("with", "")) != cid:
		r = {"with": cid, "asked": Time.get_date_string_from_system(), "sorties_together": 0}
	r["stage"] = stage
	if stage == "dating" and not r.has("since"):
		r["since"] = Time.get_date_string_from_system()
		r["level"] = 1
		r["dating_at"] = int(r.get("sorties_together", 0))  # (the levels count sorties together since the yes)
	Pilots.me["romance"] = r
	Pilots.save_pilot()


# --- the lobby's side (the host's server record) ---

static func _rec() -> Dictionary:
	if not Pilots.server.has("romance") or not Pilots.server["romance"] is Dictionary:
		Pilots.server["romance"] = {"claims": {}}
	var r: Dictionary = Pilots.server["romance"]
	if not r.get("claims") is Dictionary:
		r["claims"] = {}
	return r


## Her current claim {pilot, callsign, state, since}, or {}. Claims by pilots on the Hall of
## Heroes (dead) don't count, whoever's machine hasn't caught up yet.
static func claim_of(cid: String) -> Dictionary:
	var c: Dictionary = _rec()["claims"].get(cid, {})
	if c.is_empty() or (RomanceGen.is_gen(cid) and not alive(cid)):  # (a dead generated pilot's claim: gone)
		return {}
	for h in Pilots.server.get("hall", []):
		if String(h.get("id", "")) == String(c.get("pilot", "")):
			return {}
	return c


## Is she alive? (Zero wing's record: a sortie KIA is for good. A generated pilot: on the living
## roster; no roster yet (a client before the host's record) counts as alive.)
static func zero_alive(cid: String) -> bool:
	return alive(cid)


static func alive(cid: String) -> bool:
	if RomanceGen.is_gen(cid):
		if PilotGen.roster().is_empty():
			return true
		return not RomanceGen.member(cid).is_empty()
	return Pilots.zero_alive(cid)


## Why I can't ask her right now: "" = I can. Codes: you_pending, you_dating (I have one),
## busy_pending, busy_dating (she's considering / seeing someone else), gone (KIA), already,
## cooldown (a generated pilot said no / not yet: fly more sorties together first, RomanceGen.cooldown_left),
## pairing (not a pairing the game offers: pairing_ok; no button, and a typed ask is just talk).
static func ask_block(cid: String) -> String:
	if not can_date(cid) or not Pilots.has_pilot():
		return "no"
	if not pairing_ok(cid) and stage_with(cid) == "":
		return "pairing"
	if not alive(cid):
		return "gone"
	var r := mine()
	if not r.is_empty():
		if String(r["with"]) == cid:
			return "already"
		return "you_dating" if String(r.get("stage", "")) == "dating" else "you_pending"
	var c := claim_of(cid)
	if not c.is_empty() and String(c.get("pilot", "")) != String(Pilots.me.get("id", "")):
		return "busy_dating" if String(c.get("state", "")) == "dating" else "busy_pending"
	if breakup_wait("") > 0:
		return "you_cooldown"  # (you ended one: a sortie or so before you ask anyone)
	if breakup_wait(cid) > 0:
		return "ex_cooldown"  # (you ended it with her: not so soon)
	if PilotMood.ask_blocked(cid) != "":
		return "grieving"  # (data/pilot_moods.json "no_ask": not now; the button greyed, a typed ask deflected, no roll)
	if RomanceGen.is_gen(cid) and RomanceGen.cooldown_left(cid) > 0:
		return "cooldown"
	return ""


static var _outcome := ""  # a generated pilot's decided answer while the host's claim is asked for

## Ask her out. cb(code): "" = she'll think about it (stage pending); otherwise ask_block's code, or (a
## generated pilot: RomanceGen.roll_ask) "yes" (dating at once), "decline", "not_yet".
## Solo / host: decided here. Client: asks the host (the reply comes back through the lounge). The answer
## is rolled first, so only a yes or a "let me think" takes the host's claim; a busy reply records nothing.
static func ask(cid: String, cb: Callable) -> void:
	var why := ask_block(cid)
	if why != "":
		cb.call(why)
		return
	_outcome = RomanceGen.roll_ask(cid) if RomanceGen.is_gen(cid) else "consider"
	if _outcome in ["decline", "not_yet"]:
		_refused(cid, _outcome)
		cb.call(_outcome)
		return
	if Net.role == "client":
		_reply_cb = cb
		Net.send_lounge("romance_ask", {"with": cid, "pilot": String(Pilots.me.get("id", "")), "callsign": String(Pilots.me.get("callsign", ""))}, Net.lobby_slot_of_host())  # (the host: its lobby slot, not 1. docs/MP_AUDIT.md 16: sent to slot 1 it reached nobody, the ask hung and no claim was made)
		return
	var code := host_claim(cid, String(Pilots.me.get("id", "")), String(Pilots.me.get("callsign", "")))
	cb.call(_claimed(cid, code))


## The host gave me the claim ("") or not: the decided outcome takes effect. Returns the code for the UI.
static func _claimed(cid: String, code: String) -> String:
	if code != "":
		return code
	if _outcome == "yes":
		_yes_now(cid)
		return "yes"
	_asked(cid)
	return ""


static func _asked(cid: String) -> void:
	_set_mine(cid, "pending")
	if RomanceGen.is_gen(cid):
		RomanceGen.record_try(cid, "consider")
	if waits_at_home(cid):  # (she doesn't fly: not recruited, PilotGen.zero_flies)
		CharMemory.note(cid, "The pilot asked you out, properly. You said you'd think about it and answer when they're back from their next sortie, if they come home.")
	else:
		CharMemory.note(cid, "The pilot asked you out, properly. You said you'd think about it and answer after a sortie flown together, if you both come home.")
	CharMemory.set_romance(cid, "considering their request")
	print("ROMANCE ask %s: pending (pilot %s)" % [cid, Pilots.me.get("callsign", "?")])


## A generated pilot said yes on the spot (enough sorties together, a high score): dating now.
static func _yes_now(cid: String) -> void:
	_set_mine(cid, "dating")
	RomanceGen.record_try(cid, "yes")
	_send_state(cid, "dating")
	CharMemory.note(cid, "The pilot asked you out, properly, and you said yes on the spot. You're dating now.")
	CharMemory.set_romance(cid, "dating (stage 1, newly together since %s)" % Time.get_date_string_from_system())
	print("ROMANCE ask %s: yes on the spot -> dating (pilot %s)" % [cid, Pilots.me.get("callsign", "?")])


## A generated pilot said no, or not yet: nothing is claimed; a cooldown before asking again.
static func _refused(cid: String, outcome: String) -> void:
	RomanceGen.record_try(cid, outcome)
	var d := Time.get_date_string_from_system()
	if outcome == "decline":
		CharMemory.note(cid, "The pilot asked you out. You turned them down; that's where it stands, though you still fly together.")
		CharMemory.set_romance(cid, "you turned down their request to go out (%s)" % d)
	else:
		CharMemory.note(cid, "The pilot asked you out. You told them it's too soon: fly more sorties together first, then ask again.")
		CharMemory.set_romance(cid, "you told them it's too soon to go out; maybe after more sorties together (%s)" % d)
	print("ROMANCE ask %s: %s (pilot %s; ask again after %d more sorties together)" % [cid, outcome, Pilots.me.get("callsign", "?"), RomanceGen.cooldown_left(cid)])


## My state with her to the host's record (solo / host: written here).
static func _send_state(cid: String, state: String) -> void:
	if Net.role == "client":
		Net.send_lounge("romance_state", {"with": cid, "pilot": String(Pilots.me.get("id", "")), "state": state}, Net.lobby_slot_of_host())
	else:
		host_set_state(cid, String(Pilots.me.get("id", "")), state)


## Host: the lounge's "romance_reply" for a client (scripts/lounge.gd _on_msg).
static func on_reply(cid: String, code: String) -> void:
	code = _claimed(cid, code)
	if _reply_cb.is_valid():
		var cb := _reply_cb
		_reply_cb = Callable()
		cb.call(code)


## Host: one request at a time per pilot she considers. "" = claimed for this pilot.
static func host_claim(cid: String, pilot_id: String, callsign: String) -> String:
	if not can_date(cid) or not alive(cid):
		return "gone"
	var claims: Dictionary = _rec()["claims"]
	for k in claims:  # this pilot already has one (the lobby's copy of the rule)
		if k != cid and String(claims[k].get("pilot", "")) == pilot_id and not claim_of(k).is_empty():
			return "you_dating" if String(claims[k].get("state", "")) == "dating" else "you_pending"
	var c := claim_of(cid)
	if not c.is_empty() and String(c.get("pilot", "")) != pilot_id:
		return "busy_dating" if String(c.get("state", "")) == "dating" else "busy_pending"
	claims[cid] = {"pilot": pilot_id, "callsign": callsign, "state": "pending", "since": Time.get_date_string_from_system()}
	Pilots.save_server()
	return ""


## state: "dating", or "none" (a generated pilot's no after the sortie: the claim is released), or
## "breakup" (released, and her mood takes it: HEARTBREAK, data/pilot_moods.json).
static func host_set_state(cid: String, pilot_id: String, state: String) -> void:
	var claims: Dictionary = _rec()["claims"]
	if claims.has(cid) and String(claims[cid].get("pilot", "")) == pilot_id:
		if state == "breakup":
			var cs := String(claims[cid].get("callsign", "someone"))
			claims.erase(cid)
			PilotMood.push(PilotMood.member_of(cid), "heartbreak", "breakup:%s:%d" % [pilot_id, PilotMood._now()], cs, "broke up with %s" % cs)
			Pilots.save_server()
		elif state == "none":
			claims.erase(cid)
		else:
			claims[cid]["state"] = state
		Pilots.save_server()


## Host: a pilot died (Pilots.memorialise): every claim they held is released.
static func host_release_pilot(pilot_id: String) -> void:
	var claims: Dictionary = _rec()["claims"]
	for k in claims.keys():
		if String(claims[k].get("pilot", "")) == pilot_id:
			claims.erase(k)
			print("ROMANCE claim on %s released: pilot %s is KIA" % [k, pilot_id])
			Pilots.save_server()


## Host: she died: her claim goes.
static func host_fallen(cid: String) -> void:
	if _rec()["claims"].has(cid):
		_rec()["claims"].erase(cid)
		Pilots.save_server()


## Pilots.zero_kia (the lounge listens; main.gd's after_sortie covers the sortie just flown): her
## claim goes (host), my romance with her ends, everyone's memory of her goes.
static func on_zero_kia(cid: String) -> void:
	if not can_date(cid):
		return
	if Net.role != "client":
		host_fallen(cid)
	if String(mine().get("with", "")) == cid:
		end(cid, "kia")
	CharMemory.forget_char(cid)


# --- the sortie ---

## main.gd _return_to_base, after Pilots.finish_mission. report: CharMemory.sortie_report's rows
## ({key, slot, name, alive, ...}) for the wing that flew with me. player_alive: I came back.
static func after_sortie(report: Array, player_alive: bool, mission: String) -> void:
	for row in report:
		var k := String(row.get("key", ""))
		if can_date(k) and not bool(row.get("alive", true)) and Net.role != "client":
			host_fallen(k)
	var r := mine()
	if not r.is_empty():  # (the log: why it did or didn't move on)
		print("ROMANCE after_sortie %s: with %s, stage %s, player_alive %s, report %s" % [mission, r.get("with", ""), r.get("stage", ""), player_alive,
			JSON.stringify(report.map(func(w): return "%s@%d:%s" % [w.get("key", ""), int(w.get("slot", -1)), "alive" if bool(w.get("alive", true)) else "KIA"]))])
	if not player_alive or not Pilots.has_pilot():
		return  # (the romance died with the pilot: their save is closed)
	if r.is_empty():
		return
	var her := String(r["with"])
	if not report.any(func(w): return String(w.get("key", "")) == her):
		report = report + _story_rows(her)  # (a Zero wing story: she flew it as its canon cast)
	# SHE WAITS AT HOME (the Developer 2026-11-23: "never use single player characters like Kagari etc unless I
	# specifically say so": the Zero wing stay out of every sortie's slots unless the host recruits one, PilotGen.zero_flies). A Zero wing
	# pilot asked out could then never fly "a sortie together", and her answer never came (the regress gate's romance-ask,
	# failing since that day). For her, each sortie the pilot comes home from is the one that counts: she was at the base
	# waiting. (A row of her own, alive, nothing covered: the answer falls due, the dating levels count it.)
	if not report.any(func(w): return String(w.get("key", "")) == her) and waits_at_home(her):
		report = report + [{"key": her, "alive": true, "home": true}]
	for row in report:
		if String(row.get("key", "")) != her:
			continue
		if not bool(row.get("alive", true)):
			end(her, "kia", mission)
			return
		r["sorties_together"] = int(r.get("sorties_together", 0)) + 1
		if String(r["stage"]) == "dating":
			_level_after_sortie(her, r, row, report)
		if String(r["stage"]) == "pending":
			r["stage"] = "answer_due"
			r["answered_after"] = mission
			if RomanceGen.is_gen(her):  # (a generated pilot's answer isn't always yes: decided now, said in the lounge)
				r["verdict"] = RomanceGen.roll_answer(her)
			print("ROMANCE %s: %s, both came back -> answer_due" % [her, ("back from %s, she'd waited at home" if bool(row.get("home", false)) else "flew %s together") % mission])
		Pilots.save_pilot()


## A Zero wing pilot who doesn't fly the sorties (not recruited on the RECRUITMENT tab: PilotGen.zero_flies): she waits at the
## base. Recruited, she's a wingmate again: the answer waits on a sortie flown together, as for the generated pilots.
static func waits_at_home(cid: String) -> bool:
	return CANDIDATES.has(cid) and not RomanceGen.is_gen(cid) and not PilotGen.zero_flies(PilotGen.by_id("zero:" + cid))


## A story mission with Zero wing as its cast (PilotGen.zero_story: Story Mission 2) flies her in her
## own slot whatever the roster says, and no roster pilot is mapped (CharMemory.sortie_report has no
## row for her). She still flew it with you: if she's alive at the end it counts as the sortie
## together. A canon death there isn't hers on the record (story missions never write it), so it
## doesn't end anything: it just doesn't count.
static func _story_rows(her: String) -> Array:
	if not PilotGen.zero_story(Game.mission_id) or not CANDIDATES.has(her):
		return []
	var s := int(CANDIDATES[her])
	if s == Net.my_slot or Net.is_human(s):
		return []
	for w in Game.wing:
		if is_instance_valid(w) and int(w.slot) == s:
			return [{"key": her, "slot": s, "alive": bool(w.alive), "story": true}] if bool(w.alive) else []
	return []


## The relationship ends: why = "kia" (she died: she's gone) or "breakup" (break_up). The pilot remembers.
static func end(cid: String, why: String, mission := "") -> void:
	var r := mine()
	if String(r.get("with", "")) != cid:
		return
	var past: Array = Pilots.me.get("romance_past", [])
	past.append({"with": cid, "stage": String(r.get("stage", "")), "level": level_of(cid), "ended": why, "date": Time.get_date_string_from_system(), "mission": mission,
		"sorties": PilotRanks.flown(Pilots.me)})
	Pilots.me["romance_past"] = past
	Pilots.me.erase("romance")
	Pilots.save_pilot()
	var by := "%s \"%s\"" % [Pilots.me.get("name", ""), Pilots.me.get("callsign", "")]
	if why != "kia":
		print("ROMANCE with %s ended: %s" % [cid, why])
		return
	for h in Pilots.server.get("hall", []):  # the memorial notes it (her Hall of Heroes entry, Pilots.zero_fallen)
		if String(h.get("zero", "")) == cid or (RomanceGen.is_gen(cid) and String(h.get("id", "")) == cid.substr(4)):
			h["remembered_by"] = by
	var zf := Pilots.zero_fallen(cid)
	if not zf.is_empty():
		zf["remembered_by"] = by
	if Net.role != "client":
		Pilots.save_server()
	print("ROMANCE with %s ended: %s" % [cid, why])


## On entering the lounge: a romance whose pilot died while I wasn't there ends. Returns her id
## if it just ended ("" otherwise).
static func validate() -> String:
	var r := mine()
	if r.is_empty():
		return ""
	var her := String(r["with"])
	if not alive(her):
		end(her, "kia")
		CharMemory.forget_char(her)
		return her
	return ""


## She's ready to answer (back from a sortie flown together, both alive): her id, or "".
static func answer_due() -> String:
	var r := mine()
	return String(r["with"]) if stage_with(String(r.get("with", ""))) == "answer_due" and alive(String(r["with"])) else ""


## Her answer, decided when the sortie came home: "yes" (Zero wing's always is) or "no".
static func verdict(cid: String) -> String:
	if stage_with(cid) != "answer_due":
		return ""
	if not RomanceGen.is_gen(cid):
		return "yes"
	var r := mine()
	if not r.has("verdict"):  # (rolled now if it wasn't then)
		r["verdict"] = RomanceGen.roll_answer(cid)
		Pilots.save_pilot()
	return String(r["verdict"])


## The answer scene is over: her verdict takes effect. Returns it ("" = nothing was due).
static func resolve(cid: String) -> String:
	var v := verdict(cid)
	if v == "yes":
		accept(cid)
	elif v == "no":
		turn_down(cid)
	return v


## A generated pilot's no after the sortie: over before it began; the claim goes; a cooldown.
static func turn_down(cid: String) -> void:
	if stage_with(cid) != "answer_due":
		return
	Pilots.me.erase("romance")
	Pilots.save_pilot()
	RomanceGen.record_try(cid, "answer_no")
	_send_state(cid, "none")
	CharMemory.note(cid, "After flying a sortie together and both coming home, you gave the pilot your answer: no. You still fly together.")
	CharMemory.set_romance(cid, "you turned them down after the sortie (%s); you still fly together" % Time.get_date_string_from_system())
	print("ROMANCE %s: said no -> nothing (ask again after %d more sorties together)" % [cid, RomanceGen.cooldown_left(cid)])


## The answer scene is over and she said yes. Stage 1: dating.
static func accept(cid: String) -> void:
	if stage_with(cid) != "answer_due":
		return
	_set_mine(cid, "dating")
	if RomanceGen.is_gen(cid):
		RomanceGen.record_try(cid, "yes_after")
	_send_state(cid, "dating")
	CharMemory.note(cid, "After flying a sortie together and both coming home, you gave the pilot your answer: yes. You're dating now.")
	CharMemory.set_romance(cid, "dating (stage 1, newly together since %s)" % Time.get_date_string_from_system())
	print("ROMANCE %s: said yes -> dating (stage %d)" % [cid, STAGE_NUM["dating"]])


# --- stage 2+: CLOSE, PROMISED (docs/romance_stage2.md) ---

## My level with her: 0 (not dating), 1 DATING, 2 CLOSE, 3 PROMISED.
static func level_of(cid: String) -> int:
	if stage_with(cid) != "dating":
		return 0
	return clampi(int(mine().get("level", 1)), 1, 3)


static func level_name(n: int) -> String:
	return String(LEVELS.get(n, ""))


## Sorties flown together (both home) since she said yes.
static func together_since(r: Dictionary) -> int:
	return int(r.get("sorties_together", 0)) - int(r.get("dating_at", r.get("sorties_together", 0)))


static func dates_of(r: Dictionary) -> int:
	return (r.get("dates", []) as Array).size() if r.get("dates") is Array else 0


## data/romance.json "levels".<name>: {together, dates, crisis}.
static func gate(name: String) -> Dictionary:
	return ((data().get("levels", {}) as Dictionary).get(name, {}) as Dictionary)


## The sortie just flown, dating (after_sortie, she came home): a crisis at CLOSE is remembered (you covered
## her, or someone else in the wing died: you've seen each other at the bottom), and at DATING the game
## decides whether she's ready to bring CLOSE up (level_due: she comes over in the lounge).
static func _level_after_sortie(her: String, r: Dictionary, row: Dictionary, report: Array) -> void:
	var lv := clampi(int(r.get("level", 1)), 1, 3)
	if lv == 2 and not bool(r.get("crisis", false)):
		var lost := report.filter(func(w): return String(w.get("key", "")) != her and not bool(w.get("alive", true)))
		if int(row.get("covered", 0)) > 0 or not lost.is_empty():
			r["crisis"] = true
			r["crisis_what"] = "you covered her" if int(row.get("covered", 0)) > 0 else "lost %s" % String(lost[0].get("name", "a wingmate"))
			print("ROMANCE %s: a crisis come through together at CLOSE (%s): PROMISED can be asked" % [her, r["crisis_what"]])
	if lv != 1 or int(r.get("level_due", 0)) != 0:
		return
	var g := gate("close")
	var tg := together_since(r)
	if tg < int(g.get("together", 3)) or dates_of(r) < int(g.get("dates", 2)):
		print("ROMANCE %s: CLOSE not yet (%d/%d sorties together since the yes, %d/%d dates)" % [her, tg, int(g.get("together", 3)), dates_of(r), int(g.get("dates", 2))])
		return
	var v := _ready_roll(her, "close", tg)
	if v != "":
		print("ROMANCE %s: CLOSE not yet (%s)" % [her, v])
		return
	r["level_due"] = 2
	print("ROMANCE %s: ready for CLOSE: she'll bring it up in the lounge" % her)


## Is she ready for the next level? "" = yes; "grieving" (her mood), "wait" (a generated pilot's seeded
## roll on the dating score: tried again after the next sortie together). Zero wing: only the mood.
static func _ready_roll(cid: String, what: String, together: int) -> String:
	if PilotMood.ask_blocked(cid) != "":
		return "grieving"
	var f := RomanceGen._forced("--romance-level", "")
	if f in ["yes", "wait"]:
		return "" if f == "yes" else "wait"
	if not RomanceGen.is_gen(cid):
		return ""
	var sc := RomanceGen.score(cid)
	var p := clampf(0.45 + float(sc["score"]) * 0.35 + 0.05 * together, 0.35, 0.95)
	var x := RomanceGen._rng([Pilots.me.get("id", ""), cid, what, together]).randf()
	print("ROMANCEGEN %s roll %s: p %.2f, roll %.2f (score %.2f, %d together)" % [what, cid, p, x, sc["score"], together])
	return "" if x < p else "wait"


## She's ready to bring CLOSE up (back in the lounge): her id, or "".
static func close_due() -> String:
	var r := mine()
	if stage_with(String(r.get("with", ""))) != "dating" or int(r.get("level_due", 0)) != 2:
		return ""
	var her := String(r["with"])
	return her if alive(her) and PilotMood.ask_blocked(her) == "" else ""


## She has a keepsake photo for you (PROMISED: level_up 3; the lounge's DEV panel too): her id, or "".
static func keepsake_due() -> String:
	var r := mine()
	if stage_with(String(r.get("with", ""))) != "dating" or not bool(r.get("keepsake_due", false)):
		return ""
	var her := String(r["with"])
	return her if alive(her) else ""


## The level moves up (CLOSE: her scene is over; PROMISED: she said yes).
static func level_up(cid: String, n: int) -> void:
	var r := mine()
	if String(r.get("with", "")) != cid or String(r.get("stage", "")) != "dating" or n <= int(r.get("level", 1)):
		return
	r["level"] = n
	r["level_at"] = together_since(r)
	r["level_date"] = Time.get_date_string_from_system()
	r.erase("level_due")
	r.erase("promise_no_at")
	if n == 3 and not Pilots.has_unlock(KeepsakePhoto.key_of(cid)):
		r["keepsake_due"] = true  # (she gives you her photo next time you're in the lounge: LoungeRomance "gift")
	Pilots.save_pilot()
	var notes := {2: "You told the pilot you've grown close: this is more than a wartime fling to you now. You told them about yourself, properly.",
		3: "The pilot asked you to promise yourselves to each other, and you said yes. You're promised: whatever the war does, you're each other's."}
	CharMemory.note(cid, String(notes.get(n, "")))
	CharMemory.set_romance(cid, "%s (stage %d, since %s; together since %s)" % [level_name(n), n, r["level_date"], r.get("since", "recently")])
	print("ROMANCE %s: level %d %s (%d sorties together since the yes, %d dates)" % [cid, n, level_name(n).to_upper(), together_since(r), dates_of(r)])


## Can I ask her to promise? "" = yes. Otherwise: no (not dating), level (not CLOSE yet, or already
## promised), together, dates, crisis (the gates: no button), grieving (greyed, with why), wait (she said
## not yet: fly another sortie together first).
static func promise_block(cid: String) -> String:
	var lv := level_of(cid)
	if lv == 0:
		return "no"
	if lv != 2:
		return "level"
	var r := mine()
	var g := gate("promised")
	if together_since(r) < int(g.get("together", 6)):
		return "together"
	if dates_of(r) < int(g.get("dates", 4)):
		return "dates"
	if bool(g.get("crisis", true)) and not bool(r.get("crisis", false)):
		return "crisis"
	if PilotMood.ask_blocked(cid) != "":
		return "grieving"
	if r.has("promise_no_at") and together_since(r) <= int(r["promise_no_at"]):
		return "wait"
	return ""


## Ask her to promise: "yes" (PROMISED) or "not_yet" (not ready: ask after the next sortie together), or
## promise_block's code. The game decides (_ready_roll); her words follow (data "promise_yes" / "promise_not_yet").
static func promise(cid: String) -> String:
	var why := promise_block(cid)
	if why != "":
		return why
	var r := mine()
	var v := _ready_roll(cid, "promise", together_since(r))
	if v != "":
		r["promise_no_at"] = together_since(r)
		Pilots.save_pilot()
		CharMemory.note(cid, "The pilot asked you to promise yourselves to each other. You said not yet: not no, but not yet.")
		print("ROMANCE %s: promise -> not yet (%s)" % [cid, v])
		return "not_yet"
	level_up(cid, 3)
	return "yes"


# --- break-ups ---

## Sorties I still have to fly before asking again after a break-up: cid "" = anyone (data "breakup".you_wait),
## else her ("ask_again"). 0 = free to.
static func breakup_wait(cid: String) -> int:
	if not Pilots.has_pilot():
		return 0
	var b: Dictionary = data().get("breakup", {})
	var need := int(b.get("you_wait" if cid == "" else "ask_again", 1 if cid == "" else 3))
	var now := PilotRanks.flown(Pilots.me)
	var past: Array = Pilots.me.get("romance_past", [])
	for i in range(past.size() - 1, -1, -1):
		var e: Dictionary = past[i]
		if String(e.get("ended", "")) != "breakup" or (cid != "" and String(e.get("with", "")) != cid):
			continue
		return maxi(0, need - (now - int(e.get("sorties", now))))
	return 0


## Her reaction to being broken up with, decided by the game: hurt | angry | quiet | saw_it_coming.
## Zero wing: their own (data/romance.json characters.<id>.breakup_as); a generated pilot: by temper and
## heart trait (data/romance_gen.json "breakup_as"), seeded per pilot.
static func breakup_reaction(cid: String) -> String:
	if not RomanceGen.is_gen(cid):
		return String((data().get("characters", {}).get(cid, {}) as Dictionary).get("breakup_as", "hurt"))
	var prof := RomanceGen.profile(cid)
	if String(prof["trait"]) == "guarded":
		return "saw_it_coming"
	var by: Dictionary = RomanceGen.data().get("breakup_as", {})
	var opts: Array = by.get(String(prof["pers"]), ["hurt"])
	return String(opts[RomanceGen._rng([Pilots.me.get("id", ""), cid, "breakup"]).randi() % opts.size()])


## I end it. Returns her reaction (breakup_reaction), or "" (nothing to end).
static func break_up(cid: String) -> String:
	var r := mine()
	if String(r.get("with", "")) != cid or String(r.get("stage", "")) != "dating":
		return ""
	var how := breakup_reaction(cid)
	var lv := level_of(cid)
	end(cid, "breakup")
	_send_state(cid, "breakup")
	CharMemory.note(cid, "The pilot broke up with you (%s, after %s together). You took it: %s. You still fly together." % [
		Time.get_date_string_from_system(), level_name(lv), how.replace("_", " ")])
	CharMemory.set_romance(cid, "you were together (%s) until the pilot ended it on %s; exes in the same wing now" % [level_name(lv), Time.get_date_string_from_system()])
	print("ROMANCE %s: the pilot broke up with her at %s; she took it %s" % [cid, level_name(lv).to_upper(), how])
	return how


## Was the last thing she and I had ended by a break-up? (the prompt's "ex": awkward but professional)
static func is_ex(cid: String) -> bool:
	var past: Array = Pilots.me.get("romance_past", []) if Pilots.has_pilot() else []
	for i in range(past.size() - 1, -1, -1):
		if String(past[i].get("with", "")) == cid:
			return String(past[i].get("ended", "")) == "breakup"
	return false


const BREAKUP_STRONG := ["break up", "breaking up", "broke up with", "i want to end this", "i want to end us", "it's over between us", "its over between us",
	"we're over", "were over", "we are over", "end things", "end it between us", "i don't want to be with you", "i dont want to be with you", "dump you", "dumping you",
	"別れよう", "別れたい"]
const BREAKUP_NOT := ["don't want to break up", "dont want to break up", "never break up", "not breaking up", "won't break up", "wont break up", "break up the",
	"break up their", "break up formation", "breaking up the", "ever break up", "would you break up", "if we broke up", "the formation"]


## A break-up typed in free chat ("I want to break up")? It only ever asks you to confirm (CharChat).
static func detect_breakup(text: String) -> bool:
	var t := " " + text.to_lower().replace("’", "'") + " "
	for n in BREAKUP_NOT:
		if t.contains(n):
			return false
	for k in BREAKUP_STRONG:
		if t.contains(k):
			return true
	return false


# --- what she knows (the LLM persona) and what the UI shows ---

## Where I stand with her, for the prompt and the tests: none | considering | answer_due | dating |
## declined | not_yet | answered_no | busy_pending | busy_dating (someone else's) | you_with_other.
static func stage_key(cid: String) -> String:
	var st := stage_with(cid)
	if st == "pending":
		return "considering"
	if st != "":
		return st
	var c := claim_of(cid)
	if not c.is_empty() and String(c.get("pilot", "")) != String(Pilots.me.get("id", "")):
		return "busy_dating" if String(c.get("state", "")) == "dating" else "busy_pending"
	var r := mine()
	if not r.is_empty() and String(r.get("with", "")) != cid:
		return "you_with_other"
	if is_ex(cid):
		return "ex"
	if RomanceGen.is_gen(cid):
		var t := RomanceGen.tries_of(cid)
		var last := String(t.get("last", ""))
		if last == "decline":
			return "declined"
		if last == "not_yet":
			return "not_yet"
		if last == "answer_no":
			return "answered_no"
	return "none"


## The free-chat rule of the DATING block (a scene direction that settles an ask-out takes it out: RomanceGen).
const RULE := ("- THE RULE: whether you two go out is never settled in free conversation. If the pilot asks you out (or again), don't say yes or no yourself: "
	+ "react in character to being asked, and if it's a real question tell them, in your own words, to ask you properly, face to face. Never say you're "
	+ "dating or considering it unless WHERE YOU STAND says so.")


## The DATING block for her system prompt (CharChat.system_prompt), or "" (she isn't datable).
## The Developer 2026-10-19: "prompt the LLM to understand it may be asked re dating": she knows the
## pilot may flirt, ask about dating or ask her out; where the two of them stand (stage_key); and
## that the game, not the conversation, settles an ask-out, so she never says yes or no in free chat.
static func prompt_block(cid: String) -> String:
	if not can_date(cid):
		return ""
	var me_cs := String(Pilots.me.get("callsign", "the pilot"))
	var pp := RomanceGen.player_pron()
	var gen := RomanceGen.is_gen(cid)
	var out := PackedStringArray()
	out.append("DATING (the game keeps track of where you and the pilot stand; never contradict it):")
	if not pairing_ok(cid) and stage_with(cid) == "":
		out.append(("- WHERE YOU STAND: you and the pilot (%s, a %s) are comrades and friends; romance isn't on the table between you. If they flirt, joke "
			+ "about dating or even ask you out, take it in stride the way a good friend in the wing would: laugh it off warmly, tease back as a mate, "
			+ "or say plainly that you see them as a comrade. No drama, no rejection scene, no hard feelings, never explicit.") % [me_cs, pp["noun"]])
		return "\n".join(out)
	out.append("- The pilot (%s, a %s) may flirt with you, ask about your love life or dating, or ask you out. React as yourself, in character and fitting where you stand: receptive, shy, teasing or rebuffing as suits you; warm and human, never explicit." % [me_cs, pp["noun"]])
	if gen:
		out.append("- " + RomanceGen.style_block(cid))
	var key := stage_key(cid)
	var asked := String(mine().get("asked", "a recent day"))
	var t := RomanceGen.tries_of(cid)
	match key:
		"considering", "answer_due":
			if gen:
				out.append(("- WHERE YOU STAND: on %s the pilot asked you out. You said you'd think about it and answer after you've flown a sortie together and both "
					+ "come home.%s You're genuinely undecided: don't give the answer in this conversation and don't hint which way it'll go; you can be flustered, "
					+ "awkward or thoughtful about it. If they press, remind them of the deal in your own words.") % [asked,
					" You've now flown that sortie and both came back; you've made up your mind and you'll tell them yourself in a moment (here in the lounge), not in this conversation." if key == "answer_due" else ""])
			else:
				out.append(("- WHERE YOU STAND: on %s the pilot asked you out. You were surprised and said you'd think about it, and give your answer after you've "
					+ "flown a sortie together and both come home.%s You haven't answered yet: don't give the answer in this conversation. You can be flustered, "
					+ "shy, teasing or quietly pleased about it in your own way, but keep the answer for later. Never turn them down, never say you're not ready "
					+ "or scared of getting close, and never hint at a no: if they press, remind them (in your own words) of the deal: fly a sortie with you in "
					+ "the wing and both of you come home, then you'll answer.") % [asked,
					" You've now flown that sortie and both came back; you've decided, and you'll tell them properly in a moment of your own choosing (very soon, "
					+ "here in the lounge). Don't refuse or stall: be warm and a little nervous about it." if key == "answer_due" else ""])
		"dating":
			# (The Developer 2026-10-31: "not a total prude": a couple acts like a real couple, intimacy included,
			# fade to black. A relationship "base" system will grow out of this later.)
			var how := {1: "you and the pilot are dating, since %s (newly together). It's new and exciting: you're still finding out about each other, you want to be near them, and the physical side (holding hands, kissing, wanting more) is part of it, at your own pace and in your own way.",
				2: "you and the pilot are dating, since %s, and you've grown CLOSE: it's more than a wartime fling now. You've told them about yourself, your past, your family; you trust them, worry about them when they fly, and you're comfortable with each other, body and all: nights together are part of your life.",
				3: "you and the pilot are PROMISED to each other (together since %s): you belong to each other whatever the war does. You love them and you're not shy of it any more; you're completely at ease with each other, and you think about a future while knowing you might not get one."}
			out.append(("- WHERE YOU STAND: " + String(how.get(level_of(cid), how[1]))) % mine().get("since", "recently"))
			out.append("- BEING A COUPLE: act like a real partner in a real relationship, not a prude and not a romance novel. Affection, desire and intimacy "
				+ "are normal between you: you can flirt, tease, say you want them, kiss them, ask them back to your quarters or take them up on it, and "
				+ "you can start it yourself, not only respond. Your personality decides HOW (a shy one blushes and says yes quietly, a bold one is "
				+ "frank, a grim one is gruff and tender in private); 'HOW YOU ARE ABOUT IT' above was how you took flirting before you were together. "
				+ "Never reprimand or lecture your partner for wanting you, and never act scandalised by a kiss, a touch or an invitation. Say no only "
				+ "for a real reason a real person would have (you're exhausted, someone just died, you're on standby in ten minutes, there are people "
				+ "right there), and say it the way a partner would, warmly, maybe with a rain check. If the pilot describes doing something (a kiss, "
				+ "taking your hand, pulling you close), it happened: react to it in what you say. When things head for the bed, fade to black: invite, "
				+ "agree, tease, or talk about last night afterwards, frankly but in spoken words, never a graphic description. It's wartime and you "
				+ "both fly tomorrow, which makes the time you have matter more. If in this reply you're saying yes to going to bed with them RIGHT NOW (going to your "
				+ "quarters together now, not a tease, not 'later', not a maybe), end the reply with the tag [bed]; the game fades to black.")
			if int(mine().get("level_due", 0)) == 2:
				out.append("- You've been meaning to tell them you've grown close, properly, face to face. You'll do it yourself in a moment here in the lounge; don't do it in this conversation.")
			out.append("- If the pilot says they want to break up, don't argue them out of it or accept it in this conversation: react as yourself, hurt or wary, and wait; the game settles it.")
			var fl := LoungeFollow.current()  # (in the lounge: with them right now? "come with me")
			if fl != null and fl.where_line(cid) != "":
				out.append(fl.where_line(cid))
		"ex":
			out.append(("- WHERE YOU STAND: you two were together until the pilot broke it off (%s). You still fly in the same wing: professional, a little awkward, %s. "
				+ "Don't flirt; don't make it a scene every time; you can be curt about it if they push.") % [
				_ended_on(cid), "and it still stings" if breakup_wait(cid) > 0 else "time has taken the edge off"])
		"declined", "answered_no":
			out.append(("- WHERE YOU STAND: on %s the pilot asked you out and you said no%s. That stands: don't take it back or flirt them on in this conversation. "
				+ "Be decent about it, a little awkward if it comes up; you still fly together. If they ask again, it's still no for now (in your own words).") % [
				t.get("date", "a recent day"), " after the sortie you flew together" if key == "answered_no" else ""])
		"not_yet":
			out.append(("- WHERE YOU STAND: on %s the pilot asked you out and you told them it's too soon: fly more sorties together first, then ask again. Not a no. "
				+ "You can be friendly, even a little curious about them, but you don't change your answer in this conversation.") % t.get("date", "a recent day"))
		"busy_pending", "busy_dating":
			var c := claim_of(cid)
			out.append("- WHERE YOU STAND: another pilot on the base (%s) %s. It's private; you don't discuss it in detail, and you don't flirt back beyond a friendly word." % [c.get("callsign", "someone"),
				"is dating you" if key == "busy_dating" else "has asked you out and you're still thinking about it"])
		"you_with_other":
			var r := mine()
			var who := name_of(String(r["with"]))
			out.append("- WHERE YOU STAND: nothing between you. The pilot is %s %s; %s" % ["dating" if String(r.get("stage", "")) == "dating" else "waiting on an answer from",
				who, "you can tease them about it, kindly (wing gossip); if they flirt with you, a raised eyebrow, not a flirt back." if String(r.get("stage", "")) == "dating" else "if they flirt with you, you notice, and you don't encourage it."])
		_:
			out.append("- WHERE YOU STAND: nothing between you yet; they haven't asked you out.")
	if key in ["none", "you_with_other", "not_yet", "declined", "answered_no", "ex"]:
		out.append(RULE)
	return "\n".join(out)


static func _ended_on(cid: String) -> String:
	var past: Array = Pilots.me.get("romance_past", [])
	for i in range(past.size() - 1, -1, -1):
		if String(past[i].get("with", "")) == cid:
			return String(past[i].get("date", "recently"))
	return "recently"


## May the floating heart drift up when she's shy? Not for a no (said, or about to be in the answer
## scene), someone else's, you with someone else, or a pairing the game doesn't offer.
static func heart_ok(cid: String) -> bool:
	if not can_date(cid):
		return true
	if not pairing_ok(cid) and stage_with(cid) == "":
		return false
	if verdict(cid) == "no":
		return false
	return not (stage_key(cid) in ["declined", "answered_no", "busy_pending", "busy_dating", "you_with_other", "ex"])


## The heart in the chat window / the lounge: ["", ""] or [state, label] (state: pending|dating).
static func status(cid := "") -> Array:
	var r := mine()
	if r.is_empty() or (cid != "" and String(r["with"]) != cid):
		return ["", ""]
	var her := String(r["with"])
	var nm := name_of(her)
	var gen := RomanceGen.is_gen(her)
	match String(r.get("stage", "")):
		"dating":
			var word := level_name(level_of(her)).to_upper()
			if int(r.get("level_due", 0)) == 2 and cid == "":
				return ["dating", "%s  %s  (%s)" % [word, nm.to_upper(), RomanceGen.narr("status_word", her)]]
			return ["dating", "%s  %s" % [word, nm.to_upper()] if cid == "" else word]
		"answer_due":
			if gen:
				return ["pending", RomanceGen.narr("status_answer" if cid == "" else "status_answer_short", her)]
			return ["pending", "%s HAS AN ANSWER" % nm.to_upper() if cid == "" else "SHE HAS AN ANSWER"]
		_:
			if gen:
				return ["pending", RomanceGen.narr("status_pending" if cid == "" else "status_pending_short", her)]
			return ["pending", "%s IS THINKING IT OVER (FLY A SORTIE TOGETHER)" % nm.to_upper() if cid == "" else "THINKING IT OVER: FLY A SORTIE WITH HER IN YOUR WING, BOTH COME HOME"]
