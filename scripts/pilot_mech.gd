class_name PilotMech
extends Node
## The player's TSF: input and movement, simulated in world coordinates.
## Two stances, toggled with Ctrl:
##   JUMP/GROUND (upright): walks, runs, hops, hovers, dodges. Agile, slower.
##   NOE (near-horizontal): sustained low flight on the jump units. Fast, wide turns.
## Mouse X turns the whole mech (deliberately slowly); mouse Y aims; Q/E roll the mech,
## and in NOE a half roll leaves you flying on inverted.
## Height: SPACE raises altitude in every flying mode (NOE, HAF, hover, on the units), C lowers
## it; on the legs Space jumps (a double tap lights the units). LEFT ALT is the dodge key (the mouse's side button M4,
## XBUTTON1, is the same key: Game.setup_inputs): Alt + W / A / S / D is the HARD DASH everywhere but HAF (HardDash,
## scripts/hard_dash.gd, docs/hard_dash.md; the Developer 2026-10-25, reworked 2026-11-11), one routine tuned per mode: on
## the legs a short, violent, high-G skim on the units, ~150 m, ending in a hard plant and a braced recovery; in jump mode
## (hovering, on the units) the same at its height, a retro-brake in the air to end it; in NOE the same slam on top of the
## flight: A / D ~150 m across; W a surge of 80 m/s that keeps its overspeed till a strong drag bleeds it off (~2 s; never
## past 100 m/s over cruise); S THE HARD BURN, the units flat out against the flight (~12 g) till it's thrown ~150 m back
## from where the flight would have gone and stopped dead (3x the propellant, 40 heat, the worst G). Either key may go down
## first. CHAINING: a fresh press cuts the last one's brake and recovery short, and a level one's burn once it's at full speed
## (LINKED, 2026-11-15: the path bends from the one into the next; a press before that is held and fires when it can; never
## the tell); the units don't cool through a dash, so four chained overheat them (heat the only limit).
## Alt + SPACE / Alt + C is the VERTICAL HARD DASH (the Developer 2026-11-05: over a Destroyer-class's charge, under a
## sudden laser ceiling): straight up / down 75 m in jump mode, 50 m in NOE, braked onto the new height and held there (a
## down dash never goes under 6 m over the ground under and ahead of it). On the legs Alt + Space is THE BIG JUMP (the
## Developer 2026-11-11): a deep crouch, then driven up hard and driven down again by the units, ~120 m up and ~300 m along in ~3.8 s (the way WASD leans it, else
## the hull's heading), down on its legs with a hard plant and a braced moment; Alt + C does nothing on the legs. With Alt
## down Space / C are the dash's only: no jump, climb, descent or Space Space / C C from them.
## SPACE twice quickly when already flying (NOE, or in the air on the units) is the same dash up, 50 m (the Developer
## 2026-11-09: "alt + space is hard to press", "for trying to not slam into an obstacle by shooting over it"); on the
## legs Space Space still lights the units.
## THE LATCH (the Developer 2026-11-09; HardDash.LATCH_*, docs/hard_dash.md): a level hard dash that meets a building, a cliff or a
## Fort-class roughly square on stops dead instead of crashing, feet braced on it, for HardDash.LATCH_T s. A FRESH key in that
## time (no Alt) fires a real hard dash off it, by where the hull's facing: the key pointing AWAY from the wall straight off it, the
## way it came; the keys pointing ALONG it ~45 degrees off it that way; the key pointing INTO it, or Space, up and over the top.
## Faced with the wall the view swings round to the way it's leaving; backed or side-on to it the pilot can already see, and the
## machine braces so, its back or its side to the wall. None: the legs come off and it hovers, flies on in NOE or drops.
## Only a hard dash latches.
## It took over the old Alt jet dash on the units (~85 m), the Alt sidestep hop on the legs and NOE's
## Alt-held blasts (NOE_ALT_BLASTS); Q / E keep the hop on the legs and the jet jink in the air, and A/D/S
## TAPPED in NOE are still the kicks (NOE_TAP_T; a tap with Alt down is no tap). With a Type-79 out, the
## dash's way counts as that way's double tap for the sword's directional attacks (SwordCqb._lunge_keys:
## Alt + S then LMB is S S + LMB's attack, cut as the dash carries it in).
## (2026-10-08: back to Space after a day of Alt-climbs; muscle memory.)
## Secret: Q+D or A+E pressed together (CHORD_T) is the ROTATION BURN, a 180-degree pivot on
## asymmetric jump-unit thrust (not in HAF); see _pivot_step. Q+E pressed together (SPIN_WIN, both
## fresh presses) is the SPIN: a full 360 on the units, the best way to throw clingers; see start_spin.
## HAF (High Altitude Flight, H): a sub-mode of NOE, flat out and prone for a fast transit, far
## above the laser ceiling. Command-locked (haf_allowed: a mission's "haf" or a story cue) and
## only from HAF_MIN_AGL up; see _haf_flight.

signal jolt(strength: float)  # an impulse the pilot feels (landing, impact, kick)
signal died(cause: String)
signal stance_changed(noe: bool)
signal damaged(part: String, amount: float)
signal shrugged(part: String, amount: float)  # struck while invulnerable (debug scenes, a story's protection): nothing lost, but felt
signal shook(strength: int)  # a hard dodge or jump that can throw off clinging BETA
signal part_destroyed(part: String)  # a limb or jump unit shot to nothing
signal pod_landed
signal knocked_down(why: String)
signal pinned_changed(on: bool)  # pinned under Tank-class (true), or getting back up (false)
signal landed(impact: float)  # jump mode: the feet hit the ground at this vertical speed (m/s)
signal haf_event(what: String)  # HAF: "on", "off", "locked", "low", "dropped", "revoked"
signal units_event(what: String)  # the jump units cut (C C: "cut") and relit burning down (C again: "retro"): main.gd's toast, the cockpit's gesture
signal assist_event(what: String)  # jump mode's terrain assist (X): "on", "off", "landing" (C held through it)
## A sudden high-G manoeuvre on the pilot (strength in g, 9.81 m/s^2): the hard dash's kick and its brake so far.
## The hook for the passenger's G-strain (docs/cockpit_access_eject_rescue.md: "any sudden high G manoeuvre
## adds strain"); nothing listens yet.
signal g_event(strength: float)

## Components. The two hip jump units are separate parts: lose one and the machine is a cripple
## (much less thrust, sluggish, pulling toward the dead side); lose both and it's finished.
## The shoulder pintle cannons are parts too (l_pintle / r_pintle): exposed equipment, lighter
## than a limb. Below PINTLE_JAM the mount is JAMMED (it tracks slowly, sticks, throws its rounds
## off the reticle: Weapons); at zero the gun is torn off its mount, leaving a sparking stalk.
const PART_MAX := {"head": 100.0, "torso": 150.0, "back": 110.0, "l_arm": 100.0, "r_arm": 100.0, "l_leg": 100.0, "r_leg": 100.0, "l_jump": 100.0, "r_jump": 100.0,
	"l_pintle": 60.0, "r_pintle": 60.0}
## Bit order of the destroyed-parts mask sent to other machines.
const PART_BITS := ["head", "torso", "l_arm", "r_arm", "l_leg", "r_leg", "l_jump", "r_jump"]
const PART_NAMES := {"head": "HEAD SENSOR", "torso": "TORSO", "l_arm": "LEFT ARM", "r_arm": "RIGHT ARM", "l_leg": "LEFT LEG",
	"r_leg": "RIGHT LEG", "l_jump": "LEFT JUMP UNIT", "r_jump": "RIGHT JUMP UNIT", "back": "BACK ARMOUR",
	"l_pintle": "LEFT PINTLE", "r_pintle": "RIGHT PINTLE"}
const PINTLES := ["l_pintle", "r_pintle"]
const PINTLE_JAM := 0.5  # integrity below this: JAMMED
## How much of a hit on the upper body reaches the pintle beside it (on top of the hit itself:
## the cannons are bolted on in the open, nothing shields them).
const PINTLE_SHARE_ARM := 0.25  # an arm hit: the pintle on that shoulder
const PINTLE_SHARE_HEAD := 0.2  # the head / sensor mast between them: one side
const PINTLE_SHARE_TORSO := 0.15  # heavy torso hits (PINTLE_HEAVY and up): the side it came from
const PINTLE_HEAVY := 12.0
const PINTLE_GNAW := 1.0  # Tank-class gnawing at the upper hull (small OVERRUN bites): the mounts take it too
const PINTLE_ROLL := 26.0  # knocked down: the hull lands on one shoulder (+ up to PINTLE_ROLL_RND)
const PINTLE_ROLL_RND := 12.0
const PINTLE_CRASH := 10.0  # a crash: each pintle takes this + PINTLE_CRASH_K x the crash's severity (0..1)
const PINTLE_CRASH_K := 40.0
const PINTLE_CRASH_FROM := 0.5  # (crash k under this: the pintles untouched)
const FOOT_WALK := 2.2  # a person in a fortified suit, m/s
const FOOT_RUN := 3.6
const FOOT_EYE := 1.5  # (eye height on foot: the pilot figures are 1.56 m / 1.65 m, PilotFigure)
const FOOT_STEP_WALK := 1.05  # m per step on foot
const FOOT_STEP_RUN := 1.35

const G := 11.0
const MOUSE_SENS := 0.0016
const MAX_TURN_LEAD := deg_to_rad(80.0)  # how far the commanded heading can run ahead
# The guns' reach relative to the hull (the arm rifles and, upright, the pintles: they converge on
# the reticle): elevation AIM_PITCH_LO..HI; in azimuth the head leads a turn by AIM_LEAD, and under
# formation lock the mouse swings head and guns FORM_FREE_YAW either side. Weapons.arc_ok (the AI
# wing's guns) reads these, so the player's limits and the wing's stay one rule.
const AIM_PITCH_LO := deg_to_rad(-40.0)
const AIM_PITCH_HI := deg_to_rad(30.0)
const AIM_LEAD := deg_to_rad(20.0)
## The blade cursor (the Developer 2026-10-15): with the Type-79 out on the legs and LMB held (the cut
## readied: SwordCqb sets blade_cursor), the mouse moves a cursor across the still view (blade_yaw /
## blade_pitch: the reticle and the cut, not the head) up to BLADE_YAW either side; only pushing past that
## turns the hull. Its pitch reaches BLADE_PITCH (the view's aim and the cursor's together).
const BLADE_YAW := deg_to_rad(60.0)
const BLADE_PITCH := Vector2(deg_to_rad(-60.0), deg_to_rad(45.0))
var blade_cursor := false
## The mouse's motion in the machine over the last few seconds ([msec, relative px]): SwordCqb reads a
## cut's direction from the drag (mouse_drag; the Developer 2026-10-16: drag to aim).
var _mtrail: Array = []
const MTRAIL_MS := 4000


## The mouse's motion since since_ms (Time.get_ticks_msec), px: x right, y UP.
func mouse_drag(since_ms: int) -> Vector2:
	var d := Vector2.ZERO
	for e in _mtrail:
		if int(e[0]) >= since_ms:
			d += e[1] as Vector2
	return Vector2(d.x, -d.y)
var _blade_was := false
## The blade cursor's own offset from the view's aim (rad): the reticle moves across a still view (the
## Developer 2026-10-15: centred a chop, off to a side a diagonal toward it), the head and the hull stay.
## blade_aim() is the aim with it (the sword, the reticle, the guns' aim point, the network).
var blade_yaw := 0.0
var blade_pitch := 0.0


func blade_aim() -> Vector2:
	return Vector2(aim_pitch + blade_pitch, look_yaw() + blade_yaw)
const FORM_FREE_YAW := deg_to_rad(60.0)

# Ground / jump stance
const WALK_SPEED := 13.0  # ~ toggles a steady walk on the legs (and on foot); RUN_SPEED the default
const RUN_SPEED := 25.0  # walking mech: 90 km/h flat out (2026-10-18, the Developer: "I'd rather a good looking realistic mech run than an arbitrary top speed": 33 -> 25; a Destroyer's 56 m/s still runs it down)
## Tests (gait review, 2026-10-14): --walkspeed=<m/s> / --runspeed=<m/s> override the two on-foot speeds.
static var walk_speed := WALK_SPEED
static var run_speed := RUN_SPEED
static var _speeds_read := false
static func _read_speeds() -> void:
	if _speeds_read:
		return
	_speeds_read = true
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--walkspeed="):
			walk_speed = float(a.substr(12))
		elif a.begins_with("--runspeed="):
			run_speed = float(a.substr(11))
const SKIM_SPEED := 100.0  # skimming the ground on boost, any direction (360 km/h: was 75 = 270, slower than plain JUMP MODE's 350; the Developer 2026-11-28 #13 "sprint is slower than regular flight mode here")
const SKIM_ACCEL := 220.0  # m/s^2 (22 g; was 95: the Developer 2026-12-09 #3, Shift "should function as a mini-alt dash of indeterminate length": the alt dash ramps ~400)
const SKIM_CRIPPLE := 0.5  # the Shift skim on bad legs: at least this share of it (the units carry it, the legs drag)
const DASH_DECAY := 45.0  # m/s^2: the landing slide's bleed-off (was 30: the Developer 2026-11-17, "a bit ice skatey")
const HOVER_HEIGHT := 4.0  # inside the band the lasers ignore
## A TSA (the A-10, A10Guns sets tsa_low; the Developer 2026-11-07: "no NOE flight, and only a low and slow hover but thats still a lot
## faster than walking/running"): no HAF, a slow heavy hover at these speeds. NOE at the fighters' own cruise since 2026-12-24 (the
## Developer: "A10 needs more speed", "make it more or less F4 speed in NOE", "no boosting in NOE"; 250 km/h from 2026-12-22): TSA_NOE
## flat out, slower to get there (TSA_NOE_ACCEL), Shift adds nothing, no kick or barrel roll, banks to TSA_BANK at most. Shift's boost
## is jump mode's alone, a modest one (TSA_TOP, TSA_BOOST_ACCEL). No height limit of its own ("cant even get over the wall on seawall",
## "let it get high and low properly": it was held under 18 m, the wall is 66): the lasers are its ceiling too. And (list item 52, the
## Developer 2026-12-20: "a10 is a fat TSA so no fast flight, no dashes") no hard dash of any kind (the big jump, Space Space up), no Q / E
## hop or jink, no spin, pirouette, pivot, vault or flurry: each refused with its line (haf_event "tsa_*", Haf.MESSAGES).
const TSA_WALK := 7.0  # m/s on its legs: a slow heavy tread (MechModel's planted gait keeps the feet down at any pace)
const TSA_RUN := 13.0  # (~47 km/h: the hover is more than twice that)
const TSA_SPEED := 30.0  # m/s (~110 km/h)
const TSA_TOP := 69.4  # m/s with Shift (250 km/h; was 150)
const TSA_ACCEL := 16.0  # m/s^2 (it's heavy)
const TSA_BOOST_ACCEL := 45.0  # m/s^2 with Shift (the fighters' 220)
const TSA_BRAKE := 32.0  # (was 20: it comes out of NOE at 600 km/h now)
const TSA_NOE := FF_NOE_TOP  # m/s (600 km/h, the fighters' without boost): NOE's top, W held or the throttle full
const TSA_NOE_ACCEL := 28.0  # m/s^2 (NOE_THRUST 34.4)
const TSA_NOE_LOW := 0.42  # its too-slow-for-NOE speeds (NOE_SLOW_V 40 m/s: 60 km/h) and lift, as a share of the fighters': into NOE from its slow hover
const TSA_BANK := deg_to_rad(30.0)
var tsa_low := false
const ASSIST_CANCEL_T := 1.0  # s of C held in jump mode with the terrain assist on: assist off, land
const LAND_SINK := 1.0  # m under the ground the C descent aims at with the assist off: a few m/s at the touch
# Propellant (percent of a tank per second; rebalanced 2026-10-08 for ~15 min of sensible mixed
# flying on a full tank: NOE transit with some boost, jump-mode fights on the legs and the units).
# Per minute: NOE cruise 3, NOE boost 15, skate 4, hover 5.4 standing / ~11 moving / ~20-25 fighting
# (dashes, hops), walking free. Hovering recklessly or boosting everywhere still runs a tank dry in
# 5-7 min.
const HOVER_BURN := 0.09  # propellant per second just to stay up
const NOE_BURN := 0.05  # NOE cruise
const NOE_BOOST_BURN := 0.2  # NOE boost, on top of the cruise
const SKATE_BURN := 0.07  # boost-skimming the ground on the legs
const AIR_BOOST_BURN := 0.15  # Shift in the air on the units, on top of the rest
# On the jump units (hovering, or airborne with them lit): WASD flies you about.
const HOVER_SPEED := 97.2  # m/s with WASD (350 km/h; the Developer 2026-11-15, was 250)
const HOVER_TOP := 111.1  # m/s with Shift boost (400 km/h; the Developer 2026-11-15, was 380)
const HOVER_ACCEL := 55.0  # m/s^2 pushing (5.6 g: 0 -> 150 km/h in ~0.8 s; the suits are for this)
const HOVER_BOOST_ACCEL := 220.0  # m/s^2 with Shift (22 g, a mini alt dash: the Developer 2026-12-09 #3; was 75)
const HOVER_BRAKE := 60.0  # m/s^2 retro-braking when you let go
## JUMP MODE STYLE: TSF FOREFRONT (Game.jump_style_ff, 9; the Developer 2026-11-16, a proposed branch off the standard
## jump mode from the TSF FOREFRONT video: burn, coast, burn). Letting go of W/A/S/D coasts on drag, FF_COAST_A +
## FF_COAST_K * speed (~4 g at 350 km/h, ~2.5 g at 180, a long soft tail: 350 km/h to a stop in ~4 s) instead of the 6 g
## retro-brake; pushing against the drift still gets HOVER_BRAKE. The machine leans into its push (ff_lean, drawn only:
## the physics frame, the cockpit and the aim stay level).
const FF_COAST_A := 12.0  # m/s^2
const FF_COAST_K := 0.25  # 1/s
## The lean (the Developer 2026-11-17: "the lean is still too much especially at ground level, an alt dash thrust can tip it
## forward a little but otherwise ... a more general upright posture for regular non alt dash movement"): ordinary pushes
## barely lean (FF_PITCH_* / FF_ROLL / FF_SPEED_*, under FF_LOW_AGL scaled down to FF_LOW_K), the Alt dash's hard burn
## tips it to FF_BURN_* (blended by ff_burn). Was 45 / 30 / 40 / 24 / 20 for every push.
const FF_PITCH_FWD := 10.0  # degrees nose-down at a full forward push
const FF_PITCH_BACK := 7.0  # degrees tipped back braking / pushing back
const FF_ROLL := 9.0  # degrees rolled over into a full sideways push
const FF_SPEED_PITCH := 5.0  # degrees more lean at full speed (forward: nose down; back: tipped back), carried, not pushed
const FF_SPEED_ROLL := 4.0  # degrees rolled into a full-speed sideways drift
const FF_BURN_PITCH_FWD := 24.0  # the Alt dash's hard burn: nose-down
const FF_BURN_PITCH_BACK := 16.0
const FF_BURN_ROLL := 20.0
const FF_LOW_AGL := Vector2(6.0, 30.0)  # m above the ground: the ordinary lean fades in over this
const FF_LOW_K := 0.35  # the ordinary lean's share right down at the ground
const FF_LEAN_RATE := 5.0  # 1/s: how fast the lean follows
## The style's quicker units (the Developer 2026-11-16, "very quick acceleration to 450 km within maybe a second"): WASD 0 -> 350
## km/h in ~1 s (10 g), Shift 0 -> 450 km/h in ~1 s (12.7 g). Fuel and heat per second as the standard style's.
const FF_ACCEL := 98.0  # m/s^2
const FF_BOOST_ACCEL := 300.0  # (was 220, before that 125; the Developer 2026-12-09: "increase shift to 300")
## The Developer 2026-12-09: Shift's top "should not be limited, it should be able to go up to near NOE speed for as long as the
## engines dont overheat" (boost heats the units; overheated, it stops boosting), and the Alt dash "should be able to stack velocity
## up to NOE speed if dashing in same direction over and over". FF_NOE_TOP: the NOE cruise's top (NOE_THRUST / NOE_DRAG, 600 km/h).
const FF_NOE_TOP := 166.7  # m/s (600 km/h)
const FF_BOOST_TOP := FF_NOE_TOP  # (was 125 m/s, 450 km/h)
## THE HARD BURN (the style's Alt + W / A / S / D up in jump mode, in place of the fixed-distance air dash; the Developer 2026-11-16
## from TSF FOREFRONT 7:18: "from near 0 to 510 in a split second with a hard burn", their HUD 60 -> 486 km/h in 0.5 s). The units
## slammed to full drive the whole flat velocity toward FF_HB_V that way at FF_HB_A (whatever was going another way swung round
## with it: 330 km/h the other way to 510 this way in ~1 s), held FF_HB_HOLD s at the top, then let go: no retro, no brace, it
## coasts down on the drag (FF_COAST_*). Same tell (WIND_AIR), fuel, heat and chaining as the dash; the latch still catches it.
## Space / C up on the units in this style (the Developer 2026-11-16: "C and space are currently quite weak", "it should work as per
## the rest of the new flight style"): ~10 g of climb to 250 km/h up, ~10 g pushed down to 290 km/h; letting go brakes onto a hold as
## ever (harder units: a shorter brake). Space Space's 50 m pop is off in this style (Alt + Space has it).
const FF_JET_V := 108.0  # m/s^2 of vertical jet thrust at full (11 g; nets ~10 g of climb)
const FF_CLIMB_MAX := 70.0  # m/s
const FF_DIVE_PUSH := 98.0  # m/s^2 down on top of gravity
const FF_DIVE_MAX := 80.0  # m/s
const FF_HB_V := 141.7  # m/s (510 km/h)
const FF_HB_A := 235.0  # m/s^2 (~24 g)
const FF_HB_STACK := 25.0  # m/s (90 km/h): a hard burn the way it's already going drives on to that speed plus this, up to FF_NOE_TOP
const FF_HB_HOLD := 0.12  # s at the top before it lets go
const FF_HB_MIN := 0.75  # s: nor shorter (from a stop it's about this long; already at the top it let go after 0.12 s: the Developer 2026-12-11, chaining W: "it should keep me boosting not just cut short immediately if im at max speed")
const FF_HB_MAX := 1.4  # s: the burn never runs longer
var ff_burn := 0.0  # 0..1 the hard burn's plume (MechModel.burn_k): the long hard flame
var ff_skim := 0.0  # 0..1 Shift boosting up on the units (MechModel.skim_k): the Alt dash's plume size, a yellower, richer burn
var _hd_ffb := false  # this dash is the Forefront style's hard burn
var _hd_ff_top := -1.0  # s at the top so far (-1: not there yet)
var _hd_ff_v := FF_HB_V  # m/s this hard burn drives to (FF_HB_V, more stacked on a dash the same way: FF_HB_STACK)
const PUSH_BURN := 0.09  # propellant per second pushing
# The old jet dash (2026-10-25: the player's Alt dash is the HARD DASH now, HardDash): an old autopilot's "jump" +
# A/S/D on the units still fires this one, and the AI wing's quick dashes (Wingman._start_dash) fly its numbers.
const DASH_V := 72.0  # m/s, held for DASH_T, then the normal brake: ~85-90 m in all
const DASH_T := 0.5
const DASH_CD := 1.2
const DASH_PROP := 0.25  # ~0.45% a dash all told (with the hover burn and the brake after it)
const DASH_HEAT := 12.0  # (unused since 2026-10-15: only boost heats the units)
const DASH_HOLD := 0.3  # Space still held this long after a dash starts a climb
const HEAT_RATE := 20.0  # per second of boost: 5 s to overheat; a second of Shift heats as one Alt dash (the Developer 2026-11-17: "try to match shift to similar levels"; 25 from 2026-10-15, 16 before)
const COOL_RATE := 25.0  # per second: full to cold in 4 s, the same as boost takes to overheat (the Developer 2026-10-15; was 13)
const HEAT_UNLOCK := 0.0  # overheated: boost locked till the units are this cool (cold: a 4 s lockout; was 35)
const JET_STEP_SPEED := 62.0  # Q/E in the air: a jet-boosted jink
## THE PUSHES DON'T STACK (players' reports on 0.7.8: Q + A / E + D pressed again and again, or Ctrl spammed, "accelerate
## indefinitely"): a push (the jet jink, NOE's kick, NOE's A / D hard dash, Ctrl's shove into NOE) adds its full speed as ever, but
## never takes the speed its way past one push over the fastest the machine goes that way on its own (Ctrl's: NOE's cruise); there
## it adds nothing, takes nothing away, and what it made bleeds off as ever. One press short of that is just as it was. No cooldown,
## no cost: the Developer, "I don't want to punish players for high-skill play".
static func push_room(top: float, along: float, push: float) -> float:
	return clampf(top - along, 0.0, push)
const GROUND_ACCEL := 65.0
const RUN_SPOOL_ACCEL := 65.0  # m/s^2 from a walk to a full run: GROUND_ACCEL, straight into it (the Developer's playtest 2026-11-21: "removing the run walkup so they just start running straight away"; was 9, 13 -> 25 m/s in ~1.3 s)
## THE RUN THROUGH A TURN (the Developer 2026-10-18: "turning basically kills all your speed and you drop back down to
## walking"): running, the momentum swings round with the hull at the full GROUND_ACCEL (only the speed's build-up is
## RUN_SPOOL_ACCEL's), and a sharp swing costs some speed, the legs digging in: of the run's speed, by the swing in one
## turn (_turn_swing, degrees): nothing to RUN_TURN_FREE, then rising through RUN_TURN_COST's points (60 deg 10%,
## 90 deg 20%, 180 deg 30%). The swing eases back off at RUN_TURN_RECOVER deg/s once the turn ends.
const RUN_TURN_FREE := 30.0
const RUN_TURN_COST := [[30.0, 0.0], [60.0, 0.1], [90.0, 0.2], [180.0, 0.3]]
const RUN_TURN_RECOVER := 90.0
var _turn_swing := 0.0


static func _run_turn_loss(deg: float) -> float:
	var c: Array = RUN_TURN_COST
	if deg <= float(c[0][0]):
		return 0.0
	for k in c.size() - 1:
		if deg <= float(c[k + 1][0]):
			return lerpf(float(c[k][1]), float(c[k + 1][1]), (deg - float(c[k][0])) / (float(c[k + 1][0]) - float(c[k][0])))
	return float(c[c.size() - 1][1])
const GROUND_FRICTION := 50.0
# NOE high-G moves (the Developer, 2026-10-09; they replace the one-shot Alt jink). A or D TAPPED
# (pressed and let go inside NOE_TAP_T) WAS a fixed lateral kick (taken out 2026-12-14: _noe_moves), S tapped a fixed retro kick; held
# without Alt they stay the gentle strafe and the proportional brake. Left Alt + A / D HELD is a
# sustained lateral blast, Alt + S held a retro blast. Every one is hard G and costs propellant
# and heat: powerful, never free.
const NOE_TAP_T := 0.18  # s: let go inside this and it was a tap (the kick fires on the release)
const NOE_KICK_V := 32.0  # m/s the tapped lateral kick adds...
const NOE_KICK_T := 0.2  # ...over this (160 m/s^2: ~16 g for a fifth of a second)
const NOE_RETRO_V := 36.0  # m/s the tapped retro kick takes off the flight speed, over NOE_KICK_T
const NOE_KICK_PROP := 0.6  # % of a tank a kick (the old jink was 0.7)
const NOE_KICK_HEAT := 12.0  # (unused since 2026-10-15: only boost heats the units)
const NOE_KICK_CD := 0.6  # s from a kick to the next kick or blast
const NOE_SLIDE_T := 0.35  # s after a kick or blast before the units bend the slide back onto the nose
const NOE_BLAST_A := 70.0  # m/s^2 of the held lateral blast (~7 g sideways)
const NOE_RBLAST_A := 85.0  # m/s^2 of the held retro blast (~8.7 g, thrown into the straps)
const NOE_BLAST_MAX := 1.8  # s a blast can run before the units have to back off
const NOE_BLAST_PROP := 0.25  # % to light one...
const NOE_BLAST_BURN := 1.6  # ...and % per second it runs (six times NOE boost)
const NOE_BLAST_HEAT := 34.0  # (unused since 2026-10-15: only boost heats the units)  # heat per second it runs (boost is 16): ~2 s from cold to overheated
const NOE_BLAST_CD := 0.8  # s after a blast ends
## The Alt-held blasts were retired for the HARD DASH in NOE (the Developer 2026-10-25: Alt was "a slightly pathetic boost
## or dodge"): true brings them back (and takes Alt + A / D / S in NOE off the hard dash: _hd_input).
const NOE_ALT_BLASTS := false
# Jump mode on the legs (no jets): Space tap jumps, Q/E hop sideways. Fifty-odd tonnes thrown
# up by leg servos alone: a short, hard arc that comes down fast (LEG_G while airborne off the
# legs; the jump units, once lit, fly on the normal G).
const LEG_G := 25.0  # m/s^2 (~2.3 g): no float at the top
const LEG_JUMP_V := 15.0  # m/s off the legs: ~4.5 m up, ~1.2 s in the air, down at ~15 m/s
const HOP_SIDE := 25.0  # Q/E sidestep hop: ~22 m sideways in the air (over a TSF length)...
const HOP_UP := 11.0  # ...on a flat ~2.4 m arc, ~0.9 s in the air
const HOP_PLANT := 0.45  # of the hop's sideways speed kept when the feet slam down (they bite)
const HOP_CD := 0.5  # after the landing: the legs need a moment
const HOP_WIND := 0.18  # s of crouch (servos winding up) before a hop leaves the ground
const JUMP_WIND := 0.12  # the same for a Space jump: shorter, it's a straight push
# Jump mode in the air: the jump units' vertical thrust. Hard, but it burns fuel and heats.
const JET_V := 44.0  # m/s^2 of vertical jet thrust at full (4 g; nets ~3 g of climb against gravity)
const JET_RAMP := 0.15  # s from idle to full thrust
const CLIMB_MAX := 32.0  # m/s
const NOE_PULLUP_V := 65.0  # m/s: the NOE assist's climb with the ground ahead NOE_PULLUP_E m or more over the hold
const NOE_PULLUP_E := 25.0
const DIVE_PUSH := 42.0  # C: the units slam you down on top of gravity (nets ~5 g down: off a laser ceiling NOW)
const DIVE_MAX := 60.0  # m/s
## SHIFT ON SPACE / C (the Developer 2026-11-21: "give it boosts to space and C to match its other behavior"): Shift held boosts
## the climb and the dive as it does the flat push (the hover's 55 -> 75 m/s^2, the Forefront's 98 -> 125): the vertical thrust
## times V_BOOST, the tops raised. Heat as any boost (Shift held heats). Standard 115 -> 173 km/h up, 216 -> 288 down; Forefront
## 252 -> 324 up, 288 -> 360 down.
const V_BOOST := 1.36
const BOOST_CLIMB_MAX := 48.0  # m/s
const BOOST_DIVE_MAX := 80.0  # m/s
const FF_V_BOOST := 1.28
const FF_BOOST_CLIMB_MAX := 90.0  # m/s
const FF_BOOST_DIVE_MAX := 100.0  # m/s
const DIVE_TOUCH := 9.0  # m/s: a leg jump's C dive flares to about this at the touch (LAND_SAFE 17)
const BRAKE_TIME := 0.9  # s of retro-brake after letting go of Space / C with the hover off
const IGNITE_KICK := 6.0  # m/s: the jolt upward when the units light mid-jump
const HOLD_T := 0.2  # s: the second Space press held longer than this is a climb, not a tap
const V_BURN := 0.45  # propellant per second of full vertical work beyond holding your weight
const V_HEAT := 14.0  # (unused since 2026-10-15: only boost heats the units)  # heat per second of the same
## Touchdowns in jump mode, by vertical speed (m/s). 24 m/s is a free drop from ~26 m (was 17 m/s, ~13 m: the Developer
## 2026-11-17, "damaged even from low slow drops": about half as often).
const LAND_SAFE := 24.0
const LAND_HARD := 60.0  # legs nearly gone (a free fall from ~165 m); past this the hull takes it too
const LAND_LETHAL := 80.0
const LOOK_T := [0.25, 0.5, 0.8, 1.2]
const GROUND_TURN := deg_to_rad(150.0)

# NOE stance
const NOE_THRUST := 34.4  # m/s^2 forward at full cruise: tops out at 600 km/h (the Developer 2026-11-15; was 30 = ~560)
const NOE_BOOST := 61.3  # m/s^2 more on Shift: 95.7 in all, tops out at 1000 km/h (the Developer 2026-11-15; was 60 = ~970)
const NOE_DRAG := 0.00124  # cruise top 600 km/h, boost 1000 km/h
const NOE_BRAKE := 38.0
const NOE_LATERAL := 26.0
const NOE_CARVE := 42.0  # how hard the jump units bend the flight path (m/s^2)
const NOE_TURN := deg_to_rad(60.0)
const ROLL_RATE := deg_to_rad(160.0)
## NOE roll auto-level: Q/E let go within ROLL_LEVEL of upright and the machine eases back level
## (ROLL_LEVEL_K per second of what's left, never slower than ROLL_LEVEL_MIN: ~0.4 s from 15
## degrees, no overshoot); further over than that, the roll stays exactly where you left it.
const ROLL_LEVEL := deg_to_rad(15.0)
## NOE roll with weight (the Developer 2026-11-16: "make NOE rotation feel better, its also floaty"): Q/E spin the roll
## up at ROLL_ACC (~0.15 s to full rate) and let go it coasts to a stop at ROLL_DEC (a few degrees on, then settles);
## the rate a little stiffer at speed (ROLL_STIFF of it gone at cruise and over).
const ROLL_ACC := deg_to_rad(1100.0)
const ROLL_DEC := deg_to_rad(1500.0)
const ROLL_STIFF := 0.2
## THE BITE: banked, the flight path follows the nose harder (NOE_CARVE up to BANK_GRIP times more at a 90-degree
## bank) and the mouse turns the hull faster (NOE_TURN up to BANK_YAW times more); level flight slides as before.
const BANK_GRIP := 1.2
const BANK_YAW := 0.6
const ROLL_LEVEL_K := 8.0
const ROLL_LEVEL_MIN := deg_to_rad(6.0)
## NOE bank-to-turn: the jump units' lift, banked, pulls the flight path round toward the low
## wing (BANK_A m/s^2 at 90 degrees, ~3.5 g), and the hull yaws with it (a coordinated turn).
## It needs airflow over the nose: nothing below BANK_V0 m/s of forward speed, full from BANK_V1
## (so a faster turn is a wider one). The cost: a hard bank bleeds speed (BANK_BLEED of the side
## force, as drag) and takes lift off the vertical (assist off: you sink; the terrain-follow
## assist holds the height but has BANK_SINK of the side force less to climb with).
const BANK_A := 60.0  # (was 45: a 30-45 degree bank now turns properly, the lift curve below)
const BANK_V0 := 30.0
const BANK_V1 := 130.0
const BANK_BLEED := 0.15
const BANK_SINK := 0.5
const VERT_THRUST := 40.0  # Space up thrust in NOE with the assist off
const SINK_THRUST := 75.0  # C down thrust in NOE (assist off): hard, to duck a laser ceiling
const NOE_FLARE_DEC := 30.0  # m/s^2: the assist's C dive is flared off the deck at this (of the ~40 the units have)
const NOE_FLARE_LAG := 0.2  # s of sink the flare allows for the thrust to come round
const NOE_DRAG_MAX := 62.0  # m/s^2: the drag (airbrake) never decelerates harder, e.g. dropping out of HAF
## THE AIR DRAG TRIAL (0.7.10; E桐子's proposal, the Developer 2026-12-21: "directional drag as a trial - with each TSF getting a
## drag profile based on its inherent shape ... and also its loadout"; TsfStats): with Game.aero_trial on, NOE's drag is this
## machine's, x NOE_DRAG: x nose first (and up / down: the top speed, a dash's bleed), y on a sideways slide nothing is pushing
## (no A / D, kick, blast, dash or spin: _aero_drag). Its shape's (data/tsf_stats) and its loadout's, set at the launch (Main:
## TsfStats.profile). Off, NOE_DRAG every way, as before.
var aero := Vector2(TsfStats.DEFAULT["drag_fwd"], TsfStats.DEFAULT["drag_side"])


## NOE's drag nose first for this machine (the top speed for a thrust is sqrt(thrust / noe_drag())).
func noe_drag() -> float:
	return mv_noe_drag * aero.x if Game.aero_trial else mv_noe_drag


## THE AIR DRAG TRIAL's NOE drag: the speed across the hull (fr, flat_right) drags at aero.y while `free` (nothing pushing it
## sideways), else at aero.x as the rest; one cap as ever (NOE_DRAG_MAX, never under the thrust: else boost has no top speed).
func _aero_drag(fr: Vector3, free: bool, thrust: float) -> Vector3:
	var s := vel.length()
	var lat := fr * vel.dot(fr)
	var cx := mv_noe_drag * aero.x
	var cs := mv_noe_drag * aero.y if free else cx
	return ((vel - lat) * (s * cx) + lat * (s * cs)).limit_length(maxf(NOE_DRAG_MAX, thrust))
## TSF STATS (0.7.10, the brainstorm's item 13; TsfStats, data/tsf_stats/<id>.json "armour" and "move", a custom machine's tsf.json):
## this machine's own, taken in once at the launch (set_stats), plain fields read every tick (never the file, never a lookup by
## name). Without set_stats, or with no mod, every one is exactly its constant (x 1.0): the machine flies and takes damage as ever.
## part_hp: each part's full HP (PART_MAX, the standard, unless its "armour" says otherwise); part_max() / part_ratio() read it,
## and everything that asks how much of a part is left (the HUD, repairs, the wear and story floors) goes through them.
## mv_*: the movement figures it flies with, each the constant(s) it names x its "move" multiplier (TsfStats.MOVE). The AI wing
## keeps its own model and the standard armour (Wingman: PART_MAX).
var part_hp: Dictionary = PART_MAX
var _part_total := -1.0
var mv_walk: float = WALK_SPEED  # walk_speed (and the test's --walkspeed)
var mv_run: float = RUN_SPEED  # run_speed (--runspeed)
var mv_tsa_walk: float = TSA_WALK  # walk_speed
var mv_tsa_run: float = TSA_RUN  # run_speed
var mv_ground_accel: float = GROUND_ACCEL  # ground_accel
var mv_run_spool: float = RUN_SPOOL_ACCEL  # ground_accel
var mv_ground_turn: float = GROUND_TURN  # turn
var mv_leg_jump: float = LEG_JUMP_V  # jump
var mv_hop: float = HOP_SIDE  # hop
var mv_skim: float = SKIM_SPEED  # skim_speed
var mv_skim_accel: float = SKIM_ACCEL  # skim_accel
var mv_hover_speed: float = HOVER_SPEED  # hover_speed
var mv_tsa_speed: float = TSA_SPEED  # hover_speed
var mv_hover_top: float = HOVER_TOP  # hover_top
var mv_ff_boost_top: float = FF_BOOST_TOP  # hover_top
var mv_tsa_top: float = TSA_TOP  # hover_top
var mv_hover_accel: float = HOVER_ACCEL  # hover_accel
var mv_ff_accel: float = FF_ACCEL  # hover_accel
var mv_tsa_accel: float = TSA_ACCEL  # hover_accel
var mv_tsa_boost: float = TSA_BOOST_ACCEL  # hover_boost
var mv_hover_boost: float = HOVER_BOOST_ACCEL  # hover_boost
var mv_ff_boost: float = FF_BOOST_ACCEL  # hover_boost
var mv_hover_brake: float = HOVER_BRAKE  # hover_brake
var mv_tsa_brake: float = TSA_BRAKE  # hover_brake
var mv_climb: float = CLIMB_MAX  # climb
var mv_boost_climb: float = BOOST_CLIMB_MAX  # climb
var mv_ff_climb: float = FF_CLIMB_MAX  # climb
var mv_ff_boost_climb: float = FF_BOOST_CLIMB_MAX  # climb
var mv_jink: float = JET_STEP_SPEED  # jink
var mv_noe_thrust: float = NOE_THRUST  # noe_accel
var mv_noe_boost: float = NOE_BOOST  # noe_accel
var mv_noe_drag: float = NOE_DRAG  # x noe_accel / noe_speed^2 (the tops go as sqrt(thrust / drag))
var mv_ff_noe_top: float = FF_NOE_TOP  # noe_speed
var noe_k: float = 1.0  # a TSA's TSA_NOE_LOW (its lift and the too-slow-for-NOE speeds go by it)
var mv_noe_turn: float = NOE_TURN  # noe_turn
var mv_noe_carve: float = NOE_CARVE  # noe_carve
var mv_bank_a: float = BANK_A  # noe_carve
var mv_noe_lateral: float = NOE_LATERAL  # noe_strafe
var mv_noe_brake: float = NOE_BRAKE  # noe_brake
var mv_roll: float = ROLL_RATE  # roll_rate
var mv_dash: float = 1.0  # dash: a vertical hard dash's height x this
var mv_dash_burn: float = 1.0  # dash: a level hard dash's burn x this (its whole run x "dash": set_stats)
var mv_dash_heat: float = 1.0  # dash_heat
var mv_burn: float = 1.0  # burn
var mv_heat: float = HEAT_RATE  # heat
var mv_cool: float = COOL_RATE  # cool


## Takes in machine `id`'s TSF STATS (TsfStats; `liv`: its loadout, for THE AIR DRAG TRIAL's drag). Once, at the launch (and for
## the simulator's fresh machine): the parts keep their share of what's left, so a full machine starts full.
func set_stats(id: String, liv: Dictionary) -> void:
	aero = TsfStats.profile(id, liv)
	var a := TsfStats.armour_of(id)
	if a != part_hp:
		for k in parts:
			if a.has(k) and float(part_hp.get(k, 0.0)) > 0.0 and float(a[k]) != float(part_hp[k]):
				parts[k] = float(parts[k]) * float(a[k]) / float(part_hp[k])
		part_hp = a
		_part_total = -1.0
	var m := TsfStats.move_of(id)
	_read_speeds()
	mv_walk = walk_speed * float(m["walk_speed"])
	mv_run = run_speed * float(m["run_speed"])
	mv_tsa_walk = TSA_WALK * float(m["walk_speed"])
	mv_tsa_run = TSA_RUN * float(m["run_speed"])
	mv_ground_accel = GROUND_ACCEL * float(m["ground_accel"])
	mv_run_spool = RUN_SPOOL_ACCEL * float(m["ground_accel"])
	mv_ground_turn = GROUND_TURN * float(m["turn"])
	mv_leg_jump = LEG_JUMP_V * float(m["jump"])
	mv_hop = HOP_SIDE * float(m["hop"])
	mv_skim = SKIM_SPEED * float(m["skim_speed"])
	mv_skim_accel = SKIM_ACCEL * float(m["skim_accel"])
	mv_hover_speed = HOVER_SPEED * float(m["hover_speed"])
	mv_tsa_speed = TSA_SPEED * float(m["hover_speed"])
	mv_hover_top = HOVER_TOP * float(m["hover_top"])
	mv_ff_boost_top = FF_BOOST_TOP * float(m["hover_top"])
	mv_tsa_top = TSA_TOP * float(m["hover_top"])
	mv_hover_accel = HOVER_ACCEL * float(m["hover_accel"])
	mv_ff_accel = FF_ACCEL * float(m["hover_accel"])
	mv_tsa_accel = TSA_ACCEL * float(m["hover_accel"])
	mv_tsa_boost = TSA_BOOST_ACCEL * float(m["hover_boost"])
	mv_hover_boost = HOVER_BOOST_ACCEL * float(m["hover_boost"])
	mv_ff_boost = FF_BOOST_ACCEL * float(m["hover_boost"])
	mv_hover_brake = HOVER_BRAKE * float(m["hover_brake"])
	mv_tsa_brake = TSA_BRAKE * float(m["hover_brake"])
	mv_climb = CLIMB_MAX * float(m["climb"])
	mv_boost_climb = BOOST_CLIMB_MAX * float(m["climb"])
	mv_ff_climb = FF_CLIMB_MAX * float(m["climb"])
	mv_ff_boost_climb = FF_BOOST_CLIMB_MAX * float(m["climb"])
	mv_jink = JET_STEP_SPEED * float(m["jink"])
	var na := float(m["noe_accel"])
	var ns := float(m["noe_speed"])
	mv_noe_thrust = NOE_THRUST * na
	mv_noe_boost = NOE_BOOST * na
	mv_noe_drag = NOE_DRAG * (na / (ns * ns))
	mv_ff_noe_top = FF_NOE_TOP * ns
	noe_k = 1.0
	if MechModel.is_a10(id):  # (a TSA's NOE: TSA_NOE flat out, no boost)
		noe_k = TSA_NOE_LOW
		mv_noe_thrust = TSA_NOE_ACCEL * na
		mv_noe_boost = 0.0
		mv_noe_drag = mv_noe_thrust / (TSA_NOE * TSA_NOE * ns * ns)
		mv_ff_noe_top = TSA_NOE * ns
	mv_noe_turn = NOE_TURN * float(m["noe_turn"])
	mv_noe_carve = NOE_CARVE * float(m["noe_carve"])
	mv_bank_a = BANK_A * float(m["noe_carve"])
	mv_noe_lateral = NOE_LATERAL * float(m["noe_strafe"])
	mv_noe_brake = NOE_BRAKE * float(m["noe_brake"])
	mv_roll = ROLL_RATE * float(m["roll_rate"])
	mv_dash = float(m["dash"])
	# (a level dash's run: the ramp's, the burn's and the brake's metres (HardDash.distance); the burn alone stretched so the
	# whole goes x dash: 1 + (dash - 1) x distance / the burn's own metres. At 0.5 the burn is ~12 % of its own, never under 0)
	var full := HardDash.distance(HardDash.K_FWD)
	var own := float(HardDash.V[HardDash.K_FWD]) * float(HardDash.BURN[HardDash.K_FWD])
	mv_dash_burn = maxf(1.0 + (mv_dash - 1.0) * full / own, 0.05)
	mv_dash_heat = float(m["dash_heat"])
	mv_burn = float(m["burn"])
	mv_heat = HEAT_RATE * float(m["heat"])
	mv_cool = COOL_RATE * float(m["cool"])
	var said := TsfStats.describe_stats(id)
	if said != "":
		print(said)


## Part `part`'s full HP on this machine (its TSF STATS armour; PART_MAX, the standard, without).
func part_max(part: String) -> float:
	return float(part_hp[part])


## Every part whole, at its own full HP (a fresh machine: the simulator's, a respawn). A new Dictionary to keep as `parts`.
func full_parts() -> Dictionary:
	return part_hp.duplicate()


## Every part's full HP summed (a whole machine's: the HUD's ARMOUR, the recorders' share).
func part_total() -> float:
	if _part_total < 0.0:
		_part_total = 0.0
		for k in part_hp:
			_part_total += float(part_hp[k])
	return _part_total
# HAF: High Altitude Flight. Lying flat out on the jump units for a transit at ~1100 km/h, with
# coarse handling (a ~2 km turn radius at cruise). Far above any laser ceiling: a Laser-class
# group with line of sight burns it out of the sky, so it's command-locked.
const HAF_MIN_AGL := 300.0  # engage at or above this height over the ground
const HAF_DROP_AGL := 240.0  # sink below this (C, or the ground rising) and it drops back to NOE
const HAF_SPEED := 300.0  # m/s cruise (1080 km/h)
const HAF_BOOST_SPEED := 333.0  # m/s with Shift (1200 km/h): heats the units like any boost
const HAF_SLOW := 170.0  # m/s holding S
const HAF_ACCEL := 20.0  # m/s^2 spooling up (NOE boost to HAF cruise in ~5 s)
const HAF_DECEL := 26.0
const HAF_TURN := deg_to_rad(8.0)  # rad/s of yaw: radius ~2.1 km at cruise, ~4 g
const HAF_TRACK := 1.2  # how fast the flight path follows the nose (1/s): it slides wide in a turn
const HAF_CLIMB := 28.0  # m/s Space / C
const HAF_BURN := 0.14  # propellant per second at cruise (a full-tank transit is ~12 min)
const HAF_LOOK := [1.0, 2.0, 3.5, 5.0, 7.0, 9.0]  # seconds ahead the altitude hold looks for rising ground
const HAF_RECOVER := 60.0  # m/s the hold may climb at by itself when the ground comes up under it

var slot := 1  # wing position 01-04
var pos := Vector3.ZERO
var sim_pos: Vector3:  # where the BETA AI judges this pilot to be (see RemotePilot.sim_pos)
	get: return pos
var vel := Vector3.ZERO
var accel := Vector3.ZERO  # specific force felt in the body frame (1 g removed), for the pilot
var yaw := 0.0  # body heading; forward is -Z at yaw 0
var yaw_rate := 0.0
const TURN_STEP_M := 2.6  # m: a foot's distance from the turn's centre (the steps a turn on the spot takes)
var yaw_target := 0.0  # where the mouse has asked the mech to turn to
var pitch := 0.0  # body pitch (kept level for now)
var ff_lean := Vector2.ZERO  # JUMP MODE STYLE FOREFRONT: (pitch, roll) radians the drawn machine leans into its push (_ff_lean_step)
var roll := 0.0  # body roll about the direction of travel; past +-90 degrees you are inverted
var aim_pitch := 0.0  # weapons/sensor elevation, relative to the body
var haul := false  # THE SUPPORT CARRY (SupportCarry sets it): held between AI wingmen, who fly the machine; the mouse moves the head and guns
var free_yaw := 0.0  # free-look offset (V / middle mouse)
var noe := false
var hover := false  # JUMP MODE: up on the jump units, hovering (Space-Space or X from WALK)
## Jump mode's TERRAIN ASSIST (X): holds hover_alt over the ground ahead, with the drop & catch.
## Off: an altitude hold (hover_alt is then a world height) and C comes right down onto the legs.
var hover_assist := true
var hover_alt := 4.0  # height the hover holds: above the ground (assist), else a world height
var landing := false  # C held through the assist: coming down onto the legs (HUD: LANDING)
var _c_hold := 0.0  # s C has been held in jump mode with the assist on
var stance := 0.0  # 0 upright .. 1 NOE posture (animated)
var grounded := true
var agl := 0.0
var ground_h := 0.0
var assist := true
var noe_agl := 6.0
var cruise := 0.0  # NOE throttle setting from the mouse wheel, 0..1
var haf := false  # High Altitude Flight (always with noe on)
var haf_allowed := false  # authorised by the mission or the flight lead (story cue haf_allow)
var haf_alt := 400.0  # height over the ground (looked ahead) the HAF altitude hold keeps
var propellant := 100.0
## Burn multiplier for this sortie: a mission's "propellant_capacity" (percent of the standard
## tank: extended-range tanks for a long operation) sets it to 100 / capacity. The gauge still
## reads 0-100% of whatever is in the tanks.
var burn_scale := 1.0
const BINGO := 20.0  # percent: just enough left to finish the job and get home (HUD BINGO FUEL)
## Test runs only (--invuln): nothing hurts, knocks down or kills this machine. Never set by default.
var invuln := false
var weightless := false  # tests (a debug scene's "weightless"): clingers ride on it without their weight
var invuln_downs := false  # invuln, but it can still be knocked down (a story's protection in its last stand)
## A story keeps the pilot alive (everything else real: damage, parts lost, knocked down, pinned) till
## its own end (FIREFLIES' last stand: Story._protect's guard). Only kill() is refused.
var no_death := false
## The self-destruct is armed (LastResort's countdown): nothing but the blast ends it. Every hit
## still lands, but no part (the hull included) goes below SD_FLOOR of its armour, and kill() refuses
## every cause but "SELF-DESTRUCT" while the pilot's in the machine. Set by LastResort each tick.
var sd_hold := false
const SD_FLOOR := 0.01
var heat := 0.0  # jump unit heat from boosting, 0..100
var overheated := false  # boost locked out until the units cool
var throttle := 0.0
var boosting := false
var scraping := 0.0
var alive := true
var cause := ""
## What hit this machine hard (the player's: the HUD names it, the Developer 2026-10-19: "what downed me
## here?" / "one-shot by a Grappler from high health" that was two collisions and a swipe). note_hit
## names a blow ("GRAPPLER-CLASS SWIPE", "RAN INTO A GRAPPLER-CLASS - 280 KM/H"); a hard hit nobody
## named is noted by its cause. hits: the last few, [name, torso % after, msec, {part: damage it took}]
## (the parts really hit, so the HUD names those, not always the torso: the Developer 2026-11-02 #4).
const HIT_NOTE_MIN := 15.0
var hit_by := ""
var hit_by_n := 0
var hits: Array = []
var _hit_by_ms := -1000000


func note_hit(what: String) -> void:
	hit_by = what
	hit_by_n += 1
	_hit_by_ms = Time.get_ticks_msec()
	hits.append([what, part_ratio("torso"), _hit_by_ms, {}])
	if hits.size() > 4:
		hits.pop_front()


## "LEFT LEG 75%  LEFT JUMP UNIT 78%": the parts a noted hit really took (the worst first, two at most), each
## with what's left of it; the torso is added whenever it's low, hit or not. A hit with no parts: the torso's.
func hit_parts_text(h: Array) -> String:
	var took: Dictionary = h[3] if h.size() > 3 else {}
	var ps := took.keys()
	ps.sort_custom(func(a, b) -> bool: return float(took[a]) > float(took[b]))
	ps = ps.slice(0, 2)
	if ps.is_empty() or (part_ratio("torso") < 0.35 and not ps.has("torso")):
		ps.append("torso")
	var out := []
	for pn in ps:
		out.append("%s %d%%" % [PART_NAMES.get(pn, String(pn).to_upper()), roundi(part_ratio(pn) * 100.0)])
	return "  ".join(out)

var stride := 0.0
const LAND_PLANT_V := 12.0  # m/s: a landing faster than this that the stick isn't going with skids (PilotMech.skidding)
var _planted := false  # (touched down since the legs last moved it: touchdown)
var skidding := false  # (on the legs faster than a run, off a jet landing: the legs braced, sliding; MechModel.sliding)
## The pilot's controls. type_hold (Comms, the OS console: a line being typed) holds them off on its own count, so what a
## launch or a cutscene sets meanwhile stands when the line closes (players 2026-12-14: the chat open through the carrier
## launch put back the "off" it had found, and the machine wouldn't answer the keys).
var input_enabled := true:
	get:
		return _input_on and type_hold == 0
	set(v):
		_input_on = v
var _input_on := true
var type_hold := 0
## Command has locked this machine out (scripts/misconduct.gd): powered down where it stands; it is
## never drawn as a wreck on the other machines (the state's LOCKOUT_BIT, NET_PROTOCOL 30).
var locked_out := false
const LOCKOUT_BIT := 32768
## The Type-92 shield's block: the pilot state's value 24 (ShieldBlock; remote_pilot.gd poses it): 0 none,
## SHIELD_UP blocking, SHIELD_BROKEN knocked aside (the u16 flags are full).
const SHIELD_UP := 1
const SHIELD_BROKEN := 2
const SHIELD_GONE := 3  # (melted or torn off: others' screens take it off the arm too, docs/MP_AUDIT.md 2)
var shield_code := 0  # (set by ShieldBlock each tick)
## The Type-92 held up blocking (ShieldBlock each tick, the Developer 2026-10-19: "cant run whilst holding shield,
## speed reduction should only apply whilst blocking"): on the legs no faster than a walk while it's up; carried,
## the shield costs nothing (the skim on Shift is the jump units', not the legs': unchanged).
var shield_blocking := false
## The Type-79's state for the network (SwordCqb.code / its move's progress): 0 sheathed.
var sword_code := 0
const SWORD_HOLD_U := 2.0  # (the state packet's sword progress, 0..1: + this while the blade's chambered, docs/MP_AUDIT.md 2)
var sword_u := 1.0
var sword_hold := false  # THE CHAMBERED BLADE (SwordCqb._ch_set): the cut held at the top of its wind-up; others' screens hold it too (sent as sword_u + 2)
var sword2_code := 0  # (the second sword: SwordCqb.code2, NET_PROTOCOL 90)
var sword2_u := 1.0
var auto := {}  # autopilot overrides for tests: {"w":1, "boost":true, "noe":true, "turn":0.2}
## Formation lock (formation.gd): while set, the machine flies itself to {"vel": Vector3 wanted,
## "y": world height wanted, "yaw": heading, "track"/"spd": the HAF track and speed into the slot}. Pilot inputs are ignored meanwhile (a sustained
## one breaks the lock, in Formation); the mouse only moves the head and guns (free_yaw).
var formation := {}
## NOE with nowhere to go: hanging still near the ground on the units flies badly, so after
## NOE_STILL_T at under NOE_STILL_V within NOE_STILL_AGL of the ground it drops to the legs.
const NOE_STILL_V := 15.0  # (was 8 m/s, 0.7 s: the Developer 2026-11-17, it "hangs a bit too long": quicker, more automatic)
const NOE_STILL_T := 0.35
const NOE_STILL_AGL := 15.0
var _still_t := 0.0
## NOE throttled back too slow for too long, at any height: it isn't nap-of-the-earth flight any
## more, so it drops to jump mode and hovers where it is (jump mode is the hovering stance).
const NOE_SLOW_V := 40.0  # m/s horizontal (cruise ~150; was 30 m/s for 2.0 s, the Developer 2026-11-17)
const NOE_SLOW_T := 0.6
var _slow_t := 0.0
var noe_auto_drops := 0  # (tests)

var parts := PART_MAX.duplicate()  # component integrity; torso at zero means the cockpit is gone
var pintles_fitted := true  # the loadout carries shoulder pintles (Weapons.set_loadout); else they're not parts at all
var latched := 0:  # BETA clinging to the mech: weight, and they bite
	set(v):
		# A client hears of new clingers from the host with no leap to go on (the host's swarm
		# calls pounce_impact on its own pilots): a plain thump each.
		if v > latched and alive and phase == "mech" and Game.swarm != null and not Game.swarm.authority \
				and Time.get_ticks_msec() - _pounce_ms > 400:
			jolt.emit(clampf(0.35 + 0.12 * (v - latched), 0.35, 1.1))
		latched = v
var _pounce_ms := -100000
var pounce_n := 0  # leaps that landed on it (tests)
var jump_lost := false  # both jump units gone: no power to fly or walk, it's going down
var thrust_local := Vector3.ZERO  # commanded thrust in the mech's frame (drives the nozzle gimbals)
## Where the pilot is: in the mech, in the ejected cockpit pod, or out of it on foot.
var phase := "mech"
var feed_held := false  # (on foot, caught: a Soldier- or Tank-class has you in its hands, BetaFeed: no walking off)
var carried_by = null  # (THE POD CARRY: the machine carrying this pilot's pod in its hand, scripts/pod_carry.gd)
var pod_saved := false  # (THE POD CARRY: delivered: alive, ejected, out of the fight)
var carried_hand := 0  # (THE POD CARRY: which of the carrier's hands)
var mech_pos := Vector3.ZERO  # where the abandoned machine was left
var mech_basis := Basis()
var mech_yaw := 0.0
## Out by choice (G, Embark): the machine stands intact where it was left, waiting to be boarded.
var dismounted := false
## Boarding state for the network (Embark): +4096 hatch open, +8192 lift down (cosmetic; the old lift, --board=lift).
var board_bits := 0
## Boarding B's moment for the network (Embark: BoardingB.encode, (its timeline, its time); zero standing, nothing out).
var board_code := Vector2.ZERO
## Knocked over (a Destroyer's glancing charge, a Grappler on bad legs, swamped by Tank-class):
## the machine lies on its side, dead weight. The pilot lives until the BETA breach the cockpit.
var downed := false
var down_why := ""  # what put it down (knock_down's why: the model's fall reads it)
## How it went down (MechModel.fall_kind: pounce, swipe, slam, ram, trample...) and the way it was
## shoved (world, flat; zero: unknown): the model's fall by cause (fall_kind_now, fall_from_model).
var fall_cause := ""
var fall_push := Vector3.ZERO
var _down_landed := false
## Pinned: Tank-class piled on and dragged it down. NOT the lethal knock-down: it lies there under
## them (no moving, no guns), gnawed at as before, until the clingers are down to PIN_FREE (a
## wingmate shooting them off; the pilot struggling with Space: STRUGGLE_P a heave, one a
## second), then it gets back up (PIN_RISE s) and can't be pinned again for PIN_GRACE s. The rule
## is the same for every pilot (pin_chance): the more already on, the likelier the next one
## brings it down. SWAMP_N on at once is too many: dragged over for good (knock_down, the breach).
var pinned := false
var rise_t := 0.0  # getting back up (s left)
var pin_grace := 0.0
## Knocked flat by a blow it can get up from (a Destroyer-class's shove: DestroyerImpact): lying
## there as pinned does (the same state on the wire and the model), s until it heaves itself back
## up (unpin), if nothing's on it by then; every blow that lands meanwhile keeps it down longer
## (stun_hit). stun_rise: the rise after it (a blow then puts it straight back down).
var stun_t := 0.0
var stun_rise := false
var _dimp_t := 0.0  # s since the last Destroyer-class blow, counting down (one per collision: DestroyerImpact.DEDUPE_MS)
var _struggle_cd := 0.0
var _struggle_held := false
const PIN_FROM := 4  # clingers already on before the next one can pin it
const PIN_BASE := 0.04  # ...with this chance, rising PIN_STEP for each one more already on
const PIN_STEP := 0.04
const PIN_MAX := 0.4
const PIN_FREE := 2  # up again once it's down to this many
const CRUSH_DOWN_AGL := 6.0  # m: a Destroyer-class's killing blow this low bowls the machine over into the crush death (kill)
const PIN_RISE := 1.6
const PIN_GRACE := 4.0
const PIN_AGL := 6.0  # higher than this a new clinger doesn't pin it: their weight drags it down instead (LOAD_G)
const STRUGGLE_P := 0.3
const SWAMP_N := 10
const PINNED_BIT := 16384  # (in the network state's flags)


# --- hull load: the weight of the Tank-class clinging to it ---
## Every clinger is a few tonnes hanging off the frame, clawing at the hip units' intakes and
## nozzles: a downward pull (LOAD_G m/s^2 each) and thrust sapped (LOAD_SAP each, floor
## LOAD_SAP_MIN, on every move the units make: climbs, rolls, turns, dashes). Without boost the
## units run at their continuous rating, which falls LOAD_NOB a clinger (floor LOAD_NOB_MIN):
## only boost (Shift, overdrive) carries a real load. With G = 11 and JET_V = 44:
##   1-2 on: barely felt (a little extra burn, a slower climb)
##   3-4 on: holds height only on boost, burning and heating hard (~14 s to overheat; without
##           boost it sinks, ~1.5 m/s with 3 on, ~6.5 with 4)
##   5-6 on: can't hold even on full boost: sinks slowly (~1.5 m/s with 5, ~3.5 with 6)
##   7+ on : dead weight, coming down fast (~8 m/s with 7, ~15 with 8), into the Grappler-class
##           claws. The sink (load_sink_v) never passes LOAD_SINK_MAX: dragged down onto its
##           legs, not smashed into the ground.
## The same numbers drive the AI wing (Wingman: load_sink with boost always on).
const LOAD_G := 3.5
const LOAD_SAP := 0.075
const LOAD_SAP_MIN := 0.3
const LOAD_NOB := 0.15
const LOAD_NOB_MIN := 0.25
const LOAD_SINK0 := 1.0  # m/s: the sink as soon as it's short at all
const LOAD_SINK_K := 0.138  # (m/s) per m/s^2 short of holding ...
const LOAD_SINK_K2 := 0.0234  # ... and per (m/s^2)^2: a little short sinks gently, a lot drops
const LOAD_SINK_MAX := 16.0  # (under LAND_SAFE)
const LOAD_BURN := 0.03  # propellant per second per clinger while the units carry them
const LOAD_TURN := 0.06  # turn / roll rate lost per clinger (floor 0.5): sluggish under them
const LOAD_HEAT := 0.45  # boost heat while it's only holding the load up (no WASD): ~14 s to overheat
var load_short := 0.0  # m/s^2 the units are short of holding the load this step (HUD, sound)
var strain := 0.0  # 0..1 the units labouring under a load (engine sound, HUD)


## Thrust sap from n clingers (1 = none).
static func load_sap(n: int) -> float:
	return maxf(1.0 - LOAD_SAP * n, LOAD_SAP_MIN)


## The units' vertical lift ceiling (m/s^2) with n clingers: base = the units' own output
## (damage, overheat) without the load sap.
static func lift_cap(n: int, boost: bool, base: float) -> float:
	var nob := 1.0 if boost or n <= 0 else maxf(1.0 - LOAD_NOB * n, LOAD_NOB_MIN)
	return JET_V * base * load_sap(n) * nob


## The steady sink (m/s, 0: it holds) with n on, the units flat out (boost or not).
static func load_sink(n: int, boost: bool, base: float) -> float:
	if n <= 0:
		return 0.0
	var short := G + LOAD_G * n - lift_cap(n, boost, base)
	return load_sink_v(short) if short > 0.0 else 0.0


## The settled sink (m/s) when the units are `short` m/s^2 short of holding the load.
static func load_sink_v(short: float) -> float:
	return minf(LOAD_SINK0 + LOAD_SINK_K * short + LOAD_SINK_K2 * short * short, LOAD_SINK_MAX)


## The units' vertical push (a_y + G of this step's acceleration) under the load: the units
## make up the pull as long as they can (an altitude hold, a climb, a dive all fly as before),
## then they're flat out and it sinks, at load_sink's rate at most once it's settled. Not lit
## (legs-only jump, falling with the units idle): the pull just adds to the fall.
func _load_vertical(ay: float, lit: bool, base: float) -> float:
	var n := latched
	load_short = 0.0
	if n <= 0:
		strain = move_toward(strain, 0.0, 0.05)
		return ay
	var pull := LOAD_G * n
	if not lit:
		strain = move_toward(strain, 0.0, 0.05)
		return ay - pull
	var cap := lift_cap(n, boosting, base)
	var jy := ay + G
	var push := minf(jy + pull, cap)
	var out := push - G - pull
	if jy + pull > cap:
		var short := G + pull - cap
		if short > 0.0:
			load_short = short
			var v_t := load_sink_v(short)
			if vel.y < -v_t:
				out = maxf(out, (-v_t - vel.y) * 5.0)  # flat out: it settles into the sink (the drag of a 50 t frame, units roaring)
	strain = clampf(push / maxf(cap, 0.1), 0.0, 1.0) * clampf(n / 4.0, 0.25, 1.0)
	return out


## Weight warning state for the HUD: 0 none, 1 carrying (1-2), 2 labouring (holds on boost
## only), 3 sinking even on boost, 4 dead weight (sinking fast).
func load_level() -> int:
	if latched <= 0:
		return 0
	var base := _base_thrust()
	var sb := load_sink(latched, true, base)
	if sb > 6.0:
		return 4
	if sb > 0.0:
		return 3
	return 2 if load_sink(latched, false, base) > 0.0 else 1


## A hard manoeuvre may throw a clinger off (shook: the host's swarm lets one go). Not a sure
## thing: they hold on hard, and a dash or a jink each roll SHED_HARD, a pivot burn SHED_PIVOT, a
## jet step or the units lighting SHED_STEP, a leg jump SHED_HOP; a hard landing (over
## SHED_LAND_V m/s) up to SHED_LAND.
const SHED_HARD := 0.45
const SHED_PIVOT := 0.4
const SHED_STEP := 0.2
const SHED_HOP := 0.3
const SHED_LAND := 0.5
const SHED_LAND_V := 9.0
## SPEED TEARS THEM OFF: flying faster than SPEED_TEAR_KMH (or skating on the ground faster than SPEED_TEAR_GROUND_KMH), every
## SPEED_TEAR_EVERY s one clinger has this chance of being torn off. The player (main.gd) and the AI wing (Wingman._speed_tear)
## alike (the Developer 2026-11-11: a sure one every 1.2 s shed them at NOE as fast as they latched; 25%, then 20%).
const SPEED_TEAR_CHANCE := 0.2
const SPEED_TEAR_EVERY := 1.2
const SPEED_TEAR_KMH := 300.0
const SPEED_TEAR_GROUND_KMH := 150.0


func _shed(chance: float) -> void:
	if latched > 0 and randf() < chance:
		shook.emit(1)


## The chance a Tank-class latching on pins the machine, with `prev` already clinging to it.
static func pin_chance(prev: int) -> float:
	if prev < PIN_FROM:
		return 0.0
	return minf(PIN_BASE + PIN_STEP * (prev - PIN_FROM), PIN_MAX)


var stamina := 1.0  # on foot: running wears you out
var _winded := false

var _prev_vel := Vector3.ZERO
var prev_pos := Vector3.ZERO  # last physics step, for smooth rendering between steps
var prev_basis := Basis()
## Roll and pitch turn the machine about its cockpit (the eye, PIVOT_UP..PIVOT_NOE above the feet),
## not about its feet: `pos` stays the foot point the physics and the ground contact use, and the
## body is drawn shifted by pivot_offset() so the cockpit rolls in place (no clock-hand arc).
## pivot_w is 1 in flight, eased to 0 while knocked down / pinned (lying on the ground, where the
## roll IS a fall about the feet). Remote players and the chase view use the same offset.
const PIVOT_UP := 15.0  # = Cockpit.EYE_HEIGHT_UP
const PIVOT_NOE := 6.5  # = Cockpit.EYE_HEIGHT_NOE
var pivot_w := 1.0
var _jump_held := false
var _dodge_cd := 0.0
var _step_cd := 0.0
var _step_held := false
var _dash_cd := 0.0
# The rotation burn (Q+D / A+E chord): a 180-degree yaw pivot on the jump units.
const PIVOT_T := 0.6  # s for the half turn
const PIVOT_CD := 0.0  # no cooldown (the Developer, 2026-10-08): a burn can follow the last as soon as it ends
const CHORD_T := 0.12  # both keys of the chord pressed within this of each other
const PIVOT_PROP := 0.6
const PIVOT_HEAT := 18.0  # (unused since 2026-10-15: only boost heats the units)
const PIVOT_KEEP_NOE := 0.85  # of the NOE flight velocity kept: you fly on backwards, guns on the threat
var pivot_t := -1.0  # s into a rotation burn; -1: none
# THE BARREL ROLL (the Developer's playtest 2026-11-27 19:22 #6: "i dont think taping QQ or EE does anything in NOE, can you make them
# do barrel rolls (rapid)"): Q Q / E E in NOE, the hull rolled a full turn that way in BR_T with the NOE jink kick to that side (its
# propellant and cooldown), the flight path kept; the roll ends back where it began. Not in HAF, mid-pivot, mid-dash or with no
# propellant. CockpitDress holds the stick twisted and over for it.
const BR_T := 0.55  # s for the full turn
var br_t := -1.0  # s into a barrel roll; -1: none
var br_dir := 0.0  # +1 Q (left), -1 E (right): roll's own sign
var _br_turned := 0.0
var _br_prev_turn := 0.0  # (the turn so far at the last tick's start: cam_basis)
var _br_roll0 := 0.0
var _qe_prev: Array[bool] = [false, false]
var _qe_tap: Array[float] = [-100.0, -100.0]
var barrel_rolls := 0  # (tests)
var pivot_dir := 0.0  # +1 turns left (Q+D), -1 right (A+E)
var _pivot_from := 0.0
var _pivot_cd := 0.0
var pivot_count := 0  # (tests)
var pivot_turn := PI  # the burn's turn: PI the pivot, TAU the spin
var spin_again := false  # Q+E pressed again while a spin's under way (SwordCqb: the twin-blade spin's drill)
var spin_saw := false  # Q+D / A+E pressed while a spin's under way (SwordCqb: the twin-blade spin's buzzsaw)
var pivot_len := PIVOT_T  # s it takes
## THE QUICK TURN, PROGRAMMED (a player 2026-12-31: "choose how much you rotate with the combos Q+D and A+E"; the Developer: "via TSF OS, either
## a set degree turn e.g. 75 degrees, or a held move"): TsfOs.sys "turn", 180 as ever, a smaller angle at the same pace, or 0: it turns for as
## long as both keys are held (_turn_held_step). Propellant, speed lost in NOE and the shake it gives clingers go by the angle. With the sword's
## button (the vault, NOE's cut) it's always the half turn: the cuts are timed to it.
const TURN_MIN_T := 0.2  # s: the shortest set turn
const TURN_MIN_PROP := 0.25  # of PIVOT_PROP: the least a turn burns
const TURN_HELD_RATE := deg_to_rad(180.0)  # rad/s held (the half turn averages 300 deg/s)
const TURN_HELD_UP := 0.12  # s to that rate
const TURN_HELD_DOWN := 0.08  # s to stop once a key's let go
var turn_held := false
var turn_len := PIVOT_T  # the turn's length before any perk (Xinba's roll rate: Tuning._pivot_step)
var _turn_k := 1.0  # the turn, of a half turn
var _turn_paid := 0.0  # propellant asked of _burn for it so far
# The SPIN (the Developer, 2026-10-09): Q and E pressed together, a full 360 on opposed jump-unit
# thrust. Ends facing the way it started, so it's no manoeuvre: it's for the clingers, flung by
# the whip of it (SHED_SPIN, and a second SHED_SPIN2), at over twice a pivot's propellant and heat.
# "Together" is strict: both key-downs within SPIN_WIN of each other and NEITHER held before
# (Q held to roll and E pressed later never spins; nor do fast alternating Q / E rolls).
const SPIN_WIN := 0.1  # s: the one window for the two key-downs (0.06 till 2026-12-11: a hand's own spread missed it, and a miss was a sideways jink instead)
const SPIN_T := 0.6  # s for the full turn (the Developer 2026-12-11: "q+e needs to be faster and it behaves oddly, slight delay"; 1.0 before, the twist back 0.2 s of it)
## NOE, a sword in each hand (SwordCqb's twin-blade spin): its two turns quicker, as fast as the drill's / buzzsaw's that
## follow it (the Developer 2026-11-08: "the initial Q+E spin reads a little slow vs the move after")
const SPIN_T_TWIN := 0.8
const SPIN_T_ONE := 0.5  # s: one sword's 360 cut (SwordCqb "levi" with one blade)
const SPIN_WIND := 6.0  # degrees (22 till 2026-12-11: it read as a delay) the hull twists back before it whips round (on the legs / hover; NOE as it was)
const SPIN_WIND_U := 0.1  # (of the spin; 0.22 till 2026-12-11: the twist back and out of it)
const SPIN_T_FEET := 1.0  # s: the hop spin (on the legs, a sword out), the crouch to the landing's plant
const SPIN_HOP_AT := 0.2  # (of it: crouched and wound back till here, then off the legs)
const SPIN_HOP_V := 9.5  # m/s up off the legs (a low, quick hop: the turn, not the height)
const SPIN_HOP_LUNGE := 7.0  # m/s along the way it faced (the weight thrown into it)
const SPIN_HOP_TURN := Vector2(0.17, 0.66)  # (of it: the turn, from just before the take-off to just before it lands)
const SPIN_HOP_PLANT := 0.85  # the knees on the landing (hop_crouch), eased off by the end
var spin_feet := false  # (this spin is the hop spin)
## THE PIROUETTE (the Developer 2026-12-09: "change Q+E to a proper piroetteing 360 spinning attack with numerous turning cuts for
## all sword variants", "have them interuptable so I can move from a+e to a q+E mid combo if i want (replacing the old method of
## doing it)"): with any sword out, Q+E is one turn on the spot in PIROU_T, SwordMoves.PIROU_CUTS cuts round it (SwordMoves.pirouette);
## on the legs no hop (the units quiet, the legs turn it). Either chord cuts the other short: a pivot / the blender into it (Q+E,
## the E or Q still held from the pivot's chord counts), it into a pivot / the blender. The old follow-ups (Q+E again: the drill;
## a pivot chord: the buzzsaw) are gone with it. false: the old spins (--old-spin).
static var PIROUETTE := not ("--old-spin" in OS.get_cmdline_user_args())
## (the Developer 2026-12-09: "it wants a sped up multiple spin piroette type move"): PIROU_TURNS turns in PIROU_T, the cuts
## SwordMoves.PIROU_CUTS round the lot; (the Developer: "it should need lmb pressing as well") only with the sword's button
## (SwordCqb.blend_btn, as the blender); without it Q+E is the plain spin. PIROU_PROP of the tank ("the fuel cost is far too high
## for these moves").
const PIROU_T := 0.9  # s
const PIROU_TURNS := 3.0
const PIROU_PROP := 0.4
var pirou := false  # (this spin is the pirouette)
var pirou_cancels := 0  # (tests: a chord cut short by the other)
## Q+D / A+E with the sword button (the blender). Vault forward over the target,
## cutting down at the crest. The hull turns 180 to face it on landing.
const BLEND_LAUNCH := 0.12  # fraction of the move spent loading up before takeoff
static var BLEND_T := _arg_f("--blend-t=", 0.7)  # (the Developer 2026-12-09: "the whole move shouldnt be more than maybe 0.5 s"; then "slightly too fast", "try 0.7"; --blend-t= to try others)
const BLEND_DIST := 45.0  # m (a Destroyer-class is 36 long)
const BLEND_H := 7.0  # m of lift with an empty path
const BLEND_UP := Vector2(0.1, 0.9)  # (of it: off the ground, back down)
const BLEND_PROP := 0.4  # (the Developer 2026-12-09: "the fuel cost is far too high for these moves")
var blend := false  # (this pivot is the blender)
var _blend_lead := 1  # opening shoulder, independent of the hull's pivot_dir
## THE BLENDER'S I-FRAMES (the Developer 2026-12-09: "add i-frames since you basically just kill yourself smashing into a
## destroyer"): the whole throw, nothing hurts, knocks down, stuns or kills it (take_damage, knock_down, stun, throw_tumble,
## kill, destroyer_impact, _smash_seat; self-destruct still goes).
## SHORTER (the Developer 2026-12-17: "the i-frames are a bit too generous, one player was just spamming it nonstop and murdered an
## entire herd of destroyers"): the throw's first BLEND_IFRAME s, up and over what's ahead; the landing's open, every time. (None at all on
## one begun within 2 s of the last one's landing, for a few hours: the Developer 2026-12-17, "maybe too unfair, as long as the move isnt full
## i-frames lets try that".) Its own flight still never hurts it, all the way down (`what` a landing or a collision: the path's flown as
## written, at speeds the legs and a house would count).
const BLEND_IFRAME := 0.45
## THE VAULT'S HEAT (the Developer 2026-12-17: "make q+D build up some heat so people cant spam too much"): VAULT_HEAT of the units'
## 100 a vault, and they don't cool while it's flown (as through an Alt dash): the fifth in a row overheats them. Overheated, the chord
## does nothing with the sword's button (no vault, and no plain pivot in its place) until they're cold again, as the dash and boost.
const VAULT_HEAT := 25.0
var vaults_refused := 0  # (tests)
func iframed(what := "") -> bool:
	if not blend or pivot_t < 0.0:
		return false
	return pivot_t < BLEND_IFRAME or (not downed and not pinned and (what == "IMPACT" or what.contains("COLLISION")))
var _blend_p0 := Vector3.ZERO
var _blend_fw := Vector3.FORWARD
var _blend_feet := false  # (started on the legs: the arc over the ground under it; else over the start's height)
var blends := 0  # (tests)
var _bl_dist := BLEND_DIST
var _bl_h := BLEND_H
## THE FLURRY (the Developer 2026-12-09: "qq on the ground is a slight hop to the side, make qq + any sword button a sword flurry that
## jumps you to the side but cuts several times all around"): Q Q / E E on the legs or hovering (not NOE: the barrel roll) with a
## sword button within FLURRY_PAIR of the second tap, either first (SwordCqb): thrown FLURRY_DIST m that way on a low arc, the hull
## whipping round twice (a spin, flurry set: SwordCqb's one / twin-blade spin cut, afresh every half turn), down on its feet.
const FLURRY_T := 1.0
const FLURRY_DIST := 30.0
const FLURRY_H := 4.5
const FLURRY_PROP := 1.0
const FLURRY_PAIR := 0.4  # s between the second tap and the sword button
var flurry := false
var flurries := 0  # (tests)
var qq_at := -100.0  # (game time of the last Q Q / E E off NOE: SwordCqb pairs it with a sword button)
var qq_dir := 0.0  # (+1 Q Q: to the left, -1 E E)
var _qq_tap: Array[float] = [-100.0, -100.0]


## Game time (physics ticks), for pairing presses the same in a test recorded slower than real time.
static func game_now() -> float:
	return Engine.get_physics_frames() * Engine.time_scale / float(Engine.physics_ticks_per_second)  # (time_scale: a test run at x2 / x4 has the ticks to match, test_run.gd)


## THE FLURRY: false if it can't go now (another turn or dash under way, NOE / HAF, no sword ready, no legs).
func start_flurry(dir: float) -> bool:
	if tsa_low:  # (a TSA: no flurry's throw aside)
		qq_at = -100.0  # (said once: SwordCqb asks every tick of the pair's window)
		haf_event.emit("tsa_spin")
		return false
	if servo.locked():  # (SERVO OVERLOAD: the Q Q stays the hop it made)
		qq_at = -100.0  # (said once, as the TSA's)
		servo.refuse("flurry")
		return false
	if pivot_t >= 0.0 or noe or haf or hd_phase != HardDash.PHASE_NONE or not formation.is_empty() or legless() \
			or Game.sword == null or not Game.sword.blend_ok() or downed or pinned:
		return false
	pivot_t = 0.0
	pivot_dir = dir
	pivot_turn = TAU * 2.0
	pivot_len = FLURRY_T
	_pivot_from = yaw
	spin_feet = false
	blend = false
	flurry = true
	_blend_p0 = pos
	_blend_fw = (flat_right() * -dir).normalized()
	_blend_feet = grounded or not hover
	_bl_dist = FLURRY_DIST
	_bl_h = FLURRY_H
	_wind = -1.0
	_hopping = false
	hop_crouch = 0.0
	_lock_roll = true
	qq_at = -100.0
	_blend_off_ground()
	flurries += 1
	if propellant > 0.0 and not jump_lost:
		_burn(FLURRY_PROP)
		kick(0, 1.0)
	jolt.emit(1.0)
	g_move = 1.0
	g_move_side = -dir
	_shed(SHED_STEP)
	servo.special(self, "flurry", FLURRY_T)
	if _spin_log or _noe_log_on:
		LogBatch.out("FLURRY #%d %s at %s" % [flurries, "left" if dir > 0.0 else "right", pos.round()])
	return true


## The blender / flurry leaves the legs: flown by the units (the landing's _ground_contact puts it back on them).
func _blend_off_ground() -> void:
	if grounded and not hover:
		grounded = false
		_leg_air = false
		jets_lit = propellant > 0.0 and not jump_lost


## Lift the vault over the tallest target on its path. Keep the same clearance
## at the hull origin as before (3 m standing, another 3 m from hover).
const BLEND_CLEAR := 3.0
const BLEND_H_MAX := 26.0
const BLEND_HOVER_CLEAR := 3.0
func _blend_clear_h() -> float:
	var h := BLEND_H
	if Game.swarm == null:
		return h
	for c in Game.swarm.near(_blend_p0 + _blend_fw * _bl_dist * 0.5, _bl_dist * 0.5 + 20.0):
		if not bool(Swarm.balive(c)):
			continue
		var kd: Dictionary = Swarm.KINDS.get(String(Swarm.bkind(c)), {})
		var to: Vector3 = Swarm.bpos(c) - _blend_p0
		var along := Vector3(to.x, 0.0, to.z).dot(_blend_fw)
		var side := absf(Vector3(to.x, 0.0, to.z).dot(Vector3(-_blend_fw.z, 0.0, _blend_fw.x)))
		if along < 0.0 or along > _bl_dist or side > float(kd.get("r", 3.0)) + 6.0:
			continue
		var top := Swarm.bpos(c).y + float(kd.get("h", 3.0)) - (Terrain.ground(Swarm.bpos(c)) if _blend_feet else _blend_p0.y)
		var need := top + BLEND_CLEAR
		if not _blend_feet:
			need += BLEND_HOVER_CLEAR
		h = maxf(h, need / maxf(sin(PI * along / _bl_dist), 0.35))
	return minf(h, BLEND_H_MAX)


## Where the blender (or the flurry) has the machine at f (0..1 of it): the height by the way along (a curve over the ground it
## crosses, its top where the path's tallest BETA was reckoned).
func _blend_at(f: float) -> Vector3:
	var g := clampf((f - BLEND_LAUNCH) / (1.0 - BLEND_LAUNCH), 0.0, 1.0) if blend else clampf((f - BLEND_UP.x * 0.5) / (1.0 - BLEND_UP.x), 0.0, 1.0)
	var d := sin(PI * 0.5 * g)  # (off at full speed, easing into the landing: the Developer 2026-12-09 "the startup sequence is far too slow"; was eased in and out, it crept for its first ~0.15 s)
	var p := _blend_p0 + _blend_fw * _bl_dist * d
	var lift := _bl_h * sin(PI * d)  # rise with the dash from either stance
	p.y = (Terrain.ground(p) if _blend_feet else _blend_p0.y) + lift
	return p
var _hop_spin_up := false
var _hop_spin_land := -1.0


## The sword's button just after a plain pivot's chord (SwordCqb.BLEND_LATE): the pivot started again from where it began, as the
## blender. False if it can't be.
func blend_late() -> bool:
	if pivot_t < 0.0 or blend or flurry or noe or overheated or servo.locked():  # (overheated: the plain pivot goes on, THE VAULT'S HEAT; so with SERVO OVERLOAD)
		return false
	var d := pivot_dir
	pivot_t = -1.0
	yaw = _pivot_from
	yaw_target = yaw
	_pivot_cd = 0.0
	propellant = minf(propellant + _turn_paid * burn_scale * mv_burn, 100.0)  # (the plain pivot's burn handed back: start_pivot takes it again)
	start_pivot(d)
	return blend


## A turn under way cut short by the next chord (THE PIROUETTE): ended where it is, the blender's / flurry's flight let go (on
## from where it had got to, under the units' and the legs' own rules again).
func _pivot_cancel() -> void:
	pivot_t = -1.0
	yaw_rate = 0.0
	yaw = wrapf(yaw, -PI, PI)
	yaw_target = yaw
	if blend or flurry:
		blend = false
		flurry = false
		# (its throw isn't kept: up over a Destroyer-class it climbs at 160 m/s, and Q + E in it threw the TSF 550 m up. tools/destroyer_fling_test)
		var fl := Vector3(vel.x, 0.0, vel.z).limit_length(DASH_V)
		vel = Vector3(fl.x, clampf(vel.y, -HOP_UP, HOP_UP), fl.z)
	hop_crouch = 0.0
	_hop_spin_up = false
	_hop_spin_land = -1.0
	pirou_cancels += 1
	if _noe_log_on or _spin_log:
		LogBatch.out("PIVOT cut short at yaw %.0f" % rad_to_deg(yaw))


func _hop_spin_step(f0: float, f: float) -> void:
	if f < SPIN_HOP_AT:
		hop_crouch = SwordMoves.soft(f / SPIN_HOP_AT)  # (down into the crouch, the knees loading)
		_hop_spin_up = false
		_hop_spin_land = -1.0
		return
	if f0 < SPIN_HOP_AT and grounded and not legless():
		var fw := -basis().z
		vel += Vector3(fw.x, 0.0, fw.z).normalized() * SPIN_HOP_LUNGE * leg_factor()
		vel.y = SPIN_HOP_V * leg_factor()
		grounded = false
		_leg_air = true
		jets_lit = false
		_hop_spin_up = true
		hop_crouch = 0.0
		jolt.emit(0.6)
		_stomp(1.0)
		return
	if _hop_spin_up and grounded:
		_hop_spin_up = false
		_hop_spin_land = f
		jolt.emit(0.9)
	if _hop_spin_land >= 0.0:
		# (landing right as the spin ends, _hop_spin_land 1.0: span() divided 0 by 0 and the crouch was NaN from then on,
		# which reached the cockpit's camera and arms: the view went black for the rest of the sortie. A player 2026-12-15,
		# twin swords: "I was trying to spin during NOE and all of a sudden my visions goes black")
		hop_crouch = SPIN_HOP_PLANT * (1.0 - SwordMoves.soft(SwordMoves.span(f, _hop_spin_land, 1.0))) if _hop_spin_land < 0.999 else 0.0
		if hop_crouch < 0.02:
			hop_crouch = 0.0
const SPIN_CD := 0.0  # s after a spin ends before the next (none, the Developer 2026-11-19: "remove the cooldown on q+E type attacks"; was 3)
const SPIN_PROP := 1.5  # % of a tank (a pivot 0.6)
const SPIN_HEAT := 34.0  # (unused since 2026-10-15: only boost heats the units)  # (a pivot 18)
const SPIN_KEEP_NOE := 0.8  # of the NOE flight velocity kept (the hull side-on to the air half the turn)
const SHED_SPIN := 0.65  # the first clinger thrown
const SHED_SPIN2 := 0.3  # ...and, if it went, a second
var spin_count := 0  # (tests)
var spin_shed := 0  # clingers the last spin threw (tests)
var servo := ServoStrain.new()  # SERVO STRAIN (list item 45): the special sword moves' load on the joints, the wear and the lock at its top
var _spin_cd := 0.0
var _q_key := false  # Q / E each on its own (roll_in is Q - E: both held reads as neither)
var _e_key := false
var _jink_t := 9.0  # s since the last Q/E jet jink in the air...
var _jink_dv := Vector3.ZERO  # ...and the velocity it added (a spin straight after takes it back)
var _ck_t := [9.0, 9.0, 9.0, 9.0]  # s since Q, E, A, D were last pressed
var _ck_held := [false, false, false, false]
var _dodge_held := false
var _lock_roll := false  # the chord's Q/E, ignored until let go
var _lock_side := false  # the chord's A/D, likewise
var _roll_v := 0.0  # rad/s: NOE roll rate (ROLL_ACC / ROLL_DEC)
var _roll_settle := false  # a roll the pilot didn't put there (formation lock, HAF's bank): NOE levels it out from any angle
var _boost_held := false
var _jinking := false
# NOE high-G moves (see NOE_TAP_T).
var _tap_sd := 0  # A/D held: -1 / +1, 0 none
var _tap_st := -1.0  # s it's been held, while it can still be a tap; -1: can't (a hold, Alt, a chord)
var _tap_bk := false  # S held
var _tap_bt := -1.0
var _kick_t := 0.0  # s of a kick's burn left
var _kick_kind := 0  # 1 lateral, 2 retro
var _kick_sd := 0.0  # a lateral kick's side (+1 right)
var blast := 0  # a held blast: -1 left, +1 right, 2 retro, 0 none
var blast_t := 0.0
var _blast_latch := false  # a blast ended on its own: Alt and the key let go before another
var _noe_cd := 0.0
var _slide_t := 0.0  # the slide kept (no carve) this much longer
var _move_heat := 0.0  # heat per second from a blast (into the step's heat)
var g_move := 0.0  # 0..1 the G of a kick or blast on the pilot (the HUD's grey-out)
var g_move_side := 0.0  # +1 the push is to the right (the pilot thrown left: grey from the left edge), -1 the other way, 0 a retro
var noe_kicks := 0  # (tests)
var noe_blasts := 0
var _mv_log := {}  # --noelog: the move being measured
# Jump-mode vertical state.
var _ajet := 0.0  # vertical jet acceleration being produced (m/s^2), slewing toward what's wanted
var jets_lit := false  # airborne on the jump units (not a legs-only jump or hop)
var _leg_air := false  # airborne off the legs alone: a second Space press lights the units
var _air_press := false  # Space was pressed in the air (so holding it thrusts)
var _ign_t := -1.0  # since the units lit on a second press: tap (hover) or hold (climb)? -1: decided
var _brake_t := 0.0  # retro-brake left after letting go (hover off)
var _vcmd := 0  # last frame's manual vertical command: 1 climb, -1 dive, 0 none
var burst := 0.0  # 0..1 a surge of roar and flame (ignition, a hard brake, the catch burn)
var catching := false  # hover on high up: falling to the computed burn point, then the burn
var catch_burn := false  # the catch's retro-burn is on
var _dash_t := 0.0  # a dash carrying you (no steering or braking until it's spent)
var _dash_space := -1.0  # Space held since a dash press (s); -1: not a dash press
var dash_count := 0  # dashes fired (tests)
var kick_n := 0  # counts jet kicks (the cockpit audio fires a one-shot on each new one)
var kick_kind := 0  # the last kick: 0 a thrust burst (ignition, dash, climb, boost), 1 a retro blast
var last_impact := 0.0  # vertical speed of the last touchdown (m/s)
var hop_crouch := 0.0  # 1 while the legs wind up for a jump (the model crouches; sent as a flag)
var _wind := -1.0  # wind-up time left before a leg jump / hop leaves the ground; -1: none
var _wind_dir := Vector3.ZERO  # the hop's sideways direction (zero: a Space jump straight up)
var _wind_press := false  # Space pressed again during a jump's wind-up: light the units once up
var hop_count := 0  # hops made (tests)
var land_n := 0  # counts touchdowns on the legs (the cockpit dips on each new one)
var _hopping := false  # airborne in a Q/E hop (its landing plants the feet)
# THE HARD DASH (Alt + W / A / S / D on the legs or in jump mode: HardDash has the move and its numbers).
const HD_BIT := 65536  # (the network state's flags: a hard dash under way, NET_PROTOCOL 76)
var hd_phase := 0  # HardDash.PHASE_*: none, wind, burn, brake, recover
var hd_k := -1  # its way (HardDash.K_*: SwordCqb's lunge ways)
var hd_count := 0  # hard dashes started (SwordCqb reads a new one as that way's double tap; tests)
var hd_refused := 0  # (tests) Alt + a way pressed on cooldown, mid-dash, overheated or dry
var hd_chained := 0  # (tests) dashes that cut the last one's brake or recovery short (_hd_chainable)
var hd_cd := 0.0  # s to the next
var hd_noe := false  # flown in NOE: an extra on top of the flight (HardDash.NOE_*)
var hd_skim := false  # from the legs (or low, off a leg jump): skims SKIM m up, ends planted on its feet
var hd_planted := false
var hd_last := {}  # (tests, --hdlog) the last finished one: "k", "dist", "prop", "heat", "vmax", "shed", "t"
var hd_log: Array = []  # (tests) every finished one, as hd_last
var _hd_t := 0.0  # s into the phase (the burn's and the brake's clock runs on from the burn's start)
var _hd_dir := Vector3.ZERO
var _hd_v0 := 0.0
var _hd_thr := 1.0
var _hd_burn := 0.0
var _hd_prev := Vector2i.ZERO  # last step's way keys (fwd, side) as signs: a fresh one with Alt held fires it
var _hd_tl := Vector3.ZERO  # the units' push in the hull frame while it burns / brakes
var _hd_stat := {}
var hd_vert := false  # the VERTICAL hard dash (Alt + Space up, Alt + C down: HardDash.K_UP / K_DOWN)
## THE PLUNGE (the Developer 2026-11-19: "if im mid air dash + c + any sword attack button does a downwards thrust that retros the TSF
## down hard and slams its sword into the ground at its feet"): an Alt + C dash with a sword cut pressed (SwordCqb._plunge_tick) is
## driven all the way down, the retro at the last, and planted on its legs (_plunge_plant): the sword's stab goes in there.
var hd_plunge := false  # this Alt + C is the plunge (driven to the ground, not VERT_DIST)
var plunge_n := 0  # plants made (SwordCqb: the stab goes in at each new one)
var plunge_at := Vector3.ZERO  # where the last one planted
var _hd_pl_brace := false  # braced after the plant (PLUNGE_BRACE s, not cut short)
const PLUNGE_BRACE := 0.9  # s braced on the stuck sword after the plant: a sitting target, the price
const PLUNGE_TOUCH_V := 9.0  # m/s down at the touch (under LAND_SAFE: no harm, but it slams)
const PLUNGE_T_MAX := 8.0  # s the drive down may run (from very high: the vertical dash's own cap is 3)
var _hd_dist: float = HardDash.VERT_DIST  # how far this vertical dash goes (Space Space: HardDash.SPACE_DIST)
var _space_tap_t := -100.0  # when Space last went down in the air (Space Space: the 50 m dash up)
var _hd_ty := 0.0  # its new height (world y): VERT_DIST m from where it lit, a down one never under _hd_floor()
var _hd_prev_v := 0  # last step's Space / C as a sign (+1 Space, -1 C): a fresh one with Alt held fires it
var _alt_jump := false  # Space held with Alt down: the vertical dash's, not a jump, climb or double tap
var _hd_lean := Vector2.ZERO  # (fwd, side) held at the press: THE BIG JUMP leans that way (none: the hull's heading)
var _hd_retro := false  # the big jump's last-moment retro is lit
var _hd_hb := false  # this one is NOE's HARD BURN (Alt + S in NOE: HardDash.HB_*)
var _hd_vb := 0.0  # the hard burn's speed back (m/s, HardDash.hb_vb)
var _hd_want := 0.0  # the hard burn's speed along its way (back) now
var _noe_over := false  # NOE Alt + W's overspeed is being bled off (HardDash.NOE_OVER_*)
var _noe_ref := 155.0  # m/s: NOE's top speed for the thrust (the overspeed's reference; set every NOE step)
var _over_t := -1.0  # (tests, --hdlog) s since the last W surge let go; < 0 none
var hd_over := {}  # (tests) the W surge's overspeed: "peak" m/s over cruise at the most, "at1" / "at2" / "at3" over cruise 1 / 2 / 3 s after
static var _heat_log_on := "--heatlog" in OS.get_cmdline_user_args()
static var _hd_log_on := "--hdlog" in OS.get_cmdline_user_args() or "--inputlog" in OS.get_cmdline_user_args()
var wl_t := -1.0  # THE LATCH: s left braced on a surface (HardDash.LATCH_T; < 0 not latched. "latched" is the clingers' word)
var wl_n := Vector3.UP  # the surface's normal (world), the way the machine springs off it
var wl_in := Vector3.ZERO  # the flat way it was going when it hit
var wl_top := INF  # the top of what it's on (world y; INF: not known)
var wl_fort = null  # the Fort-class it's riding (FortClass; null: something that stays put)
var wl_count := 0  # (the latches so far: the cockpit's gesture, tests)
var wl_log: Array = []  # (tests, --hdlog) "ev": latch / kick / off, as the LATCH lines say
var _wl_pos := Vector3.ZERO  # where it's held (feet, world)
var _wl_vel := Vector3.ZERO  # what its anchor is doing: anything else on vel is a blow that threw it
var _wl_seg := 0  # on a Fort-class: which part (FortClass.latch_point), how far along it, and where it's held from it in the Fort's frame
var _wl_s := 0.0
var _wl_rel := Vector3.ZERO
var _wl_nl := Vector3.UP
var _wl_legs := false  # the dash started from the legs: with no key it falls as a jump does
var _wl_cool := 0.0  # s till it can latch again
var _hd_kick := false  # this dash is a kick-off from a latch: the way is _hd_kick_dir, the level profile flown from a stop in any mode
var _hd_kick_dir := Vector3.ZERO
var _wl_over := Vector3.ZERO  # a kick-off up: the way over the top, once it's clear of it (_wl_over_y)
var _wl_over_y := INF
var _wl_sw_t := -1.0  # THE LATCH's swing of the view as it leaves (faced with the wall): s into it; < 0 none
var _wl_sw_len := 0.35
var _wl_sw_a := 0.0  # rad in all


func _ready() -> void:
	ground_h = Terrain.ground(pos)
	prev_pos = pos
	prev_basis = basis()


func basis() -> Basis:
	return Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch + _wob) * Basis(Vector3.BACK, roll + _lean)


# --- THE LEG TANKS (the Developer 2026-10-30: "they get their legs torn off a hell of a lot and it doesnt really
# matter ... the thigh and leg is fuel storage, so both legs ripped off should leave the TSF with almost no fuel, and
# also make it harder to fly since its unbalanced"). Shared with Wingman (its own copy of the same rules). ---
## Each leg holds this % of the propellant; the torso and the back the rest. A leg lost takes its share of what's in
## the tanks and its capacity with it (no refill brings that back); a leg below LEAK_BELOW leaks, harder the worse it is.
const LEG_TANK := 35.0
const LEAK_BELOW := 0.33
## Half what it was, and slower as the tanks empty (x what's left: leak_now), the Developer 2026-12-30: "might be too high / scales to how
## much fuel you have left".
const LEAK_MAX := 0.25  # %/s from a leg at its last hp, the tanks full (0.5 until then, whatever was left)
## A sound leg never comes off to one blow, however big: it's left hanging on at LEG_FLOOR hp (crippled: limping,
## leaking), the rest of the blow into the hips and hull at LEG_SPILL; only a leg already at its floor comes off to the
## next blow (the Developer 2026-11-03: "a lot of TSFs get legs ripped off ... rather than legs just popping off like a
## gecko tail"). A blow of SEVER_MIN or more (what took a leg off before) throws the machine about instead.
const SEVER_MIN := 50.0
const LEG_FLOOR := 10.0
const LEG_SPILL := 0.3
## A leg at LEG_FLOOR is still on but does nothing: the machine limps on the other, dragging it (leg_factor: one
## crippled CRIPPLE_ONE of a run, no running or skimming; two, or one crippled and one gone, CRIPPLE_BOTH); hops and
## jumps off the legs at CRIPPLE_HOP. The next blow still takes it off.
const CRIPPLE_ONE := 0.25
const CRIPPLE_BOTH := 0.1
const CRIPPLE_HOP := 0.3


## Legs hanging on at their floor (on, but dead weight).
static func crippled_legs(pp: Dictionary) -> int:
	var n := 0
	for l in ["l_leg", "r_leg"]:
		var v := float(pp[l])
		if v > 0.0 and v <= LEG_FLOOR + 0.01:
			n += 1
	return n
## Unbalanced: one leg off, in the air it yaws toward the leg it still has (LEAN_YAW rad/s to fight) and leans
## LEAN rad; both off, it pitches about in the air (WOB rad); either way the units burn more holding it level.
const LEAN := 0.16
const LEAN_YAW := 0.16
const WOB := 0.09
const BURN_ONE := 1.15
const BURN_BOTH := 1.25
var _lean := 0.0
var _wob := 0.0
var _wob_t := 0.0


static func legs_off(p: Dictionary) -> int:
	return int(float(p["l_leg"]) <= 0.0) + int(float(p["r_leg"]) <= 0.0)


## The tanks' size now (% of a whole machine's): 100 less LEG_TANK for each leg gone.
static func cap_of(p: Dictionary) -> float:
	return 100.0 - LEG_TANK * legs_off(p)


func prop_cap() -> float:
	return cap_of(parts)


## The burn's multiplier for the balance (1 with both legs on).
static func imbalance_burn(p: Dictionary) -> float:
	return [1.0, BURN_ONE, BURN_BOTH][legs_off(p)]


## A leg tank's leak this second (both legs), in % of the whole: 0 above LEAK_BELOW.
static func leak_rate(p: Dictionary, pmax: Dictionary) -> float:
	var r := 0.0
	for pn in ["l_leg", "r_leg"]:
		var k := float(p[pn]) / float(pmax[pn])
		if k > 0.0 and k < LEAK_BELOW:
			r += LEAK_MAX * (1.0 - k / LEAK_BELOW)
	return r


## The leak with this much left in the tanks: the emptier, the slower.
static func leak_now(rate: float, left: float) -> float:
	return rate * clampf(left / 100.0, 0.0, 1.0)


## How low a leak can take the tanks: a leaking leg drains its own share, not the hull's.
static func leak_floor(p: Dictionary, pmax: Dictionary) -> float:
	var n := 0
	for pn in ["l_leg", "r_leg"]:
		var k := float(p[pn]) / float(pmax[pn])
		if k > 0.0 and k < LEAK_BELOW:
			n += 1
	return maxf(cap_of(p) - LEG_TANK * n, 0.0)


func _leg_tanks(dt: float) -> void:
	var lr := leak_rate(parts, part_hp)
	if lr > 0.0 and propellant > leak_floor(parts, part_hp):
		propellant = maxf(propellant - leak_now(lr, propellant) * dt, leak_floor(parts, part_hp))
	propellant = minf(propellant, prop_cap())
	var off := legs_off(parts)
	var air := not grounded and phase == "mech"
	var want_lean := 0.0
	var want_wob := 0.0
	if off == 1 and air:
		var side := 1.0 if float(parts["l_leg"]) <= 0.0 else -1.0  # (the weight's on the leg it still has)
		want_lean = -side * LEAN
		yaw += side * LEAN_YAW * dt  # (it swings round toward the heavy side: the pilot keeps correcting)
		yaw_target += side * LEAN_YAW * dt  # (the heading hold too: no free correction, it's the mouse's)
	elif off == 2 and air:
		_wob_t += dt
		want_wob = WOB * (sin(_wob_t * 2.3) + 0.5 * sin(_wob_t * 5.1 + 1.3))
	_lean = move_toward(_lean, want_lean, dt * 0.6)
	_wob = move_toward(_wob, want_wob, dt * 0.8)
	if _leg_log:
		_leg_log_t -= dt
		if _leg_log_t <= 0.0:
			_leg_log_t = 1.0
			LogBatch.out("LEGTANK me legs %.0f / %.0f, propellant %.1f%% of tanks %.0f%%, leak %.2f%%/s, lean %.2f wob %.2f, yaw %.2f, %s" % [
				float(parts["l_leg"]), float(parts["r_leg"]), propellant, prop_cap(), lr, _lean, _wob, yaw, "air" if air else "ground"])


var _leg_log := "--leglog" in OS.get_cmdline_user_args()
var _leg_log_t := 0.0


## A leg's tank goes with it (from _hit_part): its share of what's in the tanks, and the capacity.
func _leg_tank_lost() -> void:
	var c1 := prop_cap()
	var c0 := minf(c1 + LEG_TANK, 100.0)
	var before := propellant
	propellant = minf(propellant * c1 / maxf(c0, 1.0), c1)
	DeathLog.note(self, "LEG TANK LOST: propellant %.0f%% -> %.0f%% (tanks %.0f%%)" % [before, propellant, c1])


# --- THROWN (the Developer 2026-10-30: "instead of just the leg being ripped off like tissue paper, can the TSF be thrown
# around dramatically ... if clawed by a grappler flying past, it should throw you dramatically, maybe invert you for a
# moment, slam you into the ground potentially"). A blow in the air sends the machine tumbling: thrown along `push`,
# spinning about its roll axis (`spin` rad/s: a hard one rolls it past inverted) and pitching; the controls are gone till
# it's over. It comes out of it in the air (the units level it again), or it hits the ground: hard (falling faster than
# SLAM_V, or on its side or back) it's slammed down - the legs and the hull take the fall and it lies stunned. ---
const SLAM_V := 9.0
const SLAM_ROLL := 1.1
var tumble_t := 0.0
static var _throw_log := "--grapplog" in OS.get_cmdline_user_args() or "--throwlog" in OS.get_cmdline_user_args()
var _tum_rv := 0.0
var _tum_pv := 0.0
var _tum_why := ""


func throw_tumble(push: Vector3, spin: float, dur: float, why: String) -> void:
	if downed or pinned or not alive or phase != "mech" or (invuln and not invuln_downs) or iframed():
		return
	_hd_abort()
	tumble_t = dur
	_tum_rv = spin
	_tum_pv = randf_range(-0.35, 0.35) * absf(spin)
	_tum_why = why
	vel += push
	if push.y > 0.0:
		grounded = false
	hover = false
	boosting = false
	throttle = 0.0
	thrust_local = Vector3.ZERO
	jolt.emit(1.5)
	DeathLog.note(self, "THROWN (%s): %.0f m/s, spin %.1f rad/s, %.1f s" % [why, push.length(), spin, dur])
	if _throw_log:
		LogBatch.out("THROWN me (%s): pushed %.0f m/s (up %.1f), spin %.1f rad/s for %.1f s, agl %.1f" % [why, push.length(), push.y, spin, dur, agl])


func _tumble_step(dt: float) -> void:
	tumble_t -= dt
	roll = wrapf(roll + _tum_rv * dt, -PI, PI)
	pitch = clampf(pitch + _tum_pv * dt, -1.2, 1.2)
	_tum_rv *= exp(-0.9 * dt)
	_tum_pv *= exp(-1.5 * dt)
	vel.x = move_toward(vel.x, 0.0, 3.0 * dt)
	vel.z = move_toward(vel.z, 0.0, 3.0 * dt)
	vel.y -= G * dt
	pos += vel * dt
	ground_h = Terrain.ground(pos)
	agl = pos.y - ground_h
	accel = Vector3.ZERO
	if pos.y <= ground_h:
		pos.y = ground_h
		var fall := -vel.y
		vel.y = 0.0
		grounded = true
		tumble_t = 0.0
		if fall > SLAM_V or absf(roll) > SLAM_ROLL:
			# Slammed into the ground: the legs take the landing, the hull the rest, and it lies there a moment.
			var k := clampf(maxf(fall - SLAM_V * 0.5, 0.0) / 20.0 + (0.35 if absf(roll) > SLAM_ROLL else 0.0), 0.2, 1.0)
			DeathLog.note(self, "SLAMMED INTO THE GROUND (%s): falling %.0f m/s, roll %.0f deg" % [_tum_why, fall, rad_to_deg(roll)])
			if _throw_log:
				LogBatch.out("THROWN me: SLAMMED INTO THE GROUND falling %.1f m/s, roll %.0f deg (k %.2f)" % [fall, rad_to_deg(roll), k])
			jolt.emit(1.9)
			note_hit("SLAMMED INTO THE GROUND")
			var fell := DeathCause.for_kind("fort_slap") if _tum_why == "FORT-CLASS" else "FALL"  # (thrown by a Fort-class's slap: it killed it, list item 41)
			take_damage("l_leg", 12.0 * k, fell)
			take_damage("r_leg", 12.0 * k, fell)
			take_damage("torso", 14.0 * k, fell)
			if alive and not downed:
				stun(lerpf(1.6, 3.2, k), "swipe", Vector3(vel.x, 0.0, vel.z) * 0.3)
		else:
			if _throw_log:
				LogBatch.out("THROWN me: landed on its feet, falling %.1f m/s, roll %.0f deg" % [fall, rad_to_deg(roll)])
			roll = 0.0
		return
	if _throw_log and int((tumble_t + dt) * 4.0) != int(tumble_t * 4.0):
		LogBatch.out("THROWN me: roll %.0f deg pitch %.0f deg agl %.1f vy %.1f" % [rad_to_deg(roll), rad_to_deg(pitch), agl, vel.y])
	if tumble_t <= 0.0:
		if _throw_log:
			LogBatch.out("THROWN me: out of it in the air, agl %.1f, roll %.0f deg" % [agl, rad_to_deg(roll)])
		tumble_t = 0.0
		jolt.emit(0.5)  # (out of it, still in the air: the units catch it; the flight code levels it)


## Position and attitude for drawing: blended between physics steps so the view is smooth
## at any monitor refresh rate.
func render_pos() -> Vector3:
	return prev_pos.lerp(pos, Engine.get_physics_interpolation_fraction())


func render_basis() -> Basis:
	return prev_basis.slerp(basis(), Engine.get_physics_interpolation_fraction())


var _cam_yoff := 0.0  # (cam_basis: the pirouette's turn taken out)
## render_basis() for a camera outside the machine: THE BARREL ROLL's turn taken out, so the chase views hold still while
## the hull rolls (the Developer 2026-11-27: "The qq rol in NOE looks janky in f4 mode, camera needs to stay still I think":
## the camera's place and aim were carried round with the roll).
func cam_basis() -> Basis:
	var b := render_basis()
	# (THE PIROUETTE, the Developer 2026-12-10: "the q+e moves the camera with the mech which is why it looks odd": the camera held
	# on the way it faced as the spin began, the hull turning under it; cut short, eased back onto the hull)
	var yb := b.get_euler().y
	var want := wrapf(_pivot_from - yb, -PI, PI) if pirou and pivot_t >= 0.0 else 0.0
	var dt := get_process_delta_time()
	_cam_yoff = want if want != 0.0 else _cam_yoff * exp(-10.0 * dt)
	if absf(_cam_yoff) > 0.0005:
		b = Basis(Vector3.UP, _cam_yoff) * b
	var cur := _br_turned if br_t >= 0.0 else (TAU if _br_prev_turn > PI else 0.0)
	if cur != 0.0 or _br_prev_turn != 0.0:
		b = b * Basis(Vector3.BACK, -br_dir * lerpf(_br_prev_turn, cur, Engine.get_physics_interpolation_fraction()))
	# (CHASE CAMERA ROLL: FOLLOW TSF: the views framed with the roll taken out, and turned back with the machine once framed:
	# SpeedFx.chase_extra)
	return CHASE_ROLL.level(self, b, dt) if CHASE_ROLL.on() else b


## The body's frame origin for a basis `b` turned about a point `h` above the feet, `w` of the way
## (0: about the feet). Zero when upright, so on the legs nothing moves.
static func pivot_offset(b: Basis, h: float, w: float) -> Vector3:
	if w <= 0.0:
		return Vector3.ZERO
	return (Vector3(0.0, h, 0.0) - b * Vector3(0.0, h, 0.0)) * w


static func pivot_h(stance_k: float) -> float:
	return lerpf(PIVOT_UP, PIVOT_NOE, stance_k)


## Where the body frame sits (physics step): pos + the cockpit-pivot offset. Every
## "pos + basis() * local" point on the hull goes from here.
func origin() -> Vector3:
	return pos + pivot_offset(basis(), pivot_h(stance), pivot_w)


## The same, as drawn this frame (interpolated): the model's position, the cockpit mount.
func render_origin() -> Vector3:
	return render_pos() + pivot_offset(render_basis(), pivot_h(stance), pivot_w)


## The ground the terrain-follow assist flies over: the highest terrain along the next
## second or so of flight path. The laser ceiling is measured from the same reference.
func ground_ahead() -> float:
	var hv := Vector3(vel.x, 0.0, vel.z)
	var ahead := maxf(ground_h, Terrain.ground_surface(pos))  # (over the sea: its surface)
	for t in LOOK_T:
		var q: Vector3 = pos + hv * t
		ahead = maxf(ahead, Terrain.ground_look(q, true, false) - 4.0 * t)
	# (THE SEAWALL's wall is never climbed for, the Developer 2026-12-05: "terrain assist should not accommodate the wall as
	# its too intrusive to the players controls": the walkway counts only once you're up at its level, ground_h)
	return maxf(ahead, Terrain.deck_ahead(pos, hv, 3.0, 9.0, false))


## Inside a Hive: the highest the feet may be held, under the rock over the machine now and a little ahead along its flight (as far
## as the way there is clear); INF outside one, or with no roof within ROOF_LOOK m. (NOE's look ahead took another level's floor for
## rising ground, and flew up into the rock: a player's report 2026-12-26, NDIV-7V.)
const ROOF_LOOK := 300.0
const NOE_ROOF_DEC := 25.0  # m/s/s
const NOE_CARVE_FREE := 165.0  # m/s (594 km/h): the NOE turn makes no speed past this
func _roof_cap() -> float:
	if Terrain.interior == null:
		return INF
	var cap := INF
	var from := pos + Vector3(0, 5.0, 0)
	for t in [0.0, 0.4, 0.8, 1.2]:
		var q: Vector3 = from + Vector3(vel.x, 0.0, vel.z) * t
		if t > 0.0 and (Terrain.interior.ray(from, q) as Vector3).is_finite():
			break
		var hit: Vector3 = Terrain.interior.ray(q, q + Vector3(0, ROOF_LOOK, 0))
		if hit.is_finite():
			cap = minf(cap, hit.y - LaserNet.body_top(stance) - 4.0)
	return maxf(cap, ground_h + 3.0)


## The ground an auto-catch aims to stop over: the highest terrain along the path until it would
## get down there, plus a margin.
func _catch_ground() -> float:
	var g := ground_ahead()
	var t_land := clampf(agl / maxf(-vel.y, 12.0), 0.0, 6.0)
	for i in 4:
		var t := t_land * float(i + 1) * 0.25
		g = maxf(g, Terrain.ground_look(Vector3(pos.x + vel.x * t, pos.y, pos.z + vel.z * t), true, false))
	return g + 1.5


func flat_forward() -> Vector3:
	return Vector3(-sin(yaw), 0.0, -cos(yaw))


func flat_right() -> Vector3:
	return Vector3(cos(yaw), 0.0, -sin(yaw))


## Where the pilot's head (and sensor and arm guns) points relative to the hull: it leads
## into a turn by up to 20 degrees while the hull catches up, plus any free-look.
func look_yaw() -> float:
	return free_yaw + clampf(wrapf(yaw_target - yaw, -PI, PI) * 0.5, -AIM_LEAD, AIM_LEAD) * (_view_lead if Engine.get_process_frames() - _view_f <= 1 else 1.0)


## CHASE CAMERA ROLL: FOLLOW TSF (ChaseRoll): the chase camera's roll, handed over each frame while it's live (stale after a frame:
## the cockpit, HORIZON). Turned over past 90 degrees, the mouse turns the hull to the right as the screen shows it (mouse right:
## world left, upside down), and the aim's lead into the turn (look_yaw, in the hull's frame) goes the same way; eased across
## VIEW_FLIP so the reticle never jumps. Nothing else: the hull's frame is the picture's there, so the mouse's aim up / down, the
## blade cursor and the formation's free look already go the screen's way.
const VIEW_FLIP := Vector2(deg_to_rad(80.0), deg_to_rad(100.0))  # rad: the mouse's turn flips past .y, back under .x
const CHASE_ROLL := preload("res://scripts/chase_roll.gd")
var _view_f := -10
var _view_flip := false
var _view_lead := 1.0


func set_view_roll(r: float) -> void:
	_view_f = Engine.get_process_frames()
	var a := absf(r)
	_view_flip = a > VIEW_FLIP.y or (_view_flip and a > VIEW_FLIP.x)
	_view_lead = clampf(cos(r) / cos(VIEW_FLIP.x), -1.0, 1.0)


## The mouse's turn: -1 while a FOLLOW TSF chase camera is turned over (set_view_roll), else +1.
func view_turn() -> float:
	return -1.0 if _view_flip and Engine.get_process_frames() - _view_f <= 1 else 1.0


func inverted() -> bool:
	return absf(wrapf(roll, -PI, PI)) > PI * 0.5


## Network state: [time, pos xyz, vel xyz, yaw, roll, stance, throttle, alive, noe, agl, aim pitch, grounded,
## destroyed-parts mask (+256 downed, +512 pintles deployed, +1024 crouching for a jump, +2048 HAF, +4096 hatch open,
## +8192 boarding lift down, +16384 pinned under Tank-class, +32768 locked out, +65536 a hard dash under way: HD_BIT,
## NET_PROTOCOL 77), phase (0 mech,
## 1 pod, 2 on foot), aim yaw (relative to the hull, + left), rifles reloading (1 left, 2 right),
## pintle states (pintle_bits_of: 2 bits a side, 1 jammed, 2 torn off; since NET_PROTOCOL 9), the Type-79
## (SwordCqb.code, its move's progress; NET_PROTOCOL 42), the fall (MechModel.fall_code; NET_PROTOCOL 43), the Type-92's
## block (NET_PROTOCOL 51), boarding B's timeline and its time (board_code: BoardingB.encode; NET_PROTOCOL 72), the
## second (left) sword (SwordCqb.code2, its move's progress; NET_PROTOCOL 90)].
## The hands' close combat on the end of the state (MechModel.cqb_net): while it's on, and once more as it ends.
var _cqb_was := false
func _cqb_net(mine: bool) -> PackedFloat32Array:
	var wm = Game.weapons.model if mine else null  # (an arcade respawn frees the old model a frame before Weapons gets the new one)
	var b := MechModel.cqb_net(wm as MechModel) if is_instance_valid(wm) and wm is MechModel else PackedFloat32Array()
	if b.is_empty() and _cqb_was:
		b.resize(MechModel.CQB_NET)  # (all zero: over)
		_cqb_was = false
	elif not b.is_empty():
		_cqb_was = true
	return b


func pack_state(t: float) -> PackedFloat32Array:
	var mine: bool = Game.weapons != null and Game.weapons.player == self
	var pintles: bool = mine and Game.weapons.use_pintles and not Game.weapons.pylon_reloading()  # (the gun arms stow to reload on the others' screens too, docs/MP_AUDIT.md 2)
	# (THE LATCH on the wire, nothing new on it: HD_BIT with the crouch bit off the ground never otherwise goes out with a unit
	# "speed", and a braced machine isn't going anywhere: the velocity slots carry the surface's normal: RemotePilot)
	var bn := brace_normal()
	var brace := bn != Vector3.ZERO
	var sv := bn if brace else vel
	var boarding := scooter.net_pose() if scooter != null else board_code
	# RemotePilot uses this field to pose the arms. Keep the actual view and gun aim independent.
	var arm_pitch := aim_pitch + blade_pitch
	if mine and Game.sword != null and Game.sword.player == self:
		arm_pitch = Game.sword.jump_slash_pitch(arm_pitch)
	return PackedFloat32Array([t, pos.x, pos.y, pos.z, sv.x, sv.y, sv.z, yaw, roll, stance, throttle,
		1.0 if alive else 0.0, 1.0 if noe else 0.0, agl, arm_pitch, 1.0 if grounded else 0.0,
		float(broken_mask() | (256 if downed else 0) | (512 if pintles else 0) | (1024 if hop_crouch > 0.0 else 0) | (2048 if haf else 0) | board_bits | (PINNED_BIT if pinned else 0) | (LOCKOUT_BIT if locked_out else 0) | (HD_BIT if hd_phase != HardDash.PHASE_NONE and hd_phase != HardDash.PHASE_RECOVER else 0) | (HD_BIT | 1024 if brace else 0)),
		float(["mech", "pod", "foot"].find(phase)), look_yaw() + blade_yaw, float(Game.weapons.reload_bits() if mine else 0),
		float(pintle_bits_of(parts) if pintles_fitted else 0), float(sword_code), sword_u + (SWORD_HOLD_U if sword_hold else 0.0),
		float(MechModel.fall_code(fall_kind_now(), fall_from_model()) if downed or pinned else 0), float(shield_code), boarding.x, boarding.y,
		float(sword2_code), sword2_u + (SWORD_HOLD_U if sword_hold else 0.0)]) + (Game.weapons.auto_net() if mine else PackedFloat32Array([0.0, 0.0, 0.0, 0.0, 0.0])) + _cqb_net(mine)  # (PINTLE AUTO's lays: NET_PROTOCOL 95)


# --- knocked down ---

## The machine goes over. `why` names what did it (for the radio and logs).
func knock_down(why: String, kind := "", push := Vector3.ZERO) -> void:
	if downed or not alive or phase != "mech" or (invuln and not invuln_downs) or iframed():
		return
	_hd_abort()
	downed = true
	DeathLog.note(self, "KNOCKED DOWN (%s %s)" % [why, kind])
	down_why = why
	fall_cause = kind if kind != "" else MechModel.fall_kind_for(why)
	fall_push = Vector3(push.x, 0.0, push.z)
	stun_t = 0.0
	rise_from_stun = false
	stun_rise = false
	if pinned:
		pinned = false
		pinned_changed.emit(false)
	rise_t = 0.0
	_down_landed = false
	haf = false
	if noe:
		noe = false
		stance_changed.emit(false)
	hover = false
	boosting = false
	throttle = 0.0
	thrust_local = Vector3.ZERO
	vel += flat_right() * (8.0 if randf() < 0.5 else -8.0) + Vector3(0, 2.0, 0)
	jolt.emit(1.6)
	knocked_down.emit(why)


func _down_step(dt: float) -> void:
	stance = move_toward(stance, 0.0, dt * 3.0)
	# Topple onto the side and a little onto the back, then lie there.
	var want_roll := 1.32 if roll >= 0.0 else -1.32
	roll = move_toward(roll, want_roll, dt * 2.2)
	pitch = move_toward(pitch, -0.22, dt * 0.8)
	_lie_physics(dt)
	if not _down_landed and grounded and absf(roll) > 1.2:
		_down_landed = true
		jolt.emit(1.8)  # the hull hits the dirt
		# ... on one shoulder (rolled onto its left with roll > 0): the pintle there takes the fall.
		var side := "l_pintle" if roll > 0.0 else "r_pintle"
		if pintles_fitted and float(parts[side]) > 0.0:
			_hit_part(side, PINTLE_ROLL + randf() * PINTLE_ROLL_RND, "FALL")
	accel = Vector3.ZERO
	heat = maxf(heat - mv_cool * dt, 0.0)


# --- pinned under Tank-class ---

## Dragged down under the clingers (see pinned).
func pin(kind := "pounce", push := Vector3.ZERO) -> void:
	if pinned or downed or not alive or phase != "mech" or pin_grace > 0.0:
		return
	_hd_abort()
	pinned = true
	DeathLog.note(self, "PINNED (%s)" % kind)
	fall_cause = kind
	fall_push = Vector3(push.x, 0.0, push.z)
	rise_t = 0.0
	_struggle_cd = 0.6
	haf = false
	if noe:
		noe = false
		stance_changed.emit(false)
	hover = false
	catching = false
	boosting = false
	throttle = 0.0
	thrust_local = Vector3.ZERO
	vel = Vector3(vel.x * 0.3, minf(vel.y, 0.0), vel.z * 0.3)
	jolt.emit(1.3)
	pinned_changed.emit(true)


## The clingers are down to a few: it heaves itself back up (knocked flat: not before its stun_t).
func unpin() -> void:
	if not pinned or stun_t > 0.0:
		return
	stun_rise = rise_from_stun
	rise_from_stun = false
	pinned = false
	rise_t = PIN_RISE
	pin_grace = PIN_GRACE + PIN_RISE
	jolt.emit(0.6)
	pinned_changed.emit(false)


## Dragged over (downed), then everything on it and round it killed: it heaves itself back up, as from a pin
## (LastResort._clear_up decides when).
func up_again() -> void:
	if not downed or not alive or phase != "mech":
		return
	DeathLog.note(self, "UP AGAIN")
	downed = false
	down_why = ""
	stun_t = 0.0
	stun_rise = false
	rise_from_stun = false
	rise_t = PIN_RISE
	pin_grace = PIN_GRACE + PIN_RISE
	jolt.emit(0.6)


var rise_from_stun := false  # (pinned by a stun: its rise is a stun_rise)


## Knocked flat (see stun_t): dur s before it can get up. Already flat: kept down at least that.
func stun(dur: float, kind := "ram", push := Vector3.ZERO) -> void:
	if downed or not alive or phase != "mech" or (invuln and not invuln_downs) or iframed():
		return
	if pinned:
		stun_t = maxf(stun_t, dur)
		rise_from_stun = true
		return
	stun_t = dur
	rise_from_stun = true
	pin_grace = 0.0
	rise_t = 0.0
	pin(kind, push)
	if not pinned:
		stun_t = 0.0
		rise_from_stun = false


## A blow landed while it's flat from a stun (or getting up from one): it stays down.
func stun_hit() -> void:
	if not alive or phase != "mech" or downed:
		return
	if pinned and stun_t > 0.0:
		stun_t = maxf(stun_t, DestroyerImpact.STUN_HELD)
	elif stun_rise and rise_t > 0.0:
		stun(DestroyerImpact.STUN_HELD)


func _pin_step(dt: float) -> void:
	stance = move_toward(stance, 0.0, dt * 3.0)
	if pinned and stun_t > 0.0:
		stun_t = maxf(stun_t - dt, 0.0)
		if stun_t <= 0.0 and legless():
			knock_down("LEGS")  # (nothing to stand up on)
			return
		if stun_t <= 0.0 and latched <= PIN_FREE:
			unpin()  # (clear: up it gets)
	if pinned:
		# Borne over onto its side and back under the weight of them.
		roll = move_toward(roll, 1.05 if roll >= 0.0 else -1.05, dt * 1.8)
		pitch = move_toward(pitch, -0.3, dt * 0.9)
		_struggle_cd -= dt
		var j := _held("jump", "jump")
		if j and not _struggle_held and _struggle_cd <= 0.0:
			# Struggling: a heave against them now and then throws one off.
			_struggle_cd = 1.0
			jolt.emit(0.5)
			roll += randf_range(-0.15, 0.15)
			if randf() < STRUGGLE_P:
				shook.emit(1)
		_struggle_held = j
	else:
		rise_t = maxf(rise_t - dt, 0.0)
		roll = move_toward(roll, 0.0, dt * 1.1)
		pitch = move_toward(pitch, 0.0, dt * 0.5)
		if rise_t <= 0.0:
			roll = 0.0
			pitch = 0.0
			stun_rise = false
	_lie_physics(dt)
	accel = Vector3.ZERO
	heat = maxf(heat - mv_cool * dt, 0.0)


## Down, pinned, getting up or a wreck: no legs or thrust under it, only the ground. Off the
## ground it falls (a little air drag); on it, a hull ploughing into the dirt: hard friction
## plus a drag that grows with speed, so even a knock-down at full run stops in well under a
## second and ~13 m from a full run (it used to skid ~60 m on 45 m/s^2 alone). Kept on the terrain: it follows
## the ground down a slope instead of sailing off it, and never sinks into it.
const LIE_FRICTION := 70.0  # m/s^2: a hull dragged through the dirt
const LIE_PLOUGH := 2.5  # 1/s: the furrow (bites harder the faster it's going)
const LIE_SNAP := 1.5  # m: ground falling away less than this under a hull on it: it stays on it


func _lie_physics(dt: float) -> void:
	if grounded:
		var h := Vector2(vel.x, vel.z)
		var sp := h.length()
		if sp > 0.0:
			var ns := maxf(sp - (LIE_FRICTION + LIE_PLOUGH * sp) * dt, 0.0)
			vel.x *= ns / sp
			vel.z *= ns / sp
	else:
		vel.x = move_toward(vel.x, 0.0, 8.0 * dt)
		vel.z = move_toward(vel.z, 0.0, 8.0 * dt)
	vel.y -= G * dt
	pos += vel * dt
	ground_h = Terrain.ground(pos)
	if pos.y <= ground_h or (grounded and vel.y <= 0.0 and pos.y - ground_h < LIE_SNAP):
		pos.y = ground_h
		vel.y = 0.0
		grounded = true
	elif pos.y - ground_h > LIE_SNAP:
		grounded = false  # (off a drop, or thrown: in the air until it comes down again)
	agl = pos.y - ground_h


# --- out of the machine: the ejected cockpit pod, then on foot ---

## Fire the cockpit block out of the back of the machine (EJECTION v2, the Developer 2026-10-22): `pl` is the
## flight EjectPod.plan() fixed at the J (rammed back along its rails, the motor's second, the low arc, RANGE m back).
var eject_plan := {}
var eject_t := 0.0  # s since the J


func eject(pl: Dictionary) -> void:
	var org := origin()  # (the frame as drawn: rolled about the cockpit)
	mech_pos = org
	mech_basis = basis()
	phase = "pod"
	downed = false
	pinned = false
	rise_t = 0.0
	pitch = 0.0
	haf = false
	noe = false
	hover = false
	boosting = false
	throttle = 0.0
	latched = 0
	grounded = false
	thrust_local = Vector3.ZERO
	eject_plan = pl
	eject_t = 0.0
	carried_by = null
	pod_saved = false
	pos = pl["start"]
	prev_pos = pos
	vel = Vector3.ZERO
	roll = 0.0
	aim_pitch = 0.0
	yaw_target = yaw


func _pod_step(dt: float) -> void:
	accel = Vector3.ZERO
	ground_h = Terrain.ground(pos)
	if carried_by != null:
		if not Net.is_host() and is_instance_valid(carried_by):
			pos = PodCarry.pod_at(carried_by, carried_hand)  # (a guest: from the carrier it can see; the net state tells the rest)
			vel = carried_by.vel
		agl = pos.y - ground_h
		return  # (THE POD CARRY: in a wingman's hand; on the host PodCarry moves it)
	if not grounded:
		eject_t += dt
		if eject_plan.is_empty():  # (no plan: a plain ballistic fall)
			vel.y -= G * dt
			pos += vel * dt
		else:
			var st := EjectPod.state(eject_plan, eject_t)
			pos = st[0]
			vel = st[1]
			accel = (eject_plan["rails"] as Basis).orthonormalized().inverse() * (st[2] as Vector3)  # (the seat's shove in the block's frame, felt: Cockpit throws the head about by it)
		ground_h = Terrain.ground(pos)
		if (eject_plan.is_empty() and pos.y <= ground_h + 1.0) or (not eject_plan.is_empty() and EjectPod.down(pos, eject_t)):
			pos.y = ground_h + EjectPod.REST_H
			grounded = true
			last_impact = absf(vel.y)
			vel = Vector3.ZERO
			jolt.emit(1.4)
			pod_landed.emit()
	agl = pos.y - ground_h
	yaw = lerp_angle(yaw, yaw_target, minf(dt * 6.0, 1.0))


## The pilot gets out of a standing machine (G, Embark): on foot at `at` facing `face_yaw`; the
## TSF stays exactly as it stands.
func dismount(at: Vector3, face_yaw: float) -> void:
	mech_pos = pos
	mech_basis = basis()
	mech_yaw = yaw
	phase = "foot"
	dismounted = true
	noe = false
	hover = false
	haf = false
	boosting = false
	throttle = 0.0
	thrust_local = Vector3.ZERO
	pos = Vector3(at.x, Terrain.ground(Vector3(at.x, pos.y + 2.0, at.z)), at.z)
	prev_pos = pos
	vel = Vector3.ZERO
	grounded = true
	agl = 0.0
	stamina = 1.0
	yaw = face_yaw
	yaw_target = face_yaw
	free_yaw = 0.0
	aim_pitch = 0.0


## Back in the machine left by dismount() (Embark): standing where it was, systems up.
func remount() -> void:
	phase = "mech"
	dismounted = false
	pos = mech_pos
	prev_pos = pos
	yaw = mech_yaw
	yaw_target = yaw
	pitch = 0.0
	roll = 0.0
	prev_basis = basis()
	vel = Vector3.ZERO
	grounded = true
	agl = 0.0
	ground_h = Terrain.ground(pos)
	aim_pitch = 0.0
	free_yaw = 0.0
	stance = 0.0


## The pilot climbs out of the pod and stands up beside it.
func climb_out() -> void:
	phase = "foot"
	pos += flat_right() * 2.5
	pos.y = Terrain.ground(pos + Vector3(0, 2.0, 0))
	prev_pos = pos
	vel = Vector3.ZERO
	grounded = true
	agl = 0.0
	stamina = 1.0
	stance = 0.0


## THE RIDE HOME (GroundRide): the vehicle this pilot is riding on the outside of (-1: none). Still phase "foot" to everything else.
const RIDE_EYE := 0.95  # m over the deck, sat down
const RIDE_CLIMB := 1.0  # s from the ground up onto the deck
var ride_unit := -1
const EvacScooter = preload("res://scripts/evac_scooter.gd")
var scooter: EvacScooter
var pod_ride := 0  # selected in a landed pod, retained for this pilot
var weev_recovery := 0.0  # seconds left to regain footing after landing
var _ride_in := 1.0
var _ride_from := Vector3.ZERO
var _ride_yaw := 0.0


func ride_start(uid: int) -> void:
	var u = GroundRide.unit(uid)
	if u == null:
		return
	ride_unit = uid
	_ride_in = 0.0
	_ride_from = pos
	_ride_yaw = u.yaw
	yaw_target = yaw + wrapf(float(u.yaw) - yaw, -PI, PI)  # (sat facing the way it's going, over the turret)
	aim_pitch = 0.0


func ride_off(at: Vector3, thrown: bool) -> void:
	ride_unit = -1
	pos = Vector3(at.x, Terrain.ground(Vector3(at.x, pos.y + 2.0, at.z)), at.z)
	prev_pos = pos
	vel = Vector3.ZERO
	grounded = true
	agl = 0.0
	_foot_vy = 0.0
	if thrown:
		stamina = minf(stamina, 0.3)


## THE CITY'S TRAFFIC (CityTraffic): the car this pilot is driving (null: none). Still phase "foot" to everything else.
var car = null  # CityTraffic.Car


func car_in(c) -> void:
	car = c
	vel = Vector3.ZERO
	yaw = c.yaw
	yaw_target = yaw
	aim_pitch = 0.0


func car_out(at: Vector3) -> void:
	car = null
	pos = Vector3(at.x, Terrain.ground(Vector3(at.x, pos.y + 2.0, at.z)), at.z)
	prev_pos = pos
	vel = Vector3.ZERO
	grounded = true
	agl = 0.0
	_foot_vy = 0.0


func _car_step(dt: float) -> void:
	var t: CityTraffic = CityTraffic.owner_of(car)
	if t == null:
		car = null
		return
	accel = Vector3.ZERO
	t.drive(car, dt, _axis("back", "fwd", "w"), _axis("left", "right", "d"), _held("jump", "jump"))
	pos = car.pos
	vel = car.vel
	yaw = car.yaw
	yaw_target = yaw
	boosting = false
	grounded = true
	ground_h = pos.y
	agl = 0.0
	stamina = clampf(stamina + 0.07 * dt, 0.0, 1.0)
	prev_pos = pos
	prev_basis = basis()


func _ride_step(dt: float) -> void:
	var u = GroundRide.unit(ride_unit)
	if u == null or not u.alive:
		GroundRide.dismount(self, true)
		return
	accel = Vector3.ZERO
	# (the view is carried round as the hull turns; the mouse still looks about from there)
	var turned := wrapf(float(u.yaw) - _ride_yaw, -PI, PI)
	_ride_yaw = u.yaw
	yaw += turned
	yaw_target += turned
	yaw = lerp_angle(yaw, yaw_target, minf(dt * 14.0, 1.0))
	yaw_target = yaw + wrapf(yaw_target - yaw, -PI, PI)
	var seat := GroundRide.seat_world(u)
	_ride_in = minf(_ride_in + dt / RIDE_CLIMB, 1.0)
	pos = _ride_from.lerp(seat, smoothstep(0.0, 1.0, _ride_in)) if _ride_in < 1.0 else seat
	vel = u.vel
	boosting = false
	grounded = true
	ground_h = Terrain.ground(pos)
	agl = pos.y - ground_h
	stamina = clampf(stamina + 0.07 * dt, 0.0, 1.0)


const FOOT_STEP_DOWN := 1.2  # m: a drop the feet step down; more and the pilot falls
const FOOT_FALL_KILL := 17.0  # m/s landing (~15 m fallen)
var _foot_vy := 0.0


func thrown_from_weev(impulse: Vector3) -> void:
	weev_recovery = 0.45
	grounded = false
	_foot_vy = impulse.y
	vel = impulse.slide(Vector3.UP)


## Sat in a TSF's hand (THE POD CARRY): PodCarry moves you on the host, a guest from the carrier it can see. You can look about.
func _foot_carried(dt: float) -> void:
	accel = Vector3.ZERO
	yaw = lerp_angle(yaw, yaw_target, minf(dt * 14.0, 1.0))
	yaw_target = yaw + wrapf(yaw_target - yaw, -PI, PI)
	boosting = false
	stamina = clampf(stamina + 0.07 * dt, 0.0, 1.0)
	if not Net.is_host() and is_instance_valid(carried_by):
		pos = PodCarry.pod_at(carried_by, carried_hand, true)
		vel = carried_by.vel
	ground_h = Terrain.ground(pos)
	agl = pos.y - ground_h
	grounded = true
	_foot_vy = 0.0


func _foot_step(dt: float) -> void:
	accel = Vector3.ZERO
	if feed_held:
		vel = Vector3.ZERO
		return
	if auto.has("turn"):
		yaw_target = yaw + float(auto["turn"])
	yaw = lerp_angle(yaw, yaw_target, minf(dt * 14.0, 1.0))
	yaw_target = yaw + wrapf(yaw_target - yaw, -PI, PI)
	var fwd_in := _axis("back", "fwd", "w")
	var side_in := _axis("left", "right", "d")
	# Shift runs, but a person tires fast in a fortified suit: spent, and you're walking again.
	var want_run := _held("boost", "boost") != walk_slow  # (on foot: ~ flips it, so you run without holding Shift)
	if stamina <= 0.02:
		_winded = true
	elif stamina > 0.35:
		_winded = false
	var running := want_run and not _winded and fwd_in > 0.1
	stamina = clampf(stamina + (-0.14 if running else 0.07) * dt, 0.0, 1.0)
	var dir := (flat_forward() * fwd_in + flat_right() * side_in).limit_length(1.0)
	var walk := dir * (FOOT_RUN if running else FOOT_WALK)
	if weev_recovery > 0.0:
		# Carry the impact through the fall. The boots regain traction on landing.
		if grounded:
			weev_recovery = maxf(0.0, weev_recovery - dt)
		vel = vel.move_toward(walk, (38.0 if grounded else 3.0) * dt)
	else:
		vel = walk
	boosting = running
	var np := pos + vel * dt
	if Game.props:
		var push: Vector3 = Game.props.collide(Vector3(np.x, Terrain.ground(Vector3(np.x, pos.y + 1.0, np.z)), np.z), 0.6, FOOT_EYE)
		np += Vector3(push.x, 0, push.z)
	if Terrain.in_bounds(np.x, np.z):
		pos = np
	ground_h = Terrain.ground(pos)
	# (off an edge, the walkway's or a roof's, a person falls: never set straight down on the ground below, the
	# Developer 2026-11-05: "you dont fall off it but appear on the ground"; a long fall kills, suit or not)
	if pos.y - ground_h > FOOT_STEP_DOWN or _foot_vy > 0.0 or (weev_recovery > 0.0 and not grounded):
		_foot_vy -= G * dt
		pos.y += _foot_vy * dt
		grounded = false
		if pos.y <= ground_h:
			pos.y = ground_h
			if -_foot_vy > FOOT_FALL_KILL and alive:
				kill("FELL")
			_foot_vy = 0.0
			grounded = true
	else:
		pos.y = ground_h
		_foot_vy = 0.0
		grounded = true
	agl = pos.y - ground_h
	# A footfall every PI of stride (Cockpit's footsteps, LastResort's head bob): a person's steps,
	# ~2.1 a second walking, ~2.7 running.
	if grounded or weev_recovery <= 0.0:
		stride += vel.length() * dt * PI / (FOOT_STEP_RUN if running else FOOT_STEP_WALK)


func speed_kmh() -> float:
	return vel.length() * 3.6


## ~ (tilde): walk instead of run, on the legs (the TSF) and on foot (the pilot). A toggle.
var walk_slow := false


## Zoomed in (Z): the mouse slows with the magnification (1 / sqrt: x5 ~0.45, x10 ~0.32,
## x20 ~0.22) so fine aim through the optics is possible. A story cue holding the optics doesn't.
func _zoom_sens() -> float:
	var z = Game.zoom
	if z == null or not z.pilot_zoomed():
		return 1.0
	var mag := float(z.magnification())
	if mag > 20.0:  # (the scope's x30: the picture moves under the mouse no faster than at x20)
		return sqrt(20.0) / mag
	return 1.0 / sqrt(mag) if mag > 1.0 else 1.0


## Radians a pixel of `event`'s: the mouse's by MOUSE SENSITIVITY; a stick's (PadInput, VrRig) is worked out against MOUSE_SENS itself.
static func mouse_sens(event: InputEvent) -> float:
	return MOUSE_SENS * (1.0 if event.device == PadInput.DEVICE else Game.mouse_sens)


func _unhandled_input(event: InputEvent) -> void:
	if not alive or not input_enabled:
		return
	var sens := mouse_sens(event)
	if event.is_action_pressed("walk_toggle"):
		walk_slow = not walk_slow
	# (screen_relative: the mouse's own counts, the same aim whatever size the HUD is drawn at: scripts/ui_scale.gd)
	if (downed or pinned or rise_t > 0.0) and phase == "mech" and event is InputEventMouseMotion and PadInput.looks(event):
		# Lying on its side: the hull can't turn, but the pilot can still look about.
		free_yaw = clampf(free_yaw - event.screen_relative.x * sens, deg_to_rad(-120.0), deg_to_rad(120.0))
		aim_pitch = clampf(aim_pitch - event.screen_relative.y * sens, deg_to_rad(-40.0), deg_to_rad(30.0))
		return
	if phase != "mech":
		# Out of the machine: just a head that looks around.
		if scooter != null:
			scooter.press(event)
		elif phase == "pod" and Game.last_resort and Game.last_resort.can_deploy_scooter():
			var step := int(event.is_action_pressed("right")) - int(event.is_action_pressed("left"))
			pod_ride = posmod(pod_ride + step, EvacScooter.Rides.IDS.size())
		if event is InputEventMouseMotion and PadInput.looks(event):
			yaw_target -= event.screen_relative.x * sens * 1.4
			aim_pitch = clampf(aim_pitch - event.screen_relative.y * sens * 1.4, deg_to_rad(-75.0), deg_to_rad(75.0))
		return
	if event is InputEventMouseMotion and PadInput.looks(event):
		var now_ms := Time.get_ticks_msec()
		_mtrail.append([now_ms, (event as InputEventMouseMotion).screen_relative])
		while not _mtrail.is_empty() and now_ms - int(_mtrail[0][0]) > MTRAIL_MS:
			_mtrail.pop_front()
		if Input.is_action_pressed("freelook"):
			return  # V held: only the pilot's head moves (cockpit.gd); heading and aim stay put
		elif haul or not formation.is_empty():
			# Formation lock (or THE SUPPORT CARRY) flies the hull: the mouse swings the head and the guns about instead.
			free_yaw = clampf(free_yaw - event.screen_relative.x * sens, -FORM_FREE_YAW, FORM_FREE_YAW)
		elif blade_cursor:
			# The blade cursor: it moves across the still view; what runs past BLADE_YAW turns the hull.
			var nf: float = blade_yaw - event.screen_relative.x * sens * _zoom_sens()
			var over := 0.0
			if absf(nf) > BLADE_YAW:
				over = nf - signf(nf) * BLADE_YAW
				nf = signf(nf) * BLADE_YAW
			blade_yaw = nf
			if over != 0.0:
				var lead2 := wrapf(yaw_target + over * view_turn() - yaw, -PI, PI)
				yaw_target = yaw + clampf(lead2, -MAX_TURN_LEAD, MAX_TURN_LEAD)
			var bp: float = blade_pitch - event.screen_relative.y * sens * _zoom_sens()
			blade_pitch = clampf(bp, BLADE_PITCH.x - aim_pitch, BLADE_PITCH.y - aim_pitch)
			return
		else:
			var lead := wrapf(yaw_target - event.screen_relative.x * sens * _zoom_sens() * view_turn() - yaw, -PI, PI)  # (view_turn: a FOLLOW TSF chase view turned over)
			yaw_target = yaw + clampf(lead, -MAX_TURN_LEAD, MAX_TURN_LEAD)
		aim_pitch = clampf(aim_pitch - event.screen_relative.y * sens * _zoom_sens(), AIM_PITCH_LO, AIM_PITCH_HI)
	elif ZoomView.wheel(event) != 0:
		pass  # (zoomed in: the wheel zooms, Main's)
	elif haul:
		pass  # (THE SUPPORT CARRY: the stance, HAF and the assist aren't yours till they let go)
	elif noe and (event.is_action_pressed("cruise_up") or event.is_action_pressed("cruise_down")):  # (the wheel by default: KeyBinds)
		cruise = clampf(cruise + (0.1 if event.is_action_pressed("cruise_up") else -0.1), 0.0, 1.0)
	elif event.is_action_pressed("stance"):
		if hd_phase != HardDash.PHASE_NONE and alive:
			# (Ctrl has the last word: a hard dash under way ends here and the stance changes; it used to wait the dash out,
			# the Developer 2026-11-20: "allow CTRL to have absolute authority to break from NOE mode (or to NOE mode), it
			# shouldnt be gated due to being mid dash")
			_hd_end()
		if noe:
			leave_noe_to_assist()
		else:
			set_noe(true)
			if noe and not Game.auto_assist:
				assist = false  # (AUTO TERRAIN FOLLOW off: X turns it on)
	elif event.is_action_pressed("haf"):
		toggle_haf()
	elif event.is_action_pressed("assist"):
		if haf:
			pass  # HAF: the altitude hold is always on
		elif noe:
			assist = not assist  # NOE: terrain-follow assist
		elif hover:
			set_assist(not hover_assist)  # jump mode: the terrain assist on / off
		elif hd_k == HardDash.K_JUMP and hd_phase != HardDash.PHASE_NONE and not grounded:
			# THE BIG JUMP in the air: X breaks it off as Space does, the assist on (it lit jump mode under the jump, which flew on
			# and slid along the ground at 20 m/s, never touching down); too low in the dive, swallowed (_hd_jump_room)
			if _hd_jump_breakable() and _hd_jump_room():
				_hd_jump_break("X")
				_hd_end()
				set_assist(true)
		else:
			set_hover(true)  # WALK (or a leg jump): up into jump mode with the terrain assist


## Into JUMP MODE (on) or off the units (off: they idle and it falls to its legs; autopilots and
## running dry). with_assist: the terrain assist (X from WALK): on the ground it lifts off into a
## low hover; in the air the units cut to idle and it free-falls at 1 g to a computed burn point,
## then a hard automatic retro-burn stops it in a low hover (the DROP & CATCH). Without it
## (Space-Space) it holds the height where it brakes. Already in jump mode: sets the assist.
func set_hover(on: bool, with_assist := true) -> void:
	if on and hover:
		set_assist(with_assist)
		return
	if on == hover or (on and (propellant <= 0.0 or jump_lost)):
		return
	hover = on
	landing = false
	_c_hold = 0.0
	if hover:
		_wind = -1.0
		hop_crouch = 0.0
		_step_cd = minf(_step_cd, 0.4)  # (a hop's wait-for-the-landing doesn't hold up jinks)
		hover_assist = with_assist
		hover_alt = HOVER_HEIGHT if with_assist else maxf(pos.y + _stop_dist(), ground_h + HOVER_HEIGHT)
		jets_lit = true
		units_cut = false
		_leg_air = false
		_ign_t = -1.0
		_brake_t = 0.0
		if grounded:
			grounded = false
			vel.y = maxf(vel.y, 6.0)
			_ajet = maxf(_ajet, G)
			kick(0, 0.6)
		jolt.emit(0.35)
	else:
		catching = false
		catch_burn = false
		jolt.emit(0.25)


## Jump mode's terrain assist on / off (X in jump mode). On: down to the low hover over the
## ground (the drop & catch from high up). Off: it holds the world height where it brakes.
func set_assist(on: bool) -> void:
	if not hover or on == hover_assist:
		return
	hover_assist = on
	landing = false
	_c_hold = 0.0
	catching = false
	catch_burn = false
	hover_alt = HOVER_HEIGHT if on else pos.y + _stop_dist()
	jolt.emit(0.25)
	assist_event.emit("on" if on else "off")


## Metres the jump units need to stop the vertical speed (a world-height hold's target).
func _stop_dist() -> float:
	var avail := thrust_factor() if propellant > 0.0 else 0.3
	var dec := (JET_V * avail + G) * 0.75 if vel.y > 0.0 else maxf(JET_V * avail - G, 2.0) * 0.75
	return vel.y * absf(vel.y) / (2.0 * dec)


## Flying on the jump units (hovering, or airborne with them lit): W/S forward and back, A/D
## strafe, hard jet acceleration toward a high top speed (Shift: higher), a snappy retro-brake
## when you let go. A dash carries you untouched until it's spent. Returns propellant per second.
func _jet_move(dt: float, fwd_in: float, side_in: float, ff: Vector3, fr: Vector3, avail: float) -> float:
	if _dash_t > 0.0:
		_dash_t -= dt
		return 0.0
	var h := Vector3(vel.x, 0.0, vel.z)
	var dir := (ff * fwd_in + fr * side_in).limit_length(1.0)
	var push := dir.length()
	var top := (mv_hover_top if boosting else mv_hover_speed) * maxf(avail, 0.3)
	var rate := ((mv_hover_boost if boosting else mv_hover_accel) if push > 0.1 else mv_hover_brake) * maxf(avail, 0.3)
	if tsa_low:
		top = (mv_tsa_top if boosting else mv_tsa_speed) * maxf(avail, 0.3)
		# (pushing against the drift brakes at least as hard as letting go)
		rate = (mv_tsa_brake if push <= 0.1 or dir.dot(h) < 0.0 else (mv_tsa_boost if boosting else mv_tsa_accel)) * maxf(avail, 0.3)
	elif Game.jump_style_ff:
		top = (mv_ff_boost_top if boosting else mv_hover_speed) * maxf(avail, 0.3)
		rate = (mv_ff_boost if boosting else mv_ff_accel) * maxf(avail, 0.3)
		var hs := h.length()
		if push <= 0.1:
			rate = FF_COAST_A + FF_COAST_K * h.length()  # (coasting: drag, not the units: no avail)
		elif dir.dot(h) < 0.0:
			rate = maxf(rate, mv_hover_brake * maxf(avail, 0.3))  # (pushing against the drift: the hard retro-burn)
		elif hs > top:
			rate = minf(rate, FF_COAST_A + FF_COAST_K * hs)  # (over the top, a hard burn's: pushing on with it, the drag bleeds it, no brake)
	vel += (dir * top - h).limit_length(rate * dt)
	return PUSH_BURN * push


## Jump mode's vertical jets: hold hover_alt with hard thrust, braking on a time-optimal profile
## (25% margin on the deceleration available). With the terrain assist that's a height over the
## ground ahead, C dives to the 4 m floor, and far above it (the catch) the units only brake:
## free fall until the profile says burn. Without it, a world height, and C comes all the way
## down onto the legs (aiming a little under the ground: it touches at a few m/s). Space climbs
## flat out; letting go holds wherever the brake stops you. Returns the vertical jet
## acceleration wanted (m/s^2).
func _hover_vertical(jump: bool, descend: bool, avail: float) -> float:
	var ff_on := Game.jump_style_ff  # (JUMP MODE STYLE FOREFRONT: Space / C as hard as the rest of its flight, FF_JET_V ...)
	var jv := FF_JET_V if ff_on else JET_V
	var cmax := mv_ff_climb if ff_on else mv_climb
	var dpush := FF_DIVE_PUSH if ff_on else DIVE_PUSH
	var dmax := FF_DIVE_MAX if ff_on else DIVE_MAX
	if boosting:  # (Shift on Space / C: V_BOOST)
		jv *= FF_V_BOOST if ff_on else V_BOOST
		dpush *= FF_V_BOOST if ff_on else V_BOOST
		cmax = mv_ff_boost_climb if ff_on else mv_boost_climb
		dmax = FF_BOOST_DIVE_MAX if ff_on else BOOST_DIVE_MAX
	var up_dec := maxf(jv * avail - G, 2.0) * 0.75  # stopping a fall
	var dn_dec := (jv * avail + G) * 0.75  # stopping a climb
	var gnd := 0.0  # no assist: world heights
	var lo_alt := ground_h - LAND_SINK
	if hover_assist:
		gnd = _catch_ground() if agl > 15.0 and vel.y < -2.0 else ground_ahead()  # (the catch only while it's coming down: level or climbing at speed, its far look along the path found a ridge 700 m back and chased it up, the Developer 2026-11-17 "alt + s gives me height ... until im above a mountain")
		lo_alt = HOVER_HEIGHT
	var hi_alt := 1500.0 + (0.0 if hover_assist else ground_h)
	var h := pos.y - gnd
	var stop := vel.y * absf(vel.y) / (2.0 * (dn_dec if vel.y > 0.0 else up_dec))
	var want_vy: float
	if jump:
		hover_alt = clampf(h + stop, lo_alt, hi_alt)
		want_vy = cmax
	else:
		var target := hover_alt
		if descend:
			hover_alt = clampf(h + stop, lo_alt, hi_alt)
			target = lo_alt  # C: down to the floor (or the ground) as fast as it can still stop
		# The distance left to brake in, less what the thrust's slew lag eats.
		var e := target - h
		if e >= 0.0:
			var d := maxf(e - maxf(vel.y, 0.0) * 0.18, 0.0)
			want_vy = minf(minf(sqrt(2.0 * dn_dec * d), 5.0 * d), cmax)
		else:
			var d := maxf(-e - maxf(-vel.y, 0.0) * 0.18, 0.0)
			want_vy = -minf(minf(sqrt(2.0 * up_dec * d), 5.0 * d), dmax if descend else 90.0)
	catching = hover_assist and not jump and not descend and h - hover_alt > 6.0
	var lo := -jv * avail
	if descend:
		lo = -dpush * avail
	elif catching and vel.y <= 0.5:
		lo = 0.0  # falling to the burn point: the units only ever brake
	var want := clampf(G + (want_vy - vel.y) * 9.0, lo, jv * avail)
	var burning := catching and want > G * 1.5
	if burning and not catch_burn:
		kick(1, 1.0)  # the retro-burn lights
		jolt.emit(0.6)
	catch_burn = burning
	return want


## A hard change of thrust: a surge of roar and flame, and a recorded one-shot in the cockpit.
func kick(kind: int, strength: float) -> void:
	burst = maxf(burst, strength)
	kick_kind = kind
	kick_n += 1


## A leg jump or hop winds up: the legs crouch for `t` seconds while the servos spin up (the
## whine and the hydraulic push), then _launch. dir: the hop's sideways direction, or zero.
func _start_wind(t: float, dir: Vector3) -> void:
	_wind = t
	_wind_dir = dir
	_wind_press = false
	hop_crouch = 1.0
	if Game.sfx:  # the servos load up and shove: a deep hydraulic push, strain, clank
		if dir != Vector3.ZERO:
			Game.sfx.play("hop_kick", -1.0, 0.05)
		else:
			Game.sfx.play("jump_push", 0.0, 0.05)


## Off the ground on the legs: a hop sideways (Q/E) or a jump straight up (Space).
func _launch() -> void:
	_wind = -1.0
	hop_crouch = 0.0
	if not grounded or hover or legless():
		return
	var lf := CRIPPLE_HOP if crippled_legs(parts) > 0 else leg_factor()
	if _wind_dir != Vector3.ZERO:
		var along := vel.dot(_wind_dir)
		vel += _wind_dir * (mv_hop * lf - minf(along, 0.0))  # the push wins over a strafe the other way
		vel.y = HOP_UP * lf
		_step_cd = 99.0  # until the landing (then HOP_CD)
		hop_count += 1
		_hopping = true
		jolt.emit(0.45)
	else:
		vel.y = mv_leg_jump * lf
		jolt.emit(0.4)
	grounded = false
	_leg_air = true
	jets_lit = false
	_shed(SHED_HOP)


# --- THE HARD DASH (HardDash: the move, its numbers and why) ---

## Alt + a way on the legs, in jump mode or in NOE: the way to dash (HardDash.K_*), or -1. Either key may go down
## first: a way pressed with Alt held fires at once (the fresh key decides: running on W, Alt + D dashes right);
## Alt pressed with a way already held waits HD_CHORD s for a fresh way key (W is held to run and to fly NOE: Alt
## then D mustn't fire forward on the Alt), then goes the held way. Read every step (the keys' edges); never in
## HAF or the formation lock. Alt + Space / Alt + C (up_in: +1 Space, -1 C) the same, UP / DOWN (the vertical
## dash): a fresh W / A / S / D beats a fresh Space / C in the same step; after the window a held Space / C beats a
## held way (W is held to fly NOE and to run: Space then Alt is the climb's dash, not a forward one).
const HD_CHORD := 0.09
## On the legs Alt with a way held waits longer for Space (the Developer 2026-11-11: held direction, then Alt + Space, leans THE BIG
## JUMP, not a flat dash): Space inside this after the Alt wins over the held way. Alt then a fresh way key fires at once as ever.
const HD_CHORD_LEGS := 0.2
var _hd_pend := -1.0  # s since Alt went down with a way held, waiting on a fresh key; -1: none
func _hd_input(dodge: bool, alt_press: bool, fwd_in: float, side_in: float, up_in := 0) -> int:
	var cur := Vector2i(int(signf(fwd_in)) if absf(fwd_in) > 0.5 else 0, int(signf(side_in)) if absf(side_in) > 0.5 else 0)
	var fresh := Vector2i(cur.x if cur.x != _hd_prev.x else 0, cur.y if cur.y != _hd_prev.y else 0)
	var fresh_v := up_in if up_in != _hd_prev_v else 0
	_hd_prev = cur
	_hd_prev_v = up_in
	if haf or jump_lost or not formation.is_empty() or phase != "mech" or (noe and NOE_ALT_BLASTS):
		_hd_pend = -1.0
		return -1
	if (fresh != Vector2i.ZERO or fresh_v != 0) and (dodge or _hd_pend >= 0.0):
		_hd_pend = -1.0
		if fresh != Vector2i.ZERO:
			return HardDash.kind_of(fresh.x, fresh.y)
		return HardDash.K_UP if fresh_v > 0 else HardDash.K_DOWN
	if alt_press and (cur != Vector2i.ZERO or up_in != 0):
		_hd_pend = 0.0  # (an autopilot's one-step Alt with its way held: it still goes, after the window)
	elif _hd_pend >= 0.0:
		_hd_pend += get_physics_process_delta_time()
		if _hd_pend >= (HD_CHORD_LEGS if grounded and not hover and not noe else HD_CHORD):
			_hd_pend = -1.0
			if up_in != 0:
				return HardDash.K_UP if up_in > 0 else HardDash.K_DOWN
			return HardDash.kind_of(cur.x, cur.y)  # (-1 if the way was let go meanwhile)
	return -1


## Can it go now? (a press that can't is swallowed: no old hop or jet dash in its place)
func _hd_can() -> bool:
	return (hd_phase == HardDash.PHASE_NONE or _hd_chainable()) and hd_cd <= 0.0 and pivot_t < 0.0 and not overheated and propellant > 0.0 \
		and not units_cut and thrust_factor() > 0.05 and not (grounded and not hover and legless())


## CHAINING (the Developer 2026-11-11: "Allow rapid chaining of these moves, its only heat that should stop them"): a fresh press
## may cut the one under way short in its BRAKE or RECOVER, never its burn or the wind-up's tell. Not the big jump (its landing
## brace is its price) nor NOE's hard burn till it's recovering (killing the momentum is the move).
func _hd_chainable() -> bool:
	if hd_k == HardDash.K_JUMP:
		return _hd_jump_breakable()  # (in the air: broken off into jump mode; the landing's brace still can't be cut)
	if _hd_pl_brace or hd_plunge:
		return false  # (THE PLUNGE: committed down, and braced on the stuck sword after)
	if _hd_hb:
		return hd_phase == HardDash.PHASE_RECOVER
	if hd_phase == HardDash.PHASE_BURN and not hd_vert and _hd_t >= HD_LINK_MIN:
		return true  # (LINKED, 2026-11-15: a level dash at full speed may be cut into the next)
	return hd_phase == HardDash.PHASE_BRAKE or hd_phase == HardDash.PHASE_RECOVER


## THE BIG JUMP BROKEN OFF (the Developer 2026-11-19: "I might want to dash right at the highest point and stay up high"): once
## it's launched and till it touches, an Alt dash (any way, Alt + Space / C too) or a fresh Space ends the scripted jump where
## it is and hands the machine to jump mode (assist off: the height held, as Space Space would), the Alt one dashing on from
## there. No input: the jump flies and lands as ever.
func _hd_jump_breakable() -> bool:
	return hd_k == HardDash.K_JUMP and not grounded and (hd_phase == HardDash.PHASE_BURN or hd_phase == HardDash.PHASE_BRAKE) \
		and float(_hd_jst.get("t", 0.0)) >= HardDash.JUMP_LAUNCH


func _hd_jump_break(why: String) -> void:
	if _hd_log_on:
		LogBatch.out("HARDDASH big jump broken off by %s at %s agl %.1f, %.2f s in, vel %s" % [why, pos.round(), agl, float(_hd_jst.get("t", 0.0)), vel.round()])
	_hd_stat["broken"] = why
	_hd_retro = false
	set_hover(true, false)


## THE BREAK-OFF'S FLOOR (retrojump, a player's report 2026-12-21: "alt+space appears to NOT retrograde burn when nearing the
## ground ... this cripples your legs"): broken off in the dive, jump mode stops the fall with its units' full thrust less gravity
## (~3 g, ~4 with Shift; it plans on 3/4 of that), and the dive comes down at up to 105 m/s: a fresh Space, X or a level Alt dash low in it fell through
## jump mode into the ground (Space at 50 m: ~90 m/s at the touch, the machine lost; Alt + W at 60 m: both legs two-thirds gone)
## and the flare never lit. Those break it off only while jump mode can still stop it HardDash.JUMP_HOLD_MARGIN m over its low
## hover (on the way up and at the top always: the dash at the apex stays); lower, the press is swallowed and the flare lands it.
## Dry tanks or no units: never (jump mode can't light; the jump's flare is paid for at the launch). The vertical dashes (Alt +
## Space / C, Space Space) set their own speed and are left to it.
func _hd_jump_room(k := -1) -> bool:
	if HardDash.is_vert(k):
		return true
	if propellant <= 0.0 or jump_lost:
		return false
	if vel.y >= 0.0:
		return true
	var ff_on := Game.jump_style_ff
	var jv := (FF_JET_V if ff_on else JET_V) * ((FF_V_BOOST if ff_on else V_BOOST) if boosting else 1.0)
	var dec := maxf(jv * thrust_factor() - G, 2.0) * 0.75  # (as _hover_vertical plans its stop: 3/4 of it, and its slew lag)
	return vel.y * vel.y / (2.0 * dec) - vel.y * 0.18 <= pos.y - float(_hd_jst.get("g", ground_h)) - HOVER_HEIGHT - HardDash.JUMP_HOLD_MARGIN


## LINKED DASHES (the Developer 2026-11-15: "if I alt D then ALT w, it will interlink them, not just forbid the latter until the
## former is done"): a level dash's burn may be cut once it's at full speed (HD_LINK_MIN s in: the ramp done), the next one
## ramping from where it was going, so the path bends round from the one into the other. A press before that (the wind-up,
## the ramp, or anything not yet chainable) is held up to HD_QUEUE_T s and fires the moment it can. Heat still the limit.
const HD_LINK_MIN := 0.32
const HD_QUEUE_T := 0.6
var _hd_q := -1  # a held press's kind (-1: none)
var _hd_q_dist := 0.0
var _hd_q_t := 0.0


## Each step: a held press fires as soon as the dash under way can be chained, or is dropped after HD_QUEUE_T.
func _hd_queue_step(dt: float) -> void:
	if _hd_q < 0:
		return
	_hd_q_t += dt
	if _hd_q_t > HD_QUEUE_T or hd_k == HardDash.K_JUMP:
		_hd_q = -1
		return
	if hd_phase == HardDash.PHASE_NONE or _hd_chainable():
		var q := _hd_q
		_hd_q = -1
		_hd_start(q, _hd_q_dist)


## THE JET LAYERS (JetAudio, the Developer 2026-11-11: "more 'jet engine' flying type sound effects" for the dash and the big
## jump): over the kicks, the afterburner's whump in the wind-up, the burn's jet thrust held through it (2026-11-13: no
## turbine spool or whine on the dash any more, "a powerful jet thrust sound"), a
## retro blast and a spool-down on the brake; the big jump's own deep spool, launch, dive and retro flare.
func _jet(sound: String, db: float, held := false, pitch := 1.0) -> void:
	if Game.sfx != null and Game.sfx.jet != null:
		Game.sfx.jet.own(sound, db, held, pitch)


## The held layers (the burn's roar) fade out over `secs`.
func _jet_off(secs: float) -> void:
	if Game.sfx != null and Game.sfx.jet != null:
		Game.sfx.jet.release(secs)


## The brake: the roar gives way to the units swung round, then the turbines winding down.
func _jet_brake() -> void:
	_jet_off(0.18)
	_jet("jet_retro_blast", 2.0)
	_jet("jet_spooldown", -4.0)


## THE SOFT LOCK's dash (SwordCqb.lock_dash, the Developer 2026-12-15): a level dash at what the chambered blade has locked,
## {dir, want}: its way the lock's (not the hull's), the hull turned to it, and cut to cover `want` m: the burn shortened, and
## under the shortest full-speed run (the ramp and the brake alone, ~65 m) a lower top speed (lock_v) so it still stops there.
var _hd_lock_req := {}
var _hd_lock := {}
var hd_locked := 0  # (tests)


## The top speed (m/s) whose ramp and brake alone cover `want` m from a stand.
static func lock_v(want: float) -> float:
	var a := 1.0 / (2.0 * HardDash.BRAKE)
	var b := 0.5 * HardDash.RAMP
	var c := -HardDash.END_V * HardDash.END_V * a - maxf(want, 0.0)
	return clampf((-b + sqrt(b * b - 4.0 * a * c)) / (2.0 * a), 30.0, float(HardDash.V[HardDash.K_FWD]))


func _hd_start(k: int, dist: float = HardDash.VERT_DIST) -> void:
	if tsa_low:  # (a TSA, list item 52, the Developer 2026-12-20: "a fat TSA so no fast flight, no dashes": every hard dash, the big jump, Space Space up)
		hd_refused += 1
		haf_event.emit("tsa_dash")
		return
	_hd_dist = dist * mv_dash  # (TSF STATS "dash")
	var lock_req := _hd_lock_req
	if _hd_jump_breakable() and not _hd_jump_room(k):
		hd_refused += 1  # (too low in the big jump's dive for jump mode to stop: the flare lands it, _hd_jump_room)
		if _hd_log_on:
			LogBatch.out("HARDDASH refused %s: the big jump's dive at %.1f m agl, %.0f m/s down, too low to break off" % [HardDash.NAMES[k], agl, -vel.y])
		return
	if not _hd_can() or (k == HardDash.K_DOWN and not _hd_down_ok()):
		if hd_phase != HardDash.PHASE_NONE and not _hd_chainable() and hd_k != HardDash.K_JUMP and k != HardDash.K_JUMP 				and hd_cd <= 0.0 and not overheated and propellant > 0.0:
			_hd_q = k  # (LINKED: held till the one under way can be chained)
			_hd_q_dist = dist
			_hd_q_t = 0.0
			return
		hd_refused += 1
		if _hd_log_on:
			LogBatch.out("HARDDASH refused %s: phase %d cd %.2f pivot %s overheated %s propellant %.1f heat %.0f" % [HardDash.NAMES[k], hd_phase, hd_cd, pivot_t >= 0.0, overheated, propellant, heat])
		return
	if hd_phase != HardDash.PHASE_NONE:
		# CHAINED: the last one cut short in its brake or recovery (_hd_chainable). A vertical one is held where its brake got to.
		var was: String = HardDash.NAMES[hd_k]
		var ph := hd_phase
		if hd_k == HardDash.K_JUMP:
			_hd_jump_break("Alt " + str(HardDash.NAMES[k]))  # (jump mode first: the dash goes from the air, not a skim)
		if hd_vert and hd_phase == HardDash.PHASE_BRAKE:
			vel.y = 0.0
			_hd_vert_settle()
		var kick_keep := _hd_kick
		var kick_dir := _hd_kick_dir
		_hd_end()
		_hd_kick = kick_keep  # (a latch's kick-off chained off a dash's brake keeps its way)
		_hd_kick_dir = kick_dir
		hd_chained += 1
		if _hd_log_on:
			LogBatch.out("HARDDASH chained %s off %s's %s" % [HardDash.NAMES[k], was, {HardDash.PHASE_BURN: "burn", HardDash.PHASE_BRAKE: "brake"}.get(ph, "recovery")])
	hd_k = k
	hd_phase = HardDash.PHASE_WIND
	_hd_lock = lock_req if k == HardDash.K_FWD and not noe and not _hd_kick else {}
	_hd_hb = noe and k == HardDash.K_BACK and not _hd_kick  # (NOE Alt + S: THE HARD BURN)
	heat = minf(heat + ((HardDash.HB_HEAT if _hd_hb else HardDash.HEAT) * mv_dash_heat if HardDash.HEAT_ON else 0.0), 100.0)  # (the Developer 2026-10-25: a quarter of the units' heat a dash)
	if heat >= 100.0:
		overheated = true
	_hd_t = 0.0
	_hd_retro = false
	hd_vert = HardDash.is_vert(k)
	_hd_dir = Vector3.ZERO if hd_vert or k == HardDash.K_JUMP else (_hd_kick_dir if _hd_kick else HardDash.dir_of(k, yaw))
	if not _hd_lock.is_empty():
		_hd_dir = _hd_lock["dir"]
		yaw_target = atan2(-_hd_dir.x, -_hd_dir.z)
		hd_locked += 1
	if k == HardDash.K_JUMP:
		# THE BIG JUMP: the way the keys held lean it (diagonals too), none held the hull's heading.
		var lean := flat_forward() * signf(_hd_lean.x) * float(absf(_hd_lean.x) > 0.5) + flat_right() * signf(_hd_lean.y) * float(absf(_hd_lean.y) > 0.5)
		_hd_dir = lean.normalized() if lean.length() > 0.5 else flat_forward()
	if hd_vert:
		_c_tap_t = -100.0  # (a C that went down just before the Alt was the dash's: no C C from it)
	# From the legs, or low off a leg jump / on units lit near the ground: the skim, ending planted on its feet.
	# Up in jump mode (hovering, or high on the units): an air dash at its height, braking in the air.
	# In NOE: the same move flown on top of the flight (HardDash.NOE_*).
	hd_noe = noe
	hd_skim = not noe and not hover and (grounded or agl < 6.0) and not hd_vert  # (the vertical one never skims; the big jump is from the legs: its latch falls as a jump)
	_hd_ffb = Game.jump_style_ff and not noe and HardDash.is_level(k) and not _hd_kick and _hd_lock.is_empty()  # (JUMP MODE STYLE FOREFRONT: THE HARD BURN; from the legs a slide on the feet)
	_hd_ff_top = -1.0
	if _hd_ffb:
		var along := maxf(Vector3(vel.x, 0.0, vel.z).dot(_hd_dir), 0.0)
		_hd_ff_v = clampf(along + FF_HB_STACK, FF_HB_V, maxf(mv_ff_noe_top, FF_HB_V))
	hd_planted = false
	hd_count += 1
	dash_count += 1  # (the dashes fired: the prologue's EVADE drill counts these)
	_wind = -1.0
	_dash_t = 0.0
	_brake_t = 0.0
	_hopping = false
	hop_crouch = 1.0 if grounded and not hover else 0.0  # (the crouch: the tell, on the network as the jump's)
	_hd_stat = {"k": k, "agl0": agl, "p0": pos, "prop0": propellant, "vmax": 0.0, "shed": 0, "t": 0.0, "heat": heat, "skim": hd_skim, "latched": latched, "apex": 0.0, "gmax": 0.0, "yaw0": yaw}
	if Game.sfx:
		Game.sfx.play("jump_push" if grounded else "hop_kick", 1.0, 0.05, 0.0, 0.85)  # (the servos load up, the units spool)
	_jet_off(0.12)  # (chained: the last one's burn, if it's still going)
	if k == HardDash.K_JUMP:
		_jet("jet_big_spool", 3.0)
	else:
		_jet("jet_ignite", -1.0)  # (the Developer 2026-11-13: the turbine spool's whistle at the start "doesnt sound right")
	if _hd_log_on:
		LogBatch.out("HARDDASH start %s (%s) at %s agl %.1f prop %.1f heat %.0f latched %d" % [HardDash.NAMES[k], "skim" if hd_skim else "air", pos.round(), agl, propellant, heat, latched])


## The kick: the wind-up's over, the units slam to full.
func _hd_light() -> void:
	hd_phase = HardDash.PHASE_BURN
	_hd_t = 0.0
	_hd_thr = thrust_factor()
	if hd_vert:
		# The vertical one (Alt + Space / Alt + C): from where it is to VERT_DIST m up or down (a down one never under
		# the floor over the ground under and ahead of it), the vertical speed it had along the way its start.
		var sg := 1.0 if hd_k == HardDash.K_UP else -1.0
		_hd_v0 = vel.y * sg
		_hd_ty = pos.y + _hd_dist if sg > 0.0 else maxf(pos.y - _hd_dist, _hd_floor())
		_hd_burn = 0.0
		if grounded:
			grounded = false  # (off the crouch: the units pop it straight up)
			vel.y = maxf(vel.y, 7.0)
	elif hd_k == HardDash.K_JUMP:
		# THE BIG JUMP: off the crouch, legs and units together (the way was fixed at the press).
		_hd_jst = {}
		_hd_v0 = maxf(Vector3(vel.x, 0.0, vel.z).dot(_hd_dir), 0.0)
		_hd_burn = 0.0
		grounded = false
		vel.y = maxf(vel.y, 7.0)
	else:
		_hd_dir = _hd_kick_dir if _hd_kick else HardDash.dir_of(hd_k, yaw)  # (the hull's heading as it goes; a kick-off: off the wall)
		# (NOE: the speed along the way as it went, signed: the profile is an extra on top of it. On the legs and the units signed
		# too since chaining (2026-11-11): chained the other way out of a brake still going, the ramp swings it round from that
		# speed, not from a stop it never made)
		_hd_v0 = Vector3(vel.x, 0.0, vel.z).dot(_hd_dir)
		_hd_burn = float(HardDash.NOE_BURN[hd_k] if hd_noe and not _hd_kick else HardDash.BURN[hd_k]) * mv_dash_burn  # (TSF STATS "dash")
		if not _hd_lock.is_empty():  # (THE SOFT LOCK: at it, and no further than it)
			_hd_dir = _hd_lock["dir"]
			_hd_v0 = Vector3(vel.x, 0.0, vel.z).dot(_hd_dir)
			var want := float(_hd_lock["want"])
			var full: float = HardDash.distance(hd_k, 0.0)
			if want >= full:
				_hd_burn = minf(_hd_burn, (want - full) / float(HardDash.V[hd_k]))
			else:
				_hd_burn = 0.0
				_hd_thr *= lock_v(want) / float(HardDash.V[hd_k])
			if _hd_log_on:
				LogBatch.out("HARDDASH locked: %.0f m to cover, burn %.2f s, top %.0f m/s" % [want, _hd_burn, float(HardDash.V[hd_k]) * _hd_thr])
		if _hd_hb:
			_hd_vb = HardDash.hb_vb(-_hd_v0, HardDash.HB_A * _hd_thr)  # (the flight's speed forward is -_hd_v0: the way is back)
			_hd_want = _hd_v0
		elif hd_noe and hd_k == HardDash.K_FWD and not _hd_kick and _hd_v0 >= 0.0:
			_noe_over = true  # (the surge's overspeed: the drag takes it off once it's let go)
			hd_over = {"peak": 0.0, "v0": _hd_v0}
			_over_t = -1.0
	_burn(HardDash.HB_PROP if _hd_hb else (HardDash.JUMP_PROP if hd_k == HardDash.K_JUMP else HardDash.PROP))
	hop_crouch = 0.0
	if hd_vert or hd_k == HardDash.K_JUMP:
		pass
	elif hd_noe:
		_slide_t = NOE_SLIDE_T  # (no carve bending it back while it slams across)
	elif grounded and not _hd_ffb:  # (the Forefront style's from the legs stays on its feet: a powered slide)
		grounded = false
		vel.y = maxf(vel.y, 7.0)
	jets_lit = true
	_leg_air = false
	_ign_t = -1.0
	_ajet = G
	kick(0, 1.0)
	jolt.emit(2.2 if _hd_hb else 1.6)
	g_move = 1.0
	g_move_side = [0.0, 0.0, -1.0, 1.0, 0.0, 0.0, 0.0][hd_k]
	var gk: float = (HardDash.HB_G if _hd_hb else HardDash.g_kick(hd_k)) * _hd_thr
	_hd_stat["gmax"] = gk
	g_event.emit(gk)
	var cp = Game.weapons.cockpit if Game.weapons != null else null
	if cp != null:
		var hb := Basis(Vector3.UP, yaw).inverse() * _hd_dir
		var throw := Vector3(-hb.x * 1.6, -0.4, -hb.z * 1.6)
		if hd_vert:
			throw = Vector3(0.0, -1.8, 0.0) if hd_k == HardDash.K_UP else Vector3(0.0, 1.4, 0.0)  # (rammed down into the seat / thrown up into the straps)
		elif hd_k == HardDash.K_JUMP:
			throw = Vector3(-hb.x * 0.8, -2.2, -hb.z * 0.8)  # (rammed down into the seat as it launches)
		elif _hd_hb:
			throw = Vector3(-hb.x * 2.6, -0.5, -hb.z * 2.6)  # (thrown forward into the straps, hard)
		cp.head_vel += throw * float(Game.settings.get("shake", 1.0))  # (thrown against the way it goes)
	if Game.sfx:
		Game.sfx.play("jet_burst", 4.0, 0.04, 0.0, 0.72)
		Game.sfx.play("whoosh", -2.0, 0.08, 0.0, 0.7)
	if hd_k == HardDash.K_JUMP:
		_jet("jet_big_launch", 5.0, true)
		_jet("jet_whine", -5.0, true, 0.9)
	else:
		_jet("jet_thrust", 6.0, true, 0.92 if _hd_hb else 1.0)  # (2026-11-13: "a powerful jet thrust sound for the dash", no whine)
	# The whip of it throws clingers off (hard: HardDash.SHED_1, a second SHED_2).
	var n := 0
	if latched > 0 and randf() < HardDash.SHED_1:
		n = 1
		if latched > 1 and randf() < HardDash.SHED_2:
			n = 2
	if n > 0:
		shook.emit(n)
		_hd_stat["shed"] = int(_hd_stat["shed"]) + n


## A step of the hard dash; returns the vertical acceleration to add (gravity is already in).
func _hd_step(dt: float) -> float:
	_hd_t += dt
	_hd_stat["t"] = float(_hd_stat.get("t", 0.0)) + dt
	_hd_stat["heat"] = maxf(float(_hd_stat.get("heat", 0.0)), heat)
	skidding = false
	var hv := Vector3(vel.x, 0.0, vel.z)
	var ay := 0.0
	var avail := thrust_factor() if propellant > 0.0 else 0.0
	var legs := grounded and not hover and not hd_noe
	var jump := hd_k == HardDash.K_JUMP
	if hd_phase == HardDash.PHASE_WIND:
		if legs:
			vel.x *= exp(-6.0 * dt)  # (the feet dig in for the push)
			vel.z *= exp(-6.0 * dt)
			hop_crouch = 1.0
		elif not hd_noe:
			ay = _hd_hold(avail)
		if not hd_noe:
			throttle = 0.4
		if _hd_t >= (HardDash.JUMP_WIND if jump else (HardDash.WIND_LEGS if legs else HardDash.WIND_AIR)):
			_hd_light()
		return ay
	if hd_phase == HardDash.PHASE_RECOVER:
		if not hd_noe:  # (NOE flies on as the slam left it: only the units' moment to recover)
			var hs := hv.length()
			if hs > 0.01 and (grounded or _hd_v0 < HardDash.AT_SPEED_K * float(HardDash.V[0])):  # (a dash made at full speed hands that speed back: no brake)
				var dec := (GROUND_FRICTION * 1.5 if grounded else mv_hover_brake) * dt
				var keep := maxf(hs - dec, 0.0) / hs
				vel.x *= keep
				vel.z *= keep
			hop_crouch = (0.85 if jump or _hd_pl_brace else 0.5) if grounded and not hover else 0.0  # (braced, knees bent; the big jump's plant deep, the plunge's)
			skidding = jump and grounded and hs > 3.0  # (the big jump's plant: it ploughs to a stop)
			if not grounded:
				ay = _hd_down() if hd_skim else _hd_hold(avail)
			throttle = 0.05 if grounded else 0.25
		if _hd_t >= (PLUNGE_BRACE if _hd_pl_brace else (HardDash.JUMP_BRACE if jump else (HardDash.RECOVER if hd_skim else HardDash.RECOVER_AIR))):
			_hd_end()
		return ay
	if hd_vert:
		return _hd_vert_step()
	if jump:
		return _hd_jump_step(dt)
	if _hd_hb:
		return _hd_hb_step(dt)
	if _hd_ffb:
		return _hd_ffb_step(dt, avail)
	# BURN / BRAKE: the profile carries it along the way (NOE: an extra on top of the flight's own speed that way); on
	# the legs and the units what was going across bleeds off.
	var pn := hd_noe and not _hd_kick  # (a kick-off from a latch in NOE: from a stop there's nothing to add to, so the level dash's own profile, braked at the end)
	var sp := HardDash.speed_at(hd_k, _hd_t, 0.0 if pn else _hd_v0, _hd_burn, _hd_thr, pn)
	var ph := HardDash.phase_at(hd_k, _hd_t, 0.0 if pn else _hd_v0, _hd_burn, _hd_thr, pn)
	if pn and hd_k == HardDash.K_FWD and _hd_v0 < 0.0 and sp >= 0.0:
		# (Alt + W while flying backwards, turned round: additive momentum, the Developer 2026-11-06: "if i turn 180 and alt W,
		# id kill my momentum, but if i brake first, turn 180 ... a alt W should zap me forward". The push adds to the backward
		# speed, always enough to stop it, and what it made stays: no retro back into flying backwards. Stopped dead by the
		# ramp's end it lets go at once, so the flight's own thrust takes over)
		var full: float = float(HardDash.NOE_V[hd_k]) * _hd_thr
		if -_hd_v0 > full:
			sp *= -_hd_v0 / full
		if ph == HardDash.PHASE_BRAKE or (-_hd_v0 >= full and _hd_t >= HardDash.RAMP):
			sp = -1.0
			ph = HardDash.PHASE_NONE
	if ph == HardDash.PHASE_BRAKE and hd_phase == HardDash.PHASE_BURN:
		hd_phase = HardDash.PHASE_BRAKE
		kick(1, 1.0)  # (the units swing round: the retro)
		jolt.emit(0.9)
		g_event.emit(HardDash.g_brake())
		g_move_side = 0.0  # (the retro: into the straps, the tunnel from every edge)
		_jet_brake()
		if Game.sfx:
			Game.sfx.play("jet_retro", 3.0, 0.05, 0.0, 0.8)
	if ph == HardDash.PHASE_NONE:  # (done: the speed itself can be negative in the ramp, chained out of a brake the other way)
		hd_phase = HardDash.PHASE_RECOVER
		_hd_t = 0.0
		hop_crouch = 0.5 if grounded and not hd_noe else 0.0
		return _hd_down() if hd_skim and not grounded else 0.0
	var along := hv.dot(_hd_dir)
	var want := sp
	var across := (hv - _hd_dir * along) * exp(-6.0 * dt)
	if pn:
		want = _hd_v0 + sp
		if hd_k == HardDash.K_BACK:
			want = minf(want, 0.0)  # (the retro: down to a stop at the most, never thrown backwards)
		elif hd_k == HardDash.K_FWD and _hd_v0 >= 0.0:
			want = minf(want, maxf(_noe_ref + HardDash.NOE_OVER_CAP, _hd_v0))  # (chained W's: never past the cap over cruise)
		elif hd_k == HardDash.K_LEFT or hd_k == HardDash.K_RIGHT:
			# (THE PUSHES DON'T STACK: chained A / D's stop adding at one dash over NOE's flat-out strafe; linked mid-burn,
			# each started from the last one's top and braked back only to that, so five ran it past 2,000 km/h sideways)
			want = minf(want, maxf(sqrt(mv_noe_lateral / noe_drag()) + float(HardDash.NOE_V[hd_k]) * _hd_thr, _hd_v0))
		across = hv - _hd_dir * along  # (the flight's own: NOE flies it)
		_slide_t = maxf(_slide_t, 0.1)
	elif hd_noe:
		_slide_t = maxf(_slide_t, 0.1)  # (a kick-off in NOE: no carve bending it back at the wall)
	vel.x = _hd_dir.x * want + across.x
	vel.z = _hd_dir.z * want + across.z
	_hd_stat["vmax"] = maxf(float(_hd_stat["vmax"]), absf(want))
	_hd_stat["extra"] = float(_hd_stat.get("extra", 0.0)) + (want - _hd_v0) * dt  # (NOE: the ground the slam itself made, over the flight's)
	_hd_stat["dv"] = want - _hd_v0
	var lb := Basis(Vector3.UP, yaw).inverse() * _hd_dir
	if hd_phase == HardDash.PHASE_BURN:
		boosting = true  # (the units at full: boost's lift under a load; not its heat, see h_in)
		throttle = 1.3
		_hd_tl = Vector3(lb.x * 1.6, 0.35, lb.z * 1.6)
		g_move = maxf(g_move, 1.0 if _hd_t < HardDash.RAMP + 0.15 else 0.55)
		if hd_noe:
			pass  # (NOE's own height: the assist / the pilot)
		elif not hd_skim:
			ay = _hd_hold(avail)
		elif _hd_t > HardDash.RAMP + _hd_burn - 0.2:
			ay = _hd_down()  # (the burn's last moments: down for the plant, so the brake is on its feet)
		else:
			if grounded:
				grounded = false  # (a rise it touched: the units lift it straight back off, it doesn't run along the ground at this speed)
				vel.y = maxf(vel.y, 6.0)
			ay = _hd_skim_y(avail)
	else:
		throttle = 1.15
		_hd_tl = Vector3(-lb.x * 1.4, 0.3, -lb.z * 1.4)
		g_move = maxf(g_move, 0.7)
		if hd_noe:
			pass
		elif not hd_skim:
			ay = _hd_hold(avail)
		elif not grounded:
			ay = _hd_down()
	if hd_skim and grounded:
		skidding = true  # (the plant: on its feet, braced, ploughing: main.gd's dirt, MechModel.sliding)
		if not hd_planted:
			hd_planted = true
			jolt.emit(1.0)
			_stomp(3.0)
			if latched > 0 and randf() < HardDash.SHED_PLANT:
				shook.emit(1)
				_hd_stat["shed"] = int(_hd_stat["shed"]) + 1
	return ay


## JUMP MODE STYLE FOREFRONT: THE HARD BURN (FF_HB_*): the flat velocity driven toward FF_HB_V along the way at FF_HB_A, the height
## held; at the top FF_HB_HOLD s, then over (no brake or brace): the flight coasts on from there. Returns the vertical acceleration.
func _hd_ffb_step(dt: float, avail: float) -> float:
	var hv := Vector3(vel.x, 0.0, vel.z)
	if hd_skim and hd_phase == HardDash.PHASE_BRAKE:
		# FROM THE LEGS, after the burn: the units off, the feet bite and plough it to a stop (HardDash.BRAKE), then the usual brace.
		ff_burn = 0.0
		throttle = 0.25
		_hd_tl = Vector3(0.0, 0.2, 0.0)
		skidding = grounded
		if grounded:
			var hs := hv.length()
			if hs > 0.01:
				var keep := maxf(hs - HardDash.BRAKE * dt, 0.0) / hs
				vel.x *= keep
				vel.z *= keep
			if hs <= HardDash.END_V:
				hd_phase = HardDash.PHASE_RECOVER
				_hd_t = 0.0
				hop_crouch = 0.5
		elif _hd_t > 2.0:
			hd_phase = HardDash.PHASE_RECOVER  # (off an edge: it falls and lands as ever)
			_hd_t = 0.0
		return 0.0 if grounded else _hd_down()
	var want := _hd_dir * _hd_ff_v * _hd_thr
	var nv := hv + (want - hv).limit_length(FF_HB_A * _hd_thr * dt)
	vel.x = nv.x
	vel.z = nv.z
	_hd_stat["vmax"] = maxf(float(_hd_stat["vmax"]), nv.dot(_hd_dir))
	if _hd_ff_top < 0.0 and (want - nv).length() < 1.0:
		_hd_ff_top = 0.0
		_hd_stat["t_reach"] = _hd_t
	if _hd_ff_top >= 0.0:
		_hd_ff_top += dt
	ff_burn = 1.0
	boosting = true
	throttle = 1.3
	var lb := Basis(Vector3.UP, yaw).inverse() * _hd_dir
	_hd_tl = Vector3(lb.x * 1.6, 0.35, lb.z * 1.6)
	g_move = maxf(g_move, 1.0 if _hd_ff_top < 0.0 else 0.55)
	var ay := _hd_hold(avail)
	if hd_skim:
		# FROM THE LEGS (the Developer 2026-11-16: "it puts you in a slide but you dont take off"): on its feet the whole way, the units
		# driving it along the ground, the feet skating and ploughing (skidding); off a crest the units press it back down.
		skidding = grounded
		ay = 0.0 if grounded else _hd_down()
		if grounded and not hd_planted:
			hd_planted = true
			_stomp(2.0)
	if (_hd_ff_top >= FF_HB_HOLD and _hd_t >= FF_HB_MIN) or _hd_t >= FF_HB_MAX:
		if hd_skim:
			hd_phase = HardDash.PHASE_BRAKE  # (back on its feet: the plough to a stop)
			_hd_t = 0.0
			jolt.emit(0.9)
			_jet_brake()
			return ay
		_hd_end()  # (let go at the top: no retro, no brace)
		if _hd_log_on:
			LogBatch.out("HARDDASH hard burn %s (Forefront): %.0f km/h at the end, top reached %.2f s in" % [HardDash.NAMES[hd_k], Vector3(vel.x, 0.0, vel.z).length() * 3.6, float(_hd_stat.get("t_reach", -1.0))])
	return ay


## THE BIG JUMP's launch and flight (HardDash.JUMP_*, HardDash.jump_vy): powered both ways. Legs and units drive it up hard (the
## speed along to jump_vh over the launch, held after), the units swung over brake the climb onto the apex, a bare hang, then they
## swing round and drive it down, and the retro flare at the last moment lands it on the legs at JUMP_LAND_V; the touch is the plant
## (RECOVER: the brace). Returns the vertical acceleration to add (gravity is already in; the speed is set: G).
var _hd_jst := {}
func _hd_jump_step(dt: float) -> float:
	var vh := HardDash.jump_vh() * _hd_thr
	var lb := Basis(Vector3.UP, yaw).inverse() * _hd_dir
	var p0: Vector3 = _hd_stat.get("p0", pos)
	_hd_stat["apex"] = maxf(float(_hd_stat.get("apex", 0.0)), pos.y - p0.y)
	var ph0 := int(_hd_jst.get("ph", 0))
	if grounded and ph0 >= 2:
		# The touch: the plant. Feet braced, the stomp, the jolt; RECOVER is the brace.
		hd_phase = HardDash.PHASE_RECOVER
		_hd_t = 0.0
		hd_planted = true
		hop_crouch = 1.0
		skidding = true
		jolt.emit(1.6)
		_stomp(5.0)
		g_move = 1.0
		g_event.emit(maxf(last_impact, 8.0) / 0.1 / 9.81)
		var cp = Game.weapons.cockpit if Game.weapons != null else null
		if cp != null:
			cp.head_vel += Vector3(0.0, -2.6, -0.7) * float(Game.settings.get("shake", 1.0))  # (rammed down into the seat as the legs take it)
		if latched > 0 and randf() < HardDash.SHED_PLANT:
			shook.emit(1)
			_hd_stat["shed"] = int(_hd_stat["shed"]) + 1
		_jet_off(0.2)  # (the flare cut at the touch, the turbines winding down)
		_jet("jet_spooldown", -2.0, false, 0.85)
		var air := float(_hd_jst.get("t", 0.0))
		_hd_stat["land_v"] = last_impact
		_hd_stat["touch"] = Vector2(pos.x - p0.x, pos.z - p0.z).length()
		_hd_stat["t_up"] = float(_hd_jst.get("t_up", -1.0))
		_hd_stat["t_down"] = air - float(_hd_jst.get("t_top", air))
		_hd_stat["t_air"] = air
		if _hd_log_on:
			LogBatch.out("HARDDASH big jump down at %s, %.0f m along: %.1f m/s at the touch, apex %.1f m, %.2f s up, %.2f s down, %.2f s in the air" % [pos.round(), float(_hd_stat["touch"]), last_impact, float(_hd_stat["apex"]), float(_hd_stat["t_up"]), float(_hd_stat["t_down"]), air])
		return 0.0
	var s := HardDash.jump_h(_hd_jst, Vector3(vel.x, 0.0, vel.z).dot(_hd_dir), vh, _hd_v0, dt)
	vel.x = _hd_dir.x * s
	vel.z = _hd_dir.z * s
	var g := maxf(ground_h, Terrain.ground(pos + _hd_dir * vh * 0.15))
	if ph0 >= 2:
		g = HardDash.jump_read(_hd_jst, pos, _hd_dir, s, vel.y, g)  # (THE LANDING READ: the ground along the flare's run, and its slope)
	_hd_jst["g"] = g
	vel.y = HardDash.jump_vy(_hd_jst, pos.y - p0.y, pos.y - g, vel.y, dt, _hd_thr)
	grounded = false
	var ph := int(_hd_jst.get("ph", 0))
	if ph == 2 and ph0 == 1:
		kick(1, 1.0)  # (the units swing round: driven down)
		jolt.emit(0.9)
		g_event.emit(HardDash.JUMP_A_DOWN / 9.81)
		_jet_off(0.12)
		_jet("jet_big_dive", 4.0, true)
		if Game.sfx:
			Game.sfx.play("jet_burst", 2.0, 0.05, 0.0, 0.8)
	elif ph == 3 and ph0 != 3:
		_hd_retro = true
		hd_phase = HardDash.PHASE_BRAKE
		kick(1, 1.0)
		jolt.emit(1.1)
		g_event.emit(HardDash.JUMP_RETRO / 9.81)
		_jet_off(0.12)
		_jet("jet_big_flare", 5.0, true)
		if Game.sfx:
			Game.sfx.play("jet_retro", 4.0, 0.05, 0.0, 0.8)
	if ph == 1 and ph0 == 0:
		_jet_off(0.35)  # (the hang: the climb's roar dies away)
	var launch := float(_hd_jst.get("t", 0.0)) < HardDash.JUMP_LAUNCH + 0.1
	match ph:
		0:
			boosting = true
			throttle = 1.3
			var up := 1.6 if launch or vel.y >= HardDash.JUMP_V_UP * _hd_thr - 1.0 else -0.9  # (flat out up; then swung over, braking the climb onto the apex)
			_hd_tl = Vector3(lb.x * 0.9, up, lb.z * 0.9)
			g_move = maxf(g_move, 1.0 if launch else 0.6)
		1:
			boosting = false
			throttle = 0.35
			_hd_tl = Vector3(lb.x * 0.3, 0.3, lb.z * 0.3)
			g_move = maxf(g_move, 0.3)
		2:
			boosting = true
			throttle = 1.25
			_hd_tl = Vector3(lb.x * 0.6, -1.5, lb.z * 0.6)  # (swung round, driving it down)
			g_move = maxf(g_move, 0.7)
		_:
			boosting = true
			throttle = 1.3
			_hd_tl = Vector3(0.0, 1.6, 0.0)  # (the units straight down, flat out: the retro flare)
			g_move = 1.0
	_hd_stat["vmax"] = maxf(float(_hd_stat["vmax"]), vel.length())
	return G


## NOE's HARD BURN (Alt + S, HardDash.HB_*): the speed along the way (back) driven at HB_A from the flight's (forward: negative)
## to hb_vb() back, then down to a stop; what went across bled off too: momentum killed. The grey-out held flat out through it.
func _hd_hb_step(dt: float) -> float:
	var hv := Vector3(vel.x, 0.0, vel.z)
	var a := HardDash.HB_A * _hd_thr
	if hd_phase == HardDash.PHASE_BURN:
		_hd_want = move_toward(_hd_want, _hd_vb, a * dt)
		if absf(_hd_want - _hd_vb) < 0.01:
			hd_phase = HardDash.PHASE_BRAKE
			if _hd_vb > 1.0:
				kick(1, 1.0)
				jolt.emit(1.0)
				_jet_brake()
				if Game.sfx:
					Game.sfx.play("jet_retro", 3.0, 0.05, 0.0, 0.8)
	else:
		_hd_want = move_toward(_hd_want, 0.0, a * dt)
	var along := hv.dot(_hd_dir)
	var across := (hv - _hd_dir * along) * exp(-3.0 * dt)
	_slide_t = maxf(_slide_t, 0.1)
	if hd_phase == HardDash.PHASE_BRAKE and absf(_hd_want) < 0.5:
		vel.x = across.x
		vel.z = across.z
		hd_phase = HardDash.PHASE_RECOVER
		_hd_t = 0.0
		return 0.0
	vel.x = _hd_dir.x * _hd_want + across.x
	vel.z = _hd_dir.z * _hd_want + across.z
	_hd_stat["vmax"] = maxf(float(_hd_stat["vmax"]), absf(_hd_want))
	_hd_stat["extra"] = float(_hd_stat.get("extra", 0.0)) + (_hd_want - _hd_v0) * dt
	_hd_stat["dv"] = _hd_want - _hd_v0
	var lb := Basis(Vector3.UP, yaw).inverse() * _hd_dir
	boosting = true
	throttle = 1.3
	_hd_tl = Vector3(lb.x * 1.6, 0.35, lb.z * 1.6)  # (the units swung right round, flat out against the flight)
	g_move = 1.0  # (the grey-out held: the worst of any dash)
	g_move_side = 0.0
	return 0.0


## NOE Alt + W's overspeed (HardDash.NOE_OVER_*): once the surge lets go, what it made over NOE's top speed for the thrust stays
## till a drag that grows with the excess bleeds it off (~2 s from 80 over), so chained W's can't stack it.
func _noe_overspeed(dt: float) -> void:
	if not _noe_over:
		return
	var hs := Vector2(vel.x, vel.z).length()
	var e := hs - _noe_ref
	hd_over["peak"] = maxf(float(hd_over.get("peak", 0.0)), e)
	var surging := hd_phase != HardDash.PHASE_NONE and hd_phase != HardDash.PHASE_RECOVER and hd_k == HardDash.K_FWD and hd_noe
	if surging:
		_over_t = -1.0
		return
	if _over_t < 0.0:
		_over_t = 0.0
		hd_over["let_go"] = e
	var t0 := _over_t
	_over_t += dt
	for s in [1, 2, 3]:
		if t0 < float(s) and _over_t >= float(s):
			hd_over["at%d" % s] = e
	if _hd_log_on and int(t0 / 0.25) != int(_over_t / 0.25) and _over_t <= 3.1:
		LogBatch.out("HARDDASH overspeed %.2f s after the surge: %.0f m/s (%.0f km/h), %+.1f over NOE's top %.0f" % [_over_t, hs, hs * 3.6, e, _noe_ref])
	if e <= 0.5:
		if _over_t > 3.0:
			_noe_over = false
		return
	var dec := (HardDash.NOE_OVER_K * e + HardDash.NOE_OVER_K2 * e * e) * dt
	var keep := maxf(hs - minf(dec, e), 0.0) / hs
	vel.x *= keep
	vel.z *= keep


## The vertical dash's burn and brake (HardDash.vert_speed): the units slammed full up (or down), the vertical speed
## set straight (as the flat dash sets the flat one), braked onto the new height; what it was doing across coasts on.
## Returns the vertical acceleration to add (G: gravity taken up; NOE zeroes its own, see the NOE branch).
func _hd_vert_step() -> float:
	var sg := 1.0 if hd_k == HardDash.K_UP else -1.0
	if grounded and sg > 0.0:
		grounded = false  # (the feet still on the ground at the kick: the units lift it straight off)
	if sg < 0.0 and hd_plunge:
		_hd_ty = maxf(ground_h, Terrain.ground(pos + Vector3(vel.x, 0.0, vel.z) * 0.1)) + 0.3  # (THE PLUNGE: down to the ground itself)
	elif sg < 0.0:
		_hd_ty = maxf(_hd_ty, _hd_floor())  # (rising ground ahead: the floor comes up with it, never into the dirt)
	var rem := (_hd_ty - pos.y) * sg
	var sp := HardDash.vert_speed(_hd_t, _hd_v0, rem, _hd_thr)
	var braking := _hd_t >= HardDash.VERT_RAMP and sp < HardDash.VERT_V * _hd_thr - 0.5
	if braking and hd_phase == HardDash.PHASE_BURN:
		hd_phase = HardDash.PHASE_BRAKE
		kick(1, 1.0)  # (the units swing round: the retro onto the new height)
		jolt.emit(0.9)
		g_event.emit(HardDash.g_brake())
		_jet_brake()
		if Game.sfx:
			Game.sfx.play("jet_retro", 3.0, 0.05, 0.0, 0.8)
	if rem <= 0.25 or (braking and sp < 1.0) or _hd_t > (PLUNGE_T_MAX if hd_plunge else HardDash.VERT_T_MAX):
		if hd_plunge and pos.y - ground_h < 2.5:
			_plunge_plant()
			return 0.0
		hd_plunge = false  # (never got down: held in the air as a vertical dash)
		vel.y = 0.0
		hd_phase = HardDash.PHASE_RECOVER
		_hd_t = 0.0
		_hd_stat["t_reach"] = float(_hd_stat.get("t", 0.0))
		_hd_vert_settle()
		return G
	vel.y = sg * sp
	if _wl_over != Vector3.ZERO and pos.y >= _wl_over_y:
		vel.x = _wl_over.x * HardDash.LATCH_OVER_V  # (a kick-off up: clear of the top, on over it)
		vel.z = _wl_over.z * HardDash.LATCH_OVER_V
	_hd_stat["vmax"] = maxf(float(_hd_stat["vmax"]), absf(sp))
	if hd_phase == HardDash.PHASE_BURN:
		boosting = true  # (the units at full: boost's lift under a load; not its heat)
		throttle = 1.3
		_hd_tl = Vector3(0.0, 1.6 * sg, 0.0)  # (up: the units straight down, flat out; down: swung up, driving it down)
		g_move = maxf(g_move, 1.0 if _hd_t < HardDash.VERT_RAMP + 0.15 else 0.55)
	else:
		throttle = 1.15
		_hd_tl = Vector3(0.0, -1.4 * sg, 0.0)  # (the retro: against the way it went)
		g_move = maxf(g_move, 0.7)
	return G


## Can this Alt + C still become THE PLUNGE (SwordCqb, a cut pressed): a down dash from jump mode or the lit units, not NOE, not a
## latch's kick-off, not braked out yet.
func plunge_ok() -> bool:
	return hd_k == HardDash.K_DOWN and not hd_noe and not hd_plunge and not _hd_kick and not grounded and not servo.locked() \
		and (hd_phase == HardDash.PHASE_WIND or hd_phase == HardDash.PHASE_BURN or hd_phase == HardDash.PHASE_BRAKE)


func plunge_start() -> void:
	hd_plunge = true
	servo.special(self, "plunge", 1.0)
	_hd_stat["plunge"] = true
	if _hd_log_on:
		LogBatch.out("HARDDASH plunge at %s agl %.1f, phase %d" % [pos.round(), agl, hd_phase])


## THE PLUNGE's touch: on the legs at the ground, the slam (PLUNGE_TOUCH_V), braced PLUNGE_BRACE s on the stuck sword.
func _plunge_plant() -> void:
	hd_plunge = false
	if hover:
		set_hover(false)
	pos.y = ground_h
	vel = Vector3(vel.x * 0.3, 0.0, vel.z * 0.3)
	grounded = true
	jets_lit = false
	_ajet = 0.0
	hd_phase = HardDash.PHASE_RECOVER
	_hd_t = 0.0
	_hd_pl_brace = true
	hd_planted = true
	hd_skim = true  # (ends on its feet: _hd_end leaves the units off)
	hop_crouch = 1.0
	_land(PLUNGE_TOUCH_V)
	jolt.emit(1.8)
	g_move = 1.0
	g_event.emit(HardDash.g_brake())
	var cp = Game.weapons.cockpit if Game.weapons != null else null
	if cp != null:
		cp.head_vel += Vector3(0.0, -3.0, -0.9) * float(Game.settings.get("shake", 1.0))  # (rammed down into the seat, thrown at the straps)
	if latched > 0 and randf() < HardDash.SHED_PLANT:
		shook.emit(1)
		_hd_stat["shed"] = int(_hd_stat["shed"]) + 1
	_jet_off(0.2)
	_jet("jet_spooldown", -2.0, false, 0.85)
	plunge_n += 1
	plunge_at = pos
	_hd_stat["t_reach"] = float(_hd_stat.get("t", 0.0))
	if _hd_log_on:
		LogBatch.out("HARDDASH plunge planted at %s, %.1f m down in %.2f s" % [pos.round(), float(_hd_stat.get("p0", pos).y) - pos.y, float(_hd_stat.get("t", 0.0))])


## The vertical dash braked at its new height: held there. NOE's assist holds it over the ground ahead; jump mode
## holds it (the assist's height over the ground, else the world height); off the legs or the lit units, it's jump
## mode now (assist off: the height held, as Space Space would; C brings it down, Space climbs on).
func _hd_vert_settle() -> void:
	if hd_noe:
		noe_agl = clampf(pos.y - ground_ahead(), 3.0, 1500.0)
	elif hover:
		hover_alt = clampf(agl, HOVER_HEIGHT, 1500.0) if hover_assist else pos.y
		catching = false
	else:
		set_hover(true, false)
		hover_alt = pos.y
	landing = false


## The down dash's floor (world y): VERT_MIN_AGL m over the highest ground under it and ahead along the way it's
## going (NOE: the sea is the floor; jump mode: the ground).
func _hd_floor() -> float:
	var hv := Vector3(vel.x, 0.0, vel.z)
	var g := -INF
	for t: float in HardDash.VERT_LOOK:
		var q := pos + hv * t
		g = maxf(g, Terrain.ground_surface(q) if noe else Terrain.ground(q))
	return g + HardDash.VERT_MIN_AGL


## Alt + C can go: in the air, with room under it to the floor (on the legs, or already down at the floor: nothing).
func _hd_down_ok() -> bool:
	if grounded and not hover and not noe:
		return false
	return pos.y - _hd_floor() > 1.5


## The skim: SKIM m over the highest ground just ahead (the units hold it low and lift it over a rise).
func _hd_skim_y(avail: float) -> float:
	var hv := Vector3(vel.x, 0.0, vel.z)
	var g := Terrain.ground(pos)
	for t: float in HardDash.SKIM_LOOK:
		g = maxf(g, Terrain.ground_look(pos + hv * t, false))
	var want_vy := clampf((g + HardDash.SKIM - pos.y) * 7.0, -25.0, 45.0)
	return clampf(G + (want_vy - vel.y) * 10.0, -DIVE_PUSH, (JET_V + 26.0) * maxf(avail, 0.3))


## Down onto the legs at the end of a skim: quick but soft (a stomp, never a hard landing), following the ground just
## ahead up a rise (the feet meet an upslope going its way, not into it).
func _hd_down() -> float:
	var g := maxf(ground_h, Terrain.ground(pos + Vector3(vel.x, 0.0, vel.z) * float(HardDash.SKIM_LOOK[0])))
	var want_vy := clampf((g - 0.6 - pos.y) * 6.0, -11.0, 45.0)
	return clampf(G + (want_vy - vel.y) * 10.0, -DIVE_PUSH, JET_V + 26.0)


## An air dash's height: the hover's own hold (jump mode), else the units hold it level.
func _hd_hold(avail: float) -> float:
	if hover:
		return _hover_vertical(false, false, maxf(avail, 0.3))
	return clampf(G - vel.y * 5.0, -DIVE_PUSH, JET_V)


func _hd_end() -> void:
	hd_phase = HardDash.PHASE_NONE
	_jet_off(0.25)
	hd_cd = HardDash.COOLDOWN
	hop_crouch = 0.0
	skidding = false
	if hd_skim and grounded:
		jets_lit = false
		_ajet = 0.0
	var p0: Vector3 = _hd_stat.get("p0", pos)
	if _hd_kick and _hd_log_on:
		var dm := Vector3(pos.x - p0.x, 0.0, pos.z - p0.z)
		LogBatch.out("LATCH kick-off done %s: moved %.0f m flat, %+.0f m up, %.0f deg off the surface's normal" % [HardDash.NAMES[hd_k], dm.length(), pos.y - p0.y, rad_to_deg(dm.normalized().angle_to(_flat(wl_n))) if dm.length() > 0.5 else 0.0])
		wl_log.append({"ev": "done", "k": hd_k, "flat": dm.length(), "dy": pos.y - p0.y, "y": pos.y})
	_hd_kick = false
	_hd_lock = {}
	_wl_over = Vector3.ZERO
	var p0f := Vector3(pos.x - p0.x, 0.0, pos.z - p0.z)
	hd_last = {"k": hd_k, "noe": hd_noe, "dv": float(_hd_stat.get("dv", 0.0)), "hb": _hd_hb, "ground": p0f.dot(_hd_dir) if _hd_dir != Vector3.ZERO else 0.0,
		"apex": float(_hd_stat.get("apex", 0.0)), "land_v": float(_hd_stat.get("land_v", -1.0)), "g": float(_hd_stat.get("gmax", 0.0)),
		"v_end": Vector3(vel.x, 0.0, vel.z).dot(_hd_dir) if _hd_dir != Vector3.ZERO else 0.0,
		"dist": absf(pos.y - p0.y) if hd_vert else (float(_hd_stat.get("extra", 0.0)) if hd_noe else Vector2(pos.x - p0.x, pos.z - p0.z).length()), "prop": float(_hd_stat.get("prop0", propellant)) - propellant,
		"heat": float(_hd_stat.get("heat", heat)), "vmax": float(_hd_stat.get("vmax", 0.0)), "shed": int(_hd_stat.get("shed", 0)), "skim": bool(_hd_stat.get("skim", false)),
		"latched0": int(_hd_stat.get("latched", 0)), "latched": latched, "t": float(_hd_stat.get("t", 0.0)), "planted": hd_planted,
		"vert": hd_vert, "dy": pos.y - p0.y, "t_reach": float(_hd_stat.get("t_reach", -1.0)), "agl0": float(_hd_stat.get("agl0", agl)), "agl": agl,
		"dir_deg": rad_to_deg(atan2((Basis(Vector3.UP, float(_hd_stat.get("yaw0", yaw))).inverse() * p0f).x, -(Basis(Vector3.UP, float(_hd_stat.get("yaw0", yaw))).inverse() * p0f).z)) if p0f.length() > 1.0 else 0.0}
	hd_log.append(hd_last)
	if _hd_log_on:
		LogBatch.out("HARDDASH end %s: v0 %.0f along, left at %.0f, %.1f m in %.2f s, top %.0f m/s, propellant %.2f, the units %.0f hot at most, shed %d, planted %s" % [HardDash.NAMES[hd_k], _hd_v0, Vector3(vel.x, 0.0, vel.z).dot(_hd_dir),
			float(hd_last["dist"]), float(hd_last["t"]), float(hd_last["vmax"]), float(hd_last["prop"]), float(hd_last["heat"]), int(hd_last["shed"]), hd_planted])
		if hd_vert:
			LogBatch.out("HARDDASH vertical %s%s: %+.1f m (agl %.1f -> %.1f) reached in %.2f s from the press" % ["NOE " if hd_noe else "", HardDash.NAMES[hd_k],
				float(hd_last["dy"]), float(hd_last["agl0"]), agl, float(hd_last["t_reach"])])
		if hd_k == HardDash.K_JUMP:
			LogBatch.out("HARDDASH big jump: %.1f m along, apex %.1f m, %.2f s up, %.2f s down, %.2f s in the air, %.1f m/s down at the touch, planted %s, propellant %.2f" % [float(hd_last["dist"]), float(hd_last["apex"]), float(_hd_stat.get("t_up", -1.0)), float(_hd_stat.get("t_down", -1.0)), float(_hd_stat.get("t_air", -1.0)), float(hd_last["land_v"]), hd_planted, float(hd_last["prop"])])
		if _hd_hb:
			LogBatch.out("HARDDASH hard burn: %.0f m back from where the flight would have gone, %+.0f m over the ground along the flight, left at %.1f m/s along it, propellant %.2f, G %.0f at the kick, %.0f g sustained" % [float(hd_last["dist"]), -float(hd_last["ground"]), -float(hd_last["v_end"]), float(hd_last["prop"]), float(hd_last["g"]), HardDash.HB_A * _hd_thr / 9.81])
	_hd_hb = false
	_hd_ffb = false
	hd_plunge = false
	_hd_pl_brace = false


## Knocked down or pinned mid-dash: it's over (the cooldown still runs).
func _hd_abort() -> void:
	_hd_q = -1
	hd_plunge = false
	_hd_pl_brace = false
	if wl_t >= 0.0:
		_wl_off("thrown")
	_wl_sw_t = -1.0
	_hd_kick = false
	_wl_over = Vector3.ZERO
	_hd_hb = false
	if hd_phase == HardDash.PHASE_NONE:
		return
	_jet_off(0.2)
	hd_phase = HardDash.PHASE_NONE
	hd_cd = HardDash.COOLDOWN
	hop_crouch = 0.0
	skidding = false


# --- THE LATCH (HardDash.LATCH_*, docs/hard_dash.md) ---

static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z).normalized()


## A level hard dash under way that could latch this step (main.gd / _ground_contact ask before they look at anything).
func wl_ready() -> bool:
	return wl_t < 0.0 and _wl_cool <= 0.0 and not hd_vert and (hd_phase == HardDash.PHASE_BURN or hd_phase == HardDash.PHASE_BRAKE) and alive and phase == "mech"


## The dash has met a surface: at a point of it `at` (level with the feet), facing `n`. Latches and returns true if it's roughly
## square on and going hard enough (false: the surface's usual consequences). `top`: its top (world y, INF not known). On a
## Fort-class, `fort`, and which part of it (FortClass.latch_point).
func wall_latch(at: Vector3, n: Vector3, top: float, what: String, fort = null, seg := 0, s := 0.0) -> bool:
	var hv := Vector3(vel.x, 0.0, vel.z)
	var sp := hv.length()
	var nh := _flat(n)
	if not wl_ready() or sp < HardDash.LATCH_MIN_V or n.y > 0.7 or n.y < -0.5 or nh == Vector3.ZERO:
		return false
	var sq := -hv.dot(nh) / sp
	if sq < HardDash.LATCH_SQUARE:
		if _hd_log_on:
			LogBatch.out("LATCH no: %s %.0f deg off square, a scrape" % [what, rad_to_deg(acos(clampf(sq, 0.0, 1.0)))])
		return false
	_wl_legs = hd_skim
	grounded = false  # (first: _hd_end's plant, if it was one, is over)
	hd_planted = false
	_hd_end()
	wl_t = HardDash.LATCH_T
	wl_n = n.normalized()
	wl_in = hv / sp
	wl_top = top
	wl_count += 1
	_wl_pos = at + wl_n * HardDash.LATCH_OFF
	wl_fort = fort
	if fort != null:
		var fb: Basis = fort.transform.basis.orthonormalized()
		_wl_seg = seg
		_wl_s = s
		_wl_rel = fb.inverse() * (_wl_pos - fort.latch_point(seg, s))
		_wl_nl = fb.inverse() * wl_n
	vel = Vector3.ZERO
	_wl_vel = Vector3.ZERO
	boosting = false
	skidding = false
	hop_crouch = 0.6  # (the seat dips with the knees)
	throttle = 0.25
	thrust_local = Vector3.ZERO
	kick(1, 1.0)
	jolt.emit(1.8)
	g_move = 1.0
	g_move_side = 0.0
	g_event.emit(clampf(sp / 0.12 / 9.81, 15.0, 60.0))
	var cp = Game.weapons.cockpit if Game.weapons != null else null
	if cp != null:
		var hb := Basis(Vector3.UP, yaw).inverse() * wl_in
		cp.head_vel += Vector3(hb.x * 1.8, -0.5, hb.z * 1.8) * float(Game.settings.get("shake", 1.0))  # (thrown on the way it was going, into the straps)
	if Game.sfx:
		Game.sfx.play("g_slam_hit", 4.0, 0.05, 0.0, 0.8)
		Game.sfx.play("crest_clang", 0.0, 0.1)
		_stomp(3.0)
	if Game.gore != null:
		var cn := _wl_pos - wl_n * HardDash.LATCH_OFF + Vector3(0.0, 7.0, 0.0)
		for i in 18:
			Game.gore.spark(cn + Vector3(randf_range(-3, 3), randf_range(-4, 4), randf_range(-3, 3)), wl_n * randf_range(4, 18) + Vector3(randf_range(-10, 10), randf_range(-2, 10), randf_range(-10, 10)))
	if latched > 0 and randf() < HardDash.SHED_PLANT:
		shook.emit(1)
	if _hd_log_on:
		LogBatch.out("LATCH on %s at %s: %.0f m/s, %.0f deg off square, normal %s, top %.1f, %s" % [what, pos.round(), sp, rad_to_deg(acos(clampf(sq, 0.0, 1.0))), wl_n.snapped(Vector3.ONE * 0.01), top, "NOE" if noe else ("hover" if hover else ("legs" if _wl_legs else "units"))])
		wl_log.append({"ev": "latch", "what": what, "v": sp, "sq": sq, "y": pos.y, "top": top})
	return true


## This step's terrain contact, if the dash has run into a face (a heightmap slope steeper than HardDash.LATCH_SLOPE_NY).
func _wl_terrain() -> bool:
	if not wl_ready() or Terrain.interior != null or SeawallSite.tunnel_at(pos.x, pos.z, pos.y) > -INF or DriftCavern.floor_at(pos.x, pos.z, pos.y) > -INF or Terrain.water_depth(pos.x, pos.z) > 0.5:
		return false
	var n := Terrain.normal(pos.x, pos.z)
	if n.y >= HardDash.LATCH_SLOPE_NY:
		return false
	var nh := _flat(n)
	var top := pos.y
	for i in range(1, 12):
		top = maxf(top, Terrain.height(pos.x - nh.x * 14.0 * i, pos.z - nh.z * 14.0 * i))
	return wall_latch(Vector3(pos.x, ground_h, pos.z), n, top, "terrain")


## What the model and the network draw: the surface's normal while it's braced (through the kick-off's wind-up too), else ZERO.
func brace_normal() -> Vector3:
	return wl_n if wl_t >= 0.0 or (_hd_kick and hd_phase == HardDash.PHASE_WIND) else Vector3.ZERO


## A step braced on the surface: held there (a Fort-class's point carries it), the hull turning as ever, the units cooling, a
## fresh key kicks off. The way the machine's hit, knocked or thrown ends it through the routes they already go by (_hd_abort).
func _wl_step(dt: float) -> void:
	if not formation.is_empty() or haf or jump_lost:
		_wl_off("taken")
		return
	if vel.distance_to(_wl_vel) > 12.0:
		_wl_off("thrown")  # (a blow's shove, which only adds to vel: it goes with it)
		return
	var target := _wl_pos
	var v_at := Vector3.ZERO
	if wl_fort != null:
		if not is_instance_valid(wl_fort) or wl_fort.dead or wl_fort.submerged:
			_wl_off("its Fort-class is gone")
			return
		var fb: Basis = wl_fort.transform.basis.orthonormalized()
		target = wl_fort.latch_point(_wl_seg, _wl_s) + fb * _wl_rel
		wl_n = (fb * _wl_nl).normalized()
		v_at = (target - _wl_pos) / dt
		_wl_pos = target
	pos = pos.lerp(target, 1.0 - exp(-30.0 * dt))
	vel = v_at
	_wl_vel = vel
	ground_h = Terrain.ground_surface(pos) if noe else Terrain.ground(pos)
	agl = pos.y - ground_h
	grounded = false
	boosting = false
	throttle = 0.25
	thrust_local = Vector3.ZERO
	heat = clampf(heat - mv_cool * dt, 0.0, 100.0)
	if overheated and heat <= HEAT_UNLOCK:
		overheated = false
	accel = Vector3.ZERO
	_prev_vel = vel
	var turn := (mv_noe_turn if noe else mv_ground_turn) * _load_agility()
	var diff := wrapf(yaw_target - yaw, -PI, PI)
	yaw_rate = move_toward(yaw_rate, clampf(diff * 3.5, -turn, turn), turn * 3.0 * dt)
	yaw += yaw_rate * dt
	yaw_target = yaw + wrapf(diff - yaw_rate * dt, -PI, PI)
	# The keys: the same edges as the dash's (_hd_input), so a W held from before isn't fresh.
	var fwd_in := _axis("back", "fwd", "w")
	var side_in := _axis("left", "right", "d")
	var jump := _held("jump", "jump")
	var descend := _held("descend", "descend")
	var cur := Vector2i(int(signf(fwd_in)) if absf(fwd_in) > 0.5 else 0, int(signf(side_in)) if absf(side_in) > 0.5 else 0)
	var fresh := Vector2i(cur.x if cur.x != _hd_prev.x else 0, cur.y if cur.y != _hd_prev.y else 0)
	var up_now := 1 if jump and not descend else (-1 if descend and not jump else 0)
	var fresh_up := up_now > 0 and _hd_prev_v <= 0
	_hd_prev = cur
	_hd_prev_v = up_now
	_dodge_held = _held("dodge", "dodge")
	_jump_held = jump
	_alt_jump = false
	if fresh.y != 0:
		_wl_key(HardDash.K_LEFT if fresh.y < 0 else HardDash.K_RIGHT)
	elif fresh.x != 0:
		_wl_key(HardDash.K_FWD if fresh.x > 0 else HardDash.K_BACK)
	elif fresh_up and Terrain.interior == null:
		_wl_kick(HardDash.K_UP, Vector3.ZERO, "up (Space)")
	if wl_t < 0.0:
		return
	wl_t -= dt
	if wl_t < 0.0:
		_wl_off("no key")


## The way-key k (HardDash.K_FWD .. K_RIGHT), one rule for every facing, by where the hull's facing now: the key pointing most nearly
## AWAY from the surface goes straight off it, the way it came; the one opposite, INTO it, up and over; the other two, ALONG it,
## 45 degrees from its normal that way. An oblique arrival goes by the nearest of the four.
func _wl_key(k: int) -> void:
	var nh := _flat(wl_n)
	var away := _wl_away(nh)
	if k == away:
		_wl_kick(k, -wl_in, "straight off")
	elif k == (away ^ 1):
		if Terrain.interior == null:
			_wl_kick(HardDash.K_UP, Vector3.ZERO, "up (into it)")
	else:
		var t := HardDash.dir_of(k, yaw)
		t -= nh * t.dot(nh)
		_wl_kick(k, (nh + t.normalized()).normalized(), "45 along it")


## The way-key pointing most nearly away from the surface. (K_* in order forward, back, left, right: k ^ 1 is its opposite.)
func _wl_away(nh: Vector3) -> int:
	var away := 0
	var best := -2.0
	for k in 4:
		var dd := HardDash.dir_of(k, yaw).dot(nh)
		if dd > best:
			best = dd
			away = k
	return away


func _wl_kick(k: int, dir: Vector3, role := "") -> void:
	if not _hd_can():
		hd_refused += 1
		if _hd_log_on:
			LogBatch.out("LATCH refused %s: overheated %s propellant %.1f units cut %s" % [HardDash.NAMES[k], overheated, propellant, units_cut])
			wl_log.append({"ev": "refused", "k": k})
		_wl_off("refused")
		return
	wl_t = -1.0
	wl_fort = null
	hop_crouch = 0.0
	_wl_cool = HardDash.LATCH_COOL
	vel = Vector3.ZERO
	_hd_kick = true
	_hd_kick_dir = dir
	var dist: float = HardDash.VERT_DIST
	if k == HardDash.K_UP:
		_wl_over = -_flat(wl_n)
		if wl_top < INF:
			dist = clampf(wl_top + HardDash.LATCH_CLEAR - pos.y, 30.0, 260.0)
			_wl_over_y = wl_top + 3.0
		else:
			_wl_over_y = pos.y + dist * 0.8
	# Faced with the wall, the view comes round to the way it's leaving as the dash fires (not up and over; backed or side-on it can
	# already see). Added to the hull's heading and to what the mouse is steering it to alike, so the mouse carries on through it.
	var faced := _wl_away(_flat(wl_n)) == HardDash.K_BACK
	if faced and dir != Vector3.ZERO:
		_wl_sw_a = wrapf(atan2(-dir.x, -dir.z) - yaw, -PI, PI)
		_wl_sw_len = HardDash.LATCH_SWING_T if absf(_wl_sw_a) < 2.4 else HardDash.LATCH_SWING_BACK_T
		_wl_sw_t = 0.0
	_hd_start(k, dist)
	if _hd_log_on:
		var nh := _flat(wl_n)
		var ang := rad_to_deg(dir.angle_to(nh)) if dir != Vector3.ZERO else 0.0
		LogBatch.out("LATCH kick-off %s (%s, %s): %s%s" % [HardDash.NAMES[k], role, "faced with it" if faced else "not faced with it", "up %.0f m to over the top %.1f" % [dist, wl_top] if k == HardDash.K_UP else "%.0f deg off the normal, %.2f along the way it came" % [ang, dir.dot(wl_in)], ", the view swinging %.0f deg" % rad_to_deg(_wl_sw_a) if _wl_sw_t >= 0.0 else ""])
		wl_log.append({"ev": "kick", "k": k, "ang": ang, "in": dir.dot(wl_in), "y": pos.y, "top": wl_top, "dist": dist, "role": role, "faced": faced})


## The view's swing, a step (1 - cos, as the rotation burn's): over the heading and the mouse's target alike, so nothing is fought.
func _wl_swing(dt: float) -> void:
	var f0 := _wl_sw_t / _wl_sw_len
	_wl_sw_t += dt
	var f := clampf(_wl_sw_t / _wl_sw_len, 0.0, 1.0)
	var d := _wl_sw_a * (cos(PI * f0) - cos(PI * f)) * 0.5
	yaw += d
	yaw_target += d
	if f >= 1.0:
		_wl_sw_t = -1.0
		if _hd_log_on:
			LogBatch.out("LATCH swing done: hull heading now %.0f deg" % rad_to_deg(wrapf(yaw, -PI, PI)))


## Off the surface with no kick: the legs come off, no push, no fuel. NOE flies on, jump mode hovers where it is, off the units
## or the legs it drops (the Developer 2026-11-09: "the legs just come off and you either hover or drop to the ground").
func _wl_off(why: String) -> void:
	wl_t = -1.0
	wl_fort = null
	hop_crouch = 0.0
	_wl_cool = HardDash.LATCH_COOL
	if why != "thrown":
		if noe:
			noe_agl = clampf(pos.y - ground_ahead(), 3.0, 1500.0)
			_still_t = -1.5  # (time to get going again: not NOE's stopped-low rule the moment the feet come off)
			_slow_t = -1.5
		elif hover:
			hover_alt = clampf(agl, HOVER_HEIGHT, 1500.0) if hover_assist else pos.y
			landing = false
			catching = false
		else:
			jets_lit = false
			_ajet = 0.0
			_leg_air = _wl_legs  # (off the legs: the weight of a jump; off the units: they idle, 1 g, Space relights them)
	if _hd_log_on:
		LogBatch.out("LATCH off (%s): %s at %s agl %.1f" % [why, "NOE" if noe else ("hover" if hover else "drops"), pos.round(), agl])
		wl_log.append({"ev": "off", "why": why, "hover": hover, "noe": noe, "y": pos.y})


## A wingmate's footfalls (the Developer 2026-11-13: "add them to wingmates", the player's mech_step stomps): a
## Wingman's / RemotePilot's machine on its legs, each new heel strike of its MechModel (footfalls) a stomp at its
## distance, louder with its speed as the player's own (cockpit.gd). Off screen the model isn't posed (no heel strikes
## counted), so the ground it covers counts too: a stomp each MechModel.step_len metres since the last one.
## mate._falls_heard / mate._step_m are its own; dt the frame.
const MATE_STEP_RANGE := 400.0  # m: further, no stomp
static func mate_steps(mate, dt: float) -> void:
	var m: MechModel = mate.model
	if m == null:
		return
	var n := m.footfalls
	var struck: bool = n != mate._falls_heard
	mate._falls_heard = n
	var hs := Vector2(mate.vel.x, mate.vel.z).length()
	if not m.grounded or not mate.alive or mate.phase != "mech" or hs < 0.5:
		mate._step_m = 0.0
		return
	mate._step_m += hs * dt
	if not struck and mate._step_m < m.step_len * 1.15:  # (on screen the heel strikes come first: the feet and the stomp in step)
		return
	mate._step_m = 0.0
	if Game.sfx != null and Game.player != null:
		var d: float = Game.player.pos.distance_to(mate.pos)
		if d < MATE_STEP_RANGE:
			Game.sfx.play("mech_step", 0.0 + clampf(hs / 40.0, 0.0, 1.0) * 3.0, 0.08, d)


## A heavy foot on the ground: the stomp from the walk cycle, louder.
func _stomp(db: float) -> void:
	if Game.sfx:
		Game.sfx.play("mech_step", db, 0.08)


## C C: the jump units cut in the air: falls like a legs-only jump, no hover or landing burn.
const CUT_TAP := 0.35  # s between the two presses
var _c_tap_t := -100.0
var units_cut := false  # (the units cut by C C, until they're lit again or it's down: HUD, tests)
var retro_burn := false  # (C again in that fall: the units relit, diving on C held: retro_relight; HUD, tests)
var _cut_c_up := false  # (C let go since the cut: the next press is the retro-burn's)
## (tests: the last retro-burn: "n" burns, "v0" the fall's speed as it lit, "max_down" the fastest down on it,
## "prop" propellant spent on it (0-100), "heat" the hottest the units got, "land" the touch-down's m/s (-1: not yet))
var retro_stats := {}
func cut_units() -> void:
	if noe:
		set_noe(false)
	if hover:
		set_hover(false)
	landing = false
	catching = false
	boosting = false
	jets_lit = false
	_leg_air = true
	_ign_t = -1.0
	_vcmd = 0
	_brake_t = 0.0
	_ajet = 0.0
	units_cut = true
	retro_burn = false
	_cut_c_up = false
	jolt.emit(0.35)
	units_event.emit("cut")
	LogBatch.out("UNITS CUT at %.0f m (AGL)" % agl)


## C again in the C C fall (the Developer 2026-10-19, playtest note #12: "pressing C again should reignite and
## retroburn to boost downwards"): the units relight swung to fire UP, driving the machine down: RETRO-BURN, held
## on C as jump mode's own C dive (DIVE_PUSH on top of gravity to DIVE_MAX, flared off the ground so the legs
## take it). It runs on the units' ordinary thrust (V_BURN for the work, no heat: only Shift's boost costs the
## boost burn and heats them; the Developer: "only SHIFT actions cost burn"), so the dead drop stays the free,
## dangerous way down and the burn the safe, fuelled one. Let go, the units brake you to a stop as ever. Dry
## tanks: nothing lights (avail 0), it falls on.
func retro_relight() -> void:
	units_cut = false
	if propellant <= 0.0:
		units_cut = true  # (nothing to light them with)
		return
	jets_lit = true
	_leg_air = false
	_ign_t = -1.0
	_brake_t = 0.0
	_ajet = minf(_ajet, 0.0)
	retro_burn = true
	retro_stats = {"n": int(retro_stats.get("n", 0)) + 1, "v0": -vel.y, "max_down": -vel.y, "prop": 0.0, "p0": propellant, "heat": heat, "land": -1.0}
	kick(0, 1.0)  # (the roar and the flame as they catch)
	jolt.emit(0.7)
	_shed(SHED_STEP)  # (the kick of the relight can jar a clinger loose, as any ignition)
	units_event.emit("retro")
	LogBatch.out("RETRO-BURN at %.0f m (AGL), falling %.1f m/s" % [agl, -vel.y])


## Out of NOE on the pilot's own Ctrl, in the air: straight into jump mode with the TERRAIN ASSIST on, holding the height it
## had over the ground (the Developer 2026-11-18: "when swapping from NOE to jump mode, have terrain assist (x) be on by
## default so the player doesnt slam into the ground with no inputs, for seamless flight transitions"). On the ground, or with
## the units gone or dry, as set_noe(false). Scripted callers and autopilots keep set_noe(false): the units idle.
func leave_noe_to_assist() -> void:
	var h := agl
	set_noe(false)
	if noe or grounded or haf:
		return
	set_hover(true, Game.auto_assist)  # (AUTO TERRAIN FOLLOW off: the height it brakes at is held, as Space-Space)
	if hover and hover_assist:
		hover_alt = clampf(h, HOVER_HEIGHT, 1500.0)  # (this height, no drop & catch)


func set_noe(on: bool) -> void:
	if on == noe or not alive or hd_phase != HardDash.PHASE_NONE or (on and (jump_lost or phase != "mech")):
		return  # (a hard dash under way: committed, Ctrl waits till it's over)
	if on and propellant <= 0.0:
		return  # (dry tanks: no NOE, as no jump mode. Its shove forward came free each time, so Ctrl spammed on empty kept speeding up: the players' Discord 2026-12-30)
	noe = on
	hover = false
	if not on and haf:
		_end_haf("off")  # Ctrl in HAF: upright on the units, hundreds of metres up
	if noe:
		if grounded:
			vel.y = maxf(vel.y, 9.0)
			grounded = false
		var nf := flat_forward()  # (THE PUSHES DON'T STACK: Ctrl spammed, the shove only ever up to NOE's own cruise)
		vel += nf * push_room(sqrt(mv_noe_thrust / noe_drag()), Vector3(vel.x, 0.0, vel.z).dot(nf), 12.0)
		noe_agl = clampf(maxf(agl, 6.0), 3.0, 60.0)
		cruise = maxf(cruise, 0.5)
		_still_t = -1.5  # (time to get going, as off a wall latch: from a slow hover it was dropped back to jump mode in NOE_SLOW_T, a player's report 2026-12-27, NDIV-8X)
		_slow_t = -1.5
		jolt.emit(0.5)
	else:
		jolt.emit(0.7)  # violent flare back upright
		jets_lit = not grounded  # on the units (idling: X or Space to hold it up)
		_leg_air = false
		_vcmd = 0
		_ajet = G * 0.5
	stance_changed.emit(noe)


func _axis(neg: String, posi: String, key: String) -> float:
	if auto.has(key):
		return float(auto[key])
	if not input_enabled:
		return 0.0
	return Input.get_action_strength(posi) - Input.get_action_strength(neg)


func _held(action: String, key: String) -> bool:
	if auto.has(key):
		return bool(auto[key])
	if not input_enabled or not Input.is_action_pressed(action):
		return false
	if (action == "boost" or action == "dodge") and not keys_down(action) and not PadInput.holds(action) and not _vr_holds(action):
		# (the Developer 2026-10-15, BOOST DBG: after an overheat the "boost" action stayed pressed with
		# Shift up (Godot missed the action's release, not the key's): boost back on by itself as soon
		# as it cooled. The action is believed only while a key bound to it is really down.)
		# ("dodge" too, a player's report 2026-12-30, NDIV-9W: left stuck, W / A / S / D alone dash till the units overheat.)
		Input.action_release(action)
		return false
	return true


## Whether the VR controllers hold action (VrRig._act presses it with no key and no event behind it).
static func _vr_holds(action: String) -> bool:
	return VrRig.me != null and bool(VrRig.me._held.get(StringName(action), false))


## Whether any key bound to action is physically down now (InputMap's key events).
static func keys_down(action: String) -> bool:
	for ev in InputMap.action_get_events(action):
		if ev is InputEventKey:
			var k := ev as InputEventKey
			if (k.physical_keycode != KEY_NONE and Input.is_physical_key_pressed(k.physical_keycode)) 					or (k.keycode != KEY_NONE and Input.is_key_pressed(k.keycode)):
				return true
		elif ev is InputEventMouseButton:
			if Input.is_mouse_button_pressed((ev as InputEventMouseButton).button_index):
				return true
		else:
			return true  # (a pad or anything else: take the action's word for it)
	return false


func step(dt: float) -> void:
	prev_pos = pos
	prev_basis = basis()
	_br_prev_turn = _br_turned if br_t >= 0.0 else 0.0
	pivot_w = move_toward(pivot_w, 0.0 if (downed or pinned or rise_t > 0.0 or not alive) else 1.0, dt * 2.0)
	if not alive:
		if phase == "mech" and (agl > 0.0 or vel != Vector3.ZERO):
			# The wreck: falls if it died in the air, and comes to rest where it lands (it
			# doesn't freeze in mid-air, or carry its last speed on in others' extrapolation).
			_lie_physics(dt)
			if grounded:
				vel = Vector3.ZERO
		return
	if phase == "pod":
		_pod_step(dt)
		return
	if phase == "foot":
		if carried_by != null:
			_foot_carried(dt)
		elif scooter != null:
			scooter.step(self, dt)
		elif ride_unit >= 0:
			_ride_step(dt)
		elif car != null:
			_car_step(dt)
		else:
			_foot_step(dt)
		return
	if downed:
		_down_step(dt)
		return
	pin_grace = maxf(pin_grace - dt, 0.0)
	_dimp_t = maxf(_dimp_t - dt, 0.0)
	if pinned or rise_t > 0.0:
		_pin_step(dt)
		return
	_leg_tanks(dt)
	if haul:
		SupportCarry.ride(self, dt)  # (THE SUPPORT CARRY: held between wingmen, going where they go: scripts/support_carry.gd)
		return
	if tumble_t > 0.0:
		_tumble_step(dt)
		return
	if wl_t >= 0.0:
		_wl_step(dt)
		return
	if absf(pitch) > 0.001:
		pitch = move_toward(pitch, 0.0, dt * 1.2)  # (out of a tumble: the hull levels its pitch again)
	if auto.has("noe") and bool(auto["noe"]) != noe:
		set_noe(bool(auto["noe"]))
	if auto.get("haf_press", false):
		auto.erase("haf_press")  # (an autopilot's H: one press, not held)
		toggle_haf()
	if haf and (not noe or jump_lost or not haf_allowed):
		_end_haf("revoked" if not haf_allowed else "off")
	if auto.has("assist"):
		assist = bool(auto["assist"])
	if auto.has("turn"):
		yaw_target = yaw + float(auto["turn"])
	_blade_was = blade_cursor  # (LMB let go: the cut goes where it was aimed, the view swings back to the hull's)
	if not blade_cursor:  # (LMB let go: the cut has its aim latched; the cursor drifts back to the middle)
		blade_yaw = move_toward(blade_yaw, 0.0, dt * 2.5)
		blade_pitch = move_toward(blade_pitch, 0.0, dt * 2.5)
	if not Input.is_action_pressed("freelook") and not downed and formation.is_empty():
		free_yaw = move_toward(free_yaw, 0.0, dt * 4.0)
	var fwd_in := _axis("back", "fwd", "w")
	var side_in := _axis("left", "right", "d")
	var roll_in := _axis("roll_right", "roll_left", "roll")  # Q rolls left, E rolls right
	var jump := _held("jump", "jump")
	var descend := _held("descend", "descend")
	# Space climbs (an autopilot may also hold "climb"). Left Alt is the dodge: dash / jink / hop.
	var climb_key := jump or bool(auto.get("climb", false))
	var dodge := _held("dodge", "dodge")
	# Autopilots written before Alt took the dodge use "jump" + a direction for the dash and jink.
	var legacy_dodge := not auto.is_empty() and not auto.has("dodge")
	var dodge_press := (dodge and not _dodge_held) or (legacy_dodge and jump and not _jump_held)
	var dodge_by_jump := legacy_dodge and jump and not _jump_held and not (dodge and not _dodge_held)
	var space_fresh := jump and not _jump_held and not dodge and not legacy_dodge  # (a fresh plain Space: breaks off the big jump)
	_dodge_held = dodge
	# Alt + Space / Alt + C is the VERTICAL HARD DASH (_hd_input): with Alt down, Space and C are the dash's alone: no
	# jump, no climb or descent, no double tap (Space Space, C C) counted from them. Plain Space / C as ever.
	var alt_vert := dodge and not haf
	var up_in := (1 if jump and not descend else (-1 if descend and not jump else 0))
	_alt_jump = alt_vert and jump
	if alt_vert:
		jump = false
		descend = false
		climb_key = bool(auto.get("climb", false))
	# Boost is HOLD only: re-read from the key every step, nothing latches it.
	boosting = _held("boost", "boost") and not overheated and propellant > 0.0 and not (tsa_low and noe)  # (a TSA's NOE has no boost)
	if not formation.is_empty():
		# Formation lock: the pilot's flight inputs are ignored (Formation breaks the lock on a
		# sustained one); the lock flies the machine below.
		fwd_in = 0.0
		side_in = 0.0
		roll_in = 0.0
		jump = false
		descend = false
		climb_key = false
		dodge_press = false
		boosting = false
	# C twice quickly in the air: the units cut (the Developer 2026-10-15): no hover, no assist, no
	# landing burn: a dead drop from wherever it is, landing as hard as the fall (_land: hurt past
	# LAND_SAFE). Off the legs from then on (_leg_air): Space relights the units as after a jump.
	if input_enabled and Input.is_action_just_pressed("descend") and not alt_vert:
		var now := Time.get_ticks_msec() / 1000.0
		if units_cut and _cut_c_up and not grounded and not jump_lost:
			retro_relight()  # (C again in the fall: the units relit, burning down: RETRO-BURN)
			now = -100.0
		elif now - _c_tap_t < CUT_TAP and not grounded and (hover or noe or jets_lit):
			cut_units()
			now = -100.0
		_c_tap_t = now
	# Space twice quickly, already flying: the vertical hard dash up, 50 m. Both presses in the air, so the legs'
	# Space Space (a jump, then the units lit) never counts; not with Alt down, not in HAF (no dash there).
	var space_dash := false
	if input_enabled and Input.is_action_just_pressed("jump") and not alt_vert:
		var now_s := Time.get_ticks_msec() / 1000.0
		if not grounded and (hover or noe or jets_lit) and not haf and formation.is_empty() and not Game.jump_style_ff:  # (not in the Forefront style: Alt + Space)
			space_dash = now_s - _space_tap_t < CUT_TAP
			_space_tap_t = -100.0 if space_dash else now_s
		else:
			_space_tap_t = -100.0
	if units_cut:
		# The units dead: C does nothing until it's let go and pressed again (the retro-burn); held on from the
		# double tap it mustn't dive, then retro-brake, on units that are off (it did, unseen: no plume).
		_cut_c_up = _cut_c_up or not descend
		descend = false
	if jump_lost:
		# No jump units, no power: the machine sags and drops wherever it is.
		if noe:
			noe = false
			stance_changed.emit(false)
		hover = false
		boosting = false
		jump = false
		descend = false
		fwd_in = 0.0
		side_in = 0.0
		roll_in = 0.0
		climb_key = false
		dodge_press = false
	_dodge_cd = maxf(_dodge_cd - dt, 0.0)
	_dash_cd = maxf(_dash_cd - dt, 0.0)
	_step_cd = maxf(_step_cd - dt, 0.0)
	_pivot_cd = maxf(_pivot_cd - dt, 0.0)
	_spin_cd = maxf(_spin_cd - dt, 0.0)
	servo.step(self, dt)
	_jink_t += dt
	_noe_cd = maxf(_noe_cd - dt, 0.0)
	var side_raw := side_in  # (before the chord's lock: a tap of A / D is told from it)
	if not noe or haf or not formation.is_empty():
		_noe_moves_off()
	_qe_keys(roll_in)
	_chord_keys(dt, side_in)
	_late_sword_spin()
	if _slash_buf >= 0.0:
		_slash_step(dt)
	_barrel_taps()
	# The chord's keys don't also roll, strafe or hop: each is ignored until it's let go (Q and E
	# both, for the spin: letting go of one with the other still down mustn't roll).
	_lock_roll = _lock_roll and (_q_key or _e_key)
	_lock_side = _lock_side and absf(side_in) > 0.5
	if _lock_roll:
		roll_in = 0.0
	if _lock_side:
		side_in = 0.0
	stance = move_toward(stance, 1.0 if noe else 0.0, dt / 0.35)
	if not noe:
		_roll_v = 0.0

	# The mech turns toward the commanded heading at its own (slow) pace.
	var turn := (HAF_TURN if haf else (mv_noe_turn * (1.0 + BANK_YAW * _bank_k()) if noe else mv_ground_turn)) * (0.55 if one_jump_lost() else 1.0) * _load_agility()
	# Angular momentum: the hull eases into a turn and out of it rather than snapping.
	if pivot_t >= 0.0:
		_pivot_step(dt)  # the rotation burn turns the hull, not the mouse
	else:
		var diff := wrapf(yaw_target - yaw, -PI, PI)
		var want_rate := clampf(diff * 3.5, -turn, turn)
		yaw_rate = move_toward(yaw_rate, want_rate, turn * 3.0 * dt)
		yaw += yaw_rate * dt
		yaw_target = yaw + wrapf(diff - yaw_rate * dt, -PI, PI)
	if _wl_sw_t >= 0.0:
		_wl_swing(dt)

	var a := Vector3(0.0, -G, 0.0)
	var burn := 0.0
	throttle = 0.0
	var hvel := Vector3(vel.x, 0.0, vel.z)
	var ff := flat_forward()
	var fr := flat_right()
	hd_cd = maxf(hd_cd - dt, 0.0)
	_wl_cool = maxf(_wl_cool - dt, 0.0)
	if hd_phase != HardDash.PHASE_NONE and (haf or not formation.is_empty() or jump_lost or noe != hd_noe):
		_hd_abort()  # (HAF, the formation lock or the units gone took the machine: it's over)
	if space_fresh and formation.is_empty() and _hd_jump_breakable() and _hd_jump_room():
		_hd_jump_break("Space")  # (no dash: jump mode at this height)
		_hd_end()
	var hd_go := _hd_input(dodge, dodge_press and not dodge_by_jump, fwd_in, side_in, up_in if formation.is_empty() and not jump_lost else 0)
	if hd_go == HardDash.K_UP and grounded and not hover and not noe:
		_hd_lean = Vector2(fwd_in, side_in)
		_hd_start(HardDash.K_JUMP)  # (on the legs Alt + Space is THE BIG JUMP, 2026-11-11)
	elif HardDash.is_vert(hd_go):
		_hd_start(hd_go, HardDash.VERT_DIST_NOE if noe else HardDash.VERT_DIST)
	elif hd_go >= 0:
		# (THE SOFT LOCK, SwordCqb: Alt + W with the lock of a chambered blade or a knife held ready on something: the dash at it)
		_hd_lock_req = Game.sword.lock_dash() if hd_go == HardDash.K_FWD and not noe and Game.sword != null and (Game.sword.drawn or Game.sword.knife.hand >= 0) else {}
		_hd_start(hd_go)
		_hd_lock_req = {}
	elif space_dash:
		_hd_start(HardDash.K_UP, HardDash.SPACE_DIST)
	else:
		_hd_queue_step(get_physics_process_delta_time())
	if noe and propellant <= 0.0 and hd_phase == HardDash.PHASE_NONE:
		# (dry tanks: out of NOE (and HAF), the units out, down onto the legs, as jump mode drops; NOE flew on at 0 %, the Developer
		# 2026-11-20: "I was at 0% fuel but still flying")
		set_noe(false)
		units_cut = true
		LogBatch.out("PROPELLANT DRY at %.0f m AGL: out of NOE, the units out" % agl)

	if noe_ride and (not noe or haf or not formation.is_empty()):
		noe_ride = false
	if noe and not haf and not formation.is_empty():
		a += _formation_flight(dt)
		throttle = clampf(0.35 + Vector2(vel.x, vel.z).length() / 220.0 * 0.65, 0.0, 1.0)
		burn = NOE_BURN + NOE_BOOST_BURN * 0.5 * clampf(Vector2(vel.x, vel.z).length() / 150.0 - 0.7, 0.0, 1.0)
	elif noe and haf:
		if not formation.is_empty():
			yaw_target = float(formation.get("track", formation["yaw"]))  # HAF in formation: a track into the slot, the lead's height
			haf_alt = clampf(float(formation["y"]) - ground_h, HAF_MIN_AGL, 2500.0)
		a += _haf_flight(dt, fwd_in, climb_key, descend)
		throttle = clampf(0.75 + (0.35 if boosting else 0.0), 0.0, 1.1)
		burn = HAF_BURN + (0.25 if boosting else 0.0)
	elif noe:
		var b := basis()
		var fwd3 := -b.z
		var up3 := b.y
		var thrust := (mv_noe_thrust * maxf(maxf(fwd_in, 0.0), cruise) + (mv_noe_boost if boosting else 0.0)) * thrust_factor()
		var ride := _noe_ride_dir(fwd_in, hvel, ff)
		a += (fwd3 if ride == Vector3.ZERO else ride) * thrust
		if fwd_in < 0.0 and blast == 0:
			a -= vel.normalized() * mv_noe_brake * -fwd_in
		if blast == 0:
			a += fr * side_in * mv_noe_lateral
		if Game.aero_trial:
			# (THE AIR DRAG TRIAL: free to slide when the carve below is, and not mid-spin)
			a -= _aero_drag(fr, absf(side_in) < 0.1 and _slide_t <= 0.0 and blast == 0 and pivot_t < 0.0, thrust)
		else:
			a -= (vel * vel.length() * mv_noe_drag).limit_length(maxf(NOE_DRAG_MAX, thrust))  # (never under the thrust: else boost has no top speed)
		# The jump units bend the flight path toward where the mech points (not while a kick or
		# a blast's slide is still being flown out).
		var lat := hvel - ff * hvel.dot(ff)
		if lat.length() > 0.01 and absf(side_in) < 0.1 and _slide_t <= 0.0 and blast == 0 and not (noe_ride and pivot_t >= 0.0):
			var carve := minf(lat.length(), mv_noe_carve * (1.0 + BANK_GRIP * _bank_k()) * dt)
			vel -= lat.normalized() * carve
			var along := hvel.dot(ff)
			var gain := carve * 0.75
			if hvel.length() > NOE_CARVE_FREE:
				# (past the cruise top speed never more than the turn itself: at small angles 0.75 of it is new speed, so a wiggled mouse flew past
				# the cap and kept gaining; a player, NDIV-7W. Slower than that, turns are as they were)
				gain = minf(gain, sqrt(maxf(hvel.length_squared() - pow(lat.length() - carve, 2.0), 0.0)) - absf(along))
			vel += ff * gain * (1.0 if along >= 0.0 else -1.0)
		var climb := climb_key
		a += _noe_moves(dt, side_raw, side_in, fwd_in, dodge, fr)
		if dodge_by_jump and absf(side_in) > 0.5 and _dodge_cd <= 0.0 and pivot_t < 0.0:
			# An old autopilot's jink ("jump" + a direction, from before Alt): the tapped kick.
			_dodge_cd = 0.7
			_noe_kick(1, signf(side_in))
			_jinking = true
		if not jump:
			_jinking = false
		if _jinking:
			climb = false  # (an old autopilot's held "jump" after a jink doesn't also climb)
		var hdv := hd_vert and hd_phase != HardDash.PHASE_NONE  # (the vertical dash flies the height: no Space / C)
		a += _noe_attitude(dt, roll_in, up3, climb and not hdv, descend and not hdv)
		throttle = clampf(0.35 + thrust / (mv_noe_thrust + mv_noe_boost) * 0.65, 0.0, 1.0)
		if blast != 0 or _kick_t > 0.0:
			throttle = 1.25  # a kick or a blast: the units flat out (the flame, the roar, and what others see)
		burn = NOE_BURN + (NOE_BOOST_BURN if boosting else 0.0)
		_noe_ref = sqrt(maxf(thrust, mv_noe_thrust) / noe_drag())  # (the top speed for the thrust: cruise ~155 m/s, boosting its own)
		if hd_phase != HardDash.PHASE_NONE:
			_hd_step(dt)  # (THE HARD DASH in NOE: the same move on top of the flight; NOE keeps its height and its turn)
			if hd_vert and (hd_phase == HardDash.PHASE_BURN or hd_phase == HardDash.PHASE_BRAKE):
				a.y = 0.0  # (the vertical one: the units hold the climb / dive it set, gravity and the assist taken up)
		_noe_overspeed(dt)
	elif hd_phase != HardDash.PHASE_NONE:
		# THE HARD DASH flies the machine (committed: no steering, no Space / C, no hop) till it's recovered.
		roll = move_toward(wrapf(roll, -PI, PI), 0.0, dt * 4.0)
		a.y += _hd_step(dt)
	else:
		# Upright. WALK, on the legs: W/S walk, A/D strafe, Shift skims, Space jumps, Q/E (or Alt +
		# A/D) hop aside; Space again mid-jump lights the units: JUMP MODE (hover), which holds
		# the height where it brakes; Space climbs, C comes down (to the ground: it lands). X
		# (from WALK, or in jump mode) is the TERRAIN ASSIST: a low hover over the ground ahead,
		# catching you on the way down if you're high; C held through it a second lands. Out of
		# NOE in the air the units idle and you fall at 1 g until Space or X.
		roll = move_toward(wrapf(roll, -PI, PI), 0.0, dt * 4.0)
		if hover and propellant <= 0.0:
			set_hover(false)
		var avail := thrust_factor() * (0.6 if overheated else 1.0) if propellant > 0.0 else 0.0
		# Q/E: on the ground a sidestep hop on the legs alone; in the air a jet jink.
		var step_in := -signf(roll_in) if absf(roll_in) > 0.5 and not _step_held else 0.0  # Q: left
		if step_in != 0.0 and tsa_low:
			step_in = 0.0  # (a TSA: no hop aside on its legs, no jet jink in the air)
			haf_event.emit("tsa_dash")
		# (Alt + A / D on the legs was the same hop till 2026-10-25: Alt + a way is the HARD DASH now, _hd_input)
		if step_in != 0.0 and _step_cd <= 0.0 and pivot_t < 0.0:
			var dir_side := fr * step_in
			if grounded and not hover:
				if not legless() and _wind < 0.0:
					_start_wind(HOP_WIND, dir_side)
			elif avail > 0.0:
				# (THE PUSHES DON'T STACK: up to one jink over jump mode's flat-out speed, Shift's)
				var jdv := dir_side * push_room((mv_ff_boost_top if Game.jump_style_ff else mv_hover_top) + mv_jink,
					Vector3(vel.x, 0.0, vel.z).dot(dir_side), mv_jink * avail)
				vel += jdv
				_jink_t = 0.0
				_jink_dv = jdv
				jolt.emit(0.8)
				_burn(0.4)  # the jet step
				_step_cd = 0.4
				kick(0, 1.0)
				jets_lit = true
				_leg_air = false
				_shed(SHED_STEP)
		_step_held = absf(roll_in) > 0.5
		# Space: tap on the ground jumps on the legs; a second press mid-jump lights the units.
		# Tapped, it settles into a hover (X on); held, it keeps climbing with the hover off.
		var press := jump and not _jump_held
		if not jump:
			_air_press = false
		# An old autopilot's "jump" + A / S / D on the units: the old jet dash that way (held past DASH_HOLD it
		# climbs after all). Alt + a way is the HARD DASH (_hd_input) since 2026-10-25.
		var dash_dir := fr * side_in + ff * minf(fwd_in, 0.0)
		if dodge_by_jump and not grounded and (hover or jets_lit) and _ign_t < 0.0 and dash_dir.length() > 0.5 and pivot_t < 0.0:
			if dodge_by_jump:
				press = false
				_air_press = true
				_dash_space = 0.0
			if _dash_cd <= 0.0 and avail > 0.0 and not tsa_low:  # (an old autopilot's jet dash: none on a TSA)
				var d := dash_dir.normalized()
				vel += d * (DASH_V * avail - Vector3(vel.x, 0.0, vel.z).dot(d))
				_dash_t = DASH_T
				_dash_cd = DASH_CD
				_burn(DASH_PROP)
				kick(0, 1.0)
				dash_count += 1
				jolt.emit(0.9)
				_shed(SHED_HARD)
		if _dash_space >= 0.0:
			_dash_space = _dash_space + dt if jump else -1.0
		var climb_ok := _dash_space < 0.0 or _dash_space > DASH_HOLD
		if _wind >= 0.0 and (not grounded or hover):
			_wind = -1.0  # off the ground some other way: no jump after all
			hop_crouch = 0.0
		if _wind_press and not grounded and _leg_air:
			press = true  # a quick double tap: the second press came during the wind-up
			_wind_press = false
		if grounded and not hover:
			_leg_air = false
			jets_lit = false
			_ign_t = -1.0
			if press and not legless():
				if _wind < 0.0:
					_start_wind(JUMP_WIND, Vector3.ZERO)
				elif _wind_dir == Vector3.ZERO:
					_wind_press = true
			if _wind >= 0.0:
				_wind -= dt
				if _wind < 0.0:
					_launch()
		elif press and avail > 0.0 and not grounded:
			_air_press = true
			if not hover and not _leg_air and _ign_t < 0.0:
				set_hover(true, false)  # Space with the units idling (out of NOE): JUMP MODE, held: a climb
			if _leg_air and not jets_lit:
				_ign_t = 0.0  # the units light: a roar and a kick in the back
				_step_cd = minf(_step_cd, 0.4)
				vel.y = maxf(vel.y, 0.0) + IGNITE_KICK
				_ajet = maxf(_ajet, G)
				kick(0, 1.0)
				jolt.emit(0.8)
				_shed(SHED_STEP)
			jets_lit = true
			_leg_air = false
		if _ign_t >= 0.0:
			_ign_t += dt
			if not jump or _ign_t > HOLD_T:
				_ign_t = -1.0
				set_hover(true, false)  # Space-Space: JUMP MODE, no assist (a tap holds here; held, it climbs)
		elif jump and _air_press and climb_ok and avail > 0.0 and not hover and not grounded and not legacy_dodge:
			# Space held down through C C (or a C as the units caught): it climbed on units still marked cut, out of jump mode, and
			# let go it braked 0.9 s and fell from whatever height (a player's report, 2026-12-24). JUMP MODE, as a fresh Space gives.
			set_hover(true, false)
		# C held ~1 s through the terrain assist: the assist goes off and it lands after all,
		# committed (C can be let go; Space stops the landing and holds the height, X re-arms the
		# assist).
		if hover and hover_assist and descend:
			_c_hold += dt
			if _c_hold >= ASSIST_CANCEL_T:
				set_assist(false)
				landing = true
				assist_event.emit("landing")
		else:
			_c_hold = 0.0
		if climb_key:
			landing = false
		var want_a := 0.0  # vertical jet acceleration wanted
		var vjv := FF_JET_V if Game.jump_style_ff else JET_V  # (JUMP MODE STYLE FOREFRONT: the harder Space / C on the units)
		var vcmax := mv_ff_climb if Game.jump_style_ff else mv_climb
		var vdpush := FF_DIVE_PUSH if Game.jump_style_ff else DIVE_PUSH
		var vdmax := FF_DIVE_MAX if Game.jump_style_ff else DIVE_MAX
		if boosting:  # (Shift on Space / C: V_BOOST)
			vjv *= FF_V_BOOST if Game.jump_style_ff else V_BOOST
			vdpush *= FF_V_BOOST if Game.jump_style_ff else V_BOOST
			vcmax = mv_ff_boost_climb if Game.jump_style_ff else mv_boost_climb
			vdmax = FF_BOOST_DIVE_MAX if Game.jump_style_ff else BOOST_DIVE_MAX
		var was_skid := skidding
		skidding = false
		if not hover:
			catching = false
			catch_burn = false
			landing = false
		if hover:
			burn += _jet_move(dt, fwd_in, side_in, ff, fr, avail)
			want_a = _hover_vertical(climb_key and climb_ok, descend or landing, avail)
			burn += HOVER_BURN
			_vcmd = 0
		elif grounded:
			_read_speeds()
			var top := (mv_skim * thrust_factor() if boosting else (mv_walk if walk_slow or shield_blocking else mv_run)) * leg_factor()
			if tsa_low:
				top = (mv_tsa_walk if walk_slow or shield_blocking else mv_tsa_run) * leg_factor()  # (no skimming on the units either)
			if boosting and not tsa_low:
				# (Shift skims on the units, not the legs: a dead leg drags, SKIM_CRIPPLE of the skim at worst; it used to be the
				# legs' crawl, the Developer 2026-12-09 #2: "shift whilst in walk mode and damaged leg doesnt move the TSF")
				top = mv_skim * thrust_factor() * maxf(leg_factor(), SKIM_CRIPPLE)
			elif crippled_legs(parts) > 0:
				top = mv_run * leg_factor()  # (dragging a dead leg: no run on it)
			if legless() or jump_lost:
				top = 0.0  # down on the stumps (or dead weight): it sits where it settled
			elif legs_off(parts) == 1 and (absf(fwd_in) > 0.2 or absf(side_in) > 0.2) and not downed:
				# (one leg gone: it can stand on the other, but a step (walk, run or skim) and over it goes, toward the missing
				# leg; the Developer 2026-11-20: "when landing on one leg, it should result in a topple if you try to do any
				# kind of walk movement". Up on the units it flies as ever)
				var gone := 1.0 if float(parts["r_leg"]) <= 0.0 else -1.0
				LogBatch.out("ONE LEG: a step on one leg, over it goes (%s leg gone)" % ("right" if gone > 0.0 else "left"))
				knock_down("LEGS", "legs", fr * gone * 6.0 + ff * fwd_in * 3.0)
			var acc := mv_skim_accel * thrust_factor() * maxf(leg_factor(), SKIM_CRIPPLE) if boosting and not tsa_low else mv_ground_accel * leg_factor()
			var wdir := ff * fwd_in * (1.0 if fwd_in > 0.0 else 0.7) + fr * side_in * 0.9
			if wdir.length() > 1.0:
				wdir = wdir.normalized()  # (the Developer 2026-10-19: W + D ran faster than W, past the run into a constant slide)
			var want := wdir * top
			var sp := hvel.length()
			skidding = not boosting and sp > mv_run * leg_factor() + 2.0  # (the landing slide: until about a full run)
			if _planted and not boosting and sp > LAND_PLANT_V and want.dot(hvel) < 0.5 * sp * minf(sp, top):
				# (and slower, off a landing the stick isn't going with: let go, across it or against it. The legs ran it off, then flipped
				# round: the Developer 2026-12-15, "some angles/conditions they still bicycle kick / scooby doo legs")
				skidding = true
			_planted = false
			if was_skid and not boosting and sp > 0.1:
				# (and held till it's down to what the stick asks for, or stopped: it let go at the run's speed with the legs
				# striding through the last half second of the braking, a foot 5 m up: the Developer 2026-12-11, "fix ... the skid")
				skidding = sp > (want.dot(hvel / sp) + 2.0 if want.length() > 0.1 and want.dot(hvel) > 0.0 else 0.3)
			if not boosting and not walk_slow and not shield_blocking and sp > mv_walk * 0.9 and fwd_in > 0.0 and sp <= top + 2.0 and want.length() > 0.1:
				# (the run builds up: past a walk the legs take a moment to get up to a full run, RUN_SPOOL_ACCEL; the
				# Developer 2026-10-18: "it takes a short moment before you actually get up to full run speed". The
				# turn, though, at the full acc: the momentum swings round with the hull, RUN_TURN_COST)
				var hd := hvel / sp
				var wd := want.normalized()
				var ang := hd.angle_to(wd)
				var step := minf(ang, acc * dt / sp)
				if ang > 0.0001:
					hd = hd.slerp(wd, step / ang).normalized()
				var sw0 := _turn_swing
				_turn_swing = _turn_swing + rad_to_deg(step) if step > deg_to_rad(20.0) * dt else move_toward(_turn_swing, 0.0, RUN_TURN_RECOVER * dt)
				sp *= (1.0 - _run_turn_loss(_turn_swing)) / (1.0 - _run_turn_loss(sw0))
				var wl := want.length()
				if _turn_swing <= sw0:  # (mid-turn the legs are digging in: the speed builds back once the swing ends)
					sp = move_toward(sp, wl, (mv_run_spool * leg_factor() if wl > sp else GROUND_FRICTION) * dt)
				vel.x = hd.x * sp
				vel.z = hd.z * sp
			else:
				_turn_swing = 0.0
				var dv := want - hvel
				var lim := (acc if want.length() >= hvel.length() * 0.98 else GROUND_FRICTION) * dt
				if hvel.length() > top + 2.0:
					lim = DASH_DECAY * dt  # flight momentum bleeds off, skidding
					if hvel.length() > mv_skim:
						scraping = maxf(scraping, clampf((hvel.length() - top) / 60.0, 0.2, 1.0))
				vel += dv.limit_length(lim)
			# (turning on the spot, a pivot or a spin: the feet step round it, not skate, TURN_STEP_M m out from the
			# turn's centre: the Developer 2026-10-17, footwork)
			stride += (0.0 if skidding else hvel.length() + absf(yaw_rate) * TURN_STEP_M) * dt / 7.0 * (0.3 if boosting else 1.0)  # skimming: feet barely touch
			throttle = 0.7 if boosting else 0.05
			burn += SKATE_BURN if boosting else 0.0
			_ajet = 0.0
			_vcmd = 0
			_brake_t = 0.0
			_dash_t = 0.0
		else:
			if jets_lit:
				burn += _jet_move(dt, fwd_in, side_in, ff, fr, avail)  # the units fly you about
			# Off the legs alone it's ballistic until the units light.
			var cmd := 0
			if avail > 0.0:
				if (jump and _air_press and climb_ok) or bool(auto.get("climb", false)):
					cmd = 1  # Space held: climb on the units
				elif descend:
					cmd = -1
			if cmd != 0:
				jets_lit = true
				_leg_air = false
				_brake_t = 0.0
			elif _vcmd != 0:
				_brake_t = BRAKE_TIME  # let go: a hard retro-brake to a stop
				if absf(vel.y) > 8.0:
					kick(1, 0.7)
				jolt.emit(0.3)
			if cmd > 0 and _vcmd <= 0 and _ign_t < 0.0:
				kick(0, 0.8)  # a hard climb starts
			_vcmd = cmd
			if cmd > 0:
				want_a = vjv * avail
				if vel.y > vcmax - 4.0:
					want_a = clampf(G + (vcmax - vel.y) * 8.0, 0.0, vjv * avail)
			elif cmd < 0:
				# C: slammed down, but flared off the ground so the legs take it (touches at about
				# DIVE_TOUCH, under LAND_SAFE: a stomp, not a wreck).
				var up_dec := maxf(vjv * avail - G, 2.0) * 0.75
				var room := maxf(pos.y - ground_h - maxf(-vel.y, 0.0) * 0.25, 0.0)
				var cap := minf(sqrt(2.0 * up_dec * room) + DIVE_TOUCH, vdmax)
				want_a = -vdpush * avail
				if vel.y < -cap + 4.0:
					want_a = clampf(G + (-cap - vel.y) * 8.0, -vdpush * avail, vjv * avail)
			elif _brake_t > 0.0:
				_brake_t -= dt
				want_a = clampf(G - vel.y * 12.0, -vjv * avail, vjv * avail)
				if absf(vel.y) < 0.6:
					_brake_t = 0.0  # stopped: the units idle again
			if boosting:
				burn += AIR_BOOST_BURN
		if not grounded or hover:
			_ajet = move_toward(_ajet, want_a, vjv / JET_RAMP * dt)
			a.y += _ajet
			# Work beyond holding the machine's weight costs fuel (not heat: only boost heats, 2026-10-15).
			var work := clampf((absf(_ajet) - (G if _ajet > 0.0 else 0.0)) / (JET_V - G), 0.0, 1.0)
			if _vcmd != 0:
				work = maxf(work, 0.6)  # a held climb or dive runs the units hard all the way
			burn += V_BURN * work
			if jets_lit or hover:
				throttle = maxf(0.2 + 0.8 * clampf(absf(_ajet) / JET_V, 0.0, 1.0), 0.7 if boosting else 0.0)
				if _vcmd != 0:
					throttle = maxf(throttle, 0.9)  # (Space or C held: the units run hard the whole time, as the fuel and heat say; the plume doesn't fade at the climb's top speed: the Developer 2026-10-15)
		throttle = minf(throttle + burst * 0.35, 1.3)
	if retro_burn:
		retro_stats["max_down"] = maxf(float(retro_stats["max_down"]), -vel.y)
		retro_stats["heat"] = maxf(float(retro_stats["heat"]), heat)
		retro_stats["prop"] = float(retro_stats["p0"]) - propellant
	if retro_burn and (_vcmd >= 0 or grounded or hover or noe or not alive):
		retro_burn = false  # (C let go: the brake as ever; or down / another mode)
	burst = maxf(burst - dt * 2.5, 0.0)
	if boosting and not _boost_held:
		kick(0, 0.6)  # boost lights
	_boost_held = boosting
	_jump_held = jump or _alt_jump  # (Space held through an Alt + Space: no fresh press when Alt goes up)
	# One jump unit gone: the live one shoves the mech round toward the dead side whenever it burns.
	if one_jump_lost() and not grounded and throttle > 0.1:
		var dead_side := 1.0 if part_ratio("l_jump") <= 0.0 else -1.0  # +yaw turns left
		yaw += dead_side * deg_to_rad(28.0) * throttle * dt
		yaw_target += dead_side * deg_to_rad(28.0) * throttle * dt
		vel += flat_right() * -dead_side * 6.0 * throttle * dt
	# The pilot's commanded thrust in the hull's frame: the hip units swivel to push this way.
	var tl := Vector3.ZERO
	if jump_lost:
		pass
	elif haf:
		tl = Vector3(0.0, 0.2, -1.0 - (0.6 if boosting else 0.0))  # flat out: straight back
	elif noe:
		tl = Vector3(side_in * 0.7, 1.0 if climb_key else (-0.6 if descend else 0.25), -(maxf(maxf(fwd_in, 0.0), cruise) + (1.0 if boosting else 0.0)) + maxf(-fwd_in, 0.0) * 1.2)
		if noe_ride:
			tl.z = -tl.z  # (flying on backwards: the units aimed ahead of the nose)
		if blast == 2 or (_kick_t > 0.0 and _kick_kind == 2):
			tl = Vector3(0.0, 0.3, 1.6)  # the units swung round to fire ahead: the retro
		elif blast != 0 or _kick_t > 0.0:
			tl = Vector3(1.6 * (float(blast) if blast != 0 else _kick_sd), 0.3, tl.z * 0.5)  # slammed sideways
	elif hover or (jets_lit and not grounded):
		tl = Vector3(side_in, clampf(_ajet / (JET_V * 0.5), -1.0, 1.3), -fwd_in + (-0.8 if boosting else 0.0))
		if _dash_t > 0.0:
			var dl := basis().inverse() * Vector3(vel.x, 0.0, vel.z) / DASH_V
			tl = Vector3(dl.x * 1.5, tl.y, dl.z * 1.5)
	elif boosting:
		tl = Vector3(side_in, 0.2, -fwd_in)
	if (hd_phase == HardDash.PHASE_BURN or hd_phase == HardDash.PHASE_BRAKE) and not jump_lost:
		tl = _hd_tl  # (the hard dash: the units swung full along the way, then round against it)
	if pivot_t >= 0.0 and not jump_lost and not spin_feet:  # (the footwork spin: the units quiet, the legs turn it)
		# The units fire hard and opposed (one forward, one back): the hull spins. The model has
		# one thrust direction for both, so it shows as a hard sideways-and-down blast.
		var pk := sin(PI * clampf(pivot_t / pivot_len, 0.0, 1.0))
		tl = tl.lerp(Vector3(-pivot_dir * 1.4, 0.6, 0.0), pk)
		throttle = maxf(throttle, 0.6 + 0.6 * pk)
	thrust_local = tl
	if units_cut:  # (C C: the units dead, falling: no thrust, no retro, no plume, here or on anyone's screen: the Developer 2026-10-15)
		throttle = 0.0
		thrust_local = Vector3.ZERO
	if not noe and _leg_air and not jets_lit and not hover and not grounded:
		a.y -= LEG_G - G  # off the legs alone: the machine's weight hauls it straight back down
	# The clingers' weight (see LOAD_G): the units carry it while they can.
	var lit := (noe or hover or jets_lit) and not jump_lost and propellant > 0.0
	if latched > 0 and not weightless and (not grounded or hover or noe):
		a.y = _load_vertical(a.y, lit, _base_thrust() * (0.6 if overheated and hover else 1.0))
	else:
		load_short = 0.0
		strain = move_toward(strain, 0.0, dt * 3.0)

	if (blend or flurry) and pivot_t >= 0.0 and alive and not downed and not pinned:  # (THE BLENDER / THE FLURRY: the path flown as written)
		a = Vector3.ZERO
		# (the speed is the path's own. Worked out from where it stood, a Destroyer-class pushing it out of its side read as up to 760 m/s, and a
		# blow was weighed by that: players 2026-12-29, "it will send you flying quite far and high")
		var bl_at := _blend_at(clampf(pivot_t / pivot_len, 0.0, 1.0))
		vel = (bl_at - _blend_at(clampf((pivot_t - dt) / pivot_len, 0.0, 1.0))) / maxf(dt, 0.001)
		pos = bl_at - vel * dt  # (on the path at the end of this tick, as ever)
	vel += a * dt
	var prev_ground := ground_h
	var prev_pos := pos
	pos += vel * dt
	# Flying (NOE, HAF) the sea is the floor: skim it, or hit it like the ground. In jump mode
	# and on foot the floor is the seabed: wade in the shallows, sink in the deep (_water_step).
	ground_h = Terrain.ground_surface(pos) if noe or haf else Terrain.ground(pos)
	if not ((blend or flurry) and pivot_t >= 0.0 and pivot_t / pivot_len < BLEND_UP.y):  # (the blender's / flurry's throw: off the ground till it comes down)
		_ground_contact(dt, prev_ground, prev_pos)
	agl = pos.y - ground_h
	_water_step(dt)

	_burn((burn + (latched * LOAD_BURN * (1.0 + strain) if lit and not grounded else 0.0)) * dt)  # each BETA on the hull is dead weight to hold up
	# Boost heats the jump units; overheat locks it out until they've cooled to a third. One
	# unit doing the work of two runs much hotter.
	# (the Developer 2026-10-15: ONLY boost (Shift) heats the units; it overheated over and over from the
	# climb's work, the blasts, dashes, kicks, pivots and spins while just flying. Those still burn fuel.)
	# (the hard dash's burn runs the units at boost's thrust without boost's heat (the Developer 2026-10-25: chain them,
	# skilled play isn't punished); Shift really held through it heats as ever)
	var hd_hot := HardDash.HEAT_ON and (hd_phase == HardDash.PHASE_WIND or hd_phase == HardDash.PHASE_BURN or hd_phase == HardDash.PHASE_BRAKE)  # (HEAT_ON off: the units cool through it)
	var hd_burning := hd_phase == HardDash.PHASE_WIND or hd_phase == HardDash.PHASE_BURN or hd_phase == HardDash.PHASE_BRAKE
	var boost_heat := boosting and (not hd_burning or _held("boost", "boost"))
	var h_in := mv_heat * (1.8 if one_jump_lost() else 1.0) if boost_heat else 0.0
	if boosting and latched > 0 and hover and absf(fwd_in) + absf(side_in) < 0.1:
		h_in *= LOAD_HEAT  # overdrive only holding the load up: hot, but not a sprint's heat
	# (CHAINING, 2026-11-11: the units don't cool from a dash's wind-up to the end of its brake, so heat is what stops a chain:
	# four back to back overheat them. Cut short in its brake by the next, a dash gives them no breather at all)
	heat = clampf(heat + (h_in if h_in > 0.5 else (0.0 if hd_hot or (blend and pivot_t >= 0.0) else -mv_cool)) * dt, 0.0, 100.0)  # (no cooling through a vault: THE VAULT'S HEAT)
	if heat >= 100.0:
		overheated = true
	elif overheated and heat <= HEAT_UNLOCK:
		overheated = false
	scraping = move_toward(scraping, 0.0, dt * 3.0)
	if _heat_log_on and Engine.get_physics_frames() % 15 == 0:  # (tests: --heatlog, the overheat's effect on the flying)
		LogBatch.out("HEATLOG %.2f heat %.0f over %s boost %s hover %s noe %s hd %d speed %.0f km/h vy %.1f agl %.0f prop %.1f lean %.0f/%.0f deg y %.0f ground %.0f hold %.0f catch %.0f at %.0f, %.0f" % [Time.get_ticks_msec() * 0.001, heat, overheated, boosting, hover, noe, hd_phase, Vector3(vel.x, 0.0, vel.z).length() * 3.6, vel.y, agl, propellant, rad_to_deg(-ff_lean.x), rad_to_deg(-ff_lean.y), pos.y, ground_h, hover_alt, _catch_ground() if hover_assist else 0.0, pos.x, pos.z])
	if not Terrain.in_bounds(pos.x, pos.z):
		vel.x *= -0.5
		vel.z *= -0.5
		pos = prev_pos
	_noe_still(dt)
	var f_world := (vel - _prev_vel) / dt + Vector3(0, G, 0)
	accel = basis().inverse() * f_world - Vector3(0, G, 0)
	_prev_vel = vel
	_ff_lean_step(dt)


## JUMP MODE STYLE FOREFRONT: the drawn machine leans into its push, nose down into a forward burn, over on its side into
## a sideways one, tipped back into a brake; a little more nose-down carried at speed. Only up on the units in jump mode
## (not NOE / HAF, not on the legs, not down); else it eases back upright. Drawn only (main.gd turns the model by it).
func _ff_lean_step(dt: float) -> void:
	var want := Vector2.ZERO
	var on := Game.jump_style_ff and alive and phase == "mech" and not noe and not haf and not downed and not pinned and not grounded and (hover or jets_lit)
	if on:
		var fa := clampf(-accel.z / HOVER_BOOST_ACCEL, -1.0, 1.0)  # (+: pushed forward; the hull frame's forward is -z)
		var sa := clampf(accel.x / HOVER_BOOST_ACCEL, -1.0, 1.0)  # (+: pushed right)
		var hv := Vector3(vel.x, 0.0, vel.z)
		var fwd_v := hv.dot(flat_forward()) / HOVER_TOP
		var side_v := hv.dot(flat_forward().cross(Vector3.UP)) / HOVER_TOP  # (+: drifting right)
		var b := clampf(maxf(ff_burn, 1.0 if boosting else 0.0), 0.0, 1.0)  # (the Alt dash's hard burn: the bigger tip; Shift tips the same, the Developer 2026-12-09: "shift key doesnt cause tilting like dash movement does, needs to be same as alt dash")
		var gk := lerpf(FF_LOW_K, 1.0, smoothstep(FF_LOW_AGL.x, FF_LOW_AGL.y, agl))  # (low down: nearer upright)
		var pf := lerpf(FF_PITCH_FWD * gk, FF_BURN_PITCH_FWD, b)
		var pb := lerpf(FF_PITCH_BACK * gk, FF_BURN_PITCH_BACK, b)
		var rl := lerpf(FF_ROLL * gk, FF_BURN_ROLL, b)
		var p_deg := (pf * fa if fa > 0.0 else pb * fa) + FF_SPEED_PITCH * gk * clampf(fwd_v, -1.0, 1.0)
		var r_deg := rl * sa + FF_SPEED_ROLL * gk * clampf(side_v, -1.0, 1.0)
		want = Vector2(-deg_to_rad(clampf(p_deg, -pb, pf)), -deg_to_rad(clampf(r_deg, -rl, rl)))
	ff_lean = ff_lean.lerp(want, 1.0 - exp(-FF_LEAN_RATE * dt))
	ff_skim = move_toward(ff_skim, 1.0 if on and boosting else 0.0, dt * 4.0)  # (the Developer 2026-12-10: "the shift movement jump engine plume needs to be bigger to match alt dash plume, maybe make it a little more yellowy orange to represent less efficient burns")
	if not _hd_ffb:
		ff_burn = move_toward(ff_burn, 0.0, dt * 2.5)  # (the long flame dies back over 0.4 s)


## The NOE high-G moves (see NOE_TAP_T); the acceleration they add this step. A tap is told on
## the release: a press let go inside NOE_TAP_T fires the kick then (a typical tap is 60-120 ms,
## so it lands that long after the press). Firing on the press instead would hand every strafe a
## free kick at its start, and a 30 m/s shove can't be taken back once the key turns out to be
## held. Alt during the press, or the press being half of a pivot chord, makes it no tap.
## Taps are read from the keyboard (an autopilot's "d" / "w" flicker on and off, so only one that
## sets "taps" gets them); the held Alt blasts work for both.
func _noe_moves(dt: float, side_raw: float, side_in: float, fwd_in: float, dodge: bool, fr: Vector3) -> Vector3:
	var a := Vector3.ZERO
	var taps := auto.is_empty() or bool(auto.get("taps", false))
	_slide_t = maxf(_slide_t - dt, 0.0)
	# A / D: a tap or a hold?
	var sd := 0 if absf(side_raw) < 0.5 else int(signf(side_raw))
	if dodge or _lock_side or pivot_t >= 0.0:
		_tap_st = -1.0
	if sd != _tap_sd:
		# (no kick on an A / D tap, the Developer 2026-12-14: "can you remove the double tap A / D in noe mode, its mostly annoying":
		# a nudge of A or D for a small correction fired the 32 m/s side kick. S tapped is still the retro kick; the side kick itself
		# stays for the barrel roll's jink and the old autopilots' "jump" + a way)
		_tap_sd = sd
		_tap_st = 0.0 if sd != 0 and not dodge and not _lock_side else -1.0
	elif _tap_st >= 0.0:
		_tap_st += dt
		if _tap_st > NOE_TAP_T:
			_tap_st = -1.0  # a hold: the gentle strafe
	# S, likewise.
	var bk := fwd_in < -0.5
	if dodge:
		_tap_bt = -1.0
	if bk != _tap_bk:
		if not bk and _tap_bt >= 0.0 and _tap_bt <= NOE_TAP_T and taps:
			_noe_kick(2, 0.0)
		_tap_bk = bk
		_tap_bt = 0.0 if bk and not dodge else -1.0
	elif _tap_bt >= 0.0:
		_tap_bt += dt
		if _tap_bt > NOE_TAP_T:
			_tap_bt = -1.0
	var hv := Vector3(vel.x, 0.0, vel.z)
	var hs := hv.length()
	var tf := thrust_factor()
	# A kick's burn.
	if _kick_t > 0.0:
		_kick_t -= dt
		if _kick_kind == 1:
			# (THE PUSHES DON'T STACK: up to one kick over NOE's flat-out strafe, A / D held)
			var ks := fr * _kick_sd
			a += ks * push_room(sqrt(mv_noe_lateral / noe_drag()) + NOE_KICK_V, hv.dot(ks), NOE_KICK_V / NOE_KICK_T * tf * dt) / maxf(dt, 0.0001)
		elif hs > 0.5:
			vel -= hv / hs * minf(NOE_RETRO_V / NOE_KICK_T * tf * dt, hs)
		g_move = 1.0
		_slide_t = NOE_SLIDE_T
	# Alt held with A / D (or S): the blast. (Retired 2026-10-25, NOE_ALT_BLASTS: Alt + a way in NOE is the HARD DASH now,
	# HardDash.NOE_*; the code stays for the A/B.)
	var want := 0
	if NOE_ALT_BLASTS and dodge and absf(side_in) > 0.5:
		want = int(signf(side_in))
	elif NOE_ALT_BLASTS and dodge and fwd_in < -0.5:
		want = 2
	if want == 0:
		_blast_latch = false
	if blast != 0 and (want != blast or propellant <= 0.0 or overheated or blast_t >= NOE_BLAST_MAX or pivot_t >= 0.0 or (blast == 2 and hs < 3.0)):
		_end_blast()
	if blast == 0 and want != 0 and not _blast_latch and _noe_cd <= 0.0 and _kick_t <= 0.0 and propellant > 0.0 and not overheated and pivot_t < 0.0 and (want != 2 or hs > 6.0):
		_mv_begin("ALT+" + ("S" if want == 2 else ("D" if want > 0 else "A")))
		blast = want
		blast_t = 0.0
		noe_blasts += 1
		_burn(NOE_BLAST_PROP)
		kick(1 if want == 2 else 0, 1.0)
		jolt.emit(1.1)
		_shed(SHED_HARD)
		g_move_side = 0.0 if want == 2 else float(want)
	_move_heat = 0.0
	if blast != 0:
		blast_t += dt
		if blast == 2:
			if hs > 0.5:
				vel -= hv / hs * minf(NOE_RBLAST_A * tf * dt, hs)
		else:
			a += fr * float(blast) * NOE_BLAST_A * tf
		_burn(NOE_BLAST_BURN * dt)
		_move_heat = NOE_BLAST_HEAT
		burst = maxf(burst, 0.85)  # the units roaring flat out the whole way
		g_move = move_toward(g_move, 0.85, dt * 6.0)
		jolt.emit(dt * 1.4)  # the hull shuddering under it
		_slide_t = NOE_SLIDE_T
	elif _kick_t <= 0.0:
		g_move = move_toward(g_move, 0.0, dt * 2.2)
	_mv_step()
	return a


## A tapped kick: 1 lateral (side +1 right), 2 retro.
func _noe_kick(kind: int, side: float) -> void:
	if tsa_low:
		return  # (a TSA: too heavy to throw about)
	if _noe_cd > 0.0 or blast != 0 or propellant <= 0.0 or overheated or pivot_t >= 0.0 or hd_phase != HardDash.PHASE_NONE:
		return  # (a hard dash under way: no kick on top of it)
	_mv_begin("tap " + ("S" if kind == 2 else ("D" if side > 0.0 else "A")))
	_kick_kind = kind
	_kick_sd = side
	_kick_t = NOE_KICK_T
	_noe_cd = NOE_KICK_CD
	noe_kicks += 1
	_burn(NOE_KICK_PROP)
	kick(1 if kind == 2 else 0, 1.0)
	jolt.emit(1.0)
	_shed(SHED_HARD)
	g_move_side = side if kind == 1 else 0.0


func _end_blast() -> void:
	_blast_latch = true  # (released, it's cleared at once; run out, the keys must come up first)
	_noe_cd = NOE_BLAST_CD
	blast = 0
	_move_heat = 0.0
	kick(1, 0.5)  # the units chop back
	jolt.emit(0.4)


## Q Q / E E in NOE: THE BARREL ROLL (br_t). Each key's own double tap (CUT_TAP), the other key up (Q + E is the spin).
func _barrel_taps() -> void:
	var now := Time.get_ticks_msec() / 1000.0
	var keys: Array[bool] = [_q_key, _e_key]
	for i in 2:
		if keys[i] and not _qe_prev[i] and not noe and not keys[1 - i]:  # (off NOE: a Q Q / E E for THE FLURRY, in game time)
			var gt := game_now()
			if gt - _qq_tap[i] < CUT_TAP:
				qq_at = gt
				qq_dir = 1.0 if i == 0 else -1.0
				_qq_tap[i] = -100.0
			else:
				_qq_tap[i] = gt
		if keys[i] and not _qe_prev[i]:
			if now - _qe_tap[i] < CUT_TAP and not keys[1 - i] and noe and not haf and not tsa_low and br_t < 0.0 and pivot_t < 0.0 					and hd_phase == HardDash.PHASE_NONE and propellant > 0.0 and blast == 0 and formation.is_empty() and not jump_lost:
				br_dir = 1.0 if i == 0 else -1.0
				br_t = 0.0
				_br_roll0 = roll
				_br_turned = 0.0
				_roll_v = 0.0
				barrel_rolls += 1
				LogBatch.out("BARREL ROLL %s at %.0f km/h, %.0f m up, roll from %.0f deg" % ["left (Q Q)" if i == 0 else "right (E E)", Vector3(vel.x, 0.0, vel.z).length() * 3.6, agl, rad_to_deg(roll)])
				_noe_kick(1, -br_dir)  # (Q: the jink left; refused on its cooldown, the roll still flown)
				_lock_roll = true  # (the held second press doesn't roll on after)
				now = -100.0
			_qe_tap[i] = now
	_qe_prev = keys


## Out of NOE (or HAF, or the formation lock flying): nothing carries on.
func _noe_moves_off() -> void:
	if br_t >= 0.0:
		roll = _br_roll0
		br_t = -1.0
	if blast != 0:
		_end_blast()
	_kick_t = 0.0
	_tap_st = -1.0
	_tap_bt = -1.0
	_tap_sd = 0
	_tap_bk = false
	_move_heat = 0.0
	_slide_t = 0.0
	_mv_step()
	g_move = move_toward(g_move, 0.0, get_physics_process_delta_time() * 2.2)


## --noelog (tests): each NOE kick or blast measured from its start until 0.15 s after its burn
## ends: the change in the hull-relative lateral and along-track speed, the peak G (as the HUD
## reads it), propellant and heat, and how long it burned.
static var _noe_log_on := "--noelog" in OS.get_cmdline_user_args()


func _mv_begin(what: String) -> void:
	if not _noe_log_on:
		return
	if not _mv_log.is_empty():
		_mv_print()
	var hv := Vector3(vel.x, 0.0, vel.z)
	_mv_log = {"what": what, "fr": flat_right(), "fd": hv.normalized() if hv.length() > 1.0 else flat_forward(), "v0": hv,
		"prop": propellant, "heat": heat, "t": 0.0, "burn": 0.0, "g": 0.0, "after": 0.0}


func _mv_step() -> void:
	if _mv_log.is_empty():
		return
	var dt := get_physics_process_delta_time()
	_mv_log["t"] = float(_mv_log["t"]) + dt
	_mv_log["g"] = maxf(float(_mv_log["g"]), (accel + Vector3(0, G, 0)).length() / 9.81)
	if _kick_t > 0.0 or blast != 0:
		_mv_log["burn"] = float(_mv_log["t"])
	else:
		_mv_log["after"] = float(_mv_log["after"]) + dt
		if float(_mv_log["after"]) >= 0.15:
			_mv_print()


func _mv_print() -> void:
	var dv := Vector3(vel.x, 0.0, vel.z) - (_mv_log["v0"] as Vector3)
	var fd: Vector3 = _mv_log["fd"]
	LogBatch.out("NOEMOVE %-6s burn %.2f s  lateral dv %+.1f m/s  along-track dv %+.1f m/s  speed %.0f->%.0f m/s  peak %.1f G  prop -%.2f%%  heat %+.0f  (%.0f%% left)" % [
		_mv_log["what"], _mv_log["burn"], dv.dot(_mv_log["fr"]), dv.dot(fd), (_mv_log["v0"] as Vector3).length(),
		Vector2(vel.x, vel.z).length(), _mv_log["g"], float(_mv_log["prop"]) - propellant, heat - float(_mv_log["heat"]), propellant])
	_mv_log = {}


## Q and E each on its own: the keyboard's when it's live, else an autopilot's "q" / "e" (or its
## "roll" axis, which can't hold both). Nothing while the controls are locked out.
func _qe_keys(roll_in: float) -> void:
	if not formation.is_empty() or jump_lost:
		_q_key = false
		_e_key = false
	elif auto.has("q") or auto.has("e"):
		_q_key = bool(auto.get("q", false))
		_e_key = bool(auto.get("e", false))
	elif auto.is_empty() and input_enabled:
		_q_key = Input.is_action_pressed("roll_left")
		_e_key = Input.is_action_pressed("roll_right")
	else:
		_q_key = roll_in > 0.5
		_e_key = roll_in < -0.5


## The rotation-burn chord: Q+D (pivot left) or A+E (pivot right), both keys' presses within
## CHORD_T of each other. A key held for a while and the other pressed later (rolling while
## strafing in NOE, a Q/E hop while walking sideways) is never a chord. Q+E is the spin, on a
## tighter window (SPIN_WIN): both presses fresh, the second inside SPIN_WIN of the first.
func _chord_keys(dt: float, side_in: float) -> void:
	var held := [_q_key, _e_key, side_in < -0.5, side_in > 0.5]  # Q, E, A, D
	for i in 4:
		_ck_t[i] += dt
		if held[i] and not _ck_held[i]:
			_ck_t[i] = 0.0
	_ck_held = held
	var mid: bool = PIROUETTE and pivot_t >= 0.0 and Game.sword != null and Game.sword.drawn  # (THE PIROUETTE: mid-turn, a key still held from the last chord and the other fresh counts)
	if held[0] and held[1] and minf(_ck_t[0], _ck_t[1]) == 0.0 and (absf(_ck_t[0] - _ck_t[1]) <= SPIN_WIN or (mid and not pirou)):
		# The way round: the key that went down first (Q left, E right); both in the same tick,
		# on with the turn the hull's already making (else left).
		var dir := 1.0 if _ck_t[0] > _ck_t[1] else (-1.0 if _ck_t[1] > _ck_t[0] else (-1.0 if yaw_rate < -0.05 else 1.0))
		if pivot_t >= 0.0 and not PIROUETTE:
			spin_again = true  # (Q+E again mid-spin: NOE's twin-blade spin rolls into the drill, SwordCqb)
		start_spin(dir)
		_lock_roll = true  # (on cooldown too: swallowed, not a stray roll, jink or hop)
		_wind = -1.0
		hop_crouch = 0.0
		return
	for c in [[0, 3, 1.0], [2, 1, -1.0]]:  # Q+D turns left (+yaw), A+E right
		var i: int = c[0]
		var j: int = c[1]
		if held[i] and held[j] and minf(_ck_t[i], _ck_t[j]) == 0.0 and (absf(_ck_t[i] - _ck_t[j]) <= CHORD_T or (mid and pirou)):
			if pivot_t >= 0.0 and not PIROUETTE:
				spin_saw = true  # (a pivot chord mid-spin: NOE's twin-blade spin rolls into the buzzsaw, SwordCqb)
			start_pivot(float(c[2]))
			_lock_roll = true  # (on cooldown too: the chord is swallowed, not a stray jink or hop)
			_lock_side = true
			if pivot_t < 0.0:
				_wind = -1.0
				hop_crouch = 0.0


## FLYING ON BACKWARDS (the Developer 2026-12-16: "check the NOE sword moves, dont want them to cancel all velcoity in a way thats silly ,
## e.g. the q+d+  swordbutton", then "do whatever you thinks best"): NOE's thrust goes where the nose points, so the pivot's half turn
## put it against the flight: 450 km/h was 137 three seconds on, stopped at four, out of NOE. The pivot with the sword's button (noe_cut:
## the blades cut round it, SwordCqb) keeps the way on: the units push along the flight, aimed ahead of the nose, till the nose comes
## back within 90 degrees of it (the mouse, or another pivot), a FRESH W (the brake it always was: thrust where you look; a W held
## through the turn isn't one), Alt + W, or too slow to call it flight. The plain pivot brakes as it did: that's what it's for.
const NOE_RIDE_MIN := 15.0  # m/s
var noe_ride := false
var noe_cut := false  # this NOE pivot is the sword's (SwordCqb's "arc")
var _ride_w := false  # W held since the turn


func _noe_ride_start() -> void:
	noe_cut = true
	servo.special(self, "noe_pivot_cut", pivot_len)  # (SERVO STRAIN: the pivot's cut, on time or the button just late)
	noe_ride = Vector2(vel.x, vel.z).length() > NOE_RIDE_MIN
	_ride_w = true


## The way the NOE thrust goes while flying on backwards, zero when not.
func _noe_ride_dir(fwd_in: float, hvel: Vector3, ff: Vector3) -> Vector3:
	if not noe_ride:
		return Vector3.ZERO
	if pivot_t >= 0.0:
		_ride_w = true
	elif fwd_in < 0.1:
		_ride_w = false
	var braked := fwd_in > 0.5 and not _ride_w
	if hvel.length() < NOE_RIDE_MIN or (pivot_t < 0.0 and (braked or hvel.dot(ff) >= 0.0)) or (hd_phase != HardDash.PHASE_NONE and hd_k == HardDash.K_FWD):
		noe_ride = false
		if _noe_log_on or _spin_log:
			LogBatch.out("NOE RIDE over at %.0f km/h: %s" % [hvel.length() * 3.6, "W" if braked else ("nose round" if hvel.dot(ff) >= 0.0 else "slow / dash")])
		return Vector3.ZERO
	return hvel.normalized()


## The sword's button just after a plain NOE pivot's chord (SwordCqb.BLEND_LATE): the pivot becomes the sword's.
func noe_cut_late() -> void:
	if noe and pivot_t >= 0.0 and not noe_cut:
		if turn_held or pivot_turn < PI - 0.01:  # (a programmed turn: the half turn from here, on from where the hull has got to)
			turn_held = false
			_turn_k = 1.0
			pivot_turn = PI
			pivot_len = PIVOT_T
			turn_len = PIVOT_T
			pivot_t = acos(clampf(1.0 - 2.0 * absf(yaw - _pivot_from) / PI, -1.0, 1.0)) / PI * PIVOT_T
			_burn(maxf(PIVOT_PROP - _turn_paid, 0.0))
			_turn_paid = PIVOT_PROP
		_noe_ride_start()


## The rotation burn: the jump units fire hard and opposed and the hull whips round 180 degrees
## in PIVOT_T. Jump mode (legs, hover, on the units) and NOE; never HAF (flat out and prone,
## nothing to pivot about). The flight path is kept: in NOE you go on flying backwards, guns on
## whatever was chasing you, while the units (now facing it) start braking you.
func start_pivot(dir: float) -> void:
	if tsa_low:  # (a TSA: no rotation burn, no vault)
		vaults_refused += 1
		haf_event.emit("tsa_spin")
		return
	if overheated and not noe and Game.sword != null and Game.sword.blend_ok() and Game.sword.blend_btn():
		vaults_refused += 1  # (THE VAULT'S HEAT)
		if _spin_log:
			LogBatch.out("BLENDER refused: overheated, heat %.0f" % heat)
		return
	if PIROUETTE and pirou and pivot_t >= 0.0 and alive and not downed and not pinned:
		_pivot_cancel()  # (the pirouette cut short by the pivot / the blender)
	if pivot_t >= 0.0 or _pivot_cd > 0.0 or haf or jump_lost or propellant <= 0.0 or not formation.is_empty() or hd_phase != HardDash.PHASE_NONE:
		return
	pivot_t = 0.0
	pivot_dir = dir
	pivot_turn = PI
	pivot_len = PIVOT_T
	turn_held = false
	turn_len = PIVOT_T
	_turn_k = 1.0
	pirou = false
	blend = not noe and Game.sword != null and Game.sword.blend_ok() and Game.sword.blend_btn()
	noe_cut = false
	if noe and Game.sword != null and Game.sword.blend_ok() and Game.sword.blend_btn():
		_noe_ride_start()
	if blend:
		_blend_lead = Game.sword.vault_lead(dir)
		pivot_len = BLEND_T
		_blend_p0 = pos
		var bf := -basis().z
		_blend_fw = Vector3(bf.x, 0.0, bf.z).normalized()
		_blend_feet = grounded or not hover
		_bl_dist = BLEND_DIST
		flurry = false
		_bl_h = _blend_clear_h()
		blends += 1
		servo.special(self, "vault_ground" if grounded and not hover else "vault", pivot_len)  # (before _blend_off_ground lifts it)
		heat = minf(heat + VAULT_HEAT, 100.0)
		if heat >= 100.0:
			overheated = true
		_blend_off_ground()
		if _spin_log:
			LogBatch.out("BLENDER arc %.1f m high, heat %.0f" % [_bl_h, heat])
		_burn(BLEND_PROP - PIVOT_PROP)
	elif not noe_cut:
		_turn_programmed()
	_pivot_from = yaw
	_pivot_cd = PIVOT_CD + turn_len
	pivot_count += 1
	_turn_paid = PIVOT_PROP * maxf(_turn_k, TURN_MIN_PROP)
	_burn(_turn_paid)
	_lock_roll = true
	_lock_side = true
	_wind = -1.0  # (a Q/E hop just begun gives way to the chord)
	hop_crouch = 0.0
	_dash_t = 0.0
	if noe:
		var keep := pow(PIVOT_KEEP_NOE, _turn_k)
		vel.x *= keep
		vel.z *= keep
	kick(0, 1.0)
	jolt.emit(1.6)
	_shed(SHED_PIVOT * _turn_k)
	if _spin_log:
		LogBatch.out("PIVOT #%d dir=%+d mode=%s yaw=%.0f" % [pivot_count, int(dir), "noe" if noe else ("hover" if hover else ("ground" if grounded else "air")), rad_to_deg(yaw)])


## The SPIN (Q+E together): the units fire hard and opposed and the hull whips a full 360 in
## SPIN_T, flinging what's clinging to it (the best shake there is: SHED_SPIN for one, SHED_SPIN2
## for a second). Every mode the pivot works in: on the legs (a spin on the feet, the units
## lighting for it), jump mode, NOE (the flight path kept, SPIN_KEEP_NOE of the speed); never HAF
## (prone and flat out, nothing to spin about; and nothing reaches you up there to cling).
## `air`: the turn in the air whatever's under it (a slash that never got its feet down, _slash_step).
func start_spin(dir: float, air := false) -> void:
	if tsa_low:  # (a TSA: no spin, pirouette or 360 slash)
		haf_event.emit("tsa_spin")
		return
	var feet: bool = grounded and not noe and not hover and Game.sword != null and Game.sword.drawn
	if PIROUETTE and pivot_t >= 0.0 and Game.sword != null and Game.sword.drawn and alive and not downed and not pinned:
		_pivot_cancel()  # (a pivot / the blender, or a pirouette, cut short by this one)
		feet = grounded and not noe and not hover
	if not air and _slash_spin(dir):
		return
	if pivot_t >= 0.0 or _spin_cd > 0.0 or haf or (jump_lost and not feet) or (propellant <= 0.0 and not feet) or not formation.is_empty() or hd_phase != HardDash.PHASE_NONE:
		return
	_unjink()
	pivot_t = 0.0
	pivot_dir = dir
	pivot_turn = TAU
	pivot_len = SPIN_T
	# (a sword in each hand: two turns in the spin's time, the Developer 2026-10-17)
	# (any sword out, every mode, the Developer 2026-11-16, SwordCqb: two swords, the twin-blade spin's two quick turns; one sword
	# ("its not a twin blade spin if its only 1 sword, but it can still do a 360 cut"), one quick turn)
	if Game.sword != null and Game.sword.drawn:
		if Game.sword.model.sword2_held:
			pivot_turn = TAU * 2.0
			pivot_len = SPIN_T_TWIN
		else:
			pivot_len = SPIN_T_ONE
	# (ON THE LEGS, a sword out: THE HOP SPIN, the Developer 2026-11-19: "a standing/ground mode variant where its fully the mech
	# doing the movement, not the jump units spinning it"; "a cool anime pose weighty thing with proper foot work ... a mini jump where
	# the whole body rotates": crouched and twisted back, a jump off the legs, the whole turn in the air, down heavy into a crouch.
	# No burn, no propellant, the units quiet)
	spin_feet = feet
	if feet:
		pivot_turn = TAU
		pivot_len = SPIN_T_FEET
	pirou = PIROUETTE and Game.sword != null and Game.sword.drawn and ((air and not servo.locked()) or Game.sword.blend_btn())
	if pirou:  # (every sword, every mode: PIROU_TURNS quick turns, the cuts round them)
		pivot_turn = TAU * PIROU_TURNS
		pivot_len = PIROU_T
	_pivot_from = yaw
	_spin_cd = SPIN_CD
	spin_count += 1
	_spin_credit = 0.0
	if not feet:
		var fuel_before := propellant
		_burn(PIROU_PROP if pirou else SPIN_PROP)
		# Late conversion must cost the same as a simultaneous press.
		_spin_credit = maxf(0.0, fuel_before - propellant - PIROU_PROP * burn_scale * imbalance_burn(parts))
	_lock_roll = true
	_wind = -1.0
	hop_crouch = 0.0
	_dash_t = 0.0
	if noe:
		vel.x *= SPIN_KEEP_NOE
		vel.z *= SPIN_KEEP_NOE
	if not feet:
		kick(0, 1.0)
	jolt.emit(0.9 if feet else 1.8)
	g_move = 1.0
	g_move_side = -dir  # (turning left, the pilot's thrown right)
	var had := latched
	spin_shed = 0
	if latched > 0 and randf() < SHED_SPIN:
		spin_shed = 1
		if latched > 1 and randf() < SHED_SPIN2:
			spin_shed = 2
		shook.emit(spin_shed)
	if Game.sword != null and Game.sword.drawn and (pirou or not PIROUETTE):  # (SERVO STRAIN: the spin's cuts; the plain spin is the units' and free)
		servo.special(self, "noe_spin" if noe else "spin", pivot_len)
	if _noe_log_on or _spin_log:
		LogBatch.out("SPIN #%d dir=%+d mode=%s latched=%d shed=%d prop=%.1f heat=%.0f" % [spin_count, int(dir), "noe" if noe else ("hover" if hover else ("ground" if grounded else "air")), had, spin_shed, propellant, heat])


## The first key's jet jink (in the air it fires on the press) gives way to the spin.
func _unjink() -> void:
	if _jink_t <= SPIN_WIN + 0.02:
		vel -= _jink_dv
		propellant = minf(propellant + 0.4 * burn_scale * mv_burn, 100.0)
		_jink_t = 9.0


## THE 360 SLASH (the Developer 2026-12-15: on the feet with the cut button, the ground style's authored move: the hull isn't spun, the
## clip turns the model; SwordCqb.ground_spin), IN ANY SLIDE (the Developer 2026-12-17: "can it be activated even if a player is sliding
## (without stopping their momentum artificially) ... so players can Q+E as they land slide for a cool extended sliding spin"): a landing's,
## or the plough at the end of a hard dash from the legs; the speed's left alone, the slide bleeds it off as ever. Pressed up to
## SLASH_LAND_T s short of touching down, still coming upright out of NOE, or late in that dash's burn, it waits for the feet (SLASH_BUF s at
## most). True if the chord's taken.
const SLASH_BUF := 0.5
const SLASH_LAND_T := 0.35
var _slash_buf := -1.0  # s left to wait; < 0 nothing waiting
var _slash_dir := 1.0
var _spin_credit := 0.0
var slash_waits := 0  # (tests)


# Q+E can arrive a few ticks before the mouse. Convert only a plain
# spin, never a flurry, vault, bare turn past wind-up, or NOE manoeuvre.
func _late_sword_spin() -> void:
	if pivot_t < 0.0 or pivot_turn < TAU or pirou or flurry or blend:
		return
	if pivot_t >= (SPIN_HOP_AT * pivot_len if spin_feet else SwordCqb.BLEND_LATE):
		return
	if not PIROUETTE or noe or haf or Game.sword == null or not Game.sword.blend_btn():
		return
	if not Game.sword.slash_ok() or not Game.sword.chain_style():
		return
	_pivot_cancel()
	propellant = minf(100.0, propellant + _spin_credit)
	_spin_credit = 0.0
	yaw = _pivot_from
	yaw_target = yaw
	spin_feet = false
	Game.sword.ground_spin()


func _slash_spin(dir: float) -> bool:
	if not PIROUETTE or noe or haf or pivot_t >= 0.0 or downed or pinned or not formation.is_empty() or Game.sword == null \
			or not Game.sword.slash_ok() or not Game.sword.blend_btn():
		return false
	var dash := hd_phase == HardDash.PHASE_BURN and hd_skim and not hd_vert and hd_k != HardDash.K_JUMP
	var airborne := not _slash_feet() and not _touching_down() and not dash
	if airborne and (hd_phase != HardDash.PHASE_NONE or jump_lost or propellant <= 0.0):
		return false
	_unjink()
	_lock_roll = true
	_wind = -1.0
	hop_crouch = 0.0
	if (_slash_feet() or airborne) and Game.sword.ground_spin():
		if airborne:
			_burn(PIROU_PROP)
			kick(0, 1.0)
		spin_count += 1
		_slash_buf = -1.0
		return true
	_slash_buf = SLASH_BUF
	_slash_dir = dir
	slash_waits += 1
	return true


## On its feet, or in a slide on them: free to slash. Not in the braces that are a move's price (the big jump's plant, the plunge's).
func _slash_feet() -> bool:
	if not grounded or hover:
		return false
	return hd_phase == HardDash.PHASE_NONE or ((hd_phase == HardDash.PHASE_BRAKE or hd_phase == HardDash.PHASE_RECOVER) \
		and not hd_vert and not hd_plunge and not _hd_pl_brace and hd_k != HardDash.K_JUMP)


## Coming down onto its feet within SLASH_LAND_T s.
func _touching_down() -> bool:
	return not grounded and not (hover and hover_assist) and hd_phase == HardDash.PHASE_NONE and vel.y < -1.0 and agl <= -vel.y * SLASH_LAND_T


func _slash_step(dt: float) -> void:
	if noe or haf or downed or pinned or pivot_t >= 0.0 or Game.sword == null:
		_slash_buf = -1.0
		return
	var still_airborne := _slash_buf <= dt and not grounded and not jump_lost and propellant > 0.0 and hd_phase == HardDash.PHASE_NONE
	if (_slash_feet() or still_airborne) and Game.sword.ground_spin():
		if still_airborne:
			_burn(PIROU_PROP)
		spin_count += 1
		_slash_buf = -1.0
		_wind = -1.0
		return
	_slash_buf -= dt
	if _slash_buf < 0.0 and not grounded and Game.sword.drawn:
		start_spin(_slash_dir, true)  # (the ground fell away: the turn in the air after all)


static var _spin_log := "--inputlog" in OS.get_cmdline_user_args()


static func _arg_f(key: String, d: float) -> float:
	for a in OS.get_cmdline_user_args():
		if a.begins_with(key):
			return float(a.substr(key.length()))
	return d


## The units through a pivot or a spin (MechModel.spin_k, the Developer 2026-12-11: "q+D move should include a retroburn out of one
## engine I think to make sense why we spin so fast"): + the turn to the left's (the left unit's retro out of its top, the right's
## main burn), - the right's; the two swap for the counter-burn that stops it.
func spin_burn() -> float:
	if pivot_t < 0.0 or jump_lost or spin_feet or units_cut or not alive:
		return 0.0
	var f := clampf(pivot_t / pivot_len, 0.0, 1.0)
	return pivot_dir * (smoothstep(0.0, 0.08, f) if f < 0.6 else -0.7 * (1.0 - smoothstep(0.85, 1.0, f)))


## The turn as the TSF OS has it (start_pivot, no sword's button).
func _turn_programmed() -> void:
	var deg := int(Weapons.TsfOs.sys["turn"])
	if deg == 0:
		turn_held = true
		_turn_k = 0.0  # (paid for as it turns)
		turn_len = TURN_MIN_T
	elif deg < 180:
		_turn_k = deg / 180.0
		pivot_turn = PI * _turn_k
		turn_len = maxf(PIVOT_T * _turn_k, TURN_MIN_T)
		pivot_len = turn_len


## The held turn: round at TURN_HELD_RATE while both keys are down, stopped by the counter-burn once one's let go (or the tank's dry).
## pivot_t waits just past half way meanwhile: the units shown at full burn, and no half turn's cut begun in the middle of it.
func _turn_held_step(dt: float) -> void:
	var stopping := pivot_t >= pivot_len * 0.6
	var keys: bool = (_ck_held[0] and _ck_held[3]) if pivot_dir > 0.0 else (_ck_held[2] and _ck_held[1])
	if not stopping and (not keys or propellant <= 0.0):
		stopping = true
		pivot_t = pivot_len * 0.6
		kick(1, 0.8)
		jolt.emit(0.7)
	pivot_t = minf(pivot_t + dt, pivot_len * (0.99 if stopping else 0.55))
	yaw_rate = move_toward(yaw_rate, 0.0 if stopping else pivot_dir * TURN_HELD_RATE, TURN_HELD_RATE / (TURN_HELD_DOWN if stopping else TURN_HELD_UP) * dt)
	yaw += yaw_rate * dt
	yaw_target = yaw
	var k := absf(yaw_rate) * dt / PI
	_turn_k += k
	var owed := PIVOT_PROP * _turn_k - _turn_paid
	if owed > 0.0:
		_turn_paid += owed
		_burn(owed)
	_shed(SHED_PIVOT * k)
	if noe:
		var keep := pow(PIVOT_KEEP_NOE, k)
		vel.x *= keep
		vel.z *= keep
	if stopping and is_zero_approx(yaw_rate):
		if _noe_log_on or _spin_log:
			LogBatch.out("PIVOT held end turned=%.0f deg" % rad_to_deg(yaw - _pivot_from))
		pivot_t = -1.0
		turn_held = false
		yaw = wrapf(yaw, -PI, PI)
		yaw_target = yaw


func _pivot_step(dt: float) -> void:
	if turn_held and pivot_turn < 4.0:
		_turn_held_step(dt)
		return
	var f0 := pivot_t / pivot_len
	pivot_t += dt
	var f := clampf(pivot_t / pivot_len, 0.0, 1.0)
	var y := _pivot_from + pivot_dir * pivot_turn * (1.0 - cos(PI * f)) * 0.5
	if pivot_turn > PI + 0.1 and not noe:
		# (THE WIND-UP, the Developer 2026-11-19: "make it look a bit cooler": the hull twists back SPIN_WIND first, then whips round
		# the whole turn in the rest; the same length, the same end)
		var g := clampf((f - SPIN_WIND_U * 0.5) / (1.0 - SPIN_WIND_U * 0.5), 0.0, 1.0)
		var back := sin(PI * clampf(f / SPIN_WIND_U, 0.0, 1.0)) * deg_to_rad(SPIN_WIND)
		var e := (1.0 - cos(PI * g)) * 0.5
		if pirou:  # (THE PIROUETTE: on the spot, the knees a little bent through the turn, no hop)
			if spin_feet:
				hop_crouch = 0.35 * sin(PI * f)
		elif spin_feet:  # (the hop spin: crouched and twisted back on the ground, the turn all in the air, down by the landing)
			back = sin(PI * clampf(f / SPIN_HOP_TURN.x, 0.0, 1.0) * 0.5) * deg_to_rad(SPIN_WIND) * (1.0 - SwordMoves.span(f, SPIN_HOP_TURN.x, SPIN_HOP_TURN.x + 0.15))
			e = (1.0 - cos(PI * SwordMoves.span(f, SPIN_HOP_TURN.x, SPIN_HOP_TURN.y))) * 0.5
			_hop_spin_step(f0, f)
		y = _pivot_from + pivot_dir * (pivot_turn * e - back)
		if f0 < SPIN_WIND_U * 0.5 and f >= SPIN_WIND_U * 0.5:
			if not spin_feet:
				kick(0, 1.0)  # (the burn that whips it round)
			jolt.emit(0.8 if spin_feet else 1.2)
	yaw_rate = (y - yaw) / dt
	yaw = y
	yaw_target = yaw
	if pivot_turn > PI + 0.1:
		# The spin's G on the pilot (the HUD's grey-out, thrown outward) through the whip of it.
		g_move = maxf(g_move, 0.35 + 0.6 * sin(PI * f))
		g_move_side = -pivot_dir
		if f0 < 0.5 and f >= 0.5:
			jolt.emit(1.0)  # half way round, the clingers' weight swinging out
	if f0 < 0.6 and f >= 0.6 and not spin_feet:
		kick(1, 0.8)  # the counter-burn that stops the spin
		jolt.emit(0.7)
	if blend or flurry:  # (the knees: loaded for the throw, taken on the landing)
		hop_crouch = SPIN_HOP_PLANT * (1.0 - SwordMoves.soft(f / BLEND_UP.x)) if f < BLEND_UP.x else (SPIN_HOP_PLANT * SwordMoves.span(f, BLEND_UP.y, 1.0) * (1.0 - SwordMoves.span(f, 0.97, 1.0)) if f > BLEND_UP.y else 0.0)
	if f >= 1.0:
		pivot_t = -1.0
		yaw_rate = 0.0
		if blend or flurry:
			blend = false
			flurry = false
			hop_crouch = 0.0
			vel = Vector3.ZERO
		if _noe_log_on or _spin_log:
			LogBatch.out("%s end turned=%.0f deg (yaw %.0f -> %.0f)" % ["SPIN" if pivot_turn > PI + 0.1 else "PIVOT", rad_to_deg(yaw - _pivot_from), rad_to_deg(_pivot_from), rad_to_deg(yaw)])
		if pivot_turn > PI + 0.1:
			yaw = wrapf(yaw, -PI, PI)
			yaw_target = yaw


## NOE hanging still near the ground (braked to nothing, nowhere to go) flies oddly: after a
## moment of it, drop out to the jump stance and come down on the legs. Not while an autopilot
## holds NOE ("noe" in auto) or the formation lock flies.
func _noe_still(dt: float) -> void:
	if not noe or haf or not alive or downed or not formation.is_empty() or auto.has("noe"):
		_still_t = 0.0
		_slow_t = 0.0
		return
	var hs := Vector2(vel.x, vel.z).length()
	_slow_t = _slow_t + dt if hs < NOE_SLOW_V * noe_k and pivot_t < 0.0 else 0.0
	if _slow_t >= NOE_SLOW_T and agl >= NOE_STILL_AGL:
		_slow_t = 0.0
		noe_auto_drops += 1
		var h := agl
		set_noe(false)
		set_hover(true)
		if hover:
			hover_alt = clampf(h, HOVER_HEIGHT, 1500.0)  # hold this height, no drop & catch
		return
	if Vector2(vel.x, vel.z).length() < NOE_STILL_V * noe_k and agl < NOE_STILL_AGL:
		_still_t += dt
	else:
		_still_t = 0.0
	if _still_t >= NOE_STILL_T:
		_still_t = 0.0
		noe_auto_drops += 1
		set_noe(false)
		jets_lit = false  # units to idle: it settles down onto its legs (a held S doesn't fly it backwards)
		_ajet = 0.0


## Formation lock (Formation sets `formation`): fly the wanted velocity and height, on the lead's
## heading, wings level. Never under the ground ahead. Returns the acceleration on top of gravity.
func _formation_flight(dt: float) -> Vector3:
	var want: Vector3 = formation["vel"]
	if tsa_low:
		want = Vector3(want.x, 0.0, want.z).limit_length(mv_ff_noe_top) + Vector3(0.0, want.y, 0.0)  # (a TSA: no faster on the lock)
	var hv := Vector3(vel.x, 0.0, vel.z)
	var ah := ((Vector3(want.x, 0.0, want.z) - hv) * 1.6).limit_length(45.0) * thrust_factor()
	yaw_target = yaw + wrapf(float(formation["yaw"]) - yaw, -PI, PI)
	roll = move_toward(wrapf(roll, -PI, PI), clampf(yaw_rate * 0.8, -0.5, 0.5), dt * 1.5)
	_roll_settle = true  # (the lock's bank, not the pilot's: let go, NOE levels it)
	var ty := maxf(float(formation["y"]), ground_ahead() + 3.0)
	var want_vy := clampf((ty - pos.y) * 1.5 + want.y, -45.0, 45.0)
	noe_agl = clampf(agl, 3.0, 1500.0)  # let go of the lock and the assist holds this height
	return Vector3(ah.x, clampf(G + (want_vy - vel.y) * 4.0, -35.0, G + 40.0), ah.z)


## H: into High Altitude Flight, or back out of it into NOE. Only with authorisation (the
## mission or the flight lead) and high enough; a refusal says why (haf_event).
func toggle_haf() -> void:
	if tsa_low:
		haf_event.emit("tsa_haf")
		return
	if haf:
		_end_haf("off")
		return
	if not alive or phase != "mech" or downed or jump_lost:
		return
	if not haf_allowed:
		haf_event.emit("locked")
		return
	if agl < HAF_MIN_AGL:
		haf_event.emit("low")
		return
	if not noe:
		set_noe(true)
		if not noe:
			return  # (NOE refused: dry tanks, a hard dash under way. HAF is flown in NOE, so no HAF either: GitHub issue #9)
	haf = true
	assist = true
	haf_alt = maxf(agl, HAF_MIN_AGL + 20.0)
	cruise = 1.0
	kick(0, 1.0)  # the units go to full and lay the machine down flat
	jolt.emit(0.7)
	haf_event.emit("on")


## Out of HAF, still in NOE (on the airbrake: NOE_DRAG_MAX), the assist holding where it is.
func _end_haf(why: String) -> void:
	if not haf:
		return
	haf = false
	noe_agl = clampf(agl, 3.0, 1500.0)
	cruise = minf(cruise, 0.6)  # (the throttle back where NOE flight usually sits)
	jolt.emit(0.5)
	haf_event.emit(why)


## HAF flight: a speed held by the jump units flat out, a flight path that follows the nose only
## slowly (wide, sliding turns), the altitude hold looking seconds ahead for rising ground, a
## bank into the turn for show. Q/E and the jink do nothing up here. Returns the acceleration
## on top of gravity.
func _haf_flight(dt: float, fwd_in: float, climb: bool, sink: bool) -> Vector3:
	var hv := Vector3(vel.x, 0.0, vel.z)
	var ff := flat_forward()
	var hs := hv.length()
	var top := HAF_SLOW if fwd_in < -0.1 else (HAF_BOOST_SPEED if boosting else HAF_SPEED)
	if formation.has("spd"):
		top = clampf(float(formation["spd"]), HAF_SLOW, HAF_BOOST_SPEED)  # (formation lock: closing on the slot or easing back)
	top *= thrust_factor()
	var ns := move_toward(hs, top, (HAF_ACCEL if hs < top else HAF_DECEL) * dt)
	var dir := hv / hs if hs > 1.0 else ff
	dir = dir.slerp(ff, minf(HAF_TRACK * dt, 1.0)) if dir.dot(ff) > -0.99 else ff
	var want_h := dir.normalized() * ns
	var ah := (want_h - hv) / maxf(dt, 0.0001)
	# Altitude: Space / C move the hold; it never goes under the ground looked ahead.
	if climb:
		haf_alt = minf(haf_alt + HAF_CLIMB * dt, 2500.0)
	if sink:
		haf_alt = minf(haf_alt, agl) - HAF_CLIMB * dt  # (below HAF_DROP_AGL it drops out)
	var ahead := ground_h
	for t in HAF_LOOK:
		ahead = maxf(ahead, Terrain.ground_look(Vector3(pos.x + vel.x * t, pos.y, pos.z + vel.z * t)))
	var want_vy := clampf((ahead + haf_alt - pos.y) * 0.9, -HAF_CLIMB, HAF_RECOVER)
	var ay := clampf(G + (want_vy - vel.y) * 2.5, G - 18.0, G + 30.0)
	# Bank into the turn (+roll is left, like +yaw); it rolls back level on its own.
	roll = move_toward(wrapf(roll, -PI, PI), clampf(yaw_rate * 3.0, -0.7, 0.7), dt * 1.2)
	_roll_settle = true  # (back down in NOE the bank's levelled out)
	if agl < HAF_DROP_AGL and alive:
		_end_haf("dropped")
	return Vector3(ah.x, ay, ah.z)


## NOE vertical behaviour. Q/E roll the mech about its flight path; let go within ROLL_LEVEL of
## upright and it eases back level, further over and it stays where you leave it, so rolling
## 180 degrees means flying on inverted. Banking tips the jump units' lift sideways and pulls
## the flight path round, the hull yawing with it (BANK_A: bank-to-turn, see there). The assist
## (if on) holds height over the ground by thrust vectoring whatever the roll, looking ahead
## along the flight path; without it the lift follows the mech, so inverted with no assist you
## sink fast.
## How banked the machine is, 0 level (or inverted) .. 1 on its side: THE BITE.
func _bank_k() -> float:
	return absf(sin(roll))


func _noe_attitude(dt: float, roll_in: float, up3: Vector3, climb: bool, sink: bool) -> Vector3:
	var hv := Vector3(vel.x, 0.0, vel.z)
	var support := G * clampf(hv.length() / (110.0 * noe_k), 0.0, 1.0) * 0.85  # jump units' lift component
	var manual := (VERT_THRUST if climb else 0.0) - (SINK_THRUST if sink else 0.0)
	roll = wrapf(roll, -PI, PI)
	if br_t >= 0.0:
		# THE BARREL ROLL: a full turn at TAU / BR_T, eased in and out (sin), then exactly where it began.
		br_t += dt
		var k := clampf(br_t / BR_T, 0.0, 1.0)
		var turned := TAU * (k - sin(TAU * k) / TAU)
		roll = wrapf(_br_roll0 + br_dir * turned, -PI, PI)
		_br_turned = turned
		_roll_v = 0.0
		if k >= 1.0:
			roll = _br_roll0
			br_t = -1.0
			LogBatch.out("BARREL ROLL done: %.0f deg turned, %.0f km/h, %.0f m up" % [rad_to_deg(_br_turned), Vector3(vel.x, 0.0, vel.z).length() * 3.6, agl])
		roll_in = 0.0
	elif absf(roll_in) > 0.05:
		var want_v := roll_in * mv_roll * _load_agility() * (1.0 - ROLL_STIFF * clampf(hv.length() / 160.0, 0.0, 1.0))
		_roll_v = move_toward(_roll_v, want_v, (ROLL_ACC if signf(want_v) == signf(_roll_v) or _roll_v == 0.0 else ROLL_DEC) * dt)
		roll = wrapf(roll + _roll_v * dt, -PI, PI)
		_roll_settle = false
	elif absf(_roll_v) > 0.001:
		_roll_v = move_toward(_roll_v, 0.0, ROLL_DEC * dt)  # (let go: the roll coasts to a stop)
		roll = wrapf(roll + _roll_v * dt, -PI, PI)
	elif not (_q_key or _e_key) and (absf(roll) <= ROLL_LEVEL or _roll_settle or tsa_low):
		# Let go near upright (or after a bank the pilot didn't make): ease back level, no overshoot.
		roll = move_toward(roll, 0.0, maxf(absf(roll) * ROLL_LEVEL_K, ROLL_LEVEL_MIN) * dt)
		if roll == 0.0:
			_roll_settle = false
	if tsa_low and absf(roll) > TSA_BANK:
		roll = clampf(roll, -TSA_BANK, TSA_BANK)
		_roll_v = 0.0
	# Bank-to-turn: the banked lift, by the forward speed (airflow over the nose).
	var ff := flat_forward()
	var vf := maxf(hv.dot(ff), 0.0)
	var lift := mv_bank_a * clampf((vf - BANK_V0) / (BANK_V1 - BANK_V0), 0.0, 1.0)
	if br_t >= 0.0:
		lift = 0.0  # (rolled right round: no bank-to-turn swinging the nose as it goes over)
	var hz := Vector3(up3.x, 0.0, up3.z)
	var bank := hz.normalized() * pow(minf(hz.length(), 1.0), 0.6) * lift if hz.length() > 0.001 else Vector3.ZERO  # (the lift comes in early: 30 deg ~2/3, 45 deg ~4/5)
	var side := bank.length()
	if side > 0.01:
		# The hull comes round with the flight path (coordinated), the mouse's lead kept.
		if pivot_t < 0.0:
			var w := bank.dot(-flat_right()) / maxf(vf, BANK_V1 * 0.5) * dt
			yaw += w
			yaw_target += w
		bank -= hv.normalized() * side * BANK_BLEED  # a hard banked turn bleeds speed
	if assist:
		var ahead := ground_ahead()
		if climb:
			noe_agl = maxf(noe_agl, pos.y - ahead) + 34.0 * dt  # up from where you are, as C's drop: the ground fallen away, Space ends the sink at once (a player 2026-12-31)
		if sink:
			noe_agl = minf(noe_agl, agl) - 90.0 * dt  # drop from where you are, not from the setting (hard)
		noe_agl = clampf(noe_agl, 3.0, 1500.0)  # no artificial ceiling: the lasers are the ceiling
		var cap := _roof_cap()
		var e := pos.y - minf(ahead + noe_agl, cap)  # above the hold
		# (THE PULL-UP, 2026-11-05: a mountainside well above the hold (NOE_PULLUP_E) climbs at up to NOE_PULLUP_V, not
		# the usual 45: a 40-plus degree slope at speed, the climb to THE SEAWALL's lift pad, flown into otherwise)
		var want_vy := clampf(-e * 2.6, -85.0 if sink else -45.0, NOE_PULLUP_V if e < -NOE_PULLUP_E else 45.0)
		# Ground proximity: C slams it down, but never faster than the units can still stop in
		# the height that's left (less what the thrust's lag eats): it flares onto the deck.
		var room := maxf(e - maxf(-vel.y, 0.0) * NOE_FLARE_LAG, 0.0)
		want_vy = maxf(want_vy, -sqrt(2.0 * NOE_FLARE_DEC * room))
		if cap < INF:
			want_vy = minf(want_vy, sqrt(2.0 * NOE_ROOF_DEC * maxf(cap - pos.y - maxf(vel.y, 0.0) * NOE_FLARE_LAG, 0.0)))  # (and never up faster than it can stop under the rock)
		# (the lift banked into the turn is lift the assist hasn't got to hold you up with)
		return bank + Vector3(0, clampf(G + (want_vy - vel.y) * 6.0, -65.0 if sink else -35.0, G + 40.0 - side * BANK_SINK) - side * BANK_SINK * 0.25, 0)
	# (THE AIR'S GRIP, the Developer's playtest 2026-11-21, THE SEAWALL: "NOE assist off, pressed space once, now i just endlessly climb
	# altitude with space released", "same with C": with nothing damping it, a second of Space left ~+40 m/s bleeding off at the units'
	# 1.5 m/s/s shortfall, ~25 s of climb. The air now takes NOE_FREE_VDRAG of the vertical speed a second: Space held tops out near
	# 38 m/s, C near -76, and let go it eases back to the slow sink in about a second.)
	return bank + Vector3(0.0, up3.y * support + manual - vel.y * NOE_FREE_VDRAG, 0.0)


const NOE_FREE_VDRAG := 1.0  # /s
const CLIMB_CARRY_MAX := 25.0  # m/s: the most of a rise underfoot carried on as vertical speed


## THE LEDGE (the Developer's playtest 2026-11-06, #8: "walls still buggy, you walk off and immediately slam and hit the ground"):
## walked off a sheer drop (THE SEAWALL's 66 m), not jumped: the units light by themselves and let it down at LEDGE_V, under
## LAND_SAFE, for the propellant it costs; the pilot's own Space or C takes over at once.
const LEDGE_DROP := 8.0
const LEDGE_V := 15.0
const LEDGE_BURN := 1.2  # % a second
var _ledge := false


func _ground_contact(dt: float, prev_ground: float, prev_pos: Vector3) -> void:
	if _ledge:
		if grounded or noe or hover or propellant <= 0.0:
			_ledge = false
		elif vel.y < -LEDGE_V:
			vel.y = -LEDGE_V
			propellant = maxf(propellant - LEDGE_BURN * dt, 0.0)
	if hd_phase >= HardDash.PHASE_BURN and pos.y <= ground_h + 0.3 and _wl_terrain():
		return  # (THE LATCH: a hard dash into a cliff face)
	var hspeed := Vector2(vel.x, vel.z).length()
	if grounded and not noe:
		var drop := pos.y - ground_h
		var climb := (ground_h - prev_ground) / dt
		# (a sheer drop leaves the ground whatever the numbers say: "climb" there is -66 m in one frame, far below any vel.y, so
		# this read as still on the ground and pos.y = ground_h below put you on the beach at once: the Developer's playtest
		# 2026-11-06: "WALLS STILL BUGGY when falling off, you immediately end up on ground")
		if drop > 0.6 and (vel.y <= climb or drop > LEDGE_DROP):
			grounded = false  # terrain fell away: we leave the ground
			_ledge = drop > LEDGE_DROP  # (a sheer drop: the units catch it)
		else:
			if climb > hspeed * 0.9 and hspeed > 40.0:
				# Running into a bank: fast enough and it's a crash, otherwise it wrecks the legs.
				crash(hspeed * 0.55, "COLLISION")
				pos.x = prev_pos.x
				pos.z = prev_pos.z
				vel.x *= 0.3
				vel.z *= 0.3
			pos.y = ground_h
			# (the slope's climb carried on as vertical speed, capped: a step up (a ledge, the walkway, a machine set down on
			# a new floor) is a step, not a launch: 2026-11-05, 58 m between the spawn's ground and the launch tubes' floor
			# threw a TSF up at 3,125 m/s onto the hill over them)
			vel.y = minf(maxf(climb, 0.0), CLIMB_CARRY_MAX) * 0.9
		return
	if pos.y > ground_h:
		return
	var on_sea := noe and Terrain.water_depth(pos.x, pos.z) > 0.5  # (NOE's floor out there is the water)
	# (a tube's floor is flat: Terrain.normal is the hillside over it, so at the catapult's 150 m/s with terrain assist off every frame read as a crash: the Developer's playtest 2026-11-09, "uhhhh im destroyed")
	var n := Vector3.UP if on_sea or SeawallSite.tunnel_at(pos.x, pos.z, pos.y) > -INF or DriftCavern.floor_at(pos.x, pos.z, pos.y) > -INF else Terrain.normal(pos.x, pos.z)
	var vn := -vel.dot(n)
	pos.y = ground_h
	if noe:
		# (upside down, canopy-first into the dirt, was death at any touch over 12 m/s (43 km/h): list item 70, the Developer 2026-12-21,
		# "audit the map for anything that causes instant death crashes from any speed". It takes the crash by its speed into the ground
		# now, as right way up: lethal from CRASH_LETHAL)
		if vn > 6.0:
			crash(vn, "SEA COLLISION" if on_sea else "GROUND COLLISION")
			if not alive:
				return
		vel += n * maxf(vn, 0.0) * 1.2
		vel *= 1.0 - 0.6 * dt
		scraping = 1.0
		return
	if hover and hover_assist:
		# Skims off the ground; the jump units cushion it (a catch never hurts the legs).
		if vn > 4.0:
			jolt.emit(clampf(vn / 30.0, 0.15, 0.5))
		vel.y = maxf(vel.y, 0.0)
		return
	if hover:
		hover = false  # no assist: down on the legs (C, or the ground came up to meet it)
		landing = false
		catching = false
		catch_burn = false
	touchdown(vn)


## The sea (a zone with one, Terrain.sea_level). Wading: water round the legs drags at them, more
## the deeper it is. Deep: once the water's over the cockpit (FLOOD_SUB m above the feet) the
## hull floods; FLOOD_T seconds of it and the machine's lost. The jump units still lift it out
## (hover up): the HUD warns (flooding, 0..1) all the while.
const WADE_DRAG := 1.6  # 1/s of horizontal speed lost with the water at FLOOD_SUB
const FLOOD_SUB := 13.0  # m of water over the feet: the cockpit's under
const FLOOD_T := 7.0
var water_sub := 0.0  # m of water over the feet (0: dry, or flying over it)
var flooding := 0.0  # 0..1 how far the hull has flooded (lost at 1)


func _water_step(dt: float) -> void:
	if not Terrain.has_sea() or phase != "mech":
		water_sub = 0.0
		flooding = 0.0
		return
	water_sub = maxf(Terrain.sea_level - pos.y, 0.0) if Terrain.water_depth(pos.x, pos.z) > 0.0 else 0.0
	if water_sub <= 0.0:
		flooding = maxf(flooding - dt / FLOOD_T * 0.5, 0.0)
		return
	var k := clampf(water_sub / FLOOD_SUB, 0.0, 1.0)
	var drag := clampf(WADE_DRAG * k * dt, 0.0, 0.5)
	vel.x *= 1.0 - drag
	vel.z *= 1.0 - drag
	if water_sub > FLOOD_SUB:
		flooding = minf(flooding + dt / FLOOD_T, 1.0)
		if flooding >= 1.0 and alive:
			kill("FLOODED")
	else:
		flooding = maxf(flooding - dt / FLOOD_T * 0.5, 0.0)


## Jump mode: the feet hit the ground (terrain, or a roof or the bridge deck) at `vn` m/s.
func touchdown(vn: float) -> void:
	# Off the legs the arc runs on LEG_G, so the landing is judged by the height fallen (what the
	# rules were set for), not the faster speed it comes down at: a normal jump never hurts.
	_land(vn, vn * sqrt(G / LEG_G) if _leg_air and not jets_lit and not hover else vn)
	if not alive:
		return
	if legless() and not downed:
		# (no landing on the stumps, the Developer 2026-11-03: "you land but its a crash landing and you are
		# irrecoverable and have to eject": it goes over in a heap and never gets up; staying up means flying home)
		grounded = true
		jolt.emit(1.3)
		if Game.sfx:
			Game.sfx.play("metal_twist", 2.0, 0.05, 0.0, 0.8)
			Game.sfx.play("hull_tear", -2.0, 0.05, 0.0, 0.85)
		take_damage("torso", 8.0 + 2.0 * vn, "IMPACT")
		if alive:
			knock_down("LEGS", "", vel)
		return
	grounded = true
	_planted = true
	roll = 0.0
	vel.y = 0.0
	if _step_cd > HOP_CD:
		_step_cd = HOP_CD
	if _hopping and not jets_lit and not hover:
		vel.x *= HOP_PLANT  # the feet slam down and bite: the hop ends here, not in a long skid
		vel.z *= HOP_PLANT
	_hopping = false
	jets_lit = false
	_leg_air = false
	_ign_t = -1.0
	_ajet = 0.0
	_brake_t = 0.0
	_vcmd = 0


## Landing damage by vertical speed: a thud and a stomp up to LAND_SAFE, then the legs take it,
## both of them, more the harder it is; past LAND_HARD the hull too, and LAND_LETHAL kills.
## `hurt` is the speed the damage is judged by (the same fall at 1 g; see touchdown).
func _land(vn: float, hurt := -1.0) -> void:
	last_impact = vn
	if units_cut:
		LogBatch.out("UNITS CUT: landed at %.1f m/s (safe %.0f, lethal %.0f)" % [vn, LAND_SAFE, LAND_LETHAL])
	units_cut = false
	if not retro_stats.is_empty() and float(retro_stats["land"]) < 0.0:
		retro_stats["land"] = vn
		LogBatch.out("RETRO-BURN: landed at %.1f m/s (safe %.0f), spent %.1f propellant, the units %.0f hot at most, %.1f m/s down at most" % [vn, LAND_SAFE, float(retro_stats["prop"]), float(retro_stats["heat"]), float(retro_stats["max_down"])])
	landed.emit(vn)
	if vn < 2.5:
		return
	land_n += 1
	jolt.emit(clampf(vn / 17.0, 0.2, 0.95))  # fifty tonnes coming down: the whole frame takes it
	if vn > SHED_LAND_V:
		_shed(SHED_LAND * clampf(vn / 17.0, 0.0, 1.0))  # the slam can jar a clinger loose
	if vn > 6.0 and Game.sfx and Game.sfx.has("jump_land"):
		# The slam: ground thud, armour and joints crunching, the shock struts venting.
		Game.sfx.play("jump_land", clampf(vn / 4.0 - 4.0, -3.0, 4.0), 0.05, 0.0, 0.95 if vn > 12.0 else 1.05)
	else:
		_stomp(clampf(vn / 5.0 - 2.0, -3.0, 4.0))
	if hurt >= 0.0:
		vn = hurt
	if vn < LAND_SAFE:
		return
	if vn >= LAND_LETHAL:
		jolt.emit(1.5)
		_smash_seat("IMPACT")
		kill("IMPACT")
		return
	var k := clampf((vn - LAND_SAFE) / (LAND_HARD - LAND_SAFE), 0.0, 1.0)
	# A dangerously hard landing (the Developer 2026-10-15): the seat takes far more of it (the knees buckle,
	# the hull goes over: MechModel's hard landing), the frame groans.
	jolt.emit(1.0 + 0.5 * k)
	var cp = Game.weapons.cockpit if Game.weapons != null else null
	if cp != null:
		cp.head_vel += Vector3(0.0, -2.2 - 2.0 * k, -0.9 - 0.8 * k) * Game.settings.get("shake", 1.0)  # (dropped and thrown forward)
	if Game.sfx:
		Game.sfx.play("metal_twist", -2.0 + 4.0 * k, 0.05, 0.0, 0.8)
		if k > 0.4:
			Game.sfx.play("hull_tear", -8.0 + 6.0 * k, 0.05, 0.0, 0.85)
	take_damage("l_leg", 6.0 + 60.0 * k, "IMPACT")
	take_damage("r_leg", 6.0 + 60.0 * k, "IMPACT")
	if vn > LAND_HARD and alive:
		take_damage("torso", 90.0 * (vn - LAND_HARD) / (LAND_LETHAL - LAND_HARD), "IMPACT")


## Damage a component. "legs" picks a leg, "jump" a jump unit. Torso at zero kills the pilot.
## Front vs back: the chest is the thick armour round the cockpit; the back is thin plating over
## the spine and the hip jump units, the soft spot. `from_dir` (world, mech -> attacker) picks the
## side; zero means unknown (blasts, crashes, tests) and the hit lands as given.
const CHEST_ARMOUR := 0.6  # frontal torso hits do 60%
const BACK_VULN := 1.35  # rear torso hits do 135%, split between the back armour and a jump unit


func take_damage(part: String, amount: float, what: String, from_dir := Vector3.ZERO) -> void:
	if alive and phase == "mech" and amount > 0.0:
		BarkContext.note_hit(self)  # (THE BARK CONTEXT: "You're hit!" only after a hit; a test's invulnerable machine too)
		if invuln and not iframed():
			shrugged.emit(part, amount)
	if not alive or phase != "mech" or invuln or iframed(what):
		return
	DeathLog.hit(self, part, amount, what)  # (the BUG NOTE's DEATHS ring)
	if from_dir != Vector3.ZERO and (part == "torso" or part == "head"):
		var local := basis().inverse() * from_dir.normalized()  # the mech faces -Z
		if local.z < -0.35 and part == "torso":
			amount *= CHEST_ARMOUR
		elif local.z > 0.35:
			amount *= BACK_VULN
			var unit := "r_jump" if local.x > 0.0 else "l_jump"
			if float(parts[unit]) > 0.0:
				take_damage(unit, amount * 0.35, what)  # the hip units take the edge of it
				amount *= 0.65
			if float(parts["back"]) > 0.0:
				var soaked := minf(float(parts["back"]), amount)
				_hit_part("back", soaked, what)
				amount -= soaked  # whatever the back plate can't stop goes into the hull
				if amount <= 0.0:
					return
			else:
				amount *= 1.4  # plating gone: straight into the spine and the cockpit
			part = "torso"
	_hit_part(part, amount, what)
	_pintle_share(part, amount, what, from_dir)


## A share of an upper-body hit reaches the pintle beside it (see PINTLE_SHARE_*). The Grappler's
## blows name their pintle hits themselves (Swarm.grapple_parts), so they're skipped here.
func _pintle_share(part: String, amount: float, what: String, from_dir: Vector3) -> void:
	if not alive or phase != "mech" or not pintles_fitted or what == "GRAPPLER-CLASS":
		return
	var r := pintle_hit(part, amount, what, basis().inverse() * from_dir if from_dir != Vector3.ZERO else Vector3.ZERO)
	if not r.is_empty() and float(parts[r[0]]) > 0.0:
		_hit_part(r[0], r[1], what)


## [pintle part, damage] an upper-body hit sends to a pintle, or [] (PilotMech and Wingman).
## local_from: where the hit came from in the hull's frame (zero: unknown, a side at random).
static func pintle_hit(part: String, amount: float, what: String, local_from := Vector3.ZERO) -> Array:
	if not part in ["l_arm", "r_arm", "head", "torso", "back"]:
		return []
	var side := ("r_pintle" if local_from.x > 0.0 else "l_pintle") if absf(local_from.x) > 0.01 \
		else ("l_pintle" if randf() < 0.5 else "r_pintle")
	if (what == DeathCause.OVERRUN or DeathCause.which(what) in ["tank", "warrior", "herd"]) and amount < 2.0:
		return [side, amount * PINTLE_GNAW]  # gnawing at the upper hull: the mounts too
	match part:
		"l_arm", "r_arm":
			return [part.substr(0, 1) + "_pintle", amount * PINTLE_SHARE_ARM]
		"head":
			return [side, amount * PINTLE_SHARE_HEAD]
	if amount >= PINTLE_HEAVY:
		return [side, amount * PINTLE_SHARE_TORSO]
	return []


func _hit_part(part: String, amount: float, what: String) -> void:
	if not alive or phase != "mech":
		return
	if part == "legs":
		part = "l_leg" if randf() < 0.5 else "r_leg"
	elif part == "jump":
		part = "l_jump" if randf() < 0.5 else "r_jump"
	if part.ends_with("_pintle"):
		if not pintles_fitted or float(parts[part]) <= 0.0:
			return  # (a torn-off pintle's stalk: nothing left there to hit, and it isn't the hull)
	elif float(parts[part]) <= 0.0 and part != "torso":
		part = "torso"  # nothing left there: it goes into the hull
	var was := float(parts[part])
	parts[part] = maxf(was - amount, 0.0)
	if part.ends_with("_leg") and float(parts[part]) < LEG_FLOOR and was > LEG_FLOOR:
		# (a sound leg hangs on, crippled; the rest of it into the hips and the hull, and a heavy one throws it about)
		var held := LEG_FLOOR
		var spill := (held - float(parts[part])) * LEG_SPILL
		parts[part] = held
		if amount >= SEVER_MIN and not grounded and tumble_t <= 0.0:
			throw_tumble(Vector3(0, randf_range(2.0, 5.0), 0), (1.0 if randf() < 0.5 else -1.0) * randf_range(3.0, 5.5), randf_range(0.7, 1.1), what)
		if spill > 0.5:
			_hit_part("torso", spill, what)
			if not alive:
				return
	if downed and part == "torso" and DeathCause.family(what) == "devoured":
		# (the Developer 2026-10-29, "died to devour here but didn't get breached": bites on a torn-off leg or
		# pintle went into the hull and took it to 0, past the hatch. Down, Tank- and Soldier-class teeth stop at
		# the chest armour's floor: the hatch is the crew's to pry (LastResort.breach_work), and the breach plays)
		parts[part] = maxf(float(parts[part]), minf(was, LastResort.torso_floor(part_max("torso"))))
	if sd_hold and was > 0.0:
		parts[part] = maxf(float(parts[part]), minf(was, float(part_hp[part]) * SD_FLOOR))  # (armed: it holds till the blast)
	damaged.emit(part, amount)
	if self == Game.player:
		EventLog.damage(part, was - float(parts[part]), what, float(parts[part]) / float(part_hp[part]))  # (the BUG NOTE's event ring)
		if amount >= HIT_NOTE_MIN and Time.get_ticks_msec() - _hit_by_ms > 400:
			note_hit(what)  # (a hard hit nobody named: by its cause)
		if not hits.is_empty() and Time.get_ticks_msec() - int(hits[-1][2]) < 400:
			hits[-1][1] = part_ratio("torso")  # (the torso after the blow, all its parts in)
			if hits[-1].size() > 3 and was > float(parts[part]):
				hits[-1][3][part] = float(hits[-1][3].get(part, 0.0)) + was - float(parts[part])
	jolt.emit(clampf(amount / (60.0 if part.ends_with("_pintle") else 30.0), 0.1, 1.2))
	if float(parts["torso"]) <= 0.0:
		kill(what)
		return
	if was > 0.0 and float(parts[part]) <= 0.0:
		if part_ratio("l_jump") <= 0.0 and part_ratio("r_jump") <= 0.0:
			jump_lost = true
			hover = false
		if part.ends_with("_leg"):
			_leg_tank_lost()
		part_destroyed.emit(part)
		if legless() and grounded and not hover and not noe:
			knock_down("LEGS")  # both legs gone under it: it goes over


## The model's fall now (MechModel.fall_kind): by cause, or the old reading of why.
func fall_kind_now() -> String:
	if fall_cause != "":
		return fall_cause
	return "pounce" if pinned else MechModel.fall_kind_for(down_why)


## Where the blow that put it down came from, in the model's frame (MechModel.fall_from; zero: unknown).
func fall_from_model() -> Vector3:
	return Basis(Vector3.UP, yaw).inverse() * -fall_push


## A Tank-class's leap landed on the hull (Swarm._pounce): shove (m/s, world, flat: a long fast
## leap only), k 0..1 how hard, n how many in this stack (landing together), stagger: the stack
## is enough to stagger it, at: where it struck (absolute). Felt more than it moves the machine.
func pounce_impact(shove: Vector3, k: float, n: int, stagger: bool, at: Vector3) -> void:
	if not alive or phase != "mech":
		return
	_pounce_ms = Time.get_ticks_msec()
	pounce_n += 1
	jolt.emit(clampf(0.2 + 0.75 * k + 0.12 * (n - 1), 0.2, 1.4))
	var local := basis().inverse() * (pos + Vector3(0, 8.0, 0) - at).normalized()  # (from the impact toward the cockpit)
	var cp = Game.weapons.cockpit if Game.weapons != null else null
	if cp != null:
		cp.head_vel += local * (0.35 + 0.9 * k) * Game.settings.get("shake", 1.0)  # thrown away from the side it hit
	if Game.weapons != null and Game.weapons.model != null:
		Game.weapons.model.impact(0.4 + 0.6 * k, -local)
	if downed or pinned:
		return
	vel += shove
	vel.y -= shove.length() * 0.3  # (it lands on top: a little down too)
	if stagger:
		# A pile landing together: the machine staggers under them (speed lost, a lurch).
		vel -= Vector3(vel.x, 0.0, vel.z) * 0.3
		jolt.emit(0.9)


## A Destroyer-class blow (DestroyerImpact: kind "destroyer_ram" / "destroyer_top", part the
## encoded shove, amount its severity): the parts it smashes (never spilling past a limb into the
## hull), the shove, and flat (stun) or down for good (knock_down: crippled, eject / self-destruct).
## Returns its band (DestroyerImpact.band: 0 a shove, 1 flat, 2 down for good), -1: nothing (the
## same collision seen twice, or out of the machine).
func destroyer_impact(kind: String, part: String, amount: float) -> int:
	if not alive or phase != "mech" or (invuln and not invuln_downs) or _dimp_t > 0.0 or iframed():
		return -1
	_dimp_t = DestroyerImpact.DEDUPE_MS / 1000.0
	# (the BUG NOTE's DEATHS ring: the blow's parts go in by apply_plan -> _hit_part, past take_damage's DeathLog.hit,
	# so a killing ram left no line there: playtest 2026-11-27 15:48 #1, only the shield's shove before it showed)
	DeathLog.note(self, "DESTROYER " + DestroyerImpact.band_name(kind, amount))
	var shove := DestroyerImpact.shove_of(part)
	var b := DestroyerImpact.band(kind, amount)
	var flying := kind == "destroyer_top" and (hover or noe or jets_lit)
	var fate := DestroyerImpact.top_fate(amount, DestroyerImpact.steep_of(part)) if flying else -1
	if flying:
		b = 2 if fate == 2 else 0  # (on its jets: THE THROW decides, below)
	var fk := "trample" if kind == "destroyer_top" else "ram"  # (run down, or rammed: MechModel's falls)
	if b == 2:
		knock_down("DESTROYER-CLASS", fk, shove)  # (over it goes, then the parts smash)
	if not invuln:
		var nl := DestroyerImpact.near_leg(part, shove, yaw)
		apply_plan(DestroyerImpact.plan(kind, amount, nl), "DESTROYER-CLASS", kind == "destroyer_top")
		if kind == "destroyer_top" and alive:  # (THE LEG RIP: the harder, the likelier a leg comes off whole)
			var rc := DestroyerImpact.rip_chance(amount)
			if randf() < rc:
				break_part(nl)
			if randf() < rc * DestroyerImpact.RIP_FAR:
				break_part("r_leg" if nl == "l_leg" else "l_leg")
	if not alive or phase != "mech":
		return b
	if legless() and not downed and (b >= 1 or (grounded and not hover and not noe)):
		knock_down("LEGS")  # (tripped with no legs left under it: it can't get up)
	if b == 1 and not downed:
		stun(DestroyerImpact.stun_time(kind, amount), fk, shove)
	elif pinned and stun_t > 0.0:
		stun_hit()
	vel = Vector3(vel.x, maxf(vel.y, 0.0), vel.z) * (0.5 if kind == "destroyer_top" else 0.2) + shove
	if shove.y > 0.0:
		grounded = false
	if fate == 1 and not downed:
		# (THE THROW, square on: knocked off its jets, slammed into the ground among them, flat for a while)
		vel.y = minf(vel.y, -12.0)
		stun(DestroyerImpact.stun_time(kind, amount) * 1.3, fk, shove)
		take_damage("torso", 6.0 + 10.0 * amount, "IMPACT")
	elif b == 0 and not grounded and not downed and not pinned:
		# (caught on its jets, a glancing hit: thrown - tumbling, THROWN above - and it catches itself)
		throw_tumble(Vector3.ZERO, (1.0 if randf() < 0.5 else -1.0) * randf_range(3.0, 6.0), randf_range(0.8, 1.3), "DESTROYER-CLASS")
	return b


## Damage by part ({part: amount}, DestroyerImpact.plan): each limb takes at most what's left of it
## (nothing spills into the hull); keep_core: the torso never below 1 hp from this.
func apply_plan(plan: Dictionary, what: String, keep_core := false) -> void:
	for pn in plan:
		if not alive or phase != "mech":
			return
		if not parts.has(pn) or (pn.ends_with("_pintle") and not pintles_fitted):
			continue
		var left := float(parts[pn])
		var dmg := float(plan[pn])
		if pn == "torso":
			if keep_core:
				dmg = minf(dmg, left - 1.0)
		elif left <= 0.0:
			continue
		elif not pn.ends_with("_leg"):
			dmg = minf(dmg, left)  # (a leg takes the blow whole: a sound one holds at LEG_FLOOR, the rest into the hull)
		if dmg > 0.0:
			_hit_part(pn, dmg, what)


## Destroy a part outright (tests).
func break_part(part: String) -> void:
	if part == "legs":
		break_part("l_leg")
		break_part("r_leg")
		return
	if part == "jump":
		break_part("l_jump")
		break_part("r_jump")
		return
	if parts.has(part) and float(parts[part]) > 0.0:
		take_damage(part, float(parts[part]), "OVERRUN")
		if part.ends_with("_leg") and float(parts[part]) > 0.0 and alive:
			take_damage(part, float(parts[part]), "OVERRUN")  # (a sound leg holds at LEG_FLOOR: the second blow takes it)


func legless() -> bool:
	return part_ratio("l_leg") <= 0.0 and part_ratio("r_leg") <= 0.0


func one_jump_lost() -> bool:
	return not jump_lost and (part_ratio("l_jump") <= 0.0 or part_ratio("r_jump") <= 0.0)


## Destroyed parts as bits (PART_BITS order), for the network and the models.
func broken_mask() -> int:
	return mask_of(parts)


static func mask_of(p: Dictionary) -> int:
	var m := 0
	for i in PART_BITS.size():
		if float(p.get(PART_BITS[i], 1.0)) <= 0.0:
			m |= 1 << i
	return m


## Badly enough hurt that bailing out (J) is allowed even without the self-destruct running.
func crippled() -> bool:
	return downed or jump_lost or legless() or part_ratio("torso") < 0.3 or latched >= 4


func part_ratio(part: String) -> float:
	if part.ends_with("_pintle") and not pintles_fitted:
		return -1.0  # (not fitted: the paperdoll leaves it out; it can't fire)
	return float(parts[part]) / float(part_hp[part])


## Pintle i (0 left, 1 right): 0 sound, 1 JAMMED, 2 torn off (LOST), -1 not fitted.
func pintle_state(i: int) -> int:
	if not pintles_fitted:
		return -1
	return pintle_state_of(parts, i, part_hp)


static func pintle_state_of(p: Dictionary, i: int, mx: Dictionary = PART_MAX) -> int:
	var pn: String = PINTLES[clampi(i, 0, 1)]
	var v := float(p.get(pn, mx[pn])) / float(mx[pn])
	return 2 if v <= 0.0 else (1 if v < PINTLE_JAM else 0)


## Both pintles' states as one small number for the network state and the models: 2 bits a side
## (left in bits 0-1, right in 2-3; see pintle_state).
static func pintle_bits_of(p: Dictionary, mx: Dictionary = PART_MAX) -> int:
	return pintle_state_of(p, 0, mx) | (pintle_state_of(p, 1, mx) << 2)


## How well the legs carry the mech (0..1); a destroyed leg leaves it limping.
func leg_factor() -> float:
	var nc := crippled_legs(parts)
	if nc > 0:
		# (a leg at its floor is dead weight: it drags, the other does the walking; the Developer 2026-11-03: "you can
		# stand awkwardly on it but it drags, you cant move very fast at all")
		return CRIPPLE_ONE if nc == 1 and part_ratio("l_leg") > 0.0 and part_ratio("r_leg") > 0.0 else CRIPPLE_BOTH
	# (a leg carries the full run till it's in the red, DamageHolo.CRITICAL; only then does it slow, down to its floor: the
	# Developer's playtest 2026-11-21, "damage to legs shouldnt effect run speed until legs are red")
	var f := (minf(part_ratio("l_leg") / DamageHolo.CRITICAL, 1.0) + minf(part_ratio("r_leg") / DamageHolo.CRITICAL, 1.0)) * 0.5
	if part_ratio("l_leg") <= 0.0 or part_ratio("r_leg") <= 0.0:
		f *= 0.5
	return 0.35 + 0.65 * f


## Jump unit output (0..1): damage and clinging BETA both sap it. One unit gone: well under half.
func thrust_factor() -> float:
	return _base_thrust() * load_sap(latched)


## The units' own output (damage only, no load).
func _base_thrust() -> float:
	if jump_lost:
		return 0.0
	var f := 0.35 + 0.65 * (part_ratio("l_jump") + part_ratio("r_jump")) * 0.5
	if one_jump_lost():
		f *= 0.6
	return f


## Turns and rolls under a load: the hull's slower to swing round with them hanging off it.
func _load_agility() -> float:
	return maxf(1.0 - LOAD_TURN * latched, 0.5)


## One rule for every crash, by impact speed (m/s): a jolt when slow, damage that scales with
## speed in between, and fatal past CRASH_LETHAL (~160 km/h straight in).
const CRASH_HARMLESS := 10.0
const CRASH_LETHAL := 44.0


func crash(speed: float, what: String) -> void:
	if speed < CRASH_HARMLESS:
		jolt.emit(clampf(speed / 25.0, 0.2, 0.6))
		return
	if speed >= CRASH_LETHAL:
		jolt.emit(1.5)
		_smash_seat(what)
		kill(what)
		return
	var k := (speed - CRASH_HARMLESS) / (CRASH_LETHAL - CRASH_HARMLESS)  # 0..1
	# (in the engine log, so a bug report shows where unexplained leg / pintle damage came from: the Developer
	# 2026-11-05, "startring missions heavily damaged")
	LogBatch.out("CRASH slot %s: %s at %.1f m/s (k %.2f) at (%.0f, %.0f, %.0f) agl %.1f, noe %s, vel (%.0f, %.0f, %.0f)" % [
		str(slot), what, speed, k, pos.x, pos.y, pos.z, pos.y - ground_h, noe, vel.x, vel.y, vel.z])
	take_damage("legs", 10.0 + 45.0 * k, what)  # (was 15 + 70 k: one glancing scrape off a Hive rock took a leg to its floor, the Developer's playtest 2026-11-21: "legs also still too fragile")
	# The cannons sticking out over the shoulders: only a hard crash (k past PINTLE_CRASH_FROM) reaches them. A scrape or a bump
	# is the feet and legs (the Developer 2026-12-10: "i seemed to have skim touched it and my pylons instantly broke": NOE over
	# low flat ground, a few degrees' rise against ~190 m/s reads as a 15-30 m/s impact, 10 + 40 k off each 60-point pylon)
	if k > PINTLE_CRASH_FROM:
		var kp := (k - PINTLE_CRASH_FROM) / (1.0 - PINTLE_CRASH_FROM)
		for pn in PINTLES:
			take_damage(pn, PINTLE_CRASH + PINTLE_CRASH_K * kp * randf_range(0.7, 1.0), what)
	if k > 0.4:
		take_damage("torso", 60.0 * (k - 0.4), what)


## A lethal collision (crash / the lethal landing) of this machine, the player's own, flown from the seat:
## the cockpit smashed in, then a quick fade to black (CockpitDeath.smash).
func _smash_seat(what: String) -> void:
	if self != Game.player or not alive or invuln or no_death or sd_hold or phase != "mech" or iframed(what):
		return
	if Training.is_sim(Game.mission_id):
		return  # (the simulator: the link drops and the step starts again, no crash scene: the Developer 2026-12-11)
	if CockpitDeath.inst != null and is_instance_valid(CockpitDeath.inst) and Game.death_scenes:
		CockpitDeath.inst.smash(what)


func kill(what: String) -> void:
	if not alive or invuln or (no_death or iframed(what) and what != "SELF-DESTRUCT"):
		return
	if sd_hold and phase == "mech" and what != "SELF-DESTRUCT":
		jolt.emit(1.2)  # (armed: whatever it was, the machine holds together till the countdown's done)
		return
	# (The Developer 2026-12-01 22:41 #1, "another death here that goes to static screen rather than a proper cockpit
	# crush death": a Grappler-class blow at 5 m in hover. Its killing blow this low bowls the machine over now too.)
	if not downed and phase == "mech" and what in ["DESTROYER-CLASS", "GRAPPLER-CLASS"] and (grounded or agl < CRUSH_DOWN_AGL) \
			and Game.last_resort != null and Game.last_resort.p == self and not Game.last_resort.crushing():
		# RUN DOWN ON ITS FEET (the Developer 2026-11-27, playtest 15:48 #1: "the destroyer hit should have resulted
		# in a knock down, or a crush death, not just instant static deathscreen"): a Destroyer-class blow that
		# finishes a machine standing (or just off the ground) bowls it over first, and it dies as a downed one does
		# under a Destroyer-class: the cockpit caving in (LastResort.crushed, below). As lethal as it was.
		knock_down(what, "ram" if what == "DESTROYER-CLASS" else "")
		LogBatch.out("RUN DOWN: a " + what + " blow finished the machine on its feet: knocked down%s" % (", crushed" if downed else " (not: dies at once)"))
	if phase == "mech" and what == DeathCause.LABEL["spire_breach"] and Game.last_resort != null and Game.last_resort.p == self:
		if Game.last_resort.crushed(what):
			return
	if downed and phase == "mech" and what in ["GRAPPLER-CLASS", "DESTROYER-CLASS"] and Game.last_resort != null 			and Game.last_resort.p == self and Game.last_resort.crushed(what):
		return  # (lying there under it: the cockpit caves in first, LastResort.crushed / CockpitDeath)
	if phase == "mech" and what != "SELF-DESTRUCT" and Game.last_resort != null and Game.last_resort.p == self and Game.last_resort.crushing():
		return  # (already caving in: a bite or the hull's fall on a pintle cut the crush short, as OVERRUN / FALL)
	DeathLog.died(self, DeathCause.normalize(what))
	alive = false
	cause = DeathCause.normalize(what)  # (GRAPPLER-CLASS / DESTROYER-CLASS -> CRUSHED: ..., the record's label)
	throttle = 0.0
	died.emit(cause)


## Propellant used, scaled by the sortie's tank size (burn_scale).
func _burn(amount: float) -> void:
	propellant = maxf(propellant - amount * burn_scale * mv_burn * imbalance_burn(parts), 0.0)
