extends Node3D
## Part of mech_model.gd, split by layer (tools/split_gd.py; docs/architecture/README.md).
## Layer 1 of 8: every member variable, constant (incl. the RIG_* tables), enum, signal and inner class
## Holds no behaviour of its own beyond what was moved here verbatim; the finished
## object is mech_model.gd, which extends the top layer.

var stance := 0.0
var haf := 0.0  # 0..1 High Altitude Flight: flat out, prone, on top of the NOE glide (eased by whoever drives it)
var lean_comp := Basis.IDENTITY  # JUMP MODE STYLE FOREFRONT: the drawn lean (main.gd); the pintles lay and the guns' bores are read against the frame without it
var skim_k := 0.0  # 0..1 Shift boosting up on the units (PilotMech.ff_skim): the plume as long as the hard burn's, a yellow-orange, less efficient burn (jet_flame.gdshader rich)
var spin_k := 0.0  # -1..1 a pivot / spin on the units (PilotMech.spin_burn): + the left unit's retro and the right's main burn, - the other way round
var burn_k := 0.0  # 0..1 JUMP MODE STYLE FOREFRONT's hard burn: the units' flame long and hard (PilotMech.ff_burn)
var throttle := 0.0
var plume_lit := 0.0  # the jump units' flames shown at this throttle at least, whatever the machine does (the TSF BUILDER's PLUMES: placed by eye); its pose keeps the real throttle
var stride := 0.0  # walk cycle phase (ground)
## Thrust the pilot is commanding, in the mech's own frame (x right, y up, -z forward): the hip
## jump units swivel so their exhaust points the other way.
var thrust_dir := Vector3.ZERO
## Hip jump unit health 0..1 (left, right): damaged ones smoke and spark.
var unit_health := [1.0, 1.0]
var broken := 0  # destroyed parts (PilotMech.PART_BITS bits)
## Knocked down (set true) / getting back up (set false): plays the knock-down (fall_kind,
## fall_from) and the get-up animations on the pivots (see "Knock-down and get-up" below).
var fallen := false:
	set(v):
		if v == fallen:
			return
		fallen = v
		if v:
			_start_down()
		else:
			_start_rise()
var _stance_eased := 0.0
var _gimbal := [Vector2.ZERO, Vector2.ZERO]  # per unit: smoothed (pitch, yaw) offsets, degrees
var _unit_smoke: Array[MeshInstance3D] = []
var _unit_spark: Array[MeshInstance3D] = []
var _unit_stub: Array[Node3D] = []
var _fx_mat: StandardMaterial3D
var _spark_mat: StandardMaterial3D

var hips: Node3D
var torso: Node3D
var head: Node3D
var arms: Array[Node3D] = []
var forearms: Array[Node3D] = []
var legs: Array[Node3D] = []
var shins: Array[Node3D] = []
var feet: Array[Node3D] = []
var units: Array[Node3D] = []
var unit_fins: Array[Node3D] = []
var unit_retro: Array[Vector3] = []  # a unit with flat retro vents: their mouths, outer face then body side (unit frame), one flat jet each. Empty: one plume out of the top of its bounds
## Optional, per unit_retro vent (the right unit's frame; the left unit's mirrored in x): the way the vent's mouth faces (its jet
## goes straight out along it, no lean) and the slot's long axis across the mouth (the flat jet's width; its length scales the width, the facing's its thickness).
## Empty: the F-15's flat jets, out along the unit's -z, leaning RETRO_VENT_LEAN off its face. One vent or two (the F-4's: MechV3.F4_RETRO).
var unit_retro_n: Array[Vector3] = []
var unit_retro_w: Array[Vector3] = []
var _retro_twins: Array[MeshInstance3D] = []  # (the second vent's jet, per unit)
var nozzle_fx: Array = []  # a custom machine's nozzle adjust (TsfNozzle.fx), per unit; [] a built-in machine's: its flames placed along the unit's +z as ever
var unit_nozzle := Vector3(0, 0, NOZZLE_Z)  # the units' nozzle exit (unit frame): a style whose units sit off their pivot's axis moves it (V3)
var back_fins: Array[Node3D] = []
var flames: Array[MeshInstance3D] = []
## Retro plumes (the Developer 2026-10-15): out of the TOP of each jump unit when the units push the
## machine DOWN (C: the hover dive, the NOE sink). Driven by the commanded thrust (thrust_dir.y < 0),
## so the player, remote players and wingmates all show it; no network change. One draw each, only
## while lit. retro_k: 0..1, eased.
var retro_flames: Array[MeshInstance3D] = []
var retro_k := 0.0
var _retro_lit := 0.0  # (the stronger unit's this frame: the shared material's)
var _retro_mat: ShaderMaterial
const RETRO_VENT_LEAN := 12.0  # degrees a flat vent's jet leans off the unit's face
const RETRO_CANT := 0.0  # degrees the retro plumes lean outboard: none, straight out of the top along the unit (the Developer 2026-10-15: toasting its own body is fine)
var _retro_top: Array[Vector3] = []  # per unit: the centre of its top face (unit frame: the end away from the nozzle)
var rifle: Node3D  # the right-hand rifle (rifles[1])
var rifles: Array[Node3D] = []  # per arm (left, right)
var hands: Array[Node3D] = []  # per arm: the bare hand (_build_bare_hand), shown only when unarmed
var sword_held := false  # V3: the Type-79 in the right fist (MechV3.hold_sword); with sword_two_hand: both
var sword_two_hand := false  # V3: both fists on the Type-79's grip, no rifles (MechV3.hold_sword / sword_pose)
## The ONE-HANDED grip (the Developer 2026-10-16, MMB): the sword's moves as ever (sword_two_hand still on:
## its poses, frame and blade) but only the right fist on it; the left arm its own: its rifle, or empty
## (punch / grab).
var sword_one_hand := false
var _one_k := 0.0  # (eased 0 .. 1: SwordMoves.rest's guard, two hands' to one hand's, _sword_frame)
## The hand the sword is in (1 right, 0 left): NOE's one-handed holds can put it in the left (the Developer
## 2026-10-16: with two hands free it shifts to the side whose button is held). MechV3.set_sword_hand.
var sword_hand := 1
var sword_from := 1  # the pylon the (first) sword came off: 1 right, 0 left (LMB+5 with dual swords)
## The hand a one-sword draw went into when it's NOT the pylon's side's (the Developer 2026-11-18: "using 5 to draw sword
## from a pintle should work for any freehand, not be hand specific"): the pylon's side's hand holding a rifle and the
## other empty, the empty one reaches across for it (SwordCqb.sword_side); -1 the pylon's side's, as always.
## MechV3.hold_sword puts a fresh draw in it; the draw / sheathe's pose stays the pylon's (sword_from), so it's a reach across.
var sword_draw_hand := -1
## HAND-CARRIED Type-79s (the livery's "hand_sword", the Developer 2026-10-20): in those hands from the launch,
## drawn, never on a pylon (MechV3.fit_hand_swords / hold_hand_swords). Mask: 1 the left hand, 2 the right.
## Such a hand has no rifle (nothing on its hip either); the pylons' own swords stay where they are.
var hand_sword := 0
var hand_sword_two := false  # ("two": one in the right, both hands on its grip, the left rifle on its hip)
## The SECOND sword (dual swords, the Developer 2026-10-17): in the left hand ("sword2"), its own move.
var sword2_held := false
var sword2_act := ""
var sword2_var := 0
var sword2_u := 1.0
var sword2_seq := 0
var sword2_cut_r := 0.0
var sword2_brace := 0
var sword2_scrape := Vector3.INF
var _sword2_from := {}
var _sword2_pose := {}
var _sword2_key := ""
## The rifles on the hips (SwordCqb's holster: H + LMB / RMB / both): each arm carries its rifle down to a
## hip holster and lets go (HOLSTER_LEN, the swap at HOLSTER_SWAP), the bare hand then hangs; and back.
## holster() for both, holster_hand() for one.
var _shield_k := 0.0  # (how far the shield is off its forearm mount and in the hand: _shield_set, _shield_in_hand)
var shield_fitted := false  # the Type-92 on a forearm (MechV3.set_shield): it takes that hand's place, no rifle there
var shield_gone := false  # (it took a laser strike and melted off: the hand stays empty, no rifle came with it)
## Which arm carries it (the livery's "shield_side"; the Developer 2026-10-19: the RIGHT by default, the
## weapon in the left on LMB, the block on RMB): 0 left, 1 right. Everything below mirrors for the right.
var shield_side := 1
## The Type-92's block (ShieldBlock; remote machines from the net flags): shield_block the stance wanted (the
## left arm up, the shield across the chest, its face forward), shield_broken the shield knocked aside (the
## arm flung out and back, no block until it recovers). Eased into _sblock_w / _sbroken_w (_motion).
var shield_block := false
var shield_broken := false
var _sblock_w := 0.0
## THE JIAN'S PUNCH (the Developer 2026-12-04: "can the shield bash be a kind of punch with the bladed bit"): the Jian's bash
## thrusts the shield arm out straight ahead, the shield held along the forearm as it's carried, so its blade (past the fist)
## leads. Set by ShieldBlock / ShieldAI for the bash's moment; eased into _spunch_w (_motion): out fast, back slower.
var shield_punch := false
var _spunch_w := 0.0
const PUNCH_ARM_DEG := 78.0  # the upper arm swung forward from hanging, degrees
const PUNCH_FORE_DEG := 8.0  # the elbow's bend left in it
var _sbroken_w := 0.0
## (the block, the Developer's sketch 2026-10-18, art-inbox/shield/2.png: the fist up, the forearm upright, the
## shield's end running on above the fist, square to the front; lower than the first try, which had the fist
## at the head. At rest the arm hangs, the shield's end below the fist, out at the side.)
## (round 2, the Developer: too high and too far out; GPT's review: the fist at the solar plexus near the
## centreline, ~half a torso-depth ahead of the breastplate, the elbow low by the ribs, the forearm tilted in
## 15-20 deg, the shield turned only ~12 deg off square and crossing the centreline)
## (round 4, the Developer's paint-over: the shield head to thigh, upright, in front of the torso's middle. The
## arm can't reach that low with the forearm upright, so the forearm keeps its natural angle and the shield
## turns upright on its grip: SHIELD_BLOCK_UPRIGHT of the way to vertical, about the handle in the fist.)
const SHIELD_BLOCK_UPRIGHT := 0.9
const SHIELD_GRIP := Vector3(0.0, -1.1, 1.55)  # (the handle in the shield's own frame: k89_shield.py GRIP_Y / GRIP_Z)
const SHIELD_BLOCK_YAW := 12.0  # degrees the shield's face turns out (left) off straight ahead
const SHIELD_BLOCK_HAND := Vector3(-2.3, 0.4, -2.0)  # (see SHIELD_BLOCK_HINT)
## (by the shield's kind, metres the fist rides higher: the Jian's handle sits further from its middle, so its span matches the
## Type-92's, shoulder to knee: the registry's "block_lift", data/equipment/shields/<id>.json)
## Carried (the Developer 2026-11-12: "just look up the models blender file and copy it exactly, hand position etc", the OD-Jian 9
## TSF Vanguard Setup, art-inbox/kagerou/sketchy/): its arm measured off the model (its body frame as the torso's, the left
## arm): the upper arm SHIELD_CARRY_UPPER from the shoulder (near straight down, a little out and back), the forearm
## SHIELD_CARRY_FORE from the elbow (down and forward, 37 degrees off plumb, the elbow bent about 50); each rig's own lengths.
## The shield on the Jian's own handle: SHIELD_CARRY_BASIS, the shield's frame (x across, y up its length, z its back) in the
## torso's, measured off the model too: its top leaning back 30 degrees, plumb seen from the front, its face out to its side
## (the handle holds it about 14 degrees off the forearm's line, so it's turned that much on the grip from as mounted).
const SHIELD_CARRY_UPPER := Vector3(-0.22, -0.95, 0.21)
const SHIELD_CARRY_FORE := Vector3(-0.17, -0.78, -0.6)
const SHIELD_CARRY_BASIS := Basis(Vector3(0.083, 0.505, -0.859), Vector3(-0.007, 0.862, 0.507), Vector3(0.997, -0.035, 0.075))
const SHIELD_ARC_GUARD := 0.7  # (of the block's pose the shield's held in through a spin or pivot: _motion)
## The block since 2026-11-12 (the Developer's paint-over: the fist down at the waist out ahead of the body, the forearm down
## and forward from an elbow by the side, the shield upright from the shoulder to below the knee): the left fist at
## SHIELD_BLOCK_HAND (torso frame), the elbow toward SHIELD_BLOCK_HINT (out and back); the shield turned on its grip upright
## and square (_shield_set). Tests: --sblockhand=x,y,z[,hint x,y,z].
const SHIELD_BLOCK_HINT := Vector3(-0.15, -0.6, 1.0)
## (and the chest bladed behind it, the Developer 2026-11-12: "the shields arms shoulder is more forward and the non shield arm
## shoulder is back e.g. 110 degrees, that way the shield blocks more of the body"): degrees the torso turns, the shield side's
## shoulder leading; the head and the shield's face stay on the machine's front)
const SHIELD_BLOCK_TWIST := 20.0
const SHIELD_AWAY_HAND := Vector3(-5.4, 3.2, 0.9)  # (knocked aside: flung out to the left and back)
const SHIELD_AWAY_HINT := Vector3(-0.2, -1.0, 0.6)
var holster_arm := [false, false]  # per arm (left, right): its rifle on the hip (the move's end state)
## Both rifles on the hips.
var holstered: bool:
	get:
		return holster_arm[0] and holster_arm[1]
var _arm_free := [false, false]  # per arm: nothing in that hand (bare, hanging: _pose_arms)
var _holster := [-1.0, -1.0]  # per arm: the move's progress 0..1 (-1: none)
var _holster_mi: Array = []  # per side: the holster's node (the rifle as it hangs there)
var _bare_hands := false  # set_unarmed (the Grey Room): bare hands, no holsters shown
const HOLSTER_LEN := 0.8
const HOLSTER_SWAP := 0.48
## THE PYLON HOLSTER (MechV3.pylon_swap, rack_hand): per arm, the pylon its holster move goes to or comes from (-1: the hip), and which
## way (true: the hand's rifle onto the pylon). Over the shoulder as the pylon sword's draw / sheathe (the Developer 2026-11-16), on its
## beats (SwordMoves.pylon_leg / pylon_up / pylon_swap_u) over RACK_LEN: the pylon arm swings the gun up over the shoulder, the hand
## takes it there and brings it forward into the aim; or lifts it up there, the clamps take it and the arm swings it back down.
var holster_to := [-1, -1]
var _rack_on := [false, false]
const RACK_LEN := 1.3
const HOLSTER_AT := Vector3(2.95, -0.25, -0.35)  # hips frame, x mirrored: the palm at the holster
const HOLSTER_PITCH := -80.0  # degrees: the muzzle down and a little forward
## The Type-79's move (SwordMoves): what it's doing ("" at rest, "draw", "slash", "parry", "guard", "arc"),
## the variant (the slash in the chain; the arc's turn: +-1 pivot, +-2 spin, + left), the move's progress
## u (0..1) and a count that ticks with every new move (so a repeat of the same one starts afresh). Set by
## SwordCqb for the player's own machine; a remote pilot's from its state, u played on between packets
## (sword_play).
var sword_act := ""
var sword_var := 0
var sword_u := 1.0
var sword_seq := 0
var sword_play := false
var cutscene_trails := false  # (a cutscene's one-handed swords leave trails too, both of them: the trailer's dual-wielding Ace)
var _sword_key := ""
var _sword_from := {}  # the pose the sword was in when this move began (SwordMoves.target blends from it)
var _sword_pose := {}  # this frame's (torso frame)
var _sword_vis_last := true
var _sword2_vis_last := false  # (the second sword's: MechModel._sword_frame)
var _sword_lock := Vector2.INF  # a cut's aim (SwordMoves.aim_offset) latched as it began
var sword_cut_r := 0.0  # the cut's direction (degrees: 0 straight down, 90 left to right, 180 rising: SwordMoves.drag_keys)
var sword_scrape := Vector3.INF  # torso frame: the clinger the blade's scraping off (SwordMoves "scrape")
var _sword_hs := false  # (the hands set for the two-handed hold since it began: _sword_frame)
var _sword_left := true  # the left hand on the sword's grip (the pose's "left"): its fist shows
var _sword_crouch := 0.0  # the pose's knees (SwordMoves "crouch"), laid into the jump crouch
## THE GROUND SWORD STYLE (SwordGround): the clip that has the legs now ([name, u, mirrored], or none), the guard stance's weight
## (standing still on the legs with the blade out) and its loop's clock.
var _gs_legs: Array = []
var _gs_w := 0.0
var _gs_t := 0.0
const GS_STILL := 2.0  # m/s: slower than this on the legs, it's standing in the guard
## A jolt through the blade (0..1, decaying): a parry's clash or a cut biting, the sword knocked back.
var sword_kick := 0.0
## NOE: the braced blade's side and height (SwordMoves.BRACE_LEFT / BRACE_UP; SwordCqb, a remote's from
## its sword code).
var sword_brace := 0
## A hand's grab (HandGrab): which arm (grab_side 0 left, 1 right), how far it is on it (0 off .. 1) and the palm's place (torso frame).
var grab_side := 0
var grab_w := 0.0
var grab_palm := Vector3.ZERO
## The empty hands' punches (HandGrab), per arm: weight (0 off .. 1) and the palm's place (torso frame).
var punch_w := [0.0, 0.0]
var punch_palm := [Vector3.ZERO, Vector3.ZERO]
var knife_hand := -1  # the Type-65 in that hand (MechV3.hold_knife: CqbKnife)
var held_cols := {}  # the rifle's hand's paint (WeaponMeshes.held_mesh: hand / armour / accent), this machine's
var punch_crouch := 0.0  # (a punch thrown low: the knees bent and the chest over into it, rad)
var punch_lean := 0.0
var punch_twist := 0.0  # (rad, + the chest turned left: a knife stab winding up / driving in, CqbKnife)
## The Type-65's blade direction in the torso's frame (CqbKnife: it points at what it stabs, edge forward);
## zero: the knife hangs as the hand's node holds it.
var knife_dir := Vector3.ZERO
## The render layers its slash trails are drawn on (main_combat._sword_fp: from the seat the cockpit's sword has its own trail, the machine's is
## only for the cameras outside; both were drawn in both).
var trail_layer := 1
var _trail: SwordTrail
var _trail2: SwordTrail  # (dual: the left sword's NOE sweep)
var unarmed := false  # carrying nothing (set_unarmed): bare hands, the arms hang and swing with the walk
var hide_units := false  # the jump units not drawn (the Grey Room: to see the bare frame)
var _rflash_mi: Array[MeshInstance3D] = []
var _rkick := PackedFloat32Array([0.0, 0.0])
const ARM_RECOIL := 0.12  # rad the upper arm swings back at a round's full kick (the Developer 2026-10-16: sell the huge guns)
var _rflash := PackedFloat32Array([0.0, 0.0])
var shots := 0  # rounds fired, rifles and pintles (the FLIGHT RECORDER reads "firing" off it)
var _next_rifle := 0
## The rifle mesh inside its node (the fist), at this scale. Muzzle and port come from the
## livery type's WeaponMeshes.POINTS (both types share the muzzle).
const RIFLE_MESH_POS := Vector3(0, -0.3, 0.2)
const RIFLE_MESH_SCALE := 0.62
const RIFLE_MUZZLE := Vector3(0, 0.351, -4.202)  # = RIFLE_MESH_POS + WeaponMeshes.MUZZLE * RIFLE_MESH_SCALE
var _rifle_port: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]  # per arm (the left gun's is mirrored)
var _rifle_mag: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]  # per arm: where the empty one drops from
var _rifle_muzzle: Array[Vector3] = [RIFLE_MUZZLE, RIFLE_MUZZLE]  # per arm (each hand its own gun: A GUN EACH HAND, list item 40)
var _rifle_muzzle2: Array[Vector3] = [RIFLE_MUZZLE, RIFLE_MUZZLE]  # (a second barrel: the Type-87's 120 mm, Weapons.alt_mode; per arm, a gun without one its muzzle)
## Baked-hand rifles (WeaponMeshes.baked): per arm the gun's MeshInstance3D and its two meshes
## [with the magazine, without]: the magazine is out of the gun between the drop and the seat.
var _rifle_mi: Array[MeshInstance3D] = []
var _held_mag: Array = []
## How far recoil slides a rifle back in the fist (m per kick): a loose fist 0.7; a gun the hand
## wraps (WeaponMeshes.has_hand) rides back with the forearm's kick instead, barely sliding.
var _kick_slide := 0.7
## The wrist's bend while aiming (radians: WeaponMeshes.info "wrist", degrees): the forearm tips up
## toward the hand so the elbow sits below a long stock that rides over it (the Type-87). 0 for the rest.
var _wrist: Array[float] = [0.0, 0.0]  # (per arm: each hand's own gun)
var flame_mat: ShaderMaterial  # the plumes (shaders/jet_flame.gdshader), one per model
static var _flame_shader: Shader
static var _flame_mesh: CylinderMesh
var _hazes: Array[MeshInstance3D] = []  # HEAT HAZE (HeatHaze.plume): one per flame, its child; on/off with the setting
const FP_POWER := &"power"
const FP_BOOST := &"boost"
const FP_SPUTTER := &"sputter"
const FP_ALPHA := &"alpha"
## Per unit: the jump unit's aim before the plume clearance (hips frame) and the outward swing
## (radians) that keeps its plume off the legs, eased.
var _ubase: Array[Basis] = [Basis(), Basis()]
var _uout := PackedFloat32Array([0.0, 0.0])
var livery: Dictionary
var number := 4  # the unit number painted on (the pilot's slot)
var pintle_hold := -1.0  # (previews: >= 0 holds the deploy at that point of the sequence)
## Shoulder pintle autocannons: set pintles_out and they swing forward over the shoulders on a
## spring (pintle_deploy.x: 0 stowed, barrel up behind the shoulder, 1 deployed, barrel forward).
var pintles_out := false
var pintle_deploy := Vector2.ZERO
var pintle_parts: Array = []  # per side: {root, yoke, gun, flash}
## Pintle damage (PilotMech.pintle_bits_of: 2 bits a side, 1 JAMMED, 2 torn off). Jammed, the gun
## sits off where it should (pintle_off, deg (pitch, yaw), from the pilot's Weapons; else a droop
## and a shiver); torn off, the gun is gone (it falls as debris), leaving a charred stalk that
## sparks and buzzes (quiet_stumps: no 3D buzz, the pilot's own machine has the cockpit's).
var pintle_state := 0
var pintle_off: Array = [Vector2.ZERO, Vector2.ZERO]
var quiet_stumps := false
var _pst := PackedInt32Array([0, 0])  # the state each side is showing
var _stump: Array = [null, null]  # per side: {node, spark, spark2, audio}
var _spk_t := PackedFloat32Array([0.0, 0.0])
var _spk_on := PackedFloat32Array([0.0, 0.0])
var _pdebris: Array = []  # torn-off guns lying about: {node, abs, vel, spin, life}
var _alive_t := 0.0  # seconds this model has been posed (no debris for a state it was built with)
var _pkick := [0.0, 0.0]  # per gun: the barrel's recoil spring, 0 in battery .. 1 full stroke back
var _pkick_v := PackedFloat32Array([0.0, 0.0])  # its rate (/s)
var _pflash := [0.0, 0.0]
## Per gun: barrel heat (0-1.3: glow and temper colours, decays) and brake soot (0-1, fades slowly),
## and the fire_state last sent to its barrel meshes (shaders/gun_metal.gdshader; sent on change only).
var _pheat := [0.0, 0.0]
var _psoot := [0.0, 0.0]
var _pfire_sent: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]
const PINTLE_HEAT_SHOT := 0.14  # per round (as the first-person view)
const PINTLE_HEAT_COOL := 0.35  # /s
const PINTLE_SOOT_SHOT := 0.12
const PINTLE_SOOT_FADE := 0.025  # /s: a long burst's soot is gone in ~40 s
## The Type-87s' 36 mm barrels heating under sustained fire (the Developer 2026-11-01), per gun: 0 / 1 the
## hand guns, 2 / 3 the pylon 87-Ps; 0-1, the barrel's tint then glow (shaders/t87_heat.gdshader "barrel_heat").
## At 18 rounds/s it shows after ~3 s of fire, glows fully by ~8 s and is cold again ~11 s after; short
## bursts barely mark it; a 120 mm round adds a little. The cockpit's guns show the player's (FpArms).
## Visual only: no jams, no spread.
const GUN_HEAT_SHOT := 0.012
const GUN_HEAT_SLUG := 0.04
const GUN_HEAT_COOL := 0.09  # /s
var gun_heat := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
var _gun_heat_sent := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
var _gun_hot := false
## (tests / previews: --gun-heat=<0-1> holds every Type-87 barrel at that heat)
static var gun_heat_force := -1.0
static var _ghf_read := false
## The telescoping barrel (both guns run out together): Vector2(value, rate) per stage, 0 slid in,
## 1 run out; a stiff spring with a little overshoot, the inner tube following the outer one.
var _tel1 := Vector2.ZERO
var _tel2 := Vector2.ZERO
var _cam_d2 := 0.0  # squared distance to the viewing camera (past lod_mid: no barrel animation)
## The barrel just started to run out (1) or in (-1): whoever owns the sound plays it and clears it.
var tele_cue := 0
var _t1_last := 0.0

