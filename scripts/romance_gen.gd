class_name RomanceGen
extends RefCounted
## Dating the GENERATED pilots (the roster's recruits, chat id "gen:<id>"; scripts/pilot_gen.gd), any
## gender either way (the Developer 2026-10-19: "extend dating to them (F, M, F, F)"). The flow and the
## records are Zero wing's (scripts/romance.gd: one at a time, the host's claims, the sortie together,
## KIA is gone); what's different is that a generated pilot doesn't always say yes:
##
##   THE GAME DECIDES, the words follow. roll_ask / roll_answer pick the outcome from
##     * who they are (profile): their temper (data/pilot_pool.json personality: hothead, steady,
##       joker, nervous, grim), a seeded heart trait (guarded / warm / romantic / dutiful), their
##       callsign's style; data/romance_gen.json "temper" / "traits";
##     * what you've been through together (affinity, from their memory of you, CharMemory): sorties
##       flown together and both home, Tank-class you shot off their hull, conversations, wingmates
##       lost together;
##     * how well you suit what they value (compat): the hothead likes a pilot who kills (your kills a
##       sortie), the steady one a pilot who comes home (sorties home together, your experience), the
##       joker a talker (conversations), the nervous one a pilot who covers them, the grim one a
##       survivor (your sorties, losses shared);
##     * a seeded "chemistry" between your pilot and them (+-0.2), and a seeded roll per attempt (the
##       same attempt always comes out the same: closing the window and asking again changes nothing).
##   At ASK: fewer than MIN_SORTIES together: "not yet, fly with me more" (the coldest decline outright);
##   otherwise decline / not yet / consider ("let me think about it": answer after a sortie together,
##   both home, as Zero wing's) / rarely an outright yes (4+ sorties, a high score).
##   At the ANSWER (after that sortie): yes or no, weighted by the same score and the sorties together.
##   A no (or not yet) can be retried after COOLDOWN more sorties together, both home.
##
##   THE WORDS: with an AI key (CharChat's own, or the host's relay: AiShare) the chat model writes the
##   pilot's lines for that outcome in their voice (direction(): the outcome is given, never chosen by
##   the model), as [mood] beats that drive the bust; without one, data/romance_gen.json's canned beats
##   per outcome and temper. A reply that contradicts the outcome falls back to the canned beats.
##
##   ASKING IN YOUR OWN WORDS: detect_ask(text) spots an ask-out typed in free chat ("will you go out with
##   me", "be my gf", "date me?", "付き合ってください"...; never "go out on a sortie"), for Zero wing and
##   generated pilots alike: CharChat.submit runs the same flow as the button, your words as the ask
##   line. An ambiguous one ("I like you", "go out with me on patrol") is classified by a tiny LLM call
##   when a key is up (classify), else left to the conversation.
##
## Records: Pilots.me["romance_tries"][cid] = {n, last, at (sorties together then), date}: per pilot,
## so it dies with them like the romance (the cast's memory files the same).
## Tests: --romance-roll=<consider|yes|decline|not_yet> / --romance-answer=<yes|no> force the rolls
## (test saves only), or force_ask / force_answer from a test script.

const DATA := "res://data/romance_gen.json"
const MIN_SORTIES := 2  # sorties flown together (both home) before anything but "not yet" (or a cold no)
const COOLDOWN := {"not_yet": 1, "decline": 2, "answer_no": 3}  # sorties together, both home, before asking again
const OUTCOMES := ["consider", "yes", "decline", "not_yet"]
const MOODS := ["neutral", "happy", "shy", "sad", "annoyed", "surprised", "serious"]
static var _data := {}
static var force_ask := ""  # (tests)
static var force_answer := ""  # (tests)


static func data() -> Dictionary:
	if _data.is_empty():
		var d = Mods.read_json(DATA)
		_data = d if d is Dictionary else {}
	return _data


