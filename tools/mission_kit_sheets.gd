extends SceneTree
## Writes MISSION_KIT's per-mission sheets for GAME OPERATIONS (tools/mission_kit/operations/<base>.json): at seed 1 and each
## mission's default map and grade, the mission's own units a "place" can move or remove, its director's paces (and, in
## "pace_during", the objectives each runs during: OpDirector.during), beats, story groups and the voiced line ids an event can
## play, where the flight starts, which side the BETA come from and where the line is ("front"), the beat the fight starts at,
## and the changes the mission offers, with each one's range. And operation.schema.json: the
## file's whole format as JSON Schema, from the game's own tables (placements.gd, op_director.gd, variant.gd), so it can't
## say what the game doesn't. Run headless after changing a sortie type, or what an operation can hold:
##   godot --headless --path . --script res://tools/mission_kit_sheets.gd -- --no-mods
var done := false  # (the game's classes only by load(), when it runs: named here, they'd compile before the autoloads they use)


func _process(_dt: float) -> bool:
	if done:
		return true
	done = true
	var V = load("res://scripts/custom_missions/variant.gd")
	var P = load("res://scripts/custom_missions/placements.gd")
	var OD = load("res://scripts/custom_missions/op_director.gd")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://tools/mission_kit/operations"))
	for b in V.bases():
		for z in b["zones"]:
			var doc := {"base": b["id"], "zone": z["zone"], "grade": b["grade"], "seed": 1, "changes": {}}
			var m: Dictionary = V.stock(doc)
			if m.is_empty():
				continue
			var st: Dictionary = m.get("story", {})
			var pooled := {}
			for e in (st.get("director", {}) as Dictionary).get("pool", []):
				pooled[String(e.get("group", ""))] = true
			var lines := {}
			for bt in st.get("beats", []):
				for c in bt.get("cues", []):
					if c is Array and c.size() > 2 and String(c[1]) in ["say", "urgent"]:
						lines[String(c[2])] = true
			var sheet := {"_doc": "GAME OPERATIONS sheet for %s on %s, at seed 1 and grade %s (see OPERATIONS.md). Ids are for \"seed\": 1." % [b["name"], z["name"], b["grade"]],
				"base": b["id"], "zone": z["zone"], "seed": 1, "grade": b["grade"],
				"front": _front(st),
				"paces": P.paces(m), "pace_during": _during(OD, m), "beats": (st.get("beats", []) as Array).map(func(x): return String(x.get("id", ""))),
				"fight_beat": _fight_beat(st),
				"groups": (st.get("groups", {}) as Dictionary).keys().filter(func(g): return not pooled.has(String(g))),
				"voiced_lines": lines.keys(), "flight_start": P.flight_start(m), "changes": _changes(V, b, String(z["zone"])), "units": P.placeables(m), "places": _places(String(z["zone"]), m)}
			if m.get("tunnels") is Dictionary:
				sheet["front"]["beta_come_from"] = "the tunnels all round the flight (tunnel_beta)"
			var walls := _walls(String(z["zone"]))
			if not walls.is_empty():
				sheet["walls"] = walls
			var path := "res://tools/mission_kit/operations/%s%s.json" % [b["id"], "" if (b["zones"] as Array).size() == 1 else "_" + String(z["zone"])]
			var f := FileAccess.open(path, FileAccess.WRITE)
			f.store_string(JSON.stringify(sheet, "\t") + "\n")
			f.close()
			print("SHEET ", path, " units ", (sheet["units"] as Array).size(), " lines ", lines.size())
	var sf := FileAccess.open("res://tools/mission_kit/operation.schema.json", FileAccess.WRITE)
	sf.store_string(JSON.stringify(_schema(V, P, OD), "\t") + "\n")
	sf.close()
	print("SCHEMA res://tools/mission_kit/operation.schema.json")
	quit()
	return true


## Which side is whose, from the wave director's own "dir" and "line" (a fresh agent put respawns "behind the line" by guesswork,
## 2026-12-22): where the BETA come from, the line they come at, the safe side, and the flight's base.
func _front(st: Dictionary) -> Dictionary:
	var d: Dictionary = st.get("director", {})
	var pts: Dictionary = st.get("points", {})
	var out := {}
	if d.get("dir") is Array:
		var v := Vector2(float(d["dir"][0]), float(d["dir"][1]))
		out["beta_come_from"] = _side(v)
		out["safe_side"] = _side(-v)
		out["line"] = [roundi(float(d["line"][0])), roundi(float(d["line"][1]))]
	else:
		out["beta_come_from"] = "nowhere: an open map, with only the BETA you place or send in waves"
	if pts.get("home") is Array:
		out["home"] = [roundi(float(pts["home"][0])), roundi(float(pts["home"][1]))]
	return out


