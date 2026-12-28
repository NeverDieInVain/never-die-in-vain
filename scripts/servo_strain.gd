class_name ServoStrain
extends RefCounted
## SERVO STRAIN (list item 45). The Developer 2026-12-20: no fuel, no cooldown: "you can spam but maxing your strain meter might
## damage joints slightly causing wear and tear to build up if you are reckless". Then 2026-12-21: "any move that is not a basic
## LMB / RMB type attack builds strain, the more dramatic the move the more the strain, strain drains slowly and causes slight
## joint damage when maxxed and locks out special moves until it drains from max".
##
## THE SPECIAL MOVES, each its own strain (data/servo_strain.json "moves", the game's numbers in MOVES below):
##   lunge          a double tap + the sword's button: the boosted cut that way, the W W thrust, the hard dash's cut (SwordCqb._lunge)
##   noe_pivot_cut  NOE's Q+D / A+E with the sword's button: the half turn's cut, flying on backwards (PilotMech._noe_ride_start)
##   slash_360      Q+E with the button on the feet or in a slide: the 360 slash (SwordCqb.ground_spin)
##   vault_ground   Q+D / A+E with the button walking, running or sliding: the blender, vault and cut down (PilotMech.start_pivot)
##   vault          the same started off the feet (jump mode, a jump, a fall)
##   flurry         Q Q / E E + the button: thrown aside on a low arc, the blades turning (PilotMech.start_flurry)
##   spin           Q+E with the button off the feet, not in NOE: the slash in the air (SwordCqb.ground_spin), or the pirouette
##   noe_spin       Q+E with the button in NOE: the pirouette's quick turns of cuts at full speed (PilotMech.start_spin)
##   plunge         Alt + C down from jump mode with a cut: the stab into the ground (PilotMech.plunge_start)
##   drill          --old-spin only: the drill / buzzsaw after the twin-blade spin (SwordCqb)
## Scaled to what each does (the Developer 2026-12-24, "scale the strain mechanic", on a player's ranking: NOE's Q+E the strongest,
## then the jump's Q+D / A+E, the running one, the 360 slash on the feet the least). What the machine's doing as the move starts decides.
## Free, as ever: the LMB / RMB cuts and chains (quick, heavy, dragged, the dual chain's fifth), the parry, the block and its
## counter, the NOE braced blade, the knife, the fist and the grab; and the plain moves the chords make without the button (the
## pivot, the spin, the hop spin, the Q Q hop: the units' and the legs' work, paid in propellant).
##
## Two swords balance the machine: two_swords_k of it; in NOE noe_k (the Developer 2026-12-27, on a player's suggestion).
##
## A move adds its strain as it starts. The drain waits REST s after it (and while the hull's still turning), then takes DRAIN
## %/s. The move that reaches the top still goes, and chips the joints it used CHIP HP each, once (PilotMech._hit_part, as any
## hit: other players see a broken limb as they would; never below FLOOR of the part's full HP; the wear lasts the sortie, a new
## machine every sortie). From then ACTUATOR OVERLOAD - SAFETY LOCKOUT (the Developer's wording, 2026-12-21): every special move
## is refused, the chord making its plain move instead, till the bar has drained to unlock_at (75 %: the Developer 2026-12-21,
## "unlock when bar is at 75%"; ~4 s). The lock is SwordCqb.blend_btn() saying no (the chords' "with the sword's
## button"), PilotMech.start_flurry / plunge_ok and SwordCqb._lunge.
## The local pilot's own: nothing on the wire. The AI wing's melee (MeleeAi) makes none of these moves.
## Tests: --servolog (a SERVO line a move, a refusal, the drain); --servo-off (no strain, no lock: move tests that chain specials);
## --servo-test (the chords' gate logged as the lock comes on and off).

