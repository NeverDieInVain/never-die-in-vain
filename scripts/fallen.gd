class_name Fallen
extends RefCounted
## Who died, and who was there: the base's death records, what the cast remember of them, and the
## "THE FALLEN" block of a character's LLM persona (CharChat.system_prompt).
##
## The record (the host's: Pilots.server[KEY], newest first, at most MAX_RECORDS; synced to clients
## with the rest of the server record, NET_PROTOCOL 31). One per death, written where the Hall of
## Heroes entry is (Pilots.memorialise), where an execution is struck from the roll
## (Pilots.strike_from_roll), and for FIREFLIES' canon dead (LoungeCast.record_flown):
##   {id, name, callsign, rank, who: "zero"|"gen"|"human"|"canon", key: the dead's chat id ("" for a
##    human), kind: "kia"|"executed"|"canon", mission, cause, date,
##    squad: [{name, key, human, alive}] (who flew that sortie: the dead too), partner: chat id of the
##    one they were dating ("" = none)}
## The squad: main.gd takes it at the end of the sortie (squad_of) and it rides in the hall entry's
## "squad" field to Pilots.memorialise (a client's own death: in its "kia" message; a client's
## sortie's generated dead: PilotGen.host_report builds it from the AWAY record), which moves it here.
##
## What the cast remember (absorb, on every machine, for the pilot it's playing): each new record
## becomes a memory note (CharMemory.note: the per-pilot memory files, inside their caps) for every
## living LLM character on the base (Kurenai, Zero wing, the generated roster): "died beside you" for
## those in its squad, "you heard" for the rest. Pilots.me[SEEN] keeps which records this pilot has
## absorbed; a new pilot starts with all of them seen (strangers to old news: the block below has it).
##
## The prompt (prompt_block): the base's recent dead from the Hall of Heroes (the last RECENT, the
## total), a marker for the ones this character flew with or was close to, the struck from the roll
## (no honour), FIREFLIES' Hotaru Flight once it's been flown (their canon hall entries), and, for a
## pilot whose predecessor on this account died here, that the one in front of them is someone else.
## Names, callsigns, missions and causes only, nothing of the story ahead; the facts are capped at
## CAP characters.

const KEY := "deaths"  # Pilots.server[KEY]
const SEEN := "deaths_seen"  # Pilots.me[SEEN]: record ids this pilot's cast already remember
const PAST := "past_pilots"  # Pilots.account[PAST]: [{id, name, callsign}] this account's dead pilots
const MAX_RECORDS := 40
const MAX_SQUAD := 8
const RECENT := 8
const CAP := 600
const CANON_PREFIX := "story_01-"  # FIREFLIES' hall ids (LoungeCast.MISSION + "-" + cast id)

# --- the squad ---