const HIP_HEIGHT := 10.35
const NOZZLE_Z := 2.75
const PINTLE_MOUNT := Vector3(2.35, 4.3, 2.9)  # torso frame (x mirrored): upper back, just behind the shoulder
const PINTLE_MOUNT_T89 := Vector3(2.3, 4.8, 3.3)  # the Kagerou's: on top of its shoulder pylons (scripts/mech_t89.gd; round 4: 0.45 m lower, with the lower shoulder blocks)
const PINTLE_STOW_DEG := 270.0  # stowed: folded muzzle-down flat against the back (deployed is ~0)
const PINTLE_LIFT := 1.4  # how far the mast raises the trunnions to deploy
## The barrel: a fixed shroud on the receiver (with the recoil damper housings), and two slimmer
## tubes that telescope out of it. The outer tube ("tele") sits at TELE_Z.x in the recoiling group
## ("rec") slid in, TELE_Z.y run out; the inner one with the muzzle brake ("bar") at BAR_Z.x / .y
## inside it. Run out the muzzle reaches ~9.7 m ahead of the trunnions (8.85 was "stubby", 11.4 a little too long).
const PINTLE_TELE_Z := Vector2(-1.0, -2.9)
const PINTLE_BAR_Z := Vector2(0.0, -2.3)
const PINTLE_RECOIL := 1.1  # m the barrel group slides back into the shroud per round (full kick)
const PINTLE_MUZZLE := Vector3(0, 0, -4.45)  # in the inner barrel's own frame (bar)

## Rifle reloads: per arm, how far through (0..1, -1 not reloading); the arm swings the rifle
## down to the hip rack, the empty magazine drops, a new one is seated, and it swings back up.
var _reload := PackedFloat32Array([-1.0, -1.0])
var _reload_dur := PackedFloat32Array([2.8, 2.8])
var _rack: Array = []  # per side: the spare magazine meshes on the hip hardpoint
var _spares := PackedInt32Array([1, 1])  # spare magazines shown per side (Weapons.HIP_MAGS; not named: the -s tools build this without the autoloads)
var _mag_mats: Array = []  # [body, band]
var _drops: Array = []  # falling empty magazines: {mi, vel, spin, life}
const RACK_SLOTS := 3
const RELOAD_DROP := 0.22  # the empty magazine falls out
const RELOAD_SEAT := 0.465  # the new one slams home
const RELOAD_COCK := 0.95  # the bolt goes forward

## Which build of the TSF: "v2" the shaped armour (the default; the Developer 2026-10-12: v1 is obsolete
## but stays in the game), "v1" the original boxes (scripts/mech_v2.gd:
## same skeleton, pivots, paint and decals, fewer draws). The default for new models is
## style_default: Game sets it from the saved setting [display] tsf_model_std (v3 THE standard); a --tsf=v1|v2
## argument overrides both (tests, and -s preview tools without the autoloads).
## "t89" is a second machine on the same rig: the Type-89 Kagerou (scripts/mech_t89.gd: v2's shaped-armour
## method, its own armour per pivot, wing binders on the back fins; docs/tsf_t89.md).
## "t89n" is the Type-89 on a NEW skeleton (the Developer's test): round 5, the Developer's Meshy model of the
## simplified design as ONE skinned mesh whose bones follow these pivots (scripts/mech_t89n.gd,
## tools/blender/t89n_mesh_build.py, docs/tsf_t89n_mesh.md), on its own joints and limb lengths (RIGS["t89n"]);
## every other style keeps RIG, the Raijin's. (History: rounds 1-3 docs/tsf_t89_meshy.md, round 4's procedural
## lofts docs/tsf_t89_scratch.md.)
const STYLES := ["v1", "v2", "v3", "k89", "s94", "a10", "a10k", "t89", "t89n", "f4", "j16", "f16", "f15", "t94"]
## "k89": the TYPE-89 / F-15J KAGEROU (the Developer 2026-10-14): V3 saved as its own model, the default
## 2026-10-14 .. 2026-11-11, now MOTHBALLED (kept and selectable: SETTINGS "(OLD)", --tsf=k89). The same code as V3
## (MechV3, is_v3) on its own Blender build and assets (tools/blender/k89_*.py -> assets/tsf/k89/, MechV3.ASSETS).
## (Not the old "t89" Kagerou test, kept as it was.)
## "f4": the TYPE-77 / F-4J GEKISHIN (EXcaliburK117's fan model, docs/excalibur_models.md), THE default for every
## machine from 2026-11-11 (the Developer: "yes for now, then when I get more models imported we can change, some can
## have better mechs"). Lore: a 1st-gen TSF, but by 1998 so many upgrade lines in that it is quasi 2nd-gen: old,
## reliable, the workhorse.
static var style_default := "f4"
var style := "v2"
var custom := ""  # a custom machine's id (TsfCustom: a mod's, the TSF BUILDER's), "" a built-in one; `style` is then its BASE machine's
var no_units := false  # no jump units drawn (t89n for now: MechT89N): no plumes, smoke or stubs either
var no_pintles := false  # no pintle guns drawn (t89n for now)
var style_state := {}  # t89n: its extra pivots (MechT89N.build / pose_extra)
var fin_hang := false  # the back fins hang down (the Kagerou's wing binders) rather than stand up (the Raijin's)
var _rack_v2: Array = []  # v2: both racks as one mesh, per (left, right) count: [l * (RACK_SLOTS + 1) + r]
# This model's skeleton (RIGS[style], else RIG), copied once in _init: the joints and limb lengths the
# build, the pose and the leg IK use.
var rig: Dictionary = RIG
var _thigh := THIGH_L
var _shin := SHIN_L
var _ankle := ANKLE_H
var _hip_h := HIP_HEIGHT
var _hip_j := HIP_JOINT
var _grip := Vector3(0, -3.3, 0)  # forearm (elbow) to the rifle node (the palm)
var _cockpit := Vector3.ZERO  # the cockpit block, its lift and the bay moved by this much (torso frame)
var _rack_k := Vector3(1, 0, 0)  # the hip racks: x scale, y and z offsets (hips frame)
var _splay := 0.0  # degrees each leg always stands out at the hip (a rig's "splay": wide feet that would touch)
var _stand_d := Vector2.ZERO  # a rig's "stand": its standing thigh and knee off the upright key pose's (12, -20), degrees


static var _dbg_scene := "?"
static var _dbg_wing := {}  # (a debug scene's wing entries with a machine of their own: slot -> style, "wing" "tsf")
static var _dbg_style := ""


## THE TSF CHOICE (the Developer 2026-11-11): the ONE place a machine's model is picked, for every pilot and flight
## (the player, the wing, other TSF flights, the relief, escorts, co-op puppets, cutscenes, the hangar). Never pick a
## style anywhere else; pass who it is for and let this decide. `who` (any keys may be missing):
##   "pilot"  the pilot's callsign / cast id      "slot"  the wing slot (an int)
##   "flight" the flight ("wing", "other", "relief", "escort", "front")    "role" what it is ("player", "wingman", "cutscene", "wreck")
## Order: a test's forced model (--tsf=..., a debug scene's player "tsf": everyone, as before) > TSF_ASSIGN's "pilots" >
## "slots" > "flights" > "roles" > style_default (the SETTINGS pick, "f4" the Gekishin). TSF_ASSIGN (data/tsf_models.json)
## is empty for now: everyone flies the Gekishin. To give some pilots a better machine later, add e.g.
## {"flights": {"other": "s94"}} or {"pilots": {"KURENAI": "k89"}} (any MechModel.STYLES). CO-OP: the style is not sent
## on the wire; every machine works it out here from the same data, so key co-op puppets by slot / flight (RemotePilot
## passes its slot), not by anything only the host knows.
const TSF_ASSIGN := "res://data/tsf_models.json"
static var _assign = null


## Script time spent posing every model (microseconds, summed; main's --prof report reads and clears it).
static var prof_usec := 0
## Poses run (every model, summed; the FPS benchmark's "poses a frame": MODEL DETAIL's and the animation LOD's CPU,
## counted rather than timed, so a busy PC can't blur it): full (near: IK, plume clearance) and crude (far).
static var poses_full := 0
static var poses_crude := 0


const HIDDEN_HZ := 60.0
## Held: not posed at all, left as it last was (an A-10 standing still, unhurt: Allies MECH_HOLD_T; its rotaries are laid apart from the pose).
var pose_hold := false
var posed_t := 0.0  # s of full (near) poses run so far: Allies holds an A-10's pose only once it was really posed (_mech_tick)
## A scripted reach (A10Reload's drum change): each arm's palm (the torso's frame), its elbow's hint, and how much of the pose it takes.
var dance: RefCounted = null  # (TsfDance.Moves: this machine dancing, off the RADIO WHEEL)
var carry_pose: CarryPose = null  # THE SUPPORT CARRY: this machine carrying or carried (SupportCarry sets it; CarryPose, posed in _pose_tail)
var arm_ovr: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var arm_ovr_hint: Array[Vector3] = [Vector3.LEFT, Vector3.RIGHT]
var arm_ovr_w := PackedFloat32Array([0.0, 0.0])
## THE POD CARRY's pose (the Developer 2026-11-09: "free the hand up that will pick the pod up, do a basic pose for it"): the arm
## bent, the palm under the block out in front of the chest, by the same IK and override as any scripted reach (torso frame; the left's, x mirrored).
## "fit it in the hand better" (the sarcophagus shell): the forearm rolled palm up, the block's length along it, its foot out past the fingers.
## Measured off the shell and the hand: the palm bears on the keel's deepest point under the centre of mass; the belly rises from there
## to the rails at the foot, so the block tips CARRY_PITCH along the fingers and they lie along the rails.
const CARRY_PALM := Vector3(-3.7, 0.9, -3.3)
const CARRY_PALM_NOE := Vector3(-4.0, 2.4, -3.9)  # (in the attack glide the chest tips forward: the palm comes up so the block stays out of the thigh)
const CARRY_HINT := Vector3(-0.35, -1.0, 0.5)
const CARRY_IN := 0.35  # s to bring the arm in
const CARRY_SEAT := Vector3(0.0, -1.31, -0.15)  # the block's frame: the keel's deepest point, where the palm bears
const CARRY_HAND := Vector3(0.34, -0.3, -0.12)  # the forearm's frame from the wrist's point: the left palm's face (x mirrored for the right)
const CARRY_PITCH := 0.30  # rad: the belly's slope from the keel to the rails at the foot
var _carry := [false, false]
var _carry_busy := false
var _carry_arm := [false, false]  # (this arm's override is the carry's: it rolls the forearm palm up)
var _carry_pod: Array = [null, null]  # (the block in that hand: put on the palm after the pose, every frame)
var gun_dropped := [false, false]  # (THE POD CARRY: this hand's gun let go to free it: gone for the mission)
var _hidden_dt := 0.0

# --- Animation LOD (the Developer: other TSFs needn't be worked out where nobody sees them, and further
# off they can be simulated more crudely). By the machine's height on screen (ANIM_PX: full detail over
# the first, every 2nd frame over the second, every 4th over the third, every 8th below it; the far
# silhouette past lod_far isn't posed at all, as before), and not at all outside the camera's view.
# A model only skips while nothing reads its pose; anything that does (the guns' muzzles and bores, a
# part's place) catches it up first. --anim-lod=off: every machine posed every frame.
static var anim_lod := not "--anim-lod=off" in OS.get_cmdline_user_args()
const ANIM_PX := Vector3(110.0, 55.0, 26.0)  # on-screen height (px) for full / every 2nd / every 4th
## THE NEARER TIERS (the Developer 2026-12-14: "distance based animation fidelity", "you cant see much beyond 50 metres from the
## player really so cheapies could be gained"; the allied TSF profile: 15 AI machines in a fight 5.2 ms of posing a frame, over
## 80% of the poses on machines past 60 m): on-screen height (px) for every frame / every 2nd / every 3rd / every 4th (crude
## from there, as before), every 8th below. At 1440p: 62 m / 123 m / 200 m / 400 m (ANIM_PX's were 168 / 337 / 712 m).
## TSF ANIMATION RANGE (CPU) FAR (Game.GFX "tsfanim", set in main._apply_quality), or --anim-tiers=old: ANIM_PX's tiers.
const ANIM_TIERS: Array[float] = [300.0, 150.0, 92.0, 46.0]
## --anim-crude-from=<n> (tests): the crude pose from machines posed every nth frame (4: as it has been).
static var crude_from := int(Hitch._arg_f("--anim-crude-from=", 4.0))
## --pose-skip=<parts> (tests, a SUBTRACTIVE PROFILE, the picture wrong on purpose: docs/perf_audit.md 2026-12-14): machines past
## 20 m from the camera (every one but your own) pose without these parts, so `model` under --cpuprof-nosub shows what each
## costs with no timers in the way. hands | pintles | v3x | feet | ufx | units | arms | min (nothing past _motion), + between.
const SK_HANDS := 1
const SK_PINTLES := 2
const SK_V3X := 4
const SK_FEET := 8
const SK_UFX := 16
const SK_UNITS := 32
const SK_ARMS := 64
const SK_MIN := 128
static var pose_skip := _pose_skip_arg()


static func _pose_skip_arg() -> int:
	var names := {"hands": SK_HANDS, "pintles": SK_PINTLES, "v3x": SK_V3X, "feet": SK_FEET, "ufx": SK_UFX, "units": SK_UNITS, "arms": SK_ARMS, "min": SK_MIN}
	var bits := 0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--pose-skip="):
			for w in a.get_slice("=", 1).split("+"):
				bits |= int(names.get(w, 0))
	return bits
static var anim_tiers_old := "--anim-tiers=old" in OS.get_cmdline_user_args()
static var anim_px_k := 1.0  # (EFFECTS & ANIMATION (CPU): x ANIM_PX, higher: a far machine animated less often sooner)
## --anim-view=2560x1440 (tests): the view the animation LOD goes by. A headless run's is tiny: every machine is small on it,
## hardly any fully posed, and a benchmark there shows little of what posing costs in a window that size.
static var _anim_view := _anim_view_arg()


static func _anim_view_arg() -> Vector2:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--anim-view="):
			var p := a.get_slice("=", 1).split("x")
			return Vector2(float(p[0]), float(p[1]) if p.size() > 1 else float(p[0]) * 9.0 / 16.0)
	return Vector2.ZERO


const ANIM_OWED_MAX := 1.0  # s: the most time a catch-up steps the springs by
## --pose-census (a test flag; the 0.7.5 animation pass, 2026-12-14): every machine but a hidden one (yours from the seat),
## each frame, by how far it is from the camera: how often it's on screen there, posed (full / lite / crude), made to wait
## by the pose budget, caught up for a gameplay read, and (sampled every 20th frame) hidden behind the land or a building.
## POSECENSUS lines at the run's end (main_prof.gd _prof_summary).
static var census := "--pose-census" in OS.get_cmdline_user_args()
const CENSUS_BANDS := [60.0, 125.0, 200.0, 400.0, 700.0]
const CENSUS_NAMES := ["under 60 m", "60-125 m", "125-200 m", "200-400 m", "400-700 m", "over 700 m", "off screen", "far silhouette"]
static var _cs := {}  # band -> [machine-frames, full poses, lite, crude, budget waits, catch-ups, sight samples, of them hidden]
static var _cs_frames := 0
static var _cs_f := -1
var _anim_depth := 0.0
var _anim_px := 1e9  # its height on screen (px) as _anim_period last had it
var _fp: FarPose.State = null  # THE FAR POSE's state (far_pose.gd), once it has used it
var _cs_band := 6


func _cs_set(per: int, far: bool) -> void:
	_cs_band = 7 if far else 6
	if not far and per != 0:
		_cs_band = CENSUS_BANDS.size()
		for i in CENSUS_BANDS.size():
			if _anim_depth < float(CENSUS_BANDS[i]):
				_cs_band = i
				break
	var f := Engine.get_process_frames()
	if f != _cs_f:
		_cs_f = f
		_cs_frames += 1
	_cs_add(0)
	if _cs_band < 6 and (f + get_instance_id()) % 20 == 0:
		var cam := get_viewport().get_camera_3d()
		if cam != null:
			var eye: Vector3 = cam.global_position + Game.origin
			var at: Vector3 = global_position + Game.origin
			var side := (at - eye).cross(Vector3.UP).normalized() * 4.0
			_cs_add(6)
			if not Wingman._sight(eye, at + Vector3(0, 17.0, 0)) and not Wingman._sight(eye, at + Vector3(0, 10.0, 0) + side) and not Wingman._sight(eye, at + Vector3(0, 10.0, 0) - side):
				_cs_add(7)


func _cs_add(col: int) -> void:
	if not _cs.has(_cs_band):
		_cs[_cs_band] = [0, 0, 0, 0, 0, 0, 0, 0]
	_cs[_cs_band][col] += 1


static func census_report() -> void:
	TsfParts.report()  # (--tsf-parts)
	if not census or _cs_frames == 0:
		return
	var n := float(_cs_frames)
	print("POSECENSUS over %d frames, a frame: machines there | full poses | lite | crude | budget waits | catch-ups | hidden behind land or buildings" % _cs_frames)
	for b in CENSUS_NAMES.size():
		if _cs.has(b):
			var r: Array = _cs[b]
			print("POSECENSUS %-15s %6.2f | %5.2f | %5.2f | %5.2f | %5.2f | %5.2f | %s" % [CENSUS_NAMES[b], r[0] / n, r[1] / n, r[2] / n, r[3] / n, r[4] / n, r[5] / n,
				("%.0f%% of %d looks" % [100.0 * r[7] / r[6], r[6]]) if r[6] > 0 else "-"])
const ANIM_R := 13.0  # m: the bounding sphere round the machine's middle (its frustum test)
var _anim_owed := 0.0  # seconds since the last pose (while skipping)
## THE GUNS FROM THE TSF'S OWN HEAD (FpBody): this machine is the one the seat looks out of (Cockpit.body_show), its hands and gun
## pylons moved by the first-person offsets; per arm how far they're in (-1: straight to it) and what the hand last had.
var fp_body := false
var fp_body_w := PackedFloat32Array([-1.0, -1.0])
var fp_state: Array[String] = ["gun", "gun"]
var _poff_undo: Array = []  # PoseOffsets (a mod's pose fixes): [part, the game's transform] laid on at the last pose's end
var _poff_key := ""  # PoseOffsets: the loadout its parts were found for
var _poff_nodes := {}
var _anim_n := randi() % 8  # (the stagger: machines skip different frames)
var _crude := false  # this pose is a distant one: no foot IK on the ground, no plume clearance
## THE DISTANT POSE (the Developer 2026-12-14: "build the cheap pose"; docs/perf_audit.md, the subtractive profile): a machine
## posed every 2nd frame or less (past ANIM_TIERS[0] on screen: about 60 m at 1440p, TSF ANIMATION RANGE NEAR) keeps its
## legs, gait, body, arms, hands and jump units as ever, and leaves out what can't be made out there: the feet laid on the
## slope under them and the plumes swung clear of the legs (as _crude, from every 4th, already did), and the back guns'
## arms while they are still (deployed or stowed for LITE_STILL s, not firing, nothing drawn from or racked on them): those
## are laid again every LITE_PINT s, so their aim is never further behind. A gameplay read's pose (_catch_up) is a full one.
## --lite-pose=0: off (tests, before / after).
const LITE_STILL := 1.5
const LITE_PINT := 0.25
static var lite_pose := not ("--lite-pose=0" in OS.get_cmdline_user_args())
var _lite := false
## The feet not laid on the slope and the plumes not swung clear: the last regular pose's tier, kept through the _catch_up poses
## between. Those laid the feet and the next regular pose took them off again: a machine standing still on a slope with its guns
## read every tick jumped a knee 25-95 degrees several times a second (a player's report on 0.7.11, POTATO: "the jumping tsf leg
## syndrome"). Your own machine has its feet laid at every tier (from outside at POTATO it is posed every 3rd or 4th frame, close to).
var _plain := false
var _np_body = null  # (PoseNative: this machine's PoseBody in the native extension)
var _np_live := false  # (its leg state is the PoseBody's; the script's copies stale till PoseNative.pull)
var _np_tabs := [null, null]  # (PoseNative: its run / move tables' ids in the C++, walking and running)
var _np_rig := PackedFloat64Array()  # (PoseNative: this model's rig numbers for the native pose, once)
var _lite_still := 0.0  # s the back guns have been still
var _lite_gap := 0.0  # s since they were last laid
var _lite_ps := -1  # pintle_state and broken as they were then
var _lite_br := -1


## (the distant pose) May the back guns' arms be left as they were this pose?
func _pintles_quiet(delta: float) -> bool:
	var out := pintles_out and not fallen
	if pintle_hold >= 0.0 or pintle_deploy.y != 0.0 or pintle_deploy.x != (1.0 if out else 0.0) or pintle_state != _lite_ps or broken != _lite_br \
			or sword_held or sword2_held or _holster[0] >= 0.0 or _holster[1] >= 0.0 or not _pdebris.is_empty() \
			or _pflash[0] > 0.0 or _pflash[1] > 0.0 or _pkick[0] > 0.0 or _pkick[1] > 0.0:
		_lite_still = 0.0
		return false
	_lite_still += delta
	_lite_gap += delta
	return _lite_still > LITE_STILL and _lite_gap < LITE_PINT
static var _anim_frame := -1  # the frame and camera the numbers below are for (a preview viewport has its own)
static var _anim_cam: Camera3D
static var _anim_cam_inv := Transform3D()
static var _anim_tan := Vector2.ONE  # tan of the half field of view (horizontal, vertical)
static var _anim_focal := 600.0  # px per unit at 1 m


## Before the pose is read for gameplay (a muzzle, a bore, a part's place): posed now if it was skipping.
## (the perf pass 2026-11-04) gun: a gun's read (a muzzle, a bore, a port, the cannons' deploy). A machine the animation
## LOD isn't posing every frame (off screen, or small on it: every 2nd-8th) with catch_up_every > 1 (the AI wing's:
## Wingman) is caught up for those at most every catch_up_every physics ticks: between, they're read off a pose a tick
## or two old (its springs then stepped with all the time owed, as before). Firing, it was posed every tick it fired,
## the LOD undone (~0.1 ms a pose). What's drawn is never older than the LOD's own period. Posed every frame,
## catch_up_every 1 (the default), or any other read (the blade, a part's place): every read, as before.
var catch_up_every := 1
var _lod_skips := false  # (_process: the animation LOD isn't posing it every frame)
var _catch_frame := -1000


## Posture keyframes (degrees), blended by stance.
## Arm/leg z is the outward splay (mirrored per side); "unit" is the jump units' exhaust pitch in
## the model's frame (0 = straight back, 90 = straight down, >90 = firing forward).
const UNIT_PARK_V3 := 90.0  # V3's jump units parked (standing): their exhaust straight down
const POSE_UP := {"hip": 0.0, "torso": 0.0, "arm_r": Vector3(20, 0, 6), "fore_r": 65.0, "arm_l": Vector3(8, 0, 8), "fore_l": 25.0,
	"leg_l": Vector2(12, 0), "shin_l": -20.0, "foot_l": 8.0, "leg_r": Vector2(12, 0), "shin_r": -20.0, "foot_r": 8.0,
	"unit": 42.0, "rifle": Vector2(-4, 0)}
## ATTACK GLIDE (the NOE default, noe_pose "glide"): a ski-jumper lean, knees bent, legs trailing
## back and down under the body (one a little ahead of the other), the rifles tucked in at the chest
## (their muzzles still parallel along the aim: _pose_arms; the "rifle" key only shapes HAF),
## the units firing back along the flight line.
const POSE_GLIDE := {"hip": -40.0, "torso": -6.0, "arm_r": Vector3(25, 10, -14), "fore_r": 105.0, "arm_l": Vector3(30, 10, -20), "fore_l": 110.0,
	"leg_l": Vector2(8, 4), "shin_l": -26.0, "foot_l": -10.0, "leg_r": Vector2(20, 4), "shin_r": -40.0, "foot_r": -8.0,
	"unit": 26.0, "rifle": Vector2(-12, 26)}
## AGGRESSIVE DIVE flavour: going flat out in NOE it digs in deeper, tucked, legs further back.
const POSE_DIVE := {"hip": -50.0, "torso": -8.0, "arm_r": Vector3(30, 10, -14), "fore_r": 115.0, "arm_l": Vector3(35, 10, -20), "fore_l": 118.0,
	"leg_l": Vector2(-4, 3), "shin_l": -32.0, "foot_l": -35.0, "leg_r": Vector2(8, 3), "shin_r": -46.0, "foot_r": -30.0,
	"unit": 14.0, "rifle": Vector2(-18, 22)}
