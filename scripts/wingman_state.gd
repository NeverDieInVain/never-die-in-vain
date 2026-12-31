extends Node3D
## Part of wingman.gd, split by layer (tools/split_gd.py; docs/architecture/README.md).
## Layer 1 of 6: every member variable, constant, enum, signal and inner class
## Holds no behaviour of its own beyond what was moved here verbatim; the finished
## object is wingman.gd, which extends the top layer.

signal radio_call(id: String)
signal died(slot: int, cause: String)

const RIFLE := {"rate": 18.0, "dmg": 1.5, "spread": 0.004, "cal": 1.0}  # Weapons.LOADOUTS STRIKER "AR 36mm"
## The hand gun it carries: RIFLE for the game's own; a mod's: RIFLE with that gun's numbers over it (Equipment.GUN_STATS; "own" on it:
## Weapons.ai_fire). Its magazine, reload and spares with it. Set by _fit_rifle.
var rgun: Dictionary = RIFLE
var rmag := int(Weapons.MAG_ROUNDS["AR 36mm"])
var rreload := Weapons.RELOAD_TIME
var rspares := Weapons.HIP_MAGS
const CANNON := {"rate": 2.4, "dmg": 20.0, "spread": 0.002, "cal": 2.4, "pen": 1.0}  # STRIKER "AC 120mm": the AP slug (Weapons.AP_DMG)
const PART_MAX := PilotMech.PART_MAX
const FIGHT_R := 700.0  # BETA this close to One means it's a fight
## The guns' reach for the AI (eye to the target): the rifle where the stream still groups on a
## Tank-class (as it always fired to), the 120 mm a little further; targets are picked inside PICK_R.
const RIFLE_R := 520.0
const CANNON_R := 650.0
const PICK_R := 450.0
const BOSS_CLEAR_R := 110.0  # m: in the Superior's hall, BETA nearer than this come before it
const MUZZLE_OFF := 8.0  # m: the muzzles sit up to this far from the eye (the range check is the eye's)
const PICK_TRIES := 4  # best-scored candidates checked for a sight line per pick
const SIGHT_STEP := 40.0  # m between ground samples on a sight line (Terrain.CELL is 31 m)
const SIGHT_N := 14
const SIGHT_DROP := 4.5  # m: the lowest muzzle under the eye
const SIGHT_GUN := Vector2(7.0, -2.0)  # m: a hand's muzzle as it's aimed, on from the eye toward the target and up (measured on the walkway: 7.3-7.9 on, 9.7-11.5 over the feet)
const SIGHT_T := 0.3  # s a target's sight line is trusted before it's looked at again
const AIM_TURN := deg_to_rad(110.0)  # how fast the aim can swing onto a target
const AIM_WOBBLE := deg_to_rad(1.1)
const REACT := Vector2(0.3, 0.65)  # seconds before firing on a new target
const TARGET_STICK := 45.0  # _pick_target: the current target's score bonus (each re-pick swung the hull between near-equal ones)
const BREAK_POINT := 100.0  # stress at which a pilot may crack
## NERVE (for 0.8.0, the Developer 2026-12-27: "I want more skilled pilots to survive and be useful"): a skilled pilot takes more
## of it and more damage before they crack (an ACE pulled out for good at 64 % of the torso), and one that has pulled out of a
## fight that won't leave it alone comes back to it. [x BREAK_POINT, the torso under which they may, s of a retreat at most].
## The others as ever. --wing-skill=off: everyone as before.
const NERVE := {"VETERAN": [1.6, 0.5, 14.0], "ACE": [2.4, 0.4, 9.0], "KENSEI": [3.0, 0.35, 7.0]}
const SHAKE_H := 38.0  # m: over a Tank-class's highest leap (Swarm.LEAP_RISE_MAX 33) and a little
const HD_LOOK := 150.0  # m down a HARD dash's, all of it: a body anywhere in it and the short dash does, under a low ceiling (--wing-low=off: as it was)
const DASH_LOOK := 75.0  # m down a dash's line a skilled pilot looks first (_dash_clear)
const NERVE_ELSE := [1.0, 0.65, INF]
static var _skill_off := "--wing-skill=off" in OS.get_cmdline_user_args()
const CROWD_R := 60.0  # BETA this close count as "on them"
const HERD_FIGHT_N := 6  # reachable BETA round her (_near_n)...
const HERD_FIGHT_V := 20.0  # ...with her lead slower than this (m/s): she fights rather than hold her slot
const CROWD_DY := 18.0  # ...and no more than this far below her (a Tank-class's leap: higher over them she's flying over, not among them)
## Standing easy: with no BETA near (none awake within CALM_R of the pilot or One, and no
## formation that close or rolling in to be within it inside CALM_ETA s) and One stopped, the
## wing settles into its slot and stands still instead of weaving: feet planted, facing One's
## heading (or the nearest BETA), the torso looking slowly about. It only walks back when it's
## more than SLOT_OUT out (a deadband: no shuffling to hold an exact spot).
const CALM_R := 1300.0
const CALM_ETA := 60.0
const FORMATION_TOP := 235.0  # m/s: the fastest a wingman flies to hold its slot (NOE boost top ~220, a little over to catch up)
const LEAD_STOP := 4.0  # One under this (m/s): stopped
const LEAD_GO := 9.0  # over this: moving off (the wing reacts as before)
const SLOT_OUT := 9.0  # metres out of the slot before it walks back (+ a rookie's drift)
const SLOT_IN := 2.5  # ...and close enough to stop again
## A paced route's move order (Story PACE: THE CAPTAIN'S WING): s left before this one goes after the lead
## (it carries on as it was meanwhile: the lead leads off first), and how much faster than the lead it
## may go catching up its slot (0: FORMATION_TOP, as ever).
var go_delay := 0.0
var go_ticket := {}  # (ORDER PACE: the lead order this go_delay is the stagger of: the logs)
## ORDER PACE (scripts/order_pace.gd): orders that wait to be taken up, each [ticket, Callable]: done once
## the ticket's released and this pilot's stagger after it has gone by (order_stagger: the flight lead
## first, the rest one by one). Dropped with a ticket that's superseded.
var _orders: Array = []
var pace_catch := 0.0

var callsign := "02"
var slot := 2
var flight := "wing"  # which flight (THE TSF CHOICE, MechModel.style_for: "wing", "other", "relief"): set before setup()
var slot_offset := Vector3.ZERO  # formation position in the leader's frame (x right, z behind)
var pos := Vector3.ZERO
var sim_pos: Vector3:  # where the BETA AI judges this pilot to be (see RemotePilot.sim_pos)
	get: return pos