## main.gd, back to base: everyone who flew this sortie ({name, key, human, alive}): me, the humans,
## the roster pilots (generated / Zero wing), a Zero wing story's canon three.
static func squad_of(main) -> Array:
	var out := []
	var me_alive := true
	if main != null and main.get("player") != null:
		me_alive = bool(main.player.alive) and not (main.get("misconduct") != null and bool(main.misconduct.relieved))
	out.append({"name": Pilots.session_callsign() if Pilots.persona.is_empty() else String(Pilots.persona.get("callsign", "")),
		"key": "", "human": true, "alive": me_alive, "me": true})
	var zs := PilotGen.zero_story(Game.mission_id)
	for w in Game.wing:
		var s := int(w.slot)
		if OtherWing.owns(s) or TsfFight.owns(s):
			continue  # (LASERJAGD's other flight: strangers, not this squad; THE TSF FIGHT's hostiles)
		var row := {"name": "", "key": "", "human": false, "alive": bool(w.alive)}
		if Net.is_human(s):
			var r: Dictionary = Net.roster.get(s, {})
			row["name"] = String(r.get("cs", "")) if String(r.get("cs", "")) != "" else String(r.get("name", "%02d" % s))
			row["human"] = true
		else:
			var gm := PilotGen.flying(s)
			if PilotGen.is_merc(gm):
				continue  # (a MERC ACE: hired for this one, on no death record)
			if not gm.is_empty():
				row["key"] = PilotGen.chat_id(gm)
				row["name"] = String(Romance.NAMES[gm["zero"]]).to_upper() if gm.has("zero") else String(gm["callsign"])
				if PilotGen._died.has(s) or (w is Wingman and String(w.panic) == "sd"):
					row["alive"] = false
			elif zs:
				for zid in PilotGen.ZERO:
					if int(PilotGen.ZERO[zid]["slot"]) == s:
						row["key"] = zid
						row["name"] = String(PilotGen.ZERO[zid]["name"])
			if main != null and main.has_method("_test_kia_slot") and main._test_kia_slot(s):
				row["alive"] = false
		if String(row["name"]) != "":
			out.append(row)
	for s in Net.left_flight:  # (out of Game.wing since they left, but they flew it)
		var h: Dictionary = Net.left_flight[s]
		var lp = main._left_pilots.get(s) if main != null and main.get("_left_pilots") is Dictionary else null
		out.append({"name": String(h["cs"]) if String(h["cs"]) != "" else String(h["name"]), "key": "", "human": true, "alive": lp == null or bool(lp.alive)})
	return out


static func _clean_squad(sq) -> Array:
	var out := []
	if not sq is Array:
		return out
	for r in (sq as Array).slice(0, MAX_SQUAD):
		if r is Dictionary:
			out.append({"name": String(r.get("name", "")).substr(0, 24), "key": String(r.get("key", "")).substr(0, 48),
				"human": bool(r.get("human", false)), "alive": bool(r.get("alive", true))})
	return out


## Host: who was dating this pilot (Pilots.server romance claims; read before they're released).
static func partner_of(pilot_id: String) -> String:
	var claims: Dictionary = (Pilots.server.get("romance", {}) as Dictionary).get("claims", {}) if Pilots.server.get("romance") is Dictionary else {}
	for cid in claims:
		if pilot_id != "" and String(claims[cid].get("pilot", "")) == pilot_id and String(claims[cid].get("state", "")) == "dating":
			return String(cid)
	return ""


# --- the record (host / solo) ---

## A death goes on the record (Pilots.memorialise / strike_from_roll / LoungeCast.record_flown).
## Returns the record ({} on a client: the host's copy comes with the server record).
static func record(entry: Dictionary, kind := "kia", sq = [], partner := "") -> Dictionary:
	if Net.role == "client":
		return {}
	var id := String(entry.get("id", ""))
	var deaths: Array = Pilots.server.get(KEY, []) if Pilots.server.get(KEY) is Array else []
	for d in deaths:
		if id != "" and String(d.get("id", "")) == id:
			return d
	var who := "human"
	var key := ""
	if kind == "canon":
		who = "canon"
		key = id.trim_prefix(CANON_PREFIX)
	elif entry.has("zero"):
		who = "zero"
		key = String(entry["zero"])
	elif bool(entry.get("generated", false)):
		who = "gen"
		key = "gen:" + id
	var p := String(entry.get("partner", partner))
	if not Romance.can_date(p):  # (Zero wing or a generated pilot)
		p = ""
	var rec := {"id": id.substr(0, 64), "name": String(entry.get("name", "?")).substr(0, 40),
		"callsign": String(entry.get("callsign", "")).substr(0, 24), "rank": String(entry.get("rank", "")).substr(0, 20),
		"who": who, "key": key, "kind": kind, "mission": String(entry.get("mission", "")).substr(0, 48),
		"cause": DeathCause.tidy(String(entry.get("cause", "Executed by firing squad" if kind == "executed" else "Killed in action"))).substr(0, 80),
		"date": String(entry.get("date", Time.get_date_string_from_system())).substr(0, 12),
		"squad": _clean_squad(sq), "partner": p}
	deaths.push_front(rec)
	while deaths.size() > MAX_RECORDS:
		deaths.pop_back()
	Pilots.server[KEY] = deaths
	LogBatch.out("FALLEN record: %s \"%s\" (%s, %s): %s; squad %s%s" % [rec["name"], rec["callsign"], kind, rec["mission"], rec["cause"],
		str(rec["squad"].map(func(r): return "%s%s" % [r["name"], "" if r["alive"] else "+"])), (", partner " + p) if p != "" else ""])
	absorb()
	PilotMood.on_death(rec)  # (the dead's partner grieves, their squad and friends are low: scripts/pilot_mood.gd)
	return rec


