class_name MeleeAI
extends Node
## MELEE AI (the Developer 2026-10-18): AI-flown TSFs (the wing's and hostile ones) fight with the Type-79
## (or, with no sword fitted, the Type-65 knife on what clings to them) against BETA and against other TSFs.
## Docs: docs/melee_ai.md. One per V3 / Kagerou Wingman (Wingman.melee), made at its first tick.
##
## The same blade as the player's: SwordMoves' poses on the model (sword_act / sword_u / sword_seq /
## sword_cut_r, the NOE brace), SwordCqb's numbers (SLASH_DMG, ARC_DMG, BRACE_*, PARRY_WIN, GUARD_TAKE,
## PARRY_STUN), the blade's sweep tested tick by tick against what it passes (Swarm.hit with hit_sword, the
## player through SwordCqb.defend and the Type-92's ShieldBlock.defend, another TSF through its own MeleeAI).
## Its own defence comes in through Wingman.take_damage (defend: a parry in its window stops a melee blow and
## stuns the attacker, the guard halves it) and Swarm._latch_on (meet_leap).
##
## How it fights is TACTICAL, re-thought every THINK s (mode):
##   foot   on the legs (cheap, but slow and the small ones get on): spacing at the blade's length, the
##          wind-up (its tell) and one of the four cuts, parry / block what it reads coming, a boosted lunge
##          over the last few metres, the low spin into a ring of small ones
##   noe    the drive-by: flat out low over the ground at NOE_V, the blade braced out at the side (raised for
##          the tall, down for the small: the tip cuts what it flies over), lined up to pass the target close,
##          on out PASS_OUT m, round and again: fast and hard to catch, but it burns propellant all the way
##   boost  a jump on the units: in over the gap and down into an overhead cut as it lands, or back out of a
##          crowd / away from a stronger blade; propellant a hop
## and it switches as the fight changes (the crowd round it, the target's kind and reach, its propellant, its
## hull, the laser ceiling). How WELL is the pilot's CLASS (PilotRanks.melee: data/pilot_ranks.json "melee"):
## a rookie is useless (late reads, long tells, whiffs out of reach, panics), a PILOT rubbish, a VETERAN
## competent, an ACE by their own style ("ace_styles": some are frightening, some merely competent). The hidden
## class is never flown by the AI (an AI given it fights as an ACE).
##
## When it fights with the blade: `forced` (a debug scene's "melee", or the BLADES order: order_blades) or on its
## own when a sword is fitted and (out of rifle rounds, or something big is on top of it and its class / style
## likes the blade: WANT). Orders come through OrderPace: the wing takes BLADES / GUNS up one by one after the
## words are over (Wingman.order). Hostile TSFs (a debug scene's "hostile") are driven whole (Wingman.puppet) and
## go for the player and the wing; the player's cuts reach them through the "sword_target" group.
## Logs: --meleelog (MELEE lines: modes, cuts, hits, parries, panics); MeleeAI.stats (tests: --melee-test).

const THINK := 0.3  # s between looks round
const MODE_MIN := 2.5  # s at least in a mode (an emergency aside)
const BODY_R := 3.4  # m: a TSF's body round its axis (DuelPuppet's)
const BODY_H := Vector2(2.0, 17.0)  # m above the feet the axis runs
const TSF_K := 28.0 / SwordCqb.SLASH_DMG  # a heavy cut on a TSF's hull (DuelPuppet's 28 on a 150 torso)
const HOSTILE_HP := 150.0  # a hostile TSF's own pool (a torso's)
const HIT_STUN := 0.45
const DOWN_T := 5.0  # s a sparring hostile stays down
const WALK := 13.0  # m/s (PilotMech.WALK_SPEED)
const RUN := PilotMech.RUN_SPEED
const LEG_ACC := 26.0  # m/s/s on the legs
const SKID_ACC := 70.0  # m/s/s skidding down from a shove or a jink
const NOE_V := 82.0  # m/s the drive-by
const NOE_ACC := 46.0  # m/s/s turning at speed
const PASS_OUT := 150.0  # m on past before it comes round
const HOP_VY := 17.0  # m/s up off the ground for a jump
const HOP_G := 11.0
const HOP_FUEL := 3.5  # % a jump (x the mission's burn scale)
const LUNGE_V := SwordCqb.LUNGE_V
const LUNGE_T := 0.45
const LUNGE_FUEL := 0.8
const SPIN_CD := 2.6
const SPIN_SMALL := 3  # small ones within SPIN_R to spin into them
const SPIN_R := 15.0
const CROWD_R := 45.0
const CROWD_N := 6  # small ones this near: no place to stand
const FOE_R := 420.0  # m it looks for something to fight
const QUIT_T := 6.0  # s with nothing to fight: blades away
const PARRY_AIM := 0.2  # s before the blow a parry wants to start (its window opens PARRY_WIN.x in)
## How much each class / style likes the blade when it isn't ordered to (a sword fitted, something big
## close): the chance per encounter it draws instead of shooting. A pilot's own style "blade" (Wingman.style_blade,
## PilotRanks.own: list item 36) takes the place of these.
const WANT := {"ROOKIE": 0.0, "PILOT": 0.12, "VETERAN": 0.3, "ACE": 0.45, "kenjutsu": 0.9, "berserker": 0.95, "duelist": 0.6, "gunner": 0.15, "steady": 0.4}
const WANT_R := 70.0  # m: a Grappler-class (or a TSF) this close starts the thought
## A FORT-CLASS's knees (FortClass.sword_cut: a cut through a knee's ring takes the leg off): the blade goes for them only
## on the drive-by, flat out at their height (the Developer 2026-11-04: "basically near suicidal unless you can do a NOE
## flyby but still"): never on foot or a jump under it (its stab, its slap, the stinger at walking pace). The thought
## starts within FORT_WANT_R (the wing stands off out of its reach), it takes FORT_FUEL % in the tanks, and the pass is
## flown at FORT_PASS_V (x tactics): fast, but straight at it through its front arc as often as not.
const FORT_WANT_R := 260.0
const FORT_FUEL := 30.0
const FORT_PASS_V := 130.0
## A pilot with the tactics for it (FORT_TACTICS: a VETERAN, an ACE) waits for its moment out of the stinger's reach
## (FortClass.safe_spot, FORT_HOLD_PAD m clear): goes in while the stinger is busy (on another, struck and pulling
## back, cooling); FORT_WAIT s of none and it baits it, in at the edge of its reach (FORT_BAIT_IN m inside) where its
## aim is easiest out-run (the read: square across its line, Wingman._fort_dodge), for the cool after the blow. A
## poorer one goes straight in whenever.
const FORT_TACTICS := 0.75
const FORT_HOLD_PAD := 35.0
const FORT_WAIT := 9.0
const FORT_COOL_OK := 2.2  # s of the stinger's cool left: time for a pass
const FORT_BAIT_IN := 12.0
const FORT_BAIT_MAX := 8.0  # s baiting with no aim drawn: in anyway
const FORT_COMMIT := 30.0  # m from the knee: too late to break off the pass
var _fort_wait := 0.0
const Ground := preload("res://scripts/melee_ground.gd")
var g: Ground = null  # THE GROUND SWORD STYLE: its fight on its feet against the BETA (setup)

static var all: Array = []  # every live MeleeAI (the hostiles look the wing up here; the wing the hostiles)
static var LOG := "--meleelog" in OS.get_cmdline_user_args()
static var stats := {}  # callsign -> counters (tests)
static var SUM := "--melee-stats" in OS.get_cmdline_user_args()  # (MELEESTATS lines every 10 s, without the rest of the log)
var _sum_t := 0.0

var w: Wingman
var cls := "VETERAN"
var style := ""
var sk := {}
var hostile := false
var sim := false  # (the simulator's 4 v 4, SimBout: driven whole as a hostile is, on either side)
var sim_out := false  # (SimBout: off the board, nobody's foe)
static var player_off := false  # (SimBout: the player's out of the round, nobody's foe)
var spar := false  # a hostile that gets up again (the CQB sparring scenes)
var forced := false  # blades whatever (a debug scene's "melee", the BLADES order)
var modes: Array = ["foot", "noe", "boost"]  # the modes it may use (a scene may hold it to some)
var foe_pick := "any"  # hostile: "me" | "wing" | "any"
var hp := HOSTILE_HP
var blade := ""  # "sword" | "dual" | "knife" | "" (none: nothing it can fight with)
var drawn := false
var engaged := false  # it moves the machine (Wingman's fight movement, aim and guns stand aside)
var mode := ""
var act := ""  # "" | draw | sheathe | ready | slash | parry | guard | stagger | down | arc | scrape | lunge | flail | knife
var t := 0.0  # s into act
var _len := 0.3
var _seq := 0
var cut_r := 0.0
var _feint := false
var _atk_n := 0  # attacks begun (a wind-up and its cut are one: what the other side reads)
var foe := {}  # {"k": "beta", "c": c} | {"k": "tsf", "m": MeleeAI} | {"k": "player"}
var _think := 0.0
var _mode_t := 0.0
var _quiet := 0.0
var _next := 1.0  # s to the next attack (counted down in the guard)
var _range := 12.0  # m it keeps (rolled with its spacing error)
var _hits := {}
var _prev := PackedVector3Array()
var _prev2 := PackedVector3Array()
var _threat_id := -1  # the blow it last looked at (one read per blow)
var _react_at := -1.0  # s (its clock) it acts on the read; -1 none
var _threat_from := Vector3.ZERO  # (where the Grappler-class swinging at it is)
var _react_how := ""  # "parry" | "guard" | "dodge"
var _impact_at := INF  # its clock: when the blow it read lands
var _guard_until := -1.0
var _panic_t := 0.0
var _panic_how := ""
var _clock := 0.0
var _run := {}  # noe: the drive-by under way {dir, side, off, passed, out}
var _hop := {}  # boost: the jump under way {land, cut, away}
var _hop_at := -99.0
var _open_id_was := ""
var _est_v := Vector3.ZERO
var _est_p := Vector3.ZERO
var _est_t := 0.0
var _est_key := ""
var _open_go := false
var _open_seen := -1.0
var _lunge_t := -1.0
var _lunge_dir := Vector3.ZERO
var _spin_cd := 0.0
var _scrape_k := -1
var _knife_cd := 0.0
var _rip_t := -1.0
var _rip_at := Vector3.ZERO
var _want_rolled := {}  # (an encounter's roll: the creature id / foe it was rolled for)
var _engage_at := -1.0  # (staggered: it takes up the fight this much later, a human beat)
var _brace := 0
var _was_noe := false
var _kick := 0.0
var _log_t := 0.0


static func of(wm: Wingman) -> MeleeAI:
	var m := MeleeAI.new()
	m.w = wm
	m.name = "MeleeAI"
	return m


func _init() -> void:
	name = "MeleeAI"


func _ready() -> void:
	all.append(self)
	if hostile:
		add_to_group("sword_target")


func _physics_process(_dt: float) -> void:
	_test_end()  # (tests only: --melee-test; here, not in tick, so a downed or dead pilot's run still ends)


func _exit_tree() -> void:
	all.erase(self)


## The pilot's class (and an ace's style) and the blade the machine carries (its pylons).
func setup(p_cls := "", style_key := "", cast_id := "") -> void:
	cls = p_cls if p_cls in PilotRanks.ids() else "VETERAN"
	if PilotRanks.def(cls).get("hidden", false):
		cls = "ACE"  # (the hidden class is the player's alone)
	style = PilotRanks.ace_style(style_key if style_key != "" else String(w.callsign) + str(w.slot), cast_id) if cls == "ACE" else ""
	sk = PilotRanks.melee(cls, style, w.own_melee if not hostile else {})  # (the pilot's own keys over the class's: list item 36)
	if sk.is_empty():
		sk = PilotRanks.melee("VETERAN")
	if g == null:
		g = Ground.new(self)
	refit()
	_range = _want_range() + randfn(0.0, _s("space"))
	_say("%s %s%s: blade %s" % [w.callsign, cls, " (%s)" % PilotRanks.ace_style_name(style) if style != "" else "", blade if blade != "" else "none"])


## What it can fight with: a hand-carried Type-79 (in the hand from the launch: always drawn, never sheathed),
## else the swords on its pylons (one, or one each side), else the knife.
func refit() -> void:
	var mo: MechModel = w.model
	blade = ""
	hand = 0
	if mo == null or not MechModel.is_v3(mo.style):
		return
	if mo.hand_sword != 0:
		hand = mo.hand_sword
		blade = "dual" if hand == 3 else "sword"
		drawn = true
		act = ""
		return
	var two: bool = mo.style_state.has("pylon_sword2")
	if mo.style_state.has("pylon_sword"):
		blade = "dual" if two else "sword"
	else:
		blade = "knife"


