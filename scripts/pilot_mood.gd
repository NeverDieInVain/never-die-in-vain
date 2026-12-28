class_name PilotMood
extends RefCounted
## Roster pilots' MOODS (temporary) and EARNED TRAITS (for good), the Developer 2026-10-20: "if someone's
## boyfriend died recently (within 3 sorties) they are bummed out, eventually return to normal, maybe get a
## new permanent personality trait (sombre, depressed). If you and a pilot date for several missions, they
## may get a new personality trait reflecting how happy they are now."
##
## Who: the roster's members (PilotGen: the generated pilots and Zero wing, chat ids "gen:<id>" /
## "kagari"...). Kept on the member in the server record (the host's, synced to clients with it), so it
## persists with the pilot and every machine sees the same:
##   m["mood"]   = [{k (event kind), src (what caused it: "death:<key or callsign>", "win:<n>"...), at (the
##                  base's sortie count then: SortiesFlown.seq), who, why, rolled (its trait roll done)}]
##   m["traits"] = [{id, cause ("lost HAYABUSA"), n (sortie), date}]
## Rules (data/pilot_moods.json):
##   * EVENTS push the mood: grief (their partner died), loss (a squadmate, a Zero wing sister or a friend:
##     FRIEND_SORTIES flown together), survivor (the only one back), shaken (a narrow escape: someone died
##     beside them, or they ejected and walked out), win (VICTORY: everyone home), and being dated (live,
##     from the romance claims: no decay while it lasts).
##   * A push holds full for `hold` sorties, then fades linearly over `fade` more (the base's sorties: the
##     history's count). A partner's death: GRIEVING for about 3 sorties, then SUBDUED, then themselves.
##   * The strongest push is the mood (its label: the UI word, the prompt's tone, the canned lines' pick and
##     face, the dating receptiveness: RomanceGen.profile's "open").
##   * TRAITS: when a push with a roll (grief, loss, survivor) has held its time, a seeded roll (the roster
##     seed, the pilot, the cause: the same save always comes out the same) may grant one of its traits,
##     recorded with the cause; repeated losses (count in window) may make them reckless or hardened; dating
##     the player at 4 and 8 sorties flown together (still dating) may make them warmer, hopeful, protective
##     or devoted. At most max_traits, no repeats. Traits feed the chat prompt and RomanceGen's profile.
## Host only writes (on_death: Fallen.record; on_sortie: SortiesFlown.append); everyone reads.

const DATA := "res://data/pilot_moods.json"
const FRIEND_SORTIES := 3
const MAX_PUSHES := 12
static var _data := {}
static var force_all := false  # (tests: every trait roll grants)


static func data() -> Dictionary:
	if _data.is_empty():
		var d = Mods.read_json(DATA)
		_data = d if d is Dictionary else {"events": {}, "labels": {}, "traits": {}, "lines": {}}
	return _data


## The living roster member behind a chat id ({} = not a roster pilot: Kurenai, the Hotaru cast...).
static func member_of(cid: String) -> Dictionary:
	if cid == "":
		return {}
	for m in PilotGen.living():
		if PilotGen.chat_id(m) == cid:
			return m
	return {}


static func _ev(k: String) -> Dictionary:
	return (data().get("events", {}) as Dictionary).get(k, {})


static func _now() -> int:
	return SortiesFlown.seq()


# --- the mood ---

## How much a push weighs now (its v, full while it holds, then fading to 0).
static func contrib(p: Dictionary, now := -1) -> float:
	if now < 0:
		now = _now()
	var ev := _ev(String(p.get("k", "")))
	var v := float(ev.get("v", 0.0))
	var age := now - int(p.get("at", now))
	var hold := int(ev.get("hold", 0))
	if age <= hold:
		return v
	return v * maxf(0.0, 1.0 - float(age - hold) / float(int(ev.get("fade", 1)) + 1))


## A push (host): once per cause (src); the oldest spent ones make room.
static func push(m: Dictionary, k: String, src: String, who := "", why := "", card := "") -> bool:
	if m.is_empty() or _ev(k).is_empty():
		return false
	var ps: Array = m.get("mood", []) if m.get("mood") is Array else []
	for p in ps:
		if String(p.get("src", "")) == src and String(p.get("k", "")) == k:
			return false
	var now := _now()
	ps = ps.filter(func(p): return absf(contrib(p, now)) > 0.001 or (not bool(p.get("rolled", false)) and _ev(String(p["k"])).has("roll")))
	ps.append({"k": k, "src": src.substr(0, 64), "at": now, "who": who.substr(0, 24), "why": why.substr(0, 80), "card": card.substr(0, 60)})
	while ps.size() > MAX_PUSHES:
		ps.pop_front()
	m["mood"] = ps
	LogBatch.out("MOOD push %s: %s (%s) at sortie %d -> %s" % [PilotGen.chat_id(m), k, why, now, state(m)["label"]])
	return true


