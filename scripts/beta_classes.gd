class_name BetaClasses
extends RefCounted
## NEW BETA CLASSES FROM MODS (0.7.12, a modder 2026-12-23: "define entirely new BETA classes ... while keeping the original
## classes intact"): data/beta_kinds.json's "classes" object (BetaKinds reads the file; the game's own has none), each a class
## BASED ON one of the five the swarm runs. The five are baked into the store, the C++ step and trace, the wing's and the
## army's tables and the awards (Swarm.KIND_OF, 0 to 4), so a new class doesn't add a sixth: every one of its BETA IS its base
## there (the store's _ki), and what it has of its own is laid on that BETA by its id (Swarm._cls):
##   at its birth: its hit points (_hp), its run (_vspd), its role (_vrole), whether it flinches (_vnf);
##   when it's hit: its own soak and parts (a row of its own in Swarm.SOAK / PARTS_K / ARMOURED: Swarm._ax);
##   when it strikes: "damage" (Swarm._dmg_k);
##   how it's drawn: chunks of its own (Swarm._dk) with its own material: size, tint (swarm.gdshader CLASS_TINT).
## Nothing here costs a mission without one: Swarm._cls is empty, and only a hit, a death or a chunk change asks.
## A herd or wave takes them with "classes": {"<id>": share of its base class} (Place.check_classes; Swarm._cls_plan).
## Every machine works out the same BETA from the same mission and the same file (the multiplayer key has it), so nothing
## goes over the wire.
## Checked once, at the first ask: a class with a bad id or base is left out whole, a bad number goes to the nearest or is left
## out, a "BETA CLASSES: ..." line each. docs/MODDING.md "New BETA classes".

const MAX := 16  # (each is drawn apart from its base: more draw calls)
const NAME_MAX := 24
const BASES := ["tank", "warrior", "grappler", "destroyer", "laser"]
const BASE_NAMES := {"tank": "Tank-class", "warrior": "Soldier-class", "grappler": "Grappler-class", "destroyer": "Destroyer-class", "laser": "Laser-class"}
const ROLES := {"none": 0, "spearhead": 1, "flanker": 2, "hanger": 3}  # (Swarm.ROLE_*)
const _MOVERS := ["tank", "warrior", "grappler"]  # (the Destroyer-class's charge and the Laser-class's fire are their own code)
## Its numbers: [min, max, the bases that take it]. (size: only drawn. The hit volumes are the base's, in the C++ trace.)
const NUMS := {"hp": [0.1, 2000.0, BASES], "speed": [1.0, 60.0, _MOVERS], "damage": [0.0, 5.0, _MOVERS],
	"size": [0.75, 1.35, ["tank", "warrior", "grappler", "destroyer"]]}
const KEYS := ["base", "name", "tint", "role", "flinch", "armour", "fire", "hp", "speed", "damage", "size"]
## A class based on the Laser-class: what of BetaKinds.LASER_FIRE it may have of its own (LaserNet.CF_KEYS). The rest is one for every
## Laser-class: the ceiling, its sight lines and the HUD's figure are worked out for all of them together.
const FIRE := ["charge_s", "cooldown_s", "cooldown_spread_s", "damage", "targets.shells", "sight.bodies"]
const SHARE := [0.0, 1.0]
const STEPS := [0.0, 0.05, 0.1, 0.2, 0.3, 0.4, 0.5, 0.6, 0.7, 0.8, 0.9, 1.0]  # (the builder's)

## [{id, base, ki, name, dk (its draw key), tint (Color or null), role (-1: as its base), flinch (null: as its base), hp, speed,
## damage, size (-1: its base's), fire ({} or FIRE's keys -> its own), soak (Vector2), parts ([] or [[rifle, heavy] x4])}], by id.
static var list: Array = []
static var _of := {}  # id -> its place in list
static var _loaded := false


static func any() -> bool:
	_load()
	return not list.is_empty()


