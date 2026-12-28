class_name ChatHooks
extends RefCounted
## What a lounge character could bring up THIS reply (docs/char_chat_prompts.md, designed with GPT
## 2026-10-22): the chat prompt's VOICE card, HOME, RIGHT NOW (time of day, who's about) and TOPIC
## HOOKS blocks, and the per-character topic memory that steers them away from what they just talked
## about. The Developer: "samey, doesn't use much context when coming up with things to talk about".
## Before this every open-ended reply went to the PEEPMASTER's COFEFE or the latest death.
##
## Each reply the game offers 4 concrete hooks (one per category: the room, home, a sortie they flew,
## a death they knew, the war news of the moment, base life, their machine, a mundane mood thing, the
## relationship), weighted by relevance and away from the topics this character used recently; the
## model picks ONE when the pilot is open-ended and follows the pilot when they're specific.
## After the reply, after_reply() notes which hook it used (its keywords in the reply) and the
## reply's opening words in the character's memory record (CharMemory: "recent_topics",
## "recent_openings"), so the next prompt lists them as RECENTLY USED / RECENT OPENINGS.
## check() is the small output validator (one retry in CharChat._on_reply): the forbidden word, a
## repeated opening, the vending machine when nobody offered it.
##
## Data: data/chat_context.json (voices, homes, news, room / base / machine / romance / mood hooks,
## time of day). Tests: --chat-hour=H (the in-game hour), --chat-hook-seed=N (the pick's seed).

const DATA := "res://data/chat_context.json"
const PICK := 4
const KEEP_TOPICS := 8
const KEEP_OPENINGS := 3
const FORBIDDEN := "(?i)\\bnest(s|ed|ing)?\\b"
const MACHINE_RE := "(?i)(peepmaster|cofefe)"
## Category weights (relevance): the sortie they flew and the relationship weigh most.
const WEIGHT := {"sortie": 4.0, "romance": 4.0, "room": 3.0, "home": 3.0, "loss": 2.5, "news": 2.0, "base": 2.0, "machine": 2.0, "mood": 2.0}

static var _data := {}
static var _offered := {}  # cid -> the hooks offered in the last prompt (after_reply matches the reply against them)
static var _rng: RandomNumberGenerator = null


static func data() -> Dictionary:
	if _data.is_empty():
		var d = Mods.read_json(DATA)
		_data = d if d is Dictionary else {}
	return _data


static func rng() -> RandomNumberGenerator:
	if _rng == null:
		_rng = RandomNumberGenerator.new()
		_rng.randomize()
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--chat-hook-seed="):
				_rng.seed = int(a.substr(17))
	return _rng


# --- who they are ---

## The temper key of a character for the voice cards: Zero wing / the captain by id, a generated
## pilot by their personality ("hothead", "steady"...), "" for the rest (the cast keep their persona).
static func voice_key(cid: String) -> String:
	if CustomPilots.background(cid) != "":
		return ""  # (a player's own character: their background says how they talk)
	if cid in ["kurenai", "kagari", "tsukikage", "hayabusa"]:
		return cid
	if RomanceGen.is_gen(cid):
		return String(RomanceGen.member(cid).get("pers", ""))
	return ""


static func voice_block(cid: String) -> String:
	var v: Dictionary = (data().get("voices", {}) as Dictionary).get(voice_key(cid), {})
	if v.is_empty():
		return ""
	var out := PackedStringArray(["HOW YOU TALK (your voice; keep it distinct from everyone else's):"])
	for s in v.get("speech", []):
		out.append("- " + String(s))
	var n: Array = v.get("notices", [])
	if not n.is_empty():
		out.append("What you notice first: %s." % "; ".join(n.map(func(x): return String(x).to_lower())))
	return "\n".join(out)


## A generated pilot's home (seeded from their id, so it's always the same): {town, region, status,
## family [..], memory}; {} for the named cast (their personas carry what's canon).
static func home_of(cid: String) -> Dictionary:
	if not RomanceGen.is_gen(cid) or CustomPilots.background(cid) != "":
		return {}
	var m := RomanceGen.member(cid)
	var origin := String(m.get("origin", "jp"))
	var abroad: Dictionary = (data().get("homes_abroad", {}) as Dictionary)
	if origin != "jp" and abroad.has(origin):
		return abroad[origin]
	var homes: Array = data().get("homes", [])
	if homes.is_empty():
		return {}
	var jp := homes.filter(func(h): return not String(h.get("region", "")).contains("household"))
	return jp[absi(hash(String(m.get("id", cid)) + "home")) % jp.size()]