## Is this pilot dating anyone (a romance claim in "dating")? Their partner's callsign, else "".
static func dating_with(m: Dictionary) -> String:
	var cid := PilotGen.chat_id(m)
	var claims: Dictionary = (Pilots.server.get("romance", {}) as Dictionary).get("claims", {}) if Pilots.server.get("romance") is Dictionary else {}
	var c: Dictionary = claims.get(cid, {}) if claims.get(cid) is Dictionary else {}
	if String(c.get("state", "")) == "dating" and not CustomPilots.no_dating(cid):
		for h in Pilots.server.get("hall", []):
			if h is Dictionary and String(h.get("id", "")) == String(c.get("pilot", "")):
				return ""
		return String(c.get("callsign", "someone"))
	return ""


## The mood now: {label ("" = their usual self), word, v, kind, why, who, face, colour}.
static func state(m: Dictionary) -> Dictionary:
	var out := {"label": "", "word": "", "v": 0.0, "kind": "", "why": "", "card": "", "who": "", "face": "neutral", "colour": ""}
	if m.is_empty():
		return out
	var now := _now()
	var best := {}
	var best_v := 0.0
	var total := 0.0
	for p in (m.get("mood", []) if m.get("mood") is Array else []):
		var c := contrib(p, now)
		total += c
		if absf(c) > absf(best_v):
			best_v = c
			best = p
	var dw := dating_with(m)
	if dw != "":
		var dv := float(_ev("dating").get("v", 0.5))
		total += dv
		if dv > absf(best_v):
			best_v = dv
			best = {"k": "dating", "who": dw, "why": "seeing %s" % dw, "card": "seeing %s" % dw}
	out["v"] = total
	if absf(best_v) < 0.15:
		return out
	var k := String(best.get("k", ""))
	var label := ""
	match k:
		"grief":
			label = "grieving" if best_v <= -0.8 else "subdued"
		"loss":
			label = "sad" if best_v <= -0.3 else "subdued"
		"survivor":
			label = "haunted" if best_v <= -0.5 else "subdued"
		"shaken":
			label = "shaken"
		"heartbreak":
			label = "hurt" if best_v <= -0.3 else "subdued"
		"win":
			label = "buoyant"
		"dating":
			label = "happy"
	var ld: Dictionary = (data().get("labels", {}) as Dictionary).get(label, {})
	out.merge({"label": label, "word": String(ld.get("word", label.to_upper())), "kind": k, "why": String(best.get("why", "")), "who": String(best.get("who", "")),
		"card": String(best.get("card", "")) if String(best.get("card", "")) != "" else String(best.get("why", "")),
		"face": String(ld.get("face", "neutral")), "colour": String(ld.get("colour", ""))}, true)
	return out


static func state_of(cid: String) -> Dictionary:
	return state(member_of(cid))


## The callsigns / keys of partners this pilot lost (their grief pushes).
static func partner_dead_keys(cid: String) -> Dictionary:
	var out := {}
	var m := member_of(cid)
	for p in (m.get("mood", []) if m.get("mood") is Array else []):
		if String(p.get("k", "")) == "grief":
			out[String(p.get("who", ""))] = true
			out[String(p.get("src", "")).trim_prefix("death:")] = true
	for t in m.get("traits", []):
		if t is Dictionary and String(t.get("partner", "")) != "":
			out[String(t["partner"])] = true
	for w in (m.get("partners_lost", []) if m.get("partners_lost") is Array else []):
		out[String(w)] = true
	return out


## The callsign a roster pilot goes by in the record's rows (Zero wing: KAGARI; a generated pilot: PEPE).
static func callsign_of(m: Dictionary) -> String:
	return String(Romance.NAMES.get(String(m.get("zero", "")), "")).to_upper() if m.has("zero") else String(m.get("callsign", ""))


# --- events (host) ---