func _side(v: Vector2) -> String:
	if absf(v.x) > absf(v.y):
		return "east" if v.x > 0.0 else "west"
	return "south" if v.y > 0.0 else "north"


## The first beat after the hangar, the launch and the flight out (operation_editor.gd fight_beat).
func _fight_beat(st: Dictionary) -> String:
	for b in st.get("beats", []):
		if not String(b.get("id", "")).begins_with("start_"):
			return String(b.get("id", ""))
	return ""


## The changes this mission takes, each with its values: what "changes" may hold besides "place", "events" and "director".
func _changes(V, b: Dictionary, zone: String) -> Dictionary:
	var caps: Dictionary = b["caps"]
	var out := {}
	for k in ["breach", "lasers", "heavy_lasers", "forts", "endless", "no_end", "evac_all"]:
		var cap := String({"no_end": "hold", "heavy_lasers": "heavy", "evac_all": "evac"}.get(k, k))
		if bool(caps.get(cap, false)):
			out[k] = [true, false]
	if bool(caps.get("hold", false)):
		out["hold_s"] = {"min": caps.get("hold_min"), "max": caps.get("hold_max"), "usual": caps.get("hold_s")}
	if bool(caps.get("endless", false)):
		for k in V.WAVE_RANGE:
			out[k] = {"min": V.WAVE_RANGE[k][0], "max": V.WAVE_RANGE[k][1]}
	out["weather"] = load("res://scripts/weather.gd").PRESETS.keys()
	out["time_of_day"] = load("res://scripts/weather.gd").TIMES
	out["squad_style"] = V.SQUAD_STYLES
	if bool(caps.get("tunnels", false)):
		out["tunnel_start"] = V.TUNNEL_STARTS.keys()
		out["tunnel_beta"] = {"min": 0, "max": V.TUNNEL_BETA_MAX, "usual": 1}
		out["tunnel_win"] = V.TUNNEL_WINS
	out["respawns"] = {"min": 1, "max": V.RESPAWNS_MAX, "unlimited": V.RESPAWNS_UNLIMITED}
	out["wing_speed"] = {"min": V.WING_SPEED[0], "max": V.WING_SPEED[1]}
	out["scale_players"] = {"min": V.PlayerScale.PLAYERS[0], "max": V.PlayerScale.PLAYERS[1]}
	out["active_cap"] = {"min": load("res://scripts/swarm.gd").MAX_ACTIVE, "max": load("res://scripts/swarm.gd").CAP_MOST}
	out["takeover"] = [true, false]
	out["pvp"] = V.PVP_MODES
	out["kill_goal"] = {"min": 1, "max": V.KILL_GOAL_MAX}
	if not V.landing(String(b["id"]), zone).is_empty():
		out["insertion"] = V.INSERTIONS
	if bool(caps.get("tunnels", false)):  # (no open ground: variant.gd refuses these there)
		out.erase("active_cap")
		out.erase("takeover")
	return out


const WHAT := {"ally": "Allied vehicles", "herd": "A BETA herd", "defence": "A defence work", "spawn": "Where BETA waves form up", "laser": "A Laser-class group",
	"heavy": "One Heavy Laser-class", "fort": "Fort-class, 140 m apart", "fcp": "A forward command post: refits a TSF standing in its bay, and with respawns a lost pilot's fresh TSF comes out there. BETA attack it and can destroy it", "flight": "A friendly AI TSF flight",
	"farp": "A FARP: refits a TSF standing in its bay as an fcp does, but no lost pilot comes out there. BETA attack its ammunition dump and can destroy it",
	"supply": "A supply container or fuel tank on the ground from the start. With refill_s it is full again that long after it is first used, as often as you like; without, it is used once",
	"respawn": "Where a lost pilot's fresh TSF comes out (needs respawns or pvp)", "pod_drop": "Where AI pilots set down ejected pilots' pods",
	"enemy_tsf": "A group of enemy TSFs, INTERCEPT's own. They fight your flight, TSF flights of yours and BETA that come at them, not tanks or trucks",
	"generator": "A hole that keeps a herd round it: as they are killed, more come up out of it one at a time, at \"rate\". All Tank-class unless you give shares",
	"big": "A big BETA: a prototype for modders to build on, not a finished enemy",
	"start": "Where the flight starts, in place of the mission's own start; with \"insertion\": \"orbital\" the drop lands here. One at most"}