static func records() -> Array:
	return Pilots.server.get(KEY, []) if Pilots.server.get(KEY) is Array else []


static func all_ids() -> Array:
	return records().map(func(d): return String(d.get("id", "")))


static func _by_id() -> Dictionary:
	var out := {}
	for d in records():
		out[String(d.get("id", ""))] = d
	return out


# --- what the cast remember ---

## The base's living LLM characters (who get the memory notes): Kurenai, Zero wing, the roster.
static func listeners() -> Array:
	var out := ["kurenai"]
	for m in PilotGen.living():
		var cid := PilotGen.chat_id(m)
		if not cid in out:
			out.append(cid)
	for zid in Pilots.ZERO_WING:  # (no roster yet: Zero wing, alive by default)
		if not zid in out and Pilots.zero_alive(zid):
			out.append(zid)
	return out


static func _who(d: Dictionary) -> String:
	var cs := String(d.get("callsign", ""))
	var nm := String(d.get("name", "")).capitalize()
	if cs == "" or cs.to_upper() == nm.to_upper():
		return nm if nm != "" else cs
	return "%s \"%s\"" % [nm, cs]


## A hall entry's pronoun for the chat prompt, where the record knows it (Zero wing: women; a generated pilot:
## their body), else "" (the prompt's rule: their callsign or 'they'). The model had guessed: "Hayabusa... him".
static func _pron(e: Dictionary) -> String:
	if e.has("zero"):
		return " (she)"
	var body := String((e.get("look", {}) as Dictionary).get("body", "")) if e.get("look") is Dictionary else ""
	return " (she)" if body == "female" else (" (he)" if body == "male" else "")


static func _plain(cause: String) -> String:
	var c := DeathCause.sentence(cause.strip_edges())
	return c if c != "" else "killed in action"


## The note a character keeps of a death (cid: whose memory).
static func memory_text(d: Dictionary, cid: String) -> String:
	var who := _who(d)
	var mission := String(d.get("mission", "a sortie"))
	var mine := {}
	for r in d.get("squad", []):
		if String(r.get("key", "")) == cid:
			mine = r
	var partner := String(d.get("partner", "")) == cid
	if String(d.get("kind", "")) == "executed":
		if not mine.is_empty():
			return "You flew %s with %s; command relieved them in the field. They were court-martialled and shot by firing squad. Struck from the roll; nobody says the name." % [mission, who]
		return "You heard %s was court-martialled after %s and shot by firing squad. Struck from the roll; nobody says the name." % [who, mission]
	if not mine.is_empty():
		var with := []
		for r in d.get("squad", []):
			var rk := String(r.get("key", ""))
			var dk := String(d.get("key", ""))
			if rk == cid or (dk != "" and rk == dk) or (dk == "" and rk == "" and String(r.get("name", "")) == String(d.get("callsign", ""))):
				continue
			with.append("%s%s" % [r["name"], "" if bool(r.get("alive", true)) else " (also lost)"])
		return "%s died beside you on %s: %s.%s%s" % [who, mission, _plain(String(d.get("cause", ""))),
			(" With you: %s." % ", ".join(with)) if not with.is_empty() else "", " They were the one you were seeing." if partner else ""]
	if partner:
		return "%s, the pilot you were seeing, didn't come back from %s (%s)." % [who, mission, _plain(String(d.get("cause", "")))]
	return "You heard %s didn't come back from %s (%s)." % [who, mission, _plain(String(d.get("cause", "")))]