## A death on the record (Fallen.record, host / solo): the dead's partner grieves; those who flew with
## them, a Zero wing sister, a close friend (FRIEND_SORTIES flown together) are sad. Canon deaths: nobody.
static func on_death(rec: Dictionary) -> void:
	if Net.role == "client" or String(rec.get("kind", "")) == "canon":
		return
	var dk := String(rec.get("key", ""))
	var cs := String(rec.get("callsign", ""))
	if cs == "":
		cs = String(rec.get("name", "?"))
	var who := cs.to_upper() if String(rec.get("who", "")) != "zero" else String(Romance.NAMES.get(dk, cs)).to_upper()
	var src := "death:" + (dk if dk != "" else cs.to_upper())
	var mission := SortiesFlown.short(String(rec.get("mission", "")))
	var executed := String(rec.get("kind", "")) == "executed"
	var changed := false
	for m in PilotGen.living():
		var cid := PilotGen.chat_id(m)
		if cid == dk:
			continue
		if String(rec.get("partner", "")) == cid:
			changed = push(m, "grief", src, who, "lost %s, %s, on %s" % [who, "executed" if executed else "the one you were seeing", mission],
				"lost %s (%s), %s" % [who, "partner, executed" if executed else "partner", mission]) or changed
			var pl: Array = m.get("partners_lost", []) if m.get("partners_lost") is Array else []
			if not who in pl:
				pl.append(who)  # (for good: the mood fades, the memory of who they lost doesn't)
			m["partners_lost"] = pl.slice(-5)
			continue
		if executed:
			continue
		var why := ""
		for r in rec.get("squad", []):
			if r is Dictionary and String(r.get("key", "")) == cid:
				why = "%s died beside you on %s" % [who, mission]
		if why == "" and m.has("zero") and dk in Pilots.ZERO_WING:
			why = "lost %s, your wing sister" % who
		if why == "" and SortiesFlown.together(cid, dk, cs.to_upper()) >= FRIEND_SORTIES:
			why = "lost %s, a friend" % who
		if why != "":
			changed = push(m, "loss", src, who, why, "lost %s, %s" % [who, mission]) or changed
	if changed:
		Pilots.save_server()


## A sortie on the record (SortiesFlown.append, host): those who flew it and came home feel it (a win, a
## narrow escape, the only one back); their losses (if Fallen.record hasn't already); the dating count;
## then everyone's held pushes roll for a trait.
static func on_sortie(e: Dictionary) -> void:
	if Net.role == "client":
		return
	var n := int(e.get("n", 0))
	var flew: Array = e.get("flew", [])
	var dead: Array = e.get("dead", [])
	var mission := SortiesFlown.short(String(e.get("mission", "")))
	var alive_n := flew.filter(func(f): return bool(f.get("alive", true))).size()
	for f in flew:
		var m := member_of(String(f.get("key", "")))
		if m.is_empty() or not bool(f.get("alive", true)):
			continue
		var cid := String(f["key"])
		for d in dead:
			var dsrc := "death:" + (String(d.get("key", "")) if String(d.get("key", "")) != "" else String(d.get("cs", "")).to_upper())
			if not _has_src(m, dsrc):
				push(m, "loss", dsrc, String(d.get("cs", "")), "%s died beside you on %s" % [String(d.get("cs", "")), mission], "lost %s, %s" % [String(d.get("cs", "")), mission])
		if flew.size() >= 3 and alive_n == 1 and not dead.is_empty():
			push(m, "survivor", "survivor:%d" % n, "", "the only one back from %s" % mission, "only one back, %s" % mission)
		elif not dead.is_empty() or bool(f.get("ej", false)):
			push(m, "shaken", "close:%d" % n, "", ("you ejected and walked out on %s" % mission) if bool(f.get("ej", false)) else "%s on %s" % ["lost %s" % ", ".join(dead.map(func(d): return String(d.get("cs", "")))), mission],
				("ejected, %s" % mission) if bool(f.get("ej", false)) else "close call, %s" % mission)
		elif String(e.get("grade", "")) == MissionStatus.VICTORY:
			push(m, "win", "win:%d" % n, "", "%s, everyone home" % mission, "%s, everyone home" % mission)
	_dating_count(e)
	for m in PilotGen.living():
		_roll_held(m, n)
		_roll_repeat(m, n)


static func _has_src(m: Dictionary, src: String) -> bool:
	return (m.get("mood", []) if m.get("mood") is Array else []).any(func(p): return String(p.get("src", "")) == src)


