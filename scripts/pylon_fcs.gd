class_name PylonFcs
extends RefCounted
## PYLON FCS PROFILES (0.7.10; the Developer 2026-12-21: "json hooks for the pylon FCS/autoaim system for how good/accurate it is",
## with THE EXTRA PYLON ARMS, AuxPylons). How well a gun pylon's auto fire control picks, lays and fires: PINTLE AUTO (3) on the
## machine's two shoulder pylons (Weapons._auto_tick / _auto_scan) and an extra arm on AUTO (AuxPylons).
##
##   * data/pylon_fcs.json "profiles": {id: {numbers}}. "standard" is the game's own: exactly PINTLE AUTO's numbers as they were
##     (Weapons.AUTO_*), so without a mod nothing changes. A profile a mod adds (a patch file adds one key to "profiles") takes
##     standard's value for any number it leaves out.
##   * Which a machine runs: "pylon_fcs" in its data/tsf_stats/<id>.json (a custom TSF's tsf.json too): one id for both shoulder
##     pylons, or [left, right], one each. An extra arm's own: its mount's "fcs" (AuxPylons). Left out, or an id no file has:
##     "standard" (a log line).
##   * Every number is range-checked (NUMS: out of range to the nearest, not a number left out, a log line each): better than
##     standard is allowed, an aimbot isn't (the slew, the settle, the spread and the ranges all have floors / caps). Hard,
##     never a power fantasy: the game's own profile is the only one it ships.
##   * Scores and ranges are by BETA class ("score" / "range": {kind: n}; KINDS). A class
##     with no score, or a score and no range, isn't fired on (standard: every class is, since 0.8.1).

const PATH := "res://data/pylon_fcs.json"
const STANDARD := "standard"
const KINDS := ["tank", "warrior", "grappler", "destroyer", "laser", "heavy_laser", "fort", "reaver", "big"]  # (big: a mod's own, BetaBig)
## key: [the game's (Weapons' PINTLE AUTO constants), min, max]
const NUMS := {
	"scan_s": [Weapons.AUTO_SCAN, 0.1, 2.0],  # s between looks for targets
	"los_tries": [Weapons.AUTO_LOS_TRIES, 1.0, 12.0],  # clear-line checks a look at most (the best first)
	"slew_deg_s": [Weapons.AUTO_SLEW, 20.0, 300.0],  # deg/s the lay follows its target
	"fire_deg": [Weapons.AUTO_SPRAY, 0.5, 30.0],  # deg: the barrel this near its target fires (walking on to it, rounds thrown wide)
	"settle_s": [0.0, 0.0, 3.0],  # s it holds fire after a new target a long way off the lay (sooner nearer it; the next one along, none)
	"spread": [Weapons.AUTO_SPREAD, 0.001, 0.05],  # rad: the rounds open this much wider than laid by hand
	"grace_s": [Weapons.AUTO_GRACE, 0.0, 5.0],  # s a held target can be out of reach or sight before it's given up
	"keep": [Weapons.AUTO_KEEP, 1.0, 5.0],  # a held target is kept unless another scores this many times more
	"split": [Weapons.AUTO_SPLIT, 0.0, 1.0],  # the second gun takes another target if it scores at least this share of the best
	"flank_deg": [Weapons.AUTO_FLANK, 0.0, 180.0],  # deg off a Destroyer-class's nose it must be to be fired on (0: never)
	"close_m": [Weapons.AUTO_CLOSE, 0.0, 1000.0],  # m: a Grappler / Tank-class this near and closing scores close_bonus more
	"close_bonus": [Weapons.AUTO_CLOSE_BONUS, 0.0, 500.0],
	"charge_bonus": [Weapons.AUTO_CHARGE_BONUS, 0.0, 500.0],  # a Laser-class irradiating you scores this more
	"ahead": [Weapons.AUTO_AHEAD, 0.0, 1.0],  # at speed, what's ahead scores up to this much more, what's behind this much less
	"ahead_from_kmh": [Weapons.AUTO_AHEAD_V.x * 3.6, 0.0, 1000.0],  # km/h: from no lean ahead ...
	"ahead_full_kmh": [Weapons.AUTO_AHEAD_V.y * 3.6, 1.0, 1000.0],  # ... to the full "ahead"
}
const SCORE_MAX := 1000.0
const RANGE_MAX := 3000.0  # m

static var _profiles := {}  # id -> checked profile (numbers, "score", "range"), read once
static var _loaded := false
static var _warned := {}


## A profile by id, checked: numbers (NUMS' keys, floats; los_tries whole), "score" and "range" ({kind: n}), "id".
## An id no file has: standard's (one log line).
static func profile(id: String) -> Dictionary:
	_load()
	if not _profiles.has(id):
		if id != "" and not _warned.has(id):
			_warned[id] = true
			print("PYLON FCS: no profile \"%s\": standard" % id.substr(0, 40))
		return _profiles[STANDARD]
	return _profiles[id]