static func ids() -> Array:
	_load()
	return list.map(func(d): return d["id"])


## Its place in list, -1 none.
static func find(id: String) -> int:
	_load()
	return int(_of.get(id, -1))


## The name of the class creature c is of ("" one of the game's own): the sensor computer's label (TargetId).
static func name_of(c: Dictionary) -> String:
	var s: Swarm = Swarm._cur
	if s == null or s._cls.is_empty() or not c.has("_b"):
		return ""
	var i: int = s._cls[c["id"]]
	return String(list[i - 1]["name"]) if i > 0 else ""


## A herd's or wave's "classes" (`what`: "herd" / "wave", for the message; mix: its shares by kind, {} not known here;
## lasers: its Laser-class): "" or what's wrong, in the builder's words.
static func check(v: Variant, what: String, mix := {}, lasers := 0) -> String:
	if not v is Dictionary:
		return "\"classes\" must be an object: a BETA class's id and its share, 0 to 1"
	var sum := {}
	for k in v:
		var id := str(k)
		var i := find(id)
		if i < 0:
			return "no BETA class called %s in \"classes\": %s" % [id.left(40), "your mods add %s" % ", ".join(ids()) if any() else "the mod that adds it isn't on"]
		if not _num(v[k]) or float(v[k]) < SHARE[0] or float(v[k]) > SHARE[1]:
			return "\"%s\" in \"classes\" is a share of the %s's %s, 0 to 1" % [id, what, BASE_NAMES[list[i]["base"]]]
		var base: String = list[i]["base"]
		sum[base] = float(sum.get(base, 0.0)) + float(v[k])
		if float(sum[base]) > 1.001:
			return "the \"classes\" shares based on the %s add up to more than all of them" % BASE_NAMES[base]
		if float(v[k]) > 0.0 and not mix.is_empty() and (lasers <= 0 if base == "laser" else float(mix.get(base, 0.0)) <= 0.0):
			return "\"%s\" in \"classes\" is based on the %s, and this %s has none" % [id, BASE_NAMES[base], what]
	return ""


## The nearest "classes" to `v` that check() takes (OpAudit's suggestion): the nearest ids, shares brought inside; null: none.
static func mend(v: Variant) -> Variant:
	if not v is Dictionary or not any():
		return null
	var out := {}
	var sum := {}
	for k in v:
		var id := str(k)
		if find(id) < 0:
			var near := ids()
			near.sort_custom(func(a, b): return id.similarity(a) > id.similarity(b))
			if id.similarity(near[0]) < 0.34 or v.has(near[0]):
				continue
			id = near[0]
		var base: String = list[find(id)]["base"]
		var n := snappedf(minf(clampf(float(v[k]), 0.0, 1.0) if _num(v[k]) else 0.5, 1.0 - float(sum.get(base, 0.0))), 0.01)
		if n > 0.0 and not out.has(id):
			out[id] = n
			sum[base] = float(sum.get(base, 0.0)) + n
	return null if out.is_empty() else out


## The MISSION BUILDER's rows for them, a herd's or a wave set's `p`: [{id, name, shown, put (dir -> its new "classes", null
## none)}], [] with no such mod on.
static func rows(p: Dictionary) -> Array:
	var out := []
	_load()
	var cs: Dictionary = p["classes"] if p.get("classes") is Dictionary else {}
	for d: Dictionary in list:
		var id: String = d["id"]
		var cur := float(cs[id]) if _num(cs.get(id)) else 0.0
		out.append({"id": id, "name": d["name"], "shown": "NONE" if cur <= 0.0 else "%d%% OF THE %s" % [roundi(cur * 100.0), String(BASE_NAMES[d["base"]]).to_upper()],
			"put": func(dir: int):
				var at := 0
				for i in STEPS.size():
					if absf(float(STEPS[i]) - cur) < absf(float(STEPS[at]) - cur):
						at = i
				var n := cs.duplicate()
				var v := float(STEPS[clampi(at + dir, 0, STEPS.size() - 1)])
				if v > 0.0:
					n[id] = v
				else:
					n.erase(id)
				return null if n.is_empty() else n})
	return out