## HAND-CARRIED Type-79s (the Developer 2026-10-20): the hands with one (MechModel.hand_sword), 0 none. Such a
## pilot uses it in a close fight (HAND_R, or no gun hand at all: always), never fires that hand, and with a gun
## in the other hand goes back to it when the fight opens out (the sword stays in hand).
## A GUN AND A SWORD: A GUNNER FIRST (the Developer 2026-11-27: "For AI, gun and sword, keep him gunning the sword
## is more for if stuff gets close he can kill it / sword keeps grapplers off etc"): with a loaded gun in the other
## hand (_gun_first) it never takes up the blade's fight (no closing at HAND_R, no lunge, Wingman's gun fight and
## movement all the while); what gets into the blade's reach anyway is cut where it stands (_guard_cut), the gun
## hand firing on. Dry, no gun hand (two-handed, dual, shield + sword) or the BLADES order: the blade's fight as before.
var hand := 0
const HAND_R := 60.0  # m: (until 2026-11-27: a foe this near and the hand-carried sword's pilot closed with the blade; unused, the doc's history)
const GUARD_PAD := 2.0  # m past the blade's own reach on a thing (_want_range_for) the gunner's sword still cuts at: no step in, no lunge
const GUARD_ARC := 0.9  # rad off the nose a cut still reaches; wider than that (or something small at the feet): the spin
const GUARD_LOOK := 0.12  # s between its looks for something in reach
const HAND_OUT := 220.0  # m: the foe this far off (it has a gun; not on a drive-by: those run PASS_OUT past): back to the gun


## A gun in hand to fight with (the hand-carried sword's other hand, its rifle in it).
func gun_hand() -> bool:
	var mo: MechModel = w.model
	if hand == 0 or hand == 3 or mo == null:
		return hand == 0
	var o := 0 if hand == 2 else 1
	return not mo.holster_arm[o] and not (mo.shield_fitted and mo.shield_side == o)


## Wingman: may it use its guns now (the hands on the sword: no; a hand-carried sword and a gun in the other
## hand: while it isn't fighting with the blade).
func guns_free() -> bool:
	if hand != 0:
		return gun_hand() and not engaged
	return not (drawn or forced and blade != "knife" and blade != "")


## A gun and a sword, the gun loaded (its hand gun or the pylons' guns: Wingman.ammo_frac): a gunner, the sword
## for what gets close (the Developer 2026-11-27, above). The wing's only; not under the BLADES order.
func _gun_first() -> bool:
	return hand != 0 and hand != 3 and not forced and not hostile and not sim and gun_hand() and w.ammo_frac() >= 0.02


func _s(k: String) -> float:
	return float(sk.get(k, 0.0))


func _stat(k: String, n := 1.0) -> void:
	var cs := String(w.callsign)
	if not stats.has(cs):
		stats[cs] = {"class": cls, "style": style, "hostile": hostile}
	stats[cs][k] = float(stats[cs].get(k, 0.0)) + n


## A melee sound from this machine, as heard from the player's (falling off with the distance).
func _sfx(sound: String, db: float) -> void:
	if Game.sfx == null or Game.player == null:
		return
	Game.sfx.play(sound, db, 0.06, w.pos.distance_to(Game.player.pos), 1.0, 90.0)


## Tests (--melee-test=<s>): the scene ends that many seconds (physics time) after the first melee tick, with a
## MELEEEND line per pilot (class, style, side, hull left, alive, knock-downs, kills, hits, damage dealt / taken).
static var TEST_SECS := -1.0
static var _f0 := -1
static var _ended := false


static func _test_arg() -> void:
	if TEST_SECS < 0.0:
		TEST_SECS = 0.0
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--melee-test="):
				TEST_SECS = float(a.substr(13))


func _test_end() -> void:
	_test_arg()
	if TEST_SECS <= 0.0 or _ended:
		return
	if _f0 < 0:
		_f0 = Engine.get_physics_frames()
	var secs := float(Engine.get_physics_frames() - _f0) / float(Engine.physics_ticks_per_second)
	if secs < TEST_SECS:
		return
	_ended = true
	for m in all:
		if not is_instance_valid(m):
			continue
		var st: Dictionary = stats.get(String(m.w.callsign), {})
		var have := 0.0
		var full := 0.0
		for k in PilotMech.PART_MAX:
			if String(k).ends_with("pintle"):
				continue
			have += maxf(float(m.w.parts.get(k, 0.0)), 0.0)
			full += float(PilotMech.PART_MAX[k])
		LogBatch.out("MELEEEND %s %s %s %s hull %.0f%% alive %s knocked %d kills %d hits %d cuts %d parries %d dealt %.0f taken %.0f hp %.0f" % [
			m.w.callsign, m.cls, m.style if m.style != "" else "-", "hostile" if m.hostile else "wing",
			100.0 * have / full, m.w.alive and m.w.phase == "mech", int(st.get("knocked", 0)), int(st.get("kills", 0)), int(st.get("hits", 0)),
			int(st.get("cuts", 0)), int(st.get("parries", 0)), float(st.get("dmg_dealt", 0.0)), float(st.get("dmg_taken", 0.0)), m.hp])
	w.get_tree().quit()


static func print_stats(at: float) -> void:
	for cs in stats:
		var st: Dictionary = stats[cs]
		var keys := ["cuts", "hits", "whiffs", "kills", "parries", "blocks", "parried", "reads", "unread", "parry_tries", "counters", "feints", "lunges", "hops", "passes", "spins", "deflects", "guard_cuts", "chain0", "chain1", "chain2", "chain3", "chain4", "switches", "panics", "flails", "scrapes", "knife_rips", "leaps_met", "punishes", "openings_missed", "knocked", "dmg_dealt", "dmg_taken", "downed"]
		var parts := []
		for k in keys:
			if st.has(k):
				parts.append("%s %d" % [k, int(st[k])])
		LogBatch.out("MELEESTATS %.0f %s %s%s%s: %s" % [at, cs, st.get("class", ""), " " + String(st["style"]) if String(st.get("style", "")) != "" else "", " (hostile)" if st.get("hostile", false) else "", ", ".join(parts)])


func _say(s: String) -> void:
	if LOG:
		LogBatch.out("MELEE %.2f %s %s" % [_clock, w.callsign, s])


# --- the hostile's whole drive (Wingman.puppet) ---

func drives(_wm) -> bool:
	return w.alive


func drive(_wm, dt: float) -> void:
	if hostile:
		tick(dt)  # (team A in the simulator: Wingman.update ticks it, as the wing's)
	if not engaged:
		_engage_hostile()
	if engaged:
		move(dt)
	else:
		w.vel.x = move_toward(w.vel.x, 0.0, LEG_ACC * dt)
		w.vel.z = move_toward(w.vel.z, 0.0, LEG_ACC * dt)
		w.pos.x += w.vel.x * dt
		w.pos.z += w.vel.z * dt
	var ground := Terrain.height(w.pos.x, w.pos.z)
	vertical(dt, ground)
	w.noe = mode == "noe" and engaged and act != "down"
	var hv := Vector3(w.vel.x, 0, w.vel.z)
	if w.noe and hv.length() > 8.0:
		w.yaw = lerp_angle(w.yaw, atan2(-hv.x, -hv.z), minf(dt * 3.0, 1.0))
	var mo := w.model
	mo.stance = move_toward(mo.stance, 1.0 if w.noe else 0.0, dt * 2.5)
	mo.haf = 0.0
	mo.throttle = clampf(0.3 + hv.length() / 200.0, 0.0, 1.0) if w.agl > 0.5 or w.noe else 0.0
	var acc := (w.vel - w._prev_vel) / maxf(dt, 0.001) + Vector3(0, 11.0, 0)
	w._prev_vel = w.vel
	mo.thrust_dir = mo.thrust_dir.lerp(Basis(Vector3.UP, w.yaw).inverse() * acc / 30.0 if w.agl > 1.0 or w.noe else Vector3.ZERO, minf(dt * 4.0, 1.0))
	mo.grounded = not w.noe and w.agl < 1.0
	mo.sliding = mo.grounded and hv.length() > PilotMech.RUN_SPEED + 2.0  # (faster than a run on its feet: braced and skidding, as Wingman's and the player's)
	if mo.grounded:
		mo.stride += hv.length() * dt / 7.0
	w.position = w.pos
	w.rotation = Vector3(0, w.yaw, 0)
	if w._spin_t >= 0.0:
		w._spin_t += dt
		var f := clampf(w._spin_t / PilotMech.SPIN_T, 0.0, 1.0)
		w.rotation.y += w._spin_dir * TAU * (1.0 - cos(PI * f)) * 0.5
		if f >= 1.0:
			w._spin_t = -1.0
	pose(dt)


func _engage_hostile() -> void:
	if blade == "" or blade == "knife" or act == "down":
		return
	_find_foe()
	if not foe.is_empty():
		_engage(true)


# --- every tick (the wing's: from Wingman.update; the hostile's: drive) ---

## Timers, the look round, the reads. Wingman.update calls it every tick the machine is up.
func tick(dt: float) -> void:
	_clock += dt
	t += dt
	_spin_cd -= dt
	_knife_cd -= dt
	_mode_t += dt
	_kick = move_toward(_kick, 0.0, dt * 3.0)
	if w.downed or w.pinned or not w.alive or w.phase != "mech":
		if act != "" and act != "down" and act != "draw" and act != "sheathe":
			_go("")
		return
	if act == "down":
		if spar and t >= DOWN_T:
			hp = HOSTILE_HP
			_say("BACK UP")
			_go("")
		return
	_think -= dt
	if _think <= 0.0:
		_think = THINK
		_look()
	_read()
	if w.brace_id >= 0 and w.brace_kit == "sword" and drawn and act != "draw" and not g.committed():
		_guard_until = _clock + 0.4  # (THE BRACE, Wingman._brace_try: a Destroyer-class's charge met on the guard)
		if act != "guard":
			_go("guard", 0.2)
	_clingers(dt)
	_acts(dt)
	if (LOG or SUM) and all.size() > 0 and all[0] == self and _clock - _sum_t >= 10.0:
		_sum_t = _clock
		print_stats(_clock)
	if LOG and _clock - _log_t > 2.0:
		_log_t = _clock
		_say("state %s/%s foe %s v %s me v %s d %.0f hp %.0f fuel %.0f torso %.0f latched %d" % [mode, act, _foe_name(), _foe_vel().round(), w.vel.round(), _foe_d(), hp, w.propellant, float(w.parts["torso"]), w.latched])


## The wing's: should it fight with the blade, and what. (Hostiles: _engage_hostile.)
func _look() -> void:
	if not foe.is_empty():
		var fp := _foe_pos()
		var key := _foe_id()
		if key == _est_key and _clock > _est_t:
			_est_v = _est_v.lerp((fp - _est_p) / (_clock - _est_t), 0.5)
		elif key != _est_key:
			_est_v = Vector3.ZERO
		_est_key = key
		_est_p = fp
		_est_t = _clock
	if hostile or sim:
		if engaged:
			_find_foe()
			if foe.is_empty():
				_quiet += THINK
			else:
				_quiet = 0.0
			_think_mode()
		return
	var can: bool = blade == "sword" or blade == "dual"
	var fighting: bool = w._fight and w.panic == "" and not w.hold_fire and not (WeaponsOrder.hold and not forced) and w.story_post == Vector3.INF and not w.jump_lost \
		and (forced or w.get("order_mode") != "formation") \
		and (Terrain.interior == null or w._tn_left < 150.0) \
		and (w.get("doctrine") in [null, ""] or w.ammo_frac() < 0.02)  # (THE KILL DOCTRINE: no blade fight down in the herd unless dry)
	if not can or not fighting:
		if engaged:
			_disengage("no fight" if can else "no blade")
		return
	if not (g.busy() and _foe_alive()) and not g.on_prize():
		_find_foe()
	if foe.is_empty():
		_quiet += THINK
		if engaged and _quiet >= QUIT_T and not forced:
			_disengage("nothing near")
		return
	_quiet = 0.0
	if engaged and _gun_first():
		_disengage("a loaded gun in the other hand: the gun first")
		return
	if engaged and hand != 0 and not forced and gun_hand() and mode != "noe" and _foe_d() > HAND_OUT:
		_disengage("opened out: the gun")
		return
	if not engaged:
		if forced or _wants_blade():
			if _engage_at < 0.0:
				_engage_at = _clock + (_s("read") * 2.0 + randf_range(0.3, 1.0)) * float(w.sk.get("react", 1.0))  # (a beat, a human's)
			if _clock >= _engage_at and w.go_delay <= 0.0:
				_engage(false)
		return
	if g.on():
		g.look()
	_think_mode()


