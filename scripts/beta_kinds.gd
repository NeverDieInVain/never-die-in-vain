class_name BetaKinds
extends RefCounted
## BETA KINDS (0.7.10, the 0.7.10 list's item 11, JSON hooks): the BETA classes' numbers in one data file,
## res://data/beta_kinds.json, for mods. Read once, the first time the swarm's script loads (its static tables: Swarm.KINDS,
## SIZE_K, TURN_DEG, _HALF_H / _RADIUS and the attack / armour numbers in swarm_state.gd; FortClass and HeavyLaser's own;
## Weapons.SLUG_COST / AP_COST),
## through Mods.read_json, so a mod's whole file and its patch files (patches/<id>/data/beta_kinds.json) both work. Mods load
## at launch only, so once a run is enough. Nothing here is read per BETA per tick: the callers keep typed fields and tables.
##
## Each number in the game's code is its own fallback: BetaKinds.num("tank.hp", 2.0). The file the game ships holds exactly
## those numbers, so without a mod nothing changes. Change a number in the file, not only in the code: the file's wins (a
## line in the log, "BETA KINDS: tank.hp 4 (the game's 2)", says where they differ).
## Checked at load: a value out of range goes to the nearest (SPEC), one that isn't a number or a key the game doesn't know
## is left out, one "BETA KINDS: ..." line each; a file that isn't a JSON object with a "kinds" object is skipped whole (the
## game's numbers). docs/MODDING.md "BETA classes".

const PATH := "res://data/beta_kinds.json"
## What the file may hold, by kind: a key's [min, max], or an object of the same. ("rifle" / "heavy": the Destroyer-class's
## zones, the share of a 36 mm round / of the 120 mm, shells and blasts. slug_cost / ap_cost: the energy, of 1.0 at the
## muzzle, the hand gun's 120 mm slug / the pintle cannons' AP rounds spend going through one: Weapons.SLUG_COST, AP_COST.)
const _HP := [0.1, 2000.0]
const _SPEED := [1.0, 100.0]
const _SIZE := [0.5, 2.0]
const _TURN := [10.0, 720.0]
const _DMG := [0.0, 1000.0]
const _K := [0.0, 10.0]
const _ZONE := {"rifle": _K, "heavy": _K}
const _COST := [0.0, 20.0]
const THRU := ["warrior", "tank", "laser", "grappler", "destroyer"]  # (the kinds with a slug_cost / ap_cost)
## BETA ARMOUR (0.7.10, the Developer 2026-12-21: "Add BETA soak hooks"): every kind's flat soak, and the small kinds' parts.
## soak: taken off each hit on its hit points, after its armour's shares; soak_floor: the share of a hit that always gets
## through, however big the soak (soaked()). The parts (Tank, Soldier, Laser, Grappler): front / flank / back by the round's
## line against its facing, legs by where it passes; each {"rifle", "heavy"} as the Destroyer-class's zones (Swarm.part_of).
## The game's: no soak, every part 1.0, so nothing changes without a mod.
const _SOAK := [0.0, 100.0]
const _FLOOR := [0.0, 1.0]
const PARTS := ["front", "flank", "back", "legs"]
## THE LASERS' FIRING (0.7.12, a modder: the Laser-class's targeting "is really not good for modding"): laser.fire (LaserNet) and
## heavy_laser.fire (HeavyLaser). The floors keep a beam from being fired every tick, the ranges and margins a sight line's cost bounded.
const _ON := [0.0, 1.0]
const LASER_FIRE := {"charge_s": [0.3, 30.0], "cooldown_s": [1.0, 300.0], "cooldown_spread_s": [0.0, 120.0], "group_gap_s": [0.0, 60.0],
	"beam_s": [0.05, 1.0], "damage": _DMG, "turn": [2.0, 720.0], "cone": [1.0, 180.0], "range": [500.0, 40000.0], "range_fade": [1.0, 20000.0],
	"lost_rate": [0.1, 20.0], "masked_rate": [0.0, 20.0], "grace_s": [0.0, 20.0],
	"targets": {"tsf_first": _ON, "busy_s": [0.0, 30.0], "shells": _ON, "shell_range": [100.0, 40000.0], "ships": _ON, "installations": _ON,
		"installation_gap_min": [1.0, 600.0], "installation_gap_max": [1.0, 600.0]},
	"ordnance": {"rockets": _ON, "chaff_shells": _ON, "containers": _ON, "missiles": _ON, "tries": [1.0, 12.0], "rest": [0.25, 10.0], "low": [0.0, 5000.0],
		"envelope": _ON, "bodies": _ON},
	"ceiling": {"ops": [10.0, 5000.0], "floor": [-1.0, 500.0], "floor_top": [0.0, 500.0], "blend": [1.0, 200.0], "envelope": _ON,
		"envelope_height": [0.0, 5000.0], "envelope_length": [50.0, 50000.0], "near_k": [0.0, 1.0], "near_from": [0.0, 40000.0], "near_to": [1.0, 40000.0],
		"point_blank": [0.0, 5000.0], "point_blank_crowd": [0.0, 60.0]},
	"sight": {"ground": _ON, "buildings": _ON, "trees": [0.0, 3.0], "eye": [1.0, 60.0], "near_eye": [1.0, 500.0], "near_target": [1.0, 500.0], "bodies": _ON,
		"bodies_margin": [0.0, 12.0], "bodies_contact": [0.0, 20.0], "bodies_ends": [50.0, 1500.0]}}