var vel := Vector3.ZERO
var yaw := 0.0
var agl := 0.0
var alive := true  # the PILOT is alive (in the machine, in the pod or on foot)
var noe := true
var latched := 0
var parts := PART_MAX.duplicate()
var _pintle_hold := 0.0  # seconds the shoulder cannons stay deployed
## Rounds left: the rifles' are in the loaded magazine (Weapons.MAG_ROUNDS), with spares on
## the hip rack; the cannons feed from their own store.
var ammo := {"rifle": [int(Weapons.MAG_ROUNDS["AR 36mm"]), int(Weapons.MAG_ROUNDS["AR 36mm"])], "cannon": [80, 80]}
var carried_by = null  # (THE POD CARRY: the machine carrying this pilot's pod in its hand, scripts/pod_carry.gd)
var pod_saved := false  # (THE POD CARRY: delivered, out of the fight, alive)
var rescue_t: Object = null  # (THE RESCUE: the mate it's going in for, or covering)
var rescue_role := ""  # "rescue" (going in) | "cover" | "carry" (a pod in its hand) | ""
var resc_score := 0.0
var _resc_for: Object = null
var _resc_since := 0.0
var _resc_read := 1.0
var _resc_hes := 0.0
var _resc_hes_noted := false
var _resc_peel_t := 0.0
var _resc_low := false  # (going in for a pod, close: down low for the grab, _vertical)
const RESCUE_BEAT := 1.5  # s after the downing's seen: its own call and the wing's "X's down!" first (radio first)
const RESCUE_RISK_R := 100.0  # m round the mate the threat is read over
const RESCUE_STAND := 30.0  # m off a downed mate it fights from (over them, clear of the crowd's middle)
const RESCUE_PEEL := Vector2(1.6, 0.6)  # s between its shots at a clinger on the mate, green .. the best
var shots := 0  # rounds fired in all, every gun (WingWatch: an armed pilot that stopped shooting)
var pic := WingPicture.new()  # THE WING'S PICTURE: the situation, built once a think (scripts/wing_picture.gd)
var _lead = null  # the lead it flew on last tick (WingWatch reads its pace)
var hand_shots := [0, 0]  # rifle rounds fired per hand (tests: a hand-carried sword's hand never fires, SwordCqb's --sword-test=hand)
var spare_mags := [Weapons.HIP_MAGS, Weapons.HIP_MAGS]  # (the hips' magazines: one gun carried takes both hips', _pool_hip_mags)
var gun_lost := [false, false]  # (THE POD CARRY: this hand's gun dropped to free it: no rounds in it from here on, whatever restocks it)
## Propellant (percent, as the player's PilotMech.propellant): an ESTIMATE for the supply checks
## (scripts/story_sortie.gd: bingo, the recall), burnt at the player's own rates by what the machine
## is doing (NOE cruise, hovering, on its legs). It doesn't fly the AI: a dry wingman still flies.
var propellant := 100.0
var _reload := [0.0, 0.0]  # seconds into a rifle reload (0: not reloading)
var model: MechModel
var _falls_heard := 0  # (PilotMech.mate_steps: the model's footfalls already stomped, the metres since the last)
var _step_m := 0.0
var phase := "mech"  # mech | pod | foot
var cause := ""
var stress := 0.0
var panic := ""  # "", "escape", "retreat", "sd", "sdeject", "bail": what this pilot is doing about it
## (the Developer 2026-10-16: "one lost her arms, then decided to self-destruct whilst flying away"; "another
## ejected whilst still flying around OK"): the self-destruct and the eject are only ever for a machine that's
## CORNERED (cornered(): down, pinned, or stuck on the ground with no way off it). A machine that can still fly
## or run that cracks takes "escape" (the blind climb) or "retreat" (back out of it on the deck, under the
## laser line); one that's lost its guns (both arms, no shoulder cannon left) pulls back (retreat).
## --paniclog: every crack's choice and why, every gate that stopped one (PANICLOG lines).
static var _panic_log := "--paniclog" in OS.get_cmdline_user_args()
var _retreat_clear := 0.0  # s with nothing near while retreating
const RETREAT_V := 55.0  # m/s back out on the deck
const RETREAT_CLEAR_R := 350.0  # nothing this close...
const RETREAT_LEASH := 900.0  # m from her lead a retreat pulls back toward the flight (2026-10-27)
const RETREAT_CLEAR_T := 10.0  # ...for this long: out of it (it holds there; armed, it comes back to the fight)
## (the Developer 2026-10-29, "wingmate was stuck here not flying back": in a herd's country there's always a BETA within
## RETREAT_CLEAR_R, so two legless wingmen fled at RETREAT_V for 150 s while the flight fell back 6 km. Her lead this far
## off: the retreat's over, she flies back to the flight.)
const RETREAT_REJOIN := 2000.0
## The blind climb's end while Laser-class are still up (NDIV-4J, 2026-12-21: a ROOKIE hung in hover for 142 s, her guns silent,
## with nothing on her: it ended only with no Laser-class left, or after 45 s with no BETA in 700 m): ESCAPE_CLEAR_R m clear of
## them for ESCAPE_CLEAR_T s, or ESCAPE_MAX s whatever's about. She shoots back all the while.
const ESCAPE_CLEAR_R := 120.0
const ESCAPE_CLEAR_T := 6.0
const ESCAPE_MAX := 20.0
## GOING HOME (the Developer 2026-11-03: "they SHOULD withdraw if they are that badly fucked up"): both legs gone and
## still flying, she pulls out of the mission for good, on the deck, back to where the flight started (_home_pt; a sortie's
## own "home" where it has one: StorySortie._wing_home),
## steering round the BETA; there she holds, out of it (home_safe: no more burn). She can't set down: no stumps landing.
var going_home := false
var home_safe := false
var _home_pt := Vector3.INF
const HOME_R := 250.0
var jump_lost := false
var downed := false  # knocked over: lying on its side until the BETA breach it
## Pinned under Tank-class (PilotMech.pin_chance, the same rule as the player's): it lies there,
## can't fight, struggles now and then, and calls for help; the wing shoots them off it first
## (main.gd _latch_effects); down to PilotMech.PIN_FREE, it gets back up.
var pinned := false
var _rise_t := 0.0
var _pin_grace := 0.0
## Knocked flat by a Destroyer-class's blow it can get up from (PilotMech.stun_t: the same rules):
## lying there as pinned does; up when it runs out, if nothing's on it.
var stun_t := 0.0
var _stun_rise := false
var _dimp_t := 0.0  # (one Destroyer-class blow per collision: DestroyerImpact.DEDUPE_MS)
var _struggle_t := 0.0
var bump_t := 0.0  # (main.gd _beta_bodies: one blow per collision with a big BETA)
var _breach := -1.0
var test_rate := 0.0  # (a debug scene's "breach" trigger: LastResort.test_rate)
var _crew := Vector2i.ZERO  # (Tank-class, Soldier-class) at its cockpit (LastResort.breach_crew)
var _crew_t := 0.0
var _decide_t := -1.0
var _bail_rolled := false  # (downed: the bail-out decided once, _bail_roll)
var _onme_n := 0  # latched count at the last "they're on me" call
var _max_latched := 0  # most clingers this time round (thanks only after a real swarming)
static var _wing_onme_t := -100.0  # wing-wide: the last time anyone shouted for help
var _ceiling := INF
var _ceiling_t := randf() * 0.25  # (staggered: the wing's ceiling traces fall on different ticks)
var _ceil_res: Array = [INF, -1, false, INF, -1]  # LaserNet.feet_both: [displayed feet, its site, in sight, burn feet, burn site]
const CEIL_AHEAD := 0.6  # s: NOE, the ceiling where the wingman will be this soon counts too (_vertical)
var _jitter := Vector3.ZERO
var _t := 0.0
var _target := {}
var _aim := Vector3.FORWARD
var _face := Vector3.FORWARD  # jump mode: where the hull turns (the target, so its guns can bear)
var _back_off := Vector3.ZERO  # jump mode: away from a target too steep under the guns (flat, unit)
var _pivot_t := -1.0  # s into a rotation burn (as the player's Q+D: 180 degrees in PilotMech.PIVOT_T)
var _pivot_dir := 1.0
var _pivot_cd := 0.0
var pivots := 0  # (tests)
const PIVOT_AT := deg_to_rad(110.0)  # a target this far round: the rotation burn, not a slow turn
const PIVOT_GAP := 1.5  # s between burns
## Not posed every frame (the animation LOD: off screen or small), the guns' reads (muzzle, bore, the cannons' deploy)
## pose the machine at most every this many physics ticks (MechModel.catch_up_every; the perf pass 2026-11-04): the
## bore a tick or two old, inside BARREL_CONE at the aim's swing (AIM_TURN: under 4 degrees in two ticks).
const CATCH_UP_EVERY := 3
const BARREL_CONE := deg_to_rad(10.0)  # the drawn barrel within this of the round's line, or it holds
var _react := 0.0
var _cool := [0.0, 0.0]
var _iff_t := 0.0
var iff_block := false  # a friendly in the line of fire: holding (scripts/weapons.gd iff_scan)
var _retarget := 0.0
## PERFORMANCE (perf pass 3, 2026-10-22): a target pick walks every live BETA and traces up to PICK_TRIES
## sight lines. With nothing it could pick (none in reach, in its arc or in sight) it used to pick again every
## tick, and at the battle's edge (T+25 s of the fly-through) the whole wing did so in the same ticks: 7-9 ms.
## Now an empty-handed pick is retried PICK_EMPTY_WAIT s later (each machine's own offset), and the wing
## makes at most PICK_BUDGET picks a tick between them (a pick that misses its tick goes the next one).
## --pick-every-tick: as before (the A/B).
const PICK_EMPTY_WAIT := 0.1
const PICK_BUDGET := 2
const PICK_CAP := 240  # candidates scored a pick at most (_pick_target: a herd in reach is sampled, not walked)
const PICK_CLOSE := 120.0  # m: every one this near her is always a candidate
var _pick_cd := 0.0
static var _pick_frame := -1
static var _pick_n := 0
static var _pick_old := "--pick-every-tick" in OS.get_cmdline_user_args()
## The wing's 0.3 s think (the scans, the state machine, the Destroyer-class reads): at most THINK_BUDGET a
## tick across the wing; one more waits a tick (its stagger, setup's golden-ratio phase, holds anyway: this
## catches the machines that drift into one tick). Latched-on machines think at once. --think-unbudgeted: off
## (this and CEIL_BUDGET, the Laser-class ceiling checks').
const THINK_BUDGET := 2
static var _think_frame := -1
static var _think_n := 0
static var _think_old := "--think-unbudgeted" in OS.get_cmdline_user_args()
var _sight_t := 0.0
var _sight_ok := false
var _sight_for := {}  # the target the cached sight line is for
var _hop := 0.0
var _dodge_cd := 0.0
var _spin_t := -1.0  # s into a spin (PilotMech.start_spin: Q+E), shaking clingers; -1: none
var _spin_dir := 1.0
var _spin_cd := 0.0
var spins := 0  # (tests)
## Trailer v8 (debug scenes' "wflip" trigger): s left flying NOE backwards, the hull whipped round 180 degrees at the
## rotation burn's rate (PilotMech.PIVOT_T) onto what's chasing it, the flight path kept (the player's Q+D in NOE),
## then back round when it runs out. 0: none (the hull follows the flight path as always).
var tr_flip := 0.0
var _tr_flipped := false
var _orbit := 0.0
var _said := {}
var _fight := false
var _destroyer_near := false
## The Grappler-class's crown on the NOE line (the Developer 2026-10-25: fast pilots clipping one's head were stopped
## dead in the herd): the ground under the first one within G_LANE m of its line, G_AHEAD_S s out (NAN: none, or not
## at NOE speed). _vertical lifts its feet G_CLEAR m over that ground (its crown and a little), the laser ceiling
## still over everything: under a low one it flies through them, and a contact deflects (main.gd _g_deflect).
var _g_ahead_y := NAN
const G_AHEAD_S := 1.6
const G_LANE := 16.0
static var G_CLEAR := Swarm.G_CROWN_Y + 2.5
## THE TREES IN THE WAY (the Developer 2026-12-21: "give the AI tree damage": main_combat._wing_tree, the player's strike):
## _tree_think, each think: low (under TREE_LOOK_AGL) and faster than a tree can hurt it (TREE_SAFE_V), it looks
## TREE_AHEAD_S down its line (Props.lane_top, TREE_HALF m either side). A treetop it can clear by Formation.HOP_MIN under
## its ceiling's cap (_laser_cap): hopped, TREE_CLEAR over it (_vertical, the cap over everything: the formation lock's
## rule). One it can't: the nearest clear lane of TREE_LANES (_move_limits turns it in at TREE_TURN), none clear: braked
## to TREE_SAFE_V, picking its way through (a tree goes over at that pace and hurts nobody).
const TREE_AHEAD_S := 1.5
const TREE_HALF := 5.5  # m either side of its line: its reach (main_state.gd MECH_R, 3.5) and a little
const TREE_CLEAR := 4.0  # m its feet go over a treetop it hops
const TREE_LOOK_AGL := 40.0
const TREE_SAFE_V := 26.0  # m/s: under main_state.gd STRIKE_SAFE (28), where a strike does no damage
const TREE_TURN := 1.4  # rad/s
const TREE_BRAKE := 80.0  # m/s^2
const TREE_LANES := [0.44, -0.44, 0.87, -0.87]  # rad off its line (25, 50 deg): the ways round, nearest first
var _tree_y := -INF  # (world y) the highest treetop on its line ahead; -INF: clear, or not looking
var _tree_dir := Vector3.ZERO  # the clear lane it turns into (flat unit), or ZERO
var _tree_slow := false
static var _tree_off := "--wing-trees=off" in OS.get_cmdline_user_args()  # (tests: no look ahead, the strikes as they come)
static var tree_log := "--wingtreelog" in OS.get_cmdline_user_args()  # (tests: WING TREE lines, main_combat._wing_tree)
var tree_hits := 0  # (tests) the strikes that hurt it, their damage; its looks, those that found trees on its line, those
## that found it hemmed in, the lanes, the brakes
var tree_looks := 0
var tree_seen := 0
var tree_dmg := 0.0
var tree_blocks := 0
var tree_lanes_n := 0
var tree_slows := 0
static var tree_sum_t := 10.0  # (--wingtreelog) the next WINGTREES summary (main_combat._wing_tree_sum)
## THE TALL BODY IN THE PATH (the Developer 2026-11-07, LASERJAGD report #4, "what was 01 doing here, he had no kills":
## 01 and 02 flew the strike's first pass at the laser floor, 13-14 m, straight through the Destroyer-class's backs (up to 20 m),
## lost both legs and went home; "dont just have the AI ram them into destroyers", "its up to them, based on pilot
## experience and skill"; and "thats the point of the low laser ceiling though to create this pressure"). Every NOE
## formation flight, every mission (the shared layer): a Destroyer-class or a Grappler-class standing in its line,
## taller than its feet, is read (how early and how cleanly: the pilot's PILOT CLASS "hd", HardDash's skill) and
## answered one of two ways:
##   HOP over it, where the cap leaves room over its back (no ceiling, or the Laser-class can't see there): fine;
##   JINK round it under the cap: the answer under a low ceiling. Off its line to the side, a hard lateral push that
##     never brakes (MISSION_RULES 2: the turn is the speed's, capped at FORMATION_TOP like any slot chase), then back
##     into the slot once past.
## A jink that can't make it in time leaves the LAST RESORT: up over the cap, into the Laser-class's sight, the
## exposure rule as ever (_exposure: no exemption, no shorter charge). A skilled pilot only takes it with the ram
## otherwise certain (DZA_LAST_TTI); a rookie may panic-hop it from the start (a misjudgement), or read it late and
## clip it anyway. The cap itself is untouched. --dza=old: the old flight (no reading: straight through under a cap).
## --dzalog: DZA lines. Counts per PILOT CLASS in dza_stats (tests: the debug scene dza_strike, scripts/dza_test.gd).
const DZA_SEE := Vector2(0.6, 2.4)  # s of look-ahead: a green pilot .. the best (lerped on sk "hd"; a rookie reads late: the Developer, "rookies are bad at flying")
const DZA_NOTICE := Vector2(0.35, 1.0)  # chance a think (0.3 s) it's noticed, once in the look-ahead
const DZA_ACC := 75.0  # m/s^2: the jink's lateral push at its cleanest (x DZA_CLEAN by skill)
const DZA_CLEAN := Vector2(0.6, 1.0)
const DZA_MARGIN := 7.0  # m past its body's radius it aims to pass (the TSF's half-width and a little)
const DZA_HOP_CLEAR := 2.5  # m over its back the feet go on a hop
const DZA_LAST_TTI := 0.85  # s: a skilled pilot's last resort over the cap only this close, the jink impossible
const DZA_COME := 30.0  # m/s more look-ahead for what's coming the other way (a Destroyer-class's charge: up to 56)
## BESIDE THE LINE (2026-11-14, the other flight's RAMs on LASERJAGD's kill_in): a body just off its line is read too (x its
## speed: 0.2 s of drift), so a surging herd or the formation's curve can't slide it into the line too close to go round;
## already clear of it, the jink's hold keeps the slot's pull from drawing it in (need 0).
const DZA_WIDE := 0.2
const DZA_MISJUDGE := 0.6  # x (1 - hd)^2: the chance an encounter is misjudged (a panic hop under a ceiling, or too small a jink)
## THE PANIC HOP (the Developer 2026-11-17: "balance it so they die by other deaths, e.g. dodging a destroyer but going too
## high above a laser ceiling"): a misjudged encounter is a panic hop more often than a short jink (DZA_PANIC_SHARE, a green
## pilot .. the best; was 0.5 for all), a rookie's late read too (DZA_LATE_HOP, was 0.4); and the hop overshoots its back
## (DZA_OVERSHOOT m) and hangs there past it (DZA_HANG s) by how green she is (_dza_panic = 1 - hd): long enough for a
## Laser-class charge (_exposure, its warning call first). The Destroyer-class missed; the lasers didn't.
const DZA_PANIC_SHARE := Vector2(0.8, 0.5)
## THE OPEN LANE's look (the Developer 2026-11-17: "a grappler high swipe catching them"): the chance she looks down the
## lane she's jinking into before going (a green pilot .. the best; was 0.5 .. 1.0). Unlooked, a rookie jinks round the
## Destroyer-class straight past a Grappler-class at its high swipe's height.
const DZA_LOOK := Vector2(0.2, 1.0)
const DZA_LATE_HOP := 0.7
const DZA_OVERSHOOT := 14.0
const DZA_HANG := Vector2(1.2, 2.8)
var _dza_panic := 0.0  # this encounter's over is a panic hop: 1 - hd (0 a reasoned one)
var _dza_hang_t := 0.0  # s left hanging up there after it
var _dza_hang_y := 0.0  # (world height it hangs at)
static var _dza_old := "--dza=old" in OS.get_cmdline_user_args()
static var _brk_off := "--wing-break=off" in OS.get_cmdline_user_args()  # (BREAK TO SHOOT off: the old formation flight, for before / after)
static var _dza_log := "--dzalog" in OS.get_cmdline_user_args()
static var dza_test_cap := NAN  # (tests: the cap forced to this many m over the ground: dza_test.gd's laser ceiling)
static var dza_stats := {}  # (tests) PILOT CLASS -> {hop, jink, over, ram}
static var _dza_dbox := Vector3.ZERO  # (the Destroyer-class's solid extent: half-width, top, half-length; from Swarm.D_BOXES)
var _dza_c := {}  # the body it's answering (a creature), {} none
var _dza_b := {}  # ...its formation, when it's still in the mass (its place is the formation's + its offset)
var _dza_mode := ""  # "hop" | "jink" | "over" (the last resort, up into the Laser-class's sight)
var _dza_side := Vector3.ZERO  # the jink's way (flat unit)
var _dza_clear := 0.0  # m off its line to pass at
var _dza_behind := 0.0  # m its body reaches back past its middle along the line (its tail: clear of that before the slot)
var _dza_top := 0.0  # world height of its back
var _dza_k := 1.0  # the jink's push, this pilot (DZA_CLEAN)
var _dza_seen := {}  # creature id -> true: noticed this encounter (a rookie's late read: a roll a think till then)
var _dza_hit_ms := 0  # (the ram count's dedupe: one contact, one ram)
var _dza_o := Vector3.ZERO  # (_dza_scan's origin this call: its own place, or THE OPEN LANE's jinked line)
## ROUND THEM IN THE AIR (2026-12-27, for 0.8.0): under a Laser-class's sight a jump, a drop off a hop or a dash went dead straight, at
## the height of the Destroyer-class's bodies, into whichever came across it. Off its feet or dashing, a pilot with the hands for it reads
## where each will be as they meet and bends its way round (_round_read, every think; _round_tick). --wing-round=off: straight on.
const ROUND_HD := 0.3  # sk "hd" under this: they don't
const HD_LATE := 0.85  # s to a charge: less, and it's the quick dash (_dz_read)
const ROUND_T := 1.4  # s ahead
const ROUND_GAP := 9.0  # m past its body
const ROUND_ACC := 80.0  # m/s^2, x DZA_CLEAN by skill
static var _round_off := "--wing-round=off" in OS.get_cmdline_user_args()
var _round_side := Vector3.ZERO
## ITS BACK STILL UNDER IT (2026-12-27; measured: 10 of the 13 first bad blows on gun + sword PILOTs): up over a charge, then called down by
## a Laser-class's warning onto the very back that was passing. It stays just over it till it's by, the charge allowing. --wing-back=off.
const BACK_T := 1.0  # s ahead
const BACK_CLEAR := 3.0  # m over it
const BACK_EXPOSE := 0.55  # of the charge: then down whatever's there
static var _back_off_f := "--wing-back=off" in OS.get_cmdline_user_args()
var _back_y := -INF
## and a hop begun too late to clear it (17 m up in under a second) went up into it: off its feet no more by then, the quick dash aside.
const HOP_LATE := 0.3  # s (Swarm.destroyer_charging's horizon, 30 m on)
var _hop_late := false
var _dza_wide := 0.0  # (_dza_scan's extra m beside its line this call: BESIDE THE LINE)
var _dza_sp := 0.0  # (its flat speed this think: WHERE IT WILL BE)
## Destroyer-class awareness (the README's lesson: never meet it head-on, get behind it). Each think
## the pilot reads the stream's charges (Swarm.destroyer_lanes: heading, speed, time to contact):
## its fight spot shifts out of any lane a charge is coming down (early, DZ_SEE s out), and a charge
## that's on it anyway gets the dash (the player's Alt-dodge: DASH_V for DASH_T, then the cooldown)
## off its line, to the side that's clear of the others, plus the hop over it (_vertical). Human
## timing: a charge is acted on only DZ_REACT s (x the pilot's react) after it was first seen, and now
## and then the read is wrong (the worse side, DZ_ERR x react). Not in a berserk charge, a scripted
## climb or a story's own fate (story_alt: the gallop), nor down, pinned or out of thrust.
const DZ_LANE := 34.0  # m either side of a charge's line: in its lane (frill and body box ~9 m, our own width, a margin)
const DZ_SEE := 6.0  # s out a charge is read and stepped aside from
const DZ_DODGE := 2.2  # s to contact: dash out of it now
const DZ_REACT := Vector2(0.4, 0.8)  # s from first sight to acting on it (x sk react)
const DZ_ERR := 0.1  # a veteran's chance to misread the way out (x sk react)
const DZ_SHIFT_MAX := 80.0
const DZ_DOWN_MAX := 14.0  # s a tough story pilot stays down at most while Destroyers mill about on it
var _dz_seen := {}  # Destroyer id -> [first seen (_t), this pilot's reaction delay for it]
var _haz_shift := Vector3.ZERO  # ...out of the ground to stay off (wingman_wits.gd)
var crest_hold_t := -100.0  # when a pick last passed over a Destroyer-class's crest (wingman.gd: CREST_SAVE_CLS)
var _look_shift := Vector3.ZERO  # ...to where it can see them (wingman_wits.gd)
var _dz_shift := Vector3.ZERO  # the fight spot's shift out of the lanes (flat)
var _dz_dash := 0.0  # s left of a dash
var _dz_dash_cd := 0.0
var _dz_rising := 0.0  # s left of the dash out from under them as it got up (rising())
var _dz_dir := Vector3.ZERO
## THE BRACE (for 0.8.0, the Developer 2026-12-27: "brace charges, that kind of thing"): a single Destroyer-class's charge met
## head on, not dodged, by a pilot with the kit and the nerve for it: the Type-92 raised, or both hands (or both swords) on the
## guard. It stops on its feet, turns onto the charge and holds; the blow itself is the player's own rule (ShieldAI.destroyer_shove,
## Swarm.sword_brake). wingman_core.gd _brace_try. --wing-brace=off: as before, always the dash.
static var _brace_off := "--wing-brace=off" in OS.get_cmdline_user_args()
const BRACE_SEE := 2.4  # s out it makes up its mind
const BRACE_TURN := 2.8  # rad/s it comes round onto the charge
const BRACE_OFF := 20.0  # m off its line at most: further, it's going by
var brace_id := -1  # the Destroyer-class it's braced for (Swarm's id), -1 none
var brace_kit := ""  # "shield" | "sword"
var braces := [0, 0]  # (tests) set for, caught
var _brace_end := 0.0
var _ram_plan := Vector2.ZERO  # the charge caught on the blade: SwordCqb.brake_plan's (m/s, s); ZERO none
var _ram_dir := Vector3.ZERO
var _ram_age := 0.0
var _ram_next := 0.0
var dz_dodges := 0  # (tests: dashes out of a charge)
var _dz_log := OS.get_cmdline_user_args().has("--wingdodgelog")
static var dz_on := not OS.get_cmdline_user_args().has("--no-wingdodge")  # (tests: --no-wingdodge, the A/B: the old hop-only AI)
## A Destroyer-class charging down on it (Swarm.destroyer_escape): the flat way off its line, ZERO when
## none. Every think; the pilot jinks that way flat out (fight, formation or post) before anything
## else: under the town's laser ceiling a hop over the charge is capped below its 17 m back, so
## stepping off the line is the only sure way (the autopilot's APDODGE, the player's own first move).
var _d_esc := Vector3.ZERO
var _d_seen := 0.0  # s it's been seen coming (a pilot reacts after sk.react x D_REACT)
const D_REACT := 0.35
const D_JINK := 62.0  # m/s off the line
var dodges := 0  # (tests: Destroyer sidesteps started)
const DOWN_CALL_GAP := 15.0  # s: "I'm down!" (and the wing's reaction) at most this often per pilot
var _near_n := 0
var _box_sides := 0  # of the four quarters round her, how many have those BETA in them (boxed in: 3+)
var _check_t := 1.0
var _panic_t := 0.0
var _sd_t := -1.0  # self-destruct countdown
var _eject_at := -1.0  # sdeject: eject when the countdown reaches this
## The self-destruct was set because the BETA had this machine (clinging on, pinned under them, or
## downed with them at the hull): if the wing gets them off in time and the machine can still fight,
## the pilot stands it down (_sd_abort_tick). Never a story's (scripted) pilot.
var _sd_rescuable := false
var _sd_clear_t := 0.0  # s with nothing on the hull, the countdown running
var _sd_unfit_said := false  # (the log: a crippled machine's countdown runs on, said once)
const SD_ABORT_CLEAR := 0.4  # s clear of clingers before the pilot believes it
const SD_ABORT_TORSO := 0.25  # the torso above this share of its armour...
const SD_ABORT_LEG := 0.2  # ...and each leg above this: a machine that can get up and fight
var _doom_t := -1.0  # both jump units gone
var _end_t := -1.0  # lasered / being eaten: seconds to the end
var _end_cause := ""
var _charge := 0.0  # Laser-class charging on us (while panicking above the ceiling)
var _land_t := -1.0
var _trail_t := 0.0
var _prev_vel := Vector3.ZERO
var _parts_hash := 0  # (parts.hash() last put on the model, and that model: update)
var _parts_model: MechModel = null
var _tank_hash := 0  # (parts.hash() _tank was worked out for: _burn_estimate)
var _tank := PackedFloat32Array([1.0, 0.0, 100.0, 100.0])  # imbalance burn, leak rate, leak floor, cap
var _mech_pos := Vector3.ZERO
var _eject_from := Vector3.ZERO  # (where the machine was at the J: the pod's RANGE is planned from here; _mech_pos follows a hulk falling out of the air)
var _hulk_v := Vector3.INF  # the machine left behind falling (ejected in the air): its velocity; INF on the ground
var _hulk_off := Vector3.ZERO  # its model's offset from _mech_pos
var _pod: Node3D
var _eject_plan := {}  # EjectPod.plan at the eject
var _eject_t := 0.0
var _figure: Node3D
var _mech_dead := false
var _burn_t := 0.0  # shot down: the next puff of fire off the falling hulk
## Story missions (scripts/story.gd) script this pilot's fate: never cracks on its own, damage
## never takes the machine below STORY_FLOOR of a part, and it dies only when the story says so
## (story_end, story_crash, a scripted laser or breach).
var scripted := false
## A story pilot the story never kills (Story Mission 2's Zero wing: the story flight's "tough"):
## knocked down, they lie there a moment, throw off what's on them and get back up (never
## breached, never crushed where they lie).
var story_tough := false
var _tough_down := 0.0
## A scripted pilot's hits scaled (THE CAPTAIN'S WING: Kurenai's machine takes the grade's share of
## each hit, scripts/sortie_captain.gd; her damage is what orders the early recall).
var story_dmg_k := 1.0
const STORY_FLOOR := 0.3
## Story (FIREFLIES' "flight_hurt", on top of story_tough): the rookie takes punishment you can see
## without dying of it before its scripted end: an arm or the head shot away (one arm always left)
## and smoking, knocked down by a Grappler-class, pinned and swamped by Tank-class. Down, it stays
## down (on the radio, panicking) until the BETA are cleared off and away from it (the player can
## save it) or HURT_UP_MAX s have passed; then it's up again, with thanks if it was a close one.
var story_hurt := false
var _hurt_at := -100.0  # (the last Grappler knock-down: HURT_GAP s before another)
var _hurt_chk := 0.0
var _smoke_t := 0.0
var _thanks_due := false
## Their calls for help (onme_ / downed_), throttled: once when an episode starts (latched, pinned or
## down), one repeat after HURT_REPEAT s if it's still going on and the radio is quiet; never two
## from the flight within FLIGHT_CALL_GAP s, never the same take twice running.
var _ep_n := 0
var _ep_t := -100.0
static var _flight_call_t := -100.0
static var _flight_call_last := ""
const HURT_REPEAT := 25.0
const FLIGHT_CALL_GAP := 16.0  # (12 till 2026-10-18: the Developer's report #2, too much spam about mates being downed)
const HURT_GAP := 18.0
const SWAMP_GAP := 40.0  # s: a story rookie swamped by Tank-class goes over at most this often...
const SWAMP_FLIGHT_GAP := 14.0  # s: ...and the flight, one of them at most this often (real seconds: the whole flight's clock)
var _swamp_at := -100.0
static var _flight_swamp_t := -100.0
var _swamp_thrash := 0  # (tests) swamps thrashed off instead of a knock-down
const HURT_KNOCK_P := 0.35
const HURT_UP_MIN := 3.0
const HURT_UP_MAX := 16.0
const HURT_CLEAR_R := 35.0
var story_park := false  # standing on the apron, engines idle
## Parked, but moved by what it stands in (THE SEAWALL's box hangar, SeawallHangar: the walk up its lane onto the catapult's plates,
## the run down the rails): {"at": feet, "vel", "yaw", "thr": the units' throttle, "crouch", "ride": braced on the plates}; {}: stood still.
var park_drive := {}
var _bomb_hold := false  # bombs about to fall near us: holding high over the run (Bombing.threat_near)
var story_alt := -1.0  # >= 0: hold this height above the ground (the climb), lasers or not
var fight_hover := 0.0  # > 0: in jump mode it fights up on its units this high over the ground (a story beat's "hover"), under the ceiling
var flank := Vector3.INF  # jump-mode spot on the leader (INF: the FLANK table)
## THE FLIGHT LEAD'S ORDERS (scripts/lead_orders.gd): the order it's under ("" none), the lead that gives it to fly on (null: its
## usual one), its spot on it (INF: its usual one), and how far out of that spot its fight may take it (m, < 0: its usual reach).
var order_mode := ""
var order_lead = null
var order_flank := Vector3.INF
var order_push := -1.0
var pair_flank := Vector3.INF  # THE PAIRS' loose spot on its lead (WingPairs; used only with no mission flank), INF none
var leaking := 0.0  # > 0: propellant venting (a plume behind it)
var _leak_t := 0.0
## A holed tank made real (a story's "leak" with a drain: FIREFLIES' Morishita, the Developer 2026-10-18 "develop that
## so she literally can't fly further"): this machine's propellant is the truth, not an estimate. leak_rate %/s
## vents on top of the burn; under SPUTTER_AT the units cough (thrust cutting out and back, the plume flickering:
## sagging, losing speed); at 0 they flame out for good (flamed_out): no thrust, no NOE, no hover, it comes down
## and stays on its legs. Nothing else uses it: every other wingman's propellant stays the estimate.
var fuel_real := false
var leak_rate := 0.0
var flamed_out := false
var _sput_on := true  # (sputtering: the units lit now)
var _sput_t := 0.0
var sputters := 0  # cut-outs so far (the logs)
const SPUTTER_AT := 15.0
var _crash_t := -1.0  # flying it into the ground: seconds since it started going in
var label := ""  # a story wingman's roster label (e.g. "05")
var haf := false  # ordered into High Altitude Flight (scripts/haf.gd): flat out, high, in formation
## Story: a post in a perimeter (world x/z; INF: none). In jump mode the pilot holds it on its
## feet, a step or two either side, facing `story_face` (outward) when nothing's in its sights,
## and picks targets in its own sector first. Berserk: the post is where it's charging to.
var story_post := Vector3.INF
var story_hover := 0.0  # (a post in the air: this many m over the ground, on the units: THE SEAWALL's rear job, SeawallSite.rear_post)
var story_face := 0.0
## How far round itself it looks for something to shoot at, besides 420 m round its lead: OWN_LOOK m, or OWN_LOOK_FAR up to tick
## far_look (THE SEAWALL's machines moved along the wall, far from their lead: Story._line_posts_tick keeps it going).
const OWN_LOOK := 300.0
const OWN_LOOK_FAR := 420.0
var far_look := 0
var rearming := false  # off to a supply (FlightNav.Rearm.send: story_post is the truck / the bay): on her legs to it, whatever the flight's doing
## Sent after a group's Laser-class (LASERJAGD's hunt team, scripts/resupply.gd: its post rides the
## herd): that swarm nest's Laser-class are its targets first, out to PICK_R wherever its leader is.
var hunt_nest := -1
var focus_c: Dictionary = {}  # (OtherWing's hunt: this one first, if she can bite it: FOCUS_SCORE in the pick)
const FOCUS_SCORE := 300.0
var focus_blob := -1  # (OtherWing's hunt: this Laser-class group's first, however far from the lead, like hunt_nest)
## THE KILL DOCTRINE (scripts/kill_doctrine.gd; the Developer 2026-10-26: "they shouldn't just land in the swarm and try to
## fight"): "" none; "strike": she stays in her NOE slot through the kill (never jump mode, never the legs), over the
## herd at the laser floor at least; "grind": the jump-mode fight hovering low on the units (GRIND_H, legs only when the
## tank's under GRIND_FUEL), her ENGAGE push held to GRIND_PUSH_MAX off her slot, kiting back from a Grappler- or
## Destroyer-class inside KITE_R (and out of a crowd round her) at KITE_V; no blade unless dry. Story.kd hands it out
## after the lead's call (ORDER PACE) and takes it back at the beat's end.
var doctrine := ""
const GRIND_H := 16.0  # m over the ground (the laser ceiling caps it, never under the laser floor)
const GRIND_FUEL := 12.0  # % propellant: under it, on the legs
const GRIND_PUSH_MAX := 90.0  # m at most out from her slot toward a threat
## THE FRAY (the Developer 2026-10-27: "the AI doesn't have to be GLUED to formation ... formations get messed up the
## longer fighting goes on, people move out of position"): in a doctrine kill her push off her spot grows with the
## time she's been in it, FRAY_M more a minute up to FRAY_MAX, x FRAY_CLS by her class (a rookie drifts, an ace keeps
## her place and breaks it when she means to). fray_t is the kill's clock, reset with the doctrine.
const FRAY_M := 45.0
const FRAY_MAX := 160.0
const FRAY_CLS := {"ROOKIE": 1.5, "PILOT": 1.2, "VETERAN": 1.0, "ACE": 0.6, "KENSEI": 0.5}
var fray_t := 0.0
var _tough_chk := 0.0  # (_update_downed: the next look for Destroyer-class before getting up)
## The fight's front (a doctrine kill: the Laser-class group being hunted, set by Story._kd_tick): her flank spots
## are laid out facing it, so "up front" is toward the BETA, not wherever the lead happens to be heading. INF: the lead's.
var face_at := Vector3.INF
const KITE_R := 140.0
const KITE_V := 48.0
const KITE_CROWD := 5  # this many in reach round her (_near_n): out of them too
const STRIKE_PICK_R := 420.0  # m: the strike picks its Laser-class from this far out on the run in (600 till 2026-10-26 late: THE SCREEN)
const LZ_PICK_R := 380.0  # m: any other doctrine picks a Laser-class no further off than this (THE SCREEN, the Developer 2026-10-26)
var _kite := Vector3.ZERO  # (flat, unit) away from the big one closing / the crowd: the grind's step back
## THE KILL PRESSURE (scripts/kill_pressure.gd, Story.kp; docs/laserjagd_v2.md "THE KILL PRESSURE"): set by the kill's
## shared pressure system, counted down there. kp_sag: s left drifting too low on the grind (a green pilot's mistake,
## called first: "I'm too low! Pulling up!"); kp_late: s left of a late break off a Grappler- / Destroyer-class (no step
## back from it, called); kp_back: (flat, unit) the low-fuel drop back: her spot KP_BACK_D behind the lead, away from the
## herd, landing there once the tank's under GRIND_FUEL. call_log: her last calls [_t, id] (THE FAIR DEATH AUDIT).
var kp_sag := 0.0
var kp_late := 0.0
var kp_back := Vector3.ZERO
const KP_SAG_H := 2.5
const KP_BACK_D := 320.0
const HERD_HOP_N := 3  # BETA within CROWD_R: up on the units (fuelled, whole, not on the blade)
const HERD_HOP_H := 16.0
var _hop_t := 0.0
var _hop_n := 0
var _down_n := 0  # (LOOK_DOWN: how many where it would come down)
static var _hop_off := "--no-herd-hop" in OS.get_cmdline_user_args()  # (tests: the A/B)
const HERD_HOP_FUEL := 20.0
## THE GROUND UNDER IT (0.8.0; measured: nine in ten downings of a VETERAN over a big herd began with it sinking back off the
## units into the BETA, at 97 % propellant, and hovering at HERD_HOP_H, inside a Tank-class's leap): a pilot with the class looks where
## it would come down, and stays up over them while the propellant lasts: [BETA within KillDoctrine.HERD_R of there, m up].
## (a leap gets at feet 35 m up: an ACE stays over it, a VETERAN at its very top; a ROOKIE looks at nothing). The ceiling caps it.
const LOOK_DOWN := {"PILOT": [9, 24.0], "VETERAN": [5, 34.0], "ACE": [3, 38.0], "KENSEI": [3, 38.0]}
const LOOK_DOWN_T := 0.8  # s of its way on: where it would come down
static var _down_off := "--wing-lookdown=off" in OS.get_cmdline_user_args()
## UNDER THE BEAMS (0.8.0; measured: most of a gun pilot's laser deaths began with a Destroyer-class: up over its line to 26 m, a 10 m
## ceiling, then an air dash that held that height for two seconds of the charge): a VETERAN and up with no room to hop goes round it under
## the ceiling (_d_esc, the dashes), up only from one about to hit (LOW_LAST s), and an air dash comes down under the ceiling as it goes.
var missiles = null  # (WingMissiles: a mod's missile launcher on this machine and the AI for it; null: none)
var _ms_model = null  # (the model it was looked for on)
const LOW_ROOM := 22.0
const LOW_LAST := 0.9
var _d_last := false  # (one of them on it within LOW_LAST)
static var _low_off := "--wing-low=off" in OS.get_cmdline_user_args()
var call_log: Array = []
var _crowd_mid := Vector3.INF
var hold_fire := false  # the story's "hold your fire": it tracks, it doesn't shoot (unless one is on it)
var cease_fire := false  # with hold_fire: not even one that's on it (the story's retreat: guns cold, running)
var berserk := false  # charging out, firing everything it has
## Story: stand easy now, whatever is still about (a lull: the flight sounding off after a fight). The
## usual idle rule wants nothing awake within CALM_R; this one only wants One stopped (Story "settle" cue).
var story_settle := false
var breach_line := ""  # the story's own scream for the breach (else breached_<cs>)
var breach_cut := 0.0  # > 0: the breach scream is cut off (the radio dies) this far into it

