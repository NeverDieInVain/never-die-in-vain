class_name Training
extends Node
## THE SIMULATOR (Captain Kurenai's), on the TRAINING board: optional refreshers, any time, alone or with the other
## humans of a multiplayer lobby (each pod runs its own programme: its own steps, targets and captain on the radio;
## no AI wing). Four programmes, one per mission (PROGRAMMES, by mission id):
##   training        TSF BASIC FLIGHT (data/missions/training.json; was Tutorial 1): look, walk, jump, hover, boost,
##                   NOE flight, terrain-follow, the laser ceiling, then live fire with the two hand Type 87s (in the
##                   hands from the start, SAFE and locked till the range: the Developer 2026-12-11; the roll step and its
##                   shoulder cannons went the same day) on crude painted plywood cut-outs (scripts/wood_targets.gd)
##   training_moves  ADVANCED MANOEUVRES (the Developer 2026-11-05: "q+D a+e turns along with practice ... jet past it,
##                   turn, and shoot the back of it within a timelimit. Then any other moves, like Alt movement"): the
##                   pivot, the spin, the hard dash four ways and up / down, the units cut and relit, NOE kicks, the
##                   pivot in NOE, then THE BACK SHOT: an armour-faced board, flown past, turned on and shot in the back
##                   against the clock
##   training_cqb    CLOSE COMBAT (the Developer 2026-11-05: "purely on explaining close combat ... load outs, shield
##                   use"): the named loadouts, the holster, the Type-79 drawn two-handed, cuts, the parry, clingers, the
##                   NOE brace, then a new fit (STORM VANGUARD: the Type-92) and the block, all on static dummies:
##                   the parry and the shield are practised as motions, nothing swings back
##   training_survival  COMBAT SURVIVAL (2026-11-05): the Type 87's 36 mm, G to the 120 mm on a steel-faced board, chaff under the laser ceiling, a run on the deck under it, the radio wheel, flying home on a
##                   crippled leg, and ejecting.
## NO BETA in any of them (the Developer 2026-11-05: "dont use actual beta i want them to be kept new/surprising, just do
## static training dummies"): every target is a plain painted range board (WoodTargets "dummy*") that stands still.
## Each step: the captain explains (talk), waits for it to be done (do: reminders every REMIND_EVERY s), praises,
## next. It can be done while she's still explaining: she's cut off and it's straight on to the next (the Developer
## 2026-12-11: "let us complete them whilst kurenai's talking and just skip ahead"). Losing the machine resets the step. Driven from main.gd while is_sim(Game.mission_id).

const SIM_CEIL := 80.0  # simulated laser ceiling, metres above the ground
const RESPAWN_AFTER := 2.2  # (3.5 till 2026-12-11)
const PRAISE_T := 0.8  # s "DONE" shows before the next step's objective comes up (her "good" runs on over it)
const CHARGE_TIME := 2.5
const BACK_TIME := 25.0  # s THE BACK SHOT allows from the board standing up
const BACK_RUNS := 3
const BACK_AHEAD := 850.0  # m: where the board stands, ahead along the flight
const LINE_SIDE := 14.0  # m right of the flight path: CLOSE COMBAT's NOE file of Soldier-class (the braced blade's side)

## A stand-in for the pilot handed to the (empty) swarm: being dead, nothing ever hunts it.
class Decoy:
	var pos := Vector3.ZERO
	var sim_pos: Vector3:
		get: return pos
	var vel := Vector3.ZERO
	var agl := 0.0
	var alive := false
	var slot := 0


## Mission id -> its programme: the steps in order, the debrief's line, the fit (data/loadouts.json; "unarmed": no hand
## guns, the pylons' only; "hold_guns": every gun SAFE and locked till the step "guns"), whether the swarm's BETA play a part, the closing lines.
## Taught in this order: training, training_moves, training_survival, training_cqb (the missions' "order"; CLOSE COMBAT
## last, the Developer 2026-12-11): so "that's the whole programme" (ku_sv_done) closes CLOSE COMBAT, and ADVANCED
## MANOEUVRES' "close combat next" (ku_mv_done2) isn't said.
const PROGRAMMES := {
	"training": {"order": ["look", "walk", "jump", "hover", "boost", "noe", "assist", "ceiling", "guns", "done"],
		"sub": "TSF BASIC FLIGHT   演習終了", "fit": "gun_sweeper", "unarmed": false, "hold_guns": true, "beta": false, "done": ["ku_done", "ku_done2"]},
	"training_moves": {"order": ["mv_intro", "mv_pivot", "mv_spin", "mv_dash", "mv_vdash", "mv_cut", "mv_kick", "mv_npivot", "mv_back", "done"],
		"sub": "ADVANCED MANOEUVRES   演習終了", "fit": "gun_sweeper", "unarmed": false, "beta": false, "done": ["ku_mv_done"]},
	"training_cqb": {"order": ["cq_loadouts", "cq_holster", "cq_draw", "cq_cut", "cq_parry", "cq_cling", "cq_noe", "cq_sheathe", "cq_shield", "done"],
		"sub": "CLOSE COMBAT   演習終了", "fit": "cqb_sword", "unarmed": false, "beta": false, "done": ["ku_cq_done", "ku_cq_done2", "ku_sv_done"]},
	"training_survival": {"order": ["sv_rifle", "sv_120", "sv_chaff", "sv_lasers", "sv_wheel", "sv_leg", "sv_eject", "done"],
		"sub": "COMBAT SURVIVAL   演習終了", "fit": "gun_sweeper", "unarmed": false, "beta": false, "done": ["ku_sv_done2"]},
}
## The CQB programme's first fit: the hand guns, an 87-P on the left pylon, the Type-79 on the right, no shield (its
## STORM VANGUARD comes at cq_shield). Livery.apply_loadout's terms.
const CQB_SWORD := {"pylons": "t87sword", "shield": false, "hand_sword": "none"}