## Dating the player: each sortie both flew and came home counts (the claim's "flown_dating"); at the
## dating_trait counts, a roll for a happier trait.
static func _dating_count(e: Dictionary) -> void:
	var claims: Dictionary = (Pilots.server.get("romance", {}) as Dictionary).get("claims", {}) if Pilots.server.get("romance") is Dictionary else {}
	var dt: Dictionary = data().get("dating_trait", {})
	for cid in claims:
		var c: Dictionary = claims[cid]
		if String(c.get("state", "")) != "dating":
			continue
		var fl: Array = e.get("flew", [])
		var her: bool = fl.any(func(f): return String(f.get("key", "")) == String(cid) and bool(f.get("alive", true)))
		var them: bool = fl.any(func(f): return bool(f.get("human", false)) and bool(f.get("alive", true)) and String(f.get("cs", "")).to_upper() == String(c.get("callsign", "")).to_upper())
		if not (her and them):
			continue
		c["flown_dating"] = int(c.get("flown_dating", 0)) + 1
		var k := int(c["flown_dating"])
		LogBatch.out("MOOD dating %s with %s: %d sorties flown together while dating" % [cid, c.get("callsign", ""), k])
		if k in (dt.get("at", [4, 8]) as Array).map(func(x): return int(x)):
			var m := member_of(String(cid))
			_roll(m, "dating:%s:%d" % [c.get("pilot", ""), k], float(dt.get("chance", 0.5)), dt.get("traits", []),
				"dating %s, %d sorties together" % [String(c.get("callsign", "")), k], int(e.get("n", 0)))


static func _rng(parts: Array) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = hash("|".join(parts.map(func(x): return str(x)))) & 0x7fffffffffffffff
	return r


## A push has held its time: its trait roll (once).
static func _roll_held(m: Dictionary, n: int) -> void:
	for p in (m.get("mood", []) if m.get("mood") is Array else []):
		var ev := _ev(String(p.get("k", "")))
		if bool(p.get("rolled", false)) or not ev.has("roll") or n - int(p.get("at", n)) < int(ev.get("hold", 0)):
			continue
		p["rolled"] = true
		var r: Dictionary = ev["roll"]
		var cause := String(p.get("why", "")).get_slice(",", 0) if String(p.get("k", "")) != "survivor" else String(p.get("why", ""))
		var t := _roll(m, String(p.get("src", "")), float(r.get("chance", 0.0)), r.get("traits", []), cause, int(p.get("at", n)))
		if t != "" and String(p.get("k", "")) == "grief":
			(m["traits"] as Array)[-1]["partner"] = String(p.get("who", ""))


## Repeated losses (`count` loss / grief pushes inside `window` sorties): a roll for reckless / hardened.
static func _roll_repeat(m: Dictionary, n: int) -> void:
	var rl: Dictionary = data().get("repeat_losses", {})
	var win := int(rl.get("window", 6))
	var hits: Array = (m.get("mood", []) if m.get("mood") is Array else []).filter(func(p): return String(p.get("k", "")) in ["loss", "grief"] and n - int(p.get("at", 0)) < win)
	if hits.size() < int(rl.get("count", 3)) or n - int(m.get("repeat_at", -999)) < win:
		return
	m["repeat_at"] = n
	_roll(m, "repeat:%d" % n, float(rl.get("chance", 0.35)), rl.get("traits", []), "%d losses in %d sorties" % [hits.size(), win], n)


## The seeded roll: chance, then one of `pool` not already theirs. Returns the trait id ("" = none).
static func _roll(m: Dictionary, src: String, chance: float, pool: Array, cause: String, n: int) -> String:
	if m.is_empty():
		return ""
	var have: Array = (m.get("traits", []) if m.get("traits") is Array else []).map(func(t): return String(t.get("id", "")))
	var rng := _rng([PilotGen.roster().get("seed", 0), m.get("id", ""), src, "trait"])
	var x := rng.randf()
	var forced := _forced()
	var free := pool.filter(func(t): return not String(t) in have)
	var ok := (x < chance or forced != "" or force_all) and not free.is_empty() and have.size() < int(data().get("max_traits", 3))
	var pick := ""
	if ok:
		pick = forced if forced in free else String(free[rng.randi() % free.size()])
		grant(m, pick, cause, n)
	LogBatch.out("MOOD trait roll %s (%s): roll %.2f vs %.2f -> %s" % [PilotGen.chat_id(m), cause, x, chance, pick if pick != "" else "nothing"])
	return pick