const TOP := 100.0
const PATH := "res://data/servo_strain.json"
const WHAT := "ACTUATOR OVERLOAD"
## The game's own numbers (the file the game ships holds these): a move's strain (% of the bar) and the joints it wears.
const MOVES := {
	"lunge": {"strain": 15.0, "joints": "arms"},
	"noe_pivot_cut": {"strain": 20.0, "joints": "arms"},
	"slash_360": {"strain": 10.0, "joints": "arms"},
	"vault_ground": {"strain": 20.0, "joints": "both"},
	"vault": {"strain": 30.0, "joints": "both"},
	"flurry": {"strain": 30.0, "joints": "arms"},
	"spin": {"strain": 30.0, "joints": "arms"},
	"plunge": {"strain": 35.0, "joints": "both"},
	"noe_spin": {"strain": 40.0, "joints": "arms"},
	"drill": {"strain": 40.0, "joints": "arms"},
}
const SPLIT := {"noe_spin": "spin", "vault_ground": "vault"}  # a move split off another (0.7.12): a mod that names only the old one sets both
const NUMS := {  # key: [the game's, min, max]
	"rest_s": [1.5, 0.0, 10.0],  # s after a move before it drains
	"drain_per_s": [10.0, 1.0, 100.0],  # %/s: full to empty in 10 s
	"unlock_at": [75.0, 0.0, 99.0],  # % the bar drains to before the special moves come back
	"two_swords_k": [0.8, 0.0, 5.0],  # a special move's strain with a sword in each hand (they balance: the Developer 2026-12-27)
	"noe_k": [1.3, 0.0, 5.0],  # ... made in NOE (more speed, more strain: the same)
	"chip_hp": [4.0, 0.0, 50.0],  # HP off each joint the topping move used (PART_MAX 100)
	"chip_floor": [0.2, 0.0, 1.0],  # of the joint's full HP (PilotMech.part_max): the wear alone never takes it lower
}
const JOINTS := ["arms", "legs", "both", "none"]
static var LOG := "--servolog" in OS.get_cmdline_user_args()
static var OFF := "--servo-off" in OS.get_cmdline_user_args()
static var TEST := "--servo-test" in OS.get_cmdline_user_args()
static var _cfg := {}  # the numbers, checked: NUMS' keys and "moves"
static var _loaded := false

var strain := 0.0  # 0 .. TOP
var overload := false  # topped: the special moves locked till it's drained to unlock_at
var legs := false  # the topping move's joints were the legs alone (the cockpit's LEGS lamp, else L ARM / R ARM)
var chips := 0  # (tests)
var wear := 0.0  # HP the joints have lost to it this sortie (tests, logs)
var refused := 0  # (tests) special moves refused while locked
var _rest := 0.0
var _log_t := 0.0


## Special moves refused now.
func locked() -> bool:
	return overload and not OFF


## A special move refused while locked (the caller's own gate): counted and logged.
func refuse(what: String) -> void:
	refused += 1
	if LOG:
		LogBatch.out("SERVO refused %s: locked at %.0f%%" % [what, strain])


## A special move begun (`move`: a MOVES key), running `length` s: its strain, and the chip if it tops the bar.
func special(p: PilotMech, move: String, length := 0.0) -> void:
	if OFF or p == null:
		return
	var m: Dictionary = num_move(move)
	var amount := float(m["strain"])
	if p.noe or move.begins_with("noe_"):
		amount *= num("noe_k")
	if Game.sword != null and Game.sword.player == p and Game.sword.model.sword2_held:
		amount *= num("two_swords_k")
	if amount <= 0.0:
		return
	var was := overload
	strain = minf(strain + amount, TOP)
	_rest = maxf(_rest, maxf(length, 0.0) + num("rest_s"))
	_log_t = 0.0
	var lost := 0.0
	var joints := _joints(String(m["joints"]))
	if strain >= TOP and not was:
		overload = true
		legs = String(m["joints"]) == "legs"
		if p.alive and not p.invuln and p.phase == "mech":
			for j: String in joints:
				var keep := p.part_max(j) * num("chip_floor")
				var d := minf(num("chip_hp"), float(p.parts[j]) - keep)
				if d > 0.0:
					p._hit_part(j, d, WHAT)
					lost += d
			if lost > 0.0:
				chips += 1
				wear += lost
	if overload and not was and TEST:
		_test_gate(p, "locked")
	if LOG:
		var hp := PackedStringArray()
		for j: String in joints:
			hp.append("%s %.0f" % [j, float(p.parts[j])])
		LogBatch.out("SERVO %s +%.0f -> %.0f%%%s%s  [%s]" % [move, amount, strain, " OVERLOAD, special moves locked" if overload and not was else "",
			(" chip -%.1f a joint" % (lost / maxi(joints.size(), 1))) if lost > 0.0 else "", ", ".join(hp)])


## Each tick (PilotMech.step): the rest, then the drain; the lock lifts at unlock_at.
func step(p: PilotMech, dt: float) -> void:
	if strain <= 0.0:
		overload = false
		return
	if p.pivot_t >= 0.0:
		_rest = maxf(_rest, num("rest_s"))  # (still turning)
	if _rest > 0.0:
		_rest -= dt
		return
	strain = maxf(strain - num("drain_per_s") * dt, 0.0)
	if overload and strain <= num("unlock_at"):
		overload = false
		if LOG:
			LogBatch.out("SERVO unlocked at %.0f%%" % strain)
		if TEST:
			_test_gate(p, "unlocked")
	if LOG:
		_log_t -= dt
		if _log_t <= 0.0 or strain <= 0.0:
			_log_t = 1.0
			LogBatch.out("SERVO drain %.0f%%%s" % [strain, " OVERLOAD" if overload else ""])