## HIGH ALTITUDE FLIGHT: lying flat out along the flight path, legs straight back and together,
## arms tucked with the rifle along the chest, the units firing straight back.
const POSE_HAF := {"hip": -82.0, "torso": -4.0, "arm_r": Vector3(12, 8, -10), "fore_r": 118.0, "arm_l": Vector3(14, 8, -12), "fore_l": 122.0,
	"leg_l": Vector2(-4, 2), "shin_l": -6.0, "foot_l": -88.0, "leg_r": Vector2(2, 2), "shin_r": -10.0, "foot_r": -85.0,
	"unit": 2.0, "rifle": Vector2(-22, 16)}
## FLARE / BRAKE flavour: slowing hard it tips back, one knee up, the other leg reaching down,
## arms out for balance, the units firing forward and down.
const POSE_FLARE := {"hip": 16.0, "torso": 4.0, "arm_r": Vector3(30, 0, 22), "fore_r": 55.0, "arm_l": Vector3(28, 0, 58), "fore_l": 35.0,
	"leg_l": Vector2(88, 6), "shin_l": -105.0, "foot_l": 15.0, "leg_r": Vector2(-6, 4), "shin_r": -14.0, "foot_r": 22.0,
	"unit": 128.0, "rifle": Vector2(-8, 0)}

# --- Cosmetic motion flavour -------------------------------------------------------------------
# Read purely from how the model itself moves (its own position and heading frame to frame):
# nothing here feeds back into flight, aim or the cockpit view.
## Springs are Vector2(value, rate). With auto_pose off they hold whatever is set (preview tools).
var auto_pose := true
var dive := Vector2.ZERO  # 0..1 dig in (NOE: toward the dive look; jump: a light lean into the push)
var flare := Vector2.ZERO  # 0..1 tip back and brake
var bank := Vector2.ZERO  # radians, rolled into the turn
const HOP_LEAN := 3.0  # degrees the hips lean into a sideways jump at most (was 9)
var swing := Vector2.ZERO  # legs swung outward in a turn (degrees), lagging the bank
var sway := Vector2.ZERO  # limbs lagging fore-aft acceleration (-1..1, negative while speeding up)
var bob := Vector2.ZERO  # crouch on landings and take-offs (0..1)
var surge := Vector2.ZERO  # extra flame on changes of thrust
var _vel := Vector3.ZERO  # smoothed velocity estimate
var _acc := Vector3.ZERO  # smoothed acceleration in the heading frame (x right, y up, z forward)
var _yaw_rate := 0.0
var _roll_rate := 0.0  # rad/s, + rolling left (the right side rising): V3's RCS jets (MechV3.pose_rcs)
var _prev_roll := 0.0
var _lacc := Vector3.ZERO  # smoothed change of _vloc (m/s2, heading frame): kicks and blasts, not a steady turn's pull
var _prev_vloc := Vector3.ZERO
var _prev_pos := Vector3.ZERO
var _prev_yaw := 0.0
var _have_prev := false
var _hist: Array = []  # recent Vector4(position, clock)
var _clock := 0.0
var _vel_fresh := true


## Pintle mounts move like machinery: a servo drives at a set speed, eases in and out and stops
## dead on the lock (the servo sound's clunk lands at the same moment), no spring, no bounce.
const PINTLE_TRAVEL := 0.72  # seconds, stowed <-> deployed


# Keyframes as flat float arrays (no dictionaries built per frame): the indices below.
const K_HIP := 0
const K_TORSO := 1
const K_ARM := [6, 2]  # per side (left, right): arm x, y, z
const K_FORE := [9, 5]
const K_LEG := [10, 14]  # leg x, z
const K_SHIN := [12, 16]
const K_FOOT := [13, 17]
const K_UNIT := 18
const K_RIFLE := 19  # x, y
const K_SIZE := 21
static var _k_up: PackedFloat32Array
static var _k_glide: PackedFloat32Array
static var _k_dive: PackedFloat32Array
static var _k_glide_base: PackedFloat32Array
static var _k_dive_base: PackedFloat32Array
static var _k_flare_base: PackedFloat32Array
static var _k_flare_ski: PackedFloat32Array
static var _k_flare_fp: PackedFloat32Array
static var _k_flare_ski_fp: PackedFloat32Array
## THE TSF'S OWN BODY (fp_body, the view from the machine's head): the flare without its tip back. Tipped 20 degrees back of
## upright, the chest's prow and hatch rose across the lower half of the view from the head (the Developer 2026-12-14, on the
## backward Alt burn: "Yes, fix it"). The legs, arms and units flare as ever; the cameras outside never see this one.
const FP_FLARE := {"hip": 0.0, "torso": 0.0}
static var _k_glide_ski: PackedFloat32Array
static var _k_dive_ski: PackedFloat32Array
static var _k_glide_skate: PackedFloat32Array
static var _k_dive_skate: PackedFloat32Array
## The NOE leg pose: "auto" (the default: the ski crouch low, the glide higher up: NOE_AUTO_LOW / HIGH), "glide" (the attack glide: legs trailing back and down, one ahead)
## "ski" (legs together like skis), "skate" (spread wide, knees bent, the outside leg
## pushing on turns, a speed-skater's stroke) or one of NOE_LEGS. --noepose=<name> overrides it. Read each frame: switching takes effect at once.
static var noe_pose := "auto"
static var _noe_arg := ""
## SKATE: the glide / dive legs spread wide (splay is the keyframe's leg z), knees well bent,
## the feet flat-ish and turned forward like blades.
## SKI: the legs locked together, slightly bent, the feet forward and a little down like skis;
## the flare swings them out in front, tips up.
const SKI_GLIDE := {"leg_l": Vector2(14, -2), "shin_l": -30.0, "foot_l": 40.0, "leg_r": Vector2(16, -2), "shin_r": -32.0, "foot_r": 40.0}
const SKI_DIVE := {"leg_l": Vector2(6, -2), "shin_l": -40.0, "foot_l": 58.0, "leg_r": Vector2(8, -2), "shin_r": -42.0, "foot_r": 58.0}
const SKI_FLARE := {"leg_l": Vector2(52, 2), "shin_l": -58.0, "foot_l": 4.0, "leg_r": Vector2(46, 2), "shin_r": -54.0, "foot_r": 6.0}
const SKATE_GLIDE := {"leg_l": Vector2(12, 24), "shin_l": -48.0, "foot_l": 38.0, "leg_r": Vector2(12, 24), "shin_r": -48.0, "foot_r": 38.0}
const SKATE_DIVE := {"leg_l": Vector2(4, 20), "shin_l": -56.0, "foot_l": 50.0, "leg_r": Vector2(4, 20), "shin_r": -56.0, "foot_r": 50.0}
## More NOE leg poses to try (the Developer 2026-10-15, art-inbox/NOE-poses.png: the legs under the
## body, not trailing): [glide, dive] leg overrides. The body is pitched ~40-50 deg forward (POSE_GLIDE /
## DIVE "hip"), so a leg x of ~40 hangs the thigh straight down and more brings the knee forward.
##   hang:   thighs near straight down, a little knee bend, feet under (the sketch's lower one)
##   crouch: the ski crouch: knees forward under the chest, shins swept back, feet tucked (the upper one)
##   deep:   a deeper crouch: knees up, shins near level behind
##   tuck:   knees pulled up to the chest, a ball
##   stagger: one leg in the crouch, the other hanging (a skier's stance, one ahead)
const NOE_LEGS := {
	"hang": [{"leg_l": Vector2(42, 3), "shin_l": -30.0, "foot_l": 18.0, "leg_r": Vector2(46, 3), "shin_r": -34.0, "foot_r": 20.0},
		{"leg_l": Vector2(48, 3), "shin_l": -34.0, "foot_l": 22.0, "leg_r": Vector2(52, 3), "shin_r": -38.0, "foot_r": 24.0}],
	"crouch": [{"leg_l": Vector2(70, 3), "shin_l": -105.0, "foot_l": 40.0, "leg_r": Vector2(74, 3), "shin_r": -110.0, "foot_r": 42.0},
		{"leg_l": Vector2(76, 3), "shin_l": -112.0, "foot_l": 44.0, "leg_r": Vector2(80, 3), "shin_r": -116.0, "foot_r": 46.0}],
	"deep": [{"leg_l": Vector2(92, 4), "shin_l": -135.0, "foot_l": 52.0, "leg_r": Vector2(96, 4), "shin_r": -138.0, "foot_r": 54.0},
		{"leg_l": Vector2(98, 4), "shin_l": -140.0, "foot_l": 56.0, "leg_r": Vector2(102, 4), "shin_r": -142.0, "foot_r": 58.0}],
	"tuck": [{"leg_l": Vector2(112, 6), "shin_l": -150.0, "foot_l": 40.0, "leg_r": Vector2(116, 6), "shin_r": -150.0, "foot_r": 40.0},
		{"leg_l": Vector2(116, 6), "shin_l": -152.0, "foot_l": 42.0, "leg_r": Vector2(120, 6), "shin_r": -152.0, "foot_r": 42.0}],
	"stagger": [{"leg_l": Vector2(40, 3), "shin_l": -28.0, "foot_l": 16.0, "leg_r": Vector2(76, 3), "shin_r": -112.0, "foot_r": 44.0},
		{"leg_l": Vector2(46, 3), "shin_l": -32.0, "foot_l": 20.0, "leg_r": Vector2(82, 3), "shin_r": -118.0, "foot_r": 46.0}],
}
const NOE_POSES := ["auto", "glide", "ski", "skate", "hang", "crouch", "deep", "tuck", "stagger"]
## "auto" (the default, the Developer 2026-10-15): the ski crouch skimming the surface, the glide higher
## up: full crouch under NOE_AUTO_LOW m above the ground, full glide over NOE_AUTO_HIGH, blended between.
const NOE_AUTO_LOW := 8.0
const NOE_AUTO_HIGH := 28.0
var _noe_low := 1.0  # (auto: this machine's crouch weight, eased)
var _levi_w := 0.0  # (NOE's twin-blade spin: its legs tucked and the lean, eased)
const LEVI_LEAN := 0.6
var _kg_auto := PackedFloat32Array()
var _kd_auto := PackedFloat32Array()
static var _k_noe_var := {}  # pose -> [glide, dive] packed
static var _k_flare: PackedFloat32Array
static var _k_haf: PackedFloat32Array
var _pb := PackedFloat32Array()  # this frame's blended keyframe


# --- Jump mode on the legs and in the air (set by whoever drives the model) ---------------------
## On the legs (false: in the air, off a leg jump or on the jump units).
var grounded := true
## Airborne off the legs alone (a Space tap's jump or a hop: PilotMech._leg_air, the units not lit): the
## plumes stay out, so no flames and no ground wash (GroundWash reads _flame_k) until a second press lights them.
var legs_air := false
## 0..1 the legs winding up for a jump: the hop's and the Space jump's crouch.
var crouch := 0.0
## The vertical hard dash under way (the Developer 2026-11-21: "when alt boosting up (space) give it a slight crouch legged posture,
## and when retro down (alt c) give it a slight splayed leg / braced leg type pose"): +1 up (VDASH_UP), -1 down (VDASH_DOWN), 0 none.
var vdash := 0.0
var _vdash_s := 0.0  # (eased)
## Up: a slight crouch, knees drawn up under the hull as it springs. Down (the retro): legs splayed and near straight,
## soles level, braced for what's below. (world thigh pitch, knee, world foot pitch, splay out: degrees); _W how far onto
## it; VDASH_EASE per s in and out.
const VDASH_UP := Vector4(38.0, -64.0, -22.0, 7.0)
const VDASH_DOWN := Vector4(10.0, -20.0, -4.0, 19.0)
const VDASH_UP_W := 0.75
const VDASH_DOWN_W := 0.8
const VDASH_EASE := 5.0
## Where the pilot aims relative to the hull: (pitch, yaw) radians, positive yaw to the left.
## The rifle arms track it; the head and chest follow a little.
var aim := Vector2.ZERO
## 0..1: the arms up on the aim even in the NOE glide (an AI wingman with a target sets it; a
## rifle round going out raises them for FIRE_HOLD s anyway), so the rifles point where they shoot.
var arms_up := 0.0
var _arms_k := 0.0
var _fire_hold := 0.0
## ONE-HANDED FIRING STANCES (the Developer 2026-10-18: "slight firing stances when someone is firing one handed, so if LMB
## shooting they have a slight left foot, gun slightly held out posture, and same for right. If firing both guns then it's
## how it is currently"): each gun's own recent fire; onehand[i] eases to 1 while only gun i fires: that arm reaches out
## further along the aim (ONEHAND_REACH), the chest blades so its shoulder leads (ONEHAND_TWIST) and, standing, that foot
## steps forward and the other back (ONEHAND_STEP). Both firing, or neither: as before.
var _fire_side := PackedFloat32Array([0.0, 0.0])
var onehand := PackedFloat32Array([0.0, 0.0])
const ONEHAND_REACH := 0.55
## HIP FIRE (the Developer 2026-11-10): one-handed machine guns fired from the hip (_pose_arms): the upper arm's reach along the
## aim (0.55 shouldered), more of it when it's the one gun firing, and how far out from the body the elbow rides.
const HIP_FIRE := true
const HIP_FIRE_REACH := 0.12
const HIP_FIRE_REACH_ONE := 0.12
const HIP_FIRE_TUCK := 0.05
const ONEHAND_TWIST := 11.0
const ONEHAND_STEP := 9.0
const FIRE_HOLD := 0.7
var _air := 0.0  # 0 on the legs .. 1 in the air (eased)
var _jet := 0.0  # in the air: 0 a leg jump (ballistic) .. 1 hanging on the jump units
var _t_air := 9.0  # since leaving the ground
var _t_land := 9.0  # since touching down
var _land_amt := 0.0  # how hard that touchdown was (0..1): the squash
## A DANGEROUSLY hard landing (the Developer 2026-10-15: a cue you came down too hard): past HARD_LAND_V
## m/s down (PilotMech.LAND_SAFE, where the legs start taking damage) the knees buckle right down, the hull
## pitches over and the left hand is thrown down to the ground to catch it, held a moment, then a slow
## recovery (_hard_env over HARD_LAND_T s); _hard_k: how hard (0..1, to HARD_LAND_FULL m/s).
const HARD_LAND_V := 17.0
const HARD_LAND_FULL := 45.0
const HARD_LAND_T := 2.2
const HARD_LAND_LEAN := 26.0  # degrees the hull goes over at the worst
const HARD_LAND_HAND := Vector3(-1.6, -6.5, -3.4)  # (torso frame) the left palm reaching for the ground ahead
var _hard_k := 0.0
var _hard_env := 0.0
var _was_grounded := true
var _crouch_s := 0.0
var _amp := 0.0  # gait size from ground speed, 0..1
var _run := 0.0  # 0 walk .. 1 run (ground speed)
var _bound := 0.0  # skimming on boost: long bounding strides with a float between them
## Skimming the ground on boost (on the legs, the units lit): the legs hang off the units like
## in a hover, no stride (0..1, eased).
var _skim := 0.0
## THE BOOST SPRINT'S LEGS (the Developer 2026-11-08: "when the TSF is surface boost sprinting, dont have the legs trail backwards,
## just keep them stiff and in position"): while skimming the legs blend to this instead of the hanging pendulums: [thigh
## from plumb (degrees, + forward), knee (- bent), foot pitch in the world (+ toe up), splay out]. Near straight under the
## hips, feet level just over the ground. (2026-11-08 round 2, the Developer: "a more bent knee ready to land on legs type leg
## position, one leg slightly forward": knees well bent, braced; SKIM_LEAD the left leg's thigh ahead, the right's behind.)
const SKIM_STIFF := Vector4(27.0, -50.0, 12.0, 6.0)  # (round 5, the Developer 2026-11-17: feet "a bit more flat footed ready for a landing": foot 4 -> 12)  # (round 3: "bent a little more with legs raised up a little bit more clearance")
const SKIM_LEAD := Vector2(19.0, -5.0)  # (round 5: the leading leg "forward a little bit more": 12 -> 19)
## (round 4, the Developer: "try your suggestions re lean and bob to sell the forward / fastness") the hull leant forward
## SKIM_LEAN degrees and bobbing on the jets: SKIM_BOB [metres, radians a second].
const SKIM_LEAN := 14.0
const SKIM_BOB := Vector2(0.35, 7.0)
## (round 5, the Developer: "have the mechs legs move slightly in their set positions in response to movement so they arent
## perfectly static whilst boosting") each leg on its own soft spring round the braced pose (_sk_th, _sk_kn: degrees, rate):
## speeding up rocks them back a little, braking forward, a jolt up or down flexes the knees, the knees give with the bob,
## a slow restless drift; SKIM_JIG caps them [thigh, knee degrees].
var _sk_th: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]
var _sk_kn: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]
## THE SURFACE SKATE's give (the Developer 2026-11-20: "they can still move slightly in response to direction changes rather
## than being so perfectly stiff and rigid, no floppy knees but just a bit more responsive"): small springs on the
## machine's acceleration added to the stiff skate stance: x thigh, y knee, z splay (degrees); SKATE_GIVE their limits.
var _sa_th: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]
var _sa_kn: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]
var _sa_lat: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]
const SKATE_GIVE := Vector3(11.0, 9.0, 7.0)
const SKIM_JIG := Vector2(9.0, 12.0)
const SKIM_LIFT := 1.4  # m the hull rides higher skimming: the folded legs' feet clear of the ground (round 3)
## THE DYNAMIC BOOST POSES (--dynpose mock-up, DynPose): its springs (value, rate) by channel, their targets, the Alt dash's state.
var _dp: Array[Vector2] = []
var _dp_tgt := PackedFloat32Array()
var _dp_burn := false
var _dp_dir := Vector2.UP
var _dp_t := 0.0
var _dp_var := 0
var _dp_last := {}
## On the units (hovering, dashing, skimming) the legs hang and swing like pendulums: per leg
## springs (value, rate) for the thigh swing, the sideways swing and the knee, degrees, driven
## by the body's acceleration (speeding up swings them back, braking forward, strafing aside).
var _pend_thigh: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]
var _pend_lat: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]
var _pend_knee: Array[Vector2] = [Vector2(-24, 0), Vector2(-24, 0)]
## THE CLIMB'S HANG (the Developer 2026-10-24, trailer v9 at 1:48: "jetting straight up ... the legs always curl behind
## slightly, meaning they would be getting blasted by the jump drives' exhaust. If it's just going straight up, the legs
## should retain a more neutral posture"): 0..1, how much the machine is going straight up on the units: the commanded
## thrust mostly vertical (thrust_dir) or the hull rising (_vloc.y), with little speed over the ground (CLIMB_SLOW).
## The hanging legs' springs then pull to CLIMB_THIGH / CLIMB_KNEE (near straight, a slight knee bend, the feet under the
## hips, clear of the plumes) instead of the trailing hover hang; fast forward flight and NOE keep their swept legs.
## Eased (CLIMB_RATE a second). Shared model code: the player, the wing and remote machines alike.
var _climb_k := 0.0
const CLIMB_THIGH := 12.0
const CLIMB_KNEE := -13.0
const CLIMB_SLOW := Vector2(10.0, 32.0)  # m/s over the ground: all of it below x, none above y
const CLIMB_RATE := 1.6
## LOW OVER THE GROUND (the Developer 2026-11-01: thrusting forward in jump mode low down, "the legs want to be ready to
## brace for landing ... they can swing behind a bit if you are higher off the ground"): 0..1, eased like NOE's auto pose:
## all of it under JUMP_LOW.x m above the ground, none over JUMP_LOW.y. Low, the hanging legs' trail (speeding up, held
## speed) is cut to JUMP_LOW_TRAIL of itself and they hang a little forward, knees bent (JUMP_BRACE: thigh, knee);
## braking's swing forward, the sideways swing and the climb's hang are unchanged.
var _jump_low := 1.0
const JUMP_LOW := Vector2(6.0, 25.0)
const JUMP_LOW_TRAIL := 0.3
const JUMP_BRACE := Vector2(8.0, -10.0)
## RIGHT AT THE DECK (the Developer 2026-11-01: "if it's right at ground level the feet need to be already in position to
## brace for a land/slide"): 0..1, all of it under JUMP_GROUND.x m, none over JUMP_GROUND.y, eased quicker; there no
## trail at all, the feet brought under the hips, knees bent (GROUND_BRACE: thigh, knee, on top of JUMP_BRACE) and the
## soles near level (GROUND_SOLE degrees up from the hang's toes-down) to take the ground or slide.
var _jump_ground := 1.0
const JUMP_GROUND := Vector2(1.5, 5.0)
const GROUND_BRACE := Vector2(10.0, -22.0)
const GROUND_SOLE := 30.0
## THE BRACED STANCE LOW DOWN (the Developer 2026-11-17: "the legs currently just hang dangling, when its relatively low altitude or
## surface skating, can the legs have a more braced position e.g. one leg in front of the other slightly, ready to land on their
## feet"): under JUMP_LOW, on top of JUMP_BRACE, the left leg reaches a little forward and the right sits back, both knees bent
## (BRACE_STAGGER: front thigh, front knee, back thigh, back knee, degrees), the soles brought LOW_SOLE nearer level and the hang's
## bob mostly stilled.
const BRACE_STAGGER := Vector4(12.0, -12.0, -12.0, -26.0)
const LOW_SOLE := 18.0
## THE SURFACE SKATE (the Developer 2026-11-18: "the right leg still kicks back during surface jump mode, it should be slightly
## bent but foot down near the ground parallel, whilst the other lead leg should be more forward knee bent slightly and again
## foot parallel ... it can relax the higher up player goes"): low in jump mode the legs are held in this stance instead of the
## hanging pendulums, all of it under JUMP_LOW.x m, eased out by JUMP_LOW.y (the hang above, as before); going straight up
## keeps the climb's hang. [thigh from plumb (degrees, + forward), knee (- bent), foot pitch in the world (+ toe up)]:
## SKATE_LEAD the left leg, SKATE_BACK the right, near under the hips, its foot the lower.
const SKATE_LEAD := Vector3(30.0, -20.0, 8.0)
const SKATE_BACK := Vector3(4.0, -22.0, 8.0)
## THE GROUND SKATE (the Developer 2026-12-17; scripts/ground_skate.gd has all of it): its weight (_gsk_w eased on, _gsk_now what the
## pose uses), the way it's going (right, ahead), the lunge's turn from dead ahead (degrees), which leg leads (-1 left, 1 right:
## _gsk_lead, and _gsk_ph on its way there), the push (g, a spring), the height over the ground.
var _gsk_w := 0.0
var _gsk_now := 0.0
var _gsk_dir := Vector2(0, 1)
var _gsk_axis := 0.0
var _gsk_lead := -1.0
var _gsk_ph := -1.0
var _gsk_push := Vector2.ZERO
var _gsk_agl := 0.0
var _gsk_fresh := true
var _gdir := Vector2(0, 1)  # gait direction in the hull frame: x right, y forward (unit)
## THE STRAFE RUN (the Developer 2026-10-18: "proper blended sideways run animations rather than the side step ... like
## Fallout 4"): running, the lower body turns toward the way of travel (_leg_yaw, degrees + to the right, up to
## STRAFE_HIPS_MAX; a backwards diagonal turns the other way and runs backwards) and the legs run in the hips' own frame
## (_gdir_leg, the travel as the turned hips see it); the chest twists back the same, so it faces and aims ahead. Walking
## keeps the side-step; the two blend with the run (STRAFE_RUN_BLEND).
var _leg_yaw := 0.0
## (the Developer 2026-10-19: "in non-walk mode ... it always just tries to use the run": out of walk mode (Caps Lock
## off) the hips turn to the travel from the first step, not only once at a run; walk mode keeps the side-step.
## MechModel.run_mode, set from the pilot's walk toggle; machines without one (the wing, puppets) as before.)
var run_mode := false
## THE LANDING SLIDE (the Developer 2026-10-19: "if you land at high speed at a jet boost, the legs go crazy ... add a
## slide effect so instead of bicycling the legs, you just slide until you reach around 90 km/h"): sliding (the pilot
## skidding off a landing faster than a run, PilotMech.skidding) the legs stop striding: the feet set apart, braced,
## the knees bent (SLIDE_CROUCH), the hull leaning back into it (SLIDE_LEAN); the gait picks up again below the run.
var sliding := false
var _slide := 0.0
const SLIDE_CROUCH := 0.55
const SLIDE_LEAN := 9.0
var _gdir_leg := Vector2(0, 1)
const STRAFE_HIPS_MAX := 60.0
const STRAFE_BACK := Vector2(100.0, 120.0)  # (degrees off ahead: a rig with its own moves turns to run backwards past .y, back past .x)
var _strafe_back := false
const STRAFE_RUN_BLEND := Vector2(0.15, 0.7)
var _vloc := Vector3.ZERO  # smoothed velocity in the heading frame (x right, y up, z forward)
var _aim_p := Vector2.ZERO  # aim springs (value, rate), radians
var _aim_y := Vector2.ZERO
var _hip_y := HIP_HEIGHT
## The walk as felt in the cockpit (the Developer 2026-10-17: sell walking, not hovering): the hips' rise and
## fall about their running mean (m), their sway (m, + right) and a count of footfalls (each leg's heel strike).
## Cockpit reads them for its bob and its footfall thud.
var walk_bob := 0.0
var walk_sway := 0.0
var footfalls := 0
var _hip_base := HIP_HEIGHT
var _last_gp := PackedFloat32Array([0.0, 0.0])
## (the Developer 2026-10-17: "the walking backwards walk and run animation is still the forward version") Moving
## backwards, the planted gait plays its cycle in reverse: the foot reaches back, lands toe first and rolls flat,
## the planted foot runs forward under the hips, the heel the last off. Flips with the way of travel (a little
## hysteresis), _motion.
var _gback := false
var _hover_t := 0.0
## The jump units' flames: 0 on the legs walking or standing (units idle, no flame: a visual cue
## that you're on your feet), 1 airborne or skimming on boost. Eased.
var _flame_k := 1.0
## The jump units cut (PilotMech.units_cut, C C): dead, nothing out of them at all until relit.
var units_dead := false