static func _load() -> void:
	if _loaded:
		return
	_loaded = true
	var raw = BetaKinds.classes_raw()
	if raw == null:
		return
	if not raw is Dictionary:
		_say("\"classes\" must be an object, a class's id -> its fields: none loaded")
		return
	var ks: Array = (raw as Dictionary).keys()
	ks.sort()  # (the same order on every machine, whatever order the mods load in)
	for k in ks:
		var id := str(k)
		if id.begins_with("_"):
			continue  # (a note)
		if list.size() >= MAX:
			_say("%s left out: at most %d" % [id.left(40), MAX])
			continue
		var d := _read(id, raw[k])
		if d.is_empty():
			continue
		_of[id] = list.size()
		list.append(d)
		print("BETA CLASSES: %s ready: \"%s\", based on the %s%s" % [id, d["name"], BASE_NAMES[d["base"]], _own(d)])


static func _own(d: Dictionary) -> String:
	var s := ""
	for n: String in NUMS:
		if float(d[n]) >= 0.0:
			s += ", %s %s" % [n, d[n]]
	return s


## One class's fields, checked; {} when it can't be used.
static func _read(id: String, v: Variant) -> Dictionary:
	if id.length() < 1 or id.length() > 32 or id != id.to_lower() or not id.is_valid_ascii_identifier():
		_say("%s left out: an id is 1 to 32 of a-z, 0-9 and _, not starting with a digit" % id.left(40))
		return {}
	if BetaKinds.SPEC.has(id):
		_say("%s left out: that's one of the game's own" % id)
		return {}
	if not v is Dictionary:
		_say("%s left out: it must be an object" % id)
		return {}
	var base = v.get("base")
	if not base is String or not base in BASES:
		_say("%s left out: \"base\" must be one of %s%s" % [id, ", ".join(BASES), "" if base == null else ", not %s" % str(base).left(40)])
		return {}
	var out := {"id": id, "base": base, "ki": BASES.find(base), "name": id.to_upper().replace("_", " ").left(NAME_MAX), "dk": "%s:%s" % [base, id],
		"tint": null, "role": -1, "flinch": null, "hp": -1.0, "speed": -1.0, "damage": -1.0, "size": -1.0, "fire": {},
		"soak": BetaKinds.soak_of(base), "parts": [] if base == "destroyer" else BetaKinds.parts_of(base)}
	for k in v:
		var at := "%s.%s" % [id, str(k).left(40)]
		var x = v[k]
		if NUMS.has(k):
			var r: Array = NUMS[k]
			if not base in r[2]:
				_say("%s left out: a class based on the %s doesn't take it" % [at, BASE_NAMES[base]])
			elif not _num(x):
				_say("%s left out: it must be a number" % at)
			else:
				out[k] = _clamp(at, float(x), r)
			continue
		match str(k):
			"base":
				pass
			"name":
				if x is String and String(x).strip_edges() != "":
					out["name"] = String(x).strip_edges().replace("\n", " ").left(NAME_MAX)
				else:
					_say("%s left out: it must be text" % at)
			"tint":
				if x is String and Color.html_is_valid(x):
					out["tint"] = Color(Color.html(x), 1.0)
				else:
					_say("%s left out: it must be a colour such as \"#6080a0\"" % at)
			"role":
				if x is String and ROLES.has(x) and base in _MOVERS and (x != "hanger" or base == "tank"):
					out["role"] = ROLES[x]
				else:
					_say("%s left out: %s" % [at, "a class based on the %s has no roles" % BASE_NAMES[base] if not base in _MOVERS
						else "it must be one of %s" % ", ".join(ROLES.keys().filter(func(q): return q != "hanger" or base == "tank"))])
			"flinch":
				if x is bool and base in ["tank", "warrior"]:
					out["flinch"] = x
				else:
					_say("%s left out: %s" % [at, "it must be true or false" if base in ["tank", "warrior"] else "only a class based on the Tank- or Soldier-class takes it"])
			"armour":
				_armour(out, at, x)
			"fire":
				if base == "laser":
					_fire(out["fire"], at, x, BetaKinds.LASER_FIRE, "")
				else:
					_say("%s left out: only a class based on the Laser-class takes it" % at)
			_:
				if not str(k).begins_with("_"):
					_say("%s left out: a class takes %s" % [at, ", ".join(KEYS)])
	return out