## Has the file a profile by this id?
static func has(id: String) -> bool:
	_load()
	return _profiles.has(id)


## The ids, standard first.
static func ids() -> Array:
	_load()
	var out: Array = _profiles.keys()
	out.erase(STANDARD)
	out.sort()
	return [STANDARD] + out


## A machine's two shoulder pylons' profiles [left, right]: "pylon_fcs" in a custom TSF's tsf.json, else in its base machine's
## data/tsf_stats/<id>.json; one id for both or [left, right]. Left out: standard.
static func of_machine(style: String, custom := "") -> Array:
	var v = null
	if custom != "" and TsfCustom.has(custom):
		v = TsfCustom.entry(custom).get("pylon_fcs", null)
	if v == null:
		var d = TsfStats._file(style)
		if d is Dictionary:
			v = (d as Dictionary).get("pylon_fcs", null)
	var ids2 := [STANDARD, STANDARD]
	if v is String:
		ids2 = [v, v]
	elif v is Array and (v as Array).size() == 2 and v[0] is String and v[1] is String:
		ids2 = [v[0], v[1]]
	elif v != null and not _warned.has("m:" + style):
		_warned["m:" + style] = true
		print("PYLON FCS: %s: \"pylon_fcs\" must be a profile id or [left, right]: standard" % style)
	return [profile(String(ids2[0])), profile(String(ids2[1]))]


## Tests and the mod tools: the file read again.
static func reset() -> void:
	_loaded = false
	_profiles.clear()
	_warned.clear()


static func _load() -> void:
	if _loaded:
		return
	_loaded = true
	var std := _standard()
	_profiles[STANDARD] = std
	var d = Mods.read_json(PATH) if Mods != null else JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if not d is Dictionary or not (d as Dictionary).get("profiles", null) is Dictionary:
		if FileAccess.file_exists(PATH):
			_bad("PYLON FCS: %s: needs \"profiles\": {id: {...}}: the game's own only" % PATH)
		return
	var ps: Dictionary = d["profiles"]
	# (standard first: a mod may retune it, and every other profile starts from it)
	var order: Array = ps.keys()
	order.erase(STANDARD)
	order.sort()
	if ps.has(STANDARD):
		order.push_front(STANDARD)
	for id in order:
		var sid := str(id)
		if sid.length() > 40 or sid.strip_edges() == "":
			_bad("PYLON FCS: a profile id must be 1 to 40 letters: one left out")
			continue
		if not ps[id] is Dictionary:
			_bad("PYLON FCS: profile \"%s\" must be an object: left out" % sid)
			continue
		_profiles[sid] = _checked(sid, ps[id], _profiles[STANDARD])
	if _profiles.size() > 1 or _differs(_profiles[STANDARD], std):
		print("PYLON FCS: %d profile%s (%s)" % [_profiles.size(), "" if _profiles.size() == 1 else "s", ", ".join(ids())])


## What the file asked for and didn't get: the log, and the MODS page (Mods.problems).
static func _bad(s: String) -> void:
	print(s)
	if Mods != null:
		Mods.problem_in(PATH, s.trim_prefix("PYLON FCS: "))


static func _standard() -> Dictionary:
	var p := {"id": STANDARD}
	for k: String in NUMS:
		p[k] = float(NUMS[k][0])
	p["los_tries"] = float(int(p["los_tries"]))
	p["score"] = (Weapons.AUTO_SCORE as Dictionary).duplicate()
	p["range"] = (Weapons.AUTO_RANGE as Dictionary).duplicate()
	return p