## How well this pilot flies and shoots. Every wingman is a VETERAN (all factors 1, extras 0:
## exactly the behaviour other missions always had) unless a story gives it a "skill" block
## (data/missions/story_01.json: the rookies). set_skill() takes any subset of these keys:
##   react      x the delay before firing on a new target      aim_turn   x how fast the aim swings
##   wobble     x the aim's tremor                             spread     + random spread (rad)
##   lead_err   a per-target aim bias (rad: leading it badly)  fire_cone  degrees off before it fires
##   poor_pick  chance a new target is just whatever's nearby  steer      x formation pull (lag)
##   damp       x formation damping (< 1: overshoots its slot) drift      x formation / weave wander
##   fight_accel x jump-mode acceleration                      order_lag  s before it follows One's mode change
##   hesitate   chance per second (fighting) of a muddled 0.6-1.6 s stall, maybe the wrong way
##   freeze     chance per second of freezing up with a Grappler-class close
##   fidget     x the jump-mode weave round its flank spot and the "keep moving" floor under it (1: the
##              usual restless veteran; Story Mission 2's Zero wing fly 0.3: they hold their spot and
##              move with the lead, the Destroyer-class dodge (_dz_read, _d_esc) still on top)
## The moves (PILOT CLASS, data/pilot_ranks.json; the defaults are what every wingman always did):
##   dash       chance a Destroyer-class charge it reads gets the dash at all (a rookie: rarely)
##   qd_chain   dashes chained per evasion: QUICK DASHES, QD_GAP s apart, before the full cooldown
##   qd_combat  combat quick-dashes per second with BETA within QD_R (an ace spams them)
##   jink       x the chance it reads a Grappler-class's slam and jinks
##   chaff_at   s with a Laser-class charging on it before the chaff goes
##   flank      0-1: aggressive flanking (its fight spot wider and further forward of the lead)
##   shake      x the cadence of the dodges that shake clinging Tank-class (< 1: faster)
##   guard      shots a second it spends shooting Tank-class off a flight mate they cling to (0: none
##              beyond main.gd's peel of a mate down or pinned): a veteran watching the rookies' backs
##   hd         0..1 how well it uses the HARD DASH (HardDash, the player's Alt + way; the Developer 2026-10-25:
##              "the more skilled the pilot, the more appropriate the use"): see _hd_think
## THE STRIKE'S BURN-AND-TURN (the Developer 2026-10-29: the wing "just fly past and do a very wide circle with little
## shooting ... NOE in, then immediately turn around and fire"): in the strike (doctrine "strike", her NOE slot over the
## pack) a pilot's guns bear only forward, so on a lap they fired for the second or two over the pack. Once the pass has
## put FLIP_N+ BETA behind her within FLIP_R (and fewer ahead) she swings the hull round at the rotation burn's rate and
## flies on backwards, firing back over the pack, till they're out of reach or ahead again (tr_flip: the trailer's
## flip, the same yaw rule). Graded (sk "reverse": the chance a think that she does it; "blind": the chance a think she
## flips without checking what's ahead of her): a veteran turns at once and looks first, a rookie late or never, and
## now and then with BETA still ahead, flying backwards into them. --fliplog: FLIP lines; --flip=off: the before.
const FLIP_R := 380.0
const FLIP_N := 3
const FLIP_HOLD := 0.6  # s each look holds it (the thinks are 0.3 s apart)
var flip_n := 0  # (tests) burn-and-turns
static var flip_log := "--fliplog" in OS.get_cmdline_user_args()
static var flip_off := "--flip=off" in OS.get_cmdline_user_args()


