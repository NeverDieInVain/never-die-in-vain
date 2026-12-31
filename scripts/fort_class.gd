class_name FortClass
extends Node3D
## The Fort-class BETA (2026-10-17; tools/blender/fort_v1.py): a 66 m eight-legged fortress, one creature
## drawn on its own (shaders/fort.gdshader on its VAT pack, assets/beta/vat/fort_*), walking at its prey
## and standing off to fight with its stinger (the Developer 2026-10-17: "it should shoot out and be able
## to move around in a front arc around the fort class, around the side slightly too but not the rear").
##
## The stinger: a fleshy cord (assets/beta/fort/fort_tentacle.glb, bent along a curve by
## shaders/fort_tentacle.gdshader) shot out of the abdomen's tip at a TSF in its arc (ARC each side of
## its heading: all round but a narrow cone behind it) between R_MIN and R_MAX.
##   AIM (AIM_T): the abdomen's red spike shoots out on its cord (the model's own spike hidden while it's
##     out: the cord's barb is the same spike, fort_v1.py model_spike) and sways round, tracking the TSF. At
##     WARN_T, about to strike: the barb gets the red priority-target brackets the Laser-class get (Hud.
##     _priority_targets) and STRIKE IMMINENT, with a warning tone (the Developer 2026-10-17).
##     Its aim homes on the TSF the whole time, through the strike (aim_pt): every bit of motion toward or away
##     from the barb at once (flying straight at it, or away, never helps), across its line only at up to
##     TRACK_V. The dodge is out-running that sideways (the Developer 2026-10-17: "it will get you just with
##     normal jump mode flight, you need to move fast ... shift or high speed noe"): standing, walking, running
##     on the legs (33 m/s), jump-mode flight on WASD (70) all get spiked; Shift in jump mode (to 105) held across
##     its line from the warning, or NOE at speed (cruise ~155, boost ~270), leaves the aim behind - more than
##     IMPALE_R off it at the blow and it misses (within SLAM_R, the cord still slams you).
##   STRIKE (STRIKE_T): it lunges at that spot. A TSF whose cockpit is still within IMPALE_R of it is
##     IMPALED: instant death (yours: CockpitDeath.impale, the stinger through the screen, acid; a wingman's:
##     run through, lifted on the barb, flung aside, seen from outside). Within SLAM_R the cord's weight
##     SLAMS it: in the air a huge shove sideways, on the ground knocked flat, and damage. Else it buries
##     itself in the dirt where you were.
##   Then it pulls back in (RETRACT_T) and waits STING_REST (a slap then, the stinger again after STAB_COOL).
##
## Its damage (the Developer 2026-10-17: "pretty much unkillable right now"): a round into a knee ring does all
## its damage to that knee (KNEE_HP); into a leg anywhere else, LEG_K of it to that leg's knee; into its hide
## (body, head, abdomen), HIDE_K of it to the body (BODY_HP: down, all of it). Splash hurts it too (Swarm.
## splash_hit -> splash: knees and body in reach, falling off). The Type-79 takes a leg off at the knee in one
## cut through a knee, generously (sword_cut: a swing or an NOE pass at its height). The HUD marks the knees
## within KNEE_MARK_R (draw_hud). Its weak spots: the pink knee joints (the Developer 2026-10-17: "those knee joints should be destroyable
## severing the leg, destroy 3 on one side and the fort class falls to the ground slumped over and cannot
## walk any more (the stabber can still attack)"). Its hide and legs stop rounds (weapons.gd: FortClass.trace_all
## / hit) and shrug them off; a knee (KNEE_R round the ring) takes KNEE_HP, then the leg below it
## comes off (the shin falls away, the stump closes up), and it limps (LIMP slower a leg). Three gone on one
## side and it goes down, slumped onto that side, never to walk or turn again: the stinger still strikes
## round its fixed front arc. Down, its body can be shot to death (BODY_HP): mostly dealt with by then.
## In a sortie (THE NEW STRAINS, data/sorties/strains.json, main.gd _spawn_forts): ASLEEP until a pilot is within wake_r
## (it stands, breathing; then it walks at them), never on the water.
## Online (2026-10-23): the host decides (where it walks, what it strikes at, its knees and its body): it tells the rest
## by Net fx "ft" every NET_EVERY s (a: x, z, yaw; b: state code + 8 dead + 16 awake, the target's slot, the severed legs)
## and its blows on another human's machine by "ftk" (a: slot, 0 impale / 1 slam; b: the shove); a client's pilot is
## prey too. A client's Fort follows the host's (its stinger's motion its own, no blow of its own); its rounds, cuts and
## splash go to the host as "fthit" (a: leg, damage, 0 hide / 1 knee / 2 leg / 3 a cut through that knee).
## SEVERAL AT ONCE (2026-11-04: a strain roll can field 2-3): FortClass.all, each with its net_id (its place in the
## mission's "forts", the same on every machine), carried in every fx: "ft" b.z + 1024 x id, "fthit" a.z + 4 x id,
## "ftk" a.z = id. Rounds / splash / cuts test each (trace_all, splash_all, sword_cut_all; each one's quick reject
## first), the HUD each within KNEE_MARK_R (draw_all); nearest(at) for whoever wants just the one.

const TENT_LEN := 40.0  # (fort_v1.py TENT_LEN: the cord at rest, stretched out to its target)
const JOINTS := 15
const STING_LEN := 7.71  # the barb beyond the cord's last joint, to its point (fort_v1.py: the point at y 47.71, the cord 40)
const STING_FROM := 39.5  # (fort_v1.py SPIKE_AT: where the barb is set on the cord)
const R_MIN := 18.0  # m from the Fort's centre: under it, out of the stinger's reach
const R_MAX := 120.0  # m from the abdomen's tip (105 until 2026-12-27, the Developer: "slightly further reach")
const ARC := 2.7  # rad each side of its heading (155 degrees: all round but a narrow cone behind it, 50 degrees across, the
# tail's blind spot; the stinger's and the slap's both: the Developer 2026-11-17, "restrict the tail attacks so there is a
# narrow cone behind the fort that is relatively safe"; 1.92, 110 degrees, the front and flanks only until then)
const AIM_T := 1.6
const WARN_T := 0.85  # STRIKE IMMINENT: the brackets on the barb (0.95 s before the blow)
const LOCK_T := WARN_T  # (before it the aim can still be given up: out of reach, it pulls back in)
const KEEP := 15.0  # m: how far past its reach (in_reach) it holds on to a target it has, before the lock and after it
const STRIKE_T := 0.2
const TRACK_V := 72.0  # m/s the aim follows a TSF across the barb's line (along it: all of it). Jump mode on WASD
# (70) can't out-run it; Shift from that at the warning (to 105) ends ~12 m off (tested), NOE (~155 / ~270) far more
const MISS_HOLD := 0.75
const RETRACT_T := 1.0
const COOL_T := 3.5
const IMPALE_R := 6.5  # m from the cockpit to the spot it struck at: run through (a walk doesn't clear it)
const SLAM_R := 11.0  # m: the cord slams into it
const SLAM_SHOVE := 38.0  # m/s sideways in the air
static var SLAM_DMG: float = BetaKinds.num("fort.attack.slam", 30.0)  # (BETA KINDS: data/beta_kinds.json, as the hp and armour below)
const WALK_V := 5.0  # m/s (the walk cycle's 13 m stride every 2.6 s)
const TURN_V := 0.22  # rad/s
const STAND_OFF := 70.0  # m: it stops there to fight
const TORSO := Vector3(0, 13, 0)  # a TSF's cockpit above its feet
static var KNEE_HP: float = BetaKinds.num("fort.armour.knee_hp", 120.0)  # (the 36 mm: 1.5 a round, 18 a second a gun; the 120 mm: 20 a slug: six)
static var LEG_K: float = BetaKinds.num("fort.armour.leg_k", 0.35)  # of a round's damage into a leg (not its knee) that goes to that leg's knee
static var HIDE_K: float = BetaKinds.num("fort.armour.hide_k", 0.5)  # of a round's damage into its hide standing (down: all of it)
static var SOAK: Vector2 = BetaKinds.soak_of("fort")  # (BETA ARMOUR: a mod's flat soak off each hit on its body; the knees keep KNEE_HP)
const KNEE_MARK_R := 900.0  # m: the HUD marks its knees inside this
const SWORD_KNEE_R := 8.0  # m round a knee's ring the sword's blade takes the leg off (rounds: KNEE_R)
const KNEE_R := 2.4  # m round a knee's ring that counts as the knee (2.8 until 2026-12-30, with LEG_HIT_R; the Developer 2026-11-18: "enlarge the hitbox slightly"; 2.0 from 2026-11-13: "way too large ...
# no larger than the model": the mesh's knee slice is ~1.4-2.5 m round its middle; 4.5 until then, 2.8 briefly); centred on the
# leg's middle (_ring_track). The sword's SWORD_KNEE_R unchanged.
## A leg's shin and thigh as rounds meet them (trace(); native/swarm/src/fort_trace.cpp has the same numbers): as thick as
## the mesh (the Developer 2026-11-13, "shrink to match the model": the shin ~0.6-1.5 m round, tapering, the thigh ~2.2;
## 2.2 and 2.6 until then). Back to 2.2 / 2.6, wider than the mesh, for rounds only (the Developer 2026-11-21: "fort class
## are impossible to shoot with 120mm, they need their old hitboxes back on the legs (it was wider than the model) but also
## keeping the cylindrical nature so the length up is shootable"): the thigh's tube to the body (_knee_tube) rides on [1].
## The collision keeps the mesh's thickness (COL_LEG_R).
## Slimmer again (the Developer 2026-12-30: "shrink the leg hitboxes for guns to whatever you feel is realistic, hard, but not
## unfair"): between the two, a little wider than the mesh. The shin 1.7 (2.2 before, 1.3 too thin for the 120 mm), the thigh 2.3.
const LEG_HIT_R := [1.7, 2.3]
static var BODY_HP: float = BetaKinds.num("fort.hp", 1500.0)  # (standing it takes HIDE_K of a hit: ~4 min of rifles alone, ~1 min of the 120 mm; down, all of it)
const LIMP := 0.2  # the walk's speed lost a leg gone
const LEG_NAMES := ["L0", "L1", "L2", "L3", "R0", "R1", "R2", "R3"]
## The leg stab: a front leg hoisted high over anything low near the front feet (the tell: STAB_BLOW s), then
## driven down at that spot (fort_v1.py stab_l / stab_r). Within STAB_HIT of it: run through (a TSF wrecked,
## you from the seat: CockpitDeath.smash; a ground unit gone); within STAB_NEAR: the blow knocks it flat.
## Anything in the air above STAB_LOW is out of its reach; anything that gets clear in the wind-up is missed.
const STAB_REACH := 16.0  # m from a front foot's strike spot it starts a stab on
const STAB_LOW := 9.0  # m above the ground: no higher
const STAB_BLOW := 1.15  # s in (fort_v1.py STAB_WIND + 0.15)
const STAB_HIT := 5.0
const STAB_NEAR := 12.0
const STAB_CD := 2.5
## fort_v1.py LEGS (Blender: foot, a point on the leg at z 26), its knee at KNEE_Y up the same line.
const LEGS := [[-34.8, -14.3, -24.1, -13.9], [-34.1, -2.9, -25.6, -5.7], [-29.4, 6.0, -23.9, 2.4], [-26.6, 13.4, -24.3, 9.9],
	[26.9, -15.3, 15.2, -16.7], [32.4, -2.9, 19.2, -7.8], [32.5, 2.8, 21.7, -0.5], [32.8, 11.5, 24.3, 8.2]]
const KNEE_Y := 30.0
const HIP_Y := 42.0  # (fort_v1.py HIP_Z: where the thigh bone starts, up the leg's line)
## Its hide as spheres (its own frame: centre, radius): the body, the head, the abdomen under it.
const HIDE := [[Vector3(0, 48, 8), 13.0], [Vector3(0, 48, -6), 13.0], [Vector3(0, 46, -24), 9.0], [Vector3(0, 22, -6), 8.0]]
## THE CARCASS (a player 2026-12-14: "fort class bodies still persist at being their max height when dead, crashed into one when
## i was ... like 10 meters above it"): HIDE is where it stands (its top at 61 m), and a dead one, drawn 26 m high, kept it. Down or
## dead it's these spheres instead: fitted to its mesh as it lies at the end of the death (the body's slab, the head, the arch
## of its legs over the back, the abdomen under it; within ~2 m of it nearly everywhere), each carried through the fall by its
## own part's vertices (_low_tr). [centre, radius, the mesh groups it rides with: 1 body, 2 head, 3 abdomen, 10+ the legs]
const LOW_DEEP := 5.0  # m: further in than this one isn't pushed (it came down on whoever was under it: they walk out)
const LOW_HIDE := [[Vector3(-20, 14, -15), 11.0, [1]], [Vector3(-5, 13, -14), 11.0, [1]], [Vector3(10, 12, -15), 11.0, [1]],
	[Vector3(-20, 14, 2), 11.5, [1]], [Vector3(14, 12, 2), 11.0, [1]], [Vector3(-8, 18, -31), 10.5, [2]], [Vector3(8, 14, -28), 9.0, [2]],
	[Vector3(-12, 24, 0), 10.0, [10, 11, 12, 13]], [Vector3(1, 11, 4), 10.0, [3]]]
## THE THROAT (its weak spot for the 120 mm): the underside where the head (fort_v1.py HEAD: z -14 to -34 at y 48) meets
## the body, under the stinger's and the stab's reach: get beneath its head and put NECK_KILLS 120 mm rounds up into it.
const NECK := Vector3(0, 38, -17)
const NECK_R := 8.0  # m round NECK a round's strike point counts (the hide's surface there: y ~35-41)
const NECK_DMG := 20.0  # a round this heavy (the 120 mm's 20; APFSDS 300) counts; the 36 mm doesn't
const NECK_KILLS := 4

static var all: Array[FortClass] = []
static var last_col_leg := false  # (and whether it was a leg of one still up, not its hide: Main._sword_side_leg)
static var last_col: FortClass = null  # (collide_all's: whose it was)
static var _track_once := {}  # (_build_track's results: the same for every Fort-class)
static var _sk_frame := -1  # (trace_all's world-space skip: the tick its spheres are for)
static var _sk_c := PackedVector3Array()
static var _sk_r := PackedFloat32Array()
var net_id := 0  # (its place in the mission's "forts": main.gd _spawn_forts)
const NET_EVERY := 0.2
const ST_CODE := {"walk": 0, "aim": 1, "strike": 2, "hold": 3, "impale": 4, "retract": 5, "coil": 6, "slap": 7, "acid": 8}
## The tail slap (the Developer 2026-10-30: "a slap ... if you get slapped you get damaged (pretty heavily if near the
## barb) but it's not a 1 shot. Should send you careening chaotically like a destroyer hit, maybe slamming you to the
## ground for more damage depending on the angle"): for prey close in (within SLAP_R of the abdomen's tip, round its
## front and flanks), now and then instead of the stinger. COIL (SLAP_WIND, the tell): the cord drawn out and wound
## round to one side of its prey, the body turned away and crouched (fort_v1.py slap_r / slap_l); SLAP (SLAP_SWEEP):
## the cord swept round through it, level at a machine on the ground, coming down across one in the air. Caught on the
## cord, SLAP_DMG; within SLAP_BARB_R of the barb, SLAP_BARB_DMG; and thrown (PilotMech.throw_tumble: careening,
## the controls gone, a hard landing slamming it into the ground: _tumble_step) the way the cord went - down into the
## ground from the overhead one.
const SLAP_R := 64.0  # m (flat) from the abdomen's tip (52 until 2026-11-11: too close in ever to see it)
const SLAP_SHARE := 0.5  # of its attacks on prey that close in its stinger's arc, the stab ready (outside the arc: always the slap)
## The stab is its special (the Developer 2026-11-11: "stab is like its special move, slap is like a general combat move"):
## after one, STAB_COOL s before the next; meanwhile it slaps whatever comes close.
const STAB_COOL := Vector2(7.0, 9.0)  # (the Developer 2026-11-17: "more like 8 seconds"; 10-16 until then)
var _stab_cool := 0.0
## After the stinger (struck or dodged) it's ready to slap again STING_REST s after it pulls back, not COOL_T (the Developer
## 2026-11-17: "right now you juke the stab and its defenceless", "it can slap inbetween stabs").
const STING_REST := Vector2(0.8, 1.3)
## After a slap (the Developer 2026-12-27: "reduce cooldown on the non-lethal tentacle slap so they are much more dangerous to be near
## ... low damage but slams the TSF around a bit"; COOL_T, 3.5-5 s, until then): one about every 3.3 s with its wind-up and pull back.
const SLAP_REST := Vector2(1.0, 1.8)
var _slapped := false  # (... the slap)
var _sting := false  # (the attack it's pulling back from is the stinger)
const SLAP_WIND := 0.65  # (fort_v1.py SLAP_WIND)
const SLAP_SWEEP := 0.3
const SLAP_END := 1.9  # (fort_v1.py SLAP_T: the body's cycle)
const SLAP_ARC := 2.3  # rad: the whole sweep, wound back from its prey's bearing 0.55 of it, on past it the rest
const SLAP_HIT_R := 7.0  # m off the cord
const SLAP_BARB_R := 6.0  # m back along the cord from the barb's point (with the sweep's reach SLAP_PAST past its prey:
# where it stands it takes the cord; backing off from the tell, into the barb)
const SLAP_PAST := 8.0  # m the barb sweeps beyond its prey
const SLAP_DMG := 12.0  # (35 until 2026-12-27; what the ground does to one slammed into it is on top)
const SLAP_BARB_DMG := 25.0  # (80 until 2026-12-27; the hull's 150)
const SLAP_SHOVE := 40.0  # m/s the way the cord went
const SLAP_LIFT := 8.0  # m/s up from the level one
const SLAP_DOWN := 24.0  # m/s down from the overhead one (into the ground: the landing's slam)
const SLAP_HIGH := 6.0  # m: prey higher than this off the ground gets it overhead
const SLAP_CYC_FLIP := false
## Allied ground units (is_unit): the stinger runs one through (UNIT_KILL: wrecked); the cord's slam and the slap
## near one hurt it hard.
const UNIT_UP := 2.5  # m: what it aims at on one, over its base
const UNIT_NEARER := 0.5  # a unit this much nearer than the nearest pilot in reach is taken instead
const UNIT_KILL := 999.0
const UNIT_SLAM_DMG := 120.0
const UNIT_SLAP_DMG := 150.0
const UNIT_SLAP_BARB_DMG := 400.0
## The acid mist (the Developer 2026-10-30: "some kind of acid attack where it mists acid from its head somewhere, used
## for eventually melting defensive walls"): at fortifications in front of it (ACID_KINDS first; any allied unit now and
## then) between ACID_MIN and ACID_MAX of it. The head drawn up and back (ACID_WIND, the tell: fort_v1.py "acid"), then
## a mist thrown from its mouth over the spot for ACID_SPRAY, leaving a cloud there (ACID_CLOUD_T, ACID_CLOUD_R). In it,
## structures and vehicles eat ACID_UNIT_DPS whatever their armour (kind "acid": it eats armour); a TSF ACID_TSF_DPS
## (light: its plating), and your canopy streaked and running with it (_acid_screen) while you're in it.
const ACID_KINDS := ["bunker", "pillbox", "heavy", "wall"]
const ACID_MIN := 25.0
const ACID_MAX := 95.0
const ACID_FRONT := 0.75  # rad either side of its heading
const ACID_SHARE := 0.7  # of its attacks on an ACID_KINDS target (else 0.25)
const ACID_WIND := 0.7  # (fort_v1.py ACID_WIND)
const ACID_SPRAY := 2.2
const ACID_END := 3.8  # (fort_v1.py ACID_T)
const ACID_CLOUD_T := 7.0  # s it lingers after the spray
const ACID_CLOUD_R := 16.0
const ACID_CLOUD_H := 20.0  # m up it reaches
const ACID_UNIT_DPS := 24.0  # (a bunker's 150: ~6 s in it)
const ACID_TSF_DPS := 4.0  # (the torso; the legs half that each)
const MOUTH := Vector3(-9.7, 42, -38)  # its frame, at rest: the jaw, low on the front of the head (the Developer 2026-11-05: was a fixed spot inside the skull; mouth(): the head vertex nearest this)  # (fort_v1.py slap_r: wound to the model's +x; true if that is its left here)
var awake := true
var wake_r := 0.0  # m: asleep (standing) until a pilot's this close (0: awake from the start)
## THE MARCH (REFUGEE (NEW)'s Fort-class roll, docs/missions/minato_evac_design.md: "it walks in from inland, slow and
## visible from a long way off ... it drives into the town unless 4 TSFs bring it down"): a goal it walks on for once
## marching (the story's "fort_go" cue), turning on a pilot only within hunt_r and back to the march when there's none.
var goal := Vector3.INF
const SPIRE_R := 18.0  # m from its middle a Hive's spire is kept: its legs may still touch the rock
var hunt_r := INF
var marching := false
## UNDER THE SEA (THE SEAWALL, the Developer 2026-11-05: "the fort class are on the beach, right from the start, but dont
## move or attack"): one waiting for its "fort_go" is out of the world: hidden, never ticking, never hit (no trace, splash,
## sword or nearest). surface_at() brings it up out in the surf when it's sent, to wade up the beach (its height follows the
## seabed up: it rises out of the water). The host's call; the clients follow its net state (code bit 128).
var submerged := false
var surf := 0.0  # m out to sea from where it waits that it comes up (0: never under)


func submerge() -> void:
	submerged = true
	visible = false


## (the Developer's playtest 2026-11-28 #3, "fort class spawned in from nowhere, they should emerge from the sea": the waiting spots are
## pulled onto dry land (main._strain_dry) and "surf" is 100 m, so they came up on the dry beach in full view. Now on out, away from
## the goal, till the sea's SURF_DEPTH deep (the bay's shelf drops to ~55 m some 700 m past the waterline; the fleet's "forts" aim
## starts at z -10500, just there): it rises out of the water as it wades in up the seabed. SURF_MAX m at the most.)
const SURF_DEPTH := 40.0
const SURF_MAX := 1800.0
const SURF_STEP := 20.0


func surface_at(at: Vector3) -> void:
	submerged = false
	if goal != Vector3.INF and Terrain.water_depth(at.x, at.z) < SURF_DEPTH:
		var out := Vector3(at.x - goal.x, 0.0, at.z - goal.z).normalized()
		if out != Vector3.ZERO:
			var q := at
			var deep := at
			var best := Terrain.water_depth(at.x, at.z)
			var d := 0.0
			while d < SURF_MAX:
				d += SURF_STEP
				q = at + out * d
				var wd := Terrain.water_depth(q.x, q.z)
				if wd > best:
					best = wd
					deep = q
				if wd >= SURF_DEPTH:
					break
			at = deep  # (the deepest it found on the way, if never SURF_DEPTH)
	pos = Vector3(at.x, _gy(at.x, at.z), at.z)
	var to := goal - pos if goal != Vector3.INF else Vector3.FORWARD
	yaw = atan2(-to.x, -to.z)
	position = pos
	rotation = Vector3(0, yaw, 0)
	visible = true
	_net_send(0.0, true)
	LogBatch.out("FORT-CLASS #%d surfaces at (%.0f, %.0f)" % [net_id, pos.x, pos.z])
var _wake_t := 0.0
var _net_t := 0.0
var _net_pos := Vector3.ZERO
var _net_yaw := 0.0
var _net_has := false
var _net_code := 0

var m  # main.gd
var pos := Vector3.ZERO
var yaw := 0.0  # forward is -Z at 0, as the TSFs
var vat := {}
var _cyc := {}  # name -> index
var _len := {}  # name -> s
var _track := PackedVector3Array()  # the abdomen's red spike's point, every baked frame (the Fort's frame)
var _barb_mid_tr := PackedVector3Array()  # the barb's middle, every baked frame (cord_root)
var _point_tr := PackedVector3Array()  # the barb's point, every baked frame (cord_dir)
var _mouth_tr := PackedVector3Array()  # the jaw, every baked frame (mouth())
var _track_base := PackedVector3Array()  # the spike's base, where it sits on the abdomen (its direction: base -> point)
var _spike_len := 8.2  # m from its base to its point (the model's)
var _spike_vs := PackedInt32Array()  # its vertices: hidden while the cord is out (fort.gdshader leg 9)
var _knee_tr: Array = []  # per leg: its knee ring through every frame
var _foot_tr: Array = []  # per leg: its foot
var _low_tr: Array = []  # LOW_HIDE's spheres' centres, through every frame
var _hip_tr: Array = []  # per leg: where its thigh bone starts (HIP_Y up it; the tests' skeleton)
var knee_hp: Array = []
var severed := 0  # bit per leg (LEG_NAMES)
var _pieces: Array = []  # (the severed shins: _pieces_tick)
var down := false  # three gone on one side: slumped, never walks again
var _down_t := 0.0
var _down_side := 0.0  # -1 left, 1 right
var body_hp := BODY_HP
# (its own numbers: the class's, unless a big BETA for mods set them before it came in: BigFortLaser)
var body_max := BODY_HP
var knee_max := KNEE_HP
var hide_k := HIDE_K
var slam_dmg := SLAM_DMG
# (and its own body, for one with another model: its hide's spheres, riding on _low_tr in every pose, not only down)
var own_body := false
var hide_s: Array = HIDE
var neck_at := NECK
var dead := false
var _dead_t := 0.0
var _hurt := 0.0
var _gore_t := 0.0
var _ca := 0  # the pose: cycle a at phase ua, b at ub, b's weight kb (the shader's and the tracks')
var _ua := 0.0
var _cb := 1
var _ub := 0.0
var _kb := 0.0
var _cycs: Array = []  # the cycles' (start, frames, loop)
var body: MeshInstance3D
var _mat: ShaderMaterial
var tent: MeshInstance3D
var _tmat: ShaderMaterial
var _drip: CPUParticles3D
var _leg_tex: ImageTexture

