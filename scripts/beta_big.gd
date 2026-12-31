class_name BetaBig
extends RefCounted
## BIG BETA FOR MODS (0.7.12, the Developer 2026-12-23: "lets make a few template BETA that modders could use, duplicate and change"):
## one-off creatures, each a node of its own as the Fort-class is (the small ones, thousands in the swarm: BetaClasses). Data only,
## no scripts: data/beta_big.json's "big" holds {id: {"base" | "from", "name", "tint", the base's numbers}}. A mod adds its own with a
## patch file, {"big": {"my_worm": {"from": "tunneler", "name": "MY WORM", "hp": 4000}}}: "from" copies another entry whole, then its
## own fields go over it.
## A mission brings them in: "big_beta": [{"class": id, "at": [x, z] (or "x", "z"), "yaw": deg, "wake_r": m}]. Every machine makes the
## same list in the same order, a creature's place in it its net id; the host runs them (BigCreature).
## A BASE is a script in BASES with
##   const MOD_NUMS := {"hp": [min, max, the game's], ...}                       every number a mod may set (bools as 0 / 1)
##   static func mod_make(main, d: Dictionary, at: Vector3, yaw: float, id: int) -> Node3D     d: the checked entry, every number there
## Checked once, at the first ask: a bad entry is left out, a bad number goes to the nearest or is left out, a line each.

const PATH := "res://data/beta_big.json"
const BASES := {
	"tunneler": "res://scripts/big_tunneler.gd",
	"spitter": "res://scripts/big_spitter.gd",
	"alpha": "res://scripts/alpha_tank.gd",
	"fort_laser": "res://scripts/big_fort_laser.gd",
	"reaver": "res://scripts/reaver.gd",
	"artillery": "res://scripts/big_artillery.gd",
}
const MAX := 32  # entries
const MAX_PLACED := 12  # in one mission
const NAME_MAX := 24

static var _list := {}  # id -> the checked entry
static var _loaded := false


static func ids() -> Array:
	_load()
	return _list.keys()


## The checked entry (a copy), {} none.
static func get_def(id: String) -> Dictionary:
	_load()
	return (_list[id] as Dictionary).duplicate(true) if _list.has(id) else {}


## Is it a Fort-Laser (or a mod's own made from it)? It's a Fort-class in the code (BigFortLaser), so a custom mission's events and
## markers name it as one of those: "fort:op_<id>" (OpStrains; the players' Discord 2026-12-30: its death never registered).
static func is_fort(id: String) -> bool:
	return String(get_def(id).get("base", "")) == "fort_laser"


## A mission's or a debug scene's "big_beta": "" or what's wrong with it.
static func check(v: Variant) -> String:
	if not v is Array:
		return "\"big_beta\" must be a list"
	if (v as Array).size() > MAX_PLACED:
		return "At most %d big BETA" % MAX_PLACED
	for d in v:
		if not d is Dictionary:
			return "each of \"big_beta\" must be an object"
		if get_def(str(d.get("class", ""))).is_empty():
			return "no big BETA called %s: %s" % [str(d.get("class", "")).left(40), ", ".join(ids())]
		if _at(d) == Vector3.INF:
			return "a big BETA needs \"at\": [x, z]"
	return ""


## The mission's, made (main_core._spawn_forts, every machine).
static func spawn_all(main, list: Array) -> void:
	var e := check(list)
	if e != "":
		_say(e + ": none made")
		return
	for i in list.size():
		var d: Dictionary = list[i]
		var n := spawn(main, String(d["class"]), main._strain_dry(_at(d)), deg_to_rad(float(d["yaw"])) if d.has("yaw") else NAN, i, float(d.get("wake_r", 0.0)))
		if n != null and d.has("own"):
			n.set_meta("own", String(d["own"]))  # (a mission maker's: OpStrains.of_ref)


## TESTS: --big=<id>[,m ahead[,m right]] (100 on), as often as you like: one that far off once the sortie's under way.
static func from_args(main) -> void:
	var n := 100
	for a in OS.get_cmdline_user_args():
		if not a.begins_with("--big="):
			continue
		while main.player == null or main.mission_t <= 0.5:
			await main.get_tree().process_frame
		var f: PackedStringArray = a.substr(6).split(",")
		var fw: Vector3 = main.player.flat_forward()
		var at: Vector3 = main.player.pos + fw * (float(f[1]) if f.size() > 1 else 300.0) + fw.cross(Vector3.UP) * (float(f[2]) if f.size() > 2 else 0.0)
		spawn(main, f[0], at, NAN, n)
		n += 1