## Out of rounds, or something big on top of it and a liking for the blade (rolled once an encounter).
func _wants_blade() -> bool:
	if sim:
		return false  # (the simulator says when: SimBout's fly-bys and close cuts)
	if w.ammo_frac() < 0.02:
		return true
	if hand != 0:  # (it chose the blade in the hangar: nothing else to fight with; with a gun in the other hand it guns, _gun_first)
		return not gun_hand()
	if bool(w.get("blade_last_resort")):
		return false  # (the last resort only: Hotaru's cadets, the Lieutenant's word on melee)
	var big := _foe_big() and _foe_d() < (FORT_WANT_R if _foe_kind() == "fort" else WANT_R) and _foe_kind() != "destroyer"
	if not big:
		return false
	var key := _foe_id()
	if not _want_rolled.has(key):
		# (the pilot's own liking for the blade, its style "blade" 0..1: list item 36; else its ace style's, its class's)
		_want_rolled[key] = randf() < (w.style_blade if w.style_blade >= 0.0 else float(WANT.get(style, WANT.get(cls, 0.2))))
	return bool(_want_rolled[key])


func _engage(now: bool) -> void:
	engaged = true
	_engage_at = -1.0
	_mode_t = 0.0
	mode = ""
	_think_mode(true)
	if not drawn and act != "draw":
		_draw()
	_stat("engages")
	_say("ENGAGES %s with the blade (%s)%s" % [_foe_name(), mode, " at once" if now else ""])


func _disengage(why: String) -> void:
	engaged = false
	mode = ""
	_engage_at = -1.0
	_run.clear()
	_hop.clear()
	if hand != 0:
		if act != "" and act != "down":
			_go("")
		_say("BLADE IN HAND, GUN UP (%s)" % why)  # (hand-carried: nowhere to put it)
		return
	if drawn and act != "sheathe":
		_go("sheathe", SwordMoves.SHEATHE_LEN)
	_say("BLADES AWAY (%s)" % why)


## The BLADES / GUNS order to the AI flight (radio orders: taken up after the words, one by one: OrderPace).
static func order_blades(on: bool, what := "") -> void:
	var tk := OrderPace.issue(what if what != "" else ("BLADES" if on else "GUNS"))
	for x in Game.wing:
		if x is Wingman and x.melee != null and not x.melee.hostile:
			var m: MeleeAI = x.melee
			x.order(tk, func() -> void:
				m.forced = on
				if not on and m.engaged:
					m._disengage("GUNS order"))


# --- who it fights ---

func _find_foe() -> void:
	var best := {}
	var bs := INF
	var me := w.pos
	if hostile:
		if foe_pick != "wing" and Game.player != null and Game.player.alive and Game.player.phase == "mech" and not player_off:
			var d := _flat(Game.player.pos - me)
			bs = d
			best = {"k": "player"}
		if foe_pick != "me":
			for m in all:
				if m == self or m.hostile or not is_instance_valid(m) or not m.w.alive or m.w.phase != "mech" or m.sim_out:
					continue
				var d2 := _flat(m.w.pos - me)
				if d2 < bs:
					bs = d2
					best = {"k": "tsf", "m": m}
	else:
		for m in all:
			if m == self or not m.hostile or not is_instance_valid(m) or not m.w.alive or m.act == "down" or m.sim_out:
				continue
			var d3 := _flat(m.w.pos - me) - 60.0  # (a hostile TSF first: it's the one that fights back)
			if d3 < bs:
				bs = d3
				best = {"k": "tsf", "m": m}
		for r in Reaver.all:  # (THE REAVER: fought as a TSF is, but shot at a distance by whoever has a gun)
			if is_instance_valid(r) and not r.dead and not r.puppet and not r.show_off and not Wingman._rv_old and absf(r.pos.y - w.pos.y) < 25.0:
				var dr := _flat(r.pos - me) - 60.0
				if dr < bs and dr < FOE_R:
					bs = dr
					best = {"k": "reaver", "r": r}
		if "noe" in modes and w.propellant > FORT_FUEL:
			for f in FortClass.all:
				if not is_instance_valid(f) or f.dead or not f.awake or f.down:
					continue  # (down, slumped: the guns finish it)
				for li in 8:
					if f.severed & (1 << li):
						continue
					var d5 := _flat(f.knee_at(li) - me) - 40.0 * f._n_severed(-1 if li < 4 else 1) - 30.0  # (the side with most gone first: three bring it down)
					if d5 < bs:
						bs = d5
						best = {"k": "fort", "f": f, "li": li}
		var sw: Swarm = Game.swarm
		if sw != null:
			var poor := randf() < 1.0 - _s("tactics")
			for c in sw.near(me, FOE_R) + _tunnel_foes(me):
				if not bool(Swarm.balive(c)) or bool(Swarm.blatched(c)):
					continue
				var kind := String(Swarm.bkind(c))
				var d4 := _flat(Swarm.bpos(c) - me)
				# (a sensible pilot goes for what it can cut and what's on its mates: the big ones, never a
				# Destroyer-class head on; a poor one, whatever's nearest)
				if not poor:
					if kind == "grappler":
						d4 -= 25.0
					elif kind == "destroyer":
						d4 += 220.0
					elif kind == "laser":
						d4 -= 40.0
				if d4 < bs:
					bs = d4
					best = {"k": "beta", "c": c}
	if not best.is_empty() and not _same(best, foe):
		_range = _want_range_for(best) + randfn(0.0, _s("space"))
	foe = best


## The Hive's own it could walk up to and cut (TunnelSwarm): on a floor of its level, nothing but air between. Never a Destroyer-class.
const TUNNEL_R := 90.0
func _tunnel_foes(me: Vector3) -> Array:
	var out := []
	if TunnelSwarm.live == null:
		return out
	for c in TunnelSwarm.bodies(me, TUNNEL_R):
		if float(c["up"]) > 0.6 and c["kind"] != "destroyer" and c["kind"] != "laser" and absf(Swarm.bpos(c).y - me.y) < 12.0 \
				and out.size() < 24 and not TunnelSwarm.live.space.ray(me + Vector3(0, 8, 0), Swarm.bpos(c) + Vector3(0, 4, 0)).is_finite():
			out.append(c)
	return out


func _same(a: Dictionary, b: Dictionary) -> bool:
	if a.is_empty() or b.is_empty() or a["k"] != b["k"]:
		return false
	match String(a["k"]):
		"beta":
			return is_same(a["c"], b["c"]) or (a["c"].has("tun") and b["c"].has("tun") and int(a["c"]["tun"]) == int(b["c"]["tun"]))
		"tsf":
			return a["m"] == b["m"]
		"reaver":
			return is_same(a["r"], b["r"])
		"fort":
			return a["f"] == b["f"] and int(a["li"]) == int(b["li"])
	return true


func _foe_pos() -> Vector3:
	match String(foe.get("k", "")):
		"beta":
			if foe["c"].has("tun"):
				TunnelSwarm.renew(foe["c"])
			return Swarm.bpos(foe["c"])
		"tsf":
			return (foe["m"] as MeleeAI).w.pos
		"reaver":
			return foe["r"].pos if is_instance_valid(foe["r"]) else w.pos
		"player":
			return Game.player.pos
		"fort":
			return (foe["f"] as FortClass).knee_at(int(foe["li"]))
	return w.pos


func _foe_vel() -> Vector3:
	match String(foe.get("k", "")):
		"tsf":
			return (foe["m"] as MeleeAI).w.vel
		"reaver":
			return foe["r"].vel if is_instance_valid(foe["r"]) else Vector3.ZERO
		"player":
			return Game.player.vel
		"beta", "fort":
			return _est_v  # (the swarm keeps no velocity: measured off its place between looks)
	return Vector3.ZERO


func _foe_alive() -> bool:
	match String(foe.get("k", "")):
		"beta":
			if foe["c"].has("tun"):
				TunnelSwarm.renew(foe["c"])
			return bool(Swarm.balive(foe["c"]))
		"tsf":
			var m: MeleeAI = foe["m"]
			return is_instance_valid(m) and m.w.alive and m.w.phase == "mech" and m.act != "down"
		"reaver":
			return is_instance_valid(foe["r"]) and not foe["r"].dead
		"player":
			return Game.player != null and Game.player.alive and Game.player.phase == "mech"
		"fort":
			var f = foe["f"]
			return is_instance_valid(f) and not f.dead and not f.down and not (int(f.severed) & (1 << int(foe["li"])))
	return false


func _foe_kind() -> String:
	match String(foe.get("k", "")):
		"beta":
			return String(Swarm.bkind(foe["c"]))
		"fort":
			return "fort"
	return "tsf" if not foe.is_empty() else ""


static func _small(k: String) -> bool:
	return k == "tank" or k == "warrior" or k == "laser"


func _foe_big() -> bool:
	var k := _foe_kind()
	return k == "tsf" or k == "grappler" or k == "destroyer" or k == "fort"


func _foe_tall() -> bool:
	var k := _foe_kind()
	return k == "tsf" or k == "grappler" or k == "destroyer" or k == "fort"


func _foe_r() -> float:
	if foe.get("k", "") == "fort":
		return 1.5  # (the knee's ring: the blade's tip through it)
	if foe.get("k", "") == "beta":
		return float(Swarm.KINDS.get(String(Swarm.bkind(foe["c"])), {}).get("r", 3.0)) * 0.85
	return BODY_R


func _foe_id() -> String:
	match String(foe.get("k", "")):
		"beta":
			return "b%d" % int(foe["c"]["id"])
		"tsf":
			return "t%d" % (foe["m"] as MeleeAI).get_instance_id()
		"reaver":
			return "r%d" % int(foe["r"].net_id) if is_instance_valid(foe["r"]) else "r"
		"fort":
			return "f%d_%d" % [(foe["f"] as FortClass).net_id, int(foe["li"])]
	return "player"


func _foe_name() -> String:
	match String(foe.get("k", "")):
		"beta":
			return "%s#%d" % [Swarm.bkind(foe["c"]), int(foe["c"]["id"])]
		"tsf":
			return "TSF %s" % (foe["m"] as MeleeAI).w.callsign
		"reaver":
			return "THE REAVER"
		"player":
			return "PLAYER"
		"fort":
			return "FORT-CLASS knee %s" % FortClass.LEG_NAMES[int(foe["li"])]
	return "-"


func _foe_d() -> float:
	return _flat(_foe_pos() - w.pos) if not foe.is_empty() else INF


static func _flat(v: Vector3) -> float:
	return Vector2(v.x, v.z).length()


## The blade's reach from its middle (MechV3's tip, the arms' reach) plus the target's own size.
static func reach() -> float:
	return MechV3.blade_pt(MechV3.SWORD_TIP).y * MechV3.sword_scale + 3.0


func _want_range() -> float:
	return _want_range_for(foe)


func _want_range_for(f: Dictionary) -> float:
	var r := BODY_R
	if f.get("k", "") == "beta":
		r = float(Swarm.KINDS.get(String(Swarm.bkind(f["c"])), {}).get("r", 3.0)) * 0.85
	return reach() + r - 4.0


## Small live BETA round it (the crowd).
func _small_near(r: float) -> int:
	var sw: Swarm = Game.swarm
	if sw == null:
		return 0
	var n := 0
	for c in SwordCqb._about(w.pos, r):
		if bool(Swarm.balive(c)) and not bool(Swarm.blatched(c)) and (Swarm.bkind(c) == "tank" or Swarm.bkind(c) == "warrior"):
			n += 1
	return n


# --- the tactics ---

## Which way to fight it now (foot / noe / boost), the sensible way or (a poor pilot) not.
func _think_mode(fresh := false) -> void:
	if foe.is_empty() or act == "down":
		return
	if not fresh and _mode_t < MODE_MIN and not _emergency():
		return
	var want := _sensible()
	if _mode_t > MODE_MIN * 2.0 and randf() < (1.0 - _s("tactics")) * THINK / 4.0:
		want = String(modes[randi() % modes.size()])  # (a muddle: charging in on foot into the crowd, flying past what it should stand and cut)
	if Terrain.interior != null:
		want = "foot"  # (under a roof, walls all round: no drive-bys, no jumps)
	if not want in modes and Terrain.interior == null:
		want = "foot" if "foot" in modes else String(modes[0])
	if want == mode:
		return
	if mode == "boost" and not _hop.is_empty():
		return  # (in the air: it lands first)
	_set_mode(want)


func _emergency() -> bool:
	return _small_near(CROWD_R) >= CROWD_N or w.latched >= 2 or w.propellant < 8.0 and mode != "foot"


