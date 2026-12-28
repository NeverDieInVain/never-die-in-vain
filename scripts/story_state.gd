extends Node
## Part of story.gd, split by layer (tools/split_gd.py; docs/architecture/README.md).
## Layer 1 of 12: every member variable, constant, enum, signal and inner class (Lead)
## Holds no behaviour of its own beyond what was moved here verbatim; the finished
## object is story.gd, which extends the top layer.

## The flight lead: where the formation is. Wingmen read it like a leading PilotMech.
class Lead:
	var pos := Vector3.ZERO
	var vel := Vector3.ZERO
	var yaw := 0.0
	var agl := 12.0
	var noe := false
	var alive := true
	var slot := 0
	var nav = null  # its FlightNav (navi()): how it moves (scripts/flight_nav.gd)
	var sim_pos: Vector3:
		get: return pos

	## This point's movement layer (made on first use): every flown point moves through one (docs/flight_nav.md).
	func navi(prefix := "STORY", who := "the lead") -> FlightNav:
		if nav == null:
			nav = FlightNav.new(self, prefix, who)
		return nav

var m  # main.gd
var p: PilotMech
var radio: Radio
var hud: Hud
var swarm: Swarm
var lasers: LaserNet
var data: Dictionary  # the mission's "story" block
var points := {}  # name -> Vector3 (on the ground)
var groups := {}  # BETA group name -> formation "nest" index
var flight := {}  # callsign -> Wingman
var slots := {}  # callsign -> slot
var lead := Lead.new()
var carrier: CarrierStart = null  # the story's "carrier_start" (scripts/carrier_start.gd): the deck launch; the beats wait on it
var recovery: DeckRecovery = null  # the cue "deck_recover" (scripts/deck_recovery.gd): the flight lands on the carrier; the until "on_deck"
var fleet: ZoneFleet = null  # the story's / zone's "fleet" (scripts/zone_fleet.gd): the ships offshore, their guns (the cue fleet_fire)
var hangar: HangarBase = null  # the story's "hangar" start (scripts/hangar_base.gd): bays, boarding, the walk-out
var rescue_lead := Lead.new()
var rescuers: Array = []
var beats := {}  # id -> beat
var beats_seen := {}  # beat id -> mission time it began (the debrief's FINAL grade: SortieGrade.final)
var order: Array = []  # beat ids in order
var beat: Dictionary = {}
var beat_t := 0.0
var _cue_i := 0
var cue_done := {}  # this beat's cue indices already run ahead of their time (StorySortie's paced bomber hold: a wave brought on early)
var _nag_t := 0.0
var _lead_to := Vector3.ZERO
var _via: Array = []  # the lead's turn points on the way to _lead_to (a beat's lead "via": a come-about)
var _via_src: Array = []  # each turn point as the orders gave it (a place of the moving wave is looked up again)
var _lead_spec := {}  # the lead's orders now (_set_lead): its "to" / "via" refreshed as the wave moves
var _lead_stop := 0.0  # route: the lead stops this far short of where it's going (a creep in toward the wave)
var _lead_land := false  # route "land": there, the flight sets down (home: never left hovering over the pad)
var _no_retreat := false  # the lead's "no_retreat" bit: it holds where it is (see _set_lead)
var _lead_to_name = null  # the lead's "to" as the orders gave it (a place name, [x, z]): the flight plan's label
var _plan_cue = null  # the beat's flight plan override: null (the default), true / false (its "flightplan", the cue)
var _plan_cover := false  # (the flight's gone back to cover a downed pilot: the plan's off meanwhile)
var nav: FlightNav = lead.navi()  # HOW the lead moves (scripts/flight_nav.gd: the guard, the climb, the turn, the order's coast; nav.alt her height)
var _lead_speed := 90.0
var _lead_accel := 0.0  # m/s^2 the lead's speed ramps at (0: as fast as she turns)
var _lead_ramp := 0.0
var _lead_mode := "hold"
var _advancing := {}  # formation index -> [target, speed]
var timer := -1.0  # a countdown (the last stand): seconds left, < 0 none
var _timer_calls := {}  # seconds left -> line id, said once
var _timer_said := {}
var ending := ""
var _end_t := -1.0
var _downed_seen := false
var _rescue_due := -1.0  # mission time the reinforcements are over the player (ending B pulls it in)
var _rescue_clear_t := -1.0
var _rescued := false
var _queue: Array = []  # [due, id, urgent]
var _down_at := -1.0  # --story-down
var _story_down := false  # (--story-down given: the test wants ending B)
var tough := false
var _log := true
var _wp_log := "--wplog" in OS.get_cmdline_user_args()
var _wingmode = preload("res://scripts/wing_mode_watch.gd").new() if "--wingmode-log" in OS.get_cmdline_user_args() else null
var _holdpos = preload("res://scripts/hold_pos_watch.gd").new() if "--holdpos-log" in OS.get_cmdline_user_args() else null
## --classlog: every BETA class alive and awake, on the whole map and within CLASS_NEAR m of the pilot, as each beat
## starts and every 10 s (FIREFLIES' spawn rules: no Grapplers before the depot's zoom, no Destroyer but Kurosawa's).
var _class_log := "--classlog" in OS.get_cmdline_user_args()
var _class_beat := ""
const CLASS_NEAR := 1500.0
var _wait_t := -1.0
var lulls := StoryLulls.new()  # a beat's "lulls": its quiet-stretch chatter (scripts/story_lulls.gd)
var _quiet_t := 0.0  # seconds since the beat's cues all fired and the radio went quiet
var _pilot := ""  # the autopilot's mode, when a cue changes it mid-beat
var _drift_t := 0.0  # seconds the player has been too far from the flight
var _drift_n := 0  # how many times they've been told (the calls grow sharper)
var _drift_next := 0.0  # mission time the next call may go
var _laser_hold: Array = []  # [line id, fraction, charge scale after, registered at (radio t)]
var _base_alias := {}  # the mission's radio aliases (a beat's own go on top, for that beat)
var _prof_on := "--prof" in OS.get_cmdline_user_args()
var _pf := [0, 0, 0]  # usec in _advance_groups, _watch; ticks
var _beat_radio_t := 0.0  # radio time when this beat began ("after:" lines must go out after it)
var _dead_seen := {}  # cs -> beat_t it was first seen dead (cue times "dead:<cs>+s")
var _after_reg := {}  # cue index -> [radio t, beat_t] it started waiting (cue times "after:<id>+s")
var _when_reg := {}  # cue index -> [beat_t it came up, beat_t its condition first held (-1: not yet)] ("when:<cond>+s")
var _hold_fire := false  # the flight holds its fire for the order (HUD: HOLD FIRE)
var _fire_watch := {}  # the "fire_order" cue: wait..., then OPEN FIRE as the BETA close
var _callouts := {}  # the "callouts" cue: contact calls by the side a formation comes from
var _rolls := {}  # formation index -> times it's been rolled in (advance / the tide)
var _called := {}  # formation index -> the roll its contact call went out for
var _callout_next := 0.0
var _callout_n := 0
var _dir_said := {}  # side -> mission time it was last called
var _spots: Array = []  # [place, kind, r, line]: said once, when the first of that kind is that close
var _watch_t := 0.0
var _gallop := {}  # the "gallop" kill under way: {wm, c, t, n}
var _gallop_ff: Array = []  # (a debug scene: the early bring caught up, done next frame)
var _gallop_pre := {}  # the gallop's Destroyer brought early, far out, on its way in: {wm, c, t, eta, group} (_gallop_bring)
var _keep_clear := {}  # cs -> true: the "shake" cue's hold: Tank-class that climb on are knocked off as they do
var _blind := {}  # the "blindside" kill under way: {wm, c, t, due, line, swing (s into the blow, -1 coming), lt}
var _blows: Array = []  # scripted Grappler-class blows under way (_blow_start): {wm, c, t, swing_at, at, sw, line, tag}
var blow_view := {}  # tests (--blowcam, main.gd): the last blow, {wm, c (positions), t (mission time)}
var _mop := {}  # the "mop_up" cue under way: {groups, t, max, cd, shot, gone}
var _mop_end := -1.0  # beat_t the mop-up finished ("mopped+s"); -1: none finished this beat
var _mop_groups: Array = []  # (tests: its groups, for the "mopped" log)
var _beat_kills0 := 0  # (the "kills" exit: everyone's kills at the beat's start)
var _exit_why := ""  # how the last beat ended on a race of exits: "kills" or "t" (the "say_exit" cue picks its line by it)
var _laser_kills: Array = []  # [beat_t due, creature]: the "lasers_down" cue
var _rescue_hold := false  # a rescue is committed (unseen): the downed hull / the pod holds till they're there
var _shred := {}  # the rescuers tearing into the tide: {r, t, cd}
var death_cam: DeathCam = null  # the story's "death_cams": every on-screen death of the flight in a DATALINK inset
var depot: Depot = null  # FIREFLIES' Kamiyama depot (the story block's "depot": scripts/depot.gd)
var _surge_t := -1.0  # > 0: the depot's gone and the pilot somehow isn't: seconds since (the final surge)
var _doomed := false  # out of the machine with nobody coming: the BETA have been sent for them
var _out_t := 0.0
var _protect_i := -1  # the story's "protect_until" beat's index: before it, the pilot's machine can't be lost (Story._protect)
var _invuln_arg := false  # (--invuln, the test flag: restored when the protection ends)
var _prot_down_t := 0.0
var _protecting := false
## A modular sortie (scripts/sortie_gen.gd; the story block's "sortie"): the story sequencer runs the
## compiled beats, but the flight is the base's own wing (the AI wingmen main.gd made, generated
## pilots, co-op humans), nothing is scripted to die, and the sortie's extras (supply, bingo, the
## artillery, the satellite, the objective) are scripts/story_sortie.gd's.
var sortie := false
var ss: StorySortie = null
var events = null  # a story's "events" (scripts/story_events.gd), when it has any
var op_mark := {}  # a mission maker's own mark, as a detour (Story.set_op_mark); {}: none
var _op_sd := -1.0  # m from the middle of a marked herd to her post (_op_press); -1: the mark isn't on one
var _op_sd_t := 0.0
var _op_own := {}  # the lead's orders from the mission itself, while the mark has the lead (_set_lead)
var rs: Resupply = null  # the resupply modules (the convoy and its reloading frame, the supply drop), when used
const SORTIE_PARK := {1: [-90.0, 10.0], 2: [-30.0, 10.0], 3: [30.0, 10.0], 4: [90.0, 10.0],
	5: [-90.0, 70.0], 6: [-30.0, 70.0], 7: [30.0, 70.0], 8: [90.0, 70.0]}  # (05-08, WING SIZE 8: a second line 60 m behind)