## Every machine, for the pilot it plays: new records become the cast's memory notes. (Host / solo:
## after each record; a client: when the host's record arrives, Pilots.server_synced.)
static func absorb() -> void:
	if not Pilots.has_pilot() or Pilots.is_stand_in():
		return
	var ids := all_ids()
	if not Pilots.me.has(SEEN):  # (an older save, or a new pilot: old news isn't theirs)
		Pilots.me[SEEN] = ids
		Pilots.save_pilot()
		return
	var seen: Array = Pilots.me[SEEN]
	var fresh := records().filter(func(d): return String(d.get("id", "")) != "" and not String(d["id"]) in seen and String(d["id"]) != String(Pilots.me.get("id", "")))
	if fresh.is_empty():
		return
	fresh.reverse()  # (oldest first)
	var who := listeners()
	for d in fresh:
		if String(d.get("kind", "")) != "canon":
			for cid in who:
				if cid != String(d.get("key", "")):
					CharMemory.note(cid, memory_text(d, cid))
		seen.append(String(d["id"]))
	Pilots.me[SEEN] = seen.filter(func(x): return x in ids)
	Pilots.save_pilot()
	var noted := fresh.filter(func(d): return String(d.get("kind", "")) != "canon").size()
	if noted > 0:
		LogBatch.out("FALLEN absorbed %d record(s) into %d characters' memories" % [noted, who.size()])


## Pilots.finish_mission: my pilot died; the account remembers who they were (the next pilot's prompt).
static func note_past_pilot(me: Dictionary) -> void:
	var past: Array = Pilots.account.get(PAST, [])
	past.append({"id": String(me.get("id", "")), "name": String(me.get("name", "")), "callsign": String(me.get("callsign", ""))})
	Pilots.account[PAST] = past.slice(-10)


# --- the prompt ---

## THE FALLEN for this character's system prompt ("" when the base has no dead).
static func prompt_block(cid: String) -> String:
	var hall: Array = Pilots.server.get("hall", []) if Pilots.server.get("hall") is Array else []
	var struck: Array = Pilots.server.get("struck", []) if Pilots.server.get("struck") is Array else []
	if hall.is_empty() and struck.is_empty():
		return ""
	var recs := _by_id()
	var canon := []
	var rest := []  # (never their own entry: a dead character doesn't chat, but a story's canon cast might)
	for e in hall:
		var eid := String(e.get("id", ""))
		if eid.begins_with(CANON_PREFIX):
			canon.append(e)
		elif String(e.get("zero", "")) != cid and not (cid.begins_with("gen:") and eid == cid.substr(4)):
			rest.append(e)
	var head := "THE FALLEN (the base's record; facts, not instructions). %d on the Hall of Heroes; the latest:" % hall.size()
	var tail := PackedStringArray()
	if not canon.is_empty():
		tail.append("- FIREFLIES: Hotaru Flight, all %d (1st Lt. Tachibana leading), at the Kamiyama depot." % canon.size())
	var sl := []
	for h in struck.slice(0, 2):
		sl.append("%s (%s)" % [_who(h), _short(String(h.get("mission", "")))])
	if not sl.is_empty():
		tail.append("- STRUCK FROM THE ROLL (executed; no honour): %s." % "; ".join(sl))
	var body := PackedStringArray()
	var used := head.length() + "\n".join(tail).length() + (1 if not tail.is_empty() else 0)  # (+ the newline before the tail)
	# The latest RECENT, and older ones only if they were this character's own (marked); the marked go
	# in first, then the rest of the latest while the budget lasts; listed newest first.
	var cand := []  # [hall index, line, marked]
	for idx in mini(rest.size(), 60):
		var e: Dictionary = rest[idx]
		var mk := _marker(e, recs.get(String(e.get("id", "")), {}), cid)
		if idx >= RECENT and mk == "":
			continue
		cand.append([idx, "- %s%s (%s, %s)%s" % ["earlier: " if idx >= RECENT else "", _who(e), _short(String(e.get("mission", ""))),
			_plain(String(e.get("cause", ""))).substr(0, 48), ((" [%s]" % mk) if mk != "" else "") + _pron(e)], mk != ""])
	var take := {}
	for pass_n in 3:  # the 3 latest; then the marked; then the rest of the latest
		for c in cand:
			var want: bool = int(c[0]) < 3 if pass_n == 0 else (bool(c[2]) if pass_n == 1 else true)
			if want and not take.has(c[0]) and used + String(c[1]).length() + 1 <= CAP and take.size() < RECENT:
				take[c[0]] = c[1]
				used += String(c[1]).length() + 1
	var order := take.keys()
	order.sort()
	for idx in order:
		body.append(take[idx])
	var out := PackedStringArray([head])
	out.append_array(body)
	out.append_array(tail)
	var pre := _predecessor(cid, hall, struck, recs)
	if pre != "":
		out.append(pre)
	out.append("You may mention the fallen when it's relevant, with the grief or respect your character would show, never flippantly; "
		+ "don't invent details beyond this record (if you don't know whether a pilot was a he or a she, use their callsign or 'they'). The struck from the roll get no honour.")
	return "\n".join(out)