func _sensible() -> String:
	var d := _foe_d()
	var fuel := w.propellant
	var kind := _foe_kind()
	var crowd := _small_near(CROWD_R)
	var hurt := float(w.parts["torso"]) / PilotMech.PART_MAX["torso"] < 0.35
	if fuel < 10.0 or w.flamed_out:
		return "foot"
	if g.on():
		var gm := g.mode_for(d, fuel)
		if gm != "":
			return gm
	if mode == "foot" and (crowd >= CROWD_N or w.latched >= 2) and fuel > 15.0:
		return "boost"  # (no place to stand: up and out)
	if kind == "destroyer" or kind == "fort":
		return "noe"  # (never stood in front of: from the flank, at speed; a Fort-class's knees: only the drive-by)
	var away := -_foe_vel().dot((_foe_pos() - w.pos).normalized() * -1.0) if d > 1.0 else 0.0
	if away > RUN * 0.75 and d > _range + 20.0 and fuel > 15.0:
		return "noe"  # (it's running off faster than the legs go: after it on the units, the drive-by)
	if kind == "laser" or (kind == "tank" or kind == "warrior") and crowd >= 3:
		return "noe" if fuel > 20.0 else "foot"
	if kind == "tsf":
		var fm: String = (foe["m"] as MeleeAI).mode if foe["k"] == "tsf" else "foot" if foe["k"] == "reaver" else ("noe" if Game.player.noe else "foot")
		if hurt and fuel > 25.0:
			return "noe"  # (beaten on the ground: hit and run)
		if fm == "noe" and d < 160.0:
			return "foot"  # (it's coming past: stand and meet it)
		if d > 220.0:
			return "noe" if fuel > 25.0 else "foot"
		if d > _range + 25.0 and d < 170.0 and fuel > 20.0 and _clock - _hop_at > 4.0:
			return "boost"
		return "foot"
	if kind == "grappler":
		if d > 200.0 and fuel > 25.0:
			return "noe"
		if d > _range + 30.0 and d < 150.0 and fuel > 20.0 and _clock - _hop_at > 4.0:
			return "boost"
		return "foot"
	return "foot"


func _set_mode(m: String) -> void:
	_say("MODE %s -> %s (%s at %.0f m, fuel %.0f, crowd %d)" % [mode, m, _foe_name(), _foe_d(), w.propellant, _small_near(CROWD_R)])
	if mode != "":
		_stat("switches")
	mode = m
	_mode_t = 0.0
	_run.clear()
	_hop.clear()
	if m == "boost":
		_start_hop()


# --- reading what's coming ---

## The next blow on it: [id, seconds to it, its kind ("tsf_sword", "grappler", "grappler_slam"...)] or [].
func _threat() -> Array:
	if not Reaver.all.is_empty() and not hostile:
		var rb := Reaver.incoming(w)
		if not rb.is_empty():
			return rb
	match String(foe.get("k", "")):
		"tsf":
			var m: MeleeAI = foe["m"]
			var hit_t := SwordMoves.SLASH_CUT.x * SwordMoves.SLASH_LEN
			if (m.act == "slash" or m.act == "lunge" or m.act == "flail") and m._foe_is(self):
				return [m.get_instance_id() * 1000 + m._atk_n, hit_t - m.t, "tsf_sword"]
			if m.act == "ready" and m._foe_is(self):
				return [m.get_instance_id() * 1000 + m._atk_n, m._len - m.t + hit_t, "tsf_sword"]  # (the wind-up seen: the longer the tell, the more time to meet it)
			if m.mode == "noe" and m.engaged and m._foe_is(self):
				var to := w.pos - m.w.pos
				var cv := -m.w.vel.dot(to.normalized()) if to.length() > 1.0 else 0.0
				if cv < -20.0 and _flat(to) < 160.0:
					return [m.get_instance_id() * 8 + 7 + int(m._run.get("n", 0)) * 64, _flat(to) / -cv, "tsf_sword"]
		"player":
			var c = Game.sword
			if c != null and c.drawn and c.act == "slash":
				return [1000000 + int(c.seq), (SwordMoves.SLASH_CUT.x - float(c.u)) * SwordMoves.SLASH_LEN, "tsf_sword"]
			if c != null and c.drawn and c.act == "ready":
				return [2000000 + int(c.seq), 0.6, "tsf_ready"]  # (your wind-up seen: when it comes is yours, so the guard, never a parry, till it does)
	var sw: Swarm = Game.swarm
	if sw != null:
		var pc: Dictionary = g.pouncer
		if g.wary() and pc.has("swing") and pc["swing"]["p"] == w and int(pc["swing"]["a"]) == Swarm.ATK_POUNCE and float(pc["swing"]["t"]) < Swarm.G_POUNCE_T:
			_threat_from = Swarm.bpos(pc)
			return [int(pc["id"]) * 4 + Swarm.ATK_POUNCE, Swarm.G_POUNCE_T - float(pc["swing"]["t"]), "grappler_pounce"]
		for c in sw.near(w.pos, 40.0) + TunnelSwarm.grapplers(w.pos, 40.0):
			if Swarm.bkind(c) != "grappler" or not c.has("swing"):
				continue
			var s: Dictionary = c["swing"]
			if s["p"] != w:
				continue
			var a := int(s["a"])
			var stt := Swarm.swing_t(a)
			var at := stt.x + stt.y * 0.5
			if a == Swarm.ATK_DASH:
				at += Swarm.G_DASH_T
			elif a == Swarm.ATK_POUNCE:
				at = Swarm.G_POUNCE_T  # (it comes down on it then)
			_threat_from = Swarm.bpos(c)
			if a == Swarm.ATK_POUNCE and g.wary():
				return [int(c["id"]) * 4 + a, at - float(s["t"]), "grappler_pounce"]
			return [int(c["id"]) * 4 + a, at - float(s["t"]), "grappler_slam" if a == Swarm.ATK_SLAM else "grappler"]
	return []


func _foe_is(m: MeleeAI) -> bool:
	return foe.get("k", "") == "tsf" and foe["m"] == m


## A blow seen coming: read (or not, sk.read_p), after sk.read s, parried, blocked or stepped out of.
func _read() -> void:
	if not drawn or act == "draw" or act == "sheathe" or _panic_t > 0.0:
		return
	var th := _threat()
	if th.is_empty():
		return
	var id := int(th[0])
	if id != _threat_id:
		_threat_id = id
		_react_at = -1.0
		if randf() < _s("read_p"):
			_react_at = _clock + maxf(0.04, _s("read") * randf_range(0.75, 1.3))
			_impact_at = _clock + float(th[1])
			var r := randf()
			var slam := String(th[2]) == "grappler_slam"
			if String(th[2]) == "tsf_ready":
				_react_how = "guard"
			elif String(th[2]) == "grappler_pounce":
				_react_how = "dodge"  # (no guard and no parry stops a leap: out from under it)
			elif slam and g.wary() and (w.brace_id >= 0 or r >= _s("parry")):
				_react_how = "dodge"  # (set for a charge or not: a guard doesn't hold a slam)
			elif r < _s("parry"):
				_react_how = "parry"
			elif slam and randf() < _s("tactics"):
				_react_how = "dodge"  # (the slam: out of the way, it knocks you down through a guard)
			else:
				_react_how = "guard"
			_stat("reads")
		else:
			_stat("unread")
	if _react_at < 0.0 or _clock < _react_at:
		return
	_impact_at = _clock + float(th[1])  # (kept up to date: a lunge's, a pass's closing)
	var left := _impact_at - _clock
	var busy := act == "slash" or act == "lunge" or act == "arc" or act == "scrape" or act == "stagger" or act == "knife" or act == "flail" or g.committed()
	if busy:
		return  # (committed: it eats it)
	match _react_how:
		"parry":
			var want := PARRY_AIM + randfn(0.0, _s("timing"))
			if left <= want and left > -0.1:
				_react_at = -1.0
				_go("parry", SwordMoves.PARRY_LEN)
				_stat("parry_tries")
		"guard":
			if left < 0.55:
				_react_at = -1.0
				_guard_until = _clock + left + 0.35 + randf() * 0.3
				if act != "guard":
					_go("guard", 0.2)
				_stat("guards")
		"dodge":
			if left < 0.5 + _s("timing") and g.wary() and String(th[2]).begins_with("grappler"):
				_react_at = -1.0
				if w._quick_out(_threat_from):
					_guard_until = _clock
					_stat("dodges")
			elif left < 0.5 + _s("timing"):
				_react_at = -1.0
				var away := w.pos - _foe_pos()
				away.y = 0.0
				var side := Basis(Vector3.UP, w.yaw).x * (1.0 if randf() < 0.5 else -1.0)
				w.vel += (away.normalized() * 0.6 + side).normalized() * 40.0 * maxf(w._thrust(), 0.3)
				w.propellant = maxf(w.propellant - LUNGE_FUEL, 0.0)
				_stat("dodges")


# --- the acts ---

func _go(a: String, length := 0.3) -> void:
	act = a
	t = 0.0
	_len = maxf(length, 0.05)
	_seq = (_seq + 1) % 8
	_hits.clear()
	_prev = PackedVector3Array()
	_prev2 = PackedVector3Array()


func _draw() -> void:
	var mo := w.model
	if blade == "dual":
		MechV3.hold_sword(mo, true, false)
		MechV3.hold_sword2(mo, true)
		mo.sword_one_hand = true
		mo._hands_state()
	else:
		MechV3.hold_sword(mo, true, true)
	drawn = true
	_go("draw", SwordMoves.DRAW_LEN * _s("draw"))
	_sfx("sword_draw", -6.0)


func _acts(dt: float) -> void:
	if _panic_t > 0.0:
		_panic_t -= dt
	match act:
		"draw":
			if t >= _len:
				_go("")
				_next = randf_range(0.3, 0.8) * float(sk["tempo"][0])
		"sheathe":
			if t >= _len:
				var mo := w.model
				MechV3.hold_sword(mo, false)
				if mo.sword2_held:
					MechV3.hold_sword2(mo, false)
				mo.sword_one_hand = false
				mo._hands_state()
				drawn = false
				_go("")
		"ready":
			if t >= _len:
				if _feint and randf() < 0.7:
					_feint = false
					_stat("feints")
					_go("")
					_atk_n += 1
					_next = randf_range(0.08, 0.2)  # (the feint drawn: back to the guard, then the real one)
				else:
					_cut()
		"slash", "lunge":
			if t >= _len:
				_stat("cuts")
				if not _landed():
					_stat("whiffs")
				_go("")
				_next = randf_range(float(sk["tempo"][0]), float(sk["tempo"][1]))
		"parry":
			if t >= _len:
				_go("guard", 0.2) if _guard_until > _clock else _go("")
		"guard":
			if (_clock >= _guard_until or _opening() > 0.3) and t > 0.2:
				_go("")
		"stagger", "arc", "scrape":
			if act == "scrape" and t >= _len * SwordCqb.SCRAPE_KILL and _scrape_k >= 0:
				_scrape_kill()
			if t >= _len:
				_go("")
				_next = maxf(_next, randf_range(0.3, 0.8))
		"flail":
			if t >= _len:
				_go("")
		"knife":
			_knife_tick()
		"ground":
			g.tick(dt)
	if drawn and not engaged and act == "" and _gun_first():
		_guard_cut(dt)
		return
	if not drawn or not engaged or act != "":
		return
	# The guard: the next attack, when its tempo says (spacing first).
	_next -= dt
	_panic_check(dt)
	if _panic_t > 0.0:
		if _panic_how == "flail" and act == "":
			cut_r = [0.0, 62.0, -62.0, 180.0][randi() % 4]
			_atk_n += 1
			_go("flail", SwordMoves.SLASH_LEN * 0.9)
			_stat("flails")
		return
	if mode != "foot" or foe.is_empty():
		return
	var d := _foe_d()
	if not g.on() and _spin_cd <= 0.0 and _small_near(SPIN_R) >= SPIN_SMALL and randf() < _s("tactics"):
		_spin()
		return
	if w.brace_id >= 0:
		return
	if _punish(d):
		return
	if g.on():
		g.attack(dt)
		return
	if _next > 0.0:
		return
	if _outside() and d > _range + 2.0:
		return  # (waiting outside its reach for an opening: no lunge into its claws)
	var reach_ok := d < _range + 2.0
	var whiff := d < _range + 4.0 + _s("space") * 2.0 and randf() < _s("whiff") * THINK  # (it misjudges the distance: swings from a little out of reach)
	if not reach_ok and not whiff:
		if d < _range + 24.0 and d > _range + 5.0 and randf() < _s("lunge") * 0.5 and w.propellant > 5.0:
			_lunge()
		return
	_next = 0.3
	if _small(_foe_kind()) and d < 14.0 and _spin_cd <= 0.0 and randf() < _s("tactics"):
		_spin()  # (something small at the feet: the low spin reaches it, a chop doesn't)
		return
	_start_cut(false)