const HEAVY_FIRE := {"charge_s": [1.0, 60.0], "cooldown_s": [3.0, 600.0], "cooldown_spread_s": [0.0, 300.0], "first_s": [0.0, 600.0], "drop_s": [0.0, 60.0],
	"damage": _DMG, "range": [500.0, 40000.0], "low_range": [0.0, 40000.0],
	"targets": {"players": [0.0, 10.0], "wing": [0.0, 10.0], "flyers_first": _ON, "ships": _ON, "ships_first": _ON, "ship_charge_s": [1.0, 120.0],
		"ship_cooldown_s": [3.0, 1200.0], "ship_spoil": [1.0, 10000.0]},
	"ceiling": {"deck": [0.0, 1000.0], "height_cap": [0.0, 20000.0]},
	"sight": {"ground": _ON, "buildings": _ON, "bodies": _ON, "look_s": [0.1, 5.0], "near_eye": [1.0, 300.0], "near_target": [1.0, 300.0]}}
const SPEC := {
	"tank": {"hp": _HP, "speed": _SPEED, "size": _SIZE, "turn": _TURN,
		"attack": {"wind_min": [0.05, 3.0], "wind_max": [0.05, 3.0], "leap_cd_min": [0.0, 30.0], "leap_cd_max": [0.0, 30.0],
			"ram_dmg": [0.0, 100.0], "ram_dmg_v": [0.0, 2.0]},
		"armour": {"slug_cost": _COST, "ap_cost": _COST, "soak": _SOAK, "soak_floor": _FLOOR,
			"front": _ZONE, "flank": _ZONE, "back": _ZONE, "legs": _ZONE}},
	"warrior": {"hp": _HP, "speed": _SPEED, "size": _SIZE, "turn": _TURN, "attack": {"bite": [0.0, 100.0]},
		"armour": {"slug_cost": _COST, "ap_cost": _COST, "soak": _SOAK, "soak_floor": _FLOOR,
			"front": _ZONE, "flank": _ZONE, "back": _ZONE, "legs": _ZONE}},
	"grappler": {"hp": _HP, "speed": _SPEED, "size": _SIZE, "turn": _TURN,
		"attack": {"slam_torso": _DMG, "slam_down_torso": _DMG, "slam_leg": _DMG, "slam_pintle": _DMG, "swipe_arm": _DMG,
			"swipe_torso": _DMG, "swipe_head": _DMG, "swipe_pintle": _DMG, "pounce_pin": _DMG, "ally_slam": [0.0, 5000.0],
			"ally_swipe": [0.0, 5000.0]},
		"armour": {"claw_hp": [0.5, 500.0], "slug_cost": _COST, "ap_cost": _COST, "soak": _SOAK, "soak_floor": _FLOOR,
			"front": _ZONE, "flank": _ZONE, "back": _ZONE, "legs": _ZONE}},
	"destroyer": {"hp": _HP, "speed": [5.0, 100.0], "size": _SIZE, "accel": [1.0, 100.0], "accel_top": [1.0, 100.0],
		"brake": [0.5, 50.0], "turn": [0.5, 60.0], "turn_slow": [1.0, 180.0],
		"attack": {"trample_v": [0.0, 100.0]},
		"armour": {"crest": _ZONE, "crest_slug_square": _K, "flank": _ZONE, "back": _ZONE, "legs": _ZONE, "belly": _ZONE,
			"side_back_ttk": [0.1, 10.0], "slug_cost": _COST, "ap_cost": _COST, "soak": _SOAK, "soak_floor": _FLOOR}},
	"laser": {"hp": _HP, "fire": LASER_FIRE, "armour": {"slug_cost": _COST, "ap_cost": _COST, "soak": _SOAK, "soak_floor": _FLOOR,
		"front": _ZONE, "flank": _ZONE, "back": _ZONE, "legs": _ZONE}},
	"fort": {"hp": [10.0, 20000.0], "attack": {"slam": _DMG}, "armour": {"knee_hp": [1.0, 5000.0], "hide_k": _K, "leg_k": _K,
		"soak": _SOAK, "soak_floor": _FLOOR}},
	"heavy_laser": {"hp": [10.0, 20000.0], "fire": HEAVY_FIRE, "armour": {"hide_k": _K, "eye_k": [0.0, 50.0], "heavy_dmg": _DMG,
		"soak": _SOAK, "soak_floor": _FLOOR}},
}