## --servo-test: the chords' gate (SwordCqb.blend_btn with the sword's button held for it) as the lock comes on and goes off.
func _test_gate(p: PilotMech, when: String) -> void:
	var s = Game.sword
	if s == null or s.player != p:
		return
	var had = p.auto.get("swordbtn", null)
	p.auto["swordbtn"] = true
	LogBatch.out("SERVO TEST %s: the chord with the sword's button %s, plunge %s" % [when, "CUTS" if s.blend_btn() else "is the plain move",
		"refused" if not p.plunge_ok() else "open (in a down dash)"])
	if had == null:
		p.auto.erase("swordbtn")
	else:
		p.auto["swordbtn"] = had


## The parts a move wears: "arms" the arms that swing the blades (both with two swords or a two-handed grip, else the sword hand's),
## "legs" both legs, "both" those arms and the legs.
func _joints(which: String) -> Array:
	var out: Array = []
	if which == "arms" or which == "both":
		var s = Game.sword
		if s != null and s.model != null and s.model.sword_one_hand and not s.model.sword2_held:
			out.append("r_arm" if int(s.model.sword_hand) == 1 else "l_arm")
		else:
			out.append_array(["l_arm", "r_arm"])
	if which == "legs" or which == "both":
		out.append_array(["l_leg", "r_leg"])
	return out


# --- the file (data/servo_strain.json, through Mods.read_json: a mod's whole file and its patch files both work) ---

static func num(key: String) -> float:
	_load()
	return float(_cfg.get(key, NUMS[key][0]))


## A move's {strain, joints}: the file's over the game's; an unknown move none.
static func num_move(move: String) -> Dictionary:
	_load()
	var moves: Dictionary = _cfg.get("moves", {})
	if moves.has(move):
		return moves[move]
	return MOVES.get(move, {"strain": 0.0, "joints": "none"})


static func _load() -> void:
	if _loaded:
		return
	_loaded = true
	var d = Mods.read_json(PATH) if Mods != null else JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if not d is Dictionary:
		print("SERVO STRAIN: %s isn't a JSON object: the game's own numbers" % PATH.trim_prefix("res://"))
		if Mods != null:
			Mods.problem_in(PATH, "not a JSON object: the game's own numbers are used")
		return
	_split_moves(d)
	var moves := {}
	for k in MOVES:
		moves[k] = (MOVES[k] as Dictionary).duplicate()
	for k in d:
		var key := String(k)
		if key == "about":
			continue
		if NUMS.has(key):
			var v = d[k]
			if not (v is float or v is int) or not is_finite(float(v)):
				_note(key, "must be a number: left out")
				continue
			var n := clampf(float(v), float(NUMS[key][1]), float(NUMS[key][2]))
			if n != float(v):
				_note(key, "%s -> %s (%s to %s)" % [v, n, NUMS[key][1], NUMS[key][2]])
			_cfg[key] = n
		elif key == "moves" and d[k] is Dictionary:
			for mk in d[k]:
				var mv := String(mk).substr(0, 40)
				var src = d[k][mk]
				if not MOVES.has(mv):
					_note("moves." + mv, "isn't a move the game knows: left out")
					continue
				if not src is Dictionary:
					_note("moves." + mv, "must be an object: left out")
					continue
				for f in src:
					var fv = src[f]
					if String(f) == "strain" and (fv is float or fv is int) and is_finite(float(fv)):
						moves[mv]["strain"] = clampf(float(fv), 0.0, TOP)
					elif String(f) == "joints" and fv is String and fv in JOINTS:
						moves[mv]["joints"] = fv
					elif not String(f).begins_with("_"):
						_note("moves.%s.%s" % [mv, f], "isn't a number 0 to 100 (strain) or one of %s (joints): left out" % ", ".join(JOINTS))
		else:
			_note(key, "isn't one the game knows: left out")
	_cfg["moves"] = moves
	for mv in moves:
		if moves[mv] != MOVES[mv]:
			print("SERVO STRAIN: moves.%s %s (the game's %s)" % [mv, moves[mv], MOVES[mv]])


## SPLIT: a whole file without the new move, or a patch that names only the old one (patches in their order), gives the new one its numbers.
static func _split_moves(d: Dictionary) -> void:
	if not d.get("moves") is Dictionary:
		return
	var dm: Dictionary = d["moves"]
	for k: String in SPLIT:
		var old: String = SPLIT[k]
		if not dm.has(k) and dm.get(old) is Dictionary:
			dm[k] = (dm[old] as Dictionary).duplicate()
			continue
		for p: Dictionary in (Mods.patches.get(PATH, []) if Mods != null else []):
			var pm = p["data"].get("moves") if p["data"] is Dictionary else null
			if pm is Dictionary and dm.get(k) is Dictionary:
				for from: String in [old, k]:
					if pm.get(from) is Dictionary:
						(dm[k] as Dictionary).merge(pm[from], true)


static func _note(path: String, s: String) -> void:
	print("SERVO STRAIN: %s %s" % [path, s])
	if Mods != null:
		Mods.problem_in(PATH, "%s %s" % [path, s], path)