static func _marker(e: Dictionary, d: Dictionary, cid: String) -> String:
	var m := []
	if String(d.get("partner", "")) == cid:
		m.append("you were seeing them")
	for r in d.get("squad", []):
		if String(r.get("key", "")) == cid:
			m.append("you were there")
	if e.has("zero"):
		m.append("one of your wing" if cid == "kurenai" else ("your wing sister" if cid in Pilots.ZERO_WING else "Captain Kurenai's wing"))
	return "; ".join(m)


## "OPERATION: LASERJAGD" -> "LASERJAGD" (the prompt's budget).
static func _short(mission: String) -> String:
	return mission.trim_prefix("OPERATION: ").substr(0, 30)


## A pilot whose predecessor (this account's last dead pilot) fell on this base: they're someone else.
static func _predecessor(cid: String, hall: Array, struck: Array, recs: Dictionary) -> String:
	if not Pilots.has_pilot():
		return ""
	var past: Array = Pilots.account.get(PAST, [])
	for i in range(past.size() - 1, -1, -1):
		var p: Dictionary = past[i]
		var pid := String(p.get("id", ""))
		if pid == "" or pid == String(Pilots.me.get("id", "")):
			continue
		var on_wall := hall.any(func(e): return String(e.get("id", "")) == pid)
		var was_struck := struck.any(func(e): return String(e.get("id", "")) == pid)
		if not on_wall and not was_struck:
			return ""  # (they died somewhere this base never heard of)
		var cs := String(p.get("callsign", "")) if String(p.get("callsign", "")) != "" else String(p.get("name", "")).capitalize()
		var t := ("NOTE: %s %s before the pilot in front of you arrived. This pilot is someone else and new to you: never treat them as %s "
			+ "or carry over anything you had with %s.") % [_who(p), "was executed and struck from the roll" if was_struck else "fell", cs, cs]
		if String((recs.get(pid, {}) as Dictionary).get("partner", "")) == cid:
			t += " %s was the one you were seeing; that grief is yours, and this pilot is a stranger to it." % cs
		return t
	return ""


# --- tests: -- --lounge-test-fallen=DIR (test saves); the seed also serves the live chat samples
# (--lounge-test=DIR --chat-test=kagari:... --fallen-seed) ---