## THE GUNNER'S SWORD (the Developer 2026-11-27: "keep him gunning the sword is more for if stuff gets close he can
## kill it / sword keeps grapplers off etc"): not in the blade's fight (Wingman moves and shoots as a gun pilot), a
## BETA that has got within the blade's reach of it (_want_range_for + GUARD_PAD: the cut without a lunge) is cut
## from where it stands: ahead of the nose a quick cut, off to the side or behind (or small ones at the feet) the
## spin. Never a Destroyer-class (its front: the guns, the dash aside). At its tempo (sk.tempo, _next).
func _guard_cut(dt: float) -> void:
	_next -= dt
	if _next > 0.0:
		return
	_next = GUARD_LOOK
	var sw: Swarm = Game.swarm
	if sw == null or w.noe or w.agl > (4.0 if Ground.off or g.green_gunner() else Ground.GUARD_AGL) or w.panic == "escape" or w._spin_t >= 0.0:
		return
	# (Ground.green_gunner: a ROOKIE with rounds left has the quick cut on the move, as it was)
	if not Ground.off and MechModel.is_v3(w.model.style) and not g.green_gunner():
		if w._hd_k >= 0 or w._dz_dash > 0.0 or w.brace_id >= 0 or w.latched >= 3 or randf() > _s("tactics"):
			return
		var gp := g.guard_pick()
		if gp.is_empty():
			return
		foe = gp
		g.look()
		_stat("guard_cuts")
		_say("GUARD CUT: %s at %.0f m, %d round it" % [_foe_name(), _foe_d(), g.n_round])
		if g.n_round >= Ground.ROUND_N and g.n_back >= 1 and _spin_cd <= 0.0:
			g.spin()
		else:
			g.cut(mini(g.chain_n(), Ground.GUARD_LINKS))
		return
	var best := {}
	var bd := INF
	for c in SwordCqb._about(w.pos, reach() + 14.0):
		if not bool(Swarm.balive(c)) or bool(Swarm.blatched(c)) or String(Swarm.bkind(c)) == "destroyer":
			continue
		var f := {"k": "beta", "c": c}
		var d := _flat(Swarm.bpos(c) - w.pos)
		if d > _want_range_for(f) + GUARD_PAD or absf(Swarm.bpos(c).y - w.pos.y) > 12.0:
			continue
		if String(Swarm.bkind(c)) == "grappler":
			d -= 10.0  # (the one that clubs it down first)
		if d < bd:
			bd = d
			best = f
	if best.is_empty():
		return
	foe = best
	var to := _foe_pos() - w.pos
	var off := absf(wrapf(atan2(-to.x, -to.z) - w.yaw, -PI, PI))
	var small := _small(_foe_kind()) and _foe_d() < 14.0
	if off > GUARD_ARC or small and _small_near(SPIN_R) >= 2:
		if _spin_cd <= 0.0:
			_stat("guard_cuts")
			_say("GUARD SPIN: %s at %.0f m, %.0f deg off the nose" % [_foe_name(), _foe_d(), rad_to_deg(off)])
			_spin()
		return
	_stat("guard_cuts")
	_say("GUARD CUT: %s at %.0f m" % [_foe_name(), _foe_d()])
	_start_cut(true)


## PUNISHING OPENINGS (2026-10-18: the ace against Grapplers only parried and jumped): what it's fighting
## left open (_opening: parried and reeling, a slam's clubs in the dirt, a swipe's recovery, a TSF staggered
## or still following through) is seen after its read time, if its skill sees it at all (read_p x tactics, once
## an opening): in reach it cuts at once (a short tell), short of it the boosted lunge in. True: it went.
func _punish(d: float) -> bool:
	var left := _opening()
	if left <= 0.0:
		_open_seen = -1.0
		return false
	var oid := _open_id()
	if oid != _open_id_was:
		_open_id_was = oid
		_open_go = randf() < _s("read_p") * _s("tactics")
		_open_seen = _clock + _s("read") * randf_range(0.7, 1.3)
		if not _open_go:
			_stat("openings_missed")
	if not _open_go or _clock < _open_seen:
		return false
	var cut_t := SwordMoves.SLASH_CUT.x * SwordMoves.SLASH_LEN
	if d < _range + 2.0:
		if left < cut_t * 0.6:
			return false  # (too late: it'd be back before the blade got there)
		_open_go = false
		_stat("punishes")
		_say("PUNISHES %s (open %.2f s, %.0f m)" % [_foe_name(), left, d])
		_start_cut(true)
		return true
	if d < _range + 24.0 and w.propellant > 5.0 and left > LUNGE_T * 0.6 + cut_t * 0.5 and _lunge_t <= 0.0:
		_open_go = false
		_stat("punishes")
		_say("PUNISHES %s with a lunge (open %.2f s, %.0f m)" % [_foe_name(), left, d])
		_lunge()
		return true
	return false


## Seconds the thing it fights stays open to a cut (0: not open).
func _opening() -> float:
	match String(foe.get("k", "")):
		"beta":
			var c: Dictionary = foe["c"]
			if not bool(Swarm.balive(c)):
				return 0.0
			var sw: Swarm = Game.swarm
			if sw != null and (Swarm.bpst(c) != null):
				var st := fposmod(float(Swarm.bpst(c)) - sw._bt, Swarm.BT_WRAP)
				if st < Swarm.BT_WRAP * 0.5:
					return st  # (parried: reeling)
			if c.has("swing"):
				var sg: Dictionary = c["swing"]
				var st2 := float(sg["t"])
				var a := int(sg["a"])
				if a == Swarm.ATK_SLAM:
					if bool(sg.get("miss", false)):
						return Swarm.SLAM_MISS_END - st2  # (the clubs in the dirt: the long one)
					if st2 > Swarm.SLAM_WINDUP + Swarm.SLAM_STRIKE:
						return Swarm.SLAM_END - st2
				elif st2 > Swarm.SWIPE_WINDUP + Swarm.SWIPE_STRIKE + (Swarm.G_DASH_T if a == Swarm.ATK_DASH else 0.0):
					return Swarm.SWIPE_END + (Swarm.G_DASH_T if a == Swarm.ATK_DASH else 0.0) - st2
		"tsf":
			var m: MeleeAI = foe["m"]
			if m.act == "stagger" or m.act == "down":
				return m._len - m.t
			if (m.act == "slash" or m.act == "lunge" or m.act == "flail") and m.t / m._len > SwordMoves.SLASH_CUT.y + 0.06:
				return m._len - m.t  # (following through: the recovery)
		"reaver":
			return foe["r"].opening() if is_instance_valid(foe["r"]) else 0.0
	return 0.0


func _open_id() -> String:
	match String(foe.get("k", "")):
		"beta":
			var c: Dictionary = foe["c"]
			return "b%d/%s/%d" % [int(c["id"]), str(Swarm.bpst(c) if Swarm.bpst(c) != null else ""), (c["swing"]["mi"] as Object).get_instance_id() if c.has("swing") else 0]
		"tsf":
			var m: MeleeAI = foe["m"]
			return "t%d/%d/%s" % [m.get_instance_id(), m._atk_n, m.act]
		"reaver":
			return "r%d/%s" % [int(foe["r"].stats["tells"]), foe["r"].action] if is_instance_valid(foe["r"]) else ""
	return ""


## A skilled pilot keeps OUTSIDE a Grappler-class's reach (its claws out-reach the blade by half again) and goes
## in on its openings; a poor one stands inside it, at its own blade's length, and gets clubbed.
func _outside() -> bool:
	return _foe_kind() == "grappler" and _s("tactics") >= 0.7 and _opening() <= 0.0


func _hold_d() -> float:
	return maxf(_range, Swarm.SWIPE_REACH + 3.0 + _s("space")) if _outside() else _range


## A cut chosen and wound up (the ready: its tell, sk.tell long), or straight in (a counter).
func _start_cut(counter: bool) -> void:
	if g.on():
		if counter:
			_stat("counters")
		g.cut(g.chain_n())
		return
	var vary := _s("vary")
	cut_r = 0.0
	if randf() < vary:
		cut_r = [62.0, -62.0, 180.0, 0.0][randi() % 4]
	if _foe_kind() == "tank" or _foe_kind() == "warrior" or _foe_kind() == "laser":
		cut_r = 0.0  # (down on something small: only the chop reaches it)
	_feint = not counter and randf() < _s("feint")
	_atk_n += 1
	var tell := _s("tell") * randf_range(0.8, 1.25)
	if counter:
		tell = randf_range(0.08, 0.16)
		_stat("counters")
	_go("ready", tell)


func _cut() -> void:
	_go("slash", SwordMoves.SLASH_LEN * clampf(_s("recover"), 0.8, 1.8))
	_sfx("sword_swing", -4.0)


func _landed() -> bool:
	return not _hits.is_empty()


func _lunge() -> void:
	var to := _foe_pos() - w.pos
	to.y = 0.0
	_lunge_dir = to.normalized()
	_lunge_t = LUNGE_T
	_atk_n += 1
	cut_r = 180.0  # (the boosted thrust)
	w.propellant = maxf(w.propellant - LUNGE_FUEL * (Game.player.burn_scale if Game.player != null else 1.0), 0.0)
	_go("lunge", SwordMoves.SLASH_LEN)
	_stat("lunges")
	_say("LUNGE at %s from %.0f m" % [_foe_name(), _foe_d()])


func _spin() -> void:
	if g.on() and w.agl < 2.5:
		g.spin()
		return
	_spin_cd = SPIN_CD / maxf(_s("tactics"), 0.3)
	w._spin_t = 0.0
	w._spin_dir = 1.0 if randf() < 0.5 else -1.0
	_go("arc", PilotMech.SPIN_T)
	_stat("spins")


## Panic (a rookie, sk.panic a second under pressure): wild swings, or it bolts.
func _panic_check(dt: float) -> void:
	if _panic_t > 0.0 or _s("panic") <= 0.0 or foe.is_empty():
		return
	var press := 0.0
	if _foe_d() < 30.0:
		press += 0.5
	if w.latched > 0:
		press += 0.6
	if float(w.parts["torso"]) / PilotMech.PART_MAX["torso"] < 0.6:
		press += 0.4
	if not _threat().is_empty():
		press += 0.5
	if randf() < _s("panic") * press * dt:
		_panic_t = randf_range(1.5, 3.0)
		_panic_how = "flail" if randf() < 0.55 else "bolt"
		w.stress += 15.0
		_stat("panics")
		_say("PANIC (%s)" % _panic_how)
		if _panic_how == "bolt" and w.propellant > 5.0 and "boost" in modes:
			_set_mode("boost")
			_hop["away"] = true


# --- moving ---

## The machine's way across the ground (or the air) this tick: the mode's. Wingman._move_fight's place.
func move(dt: float) -> void:
	if w._dz_step(dt):
		return  # (dashing out of a Destroyer-class's charge: first)
	if foe.is_empty() or not _foe_alive():
		_find_foe()
	match mode:
		"noe":
			_move_noe(dt)
		"boost":
			_move_hop(dt)
		_:
			if g.on() and _lunge_t <= 0.0:
				g.move(dt)
			else:
				_move_foot(dt)
	w.pos.x += w.vel.x * dt
	w.pos.z += w.vel.z * dt


func _move_foot(dt: float) -> void:
	var to := _foe_pos() - w.pos
	to.y = 0.0
	var d := to.length()
	var dir := to / maxf(d, 0.1)
	var want := Vector3.ZERO
	if _lunge_t > 0.0:
		_lunge_t -= dt
		w.vel.x = _lunge_dir.x * LUNGE_V
		w.vel.z = _lunge_dir.z * LUNGE_V
		_face(dir, dt, 3.0)
		return
	if act == "down":
		want = Vector3.ZERO
	elif _panic_t > 0.0 and _panic_how == "bolt":
		want = -dir * RUN
	elif not foe.is_empty():
		var gap := d - _hold_d()
		if gap > 2.0:
			want = dir * clampf(gap * 0.9, 2.0, RUN if gap > 30.0 else WALK)
		elif gap < -3.0:
			want = -dir * clampf(-gap, 2.0, WALK)  # (too close: a step back to the blade's length)
		else:
			var side := Vector3(-dir.z, 0, dir.x)
			want = side * sin(_clock * 0.8 + w.slot) * 2.5 * (0.5 + _s("vary"))  # (circling a little)
		if act == "slash" and t / _len > SwordMoves.SLASH_HOLD and t / _len < SwordMoves.SLASH_CUT.y:
			want += dir * SwordCqb.STEP_IN_V  # (the heavy cut's step in)
		if act == "stagger":
			want = -dir * 3.0 * maxf(0.0, 1.0 - t * 2.0)
	var hv := Vector3(w.vel.x, 0, w.vel.z)
	var acc := LEG_ACC * (1.0 if w.agl < 1.0 else 0.3)
	if w.agl < 1.0 and hv.length() > RUN * 1.2:
		acc = SKID_ACC  # (shoved or jinked faster than it runs: the feet dig in and it skids to a stop)
	var dv := (want - hv).limit_length(acc * dt)
	w.vel.x += dv.x
	w.vel.z += dv.z
	if act != "arc":
		_face(dir, dt, 1.0)


func _face(dir: Vector3, dt: float, k: float) -> void:
	if dir.length_squared() < 0.01:
		return
	var face := atan2(-dir.x, -dir.z)
	var rate := (1.3 + 1.5 * _s("tactics")) * k
	w.yaw = w.yaw + clampf(wrapf(face - w.yaw, -PI, PI), -rate * dt, rate * dt)