const VETERAN := {"react": 1.0, "aim_turn": 1.0, "wobble": 1.0, "spread": 0.0, "lead_err": 0.0, "fire_cone": 4.0,
	"poor_pick": 0.0, "steer": 1.0, "damp": 1.0, "drift": 1.0, "fight_accel": 1.0, "order_lag": 0.0, "hesitate": 0.0, "freeze": 0.0,
	"fidget": 1.0, "dash": 1.0, "qd_chain": 1.0, "qd_combat": 0.0, "jink": 1.0, "chaff_at": 0.6, "flank": 0.0, "shake": 1.0, "guard": 0.0, "hd": 0.7, "reverse": 0.6, "blind": 0.0}
## The PILOT CLASS this wingman flies as ("" = none given: a story's own skill block or a veteran's).
var pilot_class := ""
## THE PILOT'S OWN AI (list item 36, PilotRanks.own: a roster pilot's or the custom pilot's own blocks; set_own):
## own_skill is laid over every skill block set_skill is given, own_melee over the class's blade block (MeleeAI.setup);
## style_range its fighting distance ("close" | "mid" | "long"; "": its flight's squad_style, else mid: fight_range), and
## style_blade the chance it takes up the blade when something big comes close (-1: the class's / ace style's, MeleeAI.WANT).
var own_skill := {}
var own_melee := {}
var style_range := ""
var style_blade := -1.0
## The mission's "squad_style" (main_core._formation_flanks, from the mission data; a game operation's change): "close" or
## "ranged" for the player's flight, or {flight: style} ("wing", "other", "relief", "orbital"). Each pilot's own range wins.
static var squad_style = ""
## The mission's "wing_speed" (a custom mission's WINGMEN'S SPEED), m/s: the fastest the player's AI wingmen cruise, holding their slots in
## NOE. INF: none. Off while there's BETA within CALM_R, in a panic, hurt or going home, and in HAF (wing_top).
static var wing_speed := INF
const SQUAD_RANGE := {"close": "close", "ranged": "long", "long": "long", "mid": "mid"}
static var _style_test = null  # (tests: --wing-style=<slot>:<range>[:<blade>],...; read on first use)
static var _style_log := "--wingstyle-log" in OS.get_cmdline_user_args()  # WINGSTYLE lines: range, ENGAGE spot, nearest BETA
var _style_log_t := -100.0
const QD_R := 110.0  # m: BETA this close and a pilot with qd_combat quick-dashes out (a chain carries on with them within twice that)
const QD_GAP := 0.15  # s between the dashes of a chain
var _chain_n := 0  # dashes in the chain under way
var _last_dash_t := -100.0
var _qd_sgn := 1.0
var qd_count := 0  # (tests) combat quick-dashes
## THE HARD DASH (HardDash: the player's move, the same profile, costs and cooldown; the Developer 2026-10-25). One
## rule for every wingman in every mission (_hd_think, each think): a skilled pilot (sk "hd", PILOT CLASS) goes at the
## right moments, at once: off a Destroyer-class charge's line (_dz_read), out of a Tank-class swarm boxing it in or
## clinging to it ("breakout"), off a Laser-class's sight line down onto the deck ("laser"), in on a blade's foe for
## the lunge ("lunge": it brakes in reach, MeleeAI cuts); and keeps a fuel reserve (HardDash.ai_reserve). A green one
## goes late (a small chance a think), into trouble now and then when rattled ("blunder": any way, BETA or not), and
## burns what it needed. Emergencies (the charge, the swarm, the laser) are instant; the lunge and the blunders wait on
## an order being said (ORDER PACE: go_delay). --wingdodgelog: WINGHD lines.
var _hd_k := -1  # its way (HardDash.K_*), -1: none under way
var _hd_ph := 0  # HardDash.PHASE_*
var _hd_t := 0.0
var _hd_dir := Vector3.ZERO
var _hd_v0 := 0.0
var _hd_burn := 0.0
var _hd_thr := 1.0
var _hd_cd := 0.0
var _hd_skim := true
var _hd_why := ""
var hd_n := 0  # (tests) hard dashes
static var hd_stats := {}  # (tests) PILOT CLASS -> {why: n}: every wingman's hard dashes this run, by reason
var chain_count := 0  # (tests) chains of 2 or more dashes
var slam_jinks := 0  # (tests) Grappler-class slams read and jinked
static var qd_n := 0
var sk := VETERAN.duplicate()
var _sk_cone := deg_to_rad(4.0)
var _aim_bias := Vector3.ZERO
var _stall := 0.0  # seconds left of a stall (hesitation / freezing up)
var _stall_dir := Vector3.ZERO
var _order_t := 0.0
var _calm := false  # no BETA near or closing (checked every think)
var _lead_slow := false
var idle := false  # standing easy in its slot (see CALM_R)
## NOE auto-cancel, the player's rule (PilotMech._noe_still; the Developer, 2026-10-11: "when wingmates
## are idling around hovering, they should be in jump mode, not NOE mode"): in formation, it and One
## under NOE_SLOW_V for NOE_SLOW_T at NOE_STILL_AGL or higher: jump mode, hovering upright at that
## height; lower, under NOE_STILL_V for NOE_STILL_T: jump mode, down on its legs. Back to NOE when One
## or it is flying again (over 1.5 x NOE_SLOW_V). noe is false meanwhile (the pose, the thrust, the
## net state: remote machines show it too). Log: --stancelog (each wingman's speed and stance every s).
var slow_jump := false
var slow_jumps := 0  # (tests)
var _slow_h := 0.0  # the height it was flying at when it dropped out of NOE
var _sj_slow_t := 0.0
var _sj_still_t := 0.0
var _sj_down := false  # (NOE auto-cancelled low: stopped, it's down on its legs till it moves off again)
var _stance_log_t := 0.0
static var _stance_log := "--stancelog" in OS.get_cmdline_user_args()
static var _immortal_all := "--wing-immortal" in OS.get_cmdline_user_args()  # (tests only: the AI wing never dies)
## Per pilot (was the whole wing's, list item 39): nothing touches this one, no hit, no clinger, no beam (tests:
## --wing-immortal, SimBout). A MERC ACE is `undying` instead (below), hit like anyone.
var _immortal := _immortal_all
## THE MERC ACE (list item 39: PilotGen's merc_* hire, single player): never lost. Its hits land but leave each part at
## UNDYING_FLOOR of its armour at worst (no part shot away, the hull never through); what would kill it (a crush, a
## Laser-class beam, a Fort-class's barb) leaves it at that floor; a knock-down only puts it flat a moment (stun) and it
## gets up; nothing clings on; it never cracks, bails out or self-destructs. It fights on, damaged, to the end.
var undying := false
var hurt_k := 1.0  # the share of a hit's damage that lands (a mission maker's "armour": custom_missions/tsf_fit.gd)
const UNDYING_FLOOR := 0.15
const UNDYING_LASER := 45.0  # (a Laser-class beam on it: this off the hull instead of the kill)
const UNDYING_CRUSH := 60.0  # (run over flat by a Destroyer-class: this off the hull, flattened, up again)
const UNDYING_DOWN_T := 2.5  # s flat after what would have been a knock-down
var _idle_yaw := 0.0  # the slot's frame: One's heading when the wing stood easy
var _idle_face := 0.0  # where it looks while standing
var _threat_yaw := INF  # toward the nearest BETA formation within a few km (INF: none)
var _settle := false  # out of the deadband: walking back into the slot
var _shuffle_t := 0.0  # a rookie shifting its feet: seconds left
var _shuffle_v := Vector3.ZERO
## Story: seconds left fighting the controls at NOE (rolling, bobbing, sliding wide; story_crash ends it).
var struggle := 0.0
var struggle_k := 1.0  # how badly (1: a struggle; 2: barely holding it in the air)
## A scripted body (Prologue I's drills, scripts/drill_mimic.gd): while puppet.drives(self) the AI is
## off and puppet.drive(self, dt) moves and poses the machine.
var puppet: Object = null
## Something has hold of the dead machine and moves it itself (FortClass: run through on the stinger, flung).
var held_by: Object = null
## MELEE AI (scripts/melee_ai.gd, the Developer 2026-10-18): the Type-79 / Type-65 fight, made at the first
## tick for a V3 / Kagerou. While melee.engaged it moves the machine (foot / NOE drive-by / boost jumps) in
## _move_fight's place and _vertical's, the hull's turn and the guns stand aside; melee.defend is its parry
## and guard on the blows (take_damage). --no-melee-ai: none (tests: the before).
var melee: MeleeAI = null
var _melee_cls := "?"
static var _melee_off := "--no-melee-ai" in OS.get_cmdline_user_args()
## A HOSTILE TSF (a debug scene's "hostile": its MeleeAI drives it whole as the puppet, and goes for the player
## and the wing): no radio.
var hostile := false


