extends RefCounted
## EVERY PROBLEM IN A CUSTOM MISSION'S FILE AT ONCE (the Developer 2026-12-22: "make any improvements for LLMs and their
## useability also"; Codex and GPT both asked for this one first). The game's own checks (variant.gd validate / check,
## placements.gd, op_director.gd) stop at the first problem, in words. This asks them again and again on a copy: each time it
## finds the part that problem is about by taking parts away until the answer changes, notes it, mends the copy and goes on. So
## there is one set of rules, never a second copy of them here, and a rule added there is reported here with nothing to do.
##   audit(doc) -> {"problems": [{"path", "problem", "value"?, "try"?, "allowed"?}], "warnings": [{"path", "warning"}]}
##   path: where in the file, "changes.place.add.tanks.type"; "try": the nearest value the game takes.
## No problems: the game flies it. Warnings never stop it flying: units in the sea, a reserve nothing brings on, an event the
## MISSION BUILDER shows but can't edit.
## The kit's check-operation.cmd prints it (mission_job.gd) and the MISSION BUILDER shows the first of it (operations_page.gd).

const Ops := preload("res://scripts/custom_missions/variant.gd")
const Place := preload("res://scripts/custom_missions/placements.gd")
const OpDirector := preload("res://scripts/custom_missions/op_director.gd")
const Objectives := preload("res://scripts/custom_missions/objectives.gd")
const MOST := 60  # (problems looked for in each part)
const START_CLEAR := 1200.0  # m: BETA this near the START POINT are warned of (a sleeping herd wakes at 1.2 km)
const HOLD_NEAR := 2000.0  # m: a TSF FLIGHT on HOLD with no enemy's way this near it is warned of
const TOP := ["format", "title", "author", "briefing", "base", "zone", "grade", "seed", "changes", "sounds"]
const PARTS := ["place", "director", "objectives", "events"]  # (looked through piece by piece; every other change is one value)
## What a mended copy gets where a needed field is missing or wrong, so the rest of that piece is still looked at.
const MEND := {"at": [0, 0], "count": 1, "rate": 60, "type": "mbt", "prefab": "strongpoint", "kind": "ally"}

var doc := {}
var problems: Array = []
var warnings: Array = []
var st := {}  # the compiled mission the file changes
var _sets_out := false  # the wave sets are out of the copy, all of them (too many BETA kept ready)
var _set_names := []  # the file's own wave sets, as it came
var _dropped := {}  # ids taken out of the copy: a problem about one of them isn't the file's


static func audit(d: Dictionary) -> Dictionary:
	var a := new()
	a._run(d)
	return {"problems": a.problems, "warnings": a.warnings}


func _run(d: Dictionary) -> void:
	doc = d.duplicate(true)
	if not _top():
		return
	var ch: Dictionary = doc["changes"]
	_set_names = OpDirector.sets_of(ch.get("director", {})).keys()
	if ch.has("place"):
		_place(func() -> String: return Place.check_shape(ch["place"]) if ch.has("place") else "")
	if ch.has("director"):
		_sets(func() -> String: return OpDirector.check_shape(ch["director"]) if ch.has("director") else "")
	if ch.has("objectives"):
		_goals(func() -> String: return Objectives.check(ch["objectives"]) if ch.has("objectives") else "")
	if ch.has("events"):
		_events(func() -> String: return _all_events(ch) if ch.has("events") else "")
	# (what's left passes piece by piece: the rules between the pieces, a moved unit's fixed seed)
	var e := Ops.validate(doc)
	if e != "":
		var fixed_seed := e.contains("fixed seed")
		_add("seed" if fixed_seed else "changes", e, doc.get("seed") if fixed_seed else null, 1 if fixed_seed else null)
		if fixed_seed:
			doc["seed"] = 1
	if Ops.validate(doc) != "":
		return
	st = Ops.stock(doc)
	var pl: Dictionary = ch.get("place", {})
	if ch.has("director"):
		_sets(func() -> String: return OpDirector.check_targets(st, ch["director"], pl) if ch.has("director") else "")
	if ch.has("place"):
		_place(func() -> String: return Place.check_targets(st, ch["place"]) if ch.has("place") else "")
	if ch.has("objectives"):
		_goals(func() -> String: return Objectives.check_targets(ch["objectives"], st, pl) if ch.has("objectives") else "")
	if ch.has("events"):
		_events(func() -> String: return Place.check_events(ch["events"], st, ch.get("place", {})) if ch.has("events") else "")
	if problems.is_empty():
		_warn(ch)


static func _all_events(ch: Dictionary) -> String:
	var e := Place.check_events(ch["events"], {})
	return e if e != "" else Objectives.check_events(ch)


## The mission's own objectives (objectives.gd), one at a time.
func _goals(err: Callable) -> void:
	var ch: Dictionary = doc["changes"]
	for _n in MOST:
		var e: String = err.call()
		if e == "":
			return
		var l = ch["objectives"].get("list") if ch["objectives"] is Dictionary else null
		var i := -1
		for k in (l.size() if l is Array else 0):
			var id := str(l[k].get("id", "")) if l[k] is Dictionary else ""
			if (id != "" and e.begins_with(id + ":")) or (i < 0 and e.begins_with("Every objective") and not Objectives.is_id(id)):
				i = k
			if e.begins_with("Two objectives") and e.ends_with(" " + id):
				i = k  # (the last of them)
		var path := "changes.objectives.list[%d]" % i
		if i < 0:
			var k := ""
			for x in ["win", "fail"]:
				if ch["objectives"] is Dictionary and e.contains(": %s must" % x):
					k = x
			_add("changes.objectives" + ("." + k if k != "" else ""), e, null, {"win": "all", "fail": "lose"}.get(k), {"win": Objectives.WIN, "fail": Objectives.FAIL}.get(k, []))
			if k == "":
				ch.erase("objectives")
				_dropped["objectives"] = "-"
				_no_goals()
				return
			ch["objectives"].erase(k)
			continue
		if e.begins_with("Every objective") or e.begins_with("Two objectives"):
			_add(path + ".id", e, null, "objective_%d" % (i + 1))
			if l[i] is Dictionary:
				l[i]["id"] = "objective_%d" % (i + 101)
			else:
				l.remove_at(i)
			continue
		var said := e.substr(e.find(": ") + 2)
		var f := ""
		for k in l[i]:
			if k != "id" and said.contains("\"%s\"" % k):
				f = String(k)
		_add(path + ("." + f if f != "" else ""), said, l[i].get(f), _near(f, Objectives.KEYS) if f != "" and not f in Objectives.KEYS else null)
		if f == "words" or f == "":
			l[i]["words"] = "OBJECTIVE"
		else:
			l[i].erase(f)


## The objectives are out of the copy for what's just been told: so is what the events do with them.
func _no_goals() -> void:
	var evs = (doc["changes"] as Dictionary).get("events")
	for e in (evs if evs is Array else []):
		if e is Dictionary and e.get("when") is Dictionary:
			e["when"].erase("objectives")
		if e is Dictionary and e.get("do") is Array:
			e["do"] = e["do"].map(func(c): return ["objective", "-"] if c is Array and not c.is_empty() and str(c[0]) in Objectives.ACTS else c)


func _add(path: String, problem: String, value = null, try_ = null, allowed: Array = []) -> void:
	if _sets_out and problem.contains("no waves of its own: give it a wave set"):
		return  # (it has some: they're out of the copy for a problem already told)
	var words := problem.replace(",", " ").replace("(", " ").replace(")", " ").split(" ")
	for id in _dropped:
		if path != String(_dropped[id]) and (words.has("op_" + String(id)) or problem.contains("called %s" % id) or problem.contains("names %s" % id) or problem.ends_with("not %s" % id)):
			return
	var p := {"path": path, "problem": problem}
	if value != null:
		p["value"] = value
	if try_ != null and not (try_ is String and try_ == ""):
		p["try"] = try_
	if not allowed.is_empty() and allowed.size() <= 40:
		p["allowed"] = allowed
	if not problems.any(func(q): return q["path"] == path and q["problem"] == problem):
		problems.append(p)