static func is_gen(cid: String) -> bool:
	return cid.begins_with("gen:")


static func member(cid: String) -> Dictionary:
	return PilotGen.by_id(cid.substr(4)) if is_gen(cid) else {}


## The hall entry of a generated pilot who died ({} if alive / unknown).
static func fallen_entry(cid: String) -> Dictionary:
	if not is_gen(cid):
		return {}
	for h in Pilots.server.get("hall", []):
		if h is Dictionary and String(h.get("id", "")) == cid.substr(4):
			return h
	return {}


# --- pronouns (the pilot's own body; the player's from their look) ---

static func pron_of_body(body: String) -> Dictionary:
	match body:
		"female":
			return {"they": "she", "them": "her", "their": "her", "has": "has", "noun": "woman"}
		"male":
			return {"they": "he", "them": "him", "their": "his", "has": "has", "noun": "man"}
	return {"they": "they", "them": "them", "their": "their", "has": "have", "noun": "person"}


static func pron(cid: String) -> Dictionary:
	if Romance.CANDIDATES.has(cid):
		return pron_of_body("female")
	var m := member(cid)
	if m.is_empty():
		m = fallen_entry(cid)
	return pron_of_body(String((m.get("look", {}) as Dictionary).get("body", "")))


static func player_pron() -> Dictionary:
	return pron_of_body(String((Pilots.me.get("look", {}) as Dictionary).get("body", ""))) if Pilots.has_pilot() else pron_of_body("")


## {they} {them} {their} {has} (and Capitalised / UPPER forms), {name} {NAME}, {you}, {cs}: the pilot's.
static func fill(t: String, cid: String, extra := {}) -> String:
	var p := pron(cid)
	var nm := Romance.name_of(cid)
	var rep := {"{name}": nm, "{NAME}": nm.to_upper(), "{you}": String(Pilots.session_callsign() if Pilots.has_pilot() else "pilot").capitalize(),
		"{cs}": nm}
	for k in ["they", "them", "their", "has"]:
		rep["{%s}" % k] = p[k]
		rep["{%s}" % k.capitalize()] = String(p[k]).capitalize()
		rep["{%s}" % k.to_upper()] = String(p[k]).to_upper()
	for k in extra:
		rep["{%s}" % k] = str(extra[k])
	for k in rep:
		t = t.replace(k, rep[k])
	return t


static func narr(what: String, cid: String, extra := {}) -> String:
	return fill(String((data().get("narr", {}) as Dictionary).get(what, "")), cid, extra)


# --- who they are, and what you've been through ---

static func _rng(parts: Array) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = hash("|".join(parts.map(func(x): return str(x)))) & 0x7fffffffffffffff
	return r


static func profile(cid: String) -> Dictionary:
	var m := member(cid)
	var pers := String(m.get("pers", "steady"))
	var temper: Dictionary = (data().get("temper", {}) as Dictionary).get(pers, {"open": 0.4, "values": "reliability", "flirt": ""})
	var traits: Dictionary = data().get("traits", {})
	var tot := 0.0
	for k in traits:
		tot += float(traits[k].get("w", 1))
	var x := _rng([m.get("id", cid), "heart"]).randf() * tot
	var heart := String(traits.keys()[0]) if not traits.is_empty() else ""
	for k in traits:
		x -= float(traits[k].get("w", 1))
		if x <= 0.0:
			heart = String(k)
			break
	var style := ""
	for c in PilotGen.pool().get("callsigns", []):
		if String(c.get("en", "")) == String(m.get("callsign", "")):
			style = String(c.get("style", ""))
	var open := float(temper.get("open", 0.4)) + float((traits.get(heart, {}) as Dictionary).get("open", 0.0))
	if style == "grim":
		open -= 0.05
	elif style in ["meme", "food"]:
		open += 0.03
	var mo := PilotMood.romance_open(cid)  # (their mood now and their earned traits: a grieving pilot is far less receptive; scripts/pilot_mood.gd)
	open += mo
	var vo := PilotMood.values_of(cid)  # (an earned trait can change what they value: hardened -> survival, protective -> protection)
	return {"pers": pers, "trait": heart, "style": style, "open": open, "values": vo if vo != "" else String(temper.get("values", "reliability")),
		"mood": String(PilotMood.state_of(cid)["label"]), "mood_open": mo}


