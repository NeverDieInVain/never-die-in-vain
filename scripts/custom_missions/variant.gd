extends RefCounted
## GAME OPERATIONS: a custom mission made from one of the game's own sortie types (the Developer 2026-12-19: the builder's
## missions "feel very codexy, nothing plays like it actually belongs to NDIV"; "take a map, build a mission from it, but one
## that feels like it belongs to the game"). Nothing here runs a mission: a variant is the base type (THE SEAWALL, LINE CULL,
## LASERJAGD: HORDE ...), the map it flies, a grade and a short list of CHANGES. At launch the type is rolled and compiled by
## SortieGen exactly as the board does it, the changes are applied to the compiled story mission (apply(), from
## SortieGen.compiled: the roll carries them as "variant"), and main.gd flies it as an ordinary sortie, off the record
## (Game.debug_flight). So the wave director, line posts, allies, defences, wing AI, voiced CP, briefing, HUD and weather are
## the game's own (docs/MISSION_RULES.md 6.1: one shared system per behaviour), and the roll travels in the prime like any.
##
## THE CHANGES (each optional; a type offers the ones it has: capabilities()):
##   "breach": false        no scripted breach: the story's breach and what follows it are skipped, the wall can't be broken
##   "hold_s": n            hold out n seconds (with "breach": false): the type's fight beats share the time, then its ending
##   "no_end": true         hold with no clock and no scripted end (with "breach": false; not with "hold_s"): the fight's
##                          first beats run their stock time, its last runs till the pilots die or the flight withdraws
##                          (the radio wheel's WITHDRAWAL: out of ammo, bingo fuel, flight lost), the game's own end
##   "endless": true        the wave director never runs out of waves
##   "lasers": false        no Laser-class (formations, carriers, the ceiling, the lines that call them); and, unless
##                          "heavy_lasers" says otherwise, no Heavy Laser-class either (a save from before the split: both off)
##   "heavy_lasers": false  no Heavy Laser-class (and its cues and lines); true keeps them with "lasers": false (list item 47)
##   "forts": false         no Fort-class (and their cues and lines)
##   "evac_all": true       EVACUATION: UNTIL EVERYONE IS OUT (list item 44; a type whose hold paces its evacuation, THE SEAWALL's
##                          Shiomi; with "hold_s" or "no_end"): the hold's last beat goes on past its time till the town is
##                          empty (Evac "evac_out": nobody in the town, at the stops or on the road; or no bus left), and
##                          EVAC_SPARE more buses wait on the staging line to make up the ones the BETA burn
##   "weather": "<preset>"  over the roll's (Weather.PRESETS)
##   "time_of_day": "dawn" | "day" | "dusk" | "night"   the hour it's flown at, under whatever weather (Weather.TIMES; to look at only)
##   "tunnel_start", "tunnel_beta", "tunnel_win"   A TUNNEL MAP's own (BLACK MARROW, scripts/op_tunnels.gd): where the flight starts
##                          (TUNNEL_STARTS), how many BETA live in the tunnels (0: none, 1: the mission's own, to 2) and what wins
##                          it (TUNNEL_WINS: the Superior's death, or only an event)
##   "squad_style": "close" | "mid" | "ranged"   the AI flight's fighting range (SQUAD_STYLES; any type)
##   "respawns": n          ARCADE RESPAWNS (list item 37; any type): each human pilot's machine lost n times more, a reserve
##                          pilot takes a fresh TSF at the Forward Command Post or the flight's start (scripts/op_respawn.gd);
##                          -1 unlimited, 0 or none: off (a loss is the end of that pilot's sortie, as in any mission)
##   "pvp": "teams" | "ffa" PvP (list item 38; any type): the human pilots fight each other against the mission's BETA, two
##                          teams or every pilot for themselves (scripts/pvp_match.gd); no AI wingmen; needs respawns (none
##                          set: UNLIMITED). Without it: CO-OP, as every mission.
##   "kill_goal": n         (with "pvp") the first team / pilot to n kills wins and the operation ends; none: the mission's own end
##   "takeover": true       TAKEOVER (list item 8, the old builder's "Allow player takeover"; CO-OP only): a pilot whose TSF is
##                          lost takes over a machine of one of the operation's own TSF FLIGHTs instead (scripts/op_takeover.gd)
##   "insertion": "orbital" THE ORBITAL DROP (the Developer 2026-12-21; CO-OP only): the flight comes down from orbit at the
##                          mission's landing zone (landing(): the type's "orbital" block) in place of its pad, hangar or
##                          carrier opening. Played alone and in a wing, everyone together (scripts/op_orbital.gd)
##   "active_cap": n        ACTIVE BETA (any type): how many BETA think and fight one by one at once, all mission long, in place of
##                          the game's 320 and the mission's own (320 to Swarm.CAP_MOST); the host's CPU pays for them
##   "wing_speed": n        WINGMEN'S SPEED (any type): the fastest the player's AI wingmen cruise, m/s (WING_SPEED); off near BETA (Wingman.wing_top)
##   "director": {...}      THE OPERATION'S OWN WAVES (any type, any map): wave sets of its own beside the mission's waves,
##                          each started and stopped by itself (its "start", events' ["waves", set, "on" | "off"]), and the
##                          mission's own waves on or off ("mission_waves") (scripts/custom_missions/op_director.gd)
##   "radio": {...}         THE MAKER'S OWN RADIO (any type): speakers of their own, a CP of the mission's own, and what that CP says in a
##                          recording of theirs for the game's own CP calls (scripts/custom_missions/own_radio.gd)
##   "scale_players": n     SCALE TO PLAYERS (any type): built for n players; with fewer the herds and waves shrink, with more they grow
##                          (scripts/custom_missions/player_scale.gd; "min_players" on a placed unit or a wave set is its other half)
## A type can say more about itself in data/sorties/<type>/variant.json (THE SEAWALL's: which beats are the hold, what its
## breach leads to, the held ending's beat and lines); a type without one gets the generic rules below.
##
## THE FILE (FORMAT, saved in FOLDER): {"format", "title", "base": mission id, "zone", "grade", "seed": n or "fresh",
## "changes": {...}}, and "sounds" when the maker has put in sounds of their own (own_radio.gd). load_doc / save_doc / validate / launch / describe are the builder's calls.

const FORMAT := "ndiv.variant.1"
const FOLDER := "user://operations"
const EXAMPLES := "res://data/operations"  # (the game's own examples, read-only: SAVE writes a copy to FOLDER)
const BREACH_CUES := ["breach_force", "pour", "overrun", "raze"]
const FORT_CUES := ["fort_go", "fort_keep"]
const LASER_CUES := ["heavy_go", "heavy_raise", "heavy_one", "heavy_kill_rest"]
const SAY_CUES := ["say", "urgent", "urgent_heard"]
const HOLD_MIN_S := 300.0
const HOLD_MAX_S := 3600.0
const Place := preload("res://scripts/custom_missions/placements.gd")  # ("place": what the player put on the map)
const OpDirector := preload("res://scripts/custom_missions/op_director.gd")  # ("director": the operation's own waves)
const OwnRadio := preload("res://scripts/custom_missions/own_radio.gd")  # ("radio" and the file's "sounds")
const PlayerScale := preload("res://scripts/custom_missions/player_scale.gd")  # ("scale_players", "min_players")
const Objectives := preload("res://scripts/custom_missions/objectives.gd")  # ("objectives": several at a time)

static var _lines := {}  # radio line id -> its English (the lines a change drops: those that name what's gone)


# --- the game's types a variant can be made from ---

static var _catalogue: Array = []  # (bases() as last read: base() looks here, so a key press or a title edit rescans no packs; Codex 2026-12-19)


## [{id, name, type, zones: [{zone, name}], grades: [letters], grade, caps}] for every sortie on the board (read afresh).
static func bases() -> Array:
	var out := []
	for t in MissionBoard.all_missions(true):
		if not SortieGen.is_template(t) or MissionBoard.mission_category(t) != "sortie":
			continue
		var id := String(t.get("id", ""))
		var zones := []
		for o in SortieGen.map_options(id):
			if bool(o["ok"]):
				zones.append({"zone": o["zone"], "name": o["name"]})
		if zones.is_empty():
			for z in SortieGen.template_zones(t):
				zones.append({"zone": String(z), "name": String(SortieGen._json("res://data/zones/%s.json" % z).get("name", String(z).to_upper()))})
		var gt := SortieGen.grade_table(String(t["sortie"]))
		var grades := []
		for g in gt.get("order", []):
			if SortieGen.grade_allowed(gt, String(g)):
				grades.append(String(g))
		out.append({"id": id, "name": String(t.get("name", id)), "type": String(t["sortie"]), "zones": zones, "grades": grades,
			"grade": String(gt.get("default", grades[0] if not grades.is_empty() else "")), "caps": capabilities(id), "open": MissionBoard.is_open_map(t)})
	_catalogue = out.duplicate(true)
	return out


static func base(id: String) -> Dictionary:
	if _catalogue.is_empty():
		bases()
	for b in _catalogue:
		if String(b["id"]) == id:
			return (b as Dictionary).duplicate(true)
	return {}