# --- the file's own fields ------------------------------------------------------------------------

## False: the mission itself can't be told, so nothing in it can be looked at.
func _top() -> bool:
	if String(str(doc.get("format", ""))) != Ops.FORMAT:
		_add("format", "The file's format must be %s" % Ops.FORMAT, doc.get("format"), Ops.FORMAT)
		doc["format"] = Ops.FORMAT
	if not doc.get("changes", {}) is Dictionary:
		_add("changes", "\"changes\" must be an object", null, {})
		doc["changes"] = {}
	doc.get_or_add("changes", {})
	for k in doc.keys():
		if String(k) in PARTS + Ops.CHANGE_KEYS:
			_add(String(k), "\"%s\" goes inside \"changes\"" % k, null, "changes.%s" % k)
			if not (doc["changes"] as Dictionary).has(k):
				doc["changes"][k] = doc[k]
			doc.erase(k)
		elif not String(k) in TOP and not String(k).begins_with("_"):
			_add(String(k), "Unknown field \"%s\"" % k, null, _near(String(k), TOP))
			doc.erase(k)
	var ids := Ops.bases().map(func(b): return String(b["id"]))
	if Ops.base(str(doc.get("base", ""))).is_empty():
		var to := _near(str(doc.get("base", "")), ids)
		_add("base", "No such mission in this version of the game", doc.get("base"), to, ids)
		if to == "":
			return false
		doc["base"] = to
	var b: Dictionary = Ops.base(String(doc["base"]))
	var zones := (b["zones"] as Array).map(func(z): return String(z["zone"]))
	if not zones.has(str(doc.get("zone", ""))):
		_add("zone", "%s doesn't fly on that map" % b["name"], doc.get("zone"), _near(str(doc.get("zone", "")), zones, true), zones)
		doc["zone"] = zones[0]
	if str(doc.get("grade", "")) != "" and not (b["grades"] as Array).has(str(doc["grade"])):
		_add("grade", "%s has no such grade" % b["name"], doc["grade"], String(b["grade"]), b["grades"])
		doc["grade"] = b["grade"]
	# The one-value changes, each on the good file: whichever one's leaving changes the answer is the one meant.
	var ch: Dictionary = doc["changes"]
	var held := {}
	for k in PARTS:
		if ch.has(k):
			held[k] = ch[k]
			ch.erase(k)
	for _n in MOST:
		var e := Ops.validate(doc)
		if e == "":
			break
		var who := ""
		for k in ch.keys():
			var v = ch[k]
			ch.erase(k)
			var now := Ops.validate(doc)
			ch[k] = v
			if now != e and (who == "" or e.contains("\"%s\"" % k)):
				who = String(k)
		if who != "":
			var known: bool = who in Ops.CHANGE_KEYS
			_add("changes." + who, e, ch[who], _value_for(e, ch[who]) if known else _near(who, Ops.CHANGE_KEYS), _allowed(who, "") if known else Ops.CHANGE_KEYS)
			ch.erase(who)
		elif e.begins_with("The seed"):
			var moved: bool = held.get("place") is Dictionary and (held["place"].has("update") or held["place"].has("remove"))
			_add("seed", e, doc.get("seed"), 1 if moved else "fresh")
			doc["seed"] = 1 if moved else "fresh"
		elif e.begins_with("Sounds:"):
			_add("sounds", e)
			doc.erase("sounds")
		elif e.contains("\"author\"") or e.contains("\"briefing\""):
			var k := "author" if e.contains("\"author\"") else "briefing"
			var v := str(doc.get(k, "")).strip_edges()
			_add(k, e, doc.get(k), v.left(Ops.AUTHOR_MAX) if k == "author" else "\n".join(Array(v.split("\n", false)).slice(0, Ops.BRIEF_LINES)).left(Ops.BRIEF_MAX))
			doc.erase(k)
		elif e.contains("title"):
			_add("title", e, doc.get("title"), String(b["name"]) if str(doc.get("title", "")).strip_edges() == "" else str(doc["title"]).left(60))
			doc["title"] = "MISSION"
		else:
			_add("changes", e)
			break
	ch.merge(held)
	return true


# --- the pieces: placed units, wave sets, events ----------------------------------------------------

func _place(err: Callable) -> void:
	var pl = (doc["changes"] as Dictionary)["place"]
	if not pl is Dictionary:
		_add("changes.place", "\"place\" must be an object with add, update and remove")
		doc["changes"].erase("place")
		return
	for k in pl.keys():
		if not k in ["add", "update", "remove"]:
			_add("changes.place." + String(k), "Unknown part of \"place\"", null, _near(String(k), ["add", "update", "remove"]))
			pl.erase(k)
	for k in ["add", "update", "remove"]:
		if pl.has(k) and not (pl[k] is Array if k == "remove" else pl[k] is Dictionary):
			_add("changes.place." + k, "\"%s\" must be %s" % [k, "a list of ids" if k == "remove" else "an object: id -> its fields"])
			pl.erase(k)
	for _n in MOST:
		var e: String = err.call()
		if e == "":
			return
		var hit := false
		for part in ["add", "update"]:
			var id := _named(e, pl.get(part, {}))
			if id != "":
				hit = _piece(pl[part], id, "changes.place.%s.%s" % [part, id], e, err)
				break
		if not hit:
			for i in (pl.get("remove", []) as Array).size():
				var r := str(pl["remove"][i])
				if e.begins_with(r + " "):
					_add("changes.place.remove[%d]" % i, e, r, _near(r, _stock_ids(), true))
					(pl["remove"] as Array).remove_at(i)
					hit = true
					break
		if not hit:
			# (a limit on how many: the last of that kind goes till it fits)
			_add("changes.place.add", e)
			var many := {"enemy TSF": "enemy_tsf", "start point": "start", "forward command": "fcp", "FARP": "farp", "supply container": "supply", "respawn": "respawn", "pod drop": "pod_drop", "TSF flight": "flight", "Heavy": "heavy", "Laser-class": "laser", "Fort": "fort", "big BETA": "big", "BETA generator": "generator"}
			var kind := ""
			for w in many:
				if kind == "" and e.contains(String(w)):
					kind = many[w]
			var add: Dictionary = pl.get("add", {})
			var gone := false
			for id in add.keys():
				if not gone and (kind == "" or str(add[id].get("kind", "")) == kind):
					_dropped[id] = "-"
					add.erase(id)
					gone = true
			if not gone:
				return
			for _m in MOST:
				if err.call() != e:
					break
				for id in add.keys():
					if String(add[id].get("kind", "")) == kind:
						_dropped[id] = "-"
						add.erase(id)
						break


func _sets(err: Callable) -> void:
	var ch: Dictionary = doc["changes"]
	for _n in MOST:
		var e: String = err.call()
		if e == "":
			return
		var d = ch["director"]
		var id := _named(e, OpDirector.sets_of(d))
		if id != "" and _piece(d["sets"], id, "changes.director.sets." + id, e, err):
			continue
		var k := ""
		if d is Dictionary:
			for x in d:
				if e.contains("\"%s\"" % x) or e.contains(": %s (" % x):
					k = String(x)
		_add("changes.director" + ("." + k if k != "" else ""), e)
		if k != "":
			(d as Dictionary).erase(k)
		else:
			for s in _set_names:
				_dropped[s] = "-"
			_sets_out = true
			ch.erase("director")
			return


## The id a message is about, of the ones there ("tanks: no unit type tnk", "tanks isn't in this mission").
func _named(e: String, of) -> String:
	var best := ""
	if of is Dictionary:
		for k in of:
			var s := String(k)
			if s.length() > best.length() and (e.begins_with(s + ":") or e.begins_with(s + " ") or e.contains("(%s)" % s) or e.ends_with(": " + s)):
				best = s
	return best