# Legs, metres: hip joint to knee, knee to ankle, ankle to sole; the sole runs from 2.6 ahead of
# the ankle to 1.4 behind it.
const THIGH_L := 4.4
const SHIN_L := 4.6
const ANKLE_H := 1.2
const HIP_JOINT := 0.3  # the hip joints sit this far below the hips node

## The skeleton (the Raijin's: v1, v2 and t89): each joint's place in its parent's frame (x mirrored per
## side), the limb lengths and the foot. A style with joints of its own has its rig in RIGS (only "t89n":
## MechT89N.J, its own design).
## Keys: hip_height (the hips node over the soles at rest), torso (the waist joint, hips frame), head and
## arm (torso frame), elbow (arm frame), grip (forearm frame: the rifle node), leg (the hip joint, hips
## frame; -y is HIP_JOINT), thigh_l / shin_l / ankle_h (hip joint to knee, knee to ankle, ankle to sole),
## toe / heel (the sole ahead of / behind the ankle), unit (the jump units, hips frame), back_fin (torso
## frame), and optionally pintle (PINTLE_MOUNT), hatch (HATCH_HINGE), cockpit (the cockpit block, its
## lift and the bay behind the hatch moved by this much), rack (the hip racks: x scale, y and z offsets) and
## splay (degrees each leg always stands out at the hip: wide feet that would touch).
const RIG := {"hip_height": HIP_HEIGHT, "torso": Vector3(0, 0.6, 0), "head": Vector3(0, 5.05, -0.35),
	"arm": Vector3(3.0, 3.9, 0), "elbow": Vector3(0, -3.4, 0), "grip": Vector3(0, -3.3, 0), "leg": Vector3(1.4, -HIP_JOINT, 0),
	"thigh_l": THIGH_L, "shin_l": SHIN_L, "ankle_h": ANKLE_H, "toe": 1.4, "heel": 2.6,
	"unit": Vector3(2.2, 0.5, 1.8), "back_fin": Vector3(1.3, 4.0, 2.4)}
const RIGS := {"t89n": RIG_T89N, "a10": RIG_A10, "a10k": RIG_A10K, "f4": RIG_F4, "j16": RIG_J16, "f16": RIG_F16, "f15": RIG_F15, "t94": RIG_T94}
## EXcaliburK117's F-15 (free with credit, CREDITS.txt; the Developer 2026-12-03: "prepare the F15 for entering in game", "keep his
## legs", "test machine / selectable by players from the hangar for now"): THE TYPE-89 / F-15J KAGEROU, from his own work file
## (tools/blender/f15_prep.py, then f4_excalibur_rig.py MODELS "f15" and f4_game_export.py as his others). The F-4's bones and gait,
## its legs as he modelled them (no stretch), its own joints as the exporter prints them and its own Blender tables (assets/tsf/f15:
## the Developer, "saved as its own variants as they will need slight tweaks probably"). The F-4's Jian pylons on its back as the
## F-16's (jian_shift, jian_modes). No cockpit access cut yet (the hatch, the lift and the eject door are the base rig's).
# (2026-12-03, the Developer: the F-4 is meant to be 17.1 m, the F-15 18 m, "use ratio": the model 6.3% bigger, f15_prep.py SCALE; it
# stands 17.6 m by the F-4's 16.7 m. Every measure here is that model's. Its jump unit engine by the lore: FE100-FHI-200.)
const RIG_F15 := {"hip_height": 10.96, "torso": Vector3(0, 2.115, -0.355), "head": Vector3(0, 3.636, 0.015),
	"wall_sole": Vector2(2.484, 1.966), "wall_hip": Vector3(5.15, 2.45, 2.60), "wall_back_drop": Vector2(6.95, 7.8),
	"arm": Vector3(2.988, 3.318, 0.231), "elbow": Vector3(0, -2.538, 0), "grip": Vector3(0, -3.269, 0), "leg": Vector3(1.701, 0, 0),
	"thigh_l": 3.724, "shin_l": 5.469, "ankle_h": 1.931, "foot_fix": Vector2(5.1, 0.26), "toe": 1.892, "heel": 2.689, "splay": 8.0, "slide_crouch": 0.85,
	"unit": Vector3(2.922, 0.087, 3.512), "unit_nozzle": Vector3(0, 0.879, 1.26), "plume": Vector2(1.17, 0.45),  # (the nozzle: the slot between the unit's flaps, on its floor; its plume that slot's shape, wide and flat: the Developer 2026-12-03)
	 "unit_arm": Vector3(1.919, 1.31, 2.654),  # (its ball brought out onto the rear hip plate's face: f15_prep.py BALL_OUT)
	"unit_side_swing": 75.0, "retro_back": true, "retro_flat": 0.5, "retro_low": -85.0, "back_fin": Vector3(1.3, 4.0, 2.4),
	"run_anim": "res://assets/tsf/f15/f15_run_nonmincing_longerstride.json",
	"move_anims": {"side_walk": "res://assets/tsf/f15/f15_side_walk.json", "side_run": "res://assets/tsf/f15/f15_side_run.json",
		"back_walk": "res://assets/tsf/f15/f15_back_walk.json", "back_run": "res://assets/tsf/f15/f15_back_run.json",
		"turn": "res://assets/tsf/f15/f15_turn.json"}, "strafe_hips_max": 70.0, "walk_still": true, "unit_stand_tilt": -29.0,
	# (its long units swing less with the stride than the F-4's 12 / 9 degrees, the Developer 2026-12-03: "id make the jump units
	# waggle less during walk"; "knee_guard": how much the knee guard stays with the thigh, MechV3.kguard_k)
	"unit_swing": Vector2(5.0, 3.5), "knee_guard": 0.5, "knee_guard_pivot": Vector3(-0.397, -0.848, -1.121),  # (half follow, the Developer 2026-12-03: "try half follow")
	# (the Developer 2026-12-05: "the f15 needs a cockpit opening animation now. Im thinking it slides out on rails as per nemos model":
	# the chest's prow slides straight out 1.5 m on Giovanni Rossi's rails (tools/blender/f4_game_export.py F15_ACCESS, parts hatch /
	# hrail), his cabin in the room behind it on the block ("cockpit": the block shut at the cabin's middle; it stays, "block_out" the
	# same; "block_boxes" false: no stand-in boxes). The pole beside the chest as the F-16's; the kneel first, then the slide)
	"cockpit": Vector3(0, -0.55, -0.49), "block_out": Vector3(0, 2.45, -0.79), "block_drop": 0.0, "block_screen": false, "block_boxes": false,
	"hatch_flanks": true,  # (false: the strips beside the prow stay on the chest, the first version)
	"hatch": Vector3(0, 2.4, -1.6), "hatch_slide": Vector3(0, 0, -1.5), "hatch_deg": 0.0, "hatch_time": 5.0,
	"hatch_beats": [Vector2(0.0, 0.05), Vector2(0.05, 0.8), Vector2(0.8, 0.81), Vector2(0.8, 0.81)],
	"rail_stages": true, "ladder": Vector3(-1.5, 1.8, -1.1), "ladder_on": "hrail", "pole_bracket": Vector3(0.85, 0.0, 0.0), "ladder_secs": 22, "ladder_len": 0.75, "pole_step": 0.05, "pole_stand": 0.04, "pole_clear": 0.04, "entry_sill": 1.85,  # (the Developer 2026-12-05: under the opening's left side, on an arm from the rail (down the middle it went through the groin: "change ladder somewhere better"), clear of the hips, legs and guns; drawn in its foot 0.75 m under the sill: up and in)  # (the Developer 2026-12-05: on the rails, out with the cockpit, beside the gap; drawn in, its foot at the cabin floor, so the step in is level, not "a large vertical jump")
	"ladder_style": "pole", "board_kneel": 0.0,  # (the Developer 2026-12-05 "do it standing instead": no kneel, the pole the whole height; kneel_r / kneel_l kept for a kneel later)
	"kneel_r": Vector2(2.83, 2.91), "kneel_l": Vector2(-6.12, 3.13),  # (the Developer 2026-12-05 "one kneeling pose but not both kneeling": its shins are long, so the hips go lower, the left knee onto the ground under them, the right shin upright; "half buried in the ground?": the knee joint 1.1 m up, its shin armour resting on the ground, not through it)
	"door": Vector3(0, 1.91, 2.76),
	"jian_shift": Vector3(0, -1.28, -1.44), "jian_modes": {"fwd": Vector3(-0.78, 0, 0), "over": Vector3(-0.75, 0.33, 0.7)}}
## EXcaliburK117's Type-94 Shiranui (his WIP, released CC-BY 4.0, CREDITS.txt; the Developer 2026-12-12: "can you find the shiranui
## model excalibur did and put it in game"): tools/blender/t94_prep.py, then f4_excalibur_rig.py MODELS "t94" and f4_game_export.py as
## his others; its own joints and Blender tables (assets/tsf/t94). 6% bigger than he modelled it, its head and shoulders a metre or so
## over the F-15's (the Developer, the same day: "shiranui should wind up taller than the f15 by a metre"; t94_prep.py SCALE).
## (The old home-made Shiranui is "s94".) No cockpit access cut yet (the hatch, the lift and the eject door are the base rig's).
const RIG_T94 := {"hip_height": 11.429, "torso": Vector3(0, 2.046, 0.06), "head": Vector3(0, 4.035, -0.401),
	"wall_sole": Vector2(2.970, 2.024), "wall_hip": Vector3(5.55, 3.25, 2.60), "wall_back_drop": Vector2(7.4, 8.15),
	"arm": Vector3(3.032, 4.07, 0.247), "elbow": Vector3(0, -2.619, 0), "grip": Vector3(0, -3.515, 0), "leg": Vector3(1.791, 0, 0),
	"thigh_l": 3.602, "shin_l": 5.923, "ankle_h": 2.027, "toe": 1.93, "heel": 3.36, "splay": 8.0, "slide_crouch": 0.85,
	"unit": Vector3(3.529, 0.448, 3.46), "unit_nozzle": Vector3(0, 0.845, 1.964), "plume": Vector2(1.17, 0.45),  # (as the F-15's: the slot between the unit's flaps, the flame on its floor)
	"unit_arm": Vector3(1.611, 1.656, 2.791),
	"unit_side_swing": 75.0, "retro_back": true, "retro_flat": 0.5, "retro_low": -85.0, "back_fin": Vector3(1.3, 4.0, 2.4),
	"run_anim": "res://assets/tsf/t94/t94_run_nonmincing_longerstride.json",
	"move_anims": {"side_walk": "res://assets/tsf/t94/t94_side_walk.json", "side_run": "res://assets/tsf/t94/t94_side_run.json",
		"back_walk": "res://assets/tsf/t94/t94_back_walk.json", "back_run": "res://assets/tsf/t94/t94_back_run.json",
		"turn": "res://assets/tsf/t94/t94_turn.json"}, "strafe_hips_max": 70.0, "walk_still": true, "unit_stand_tilt": -18.2,  # (as he hung them: 18.2 degrees back off straight down)
	"unit_swing": Vector2(5.0, 3.5), "knee_guard": 0.5,  # (its knee piece, a link between the thigh's end and the shin's top, turns half as far as the knee)
	"jian_shift": Vector3(-0.15, -0.9, -1.25), "jian_modes": {"fwd": Vector3(-0.78, 0, 0), "over": Vector3(-0.75, 0.33, 0.7)}}
## EXcaliburK117's F-16 (his WIP; free with credit, CREDITS.txt; the Developer 2026-11-11: "Import the F16"): as RIG_J16, the F-4's bones
## and gait, its own joints and tables (its feet brought in to its narrower hips, its stride 8% shorter for its shorter legs:
## tools/blender/f4_excalibur_rig.py MODELS "f16"). Debug scene only ("tsf": "f16").
const RIG_F16 := {"hip_height": 10.016, "torso": Vector3(0, 0.341, -0.071), "head": Vector3(0, 4.938, -0.13),
	"arm": Vector3(2.811, 4.59, 0.186), "elbow": Vector3(0, -2.368, 0), "grip": Vector3(0, -2.512, 0), "leg": Vector3(1.123, 0, 0),
	"thigh_l": 3.341, "shin_l": 5.275, "ankle_h": 1.783, "toe": 1.6, "heel": 2.54, "splay": 8.0,
	"unit": Vector3(3.156, 1.042, 2.469), "unit_nozzle": Vector3(0, 1.1, 5.236), "unit_arm": Vector3(1.857, 0.863, 2.482),
	"unit_side_swing": 75.0, "retro_back": true, "retro_flat": 0.5, "retro_low": -85.0, "back_fin": Vector3(1.3, 4.0, 2.4),
	"run_anim": "res://assets/tsf/f16/f16_run_nonmincing_longerstride.json",
	"move_anims": {"side_walk": "res://assets/tsf/f16/f16_side_walk.json", "side_run": "res://assets/tsf/f16/f16_side_run.json",
		"back_walk": "res://assets/tsf/f16/f16_back_walk.json", "back_run": "res://assets/tsf/f16/f16_back_run.json",
		"turn": "res://assets/tsf/f16/f16_turn.json"}, "strafe_hips_max": 70.0, "walk_still": true, "unit_stand_tilt": -29.0, "unit_swing": Vector2(12.0, 9.0),
	# (its cockpit access, the Developer 2026-11-11: "can you add a boarding at front and rear eject for the F16"; f4_game_export.py
	# F16_ACCESS: the chest's nose ahead of its black seam slides forward on its rails ("have that panel ... slide out forward on rails
	# by a few inches"), no hinge; the block stays in ("the cockpit block, its too big and clips through": "block_out" its shut place);
	# a telescoping pole beside the gap instead of the lift ("not a full elevator"; "not a literal ladder, I meant like a telescoping
	# pole that goes down, you step onto a step at the base, and it comes back up": "ladder" its head, torso frame, "ladder_style"
	# "pole"); the back's
	# lower middle is the eject door, the block's middle on its line. "board_kneel": down on one knee before the nose opens, up again
	# once it's shut ("add a kneeling pose for the boarding"))
	"hatch": Vector3(0, 3.55, -2.53), "hatch_slide": Vector3(0, 0, -0.5), "hatch_deg": 0.0, "hatch_time": 5.0,
	"ladder": Vector3(-1.25, 2.8, -2.78), "ladder_style": "pole",
	"board_kneel": 0.35, "cockpit": Vector3(0, 0.55, 0.0), "block_out": Vector3(0, 3.55, -0.3), "block_drop": 0.0,
	"door": Vector3(0, 3.4, 2.4),
	# (the F-4's Jian pylons, the Developer 2026-11-11: "and add the weapon pylons too": moved onto its back (jian_shift, the right
	# side's; mirrored), the gun arms' places in each layout brought in clear of its narrower hull and arms (jian_modes))
	"jian_shift": Vector3(0, 0.3, -1.35), "jian_modes": {"fwd": Vector3(-0.78, 0, 0), "over": Vector3(-0.75, 0.33, 0.7)}}
## EXcaliburK117's OD-J16 Lurking Dragon (free with credit, CREDITS.txt; the Developer 2026-11-11: "start on the J16", the closest
## of his to the F-15, on "the same skeleton as the gekishin"): the F-4's bones, gait and +5% legs (tools/blender/f4_excalibur_rig.py
## MODELS "j16"), its own joints as tools/blender/f4_game_export.py prints them, its own Blender tables. Debug scene only ("tsf": "j16").
const RIG_J16 := {"hip_height": 11.383, "torso": Vector3(0, 0.72, 0.024), "head": Vector3(0, 4.771, -0.155),
	"arm": Vector3(3.265, 4.73, 0.215), "elbow": Vector3(0, -3.032, 0), "grip": Vector3(0, -3.247, 0), "leg": Vector3(1.385, 0, 0),
	"thigh_l": 3.553, "shin_l": 5.934, "ankle_h": 2.177, "toe": 1.84, "heel": 3.2, "splay": 8.0,
	"unit": Vector3(4.413, 0.97, 2.907), "unit_nozzle": Vector3(0, 1.465, 6.91), "unit_arm": Vector3(2.025, 0.79, 2.917),
	"unit_side_swing": 75.0, "retro_back": true, "retro_flat": 0.5, "retro_low": -85.0, "back_fin": Vector3(1.3, 4.0, 2.4),
	"run_anim": "res://assets/tsf/j16/j16_run_nonmincing_longerstride.json",
	"move_anims": {"side_walk": "res://assets/tsf/j16/j16_side_walk.json", "side_run": "res://assets/tsf/j16/j16_side_run.json",
		"back_walk": "res://assets/tsf/j16/j16_back_walk.json", "back_run": "res://assets/tsf/j16/j16_back_run.json",
		"turn": "res://assets/tsf/j16/j16_turn.json"}, "strafe_hips_max": 70.0, "walk_still": true, "unit_stand_tilt": -29.0, "no_pintles": true, "unit_swing": Vector2(12.0, 9.0)}
## The F-4 fan model by EXcaliburK117 (free with credit, CREDITS.txt; the Developer 2026-11-10: "can i play it"): its own joints as
## tools/blender/f4_game_export.py prints them (its rig, tools/blender/f4_excalibur_rig.py: the legs brought in), the limbs hung straight
## down, the legs splayed 8 degrees and lengthened 5% (the test model; docs/excalibur_models.md); its jump units on the game's unit nodes, gimballing,
## each laid in so its nozzle's axis is the node's exhaust (unit, unit_nozzle). THE DEFAULT TSF from 2026-11-11 (style_default, style_for), the Type-77 / F-4J Gekishin.
## (RIG_F4 "elbow": the upper arm 10% longer than modelled, f4_game_export.py UPPER_K, the Developer 2026-11-13: "ill try 10%"; modelled -2.041)
const RIG_F4 := {"sh_roll": Vector3(-0.4, 0, -1.0), "hip_height": 10.402, "two_stock": Vector3(1.7, 3.3, -1.3), "two_twist": -0.7, "torso": Vector3(0, 1.162, -0.579), "head": Vector3(0, 4.001, 0.684),
	"arm": Vector3(3.715, 3.703, 0.919), "elbow": Vector3(0, -2.245, 0), "grip": Vector3(0, -3.694, 0), "leg": Vector3(1.709, 0, 0),
	"thigh_l": 4.062, "shin_l": 5.283, "ankle_h": 1.308, "toe": 1.83, "heel": 2.64, "splay": 8.0,
	"unit": Vector3(3.876, 0.174, 1.496), "unit_nozzle": Vector3(0, 0.916, 4.046), "unit_arm": Vector3(2.564, 0.151, 1.5),
	"unit_side_swing": 75.0, "retro_back": true, "retro_flat": 0.5, "retro_low": -85.0, "back_fin": Vector3(1.3, 4.0, 2.4),
	"run_anim": "res://assets/tsf/f4/f4_run_nonmincing_longerstride.json",
	"move_anims": {"side_walk": "res://assets/tsf/f4/f4_side_walk.json", "side_run": "res://assets/tsf/f4/f4_side_run.json",
		"back_walk": "res://assets/tsf/f4/f4_back_walk.json", "back_run": "res://assets/tsf/f4/f4_back_run.json",
		"turn": "res://assets/tsf/f4/f4_turn.json"}, "strafe_hips_max": 70.0, "walk_still": true, "unit_stand_tilt": -29.0, "pylon_at": Vector3(2.3, 4.6, 1.6), "unit_swing": Vector2(12.0, 9.0),
	# (its cockpit access, the Developer 2026-11-11 from his paint-overs; f4_game_export.py ACCESS: the chest nose is the hatch, hinged on
	# its top back edge; its bolt backs out, it slides forward, then hinges up (set_hatch's beats); the block lowers in its room, then runs
	# out through the chest's face; the hexagonal plate on the back and the skin round it are the eject door, the block's middle on its
	# line, so the ram takes it out through the hole)
	"hatch": Vector3(0, 3.36, -1.575), "hatch_slide": Vector3(0, 0, -0.5), "hatch_bolt": Vector3(0, 0, -0.22),
	"hatch_time": 3.5,  # (hatch / ladder z: f4_game_export.py F4_CHEST=hull, CZ(-2.06) / CZ(-2.08); the hatch variant -2.06 / -2.08) (s its hatch takes in the boarding and the getting out: each beat reads; Embark._warp, the shared 1.4 s otherwise)
	"cockpit": Vector3(0, -0.05, 0.6), "door": Vector3(0, 2.85, 3.3),
	# (round 3, the Developer 2026-11-11: "dont have the cockpit bit slide out, and remove the green screen, have it hinge open far less,
	# and deploy a simple telescoping ladder not a full platform": the block stays in its room ("block_out" its shut place), no lit
	# screens on it ("block_screen"), the nose up 48 deg (the folded ladder slides out under its lower edge with a hand's clearance),
	# the ladder (f4_game_export.py THE LADDER): its head at the opening's lip, stowed on the room's floor, it slides out under the
	# nose, tips down at the lip and runs out to the ground ("ladder_stow", of set_hatch's 0..1; "hatch_beats" the F-4's own), and
	# the pilot climbs it ("ladder_climb", Embark))
	"hatch_deg": 48.0, "block_out": Vector3(0, 2.95, 0.3), "block_drop": 0.0, "block_screen": false,
	"hatch_beats": [Vector2(0.0, 0.1), Vector2(0.08, 0.2), Vector2(0.18, 0.4), Vector2(0.4, 0.41)],
	# (round 4, the Developer 2026-11-11: "no... thats just a ladder again, a simple telescopic pole that comes down, with footplates to
	# stand on, that then comes up": the shared pole ("ladder_style" "pole", the F-16's) in place of the ladder, its own Blender tubes
	# (f4_game_export.py THE POLE), "ladder_secs" x "ladder_len"; stowed on the room's floor it slides out under the nose, tips down at
	# the lip, its head runs up the opening's front ("rise", "up") so it comes in with the footplates a step under the sill, leant
	# out ("lean") clear of the hips; the pilot rides it up and down ("pole_stand": where they stand, on the plates by the pole))
	# (the Developer 2026-11-17: feet on the footplates, facing the pole, nothing in the ground: "pole_stand" 0.14 -> 0.04, the
	# feet either side of it on the plates; "pole_step" the plates' top over the foot's frame; "pole_clear" the boss under them clear)
	"ladder": Vector3(0, 1.84, -1.588), "ladder_style": "pole", "ladder_secs": 6, "ladder_len": 2.55, "pole_stand": 0.04, "pole_step": 0.05, "pole_clear": 0.04,
	"entry_sill": 1.8,  # (the opening's sill: f4_game_export.py ROOM_FWD's floor y 1.75, its hazard lip 1.758; the climb in ends just over it)
	"ladder_stow": {"back": 2.55, "out": Vector2(0.36, 0.52), "tip": Vector2(0.5, 0.62), "rise": 1.33, "up": Vector2(0.6, 0.7), "lean": 8.0}}
## A rig's own run, authored in Blender (rig "run_anim": tools/blender/f4_excalibur_rig.py writes it; the Developer 2026-11-10, "put
## that new run in game", the non-mincing longer-stride run): a table of the legs' angles over one cycle, sampled by the distance run,
## laid over the game's run as it comes up to speed. The hips are set by the sole the table has on the ground.
var _ra: Dictionary = {}
var _ma: Dictionary = {}  # (a rig's own move tables: side_walk, side_run, back_walk, back_run)
var _uarm := PackedFloat32Array([0.0, 0.0])  # (a two-joint unit's arm swing, radians out: RIG_F4 "unit_arm")
var _uarm_want := PackedFloat32Array([0.0, 0.0])
var _ra_ph := 0.0
var _ra_w := 0.0
var _ra_row := PackedFloat32Array()
var _ra_lh := PackedFloat32Array([0.0, 0.0])
static var _ra_cache := {}