static func affinity(cid: String) -> Dictionary:
	var c: Dictionary = CharMemory.load_mem(cid)["counters"] if Pilots.has_pilot() else {}
	var a := {"s": int(c.get("sorties_together", 0)), "home": int(c.get("came_home_together", 0)), "cov": int(c.get("you_covered_them", 0)),
		"conv": int(c.get("conversations", 0)), "lost": int(c.get("wingmates_lost_together", 0))}
	a["score"] = mini(a["home"], 8) * 0.07 + mini(a["conv"], 8) * 0.015 + mini(a["cov"], 6) * 0.02 + mini(a["lost"], 3) * 0.03
	return a


## How well the player suits what this pilot values (their record and yours).
static func compat(prof: Dictionary, aff: Dictionary) -> float:
	var sorties := PilotRanks.flown(Pilots.me)  # (every one flown: their kills count them all)
	var aggr := clampf(float(Pilots.me.get("kills", 0)) / maxf(1.0, sorties) / 30.0, 0.0, 1.0)
	var xp := clampf(sorties / 12.0, 0.0, 1.0)
	match String(prof["values"]):
		"aggression":
			return (aggr - 0.4) * 0.35
		"reliability":
			return mini(aff["home"], 6) * 0.03 + xp * 0.08 - (0.05 if aggr > 0.8 else 0.0)
		"talk":
			return mini(aff["conv"], 8) * 0.025
		"protection":
			return mini(aff["cov"], 5) * 0.05
		"survival":
			return xp * 0.15 + mini(aff["lost"], 3) * 0.04 - (0.1 if sorties < 3 else 0.0)
	return 0.0


static func chemistry(cid: String) -> float:
	return (_rng([Pilots.me.get("id", ""), cid, "chem"]).randf() * 2.0 - 1.0) * 0.2


## Everything the rolls read: {score, open, aff, compat, chem, s, prof}.
static func score(cid: String) -> Dictionary:
	var prof := profile(cid)
	var aff := affinity(cid)
	var co := compat(prof, aff)
	var ch := chemistry(cid)
	return {"score": float(prof["open"]) + float(aff["score"]) + co + ch, "open": prof["open"], "aff": aff["score"], "compat": co, "chem": ch,
		"s": int(aff["home"]), "prof": prof, "counters": aff}


# --- the rolls ---

static func tries_of(cid: String) -> Dictionary:
	return (Pilots.me.get("romance_tries", {}) as Dictionary).get(cid, {}) if Pilots.has_pilot() else {}


static func record_try(cid: String, outcome: String) -> void:
	if not Pilots.has_pilot():
		return
	var all: Dictionary = Pilots.me.get("romance_tries", {})
	var t: Dictionary = all.get(cid, {})
	all[cid] = {"n": int(t.get("n", 0)) + (0 if outcome in ["yes_after", "answer_no"] else 1), "last": outcome,
		"at": int(affinity(cid)["home"]), "date": Time.get_date_string_from_system()}
	Pilots.me["romance_tries"] = all
	Pilots.save_pilot()


## Sorties together (both home) still needed before you may ask again (0 = you may).
static func cooldown_left(cid: String) -> int:
	var t := tries_of(cid)
	var last := String(t.get("last", ""))
	if not COOLDOWN.has(last):
		return 0
	return maxi(0, int(COOLDOWN[last]) - (int(affinity(cid)["home"]) - int(t.get("at", 0))))


