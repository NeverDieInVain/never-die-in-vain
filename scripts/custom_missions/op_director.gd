extends RefCounted
## AN OPERATION'S OWN WAVES (the Developer 2026-12-21, from the players' Discord: "will you guys think on allowing mission makers
## to create their own Directors"; "work on a more controllable/programmable mission director that can be used for any map";
## then: wave sets run alongside the mission's own, each switched on and off by itself): an operation's "director" change
## gives it WAVE SETS of its own, run by the game's own wave director (scripts/wave_director.gd, _op_tick) beside the
## mission's own pace: pooled formations parked off the map, sent in from the operation's spawn points (or over the horizon
## on the mission's BETA side), rolled on their target, recycled once spent and out of sight. A mission with no wave director
## of its own (ASHFALL, SADO ISLAND) gets one made for it here, so its spawn points and reserve herds work too.
##   "director": {"mission_waves": true,          (false: the mission's own waves never come, unless an event lets them)
##                "sets": {"<name>": {             (a-z 0-9 _, at most NAME_MAX; never one of the mission's own paces)
##                    "label": "WEST PUSH",        (the editor's name for it; none: the name in capitals)
##                    "start": true,               (false: it waits for an event's ["waves", "<name>", "on"])
##                    "size": 300,                 (BETA a wave; the game's own groups are 300 or more)
##                    "mix": "light" | "mixed" | "heavy", "tank" / "grappler" / "warrior" / "destroyer": shares (as a herd's),
##                    "spread": 1.0,               (its footprint, x its size's)
##                    "lasers": 0,                 (Laser-class with each wave, on top of its size; out of sight till it's sent)
##                    "classes": {"<id>": share},  (a mod's own BETA classes, as a herd's: BetaClasses)
##                    "first": 20,                 (s from the set starting to its first wave)
##                    "every": 60,                 (s between waves)
##                    "waves": 0,                  (waves each time it's started; 0: no end)
##                    "max_alive": 600,            (its own BETA alive within 1.5 km of its target before the next wave waits)
##                    "max_total": 0,              (awake BETA on the whole map before the next wave waits; 0: no such limit)
##                    "toward": "flight" | [x, z] | "line" | "hold",   (the pilots, each wave the next human, re-aimed at the
##                                                 flight's nearest machine as they move (WaveDirector._chase); a map point;
##                                                 the mission's own line / hold post, where it has them)
##                    "min_players": n,            (only with n players or more: player_scale.gd)
##                    "speed": 15}}}               (m/s walking in)
## An event's ["waves", "<set>" | "mission", "on" | "off"] starts or stops one set, or lets the mission's own waves come or
## not, from then on (StoryEvents; WaveDirector.set_waves); waves already out go on. A placed BETA SPAWN's "pace" may name a
## set: the set's waves form up only at its own points (and the ones for every pace). A mission with no director of its own
## needs a spawn point for every set.

const Place := preload("res://scripts/custom_missions/placements.gd")

const NAME_MAX := 24
const LABEL_MAX := 24
const MAX_SETS := 6
const KEYS := ["label", "start", "size", "mix", "tank", "grappler", "warrior", "destroyer", "spread", "lasers", "classes", "first", "every", "waves",
	"max_alive", "max_total", "toward", "speed", "min_players"]
const RANGE := {"size": [10, 800], "lasers": [0, 4], "first": [0, 900], "every": [10, 900], "waves": [0, 200], "max_alive": [50, 3000],
	"max_total": [0, 6000], "speed": [6, 40], "spread": [0.4, 3.0]}
const DEFAULT := {"start": true, "size": 300, "mix": "mixed", "first": 20, "every": 60, "waves": 0, "max_alive": 600, "toward": "flight", "speed": 15}
## The formations a set keeps ready (enough for max_alive's worth out at once, and one forming up), and all of them together
## (each a parked swarm formation: memory and the store's cost, as the stock missions' pools).
const POOL := [2, 5]
const POOL_BETA_MAX := 4000
const RESERVED := ["mission", "off", "on", ""]


static func sets_of(d) -> Dictionary:
	return (d.get("sets", {}) as Dictionary) if d is Dictionary and d.get("sets") is Dictionary else {}


## A set's fields with the defaults filled in.
static func full(p: Dictionary) -> Dictionary:
	var out := DEFAULT.duplicate()
	out.merge(p, true)
	return out