var state := "walk"  # walk | aim | strike | hold | impale | retract
var st := 0.0
var cool := 2.0
var target: Object = null  # PilotMech | Wingman
var lock := Vector3.ZERO
var aim_pt := Vector3.ZERO  # where the barb is going: homing on the target (_home_aim)
var lock_dir := Vector3.FORWARD
var poise := Vector3.ZERO
var strike_end := Vector3.ZERO
var tip := Vector3.ZERO  # the stinger's point (world)
var tip_dir := Vector3.UP
var ext := 0.0  # 0 in .. 1 out
var victim: Object = null
var _from_tip := Vector3.ZERO
var _from_dir := Vector3.UP
var _prev_tip := Vector3.ZERO
var _tip_v := Vector3.ZERO
var _toss_side := 1.0
var _released := false
var _barb_shield: ShieldHusk = null  # (a Type-92 torn off on the barb, carried up and flung: _rip)
var _tossed: Array = []  # [Wingman, vel, spin axis, spin rad/s]
var walk_u := 0.0
var idle_u := 0.0
var _idle_n := 0  # (the idle LOD's frame count)
var _hurt_sent := -1.0  # (the "hurt" last pushed to the shader)
const IDLE_NEAR := 1500.0
const IDLE_FAR := 4000.0
var walk_k := 0.0
var _pick_t := 0.0
var _log := false
var t := 0.0
## THE AWARDS' credit (scripts/awards.gd, the Developer 2026-11-04: "crippling one so it falls to the ground counts as a
## kill"): this machine's pilot is credited with bringing it down when their own round or blade put it down (the knee
## that felled it, as _downed_by_me) or when it went down / died within AWARD_WIN s of their own last hit on it (a
## client's rounds are the host's to apply). Once per Fort.
const AWARD_WIN := 1.5
var _my_hit_t := -100.0
var _award_done := false
# The leg stab (the Developer 2026-10-17: "a leg stab to any TSFs / ground units near its legs that are low enough"):
var _stab_leg := -1  # LEG_NAMES index of the front leg stabbing (0 L0: stab_l, 4 R0: stab_r), -1 none
var _stab_t := 0.0
var _stab_cd := 1.0
var _stab_pt := Vector3.ZERO  # where it comes down (world)
var _stab_done := false
# The tail slap:
var _slap_t := -1.0  # s into the body's slap cycle (-1: none)
var _slap_dir := 1.0  # the sweep's turn about up (+: to its left, seen from above)
var _slap_high := false  # coming down across it from above
var _slap_brg := 0.0  # its prey's bearing from the abdomen's tip (rad, as yaw)
var _slap_rad := 30.0  # m: the barb's sweep round the abdomen's tip
var _slap_h := 0.0  # m: the barb's height over the abdomen's tip that puts the cord through its prey
var _slap_phi := 0.0  # the barb's bearing now
var _slap_done: Array = []  # prey it's been through this sweep
var _slap_only := "--fortslap" in OS.get_cmdline_user_args()  # (tests: always the slap when it can)
var _acid_only := "--fortacid" in OS.get_cmdline_user_args()  # (tests: always the acid when it can)
var _acid_t := -1.0  # s into the body's acid cycle (-1: none)
var _acid_at := Vector3.ZERO  # where the mist comes down
var _clouds: Array = []  # [where, s left, its particles]
var _acid_tick := 0.0
var _spray: CPUParticles3D
var _acid_screen: ColorRect  # your canopy: acid running down it
var _acid_k := 0.0  # 0..1 how much is on it
var _acid_glass := _arg_f("--acidglass=", -1.0)
var _slap_c := Vector3.ZERO  # the sweep's centre: the abdomen's tip as it winds up (held: the tail lashes under it)


func _init(main, at: Vector3, face_yaw: float) -> void:
	m = main
	pos = at
	yaw = face_yaw
	name = "FortClass"
	_log = "--fortlog" in OS.get_cmdline_user_args() or m.shots_dir != ""


## Its model: the VAT pack, its texture, the stinger's cord (BigFortLaser has its own).
func _pack() -> Dictionary:
	return Vat.fetch("fort")


func _albedo() -> String:
	return "res://assets/beta/vat/fort_albedo.res"


func _cord_glb() -> String:
	return "res://assets/beta/fort/fort_tentacle.glb"


func _ready() -> void:
	vat = _pack()
	if vat.is_empty():
		push_error("FortClass: no VAT pack (assets/beta/vat/fort_*)")
		return
	var info: Dictionary = vat["info"]
	for i in info["cycles"].size():
		var c: Dictionary = info["cycles"][i]
		_cyc[String(c["name"])] = i
		_cycs.append(Vector3(float(c["start"]), float(c["frames"]), 1.0 if c["loop"] else 0.0))
	_len = info.get("len", {"idle": 6.0, "walk": 2.6})
	_build_track(info)
	body = MeshInstance3D.new()
	body.mesh = vat["mesh"]
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://shaders/fort.gdshader")
	_mat.set_shader_parameter("vat_pos", vat["pos"])
	_mat.set_shader_parameter("vat_nrm", vat["nrm"])
	_mat.set_shader_parameter("vat_w", int(info["w"]))
	_mat.set_shader_parameter("vat_rpf", int(info["rpf"]))
	var cyc := []
	for c in _cycs:
		cyc.append(Vector4(c.x, c.y, c.z, 0.0))
	while cyc.size() < Vat.MAX_CYCLES:
		cyc.append(Vector4.ZERO)
	_mat.set_shader_parameter("vat_cyc", cyc)
	var alb_arg := ""  # (tests: --fortalb=<path>, another atlas for a before / after)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--fortalb="):
			alb_arg = a.substr(10)
	_mat.set_shader_parameter("albedo_tex", load(alb_arg if alb_arg != "" else _albedo()))
	_mat.set_shader_parameter("leg_tex", _leg_tex)
	body.material_override = _mat
	body.extra_cull_margin = 40.0  # (a leg raised, the tail lashing: past the rest box)
	add_child(body)
	# The stinger's cord: the authored mesh (no skin: the shader bends it), in world space.
	var sc: PackedScene = load(_cord_glb())
	var inst := sc.instantiate()
	var mi: MeshInstance3D = inst.find_children("*", "MeshInstance3D", true, false)[0]
	tent = MeshInstance3D.new()
	tent.mesh = mi.mesh
	inst.free()
	_tmat = ShaderMaterial.new()
	_tmat.shader = load("res://shaders/fort_tentacle.gdshader")
	_tmat.set_shader_parameter("seg", TENT_LEN / float(JOINTS - 1))
	_tmat.set_shader_parameter("rest_len", TENT_LEN)
	_tmat.set_shader_parameter("sting_from", STING_FROM)
	tent.material_override = _tmat
	tent.extra_cull_margin = 16384.0  # (its vertices are wherever the curve puts them)
	tent.visible = false
	m.world_root.add_child(tent)
	# Acid off the stinger (a victim on it).
	_drip = CPUParticles3D.new()
	_drip.emitting = false
	_drip.amount = 60
	_drip.lifetime = 1.4
	_drip.local_coords = false
	_drip.direction = Vector3.DOWN
	_drip.spread = 25.0
	_drip.initial_velocity_min = 1.0
	_drip.initial_velocity_max = 4.0
	_drip.gravity = Vector3(0, -12, 0)
	_drip.scale_amount_min = 0.5
	_drip.scale_amount_max = 1.4
	var q := SphereMesh.new()
	q.radius = 0.35
	q.height = 0.8
	q.radial_segments = 6
	q.rings = 3
	var dm := StandardMaterial3D.new()
	dm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dm.albedo_color = Color(0.75, 1.0, 0.15)
	dm.emission_enabled = true
	dm.emission = Color(0.5, 0.9, 0.1)
	q.material = dm
	_drip.mesh = q
	m.world_root.add_child(_drip)
	position = pos
	rotation = Vector3(0, yaw, 0)
	all.append(self)
	LogBatch.out("FORT-CLASS at %.0f, %.0f facing %.0f deg (#%d)" % [pos.x, pos.z, rad_to_deg(yaw), net_id])
	if _log:
		LogBatch.out("FORT stab spots: L0 %s, R0 %s (its frame)" % [_xf().affine_inverse() * _stab_spot(0), _xf().affine_inverse() * _stab_spot(4)])


## The abdomen's red spike (the Developer 2026-10-17: the stinger comes out of "the big pointy red spike", not
## the head): the tail's vertices whose texture is the spike's red, its point the lowest of them (it hangs
## point-down and forward under the front), its middle their centre; both tracked through every frame.
func _build_track(info: Dictionary) -> void:
	if not _track_once.is_empty():
		# (the model's own: worked out once. A raised Fort-class re-reading 4096 px of albedo and every vertex was 105-130 ms each,
		# 360 of the Developer's 383 ms hitch at T+7:51 when OPERATION: BEACHHEAD's three came up, 2026-11-09)
		_spike_vs = _track_once["spike_vs"]
		_spike_len = _track_once["spike_len"]
		_barb_mid_tr = _track_once["barb_mid"]
		_point_tr = _track_once["point"]
		_mouth_tr = _track_once["mouth"]
		_track = _track_once["tip"]
		_track_base = _track_once["base"]
		_knee_tr = (_track_once["knee"] as Array).duplicate()
		_foot_tr = (_track_once["foot"] as Array).duplicate()
		_hip_tr = (_track_once["hip"] as Array).duplicate()
		_low_tr = (_track_once["low"] as Array).duplicate()
		_leg_tex = _track_once["leg_tex"]
		for li in 8:
			knee_hp.append(knee_max)
		return
	var p0 := Vat.frame_positions(vat, int(_cycs[_cyc["idle"]].x))
	var groups0: PackedInt32Array = (vat["mesh"] as ArrayMesh).get_meta("vat_groups", PackedInt32Array())
	var c0: PackedFloat32Array = (vat["mesh"] as ArrayMesh).surface_get_arrays(0)[Mesh.ARRAY_CUSTOM0]
	var alb: Image = (load("res://assets/beta/vat/fort_albedo.res") as Texture2D).get_image()
	if alb.is_compressed():
		alb.decompress()
	var aw := alb.get_width()
	var ah := alb.get_height()
	var tip_i := -1
	var mid := Vector3.ZERO
	var nred := 0
	for i in p0.size():
		if groups0.size() > i and groups0[i] != 3:
			continue
		var col := alb.get_pixel(clampi(int(c0[i * 4] * aw), 0, aw - 1), clampi(int(c0[i * 4 + 1] * ah), 0, ah - 1))
		if col.r > 0.45 and col.g < 0.2 and col.b < 0.2:
			nred += 1
			mid += p0[i]
			if tip_i < 0 or p0[i].y < p0[tip_i].y:
				tip_i = i
	if tip_i < 0:
		tip_i = 0
		mid = p0[0]
	else:
		mid /= float(nred)
	# The spike itself, by shape (its red is painted, with red veins about the tail): the tail beyond a plane
	# across the red's base, near its axis (as fort_v1.py model_spike cuts it for the cord's barb).
	var reds: Array = []
	for i in p0.size():
		if groups0.size() > i and groups0[i] != 3:
			continue
		var col2 := alb.get_pixel(clampi(int(c0[i * 4] * aw), 0, aw - 1), clampi(int(c0[i * 4 + 1] * ah), 0, ah - 1))
		if col2.r > 0.45 and col2.g < 0.2 and col2.b < 0.2:
			reds.append(i)
	var ax := (p0[tip_i] - mid).normalized()
	var ts: Array = []
	var rads: Array = []
	for i in reds:
		var d: Vector3 = p0[i] - mid
		ts.append(d.dot(ax))
		rads.append((d - ax * d.dot(ax)).length())
	ts.sort()
	rads.sort()
	var t0: float = ts[ts.size() / 10] if not ts.is_empty() else 0.0
	var rad: float = (rads[int(rads.size() * 0.9)] if not rads.is_empty() else 2.0) + 0.4
	var base_at := mid + ax * t0
	for i in p0.size():
		if groups0.size() > i and groups0[i] != 3:
			continue
		var d := p0[i] - mid
		if d.dot(ax) >= t0 and (d - ax * d.dot(ax)).length() <= rad:
			_spike_vs.append(i)
	var base_i := 0
	var bd := INF
	for i in p0.size():
		if groups0.size() > i and groups0[i] != 3:
			continue
		var d := p0[i].distance_squared_to(base_at)
		if d < bd:
			bd = d
			base_i = i
	_spike_len = p0[tip_i].distance_to(p0[base_i])
	var img: Image = (vat["pos"] as Texture2D).get_image()
	var w := int(info["w"])
	var rpf := int(info["rpf"])
	# The barb's middle and point on the abdomen (it points forward and up: cord_root runs back down its axis from them).
	var mid_i := tip_i
	var point_i := tip_i
	var barb_mid := Vector3.ZERO
	for vi in _spike_vs:
		barb_mid += p0[vi]
		if p0[vi].z < p0[point_i].z:
			point_i = vi
	barb_mid /= maxf(_spike_vs.size(), 1)
	for vi in _spike_vs:
		if p0[vi].distance_squared_to(barb_mid) < p0[mid_i].distance_squared_to(barb_mid):
			mid_i = vi
	_barb_mid_tr = _vertex_track(img, w, rpf, int(info["total_frames"]), mid_i)
	_point_tr = _vertex_track(img, w, rpf, int(info["total_frames"]), point_i)
	# The acid's mouth: the head's vertex nearest the jaw (MOUTH), so it goes where the head goes (fort_v1.py pose_acid).
	var mouth_i := -1
	for i in p0.size():
		if groups0.size() > i and groups0[i] == 2 and (mouth_i < 0 or p0[i].distance_squared_to(MOUTH) < p0[mouth_i].distance_squared_to(MOUTH)):
			mouth_i = i
	_mouth_tr = _vertex_track(img, w, rpf, int(info["total_frames"]), maxi(mouth_i, 0))
	_track = _vertex_track(img, w, rpf, int(info["total_frames"]), tip_i)
	_track_base = _vertex_track(img, w, rpf, int(info["total_frames"]), base_i)
	if _log:
		LogBatch.out("FORT spike: %d red vertices, %d its own, point %s, base %s (%.1f m)" % [nred, _spike_vs.size(), p0[tip_i], p0[base_i], _spike_len])
	# Each leg's knee, foot and hip: the middle of a slice of its own vertices at that height (_ring_track: on the leg's
	# centre line, the Developer 2026-11-13: one surface vertex each was 1-2 m off it, the knee's hitbox half off the leg),
	# and which of its vertices are below the knee (the shin: what comes off) for the shader.
	var groups: PackedInt32Array = (vat["mesh"] as ArrayMesh).get_meta("vat_groups", PackedInt32Array())
	var rows := int(ceil(float(p0.size()) / float(w)))
	var legimg := Image.create(w, maxi(rows, 1), false, Image.FORMAT_R8)
	legimg.fill(Color(1, 1, 1))
	for li in 8:
		var L: Array = LEGS[li]
		var k := KNEE_Y / 26.0
		var kn := Vector3(L[0] + (L[2] - L[0]) * k, KNEE_Y, L[1] + (L[3] - L[1]) * k)
		var ft := Vector3(L[0], 0.0, L[1])
		var bk := -1
		var bf := -1
		var dk := INF
		var df := INF
		for i in p0.size():
			if groups.size() > i and groups[i] != 10 + li:
				continue
			var a := p0[i].distance_squared_to(kn)
			if a < dk:
				dk = a
				bk = i
			var b := p0[i].distance_squared_to(ft)
			if b < df:
				df = b
				bf = i
			if p0[i].y < KNEE_Y - 0.3:
				legimg.set_pixel(i % w, i / w, Color(float(li) / 255.0, 0, 0))
		_knee_tr.append(_ring_track(img, w, rpf, int(info["total_frames"]), p0, groups, 10 + li, KNEE_Y, kn, maxi(bk, 0)))
		_foot_tr.append(_ring_track(img, w, rpf, int(info["total_frames"]), p0, groups, 10 + li, -1.0, ft, maxi(bf, 0)))
		var hp := Vector3(L[0] + (L[2] - L[0]) * HIP_Y / 26.0, HIP_Y, L[1] + (L[3] - L[1]) * HIP_Y / 26.0)
		var bh := 0  # (the hip: inside the body's flank, the leg's own vertices stop short of it; the body's nearest, which it rides with)
		for i in p0.size():
			if groups.size() > i and groups[i] == 1 and p0[i].distance_squared_to(hp) < p0[bh].distance_squared_to(hp):
				bh = i
		_hip_tr.append(_vertex_track(img, w, rpf, int(info["total_frames"]), bh))
		knee_hp.append(knee_max)
	_low_tr = _low_tracks(img, w, rpf, int(info["total_frames"]), groups)
	for i in _spike_vs:
		legimg.set_pixel(i % w, i / w, Color(9.0 / 255.0, 0, 0))  # (the spike: fort.gdshader hides it while the cord is out)
	_leg_tex = ImageTexture.create_from_image(legimg)
	_track_once = {"spike_vs": _spike_vs, "spike_len": _spike_len, "barb_mid": _barb_mid_tr, "point": _point_tr, "mouth": _mouth_tr,
		"tip": _track, "base": _track_base, "knee": _knee_tr.duplicate(), "foot": _foot_tr.duplicate(), "hip": _hip_tr.duplicate(), "low": _low_tr.duplicate(), "leg_tex": _leg_tex}
	if _log:
		LogBatch.out("FORT knees found (groups %d): %s" % [groups.size(), str(_knee_tr.map(func(tr): return tr[0].snapped(Vector3.ONE * 0.1)))])


## A leg's joint through every frame: the middle of its group's vertices in a slice at height y (y < 0: the lowest RING_SLICE of
## it, the foot), near `near` (within RING_NEAR: its own leg's slice, not a neighbour's); none there: `fallback` alone.
const RING_SLICE := 1.0
const RING_NEAR := 6.0
const RING_MAX := 24
static func _ring_track(img: Image, w: int, rpf: int, frames: int, p0: PackedVector3Array, groups: PackedInt32Array, g: int, y: float,
		near: Vector3, fallback: int) -> PackedVector3Array:
	var lo := INF
	if y < 0.0:
		for i in p0.size():
			if (groups.size() <= i or groups[i] == g) and Vector2(p0[i].x - near.x, p0[i].z - near.z).length() < RING_NEAR:
				lo = minf(lo, p0[i].y)
	var pick: Array = []
	for i in p0.size():
		if groups.size() > i and groups[i] != g:
			continue
		var dy := p0[i].y - (lo + RING_SLICE * 0.5 if y < 0.0 else y)
		if absf(dy) <= RING_SLICE * (1.0 if y < 0.0 else 0.5) * 2.0 and Vector2(p0[i].x - near.x, p0[i].z - near.z).length() < RING_NEAR:
			pick.append(i)
	if pick.size() < 3:
		return _vertex_track(img, w, rpf, frames, fallback)
	var step := maxf(float(pick.size()) / RING_MAX, 1.0)
	var out := PackedVector3Array()
	var n := 0
	var k := 0.0
	while int(k) < pick.size():
		var tr := _vertex_track(img, w, rpf, frames, int(pick[int(k)]))
		if out.is_empty():
			out = tr
		else:
			for f in tr.size():
				out[f] += tr[f]
		n += 1
		k += step
	for f in out.size():
		out[f] /= float(n)
	return out


## LOW_HIDE's spheres through every frame: each one's centre, moved as the middle of its part's vertices near it moves.
func _low_tracks(img: Image, w: int, rpf: int, frames: int, groups: PackedInt32Array) -> Array:
	var out: Array = []
	var end := _low_end()
	var p1 := Vat.frame_positions(vat, end)
	for lo in LOW_HIDE:
		var at: Vector3 = lo[0]
		var pick := PackedInt32Array()
		for i in p1.size():
			if (groups.size() <= i or groups[i] in lo[2]) and p1[i].distance_to(at) < float(lo[1]) + 4.0:
				pick.append(i)
		var tr := PackedVector3Array()
		tr.resize(frames)
		var n := mini(pick.size(), int(RING_MAX))
		for k in n:
			var one := _vertex_track(img, w, rpf, frames, pick[k * pick.size() / n])
			for f in frames:
				tr[f] += one[f] / float(n)
		var off := at - tr[end]
		for f in frames:
			tr[f] += off
		out.append(tr)
	return out


## The death's last frame (of every cycle's, end to end).
func _low_end() -> int:
	var c: Vector3 = _cycs[_cyc["death"]]
	return int(c.x + 0.5) + maxi(int(c.y + 0.5), 1) - 1


## Down or dead: LOW_HIDE's hide, its legs' own posed hips.
func _low() -> bool:
	return (dead or down) and not _low_tr.is_empty()


## HIDE's sphere i as it is now: sunk with the body once it's down or dead.
func _hide_at(i: int) -> Vector3:
	if own_body:
		return _posed(_low_tr[i])
	var c: Vector3 = HIDE[i][0]
	if not _low():
		return c
	var tr: PackedVector3Array = _low_tr[0]
	return c + _posed(tr) - tr[int((_cycs[_cyc["death"]] as Vector3).x + 0.5)]


static func _vertex_track(img: Image, w: int, rpf: int, frames: int, vi: int) -> PackedVector3Array:
	var out := PackedVector3Array()
	out.resize(frames)
	for f in frames:
		var c := img.get_pixel(vi % w, f * rpf + vi / w)
		out[f] = Vector3(c.r, c.g, c.b)
	return out


## A cycle's point on a track at phase u (the shader's vat_add, for the one vertex).
func _track_at(cyc: int, u: float, tr := PackedVector3Array()) -> Vector3:
	if tr.is_empty():
		tr = _track
	var c: Vector3 = _cycs[cyc]
	var fr := maxi(int(c.y + 0.5), 1)
	var x: float
	var f0: int
	var f1: int
	if c.z > 0.5:
		x = fposmod(u, 1.0) * c.y
		f0 = mini(int(x), fr - 1)
		f1 = (f0 + 1) % fr
	else:
		x = clampf(u, 0.0, 1.0) * (c.y - 1.0)
		f0 = mini(int(x), fr - 1)
		f1 = mini(f0 + 1, fr - 1)
	var s := int(c.x + 0.5)
	return tr[s + f0].lerp(tr[s + f1], x - float(f0))


## A tracked vertex in the pose being drawn (the Fort's frame).
func _posed(tr: PackedVector3Array) -> Vector3:
	var a := _track_at(_ca, _ua, tr)
	return a.lerp(_track_at(_cb, _ub, tr), _kb) if _kb > 0.001 else a


func _xf() -> Transform3D:
	return transform  # (under world_root: world space; slumped, with its roll and sink)


## Where the cord comes out (world) and which way.
func root() -> Vector3:
	return _xf() * _posed(_track_base)


## Where the cord is drawn from: where the barb seats into the abdomen, its back end (the Developer 2026-11-05: root() is
## out past the barb's point, so the cord started in the air once the model's barb was hidden). Only the drawing: reach and
## aim still measure from root().
const SEAT_BACK := 0.5  # of the barb's middle-to-point, on back past its middle down its axis: its seat
func cord_root() -> Vector3:
	return _xf() * _seat()


## The barb's seat in its own frame (the cord starts here; the model's barb shrinks onto it while the cord is out).
func _seat() -> Vector3:
	var c := _posed(_barb_mid_tr)
	return c + (c - _posed(_point_tr)) * SEAT_BACK


## The way the cord leaves it: along the barb, seat to point.
func cord_dir() -> Vector3:
	var d := _posed(_point_tr) - _posed(_barb_mid_tr)
	return (_xf().basis * d).normalized() if d.length() > 0.01 else root_dir()


func root_dir() -> Vector3:
	var d := _posed(_track) - _posed(_track_base)
	return (_xf().basis * d).normalized() if d.length() > 0.01 else _xf().basis * Vector3.FORWARD


# --- the prey ---

static func torso_of(who: Object) -> Vector3:
	if who is PilotMech:
		return (who as PilotMech).origin() + (who as PilotMech).basis() * TORSO
	if is_unit(who):
		return (who.get("pos") as Vector3) + Vector3.UP * UNIT_UP  # (a gun pit, a bunker, a vehicle: low)
	return (who.get("pos") as Vector3) + TORSO


## An allied ground unit off the registry (scripts/allies.gd: a vehicle, or a defences structure - its guns,
## bunkers, posts; not a trench section's soldiers) - the Developer 2026-10-30: "the Fort class wants to be able to
## target gun emplacements and stuff like that if it's in range of its barb".
static func is_unit(who: Object) -> bool:
	if who == null or who is PilotMech or who is Wingman or who is RemotePilot or not who.has_method("ally_hit"):
		return false
	var idx = who.get("idx")
	return idx == null or int(idx) >= 0


func _can_take(who: Object) -> bool:
	if who == null or not is_instance_valid(who):
		return false
	if who is PilotMech:
		var p := who as PilotMech
		return p.alive and p.phase == "mech"
	if who is Wingman:
		var w := who as Wingman
		return w.alive and w.phase == "mech" and w.held_by == null
	if who is RemotePilot:
		var r := who as RemotePilot
		return r.alive and r.phase == "mech" and Net.is_human(r.slot)  # (another human: its blow lands on its own machine, "ftk")
	if is_unit(who):
		return bool(who.get("alive")) and who.get("targetable") != false
	return false


func _prey() -> Array:
	var out: Array = []
	if _can_take(m.player):
		out.append(m.player)
	for w in Game.wing:
		if (w is Wingman or (w is RemotePilot and authority())) and _can_take(w):
			out.append(w)
	return out


