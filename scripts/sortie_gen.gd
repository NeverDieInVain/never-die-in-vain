class_name SortieGen
extends RefCounted
## Modular ("pick 'n' mix") sorties (docs/sortie_modules.md). A sortie TYPE (data/sorties/<type>/
## sortie.json) is a sequence of STAGES; each stage has VARIANTS, each a self-contained beat pack
## (data/sorties/<type>/<stage>_<variant>.json) in the story sequencer's own format (scripts/story.gd:
## beats, cues, lead orders, until) plus its formations, allies, briefing steps, params and facts.
## A mission JSON that says "sortie": "<type>" (data/missions/hunt_laser.json) is a TEMPLATE: when it's
## primed, the roll (roll()) picks one variant per stage from a seed (weighted by a difficulty tier,
## never easy) and compile() builds an ordinary story mission from the picked packs, run by
## scripts/story.gd in sortie mode (the base's own wing, co-op, generated pilots) with its extras in
## scripts/story_sortie.gd. Same seed + same picks = the same mission on every machine.
##
## Places are ROLES ("role:front.c", "role:nest.g1", "role:start.this"...), looked up in the zone's
## role table (data/sorties/zones/<zone>.json; a zone's own exported role points win: role_point), so
## a sortie isn't tied to a map. Placeholders in packs: "@next" (the next stage's entry beat),
## "@stage:<id>" (that stage's entry beat), "@prev_exit" (the place the previous stage's variant ends
## at: its "exit"."at"), "group:<name>" (a BETA group: the story's own syntax).
##
## The roll for each template lives in SortieGen.rolls (mission id -> roll): made the first time
## anything loads the template (the board, the prime), kept until that sortie has been flown
## (forget(), main.gd at the end), so cancelling and re-priming never re-rolls. The leader's roll
## travels in the lounge's "prime" message (set_roll on every machine), so everyone compiles the
## same sortie. Nobody is shown it: only what the briefing says (the variants' "brief" facts) and,
## in flight, what happens (Game.sortie_revealed).
##
## Tests: --sortie-roll=<stage:variant,...> forces variants (the rest are rolled), --sortie-seed=<n>
## fixes the seed, beta:<id> in the roll flies the type's "beta_trials" <id> (more BETA: _beta_trial), --sortie-grade=<C|B|A|S> (the board's DIFFICULTY; --sortie-tier=<hard|harder|brutal>
## the old words: the first grade on that tier); --sortie-dump prints the compiled beat chain.
##
## DIFFICULTY (the MISSION BOARD, the Developer 2026-10-10): the sortie's leader picks a grade
## (sortie.json "grades": D / C / B / A / S, each type says which it allows). The grade sets the
## variants' weights per stage, the threat floor (and ceiling), the nest's size and the BETA knobs;
## within it the variants are still a hidden roll. The roll keeps "tier" (hard / harder / brutal:
## older readers) and adds "grade" (the letter): it travels in the prime like the rest.

const DIR := "res://data/sorties/"
const ROLES_DIR := "res://data/sorties/zones/"

static var _cache := {}  # str(roll) -> compiled mission
static var rolls := {}  # mission id -> its roll (until flown)
static var grades := {}  # mission id -> the DIFFICULTY picked on the board (a letter; none: the type's default)


## A mission by id: its JSON, or (a sortie template) the sortie compiled for its roll (rolls).
static func load_mission(id: String) -> Dictionary:
	var path := "res://data/missions/%s.json" % id
	if not FileAccess.file_exists(path):
		return {}
	var m = Mods.read_json(path)
	if not (m is Dictionary):
		return {}
	return preload("res://scripts/big_reserve.gd").with(m if not is_template(m) else compiled(m))


static func is_template(m: Dictionary) -> bool:
	return m.get("sortie") is String


## The template compiled for its roll (rolled now if it has none). Cached: the swarm, the radio and
## main.gd all ask for it at load.
static func compiled(template: Dictionary) -> Dictionary:
	var id := String(template.get("id", ""))
	var r: Dictionary = rolls.get(id, {})
	if r.is_empty():
		var g := _arg_tier()
		var forced := _arg_forced()
		var mp := map_of(id)
		if mp != "" and not forced.has("zone"):
			forced["zone"] = mp  # (the board's MAP: the roll's zone forced, the rest still seeded and weighted)
		var sd := _arg_seed()
		# THE ROLLED GRADE (a type with "grade_roll": LASERJAGD (NEW); scripts/sortie_grade.gd): no board pick, the
		# leader's roll weighs the flight's experience (--sortie-grade= still forces one); the estimate Kuze briefs with it.
		var gi := SortieGrade.roll_for(definition(String(template["sortie"])), String(template.get("name", id)), sd, g)
		if not gi.is_empty():
			g = String(gi["grade"])
		r = roll(template, sd, forced, g if g != "" else grade_of(id))
		if not gi.is_empty():
			r["intel"] = String(gi["intel"])  # (travels in the prime with the rest: every machine briefs the same estimate)
			r["grade_roll"] = {"score": gi["score"], "notes": gi["notes"]}
		r["map"] = mp  # (the pick, "" = RANDOM: the clients' board shows the leader's, read-only)
		if MapImport.is_map(String(r.get("zone", ""))):
			r["own_map"] = MapImport.wire(String(r["zone"]))
		rolls[id] = r
	var fl := Radio.flight_for(template, id)
	var key := str(r) + "|" + fl
	if not _cache.has(key):
		_cache.clear()
		var cm := compile(template, r)
		if r.get("variant") is Dictionary:
			# A GAME OPERATION (the custom missions' variant of this type: scripts/custom_missions/variant.gd): its changes,
			# carried in the roll so every machine compiles the same, applied to the compiled mission.
			cm = load("res://scripts/custom_missions/variant.gd").apply(cm, r["variant"])
		_cache[key] = flightify(cm, fl)
	return _cache[key]


## The sortie under the board's FLIGHT CALLSIGN (Game.flight_callsign, docs/radio_callsigns.md): its
## text is written for Taka Flight, so every "TAKA" / "Taka" word in it (the objective keys' "FOLLOW
## TAKA-1", the briefing's labels and params, its title and flight_name) becomes the flight's name,
## and a briefing line that names the flight plays the flight's own take (<line>_<flight>, if recorded:
## Col. Kuze's "Taka Flight." opener). Once per compile.
static func flightify(m: Dictionary, fl: String) -> Dictionary:
	if fl == "TAKA" or fl == "":
		return m
	var re_up := RegEx.create_from_string("\\bTAKA\\b")
	var re_en := RegEx.create_from_string("\\bTaka\\b")
	var en := Radio.flight_en(fl)
	var swap := func(s: String) -> String:
		return re_en.sub(re_up.sub(s, en.to_upper(), true), en, true)
	var out = _deep(m, swap)
	var have := {}
	var bl = Mods.read_json("res://data/briefing_lines.json") if FileAccess.file_exists("res://data/briefing_lines.json") else {}
	for l in (bl.get("lines", []) if bl is Dictionary else []):
		have[String(l.get("id", ""))] = true
	for st in out.get("briefing", []):
		if st is Dictionary and have.has("%s_%s" % [st.get("line", ""), fl.to_lower()]):
			st["line"] = "%s_%s" % [st["line"], fl.to_lower()]
	return out


static func _deep(v, f: Callable):
	if v is String:
		return f.call(v) if (v as String).contains("TAKA") or (v as String).contains("Taka") else v
	if v is Dictionary:
		var d := {}
		for k in v:
			d[k] = _deep(v[k], f)
		return d
	if v is Array:
		var a := []
		for x in v:
			a.append(_deep(x, f))
		return a
	return v


## The roll a template will fly (rolled now if none): the lounge sends it with the prime.
static func roll_of(id: String) -> Dictionary:
	if not rolls.has(id):
		load_mission(id)
	return rolls.get(id, {})


## The identity of a sortie for its reveals: the mission id and the custom mission the board has picked on it ("": the sortie itself).
static func reveal_key(id: String) -> String:
	return "%s|%s" % [id, MissionBoard.custom_of(id)]


## A roll another machine sent (a prime, a join in progress), before anything here reads it: "" or why not. It names files (its
## type, its map, its picks) and can carry a whole custom mission, which gets the check its maker's own game gave it (Variant.check).
static func roll_issue(id: String, r: Dictionary) -> String:
	if r.is_empty():
		return ""
	for k in ["mission", "type", "zone"]:
		if not r.get(k) is String:
			return "no \"%s\"" % k
	for k in ["grade", "map", "tier"]:
		if r.has(k) and not r[k] is String:
			return "\"%s\" isn't text" % k
	if String(r["mission"]) != id:
		return "it's another mission's"
	var own := MapImport.wire_issue(String(r["zone"]), r.get("own_map"))  # (first: a guest without the map hasn't its mission either)
	if own != "":
		return own
	var t := _json("res://data/missions/%s.json" % id) if Net.safe_mission_id(id) else {}
	if not is_template(t):
		return "%s has no rolls" % id
	var types: Array = [String(t["sortie"])] + (t.get("zone_sortie", {}) as Dictionary).values()
	if not String(r["type"]) in types:
		return "%s isn't flown as that type" % id
	var zone := String(r["zone"])
	if not _name_ok(zone) or _json("res://data/zones/%s.json" % zone).is_empty():
		return "no such map"
	if not r.get("picks") is Dictionary or not r.get("subs", {}) is Dictionary:
		return "its picks can't be read"
	for k in r["picks"]:
		if not k is String or not r["picks"][k] is String or (String(r["picks"][k]) != "" and not _name_ok(String(r["picks"][k]))):
			return "its picks can't be read"
	if not r.has("variant"):
		return ""
	if not r["variant"] is Dictionary:
		return "its custom mission can't be read"
	var Ops := load("res://scripts/custom_missions/variant.gd")
	var ch: Dictionary = (r["variant"] as Dictionary).duplicate()
	if not ch.get("luck", 0) is int or not ch.get("watch", false) is bool or not ch.get("players", 1) is int or int(ch.get("players", 1)) < 1 or int(ch.get("players", 1)) > Net.MAX_PILOTS:
		return "its custom mission can't be read"
	var doc := {"format": Ops.FORMAT, "title": ch.get("title", ""), "author": ch.get("author", ""), "briefing": ch.get("briefing", ""),
		"base": id, "zone": zone, "grade": r.get("grade", ""), "seed": r.get("seed", 0)}
	for k in Ops.ROLL_KEYS:
		ch.erase(k)
	doc["changes"] = ch
	var e := String(Ops.check(doc))
	if e != "":
		# (a "fresh" seed was checked against seed 0's mission by the maker's game, and the roll doesn't say it was one)
		doc["seed"] = "fresh"
		if String(Ops.check(doc)) == "":
			e = ""
	return e


## A plain name: letters, digits, _ and -.
static func _name_ok(s: String) -> bool:
	return s != "" and s.length() <= 64 and s.replace("-", "_").is_valid_ascii_identifier() or s.is_valid_int()


## Another machine's roll (the prime message): this sortie flies that one.
static func set_roll(id: String, r: Dictionary) -> void:
	if r.is_empty() or String(r.get("mission", "")) != id:
		return
	rolls[id] = r
	if String(r.get("grade", "")) != "":
		grades[id] = String(r["grade"])  # (the leader's DIFFICULTY: the board shows it read-only)
	if r.has("map"):
		maps[id] = String(r["map"])  # (the leader's MAP: RANDOM or a zone, read-only)


# --- DIFFICULTY (the board's grades) ---

## The type's grades block (sortie.json "grades"), {} for a type without them.
static func grade_table(type: String) -> Dictionary:
	return definition(type).get("grades", {}) if type != "" else {}


static func _type_of(id: String) -> String:
	var t := _json("res://data/missions/%s.json" % id)
	return String(t["sortie"]) if t.get("sortie") is String else ""


## The grade this template will be rolled at: the board's pick, else the type's default ("" if none).
static func grade_of(id: String) -> String:
	var gt := grade_table(_type_of(id))
	if gt.is_empty():
		return ""
	var g := String(grades.get(id, ""))
	if g != "" and grade_allowed(gt, g):
		return g
	return String(gt.get("default", ""))


## Does this template roll its own grade (sortie.json "grade_roll": LASERJAGD (NEW))? The board then shows no picker.
static func grade_rolled(id: String) -> bool:
	var t := _type_of(id)
	return t != "" and not SortieGrade.table(definition(t)).is_empty()


static func grade_allowed(gt: Dictionary, g: String) -> bool:
	return gt.get(g) is Dictionary and bool(gt[g].get("allowed", true))


## The board picks a grade: a different one forgets the kept roll (the next prime rolls at it).
## Returns false if the type doesn't allow it.
static func choose_grade(id: String, g: String) -> bool:
	var gt := grade_table(_type_of(id))
	if not grade_allowed(gt, g):
		return false
	if rolls.has(id) and String(rolls[id].get("grade", "")) != g:
		rolls.erase(id)
		_cache.clear()
	grades[id] = g
	return true


# --- the MAP (the board's choice beside the DIFFICULTY; the Developer 2026-10-19: "for sorties, need an option
# to choose which map the mission takes place on") ---

## Every map the game has, in the board's order (a zone with data/zones/<id>.json; one not built yet is left out).
const MAP_ZONES := ["kitayama", "coast", "asagiri"]
static var maps := {}  # mission id -> the zone the board picked ("" or none: RANDOM, the template's weighted roll)


## The zones a template flies (its "zones" weights, else its one "zone").
static func template_zones(t: Dictionary) -> Array:
	var z: Dictionary = t.get("zones", {})
	return z.keys() if not z.is_empty() else [String(t.get("zone", "kitayama"))]


## The board's MAP choices for a sortie template: [{zone, name, ok, why}] for every map the game has; a map
## the sortie isn't set up for is greyed out with a short reason.
static func map_options(id: String) -> Array:
	var t := _json("res://data/missions/%s.json" % id)
	if not is_template(t):
		return []
	var flies := template_zones(t)
	var def := definition(String(t["sortie"]))
	var out := []
	var all: Array = MAP_ZONES.duplicate()
	for z in flies:
		if not all.has(z):
			all.append(z)
	for z in all:
		var zf := _json("res://data/zones/%s.json" % z)
		if zf.is_empty():
			continue  # (not in the game yet)
		var ok: bool = flies.has(z)
		var why := "" if ok else "This sortie isn't set up for this map yet"
		var hkey := "cull" if def.has("hunt") and String(def["hunt"].get("mode", "")) == "cull" else "snd"
		if ok and def.has("hunt") and (roles(String(z)).get(hkey, {}) as Dictionary).is_empty():
			ok = false
			why = "No CULLING OPERATION places on this map yet" if hkey == "cull" else "No SEARCH AND DESTROY places on this map yet"
		out.append({"zone": String(z), "name": String(zf.get("name", String(z).to_upper())), "ok": ok, "why": why})
	return out


## The map the board picked for a template ("" = RANDOM), if the sortie still flies it.
static func map_of(id: String) -> String:
	var z := String(maps.get(id, ""))
	if z == "":
		return ""
	for o in map_options(id):
		if String(o["zone"]) == z and bool(o["ok"]):
			return z
	return ""


## The board picks a map ("" = RANDOM): a different one forgets the kept roll. False if it isn't offered.
static func choose_map(id: String, z: String) -> bool:
	if z != "":
		var ok := false
		for o in map_options(id):
			if String(o["zone"]) == z and bool(o["ok"]):
				ok = true
		if not ok:
			return false
	if rolls.has(id) and (String(rolls[id].get("map", "")) != z or (z != "" and String(rolls[id].get("zone", "")) != z)):
		rolls.erase(id)
		_cache.clear()
	maps[id] = z
	return true


## A grade letter or an old tier word -> the grade's spec ({}: none), its letter in "id".
static func _grade_spec(def: Dictionary, tier: String) -> Dictionary:
	var gt: Dictionary = def.get("grades", {})
	if gt.is_empty():
		return {}
	if tier == "" or not gt.has(tier) or tier == "order" or tier == "default":
		var want := tier
		tier = String(gt.get("default", ""))
		if want != "":
			for g in gt.get("order", []):  # (an old word: the first allowed grade on that tier)
				if gt.get(g) is Dictionary and String(gt[g].get("tier", "")) == want and grade_allowed(gt, String(g)):
					tier = String(g)
					break
	if not grade_allowed(gt, tier):
		return {}
	var sp: Dictionary = (gt[tier] as Dictionary).duplicate(true)
	sp["id"] = tier
	return sp


## The sortie has been flown (or abandoned in flight): the next prime rolls a new one.
static func forget(id: String) -> void:
	rolls.erase(id)
	_cache.clear()


static func _arg_seed() -> int:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--sortie-seed="):
			return int(a.substr(14))
	return randi()


static func _arg_forced() -> Dictionary:
	var out := {}
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--sortie-roll="):
			for q in a.substr(14).split(","):
				if q.contains(":"):
					out[q.get_slice(":", 0)] = q.get_slice(":", 1)
	return out


static func _arg_tier() -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--sortie-tier="):
			return a.substr(14)
		if a.begins_with("--sortie-grade="):
			return a.substr(15).to_upper()
	return ""


## (perf 2026-12-01, the Developer: "quite a lengthy hitch selecting mission when priming", 1.1 s: a roll's up to 40 draws
## read and parsed every stage's packs, the type's sortie.json and the zone's tables from disk again each time, ~800 ms for
## CULLING OPERATION: THE LINE) Each file parsed once and kept (parsed again only if the file's changed on disk); every
## caller gets its own deep copy, so one that changes what it got (definition's merge) can't touch the kept one.
static var _jcache := {}  # path -> [modified time, the parsed Dictionary]
static var _jmutex := Mutex.new()  # (warm() fills it on a worker)


static func _json(path: String) -> Dictionary:
	var c = _json_kept(path)
	return (c as Dictionary).duplicate(true) if c != null else {}


static func _json_kept(path: String):
	if not FileAccess.file_exists(path):
		return null
	var mt := FileAccess.get_modified_time(path)
	_jmutex.lock()
	var c = _jcache.get(path)
	_jmutex.unlock()
	if c == null or int(c[0]) != mt:
		var d = Mods.read_json(path)
		c = [mt, d if d is Dictionary else {}]
		_jmutex.lock()
		_jcache[path] = c
		_jmutex.unlock()
	return c[1]


## The board shows a sortie (MissionBoard.view): its type's files (its own and its bases' packs, the zones' role tables,
## the strains) parsed into the cache on a worker, so priming it a moment later rolls on what's already read.
static var _warm_tasks: Array[int] = []  # (warm()'s reads the worker pool still has a record of)


static func warm(type: String) -> void:
	_warm_collect(false)
	Crash.at_quit(_warm_collect.bind(true))
	_warm_tasks.append(WorkerThreadPool.add_task(func() -> void:
		var t := type
		for _i in 5:
			var dir := DIR + t + "/"
			for f in DirAccess.get_files_at(dir):
				if f.ends_with(".json"):
					_json_kept(dir + f)
			var d = _json_kept(dir + "sortie.json")
			if d == null or not (d as Dictionary).get("base") is String:
				break
			t = String(d["base"])
		for f in DirAccess.get_files_at(ROLES_DIR):
			if f.ends_with(".json"):
				_json_kept(ROLES_DIR + f)
		_json_kept(STRAINS_PATH), false, "sortie files " + type))


## Every warm() read is waited for: the finished ones as the next starts, all of them as the game closes. One never waited
## for stays in the worker pool with its lambda, and the engine frees that after the scripts are gone: closing the game
## once a sortie had been on the board crashed, every time (2026-12-13).
static func _warm_collect(all: bool) -> void:
	for id in _warm_tasks.duplicate():
		if all or WorkerThreadPool.is_task_completed(id):
			WorkerThreadPool.wait_for_task_completion(id)
			_warm_tasks.erase(id)


static func definition(type: String, depth := 0) -> Dictionary:
	var d := _json(DIR + type + "/sortie.json")
	if d.get("base") is String and depth < 4:
		# (a type built on another: LASERJAGD (NEW) on LASERJAGD's mission, its nest, its march and briefing: the base's
		# keys it doesn't set itself; its stages, packs and grades are its own. The base resolved first, so a base can have
		# its own: LASERJAGD: HORDE on LASERJAGD (NEW) on LASERJAGD, 2026-11-18)
		var b := definition(String(d["base"]), depth + 1)
		for k in b:
			if not d.has(k):
				d[k] = b[k]
			elif (k == "story" or k == "mission") and d[k] is Dictionary and b[k] is Dictionary:
				# (its own "story" keys go over the base's, key by key: LASERJAGD (NEW)'s follow block without the
				# slave override, the Developer 2026-11-02 #10; "mission" too: LASERJAGD: HORDE's own briefer and params over
				# LASERJAGD's mission, the Developer 2026-12-01)
				var mm: Dictionary = (b[k] as Dictionary).duplicate()
				mm.merge(d[k], true)
				d[k] = mm
	return d


static func pack(type: String, stage: String, variant: String) -> Dictionary:
	var t := type
	for i in 5:  # (a pack the type hasn't got: its base's, and so on down: LASERJAGD: HORDE flies LASERJAGD (NEW)'s stages)
		var path := "%s%s/%s_%s.json" % [DIR, t, stage, variant]
		if FileAccess.file_exists(path):
			return _json(path)
		var sj = _json_kept(DIR + t + "/sortie.json")
		var b = (sj as Dictionary).get("base") if sj != null else null
		if not b is String:
			break
		t = String(b)
	return {}


## pack() for a reader that only looks (the roll's draws, needs_ok, town_of): the kept copy itself, never changed by them
## (perf 2026-12-01: a roll's 40 draws deep-copied ~1,350 packs, ~270 ms of the 1.1 s prime hitch).
static func _pack_ro(type: String, stage: String, variant: String) -> Dictionary:
	var t := type
	for i in 5:
		var path := "%s%s/%s_%s.json" % [DIR, t, stage, variant]
		var k = _json_kept(path)
		if k != null:
			return k
		var sj = _json_kept(DIR + t + "/sortie.json")
		var b = (sj as Dictionary).get("base") if sj != null else null
		if not b is String:
			break
		t = String(b)
	return {}


## roles() for a reader that only looks (needs_ok, town_of): a zone's own table uncopied (the derived one never was).
static func _roles_ro(zone: String) -> Dictionary:
	var t = _json_kept(ROLES_DIR + zone + ".json")
	if t != null and not (t as Dictionary).is_empty() and not bool((t as Dictionary).get("extends_derived", false)):
		return t
	return roles(zone)


## A pack as it flies with the other stages' picks: its "with": {"<stage>:<variant>": {key: value}}
## replaces those keys of the pack when that variant was rolled (LASERJAGD's EXIT resupply with
## ARTILLERY none: no guns, so no supply canisters: the convoy alone, its own briefing and beats).
static func with_picks(pk: Dictionary, picks: Dictionary) -> Dictionary:
	var w: Dictionary = pk.get("with", {})
	for cond in w:
		var q := String(cond).split(":")
		if q.size() == 2 and String(picks.get(q[0], "")) == q[1]:
			for k in w[cond]:
				pk[k] = w[cond][k]
			pk["_with"] = String(cond)
	pk.erase("with")
	return pk


## The zone's role table: a hand-tuned one (data/sorties/zones/<zone>.json: Kitayama's), else one
## derived from the zone's own role points (docs/zone_builder.md: start_*, front_*, push_<route>_<n>,
## laser_*, safe_*, extract_*, resupply_*, overwatch_*), so any builder zone (the coast) can fly it.
static func roles(zone: String) -> Dictionary:
	var t := _json(ROLES_DIR + zone + ".json")
	if not t.is_empty() and not bool(t.get("extends_derived", false)):
		return t
	if not _derived.has(zone):
		_derived[zone] = derive_roles(zone)
		for k in t:
			_derived[zone][k] = t[k]  # (a partial table over the derived one: "extends_derived")
	return _derived[zone]


static var _derived := {}
static var _known_lines := {}  # (validation: every radio / briefing line id)


## The zone's named points with a "role" (its JSON's waypoints and its builder's <zone>_points.json).
static func role_points(zone: String) -> Dictionary:
	var out := {}
	var z := _json("res://data/zones/%s.json" % zone)
	for k in z.get("waypoints", {}):
		out[k] = z["waypoints"][k]
	var p := _json("res://data/zones/%s_points.json" % zone)
	for k in p.get("waypoints", {}):
		out[k] = p["waypoints"][k]
	return out


static func _v(p) -> Vector2:
	return Vector2(float(p["x"]), float(p["z"])) if p is Dictionary else Vector2(float(p[0]), float(p[1]))


static func _a(v: Vector2) -> Array:
	return [snappedf(v.x, 1.0), snappedf(v.y, 1.0)]


