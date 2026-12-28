class_name TsfStats
extends RefCounted
## TSF STATS (0.7.10; the 0.7.10 brainstorm's item 13, "TSF stats in JSON"): one file a machine, res://data/tsf_stats/<id>.json,
## the id a built-in style (MechModel.STYLES) or a custom machine's (TsfCustom). Three blocks, each optional:
##   "flight"  THE AIR DRAG TRIAL's drag (below; used only with the trial on).
##   "armour"  each part's full HP, PilotMech.PART_MAX's keys (head, torso, back, l_arm, r_arm, l_leg, r_leg, l_jump, r_jump,
##             l_pintle, r_pintle); a part left out keeps the standard's. From a quarter to four times the standard part's
##             (ARMOUR_K). PilotMech.part_max: every "how much is left of it" (the HUD, repairs, the wear floors) reads it.
##   "move"    multipliers on the machine's movement, MOVE's keys, 1.0 = the standard, 0.5 to 2.0 (MOVE_K); what each one
##             stands for: MOVE's notes and PilotMech.set_stats, which takes them into plain fields at the launch.
## The game's own files carry no "armour" or "move": every machine flies and takes damage as the standard till a mod says
## otherwise (the Developer decides any machine's own numbers). Players' machines only: the AI wing has its own flight model
## (Wingman, TsfAir) and the standard armour.
## Read through Mods.read_json, so a mod's whole file and its patch file (patches/<mod id>/data/tsf_stats/<id>.json) both work,
## once per id (mods load at the launch only). Every data/ file is in the multiplayer key (Mods.mp_key): two games join only
## with the same stats. A custom machine's tsf.json isn't (tsf/ is the drawing's), so its own "armour" / "move" go in by wire().
##
## "flight", THE AIR DRAG TRIAL (E桐子's proposal, Discord 2026-12-19, "Expanding TSF aerodynamics"; the Developer 2026-12-21:
## "flight path marker and directional drag as a trial - with each TSF getting a drag profile based on its inherent shape (F4's
## are chunky and not aerodynamic) and also its loadout (bulky missile pods), this can add into the .json section for modability"):
##
##   "drag_fwd"   x NOE's drag (PilotMech.NOE_DRAG) flying nose first, and up / down. 1.0 = as before the trial. It sets the
##                top speed (600 km/h cruise and 1000 boost at 1.0; the top goes as 1 / sqrt(drag)) and how soon a dash's
##                overspeed bleeds off.
##   "drag_side"  x NOE's drag on a SIDEWAYS slide that nothing is pushing (no A / D, no kick, blast, dash or spin): how soon a
##                skid or a turn-round's slide dies. 3.0 = it bleeds off three times as hard as before. While A / D or a kick
##                pushes it sideways the slide drags at "drag_fwd" (the strafe and the dodges keep their reach).
##
## A custom machine's tsf.json may carry the same blocks (TsfCustom.register keeps "flight"; "armour" and "move" are read from
## its entry once it keeps those too); a block it doesn't carry comes from this folder's file for its id, else from its base machine. A machine with no file: the standard (DEFAULT, PilotMech.PART_MAX, MOVE).
## THE LOADOUT on top: each gun's, shield's and rack's "drag" in its equipment file (Equipment, data/equipment/), PYLON_DRAG for what
## the shoulder pylons carry: extra drag as a share (0.05 = 5 % more), added up and laid over both directions.
## "flight" is used only with the trial on (Game.aero_trial, SETTINGS > GAMEPLAY > AIR DRAG (TRIAL)); off, every machine flies
## exactly as before.
## Checked at load: a value out of range goes to the nearest, one that isn't a number or a key the game doesn't know is left out,
## a line in the log each (TSF STATS: ...); a bad file is skipped. docs/MODDING.md "TSF stats".