## A table at phase ph (0..1), eased between its frames: [left thigh, knee, foot, clearance, outward lean, twist, right ..., lean]
## (RA_LEG numbers a leg). mirror: the legs swapped and their twists turned the other way (a sidestep or a turn authored to the
## left, played to the right).
const RA_LEG := 6
## The A-10 Thunderbolt II's (the Developer 2026-11-06, tools/blender/a10_torso.py): the same bones and lengths as RIG, the
## shoulders and hips set wider for its bulk, the arms 1 m back, the head 0.3 m lower between the shoulders (measured off the
## Developer's model: the arms and the great thighs need the room).
## As tall as the Intruder (the Developer 2026-11-06: 25 m to the drums, "the legs need to be taller"): all of it x1.15, the thighs
## and shins x1.243 more (a10_torso.py's SIZE_K, LEG_K); the arms shorter, as the exploded model's.
## THE A-10 KITBASH (style "a10k", THE A-10 from 2026-11-15): its own joints as tools/blender/a10k_game_export.py prints them (its rig
## tools/blender/a10k_rig.py: a copy of the F-4's), the limbs hung straight, the legs splayed 8 degrees; the Warthog jump units on the
## F-4's two-joint unit arms; its feet bigger than the F-4's (toe / heel scaled); the A-10's heavy tread (gait_*) as the old one's.
const RIG_A10K := {"hip_height": 11.813, "torso": Vector3(0, 1.206, -0.602), "head": Vector3(0, 3.727, 0.712),
	"arm": Vector3(3.868, 3.917, 0.957), "elbow": Vector3(0, -3.036, 0), "grip": Vector3(0, -3.054, 0), "leg": Vector3(1.56, 0, 0),
	"thigh_l": 4.652, "shin_l": 5.789, "ankle_h": 1.683, "toe": 2.6, "heel": 3.7, "splay": 8.0,
	"gait_calm": 0.45, "gait_lift": 0.55, "gait_knee": 0.72, "gait_stiff": 0.35, "roll_to_back": true,
	"unit": Vector3(3.939, 0.15, 1.562), "unit_nozzle": Vector3(0, 3.162, 6.538), "unit_arm": Vector3(2.656, 0.157, 1.561),
	"retro_top": Vector3(0, 3.167, 0.7),  # (the retro burns out of the Warthog pods' intake ends, the units' upper bit: a10k_game_export.py; the Developer 2026-11-15 "match the retro burns to the upper bit")
	"unit_side_swing": 75.0, "retro_back": true, "retro_flat": 0.5, "retro_low": -85.0, "back_fin": Vector3(1.3, 4.0, 2.4),
	"run_anim": "res://assets/tsf/a10k/a10k_run_nonmincing_longerstride.json",
	"move_anims": {"side_walk": "res://assets/tsf/a10k/a10k_side_walk.json", "side_run": "res://assets/tsf/a10k/a10k_side_run.json",
		"back_walk": "res://assets/tsf/a10k/a10k_back_walk.json", "back_run": "res://assets/tsf/a10k/a10k_back_run.json",
		"turn": "res://assets/tsf/a10k/a10k_turn.json"}, "strafe_hips_max": 70.0, "walk_still": true, "unit_stand_tilt": -29.0, "no_pintles": true,
	"unit_swing": Vector2(12.0, 9.0)}
const RIG_A10 := {"hip_height": 14.589, "torso": Vector3(0, 0.69, 0), "head": Vector3(0, 5.2325, -0.4025),
	"arm": Vector3(5.52, 4.485, 1.15), "elbow": Vector3(0, -3.45, 0), "grip": Vector3(0, -3.1625, 0), "leg": Vector3(2.875, -0.345, 0),
	"thigh_l": 6.289, "shin_l": 6.575, "ankle_h": 1.38, "toe": 1.61, "heel": 2.99, "gait_calm": 0.45, "gait_lift": 0.55, "gait_knee": 0.72, "gait_stiff": 0.35, "roll_to_back": true,  # (a heavy tread: the feet barely clear the ground)
	"unit": Vector3(3.0, 1.1, 5.25), "back_fin": Vector3(1.5, 4.6, 2.76)}
## The Type-89's new skeleton (round 5: MechT89N.J, the joints of the Developer's Meshy model of the simplified
## design as tools/blender/t89n_mesh_build.py writes them to assets/tsf/t89n/rig.json, fitted to the model's
## own joint drums: the hip joints 11.95 m up, the knee at the kneecap block's level (7.1 m: near-equal legs; a
## modelled drum fills it), the ankle at the drum through the foot's cuff, the shoulder at the cap's drum, the elbow at its
## ring). The limbs are the straightened lengths joint to joint (the model's A-pose splay comes back through
## the stance, STANCE_PRESETS["t89n"]); hip_height is the straight leg's. Toe: the sole behind the ankle, heel:
## ahead of it (_leg_h's sense), ball: the toe cap's hinge (ahead, up; _pg_roll, _leg_h), arm_out: the held arms
## wider (_pose_arms).
const RIG_T89N := {"hip_height": 12.696, "torso": Vector3(0, 1.45, 0.1), "head": Vector3(0, 2.7, -0.2),
	"arm": Vector3(2.6, 3.0, 0.45), "elbow": Vector3(0, -3.356, 0), "grip": Vector3(0, -4.132, 0), "leg": Vector3(1.5, -0.5, 0),
	"thigh_l": 4.931, "shin_l": 5.515, "ankle_h": 1.75, "toe": 1.72, "heel": 3.88, "ball": Vector2(1.55, 0.35), "arm_out": 0.16, "crouch_splay": 7.0,
	"unit": Vector3(2, 0.3, 2.6), "back_fin": Vector3(1, 2.6, 1.6), "pintle": Vector3(2.0, 3.0, 2.0),
	"hatch": Vector3(0, 2.3, -1.3), "cockpit": Vector3(0, -1.1, 0.05), "rack": Vector3(0.95, -0.1, 0.35), "splay": 6.5,
	"stand": Vector2(-8.0, 14.0), "down_grip": Vector3(-20.0, 35.0, 0.0)}
## Pre-jump crouch (degrees, relative to the hips; the foot is world pitch).
const CROUCH := Vector4(62, -100, 0, 3)

# --- The standing stance -------------------------------------------------------------------------
# Laid over POSE_UP while standing on the legs (faded out as a walk / run builds, a crouch winds
# up, in the air and in NOE), so the gait and every other pose start from the same base.
# Named presets, kept for rollback and A/B renders (docs/stance_presets.md); STANCE_ACTIVE picks
# one, --stance=<name> overrides it for a run. Keys (degrees unless noted):
#   abduct    each leg swings out at the hip
#   toe_out   each leg turns out at the hip (knees track the toes); toe_out_r: the right one's extra
#   drop      the pelvis sits this fraction of the leg's height lower (the splay takes 1 - cos(abduct)
#             of it, the knees the rest)
#   stagger   the right foot set back, times the leg's length (hip to sole); stagger_l (optional) the left's
#   weight    m the pelvis rides over the left foot (the feet stay put)
#   torso     the chest's pitch over the hips (- forward); head: the head's (net, with the chest's)
#   arm_l / arm_r  the upper arms swing out, clear of the body (the forearms and rifles still aim)
const STANCE_PRESETS := {
	"classic": {"abduct": 0.0, "toe_out": 0.0, "toe_out_r": 0.0, "drop": 0.0, "stagger": 0.0, "weight": 0.0,
		"torso": 0.0, "head": 0.0, "arm_l": 0.0, "arm_r": 0.0},  # the original: legs plumb, feet under the hips
	"v1": {"abduct": 5.0, "toe_out": 7.0, "toe_out_r": 3.0, "drop": 0.015, "stagger": 0.08, "weight": 0.12,
		"torso": -2.0, "head": -3.0, "arm_l": 7.0, "arm_r": 0.0},  # subtle battle-ready (fb444f8)
	"wide": {"abduct": 11.0, "toe_out": 11.0, "toe_out_r": 3.0, "drop": 0.035, "stagger": 0.08, "weight": 0.12,
		"torso": -2.0, "head": -3.0, "arm_l": 12.0, "arm_r": 7.0},  # spread, planted A-frame (the Developer's reference)
	"t89": {"abduct": 17.0, "toe_out": 16.0, "toe_out_r": 3.0, "drop": 0.11, "stagger": 0.07, "weight": 0.1,
		"torso": -9.0, "head": -2.0, "arm_l": 19.0, "arm_r": 14.0},  # the Kagerou's braced crouch: wider, knees bent, arms out (STYLE_BRACE)
	"t89_idle": {"abduct": 9.0, "toe_out": 9.0, "toe_out_r": 3.0, "drop": 0.018, "stagger": 0.03, "weight": 0.05,
		"torso": 2.0, "head": -1.0, "arm_l": 9.0, "arm_r": 7.0},  # the Kagerou at rest: upright, heroic, chest up, arms relaxed
	"v3_idle": {"abduct": 6.0, "toe_out": 7.0, "toe_out_r": 3.0, "drop": -0.05, "stagger": 0.02, "weight": 0.03,
		"torso": 1.0, "head": -1.0, "arm_l": 8.0, "arm_r": 6.0},  # V3 at rest (the Developer 2026-10-14): straight legs (drop < 0: the IK stretches them to full length), upright; "wide" braces in on any move
	"v3_sword": {"abduct": 5.0, "toe_out": 26.0, "toe_out_r": -23.0, "drop": 0.1, "stagger": -0.24, "stagger_l": 0.22, "weight": 0.0,
		"torso": -7.0, "head": 5.0, "arm_l": 0.0, "arm_r": 0.0},  # V3's two-handed sword (MechV3.hold_sword): the right foot leads, toes ahead; the left back, turned out; knees bent, the chest forward
	"v3_support": {"abduct": 15.0, "toe_out": 15.0, "toe_out_r": 8.0, "drop": 0.09, "stagger": 0.13, "stagger_l": -0.12, "weight": 0.12,
		"torso": -5.0, "head": 2.0, "arm_l": 0.0, "arm_r": 0.0},  # one gun in both hands (the Developer 2026-11-06: "a braced posture with the legs apart"): feet wide, the right back, the left ahead, knees bent, leaning into the gun
	"v3_knife": {"abduct": 13.0, "toe_out": 20.0, "toe_out_r": -14.0, "drop": 0.15, "stagger": -0.24, "stagger_l": 0.22, "weight": 0.05,
		"torso": -10.0, "head": 7.0, "arm_l": 0.0, "arm_r": 0.0},  # the Type-65 in the right hand (MechV3.hold_knife; the Developer 2026-11-11, the Jian 8's CQC ready pose): a wide, deep fighting crouch, the knife side's foot leading, toes ahead, the other back and turned out, the chest forward, the eyes up
	"v3_knife_l": {"abduct": 13.0, "toe_out": 6.0, "toe_out_r": 14.0, "drop": 0.15, "stagger": 0.22, "stagger_l": -0.24, "weight": -0.05,
		"torso": -10.0, "head": 7.0, "arm_l": 0.0, "arm_r": 0.0},  # (its mirror: the knife in the left hand)
	"v3_shield": {"abduct": 11.0, "toe_out": 6.0, "toe_out_r": 18.0, "drop": 0.15, "stagger": 0.42, "stagger_l": -0.16, "weight": -0.05,
		"torso": -6.0, "head": 5.0, "arm_l": 0.0, "arm_r": 0.0},  # the Type-92 / Jian up in the block (the Developer 2026-11-12: "the mech shouldnt be flat footed, give it a combat pose one foot behind the other, like a real shield fighting pose"): the shield side's foot leading, the other back and turned out, knees bent, the chest a little forward (_shield_stance)
	"v3_shield_r": {"abduct": 11.0, "toe_out": 24.0, "toe_out_r": -18.0, "drop": 0.15, "stagger": -0.16, "stagger_l": 0.42, "weight": 0.05,
		"torso": -6.0, "head": 5.0, "arm_l": 0.0, "arm_r": 0.0},  # (its mirror: the shield on the right arm)
	"v3_fire": {"abduct": 14.0, "toe_out": 12.0, "toe_out_r": 10.0, "drop": 0.085, "stagger": 0.17, "stagger_l": -0.1, "weight": 0.15,
		"torso": -7.0, "head": 4.0, "arm_l": 10.0, "arm_r": 8.0},  # firing and a while after (the Developer 2026-11-11: "more stable footed and or cool/heroic"): a planted, staggered crouch, the left foot ahead, the right back and turned out, the weight on the front foot, the chest into the guns, the eyes up (FIRE_STANCE_HOLD)
	"v3_fire_r": {"abduct": 14.0, "toe_out": 22.0, "toe_out_r": -10.0, "drop": 0.085, "stagger": -0.1, "stagger_l": 0.17, "weight": -0.15,
		"torso": -7.0, "head": 4.0, "arm_l": 10.0, "arm_r": 8.0},  # (its mirror: the right hand firing alone, the right foot leads: _fire_lead)
	"t89n": {"abduct": 3.0, "toe_out": 6.0, "toe_out_r": 2.0, "drop": 0.025, "stagger": 0.05, "weight": 0.1,
		"torso": -2.0, "head": -3.0, "arm_l": 14.0, "arm_r": 10.0},  # the new skeleton's (round 3: the skinned limbs straighten at rest, so the A-frame splay is the stance's)
}
## Each style's own stance preset (STANCE_ACTIVE for the rest); --stance= still overrides every model.
const STYLE_STANCE := {"t89": "t89_idle", "t89n": "t89n", "v3": "v3_idle", "k89": "v3_idle", "s94": "v3_idle", "a10": "v3_idle", "a10k": "v3_idle", "f4": "v3_idle", "j16": "v3_idle", "f16": "v3_idle", "f15": "v3_idle", "t94": "v3_idle"}
## A style's braced stance, blended over its own as it fires, deploys its pintles or starts to move
## (_brace; the landing squash and the gait are their own): the Kagerou sinks from upright into its
## wide crouch. A model without one keeps its stance as it was.
const STYLE_BRACE := {"t89": "t89", "v3": "v3_fire", "k89": "v3_fire", "s94": "v3_fire", "a10": "wide", "a10k": "wide", "f4": "v3_fire", "j16": "v3_fire", "f16": "v3_fire", "f15": "v3_fire", "t94": "v3_fire"}
## Seconds the firing stance is held after the last round before it eases back to the neutral one (the Developer 2026-11-11: "for a
## while after it fires, before returning to its standard neutral posture").
const FIRE_STANCE_HOLD := 3.0
var _fire_stance := 0.0  # (v3: stationary it stands tall, moving / firing / pintles out the old wide stance)
## The firing stance's lead foot by the hand that fired (the Developer 2026-11-11: "different lead leg options depending on which
## hand is firing"): the left gun alone, the left foot leads (v3_fire); the right alone, the right (v3_fire_r); both, or the
## pylon guns: as it was. Changed with the usual stance cross-fade.
var _fire_lead := 0
var _stc_fire := false  # (the brace in use is the firing stance: its lead may change)


const BRACE_RATE := 1.6  # 1/s: how fast the stance sinks into the brace and rises out of it
const STANCE_ACTIVE := "wide"
static var stance_preset := ""  # the default one in use (STANCE_ACTIVE or --stance=), set by _stance_ik
static var _stance_cache := {}  # preset name -> its worked-out values (_stance_of)
# This model's stance (its style's preset: STYLE_STANCE), set once by _apply_stance:
var _sp_toe := PackedFloat32Array([0.0, 0.0])  # per leg: toe-out (degrees)
var _sp_weight := 0.0
var _sp_torso := 0.0
var _sp_head := 0.0
var _sp_arm := PackedFloat32Array([0.0, 0.0])
var _st_thigh := PackedFloat32Array([0.0, 0.0])  # per leg: thigh, knee, splay (degrees, over POSE_UP)
var _st_knee := PackedFloat32Array([0.0, 0.0])
var _st_lat := PackedFloat32Array([0.0, 0.0])
var _stance_k := 0.0  # this frame's weight of the stance (0..1)
var _stc_idle := {}  # STYLE_BRACE models: the two worked-out presets the stance blends between
var _stc_brace := {}
var _brace := 0.0  # 0 at rest .. 1 braced
var _brace_set := -1.0  # the blend the _st_* / _sp_* values hold

# --- Feet on uneven ground ----------------------------------------------------------------------
## The ground's height under a render-space (x, z), render space (main.gd sets it from Terrain for
## a sortie, a preview its own stage). Unset: the ground is the model's own origin plane.
static var ground_fn: Callable
var _gc := PackedFloat32Array([0.0, 0.0])  # per foot: the ground under its ankle, m above the model's origin
var _reach := PackedFloat32Array([0.0, 0.0])  # per leg: hip joint to the ground under that foot (m)
var _lpose := PackedFloat32Array([0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0])  # per leg: thigh, knee, foot world pitch, splay
var _gnorm := Vector3.UP  # the ground's normal at the model (render space; the slope capped at FOOT_SLOPE_MAX)
var _gn_at := Vector3(1e9, 0, 0)  # where _gnorm was sampled (render space)
var _gn_on := false  # the model stands on ground_fn's ground (not a hangar floor or a stage of its own)
const FOOT_SLOPE_MAX := 30.0  # degrees the soles follow the slope at most
const FOOT_SHORTEN_MAX := 3.0  # m a leg folds at most to keep its foot on higher ground
const FOOT_CLEAR := 0.06  # m the soles are held above the ground sampled under them (the leg sums are approximate: never under it)


## The stance values at blend b between this model's rest and braced presets (STYLE_BRACE). Leg
## angles blend linearly: near enough to the IK at both ends, and the hips follow the legs (the
## feet stay on the ground).
## A stance change eased in, not snapped (the Developer 2026-11-11: "blend the animation more when it moves to the CQB pose"):
## stance_xf() keeps the stance as it stands this moment and the next STANCE_XF s fade from it into whatever the presets now say
## (MechV3.hold_knife: into the knife fighter's crouch and back out of it).
const STANCE_XF := 0.7
var _stc_xf := 1.0
var _stc_old := {}


## The block's fighting stance (STANCE_PRESETS "v3_shield", the shield side's foot leading), eased in as the shield comes up and
## out as it goes down (stance_xf); not over the knife's or the two-handed sword's own stance, nor on a machine without V3's.
var _sblock_stance := false


## The hanging legs' pendulum springs (on the units): targets from the body's acceleration in
## the heading frame (_acc: x right, y up, z forward, m/s2) plus a trail from held speed; vf, vr,
## vv the velocity forward / right / up, scaled to -1..1. Soft springs, light damping: they lag,
## swing through and settle. No allocation (Vector2 springs in typed arrays).
const PEND_AY_DEAD := 12.0  # m/s2: vertical acceleration under this doesn't swing the hanging legs


## planted_gait (t89n): the walk cycle's own phase, so a planted foot keeps still on the ground. `stride`
## (advanced by whoever drives the model: its speed / 7 m a radian) turns the legs far slower than their
## steps carry the body, so the feet skate; here the cycle runs at the rate the gait's own reach needs: a
## leg on the ground sweeps from its strike to its toe-off (D, worked out from the gait and this rig's leg
## lengths) while the body covers the same D, so a cycle is D / beta metres. Skimming on boost (the feet
## barely touching) keeps the old rate.
var planted_gait := false
## The Kagerou's walk trial (the Developer 2026-10-17: "trial zero slide, i.e. full foot planting, and a reduced
## slide"): "planted" the IK gait, its cycle matched to the ground (no slip); "slip" the same, its cycle run
## GAIT_SLIP slower than the ground (the planted foot creeps forward a little); "old" the stride-driven gait
## (skates). Tests: --k89gait=planted|slip|old.
const K89_GAIT := "planted"
const GAIT_SLIP := 0.3
const K89_LEAN := 0.3  # (the planted gait's extra forward lean, on the Kagerou: a little of it, not the t89n's stoop)
## RUN ANIMATION v4 (the Developer 2026-10-18): the run's variants, by name: [the Kagerou's extra run lean (times PG_LEAN.y),
## the heel strike's toe-up (degrees)]. v4a the first keyed run (~15 degrees lean, heel strike), v4b less lean, v4c
## flat-footed, v4d both, v4e (the default) less lean with a landing between heel and flat. Tests: --runpreset=<name>,
## or --runlean= / --runstrike= on their own. Videos: gait-versions/run_animation_v4/ (local, not in git).
const RUN_PRESETS := {"v4a": [0.5, 22.0], "v4b": [0.0, 22.0], "v4c": [0.5, 4.0], "v4d": [0.0, 4.0], "v4e": [0.0, 12.0]}
const RUN_PRESET := "v4e"
static var K89_RUN_LEAN := 0.0  # (tests: --runlean=<k>)  # (2026-10-18 the reference: ~10-15 degrees forward, no crouch)  # (and running: most of it, the chest into the run)
static var _k89g := ""
var _gait_ph := 0.0
var step_len := 7.0  # m between footfalls at the last posed gait (7: a walk's, before it's ever posed)
const K89_RUN_OLD := false  # (2026-10-18: the run keyed from the reference sheet, RUN_SWING; true: the old gait's run)  # (the run on the original gait, the walk planted)
var _ph_off := 0.0
const GAIT_XFADE := 0.3  # s the legs ease across the walk / run switch
var _xf_t := 0.0
var _xf_pose := PackedFloat32Array()  # (the old gait's phase offset from stride, kept across the walk / run switch)
var _ph := 0.0  # this frame's gait phase (stride, or _gait_ph when planted_gait)
const PLANT_MIN_CYCLE := 4.0  # m: the shortest cycle (tiny shuffles)
var _hip_last := 0.0  # the hips' pitch last pose (degrees)
# The planted gait's own walk (the Developer: the first one walked "duck like", crouched, hips low and back,
# feet slapping out ahead): the knee nearly straight through the stance (a brief flex as the weight comes
# on, then flexing again into the toe-off), the legs under the hips (no standing forward thigh), a longer
# stride at a lower cadence, a slight forward lean.
const PG_SWEEP := Vector2(1.5, 1.15)  # the thigh's swing, times the gait's (walk, run: a run's is long already)
const PG_THIGH := Vector2(4.0, 3.0)  # degrees off the key pose's forward thigh (12), walk, run: the legs under the hips
const PG_KNEE_MID := Vector2(14.0, 20.0)  # stance knee at mid-stance (walk, run), degrees bent
const PG_KNEE_LOAD := Vector2(14.0, 18.0)  # the extra flex as the weight comes on (at 15% of the stance)
const PG_LEAN := Vector2(11.0, 16.0)  # the extra forward lean walking, running (degrees; the run leans 7 of its own; round 7: the torso from the hips, the head ~1 m ahead of the hips walking, ~2 m running)
const PG_TORSO := 0.0  # and the chest a little further over the hips, on the move (degrees)
## The pelvis's most forward pitch on the move (degrees): the rest of the lean is the whole torso's, from the
## hips as one block (the reviewer, round 5: a pelvis tipped 15-19 degrees pushed the rear back: a swayback "S").
const PG_PELVIS_MAX := 5.0
## Metres the pelvis rides ahead of where the legs plan it (walk, run): over the stance foot, not trailing it
## (the planted feet are kept where they were: _pg_dx).
const PG_HIP_FWD := Vector2(0.4, 0.3)
const PG_NOD := Vector2(8.0, 6.0)  # degrees the chest nods forward after each strike (walk, run; round 8: the run's 10 over a short pulse jerked the chest at 2.7 steps a second)
const PG_TWIST := 9.0  # degrees the shoulders turn against the legs
const PG_ROLL := 0.9  # the pelvis roll (times the base 3 degrees; round 6: 1.3 -> 0.9)
const PG_SWAY := 0.9  # the pelvis shift over the planted foot (times the base 0.4 m; round 5-6: 1.9 -> 0.9, the feet stayed near the centre line, then a waddle)
const PG_ARM_PITCH := Vector2(2.0, 4.0)  # degrees the held guns rise and fall against each other with the legs (walk, run; not firing)
const PG_ARM_SWAY := 3.0  # degrees the held guns swing with the chest's twist (not firing)
const PG_TILT := 2.0  # degrees the pelvis tips forward and back over each step
const PG_GUN_DIP := Vector2(9.0, 15.0)  # degrees the held guns dip a beat after each strike (walk, run; not firing)


const PG_IK := true
static var _ls := Vector2.ZERO
var _pg_lift := PackedFloat32Array([0.0, 0.0])
var _pg_swing: Array[bool] = [false, false]  # (each leg in its swing this frame: the planted gait)
var _pg_lat_out := 0.0  # (_pg_ik: the leg's sideways lean for a side-step, degrees, + out to the right)
const LAT_REACH := 0.42
const LAT_OUT := 0.85  # (the side-step's feet set out from the hips by this share of the half-stride)
var _pg_side := 1.0  # (the leg _pg_ik is solving: -1 left, 1 right)  # (a side-step's stride, times the forward one: the legs don't cross)
var _pg_hh := 0.0  # (_pg_ik: the hips' planned height this pose, its step phase and frame)
var _pg_hh_q := -1.0
var _pg_hh_f := -1
var _pg_dx := 0.0  # (this leg's hip joint carried forward by the pelvis's yaw, m: _pose sets it for _pg_ik)