## An AI wingman's place on its lead (x right, z behind) in a sortie whose "flight_slots" leaves its slot out. The sorties give
## 01-03 (04 was always the player's): with the host in 01 (HOST SETTINGS > LEAD: YOU) the AI in 04 had none, so it flew at
## 0, 0, 0, on top of them. 04's is the diamond's (main_state.gd SLOT_OFFSET).
const SORTIE_SLOTS := {1: [0.0, 0.0, 0.0], 2: [-80.0, 0.0, 70.0], 3: [80.0, 0.0, 70.0], 4: [0.0, 0.0, 110.0]}


# --- the sequencer ---

## THE ORBITAL DROP (scripts/op_orbital.gd): the operation's opening, playing now; the story waits for it. null: none, or it's landed.
var orbital: Node = null


## Cues that set how things stand (not lines or one-off events): when a beat is left before
## they fire (its exit was already true, e.g. Tutorial 2's launch with the player still in the
## hover the hop beat ended on), they're applied on the way out, so the flight isn't left parked.
## THE SEAWALL's launch too ("hangar_seq", "catapult"): a guest who loads late gets the host's beats all at once and
## leaves the clearance before its shot. The flight never counted as gone there, so a pilot who then stepped onto their
## plates was held on them for good (a player's report, 0.7.8). Carried, the flight's gone on the way out: whoever is on
## their plates is shot, whoever steps on later is shot LATE_AFTER s after the clamps, and the hall's lamps and
## deflectors end where the host's are.
const CARRY_CUES := ["park", "slots", "alt", "flank", "wing_haf", "haf_allow", "haf_deny", "ring", "skill",
	"leader", "charge_scale", "allow", "leak", "settle", "weapons", "safeties", "hangar_seq", "catapult"]


## The story's "count_barks": one of the flight calls out his own real kill count as it crosses
## each rung of a ladder ({"cs", "ladder": [n...], "line": "id_%d", "gap": s, "beats": [ids],
## "wait": s}). Several rungs crossed at once: only the highest is said. At most one per gap s;
## it waits for a gap in the talk up to `wait` s, then steps on whoever's talking (never holds
## the script up).
var _count_i := 0
var _count_next := 0.0
var _count_pend := ""
var _count_wait := 0.0


## --fieldlog: once a second, the pressure on the wing: living BETA within 300 / 600 m of the
## player (the mass and the hunters), how many hunt, how many are rolling in (and how far off the
## nearest rolling formation is), and the kills so far.
var _fieldlog := "--fieldlog" in OS.get_cmdline_user_args()
var _auditlog := "--auditlog" in OS.get_cmdline_user_args()
var _audit_placed := false
var _headlog := "--headlog" in OS.get_cmdline_user_args()
var _pressurelog := "--pressurelog" in OS.get_cmdline_user_args()
var _senselog := "--senselog" in OS.get_cmdline_user_args()
var _sense_hold_beat := ""
var _ace := "--ace" in OS.get_cmdline_user_args()
var _ace_t := 0.0
var _field_t := 0.0


var _gr_seen := {}  # (--fieldlog: broken-off Grappler-class id -> where it was a second ago)


var _interrupts: Array = []  # [prompt id, after s, reply id, over, -, registered at (radio t)]


var _flanks := {}  # Wingman -> its usual jump-mode flank (while the ring holds)
var _adv_tick := 0
var _tough_t := 0.0
var _stream := {}  # the endless tide (see the "stream" cue)
var _stream_dir := {}  # formation index -> the side it comes in from
## A LULL (REFUGEE v3, scripts/evac_pressure.gd: "they're regrouping"): until mission t lull_until the tide sends nothing and
## every rolling formation further than lull_r from lull_at stands where it is (what's already in close still fights).
var lull_until := -1.0
var lull_at := Vector3.ZERO
var lull_r := 0.0

const TIDE_KEEP_R := 450.0


var _alarm: AudioStreamPlayer = null  # (the "alarm" cue's)
var _tracks := {}  # path -> AudioStream (every "music" cue's track, loaded at setup)
var _music_was = null  # the mission's own track, back after a story track fades
var _music_loop: Array = []  # [from s, to s]
var _music_fade := 0.0  # > 0: fading the story's track out over this long
var _music_restore := true  # (after a fade-out: the mission's own track back, or silence)
var _music_base := 0.0  # the story track's own level (dB trim)
var _trim_to := 0.0  # the trim it's heading for (a fade-in, a swell) ...
var _trim_rate := 0.0  # ... at this many dB/s (0: there)
## A modular sortie's music trim never goes over this (dB, the track's level and any swell together):
## the generated packs' tracks are mastered within ~1 dB of each other (Battle3 -15.7 LUFS, running out of
## time -14.8 / -15.3), so a climax is a dB or two over the hold, not a jump (REFUGEE's +6.0 climax came
## in ~9 dB over its -2.0 hold: "the music kept getting louder").
const SORTIE_MUSIC_MAX := 0.0