## The drive-by: lined up to pass it close on the braced side, flat out, on past, round and again.
func _move_noe(dt: float) -> void:
	var fp := _foe_pos()
	var to := fp - w.pos
	to.y = 0.0
	var d := to.length()
	var hv := Vector3(w.vel.x, 0, w.vel.z)
	if _foe_kind() == "fort" and w._fort_run != Vector3.ZERO and (d > FORT_COMMIT or bool(_run.get("passed", true))):
		# (the stinger read coming at it, Wingman._fort_dodge: off the pass, flat out square across its line - NOE speed
		# out-runs its aim; the knee within FORT_COMMIT: committed, the cut and pray)
		var dv0 := (w._fort_run * FORT_PASS_V - hv).limit_length(NOE_ACC * 2.0 * dt)
		w.vel.x += dv0.x
		w.vel.z += dv0.z
		if not _run.is_empty() and not bool(_run["passed"]):
			_say("BREAKS OFF the pass on %s: the stinger" % _foe_name())
			_run["passed"] = true
		return
	if (_run.is_empty() or bool(_run["passed"]) and d > PASS_OUT) and _fort_hold(dt):
		return
	if _run.is_empty() or bool(_run["passed"]) and d > PASS_OUT:
		var dir := to / maxf(d, 0.1)
		var tall := _foe_tall()
		var off := (_foe_r() + 4.5 if tall else 1.0) + randfn(0.0, _s("pass_err"))
		_run = {"dir": dir, "off": off, "passed": false, "n": int(_run.get("n", 0)) + 1, "tall": tall, "cut": false,
			"dy": randfn(0.0, _s("pass_err") * 0.5)}  # (a Fort-class's knee: the pass's height off it too)
		_brace = SwordMoves.BRACE_UP if tall else 0
		_hits.clear()
		_prev = PackedVector3Array()
		_stat("passes")
	var rd: Vector3 = _run["dir"]
	var right := Vector3(-rd.z, 0, rd.x)
	if not bool(_run["passed"]):
		var tti := d / maxf(hv.length(), 30.0)
		var aim := fp + _foe_vel() * clampf(tti, 0.0, 2.0) * Vector3(1, 0, 1) - right * float(_run["off"])
		var want := (aim - w.pos)
		want.y = 0.0
		var v := want.normalized() * (FORT_PASS_V if _foe_kind() == "fort" else NOE_V) * (0.85 + 0.15 * _s("tactics"))
		var dv := (v - hv).limit_length(NOE_ACC * dt)
		w.vel.x += dv.x
		w.vel.z += dv.z
		if to.dot(hv) < 0.0 and d < 60.0:
			_run["passed"] = true
	else:
		# (on out, then round in a wide turn back toward it)
		var pv := FORT_PASS_V if _foe_kind() == "fort" else NOE_V
		var v2 := hv.normalized() * pv if d < PASS_OUT * 0.7 else to.normalized() * pv
		if _foe_kind() == "fort" and _s("tactics") >= FORT_TACTICS and d < PASS_OUT:
			# (on out of its front arc: away from its heading's line and back, never on round in front of it)
			var f: FortClass = foe["f"]
			var fwd := Basis(Vector3.UP, f.yaw) * Vector3.FORWARD
			var off := Vector3(w.pos.x - f.pos.x, 0, w.pos.z - f.pos.z)
			var outw := (off - fwd * fwd.dot(off)).normalized()
			v2 = (outw - fwd * 0.7).normalized() * pv
		var dv2 := (v2 - hv).limit_length(NOE_ACC * dt)
		w.vel.x += dv2.x
		w.vel.z += dv2.z


## A Fort-class's knee and a pilot who waits for its moment: out of the stinger's reach until it's busy (true: holding).
func _fort_hold(dt: float) -> bool:
	if _foe_kind() != "fort" or _s("tactics") < FORT_TACTICS:
		return false
	var f: FortClass = foe["f"]
	var busy: bool = (f.state in ["hold", "impale", "retract", "coil", "slap", "acid"]) \
		or (f.state in ["aim", "strike"] and not is_same(f.target, w) and (f.state == "strike" or f.st >= FortClass.LOCK_T)) \
		or (f.state == "walk" and f.cool > FORT_COOL_OK)
	_fort_wait += dt
	if busy or _fort_wait >= FORT_WAIT + FORT_BAIT_MAX:
		if _fort_wait > 0.5:
			_say("GOES IN on %s (%s, waited %.1f s)" % [_foe_name(), f.state if busy else "nothing drawn", _fort_wait])
		_fort_wait = 0.0
		return false
	var spot := FortClass.safe_spot(w.pos, FORT_HOLD_PAD)
	if _fort_wait >= FORT_WAIT:
		# (the bait: just inside its reach, straight in from where it waits)
		var r := f.root()
		var out := Vector3(spot.x - r.x, 0, spot.z - r.z).normalized()
		spot = Vector3(r.x, 0, r.z) + out * (FortClass.R_MAX - FORT_BAIT_IN)
		if not f.covers(spot + FortClass.TORSO):
			spot = Vector3(r.x, 0, r.z) + Basis(Vector3.UP, f.yaw) * Vector3.FORWARD * (FortClass.R_MAX - FORT_BAIT_IN)
		if _fort_wait - dt < FORT_WAIT:
			_say("BAITS %s's stinger" % _foe_name())
	var to := spot - w.pos
	to.y = 0.0
	var want := to.normalized() * minf(to.length() * 1.5, FORT_PASS_V) if to.length() > 5.0 else Vector3.ZERO
	var hv := Vector3(w.vel.x, 0, w.vel.z)
	var dv := (want - hv).limit_length(NOE_ACC * 1.5 * dt)
	w.vel.x += dv.x
	w.vel.z += dv.z
	_run.clear()
	return true


## A jump: into an overhead cut as it lands (closing), or back out (opening).
func _start_hop() -> void:
	if w.propellant < 6.0:
		mode = "foot"
		return
	var to := _foe_pos() - w.pos
	to.y = 0.0
	var d := to.length()
	var away := d < _range + 20.0 or _small_near(CROWD_R) >= CROWD_N or w.latched >= 2 or g.on()
	var vy := HOP_VY * (0.85 if away else 1.0)
	var tf := 2.0 * vy / HOP_G
	var hs: float
	var dir: Vector3
	if away:
		dir = -to.normalized() if d > 0.1 else Basis(Vector3.UP, w.yaw).z
		dir = (dir + Basis(Vector3.UP, w.yaw).x * randf_range(-0.6, 0.6)).normalized()
		hs = randf_range(28.0, 40.0)
		if g.on() and g.way_out != Vector3.ZERO:
			dir = g.way_out  # (the open side)
			var bo: Array = g.break_out()
			if not bo.is_empty():
				dir = bo[0]
				hs = bo[1]
				vy = bo[2]
				tf = 2.0 * vy / HOP_G
				w.propellant = maxf(w.propellant - g.OUT_FUEL * (Game.player.burn_scale if Game.player != null else 1.0), 0.0)
				_stat("outs")
			elif g.stays():
				mode = "foot"  # (nowhere to go that isn't through something: the blade, and another look in a moment)
				_hop_at = _clock - 1.7
				return
	else:
		dir = to / maxf(d, 0.1)
		var lead := _foe_vel() * tf * 0.6
		var land := _foe_pos() + Vector3(lead.x, 0, lead.z) - dir * _range
		var gap := _flat(land - w.pos) + randfn(0.0, _s("space") * 2.0)
		hs = clampf(gap / tf, 12.0, 60.0)
	w.vel = Vector3(dir.x * hs, vy, dir.z * hs)
	w.agl = maxf(w.agl, 0.6)
	w.propellant = maxf(w.propellant - HOP_FUEL * (Game.player.burn_scale if Game.player != null else 1.0), 0.0)
	_hop = {"away": away, "tf": tf, "t": 0.0, "cut": away}
	_hop_at = _clock
	g._hold = 0.0
	g._back = -INF
	g._look_t = 0.0
	_stat("hops")
	_say("JUMP %s (%.0f m off, %.0f m/s) from %s at %s" % ["out" if away else "in", d, hs, w.pos.round(), _foe_pos().round()])


func _move_hop(dt: float) -> void:
	if _hop.is_empty():
		if w.agl < 0.5 and _mode_t > 0.4:
			mode = "foot"  # (down: on the legs till it's thought again)
			_mode_t = 0.0
		_move_foot(dt)
		return
	_hop["t"] = float(_hop["t"]) + dt
	var to := _foe_pos() - w.pos
	to.y = 0.0
	if not bool(_hop["away"]):
		_face(to.normalized(), dt, 2.0)
		# (steering on the units toward the spot a blade's length short of it, as it moves: the better pilot, the better)
		var hv := Vector3(w.vel.x, 0, w.vel.z)
		var left_t := maxf(float(_hop["tf"]) - float(_hop["t"]), 0.25)
		var land := _foe_pos() + _foe_vel() * Vector3(1, 0, 1) * left_t * 0.7 - to.normalized() * _range
		var want := (land - w.pos) * Vector3(1, 0, 1) / left_t
		var dv := (want.limit_length(60.0) - hv).limit_length((10.0 + 20.0 * _s("tactics")) * dt)
		w.vel.x += dv.x
		w.vel.z += dv.z
		var left := float(_hop["tf"]) - float(_hop["t"])
		var cut_at := SwordMoves.SLASH_CUT.x * SwordMoves.SLASH_LEN + randfn(0.0, _s("timing"))
		if not bool(_hop["cut"]) and left <= cut_at and drawn and (act == "" or act == "guard"):
			_hop["cut"] = true
			cut_r = 0.0  # (the falling overhead chop)
			_atk_n += 1
			_cut()
	else:
		_face(to.normalized(), dt, 1.0)


## Its height this tick (Wingman._vertical's place while engaged): on the ground, low over it, or a jump's arc.
func vertical(dt: float, ground: float) -> void:
	var ceil_y: float = w._ceiling - 4.0
	if mode == "noe" and engaged:
		var want := ground + (3.0 if bool(_run.get("tall", true)) else 1.0)
		var hv := Vector3(w.vel.x, 0, w.vel.z)
		for tt in [0.3, 0.7]:
			var q: Vector3 = w.pos + hv * tt
			want = maxf(want, Terrain.height(q.x, q.z) + (3.0 if bool(_run.get("tall", true)) else 1.0))
		if _foe_kind() == "fort" and not bool(_run.get("passed", true)):
			# (level with the knee: the braced blade's outer half through its ring, FortClass.sword_cut)
			var bl := w.model.sword_blade()
			var up := 14.0
			if bl.size() == 3:
				up = (bl[1].y + bl[2].y) * 0.5 + Game.origin.y - w.pos.y
			want = maxf(want, _foe_pos().y - clampf(up, 4.0, 22.0) + float(_run.get("dy", 0.0)))
		want = maxf(minf(want, ceil_y), ground)
		w.vel.y = lerpf(w.vel.y, clampf((want - w.pos.y) * 4.0, -30.0, 30.0), minf(dt * 6.0, 1.0))
		w.pos.y = maxf(w.pos.y + w.vel.y * dt, ground)
	elif mode == "boost" and not _hop.is_empty():
		if bool(_hop["away"]) and g.on() and g.holds_up(dt, ground):
			w.vel.y = move_toward(w.vel.y, g.hold_vy(), HOP_G * 3.0 * dt)
			_hop["tf"] = float(_hop["tf"]) + dt
		else:
			w.vel.y -= HOP_G * dt
		w.pos.y += w.vel.y * dt
		if w.pos.y > ceil_y and w.vel.y > 0.0:
			w.vel.y = 0.0  # (never up into the Laser-class's sight)
		if w.pos.y <= ground and w.vel.y < 0.0:
			w.pos.y = ground
			w.vel.y = 0.0
			if not bool(_hop["away"]):
				w.vel.x *= 0.35
				w.vel.z *= 0.35  # (it plants as it lands, the cut going in)
			_hop.clear()
			_mode_t = maxf(_mode_t, 0.0)
			_say("LANDS at %s, %s at %s (%.0f m)" % [w.pos.round(), _foe_name(), _foe_pos().round(), _foe_d()])
	else:
		# (on the legs: down onto them if it was up)
		if w.pos.y > ground + 0.05:
			w.vel.y = move_toward(w.vel.y, -28.0, 30.0 * dt)
			w.pos.y = maxf(w.pos.y + w.vel.y * dt, ground)
		else:
			w.pos.y = ground
			w.vel.y = 0.0
	w.agl = w.pos.y - ground


# --- the blade through what it meets ---