static func home_block(cid: String) -> String:
	var h := home_of(cid)
	if h.is_empty():
		return ""
	return ("YOUR HOME (facts about you; don't add relatives beyond these): %s (%s), %s. Family: %s. A memory of home: %s"
		% [h["town"], h["region"], h["status"], "; ".join(h.get("family", [])), h.get("memory", "")])


# --- right now ---

## The in-game hour: the machine's clock (--chat-hour=H in tests).
static func hour() -> int:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--chat-hour="):
			return int(a.substr(12)) % 24
	return int(Time.get_datetime_dict_from_system()["hour"])


static func time_slot(h := -1) -> String:
	if h < 0:
		h = hour()
	if h < 4:
		return "late"
	if h < 7:
		return "dawn"
	if h < 11:
		return "morning"
	if h < 17:
		return "afternoon"
	if h < 21:
		return "evening"
	return "night"


static func time_line() -> String:
	var h := hour()
	var tl := String((data().get("time", {}) as Dictionary).get(time_slot(h), ""))
	return "It's %02d00 (%s). %s" % [h, time_slot(h), tl]


## The living roster's callsigns other than this character (who might be about in the lounge).
static func allies(cid: String) -> Array:
	var out := []
	for m in PilotGen.living():
		if PilotGen.chat_id(m) != cid:
			out.append(String(m.get("callsign", "")).capitalize() if m.has("zero") else PilotGen.display(m))
	return out


# --- the hooks ---

## Every candidate hook for this character now: {id, cat, text, why, keys}.
static func candidates(cid: String) -> Array:
	var out := []
	var d := data()
	var al := allies(cid)
	var r := rng()
	for cat in ["room", "base", "machine", "mood"]:
		for h in d.get(cat, []):
			var t := String(h.get("text", ""))
			if t.contains("{ally}"):
				if al.is_empty():
					continue
				t = t.replace("{ally}", String(al[r.randi() % al.size()]))
			out.append({"id": String(h.get("id", "")), "cat": cat, "text": t, "why": String(h.get("why", "")), "keys": _keys(t)})
	if Romance.level_of(cid) >= 1:
		for h in d.get("romance", []):
			out.append({"id": String(h["id"]), "cat": "romance", "text": String(h["text"]), "why": String(h.get("why", "")), "keys": _keys(String(h["text"]))})
	var home := home_of(cid)
	if not home.is_empty():
		var town := String(home["town"]).get_slice(",", 0)
		out.append({"id": "home_status", "cat": "home", "text": "%s is %s." % [town, home["status"]], "why": "it's home, and you can't do anything about it from here", "keys": [town.to_lower()]})
		var fam: Array = home.get("family", [])
		for i in fam.size():
			out.append({"id": "home_family_%d" % i, "cat": "home", "text": "Family: %s." % fam[i], "why": "a letter or the lack of one is on your mind", "keys": _keys(String(fam[i]))})
		out.append({"id": "home_memory", "cat": "home", "text": "Something here reminded you of home: %s" % home.get("memory", ""), "why": "homesickness, comfort, or both", "keys": [town.to_lower()] + _keys(String(home.get("memory", "")))})
	var news: Array = d.get("news", [])
	for i in news.size():
		var n: Dictionary = news[i]
		out.append({"id": "news_%d" % i, "cat": "news", "text": "%s (%s; %s)" % [n["text"], n.get("source", "radio"), n.get("trust", "official")],
			"why": "the war news everyone's half listening to", "keys": _keys(String(n["text"]))})
	if PilotMood.member_of(cid).size() > 0:
		for e in SortiesFlown.flown_by(cid, 2):
			var mission := SortiesFlown.short(String(e.get("mission", "")))
			var ago := SortiesFlown._ago(SortiesFlown.seq() - int(e.get("n", 0)) + 1)
			var evs: Array = e.get("events", [])
			var mates := (e.get("flew", []) as Array).filter(func(f): return String(f.get("key", "")) != cid).map(func(f): return String(f.get("cs", "")).capitalize())
			var lead := "On %s (%s, %s)" % [mission, ago, String(e.get("zone", "the valley")).capitalize()]
			for ev in evs.slice(0, 2):
				out.append({"id": "sortie_%d_%s" % [int(e.get("n", 0)), String(ev).md5_text().substr(0, 6)], "cat": "sortie", "text": "%s: %s." % [lead, ev],
					"why": "you flew it; you have an opinion about how it went", "keys": [mission.to_lower()] + _keys(String(ev))})
			if not mates.is_empty():
				var mate := String(mates[r.randi() % mates.size()])
				out.append({"id": "sortie_%d_with" % int(e.get("n", 0)), "cat": "sortie", "text": "%s you flew with %s; something they did out there stuck with you." % [lead, mate],
					"why": "you saw them up close under fire", "keys": [mate.to_lower()]})
		for x in SortiesFlown.known_dead(cid, 2):
			var dd: Dictionary = x["d"]
			var cs := String(dd.get("cs", "")).capitalize()
			out.append({"id": "loss_" + cs.to_lower(), "cat": "loss", "text": "%s (%s) died %s: %s, on %s. Their things are still being packed up." % [cs, x["why"],
				SortiesFlown._ago(int(x["ago"])), String(dd.get("cause", "killed in action")), SortiesFlown.short(String(dd.get("mission", "")))],
				"why": "grief comes sideways: a habit of theirs, an empty seat", "keys": [cs.to_lower()]})
	return out