## Tests: --mood-force-trait=<id> (test saves only) makes every roll grant (that trait if it's in the pool).
static func _forced() -> String:
	if not Pilots._testing:
		return ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--mood-force-trait="):
			return a.substr(19)
	return ""


static func grant(m: Dictionary, id: String, cause: String, n: int) -> void:
	if not m.get("traits") is Array:
		m["traits"] = []
	(m["traits"] as Array).append({"id": id, "cause": cause.substr(0, 60), "n": n, "date": Time.get_date_string_from_system()})
	LogBatch.out("MOOD TRAIT %s earned %s: %s, sortie %d" % [PilotGen.chat_id(m), id.to_upper(), cause, n])


static func traits_of(cid: String) -> Array:
	var m := member_of(cid)
	return m.get("traits", []) if m.get("traits") is Array else []


static func trait_def(id: String) -> Dictionary:
	return (data().get("traits", {}) as Dictionary).get(id, {})


## "SOMBRE: lost HAYABUSA, sortie 14" (the pilot card).
static func trait_line(t: Dictionary) -> String:
	return "%s: %s, sortie %d" % [String(trait_def(String(t.get("id", ""))).get("label", String(t.get("id", "")).to_upper())), String(t.get("cause", "")), int(t.get("n", 0))]


# --- what it changes ---

## Why this pilot can't be asked out right now (data/pilot_moods.json "no_ask"): the mood's label
## ("grieving"), or "" (they can).
static func ask_blocked(cid: String) -> String:
	var lab := String(state_of(cid)["label"])
	return lab if lab != "" and (data().get("no_ask", {}) as Dictionary).has(lab) else ""


## The greyed ask-out button's text: "Not now: she's grieving (lost KESTREL)".
static func no_ask_text(cid: String) -> String:
	var lab := ask_blocked(cid)
	var na: Dictionary = (data().get("no_ask", {}) as Dictionary).get(lab, {})
	return _fill_no_ask(String(na.get("button", "Not now")), cid)


## A typed ask-out while they're grieving: an in-character deflection, "[face] text" (no roll).
static func deflect_line(cid: String) -> String:
	var na: Dictionary = (data().get("no_ask", {}) as Dictionary).get(ask_blocked(cid), {})
	var ls: Array = na.get("deflect", [])
	if ls.is_empty():
		return "[sad] ...Not now."
	return _fill_no_ask(String(ls[randi() % ls.size()]), cid)


static func _fill_no_ask(t: String, cid: String) -> String:
	var p := RomanceGen.pron(cid)
	var st := state_of(cid)
	var who := String(st["who"]) if String(st["who"]) != "" else "someone"
	return t.replace("{theyre}", "%s's" % p["they"] if p["they"] != "they" else "they're").replace("{who}", who.capitalize() if t.begins_with("[") else who)

## Dating: how much the mood and the earned traits add to (or take from) their openness (RomanceGen.profile).
static func romance_open(cid: String) -> float:
	var m := member_of(cid)
	if m.is_empty():
		return 0.0
	var st := state(m)
	var o := 0.0
	if st["label"] != "" and st["label"] != "happy":
		o += float((data().get("labels", {}) as Dictionary).get(st["label"], {}).get("open", 0.0))
	for t in traits_of(cid):
		o += float(trait_def(String(t.get("id", ""))).get("open", 0.0))
	return o


## What they value in a partner now (an earned trait may change it: RomanceGen.compat), "" = their temper's.
static func values_of(cid: String) -> String:
	var v := ""
	for t in traits_of(cid):
		var tv := String(trait_def(String(t.get("id", ""))).get("values", ""))
		if tv != "":
			v = tv
	return v


## The chat prompt's block ("" for anyone without a mood or traits): the tone to take, never named as a "mood".
static func prompt_block(cid: String) -> String:
	var m := member_of(cid)
	if m.is_empty():
		return ""
	var out := PackedStringArray()
	var st := state(m)
	if st["label"] != "":
		var ld: Dictionary = (data().get("labels", {}) as Dictionary).get(st["label"], {})
		out.append("- RIGHT NOW: " + String(ld.get("tone", "")).replace("{why}", String(st["why"])))
	for t in traits_of(cid):
		var td := trait_def(String(t.get("id", "")))
		out.append("- WHO YOU'VE BECOME (since sortie %d: %s): %s" % [int(t.get("n", 0)), String(t.get("cause", "")), String(td.get("say", ""))])
	if ask_blocked(cid) != "":
		out.append("- If the pilot flirts or asks you out right now, put it aside gently, in your own words: you're grieving and there's no room for it. Never cruel to them.")
	if out.is_empty():
		return ""
	return ("YOUR STATE OF MIND (the game tracks it; let it colour your tone and what you talk about, never call it a 'mood' or 'trait', "
		+ "and it never makes you cruel to the pilot):\n" + "\n".join(out))


