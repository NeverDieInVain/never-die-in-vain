extends RefCounted
## SEVERAL OBJECTIVES (the Developer 2026-12-25: "Several objectives"): a custom mission's own list of them, more than one at a time ("hold
## the FARP while a convoy gets out"). One part of the file's "changes", left out when it isn't used:
##   "objectives": {"list": [{"id": "farp",
##                            "words": "HOLD THE FARP",       (1 to WORDS letters)
##                            "at": "post:op_farp_1",         (its marker: [x, z], "ally:op_<a unit>" or "fort:op_<a Fort-class>" (it goes along with it), "heavy:op_<a Heavy Laser-class>", "post:op_<a
##                                                             command post, FARP or defence>" or one of the mission's places; none: no marker)
##                            "ring": 300,                    (m, the marker's ring)
##                            "optional": true,               (never needed to win)
##                            "start": false}],               (there from the start unless it says so: an event adds it)
##                  "win": "all" | "events",                  (all: won when every one that counts is done; events: only by a ["win"])
##                  "fail": "lose" | "go_on"}                 (one that counts has failed: the mission's lost, or it goes on without it)
## The events (story_events.gd) do the rest: ["obj_add", id], ["obj_done", id], ["obj_fail", id], and "when": {"objectives": "done"}.
## The first one in the list is the main one: the marker and an AI flight lead go to the first that's active, counts and has a place.
## How it runs: scripts/story_objectives.gd. How it looks: scripts/hud_objectives.gd. Here: what a file may say, for the game's own checks,
## the MISSION BUILDER and TEST. Another player's mission comes through the same checks, and its words through clean().

const OwnRadio := preload("res://scripts/custom_missions/own_radio.gd")
const Place := preload("res://scripts/custom_missions/placements.gd")

const MAX := 12  # in a mission
const SHOWN := 4  # on the HUD at once
const WORDS := 40
const RING := 300.0
const WIN := ["all", "events"]
const FAIL := ["lose", "go_on"]
const KEYS := ["id", "words", "at", "ring", "optional", "start"]
const ACTS := ["obj_add", "obj_done", "obj_fail"]
const POSTS := ["fcp", "farp", "defence"]
const REACH := 13000.0  # m from the map's middle (as a mark's)


# --- reading them ----------------------------------------------------------------------------------

## The list in these changes ([] without one).
static func list(ch: Dictionary) -> Array:
	var o = ch.get("objectives")
	return o["list"] if o is Dictionary and o.get("list") is Array else []


static func of(ch: Dictionary, id: String) -> Dictionary:
	for o in list(ch):
		if String(o["id"]) == id:
			return o
	return {}


static func wins_by_all(ch: Dictionary) -> bool:
	return not list(ch).is_empty() and String((ch["objectives"] as Dictionary).get("win", "all")) == "all"


static func needed(o: Dictionary) -> bool:
	return not bool(o.get("optional", false))


static func from_start(o: Dictionary) -> bool:
	return bool(o.get("start", true))


## Its words as every screen shows them.
static func words(o: Dictionary) -> String:
	return OwnRadio.clean(String(o.get("words", "")), WORDS).to_upper().replace("TSFS", "TSFs")


## What an event's action does to an objective: [action, id], or [].
static func act(c) -> Array:
	return [String(c[0]), String(c[1])] if c is Array and c.size() > 1 and str(c[0]) in ACTS and c[1] is String else []


## The events that do this to it.
static func doing(evs: Array, what: String, id: String) -> Array:
	return evs.filter(func(e): return (e.get("do", []) as Array).any(func(c): return act(c) == [what, id]))


# --- the checks --------------------------------------------------------------------------------------

static func _num(v) -> bool:
	return (v is float or v is int) and is_finite(float(v))


## "" or what's wrong with the "objectives" part by itself. Messages about one of them start with its id.
static func check(o) -> String:
	if not o is Dictionary:
		return "\"objectives\" must be an object with a list"
	for k in o:
		if not k in ["list", "win", "fail"]:
			return "\"objectives\" has list, win and fail, not %s" % str(k).left(40)
	if o.has("win") and not (o["win"] is String and o["win"] in WIN):
		return "\"objectives\": win must be all or events"
	if o.has("fail") and not (o["fail"] is String and o["fail"] in FAIL):
		return "\"objectives\": fail must be lose or go_on"
	var l = o.get("list")
	if not l is Array or l.is_empty() or l.size() > MAX:
		return "\"objectives\": list is 1 to %d objectives" % MAX
	var ids := {}
	for x in l:
		if not x is Dictionary or not x.get("id") is String or not is_id(x["id"]):
			return "Every objective needs an id: letters, digits and _, 32 at most"
		var id := String(x["id"])
		if ids.has(id):
			return "Two objectives called %s" % id
		ids[id] = true
		var e := check_one(x)
		if e != "":
			return "%s: %s" % [id, e]
	return ""