## What the type has to change: {"breach", "hold", "lasers", "forts", "endless"} (true: the change is offered), and the
## hold's default and limits in seconds. Read from the type's packs and definition, so a new type needs nothing here.
static func capabilities(id: String) -> Dictionary:
	var t := SortieGen._json("res://data/missions/%s.json" % id)
	var type := String(t.get("sortie", ""))
	# (what the type flies: its definition and the packs its own stages draw, never a base's packs it doesn't use:
	# LINE CULL is built on LASERJAGD's mission but its kill stage is a kill count, not the nest)
	var def := SortieGen.definition(type)
	var text := JSON.stringify(def)
	for st in def.get("stages", []):
		for v in (st as Dictionary).get("variants", []):
			text += JSON.stringify(SortieGen._pack_ro(type, String(st["id"]), String(v)))
	var hk := hooks(type)
	var hold: Dictionary = hk.get("hold", {})
	# (a type whose job is the Laser-class, LASERJAGD's nest or HIVE BEACH's Heavy Laser: its story waits on their deaths,
	# so it can't lose them, and a clock in place of that job would end its story half told)
	var laser_job := text.contains("\"lasers_dead\"") or text.contains("\"heavy_dead\"")
	return {"breach": text.contains("\"breach_force\"") or hk.has("breach"),
		"hold": not hold.is_empty() or (text.contains("\"director\"") and not laser_job and hk.get("hold") != false and not (def.get("mission", {}) as Dictionary).has("tunnels")),
		"lasers": (text.contains("\"lasers\"") or text.contains("heavy") or text.contains("\"lz\"")) and not laser_job,
		# (its own switch, list item 47, where "lasers" was offered: THE SEAWALL's held one, or a roll's strain, data/sorties/strains.json)
		"heavy": (text.contains("\"lasers\"") or text.contains("heavy") or text.contains("\"lz\"")) and not laser_job,
		"forts": text.contains("\"fort_") or text.contains("\"forts\""),
		"endless": text.contains("\"director\"") and not (def.get("mission", {}) as Dictionary).has("tunnels"),  # (a tunnel map's "director" is its BETA's: HiveDirector)
		"tunnels": (def.get("mission", {}) as Dictionary).has("tunnels"),
		"hold_s": float(hold.get("default_s", 900.0)), "hold_min": float(hold.get("min_s", HOLD_MIN_S)), "hold_max": float(hold.get("max_s", HOLD_MAX_S)),
		"hold_needs_no_breach": bool(hold.get("needs_no_breach", true)),
		"evac": bool(hold.get("evac_paced", false)) and text.contains("\"evac_start\"")}  # (a hold that paces a town's evacuation)


## The type's own word on how it's varied (data/sorties/<type>/variant.json, or its base's), {} if none.
static func hooks(type: String) -> Dictionary:
	var ty := type
	for _i in 5:
		var h := SortieGen._json(SortieGen.DIR + ty + "/variant.json")
		if not h.is_empty():
			return h
		var b = SortieGen._json(SortieGen.DIR + ty + "/sortie.json").get("base")
		if not b is String:
			break
		ty = String(b)
	return {}


# --- the file ---

static func new_doc(base_id: String) -> Dictionary:
	var b := base(base_id)
	var caps: Dictionary = b.get("caps", {})
	var ch := {}
	if bool(caps.get("breach", false)):
		ch["breach"] = false
	if bool(caps.get("hold", false)):
		ch["hold_s"] = float(caps.get("hold_s", 900.0))
	if bool(caps.get("endless", false)):
		ch["endless"] = true
	return {"format": FORMAT, "title": "%s: HOLD OUT" % String(b.get("name", base_id)) if ch.has("hold_s") else String(b.get("name", base_id)),
		"base": base_id, "zone": String((b.get("zones", [{}]) as Array)[0].get("zone", "")) if not (b.get("zones", []) as Array).is_empty() else "",
		"grade": String(b.get("grade", "")), "seed": "fresh", "changes": ch}


## "" if the file can fly, else why not (one line, for the builder's status bar).
const CHANGE_KEYS := ["breach", "lasers", "heavy_lasers", "forts", "endless", "no_end", "hold_s", "evac_all", "weather", "time_of_day", "squad_style", "respawns", "pvp", "kill_goal", "takeover", "insertion", "active_cap", "wing_speed", "director", "objectives", "radio", "scale_players"] + TUNNEL_KEYS + WAVE_KEYS
const WING_SPEED := [60, 200]  # m/s
const WING_SPEED_STEPS := [0, 70, 85, 97, 111, 139, 167]  # (the RULES row: 0 none, then about 250 to 600 km/h)
const TUNNEL_KEYS := ["tunnel_start", "tunnel_beta", "tunnel_win"]
const TUNNEL_STARTS := {"rim": "spire_rim", "tunnel": "spire_solo"}  # (as the file says it: the map's waypoint)
const TUNNEL_WINS := ["superior", "events"]
const TUNNEL_BETA_MAX := 2.0
## PvP (list item 38): the modes ("pvp") and the menu's kill goals (a file may hold any whole number 1 to KILL_GOAL_MAX).
const PVP_MODES := ["teams", "ffa"]
const KILL_GOALS := [0, 5, 10, 20]
const KILL_GOAL_MAX := 99
## ARCADE RESPAWNS (list item 37): the menu's steps (CHANGE ORDERS > RESPAWNS); a file may hold any whole number to RESPAWNS_MAX,
## or RESPAWNS_UNLIMITED.
const RESPAWN_STEPS := [0, 3, 5, 10, -1]
const RESPAWNS_MAX := 99
## ACTIVE BETA: the menu's steps (0: the mission's own); a file may hold any whole number MAX_ACTIVE to CAP_MOST.
const ACTIVE_STEPS := [0, 500, 1000, 1500, 2000]
const RESPAWNS_UNLIMITED := -1
## THE ORBITAL DROP: "insertion"'s values, and the opening's cues that go with the start it replaces (who says what on the pad,
## the hangar's and the catapult's works). What else those beats set (the fleet's guns, the wall, the allies' orders) still runs.
const INSERTIONS := ["orbital"]
const LAUNCH_CUES := ["say", "urgent", "urgent_heard", "park", "hangar_seq", "hangar_first", "hangar_walk", "tube_sfx", "catapult"]
const EVAC_SPARE := 6  # ("evac_all": spare buses, EvacStops "spare_buses")
## THE SQUAD'S STYLE (list item 36, Kaneko's "a close-range squad vs a ranged one"): "squad_style" is the AI flight's
## fighting range, into the compiled mission's own "squad_style" (Wingman.squad_style: "close" in near, "ranged" standing
## off; "mid" the usual). A pilot's own style "range" wins over it.
const SQUAD_STYLES := ["close", "mid", "ranged"]
## THE WAVES (the Developer 2026-12-20: "more control for beta herd spawning density and composition"): the wave director's own
## waves, bigger or smaller ("wave_size", x), packed closer or looser ("wave_spread", x their footprint), coming more or less
## often ("wave_gap", x the pace's gaps), and with set shares of Grappler-, Warrior- and Destroyer-class ("wave_grappler" ...,
## the rest Tank-class; none: the mission's own mix, wave by wave). _waves. "wave_tank" (list item 47: every class its own
## control) sets the Tank-class share too, 0 none; the classes not set fill the rest in the mission's own proportions.
const WAVE_KEYS := ["wave_size", "wave_spread", "wave_gap", "wave_tank", "wave_grappler", "wave_warrior", "wave_destroyer"]
const WAVE_SHARES := ["wave_tank", "wave_grappler", "wave_warrior", "wave_destroyer"]
const WAVE_RANGE := {"wave_size": [0.5, 2.0], "wave_spread": [0.4, 3.0], "wave_gap": [0.5, 2.0], "wave_tank": [0.0, 1.0], "wave_grappler": [0.0, 0.6],
	"wave_warrior": [0.0, 0.6], "wave_destroyer": [0.0, 0.6]}


## THE MAKER'S OWN WORDS (0.7.12): "author", their name, and "briefing", what the pilots are told: on the board, in CUSTOM MISSIONS and
## in the briefing room (each line of it a step on the map, in place of the mission's own briefing).
const AUTHOR_MAX := 32
const BRIEF_MAX := 600
const BRIEF_LINES := 8
## What a roll's "variant" carries that isn't one of the file's "changes": custom_doc takes them out again.
const ROLL_KEYS := ["title", "author", "briefing", "luck", "watch", "players"]
const SEED_MAX := 9007199254740991.0  # (the largest whole number JSON keeps exactly)