## Step id -> the captain's lines, then [objective, key] per phase. "talk": nothing to do (the lines, then on).
const STEPS := {
	"look": {"lines": ["ku_intro", "ku_look"], "obj": [["LOOK AROUND", "MOUSE  turn the mech"]]},
	"walk": {"lines": ["ku_walk"], "obj": [["WALK", "W / S  forward - back     A / D  strafe     Q / E  hop aside"]]},
	"jump": {"lines": ["ku_jump"], "obj": [["JUMP ON THE LEGS", "tap SPACE"], ["JUMP MODE - LIGHT THE JUMP UNITS", "tap SPACE, then SPACE again mid-jump"], ["LAND", "hold C  down onto the legs     SPACE  climb"]]},
	"hover": {"lines": ["ku_hover"], "obj": [["TERRAIN ASSIST - DRIVE FORWARD", "X  terrain assist     WASD  fly     SPACE / C  climb - dive"]]},
	"boost": {"lines": ["ku_boost"], "obj": [["BOOST - WATCH THE HEAT GAUGE", "hold SHIFT"]]},
	"noe": {"lines": ["ku_noe", "ku_noe2"], "obj": [["SWITCH TO NOE FLIGHT", "CTRL"], ["FLY TO THE WAYPOINT", "MOUSE steer   W / SHIFT thrust   WHEEL throttle"]]},
	"assist": {"lines": ["ku_assist"], "obj": [["TERRAIN-FOLLOW OFF - FLY BY HAND", "X  assist off     SPACE / C  height"], ["TERRAIN-FOLLOW BACK ON", "X  assist on"]]},
	"ceiling": {"lines": ["ku_ceiling", "ku_ceiling2"], "obj": [["CLIMB ABOVE THE SIM CEILING (80 m)", "SPACE  climb"], ["DESCEND BELOW 50 m", "C  descend"]]},
	"guns": {"lines": ["ku_guns"], "obj": [["JUMP MODE - COME TO A STOP", "CTRL  stance     S  brake"], ["KILL THE TARGETS", "LEFT / RIGHT CLICK  fire that hand's gun"]]},
	"done": {"lines": [], "obj": [["SIMULATION COMPLETE", ""]]},
	# ADVANCED MANOEUVRES
	"mv_intro": {"lines": ["ku_mv_intro", "ku_mv_intro2"], "talk": true, "obj": [["ADVANCED MANOEUVRES", ""]]},
	"mv_pivot": {"lines": ["ku_mv_pivot", "ku_mv_pivot2"], "obj": [["THE PIVOT - 180 ON THE UNITS, THREE TIMES", "Q + D  or  A + E   pressed together"]]},
	"mv_spin": {"lines": ["ku_mv_spin"], "obj": [["THE SPIN - A FULL 360", "Q + E   pressed at the same instant"]]},
	"mv_dash": {"lines": ["ku_mv_dash", "ku_mv_dash2"], "obj": [["HARD DASH - ALL FOUR WAYS", "LEFT ALT + W / A / S / D"]]},
	"mv_vdash": {"lines": ["ku_mv_vdash"], "obj": [["HARD DASH UP", "LEFT ALT + SPACE"], ["HARD DASH DOWN", "LEFT ALT + C"]]},
	"mv_cut": {"lines": ["ku_mv_cut"], "obj": [["JUMP MODE - CLIMB ABOVE 60 m", "SPACE SPACE  jump mode     SPACE  climb"], ["CUT THE UNITS - FREEFALL", "C C  quickly"], ["RELIGHT THEM - RETRO-BURN", "C  again"]]},
	"mv_kick": {"lines": ["ku_mv_kick"], "obj": [["NOE FLIGHT", "CTRL"], ["HIGH-G KICKS - THREE OF THEM", "DOUBLE-TAP S  retro kick"]]},
	"mv_npivot": {"lines": ["ku_mv_npivot"], "obj": [["NOE FLIGHT", "CTRL"], ["PIVOT ROUND - FLY ON BACKWARDS", "Q + D  or  A + E"], ["PIVOT AGAIN - FACE THE WAY YOU'RE FLYING", "Q + D  or  A + E   once more"]]},
	"mv_back": {"lines": ["ku_mv_back", "ku_mv_back2"], "obj": [["NOE FLIGHT", "CTRL"], ["THE BACK SHOT - PAST IT, ROUND, SHOOT ITS BACK", "fly past     Q + D / A + E  pivot     LEFT / RIGHT CLICK  fire"]]},
	# CLOSE COMBAT
	# COMBAT SURVIVAL
	"sv_rifle": {"lines": ["ku_sv_intro", "ku_sv_rifle"], "obj": [["SHOOT THE DUMMIES DOWN", "LEFT / RIGHT CLICK  fire that hand's Type 87 (36 mm)"]]},
	"sv_120": {"lines": ["ku_sv_120"], "obj": [["SWITCH TO THE 120 MM BARREL", "G  (six rounds, no spares)"], ["KILL THE STEEL-FACED DUMMY", "its face stops everything: get round to its side or back"]]},
	"sv_chaff": {"lines": ["ku_sv_chaff", "ku_sv_chaff2"], "obj": [["CLIMB THROUGH THE CEILING", "tap SPACE, SPACE again in the air, then hold SPACE: above 80 m"], ["FIRE CHAFF", "Y"], ["BACK BELOW THE CEILING", "drop: under 80 m"]]},
	"sv_lasers": {"lines": ["ku_sv_lasers"], "obj": [["KILL THE THREE DUMMIES ON THE DECK", "CTRL  NOE, stay under the ceiling     LEFT / RIGHT CLICK  fire"]]},
	"sv_wheel": {"lines": ["ku_sv_wheel", "ku_sv_wheel2"], "obj": [["OPEN THE RADIO WHEEL", "6  who, then what     F  formation lock on your lead"]]},
	"sv_leg": {"lines": ["ku_sv_leg", "ku_sv_leg2"], "obj": [["LEG CRIPPLED: FLY HOME TO THE MARKER", "CTRL  NOE     the leg's tank leaks: don't stop"]]},
	"sv_eject": {"lines": ["ku_sv_eject"], "obj": [["EJECT", "J  (only once the machine is crippled, or the self-destruct is running)"]]},
	"cq_loadouts": {"lines": ["ku_cq_intro", "ku_cq_loadouts", "ku_cq_loadouts2", "ku_cq_loadouts3"], "talk": true, "obj": [["LOADOUTS", "fitted in the hangar: GUN SWEEPER, HEAVY SWEEPER, STORM VANGUARD"]]},
	"cq_holster": {"lines": ["ku_cq_holster"], "obj": [["HOLSTER BOTH RIFLES", "hold H + LEFT and RIGHT CLICK"]]},
	"cq_draw": {"lines": ["ku_cq_draw"], "obj": [["DRAW THE TYPE-79", "5  off its pylon, two hands"]]},
	"cq_cut": {"lines": ["ku_cq_cut", "ku_cq_cut2"], "obj": [["CUT THE DUMMIES DOWN", "hold LEFT CLICK a beat, drag the way, let go: cut     a quick tap only returns to guard"]]},
	"cq_parry": {"lines": ["ku_cq_parry"], "obj": [["PRACTISE THE PARRY - TWICE", "RIGHT CLICK  just as a blow comes in     hold: guard"], ["CUT THE DUMMY DOWN", "hold LEFT CLICK a beat, let go"]]},
	"cq_cling": {"lines": ["ku_cq_cling"], "obj": [["THE THROW-OFF SPIN - TWICE", "Q + E  together"]]},
	"cq_noe": {"lines": ["ku_cq_noe", "ku_cq_noe2"], "obj": [["NOE FLIGHT, SWORD IN HAND", "CTRL"], ["CUT THREE IN FLY-BYS", "the blade's out at your side: fly past close     hold LEFT / RIGHT CLICK  that arm out"]]},
	"cq_sheathe": {"lines": ["ku_cq_sheathe"], "obj": [["SWORD BACK ON ITS PYLON", "5"], ["RIFLES BACK IN HAND", "hold H + LEFT and RIGHT CLICK"]]},
	"cq_shield": {"lines": ["ku_cq_shield", "ku_cq_shield2"], "obj": [["RAISE THE SHIELD - THREE TIMES", "hold LEFT CLICK  the Type-92 up, front only     raised just as a blow lands: PERFECT BLOCK"], ["SHOOT THE DUMMY DOWN", "RIGHT CLICK  the Type 87     T  the 87-P"]]},
}
const PRAISE := ["ku_good_a", "ku_good_b", "ku_good_c"]
## Not done after REMIND_EVERY seconds: the captain says it again, in other words (each step and
## phase has its own few: ku_r_<step>[_<phase>]_<n>, taken in turn; ku_r_noe_back_<n> when it's
## NOE flight that's missing). Over the radio, so on the datalink too.
const REMIND_EVERY := 30.0
const REMIND_PHASED := ["jump", "noe", "assist", "ceiling", "guns"]
## Steps flown in NOE (out of it: "BACK TO NOE FLIGHT"), past their first phase for the ones that start with CTRL.
const NOE_STEPS := ["assist", "ceiling"]