static func is_id(v) -> bool:
	return v is String and v.length() <= 32 and v.is_valid_ascii_identifier()


static func check_one(x: Dictionary) -> String:
	for k in x:
		if not k in KEYS:
			return "an objective has no \"%s\"" % str(k).left(40)
	if not x.get("words") is String or OwnRadio.clean(x["words"], WORDS) == "" or String(x["words"]).length() > WORDS:
		return "\"words\" is text, 1 to %d letters" % WORDS
	for k in ["optional", "start"]:
		if x.has(k) and not x[k] is bool:
			return "\"%s\" must be true or false" % k
	if x.has("ring") and not (_num(x["ring"]) and float(x["ring"]) >= Place.MARK_R[0] and float(x["ring"]) <= Place.MARK_R[1]):
		return "\"ring\" must be %d to %d" % Place.MARK_R
	if x.has("at"):
		var at = x["at"]
		if at is Array:
			if not (at.size() == 2 and at.all(func(v): return _num(v) and absf(float(v)) <= REACH)):
				return "\"at\" is [x, z], within %d m of the map's middle" % int(REACH)
		elif not at is String or at == "" or at.length() > 80:
			return "\"at\" is [x, z], ally:op_<a unit>, post:op_<a post>, fort:op_<a Fort-class>, heavy:op_<a Heavy Laser-class> or one of the mission's places"
	return ""


## The places they name, against the compiled mission m and what the maker put down. "" or what's wrong.
static func check_targets(o: Dictionary, m: Dictionary, pl: Dictionary) -> String:
	var add: Dictionary = pl.get("add", {}) if pl.get("add") is Dictionary else {}
	for x in o["list"]:
		if not x.has("at"):
			continue
		if m.get("tunnels") is Dictionary:
			return "%s: \"at\" needs open ground, and this map is all underground" % x["id"]
		if not x["at"] is String:
			continue
		var at := String(x["at"])
		var kind := String((add.get(at.get_slice(":op_", 1), {}) as Dictionary).get("kind", "")) if at.contains(":op_") else ""
		if at.begins_with("ally:"):
			if kind != "ally" and not (m.get("allies", []) as Array).any(func(a): return "ally:" + String(a.get("name", "")) == at):
				return "%s: \"at\": no allied unit %s" % [x["id"], at.substr(5)]
		elif at.begins_with("post:"):
			if not kind in POSTS:
				return "%s: \"at\": no command post, FARP or defence of yours called %s" % [x["id"], at.substr(5)]
		elif at.begins_with("fort:"):
			if not Place.fort_like(add.get(at.get_slice(":op_", 1), {})):
				return "%s: \"at\": no Fort-class of yours called %s" % [x["id"], at.substr(5)]
		elif at.begins_with("heavy:"):
			if kind != "heavy":
				return "%s: \"at\": no Heavy Laser-class of yours called %s" % [x["id"], at.substr(6)]
		elif not ((m.get("story", {}) as Dictionary).get("points", {}) as Dictionary).has(at):
			return "%s: \"at\": this mission has no place %s" % [x["id"], at]
	return ""


## Do the events only name objectives there are? "" or what's wrong, starting with the event's id.
static func check_events(ch: Dictionary) -> String:
	if not ch.get("events") is Array:
		return ""
	var ids := list(ch).map(func(o): return str(o.get("id", "")) if o is Dictionary else "")
	for e in ch["events"]:
		if not e is Dictionary or not e.get("when", {}) is Dictionary or not e.get("do", []) is Array:
			continue  # (Place.check_events says so)
		if (e.get("when", {}) as Dictionary).has("objectives") and ids.is_empty():
			return "%s: \"objectives\" waits for the mission's objectives, and it has none" % e["id"]
		for c in e.get("do", []):
			if c is Array and not c.is_empty() and str(c[0]) in ACTS and (act(c).is_empty() or not ids.has(act(c)[1])):
				return "%s: %s names one of the mission's objectives (%s)%s" % [e["id"], c[0], ", ".join(PackedStringArray(ids)) if not ids.is_empty() else "it has none", ", not %s" % str(c[1]).left(40) if c.size() > 1 else ""]
	return ""