static var _think_seq := 0
var _acc_log_t := 0.0


## THE LOADOUT'S GUNS (the Developer 2026-10-20: GUN SWEEPER, HEAVY SWEEPER, STORM VANGUARD; data/loadouts.json):
## what each pylon carries and whether a Type-92 takes a hand. pgun[i] (0 left, 1 right): "ac57" the 57 mm
## autocannon (armour-piercing slugs: the heavy targets), "t87" the AC Type 87-P (a machine gun: it fires with
## the hands' guns at anything, a GUN SWEEPER's four), "cannon" the mothballed 120 mm (old codes and tests),
## "" nothing to fire (the Type-79's pylon, an empty arm). ammo["cannon"][i] is that pylon's rounds.
## The shield's hand has no gun (no rounds, no spares): the other hand and the pylons fight.
var pgun := ["ac57", "ac57"]
var _pcool := [0.0, 0.0]  # the pylon machine guns' own cycle (they fire alongside the hands')
var shield_arm := -1  # the hand the Type-92 is on (0 left, 1 right), -1 none
var shield: ShieldAI = null
## The Type 87's other barrel (G, the player's alt_mode): the 120 mm APFSDS slug (2026-10-25; was HE), one
## six-round magazine a hand and no spares (Weapons.ALT_120: the player's rules, one round kills any BETA, the
## Destroyer-class from the front too). A wingman with no 57 mm on its pylons puts it on the big ones.
var he := [int(Weapons.ALT_120["mag"]), int(Weapons.ALT_120["mag"])]
## The fire selector (Weapons.FIRE_MODES), the AI's own discipline: AUTO close in, three-round BURSTS at range
## (_burst[i]: rounds of this burst fired), single aimed rounds far out.
var _burst := [0, 0]
## A Type-79 on its pylon is for the last resort only (the story's "flight_blade": "last_resort": Hotaru's
## cadets, the Lieutenant's word on melee): MeleeAI draws it only out of rounds, never on its own liking.
var blade_last_resort := false


var _long_gun := false  # (the Type 87 Support: one gun in both hands, the left entry unused)


var _col := Color.WHITE


## Tests: --wing-log prints each wingman's ground speed, mode and slot error once a second.
static var _wing_log := "--wing-log" in OS.get_cmdline_user_args()
static var _wearcheck := "--wearcheck" in OS.get_cmdline_user_args()  # (tests: MechModel.wear_audit twice a second)
var _wc_t := 0.0
var _log_t := 0.0
## Tests: --postlog prints each wingman on a perimeter post every 2 s: off its post, its target (STEEP: under
## its guns), its rounds fired, and the flight mates being eaten near it (the last stand).
static var _post_log := "--postlog" in OS.get_cmdline_user_args()
var _post_log_t := 0.0
## Tests: --wallwing-log (THE SEAWALL): each wingman every 2 s, its height against the walkway's top under it, its mode,
## its lead and the spot it's making for (the Developer 2026-12-05 #4: "my wingmates hovering behind rather than standing
## on the wall near me").
static var _ww_log := "--wallwing-log" in OS.get_cmdline_user_args()
var _ww_log_t := 0.0
## Tests: --idlewing-log, each wingman once a second: fight or formation, its job (tac, idle, rescue role, post / rear job),
## its target and the rounds it fired that second, its lead, and the player's state (on foot, in the pod).
static var _iw_log := "--idlewing-log" in OS.get_cmdline_user_args()
var _iw_t := 0.0
var _iw_shots := 0
var _slot_now := Vector3.INF  # (the last formation / fight spot it made for: the log)
var _wall_goal := Vector3.INF  # THE WALL'S SLOTS (Wingman._wall_slot): the walkway spot it's making for (y its top), INF none
var _ws_seg := -1  # (its lead's wall segment, kept while the lead's on it)
static var _ws_off := "--wall-slots=off" in OS.get_cmdline_user_args()  # (tests: the old slots, off the walkway behind the lead)
var _post_shots := 0
var _post_peel := 0
var _why := ""


## AI LOD (THE OTHER FLIGHT, scripts/other_wing.gd: an AI flight kilometres from every human): the whole
## pilot steps every lod_every-th tick with that many ticks' worth of time (the wing's own 0.3 s think,
## staggered by slot, as ever), and lod_k is its distance multiplier for the swarm's think-rate LOD
## (Swarm._tlk): the BETA round a far fight think as they would further off. 1 / 1.0: every tick.
var lod_every := 1
var lod_k := 1.0
## (perf pass 3: every AI machine gets the same LOD from main.gd's _ai_lod, by its distance to the nearest human;
## OtherWing's flights set lod_ext and run their own, as before)
var lod_ext := false
var _lod_acc := 0.0
var _lod_base := Vector3.INF  # (_lod_coast: where the coast began)
var _lod_xp := Vector3.ZERO
var _lod_st := 0.0  # (--half-ai: the stride the coast added)
var _lod_yr := 0.0  # (--half-ai: rad/s, its last tick's turn: carried on through the coast)
var _lod_y0 := 0.0
var _lod_n := 0
## (2026-12-10, the Developer's 40 fps dips in THE SEAWALL's hold) the tick it steps on: (physics frame + lod_phase) %
## lod_every == 0, the phases spread by Wingman.lod_spread so the machines on 2nd / 3rd ticks don't step on the same
## frames (by slot, slots 1 and 3 did: the wingmen's section 3.3 ms on those frames against 1.5).
## --wing-lod-phase=old: the old stagger, (its own count + slot).
var lod_phase := 0
static var _lod_phase_old := "--wing-lod-phase=old" in OS.get_cmdline_user_args()


## The node put at pos turned by rot (euler, YXZ as `rotation`) in ONE transform set, and none when it's there already:
## each set walks the machine's whole node tree (the perf pass 2026-11-04: position then rotation, then the spin's and
## the struggle's rotation.y += ..., were ~25-30 us a machine a tick, wing.xform). Compared with the node's own
## transform, not a copy: anything else that moved the node is put right the same tick, as before. "There already":
## within PLACE_EPS m and about a milliradian (a machine stood still, settling by hair's breadths: never seen, and its
## gameplay is all on pos / yaw).
const PLACE_EPS := 0.01


## The blind climb (escape) against the run out on the deck (retreat), when a pilot that can still fly cracks.
const ESCAPE_BLIND := {"hothead": 0.1, "grim": 0.1, "steady": 0.2, "joker": 0.3, "nervous": 0.5}
## Of the last resorts a cornered pilot takes, the share that tries the pod (eject, then the machine goes up).
const SD_EJECT_SHARE := 0.25


## The countdown set while cornered, and the machine's free again and can fly (up from under them, thrown
## clear, the clingers gone): no pilot rides a live self-destruct about the sky (the Developer 2026-10-16:
## "decided to self-destruct whilst flying away"). Up and fit for SD_FREE_T s: the rescue's abort; up but
## too badly hurt to fight: stood down all the same, and it pulls out (retreat).
const SD_FREE_T := 0.6
var _sd_free_t := 0.0
var _panic_forced := false  # (tests: start_panic's forced: the countdown as given, never stood down here)