## The walk's reach ahead of / behind the hip joint (times the leg), the planted leg's straightness at the
## hull's vault (its hip-to-ankle span, times the leg) and the knee's give as the weight comes on (m, times
## the leg). (Round 4, from scratch: the hull vaults over a near-straight planted leg instead of riding a
## constant crouch: the review's "permanently bent knees".)
const PG_REACH := Vector2(0.64, 0.48)  # (round 5: 0.5 -> 0.56, the reviewer's ~15% longer walk stride; 2026-10-17 the Kagerou, the Developer: "the leg needs to come forward": 0.64 ahead; GPT: 0.48 behind, the long drag back read as stuck)
const PG_BETA := 0.58  # the walk's stance, a fraction of the cycle (round 8: the strike 8% of the cycle before the trailing foot lifts)
const PG_VAULT := 0.998
const PG_LOAD := 0.03  # (round 5: 0.055 -> 0.03, the stance knee ~10 degrees walking)
const PG_STRIKE_SPAN := 0.995  # the leading leg's hip-to-ankle span at the strike (times the leg): a pre-bent knee
## The run's reach ahead of / behind the hip joint (times the leg: the foot lands not far ahead of the hips and
## drives well back), its stance (a fraction of the cycle: long floats), the leg's span at the strike and at
## the toe-off (times the leg), the squat through the stance and the float between steps (m, times the leg).
## The run's swing keys from the reference sheet: [v (0 toe-off .. 1 strike), ankle x ahead of the hip, ankle height above
## the road, foot pitch (degrees, + toe up)]. Toe-off on the toes; the trailing leg stretching back, toe pointed (flight);
## the knee folding as the thigh comes through (recovery), the foot well under the knee, not kicked up to the seat; driven
## forward past the hip; reaching out ahead, toe up; drawn back onto the heel strike.
const RUN_KEYED := true
const ANK_SWING_POINT := -20.0  # degrees (toe down) the swing foot points against the shin as the leg draws back
const ANK_RANGE := Vector2(-35.0, 55.0)
const ANK_TOE_CLEAR := 0.15
const FOOT_EASE := 22.0  # 1/s the planted gait's foot pitch follows its plan
var _fw_s := PackedFloat32Array([0.0, 0.0])
const ANK_WORLD_MAX := 35.0  # degrees the swing foot may tip toe-down to the floor  # m the pointed toe stays off the road  # the swing ankle's travel, degrees toe up from square to the shin
const RUN_SWING := [
	[0.0, -0.6, 0.0, -15.0],
	[0.18, -0.62, 0.16, -40.0],
	[0.4, -0.36, 0.26, -30.0],
	[0.58, 0.0, 0.22, -10.0],
	[0.76, 0.42, 0.15, 8.0],
	[0.9, 0.6, 0.08, 18.0],
	[1.0, 0.52, 0.0, 15.0],
]


const PG_RUN_REACH := Vector2(0.52, 0.6)  # (2026-10-18 the reference sheet: ~14 m a step with RUN_SWING)  # (round 8: a grounded run: a long stride, the heel landing well ahead of the hips)
const PG_RUN_BETA := 0.5  # (2026-10-18 the reference sheet: a clear flight each step)  # (round 8, the Developer: no flight, 0.58; 2026-10-17 the Kagerou, the Developer: "more of a run than a power walk, not a sprint": a short flight, 10% of the cycle)
const PG_RUN_SPAN := Vector2(0.985, 0.998)  # (round 5: 0.96 -> 0.985, the leading leg reaching near straight)
const PG_RUN_FLOAT := 0.0  # (2026-10-18, the Developer: "I don't like the airborne step phase": none, the next foot down as the last lifts)  # (2026-10-18 the reference sheet: a clear flight, ~0.8 m)  # (round 8: 0, no flight; 2026-10-17: a small float between strides, ~0.2 m: a run, not a bound)
## The run's hips over the planted leg (its span at mid-stance, times the leg: the stance knee ~25 degrees) and its
## load after each strike (times the leg).
const PG_RUN_VAULT := 0.985  # (2026-10-18 the reference sheet: no constant crouch, the stance leg near straight)  # (2026-10-17: 0.976 -> 0.965, the stance knee bent more running)
## The hips' rise from the strike to mid-stance at most (times the leg; walk, run): a long stride vaulting over a
## straight leg bobbed the hips ~1.3 m a step (round 8, the Developer: "a weird jumpiness").
const PG_BOB := Vector2(0.07, 0.16)  # (2026-10-18: the run's hips rise over the straight stance leg)  # (2026-10-17 GPT: the walk's 0.12 -> 0.07, a restrained bob)
const PG_RUN_LOAD := 0.015  # (2026-10-17: 0.045 -> 0.06, the landing's give)
const PG_RUN_LIFT := 0.24  # (2026-10-17: 0.2 -> 0.24, the heel tucked higher running) the swing foot's lift running (times the leg; round 5: 0.27 -> 0.2, the foot brought through low)
## The swing knee's most flex (degrees): the trailing shin never kicked up behind (the reviewer: ~70).
const PG_SWING_KNEE := 95.0  # (2026-10-17, the Developer: "the knee a little higher": 70 -> 95, GPT's review)
## The run's (2026-10-17: capped at 95 the run's swing foot dipped ~0.5 m mid-swing and popped back up; a run folds further).
const PG_RUN_SWING_KNEE := 100.0  # (2026-10-18 the reference sheet: a moderate fold)
## The swing foot's lift walking (times the leg; 2026-10-17 the Developer, "the foot a bit higher": 0.11 -> 0.2, GPT).
const PG_WALK_LIFT := 0.2
## The walk's swing reaching past the strike (times the leg), drawn back onto it (GPT 2026-10-17: a decisive reach).
const PG_OVERREACH := 0.05


## The sole's pitch at the heel strike (toe up) and at the toe-off (heel up: walk, run), degrees.
const PG_STRIKE := 12.0  # (2026-10-17 GPT: 15 -> 12)
static var PG_RUN_STRIKE := 12.0  # (tests: --runstrike=<deg>: the run's heel strike, toe up; ~4 lands near flat-footed)
const PG_RUN_TWIST := 15.0  # degrees the shoulders turn against the legs running
const PG_TOE_OFF := Vector2(20.0, 15.0)  # (2026-10-18 the reference sheet: running, a short heel peel: rolled far onto the toe the trailing knee folded instead of the leg stretching back)  # (2026-10-17 GPT, walk 26 -> 20)
const PG_SWING_TOE := 13.0  # degrees the toe hangs down early in the swing


## THE LATCH (the Developer 2026-11-09: "it will need a suitable animation where the legs brace against the thing latched to"): the
## feet on an arbitrary surface need an IK target, so this is the legs' own (_leg_ik's two-bone solve, the arm_ik of the legs),
## from the surface's normal alone (HardDash.LATCH_OFF from the model's origin), so every screen plants them the same.
## brace_n: the surface's normal in the world (ZERO: not braced). Hull turned to face it and leant off it, the balls of the feet on it,
## knees up, the hips driven in by the blow then easing out. Let go, the feet stay where they were and the weight eases off
## over BRACE_OUT: kicking off, the machine leaves and the legs straighten behind it; else they swing back to the flight's pose.
var brace_n := Vector3.ZERO
var _brace_w := 0.0  # how far into the brace (0 not at all)
var _brace_c := 0.0  # the blow's compression (1 at the hit, easing off)
var _brace_hip := Vector3.ZERO  # the hips' place in the brace, from the model's origin
var _brace_hb := Basis()
const BRACE_IN := 0.06  # s
const BRACE_OUT := 0.3  # s
## The long boots on the F-15 and Type-94. wall_sole is the forward and downward distance
## from the ankle to the tread edge in the posed foot frame (including foot_fix). wall_hip
## adds to LATCH_OFF in facing, back and side order. Pairs below are high foot, low foot.
const WALL_FRONT_WIDTH := Vector2(2.25, 2.65)
const WALL_FRONT_DROP := Vector2(1.3, 2.3)
const WALL_BACK_WIDTH := Vector2(2.5, 2.85)
const WALL_SIDE_REACH := Vector2(4.5, -0.4)
const WALL_SIDE_DROP := Vector2(1.15, 9.1)
const WALL_HEELS := [Vector2(24, 31), Vector2(6, 5), Vector2(23, 3)]
const WALL_HEEL_HIT := 6.0
const WALL_SIDE_TOE := Vector2(82, -78)  # degrees up from the nose along the surface

## Round 2 (the Developer: "the ankles look too squashed flat, ask GPT for a more dynamic realistic pose"; GPT's numbers, taken where
## they read right): a coiled spring, loaded unevenly. One foot higher and nearer the centre, its knee deeper; pelvis leant, rolled
## and yawed to that foot, chest crunched and counter-turned, rifles flung forward on the blow and then tucked wide, head down
## and past the leading shoulder. The soles land on the balls with the heels off and settle, never flatter than the ankle allows.
const BRACE_LEAN := 28.0  # degrees the pelvis leans back off the surface
const BRACE_ROLL := 10.0  # degrees, towards the lower foot
const BRACE_YAW := 15.0  # degrees, towards the leading foot
const BRACE_CRUNCH := 18.0  # degrees the chest curls over the thighs (the hit: BRACE_CRUNCH_HIT more)
const BRACE_CRUNCH_HIT := 10.0
const BRACE_COUNTER := 12.0  # degrees the chest turns back against the pelvis
const BRACE_HIP := 3.8  # m the hips stand off further than the machine's feet point
const BRACE_HIT := 1.9  # m the blow drives them in
const BRACE_FOOT_W := Vector2(1.25, 1.85)  # m each side: the leading foot, the other
const BRACE_FOOT_D := Vector2(1.45, 2.55)  # m down the surface from the hips: the leading foot, the other
const BRACE_TOE_OUT := 12.0  # degrees
const BRACE_HEEL := Vector2(13.0, 18.0)  # degrees the heel stands off the surface in the hold: the leading foot, the other
const BRACE_HEEL_HIT := 13.0  # degrees more at the blow (the ball lands first, the ankle yields)
const BRACE_HEEL_MAX := 40.0
const BRACE_ANKLE_MAX := 36.0  # degrees the shin tips over the foot at most: more and the heel lifts further
const BRACE_HAND_HOLD := Vector3(5.1, 3.4, -1.3)  # the right palm in the torso's frame, the hold (x mirrored): tucked wide by the shoulder
const BRACE_HAND_HIT := Vector3(4.2, 2.6, -4.6)  # the same at the blow: flung forward
var _brace_lead := 1  # the leg that's high (the way the hull was turned)
## The other two braces (the Developer 2026-11-09: "variants for if we back into the wall with a back or side dash ... where we can
## actually see"; their own poses, not the front one turned; GPT's numbers, taken where they read right). _brace_kind: 0 faced with it,
## 1 its back to it (a sprinter on the blocks: thighs under it, knees out from the wall, shins back to it, toes down, heels up), 2
## side-on (rolled off it, feet staggered along the wall under the nose, toes along it). Which it is comes from the hull's facing
## and the surface's normal alone, so every screen draws the same. The jump units are swung clear of the wall on both.
const BACK_PITCH := 23.0  # degrees forward, off the wall
const BACK_ROLL := 8.0
const BACK_YAW := 12.0
const BACK_HIP := 1.3  # m further off than the feet point (5.7 m off the wall)
const BACK_FOOT_W := Vector2(1.25, 1.75)  # m each side: the leading foot, the other
const BACK_FOOT_D := Vector2(5.1, 6.05)  # m down the wall from the hips to the ball
const BACK_HEEL := Vector2(14.0, 18.0)  # degrees
const BACK_CRUNCH := 12.0
const BACK_COUNTER := 8.0
const SIDE_ROLL := 28.0  # degrees off the wall (55 till the Developer's "further down": rolled that far the low hip dropped and its leg lay flat)
const SIDE_PITCH := 12.0  # forward
const SIDE_YAW := 7.0  # into the wall
const SIDE_HIP := 1.5  # m further off than the feet point
const SIDE_HIP_UP := 9.2  # m over the feet point
const SIDE_FOOT_F := Vector2(4.33, -0.5)  # m along the nose from under the hips: the leading foot, the other
const SIDE_FOOT_D := Vector2(3.7, 9.0)  # m down the wall from the hips (the Developer: "the right leg and foot need to go further down rather than both feet next to each other"): the high foot tucked, the low one reaching down and bearing the weight, as on a steep slope. The low leg is the one on the side away from the wall's top... the hull's downhill side: wall on the left, the right leg
const SIDE_HEEL := Vector2(0.0, 16.0)
## The upper leg, from the Developer's own drawing on the nose still (2026-11-09): thigh swung out along the wall, knee well out from
## the body, shin hanging near vertical, foot flat on the wall with the toes out along it. Solved through that camera: (along the
## nose, up the wall, off it), m and direction.
const SIDE_UP_KNEE := Vector3(4.23, -1.19, -0.85)  # the knee from the hip
const SIDE_UP_TOE := Vector2(0.947, 0.322)  # the way the toes point on the wall
const SIDE_CHEST_ROLL := 12.0  # degrees back towards level
const UNIT_OUT_BACK := 38.0  # degrees outboard, hanging down the wall
const UNIT_OUT_SIDE := 12.0  # degrees outboard, pointing aft along it
var _brace_kind := 0
var _unit_home: Array = [Vector3.ZERO, Vector3.ZERO]  # (side-on: the units' place, to ease back to)
const SIDE_UNIT_OFF := Vector2(1.8, 1.8)  # m their hold moves off the wall, and aft
var _brace_wside := 1.0  # side-on: +1 the wall on its right
var _brace_nose := Vector3.FORWARD  # side-on: along the wall, the way the hull's nose goes
var _brace_age := 0.0  # s since the feet landed
var _brace_b: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]  # the balls of the feet on the surface (world)
var _brace_wu := Vector3.UP
var _brace_nn := Vector3.UP


## (tests) the least distance between a jump unit's axis and a thigh's or a shin's (m, centre lines; a unit and a limb are each ~1.2 m round them).
var brace_near := ""


## Keep the plumes off the legs: each jump unit's plume (sampled along its first metres, widening)
## is tested against both legs (thigh, shin and foot as fat segments, hips frame); while it would
## pass through one, the unit swings further outboard (a standing toe-out, plus 6 degree steps up
## to 70), so the plume grazes past. Eased, no allocation (Vector3 math and the engine's closest
## point query).
const PLUME_TOE := 10.0  # degrees the jump units always angle outboard
const PLUME_LEG_R := [1.25, 1.7, 1.1]  # thigh, shin (the calf and greave), foot radius (m)
## The jump units' gimbals (degrees, off the pose's own angle): pitch GIMBAL_PITCH (x the most aft, y the
## most forward, z the most forward braking / retro), yaw GIMBAL_YAW (x per unit of sideways thrust, y the
## most). Driven on a critically damped spring (GIMBAL_HZ): a firm swing that settles, no wobble.
const GIMBAL_PITCH := Vector3(-30.0, 25.0, 55.0)
const GIMBAL_YAW := Vector2(16.0, 20.0)
## V3's / the Kagerou's hip units flying backwards (retro): the most they swing the exhaust forward
## (GIMBAL_PITCH.z 55 was too much: playtest 2026-10-15; the plumes then splay clear of the legs, _plume_clear).
const GIMBAL_RETRO_V3 := 40.0
const GIMBAL_HZ := 6.0  # (was 7.0, critically damped, no limits: light and loose, the Developer 2026-11-16; now MechModel._heavy_servo)
const GIMBAL_Z := 0.7  # damping: a touch past the mark and back, the mass settling
const GIMBAL_VMAX := 150.0  # deg/s the gimbal's actuators swing at most
const GIMBAL_AMAX := 900.0  # deg/s^2: the unit's weight, it takes a beat to get going and to stop
const UARM_HZ := 6.5  # the F-4's two-joint unit arms (was a flat 220 deg/s slide)
const UARM_VMAX := 200.0
const UARM_AMAX := 1100.0
var _uarm_v := PackedFloat32Array([0.0, 0.0])  # (the unit arms' swing rates, rad/s)
var _gimbal_v := [Vector2.ZERO, Vector2.ZERO]  # the gimbal springs' rates


## THE SHOULDER ROLL (the Developer 2026-11-13, "yes see if that works"): a rig with "sh_roll" brings its shoulders (the arms and their
## blocks) that far forward and in while both hands are on the sword (the F-4's are wide and behind its chest's middle: two hands met
## in front of it only at full stretch, every cut through the chest), easing there and back at SH_ROLL_RATE. Everything that aims an
## arm at the sword reads shoulder(), where it is now.
var sh_roll := 0.0
const SH_ROLL_RATE := 3.0  # per s
var _sh_roll_on := false
static var _no_shroll := "--noshroll" in OS.get_cmdline_user_args()  # (comparisons: no roll)
static var _sh_roll_snap := "--shrollsnap" in OS.get_cmdline_user_args()  # (tests: straight there, no easing: the scans' frames)


## The arms: each rifle arm points its forearm (and its rifle) where the pilot aims, the upper
## arm hanging down and forward from the shoulder, swinging a little with the stride. In NOE
## they mostly keep the glide's rifle-across-the-chest. Recoil kicks the rifle back and up.
const ARM_WRIST_FREE := 0.2618  # (15 deg) the gun may sit this far off the tucked forearm on the wrist alone ..
const ARM_WRIST_MAX := 0.6981  # (40 deg) .. by this far the arm has come up onto the aim entirely


var _palm_posed := false  # (this frame the left hand was posed on its shield: _two_hand_arm leaves it)


## TWO-HANDED RIFLE (the Developer 2026-10-15: a two-handed hold for the Type-87): with rifle_two_hand on
## and the left gun holstered, the left hand comes up under the right gun's barrel (TWO_HAND_SUPPORT, the
## rifle mesh's frame) and rides with it: its aim, its recoil. Eased in and out.
## Round 2 (the Developer 2026-10-25: "have a go at a 2 hand hold ... it didnt look great"): the chest's turn had
## the wrong sign (the right shoulder forward: the gun swung right of the chest and the left arm reached right
## across it); now bladed left shoulder forward. The AC Type 87 is a bullpup (3.6 m of it behind the grip, the
## muzzle 3 m ahead): the grip well out ahead (its body back along the forearm to the chest, not buried in it),
## low, the right elbow dropped; the support nearer the receiver (the left arm's reach); the left hand the sword's
## closed fist round the barrel (V3 / Kagerou: _support_fist), not the open bare hand.
var rifle_two_hand := false
var _two_k := 0.0
var _two_armless := false  # (an arm was gone last frame: MechModel._two_hand_arm, the hold dropped to one hand)
## ONE gun in both hands (the Developer 2026-11-05, the Type 87 Support: WeaponMeshes "two_hand"): no left gun at all (its
## arm kept "holstered" for the weapons, nothing on the left hip), the hold on whenever the right has it in hand.
var gun_two_hand := false
var _two_butt := Vector3.ZERO
var _two_support := Vector3.ZERO
## The support hand palm up under the gun (the Developer 2026-11-12: "make sure that the left forward hand is palm up, fingers under
## the grip or barrel"): the gun's underside where the palm meets it (rifle units, on the bore's line: WeaponMeshes "two_palm";
## TWO_HAND_PALM the AC Type 87's, under the 120 mm barrel, measured off its mesh), the bare hand turned palm up with its fingers
## across the underside (_support_fist) and its wrist set so the palm's middle lies there (_palm_local: off the hand's own mesh).
const TWO_HAND_PALM := Vector3(0.0, 0.3, -2.0)  # (the Developer 2026-11-12: "on the 45 degree sloping bit of the gun, that then joins to the 120mm")
var _two_palm := Vector3.ZERO
var _palm_local := Vector3.INF
var _two_at := Vector3.INF  # (the support hand's softened target, torso frame)
const TWO_SUPPORT_FOLLOW := 22.0  # /s: how fast the softened target catches the gun
const TWO_SUPPORT_DAMP := 0.45  # of the kick's shake taken out of the left arm
static var TWO_HAND_SUPPORT := Vector3(0.0, 0.95, -2.5)  # (rifle units: under the 120 mm barrel, at its root: the Developer 2026-10-26)
static var TWO_HAND_ELBOW := Vector3(-0.3, -1.0, 0.2)  # (the left elbow down, under the gun)
static var TWO_HAND_GRIP := Vector3(1.5, 1.0, -4.0)  # (torso frame: the right grip, right of centre, low, well out ahead)
static var TWO_HAND_ELBOW_R := Vector3(0.4, -1.0, 0.3)  # (the right elbow dropped under the gun)
## Round 3 (the Developer 2026-10-26: "rifle needs to come up a little bit, with the stock more braced into the
## shoulder, and the second hand holding the gun under the 120mm barrel and or the curved area of the grip"): the
## butt pinned to the right shoulder's pocket (TWO_HAND_STOCK, torso frame) and the grip worked back from it through the
## gun's aim (TWO_HAND_BUTT: the butt plate's middle, rifle units: tools/blender/v3_type87.py's frame), so it stays
## braced whatever the aim; TWO_HAND_GRIP only without it.
static var TWO_HAND_STOCK := Vector3(2.0, 3.3, -1.4)  # (the right shoulder's pocket, inside the pauldron's front)
const TWO_HAND_BUTT := Vector3(0.0, 1.0, 5.6)
static var TWO_HAND_TWIST := -0.45  # rad: the chest turned, left shoulder forward (- y: the front toward the right)
static var _two_cfg := _two_hand_cfg()
static var _two_log := "--twohandlog" in OS.get_cmdline_user_args()


## Tests: --twohand=gx,gy,gz,twist[,sx,sy,sz[,right elbow hint x,y,z[,left elbow hint x,y,z]]] (the grip, torso frame;
## the chest's turn, rad; the support, rifle units; the elbows' hints).
static func _two_hand_cfg() -> bool:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--twohand="):
			var v := a.substr(10).split_floats(",")
			TWO_HAND_GRIP = Vector3(v[0], v[1], v[2])
			TWO_HAND_TWIST = v[3]
			if v.size() >= 7:
				TWO_HAND_SUPPORT = Vector3(v[4], v[5], v[6])
			if v.size() >= 10:
				TWO_HAND_ELBOW_R = Vector3(v[7], v[8], v[9])
			if v.size() >= 13:
				TWO_HAND_ELBOW = Vector3(v[10], v[11], v[12])
			if v.size() >= 16:
				TWO_HAND_STOCK = Vector3(v[13], v[14], v[15])
	return true
var _sfist: MeshInstance3D  # (the left hand's closed fist round the barrel: V3 / Kagerou)


## The hand seated in its forearm's wrist block (the Developer 2026-11-12: "make sure the arm moves to try and accomodate the hands
## mounting block into the arms wrist mounting block, so the hand never juts out of the side"): arm_ik with its elbow put where the
## forearm runs straight up the hand's wanted turn (want: the hand's basis, torso frame; the hint kept a little so the elbow stays
## the side it was), then the forearm turned about its own length to the hand's roll. off: the hand's wrist off the forearm's grip
## point (the target's for the wrist). Returns arm_ik's [arm, forearm].
const WRIST_ELBOW_FOLLOW := 0.8  # of the elbow's hint taken from the seated forearm (the rest the pose's own hint)
const WRIST_BEND_MAX := 0.17  # rad (10 deg): the most the hand bends off the forearm's line at the wrist


static var _wrist_old := "--wrist=old" in OS.get_cmdline_user_args()  # (the hand turned at the wrist as before: comparisons)


## A rifle round going out (arm 0 left, 1 right; -1 alternates): recoil and a muzzle flash. `heavy`: the
## kick's size (the 120 mm slug: SLUG_KICK, the arm and shoulder thrown back hard, the elephant gun).
const SLUG_KICK := 2.6


static var _mag_boxes := {}  # magazine size -> [body BoxMesh, band BoxMesh]


static var _mag_mat_cache := {}  # livery material -> its copy with the surface detail


## Swing the pintles toward stowed or deployed (see pose_pintle). Deployed, the yokes cancel the
## body's lean so the barrels stay near level in the glide. Recoil and the muzzle flash decay
## here. A wrecked torso takes them with it.
var pyl_level := 0.0  # degrees the body leans forward (the gun pylons' hinges take it back out)
static var PYL_LEVEL_K := 1.0  # (tests: --pyllevel=<k>, MechModel._init)
var pyl_clamp := PackedFloat32Array([0.0, 0.0])  # (V3 / k89: each pylon's clamp run up its rail, 0..1: MechV3.pose_t87)
var pyl_rem := PackedFloat32Array([0.0, 0.0])  # (and how far its gun still has to go forward, m: FpArms)
## PINTLE AUTO (Weapons.toggle_pintle_auto, the Developer 2026-11-17): each gun pylon's own aim (a world direction; ZERO: the
## machine's aim as ever) and where it's to swing to (its own layout, or along the overhead -> SIDE -> REAR row: MechV3.JIAN_CHAIN),
## where on the row it is (u) and how far out of its own layout onto it (k: MechV3._jian_slot).
var pyl_auto_dir: Array = [Vector3.ZERO, Vector3.ZERO]
var pyl_slot := PackedFloat32Array([-1.0, -1.0])  # (MechV3.AUTO_HOME: its own; else u along MechV3.JIAN_CHAIN)
var pyl_slot_u := PackedFloat32Array([0.0, 0.0])
var pyl_slot_k := PackedFloat32Array([0.0, 0.0])
var _v3_pkey := [Vector4.INF, Vector4.INF]  # (V3 / k89: each pylon's pose last applied: _pose_pintles)
var _v3_mkey := [Vector4.INF, Vector4.INF]  # (and the key its one-mesh-or-pieces choice was last made for)