static func authority() -> bool:
	return not Net.online() or Net.is_host()


static func _slot_of(who: Object) -> int:
	return int(who.get("slot")) if who != null and is_instance_valid(who) and who.get("slot") != null else -1


func _who(slot: int) -> Object:
	if slot < 0:
		return null
	if Game.allies != null and Game.allies.is_ally_slot(slot):
		return Game.allies.unit_of(slot)
	if m.player != null and m.player.slot == slot:
		return m.player
	for w in Game.wing:
		if w != null and is_instance_valid(w) and int(w.get("slot")) == slot:
			return w
	return null


## The host: where it is and what it's doing, to the rest (every NET_EVERY s, and at once on a change of state).
func _net_send(dt: float, now := false) -> void:
	if not (Net.online() and Net.is_host()):
		return
	_knees_send(dt)
	_net_t -= dt
	var code := int(ST_CODE.get(state, 0)) + (32 if dead else 0) + (64 if awake else 0) + (128 if submerged else 0)
	if _net_t > 0.0 and not now and code == _net_code:
		return
	_net_t = NET_EVERY
	_net_code = code
	Net.send_fx("ft", Vector3(pos.x, pos.z, yaw), Vector3(code, _slot_of(target), severed + (256 if _slap_dir > 0.0 else 0) + (512 if _slap_high else 0) + 1024 * net_id))


## The host: its knees' health to the rest, for the bars over them ("fth": a.x knees 0-3, a.y knees 4-7, a sixteenth
## each in four bits; a.z the id). A client's knee_hp never moved (its rounds are the host's to count), so its bars stayed
## full till the leg came off: players 2026-12-14, "fort class leg hp bar doesn't seem to sync for network players".
var _kn_sig := -1
var _kn_t := 0.0
var _kn_all_t := 0.0
func _knees_send(dt: float) -> void:
	_kn_t -= dt
	_kn_all_t -= dt
	if _kn_t > 0.0 or knee_hp.size() < 8:
		return
	var lo := 0
	var hi := 0
	for li in 8:
		var q := clampi(ceili(float(knee_hp[li]) / knee_max * 15.0), 0, 15)
		if li < 4:
			lo |= q << (4 * li)
		else:
			hi |= q << (4 * (li - 4))
	var sig := lo | (hi << 16)
	if sig == _kn_sig and (_kn_all_t > 0.0 or (lo == 0xFFFF and hi == 0xFFFF)):
		return  # (nothing new; a hurt one again every 2 s, for a machine that came late)
	_kn_sig = sig
	_kn_t = 0.25
	_kn_all_t = 2.0
	Net.send_fx("fth", Vector3(lo, hi, net_id), Vector3.ZERO)


## Net fx "ft" / "fthit" / "ftk" / "fth" (main.gd _on_fx).
static func on_fx(kind: String, a: Vector3, b: Vector3) -> void:
	var id := 0
	match kind:
		"fth":
			id = int(a.z + 0.5)
		"ft":
			id = int(b.z + 0.5) >> 10
			b.z = float(int(b.z + 0.5) & 1023)
		"fthit":
			id = int(a.z + 0.5) >> 2
			a.z = float(int(a.z + 0.5) & 3)
		"ftk":
			id = int(a.z + 0.5)
	var f := by_id(id)
	if f == null:
		return
	match kind:
		"fth":
			if not authority() and f.knee_hp.size() >= 8:
				for li in 8:
					f.knee_hp[li] = float((int((a.x if li < 4 else a.y) + 0.5) >> (4 * (li % 4))) & 15) / 15.0 * f.knee_max
				if f._log:
					LogBatch.out("FORT #%d knees from the host: %s" % [f.net_id, str(f.knee_hp.map(func(x): return int(x)))])
		"ft":
			if not authority():
				f._net_apply(a, b)
		"fthit":
			if authority() and not f.dead:
				var li := int(a.x + 0.5)
				match int(a.z + 0.5):
					1:
						f.hit({"knee": li}, a.y, b, Vector3.UP, false)
					2:
						f.hit({"leg": li}, a.y, b, Vector3.UP, false)
					3:
						if li == SHRED_CODE:
							f._shred(b)  # (a client's NOE blade move through its hide)
						elif li >= 0 and li < 8 and not (f.severed & (1 << li)):
							f._sever(li)
					_:
						f.hit({"hide": true}, a.y, b, Vector3.UP, false)
		"ftk":
			if f.m.player != null and int(a.x + 0.5) == f.m.player.slot:
				f._blow_me(int(a.y + 0.5), b)


## A client: the host's Fort (eased onto its place, its state, its legs, its death).
func _net_apply(a: Vector3, b: Vector3) -> void:
	_net_pos = Vector3(a.x, _gy(a.x, a.y), a.y)
	_net_yaw = a.z
	if not _net_has:
		_net_has = true
		pos = _net_pos
		yaw = _net_yaw
	var code := int(b.x + 0.5)
	awake = code & 64 != 0
	if (code & 128 != 0) != submerged:
		submerged = code & 128 != 0
		visible = not submerged
		if not submerged:
			pos = _net_pos
			yaw = _net_yaw
			position = pos
	var bits := int(b.z + 0.5) & 255
	_slap_dir = 1.0 if int(b.z + 0.5) & 256 else -1.0
	_slap_high = int(b.z + 0.5) & 512 != 0
	for li in 8:
		if bits & (1 << li) and not (severed & (1 << li)):
			_sever(li)
	if code & 32 and not dead:
		_die()
		return
	var want := ""
	for k in ST_CODE:
		if int(ST_CODE[k]) == code & 31:
			want = String(k)
	var tg := _who(int(b.y + 0.5))
	if tg != null:
		target = tg
	if want == "aim" and state == "walk" and _can_take(target):
		_go("aim")
	elif want == "coil" and state == "walk" and _can_take(target):
		_slap_start(false)
	elif want == "acid" and state == "walk" and _can_take(target):
		_acid_start()
	elif want == "walk" and state in ["hold", "impale"]:
		_retract()


## A blow the host landed on this machine's pilot (impaled / slammed).
func _blow_me(kind: int, away: Vector3) -> void:
	var p: PilotMech = m.player
	if p == null or not p.alive:
		return
	if kind == 0:
		if m.shield != null and m.shield.stinger_block(away):
			# (their Type-92 took it: torn away and thrown off, the cord's weight slams them)
			var h: ShieldHusk = m.shield.ripped
			if h != null:
				h.release(away * 20.0 + Vector3.UP * 18.0)
			var side := away.cross(Vector3.UP)
			side.y = 0.0
			_blow_me(1, side.normalized() * (1.0 if randf() < 0.5 else -1.0) if side.length() > 0.05 else Vector3.RIGHT)
			return
		m.sfx.play("hull_tear", 10.0, 0.05)
		if p.invuln or not m.last_resort.impaled("FORT-CLASS"):
			p.jolt.emit(2.5)
		return
	if kind == 4:
		_acid_on_me(p, away.x)  # (in the host's acid cloud: away.x the seconds' worth)
		return
	if kind >= 2:
		_slapped_me(p, kind == 3, away)  # (the slap: away is the throw)
		return
	if not p.grounded:
		p.vel += away * SLAM_SHOVE + Vector3.UP * 6.0
		p.jolt.emit(2.4)
	else:
		p.knock_down("FORT-CLASS", "", away * 16.0)
		p.jolt.emit(2.0)
	m._on_player_hit("torso", slam_dmg, "fort")
	m.sfx.play("fort_strike_hit", 8.0, 0.05)


## Is there something solid between them: a Hive's spire, or THE SEAWALL's standing concrete (the Developer 2026-12-26: "do fort class
## stab through the seawall": they did, the strike's line only knew the spire)? What's up on the walkway or over it is reached over the
## top, and the wall itself (its WallUnit) is what it strikes. The abdomen swung into the concrete as it turns round at the wall: from
## its body then, not from in there (that hid all there is).
## IN A HIVE'S HALLS (the Developer 2026-12-27: "is there enough room for the odd fort class in any parts e.g. the biggest rooms"): the
## ground is the hall's own floor, the rock stops its barb, and it walks only where its body fits, no further than hall_r from hall.
## TunnelSwarm's "forts" puts them there.
var hall := Vector3.INF
var hall_r := 0.0
var _fit_t := 0.0
var _fit := true
const HALL_LEVEL := 90.0  # m over or under it: another level's passage, nobody it knows of
const HALL_TOP := 72.0  # m its body wants over the floor


func _gy(x: float, z: float) -> float:
	if Terrain.interior == null:
		return Terrain.height(x, z)
	var fl: float = Terrain.interior.floor_at(Vector3(x, pos.y + 12.0, z))
	return fl if absf(fl - pos.y) < 40.0 else pos.y


## Room for it a stride on from here.
func _hall_fits(way: Vector3) -> bool:
	var q := pos + way * 5.0
	if Vector2(q.x - hall.x, q.z - hall.z).length() > hall_r and Vector2(pos.x - hall.x, pos.z - hall.z).length() < Vector2(q.x - hall.x, q.z - hall.z).length():
		return false
	var sp = Terrain.interior
	if absf(float(sp.floor_at(Vector3(q.x, pos.y + 12.0, q.z))) - pos.y) > 6.0 or sp.ray(q + Vector3(0, 8, 0), q + Vector3(0, HALL_TOP, 0)).is_finite():
		return false
	for a in [-0.7, 0.0, 0.7]:
		var w := way.rotated(Vector3.UP, a)
		for h: float in [14.0, 48.0]:
			if sp.ray(q + Vector3(0, h, 0), q + Vector3(0, h, 0) + w * 34.0).is_finite():
				return false
	return true


func _walled(a: Vector3, b: Vector3) -> bool:
	if HiveSpireShape.hides(a, b):
		return true
	if Terrain.interior != null:
		return Terrain.interior.ray(a, b).is_finite()
	var sw := SeawallSite.current
	if sw == null or not is_instance_valid(sw) or b.y >= sw._top:
		return false
	var k := sw.cut(a, b)
	return k > 0.001 or (k >= 0.0 and sw.cut(pos + Vector3.UP * 30.0, b) >= 0.0)


## In the stinger's reach: in its front arc, between R_MIN of the Fort and R_MAX of the tip.
## slack (m): > 0 a little more forgiving (keeping on a target it has), < 0 stricter (taking one on).
func in_reach(who: Object, slack := 0.0) -> bool:
	return covers(torso_of(who), slack, who is SeawallSite.WallUnit)


## A cockpit at `at` (world) in the stinger's reach (in_reach's test, for a spot no one stands on yet).
func covers(at: Vector3, slack := 0.0, is_wall := false) -> bool:
	var flat := Vector3(at.x - pos.x, 0, at.z - pos.z)
	if flat.length() < R_MIN - slack or at.distance_to(root()) > R_MAX + slack:
		return false
	var fwd := Basis(Vector3.UP, yaw) * Vector3.FORWARD
	return absf(fwd.signed_angle_to(flat, Vector3.UP)) <= ARC + slack * 0.01 and (is_wall or not _walled(root(), at))


## Its strike can still land on this one (in_reach, KEEP past it). After the lock too (a player 2026-12-24: impaled over
## 400 m behind it): only the aim before the lock asked, and the homing along the barb's line has no limit, so flying
## straight away the barb came along at any range. Out of reach the aim stays where it lost you, the warning goes, it misses.
var _reach_old := "--fort-reach-old" in OS.get_cmdline_user_args()  # (tests: as before, the A/B)
func _holds(who: Object) -> bool:
	return _reach_old or in_reach(who, KEEP)


func _pick() -> void:
	var best: Object = null
	var bd := INF
	for who in _prey():
		var d := Vector2(torso_of(who).x - pos.x, torso_of(who).z - pos.z).length()
		if d > hunt_r or (hall.is_finite() and absf(torso_of(who).y - pos.y) > HALL_LEVEL):
			continue  # (THE MARCH: only a pilot in its way; a hall's: only one in there with it)
		if d < bd:
			bd = d
			best = who
	# Guns, bunkers, vehicles in its barb's reach: taken on when no pilot is in reach, or one's much nearer.
	if Game.allies != null:
		var bu: Object = null
		var bud := INF
		var rt := root()  # (once a pick: posing it for every unit made each pick ~1 ms with THE SEAWALL's hundreds of units, perf audit 2026-11-12)
		var rr := (R_MAX - 8.0) * (R_MAX - 8.0)
		for u in Game.allies.units:
			if u == null or not is_instance_valid(u):
				continue
			var up = u.get("pos")
			if not (up is Vector3) or ((up as Vector3) + Vector3.UP * UNIT_UP).distance_squared_to(rt) > rr:
				continue  # (out of the barb's reach: in_reach's own distance test, first)
			if not _can_take(u) or not in_reach(u, -8.0):
				continue
			var d := Vector2(u.pos.x - pos.x, u.pos.z - pos.z).length()
			if d < bud:
				bud = d
				bu = u
		if bu != null and (best == null or not in_reach(best, -8.0) or bud < bd * UNIT_NEARER):
			best = bu
	target = best


# --- the frame ---

## (--cpuprof / --hitchlog / the benchmark: its own section, summed over every one of them)
func _process(dt: float) -> void:
	var h0 := Hitch.t()
	# (THE FAR LOD, perf 2026-11-08: THE SEAWALL's ten in the bay: one walking more than FAR_EVERY_D m from the player,
	# nobody looking through the zoom, takes its frame every 2nd frame with both frames' time; striking, aiming or near: every frame)
	_far_acc += dt
	_far_n += 1
	if awake and not dead and not submerged and state == "walk" and m != null and m.player != null and _dist() > FAR_EVERY_D \
			and not (Game.zoom != null and Game.zoom.shown) and (_far_n + net_id) % 2 != 0 and _far_acc < 0.1:
		return
	var fdt := _far_acc
	_far_acc = 0.0
	_process_body(fdt)
	Hitch.lap("fort_class", h0)


const FAR_EVERY_D := 1500.0
var _far_acc := 0.0
var _far_n := 0


func _process_body(dt: float) -> void:
	if vat.is_empty():
		return
	if submerged:
		_net_send(dt)
		return
	t += dt
	var hq := Hitch.ts()  # (--cpuprof / --hitchsub: fort.* sub-sections of fort_class)
	_test_cuts()
	if _fz_n != 0:
		_fuzz_tick(dt)  # (tests: --fort-trace-fuzz)
	_pieces_tick(dt)
	hq = Hitch.lap2("fort.pieces", hq)
	_hurt = move_toward(_hurt, 0.0, dt * 4.0)
	_gore_t -= dt
	if _hurt != _hurt_sent:  # (perf 2026-11-04: only when it changes, not every frame at 0)
		_hurt_sent = _hurt
		_mat.set_shader_parameter("hurt", _hurt)
	if dead:
		_dead_tick(dt)
		_test_cam()
		_net_send(dt)
		return
	if not awake:
		# Asleep (a sortie's: standing, breathing) until a pilot comes within wake_r (the host's say).
		if authority():
			_wake_t -= dt
			if _wake_t <= 0.0:
				_wake_t = 0.5
				for who in _prey():
					var tw := torso_of(who)
					if Vector2(tw.x - pos.x, tw.z - pos.z).length() < wake_r and (not hall.is_finite() or (absf(tw.y - pos.y) < HALL_LEVEL and not _walled(body_at(), tw))):
						awake = true
						LogBatch.out("FORT-CLASS awake: %s within %.0f m (#%d)" % [_name(who), wake_r, net_id])
						break
		if not awake:
			idle_u += dt / float(_len.get("idle", 6.0))
			# (THE IDLE LOD, perf 2026-11-04 with 23 on BEACHHEAD: an asleep one's breathing posed every frame within
			# IDLE_NEAR m of the player, every 4th out to IDLE_FAR, every 8th past it; idle_u runs on every frame, so the
			# breath's the same speed, just in steps far off)
			_idle_n += 1
			var d := _dist() if m.player != null else 0.0
			var every := 1 if d < IDLE_NEAR else (4 if d < IDLE_FAR else 8)
			if (_idle_n + net_id) % every == 0:
				_set_pose(_cyc["idle"], idle_u, _cyc["walk"], walk_u, 0.0)
			_net_send(dt)
			return
	hq = Hitch.lap2("fort.wake", hq)
	if authority():
		_stab_tick(dt)
		hq = Hitch.lap2("fort.stab", hq)
		_pick_t -= dt
		if state == "walk" and _pick_t <= 0.0:
			_pick_t = 0.5
			_pick()
			hq = Hitch.lap2("fort.pick", hq)
	_move(dt)
	hq = Hitch.lap2("fort.move", hq)
	_net_send(dt)
	cool -= dt
	_stab_cool -= dt
	st += dt
	if state == "aim" and st - dt < WARN_T and st >= WARN_T and _targeting_me():
		_warn_tone()
	match state:
		"walk":
			ext = move_toward(ext, 0.0, dt * 2.0)
			if cool <= 0.0 and _can_take(target) and _acid_ok(target) and (randf() < (ACID_SHARE if _acid_kind(target) else 0.25) or _acid_only):
				_acid_start()
			elif cool <= 0.0 and _can_take(target) and _slap_ok(target) and (_stab_cool > 0.0 or not in_reach(target, -8.0) or randf() < SLAP_SHARE or _slap_only):
				_slap_start()
			elif cool <= 0.0 and _stab_cool <= 0.0 and _can_take(target) and in_reach(target, -8.0):  # (well in reach: no aiming at the edge and dropping it)
				_stab_cool = randf_range(STAB_COOL.x, STAB_COOL.y)
				_sting = true
				_slapped = false
				_go("aim")
				_snd("fort_groan", 6.0, 0.05, _dist())
			elif cool <= 0.0:
				cool = 0.25  # (nothing to do: look again shortly, the slap's dice not rolled every frame)
		"aim":
			_aim(dt)
		"strike":
			_home_aim(dt)  # (still homing as it comes)
			_strike_line()
			var k := clampf(st / STRIKE_T, 0.0, 1.0)
			tip = poise.lerp(strike_end, k * k)
			tip_dir = lock_dir
			if st >= STRIKE_T:
				_resolve()
		"hold":
			if st >= MISS_HOLD:
				_retract()
		"coil":
			_coil(dt)
		"slap":
			_slap(dt)
		"acid":
			_acid(dt)
		"impale":
			_impale_tick(dt)
		"retract":
			var k := smoothstep(0.0, RETRACT_T, st)
			ext = 1.0 - k
			tip = _from_tip.lerp(_home(), k)
			tip_dir = _from_dir.slerp(root_dir(), k)
			if st >= RETRACT_T:
				_go("walk")
				cool = randf_range(STING_REST.x, STING_REST.y) if _sting else (randf_range(SLAP_REST.x, SLAP_REST.y) if _slapped else COOL_T + randf() * 1.5)
				_sting = false
				_slapped = false
	hq = Hitch.lap2("fort.state", hq)
	if _slap_t >= 0.0:
		_slap_t += dt
		if _slap_t >= SLAP_END:
			_slap_t = -1.0
	if _acid_t >= 0.0:
		_acid_t += dt
		if _acid_t >= ACID_END:
			_acid_t = -1.0
	_clouds_tick(dt)
	hq = Hitch.lap2("fort.clouds", hq)
	_tip_v = (tip - _prev_tip) / maxf(dt, 0.001)
	_prev_tip = tip
	_toss_tick(dt)
	hq = Hitch.lap2("fort.toss", hq)
	_pose_cord()
	_test_cam()
	Hitch.lap_s("fort.cord", hq)


var strikes := 0  # aims begun (Wingman._fort_dodge: one read a strike)


func _go(s: String) -> void:
	state = s
	st = 0.0
	if s == "aim":
		strikes += 1
	if _log:
		LogBatch.out("FORT %s at %.2f s (target %s)" % [s, t, _name(target)])


static func _name(who: Object) -> String:
	if who is PilotMech:
		return "ME"
	if who is Wingman:
		return (who as Wingman).callsign
	if is_unit(who):
		return "UNIT %s" % str(who.get("kind") if who.get("kind") != null else who.get("type"))
	return "-"


func _dist() -> float:
	return pos.distance_to(m.player.pos)


## THE FORT-CLASS HEARD ONLY NEAR (the Developer's playtest 2026-11-12: "fort class sounds play even if im nowhere near, and they need
## their own sound effects"): its sounds fade off over the last 1 km and aren't played at all past HEAR_R (the sixteen on BEACHHEAD's front,
## the fleet's shells toppling them kilometres off, were all heard). Its own groans, strike, impact and death (audio/sfx/fort_*).
const HEAR_R := 1500.0
func _snd(sound: String, db: float, spread: float, d: float, pitch := 1.0, falloff := 60.0) -> void:
	if d > HEAR_R:
		return
	m.sfx.play(sound, db - 18.0 * clampf((d - 500.0) / (HEAR_R - 500.0), 0.0, 1.0), spread, d, pitch, falloff)


func _home() -> Vector3:
	return root() + root_dir() * _spike_len  # (the barb's point where the model's spike's is: in, it's the spike)


## The flat way to walk for `to` on a map with a Hive's spire: straight, or round it (looked for four times a second). _sp_hid: it's
## between its chest and `to`.
const SPIRE_LOOK := 0.25  # s
var _sp_t := 0.0
var _sp_at := Vector3.ZERO
var _sp_way := Vector3.ZERO
var _sp_hid := false


func _spire_way(to: Vector3, dt: float) -> Vector3:
	_sp_t -= dt
	if _sp_t <= 0.0 or _sp_at.distance_squared_to(to) > 900.0:
		_sp_t = SPIRE_LOOK
		_sp_at = to
		var sp := HiveSpireShape.current
		_sp_hid = sp.cut(pos + Vector3(0, 30.0, 0), Vector3(to.x, maxf(to.y, pos.y + 5.0), to.z)) >= 0.0
		_sp_way = sp.way_round(pos, Vector3(to.x, pos.y, to.z))
		if not _sp_hid and Vector2(_sp_way.x - to.x, _sp_way.z - to.z).length_squared() < 1.0:
			_sp_way = Vector3.INF
	var g := to if _sp_way == Vector3.INF else _sp_way
	return Vector3(g.x - pos.x, 0.0, g.z - pos.z)


## Walk at the prey and turn to face it; stand off at STAND_OFF and fight. The legs: the walk cycle by the
## ground covered (and turning on the spot), the idle under it.
func _move(dt: float) -> void:
	if down:
		_down_pose(dt)
		return
	var v := 0.0
	var turn := 0.0
	if not authority():
		# (a client: eased onto the host's place and heading; the legs by the ground it covers)
		if _net_has:
			var prev := pos
			var ny := lerp_angle(yaw, _net_yaw, minf(dt * 3.0, 1.0))
			turn = ny - yaw
			yaw = ny
			pos = pos.lerp(_net_pos, minf(dt * 2.5, 1.0))
			pos.y = _gy(pos.x, pos.z)
			position = pos
			rotation = Vector3(0, yaw, 0)
			var dd := Vector2(pos.x - prev.x, pos.z - prev.z).length()
			walk_u += (dd + absf(turn) * 22.0) / 13.0
			walk_k = move_toward(walk_k, clampf(dd / maxf(WALK_V * dt, 1e-4), 0.0, 1.0), dt * 1.5)
		idle_u += dt / float(_len.get("idle", 6.0))
		if _slap_t >= 0.0 and _cyc.has("slap_r"):
			_set_pose(_slap_cyc(), _slap_t / SLAP_END, _cyc["idle"], idle_u, 0.0)
			return
		if _acid_t >= 0.0 and _cyc.has("acid"):
			_set_pose(_cyc["acid"], _acid_t / ACID_END, _cyc["idle"], idle_u, 0.0)
			return
		_set_pose(_cyc["idle"], idle_u, _cyc["walk"], walk_u, walk_k)
		return
	if _can_take(target) and state != "impale":
		var at := torso_of(target)
		var flat := Vector3(at.x - pos.x, 0, at.z - pos.z)
		var fwd := Basis(Vector3.UP, yaw) * Vector3.FORWARD
		var ang := fwd.signed_angle_to(flat, Vector3.UP)
		var hid := false  # (a Hive's spire between them: round it, however near)
		if HiveSpireShape.current != null and state == "walk":
			var rd := _spire_way(at, dt)
			hid = _sp_hid
			if hid or flat.length() > STAND_OFF:
				ang = fwd.signed_angle_to(rd, Vector3.UP)
		turn = clampf(ang, -TURN_V * dt, TURN_V * dt)
		yaw += turn
		if _stab_leg >= 0 or _slap_t >= 0.0 or _acid_t >= 0.0:
			pass  # (planted for the stab / the slap / the acid: no walking)
		elif state == "walk" and (hid or flat.length() > STAND_OFF) and absf(ang) < 0.8:
			v = WALK_V * maxf(0.3, 1.0 - LIMP * float(_n_severed()))
	elif marching and goal != Vector3.INF and state == "walk" and _stab_leg < 0:
		# (THE MARCH: nobody in its way: on for its goal)
		var flat := Vector3(goal.x - pos.x, 0, goal.z - pos.z)
		if flat.length() > 30.0:
			if HiveSpireShape.current != null:
				flat = _spire_way(goal, dt)
			var fwd := Basis(Vector3.UP, yaw) * Vector3.FORWARD
			var ang := fwd.signed_angle_to(flat, Vector3.UP)
			turn = clampf(ang, -TURN_V * dt, TURN_V * dt)
			yaw += turn
			if absf(ang) < 0.8:
				v = WALK_V * maxf(0.3, 1.0 - LIMP * float(_n_severed()))
	if v > 0.0 and hall.is_finite():
		_fit_t -= dt
		if _fit_t <= 0.0:
			_fit_t = 0.25
			_fit = _hall_fits(Basis(Vector3.UP, yaw) * Vector3.FORWARD)
		if not _fit:
			v = 0.0
	var d := Basis(Vector3.UP, yaw) * Vector3.FORWARD * v * dt
	pos += d
	if HiveSpireShape.current != null and v > 0.0:
		var out := HiveSpireShape.current.collide(pos, SPIRE_R, 45.0)  # (its body off the rock)
		pos += Vector3(out.x, 0.0, out.z).limit_length(2.0 * v * dt)
	pos.y = _gy(pos.x, pos.z)
	position = pos
	rotation = Vector3(0, yaw, 0)
	var stride := 13.0
	walk_u += (d.length() + absf(turn) * 22.0) / stride
	idle_u += dt / float(_len.get("idle", 6.0))
	var want := clampf(maxf(v / WALK_V, absf(turn) / (TURN_V * dt + 1e-5) * 0.7), 0.0, 1.0)
	walk_k = move_toward(walk_k, want, dt * 1.5)
	if _stab_leg >= 0:
		walk_k = 0.0
		_set_pose(_cyc["stab_l" if _stab_leg == 0 else "stab_r"], _stab_t / float(_len.get("stab_l", 2.2)), _cyc["idle"], idle_u, 0.0)
		return
	if _slap_t >= 0.0 and _cyc.has("slap_r"):
		walk_k = 0.0
		_set_pose(_slap_cyc(), _slap_t / SLAP_END, _cyc["idle"], idle_u, 0.0)
		return
	if _acid_t >= 0.0 and _cyc.has("acid"):
		walk_k = 0.0
		_set_pose(_cyc["acid"], _acid_t / ACID_END, _cyc["idle"], idle_u, 0.0)
		return
	_set_pose(_cyc["idle"], idle_u, _cyc["walk"], walk_u, walk_k)