static func validate(doc: Dictionary) -> String:
	# (anything else in a text field stopped the checks below with a script error, and the file read as good, 2026-12-22)
	for k in ["format", "title", "base", "zone", "grade", "author", "briefing"]:
		if doc.has(k) and not doc[k] is String:
			return "\"%s\" must be text" % k
	if String(doc.get("format", "")) != FORMAT:
		return "Not a custom mission file (format %s)" % String(doc.get("format", "none"))
	var b := base(String(doc.get("base", "")))
	if b.is_empty():
		return "No such mission in this version of the game: %s" % String(doc.get("base", ""))
	var zone := String(doc.get("zone", ""))
	if not (b["zones"] as Array).any(func(z): return String(z["zone"]) == zone):
		return "%s doesn't fly on the map %s" % [String(b["name"]), zone]
	var g := String(doc.get("grade", ""))
	if g != "" and not (b["grades"] as Array).has(g):
		return "%s has no grade %s" % [String(b["name"]), g]
	# (here, so the kit's checker and the builder's OPEN agree: a seed of 1.5 passed one and not the other, Codex 2026-12-22)
	var sd = doc.get("seed", "fresh")
	if not ((sd is String and sd == "fresh") or ((sd is int or sd is float) and absf(float(sd)) <= SEED_MAX and float(sd) == floorf(float(sd)))):
		return "The seed must be \"fresh\" or a whole number"
	# (a key the game doesn't read is refused, not dropped: a fresh agent put "place" and "events" beside "changes",
	# the check passed and the flight would have had neither, 2026-12-20)
	for k in doc:
		if String(k) in ["place", "events"] + CHANGE_KEYS:
			return "\"%s\" goes inside \"changes\"" % k
		if not String(k) in ["format", "title", "base", "zone", "grade", "seed", "changes", "author", "briefing", "sounds"] and not String(k).begins_with("_"):
			return "Unknown field \"%s\"" % k
	if doc.has("sounds"):
		var oe := OwnRadio.check_sounds(doc["sounds"])
		if oe != "":
			return oe
	var ch = doc.get("changes", {})
	if not ch is Dictionary:
		return "\"changes\" must be an object"
	var caps: Dictionary = b["caps"]
	for k in ch:
		if String(k) in TUNNEL_KEYS and not bool(caps.get("tunnels", false)):
			return "\"%s\" is for a tunnel map: BLACK MARROW" % k
		if bool(caps.get("tunnels", false)) and String(k) in ["place", "director", "insertion", "takeover", "active_cap"] and not (ch[k] is Dictionary and _nothing(ch[k])):
			return "%s is all underground: \"%s\" needs open ground" % [String(b["name"]), k]
		var cap := String({"hold_s": "hold", "no_end": "hold", "heavy_lasers": "heavy", "evac_all": "evac"}.get(String(k), "endless" if String(k) in WAVE_KEYS else String(k)))
		# (any key for a change the mission doesn't offer, whatever its value: Codex's review 2026-12-19, LINE CULL's
		# "breach": true with "no_end" passed and flew its 400-kill ending)
		if caps.has(cap) and not bool(caps[cap]):
			return "%s can't change %s" % [String(b["name"]), {"hold_s": "the hold time", "lasers": "the Laser-class", "heavy_lasers": "the Heavy Laser-class", "forts": "the Fort-class", "evac_all": "its evacuation", "breach": "a breach", "endless": "its waves"}.get(String(k), String(k))]
		match String(k):
			"events":
				var ee := Place.check_events(ch[k], {})
				if ee != "":
					return ee
			"place":
				var pe := Place.check_shape(ch[k])
				if pe != "":
					return pe
				if (not (ch[k].get("update", {}) as Dictionary).is_empty() or not (ch[k].get("remove", []) as Array).is_empty()) \
						and not (doc.get("seed") is float or doc.get("seed") is int):
					return "Moving or removing the mission's own units needs a fixed seed"
			"breach", "lasers", "heavy_lasers", "forts", "endless", "no_end", "evac_all":
				if not ch[k] is bool:
					return "\"%s\" must be true or false" % k
				if k == "evac_all" and ch[k] and not ch.has("hold_s") and not bool(ch.get("no_end", false)):
					return "Until everyone is out needs a hold time or no end"
				if k == "no_end" and ch[k]:
					if ch.has("hold_s"):
						return "Choose a hold time or no end, not both"
					if bool(caps.get("hold_needs_no_breach", true)) and bool(ch.get("breach", true)) and bool(caps.get("breach", false)):
						return "No end needs the scripted breach off"
			"hold_s":
				if not (ch[k] is float or ch[k] is int) or float(ch[k]) < float(caps.get("hold_min", HOLD_MIN_S)) or float(ch[k]) > float(caps.get("hold_max", HOLD_MAX_S)):
					return "Hold time must be %d to %d minutes" % [int(caps.get("hold_min", HOLD_MIN_S)) / 60, int(caps.get("hold_max", HOLD_MAX_S)) / 60]
				if bool(caps.get("hold_needs_no_breach", true)) and bool(ch.get("breach", true)) and bool(caps.get("breach", false)):
					return "A set hold time needs the scripted breach off"
			"weather":
				if not Weather.PRESETS.has(str(ch[k])):
					return "No weather called %s" % str(ch[k])
			"time_of_day":
				if not (ch[k] is String and ch[k] in Weather.TIMES):
					return "\"time_of_day\" must be dawn, day, dusk or night"
			"tunnel_start":
				if not (ch[k] is String and TUNNEL_STARTS.has(ch[k])):
					return "\"tunnel_start\" must be rim or tunnel"
			"tunnel_beta":
				if not (ch[k] is float or ch[k] is int) or float(ch[k]) < 0.0 or float(ch[k]) > TUNNEL_BETA_MAX:
					return "\"tunnel_beta\" must be 0 to %d (1: the mission's own)" % int(TUNNEL_BETA_MAX)
			"tunnel_win":
				if not (ch[k] is String and ch[k] in TUNNEL_WINS):
					return "\"tunnel_win\" must be superior or events"
			"squad_style":
				if not str(ch[k]) in SQUAD_STYLES:
					return "\"squad_style\" must be close, mid or ranged"
			"respawns":
				if not (ch[k] is float or ch[k] is int) or float(ch[k]) != floorf(float(ch[k])) \
						or (int(ch[k]) != RESPAWNS_UNLIMITED and (int(ch[k]) < 0 or int(ch[k]) > RESPAWNS_MAX)):
					return "\"respawns\" must be 0 to %d, or -1 for unlimited" % RESPAWNS_MAX
			"pvp":
				if not str(ch[k]) in PVP_MODES:
					return "\"pvp\" must be teams or ffa"
			"takeover":
				if not ch[k] is bool:
					return "\"takeover\" must be true or false"
			"insertion":
				if not str(ch[k]) in INSERTIONS:
					return "\"insertion\" must be orbital (leave it out for the mission's own start)"
				if landing(String(doc.get("base", "")), zone, Place.start_point(ch.get("place"))).is_empty():
					return "%s has no landing zone on %s: place a start point for it to land at" % [String(b["name"]), zone]
			"wing_speed":
				if not (ch[k] is float or ch[k] is int) or float(ch[k]) < WING_SPEED[0] or float(ch[k]) > WING_SPEED[1]:
					return "\"wing_speed\" must be %d to %d metres a second (leave it out for no limit)" % WING_SPEED
			"active_cap":
				if not (ch[k] is float or ch[k] is int) or float(ch[k]) != floorf(float(ch[k])) or int(ch[k]) < Swarm.MAX_ACTIVE or int(ch[k]) > Swarm.CAP_MOST:
					return "\"active_cap\" must be %d to %d (leave it out for the mission's own)" % [Swarm.MAX_ACTIVE, Swarm.CAP_MOST]
			"scale_players":
				var ke := PlayerScale.check_scale(ch[k])
				if ke != "":
					return ke
			"director":
				var de := OpDirector.check_shape(ch[k])
				if de != "":
					return de
			"objectives":
				var oe := Objectives.check(ch[k])
				if oe != "":
					return oe
			"radio":
				var re := OwnRadio.check(ch[k])
				if re != "":
					return re
			"kill_goal":
				if not (ch[k] is float or ch[k] is int) or float(ch[k]) != floorf(float(ch[k])) or int(ch[k]) < 0 or int(ch[k]) > KILL_GOAL_MAX:
					return "\"kill_goal\" must be 0 to %d" % KILL_GOAL_MAX
				if int(ch[k]) > 0 and pvp(ch) == "":
					return "A kill goal needs \"pvp\""
			"wave_size", "wave_spread", "wave_gap", "wave_tank", "wave_grappler", "wave_warrior", "wave_destroyer":
				var r: Array = WAVE_RANGE[k]
				if not (ch[k] is float or ch[k] is int) or float(ch[k]) < float(r[0]) or float(ch[k]) > float(r[1]):
					return "\"%s\" must be %s to %s" % [k, str(r[0]), str(r[1])]
			_:
				return "Unknown change \"%s\"" % k
	var ne := Objectives.check_events(ch)
	if ne != "":
		return ne
	var se := Place.check_shares(wave_shares(ch), "wave")
	if se != "":
		return "The waves: " + se
	# (an intact wall with no hold has nothing to start the evacuation or send the flight home: Codex's review 2026-12-19)
	if not bool(ch.get("breach", true)) and bool(caps.get("hold", false)) and bool(caps.get("hold_needs_no_breach", true)) \
			and not ch.has("hold_s") and not bool(ch.get("no_end", false)):
		return "With the scripted breach off, choose a hold time or no end"
	var title := String(doc.get("title", ""))
	if title.strip_edges() == "" or title.length() > 60:
		return "The title must be 1 to 60 characters"
	for k in ["author", "briefing"]:
		if not doc.get(k, "") is String:
			return "\"%s\" is text%s" % [k, ", its lines apart by \\n" if k == "briefing" else ""]
	if String(doc.get("author", "")).length() > AUTHOR_MAX or String(doc.get("author", "")).contains("\n"):
		return "\"author\" is a name, at most %d characters" % AUTHOR_MAX
	var br := String(doc.get("briefing", ""))
	if br.length() > BRIEF_MAX or brief_lines(br).size() > BRIEF_LINES:
		return "\"briefing\" is at most %d characters and %d lines" % [BRIEF_MAX, BRIEF_LINES]
	return ""


## An empty "place" or "director", as the builder leaves behind.
static func _nothing(d: Dictionary) -> bool:
	return d.values().all(func(v): return v is Dictionary and v.is_empty() or v is Array and v.is_empty())


## The maker's briefing, line by line (empty ones left out).
static func brief_lines(text: String) -> PackedStringArray:
	var out := PackedStringArray()
	for l in text.split("\n"):
		if l.strip_edges() != "":
			out.append(l.strip_edges())
	return out