## The formations kept ready for a set (POOL; no more than its "waves", when it has a number of them).
static func pool_n(p: Dictionary) -> int:
	var f := full(p)
	var n := clampi(ceili(float(f["max_alive"]) / maxf(float(f["size"]), 1.0)) + 1, int(POOL[0]), int(POOL[1]))
	return mini(n, maxi(int(f["waves"]), int(POOL[0]))) if int(f["waves"]) > 0 else n


## The BETA all of a director change's sets keep ready off the map (POOL_BETA_MAX at most).
static func pool_beta(d) -> int:
	var n := 0
	var ss := sets_of(d)
	for k in ss:
		if ss[k] is Dictionary:
			var f := full(ss[k])
			n += pool_n(ss[k]) * (int(f["size"]) + int(f.get("lasers", 0)))
	return n


static func _num(v) -> bool:
	return v is float or v is int


static func valid_name(k: String) -> bool:
	if k.length() < 1 or k.length() > NAME_MAX or k in RESERVED:
		return false
	for ch in k:
		if not ch in "abcdefghijklmnopqrstuvwxyz0123456789_":
			return false
	return true


## The change's shape and values, before any mission is compiled: "" or what's wrong, in the menu's words.
static func check_shape(d) -> String:
	if not d is Dictionary:
		return "\"director\" must be an object"
	for k in d:
		if not String(k) in ["mission_waves", "sets"] and not String(k).begins_with("_"):
			return "Unknown part of \"director\": %s (mission_waves, sets)" % k
	if d.has("mission_waves") and not d["mission_waves"] is bool:
		return "\"director\" \"mission_waves\" must be true or false"
	if d.has("sets") and not d["sets"] is Dictionary:
		return "\"director\" \"sets\" must be an object"
	var ss := sets_of(d)
	if ss.size() > MAX_SETS:
		return "At most %d wave sets" % MAX_SETS
	for name in ss:
		var k := String(name)
		if not valid_name(k):
			return "A wave set's name is 1 to %d of a-z, 0-9 and _ (not mission, on or off): %s" % [NAME_MAX, k]
		var p = ss[name]
		if not p is Dictionary:
			return "%s: a wave set must be an object" % k
		for f in p:
			if not String(f) in KEYS and not String(f).begins_with("_"):
				return "%s: a wave set has no \"%s\"" % [k, f]
		for f in RANGE:
			if p.has(f):
				var r: Array = RANGE[f]
				if not _num(p[f]) or float(p[f]) < float(r[0]) or float(p[f]) > float(r[1]):
					return "%s: \"%s\" must be %s to %s" % [k, f, str(r[0]), str(r[1])]
		if p.has("label") and (not p["label"] is String or String(p["label"]).length() > LABEL_MAX):
			return "%s: \"label\" is text of at most %d letters" % [k, LABEL_MAX]
		if p.has("min_players"):
			var me: String = load("res://scripts/custom_missions/player_scale.gd").check_min(p["min_players"])
			if me != "":
				return "%s: %s" % [k, me]
		if p.has("start") and not p["start"] is bool:
			return "%s: \"start\" must be true or false" % k
		if p.has("mix") and not Place.HERDS.has(str(p["mix"])):
			return "%s: \"mix\" is %s" % [k, ", ".join(Place.HERDS.keys())]
		var se := Place.check_shares(p, "wave")
		if se == "" and p.has("classes"):
			se = BetaClasses.check(p["classes"], "wave", Place.remix(Place.HERDS[String(p.get("mix", DEFAULT["mix"]))], p), int(p.get("lasers", 0)))
		if se != "":
			return "%s: %s" % [k, se]
		if p.has("toward"):
			var t = p["toward"]
			if not ((t is String and String(t) in ["flight", "line", "hold"]) or (t is Array and t.size() == 2 and _num(t[0]) and _num(t[1]))):
				return "%s: \"toward\" is flight, line, hold or [x, z]" % k
			if t is Array and (absf(float(t[0])) >= Place.MAP_HALF or absf(float(t[1])) >= Place.MAP_HALF):
				return "%s: \"toward\" is off the map" % k
	if pool_beta(d) > POOL_BETA_MAX:
		return "Your wave sets keep %d BETA ready off the map, more than %d: make their waves smaller, or MAX NEAR TARGET lower" % [pool_beta(d), POOL_BETA_MAX]
	return ""