## One problem in one placed unit or wave set: which field, what to put there. The copy's field is mended (or the piece taken
## out, when no field answers for it) and the search goes on.
func _piece(of: Dictionary, id: String, path: String, e: String, err: Callable) -> bool:
	var it = of[id]
	var said := e.trim_prefix(id + ": ").trim_prefix(id + " ")
	if not it is Dictionary:
		_add(path, said)
		of.erase(id)
		return true
	var need := RegEx.create_from_string("needs an? \\w*\\s*\"(\\w+)\"|needs \"(\\w+)\"").search(said)
	if need != null and not it.has(need.get_string(1) + need.get_string(2)):
		var f := need.get_string(1) + need.get_string(2)
		_add(path + "." + f, said, null, _default(f, it))
		if f in ["at", "count", "type", "prefab", "beta", "rate"]:
			it[f] = _default(f, it)
		else:
			_drop(of, id, path)
		return true
	# The field: taken away, the answer changes (a needed one's leaving always does, so that alone says nothing), or the
	# message is in so many words about it.
	if said.begins_with("needs a kind"):
		# (the kind its other fields belong to, the likeliest name of those)
		var fit := Place.KINDS.filter(func(k): return it.keys().all(func(f): return f == "kind" or f in Place.fields_of(k)))
		var k := _near(str(it.get("kind", "")), fit, true)
		_add(path + ".kind", said, it.get("kind"), k, Place.KINDS)
		if k == "":
			_drop(of, id, path)
		else:
			it["kind"] = k
		return true
	var field := ""
	var most := 0
	for f in it.keys():
		if f == "kind":
			continue
		var v = it[f]
		it.erase(f)
		var now: String = err.call()
		it[f] = v
		var score := 0 if now == e else (2 if _about(said, String(f)) else 0) + (0 if now.contains("needs \"%s\"" % f) or now.contains("needs a kind") else 1)
		if score > most:
			most = score
			field = String(f)
	if field == "":
		_add(path, said)
		_drop(of, id, path)
		return true
	var kind := str(it.get("kind", ""))
	if said.contains("has no \"%s\"" % field):
		_add(path + "." + field, said, it[field], _near(field, _fields_of(kind, path)), _fields_of(kind, path))
		it.erase(field)
		return true
	if field == "classes":
		# (a mod's BETA classes: the nearest ids and shares, else left out; never the whole herd for them)
		var cs = BetaClasses.mend(it[field])
		_add(path + "." + field, said, it[field], cs, BetaClasses.ids())
		it.erase(field)
		if cs != null:
			it[field] = cs
			if _about(err.call(), field):
				it.erase(field)
		return true
	var allowed := _allowed(field, kind) if not said.contains("can't drive a route") else Place.DRIVERS
	var to = _near(str(it[field]), allowed, true) if not allowed.is_empty() and not it[field] is Array else _value_for(said, it[field])
	_add(path + "." + field, said, it[field], to, allowed)
	if field in ["at", "count", "type", "prefab", "beta", "rate"] or to != null:
		it[field] = to if to != null else _default(field, it)
		if err.call() == e:
			_drop(of, id, path)
	else:
		it.erase(field)
	return true


func _about(said: String, f: String) -> bool:
	var words: Array = {"type": ["unit type", "can't drive a route"], "mix": ["herd mix"], "orders": ["no orders"], "prefab": ["no defence"], "count": ["count must", "a flight is"],
		"pace": ["no pace"], "target": ["to attack"], "beta": ["no big BETA"]}.get(f, [])
	return said.contains("\"%s\"" % f) or words.any(func(w): return said.contains(String(w)))


func _drop(of: Dictionary, id: String, path: String) -> void:
	_dropped[id] = path
	of.erase(id)


func _events(err: Callable) -> void:
	var ch: Dictionary = doc["changes"]
	if not ch["events"] is Array:
		_add("changes.events", "\"events\" must be a list")
		ch.erase("events")
		return
	var evs: Array = ch["events"]
	var at := range(evs.size())  # (its place in the file, as the copy loses some)
	for _n in MOST:
		var e: String = err.call()
		if e == "":
			return
		var i := -1
		for k in evs.size():
			if evs[k] is Dictionary and str(evs[k].get("id", "")) != "" and e.begins_with(str(evs[k]["id"]) + ":"):
				i = k
		if i < 0 and e.begins_with("Every event"):
			for k in evs.size():
				if i < 0 and (not evs[k] is Dictionary or str(evs[k].get("id", "")) == ""):
					i = k
			_add("changes.events[%d].id" % at[i], e, null, "event_%d" % (at[i] + 1))
			if evs[i] is Dictionary:
				evs[i]["id"] = "event_%d" % (at[i] + 1)
			else:
				evs.remove_at(i)
				at.remove_at(i)
			continue
		if i < 0 and e.begins_with("Two events"):
			var seen := {}
			for k in evs.size():
				var id := str(evs[k].get("id", "")) if evs[k] is Dictionary else ""
				if i < 0 and id != "" and seen.has(id):
					i = k
				seen[id] = true
			_add("changes.events[%d].id" % at[i], e, evs[i]["id"], "%s_2" % evs[i]["id"])
			evs[i]["id"] = "%s_%d" % [evs[i]["id"], i + 100]  # (one no later event of the file names)
			continue
		if i < 0:
			_add("changes.events", e)
			return
		_event(evs, at, i, e, err)


func _event(evs: Array, at: Array, i: int, e: String, err: Callable) -> void:
	var ev: Dictionary = evs[i]
	var id := str(ev["id"])
	var said := e.trim_prefix(id + ": ")
	var path := "changes.events[%d]" % at[i]
	var keys: Array = Place.EVENT_KEYS
	# Each part of it taken away in turn: the one whose leaving changes the answer.
	for k in ev.keys():
		if String(k) in ["id", "when", "do"]:
			continue
		var v = ev[k]
		ev.erase(k)
		var now: String = err.call()
		if now != e:
			var to = _near(String(k), keys) if not k in keys else _value_for(said, v)
			if k == "after" and not v is Array:
				to = [str(v)]
			elif k == "after" and said.contains("names "):
				to = _near(said.get_slice("names ", 1).get_slice(",", 0), evs.slice(0, i).map(func(x): return str(x["id"])), true)
			_add("%s.%s" % [path, k], said, v, to)
			return
		ev[k] = v
	var w = ev.get("when", {})
	if w is Dictionary:
		for k in w.keys():
			var v = w[k]
			w.erase(k)
			var now: String = err.call()
			if now != e:
				var allowed := []
				var to = null
				if not k in Place.WHEN:
					allowed = Place.WHEN
					to = _near(String(k), allowed, true)
				elif k in ["beat", "reached"]:
					allowed = _beats()
					to = _near(str(v), allowed, true)
				elif v is Dictionary:
					var ref := str(v.get("who", v.get("of", "")))
					allowed = _refs(String(k))
					to = _near(ref, allowed, true)
				_add("%s.when.%s" % [path, k], said, v, to, allowed)
				if not Place.COUNTS.any(func(x): return w.has(x)):
					ev.erase("show")  # (it was about what's just been told)
				return
			w[k] = v
	elif ev.has("when"):
		_add(path + ".when", said, null, {})
		ev.erase("when")
		return
	var acts = ev.get("do", [])
	if acts is Array:
		for j in acts.size():
			var c = acts[j]
			acts[j] = ["objective", "-"]
			var now: String = err.call()
			if now != e:
				_add("%s.do[%d]" % [path, j], said, c, _act_try(c), _act_allowed(c))
				return
			acts[j] = c
	_add(path + (".do" if said.contains("\"do\"") else ""), said)
	_dropped[id] = path
	evs.remove_at(i)
	at.remove_at(i)