func _set_pose(ca: int, ua: float, cb: int, ub: float, kb: float) -> void:
	_ca = ca
	_ua = ua
	_cb = cb
	_ub = ub
	_kb = kb
	_mat.set_shader_parameter("cyc_ab", Vector2i(ca, cb))
	_mat.set_shader_parameter("u_ab", Vector2(ua, ub))
	_mat.set_shader_parameter("k_ab", kb)
	var kn := PackedVector3Array()
	for li in 8:
		kn.append(_posed(_knee_tr[li]))
	_mat.set_shader_parameter("knees", kn)


# --- the stinger ---

## Rearing over the Fort, swaying round, tracking; then the lock.
func _aim(dt: float) -> void:
	if st < 0.02:
		aim_pt = torso_of(target)
	if st < LOCK_T and authority() and not (_can_take(target) and in_reach(target, KEEP)):
		_from_tip = tip
		_from_dir = tip_dir
		_retract()  # (it got out of reach, or died, before the lock)
		return
	ext = smoothstep(0.0, 0.45, st)
	_home_aim(dt)
	var at := aim_pt
	var r := root()
	var flat := Vector3(at.x - r.x, 0, at.z - r.z)
	var dist := flat.length()
	var out := flat / maxf(dist, 0.01)
	var side := out.cross(Vector3.UP)
	# (poised up and out toward it, swaying round: a snake's head, not a turret)
	var sway := sin(st * 3.3) * 7.0 + sin(st * 5.1 + 1.0) * 3.0
	# (out toward it and only a little above the abdomen's tip: in the pilot's view, not over their head)
	var want := r + out * clampf(dist * 0.45, 15.0, 45.0) + side * sway
	want.y = maxf(at.y + 14.0, _gy(want.x, want.z) + 12.0) + 4.0 * sin(st * 2.3)  # (reared over its prey's head: in a pilot's view, the cord arcing down to it from the abdomen)
	poise = _home().lerp(want, ext)
	tip = poise
	tip_dir = (root_dir().lerp((at - poise).normalized(), smoothstep(0.1, 0.6, st))).normalized()
	if st - dt < LOCK_T and st >= LOCK_T:
		_snd("whoosh", 4.0, 0.05, _dist())
		if _log:
			LogBatch.out("FORT lock on %s at %.0f m (#%d)" % [_name(target), aim_pt.distance_to(r), net_id])
	if st >= AIM_T:
		_strike_line()
		_go("strike")
		_snd("fort_strike", -6.0, 0.05, _dist())


## The aim homing on the target: whatever it's moved toward or away from the barb, at once; across the line,
## at most TRACK_V (the dodge: out-running that).
func _home_aim(dt: float) -> void:
	if not _can_take(target) or not _holds(target):
		return
	var to := torso_of(target)
	var los := (to - poise).normalized() if to.distance_to(poise) > 1.0 else Vector3.FORWARD
	var d := to - aim_pt
	var along := los * d.dot(los)
	aim_pt += along + (d - along).limit_length(TRACK_V * dt)
	lock = aim_pt


## The strike's line to the aim, on past it, never under the ground.
func _strike_line() -> void:
	lock_dir = (aim_pt - poise).normalized()
	strike_end = aim_pt + lock_dir * 5.0
	var g := _gy(strike_end.x, strike_end.z) + 0.5
	if strike_end.y < g:
		strike_end.y = g
	if Terrain.interior != null:
		var rock: Vector3 = Terrain.interior.ray(poise, strike_end)
		if rock.is_finite() and rock.distance_to(poise) > 1.0:
			if poise.distance_to(aim_pt) > poise.distance_to(rock):
				aim_pt = rock  # (nobody run through behind it)
			strike_end = rock
	if HiveSpireShape.current != null:
		var k := HiveSpireShape.current.cut(poise, strike_end)
		if k >= 0.0:
			strike_end = poise.lerp(strike_end, k)  # (into a Hive's spire: no further, nobody run through behind it)
			aim_pt = strike_end
	var sw := SeawallSite.current
	if sw != null and is_instance_valid(sw) and aim_pt.y < sw._top and not target is SeawallSite.WallUnit:  # (over the top: at who stands up there)
		var from := poise
		var kw := sw.cut(from, strike_end)
		if kw >= 0.0 and kw <= 0.001:  # (the barb itself in the concrete, close up against it: from its body)
			from = pos + Vector3.UP * 30.0
			kw = sw.cut(from, strike_end)
		if kw >= 0.0:
			strike_end = from.lerp(strike_end, kw)  # (into THE SEAWALL's concrete: the same)
			if poise.distance_to(aim_pt) > poise.distance_to(strike_end):
				aim_pt = strike_end


## The blow lands: who's on the line?
func _resolve() -> void:
	if not authority():
		_go("hold")  # (a client: the host's blow is the one that counts: "ftk" if it's this machine's pilot)
		return
	_units_struck(poise, strike_end, SLAM_R, UNIT_SLAM_DMG)
	if is_unit(target) and torso_of(target).distance_to(aim_pt) <= IMPALE_R + float(target.get("radius") if target.get("radius") != null else 4.0):
		_unit_hit(target, UNIT_KILL)  # (run through: wrecked)
		for who in _prey():
			if _holds(who) and _seg_dist(torso_of(who), poise, strike_end) <= SLAM_R:
				_slam(who)
		_go("hold")
		return
	var hit: Object = null
	var hd := INF
	for who in _prey():
		if not _holds(who):
			continue  # (out of its reach: neither run through nor slammed)
		var d := torso_of(who).distance_to(aim_pt)  # (where its aim had got to)
		if d < hd:
			hd = d
			hit = who
	if _log and target is Wingman:
		LogBatch.out("FORT strike: %s %.1f m off its aim (%.0f m/s, hd phase %d, panic '%s', melee %s)" % [_name(target), torso_of(target).distance_to(aim_pt), (target as Wingman).vel.length(), (target as Wingman)._hd_ph if (target as Wingman)._hd_k >= 0 else -1, (target as Wingman).panic, (target as Wingman).melee != null and (target as Wingman).melee.engaged])
	if _log and target is PilotMech:
		LogBatch.out("FORT strike: you %.1f m off its aim (%.0f m/s), %.0f m from the abdomen's tip, warning %s" % [torso_of(target).distance_to(aim_pt), (target as PilotMech).vel.length(),
			torso_of(target).distance_to(root()), "on" if _targeting_me() else "off"])
	if hit != null and hd <= IMPALE_R and not (hit is Wingman and (hit as Wingman).undying):  # (a MERC ACE is never run through: the slam below)
		for cov in ShieldBlock.coverers(hit, torso_of(hit), poise):
			if _shield_took(cov):
				return  # (COVERED: another machine's raised Type-92 in the barb's way took it: ShieldBlock.coverers)
		if _shield_took(hit):
			return
		_impale(hit)
		return
	for who in _prey():
		var d := _seg_dist(torso_of(who), poise, strike_end)
		if d <= SLAM_R and _holds(who):
			_slam(who)
	_snd("ground_hit", 8.0, 0.05, _dist())
	if Game.gore:
		Game.gore.dirt(strike_end, 3.0, 20)
	if _log:
		LogBatch.out("FORT strike: %s (nearest %.1f m from the spot)" % ["MISS or SLAM", hd])
	_go("hold")


static func _seg_dist(p: Vector3, a: Vector3, b: Vector3) -> float:
	var ab := b - a
	var k := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 1e-6), 0.0, 1.0)
	return p.distance_to(a + ab * k)


# Normal sorties have one local PilotMech. Builder AI also fly PilotMechs,
# so their damage, shields and death must follow the actual target.
func _ai_pilot_model(_p: PilotMech) -> MechModel:
	return null


## kind: "fort" the cord's slam, "fort_slap" the slap, "fort_stab" the stab's near miss (DeathCause.KIND: the death's name).
func _pilot_hit(p: PilotMech, part: String, amount: float, kind := "fort") -> void:
	if _ai_pilot_model(p) == null:
		m._on_player_hit(part, amount, kind)
	else:
		p.take_damage(part, amount, DeathCause.for_kind(kind))


## The cord's weight: thrown sideways in the air, knocked flat on the ground, and hurt.
func _slam(who: Object) -> void:
	var at := torso_of(who)
	var ab := strike_end - poise
	var k := clampf((at - poise).dot(ab) / maxf(ab.length_squared(), 1e-6), 0.0, 1.0)
	var away := at - (poise + ab * k)
	away.y = 0.0
	if away.length() < 0.5:
		away = lock_dir.cross(Vector3.UP) * (1.0 if randf() < 0.5 else -1.0)
	away = away.normalized()
	if who is RemotePilot:
		Net.send_fx("ftk", Vector3(_slot_of(who), 1, net_id), away)  # (another human: slammed on their own machine)
		return
	if who is PilotMech:
		var p := who as PilotMech
		if not p.grounded:
			p.vel += away * SLAM_SHOVE + Vector3.UP * 6.0
			p.jolt.emit(2.4)
		else:
			p.knock_down("FORT-CLASS", "", away * 16.0)
			p.jolt.emit(2.0)
		_pilot_hit(p, "torso", slam_dmg)
		m.sfx.play("fort_strike_hit", 8.0, 0.05)
		m.sfx.play("hull_tear", 2.0, 0.05)
	else:
		var w := who as Wingman
		if w.agl > 2.0:
			w.vel += away * SLAM_SHOVE + Vector3.UP * 6.0
		else:
			w.knock_down("FORT-CLASS", "", away * 16.0)
		w.take_damage("torso", slam_dmg, "fort")
		_snd("fort_strike_hit", 6.0, 0.05, w.pos.distance_to(m.player.pos))
	if _log:
		LogBatch.out("FORT SLAM %s (%s)" % [_name(who), "airborne: shoved" if (who is PilotMech and not (who as PilotMech).grounded) or (who is Wingman and (who as Wingman).agl > 2.0) else "knocked down"])


## THE SHIELD TAKES IT (ShieldBlock.stinger_faces: raised and facing the barb, or carried toward it): the barb runs
## through the Type-92 instead, tears it off the arm and carries it up and away (_impale_tick); the machine, alive, is
## slammed by the cord's weight. A remote human's is decided on their machine (_blow_me).
func _shield_took(who: Object) -> bool:
	var h: ShieldHusk = null
	if who is PilotMech:
		var p := who as PilotMech
		if p.invuln:
			return false
		var mo := _ai_pilot_model(p)
		if mo != null:
			if not mo.shield_fitted or not ShieldBlock.stinger_faces(p.yaw, mo.shield_side, mo.shield_block, lock_dir):
				return false
			h = ShieldBlock.rip(mo)
		else:
			if m.shield == null or not m.shield.stinger_block(lock_dir):
				return false
			h = m.shield.ripped
	elif who is Wingman:
		var w := who as Wingman
		if w.shield == null or not w.shield.stinger_block(lock_dir):
			return false
		h = w.shield.ripped
	else:
		return false
	_release_shield(Vector3.ZERO)
	_barb_shield = h
	victim = null
	_released = false
	_toss_side = 1.0 if randf() < 0.5 else -1.0
	_snd("hull_tear", 8.0, 0.05, torso_of(who).distance_to(m.player.pos))
	_snd("sword_clang", 10.0, 0.05, torso_of(who).distance_to(m.player.pos))
	var hit_any := false
	for w2 in _prey():
		if _seg_dist(torso_of(w2), poise, strike_end) <= SLAM_R and not _walled(root(), torso_of(w2)):
			_slam(w2)
			hit_any = hit_any or w2 == who
	if not hit_any:
		_slam(who)
	if _log:
		LogBatch.out("FORT SHIELD %s: the barb took the Type-92 and tore it away (#%d)" % [_name(who), net_id])
	_go("impale")
	return true


## The torn-off shield let go of the barb, thrown at `v` (if it's still on it).
func _release_shield(v: Vector3) -> void:
	if _barb_shield != null and is_instance_valid(_barb_shield) and _barb_shield.held:
		_barb_shield.release(v)
	_barb_shield = null


## Run through. You: the cockpit death (LastResort.impaled). A wingman: dead, held on the barb, lifted,
## flung aside (_impale_tick), seen from outside.
func _impale(who: Object) -> void:
	if who is RemotePilot:
		# (another human: run through on their own machine; here the barb buries itself where they were)
		Net.send_fx("ftk", Vector3(_slot_of(who), 0, net_id), lock_dir)  # (b: the barb's way, for their shield: _blow_me)
		_snd("hull_tear", 10.0, 0.05, torso_of(who).distance_to(m.player.pos))
		LogBatch.out("FORT IMPALE %s (a remote human)" % str(_slot_of(who)))
		_go("hold")
		return
	victim = who
	_released = false
	_toss_side = 1.0 if randf() < 0.5 else -1.0
	_snd("hull_tear", 10.0, 0.05, torso_of(who).distance_to(m.player.pos))
	_snd("fort_strike_hit", 10.0, 0.05, torso_of(who).distance_to(m.player.pos))
	if Game.gore:
		Game.gore.burst(torso_of(who), 1.5, Color(0.55, 0.85, 0.15), 18, false)  # (acid, and worse)
	if who is PilotMech:
		var p := who as PilotMech
		if _ai_pilot_model(p) != null:
			p.kill("FORT-CLASS")
		elif p.invuln or not m.last_resort.impaled("FORT-CLASS"):
			p.jolt.emit(2.5)
			if _log:
				LogBatch.out("FORT IMPALE ME (invulnerable: nothing)")
	else:
		var w := who as Wingman
		# (their scream and rasp on the open mic, then the acid's gurgle under it, cut off: the Developer 2026-10-17)
		var own := "impaled_%s" % w.callsign
		w._say(own if m.radio.line_length(own) > 0.0 else "lasered_%s" % w.callsign, 0.0)
		var ref: WeakRef = weakref(w)  # (not the node: the mission left inside 0.7 s, "Lambda capture at index 0 was freed", list item 76)
		get_tree().create_timer(0.7).timeout.connect(func():
			var w2 = ref.get_ref()
			if w2 != null:
				EatenVox.play(w2, "gurgle", -2.0, "Radio"))
		w._die("FORT-CLASS")
		w.held_by = self
		if w.model:
			w.model.rotation = Vector3(0.0, w.model.rotation.y, 0.0)  # (not toppled: hung on the barb)
			w.model.grounded = false  # (off its feet: limp, no stride as the barb hauls it about: the Developer 2026-11-07 "make sure TSFs dont bicycle kick legs when impaled")
		w.vel = Vector3.ZERO
	if _log:
		LogBatch.out("FORT IMPALE %s (#%d)" % [_name(who), net_id])
	_go("impale")


## A victim on the stinger: driven through (0.35 s), lifted high and shaken (to 1.3 s), whipped round and
## flung off (1.6 s), then the cord pulls in.
func _impale_tick(dt: float) -> void:
	var r := root()
	var flat := Vector3(strike_end.x - r.x, 0, strike_end.z - r.z).normalized()
	var side := flat.cross(Vector3.UP) * _toss_side
	var through := strike_end + lock_dir * 3.0
	var lift := r + flat * 34.0 + Vector3.UP * 26.0
	var fling := r + (flat * 0.5 + side).normalized() * 40.0 + Vector3.UP * 14.0
	if st < 0.35:
		tip = strike_end.lerp(through, smoothstep(0.0, 0.35, st))
		tip_dir = lock_dir
	elif st < 1.3:
		var k := smoothstep(0.35, 1.3, st)
		tip = through.lerp(lift, k) + Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * 0.6 * k
		tip_dir = lock_dir.slerp((flat + Vector3.UP * 0.25).normalized(), k)
	else:
		var k := smoothstep(1.3, 1.65, st)
		tip = lift.lerp(fling, k)
		tip_dir = (flat + Vector3.UP * 0.25).normalized().slerp((side + Vector3.UP * 0.1).normalized(), k)
	_drip.global_position = tip - tip_dir * 6.0
	_drip.emitting = victim is Wingman and not _released
	if _barb_shield != null and is_instance_valid(_barb_shield) and _barb_shield.held:
		# (the Type-92 run through on the barb, its face across the cord, carried up, shaken, flung off)
		var bs := Basis.looking_at(tip_dir, Vector3.UP if absf(tip_dir.y) < 0.95 else Vector3.FORWARD)
		bs = bs.rotated(tip_dir, sin(st * 7.0) * 0.3)
		_barb_shield.global_transform = Transform3D(bs, Game.to_render(tip - tip_dir * 2.5))  # (the husk is a render-frame node: ShieldHusk)
		if st >= 1.55:
			_release_shield(_tip_v.limit_length(55.0) + Vector3.UP * 6.0)
			_snd("whoosh", 6.0, 0.05, tip.distance_to(m.player.pos))
	if victim is Wingman and not _released:
		var w := victim as Wingman
		# Hung on the barb, facing the cord it's run through on, swinging.
		var tor := tip - tip_dir * 5.5
		var b := Basis.looking_at(-tip_dir, Vector3.UP if absf(tip_dir.y) < 0.95 else Vector3.FORWARD)
		b = b.rotated(tip_dir, sin(st * 7.0) * 0.25)
		w.basis = b
		w.pos = tor - b * TORSO
		w.position = w.pos
		w.agl = w.pos.y - _gy(w.pos.x, w.pos.z)
		if st >= 1.55:
			_released = true
			var v := _tip_v.limit_length(55.0) + Vector3.UP * 6.0
			_tossed.append([w, v, Vector3(randf_range(-1, 1), randf_range(-0.3, 0.3), randf_range(-1, 1)).normalized(), randf_range(2.5, 4.5)])
			_snd("whoosh", 8.0, 0.05, w.pos.distance_to(m.player.pos))
			if _log:
				LogBatch.out("FORT toss %s at %.0f m/s" % [w.callsign, v.length()])
	if st >= 1.9:
		_drip.emitting = false
		victim = null
		_retract()


func _retract() -> void:
	_release_shield(Vector3.UP * 4.0)
	_from_tip = tip
	_from_dir = tip_dir
	_go("retract")


# --- the tail slap ---

static func _fwd_at(phi: float) -> Vector3:
	return Basis(Vector3.UP, phi) * Vector3.FORWARD


## Close enough in for the slap: within SLAP_R of the abdomen's tip, not under it, round its front and flanks.
func _slap_ok(who: Object) -> bool:
	var r := root()
	var at := torso_of(who)
	if Vector2(at.x - r.x, at.z - r.z).length() > SLAP_R or Vector2(at.x - pos.x, at.z - pos.z).length() < R_MIN * 0.8:
		return false
	if absf(at.y - r.y) > 32.0 or _walled(r, at):
		return false
	var fwd := Basis(Vector3.UP, yaw) * Vector3.FORWARD
	return absf(fwd.signed_angle_to(Vector3(at.x - pos.x, 0, at.z - pos.z), Vector3.UP)) <= ARC


## host: it picks the side and the angle (a client: the host's, from "ft").
func _slap_start(host := true) -> void:
	_sting = false
	_slapped = true
	if host:
		_slap_dir = 1.0 if randf() < 0.5 else -1.0
		var at := torso_of(target)
		_slap_high = at.y - TORSO.y - _gy(at.x, at.z) > SLAP_HIGH
	_slap_track()
	_slap_done = []
	_slap_t = 0.0
	_go("coil")
	_net_send(0.0, true)
	_snd("fort_groan", 6.0, 0.05, _dist())


## Where its prey is from the abdomen's tip: its bearing, the sweep's radius, its height.
func _slap_track() -> void:
	if not _can_take(target):
		return
	_slap_c = root()
	var r := _slap_c
	var at := torso_of(target)
	_slap_brg = atan2(-(at.x - r.x), -(at.z - r.z))
	var d := maxf(Vector2(at.x - r.x, at.z - r.z).length(), 6.0)
	_slap_rad = clampf(d + SLAP_PAST, 22.0, SLAP_R + SLAP_PAST + 4.0)
	_slap_h = (at.y - r.y) * _slap_rad / d  # (the barb that low, out past it, so the cord's line from the tail runs through it)
	var out := Vector3(at.x - r.x, 0, at.z - r.z) / d * _slap_rad
	if r.y + _slap_h < _gy(r.x + out.x, r.z + out.z) + 2.0:
		# (that would be in the ground: low and close in, it comes round with the barb itself at it)
		_slap_rad = d + 2.0
		_slap_h = at.y - r.y


## The sweep's start (wound back past its prey) and the fraction of it where it crosses the prey's bearing.
func _slap_phi0() -> float:
	return _slap_brg - _slap_dir * (SLAP_ARC * 0.55 + 0.15)


## The barb at bearing phi, a of the way through the sweep, rad_k of the sweep's radius out: level at its prey's
## height, or (overhead) high where it starts and down through its prey's height as it crosses it.
func _slap_tip(phi: float, a: float, rad_k: float) -> Vector3:
	var cross := (SLAP_ARC * 0.55 + 0.15) / (SLAP_ARC + 0.15)
	var h := _slap_h + ((cross - a) * 36.0 if _slap_high else 0.5)
	var p := _slap_c + _fwd_at(phi) * _slap_rad * rad_k + Vector3.UP * h
	p.y = maxf(p.y, _gy(p.x, p.z) + 2.0)
	return p


## COIL: drawn out and wound round to one side of its prey, trembling (the tell).
func _coil(dt: float) -> void:
	if st < SLAP_WIND - 0.12:
		_slap_track()
	var e := smoothstep(0.0, SLAP_WIND * 0.8, st)
	ext = e
	_slap_phi = _slap_phi0()
	var want := _slap_tip(_slap_phi, 0.0, lerpf(0.55, 0.85, e)) + Vector3(0, 0.8 * sin(st * 40.0) * e, 0)
	tip = _home().lerp(want, e)
	tip_dir = root_dir().slerp((_fwd_at(_slap_phi) - _fwd_at(_slap_phi + _slap_dir * PI * 0.5) * 0.4).normalized(), e)
	if st >= SLAP_WIND:
		_go("slap")
		_snd("whoosh", 8.0, 0.05, _dist())


## SLAP: swept round through its prey's bearing; whatever's on the cord as it passes is struck.
func _slap(_dt: float) -> void:
	var k := clampf(st / SLAP_SWEEP, 0.0, 1.0)
	var a := k * k * (3.0 - 2.0 * k)
	var prev := _slap_phi
	_slap_phi = _slap_phi0() + _slap_dir * (SLAP_ARC + 0.15) * a
	tip = _slap_at(a)
	tip_dir = (_fwd_at(_slap_phi) + _fwd_at(_slap_phi + _slap_dir * PI * 0.5) * 0.7).normalized()
	ext = 1.0
	if authority():
		_slap_sweep(prev, _slap_phi)
	if st >= SLAP_SWEEP:
		_retract()


## The barb a of the way through the sweep.
func _slap_at(a: float) -> Vector3:
	return _slap_tip(_slap_phi0() + _slap_dir * (SLAP_ARC + 0.15) * a, a, lerpf(0.85, 1.0, minf(a * 2.0, 1.0)))