const NEED := {"ally": ["type", "at"], "herd": ["at", "count"], "defence": ["prefab", "at"], "laser": ["at", "count"], "big": ["beta", "at"], "generator": ["at", "count", "rate"]}


func _num(r: Array, what := "", whole := false) -> Dictionary:
	var d := {"type": "integer" if whole else "number", "minimum": r[0], "maximum": r[1]}
	if what != "":
		d["description"] = what
	return d


func _schema(V, P, OD) -> Dictionary:
	var at := {"type": "array", "prefixItems": [_num([-P.MAP_HALF, P.MAP_HALF], "x, metres, east"), _num([-P.MAP_HALF, P.MAP_HALF], "z, metres, south (north is negative)")], "minItems": 2, "maxItems": 2}
	var yes := {"type": "boolean"}
	var text := {"type": "string"}
	var place := {"$ref": "#/$defs/at"}
	var share := _num([0, P.CLASS_MAX], "share of the whole")
	var TF = load("res://scripts/custom_missions/tsf_fit.gd")
	var fit := {}
	for k in TF.FIT_KEYS:
		fit[k] = {}
	var field := {"at": place, "from": {"$ref": "#/$defs/at", "description": "it comes on here and moves to \"at\""}, "type": {"enum": P.ALLY_TYPES}, "prefab": {"enum": P.DEFENCES},
		"face": {"type": "number", "description": "degrees, 0 north, 90 east"}, "facing": {"type": "number", "description": "degrees, 0 north, 90 east"},
		"reserve": {"type": "boolean", "description": "not there until an event brings it on (ally_spawn, release, raise or tsf_spawn)"}, "mix": {"enum": P.HERDS.keys()},
		"spread": _num(P.SPREAD, "its footprint, 1 is the usual"), "tank": _num([0, 1], "Tank-class share, 0 for none"), "grappler": share, "warrior": share, "destroyer": share,
		"classes": {"type": "object", "additionalProperties": _num([0, 1]), "description": "a mod's own BETA classes: each one's id and its share of the herd's BETA of the class it's based on. The mod must be on"},
		"lasers": _num([0, P.LASER_COUNT[1]], "Laser-class with it, on top of count", true), "pace": {"type": "string", "description": "one of your wave sets, or one of the sheet's paces; left out: every wave"},
		"route": {"type": "array", "items": place, "minItems": 1, "maxItems": P.MAX_ROUTE, "description": "the points it goes through in order after \"at\""}, "asleep": yes,
		"awake": {"type": "boolean", "default": false, "description": "true: it hunts from the start, or as soon as it arrives. Left out or false: asleep until a pilot is within %d m, one that arrives on an event too" % roundi(P.FORT_WAKE_R)},
		"speed": _num([P.ALLY_SPEED[0], P.FLIGHT_SPEED[1]], "m/s. A ground unit: the fastest it drives, 2 to 34, on roads and off, never over its own top speed; not a howitzer or an A-10. A TSF flight on a patrol or an attack: 60 to 200, 110 if left out"),
		"waits": {"type": "boolean", "description": "a convoy: parked at \"at\" until an event's [\"ally_order\", \"op_<id>\", \"drive\"]"},
		"class": {"enum": P.TSF_CLASSES, "description": "how good they are, PILOT if left out"}, "runs": {"type": "boolean", "description": "true (the default): half of them or their leader down, the rest run for it"},
		"rate": _num(P.GEN_RATE, "BETA a minute that come up while there are fewer than \"count\" round it"), "total": _num(P.GEN_TOTAL, "how many come up in all after the first herd; left out: no end", true),
		"off": {"type": "boolean", "description": "true: nothing there until an event's [\"waves\", \"op_<id>\", \"on\"]"}, "hole": {"type": "boolean", "default": true, "description": "false: no hole is drawn, for a place with an opening of its own"},
		"repeat_s": _num(P.REPEAT_S, "seconds until it comes again"),
		"min_players": _num(V.PlayerScale.MIN_PLAYERS, "it's only there when at least this many players launched; left out: always", true),
		"height": _num(load("res://scripts/beta_drop.gd").HEIGHT, "it falls onto \"at\" from this many metres above the ground; left out: it comes on the ground"),
		"target": {"type": "string", "description": "the id of a herd of yours"},
		"beta": {"type": "string", "description": "which one: tunneler, spitter, artillery, fort_laser, aberrant_alpha, aberrant_brute, reaver, or the id of one a mod adds. The mod must be on"},
		"service": {"enum": P.FARP_SERVICE, "description": "full (the default): refuel, repair, rearm and change loadout. none: it only stands there"},
		"load": {"enum": P.SUPPLY_LOADS, "description": "rifles (the default) or melee: that gear, 4 magazines, pylon rounds and three quarters of a tank. fuel: a fuel tank, two and a half fills"},
		"refill_s": _num(load("res://scripts/resupply.gd").REFILL_S, "seconds after it is first used until it is full again; left out: used once"),
		"armour": _num(TF.ARMOUR, "how much they take: 2 is half the damage from every hit, 1 as usual"),
		"essential": {"type": "boolean", "description": "true: they can be hurt and knocked down, never lost"},
		"loadout": {"description": "a loadout's name, or the weapon fields of a hangar fit; left out: the usual", "anyOf": [{"type": "string", "minLength": 1, "maxLength": 60},
			{"type": "object", "additionalProperties": false, "properties": fit}]},
		"callsign": {"type": "string", "minLength": 1, "maxLength": 12, "description": "the flight's name; left out: one of the game's"},
		"ramp": {"type": "object", "properties": {"add": _num(P.RAMP_ADD), "every": _num(P.RAMP_EVERY, "seconds"), "max": _num([1, P.HERD_COUNT[1]])}, "required": ["add", "every", "max"], "additionalProperties": false}}
	var counts := {"ally": P.ALLY_COUNT, "herd": P.HERD_COUNT, "laser": P.LASER_COUNT, "fort": P.FORT_COUNT, "flight": P.FLIGHT_COUNT, "enemy_tsf": [1, P.MAX_TSF], "generator": P.GEN_COUNT}
	var orders := {"ally": P.ALLY_ORDERS, "herd": P.HERD_ORDERS, "flight": P.FLIGHT_ORDERS, "enemy_tsf": P.TSF_ORDERS}
	var defs := {"at": at}
	var kinds := []
	for k in P.KINDS:
		var props := {}
		for f in P.fields_of(k):
			props[f] = {"const": k} if f == "kind" else (_num(counts[k], "", true) if f == "count" else ({"enum": orders[k]} if f == "orders" else field[f]))
		if k == "flight":
			props["class"] = {"enum": P.TSF_CLASSES, "description": "how good they are; left out: a VETERAN, two PILOTs and a ROOKIE"}
		defs[k] = {"type": "object", "description": WHAT[k], "properties": props, "required": ["kind"] + NEED.get(k, ["at"]), "additionalProperties": false}
		kinds.append({"$ref": "#/$defs/" + String(k)})
	var set_props := {"classes": field["classes"], "label": {"type": "string", "maxLength": OD.LABEL_MAX}, "start": yes.duplicate(), "mix": field["mix"], "tank": field["tank"], "grappler": share, "warrior": share, "destroyer": share,
		"toward": {"anyOf": [{"enum": ["flight", "line", "hold"]}, place]}}
	set_props["min_players"] = field["min_players"]
	for f in OD.RANGE:
		set_props[f] = _num(OD.RANGE[f])
	for f in OD.DEFAULT:
		(set_props[f] as Dictionary)["default"] = OD.DEFAULT[f]
	defs["wave_set"] = {"type": "object", "properties": set_props, "additionalProperties": false}
	var acts := []
	for a in P.DO:
		acts.append({"type": "array", "prefixItems": [{"const": a}], "minItems": 1 + int(P.DO[a])})
		if a == "objective":
			acts[-1]["description"] = "its words, then [x, z] and a ring in metres to move the marker and the AI flight lead there too"
		elif String(a).begins_with("obj_"):
			acts[-1]["description"] = "the id of one of \"objectives\""
		elif a == "teleport":
			acts[-1]["description"] = "op_<id> of a herd or Laser-class group of yours, [x, z], then the height it falls from (%d to %d m; left out: on the ground)" % load("res://scripts/beta_drop.gd").HEIGHT
	defs["event"] = {"type": "object", "required": ["id", "do"], "additionalProperties": false, "properties": {
		"id": text, "after": {"type": "array", "items": text, "description": "ids of events listed earlier: it waits for all of them"},
		"every": {"type": "number", "minimum": 5, "description": "fire again this many seconds later"}, "times": {"type": "integer", "minimum": 1},
		"show": {"type": "string", "minLength": 1, "maxLength": P.SHOW_MAX, "description": "words for the HUD: with them, the time left or the count this event waits for, until it fires"},
		"chance": {"type": "integer", "minimum": 1, "maximum": 99, "description": "how likely it is to happen, in 100, when its moment comes. Not with one_of"},
		"one_of": {"type": "string", "minLength": 1, "maxLength": P.SHOW_MAX, "description": "a group's name: only one of the events that name it happens, picked anew each flight"},
		"when": {"type": "object", "additionalProperties": false, "description": "every one of these must hold", "properties": {
			"t": {"type": "number", "minimum": 0, "description": "seconds since the mission started, the \"reached\" beat, or the last of \"after\""},
			"beat": text, "reached": text, "kills": {"type": "integer", "minimum": 0}, "saved": {"type": "integer", "minimum": 0}, "civ_dead": {"type": "integer", "minimum": 0},
			"superior": {"const": "dead"}, "objectives": {"const": "done"}, "key": {"type": "integer", "minimum": 1, "maximum": P.KEYS, "description": "a pilot presses this MISSION KEY while the rest of \"when\" holds"}, "gates": {"type": "integer", "minimum": 0}, "depth": {"type": "number", "minimum": 0, "description": "metres below the rim"},
			"enter": {"type": "object", "required": ["at"], "additionalProperties": false, "properties": {"who": {"type": "string", "pattern": "^(player|flight|beta|ally:.+|tsf:op_.+)$"}, "at": place, "r": {"type": "number", "exclusiveMinimum": 0}}},
			"loss": {"type": "object", "required": ["of"], "additionalProperties": false, "properties": {"of": {"type": "string", "pattern": "^(flight|ally:.+|group:.+|post:op_.+|fort:op_.+|heavy:op_.+|tsf|tsf:op_.+)$"}, "pct": _num([0, 100])}},
			"arrive": {"type": "object", "required": ["of"], "additionalProperties": false, "description": "this much of a convoy is at the end of its route, or of a group of enemy TSFs got away",
				"properties": {"of": {"type": "string", "pattern": "^(ally:op_.+|tsf|tsf:op_.+)$"}, "pct": _num([1, 100])}}}},
		"do": {"type": "array", "minItems": 1, "items": {"anyOf": acts}, "description": "actions in order, each a list: its name, then what it needs (OPERATIONS.md, Events)"}}}
	var hold := [1e9, 0.0]
	for b in V.bases():
		if bool(b["caps"].get("hold", false)):
			hold = [minf(hold[0], float(b["caps"]["hold_min"])), maxf(hold[1], float(b["caps"]["hold_max"]))]
	var ch := {"hold_s": _num(hold, "seconds; the mission's own range is in its sheet"), "weather": {"enum": load("res://scripts/weather.gd").PRESETS.keys()}, "time_of_day": {"enum": load("res://scripts/weather.gd").TIMES}, "squad_style": {"enum": V.SQUAD_STYLES},
		"respawns": _num([V.RESPAWNS_UNLIMITED, V.RESPAWNS_MAX], "-1: unlimited", true), "pvp": {"enum": V.PVP_MODES}, "kill_goal": _num([0, V.KILL_GOAL_MAX], "", true),
		"insertion": {"enum": V.INSERTIONS}, "active_cap": _num([load("res://scripts/swarm.gd").MAX_ACTIVE, load("res://scripts/swarm.gd").CAP_MOST], "", true),
		"director": {"type": "object", "additionalProperties": false, "properties": {"mission_waves": yes, "sets": {"type": "object", "maxProperties": OD.MAX_SETS,
			"propertyNames": {"pattern": "^[a-z0-9_]{1,%d}$" % OD.NAME_MAX, "not": {"enum": OD.RESERVED}}, "additionalProperties": {"$ref": "#/$defs/wave_set"}}}},
		"place": {"type": "object", "additionalProperties": false, "properties": {
			"add": {"type": "object", "maxProperties": P.MAX_ADDS, "propertyNames": {"pattern": "^[^:]+$"}, "additionalProperties": {"oneOf": kinds}},
			"update": {"type": "object", "additionalProperties": {"type": "object"}, "description": "the mission's own units by their sheet ids: only the fields that change"},
			"remove": {"type": "array", "items": text, "description": "the mission's own units' sheet ids"}}},
		"events": {"type": "array", "maxItems": P.MAX_EVENTS, "items": {"$ref": "#/$defs/event"}}}
	ch["wing_speed"] = _num(V.WING_SPEED, "m/s: the fastest the player's AI wingmen cruise; no limit with BETA near, in HAF or going home; left out: none")
	ch["scale_players"] = _num(V.PlayerScale.PLAYERS, "how many players it's built for: fewer get smaller herds and waves, more get bigger ones; left out: it's the same for everyone", true)
	ch["tunnel_start"] = {"enum": V.TUNNEL_STARTS.keys()}
	ch["tunnel_beta"] = _num([0, V.TUNNEL_BETA_MAX], "BLACK MARROW: 0 none, 1 the mission's own")
	ch["tunnel_win"] = {"enum": V.TUNNEL_WINS}
	var OR = V.OwnRadio
	var sound := {"type": "string", "pattern": "^[0-9a-f]{32}$"}
	ch["radio"] = {"type": "object", "additionalProperties": false, "properties": {
		"speakers": {"type": "object", "maxProperties": OR.MAX_SPEAKERS, "additionalProperties": {"type": "object", "required": ["name", "role"], "additionalProperties": false, "properties": {
			"name": {"type": "string", "minLength": 1, "maxLength": OR.NAME_MAX}, "role": {"enum": OR.ROLES.keys()}, "face": {"enum": [""] + OR.FACES.keys()}}}},
		"cp": {"type": "string", "description": "the speaker who is this mission's CP (left out: the game's)"},
		"cp_lines": {"type": "object", "additionalProperties": sound, "description": "a CP line's id -> one of the mission's sounds"}}}
	var OB = V.Objectives
	ch["objectives"] = {"type": "object", "required": ["list"], "additionalProperties": false, "description": "several objectives at once (OPERATIONS.md, Several objectives)", "properties": {
		"list": {"type": "array", "minItems": 1, "maxItems": OB.MAX, "items": {"type": "object", "required": ["id", "words"], "additionalProperties": false, "properties": {
			"id": {"type": "string", "pattern": "^[A-Za-z_][A-Za-z0-9_]{0,31}$"}, "words": {"type": "string", "minLength": 1, "maxLength": OB.WORDS, "description": "what to do, shown in capitals"},
			"at": {"description": "its marker; left out: none", "anyOf": [place, {"type": "string", "description": "ally:op_<id>, post:op_<id>, fort:op_<id>, heavy:op_<id> or one of the sheet's places"}]},
			"ring": _num(P.MARK_R, "the marker's ring in metres, %d if left out" % int(OB.RING)), "optional": {"type": "boolean", "description": "true: never needed to win"},
			"start": {"type": "boolean", "default": true, "description": "false: an event's [\"obj_add\", id] adds it"}}}},
		"win": {"enum": OB.WIN, "description": "all (the default): won when every one that counts is done. events: only by a [\"win\"]"},
		"fail": {"enum": OB.FAIL, "description": "lose (the default): lost when one that counts fails. go_on: the rest still count"}}}
	for k in V.CHANGE_KEYS:
		if V.WAVE_RANGE.has(k):
			ch[k] = _num(V.WAVE_RANGE[k])
		elif not ch.has(k):
			ch[k] = yes
	return {"$schema": "https://json-schema.org/draft/2020-12/schema", "title": "NDIV game operation (custom mission)",
		"description": "The shape of the file. What a mission offers and the ids it has are in operations/<base>.json; check-operation.cmd checks both.",
		"type": "object", "required": ["format", "title", "base", "zone"], "additionalProperties": false, "patternProperties": {"^_": {}},
		"properties": {"format": {"const": V.FORMAT}, "title": {"type": "string", "minLength": 1, "maxLength": 60},
			"author": {"type": "string", "maxLength": V.AUTHOR_MAX, "description": "the maker's name, shown with the mission"},
			"briefing": {"type": "string", "maxLength": V.BRIEF_MAX, "description": "the maker's own briefing, %d lines at most (\\n between them)" % V.BRIEF_LINES}, "base": {"enum": V.bases().map(func(b): return b["id"])},
			"zone": text, "grade": {"enum": ["", "C", "B", "A", "S"]}, "seed": {"anyOf": [{"const": "fresh"}, {"type": "integer"}]},
			"sounds": {"type": "object", "maxProperties": OR.MAX_SOUNDS, "propertyNames": {"pattern": sound["pattern"]}, "additionalProperties": {"type": "object"}, "description": "the maker's own sounds: the MISSION BUILDER writes them, leave them as they are"},
			"changes": {"type": "object", "additionalProperties": false, "properties": ch}}, "$defs": defs}