## Against the compiled mission it changed (Variant.stock: this change applied) and the placements: "" or what's wrong.
static func check_targets(m: Dictionary, d: Dictionary, pl: Dictionary) -> String:
	if String(m.get("_op_director_clash", "")) != "":
		return "The mission has its own pace called %s: name your wave set something else" % String(m["_op_director_clash"])
	var made := bool(m.get("_op_director_made", false))
	var ss := sets_of(d)
	var spawns := {}
	for id in (pl.get("add", {}) as Dictionary):
		var it = pl["add"][id]
		if it is Dictionary and String(it.get("kind", "")) == "spawn":
			spawns[String(it.get("pace", ""))] = true
	for name in ss:
		var t = full(ss[name])["toward"]
		if made and t is String and String(t) in ["line", "hold"]:
			return "%s: this mission has no %s of its own: send the waves at the flight or a point" % [name, t]
		if made and not spawns.has(String(name)) and not spawns.has(""):
			return "%s: this mission has no BETA side of its own: put a BETA SPAWN on the map for it" % name
	return ""


## A director for a mission with none of its own: no pool and no paces, its BETA side toward the operation's spawn points.
static func _make(m: Dictionary, pl: Dictionary) -> void:
	var sum := Vector2.ZERO
	for id in (pl.get("add", {}) as Dictionary):
		var it = pl["add"][id]
		if it is Dictionary and String(it.get("kind", "")) == "spawn" and it.get("at") is Array:
			sum += Vector2(float(it["at"][0]), float(it["at"][1]))
	var fwd := sum.normalized() if sum.length() > 1.0 else Vector2(0.0, -1.0)
	var roll: Dictionary = m.get("sortie_roll", {}) if m.get("sortie_roll") is Dictionary else {}
	m["story"]["director"] = {"pool": [], "cap": 5, "speed": 15.0, "pace": {}, "dir": [fwd.x, fwd.y], "line": [0.0, 0.0], "hold": [0.0, 0.0],
		"objective_group": "nest", "seed": int(roll.get("seed", 0)), "follow_total": 0, "hold_beats": {}}
	m["_op_director_made"] = true


## A reserve herd is the director's to bring on ("release"), wave sets or not. ASHFALL and SADO ISLAND have no director, so a
## file with a reserve herd and no wave set was refused there (a fresh agent's three nests, 2026-12-22): one made for it.
static func for_reserves(m: Dictionary, pl: Dictionary) -> void:
	var st: Dictionary = m.get("story", {})
	if st.get("beats") is Array and not st.get("director") is Dictionary \
			and (pl.get("add", {}) as Dictionary).values().any(func(it): return it is Dictionary and String(it.get("kind", "")) == "herd" and bool(it.get("reserve", false))):
		_make(m, pl)