const ROOT := "res://data/tsf_stats"
const DEFAULT := {"drag_fwd": 1.0, "drag_side": 3.0}
const FLIGHT := {"drag_fwd": [0.5, 2.0], "drag_side": [0.5, 8.0]}  # [min, max]
const GEAR_DRAG := [0.0, 0.3]  # an equipment file's "drag" (Equipment._gun / _shield)
## What each shoulder pylon's load adds (Livery.pylon_side): the AC Type 87-P, the old 57 mm, a Type-79 in its sheath, the
## mothballed 120 mm, nothing. A mod's gun in the 87-P's place (Livery "pylon_guns"): its own file's "drag" instead.
const PYLON_DRAG := {"t87": 0.02, "ac57": 0.03, "sword": 0.01, "cannon": 0.04, "none": 0.0}
## "armour": a part's HP from this share of the standard part's (PilotMech.PART_MAX) to this.
const ARMOUR_K := [0.25, 4.0]
## "move": each key a multiplier, 1.0 = the standard; what it multiplies in PilotMech (set_stats).
const MOVE := {
	"walk_speed": 1.0,  # on the legs: the walk (WALK_SPEED; the A-10's TSA_WALK)
	"run_speed": 1.0,  # the run (RUN_SPEED; TSA_RUN)
	"ground_accel": 1.0,  # the legs getting up to speed (GROUND_ACCEL, RUN_SPOOL_ACCEL)
	"turn": 1.0,  # the hull's turn on the legs and in jump mode (GROUND_TURN)
	"jump": 1.0,  # Space's jump off the legs (LEG_JUMP_V)
	"hop": 1.0,  # Q / E's sidestep hop off the legs (HOP_SIDE)
	"skim_speed": 1.0,  # Shift's skim along the ground (SKIM_SPEED)
	"skim_accel": 1.0,  # (SKIM_ACCEL)
	"hover_speed": 1.0,  # jump mode on the units, W / A / S / D (HOVER_SPEED; TSA_SPEED)
	"hover_top": 1.0,  # jump mode with Shift (HOVER_TOP, the Forefront style's FF_BOOST_TOP; TSA_TOP)
	"hover_accel": 1.0,  # (HOVER_ACCEL, FF_ACCEL, TSA_ACCEL)
	"hover_boost": 1.0,  # Shift's push (HOVER_BOOST_ACCEL, FF_BOOST_ACCEL, TSA_BOOST_ACCEL)
	"hover_brake": 1.0,  # the retro-brake letting go (HOVER_BRAKE, TSA_BRAKE)
	"climb": 1.0,  # Space's top climb on the units (CLIMB_MAX, BOOST_CLIMB_MAX, FF_CLIMB_MAX, FF_BOOST_CLIMB_MAX)
	"jink": 1.0,  # Q / E's jet jink in the air (JET_STEP_SPEED)
	"noe_speed": 1.0,  # NOE's top speed, cruise and boost (600 / 1000 km/h): NOE_DRAG / x^2 (FF_NOE_TOP with it)
	"noe_accel": 1.0,  # NOE's thrust, the top speed kept (NOE_THRUST, NOE_BOOST, the drag x the same)
	"noe_turn": 1.0,  # the hull's turn in NOE (NOE_TURN)
	"noe_carve": 1.0,  # how hard the flight path follows the nose (NOE_CARVE, BANK_A)
	"noe_strafe": 1.0,  # A / D in NOE (NOE_LATERAL)
	"noe_brake": 1.0,  # S in NOE (NOE_BRAKE)
	"roll_rate": 1.0,  # Q / E's roll in NOE (ROLL_RATE)
	"dash": 1.0,  # THE HARD DASH's reach: its burn stretched so a level dash's whole run goes x this; a vertical one's height
	"dash_heat": 1.0,  # the units' heat a hard dash (HardDash.HEAT, HB_HEAT)
	"burn": 1.0,  # every propellant use (PilotMech._burn; on top of a mission's tank size)
	"heat": 1.0,  # boost heating the units (HEAT_RATE)
	"cool": 1.0,  # the units cooling (COOL_RATE)
}
const MOVE_K := [0.5, 2.0]

static var _flight := {}  # id -> its checked "flight" block (DEFAULT's keys), read once
static var _armour := {}  # id -> its checked armour: every part, HP
static var _move := {}  # id -> its checked "move": every MOVE key
static var _files := {}  # id -> its data file read (through Mods.read_json), or null