## A canned line (no AI key) for a roster pilot: their mood's, a death they knew, an earned trait's, a
## recent event, or their temper's generic lounge talk; "[face] text" filled in. "" = not a roster pilot.
static func canned_line(cid: String, rng: RandomNumberGenerator = null) -> String:
	var m := member_of(cid)
	if m.is_empty():
		return ""
	if rng == null:
		rng = RandomNumberGenerator.new()
		rng.randomize()
	var L: Dictionary = data().get("lines", {})
	var st := state(m)
	var rd := SortiesFlown.recent_death_for(cid)
	var fills := {"you": String(Pilots.session_callsign() if Pilots.has_pilot() else "pilot").capitalize(), "dead": String(rd.get("dead", st.get("who", "them"))).capitalize(),
		"mission": String(rd.get("mission", "the last sortie")), "cause": DeathCause.hall(String(rd.get("cause", ""))), "event": ""}
	if st["kind"] in ["grief", "loss", "survivor"] and String(st["who"]) != "":
		fills["dead"] = String(st["who"]).capitalize()
	var last := SortiesFlown.flown_by(cid, 1)
	if not last.is_empty():
		var ev: Array = last[0].get("events", [])
		if not ev.is_empty():
			fills["event"] = String(ev[rng.randi() % ev.size()])
		if not rd.has("mission"):
			fills["mission"] = SortiesFlown.short(String(last[0].get("mission", "")))
	var pools := []  # [weight, lines]
	var mood_lines: Array = (L.get("mood", {}) as Dictionary).get(st["label"], [])
	if not mood_lines.is_empty():
		pools.append([6.0 if st["label"] in ["grieving", "haunted"] else 3.0, mood_lines])
	if not rd.is_empty() and st["label"] != "grieving":
		pools.append([1.5, L.get("death", [])])
	var tl := []
	for t in traits_of(cid):
		tl += (L.get("trait", {}) as Dictionary).get(String(t.get("id", "")), [])
	if not tl.is_empty():
		pools.append([1.5, tl])
	if String(fills["event"]) != "":
		pools.append([0.8, L.get("event", [])])
	pools.append([3.0 if st["label"] != "grieving" else 0.5, (L.get("generic", {}) as Dictionary).get(String(m.get("pers", "steady")), [])])
	var tot := 0.0
	for p in pools:
		if not (p[1] as Array).is_empty():
			tot += float(p[0])
	var x := rng.randf() * tot
	var lines: Array = []
	for p in pools:
		if (p[1] as Array).is_empty():
			continue
		x -= float(p[0])
		if x <= 0.0:
			lines = p[1]
			break
	if lines.is_empty():
		return ""
	var t := String(lines[rng.randi() % lines.size()])
	for k in fills:
		t = t.replace("{%s}" % k, String(fills[k]))
	t = t.replace(". .", ".").replace("  ", " ")
	if not t.begins_with("["):
		t = "[%s] %s" % [st["face"], t]
	return t


## The roster pilot's greeting picks (LoungeRoster._talk / CharChat.open): a mood line now and then when
## they're not themselves, else their usual greetings.
static func greet_lines(cid: String, usual: Array) -> Array:
	var own := CustomPilots.greets(cid)  # (a player's own character with a background)
	if not own.is_empty():
		return own
	var st := state_of(cid)
	if st["label"] in ["grieving", "haunted", "sad", "shaken", "happy"]:
		var ml: Array = ((data().get("lines", {}) as Dictionary).get("mood", {}) as Dictionary).get(st["label"], [])
		var out := []
		for l in ml.slice(0, 4):
			if not String(l).contains("{"):
				out.append(String(l).get_slice("] ", 1) if String(l).begins_with("[") else String(l))
		if not out.is_empty():
			return out if st["label"] in ["grieving", "haunted"] else out + usual
	return usual