# --- into the mission (Variant.apply) -----------------------------------------------------------------

## As the story runs them: clean words, a post's own place, plain values.
static func compiled(ch: Dictionary) -> Dictionary:
	var o: Dictionary = ch["objectives"]
	var pl: Dictionary = ch.get("place", {}) if ch.get("place") is Dictionary else {}
	var out := []
	for x in o["list"]:
		var r := {"id": String(x["id"]), "words": words(x), "optional": not needed(x), "start": from_start(x), "ring": float(x.get("ring", RING))}
		var at = x.get("at")
		if at is String and at.begins_with("post:op_"):
			var id: String = at.substr(8)
			at = Place._whole(pl, id).get("at") if (pl.get("add", {}) as Dictionary).has(id) else null
		if at is Array:
			r["at"] = [float(at[0]), float(at[1])]
		elif at is String:
			r["at"] = at
		out.append(r)
	return {"list": out, "win": String(o.get("win", "all")), "fail": String(o.get("fail", "lose"))}


# --- for fewer players (player_scale.gd) ---------------------------------------------------------------

## What a marker is on, as player_scale.gd names it ("op_<id>"), or "".
static func unit_of(o: Dictionary) -> String:
	return String(o["at"]).get_slice(":", 1) if o.get("at") is String and String(o["at"]).contains(":op_") else ""


## The changes with these units gone: an objective nothing can get done any more (it could with everything there) is left out with what the
## events do to it, and a marker on a unit that isn't there goes. can: the events that can happen, of the whole mission and of this one.
static func fit(out: Dictionary, evs: Array, gone: Dictionary, can_all: Dictionary, can_now: Dictionary) -> void:
	if list(out).is_empty():
		return
	var left := []
	var off := {}
	var now: Array = out.get("events", [])
	for o in list(out):
		var id := String(o["id"])
		var could := func(es: Array, can: Dictionary, what: String) -> bool:
			return doing(es, what, id).any(func(e): return can.has(String(e["id"])))
		if (could.call(evs, can_all, "obj_done") and not could.call(now, can_now, "obj_done")) \
				or (not from_start(o) and could.call(evs, can_all, "obj_add") and not could.call(now, can_now, "obj_add") and not could.call(now, can_now, "obj_done")):
			off[id] = true
			continue
		if gone.has(unit_of(o)):
			o.erase("at")
		left.append(o)
	if not off.is_empty() and wins_by_all(out) and not left.any(needed) and (list(out) as Array).any(needed):
		for o in left:  # (none that counts is left: the optional ones that can be done do, or nothing could win it)
			if doing(now, "obj_done", String(o["id"])).any(func(e): return can_now.has(String(e["id"]))):
				o.erase("optional")
	if left.is_empty():
		out.erase("objectives")
	else:
		out["objectives"]["list"] = left
	if off.is_empty():
		return
	for e in now:
		var acts := (e["do"] as Array).filter(func(c): return act(c).is_empty() or not off.has(act(c)[1]))
		if acts.is_empty() and not (e["do"] as Array).is_empty():
			e.erase("show")  # (nothing comes of it now)
		e["do"] = acts


# --- can it be won ------------------------------------------------------------------------------------

## Of these events that can happen, does every objective that counts and gets added get done? (The win of "all", and what WHEN ALL
## OBJECTIVES DONE waits for.) done: event id -> true.
static func all_can(ch: Dictionary, done: Dictionary) -> bool:
	var evs: Array = ch.get("events", []) if ch.get("events") is Array else []
	var some := false
	for o in list(ch):
		if not needed(o):
			continue
		var id := String(o["id"])
		if doing(evs, "obj_done", id).any(func(e): return done.has(String(e["id"]))):
			some = true
		elif from_start(o) or doing(evs, "obj_add", id).any(func(e): return done.has(String(e["id"]))):
			return false
	return some


## Is this condition one that comes when things go wrong (a loss of the player's side, BETA at a place)? An objective only such an event
## adds isn't waited for: the mission can be won without it.
static func goes_wrong(w: Dictionary) -> bool:
	if w.has("civ_dead"):
		return true
	if w.get("loss") is Dictionary:
		var of_ := String(w["loss"].get("of", ""))
		return of_ == "flight" or of_.begins_with("ally:") or of_.begins_with("post:")
	if w.get("enter") is Dictionary:
		var who := String(w["enter"].get("who", "player"))
		return who == "beta" or who.begins_with("tsf:")
	return w.get("arrive") is Dictionary and String(w["arrive"].get("of", "")).begins_with("tsf")