## A machine's own "flight" block: {"drag_fwd", "drag_side"}. `id`: a built-in style or a custom machine's id.
static func flight_of(id: String) -> Dictionary:
	if not _flight.has(id):
		var src := _own(id, "flight")
		if src.is_empty() and TsfCustom.has(id):
			_flight[id] = flight_of(TsfCustom.base_of(id)).duplicate()  # (no block or file of its own: its base machine's)
		else:
			_flight[id] = _checked(src, "flight", DEFAULT, FLIGHT)
	return _flight[id]


## A machine's armour: every part (PilotMech.PART_MAX's keys) with its full HP. Read-only: PilotMech keeps it as it is.
static func armour_of(id: String) -> Dictionary:
	if not _armour.has(id):
		var src := _own(id, "armour")
		if src.is_empty() and TsfCustom.has(id):
			_armour[id] = armour_of(TsfCustom.base_of(id))
		else:
			var std := PilotMech.PART_MAX
			var lim := {}
			for k: String in std:
				lim[k] = [float(std[k]) * ARMOUR_K[0], float(std[k]) * ARMOUR_K[1]]
			_armour[id] = _checked(src, "armour", std, lim)
			(_armour[id] as Dictionary).make_read_only()
	return _armour[id]


## A machine's "move": every MOVE key with its multiplier (1.0 left out).
static func move_of(id: String) -> Dictionary:
	if not _move.has(id):
		var src := _own(id, "move")
		if src.is_empty() and TsfCustom.has(id):
			_move[id] = move_of(TsfCustom.base_of(id))
		else:
			var lim := {}
			for k: String in MOVE:
				lim[k] = MOVE_K
			_move[id] = _checked(src, "move", MOVE, lim)
			(_move[id] as Dictionary).make_read_only()
	return _move[id]


## Read again on the next ask (a custom machine registered again: TsfCustom.register).
static func forget(id: String) -> void:
	_flight.erase(id)
	_armour.erase(id)
	_move.erase(id)
	_files.erase(id)


## The block `key` the machine itself carries: [where (for the log), the block]; [] with none (a custom machine's tsf.json
## first, then its data file).
static func _own(id: String, key: String) -> Array:
	if TsfCustom.has(id) and (TsfCustom.entry(id).get(key, null) is Dictionary):
		return ["%s (tsf.json)" % id, TsfCustom.entry(id)[key]]
	var d = _file(id)
	if not d is Dictionary:
		return []
	var b = (d as Dictionary).get(key, null)
	if b == null:
		return []
	if not b is Dictionary:
		_note(_path(id), "\"%s\" must be an object: left out" % key, key)
		return []
	return [_path(id), b]


## `std` with the block's keys laid on, each checked against `lim` (key -> [min, max]): a key the game doesn't know (but a
## "_note"), or a value that isn't a number, left out; one out of range to the nearest; a log line each.
static func _checked(src: Array, block: String, std: Dictionary, lim: Dictionary) -> Dictionary:
	var out: Dictionary = std.duplicate()
	if src.is_empty():
		return out
	var at: String = src[0]
	var d: Dictionary = src[1]
	for k in d:
		if not std.has(k) and not String(k).begins_with("_"):
			_note(at, "%s \"%s\" isn't one the game knows: left out" % [block, str(k).substr(0, 40)], str(k))
	for k: String in std:
		if not d.has(k):
			continue
		var v = d[k]
		if not (v is float or v is int) or not is_finite(float(v)):
			_note(at, "%s \"%s\" must be a number: left out" % [block, k], k)
			continue
		var n := clampf(float(v), float(lim[k][0]), float(lim[k][1]))
		if n != float(v):
			_note(at, "%s \"%s\" %s -> %s (%s to %s)" % [block, k, v, n, lim[k][0], lim[k][1]], k)
		out[k] = n
	return out


static func _path(id: String) -> String:
	return XinbaContent.file(ROOT.path_join(id.validate_filename() + ".json"))