## LASERJAGD's role table from a builder zone's role points. The enemy is the way the front faces
## (its "yaw": 0 = north, -z); "behind" is the other way. Kept small and deterministic: every machine
## derives the same table from the same files.
static func derive_roles(zone: String) -> Dictionary:
	var pts := role_points(zone)
	var by := {}
	for k in pts:
		var r := String(pts[k].get("role", ""))
		if r == "":
			continue
		if not by.has(r):
			by[r] = []
		by[r].append(k)
	for r in by:
		(by[r] as Array).sort()
	var fronts: Array = by.get("front", [])
	if fronts.is_empty() or by.get("laser", []).is_empty():
		# (the corridor has no role points: asked by the keep-clear maps, not a fault; nor has a zone that says it has no
		# front, "no_front": the Hive's tunnels)
		if zone != "corridor" and zone != "" and not (Terrain.zone == zone and bool(Terrain.zone_data.get("no_front", false))):
			push_error("sortie: zone %s has no front / laser role points" % zone)
		return {}
	fronts.sort_custom(func(a, b): return float(pts[a]["x"]) < float(pts[b]["x"]))
	var yaw := deg_to_rad(float(pts[fronts[0]].get("yaw", 0.0)))
	var fwd := Vector2(sin(yaw), -cos(yaw))  # toward the enemy
	var right := Vector2(-fwd.y, fwd.x)
	# The crossing: the front point nearest the routes' first steps.
	var rc := Vector2.ZERO
	var rn := 0
	for k in by.get("push", []):
		if String(k).ends_with("_1"):
			rc += _v(pts[k])
			rn += 1
	rc = rc / rn if rn > 0 else _v(pts[fronts[fronts.size() / 2]])
	var mid := _v(pts[fronts[0]])
	for k in fronts:
		if _v(pts[k]).distance_to(rc) < mid.distance_to(rc):
			mid = _v(pts[k])
	# The trench line: the front points within 2.6 km of the crossing (a long line costs frames).
	var line := []
	for k in fronts:
		var p := _v(pts[k])
		if p.distance_to(mid) <= 2600.0:
			line.append(_a(p))
	if line.size() < 2:
		line = [_a(mid - right * 1500.0), _a(mid + right * 1500.0)]
	var out := {"zone": zone, "derived": true, "chaff_allowed": bool(_json("res://data/zones/%s.json" % zone).get("chaff_allowed", false))}
	# Starts: the pad (the first start), the post (a resupply post, else an overwatch), the FARP.
	var starts: Array = by.get("start", [])
	var st := {}
	var first: String = starts[0] if not starts.is_empty() else ""
	var post := ""
	var farp := ""
	for k in by.get("resupply", []):
		if String(pts[k].get("kind", "")) == "post" and post == "":
			post = k
		elif String(pts[k].get("kind", "")) == "farp" and farp == "":
			farp = k
	if post == "" and not by.get("overwatch", []).is_empty():
		post = by["overwatch"][0]
	for nm in [["pad", first], ["post", post if post != "" else first], ["farp", farp if farp != "" else (starts[1] if starts.size() > 1 else first)]]:
		var p: Dictionary = pts.get(nm[1], {"x": mid.x - fwd.x * 6000.0, "z": mid.y - fwd.y * 6000.0})
		st[nm[0]] = {"x": float(p["x"]), "z": float(p["z"]), "yaw": 0.0, "ground": true, "home": nm[0], "name": String(nm[1]).to_upper()}
	out["start"] = st
	out["front"] = {"line": line, "front_dir": _a(fwd), "c": _a(mid - fwd * 350.0), "cross": _a(mid + fwd * 500.0),
		"approach": _a(mid - fwd * 1300.0), "hold": _a(mid - fwd * 300.0 + right * 700.0), "hold_watch": _a(mid + fwd * 1000.0 + right * 700.0),
		"assault": _a(mid + fwd * 1800.0), "assault_far": _a(mid + fwd * 3300.0)}
	var all_pts: Array = []
	for k in fronts:
		all_pts.append(_v(pts[k]))
	out["front"]["wide"] = wide_line(all_pts, mid, right)
	# Routes: the zone's a / b / c as the valley / east / west variants (whatever they're called here).
	var routes := {}
	for k in by.get("push", []):
		var rt := String(pts[k].get("route", "a"))
		if not routes.has(rt):
			routes[rt] = []
		routes[rt].append(k)
	var rnames := routes.keys()
	rnames.sort()
	var push := {}
	var waves := {}
	var names := ["valley", "east", "west"]
	for i in names.size():
		var steps: Array = routes[rnames[mini(i, rnames.size() - 1)]] if not rnames.is_empty() else []
		steps.sort()
		var ps := []
		for k in steps:
			ps.append(_v(pts[k]))
		while ps.size() < 3:
			ps.append((ps[ps.size() - 1] if not ps.is_empty() else mid) + fwd * 1200.0)
		ps = ps.slice(0, 3)
		push[names[i]] = ps.map(func(p): return _a(p))
		waves[names[i]] = ps.map(func(p): return _a(p + fwd * 450.0))
	out["push"] = push
	out["push_waves"] = waves
	# The nests: the laser sites (three herds round each), a search point on our side of each.
	var sites := []
	var sc := Vector2.ZERO
	for k in (by["laser"] as Array).slice(0, 3):
		var c := _v(pts[k])
		sc += c
		sites.append({"id": k, "name": String(k).to_upper(), "c": _a(c),
			"groups": [_a(c - right * 300.0), _a(c + right * 300.0), _a(c + fwd * 420.0)], "search": _a(c - fwd * 700.0 + right * 300.0)})
	sc /= sites.size()
	var sr := 0.0
	for s in sites:
		sr = maxf(sr, _v(s["c"]).distance_to(sc))
	out["nest_sites"] = sites
	out["search_sector"] = {"c": _a(sc), "r": sr + 900.0}
	# The way out: the safe line, a fall-back behind it, an alternate to one side.
	var safe := mid - fwd * 200.0
	if not by.get("safe_line", []).is_empty():
		safe = _v(pts[by["safe_line"][0]])
		safe = Vector2(sc.x, safe.y) if absf(fwd.y) > 0.5 else Vector2(safe.x, sc.y)
	out["exit"] = {"safe_line": _a(safe), "extract": _a(safe - fwd * 800.0), "extract_alt": _a(safe - fwd * 600.0 + right * 3000.0),
		"extract_alt_name": "THE ALTERNATE", "divert_from": _a((safe + sc) * 0.5)}
	out["battery"] = {"guns": _a(mid - fwd * 6500.0), "rockets": _a(mid - fwd * 4500.0 + right * 800.0)}
	var rtb := {}
	for nm in st:
		rtb[nm] = [_a(mid - fwd * 1300.0)]
	out["rtb"] = rtb
	var pn := String(post).trim_prefix("resupply_").trim_prefix("overwatch_").to_upper()
	out["names"] = {"front_name": "THE LINE", "front_name_ja": "防衛線", "post_name": ("%s POST" % pn) if pn != "" else "THE POST", "farp_name": "THE FARP",
		"alt_name": "THE ALTERNATE", "route_valley": "ROUTE A", "route_valley_ja": "A経路", "route_east": "ROUTE B", "route_east_ja": "B経路",
		"route_west": "ROUTE C", "route_west_ja": "C経路"}
	return out


## THE WIDE LINE (THE CAPTAIN'S WING; the Developer 2026-10-19, report #22: "the line is only one small stretch,
## should be a lot bigger and wider"): the zone's whole line of front points (sorted along it, `pl`), cut to
## WIDE_CORE m either side of its middle (`mid`, one of them) for the "core" (the fully manned, deep trench the
## flight fights for) and on to WIDE_HALF m either side for the "left" / "right" flanks (thinner trench, a
## skeleton garrison: frames), carried on straight past the zone's last points where it runs out. Each a list
## of [x, z]; "all" the whole of it (the briefing's line). The older "line" stays for the other sorties.
const WIDE_CORE := 2600.0
const WIDE_HALF := 5200.0


static func wide_line(pl: Array, mid: Vector2, right: Vector2) -> Dictionary:
	if pl.size() < 2:
		pl = [mid - right * 1000.0, mid + right * 1000.0]
	var cum := [0.0]
	for i in range(1, pl.size()):
		cum.append(float(cum[i - 1]) + (pl[i] as Vector2).distance_to(pl[i - 1]))
	var sm := 0.0
	var best := INF
	for i in pl.size():
		var d := (pl[i] as Vector2).distance_to(mid)
		if d < best:
			best = d
			sm = float(cum[i])
	var core := _line_cut(pl, cum, sm - WIDE_CORE, sm + WIDE_CORE)
	var left := _line_cut(pl, cum, sm - WIDE_HALF, sm - WIDE_CORE)
	var rgt := _line_cut(pl, cum, sm + WIDE_CORE, sm + WIDE_HALF)
	var all := _line_cut(pl, cum, sm - WIDE_HALF, sm + WIDE_HALF)
	return {"core": core, "left": left, "right": rgt, "all": all}


## The polyline from arc length a to b (either may lie past an end: carried on straight along the end segment).
static func _line_cut(pl: Array, cum: Array, a: float, b: float) -> Array:
	var out := [_a(_line_at(pl, cum, a))]
	for i in pl.size():
		if float(cum[i]) > a + 1.0 and float(cum[i]) < b - 1.0:
			out.append(_a(pl[i]))
	out.append(_a(_line_at(pl, cum, b)))
	return out


static func _line_at(pl: Array, cum: Array, s: float) -> Vector2:
	var n := pl.size()
	if s <= 0.0:
		var d0: Vector2 = ((pl[1] as Vector2) - (pl[0] as Vector2)).normalized()
		return (pl[0] as Vector2) + d0 * s
	var total := float(cum[n - 1])
	if s >= total:
		var d1: Vector2 = ((pl[n - 1] as Vector2) - (pl[n - 2] as Vector2)).normalized()
		return (pl[n - 1] as Vector2) + d1 * (s - total)
	for i in range(1, n):
		if s <= float(cum[i]):
			var k := (s - float(cum[i - 1])) / maxf(float(cum[i]) - float(cum[i - 1]), 0.001)
			return (pl[i - 1] as Vector2).lerp(pl[i], k)
	return pl[n - 1]




## Does the zone allow AL (chaff) rounds? The zone JSON's own "chaff_allowed" (docs/zone_builder.md)
## wins over the role table's; neither says: no (farmland is the default assumption: cautious).
static func chaff_allowed(zone: String) -> bool:
	var z := _json("res://data/zones/%s.json" % zone)
	if z.has("chaff_allowed"):
		return bool(z["chaff_allowed"])
	return bool(roles(zone).get("chaff_allowed", false))


## Can this zone (and the variants picked so far) have the pack? Its "needs": "chaff_allowed"
## (AL rounds), "evac:<kind>" (the zone's role table has a town of that kind: REFUGEE EXTRACTION's
## port), "town:<place>" (the rolled town has that place: a sea axis, a port), "evac_road" (the zone's
## evacuations go by road: buses and trucks; not a zone whose role table says "evac_by": "sea", the coast:
## the Developer 2026-10-22, "for this map they should just go by ship"). No: its "else" flies.
static func needs_ok(pk: Dictionary, zone: String, picks: Dictionary, type: String) -> bool:
	var need := String(pk.get("needs", ""))
	if need == "":
		return true
	if "&" in need:
		# ("a&b": all of them; THREAT: FROM THE SEA needs a sea axis and an evacuation by road: never a wave out of
		# the surf behind the quay the ships load at, the Developer 2026-10-23 #7)
		for q in need.split("&", false):
			if not needs_ok({"needs": q}, zone, picks, type):
				return false
		return true
	if need == "chaff_allowed":
		return chaff_allowed(zone)
	if need == "evac_road":
		return String(_roles_ro(zone).get("evac_by", "road")) != "sea"
	if need.begins_with("evac:"):
		return (_roles_ro(zone).get("evac", {}) as Dictionary).has(need.substr(5))
	if need.begins_with("town:"):
		var town := town_of(zone, picks, type)
		var cur = town
		for q in need.substr(5).split("."):
			if cur is Dictionary and (cur as Dictionary).has(q):
				cur = cur[q]
			else:
				return false
		return true
	return true


## The rolled town (REFUGEE EXTRACTION): the role table's evac.<kind> for the picked variant whose
## pack says "town": "<kind>" ({} if none).
static func town_of(zone: String, picks: Dictionary, type: String) -> Dictionary:
	var kind := town_kind(picks, type)
	return _roles_ro(zone).get("evac", {}).get(kind, {}) if kind != "" else {}


static func town_kind(picks: Dictionary, type: String) -> String:
	for sid in picks:
		var pk := pack(type, String(sid), String(picks[sid]))
		if pk.has("town"):
			return String(pk["town"])
	return ""


# --- the roll ---

## Pick a variant for every stage. forced: {stage: variant} (tests, a replay); tier "" = rolled.
## Returns {mission, type, seed, tier, picks: {stage: variant}, subs: {name: value}, threat}.
static func roll(template: Dictionary, seed: int, forced := {}, tier := "") -> Dictionary:
	var type := String(template["sortie"])
	var def := definition(type)
	var zone := String(template.get("zone", def.get("mission", {}).get("zone", "kitayama")))
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	# The map is part of the roll when the template offers several ("zones": {id: weight}); "zone"
	# in the forced picks (--sortie-roll=zone:coast,...) fixes it.
	var zones: Dictionary = template.get("zones", {})
	if forced.has("zone"):
		zone = String(forced["zone"])
	elif not zones.is_empty():
		zone = _weighted(rng, zones)
	# A map flown as its own sortie type ("zone_sortie": {zone: type}): LASERJAGD - HORDE's THE SAKAIGAWA LINE is
	# LASERJAGD - THE LINE as it was (the Developer 2026-12-01: "laserjagd - line should be rolled into laserjagd
	# horde, its the same mission just on a new map")
	var zt := String((template.get("zone_sortie", {}) as Dictionary).get(zone, ""))
	if zt != "":
		type = zt
		def = definition(type)
	forced = unretire(def, forced)
	var gs := _grade_spec(def, tier)
	if not gs.is_empty():
		tier = String(gs.get("tier", "hard"))
	else:
		var tiers: Dictionary = def.get("tiers", {"hard": 1})
		if tier == "" or not tiers.has(tier):
			tier = _weighted(rng, tiers)
	var min_t := int(gs.get("min_threat", def.get("min_threat", {}).get(tier, 0)))
	var max_t := int(gs.get("max_threat", 999))
	var best := {}
	var best_off := 1 << 30
	for attempt in 40:
		var picks := {}
		var threat := 0
		var banned := {}
		for st in def["stages"]:
			var sid := String(st["id"])
			var pick := ""
			if forced.has(sid):
				pick = String(forced[sid])
			else:
				var w := {}
				for v in st["variants"]:
					if banned.has("%s:%s" % [sid, v]):
						continue
					var pk := _pack_ro(type, sid, String(v))
					var wt := _gweight(gs, sid, String(v), pk, tier)
					if wt > 0.0:
						w[String(v)] = wt
				if w.is_empty():
					for v in st["variants"]:
						if not banned.has("%s:%s" % [sid, v]):
							w[String(v)] = 1.0
				pick = _weighted(rng, w)
			var pk := _pack_ro(type, sid, pick)
			if pk.is_empty():
				push_error("sortie %s: no pack %s_%s" % [type, sid, pick])
			# A variant the zone can't have becomes its stand-in ("needs" / "else": AL rounds over farmland).
			if not needs_ok(pk, zone, picks, type) and pk.has("else"):
				pick = String(gs.get("else", {}).get("%s:%s" % [sid, pick], pk["else"]))  # (a grade's own stand-in first)
				pk = _pack_ro(type, sid, pick)
			picks[sid] = pick
			threat += int(pk.get("threat", 0))
			for x in pk.get("excludes", []):
				banned[String(x)] = true
		var ok := true
		for sid in picks:
			if banned.has("%s:%s" % [sid, picks[sid]]) and not forced.has(sid):
				ok = false  # (an earlier pick excludes a later one: draw again)
		var off := maxi(min_t - threat, 0) + maxi(threat - max_t, 0)  # (how far outside the grade's threat band)
		if ok and (off == 0 or forced.size() - int(forced.has("wing")) - int(forced.has("strain")) - int(forced.has("ambush")) - int(forced.has("walls")) - int(forced.has("lz")) - int(forced.has("beta")) >= (def["stages"] as Array).size()):  # ("wing": the other flight's flag, "strain" the strains': not stages)
			best = {"picks": picks, "threat": threat}
			break
		if ok and (best.is_empty() or off < best_off):
			best = {"picks": picks, "threat": threat}
			best_off = off
	var subs := {}
	var sr: Dictionary = def.get("subrolls", {})
	var rt := roles(zone)
	if sr.has("nest_site"):
		var sites: Array = rt.get("nest_sites", [])
		subs["nest_site"] = rng.randi_range(0, maxi(sites.size() - 1, 0))
		subs["search_a"] = rng.randf_range(0.0, TAU)  # the vague fix's error: direction ...
		subs["search_d"] = rng.randf_range(450.0, 900.0)  # ... and how far off it is
		subs["sweep_pos"] = rng.randi_range(1, maxi(sites.size() - 1, 1))  # where the true site is in the no-fix sweep (never first)
	if gs.has("nest_groups"):
		subs["nest_groups"] = int(_weighted(rng, gs["nest_groups"]))  # (the nest's size: groups of four Laser-class)
	if gs.has("ambush"):
		# (LASERJAGD (NEW): the supply convoy ambushed on the road, a surprise: only where the grade allows it ("chance") and
		# only with the variant it names ("when": "exit:hold": never on top of the bombers' late surprise); --sortie-roll=ambush:yes|no)
		var am: Dictionary = gs["ambush"]
		var wq := String(am.get("when", "")).split(":")
		var can := wq.size() < 2 or String(best["picks"].get(wq[0], "")) == wq[1]
		var x := rng.randf()
		subs["ambush"] = (String(forced["ambush"]) in ["yes", "on", "1"]) if forced.has("ambush") else (can and x < float(am.get("chance", 0.0)))
	if sr.has("side"):
		subs["side"] = 1 if rng.randf() < 0.5 else -1  # (THE CAPTAIN'S WING: which end of the line it happens at: role:rel.* mirrored)
	if def.has("weathers"):
		subs["weather"] = _weighted(rng, def["weathers"])  # (the sky: a type's "weathers" {preset: weight}, scripts/weather.gd's presets)
	# THE OTHER FLIGHT (a modifier: data/sorties/<type>/other_wing.json; scripts/other_wing.gd): drawn last,
	# so no other pick or sub-roll of a seed changes with it.
	var ow := OtherWing.roll_sub(type, String(gs.get("id", "")), rng, forced)
	if ow >= 0:
		subs["other_wing"] = ow
	# THE NEW STRAINS (data/sorties/strains.json): drawn after everything else, so no other pick or sub-roll of a
	# seed changes with them. --sortie-roll=...,strain:heavy|fort|both|none forces it.
	# THE DESTROYER WALLS (REFUGEE (NEW), docs/missions/minato_evac_design.md: none / one / two a sortie by the grade's
	# "walls" weights; MISSION_RULES 3.1's named exception, the second never with the first): after the strains, so no
	# other draw of a seed changes. --sortie-roll=walls:0|1|2 forces it.
	var walls_w: Dictionary = gs.get("walls", {}) if gs.get("walls") is Dictionary else {}
	var sx := strain_roll(type, String(gs.get("id", "")), rng, forced)
	if sx != "":
		subs["strain"] = sx
		subs["strain_side"] = 1 if rng.randf() < 0.5 else -1
		subs["strain_j"] = [snappedf(rng.randf(), 0.001), snappedf(rng.randf(), 0.001), snappedf(rng.randf(), 0.001), snappedf(rng.randf(), 0.001),
			snappedf(rng.randf(), 0.001), snappedf(rng.randf(), 0.001)]
		if sx in ["fort", "both"]:
			var fn := fort_count(type, String(gs.get("id", "")), seed, forced)
			if fn != 1:
				subs["forts_n"] = fn  # (how many Fort-class: the spec's "count" by grade; its own rng, so no other draw changes)
	if not walls_w.is_empty() or forced.has("walls"):
		subs["walls"] = int(String(forced["walls"])) if forced.has("walls") else int(_weighted(rng, walls_w))
	# (REFUGEE (NEW)'s Laser-class roll, the falling ceiling: the grade's "lz" chance; --sortie-roll=lz:yes|no. Drawn last.)
	if gs.has("lz") or forced.has("lz"):
		var lzx := rng.randf()
		subs["lz"] = (String(forced["lz"]) in ["yes", "on", "1"]) if forced.has("lz") else lzx < float(gs.get("lz", 0.0))
	var out := {"mission": String(template.get("id", "")), "type": type, "seed": seed, "tier": tier, "zone": zone,
		"picks": best["picks"], "subs": subs, "threat": int(best["threat"])}
	if not gs.is_empty():
		out["grade"] = String(gs["id"])
	if (def.get("beta_trials", {}) as Dictionary).has(String(forced.get("beta", ""))):
		out["beta"] = String(forced["beta"])  # (forced only, never drawn; it travels in the prime with the rest)
	return out


# --- THE NEW STRAINS (the Developer 2026-10-23: "throw in the new beta strains: heavy laser class (ship killers), fort
# class (these on the higher / highest difficulty and used sparingly), across sorties") ---
## data/sorties/strains.json: per type and grade the odds of a Heavy Laser-class ("heavy"), a Fort-class ("fort") or one of
## each ("both"; never two Fort-class); where each stands; the briefing's "HEAVY LASER SIGNATURE REPORTED" (the area, not
## the place). The roll's sub-roll "strain" (with "strain_side" and "strain_j", its seeded wander) travels in the prime:
## every machine compiles the same "heavy_lasers" / "forts" (main.gd spawns them). docs/sortie_modules.md THE NEW STRAINS.
const STRAINS_PATH := "res://data/sorties/strains.json"
static var _strains := {}


static func _strains_all() -> Dictionary:
	if _strains.is_empty():
		_strains = _json(STRAINS_PATH)
	return _strains


static func strain_spec(type: String) -> Dictionary:
	return (_strains_all().get("types", {}) as Dictionary).get(type, {})


## The roll's strain at a grade: "" (none), "heavy", "fort" or "both". forced["strain"] (tests) wins.
static func strain_roll(type: String, grade: String, rng: RandomNumberGenerator, forced: Dictionary) -> String:
	if forced.has("strain"):
		var f := String(forced["strain"])
		return "" if f in ["none", "off", ""] else f
	var g: Dictionary = (strain_spec(type).get("grades", {}) as Dictionary).get(grade, {})
	if g.is_empty():
		return ""
	var x := rng.randf()
	for k in ["both", "fort", "heavy"]:
		x -= float(g.get(k, 0.0))
		if x < 0.0:
			return k
	return ""


## How many Fort-class a roll with one fields: the type's fort "count" {grade: [min, max]} (none at a grade: 1), from
## its own rng off the seed (no other draw of a seed changes with it); --sortie-roll=...,forts:N forces it.
static func fort_count(type: String, grade: String, seed: int, forced: Dictionary) -> int:
	if forced.has("forts"):
		return maxi(0, int(String(forced["forts"])))
	var c = (strain_spec(type).get("fort", {}) as Dictionary).get("count", {})
	if not (c is Dictionary) or not (c as Dictionary).has(grade):
		return 1
	var lh: Array = c[grade]
	var rr := RandomNumberGenerator.new()
	rr.seed = hash([seed, "forts"])
	return rr.randi_range(int(lh[0]), int(lh[lh.size() - 1]))


## The roll's strains into the compiled mission: their places ("heavy_lasers" / "forts"), the briefed facts and a
## briefing step each (Kuze's sx_b_* over a red area round where it's reported).
static func _strain_compile(r: Dictionary, ctx: Dictionary, briefing: Array, facts: Array, out: Dictionary, evac: Dictionary, first_stage: String) -> void:
	var subs: Dictionary = r.get("subs", {})
	var sx := String(subs.get("strain", ""))
	if sx == "":
		return
	var all := _strains_all()
	var sp: Dictionary = (all.get("types", {}) as Dictionary).get(String(r["type"]), {})
	var j: Array = subs.get("strain_j", [0.5, 0.5, 0.5, 0.5, 0.5, 0.5])
	var side := float(int(subs.get("strain_side", 1)))
	var fd = _role(ctx, "front.front_dir")
	var fwd := Vector2(0, -1)
	if fd is Array and (fd as Array).size() >= 2 and not (fd[0] is Array):
		fwd = Vector2(float(fd[0]), float(fd[1])).normalized()
	var right := Vector2(-fwd.y, fwd.x)
	var start = _role(ctx, "start.this")
	var sv := Vector2(float(start.get("x", 0.0)), float(start.get("z", 0.0))) if start is Dictionary else Vector2.ZERO
	var k0 := 0
	for kind in (["heavy", "fort"] if sx == "both" else [sx]):
		var ks: Dictionary = sp.get(kind, {})
		if ks.is_empty():
			continue
		var n := int(subs.get("forts_n", 1)) if kind == "fort" else 1
		if n <= 0:
			k0 += 3
			continue  # (the count rolled none)
		# "at": one place, or a list of them (several Fort-class: the k-th at the k-th, round again past the end)
		var at_v = ks.get("at", "role:front.c")
		var bases: Array = at_v if at_v is Array and (at_v as Array).size() > 0 and (at_v[0] is Array or at_v[0] is String) else [at_v]
		var placed: Array = []  # (this kind's places so far: kept "spacing" m apart)
		var jr2 := RandomNumberGenerator.new()
		jr2.seed = hash([int(r.get("seed", 0)), kind])
		var p := Vector2.ZERO
		for fk in n:
			var base = _res(bases[fk % bases.size()], ctx)
			if not (base is Array) or (base as Array).size() < 2 or base[0] is Array:
				push_error("sortie %s: the %s strain's place %s isn't one" % [r["type"], kind, str(bases[fk % bases.size()])])
				break
			var ju := float(j[k0 % j.size()]) if fk == 0 else jr2.randf()
			var jv := float(j[(k0 + 1) % j.size()]) if fk == 0 else jr2.randf()
			var a := ju * TAU
			var jr := float(ks.get("jitter", 0.0)) * sqrt(jv)
			var q := Vector2(float(base[0]), float(base[1])) + fwd * float(ks.get("ahead", 0.0)) + right * float(ks.get("side", 0.0)) * side + Vector2(cos(a), sin(a)) * jr
			var gap := float(ks.get("spacing", 400.0))
			for _pass in 3:
				for o in placed:
					var dv: Vector2 = q - o
					if dv.length() < gap:
						q = o + (dv.normalized() if dv.length() > 1.0 else right * side) * gap
			q = Vector2(snappedf(q.x, 1.0), snappedf(q.y, 1.0))
			placed.append(q)
			if fk == 0:
				p = q
			_strain_place(kind, q, ks, sx, out, ctx, fk)
		if placed.is_empty():
			k0 += 3
			continue
		var fct: Dictionary = (all.get("facts", {}) as Dictionary).get(kind, {})
		if not fct.is_empty():
			facts.append({"en": String(fct["en"]), "ja": String(fct.get("ja", fct["en"])), "when": "brief", "stage": first_stage})
		var bs: Dictionary = (all.get("briefing", {}) as Dictionary).get(kind, {})
		if not bs.is_empty():
			# (reported, not pinned: the area's centre off the true place by up to a third of its radius)
			var rr := float(bs.get("r", 1500.0))
			var b2 := float(j[(k0 + 2) % j.size()]) * TAU
			var ac := p + Vector2(cos(b2), sin(b2)) * rr * 0.33
			var line := String(bs.get("line", ""))
			if String(evac.get("by", "")) == "sea" and ks.has("brief_sea"):
				line = String(ks["brief_sea"])
			if ks.has("brief"):
				line = String(ks["brief"])  # (the type's own: OPERATION: BEACHHEAD's fleet, the ships' line)
			briefing.append({"line": line, "title": String(bs.get("title", "")), "cam": {"fit": [[ac.x, ac.y], [sv.x, sv.y]], "pad": 1500},
				"do": [{"t": "area", "id": "sx_" + kind, "at": [snappedf(ac.x, 1.0), snappedf(ac.y, 1.0)], "r": rr, "label": String(bs.get("label", "")), "col": "red", "delay": 0.4, "keep": true}]})
		k0 += 3


## One strain's place into the compiled mission (the fk-th of its kind): "heavy_lasers" / "forts".
static func _strain_place(kind: String, p: Vector2, ks: Dictionary, sx: String, out: Dictionary, ctx: Dictionary, fk: int) -> void:
	if kind == "heavy":
		var hl: Array = (out.get("heavy_lasers", []) as Array).duplicate()
		hl.append({"x": p.x, "z": p.y, "first": float(ks.get("first", 60.0))})  # (its first charge not before: the flight's way in)
		out["heavy_lasers"] = hl
	else:
		var ft: Array = (out.get("forts", []) as Array).duplicate()
		var fe := {"x": p.x, "z": p.y, "wake_r": float(ks.get("wake_r", 2500.0))}
		if ks.has("goal") and (sx != "both" or bool(ks.get("march_both", false))):  # ("march_both": THE SEAWALL's march on the wall with the Heavy Laser-class rolled too)
			# (THE MARCH: REFUGEE (NEW)'s Fort walks on the town once the story says go; with a Heavy Laser-class too it
			# stands guard by it instead; several: each marches)
			fe["goal"] = _res(ks["goal"], ctx)
			fe["hunt_r"] = float(ks.get("hunt_r", 450.0))
			if ks.has("surf"):
				fe["surf"] = float(ks["surf"])  # (THE SEAWALL: waiting under the sea, up SURF m out when it's sent: FortClass.submerged)
		elif ks.has("guard") and sx == "both" and out.has("heavy_lasers"):
			var hp: Dictionary = (out["heavy_lasers"] as Array).back()  # (the strain's own: a mission's fixed ones come before it)
			var gs := -1.0 if fk % 2 else 1.0  # (several: either side of it, further out each pair)
			fe["x"] = snappedf(float(hp["x"]) + float(ks["guard"]) * gs * (1 + fk / 2), 1.0)
			fe["z"] = float(hp["z"])
		ft.append(fe)
		out["forts"] = ft


## A variant's weight at a grade: the grade's own table for that stage (a variant missing there:
## never at this grade), else the pack's weight for the tier.
## Retired variants (a type's "retired": {"<stage>:<old variant>": "<the variant that flies now>"}): a roll that
## names one (a forced roll, a debug scene, a trailer shot) flies its stand-in. LASERJAGD 2026-10-25 (the Developer:
## "forget the satellites thing ... always have artillery firing a mix of anti-laser rounds and high explosive"):
## FIND exact / vague / late / none -> tracked, ARTILLERY none / conventional / al_refused -> al (LASERJAGD (NEW): none -> guns).
static func unretire(def: Dictionary, picks: Dictionary) -> Dictionary:
	var rt: Dictionary = def.get("retired", {})
	if rt.is_empty():
		return picks
	var out := picks.duplicate()
	for sid in out:
		var k := "%s:%s" % [sid, out[sid]]
		if rt.has(k):
			out[sid] = String(rt[k])
	return out


static func _gweight(gs: Dictionary, sid: String, v: String, pk: Dictionary, tier: String) -> float:
	var w: Dictionary = gs.get("weights", {})
	if w.has(sid):
		return float(w[sid].get(v, 0.0))
	return _weight(pk, tier)


static func _weight(pk: Dictionary, tier: String) -> float:
	var w = pk.get("weight", 1.0)
	if w is Dictionary:
		return float(w.get(tier, w.get("all", 1.0)))
	return float(w)