static var _vals := {}  # "tank.attack.wind_min" -> the file's number, checked (only those it gives)
static var _loaded := false
static var _classes: Variant = null  # (the file's "classes", unread: BetaClasses)


## The file's "classes" (NEW BETA CLASSES, 0.7.12), as it stands there; null without one.
static func classes_raw() -> Variant:
	_load()
	return _classes


## The file's number at `path` ("grappler.attack.slam_torso"), else `game` (the code's own). Called once per number, at load.
static func num(path: String, game: float) -> float:
	_load()
	if not _vals.has(path):
		return game
	var v := float(_vals[path])
	if v != game:
		print("BETA KINDS: %s %s (the game's %s)" % [path, v, game])
	return v


## A [rifle, heavy] pair (the Destroyer-class's zones) at `path`, else the game's.
static func pair(path: String, game: Array) -> Array:
	return [num(path + ".rifle", float(game[0])), num(path + ".heavy", float(game[1]))]


## A copy of `game` (kind -> number) with `key` from the file for each of `kinds`.
static func table(key: String, game: Dictionary, kinds: Array) -> Dictionary:
	var out := game.duplicate()
	for k: String in kinds:
		out[k] = num("%s.%s" % [k, key], float(game[k]))
	return out


## BETA ARMOUR: the kind's soak, (soak, soak_floor); (0, 0) the game's.
static func soak_of(kind: String) -> Vector2:
	return Vector2(num(kind + ".armour.soak", 0.0), num(kind + ".armour.soak_floor", 0.0))


## A hit of `d` after the soak `s` (soak_of): s.x off it, never under s.y of it. No soak: d itself.
static func soaked(d: float, s: Vector2) -> float:
	if s.x <= 0.0 or d <= 0.0:
		return d
	return maxf(d - s.x, d * s.y)


## BETA ARMOUR: a small kind's parts, [[rifle, heavy] for each of PARTS], or [] when every one is 1.0 (the game's: then
## Swarm.hit doesn't look).
static func parts_of(kind: String) -> Array:
	var out := []
	var any := false
	for p: String in PARTS:
		var pr := pair("%s.armour.%s" % [kind, p], [1.0, 1.0])
		any = any or float(pr[0]) != 1.0 or float(pr[1]) != 1.0
		out.append(pr)
	return out if any else []


## The kind's own numbers (Swarm.KINDS_MODEL's hp, speed and the Destroyer-class's charge) with the file's laid on.
static func kind_row(kind: String, game: Dictionary) -> Dictionary:
	var out := game.duplicate()
	var sp: Dictionary = SPEC.get(kind, {})
	for key: String in game:
		if sp.get(key) is Array:
			out[key] = num("%s.%s" % [kind, key], float(game[key]))
	return out


static func _load() -> void:
	if _loaded:
		return
	_loaded = true
	var d = Mods.read_json(PATH) if Mods != null else JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if not d is Dictionary or not (d as Dictionary).get("kinds") is Dictionary:
		print("BETA KINDS: %s isn't a JSON object with a \"kinds\" object: the game's own numbers" % PATH.trim_prefix("res://"))
		if Mods != null:
			Mods.problem_in(PATH, "not a JSON object with a \"kinds\" object: the game's own numbers are used")
		return
	for k in d:
		if not String(k) in ["about", "kinds", "classes"]:
			_note(String(k), "isn't one the game knows: left out")
	_classes = d.get("classes")
	_walk(d["kinds"], SPEC, "")


static func _walk(src: Dictionary, spec: Dictionary, at: String) -> void:
	for key in src:
		var p := at + str(key).substr(0, 40)
		if not spec.has(key):
			_note(p, "isn't one the game knows: left out")
			continue
		var s = spec[key]
		var v = src[key]
		if s is Dictionary:
			if v is Dictionary:
				_walk(v, s, p + ".")
			else:
				_note(p, "must be an object: left out")
			continue
		if not (v is float or v is int) or not is_finite(float(v)):
			_note(p, "must be a number: left out")
			continue
		var n := clampf(float(v), float(s[0]), float(s[1]))
		if n != float(v):
			_note(p, "%s -> %s (%s to %s)" % [v, n, s[0], s[1]])
		_vals[p] = n


static func _note(path: String, s: String) -> void:
	print("BETA KINDS: %s %s" % [path, s])
	if Mods != null:
		Mods.problem_in(PATH, "%s %s" % [path, s], path)