## The machine's data file as the game reads it (a mod's whole file, its patches laid on), or null: read once.
static func _file(id: String):
	if _files.has(id):
		return _files[id]
	var p := _path(id)
	var d = null
	if FileAccess.file_exists(p):
		d = Mods.read_json(p) if Mods != null else JSON.parse_string(FileAccess.get_file_as_string(p))
		if not d is Dictionary:
			print("TSF STATS: skipped %s: not a JSON object" % p)
			if Mods != null:
				Mods.problem_in(p, "not a JSON object: skipped")
			d = null
	_files[id] = d
	return d


## at: the data file's path, or "<id> (tsf.json)" for a custom machine's own (_own).
static func _note(at: String, s: String, key := "") -> void:
	print("TSF STATS: %s: %s" % [at, s])
	if Mods != null:
		Mods.problem_in(at if at.begins_with("res://") else String(TsfCustom.entry(at.trim_suffix(" (tsf.json)")).get("glb", "")).get_base_dir().path_join("tsf.json"), s, key)


## What a livery's loadout adds to the drag, as a share (0.05 = 5 % more): the gun each hand carries (A GUN EACH HAND, list item
## 40: Livery.gun_of; in the hand or on the hip, each counted; a two-handed gun in both hands is one gun), its shield (if it carries
## one), each pylon's load.
static func load_drag(liv: Dictionary) -> float:
	var l := Livery.normalize(liv)
	var guns: Array = []
	for i in 2:
		if Livery.hand_of(l, i) in ["gun", "holstered"]:
			guns.append(Livery.gun_of(l, i))
	if guns.size() == 2 and guns[0] == guns[1] and WeaponMeshes.two_handed(String(guns[0])):
		guns.resize(1)
	var k := 0.0
	for g: String in guns:
		k += float(Equipment.gun(g).get("drag", 0.0))
	if bool(liv.get("shield", false)):
		k += float(Equipment.shield(String(liv.get("shield_kind", "t92"))).get("drag", 0.0))
	var rk := String(l.get("rack", ""))  # (a pauldron rack: its own "drag", counted like a gun's)
	if rk != "" and Equipment.has("racks", rk):
		k += float(Equipment.rack(rk).get("drag", 0.0))
	for i in 2:
		var pg := Livery.pylon_gun(l, i)  # (a mod's gun in the 87-P's place: its own "drag", list item 6)
		k += float(Equipment.gun(pg).get("drag", 0.0)) if pg != "" else float(PYLON_DRAG.get(Livery.pylon_side(String(liv.get("pintle", Livery.PINTLE_DEFAULT)), i), 0.0))
	return k


## The machine's drag for PilotMech.aero: x = nose first, y = a free sideways slide, both x NOE_DRAG, shape and loadout.
static func profile(id: String, liv: Dictionary) -> Vector2:
	var f := flight_of(id)
	var k := 1.0 + load_drag(liv)
	return Vector2(float(f["drag_fwd"]), float(f["drag_side"])) * k


## The line for the log at the launch: what it flies with (the tops with the trial on, its "move" "noe_speed" in).
static func describe(id: String, liv: Dictionary) -> String:
	var pr := profile(id, liv)
	var ns := float(move_of(id)["noe_speed"])
	if MechModel.is_a10(id):
		return "AIR DRAG %s: x%.3f nose first, x%.3f sliding: a TSA, NOE top %d km/h, no boost" % [id, pr.x, pr.y, roundi(ns * PilotMech.TSA_NOE / sqrt(pr.x) * 3.6)]
	return "AIR DRAG %s: x%.3f nose first, x%.3f sliding (shape %s, loadout +%d%%): cruise top %d km/h, boost %d" % [
		id, pr.x, pr.y, JSON.stringify(flight_of(id)), roundi(load_drag(liv) * 100.0),
		roundi(ns * sqrt(PilotMech.NOE_THRUST / (PilotMech.NOE_DRAG * pr.x)) * 3.6), roundi(ns * sqrt((PilotMech.NOE_THRUST + PilotMech.NOE_BOOST) / (PilotMech.NOE_DRAG * pr.x)) * 3.6)]


## True when the machine's armour and move are the standard's.
static func standard(id: String) -> bool:
	return armour_of(id) == PilotMech.PART_MAX and move_of(id) == MOVE