const MUSIC_XFADE := 2.5
var _music_next: Array = []
var _music_after: Array = []  # (a "music_after" cue: starts when the track now playing reaches its end)
var _music_xfade := 0.0


var _pairs: Array = []  # [prompt, its start, reply]: checked once the reply goes out


## The story owns the pilot's fate until its "protect_until" beat (FIREFLIES: the last stand): the machine
## can't be lost out of sequence. No eject, no self-destruct (LastResort.story_lock), nothing kills
## (invuln: a crash is a hard knock), the vital parts never go below PROTECT_FLOOR (always flyable),
## a laser hit throws the machine down instead of burning it (LastResort.lasered), clingers are shed
## before they can pin it, and a downed machine is back up in PROTECT_UP s: the follow override hauls a
## pilot left behind back into the formation (the first lag after it goes straight to the override).
## Nothing in the flight reacts to it (no cover, no pickup): the story's beats run on time. From that
## beat on: the pilot is mortal, as scripted.
const PROTECT_FLOOR := 0.3
const PROTECT_UP := 1.5
const PROTECT_PARTS := ["head", "torso", "back", "l_jump", "r_jump", "l_leg", "r_leg", "l_arm", "r_arm"]


## The last stand's guard (the story's "guard_from" beat on, till the scripted end): everything is real
## (damage, parts lost, knocked down or pinned, fighting from the ground) except death: nothing can
## kill him (PilotMech.no_death), the hull never goes below GUARD_HULL s, a laser hit is a hard knock,
## no eject. Once Morishita and Kurosawa are both dead and he's down, the end comes at once.
const GUARD_HULL := 3.0
var _guarding := false


## The self-destruct in the last stand (K, confirmed: LastResort's countdown, SD_COUNT s): his choice.
## Armed while Morishita or Kurosawa are alive: he tells them to get clear, he'll take the BETA with
## him (they scream at him not to); armed as the last one: alone, his brother, the Lieutenant. One
## last line before the blast. The blast is LastResort's (every BETA near dies); death lifts for it
## (no_death off), the story's ending stands (S: played to the end, the epilogue, the funeral, the
## debrief's cause SELF-DESTRUCT). Whoever's still alive grieves, then dies in the surge that follows
## (_sd_after: everyone dies). Once the scripted end has begun it can't be armed (the bite wins:
## _start_end takes the self-destruct away); armed before it, the end waits for the blast.
var _sd_armed := false
var _sd_ok := false  # K allowed through the story's lock: from the farm's "sd_allow" cue (and the guard) on, downed or not, to the end
var _sd_alive: Array = []
var _test_sd := ""
var _test_sd_t := 0.0


## Four disabled before the farm ("disabled": the story's own block): knocked down (the legs, a
## Destroyer, swamped), the jump units gone (the machine is finished in seconds), or out of it
## in the pod or on foot. The flight lead calls it and the wing comes back and holds over them
## (_cover: the lead's own orders wait; beats move on by time, never by arriving). In the
## machine: "eject!", and in the pod or on foot the lead comes for them and picks them up (within
## pick_r for pick_s: ending R, the debrief). Dead: the debrief (_after_death). At the farm and
## after, the last stand's own ending B has it (beats with story_radio).
var _dis := ""  # what the wing last reacted to: "", "down", "jump", "out"
var _dis_t := 0.0
var _dis_said := {}
var _cover := false
var _cover_to := Vector3.ZERO
var _pick_t := 0.0
var _death_at := -1.0


var _funeral = null  # Funeral, while it runs
var _funeral_pre = null  # Funeral, being built ahead (hidden) while its beat plays
var _ep_stall := 0.0
const EP_STALL := 12.0


## A Tank-class gets onto Four's back and tears the jump units out (the last stand's "jump_wreck"):
## one unit gone, the other in shreds, the propellant tank holed (it can't hold more than a dribble
## from now on: Story.update): no flying away from the farmhouse. Already gone: nothing to do.
var _jump_wrecked := false
## THE STRAY (the Developer 2026-10-20, FIREFLIES' last stand): a beat's "stray": {"from": cs, "r": m, "after": s,
## "me": line, "line": line}: the player more than r m from that pilot (alive, in the machine) for `after` s:
## Tank-class come for him out of the tide, in front of him where he can see them (STRAY_N, STRAY_AT m off), and
## leap; on his back (latched, or STRAY_T s at most) they tear his jump units out (_jump_wreck: his line, then
## the acting SL's for leaving her). Once. The flight's "get back in the perimeter" (the beat's nag) warns first.
const STRAY_N := 3
const STRAY_AT := 75.0
const STRAY_T := 5.0
var _stray_out := 0.0
var _stray_t := -1.0  # (s since the Tank-class were sent for him; -1 none)
var _stray_lines := []
var stray_wrecked := false  # (tests: the stray's punishment came)
static var _stray_test := _arg_stray()


## Tests (screenshots, with --shots=): --shot-lines=<id>+<s>[+tac],...: a shot s seconds after that radio line goes
## out ("tac": the tactical map held up from then for 7 s, the shot 2.5 s into it); the ids "stray" (the stray's
## Tank-class sent: s after) and "beat:<id>" (that beat's start) too.
static var _shot_lines: Array = _arg_shot_lines()
var _shot_done := {}


static func _arg_shot_lines() -> Array:
	var out := []
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shot-lines="):
			for w in a.substr(13).split(","):
				var q := w.split("+")
				out.append([q[0], float(q[1]) if q.size() > 1 else 0.0, q.size() > 2 and q[2] == "tac"])
	return out


var _stray_sent_t := -1.0
var _beat_start := {}


static func _arg_stray() -> float:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--stray-test="):
			return float(a.substr(13))
	return -1.0


## The holed tanks being drained for real ("leak" with a spec): cs -> spec.
var _leak_sched := {}


## A reported laser ceiling ("advisory" cue: CP's "Laser-class reported in the valley, ceiling fifty
## metres"): not a sight line from any site we know of, a flat height over the ground that the HUD
## and the cockpit warn against like the real thing (CEIL readout, the ladder's red line, the
## warning level, the red sheet: CeilingHolo.advisory), while nothing fires for going over it. The
## real ceiling, where it's lower, still rules.
var _advisory := 0.0
var _advisory_note := ""
var _laser_known := true  # (false from setup for a story's "lasers_secret" until its "lasers_known" cue)
var _ops_ceiling := LaserNet.OPS_CEIL  # (the story's own "ops_ceiling"; an "advisory" stands in for it while it's on)
var _laser_ambush := false  # (the ambush's warning is out: the warning level may show, the ceiling may not)


## The scripted end ([t, "the_end"]: FIREFLIES' overrun, and down_b once the flight is dead), the
## same every time: the protection ends; Four is thrown down (unless already down) and the Tank-class
## swarm the hull; the hatch-cam, the feeds dying (HatchCam, as the breach timer runs); when the
## screens go, the hull holds while his last words go out on the open mic (st_me_end, in full, the
## world's sound ducked under them); then the hatch goes: the breach, the drag, the bite, the black
## (LastResort._breached). Never anything else: no other death is possible once it's begun but this
## one, and if anything stalls it, the breach is forced (END_MAX s).
var _the_end := {}  # {t, stage: 1 his last words while they're at the hatch, 2 the breach}
const END_LINE := "st_me_end"  # (a story's "end_line" overrides it; "": no words, END_SILENT s at the hatch)
const END_SILENT := 4.5
const END_HULL := 16.0  # the hull (breach s) when the end begins: run down to 0 exactly as his words end
const END_MAX := 60.0
var _duck_db := 0.0