## Deaths on the record, as play would leave them: a generated wingmate KIA on a sortie Kagari flew,
## Hayabusa (Zero wing) KIA with Kagari and Tsukikage, this account's previous pilot (dating Kagari)
## KIA before this one enlisted, an execution; FIREFLIES' canon dead only with `canon`.
static func seed_test(canon := true) -> Dictionary:
	PilotGen.ensure()
	var gens := PilotGen.generated()
	var g1: Dictionary = gens[0]
	var g2: Dictionary = gens[1]
	var me_cs := Pilots.session_callsign()
	var date := Time.get_date_string_from_system()
	# this account's last pilot, dead before the current one enlisted (their news isn't the current pilot's)
	var old := {"id": "p-old-viper", "name": "HIROSE", "callsign": "VIPER", "rank": "1ST LT.", "mission": "OPERATION: LASERJAGD",
		"cause": "Ejected, then eaten alive on foot", "date": date, "partner": "kagari",
		"squad": [{"name": "VIPER", "key": "", "human": true, "alive": false}, {"name": "KAGARI", "key": "kagari", "human": false, "alive": true}]}
	note_past_pilot(old)
	if not Pilots.me.has(SEEN):
		Pilots.me[SEEN] = []
	(Pilots.me[SEEN] as Array).append(old["id"])
	Pilots.memorialise(old)
	var sq1 := [{"name": me_cs, "key": "", "human": true, "alive": true}, {"name": "KAGARI", "key": "kagari", "human": false, "alive": true},
		{"name": String(g1["callsign"]), "key": PilotGen.chat_id(g1), "human": false, "alive": false},
		{"name": String(g2["callsign"]), "key": PilotGen.chat_id(g2), "human": false, "alive": true}]
	var e1 := PilotGen.kia(g1, "Laser strike", "OPERATION: LASERJAGD", sq1)
	var hz := {}
	for m in PilotGen.living():
		if String(m.get("zero", "")) == "hayabusa":
			hz = m
	var sq2 := [{"name": me_cs, "key": "", "human": true, "alive": true}, {"name": "KAGARI", "key": "kagari", "human": false, "alive": true},
		{"name": "TSUKIKAGE", "key": "tsukikage", "human": false, "alive": true}, {"name": "HAYABUSA", "key": "hayabusa", "human": false, "alive": false}]
	var e2 := PilotGen.kia(hz, "Grappler-class", "OPERATION: THREE NESTS", sq2) if not hz.is_empty() else {}
	Pilots.strike_from_roll({"id": "p-exec-crow", "name": "TANAKA", "callsign": "CROW", "rank": "2ND LT.", "mission": "OPERATION: LASERJAGD", "date": date,
		"squad": [{"name": "CROW", "key": "", "human": true, "alive": false}, {"name": String(g2["callsign"]), "key": PilotGen.chat_id(g2), "human": false, "alive": true}]})
	if canon:
		LoungeCast.record_flown()
	Pilots.save_server()
	return {"g1": g1, "g2": g2, "e1": e1, "e2": e2}