## Each of the mission's own paces: the objectives of the beats that run it ("default_pace": every beat that names none).
func _during(OD, m: Dictionary) -> Dictionary:
	var out := {}
	var dflt := String(((m.get("story", {}) as Dictionary).get("director", {}) as Dictionary).get("default_pace", ""))
	for pid in OD.mission_paces(m):
		var d: Array = OD.during(m, String(pid))
		if String(pid) == dflt:
			d.append("(and every beat that names no pace)")
		out[String(pid)] = d
	return out


## The map's sea walls: BETA have to break through one or climb it, so where a wave starts matters (a fresh agent put its "tunnel
## exit" between SADO ISLAND's two and none of the wave got through in 7 minutes, 2026-12-22). "line": from end to end;
## "sea": a point on its sea side.
func _walls(zone: String) -> Array:
	var zd = JSON.parse_string(FileAccess.get_file_as_string("res://data/zones/%s.json" % zone))
	if not zd is Dictionary:
		return []
	return (zd.get("features", []) as Array).filter(func(f): return f is Dictionary and String(f.get("type", "")) == "wall").map(func(f):
		return {"name": String(f.get("name", "THE WALL")), "height_m": roundi(float(f.get("top", 0.0))),
			"line": (f["pts"] as Array).map(func(q): return [roundi(float(q[0])), roundi(float(q[1]))]), "sea": [roundi(float(f["sea"][0])), roundi(float(f["sea"][1]))]})