## The lead sets the pace; nobody waits ("follow": the story's own block). A player more than
## r metres from the flight (ring_r in a ring), for `after` s, gets the lead's calls to fall in,
## at least `every` s apart, each sharper than the last ("say", in order; the count carries over
## to the next time they lag, one call forgiven per `forgive` s back in formation). Past the last
## call and still out there: the "slave" override. The lead slaves the player's machine to hers:
## inputs locked, the TSF flown into formation (HUD: SLAVE CONTROL), and handed back once it's
## there (within back_r for `hold` s, at least `min` s), or after `max` s whatever happens. Only
## while `who` is alive and leading a flying (or ringed) flight; a beat can opt out (no_follow).
## A beat's own "follow" block goes over the story's for that beat (e.g. its own calls).
## Lines: a string is said every time; a list is a POOL, the first not yet said this run (all
## said: nothing; a reprimand is never said twice). The slave block's "ride" (one per override,
## while she flies it) and "tease" (tease_n of them per override: the rookies' digs) are pools.
## Drills: a beat with "drill": {"after": s, "every": s, "say": [...], "done": {"landed": r}} (on
## the ground, or anything the player has to DO: walk, hop, land) waits s, then the calls, then
## the override flies the beat's own pilot mode (autopilot()) until the beat moves on (a player
## who's done it already, "done", gets neither; an override that's flown it drill_max s and the
## beat still hasn't let go: the story moves on to its next). A flying override that reaches a
## drill beat (the landing) carries on as that drill's.
## Height counts too: a lead climbing away (over 100 m) is lagged by twice the height you're short;
## and with "haf": true (the flight in HAF), not being in HAF yourself is lagging.
var _fol_t := 0.0  # seconds out of formation, this time
var _fol_n := 0  # calls made (the next is sharper)
var _fol_next := 0.0  # mission time the next call may go
var _fol_ok := 0.0  # seconds back in formation (forgiveness)
var _fol_story_wait := 0.0  # seconds a follow call has waited on someone else's story line
var slave := false  # the player's machine is slaved to the lead's
var _slave_t := 0.0
var _slave_in := 0.0
var _slave_input := true  # the player's input_enabled before the override
var _slave_n := 0
var _slave_mode := ""  # the autopilot mode the override flies ("": follow / climb)
var _slave_drill := false  # a drill's override: till the beat moves on
var _slave_beat := ""
var _drill_n := 0  # the drill calls made this beat
var _used := {}  # pool lines said this run (never twice)
var _slave_q: Array = []  # the override's ride / tease lines (dropped, unsaid, if it's over first)


var _fo_c := {}  # this beat's follow block (_enter)
var _fo_beat := {}


const FOL_SORTIE_EVERY := 25.0
const FOL_SORTIE_RESET := 20.0
const FOL_CLOSING := 10.0  # m/s: the gap shrinking this fast is a pilot already on their way back
var _fol_gap := -1.0  # the gap last tick (the closing rate)
var _fol_close := 0.0  # m/s the gap is shrinking at (smoothed)
var _fol_held := 0  # (log) calls held back because the pilot was closing


## The lenient follow (a follow block with "far": Tutorial 2): the flight flies its own schedule
## and lets the player find their own way. Out past r (or out of HAF with the flight in it) for
## `after` s: the say steps, one a lag (each a pool; `every` s apart), and that's all the nagging.
## The override only for a player who's REALLY gone: past far.r for far.after s, or past
## far.wander_r for far.wander_after s, not counting the time they're flying back towards the
## flight (at least far.heading m/s of their ground speed towards the lead), or past far.cap_r
## whatever they're doing. far.warn (a pool): one last warning far.warn_lead s before the override.
var _far_t := 0.0  # seconds really far out, not heading back
var _wander_t := 0.0  # seconds well outside the area, not heading back
var _far_warned := false


## The override is due: at once if the radio's clear, else when it is (_follow: _slave_pend).
## The Developer: "the LT shouldn't take control and slave your TSF if she is mid bark".
var _slave_pend: Array = []  # [fo, sl, mode, drill] waiting for the radio
var _slave_wait := 0.0
const SLAVE_WAIT_OWN := 15.0  # s at most for the slaver's own line to end (none is longer)
const SLAVE_WAIT_ANY := 4.0  # s at most for anyone else's


## THE SLAVE NEVER FLIES YOU INTO THEM (the Developer 2026-10-28: "I was too far, got slaved, the slave autopilot drove
## me straight into a grappler"): no override while BETA are within SLAVE_CONTACT_R of you (you're fighting: it waits),
## and one already flying lets go low with a Destroyer- or Grappler-class within SLAVE_DANGER_R in the way it's going,
## or anything within SLAVE_TOUCH_R (the formation lock's own rule, Formation._danger_ahead).
const SLAVE_CONTACT_R := 300.0
const SLAVE_DANGER_R := 200.0
const SLAVE_TOUCH_R := 60.0
const SLAVE_DANGER_AGL := 30.0


## [t, "rush", cs, n, from m(, line, timeout s)]: Grapplers rush the pilot. n Grapplers come up
## from m out on a side the player can't see (outside the view, or behind the ground), on a
## bearing where that pilot is the nearest for them, and charge; the pilot steps out to meet
## them. The first to reach them (RUSH_REACH: up against them, the body push holds it ~15 m off) brings its claw down: `line` and the end. Nothing stops
## them on the way in (they're put back to killable at the end); after timeout s, the old claw.
var _rush := {}
const RUSH_REACH := 17.0  # m, centre to centre: on him (Swarm.G_CONTACT_R 15.5; it never gets under 14 m without a swing of its own)
var _ring_standoff := 250.0  # (the ring holds this far off the BETA it closes on)
var _ring_dir := Vector3.ZERO  # (a lead's "ring_dir" [x, z]: it holds off that side of them, whichever side it's on now: a line's back)
var _ring_back := false  # (a lead's "ring_dir": "back": it holds off the back of the waypoint group's columns, the way they roll now)
## A hunt ("lasers:<group>" waypoint): no Laser-class killed for RING_PRESS_AFTER s (hidden in a fold of
## the ground, or behind the screen), the ring presses in at RING_PRESS m/s, down to RING_PRESS_MIN m off;
## a kill lets it back out to the standoff.
const RING_PRESS_AFTER := 12.0
const RING_PRESS := 6.0
const RING_PRESS_MIN := 110.0
var _ring_press := 0.0
var _ring_left := -1
var _ring_still := 0.0


## [t, "zoom_show", group or [x, z], magnification, seconds(, line id, s)]: the lead puts
## everyone's optics on what they're facing (the player's view zooms in on it, then lets go);
## with a line, s seconds after that line actually goes out. Needs the zoom feature
## (Game.zoom.force(world point, magnification, seconds)); without it this does nothing.
## A last {"locked": true}: Z can't close this slaved feed (ZoomView.force: the Developer 2026-10-21, report #5).
var _zoom_wait: Array = []  # [cue, line id, s, registered at (radio t), beat_t, options]


var _arrived := false  # (log: when the lead first gets where it's going, this beat)
var _give_from := Vector3.ZERO
var _give_to := Vector3.ZERO
var _give_sd := 0.0
var _give_t := 0.0  # how far back toward "to" the post has given (0..1)
var _give_log := -100.0
## --- The intercept (the Developer 2026-10-19, REFUGEE reports #16/#19: "we are just standing around,
## maybe the SL gives an order to intercept and get out there and attack?" / "my squad sat there doing
## nothing"). A sortie's hold post (lead "hold", pilot "fight"; an AI squad lead) with a formation
## rolling in on it (Story._advancing) and nothing broken off near the lead yet: the lead calls it
## (st_sj_01_intercept, once a beat) and takes the flight out toward it, at most ICPT_OUT m from the post
## and ICPT_STAND m short of the formation's edge, so the wing's ENGAGE (Wingman._tac_think) meets it out
## front. Once they're in contact it gives that ground back to the post as a fighting withdrawal
## (ICPT_BACK m/s), and with nothing rolling in within ICPT_R it walks back to the post. A beat's lead
## "intercept": false keeps it on the post. Log: STORY ... intercept lines.
const ICPT_R := 2300.0  # m: a rolling formation's edge this close to the post: go and meet it
const ICPT_OUT := 650.0  # m out from the post at most
const ICPT_STAND := 380.0  # m short of the formation's edge
const ICPT_CONTACT := 450.0  # m: a broken-off BETA this close to the lead: in contact
const ICPT_BACK := 6.0  # m/s the meeting point gives back toward the post in contact
const ICPT_MIN := 150.0  # m: an intercept shorter than this isn't one (no call)
const ICPT_AWAKE_R := 1500.0  # m: an awake formation standing off the post (not rolling in) this close (its edge), weapons free: gone out to
var _icpt_off := Vector3.ZERO  # the lead's spot from the post (zero: on the post)
var _icpt_t := 0.0
var _icpt_called := false
var _icpt_log := -100.0