## The fit the simulator's machine flies now (a Livery.apply_loadout dict; main.my_livery reads it): set by setup, changed
## by the CQB programme's cq_shield (restore_mech fits it).
static var fit := {}

var m  # main.gd
var p: PilotMech
var radio: Radio
var hud: Hud
var swarm: Swarm
var lasers: LaserNet

var prog := "training"
var order: Array = []
var step := -1
var phase := 0
var state := "talk"  # talk: the captain explains; do: waiting for the pilot; praise: a beat before the next
var _t := 0.0  # seconds in this state
var _lines: Array = []
var acc := 0.0  # progress in the current step
var _base := {}  # the pilot's counters as the step began (pivots, dashes...)
var _ways := {}  # hard dash ways done this step
var _last := Vector3.ZERO
var _last_yaw := 0.0
var _cp_pos := Vector3.ZERO  # checkpoint: where a lost machine comes back
var _cp_yaw := 0.0
var _cp_noe := false
var _dead_t := -1.0
var _wp := Vector3.ZERO
var decoy := Decoy.new()
var wood: WoodTargets  # the range's plywood targets
var _small: Array = []  # the basic range's targets
var _board: Dictionary = {}  # THE BACK SHOT's board
var _board_t := 0.0
var _runs := 0
var _units := ""  # the last units event this step (PilotMech.units_event: "cut", "retro")
var sim_ceiling := false
var _charge := 0.0
var _end_t := -1.0
var _praise_i := 0
var _boost_on := false  # autopilot: boost held in stretches (hysteresis on heat)
var _remind_t := 0.0  # seconds this step / phase has been waiting on the pilot
var _remind_i := {}  # reminder key -> how many said (they're taken in turn)
var _remind_phase := -1
var _goal := Vector3.INF  # (CLOSE COMBAT) the waypoint: where its BETA were put
var _asked := false  # (the dummy steps) this step's dummies stood up
var _dummies: Array = []  # this step's static dummies
var _was_block := false  # (cq_shield) the shield up last tick
## Tests: --range=<m> puts the rifle targets that far out (the cannon ones in proportion), for
## close-up screenshots of the cut-outs.
var _range_k := 1.0


static func is_sim(id: String) -> bool:
	return PROGRAMMES.has(id)


## A simulator mission is being flown on this PC now (main.gd: from its _ready to its _exit_tree). Not Game.mission_id alone: that
## stays on the last mission picked, and back at the base the hangar must show the pilot's own machine.
static var in_sim := false


## The machine a pilot whose pick is `st` flies now. No tutorial is flown in a TSA (GitHub issue 20: the A-10 can't pivot, spin or
## hard dash, so their steps could never be done): in the simulator an A-10, or a custom machine built on one, is the Gekishin.
## Any other pick, and any other mission: as it is. The saved pick is never touched. Asked for your own machine and for the other
## humans' (MechModel.style_for, RemotePilot), so every PC in co-op draws the same.
static func machine_for(st: String) -> String:
	return MechModel.AI_STYLE if in_sim and MechModel.is_a10(st) else st


## The fit for a simulator mission (main.my_livery: applied over the hangar's), {} for any other.
static func fit_for(id: String) -> Dictionary:
	if SimBout.is_mission(id):
		return SimBout.fit_for(id)  # (the new intro's 4 v 4: a round's fit)
	if not is_sim(id):
		return {}
	if fit.is_empty() or String(fit.get("_for", "")) != id:
		var f: String = PROGRAMMES[id]["fit"]
		fit = (CQB_SWORD if f == "cqb_sword" else Livery.loadout(f)).duplicate()
		fit["_for"] = id
	return fit