## What an action could have been: the nearest action name, or the same action naming the nearest thing there is.
func _act_try(c):
	if not c is Array or c.is_empty():
		return ["objective", "HOLD THE LINE"]
	var out: Array = (c as Array).duplicate()
	if not Place.DO.has(str(c[0])):
		out[0] = _near(str(c[0]), Place.DO.keys(), true)
		return out
	var allowed := _act_allowed(c)
	if allowed.is_empty() or c.size() < 2:
		return null
	if str(c[0]) == "waves" and allowed.has(str(c[1])) and c.size() > 2:
		out[2] = "off" if str(c[2]).to_lower() in ["false", "stop", "0"] else "on"
		return out
	out[1] = _near(str(c[1]), allowed, true)
	if str(c[0]) == "teleport":
		var q = c[2] if c.size() > 2 else null
		out.resize(3)
		out[2] = q.map(func(x): return clampi(int(x), int(-Place.MAP_HALF) + 100, int(Place.MAP_HALF) - 100)) if q is Array and q.size() == 2 and q.all(func(x): return x is float or x is int) else [0, 0]
		if c.size() > 3 and (c[3] is float or c[3] is int) and float(c[3]) > 0.0:
			out.append(clampf(float(c[3]), BetaDrop.HEIGHT[0], BetaDrop.HEIGHT[1]))
	return out if str(out[1]) != "" else null


func _act_allowed(c) -> Array:
	if not c is Array or c.is_empty() or not Place.DO.has(str(c[0])):
		return Place.DO.keys()
	var add: Dictionary = ((doc["changes"] as Dictionary).get("place", {}) as Dictionary).get("add", {})
	var mine := func(kinds: Array) -> Array:
		return add.keys().filter(func(k): return String(add[k].get("kind", "")) in kinds and bool(add[k].get("reserve", false))).map(func(k): return "op_" + String(k))
	match str(c[0]):
		"ally_spawn":
			return mine.call(["ally"]) + (st.get("allies_later", {}) as Dictionary).keys()
		"release":
			return mine.call(["herd"])
		"raise":
			return mine.call(["heavy", "fort"])
		"teleport":
			return add.keys().filter(func(k): return String(add[k].get("kind", "")) in ["herd", "laser"]).map(func(k): return "op_" + String(k))
		"tsf_spawn":
			return mine.call(["enemy_tsf"])
		"waves":
			return _set_names + ["mission"] + add.keys().filter(func(k): return String(add[k].get("kind", "")) == "generator").map(func(k): return "op_" + String(k))
		"ally_order":
			return _convoys().map(func(x): return String(x).substr(5)) if c.size() > 2 and str(c[2]) in ["drive", "stop"] else _allies()
		"wake", "advance":
			return _groups()
		"say", "urgent":
			return Place._op_lines().keys() + ([] if _foes().is_empty() else Place.TSF_LINES)
		"pilotsay":
			return Place.PilotSays.lines().keys()
		"music":
			return Place.music().map(func(t): return String(t[0]))
		"obj_add", "obj_done", "obj_fail":
			return Objectives.list(doc["changes"]).map(func(o): return String(o["id"]))
	return []


# --- what there is to name --------------------------------------------------------------------------

func _beats() -> Array:
	return ((st.get("story", {}) as Dictionary).get("beats", []) as Array).map(func(b): return String((b as Dictionary).get("id", "")))


func _allies() -> Array:
	var out := (st.get("allies", []) as Array).map(func(a): return String((a as Dictionary).get("name", "")))
	var add: Dictionary = ((doc["changes"] as Dictionary).get("place", {}) as Dictionary).get("add", {})
	return out + add.keys().filter(func(k): return String(add[k].get("kind", "")) == "ally").map(func(k): return "op_" + String(k))


func _groups() -> Array:
	var add: Dictionary = ((doc["changes"] as Dictionary).get("place", {}) as Dictionary).get("add", {})
	var story: Dictionary = st.get("story", {})
	var pool := ((story.get("director", {}) as Dictionary).get("pool", []) as Array).map(func(p): return String((p as Dictionary).get("group", "")))
	return (story.get("groups", {}) as Dictionary).keys().filter(func(g): return not pool.has(String(g))) \
		+ add.keys().filter(func(k): return String(add[k].get("kind", "")) in ["herd", "laser"]).map(func(k): return "op_" + String(k))


## The maker's convoys and enemy TSFs, as events name them.
func _convoys() -> Array:
	var add: Dictionary = ((doc["changes"] as Dictionary).get("place", {}) as Dictionary).get("add", {})
	return add.keys().filter(func(k): return String(add[k].get("kind", "")) == "ally" and String(add[k].get("orders", "")) == "convoy").map(func(k): return "ally:op_" + String(k))


func _foes() -> Array:
	var add: Dictionary = ((doc["changes"] as Dictionary).get("place", {}) as Dictionary).get("add", {})
	var out := add.keys().filter(func(k): return String(add[k].get("kind", "")) == "enemy_tsf").map(func(k): return "tsf:op_" + String(k))
	return ["tsf"] + out if not out.is_empty() else out


## What a condition can be about ("loss", "enter", "arrive").
func _refs(cond: String) -> Array:
	if cond == "arrive":
		return _convoys() + _foes()
	var loss := cond == "loss"
	var out: Array = ["flight"] if loss else ["player", "flight", "beta"]
	for a in _allies():
		out.append("ally:" + String(a))
	out.append_array(_foes().filter(func(f): return loss or String(f) != "tsf"))
	if loss:
		for g in _groups():
			out.append("group:" + String(g))
		var add: Dictionary = ((doc["changes"] as Dictionary).get("place", {}) as Dictionary).get("add", {})
		for id in add:
			if String(add[id].get("kind", "")) in ["fcp", "farp", "defence"]:
				out.append("post:op_" + String(id))
			elif String(add[id].get("kind", "")) in ["fort", "heavy"]:
				out.append("%s:op_%s" % [add[id]["kind"], id])
			elif Place.fort_like(add[id]):
				out.append("fort:op_" + String(id))  # (a Fort-Laser)
	return out


func _stock_ids() -> Array:
	return Place.placeables(st).map(func(p): return String(p["id"])) if not st.is_empty() else []


func _allowed(field: String, kind: String) -> Array:
	match field:
		"kind":
			return Place.KINDS
		"type":
			return Place.ALLY_TYPES
		"prefab":
			return Place.DEFENCES
		"mix":
			return Place.HERDS.keys()
		"orders":
			return Place.HERD_ORDERS if kind == "herd" else (Place.FLIGHT_ORDERS if kind == "flight" else (Place.TSF_ORDERS if kind == "enemy_tsf" else Place.ALLY_ORDERS))
		"class":
			return Place.TSF_CLASSES
		"beta":
			return BetaBig.ids()
		"weather":
			return Weather.PRESETS.keys()
		"time_of_day":
			return Weather.TIMES
		"tunnel_start":
			return Ops.TUNNEL_STARTS.keys()
		"tunnel_win":
			return Ops.TUNNEL_WINS
		"squad_style":
			return Ops.SQUAD_STYLES
		"insertion":
			return Ops.INSERTIONS
		"pvp":
			return Ops.PVP_MODES
		"pace":
			return OpDirector.sets_of((doc["changes"] as Dictionary).get("director", {})).keys() + (Place.paces(st) if not st.is_empty() else [])
		"target":
			var add: Dictionary = ((doc["changes"] as Dictionary).get("place", {}) as Dictionary).get("add", {})
			return add.keys().filter(func(k): return String(add[k].get("kind", "")) == "herd")
	return []


func _fields_of(kind: String, path: String) -> Array:
	return OpDirector.KEYS if path.contains(".director.") else Place.fields_of(kind if kind != "" else path.get_slice(".update.", 1).get_slice(":", 0))


func _default(field: String, it: Dictionary):
	if field == "count":
		return {"herd": 300, "flight": 4, "ally": 4, "enemy_tsf": 4, "generator": 100}.get(String(it.get("kind", "")), 1)
	if field == "beta":
		return BetaBig.ids()[0] if not BetaBig.ids().is_empty() else null
	return MEND.get(field)


# --- the nearest good value -------------------------------------------------------------------------

## The nearest of these names. "" when none is anything like it (or, with `any`, the first).
static func _near(s: String, of: Array, any := false) -> String:
	var best := ""
	var top := 0.34
	var low := s.to_lower()
	for o in of:
		var t := String(o)
		var k := low.similarity(t.to_lower())
		if low.length() > 2 and (t.to_lower().contains(low) or (t.length() > 2 and low.contains(t.to_lower()))):
			k += 0.4
		if k > top:
			top = k
			best = t
	return best if best != "" or not any or of.is_empty() else String(of[0])