var _lead_approach := {}  # the lead's "approach" (its last leg: ease in, hold short of an unfinished beat)
## The lead's "short_of": {"while": cs, "left": m}: while that pilot's alive the lead never gets nearer than
## m (along the route) to where it's going: it eases off and creeps (FIREFLIES: Fujimura's crash comes on
## the run, never with the farmhouse in sight; the Developer 2026-10-21, report #7).
var _lead_short_of := {}
var _lead_short_held := false
var _held := false  # (log: the approach's hold-short has bitten, this beat)


## --- PACE (a story's "pace" block: THE CAPTAIN'S WING; the Developer, 2026-10-14: the wing didn't keep
## up with a fast player, and on a move order the whole wing pivoted and belted off before the player
## had taken it in). On a "route" lead:
##  THE ORDER: a route beat that starts with the lead slow (under 60% of the beat's speed) or turning
##   past "order_turn" deg is a move order. The beat's radio line and marker go out while the flight
##   carries on as it was for "wait" s; then she turns onto it ("turn" deg/s) and spools up ("accel"
##   m/s^2); the rest of the wing go "stagger" [from, to] s after her, one by one (Wingman.go_delay),
##   catching up at no more than "catch" m/s over her speed (Wingman.pace_catch: no 235 m/s dash).
##  THE PACE: the beat's speed is her cruise. The player level with her (no more than "level" m behind) or
##   ahead sets it higher: their own speed (and a little more to come up with one out ahead), at most
##   the NOE boost top ("top"; the wing pays for boost as the player does: Wingman._burn_estimate).
##   The player "lag" m or more behind: she eases off, stopped by "stop" m (the regroup; the follow
##   calls, Story._follow, still go out past its r: Kurenai's "close up").
##  THE MODE: the player in jump mode for "mode_t" s and not lagging (walking, running, skimming,
##   hovering): she drops to jump mode too and goes at their pace, the wing with her (Wingman HOLD).
## --pace-off: none of it (tests: the before). --pacelog: PACE lines (each order: the beat, the move-off,
## each wingman's delay from the order to moving off and the wing's top speed in the PACE_WATCH s
## after; every 2 s her speed, the wing's, the player's, the gap).
const PACE_WATCH := 30.0
static var _pace_disabled := "--pace-off" in OS.get_cmdline_user_args()
static var _pace_log := "--pacelog" in OS.get_cmdline_user_args()
var _pace := {}
var _pace_full := false  # the mission's own "pace" block (THE CAPTAIN'S WING: the player sets the pace too)
## ORDER PACE (scripts/order_pace.gd; the Developer 2026-10-16: the wing reacted to CP's orders before she'd
## finished speaking): every lead order but an emergency (a flight fleeing or climbing, the cover of a
## downed player) is a ticket: the lead carries on as it was until its lines are over and the beat's gone
## by (_order_hold), then turns onto the new leg at ORDER_PACE's rate and spools up; the rest follow her
## one by one (_pace_go, Wingman.go_delay). An order on top of a pending one replaces it (OrderPace.merge).
const ORDER_PACE := {"turn": 50.0, "accel": 25.0, "order_turn": 45.0, "catch": 40.0}
var _order_tk := {}
var _order_brake := false  # (the order's leg is well round: she slows while it's said: _order_hold)
const ORDER_BRAKE_TURN := 70.0  # deg: a leg this far round from her way, she slows while the order's said
var _noe_next := false
var _fire_tk := {}  # (the story's hold-fire / open-fire order: ORDER PACE)
var _pace_head := INF  # her heading (rad, yaw) on a paced route: turned onto the leg at "turn"
var _pace_jump_t := 0.0
var _pace_walk := false
var _pace_order_t := -1.0
var _pace_off_t := -1.0
var _pace_moved := {}  # callsign -> s from the order to moving off
var _pace_top := 0.0
var _pace_top_p := 0.0
var _pace_done := true
var _pace_log_t := 0.0
var _pace_lagging := false


## Tests: --pace-test=<walk|run|hover|noe|boost>: on a follow beat's route the test pilot doesn't
## follow her, it sets off for where the route goes in that mode (walking, running on the legs, up on
## the units with Shift, NOE, NOE with Shift: held in stretches, by the heat, never flickered), so the
## wing has to keep up with it (PACE lines: --pacelog).
static var _pace_test := _pace_test_arg()
var _pt_boost := false


static func _pace_test_arg() -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--pace-test="):
			return a.substr(12)
	return ""


## THE HERD AUDIT (FlightNav.Audit; tests: HERD AUDIT PASS / FAIL at the end): the flight's AI wingmen on a
## follow stretch (the flight's mode now: a cue's or the hunt's "fight" isn't one), the lead's turns on a route.
var audit := FlightNav.Audit.new()


## THE FOLLOW AUDIT and THE PLACE AUDIT's feeds (FlightNav; MISSION_RULES 1.3-1.5), twice a second in tests: how far
## the lead is off the route she was given and the plan shown (nav.off_route: while she flies it at NOE, the order
## said, not in its last 600 m where a stop's orbit begins), the wing's lag, and whether the waypoint is on its
## target's living BETA and the plan goes through the point she's flying to.
var _ra_t := 0.0
var _lpos_t := 0.0


var _mlq := 0  # (--cpuprof: mission.ml.* sub-sections of the lead's move)


## Why the lead is slower than the leg's pace (or holding): hud.lead_pace (under FORMATION LOCKED), and a STORY
## line each time it changes (held 1 s first: a frame's dip isn't a reason). The Developer 2026-10-24 #3: the flight
## slowed and nothing said why.
var lead_pace := ""
var _why_want := ""
var _why_t := 0.0


## --- The march: the Laser-class wave is a moving force (a sortie's "march"; 2026-10-10) ---
## The Developer: "The BETA should already be moving: the herd is moving to a defensive line /
## objective to attack and destroy it, that's why we are moving in. Should be always moving
## (simulated), can move faster when we get close and they get aggro'd."
## From the start every herd of the group (the Laser-class and their screen) walks toward the march's
## "toward" (the army's line) at "speed" m/s (x the BETA pace): a formation's mass moved as one
## (Swarm.move_formation: cheap, far off stepped every MARCH_EVERY s; nothing in the mass is simulated
## one by one). Every place that belongs to the wave (the approach, the fix's search area, the guns' aim:
## pt()) moves with it (nest_shift), so where the flight meets it depends on time. A herd the flight
## (the lead, the player, an AI wingman) comes within "surge_r" of turns on it: it surges at
## "surge_speed" toward the flight (_advancing, followed as it moves) to "surge_stop" m; its individuals
## break off and hunt as ever (the Laser-class stop to fire: LaserNet / Swarm as before). Left behind
## (the flight over 2 x surge_r away) it takes up the march again. Within "line_r" of the line it
## assaults it (Defences' assault driver, "line_speed"): the line comes under attack (CP and the line
## call it once; the fact "THE WAVE HAS REACHED THE LINE"). The bombers called: it stops where it is
## (the bombs fall where the call saw it). Host only; clients see the herds move (Net blobs) and
## shift their places by the same centre.
## Log: MARCH lines (every MARCH_LOG s: the wave's centre, how far it has come, each herd's state).
const MARCH_EVERY := 0.5
const MARCH_LOG := 10.0
var _march := {}
var _march_pts := {}  # Vector2 -> true: the compiled places that belong to the wave
var _march_c0 := Vector3.INF  # the wave's centre at the start
var nest_shift := Vector3.ZERO  # how far the wave has come (its centre now minus at the start)
var _march_acc := 0.0
## THE MARCH'S GLIDE (the Developer 2026-10-29, "in the middle of a big pack and they are simulating once a second
## movement"): a marching herd moved in one step every MARCH_EVERY - at 7 m/s a 3.6 m jump twice a second, a stutter
## under you. One within Swarm.ROLL_NEAR of a human now moves every tick at its march velocity (set on the half-second
## pass, which still makes the decisions); the rest still step. bi -> [the blob, velocity].
var _march_glide := {}
var _march_state := {}  # formation index -> "march" | "surge" | "line"
var _march_log_t := 0.0
var march_at_line := false  # the wave has reached the line (StorySortie: the calls)
var march_halt := false  # the bombers are called: the herds stay where the bombs will fall