func setup(main_node) -> void:
	m = main_node
	p = m.player
	radio = m.radio
	hud = m.hud
	swarm = m.swarm
	lasers = m.lasers
	prog = Game.mission_id if is_sim(Game.mission_id) else "training"
	var pg: Dictionary = PROGRAMMES[prog]
	order = pg["order"]
	radio.SCRIPT.clear()  # no launch chatter in the simulator
	hud.sim = true
	hud.debrief_title = "SIMULATION COMPLETE"
	hud.debrief_sub = String(pg["sub"])
	m.weapons.use_pintles = false
	if bool(pg["unarmed"]) and m.sword != null:
		m.sword.set_unarmed(true)  # (no hand guns: the pylons' 87-Ps are the only guns, T deploys them)
	if not bool(pg["beta"]):
		_clear_swarm()
	p.units_event.connect(func(w: String): _units = w)
	wood = WoodTargets.new()
	wood.pilot = p
	m.world_root.add_child(wood)
	wood.killed.connect(_on_target_down)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--range="):
			_range_k = float(a.substr(8)) / 150.0
	# On the ground, standing, in jump stance.
	p.set_noe(false)
	p.hover = false
	p.vel = Vector3.ZERO
	p.cruise = 0.0
	p.pos.y = Terrain.height(p.pos.x, p.pos.z)
	p.grounded = true
	p.prev_pos = p.pos
	var first := 0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--step="):
			first = maxi(order.find(a.substr(7)), 0)  # tests: start at a step (e.g. guns)
	_begin(first)


## The basic and moves programmes have no BETA at all (their missions' empty "formations" mean the swarm builds no
## herd; without it Swarm.formations_for falls back to the demo herd, Laser-class and all): this is the guard should
## anything have been put there anyway.
func _clear_swarm() -> void:
	for b in swarm.blobs:
		(b["node"] as Node).queue_free()
	for c in swarm.creatures:
		c["alive"] = false
		swarm._hide(c)
	swarm.lasers.clear()
	swarm.blobs = []


## Put targets up: plywood cut-outs of `kinds` at world points, facing the pilot. They swing up
## off the ground and the winches start dragging them in.
func _spawn(kinds: Array, points: Array) -> Array:
	var out := []
	for i in kinds.size():
		out.append(wood.add(String(kinds[i]), points[i], p.pos))
	return out


func _on_target_down(_t: Dictionary) -> void:
	m.kills += 1
	hud.kills = m.kills
	Game.add_stat(Net.my_slot, "kills", 1)


func _centre(list: Array) -> Vector3:
	var c := Vector3.ZERO
	var n := 0
	for t in list:
		if t["alive"]:
			c += t["pos"]
			n += 1
	return c / maxf(n, 1)


func _ahead_points(n: int, dist: float, gap: float) -> Array:
	var f := p.flat_forward()
	var r := p.flat_right()
	var out := []
	for i in n:
		out.append(p.pos + f * (dist + (i % 2) * 18.0) + r * (float(i) - (n - 1) * 0.5) * gap)
	return out


func _alive(list: Array) -> int:
	return wood.alive_count(list) if wood != null else 0


## Who the swarm hunts: nobody in the BETA-less programmes (the decoy); in CLOSE COMBAT the humans' machines (the BETA
## brought in are set on the one that asked for them).
func swarm_targets() -> Array:
	decoy.pos = p.pos
	if not bool(PROGRAMMES[prog]["beta"]):
		return [decoy]
	var out := [p] if p.alive else [decoy]
	for slot in m.remotes:
		if Net.is_human(slot):
			out.append(m.remotes[slot])
	return out


func _idle() -> bool:
	return radio.current.is_empty() and radio.queue.is_empty()


func _begin(i: int, talk := true) -> void:
	step = i
	phase = 0
	acc = 0.0
	_t = 0.0
	var id: String = order[i]
	state = "talk" if talk else "do"
	if id == "done" and not talk:
		_end_t = 0.0  # (a reset into the last step, e.g. the ejected pilot's walk ran out mid-line: the debrief still comes; NDIV-3M)
	_lines = ((PROGRAMMES[prog]["done"] if id == "done" else STEPS[id]["lines"]) as Array).duplicate() if talk else []
	_cp_pos = p.pos
	_cp_yaw = p.yaw
	_cp_noe = p.noe
	_last = p.pos
	_last_yaw = p.yaw
	_remind_t = 0.0
	_base = {"pivot": p.pivot_count, "spin": p.spin_count, "hd": p.hd_count, "kick": p.noe_kicks,
		"hits": m.sword.hits if m.sword != null else 0, "parries": m.sword.parries if m.sword != null else 0}
	_ways = {}
	_units = ""
	_asked = false
	if Prologue.dry_arg() == "on":
		m.weapons.lesson_drain()  # (tests: --range-dry)
	for t in _dummies:
		wood.remove(t)
	_dummies = []
	_goal = Vector3.INF
	_runs = 0
	_drop_board()
	if m.shots_dir != "":
		LogBatch.out("TRAINING %s step %s at %.1f s%s" % [prog, id, m.mission_t, "" if talk else " (reset)"])
	# The faked laser ceiling is that step's lesson only: on any other step the HUD must show no
	# laser warning, ceiling or lamp at all (there are no Laser-class in the simulator). With it
	# off, LaserNet's own pass (no sites) leaves level 0 and an infinite ceiling every tick.
	sim_ceiling = id in ["ceiling", "sv_chaff", "sv_lasers"]
	if not sim_ceiling:
		_charge = 0.0
	match id:
		"noe":
			_wp = Vector3(Terrain.road_x(p.pos.z - 2600.0), 0, p.pos.z - 2600.0)
		"cq_shield":
			_refit({"pylons": "t87sword", "shield": true, "shield_side": "left", "hand_sword": "none"})  # (STORM VANGUARD's)
	if bool(PROGRAMMES[prog].get("hold_guns", false)):
		_hold_guns(id != "done" and order.find(id) <= order.find("guns"))
	_objective()


## Every gun SAFE and locked (the trigger says WEAPONS: SAFE), or free.
func _hold_guns(on: bool) -> void:
	m.weapons.arms_lock = "SIM HOLD" if on else ""
	m.weapons.pintle_lock = "SIM HOLD" if on else ""
	m.weapons.safe["arms"] = on
	m.weapons.safe["pintles"] = on
	if on:
		m.weapons.use_pintles = false


## A step that can be done while she's still explaining it: not one with nothing to do, not the last, not THE BACK SHOT
## (its board's clock would run), and the first only once she's past hello.
func _open_talk(id: String) -> bool:
	return id != "done" and id != "mv_back" and not bool(STEPS[id].get("talk", false)) and not (id == "look" and not _lines.is_empty())