## The host: prey whose bearing the cord swept across this tick, near enough to the cord (as it was the moment it
## crossed them, not where this tick's end has it: a slow frame rate's long steps).
func _slap_sweep(prev: float, now: float) -> void:
	var r := _slap_c
	for who in _prey():
		if who in _slap_done:
			continue
		var at := torso_of(who)
		var b := atan2(-(at.x - r.x), -(at.z - r.z))
		var d0 := angle_difference(b, prev)
		var d1 := angle_difference(b, now)
		if not (signf(d0) != signf(d1) and absf(d0) < 1.5 and absf(d1) < 1.5):
			continue
		var phi_c := prev + angle_difference(prev, now) * absf(d0) / maxf(absf(d0) + absf(d1), 1e-5)
		var tc := _slap_at(clampf(angle_difference(_slap_phi0(), phi_c) * _slap_dir / (SLAP_ARC + 0.15), 0.0, 1.0))
		var off := _seg_dist(at, r, tc)  # (from the sweep's centre: the abdomen's tip lashes about under it)
		if _log:
			LogBatch.out("FORT SLAP past %s: %.1f m off the cord, %.1f m from the barb (it %.1f m out, %.1f m up; the sweep %.1f m out, the barb %.1f m up)" % [_name(who), off, at.distance_to(tc),
				Vector2(at.x - r.x, at.z - r.z).length(), at.y - r.y, _slap_rad, tc.y - r.y])
		if off > SLAP_HIT_R or _walled(r, at):
			continue
		_slap_done.append(who)
		var barb := at.distance_to(tc) <= SLAP_BARB_R + 2.0
		var push := _fwd_at(now + _slap_dir * PI * 0.5) * SLAP_SHOVE + Vector3.UP * (-SLAP_DOWN if _slap_high else SLAP_LIFT)
		_slap_hit(who, barb, push)
	if Game.allies == null:
		return
	for u in Game.allies.units:
		if u == null or u in _slap_done or not _can_take(u):
			continue
		var at: Vector3 = torso_of(u)
		if at.distance_to(r) > _slap_rad + 12.0:
			continue
		var b := atan2(-(at.x - r.x), -(at.z - r.z))
		var d0 := angle_difference(b, prev)
		var d1 := angle_difference(b, now)
		if not (signf(d0) != signf(d1) and absf(d0) < 1.5 and absf(d1) < 1.5):
			continue
		var phi_c := prev + angle_difference(prev, now) * absf(d0) / maxf(absf(d0) + absf(d1), 1e-5)
		var tc := _slap_at(clampf(angle_difference(_slap_phi0(), phi_c) * _slap_dir / (SLAP_ARC + 0.15), 0.0, 1.0))
		if _seg_dist(at, r, tc) > SLAP_HIT_R + float(u.get("radius") if u.get("radius") != null else 4.0):
			continue
		if not u is SeawallSite.WallUnit and _walled(r, at):
			continue
		_slap_done.append(u)
		_unit_hit(u, UNIT_SLAP_BARB_DMG if at.distance_to(tc) <= SLAP_BARB_R + 2.0 else UNIT_SLAP_DMG)


func _slap_hit(who: Object, barb: bool, push: Vector3) -> void:
	if who is RemotePilot:
		Net.send_fx("ftk", Vector3(_slot_of(who), 3 if barb else 2, net_id), push)  # (another human: slapped on their own machine)
		return
	if who is PilotMech:
		_slapped_me(who as PilotMech, barb, push)
	else:
		var w := who as Wingman
		w.take_damage("torso", SLAP_BARB_DMG if barb else SLAP_DMG, "fort_slap")
		w.vel += push
		if push.y < 0.0 or w.agl < 2.0:
			w.knock_down("FORT-CLASS", "", push * 0.4)
		_snd("fort_strike_hit", 6.0, 0.05, w.pos.distance_to(m.player.pos))
	if _log:
		LogBatch.out("FORT SLAP %s%s, thrown %.0f m/s (%s)" % [_name(who), " ON THE BARB" if barb else "", push.length(), "overhead: down" if _slap_high else "level"])


## The slap on this machine: hurt, and thrown careening the way the cord went (PilotMech.throw_tumble; driven
## down from the overhead one, the landing slams it into the ground).
func _slapped_me(p: PilotMech, barb: bool, push: Vector3) -> void:
	_pilot_hit(p, "torso", SLAP_BARB_DMG if barb else SLAP_DMG, "fort_slap")
	m.sfx.play("fort_strike_hit", 9.0, 0.05)
	if barb:
		m.sfx.play("hull_tear", 4.0, 0.05)
	if not p.alive:
		return
	var sgn := 1.0 if push.dot(p.flat_right()) >= 0.0 else -1.0
	p.throw_tumble(push, -sgn * randf_range(5.0, 8.0) * (1.3 if barb else 1.0), randf_range(1.0, 1.5), "FORT-CLASS")
	p.jolt.emit(2.6 if barb else 2.0)


# --- the acid ---

static func _acid_kind(who: Object) -> bool:
	return is_unit(who) and str(who.get("kind")) in ACID_KINDS


## A fortification (or now and then any unit) in front of it, in the mist's range.
func _acid_ok(who: Object) -> bool:
	if not is_unit(who):
		return false
	var at := who.get("pos") as Vector3
	var flat := Vector3(at.x - pos.x, 0, at.z - pos.z)
	var fwd := Basis(Vector3.UP, yaw) * Vector3.FORWARD
	return flat.length() > ACID_MIN and flat.length() < ACID_MAX and absf(fwd.signed_angle_to(flat, Vector3.UP)) < ACID_FRONT \
		and (who is SeawallSite.WallUnit or not _walled(pos + Vector3(0, 30.0, 0), at + Vector3(0, 5.0, 0)))


func _acid_start() -> void:
	_acid_at = target.get("pos") as Vector3
	_acid_t = 0.0
	_go("acid")
	_net_send(0.0, true)
	_snd("fort_groan", 7.0, 0.05, _dist(), 0.7)


func mouth() -> Vector3:
	return _xf() * _posed(_mouth_tr)


## The tell, then the mist from its mouth over the spot (it follows a moving target slowly), then done.
func _acid(dt: float) -> void:
	if _can_take(target):
		_acid_at = _acid_at.move_toward(target.get("pos") as Vector3, 4.0 * dt)
	if st - dt < ACID_WIND and st >= ACID_WIND:
		_cloud_add(_acid_at)
		_snd("acid_spray", 8.0, 0.05, _dist(), 0.8)
	var on := st >= ACID_WIND and st < ACID_WIND + ACID_SPRAY
	_spray_fx(on)
	if on and not _clouds.is_empty():
		var c: Array = _clouds[_clouds.size() - 1]
		c[0] = _acid_at
		c[1] = ACID_CLOUD_T + ACID_WIND + ACID_SPRAY - st
	if st >= ACID_WIND + ACID_SPRAY:
		_spray_fx(false)
		_go("walk")
		cool = COOL_T + randf() * 1.5


## The mist from the mouth to the spot: big soft drops thrown in an arc.
func _spray_fx(on: bool) -> void:
	if _spray == null:
		if not on:
			return
		_spray = CPUParticles3D.new()
		_spray.amount = 160
		_spray.lifetime = 1.3
		_spray.local_coords = false
		_spray.spread = 16.0
		_spray.gravity = Vector3(0, -14, 0)
		_spray.scale_amount_min = 2.5
		_spray.scale_amount_max = 6.0
		_spray.mesh = _acid_puff_mesh(0.8)
		m.world_root.add_child(_spray)
	_spray.emitting = on
	if on:
		var mo := mouth()
		var to := _acid_at + Vector3.UP * 4.0 - mo
		var d := maxf(to.length(), 1.0)
		_spray.position = mo  # (a child of world_root: its frame is the world's)
		_spray.direction = (to / d + Vector3.UP * 0.25).normalized()
		var v := sqrt(14.0 * d) * 0.85  # (thrown to come down on it)
		_spray.initial_velocity_min = v * 0.85
		_spray.initial_velocity_max = v * 1.1


func _acid_puff_mesh(alpha: float) -> QuadMesh:
	var q := QuadMesh.new()
	q.size = Vector2(1.6, 1.6)
	var mt := StandardMaterial3D.new()
	mt.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mt.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mt.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mt.billboard_keep_scale = true  # (else the particles' scale is dropped: every puff its 1.6 m)
	mt.vertex_color_use_as_albedo = true
	var g := GradientTexture2D.new()
	g.fill = GradientTexture2D.FILL_RADIAL
	g.fill_from = Vector2(0.5, 0.5)
	g.fill_to = Vector2(1.0, 0.5)
	var gr := Gradient.new()
	gr.set_color(0, Color(0.92, 0.98, 0.45, alpha))  # (a pale, sickly yellow: it reads on grass and dirt alike)
	gr.set_color(1, Color(0.8, 0.9, 0.3, 0.0))
	g.gradient = gr
	mt.albedo_texture = g
	mt.cull_mode = BaseMaterial3D.CULL_DISABLED
	q.material = mt
	return q


## A cloud of it on the ground, lingering, drifting up, eating what's in it.
func _cloud_add(at: Vector3) -> void:
	var ps := CPUParticles3D.new()
	ps.amount = 48
	ps.lifetime = 3.0
	ps.local_coords = false
	ps.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	ps.emission_sphere_radius = ACID_CLOUD_R * 0.75
	ps.direction = Vector3.UP
	ps.spread = 40.0
	ps.initial_velocity_min = 0.8
	ps.initial_velocity_max = 2.5
	ps.gravity = Vector3(0, 0.6, 0)
	ps.scale_amount_min = 6.0
	ps.scale_amount_max = 11.0
	ps.mesh = _acid_puff_mesh(0.6)
	m.world_root.add_child(ps)
	ps.position = at + Vector3.UP * 4.0
	_clouds.append([at, ACID_CLOUD_T + ACID_SPRAY, ps])
	_snd("acid_sizzle", 6.0, 0.05, at.distance_to(m.player.pos), 1.0, 90.0)


## The clouds: drifting, thinning out, and (the host) eating what's in them, four times a second. Your canopy (yours
## alone, on every machine): streaked while you're in one, clearing after.
func _clouds_tick(dt: float) -> void:
	var me: PilotMech = m.player
	var in_it := false
	for i in range(_clouds.size() - 1, -1, -1):
		var c: Array = _clouds[i]
		c[1] = float(c[1]) - dt
		var ps: CPUParticles3D = c[2]
		var at: Vector3 = c[0]
		ps.position = at + Vector3.UP * 4.0
		if float(c[1]) <= 0.0:
			ps.emitting = false
			if float(c[1]) <= -ps.lifetime:
				ps.queue_free()
				_clouds.remove_at(i)
			continue
		if me != null and me.alive and me.phase == "mech" and _in_cloud(torso_of(me) - Vector3.UP * TORSO.y * 0.5, at):
			in_it = true
	_acid_k = clampf(_acid_k + (dt * 0.9 if in_it else -dt * 0.12), 0.0, 1.0)
	if _acid_glass >= 0.0:
		_acid_k = _acid_glass  # (tests: --acidglass=0.8 holds it there)
	_acid_screen_tick()
	if not authority() or _clouds.is_empty():
		return
	_acid_tick -= dt
	if _acid_tick > 0.0:
		return
	_acid_tick = 0.25
	for c in _clouds:
		if float(c[1]) <= 0.0:
			continue
		var at: Vector3 = c[0]
		if Game.allies != null:
			for u in Game.allies.units:
				if u != null and _can_take(u) and _in_cloud(u.pos, at):
					u.ally_hit("torso", ACID_UNIT_DPS * 0.25, "acid")
		for who in _prey():
			if not _in_cloud(torso_of(who) - Vector3.UP * TORSO.y * 0.5, at):
				continue
			if who is RemotePilot:
				Net.send_fx("ftk", Vector3(_slot_of(who), 4, net_id), Vector3(0.25, 0, 0))
			elif who is PilotMech:
				_acid_on_me(who as PilotMech, 0.25)
			else:
				var w := who as Wingman
				w.take_damage("torso", ACID_TSF_DPS * 0.25, "fort_acid")
				w.take_damage("l_leg", ACID_TSF_DPS * 0.125, "fort_acid")
				w.take_damage("r_leg", ACID_TSF_DPS * 0.125, "fort_acid")


func _in_cloud(p: Vector3, at: Vector3) -> bool:
	return Vector2(p.x - at.x, p.z - at.z).length() < ACID_CLOUD_R and p.y - at.y < ACID_CLOUD_H


func _acid_on_me(p: PilotMech, secs: float) -> void:
	if not p.alive or p.invuln:
		return
	var why := DeathCause.for_kind("fort_acid")  # (straight on the parts: no hit barks or thuds four times a second)
	p.take_damage("torso", ACID_TSF_DPS * secs, why)
	p.take_damage("l_leg", ACID_TSF_DPS * secs * 0.5, why)
	p.take_damage("r_leg", ACID_TSF_DPS * secs * 0.5, why)


## Your canopy running with it (the cockpit view only): shaders/acid_canopy.gdshader.
func _acid_screen_tick() -> void:
	if _acid_k <= 0.0 and _acid_screen == null:
		return
	if _acid_screen == null:
		var cl := CanvasLayer.new()
		cl.layer = -1  # (on the glass: under the HUD's projection)
		add_child(cl)
		_acid_screen = ColorRect.new()
		_acid_screen.set_anchors_preset(Control.PRESET_FULL_RECT)
		_acid_screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var sm := ShaderMaterial.new()
		sm.shader = load("res://shaders/acid_canopy.gdshader")
		_acid_screen.material = sm
		cl.add_child(_acid_screen)
	_acid_screen.visible = _acid_k > 0.0 and not m.chase
	(_acid_screen.material as ShaderMaterial).set_shader_parameter("amount", _acid_k)
	(_acid_screen.material as ShaderMaterial).set_shader_parameter("tsec", t)


## Allied units within r of the segment a..b take dmg (the stinger's cord coming down past them).
func _units_struck(a: Vector3, b: Vector3, r: float, dmg: float) -> void:
	if Game.allies == null or not authority():
		return
	for u in Game.allies.units:
		if u == null or u == target or not _can_take(u):
			continue
		if _seg_dist(torso_of(u), a, b) <= r + float(u.get("radius") if u.get("radius") != null else 4.0) and (u is SeawallSite.WallUnit or not _walled(root(), torso_of(u))):
			_unit_hit(u, dmg)


## The host: a blow on an allied unit (its own system wrecks it, tells the clients, burns).
func _unit_hit(u: Object, dmg: float) -> void:
	var at := torso_of(u)
	u.ally_hit("torso", dmg, "fort")
	# (a tank or truck under the cord: a duller tear, not the big crash. That one means a TSF was struck: the Developer 2026-12-09 #4,
	# "stinger plays the metal crash sound effect even when missing", the miss on them landing on the vehicles round them)
	_snd("hull_tear", 0.0, 0.05, at.distance_to(m.player.pos))
	if Game.gore:
		Game.gore.dirt(at, 3.0, 24)
	if _log:
		LogBatch.out("FORT %s %s (%.0f)" % ["WRECKS" if dmg >= UNIT_KILL else "hits", _name(u), dmg])


func _slap_cyc() -> int:
	var right := _slap_dir > 0.0  # (sweeping round to its left: wound to its right first)
	if SLAP_CYC_FLIP:
		right = not right
	return int(_cyc["slap_r" if right else "slap_l"])


## The flung wrecks: through the air, tumbling, into the ground, and left lying.
func _toss_tick(dt: float) -> void:
	for i in range(_tossed.size() - 1, -1, -1):
		var e: Array = _tossed[i]
		var w: Wingman = e[0]
		if not is_instance_valid(w):
			_tossed.remove_at(i)
			continue
		var v: Vector3 = e[1]
		v.y -= 16.0 * dt
		e[1] = v
		w.pos += v * dt
		w.basis = w.basis.rotated(e[2], float(e[3]) * dt).orthonormalized()
		var g := _gy(w.pos.x, w.pos.z)
		if w.pos.y <= g and v.y < 0.0:
			w.pos.y = g
			var lie := MechModel.ground_basis(randf() * TAU, Terrain.normal(w.pos.x, w.pos.z) if Terrain.interior == null else Vector3.UP, 1.0)
			w.basis = lie
			if w.model:
				w.model.rotation = Vector3(0.0, w.model.rotation.y, 1.2 if randf() < 0.5 else -1.2)  # (on its side)
				w.model.grounded = true
			w.vel = Vector3.ZERO
			w.agl = 0.0
			w.held_by = null
			if Game.bombing:
				Game.bombing.explosion(w.pos + Vector3(0, 3, 0), 0.5)
			if Game.gore:
				Game.gore.dirt(w.pos, 4.0, 30)
			_snd("ground_hit", 10.0, 0.05, w.pos.distance_to(m.player.pos))
			_tossed.remove_at(i)
			if _log:
				LogBatch.out("FORT: %s's wreck hits the ground" % w.callsign)
			continue
		w.position = w.pos


## The cord along a curve from the abdomen's tip to the stinger's point (tip, pointing tip_dir).
func _pose_cord() -> void:
	tent.visible = ext > 0.01 or state != "walk"
	_mat.set_shader_parameter("hide_spike", 1.0 if tent.visible else 0.0)  # (out on the cord: not on the abdomen too)
	# (shrunk onto its seat: at root(), out past its point, the hide round it was dragged out into sheets; the Developer 2026-11-09)
	_mat.set_shader_parameter("spike_base", _seat())
	if not tent.visible:
		_cord_o.clear()
		return
	pose_cord_on(_tmat, cord_root(), cord_dir(), tip, tip_dir, yaw, self)


## The cord's shader set for a curve from `r` (leaving along d0) to the stinger's point at `at`, pointing `along`: the Fort
## itself and the flight recorder's copy (Puppet), in that mesh node's space.
static func pose_cord_on(tm: ShaderMaterial, r: Vector3, d0: Vector3, at: Vector3, along: Vector3, face_yaw: float, own: FortClass = null) -> void:
	var end := at - along * STING_LEN
	var span := r.distance_to(end)
	var a := span * 0.38 + 4.0
	var p1 := r + d0 * a
	var p2 := end - along * a
	var n := 48
	var pts := PackedVector3Array()
	var acc := PackedFloat32Array()
	var total := 0.0
	var off := own._cord_off(r, p1, p2, end) if own != null else PackedVector3Array()  # (round its own body and legs)
	for i in n + 1:
		var u := float(i) / n
		var q := _bez(r, p1, p2, end, u)
		if not off.is_empty():
			q += off[i / 2] if i % 2 == 0 else (off[i / 2] + off[i / 2 + 1]) * 0.5
		if i > 0:
			total += q.distance_to(pts[i - 1])
		pts.append(q)
		acc.append(total)
	var jp := PackedVector3Array()
	var jt := PackedVector3Array()
	var ju := PackedVector3Array()
	var k := 0
	for j in JOINTS:
		var want := total * float(j) / float(JOINTS - 1)
		while k < n - 1 and acc[k + 1] < want:
			k += 1
		var f := clampf((want - acc[k]) / maxf(acc[k + 1] - acc[k], 1e-5), 0.0, 1.0)
		jp.append(pts[k].lerp(pts[k + 1], f))
		jt.append((pts[k + 1] - pts[k]).normalized())
	jt[0] = d0
	jt[JOINTS - 1] = along
	var up := Vector3.UP - d0 * d0.dot(Vector3.UP)
	up = up.normalized() if up.length() > 0.01 else Basis(Vector3.UP, face_yaw) * Vector3.BACK
	for j in JOINTS:
		up = up - jt[j] * jt[j].dot(up)
		up = up.normalized() if up.length() > 0.01 else jt[j].cross(Vector3.RIGHT).normalized()
		ju.append(up)
	tm.set_shader_parameter("jp", jp)
	tm.set_shader_parameter("jt", jt)
	tm.set_shader_parameter("ju", ju)
	tm.set_shader_parameter("girth", clampf(1.0 / sqrt(maxf(total / TENT_LEN, 0.1)), 0.6, 1.1))
	# (no glow on the barb: it stays the body's spike red - fort_tentacle.gdshader; the lock warning is the HUD's)


## THE CORD KEEPS OUT OF ITS OWN BODY (the Developer 2026-12-27: "fix clipping through its own body and legs where possible"): how far
## each of CORD_N + 1 points along the curve is moved, so that it bends round the legs, the hide and the abdomen it would run through.
## Only the drawing: what it strikes is as it was. Each solid shoves the whole stretch of cord by it one way, square to both, the same
## way for as long as they touch (_cord_way), or a cord across a leg would be split to both sides of it; the move is eased, so passing
## a leg in a sweep is a quick slide round it. Its two ends stay where they are: the abdomen's tip, and the barb on its prey.
const CORD_N := 24
const CORD_R := 1.3  # m: the cord's own thickness, a little over
const CORD_SEE := 900.0  # m from the camera: further off nobody sees it
var _cord_o := PackedVector3Array()
var _cord_way := {}  # solid -> the way it shoves the cord
static var _cord_old := "--fort-cord-old" in OS.get_cmdline_user_args()  # (tests: as it was, the A/B)


## Its solids in its own frame: [a, b, radius]. Leg i's shin and thigh are 2i, 2i + 1 (an empty one: cut off).
func _cord_solids() -> Array:
	_tr_prep_xf()
	_tr_prep_pose()
	var out: Array = []
	for li in 8:
		var kn := _tr_kf[li * 2]
		out.append([] if severed & (1 << li) else [kn, _tr_kf[li * 2 + 1], 1.9])
		out.append([kn, _leg_top(li, kn), 2.4])
	for i in _tr_hc.size():
		out.append([_tr_hc[i], _tr_hc[i], _tr_hr[i]])
	if not _low() and not own_body:
		out.append_array(ABDO_CAPS)
		# (the abdomen's end swings about as it aims and slaps: from where it's at rest to where the cord comes out of it now)
		out[out.size() - 2] = [ABDO_CAPS[2][0], _seat() - (_posed(_point_tr) - _posed(_barb_mid_tr)).normalized() * 5.0, 6.0]
	return out


func _cord_off(r: Vector3, p1: Vector3, p2: Vector3, end: Vector3) -> PackedVector3Array:
	if _cord_old or _foot_tr.is_empty() or pos.distance_squared_to(m.player.pos) > CORD_SEE * CORD_SEE:
		_cord_o.clear()
		return PackedVector3Array()
	var sol := _cord_solids()
	var a := _tr_xi * r
	var b := _tr_xi * p1
	var c := _tr_xi * p2
	var d := _tr_xi * end
	var box := AABB(a, Vector3.ZERO).expand(b).expand(c).expand(d)
	var p := PackedVector3Array()
	var w := PackedFloat32Array()
	for i in CORD_N + 1:
		var q := _bez(a, b, c, d, float(i) / CORD_N)
		p.append(q)
		w.append(smoothstep(1.0, 12.0, q.distance_to(a)) * smoothstep(0.0, 5.0, q.distance_to(d)))
	var o := PackedVector3Array()
	o.resize(CORD_N + 1)
	var way := {}
	for pass_i in 2:
		for si in sol.size():
			var s: Array = sol[si]
			if s.is_empty():
				continue
			var sa: Vector3 = s[0]
			var sb: Vector3 = s[1]
			var rr: float = float(s[2]) + CORD_R
			if not box.grow(rr + 6.0).intersects(AABB(sa, Vector3.ZERO).expand(sb).grow(0.01)):
				continue
			var deep := 0.0
			var di := -1
			var from := PackedVector3Array()
			from.resize(CORD_N + 1)
			for i in range(1, CORD_N):
				var q := p[i] + o[i]
				from[i] = q - Geometry3D.get_closest_point_to_segment(q, sa, sb)
				var pen := (rr - from[i].length()) * w[i]
				if pen > deep:
					deep = pen
					di = i
			if di < 0:
				continue
			var n: Vector3 = way.get(si, _cord_way.get(si, Vector3.ZERO))
			var tan := (p[di + 1] + o[di + 1] - p[di - 1] - o[di - 1]).normalized()
			var fresh := from[di] - tan * from[di].dot(tan)
			if sa.distance_squared_to(sb) > 1.0:
				var x := tan.cross((sb - sa).normalized())
				if x.length() > 0.2:
					x = x.normalized()
					fresh = x * (1.0 if x.dot(n if n != Vector3.ZERO else fresh) >= 0.0 else -1.0)
			if fresh.length() < 0.01:
				fresh = tan.cross(Vector3.RIGHT)
			n = fresh.normalized()
			way[si] = n
			for i in range(1, CORD_N):
				var f := from[i]
				var l2 := f.length_squared()
				if l2 < rr * rr:
					var k := f.dot(n)
					o[i] += n * (sqrt(maxf(k * k - l2 + rr * rr, 0.0)) - k) * w[i]
		for soft in 2:  # (eased along the cord: a bend, not a kink)
			var was := o.duplicate()
			for i in range(1, CORD_N):
				o[i] = was[i] * 0.5 + (was[i - 1] + was[i + 1]) * 0.25
	_cord_way = way
	if _cord_o.size() != o.size():
		_cord_o = o
	else:
		var e := 1.0 - exp(-(90.0 if state in ["slap", "strike"] else (30.0 if state in ["coil", "retract"] else 14.0)) * get_process_delta_time())
		for i in o.size():
			_cord_o[i] = _cord_o[i].lerp(o[i], e)
	var out := PackedVector3Array()
	for v in _cord_o:
		out.append(_tr_xf.basis * v)
	return out


static func _bez(a: Vector3, b: Vector3, c: Vector3, d: Vector3, u: float) -> Vector3:
	var v := 1.0 - u
	return a * v * v * v + b * 3.0 * v * v * u + c * 3.0 * v * u * u + d * u * u * u


# --- the warning ---

func _targeting_me() -> bool:
	return target == m.player and ((state == "aim" and st >= WARN_T) or state == "strike") and _holds(target)


## The barb on the HUD when it's about to strike you (WARN_T on): the red priority-target brackets and dot the
## Laser-class get (Hud._priority_targets, which calls this in its own pass), sized by range, its distance
## under it (off screen, an arrow at the edge); and STRIKE IMMINENT, flashing, where the HUD's warnings go.
func draw_hud(ci: CanvasItem, f: Font, w: float, h: float) -> void:
	_draw_knees(ci, f, w, h)
	if not _targeting_me():
		return
	draw_strike_warning(m.hud, ci, f, w, h, tip, tip.distance_to(torso_of(m.player)), t)