static var _stump_mesh: ArrayMesh
static var _arc_mat: StandardMaterial3D


static var _pint_cache := {}
static var _pint_mat: ShaderMaterial


# The gun's finishes (shaders/gun_metal.gdshader reads them from CUSTOM0.x): each primitive in
# _pintle_meshes names one (default GF_BODY).
const GF_PLAIN := 0  # no surface detail
const GF_BODY := 1  # parkerised: grain, bolt rows, worn corners
const GF_RECEIVER := 2  # GF_BODY with the seam, access plate and stencils on its flanks
const GF_SHROUD := 3  # parkerised tube with cooling slots on its flanks
const GF_TUBE := 4  # blued barrel steel (heat tint, glow)
const GF_BRAKE := 5  # machined, soot from the ports, a dark ring round the bore
const GF_RING := 6  # machined collars, ribs, pins: turned rings, bright worn edges
const GF_PAINT := 7  # livery paint, chipped at the edges
const GF_COVER := 8  # painted armour cover: chevrons and KEEP CLEAR on top
const GF_DRUM := 9  # the magazine: parkerised, the ammunition band on its faces
const GF_BORE := 10
const GF_LENS := 11  # the sight's glass


## A bare hand at the palm (the rifle node's place), hidden until set_unarmed: the palm facing the
## body, four fingers relaxed and half curled in, the thumb forward, an armoured plate on the back.
## Its own node (one draw while it shows), left out of the far silhouette.
## Degrees the bare hand is tipped in toward the body on its wrist, about the machine's front-back axis (the Developer 2026-11-12:
## "the hand, fore arm etc are all parallel, but in ours the hand is not parallel it flares outwards", his lines on the front view,
## art-inbox/hand lines.png: the F-4's hand about 19 degrees further out than its forearm; -19 lines them up). Tests: --barehandtilt=<deg>.
const BARE_HAND_TILT := -19.0
static var _bht := NAN


## Two-bone IK for arm i: the palm (the rifle node) to `hand` (torso frame), the elbow toward `hint`.
## [upper arm basis (torso frame), forearm basis (arm frame)].
static var _sbh_test := Vector3.INF
static var _sbh_hint := SHIELD_BLOCK_HINT


# --- Rigid parts: every box on a part is merged into ONE vertex-coloured mesh (one draw) ---
# _box/_tri only record a primitive on its part; _merge_parts builds (or takes from the cache:
# same paint, same meshes) one ArrayMesh per part with the shared armour shader. A far
# silhouette (the whole machine as one mesh, upright and in the glide) stands in past LOD_FAR.

## Metres from the viewing camera: past lod_far the one-mesh silhouette; past lod_mid the small
## fittings (see _mid_lod) drop out. Both set by the graphics quality (main.gd, Game.QUALITY).
static var lod_far := 700.0
static var lod_mid := 230.0
const PATTERN_SCALE := 1.0 / 6.0  # Livery's camo: one 16 px tile per 6 m, projected per box face
static var _armour_shader: Shader
static var _armour_mats := {}  # [pattern texture (or null), clean] -> ShaderMaterial
static var _part_cache := {}  # paint key + part index -> ArrayMesh
static var _sil_cache := {}  # paint key -> [upright, glide] silhouettes
const TsfPaint := preload("res://scripts/tsf_paint.gd")
static var keep_parts := false  # (the hangar, round its own build: what each part is made of is kept, so it can be painted as it stands: repaint)
var _kept := {}  # a merged part's MeshInstance3D -> its _items
var _items := {}  # part Node3D -> [[kind, size, Transform3D in the part frame, Color (alpha: box kind)]]
var _part_mis: Array[MeshInstance3D] = []  # the merged armour, one per part (no stubs)
var _sil: MeshInstance3D
var _sil_meshes: Array = []
var _far := false


## TSF TEXTURES (the Developer 2026-10-15: an option): the GPT surface textures (the Kagerou's surf_tex)
## on or off, for every machine, live (Game.set_tsf_textures; saved as [display] tsf_textures).
static var surf_on := true


static var detail_off := "--tsf-detail=off" in OS.get_cmdline_user_args()


## PER-PIXEL NEAR (the Developer 2026-11-11, "why does it look so much nicer in Blender": the armour is vertex-lit for weak PCs,
## so a big flat plate shades flat, no highlight moving over it): a machine within pp_near m of the camera (the distance scaled
## by the zoom, as MechV3.unit_lod's: zoomed in, nearer) draws its armour with pp_material, the same shader with no
## vertex_lighting (mech.gdshader MECH_PP: its highlights per pixel, a glossy finish's less rough); past it (with a little
## hysteresis) the vertex-lit one. One distance check a frame (in _far_lod), the swap only on a change.
## SUPERSEDED in the sortie (2026-11-12): PER-PIXEL LIGHTING (scripts/lit_mode.gd) turns mech.gdshader itself into this code on
## every machine from MODEL DETAIL SHORT up (none at SHORTEST), so main.gd sets pp_near 0 (no swaps); the Grey Room keeps 70 (the twin
## then the same code). --tsf-pp=off: never, --tsf-pp=all: every machine (A/B tests).
static var pp_near := 70.0
const PP_FOV := 70.0
static var pp_mode := ""
static var _pp_shader: Shader
static var _pp_twin := {}  # armour material -> its per-pixel twin
static var _pp_back := {}  # the twin -> its armour material
var _pp := false


# --- Surface detail per part: instance uniforms on the merged meshes (no extra materials) ---
## Damage parts (PilotMech.parts) that scorch the model parts they cover.
const DAMAGE_PARTS := ["torso", "head", "l_arm", "r_arm", "l_leg", "r_leg", "l_jump", "r_jump"]
var _dmg_mis := {}  # damage part -> [MeshInstance3D]
var _dmg := {}  # damage part -> the wear last set (0-1, in 0.05 steps)
## THE DEAD LEG (the Developer 2026-11-03: "a leg non functional at 10% but still attached ... it drags"): a leg worn
## to its floor (PilotMech.LEG_FLOOR: wear 0.9) walks as dead weight, dragged: DRAG_POSE thigh back / knee / foot
## pitch in the world / out (degrees, on the key pose), the pelvis leant DRAG_LEAN degrees toward it.
const DRAG_POSE := Vector4(-24.0, 12.0, -42.0, 4.0)
const DRAG_LEAN := 5.0


## Heavy damage (the Developer 2026-10-16): a limb past DMG_FX_FROM wear smokes, and sparks crackle off
## it, more the worse it is (the jump units have their own). A lost part's go with it.
const DMG_FX_FROM := 0.7
const DMG_FX_PARTS := ["head", "torso", "l_arm", "r_arm", "l_leg", "r_leg"]
var _dmg_fx := {}  # damage part -> [smoke, smoke, spark, phase], made the first time it gets that bad


## The custom-array format the armour's CUSTOM0 (face size, seed, facing) is stored in.
const CUSTOM0_FLAGS := Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT


# --- Mid LOD (graphics quality): built from whatever the parts are, not by hand --------------
# Every merged part mesh gets a mid LOD (MeshLod: its biggest boxes, from its own vertices; the
# renderer switches to it by on-screen size, per part, no script cost), and every small fitting
# (anything under FITTING_SIZE across that isn't armour: magazines on the rack, decals, pintle
# brackets...) gets visibility_range_end = lod_mid, so the renderer drops it past that with no
# script involved. Colours and livery are untouched (the same vertices, the same material).
const FITTING_SIZE := 2.0
static var _lod_meshes := {}  # merged part mesh -> its copy with a mid LOD
static var use_mid_lod := not "--lod=off" in OS.get_cmdline_user_args()  # (= Game.mid_lod)
var _fittings: Array[GeometryInstance3D] = []
var _fit_range := -1.0
var _fit_zoom := false  # (the fittings' view range lifted while seen through the zoom)


# --- Knock-down and get-up: procedural poses on the existing pivots --------------------------
# The whole fall is in the hips (tilted about a horizontal axis, lowered to the lying height) and
# the limbs; the model's own transform is left alone (the player's is the pilot's basis, a
# wingman's its node's), so whoever drives the model gives it a level, yaw-only basis while
# down_active(). Keyframes as flat arrays (no allocation per frame):
#   [tilt deg, hips y, thigh L, thigh R, knee L, knee R, splay L, splay R,
#    arm L x, arm L z, arm R x, arm R z, forearm L, forearm R, torso pitch, head yaw, head pitch]
# (thigh and arm x: + swings forward; splay and arm z: + outward; knee: - bends; head yaw + to
# its left, pitch + up.) They're authored for a fall to its RIGHT (the right side underneath, the
# right arm the one that reaches, pushes or is pinned) and mirrored for one to its left.

## The next knock-down's kind: "blow" (a hit or a charge: staggers back, buckles, slams onto its
## back or side, flails, a heavy bounce), "legs" (both legs gone: onto one knee, then over onto its
## side) or "crash" (at speed: tumbles over and skids). A blow while moving fast becomes a crash.
## By cause (the Developer 2026-10-16; DOWN_SEQ): "pounce" (Tank-class leaping onto it: buckles under
## the weight, onto its knees, flattened face down reaching back for them; "pin" is the same),
## "swipe" (a Grappler-class's lateral swipe: thrown off its feet the way the club went, twisting,
## skids onto its side and front), "slam" (the Grappler-class's overhead club: crushed straight
## down onto its knees and flat on its face, spread-eagled), "ram" (a Destroyer-class's charge:
## jackknifed, thrown through the air and onto its back, legs up; face first when hit from behind)
## and "trample" (a Destroyer-class running it down: the legs swept from under it, slammed onto its
## back and pressed flat, an arm over the cockpit). Set it (and fall_from) before fallen.
var fall_kind := "blow"
## Where the hit came from (model frame; zero: unknown, it goes over backwards).
var fall_from := Vector3.ZERO
## The lethal knock-down (the breach to come): it never gets up; a struggle now and then.
var down_lethal := false
const RISE_TIME := 1.6  # the get-up (= PilotMech.PIN_RISE)
const DOWN_IMPACT := {"blow": 0.85, "pin": 1.0, "legs": 1.15, "crash": 1.1, "pounce": 1.0, "swipe": 0.75, "slam": 0.55,
	"ram": 0.95, "trample": 0.6}  # s: the hull hits the dirt
## The knock-down kinds (the network's and the flight recorder's codes: append only).
const FALL_KINDS := ["blow", "pin", "legs", "crash", "pounce", "swipe", "slam", "ram", "trample"]
var _dn_t := -1.0  # since the knock-down (s), -1 not down
var _rs_t := -1.0  # into the get-up (s), -1 not rising
var _dn_k := "blow"
var _dn_axis := Vector3.RIGHT  # the fall's tilt axis (model frame, horizontal)
var _dn_side := 1.0  # the side it goes over to (pin: the knee that goes down)
var _dn_y := 3.3  # the hips' height lying down
var _dn_basis := Basis()  # the hips' tilt as last drawn (the get-up starts from it)
var _dn_hy := 3.3
var _thumped := false
var _tw_cd := 0.0  # to the next struggle
var _tw := -1.0  # a struggle's progress (s)
var _burst := 0.0  # the jump units' assist on the get-up (0..1)
var _kf := PackedFloat32Array()  # this frame's pose, authored side (a fall to its right)
var _kf_a := PackedFloat32Array()
var _kf_b := PackedFloat32Array()
var _kf_o := PackedFloat32Array()  # ...as drawn (mirrored for a fall to its left)
var _kf_lie := PackedFloat32Array()  # the pose it lay in (the get-up starts from it)
var _dn_pose := 0  # how it lies: DN_BACK, DN_SIDE or DN_FRONT
var _dn_auto := false  # the hit's direction unknown: read it from the shove over the first moments
var _dn_p0 := Vector3.ZERO  # where it was when it went over (render space) ...
var _dn_v0 := Vector3.ZERO  # ...and how it was moving (heading frame)
var _dn_var := 0.0  # 0..1 per fall: small differences (head turn, which knee is up)
var _dn_seq := {}  # this fall's DOWN_SEQ entry (empty: blow, legs, crash)
var _dn_keys: Array = []  # ...its keyframes (the front variant's when it goes over forwards)
var _dn_spin := 0.0  # rad: how far the body turns about its own up through the fall (lands turned)
## A rig with "roll_to_back" (the A-10: the Developer 2026-11-07 "have a sideways fall end up tipping onto the back since it wouldnt balance on its
## side", "also a front face fall over too"): landed on its side or its face, it lies a moment, then rolls over onto its back (ROLL_T s)
## about its own length, and lies there.
const ROLL_WAIT := 0.7  # s after the impact
const ROLL_T := 1.3
var _rolled := false
var _roll_s := 0.0  # rolled: the spin about up that lays the back pose where the roll left it
var _roll_dir := 0.0  # the roll's way round (+1 / -1), picked as it starts
## The A-10's rotaries going over face down (the Developer 2026-11-07: "have the cannons pivoted forward for the front face crash so they dont clip
## the ground"), then side and back falls too: swung up on their pivots to lie along the body, out past its head, as it pitches over (and left so when it rolls onto its back).
## While it's down they're the fall's: A10Guns leaves them alone (down_active).
const A10_FOLD_DEG := 90.0
const A10_FOLD_RATE := 2.2  # /s
var _fold_front := false
var _a10_fold := 0.0
const KF_N := 17
const DN_BACK := 0
const DN_SIDE := 1
const DN_FRONT := 2
## Rifles in a downed TSF's fists: still gripped, along the forearm, a little off (loosely).
const DOWN_GRIP := Vector3(-95.0, 12.0, 0.0)
# The fall, the impact and lying there, per way it lands (see above for the layout).
const KF_BACK := [
	[16.0, 0.0, 26.0, 8.0, -48.0, -26.0, 8.0, 12.0, -15.0, 40.0, 5.0, 55.0, 45.0, 30.0, 8.0, 0.0, 12.0],  # staggered back, arms flung out for balance
	[88.0, 0.0, 20.0, 34.0, -30.0, -62.0, 12.0, 10.0, -40.0, 45.0, -30.0, 50.0, 25.0, 20.0, -6.0, 0.0, -18.0],  # hitting the dirt: arms back to break it, chin tucked
	[86.0, 0.0, 8.0, 30.0, -18.0, -55.0, 10.0, 3.0, 18.0, -25.0, -20.0, 35.0, 0.0, 8.0, 0.0, 28.0, -4.0]]  # on its back: one leg out, the other knee up and rolled in, one arm fallen across the body, the other out on the ground, head turned
const KF_SIDE := [
	[14.0, 0.0, 18.0, 32.0, -40.0, -55.0, 4.0, 12.0, 55.0, 35.0, 20.0, 60.0, 65.0, 20.0, 6.0, 0.0, -6.0],  # going over: the top arm flails, the other reaches for the ground
	[86.0, 0.0, 30.0, 20.0, -55.0, -35.0, 6.0, 8.0, 60.0, -20.0, 35.0, 80.0, 50.0, 15.0, 2.0, -10.0, -12.0],  # on impact: the under arm out along the ground, the top one dropping across
	[86.0, 0.0, 48.0, 14.0, -75.0, -28.0, 4.0, 6.0, 30.0, -35.0, 60.0, 15.0, 60.0, 80.0, 4.0, -22.0, -8.0]]  # on its side: the top leg drawn up, the top arm fallen across to the ground, the under arm folded under the head
const KF_FRONT := [
	[14.0, 0.0, -8.0, 24.0, -14.0, -52.0, 4.0, 6.0, 50.0, 25.0, 58.0, 22.0, 30.0, 28.0, -8.0, 0.0, 15.0],  # pitched forward, arms out to catch it
	[86.0, 0.0, -4.0, 12.0, -20.0, -42.0, 6.0, 10.0, 82.0, 32.0, 88.0, 30.0, 55.0, 48.0, -4.0, 0.0, 22.0],  # braced on the arms as it lands
	[86.0, 0.0, 2.0, 16.0, -10.0, -38.0, 8.0, 12.0, 38.0, 48.0, 78.0, 22.0, 100.0, 62.0, 0.0, 30.0, 18.0]]  # face down, the head turned aside
## Dragged down (pin, legs): onto the right knee, the right arm reaching down, then over onto its side.
const KF_KNEEL := [18.0, 6.4, 30.0, 80.0, -55.0, -120.0, 6.0, 6.0, 60.0, 10.0, 35.0, 45.0, 70.0, 20.0, 10.0, 0.0, -10.0]
## A crash's tumble: limbs thrown about (the arms beat on top of it).
const KF_FLAIL := [0.0, 0.0, 30.0, 10.0, -50.0, -30.0, 18.0, 22.0, 45.0, 50.0, 25.0, 60.0, 50.0, 30.0, -8.0, 0.0, 0.0]
## The get-up: rolled onto the front with the weight on the right arm, gathering; pushed up on it,
## the right knee under, the left foot set; then up into the stance (worked out from it).
const KF_GATHER := [0.0, 2.9, 40.0, 30.0, -70.0, -60.0, 6.0, 6.0, 85.0, 8.0, 72.0, 18.0, 70.0, 40.0, 0.0, 0.0, 22.0]
const KF_PUSH := [0.0, 6.0, 55.0, 95.0, -95.0, -120.0, 4.0, 6.0, 30.0, 30.0, 45.0, 15.0, 50.0, 5.0, 6.0, 0.0, 15.0]

## Falls by cause (fall_kind, the Developer 2026-10-16): keyframes from the stance, each [time (s),
## ease, the pose (KF layout above)]; ease 0 smooth, 1 gathering speed (falling), 2 slowing (a
## blow's snap), 3 even. The pose's hips height: <= 0 below the standing height by that much, >= 50
## above it by (value - 100) (thrown through the air), otherwise metres. "dir": the way it goes
## over as authored (model frame: +z back, -z forward, +x its right, mirrored for the left);
## "turn": the most the body turns to go over the way it was hit (deg; 0: always this way);
## "twist": a turn of its own through the fall (deg, mirrored); "front": the keys for going over
## forwards instead (hit from behind); "bounce": the impact's bounce.
const DOWN_SEQ := {
	"pounce": {"pose": DN_FRONT, "dir": Vector3(0, 0, -1), "turn": 0.0, "twist": 18.0, "bounce": 0.4, "keys": [
		[0.18, 2, [18.0, -1.2, 35.0, 35.0, -60.0, -60.0, 6.0, 6.0, 120.0, 30.0, 40.0, 20.0, 90.0, 60.0, 25.0, 0.0, -20.0]],  # hit from above: hunched, an arm up at them
		[0.55, 0, [35.0, 5.4, 75.0, 85.0, -105.0, -115.0, 6.0, 6.0, 150.0, 40.0, 70.0, 10.0, 80.0, 20.0, 20.0, 0.0, -10.0]],  # driven onto its knees, the right arm out to the ground
		[1.0, 1, [84.0, 2.6, 0.0, 6.0, -12.0, -30.0, 10.0, 8.0, 160.0, 35.0, 60.0, 55.0, 40.0, 70.0, 0.0, 0.0, 20.0]],  # flattened face down
		[1.45, 0, [86.0, 2.6, 4.0, 14.0, -10.0, -45.0, 12.0, 8.0, 150.0, 40.0, -25.0, 30.0, 60.0, 60.0, 0.0, 35.0, 15.0]]]},  # one arm clawing ahead, the other reaching back for them
	"slam": {"pose": DN_FRONT, "dir": Vector3(0, 0, -1), "turn": 0.0, "twist": 12.0, "bounce": 0.3, "keys": [
		[0.12, 2, [10.0, -2.6, 70.0, 70.0, -120.0, -120.0, 12.0, 12.0, 130.0, 25.0, 130.0, 25.0, 110.0, 110.0, 35.0, 0.0, -35.0]],  # crushed down, the arms up over the head
		[0.32, 1, [45.0, 4.6, 95.0, 95.0, -125.0, -125.0, 10.0, 10.0, 90.0, 30.0, 90.0, 30.0, 40.0, 40.0, 25.0, 0.0, -20.0]],  # its knees hit, pitching forward
		[0.55, 1, [88.0, 2.4, 10.0, 10.0, -25.0, -25.0, 18.0, 18.0, 100.0, 70.0, 100.0, 70.0, 20.0, 20.0, 0.0, 0.0, 5.0]],  # flat on its face
		[0.95, 0, [88.0, 2.4, 0.0, 8.0, -8.0, -20.0, 20.0, 16.0, 120.0, 75.0, 80.0, 70.0, 30.0, 50.0, 0.0, -30.0, 10.0]]]},  # spread-eagled in the dirt
	"swipe": {"pose": DN_SIDE, "dir": Vector3(1, 0, 0), "turn": 0.0, "twist": -50.0, "bounce": 0.7, "keys": [
		[0.12, 2, [22.0, -0.4, 10.0, 45.0, -30.0, -40.0, 4.0, 30.0, 40.0, 70.0, 20.0, 20.0, 30.0, 50.0, 10.0, -30.0, 5.0]],  # struck: the legs knocked from under it, an arm flung out
		[0.45, 3, [60.0, 100.6, 30.0, 20.0, -50.0, -25.0, 15.0, 20.0, 90.0, 80.0, 60.0, 70.0, 40.0, 30.0, 5.0, -20.0, 15.0]],  # thrown, twisting
		[0.75, 1, [88.0, 4.0, 35.0, 15.0, -60.0, -30.0, 8.0, 6.0, 80.0, -20.0, 70.0, 85.0, 30.0, 20.0, 0.0, -15.0, -10.0]],  # down on its side and front
		[1.2, 0, [88.0, 4.0, 50.0, 12.0, -80.0, -25.0, 4.0, 6.0, 50.0, -40.0, 80.0, 90.0, 70.0, 40.0, 4.0, -25.0, -5.0]]]},  # skidded to a stop
	"ram": {"pose": DN_BACK, "dir": Vector3(0, 0, 1), "turn": 100.0, "twist": 0.0, "bounce": 1.0, "keys": [
		[0.12, 2, [25.0, -0.3, 55.0, 45.0, -30.0, -25.0, 6.0, 8.0, 80.0, 30.0, 70.0, 25.0, 20.0, 30.0, 35.0, 0.0, -30.0]],  # punched: jackknifed over the blow
		[0.5, 3, [70.0, 102.0, 60.0, 30.0, -50.0, -20.0, 15.0, 20.0, 30.0, 70.0, 10.0, 80.0, 30.0, 20.0, 10.0, 0.0, 0.0]],  # thrown through the air
		[0.95, 1, [100.0, 3.2, 75.0, 50.0, -40.0, -20.0, 10.0, 14.0, -40.0, 60.0, -30.0, 75.0, 20.0, 10.0, -8.0, 0.0, -25.0]],  # onto its back, shoulders first, the legs up
		[1.5, 0, [86.0, 3.3, 20.0, 45.0, -15.0, -80.0, 14.0, 6.0, -10.0, 70.0, 40.0, -10.0, 30.0, 80.0, 0.0, 25.0, 0.0]]],  # on its back, a knee up, an arm across
		"front": [
		[0.12, 2, [15.0, -0.3, -20.0, -10.0, -40.0, -30.0, 6.0, 6.0, -40.0, 30.0, -35.0, 35.0, 30.0, 30.0, -20.0, 0.0, 30.0]],  # whiplash: arched back, the arms thrown behind
		[0.5, 3, [55.0, 101.5, -10.0, 10.0, -60.0, -30.0, 10.0, 10.0, 110.0, 30.0, 100.0, 25.0, 20.0, 30.0, 0.0, 0.0, 20.0]],  # thrown forward, the arms out to catch it
		[0.95, 1, [88.0, 2.7, 0.0, 10.0, -20.0, -40.0, 8.0, 10.0, 70.0, 45.0, 90.0, 30.0, 60.0, 40.0, -4.0, 0.0, 20.0]],  # face first into the dirt
		[1.5, 0, [86.0, 2.7, 2.0, 16.0, -10.0, -38.0, 8.0, 12.0, 38.0, 48.0, 78.0, 22.0, 100.0, 62.0, 0.0, 30.0, 18.0]]]},
	"trample": {"pose": DN_BACK, "dir": Vector3(0, 0, 1), "turn": 100.0, "twist": 0.0, "bounce": 0.5, "keys": [
		[0.15, 2, [30.0, -1.0, 50.0, 65.0, -20.0, -35.0, 10.0, 6.0, 60.0, 50.0, 40.0, 60.0, 40.0, 30.0, 20.0, 0.0, -10.0]],  # the legs swept out from under it
		[0.6, 1, [90.0, 3.0, 30.0, 40.0, -20.0, -35.0, 14.0, 12.0, -20.0, 60.0, -10.0, 65.0, 20.0, 30.0, -6.0, 0.0, -20.0]],  # slammed onto its back
		[0.85, 2, [88.0, 2.8, 5.0, 12.0, -8.0, -15.0, 22.0, 18.0, 10.0, 80.0, 100.0, 30.0, 15.0, 120.0, 0.0, 30.0, -10.0]],  # pressed flat, an arm over the cockpit
		[1.3, 0, [87.0, 2.9, 8.0, 30.0, -10.0, -60.0, 18.0, 10.0, 0.0, 75.0, 70.0, 25.0, 25.0, 110.0, 0.0, 35.0, -5.0]]],
		"front": [  # (run down from behind: trodden flat on its face)
		[0.12, 2, [10.0, -2.6, 70.0, 70.0, -120.0, -120.0, 12.0, 12.0, 130.0, 25.0, 130.0, 25.0, 110.0, 110.0, 35.0, 0.0, -35.0]],
		[0.32, 1, [45.0, 4.6, 95.0, 95.0, -125.0, -125.0, 10.0, 10.0, 90.0, 30.0, 90.0, 30.0, 40.0, 40.0, 25.0, 0.0, -20.0]],
		[0.6, 1, [88.0, 2.4, 10.0, 10.0, -25.0, -25.0, 18.0, 18.0, 100.0, 70.0, 100.0, 70.0, 20.0, 20.0, 0.0, 0.0, 5.0]],
		[1.0, 0, [88.0, 2.4, 0.0, 8.0, -8.0, -20.0, 20.0, 16.0, 120.0, 75.0, 80.0, 70.0, 30.0, 50.0, 0.0, -30.0, 10.0]]]},
}