## Distinctive words for spotting a hook in a reply (lower case, 5+ letters, not common ones).
const STOP := ["about", "after", "again", "their", "there", "these", "those", "which", "while", "would", "could", "being", "still", "every", "other",
	"since", "under", "until", "where", "someone", "something", "because", "without", "through", "pilots", "pilot", "today", "night", "morning",
	"evening", "people", "everyone", "nothing", "almost", "really", "never", "always", "around", "before", "first", "little", "between"]

static func _keys(t: String) -> Array:
	var out := []
	var re := RegEx.create_from_string("[A-Za-z][A-Za-z\\-]{4,}")
	for m in re.search_all(t):
		var w := m.get_string().to_lower()
		if not w in STOP and not w in out and not w.contains("{"):
			out.append(w)
	out.sort_custom(func(a, b): return a.length() > b.length())
	return out.slice(0, 4)


## This reply's hooks: up to PICK from different categories, weighted by relevance, away from the
## character's recent topics (and a category used last time counts half).
static func pick(cid: String) -> Array:
	var mem := CharMemory.load_mem(cid)
	var recent: Array = (mem.get("recent_topics", []) as Array).map(func(t): return String(t.get("id", "")) if t is Dictionary else String(t))
	var last_cat := ""
	if not (mem.get("recent_topics", []) as Array).is_empty() and mem["recent_topics"][-1] is Dictionary:
		last_cat = String(mem["recent_topics"][-1].get("cat", ""))
	var grieving := String(PilotMood.state_of(cid).get("label", "")).to_lower().contains("griev")
	var pool := candidates(cid)
	var r := rng()
	var out := []
	var cats := {}
	while out.size() < PICK and not pool.is_empty():
		var w := []
		var tot := 0.0
		for c in pool:
			var x := float(WEIGHT.get(c["cat"], 1.0))
			if c["cat"] == "loss" and grieving:
				x += 2.0
			if recent.has(c["id"]):
				x *= 0.12
			if c["cat"] == last_cat:
				x *= 0.5
			if String(c["id"]) == "peepmaster_coin":
				x *= 0.5  # (in rotation, never the default)
			w.append(x)
			tot += x
		var roll := r.randf() * tot
		var k := 0
		for i in w.size():
			roll -= float(w[i])
			if roll <= 0.0:
				k = i
				break
		var c: Dictionary = pool[k]
		out.append(c)
		cats[c["cat"]] = true
		pool = pool.filter(func(p): return not cats.has(p["cat"]))
	return out