## (the Developer's LASERJAGD notes 2026-10-21 #11, "beta not moving in the herd here": an assault formation at the
## line (Defences._drive_assault) is spent once its middle is on the line, and what's left of its mass stood there,
## 350 m+ from the flight holding behind it, none in reach to break off. Spent ones within ASSAULT_CREEP_R of a pilot
## creep on at the flight (_creep_groups) till all of it has come within reach. March "assault_creep".)
const ASSAULT_CREEP_R := 1500.0


## THE ONE POINT (MISSION_RULES 1.1 / 1.3 / 1b; the Developer 2026-10-26 08-15-26 #2, "again, waypoint here is pointing
## nowhere near the marker for the Laser-class (tracked)"): a route lead whose "to" is "@waypoint" flies to the beat's own
## waypoint, the very point the HUD's marker sits on (the tracked area, or the revealed group: "tracked:" / "lasers:"),
## not a place of its own. LASERJAGD's find and AL beats flew to role:nest.approach / role:nest.c, the compile's nest
## carried on with the wave's march, while their waypoint was the Laser-class herds' real place: the two drifted kilometres
## apart (the plan's LASERS 1.1 km at 134, the marker 1.6 km at 060). Her "to" follows it every WP_TO_S (the plan
## redrawn once it has moved PLAN_MOVE_M); the beat's own "stop" / "arrive" radius still decides where she stops short
## of it or moves on.
const WP_TO_S := 0.5
var _wp_to_t := 0.0


## THE LINE POSTS (scripts/line_posts.gd; the Developer 2026-10-26 18-55-56 #3, "wingmates just circle mindlessly when
## we've reached the line"): a sortie beat that waits at a defended line (its lead's plan ending in an orbit or a post
## there, or a hold) puts the flight on firing positions along it once the lead's within LinePosts.ARRIVE_R: the lead's
## plan ends on hers (down on the legs), each AI wingmate holds its own (Wingman.story_post), facing the threat; a post
## the BETA reach steps back, a line overrun is given up (the jump-mode fight round her). Posts back off at the beat's end.
var _lpst := {}  # {beat, place, line, posts: {cs: [pos, face, nm, back]}, lead_post, t, stepped: {cs: bool}, given_up}
var _lp_t := 0.0
var _lp_off := "--line-posts=off" in OS.get_cmdline_user_args()  # (tests: the old wait, orbiting over the line: THE LINE AUDIT fails it)


## A column whose head reached the defenders, the rest still in its mass behind: it creeps on as its front
## breaks off, so its back rows come too (the Developer 2026-10-21, FIREFLIES report #11, "grapplers just
## standing still": a column stopped for good once its head was on the farm, its tail parked 350-400 m out,
## just past the individuals' reach (Swarm.ACTIVE_R), the Grapplers at the back of it braced on guard for
## the rest of the stand). Not counted as rolling (the stream's room: _advancing).
var _creep := {}  # formation index -> [target, speed, rolls on the flight]
const CREEP_K := 0.5  # of its rolling speed
const CREEP_TAIL := 260.0  # m: it creeps on while any of its mass is further than this from the target (past the individuals' reach, Swarm.ACTIVE_R 340)
## THE CREEP SENDS THEM ON (the Developer 2026-11-27, CULLING OPERATION: THE LINE #1 / #2, "this grappler moving very
## very slowly", "beta here not moving really"; "BETA don't sleep"): a herd rolling on the flight stops its surge with
## its middle on them and creeps on (above) - but a wide one (THE LINE's wall herds, 1-1.6 km across) crept straight
## on at CREEP_K of its roll (11 km/h) with most of it 400-1000 m out to the sides, out of the individuals' reach for
## good, Grapplers walking in their places at the creep's pace (the zoom's promoted ones too: they keep with the herd).
## Now, twice a second, the ones of a creeping herd's mass between Swarm.ACTIVE_R and CREEP_SEND_R of a pilot of the
## flight are sent at that pilot (Swarm.story_prey: on their own legs, at their own pace; at most CREEP_SEND_N a pass
## per herd, CREEP_SEND_CAP out at once, inside the swarm's broken-off room), and handed back to the usual rules
## (the attention's caps) once within CREEP_SEND_FREE of a pilot.
const CREEP_SEND_R := 1100.0
const CREEP_SEND_N := 6
const CREEP_SEND_CAP := 60
const CREEP_SEND_FREE := 300.0
var _creep_sent: Array = []  # [creature, the pilot it was sent at]
var creep_sent_n := 0  # (tests / logs: sent so far)


## THE LAST OF THEM COME ON (a beat's "stragglers": true; a player 2026-12-14, FIREFLIES' first fight: "the last of the BETA
## ... have trouble waking up and staying awake ... I had to manually aggro them by flying over and shooting at them"). A wave
## that has rolled in is a herd at rest, and the ones of it with no claim on a pilot stood where they were for good: the
## Warrior-class, which hunt no machine (Swarm.ATTN_CAP), in a ring 255 m off the nearest pilot (ATTN_CREEP_STOP), and any left
## behind a pilot that had flown through them, dormant. The fight waits for 97% of the wave, so it waited on them. Now one of
## a rolled-in wave that hasn't moved LAST_STILL m between two looks goes for the nearest pilot (Swarm.story_prey),
## all the way in.
const LAST_EVERY := 2.0  # s between looks
const LAST_STILL := 3.0  # m
const LAST_NEAR := 60.0  # m from a pilot: already at it
const LAST_N := 8  # sent a look at most
const LAST_CAP := 40  # out at once
var _last_t := 0.0
var _last_at := {}  # id -> where it stood at the last look
var last_sent_n := 0  # (tests / logs: sent so far)


## Formations rolling in on the defenders.
const ROLL_CLOSE := 500.0  # m: a formation this close to a human rolls every tick
const ROLL_FAR := 3000.0  # m: a formation this far from every human rolls every ninth tick (a 1-2 m step)


var _frac_cache := {}  # str(group) -> [mission time, fraction]: the "cleared" exit, looked at 4x a second
var _size_cache := {}  # str(group) -> how many it started with (the objective's count: "tally_cleared")


# --- the scripted deaths ---

## The flight's own reaction to a cadet the story has killed (a "kill" cue, or a rush / grapple that ends them): once, as they're gone. The beat's authored
## "dead:<cs>+t" cues come first: with two or more voices of theirs in the first 2 s nothing is added; with one,
## one generic name scream from someone else; with none, the whole death burst (Radio.death_burst).
var _react_done := {}


## The S-voices of the beat's lines chained off `cs`'s death: its "dead:<cs>+s" lines, then every "after:<id>+s"
## off one of those (and on), as far as `within` s after the death (the lines' own lengths not counted: a floor).
const DEATH_CHAIN_S := 20.0