func _objective() -> void:
	var id: String = order[step]
	var objs: Array = STEPS[id]["obj"]
	var o: Array = objs[mini(phase, objs.size() - 1)]
	hud.objective = o[0]
	hud.objective_key = PadInput.words(o[1])  # (flying with a controller: its buttons)
	hud.objective_note = ""
	var waiting := state == "talk" and not _open_talk(id)
	if waiting and id != "done":
		hud.objective_note = "Listen to the captain..."
	if state == "praise":
		hud.objective_note = "DONE"
	if id in NOE_STEPS and not p.noe:
		hud.objective = "BACK TO NOE FLIGHT"
		hud.objective_key = PadInput.words("CTRL")
	if state == "praise" or waiting:
		return
	match id:
		"noe":
			if phase == 1:
				hud.objective_note = "Waypoint %.1f km" % (Vector2(_wp.x - p.pos.x, _wp.z - p.pos.z).length() / 1000.0)
		"boost":
			hud.objective_note = "HEAT %d%%" % roundi(p.heat)
		"guns":
			if phase == 2:
				hud.objective_note = "%d targets left" % _alive(_small)
		"ceiling":
			hud.objective_note = "ALT %d m   (sim ceiling %d m)" % [roundi(p.agl), roundi(SIM_CEIL)]
		"mv_pivot":
			hud.objective_note = "%d / 3" % mini(p.pivot_count - int(_base["pivot"]), 3)
		"mv_dash":
			hud.objective_note = "  ".join(["W", "S", "A", "D"].map(func(k): return k + (" OK" if _ways.has(["W", "S", "A", "D"].find(k)) else " --")))
		"mv_kick":
			if phase == 1:
				hud.objective_note = "%d / 3" % mini(p.noe_kicks - int(_base["kick"]), 3)
		"mv_back":
			if phase == 1 and not _board.is_empty():
				hud.objective_note = "RUN %d / %d     TIME %.1f s     %.0f m" % [_runs + 1, BACK_RUNS, maxf(BACK_TIME - _board_t, 0.0), (_board["pos"] as Vector3).distance_to(p.pos)]
		"mv_cut":
			if phase == 0:
				hud.objective_note = "ALT %d m" % roundi(p.agl)
		"cq_cut":
			hud.objective_note = "%d left" % _alive(_dummies)
		"sv_rifle":
			hud.objective_note = "%d left" % _alive(_dummies)
		"sv_chaff":
			if phase != 1:
				hud.objective_note = "ALT %d m" % roundi(p.agl)
		"sv_lasers":
			hud.objective_note = "%d left" % _alive(_dummies)
		"sv_leg":
			if _goal != Vector3.INF:
				hud.objective_note = "%d m" % roundi(Vector2(_goal.x - p.pos.x, _goal.z - p.pos.z).length())
		"cq_parry":
			if phase == 0:
				hud.objective_note = "%d / 2" % mini(int(acc), 2)
		"cq_cling":
			hud.objective_note = "%d / 2" % mini(p.spin_count - int(_base["spin"]), 2)
		"cq_noe":
			if phase == 1:
				hud.objective_note = "%d / 3" % mini(m.sword.hits - int(_base["hits"]), 3)
		"cq_shield":
			if phase == 0:
				hud.objective_note = "%d / 3" % mini(int(acc), 3)


## Called by main.gd every physics tick instead of the combat mission logic.
func update(dt: float) -> void:
	decoy.pos = p.pos
	wood.update(dt)
	_sim_lasers(dt)
	if not p.alive:
		_dead_t += dt
		if _dead_t >= 1.0 and _dead_t - dt < 1.0 and (step < 0 or order[step] != "done"):
			radio.event("ku_reset", true, true)  # (not after SIMULATION COMPLETE: nothing left to reset)
		if _dead_t >= RESPAWN_AFTER:
			_respawn()
		return
	_t += dt
	var id: String = order[step]
	# (the range never runs dry: a gun spent on nothing before its step can't leave the step undone)
	if p.phase == "mech" and (m.weapons.lesson_fill() or (id == "sv_120" and m.weapons.lesson_fill_alt())):
		LogBatch.out("TRAINING %.1f %s: out of rounds, filled" % [m.mission_t, id])
	# Where the pilot should be heading: the waypoint, the board, the BETA, or on up the highway.
	if id == "noe":
		hud.waypoint = _wp
	elif not _board.is_empty():
		hud.waypoint = _board["pos"]
	elif _goal != Vector3.INF:
		hud.waypoint = _goal
	elif _alive(_small) > 0:
		hud.waypoint = _centre(_small)
	elif p.noe:
		var z := p.pos.z - 2000.0
		hud.waypoint = Vector3(Terrain.road_x(z), 0, z)
	else:
		hud.waypoint = p.pos + p.flat_forward() * 1000.0
	match state:
		"talk":
			if _idle():
				if _lines.is_empty():
					state = "do"
					_t = 0.0
					if id == "done":
						_end_t = 0.0
				else:
					radio.event(_lines.pop_front(), true)
			if state == "talk" and _open_talk(id) and _progress_logged(dt):
				radio.purge()
				radio.cut()  # (done already: no need to hear the rest)
				_lines = []
				state = "praise"
				_t = 0.0
		"do":
			if id == "done":
				_finish(dt)
			elif bool(STEPS[id].get("talk", false)):
				_begin(step + 1)  # (nothing to do: the lines were the step)
				return
			elif _progress_logged(dt):
				state = "praise"
				_t = 0.0
				radio.event(PRAISE[_praise_i % PRAISE.size()], true)
				_praise_i += 1
			else:
				_remind(dt, id)
		"praise":
			if _t > PRAISE_T:
				_begin(step + 1)
	_last = p.pos
	_last_yaw = p.yaw
	_objective()


## Still waiting on the pilot: every REMIND_EVERY seconds (a new phase starts the clock again),
## when the air is clear, the next of this step's reminders.
func _remind(dt: float, id: String) -> void:
	if phase != _remind_phase:
		_remind_phase = phase
		_remind_t = 0.0
	_remind_t += dt
	if _remind_t < REMIND_EVERY or not _idle():
		return
	_remind_t = 0.0
	var key := id
	if id in NOE_STEPS and not p.noe:
		key = "noe_back"
	elif id in REMIND_PHASED or id.begins_with("mv_") or id.begins_with("cq_") or id.begins_with("sv_"):
		key = "%s_%d" % [id, phase]
	var n := int(_remind_i.get(key, 0))
	var lid := ""
	for k in [n % 3 + 1, n % 2 + 1, 1]:  # (some have three, some two)
		if radio.EVENTS.has("ku_r_%s_%d" % [key, k]):
			lid = "ku_r_%s_%d" % [key, k]
			break
	if lid == "":
		return
	_remind_i[key] = n + 1
	if m.shots_dir != "":
		LogBatch.out("TRAINING %.1f reminder %s (step %s, phase %d)" % [m.mission_t, lid, id, phase])
	radio.event(lid, true)