## The change, on the compiled mission (before the placements: their spawn points and reserve herds go into the director
## this makes, _make). pl: the operation's "place" (its spawn points say where a made director's BETA side is).
static func apply(m: Dictionary, d: Dictionary, pl: Dictionary) -> void:
	var st: Dictionary = m.get("story", {})
	if not st.get("beats") is Array:
		return
	var ss := sets_of(d)
	if ss.is_empty() and bool(d.get("mission_waves", true)):
		return
	if not st.get("director") is Dictionary:
		if ss.is_empty():
			return  # (no waves of the mission's to keep away, none of its own to send)
		_make(m, pl)
	var dr: Dictionary = st["director"]
	if not bool(d.get("mission_waves", true)):
		dr["op_mission"] = false
	if ss.is_empty():
		return
	if not dr.get("pool") is Array:
		dr["pool"] = []
	if not dr.get("pace") is Dictionary:
		dr["pace"] = {}
	dr["op"] = {}
	if not st.get("groups") is Dictionary:
		st["groups"] = {}
	if not m.get("formations") is Array:
		m["formations"] = []
	var nest := 0
	for f in m["formations"]:
		nest = maxi(nest, int(f.get("nest", -1)) + 1)
	var k := 0
	for name in ss:
		var key := String(name)
		if (dr["pace"] as Dictionary).has(key):
			m["_op_director_clash"] = key  # (check_targets says so; the mission's own stays)
			continue
		var p := full(ss[name])
		var pc := {"op": key, "start": bool(p["start"]), "first": float(p["first"]), "every": float(p["every"]), "max_alive": int(p["max_alive"]),
			"waves": 1000000 if int(p["waves"]) <= 0 else int(p["waves"]), "speed": float(p["speed"])}
		if p.has("label"):
			pc["label"] = String(p["label"])
		if int(p.get("max_total", 0)) > 0:
			pc["max_total"] = int(p["max_total"])
			pc["wave_room"] = int(p["size"])
		if p["toward"] is Array:
			pc["to"] = [float(p["toward"][0]), float(p["toward"][1])]
		else:
			pc["toward"] = String(p["toward"])
		dr["op"][key] = pc
		# its own formations, parked off the map past where its waves come from (its spawn points, else the BETA side)
		var ref = null
		for id in (pl.get("add", {}) as Dictionary):
			var it = pl["add"][id]
			if it is Dictionary and String(it.get("kind", "")) == "spawn" and String(it.get("pace", "")) in [key, ""] and it.get("at") is Array:
				ref = it["at"]
				break
		if ref == null:
			var dv: Array = dr.get("dir", [0.0, -1.0])
			ref = [float(dv[0]) * 1000.0, float(dv[1]) * 1000.0]
		var park := Place._park_far(m, ref)
		var right := Vector2(-park.y, park.x).normalized()
		var u := {"count": int(p["size"]), "mix": String(p["mix"]), "spread": float(p.get("spread", 1.0))}
		for q in ["tank", "grappler", "warrior", "destroyer", "lasers", "classes"]:
			if p.has(q):
				u[q] = p[q]
		for i in pool_n(p):
			var f := {"drift": 0.0, "dust": 1.0, "asleep": true, "nest": nest, "ashore": true}  # (from a point in the sea: full pace till it's out of the water)
			Place._herd_fields(f, u)
			var at := (park + right * (float(k) - 6.0) * 700.0).clamp(Vector2(-15000.0, -15000.0), Vector2(15000.0, 15000.0))
			f["wx"] = snappedf(at.x, 1.0)
			f["z"] = snappedf(at.y, 1.0)
			if int(f.get("lasers", 0)) > 0:
				f["lurk"] = true  # (its Laser-class out of sight and quiet while it's parked: WaveDirector unlurks it on launch)
			var g := "dwo_%s%d" % [key, i]
			m["formations"].append(f)
			st["groups"][g] = nest
			var nd := roundi(float(p["size"]) * float((f["mix"] as Dictionary).get("destroyer", 0.0)))
			dr["pool"].append({"group": g, "kind": "wave", "d": nd, "tier": -1, "op": key, "chase": String(pc.get("toward", "")) == "flight"})
			nest += 1
			k += 1
	LogBatch.out("OPERATION director on %s: %d wave sets%s, the mission's own waves %s" % [m.get("id", ""), ss.size(),
		" (director made: the mission has none)" if bool(m.get("_op_director_made", false)) else "", "on" if bool(d.get("mission_waves", true)) else "off"])


# --- the names the editor shows ---

## The mission's own paces (the director's, not the operation's sets), in the director's order.
static func mission_paces(m: Dictionary) -> Array:
	return (((m.get("story", {}) as Dictionary).get("director", {}) as Dictionary).get("pace", {}) as Dictionary).keys()


## A pace's or set's name for people: its "label", else its id in capitals ("hh_push" -> "HH PUSH").
static func label(m: Dictionary, pid: String) -> String:
	var dr: Dictionary = (m.get("story", {}) as Dictionary).get("director", {})
	var p = (dr.get("op", {}) as Dictionary).get(pid, (dr.get("pace", {}) as Dictionary).get(pid))
	if p is Dictionary and String(p.get("label", "")) != "":
		return String(p["label"]).to_upper()
	return pid.replace("_", " ").to_upper()


## Where a mission's own pace runs: the objectives of the beats that name it, in the story's order (no repeats). (A
## "default_pace" runs in every beat that names none as well: the caller says so.)
static func during(m: Dictionary, pid: String) -> Array:
	var st: Dictionary = m.get("story", {})
	var out := []
	for b in st.get("beats", []):
		if b is Dictionary and String(b.get("director", "")) == pid:
			var o := String(b.get("objective", "")).strip_edges()
			if o != "" and not out.has(o):
				out.append(o)
	return out