## STRIKE IMMINENT: the brackets on a stinger coming at you (or the arrow to it), the banner. The Fort-class's, HiveDefences'.
static func draw_strike_warning(hud: Hud, ci: CanvasItem, f: Font, w: float, h: float, tip: Vector3, dist: float, t: float) -> void:
	var red := Color(1.0, 0.18, 0.15)
	var q := hud._proj(tip)
	var pulse := 0.5 + 0.5 * sin(t * 8.0)
	if q.z > 0.0 and Rect2(20, 20, w - 40, h - 40).has_point(Vector2(q.x, q.y)):
		var s := Vector2(q.x, q.y)
		var r := clampf(4000.0 / maxf(dist, 1.0), 14.0, 40.0)
		var spin := t * 2.5
		for i in 4:  # four rotating corner brackets
			var a := spin + i * TAU / 4.0
			var c := s + Vector2(cos(a), sin(a)) * r
			var u := Vector2(cos(a + 2.4), sin(a + 2.4)) * r * 0.45
			var v := Vector2(cos(a - 2.4), sin(a - 2.4)) * r * 0.45
			ci.draw_polyline(PackedVector2Array([c + u, c, c + v]), red, 2.5)
		ci.draw_circle(s, 3.0, Color(red, pulse))
		ci.draw_string(f, s + Vector2(-60, r + 18), Lang.t("STINGER  %d m" % roundi(dist)), HORIZONTAL_ALIGNMENT_CENTER, 120, 14, red)
	else:
		var cc := Vector2(w * 0.5, h * 0.5)
		var d := (Vector2(q.x, q.y) - cc) if q.z > 0.0 else Vector2(q.x, q.y)
		d = d.normalized() if d.length() > 0.001 else Vector2.RIGHT
		var e := cc + d * minf(w * 0.5 - 50.0, (h * 0.5 - 50.0) / maxf(absf(d.y), 0.01)) if absf(d.y) > 0.01 else cc + d * (w * 0.5 - 50.0)
		e.x = clampf(e.x, 50.0, w - 50.0)
		e.y = clampf(e.y, 50.0, h - 50.0)
		var n := d.orthogonal()
		ci.draw_colored_polygon(PackedVector2Array([e + d * 16.0, e - d * 8.0 + n * 10.0, e - d * 8.0 - n * 10.0]), Color(red, 0.5 + 0.5 * pulse))
		ci.draw_string(f, e - d * 30.0 + Vector2(-50, 5), Lang.t("STINGER %d m" % roundi(dist)), HORIZONTAL_ALIGNMENT_CENTER, 100, 12, red)
	var fl := 0.55 + 0.45 * sin(t * 26.0)
	var msg := "STRIKE IMMINENT  打撃警報"
	var fs := 26
	var tw := f.get_string_size(Lang.t(msg), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	ci.draw_string(f, Vector2((w - tw) * 0.5, h * 0.24), Lang.t(msg), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(red, fl))


## STRIKE IMMINENT's tone: two sharp pulses (made here: no clip), on the HUD's bus.
var _tone_p: AudioStreamPlayer


func _warn_tone() -> void:
	if _tone_p == null:
		_tone_p = AudioStreamPlayer.new()
		_tone_p.bus = Game.alerts_bus()
		_tone_p.stream = warn_wav()
		_tone_p.volume_db = -6.0
		add_child(_tone_p)
	_tone_p.play()


## The tone itself, made once and shared (the HUD's DESTROYER CHARGE warning plays the same one, pitched down: Hud._d_warn_tick).
static var _warn_wav: AudioStreamWAV


static func warn_wav() -> AudioStreamWAV:
	if _warn_wav == null:
		var rate := 22050
		var n := int(rate * 0.3)
		var data := PackedByteArray()
		data.resize(n * 2)
		for i in n:
			var tt := float(i) / rate
			var on := 1.0 if (tt < 0.1 or (tt > 0.15 and tt < 0.25)) else 0.0
			var v := sin(TAU * 1400.0 * tt) * 0.55 * on
			data.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * 32767.0))
		_warn_wav = AudioStreamWAV.new()
		_warn_wav.format = AudioStreamWAV.FORMAT_16_BITS
		_warn_wav.mix_rate = rate
		_warn_wav.data = data
	return _warn_wav


## Its knees on the HUD (weak points): an amber diamond on each one still on in view inside KNEE_MARK_R, its
## health a bar under it; the nearest labelled KNEE.
func _draw_knees(ci: CanvasItem, f: Font, w: float, h: float) -> void:
	if dead or vat.is_empty() or not m.player.alive or pos.distance_to(m.player.pos) > KNEE_MARK_R:
		return
	var hud: Hud = m.hud
	var amber := Color(1.0, 0.68, 0.2)
	var xf := _xf()
	var near_s := Vector2.INF
	var near_d := INF
	for li in 8:
		if severed & (1 << li):
			continue
		var kn: Vector3 = xf * _posed(_knee_tr[li])
		var q := hud._proj(kn)
		if q.z <= 0.0 or not Rect2(10, 10, w - 20, h - 20).has_point(Vector2(q.x, q.y)):
			continue
		var s := Vector2(q.x, q.y)
		var dist := kn.distance_to(m.player.pos)
		var r := clampf(2600.0 / maxf(dist, 1.0), 6.0, 18.0)
		ci.draw_polyline(PackedVector2Array([s + Vector2(0, -r), s + Vector2(r, 0), s + Vector2(0, r), s + Vector2(-r, 0), s + Vector2(0, -r)]), amber, 1.8)
		var k := clampf(float(knee_hp[li]) / knee_max, 0.0, 1.0)
		ci.draw_rect(Rect2(s + Vector2(-r, r + 4.0), Vector2(r * 2.0, 3.0)), Color(amber, 0.3))
		ci.draw_rect(Rect2(s + Vector2(-r, r + 4.0), Vector2(r * 2.0 * k, 3.0)), amber)
		if dist < near_d:
			near_d = dist
			near_s = s
	if near_s.is_finite():
		ci.draw_string(f, near_s + Vector2(-40, -22), Lang.t("KNEE"), HORIZONTAL_ALIGNMENT_CENTER, 80, 12, amber)


# --- the leg stab ---

## Every low thing that can be stabbed: you and the wing on or near the ground, the army's ground units.
## near / r: only those within r m of near (flat) (INF: all): the stab's search round its feet, not the whole map.
const STAB_LOOK := 0.25  # s between looks for something under a foot
const STAB_NEAR_R := 140.0  # m round the body a foot's strike spot can reach (with STAB_REACH)
func _stabbable(near := Vector3.INF, r := INF) -> Array:
	var out: Array = []
	var r2 := r * r
	for who in _prey():
		if who is RemotePilot:
			continue  # (another human's machine: the stinger's theirs ("ftk"), the stab isn't)
		var at: Vector3 = (who as PilotMech).pos if who is PilotMech else (who as Wingman).pos
		if near != Vector3.INF and (at.x - near.x) * (at.x - near.x) + (at.z - near.z) * (at.z - near.z) > r2:
			continue
		if at.y - _gy(at.x, at.z) <= STAB_LOW:
			out.append(who)
	if Game.allies != null:
		for u in Game.allies.units:
			if u == null or not is_instance_valid(u):
				continue
			if near != Vector3.INF:
				var up = u.get("pos")
				if not (up is Vector3) or ((up as Vector3).x - near.x) * ((up as Vector3).x - near.x) + ((up as Vector3).z - near.z) * ((up as Vector3).z - near.z) > r2:
					continue
			if bool(u.get("alive")) and float(u.get("agl") if u.get("agl") != null else 0.0) <= STAB_LOW:
				out.append(u)
	return out


static func _ground_pos(who: Object) -> Vector3:
	if who is PilotMech:
		return (who as PilotMech).pos
	if who is Wingman:
		return (who as Wingman).pos
	return who.get("pos")


## A front foot's strike spot (world): where its stab cycle drives it down, at the blow.
func _stab_spot(li: int) -> Vector3:
	var cyc: int = _cyc["stab_l" if li == 0 else "stab_r"]
	return _xf() * _track_at(cyc, STAB_BLOW / float(_len.get("stab_l", 2.2)), _foot_tr[li])


func _stab_tick(dt: float) -> void:
	if down or dead:
		_stab_leg = -1
		return
	_stab_cd -= dt
	if _stab_leg < 0:
		if _stab_cd > 0.0:
			return
		_stab_cd = STAB_LOOK  # (perf 2026-11-05, THE SEAWALL's bug-sweep profile: looked every frame through every Allied unit, 7 ms hitches)
		var cands := _stabbable(pos, STAB_NEAR_R)
		for li in [0, 4]:
			if severed & (1 << li):
				continue
			var spot := _stab_spot(li)
			for who in cands:
				var gp := _ground_pos(who)
				if Vector2(gp.x - spot.x, gp.z - spot.z).length() < STAB_REACH:
					_stab_leg = li
					_stab_t = 0.0
					_stab_done = false
					_stab_pt = spot
					_snd("fort_groan", 8.0, 0.05, _dist())
					if _log:
						LogBatch.out("FORT leg stab (%s) at %s" % [LEG_NAMES[li], _name(who) if not (who is Wingman or who is PilotMech) else _name(who)])
					return
		return
	_stab_t += dt
	if not _stab_done and _stab_t >= STAB_BLOW:
		_stab_done = true
		_stab_blow()
	if _stab_t >= float(_len.get("stab_l", 2.2)):
		_stab_leg = -1
		_stab_cd = STAB_CD


## The leg comes down: run through, or knocked flat by the blow.
func _stab_blow() -> void:
	var d0 := _stab_pt.distance_to(m.player.pos)
	_snd("ground_hit", 12.0, 0.05, d0)
	_snd("fort_strike", -4.0, 0.05, d0)
	if Game.gore:
		Game.gore.dirt(_stab_pt, 6.0, 40)
	if d0 < 200.0:
		m.player.jolt.emit(1.2 * (1.0 - d0 / 200.0))
	for who in _stabbable():
		var gp := _ground_pos(who)
		var d := Vector2(gp.x - _stab_pt.x, gp.z - _stab_pt.z).length()
		if d > STAB_NEAR:
			continue
		var away := Vector3(gp.x - _stab_pt.x, 0, gp.z - _stab_pt.z).normalized() if d > 0.1 else Vector3.RIGHT
		var direct := d <= STAB_HIT
		if who is PilotMech:
			var p := who as PilotMech
			if direct:
				m.sfx.play("hull_tear", 10.0, 0.05)
				p._smash_seat("FORT-CLASS")  # (from the seat: the spike through the hull)
				p.kill("FORT-CLASS")
			else:
				p.knock_down("FORT-CLASS", "", away * 12.0)
				_pilot_hit(p, "legs", 25.0, "fort_stab")
		elif who is Wingman:
			var w := who as Wingman
			if direct and not w.undying:  # (a MERC ACE: never run through, the blow below)
				w._say("impaled_%s" % w.callsign if m.radio.line_length("impaled_%s" % w.callsign) > 0.0 else "lasered_%s" % w.callsign, 0.0)
				w._die("FORT-CLASS")
				if Game.gore:
					Game.gore.burst(w.pos + TORSO, 2.0, Color(0.3, 0.3, 0.32), 20, false)
			else:
				w.knock_down("FORT-CLASS", "", away * 12.0)
				w.take_damage("legs", 25.0, "fort_stab")
		elif who.has_method("ally_hit"):
			who.ally_hit("hull", 999.0 if direct else 30.0, "destroyer" if direct else "grappler")
		if _log:
			LogBatch.out("FORT stab %s %s (%.1f m)" % [("you" if who is PilotMech else (w_name(who))), "RUN THROUGH" if direct else "knocked flat", d])


static func w_name(who: Object) -> String:
	if who is Wingman:
		return (who as Wingman).callsign
	return str(who.get("kind")) if who.get("kind") != null else "unit"


# --- the knees, the legs, going down ---

## Tests: --fortcam (with the chase view): the chase camera side on to the Fort and what it's doing.
var _cam_on := "--fortcam" in OS.get_cmdline_user_args()
var _cam_d := _arg_f("--fortcam-d=", 190.0)  # (m to the side: tests)


static func _arg_f(key: String, def: float) -> float:
	for a in OS.get_cmdline_user_args():
		if a.begins_with(key):
			return float(a.substr(key.length()))
	return def


func _test_cam() -> void:
	if not _cam_on or not m.chase or (all.size() > 1 and all[0] != self):  # (the first one's: tests)
		return
	var fwd := Basis(Vector3.UP, yaw) * Vector3.FORWARD
	var focus := pos + fwd * 50.0 + Vector3(0, 30, 0)
	if state == "acid" or not _clouds.is_empty():
		focus = (pos + Vector3(0, 30, 0)).lerp(_acid_at, 0.5)
	elif state != "walk":
		focus = (pos + Vector3(0, 30, 0)).lerp(tip, 0.55)
	var side := fwd.cross(Vector3.UP)
	var eye := focus + side * _cam_d - fwd * 20.0
	eye.y = maxf(_gy(eye.x, eye.z) + 25.0, focus.y + 8.0)
	if _mark_on:
		_test_marks()
		focus = root() if "--fortcam-tail" in OS.get_cmdline_user_args() else mouth()  # (close on the one being checked)
		var leg_i := int(_arg_f("--fortcam-leg=", -1.0))
		if leg_i >= 0:
			focus = _xf() * _posed(_knee_tr[leg_i]).lerp(_posed(_foot_tr[leg_i]), _arg_f("--fortcam-legk=", 0.0))  # (a leg: its knee, or k of the way to its foot)
		eye = focus + (side.rotated(Vector3.UP, deg_to_rad(_arg_f("--fortcam-yaw=", 0.0)))) * _cam_d
	m.chase_cam.global_position = Game.to_render(eye)
	m.chase_cam.look_at(Game.to_render(focus))
	m.chase_cam.fov = 55.0


## Tests: --fortmark (--fortnoball: just its close camera): bright balls drawn through the body on where the cord comes out (red) and where the acid comes from (green).
var _mark_on := "--fortmark" in OS.get_cmdline_user_args()
var _marks: Array = []


func _test_marks() -> void:
	if _marks.is_empty():
		for col in [Color(1, 0.1, 0.1), Color(0.2, 1, 0.2)]:
			var ball := MeshInstance3D.new()
			var sm := SphereMesh.new()
			sm.radius = 1.6
			sm.height = 3.2
			ball.mesh = sm
			var bm := StandardMaterial3D.new()
			bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			bm.no_depth_test = true
			bm.albedo_color = col
			ball.material_override = bm
			get_parent().add_child(ball)
			_marks.append(ball)
	if "--fortnoball" in OS.get_cmdline_user_args():
		_marks[0].visible = false
		_marks[1].visible = false
	_marks[0].position = cord_root()
	_marks[1].position = mouth()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--fortat="):  # (a marker on a point of its body, its frame: x,y,z)
			var at_xyz := a.substr(9).split_floats(",")
			_marks[1].position = _xf() * Vector3(at_xyz[0], at_xyz[1], at_xyz[2])
	if "--fortbase" in OS.get_cmdline_user_args():
		_marks[1].position = root()  # (where the hidden barb is shrunk to: fort.gdshader spike_base)
	if "--fortcol" in OS.get_cmdline_user_args():
		_test_col()
	if "--fortknees" in OS.get_cmdline_user_args():
		_test_knees()
	if "--fortbones" in OS.get_cmdline_user_args():
		_test_bones()


## Tests: --fortbones (with --fortmark): the legs' skeleton, as fort_v1.py rigs it: each leg's hip (where the thigh bone starts,
## HIP_Y up the leg's line), knee (KNEE_Y) and foot as big balls, the bones between as a row of small ones.
var _bone_mm: MultiMeshInstance3D


func _test_bones() -> void:
	_tr_prep_xf()
	_tr_prep_pose()
	var pts: Array = []  # [local, radius, joint?]
	for li in 8:
		var kn := _tr_kf[li * 2]
		var ft := _tr_kf[li * 2 + 1]
		var hip := _posed(_hip_tr[li])
		for j in [hip, kn, ft]:
			pts.append([j, 1.6, true])
		for k in range(1, 12):
			pts.append([hip.lerp(kn, k / 12.0), 0.5, false])
			pts.append([kn.lerp(ft, k / 12.0), 0.5, false])
	if _bone_mm == null:
		_bone_mm = MultiMeshInstance3D.new()
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		var sm := SphereMesh.new()
		sm.radius = 1.0
		sm.height = 2.0
		mm.mesh = sm
		mm.instance_count = 512
		_bone_mm.multimesh = mm
		var bm := StandardMaterial3D.new()
		bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		bm.vertex_color_use_as_albedo = true
		bm.no_depth_test = true
		_bone_mm.material_override = bm
		_bone_mm.extra_cull_margin = 16384.0
		get_parent().add_child(_bone_mm)
	var mm2 := _bone_mm.multimesh
	mm2.visible_instance_count = mini(pts.size(), 512)
	for i in mm2.visible_instance_count:
		mm2.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ONE * float(pts[i][1])), _tr_xf * (pts[i][0] as Vector3)))
		mm2.set_instance_color(i, Color(0.2, 1.0, 0.3) if pts[i][2] else Color(1, 1, 1))


## Tests: --fortknees (with --fortmark): the knees' hitboxes: red, a round's (KNEE_R round the ring and the thigh's tube
## up to the body, _knee_tube); yellow, the Type-79's (SWORD_KNEE_R). A severed knee isn't drawn.
var _knee_mm: Array = []


func _test_knees() -> void:
	_tr_prep_xf()
	_tr_prep_pose()
	if _knee_mm.is_empty():
		for col in [Color(1, 0.15, 0.1, 0.45), Color(1, 0.9, 0.2, 0.16)]:
			var mi := MultiMeshInstance3D.new()
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			var sm := SphereMesh.new()
			sm.radius = 1.0
			sm.height = 2.0
			mm.mesh = sm
			mm.instance_count = 8 * 12
			mi.multimesh = mm
			var bm := StandardMaterial3D.new()
			bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			bm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			bm.albedo_color = col
			bm.no_depth_test = true
			mi.material_override = bm
			mi.extra_cull_margin = 16384.0
			get_parent().add_child(mi)
			_knee_mm.append(mi)
	for k in 2:
		var mm: MultiMesh = (_knee_mm[k] as MultiMeshInstance3D).multimesh
		if k == 1 and "--fortknees-guns" in OS.get_cmdline_user_args():
			mm.visible_instance_count = 0
			continue
		var n := 0
		for li in 8:
			if severed & (1 << li):
				continue
			var kn := _tr_kf[li * 2]
			mm.set_instance_transform(n, Transform3D(_tr_xf.basis.scaled_local(Vector3.ONE * (KNEE_R if k == 0 else SWORD_KNEE_R)), _tr_xf * kn))
			n += 1
			if k == 0:
				# (the thigh's tube: as trace() has it, 13 m up the leg's line at LEG_HIT_R[1])
				var hip := kn + (kn - _tr_kf[li * 2 + 1]).normalized() * 13.0
				for j in range(1, 12):
					mm.set_instance_transform(n, Transform3D(_tr_xf.basis.scaled_local(Vector3.ONE * float(LEG_HIT_R[1])), _tr_xf * kn.lerp(hip, j / 11.0)))
					n += 1
		mm.visible_instance_count = n


## Tests: --fortcol (with --fortmark): COLLIDE's shapes drawn as see-through balls along them.
var _col_mm: MultiMeshInstance3D


func _test_col() -> void:
	var balls: Array = []  # [local centre, radius]
	_tr_prep_xf()
	_tr_prep_pose()
	for li in 8:
		var kn := _tr_kf[li * 2]
		var top := _leg_top(li, kn)
		for k in 9:
			balls.append([kn.lerp(top, k / 8.0), COL_LEG_R[1]])
			if not severed & (1 << li):
				balls.append([kn.lerp(_tr_kf[li * 2 + 1], k / 8.0), COL_LEG_R[0]])
	for k in _tr_hc.size():
		balls.append([_tr_hc[k], _tr_hr[k]])
	for cap in ([] if _low() else ABDO_CAPS):
		for k in 5:
			balls.append([(cap[0] as Vector3).lerp(cap[1], k / 4.0), cap[2]])
	if _col_mm == null:
		_col_mm = MultiMeshInstance3D.new()
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		var sm := SphereMesh.new()
		sm.radius = 1.0
		sm.height = 2.0
		mm.mesh = sm
		mm.instance_count = 512
		_col_mm.multimesh = mm
		var bm := StandardMaterial3D.new()
		bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		bm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		bm.albedo_color = Color(0.2, 0.8, 1.0, 0.28)
		bm.no_depth_test = true
		_col_mm.material_override = bm
		_col_mm.extra_cull_margin = 16384.0
		get_parent().add_child(_col_mm)
	var mm2 := _col_mm.multimesh
	mm2.visible_instance_count = mini(balls.size(), 512)
	for i in mm2.visible_instance_count:
		mm2.set_instance_transform(i, Transform3D(_tr_xf.basis.scaled_local(Vector3.ONE * float(balls[i][1])), _tr_xf * (balls[i][0] as Vector3)))


## Tests: --fort-sever=L0@3,L1@5 shoots those knees through at those seconds; --fort-kill=6 kills it at that one; --fort-stab=3 its right front leg stabs then.
var _cuts: Array = []
var _hurts: Array = []
var _cuts_read := false
var _kill_at := _arg_f("--fort-kill=", 0.0)
var _stab_at := _arg_f("--fort-stab=", 0.0)


func _test_cuts() -> void:
	if not _cuts_read:
		_cuts_read = true
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--fort-hurt="):  # (--fort-hurt=L0:60@3: that much into that knee then, once)
				for e in arg.substr(12).split(","):
					var hb := e.split("@")
					_hurts.append([LEG_NAMES.find(hb[0].get_slice(":", 0)), float(hb[0].get_slice(":", 1)), float(hb[1]) if hb.size() > 1 else 3.0])
			if arg.begins_with("--fort-sever="):
				for e in arg.substr(13).split(","):
					var bits := e.split("@")
					_cuts.append([LEG_NAMES.find(bits[0]), float(bits[1]) if bits.size() > 1 else 3.0])
	if _stab_at > 0.0 and t >= _stab_at and _stab_leg < 0 and not dead and not down:
		_stab_at = _stab_at + 5.0  # (--fort-stab=<s>: its right front leg's stab on cue, and every 5 s after)
		_stab_leg = 4
		_stab_t = 0.0
		_stab_done = false
		_stab_pt = _stab_spot(4)
	if _kill_at > 0.0 and t >= _kill_at and not dead:
		_die()  # (--fort-kill=<s>: its death, on cue)
	for hu in _hurts:
		if hu[0] >= 0 and t >= float(hu[2]) and authority():
			hit({"knee": int(hu[0])}, float(hu[1]), _xf() * _posed(_knee_tr[int(hu[0])]), Vector3.FORWARD, false)
			hu[0] = -1
	for c in _cuts:
		if c[0] >= 0 and t >= float(c[1]) and not (severed & (1 << int(c[0]))):
			hit({"knee": int(c[0])}, 9999.0, _xf() * _posed(_knee_tr[int(c[0])]), Vector3.FORWARD)


## THE LATCH (PilotMech.wall_latch; only asked by a machine in a hard dash): is a TSF with its feet at p, this tall, meeting
## the hide (never a leg: COLLIDE pushes it off those)? [the surface's point level with the feet, its flat normal, the part (latch_point), how far along it] or [].
const LATCH_R := 4.0  # m: the TSF's own reach
const LATCH_LEG_R := 3.0  # m round a leg's line
func latch_hit(p: Vector3, h: float) -> Array:
	if dead or submerged or _foot_tr.is_empty() or Vector2(p.x - pos.x, p.z - pos.z).length_squared() > 8100.0:
		return []
	var deep := 0.0
	var out := []
	for st in 3:
		var q := p + Vector3(0, h * (0.15 + 0.35 * st), 0)
		for seg in range(16, 16 + hide_s.size()):  # (the hide only: the legs are too thin to brace on, the Developer 2026-11-11)
			var a := latch_point(seg, 0.0)
			var b := latch_point(seg, 1.0) if seg < 16 else a
			var c := Geometry3D.get_closest_point_to_segment(q, a, b) if seg < 16 else a
			var r: float = LATCH_LEG_R if seg < 16 else float(hide_s[seg - 16][1])
			var off := Vector3(q.x - c.x, 0.0, q.z - c.z)
			var d := q.distance_to(c)
			if d >= r + LATCH_R or r + LATCH_R - d <= deep or off.length() < 0.5:
				continue
			deep = r + LATCH_R - d
			var n := off.normalized()
			var ab := b - a
			var s := 0.0 if seg >= 16 else clampf((c - a).dot(ab) / maxf(ab.length_squared(), 0.001), 0.0, 1.0)
			var at := c + n * sqrt(maxf(r * r - (q.y - c.y) * (q.y - c.y), 1.0)) if seg >= 16 else c + n * r
			out = [Vector3(at.x, p.y, at.z), n, seg, s]
	return out


## COLLISION (the Developer 2026-11-11: "fort class need collision for their legs and any other body part"): a TSF (feet at p,
## `radius` round, `h` tall) against its legs (foot to knee, knee to where it goes into the body: their posed tracks), its
## hide (HIDE's spheres) and its curled abdomen (ABDO_CAPS, at rest): the push out of the deepest one, as Props.collide
## gives (shared: Props.collide asks collide_all, so the player and the wing both bump off it). The legs push only
## sideways (nothing to stand on). Its frame's caches are trace()'s.
const COL_LEG_R := [1.3, 2.2]  # m: the shin, the thigh, as thick as the mesh (rounds' LEG_HIT_R is wider since 2026-11-21)
const ABDO_CAPS := [[Vector3(0, 30, 2), Vector3(0, 22, -4), 8.0], [Vector3(0, 22, -4), Vector3(-2, 20, -14), 8.0],
	[Vector3(-2, 20, -14), Vector3(-6, 27, -22), 7.0],
	[Vector3(-3, 50, -18), Vector3(-6, 49, -31), 10.0]]  # (the abdomen's sausage round TAIL's chain, which runs along its bottom; last, the head:
	# its mesh to z -39, 36-66 m up, past HIDE's head sphere)