## From the message's own words: "10 to 800" brings a number inside, "true or false" makes one of them.
static func _value_for(said: String, v):
	if said.contains("true or false"):
		return str(v).to_lower() in ["true", "1", "1.0", "yes", "on"]
	var r := RegEx.create_from_string("(-?[0-9.]+) to (-?[0-9.]+)( minutes)?").search(said)
	if r != null:
		var k := 60.0 if r.get_string(3) != "" else 1.0
		var lo := float(r.get_string(1)) * k
		var hi := float(r.get_string(2)) * k
		var n := clampf(float(v), lo, hi) if v is float or v is int or (v is String and v.is_valid_float()) else lo
		return int(n) if n == floorf(n) else n
	if v is Array and v.size() == 2 and v.all(func(x): return x is float or x is int) and said.contains("map"):
		return v.map(func(x): return clampi(int(x), int(-Place.MAP_HALF) + 100, int(Place.MAP_HALF) - 100))
	return null


# --- it flies, but ------------------------------------------------------------------------------------

func _warn(ch: Dictionary) -> void:
	var pl: Dictionary = ch.get("place", {})
	var add: Dictionary = pl.get("add", {})
	var evs: Array = ch.get("events", [])
	var crowd := Place.crowd_warning(st, pl, ch)
	if crowd != "":
		_warning("changes.place", crowd)
	var many := Place.laser_warning(pl)
	if many != "":
		_warning("changes.place", many)
	var on := {}
	for e in evs:
		for c in e.get("do", []):
			if String(c[0]) == "ally_order" and str(c[2] if c.size() > 2 else "") == "drive":
				on["go:" + String(c[1]).trim_prefix("op_")] = true
			if String(c[0]) in ["ally_spawn", "release", "raise", "tsf_spawn"]:
				on[String(c[1]).trim_prefix("op_")] = true
			elif String(c[0]) == "waves" and str(c[2]) == "on":
				on["set:" + String(c[1])] = true
	for id in add:
		if bool(add[id].get("reserve", false)) and not on.has(id):
			_warning("changes.place.add." + String(id), "It's a reserve and no event brings it on, so it never arrives: add an event with [\"%s\", \"op_%s\"]" % [
				{"ally": "ally_spawn", "herd": "release", "enemy_tsf": "tsf_spawn"}.get(String(add[id].get("kind", "")), "raise"), id])
		if bool(add[id].get("off", false)) and not on.has("set:op_" + String(id)):
			_warning("changes.place.add." + String(id), "It's off and no event turns it on, so no BETA come up: add an event with [\"waves\", \"op_%s\", \"on\"]" % id)
		if bool(add[id].get("waits", false)) and not on.has("go:" + String(id)):
			_warning("changes.place.add." + String(id), "It waits and no event sends it off, so it never drives: add an event with [\"ally_order\", \"op_%s\", \"drive\"]" % id)
	var sets := OpDirector.sets_of(ch.get("director", {}))
	for k in sets:
		if not bool(sets[k].get("start", true)) and not on.has("set:" + String(k)):
			_warning("changes.director.sets." + String(k), "It doesn't start with the mission and no event switches it on: add an event with [\"waves\", \"%s\", \"on\"]" % k)
	var least := {"barrage": [4, "a battery, a place, a radius and seconds"], "bombers": [1, "a BETA group"], "advance": [2, "where to: a place, [x, z] or \"flight\""], "alarm": [4, "a track and its timing"]}
	for i in evs.size():
		var acts: Array = evs[i].get("do", [])
		for j in acts.size():
			var l: Array = least.get(String(acts[j][0]), [0, ""])
			if acts[j].size() - 1 < int(l[0]):
				_warning("changes.events[%d].do[%d]" % [i, j], "[\"%s\"%s] does nothing without %s" % [acts[j][0], ", ..." if acts[j].size() > 1 else "", l[1]])
	var beats := _beats()
	var by_goals := Objectives.wins_by_all(ch)
	var ends := evs.any(func(e): return (e.get("do", []) as Array).any(func(c): return String(c[0]) == "win")) or by_goals
	_objectives(ch, evs)
	if beats.size() <= 1 and not ends and Ops.kill_goal(ch) == 0:
		_warning("changes.events", "Nothing wins this mission: it goes on until your flight is lost or you leave. Add an event that does [\"win\"]")
	elif beats.size() <= 1 and by_goals and Ops.kill_goal(ch) == 0 and not Ops.PlayerScale.wins(ch, st):
		_warning("changes.objectives", "Nothing can win this mission: its objectives can't all be done, and no event that does [\"win\"] can happen")
	elif beats.size() <= 1 and ends and Ops.kill_goal(ch) == 0 and not _wins_whatever_comes(evs, add):
		_warning("changes.events", "Every win here goes by luck (\"chance\", \"one_of\"), so some flights can have no way to win. Give it one that doesn't")
	if not ends and Ops.kill_goal(ch) == 0 and not evs.any(func(e): return (e.get("do", []) as Array).any(func(c): return String(c[0]) in ["unmark", "lose"])):
		# (the lead's at the mark, so a stage of the mission's own that waits for the flight to arrive somewhere never ends: Story._op_there)
		var stages: Array = (st.get("story", {}) as Dictionary).get("beats", [])
		for i in evs.size():
			if not (evs[i].get("do", []) as Array).any(func(c): return String(c[0]) == "mark" or (String(c[0]) == "objective" and c.size() > 2 and c[2] is Array)):
				continue
			var w: Dictionary = evs[i].get("when", {})
			var waits := stages.slice(maxi(0, beats.find(String(w.get("reached", w.get("beat", "")))))).filter(func(b): return (b.get("until", {}) as Dictionary).has("arrive") and not (b["until"] as Dictionary).has("t"))
			if not waits.is_empty():
				_warning("changes.events[%d]" % i, "The AI flight lead goes to this mark and stays. The mission's stage %s waits for the flight at its own place, so it won't end until you get there yourself or an event does [\"unmark\"]" % waits[0]["id"])
				break
	var foes := bool((st.get("story", {}) as Dictionary).get("open_map", false)) and (not sets.is_empty() \
		or add.values().any(func(it): return String((it as Dictionary).get("kind", "")) in ["herd", "heavy", "fort", "laser", "enemy_tsf", "big", "generator"]))
	var rearm := evs.any(func(e): return (e.get("do", []) as Array).any(func(c): return String(c[0]) == "supply_drop")) \
		or (add.values().any(func(it): return Place.rearms(it)))
	if foes and not rearm:
		_warning("changes.events", "This map has no resupply of its own: once the flight's rounds are gone they stay gone. Add an event that does [\"supply_drop\"], a supply container, a FARP or a forward command post")
	_own_radio(ch, evs)
	_players(ch, evs)
	_idle_flights(pl, evs, sets)
	_fits(pl, evs)
	_ground(add, evs)
	var ed = load("res://scripts/custom_missions/operation_editor.gd").new()
	ed.doc = doc
	ed.stock_m = st
	var page = load("res://scripts/custom_missions/operation_events.gd").new(ed)
	for i in evs.size():
		if not page._simple(evs[i]):
			_warning("changes.events[%d]" % i, "It flies, but the MISSION BUILDER can only show or remove it: one condition and up to %d actions is what its rows can edit" % page.MAX_ACTS)
	ed.free()