static func _weighted(rng: RandomNumberGenerator, w: Dictionary) -> String:
	var keys := w.keys()
	keys.sort()  # (the dictionary's order mustn't matter: every machine draws the same)
	var total := 0.0
	for k in keys:
		total += maxf(float(w[k]), 0.0)
	var x := rng.randf() * total
	for k in keys:
		x -= maxf(float(w[k]), 0.0)
		if x <= 0.0:
			return String(k)
	return String(keys[keys.size() - 1])


## A roll as a compact string for the wire, logs and the --sortie-roll flag: "start:pad,front:hit,...".
static func picks_string(r: Dictionary) -> String:
	var out := []
	if r.has("zone"):
		out.append("zone:%s" % r["zone"])
	for s in r.get("picks", {}):
		out.append("%s:%s" % [s, r["picks"][s]])
	return ",".join(out)


# --- the compile ---

## The template + the roll -> an ordinary story mission (sortie mode).
static func compile(template: Dictionary, r: Dictionary) -> Dictionary:
	var type := String(r["type"])
	var def := definition(type)
	if not (def.get("retired", {}) as Dictionary).is_empty():
		r = r.duplicate(true)
		r["picks"] = unretire(def, r.get("picks", {}))
	var out: Dictionary = template.duplicate(true)
	out.erase("sortie")
	out["sortie_type"] = type
	for k in def.get("mission", {}):
		if not out.has(k) or k in ["formations", "allies", "defences", "params"]:
			out[k] = (def["mission"][k] as Variant)
	out = out.duplicate(true)
	out["zone"] = String(r.get("zone", out.get("zone", "kitayama")))  # (the map is part of the roll)
	out.erase("zones")
	var ctx := {"roles": roles(String(r["zone"])), "r": r, "picks": r["picks"], "zone": String(r["zone"]),
		"zone_roles": _json("res://data/zones/%s.json" % r["zone"]).get("roles", {}), "moving": {}, "rel": def.get("rel_places", {}),
		"horde_n": int(def.get("horde_n", 6)), "horde_w": float(def.get("horde_w", HORDE_W)),
		"horde_stagger": float(def.get("horde_stagger", HORDE_STAGGER))}  # (THE HORDE's slices: role nest.h0..)
	ctx["alias"] = (ctx["roles"].get("alias", def.get("generic_alias", {}) if bool(ctx["roles"].get("derived", false)) else {}) as Dictionary).duplicate()
	# The DIFFICULTY (r.grade): the nest's size (its formations, the lines that count it, its facts,
	# {nest_label}) and the BETA knobs. A roll without a grade (an old one): three groups, as built.
	var gs := _grade_spec(def, String(r.get("grade", ""))) if String(r.get("grade", "")) != "" else {}
	var ng := int(r.get("subs", {}).get("nest_groups", 3))
	var ngd: Dictionary = def.get("nest_groups", {}).get(str(ng), {})
	var names: Dictionary = (ctx["roles"].get("names", {}) as Dictionary).duplicate()
	for k in ngd.get("names", {}):
		names[k] = ngd["names"][k]
	ctx["names"] = names
	for k in ngd.get("alias", {}):
		ctx["alias"][k] = ngd["alias"][k]
	var story: Dictionary = (def.get("story", {}) as Dictionary).duplicate(true)
	if bool(story.get("open_map", false)) and not story.has("title"):
		story["title"] = String(template.get("name", ""))  # (one type for all the empty maps: data/sorties/open_map)
	story["points"] = {}
	story["groups"] = {}
	story["beats"] = []
	var forms: Array = []
	var allies: Array = []
	var defs = out.get("defences", null)
	var params: Array = (out.get("params", []) as Array).duplicate(true)
	var facts: Array = []
	var stage_entry := {}  # stage -> its first beat id
	var stage_exit := {}  # stage -> its variant's exit place
	var packs := []
	var aim := "exact"
	for st in def["stages"]:
		var sid := String(st["id"])
		var pk := with_picks(pack(type, sid, String(r["picks"].get(sid, ""))), r["picks"])
		for fct in ngd.get("facts", []):  # (the nest's size: told in the briefing, or a surprise in flight)
			if String(fct.get("stage", "")) == sid:
				var fl: Array = (pk.get("facts", []) as Array).duplicate()
				var f2: Dictionary = (fct as Dictionary).duplicate()
				f2.erase("stage")
				fl.append(f2)
				pk["facts"] = fl
		packs.append([sid, pk])
		if pk.has("aim"):
			aim = String(pk["aim"])
		if pk.has("town"):
			ctx["town"] = String(pk["town"])  # (REFUGEE EXTRACTION: role:town.<path> is this town's)
	ctx["aim"] = aim
	# Labels ({front_name}, {town_name}, {axis_main} ...): the role table's names (and the nest's: names
	# above), plus the rolled town's own (its name and its ways in); its per-town takes of generic lines
	# ("lines") are aliases.
	var town: Dictionary = ctx["roles"].get("evac", {}).get(String(ctx.get("town", "")), {})
	if not town.is_empty():
		names["town_name"] = String(town.get("name", "THE TOWN"))
		names["town_name_ja"] = String(town.get("name_ja", "町"))
		for ax in town.get("axes", {}):
			names["axis_" + String(ax)] = String(town["axes"][ax].get("name", ax))
			names["axis_%s_ja" % ax] = String(town["axes"][ax].get("name_ja", ax))
		# The evacuation's own words ({evac_watch}, {evac_guard}, {hold_obj} ...): the type's "evac_names" (by road),
		# a town's own "names" over them (by sea: the quay, the ships); {town_name} in them is the town's.
		var en: Dictionary = (def.get("evac_names", {}) as Dictionary).duplicate()
		for k in town.get("names", {}):
			en[k] = town["names"][k]
		for k in en:
			names[String(k)] = String(en[k]).replace("{town_name}", names["town_name"])
		ctx["alias"] = (ctx["alias"] as Dictionary).duplicate()
		for k in town.get("lines", {}):
			ctx["alias"][k] = town["lines"][k]
			ctx["air_alias"] = ctx.get("air_alias", {})
			ctx["air_alias"][k] = [String(town["lines"][k])]  # (and on the air: below, the story's alias)
	if not names.has("straggler_name"):
		# ({straggler_name}: where EXIT straggler's missed group stands, role:nest.straggler: another site's name)
		var nsl: Array = ctx["roles"].get("nest_sites", [])
		var nsi := int(r.get("subs", {}).get("nest_site", 0))
		names["straggler_name"] = String(nsl[(nsi + 1) % nsl.size()].get("name", "THE FLANK")) if nsl.size() > 1 else "THE FLANK"
	if not names.has("home_name"):
		# ({home_name}: where the flight goes home to, by the start: the RTB's objective, "RTB - THE FARP")
		names["home_name"] = {"farp": "THE FARP", "post": "THE POST"}.get(String(r["picks"].get("start", "pad")), "BASE")
	# SEARCH AND DESTROY (the type's "hunt"): the groups, their targets and reports, the twist's places, laid
	# out from the zone's "snd" role table and the seed (every machine the same): ctx["hunt"] (role:hunt.*).
	var hunt := {}
	if def.has("hunt"):
		hunt = _hunt_layout(def, r, ctx, gs, packs)
		ctx["hunt"] = hunt.get("places", {})
		for k in hunt.get("names", {}):
			names[k] = hunt["names"][k]
	ctx["names"] = names
	var knobs: Dictionary = def.get("tier_knobs", {}).get(String(r.get("tier", "")), {})
	var briefing: Array = _res(def.get("briefing_open", []), ctx)
	# Entry beats first (a pack refers forward with @next / @stage:<id>).
	var prev_exit = null
	for e in packs:
		var bl: Array = e[1].get("beats", [])
		if not bl.is_empty():
			stage_entry[e[0]] = String(bl[0]["id"])
		stage_exit[e[0]] = e[1].get("exit", {}).get("at", prev_exit)
		prev_exit = stage_exit[e[0]]
	ctx["entry"] = stage_entry
	for a in out.get("allies", []):
		allies.append(_front_face(_res(a, ctx), a, ctx))
	for a in def.get("allies_extra", []):  # (a type's own groups on top of its base's mission ones: LASERJAGD - HORDE's A-10s and flank tanks)
		allies.append(_front_face(_res(a, ctx), a, ctx))
	var seen_beats := {}
	var prelude: Array = []
	var merges := {}  # tag -> cues every beat with "merge": tag takes (a beat-less stage's part in another's beats)
	var pack_defs: Array = []
	var evac: Dictionary = _res(def.get("evac", {}), ctx) if def.has("evac") else {}
	for i in packs.size():
		var sid: String = packs[i][0]
		var pk: Dictionary = packs[i][1]
		var nxt := ""
		var nxt_to = null
		for j in range(i + 1, packs.size()):
			if stage_entry.has(packs[j][0]):
				nxt = stage_entry[packs[j][0]]
				var bl0 = packs[j][1].get("beats", [])
				var nl = bl0[0].get("lead", null) if bl0 is Array and not (bl0 as Array).is_empty() and bl0[0] is Dictionary else null
				if nl is Dictionary and nl.has("to"):
					var nv = nl.get("via", [])
					nxt_to = nv[0] if nv is Array and not (nv as Array).is_empty() else nl["to"]
				break
		ctx["next"] = nxt
		ctx["next_to"] = nxt_to  # (the next stage's first place the lead goes: "@next_to")
		ctx["prev_exit"] = stage_exit.get(packs[i - 1][0]) if i > 0 else stage_exit.get(sid)
		for k in pk.get("points", {}):
			story["points"][k] = _res(pk["points"][k], ctx)
		for f in pk.get("formations", []):
			forms.append(_res(f, ctx))
		for a in pk.get("allies", []):
			allies.append(_front_face(_res(a, ctx), a, ctx))
		# (a type's own "pack_briefing": {"<stage>_<variant>": [steps]} in place of a base's pack's briefing: LASERJAGD:
		# HORDE's briefing over LASERJAGD (NEW)'s packs, the rest of each pack flown as it is, the Developer 2026-12-01)
		var pkb: Array = (def.get("pack_briefing", {}) as Dictionary).get("%s_%s" % [String(pk.get("stage", sid)), String(pk.get("id", ""))], pk.get("briefing", []))
		for b in pkb:
			briefing.append(_res(b, ctx))
		for p in pk.get("params", []):
			params = params.filter(func(q): return String(q[0]) != String(p[0]))
			params.append(p)
		for c in pk.get("prelude", []):
			prelude.append(_res(c, ctx))
		for tag in pk.get("merge", {}):
			if not merges.has(tag):
				merges[tag] = []
			for c in pk["merge"][tag]:
				merges[tag].append(_res(c, ctx))
		if pk.has("evac"):
			_merge_evac(evac, _res(pk["evac"], ctx))
		if pk.has("tsf_fight"):
			# (THE TSF FIGHT: each pack's keys over the story's, the last pack's winning: scripts/tsf_fight.gd)
			var tf: Dictionary = (story.get("tsf_fight", {}) as Dictionary).duplicate(true)
			tf.merge(_res(pk["tsf_fight"], ctx), true)
			story["tsf_fight"] = tf
		if not (pk.get("defences", {}) as Dictionary).is_empty():
			pack_defs.append(_res(pk["defences"], ctx))  # (a pack's own positions / lines, onto the type's: REFUGEE v3's army posts)
		if pk.has("resupply"):
			# (the supply convoy / the supply drop: scripts/resupply.gd; its places role:resupply.*)
			var rsb: Dictionary = out.get("resupply", {})
			_merge_evac(rsb, _res(pk["resupply"], ctx))
			out["resupply"] = rsb
		if pk.has("prop_start"):
			out["sortie_prop_start"] = float(pk["prop_start"])  # (a start already flying a while: its tank)
		if pk.has("intro"):
			# (the start's intro, main.gd _want_intro: "board" the lift ride up and the boot, at base;
			# "boot" the start-up only, in the field)
			out["embark"] = true if String(pk["intro"]) == "board" else String(pk["intro"])
		if pk.has("service"):
			out["pad_service"] = _res(pk["service"], ctx)  # (the ground crew fuelling the flight: scripts/pad_service.gd)
		for fct in pk.get("facts", []):
			var fd: Dictionary = _res(fct, ctx)
			fd["stage"] = sid
			facts.append(fd)
		for b in pk.get("beats", []):
			var bt: Dictionary = _res(b, ctx)
			if seen_beats.has(bt["id"]):
				push_error("sortie %s: beat id %s used twice (%s)" % [type, bt["id"], sid])
			seen_beats[bt["id"]] = true
			bt["stage"] = sid
			if pk.has("strip_cues"):
				# (a "with" variant's beats without some of the cues: EXIT resupply with no guns, no supply_drop)
				var sc: Array = pk["strip_cues"]
				# (an entry "<cue>:<arg>" strips only that one: "say:st_sj_fd_line", the guns' call with the guns)
				bt["cues"] = (bt.get("cues", []) as Array).filter(func(c): return not (String(c[1]) in sc or (c.size() > 2 and ("%s:%s" % [c[1], str(c[2])]) in sc)))
			# A fact that comes out in flight ("when": "beat:<id>") is revealed as its beat begins.
			for fct in pk.get("facts", []):
				if String(fct.get("when", "")) == "beat:" + String(bt["id"]):
					var rv: Array = bt.get("reveal", [])
					rv.append(String(_res(fct["en"], ctx)))
					bt["reveal"] = rv
			story["beats"].append(bt)
	if r.get("subs", {}).has("ambush") and not bool(r["subs"]["ambush"]) and out.get("resupply", {}).has("convoy"):
		out["resupply"]["convoy"].erase("ambush")  # (no ambush rolled: the convoy gets through unmolested)
	if not prelude.is_empty() and not (story["beats"] as Array).is_empty():
		var first: Dictionary = story["beats"][0]
		var cs: Array = first.get("cues", [])
		first["cues"] = prelude + cs
	for bt in story["beats"]:
		var tags = bt.get("merge", [])
		for tag in (tags if tags is Array else [tags]):
			for c in merges.get(String(tag), []):
				_insert_cue(bt, (c as Array).duplicate(true))
	for f in hunt.get("formations", []):
		forms.append(f)  # (SEARCH AND DESTROY's groups: laid out by _hunt_layout)
	for a in hunt.get("allies", []):
		allies.append(a)
	# THE OTHER FLIGHT, when the roll drew it (scripts/other_wing.gd): its route, its waves (before the
	# grade's knobs, as every formation), its briefing step and fact.
	OtherWing.compile_into(template, r, ctx, story, forms, briefing, facts, packs)
	# (a type's own "nest_formations" in place of its base mission's: LASERJAGD (NEW)'s packs and main wave, 2026-10-29)
	var nest_src: Array = def["nest_formations"] if def.get("nest_formations") is Array else def.get("mission", {}).get("formations", [])
	var subs0: Dictionary = r.get("subs", {})
	# (a mission formation with "roll": "<sub>" exists only when that sub-roll came up: REFUGEE (NEW)'s Laser-class group)
	var base_forms: Array = nest_src.filter(func(f): return int(f.get("nest_slot", 0)) < ng and (not f.has("roll") or bool(subs0.get(String(f["roll"]), false))))
	base_forms.reverse()
	# The grade's nest: its herds' make-up ("nest": {"mix": the screen round the Laser-class, "count": x})
	# and the Laser-class' window ("laser": {"recharge": s after a shot, "charge": s before one}).
	var nk: Dictionary = gs.get("nest", {})
	for f in base_forms:
		var nf: Dictionary = _res(f, ctx)
		var nfd = _role(ctx, "front.front_dir")
		if nfd is Array and (nfd as Array).size() >= 2 and (absf(float(nfd[0])) > 0.01 or float(nfd[1]) > -0.99):
			nf["face"] = [-float(nfd[0]), -float(nfd[1])]  # (a front that isn't north: the herd's Destroyer-class edge toward the line, Swarm "face")
		var hsl := _horde_slice(ctx, f.get("at"))
		if not hsl.is_empty():
			# (THE HORDE on a zone with its own "horde" table: the slice's spread there, the valley it fills)
			for ax in ["rx", "rz"]:
				if hsl.has(ax):
					nf[ax] = float(hsl[ax])
		if nk.has("mix"):
			nf["mix"] = (nk["mix"] as Dictionary).duplicate()
		if nk.has("count") and nf.has("count"):
			nf["count"] = maxi(int(round(float(nf["count"]) * float(nk["count"]))), 1)
		forms.insert(0, nf)
	# THE SEA ("sea": WaveDirector's, docs/laserjagd_anime.md): `bands` loose formations of count[0]..count[1] BETA, the
	# type's mix, seeded from the roll (every machine compiles the same). Compiled asleep at the far park; the director
	# lays them out down the valley and wakes them (the land is loaded by then). Each band its own group.
	var sea: Dictionary = def.get("sea", {}) if def.get("sea") is Dictionary else {}
	if not sea.is_empty():
		var srng := RandomNumberGenerator.new()
		srng.seed = int(r.get("seed", 0)) * 17 + 3
		var sb: Array = []
		var scnt: Array = sea.get("count", [80, 200])
		var ssp: Array = sea.get("speed", [4.0, 7.0])
		for i in int(sea.get("bands", 32)):
			var g := "sea%d" % i
			var cnt := srng.randi_range(int(scnt[0]), int(scnt[1]))
			var k := sqrt(float(cnt) / 140.0)
			forms.append({"group": g, "at": [snappedf(-14000.0 + 160.0 * (i % 12), 1.0), snappedf(-14500.0 + 160.0 * int(i / 12), 1.0)],
				"rx": snappedf(float(sea.get("rx", 110.0)) * k, 1.0), "rz": snappedf(float(sea.get("rz", 70.0)) * k, 1.0), "count": cnt,
				"asleep": true, "drift": 0.0, "dust": float(sea.get("dust", 0.3)), "mix": (sea.get("mix", {"tank": 0.85, "grappler": 0.12, "warrior": 0.01, "destroyer": 0.02}) as Dictionary).duplicate()})
			sb.append({"group": g, "u": snappedf(srng.randf(), 0.001), "v": snappedf(srng.randf(), 0.001),
				"sp": snappedf(srng.randf_range(float(ssp[0]), float(ssp[1])), 0.01), "env": snappedf(srng.randf(), 0.001)})
		var sc := sea.duplicate(true)
		sc.erase("_doc")
		sc["bands"] = sb
		story["sea"] = sc
	# The fire mission, timed to the flight's run in (the arty pick's "fire": its cues, fired by
	# StorySortie when the flight's ETA to the wave says the shells land a little before it gets there).
	for e in packs:
		if (e[1] as Dictionary).has("fire"):
			var fp: Dictionary = _res(e[1]["fire"], ctx)
			fp["aim"] = aim
			story["fire_plan"] = fp
	if gs.has("laser"):
		story["laser"] = (gs["laser"] as Dictionary).duplicate()
	if gs.has("nest_support"):
		story["nest_support"] = (gs["nest_support"] as Dictionary).duplicate()  # (the kill beat's "nest_support" cue)
	# The grade's BETA knobs: how many (every formation's count), how fast (the story's pace), how hard
	# the line assaults come on.
	var bk: Dictionary = gs.get("beta", {})
	var kc := float(bk.get("count", 1.0))
	var ka := float(bk.get("assault", 1.0))
	var cap: Dictionary = bk.get("mix_cap", {})  # (kind -> the most of any formation's mix it may be: the rest become Tank-class)
	for f in forms:
		f.erase("nest_slot")
		for arg in OS.get_cmdline_user_args():  # (tests: --feed-test=<kind>: the roadblock all that kind, EvacPressure's feeding test)
			if arg.begins_with("--feed-test=") and String(f.get("group", "")) == "roadblock":
				f["mix"] = {arg.substr(12): 1.0}
		if not cap.is_empty() and f.has("mix"):
			var mx: Dictionary = (f["mix"] as Dictionary).duplicate()
			for k in cap:
				if float(mx.get(k, 0.0)) > float(cap[k]):
					mx["tank"] = float(mx.get("tank", 0.0)) + float(mx[k]) - float(cap[k])
					mx[k] = float(cap[k])
			f["mix"] = mx
		if kc != 1.0 and f.has("count"):
			f["count"] = maxi(int(round(float(f["count"]) * kc)), 1)
		if ka != 1.0 and bool(f.get("assault", false)):
			f["assault_speed"] = float(f.get("assault_speed", 9.0)) * ka
		# A group's own knobs (after the grade's count and cap): "groups": {"<group>": {"count": x (a
		# multiplier, over the grade's), "lasers": n, "mix": {...} (replaces it)}} (REFUGEE EXTRACTION: a
		# Destroyer-class charge's size, the rear guard's Laser-class). Every group still flies (its
		# cues name it).
		var gk: Dictionary = (bk.get("groups", {}) as Dictionary).get(String(f.get("group", "")), {})
		if gk.has("count") and f.has("count"):
			f["count"] = maxi(int(round(float(f["count"]) * float(gk["count"]))), 1)
		if gk.has("lasers"):
			f["lasers"] = int(gk["lasers"])
		if gk.has("mix"):
			f["mix"] = (gk["mix"] as Dictionary).duplicate()
	# One Laser-class cluster ("laser_cluster": [lo, hi], LASERJAGD - ANIME, docs/laserjagd_anime.md): the objective
	# group's first Laser-class formation carries lo..hi of them (seeded by the roll: every machine compiles the same),
	# spread wider with the count. The THE NEAR FIELD ("laser_near") goes to the story as it is (LaserNet).
	var lcl = def.get("laser_cluster")
	if lcl is Array and (lcl as Array).size() == 2:
		var crng := RandomNumberGenerator.new()
		crng.seed = int(r.get("seed", 0)) * 31 + 7
		var og := String(def.get("objective", {}).get("group", "nest"))
		var ctot := 0
		for f in forms:
			if String(f.get("group", "")) == og and int(f.get("lasers", 0)) > 0 and not bool(f.get("unreported", false)):
				# (every Laser-class group of the objective its own lo..hi: THE SPLIT's two groups, a cluster each)
				var cn := crng.randi_range(int(lcl[0]), int(lcl[1]))
				ctot += cn
				var ck := cn / maxf(float(f["lasers"]), 1.0)
				f["laser_spread"] = float(f.get("laser_spread", 55.0)) * sqrt(ck)
				# (its escort herd grows with it, "laser_cluster_herd": the count x ck^k, the ellipse x ck^(k/2): one
				# cluster of 20 has about the three groups' bodies round it, not one group's; mostly Tank-class, cheap)
				var hk := float(def.get("laser_cluster_herd", 0.0))
				if hk > 0.0 and f.has("count"):
					f["count"] = int(round(float(f["count"]) * pow(ck, hk)))
					for ax in ["rx", "rz"]:
						if f.has(ax):
							f[ax] = float(f[ax]) * pow(ck, hk * 0.5)
				f["lasers"] = cn
		if ctot > 0:
			story["laser_cluster_n"] = ctot
	# THE PACKS (LASERJAGD (NEW) 2026-10-29): a formation's "lasers_roll": [lo, hi] Laser-class (seeded from the roll: every
	# machine compiles the same), spread with the count; the doctrine by the group's size goes to the story ("kd_packs").
	var prng := RandomNumberGenerator.new()
	prng.seed = int(r.get("seed", 0)) * 37 + 11
	for f in forms:
		if f.get("lasers_roll") is Array:
			var lr: Array = f["lasers_roll"]
			var pn := prng.randi_range(int(lr[0]), int(lr[1]))
			f["laser_spread"] = float(f.get("laser_spread", 55.0)) * sqrt(pn / maxf(float(f.get("lasers", 4)), 1.0))
			f["lasers"] = pn
			f.erase("lasers_roll")
	if def.has("kd_packs"):
		story["kd_packs"] = (def["kd_packs"] as Dictionary).duplicate()
	if def.has("laser_near"):
		story["laser_near"] = (def["laser_near"] as Dictionary).duplicate()
	if def.get("sat_fix") is Dictionary:
		# (THE SATELLITE FIX: StorySortie._sat_tick; its time seeded from the roll inside "at": [lo, hi])
		var sfx: Dictionary = (def["sat_fix"] as Dictionary).duplicate()
		if sfx.get("at") is Array:
			var srng := RandomNumberGenerator.new()
			srng.seed = int(r.get("seed", 0)) * 13 + 5
			sfx["at"] = snappedf(srng.randf_range(float(sfx["at"][0]), float(sfx["at"][1])), 0.1)
		story["sat_fix"] = sfx
	# The mission's own formation ("formation": {"slots", "flanks"} by slot, LASERJAGD - ANIME's two wings abreast): the
	# story's flight_slots / flight_flanks (by callsign "0n") over the type's diamond.
	var fmn: Dictionary = template.get("formation", {})
	for pair in [["slots", "flight_slots"], ["flanks", "flight_flanks"]]:
		if fmn.has(pair[0]):
			var fd := {}
			for k in fmn[pair[0]]:
				fd["0%d" % int(k)] = fmn[pair[0]][k]
			story[pair[1]] = fd
	# The grade's timed holds ("hold_timer": {beat id: s}): the beat's clock no longer than that (the Developer's report
	# 2026-10-25 #16: "it shouldn't be FOUR minutes ... Send some backup TSFs": about two minutes, two and a half at the top).
	var ht: Dictionary = gs.get("hold_timer", {})
	if not ht.is_empty():
		for b in story["beats"]:
			if ht.has(String(b.get("id", ""))) and b.has("timer"):
				b["timer"] = minf(float(b["timer"]), float(ht[String(b["id"])]))
	var ks := float(bk.get("speed", 1.0))
	if ks != 1.0:
		story["beta_speed"] = float(story.get("beta_speed", 1.0)) * ks
		for b in story["beats"]:
			if b.has("beta_speed"):
				b["beta_speed"] = float(b["beta_speed"]) * ks
	if knobs.has("beta_k"):
		# (a type's legacy "tier_knobs": every formation's count)
		for f in forms:
			f["count"] = maxi(1, roundi(float(f.get("count", 0)) * float(knobs["beta_k"])))
	# THE WAVE DIRECTOR's pool (after the grade's knobs: its Destroyer-class are exact; scripts/wave_director.gd)
	var dpool := _director_compile(def, gs, r, ctx, forms, story)
	if r.has("beta"):
		_beta_trial((def["beta_trials"] as Dictionary)[String(r["beta"])], forms, story)
	# The BETA wave as a broad front (the type's "wave_line"): flanking segments either side of each
	# crossing wave (after the grade's knobs: the crossing itself is the challenge, as tuned).
	if def.has("wave_line") and not "--no-wave-line" in OS.get_cmdline_user_args():  # (--no-wave-line: A/B the broad front's cost)
		_wave_line(def["wave_line"], forms, story, ctx, out)
		# A pack's "carpet_sweep": its own groups the carpet's sweep takes too (EXIT's long holds: the
		# waves on the line when the bombers come; Bombing's sweep spares what's fighting a pilot).
		var sw: Array = dpool.duplicate()  # (the director's waves: all of them)
		for e in packs:
			for g in e[1].get("carpet_sweep", []):
				if not sw.has(String(g)):
					sw.append(String(g))
		if not sw.is_empty() and out.has("wave_line"):
			out["wave_line"]["sweep"] = sw
	if story.has("director"):
		# (the timed holds the director audits: each hold beat's clock, after the grade's hold_timer)
		var hb := {}
		for b in story["beats"]:
			if String(b.get("director", "")) == "hold" and b.has("timer"):
				hb[String(b["id"])] = float(b["timer"])
		story["director"]["hold_beats"] = hb
	# The background front (scripts/front_life.gd): its places resolved, scaled by the artillery pick.
	if def.has("front_life"):
		var fl: Dictionary = _res(def["front_life"], ctx)
		fl["arty"] = String(r["picks"].get("arty", fl.get("arty", "none")))  # (a type without those stages: its own words)
		fl["front_pick"] = String(r["picks"].get("front", fl.get("front_pick", "quiet")))
		fl["seed"] = int(r.get("seed", 0))
		out["front_life"] = fl
	# The supply convoy's ambush (rolled: whether, what, where) and the Destroyer-class budget (a handful a
	# wave, one set-piece charge at most): shared rules over every type's formations, the last word on them.
	_convoy_ambush(out, forms, r, gs, ctx)
	_destroyer_budget(def, r, gs, forms, out, dpool)
	# The formations' groups: each group name is one swarm "nest" index (a group's formations wake together).
	var groups := {}
	for f in forms:
		var g := String(f.get("group", ""))
		if g != "" and not groups.has(g):
			groups[g] = groups.size()
		f["nest"] = int(groups.get(g, -1))
		var at = f.get("at", null)
		if at is Array:
			f["wx"] = float(at[0])
			f["z"] = float(at[1])
		f.erase("at")
		f.erase("group")
		var col = f.get("column", null)
		if col is Array and (col as Array).size() >= 2 and col[0] is Array:
			f["column"] = [float(col[0][0]), float(col[0][1]), float(col[1])]  # ("column": [role, length]: a stream rolling up on that place)
	story["groups"] = groups
	# The wave is on the move (the Developer, 2026-10-10: "the BETA should already be moving: the herd
	# is moving to a defensive line / objective to attack and destroy it, that's why we are moving in"):
	# the type's "march" (the grade's over it) says where to and how fast; every place that belongs to
	# the wave (ctx["moving"]: its herds, the approach, the fix's search area) moves with it at run time.
	if def.has("march"):
		var mk: Dictionary = (def["march"] as Dictionary).duplicate(true)
		for k in gs.get("march", {}):
			mk[k] = gs["march"][k]
		mk = _res(mk, ctx)
		mk["pts"] = (ctx["moving"] as Dictionary).values()
		story["march"] = mk
	# Where the flight starts and what it calls home.
	var start: Dictionary = _role(ctx, "start.this")
	story["start"] = "start"
	if not story["points"].has("start"):
		story["points"]["start"] = [float(start.get("x", 0.0)), float(start.get("z", 0.0))]
	if not story["points"].has("start_heading"):
		story["start_heading"] = "start"
	else:
		story["start_heading"] = "start_heading"
	story["objective_group"] = String(def.get("objective", {}).get("group", "nest"))
	if not story["points"].has("extract"):
		var ex = _role(ctx, "exit.extract")
		if ex is Array:
			story["points"]["extract"] = ex  # (bingo: how far the flight is from getting out)
	if not story["points"].has("home"):
		story["points"]["home"] = story["points"]["start"]
	if not story["points"].has("line"):
		var ln = _role(ctx, "front.c")
		if ln is Array:
			story["points"]["line"] = ln  # (the after-action: how far the wing is from our side of the line)
	out["formations"] = forms
	out["allies"] = allies
	if defs != null:
		out["defences"] = _res(defs, ctx)
	if not pack_defs.is_empty():
		var od: Dictionary = out.get("defences", {}) if out.get("defences") is Dictionary else {}
		for pd in pack_defs:
			for key in ["positions", "lines"]:
				if pd.has(key):
					var l: Array = (od.get(key, []) as Array).duplicate()
					l.append_array(pd[key])
					od[key] = l
		out["defences"] = od
	_strain_compile(r, ctx, briefing, facts, out, evac, String((def["stages"] as Array)[0]["id"]))
	out["briefing"] = briefing + (_res(def.get("briefing_close", []), ctx) as Array)
	# THE THREAT ESTIMATE (a rolled grade's: scripts/sortie_grade.gd): Kuze's step after the opener, its fact briefed.
	var itl: Dictionary = (def.get("intel", {}).get("steps", {}) as Dictionary).get(String(r.get("intel", "")), {})
	if not itl.is_empty():
		var ist: Dictionary = _res({"line": String(itl["line"]), "title": "THREAT ESTIMATE", "cam": {"fit": ["role:front.c", "role:nest.sector"], "pad": 1500},
			"do": [{"t": "note", "id": "n_intel", "at": "role:nest.sector", "text": String(itl.get("note", "")), "dx": 120, "dy": 40, "col": "laser", "delay": 0.6}]}, ctx)
		(out["briefing"] as Array).insert(mini(1, (out["briefing"] as Array).size()), ist)
		facts.append({"en": String(itl["en"]), "ja": String(itl.get("ja", itl["en"])), "when": "brief", "stage": String((def["stages"] as Array)[0]["id"])})
	# A pack's "briefing_mute": the type's own briefing pieces it contradicts are left unspoken (the
	# step stays, silent, for its map and params): LASERJAGD's EXIT resupply briefs a supply convoy
	# and canisters, so the close's "No resupply. One tank, one load." (sj_b_fuel) isn't said after it.
	var mute := {}
	for e in packs:
		for ln in e[1].get("briefing_mute", []):
			mute[String(ln)] = true
	if not mute.is_empty():
		for st in out["briefing"]:
			if st is Dictionary and mute.has(String(st.get("line", ""))):
				st.erase("line")
				st["secs"] = maxf(float(st.get("secs", 0.0)), 3.0)
	_brief_variants(out["briefing"], int(r.get("seed", 0)))
	# (a type's own "params_over": {"<KEY>": "text"}: a pack's row worded for this type, LASERJAGD: HORDE's artillery and
	# BETA rows over LASERJAGD (NEW)'s packs', the Developer 2026-12-01)
	var pov: Dictionary = def.get("params_over", {})
	for pi in params.size():
		if pov.has(String(params[pi][0])):
			params[pi] = [params[pi][0], String(pov[String(params[pi][0])])]
	out["params"] = params
	if not hunt.is_empty():
		_hunt_brief(out["briefing"], hunt.get("block", {}))
	# The type's "clearings" for this zone (bare ground where the flight stands and holds: the coast's
	# hold behind the trench was in forest): each {"c": place, "off": [dx, dz], "r", "edge", "seed",
	# "stretch"} resolved to a mission clearing (main.gd: Terrain.apply_clearings, before the props).
	var cls: Array = (out.get("clearings", []) as Array).duplicate(true)
	for cl in def.get("clearings", {}).get(String(r["zone"]), []):
		var cd: Dictionary = _res(cl, ctx)
		var c = cd.get("c", null)
		if c is Dictionary and c.has("x"):
			c = [c["x"], c["z"]]
		if not (c is Array) or (c as Array).size() < 2 or c[0] is Array:
			push_error("sortie %s: a clearing on %s isn't on a place (%s)" % [type, r["zone"], str(cl.get("c", "-"))])
			continue
		var off: Array = cd.get("off", [0.0, 0.0])
		cd["c"] = [float(c[0]) + float(off[0]), float(c[1]) + float(off[1])]
		cd.erase("off")
		cls.append(cd)
	if not cls.is_empty():
		out["clearings"] = cls
	if not (ctx.get("air_alias", {}) as Dictionary).is_empty():
		# (the town's takes on the air too (Story: a sortie's story alias over the radio's): a line the game says
		# itself, scripts/evac.gd's "the square!", is the town's "the quay!" by sea)
		var sa: Dictionary = (story.get("alias", {}) as Dictionary).duplicate()
		for k in ctx["air_alias"]:
			sa[k] = ctx["air_alias"][k]
		story["alias"] = sa
	out["story"] = story
	var wx := String(r.get("subs", {}).get("weather", ""))
	if wx != "":
		out["weather"] = wx  # (the rolled sky; a briefed fact if the type names it: "weather_facts")
		var wf: Dictionary = def.get("weather_facts", {}).get(wx, {})
		if not wf.is_empty():
			var fd: Dictionary = wf.duplicate()
			fd["when"] = "brief"
			fd["stage"] = String((def["stages"] as Array)[0]["id"])
			facts.append(fd)
	out["sortie_roll"] = r.duplicate(true)
	out["sortie_facts"] = facts
	out["sortie_stages"] = []
	for e in packs:
		out["sortie_stages"].append({"stage": e[0], "variant": String(r["picks"].get(e[0], "")), "name": String(e[1].get("name", ""))})
	out["sortie_objective"] = def.get("objective", {})
	if def.has("abort_stages"):
		out["sortie_abort_stages"] = def["abort_stages"]
	out["sortie_knobs"] = knobs
	if not hunt.is_empty():
		out["hunt"] = hunt.get("block", {})  # (SEARCH AND DESTROY: scripts/sortie_hunt.gd)
		if not (hunt.get("forts", []) as Array).is_empty():
			out["forts"] = (out.get("forts", []) as Array) + (hunt["forts"] as Array)  # (THE CULL's Fort-class: _cull_layout)
	if def.has("captain"):
		# THE CAPTAIN'S WING: Capt. Kurenai flies with the flight (scripts/sortie_captain.gd): the type's
		# block (who, her lines, the recall), the grade's knobs over it (recall_at, warn_at, dmg_k).
		var capt: Dictionary = _res(def["captain"], ctx)
		for k in gs.get("captain", {}):
			capt[k] = gs["captain"][k]
		out["captain"] = capt
	if not evac.is_empty():
		evac["knobs"] = (gs.get("evac", knobs) as Dictionary).duplicate()  # (the grade's civ_k / time_k: scripts/evac.gd)
		# A town's own say at this grade over it (the TOWN pack's "evac": {"grade_knobs": {"B": {...}}}: Minato's
		# long walk to the quay at B is not A's): its keys over the grade's.
		var tk: Dictionary = (evac.get("grade_knobs", {}) as Dictionary).get(String(gs.get("id", "")), {})
		for k in tk:
			evac["knobs"][k] = tk[k]
		out["evac"] = evac
	if not gs.is_empty():
		# The DIFFICULTY on the record: the name ("OPERATION: LASERJAGD - A TIER": the debrief header,
		# the ticker, MISSION WATCH, the base's log) and the letter (sortie_tier: a future reward hook).
		out["sortie_tier"] = String(gs["id"])
		out["sortie_tier_desc"] = String(gs.get("desc", ""))
		var tn := String(def.get("tier_name", " - %s TIER")) % String(gs["id"])
		if SortieGrade.table(def).is_empty():
			out["name"] = String(out.get("name", type.to_upper())) + tn
			story["debrief_title"] = String(out["name"]).trim_prefix("OPERATION: ")  # (a death's debrief too: LASERJAGD - A TIER)
		else:
			# A ROLLED grade (scripts/sortie_grade.gd): nobody is told it before the debrief (the board, the ticker and the
			# log name it without the letter; Kuze briefs an estimate), the debrief names the grade that was flown.
			out["grade_rolled"] = true
			story["debrief_title"] = String(out.get("name", type.to_upper())).trim_prefix("OPERATION: ")  # (no TIER: the D-S rating is never shown, main.gd SHOW_GRADE)
		var hsp := SortieGrade.hardship_spec(def, r, gs)
		if not hsp.is_empty():
			out["hardship"] = hsp  # (the debrief's FINAL grade: main.gd _award_rewards, SortieGrade.final)
	out["haf"] = false
	if "--sortie-dump" in OS.get_cmdline_user_args():
		dump(out)
	return out