## The reinforcements, built now, in the world but hidden, still and off the wing (no roster,
## radar, radio or targeting) until their entrance: building four machines then (the first in
## each paint scheme builds its parts, 55-120 ms) froze the rescue for 150-240 ms (measured);
## bringing the prebuilt ones in takes ~0.3 ms.
var _prebuilt := {}  # slot -> Wingman


var _pod_guard := false  # the player ejected with the reinforcements on their way: they make for the pod
var _pod_fire_t := 0.0
var _pod_eject_at := -1.0  # --story-eject=<s>: tests: s seconds after going down, J
var _pod_out_at := -1.0  # --story-podout=<s>: tests: s seconds after the pod is down, J again (out)
var _pod_out_t := 0.0
var _down_t := -1.0


## The nearest living BETA coming at `at` (flat m): of the formations rolling in on the beat's places
## (_advancing), or one broken off and hunting; never the Laser-class, never a formation still parked
## out there. [distance (INF: none), where (on the ground + 3 m)]. For the "when:beta:" / "when:seen:"
## cue times (Prologue.when): a line about the BETA being close waits till they are (the Developer
## 2026-10-21, FIREFLIES report #2: "barks re them being right there and weapons free not timed
## properly, beta not here yet").
var _bn_cache := {}  # "x,z" -> [mission_t, result] (a quarter of a second)


## Everyone on their post and down on their feet (the farm beat's "posted": r m).
var _landed_t := -1.0  # beat_t the whole flight was down ("landed" cue time), < 0 not yet
var _landed_at := {}  # cs / "ME" -> beat_t first seen down (log)
var _land_wait_t := 0.0  # seconds the rest have been down with the pilot still up
var _land_n := 0  # land_wait calls made
var _land_next := 0.0  # beat_t the next may go


## A beat waiting on "posted" (until {"posted": r}) with its talk done and the pilot near the post but not
## on it: told so (the Developer 2026-10-21, FIREFLIES reports #8 / #9: "nothing happening" ... "oh it's
## because I'm not on the waypoint, I'm 38 metres away"). After 2 s the objective's key says how far
## ("ON YOUR POST - 38 m TO GO"); after the beat's "post_nudge" {"after": s, "every": s, "say": [line, ...]}
## its lines, each once, in order. --postnudge-test: the test pilot parks short of the post once (Story.auto_post_short).
var _pn_t := 0.0
var _pn_n := 0
var _pn_next := 0.0
var _pn_key := ""  # the objective key before the nudge took it
var _pn_on := false
var _pn_test := "--postnudge-test" in OS.get_cmdline_user_args()
var _pn_test_ok := false


## Four times a second: the fire order, the contact calls, the spotted kinds.
## The calls' breath (the Developer 2026-10-18, report #6: "timing during last stand start is off with barks,
## too compressed"): a contact call or the "wait..." goes out only into air that's been quiet AIR_BREATH s
## (nothing on it, nothing queued), unless BETA are right on someone. OPEN FIRE waits on its "wait..." as ever.
const AIR_BREATH := 1.4
const LANDED_COND_MAX := 60.0  # s after the landing a "landed&<cond>" cue waits for its condition at most
var _air_q := 0.0


## The gallop's Destroyer brought early (the Developer 2026-10-18: "bring it forward but only if there's
## time, spawn it quite far out as all players are probably out of ammo"): seen charging in across the
## fields, it arrives on her scream. Held (hp x 40) so nothing out there stops it; it's the story's own.
const GALLOP_HOLD := 130.0  # m off her it's paced to be at when her gallop cue's due
const GALLOP_REACH := 300.0  # m: further out than this at the cue, it can't be on her in the gallop's 6 s: the claw
const GALLOP_TOP := 56.0  # m/s (Swarm.KINDS destroyer speed)


## The blindside kill (_kill "blindside"): one Grappler-class, brought where she can't see it and
## charging her at its run; due s on it rears up over her (her scream), and the slam that lands
## is the end: the machine caved in, thrown over, the scream cut dead.
const BLIND_REACH := 17.0  # m, centre to centre: up against her (G_CONTACT_R 15.5), the clubs in reach
const BLIND_LATE := 1.5  # s past due still not on her: it's on her anyway (put at her side)


const MOP_REACH := 700.0  # m from the nearest pilot: past it (or out of sight of them all), out of sight it goes
const MOP_EVERY := 0.18  # s between the flight's bursts
const MOP_GONE_MAX := 12  # out of sight a burst at most (sortie audit 2026-10-16: 121 at once, a CAPTAIN'S WING hold's second wave, was a 46 ms frame)


# --- HUD ---

var _group_wp := {}  # "group:<g>" -> where its formations last were
## A detour from the beat's orders, until it's cleared (set_detour({})) or the beat ends. Two kinds:
## - THIS machine's pilot only (LASERJAGD's hunt team: the SL keeps the line and sends the player and a
##   wingman after the hold wave's Laser-class, scripts/resupply.gd): {"waypoint", "marker", "marker_r",
##   "marker_label", "objective", "key", "note"} over the beat's own.
## - The whole flight (scripts/evac.gd: the convoy under attack on the road): {"pt": a points name (moved
##   by whoever set it), objective, key, label, r}: the lead goes there at NOE and fights over it, the
##   waypoint and a NEAR marker are it (set_detour fills in the pilot-only keys from those).
var detour := {}
var _mk_det := 0  # (the detour the marker was worked out for)


## A waypoint on a BETA group, resolved (MISSION_RULES 1.3 / 1.5; the shared waypoint for the HUD's marker and the
## flight alike): on the group's LIVING BETA ("alive:", never the formation's empty centre when they've scattered
## to hunt); once the group's all dead, on what's left of the beat's objective (its other "cleared" groups), else on
## the lead: never on a dead group. Looked at twice a second.
var _wpl_t := -1.0
var _wpl_in := ""
var _wpl_out = null


## "@front": THE PERIMETER's front (REFUGEE (NEW); WaveDirector.front_point): the perimeter point the wave pressing hardest
## is coming at; before the first, the ring's resting point. (A client has no director: the ring's resting point for now.)
var front_override := Vector3.INF  # (THE HEAVY LASER HUNT: StorySortie points the front at it while it's shooting ships)


## "alive:<group>": the middle of that group's living BETA, in their mass or broken off (a small pack
## whose individuals have scattered to hunt: its formation's centre rolls on empty while they're
## elsewhere, so "group:" would mark bare ground). Counted twice a second; none left: the group's centre.
var _alive_t := -1.0
var _alive_at := Vector3.ZERO
var _alive_g := ""


## "near:<group>+<group>...": ENGAGE (the Developer 2026-11-05, BEACHHEAD: "my flight needs a general 'engage at all' order
## so they arent just standing still"): the herd of those groups with NEAR_MIN or more alive nearest the lead (a dense pack a
## little nearer than it is: NEAR_DENSE m off per 10 alive), kept till it's down under NEAR_MIN or another's NEAR_SWITCH m
## nearer; none left: the lead. The flight goes after the BETA, not a place. Looked at twice a second.
const NEAR_MIN := 6
const NEAR_DENSE := 40.0
const NEAR_SWITCH := 400.0
const NEAR_SAMPLE := 30
var _near_t := -1.0
var _near_key := ""
var _near_bi := -1
## (the overnight runs 2026-11-22, HIVE BEACH: HORDE's pitched battle: the nearest pack changed 5-6 times a minute (WAYPOINT AUDIT
## FAIL, limit 4), the lead at 110 m/s pulling 7.9 g turns after each (HERD AUDIT FAIL, limit 5 g): a pack picked is kept at least
## NEAR_HOLD s while it's still there, whatever else comes nearer)
const NEAR_HOLD := 15.0
var _near_since := -100.0
var _near_at := Vector3.ZERO