static func collide_all(p: Vector3, radius: float, h: float) -> Vector3:
	for f in all:
		var v := f.collide(p, radius, h)
		if v != Vector3.ZERO:
			last_col = f
			last_col_leg = f._col_leg
			return v
	return Vector3.ZERO


var low_tick := -1  # (the physics tick its collision went from standing to fallen; -1 up: just_fell)
func just_fell(s: float) -> bool:
	return low_tick >= 0 and Engine.get_physics_frames() - low_tick < int(s * Engine.physics_ticks_per_second / Engine.time_scale)


var _col_leg := false  # (collide's deepest was a leg, standing)
func collide(p: Vector3, radius: float, h: float) -> Vector3:
	if submerged or vat.is_empty() or _foot_tr.is_empty() or Vector2(p.x - pos.x, p.z - pos.z).length_squared() > 8100.0:
		return Vector3.ZERO
	_tr_prep_xf()
	_tr_prep_pose()
	var lp := _tr_xi * p
	var lup := _tr_xi.basis * Vector3.UP
	var best := 0.0
	var out := Vector3.ZERO
	var low := _low()
	_col_leg = false
	if low != (low_tick >= 0):
		low_tick = Engine.get_physics_frames() if low else -1
	for st in 3:
		var q := lp + lup * (h * (0.12 + 0.38 * st))
		for li in 8:
			var kn := _tr_kf[li * 2]
			var ft := _tr_kf[li * 2 + 1]
			var top := _leg_top(li, kn)
			for part in (1 if severed & (1 << li) else 2):
				var a: Vector3 = top if part == 0 else ft
				var c := Geometry3D.get_closest_point_to_segment(q, kn, a)
				var d := q - c
				if not low:
					if (c == kn or c == a) and d.length() >= float(COL_LEG_R[1 - part]) + radius:
						continue  # (past the leg's end and out of its reach: a round end, not a column up into the sky (a player's report, NDIV-1G: "I flew more than 100m above a Fort class and somehow collided with it regardless", killed 146 m up over a leg's top))
					d.y = 0.0  # (sideways only; a fallen one's lie about: over one is over it)
				var pen: float = float(COL_LEG_R[1 - part]) + radius - d.length()
				if low and d.y < 0.0:
					continue  # (under a fallen leg: free)
				if pen > best and d.length() > 0.01:
					best = pen
					out = d.normalized() * pen
					_col_leg = not low
		for k in _tr_hc.size():
			var d := q - _tr_hc[k]
			var pen: float = _tr_hr[k] + radius - d.length()
			if low and pen > 0.0:
				if d.y < 0.0:  # (under its bulge: out sideways, never down into the ground)
					pen = sqrt(maxf((_tr_hr[k] + radius) ** 2 - d.y * d.y, 0.0))
					d.y = 0.0
					pen -= d.length()
				if pen > LOW_DEEP:
					continue
			if pen > best and d.length() > 0.01:
				best = pen
				out = d.normalized() * pen
				_col_leg = false
		if not low and not own_body:
			for cap in ABDO_CAPS:
				var c := Geometry3D.get_closest_point_to_segment(q, cap[0], cap[1])
				var d := q - c
				var pen: float = float(cap[2]) + radius - d.length()
				if pen > best and d.length() > 0.01:
					best = pen
					out = d.normalized() * pen
					_col_leg = false
	return _tr_xf.basis * out if best > 0.0 else Vector3.ZERO


## A part's point as it stands now (world): seg 0-7 a leg foot to knee, 8-15 knee to the body, 16+ a hide sphere's centre.
func latch_point(seg: int, s: float) -> Vector3:
	var xf := _xf()
	if seg >= 16:
		return xf * _hide_at(seg - 16)
	var li := seg % 8
	var kn := _posed(_knee_tr[li])
	if seg < 8:
		return xf * _posed(_foot_tr[li]).lerp(kn, s)
	return xf * kn.lerp(_leg_top(li, kn), s)


## Where leg li goes into the body (its frame), its knee at kn: standing, up the leg's line; down or dead, its hip as it lies.
func _leg_top(li: int, kn: Vector3) -> Vector3:
	return _posed(_hip_tr[li]) if _low() else Vector3(kn.x * 0.45, 46.0, kn.z * 0.7)


## (tests: debug_scenes.gd "fort_fire") a knee's ring / its body's middle, in the world.
func knee_at(li: int) -> Vector3:
	return _xf() * _posed(_knee_tr[li])


func body_at() -> Vector3:
	return _xf() * Vector3(0, 44, 0)


func _n_severed(side := 0) -> int:
	var n := 0
	for li in 8:
		if severed & (1 << li) and (side == 0 or (side < 0) == (li < 4)):
			n += 1
	return n


## Where a round's segment a..b first meets it: [what, point] ([] none). what: {"knee": leg} | {"hide": true}.
## (trace()'s caches, every round of every gun each tick: the inverse of its transform while that stands still, the
## legs' knees and feet while its pose (_ca, _ua, _cb, _ub, _kb) is the same: the same numbers as working them out again)
var _tr_xf := Transform3D()
var _tr_xi := Transform3D()
var _tr_xok := false
var _tr_pose := []
var _tr_kf := PackedVector3Array()
var _tr_lr := PackedFloat32Array()
var _tr_hc := PackedVector3Array()  # its hide's spheres in that pose: centres
var _tr_hr := PackedFloat32Array()  # ... and radii (HIDE's, or LOW_HIDE's down or dead)


## (trace()'s caches, both paths: the inverse of its transform)
func _tr_prep_xf() -> void:
	var xf := _xf()
	if not _tr_xok or xf != _tr_xf:
		_tr_xok = true
		_tr_xf = xf
		_tr_xi = xf.affine_inverse()


## (trace()'s caches, both paths: the posed knees and feet, each leg's reach)
func _tr_prep_pose() -> void:
	var pose := [_ca, _ua, _cb, _ub, _kb, _low()]
	if pose != _tr_pose:
		_tr_pose = pose
		var lows: Array = hide_s if own_body else (LOW_HIDE if _low() else HIDE)
		_tr_hc.resize(lows.size())
		_tr_hr.resize(lows.size())
		for i in lows.size():
			_tr_hc[i] = _posed(_low_tr[i]) if own_body or _low() else (lows[i][0] as Vector3)
			_tr_hr[i] = lows[i][1]
		_tr_kf.resize(16)
		_tr_lr.resize(8)
		for li in 8:
			_tr_kf[li * 2] = _posed(_knee_tr[li])
			_tr_kf[li * 2 + 1] = _posed(_foot_tr[li])
			# (everything of this leg trace() tests lies within this of its knee: the thigh 13 m up, the shin to the
			# foot, the widest of their radii; a hair over, so a round further off can't have hit any of it)
			_tr_lr[li] = maxf(13.0, _tr_kf[li * 2].distance_to(_tr_kf[li * 2 + 1])) + maxf(KNEE_R, LEG_HIT_R[1]) + 0.1


## trace() in C++ (FortTrace.trace, native/swarm/src/fort_trace.cpp: the same tests, order and float types on the same
## caches): the same [what, point] or [].
func _trace_nx(a: Vector3, b: Vector3) -> Array:
	if vat.is_empty():
		return []
	_tr_prep_xf()
	_tr_prep_pose()  # (before the quick reject here: only a cache, the same numbers either way)
	var low := own_body or _low()
	if low:
		_ft.bind(_tr_hc, _tr_hr, KNEE_R)  # (its own hide for this one, the standing one's back after)
	var r: Vector3 = _ft.trace(a, b, _tr_xi, _tr_kf, _tr_lr, severed)
	if low:
		_ft.bind(_ft_hc, _ft_hr, KNEE_R)
	if r.y < 0.0:
		return []
	var code := int(r.y)
	var what := {"knee": code} if code < 8 else ({"leg": code - 8} if code < 16 else {"hide": true})
	var best: float = r.x
	var seg: float = r.z
	var at := a.lerp(b, best / maxf(seg, 1e-5))
	return [_knee_tube(what, _tr_xi * at), at]


## THE KNEE TUBE (the Developer 2026-11-21: "make the hitbox a tube as per fort leg hitbox, so it covers the upper
## parts"): a round into a leg's thigh (above its knee, up the leg's line: the thigh's LEG_HIT_R tube to the body) counts
## as the knee, so one 120 mm slug (SLUG_FORT_DMG 300 > KNEE_HP) takes the leg off there; the shin stays the leg (LEG_K).
## Both traces' results go through it (the native one unchanged: the same test on its point).
func _knee_tube(what: Dictionary, lp: Vector3) -> Dictionary:
	if not what.has("leg"):
		return what
	var li := int(what["leg"])
	var kn := _tr_kf[li * 2]
	if (lp - kn).dot(kn - _tr_kf[li * 2 + 1]) >= 0.0:
		return {"knee": li}
	return what


## The GDScript trace (the fallback: --swarm=gd / --fort-trace=gd / no dll; the native one: _trace_nx).
func trace(a: Vector3, b: Vector3) -> Array:
	if vat.is_empty():
		return []
	_tr_prep_xf()
	var xi := _tr_xi
	var la := xi * a
	var lb := xi * b
	# (quick reject: nowhere near it)
	var mid := Vector3(0, 32, 0)
	if Geometry3D.get_closest_point_to_segment(mid, la, lb).distance_to(mid) > 75.0:
		return []
	_tr_prep_pose()
	var best := INF
	var what := {}
	var seg := la.distance_to(lb)
	for li in 8:
		var kn := _tr_kf[li * 2]
		if Geometry3D.get_closest_point_to_segment(kn, la, lb).distance_to(kn) > _tr_lr[li]:
			continue  # (the round passes clear of this whole leg)
		var cut := severed & (1 << li) != 0
		if not cut:
			var hk := Geometry3D.segment_intersects_sphere(la, lb, kn, KNEE_R)
			if not hk.is_empty() and la.distance_to(hk[0]) < best:
				best = la.distance_to(hk[0])
				what = {"knee": li}
		# the leg itself: the thigh up to the body, the shin down to the foot (gone with it)
		var ft := _tr_kf[li * 2 + 1]
		var hip := kn + (kn - ft).normalized() * 13.0
		var parts := [[kn, hip, LEG_HIT_R[1]]] if cut else [[kn, hip, LEG_HIT_R[1]], [kn, ft, LEG_HIT_R[0]]]
		for pr in parts:
			var cp := Geometry3D.get_closest_points_between_segments(la, lb, pr[0], pr[1])
			if cp[0].distance_to(cp[1]) < float(pr[2]) and la.distance_to(cp[0]) < best:
				best = la.distance_to(cp[0])
				what = {"hide": true} if cut else {"leg": li}
	for k in _tr_hc.size():
		var hs := Geometry3D.segment_intersects_sphere(la, lb, _tr_hc[k], _tr_hr[k])
		if not hs.is_empty() and la.distance_to(hs[0]) < best:
			best = la.distance_to(hs[0])
			what = {"hide": true}
	if what.is_empty() or best > seg:
		return []
	var at := a.lerp(b, best / maxf(seg, 1e-5))
	return [_knee_tube(what, xi * at), at]


## The nearest round's hit of all of them: [what, where, the FortClass], or [].
static func trace_all(a: Vector3, b: Vector3) -> Array:
	sk_refresh()
	if not _ft_tried:
		_ft_start()
	if _ft != null:
		if _ft_par:
			return _ft_check(a, b)
		return _trace_all_nx(a, b)
	return _trace_all_gd(a, b)


## THE WORLD-SPACE SKIP (perf 2026-11-04 with 23 on BEACHHEAD): each one's quick-reject sphere in world space, built
## once a physics tick, so a round nowhere near one never pays its transform and local-space test; the sphere is
## trace()'s own quick reject (75 m round local (0, 32, 0), scaled) plus a metre, so no hit it'd find is skipped.
## trace_all builds it on its first call a tick; Weapons' native tracer pass before its rounds fly (its own skip).
static func sk_refresh() -> void:
	var pf := Engine.get_physics_frames()
	if pf != _sk_frame or _sk_c.size() != all.size():
		_sk_frame = pf
		_sk_c.resize(all.size())
		_sk_r.resize(all.size())
		for i in all.size():
			var g = all[i]
			if not is_instance_valid(g) or g.submerged:
				_sk_r[i] = -1.0
				continue
			var xf: Transform3D = g._xf()
			var sc := xf.basis.get_scale()
			_sk_c[i] = xf * Vector3(0, 32, 0)
			_sk_r[i] = 75.0 * maxf(sc.x, maxf(sc.y, sc.z)) + 1.0


## trace_all's loop, GDScript (the fallback).
static func _trace_all_gd(a: Vector3, b: Vector3) -> Array:
	var best: Array = []
	var bd := INF
	for i in all.size():
		var f = all[i]
		if not is_instance_valid(f) or _sk_r[i] < 0.0:
			continue
		var c: Vector3 = _sk_c[i]
		if Geometry3D.get_closest_point_to_segment(c, a, b).distance_to(c) > _sk_r[i]:
			continue
		var r: Array = f.trace(a, b)
		if not r.is_empty() and a.distance_to(r[1]) < bd:
			bd = a.distance_to(r[1])
			best = [r[0], r[1], f]
	return best


## trace_all's loop with the skip and each one's tests in C++ (FortTrace): the same picks in the same order.
static func _trace_all_nx(a: Vector3, b: Vector3) -> Array:
	var best: Array = []
	var bd := INF
	for i in _ft.skip(a, b, _sk_c, _sk_r):
		var f = all[i]
		if not is_instance_valid(f):
			continue
		var r: Array = f._trace_nx(a, b)
		if not r.is_empty() and a.distance_to(r[1]) < bd:
			bd = a.distance_to(r[1])
			best = [r[0], r[1], f]
	return best


## THE NATIVE TRACE (perf 2026-11-05, docs/perf_audit.md): trace_all's skip and trace()'s leg / knee / hide tests in C++
## (native/swarm/src/fort_trace.cpp, the swarm's GDExtension; tools/build_native.sh). The caches stay here. On with the
## native swarm (Swarm.swarm_mode() "cpp", the default) and the dll loaded; --swarm=gd or --fort-trace=gd: the
## GDScript's. --fort-trace-parity: every call runs both and compares the answers exactly (FORT TRACE PARITY lines);
## --fort-trace-fuzz=N with it: N random segments a frame through and round the Fort-class (the parity test).
static var _ft = null
static var _ft_tried := false
static var _ft_hc := PackedVector3Array()  # (HIDE as it's bound)
static var _ft_hr := PackedFloat32Array()
static var _ft_par := false
static var _ft_pn := [0, 0, 0]  # calls compared, hits, different
static var _ft_pfirst := ""
static var _ft_kinds := {}  # (the hits compared by kind: knee / leg / hide)


static func _ft_start() -> void:
	_ft_tried = true
	var args := OS.get_cmdline_user_args()
	_ft_par = "--fort-trace-parity" in args
	if Swarm.swarm_mode() != "cpp" or "--fort-trace=gd" in args:
		LogBatch.out("FORT TRACE: GDScript (--swarm=gd / --fort-trace=gd)")
		return
	if not ClassDB.class_exists("FortTrace"):
		LogBatch.out("FORT TRACE: GDScript (the native swarm dll has no FortTrace: tools/build_native.sh)")
		return
	var core = ClassDB.instantiate("FortTrace")
	var hc := PackedVector3Array()
	var hr := PackedFloat32Array()
	for h in HIDE:
		hc.append(h[0])
		hr.append(h[1])
	if not core.bind(hc, hr, KNEE_R):
		return
	_ft_hc = hc
	_ft_hr = hr
	_ft = core
	LogBatch.out("FORT TRACE: native%s" % (" (the parity test: both run, compared)" if _ft_par else ""))


## --fort-trace-parity: both loops on the same state (the GDScript's first), the answers compared exactly: what, the
## point (bit for bit) and which Fort-class.
static func _ft_check(a: Vector3, b: Vector3) -> Array:
	var want := _trace_all_gd(a, b)
	var got := _trace_all_nx(a, b)
	_ft_pn[0] += 1
	if not want.is_empty():
		_ft_pn[1] += 1
		var k: String = (want[0] as Dictionary).keys()[0]
		_ft_kinds[k] = int(_ft_kinds.get(k, 0)) + 1
	var same: bool = want.size() == got.size() and (want.is_empty() or (want[0] == got[0] and want[1] == got[1] and want[2] == got[2]))
	if not same:
		_ft_pn[2] += 1
		if _ft_pfirst == "":
			_ft_pfirst = "%s -> %s: GDScript %s, native %s" % [a, b, _ft_str(want), _ft_str(got)]
	return got


static func _ft_str(r: Array) -> String:
	return "nothing" if r.is_empty() else "%s at %s (#%d)" % [r[0], var_to_str(r[1]), (r[2] as FortClass).net_id]


static func _ft_report() -> void:
	LogBatch.out("FORT TRACE PARITY %s: %d traces compared (%d hits %s), %d different%s" % [
		"PASS" if _ft_pn[2] == 0 and _ft_pn[0] > 0 else "FAIL", _ft_pn[0], _ft_pn[1], _ft_kinds, _ft_pn[2],
		("; first: " + _ft_pfirst) if _ft_pfirst != "" else ""])


## --fort-trace-fuzz=1 --fort-trace-micro: at 8 s, the cost of a trace_all call, GDScript against native in the same
## frame (no other run's noise): 2000 short segments well clear of them all ("far": the skip only) and 2000 through
## and round them ("near": their tests too), three times each (FORT TRACE MICRO lines).
func _ft_micro() -> void:
	if not _ft_tried:
		_ft_start()
	var sets := {"far": [], "near": []}
	var fr := _xf() * Vector3(0, 30, 600)
	for k in 2000:
		var p0 := fr + Vector3(_fz_rng.randf_range(-400, 400), _fz_rng.randf_range(0, 60), _fz_rng.randf_range(-400, 400))
		sets["far"].append([p0, p0 + Vector3(_fz_rng.randf_range(-20, 20), 0, _fz_rng.randf_range(-20, 20))])
		var f: FortClass = all[_fz_rng.randi() % all.size()]
		var p1 := f._xf() * Vector3(_fz_rng.randf_range(-70, 70), _fz_rng.randf_range(0, 70), _fz_rng.randf_range(-70, 70))
		var d := Vector3(_fz_rng.randf_range(-1, 1), _fz_rng.randf_range(-0.5, 0.5), _fz_rng.randf_range(-1, 1)).normalized()
		sets["near"].append([p1, p1 + d * 25.0])
	var keep = _ft
	for rep in 3:
		for sn in sets:
			for mode in 2:
				_ft = keep if mode == 1 else null
				var hits := 0
				var q0 := Time.get_ticks_usec()
				for sg in sets[sn]:
					if not trace_all(sg[0], sg[1]).is_empty():
						hits += 1
				LogBatch.out("FORT TRACE MICRO %s %s: %.2f us a call (%d hits of %d)" % [sn, "native" if mode == 1 else "gd",
					float(Time.get_ticks_usec() - q0) / sets[sn].size(), hits, sets[sn].size()])
	_ft = keep


## --fort-trace-fuzz=N (the parity test, with --fort-trace-parity): N random segments a frame, each round a random
## Fort-class: from a random spot near it at a knee, along a leg, at the hide or anywhere in its space (hits, grazes,
## misses, the quick rejects, a few a hair long); FORT TRACE PARITY every 2 s. Run by the first one's frame.
var _fz_n := -1
var _fz_rng := RandomNumberGenerator.new()
var _fz_t := 0.0


func _fuzz_tick(dt: float) -> void:
	if _fz_n < 0:
		_fz_n = 0
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--fort-trace-fuzz="):
				_fz_n = int(arg.substr(18))
		_fz_rng.seed = 7
	if _fz_n == 0 or all.is_empty() or all[0] != self:
		return
	if "--fort-trace-micro" in OS.get_cmdline_user_args():
		if t > 8.0 and t < 8.0 + dt * 1.5:
			_ft_micro()
		return
	for k in _fz_n:
		var f: FortClass = all[_fz_rng.randi() % all.size()]
		if not is_instance_valid(f) or f.vat.is_empty():
			continue
		var xf := f._xf()
		var from := xf * Vector3(_fz_rng.randf_range(-120, 120), _fz_rng.randf_range(-10, 120), _fz_rng.randf_range(-120, 120))
		var to: Vector3
		var pick := _fz_rng.randi() % 4
		if pick == 0:
			to = f.knee_at(_fz_rng.randi() % 8)
		elif pick == 1:
			var li := _fz_rng.randi() % 8
			to = xf * f._posed(f._foot_tr[li]).lerp(f._posed(f._knee_tr[li]), _fz_rng.randf_range(-0.6, 1.0))
		elif pick == 2:
			var h: Array = HIDE[_fz_rng.randi() % HIDE.size()]
			to = xf * (h[0] as Vector3)
		else:
			to = xf * Vector3(_fz_rng.randf_range(-80, 80), _fz_rng.randf_range(-10, 90), _fz_rng.randf_range(-80, 80))
		to += Vector3(_fz_rng.randf_range(-6, 6), _fz_rng.randf_range(-6, 6), _fz_rng.randf_range(-6, 6))
		var d := (to - from).normalized()
		if d.is_zero_approx():
			continue
		var along := (to - from).length() * _fz_rng.randf_range(0.3, 1.6)
		var a := from + d * _fz_rng.randf_range(0.0, maxf(along - 2.0, 0.0)) if _fz_rng.randf() < 0.5 else from
		var b := from + d * maxf(along, 2.0)
		if _fz_rng.randf() < 0.1:
			b = a + d * _fz_rng.randf_range(0.0, 0.002)  # (degenerate: a hair long)
		trace_all(a, b)
	_fz_t += dt
	if _fz_t >= 2.0:
		_fz_t = 0.0
		_ft_report()


## A spot for a TSF standing at `at` (its feet) out of every awake Fort-class's stinger by `pad` m (the AI's way off
## a station, slot or post in its reach: Wingman._fort_think, OtherWing's station): `at` itself when none covers it,
## else the nearer of out past its reach (straight away from it) and round out of its front arc (on the side `at` is
## already on, as far out as it stands; it turns slowly, TURN_V).
static func safe_spot(at: Vector3, pad := 30.0) -> Vector3:
	var out := at
	for f in all:
		if not is_instance_valid(f) or f.dead or not f.awake or not f.covers(out + TORSO, pad):
			continue
		var r := f.root()
		var away := Vector3(out.x - r.x, 0, out.z - r.z)
		away = away.normalized() if away.length() > 0.5 else Basis(Vector3.UP, f.yaw) * Vector3.FORWARD
		var far := Vector3(r.x, 0, r.z) + away * (R_MAX + pad + 10.0)
		var flat := Vector3(out.x - f.pos.x, 0, out.z - f.pos.z)
		var fwd := Basis(Vector3.UP, f.yaw) * Vector3.FORWARD
		var sgn := signf(fwd.signed_angle_to(flat, Vector3.UP) + 1e-4)
		var side := f.pos + Basis(Vector3.UP, f.yaw + sgn * (ARC + 0.012 * pad + 0.25)) * Vector3.FORWARD * maxf(flat.length(), R_MIN + pad + 20.0)
		side.y = 0.0
		var o2 := Vector3(out.x, 0, out.z)
		out = far if o2.distance_to(far) < o2.distance_to(side) else side
		out.y = Terrain.height(out.x, out.z) if Terrain.interior == null else Terrain.interior.floor_at(Vector3(out.x, at.y + 12.0, out.z))
	return out


static func by_id(id: int) -> FortClass:
	for f in all:
		if is_instance_valid(f) and f.net_id == id:
			return f
	return null


## The nearest one to `at` (flat), alive only unless `any`; null when none.
static func nearest(at: Vector3, any := false) -> FortClass:
	var best: FortClass = null
	var bd := INF
	for f in all:
		if not is_instance_valid(f) or (f.dead and not any) or f.submerged:
			continue
		var d := Vector2(f.pos.x - at.x, f.pos.z - at.z).length_squared()
		if d < bd:
			bd = d
			best = f
	return best


## PILOTS' BLASTS AND ITS LEGS (the players' Discord 2026-12-30: "Heavy Rocket just disintegrate both because AOE kill theirs legs,
## not body"; the Developer: "missiles AOE damages them too much", "enough missiles to body kills them"): a missile's, rocket's or
## shell's blast reaches all eight knees at once, and one heavy rocket took every leg off. From a pilot's blast a knee (and a
## Fort-Laser's eye) further than BLAST_ON from the burst takes BLAST_LEG_K of it; one the burst is on takes all of it, so a hit on a
## knee still takes that leg. The body takes what it did. Ship guns, bombs and the army's guns are as they were.
const BLAST_LEG_K := 0.08
const BLAST_ON := 4.0  # m from the knee's (the eye's) surface


static func splash_all(at: Vector3, radius: float, dmg: float, leg_k := 1.0) -> void:
	for f in all:
		if is_instance_valid(f) and not f.submerged and Vector2(f.pos.x - at.x, f.pos.z - at.z).length() < radius + 80.0:  # (its legs' reach)
			f.splash(at, radius, dmg, leg_k)


## THE PLUNGE's kill zone (SwordCqb.PLUNGE_KILL_R, the Developer 2026-11-19: "an insta kill on anything, maybe including fort class"):
## any of a leg (foot to knee) or its hide inside the upright cylinder r round `at`, `top` m up from it: shredded, dead. True if one was.
static func plunge_kill_all(at: Vector3, r: float, top: float, say_miss := false) -> bool:
	var met := false
	for f in all:
		if is_instance_valid(f) and not f.submerged and not f.dead and Vector2(f.pos.x - at.x, f.pos.z - at.z).length() < r + 120.0:
			met = f._plunge_kill(at, r, top, say_miss) or met
	return met