static func _forced(arg: String, stat: String) -> String:
	if stat != "":
		return stat
	if Pilots._testing:
		for a in OS.get_cmdline_user_args():
			if a.begins_with(arg + "="):
				return a.substr(arg.length() + 1)
	return ""


## The answer to being asked: consider | yes | decline | not_yet.
static func roll_ask(cid: String) -> String:
	var f := _forced("--romance-roll", force_ask)
	if f in OUTCOMES:
		print("ROMANCEGEN roll_ask %s: forced %s" % [cid, f])
		return f
	var sc := score(cid)
	var x := _rng([Pilots.me.get("id", ""), cid, "ask", int(tries_of(cid).get("n", 0))]).randf()
	var s := int(sc["s"])
	var v := float(sc["score"])
	var out := "consider"
	var p := {}
	var last := String(tries_of(cid).get("last", ""))
	if s < MIN_SORTIES:
		out = "decline" if v < 0.35 and x < 0.5 else "not_yet"
	elif last == "not_yet":
		# (the Developer 2026-10-19, report #18: "already asked her to be GF why is she thinking again":
		# she said "not yet, fly with me and ask again"; he did, and got a second deferral, "I'll think
		# about it", the THINKING IT OVER heart. Asked again as she told him to, she answers now: the
		# game decides, and it can be no.)
		var p_yes2 := clampf(0.3 + v * 0.4 + 0.04 * s, 0.25, 0.85)
		p = {"yes": p_yes2, "decline": 1.0 - p_yes2, "after": "not_yet"}
		out = "yes" if x < p_yes2 else "decline"
	else:
		var p_dec := clampf(0.8 - v * 0.6, 0.12, 0.7)
		var p_not := 0.2 if s < 4 else 0.0
		var p_yes := clampf((v - 0.9) * 0.6, 0.0, 0.25) if s >= 4 else 0.0
		p = {"decline": p_dec, "not_yet": p_not, "yes": p_yes}
		if x < p_dec:
			out = "decline"
		elif x < p_dec + p_not:
			out = "not_yet"
		elif x < p_dec + p_not + p_yes:
			out = "yes"
	print("ROMANCEGEN roll_ask %s: %s (score %.2f = open %.2f + aff %.2f + compat %.2f + chem %.2f; %d sorties together; roll %.2f; p %s; %s/%s)" % [
		cid, out, v, sc["open"], sc["aff"], sc["compat"], sc["chem"], s, x, JSON.stringify(p), sc["prof"]["pers"], sc["prof"]["trait"]])
	return out


## After the sortie flown together: "yes" | "no".
static func roll_answer(cid: String) -> String:
	var f := _forced("--romance-answer", force_answer)
	if f in ["yes", "no"]:
		print("ROMANCEGEN roll_answer %s: forced %s" % [cid, f])
		return f
	var sc := score(cid)
	var together := int((Romance.mine() as Dictionary).get("sorties_together", 1))
	var p_yes := clampf(0.3 + float(sc["score"]) * 0.4 + 0.04 * together, 0.25, 0.85)
	var x := _rng([Pilots.me.get("id", ""), cid, "answer", int(tries_of(cid).get("n", 0))]).randf()
	var out := "yes" if x < p_yes else "no"
	print("ROMANCEGEN roll_answer %s: %s (p_yes %.2f, roll %.2f, score %.2f)" % [cid, out, p_yes, x, sc["score"]])
	return out


# --- the words ---

## A canned occasion's beats ([[mood, text], ...]), filled in: one variant for this temper.
static func canned(cid: String, what: String) -> Array:
	var pers := String(profile(cid)["pers"])
	var by: Dictionary = (data().get("outcomes", {}) as Dictionary).get(what, {})
	var vs: Array = by.get(pers, by.get("steady", []))
	if vs.is_empty():
		return []
	var v: Array = vs[randi() % vs.size()]
	return v.map(func(b): return [String(b[0]), fill(String(b[1]), cid)])