## The maker's own radio lines: a speaker or a sound that isn't there, and a line that never goes out (an event that ends the mission
## stops at that action, and nothing after it happens).
func _own_radio(ch: Dictionary, evs: Array) -> void:
	var Own := Ops.OwnRadio
	var sp: Dictionary = (ch["radio"] as Dictionary).get("speakers", {}) if ch.get("radio") is Dictionary else {}
	var names: Dictionary = doc["sounds"] if doc.get("sounds") is Dictionary else {}
	var said := func(id: String) -> String:
		var why: String = Own.usable(doc, id)
		if why == "":
			return ""
		var nm := Own.clean(String((names.get(id, {}) as Dictionary).get("name", "")), 60)
		return "Its sound%s %s, so the words show alone. Pick the file again" % ["" if nm == "" else " " + nm, "isn't in this file" if why == "missing" else "is damaged"]
	var ended := {}  # the events that end the mission
	for e in evs:
		if (e.get("do", []) as Array).any(func(c): return String(c[0]) in ["win", "lose"]):
			ended[String(e["id"])] = true
	for i in evs.size():
		var over := (evs[i].get("after", []) as Array).any(func(a): return ended.has(String(a)))
		var acts: Array = evs[i].get("do", [])
		for j in acts.size():
			var c: Array = acts[j]
			var path := "changes.events[%d].do[%d]" % [i, j]
			if String(c[0]) in ["win", "lose"]:
				over = true
			if String(c[0]) != "packsay":
				continue
			if over:
				_warning(path, "This radio line never goes out: the mission has ended by then. Put it before the win or the loss")
			var who := String(c[1]).trim_prefix("@")
			if String(c[1]).begins_with("@") and not Own.READY.has(who) and not sp.has(who):
				_warning(path, "Its speaker isn't in this mission, so it's said by UNKNOWN. Pick another")
			if Own.sound_of(c) != "" and said.call(Own.sound_of(c)) != "":
				_warning(path, said.call(Own.sound_of(c)))
	if ch.get("radio") is Dictionary and ch["radio"].has("cp"):
		var cl: Dictionary = ch["radio"].get("cp_lines", {})
		for k in cl:
			if said.call(cl[k]) != "":
				_warning("changes.radio.cp_lines." + String(k), said.call(cl[k]))


## SCALE TO PLAYERS and MINIMUM PLAYERS (player_scale.gd): what goes wrong with some number of players that doesn't with everything
## there, a way to win above all. The mission is fitted to each number in turn, as a launch does it.
func _players(ch: Dictionary, evs: Array) -> void:
	var S := Ops.PlayerScale
	var all_on := {}
	var all := S.can_happen(ch, st, all_on)
	for i in evs.size():
		# (with everything there, whatever the number of players: more kills than there are BETA)
		var w = evs[i].get("when", {})
		if w is Dictionary and w.get("loss") is Dictionary:
			var of := str(w["loss"].get("of", ""))
			if not of in ["flight", "tsf"] and not ["ally:", "group:", "post:", "fort:", "heavy:", "tsf:"].any(func(k): return of.begins_with(k)):
				_warning("changes.events[%d].when.loss.of" % i, "\"%s\" isn't a unit it can count, so it can't happen. Yours are group:op_<a herd>, ally:op_<a unit>, post:op_<a post>, fort:op_<a Fort-class>, heavy:op_<a Heavy Laser-class> or tsf:op_<enemy TSFs>" % of.left(40))
		if w is Dictionary and w.has("kills") and not all.has(String(evs[i]["id"])) and (evs[i].get("after", []) as Array).all(func(a): return all.has(String(a))):
			_warning("changes.events[%d]" % i, "There aren't enough BETA for the %d kills it waits for, so it can't happen" % int(w["kills"]))
	if not S.used(ch):
		return
	var ms := S.minimums(ch)
	var wins := evs.filter(func(e): return (e.get("do", []) as Array).any(func(c): return String(c[0]) == "win" or (Objectives.wins_by_all(ch) and String(c[0]) == "obj_done")))
	var own_end: bool = _beats().size() > 1 and not bool(ch.get("no_end", false)) or Ops.kill_goal(ch) > 0
	var found := {}  # [path, words] -> the numbers of players it's so with
	var add := func(path: String, words: String, n: int) -> void: (found.get_or_add([path, words], []) as Array).append(n)
	for n in range(1, 9):
		var f := S.fit(ch, n, st)
		var on := {}
		var done := S.can_happen(f, st, on)
		var there := {}
		for e in f.get("events", []):
			there[String(e["id"])] = e
		var told := {}
		if S.wins(ch, st) and not S.wins(f, st):
			var why := ""  # what the win waits for that isn't there
			for e in _before(wins, evs):
				var of := S._about(e.get("when", {}))
				var id := of.trim_prefix("op_")
				if of == "tsf":  # (all the enemy TSFs: none of them there)
					for u in ms:
						if not String(u).begins_with("set:") and String(ch["place"]["add"][u].get("kind", "")) == "enemy_tsf":
							id = String(u)
				if why == "" and int(ms.get(id, 0)) > n:
					why = id
			var words := "no event can win this mission" if own_end else "nothing can win this mission"
			if why != "":
				add.call("changes.place.add." + why, words + ": a win waits for %s, which needs %d players" % [why, int(ms[why])], n)
			else:
				for e in _before(wins, evs):
					var id := String(e["id"])
					if there.has(id) and not done.has(id) and (there[id].get("when", {}) as Dictionary).has("kills") and not told.has(id):
						told[id] = true
						add.call("changes.events[%d]" % evs.find(e), words + ": there aren't enough BETA for the kills it waits for", n)
				if told.is_empty():
					add.call("changes.events", words, n)
		for i in evs.size():
			var id := String(evs[i]["id"])
			if all.has(id) and there.has(id) and not done.has(id) and (there[id].get("when", {}) as Dictionary).has("kills") and not told.has(id) \
					and (there[id].get("after", []) as Array).all(func(a): return done.has(String(a))):
				add.call("changes.events[%d]" % i, "there aren't enough BETA for the kills it waits for, so it can't happen", n)
		for u in all_on:
			var id := String(u)
			if on.has(u) or int(ms.get(id.trim_prefix("op_"), 0)) > n:
				continue
			if id.begins_with("set:"):
				add.call("changes.director.sets." + id.substr(4), "it never starts: the event that switches it on can't happen", n)
			else:
				add.call("changes.place.add." + id.substr(3), "it never comes: the event that brings it on can't happen", n)
	for k in found:
		var ns: Array = found[k]
		var who := "%d player%s" % [ns[0], "" if ns[0] == 1 else "s"] if ns.size() == 1 else ("%d %s %d players" % [ns[0], "or" if ns.size() == 2 else "to", ns.back()] if int(ns.back()) - int(ns[0]) == ns.size() - 1 else "%s players" % ", ".join(PackedStringArray(ns.map(func(n): return str(n)))))
		_warning(k[0], "With %s %s" % [who, k[1]])
	var b := S.built_for(ch)
	if b == 0:
		return
	var pl: Dictionary = ch.get("place", {})
	if S.fit(ch, 1, st) == S.fit(ch, b, st) and b > 1 and not S.has_waves(st) and S._nests(st).is_empty() and not st.get("tunnels") is Dictionary:
		_warning("changes.scale_players", "It changes nothing with fewer players: there are no waves here, and no herd over %d. MINIMUM PLAYERS on a herd does more" % S.FLOOR)
	var big := S.fit(ch, 8, st)
	var crowd := Place.crowd_warning(st, big.get("place", {}), big)
	if crowd != "" and Place.crowd_warning(st, pl, ch) == "":
		_warning("changes.scale_players", "With 8 players: " + crowd)
	# (words don't change with the players)
	var num := RegEx.create_from_string("[0-9][0-9,.]*[0-9]{2}")
	var texts := [["briefing", String(doc.get("briefing", ""))]]
	for i in evs.size():
		texts.append(["changes.events[%d].show" % i, str(evs[i].get("show", ""))])
		var acts: Array = evs[i].get("do", [])
		for j in acts.size():
			if String(acts[j][0]) in ["objective", "packsay"]:
				texts.append(["changes.events[%d].do[%d]" % [i, j], " ".join(PackedStringArray(acts[j].slice(1 if String(acts[j][0]) == "objective" else 2, 9 if String(acts[j][0]) == "objective" else 3).filter(func(x): return x is String)))])
	for t in texts:
		var r := num.search(t[1])
		if r != null:
			_warning(t[0], "It says %s. If that's a number of BETA or kills, it's only right with %d player%s: those change with the players, words don't" % [r.get_string(), b, "" if b == 1 else "s"])


