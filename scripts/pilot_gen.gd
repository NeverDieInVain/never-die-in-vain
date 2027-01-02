class_name PilotGen
extends RefCounted
## Generated pilots: the AI wingmates of multiplayer and sortie missions (docs/pilot_gen.md).
##
## A sortie that isn't a story (LASERJAGD, the operations, the co-op lobby) fills its AI slots from
## the base's ROSTER. Its first members are ZERO WING, Captain Kurenai's three (Kagari, Tsukikage,
## Hayabusa: ZERO below), mortal here like everyone else; the rest are generated pilots: each one has a personal callsign that is their name in
## banter ("PEPE"), a paired portrait and matching 3D look, a voice from
## the pool, a personality, and, in the air, a wing slot callsign ("Taka-2"). KIA is permanent: the
## dead go on the Hall of Heroes and the roster takes on a new recruit.
##
## The roster lives in the base's server record (Pilots.server[KEY]), written only by the host and
## synced to clients with the rest of it, so every machine flies with the same people. Generation is
## seeded (roster seed + recruit number): the same save always produces the same recruits.
##
##   PilotGen.roster()                   the record ({seed, next, members, fallen})
##   PilotGen.ensure()                   (host) trim / top the roster to target_size() living generated pilots
##   PilotGen.generate(seed, k, taken)   one recruit, deterministic
##   PilotGen.begin_sortie(main, on)     the sortie's AI slots -> members; loads their voices
##   PilotGen.member_for_slot(slot)      who flies that slot this sortie ({} = nobody generated)
##   PilotGen.finish_sortie(main)        (host) sorties / kills, the KIA, replacements, saved
##
## Zero wing in sorties (2026-10-09; since 2026-11-23 only once the host recruits her: ZERO_RECRUIT, zero_flies):
##   * Each flies only her own slot (Kagari 01, Tsukikage 02, Hayabusa 03: their recorded radio lines
##     are that slot's), while she lives and no human has that slot; otherwise she waits in the lounge
##     and the slot goes to the first generated pilot not flying. So with them all alive, the
##     generated pilots are the reserve.
##   * KIA in a sortie is for good: off the roster and the lounge, onto the Hall of Heroes (no recruit
##     for her by default: data/pilot_roster.json "per_fallen_zero" is 0 since the 3-pilot rule, 2026-10-10).
##   * Story missions keep their canon cast whatever happened in sorties: Story Mission 2 (and any
##     replay) still flies all three. Only sorties read this record.
##   * The record is the host's (server record, synced): Pilots.zero_alive(id), Pilots.zero_kia.
##   * While a story mission with Zero wing in its cast (ZERO_STORIES, or a mission JSON "zero_wing":
##     true) is out (the ticker), they're out with it: not in the lounge (zero_out_with()).
##
## A client's own sortie (Net.begin_local, the host not aboard) can't write the host's roster, so:
##   1. at launch the client's "sortie" announcement carries {sid, ids} (away_begin): which roster
##      pilots fly it; the host keeps that in its server record (AWAY_KEY, host_note_away);
##   2. back at base the client queues a report {rid = sid, pilots: [{id, alive, kills, cause}]} in its
##      account save (OUTBOX, so it survives a lost host and a restart) and sends it whenever it is
##      connected to a host (each "server" copy from the host: flush_reports);
##   3. the host takes only pilots that sortie said it flew and that still live (host_report): sorties,
##      kills, the KIA (hall, Zero record), recruits; saves, acks, and sends everyone the record and the
##      PERSONNEL news (Pilots.roster_report). An ack (or a report the host doesn't know: another base,
##      already taken) drops it from the queue. A report never reaching that host stays queued.
## Data: data/pilot_pool.json (callsigns, voices, personalities, bark set, portraits).

const POOL_PATH := "res://data/pilot_pool.json"
const KEY := "pilot_roster"  # Pilots.server[KEY]
## The roster's rules (data/pilot_roster.json, the Developer's numbers, 2026-10-10): "size" living
## generated pilots (3; Zero wing aren't counted), "female_share" of new recruits (0.75),
## "per_fallen_zero" extra pilots per fallen Zero pilot (0). See target_size / _trim / newcomers.
const RULES_PATH := "res://data/pilot_roster.json"
static var _rules := {}
## (host) The pilots the last ensure() transferred to other units (the lounge's PERSONNEL notice reads and clears it).
static var transfers: Array = []
## Zero wing (characters.json ids): the slot each flies (her radio lines), her name, rank and chibi look
## (the lounge's WINGMATES, the radio portraits).
const ZERO := {
	"kagari": {"slot": 1, "name": "KAGARI", "rank": "1ST LT.", "cs": "ZERO-1", "pers": "steady",
		"look": {"head": "human", "body": "female", "hair_style": 4, "hair": "#7a2230", "skin": 1, "eyes": "#d0a030", "suit": "#c0392b", "officer": false,
			"set4_hair": "bob", "hair_tint": true}},
	"tsukikage": {"slot": 2, "name": "TSUKIKAGE", "rank": "2ND LT.", "cs": "ZERO-2", "pers": "grim",
		"look": {"head": "human", "body": "female", "hair_style": 1, "hair": "#e8e6f0", "skin": 0, "eyes": "#c0392b", "suit": "#2c6ac0", "officer": false,
			"set4_hair": "medium", "hair_tint": true}},
	"hayabusa": {"slot": 3, "name": "HAYABUSA", "rank": "2ND LT.", "cs": "ZERO-3", "pers": "hothead",
		"look": {"head": "human", "body": "female", "hair_style": 0, "hair": "#2a2320", "skin": 1, "eyes": "#e0a020", "suit": "#e08a20", "officer": false,
			"set4_hair": "pixie"}},
}
## Zero wing's hair on the set 4 models as their portraits have it (the Developer 2026-11-02: "check the best girls have
## correct hair styles and coloration"): Kagari's crimson bob, Tsukikage's silver-white (the medium cut until a long
## straight style is made), Hayabusa's short black pixie. "hair_tint": the style's own colour tinted to the look's hair
## (Set4Pilot.set_hair_tint). Copied onto a roster's Zero wing members by ensure().
const ZERO_HAIR_KEYS := ["set4_hair", "hair_tint", "hair"]
## Heads only the player may wear (the Developer 2026-11-20: "restrict the frog / dog bodies and portraits in all
## modes, only the player gets to choose them (for now)"): a generated pilot whose callsign brings one gets a human face.
const PLAYER_ONLY_HEADS := ["frog", "doge"]
## The slots AI wingmates can fly: the stock flight's 01-04 but whichever a human flies (solo, a guest's own sortie and a host
## who leaves the lead to the AI: you fly 04, the AI 01-03; a host who leads, HOST SETTINGS > LEAD: list item 27: you fly 01,
## the AI 02-04). Filter out the humans (and Net.my_slot), or use ai_slots() for this machine's own lead slot.
const AI_SLOTS := [1, 2, 3, 4]
const BANKS := "res://audio/pilots/"

static var _pool := {}

static var live := false  # a sortie with generated wingmates is running
static var _slots := {}  # slot -> generated member, this sortie
static var _zero := {}  # slot -> Zero wing member, this sortie (their own recorded voices: not PilotRadio's)
static var _active := false  # a sortie with any roster pilot (generated or Zero) is running
const AWAY_KEY := "gen_away"  # (host) Pilots.server[AWAY_KEY]: client sortie id -> {"slot", "ids", "mission", "date"}
const OUTBOX := "gen_outbox"  # (client) Pilots.account[OUTBOX]: reports for the host, until it acks them
static var _away_sid := ""  # (client) my own sortie's id, while it's out
## Story missions whose cast is Zero wing (a mission JSON can say so too: "zero_wing": true).
const ZERO_STORIES := ["story_02"]
static var _zero_story := {}  # mission id -> bool (cache)
static var _ready_cache := {}  # voice key -> bank exists
static var _died := {}  # slot -> cause (this sortie)
static var _finished := false


## AI_SLOTS but the slot the lobby's lead human flies (04, or the host's 01: Net.lobby_slot_of_host): the WING board's and
## a solo sortie's three.
static func ai_slots() -> Array:
	var own := Net.lobby_slot_of_host() if Net.online() else -1
	if own < 1:
		own = Net.PLAYER_SLOT
	return AI_SLOTS.filter(func(s): return s != own)


static func pool() -> Dictionary:
	if _pool.is_empty():
		var d = Mods.read_json(POOL_PATH)
		_pool = d if d is Dictionary else {"callsigns": [], "voices": [], "lines": {}, "portraits": {}}
		_old_faces_of_mods(_pool.get("portraits", {}))
	return _pool


## THE FACES OF BEFORE 0.7.12 (tinted layers; their pictures are still in the game, for old saves' dead and for mods): id ->
## [body, chibi hair style, skin (-1 any), origin]. Out of the pool since the finished portraits (nd001..) came in, and a living
## pilot with one is given the closest of those (_upgrade_portraits).
const OLD_FACES := {
	"g00": ["female", 0, 0, "jp"], "g01": ["female", 2, 0, "jp"], "g02": ["female", 3, 0, "jp"], "g03": ["female", 4, 0, "sea"],
	"g04": ["female", 0, 1, "jp"], "g05": ["female", 1, 2, "sa"], "g06": ["female", 4, 0, "jp"], "g07": ["female", 0, 3, "af"],
	"g08": ["female", 2, 0, "jp"], "g09": ["female", 4, 0, "jp"], "g10": ["female", 2, 0, "ee"], "g11": ["female", 1, 0, "jp"],
	"g12": ["male", 0, 1, "jp"], "g13": ["male", 0, 1, "jp"], "g14": ["male", 4, 0, "jp"], "g15": ["male", 1, 1, "kr"],
	"g16": ["male", 0, 3, "af"], "g17": ["male", 2, 0, "jp"], "g18": ["male", 1, 2, "pl"], "g19": ["male", 0, 1, "jp"],
	"g20": ["male", 0, 0, "we"], "g21": ["male", 4, 0, "jp"], "g22": ["male", 1, 1, "sa"], "g23": ["male", 0, 1, "jp"],
	"g24": ["female", 2, 0, "jp"], "g25": ["female", 0, 0, "jp"], "g26": ["female", 1, 0, "kr"], "g27": ["female", 4, 3, "af"],
	"g28": ["female", 3, 0, "we"], "g29": ["female", 0, 0, "jp"], "g30": ["male", 4, 1, "jp"], "g31": ["male", 1, 1, "ee"],
	"g32": ["male", 0, 1, "jp"], "g33": ["male", 2, 1, "sea"], "g34": ["male", 0, 1, "jp"], "g35": ["male", 4, 1, "jp"],
	"f0": ["female", 0, -1, "jp"], "f1": ["female", 1, -1, "jp"], "f2": ["female", 2, -1, "jp"], "f3": ["female", 3, -1, "jp"],
	"f4": ["female", 4, -1, "jp"], "m0": ["male", 0, -1, "jp"], "m1": ["male", 1, -1, "jp"], "m2": ["male", 2, -1, "jp"],
	"m3": ["male", 3, -1, "jp"], "m4": ["male", 4, -1, "jp"],
}


## A mod made for an older version, with its own picture for one of those faces or a patch on its pool entry: that face stays in
## the pool (its patch laid on the entry as it was), and the pilots who wear it keep it.
static func _old_faces_of_mods(bank: Dictionary) -> void:
	for id: String in OLD_FACES:
		if not bank.has(id) and not Mods.replaces(PilotPortrait.DIR + id + ".png"):
			continue
		var o: Array = OLD_FACES[id]
		var e := {"body": o[0], "hair_style": o[1], "skin": o[2], "origin": o[3]}
		if bank.get(id) is Dictionary:
			e.merge(bank[id], true)
		bank[id] = e


## Does this voice have its bank (audio/pilots/<key>.wav + .json)?
static func voice_ready(key: String) -> bool:
	if not _ready_cache.has(key):
		_ready_cache[key] = ResourceLoader.exists(BANKS + key + ".wav") and FileAccess.file_exists(BANKS + key + ".json")
	return _ready_cache[key]


## Is this pool voice the one the player flies with (a designed tsf_* voice is both a player voice and a pool voice,
## the Developer 2026-11-20: "If a player is playing with voice 6, then the pool will exclude that voice from newly
## generated pilots (for now)")? New recruits and re-voices skip it; pilots who already have it keep it.
static func players_voice(key: String) -> bool:
	var me = Engine.get_main_loop().root.get_node_or_null("Pilots") if Engine.get_main_loop() is SceneTree else null
	return me != null and key != "" and String(me.flying_voice()) == key


## Is this pool voice in the ACTIVE casting (data/pilot_pool.json voices[].active, default true; the
## 2026-10 audition kept 12 female + 12 male, docs/voice_audition_2026-10.md)? Only active voices with a
## bank are drawn for NEW recruits. A retired voice keeps its bank and its entry: a living pilot who
## already has it keeps it (it is never re-voiced for being retired).
static func voice_active(v: Dictionary) -> bool:
	return bool(v.get("active", true)) and voice_ready(String(v["key"]))


static func voice_def(key: String) -> Dictionary:
	for v in pool().get("voices", []):
		if v["key"] == key:
			return v
	return {}


# --- the roster ---

static func roster() -> Dictionary:
	var r = Pilots.server.get(KEY)
	return r if r is Dictionary else {}


static func rules() -> Dictionary:
	if _rules.is_empty():
		var d = Mods.read_json(RULES_PATH) if FileAccess.file_exists(RULES_PATH) else null
		_rules = d if d is Dictionary else {}
		var defaults := {"size": 3, "female_share": 0.75, "per_fallen_zero": 0}
		for k in defaults:
			if not _rules.has(k):
				_rules[k] = defaults[k]
	return _rules


## How many living GENERATED pilots the roster keeps (Zero wing not counted).
static func target_size() -> int:
	var fz := (roster().get("zero_fallen", {}) as Dictionary).size()
	return maxi(1, int(rules()["size"]) + int(rules()["per_fallen_zero"]) * fz)


## The living generated pilots (not Zero wing).
static func generated() -> Array:
	return living().filter(func(m): return not m.has("zero"))


## Recruits who haven't been welcomed yet: they wait in the briefing room (not the hub) until the
## next sortie briefing opens with Kurenai's welcome (welcome_steps), then join the lounge roster.
static func newcomers() -> Array:
	return generated().filter(func(m): return bool(m.get("new", false)))


## A briefing's welcome for the newcomers (both lobbies): the steps it opens with, the welcomed pilots' ids added
## to `ids`. (A story's own briefer skips it; a sortie's, Kuze briefing the modular LASERJAGD, doesn't: the captain
## welcomes the newcomers first, in her own voice and portrait.)
static func welcome_pre(m: Dictionary, ids: Array) -> Array:
	if not for_mission(Game.mission_id) or (m.has("briefer") and not m.has("sortie_roll")):
		return []
	var news := newcomers()
	ids.append_array(news.map(func(n): return String(n["id"])))
	var pre := welcome_steps(news)
	if m.has("briefer"):
		for st in pre:
			st["briefer"] = {"name": "CAPT. KURENAI", "portrait": "kurenai"}
	if not pre.is_empty():
		LogBatch.out("BRIEFING WELCOME %s: %s" % [pre[0].get("line", ""), String(pre[0].get("en", ""))])
	return pre