## The map's named places, as the tactical map names them (towns, the base, the zone's waypoints), so an assistant can put
## "if the BETA reach Shiomi" at the right [x, z] (a fresh agent guessed it, 2026-12-20).
func _places(zone: String, m: Dictionary) -> Array:
	var out := []
	var path := "res://data/zones/%s.json" % zone
	var zd = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
	if not zd is Dictionary:
		return out
	var pn: Dictionary = (m.get("story", {}) as Dictionary).get("place_names", {})
	var b = zd.get("base")
	if b is Dictionary:
		out.append({"name": String(b.get("name", "BASE")), "kind": "base", "at": [roundi(float(b["x"])), roundi(float(b["z"]))]})
	for v in zd.get("villages", []):
		if v is Dictionary:
			var nm := String(v.get("name", ""))
			if pn.has(String(v.get("id", ""))):
				nm = String(pn[String(v["id"])][0]) if pn[String(v["id"])] is Array else String(pn[String(v["id"])])
			out.append({"name": nm, "kind": "town", "at": [roundi(float(v["x"])), roundi(float(v["z"]))], "r": roundi(float(v.get("r", 250.0)))})
	for f in zd.get("features", []):
		if f is Dictionary and String(f.get("type", "")) in ["town", "city"] and f.get("c") is Array:  # (cities too: SHIOMI and MANO were on no sheet, 2026-12-22)
			out.append({"name": String(f.get("name", "")), "kind": String(f["type"]), "at": [roundi(float(f["c"][0])), roundi(float(f["c"][1]))], "r": roundi(float(f.get("r", 250.0)))})
	var wps = zd.get("waypoints", {})
	if wps is Dictionary:
		for k in wps:
			var w = wps[k]
			var at = [w[0], w[1]] if w is Array and w.size() >= 2 else ([w.get("x", 0), w.get("z", 0)] if w is Dictionary else null)
			if at != null:
				out.append({"name": String(k), "kind": "waypoint", "at": [roundi(float(at[0])), roundi(float(at[1]))]})
	return out