## These events and every one they come after.
func _before(of: Array, evs: Array) -> Array:
	var out := of.duplicate()
	for e in out:  # (it grows as it goes)
		for a in e.get("after", []):
			for o in evs:
				if String(o["id"]) == String(a) and not out.has(o):
					out.append(o)
	return out


## A TSF FLIGHT on HOLD (what a new one is) that nothing comes near stands there the whole mission (a player's report 2026-12-23:
## "my flight just stood in one area"). Only where every enemy is the file's own (the open maps), and only when none of them can
## be sent past it: each one's place, its route, and the straight way from there to the flight's start and to the posts BETA go for.
## Quiet with an awake Fort-class about (it walks at the nearest TSF) and with TAKEOVER on (the flight may be there as spare seats).
func _idle_flights(pl: Dictionary, evs: Array, sets: Dictionary) -> void:
	if not bool((st.get("story", {}) as Dictionary).get("open_map", false)) or bool((doc["changes"] as Dictionary).get("takeover", false)):
		return
	var add := {}
	for id in pl.get("add", {}):
		add[id] = (pl["add"][id] as Dictionary).merged((pl.get("update", {}) as Dictionary).get(id, {}), true)
	var idle := add.keys().filter(func(id): return String(add[id].get("kind", "")) == "flight" and String(add[id].get("orders", "hold")) == "hold")
	if idle.is_empty():
		return
	var goals := []  # where BETA and enemy TSFs go
	var home: Array = Place.start_point(pl).get("at", Place.flight_start(st))
	if not home.is_empty():
		goals.append(_v2(home))
	for id in add:
		if String(add[id].get("kind", "")) in ["fcp", "farp"]:
			goals.append(_v2(add[id]["at"]))
	var ways := []  # [from, to]
	for id in add:
		var it: Dictionary = add[id]
		var kind := String(it.get("kind", ""))
		if not kind in ["herd", "spawn", "laser", "heavy", "fort", "enemy_tsf", "big", "generator"]:
			continue
		if kind == "fort" and bool(it.get("awake", false)):
			return
		var from := [_v2(it["at"])]
		for e in evs:
			for c in e.get("do", []):
				if String(c[0]) in ["teleport", "advance"] and c.size() > 2 and String(c[1]) == "op_" + String(id) and c[2] is Array:
					from.append(_v2(c[2]))
		for q in (it["route"] if it.get("route") is Array else []):
			from.append(_v2(q))
		for i in from.size():
			ways.append([from[i], from[maxi(i - 1, 0)]])
			if not kind in ["laser", "heavy"]:  # (they don't move)
				for g in goals:
					ways.append([from[i], g])
		if kind == "spawn":
			for k in sets:
				if String(it.get("pace", "")) in ["", String(k)] and sets[k].get("toward") is Array:
					ways.append([from[0], _v2(sets[k]["toward"])])
	for id in idle:
		var at := _v2(add[id]["at"])
		if not ways.any(func(w): return Geometry2D.get_closest_point_to_segment(at, w[0], w[1]).distance_to(at) < HOLD_NEAR):
			_warning("changes.place.add." + String(id), "This flight is on HOLD and no enemy comes near it. Give it a PATROL, or have it ESCORT YOUR FLIGHT.")


## Placed TSFs with a loadout that isn't here or nothing to fight with, and a win that waits for ones that can't be shot down.
func _fits(pl: Dictionary, evs: Array) -> void:
	for id in pl.get("add", {}):
		var it: Dictionary = (pl["add"][id] as Dictionary).merged((pl.get("update", {}) as Dictionary).get(id, {}), true)
		if not String(it.get("kind", "")) in ["flight", "enemy_tsf"]:
			continue
		var path := "changes.place.add." + String(id)
		if it.has("loadout") and not Place.TsfFit.known(it["loadout"]):
			_warning(path + ".loadout", "There's no loadout called %s here (%s). They'll carry the usual one." % [str(it["loadout"]).left(40), ", ".join(PackedStringArray(Place.TsfFit.names()))])
		elif not Place.TsfFit.armed(it.get("loadout")):
			_warning(path + ".loadout", "These TSFs carry nothing to fight with.")
		if String(it["kind"]) == "enemy_tsf" and bool(it.get("essential", false)):
			for e in evs:
				var w: Dictionary = e.get("when", {})
				var of := String((w["loss"] as Dictionary).get("of", "")) if w.get("loss") is Dictionary else ""
				if of in ["tsf", "tsf:op_" + String(id)]:
					_warning(path + ".essential", "The event %s waits for these to be shot down, and ESSENTIAL TSFs never are." % e["id"])


static func _v2(a: Array) -> Vector2:
	return Vector2(float(a[0]), float(a[1]))


## Is there an event that can win whichever way the luck goes: every pick of every "one_of", with no "chance" coming up?
func _wins_whatever_comes(evs: Array, add: Dictionary) -> bool:
	var sets := {}
	for e in evs:
		if e.has("one_of"):
			sets.get_or_add(String(e["one_of"]), []).append(String(e["id"]))
	var picks: Array = [{}]
	for k in sets:
		var more := []
		for p in picks:
			for id in sets[k]:
				more.append((p as Dictionary).merged({k: id}))
		picks = more.slice(0, 256)
	return picks.all(func(p): return evs.any(func(e): return (e.get("do", []) as Array).any(func(c): return String(c[0]) == "win") and _can(e, p, evs, add)) or _goals_can(p, evs, add))


## With these picks and no luck: do the objectives win it?
func _goals_can(p: Dictionary, evs: Array, add: Dictionary) -> bool:
	var done := {}
	for e in evs:
		if _can(e, p, evs, add):
			done[String(e["id"])] = true
	return Objectives.wins_by_all(doc["changes"]) and Objectives.all_can(doc["changes"], done)


## The mission's own objectives: one that never comes up, can't be done, or doesn't count when its maker thinks it does.
func _objectives(ch: Dictionary, evs: Array) -> void:
	var l := Objectives.list(ch)
	var all: Array = Objectives.ACTS
	if l.is_empty():
		return
	var can := Ops.PlayerScale.can_happen(ch, st)
	var add: Dictionary = (ch.get("place", {}) as Dictionary).get("add", {})
	for i in l.size():
		var o: Dictionary = l[i]
		var id := String(o["id"])
		var path := "changes.objectives.list[%d]" % i
		var by := {}
		for w in all:
			by[w] = Objectives.doing(evs, w, id)
		var could := func(w: String) -> bool: return by[w].any(func(e): return can.has(String(e["id"])))
		if not Objectives.from_start(o) and by["obj_add"].is_empty() and by["obj_done"].is_empty():
			_warning(path, "No event adds it, so it never shows: add an event with [\"obj_add\", \"%s\"]" % id)
			continue
		if by["obj_done"].is_empty():
			_warning(path, "Nothing gets it done%s: add an event with [\"obj_done\", \"%s\"]" % [", so the objectives can't win the mission" if Objectives.needed(o) and Objectives.wins_by_all(ch) else "", id])
		elif not could.call("obj_done"):
			_warning(path, "It can't be done: the event that does it can't happen")
		if not Objectives.from_start(o) and not by["obj_add"].is_empty():
			if not could.call("obj_add"):
				_warning(path, "It never shows: the event that adds it can't happen")
			elif Objectives.needed(o) and Objectives.wins_by_all(ch) and _before(by["obj_add"], evs).any(func(e): return Objectives.goes_wrong(e.get("when", {}))):
				_warning(path, "It only comes if something goes wrong, so the mission doesn't wait for it: with the others done first, it's won without this one")
			elif Objectives.needed(o) and Objectives.wins_by_all(ch) and by["obj_add"].all(func(e): return e.has("chance") or e.has("one_of")):
				_warning(path, "It comes by luck (\"chance\", \"one_of\"). When it doesn't, the mission is won without it")
			elif Objectives.needed(o) and Objectives.wins_by_all(ch) and not by["obj_add"].any(func(e): return (e.get("when", {}) as Dictionary).has("objectives")):
				_warning(path, "It's added later, and the win waits for it: with the others done, the fight goes on until this one has come and is done. Make it optional if it shouldn't")
		elif Objectives.from_start(o) and not by["obj_add"].is_empty():
			_warning(path, "It's there from the start, so the event that adds it does nothing. Give it \"start\": false")
		var u := Objectives.unit_of(o).trim_prefix("op_")
		if u != "" and add.has(u) and bool(add[u].get("reserve", false)) and not evs.any(func(e): return can.has(String(e["id"])) and (e.get("do", []) as Array).any(func(c): return c.size() > 1 and String(c[0]) in ["ally_spawn", "raise"] and str(c[1]) == "op_" + u)):
			_warning(path + ".at", "Its marker is on %s, which never arrives, so there's no marker" % u)
	if l.filter(Objectives.from_start).size() > Objectives.SHOWN:
		_warning("changes.objectives", "%d objectives are there from the start. The HUD shows %d at a time and says how many more there are" % [l.filter(Objectives.from_start).size(), Objectives.SHOWN])
	if not l.any(Objectives.needed) and Objectives.wins_by_all(ch):
		_warning("changes.objectives", "Every objective is optional, so they never win the mission")
	for i in evs.size():
		var acts: Array = evs[i].get("do", [])
		for j in acts.size():
			if String(acts[j][0]) == "objective":
				_warning("changes.events[%d].do[%d]" % [i, j], "Its words don't show while the mission has objectives of its own: the HUD has those. Use [\"obj_add\", ...]")