## The briefing is over: the welcomed newcomers join the roster (the host writes it, and sends everyone the record).
static func welcome_done(ids: Array) -> void:
	if not ids.is_empty() and welcomed(ids) and Net.is_host() and Net.online():
		Net.send_lounge("server", Pilots.server)


## Host / solo, after the briefing that welcomed them: they're part of the lounge roster now.
## Returns whether anything changed (the caller syncs the server record to the clients).
static func welcomed(ids: Array) -> bool:
	if Net.role == "client":
		return false
	var changed := false
	for m in generated():
		if bool(m.get("new", false)) and String(m["id"]) in ids:
			m.erase("new")
			changed = true
	if changed:
		Pilots.save_server()
		LogBatch.out("PILOTGEN WELCOMED %s" % str(ids))
	return changed


## Host / solo: make sure the base has a roster and target_size() living generated pilots on it
## (trimming a larger one: _trim). Returns the recruits added (empty if none). Clients never
## generate: they fly with the host's (synced) roster.
static func ensure(save := true) -> Array:
	if Net.role == "client":
		return []
	var r := roster()
	var founding := r.is_empty()  # (the first roster's pilots are simply there: no welcome)
	if r.is_empty():
		var seed := _test_seed()
		if seed < 0:
			seed = absi(int(Time.get_unix_time_from_system() * 1000.0) ^ (randi() << 8)) % 2147483647
		r = {"seed": seed, "next": 0, "members": [], "fallen": []}
		Pilots.server[KEY] = r
	var changed := _revoice(r)
	if not r.has("zero_fallen"):  # (a roster from before Zero wing joined it: they report in, at the front)
		r["zero_fallen"] = {}
		var zi := 0
		for zid in ZERO:
			(r["members"] as Array).insert(zi, _zero_member(zid))
			zi += 1
		changed = true
	if Pilots._testing:  # (tests: --zero-fly=tsukikage,kagari: those Zero wing pilots recruited, as RECRUITMENT does it)
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--zero-fly="):
				for m in r["members"]:
					if m.has("zero") and String(m["zero"]) in a.substr(11).split(",") and not bool(m.get("flies", false)):
						m["flies"] = true
						m.erase("flight")
						changed = true
	if _trim(r):
		changed = true
	if _upgrade_portraits(generated() + r.get("cands", [])):
		changed = true
	for m in r["members"]:
		if String((m["look"] as Dictionary).get("who", "")) != String(m["id"]):  # (whose look it is: CustomPilots finds a player's own character by it)
			m["look"]["who"] = m["id"]
			changed = true
		if PilotRanks.migrate_member(m):  # (a member from before PILOT CLASS)
			changed = true
		if m.has("zero") and ZERO.has(String(m["zero"])):  # (their hair as their portraits: ZERO_HAIR_KEYS)
			var canon: Dictionary = ZERO[String(m["zero"])]["look"]
			for k in ZERO_HAIR_KEYS:
				if canon.has(k) and (m["look"] as Dictionary).get(k) != canon[k]:
					m["look"][k] = canon[k]
					changed = true
		if ensure_age(m):  # (a member from before ages)
			changed = true
	var added := []
	# THE FLIGHT LEAD: recruiting with nobody credible to fly 01 (the squad died, rookies left): the first
	# recruit is a transfer-in veteran to lead (make_lead); the rest the usual recruits.
	var need_lead := generated().size() < target_size() and not player_leads() and not has_lead()
	while generated().size() < target_size():
		# (THE TWO-FLIGHT WING: command's floor takes the RECRUITMENT list's first candidate first: Recruitment)
		var p := Recruitment.take_for_command() if not founding else {}
		if p.is_empty():
			p = generate(int(r["seed"]), int(r["next"]), _taken())
			r["next"] = int(r["next"]) + 1
			# PILOT CLASS (scripts/pilot_ranks.gd): mostly a class below the host's pilot to the same, rarely a transfer above
			p["class"] = PilotRanks.recruit_class(int(r["seed"]), int(p["k"]), PilotRanks.player_class())
			p["class_done"] = {}
		if need_lead:
			need_lead = false
			_lead_from(p, int(r["seed"]))
		ensure_age(p)
		if not founding:
			p["new"] = true  # (first seen seated in the briefing room, welcomed at the next sortie briefing)
			if not p.has("assigned"):
				p["assigned"] = "command"  # (the RECRUITMENT tab: ASSIGNED BY COMMAND)
		(r["members"] as Array).append(p)
		added.append(p)
	# THE TWO-FLIGHT WING (docs/two_flight_wing.md): the floor is met but nobody living can credibly lead and the
	# wing has a vacancy: command assigns a transfer-in veteran at once (never left to the RECRUITMENT list).
	if not founding and not player_leads() and Recruitment.vacancies() > 0 and not has_lead():
		var p := generate(int(r["seed"]), int(r["next"]), _taken())
		r["next"] = int(r["next"]) + 1
		p["class_done"] = {}
		_lead_from(p, int(r["seed"]))
		ensure_age(p)
		p["new"] = true
		(r["members"] as Array).append(p)
		added.append(p)
	if FlightTwo.organise():  # (the two flights: everyone in one, flight 1's lead in it)
		changed = true
	if (not added.is_empty() or changed) and save:
		Pilots.save_server()
	return added


## A recruit made the transfer-in flight lead (command's assignment: the RECRUITMENT tab's ASSIGNED BY COMMAND).
static func _lead_from(p: Dictionary, seed: int) -> void:
	make_lead(p, seed)
	p["assigned"] = "lead"
	p.erase("record")
	p.erase("age")  # (banded again by the veteran's class)
	LogBatch.out("PILOTGEN LEAD TRANSFER %s: %s" % [describe(p), p["transfer"]["line"]])


## A generated pilot's age (the Developer 2026-10-21): fixed once, seeded from their id, banded by the
## pilot class they joined with. TSF training starts at about 15-16 and takes about three years, so
## graduation is 18 at the earliest: nobody under 18 flies. Zero wing's are authored (data/characters.json).
const AGE_BANDS := {"ROOKIE": [19, 20], "PILOT": [20, 22], "VETERAN": [22, 25], "ACE": [23, 27], "KENSEI": [25, 29]}


## Gives the member an age if they have none (returns whether it did).
static func ensure_age(m: Dictionary) -> bool:
	if m.has("zero") or m.has("age"):
		return false
	var b: Array = AGE_BANDS.get(PilotRanks.of(m), AGE_BANDS["ROOKIE"])
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("age:" + String(m.get("id", "")))
	m["age"] = maxi(18, rng.randi_range(int(b[0]), int(b[1])))
	return true


## A living pilot whose voice is no longer in the pool (taken out of it: data/pilot_pool.json
## "reserved_voices", e.g. Kirishima's) gets another, the same one every time for the same roster:
## seeded from the roster seed and the recruit's number; the pilot's own gender, a voice that suits
## their personality if there is one, one nobody else living has if there is one. Returns whether any changed.
static func _revoice(r: Dictionary) -> bool:
	var P := pool()
	var changed := false
	for m in r.get("members", []):
		if String(m.get("status", "active")) == "kia" or m.has("zero") or not voice_def(String(m.get("voice", ""))).is_empty():
			continue
		var rng := RandomNumberGenerator.new()
		rng.seed = (int(r.get("seed", 0)) * 1000003 + int(m.get("k", 0)) * 7919 + 101) & 0x7fffffffffffffff
		var body := String((m.get("look", {}) as Dictionary).get("body", "male"))
		var tk := _taken()["voice"] as Dictionary
		var all: Array = (P["voices"] as Array).filter(func(v): return String(v.get("gender", "")) == body)
		var ready := all.filter(func(v): return voice_active(v) and not players_voice(String(v["key"])))  # (a re-voice draws from the active casting)
		if ready.is_empty():
			ready = all.filter(func(v): return voice_ready(String(v["key"])))
		var src: Array = ready if not ready.is_empty() else all
		for pick in [func(v): return not tk.has(v["key"]) and String(m.get("pers", "")) in (v["fits"] as Array), func(v): return not tk.has(v["key"]), func(_v): return true]:
			var c: Array = src.filter(pick)
			if not c.is_empty():
				src = c
				break
		if src.is_empty():
			continue
		var was := String(m.get("voice", ""))
		m["voice"] = String(src[rng.randi() % src.size()]["key"])
		changed = true
		LogBatch.out("PILOTGEN %s \"%s\": voice %s is reserved, re-voiced %s" % [m.get("given", ""), m.get("callsign", ""), was, m["voice"]])
	return changed


## A roster with more living generated pilots than target_size() (from before the 3-pilot rule): the
## surplus are transferred to other units, quietly: off the roster, NOT on the Hall of Heroes (they
## live), their callsigns retired (r["transferred"]). Kept: anyone the player has a romance or
## memory files with, or who is out on a client's sortie (never removed, even past the size), then
## the most sorties, kills, and the longest serving. Returns whether anyone went (`transfers` lists them).
static func _trim(r: Dictionary) -> bool:
	var gen: Array = (r.get("members", []) as Array).filter(func(m): return String(m.get("status", "active")) != "kia" and not m.has("zero"))
	var n := Recruitment.max_generated()  # (THE TWO-FLIGHT WING: the wing's strength, 7 with Zero wing; was the 3-pilot size)
	if gen.size() <= n:
		return false
	var prot := _protected_ids()
	var ranked := gen.duplicate()
	ranked.sort_custom(func(a, b):
		var pa: bool = prot.has(String(a["id"]))
		var pb: bool = prot.has(String(b["id"]))
		if pa != pb:
			return pa
		if int(a.get("sorties", 0)) != int(b.get("sorties", 0)):
			return int(a.get("sorties", 0)) > int(b.get("sorties", 0))
		if int(a.get("kills", 0)) != int(b.get("kills", 0)):
			return int(a.get("kills", 0)) > int(b.get("kills", 0))
		return int(a.get("k", 0)) < int(b.get("k", 0)))
	var gone := []
	for i in ranked.size():
		if i >= n and not prot.has(String(ranked[i]["id"])):
			gone.append(ranked[i])
	if gone.is_empty():
		return false
	if not r.has("transferred"):
		r["transferred"] = []
	for m in gone:
		(r["members"] as Array).erase(m)
		(r["transferred"] as Array).append({"id": m["id"], "callsign": m["callsign"], "full": full_name(m), "rank": m.get("rank", ""),
			"sorties": int(m.get("sorties", 0)), "kills": int(m.get("kills", 0)), "date": Time.get_date_string_from_system()})
		LogBatch.out("PILOTGEN TRANSFERRED %s (%d sorties, %d kills) to another unit" % [full_name(m), int(m.get("sorties", 0)), int(m.get("kills", 0))])
	transfers = gone
	return true


## Generated pilots the roster must not drop: a romance (this pilot's own, or the base's claims),
## memory files on this machine (CharMemory, any of its pilots), or out on a client's sortie.
static func _protected_ids() -> Dictionary:
	var out := {}
	var rom = Pilots.me.get("romance", {})
	if rom is Dictionary and String(rom.get("with", "")).begins_with("gen:"):
		out[String(rom["with"]).substr(4)] = true
	var claims = (Pilots.server.get("romance", {}) as Dictionary).get("claims", {}) if Pilots.server.get("romance") is Dictionary else {}
	if claims is Dictionary:
		for cid in claims:
			if String(cid).begins_with("gen:"):
				out[String(cid).substr(4)] = true
	var root := CharMemory.root()
	var d := DirAccess.open(root)
	if d != null:
		for owner in d.get_directories():
			for f in DirAccess.get_files_at(root + "/" + owner):
				if f.begins_with("gen_") and f.ends_with(".json"):
					out[f.substr(4, f.length() - 9)] = true
	for sid in Pilots.server.get(AWAY_KEY, {}):
		for id in (Pilots.server[AWAY_KEY][sid] as Dictionary).get("ids", []):
			out[String(id)] = true
	for id in FlightTwo.out_crew():  # (airborne with flight 2: docs/two_flight_wing.md)
		out[String(id)] = true
	return out


static func _test_seed() -> int:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--pilot-seed="):
			return int(a.substr(13))
	return -1


static func living() -> Array:
	return (roster().get("members", []) as Array).filter(func(m): return String(m.get("status", "active")) != "kia")


# --- Zero wing ---

static func _zero_member(zid: String) -> Dictionary:
	var z: Dictionary = ZERO[zid]
	return {"id": "zero:" + zid, "zero": zid, "k": -1, "callsign": z["name"], "ja": "", "given": "", "surname": "", "origin": "jp",
		"rank": z["rank"], "pers": z["pers"], "voice": "", "look": (z["look"] as Dictionary).duplicate(), "status": "active",
		"sorties": 0, "kills": 0, "born": Time.get_date_string_from_system(),
		"class": String(PilotRanks.data().get("zero_start", "VETERAN")), "class_done": {}}


## Is this Zero wing pilot ("kagari", "tsukikage", "hayabusa") alive in the sortie record? (Story
## missions ignore it: they keep the canon cast.) An unknown id or no roster yet: alive.
static func zero_alive(zid: String) -> bool:
	return not (roster().get("zero_fallen", {}) as Dictionary).has(zid)


## Her Hall of Heroes entry if she fell in a sortie ({} = alive).
static func zero_fallen(zid: String) -> Dictionary:
	return (roster().get("zero_fallen", {}) as Dictionary).get(zid, {})


## THE ZERO WING STAYS OUT OF THE SORTIES UNLESS RECRUITED. The Developer 2026-11-23, on the multiplayer sortie wing: "Yes, keep
## them out" ("never use single player characters like Kagari etc unless I specifically say so"): Kagari, Tsukikage and Hayabusa
## are the singleplayer story's; a sortie's AI slots are the base's generated pilots. Then 2026-12-21: "kagari, tsuki hayabusa all
## quite popular and people want them in their general multiplayer sorties ... can you add them so they can be recruited": the
## host RECRUITS one on the MISSION BOARD's RECRUITMENT tab (Recruitment.recruit: "flies" on her roster member, saved and synced
## with the roster; BACK TO THE BASE, Recruitment.release, takes it off). Recruited, she flies as she did before 2026-11-23: her
## own slot only (the picks, the default fill, Kagari 01 as the lead), in one of the flights (FlightTwo.in_wing), and mortal
## there. Nobody is recruited by default (every save, old and new). Story missions keep their canon cast either way.
## false: the 2026-11-23 rule whole (none listed on the tab, and a recruited one stays at the base).
const ZERO_RECRUIT := true


## Does this roster member fly the sorties? A generated pilot always; a Zero wing pilot only once recruited (zero_flies).
static func flies(m: Dictionary) -> bool:
	return not m.has("zero") or zero_flies(m)


## A Zero wing pilot the host recruited into the sorties (ZERO_RECRUIT above)?
static func zero_flies(m: Dictionary) -> bool:
	return ZERO_RECRUIT and m.has("zero") and bool(m.get("flies", false))


## The living Zero member who flies wing slot s ({} = none: dead, s isn't one of theirs, or she isn't recruited).
static func _zero_for(s: int) -> Dictionary:
	for m in living():
		if zero_flies(m) and int(ZERO.get(String(m["zero"]), {}).get("slot", -1)) == s:
			return m
	return {}