static func load_doc(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var stamp := FileAccess.get_modified_time(path)
	if _loaded.has(path) and _loaded[path][0] == stamp:
		return (_loaded[path][1] as Dictionary).duplicate(true)
	var f := FileAccess.open(path, FileAccess.READ)
	var size := f.get_length() if f != null else 0
	f = null
	if size > OwnRadio.FILE_MAX:
		return {}
	# (a file on disk, MISSION_KIT/check-operation.cmd's: Mods.read_json takes a bare path for one of the game's own)
	var d = Mods.read_json(path) if path.contains("://") else JSON.parse_string(FileAccess.get_file_as_string(path))
	if d is Dictionary and size > 200000:
		# (one with sounds in it: the lists read every file each time they're drawn)
		if _loaded.size() >= 8:
			_loaded.clear()
		_loaded[path] = [stamp, (d as Dictionary).duplicate(true)]
	return d if d is Dictionary else {}


static var _loaded := {}  # path -> [when it was changed, what's in it]: the big ones


## Saved as <FOLDER>/<title>.json unless a path is given. Returns the path, or "" if it couldn't be written.
static func save_doc(doc: Dictionary, path := "") -> String:
	if path == "":
		DirAccess.make_dir_recursive_absolute(FOLDER)
		var safe := String(doc.get("title", "operation")).validate_filename().strip_edges()
		path = FOLDER.path_join((safe if safe != "" else "operation") + ".json")
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return ""
	f.store_string(JSON.stringify(doc, "\t"))
	f.close()
	_loaded.erase(path)
	return path


## The player's saved operations, then the game's examples.
static func files() -> Array:
	var out := []
	for dir in [FOLDER, EXAMPLES]:
		if not DirAccess.dir_exists_absolute(dir):
			continue
		for f in DirAccess.get_files_at(dir):
			if f.get_extension().to_lower() == "json":
				out.append(String(dir).path_join(f))
	return out


## What a custom mission is, in words: [where it's flown ("" if the title says it), what it changes]. The builder's first page,
## CUSTOM MISSIONS and the mission board all show this.
static func summary(doc: Dictionary) -> PackedStringArray:
	var b := base(String(doc.get("base", "")))
	if b.is_empty():
		return PackedStringArray(["", ""])
	var title := String(doc.get("title", ""))
	var zname := String(doc.get("zone", "")).to_upper()
	for z in b.get("zones", []):
		if String(z["zone"]) == String(doc.get("zone", "")):
			zname = String(z["name"])
	var ch: Dictionary = doc.get("changes", {})
	var details := PackedStringArray()
	if ch.has("hold_s"):
		details.append(("Hold for %s, then until the town is empty." if ch.get("evac_all", false) else "Hold for %s, then RTB.") % clock(float(ch.hold_s)))  # (list item 54: a set time, not endless)
	if ch.get("no_end", false):
		details.append("No end: hold till the flight withdraws or falls.")
	if ch.get("endless", false):
		details.append("Continuous waves.")
	if not ch.get("breach", true) and b.caps.get("breach",false):
		details.append("No scripted breach.")
	if ch.get("evac_all", false) and not ch.has("hold_s"):
		details.append("Evacuation: until everyone is out.")
	var absent := PackedStringArray()
	if not ch.get("lasers", true):
		absent.append("Laser-class")
	if not heavy_on(ch) and b.caps.get("heavy", false):
		absent.append("Heavy Laser-class")
	if not ch.get("forts", true):
		absent.append("Fort-class")
	if not absent.is_empty():
		details.append("No " + " or ".join(absent) + ".")
	var waves := PackedStringArray()  # (THE WAVES: variant.gd WAVE_KEYS)
	if ch.has("wave_size"):
		waves.append("x%s size" % str(snappedf(float(ch.wave_size), 0.01)))
	if ch.has("wave_spread"):
		waves.append("looser" if float(ch.wave_spread) > 1.0 else "tighter")
	if ch.has("wave_gap"):
		waves.append("less often" if float(ch.wave_gap) > 1.0 else "more often")
	for k in WAVE_SHARES:
		if ch.has(k):
			waves.append("%d%% %s-class" % [roundi(float(ch[k]) * 100.0), String(k).substr(5).capitalize()])
	if not waves.is_empty():
		details.append("Waves: " + ", ".join(waves) + ".")
	if Swarm.own_cap(ch) > 0:
		details.append("Up to %d active BETA." % Swarm.own_cap(ch))
	if respawns(ch) != 0:
		details.append("Respawns: %s." % ("unlimited" if respawns(ch) == RESPAWNS_UNLIMITED else "%d each" % respawns(ch)))
	if pvp(ch) != "":
		details.append("PvP: %s, %s." % ["teams" if pvp(ch) == "teams" else "free for all", "first to %d kills" % kill_goal(ch) if kill_goal(ch) > 0 else "no kill goal"])  # (list item 38)
	elif bool(ch.get("takeover", false)):
		details.append("Takeover on.")  # (list item 8)
	if orbital(ch):
		details.append("Orbital drop.")
	if ch.get("radio") is Dictionary and ch["radio"].has("cp") and OwnRadio.check(ch["radio"]) == "":
		details.append("CP: %s." % OwnRadio.clean(ch["radio"]["speakers"][ch["radio"]["cp"]]["name"], OwnRadio.NAME_MAX))
	if PlayerScale.built_for(ch) > 0:
		details.append("Built for %d player%s, scales to yours." % [PlayerScale.built_for(ch), "" if PlayerScale.built_for(ch) == 1 else "s"])
	elif PlayerScale.used(ch):
		details.append("More BETA or units with more players.")
	var nsets := OpDirector.sets_of(ch.get("director")).size()
	if nsets > 0:
		details.append("%d wave set%s of its own." % [nsets, "" if nsets == 1 else "s"])
	var pl = ch.get("place")
	if pl is Dictionary:
		var n: int = pl.get("add", {}).size() + pl.get("update", {}).size() + pl.get("remove", []).size()
		details.append("%d change%s to the map." % [n, "" if n == 1 else "s"])
	var goals := Objectives.list(ch) if Objectives.check(ch.get("objectives")) == "" else []
	if not goals.is_empty():
		details.append("Objectives: %s." % ", ".join(PackedStringArray(goals.filter(Objectives.from_start).map(Objectives.words))) if goals.any(Objectives.from_start) else "Objectives of its own.")
	var evs = ch.get("events")
	if evs is Array and not evs.is_empty():
		details.append("%d event%s." % [evs.size(), "" if evs.size() == 1 else "s"])
	if ch.is_empty() and doc.get("grade", "") == b.grade and doc.get("seed", "fresh") is String:
		details.append("No changes.")  # (a grade, the weather or a fixed roll is said in the line over it)
	var info := PackedStringArray([zname] if zname != title else [])
	if b.name != zname and b.name != title:
		info.append(b.name)
	if doc.get("grade","") != "":
		info.append("Grade " + doc.grade)
	if ch.has("weather"):
		info.append(String(ch.weather).capitalize())
	if ch.has("time_of_day"):
		info.append(str(ch.time_of_day).capitalize())
	if not doc.get("seed","fresh") is String:
		info.append("Fixed roll")
	return PackedStringArray(["   /   ".join(info), " ".join(details)])


## The missions that came with the player's mods: res:// path -> the mod's name. (EXAMPLES holds the game's own and theirs.)
static func mod_files() -> Dictionary:
	var out := {}
	for m in Mods.found:
		if bool(m.get("loaded", false)):
			for f in Mods.files_of(m):
				if f.begins_with("data/operations/"):
					out["res://" + f] = String(m.get("name", ""))
	return out


## The custom missions in the order and under the headings every list shows them: [[heading, [paths]], ...], the empty ones too.
## mod: only that mod's (its own tab: Mods.mission_tabs).
static func shelves(mod := "") -> Array:
	if mod != "":
		for t in Mods.mission_tabs:
			if t["id"] == mod:
				return [[String(t["tab"]), Mods.mission_files(mod)]]
	var paths := files()
	paths.sort_custom(func(a, b): return FileAccess.get_modified_time(a) > FileAccess.get_modified_time(b))
	var mods := mod_files()
	return [["YOURS", paths.filter(func(p): return not p.begins_with(EXAMPLES))], ["FROM YOUR MODS", paths.filter(func(p): return mods.has(p))],
		["EXAMPLES", paths.filter(func(p): return p.begins_with(EXAMPLES) and not mods.has(p))]]


## The folder the player's own are in, opened: one they've downloaded goes there.
static func open_folder() -> void:
	DirAccess.make_dir_recursive_absolute(FOLDER)
	OS.shell_open(ProjectSettings.globalize_path(FOLDER))


## One line for the menu: the base, the map, the grade and the changes in words.
static func describe(doc: Dictionary) -> String:
	var b := base(String(doc.get("base", "")))
	var zname := String(doc.get("zone", "")).to_upper()
	for z in b.get("zones", []):
		if String(z["zone"]) == String(doc.get("zone", "")):
			zname = String(z["name"])
	var ch: Dictionary = doc.get("changes", {})
	var w := []
	if ch.has("hold_s"):
		# (list item 54: "players think it's endless"; list item 44: or on till the town's empty)
		w.append(("Hold %s, then till the town is empty" if bool(ch.get("evac_all", false)) else "Hold %s, then RTB") % clock(float(ch["hold_s"])))
	if bool(ch.get("no_end", false)):
		w.append("No end: hold till you withdraw")
	if not bool(ch.get("breach", true)):
		w.append("no breach")
	if bool(ch.get("endless", false)):
		w.append("endless waves")
	if not bool(ch.get("lasers", true)):
		w.append("no Laser-class")
	if not heavy_on(ch):
		w.append("no Heavy Laser-class")
	if not bool(ch.get("forts", true)):
		w.append("no Fort-class")
	if bool(ch.get("evac_all", false)) and not ch.has("hold_s"):
		w.append("evacuation until everyone is out")
	if ch.has("weather"):
		w.append(String(ch["weather"]))
	if ch.has("time_of_day"):
		w.append({"dawn": "at dawn", "day": "by day", "dusk": "at dusk", "night": "at night"}.get(str(ch["time_of_day"]), ""))
	if ch.has("tunnel_start"):
		w.append("starts in the tunnels" if str(ch["tunnel_start"]) == "tunnel" else "starts on the rim")
	if ch.has("tunnel_beta"):
		w.append("no BETA in the tunnels" if float(ch["tunnel_beta"]) <= 0.0 else "tunnel BETA x%s" % str(snappedf(float(ch["tunnel_beta"]), 0.01)))
	if str(ch.get("tunnel_win", "superior")) == "events":
		w.append("won by its events")
	if str(ch.get("squad_style", "mid")) != "mid":
		w.append("%s squad" % ("close-range" if str(ch["squad_style"]) == "close" else "ranged"))
	if respawns(ch) != 0:
		w.append(respawns_text(respawns(ch)).to_lower())
	if pvp(ch) != "":
		w.append(pvp_text(ch).to_lower())
	elif bool(ch.get("takeover", false)):
		w.append("takeover")
	if orbital(ch):
		w.append("orbital drop")
	if Swarm.own_cap(ch) > 0:
		w.append("%d active BETA" % Swarm.own_cap(ch))
	if ch.has("wave_size"):
		w.append("waves x%s" % str(snappedf(float(ch["wave_size"]), 0.01)))
	if ch.has("wave_spread"):
		w.append("waves %s" % ("looser" if float(ch["wave_spread"]) > 1.0 else "tighter"))
	if ch.has("wave_gap"):
		w.append("waves %s often" % ("less" if float(ch["wave_gap"]) > 1.0 else "more"))
	for k in WAVE_SHARES:
		if ch.has(k):
			w.append("%d%% %s-class" % [roundi(float(ch[k]) * 100.0), k.substr(5).capitalize()])
	if PlayerScale.built_for(ch) > 0:
		w.append("built for %d player%s, scales" % [PlayerScale.built_for(ch), "" if PlayerScale.built_for(ch) == 1 else "s"])
	var nsets := OpDirector.sets_of(ch.get("director")).size()
	if nsets > 0:
		w.append("%d wave set%s of its own" % [nsets, "" if nsets == 1 else "s"])
	if ch.get("director") is Dictionary and not bool(ch["director"].get("mission_waves", true)):
		# (off until an event brings them: a calm first two minutes read as "off" for good, 2026-12-22)
		var later: bool = ch.get("events") is Array and (ch["events"] as Array).any(func(e): return e is Dictionary and e.get("do") is Array \
				and (e["do"] as Array).any(func(c): return c is Array and c.size() > 2 and str(c[0]) == "waves" and str(c[1]) == "mission" and str(c[2]) != "off"))
		w.append("the mission's own waves wait for an event" if later else "the mission's own waves off")
	var put: int = (ch["place"].get("add", {}) as Dictionary).size() if ch.get("place") is Dictionary and ch["place"].get("add", {}) is Dictionary else 0
	var evn: int = (ch["events"] as Array).size() if ch.get("events") is Array else 0
	if put > 0:
		w.append("%d thing%s placed on the map" % [put, "" if put == 1 else "s"])
	var goals: int = Objectives.list(ch).size()
	if goals > 0:
		w.append("%d objective%s" % [goals, "" if goals == 1 else "s"])
	if evn > 0:
		w.append("%d event%s" % [evn, "" if evn == 1 else "s"])
	return "%s   /   %s   /   GRADE %s\n%s" % [String(b.get("name", doc.get("base", ""))), zname, String(doc.get("grade", "-")),
		", ".join(w) if not w.is_empty() else "As the game flies it"]


# --- the launch ---

## Set the game up to fly the variant next time main.tscn loads (as the PLAYTESTING page's sorties: off the record, the
## type's own flight). The caller leaves the menu for main.tscn. False (with nothing changed) if the file can't fly.
## watch: WATCH OPERATION (a hidden first event turns the free camera on: StoryEvents "watch", FreeCam.watch).
static var flying_doc := {}  # (the operation being flown from here: a test run reads its events and waves by name, test_run.gd)


## players: TEST's AS N PLAYERS, how many SCALE TO PLAYERS and MINIMUM PLAYERS count. Only the count: it's still flown alone.
static func launch(doc: Dictionary, watch := false, players := 1) -> bool:
	if check(doc) != "":
		return false
	flying_doc = doc.duplicate(true)
	var id := String(doc["base"])
	DebugScenes.clear()
	Game.debug_flight = true
	Game.mission_id = id
	Game.ai_wing = null
	SortieGen.forget(id)
	# (the roll alone, not set_roll: that also sets the board's DIFFICULTY and MAP picks for the type, and an operation
	# leaves the player's board as they set it; Codex 2026-12-19)
	SortieGen.rolls[id] = roll_for(doc)
	if watch:
		SortieGen.rolls[id]["variant"]["watch"] = true
	PlayerScale.stamp(id, players)
	fly_as(players)
	return true


## flying_doc as n players fly it (SCALE TO PLAYERS, MINIMUM PLAYERS): the test run shows and reports what's really there.
static func fly_as(n: int) -> void:
	if PlayerScale.used(flying_doc.get("changes", {})):
		flying_doc["changes"] = PlayerScale.flown(flying_doc["changes"], clampi(n, 1, PlayerScale.PLAYERS[1]), stock(flying_doc))


## The sortie roll an operation flies: its map, grade and seed, its changes in "variant". Every machine compiles the
## same mission from it (SortieGen.compiled), so a wing's host sends it in the prime (MissionBoard: ORDERS).
static func roll_for(doc: Dictionary) -> Dictionary:
	var id := String(doc["base"])
	var tpl := SortieGen._json("res://data/missions/%s.json" % id)
	var sraw = doc.get("seed", "fresh")
	var sd: int = randi() if sraw is String else int(sraw)
	var r := SortieGen.roll(tpl, sd, {"zone": String(doc["zone"])}, String(doc.get("grade", "")))
	r["variant"] = (doc.get("changes", {}) as Dictionary).duplicate(true)
	OwnRadio.hold(doc)  # (its sounds: this PC plays them, and gives them to the others: own_radio_net.gd)
	r["variant"]["title"] = String(doc.get("title", ""))
	for k in ["author", "briefing"]:
		if String(doc.get(k, "")).strip_edges() != "":
			r["variant"][k] = String(doc[k]).strip_edges()
	r["variant"]["luck"] = _luck()  # (the events' "chance" and "one_of", the same on every machine: StoryEvents)
	r["map"] = String(doc["zone"])
	if MapImport.is_map(String(doc["zone"])):
		r["own_map"] = MapImport.wire(String(doc["zone"]))  # (the others need the same map: SortieGen.roll_issue)
	LogBatch.out("OPERATION %s on %s, grade %s, seed %d: %s" % [id, doc["zone"], r.get("grade", ""), sd, JSON.stringify(r["variant"])])
	return r


## This flight's luck. --op-luck=<n>: that one (tests).
static func _luck() -> int:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--op-luck="):
			return a.get_slice("=", 1).to_int()
	return randi() & 0x3fffffff


## Is this compiled mission a game operation? (Off the record: no pilot dies or is credited in one.)
static func flying(mission_data: Dictionary) -> bool:
	return (mission_data.get("sortie_roll", {}) as Dictionary).get("variant") is Dictionary


## The mission a doc starts from, compiled as it will fly but without its placements: what the editor shows and what
## a doc's "place" ids are checked against. A fresh seed compiles seed 0's (placing the mission's own units fixes the seed).
## Nothing the game holds changes.
static func stock(doc: Dictionary) -> Dictionary:
	var id := String(doc.get("base", ""))
	if base(id).is_empty():
		return {}
	var tpl := SortieGen._json("res://data/missions/%s.json" % id)
	var sraw = doc.get("seed", "fresh")
	var r := SortieGen.roll(tpl, 0 if sraw is String else int(sraw), {"zone": String(doc.get("zone", ""))}, String(doc.get("grade", "")))
	var m := SortieGen.compile(tpl, r)
	var ch: Dictionary = (doc.get("changes", {}) as Dictionary).duplicate(true)
	ch.erase("place")
	ch.erase("objectives")
	ch.erase("events")  # (the base as the events see it: their own line ids mustn't vouch for themselves, Codex's review)
	return apply(m, ch)


## validate, then the placements' ids against the compiled mission: "" or what's wrong. (Compiles: on loading a file and
## before a flight, not on every key.)
static func check(doc: Dictionary) -> String:
	var e := validate(doc)
	var ch: Dictionary = doc.get("changes", {})
	if e != "" or not (ch.get("place") is Dictionary or ch.get("events") is Array or ch.get("director") is Dictionary or ch.has("objectives")):
		return e
	var st := stock(doc)
	if ch.get("director") is Dictionary:
		e = OpDirector.check_targets(st, ch["director"], ch.get("place", {}) if ch.get("place") is Dictionary else {})
	if e == "" and ch.get("place") is Dictionary:
		e = Place.check_targets(st, ch["place"])
	if e == "" and ch.get("events") is Array:
		e = Place.check_events(ch["events"], st, ch.get("place", {}) if ch.get("place") is Dictionary else {})
	if e == "" and ch.has("objectives"):
		e = Objectives.check_targets(ch["objectives"], st, ch.get("place", {}) if ch.get("place") is Dictionary else {})
	return e


# --- the changes (SortieGen.compiled: the compiled story mission, before the flight's callsign goes in) ---

static func apply(m: Dictionary, ch: Dictionary) -> Dictionary:
	var st: Dictionary = m.get("story", {})
	if not st.get("beats") is Array:
		return m
	var hk := hooks(String(m.get("sortie_type", "")))
	if String(ch.get("title", "")) != "":
		m["name"] = String(ch["title"])
		st["title"] = String(ch["title"])
	m["op_luck"] = int(ch.get("luck", 0))
	if ch.has("weather"):
		m["weather"] = String(ch["weather"])
	if str(ch.get("time_of_day", "")) in Weather.TIMES:
		m["time_of_day"] = str(ch["time_of_day"])  # (main.gd: Weather.parse. Another player's mission: only a name off the list)
		if m["time_of_day"] != "dusk" and m.get("sortie_facts") is Array:  # (a rolled dusk's briefed fact, "WEATHER: DUSK": not at this hour)
			m["sortie_facts"] = m["sortie_facts"].filter(func(f): return str(f.get("en", "")) != "WEATHER: DUSK")
	if m.get("tunnels") is Dictionary:
		_tunnels(m["tunnels"], PlayerScale.tunnels(ch))
		if str(ch.get("tunnel_start", "")) == "tunnel" or pvp(ch) != "":
			m.erase("orbital_drop")  # (BLACK MARROW's own drop comes down on the rim, for a flight on one side)
	if ch.has("squad_style"):
		m["squad_style"] = str(ch["squad_style"])  # (main_core._formation_flanks: Wingman.squad_style)
	if ch.has("wing_speed"):
		m["wing_speed"] = float(ch["wing_speed"])  # (the same: Wingman.wing_speed)
	if Swarm.own_cap(ch) > 0:
		m["active_cap"] = Swarm.own_cap(ch)  # (ACTIVE BETA: Story.setup, WaveDirector)
	if respawns(ch) != 0:
		m["respawns"] = respawns(ch)  # (ARCADE RESPAWNS: Story.setup makes an OpRespawn on every machine)
	if pvp(ch) != "":
		# (PvP, list item 38: Story.setup makes a PvpMatch on every machine; a lost pilot always comes back in PvP: no
		# respawns set is UNLIMITED)
		m["pvp"] = pvp(ch)
		m["kill_goal"] = kill_goal(ch)
		if respawns(ch) == 0:
			m["respawns"] = RESPAWNS_UNLIMITED
	elif bool(ch.get("takeover", false)):
		m["takeover"] = true  # (TAKEOVER, list item 8: Story.setup makes an OpTakeover on every machine when there are TSF FLIGHTs)
	if not bool(ch.get("lasers", true)):
		_no_laser_class(m)
	if not heavy_on(ch):
		_no_heavy(m)
	if not bool(ch.get("forts", true)):
		_no_forts(m)
	if not bool(ch.get("breach", true)):
		_no_breach(m, hk)
	var all_out := bool(ch.get("evac_all", false)) and m.get("evac") is Dictionary
	if ch.has("hold_s") and not bool(ch.get("breach", false)):  # (validate: a type with a breach holds with it off)
		_hold(m, hk, clampf(float(ch["hold_s"]), HOLD_MIN_S, HOLD_MAX_S), false, all_out)
	elif bool(ch.get("no_end", false)) and not bool(ch.get("breach", false)):
		_hold(m, hk, 0.0, true)  # (nothing closes the evacuation: the buses run till the town is empty anyway)
	if all_out:
		m["evac"]["spare_buses"] = EVAC_SPARE
	if bool(ch.get("endless", false)):
		var pace: Dictionary = (st.get("director", {}) as Dictionary).get("pace", {})
		for k in pace:
			pace[k]["waves"] = 1000000
	if WAVE_KEYS.any(func(k): return ch.has(k)):
		_waves(m, ch)
	var whole := ch
	if PlayerScale.used(ch) and ch.get("players") is int:
		# (launched: from here on it's the mission for that many players. The kill counts look at the mission's own BETA as they were)
		var n := clampi(int(ch["players"]), 1, PlayerScale.PLAYERS[1])
		ch = PlayerScale.fit(ch, n, m)
		PlayerScale.fit_stock(m, whole, n)
		m["op_players"] = n
	var at := Place.start_point(ch.get("place"))  # (the player's START POINT)
	if orbital(ch) or not at.is_empty():
		_open_at(m, _lz(String(m.get("id", "")), String(m.get("zone", "")), at), orbital(ch))
	if ch.get("director") is Dictionary:
		# (after the mission's own waves are resized: the operation's are its own size; before the placements: their spawn
		# points and reserve herds go into the director, made here for a mission with none)
		OpDirector.apply(m, ch["director"], ch.get("place", {}) if ch.get("place") is Dictionary else {})
	if ch.get("place") is Dictionary:
		OpDirector.for_reserves(m, ch["place"])
		Place.apply(m, ch["place"])
	var evs: Array = (ch["events"] as Array).duplicate(true) if ch.get("events") is Array else []
	if bool(ch.get("watch", false)):
		evs.push_front({"id": "_watch", "when": {}, "do": [["watch"]]})  # (WATCH OPERATION: the free camera from the start)
	var goals := not Objectives.list(ch).is_empty()
	if goals:
		st["objectives"] = Objectives.compiled(ch)  # (several at a time: scripts/story_objectives.gd, which the events run)
	if not evs.is_empty() or goals:
		# (scripts/story_events.gd: "win" goes on to the mission's own way home, "lose" to its abort)
		st["events"] = evs
		_own_reserves_early(m, st["events"])
		st["win_beat"] = _resolve(m, String(hk.get("win_beat", "@stage:rtb")))
		st["lose_beat"] = String(hk.get("lose_beat", "rtb_abort"))
		if hk.get("hold") is Dictionary and hk["hold"].get("then_drop_lines") is Array:
			st["win_drop"] = hk["hold"]["then_drop_lines"]  # (the way home's lines about a defence that broke: not after a win)
	if String(ch.get("briefing", "")) != "":
		_brief(m, ch)
	if goals:
		_goals(m, ch)
	if m.has("op_players"):
		LogBatch.out(PlayerScale.numbers(m))
	m["game_operation"] = whole.duplicate(true)  # (the logs: a custom game operation, these changes; never "operation", the LASERJAGD nests' key)
	LogBatch.out("OPERATION applied to %s: %s" % [m.get("id", ""), JSON.stringify(ch)])
	return m


## The maker's briefing in the briefing room: a line a step, over the map with the flight's start on it.
static func _brief(m: Dictionary, ch: Dictionary) -> void:
	var spot: Array = Place.flight_start(m)
	var steps := []
	for l in brief_lines(String(ch["briefing"])):
		steps.append({"en": l, "title": String(m.get("name", ""))})  # (read out by the base's own officer, as any briefing)
	if not steps.is_empty() and spot.size() == 2:
		steps[0]["cam"] = [float(spot[0]), float(spot[1]), 9000.0]
		steps[0]["do"] = [{"t": "mark", "at": spot, "kind": "lz", "label": "START"}]
	if not steps.is_empty():
		var rows: Array = [["MADE BY", String(ch["author"]).to_upper()]] if String(ch.get("author", "")) != "" else []
		rows += m.get("params", []) if m.get("params") is Array else []
		m["params"] = rows
		steps[0]["params"] = rows.map(func(r): return String(r[0]))
		m["briefing"] = steps


## The objectives there from the start, a row each on the briefing's order sheet. (The ones an event adds stay a surprise.)
static func _goals(m: Dictionary, ch: Dictionary) -> void:
	var out := []
	for o in Objectives.list(ch).filter(Objectives.from_start):
		out.append(["OBJECTIVE %d" % (out.size() + 1), Objectives.words(o) + ("" if Objectives.needed(o) else "  (OPTIONAL)")])
	m["params"] = out + (m.get("params", []) if m.get("params") is Array else [])
	var steps = m.get("briefing")
	if steps is Array and not steps.is_empty() and steps[0] is Dictionary:
		steps[0]["params"] = out.map(func(r): return r[0]) + (steps[0].get("params", []) if steps[0].get("params") is Array else [])


## An event that brings on one of the mission's own reserves (["ally_spawn", "<its allies_later key>"]: THE SEAWALL's "a10",
## the Developer 2026-12-20: "3 A10's that slowly fly in and park on the wall like the real mission") takes the story's arrival
## with it: the beat's own ally_spawn of it and the radio calls named for it there (an id with "_<key>": st_sw_cp_a10,
## st_sw_01_a10) leave that beat and go out with the event, so the call still comes with them and not again later.
static func _own_reserves_early(m: Dictionary, events: Array) -> void:
	var later: Dictionary = m.get("allies_later", {}) if m.get("allies_later") is Dictionary else {}
	var moved := {}
	for e in events:
		if not (e is Dictionary and e.get("do") is Array):
			continue
		for c in (e["do"] as Array).duplicate():
			if not (c is Array and c.size() > 1 and String(c[0]) == "ally_spawn"):
				continue
			var key := String(c[1])
			if key.begins_with("op_") or not later.has(key) or moved.has(key):
				continue
			moved[key] = true
			var said := {}
			for d in e["do"]:
				if d is Array and d.size() > 1 and String(d[0]) in ["say", "urgent"]:
					said[String(d[1])] = true
			for b in _beats(m):
				var cues: Array = b.get("cues", [])
				if not cues.any(func(q): return q is Array and q.size() > 2 and String(q[1]) == "ally_spawn" and String(q[2]) == key):
					continue
				var kept := []
				for q in cues:
					if q is Array and q.size() > 2 and String(q[1]) == "ally_spawn" and String(q[2]) == key:
						continue
					if q is Array and q.size() > 2 and String(q[1]) in ["say", "urgent"] and String(q[2]).contains("_" + key):
						if not said.has(String(q[2])):
							said[String(q[2])] = true
							e["do"].append([String(q[1]), String(q[2])])
						continue
					kept.append(q)
				b["cues"] = kept


## THE WAVES (WAVE_KEYS): the director's pooled formations resized, spread and remixed, its paces' gaps stretched; the caps
## on how many are in play grow with a bigger wave, or the bigger waves would only wait. Its herds and set pieces stay.
static func _waves(m: Dictionary, ch: Dictionary) -> void:
	var dr = (m.get("story", {}) as Dictionary).get("director")
	if not dr is Dictionary:
		return
	var groups: Dictionary = m["story"].get("groups", {})
	var size_k := float(ch.get("wave_size", 1.0))
	var spread_k := float(ch.get("wave_spread", 1.0))
	var gap_k := float(ch.get("wave_gap", 1.0))
	var shares := wave_shares(ch)
	var fl: Array = m.get("formations", [])
	var done := {}
	for e in dr.get("pool", []):
		var fi := int(groups.get(String(e.get("group", "")), -1))
		if fi < 0 or fi >= fl.size() or done.has(fi) or not fl[fi] is Dictionary:
			continue
		done[fi] = true
		var f: Dictionary = fl[fi]
		f["count"] = maxi(10, roundi(float(f.get("count", 0)) * size_k))
		f["rx"] = float(f.get("rx", 100.0)) * spread_k * sqrt(size_k)  # (a bigger wave covers more ground at the same density)
		f["rz"] = float(f.get("rz", 100.0)) * spread_k * sqrt(size_k)
		if not shares.is_empty():
			f["mix"] = Place.remix(f.get("mix", {}), shares)
	for pk in (dr.get("pace", {}) as Dictionary):
		var p: Dictionary = dr["pace"][pk]
		if gap_k != 1.0:
			p["every"] = float(p.get("every", 45.0)) * gap_k
			if p.get("every_ramp") is Array:
				p["every_ramp"] = (p["every_ramp"] as Array).map(func(v): return float(v) * gap_k)
		if size_k > 1.0:
			for k in ["max_alive", "max_total", "wave_room"]:
				if p.has(k):
					p[k] = roundi(float(p[k]) * size_k)


static func _beats(m: Dictionary) -> Array:
	return m["story"]["beats"]


static func _beat(m: Dictionary, id: String) -> Dictionary:
	for b in _beats(m):
		if String(b.get("id", "")) == id:
			return b
	return {}


## A stage's entry ("@stage:<id>": its first beat in the chain's order), or the id as it is.
static func _resolve(m: Dictionary, id: String) -> String:
	if not id.begins_with("@stage:"):
		return id
	for b in _beats(m):
		if String(b.get("stage", "")) == id.substr(7):
			return String(b["id"])
	return ""


## Every beat's cues without those `drop` says (a Callable on the cue).
static func _strip(m: Dictionary, drop: Callable) -> void:
	for b in _beats(m):
		var keep := []
		for c in b.get("cues", []):
			if not (c is Array and drop.call(c)):
				keep.append(c)
		b["cues"] = keep


## The English of a radio line (every table the radio reads), "" if none.
static func _line_en(id: String) -> String:
	if _lines.is_empty():
		var paths := ["res://data/radio_lines.json"]
		paths.append_array(Radio.EXTRA_LINES)
		for p in paths:
			var d = Mods.read_json(p) if FileAccess.file_exists(p) else null
			var ls = d.get("lines", {}) if d is Dictionary else {}
			if ls is Dictionary:
				for k in ls:
					_lines[String(k)] = String(ls[k].get("en", "")) if ls[k] is Dictionary else ""
			elif ls is Array:
				for l in ls:
					if l is Dictionary:
						_lines[String(l.get("id", ""))] = String(l.get("en", ""))
	return String(_lines.get(id, ""))


## A spoken cue whose line names any of these words (a Fort-class line with no Fort-class): dropped.
static func _drop_lines_naming(m: Dictionary, words: Array, but: Array = []) -> void:
	_strip(m, func(c: Array) -> bool:
		if c.size() < 3 or not String(c[1]) in SAY_CUES:
			return false
		var en := _line_en(String(c[2])).to_lower()
		for x in but:
			en = en.replace(String(x), "")  # (words that aren't these: "heavy laser-class" isn't the Laser-class)
		for w in words:
			if en.contains(String(w)):
				return true
		return false)


## The briefing's steps and facts that name any of these words (the strains' "HEAVY LASER SIGNATURE REPORTED" with no Heavy
## Laser-class in the mission): left out.
static func _drop_brief_naming(m: Dictionary, words: Array, but: Array = []) -> void:
	var names := func(s: String) -> bool:
		s = s.to_lower()
		for x in but:
			s = s.replace(String(x), "")
		for w in words:
			if s.contains(String(w)):
				return true
		return false
	m["briefing"] = (m.get("briefing", []) as Array).filter(func(st): return not (st is Dictionary and
		(names.call(String(st.get("title", ""))) or names.call(String(st.get("label", ""))))))
	m["sortie_facts"] = (m.get("sortie_facts", []) as Array).filter(func(f): return not (f is Dictionary and names.call(String(f.get("en", "")))))


## "15:00": a hold's time as the HUD's countdown shows it.
static func clock(seconds: float) -> String:
	var n := roundi(seconds)
	return "%d:%02d" % [n / 60, n % 60]


## ARCADE RESPAWNS: each human pilot's count in the changes (RESPAWNS_UNLIMITED, 0 off; anything else unreadable: off).
static func respawns(ch: Dictionary) -> int:
	var v = ch.get("respawns", 0)
	if not (v is float or v is int):
		return 0
	var n := int(v)
	return n if n == RESPAWNS_UNLIMITED or (n > 0 and n <= RESPAWNS_MAX) else 0


## "UNLIMITED RESPAWNS", "3 RESPAWNS EACH", "1 RESPAWN EACH" ("" off).
static func respawns_text(n: int) -> String:
	if n == RESPAWNS_UNLIMITED:
		return "UNLIMITED RESPAWNS"
	return "" if n <= 0 else "%d RESPAWN%s EACH" % [n, "" if n == 1 else "S"]


## PvP's mode in the changes: "teams", "ffa", "" (CO-OP: anything else).
static func pvp(ch: Dictionary) -> String:
	var v := str(ch.get("pvp", ""))
	return v if v in PVP_MODES else ""


## THE ORBITAL DROP on in the changes? (CO-OP only, as TAKEOVER: PvP places its own pilots.)
## A TUNNEL MAP's rules into the mission's own "tunnels" block (op_tunnels.gd). The pool stays its size (what lives there at once, on
## every machine alike); how many come of it is the waves' "scale" and the director's "k".
static func _tunnels(t: Dictionary, ch: Dictionary) -> void:
	if TUNNEL_STARTS.has(str(ch.get("tunnel_start", ""))):
		t["start"] = TUNNEL_STARTS[str(ch["tunnel_start"])]
	if str(ch.get("tunnel_win", "")) in TUNNEL_WINS:
		t["win"] = str(ch["tunnel_win"])
		if t["win"] == "events":
			t.erase("words")  # (the mission maker's own story: not BLACK MARROW's orders over it)
	if not (ch.get("tunnel_beta") is float or ch.get("tunnel_beta") is int):
		return
	var k := clampf(float(ch["tunnel_beta"]), 0.0, TUNNEL_BETA_MAX)
	if k <= 0.0:
		t.erase("swarm")
		return
	var sw: Dictionary = t.get("swarm", {})
	sw["scale"] = float(sw.get("scale", 1.0)) * k
	if sw.get("director") is Dictionary:
		sw["director"]["k"] = float(sw["director"].get("k", 1.0)) * k


static func orbital(ch: Dictionary) -> bool:
	return str(ch.get("insertion", "")) == "orbital" and pvp(ch) == ""


## Where the drop comes down for a mission on a map: the type's "orbital" block (data/sorties/<type>/variant.json, or its
## base's): {"zones": {"<zone>": {"at": [x, z], "face": [x, z] (what the flight looks at), "first": the beat the story starts
## on (none: the first after the opening's waits), "min_t": s (that beat runs this long at the least)}}}. A zone with no "at"
## lands on the mission's own start. {} with "none" of it: not offered. placed: the player's own START POINT (Place.start_point),
## where it lands instead, on any map.
static func landing(id: String, zone: String, placed := {}) -> Dictionary:
	return _lz(id, zone, placed) if ResourceLoader.exists("res://scripts/dive/insertion.gd") else {}


static func _lz(id: String, zone: String, placed: Dictionary) -> Dictionary:
	var type := String(SortieGen._json("res://data/missions/%s.json" % id).get("sortie", ""))
	var zs = (hooks(type).get("orbital", {}) as Dictionary).get("zones", {})
	var known: bool = zs is Dictionary and zs.get(zone) is Dictionary
	if not known and placed.is_empty():
		return {}
	var lz: Dictionary = (zs[zone] as Dictionary).duplicate(true) if known else {}
	lz["zone"] = zone
	if not placed.is_empty():
		var f := deg_to_rad(float(placed["face"]))
		lz["at"] = [float(placed["at"][0]), float(placed["at"][1])]
		lz["face"] = [lz["at"][0] + sin(f) * 1000.0, lz["at"][1] - cos(f) * 1000.0]
		lz["placed"] = true
	return lz


## The mission's opening swapped for a start in the open, by the ORBITAL DROP (drop) or standing there already (the player's START
## POINT): the pad's, hangar's or carrier's beats go (what they set still runs, at the start), and the flight's start, its
## respawns' too, is lz's.
static func _open_at(m: Dictionary, lz: Dictionary, drop: bool) -> void:
	if lz.is_empty():
		return
	var st: Dictionary = m["story"]
	var beats := _beats(m)
	var first := String(lz.get("first", ""))
	if _beat(m, first).is_empty():
		first = ""
	var carried := []
	while beats.size() > 1 and (String(beats[0].get("id", "")) != first if first != "" \
			else String(beats[0].get("stage", "")) == "start" and String(beats[0].get("pilot", "")) == "wait"):
		for c in beats[0].get("cues", []):
			if c is Array and c.size() > 1 and not String(c[1]) in LAUNCH_CUES:
				carried.append([0.0] + (c as Array).slice(1))
		beats.pop_front()
	var b: Dictionary = beats[0]
	var own: Array = b.get("cues", []).filter(func(c): return not (c is Array and c.size() > 1 and String(c[1]) in LAUNCH_CUES.slice(3)))
	b["cues"] = [[0.0, "park", false]] + carried + own
	if lz.has("min_t"):
		var u: Dictionary = b.get("until", {})
		u["min_t"] = float(lz["min_t"])
		b["until"] = u
	if lz.get("at") is Array:
		var pts: Dictionary = st.get("points", {})
		pts["start"] = [float(lz["at"][0]), float(lz["at"][1])]
		pts["start_heading"] = [float(lz["face"][0]), float(lz["face"][1])]
		st["points"] = pts
		st["start"] = "start"
		st["start_heading"] = "start_heading"
		b["start"] = "start"
		b["start_heading"] = "start_heading"
		if b.get("lead") is Dictionary and String(b.get("stage", "")) == "start":
			(b["lead"] as Dictionary).erase("via")  # (its way round from the old start)
	for k in ["carrier_start", "air_start", "sortie_park"]:
		st.erase(k)
	m["embark"] = false  # (you're in the machine already)
	m.erase("pad_service")
	if bool(lz.get("placed", false)):
		st["start_placed"] = true  # (Story.start_of: each TSF clear of the buildings)
		if bool(st.get("open_map", false)):
			b["key"] = ""  # (the objective's second line named the map's own start)
		Place.clear_trees(m, lz["at"], 125.0)
		m["params"] = (m.get("params", []) as Array).filter(func(q): return not (q is Array and str(q[0]) == "BASE"))  # (the briefing's: it isn't from there now)
	if drop:
		m["orbital_drop"] = true  # (Story.setup: scripts/op_orbital.gd)


## PvP's kill goal (0: none, the mission's own end).
static func kill_goal(ch: Dictionary) -> int:
	var v = ch.get("kill_goal", 0)
	return clampi(int(v), 0, KILL_GOAL_MAX) if (v is float or v is int) else 0


## "TEAMS PVP, FIRST TO 10 KILLS", "FREE FOR ALL PVP" ("" CO-OP).
static func pvp_text(ch: Dictionary) -> String:
	if pvp(ch) == "":
		return ""
	var g := kill_goal(ch)
	return ("TEAMS PVP" if pvp(ch) == "teams" else "FREE FOR ALL PVP") + (", FIRST TO %d KILLS" % g if g > 0 else "")


## The Heavy Laser-class: on unless "heavy_lasers" is false, or (a file without it, from before the split) "lasers" is.
static func heavy_on(ch: Dictionary) -> bool:
	return bool(ch.get("heavy_lasers", ch.get("lasers", true)))


## The waves' class shares the file sets ({"tank": 0.2, "grappler": 0.3}: Place.remix's), from WAVE_SHARES.
static func wave_shares(ch: Dictionary) -> Dictionary:
	var out := {}
	for k in WAVE_SHARES:
		if ch.has(k) and (ch[k] is float or ch[k] is int):
			out[String(k).substr(5)] = float(ch[k])
	return out


## No Laser-class (list item 47: apart from the Heavy Laser-class, _no_heavy; both was "lasers": false before the split).
## The Heavy Laser-class's own words ("heavy laser-class", "heavy laser signature") don't count as the Laser-class's.
static func _no_laser_class(m: Dictionary) -> void:
	_drop_brief_naming(m, ["laser-class", "laser signature"], ["heavy laser"])
	for f in m.get("formations", []):
		if f is Dictionary and f.has("lasers"):
			f["lasers"] = 0
			f.erase("laser_spread")
	(m["story"] as Dictionary).erase("ceiling_fall")
	for b in _beats(m):
		for c in b.get("cues", []):
			if c is Array and c.size() > 4 and String(c[1]) == "fort_go":
				c[4] = false  # (a Fort-class that carries Laser-class: carries none)
	_drop_lines_naming(m, ["laser-class", "ceiling is coming down"], ["heavy laser"])


## No Heavy Laser-class: the mission's own (THE SEAWALL's held one), the cues that raise or fire them, the lines and the
## briefing's words for them. Placed ones (EDIT MAP's) come after this and stay.
static func _no_heavy(m: Dictionary) -> void:
	_drop_brief_naming(m, ["heavy laser"])
	m["heavy_lasers"] = []
	m.erase("hl_spot_charge")
	_strip(m, func(c: Array) -> bool: return c.size() > 1 and String(c[1]) in LASER_CUES)
	_drop_lines_naming(m, ["heavy laser"])


static func _no_forts(m: Dictionary) -> void:
	_drop_brief_naming(m, ["fort-class"])
	m["forts"] = []
	_strip(m, func(c: Array) -> bool: return c.size() > 1 and String(c[1]) in FORT_CUES)
	for b in _beats(m):
		(b.get("until", {}) as Dictionary).erase("fort_down")
	_drop_lines_naming(m, ["fort-class"])


## No scripted breach: the cues that force one, the wall breakable only as the story says (never), and the beats a breach
## leads to (the type's "breach"."beats", else every beat a "breach_to" names) skipped: whatever pointed at one goes on to
## the first beat after them.
static func _no_breach(m: Dictionary, hk: Dictionary) -> void:
	_strip(m, func(c: Array) -> bool:
		if c.size() < 2:
			return false
		if String(c[1]) in BREACH_CUES:
			return true
		return String(c[1]) == "wall_breakable" and c.size() > 2 and bool(c[2]))
	var skip := {}
	for id in (hk.get("breach", {}) as Dictionary).get("beats", []):
		skip[String(id)] = true
	for b in _beats(m):
		var u: Dictionary = b.get("until", {}) if b.get("until") is Dictionary else {}
		if u.has("breach_to"):
			skip[String(u["breach_to"])] = true
		for k in ["breach_to", "wall_lost", "wall_lost_after"]:
			u.erase(k)
	for b in _beats(m):
		var nx := String(b.get("next", ""))
		var guard := 0
		while skip.has(nx) and guard < 16:
			nx = String(_beat(m, nx).get("next", ""))
			guard += 1
		if b.has("next"):
			b["next"] = nx
	_drop_lines_naming(m, ["breached", "they're through", "wall is lost", "wall has fallen"])
	var bk: Dictionary = hk.get("breach", {})
	_drop_brief_naming(m, bk.get("drop_brief", []))
	_rename_steps(m, bk.get("steps", {}))


## The briefing's step chips renamed in place ({old: new}): their order is what the steps' "chip" indexes.
static func _rename_steps(m: Dictionary, names: Dictionary) -> void:
	var steps: Array = m.get("steps", [])
	for i in steps.size():
		if names.has(String(steps[i])):
			steps[i] = String(names[String(steps[i])])


## HOLD OUT: the fight beats share hold_s between them (the type's "hold"."beats", else every beat with a director pace and
## "pilot": "fight" in the chain from the first), their countdown on the HUD all the way, then the type's held ending (its
## "hold"."end" beat, its lines) and on to "then" (default: the next beat as the chain had it).
## open_end (NO END): no clock; the first beats keep their stock time, the last never ends (an empty "until": story.gd's
## _next never moves on), and the game's own ends stand: the pilots' deaths, the flight's withdrawal (rtb_abort).
## all_out ("evac_all"): the last beat goes on past the hold's time till the town is empty (Evac "evac_out"), then the end.
static func _hold(m: Dictionary, hk: Dictionary, hold_s: float, open_end := false, all_out := false) -> void:
	var h: Dictionary = hk.get("hold", {})
	var chain := []
	for id in h.get("beats", []):
		if not _beat(m, String(id)).is_empty():
			chain.append(_beat(m, String(id)))
	if chain.is_empty():
		var first := {}
		for b in _beats(m):
			if b.has("director") and String(b.get("pilot", "")) == "fight" and String(b.get("stage", "")) not in ["start", "rtb"]:
				first = b
				break
		var b := first
		var guard := 0
		while not b.is_empty() and b.has("director") and String(b.get("pilot", "")) == "fight" and guard < 16:
			chain.append(b)
			b = _beat(m, String(b.get("next", "")))
			guard += 1
	if chain.is_empty():
		return
	var split: Array = h.get("split", [])
	var total_w := 0.0
	var ws := []
	for i in chain.size():
		var w := float(split[i]) if i < split.size() else float((chain[i].get("until", {}) as Dictionary).get("t", 60.0))
		ws.append(maxf(w, 0.01))
		total_w += maxf(w, 0.01)
	var left := hold_s
	for i in chain.size():
		var b: Dictionary = chain[i]
		var t := snappedf(hold_s * float(ws[i]) / total_w, 0.1) if i < chain.size() - 1 else left
		if open_end:
			t = float((b.get("until", {}) as Dictionary).get("t", 300.0)) if i < chain.size() - 1 else INF
			b["until"] = {"t": t} if i < chain.size() - 1 else {}
			b.erase("timer")
		else:
			left -= t
			b["until"] = {"t": t}
			b["timer"] = left + t  # (the whole hold's countdown, carried on from beat to beat)
			if all_out and i == chain.size() - 1:
				b["until"] = {"min_t": t, "evac_out": true}  # (the time held, then on till Shiomi's empty: Evac._all_out)
				SortieGen._insert_cue(b, [t, "objective", "HOLD UNTIL THE TOWN IS EMPTY", "THE LAST BUSES ARE LOADING"])
		var keep := []
		for c in b.get("cues", []):
			if c is Array and c.size() > 1 and String(c[1]) in h.get("drop_cues", []):
				continue
			if c is Array and c.size() > 0 and (c[0] is float or c[0] is int) and float(c[0]) > t:
				continue  # (a cue past the beat's new end never comes)
			keep.append(c)
		b["cues"] = keep
	var mins := roundi(hold_s / 60.0)
	var fact: Dictionary = h.get("no_end_fact", {"en": "HOLD AS LONG AS YOU CAN", "ja": "可能な限り持ちこたえろ"}) if open_end \
		else h.get("fact", {"en": "HOLD FOR {min} MINUTES", "ja": "{min}分間、持ちこたえろ"})
	(m.get("sortie_facts", []) as Array).append({"en": String(fact.get("en", "")).replace("{min}", str(mins)),
		"ja": String(fact.get("ja", "")).replace("{min}", str(mins)), "when": "brief"})
	_rename_steps(m, h.get("no_end_steps" if open_end else "steps", {}))
	var first_b: Dictionary = chain[0]
	for c in h.get("start_cues", []):
		SortieGen._insert_cue(first_b, (c as Array).duplicate(true))
	for id in h.get("then_drop_lines", []):
		_strip(m, func(c: Array) -> bool: return c.size() > 2 and String(c[1]) in SAY_CUES and String(c[2]) == String(id))
	if open_end:
		return  # (the evacuation keeps its stock time; no held ending: nothing after the last beat is reached)
	if h.get("evac_paced") and m.get("evac") is Dictionary:
		# (the town's evacuation, ordered as the hold starts, timed to be done as it ends: the last bus out with a minute
		# or so to spare, so holding the whole time is what gets them all away)
		var lead := float(h.get("evac_lead_s", 30.0))
		m["evac"]["duration"] = maxf(90.0, hold_s - lead - float(h.get("evac_spare_s", 75.0)))
	var then := _resolve(m, String(h.get("then", chain[-1].get("next", ""))))
	var end_spec = h.get("end")
	var last: Dictionary = chain[-1]
	if end_spec is Dictionary:
		var e: Dictionary = (end_spec as Dictionary).duplicate(true)
		for k in ["lead", "waypoint", "start", "start_heading", "stage", "no_mark"]:
			if not e.has(k) and last.has(k):
				e[k] = last[k]
		e["next"] = then
		_beats(m).insert(_beats(m).find(last) + 1, e)
		last["next"] = String(e["id"])
	else:
		last["next"] = then