func _start_down() -> void:
	var was_down := _dn_t >= 0.0 or (_rs_t >= 0.0 and _rs_t < 0.05)
	_rs_t = -1.0
	_tw = -1.0
	_tw_cd = randf_range(2.5, 4.5) if down_lethal else randf_range(0.3, 1.0)  # (pinned: it fights at once)
	if _kf.size() != KF_N:
		_kf.resize(KF_N)
		_kf_o.resize(KF_N)
		_kf_a.resize(KF_N)
		_kf_b.resize(KF_N)
		_kf_lie.resize(KF_N)
	var nk := fall_kind if fall_kind in DOWN_IMPACT else "blow"
	if nk == "pin":
		nk = "pounce"  # (the old name: Tank-class on it)
	if was_down:
		# Already lying there (pinned, then swamped): it stays down as it lies (in the fall it had).
		_dn_t = float(DOWN_IMPACT[_dn_k]) + 0.6
		_thumped = true
		_dn_auto = false
		return
	_dn_k = nk
	_dn_t = 0.0
	_thumped = false
	_rolled = false
	_roll_dir = 0.0
	_fold_front = false
	_dn_var = randf()
	if _dn_k == "blow" and Vector2(_vloc.x, _vloc.z).length() > 25.0:
		_dn_k = "crash"
	_dn_side = -1.0 if randf() < 0.5 else 1.0
	var d := Vector3(_dn_side, 0.0, 0.3)  # which way it goes over (model frame)
	_dn_auto = false
	_dn_seq = DOWN_SEQ.get(_dn_k, {})
	_dn_spin = 0.0
	if not _dn_seq.is_empty():
		var f := Vector3(fall_from.x, 0.0, fall_from.z)
		var a: Vector3 = _dn_seq["dir"]
		if float(_dn_seq["turn"]) <= 0.0:
			# Always the authored way; a side fall to the side away from the hit (the club's way).
			d = a
			if absf(a.x) > 0.5:
				d = Vector3(-signf(f.x) if f.length() > 0.1 and absf(f.x) > 0.05 else _dn_side, 0.0, 0.0)
		elif f.length() > 0.1:
			d = -f
		else:
			d = a  # (unknown: read from the shove over the first moments, as a blow's)
			_dn_auto = true
			_dn_p0 = global_position if is_inside_tree() else position
			_dn_v0 = _vloc
		_set_fall_dir(d)
		return
	if _dn_k == "blow":
		var f := Vector3(fall_from.x, 0.0, fall_from.z)
		if f.length() > 0.1:
			d = -f
		else:
			# Unknown: as the shove takes it (read over the first moments: _down_anim); till then
			# a likely guess, mostly over backwards, sometimes onto a side or forward.
			var r := randf()
			d = Vector3(_dn_side * 0.25, 0.0, 1.0) if r < 0.55 else (Vector3(_dn_side, 0.0, 0.2) if r < 0.9 else Vector3(_dn_side * 0.25, 0.0, -1.0))
			_dn_auto = true
			_dn_p0 = global_position if is_inside_tree() else position
			_dn_v0 = _vloc
	elif _dn_k == "crash":
		d = Vector3(_dn_side, 0.0, 0.0)
	_set_fall_dir(d)


## The way it goes over (model frame, horizontal): the tilt axis, the side and how it'll lie.
func _set_fall_dir(d: Vector3) -> void:
	d = d.normalized()
	if not _dn_seq.is_empty():
		_seq_fall_dir(d)
		return
	if absf(d.x) > 0.05:
		_dn_side = signf(d.x)
	_dn_axis = Vector3.UP.cross(d).normalized()
	if _dn_k != "blow" or absf(d.x) > 0.6:
		_dn_pose = DN_SIDE
	else:
		_dn_pose = DN_BACK if d.z >= 0.0 else DN_FRONT
	# Lying on the back pack, the side (a shoulder) or face down.
	_dn_y = 4.4 if _dn_pose == DN_SIDE else (3.3 if _dn_pose == DN_BACK else 2.7)


## A DOWN_SEQ fall's way over: its keys (forwards: the "front" ones), the side it's mirrored to, and
## the turn of the body that puts the authored fall along d (up to "turn"), plus its own twist.
func _seq_fall_dir(d: Vector3) -> void:
	var a: Vector3 = _dn_seq["dir"]
	_dn_keys = _dn_seq["keys"]
	_dn_pose = int(_dn_seq["pose"])
	if _dn_seq.has("front") and a.z > 0.5 and d.z < -0.35:
		_dn_keys = _dn_seq["front"]
		_dn_pose = DN_FRONT
		a = Vector3(0, 0, -1)
	if absf(a.x) > 0.5:
		_dn_side = signf(d.x) if absf(d.x) > 0.05 else _dn_side
		a = Vector3(_dn_side, 0.0, 0.0)
	var lim := deg_to_rad(float(_dn_seq["turn"]))
	var turn := clampf(atan2(a.cross(d).y, a.dot(d)), -lim, lim)
	d = Basis(Vector3.UP, turn) * a
	var tw := deg_to_rad(float(_dn_seq["twist"])) * _dn_side
	if absf(a.x) < 0.5:
		tw = deg_to_rad(float(_dn_seq["twist"])) * (_dn_var * 2.0 - 1.0)  # (over the front or back: a little either way)
	_dn_spin = turn + tw
	_dn_axis = Vector3.UP.cross(d).normalized()
	_dn_y = _seq_y(float(((_dn_keys.back() as Array)[2] as Array)[1]))


## Hips height of a DOWN_SEQ pose's value (see DOWN_SEQ).
func _seq_y(v: float) -> float:
	if v <= 0.0:
		return _hip_h + v
	return _hip_h + v - 100.0 if v >= 50.0 else v


func _start_rise() -> void:
	if _dn_t < 0.0:
		return
	_dn_t = -1.0
	_rs_t = 0.0
	_dn_basis = hips.basis
	_dn_hy = hips.position.y
	for i in KF_N:
		_kf_lie[i] = _kf[i]


# --- BETA clinging to this mech (seen by everyone else), and the wreck ---

## Where clingers sit, by the part they hold (Swarm.CLING_PARTS order: what their bites eat):
## [node, local offset, up (out of the plating), front (where its face points), hold] for the 1st, 2nd
## ... on that part (Swarm.CLING_CAP of them). Nodes: "torso", "head", "arm" / "fore" / "leg" / "shin" /
## "unit" (the left one; the right's are these mirrored). The hold (BetaMeshes.CLING_*, the Developer
## 2026-10-16: wrapped round by where it is): flat on the chest and back, round the arms (climbing them,
## the face to the shoulder), round the thighs and shins, astride the head raking the visor, on a jump
## unit's side hooked over its top. The offsets ray-cast onto the Kagerou's own parts (each hold's hull
## at its origin: BetaMeshes.CLING_HULL_Y etc. at CLING_SCALE x the Tank-class's size). Each one eats
## where it sits (the swarm shader's munch: BetaMeshes.chew_mat), on its own cycle; here only the scraps
## it tears off (timed to its bite, Gore.scrap) and the bite scar it leaves growing on the plating.
const CLING_AT := [
	[["torso", Vector3(0, 3.2, -3.44), Vector3(0, 0, -1), Vector3(0, 1, 0), BetaMeshes.CLING_FLAT],
		["torso", Vector3(0, 3.0, 3.79), Vector3(0, 0, 1), Vector3(0, 1, 0), BetaMeshes.CLING_FLAT],
		["torso", Vector3(-1.5, 2.3, -3.04), Vector3(0, 0, -1), Vector3(-0.7, -0.7, 0), BetaMeshes.CLING_FLAT],
		["torso", Vector3(1.5, 2.3, -3.04), Vector3(0, 0, -1), Vector3(0.7, -0.7, 0), BetaMeshes.CLING_FLAT]],
	[["head", Vector3(0, 2.33, -0.2), Vector3(0, 1, 0), Vector3(0, 0, -1), BetaMeshes.CLING_HEAD]],
	[["arm", Vector3(-1.44, -1.7, 0), Vector3(-1, 0, 0), Vector3(0, 1, 0), BetaMeshes.CLING_LIMB],
		["fore", Vector3(-1.56, -2.5, 0), Vector3(-1, 0, 0), Vector3(0, 1, 0), BetaMeshes.CLING_LIMB]],
	[],
	[["leg", Vector3(0, -2.2, -2.2), Vector3(0, 0, -1), Vector3(0, 1, 0), BetaMeshes.CLING_LEG],
		["shin", Vector3(0, -2.8, -2.0), Vector3(0, 0, -1), Vector3(0, 1, 0), BetaMeshes.CLING_LEG]],
	[],
	[["unit", Vector3(-1.41, 0.4, 0.5), Vector3(-1, 0, 0), Vector3(0, 1, 0), BetaMeshes.CLING_EDGE],
		["unit", Vector3(-0.2, 2.37, 0.5), Vector3(0, 1, 0), Vector3(0, 0, -1), BetaMeshes.CLING_FLAT]],
	[],
]
## A breach's drag-out (BreachScene: set_hatch_clear): the torso's spots on the chest, round the
## hatch, swapped for these on the back, so the one at the hatch (the drag-out's own) is the only one there.
const CLING_CLEAR := {0: ["torso", Vector3(-1.4, 4.4, 4.28), Vector3(0, 0, 1), Vector3(-0.3, 1, 0), BetaMeshes.CLING_FLAT],
	2: ["torso", Vector3(1.4, 4.4, 4.28), Vector3(0, 0, 1), Vector3(0.3, 1, 0), BetaMeshes.CLING_FLAT],
	3: ["torso", Vector3(0, 1.4, 2.04), Vector3(0, 0, 1), Vector3(0, -1, 0), BetaMeshes.CLING_FLAT]}
## The parts in the order a count with no parts sent (an old message, a test) fills them.
const CLING_ORDER := [0, 4, 5, 2, 3, 6, 7, 0, 1, 0, 4, 5, 2, 3, 6, 7, 0]
const CLING_SCALE := 0.9
## At most this many clinging Tank-class DRAWN on a machine, one per part first (set_clingers); the load, the bites and the
## HUD's count are all of them (the Developer 2026-11-20 #4: "huge mob on me" ... "fewer visually since they all clipping
## through each other": 12 drawn on a downed machine piled into one another).
const CLING_DRAW_MAX := 6
const SCAR_GROW := 14.0  # s of chewing for a bite scar to reach full size
var _clingers: Array[MeshInstance3D] = []
var _cling_spot: Array[Vector2i] = []  # per clinger: (part, its place on that part)
var _chew_s: PackedFloat32Array = []  # each clinger's place in its cycle last frame
var _chew_t: PackedFloat32Array = []  # seconds each one has chewed where it is
var _scars := {}  # spot key -> MeshInstance3D: they stay once chewed
var hatch_clear := false
static var _cling_mesh: Mesh
static var _scar_mesh: Mesh
static var _scar_mat: StandardMaterial3D


## Blown apart (a self-destruct: TsfDebris.breakup has flung its parts): nothing of it is drawn
## any more, near or far (the pieces are TsfDebris's own).
var blown := false


# --- Boarding hooks: the chest hatch, the cockpit block and the boarding lift ---------------
# A small API kept apart from the rest of the model (Embark in embark.gd drives it for the
# player's machine; RemotePilot from the network state bits). Any other model style (the "v2"
# merged-mesh build) only has to provide the same three named pivots and these calls:
#   hatch_pivot   "HatchPivot": the chest hatch (the V prow), hinged along its top edge; it swings
#                 up and forward into an awning as set_hatch() goes 0 -> 1
#   cockpit_block "CockpitBlock": the pilot's armoured block; it slides out of the chest bay once
#                 the hatch is most of the way open (the last 60 % of set_hatch)
#   lift          "BoardingLift": two telescoping rails and a platform hung under the block's
#                 front lip, always plumb; set_lift() lowers the platform from the sill (0) to
#                 the ground under it (1). Hidden while stowed.
#   entry_point() / lift_point(): render-space (global) points the pilot figure walks to.
# Everything here is cosmetic: nothing feeds back into flight, aim or the cockpit view.

const HATCH_HINGE := Vector3(0, 4.3, -1.55)  # torso frame: the top edge of the prow
const HATCH_OPEN_DEG := 105.0
const BLOCK_SHUT := Vector3(0, 3.0, -0.3)  # torso frame: the cockpit block inside the chest...
const BLOCK_OUT := Vector3(0, 2.85, -1.85)  # ...and slid out through the bay
const LIFT_MOUNT := Vector3(0, -0.8, -1.25)  # block frame: under its front lip
const LIFT_STOWED := 0.12  # m the platform hangs under the mount when stowed
const LIFT_SEGS := 3
var hatch_pivot: Node3D
var cockpit_block: Node3D
var lift: Node3D
var _lift_segs: Array[Node3D] = []
var _lift_deck: Node3D
var _no_sil: Array[Node3D] = []  # parts left out of the far silhouette (the lift)
var hatch_open := 0.0  # as last set (0 shut .. 1 open)
var hatch_bolt: Node3D  # (a rig with "hatch_slide": the hatch's fastening bolt, on the hatch: MechV3.plates' "hbolt")
var hatch_rail: Node3D  # (and the rails it slides out on, on the torso: "hrail"; they slide with it, it hinges on their tips)
var _hatch_rest := Vector3.ZERO  # (the hatch pivot shut: a sliding hatch's rails run from here)
var lift_extend := 0.0  # as last set (0 stowed .. 1 on the ground)


## 0 shut .. 1 open: the hatch swings up; the cockpit block slides out over the last 60 %.
## A rig with "hatch_slide" (the F-4's chest nose, the Developer 2026-11-11) opens in beats instead (HATCH_BEATS): its fastening
## bolt backs out by "hatch_bolt", the hatch slides out by "hatch_slide" on its rails, it hinges up "hatch_deg", and the block,
## "block_drop" of its way down in its room first (to "block_out"'s height), then out to "block_out" (torso frame).
const HATCH_BEATS := [Vector2(0.0, 0.14), Vector2(0.12, 0.32), Vector2(0.3, 0.64), Vector2(0.5, 0.88)]  # bolt, slide, hinge, block (of set_hatch's 0..1)


## A rig with "ladder" (the F-16's, the Developer 2026-11-11: "a simple telescoping ladder (not a full elevator)"): in place of the
## lift, a ladder hung plumb from its head on the torso ("ladder", torso frame) beside the nose's gap, LADDER_SECS sections that
## run out of each other down to the ground as set_lift() goes 0 -> 1; _lift_deck (unseen) is its foot, where the pilot stands.
const LADDER_SECS := 5
const LADDER_LEN := 3.0  # m, each section
const POLE_GROUND_UP := 1.5  # m: ground under the pole's foot up to this over the feet is what it comes down to (MechModel._pole_ground)


# --- The eject door (EJECTION v2, the Developer 2026-10-22: docs/cockpit_access_eject_rescue.md 2b) -------------
# The Kagerou's pack centre is its own part (tools/blender/k89_torso.py "door", on back_door at DOOR_PIVOT in the
# torso): shut, the same surface as the pack round it; blown, the tunnel behind it is open and the cockpit block is
# rammed back out through it (EjectPod). Other styles have no door: the block still flies, nothing is thrown.
const DOOR_PIVOT := Vector3(0, 2.65, 2.7)  # torso frame (k89_torso.py OFFS["door"])
var back_door: Node3D
var door_gone := false


# --- BOARDING B, the belly shaft hoist (the Developer 2026-10-23: docs/cockpit_access_eject_rescue.md, "the Developer
# picked boarding B") ------------------------------------------------------------------------------------------------
# The Kagerou's Blender build (tools/blender/k89_torso.py BELLY) has the lower V prow as two door leaves (bdoorl /
# bdoorr, each on belly_doors[i] at its hinge's middle), a winch over the cockpit block's front, and the hoist's cable
# (bcable: 1 m, scaled to the length paid out) and its stirrup and grip (bstirrup), both hung plumb from the fairlead.
#   set_kneel(k)              the boarding kneel: 0 standing .. 1 down on the left knee, the right knee up, the chest
#                             leaned KNEEL_LEAN forward (the right foot stays planted; _kneel_pose, laid over the gait)
#   set_board_b(doors, hatch, block)   the doors swing out, the hatch cracks HATCH_CRACK_DEG, the block backs
#                             BLOCK_BACK on its eject rails (each 0..1)
#   set_hoist(cable, ride)    cable 0 reeled in .. 1 the tread on the ground; ride 0 on the ground .. 1 at the sill
#   tread_point() / hoist_foot() / sill_point() / entry_point(): render-space points the pilot figure goes to
# Cosmetic, like the rest of the boarding hooks. A style without the parts (has_belly() false) keeps the old lift.
const BELLY_HINGE := [[Vector3(-0.42, 1.3, -1.75), Vector3(-0.6669, 2.13, -2.1331)], [Vector3(0.42, 1.3, -1.75), Vector3(0.6669, 2.13, -2.1331)]]  # per door (left, right): its hinge, bottom -> top (k89_torso.py)
const BELLY_DOOR_DEG := 95.0  # the leaves swing out forward on their outer front edges
const HATCH_CRACK_DEG := 18.0  # the hatch's lower edge clears the shaft's top
const BLOCK_BACK := 0.55  # m the block backs along its rails (its own +z: the eject rails, EjectPod)
const HOIST_FAIR := Vector3(0, 3.86, -1.0182)  # torso frame: the fairlead, on the shaft's line (k89_torso.py BELLY_FAIR)
const STIRRUP_TREAD := 1.37  # m from the cable's end (the clip) down to the tread's top
const STIRRUP_STAND := 0.14  # m the boots stand out in front of the cable (toward the machine's front)
const SILL_DROP := 0.15  # the ride stops with the tread this far under the block's floor: a step up into it
const KNEEL_R := Vector2(2.295, 3.716)  # the right ankle ahead of / below its hip joint, knelt (the mock's 95 / -122 deg)
const KNEEL_L := Vector2(-3.682, 4.465)  # the left ankle (behind; the knee on the ground)
const KNEEL_LEAN := -20.0  # degrees the chest leans forward over the knee (the shaft is plumb then)
const KNEEL_FOOT_L := -166.0  # the left foot's world pitch knelt: the instep flat on the ground
const KNEEL_DROP := 0.15  # m lower than the right leg's reach alone (the left knee's pad onto the ground)
var kneel := 0.0
var belly_doors: Array[Node3D] = []
var hoist_cable: Node3D
var hoist_stirrup: Node3D
var belly_open := 0.0  # as last set (the doors, 0 shut .. 1 open)
var hoist_cable_k := 0.0
var hoist_ride_k := 0.0
var _belly_lamp: OmniLight3D
var chest_decal: Node3D  # (the livery's chest decal sits across the doors: hidden while they're open)


## THE HANDS' CLOSE COMBAT FOR THE OTHER PLAYERS (docs/MP_AUDIT.md 2: "no remote picture at all for the knife, punches, the hand
## grab"): the arms' own state (HandGrab's and CqbKnife's: which hand, how far on, the palms' places, the chest's lean / crouch /
## twist, the knife's way) as CQB_NET floats on the end of the machine's state packet, only while any of it is on (and once more
## as it ends: none on the packet = hands at rest). [1 + 2 x grab side + 4 x (knife hand + 1), grab_w, grab_palm xyz, punch_w 0 1,
## punch_palm 0 xyz, 1 xyz, crouch, lean, twist, knife_dir xyz]
const CQB_NET := 19


static func cqb_net(m: MechModel) -> PackedFloat32Array:
	if m == null or (m.grab_w <= 0.001 and float(m.punch_w[0]) <= 0.001 and float(m.punch_w[1]) <= 0.001 and m.knife_hand < 0):
		return PackedFloat32Array()
	var p0: Vector3 = m.punch_palm[0]
	var p1: Vector3 = m.punch_palm[1]
	return PackedFloat32Array([float(1 + 2 * (m.grab_side & 1) + 4 * (clampi(m.knife_hand, -1, 1) + 1) + 16 * clampi(int(m.get_meta("held_kind", 0)), 0, 2)), m.grab_w, m.grab_palm.x, m.grab_palm.y, m.grab_palm.z,
		float(m.punch_w[0]), float(m.punch_w[1]), p0.x, p0.y, p0.z, p1.x, p1.y, p1.z, m.punch_crouch, m.punch_lean, m.punch_twist,
		m.knife_dir.x, m.knife_dir.y, m.knife_dir.z])


## The BETA a RemotePilot holds in its grabbing hand (kind 1 a Tank-class, 2 a Soldier-class, 0 none): the Tank-class mesh at
## the palm, as HandGrab._held_make draws it on its own machine (docs/MP_AUDIT.md: others saw an empty hand).
static func _cqb_held(m: MechModel, kind: int) -> void:
	var n := m.get_meta("held_net") as Node3D if m.has_meta("held_net") else null
	if kind == 0 or m.grab_side >= m.rifles.size():
		if n != null and is_instance_valid(n):
			n.queue_free()
		if m.has_meta("held_net"):
			m.remove_meta("held_net")
		return
	var rn: Node3D = m.rifles[m.grab_side]
	if n == null or not is_instance_valid(n):
		n = Node3D.new()
		rn.get_parent().add_child(n)
		var mi := MeshInstance3D.new()
		mi.mesh = BetaMeshes.tank()
		mi.material_override = BetaMeshes.chew_mat(77)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = Vector3(0.0, 0.2, -1.0)
		mi.scale = Vector3.ONE * HandGrab.HELD_SCALE * (0.8 if kind == 2 else 1.0)
		n.add_child(mi)
		m.set_meta("held_net", n)
	n.transform = rn.transform


## A RemotePilot's model from that block (data[o..]); o < 0: none came, the hands at rest.
static func cqb_net_apply(m: MechModel, data: PackedFloat32Array, o: int) -> void:
	var on := o >= 0 and data.size() >= o + CQB_NET and int(data[o]) & 1 == 1
	if not on:
		if m.has_meta("cqb_net"):
			m.remove_meta("cqb_net")
			m.grab_w = 0.0
			m.punch_w = [0.0, 0.0]
			m.punch_crouch = 0.0
			m.punch_lean = 0.0
			m.punch_twist = 0.0
			if m.knife_hand >= 0:
				MechV3.hold_knife(m, -1)
			_cqb_held(m, 0)
		return
	m.set_meta("cqb_net", true)
	var f := int(data[o])
	m.grab_side = (f >> 1) & 1
	var kh := ((f >> 2) & 3) - 1
	if kh != m.knife_hand:
		MechV3.hold_knife(m, kh)
	m.grab_w = clampf(data[o + 1], 0.0, 1.0)
	m.grab_palm = Vector3(data[o + 2], data[o + 3], data[o + 4])
	m.punch_w = [clampf(data[o + 5], 0.0, 1.0), clampf(data[o + 6], 0.0, 1.0)]
	m.punch_palm = [Vector3(data[o + 7], data[o + 8], data[o + 9]), Vector3(data[o + 10], data[o + 11], data[o + 12])]
	m.punch_crouch = data[o + 13]
	m.punch_lean = data[o + 14]
	m.punch_twist = data[o + 15]
	m.knife_dir = Vector3(data[o + 16], data[o + 17], data[o + 18])
	_cqb_held(m, (f >> 4) & 3)