## THE DRY RULE (the Developer's LASERJAGD report 2026-10-25 #10: "my squad ran out of ammo and just hung around on
## the ground and got murdered, there is no laser ceiling so they could have stayed higher"). Out of rounds means
## rearm or disengage, never stand there. A supply in reach sends her (Resupply's frame and canisters, REFUGEE's
## truck: FlightNav.Rearm, `rearming`); a blade fights (MeleeAI: its own out-of-rounds rule); otherwise, where the
## sky's open (the Laser-class ceiling DRY_ROOM m up or more: none at all once they're dead) and the tank can pay,
## she keeps her place in the fight up on the units DRY_H m over the ground, over every BETA's reach
## (Swarm.ATTN_REACH: a Tank-class's leap 35 m); under a low ceiling or short of propellant she withdraws on the
## deck (the retreat: away from them, back to our side; not a crack, Game.panics untouched) until a supply sends
## her, she has rounds again, or the flight's off the fight (formation flight: she rejoins). Her own call first,
## "I'm out of ammo!" (ammo_<cs>). Every machine's AI wing, every mission: this is the shared layer, not a mission's.
## Log: DRY lines.
const DRY_H := 50.0  # m over the ground she holds at, dry (Swarm.ATTN_REACH's highest is a Tank-class's 35 m)
const DRY_ROOM := 56.0  # m of open sky (the Laser-class ceiling over the ground) it needs
const DRY_FUEL := 20.0  # % propellant: under it, no hovering: she withdraws on the deck
var dry_up := false  # dry and holding high (_vertical)
var _dry_out := false  # (the retreat is the dry rule's: it ends on rearming, rounds, or the flight leaving the fight)


const CARRY_H := 14.0  # m: home with a pod in the hand, when the lead's height is no guide


## The laser ceiling is the same law for the AI as for you (the Developer, 2026-10-10: "shot out of
## the sky if they disobey"): feet above the Laser-class line of sight (LaserNet.feet_ceiling, the
## ground-hug FLOOR and the recharging Laser-class out of it, as the player's) and the one that sees
## it charges (CHARGE_TIME, x charge_scale); back under, the charge bleeds off at the player's rate;
## complete, the beam (fire_at_wingman: a real KIA). The panic climb and HAF have their own (the same
## rule); a story's scripted flight keeps its scripted fate.
## --wingceillog: once a second each wingman's feet over the ground against the ceiling there, and
## every charge start / beam (WINGCEIL lines).
var _expose_t := 0.0
var _unseen_t := 0.0  # s since she was last seen (LaserNet.GRACE)
var _xcall_t := -100.0  # (_t of her last laser warning call)
const XCALL_T := 10.0  # (4 s till 2026-10-29: the Developer, "teammates should stfu about me being up in the laser window rather than
# spam it": with eight in the flight the warnings never stopped. Once a charge, again only if it lasts 10 s)
const XCALL_DELAY := 3.0  # (the Developer 2026-11-19: "stop bark spam when i go above ceiling, it should fire once after a few seconds ~3 of me being above the ceiling, then have a long cooldown")
const XCALL_COOLDOWN := 45.0  # (s, shared by the whole flight: one warning, no second wingman right after)
static var _xcall_global := -1000.0  # (wall s of the last ceiling warning from anyone)
## THE HOLD (the Developer 2026-12-16: "yes if the beta are close enough to block LOS"): the player's LOS BLOCKED for the
## wing too. Over the burn ceiling, only a Laser-class with a line clear of BETA charges and fires (LaserNet.shooter_at:
## none in the line, none on her, none within POINT_BLANK_CROWD of her at point blank); every line blocked, it holds and
## the charge bleeds off as the player's does. Looked at every HOLD_EVERY s, and fresh right before the shot.
const HOLD_EVERY := 0.2
var _hold_t := 0.0
var _hold_by := -1  # the site with a clear line at the last look (-1: none, it holds)
static var holds := 0  # (tests) shots held at the last look
var _xover_t := 0.0  # (s she has been continuously over the ceiling; below it resets this, never the cooldown)
## True once: continuously over the ceiling XCALL_DELAY s and the flight's cooldown is spent.
func _xcall_tick(over: bool, dt: float) -> bool:
	if not over:
		_xover_t = 0.0
		return false
	_xover_t += dt
	var now := Time.get_ticks_msec() * 0.001
	if _xover_t < XCALL_DELAY or now - _xcall_global < XCALL_COOLDOWN:
		return false
	_xcall_global = now
	_xcall_t = _t
	return true
static var _ceil_log := "--wingceillog" in OS.get_cmdline_user_args()
var _ceil_log_t := 0.0
static var lasered_n := 0  # (tests) wingmen burned down by the exposure rule
static var ceil_us := 0  # (tests, --wingceillog) time in the wing's ceiling checks (4 a second each)
static var ceil_n := 0
static var _expose_nofire := "--wingceil-nofire" in OS.get_cmdline_user_args()  # (tests: the old behaviour, logged: WOULD FIRE)


## Chaff (the player's Y, the same load: one a sortie, no more): a Laser-class charging on us for
## CHAFF_AT s (not a ridge crest grazed for a moment), the canisters go out toward the one that sees
## us, the cloud between. It blooms ~1.6 s later: a beam through it diffuses (Chaff.blocks), the
## ceiling there rises and the charge bleeds off. On the network as the player's (Net.send_chaff).
## The call: chaff_0<n> (no take recorded yet: silent until one is).
var chaff_loads := 1
const CHAFF_AT := 0.6
## The pop-up (jump mode): a Laser-class hidden from the ground by a fold but in sight from POP_H m up:
## a hop over the line for a burst, back down before the charge on it reaches POP_EXPOSE of a full one
## (then POP_GAP s before the next). A Destroyer's charge is hopped the same way near a nest.
const POP_H := 16.0
const POP_EXPOSE := 0.55
const POP_GAP := 2.5
var _pop_for := {}
var _popping := false
var _pop_cd := 0.0
static var pops := 0  # (tests)
static var chaff_n := 0  # (tests)


## BREAK TO SHOOT (2026-11-14, the Developer: "no 2 sounds like it needs fixing": THE WATCHDOG's IDLE "notarget"). In NOE
## formation its hull follows its flight path and its guns bear FORM_FREE_YAW either side, so BETA in reach only off that
## arc were never shot: it sat out a fly-past. Weapons free with BETA within WingWatch.IDLE_R and nothing in its arc for
## BRK_WAIT (a green pilot .. the best, on sk "hd"), it leans its flight path toward the nearest for up to BRK_T, at
## BRK_ACC x skill, till its guns bear (a target picked), then the slot's pull brings it back. Never a brake (MISSION_RULES
## 2): a turn at speed. The Destroyer-class dodge and THE TALL BODY IN THE PATH go on top. One look a think, only once it's
## waited (_pg_near): nothing per frame but the steer.
const BRK_WAIT := Vector2(1.5, 0.5)  # s with nothing in its arc before it breaks
const BRK_T := 3.5  # s at most a break
const BRK_ACC := 70.0  # m/s^2 at its cleanest (x 0.8 .. 1.0 by skill)
const BRK_BEHIND := 0.35  # cos past which (about 110 degrees off its course) it lets one behind go: a fly-past's tail
const BRK_LOOK := 4  # the nearest this many checked for a sight line (the first in sight is the one it breaks for)
var _brk_w := 0.0
var _brk_t := 0.0
var _brk_dir := Vector3.ZERO
var brk_n := 0  # (tests) breaks taken
const BRK_HOLD := 2.0  # s it may hold its course on the target it broke for, till it fires
const BRK_ON := 0.8  # cos (about 37 degrees): near enough its course, no more turning
var _brk_hold := false
var _brk_shots := 0


## THE MOVEMENT LIMITS (docs/wing_ai.md, the Developer 2026-11-07). Whatever the move step chose this tick (formation
## flight, the fight, HOLD / ENGAGE, the retreat, the way home), the same limits, every frame, every mode. The vertical
## ones live in _vertical, run straight after this: the laser ceiling's cap (_laser_cap), never under the ground, the
## hop over a body's back. The flat ones live here:
##   1. NEVER INTO A BODY: THE TALL BODY IN THE PATH's jink (_dza_steer), which _move_formation already flies, now in
##      jump mode too (_dza_think reads the bodies on its line in either mode). The watchdog's RAM count on BEACHHEAD's
##      seed: jump-mode machines flying at 60-200 m/s into Grappler-class (2026-11-07).
##   2. SHARP TURNS THE PLAYER'S WAY, NOT BIG LOOPING ARCS (the Developer 2026-11-07: "they can hairpin if the situation
##      is suitable, use q+D, double S to brake, alt + dash as well, depending on their skill, so they dont just fly
##      around in big looping arcs all the time"). In NOE formation flight with its slot well behind it (the lead turned
##      back, it overshot), it may take THE TURN BURN instead of a wide arc: the rotation burn (Q+D: the hull whipped
##      round 180 in PilotMech.PIVOT_T, PIVOT_KEEP_NOE of the speed kept, PIVOT_PROP of the tank), flying on backwards
##      with the units now braking it, then boosting out the new way (the double-S brake and the boost: TB_ACC), and
##      back to its slot. Skill decides (PILOT CLASS "hd"): the chance a moment (a think) it's taken rises from
##      TB_CHANCE.x for the greenest to .y for the best, and only from TB_MIN_HD up does a pilot use it at all; below
##      that it flies the arc. Committed and short (at most TB_MAX s): never the wing sitting slow in a herd
##      (MISSION_RULES 2's note). The banned hairpin is the route's own corner (MISSION_RULES 1.2: FlightNav's PATH
##      AUDIT); a manoeuvre is not one. In jump mode the hull's own rotation burn (_turn_hull) and the hard dash
##      (_hd_think) are the sharp turns, as before.
##   3. NEVER SLOW NEAR BETA (MISSION_RULES 2): in NOE with a live BETA within LIM_BETA_R m it never flies slower than
##      LIM_FLOOR m/s, or 0.85 x its lead's speed if that's more (catching its slot after the fight, at full boost:
##      LIM_ACC m/s^2): it keeps its course and comes round to its slot at speed instead of braking in a herd (2.2).
##      Not during the turn burn (a committed manoeuvre, seconds long).
## Not for: a story's puppet, the park, a crash, no power, a hard dash or the blade's own footwork (each flies its own
## moves on purpose), standing easy (no BETA near anyway).
const LIM_BETA_R := 400.0
const LIM_FLOOR := 60.0
const LIM_ACC := 60.0  # m/s^2 (PilotMech.NOE_BOOST: the player's Shift)
const TB_REV := deg_to_rad(120.0)  # the way to its slot this far off its course: a reversal
const TB_SLOT_D := 150.0  # m: its slot at least this far off
const TB_V := 70.0  # m/s: at least this fast (slower, a turn is a turn)
const TB_ACC := 90.0  # m/s^2 the units brake and boost it the new way once round (the retro and the boost together)
const TB_MAX := 3.5
const TB_GAP := 4.0  # s from one to the next
const TB_CHANCE := Vector2(0.15, 0.85)  # chance a think, green .. the best (lerped on hd)
const TB_MIN_HD := 0.3  # a ROOKIE (hd 0.15) flies the arc
const TB_FUEL := 15.0  # % propellant it keeps back
static var _lim_off := "--wing-limits=off" in OS.get_cmdline_user_args()  # (tests: the old movement, for a before / after)
var lim_floor_s := 0.0  # (tests) seconds the speed floor held it up
var tb_n := 0  # (tests) turn burns
var rev_t := 0.0  # s its slot has been behind it, a reversal wanted (WingWatch's WIDEARC)
var _tb_t := -1.0  # s into a turn burn, -1 none
var _tb_dir := Vector3.ZERO
var _tb_cd := 0.0
var _tb_roll := 0.0


static var _tb_log := "--turnburn-log" in OS.get_cmdline_user_args()


## BEACHHEAD's drift cavern (the Developer 2026-11-13: "make sure allied TSFs etc can navigate inside it properly"): with
## rock between it and where it's going (One, or its post), the way round it (DriftCavern.guide: in and out by the mouth,
## round the flare where the tunnel opens out, beside a pillar), steered onto whatever its move chose. Under the roof:
## _laser_cap (DriftCavern.roof_cap). Walls and roof: _solids (Props.collide).
var cav_steer_s := 0.0  # (s spent steered round the cavern's rock: the tests' count)
var _cav_slow := 0.0  # (s it's been near stopped with the cavern's rock between it and its goal)


## THE HIVE'S TUNNELS (the Developer 2026-11-06: "start work so beta and AI in general can move and fight in the tunnel sections"): on a map
## with a navmesh (TunnelNavMesh) the flight's slot is behind One, in the bore, and she gets to it over the floors: round the hazards, down the
## drops, whichever way the tunnel goes. Her guns and her legs are the ordinary ones. False: not such a map, or she's on someone's orders.
const TUNNEL_SLOT := {2: Vector3(-32, 0, 55), 3: Vector3(32, 0, 55), 4: Vector3(0, 0, 110)}
const TUNNEL_NEAR := 14.0  # m: there
const TUNNEL_NEXT := 14.0  # m: on to the path's next point
const TUNNEL_PAST := 90.0  # m: ... or this near it and gone past
const TUNNEL_TOP := 210.0  # m/s
const TUNNEL_CORNER := 32.0  # m/s round a corner as sharp as they come
const TUNNEL_BRAKE := 45.0  # m/s2 (it has 70)
const TUNNEL_LOOK := 320.0  # m of the way ahead looked at for corners
var _tn_path := PackedVector3Array()
var _tn_i := 0
var _tn_t := 0.0
var _tn_goal := Vector3.INF  # where the way it has leads, and how many more looks it's kept for
var _tn_keep := 0
var _tn_sk := 1.0  # how much of its slot's distance it keeps (_tn_slot_look)
var _tn_left := 0.0  # m flat to its slot
var _tn_roof := INF  # the highest its feet may go (_tn_roof_look)
const TUNNEL_SIGHT := 120.0  # m: a mate this near with no rock between: the rescue's own flying
const TUNNEL_CLEAR_R := 150.0  # m: BETA this near keep a retreat going
const TUNNEL_STUCK := 20.0  # s
var _tn_was := Vector3.INF
var _tn_still := 0.0
var _tn_tries := 0
var _tn_ok := Vector3.INF  # where it was last clear of the rock
var tn_backs := 0  # (times put back there: the tests' count)