## The line for the log at the launch: what differs from the standard ("" when nothing does).
static func describe_stats(id: String) -> String:
	var out: Array = []
	var a := armour_of(id)
	for k: String in a:
		if float(a[k]) != float(PilotMech.PART_MAX[k]):
			out.append("%s %s (standard %s)" % [k, String.num(float(a[k]), 2), String.num(float(PilotMech.PART_MAX[k]), 2)])
	var m := move_of(id)
	var mv: Array = []
	for k: String in m:
		if float(m[k]) != 1.0:
			mv.append("%s x%s" % [k, String.num(float(m[k]), 3)])
	if out.is_empty() and mv.is_empty():
		return ""
	return "TSF STATS %s: %s" % [id, "; ".join(([("armour " + ", ".join(out))] if not out.is_empty() else []) + ([("move " + ", ".join(mv))] if not mv.is_empty() else []))]


## The hangar's STATS (LoadoutEditor): rows [name, text, differs, figures], each figure a percentage of the standard's;
## figures: [["TORSO 200%", true], ...] (each its own, for its colour), text them all in one line.
static func panel_rows(id: String) -> Array:
	var a := armour_of(id)
	var m := move_of(id)
	var std := PilotMech.PART_MAX
	# (a TSA flies on its own figures (PilotMech.TSA_*), no hard dash: against the standard machine's, as in StatChart)
	var tsa := MechModel.is_a10(id)
	var k_run := PilotMech.TSA_RUN / PilotMech.RUN_SPEED if tsa else 1.0
	var k_jump := PilotMech.TSA_SPEED / PilotMech.HOVER_SPEED if tsa else 1.0
	var k_noe := PilotMech.TSA_NOE / PilotMech.FF_NOE_TOP if tsa else 1.0
	var limbs := 0.0
	var limbs0 := 0.0
	for k: String in ["l_arm", "r_arm", "l_leg", "r_leg"]:
		limbs += float(a[k])
		limbs0 += float(std[k])
	var rows: Array = []
	for r: Array in [
			["ARMOUR", [["TORSO", float(a["torso"]) / float(std["torso"])], ["LIMBS", limbs / limbs0]]],
			["SPEED", [["RUN", float(m["run_speed"]) * k_run], ["JUMP", float(m["hover_speed"]) * k_jump], ["NOE", float(m["noe_speed"]) * k_noe]]],
			["HANDLING", [["TURN", (float(m["turn"]) + float(m["noe_turn"])) * 0.5], ["DASH", 0.0 if tsa else float(m["dash"])], ["BURN", float(m["burn"])]]]]:
		var bits: Array = []
		var figs: Array = []
		var differs := false
		for f: Array in r[1]:
			var pc := roundi(float(f[1]) * 100.0)
			differs = differs or pc != 100
			bits.append("%s %d%%" % [f[0], pc])
			figs.append([bits[-1], pc != 100])
		rows.append([r[0], "   ".join(bits), differs, figs])
	return rows


## THE GAMEPLAY KEY's share for custom machines (Mods.mp_key): a registered machine's own "armour" / "move" in its tsf.json
## (tsf/ files aren't in the key: each machine draws its own), so a game with one joins only a game with the same. "" with none.
static func wire() -> String:
	var lines := PackedStringArray()
	for id: String in _wired():
		lines.append("%s:%s:%s" % [id, JSON.stringify(armour_of(id)), JSON.stringify(move_of(id))])
	if lines.is_empty():
		return ""
	lines.sort()
	return "\n".join(lines).md5_text().substr(0, 10)


## wire()'s machines by name, for the join refusal (Mods.mp_names): "TSF STATS: MY TSF, ..."; "" with none.
static func wired_names() -> String:
	var ids := _wired()
	return "" if ids.is_empty() else "TSF STATS: " + ", ".join(ids.map(func(id): return TsfCustom.name_of(id)))


## The registered custom machines whose tsf.json carries its own "armour" or "move".
static func _wired() -> Array:
	return TsfCustom.ids().filter(func(id): return TsfCustom.entry(id).get("armour", null) is Dictionary \
		or TsfCustom.entry(id).get("move", null) is Dictionary)