## SEARCH AND DESTROY (data/sorties/snd/, scripts/sortie_hunt.gd): the groups that leaked through the
## broken line, laid out from the zone's "snd" role table (breaches and their spawn areas, targets,
## roads, sectors, cut-offs: docs/sortie_modules.md "SEARCH AND DESTROY: what a zone must provide") and
## the knobs (the type's "hunt".knobs, each rolled pack's "hunt", the grade's "hunt" over them), seeded
## from the roll's seed: every machine lays out the same hunt. Returns {formations, allies, places
## (role:hunt.*), names ({road_name}...), block (the mission's "hunt": scripts/sortie_hunt.gd)}.
static func _hunt_layout(def: Dictionary, r: Dictionary, ctx: Dictionary, gs: Dictionary, packs: Array) -> Dictionary:
	if String(def["hunt"].get("mode", "")) == "cull":
		return _cull_layout(def, r, ctx, gs, packs)
	var sd: Dictionary = ctx["roles"].get("snd", {})
	if sd.is_empty():
		push_error("sortie %s: zone %s has no \"snd\" role table (SEARCH AND DESTROY: docs/sortie_modules.md)" % [def.get("id", "?"), ctx["zone"]])
		return {}
	var k: Dictionary = (def["hunt"].get("knobs", {}) as Dictionary).duplicate(true)
	for e in packs:
		for kk in e[1].get("hunt", {}):
			k[kk] = e[1]["hunt"][kk]
	for kk in gs.get("hunt", {}):
		k[kk] = gs["hunt"][kk]
	var rng := RandomNumberGenerator.new()
	rng.seed = int(r.get("seed", 1)) * 7919 + 4243
	var breaches: Array = sd.get("breaches", [])
	var tlist: Array = sd.get("targets", [])
	if breaches.is_empty() or tlist.is_empty():
		push_error("sortie: zone %s's snd table needs breaches and targets" % ctx["zone"])
		return {}
	var mix: Dictionary = k.get("mix", {"tank": 0.62, "warrior": 0.3, "grappler": 0.07, "destroyer": 0.01})
	var rep: Dictionary = k.get("rep", {})
	var srcs: Array = rep.get("srcs", ["army", "police", "seismic"])
	var forms: Array = []
	var gl: Array = []
	var used := {}
	# The groups loose at the start.
	var n := int(round(_hrr(rng, k.get("n", [2, 3]))))
	var unrep := int(k.get("unreported", 0))
	var bused := {}
	var st0 = _role(ctx, "start.this")
	var start_at := _v(st0) if (st0 is Dictionary and st0.has("x")) or st0 is Array else Vector2.INF
	var clear_r := float(k.get("start_clear", 1900.0))  # (none starts on top of the flight: found at once isn't a hunt)
	for i in n:
		var bi := rng.randi_range(0, breaches.size() - 1)
		if bused.has(bi) and bused.size() < breaches.size():
			for j in breaches.size():
				if not bused.has((bi + j) % breaches.size()):
					bi = (bi + j) % breaches.size()
					break
		var at := _hspawn(rng, breaches[bi])
		for tries in 8:
			if start_at == Vector2.INF or at.distance_to(start_at) >= clear_r:
				break
			bi = (bi + 1) % breaches.size() if tries % 2 == 1 else bi
			at = _hspawn(rng, breaches[bi])
		bused[bi] = true
		var ti := _htarget(rng, k, tlist, used, at, [])
		var tat := _v(tlist[ti]["at"])
		var on := at.lerp(tat, _hrr(rng, k.get("progress", [0.0, 0.25])))
		if start_at == Vector2.INF or on.distance_to(start_at) >= clear_r:
			at = on
		var big := i == 0 and bool(k.get("big", false))
		var cnt := int(round(_hrr(rng, k.get("size", [160, 220])) * float(k.get("size_k", 1.0)) * (1.5 if big else 1.0)))
		var mx: Dictionary = mix.duplicate()
		if big:
			mx = (k.get("big_mix", {"tank": 0.55, "warrior": 0.28, "grappler": 0.15, "destroyer": 0.02}) as Dictionary).duplicate()
		var name := "g%d" % i
		forms.append(_hform(name, at, cnt, mx, true))
		var reps: Array = [] if i >= n - unrep else _hreports(rng, rep, int(rep.get("n", 5)), rep.get("first_at", [5.0, 40.0]), srcs)
		gl.append({"group": name, "label": "BETA GROUP %d" % (i + 1), "kind": "main", "target": ti, "speed": snappedf(_hrr(rng, k.get("speed", [3.6, 4.6])), 0.01), "reports": reps,
			"breach": String(breaches[bi].get("id", str(bi)))})
	if bool(k.get("laser_group", false)) and int(k.get("lasers", 0)) > 0:
		# A small Laser-class group came through too (unreported: on nobody's ceiling until it's spotted or fires).
		var bi2 := rng.randi_range(0, breaches.size() - 1)
		var at2 := _hspawn(rng, breaches[bi2])
		for tries in 8:
			# (further off than LaserNet.SPOT_R from the start: a Laser-class group spotted from the pad isn't a hunt)
			if start_at == Vector2.INF or at2.distance_to(start_at) >= maxf(clear_r, 2900.0):
				break
			bi2 = (bi2 + 1) % breaches.size()
			at2 = _hspawn(rng, breaches[bi2])
		var ti2 := _htarget(rng, k, tlist, used, at2, ["road"])
		forms.append(_hform("lz", at2.lerp(_v(tlist[ti2]["at"]), 0.1), int(round(float(k.get("laser_screen", 80)) * float(k.get("size_k", 1.0)))), {"tank": 0.75, "warrior": 0.25}, false, int(k.get("lasers", 3))))
		gl.append({"group": "lz", "label": "LASER-CLASS GROUP", "kind": "main", "lasers": true, "target": ti2, "speed": snappedf(_hrr(rng, k.get("speed", [3.6, 4.6])) * 0.7, 0.01),
			"reports": _hreports(rng, rep, 2, k.get("lz_first_at", [120.0, 200.0]), ["seismic"]), "breach": String(breaches[bi2].get("id", str(bi2)))})
	# The twist's groups and places (asleep, hidden, out of play until the TWIST stage's cue).
	var places := {}
	var names := {}
	var allies: Array = []
	var twk := String(k.get("twist", "none"))
	var twist := {"kind": twk}
	var tsize := int(round(_hrr(rng, k.get("twist_size", [70, 110]))))
	match twk:
		"split", "leak":
			var nt := 1 if twk == "split" else 2
			for i in nt:
				var bi3 := rng.randi_range(0, breaches.size() - 1)
				var at3 := _hspawn(rng, breaches[bi3])
				var ti3 := _htarget(rng, k, tlist, used, at3, [])
				var tn := "t%d" % i
				forms.append(_hform(tn, at3, tsize, mix, true))
				var treps: Array = _hreports(rng, rep, 3, [15.0, 35.0], srcs) if twk == "leak" else [[3.0, "army", 900.0, 250.0, snappedf(rng.randf_range(0.0, TAU), 0.001)]]
				gl.append({"group": tn, "label": "BETA GROUP %d" % (gl.size() + 1), "kind": "twist", "target": ti3, "speed": snappedf(_hrr(rng, k.get("speed", [3.6, 4.6])), 0.01), "reports": treps})
			places["twist_at"] = _a(_hspawn(rng, breaches[0]))
		"convoy":
			var roads: Array = sd.get("roads", [])
			var road: Dictionary = roads[rng.randi_range(0, roads.size() - 1)] if not roads.is_empty() else {}
			var pts: Array = road.get("pts", [])
			if pts.size() >= 2:
				var mid := _v(pts[pts.size() / 2])
				var side := _v(road.get("threat", breaches[0]["at"]))
				var off := (side - mid).normalized() * 1400.0
				forms.append(_hform("t0", mid + off, tsize, mix, true))
				var tsp := snappedf(_hrr(rng, k.get("speed", [3.6, 4.6])) * 1.3, 0.01)
				gl.append({"group": "t0", "label": "BETA GROUP %d" % (gl.size() + 1), "kind": "twist", "vs": "convoy", "target": 0, "speed": tsp, "reports": []})
				# A second, smaller group that closes on the convoy later in the escort (the Developer 2026-10-19, report #14:
				# "this bus escort has gone on too long with nothing happening"): SortieHunt._escort brings it into play,
				# moved out to the convoy's flank. (No rng drawn: every other roll of the sortie stays as it was.)
				var q3 := _v(pts[mini(pts.size() - 1, (pts.size() * 3) / 4)])
				forms.append(_hform("t1", q3 + (side - q3).normalized() * 1500.0, int(round(tsize * 0.35)), mix, true))
				gl.append({"group": "t1", "label": "BETA GROUP %d" % (gl.size() + 1), "kind": "twist", "vs": "convoy", "late": true, "target": 0, "speed": snappedf(tsp * 1.1, 0.01), "reports": []})
				allies.append({"name": "sd_convoy", "type": "bus", "count": 2, "at": pts[0], "face": 180.0, "spacing": 30.0, "orders": "hold", "formation": "column"})
				allies.append({"name": "sd_convoy_trk", "type": "truck", "count": 1, "at": pts[0], "offset": [0.0, 75.0], "face": 180.0, "orders": "hold"})
				twist["route"] = pts
				twist["allies"] = ["sd_convoy", "sd_convoy_trk"]
				places["convoy_start"] = pts[0]
				places["convoy_mid"] = _a(mid)
				places["convoy_end"] = pts[pts.size() - 1]
				names["road_name"] = String(road.get("name", "THE ROAD"))
			else:
				push_error("sortie: zone %s's snd table can't fly the convoy twist (no \"roads\")" % ctx["zone"])
		"cutoff":
			var cos_: Array = sd.get("cutoffs", [])
			var co: Dictionary = cos_[rng.randi_range(0, cos_.size() - 1)] if not cos_.is_empty() else {}
			if not co.is_empty():
				var cat := _v(co["at"])
				var from := _v(co.get("from", breaches[0]["at"]))
				var at4 := cat + (from - cat).normalized() * 900.0
				var face := rad_to_deg(atan2(-(from - cat).x, -(from - cat).y))
				forms.append(_hform("t0", at4, tsize, mix, true))
				gl.append({"group": "t0", "label": "BETA GROUP %d" % (gl.size() + 1), "kind": "twist", "vs": "cutoff", "target": 0, "speed": snappedf(_hrr(rng, k.get("speed", [3.6, 4.6])), 0.01), "reports": []})
				allies.append({"name": "sd_cutoff", "type": "mbt", "count": 2, "at": co["at"], "face": face, "spacing": 40.0, "orders": "hold"})
				allies.append({"name": "sd_cutoff_ifv", "type": "ifv", "count": 2, "at": co["at"], "offset": [0.0, 60.0], "face": face, "spacing": 34.0, "orders": "hold"})
				twist["at"] = co["at"]
				twist["allies"] = ["sd_cutoff", "sd_cutoff_ifv"]
				places["cutoff"] = co["at"]
				names["cutoff_name"] = String(co.get("name", "THE CUT-OFF UNIT"))
			else:
				push_error("sortie: zone %s's snd table can't fly the cutoff twist (no \"cutoffs\")" % ctx["zone"])
	# The END: a divert (a group hitting a position behind the flight).
	var endk := String(k.get("end", "rtb"))
	if endk == "divert":
		var dvw := {}
		for i in tlist.size():
			if String(tlist[i].get("kind", "")) in ["guns", "depot", "farp", "post"]:
				dvw[str(i)] = 1.0
		if dvw.is_empty():
			for i in tlist.size():
				dvw[str(i)] = 1.0
		var dv := int(_weighted(rng, dvw))
		var dat := _v(tlist[dv]["at"])
		var a5 := rng.randf_range(0.0, TAU)
		var at5 := dat + Vector2(cos(a5), sin(a5)) * 1300.0
		forms.append(_hform("dv", at5, int(round(tsize * 1.2)), mix, true))
		gl.append({"group": "dv", "label": "BETA GROUP %d" % (gl.size() + 1), "kind": "divert", "target": dv, "speed": snappedf(_hrr(rng, k.get("speed", [3.6, 4.6])), 0.01), "reports": []})
		places["divert"] = tlist[dv]["at"]
		places["divert_from"] = _a(at5)
		names["divert_name"] = String(tlist[dv].get("name", "THE POSITION"))
	# Where the hunt starts looking (the start's transit heads there): the sector nearest the breaches' middle.
	var secs: Array = sd.get("sectors", [])
	var bc := Vector2.ZERO
	for b in breaches:
		bc += _v(b["at"])
	bc /= float(breaches.size())
	places["first"] = _a(bc)
	places["breach_mid"] = _a(bc)
	var bs := INF
	for sc in secs:
		if _v(sc["c"]).distance_to(bc) < bs:
			bs = _v(sc["c"]).distance_to(bc)
			places["first"] = _a(_v(sc["c"]))
	var kn := k.duplicate(true)
	if endk != "recall":
		kn.erase("recall_after")
	var block := {"seed": int(r.get("seed", 1)), "groups": gl, "targets": tlist.duplicate(true), "sectors": secs.duplicate(true), "knobs": kn, "twist": twist, "end": endk,
		"breaches": breaches.duplicate(true)}
	return {"formations": forms, "allies": allies, "places": places, "names": names, "block": block}


## The briefing's wording, varied per roll (docs/briefing_rewrite_1023.md): a step's line <id> has
## alternate takes <id>_v2, <id>_v3 in data/briefing_lines.json (the same facts, other words), and the
## roll's seed picks one per step (every machine the same), so a repeat sortie doesn't sound canned.
## Before flightify: an opener's flight take is then <id>_v2_<flight>.
static var _brief_ids := {}


static func _brief_variants(briefing: Array, seed: int) -> void:
	if _brief_ids.is_empty():
		for l in _json("res://data/briefing_lines.json").get("lines", []):
			_brief_ids[String(l.get("id", ""))] = true
	for st in briefing:
		if not st is Dictionary or not st.has("line"):
			continue
		var base := String(st["line"])
		var opts := [base]
		for v in [2, 3, 4]:
			if _brief_ids.has("%s_v%d" % [base, v]):
				opts.append("%s_v%d" % [base, v])
		if opts.size() > 1:
			st["line"] = opts[posmod(hash("%d:%s" % [seed, base]), opts.size())]


## SEARCH AND DESTROY's briefing map: a step's {"t": "hunt_breaches"} / {"t": "hunt_targets"} /
## {"t": "hunt_sectors"} becomes the zone's own marks (as many as its "snd" table has).
static func _hunt_brief(briefing: Array, block: Dictionary) -> void:
	for st in briefing:
		if not (st is Dictionary) or not st.has("do"):
			continue
		var out: Array = []
		for e in st["do"]:
			var t := String(e.get("t", "")) if e is Dictionary else ""
			var dl := float(e.get("delay", 0.0)) if e is Dictionary else 0.0
			if t == "hunt_breaches":
				for i in (block.get("breaches", []) as Array).size():
					var b: Dictionary = block["breaches"][i]
					out.append({"t": "mark", "id": "br%d" % i, "at": b["at"], "kind": "x", "label": "BREACH: %s" % String(b.get("name", "")), "col": "red", "delay": dl + 0.3 * i, "keep": true})
					var sp: Array = b.get("spawn", [])
					if not sp.is_empty():
						out.append({"t": "advance", "id": "bra%d" % i, "from": b["at"], "to": sp[0], "col": "red", "delay": dl + 0.3 * i + 0.4})
			elif t == "hunt_targets":
				for i in (block.get("targets", []) as Array).size():
					var tg: Dictionary = block["targets"][i]
					out.append({"t": "mark", "id": "tg%d" % i, "at": tg["at"], "kind": "cp", "label": String(tg.get("name", "")), "col": "amber", "delay": dl + 0.25 * i, "keep": true})
			elif t == "hunt_sectors":
				for i in (block.get("sectors", []) as Array).size():
					var sc: Dictionary = block["sectors"][i]
					out.append({"t": "area", "id": "sc%d" % i, "at": sc["c"], "r": float(sc.get("r", 1500.0)), "label": "SECTOR %s" % String(sc.get("name", "")), "col": "cyan", "delay": dl + 0.2 * i, "keep": true})
			else:
				out.append(e)
		st["do"] = out


## THE CULL (CULLING OPERATION, data/sorties/cull/, tools/sortie/gen_cull.py; the Developer 2026-11-20: "a search and
## destroy / culling operation ... longer than a laserjagd, but less intense ... You use the whole map, and go around
## finding swarms of beta to kill. Odd laserclass here and there with occasional larger clusters ... Fort class present,
## with a chance to drop laser class when you approach"): the packs, the Laser-class and the Fort-class laid out over the
## zone's "cull" spots (each a place a pack can stand: [x, z], "high": a ridge bench or a mesa top the Laser-class like),
## seeded (every machine the same). The packs stand where they are (no target: SortieHunt's cull mode), reported by the
## recon flights; the Laser-class stations and clusters are on nobody's map (a late seismic circle so the sweep finds them
## in the end); each Fort-class stands with a pack or on its own and may carry Laser-class it drops when a pilot comes near
## (StrainWatch "fort_drop": a lurking formation at its feet, its hunt group dormant till then). Returns the hunt's
## {formations, allies, places, names, block} plus "forts" (the mission's).
## THE STRIKE's "strike" knob merged key by key (its "horde" too) over what's there: the horde roll's {"horde_lasers", "deep"}
## used to replace the whole of it, the sortie's horde size and screen with it (the Developer's playtest 2026-11-22: "not exactly
## a horde"). Every other knob is replaced as before.
static func _strike_merge(k: Dictionary, kk: String, v: Variant) -> Variant:
	if kk != "strike" or not (v is Dictionary) or not (k.get(kk) is Dictionary):
		return v
	var out: Dictionary = (k[kk] as Dictionary).duplicate(true)
	for sk2 in v:
		if sk2 == "horde" and v[sk2] is Dictionary and out.get("horde") is Dictionary:
			var h: Dictionary = (out["horde"] as Dictionary).duplicate(true)
			h.merge(v[sk2], true)
			out["horde"] = h
		else:
			out[sk2] = v[sk2]
	return out