## The AI slots -> who flies them. The WING picks first (`picks`: the MISSION BOARD's WING section;
## a slot picked "" stays empty), then the default fill for any slot without a valid pick: a living
## Zero pilot in her own slot, else the most experienced available generated pilot (a Zero pilot whose
## slot a human has sits this one out). Both ends agree (the picks are synced, see `picks`).
static func assign(ai: Array, use_picks := true) -> Dictionary:
	var out := {}
	var used := {}
	var sorted_ai := ai.duplicate()
	sorted_ai.sort()
	var empty := {}
	if not player_leads() and LEAD_SLOT in sorted_ai and not (use_picks and picks.has(LEAD_SLOT) and String(picks[LEAD_SLOT]) == ""):
		# THE FLIGHT LEAD first: 01 is the most senior available pilot (or the board's pick if not junior to
		# them). (The board never leaves 01 empty: set_pick refuses it; an empty pick forced past it stays empty.)
		var saved := picks
		if not use_picks:
			picks = {}
		var lead := resolve_lead()
		picks = saved
		if not lead.is_empty():
			out[LEAD_SLOT] = lead
			used[String(lead["id"])] = true
	if use_picks:
		for s in sorted_ai:
			if out.has(s):
				continue
			if not picks.has(int(s)):
				continue
			var id := String(picks[int(s)])
			if id == "":
				empty[s] = true
				continue
			var m := by_id(id)
			if not m.is_empty() and not used.has(id) and unavailable(m, int(s)) == "" and flies(m):
				out[s] = m
				used[id] = true
	var no_zero := OS.get_cmdline_user_args().has("--no-zero")  # tests: generated pilots in every AI slot (Zero wing waits)
	# THE TWO-FLIGHT WING (docs/two_flight_wing.md): flight 1's own first (its Zero wing pilot in her slot, then
	# its generated pilots, the most experienced first), then anyone else at home (flight 2's: attached).
	var gen := experienced()
	var g1 := gen.filter(func(m): return int(m.get("flight", 0)) != 2)
	var g2 := gen.filter(func(m): return int(m.get("flight", 0)) == 2)
	for s in sorted_ai:
		if out.has(s) or empty.has(s):
			continue
		var z := {} if no_zero else _zero_for(int(s))
		var z_ok: bool = not z.is_empty() and not used.has(String(z["id"])) and unavailable(z, int(s)) == ""
		for pass_i in 4:
			if out.has(s):
				break
			if pass_i == 0 or pass_i == 2:  # (her own slot: flight 1's first, a flight 2 Zero pilot after flight 1's generated)
				if z_ok and (int(z.get("flight", 0)) != 2) == (pass_i == 0):
					out[s] = z
					used[z["id"]] = true
				continue
			for m in (g1 if pass_i == 1 else g2):
				if not used.has(String(m["id"])) and unavailable(m, int(s)) == "":
					out[s] = m
					used[m["id"]] = true
					break
	if use_picks:
		# THE MERC ACE (below): the hired mercs over the slots they take; the roster pilot there stays home.
		var ms := merc_slots(ai, out)
		var crew := merc_crew()
		for i in mini(ms.size(), crew.size()):
			out[ms[i]] = crew[i]
	return out


# --- the WING: which lounge pilots the player brings (the MISSION BOARD's WING section) ---
##
## Picks: slot -> roster id, "" = left empty on purpose (a smaller flight: harder). A slot with no entry
## gets the default fill (assign). The board edits them (whoever primes the sortie: its leader); the
## lounge's "prime" / "wing" messages carry them, and at launch the leader resolves them for the slots
## the AI actually fly and sends that in the sortie announcement ("wing": apply_wire), so every machine
## in the flight flies exactly the same people. Zero wing fly only their own slot numbers (their
## recorded radio lines are that slot's: Kagari 01, Tsukikage 02, Hayabusa 03); generated pilots fill
## any slot. "No fly alone": with no other human in the flight, at least one AI slot must be filled.
static var picks := {}
## Later (the Developer: "for now, no refuse"): a pilot who won't fly. Unset = nobody refuses. Set it to
## func(member: Dictionary, slot: int) -> String, a reason ("" = willing); the board greys them out
## with it and assign() skips them.
static var refusal := Callable()
static var last_wire := {}  # the sortie announcement's resolved wing this machine applied (tests)


static func by_id(id: String) -> Dictionary:
	for m in living():
		if String(m["id"]) == id:
			return m
	return {}


## Generated pilots, the most experienced first (sorties, then kills; roster order breaks ties).
static func experienced() -> Array:
	var gen := living().filter(func(m): return not m.has("zero"))
	var idx := {}
	for i in gen.size():
		idx[gen[i]["id"]] = i
	gen.sort_custom(func(a, b):
		if int(a.get("sorties", 0)) != int(b.get("sorties", 0)):
			return int(a.get("sorties", 0)) > int(b.get("sorties", 0))
		if int(a.get("kills", 0)) != int(b.get("kills", 0)):
			return int(a.get("kills", 0)) > int(b.get("kills", 0))
		return int(idx[a["id"]]) < int(idx[b["id"]]))
	return gen


# --- the FLIGHT LEAD (the Developer 2026-10-22, docs/pilot_gen.md "The flight lead") ---
##
## "It's more fun to just be a random soldier rather than the leader": slot 01 (the flight lead, the SL)
## is always an AI pilot of credible seniority, never the player:
##   * assign() gives slot 01 the most senior available roster pilot (military rank, then PILOT CLASS,
##     then sorties, kills; roster order breaks ties). The board can pick another for 01 only if they're
##     not junior to that one (rank, class), and can't leave 01 empty; the lead isn't free for 02 / 03.
##   * ensure(): when the roster recruits and no living pilot who can fly 01 is lead_ok() (at least the
##     player's rank and class, never a rookie: e.g. the squad died and only rookies are left), the first
##     recruit is a TRANSFER-IN VETERAN (make_lead: a rank above the player's, a VETERAN or better, a
##     service record, "transfer": the shattered Kyushu unit they came from). Their welcome names them
##     the new flight lead. The rest are the usual recruits.
##   * Missions: StorySortie.sl() makes the most senior living AI pilot the acting lead when 01 is down
##     (never a panicking one); a human only when no AI pilot is left.
##   * Co-op: humans fly their own slots (04, 03, 02); the base's recruits are the host's. A senior human
##     is never put in 01: an AI veteran leads (the classes of everyone in the lobby count for lead_ok).
## Off switch for later (the player leading from 01): player_leads() (data/pilot_roster.json
## "player_leads", the base's server record "player_leads", or --player-leads): the rule is skipped.
## Zero wing's Kagari (01, a canon VETERAN) is always lead_ok while she lives.

const LEAD_SLOT := 1


## The player may lead (the rule above is off). Default false.
static func player_leads() -> bool:
	if "--player-leads" in OS.get_cmdline_user_args():
		return true
	if Pilots.server.has("player_leads"):
		return bool(Pilots.server["player_leads"])
	return bool(rules().get("player_leads", false))


## Seniority, highest first: [rank, class, sorties, kills].
static func seniority(m: Dictionary) -> Array:
	return [PilotRanks.rank_index(String(m.get("rank", "2ND LT."))), PilotRanks.index(PilotRanks.of(m)), int(m.get("sorties", 0)), int(m.get("kills", 0))]


## Is a more senior than b (rank, class, sorties, kills)?
static func senior_to(a: Dictionary, b: Dictionary) -> bool:
	var sa := seniority(a)
	var sb := seniority(b)
	for i in sa.size():
		if int(sa[i]) != int(sb[i]):
			return int(sa[i]) > int(sb[i])
	return false


## a junior to b in rank or class (sorties don't make a lead junior)?
static func junior_to(a: Dictionary, b: Dictionary) -> bool:
	var sa := seniority(a)
	var sb := seniority(b)
	return int(sa[0]) < int(sb[0]) or (int(sa[0]) == int(sb[0]) and int(sa[1]) < int(sb[1]))


## The pilots the lead is measured against: the host's pilot's rank (a premade / no pilot: a 2ND LT.),
## the highest class among the host's pilot and the humans in the lobby (Net.classes). {rank, class}.
static func player_seniority() -> Dictionary:
	var rk := 0
	if Pilots.persona.is_empty() and not Pilots.me.is_empty():
		rk = PilotRanks.rank_index(String(Pilots.me.get("rank", "2ND LT.")))
	var ci := PilotRanks.index(PilotRanks.player_class())
	for s in Net.classes:
		if String(Net.classes[s]) in PilotRanks.ids():
			ci = maxi(ci, PilotRanks.index(String(Net.classes[s])))
	return {"rank": maxi(rk, 0), "class": ci}


## Can this roster pilot credibly lead the flight? Kagari (Zero-1): always. A generated pilot: at least
## the player's rank, at least their class (an ACE at most: the hidden class is the player's alone), and
## never a ROOKIE.
static func lead_ok(m: Dictionary, ps: Dictionary = {}) -> bool:
	if m.is_empty():
		return false
	if m.has("zero"):
		return int(ZERO.get(String(m["zero"]), {}).get("slot", -1)) == LEAD_SLOT
	if ps.is_empty():
		ps = player_seniority()
	var s := seniority(m)
	var ace := PilotRanks.index("ACE")
	var need_c := maxi(PilotRanks.index("PILOT"), mini(int(ps["class"]), ace))
	return int(s[0]) >= int(ps["rank"]) and int(s[1]) >= need_c


## The living pilots who could fly 01 (generated, and Kagari once recruited: zero_flies), the most senior first.
static func lead_candidates(test_flags := true) -> Array:
	var no_zero := test_flags and (OS.get_cmdline_user_args().has("--no-zero") or OS.get_cmdline_user_args().has("--gen-wing"))
	var out := living().filter(func(m): return not m.has("zero") or (not no_zero and zero_flies(m) and int(ZERO.get(String(m["zero"]), {}).get("slot", -1)) == LEAD_SLOT))
	var idx := {}
	for i in out.size():
		idx[out[i]["id"]] = i
	out.sort_custom(func(a, b):
		# (THE TWO-FLIGHT WING: equal in rank and class, flight 1's own first, so flight 2's sorties don't swap the
		# flights' leads back and forth: FlightTwo.organise)
		var fa := int(a.get("flight", 0)) == 2
		var fb := int(b.get("flight", 0)) == 2
		if fa != fb and not junior_to(a, b) and not junior_to(b, a):
			return fb
		if senior_to(a, b) or senior_to(b, a):
			return senior_to(a, b)
		return int(idx[a["id"]]) < int(idx[b["id"]]))
	return out


## Has the base a credible lead (any living pilot who could fly 01 is lead_ok)?
static func has_lead() -> bool:
	var ps := player_seniority()
	return lead_candidates(false).any(func(m): return lead_ok(m, ps))


## Who flies 01 (the board's pick if they're not junior to the most senior available, else that one;
## {} = nobody available). `used`: ids already flying.
static func resolve_lead(used: Dictionary = {}) -> Dictionary:
	var c := lead_candidates().filter(func(m): return not used.has(String(m["id"])) and _unavailable_base(m, LEAD_SLOT) == "")
	if c.is_empty():
		return {}
	var best: Dictionary = c[0]
	var pid := String(picks.get(LEAD_SLOT, ""))
	if pid != "" and pid != String(best["id"]):
		for m in c:
			if String(m["id"]) == pid and not junior_to(m, best):
				return m
	return best