## The TOPIC HOOKS block (with RECENTLY USED and RECENT OPENINGS), and the hooks remembered for after_reply.
static func block(cid: String) -> String:
	var hooks := pick(cid)
	_offered[cid] = hooks
	var mem := CharMemory.load_mem(cid)
	var out := PackedStringArray(["TOPIC HOOKS FOR THIS REPLY (private possibilities, not a checklist; never say that you were given topics):",
		"- If the pilot asks about something specific (a person, an event, a feeling, a question), answer THAT. Use a hook only if it helps.",
		"- If the pilot is open-ended (a greeting, 'what's on your mind?', 'talk to me', 'anything'), pick ONE hook below as the concrete anchor of your reply: the one YOU would notice, care about or talk around, given your mood and where you stand with the pilot. Give your own opinion or angle on it; don't just report it. For a bare greeting a simple human answer with no hook is fine too.",
		"- At most one hook per reply. Never list them or tour several.",
		"AVAILABLE:"])
	for i in hooks.size():
		var h: Dictionary = hooks[i]
		out.append("%d. [%s] %s (%s)" % [i + 1, String(h["cat"]).to_upper(), h["text"], h["why"]])
	var rt: Array = mem.get("recent_topics", [])
	if not rt.is_empty():
		out.append("RECENTLY USED (you've talked about these lately: don't return to them unless the pilot raises them):")
		for t in rt.slice(-5):
			out.append("- " + (String(t.get("text", "")) if t is Dictionary else String(t)).substr(0, 110))
	var ro: Array = mem.get("recent_openings", [])
	if not ro.is_empty():
		out.append("RECENT OPENINGS (don't begin the same way again): %s" % ", ".join(ro.map(func(o): return "\"%s\"" % o)))
	return "\n".join(out)


## The reply's done: which offered hook it used (its keywords), and how it opened. Kept in the
## character's memory record (this pilot's), so the next prompts steer elsewhere.
static func after_reply(cid: String, reply: String) -> String:
	var low := reply.to_lower()
	var used := {}
	for h in _offered.get(cid, []):
		for k in h.get("keys", []):
			if String(k).length() >= 5 and low.contains(String(k)):
				used = h
				break
		if not used.is_empty():
			break
	if used.is_empty() and RegEx.create_from_string(MACHINE_RE).search(reply) != null:
		used = {"id": "peepmaster_coin", "cat": "room", "text": "the PEEPMASTER and its COFEFE"}
	var mem := CharMemory.load_mem(cid)
	if not used.is_empty():
		var rt: Array = mem.get("recent_topics", [])
		rt = rt.filter(func(t): return not (t is Dictionary and String(t.get("id", "")) == String(used["id"])))
		rt.append({"id": String(used["id"]), "cat": String(used["cat"]), "text": String(used["text"]).substr(0, 140)})
		mem["recent_topics"] = rt.slice(-KEEP_TOPICS)
	var op := opening(reply)
	if op != "":
		var ro: Array = mem.get("recent_openings", [])
		ro.append(op)
		mem["recent_openings"] = ro.slice(-KEEP_OPENINGS)
	CharMemory.save_mem(cid, mem)
	return String(used.get("id", ""))


## A reply's first few words, normalised ("hey, blossom. you" ...).
static func opening(reply: String) -> String:
	var w := reply.strip_edges().to_lower().replace("’", "'").split(" ", false)
	return " ".join(w.slice(0, 4)).strip_edges()


## The output validator: "" = fine, else what to fix (CharChat._on_reply asks once more with it).
static func check(cid: String, reply: String, said: String) -> String:
	if RegEx.create_from_string(FORBIDDEN).search(reply) != null:
		return "Never use the word 'nest' (say Hive, site, position or swarm)."
	var mem := CharMemory.load_mem(cid)
	var op := opening(reply)
	if op.split(" ").size() >= 3 and (mem.get("recent_openings", []) as Array).has(op):
		return "You began exactly the way you began a recent reply (\"%s\"). Begin differently." % op
	var re := RegEx.create_from_string(MACHINE_RE)
	if re.search(reply) != null and re.search(said) == null and not (_offered.get(cid, []) as Array).any(func(h): return String(h["id"]) == "peepmaster_coin"):
		return "Don't bring up the vending machine or its drink: talk about something else."
	return ""


## Last resort after the retry: the forbidden word out of what's shown.
static func scrub(reply: String) -> String:
	var re := RegEx.create_from_string("(?i)\\bnests\\b")
	reply = re.sub(reply, "Hives", true)
	re = RegEx.create_from_string(FORBIDDEN)
	return re.sub(reply, "Hive", true)