## With these picks and no luck: can it happen, and can what it waits for (a reserve only a lucky event brings on)?
func _can(e: Dictionary, p: Dictionary, evs: Array, add: Dictionary) -> bool:
	if (e.has("one_of") and p.get(String(e["one_of"]), "") != String(e["id"])) or (e.has("chance") and not e.has("every")):
		return false
	if evs.any(func(o): return (e.get("after", []) as Array).has(o["id"]) and not _can(o, p, evs, add)):
		return false
	for k in ["loss", "arrive"]:
		var c = (e.get("when", {}) as Dictionary).get(k)
		var of := String(c.get("of", "")) if c is Dictionary else ""
		if of == "tsf":
			if not add.keys().any(func(id): return String(add[id].get("kind", "")) == "enemy_tsf" and _comes(id, p, evs, add)):
				return false
		elif of.contains(":op_") and add.has(of.get_slice(":op_", 1)) and not _comes(of.get_slice(":op_", 1), p, evs, add):
			return false
	return true


func _comes(id: String, p: Dictionary, evs: Array, add: Dictionary) -> bool:
	if add[id].get("reserve") != true:
		return true
	var by := evs.filter(func(o): return (o.get("do", []) as Array).any(func(c): return c.size() > 1 and String(c[0]) in ["tsf_spawn", "ally_spawn", "release", "raise"] and String(c[1]) == "op_" + id))
	return by.is_empty() or by.any(func(o): return _can(o, p, evs, add))  # (nothing brings it on: said elsewhere)


## Units standing in water or on ground too steep for them. (The zone is loaded for it, and put back.)
func _ground(add: Dictionary, evs: Array) -> void:
	if add.is_empty() and evs.is_empty():
		return
	var was := Terrain.zone
	var zone := String(doc["zone"])
	if was != zone:
		Terrain.set_zone(zone)
	for id in add:
		var it: Dictionary = add[id]
		if String(it.get("kind", "")) in ["ally", "defence", "fcp", "respawn", "pod_drop", "laser", "heavy", "fort", "start", "farp", "supply", "enemy_tsf", "big", "generator"]:
			var h := surface(Vector2(float(it["at"][0]), float(it["at"][1])))
			if h != "":
				_warning("changes.place.add.%s.at" % id, "It stands %s%s" % [h, ": Laser-class don't fire from the water on this map" \
						if zone == "seawall" and h == "in the sea" and String(it["kind"]) == "laser" else ""])  # (LaserNet._place)
		if String(it.get("kind", "")) == "ally" and it.has("route"):
			var ed = load("res://scripts/custom_missions/operation_editor.gd")
			if ed.wet_road(ed._road(it)):
				_warning("changes.place.add.%s.route" % id, "Part of its way is in the sea: lead it round")
	for i in evs.size():
		var acts: Array = evs[i].get("do", [])
		for j in acts.size():
			var c: Array = acts[j]
			if String(c[0]) != "teleport":
				continue
			var tid := String(c[1]).trim_prefix("op_")
			if surface(Vector2(float(c[2][0]), float(c[2][1]))) == "in the sea":
				_warning("changes.events[%d].do[%d]" % [i, j], "That place is in the sea%s" % (": Laser-class don't fire from the water on this map" \
					if zone == "seawall" and String(add[tid].get("kind", "")) == "laser" else ": they stand in the water"))
	if bool((st.get("story", {}) as Dictionary).get("open_map", false)):
		_behind_walls(add)
	_start_clear(add)
	if was != zone and was != "":
		Terrain.set_zone(was)


## BETA standing round the START POINT: the flight would start, or land, among them.
func _start_clear(add: Dictionary) -> void:
	var sp: Array = Place.start_point({"add": add}).get("at", [])
	if sp.is_empty():
		return
	var at := Vector2(float(sp[0]), float(sp[1]))
	for p in Place.placeables(st) + add.keys().map(func(k): return (add[k] as Dictionary).merged({"id": k})):
		if String(p.get("kind", "")) in ["herd", "laser", "heavy", "fort", "enemy_tsf", "big", "generator"] and p.get("at") is Array and not bool(p.get("reserve", false)):
			var d := at.distance_to(Vector2(float(p["at"][0]), float(p["at"][1])))
			if d < START_CLEAR:
				_warning("changes.place.add", "The flight starts %d m from %s, so it's in the fight at once" % [roundi(d), p["id"]])
				return


## A sea wall between where BETA start and where they're sent, on an open map (SADO ISLAND's two; THE SEAWALL is about its own):
## a fresh agent's "tunnel exit" stood between them, and 1,472 of its 1,500 were still there after 8 minutes (2026-12-22).
func _behind_walls(add: Dictionary) -> void:
	var walls: Array = (Terrain.zone_data.get("features", []) as Array).filter(func(f): return f is Dictionary and String(f.get("type", "")) == "wall")
	if walls.is_empty():
		return
	var sets := OpDirector.sets_of((doc["changes"] as Dictionary).get("director", {}))
	var home: Array = Place.start_point({"add": add}).get("at", Place.flight_start(st))
	for id in add:
		var it: Dictionary = add[id]
		var to := []  # where its BETA go
		match String(it.get("kind", "")):
			"spawn":
				for k in sets:
					if String(it.get("pace", "")) in ["", String(k)]:
						to.append(sets[k]["toward"] if sets[k].get("toward") is Array else home)
			"herd":
				if it.get("route") is Array and not (it["route"] as Array).is_empty():
					to.append((it["route"] as Array).back())
				elif String(it.get("orders", "")) == "advance":
					to.append(home)
		var at := Vector2(float(it["at"][0]), float(it["at"][1]))
		var wall := ""
		for q in to:
			for w in walls:
				var pts: Array = w["pts"]
				for i in pts.size() - 1:
					if Geometry2D.segment_intersects_segment(at, Vector2(float(q[0]), float(q[1])), Vector2(float(pts[i][0]), float(pts[i][1])),
							Vector2(float(pts[i + 1][0]), float(pts[i + 1][1]))) != null:
						wall = String(w.get("name", "THE WALL"))
		if wall != "":
			_warning("changes.place.add.%s.at" % id, "A sea wall (%s) stands between it and where its BETA go. They can be stuck there for 8 minutes or more: start them inland of the wall if they have to get through" % wall)


static func surface(p: Vector2) -> String:
	var h := Terrain.height(p.x, p.y)
	if Terrain.has_sea() and h < Terrain.sea_level:
		return "in the sea"
	if maxf(absf(Terrain.height(p.x + 25.0, p.y) - h), absf(Terrain.height(p.x, p.y + 25.0) - h)) > 9.0:
		return "on steep ground"
	return ""


func _warning(path: String, text: String) -> void:
	warnings.append({"path": path, "warning": text})