## One made: at's height is the ground's. yaw (rad) NAN: facing the pilot. null: no such class, or its code isn't in this build.
static func spawn(main, id: String, at: Vector3, yaw := NAN, net_id := 0, wake_r := 0.0) -> Node3D:
	var d := get_def(id)
	if d.is_empty():
		_say("no big BETA called %s" % id.left(40))
		return null
	at.y = Terrain.height(at.x, at.z)
	if is_nan(yaw):
		var to: Vector3 = main.player.pos - at if main.player != null else Vector3.FORWARD
		yaw = atan2(-to.x, -to.z)
	d["wake_r"] = wake_r
	var n: Node3D = load(BASES[d["base"]]).mod_make(main, d, at, yaw, net_id)
	if n != null:
		n.set_meta("big_beta", id)
		main.world_root.add_child(n)
		print("BIG BETA: %s \"%s\" (%s) #%d at (%.0f, %.0f)" % [id, d["name"], d["base"], net_id, at.x, at.z])
	return n


static func _at(d: Dictionary) -> Vector3:
	var a = d.get("at")
	var x = a[0] if a is Array and a.size() >= 2 else d.get("x")
	var z = a[1] if a is Array and a.size() >= 2 else d.get("z")
	return Vector3(float(x), 0.0, float(z)) if _num(x) and _num(z) else Vector3.INF


static func _load() -> void:
	if _loaded:
		return
	_loaded = true
	var f = Mods.read_json(PATH) if Mods != null else JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if not f is Dictionary or not f.get("big") is Dictionary:
		_bad("%s isn't a JSON object with a \"big\" object: none" % PATH)
		return
	var ks: Array = f["big"].keys()
	ks.sort()  # (the same order on every machine)
	for k in ks:
		var id := str(k)
		if id.begins_with("_"):
			continue
		if _list.size() >= MAX:
			_bad("%s left out: at most %d" % [id.left(40), MAX])
			continue
		var d := _read(id, f["big"])
		if not d.is_empty():
			_list[id] = d


static func _read(id: String, all: Dictionary) -> Dictionary:
	if id.length() > 32 or id != id.to_lower() or not id.is_valid_ascii_identifier():
		_bad("%s left out: an id is 1 to 32 of a-z, 0-9 and _, not starting with a digit" % id.left(40))
		return {}
	# "from", followed to the entry with a "base"; the nearest entry's fields win
	var raw := {}
	var at := id
	var seen := []
	while true:
		if at in seen or not all.get(at) is Dictionary:
			_bad("%s left out: \"from\" %s" % [id, "goes round in a circle" if at in seen else "names no entry: %s" % at.left(40)])
			return {}
		seen.append(at)
		raw.merge(all[at])
		if not (all[at] as Dictionary).has("from"):
			break
		at = str(all[at]["from"])
	raw.erase("from")
	var base := str(raw.get("base", ""))
	if not BASES.has(base) or not ResourceLoader.exists(BASES[base]):
		_bad("%s left out: no base called %s" % [id, base.left(40)])
		return {}
	if base == "reaver" and Reaver.held_back():  # (a build: its model and sounds aren't in it)
		_bad("%s left out: the base reaver isn't in this build" % id)
		return {}
	var sc: GDScript = load(BASES[base])
	var cs := sc.get_script_constant_map()
	if not cs.has("MOD_NUMS"):
		_bad("%s left out: the base %s can't be used by mods yet" % [id, base])
		return {}
	var nums: Dictionary = cs["MOD_NUMS"]
	var out := {"id": id, "base": base, "name": id.to_upper().replace("_", " ").left(NAME_MAX), "tint": null}
	for n: String in nums:
		out[n] = float(nums[n][2])
	for k in raw:
		var x = raw[k]
		var key := str(k)
		if key == "base" or key.begins_with("_"):
			continue
		elif key == "name" and x is String and x.strip_edges() != "":
			out["name"] = x.strip_edges().replace("\n", " ").left(NAME_MAX)
		elif key == "tint" and x is String and Color.html_is_valid(x):
			out["tint"] = Color(Color.html(x), 1.0)
		elif nums.has(key) and (_num(x) or x is bool):
			var v := clampf(float(x), float(nums[key][0]), float(nums[key][1]))
			if v != float(x):
				_bad("%s.%s %s -> %s (%s to %s)" % [id, key, x, v, nums[key][0], nums[key][1]])
			out[key] = v
		else:
			_bad("%s.%s left out: %s" % [id, key.left(40), "not a value it takes" if nums.has(key) or key in ["name", "tint"] else "%s takes name, tint, %s" % [base, ", ".join(nums.keys())]])
	return out


static func _num(v: Variant) -> bool:
	return (v is float or v is int) and is_finite(float(v))


static func _say(s: String) -> void:
	print("BIG BETA: " + s)


## What an entry in the file asked for and didn't get: the log, and the MODS page (Mods.problems).
static func _bad(s: String) -> void:
	_say(s)
	if Mods != null:
		Mods.problem_in(PATH, s)