## THE SELF-DESTRUCT (list item 55, a player 2026-12: armed it beside one, bailed out, "the Fort walked on"; the Developer
## 2026-12-21: "kill it outright"): a TSF's self-destruct (LastResort.blast, the big one) kills every one whose body is in its
## reach: within radius + BLAST_SIZE of its middle across, and no more than radius over its back. Every machine runs it on the
## blast: mine (this machine's pilot set it off) marks it theirs for the AWARDS (_die's AWARD_WIN); the host kills it (its
## death to the rest as ever, "ft"). Returns how many it reached.
const BLAST_SIZE := 36.0  # m: its feet's spread round its middle (LEGS)
const BLAST_TOP := 61.0  # m: its back over its feet


static func blast_kill_all(at: Vector3, radius: float, mine: bool) -> int:
	var n := 0
	for f in all:
		if not is_instance_valid(f) or f.dead or f.submerged:
			continue
		var d := Vector2(f.pos.x - at.x, f.pos.z - at.z).length()
		if d > radius + BLAST_SIZE or at.y - f.pos.y > radius + BLAST_TOP:
			continue
		n += 1
		if mine:
			f._my_hit_t = f.t
		if authority():
			f._hurt = 1.0
			f.body_hp = 0.0
			LogBatch.out("FORT %d caught in a self-destruct %.0f m from its middle: dead%s" % [f.net_id, d, " (this pilot's: the AWARDS' credit)" if mine else ""])
			f._die()
	return n


func _plunge_kill(at: Vector3, r: float, top: float, say_miss := false) -> bool:
	if vat.is_empty() or _foot_tr.is_empty():
		return false
	var xf := _xf()
	var hit_at := Vector3.INF
	for li in 8:
		if severed & (1 << li) or li >= _foot_tr.size():
			continue
		var ft: Vector3 = xf * _posed(_foot_tr[li])
		var kn: Vector3 = xf * _posed(_knee_tr[li])
		for k in 9:
			var p := ft.lerp(kn, float(k) / 8.0)
			if p.y >= at.y - 3.0 and p.y <= at.y + top and Vector2(p.x - at.x, p.z - at.z).length() < r + KNEE_R:
				hit_at = p
				break
		if hit_at != Vector3.INF:
			break
	if hit_at == Vector3.INF:
		for hi in hide_s.size():
			var hz: Array = hide_s[hi]
			var c: Vector3 = xf * _hide_at(hi)
			if c.y - float(hz[1]) <= at.y + top and c.y + float(hz[1]) >= at.y - 3.0 and Vector2(c.x - at.x, c.z - at.z).length() < r + float(hz[1]):
				hit_at = c
				break
	if hit_at == Vector3.INF:
		if SwordCqb.LOG and say_miss:
			var near := INF
			for li in mini(8, _foot_tr.size()):
				var ft: Vector3 = xf * _posed(_foot_tr[li])
				near = minf(near, Vector2(ft.x - at.x, ft.z - at.z).length())
			LogBatch.out("FORT: the plunge missed it (its nearest foot %.0f m off, its middle %.0f m)" % [near, Vector2(pos.x - at.x, pos.z - at.z).length()])
		return false
	LogBatch.out("FORT: the plunge's stab kills it (at %s)" % hit_at.round())
	if not authority():
		Net.send_fx("fthit", Vector3(SHRED_CODE, 0, 3 + 4 * net_id), hit_at)  # (the host kills it and tells everyone)
		_shred_fx(hit_at)
		return true
	_shred(hit_at, true)
	return true


## mine: the player's own blade; an AI TSF's (MeleeAI._sweep) is heard from where it is and its Fort-class isn't the player's
## (NDIV-71, 2026-12-26: "something slashing playing when I am nowhere near anything doing any slashing").
static func sword_cut_all(h0: Vector3, t0: Vector3, h1: Vector3, t1: Vector3, shred := false, mine := true) -> bool:
	last_shred = false
	for f in all:
		if is_instance_valid(f) and not f.submerged and Vector2(f.pos.x - h0.x, f.pos.z - h0.z).length() < 120.0 and f.sword_cut(h0, t0, h1, t1, shred, mine):
			return true
	return false


## Each one's knees (within KNEE_MARK_R) and its stinger's brackets when it's after you (Hud).
static func draw_all(ci: CanvasItem, f: Font, w: float, h: float) -> void:
	for fc in all:
		if is_instance_valid(fc) and not fc.submerged:
			fc.draw_hud(ci, f, w, h)
	if HiveDefences.live != null:
		HiveDefences.live.draw_hud(ci, f, w, h)


## A round into it (weapons.gd). The knees bleed and give; the hide shrugs it off (down: it's hurt).
func hit(what: Dictionary, dmg: float, at: Vector3, dir: Vector3, mine := true) -> void:
	if dead or dmg <= 0.0:
		return
	if mine:
		_my_hit_t = t
	if not authority():
		# (a client's round: the host's to count; the flash and the sound here)
		if mine:
			var li0 := int(what.get("knee", what.get("leg", -1)))
			Net.send_fx("fthit", Vector3(li0, dmg, (1 if what.has("knee") else (2 if what.has("leg") else 0)) + 4 * net_id), at)
			if what.has("knee") and Game.gore and _gore_t <= 0.0:
				_gore_t = 0.08
				Game.gore.burst(at - dir * 1.5, 0.7, Color(0.85, 0.32, 0.42), 5, false)
		return
	if what.has("knee") or what.has("leg"):
		var li := int(what.get("knee", what.get("leg", 0)))
		if severed & (1 << li):
			return
		var on_knee := what.has("knee")
		knee_hp[li] = float(knee_hp[li]) - (dmg if on_knee else dmg * LEG_K)
		if not on_knee:
			_hurt = maxf(_hurt, 0.2)
			if float(knee_hp[li]) <= 0.0:
				_sever(li, mine)
			return
		_hurt = maxf(_hurt, 0.5)
		if Game.gore and _gore_t <= 0.0:
			_gore_t = 0.08
			Game.gore.burst(at - dir * 1.5, 0.7, Color(0.85, 0.32, 0.42), 5, false)  # (the pink joint's flesh)
		if mine and _gore_t > 0.07:
			_snd("hit_flesh", 0.0, 0.1, at.distance_to(m.player.pos))
		if float(knee_hp[li]) <= 0.0:
			_sever(li, mine)
		return
	var neck := dmg >= NECK_DMG and (_xf().affine_inverse() * at).distance_to(neck_at) < NECK_R
	if neck:
		# (THE THROAT: a 120 mm round up into the soft underside where the head meets the body, NECK_KILLS of them its
		# death standing or down; the Developer 2026-11-05: "like 4 rounds there kills it but its hella dangerous being that close")
		body_hp -= body_max / float(NECK_KILLS) + 1.0
		_hurt = 1.0
		if Game.gore:
			Game.gore.burst(at - dir * 1.5, 1.6, Color(0.85, 0.32, 0.42), 18, false)
		if mine:
			_snd("flesh_squelch", 2.0, 0.1, at.distance_to(m.player.pos), 0.7)
		if _log:
			LogBatch.out("FORT %d: 120 mm into the throat (%.0f hp left)" % [net_id, body_hp])
	else:
		body_hp -= BetaKinds.soaked(dmg if down else dmg * hide_k, SOAK)
	if body_hp <= 0.0:
		_die()
		return
	if neck:
		return
	if down:
		_hurt = maxf(_hurt, 0.35)
		if Game.gore and _gore_t <= 0.0:
			_gore_t = 0.1
			Game.gore.burst(at - dir * 1.5, 0.8, Color(0.55, 0.08, 0.06), 5, false)
	elif mine and _gore_t <= 0.0:
		_gore_t = 0.15
		_snd("ricochet", -4.0, 0.15, at.distance_to(m.player.pos))  # (off its hide)


## A knee shot through: the leg below it comes away and falls, the stump closes, it limps; three on a
## side and it goes down.
func _sever(li: int, mine := false) -> void:
	severed |= 1 << li
	_mat.set_shader_parameter("severed", severed)
	var xf := _xf()
	var kn: Vector3 = xf * _posed(_knee_tr[li])
	var ft: Vector3 = xf * _posed(_foot_tr[li])
	# The shin: the same mesh, only that leg's below the knee, frozen in this pose, toppling about its foot.
	var piece := MeshInstance3D.new()
	piece.mesh = body.mesh
	var pm: ShaderMaterial = _mat.duplicate()
	pm.set_shader_parameter("only_leg", li)
	pm.set_shader_parameter("severed", 0)
	pm.set_shader_parameter("hurt", 0.0)
	piece.material_override = pm
	piece.extra_cull_margin = 40.0
	m.world_root.add_child(piece)
	piece.transform = xf
	var out := Vector3(ft.x - pos.x, 0, ft.z - pos.z).normalized()
	var axis := Vector3.UP.cross(out).normalized()
	# (the Developer 2026-11-28: "fix the legs so when they are shot off etc they properly fall to the ground instead of
	# staying kinda upright": it turned a fixed 83 deg outward about its foot whatever its lean, so a shin leaning in under
	# the body ended 30-40 deg off the ground, and one cut with its foot in the air hung there. Now: turned until it lies
	# along the ground out from the body (by its own lean and the ground's rise where its knee comes down), its foot
	# dropping to the ground as it goes)
	var v := kn - ft
	var run := v.dot(out)
	var reach := Vector2(run, v.y).length()
	var foot_y := _gy(ft.x, ft.z) + PIECE_R
	var land := ft + out * reach
	var rise := _gy(land.x, land.z) + PIECE_R - foot_y
	var lie := atan2(v.y, run) - asin(clampf(rise / maxf(reach, 1.0), -0.9, 0.9))
	_pieces.append([piece, ft, axis, 0.0, 0.3, false, xf, maxf(lie, 0.0), minf(foot_y - ft.y, 0.0), 0.0, 0.0])
	if Game.gore:
		Game.gore.burst(kn, 3.0, Color(0.85, 0.3, 0.4), 30, false)
		Game.gore.burst(kn, 2.0, Color(0.6, 0.9, 0.2), 12, false)  # (its acid with it)
	var d := kn.distance_to(m.player.pos)
	_snd("fort_death", 10.0, 0.05, d)
	_snd("gore", 4.0, 0.05, d)
	_hurt = 1.0
	LogBatch.out("FORT knee %s severed (%d gone: left %d right %d) at %.1f s (#%d)" % [LEG_NAMES[li], _n_severed(), _n_severed(-1), _n_severed(1), t, net_id])
	if not down and (_n_severed(-1) >= 3 or _n_severed(1) >= 3):
		down = true
		_down_t = 0.0
		_down_side = -1.0 if _n_severed(-1) >= 3 else 1.0
		LogBatch.out("FORT DOWN on its %s side (#%d)" % ["left" if _down_side < 0.0 else "right", net_id])
		if mine:
			_downed_by_me()
		if mine or t - _my_hit_t < AWARD_WIN:
			_award_credit()
		# (TOPPLED = DEAD, the Developer 2026-11-05: "fort class that have been delegged still stab TSFs and are unkillable
		# pretty much, have them rendered neutralised when toppled for gameplay purposes i.e. same as dead": the stinger
		# drawn in, a kill, off every target list; it still slumps over (_dead_tick) and lies there)
		_die(true)


## The player's own cut or round took the knee that put it down (the Developer 2026-11-02 #9: "need a bark for when
## I down the Fort-class by taking off its knees, and a record of that saved"): a wingmate calls it (FORT_BARK, by
## your name; none of the generated wing up: CP's line) and the pilot's record counts it ("fort_knee_downs", the
## first one's date; Pilots.finish_mission saves it with the sortie). Off the record in a debug flight.
const FORT_BARK := "fort_knees"
const FORT_BARK_CP := "fort_down_cp"


## (No radio call any more, the Developer 2026-11-06: "we dont need constant spam about fort class being down, unless its one
## specifically weve been told to kill for the mission (which we havent yet)". FORT_BARK and FORT_BARK_CP are recorded and
## kept for such a mission; the record below still counts it.)
func _downed_by_me() -> void:
	LogBatch.out("FORT DOWN by the player's knee cut at %.1f s" % t)
	if Game.debug_flight or not Pilots.has_pilot():
		return
	Pilots.me["fort_knee_downs"] = int(Pilots.me.get("fort_knee_downs", 0)) + 1
	if not Pilots.me.has("fort_knee_first"):
		Pilots.me["fort_knee_first"] = {"date": Time.get_date_string_from_system(), "mission": Game.mission_id}
	LogBatch.out("FORT knee downs on the record: %d" % int(Pilots.me["fort_knee_downs"]))


## The severed legs toppling over and lying: [the piece, its foot (the pivot), the axis, the angle, its rate, lying, the
## Fort's frame when it was cut, the angle it lies at, how far its foot has to drop (<= 0), the drop so far, its rate].
const PIECE_R := 1.6  # m: the shin's half thickness (lying, its middle this far over the ground)


func _pieces_tick(dt: float) -> void:
	for pc in _pieces:
		if pc[5]:
			continue
		pc[4] = float(pc[4]) + dt * 2.2
		pc[3] = float(pc[3]) + float(pc[4]) * dt
		pc[10] = float(pc[10]) + 9.8 * dt
		pc[9] = maxf(float(pc[9]) - float(pc[10]) * dt, float(pc[8]))
		if float(pc[3]) >= float(pc[7]):
			pc[3] = pc[7]
			pc[9] = pc[8]
			pc[5] = true
			var nd: Node3D = pc[0]
			if Game.gore:
				Game.gore.dirt(nd.global_position + Game.origin, 4.0, 20)  # (the render's place, the world's origin more)
			_snd("ground_hit", 8.0, 0.05, (pc[1] as Vector3).distance_to(m.player.pos))
		var pv: Vector3 = pc[1]
		var rot := Transform3D(Basis(pc[2], float(pc[3])), Vector3.ZERO)
		(pc[0] as Node3D).transform = Transform3D(Basis(), pv + Vector3(0, float(pc[9]), 0)) * rot * Transform3D(Basis(), -pv) * (pc[6] as Transform3D)


## Down: it folds onto the stumps' side (the death's first half, held) and stays; it never moves or turns.
func _down_pose(dt: float) -> void:
	_down_t += dt
	var k := smoothstep(0.0, 2.2, _down_t)
	if _down_t - dt < 1.3 and _down_t >= 1.3:
		var d := pos.distance_to(m.player.pos)
		_snd("ground_hit", 14.0, 0.05, d)
		_snd("trample", 10.0, 0.05, d)
		if Game.gore:
			Game.gore.dirt(pos, 30.0, 60)
		if d < 300.0:
			m.player.jolt.emit(1.4 * (1.0 - d / 300.0))
	rotation = Vector3(0.04 * k, yaw, -_down_side * 0.2 * k)  # (the stumps' side lowest)
	position = pos + Vector3(0, -4.0 * k, 0)
	idle_u += dt / float(_len.get("idle", 6.0))
	# (the death's slump, held part-way; the idle's breathing under it)
	_set_pose(_cyc["death"], 0.55 * k, _cyc["idle"], idle_u, 0.25)


## Splash (Swarm.splash_hit: shells, bombs, rockets): its knees in reach take it, falling off with distance,
## and its body HIDE_K of it (down: all) if the blast is on it.
func splash(at: Vector3, radius: float, dmg: float, leg_k := 1.0) -> void:
	if dead or dmg <= 0.0 or vat.is_empty() or not authority():
		return
	var xf := _xf()
	for li in 8:
		if severed & (1 << li):
			continue
		var kn: Vector3 = xf * _posed(_knee_tr[li])
		var d := kn.distance_to(at) - KNEE_R
		if d < radius:
			hit({"knee": li}, dmg * clampf(1.0 - d / radius, 0.2, 1.0) * (1.0 if d < BLAST_ON else leg_k), kn, (kn - at).normalized(), false)
	var bc: Vector3 = xf * Vector3(0, 44, 0)
	var db := bc.distance_to(at) - 18.0
	if db < radius:
		hit({"hide": true}, dmg * clampf(1.0 - db / radius, 0.2, 1.0), bc, (bc - at).normalized(), false)


## The Type-79's cut (SwordCqb._cut / _cut2: its blade's hilt -> tip now and last tick): through a knee (anywhere
## within SWORD_KNEE_R of its ring: generous) the leg comes off there in the one cut (the Developer 2026-10-17:
## "chop it off in one swing, either NOE fly by or normal swing"; "just cut at the knee but with a generous
## hitbox, not entire leg"). The knees are ~30 m up: a pass at their height, or a swing up at one. True if it
## took one.
func sword_cut(h0: Vector3, t0: Vector3, h1: Vector3, t1: Vector3, shred := false, mine := true) -> bool:
	if dead or vat.is_empty():
		return false  # (no limit a pass: a fly-by flown level with the knees down one side takes them all and drops
		# it - the Developer 2026-10-17: "an accurate flyby dropping it ... high skill high reward")
	var xf := _xf()
	if shred:
		var xi := xf.affine_inverse()
		for k in 4:
			var f := float(k) / 3.0
			var a := xi * h1.lerp(h0, f)
			var b := xi * t1.lerp(t0, f)
			for hi in hide_s.size():
				var hz: Array = hide_s[hi]
				var c := _hide_at(hi)
				if Geometry3D.get_closest_point_to_segment(c, a, b).distance_to(c) < float(hz[1]) + SHRED_SLACK:
					var at := xf * Geometry3D.get_closest_point_to_segment(c, a, b)
					last_shred = true
					if not authority():
						Net.send_fx("fthit", Vector3(SHRED_CODE, 0, 3 + 4 * net_id), at)  # (the host kills it and tells everyone)
						_shred_fx(at)
						return true
					_shred(at, mine)
					return true
	for li in 8:
		if severed & (1 << li):
			continue
		var kn: Vector3 = xf * _posed(_knee_tr[li])
		for k in 4:  # (the sweep between last tick's blade and this one's)
			var f := float(k) / 3.0
			var a := h1.lerp(h0, f)
			var b := t1.lerp(t0, f)
			if true:
				if Geometry3D.get_closest_point_to_segment(kn, a, b).distance_to(kn) < SWORD_KNEE_R:
					LogBatch.out("FORT: the sword takes leg %s off" % LEG_NAMES[li])
					var kd := 0.0 if mine else kn.distance_to(m.player.pos)
					_snd("sword_cut", 8.0, 0.05, kd)
					_snd("hull_tear", 4.0, 0.05, kd)
					if not authority():
						Net.send_fx("fthit", Vector3(li, 0, 3 + 4 * net_id), kn)  # (the host severs it and tells everyone)
						return true
					_sever(li, mine)
					return true
	return false


## SHREDDED (the Developer 2026-11-08: "if you do the buzzsaw for example over the top of a fort class, its just shredding it
## and kills it"): NOE's blade moves (SwordCqb.KILL_ACTS) through its hide anywhere (HIDE, SHRED_SLACK m generous): dead.
## A client's goes to the host as fthit code 3 with leg SHRED_CODE.
const SHRED_SLACK := 3.0
const SHRED_CODE := 8
static var last_shred := false  # (the last sword_cut_all shredded one: SwordCqb's call)


func _shred(at: Vector3, mine := false) -> void:
	if dead:
		return
	if mine:
		_my_hit_t = t
	_shred_fx(at)
	LogBatch.out("FORT %d shredded by the blade at %.1f s" % [net_id, t])
	body_hp = 0.0
	_die()


func _shred_fx(at: Vector3) -> void:
	_hurt = 1.0
	if Game.gore:
		Game.gore.burst(at, 5.0, Color(0.85, 0.3, 0.4), 40, false)
		Game.gore.burst(at, 3.0, Color(0.6, 0.9, 0.2), 16, false)
		Game.gore.burst(_xf() * Vector3(0, 46, 0), 6.0, Color(0.55, 0.08, 0.06), 30, false)
	var d := at.distance_to(m.player.pos)
	_snd("sword_cut", 8.0, 0.05, d)
	_snd("gore", 12.0, 0.05, d)
	_snd("hull_tear", 6.0, 0.05, d)
	_snd("fort_groan", 12.0, 0.05, d)


## Brought down by this machine's pilot: the AWARDS' tally (scripts/awards.gd).
func _award_credit() -> void:
	if _award_done or Game.debug_flight:
		return
	_award_done = true
	Awards.note("fort")


func _die(toppled := false) -> void:
	if dead:
		return
	_release_shield(Vector3.UP * 4.0)
	if t - _my_hit_t < AWARD_WIN:
		_award_credit()  # (killed standing, or finished off where it lay)
	dead = true
	_dead_t = 0.0
	if state != "walk":
		_retract()
	tent.visible = false
	m.hud.kills += 1
	m.fort_kills += 1  # (the cull's count: a Fort-class is worth the beat's "fort_kills", Story._kills_now. No message for it: the Developer 2026-12-16, "its intrusive")
	_snd("fort_groan", 14.0, 0.05, _dist())
	LogBatch.out("FORT DEAD at %.1f s (#%d)%s" % [t, net_id, " (toppled)" if toppled else ""])


func _dead_tick(dt: float) -> void:
	if down and _down_t < 2.2 and _dead_t == 0.0:
		_down_pose(dt)  # (toppled: the slump onto its stumps first, then the death from there)
		return
	_dead_t += dt
	var u := lerpf(0.55 if down else 0.0, 1.0, smoothstep(0.0, 2.5 if down else 3.5, _dead_t))  # (killed standing: the whole death)
	_set_pose(_cyc["death"], u, _cyc["idle"], idle_u, 0.0)


func _exit_tree() -> void:
	all.erase(self)
	for pc in _pieces:
		if is_instance_valid(pc[0]):
			(pc[0] as Node).queue_free()
	for n in [tent, _drip]:
		if n != null and is_instance_valid(n):
			n.queue_free()


# --- the flight recorder's copy ---

## The Fort-class in a replay's world (FlightReplay, from the recorder's samples): its own mesh and shader, posed as the
## live one is (_set_pose, _pose_cord) from what was recorded. It does nothing on its own: no process, no trace, no target.
## Any live Fort-class will do as the source (`src`: the VAT pack's tracks are read, never changed; each mission's forts
## live till it ends, and so does a replay).
class Puppet:
	var src: FortClass
	var body: MeshInstance3D
	var mat: ShaderMaterial
	var tent: MeshInstance3D
	var tmat: ShaderMaterial
	var _ca := 0
	var _ua := 0.0
	var _cb := 1
	var _ub := 0.0
	var _kb := 0.0
	var _sev := 0

	func _init(parent: Node3D, from: FortClass) -> void:
		src = from
		mat = from._mat.duplicate()
		mat.set_shader_parameter("hurt", 0.0)
		mat.set_shader_parameter("severed", 0)
		body = _node(parent, from.body.mesh, mat, 40.0)
		tmat = from._tmat.duplicate()
		tent = _node(parent, from.tent.mesh, tmat, 16384.0)  # (its vertices are wherever the curve puts them)

	static func _node(parent: Node3D, mesh: Mesh, m: Material, margin: float) -> MeshInstance3D:
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = m
		mi.extra_cull_margin = margin
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visible = false
		parent.add_child(mi)
		return mi

	func hide() -> void:
		body.visible = false
		tent.visible = false

	func _posed(tr: PackedVector3Array) -> Vector3:
		var a: Vector3 = src._track_at(_ca, _ua, tr)
		return a.lerp(src._track_at(_cb, _ub, tr), _kb) if _kb > 0.001 else a

	## At `xf` (the replay's space, as `at`), in this pose; `cord`: the stinger out, its point at `at`, pointing `along`.
	func pose(xf: Transform3D, ca: int, ua: float, cb: int, ub: float, kb: float, severed: int, cord: bool, at: Vector3, along: Vector3) -> void:
		if not is_instance_valid(src):
			hide()
			return
		_ca = ca
		_ua = ua
		_cb = cb
		_ub = ub
		_kb = kb
		body.transform = xf
		body.visible = true
		mat.set_shader_parameter("cyc_ab", Vector2i(ca, cb))
		mat.set_shader_parameter("u_ab", Vector2(ua, ub))
		mat.set_shader_parameter("k_ab", kb)
		if severed != _sev:
			_sev = severed
			mat.set_shader_parameter("severed", severed)
		if severed != 0:  # (only then: the stumps' closing points)
			var kn := PackedVector3Array()
			for li in 8:
				kn.append(_posed(src._knee_tr[li]))
			mat.set_shader_parameter("knees", kn)
		mat.set_shader_parameter("hide_spike", 1.0 if cord else 0.0)
		tent.visible = cord
		if cord:
			var c := _posed(src._barb_mid_tr)
			var pt := _posed(src._point_tr)
			mat.set_shader_parameter("spike_base", c + (c - pt) * FortClass.SEAT_BACK)
			var d := pt - c
			var d0 := (xf.basis * d).normalized() if d.length() > 0.01 else xf.basis * Vector3.FORWARD
			FortClass.pose_cord_on(tmat, xf * (c + (c - pt) * FortClass.SEAT_BACK), d0, at, along, xf.basis.get_euler().y)


## The replay's warm-up (FlightReplay.warm) when no Fort-class is up to be swept off the world (one raised later: main.gd
## spawn_heavy_late): its mesh and shaders, no textures (the pipelines want the formats, not the 34 MB of VAT pack).
static func warm_items() -> Array:
	if not all.is_empty():
		return []
	var mp := Vat.DIR + "fort_mesh.res"
	if not ResourceLoader.exists(mp):
		return []
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/fort.gdshader")
	var out: Array = [[load(mp), mat]]
	var sc: PackedScene = load("res://assets/beta/fort/fort_tentacle.glb")
	var inst := sc.instantiate()
	var mi: MeshInstance3D = inst.find_children("*", "MeshInstance3D", true, false)[0]
	var tm := ShaderMaterial.new()
	tm.shader = load("res://shaders/fort_tentacle.gdshader")
	out.append([mi.mesh, tm])
	inst.free()
	return out