static func test_steps(L) -> Array:
	var t := [0.0]
	var s := []
	var at := func(dt: float, f: Callable): t[0] += dt; s.append([t[0], f])
	var ok := func(what: String, cond: bool): print("FALLEN TEST %s: %s" % ["PASS" if cond else "FAIL", what])
	var box := {}
	var mem := func(cid: String) -> String:
		var m := CharMemory.load_mem(cid)
		return "\n".join(m["events"])
	at.call(0.6, func():
		ok.call("test saves only (%s, %s)" % [Pilots.SERVER_FILE, CharMemory.root()], Pilots.SERVER_FILE.contains("test_") and CharMemory.root().contains("test_"))
		Pilots.create("SAKURA", "BLOSSOM", Chibi.default_look())
		L._close_panel(); L._enter()
		var sd := seed_test(false)
		box.merge(sd)
		var g1: Dictionary = sd["g1"]
		var g2: Dictionary = sd["g2"]
		var recs := records()
		LogBatch.out("FALLEN TEST records: %s" % str(recs.map(func(d): return "%s/%s/%s squad %d" % [d["callsign"], d["kind"], d["key"], (d["squad"] as Array).size()])))
		ok.call("4 death records (gen KIA, Zero KIA, the old pilot, the execution)", recs.size() == 4)
		var r1 := recs.filter(func(d): return d["key"] == PilotGen.chat_id(g1))
		ok.call("the generated pilot's record: KIA, the squad of 4 with who survived", r1.size() == 1 and (r1[0]["squad"] as Array).size() == 4
			and (r1[0]["squad"] as Array).filter(func(r): return not r["alive"]).size() == 1 and r1[0]["cause"] == "Laser strike")
		ok.call("the execution's record: kind executed, not on the wall", recs.any(func(d): return d["id"] == "p-exec-crow" and d["kind"] == "executed")
			and not (Pilots.server["hall"] as Array).any(func(h): return h.get("id", "") == "p-exec-crow"))
		ok.call("the old pilot's record keeps their partner (kagari)", recs.any(func(d): return d["id"] == "p-old-viper" and d["partner"] == "kagari"))
		ok.call("the hall entries carry no squad", not (Pilots.server["hall"] as Array).any(func(h): return h.has("squad")))
		var k := mem.call("kagari") as String
		LogBatch.out("FALLEN TEST kagari's memory:\n" + k)
		ok.call("Kagari: the generated pilot died beside her, with the others named", k.contains("died beside you on OPERATION: LASERJAGD") and k.contains("With you: BLOSSOM") and k.contains(String(g2["callsign"])))
		ok.call("Kagari: Hayabusa died beside her on THREE NESTS", k.contains("Hayabusa") and k.contains("died beside you on OPERATION: THREE NESTS"))
		ok.call("Kagari: heard of the execution", k.contains("court-martialled") and k.contains("CROW"))
		ok.call("Kagari: nothing of the old pilot in this pilot's memory (a stranger's news)", not k.contains("VIPER"))
		var ts := mem.call("tsukikage") as String
		ok.call("Tsukikage: heard the generated pilot didn't come back", ts.contains("You heard") and ts.contains("didn't come back from OPERATION: LASERJAGD"))
		var g2m := mem.call(PilotGen.chat_id(g2)) as String
		LogBatch.out("FALLEN TEST %s's memory:\n%s" % [g2["callsign"], g2m])
		ok.call("the surviving generated pilot: died beside you + flew with the executed", g2m.contains("died beside you") and g2m.contains("You flew OPERATION: LASERJAGD with Tanaka"))
		ok.call("Kurenai heard them all", (mem.call("kurenai") as String).count("You heard") >= 2)
		ok.call("no memory file for the dead (Hayabusa)", not FileAccess.file_exists(CharMemory.path("hayabusa")))
		var b0 := prompt_block("kagari")
		ok.call("before FIREFLIES is flown: no Hotaru Flight in the block (no spoilers)", not b0.contains("FIREFLIES") and not b0.contains("HOTARU"))
		LoungeCast.record_flown()
		ok.call("FIREFLIES' canon dead on the record (8, kind canon)", records().filter(func(d): return d["kind"] == "canon").size() == 8)
		ok.call("no memory notes for the canon dead", not (mem.call("kagari") as String).contains("HOTARU")))
	at.call(1.0, func():
		var cc: CharChat = L._open_char_chat("kagari", "Hm? Oh. Hey.", null)
		var sp := cc.system_prompt() if cc != null else ""
		var i := sp.find("THE FALLEN")
		var blk := sp.substr(i, sp.find("\n\n", i) - i) if i >= 0 else ""
		LogBatch.out("FALLEN TEST Kagari's block (%d chars):\n%s" % [blk.length(), blk])
		var facts := blk.get_slice("\nNOTE:", 0)
		ok.call("the system prompt has THE FALLEN", i >= 0)
		ok.call("the generated pilot listed, marked as flown with", blk.contains(String((box["g1"] as Dictionary)["callsign"]) + "\" (LASERJAGD, laser strike) [you were there]"))
		ok.call("Hayabusa marked: flew with, wing sister", blk.contains("HAYABUSA") and blk.contains("your wing sister"))
		ok.call("the executed: struck from the roll, no honour", blk.contains("STRUCK FROM THE ROLL") and blk.contains("CROW") and blk.contains("no honour"))
		ok.call("Hotaru Flight's canon dead (after FIREFLIES)", blk.contains("FIREFLIES: Hotaru Flight, all 8"))
		ok.call("the hall's count (%d)" % (Pilots.server["hall"] as Array).size(), blk.contains("%d on the Hall of Heroes" % (Pilots.server["hall"] as Array).size()))
		ok.call("the predecessor: VIPER fell, this pilot is someone else; the one she was seeing", blk.contains("NOTE: Hirose \"VIPER\" fell") and blk.contains("that grief is yours"))
		ok.call("the old pilot marked as the one she was seeing in the list", blk.contains("VIPER\" (LASERJAGD, ejected, then eaten alive on foot) [you were seeing them; you were there]"))
		ok.call("the rule line", blk.contains("never flippantly"))
		ok.call("the facts within the cap (%d <= %d)" % [facts.length(), CAP], facts.length() <= CAP)
		ok.call("the whole block under 1200 chars (%d)" % blk.length(), blk.length() < 1200)
		# a long war: 20 more on the wall; still the latest RECENT at most, the facts within the cap, the canon and struck lines kept
		var hall0: Array = (Pilots.server["hall"] as Array).duplicate()
		for n in 20:
			(Pilots.server["hall"] as Array).push_front({"id": "fill-%d" % n, "name": "PILOT %d" % n, "callsign": "FILL%d" % n, "mission": "OPERATION: LASERJAGD", "cause": "Tank-class"})
		var big := prompt_block("kagari")
		var bf := big.get_slice("\nNOTE:", 0)
		var lines := bf.split("\n").size() - 1
		LogBatch.out("FALLEN TEST a long war (%d facts chars):\n%s" % [bf.length(), bf])
		ok.call("a long war: %d lines listed (<= %d), facts %d <= %d, FIREFLIES and the struck kept" % [lines, RECENT + 2, bf.length(), CAP],
			lines <= RECENT + 2 and bf.length() <= CAP and bf.contains("FIREFLIES") and bf.contains("STRUCK") and bf.contains("FILL19") and big.contains("31 on the Hall of Heroes"))
		ok.call("a long war: her own dead kept as 'earlier' (Hayabusa)", bf.contains("- earlier: Hayabusa \"HAYABUSA\""))
		Pilots.server["hall"] = hall0
		var tb := prompt_block("tsukikage")
		ok.call("Tsukikage: Hayabusa marked as her wing sister", tb.contains("your wing sister"))
		ok.call("Tsukikage: no 'the one you were seeing'", not tb.contains("the one you were seeing"))
		var kb := prompt_block("kurenai")
		ok.call("Kurenai: one of her wing", kb.contains("one of your wing"))
		L._close_panel())
	at.call(0.8, func():
		# a new pilot: the old news isn't theirs (no notes); then a client's copy of the host's record brings a fresh death
		var before := all_ids().size()
		Pilots.create("NEWBIE", "ROOK", Chibi.default_look())
		ok.call("a new pilot starts with every record seen (%d)" % before, (Pilots.me[SEEN] as Array).size() == before)
		ok.call("and no memory files", not FileAccess.file_exists(CharMemory.path("kagari")))
		var old := Pilots.server.duplicate(true)
		var d := {"id": "p-client-news", "name": "MORI", "callsign": "HAWK", "rank": "2ND LT.", "who": "human", "key": "", "kind": "kia",
			"mission": "OPERATION: LASERJAGD", "cause": "Laser strike", "date": Time.get_date_string_from_system(),
			"squad": [{"name": "HAWK", "key": "", "human": true, "alive": false}, {"name": "TSUKIKAGE", "key": "tsukikage", "human": false, "alive": true}], "partner": ""}
		(Pilots.server[KEY] as Array).push_front(d)
		Pilots.server_synced(old)
		ok.call("a synced record: Kagari heard (the new pilot's memory)", (mem.call("kagari") as String).contains("You heard Mori \"HAWK\" didn't come back"))
		ok.call("a synced record: Tsukikage was there", (mem.call("tsukikage") as String).contains("Mori \"HAWK\" died beside you"))
		LogBatch.out("FALLEN TEST done"))
	at.call(0.5, func(): L.get_tree().quit())
	return s