## The edge's damage now (0: not cutting).
func _edge() -> float:
	match act:
		"ground":
			return g.edge()
		"slash", "lunge", "flail":
			var u := t / _len
			if u >= SwordMoves.SLASH_CUT.x - 0.02 and u <= SwordMoves.SLASH_CUT.y + 0.06:
				return SwordCqb.SLASH_DMG
		"arc":
			return SwordCqb.ARC_DMG if t / _len >= SwordMoves.ARC_IN * 0.6 else 0.0
		"", "guard":
			if mode == "noe" and w.model.stance > 0.7:
				var sp := Vector3(w.vel.x, 0, w.vel.z).length()
				return 0.0 if sp < SwordCqb.BRACE_MIN else SwordCqb.BRACE_DMG * clampf(sp / SwordCqb.BRACE_FULL, 0.4, 1.6)
	return 0.0


func _blades_tick() -> void:
	var dmg := _edge()
	if dmg <= 0.0:
		# (no edge: the blade's place never asked for. sword_blade() catches the model's pose up (_catch_up) every tick it's
		# asked: ~0.14 ms a drawn sword a tick at rest, THE SEAWALL's perf pass 2026-11-28)
		_prev = PackedVector3Array()
		_prev2 = PackedVector3Array()
		return
	var mo := w.model
	var b := mo.sword_blade()
	if b.size() < 3:
		_prev = PackedVector3Array()
		_prev2 = PackedVector3Array()
		return
	for i in 3:
		b[i] += Game.origin
	if _prev.size() == 3:
		_sweep(b, _prev, dmg)
	if LOG and not foe.is_empty() and not _hits.has("_edge_log") and _foe_d() < 30.0:
		_hits["_edge_log"] = true  # (once a swing: where the blade is against what it's after)
		var fp := _foe_pos()
		var fh := 8.0 if foe["k"] != "beta" else float(Swarm.KINDS.get(String(Swarm.bkind(foe["c"])), {}).get("h", 3.0)) * 0.5
		_say("EDGE %s tip %.1f m up, forte %.1f m up; %s's middle %.1f m from the tip (%.0f m off)" % [act if act != "" else "brace", b[2].y - Terrain.height(b[2].x, b[2].z), b[0].y - Terrain.height(b[0].x, b[0].z), _foe_name(), (fp + Vector3(0, fh, 0)).distance_to(b[2]), _foe_d()])
	_prev = b
	if mo.sword2_held:
		var b2 := mo.sword2_blade()
		if b2.size() == 3:
			for i in 3:
				b2[i] += Game.origin
			if _prev2.size() == 3:
				_sweep(b2, _prev2, dmg)
			_prev2 = b2


func _sweep(b: PackedVector3Array, a: PackedVector3Array, dmg: float) -> void:
	var way := b[2] - a[2]
	way = way.normalized() if way.length_squared() > 0.0001 else -Basis(Vector3.UP, w.yaw).z
	# Another TSF (the one it fights, or any in the way: hostile against the wing, the wing against hostiles).
	for m in all:
		if m == self or not is_instance_valid(m) or m.hostile == hostile or not m.w.alive or m.act == "down" or m.sim_out:
			continue
		var key := "t%d" % m.get_instance_id()
		if _hits.has(key):
			continue
		var at := _vs_body(b, a, m.w.pos)
		if at.is_finite():
			_hits[key] = true
			m.receive(dmg * TSF_K, self, at, way)
	if hostile and Game.player != null and Game.player.alive and Game.player.phase == "mech" and not _hits.has("player") and not player_off:
		var at2 := _vs_body(b, a, Game.player.pos)
		if at2.is_finite():
			_hits["player"] = true
			_hit_player(dmg * TSF_K, at2)
	if hostile:
		return
	for r in Reaver.all:
		if is_instance_valid(r) and not r.dead and not r.puppet and not _hits.has("reaver"):
			var at3 := _vs_body(b, a, r.pos)
			if at3.is_finite():
				_hits["reaver"] = true
				r.ai_cut(dmg, at3, way)
				_stat("hits")
				_kick = maxf(_kick, 0.35)
				_sfx("sword_cut", -2.0)
				_say("CUT THE REAVER (%s), %.0f hp left" % [act if act != "" else "brace", r.hp])
	# A Fort-class's knee in the sweep (any one: the leg off, FortClass.sword_cut; the player's own test, SwordCqb).
	if not FortClass.all.is_empty() and FortClass.sword_cut_all(b[0], b[2], a[0], a[2], false, false):
		_stat("hits")
		_kick = maxf(_kick, 0.5)
		_say("CUT FORT-CLASS knee (%s, %.0f m/s)" % [act if act != "" else "brace", Vector2(w.vel.x, w.vel.z).length()])
	var sw: Swarm = Game.swarm
	if sw == null or not sw.authority:
		return
	var mid: Vector3 = (b[1] + a[1]) * 0.5
	var pad := SwordCqb.HIT_PAD if act == "ground" else 0.0  # (the player's own cuts', the same moves)
	var rr := (b[2] - b[0]).length() + (b[2] - a[2]).length() + 16.0 + pad
	for c in SwordCqb._about(mid, rr):
		var id := int(c["id"])
		if _hits.has(id) or not bool(Swarm.balive(c)) or bool(Swarm.blatched(c)):
			continue
		var kind := String(Swarm.bkind(c))
		var kd: Dictionary = Swarm.KINDS.get(kind, {})
		var h := float(kd.get("h", 3.0))
		var r := float(kd.get("r", 3.0)) * 0.85
		var ctr: Vector3 = Swarm.bpos(c) + Vector3(0, h * 0.5, 0)
		var near := _closest(ctr, b, a)
		var reach_r := r + 0.7 + (maxf(h * 0.5 - r, 0.0) if kind != "destroyer" else 4.0) + pad
		if ctr.distance_to(near) > reach_r:
			continue
		_hits[id] = true
		var alive0 := bool(Swarm.balive(c))
		sw.hit_cause = Swarm.CAUSE_AP
		sw.blade_hit(c, SwordCqb.vs(String(Swarm.bkind(c)), dmg, SwordCqb.blade_bits(w.model)), way, w.slot, near, SwordCqb.blade_bits(w.model), -1, g.stagger() if act == "ground" else 0.0)
		var killed := alive0 and not bool(Swarm.balive(c))
		_stat("hits")
		if killed:
			_stat("kills")
		_kick = maxf(_kick, 0.35 if kind == "grappler" or kind == "destroyer" else 0.12)
		_sfx("sword_cut", -2.0)
		_say("CUT %s#%d %.1f%s (%s)" % [kind, id, dmg, " KILL" if killed else "", act if act != "" else "brace"])


## Where the sweep (b now, a last tick: forte, middle, tip) meets a TSF's body standing at feet: INF none.
static func _vs_body(b: PackedVector3Array, a: PackedVector3Array, feet: Vector3) -> Vector3:
	var base := feet + Vector3(0, BODY_H.x, 0)
	var top := feet + Vector3(0, BODY_H.y, 0)
	for k in 2:
		for seg in [[b[k], b[k + 1]], [a[k], b[k]], [a[k + 1], b[k + 1]]]:
			var cp := Geometry3D.get_closest_points_between_segments(seg[0], seg[1], base, top)
			if (cp[0] as Vector3).distance_to(cp[1]) <= BODY_R:
				return cp[0]
	return Vector3.INF


static func _closest(p: Vector3, b: PackedVector3Array, a: PackedVector3Array) -> Vector3:
	var best := b[2]
	var bd := INF
	var m := PackedVector3Array([a[0].lerp(b[0], 0.5), a[1].lerp(b[1], 0.5), a[2].lerp(b[2], 0.5)])
	var segs := []
	for line in [b, a, m]:
		segs.append([line[0], line[1]])
		segs.append([line[1], line[2]])
	for i in 3:
		segs.append([a[i], b[i]])
	for s in segs:
		var q := Geometry3D.get_closest_point_to_segment(p, s[0], s[1])
		var d := q.distance_squared_to(p)
		if d < bd:
			bd = d
			best = q
	return best


## A hostile's blade through the player's body: the player's parry / guard (SwordCqb.defend), the Type-92,
## then the blow (DuelPuppet's).
func _hit_player(amount: float, at: Vector3) -> void:
	var p: PilotMech = Game.player
	var cqb = Game.sword
	var got := amount
	if cqb != null:
		cqb.duel = self  # (its parry stuns this one: parried_by_player)
		got = cqb.defend("tsf_sword", amount)
		var sh = cqb.main.get("shield") if cqb.get("main") != null else null
		if sh != null and got > 0.0:
			got = sh.defend("tsf_sword", amount, got)
	if got <= 0.0:
		_stat("parried_by_foe")
		return
	if SimBout.live != null:
		SimBout.live.blade_on(p, at, self)
		_sparks(at, 12)
		return
	if got < amount:
		_stat("blocked_by_foe")
		_kick = 0.6
	_stat("hits")
	_stat("dmg_dealt", got)
	p.jolt.emit(1.0 if got >= amount else 0.5)
	if not p.invuln:
		p.take_damage("torso", got, "TSF BLADE")
	_sparks(at, 12)
	_say("HIT PLAYER %.0f" % got)


## The player's parry met its cut (SwordCqb.defend): stunned, the blade knocked back.
func parried_by_player() -> void:
	_parried()


func _parried() -> void:
	_kick = 1.0
	_lunge_t = -1.0
	_go("stagger", SwordCqb.PARRY_STUN * clampf(_s("recover"), 0.8, 1.6))
	_stat("parried")
	_say("PARRIED (stunned)")


## Another TSF's blade met this one: its parry / guard, else the hull (a hostile's own pool).
func receive(amount: float, by: MeleeAI, at: Vector3, _way: Vector3) -> void:
	var got := defend("tsf_sword", amount)
	if got <= 0.0:
		if by != null:
			by._parried()
			_counter_chance()
		_sparks(at, 18)
		return
	if got < amount and by != null:
		by._kick = 0.6
	_sparks(at, 12 if got >= amount else 6)
	if by != null:
		by._stat("hits")
		by._stat("dmg_dealt", got)
	_stat("dmg_taken", got)
	_hurt_by = by
	_hurt(got, at)


var _hurt_by: MeleeAI = null  # (SimBout: whose blade)


func _hurt(got: float, at: Vector3) -> void:
	if SimBout.live != null:
		SimBout.live.blade_on(w, at, _hurt_by)
		return
	if hostile:
		hp -= got
		_say("HIT %.0f (hp %.0f)" % [got, hp])
		if hp <= 0.0:
			_down()
			return
	else:
		var part := "torso"
		var hy := at.y - w.pos.y
		if hy < 6.0:
			part = "l_leg" if randf() < 0.5 else "r_leg"
		w.take_damage(part, got, "tsf_blade")
		_say("HIT %.0f (%s %.0f)" % [got, part, float(w.parts[part])])
	if act != "slash" and act != "lunge" and got >= 10.0:
		_go("stagger", HIT_STUN * clampf(_s("recover"), 0.8, 1.6))


func _down() -> void:
	_go("down", DOWN_T)
	_stat("downed")
	_say("DOWN")
	w.vel = Vector3.ZERO
	if not spar:
		engaged = false


func _counter_chance() -> void:
	if g.busy():
		return  # (already cutting)
	if _foe_d() > _range + 2.0:
		return  # (out of reach: _punish lunges in on the opening, if it sees it)
	if randf() < _s("counter") and drawn:
		_next = 0.0
		_start_cut(true)


## A blow on it (Wingman.take_damage for a melee kind; receive for another TSF's): what's left after the blade.
func defend(kind: String, amount: float) -> float:
	if not drawn or act == "draw" or act == "sheathe" or not (kind in SwordCqb.MELEE):
		return amount
	var win := SwordCqb.PARRY_WIN_DUAL if w.model.sword2_held else SwordCqb.PARRY_WIN
	if Reaver.striking != null:
		win.y = (Reaver.PARRY_DUAL if w.model.sword2_held else Reaver.PARRY_TWO) / SwordMoves.PARRY_LEN
	var u := t / _len
	if act == "parry" and u >= win.x and u <= win.y:
		_stat("parries")
		_kick = 1.0
		_sparks(w.pos + Basis(Vector3.UP, w.yaw) * Vector3(0, 11, -6), 14)
		_sfx("sword_clang", 0.0)
		if kind != "tsf_sword" and not w.model.sword2_held:
			_throw_back(kind)
		_say("PARRY %s (%.0f)" % [kind, amount])
		return 0.0
	if act == "guard" or (act == "parry" and u > win.y):
		_stat("blocks")
		_kick = maxf(_kick, 0.6)
		_say("BLOCK %s %.0f -> %.0f" % [kind, amount, amount * SwordCqb.GUARD_TAKE])
		return amount * SwordCqb.GUARD_TAKE
	if kind.begins_with("grappler") and g.deflects():
		_stat("deflects")
		_kick = maxf(_kick, 0.7)
		_sparks(w.pos + Basis(Vector3.UP, w.yaw) * Vector3(0, 11, -6), 14)
		_sfx("sword_clang", 0.0)
		_throw_back(kind)
		_say("DEFLECTS %s on the cut (%.0f)" % [kind, amount])
		return 0.0  # (the cut goes on, as the player's: SwordCqb._deflect_open)
	return amount