## Jump mode: hold a flank on One (02 left, 03 right, 04 rear), weaving so it never stands still.
const FLANK := {2: Vector3(-75, 0, -15), 3: Vector3(75, 0, -15), 4: Vector3(0, 0, 85)}
## A mission's own flank spots by slot (its "formation": "flanks", set by main.gd: LASERJAGD - ANIME's shields up
## front, the gunners behind); empty: FLANK.
static var flank_table := {}


## --- ENGAGE / HOLD (the Developer, 2026-10-14, after REFUGEE at Minato: "still faffing around
## fidgeting"). In the jump-mode fight every AI wingmate is in one of two readable states:
##   HOLD    on a defensive spot (its flank on the lead, in a frame that only swings when the lead
##           turns past TAC_TURN): it walks there, stops dead inside the deadband, faces the threat
##           axis with its guns up and waits. No weave, no "keep moving" floor, no re-pathing.
##   ENGAGE  a threat in reach: out from the flank spot toward it, to a firing range (ENGAGE_STANDOFF,
##           at most ENGAGE_PUSH out), planned once and kept (re-planned every ENGAGE_REPLAN s, and only
##           when the new spot is ENGAGE_SNAP or more off), then planted there fighting. The whole wing
##           plans off the same threat: it pushes forward together.
## Hysteresis: in only after TAC_CONTACT s of contact and TAC_MIN_HOLD s of holding (at once with one
## inside ENGAGE_NOW, on it or a target already picked); out only after TAC_QUIET s with nothing
## inside ENGAGE_OUT and TAC_MIN_ENGAGE s engaged. The Destroyer-class dodges, the shake-off hops,
## the pop-ups and a rookie's muddles still ride on top (they are reactions, not fidgets).
## Moving there it uses the player's own modes and pays for them (_burn_estimate): walk / run on the
## legs, boost-skim (SKATE_BURN) for a long way on the ground, or, with the sky open (no Laser-class
## ceiling under FLY_ROOM m here or at the spot), up on the jump units (hover + push, Shift for a long
## way: propellant), down again to fight. Never up into a low ceiling (_vertical keeps it under, the
## ceiling ahead is probed at speed).
## Not for a story mission's scripted pilot (a sortie's cast pilot, tac_scripted, is in), a story post, the panic, the berserk charge, a story "hover" or the bombing.
## Logs: --wingtac-log (WINGTAC lines a minute a pilot: hold metres / heading changes / switches / air
## use); --wingtac-off (tests: the old weave, for a before/after with the same log).
const ENGAGE_IN := 620.0  # m: a live BETA this close to it or the lead: contact
const ENGAGE_OUT := 850.0  # m: none this close for TAC_QUIET s: back to holding
const ENGAGE_NOW := 260.0  # m: this close, engage at once
const ENGAGE_STANDOFF := 330.0  # m from the threat it closes to (the guns pick inside PICK_R)
const ENGAGE_PUSH := 260.0  # m at most out from its flank spot
const ENGAGE_REPLAN := 3.0
const ENGAGE_SNAP := 30.0
## FIGHTING RANGE (list item 36, the pilot's style "range" or its flight's squad_style: fight_range): ENGAGE's standoff
## and push by range ("mid" is the usual 330 / 260). "long" also steps back, up to RANGE_BACK m behind its flank spot,
## from a threat inside its standoff (never under the grind, which holds formation and kites on its own). "close" stands
## nearer than the guns need: the BETA reach it sooner (the dodges, dashes and the blade ride on top as ever).
## "long" stays inside PICK_R: its guns still pick from there.
const RANGE_STANDOFF := {"close": 140.0, "mid": 330.0, "long": 420.0}
const RANGE_PUSH := {"close": 420.0, "mid": 260.0, "long": 160.0}
const RANGE_BACK := 120.0
const TAC_CONTACT := 0.9
const TAC_QUIET := 5.0
const TAC_MIN_HOLD := 3.0
const TAC_MIN_ENGAGE := 8.0
const TAC_TURN := deg_to_rad(40.0)  # the lead turned this far: the spots swing round with it
const TAC_FACE_DB := deg_to_rad(15.0)  # holding: the threat axis moved this far before it turns to it
const TAC_OUT_HOLD := 10.0  # m off its spot before it walks back (holding)...
const TAC_OUT_ENG := 16.0  # ...(engaged)
const TAC_IN := 3.0  # ...and in this close, it stops
const FLY_ROOM := 45.0  # m between the ground and the Laser-class ceiling it needs to take to the air
const FLY_MIN_D := 110.0  # m: a spot further than this, it flies there (the sky open)
const FLY_H := 22.0  # m up it flies at (under the ceiling)
const FLY_FUEL := 25.0  # % propellant it keeps back: below it, it stays on its legs
static var _tac_off := "--wingtac-off" in OS.get_cmdline_user_args()
static var _tac_log := "--wingtac-log" in OS.get_cmdline_user_args()
var tac := ""  # "hold" | "engage" in the jump-mode fight, "" otherwise
var tac_scripted := false  # a story's own pilot that fights HOLD / ENGAGE all the same (a sortie's cast: Kurenai)
var _tac_t := 0.0  # s in this state
var _tac_contact := 0.0
var _tac_quiet := 0.0
var _tac_yaw := 0.0  # the spots' frame (the lead's heading, swung only past TAC_TURN)
var _tac_face := INF  # holding: where it faces
var _tac_off_v := Vector3.INF  # its spot, relative to the lead (planned)
var _tac_plan_t := 0.0
var _threat_p := Vector3.INF  # the nearest live BETA to it or the lead (inside ENGAGE_OUT)
var _near_me := INF  # m to the nearest live BETA (this think)
var _near_lead := INF
var _near_threat := INF  # m from it or the lead to the nearest one its guns could really engage (_real)
var _fly := false  # repositioning up on the jump units
var _low_ceil := false  # a Laser-class ceiling under FLY_ROOM here
var tac_switches := 0  # (tests)
var _tl := {}  # --wingtac-log accumulators


const RUN_SPEED_AI := PilotMech.RUN_SPEED


## Story: on a perimeter post (story_post). Getting there, it walks and hops straight in; on it,
## feet planted, a sidestep or two either side (inside the slot's deadband: it doesn't wander).
## Berserk: flat out at the post it's charging to, hops and all, then turning about out there.
const POST_BACK_R := 14.0  # m: how far off its post a pilot steps back from a BETA under its guns
static var _pick_log := "--wingpick-log" in OS.get_cmdline_user_args()
static var keep_on := not ("--wing-keep=off" in OS.get_cmdline_user_args())  # (tests: the old pick, for a before / after)
static var _lineup_off := "--wing-lineup=off" in OS.get_cmdline_user_args()  # (tests: LINING UP THE SHOT off (Wingman._shoot), for a before / after)
const MATE_EATEN_R := 260.0  # m: a mate being eaten this near (down, or BETA on its hull) comes first
const MATE_EATEN_BONUS := 140.0  # _pick_target: the BETA round that mate (within MATE_CREW_R of it)
const MATE_CREW_R := 45.0


## Half of each kind's height (Swarm.KINDS h), for _pick_target's inlined _aim_point.
static var _HALF_H := {}  # (filled on first use: _pick_target)


# --- THE WING'S BETA GRID (perf 2026-10-27, the Developer: "cut the AI wing's shooting and thinking spikes") ---
## Every "which BETA are near here" the AI wing asks (a target pick, the think's scan, the crowd and herd checks)
## walked swarm._active, 2,000+ in a LASERJAGD - ANIME kill, in GDScript: a pick 3-7 ms, two a tick, eight machines.
## One coarse grid of the active BETA (PG_CELL squares), built at most every PG_FRAMES physics ticks and shared by the
## whole wing, answers them from a few cells. Positions are read live; only a cell's membership can be PG_FRAMES
## ticks old, and every query pads its square by PG_PAD for that. Host only (the AI wing is the host's).
const PG_CELL := 150.0
const PG_FRAMES := 15
const PG_PAD := 25.0
static var _pg := {}
static var _pg_frame := -1000
static var _pg_swarm: Object = null


## THE NATIVE GRID (perf 2026-11-05, docs/perf_audit.md "The wing's BETA grid in C++"): the grid above and its two queries
## in C++ (WingGrid, native/swarm/src/wing_grid.cpp, the swarm's GDExtension): the same membership, cells, walk order and
## tests, so every query hands back the same creatures in the same order (and every pick made from them is the same pick).
## Not the swarm's own 32 m grid: that one is live (no PG_FRAMES lag) and keeps its cells in another order, so the pool, its
## PICK_CAP sample and the ties between equal scores would differ. When to rebuild stays here (_pg_fresh). On with the
## native swarm (Swarm.swarm_mode() "cpp", the default) and the dll loaded; --swarm=gd or --wing-pick=gd: the GDScript's.
## --wing-pick-parity: both grids built, every query run on both and compared exactly (WING PICK PARITY at exit).
static var _pgn = null
static var _pgn_tried := false
static var _pgn_par := false
static var _pgn_pn := [0, 0, 0, 0]  # rebuilds, queries compared, creatures compared, different
static var _pgn_pfirst := ""


## WINGPICK (THE BETA STORE, stage 3, 2026-12-07): the wing's per-BETA loops over the grid's lookups (the pick's pool,
## sample and scores; the think's scan; the crowd round it) each in one C++ pass over the store's arrays (WingGrid's
## pick_* / scan / crowd, native/swarm/src/wing_pick.cpp), the same floats in the same order: the same candidates, the
## same scores, the same pick. On with the native grid; --swarm=gd / --wing-pick=gd: the GDScript's loops.
static var _pk = null  # (the WingGrid, once its pick is bound)
static var _PK_NONE := PackedInt32Array()
static var _pk_lab := ["wing.pick.pool", "wing.pick.score", "wing.pick.sight"]  # (the native pick's sections, the GDScript's names)
static var _PK_CREST_COS := cos(deg_to_rad(Swarm.CREST_ARC_DEG))  # (Swarm.frontal's)


## Too busy to turn onto a player's clinger (main.gd's peel, PEEL_WAIT): its own clingers, or a big one (Grappler, Destroyer, Laser,
## Fort, Heavy Laser) close and alive that it's on.
const PEEL_BUSY_R := 400.0


## main.gd's peel: turning onto a mate being eaten and shooting the BETA off them (the Developer
## 2026-10-17, the last stand: "02 is being eaten, 05 is just standing around watching"): for a
## couple of seconds, until its guns bear on the mate, the hull turns onto them, not its own target;
## once they bear it fights on as usual (the BETA round the mate first: _pick_target).
var _peel_aim := Vector3.INF
var _peel_t := 0.0
var _iff_bad: Dictionary = {}  # on a post: the last target a friendly stood in the line to (passed over)
var _retarget_iff := false


const PEEL_HOLD := 2.0


## A veteran's eye on the rookies (skill "guard"): a mate within rifle reach with Tank-class on the hull, any
## of them (not only one down or pinned: main.gd's peel), the nearest she can see: she turns onto them and,
## once her guns bear, shoots one off (the Developer 2026-10-18: Tachibana "kicking ass" at the depot).
var _guard_t := 0.0
var guard_peels := 0  # (tests)


## May it trace its Laser-class ceiling this tick? (Each machine every 0.25 s, its phase random: with a dozen
## AI TSFs three or four fell on one tick, wing.vertical 3-9 ms. CEIL_BUDGET a tick for the wing; a check that
## misses its tick goes the next, the ceiling a tick or two older.)
const CEIL_BUDGET := 2
static var _ceil_frame := -1
static var _ceil_n := 0


## THE FIRE SELECTOR, the AI's discipline (the player's 4: AUTO / SEMI / BURST): held on AUTO close in (under
## SEL_BURST m), three-round bursts out to SEL_SEMI (BURST_N, then a beat: the rounds kept for what's close),
## single aimed rounds past it (at most Weapons.SEMI_RATE a second). A rookie's beat is longer and looser.
const SEL_BURST := 300.0
const SEL_SEMI := 440.0
const HE_MIN := 70.0  # m: the 120 mm slug is kept for the big ones out past this (closer: the 36 mm, the blade)


## Tests: --wingfirelog prints every AI wingman round (and every scripted wingman shot, Weapons.wingman_fire)
## with the target's distance, whether it can really be seen (a fine terrain + building march, the ground
## truth, not the cheap check the AI uses) and the target's state; and a running WINGFIRE SUM every 5 s.
static var _fire_log := "--wingfirelog" in OS.get_cmdline_user_args()
static var fire_stats := {"shots": 0, "far": 0, "nolos": 0, "hidden": 0, "scripted": 0, "s_far": 0, "s_nolos": 0}
static var _sum_ms := 0