const WHAT_TEXT := {
	"consider": "You do NOT say yes or no. You're surprised, and you say you'll think about it: after you've flown a sortie together and both come home, YOU will come and find them with your answer. They don't need to ask again.",
	"yes": "You say YES, here and now: you've flown enough together to know.",
	"decline": "You turn them down, clearly: it's a no, not a maybe. %s Make it plain you'll still fly with them.",
	"not_yet": "Not yes, not no: it's TOO SOON. You've flown only %d sortie%s together and barely know them. Tell them to fly with you more and ask again later.",
	"busy_pending": "Someone else on the base already asked you out and you owe them an answer first, so you can't consider this now.",
	"busy_dating": "You're already seeing someone else on the base. You can't say yes, but you're decent about it.",
	"promise_yes": "You say YES: you're theirs, whatever the war does. Moved, in your own way.",
	"promise_not_yet": "NOT YET: not a no. Ask again after the next sortie together, when you're sure.",
	"breakup_hurt": "It HURTS. You don't beg or argue; you take it, badly, and you say you'll still fly with them.",
	"breakup_angry": "You're ANGRY about it (the timing, the way they said it), but you accept it. No threats, nothing cruel.",
	"breakup_quiet": "You take it QUIETLY: no scene, a short honest word, and you'll still fly with them.",
	"breakup_saw_it_coming": "You SAW IT COMING: calm, a little rueful, no hard feelings said out loud.",
}

## What the pilot just did, for the scene direction (default: asked you out).
const DID := {"promise": "has just asked you to promise yourselves to each other (you've been together a while and grown close)",
	"breakup": "has just broken up with you (you were together)"}


## What the chat model is told to write: the outcome (decided), the voice, the format.
static func direction(cid: String, what: String, ask: String) -> String:
	var sc := score(cid)
	var prof: Dictionary = sc["prof"]
	var t := String(WHAT_TEXT.get(what, ""))
	if what == "decline":
		t = t % ("Kindly, the way you are." if prof["pers"] in ["steady", "nervous", "joker"] and prof["trait"] != "guarded" else "Bluntly, the way you are, but not cruel.")
	elif what == "not_yet":
		t = t % [int(sc["s"]), "" if int(sc["s"]) == 1 else "s"]
	var p := player_pron()
	var did := String(DID.get(what.get_slice("_", 0), "has just asked you out"))
	return ("SCENE DIRECTION (the game has decided this; follow it exactly): the pilot (%s, a %s) " + did + ": \"%s\". %s Stay in your own voice and temper, "
		+ "warm, awkward and human, never explicit. Reply with 1 to 3 short spoken beats (each under 25 words), each on its own line and each starting "
		+ "with exactly one mood tag ([neutral] [happy] [shy] [sad] [annoyed] [surprised] [serious]). Spoken words only.") % [
		Pilots.session_callsign(), p["noun"], ask.substr(0, 160), t]


static func answer_direction(cid: String, verdict: String) -> String:
	var prof := profile(cid)
	var p := player_pron()
	return ("SCENE DIRECTION (the game has decided this; follow it exactly): back in the lounge after the sortie you flew together, you walk over to the pilot "
		+ "(%s, a %s) to give your answer to their asking you out. Write 1 or 2 short beats leading up to it (nervous, honest, your own voice), then a line "
		+ "with only --- on it, then 1 or 2 beats with the answer: %s Each beat on its own line, starting with exactly one mood tag ([neutral] [happy] [shy] "
		+ "[sad] [annoyed] [surprised] [serious]), each under 25 words. Spoken words only, never explicit.") % [Pilots.session_callsign(), p["noun"],
		"YES, you'd like to be together." if verdict == "yes" else ("NO, clearly and %s; you'll still fly with them." % ("kindly" if prof["pers"] in ["steady", "nervous", "joker"] else "plainly, not cruel"))]


