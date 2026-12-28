class_name DeathLog
## THE DEATHS section of the BUG NOTE (scripts/bug_note.gd): "how did my wingman die?" without the
## engine log (its tail rotates). A small ring per machine (the last RING_N hit / contact events) is
## kept all mission; a death stamps the machine's entry with its time and DeathCause label. Cost: one
## array append per hit (hits already cost far more); nothing per frame; a ring is capped at RING_N.
##
## Event = [mission_t, tag, part, amount, agl, speed km/h, mode, extra]; tag tells apart a Grappler
## SWIPE / SLAM / BODY CONTACT, a Tank-class PILE-ON, a RAM, a LASER ...; extra is "PINNED x3 DOWNED".

const RING_N := 8

static var _m := {}  # instance id -> {who, slot, ring: Array, dead: Array([mission_t, cause]) or []}
static var _last_t := 0.0


## Who hit it, by the hit's kind string (take_damage's `kind` / `what`).
static func tag_of(kind: String, part: String) -> String:
	var k := kind.to_lower()
	if k.begins_with("grappler") or k == "grappler-class":
		if k == "grappler_slam" or part == "slam":
			return "GRAPPLER SLAM"
		if part.begins_with("swipe"):
			return "GRAPPLER SWIPE"
		if k == "grappler-class":
			return "GRAPPLER BLOW"
		return "GRAPPLER BODY CONTACT"
	if k.begins_with("destroyer"):
		return "DESTROYER " + ("TOP" if k.ends_with("top") else ("RAM" if k.ends_with("ram") else "CONTACT"))
	if k == "tank" or k == "overrun" or k == "ram_tank" or k == "herd":
		return "TANK PILE-ON" if k != "ram_tank" else "RAM THROUGH TANKS"
	if k == "warrior":
		return "SOLDIER BITE"
	if k.contains("laser"):
		return "LASER"
	if k == "ram":
		return "RAMMED"
	return kind.to_upper()


static func _ring(m: Object) -> Dictionary:
	var t: float = Hitch.mission_t
	if t < _last_t - 1.0:
		_m.clear()  # (the clock went back: a new mission)
	_last_t = t
	var id := m.get_instance_id()
	if not _m.has(id):
		_m[id] = {"who": String(m.get("callsign")) if m.get("callsign") != null else "PLAYER", "slot": int(m.get("slot")) if m.get("slot") != null else -1,
			"player": m is PilotMech, "ring": [], "dead": []}
	return _m[id]


static func _mode(m: Object) -> String:
	var ph := String(m.get("phase")) if m.get("phase") != null else "mech"
	if ph != "mech":
		return ph.to_upper()
	var agl := float(m.get("agl")) if m.get("agl") != null else 0.0
	if m.get("hover") == true:
		return "HOVER"
	return "AIRBORNE" if agl > 3.0 else "GROUND"


static func _state(m: Object) -> String:
	var s := ""
	if m.get("pinned") == true:
		s += " PINNED"
	if m.get("downed") == true:
		s += " DOWNED"
	var l = m.get("latched")
	if l != null and int(l) > 0:
		s += " x%d CLINGING" % int(l)
	return s.strip_edges()


static func _push(m: Object, tag: String, part: String, amount: float) -> void:
	var d := _ring(m)
	var r: Array = d["ring"]
	var sp := 0.0
	var v = m.get("vel")
	if v is Vector3:
		sp = (v as Vector3).length() * 3.6
	elif m.has_method("speed_kmh"):
		sp = float(m.speed_kmh())
	r.append([Hitch.mission_t, tag, part, amount, float(m.get("agl")) if m.get("agl") != null else 0.0, sp, _mode(m), _state(m)])
	if r.size() > RING_N:
		r.pop_front()


## A hit with a number on it (Wingman.take_damage / PilotMech.take_damage).
static func hit(m: Object, part: String, amount: float, kind: String) -> void:
	if kind == "grappler_part":
		return  # (the pieces of one swipe: the swipe itself is already the event)
	_push(m, tag_of(kind, part), part, amount)


## An event with no damage of its own: PINNED, KNOCKED DOWN, DRAGGED DOWN, a swipe's marker.
static func note(m: Object, tag: String, part := "") -> void:
	_push(m, tag, part, 0.0)


static func died(m: Object, cause: String) -> void:
	var d := _ring(m)
	if not (d["dead"] as Array).is_empty():
		return
	d["dead"] = [Hitch.mission_t, cause]
	_push(m, "DEATH", "", 0.0)


static func clear() -> void:
	_m.clear()
	_last_t = 0.0


## The report's text: one block per machine lost this mission (the player too).
static func report() -> String:
	var rows: Array = []
	for id in _m:
		var d: Dictionary = _m[id]
		if not (d["dead"] as Array).is_empty():
			rows.append(d)
	if rows.is_empty():
		return "  (no machine lost this mission)\n"
	rows.sort_custom(func(a, b): return float(a["dead"][0]) < float(b["dead"][0]))
	var t := ""
	for d in rows:
		t += "  %s%s (slot %d)  lost at %.1f s  cause: %s\n" % [d["who"], " [PLAYER]" if d["player"] else "", d["slot"], d["dead"][0], d["dead"][1]]
		for e in d["ring"]:
			if e[1] == "DEATH":
				continue
			t += "      %7.1f s  %-22s %-9s %s  AGL %.0f m  %.0f km/h  %s%s\n" % [e[0], e[1], e[2], ("-%.0f" % e[3]).rpad(5) if e[3] > 0.0 else "     ", e[4], e[5], e[6],
				("  [" + e[7] + "]") if e[7] != "" else ""]
	return t