## Tests: --firearclog prints every AI wingman round with the target's bearing in the hull's frame
## (as drawn: heading, spin, the struggle's wallow), whether the gun could lay on it (Weapons.arc_ok:
## the player's limits for that mode, arc=; the model's own furthest reach, +-60 degrees, reach=), and
## how far the drawn barrel is off the round's line (barrel=, degrees; -1: the far silhouette,
## not posed); and a FIREARC SUM every 5 s (out: outside the arc, unreach: outside even the reach,
## barrel: more than ARC_BARREL_LOG off the barrel).
static var _arc_log := "--firearclog" in OS.get_cmdline_user_args()
static var arc_stats := {"shots": 0, "out": 0, "unreach": 0, "barrel": 0, "posed": 0, "scripted": 0, "s_out": 0}
static var _arc_sum_ms := 0
const ARC_BARREL_LOG := 10.0


## A Fort-class's stinger rearing over this machine (FortClass "aim" on it; THE SEAWALL 2026-11-03: the AI wing
## never moved and it ran through all three in minutes): once its rear has been seen (FORT_SEE x sk react s into
## the aim), one roll a strike, FORT_READ + FORT_HD x sk hd (a ROOKIE ~30%, a PILOT ~50%, a VETERAN ~75%, an ACE
## ~90%). A read runs out across the barb's line on Shift (FORT_RUN_V, the player's own escape: out-running its
## TRACK_V), steered square to the line, and at FORT_DASH_AT hard-dashes across it turned in a little (FORT_DASH_IN:
## the first version dashed at the read square and a little out, and swung round into running away from the barb,
## which the aim follows in full). Missed rolls go on as they were and take it.
const FORT_SEE := 0.35
const FORT_READ := 0.2
const FORT_HD := 0.75
const FORT_DASH_AT := 0.6  # s into the aim: the hard dash across it (its burn at full through the lock and the blow)
const FORT_DASH_GAP := 4.0  # m: the aim this much more than IMPALE_R off it already: no dash (it would only brake the run)
const FORT_DASH_IN := 0.4  # rad the dash is turned in toward the barb off square (it swings round the barb as it goes:
# square, or out, ends up running straight away from it, which the aim follows in full; a model of _home_aim: 18-30 m
# off at the blow turned in, 10-17 square, ~0 turned out)
static var _fort_dbg := "--fortdbg" in OS.get_cmdline_user_args()
const FORT_RUN_V := 105.0  # m/s: Shift in jump mode
var _fort_seen := -1  # (the Fort's strike it last rolled for: one look per strike)
var _fort_read := -1  # (the strike it read: the run and the dash are on)
var fort_reads := 0  # (tests)
## THE FORT-CLASS AS A THREAT (BEACHHEAD 2026-11-04: TAKA 5-8 held their station next to an awake one at 0 m/s and were
## run through one every 10-15 s): within FORT_AWARE_R of an awake Fort-class, a slot, flank or post (or the machine
## itself) in its stinger's reach is given up for FortClass.safe_spot (out past its reach or round out of its front
## arc), in jump mode at FORT_MOVE_V (jump-mode flight: the aim still keeps up with that; only the read's run beats it),
## and the guns go on its knees (_fort_pick). Every AI flight (the player's, OtherWing's): one shared behaviour.
const FORT_AWARE_R := 450.0
const FORT_MOVE_V := 70.0
const FORT_ACCEL := 75.0  # m/s^2 (PilotMech.HOVER_BOOST_ACCEL)
const FORT_PAD := 30.0  # m clear of its reach
const FORT_SWARM_FIRST := 120.0  # m: BETA closer than this are shot before its knees
const FORT_KNEE_R := 190.0  # m: its knees are shot from inside this (in the fight with it: round its reach, not sniped on its way in)
const FORT_KNEE_JIT := 7.0  # m: the aim's scatter round a swaying knee from a machine on the move (x 0.6 + 0.4 sk wobble: of the
# rounds on the KNEE_R ring an ACE ~55%, a VETERAN ~27%, a ROOKIE ~11%)
## How well it minds one is its skill (sk react): it takes FORT_NOTICE x react s near one to see its reach for what it
## is (an ACE ~1 s, a ROOKIE ~3), keeps FORT_PAD clear of it (a ROOKIE cuts it fine: / react, 20 m) and gets there at
## FORT_MOVE_V x fight_accel.
const FORT_NOTICE := 2.0
## THE REAVER (Wingman._rv_think, _rv_move): kept in sight of it, each at a place of its own.
const RV_AWARE_R := 450.0
const RV_RING := 125.0  # m off it the ones it isn't after stand, out on both sides of the one it is
const RV_OFF := 84.0  # m the one it's after keeps: past its dash (Reaver.LUNGE_R), inside its chain (CHAIN_R)
const RV_V := 78.0  # m/s
const RV_ACC := 90.0
var _rv: Reaver = null  # the one it's fighting (null: none near, or something else comes first)
var _rv_prey := false  # it's after this one
var _rv_spot := Vector3.INF
var _rv_sd := 1.0  # the side it's going round, and s till it thinks of changing it
var _rv_sd_t := 0.0
var _fort: FortClass = null  # the awake Fort-class it minds (null: none near)
var _fort_near_t := 0.0  # s an awake one has been near
var _fort_spot := Vector3.INF  # out of its reach (INF: where it is and where it belongs are fine)
var _fort_run := Vector3.ZERO  # across the barb's line (a read strike)
static var _fort_old := "--fort-ai-old" in OS.get_cmdline_user_args()  # (tests, the A/B: the 2026-11-03 dash at the read, nothing else)
static var _fort_stay := "--fort-noavoid" in OS.get_cmdline_user_args()  # (tests: never off its place: the read's run and dash alone)


## The Fort-classes aiming or striking, by their target's instance id (the first in FortClass.all for each, as the
## loop over them all a machine a tick found it): gathered once a physics tick for the whole wing (the perf pass
## 2026-11-04: wl.fort, the loop per machine per tick).
static var _fort_on: Dictionary = {}
static var _fort_on_frame := -1


## A Heavy Laser-class's eye (the Developer 2026-11-05, BEACHHEAD: "my team doesnt actually target the heavy laser they
## are right next to it"): inside HL_EYE_R the guns go on its eye, whatever else is round it (the 36 mm
## counts there, HeavyLaser.EYE_K) when it can be seen; a target like a Fort-class's knee ({"hl"}: "pos" kept on the eye).
const HL_EYE_R := 450.0
const HL_EYE_JIT := 2.5  # m: the aim's scatter round the eye (x 0.6 + 0.4 sk wobble)


## A Grappler-class rearing up for a slam at this machine: a pilot who reads it jinks aside,
## once per slam (a veteran 60% of the time, a slower pilot less: sk react). Checked every 0.1 s.
var _slam_t := 0.0
var _slam_seen: Dictionary = {}  # (the swing it last read: one look per slam)


## "I'm hit!" (hit_<cs>): only for armour really lost, HIT_CALL_MIN or more (the Developer 2026-10-26 #1: "wingmates
## reported being hit, not sure if actually true"): a blow absorbed by a story floor or the self-destruct's floor, a
## brush with a body that took nothing, is no hit to call. HITCALL in the log: what hit it, where, how much, so a
## report can show the call was true. THE BARK CONTEXT's "hit" need checks the same thing (the hull's real loss).
const HIT_CALL_MIN := 4.0
const PART_CALL_GAP := 12.0


var cling_spots: Array = []  # the part each clinger holds (Swarm.CLING_PARTS names): main.gd bite_parts eats them


var _flat_stun := false  # pinned by a stun (a Destroyer-class's blow), not by Tank-class: its rise is a stun's


var down_fatal := false  # a story's "breach" cue sets it before the knock-down: this one is not getting up


## THE RISE AFTER A RESCUE (BEACHHEAD 2026-11-04, "walrus has been on the ground ages": swamped and dragged over, the
## BETA shot off and killed round it, and with nothing at the hatch the breach never moved: down for good, at 0 m/s,
## legs whole): down with nothing on it and no live BETA within HURT_CLEAR_R for CLEAR_UP_T x sk react s, it gets up
## (_tough_up: a rookie lies there a little longer); with no legs to stand on, it bails out in the pod instead
## (start_panic "bail"). Never a pilot the story is killing, a test's held-down one (stay_down) or one already going.
const CLEAR_UP_T := 3.0
var _clear_t := 0.0
var _clear_chk := 0.0
var stay_down := false  # (tests: a debug scene's "down" with no_panic: it stays down for what comes)
var _down_at := 0.0
static var _clear_off := "--no-clear-up" in OS.get_cmdline_user_args()  # (tests, the A/B: down for good as before)


## The last resort, rolled by who the pilot is (the Developer 2026-10-15: some are too scared or won't
## take a mate with them; some just go for it): the chance they blow it at all (SD_WILL by personality,
## halved with a mate inside the blast unless they're a hothead), then the pod or not.
## A downed pilot's "I'm down!" (0.6.7 reports #4/#5, THE CAPTAIN'S WING: "rookies spamming being down", five calls
## in 28 s, two of them 0.6 s apart: a repeat every 9 s counted from when the call was QUEUED, so one held behind
## Kurenai's order aired next to its own repeat). Now: the call once as it goes over (knock_down), then again only
## now and then while still down and nobody's with them: DOWN_REPEAT_MIN..MAX s (jittered) after the last one
## AIRED, never while one is still on the air or queued. (The first call stays instant: an emergency.)
const DOWN_REPEAT_MIN := 25.0
const DOWN_REPEAT_MAX := 40.0
const DOWN_ATTEND_R := 200.0  # m: a mate (the player, a wingmate) up and this close: they're seen to, quiet
var _down_next := 0.0  # (_t when a repeat may go, rolled at the downing and after each repeat)
var _down_gap := DOWN_REPEAT_MIN  # (this repeat's gap, from the last airing as well)
static var _dc_log := "--downcall-log" in OS.get_cmdline_user_args()
var _dc := {"downings": 0, "calls": 0, "most": 0, "n": 0, "gap": INF, "at": -1.0, "aired_gap": INF}  # (--downcall-log: the verdict at exit)
const SD_RESORT_HATCH := 0.35  # of the hatch's seconds left when they decide
const SD_WILL := {"hothead": 0.9, "grim": 0.8, "steady": 0.55, "joker": 0.5, "nervous": 0.15}
## The chance they bail out (the pod alone, no self-destruct) while the hatch still opens, rather than wait
## to be saved; past BAIL_HATCH of the hatch's seconds it's too far gone to open.
const BAIL_HATCH := 0.6
const SD_BAIL := {"hothead": 0.05, "grim": 0.1, "steady": 0.2, "joker": 0.25, "nervous": 0.35}  # (halved 2026-10-16: the Developer, "ejecting ... even then rarely")


## THE JAM (the Developer 2026-11-04: "is it fully voiced e.g. the eject is malfunctioning"): the charges fired, the
## block stuck in its bent rails. jam_<cs> on the air ("The block's jammed! Move, MOVE!"), a wingmate answers
## (react_down_<cs>: "Hold on, I'm coming!"), and after a beat they pull again (_jam_tick), as long as the hatch is
## still theirs to open; past that it's the self-destruct's call (_last_resort_roll, SD_RESORT_HATCH), as before.
const JAM_RETRY := 4.0  # s: the beat before the next pull (the jam line's on the air meanwhile)
const JAM_TRIES := 3  # pulls in all, the first included
var _jam_t := -1.0  # (> 0: counting down to the next pull)
var force_jams := 0  # (tests: the debug scene's "eject" {who: wing:n, jam: n}: it bails, and the next n pulls jam)
var _jam_n := 0


## The Laser-class beam is on us: one scream, then the machine goes up. `from`: the beam's source (world;
## INF: not known); heavy: a Heavy Laser-class's. LaserKill burns the hole through and, as the burn ends,
## bursts it into flames or tears it apart (and tells the other machines).
var _lk := false  # (LaserKill has the kill: no boom of our own)


## THE LEGLESS RULE (the leg rework, 2026-11-03: no landing on the stumps; with lift left it pulls out for home, _go_home).
## Legs gone while it's on the ground aren't a fall if the units still work: it lifts off on them, and never sets down
## (_vertical's LEGLESS_H). No lift: down it goes, the old "cornered" way. Real blows still knock it down.
const LEGLESS_H := 12.0  # m over the ground it keeps, legless, on the units


## Radio calls, rate-limited per line.
const ROUTINE_GAP := 28.0
var _routine_t := -100.0


## On foot, round the houses, not through them (the Developer 2026-11-06 #14: 'just dont run or walk through them', 'unless
## its REALLY necessary'): out of the footprint and on along the wall. Really necessary: running for it, a Destroyer-class on
## the way, something on the machine, a blade fight, or still stuck against the same wall after HOUSE_STUCK s.
const HOUSE_R := 5.5  # (over main.gd's MECH_R, what breaks them)
const HOUSE_STUCK := 4.0
static var _houses_off := "--houses-through" in OS.get_cmdline_user_args()  # (tests: the old way, to compare)
var _house_t := 0.0  # s against a wall
var _house_clear := 0.0  # s since one
var _house_side := 0.0  # which way along it: kept, or a head-on walk dithers


## SPEED TEARS THEM OFF, as the player's (PilotMech.SPEED_TEAR_*): fast, a clinger now and then torn off (the host's swarm).
var _tear_t := 0.0