## A recruit made a TRANSFER-IN VETERAN to lead the flight: a rank above the player's (a captain at
## most), a VETERAN at least (the player's class if higher, an ACE at most), a service record, the unit
## they came from (data/pilot_roster.json "lead_transfer": units shattered in Kyushu, survivors reassigned)
## and a line about it. Deterministic (the roster seed and the recruit's number).
static func make_lead(p: Dictionary, seed: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = (seed * 48271 + int(p.get("k", 0)) * 2246822519 + 31) & 0x7fffffffffffffff
	var ps := player_seniority()
	var ri := clampi(int(ps["rank"]) + 1, 1, PilotRanks.RANK_ORDER.size() - 1)
	p["rank"] = PilotRanks.RANK_ORDER[ri]
	var ci := clampi(maxi(PilotRanks.index("VETERAN"), int(ps["class"])), 0, PilotRanks.index("ACE"))
	p["class"] = PilotRanks.ids()[ci]
	p["class_done"] = {}
	var ace: bool = String(p["class"]) == "ACE"
	p["sorties"] = rng.randi_range(26, 40) if ace else rng.randi_range(14, 24)
	p["kills"] = int(p["sorties"]) * rng.randi_range(22, 44 if ace else 34)
	(p["look"] as Dictionary)["officer"] = ri >= 2 or rng.randf() < 0.5
	var lt: Dictionary = rules().get("lead_transfer", {})
	var units: Array = lt.get("units", [{"en": "Western Army TSF battalion", "ja": "西部方面軍の戦術機大隊"}])
	var lines: Array = lt.get("lines", ["Transferred in from the {unit} after it was shattered in Kyushu."])
	var u: Dictionary = units[rng.randi() % units.size()]
	p["transfer"] = {"from": String(u.get("en", "")), "from_ja": String(u.get("ja", "")), "lead": true,
		"line": String(lines[rng.randi() % lines.size()]).format({"unit": String(u.get("en", ""))}), "date": Time.get_date_string_from_system()}


## Roster ids out on a sortie this machine isn't part of -> who took them ("SAKURA"): from the lounge
## ticker (Net.sorties: every sortie announcement carries its resolved wing).
static func out_ids() -> Dictionary:
	var out := {}
	var me := Net.lobby_slot()
	for k in Net.sorties:
		var d: Dictionary = Net.sorties[k]
		if me in (d["slots"] as Array):
			continue
		var w = d.get("wing", {})
		if w is Dictionary:
			for s in w:
				if String(w[s]) != "":
					out[String(w[s])] = ", ".join(d.get("names", []))
	for id in FlightTwo.out_crew():  # (THE TWO-FLIGHT WING: flight 2 out on its own sortie)
		out[String(id)] = FlightTwo.flight_name()
	return out


## Why m can't fly slot s ("" = they can). The flight lead (player_leads off): 01 only for a pilot not
## junior to the most senior available; the one leading isn't free for 02 / 03.
static func unavailable(m: Dictionary, s: int) -> String:
	var why := _unavailable_base(m, s)
	if why != "" or player_leads() or Net.host_leads():
		return why  # (HOST SETTINGS > LEAD: YOU, list item 27: the host flies 01, so the senior pilot may fly any other slot)
	var lead := resolve_lead()
	if s == LEAD_SLOT:
		var best: Array = lead_candidates().filter(func(o): return _unavailable_base(o, LEAD_SLOT) == "")
		if not best.is_empty() and junior_to(m, best[0]):
			return "JUNIOR: %s LEADS" % String(best[0]["callsign"])
	elif not lead.is_empty() and String(lead["id"]) == String(m.get("id", "")):
		return "LEADS THE FLIGHT (01)"
	return ""


static func _unavailable_base(m: Dictionary, s: int) -> String:
	if m.has("zero"):
		var zs := int(ZERO.get(String(m["zero"]), {}).get("slot", -1))
		if zs != s:
			return "FLIES 0%d ONLY" % zs
		if zero_out_with() != "":
			return "OUT WITH " + zero_out_with()
	var o := out_ids()
	if o.has(String(m["id"])):
		return "OUT WITH " + String(o[m["id"]])
	if refusal.is_valid():
		return String(refusal.call(m, s))
	return ""


## The pick list for slot s: her own Zero pilot (if she lives), then the generated pilots, most
## experienced first. Unavailable ones are listed too (the board greys them with the reason).
static func choices(s: int) -> Array:
	var out := []
	var z := _zero_for(s)
	if not z.is_empty():
		out.append(z)
	out.append_array(experienced())
	return out


## The board's AI slots (no human in the lobby on them, not mine) resolved: slot -> member ({} = empty).
static func board_wing(ai: Array) -> Dictionary:
	var who := assign(ai)
	var out := {}
	for s in ai:
		out[int(s)] = who.get(s, {})
	return out


## Make the picks explicit for these slots (what the board shows), so an edit keeps the rest as seen.
static func fix_picks(ai: Array) -> void:
	var who := board_wing(ai)
	for s in who:
		if is_merc(who[s]):
			continue  # (a MERC ACE's slot: the pick under it kept as it was, for when the hire's gone)
		picks[s] = String((who[s] as Dictionary).get("id", ""))


## The board: put m (id; "" = leave empty) in slot s. A pilot already in another slot swaps with
## whoever had s (if they may fly that slot; else it's left empty). alone = no other human in the
## lobby: the last AI wingman can't be taken off ("no fly alone"). Returns "" or why not.
static func set_pick(ai: Array, s: int, id: String, alone: bool) -> String:
	fix_picks(ai)
	# (FLYING ALONE, the Developer 2026-12-15: "launch sortie solo from mission board and playtesting menu": every slot may be
	# left empty now, the lead's too once the others are; `alone` no longer refuses the last wingman)
	var others := ai.filter(func(o): return int(o) != s and String(picks.get(int(o), "")) != "")
	if id == "" and s == LEAD_SLOT and not player_leads() and not resolve_lead().is_empty() and not others.is_empty():
		return "THE FLIGHT NEEDS ITS LEAD"
	var was := String(picks.get(s, ""))
	if id != "":
		var m := by_id(id)
		if m.is_empty():
			return "NOT ON THE ROSTER"
		var why := unavailable(m, s)
		if why != "":
			return why
		for o in ai:
			if int(o) != s and String(picks.get(int(o), "")) == id:
				var wm := by_id(was)
				picks[int(o)] = was if not wm.is_empty() and unavailable(wm, int(o)) == "" else ""
	picks[s] = id
	_left_empty = ai.filter(func(o): return String(picks.get(int(o), "")) == "")
	return ""


static var _left_empty := []  # the WING slots left empty on the board here (set_pick)


## The WING for the next sortie: filled afresh from who's at home, but the slots you left empty stay empty till you fill them (a player
## 2026-12-15, flying alone: "the flight roster repopulates itself after the sortie").
static func next_picks() -> void:
	picks = {}
	for s in _left_empty:
		picks[int(s)] = ""
	merc_hired = 0  # (THE MERC ACE: hired for one sortie; the next one hires afresh)
	_merc_crew = []


## Slot -> roster id ("" = empty) for these AI slots, resolved now (the sortie announcement's "wing").
static func wing_wire(ai: Array) -> Dictionary:
	var who := assign(ai)
	var out := {}
	for s in ai:
		out[str(int(s))] = String((who.get(s, {}) as Dictionary).get("id", ""))
	return out


## Picks from a message (the prime / wing messages, the sortie announcement): sanitised.
static func apply_wire(w) -> void:
	picks = parse_wire(w)


static func parse_wire(w) -> Dictionary:
	var out := {}
	if w is Dictionary:
		for k in w:
			var s := int(String(k)) if String(k).is_valid_int() else 0
			if s in AI_SLOTS:
				out[s] = String(w[k]).substr(0, 32)
	return out


static func picks_wire() -> Dictionary:
	var out := {}
	for s in picks:
		out[str(int(s))] = String(picks[s])
	return out


## The conversation window's id for a roster pilot: a Zero pilot's characters.json persona, else "gen:<id>".
static func chat_id(m: Dictionary) -> String:
	return String(m["zero"]) if m.has("zero") else "gen:" + String(m.get("id", ""))


# --- THE TSF EACH PILOT FLIES (the Developer 2026-12-22: "allow TSF selection for pilots through the mission board
# somewhere, based on rank") ---
##
## The host's pick per roster pilot, on the MISSION BOARD's WING rows (MissionBoard.wing_tsf): the member's "tsf" in the base's
## server record, so it's saved, follows the pilot into any slot and reaches every guest with the rest of the record. What a
## class may fly: data/pilot_ranks.json "tsf" (PilotRanks.machines). Looks only: an AI's flight and armour are its own.
static var _tsf := {}  # slot -> style, this sortie's AI wing (plan_tsf)
const WingLiveries := preload("res://scripts/wing_liveries.gd")
static var _liv := {}  # slot -> the look the player gave them, the same (plan_tsf)
static var _liv_wire := {}  # ... as a pilot joining under way is sent it (JoinRun)
static var told_liv = null  # (joining under way) what the host says its wing wears; null: any other start


## The machine this pilot flies: their pick while their class allows it and this PC has it, else the AI's usual one.
static func tsf_of(m: Dictionary) -> String:
	var st := String(m.get("tsf", ""))
	return st if st != "" and st in PilotRanks.machines(PilotRanks.of(m)) and MechModel.known(st) and MechModel.in_build(st) else MechModel.AI_STYLE


## (host) The machine they'll be in on a sortie: the research tree's pick for them (WingFit, which swaps it in at the spawn), else tsf_of.
static var tsf_pick := Callable()  # WingFit.frame_of: member -> style, "" none


static func tsf_flown(m: Dictionary) -> String:
	var st := String(tsf_pick.call(m)) if tsf_pick.is_valid() else ""
	return st if st != "" else tsf_of(m)


## What the board offers for this pilot: their class's machines that this build has and no mod's research tree still locks.
static func tsf_choices(m: Dictionary) -> Array:
	return PilotRanks.machines(PilotRanks.of(m)).filter(func(st): return MechModel.known(st) and MechModel.in_build(st) and not Research.style_locked(st))


## (host) Give roster pilot `id` a machine; saved with the base. Returns "" or why not.
static func set_tsf(id: String, st: String) -> String:
	if Net.role == "client":
		return "THE HOST PICKS THE TSF"
	var m := by_id(id)
	if m.is_empty():
		return "NOT ON THE ROSTER"
	if not st in tsf_choices(m):
		return "NOT FOR THIS CLASS"
	if st == MechModel.AI_STYLE:
		m.erase("tsf")
	else:
		m["tsf"] = st
	Pilots.save_server()
	return ""


## main.gd, before the wing's machines are built (begin_sortie maps the pilots only after): each AI slot's machine, from the
## same pilots begin_sortie will put there. The PLAYTESTING page's fresh pilots, mercs and stories: none, the usual machine.
static func plan_tsf(on: bool) -> void:
	_tsf = {}
	_liv = {}
	_liv_wire = {}
	var told = told_liv if Net.late else null
	told_liv = null
	if not on or not for_mission(Game.mission_id) or (_is_playtest() and pt_wing != "roster"):
		return
	ensure()
	var ai := AI_SLOTS.filter(func(s): return not Net.is_human(s) and s != Net.my_slot and (Game.ai_wing == null or s in Game.ai_wing))
	_gen_wing_arg(ai)
	var who := assign(ai, not _is_playtest())
	for s in who:
		var st := tsf_of(who[s])
		if st != MechModel.AI_STYLE:
			_tsf[int(s)] = st
	if told != null:
		_liv = told
	elif Net.role != "client" or Pilots.server_foreign:  # (a guest without the host's roster has only its own: not who's flying)
		if Pilots._testing:  # (tests: --wing-livery=<a preset's name>: everyone at home in it)
			for a in OS.get_cmdline_user_args():
				if a.begins_with("--wing-livery="):
					for s in who:
						who[s][WingLiveries.KEY] = WingLiveries.entry("TEST", Livery.preset(a.get_slice("=", 1)))
		_liv_wire = WingLiveries.wire(who)
		_liv = WingLiveries.unwire(_liv_wire)
	if not _tsf.is_empty():
		LogBatch.out("PILOTGEN TSF %s" % JSON.stringify(_tsf))
	if not _liv.is_empty():
		LogBatch.out("PILOTGEN LIVERIES in slots %s" % str(_liv.keys()))


## The machine picked for the pilot in AI slot s this sortie ("" = none: MechModel.style_for's usual one).
static func tsf_at(slot: int) -> String:
	return String(_tsf.get(slot, ""))


## liv in the livery the pilot in AI slot s was given in the hangar (WingLiveries), or as it was.
static func painted(liv: Dictionary, slot: int) -> Dictionary:
	return WingLiveries.dress(liv, _liv.get(slot, {}))


static func liveries_wire() -> Dictionary:
	return _liv_wire


# --- THE MERC ACE (list item 39, the Developer 2026-12-20 / 21: "more aces the less credits you earn") ---
##
## Single player only. The MISSION BOARD's MERC ACES row (MissionBoard.board_merc) hires 0-3 for the next sortie; they fly
## AI wing slots and are gone after it ("a crutch per mission"). A merc is a generated pilot (generate(): face, voice,
## callsign; never on the roster) at the ACE class, in the merc's own fit (data/loadouts.json MERC_LOADOUT: Main._slot_loadout),
## and never lost (Wingman.undying: hit and scarred, it fights on to the end). No bond, no record, no romance, no memory:
## finish_sortie, CharMemory.sortie_report, SortiesFlown.build, Fallen.squad_of, AfterAction and the briefing room's seats leave
## them out. The price is the sortie's commissary pay (main_debrief.gd _payout, merc_cut): 1 merc half, 2 a quarter, 3 none;
## the pilot's own awards and Hall of Heroes are untouched. Which slots: the AI slots nobody flies first, then from the back
## (03, 02, 01); a roster pilot a merc displaces stays at the base. Tests: --mercs=N (hired from the start).
const MERC_MAX := 3
const MERC_PAY := [1.0, 0.5, 0.25, 0.0]  # (the share of the sortie's pay kept, by mercs flown)
const MERC_PAY_WORD := ["FULL", "HALF", "QUARTER", "NONE"]
const MERC_LOADOUT := "merc_ace"
static var merc_hired := _merc_arg()  # the board's MERC ACES row, 0-3; cleared with the WING's picks (next_picks)
static var merc_flown := 0  # how many flew the sortie just flown (begin_sortie): the debrief's pay cut
static var _merc_crew: Array = []  # the hired mercs (generated on the first hire, kept till the hire's cleared)


static func _merc_arg() -> int:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--mercs="):
			return clampi(int(a.substr(8)), 0, MERC_MAX)
	return 0


## May mercs be hired here? Single player only: online (a lobby, a guest's own sortie) the row is hidden and none fly.
static func merc_offered() -> bool:
	return Net.role == "solo"


## The mercs flying the next sortie (0 online).
static func merc_count() -> int:
	return clampi(merc_hired, 0, MERC_MAX) if merc_offered() else 0


static func is_merc(m) -> bool:
	return m is Dictionary and bool((m as Dictionary).get("merc", false))


## The board: hire n (0-3) for the next sortie.
static func merc_hire(n: int) -> void:
	merc_hired = clampi(n, 0, MERC_MAX)
	LogBatch.out("MERC ACE hired: %d (pay %s)" % [merc_hired, MERC_PAY_WORD[merc_hired]])


## The hired mercs, merc_count() of them (made on the first ask: ACEs nobody at the base shares a name, face or voice with).
static func merc_crew() -> Array:
	var n := merc_count()
	if n <= 0:
		return []
	if _merc_crew.size() < MERC_MAX:
		var taken := _taken()
		for m in _merc_crew:
			taken["callsign"][String(m["callsign"])] = true
			taken["portrait"][String((m["look"] as Dictionary).get("portrait", ""))] = true
			taken["voice"][String(m["voice"])] = true
		var sd := randi() & 0x7ffffff
		var rng := RandomNumberGenerator.new()
		rng.seed = sd
		while _merc_crew.size() < MERC_MAX:
			var m := generate(sd, 900 + _merc_crew.size(), taken)
			m["id"] = "merc%d-%d" % [sd % 100000, _merc_crew.size() + 1]  # (never a roster id: nothing of theirs is kept)
			(m["look"] as Dictionary)["who"] = String(m["id"])
			m["merc"] = true
			m["class"] = "ACE"
			m["status"] = "merc"
			m["sorties"] = rng.randi_range(30, 60)  # (a hired ace's history: seniority on the radio, nothing more)
			m["kills"] = int(m["sorties"]) * rng.randi_range(30, 50)
			taken["callsign"][String(m["callsign"])] = true
			taken["portrait"][String((m["look"] as Dictionary).get("portrait", ""))] = true
			taken["voice"][String(m["voice"])] = true
			_merc_crew.append(m)
	return _merc_crew.slice(0, n)


## The AI slots the hired mercs take, `who` being the slots' pilots without them: the empty slots first, then from the back.
static func merc_slots(ai: Array, who: Dictionary) -> Array:
	var n := merc_count()
	if n <= 0:
		return []
	var order := ai.duplicate()
	order.sort()
	order.reverse()
	var out := order.filter(func(s): return (who.get(s, {}) as Dictionary).is_empty())
	out.append_array(order.filter(func(s): return not (who.get(s, {}) as Dictionary).is_empty()))
	return out.slice(0, n)


## Does a merc fly AI slot s next sortie / this sortie? (Main._slot_loadout, before the wing's members are mapped.)
static func merc_at(slot: int) -> bool:
	if merc_count() <= 0 or not for_mission(Game.mission_id):
		return false
	var ai := AI_SLOTS.filter(func(s): return not Net.is_human(s) and s != Net.my_slot and (Game.ai_wing == null or s in Game.ai_wing))
	return is_merc(assign(ai).get(slot, {}))


## The sortie's pay with n mercs flown: SortiePayout.compute's p, its total cut (MERC_PAY); "was" the uncut total.
static func merc_cut(p: Dictionary, n: int) -> Dictionary:
	var q := p.duplicate()
	n = clampi(n, 0, MERC_MAX)
	q["was"] = int(p.get("total", 0))
	q["total"] = floori(float(q["was"]) * float(MERC_PAY[n]))
	q["text"] = "+%d COMMISSARY CREDITS (MERC CONTRACT: %s PAY)" % [int(q["total"]), MERC_PAY_WORD[n]]
	return q


## The debrief's line for it.
static func merc_line(n: int, paid: int, was: int) -> String:
	n = clampi(n, 1, MERC_MAX)
	var hired := "MERC CONTRACT: %d %s HIRED" % [n, "ACE" if n == 1 else "ACES"]
	return "%s, NO PAY" % hired if n >= MERC_MAX else "%s, %s PAY (%d OF %d)" % [hired, MERC_PAY_WORD[n], paid, was]


## Callsigns, faces and voices in use (living, and the callsigns of the fallen: never reissued).
static func _taken() -> Dictionary:
	var t := {"callsign": {}, "portrait": {}, "voice": {}}
	for m in living():
		t["callsign"][m["callsign"]] = true
		t["portrait"][String(m["look"].get("portrait", ""))] = true
		t["voice"][m["voice"]] = true
	for c in roster().get("fallen", []):
		t["callsign"][String(c)] = true
	for x in roster().get("transferred", []):  # (transferred out: alive elsewhere, their names not reissued)
		t["callsign"][String(x.get("callsign", ""))] = true
	for c in roster().get("cands", []):  # (the RECRUITMENT list's candidates: nobody else gets their name, face or voice)
		t["callsign"][String(c.get("callsign", ""))] = true
		t["portrait"][String((c.get("look", {}) as Dictionary).get("portrait", ""))] = true
		t["voice"][String(c.get("voice", ""))] = true
	# the humans' callsigns too (docs/player_callsigns.md): no recruit shares a player's name
	if Pilots.has_pilot():
		t["callsign"][Pilots.session_callsign()] = true
	(t["callsign"] as Dictionary).merge(Pilots.slot_callsigns(), true)  # (the player's other slots' pilots)
	for s in Net.roster:
		t["callsign"][String(Net.roster[s].get("cs", ""))] = true
	return t


## Only offer complete pairs. A recruit keeps the same colours in the locker room and cockpit.
static func _faces_for(body: String) -> Array:
	var faces := []
	var bank: Dictionary = pool()["portraits"]
	for id in bank:
		var p: Dictionary = bank[id]
		if p.get("body", "") != body or not PilotPortrait._has(PilotPortrait.DIR + id + ".png"):
			continue
		if p.has("set4_hair") and not PilotPortrait._has(PilotPortrait.DIR + id + "_casual.png"):
			continue
		faces.append(id)
	return faces


static func _wear_face(look: Dictionary, face: String, pd: Dictionary) -> void:
	look["portrait"] = face
	look["hair_style"] = int(pd.get("hair_style", 0))
	if pd.has("set4_hair"):
		look["set4_hair"] = pd["set4_hair"]
		look["hair_tint"] = true
		look["hair"] = pd["hair"]
		look["eyes"] = pd["eyes"]
		look["skin"] = int(pd["skin"])


## How unlike two hair or eye colours look: the shade, and more so the tint (grey is nearer silver than pink, black nearer brown
## than navy, which plain RGB has the other way round).
static func _colour_gap(a: Variant, b: Variant) -> float:
	var ca := PilotPortrait._col(a, Color.BLACK)
	var cb := PilotPortrait._col(b, Color.BLACK)
	var la := ca.get_luminance()
	var lb := cb.get_luminance()
	return 2.0 * absf(la - lb) + 3.0 * (Vector3(ca.r - la, ca.g - la, ca.b - la) - Vector3(cb.r - lb, cb.g - lb, cb.b - lb)).length()


## Living pilots and candidates with one of OLD_FACES (none a mod still uses): the closest new face nobody has, once. Never re-roll a pilot's identity or a player's look.
static func _upgrade_portraits(crew: Array) -> bool:
	var used := {}
	for m in crew:
		used[String(m.get("look", {}).get("portrait", ""))] = true
	var changed := false
	var bank: Dictionary = pool()["portraits"]
	for m in crew:
		var lk: Dictionary = m.get("look", {})
		var old := String(lk.get("portrait", ""))
		if bank.has(old) or not OLD_FACES.has(old):
			continue
		var choices := _faces_for(String(lk.get("body", ""))).filter(func(f): return not used.has(f) and bank[f].has("set4_hair"))
		var best := ""
		var low := INF
		for id in choices:
			var pd: Dictionary = bank[id]
			var cost := 3.0 * absi(int(pd["skin"]) - int(lk.get("skin", 1)))
			if pd["set4_hair"] != PilotPortrait.set4_hair_of(lk):
				cost += 1.0
			if pd.get("origin", "jp") != m.get("origin", "jp"):
				cost += 1.0
			cost += 2.0 * _colour_gap(pd["hair"], lk.get("hair")) + 0.3 * _colour_gap(pd["eyes"], lk.get("eyes"))
			if cost < low:
				low = cost
				best = id
		if best != "":
			_wear_face(lk, best, bank[best])
			used[best] = true
			changed = true
	return changed


## Recruit number k of a roster with this seed. Taken names, faces and voices steer away from repeats.
static func generate(seed: int, k: int, taken: Dictionary = {}, force_voice := "") -> Dictionary:
	var P := pool()
	var rng := RandomNumberGenerator.new()
	rng.seed = (seed * 1000003 + k * 7919 + 17) & 0x7fffffffffffffff
	var tk_cs: Dictionary = taken.get("callsign", {})
	var tk_pt: Dictionary = taken.get("portrait", {})
	var tk_v: Dictionary = taken.get("voice", {})
	# Voice first (it decides the gender and the personalities that suit it): only the ACTIVE casting's
	# voices with a bank (voice_active: the 2026-10 audition's 12 + 12); any banked voice if none.
	var voices: Array = (P["voices"] as Array).filter(func(v): return voice_active(v) and not players_voice(String(v["key"])))
	if voices.is_empty():
		voices = (P["voices"] as Array).filter(func(v): return voice_ready(String(v["key"])))
	if voices.is_empty():
		voices = P["voices"]
	# The gender first (the Developer, 2026-10-10: female_share of recruits are women, 0.75), from the
	# same seeded generator, so the same save always recruits the same people.
	var want := "female" if rng.randf() < float(rules()["female_share"]) else "male"
	# Tests only (tools/trailer): --test-cast=PEPE:male,APU:male,KESTREL:female casts recruit k as
	# entry k (callsign, gender, optionally a voice key: PEPE:male:chosuke; a meme-head callsign always gets its head).
	var cast := _test_cast(k)
	if not cast.is_empty():
		want = String(cast[1])
	var of_g: Array = voices.filter(func(v): return String(v.get("gender", "")) == want)
	if not of_g.is_empty():
		voices = of_g
	var fresh: Array = voices.filter(func(v): return not tk_v.has(v["key"]))
	var vdef: Dictionary = (fresh if not fresh.is_empty() else voices)[rng.randi() % (fresh if not fresh.is_empty() else voices).size()]
	var pers: String = (vdef["fits"] as Array)[rng.randi() % (vdef["fits"] as Array).size()]
	if cast.size() > 2:
		# (--test-cast=PEPE:male:chosuke: that voice, after the draws above so the rest of the cast is unchanged)
		for v in P["voices"]:
			if String(v["key"]) == String(cast[2]):
				vdef = v
				if not (vdef["fits"] as Array).has(pers):
					pers = String((vdef["fits"] as Array)[0])
	if force_voice != "" and not voice_def(force_voice).is_empty():
		# (force_voice: the PLAYTESTING page's pinned voice, pool "playtest_pin": after the draws above)
		vdef = voice_def(force_voice)
		if not (vdef["fits"] as Array).has(pers):
			pers = String((vdef["fits"] as Array)[0])
	# Callsign: any not in use (and never a fallen pilot's).
	var cs_all: Array = P["callsigns"]
	var cs: Dictionary = cs_all[rng.randi() % cs_all.size()]
	for tries in 64:
		if not tk_cs.has(cs["en"]):
			break
		cs = cs_all[rng.randi() % cs_all.size()]
	if not cast.is_empty():
		for c in cs_all:
			if String(c["en"]) == String(cast[0]):
				cs = c
	var body := String(vdef["gender"])
	# The face: a meme head for some pilots whose callsign has one (CHAD's), else a portrait of the voice's gender, preferring
	# faces nobody living has, with the hair, eyes and skin it's drawn with.
	var look := {"body": body, "officer": false, "head": "human", "suit": _pick(rng, P["palette"]["suit"])}
	var head := String(cs.get("head", ""))
	if head in PLAYER_ONLY_HEADS:
		head = ""  # (a human face under the callsign)
	if head != "" and (rng.randf() < 0.6 or not cast.is_empty()) and ResourceLoader.exists("res://assets/portraits/pilot/%s.png" % head):
		look["hair"] = _pick(rng, P["palette"]["hair"])
		look["eyes"] = _pick(rng, P["palette"]["eyes"])
		look["head"] = head
		look["portrait"] = head
		if PilotPortrait.MOODS.has(head):  # (Ace's, Rex's two moods: this pilot keeps one)
			look["portrait"] = PilotPortrait.MOODS[head][rng.randi() % PilotPortrait.MOODS[head].size()]
		look["hair_style"] = 0
		look["skin"] = 1
	else:
		var faces := _faces_for(body)
		var free_faces := faces.filter(func(f): return not tk_pt.has(f))
		var src: Array = free_faces if not free_faces.is_empty() else faces
		var face: String = src[rng.randi() % src.size()] if not src.is_empty() else ("m0" if body == "male" else "f0")
		var pd: Dictionary = P["portraits"].get(face, {"hair_style": 0, "skin": -1})
		_wear_face(look, face, pd)
		if not pd.has("set4_hair"):  # (a mod's tinted face)
			look["hair"] = _pick(rng, P["palette"]["hair"])
			look["eyes"] = _pick(rng, P["palette"]["eyes"])
			var tone := int(pd.get("skin", -1))
			look["skin"] = tone if tone >= 0 and rng.randf() < 0.8 else rng.randi_range(0, Chibi.SKIN_TONES.size() - 1)
	# A full name to go with the callsign (Takeshi "Flare" Akagi): from the face's origin (a meme head:
	# anyone, mostly Japanese), the given name matching the voice's gender.
	var origin := String(P["portraits"].get(String(look.get("portrait", "")), {}).get("origin", ""))
	if origin == "" or not P["names"].has(origin):
		origin = _weighted(rng, P["names"].get("weights", {"jp": 1}))
	var nm: Dictionary = P["names"][origin]
	var given := _pick(rng, nm["female" if body == "female" else "male"])
	var family := _pick(rng, nm["family"])
	var ranks: Array = P.get("ranks", ["2ND LT."])
	var rank: String = ranks[rng.randi() % ranks.size()]
	look["officer"] = rank == "1ST LT." and pers in ["steady", "grim"] and rng.randf() < 0.5
	look["who"] = "g%d-%d" % [seed % 100000, k]
	return {
		"id": "g%d-%d" % [seed % 100000, k],
		"k": k,
		"callsign": String(cs["en"]),
		"ja": String(cs["ja"]),
		"given": given,
		"surname": family,
		"origin": origin,
		"rank": rank,
		"pers": pers,
		"voice": String(vdef["key"]),
		"look": look,
		"status": "active",
		"sorties": 0, "kills": 0,
		"born": Time.get_date_string_from_system(),
	}


## --test-cast=CS:gender[:voice],... (test saves only): [callsign, gender(, voice)] for recruit k, or [].
static func _test_cast(k: int) -> Array:
	if not Pilots._testing:
		return []
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--test-cast="):
			var parts := a.substr(12).split(",", false)
			if k < parts.size():
				var p := String(parts[k]).split(":")
				return [p[0].to_upper(), p[1] if p.size() > 1 else "male"] + ([p[2]] if p.size() > 2 else [])
	return []


static func _pick(rng: RandomNumberGenerator, arr: Array) -> String:
	return String(arr[rng.randi() % arr.size()])


static func _weighted(rng: RandomNumberGenerator, w: Dictionary) -> String:
	var tot := 0.0
	for k in w:
		tot += float(w[k])
	var x := rng.randf() * tot
	for k in w:
		x -= float(w[k])
		if x <= 0.0:
			return String(k)
	return String(w.keys()[0])


## Takeshi "Flare" Akagi (memorial, lounge, chat). Older rosters without a given name: "Flare" Akagi.
static func full_name(m: Dictionary) -> String:
	if m.has("zero"):
		return "%s (%02d)" % [String(m["callsign"]).capitalize(), int(ZERO[String(m["zero"])]["slot"])]
	var own := CustomPilots.name_of(m)
	if own != "":
		return own.capitalize()
	var g := String(m.get("given", ""))
	return ("%s \"%s\" %s" % [g, display(m), String(m.get("surname", "")).capitalize()]).strip_edges()


## TAKESHI AKAGI (the Hall of Heroes' name line; the callsign goes beside it).
static func plain_name(m: Dictionary) -> String:
	if m.has("zero"):
		return String(m["callsign"])
	if CustomPilots.name_of(m) != "":
		return CustomPilots.name_of(m)
	return ("%s %s" % [m.get("given", ""), m.get("surname", m.get("callsign", ""))]).strip_edges().to_upper()


## The name a generated pilot goes by on screen: "Pepe".
static func display(m: Dictionary) -> String:
	return shown_callsign(m).capitalize()


## The callsign as the screens show it: their own, or the name of the player's own character in their place (CustomPilots).
## What's recorded (the voices' name clips) still goes by m["callsign"].
static func shown_callsign(m: Dictionary) -> String:
	var own := CustomPilots.name_of(m)
	return own if own != "" else String(m.get("callsign", "?"))


## A one-line description for logs and tests.
static func describe(m: Dictionary) -> String:
	var lk: Dictionary = m.get("look", {})
	return "%-8s %-12s %-8s %-7s voice %-10s face %-6s hair %s/%s skin %d eyes %s suit %s %s%s" % [PilotRanks.of(m), m["callsign"], m["rank"], m["pers"], m["voice"],
		lk.get("portrait", "?"), lk.get("hair_style", 0), lk.get("hair", ""), int(lk.get("skin", 0)), lk.get("eyes", ""), lk.get("suit", ""), full_name(m),
		" (" + String(m.get("status", "")) + ")" if m.get("status", "active") != "active" else ""]


# --- the welcome: newcomers introduced at the next sortie briefing ---

const RANK_JA := {"2ND LT.": "少尉", "1ST LT.": "中尉", "CAPT.": "大尉"}
static var _brief_lines := {}


## The briefing's opening steps for these newcomers (BriefingScreen step format; the lounge's slide
## briefing plays the same): Kurenai's welcome, voiced as pieces played back to back ("clips"): her opener
## (welcome_1a/b one pilot, 2a/b several), then each newcomer by callsign in her voice (her one set of name clips,
## audio/briefing/names/<callsign>.ogg: tools/voice/ku_names.mjs, the Developer 2026-12-01: "redo her intros for new
## pilots, using their callsigns"; the rank is on the card), a transferred flight lead followed by welcome_lead, and her closer
## (welcome_close_1 / _2). A name she has no clip for stays in the subtitle only. The names on the projector's card.
## Every machine builds the same step from the synced roster. [] = nobody to welcome.
static func name_clip(m: Dictionary) -> String:
	if CustomPilots.name_of(m) != "":
		return ""  # (a player's own character: in the subtitle only)
	var k := String(m.get("callsign", "")).to_lower()
	var r := RegEx.new()
	r.compile("[^a-z0-9]+")
	k = r.sub(k, "_", true)
	var p := "res://audio/briefing/names/%s.ogg" % k
	return p if ResourceLoader.exists(p) else ""


static func welcome_steps(news: Array) -> Array:
	if news.is_empty():
		return []
	if _brief_lines.is_empty():
		var d = Mods.read_json("res://data/briefing_lines.json")
		for l in (d.get("lines", []) if d is Dictionary else []):
			_brief_lines[String(l["id"])] = l
	var ksum := 0
	for m in news:
		ksum += int(m.get("k", 0))
	var many := news.size() > 1
	var id := "welcome_%d%s" % [2 if many else 1, "ab"[ksum % 2]]
	var l: Dictionary = _brief_lines.get(id, {})
	var close: Dictionary = _brief_lines.get("welcome_close_%d" % (2 if many else 1), {})
	var lead_l: Dictionary = _brief_lines.get("welcome_lead", {})
	var lead_from_l: Dictionary = _brief_lines.get("welcome_lead_from", {})
	var clips: Array = ["res://audio/briefing/%s.wav" % id]
	var ja := String(l.get("ja", ""))
	var en := Lang.t(String(l.get("en", "")))
	var stop := "。" if en.ends_with("。") else "."
	var cards := []
	var ids := []
	# THE FLIGHT LEAD LAST: named first, the others' names came straight after "your new flight lead" and sounded like it meant them
	# (GitHub issue 54). Only the order she says them in: every machine has the same roster, so the same order.
	var said := news.filter(func(m): return not _is_lead_transfer(m))
	said.append_array(news.filter(_is_lead_transfer))
	for m: Dictionary in said:
		ids.append(String(m["id"]))
		var card := {"name": full_name(m), "rank": String(m.get("rank", "")), "class": PilotRanks.of(m), "callsign": shown_callsign(m), "look": m["look"],
			"from": String(m.get("origin", "jp")).to_upper(), "pers": String(pool()["personalities"].get(m.get("pers", ""), {}).get("label", ""))}
		var nc := name_clip(m)
		if nc != "":
			clips.append(nc)
		var shown := display(m)
		ja += "%s。" % (String(m.get("ja", m["callsign"])) if CustomPilots.name_of(m) == "" else shown)
		en = _welcome_join(en, shown + stop)
		# THE FLIGHT LEAD: a transfer-in veteran is named the new flight lead, right after their name
		if _is_lead_transfer(m):
			var tr: Dictionary = m["transfer"]
			card["lead"] = true
			clips.append("res://audio/briefing/welcome_lead.wav")
			ja += String(lead_l.get("ja", "今日から、あなたたちの新しい編隊長よ。"))
			en = _welcome_join(en, Lang.t(String(lead_l.get("en", "From today, your new flight lead."))))
			var from_ja := String(tr.get("from_ja", ""))
			var from_en := String(tr.get("from", ""))
			var from := from_ja if Lang.code == "ja" and from_ja != "" else from_en
			if from != "":
				ja += String(lead_from_l.get("ja", "%sから転属よ。")) % (from_ja if from_ja != "" else from_en)
				en = _welcome_join(en, String(Lang.t(String(lead_from_l.get("en", "Transferred in from the %s.")))) % from)
		cards.append(card)
	clips.append("res://audio/briefing/welcome_close_%d.wav" % (2 if many else 1))
	ja += String(close.get("ja", ""))
	en = _welcome_join(en, Lang.t(String(close.get("en", ""))))
	var title := "NEW PILOTS  新任紹介" if many else "NEW PILOT  新任紹介"
	return [{"line": id, "clips": clips, "ja": ja, "en": en.strip_edges(), "title": title, "welcome": ids, "cards": cards}]


static func _is_lead_transfer(m: Dictionary) -> bool:
	var tr = m.get("transfer")
	return tr is Dictionary and bool(tr.get("lead", false))


static func _welcome_join(a: String, b: String) -> String:
	if a == "":
		return b
	return a + b if a.ends_with("。") or a.ends_with("！") or a.ends_with("？") else a + " " + b


# --- which missions use them ---

## Does this mission fly with generated wingmates? Not a story (its own cast), not the simulator,
## not a solo test scene; a mission JSON can opt out with "generated_wing": false.
static func for_mission(mission_id: String) -> bool:
	if Training.is_sim(mission_id):
		return false
	if mission_id.begins_with("debug/") and bool(DebugScenes.preset(mission_id.substr(6)).get("canon_wing", false)):
		return false  # (a debug scene that needs the Zero wing's own three: their own voices and lines)
	var path := "res://data/missions/%s.json" % mission_id
	if not FileAccess.file_exists(path):
		return true
	var m = Mods.read_json(path)
	if not m is Dictionary:
		return true
	return not m.has("story") and not bool(m.get("solo", false)) and bool(m.get("generated_wing", true)) and not m.has("lounge_cast")


## The lounge's wingmate for slot s: {"name", "look", "member"} of the roster pilot who'd fly it, or {}.
static func mate(slot: int) -> Dictionary:
	if not for_mission(Game.mission_id):
		return {}
	ensure()
	var m: Dictionary = _assign_preview().get(slot, {})
	if m.is_empty():
		return {}
	return {"name": shown_callsign(m), "look": _chibi_look(m), "member": m}


## The chibi look for a member (the portrait id stays in it: PilotPortrait uses it).
static func _chibi_look(m: Dictionary) -> Dictionary:
	var lk: Dictionary = (m["look"] as Dictionary).duplicate()
	return lk


## Slots 1-3 that no human flies -> the first living members, in roster order (both ends agree).
static func _assign_preview() -> Dictionary:
	return assign(AI_SLOTS.filter(func(s): return not Net.is_human(s) and s != Net.my_slot))


# --- the sortie ---

## main.gd, once the wing is built: on = this mission flies generated wingmates. Maps the AI slots
## to roster members and loads their voice banks (only theirs).
## THE MAIN MENU'S PLAYTESTING page (the Developer 2026-11-06: "randomise pilots ... so its not the same 3 over and
## over"): a different flight every start. Each AI slot gets a fresh random pilot, or now and then that slot's own Zero
## wing pilot. The fresh ones never join the roster: the start is off the record (Game.debug_flight), so they're gone
## after it and the real roster is untouched.
const PLAYTEST_ZERO_CHANCE := 0.25
## THE REAL ROSTER ON THE PLAYTESTING PAGE (the Developer 2026-11-28: "I want my playtests to use the ingame pilot pools as they
## would normally in game missions"): true: a PLAYTESTING start flies the roster as the mission board would (assign: the
## board's picks, the senior pilot leading), not the fresh random flight with its pinned voices (_playtest_wing, kept for
## false). Still off the record: nothing about them is kept (finish_sortie does nothing on a debug flight).
## THE PLAYTESTING page's WING PILOTS (the Developer 2026-11-30: "in playtesting, can you allow me to generate new pilots, or
## make it random pilots each playtest"): "new" (the default) a fresh random flight every start (_playtest_wing); "kept"
## the same set every start until GENERATE NEW PILOTS; "roster" the real roster as the board flies it (the 2026-11-28 rule
## above). pt_wing_seed is the NEXT set's seed (the page previews it: playtest_preview); "new" rolls another after each start.
## Never saved, never on the roster: kept while the game's open. (Every "new" flight draws its voices from the whole banked
## pool, the old "playtest_pin" three among them: they're out of the active casting, so generate() alone never picks them.)
const PT_WING_MODES := [["NEW EACH START", "new"], ["KEEP THIS SET", "kept"], ["YOUR ROSTER", "roster"], ["NONE: FLY ALONE", "solo"]]  # ("solo": no AI wingmates, DebugScenes sets Game.ai_wing empty)
static var pt_wing := "new"
static var pt_wing_seed := randi() & 0x7ffffff


## GENERATE NEW PILOTS: a new set for the next start.
static func pt_reroll() -> void:
	pt_wing_seed = randi() & 0x7ffffff


## THE PLAYTESTING page's WING SKILL (the Developer 2026-11-20: "set skill level of my fellow 7 pilots flying, e.g. shiden
## wing = random, all rookies, all veterans, all aces, my wing all rookies, all vets, random etc"): per flight ("taka": your
## AI wingmates, "shiden": the other flight) "" as the sortie rolls them, "random" a class each at random, or one class for
## all. Only on a PLAYTESTING start; kept while the game's open.
const PT_SKILLS := [["AS ROLLED", ""], ["RANDOM", "random"], ["ALL ROOKIES", "ROOKIE"], ["ALL VETERANS", "VETERAN"], ["ALL ACES", "ACE"]]
static var pt_skill := {"taka": "", "shiden": ""}


## The class a pilot of `flight` flies on a PLAYTESTING start: the page's pick, else `cur` (as rolled).
static func pt_class(flight: String, cur: String) -> String:
	if not _is_playtest():
		return cur
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--pt-skill="):  # (tests: --pt-skill=taka:ACE,shiden:random)
			for kv in a.substr(11).split(","):
				var p := kv.split(":")
				if p.size() == 2:
					pt_skill[p[0]] = p[1] if p[1] == "random" else p[1].to_upper()
	var v := String(pt_skill.get(flight, ""))
	if v == "":
		return cur
	if v == "random":
		return ["ROOKIE", "PILOT", "VETERAN", "ACE"][randi() % 4]
	return v


static func _is_playtest() -> bool:
	return DebugScenes.current != "" and String(DebugScenes.preset(DebugScenes.current).get("category", "")) == "PLAYTESTING"


static func _playtest_wing(ai: Array, seed: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()  # (its own, from the set's seed: a debug scene may have seeded the global one)
	rng.seed = seed
	var taken := _taken()
	var out := {}
	var slots := ai.duplicate()
	slots.sort()
	var k := 900000  # (recruit numbers no roster reaches)
	# Each slot's voice: drawn from every banked pool voice (the active casting and the old "playtest_pin" three), one
	# nobody else flying has, never the player's own.
	var pin_cfg: Dictionary = pool().get("playtest_pin", {})
	var pins: Array = (pin_cfg.get("voices", []) as Array).duplicate()
	var vkeys: Array = (pool()["voices"] as Array).filter(func(v): return (voice_active(v) or String(v["key"]) in pins) 		and voice_ready(String(v["key"])) and not players_voice(String(v["key"]))).map(func(v): return String(v["key"]))
	var free: Array = vkeys.filter(func(v): return not (taken["voice"] as Dictionary).has(v))  # (none the roster's living have, if enough are left)
	if free.size() >= slots.size():
		vkeys = free
	for s in slots:
		var z := _zero_for(int(s))
		# (a Zero pilot speaks as her slot, "01".."03": still v3, silent under the v4 mute, so she sits it out
		# while it's on: the Developer 2026-11-20 "im getting unvoiced pilots in the playtesting")
		if not z.is_empty() and VoiceMute.heard_in_sorties("%02d" % int(s)) and rng.randf() < PLAYTEST_ZERO_CHANCE:
			out[s] = z
			continue
		var voice := ""
		if not vkeys.is_empty():
			voice = String(vkeys[rng.randi() % vkeys.size()])
			vkeys.erase(voice)
		var m := generate(seed, k, taken, voice)
		m["class"] = PilotRanks.recruit_class(seed, k, PilotRanks.player_class())
		m["class_done"] = {}
		if int(s) == LEAD_SLOT and not player_leads():
			_lead_from(m, seed)  # (a credible lead for 01, senior to the player)
		ensure_age(m)
		taken["callsign"][m["callsign"]] = true
		taken["portrait"][String(m["look"].get("portrait", ""))] = true
		taken["voice"][m["voice"]] = true
		out[s] = m
		k += 1
	return out


## The PLAYTESTING page's WING PILOTS line: who flies 01-03 on the next start ("" on YOUR ROSTER).
static func playtest_preview() -> String:
	if pt_wing == "roster":
		return ""
	if pt_wing == "solo":
		return "NEXT WING: none. You fly alone; the other flights still fly."
	var who := _playtest_wing(ai_slots(), pt_wing_seed)
	var parts := []
	for s in ai_slots():
		if who.has(s):
			var m: Dictionary = who[s]
			parts.append("%02d %s%s" % [s, String(m["callsign"]), "" if m.has("zero") else " (%s)" % String(m.get("voice", ""))])
	return "NEXT WING: " + "   ".join(parts)


static func begin_sortie(main, on: bool) -> void:
	test_flight_skills()
	merc_flown = 0
	live = false
	_active = false
	_slots.clear()
	_zero.clear()
	_died.clear()
	_glitch.clear()
	_finished = false
	PilotRadio.reset()
	PilotRadio.warm()  # (anyone's radio line looks itself up there: built now, not on the first one mid-fight)
	if not on or not for_mission(Game.mission_id):
		return
	ensure()
	var ai := []
	for w in Game.wing:
		var s := int(w.slot)
		if s != Net.my_slot and not Net.is_human(s) and s in AI_SLOTS:
			ai.append(s)
	_gen_wing_arg(ai)
	var who := assign(ai, not _is_playtest())  # (PLAYTESTING's YOUR ROSTER: never the board's empty slots)
	if _is_playtest() and pt_wing != "roster":
		who = _playtest_wing(ai, pt_wing_seed)
		if pt_wing == "new":
			pt_reroll()  # (the next start: another flight)
	LogBatch.out("PILOTGEN WING %s (picks %s)" % [JSON.stringify(_ids_of(who, ai)), JSON.stringify(picks_wire())])
	for s in who:
		if (who[s] as Dictionary).has("zero"):
			_zero[s] = who[s]
		else:
			_slots[s] = who[s]
	_active = not who.is_empty()
	if not _tsf.is_empty():
		LogBatch.out("PILOTGEN TSF flown %s" % JSON.stringify(Game.wing.filter(func(w): return int(w.slot) in ai).map(func(w): return "%02d %s" % [int(w.slot), w.model.style])))
	_apply_classes(who)
	for w in Game.wing:
		if w is Wingman and is_merc(who.get(int(w.slot), {})):
			w.undying = true  # (THE MERC ACE: never lost, Wingman.undying)
			merc_flown += 1
			LogBatch.out("MERC ACE slot %d: %s, %s, never lost (%s)" % [int(w.slot), describe(who[int(w.slot)]), String(w.pilot_class), Livery.fit_text(w.model.livery) if w.model != null else "-"])
	test_flight_skills()  # (tests: --test-flight's classes win over the roster's, applied after them; they were overwritten here)
	if _is_playtest() and (String(pt_skill.get("taka", "")) != "" or "--pt-skill=" in " ".join(OS.get_cmdline_user_args())):
		for w in Game.wing:
			if w is Wingman and int(w.slot) in ai and not OtherWing.owns(int(w.slot)):
				var c := pt_class("taka", String(w.pilot_class))
				w.set_skill(PilotRanks.skill(c))
				w.pilot_class = c
				LogBatch.out("PILOTRANKS slot %d flies as %s (PLAYTESTING: TAKA %s)" % [int(w.slot), c, String(pt_skill["taka"])])
	for s in _zero:
		LogBatch.out("PILOTGEN slot %d: %s (Zero wing, her own voice)" % [s, full_name(_zero[s])])
	if who.is_empty():
		return
	# (the driver for any AI wing: its FURY battle cries are Zero wing's too; the rest of it runs only while live)
	var drv := PilotRadio.new()
	drv.name = "PilotRadio"
	main.add_child(drv)
	if _slots.is_empty():
		return
	live = true
	for s in _slots:
		PilotVoice.preload_bank(String(_slots[s]["voice"]))
	PilotVoice.preload_bank("_glue")
	for s in _slots:
		LogBatch.out("PILOTGEN slot %d: %s" % [s, describe(_slots[s])])


## Tests (--gen-wing): generated pilots in every AI slot (not Zero wing), as if picked on the board.
static func _gen_wing_arg(ai: Array) -> void:
	if not "--gen-wing" in OS.get_cmdline_user_args() or not picks.is_empty():
		return
	var gens := lead_candidates().filter(func(m): return not m.has("zero"))  # (the most senior first: 01 is the flight lead's)
	for i in mini(ai.size(), gens.size()):
		picks[ai[i]] = String(gens[i]["id"])


## PILOT CLASS in the air: each roster pilot's Wingman flies with their class's skill block and moves
## (PilotRanks.skill), and their own AI over it: the member's or their custom pilot's "skill" / "melee" / "style"
## (PilotRanks.own, Wingman.set_own; list item 36). Tests: --wing-class=ACE (every roster pilot this sortie flies as that class).
static func _apply_classes(who: Dictionary) -> void:
	var force := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--wing-class="):
			force = a.substr(13).to_upper()
	for w in Game.wing:
		if w is Wingman and who.has(int(w.slot)):
			var c := force if force in PilotRanks.ids() else PilotRanks.of(who[int(w.slot)])
			var o := PilotRanks.own(who[int(w.slot)])  # (their own AI over the class's, a custom pilot's too: list item 36)
			w.set_own(o)
			w.set_skill(PilotRanks.skill(c))
			w.pilot_class = c
			var own_s := "" if o["skill"].is_empty() and o["melee"].is_empty() and o["style"].is_empty() else " own %s" % JSON.stringify(o)
			LogBatch.out("PILOTRANKS slot %d flies as %s%s%s" % [int(w.slot), c, " (--wing-class)" if force != "" else "", own_s])


static func _ids_of(who: Dictionary, ai: Array) -> Dictionary:
	var out := {}
	for s in ai:
		out[str(int(s))] = String((who.get(s, {}) as Dictionary).get("id", ""))
	return out


## Tests: --test-flight (SortieGrade.test_flight): the AI wing in slots 01-03 flies at the classes given.
static func test_flight_skills() -> void:
	var tf := SortieGrade.test_flight()
	for w in Game.wing:
		var s := int(w.slot)
		if w is Wingman and s >= 1 and s < tf.size():
			var c := String(tf[s]["class"])
			w.set_skill(PilotRanks.skill(c))
			w.pilot_class = c
			LogBatch.out("PILOTRANKS slot %d flies as %s (--test-flight)" % [s, c])


## This sortie's AI wing as flown: slot -> roster id (tests).
static func flown_wire() -> Dictionary:
	var out := {}
	for s in _slots.merged(_zero):
		out[str(int(s))] = String(_slots.merged(_zero)[s]["id"])
	return out


static func member_for_slot(slot: int) -> Dictionary:
	return _slots.get(slot, {}) if live else {}


static func slots() -> Dictionary:
	return _slots if live else {}


## Whoever of the roster flies that slot this sortie, generated or Zero wing ({} = nobody).
static func flying(slot: int) -> Dictionary:
	return _zero.get(slot, {}) if _zero.has(slot) else member_for_slot(slot)


## Is this radio speaker ("01".."03") a generated pilot this sortie?
static func covers(speaker: String) -> bool:
	return live and speaker.length() == 2 and speaker.is_valid_int() and _slots.has(int(speaker))


## Radio.speaker_info for a generated pilot: name, colour, look (the HUD draws their portrait).
static func speaker_info(id: String) -> Dictionary:
	if not covers(id):
		return {}
	var m: Dictionary = _slots[int(id)]
	var cols := [Color(1.0, 0.62, 0.45), Color(0.72, 0.8, 1.0), Color(0.6, 1.0, 0.62), Color(1.0, 0.9, 0.5)]
	return {"name": shown_callsign(m), "col": cols[(int(id) - 1) % cols.size()], "look": m["look"], "gen": true}


## The HUD's name for a slot ("" = not a generated pilot).
static func name_of(slot: int) -> String:
	var m := flying(slot)
	return shown_callsign(m) if not m.is_empty() else ""


## A generated wingmate died (main.gd's wingman died signal; host).
static func on_died(slot: int, cause: String) -> void:
	if _zero.has(slot):
		_died[slot] = cause
		return
	if not live or not _slots.has(slot):
		return
	_died[slot] = cause  # (the wing's grief for them: main.gd _wing_grief)


## Host / solo, back to base: credit the flown pilots, record the dead (Hall of Heroes, KIA), recruit
## replacements. Returns the KIA hall entries. Idempotent.
static func finish_sortie(main) -> Array:
	if not _active or _finished:
		return []
	if Game.debug_flight:
		_finished = true  # (off the record: the roster's pilots flew a PLAYTESTING start; no sorties, kills or deaths kept)
		return []
	if Net.role == "client":
		if Net.local_sortie and _away_sid != "":
			_finished = true
			_queue_report(main)
		return []
	_finished = true
	var dead := []
	var mission := String(main.mission_data.get("name", Game.mission_id)) if main != null else Game.mission_id
	var cr := _class_result(main)
	var flown := _slots.merged(_zero)
	var squad := Fallen.squad_of(main)  # (who flew it: the death records')
	var home := []  # (who came home: the iso base walks them in from the hangar corridor, ChibiLobby.homecoming)
	for s in flown:
		var m: Dictionary = flown[s]
		if is_merc(m):
			continue  # (THE MERC ACE: hired for this one, gone; no sortie, kill, class, death or record kept)
		var home_alive := came_home(s)  # (first: it's what notes a glitched death)
		PilotRanks.count_sortie(m, bool(cr["ok"]) and not _glitch.has(s))
		m["kills"] = int(m.get("kills", 0)) + int(Game.stats.get(s, {}).get("kills", 0))
		if not home_alive:
			dead.append(kia(m, String(_died.get(s, "Killed in action")).capitalize(), mission, squad))
		else:
			if _glitch.has(s):
				Causality.note(m, String(_glitch[s]).capitalize(), mission)  # (no sortie or class credit for a mission they "died" in)
			else:
				_credit(m, String(cr["letter"]), bool(cr["ok"]), bool(cr["flawless"]))
			home.append(String(m["id"]))
	Pilots.last_mission["came_home"] = home
	var recruits := ensure(false)
	Pilots.save_server()
	if not dead.is_empty() or not recruits.is_empty():
		Pilots.last_mission["gen_kia"] = dead
		Pilots.last_mission["gen_new"] = recruits
	for e in dead:
		LogBatch.out("PILOTGEN KIA %s, KIA (%s)" % [e["full"], e["cause"]])
	for p in recruits:
		LogBatch.out("PILOTGEN RECRUIT %s" % describe(p))
	if Net.online() and Net.is_host():
		# (the Developer 2026-12-02: "visitor should see the hosts base/world state". A guest aboard got none of it: no
		# personnel news, nobody walking in from the hangar. The host's word for this sortie: who came home, who didn't,
		# who reported in, who made a class: take_host_news)
		# (a lounge message: Net's own handler takes it wherever the guest is by now, still in the sortie or back in the base)
		Net.send_lounge("home", {"came_home": home, "gen_kia": dead, "gen_new": recruits, "gen_promoted": Pilots.last_mission.get("gen_promoted", [])})
		LogBatch.out("PILOTGEN the sortie's news to the guests: %d home, %d KIA, %d new" % [home.size(), dead.size(), recruits.size()])
	return dead


## (a guest) The host's news of the sortie flown together ("home"), into this machine's Pilots.last_mission once it has one:
## the base's PERSONNEL notice (LobbyNews) and the walk in from the hangar (ChibiLobby.homecoming) read it as the host's do.
static var host_news := {}
static func take_host_news(d = null) -> void:
	if d is Dictionary:
		host_news = d
	if host_news.is_empty():
		return
	if not Pilots.last_mission.has("returned"):
		if not Net.in_sortie():  # (already back in the base, its own return read: the notice now, as a roster report's)
			if not (host_news.get("gen_kia", []) as Array).is_empty() or not (host_news.get("gen_new", []) as Array).is_empty():
				Pilots.roster_report.emit(host_news.get("gen_kia", []), host_news.get("gen_new", []))
			LogBatch.out("PILOTGEN the host's news of the sortie, in the base: %d KIA, %d new" % [(host_news.get("gen_kia", []) as Array).size(), (host_news.get("gen_new", []) as Array).size()])
			host_news = {}
		return
	for k in ["came_home", "gen_kia", "gen_new", "gen_promoted"]:
		if host_news.get(k) is Array and not (host_news[k] as Array).is_empty():
			Pilots.last_mission[k] = host_news[k]
	LogBatch.out("PILOTGEN the host's news of the sortie: %d home, %d KIA, %d new, %d promoted" % [(host_news.get("came_home", []) as Array).size(),
		(host_news.get("gen_kia", []) as Array).size(), (host_news.get("gen_new", []) as Array).size(), (host_news.get("gen_promoted", []) as Array).size()])
	host_news = {}


## The PILOT CLASS result of this sortie (PilotRanks): {letter, ok (completed), flawless (VICTORY)}.
static func _class_result(main) -> Dictionary:
	if main == null or not ("hud" in main) or main.hud == null:
		return {"letter": "", "ok": false, "flawless": false}
	var g: Dictionary = main.hud.grade
	return {"letter": main.class_letter() if main.has_method("class_letter") else "", "ok": bool(g.get("completed", false)),
		"flawless": String(g.get("id", "")) == MissionStatus.VICTORY}


## A roster pilot came home: count the mission for their class, maybe a promotion (logged; the lounge's
## PERSONNEL notice reads Pilots.last_mission["gen_promoted"]).
static func _credit(m: Dictionary, letter: String, ok: bool, flawless: bool) -> void:
	var up := PilotRanks.credit(m, letter, ok, flawless)
	if up != "":
		LogBatch.out("PILOTRANKS PROMOTED %s: %s (%s)" % [full_name(m), up, PilotRanks.progress_text(m)])
		var pl: Array = Pilots.last_mission.get("gen_promoted", [])
		pl.append({"name": full_name(m), "class": up, "id": String(m["id"])})
		Pilots.last_mission["gen_promoted"] = pl


## Did the pilot in AI slot s come home? (The base's count, the same for the roster, the memories and
## the romance: CharMemory.sortie_report.) Alive at the end, ejected and walked out included; a
## self-destruct left armed can't be stopped, so the base counts it (and notes the cause).
static func came_home(s: int) -> bool:
	var alive := true
	for w in Game.wing:
		if int(w.slot) == s:
			alive = bool(w.alive)
			if alive and w is Wingman and String(w.panic) == "sd":
				alive = false  # (left with the self-destruct armed: it can't be stopped, the base counts it)
				_died[s] = String(_died.get(s, "Self-destruct"))
	if not (alive and not _died.has(s)) and Causality.for_wing():
		_glitch[s] = String(_died.get(s, "Killed in action"))  # (THE CAUSALITY GLITCH: home all the same, a GIDS note: finish_sortie)
		return true
	return alive and not _died.has(s)


static var _glitch := {}  # AI slot -> the death that didn't hold, this sortie (came_home)


## A member is killed: off the roster (status kia, callsign retired), onto the Hall of Heroes.
## squad: who flew that sortie (Fallen.squad_of's rows: the death record, scripts/fallen.gd).
static func kia(m: Dictionary, cause: String, mission: String, squad: Array = []) -> Dictionary:
	m["status"] = "kia"
	cause = DeathCause.tidy(cause)  # (CRUSHED: GRAPPLER-CLASS -> "Crushed by a Grappler-class"; old records say "Overrun")
	var r := roster()
	if not r.has("fallen"):
		r["fallen"] = []
	(r["fallen"] as Array).append(m["callsign"])
	(r["members"] as Array).erase(m)  # (the hall entry keeps them)
	var entry := {"name": plain_name(m), "full": full_name(m), "callsign": m["callsign"], "rank": m.get("rank", "2ND LT."),
		"sorties": m.get("sorties", 0), "kills": m.get("kills", 0), "laser_kills": 0, "mission": mission, "cause": cause, "class": PilotRanks.of(m),
		"date": Time.get_date_string_from_system(), "look": m["look"], "id": m["id"], "generated": true}
	if m.has("zero"):  # Zero wing: gone for good from the sortie side (story missions keep her)
		entry.erase("generated")
		entry["zero"] = m["zero"]
		if not r.has("zero_fallen"):
			r["zero_fallen"] = {}
		r["zero_fallen"][String(m["zero"])] = entry
	entry["squad"] = squad  # (Pilots.memorialise moves it to the death record)
	Pilots.memorialise(entry)
	if not m.has("zero") and Net.role != "client":
		Romance.host_fallen(chat_id(m))  # (whoever was seeing or asking a generated pilot: the claim goes with them)
	if m.has("zero"):
		Pilots.zero_kia.emit(String(m["zero"]), entry)
	return entry


# --- a client's own sortie: the fates go to the host (see the header) ---

## Client, launching its own sortie: its id and the roster pilots who'll fly it (the resolved wing,
## wing_wire(AI_SLOTS but 04): the client flies 04, like solo, its picks in the three AI slots).
static func away_begin(wire: Dictionary) -> Dictionary:
	_away_sid = "%d-%d" % [int(Time.get_unix_time_from_system()), randi() % 1000000]
	return {"sid": _away_sid, "ids": wire.values().filter(func(id): return String(id) != "").map(func(id): return String(id))}


## Host: a client's sortie went out with these roster pilots.
static func host_note_away(slot: int, gen: Dictionary, mission: String) -> void:
	var sid := String(gen.get("sid", "")).substr(0, 24)
	var ids: Array = (gen.get("ids", []) as Array).slice(0, AI_SLOTS.size()).map(func(x): return String(x))
	if sid == "" or ids.is_empty():
		return
	if not Pilots.server.has(AWAY_KEY):
		Pilots.server[AWAY_KEY] = {}
	Pilots.server[AWAY_KEY][sid] = {"slot": slot, "ids": ids, "mission": mission.substr(0, 40), "date": Time.get_date_string_from_system()}
	# (the client's sortie briefing welcomed the newcomers on its machine: they're on the roster proper now)
	var news := welcomed(newcomers().map(func(m): return String(m["id"])))
	Pilots.save_server()
	if news:
		Net.send_lounge("server", Pilots.server)
	LogBatch.out("PILOTGEN AWAY slot %d sortie %s: %s" % [slot, sid, ids])


static func _queue_report(main) -> void:
	var cr := _class_result(main)
	var rep := {"rid": _away_sid, "pilots": [], "letter": cr["letter"], "ok": cr["ok"], "flawless": cr["flawless"]}
	var flown := _slots.merged(_zero)
	for s in flown:
		var m: Dictionary = flown[s]
		var alive := true
		for w in Game.wing:
			if int(w.slot) == s:
				alive = bool(w.alive)
		alive = alive and not _died.has(s)
		(rep["pilots"] as Array).append({"id": String(m["id"]), "alive": alive, "kills": int(Game.stats.get(s, {}).get("kills", 0)),
			"cause": DeathCause.hall(String(_died.get(s, "Killed in action")))})
	_away_sid = ""
	if not SortiesFlown.pending.is_empty():  # (SORTIES FLOWN: the host appends this sortie to the base's history)
		rep["flown"] = SortiesFlown.pending
		SortiesFlown.pending = {}
	var box: Array = Pilots.account.get(OUTBOX, [])
	box.append(rep)
	Pilots.account[OUTBOX] = box
	Pilots.save_account()
	LogBatch.out("PILOTGEN REPORT queued for the host: %s" % JSON.stringify(rep))


## Client, connected to a host: send what's queued (again, until it's acked).
static func flush_reports() -> void:
	if Net.role != "client" or not Net.online() or Net.in_sortie():
		return
	for rep in Pilots.account.get(OUTBOX, []):
		Net.send_lounge("gen_report", rep, Net.slot_of_peer(1))
		LogBatch.out("PILOTGEN REPORT sent %s" % rep.get("rid", ""))


static func client_acked(data: Dictionary) -> void:
	var rid := String(data.get("rid", ""))
	var box: Array = (Pilots.account.get(OUTBOX, []) as Array).filter(func(r): return String(r.get("rid", "")) != rid)
	Pilots.account[OUTBOX] = box
	Pilots.save_account()
	LogBatch.out("PILOTGEN REPORT %s acked (%s), %d left" % [rid, "taken" if bool(data.get("ok", false)) else "not known to this host: dropped", box.size()])


## Host: a client's report. Only pilots its sortie flew (AWAY_KEY) and still living count.
static func host_report(slot: int, rep: Dictionary) -> void:
	var sid := String(rep.get("rid", ""))
	var away: Dictionary = Pilots.server.get(AWAY_KEY, {})
	var rec = away.get(sid)
	if not rec is Dictionary or int(rec.get("slot", -1)) != slot:
		LogBatch.out("PILOTGEN REPORT %s from slot %d: rejected (not a sortie of theirs on record)" % [sid, slot])
		Net.send_lounge("gen_ack", {"rid": sid, "ok": false}, slot)
		return
	var ids: Array = rec["ids"]
	SortiesFlown.take_report(slot, rep.get("flown", {}))  # (the base's history: once, with the report that's taken)
	var dead := []
	var seen := {}
	# (who flew it, for the death records: the client's human and the roster pilots it took)
	var hr: Dictionary = Net.roster.get(slot, {})
	var squad := [{"name": String(hr.get("cs", "")) if String(hr.get("cs", "")) != "" else String(hr.get("name", "%02d" % slot)), "key": "", "human": true, "alive": true}]
	for x in living():
		if String(x["id"]) in ids:
			var fate := true
			for p in rep.get("pilots", []):
				if p is Dictionary and String(p.get("id", "")) == String(x["id"]):
					fate = bool(p.get("alive", true))
			squad.append({"name": String(Romance.NAMES[x["zero"]]).to_upper() if x.has("zero") else String(x["callsign"]), "key": chat_id(x), "human": false, "alive": fate})
	for p in (rep.get("pilots", []) as Array).slice(0, AI_SLOTS.size()):
		if not p is Dictionary:
			continue
		var id := String(p.get("id", ""))
		var m := {}
		for x in living():
			if String(x["id"]) == id:
				m = x
		if not id in ids or seen.has(id) or m.is_empty():
			LogBatch.out("PILOTGEN REPORT %s: %s ignored (not flown in that sortie, or not on the roster)" % [sid, id])
			continue
		seen[id] = true
		var glitch: bool = not bool(p.get("alive", true)) and Causality.for_wing()
		PilotRanks.count_sortie(m, bool(rep.get("ok", false)) and not glitch)
		m["kills"] = int(m.get("kills", 0)) + clampi(int(p.get("kills", 0)), 0, 3000)
		if glitch:
			Causality.note(m, String(p.get("cause", "Killed in action")).substr(0, 60), String(rec.get("mission", "")))  # (the host's choice, whatever the guest's game says)
		elif not bool(p.get("alive", true)):
			dead.append(kia(m, String(p.get("cause", "Killed in action")).substr(0, 60), String(rec.get("mission", "")), squad))
		else:
			_credit(m, String(rep.get("letter", "")).substr(0, 1), bool(rep.get("ok", false)), bool(rep.get("flawless", false)))
	away.erase(sid)
	var recruits := ensure(false)
	Pilots.save_server()
	for e in dead:
		LogBatch.out("PILOTGEN KIA %s, KIA (%s) - reported by slot %d" % [e["full"], e["cause"], slot])
	for r in recruits:
		LogBatch.out("PILOTGEN RECRUIT %s" % describe(r))
	Net.send_lounge("gen_ack", {"rid": sid, "ok": true}, slot)
	Net.send_lounge("server", Pilots.server)
	if not dead.is_empty() or not recruits.is_empty():
		Net.send_lounge("personnel", {"dead": dead, "new": recruits})
		Pilots.roster_report.emit(dead, recruits)


# --- Zero wing out on a story mission ---

static func zero_story(mission_id: String) -> bool:
	if not _zero_story.has(mission_id):
		var path := "res://data/missions/%s.json" % mission_id
		var m = Mods.read_json(path) if mission_id != "" and FileAccess.file_exists(path) else null
		_zero_story[mission_id] = mission_id in ZERO_STORIES or (m is Dictionary and bool(m.get("zero_wing", false)))
	return _zero_story[mission_id]


## Who's flying a Zero wing story right now (the pilots' names on the ticker; "" = nobody): Zero wing
## is out with them, not in the lounge.
static func zero_out_with() -> String:
	for k in Net.sorties:
		var d: Dictionary = Net.sorties[k]
		if not (d["slots"] as Array).is_empty() and zero_story(String(d.get("mid", ""))):
			return ", ".join(d["names"])
	return ""


# --- the lounge conversation window (scripts/char_chat.gd) ---

## CharChat's character def for "gen:<member id>" ({} if there's no such pilot).
static func chat_def(cid: String) -> Dictionary:
	if not cid.begins_with("gen:"):
		return {}
	var id := cid.substr(4)
	for m in living():
		if m["id"] == id:
			return _def_of(m)
	return {}


## "2ND LT." -> "2nd Lt.", "CAPT." -> "Capt." (capitalize() made "2 Nd Lt." of it in the chat prompt).
static func rank_title(r: String) -> String:
	var out := PackedStringArray()
	for w in r.strip_edges().split(" ", false):
		var lw := w.to_lower()
		out.append(lw if lw.length() > 0 and lw[0] >= "0" and lw[0] <= "9" else lw.substr(0, 1).to_upper() + lw.substr(1))
	return " ".join(out)


static func _def_of(m: Dictionary) -> Dictionary:
	ensure_age(m)  # (lazily: saved with the roster next time)
	var P := pool()
	var pd: Dictionary = P["personalities"].get(m["pers"], {})
	var others := []
	for o in living():
		if o["id"] != m["id"]:
			others.append("%s (%s)" % [display(o), "Captain Kurenai's veterans" if o.has("zero") else String(P["personalities"].get(o["pers"], {}).get("label", "")).to_lower()])
	var persona := ("(You are %d years old.) You are %s %s, a TSF pilot at this base (full name %s); everyone calls you by your callsign, %s. %s You fly as an AI-slot wingmate in the base's "
		+ "sortie wing (LASERJAGD and the operations), with the player and the other pilots on the roster: %s. Pilots on this base die for good; "
		+ "the ones before you are on the Hall of Heroes wall, and you replaced one of them. You've completed %d sorties and killed %d BETA. "
		+ "You call the player by their callsign. You don't know what any sortie will bring. You're a %s.") % [
		int(m["age"]), rank_title(String(m["rank"])), String(m.get("surname", "")).capitalize(), full_name(m), display(m), pd.get("persona", ""), ", ".join(others),
		int(m.get("sorties", 0)), int(m.get("kills", 0)), "woman" if String((m.get("look", {}) as Dictionary).get("body", "")) == "female" else "man"]
	var tr = m.get("transfer")
	if tr is Dictionary and String(tr.get("from", "")) != "" and bool(tr.get("lead", false)):  # THE FLIGHT LEAD: a transfer-in veteran's past
		persona += " You transferred in from the %s, broken up after the BETA landed in Kyushu this summer; you were sent here to lead the sortie flight (slot 01, the squad leader)." % String(tr["from"])
	elif tr is Dictionary and String(tr.get("from", "")) != "":  # (a transfer picked at RECRUITMENT: not a lead)
		persona += " You transferred in from the %s, broken up after the BETA landed in Kyushu this summer." % String(tr["from"])
	elif String(m.get("record", "")) != "":  # (RECRUITMENT's service record line)
		persona += " Your record before this base: %s" % String(m["record"])
	persona += FlightTwo.persona_line(m)  # (THE TWO-FLIGHT WING: which flight you fly in, and with whom)
	return {
		"greet": PilotMood.greet_lines(chat_id(m), pd.get("greet", ["..."])),  # (grieving: their mood's lines instead: scripts/pilot_mood.gd)
		"sheet": {"name": full_name(m), "rank": m["rank"], "class": PilotRanks.of(m), "progress": PilotRanks.progress_text(m), "callsign": shown_callsign(m), "look": m["look"],
			"unit": "Sortie wing (%s)" % pd.get("label", ""), "bio": pd.get("bio", ""),
			"stats": {"AGE": str(int(m["age"])), "SORTIES": str(int(m.get("sorties", 0))), "KILLS": str(int(m.get("kills", 0))), "FROM": String(m.get("origin", "jp")).to_upper()}},
		"persona": persona,
		"canned": pd.get("greet", ["..."]),
	}


# --- tests: -- --pilotgen-test[=DIR] (roster for several seeds, a KIA and its replacement) ---

static func run_test(seeds: Array) -> void:
	LogBatch.out("PILOTGEN pool: %d callsigns, %d voices (%d with banks), %d portraits, %d bark lines" % [pool()["callsigns"].size(), pool()["voices"].size(),
		(pool()["voices"] as Array).filter(func(v): return voice_ready(String(v["key"]))).size(), pool()["portraits"].size(), pool()["lines"].size()])
	for sd in seeds:
		LogBatch.out("PILOTGEN roster seed %d:" % sd)
		var taken := {"callsign": {}, "portrait": {}, "voice": {}}
		for k in 6:
			var p := generate(int(sd), k, taken)
			taken["callsign"][p["callsign"]] = true
			taken["portrait"][p["look"]["portrait"]] = true
			taken["voice"][p["voice"]] = true
			LogBatch.out("  #%d %s" % [k, describe(p)])
	# a reserved voice (Kirishima's daisuke) on an old roster: re-voiced, the same way twice
	var old := {"seed": 4242, "next": 2, "fallen": [], "members": [generate(4242, 0, {}), generate(4242, 1, {})]}
	old["members"][1]["voice"] = "daisuke"
	old["members"][1]["look"]["body"] = "male"
	var saved = Pilots.server.get(KEY)
	Pilots.server[KEY] = old
	var c1 := _revoice(old)
	var v1 := String(old["members"][1]["voice"])
	old["members"][1]["voice"] = "daisuke"
	var c2 := _revoice(old)
	var v2 := String(old["members"][1]["voice"])
	if saved == null:
		Pilots.server.erase(KEY)
	else:
		Pilots.server[KEY] = saved
	LogBatch.out("PILOTGEN reserved voice: re-voiced %s / %s -> %s, %s (%s)" % [c1, c2, v1, v2, "PASS" if c1 and c2 and v1 == v2 and v1 != "daisuke" and not voice_def(v1).is_empty() else "FAIL"])
	# the gender bias (data/pilot_roster.json female_share): 400 recruits over 40 rosters, and how the voices spread
	var fem := 0
	var vcount := {}
	for sd in 40:
		var tk := {"callsign": {}, "portrait": {}, "voice": {}}
		for k in 10:
			var p := generate(7000 + sd, k, tk)
			if String(p["look"]["body"]) == "female":
				fem += 1
			vcount[p["voice"]] = int(vcount.get(p["voice"], 0)) + 1
	var fvoices := (pool()["voices"] as Array).filter(func(v): return String(v["gender"]) == "female" and voice_active(v)).size()
	var retired_used := vcount.keys().filter(func(k): return not voice_active(voice_def(String(k))))
	LogBatch.out("PILOTGEN gender: %d/400 female (%.0f%%, share %.2f); %d female / %d male active banked voices; %d distinct voices used, retired drawn: %s (%s)" % [fem, fem / 4.0, float(rules()["female_share"]), fvoices,
		(pool()["voices"] as Array).filter(func(v): return String(v["gender"]) == "male" and voice_active(v)).size(), vcount.size(), retired_used,
		"PASS" if absf(fem / 400.0 - float(rules()["female_share"])) < 0.07 and retired_used.is_empty() else "FAIL"])
	# the player's own voice (players_voice): flying tsf_m6, no new recruit gets it
	var pl = Engine.get_main_loop().root.get_node_or_null("Pilots")
	if pl != null:
		var fl: Dictionary = pl.flying()
		var had: Dictionary = (fl.get("look", {}) as Dictionary).duplicate()
		if not fl.has("look"):
			fl["look"] = {}
		fl["look"]["voice"] = "tsf_m6"
		var got := 0
		var tsf := 0
		for k in 300:
			var v := String(generate(9100, k, {})["voice"])
			got += 1 if v == "tsf_m6" else 0
			tsf += 1 if v.begins_with("tsf_") else 0
		fl["look"] = had
		LogBatch.out("PILOTGEN player's voice: flying tsf_m6, %d of 300 recruits got it, %d drew a tsf_* voice (%s)" % [got, tsf, "PASS" if got == 0 and tsf > 0 else "FAIL"])
	# ages (ensure_age): banded by class, fixed, never under 18, shown on the chat sheet and in the persona
	var age_ok := true
	for cls in AGE_BANDS:
		for k in 20:
			var p := generate(5150, k, {})
			p["class"] = cls
			ensure_age(p)
			var first := int(p["age"])
			p["class"] = "ROOKIE"
			ensure_age(p)  # (fixed once: a promotion doesn't change it)
			if first < maxi(18, int(AGE_BANDS[cls][0])) or first > int(AGE_BANDS[cls][1]) or int(p["age"]) != first:
				age_ok = false
	var ap := generate(5150, 0, {})
	ap["class"] = "VETERAN"
	var ad := _def_of(ap)
	age_ok = age_ok and String(ad["sheet"]["stats"].get("AGE", "")) == str(ap["age"]) and String(ad["persona"]).begins_with("(You are %d years old.)" % int(ap["age"]))
	LogBatch.out("PILOTGEN ages: %s VETERAN -> %d (%s)" % [display(ap), int(ap["age"]), "PASS" if age_ok else "FAIL"])
	# determinism: the same seed and recruit number twice
	var a := generate(1234, 3, {})
	var b := generate(1234, 3, {})
	LogBatch.out("PILOTGEN deterministic: %s" % ("YES" if JSON.stringify(a.duplicate().merged({"born": ""}, true)) == JSON.stringify(b.duplicate().merged({"born": ""}, true)) else "NO"))