static func _cull_layout(def: Dictionary, r: Dictionary, ctx: Dictionary, gs: Dictionary, packs: Array) -> Dictionary:
	var cl: Dictionary = ctx["roles"].get("cull", {})
	var spots: Array = cl.get("spots", [])
	if spots.is_empty():
		push_error("sortie %s: zone %s has no \"cull\" role table (spots)" % [def.get("id", "?"), ctx["zone"]])
		return {}
	var k: Dictionary = (def["hunt"].get("knobs", {}) as Dictionary).duplicate(true)
	for e in packs:
		for kk in e[1].get("hunt", {}):
			k[kk] = _strike_merge(k, kk, e[1]["hunt"][kk])
	for kk in gs.get("hunt", {}):
		k[kk] = _strike_merge(k, kk, gs["hunt"][kk])
	k["cull"] = true
	var rng := RandomNumberGenerator.new()
	rng.seed = int(r.get("seed", 1)) * 6007 + 1777
	var st0 = _role(ctx, "start.this")
	var start_at := _v(st0) if (st0 is Dictionary and st0.has("x")) or st0 is Array else Vector2.ZERO
	var clear_r := float(k.get("start_clear", 3000.0))
	var gap := float(k.get("spacing", 2000.0))
	var jit := float(k.get("jitter", 250.0))
	# The spots in a seeded order, those too near the start left out.
	var order: Array = []
	# THE STRIKE (LASERJAGD BEHIND THE LINES: knobs "strike", the role table's "strike" block): the horde's ground kept clear of
	# the packs and the outer Laser-class (its own groups below)
	var sk: Dictionary = k.get("strike", {}) if k.get("strike", {}) is Dictionary else {}
	var stb: Dictionary = ctx["roles"].get("strike", {})
	var horde_at := _v(stb["horde"]) if not sk.is_empty() and stb.has("horde") else Vector2.INF
	var keep_out := float(sk.get("keep_out", 2600.0))
	for i in spots.size():
		if _v(spots[i]["at"]).distance_to(start_at) >= clear_r and (horde_at == Vector2.INF or _v(spots[i]["at"]).distance_to(horde_at) >= keep_out):
			order.append(i)
	for i in range(order.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var t = order[i]
		order[i] = order[j]
		order[j] = t
	var taken: Array = []  # (Vector2s: the spots used)
	var mix: Dictionary = k.get("mix", {"tank": 0.6, "warrior": 0.3, "grappler": 0.08, "destroyer": 0.02})
	var big_mix: Dictionary = k.get("big_mix", {"tank": 0.52, "warrior": 0.27, "grappler": 0.16, "destroyer": 0.05})
	var rep: Dictionary = k.get("rep", {})
	var forms: Array = []
	var gl: Array = []
	var pack_at: Array = []  # [Vector2, its index in gl]
	# THE PACKS.
	# (CULLING OPERATION v2: knobs "archetypes": THE HERDS instead of the packs: _cull_herds below)
	var arch: Dictionary = k.get("archetypes", {})
	var n := 0 if not arch.is_empty() else int(round(_hrr(rng, k.get("packs", [7, 8]))))
	var shown_n := int(ceil(n * float(rep.get("start_share", 1.0))))
	var later_t := _hrr(rng, rep.get("later_at", [150.0, 240.0]))
	for i in n:
		var si := _cull_pick(spots, order, taken, false, gap, false)
		if si < 0:
			break
		var at := _cull_near(rng, spots, si, jit)
		taken.append(_v(spots[si]["at"]))
		var big := rng.randf() < float(k.get("big", 0.2))
		var cnt := int(round(_hrr(rng, k.get("size", [80, 140])) * float(k.get("size_k", 1.0)) * (1.6 if big else 1.0)))
		var name := "p%d" % i
		forms.append(_hform(name, at, cnt, big_mix if big else mix, true))
		var rr := _hrr(rng, rep.get("r", [550.0, 750.0]))
		var t_rep := _hrr(rng, rep.get("first_at", [4.0, 25.0]))
		if i >= shown_n:
			t_rep = later_t  # (patchy recon: the rest come in as the recon flights pass, one by one)
			later_t += _hrr(rng, rep.get("later_every", [110.0, 200.0]))
		var reps: Array = [[snappedf(t_rep, 0.1), String(rep.get("src", "recon")), snappedf(rr, 1.0), snappedf(rr * float(rep.get("err_k", 0.35)) * rng.randf_range(0.2, 1.0), 1.0),
			snappedf(rng.randf_range(0.0, TAU), 0.001)]]
		gl.append({"group": name, "label": "PACK %d%s" % [i + 1, " (LARGE)" if big else ""], "kind": "main", "target": -1, "speed": 0.0, "reports": reps,
			"spot": String(spots[si].get("id", str(si))), "obj": horde_at == Vector2.INF})
		pack_at.append([at, gl.size() - 1])
	var herd_out := {}
	if not arch.is_empty():
		herd_out = _cull_herds(rng, k, cl, spots, order, taken, gap, jit, forms, gl, pack_at, rep, start_at)
	# THE LASER-CLASS: odd stations (one or two, a small screen) and clusters (a ceiling over that part of the map).
	var n_odd := int(round(_hrr(rng, k.get("odd", [2, 3]))))
	for i in n_odd:
		var si := _cull_pick(spots, order, taken, true, gap * 0.75, true)
		if si < 0:
			break
		taken.append(_v(spots[si]["at"]))
		var nm := "l%d" % i
		# ("laser_mix": THE STRIKE's Laser-class stand inside herds of LASERJAGD's make-up, the Developer's playtest 2026-11-22: "laserjagd
		# horde was perfect ... its just tons of tiny boring packs")
		var fo2 := _hform(nm, _cull_near(rng, spots, si, jit), int(round(_hrr(rng, k.get("odd_screen", [14, 26])) * (float(k.get("size_k", 1.0)) if k.has("laser_mix") else 1.0))),
			k.get("laser_mix", {"tank": 0.7, "warrior": 0.3}), false, int(round(_hrr(rng, k.get("odd_n", [1, 2])))))
		_screen_spread(k, fo2)
		if bool(k.get("lasers_known", false)):
			fo2.erase("unreported")  # (CULLING OPERATION v2: every Laser-class but a Fort-class's cargo on the map, the Developer 2026-11-22: "no laser ceiling on map")
		forms.append(fo2)
		gl.append({"group": nm, "label": "LASER-CLASS", "kind": "main", "lasers": true, "target": -1, "speed": 0.0, "reports": _cull_laser_rep(rng, k),
			"spot": String(spots[si].get("id", str(si))), "phase": 1})
	for i in int(k.get("clusters", 0)):
		var si := _cull_pick(spots, order, taken, true, gap, true)
		if si < 0:
			break
		taken.append(_v(spots[si]["at"]))
		var nm := "c%d" % i
		var f := _hform(nm, _cull_near(rng, spots, si, jit), int(round(_hrr(rng, k.get("cluster_screen", [50, 90])) * (float(k.get("size_k", 1.0)) if k.has("laser_mix") else 1.0))),
			k.get("laser_mix", {"tank": 0.65, "warrior": 0.3, "grappler": 0.05}), false,
			int(round(_hrr(rng, k.get("cluster_n", [5, 8])))))
		f["laser_spread"] = 70.0
		_screen_spread(k, f)
		if bool(k.get("lasers_known", false)):
			f.erase("unreported")
		forms.append(f)
		gl.append({"group": nm, "label": "LASER-CLASS CLUSTER", "kind": "main", "lasers": true, "target": -1, "speed": 0.0, "reports": _cull_laser_rep(rng, k),
			"spot": String(spots[si].get("id", str(si))), "phase": 1})
	# THE FORT-CLASS: most with a pack (just off it), the rest on a spot of their own; each may carry Laser-class.
	var forts: Array = []
	var nf := int(round(_hrr(rng, k.get("forts", [2, 3]))))
	var with_pack: Array = pack_at.duplicate()
	for i in nf:
		var at := Vector2.INF
		if not with_pack.is_empty() and rng.randf() < float(k.get("fort_with_pack", 0.65)):
			var pi := rng.randi_range(0, with_pack.size() - 1)
			var a := rng.randf_range(0.0, TAU)
			# ("fort_off": CULLING OPERATION v2 stands them 650-900 m off a herd, out past its spread: at 160-260 m the lead's ring went
			# through the stinger's reach and Taka-1 died 8 s into the first fight, the Developer's playtest 2026-11-22)
			var fo: Array = k.get("fort_off", [160.0, 260.0])
			at = (with_pack[pi][0] as Vector2) + Vector2(cos(a), sin(a)) * rng.randf_range(float(fo[0]), float(fo[1]))
			with_pack.remove_at(pi)
		else:
			var si := _cull_pick(spots, order, taken, false, gap * 0.75, false)
			if si >= 0:
				taken.append(_v(spots[si]["at"]))
				at = _cull_near(rng, spots, si, jit)
			elif not with_pack.is_empty():
				at = (with_pack[0][0] as Vector2) + Vector2(220.0, 0.0)
				with_pack.remove_at(0)
		if at == Vector2.INF:
			break
		var fe := {"x": snappedf(at.x, 1.0), "z": snappedf(at.y, 1.0), "wake_r": float(k.get("fort_wake", 1400.0))}
		if rng.randf() < float(k.get("fort_drop", 0.4)):
			var dn := "fd%d" % i
			forms.append({"group": dn, "at": [snappedf(at.x, 1.0), snappedf(at.y, 1.0)], "rx": 45.0, "rz": 45.0, "count": 0, "asleep": true, "lurk": true, "hidden": true,
				"drift": 0.0, "mix": {"tank": 1.0}, "lasers": int(round(_hrr(rng, k.get("drop_n", [2, 4])))), "laser_spread": 55.0, "unreported": true})
			fe["drop"] = dn
			gl.append({"group": dn, "label": "DROPPED LASER-CLASS", "kind": "drop", "lasers": true, "target": -1, "speed": 0.0, "reports": [], "fort": forts.size()})
		forts.append(fe)
	# THE STRIKE's HORDE: the concentration on its floor (standing, asleep till a pilot nears: not an objective, the bombers'
	# target) with its own Laser-class groups inside the mass (phase 2: hunted after THE RESUPPLY), each a small screen.
	var places := {}
	if horde_at != Vector2.INF:
		var hz: Dictionary = sk.get("horde", {})
		var hc := int(round(_hrr(rng, hz.get("count", [500, 650])) * float(k.get("size_k", 1.0))))
		var hrx := float(hz.get("rx", 650.0))
		var hrz := float(hz.get("rz", 420.0))
		# ("subs": THE MASSIVE HORDE, QUITE SPREAD OUT (the Developer 2026-11-22: "a massive horde but quite spread out"): the one group
		# laid as `subs` herds of `sub_rx` m scattered over the rx x rz floor (CULLING OPERATION's thin cells), not one tight blob)
		var hsubs := int(hz.get("subs", 1))
		var hmix: Dictionary = hz.get("mix", {"tank": 0.62, "warrior": 0.22, "grappler": 0.12, "destroyer": 0.04})
		var sub_at: Array = []
		if hsubs <= 1:
			forms.append({"group": "horde", "at": _a(horde_at), "rx": hrx, "rz": hrz, "count": hc, "asleep": true, "hidden": true, "drift": 0.0, "mix": hmix})
			sub_at.append(horde_at)
		else:
			var srx := float(hz.get("sub_rx", 240.0))
			var a1 := rng.randf_range(0.0, TAU)
			for j in hsubs:
				var at2 := horde_at
				if j > 0:
					# (a ring and an outer ring round the middle herd, each jittered: spread, never stacked)
					var n_in := (hsubs - 1) / 2
					var inner := j <= n_in
					var ring := 0.5 if inner else 0.95
					var idx := j - 1 if inner else j - 1 - n_in
					var cnt_r := n_in if inner else hsubs - 1 - n_in
					var ang := a1 + (0.0 if inner else PI / float(maxi(cnt_r, 1))) + TAU * (float(idx) + rng.randf_range(-0.2, 0.2)) / float(maxi(cnt_r, 1))
					at2 = horde_at + Vector2(cos(ang) * hrx * ring * rng.randf_range(0.8, 1.05), sin(ang) * hrz * ring * rng.randf_range(0.8, 1.05))
				var pc := int(round(float(hc) / float(hsubs) * rng.randf_range(0.8, 1.2)))
				forms.append({"group": "horde", "at": _a(at2), "rx": snappedf(srx * rng.randf_range(0.85, 1.15), 1.0), "rz": snappedf(srx * 0.75, 1.0), "count": pc,
					"asleep": true, "hidden": true, "drift": 0.0, "mix": hmix})
				sub_at.append(at2)
		gl.append({"group": "horde", "label": "THE HORDE", "kind": "main", "target": -1, "speed": 0.0, "obj": false, "phase": 2,
			"reports": [[4.0, "recon", snappedf(maxf(hrx, hrz) * 1.3, 1.0), 120.0, snappedf(rng.randf_range(0.0, TAU), 0.001)]]})
		var hn := int(round(_hrr(rng, sk.get("horde_lasers", [1, 1]))))
		for i in hn:
			var a := TAU * (float(i) + rng.randf_range(0.2, 0.8)) / float(maxi(hn, 1))
			var deep := rng.randf_range(0.25, 0.6) if i > 0 or rng.randf() < float(sk.get("deep", 0.0)) else rng.randf_range(0.55, 0.8)
			var at := horde_at + Vector2(cos(a) * hrx * deep, sin(a) * hrz * deep)
			if sub_at.size() > 1:
				# (spread: a Laser-class herd stands just off one of the horde's herds, the deep one the middle's)
				var sj := 0 if deep < 0.6 and i > 0 else 1 + (i + rng.randi_range(0, sub_at.size() - 2)) % (sub_at.size() - 1)
				var off := rng.randf_range(0.0, TAU)
				at = (sub_at[sj] as Vector2) + Vector2(cos(off), sin(off)) * rng.randf_range(120.0, 220.0)
			var nm := "h%d" % i
			var f := _hform(nm, at, int(round(_hrr(rng, sk.get("horde_screen", [30, 50])) * float(k.get("size_k", 1.0)))), k.get("laser_mix", {"tank": 0.7, "warrior": 0.25, "grappler": 0.05}), false,
				int(round(_hrr(rng, sk.get("horde_laser_n", [4, 6])))))
			f["laser_spread"] = 60.0
			_screen_spread(k, f)
			forms.append(f)
			gl.append({"group": nm, "label": "HORDE'S LASER-CLASS", "kind": "main", "lasers": true, "target": -1, "speed": 0.0, "phase": 2,
				"reports": [[6.0 + 4.0 * i, "recon", 380.0, 90.0, snappedf(rng.randf_range(0.0, TAU), 0.001)]]})
		places["horde"] = _a(horde_at)
	# Where the hunt starts (the start's transit heads there): the pack nearest the start (THE STRIKE: the Laser-class group
	# nearest it). The briefing's middle.
	var mid := Vector2.ZERO
	var best := INF
	if horde_at != Vector2.INF:
		pack_at = []
		for gi in gl.size():
			if bool(gl[gi].get("lasers", false)) and int(gl[gi].get("phase", 1)) == 1 and String(gl[gi].get("kind", "")) == "main":
				for f2 in forms:
					if String(f2["group"]) == String(gl[gi]["group"]):
						pack_at.append([_v(f2["at"]), gi])
	for pa in pack_at:
		mid += pa[0]
		if (pa[0] as Vector2).distance_to(start_at) < best:
			best = (pa[0] as Vector2).distance_to(start_at)
			places["first"] = _a(pa[0])
	if not pack_at.is_empty():
		mid /= float(pack_at.size())
	places["breach_mid"] = _a(mid)
	places["mid"] = _a(mid)
	# (tests, the debug scene cull_fort_drop: 1,200 m short of the first Fort-class carrying Laser-class, toward the start)
	var fd := mid
	for fe2 in forts:
		if fe2.has("drop") or fd == mid:
			fd = Vector2(float(fe2["x"]), float(fe2["z"]))
			if fe2.has("drop"):
				break
	places["fort_near"] = _a(fd + (start_at - fd).normalized() * 1200.0)
	var endk := String(k.get("end", "rtb"))
	var kn := k.duplicate(true)
	if endk != "recall":
		kn.erase("recall_after")
	if horde_at != Vector2.INF:
		kn["strike"] = true
	var block := {"seed": int(r.get("seed", 1)), "groups": gl, "targets": herd_out.get("targets", []), "sectors": (cl.get("sectors", []) as Array).duplicate(true), "knobs": kn,
		"twist": herd_out.get("twist", {"kind": "none"}), "end": endk, "breaches": [], "drops": (stb.get("drops", []) as Array).duplicate(true)}
	for pk in herd_out.get("places", {}):
		places[pk] = herd_out["places"][pk]
	return {"formations": forms, "allies": herd_out.get("allies", []), "places": places, "names": herd_out.get("names", {}), "block": block, "forts": forts}


## THE HERDS (CULLING OPERATION v2, the Developer 2026-11-22: "move to a huge herd, land in the middle with your TSF buds, blast
## apart the swarm, vary the make up so some packs are just tanks and grapplers, some are destroyer walls moving, some are mixed
## herds requiring more care, sometimes there are laser packs"; docs/missions/culling_op_v2.md). Knobs: "herds" [lo, hi], each an
## archetype ("archetypes": {kind: {label, size, subs, spread, mix, lasers, laser_spread, high, migrate, surge, rx0, rx_k, rx_max}})
## drawn from "arch_w" (a seeded deck: no repeat till every one's been drawn), laid out as `subs` formations of one group spread
## over `spread` m round a spot (BEACHHEAD's thin cells: MISSION_RULES 3.6), its Laser-class shared out over them; "migrate" (m/s)
## walks it round a route of other spots (its group's "route"). Then, with the role table's "firebase" (the army's guns in the
## basin: a hunt target, its allies placed): THE WALL ("wall": {chance, d, screen, speed, from, call_at}; one at most,
## MISSION_RULES 3.1) marching on it; and THE CUT-OFF ("cutoff": {chance, size, speed, at}: SND's cutoff twist at one of the
## table's "cutoffs", sprung "at" s into the hunt). Returns {allies, targets, twist, places, names}.
static func _cull_herds(rng: RandomNumberGenerator, k: Dictionary, cl: Dictionary, spots: Array, order: Array, taken: Array, gap: float, jit: float,
		forms: Array, gl: Array, pack_at: Array, rep: Dictionary, start_at: Vector2) -> Dictionary:
	var arch: Dictionary = k["archetypes"]
	var wts: Dictionary = k.get("arch_w", {})
	var out := {"allies": [], "targets": [], "twist": {"kind": "none"}, "places": {}, "names": {}}
	var n := int(round(_hrr(rng, k.get("herds", [4, 5]))))
	var shown_n := int(ceil(n * float(rep.get("start_share", 1.0))))
	var later_t := _hrr(rng, rep.get("later_at", [150.0, 240.0]))
	var used := {}
	for i in n:
		var w := {}
		for pass_ in 2:
			for ak in wts:
				if (pass_ == 1 or not used.has(ak)) and float(wts[ak]) > 0.0 and arch.has(ak):
					w[ak] = float(wts[ak])
			if not w.is_empty():
				break
			used.clear()
		if w.is_empty():
			break
		var kind := String(_weighted(rng, w))
		used[kind] = true
		var a: Dictionary = arch[kind]
		var si := _cull_pick(spots, order, taken, bool(a.get("high", false)), gap, false)
		if si < 0:
			break
		var c := _cull_near(rng, spots, si, jit)
		taken.append(_v(spots[si]["at"]))
		var cnt := int(round(_hrr(rng, a.get("size", [250, 350])) * float(k.get("size_k", 1.0))))
		var ns := maxi(1, int(round(_hrr(rng, a.get("subs", [2, 3])))))
		var nl := int(round(_hrr(rng, a.get("lasers", [0, 0]))))
		var spread := float(a.get("spread", 450.0))
		var name := "p%d" % i
		var parts: Array = []
		var tot := 0.0
		for j in ns:
			parts.append(rng.randf_range(0.7, 1.3))
			tot += float(parts[j])
		var left_l := nl
		var a0 := rng.randf_range(0.0, TAU)
		for j in ns:
			var pc := maxi(int(round(cnt * float(parts[j]) / tot)), 10)
			var ang := a0 + TAU * (float(j) + rng.randf_range(0.0, 0.7)) / float(ns)
			var rr := 0.0 if (j == 0 and ns > 2) else spread * sqrt(rng.randf_range(0.35, 1.0))
			var at := c + Vector2(cos(ang), sin(ang)) * rr
			var lj := int(ceil(float(left_l) / float(ns - j)))
			left_l -= lj
			var f := _hform(name, at, pc, a.get("mix", {"tank": 0.7, "grappler": 0.3}), true, lj)
			var frx := clampf(float(a.get("rx0", 90.0)) + pc * float(a.get("rx_k", 0.9)), 110.0, float(a.get("rx_max", 330.0)))
			f["rx"] = snappedf(frx, 1.0)
			f["rz"] = snappedf(frx * 0.72, 1.0)
			if lj > 0:
				f["laser_spread"] = float(a.get("laser_spread", 150.0))
				if bool(k.get("lasers_known", false)):
					f.erase("unreported")  # (in the recon pictures: their ceiling on the map from the start)
			forms.append(f)
		var rr2 := _hrr(rng, rep.get("r", [550.0, 750.0])) + spread * 0.5
		var t_rep := _hrr(rng, rep.get("first_at", [4.0, 25.0]))
		if i >= shown_n:
			t_rep = later_t
			later_t += _hrr(rng, rep.get("later_every", [110.0, 200.0]))
		var reps: Array = [[snappedf(t_rep, 0.1), String(rep.get("src", "recon")), snappedf(rr2, 1.0), snappedf(rr2 * float(rep.get("err_k", 0.35)) * rng.randf_range(0.2, 1.0), 1.0),
			snappedf(rng.randf_range(0.0, TAU), 0.001)]]
		var g := {"group": name, "label": String(a.get("label", "BETA HERD")), "kind": "main", "target": -1, "speed": 0.0, "reports": reps,
			"spot": String(spots[si].get("id", str(si))), "obj": bool(k.get("herd_obj", true)), "arch": kind, "lasers": nl > 0}
		if a.has("surge"):
			g["surge"] = float(a["surge"])
		if float(a.get("migrate", 0.0)) > 0.0:
			# (on the move: round a route of the nearest other spots, each 1.5 km+ on from the last, then back where it started)
			var route: Array = []
			var last := c
			for leg in int(a.get("legs", 3)):
				var bj := -1
				var bd := INF
				for sj in spots.size():
					var p := _v(spots[sj]["at"])
					if bool(spots[sj].get("lasers_only", false)) or p.distance_to(start_at) < 3000.0:
						continue
					var dd := p.distance_to(last)
					if dd < 1500.0 or dd >= bd:
						continue
					var dup := p.distance_to(c) < 1000.0
					for r0 in route:
						dup = dup or _v(r0).distance_to(p) < 1000.0
					if not dup:
						bj = sj
						bd = dd
				if bj < 0:
					break
				last = _v(spots[bj]["at"])
				route.append(_a(last))
			if not route.is_empty():
				route.append(_a(c))
				g["route"] = route
				g["speed"] = float(a["migrate"])
		gl.append(g)
		pack_at.append([c, gl.size() - 1])
	# THE FIREBASE: the army's guns in the basin (a hunt target: what THE WALL marches on), its guns shelling the herds it can reach.
	var fb: Dictionary = cl.get("firebase", {})
	if fb.is_empty():
		return out
	var fat := _v(fb["at"])
	var fface := float(fb.get("face", 0.0))
	out["targets"].append({"id": "firebase", "kind": "guns", "name": String(fb.get("name", "THE FIREBASE")), "name_ja": String(fb.get("name_ja", "")), "at": _a(fat),
		"r": float(fb.get("r", 350.0)), "pop": int(fb.get("pop", 60))})
	out["places"]["firebase"] = _a(fat)
	out["names"]["firebase_name"] = String(fb.get("name", "THE FIREBASE"))
	for e in fb.get("allies", []):
		var ae: Dictionary = (e as Dictionary).duplicate(true)
		ae["at"] = _a(fat)
		if not ae.has("face"):
			ae["face"] = fface
		out["allies"].append(ae)
	# THE WALL: one at most (MISSION_RULES 3.1), from a spot `from` m off the firebase, abreast, marching on it.
	var wl: Dictionary = k.get("wall", {})
	if not wl.is_empty() and rng.randf() < float(wl.get("chance", 0.0)):
		var band: Array = wl.get("from", [6000.0, 8500.0])
		var cands: Array = []
		for sj in spots.size():
			var p := _v(spots[sj]["at"])
			if bool(spots[sj].get("lasers_only", false)) or bool(spots[sj].get("high", false)):
				continue
			var dd := p.distance_to(fat)
			if dd < float(band[0]) or dd > float(band[1]):
				continue
			var clear := true
			for q in taken:
				clear = clear and p.distance_to(q) >= 1200.0
			if clear:
				cands.append(sj)
		if not cands.is_empty():
			var sj: int = cands[rng.randi_range(0, cands.size() - 1)]
			var wat := _v(spots[sj]["at"])
			taken.append(wat)
			var nd := int(round(_hrr(rng, wl.get("d", [28, 36]))))
			var nsc := int(round(_hrr(rng, wl.get("screen", [100, 140])) * float(k.get("size_k", 1.0))))
			var tc := nd + nsc
			forms.append({"group": "wall", "at": _a(wat), "rx": float(wl.get("rx", 620.0)), "rz": float(wl.get("rz", 80.0)), "count": tc, "asleep": true, "hidden": true, "drift": 0.0,
				"mix": {"destroyer": snappedf((float(nd) + 0.5) / float(tc), 0.0001), "tank": snappedf(1.0 - (float(nd) + 0.5) / float(tc), 0.0001)}})
			gl.append({"group": "wall", "label": "DESTROYER-CLASS WALL", "kind": "main", "target": 0, "speed": float(wl.get("speed", 6.5)), "reports": [], "obj": true,
				"arch": "wall", "wall": true, "call_at": snappedf(_hrr(rng, wl.get("call_at", [420.0, 600.0])), 0.1), "call_r": float(wl.get("call_r", 4500.0))})
			out["places"]["wall"] = _a(wat)
	# THE CUT-OFF: an army platoon pushed out into the basin, a herd closing on it (SND's "cutoff" twist), sprung mid-hunt.
	var ck: Dictionary = k.get("cutoff", {})
	var cos_: Array = cl.get("cutoffs", [])
	if not ck.is_empty() and not cos_.is_empty() and rng.randf() < float(ck.get("chance", 0.0)):
		var co: Dictionary = cos_[rng.randi_range(0, cos_.size() - 1)]
		var cat := _v(co["at"])
		var from := _v(co.get("from", [cat.x, cat.y - 1000.0]))
		var dirv := (from - cat).normalized()
		var face := rad_to_deg(atan2(-dirv.x, -dirv.y))
		var tsize := int(round(_hrr(rng, ck.get("size", [160, 220])) * float(k.get("size_k", 1.0))))
		var tat := cat + dirv * float(ck.get("start_d", 1300.0))
		var f2 := _hform("t0", tat, tsize, ck.get("mix", {"tank": 0.62, "grappler": 0.28, "warrior": 0.1}), true)
		f2["rx"] = 260.0
		f2["rz"] = 180.0
		forms.append(f2)
		gl.append({"group": "t0", "label": "THE HERD ON THE PLATOON", "kind": "twist", "vs": "cutoff", "target": -1, "speed": float(ck.get("speed", 5.0)), "reports": [], "obj": true, "arch": "cutoff"})
		for e in ck.get("allies", [{"name": "cl_cutoff", "type": "a6", "count": 2, "spacing": 70.0, "orders": "hold"}]):
			var ae: Dictionary = (e as Dictionary).duplicate(true)
			ae["at"] = _a(cat)
			ae["face"] = face
			out["allies"].append(ae)
		out["twist"] = {"kind": "cutoff", "allies": (ck.get("allies", [{"name": "cl_cutoff"}]) as Array).map(func(e): return String(e["name"])), "at": _a(cat),
			"at_t": snappedf(_hrr(rng, ck.get("at", [480.0, 780.0])), 0.1)}
		out["places"]["cutoff"] = _a(cat)
		out["names"]["cutoff_name"] = String(co.get("name", "THE PLATOON"))
	return out


## THE CULL: the next spot in the seeded order at least min_gap from every one taken (high ones first if asked; then any;
## then half the gap; "lasers_only" spots only for a Laser-class group). -1: none left. Takes it out of the order.
static func _cull_pick(spots: Array, order: Array, taken: Array, prefer_high: bool, min_gap: float, lasers: bool) -> int:
	for pass_ in 3:
		for oi in order:
			if pass_ == 0 and prefer_high and not bool(spots[oi].get("high", false)):
				continue
			if not lasers and bool(spots[oi].get("lasers_only", false)):
				continue
			var p := _v(spots[oi]["at"])
			var ok := true
			for q in taken:
				if p.distance_to(q) < (min_gap if pass_ < 2 else min_gap * 0.5):
					ok = false
					break
			if ok:
				order.erase(oi)
				return int(oi)
	return -1


static func _cull_near(rng: RandomNumberGenerator, spots: Array, si: int, jit: float) -> Vector2:
	var j := float(spots[si].get("jit", jit))
	return _v(spots[si]["at"]) + Vector2(rng.randf_range(-j, j), rng.randf_range(-j, j))


## A Laser-class group's one circle: a seismic contact, late and rough (the sweep finds it in the end).
static func _cull_laser_rep(rng: RandomNumberGenerator, k: Dictionary) -> Array:
	var lr := _hrr(rng, k.get("laser_rep_r", [1100.0, 1400.0]))
	return [[snappedf(_hrr(rng, k.get("laser_rep_at", [360.0, 720.0])), 0.1), "seismic", snappedf(lr, 1.0), snappedf(lr * 0.45 * rng.randf_range(0.2, 1.0), 1.0),
		snappedf(rng.randf_range(0.0, TAU), 0.001)]]


static func _hrr(rng: RandomNumberGenerator, a) -> float:
	return rng.randf_range(float(a[0]), float(a[1])) if a is Array else float(a)


static func _hspawn(rng: RandomNumberGenerator, b: Dictionary) -> Vector2:
	var sp: Array = b.get("spawn", [b["at"]])
	var c := _v(sp[rng.randi_range(0, sp.size() - 1)])
	return c + Vector2(rng.randf_range(-220, 220), rng.randf_range(-220, 220))


## A target for a group from `from`: weighted by kind ("target_w"), far enough to walk to ("min_walk" ..
## "max_walk" m), one already taken only if it must be.
static func _htarget(rng: RandomNumberGenerator, k: Dictionary, tlist: Array, used: Dictionary, from: Vector2, avoid_kinds: Array) -> int:
	var tw: Dictionary = k.get("target_w", {"town": 3.0, "road": 2.0, "depot": 2.0, "guns": 1.5, "farp": 1.5, "post": 1.0})
	var w := {}
	for i in tlist.size():
		var t: Dictionary = tlist[i]
		if String(t.get("kind", "town")) in avoid_kinds:
			continue
		var d := from.distance_to(_v(t["at"]))
		if d < float(k.get("min_walk", 1800.0)) or d > float(k.get("max_walk", 9000.0)):
			continue
		var wt := float(tw.get(String(t.get("kind", "town")), 1.0))
		if used.has(i):
			wt *= 0.2
		w[str(i)] = wt
	if w.is_empty():
		for i in tlist.size():
			w[str(i)] = 1.0
	var ti := int(_weighted(rng, w))
	used[ti] = true
	return ti


static func _hreports(rng: RandomNumberGenerator, rep: Dictionary, n: int, first_at, srcs_: Array) -> Array:
	var out := []
	var t := _hrr(rng, first_at)
	var rad := float(rep.get("first_r", 1200.0))
	for i in n:
		var src := String(srcs_[rng.randi_range(0, srcs_.size() - 1)])
		var errd := rad * float(rep.get("err_k", 0.5)) * rng.randf_range(0.3, 1.0)
		out.append([snappedf(t, 0.1), src, snappedf(rad, 1.0), snappedf(errd, 1.0), snappedf(rng.randf_range(0.0, TAU), 0.001)])
		t += float(rep.get("every", 90.0)) * rng.randf_range(0.8, 1.25)
		rad = maxf(rad * float(rep.get("shrink", 0.72)), float(rep.get("min_r", 450.0)))
	return out


## THE STRIKE's Laser-class herds laid out as LASERJAGD: HORDE's (the Developer 2026-11-23: "No boring small packs", "a pack of 100
## isnt even worth putting in the game"): knobs "screen_rx" [rx0, rx_k, rx_max] spreads a big screen over the ground as CULL's herds
## are spread (not _hform's 200 m cap), "screen_laser_spread" its Laser-class through it rather than in a knot in the middle.
static func _screen_spread(k: Dictionary, f: Dictionary) -> void:
	var sr: Array = k.get("screen_rx", [])
	if sr.size() >= 3:
		var frx := clampf(float(sr[0]) + int(f["count"]) * float(sr[1]), 110.0, float(sr[2]))
		f["rx"] = snappedf(frx, 1.0)
		f["rz"] = snappedf(frx * 0.72, 1.0)
	if k.has("screen_laser_spread") and f.has("lasers"):
		f["laser_spread"] = float(k["screen_laser_spread"])


static func _hform(name: String, at: Vector2, count: int, mx: Dictionary, asleep: bool, lasers := 0) -> Dictionary:
	var rx := clampf(60.0 + count * 0.55, 70.0, 200.0)
	var f := {"group": name, "at": [snappedf(at.x, 1.0), snappedf(at.y, 1.0)], "rx": rx, "rz": rx * 0.8, "count": count, "asleep": asleep, "hidden": true, "drift": 0.0, "mix": mx.duplicate()}
	if lasers > 0:
		f["lasers"] = lasers
		f["laser_spread"] = 45.0
		f["unreported"] = true
	return f


## The BETA wave as a broad front (the Developer, 2026-10-10: "Beta should be in a large horizontal
## formation, you punch through one part of it"). Each crossing wave of the groups listed (the push
## stage's waves, tuned per grade: they stay exactly as they were) becomes the part the flight
## punches through of a rank of the front: flanking segments either side of it out to "half_w" m
## along the line (across the zone's front_dir), "rz" m deep. The flanks are the swarm's mass drawn
## where they stand (the same instances, the shader's idle animation) but DORMANT: "asleep" and
## "shown", never simulated, stepped, indexed or networked, so a kilometres-wide front costs next
## to nothing (performance first). Each segment is promoted to real BETA (woken, host-authoritative,
## clients told: Swarm._line_watch) when any pilot comes within Swarm.LINE_WAKE_R of it, long before
## its creatures could break off (ACTIVE_R): a pilot who strays into them fights them, no shortcut.
## They're laid clear of every way the flight is sent ("gap" m either side of where any lead route
## crosses the rank), so flying the route never brings them within a pilot's reach and the crossing's
## difficulty is what it was (the segments either side of the gap wake as the flight passes, the
## rest stay dormant). The crossing waves are "shown" too: drawn in the line before they wake. Each rank's flanks are one group,
## "<group>_line" (the bombers' carpet: Bombing.start_carpet); out["wave_line"] lists the ranks.
static func _wave_line(wl: Dictionary, forms: Array, story: Dictionary, ctx: Dictionary, out: Dictionary) -> void:
	var fd = _role(ctx, "front.front_dir")
	var fwd := Vector2(0, -1)
	if fd is Array and (fd as Array).size() >= 2:
		fwd = Vector2(float(fd[0]), float(fd[1])).normalized()
	var right := Vector2(-fwd.y, fwd.x)
	var half_w := float(wl.get("half_w", 2600.0))
	var gap := float(wl.get("gap", 700.0))
	var seg_w := float(wl.get("seg_w", 800.0))
	var depth := float(wl.get("rz", 95.0))
	var dens := float(wl.get("per_km", 170.0))  # BETA per km of the line
	var mix: Dictionary = wl.get("mix", {"tank": 0.66, "warrior": 0.27, "grappler": 0.07})
	var want: Array = wl.get("groups", [])
	var dormant := not ("--line-awake" in OS.get_cmdline_user_args())  # (--line-awake: A/B, the flanks simulated as before 2026-10-11)
	# Every place the flight is sent, in beat order: the lead's via / to (and the protected holds).
	var path: Array = []
	for b in story["beats"]:
		var l = b.get("lead", null)
		if not (l is Dictionary):
			continue
		for v in l.get("via", []):
			if v is Array and (v as Array).size() >= 2 and not (v[0] is Array):
				path.append(Vector2(float(v[0]), float(v[1])))
		var t = l.get("to", null)
		if t is Array and (t as Array).size() >= 2 and not (t[0] is Array):
			path.append(Vector2(float(t[0]), float(t[1])))
	var paths: Array = [path]
	var owp: Array = []  # (THE OTHER FLIGHT's route, a way of its own: its own waves are its crossing)
	for q in story.get("other_wing", {}).get("path", []):
		owp.append(Vector2(float(q[0]), float(q[1])))
	if owp.size() >= 2:
		paths.append(owp)
	var holds: Array = []
	for rp in wl.get("keep_clear", []):
		var q = _res(rp, ctx)
		if q is Array and (q as Array).size() >= 2 and not (q[0] is Array):
			holds.append(Vector2(float(q[0]), float(q[1])))
	var ranks: Array = []
	var add: Array = []
	# ("rank_at": the carpet's ranks at these places, no standing flanks (LASERJAGD (NEW): the waves are the director's))
	for rp in wl.get("rank_at", []):
		var q = _res(rp, ctx)
		if q is Array and (q as Array).size() >= 2 and not (q[0] is Array):
			ranks.append({"group": "", "line": "", "c": [float(q[0]), float(q[1])], "rz": depth})
	for f in (forms if not wl.has("rank_at") else []):
		var g := String(f.get("group", ""))
		if not (g in want):
			continue
		var at = f.get("at", null)
		if not (at is Array):
			continue
		f["shown"] = true  # (in the line before it wakes)
		var c := Vector2(float(at[0]), float(at[1]))
		# Where the flight's ways cross this rank (u along the line), and the wave's own place.
		var cuts: Array = [[-gap, gap]]
		for leg in _legs(paths):
			var a: Vector2 = leg[0]
			var bq: Vector2 = leg[1]
			var sa := (a - c).dot(fwd)
			var sb := (bq - c).dot(fwd)
			var band := depth + 250.0
			if (sa > band and sb > band) or (sa < -band and sb < -band):
				continue
			var ua := (a - c).dot(right)
			var ub := (bq - c).dot(right)
			if absf(sb - sa) < 1.0:
				cuts.append([minf(ua, ub) - gap, maxf(ua, ub) + gap])  # (along the rank: all of it)
				continue
			var k0 := clampf((-band - sa) / (sb - sa), 0.0, 1.0)
			var k1 := clampf((band - sa) / (sb - sa), 0.0, 1.0)
			var u0 := lerpf(ua, ub, k0)
			var u1 := lerpf(ua, ub, k1)
			cuts.append([minf(u0, u1) - gap, maxf(u0, u1) + gap])
		for h: Vector2 in holds:
			if absf((h - c).dot(fwd)) < depth + gap:
				var uh := (h - c).dot(right)
				cuts.append([uh - gap, uh + gap])
		# The free stretches of [-half_w, half_w], cut into segments.
		cuts.sort_custom(func(x, y): return float(x[0]) < float(y[0]))
		var free: Array = []
		var u := -half_w
		for ct in cuts:
			if float(ct[0]) > u:
				free.append([u, minf(float(ct[0]), half_w)])
			u = maxf(u, float(ct[1]))
			if u >= half_w:
				break
		if u < half_w:
			free.append([u, half_w])
		var lg := g + "_line"
		var n_seg := 0
		for fr in free:
			var w := float(fr[1]) - float(fr[0])
			if w < 200.0:
				continue
			var n := maxi(1, ceili(w / seg_w))
			var sw := w / n
			for i in n:
				var um := float(fr[0]) + sw * (i + 0.5)
				var p := c + right * um
				var hx := absf(right.x) * sw * 0.5 + absf(fwd.x) * depth
				var hz := absf(right.y) * sw * 0.5 + absf(fwd.y) * depth
				add.append({"group": lg, "at": [snappedf(p.x, 1.0), snappedf(p.y, 1.0)], "rx": snappedf(hx, 1.0), "rz": snappedf(hz, 1.0),
					"count": maxi(20, roundi(dens * sw / 1000.0)), "drift": 0.0, "line": true, "asleep": dormant, "shown": true, "mix": mix.duplicate()})
				n_seg += 1
		if n_seg > 0:
			ranks.append({"group": g, "line": lg, "c": [c.x, c.y], "rz": float(f.get("rz", depth))})
	forms.append_array(add)
	out["wave_line"] = {"ranks": ranks, "dir": [fwd.x, fwd.y], "half_w": half_w, "keep": holds.map(func(h): return [h.x, h.y]),
		"carpet_after": float(wl.get("carpet_after", 12.0))}
	# The payoff (the Developer 2026-10-19: "the ENTIRE valley north of the extraction point gets carpet-
	# bombed"): rows every "valley_gap" m from the extraction point up the valley to the far side of the
	# search sector, the carpet walking up them (Bombing.start_carpet "valley"); "safe": the extraction point,
	# beyond which the end sweep takes everything and a pilot caught there is hurt.
	var ex = _role(ctx, "exit.extract")
	var sec: Dictionary = (ctx["roles"] as Dictionary).get("search_sector", {})
	if ex is Array and sec.has("c") and float(wl.get("valley_gap", 0.0)) > 0.0:
		var a := Vector2(float(ex[0]), float(ex[1]))
		var b := Vector2(float(sec["c"][0]), float(sec["c"][1])) + fwd * float(sec.get("r", 2000.0)) * 0.5
		var span := (b - a).dot(fwd)
		var nrow := maxi(1, ceili(span / float(wl["valley_gap"])))
		var rows: Array = []
		for k in nrow:
			var q := a.lerp(b, (k + 0.5) / nrow)
			rows.append({"c": [snappedf(q.x, 1.0), snappedf(q.y, 1.0)], "rz": 200.0})
		out["wave_line"]["valley"] = rows
		out["wave_line"]["safe"] = [float(ex[0]), float(ex[1])]
		out["wave_line"]["toward"] = true


## THE DESTROYER BUDGET (the Developer 2026-10-25, LASERJAGD on the coast at A: "there are FAR TOO MANY DESTROYERS
## by an insane margin. A destroyer charge as a large wave can be there, but not EVERY single wave"; "a normal wave
## has only a HANDFUL of Destroyer-class: roughly 2-5"; holding the line "there is no line, because it's totally
## swarmed by a gazillion destroyers"). One shared rule over every compiled sortie's formations (every type, every
## module, the grade's knobs and groups already applied), per WAVE (a group: its formations together):
##   * a wave brings a handful of Destroyer-class: at most the grade's (D_BUDGET "wave": D 2, C 3, B 4, A 5, S 5),
##     each wave its own number from two under that up to it (some waves lighter than others);
##     each one it had over that comes back as D_SHIFT smaller BETA (Tank-class, Soldier-class, a few
##     Grappler-class), so the wave keeps its weight: more to shoot, a line still there to hold;
##   * a CHARGE (a wave built as one: its Destroyer-class share D_CHARGE_SHARE or more: THE CAPTAIN'S WING's
##     charge / charge2, REFUGEE's charge / last charge / the bridge) is the sortie's set-piece: at most ONE a
##     sortie (the first in stage order), kept a wall on the grade's odds ("charge_odds"), at most "charge_max"
##     strong (marked "d_charge": the census reads it); otherwise it's a wave like the rest;
##   * no charge rolled: on the grade's "promote" odds one wave the type lists as fit for it (its "d_budget"
##     "wall_groups": LASERJAGD's crossing waves and line assaults, never a hold wave or the nest) keeps what
##     it was built with (up to "charge_max"): the occasional wall at the high grades.
## A grade's "d_budget" ({"wave", "charge_odds", "charge_max", "promote"}) overrides the table. Seeded: every
## machine compiles the same numbers (no wire change). tools/sortie/destroyer_census.gd holds it (DESTROYER CENSUS).
const D_BUDGET := {
	"D": {"wave": 2, "charge_odds": 0.1, "charge_max": 10, "promote": 0.0},
	"C": {"wave": 3, "charge_odds": 0.2, "charge_max": 14, "promote": 0.0},
	"B": {"wave": 4, "charge_odds": 0.4, "charge_max": 18, "promote": 0.1},
	"A": {"wave": 5, "charge_odds": 0.6, "charge_max": 24, "promote": 0.25},
	"S": {"wave": 5, "charge_odds": 0.75, "charge_max": 28, "promote": 0.4}}
const D_CHARGE_SHARE := 0.15
const D_SHIFT := 2.0  # smaller BETA in place of each Destroyer-class over the handful
const D_SHIFT_MIX := {"tank": 0.55, "warrior": 0.3, "grappler": 0.15}


## (`own`: groups whose Destroyer-class are someone else's exact numbers, THE WAVE DIRECTOR's pool: left alone; one of
## them over the handful is its set-piece, marked so, and the budget then picks none of its own.)
static func _destroyer_budget(def: Dictionary, r: Dictionary, gs: Dictionary, forms: Array, out: Dictionary, own: Array = []) -> void:
	var gid := String(gs.get("id", r.get("grade", "B")))
	var bt: Dictionary = (D_BUDGET.get(gid, D_BUDGET["B"]) as Dictionary).duplicate()
	for k in gs.get("d_budget", {}):
		bt[k] = gs["d_budget"][k]
	var cap := int(bt["wave"])
	var rng := RandomNumberGenerator.new()
	rng.seed = int(r.get("seed", 1)) * 7919 + 9001  # (its own stream: the roll's other draws untouched)
	# The waves, in stage order: each one's formations and Destroyer-class.
	var order: Array = []
	var by := {}
	var has_own_piece := false
	# (a type's d_budget "exempt": groups whose Destroyer-class aren't budgeted at all: LASERJAGD (NEW)'s Laser-class
	# herds at 10 %, the Developer 2026-10-29, "go with my ratio, I will tune after playtesting")
	var exempt: Array = def.get("d_budget", {}).get("exempt", [])
	for i in forms.size():
		var f: Dictionary = forms[i]
		if not f.has("mix") or not f.has("count"):
			continue
		var g := String(f.get("group", ""))
		if g == "":
			g = "#%d" % i
		if exempt.has(g):
			continue
		if own.has(g):
			if _d_of(f) > cap:
				f["d_charge"] = true
				has_own_piece = true
			continue
		if not by.has(g):
			by[g] = {"forms": [], "d": 0, "n": 0}
			order.append(g)
		by[g]["forms"].append(f)
		by[g]["d"] += _d_of(f)
		by[g]["n"] += int(f["count"])
	var piece := ""
	var piece_odds := 2.0 if has_own_piece else rng.randf()
	var promote_odds := 2.0 if has_own_piece else rng.randf()
	for g in order:
		var w: Dictionary = by[g]
		if int(w["d"]) > cap and float(w["d"]) >= D_CHARGE_SHARE * float(w["n"]):
			if piece_odds < float(bt["charge_odds"]):
				piece = g
			break  # (the first charge decides: the set-piece, or no wall at all)
	if piece == "" and promote_odds < float(bt["promote"]):
		var fit: Array = []
		for g in def.get("d_budget", {}).get("wall_groups", []):
			if by.has(String(g)) and int(by[String(g)]["d"]) > cap * 2:
				fit.append(String(g))
		if not fit.is_empty():
			piece = String(fit[rng.randi_range(0, fit.size() - 1)])
	for g in order:
		var w: Dictionary = by[g]
		var want := mini(int(w["d"]), int(bt["charge_max"]) if g == piece else rng.randi_range(maxi(cap - 2, 1), cap))
		if g == piece:
			for f in w["forms"]:
				f["d_charge"] = true
		if int(w["d"]) <= want:
			continue
		# Shared out over the wave's formations by what each had (the largest remainders first).
		var share: Array = []
		var left := want
		for f in w["forms"]:
			var q := float(_d_of(f)) * want / float(w["d"])
			share.append([int(q), q - int(q), f])
			left -= int(q)
		share.sort_custom(func(a, b): return a[1] > b[1])
		for s in share:
			if left <= 0:
				break
			if int(s[0]) < _d_of(s[2]):
				s[0] = int(s[0]) + 1
				left -= 1
		for s in share:
			_d_set(s[2], int(s[0]))
	out["d_budget"] = {"wave": cap, "set_piece": piece}


## A formation's Destroyer-class as the swarm builds it (Swarm: int(count x share) of each kind).
static func _d_of(f: Dictionary) -> int:
	return int(int(f.get("count", 0)) * float((f.get("mix", {}) as Dictionary).get("destroyer", 0.0)))


## Down to nd Destroyer-class; each one less comes back as D_SHIFT smaller BETA (D_SHIFT_MIX), the others' numbers kept.
static func _d_set(f: Dictionary, nd: int) -> void:
	var n0 := int(f["count"])
	var gone := float(_d_of(f) - nd)
	if gone <= 0.0:
		return
	var mx: Dictionary = f["mix"]
	var cnt := {}
	for k in mx:
		cnt[k] = float(n0) * float(mx[k])
	for k in D_SHIFT_MIX:
		cnt[k] = float(cnt.get(k, 0.0)) + gone * D_SHIFT * float(D_SHIFT_MIX[k])
	var n1 := n0 + roundi(gone * (D_SHIFT - 1.0))
	var nm := {}
	for k in cnt:
		if k != "destroyer":
			nm[k] = snappedf(float(cnt[k]) / n1, 0.0001)
	nm["destroyer"] = (float(nd) + 0.5) / n1 if nd > 0 else 0.0  # (+0.5: int(count x share) comes out at nd)
	f["count"] = n1
	f["mix"] = nm


## THE SUPPLY CONVOY'S AMBUSH (the Developer 2026-10-25: "why does the convoy ALWAYS get ambushed by Grapplers"):
## every resupply pack had one fixed ambush, the same 60-strong pack (15 % Grappler-class) sent at the trucks
## every time they were 40 % up the road, from the same spot (resupply.gd _ambush_tick fires whenever the config
## has one). Now it's rolled per sortie (seeded: every machine the same):
##   * whether there is one at all: the grade's "convoy_ambush" odds (CONVOY_AMBUSH: D 12 % .. S 50 %); none and
##     the convoy gets through unless the fight itself (the hold waves) finds the road;
##   * what: a make-up drawn from AMBUSH_KINDS (leakers, a Soldier-class pack, a few Grappler-class with an
##     escort, the old mixed pack, at A and S one Destroyer-class that broke through with its runners);
##   * where: BETA that slipped through the line, so out on the FRONT's side of the road (front.front_dir), off a
##     stretch rolled between 30 % and 70 % of the way in, lying up 280-460 m off it, sprung when the trucks are a
##     fifth of the road short of it. The pack's spot, its make-up and the config's "at" / "kind" written over the module's.
const CONVOY_AMBUSH := {"D": 0.12, "C": 0.2, "B": 0.3, "A": 0.4, "S": 0.5}
const AMBUSH_KINDS := [
	{"kind": "leakers", "w": 4.0, "n": [28, 42], "mix": {"tank": 0.6, "warrior": 0.4}},
	{"kind": "soldiers", "w": 2.0, "n": [22, 34], "mix": {"tank": 0.25, "warrior": 0.75}},
	{"kind": "grapplers", "w": 1.5, "n": [22, 30], "mix": {"tank": 0.55, "warrior": 0.33, "grappler": 0.12}},
	{"kind": "mixed", "w": 1.0, "n": [45, 60], "mix": {"tank": 0.45, "warrior": 0.42, "grappler": 0.13}},
	{"kind": "breakthrough", "w": 1.0, "n": [14, 18], "mix": {"tank": 0.5, "warrior": 0.42, "destroyer": 0.07}, "min": "A"}]


static func _convoy_ambush(out: Dictionary, forms: Array, r: Dictionary, gs: Dictionary, ctx: Dictionary) -> void:
	var cv: Dictionary = (out.get("resupply", {}) as Dictionary).get("convoy", {})
	var am: Dictionary = cv.get("ambush", {})
	if am.is_empty():
		return
	var grp := String(am.get("group", ""))
	var gid := String(gs.get("id", r.get("grade", "B")))
	var rng := RandomNumberGenerator.new()
	rng.seed = int(r.get("seed", 1)) * 7919 + 6113  # (its own stream)
	var odds := float(gs.get("convoy_ambush", CONVOY_AMBUSH.get(gid, 0.3)))
	var mine: Array = forms.filter(func(f): return String(f.get("group", "")) == grp)
	if "--convoy-ambush" in OS.get_cmdline_user_args():
		odds = 1.0  # (tests: the ambush every time)
	if rng.randf() >= odds or mine.is_empty():
		cv.erase("ambush")
		for f in mine:
			forms.erase(f)
		return
	var tw := 0.0
	var pool: Array = []
	for k in AMBUSH_KINDS:
		if k.has("min") and "DCBAS".find(gid) < "DCBAS".find(String(k["min"])):
			continue
		pool.append(k)
		tw += float(k["w"])
	var pick: Dictionary = pool[0]
	var x := rng.randf() * tw
	for k in pool:
		x -= float(k["w"])
		if x <= 0.0:
			pick = k
			break
	# Where: off a stretch of the road, on the front's side (where they came through the line).
	var s := rng.randf_range(0.3, 0.7)
	var off := rng.randf_range(280.0, 460.0)
	var pts := PackedVector2Array()
	for q in cv.get("route", []):
		if q is Array and (q as Array).size() >= 2:
			pts.append(Vector2(float(q[0]), float(q[1])))
	if pts.size() >= 2:
		var tot := 0.0
		for i in range(1, pts.size()):
			tot += pts[i].distance_to(pts[i - 1])
		var want := tot * s
		var at := pts[pts.size() - 1]
		var dir := (pts[pts.size() - 1] - pts[pts.size() - 2]).normalized()
		for i in range(1, pts.size()):
			var l := pts[i].distance_to(pts[i - 1])
			if want <= l or i == pts.size() - 1:
				if l > 0.01:
					dir = (pts[i] - pts[i - 1]) / l
				at = pts[i - 1].lerp(pts[i], clampf(want / maxf(l, 0.01), 0.0, 1.0))
				break
			want -= l
		var side := Vector2(-dir.y, dir.x)
		var fd = _role(ctx, "front.front_dir")
		if fd is Array and (fd as Array).size() >= 2 and not (fd[0] is Array) and side.dot(Vector2(float(fd[0]), float(fd[1]))) < 0.0:
			side = -side
		var p := at + side * off
		for f in mine:
			f["at"] = [snappedf(p.x, 1.0), snappedf(p.y, 1.0)]
	(mine[0] as Dictionary)["count"] = rng.randi_range(int(pick["n"][0]), int(pick["n"][1]))
	(mine[0] as Dictionary)["mix"] = (pick["mix"] as Dictionary).duplicate()
	for i in range(1, mine.size()):
		forms.erase(mine[i])
	am["at"] = snappedf(maxf(s - 0.2, 0.1), 0.01)
	am["kind"] = String(pick["kind"])


## A BIGGER HORDE, a trial (the Developer 2026-12-14: "is it possible to go nuts on the number of beta present now that weve modified the
## waking system"): a type's "beta_trials" {id: {"k": x, "keep": [groups]}}, flown only when the roll forces it (beta:<id>). x times the
## BETA in every formation but the kept groups and the director's waves and packs; its stream's formations and the awake counts its
## paces hold the map at go up with them. The Laser-, Fort- and Destroyer-class counts stay as they are.
static func _beta_trial(t: Dictionary, forms: Array, story: Dictionary) -> void:
	var k := float(t.get("k", 1.0))
	var keep: Array = t.get("keep", [])
	var streams := {}
	var pool := {}
	var dir: Dictionary = story.get("director", {})
	for e in dir.get("pool", []):
		pool[String(e["group"])] = true
		if String(e["kind"]) == "stream":
			streams[String(e["group"])] = true
	for f in forms:
		var g := String(f.get("group", ""))
		if not f.has("count") or g in keep or (pool.has(g) and not streams.has(g)):
			continue
		f["count"] = maxi(roundi(float(f["count"]) * k), 1)
		var mx: Dictionary = (f.get("mix", {}) as Dictionary).duplicate()
		if float(mx.get("destroyer", 0.0)) > 0.0:  # (the same few, not k times them)
			var d := float(mx["destroyer"])
			mx["destroyer"] = d / k
			mx["tank"] = float(mx.get("tank", 0.0)) + d - d / k
			f["mix"] = mx
	for p in (dir.get("pace", {}) as Dictionary).values():
		for b in [p, (p as Dictionary).get("stream", {})]:
			for q in ["max_total", "max_alive"]:
				if (b as Dictionary).has(q):
					b[q] = roundi(float(b[q]) * k)


## THE WAVE DIRECTOR's pool (the type's "director", the grade's "director" keys over it; scripts/wave_director.gd): a fixed
## set of formations, each its own group ("dw<n>"; the set piece "dw_sp"), asleep and parked far out on the BETA's side,
## each with exactly the Destroyer-class it says ("destroyers"; the rest the mix, mostly the small classes), and the
## story's "director" block (the paces, the cap, where the line and the hold are). Returns the pool's group names.
static func _director_compile(def: Dictionary, gs: Dictionary, r: Dictionary, ctx: Dictionary, forms: Array, story: Dictionary) -> Array:
	var dc: Dictionary = (def.get("director", {}) as Dictionary).duplicate(true)
	for k in gs.get("director", {}):
		if k == "trickle" and dc.get("trickle") is Dictionary and gs["director"][k] is Dictionary:
			(dc["trickle"] as Dictionary).merge(gs["director"][k], true)  # (THE REINFORCEMENT TRICKLE: the grade's keys over the type's)
		elif k == "pace" and dc.get("pace") is Dictionary and gs["director"][k] is Dictionary:
			for pid in gs["director"][k]:  # (a grade's pace keys over the type's, pace by pace: S's lighter hold)
				if (dc["pace"] as Dictionary).get(pid) is Dictionary:
					(dc["pace"][pid] as Dictionary).merge(gs["director"][k][pid], true)
				else:
					dc["pace"][pid] = gs["director"][k][pid]
		else:
			dc[k] = gs["director"][k]
	if dc.is_empty():
		return []
	var fd = _role(ctx, "front.front_dir")
	var fwd := Vector2(0, -1)
	if fd is Array and (fd as Array).size() >= 2 and not (fd[0] is Array):
		fwd = Vector2(float(fd[0]), float(fd[1])).normalized()
	var dd = _res(dc.get("dir", null), ctx) if dc.has("dir") else null  # (the type's own: REFUGEE (NEW)'s waves come along a town's axis, not the zone's front)
	if dd is Array and (dd as Array).size() >= 2 and not (dd[0] is Array):
		fwd = Vector2(float(dd[0]), float(dd[1])).normalized()
	var right := Vector2(-fwd.y, fwd.x)
	var lc = _res(dc.get("line", "role:front.c"), ctx)
	var hc = _res(dc.get("hold", "role:front.hold"), ctx)
	var pk = _res(dc.get("park", "role:nest.deep"), ctx)
	var park := Vector2(float(lc[0]), float(lc[1])) + fwd * 14000.0
	if pk is Array and (pk as Array).size() >= 2 and not (pk[0] is Array):
		park = Vector2(float(pk[0]), float(pk[1]))
	park = park.clamp(Vector2(-14000.0, -14000.0), Vector2(14000.0, 14000.0))  # (on the map: Terrain.HALF 16 km)
	var pool: Array = []
	var names: Array = []
	var specs: Array = [["wave", int(dc.get("pool", 6)), dc]]
	# (THE RAMP, REFUGEE (NEW) 2026-11-02: "gradual small waves ... waves increase in intensity, grapplers start appearing,
	# then destroyers": "tiers" [{pool, count, destroyers, mix, rx, rz}] replace the one wave spec; a pace's "ramp" [tier
	# per wave] says which tier each of its waves is drawn from: WaveDirector)
	var tiers: Array = dc.get("tiers", []) if dc.get("tiers") is Array else []
	if not tiers.is_empty():
		specs.clear()
		for ti in tiers.size():
			var tc: Dictionary = dc.duplicate()
			for q in tiers[ti]:
				tc[q] = tiers[ti][q]
			tc["_tier"] = ti
			specs.append(["wave", int(tiers[ti].get("pool", 2)), tc])
	var sp: Dictionary = dc.get("setpiece", {}) if dc.get("setpiece") is Dictionary else {}
	var nwalls := int((r.get("subs", {}) as Dictionary).get("walls", -1))  # (THE DESTROYER WALLS: the roll says how many set pieces; -1: the type's one)
	if nwalls == 0:
		sp = {}
	if not sp.is_empty():
		specs.append(["setpiece", maxi(nwalls, 1), sp])
	var tr: Dictionary = dc.get("trickle", {}) if dc.get("trickle") is Dictionary else {}
	if not tr.is_empty():
		specs.append(["trickle", int(tr.get("pool", 8)), tr])  # (THE REINFORCEMENT TRICKLE: small formations, recycled like the waves)
	var stm: Dictionary = dc.get("stream", {}) if dc.get("stream") is Dictionary else {}
	if not stm.is_empty():
		var st2 := dc.duplicate()  # (THE STREAM: small formations out of the tunnels between the waves, WaveDirector._stream_tick)
		for q in ["count", "destroyers", "mix", "mixes", "rx", "rz", "lasers_every", "lasers"]:
			if stm.has(q):
				st2[q] = stm[q]
		specs.append(["stream", int(stm.get("pool", 10)), st2])
	var fo: Dictionary = dc.get("follow_on", {}) if dc.get("follow_on") is Dictionary else {}
	if not fo.is_empty():
		var fo2 := dc.duplicate()  # (THE FOLLOW-ON: the waves' mix and Destroyer-class, its own count: WaveDirector.follow_on)
		for q in ["count", "destroyers", "rx", "rz"]:
			if fo.has(q):
				fo2[q] = fo[q]
		specs.append(["follow", int(fo.get("pool", 4)), fo2])
	var pks: Dictionary = dc.get("packs", {}) if dc.get("packs") is Dictionary else {}
	for ty in (pks.get("types", {}) as Dictionary):
		specs.append(["pack_" + String(ty), int(pks["types"][ty].get("pool", 2)), pks["types"][ty]])  # (THE PACKS: WaveDirector._packs_tick)
	var k := 0
	var nw := 0  # (the waves' formations numbered across the tiers)
	for spec in specs:
		var c: Dictionary = spec[2]
		for i in int(spec[1]):
			var g := ("dw%d" % (nw + i)) if spec[0] == "wave" else ("dt%d" % i if spec[0] == "trickle" else ("df%d" % i if spec[0] == "follow" else ("ds%d" % i if spec[0] == "stream" else ("dw_sp" if i == 0 else "dw_sp%d" % i))))
			var is_pack := String(spec[0]).begins_with("pack_")
			if is_pack:
				g = "dp_%s%d" % [String(spec[0]).substr(5), i]
			var cnt := maxi(int(c.get("count", 150)), 10 if spec[0] != "trickle" and not is_pack else 2)
			var nd := clampi(int(c.get("destroyers", 2)), 0, cnt)
			var share := (float(nd) + 0.5) / float(cnt)
			var mx: Dictionary = (c.get("mix", {"tank": 0.62, "warrior": 0.3, "grappler": 0.08}) as Dictionary).duplicate()
			if c.get("mixes") is Array and not (c["mixes"] as Array).is_empty():
				mx = (c["mixes"][i % (c["mixes"] as Array).size()] as Dictionary).duplicate()  # (LASERJAGD: HORDE's droves: each a little different)
			mx.erase("destroyer")
			var tot := 0.0
			for q in mx:
				tot += float(mx[q])
			for q in mx:
				mx[q] = float(mx[q]) / maxf(tot, 0.001) * (1.0 - share)
			mx["destroyer"] = share
			if nd >= cnt:
				mx = {"destroyer": 1.0}  # (a pack of Destroyer-class alone)
			# ("park_gap": m between them, THE SEAWALL's kept to the bay: at 600 its last ones stood on the hangar's mountain)
			var at := park + right * (float(k) - 3.0) * float(dc.get("park_gap", 600.0)) + fwd * float(k % 2) * 500.0
			if is_pack:
				at = (park + fwd * 2200.0 + right * (float(k % 8) - 3.5) * 420.0).clamp(Vector2(-15000.0, -15000.0), Vector2(15000.0, 15000.0))
			elif spec[0] == "follow":
				at = (park + fwd * 3000.0 + right * (float(i) - 1.5) * 700.0).clamp(Vector2(-15000.0, -15000.0), Vector2(15000.0, 15000.0))
			elif spec[0] == "stream":
				at = (park + fwd * 1700.0 + right * (float(i) - 4.5) * 360.0).clamp(Vector2(-15000.0, -15000.0), Vector2(15000.0, 15000.0))
			elif spec[0] == "trickle":
				at = (park + fwd * 1100.0 + right * (float(i) - 3.5) * 380.0).clamp(Vector2(-15000.0, -15000.0), Vector2(15000.0, 15000.0))
			forms.append({"group": g, "at": [snappedf(at.x, 1.0), snappedf(at.y, 1.0)], "rx": float(c.get("rx", 200.0)), "rz": float(c.get("rz", 110.0)),
				"count": cnt, "asleep": true, "drift": 0.0, "mix": mx, "dust": float(c.get("dust", dc.get("dust", 1.0)))})
			# THE LASER-CLASS IN THE REINFORCEMENTS (a spec's "lasers_every": n, "lasers": [lo, hi]; the Developer 2026-11-05: "laser
			# class should periodically also be included in reinforcement waves for constant threats"): every n-th of its
			# formations carries lo..hi of them (seeded by its place: every machine the same), lurking while it's parked (no
			# ceiling, no sight lines from beyond the Hive) till WaveDirector launches it (unlurk)
			var le := int(c.get("lasers_every", 0))
			if le > 0 and i % le == le - 1 and not is_pack:
				var lr: Array = c.get("lasers", [2, 3])
				forms[-1]["lasers"] = int(lr[0]) + (i / le) % maxi(int(lr[lr.size() - 1]) - int(lr[0]) + 1, 1)
				forms[-1]["laser_spread"] = 45.0
				forms[-1]["lurk"] = true
			pool.append({"group": g, "kind": spec[0], "d": nd, "tier": int(c.get("_tier", -1))})
			names.append(g)
			k += 1
		if spec[0] == "wave":
			nw += int(spec[1])
	var blk := {"pool": pool, "cap": int(dc.get("cap", 5)), "speed": float(dc.get("speed", 15.0)), "pace": dc.get("pace", {}),
		"dir": [fwd.x, fwd.y], "line": lc, "hold": hc, "objective_group": String(def.get("objective", {}).get("group", "nest")), "seed": int(r.get("seed", 0)),
		"follow_total": int(fo.get("total", 0))}
	if dc.has("default_pace"):
		blk["default_pace"] = String(dc["default_pace"])  # (WaveDirector: the pace of a beat that names none)
	if not stm.is_empty():
		blk["stream"] = true
	if not sp.is_empty():
		var s2 := sp.duplicate()
		for q in ["count", "destroyers", "mix", "rx", "rz"]:
			s2.erase(q)
		s2["n"] = maxi(nwalls, 1)
		blk["setpiece"] = s2
	if not pks.is_empty():
		var p2 := pks.duplicate(true)
		for ty in p2.get("types", {}):
			for q in ["count", "destroyers", "mix", "rx", "rz", "pool"]:
				(p2["types"][ty] as Dictionary).erase(q)
		blk["packs"] = p2
	if dc.get("shields") is Dictionary:
		blk["shields"] = (dc["shields"] as Dictionary).duplicate()  # (THE SHIELDS: Swarm.shield_spec, set by the director)
	if dc.get("ring") is Dictionary:
		blk["ring"] = _res(dc["ring"], ctx)  # (THE PERIMETER: WaveDirector._ring_pick, the story's "@front")
	if dc.has("lanes"):
		blk["lanes"] = _res(dc["lanes"], ctx)  # (THE LANES: the ways a pace's streams come in, WaveDirector._lane_tick)
		blk["lanes_to"] = _res(dc.get("lanes_to", "role:front.hold"), ctx)
		blk["roll_on"] = float(dc.get("roll_on", 0.0))  # (ROLL ON; only here: BEACHHEAD's and its HORDE's own "roll_on" has never been passed on, and they were tuned without it)
	if bool(dc.get("escort_d_free", false)):
		blk["escort_d_free"] = true  # (the Laser-class herds out of the Destroyer-class cap's audit: the type's d_budget.exempt)
	if not tr.is_empty():
		var t2 := tr.duplicate(true)
		for q in ["_doc", "mix", "rx", "rz", "pool"]:
			t2.erase(q)
		blk["trickle"] = t2
	story["director"] = blk
	return names


## Every leg [a, b] of every path (each a list of Vector2: its points in order, never joined to another's).
static func _legs(paths: Array) -> Array:
	var out := []
	for pth in paths:
		for i in (pth as Array).size() - 1:
			out.append([pth[i], pth[i + 1]])
	return out


## A pack's "evac" block over the sortie's so far (REFUGEE EXTRACTION's evacuation: scripts/evac.gd):
## keys replace, a dictionary merges into the one there, "events" lists add up.
static func _merge_evac(into: Dictionary, add: Dictionary) -> void:
	for k in add:
		if k == "events" and into.get(k) is Array:
			(into[k] as Array).append_array(add[k])
		elif add[k] is Dictionary and into.get(k) is Dictionary:
			_merge_evac(into[k], add[k])
		else:
			into[k] = add[k]


## A merged cue into a beat's cue list in time order (the sequencer fires them in list order): before
## the first cue timed later than it; "+s" / "after:" cues it can't order against are kept ahead of it.
static func _insert_cue(bt: Dictionary, c: Array) -> void:
	var cues: Array = bt.get("cues", [])
	var t := float(c[0]) if not (c[0] is String) else INF
	var at := cues.size()
	for i in cues.size():
		if not (cues[i][0] is String) and float(cues[i][0]) > t:
			at = i
			break
	cues.insert(at, c)
	bt["cues"] = cues


static func dump(m: Dictionary) -> void:
	var r: Dictionary = m.get("sortie_roll", {})
	LogBatch.out("SORTIE %s seed %d tier %s threat %d: %s (nest site %d)" % [r.get("type", "?"), int(r.get("seed", 0)), r.get("tier", "?"), int(r.get("threat", 0)), picks_string(r), int(r.get("subs", {}).get("nest_site", -1))])
	for b in m["story"]["beats"]:
		var u: Dictionary = b.get("until", {})
		LogBatch.out("SORTIE   %s/%s -> %s %s" % [b.get("stage", ""), b["id"], b.get("next", "-"), str(u.keys())])
	# (what Kuze says, in order: does the briefing match the roll? A muted step: "(silent: TITLE)")
	var bl: Array = []
	for st in m.get("briefing", []):
		bl.append(String(st["line"]) if st.has("line") else "(silent: %s)" % String(st.get("title", "?")))
	LogBatch.out("SORTIE   briefing: %s" % ", ".join(bl))
	LogBatch.out("SORTIE   params: %s" % JSON.stringify(m.get("params", [])))


## Resolve the placeholders in a pack's value (recursively): "role:..." -> [x, z] (or a list of
## them), "@next" / "@stage:<id>" / "@prev_exit".
static func _res(v, ctx: Dictionary):
	if v is Dictionary:
		var o := {}
		for k in v:
			o[k] = _res(v[k], ctx)
		return o
	if v is Array:
		var o := []
		for x in v:
			var rx = _res(x, ctx)
			if x is String and String(x).begins_with("role:") and rx is Array and ((rx as Array).is_empty() or rx[0] is Array):
				o.append_array(rx)  # (a list of places inside a list of places: spliced in; an empty one: nothing)
			else:
				o.append(rx)
		return o
	if v is String:
		var s := String(v)
		if s == "@next":
			return String(ctx.get("next", ""))
		if s.begins_with("@stage:"):
			return String(ctx["entry"].get(s.substr(7), ""))
		if s == "@prev_exit":
			var pe = ctx.get("prev_exit")
			return _res(pe, ctx) if pe != null else "start"
		if s.begins_with("@next_to"):
			# "@next_to|<fallback>": where the next stage's entry beat first sends the lead (its first via, else
			# its "to"): a leg out that hands over to the next stage without overshooting its first turn point
			# (the Developer's LASERJAGD notes 2026-10-22 #1 / #6); none (a place it can't name): the fallback.
			var nt = ctx.get("next_to")
			if nt is String and (String(nt).begins_with("role:") or String(nt).begins_with("@")) and String(nt) != s:
				var r = _res(nt, ctx)
				if r is Array and (r as Array).size() >= 2 and not (r[0] is Array):
					return r
			elif nt is Array:
				return nt
			return _res(s.get_slice("|", 1), ctx) if s.contains("|") else [0.0, 0.0]
		if s.begins_with("role:"):
			var p = _role(ctx, s.substr(5))
			if p is Dictionary and p.has("x"):
				return [float(p["x"]), float(p["z"])]
			if p == null:
				push_error("sortie: no role %s in zone %s" % [s, ctx["zone"]])
				return [0.0, 0.0]
			return p
		if s.contains("{"):
			# A label naming a place: the zone's own name for it ({front_name} ...: the role table's "names",
			# the rolled town's: {town_name}, {axis_main} ...).
			var names: Dictionary = ctx.get("names", ctx["roles"].get("names", {}))
			for k in names:
				s = s.replace("{%s}" % k, String(names[k]))
			return s
		var al: Dictionary = ctx.get("alias", {})
		if al.has(s):
			return String(al[s])  # (a line naming a place this zone hasn't got: its generic take)
	return v


## A role path in the zone's table: "front.c", "push.valley.2", "nest.g1" (the rolled site's group 1),
## "nest.c" / "nest.search" / "nest.approach" / "nest.sweep" / "nest.aim", "start.this" / "rtb.this".
static func _role(ctx: Dictionary, path: String):
	var rt: Dictionary = ctx["roles"]
	var r: Dictionary = ctx["r"]
	var parts := path.split(".")
	# A zone that exports this role itself (its JSON's "roles": {"front.c": [x, z], ...}; docs/zone_builder.md)
	# wins. Read from the zone's file, not Terrain (the lounge compiles before the map is loaded, and
	# every machine must compile the same sortie).
	var zr: Dictionary = ctx.get("zone_roles", {})
	if zr.has(path):
		return zr[path]
	if parts[0] == "start" and parts.size() > 1 and parts[1] == "this":
		return rt.get("start", {}).get(String(r["picks"].get("start", "pad")), {})
	if parts[0] == "rtb" and parts.size() > 1 and parts[1] == "this":
		parts[1] = String(r["picks"].get("start", "pad"))
		if not (rt.get("rtb", {}) as Dictionary).has(parts[1]):
			parts[1] = "pad"  # (a start with no way home of its own (on station): home is the base, the pad's way)
	if parts[0] == "rtb" and parts.size() > 2 and parts[2] in ["out", "back", "first"]:
		# rtb.<start> is the way home from the front side (home itself not in it): "back" that list,
		# "out" the same reversed (the way out from home), "first" the first point out.
		var way: Array = rt.get("rtb", {}).get(parts[1], [])
		var outw := way.duplicate()
		outw.reverse()
		if parts[2] == "first":
			return outw[0] if not outw.is_empty() else null
		return outw if parts[2] == "out" else way
	if parts[0] == "nest":
		return _nest_role(ctx, parts)
	if parts[0] == "rel" and parts.size() > 1:
		return _rel_role(ctx, parts[1])
	if parts[0] == "town":
		# REFUGEE EXTRACTION: the rolled town's places (the role table's "evac".<kind>).
		var tcur = rt.get("evac", {}).get(String(ctx.get("town", "")), null)
		for q in parts.slice(1):
			if tcur is Dictionary and (tcur as Dictionary).has(q):
				tcur = tcur[q]
			elif tcur is Array and q.is_valid_int() and int(q) < (tcur as Array).size():
				tcur = tcur[int(q)]
			else:
				return null
		return tcur
	if parts[0] == "battery":
		var bt = rt.get("battery", {}).get(parts[1] if parts.size() > 1 else "guns")
		return bt
	if parts[0] == "hunt" and parts.size() > 1:
		# SEARCH AND DESTROY: the compile's own places (_hunt_layout: the convoy's road, the cut-off, the divert...)
		return (ctx.get("hunt", {}) as Dictionary).get(parts[1], null)
	if parts[0] == "resupply":
		# The supply convoy's places (Resupply.plan: the frame behind the hold point, beside the road;
		# the road in; the trucks' parking; the ambush's flank; the drop's aim).
		return Resupply.role(ctx, parts)
	var cur = rt
	for q in parts:
		if cur is Dictionary and (cur as Dictionary).has(q):
			cur = cur[q]
		elif cur is Array and q.is_valid_int() and int(q) < (cur as Array).size():
			cur = cur[int(q)]
		else:
			return null
	return cur


## A place relative to the zone's line (the type's "rel_places": {name: [ahead, right]} or a list of
## them: a route): `ahead` m toward the enemy (the line's front_dir), `right` m along the line (to the
## right facing the enemy) from the line's middle ("front.c", or the role named as a 3rd element).
## The roll's "side" sub-roll (+1 / -1) mirrors `right` (the event comes at one end of the line or the
## other), unless the entry's 4th element is "fixed". So a sortie type built on a line (THE CAPTAIN'S
## WING) flies on any zone with a front, Kitayama's hand table or a builder zone's derived one.
static func _rel_role(ctx: Dictionary, name: String):
	var spec = (ctx.get("rel", {}) as Dictionary).get(name, null)
	if spec is Dictionary:
		spec = spec.get(String(ctx.get("zone", "")), spec.get("default", null))  # (a zone's own: {zone: [..], "default": [..]})
	if spec == null or not (spec is Array) or (spec as Array).is_empty():
		return null
	if spec[0] is Array:
		var pts := []
		for q in spec:
			pts.append(_rel_point(ctx, q))
		return pts
	return _rel_point(ctx, spec)


static func _rel_point(ctx: Dictionary, q: Array) -> Array:
	var base = _role(ctx, String(q[2]) if q.size() > 2 and String(q[2]) != "" else "front.c")
	var fd = _role(ctx, "front.front_dir")
	var c := Vector2.ZERO
	if base is Array and (base as Array).size() >= 2:
		c = Vector2(float(base[0]), float(base[1]))
	elif base is Dictionary and base.has("x"):
		c = Vector2(float(base["x"]), float(base["z"]))
	var fwd := Vector2(0, -1)
	if fd is Array and (fd as Array).size() >= 2:
		fwd = Vector2(float(fd[0]), float(fd[1])).normalized()
	var right := Vector2(-fwd.y, fwd.x)
	var side := 1.0 if (q.size() > 3 and String(q[3]) == "fixed") else float(int(ctx["r"].get("subs", {}).get("side", 1)))
	var p := c + fwd * float(q[0]) + right * float(q[1]) * side
	return [snappedf(p.x, 1.0), snappedf(p.y, 1.0)]


const PACK_MAIN := 600.0
const HORDE_W := 760.0
const HORDE_STAGGER := 260.0
const PACK_OFFS := [Vector2(900.0, -300.0), Vector2(1100.0, 500.0)]  # (a side's two packs: m across, m along the way in)


## THE HORDE: the zone's own slice for a formation at "role:nest.hK" ({"c": [x, z], "rx", "rz"}), {} none (no table, or
## not a horde slice).
static func _horde_slice(ctx: Dictionary, at) -> Dictionary:
	if not (at is String) or not String(at).begins_with("role:nest.h"):
		return {}
	var tb = (ctx["roles"] as Dictionary).get("horde")
	var k := int(String(at).substr(11))
	if tb is Array and k >= 0 and k < (tb as Array).size() and tb[k] is Dictionary:
		return tb[k]
	return {}


## A sortie's allied group placed at the line or the batteries ("at": "role:front..." / "role:battery..."): its "face" is written
## for a front that faces north (0 = at the enemy). On a zone whose front faces another way (THE SAKAIGAWA LINE: west) the
## front's own yaw is added, so it and its offsets (in its face frame) turn with the line. North: nothing changes.
static func _front_face(res, src, ctx: Dictionary):
	if not (res is Dictionary and src is Dictionary and src.get("at") is String):
		return res
	var at := String(src["at"])
	if not (at.begins_with("role:front") or at.begins_with("role:battery")):
		return res
	var fd = _role(ctx, "front.front_dir")
	if not (fd is Array and (fd as Array).size() >= 2):
		return res
	var yaw := rad_to_deg(atan2(-float(fd[0]), -float(fd[1])))
	if absf(yaw) > 0.5:
		res["face"] = float(res.get("face", 0.0)) + yaw
	return res


## The side the flight comes at the BETA from: 6 km off the search sector's middle, on our side of the line (the zone's
## front.front_dir turned round: south of it on every map where the BETA are to the north; THE SAKAIGAWA LINE's are to the west).
static func _from_side(ctx: Dictionary, sec: Dictionary) -> Vector2:
	var fd = _role(ctx, "front.front_dir")
	var fwd := Vector2(float(fd[0]), float(fd[1])).normalized() if fd is Array and (fd as Array).size() >= 2 else Vector2(0, -1)
	return Vector2(float(sec["c"][0]), float(sec["c"][1])) - fwd * 6000.0


static func _nest_role(ctx: Dictionary, parts: PackedStringArray):
	var rt: Dictionary = ctx["roles"]
	var subs: Dictionary = ctx["r"].get("subs", {})
	var sites: Array = rt.get("nest_sites", [])
	if sites.is_empty():
		return null
	var si := clampi(int(subs.get("nest_site", 0)), 0, sites.size() - 1)
	var site: Dictionary = sites[si]
	var c := Vector2(float(site["c"][0]), float(site["c"][1]))
	var what := parts[1] if parts.size() > 1 else "c"
	var sec: Dictionary = rt.get("search_sector", {"c": site["c"], "r": 2500.0})
	match what:
		"c":
			return _moving(ctx, [c.x, c.y])
		"reserve":
			# S's reserve group: the site's own "reserve", else 650 m behind the nest (away from the
			# side the flight comes from).
			if site.has("reserve"):
				return _moving(ctx, [float(site["reserve"][0]), float(site["reserve"][1])])
			var from2 := _from_side(ctx, sec)
			var back := (c - from2).normalized()
			return _moving(ctx, [c.x + back.x * 650.0, c.y + back.y * 650.0])
		"pk0", "pk1", "pk2", "pk3", "main":
			# THE PACKS (LASERJAGD (NEW) 2026-10-29): the main wave PACK_MAIN m deeper than the site's centre (away from
			# the side the flight comes from); two packs each side of the way in, on the near side of it: pk0 / pk1 on
			# the left (Taka's), pk2 / pk3 on the right (the other flight's)
			var from3 := _from_side(ctx, sec)
			var fwd := (c - from3).normalized()
			var rgt := Vector2(-fwd.y, fwd.x)
			if what == "main":
				return _moving(ctx, [c.x + fwd.x * PACK_MAIN, c.y + fwd.y * PACK_MAIN])
			var k := int(what.substr(2))
			var off: Vector2 = PACK_OFFS[k % 2]  # [across, along]
			var sd := -1.0 if k < 2 else 1.0
			var q := c + rgt * off.x * sd + fwd * off.y
			return _moving(ctx, [q.x, q.y])
		"c0", "c1", "c2", "c3", "c4", "c5", "c6", "c7":
			# THE HORDE's Laser-class clusters (LASERJAGD - HORDE v3, the Developer 2026-11-18: "just a huge dispersed wall that
			# you are trying to navigate through ... with laser class in the middle instead of in the back, in a few clusters"):
			# the zone's "horde_clusters" (in the middle of the wall's depth), marching with it.
			var hc = rt.get("horde_clusters")
			var ck := int(what.substr(1))
			if hc is Array and ck < (hc as Array).size():
				return _moving(ctx, [float(hc[ck][0]), float(hc[ck][1])])
			return _moving(ctx, [c.x, c.y])
		"h0", "h1", "h2", "h3", "h4", "h5", "h6", "h7":
			# THE HORDE (LASERJAGD: HORDE, the Developer 2026-11-18: "one huge wave ... moving towards the line. Spread out"):
			# the wave's slices side by side across the way in, HORDE_W m apart, centred PACK_MAIN m deeper than the site's centre,
			# every other one HORDE_STAGGER m back (a ragged front, not a ruled line). hN of the type's "horde_n" slices.
			# A zone's own "horde" table (its slices by hand: Kitayama's fill the valley floor, the Developer 2026-11-18
			# "valley floor, but we spread them out more than now so they kinda fill the valley up") wins over that.
			var hsl := _horde_slice(ctx, "role:nest." + what)
			if not hsl.is_empty():
				return _moving(ctx, [float(hsl["c"][0]), float(hsl["c"][1])])
			var from4 := _from_side(ctx, sec)
			var fwd := (c - from4).normalized()
			var rgt := Vector2(-fwd.y, fwd.x)
			var k := int(what.substr(1))
			var hn := int(ctx.get("horde_n", 6))
			var q := c + fwd * (PACK_MAIN * 0.5 + float(ctx.get("horde_stagger", HORDE_STAGGER)) * float(k % 2)) + rgt * (float(k) - (hn - 1) * 0.5) * float(ctx.get("horde_w", HORDE_W))
			return _moving(ctx, [q.x, q.y])
		"g0", "g1", "g2", "g3":
			var gs: Array = site.get("groups", [site["c"]])
			var g: Array = gs[mini(int(what.substr(1)), gs.size() - 1)]
			return _moving(ctx, [float(g[0]), float(g[1])])
		"search":
			var a := float(subs.get("search_a", 0.0))
			var d := float(subs.get("search_d", 600.0))
			return _moving(ctx, [c.x + sin(a) * d, c.y - cos(a) * d])
		"sector":
			return [float(sec["c"][0]), float(sec["c"][1])]
		"straggler", "straggler_away":
			# EXIT straggler's group the hunt never knew of (a lurking formation: Swarm.unlurk): at another
			# site's first herd (the next one in the table; the site's own "straggler" if it names one); a zone
			# with one site, 2.5 km along the front from it. Not part of the wave: it doesn't march.
			# "straggler_away": 900 m short of it on our side (the hunt's go point).
			var sp: Vector2
			if site.has("straggler"):
				sp = Vector2(float(site["straggler"][0]), float(site["straggler"][1]))
			elif sites.size() > 1:
				var other: Dictionary = sites[(si + 1) % sites.size()]
				var og: Array = other.get("groups", [other["c"]])[0]
				sp = Vector2(float(og[0]), float(og[1]))
			else:
				var fd = _role(ctx, "front.front_dir")
				var fwd := Vector2(float(fd[0]), float(fd[1])).normalized() if fd is Array else Vector2(0, -1)
				sp = c + Vector2(-fwd.y, fwd.x) * 2500.0
			if what == "straggler_away":
				var from3 := _from_side(ctx, sec)
				var dir3 := (from3 - sp).normalized()
				sp += dir3 * 900.0
			return [snappedf(sp.x, 1.0), snappedf(sp.y, 1.0)]
		"deep":
			# Deep in the BETA's rear beyond the wave (EXIT shotdown's shooter: a group out of anyone's reach),
			# 7.5 km on past the nest, toward the enemy.
			var fd2 = _role(ctx, "front.front_dir")
			var fwd2 := Vector2(float(fd2[0]), float(fd2[1])).normalized() if fd2 is Array else Vector2(0, -1)
			return [snappedf(c.x + fwd2.x * 7500.0, 1.0), snappedf(c.y + fwd2.y * 7500.0, 1.0)]
		"approach":
			# ~1.8 km short of the nest, on the side the flight comes from (the line's side: south).
			var from := _from_side(ctx, sec)
			var dir := (from - c).normalized()
			return _moving(ctx, [c.x + dir.x * 1800.0, c.y + dir.y * 1800.0])
		"aim":
			# Where the fire mission is laid: what the satellite told them (exact: the nest; vague: the
			# search area; nothing: the middle of the sector).
			match String(ctx.get("aim", "exact")):
				"search":
					return _nest_role(ctx, PackedStringArray(["nest", "search"]))
				"sector":
					return [float(sec["c"][0]), float(sec["c"][1])]
			return _moving(ctx, [c.x, c.y])
		"sweep", "sweep_end":
			# The no-fix sweep: every candidate site's search point, the true one at the rolled place in
			# the order (never first), then on to the true site's (the route ends where they are).
			var order := []
			for i in sites.size():
				if i != si:
					order.append(sites[i])
			order.insert(clampi(int(subs.get("sweep_pos", 1)), 0, order.size()), site)
			var pts := []
			for s in order:
				var sp: Array = s.get("search", s["c"])
				var q := [float(sp[0]), float(sp[1])]
				pts.append(_moving(ctx, q) if s == site else q)  # (the true site's moves with the wave)
			if what == "sweep_end":
				return pts[pts.size() - 1]
			return pts.slice(0, pts.size() - 1)
	return null


## A place that belongs to the Laser-class wave (its herds, the approach to it, the fix's search area):
## the wave is on the move (the march: Story._march_tick), so the story shifts this place with it at
## run time. Recorded in ctx["moving"] (the compile's "march": {"pts"}); returned as it was.
static func _moving(ctx: Dictionary, q: Array) -> Array:
	if ctx.has("moving"):
		ctx["moving"]["%.1f,%.1f" % [float(q[0]), float(q[1])]] = q
	return q


# --- validation (tests) ---

## Every combination of the type's variants (the full product, exclusions honoured, a variant
## the zone can't have swapped for its stand-in as the roll would), compiled and checked (check()):
## any forced roll or debug scene can fly any of them (three nest groups, no grade: as built). Then
## each DIFFICULTY grade's own space (the variants its weights allow, its stand-ins, each nest size
## it can roll, its BETA knobs) compiled at that grade and checked, and its threats measured: the
## grade's band [min_threat, max_threat] must be reachable (else the roll never settles).
## Returns {combos, bad: [[picks string, problems]], stages, grades: {letter: {combos, bad, threat_lo,
## threat_hi, in_band, nests}}}. --sortie-validate (main.gd) prints it.
static func validate_all(template: Dictionary) -> Dictionary:
	var type := String(template["sortie"])
	var def := definition(type)
	var stages: Array = def["stages"]
	var zl: Array = (template.get("zones", {}) as Dictionary).keys()
	if zl.is_empty():
		zl = [String(template.get("zone", "kitayama"))]
	var full := _validate_space(template, def, {}, zl)
	var out := {"combos": full["combos"], "bad": full["bad"], "stages": stages.size(), "grades": {}}
	var gt: Dictionary = def.get("grades", {})
	for g in gt.get("order", []):
		if not grade_allowed(gt, String(g)):
			out["grades"][g] = {"allowed": false}
			continue
		var gs := _grade_spec(def, String(g))
		var res := _validate_space(template, def, gs, zl)
		res["allowed"] = true
		out["grades"][g] = res
		for b in res["bad"]:
			out["bad"].append(["%s TIER %s" % [g, b[0]], b[1]])
		if int(res["in_band"]) == 0:
			out["bad"].append(["%s TIER" % g, ["no combination inside the threat band %d..%d (threats %d..%d)" % [int(gs.get("min_threat", 0)), int(gs.get("max_threat", 999)), int(res["threat_lo"]), int(res["threat_hi"])]]])
	return out


## One space of combinations (gs {}: every variant, no grade; else the grade's) on the zones, each
## compiled and checked. The nest sizes the grade rolls take turns (every size on every zone).
static func _validate_space(template: Dictionary, def: Dictionary, gs: Dictionary, zl: Array) -> Dictionary:
	var type := String(template["sortie"])
	var stages: Array = def["stages"]
	var tier := String(gs.get("tier", "hard"))
	var combos: Array = [{}]
	for st in stages:
		var nxt := []
		for c in combos:
			for v in st["variants"]:
				if not gs.is_empty() and _gweight(gs, String(st["id"]), String(v), pack(type, String(st["id"]), String(v)), tier) <= 0.0:
					continue
				var cc: Dictionary = c.duplicate()
				cc[String(st["id"])] = String(v)
				nxt.append(cc)
		combos = nxt
	var nests: Array = (gs.get("nest_groups", {}) as Dictionary).keys()
	nests.sort()
	var bad := []
	var n := 0
	var seen := {}
	var lo := 1 << 30
	var hi := 0
	var in_band := 0
	var min_t := int(gs.get("min_threat", 0))
	var max_t := int(gs.get("max_threat", 999))
	for zone_i in zl:
		var zone := String(zone_i)
		var k := 0
		for picks0 in combos:
			var picks: Dictionary = (picks0 as Dictionary).duplicate()
			# The roll's own rules: exclusions, the zone's stand-ins (the grade's first).
			var excl := false
			var threat := 0
			for sid in picks.keys():
				var pk := pack(type, sid, picks[sid])
				if not needs_ok(pk, zone, picks, type) and pk.has("else"):
					picks[sid] = String(gs.get("else", {}).get("%s:%s" % [sid, picks[sid]], pk["else"]))
					pk = pack(type, sid, picks[sid])
				threat += int(pk.get("threat", 0))
				for x in pk.get("excludes", []):
					var q := String(x).split(":")
					if String(picks.get(q[0], "")) == q[1]:
						excl = true
			if excl:
				continue
			var key := zone + str(picks)
			if seen.has(key):
				continue
			seen[key] = true
			n += 1
			lo = mini(lo, threat)
			hi = maxi(hi, threat)
			if threat >= min_t and threat <= max_t:
				in_band += 1
			var subs := {"nest_site": n % 3, "search_a": 1.0, "search_d": 600.0, "sweep_pos": 1 + n % 2}
			if def.get("subrolls", {}).has("side"):
				subs["side"] = 1 if n % 2 == 0 else -1  # (both ends of the line, in turn)
			if def.has("weathers"):
				var wk: Array = (def["weathers"] as Dictionary).keys()
				wk.sort()
				subs["weather"] = String(wk[n % wk.size()])  # (every sky in turn)
			if not nests.is_empty():
				subs["nest_groups"] = int(nests[k % nests.size()])
			if not OtherWing.cfg_of(type).is_empty():
				subs["other_wing"] = 1 if n % 3 == 0 else 0  # (THE OTHER FLIGHT on in every third: its compile checked across the variants and zones)
			if not strain_spec(type).is_empty() and n % 4 != 0:
				subs["strain"] = ["", "heavy", "fort", "both"][n % 4]  # (THE NEW STRAINS in three of four: their places checked everywhere)
				subs["strain_side"] = 1 if n % 2 == 0 else -1
			k += 1
			var r := {"mission": String(template.get("id", "")), "type": type, "seed": n, "tier": tier, "zone": zone, "picks": picks,
				"subs": subs, "threat": threat}
			if not gs.is_empty():
				r["grade"] = String(gs["id"])
			var m := compile(template, r)
			var probs := check(m, def)
			if not gs.is_empty():
				probs.append_array(_check_grade(m, def, gs, int(subs.get("nest_groups", 3))))
			if not probs.is_empty():
				bad.append([picks_string(r) + ",nest:%d" % int(subs.get("nest_groups", 3)), probs])
	return {"combos": n, "bad": bad, "threat_lo": lo if n > 0 else 0, "threat_hi": hi, "in_band": in_band, "nests": nests}


## A compiled sortie at a grade: the nest is the size rolled (Laser-class in the objective group), the
## name and the record carry the grade, the BETA knobs are in.
static func _check_grade(m: Dictionary, def: Dictionary, gs: Dictionary, ng: int) -> Array:
	var probs := []
	var lasers := 0
	var nest_i := int(m["story"]["groups"].get(String(def.get("objective", {}).get("group", "nest")), -1))
	for f in m.get("formations", []):
		if int(f.get("nest", -2)) == nest_i:
			lasers += int(f.get("lasers", 0))
	if lasers != ng * 4 and not def.has("laser_cluster") and not def.has("nest_formations") and String(def.get("objective", {}).get("kind", "lasers")) == "lasers":
		probs.append("nest: %d Laser-class, the grade rolled %d groups of 4" % [lasers, ng])  # (a nest-hunting type only)
	if String(m.get("sortie_tier", "")) != String(gs["id"]):
		probs.append("sortie_tier %s, not %s" % [m.get("sortie_tier", "-"), gs["id"]])
	if not bool(m.get("grade_rolled", false)) and not String(m.get("name", "")).ends_with(String(def.get("tier_name", " - %s TIER")) % String(gs["id"])):  # (a rolled grade: never named)
		probs.append("the name doesn't carry the grade: %s" % m.get("name", ""))
	return probs

## After the hunt (the exit, the additional order, the RTB), the marker and the SL agree (the
## Developer, 2026-10-10: "the marker said wait here but my SL flew off further back"): a beat
## that marks a place (its waypoint not "lead") while the flight follows has its SL going there (its
## lead's "to") or through it (a "via"); a beat that holds somewhere holds where the beat before it
## took the flight (no turning back to an old place); and nobody's sent "home" by one beat only to be
## held short of it by the next. (A fight beat marks the ground it fights over: not checked.)
static func _check_marks(beats: Dictionary) -> Array:
	var probs := []
	var same := func(a, b) -> bool:
		if a is Array and b is Array and (a as Array).size() >= 2 and (b as Array).size() >= 2 and not (a[0] is Array) and not (b[0] is Array):
			return Vector2(float(a[0]) - float(b[0]), float(a[1]) - float(b[1])).length() < 60.0
		return str(a) == str(b)
	for id in beats:
		var b: Dictionary = beats[id]
		if not (String(b.get("stage", "")) in ["exit", "extra", "rtb"]) or String(b.get("pilot", "follow")) == "fight":
			continue
		var l = b.get("lead", null)
		if not (l is Dictionary):
			continue
		var w = b.get("waypoint", "lead")
		if not (w is String and String(w) == "lead"):
			var ok: bool = same.call(w, l.get("to", null))
			for v in l.get("via", []):
				ok = ok or same.call(w, v)
			if not ok:
				probs.append("%s: the marker (%s) isn't where the SL goes (%s)" % [id, str(w), str(l.get("to", "-"))])
		var nx := String(b.get("next", ""))
		if beats.has(nx):
			var nb: Dictionary = beats[nx]
			var nl = nb.get("lead", null)
			if nl is Dictionary and String(nl.get("mode", "hold")) == "hold" and l.has("to") and String(l.get("mode", "hold")) in ["route", "hold"] \
					and String(nb.get("pilot", "follow")) != "fight" and not same.call(nl.get("to", null), l["to"]):
				probs.append("%s -> %s: the flight's taken to %s, then held at %s (the SL turns back)" % [id, nx, str(l["to"]), str(nl.get("to", "-"))])
	return probs


## The briefed route never doubles back (the Developer's LASERJAGD notes 2026-10-22 #1 / #6, "the flights waypoint
## bugged out", "check waypoints here": the front's "out" leg flew to the far assault point, 1 km past the push
## route's first turn point, and the push then turned the lead back 160-170 degrees to it). Along every run of route
## beats that move on when the lead arrives, the turn at each beat's "to" (from the leg in to the leg out) stays under
## DOUBLEBACK_DEG.
const DOUBLEBACK_DEG := 120.0
static var _doubleback_n := 0  # (compiled sorties checked whose briefed route doubles back somewhere: validate_all's note)


static func _check_doubleback(beats: Dictionary) -> Array:
	var probs := []
	var xz := func(q) -> Vector2:
		if q is Array and (q as Array).size() >= 2 and not (q[0] is Array) and not (q[0] is String):
			return Vector2(float(q[0]), float(q[1]))
		return Vector2.INF
	for id in beats:
		var b: Dictionary = beats[id]
		var l = b.get("lead", null)
		if not (l is Dictionary) or String(l.get("mode", "hold")) != "route" or not (b.get("until", {}) as Dictionary).has("arrive"):
			continue
		var nb: Dictionary = beats.get(String(b.get("next", "")), {})
		var nl = nb.get("lead", null)
		if not (nl is Dictionary) or String(nl.get("mode", "hold")) != "route" or not nl.has("to"):
			continue
		var to: Vector2 = xz.call(l.get("to"))
		var vias: Array = l.get("via", [])
		var a: Vector2 = xz.call(vias[vias.size() - 1]) if not vias.is_empty() else Vector2.INF
		if a == Vector2.INF:
			for pid in beats:  # (the leg in: from the beat before's "to")
				var pb: Dictionary = beats[pid]
				var pl = pb.get("lead", null)
				if String(pb.get("next", "")) == String(id) and pl is Dictionary and String(pl.get("mode", "hold")) == "route" and (pb.get("until", {}) as Dictionary).has("arrive"):
					a = xz.call(pl.get("to"))
		var nv: Array = nl.get("via", [])
		var c: Vector2 = xz.call(nv[0] if not nv.is_empty() else nl.get("to"))
		if to == Vector2.INF or a == Vector2.INF or c == Vector2.INF or a.distance_to(to) < 50.0 or to.distance_to(c) < 50.0:
			continue
		var turn := rad_to_deg(absf((to - a).angle_to(c - to)))
		if turn > DOUBLEBACK_DEG:
			probs.append("%s -> %s: the route doubles back %.0f° at %s (in from %s, out to %s)" % [id, nb.get("id", "?"), turn, str(l.get("to")), str(a), str(c)])
	return probs


## No guns, no guns' work (the 2026-10-11 sense audit: with ARTILLERY none and EXIT resupply Kuze
## said the guns had gone, then that they'd fire supply canisters): a pick whose pack says "guns":
## false leaves no supply drop in the mission (its config or a supply_drop cue), and nothing briefed,
## shown or said mentions canisters or supply rounds.
const GUN_WORDS := ["canister", "supply round"]


static func _check_guns(m: Dictionary, def: Dictionary) -> Array:
	var why := ""
	for e in m.get("sortie_stages", []):
		var pk := pack(String(def["id"]), String(e["stage"]), String(e["variant"]))
		if pk.has("guns") and not bool(pk["guns"]):
			why = "%s:%s" % [e["stage"], e["variant"]]
	if why == "":
		return []
	var probs := []
	if (m.get("resupply", {}) as Dictionary).has("drop"):
		probs.append("%s (no guns) but the mission has a supply drop (resupply.drop)" % why)
	var said: Array = []  # [where, text]
	for b in m["story"]["beats"]:
		for c in b.get("cues", []):
			if String(c[1]) == "supply_drop":
				probs.append("%s (no guns) but %s fires a supply drop" % [why, b["id"]])
			elif String(c[1]) in ["barrage", "line_guns"]:
				probs.append("%s (no guns) but %s fires the guns (%s)" % [why, b["id"], c[1]])
			elif String(c[1]) in ["say", "urgent", "over"]:
				said.append([String(b["id"]), String(_known_lines.get(String(c[2]), ""))])
	for st in m.get("briefing", []):
		if st is Dictionary:
			said.append(["briefing", String(_known_lines.get("brief:" + String(st.get("line", "")), "")) + " " + JSON.stringify(st.get("do", [])) + " " + String(st.get("title", ""))])
	said.append(["params", JSON.stringify(m.get("params", []))])
	said.append(["facts", JSON.stringify(m.get("sortie_facts", []))])
	for q in said:
		var low := String(q[1]).to_lower()
		for w in GUN_WORDS:
			if low.contains(w):
				probs.append("%s (no guns) but %s mentions %ss: ...%s..." % [why, q[0], w, String(q[1]).substr(maxi(low.find(w) - 50, 0), 110)])
				break
	return probs


## One compiled sortie's problems (an empty list: it chains): every beat's "next" and until targets
## exist, the cues' groups exist, "@" placeholders and roles are all resolved, every stage with beats
## is reached from the first beat through the links, the chain reaches an "end_sortie" (the debrief),
## the abort path exists, and each stage's entry mode accepts how the stage before leaves the flight.
static func check(m: Dictionary, def: Dictionary) -> Array:
	var probs := []
	var beats := {}
	for b in m["story"]["beats"]:
		beats[String(b["id"])] = b
	var txt := JSON.stringify(m["story"]) + JSON.stringify(m.get("briefing", [])) + JSON.stringify(m.get("formations", [])) + JSON.stringify(m.get("allies", [])) + JSON.stringify(m.get("sortie_facts", []))
	if txt.contains("{front_") or txt.contains("{route_") or txt.contains("_name}") or txt.contains("{nest_"):
		probs.append("a place name not filled in ({...})")
	# Every line said and every briefing step's line exists.
	if _known_lines.is_empty():
		for f in ["res://data/radio_lines.json"] + Radio.EXTRA_LINES:
			var ls: Dictionary = _json(f).get("lines", {})
			for k in ls:
				_known_lines[k] = String(ls[k].get("en", "")) if ls[k] is Dictionary else ""  # (its English: the sense checks)
		for l in _json("res://data/briefing_lines.json").get("lines", []):
			_known_lines["brief:" + String(l["id"])] = String(l.get("en", ""))
	for b in m["story"]["beats"]:
		for c in b.get("cues", []):
			if String(c[1]) in ["say", "urgent", "over"] and not _known_lines.has(String(c[2])):
				probs.append("%s: no radio line %s" % [b["id"], c[2]])
	for st in m.get("briefing", []):
		if st.has("line") and not _known_lines.has("brief:" + String(st["line"])):
			probs.append("briefing: no line %s" % st["line"])
	probs.append_array(_check_guns(m, def))
	# The fire mission timed to the run in (the arty pick's "fire"): its lines exist, it's laid on a place.
	var fp: Dictionary = m["story"].get("fire_plan", {})
	for c in fp.get("cues", []):
		if String(c[1]) in ["say", "urgent", "over"] and not _known_lines.has(String(c[2])):
			probs.append("fire plan: no radio line %s" % c[2])
		if String(c[1]) == "barrage" and not (c[3] is Array):
			probs.append("fire plan: a barrage not laid on a place (%s)" % str(c[3]))
	if not fp.is_empty() and not (fp.get("approach") is Array and fp.get("battery") is Array):
		probs.append("fire plan: no approach / battery for the ETA")
	# The recharge window is the SL's call: CP's is out of play.
	if JSON.stringify(m["story"]["beats"]).contains("st_sj_cp_window"):
		probs.append("CP's window call (st_sj_cp_window) is in play: the window is the SL's")
	# The moving wave (the type's "march"): its group exists and its places were found.
	if def.has("march"):
		var mk: Dictionary = m["story"].get("march", {})
		if mk.is_empty() or not m["story"]["groups"].has(String(mk.get("group", ""))):
			probs.append("march: no group %s" % mk.get("group", "-"))
		elif (mk.get("pts", []) as Array).is_empty() or not (mk.get("toward") is Array):
			probs.append("march: no places move with the wave / nowhere to march to")
	# The way home is flown and talked down (the RTB's "winddown"), its lines there.
	var wd := false
	for b in m["story"]["beats"]:
		for c in b.get("cues", []):
			if String(c[1]) == "winddown":
				wd = true
		if b.has("until") and (b["until"] as Dictionary).has("winddown") and not JSON.stringify(b.get("cues", [])).contains("\"winddown\""):
			probs.append("%s: waits for a wind-down it never starts" % b["id"])
	if not wd:
		probs.append("no RTB wind-down (the 'winddown' cue)")
	for n in [1, 2, 3]:
		for o in ["clean", "loss", "withdraw"]:
			if not _known_lines.has("st_sj_wd_%02d_%s" % [n, o]):
				probs.append("wind-down: no radio line st_sj_wd_%02d_%s" % [n, o])
	for g in MissionStatus.LINES:
		if not _known_lines.has(String(MissionStatus.LINES[g])):
			probs.append("wind-down: no CP grade line %s" % MissionStatus.LINES[g])
	txt = txt.replace("\"@waypoint\"", "\"(waypoint)\"")  # ("@waypoint": a lead flying to its beat's own marker, resolved in flight: StoryRoute)
	for pat in ["\"@", "\"role:"]:
		var at := txt.find(pat)
		if at >= 0:
			probs.append("unresolved placeholder: ...%s..." % txt.substr(maxi(at - 40, 0), 80))
	for b in beats.values():
		var nx := String(b.get("next", ""))
		if b.has("next") and not beats.has(nx):
			probs.append("%s: next '%s' missing" % [b["id"], nx])
		for k in b.get("until", {}):
			var v = b["until"][k]
			if k in ["downed", "recalled", "found_to"] and not beats.has(String(v)):
				probs.append("%s: until %s -> '%s' missing" % [b["id"], k, v])
			if k == "slip" and not beats.has(String(v.get("to", ""))):
				probs.append("%s: until slip -> '%s' missing" % [b["id"], v.get("to", "")])
			if k == "supply":
				for kk in v:
					if v[kk] is String and not beats.has(String(v[kk])):  # (its "ammo" / "prop" thresholds are numbers, not beats)
						probs.append("%s: supply %s -> '%s' missing" % [b["id"], kk, v[kk]])
		for c in b.get("cues", []):
			if String(c[1]) in ["wake", "advance", "line_guns", "unlurk"] and not m["story"]["groups"].has(String(c[2])):
				probs.append("%s: cue %s on unknown group %s" % [b["id"], c[1], c[2]])
	probs.append_array(_check_marks(beats))
	# (a route that doubles back is moved on from at run time (Story._overshoot): counted for the validation's
	# note, not a failure)
	_doubleback_n += 1 if not _check_doubleback(beats).is_empty() else 0
	probs.append_array(Resupply.check(m, _known_lines))  # (the supply convoy / drop: places, groups, lines)
	var first := String(m["story"]["beats"][0]["id"])
	var reach := {first: true}
	var todo := [first]
	while not todo.is_empty():
		var id: String = todo.pop_back()
		var b: Dictionary = beats.get(id, {})
		var outs := []
		if b.has("next"):
			outs.append(String(b["next"]))
		for k in b.get("until", {}):
			if k in ["downed", "recalled", "found_to", "breach_to"]:
				outs.append(String(b["until"][k]))
			elif k == "slip":
				outs.append(String(b["until"][k].get("to", "")))
			elif k == "supply":
				for kk in b["until"][k]:
					if b["until"][k][kk] is String:
						outs.append(String(b["until"][k][kk]))
		for o in outs:
			if beats.has(o) and not reach.has(o):
				reach[o] = true
				todo.append(o)
	var stage_seen := {}
	var ends := false
	for id in reach:
		stage_seen[String(beats[id].get("stage", ""))] = true
		for c in beats[id].get("cues", []):
			if String(c[1]) == "end_sortie":
				ends = true
	for e in m.get("sortie_stages", []):
		var has_beats := false
		for b in beats.values():
			if String(b.get("stage", "")) == String(e["stage"]):
				has_beats = true
		if has_beats and not stage_seen.has(String(e["stage"])):
			probs.append("stage %s never reached" % e["stage"])
	if not ends:
		probs.append("never reaches the debrief (no end_sortie on the chain)")
	if not beats.has("rtb_abort"):
		probs.append("no rtb_abort (the bingo / no-ammo withdrawal has nowhere to go)")
	var prev := "ground"
	var type := String(def["id"])
	for e in m.get("sortie_stages", []):
		var pk := pack(type, String(e["stage"]), String(e["variant"]))
		if (pk.get("beats", []) as Array).is_empty():
			continue
		var want := String(pk.get("entry", {}).get("mode", "any"))
		if want != "any" and prev != "any" and want != prev:
			probs.append("stage %s/%s wants %s, the one before leaves %s" % [e["stage"], e["variant"], want, prev])
		prev = String(pk.get("exit", {}).get("mode", "any"))
	return probs