## "mass:<group>": one formation of a broad line at a time (Story Mission 2's Destroyer line: a
## ring on the whole line's middle would hold the wing over empty ground once the centre's thinned,
## out of reach of the rest): the one still in its mass with the most left in it (nearer the lead
## counts a little more), kept till it's down to a fifth of what it was or 25 left. Counted twice a second.
var _mass_t := 0.0
var _mass_n := {}  # formation index -> living still in its mass
var _mass_n0 := {}  # formation index -> its count at the first look
var _mass_pick := -1


const LHP_SWITCH := 0.7
const LHP_SWITCH_M := 400.0
var _lhp_pick := {}


var _you_lead_t := -1.0
var _you_lead_key := ""
var _re_follow: RegEx = null
var _re_hold: RegEx = null
var _re_lead_n: RegEx = null


const HUD_TXT_DT := 0.2
var _hud_txt_at := -99.0


var _mk_beat = null  # the beat (and lead mode) the marker kind was worked out for
var _mk_mode := ""
var _mk_places := {}  # place -> [kind, r]: from the beats' own arrive conditions
var _mk_say := ""  # a designation line waiting for its beat time (then queued)
var _mk_say_t := 0.0


# --- the flight plan (scripts/flight_plan.gd; see the header) ---

## Hand the flight plan the lead's route as it stands (or clear it): called when the lead's orders,
## the beat or its "flightplan" override change. FlightPlan.set_plan keeps an unchanged plan as is.
const PLAN_MOVE_M := 60.0
const PLAN_MOVE_S := 2.0
var _plan_to := Vector3.INF  # (the lead's "to" the plan was last drawn for)
var _plan_move_t := -99.0


## THE ROUTE AUTHORITY's other half: the plan the player sees is the route the lead was just given (_rt, built once
## in _lead_path_build from _route_chain: the same points, the same curves), never a second build of its own.
var _rt := {}
var _rt_ch: Array = []


## The lead's "to" now lies past where the next briefed leg goes (the Developer's LASERJAGD notes 2026-10-22 #1 / #6,
## "the flights waypoint bugged out", "check waypoints here": the wave marches on toward the line, so the push route's
## last turn point can end up beyond the place the search / the attack goes to next, and the lead flew on to it and
## turned back 170 degrees). It moves on now instead: the next "to" is nearer the lead than this one is, and going on
## would double back more than OVERSHOOT_DEG. Looked at twice a second.
const OVERSHOOT_DEG := 120.0
var _ovs_t := -1.0
var _ovs := false


# --- the lead's curved route (the Developer, 2026-10-11: "make waypoint routes more curved than sudden
# sharp turns, easier for humans"): the lead flies FlightPlan.route through its orders' points, the same
# curves the plan shows, chasing a point FlightNav.LOOK m ahead of itself along it; a "via" is passed at its
# curve's apex. The path ends at its "to" (or the end of that corner's curve, inside the arrive radius):
# a beat that hasn't moved on yet holds the lead there, as before.
var _lp := FlightNav.Path.new()  # the lead's curved route (FlightNav.Path)


var _plan_dirty := false


var _plan_push_t := -99.0
var _lp_v := 0.0  # the speed the lead's route was built for (a faster pace builds it again, wider)


## --pathlog: every lead path's points (tools: the before / after plots, deliverables/flight_paths).
static var _path_log := "--pathlog" in OS.get_cmdline_user_args()


# --- THE KILL DOCTRINE (scripts/kill_doctrine.gd; docs/laserjagd_v2.md "THE KILL DOCTRINE") ---
## The lead picks STRIKE or GRIND on the approach to a Laser-class kill and calls it; the flight takes it up after the
## call (ORDER PACE). Host / solo only: a client hears the call ("say") and is told the pick ("kd").
var kd := KillDoctrine.new()
var kp: KillPressure = null  # THE KILL PRESSURE (scripts/kill_pressure.gd): the kill's shared risk, the FAIR DEATH AUDIT; host / solo
var _kd_prompt := false  # (the HUD's KILL ORDER prompt is ours)
var _kdform_t := 0.0
var _kd_net := ""  # (a client: the host's pick, for the key line)


## THE PACKS' DOCTRINE (the story's "kd_packs": {"strike_max": n}, LASERJAGD (NEW) 2026-10-29, the Developer: "for small
## packs you can probably just NOE in over and blast em, maybe use a chaff, it's only larger packs that might require
## landing and a prolonged firefight"): the doctrine goes by the Laser-class group the flight's on now (the waypoint's
## pick, _lhp_pick): strike_max or fewer living, the STRIKE; more, the GRIND. A new group: the lead calls it afresh.
## [blob, its living Laser-class, its living BETA] of the flight's group now; blob -1 none.
var _kd_blob := -1


var _kd_ack := ""  # a wingmate's ack still to say
var _kd_ack_t := -1.0
var _kd_on_air := false  # (the call's been on the air)


# --- THE PLAN: the lead mode "plan" (THE ROUTE AUTHORITY, scripts/flight_route.gd; docs/laserjagd_v2.md, MISSION_RULES 1-2) ---
# A beat's "lead": {"mode": "plan", "to": place (the beat's waypoint wins: the marker IS the plan's end), "via": [places],
# "speed": m/s, "agl": m, "end": "orbit" | "post" | "land" | "through", "standoff": m (a post off its target: a Laser-class
# group's ring)}. One plan, built from her pose and speed, flown, drawn on the HUD, its end on the live target; the audits.
var route: FlightRoute = null
var _plan_vias: Array = []  # the plan's via places (specs: a moving one is looked up again at each build)
var _plan_vias_left := 0  # how many of them are still ahead
var _plan_said := true  # the beat's order has been said (the plan built again from where she was then)


## A debug scene's formation that would have been in the fight `fought` s by now: that share of it dead
## (FF_FIGHT_S s of fighting kills it all but FF_KEEP), its corpses where it lies.
const FF_FIGHT_S := 35.0
const FF_KEEP := 0.1


## --deadcheck: every 2 s, where each corpse is drawn (its formation's node + its instance)
## against where it was first seen dead: a corpse must never move. Prints the worst drift.
var _deadcheck := "--deadcheck" in OS.get_cmdline_user_args()
var _dead_at := {}
var _dead_t := 0.0


var _skycam := "--skycam" in OS.get_cmdline_user_args() or Array(OS.get_cmdline_user_args()).any(func(x): return String(x).begins_with("--skycam="))
## --skycam=<place>[:far] (tests): over a story place instead (farm: the last stand's perimeter; depot: the
## Kamiyama depot; :far: from a long way off, the whole of it in frame: the depot going up).
var _farmcam := ""
var _farcam := false
var _cam_cs := ""  # --storycam=<cs> (tests): see _process
var _tough_up := 0.0


# --- the autopilot (--auto=story): flies the story like a decent rookie ---

var _ap_hover_t := 0.0
var _wander_beat := ""
var _wander := false
var _lag := false  # --lag=<beat>: the test pilot just hangs back (doesn't keep up)
var _drill_max_arg := -1.0  # --drill-max=<s>: a drill's override gives up this soon (the no-soft-lock test)
var _no_haf := false  # --no-haf: the test pilot flies along but never presses H (the override does)
var _rush_test: Array = []  # --rush=<beat>:<point|x;z>[@s],...: the test pilot breaks off and flies straight at that point (sequence-break tests)
var _rush_said := {}
var _lag_for := -1.0  # --lag-for=<s>: --lag only for the beat's first s seconds (a moderate lag), then it catches up


## --watch=CS[:m] (tests: the capture of a scripted death): the test pilot holds its fire and keeps
## that pilot of the flight dead ahead from 25 m up, closing to within m of them first (0: where it is).
var _watch_cs := ""
var _watch_r := 0.0


var _dodge_log_t := -10.0