func _progress_logged(dt: float) -> bool:
	var ph := phase
	var done := _progress(dt)
	if m.shots_dir != "" and (phase != ph or done):
		LogBatch.out("TRAINING %.1f %s phase %d%s" % [m.mission_t, order[step], phase, " DONE" if done else ""])
	return done


## Has the pilot done what was asked? Advances phases within a step; true when it's done.
func _progress(dt: float) -> bool:
	var moved := Vector2(p.pos.x - _last.x, p.pos.z - _last.z).length()
	match order[step]:
		"look":
			acc += absf(wrapf(p.yaw - _last_yaw, -PI, PI))
			return acc > deg_to_rad(120.0)
		"walk":
			if p.grounded and not p.noe and not p.hover:
				acc += moved
			return acc > 50.0
		"jump":
			if phase == 0 and not p.grounded and not p.noe and p._leg_air:
				phase = 1
			if phase == 1 and not p.grounded and not p.noe and p.jets_lit and p.agl > 4.0:
				phase = 2
			return phase == 2 and p.grounded
		"hover":
			if p.hover and p.hover_assist:
				acc += moved
			return acc > 120.0
		"boost":
			return p.heat >= 45.0
		"noe":
			if phase == 0 and p.noe:
				phase = 1
			return phase == 1 and p.noe and Vector2(_wp.x - p.pos.x, _wp.z - p.pos.z).length() < 300.0
		"assist":
			if not p.noe:
				return false
			if phase == 0 and not p.assist:
				acc += dt
				if acc > 2.0:
					phase = 1
			return phase == 1 and p.assist
		"ceiling":
			if phase == 0 and p.agl > SIM_CEIL:
				acc += dt
				if acc > 0.8:
					phase = 1
					radio.event("ku_irradiated", true, true)
			return phase == 1 and p.agl < SIM_CEIL - 30.0
		"guns":
			if phase == 0 and not p.noe and (p.grounded or p.hover or p.jets_lit) and p.speed_kmh() < 40.0:
				# (stopped on the feet or hanging on the units: the Developer 2026-12-11, hovering, "ive already stopped here")
				phase = 2  # (her reminders' numbers: 1 was the pylon guns' T)
				_cp_pos = p.pos
				_cp_yaw = p.yaw
				_cp_noe = false
				_hold_guns(false)
				_small = _spawn(["dummy_wide", "dummy", "dummy_wide", "dummy_wide", "dummy", "dummy_wide", "dummy_big", "dummy_wide", "dummy_big"], _ahead_points(9, 150.0 * _range_k, 16.0))
				radio.event("ku_guns2", true)
			return phase == 2 and _alive(_small) == 0
		# --- ADVANCED MANOEUVRES ---
		"mv_pivot":
			return p.pivot_count - int(_base["pivot"]) >= 3 and p.pivot_t < 0.0
		"mv_spin":
			return p.spin_count > int(_base["spin"]) and p.pivot_t < 0.0
		"mv_dash", "mv_vdash":
			if p.hd_count > int(_base["hd"]):
				_base["hd"] = p.hd_count
				_ways[p.hd_k] = true
			if order[step] == "mv_dash":
				return _ways.has(HardDash.K_FWD) and _ways.has(HardDash.K_BACK) and _ways.has(HardDash.K_LEFT) and _ways.has(HardDash.K_RIGHT) and p.hd_phase == HardDash.PHASE_NONE
			if phase == 0 and (_ways.has(HardDash.K_UP) or _ways.has(HardDash.K_JUMP)):  # (on the legs Alt + Space is the big jump since 2026-11-11)
				phase = 1
			return phase == 1 and _ways.has(HardDash.K_DOWN) and p.hd_phase == HardDash.PHASE_NONE
		"mv_cut":
			if phase == 0 and not p.noe and not p.grounded and p.agl > 60.0:
				phase = 1
				_units = ""
			if phase == 1 and _units == "cut":
				phase = 2
			return phase == 2 and _units == "retro"
		"mv_kick":
			if phase == 0 and p.noe:
				phase = 1
				_base["kick"] = p.noe_kicks
			return phase == 1 and p.noe_kicks - int(_base["kick"]) >= 3
		"mv_npivot":
			if phase == 0 and p.noe:
				phase = 1
				_base["pivot"] = p.pivot_count
			if phase == 1 and p.noe and p.pivot_count > int(_base["pivot"]) and p.pivot_t < 0.0:
				phase = 2
				_base["pivot"] = p.pivot_count
			return phase == 2 and p.pivot_count > int(_base["pivot"]) and p.pivot_t < 0.0
		"mv_back":
			return _back_tick(dt)
		# --- CLOSE COMBAT ---
		"cq_holster":
			return m.weapons.holstered_arm[0] and m.weapons.holstered_arm[1] and not m.sword.drawn
		"cq_draw":
			return m.sword.drawn
		"cq_cut":
			if not _asked:
				_stand("dummy", 3, 70.0, 40.0)
				_stand("dummy_wide", 2, 95.0, 50.0)
			return _alive(_dummies) == 0
		"cq_parry":
			if phase == 0 and Input.is_action_just_pressed("fire_r"):
				acc += 1.0
				if acc >= 2.0:
					phase = 1
					_stand("dummy_big", 1, 70.0, 0.0)
			return phase == 1 and _alive(_dummies) == 0
		"cq_cling":
			return p.spin_count - int(_base["spin"]) >= 2
		"cq_noe":
			if phase == 0 and p.noe:
				phase = 1
				_base["hits"] = m.sword.hits
				_stand("dummy", 8, 600.0, 420.0, true)  # (a file of them beside the flight path)
			return phase == 1 and m.sword.hits - int(_base["hits"]) >= 3
		"cq_sheathe":
			if phase == 0 and not m.sword.drawn:
				phase = 1
			return phase == 1 and not m.sword.drawn and not m.weapons.holstered_arm[0] and not m.weapons.holstered_arm[1]
		"cq_shield":
			if phase == 0:
				var up: bool = m.shield.blocking
				if up and not _was_block:
					acc += 1.0
				_was_block = up
				if acc >= 3.0:
					phase = 1
					_stand("dummy_big", 1, 150.0, 0.0)
			return phase == 1 and _alive(_dummies) == 0
		# --- COMBAT SURVIVAL ---
		"sv_rifle":
			if not _asked:
				_stand("dummy", 6, 220.0, 90.0)
			return _alive(_dummies) == 0
		"sv_120":
			if phase == 0 and m.weapons.alt_mode:
				phase = 1
				_stand("dummy_big", 1, 320.0, 0.0)
				_dummies[0]["armour"] = true
			return phase == 1 and _alive(_dummies) == 0
		"sv_chaff":
			if phase == 0 and p.agl > SIM_CEIL:
				phase = 1
			if phase == 1 and Input.is_action_just_pressed("chaff"):
				phase = 2
			if phase == 2:
				acc = acc + dt if p.agl < SIM_CEIL else 0.0
			return phase == 2 and acc > 1.0
		"sv_lasers":
			if not _asked:
				_stand("dummy", 3, 1000.0, 260.0)
			return _alive(_dummies) == 0
		"sv_wheel":
			return Input.is_action_just_pressed("radio_wheel")
		"sv_leg":
			p.parts["l_leg"] = minf(float(p.parts["l_leg"]), PilotMech.LEG_FLOOR)
			if _goal == Vector3.INF:
				_goal = p.pos + p.flat_forward() * 1200.0
			return Vector2(_goal.x - p.pos.x, _goal.z - p.pos.z).length() < 120.0
		"sv_eject":
			p.parts["torso"] = minf(float(p.parts["torso"]), p.part_max("torso") * 0.29)  # (crippled: only then does the handle work)
			return p.phase != "mech"
	return false