## Its fire: FIRE's keys, where the Laser-class's own "fire" has them.
static func _fire(out: Dictionary, at: String, x: Variant, spec: Dictionary, sub: String) -> void:
	if not x is Dictionary:
		_say("%s left out: it must be an object" % at)
		return
	for k in x:
		var a := "%s.%s" % [at, str(k).left(40)]
		var s = spec.get(k)
		if s is Dictionary:
			_fire(out, a, x[k], s, str(k) + ".")
		elif s is Array and (sub + str(k)) in FIRE:
			if _num(x[k]):
				out[sub + str(k)] = _clamp(a, float(x[k]), s)
			else:
				_say("%s left out: it must be a number" % a)
		elif not str(k).begins_with("_"):
			_say("%s left out: %s" % [a, "every Laser-class has the same (kinds.laser.fire)" if s != null else "a class's fire takes %s" % ", ".join(FIRE)])


## Its armour: soak, soak_floor and (not the Destroyer-class's: its zones are its own) the parts, over its base's.
static func _armour(out: Dictionary, at: String, x: Variant) -> void:
	if not x is Dictionary:
		_say("%s left out: it must be an object" % at)
		return
	var soak: Vector2 = out["soak"]
	var parts: Array = (out["parts"] as Array).duplicate(true)
	if parts.is_empty():
		parts = BetaKinds.PARTS.map(func(_p): return [1.0, 1.0])
	for k in x:
		var a := "%s.%s" % [at, str(k).left(40)]
		var v = x[k]
		if k in ["soak", "soak_floor"]:
			if not _num(v):
				_say("%s left out: it must be a number" % a)
			elif k == "soak":
				soak.x = _clamp(a, float(v), BetaKinds._SOAK)
			else:
				soak.y = _clamp(a, float(v), BetaKinds._FLOOR)
		elif k in BetaKinds.PARTS and out["base"] != "destroyer":
			if not v is Dictionary:
				_say("%s left out: it must be an object with rifle and heavy" % a)
				continue
			for q in v:
				if not q in ["rifle", "heavy"] or not _num(v[q]):
					_say("%s.%s left out: rifle and heavy, two numbers" % [a, str(q).left(40)])
				else:
					parts[BetaKinds.PARTS.find(k)][0 if q == "rifle" else 1] = _clamp("%s.%s" % [a, q], float(v[q]), BetaKinds._K)
		elif not str(k).begins_with("_"):
			_say("%s left out: a class based on the %s takes %s" % [a, BASE_NAMES[out["base"]], "soak and soak_floor" if out["base"] == "destroyer" else "soak, soak_floor, " + ", ".join(BetaKinds.PARTS)])
	out["soak"] = soak
	out["parts"] = parts if parts.any(func(p): return float(p[0]) != 1.0 or float(p[1]) != 1.0) else []


static func _num(v: Variant) -> bool:
	return (v is float or v is int) and is_finite(float(v))


static func _clamp(at: String, v: float, r: Array) -> float:
	var n := clampf(v, float(r[0]), float(r[1]))
	if n != v:
		_say("%s %s -> %s (%s to %s)" % [at, v, n, r[0], r[1]])
	return n


static func _say(s: String) -> void:
	print("BETA CLASSES: " + s)
	if Mods != null:
		Mods.problem_in("data/beta_kinds.json", s, "classes")