## "[shy] Oh.\n[serious] Fine." -> [["shy", "Oh."], ["serious", "Fine."]] (cleaned; at most 3).
static func parse_beats(text: String) -> Array:
	var out := []
	var re := RegEx.create_from_string("\\[\\s*([A-Za-z]+)\\s*\\]([^\\[]*)")
	for m in re.search_all(text):
		var mood := m.get_string(1).to_lower()
		var said := CharChat._clean(m.get_string(2).replace("---", " "))
		if said != "":
			out.append([mood if mood in MOODS else "neutral", said])
	if out.is_empty() and CharChat._clean(text) != "":
		out.append(["neutral", CharChat._clean(text)])
	return out.slice(0, 3)


## Does a reply contradict the decided outcome? (a "yes" in a no, a "no" in a yes: the canned beats instead)
static func contradicts(beats: Array, what: String) -> bool:
	var all := " ".join(beats.map(func(b): return String(b[1]))).to_lower()
	var said_yes := RegEx.create_from_string("(^|[.!?]\\s*|\\b)yes\\b").search(all) != null
	if what.begins_with("breakup"):
		return RegEx.create_from_string("(take you back|don't go|please stay|we can fix)").search(all) != null
	if what == "promise_not_yet":
		what = "not_yet"
	if what == "promise_yes":
		what = "yes"
	if what in ["decline", "not_yet", "no", "busy_pending", "busy_dating"]:
		return RegEx.create_from_string("(^|[.!?]\\s+)(yes|of course|i'd love to)\\b").search(all) != null
	if what in ["yes", "answer_yes"]:
		return RegEx.create_from_string("(^|[.!?]\\s+)(no|sorry)\\b").search(all) != null and not said_yes
	if what == "consider":
		# (she brings the answer herself: "ask me after another sortie" sent him back to ask a third time)
		return said_yes or RegEx.create_from_string("ask (me )?(again|after|later|once|when)").search(all) != null
	return false


static func _ai_up() -> bool:
	var m := AiShare.mode()
	return m == "host" or (m == "own" and CharChat.quota_left())


## The beats for an outcome (what: consider | yes | decline | not_yet | busy_pending | busy_dating): the
## chat model's when a key is up (system: the character's own prompt; history: the conversation so far),
## else canned. cb(beats).
static func write_lines(parent: Node, cid: String, what: String, system: String, history: Array, ask: String, cb: Callable) -> void:
	var key := "yes_now" if what == "yes" else what
	var dir := direction(cid, what, ask)
	if "--chat-mock" in OS.get_cmdline_user_args():  # tests: the direction reaches the prompt; a stand-in answer
		print("ROMANCEGEN direction (%s): %s" % [what, dir])
		var b := canned(cid, key)
		if not b.is_empty():
			b[0] = [b[0][0], "(mock) " + String(b[0][1])]
		cb.call(b)
		return
	if not _ai_up() or parent == null or not parent.is_inside_tree():
		cb.call(canned(cid, key))
		return
	var msgs := [{"role": "system", "content": system + "\n\n" + dir}]
	msgs.append_array(history.slice(-10))
	msgs.append({"role": "user", "content": ask})
	AiShare.request(parent, msgs, "chat", func(r: Dictionary):
		var beats := parse_beats(String(r.get("text", "")))
		if beats.is_empty() or contradicts(beats, what):
			print("ROMANCEGEN %s %s: %s, canned lines" % [cid, what, "no answer" if beats.is_empty() else "the reply contradicted the outcome"])
			beats = canned(cid, key)
		print("ROMANCEGEN lines %s %s: %s" % [cid, what, JSON.stringify(beats)])
		cb.call(beats))