## COMBAT SURVIVAL's radio wheel step: the wheel works, there just isn't anybody on the net (radio_wheel.gd).
func wheel_ok() -> bool:
	return step >= 0 and order[step] == "sv_wheel"


# --- THE BACK SHOT (training_moves) ---

## The board's run: stood up ahead along the flight once the pilot's in NOE (phase 1); its face armoured (WoodTargets
## "armour": a round into the front only rings off it), the clock BACK_TIME from the moment it stands. Down from
## behind in time: the next run; the clock out: it's dropped and a fresh one stood up ahead. BACK_RUNS done: the step.
func _back_tick(dt: float) -> bool:
	if phase == 0:
		if not p.noe:
			return false
		phase = 1
		_stand_board()
		return false
	if _board.is_empty():
		_stand_board()
		return false
	_board_t += dt
	if not _board["alive"]:
		_runs += 1
		radio.event("ku_mv_back_hit", true)
		_board = {}
		if _runs >= BACK_RUNS:
			return true
		return false
	if _board_t > BACK_TIME:
		if m.shots_dir != "":
			LogBatch.out("TRAINING %.1f back shot: run %d out of time (%d rounds rang off its face)" % [m.mission_t, _runs + 1, int(_board.get("armour_hits", 0))])
		radio.event("ku_mv_back_late", true, true)
		_drop_board()
	return false


func _stand_board() -> void:
	var hv := Vector3(p.vel.x, 0, p.vel.z)
	var f := hv.normalized() if hv.length() > 20.0 else p.flat_forward()
	var at := p.pos + f * BACK_AHEAD
	# (its bull faces away: the back she wants shot; the steel side to the pilot: the Developer 2026-12-11, "targets are
	# facing wrong way for this exercise")
	_board = wood.add("dummy_back", at, at + f * 100.0)
	_board["moving"] = false
	_board["armour"] = true
	_board["armour_side"] = -1.0
	_board_t = 0.0
	if m.shots_dir != "":
		LogBatch.out("TRAINING %.1f back shot: board %d stood %.0f m ahead" % [m.mission_t, _runs + 1, BACK_AHEAD])


func _drop_board() -> void:
	if _board.is_empty():
		return
	if _board["alive"]:
		wood.remove(_board)
	_board = {}


## This step's static dummies, standing up `ahead` m along the nose: side by side across `spread` m, or (line) in a file
## along the flight path beside it. Each machine's own: every pod runs its own range, nothing networked.
func _stand(kind: String, n: int, ahead: float, spread: float, line := false) -> void:
	var f := p.flat_forward()
	var r := p.flat_right()
	for i in n:
		var q := p.pos + f * (ahead + float(i) * spread / maxf(n - 1, 1)) + r * LINE_SIDE
		if not line:
			q = p.pos + f * (ahead + randf_range(-10.0, 10.0)) + r * ((float(i) - (n - 1) * 0.5) * (spread / maxf(n - 1, 1)) if n > 1 else 0.0)
		var t := wood.add(kind, q, p.pos)
		t["moving"] = false
		_dummies.append(t)
	_goal = p.pos + f * (ahead + (spread * 0.5 if line else 0.0))
	_asked = true
	if m.shots_dir != "":
		LogBatch.out("TRAINING %.1f stood %d %s" % [m.mission_t, n, kind])


## The simulator's machine refitted (the CQB programme's STORM VANGUARD): the fit main.my_livery reads, then a fresh
## machine where this one stands.
func _refit(f: Dictionary) -> void:
	fit = f.duplicate()
	fit["_for"] = prog
	var keep_pos := p.pos
	var keep_yaw := p.yaw
	m.restore_mech()
	p.pos = keep_pos
	p.yaw = keep_yaw
	p.yaw_target = keep_yaw
	p.prev_pos = p.pos


## The simulated laser ceiling: drive the real HUD warnings (and the cockpit tone) from a flat
## SIM_CEIL over the ground. Going over charges a "beam" that only flashes the screen.
func _sim_lasers(dt: float) -> void:
	if not sim_ceiling:
		return
	var margin := SIM_CEIL - p.agl
	lasers.ceiling = p.ground_h + SIM_CEIL
	lasers.margin = margin
	lasers.margin_ahead = margin
	lasers.in_sight = false
	if not p.alive or not hud.results.is_empty():
		lasers.level = 0
		lasers.charge = 0.0
		_charge = 0.0
		return
	if margin < 0.0:
		_charge += dt
		lasers.level = 3
	else:
		_charge = maxf(_charge - dt * 1.5, 0.0)
		lasers.level = 2 if margin < LaserNet.MARGIN_WARN else (1 if margin < LaserNet.MARGIN_EXPOSURE else 0)
	lasers.charge = clampf(_charge / CHARGE_TIME, 0.0, 1.0)
	if _charge >= CHARGE_TIME:
		# In the real thing this is the end. Here: a red-out and a word from the captain.
		_charge = 0.0
		hud.white = 0.9
		m.cockpit.flash = 0.8
		m.cockpit.jolt(1.0)
		m.audio.strike()
		radio.event("ku_vaporised", true, true)