## base with the profile's keys laid on, each checked; a log line for each change it makes.
static func _checked(id: String, d: Dictionary, base: Dictionary) -> Dictionary:
	var out: Dictionary = base.duplicate(true)
	out["id"] = id
	var at := "PYLON FCS: profile \"%s\"" % id
	for k in d:
		var key := str(k)
		if key.begins_with("_") or key == "about":
			continue
		if key == "score" or key == "range":
			if not d[k] is Dictionary:
				_bad("%s: \"%s\" must be {kind: number}: left out" % [at, key])
				continue
			var t: Dictionary = (out[key] as Dictionary).duplicate()
			for kind in d[k]:
				var ks := str(kind)
				if not ks in KINDS:
					_bad("%s: %s \"%s\" isn't a BETA class it fires on (%s): left out" % [at, key, ks.substr(0, 20), ", ".join(KINDS)])
					continue
				var v = d[k][kind]
				if v == null:
					t.erase(ks)  # (null: that class not fired on)
					continue
				if not (v is float or v is int) or not is_finite(float(v)):
					_bad("%s: %s \"%s\" must be a number: left out" % [at, key, ks])
					continue
				var most := SCORE_MAX if key == "score" else RANGE_MAX
				var n := clampf(float(v), 0.0, most)
				if n != float(v):
					_bad("%s: %s \"%s\" %s -> %s (0 to %s)" % [at, key, ks, v, n, most])
				t[ks] = n
			out[key] = t
			continue
		if not NUMS.has(key):
			_bad("%s: \"%s\" isn't one the game knows: left out" % [at, key.substr(0, 40)])
			continue
		var v = d[k]
		if not (v is float or v is int) or not is_finite(float(v)):
			_bad("%s: \"%s\" must be a number: left out" % [at, key])
			continue
		var n := clampf(float(v), float(NUMS[key][1]), float(NUMS[key][2]))
		if n != float(v):
			_bad("%s: \"%s\" %s -> %s (%s to %s)" % [at, key, v, n, NUMS[key][1], NUMS[key][2]])
		out[key] = float(int(n)) if key == "los_tries" else n
	if out["ahead_full_kmh"] <= out["ahead_from_kmh"]:
		out["ahead_full_kmh"] = float(out["ahead_from_kmh"]) + 1.0
	for kind in (out["score"] as Dictionary).keys():
		if not (out["range"] as Dictionary).has(kind):
			_bad("%s: \"%s\" has a score and no range: not fired on" % [at, kind])
	return out


static func _differs(a: Dictionary, b: Dictionary) -> bool:
	return JSON.stringify(a) != JSON.stringify(b)


## A creature's score for a gun on profile p from `me` (0: not a target): Weapons' PINTLE AUTO rule (nearer scores more; a
## Laser-class irradiating you and a Grappler / Tank-class closing inside close_m more again; a Destroyer-class only off its nose;
## at speed, ahead more and behind less). mv: the machine's velocity (m/s).
static func score(p: Dictionary, c: Dictionary, me: Vector3, mv: Vector3) -> float:
	var k := String(Swarm.bkind_or(c, ""))
	var sc: Dictionary = p["score"]
	var rg: Dictionary = p["range"]
	if not Swarm.balive_or(c, false) or not sc.has(k) or not rg.has(k):
		return 0.0
	var pos: Vector3 = Swarm.bpos(c)
	var d := pos.distance_to(me)
	var rng := float(rg[k])
	if d > rng or rng <= 0.0:
		return 0.0
	var flat := Vector3(me.x - pos.x, 0.0, me.z - pos.z).normalized()
	if k == "destroyer":
		var yaw := float(Swarm.byaw_or(c, 0.0))
		if Vector3(-sin(yaw), 0.0, -cos(yaw)).dot(flat) > cos(deg_to_rad(float(p["flank_deg"]))):
			return 0.0  # (its front plate to you)
	var s: float = float(sc[k]) * (1.0 - 0.5 * d / rng)
	if k == "laser" and Game.lasers != null and Game.lasers.charge > 0.0 and Game.lasers.seen_by >= 0 and Game.lasers.seen_by < Game.lasers._who.size() and is_same(Game.lasers._who[Game.lasers.seen_by], c):
		s += float(p["charge_bonus"])
	elif (k == "grappler" or k == "tank") and d < float(p["close_m"]):
		var v: Vector3 = c.get("vel", Vector3.ZERO) if c.get("vel", null) is Vector3 else Vector3.ZERO
		if v.dot(flat) > 1.0 or v == Vector3.ZERO:
			s += float(p["close_bonus"])
	var m2 := Vector2(mv.x, mv.z)
	var ahead := smoothstep(float(p["ahead_from_kmh"]) / 3.6, float(p["ahead_full_kmh"]) / 3.6, m2.length())
	if ahead > 0.0:
		s *= 1.0 - float(p["ahead"]) * ahead * m2.normalized().dot(Vector2(flat.x, flat.z))
	return s


## The hold on a new target `turn` degrees off the lay: settle_s, less nearer the lay (Weapons.AUTO_REACT_FULL, down to AUTO_REACT_MIN
## of it); none for the next one along (within AUTO_REACT_WALK, when one was held). The game's own profile: none (it fires as soon as
## the barrel's within fire_deg, as PINTLE AUTO always has).
static func settle(p: Dictionary, turn: float, had: bool) -> float:
	var s := float(p["settle_s"])
	if s <= 0.0 or (turn <= Weapons.AUTO_REACT_WALK and had):
		return 0.0
	return s * clampf(turn / Weapons.AUTO_REACT_FULL, Weapons.AUTO_REACT_MIN, 1.0)