## The answer scene ([[mood, text], ..., ["choice", ""], [mood, text], ...] for CharChat.play_scene):
## the model's when a key is up, else canned. cb(lines).
static func answer_scene(parent: Node, cid: String, verdict: String, cb: Callable) -> void:
	var canned_scene := func() -> Array:
		return canned(cid, "answer_lead") + [["choice", ""]] + canned(cid, "answer_yes" if verdict == "yes" else "answer_no")
	if "--chat-mock" in OS.get_cmdline_user_args():
		print("ROMANCEGEN answer direction (%s): %s" % [verdict, answer_direction(cid, verdict)])
		var s: Array = canned_scene.call()
		s[0] = [s[0][0], "(mock) " + String(s[0][1])]
		cb.call(s)
		return
	if not _ai_up() or parent == null or not parent.is_inside_tree():
		cb.call(canned_scene.call())
		return
	var sys := prompt_for(cid) + "\n\n" + answer_direction(cid, verdict)
	AiShare.request(parent, [{"role": "system", "content": sys}, {"role": "user", "content": "(I come back from the sortie and find you waiting for me.)"}], "chat", func(r: Dictionary):
		var t := String(r.get("text", ""))
		var parts := t.split("---", false, 1)
		var lead := parse_beats(String(parts[0])) if parts.size() == 2 else []
		var ans := parse_beats(String(parts[1])) if parts.size() == 2 else []
		if lead.is_empty() or ans.is_empty() or contradicts(ans, "answer_yes" if verdict == "yes" else "no"):
			print("ROMANCEGEN answer scene %s: the reply didn't fit (%d chars), canned" % [cid, t.length()])
			cb.call(canned_scene.call())
			return
		var scene: Array = lead.slice(0, 2) + [["choice", ""]] + ans.slice(0, 2)
		print("ROMANCEGEN answer scene %s (%s): %s" % [cid, verdict, JSON.stringify(scene)])
		cb.call(scene))


## The character's chat prompt without an open window (the answer scene is written before it opens).
static func prompt_for(cid: String) -> String:
	var c := CharChat.new()
	c.id = cid
	c.def = PilotGen.chat_def(cid)
	c.ctx = {"where": "the pilots' lounge"}
	c.greeting = "..."
	var sp := c.system_prompt()
	c.free()
	return sp


## For the chat prompt: how this pilot is about romance (temper + heart trait).
static func style_block(cid: String) -> String:
	var prof := profile(cid)
	var temper: Dictionary = (data().get("temper", {}) as Dictionary).get(prof["pers"], {})
	var tr: Dictionary = (data().get("traits", {}) as Dictionary).get(prof["trait"], {})
	return "HOW YOU ARE ABOUT IT: %s %s" % [String(tr.get("say", "")), String(temper.get("flirt", ""))]


# --- asking in your own words (free chat) ---

const ASK_STRONG := [
	"\\b(go|going|come|coming) out with me\\b",
	"\\bbe my (girl ?friend|boy ?friend|gf|bf|partner|date|valentine|girl|guy|man|woman|sweetheart|other half)\\b",
	"\\b(date|dating) me\\b",
	"\\b(go|going|come|coming) on a date\\b",
	"\\bon a date with me\\b",
	"\\b(take|taking) you (out )?on a date\\b",
	"\\b(will|would|could|can) (you|u) be mine\\b",
	"\\b(wanna|want to|will you|would you|could you|can you|do you want to|d'you want to|would you like to) (go steady|be together|be a couple)\\b",
	"\\b(wanna|want to|will you|would you|do you want to|would you like to) date\\b",
	"\\bask(ing)? you out\\b",
	"\\bgo steady with me\\b",
	"付き合って(ください|下さい|くれ|くれない|くれませんか|ほしい|欲しい)",
	"(俺|僕|私|わたし|あたし|おれ|ぼく)と付き合",
	"つきあって(ください|くれ|ほしい)",
	"付き合おう",
	"デート(しよう|して|しない|に行こう|に行かない|しませんか)",
	"(彼女|彼氏|恋人)になって",
	"\\btsukiatte\\b",
]
const ASK_MAYBE := [
	"\\bi (like|love|have feelings for) you\\b",
	"\\b(crush on|fallen for|falling for) you\\b",
	"\\b(take|taking) you out\\b",
	"\\b(dinner|a drink|drinks) with me\\b",
	"\\bgo out with me\\b",
	"好きです",
	"に付き合って",
]
## Not an ask-out, whatever else matched: a sortie, a patrol, an op ("go out with me on patrol"), or a denial.
const ASK_NOT := [
	"\\b(sortie|patrol|mission|op|operation|recon|hunt|run|sweep|briefing|flight|wing|scramble|range|training|exercise|sim)s?\\b",
	"\\b(not|never|n't|no way i'?m) (ask(ing)?|going to ask)",
	"\\b(i'?m|am) not asking\\b",
	"\\b(update|mandate)\\b",
]