## The parried BETA (the nearest of that kind in front): stunned, and its counter.
func _throw_back(kind: String) -> void:
	var sw: Swarm = Game.swarm
	if sw == null:
		return
	var want := "grappler" if kind.begins_with("grappler") else ("tank" if kind == "ram_tank" else ("warrior" if kind == "warrior" else ""))
	var best := {}
	var bd := 40.0
	for c in sw.near(w.pos, 40.0) + TunnelSwarm.bodies(w.pos, 40.0):
		if want != "" and String(Swarm.bkind(c)) != want:
			continue
		var d := Swarm.bpos(c).distance_to(w.pos)
		if d < bd:
			bd = d
			best = c
	if not best.is_empty():
		sw.parry_stun(best, w.pos, SwordCqb.PARRY_STUN_G if String(Swarm.bkind(best)) == "grappler" else SwordCqb.PARRY_STUN)
		foe = {"k": "beta", "c": best}
		_counter_chance()


## A Tank-class leaping at it (Swarm._latch_on): met by a parry or a cut going through, or (a snap reaction,
## by its skill) a parry thrown up in time. True: it never lands.
func meet_leap(c: Dictionary, at: Vector3) -> bool:
	if not drawn or w.downed or w.pinned or act == "draw" or act == "sheathe":
		return false
	var u := t / _len
	var parry := act == "parry" and u >= SwordCqb.PARRY_WIN.x and u <= SwordCqb.PARRY_WIN.y
	var cutting := _edge() > 0.0 and act != "" and act != "guard"
	if not parry and not cutting and (act == "" or act == "guard") and randf() < _s("read_p") * _s("parry") * 0.6:
		parry = true
		_go("parry", SwordMoves.PARRY_LEN)
		t = SwordMoves.PARRY_LEN * 0.3
	if not parry and not cutting:
		return false
	var sw: Swarm = Game.swarm
	var away := Swarm.bpos(c) - w.pos
	away.y = 0.0
	sw.hit_cause = Swarm.CAUSE_AP
	sw.hit(c, 10.0, -away.normalized() if away.length_squared() > 0.01 else -Basis(Vector3.UP, w.yaw).z, w.slot, at)
	_stat("leaps_met")
	if not bool(Swarm.balive(c)):
		_stat("kills")
	_say("MEETS LEAP %s#%d (%s)" % [Swarm.bkind(c), int(c["id"]), "parry" if parry else act])
	return true


# --- the player's cuts on a hostile ("sword_target", SwordCqb._cut_world) ---

func sword_test(b: PackedVector3Array, a: PackedVector3Array) -> Dictionary:
	if not hostile or act == "down":
		return {}
	var at := _vs_body(b, a, w.pos)
	return {} if not at.is_finite() else {"part": "BODY", "at": at}


func sword_hit(hit: Dictionary, way: Vector3, dmg: float, _by, _what := "cut") -> String:
	var at: Vector3 = hit.get("at", w.pos + Vector3(0, 10, 0))
	var got := defend("tsf_sword", dmg * TSF_K)
	var cqb = Game.sword
	if got <= 0.0:
		if cqb != null:
			cqb.model.sword_kick = 1.0
			cqb._stop = 0.5
			cqb._sfx("sword_clang", 4.0)
		Game.player.jolt.emit(0.9)
		_sparks(at, 18)
		_counter_chance()
		return "ENEMY PARRIED YOU"
	_stat("dmg_taken", got)
	_hurt(got, at)
	if act == "down":
		return "ENEMY TSF DOWN" + ("   (sparring: it gets back up)" if spar else "")
	return "ENEMY TSF %s   %.0f / %.0f" % ["BLOCKED" if got < dmg * TSF_K else "HIT", maxf(hp, 0.0), HOSTILE_HP]


func _sparks(at: Vector3, n: int) -> void:
	var g = Game.gore
	if g == null:
		return
	for k in n:
		g.spark(at, Vector3(randf_range(-1, 1), randf_range(-0.2, 1.0), randf_range(-1, 1)).normalized() * randf_range(8.0, 20.0))


# --- what clings to it: the blade's scrape (two hands on a sword), else the knife ---

func _clingers(_dt: float) -> void:
	if w.latched <= 0 or Game.swarm == null or not Game.swarm.authority:
		return
	if act != "" or _knife_cd > 0.0 or _panic_t > 0.0:
		return
	if not _threat().is_empty():
		return
	if drawn and blade == "sword":
		_scrape_start()
	elif not drawn:
		_knife_start()


func _scrape_start() -> void:
	var list: Array = Game.swarm.latched.get(w.slot, [])
	_scrape_k = -1
	for k in range(list.size() - 1, -1, -1):
		var part := int((list[k] as Dictionary).get("part", 0))
		if part >= 0 and part < Swarm.CLING_PARTS.size() and String(Swarm.CLING_PARTS[part]).ends_with("_jump"):
			continue
		_scrape_k = k
		break
	if _scrape_k < 0:
		return
	var mo := w.model
	mo.sword_scrape = Vector3(1.2, 2.6, -1.2)
	if _scrape_k < mo._clingers.size():
		mo.sword_scrape = mo.torso.global_transform.affine_inverse() * mo._clingers[_scrape_k].global_position
	_knife_cd = _s("read") * 4.0
	_go("scrape", SwordCqb.SCRAPE_LEN * clampf(_s("recover"), 0.8, 1.8))


func _scrape_kill() -> void:
	var sw: Swarm = Game.swarm
	var k := _scrape_k
	_scrape_k = -1
	var mo := w.model
	var at := mo.torso.global_transform * mo.sword_scrape + Game.origin
	var c: Dictionary = sw.take_latched_at(w.slot, k)
	if c.is_empty():
		return
	sw.crush_taken(c, Vector3(at.x, Terrain.height(at.x, at.z), at.z))
	if Game.gore != null:
		Game.gore.burst(at, 1.2, Color(0.55, 0.06, 0.05), 14)
	_stat("scrapes")
	_say("SCRAPED ONE OFF")


## The Type-65 into the one on the hull (no sword: the knife out of the forearm into the left fist, a stab
## in, the creature off and dead, the knife back). A rookie's late, an ace's quick (sk.read).
func _knife_start() -> void:
	var list: Array = Game.swarm.latched.get(w.slot, [])
	if list.is_empty():
		return
	if _rip_t < 0.0:
		_rip_t = _clock + _s("read") * 5.0 * randf_range(0.7, 1.4)  # (it has to think of it first)
		return
	if _clock < _rip_t:
		return
	_rip_t = -1.0
	var mo := w.model
	_rip_at = mo.torso.global_transform * Vector3(-1.2, 2.6, -1.2)
	if not mo._clingers.is_empty():
		_rip_at = mo._clingers.back().global_position
	_go("knife", CqbKnife.DRAW_LEN * 0.6 + CqbKnife.RIP_LEN + CqbKnife.SHEATHE_LEN * 0.6)
	_stat("knife_rips")


func _knife_tick() -> void:
	var mo := w.model
	var dl := CqbKnife.DRAW_LEN * 0.6
	var rl := CqbKnife.RIP_LEN
	var inv := mo.torso.global_transform.affine_inverse()
	var guard := CqbKnife.GUARD_M * Vector3(-1, 1, 1)
	if t < dl:
		if t >= dl * 0.5 and mo.knife_hand != 0:
			MechV3.hold_knife(mo, 0)
		mo.punch_w[0] = 1.0
		mo.punch_palm[0] = (CqbKnife.DRAW_M * Vector3(-1, 1, 1)).lerp(guard, SwordMoves.soft(t / dl))
	elif t < dl + rl:
		var u := (t - dl) / rl
		var to: Vector3 = inv * _rip_at
		var k := SwordMoves.soft(u / CqbKnife.RIP_HIT) if u < CqbKnife.RIP_HIT else 1.0 - SwordMoves.soft((u - CqbKnife.RIP_HIT) / (1.0 - CqbKnife.RIP_HIT))
		mo.punch_w[0] = 1.0
		mo.punch_palm[0] = guard.lerp(to.limit_length(7.0), k)
		mo.knife_dir = Vector3(0, -0.65, -0.76)
		if u >= CqbKnife.RIP_HIT and not _hits.has("rip"):
			_hits["rip"] = true
			var sw: Swarm = Game.swarm
			var c: Dictionary = sw.take_latched_at(w.slot, maxi((sw.latched.get(w.slot, []) as Array).size() - 1, 0)) if sw != null else {}
			if not c.is_empty():
				var ab := _rip_at + Game.origin
				sw.crush_taken(c, Vector3(ab.x, Terrain.height(ab.x, ab.z), ab.z))
				_stat("kills")
				_say("KNIFED ONE OFF")
	elif t < _len:
		mo.punch_w[0] = 1.0 - SwordMoves.soft((t - dl - rl) / (_len - dl - rl))
		if t > dl + rl + (_len - dl - rl) * 0.5 and mo.knife_hand == 0:
			MechV3.hold_knife(mo, -1)
	else:
		mo.punch_w[0] = 0.0
		if mo.knife_hand == 0:
			MechV3.hold_knife(mo, -1)
		_knife_cd = 1.0 + _s("read") * 3.0
		_go("")


# --- the network (Wingman.pack_state: the pilot state's values 21 / 22, as the player's SwordCqb.code) ---

## Drawn, the move, its variant (at rest: the NOE brace) and count, in SwordCqb.code's encoding: a client's
## RemotePilot plays it as a human's.
func code() -> int:
	if not drawn:
		return 0
	var a: String = w.model.sword_act if w.model != null else ""
	if a == "ground":  # (as SwordCqb.code: the cuts and the slash as "ready", the steps as "scrape")
		var v: int = w.model.sword_var
		var gb := SwordCqb.GUN_OTHER if hand != 0 and hand != 3 and gun_hand() and w.model.sword_one_hand else 0
		return 1 + 2 * SwordCqb.ACTS.find("ready") + 16 * clampi(v, 0, 7) + 128 * (_seq & 3) + gb
	var i := SwordCqb.ACTS.find(a)
	if i < 0:
		i = 0  # (the spin: not on the wire, the rest pose)
	var gun := hand != 0 and hand != 3 and gun_hand() and w.model != null and w.model.sword_one_hand  # (NET_PROTOCOL 61: the other hand's rifle in hand)
	return 1 + 2 * i + 16 * ((_brace if mode == "noe" else 0) + 2 if i == 0 else 2) + 128 * (_seq & 3) + (SwordCqb.GUN_OTHER if gun else 0)


func code_u() -> float:
	return w.model.sword_u if w.model != null and drawn else 0.0


# --- the model ---

## The sword's pose on the model (after Wingman's own: the aim, the arms), and the blade's sweep.
func pose(dt: float) -> void:
	var mo := w.model
	if mo == null or not drawn:
		return
	if not (hand != 0 and not engaged and mo.sword_one_hand):  # (a hand-carried sword at rest with a gun: the gun arm aims)
		mo.aim = Vector2.ZERO
		mo.arms_up = 0.0
	mo.sword_seq = _seq
	mo.sword_cut_r = cut_r
	mo.sword_brace = _brace if mode == "noe" else 0
	mo.crouch = 1.0 if act == "down" else 0.0
	var u := minf(t / _len, 1.0)
	match act:
		"draw", "sheathe", "parry", "scrape":
			mo.sword_act = act
			mo.sword_u = u
		"ready":
			mo.sword_act = "ready"
			mo.sword_u = minf(t / SwordMoves.READY_IN, 1.0)
		"slash", "lunge", "flail":
			mo.sword_act = "slash"
			mo.sword_u = u
		"guard":
			mo.sword_act = "guard"
			mo.sword_u = minf(t / 0.2, 1.0)
		"ground":
			g.pose()
		"arc":
			mo.sword_act = "arc"
			mo.sword_var = 2 * int(w._spin_dir)
			mo.sword_u = u
		_:
			mo.sword_act = ""
			mo.sword_u = minf(t / SwordMoves.RETURN_LEN, 1.0)
	if act != "arc" and act != "ground":
		mo.sword_var = 0
	if mo.sword2_held and act != "ground":
		# (dual: the left sword a mirror of the right's, a beat behind on the cuts: a flurry)
		mo.sword2_act = mo.sword_act
		mo.sword2_var = -mo.sword_var
		mo.sword2_cut_r = -cut_r
		mo.sword2_seq = _seq
		mo.sword2_brace = mo.sword_brace | SwordMoves.BRACE_LEFT
		mo.sword2_u = clampf(u - (0.12 if act == "slash" or act == "lunge" else 0.0), 0.0, 1.0)
	mo.sword_kick = maxf(mo.sword_kick - dt * 3.0, _kick)
	if act != "draw" and act != "sheathe":
		_blades_tick()