func on_died(_cause: String) -> void:
	radio.purge()
	_dead_t = 0.0
	_boost_on = false


## Bring the machine back at the step's checkpoint and pick the step up again.
func _respawn() -> void:
	_dead_t = -1.0
	m.restore_mech()  # a fresh machine: after a self-destruct or ejection too
	p.alive = true
	p.cause = ""
	p.parts = p.full_parts()
	p.propellant = 100.0
	p.heat = 0.0
	p.overheated = false
	p.latched = 0
	p.vel = Vector3.ZERO
	p.roll = 0.0
	p.yaw = _cp_yaw
	p.yaw_target = _cp_yaw
	p.yaw_rate = 0.0
	p.hover = false
	p.noe = false
	p.stance = 0.0
	p.assist = true
	p.pos = Vector3(_cp_pos.x, Terrain.height(_cp_pos.x, _cp_pos.z), _cp_pos.z)
	p.grounded = true
	if _cp_noe:
		p.set_noe(true)
		p.stance = 1.0
		p.pos.y += 9.0
		p.vel = p.flat_forward() * 70.0
	p.prev_pos = p.pos
	p.prev_basis = p.basis()
	m.dead_t = 0.0
	var keep: bool = order[step] == "guns" and phase == 2
	var ph := phase
	_begin(step, false)
	if keep:
		phase = ph
		_hold_guns(false)
	_cp_pos = p.pos if not keep else _cp_pos


## Simulation over: a moment, then the debrief (only this pilot's row).
func _finish(dt: float) -> void:
	if _end_t < 0.0:
		return
	_end_t += dt
	if _end_t >= 2.5 and hud.results.is_empty():
		var rows: Array = m._results_rows().filter(func(r): return int(r[0]) == Net.my_slot)
		m._show_results(rows)
		hud.objective = ""
		if m.auto_name != "" and m.quit_at <= 0.0:
			m.quit_at = m.mission_t + 6.0


# --- the 'training' autopilot: completes the basic programme for tests and recordings ---

func autopilot() -> Dictionary:
	var a := {}
	if not p.alive or step < 0:
		return a
	if p.noe:
		_fly(a)
	else:
		a["noe"] = false
	if state != "do":
		return a
	var id: String = order[step]
	match id:
		"look":
			a["turn"] = 0.5 if _t < 1.4 else -0.5
		"walk":
			a["w"] = 1.0
		"jump":
			if phase < 2:
				# Tap on the ground, then a second tap mid-jump: the units light, jump mode.
				a["jump"] = p.grounded or (phase == 1 and p._leg_air and p.vel.y < 9.0 and p.vel.y > 0.0)
			else:
				a["descend"] = not p.grounded  # C held: down onto the legs
		"hover":
			if not (p.hover and p.hover_assist):
				p.set_hover(true)  # X: jump mode with the terrain assist
			a["w"] = 1.0
		"boost":
			if p.hover:
				p.set_hover(false)
			a["w"] = 1.0
			a["boost"] = true  # held for the whole stretch
		"noe":
			_fly(a)
		"assist":
			if phase == 0:
				a["assist"] = false
				a["jump"] = p.agl < 25.0 and p.vel.y < 6.0  # hold some height by hand
				# (by hand, as a pilot would: off the boost and never pushing down; _fly's cruise held C
				# with the boost lit, ~240 m/s into the ground, every run: QA 2026-10-16 #11 / 2026-10-18)
				a["descend"] = false
				a["boost"] = false
			else:
				a["assist"] = true
		"ceiling":
			if phase == 0:
				a["jump"] = true
			else:
				a["jump"] = false
				a["descend"] = p.agl > 20.0
		"guns":
			if phase == 0:
				if p.noe and p.agl > 12.0:
					a["descend"] = true
				else:
					a = {"noe": false, "w": 0.0}  # let it skid to a stop
			else:
				_shoot_at(a, _small)
	return a


## NOE cruise toward the HUD waypoint, boosting in long held stretches and hopping obstacles.
func _fly(a: Dictionary) -> void:
	a["noe"] = true
	a["w"] = 1.0
	if _boost_on and (p.heat > 80.0 or p.overheated):
		_boost_on = false
	elif not _boost_on and p.heat < 15.0:
		_boost_on = true
	a["boost"] = _boost_on
	var d := hud.waypoint - p.pos
	a["turn"] = clampf(wrapf(atan2(-d.x, -d.z) - p.yaw, -PI, PI), -0.6, 0.6)
	var hv := Vector3(p.vel.x, 0, p.vel.z)
	var top := _obstacle_top(hv, 700.0)
	var need := top - p.ground_h + 12.0
	a["jump"] = p.agl < need
	a["descend"] = need <= 0.0 and p.agl > 9.0
	var r := wrapf(p.roll, -PI, PI)  # keep the wings level
	a["roll"] = clampf(-r * 3.0, -1.0, 1.0) if absf(r) > deg_to_rad(2.0) else 0.0


func _shoot_at(a: Dictionary, list: Array) -> void:
	a["noe"] = false
	a["w"] = 0.0
	var best: Dictionary = {}
	var bd := INF
	for c in list:
		if c["alive"] and float(c["rise"]) >= 1.0 and (c["pos"] as Vector3).distance_to(p.pos) < bd:
			bd = (c["pos"] as Vector3).distance_to(p.pos)
			best = c
	if best.is_empty():
		a["fire"] = false
		return
	var tp := WoodTargets.aim_point(best)
	var d := tp - p.pos
	var err := wrapf(atan2(-d.x, -d.z) - p.yaw, -PI, PI)
	a["turn"] = clampf(err, -0.6, 0.6)
	var eye := p.pos + Vector3(0, 15.0, 0)
	var dd := tp - eye
	p.aim_pitch = clampf(atan2(dd.y, Vector2(dd.x, dd.z).length()), deg_to_rad(-40), deg_to_rad(30))
	a["fire"] = absf(err) < 0.04 and not m._hold_fire


## Highest building or tree in the flight path within `ahead` metres; -INF if clear.
func _obstacle_top(hv: Vector3, ahead: float) -> float:
	if hv.length() < 1.0:
		return -INF
	return m.props.obstacle_top(p.pos, hv.normalized(), ahead)  # snapped trees and poles don't count