## "" (not an ask-out), "yes" (it plainly is), "maybe" (ambiguous: classify).
static func detect_ask(text: String) -> String:
	var t := text.strip_edges().to_lower()
	if t == "":
		return ""
	var strong := ASK_STRONG.any(func(p): return RegEx.create_from_string(p).search(t) != null)
	var maybe := ASK_MAYBE.any(func(p): return RegEx.create_from_string(p).search(t) != null)
	if not strong and not maybe:
		return ""
	var neg := ASK_NOT.any(func(p): return RegEx.create_from_string(p).search(t) != null)
	if neg:
		return "maybe" if strong and not RegEx.create_from_string("\\b(not|never|n't)\\b").search(t) else ""
	return "yes" if strong else "maybe"


## An ambiguous one: a tiny yes/no call (AiShare "memo"); cb(is_ask). No key: false.
static func classify(parent: Node, text: String, cb: Callable) -> void:
	if "--chat-mock" in OS.get_cmdline_user_args() or not _ai_up() or parent == null or not parent.is_inside_tree():
		cb.call(false)
		return
	var p := ("Does this message, said by one soldier to another in a barracks lounge, ask the listener out on a date or to be their romantic "
		+ "partner? Answer only YES or NO.\n\nMESSAGE: \"%s\"") % text.substr(0, 200).replace("\"", "'")
	AiShare.request(parent, [{"role": "user", "content": p}], "memo", func(r: Dictionary):
		var a := String(r.get("text", "")).strip_edges().to_upper()
		print("ROMANCEGEN classify \"%s\": %s" % [text.substr(0, 60), a.substr(0, 10)])
		cb.call(a.begins_with("YES")))


## Tests: the detector's cases. Returns the failures ([] = all as expected).
static func detect_test() -> Array:
	var cases := {
		"Will you go out with me?": "yes", "be my gf": "yes", "Wanna be my boyfriend?": "yes", "date me?": "yes",
		"Would you go on a date with me?": "yes", "I'm asking you out, properly.": "yes", "付き合ってください": "yes",
		"デートしようよ": "yes", "僕の彼女になってください": "yes", "Would you like to go steady?": "yes",
		"Go out on a sortie with me tomorrow": "", "We go out at dawn.": "", "What's the date of the next op?": "",
		"Did you see the update on the board?": "", "Let's go out there and kill BETA.": "", "I'm not asking you out, relax.": "",
		"Take you out? I'll take out the Laser-class first.": "maybe", "I like you.": "maybe", "Go out with me on patrol, I need a wingman.": "maybe",
		"買い物に付き合って": "maybe", "How are you holding up?": "", "Tell me about yourself.": "", "Candidate pilots are dating?": "",
	}
	var fails := []
	for c in cases:
		var got := detect_ask(c)
		if got != String(cases[c]):
			fails.append("\"%s\": %s (want %s)" % [c, got if got != "" else "none", cases[c] if cases[c] != "" else "none"])
	print("ROMANCEGEN detect: %d cases, %d wrong %s" % [cases.size(), fails.size(), str(fails)])
	return fails
