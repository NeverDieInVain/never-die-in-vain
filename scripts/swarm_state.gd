extends Node3D
## Part of swarm.gd, split by layer (tools/split_gd.py; docs/architecture/README.md).
## Layer 1 of 7: every member variable, constant, enum, signal and inner class
## Holds no behaviour of its own beyond what was moved here verbatim; the finished
## object is swarm.gd, which extends the top layer.

signal killed(kind: String, pos: Vector3)
signal latched_changed(slot: int, count: int)
signal player_hit(slot: int, part: String, amount: float, kind: String)
signal vaporised(count: int)
## Host: a dormant section of the broad front was promoted to real BETA (awake) or let go dormant
## again (StorySortie tells the clients: set_line_awake).
signal line_section(bi: int, awake: bool)

const ACTIVE_R := 340.0
const ACTIVATE_EVERY := 0.2  # seconds between checks for BETA breaking off the herd
const LOD_NEAR := 160.0  # individuals further than this from every pilot update every third tick
const LOD_FAR := 360.0  # ...and further than this, every sixth
## (2026-10-25, the FPS helper's report #2 find: ~300 broken off at the flight, 200+ within LOD_NEAR, every one stepped
## every tick at ~20 us: 3.7-4.7 ms a tick, 41 fps.) Between LOD_CLOSE and LOD_NEAR every second tick, gliding between
## (THE GLIDE: near a human it moves on at its last step's velocity); one mid-leap, coiled, swinging or down, every tick.
const LOD_CLOSE := 80.0
const LOD_BUSY := 4 | 8 | 2 | 32  # F_AIR | F_WIND | F_SWING | F_DOWN (their own state machines: every tick)
## At most this many individuals at once (the frame budget): past it, the rest stay in the
## formation's mass (drawn and animated by the shader, nearly free) until some die or fall behind.
const MAX_ACTIVE := 320
## The cap as it stands (MAX_ACTIVE unless a mission's pace sets its own: WaveDirector, a pace's "active_cap"; THE SEAWALL's
## hold, perf 2026-11-22: the cost is the BETA broken off and fighting, not how many are on the field). HUMAN_RESERVE's
## places stay the last of it: a lower cap trims the fights away from the humans first.
var max_active := MAX_ACTIVE
## THE MISSION'S OWN CAP (the Developer 2026-12-21: "allow raising the cap for 0.7.10"): a mission's "active_cap" (a custom mission's
## ACTIVE BETA rule, variant.gd), 0 none. It holds all mission long, over the paces' own. The host's CPU pays for them: a guest only
## draws puppets. CAP_MOST: a guest is sent SNAP_FAR_BUDGET far ones a snapshot (1,120 a second) and drops one not heard of for 4 s.
var mission_cap := 0
const CAP_MOST := 2000


## A mission's "active_cap" as flown: MAX_ACTIVE to CAP_MOST, or 0 (none set, or not a number).
static func own_cap(mission: Dictionary) -> int:
	var v = mission.get("active_cap", 0)
	return clampi(int(v), MAX_ACTIVE, CAP_MOST) if (v is float or v is int) and int(v) > 0 else 0
# (THE HUMAN'S SHARE, the Developer 2026-11-06, BEACHHEAD: "tank class here i couldnt actually target", "beta reinforcing the gate
# mouth seem to be unkillable as they move there": 245 BETA within 500 m of him and 3 broken off: a Tank-class in its formation's
# mass can't be hit or locked, and the AI and the army's fights had filled MAX_ACTIVE. The last HUMAN_RESERVE places only go to
# those within HUMAN_CLOSE_R of a human: the same total, so no dearer)
const HUMAN_RESERVE := 100
const HUMAN_CLOSE_R := 170.0
const NEAR_RANGE := 1600.0  # the default _lod_mid (boxes past it); see set_lod_ranges
const ENGAGE_R := 2600.0  # formations turn on the wing inside this (and slow to ENGAGED_ADVANCE)
const ENGAGED_ADVANCE := 0.25  # an engaged formation's pace, of its own: it keeps on for the line, slowly (2026-12-06; was a halt)

## Each kind's size against its model (the Developer 2026-10-16, rebalanced on the lore's comparison chart,
## art-inbox/beta/rescale.png): the Destroyer-class just under a TSF's head, the Grappler-class quite a
## bit smaller, the Tank-class a bit bigger (the Laser-class kept for its own rework). The meshes are
## drawn at it (swarm.gdshader kind_k) and every size in the game's own metres below follows it
## (KINDS h / r, the reaches, the hit volumes, the spacing): one number to tune a kind's size.
## BETA KINDS (0.7.10): this and the hp, speed, turn, attack and armour numbers below are data/beta_kinds.json's (BetaKinds,
## read once as this script loads; a mod can change them); the numbers in the code are the fallback, the same as the file's.
static var SIZE_K: Dictionary = BetaKinds.table("size", SIZE_K_GAME, ["tank", "warrior", "grappler", "destroyer"])
const SIZE_K_GAME := {"tank": 1.25, "warrior": 1.0, "grappler": 0.95, "destroyer": 1.0, "laser": 1.5}  # (Grappler 0.76 -> 0.95: the Developer 2026-10-16, too small next to the anime; Laser-class 1.0 -> 1.5, 5.5 m: the Developer 2026-10-22, from the lineup)
## (the model's own: what the shader's thresholds are in - body_h, leg_height, stride_len)
const KINDS_MODEL := {
	# The Tank-class: BetaMeshes.tank() at TANK_SCALE (3.5 m). scuttle / stride drive the shader's
	# tripod gait (rad/s, metres of foot swing), roughly matched to its ground speed.
	# (speed 8.5 -> 14, the scuttle with it: the Developer 2026-10-29, "Tank-class need help keeping up with
	# Grappler-class" - loose and hunting they fell far behind the 26 m/s Grappler-class, so you saw those and not them)
	# (speed 14 -> 22.2, 80 km/h, the lore's figure: the Developer 2026-12-02, "put it in, ill revert back if i dislike it". The legs
	# 1.22x faster (scuttle 19 -> 23.2) and each step 1.3x longer (stride 0.9 -> 1.17): together the speed's 1.59x, so the feet
	# slide no more than they did; the legs alone 1.59x faster "will look a bit funny". Before: 14.0 / 19.0 / 0.9)
	"tank": {"hp": 2.0, "speed": 22.2, "h": 3.65, "r": 4.25, "scuttle": 23.2, "leg": 0.75, "stride": 1.17},
	# The Soldier-class (h: the v2, 2.8 m to the dome: BetaMeshes.soldier_v2_on). speed 13 (was 17;
	# the Developer: "possibly need slowing down but not by too much or they fall behind the herd"):
	# the herd's mass advances 8-12 m/s (a formation's drift), the Tank-class runs 8.5, the
	# Grappler-class 26; 13 is the fastest mass advance and a little more, 1.5x the Tank-class, so a
	# broken-off Soldier-class still runs up through its herd, no longer racing at twice the
	# Tank-class. Its run plays at speed / stride (swarm.gdshader soldier_speed): no foot slide.
	"warrior": {"hp": 1.0, "speed": 13.0, "h": 2.8, "r": 2.6, "scuttle": 13.0, "leg": 0.35, "stride": 0.3},
	# The Grappler-class: BetaMeshes.grappler() (the v2: its body 10.5 m tall and ~16 m long, the
	# stalk off its rear to ~17 m; r: its body and splayed legs, the rear hump and the stalk's root
	# behind are a second circle, G_ABD_C / G_ABD_R).
	"grappler": {"hp": 6.0, "speed": 30.0, "h": 15.6, "r": 8.5, "scuttle": 6.5, "leg": 3.9, "stride": 2.2},
	# The Destroyer (BetaMeshes.destroyer): 17-18 m to the top of its frill-shield, 17 m wide (w)
	# across the body under it, ~22 m across the planted feet (r is the half-width the trample
	# uses), ~31 m from the frill's prow to the tail. A charger:
	# an explosive start (accel m/s2 off the mark, easing to accel_top m/s2 as it nears its top
	# speed: _d_accel; was a flat 5 m/s2, ~11 s to top, then 18 -> 6, ~5 s; now 28 -> 10, ~3.2 s: the
	# Developer, faster to its top speed, the top speed and the hit itself unchanged) to a top speed above a walking
	# TSF's run (PilotMech.RUN_SPEED 40) but below hover flight; it can barely turn at speed
	# (turn, deg/s) and only slowly (turn_slow, at D_CRAWL) once it has bled speed off (brake)
	# after overshooting.
	# (v12, 2026-10-14: the Developer's Meshy reference copied at 20.15 m: 35 m long, 23.5 m across
	# the feet and the crest's crown; hp 40 -> 60 with the damage zones (d_damage): it died too
	# easily to guns)
	"destroyer": {"hp": 60.0, "speed": 56.0, "h": 17.0, "r": 12.0, "w": 18.0, "len": 36.0, "accel": 28.0, "accel_top": 10.0, "brake": 5.0,
		"turn": 4.0, "turn_slow": 24.0, "scuttle": 9.0, "leg": 2.2, "stride": 1.3},
	"laser": {"hp": 3.0, "speed": 0.0, "h": 3.6, "r": 2.8, "scuttle": 2.0, "leg": 0.6, "stride": 0.2},  # (h: the v2, Tank-class size: BetaMeshes.laser)
}
## The kinds in the game's metres: KINDS_MODEL with h and r scaled by SIZE_K (hp, speed and the Destroyer-class's
## charge: data/beta_kinds.json's, BetaKinds.kind_row).
static var KINDS: Dictionary = _kinds_scaled()


static func _kinds_scaled() -> Dictionary:
	var out := {}
	for kk in KINDS_MODEL:
		var d: Dictionary = BetaKinds.kind_row(kk, KINDS_MODEL[kk])
		var f := float(SIZE_K.get(kk, 1.0))
		for key in ["h", "r", "w"]:
			if d.has(key):
				d[key] = float(d[key]) * f
		out[kk] = d
	return out


static var _HALF_H: Dictionary = _sized({"tank": 1.75, "warrior": 1.4, "grappler": 7.8, "destroyer": 8.5, "laser": 2.7})  # KINDS h / 2 (the Laser-class with its SIZE_K 1.5)
static var _RADIUS: Dictionary = _sized({"tank": 4.25, "warrior": 2.6, "grappler": 8.5, "destroyer": 12.0, "laser": 4.2})  # KINDS r (the Laser-class with its SIZE_K 1.5)
static var _HALF_H_TANK: float = float(_HALF_H["tank"])  # (the Tank-class's, for the per-tick loops: _fly, _tumble)


## Each kind's length at the game's own size, times a mod's size against it (SIZE_K / SIZE_K_GAME: 1.0 without one).
static func _sized(at_game: Dictionary) -> Dictionary:
	var out := {}
	for k: String in at_game:
		out[k] = float(at_game[k]) * (float(SIZE_K[k]) / float(SIZE_K_GAME[k]))
	return out
## Per-kind extras for the swarm shader (legs rippling down a row, how a corpse lies).
## (skin_kind / mouth_at: the new look's palette and where the blood runs from, swarm.gdshader.)
const SHADER_EXTRA := {"destroyer": {"leg_wave": 0.55, "bound": 1.0, "top_speed": 56.0, "corpse_kind": 2, "detail_m": 6.0, "skin_kind": 4, "mouth_at": Vector4(0, 5.5, -7.0, 3.0)},  # (mouth_at: v12, the face under the lens; the VAT material sets it too: BetaMeshes.d_vat_material)
	"tank": {"rig": 1, "skin_kind": 1}, "grappler": {"rig": 2, "corpse_kind": 1, "detail_m": 5.0, "skin_kind": 3, "mouth_at": Vector4(0, 13.2, -2.6, 2.6)},
	"warrior": {"skin_kind": 2, "mouth_at": Vector4(0, 1.98, -0.35, 0.3)},  # (the lore Soldier-class's grafted mouth)
	"laser": {"corpse_kind": 3, "skin_kind": 5, "mouth_at": Vector4(0, 0, 0, 0.0)}}  # (detail_m: the surface detail's tile, swarm.gdshader)
## How fast each kind can swing its heading round (deg/s). The Grappler-class pivots on the spot
## almost at once (it keeps its front and claws on you however you circle it); the small ones
## wheel round quickly but not instantly (their feet still carry them straight at you); the
## Destroyer has its own charge turning (KINDS turn / turn_slow).
static var TURN_DEG: Dictionary = BetaKinds.table("turn", {"tank": 150.0, "warrior": 200.0, "grappler": 450.0, "destroyer": 0.0, "laser": 0.0}, ["tank", "warrior", "grappler"])
## The Tank-class pounce, a jumping spider's: it stops, crouches low and trembles for
## WIND_MIN..WIND_MAX s (the tell: short and tight, but there to react to), then leaps: an
## explosive launch on a fast, flat, ballistic arc (LEAP_G: a heavy fall, no hang time) at where
## the mech will be, and slams on. After a leap that misses (or after letting go of a wrecked
## vehicle) it can't wind up again for LEAP_CD_MIN..LEAP_CD_MAX s. (The Developer, 2026-10-10:
## "faster, less floaty, shootable when pouncing". Was 0.5..0.9 s, 24 m/s2, <= 62 m/s.)
static var WIND_MIN: float = BetaKinds.num("tank.attack.wind_min", 0.42)
static var WIND_MAX: float = BetaKinds.num("tank.attack.wind_max", 0.7)
const WIND_SPREAD := 0.35  # s more the crouch may run: a pack that coiled together doesn't leap as one
const WIND_HIGH := 0.25  # s more crouch for a leap at the top of its reach (gathering itself)
static var LEAP_CD_MIN: float = BetaKinds.num("tank.attack.leap_cd_min", 4.0)
static var LEAP_CD_MAX: float = BetaKinds.num("tank.attack.leap_cd_max", 8.0)
## A leap latches on when its arc passes within this of the mech's body (7 m up its middle).
const LATCH_R := 9.2
const BODY_Y := 7.0  # the mech's body centre over its feet (what a leap aims at)
## The leap's reach: its centre rises at most LEAP_RISE_MAX over the ground it leaps from (a
## flea's spring: ~61 m/s straight up, ~1.0 s to the top). With LATCH_R that reaches a TSF whose
## feet are ~35 m up over the pack (LEAP_RISE_MAX + LATCH_R - BODY_Y: ATTN_REACH[0], the same sum);
## higher is out of reach (and in the Laser-class's sight: the squeeze). It measures from where it
## stands: a pack on a rise reaches higher. (26 till the Developer 2026-11-18, hovering ~31 m up: "higher
## jump height maybe": the claim reached 35.2 m but the leap only ~28 m, a dead band they massed under.)
const LEAP_RISE_MAX := 33.0
const LEAP_V_MAX := 84.0  # m/s: the fastest it ever leaves the ground (the long, flat leaps)
const LEAP_FLAT_V := 52.0  # m/s: the flat speed it aims to cover the gap at (LEAP_T_MIN..LEAP_T_MAX s in the air)
const LEAP_T_MIN := 0.32
const LEAP_T_MAX := 0.95
const LEAP_MIN_D := 10.0  # closer than this to a mech on (or near) the ground it bites instead
const LEAP_HIGH_AGL := 8.0  # (a mech this high it leaps at from right under it too)
## Destroyer charge: below D_TRAMPLE_V it's a shove, not a trample; D_CRAWL is the speed it
## slows to while swinging round; the prey must be within D_CHARGE_ARC (deg) of its heading
## before it opens up again.
static var D_TRAMPLE_V: float = BetaKinds.num("destroyer.attack.trample_v", 10.0)
const D_CRAWL := 9.0
const D_CHARGE_ARC := 30.0
const D_CHARGE_R := 800.0  # it charges prey within this
static var D_SPACING := (33.0 if not BetaMeshes.destroyer_vat().is_empty() else 27.0) * float(SIZE_K["destroyer"])  # (v3, 2026-10-17: ~32 m across the legs)  # centre to centre (its ~24 m stance, v12; was 30 for v10's 31 m): Destroyers shoulder each other apart
## A charging herd: each Destroyer's top speed is KINDS speed x (1 +- D_SPEED_VAR) (its own, by
## id: the mean is unchanged), and while it's further than D_WEAVE_NEAR from its prey it sways
## up to D_WEAVE_DEG off its line (_charge).
const D_SPEED_VAR := 0.12
const D_WEAVE_DEG := 5.0
const D_WEAVE_NEAR := 150.0
## The shield's frontal arc (either side of its heading): fire from in there with no hit point
## (an old caller, a client's resolved round) strikes the crest.
const CREST_ARC_DEG := 65.0
## The damage zones (d_damage; v12, 2026-10-14, the Developer: "they die too easily to guns": the
## game is hard, never a power fantasy). [rifle (36 mm, small calibre), heavy (the 120 mm AP slug,
## shells, blasts)] multipliers by where a round strikes:
##   crest: the armoured leaves (from any side): the rifles' rounds glance off with sparks; the AP
##          slug bites only square on (its line within D_CREST_SQUARE of the face's normal), else it
##          glances too; a frontal attack is a bad idea;
##   flank: the body exposed under the side leaves (behind the lens, under the leaves' lower edges):
##          a real but modest weak spot;
##   back:  the bare back and rump behind the crest (D_BACK_Z), above the legs: soft;
##   legs:  low and out at the sides (D_RIM_Y, D_LIP_X): soft, from any side;
##   belly: low between the legs, behind the face: soft.
static var D_CREST: Array = BetaKinds.pair("destroyer.armour.crest", [0.02, 0.05])
static var D_CREST_AP_SQUARE: float = BetaKinds.num("destroyer.armour.crest_slug_square", 0.25)  # (the slug, square on)
const D_CREST_SQUARE := 0.85  # (cos: the slug's line within ~32 deg of the face's normal)
static var D_FLANK: Array = BetaKinds.pair("destroyer.armour.flank", [0.35, 1.0])
static var D_BACK: Array = BetaKinds.pair("destroyer.armour.back", [1.0, 1.5])
static var D_LEG: Array = BetaKinds.pair("destroyer.armour.legs", [0.5, 1.0])
static var D_BELLY: Array = BetaKinds.pair("destroyer.armour.belly", [0.8, 1.25])
## SIDE AND BACK (the Developer 2026-11-27, playtest report #1: "Make destroyers globally about 30% less time to kill
## when shot in their back / side, currently slightly too tanky"): every round or burst into the flank or the back
## zone does this much more (d_damage: the one place, every weapon: the pilots', the wing's, the line's): 1 / 0.7, so
## the time to kill from there is 0.7 of what it was (36 mm at 1.5 a round on 60 hp: the back 40 rounds -> 28, the
## flank 115 -> 80). The crest (the front), the legs and the belly are as they were.
static var D_SIDE_BACK_K: float = 1.0 / BetaKinds.num("destroyer.armour.side_back_ttk", 0.7)
## (old callers' names: the heavy multipliers of the legs and the back)
const WEAK_MULT := 1.0
const BACK_MULT := 1.5
## BETA ARMOUR (0.7.10, data/beta_kinds.json: BetaKinds.soak_of, parts_of), by KIND_I's index: each kind's flat soak
## (soak, soak_floor), its parts ([] the game's: none) and ARMOURED (1: a mod gave it either, so the shortcuts that kill
## outright without hit(): the formation's mass, the allies' shells, go through hit() for it).
static var SOAK: Array = KIND_OF.map(func(k: String) -> Vector2: return BetaKinds.soak_of(k))
static var PARTS_K: Array = KIND_OF.map(func(k: String) -> Array: return [] if k == "destroyer" else BetaKinds.parts_of(k))
static var ARMOURED: PackedByteArray = PackedByteArray(range(KIND_OF.size()).map(
	func(i: int) -> int: return 1 if (SOAK[i] as Vector2).x > 0.0 or not (PARTS_K[i] as Array).is_empty() else 0))
## The share of its height under which a round passes through its legs (Swarm.part_of), by KIND_I's index.
const LEGS_H: Array[float] = [0.3, 0.4, 0.3, 0.0, 0.5]
## Rows of lengths (floats or Vector3s) times f: the Destroyer's hit volumes at its size (SIZE_K).
static func _scaled_rows(rows: Array, f: float) -> Array:
	var out := []
	for r in rows:
		var o := []
		for x in r:
			o.append(x * f)
		out.append(o)
	return out


## (The Blender hexapod, BetaMeshes.destroyer_vat, and the procedural model (--destroyer-vat=off)
## each have their own fit: _D_VAT.)
static var _D_VAT := not BetaMeshes.destroyer_vat().is_empty()
## local z (back is +): behind this, past the crest's crown, is the bare back (v12: the leaves' rear
## tips at z ~+3.5 .. 5)
static var D_BACK_Z := (7.0 if _D_VAT else -4.5) * float(SIZE_K["destroyer"])  # (v3: the crest's rear points at z ~+5.5 .. 7)
## below this, out at the sides (D_LIP_X), its legs (v12: six thick columns, ~7 m to the hips, 6-11
## m out); (the old one's: the legs under its frill's lip)
static var D_RIM_Y := (6.0 if _D_VAT else 5.0) * float(SIZE_K["destroyer"])  # (v3: the legs below ~6 m)
static var D_LIP_X := (8.5 if _D_VAT else 7.2) * float(SIZE_K["destroyer"])  # (v3: the hips ~9 m out)
## under this, between the legs and behind the face (D_BELLY_Z), its belly (v12)
static var D_BELLY_Y := 4.5 * float(SIZE_K["destroyer"])
static var D_BELLY_Z := -6.0 * float(SIZE_K["destroyer"])
## Where the crest covers it (v12): [local z up to, lowest y it covers there] (the lens to the beak,
## the side leaves down to ~3 m beside the face, their rear points high over the hump).
static var D_CREST_COVER: Array = _scaled_rows([[-8.0, 1.6], [4.0, 6.0], [5.5, 7.7], [7.0, 15.4]], float(SIZE_K["destroyer"]))  # (v3, measured: tools/blender/destroyer_v3.py's rest mesh)
## the legs stand behind this (local z): ahead of it, low down, is the beak and the blades
static var D_LEG_Z := -6.5 * float(SIZE_K["destroyer"])  # (v3: the front legs from z ~-6)
## the bare back is a back only from behind (the round travelling forward along it by this much:
## the shooter more than ~105 deg round from its heading) or plunging from above; from the side it's
## the flank (d_damage)
const D_BACK_FWD := 0.25
## The crest's front surface, bottom to top (the glance's point and normal, crest_point):
## [height, centre ahead of the middle, edge ahead, edge half-width]. v12 (the reference's): the
## lens' beak at 17.4 m ahead from the ground up to ~8 m, sweeping back up to the crown at ~20 m;
## the side leaves ~9-10 m out.
static var D_FRILL: Array = _scaled_rows([
	# (v3, 2026-10-17, measured off tools/blender/destroyer_v3.py's rest mesh: the beak 17.6 m ahead,
	# the leaves ~25 m across, the crown 20.2 m up)
	[2.4, 17.2, 10.0, 7.5],
	[6.0, 17.1, 6.0, 10.9],
	[10.0, 14.7, 5.0, 10.9],
	[14.0, 12.3, 2.5, 12.0],
	[17.0, 6.0, 0.0, 9.5],
	[19.5, 0.5, -2.0, 6.0],
] if _D_VAT else [
	[4.6, 17.6, 11.8, 6.0],
	[9.6, 15.8, 9.8, 10.4],
	[14.6, 13.0, 7.6, 12.2],
	[17.6, 10.0, 5.6, 10.0],
], float(SIZE_K["destroyer"]))
## The Destroyer's hit volume for the bullet trace, local (x right, y up, z back), as boxes.
## v12 (the reference's, measured off tools/blender/destroyer_v2.py's rest mesh): the legs and the
## low body; the lens (its beak 17.4 m ahead, ~9 m across); the leaves (~20 m across, the crown 20.4 m
## up); the body and its hump; the flanks and haunches behind.
static var D_BOXES: Array = _scaled_rows([
	# (v3, measured: the legs and the low body; the lens; the leaves; the body and its hump; the flanks)
	[Vector3(-15.8, 0.0, -8.0), Vector3(15.8, 6.0, 14.5)],
	[Vector3(-5.0, 1.6, -17.6), Vector3(5.0, 13.4, -8.0)],
	[Vector3(-12.6, 1.6, -12.0), Vector3(12.6, 20.2, 7.1)],
	[Vector3(-13.4, 2.4, -10.0), Vector3(13.4, 16.5, 17.6)],
	[Vector3(-15.0, 4.0, 0.0), Vector3(15.0, 13.3, 16.0)],
] if _D_VAT else [
	[Vector3(-14.0, 0.0, -13.0), Vector3(14.0, 5.0, 9.6)],
	[Vector3(-13.0, 4.2, -18.0), Vector3(13.0, 19.0, -4.4)],
	[Vector3(-7.8, 0.0, -13.0), Vector3(7.8, 13.4, 15.0)],
	[Vector3(-11.4, 4.0, 3.0), Vector3(11.4, 11.6, 11.0)],
], float(SIZE_K["destroyer"]))

# x is an offset from the highway; the herd's lasers sit at its centre.
const FORMATIONS := [
	{"x": -350.0, "z": 3300.0, "rx": 700.0, "rz": 250.0, "count": 380, "mix": {"tank": 0.64, "warrior": 0.23, "grappler": 0.06, "destroyer": 0.07}},
	{"x": 450.0, "z": 1500.0, "rx": 650.0, "rz": 240.0, "count": 360, "mix": {"tank": 0.64, "warrior": 0.23, "grappler": 0.06, "destroyer": 0.07}},
	{"x": -150.0, "z": -300.0, "rx": 800.0, "rz": 300.0, "count": 440, "mix": {"tank": 0.64, "warrior": 0.23, "grappler": 0.06, "destroyer": 0.07}},
	{"x": 0.0, "z": -5200.0, "rx": 1400.0, "rz": 950.0, "count": 2300, "lasers": 4, "mix": {"tank": 0.6, "warrior": 0.25, "grappler": 0.1, "destroyer": 0.05}},
]

var blobs: Array = []  # {node, pos, vel, rx, rz, creatures: Array, engaged}
var creatures: Array = []  # every creature: {id, _b (the marker of a real record), mm, far, idx, cd ...}; its pos / alive / yaw / hp / detached / kind / blob / off: the store (bpos, balive, byaw, bhp, bdet, bkind, bblob, boff)
var lasers: Array = []  # the Laser-class creatures
## THE BETA STORE, slice 1a (docs/beta_store_plan.md): a BETA's position and alive flag live in two packed arrays by
## creature id, NOT in its Dictionary (the record has no "pos" / "alive" key). The arrays ARE the store: GDScript owns
## them like the other per-id arrays (_ki, _fl, _bl ...: _soa_add grows them, soa_gen tells the C++), and the C++
## (swarm_core.cpp, wall_pass.cpp, tracer_core.cpp) reads and writes them through their buffers. A BetaStore class can
## come later; nothing needs one yet. Ids are stable and never reused (id = creatures.size() at birth), so a plain id
## is enough: a free list for reuse would need a generation counter per id for anything holding a BETA across ticks.
## _pos keeps the Dictionary's lazy meaning: for a creature still in its formation it is NOT blob + off, only what was
## last written (its spawn point, a trace's hit, a revive).
var _pos := PackedVector3Array()
var _alive := PackedByteArray()  # 1 / 0
var _yaw := PackedFloat32Array()  # (slice 1b) the way it faces, rad
var _hp := PackedFloat32Array()
var _det := PackedByteArray()  # 1: detached from its formation (an individual), 0: still in the mass
var _off := PackedVector3Array()  # (slice 1c) its place in its formation, from the formation's middle
const KIND_OF: Array[String] = ["tank", "warrior", "grappler", "destroyer", "laser"]  # KIND_I's names by index (_ki)
## The swarm whose arrays the static accessors below read: the live one (set in _ready, again every update(), dropped in
## _exit_tree). One Swarm at a time is the rule (main.gd's, or a cutscene's / the bombardment scene's, each its own
## scene); a second one made while another lives takes _cur over and says so in the log (STORE: ...).
static var _cur: Swarm

## Every read and write of a BETA record's position and alive flag, everywhere in the game (Swarm.bpos(c) ...). They take
## the RECORD (a creature Dictionary), not an id. A look-alike that carries its own "pos" / "alive" key (a wingman's
## Fort-class knee / Heavy Laser eye _target, a wood target, a guest's stand-in) keeps using its key; a real BETA record
## has no such key and goes to the arrays by its "id". Never write c["pos"] / c["alive"] on a real record: the key would
## shadow the store (--store-check scans for that). The _or forms are the old c.get("pos" / "alive", d).
static func bpos(c: Dictionary) -> Vector3:
	var v = c.get("pos")
	if v != null:
		return v
	return _cur._pos[c["id"]]


## Where a BETA stands NOW, broken off or still in its formation's mass: bpos() of one in the mass is only what was last written
## (see _pos), its place is its formation's middle + its own offset (as _trace_mass, _mass_burst). For whatever holds on to one
## across its break-off or its return to the mass: a missile's lock and its flight (MissileLock, ProjectilePass).
static func bwhere(c: Dictionary) -> Vector3:
	if not c.has("_b") or _cur._det[c["id"]] != 0:
		return bpos(c)
	var p := _cur._where_c(c)
	p.y = Terrain.height(p.x, p.z) + (0.0 if _cur.fall_b.is_empty() else _cur.fall_y(c))
	return p


## THE ONES FALLING (BetaDrop; the Developer 2026-12-24: "make each one shootable"): formation index -> [the lowest's height over the
## ground (under 0: down), the spread above it]. Empty but for the seconds a herd is in the air: every test of it is behind is_empty().
var fall_b := {}


## m over the ground one is drawn while its formation falls, else 0 (swarm.gdshader's g_lift and g_spread).
func fall_y(c: Dictionary) -> float:
	var e = fall_b.get(_bl[c["id"]])
	if e == null or _det[c["id"]] != 0:
		return 0.0
	return maxf(float(e[0]) + float(e[1]) * fposmod(floorf(_ph[c["id"]]) * 0.618034, 1.0), 0.0)


## Alive and there to be shot at: not in a formation put to sleep (one that falls is), nor (a guest's) one the host no longer tells of (_drop_stale:
## hidden here, its place old).
static func bthere(c: Dictionary) -> bool:
	if not balive(c):
		return false
	if not c.has("_b"):
		return true
	if _cur._det[c["id"]] != 0:
		return _cur.authority or int(c.get("pi", -1)) >= 0
	return not _cur.blobs[_cur._bl[c["id"]]].get("asleep", false) or _cur.fall_b.has(_cur._bl[c["id"]])


static func set_bpos(c: Dictionary, p: Vector3) -> void:
	if c.has("_b"):
		_cur._pos[c["id"]] = p
	else:
		c["pos"] = p


static func balive(c: Dictionary) -> bool:
	var v = c.get("alive")
	if v != null:
		return v
	return _cur._alive[c["id"]] != 0


static func set_balive(c: Dictionary, v: bool) -> void:
	if c.has("_b"):
		_cur._alive[c["id"]] = 1 if v else 0
	else:
		c["alive"] = v


static func bpos_or(c: Dictionary, d: Variant) -> Variant:
	var v = c.get("pos")
	if v != null:
		return v
	return _cur._pos[c["id"]] if c.has("_b") else d


static func balive_or(c: Dictionary, d: Variant) -> Variant:
	var v = c.get("alive")
	if v != null:
		return v
	return (_cur._alive[c["id"]] != 0) if c.has("_b") else d


## (Inside the Swarm chain the hot per-BETA loops read and write the arrays directly, _pos[c["id"]] ...: _attend,
## _assign_slots, _st_apply, _place, _activate*, near / near_all / nearest_active, hit, _die, the mass strikes, the
## snapshots. Only where the record is the swarm's own; everything outside the chain uses the accessors.)
## Slice 1b: yaw, hp and the detached flag, the same way (_yaw, _hp, _det by id; a look-alike's own key wins).
## _yaw and _hp are 32-bit floats: what is read back is the value rounded to a float, in GDScript and in the C++ alike.
static func byaw(c: Dictionary) -> float:
	var v = c.get("yaw")
	if v != null:
		return v
	return _cur._yaw[c["id"]]


static func set_byaw(c: Dictionary, v: float) -> void:
	if c.has("_b"):
		_cur._yaw[c["id"]] = v
	else:
		c["yaw"] = v


static func byaw_or(c: Dictionary, d: Variant) -> Variant:
	var v = c.get("yaw")
	if v != null:
		return v
	return _cur._yaw[c["id"]] if c.has("_b") else d


static func bhp(c: Dictionary) -> float:
	var v = c.get("hp")
	if v != null:
		return v
	return _cur._hp[c["id"]]


static func set_bhp(c: Dictionary, v: float) -> void:
	if c.has("_b"):
		_cur._hp[c["id"]] = v
	else:
		c["hp"] = v


static func bhp_or(c: Dictionary, d: Variant) -> Variant:
	var v = c.get("hp")
	if v != null:
		return v
	return _cur._hp[c["id"]] if c.has("_b") else d


static func bdet(c: Dictionary) -> bool:
	var v = c.get("detached")
	if v != null:
		return v
	return _cur._det[c["id"]] != 0


static func set_bdet(c: Dictionary, v: bool) -> void:
	if c.has("_b"):
		_cur._det[c["id"]] = 1 if v else 0
	else:
		c["detached"] = v


static func bdet_or(c: Dictionary, d: Variant) -> Variant:
	var v = c.get("detached")
	if v != null:
		return v
	return (_cur._det[c["id"]] != 0) if c.has("_b") else d


## Slice 1c: its kind, formation index and offset in the formation. The kind is _ki (the index, as before) and its name
## KIND_OF[_ki[id]]; the formation _bl (as before); the offset _off. Nothing writes the first two after the spawn: no setters; _off only by _set_place (THE PUT-BACK).
## THE MARKER: a real BETA record is the one with the "_b" key (set at its spawn, swarm.gd; nothing else has it). The
## setters and the _or forms above ask c.has("_b"): "blob" is no longer a key.
static func bkind(c: Dictionary) -> String:
	var v = c.get("kind")
	if v != null:
		return v
	return KIND_OF[_cur._ki[c["id"]]]


static func bkind_or(c: Dictionary, d: Variant) -> Variant:
	var v = c.get("kind")
	if v != null:
		return v
	return KIND_OF[_cur._ki[c["id"]]] if c.has("_b") else d


static func bblob(c: Dictionary) -> int:
	var v = c.get("blob")
	if v != null:
		return v
	return _cur._bl[c["id"]]


static func bblob_or(c: Dictionary, d: Variant) -> Variant:
	var v = c.get("blob")
	if v != null:
		return v
	return _cur._bl[c["id"]] if c.has("_b") else d


static func boff(c: Dictionary) -> Vector3:
	var v = c.get("off")
	if v != null:
		return v
	return _cur._off[c["id"]]


static func boff_or(c: Dictionary, d: Variant) -> Variant:
	var v = c.get("off")
	if v != null:
		return v
	return _cur._off[c["id"]] if c.has("_b") else d


## STAGE 2 (docs/beta_store_plan.md): the rest of the hot keys leave the Dictionary the same way. Inside the Swarm chain
## they are read and written as arrays (_mmv[id], _idx[id] ...); these accessors are for the few readers outside it.
## The draw slot: its chunk's MultiMesh and slot (_mmv, _idx), and its seed / looks code (_ph).
## STAGE 4: its chunk (was c["ch"]).
static func bch(c: Dictionary) -> Dictionary:
	return _cur._chv[c["id"]]


static func bmm(c: Dictionary) -> MultiMesh:
	return _cur._mmv[c["id"]]


static func bidx(c: Dictionary) -> int:
	return _cur._idx[c["id"]]


static func bph_or(c: Dictionary, d: Variant) -> Variant:
	var v = c.get("ph")
	if v != null:
		return v
	return _cur._ph[c["id"]] if c.has("_b") else d


## Stage 2 (3): speed, gait code and lift. bv_or keeps c.get("v", d)'s meaning: d until its speed has been written (_vhas).
static func bv(c: Dictionary) -> float:
	var v = c.get("v")
	if v != null:
		return v
	return _cur._v[c["id"]]


static func set_bv(c: Dictionary, v: float) -> void:
	if c.has("_b"):
		_cur._v[c["id"]] = v
		_cur._vhas[c["id"]] = 1
	else:
		c["v"] = v


static func bv_or(c: Dictionary, d: Variant) -> Variant:
	var v = c.get("v")
	if v != null:
		return v
	return _cur._v[c["id"]] if c.has("_b") and _cur._vhas[c["id"]] != 0 else d


static func bgz(c: Dictionary) -> float:
	var v = c.get("gz")
	if v != null:
		return v
	return _cur._gz[c["id"]]


static func set_bgz(c: Dictionary, v: float) -> void:
	if c.has("_b"):
		_cur._gz[c["id"]] = v
	else:
		c["gz"] = v


static func bgz_or(c: Dictionary, d: Variant) -> Variant:
	var v = c.get("gz")
	if v != null:
		return v
	return _cur._gz[c["id"]] if c.has("_b") else d


static func blift(c: Dictionary) -> float:
	var v = c.get("lift")
	if v != null:
		return v
	return _cur._lift[c["id"]]


static func set_blift(c: Dictionary, v: float) -> void:
	if c.has("_b"):
		_cur._lift[c["id"]] = v
	else:
		c["lift"] = v


static func blift_or(c: Dictionary, d: Variant) -> Variant:
	var v = c.get("lift")
	if v != null:
		return v
	return _cur._lift[c["id"]] if c.has("_b") else d


## STAGE 2b: the presence keys (bits of _fx) and their values, for the readers outside the Swarm chain. A look-alike
## (no "_b") keeps its own key.
static func binert(c: Dictionary) -> bool:
	return (_cur._fx[c["id"]] & X_INERT) != 0 if c.has("_b") else c.has("inert")


static func set_binert(c: Dictionary, on: bool) -> void:
	if c.has("_b"):
		if on:
			_cur._fx[c["id"]] |= X_INERT
		else:
			_cur._fx[c["id"]] &= ~X_INERT
	elif on:
		c["inert"] = true
	else:
		c.erase("inert")


## Its vanguard goal on the line (a Vector2: x, z), or null: the old c.get("lp").
static func blp(c: Dictionary) -> Variant:
	if c.has("_b"):
		return _cur._lpv[c["id"]] if (_cur._fx[c["id"]] & X_LP) != 0 else null
	return c.get("lp")


static func set_blp(c: Dictionary, v: Vector2) -> void:
	if c.has("_b"):
		_cur._lpv[c["id"]] = v
		_cur._fx[c["id"]] |= X_LP
	else:
		c["lp"] = v


## On a pilot's hull (F_LATCHED) / in the air, leaping or thrown (F_AIR): the old c.get("latched", false) / c.get("air", false).
## The bits of _fl ARE the state now (they were mirrors of the keys).
static func blatched(c: Dictionary) -> bool:
	return (_cur._fl[c["id"]] & F_LATCHED) != 0 if c.has("_b") else bool(c.get("latched", false))


static func bair(c: Dictionary) -> bool:
	return (_cur._fl[c["id"]] & F_AIR) != 0 if c.has("_b") else bool(c.get("air", false))


static func set_bair(c: Dictionary, on: bool) -> void:
	if not c.has("_b"):
		c["air"] = on
	elif on:
		_cur._fl[c["id"]] |= F_AIR
	else:
		_cur._fl[c["id"]] &= ~F_AIR


## One of the plain presence bits (X_GB, X_GST, X_GG, X_DWL, X_DWU, X_WU, X_DN) of a real record; `key` is a look-alike's own key.
static func bfx(c: Dictionary, bit: int, key: String) -> bool:
	return (_cur._fx[c["id"]] & bit) != 0 if c.has("_b") else c.has(key)


## A Grappler-class reeling: the swarm clock (_bt) it is held till, or null: the old c.get("pst").
static func bpst(c: Dictionary) -> Variant:
	if c.has("_b"):
		return _cur._pst[c["id"]] if (_cur._fx[c["id"]] & X_PST) != 0 else null
	return c.get("pst")


## A Grappler-class's claws lost (CLAW_BIT_L | CLAW_BIT_R): the old int(c.get("cl", 0)).
static func bcl(c: Dictionary) -> int:
	return _cur._cl[c["id"]] if c.has("_b") else int(c.get("cl", 0))


## A Destroyer-class's wind-up left, s (only while bfx(c, X_DWU, "dwu")): the old c["dwu"].
static func bdwu(c: Dictionary) -> float:
	return _cur._dwu[c["id"]] if c.has("_b") else float(c.get("dwu", 0.0))


## Its post as a shield (a Vector2: x, z), or null: the old c.get("sp").
static func bsp(c: Dictionary) -> Variant:
	if c.has("_b"):
		return _cur._spv[c["id"]] if (_cur._fx[c["id"]] & X_SP) != 0 else null
	return c.get("sp")


## A formation's "lurk" (with "asleep"): its Laser-class aren't in `lasers` (no ceiling, no sight lines, no
## shots, not counted: lasers_alive) until the story brings them out (unlurk): LASERJAGD's EXIT straggler,
## a group the hunt never knew of, there all along but nothing until it shoots the bombers down. An asleep
## Laser-class otherwise still keeps the ops ceiling standing (LaserNet._place): the sky would never open.
var _lurking: Array = []
var latched := {}  # slot -> creatures clinging to that pilot's mech
## The host simulates the BETA ("authority"); clients draw what the host sends them.
var authority := true
var targets: Array = []  # pilots the BETA hunt: anything with slot, pos, vel, agl, alive
var _plist: Array = []  # client: the creatures being drawn from host snapshots (c["pi"] = index)
var _act_t := 0.0
var _forget_t := 0.0
var _tick := 0
var _grid := {}
var _active: Array = []
var _dormant: Array = []  # detached individuals left behind: woken again when a pilot returns

# --- Hot per-creature state, struct-of-arrays, indexed by creature id (c["id"]) ---
# The creature Dictionary stays the record every other script reads (pos, yaw, alive, kind,
# hp, latched, air, lift, ...). What only the host's step needs, every tick, lives here instead:
# no dictionary lookups for it in the inner loop. cd and near_d live ONLY here.
const K_TANK := 0
const K_WARRIOR := 1
const K_GRAPPLER := 2
const K_DESTROYER := 3
const K_LASER := 4
var _ki := PackedByteArray()  # kind index (KIND_I)
## +1 whenever an array the native step reads through its buffer may have been reallocated (grown, cleared, refilled):
## after a call back into GDScript the step fetches the buffers again only if this moved (docs/native_swarm.md). Every
## resize / clear / append of those arrays (_soa_add, _cache_targets, _attend's _ag) bumps it.
var soa_gen := 0
var _bl := PackedInt32Array()  # formation (blob) index
var _cd := PackedFloat64Array()  # attack / leap cooldown (s)
var _nd := PackedFloat64Array()  # distance to the target it hunts
var _lod := PackedFloat32Array()  # the think-rate LOD's distance: to its target or the nearest pilot, whichever is nearer
var _rgx := PackedFloat32Array()  # its own spot around the prey (so they surround it), x/z
var _rgz := PackedFloat32Array()
var _atk := PackedInt32Array()  # the attention budget's claim: the pilot slot it may hunt + 1 (0: none, it keeps with its herd)
var _atk_t := PackedFloat32Array()  # (_herd_t when it took that claim: ATTN_HOLD)
## What its last think (_behave) aimed it at (G_*), and the swarm clock (_herd_t) of that think: the stall
## watch's (scripts/stall_watch.gd, docs/swarm_bugs_2026-10-25.md) and the C++ port's parity tests read them.
const G_NONE := 0  # nothing to hunt, no pilot anywhere: it stands
const G_HUNT := 1  # a target it may hunt (its claim on a pilot, an allied unit, its story prey)
const G_HERD := 2  # keeping with its herd: back to its place in the mass, moving on with it
const G_CREEP := 3  # its herd at rest, a pilot in sight out of the budget's reach: edging in
const G_VANGUARD := 4  # a Destroyer-class of the vanguard: at its goal on the line
const G_BUSY := 5  # mid-attack, in the air, knocked down, on a hull: its own state machine
const G_GROUP := 6  # a Laser-class keeping with its group (_laser_follow)
var _goal := PackedByteArray()
var trace_ids := {}  # id -> thinks left to print (the stall watch's: a flagged one's next few thinks, STALLTRACE)
var stall_watch: StallWatch = StallWatch.new(self) if StallWatch.wanted() else null  # (--stall-watch: scripts/stall_watch.gd)
var _thk := PackedFloat32Array()
# Its MultiMesh slot (stage 2: _mmv / _idx ARE c["mm"] / c["idx"] now, not mirrors; _rc mirrors its chunk's rect (_chv[id]["rect"]): kept by _new_chunk/_migrate).
var _mmv: Array = []
# STAGE 4: its chunk (the Dictionary _new_chunk made: list, rect, mm, mi, kind, np, out, mv), was c["ch"]. null until its
# first chunk, and after the swarm is torn down. Outside the chain: Swarm.bch(c).
var _chv: Array = []
var _ffv: Array = []  # (stage 2) its whole-formation far MultiMesh (was c["ffar"]; the sink when _ffar_redirect swapped it)
var _fi := PackedInt32Array()  # its slot in that one (was c["fi"])
var _v := PackedFloat64Array()  # (stage 2 (3)) its speed, m/s (was c["v"]: a Destroyer-class's charge, a walker's pace)
var _vhas := PackedByteArray()  # 1: its speed has been written since it left the mass (the old c.has("v"): "it has charged")
var _gz := PackedFloat64Array()  # its gait / pose code for the shader (was c["gz"])
var _lift := PackedFloat64Array()  # its height off the ground, m (was c["lift"]; 0 where the key was absent)
var _ph := PackedFloat64Array()  # its seed and looks code, the shader's INSTANCE_CUSTOM.w (was c["ph"])
## What was last written to its slot, kept here (the Developer's 2026-11-07 BEACHHEAD log: reading a MultiMesh's slot back,
## as a migration between chunks did, waits on the render thread - "causing RenderingServer synchronizations on every
## frame"): every write to a creature's chunk slot also writes these, and _migrate / _grow / the corpse fade read them.
var _xfm: Array[Transform3D] = []
var _cdm: Array[Color] = []  # (an Array, not packed: the native core writes the same one)
var _idx := PackedInt32Array()
var _rc := PackedFloat32Array()  # chunk rect, 4 per creature: x0, z0, x1, z1 (formation space)
## THE GLIDE (the Developer 2026-10-22, report #1: "beta movement being simulated here even though it's so close"):
## an individual on the think-rate LOD (LOD_NEAR / LOD_FAR: every 3rd / 6th tick) used to stand still between its
## steps and then jump three or six ticks' worth (physics interpolation only smooths one tick), so the Tank-class
## 160-1000 m off visibly moved at 20 / 10 Hz. Now one within GLIDE_R of a human glides on between its steps at
## its last step's velocity (drawn and hit where it is); on its next step it is put back where the step left it
## (minus only the glide) and steps as ever, so the simulation itself is unchanged. --glide-off: the old way.
const GLIDE_R := 1200.0
## HALF-RATE AI (--half-ai, a trial, off by default: docs/half_rate.md): the host's BETA, army and line guns tick on every
## second physics tick, the AI wing and the mission on the other, each with both ticks' time; you, every round in the air and
## the co-op's wire stay on every tick. Between its ticks a BETA near a human glides on (SwarmCore.glide), a wingman coasts.
static var half_ai := "--half-ai" in OS.get_cmdline_user_args()
static var half_on := false  # (main.gd, each tick: the flag, on the host, in a mission; training and the showcases run whole)
const GLIDE_NO := F_LATCHED | F_SWING | F_AIR | F_WIND | F_DOWN
var _gv := PackedFloat32Array()  # 2 per creature: the glide's velocity x, z (m/s)
var _ga := PackedFloat32Array()  # 2 per creature: how far it has glided since its last step
## --near-old: the near simulation as before 2026-10-22 (the A/B: no glide, broken-off left dormant in sight, the
## formations' rolls throttled past 600 m from this machine's pilot, an assault mass in 30-tick steps). --glide-off: the glide only.
static var near_old := "--near-old" in OS.get_cmdline_user_args()
var _glide_on := not ("--glide-off" in OS.get_cmdline_user_args() or near_old)
var humans := PackedVector3Array()  # host: every human pilot's position (main.gd, every 0.5 s; set even with --ai-lod-off)
var glided := 0  # (tests: glide moves this tick)
## The formations' drivers (Story's rolls, creeps and march, Defences' assault) step a mass every tick within
## ROLL_NEAR of a human; only further off in bigger, rarer steps (a mass moved every 30th tick 400 m from the player
## jumped 9 m twice a second: report #1). roll_coarse_near: (tests) a throttled step within ROLL_NEAR anyway.
const ROLL_NEAR := 1200.0
var roll_coarse_near := 0


const LURCH_M := 2.5  # m: more than this in one step is a lurch (18 m/s is 0.3 m a tick)
var lurch_near := 0  # (tests: formations within ROLL_NEAR of a human moved in a lurch)
var lurch_log := Array(OS.get_cmdline_user_args()).any(func(a: String) -> bool: return a.begins_with("--nearlog"))
# F_LATCHED and F_AIR are the state itself (STAGE 2b: the record has no "latched" / "air" key); F_SWING mirrors c.has("swing").
const F_LATCHED := 1
const F_SWING := 2
const F_AIR := 4
const F_WIND := 8  # a Tank-class crouched for a pounce (_wu[c["id"]]: seconds to go)
const F_PREY := 16  # story: it goes for c["prey"] (a pilot) and nobody else (story_prey)
const F_DOWN := 32  # a Grappler-class knocked over by a TSF (_dn[c["id"]]: seconds until it's up; knock_g)
var _fl := PackedByteArray()
# STAGE 2b (docs/beta_store_plan.md): the presence keys the step tested every think ("inert", "lp", "sp" ...) are bits of
# _fx by BETA id, their values rows beside it. A real record never carries these keys (--store-check); a look-alike
# record keeps its own (the accessors below: binert, blp, bsp ...). The C++ reads them through their buffers.
const X_INERT := 1  # no AI at all: it stands where it was put (the old c.has("inert"))
const X_LP := 2  # a Destroyer-class of the vanguard has a goal on the line: _lpv (the old c["lp"])
const X_SP := 4  # THE SHIELDS: on post round its Laser-class: _spv (the old c["sp"])
const X_GB := 8  # a Grappler-class braced against its prey, planted (the old c.has("gb"))
const X_GST := 16  # a Grappler-class standing on guard at its place (the old c.has("gst"))
const X_GG := 32  # a Grappler-class with its claws up as a shield (the old c.has("gg"))
const X_DWL := 64  # a Destroyer-class launched: no wind-up again till it has stood still (the old c.has("dwl"))
const X_DWU := 128  # a Destroyer-class winding up: _dwu s to go (the old c["dwu"])
const X_WU := 256  # a Tank-class crouched for a pounce: _wu s to go (the old c["wu"])
const X_DN := 512  # a Grappler-class knocked over: _dn s until it is up (the old c["dn"])
const X_BL := 1024  # wounded, bleeding: _blv how hard, 0..1 (the old c["bl"])
const X_DCD := 2048  # a Grappler-class's dash cooldown has been set: _dcd s (the old c["dcd"])
const X_PST := 4096  # a Grappler-class held where it is, reeling, till the swarm clock _pst (the old c["pst"]; a client: how long it has stood still)
const X_TV := 8192  # a Grappler-class turning: _gtv its turn signal, -1..1 (the old c["tv"])
var _fx := PackedInt32Array()
var _blv := PackedFloat64Array()
var _dcd := PackedFloat64Array()
var _pst := PackedFloat64Array()
var _gtv := PackedFloat64Array()
var _wu := PackedFloat64Array()
var _dn := PackedFloat64Array()
var _cl := PackedByteArray()  # a Grappler-class's claws lost: CLAW_BIT_L | CLAW_BIT_R (the old c.get("cl", 0))
var _dwu := PackedFloat64Array()
var _lpv := PackedVector2Array()
var _spv := PackedVector2Array()
# Its grid cell. Host: the grid is kept from tick to tick and a creature only moves when it
# changes cell (_gin: it's in, _gk: the cell's key, _gc: the cell's Array, _gi: its index
# there). Client (rebuilt every tick): _gk/_gc/_gg remember last tick's cell (see _grid_add).
var _gk := PackedInt64Array()
var _gg := PackedInt32Array()
var _gc: Array = []
var _gin := PackedByteArray()
var _gi := PackedInt32Array()
# Per kind (KIND_I order).
var _kspeed := PackedFloat64Array()
## A mission's pace (story JSON "beta_speed", per beat too): the small kinds' ground speed is
## KINDS speed x this (the Destroyer's charge is its own thing and stays as it is).
var speed_k := 1.0
var _kr := PackedFloat64Array()
var _kh := PackedFloat64Array()
var _kturn := PackedFloat64Array()  # TURN_DEG in rad/s
## The swarm shader's clock for the pounce crouch (global uniform beta_t): advanced by the frame
## delta here, so a crouch's start (written once into INSTANCE_CUSTOM.z) lines up with it even
## in a --write-movie run. Wraps at BT_WRAP (the shader's BETA_WRAP).
const BT_WRAP := 1024.0
var _bt := 0.0

## What is killing BETA right now (set by the caller round a hit / splash_hit / mass_strike): the
## corpse variant follows from it (CORPSE_PICK). CAUSE_NONE: not known.
const CAUSE_NONE := 0
const CAUSE_RIFLE := 1  # 36 mm (and other small-calibre fire): riddled, chunks shot away
const CAUSE_AP := 2  # the 120 mm AP slug: holed straight through, split open
const CAUSE_BLAST := 3  # shells, bombs, self-destructs, mass blasts: limbs blown off
const CAUSE_SWORD := 4  # the Type-79's blade (only ever c["dk"]: its damage counts as CAUSE_AP's; hit_sword)
var hit_cause := CAUSE_NONE
## HIT MARKERS (the reticle, every view: Hud._hit_marks; the Developer 2026-11-16): the player's last round into a BETA,
## and the last kill, as msec; mark_weak: a weak point or bare back; mark_glance: off a Destroyer's crest.
var mark_hit_ms := -100000
var mark_kill_ms := -100000
var mark_weak := false
var mark_glance := false
## The round being traced (Weapons._move_tracers sets it per round, null after the pass): ACCURACY counts
## a round that hits once, however many BETA it goes through or its blast catches (the Developer
## 2026-10-19, report #26: "03 got over 100% accuracy": a 120 mm slug through a column, a shell's burst,
## counted a hit per BETA). Outside a round only a co-op client's rounds count (the host applies them one
## BETA at a time: the debrief caps those at 100%); the blade and the fists aren't shots, so never.
var round_ctx = null

## The blow being dealt is a sword's (SwordCqb sets it round its hit): a kill leaves the sword's corpse
## (the Developer 2026-10-17: "a tank class almost chopped in two, grapplers with deep carved open gouges").
var hit_sword := false


## --herdcam[=height] (tests, with --chase): the view straight down from that high (default
## 650 m) over the Destroyer-class herd (the middle of the living ones, awake formations only),
## north up: how a stampede's laid out. --herdcam=<h>:<back> looks from <back> m behind its
## head (toward its prey) at an angle instead.
var _herd_cam := -1.0
var _herd_back := 0.0


# ---- Individuals (the Developer 2026-10-17: "the beta are biological robots basically and lore identical units,
# but for gameplay reasons i want to make them have slight variation") ----
# Identical units, their circumstances not: each creature gets traits from its id (_traits, the same on every
# machine: nothing on the wire), packed into the shader's INSTANCE_CUSTOM.w with its seed (c["ph"] = id + (code +
# 0.5) / 512: swarm.gdshader vq_code) - bits 0-2 maturity (0 fresh from the hive .. 7 long in the field), 3 battle
# damaged, 4 a limb gone, 5 its side (1 +x), 6-8 its environment (ENV_*). What they change:
#   maturity: fresh smaller, slicker, quicker, softer; old bigger, tanned and scarred, slower, tougher
#   battle damage (VQ_DAMAGED): bullet holes leaking ichor, less hp, slower; a Grappler a claw gone (its stump,
#     Swarm's claw rules), a Tank-class an arm (swarm.gdshader)
#   environment (env_weights): scorched, smouldering (embers in the cracks), human gore, mud (slower), concrete
#     dust, wood ash, wet - looks, mostly; char a little tougher
#   quirks: its own top speed (+-8%), some never flinch when hit (more of the old ones)
#   roles (ROLE_*, tank / warrior / grappler): spearheads come straight and faster, flankers swing wide to come
#     in from the side, hangers (Tank-class) wait off at HANG_D till their prey's down, swamped or it's hit
const VQ_DAMAGED := 0.18
const VQ_LIMB := 0.4  # of the damaged Tank / Grappler-class: a limb gone
const ENV_NAMES := ["none", "scorched", "gore", "mud", "dust", "ash", "smoulder", "wet"]
## The environment's shares (ENV_NAMES order): a mission can set its own before the swarm builds (a burning town:
## more ash and smoulder; a beach landing: wet).
static var env_weights := [0.6, 0.02, 0.12, 0.1, 0.08, 0.06, 0.01, 0.03]  # (burns rare: a burning town's mission raises them)
const ROLE_NONE := 0
const ROLE_SPEAR := 1
const ROLE_FLANK := 2
const ROLE_HANG := 3
const HANG_D := 70.0
var _vspd := PackedFloat32Array()  # per id: its top speed's multiplier
var _vrole := PackedByteArray()
var _vnf := PackedByteArray()  # 1: never flinches


## Tests: --beta-env=<ENV_NAMES name> gives every creature that environment; --beta-damaged=<0..1> that share
## battle damaged; --beta-mat=<0..7> every one that maturity.
static var _vtest := {}
static var _vtest_read := false


## The Destroyer-class herd: where each of a formation's n Destroyers runs, as (u across the
## front, -hw..hw; t back from its head, metres, leaders a little ahead of 0). The Developer,
## 2026-10-10: the charges "felt a bit too much of a military formation, 2 deep, repeating gaps":
## a stampede of beasts, not a drill. So no rows, no even spacing:
##   * how deep the herd runs varies across its front (low-frequency noise, three sines, plus a
##     bulge where the mass is heading, hc): one deep in places, four or five in others, and more
##     of them where it's deep;
##   * half of them run in knots (HERD_KNOT_SHARE: clumps of ~5, shoulder to shoulder), the rest
##     loose, thickest toward the head (front-loaded a little); a few leaders surge ahead, a few stragglers trail;
##   * a Poisson-disc throw with a varying radius per Destroyer (tight in a knot, wider loose):
##     at least ~D_SPACING x 1.06 apart where it fits (32 tries, else the best found: rarely ~22 m,
##     the separation leans those apart once they charge), never
##     an even comb: lanes open and close along it that a pilot can thread, and knots to jump.
## `depth` is the depth the old lines covered: the herd's mean t is half of it, as theirs was (the
## charge arrives when it did on average; it runs no deeper than ~1.15 x it). Deterministic from `seed` (the host lays out,
## clients draw the synced state; one layout per formation, at build: no per-tick cost).
const HERD_BINS := 32
const HERD_KNOT_SHARE := 0.5
const HERD_LEAD_SHARE := 0.07
const HERD_STRAG_SHARE := 0.08


const DUST_STRIDE := 5  # a herd's dust band: x, z (off the formation), lift, width, height
const DUST_HAZE_H := 0.16  # the haze band's height, of its width
const DUST_TRAIL_H := 0.24  # a trail's height, of its size

## The herd dust's band (shaders/herd_dust.gdshader): QuadMesh's layout (x, y -0.5..0.5, UV (x + 0.5, 0.5 - y)) with
## its top corners cut off, where the band's alpha is already nothing (12.5% fewer pixels drawn). Shared.
static var _dust_band: ArrayMesh


## Tests: --corpses=N[@s]: s seconds in (default 3), the N living BETA nearest the player die
## where they stand, each of a random cause (a heavy corpse field, for --prof and the corpse
## variants' looks).
var _slip_log := "--sliplog" in OS.get_cmdline_user_args()  # (tests, a guest: is anything broken off drawn away from where it is? _slip_check)
var _slip_t := 0.0
var _ctest := -1
var _ctest_t := 3.0
var _lctest := 0  # (tests: --left-corpses=N, with --corpses: N left corpses round those, copies of them: _left_test)


## =============================================================================================
## THE NATIVE SWARM (docs/native_swarm.md): the host's per-creature step (update()'s loop, _behave and what it
## calls, the separation) in C++ (native/swarm, the SwarmCore GDExtension), on the same state as this file's: the
## creature Dictionaries and the packed arrays, read and written in place. What runs rarely (an attack starting,
## a leap, a swing, a contact, a chunk migration, the grid's cell change, the debug prints) is this file's own
## function, called back from C++ (the _nx_* functions, _place, _gput, _contact ...). Setup, spawning, activation,
## the attention budget, the wave / director hooks, the network, the stall watch and the clients' puppets stay here.
##   --swarm=gd | --swarm=cpp (this run), else the settings' [perf] swarm ("gd" / "cpp"), else SWARM_DEFAULT.
##   No dll (or a --nosep run): gd, cleanly ("SWARM NATIVE: ..." says which and why, once).
##   --swarm-parity: the GDScript step runs as ever and, before each creature's think and the separation pass,
##   the native one runs on the same state in a shadow (no call back into GDScript; the state put back after), its
##   result compared field by field: "SWARM PARITY PASS / FAIL" at the end (_exit_tree) with the first divergence.
## An edit to a function mirrored in native/swarm/src/swarm_core.cpp is an edit to both: tools/build_native.sh,
## then the parity test (tools/swarm_parity.py).
## =============================================================================================
const SWARM_DEFAULT := "cpp"  # (2026-10-25: "gd" until the parity suite passed: docs/native_swarm.md)
static var swarm_pref := ""  # (Game's settings: [perf] swarm)
var _nx = null  # the SwarmCore, when the native step runs (host)
var _nx_tried := false
var _spire: HiveSpireShape.Foot = null  # (a Hive's spire on this map, as the BETA go round it: spire_foot.gd; else null)
var _rail_near := RoadRails.NEAR  # m from its prey: closer, straight at it
var _rail_f: Array = []  # the rails the BETA go by: round the spire, then the cities' (RoadRails)
var _nx_par := "--swarm-parity" in OS.get_cmdline_user_args()
var _par := {"creatures": 0, "deferred": 0, "fail": 0, "sep": 0, "every": 0, "why": {}}
var _par_first := ""
var _par_kn := [0, 0, 0, 0, 0]  # (the thinks compared, by kind: what the per-think reads cost, docs/beta_store_plan.md stage 2b)
var _nx_chk := 0
var native_on := false  # (tests, the HUD: the native step is the one running)
var _nx_tr = null  # the SwarmCore when the rounds' trace runs in C++ (trace / trace_mass); null: the GDScript's
## --trace-parity: every trace / trace_mass call runs both (C++ first, then the GDScript's on the same state) and compares
## the creature hit and how far along, exactly ("TRACE PARITY PASS / FAIL" at the end)
var _tr_par := "--trace-parity" in OS.get_cmdline_user_args()
var _tr_pn := [0, 0, 0, 0]  # calls compared, hits, different, mass calls compared
var _tr_pfirst := ""


var _eng_at := PackedVector3Array()


const _PAR_ARR := ["fl", "thk", "goal", "nd", "lod", "cd"]
## --store-check (THE BETA STORE): every 300 ticks and at the end, no creature record may have grown a stored key ("pos", "alive", "yaw", "hp", "detached", "kind", "blob", "off")
## back (a stray c["pos"] = ... re-adds it silently and shadows the store). STORE CHECK PASS / FAIL at the end.
var _store_check := "--store-check" in OS.get_cmdline_user_args()
var _store_n := 0
var _store_bad := 0
var _store_first := ""
const _STORE_KEYS := ["pos", "alive", "yaw", "hp", "detached", "kind", "blob", "off", "mm", "idx", "ffar", "fi", "ph", "v", "gz", "lift", "ch",
	"inert", "lp", "sp", "gb", "gst", "gg", "dwl", "dwu", "latched", "air", "wu", "dn", "cl", "bl", "dcd", "pst", "tv"]  # (STAGE 2b)
const _PAR_PLACE := ["ch", "mm", "idx", "ffar", "ffar0", "fi", "mv", "mf"]  # (_migrate's: its chunk and slot)


## --prof: where the host's swarm tick goes ("SWARM" line every 2 s).
var _prof_on := OS.get_cmdline_user_args().has("--prof")
var _pf :=[0, 0, 0, 0, 0]  # activate us, step us, creatures stepped, ticks, worst tick us


## =============================================================================================
## BETA-BETA SEPARATION AND ATTACK SLOTS (host). The Developer, 2026-10-09: "10 Grappler-class
## shouldn't all stand on the same tile battering you."
## Only individuals near their prey take part (the far mass is a formation shape already):
##   * Grappler-class (within SEP_NEAR of their prey) and every active Destroyer push each other
##     apart: G_SEP between two Grapplers, GD_SEP Grappler to Destroyer, D_SPACING between two
##     Destroyers (this replaced _charge's all-pairs shouldering). Grapplers shoulder the Tank-class
##     near them aside (GT_SEP).
##   * Tank-class within SEP_TANK_NEAR of their prey get a light spread (T_SEP; at most
##     SEP_TANK_MAX of them): a crowd doesn't collapse onto one point. Soldiers: none (stomped
##     underfoot anyway; not worth the frame).
##   * Attack slots: Grapplers closing on one prey (within SLOT_ENGAGE) each take a slot on rings
##     round it. The first ring is at claw reach (SLOT_R, inside G_CONTACT_R) and holds as many as
##     fit G_SEP apart (5); the rest wait on rings SLOT_GAP further out (past SWING_START_R: they
##     don't swing from there), each keeping the bearing it came in on, spread apart. Nearest go in
##     first; one already in the first ring keeps its place (SLOT_KEEP). A slot is the creature's
##     ring offset round its prey (_rgx / _rgz: _behave walks it there); a braced one shuffles
##     round (or back out) to its slot at SLOT_SIDESTEP. Reassigned every SLOT_EVERY s.
## A soft push: a share of each overlap per tick (SEP_RATE, by the pair's masses: a swinging or
## knocked-down Grappler is an anchor), each move capped at SEP_MAX_V; no rigid physics.
## A spatial hash of the participants (rebuilt per tick, flat arrays: no Dictionary per cell),
## half-neighbourhood pair search, at most SEP_NEIGH_CAP pushes per creature per tick.
## Clients: the host moves c["pos"] (and the grid) and the snapshots carry it: puppets follow.
## --nosep: all of it off (the old behaviour, A/B); --seplog: Grapplers' closest pair, twice a
## second; --prof: a "SEP" line with its cost.
## =============================================================================================
static var SEP_NEAR := _sep_near_arg()  # Grapplers this close to their prey take part (160 till 2026-10-26: the trailers' herds clipped into each other further out)
static func _sep_near_arg() -> float:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--sep-near="):
			return float(a.substr(11))  # (tests: the A/B)
	return 900.0
const FORM_SPREAD := 1.45  # (every herd's mass over this x its asked-for ground: _ready's formations)
const SEP_TANK_NEAR := 70.0  # Tank-class this close to their prey get the light spread
const SEP_LIST_MARGIN := 40.0  # (m) the candidate lists (every ACTIVATE_EVERY) take in this much more
const SEP_TANK_EVERY := 2  # the Tank-class spread runs every this many ticks (with that many ticks' push)
const _EMPTY: Array = []
const SEP_TANK_MAX := 96  # at most this many Tank-class in the spread per tick (the first found)
static var G_SEP := 15.0 * float(SIZE_K["grappler"])  # Grappler to Grappler, centre to centre (body and splayed legs; scythe tips may cross)
const GD_SEP := 19.5  # Grappler to Destroyer (8.5 + 11)
static var GT_SEP := 9.0 * 0.5 * (float(SIZE_K["grappler"]) + float(SIZE_K["tank"]))  # Grappler to Tank-class
static var T_SEP := 5.5 * float(SIZE_K["tank"])  # Tank-class to Tank-class
const SEP_CELL_B := 30.0  # the big ones' hash cell (>= the largest separation, D_SPACING)
const SEP_CELL_T := 10.0  # the small hash's cell (Tank-class and Grapplers: >= GT_SEP, T_SEP)
const SEP_HASH := 1024  # buckets per hash (a power of two)
const SEP_NEIGH_CAP := 6  # pushes per creature per tick, at most
const SEP_RATE := 12.0  # share of an overlap resolved per second (x dt, at most all of it)
const SEP_T_RATE := 8.0  # the Tank-class spread: softer (5 till the Developer 2026-11-18: "tanks massing all on one spot")
const SEP_D_RATE := 6.0  # Destroyer against Destroyer: 3/s each, as _charge's old shouldering (a column packed in formation leans apart, not bursts)
const SEP_MAX_V := 24.0  # m/s: the most separation moves one creature
const SEP_MIN_MOVE := 0.04  # (m) a smaller push this tick is let go
const M_TANK := 1.0  # masses: who gives way to whom
const M_GRAPPLER := 4.0
const M_DESTROYER := 10.0
const M_ANCHOR := 1000.0  # a swinging or knocked-down Grappler: it doesn't budge
static var SLOT_R := 15.8 * float(SIZE_K["grappler"])  # the first ring: claw reach (inside G_CONTACT_R, where it braces; 13.5 -> 15.8: it fights from ~15 m, the Developer 2026-10-17)
static var SLOT_GAP := 24.0 * float(SIZE_K["grappler"])  # each further (waiting) ring this much further out (clear of the first ring's abdomens)
const SLOT_ENGAGE := 120.0  # Grapplers this close to their prey take slots
static var SLOT_KEEP := 12.0 * float(SIZE_K["grappler"])  # (m) a Grappler already in the first ring keeps its place against newcomers this much nearer
const SLOT_EVERY := 0.25
const SLOT_SIDESTEP := 7.0  # m/s a braced Grappler shuffles to its slot
var _sep_on := not OS.get_cmdline_user_args().has("--nosep")
var _sep_log := OS.get_cmdline_user_args().has("--seplog")
var _sep_g: Array = []  # active Grapplers near their prey (rebuilt with _activate: _sep_lists)
var _sep_t: Array = []  # active Tank-class near their prey
# This tick's participants (flat, indexed 0..n-1): the big ones first (_sn_b of them), then tanks.
var _sc: Array = []
var _sx := PackedFloat64Array()
var _sz := PackedFloat64Array()
var _sm := PackedFloat64Array()  # mass
var _sev := PackedFloat64Array()  # this tick's push weight: 0 not due (a far Destroyer between its LOD steps), else ticks' worth
var _sdx := PackedFloat64Array()  # the push this tick
var _sdz := PackedFloat64Array()
var _sk := PackedByteArray()  # kind (K_*)
var _scnt := PackedByteArray()  # pushes so far this tick
var _skey := PackedInt64Array()  # its cell (in its own hash)
var _snext := PackedInt32Array()  # the next in its bucket
var _skey2 := PackedInt64Array()  # the same in the small hash (Tank-class and Grapplers; -1: not in it)
var _snext2 := PackedInt32Array()
const _HN_X := [0, 1, -1, 0, 1]  # the half neighbourhood: its own cell and the four ahead
const _HN_Z := [0, 0, 1, 1, 1]
var _shb := PackedInt32Array()  # big ones' buckets: first participant (-1: none)
var _sht := PackedInt32Array()  # Tank-class buckets
var _sn_b := 0
var _sk_rate := 0.0  # min(1, SEP_RATE * dt)
var _sk_trate := 0.0
var _sk_drate := 0.0  # (Destroyer against Destroyer)
var _sk_gtrate := 0.0  # (Grappler against Tank-class: on the spread's ticks)
var _slot_t := 0.0
var _slots := {}  # Grappler id -> its ring (0: the first, at claw reach)
var _slot_p := {}  # Grappler id -> the prey its slot is round
var _sep_pf := [0, 0, 0, 0, 0, 0, 0, 0, 0]  # us, ticks, big, tanks, pairs pushed; us in: slots, gather, pairs, move
var _sep_pairs := 0
var _sep_line := ""  # (--prof) the SEP line, printed with the SWARM line (_prof_swarm)
var _seplog_t := 0.0


## DESTROYER-CLASS AGAINST DESTROYER-CLASS (bugs 2026-10-25 #7, the Developer: "destroyers need collision with each
## other or something"). The soft shouldering above (SEP_D_RATE: 3/s a side of the overlap, capped at SEP_MAX_V) never
## kept two apart: one charging at 50 m/s runs ~17 m deep into another before the push holds it, at 24 m/s the most
## it may be moved, so they ran through each other; and only active ones took part, so a charge ran straight
## through the standing ones of a formation's mass and the dormant ones. Now:
##   * a body: closer than D_BODY (their bodies, 2 x 12 m) the overlap is taken out at once (by their masses), and
##     the one closing gives up its closing speed (c["v"]: it slows, its stride with it: no running on the spot
##     pressed against another): a Destroyer stops against another, or shoulders off it sideways;
##   * the standing ones count: the mass's and the dormant Destroyer-class within D_ANCHOR_R of an active one are
##     in the pass as anchors (fixed: they're not simulated; only the active one gives way). Rebuilt with
##     _activate (_d_anchor_list), their positions read each tick.
## Cost: the anchors are a handful near the active ones (a few hundred Destroyer-class at most in a sortie: one
## cell test each per 0.2 s), in the same hash as the rest. Nothing new is sent (the snapshots carry where they are).
static var D_BODY := 2.0 * float(_RADIUS["destroyer"])
const D_ANCHOR_R := 90.0
const D_HARD_V := 90.0  # m/s: the most the body contact moves one (well over a charge's speed)
const D_BLOCK_T := 1.0  # s pressed against another before it swings off round it (_charge) or calls the line reached (the vanguard)
const D_BLOCK_DECAY := 0.5  # (x its steps' time) the time pressed runs down this much slower than it builds up, while free
const D_BLOCK_SWING := 0.9  # rad off its way it swings
const D_SWING_T := 2.5  # s it keeps to the swung line
const D_VG_ARRIVE := 160.0  # m: the vanguard's goal on the line counts as reached this far off when the ones already there block it
var _dall: Array = []  # every Destroyer-class (rebuilt when the creature list grows)
var _dall_n := -1
var _danc: Array = []  # the anchors this pass
var _sbrk := PackedFloat64Array()  # (per participant: the closing speed it gives up this tick)
var _sn_anc := 0  # (the anchors' first index among the big ones)
var _dcell := {}
var d_contacts := 0  # (tests, DSEP CHECK: Destroyer-class body contacts seen, pair-ticks)
var d_inside := 0  # (tests: pair-ticks with one deeper than 3/4 of a body inside another)


## THE DESTROYER-CLASS FLATTEN THE FOREST (bugs 2026-10-25 #2, the Developer: "destroyers are moving through the
## forest, in reality they should be levelling trees as they move"). Host, once a tick (main.gd): each Destroyer-class
## on the move snaps the trees and poles under its body (Props.trees_at: its trunk-reach circle, D_FELL_R; buildings
## stand) and they fall the way it's going, through the props' own break (Props.break_prop: the stump, the fall, the
## splinters, the crash) and its network event (Net.send_prop_break: every client fells the same tree, nothing new
## on the wire). A rotating share a tick: an active one every D_FELL_EVERY ticks (at a charge's 50 m/s, 2.5 m: inside
## its reach), one in its formation's mass every D_FELL_MASS_EVERY (a herd's march, ~2 m).
const D_FELL_R := 9.0
const D_FELL_TOP := 16.0
const D_FELL_V := 2.0  # m/s: slower than this it isn't shoving through anything
const D_FELL_EVERY := 3
const D_FELL_MASS_EVERY := 15
var d_felled := 0  # (tests: trees the Destroyer-class brought down)
const D_HOUSE_R := 8.0  # m: a house this near its body's middle (its footprint) comes down under it
var d_houses := 0  # (tests: houses, shops and sheds the Destroyer-class went through)
var d_blocks := 0  # (tests: THE CITY GOES DOWN, sturdy (not big) buildings it shoved down)
var _d_shove := {}  # building id -> m of shoving at it so far (THE CITY GOES DOWN; kept: another can finish it)
const D_BLOCK_R := 10.0  # m from its middle to a block's footprint: at its face (the sturdy push leaves it ~8.4 m out)
const D_WALL_BRAKE := 1.5  # a second: the share of its speed a Destroyer-class square on into a sturdy building's face gives up
var d_walled := 0  # (tests: BETA put back out of a sturdy building)


## Creatures within ACTIVE_R of any pilot break off from the formation's mass and become
## individuals.
var _act_wake := PackedFloat64Array()  # per target: x, z, wake radius


## The Laser-class break off further out (LASER_ACTIVE_R: a rifle's reach): a pilot standing off a
## nest can see and shoot the ones in the middle of the herd, not just the screen in front of it.
const LASER_ACTIVE_R := 520.0


## The Destroyer-class break off at their charge's reach (the Developer 2026-10-19, THE CAPTAIN'S WING report
## #24: "destroyers not moving normally / in far render mode, they should be charging by this distance": at
## 626 m they stood in their formation's mass, drawn and animated as a herd, because only ACTIVE_R (340 m)
## broke anything off, while their charge reaches D_CHARGE_R). Within D_ACTIVE_R of a pilot each one is an
## individual (the attention budget then decides which come: ATTN_PICK_R, ATTN_CAP), stepped by the think-rate
## LOD and drawn by the near meshes. A few per formation (its "dest" list): cheap; they may go past MAX_ACTIVE
## by D_ACTIVE_EXTRA, as the Laser-class may.
const D_ACTIVE_R := 700.0
const D_ACTIVE_EXTRA := 24
var d_breakoffs := 0  # (tests: Destroyer-class broken off at their charge's reach)


## THE VANGUARD (the Developer 2026-10-20, THE CAPTAIN'S WING round 2 report #10: "destroyers should be charging
## not walking slowly at this distance": an engaged formation 0.9-1.2 km off the flight and ~1.7 km off the line,
## its Destroyer-class plodding along in its mass, because only a pilot within D_ACTIVE_R broke any off). An
## awake formation's Destroyer-class run out ahead of it at a pilot or at the line (the defences' trench
## sections: line_pts, Defences.setup) once either is within D_VANGUARD_R of them: broken off, each heading
## for its goal (_lpv[c["id"]], refreshed every _activate) at full tilt. Inside D_ACTIVE_R of a pilot the attention
## budget takes over as before (ATTN_PICK_R); the line it runs into, where the exposed units draw it on. A few
## per formation (its "dest" list) under the same D_ACTIVE_EXTRA cap; stepped by the charging LOD.
const D_VANGUARD_R := 1400.0
const D_VANGUARD_HYST := 150.0  # m: a vanguard goal, once given, kept this far past D_VANGUARD_R (as _activate_forget keeps it)
const LINE_PT_GAP := 120.0  # m between the line's points (line_pts: a subsample of the trench sections)
var line_pts := PackedVector2Array()  # the line's trench (x, z), the Destroyer-class vanguard's goal (Defences.setup)
var d_vanguard := 0  # (tests: Destroyer-class sent off ahead of their formation by the vanguard rule)


## The vanguard's goal as _charge sees it: no prey (never touched: far above it), only where it runs.
class VanguardGoal:
	var alive := true
	var agl := 1000.0
	var slot := -1
	var sim_pos := Vector3.ZERO
	var vel := Vector3.ZERO
	var phase := "mech"

static var _VANGUARD := VanguardGoal.new()


## THE GENERAL ATTACK (the Developer 2026-10-25, LASERJAGD on the coast: "all the destroyers are after me at this
## point, they should proceed with a general attack not ALL chase me"). The vanguard's goal used to be the NEAREST of
## the pilots and the line within D_VANGUARD_R: once a pilot was nearer than the line, every Destroyer-class of every
## formation in reach (and every one broken off without a claim, re-armed each pass) ran at that one pilot. Now each
## presses the wave's objective, by its own lot (D_PILOT_LOT, fixed by its id):
##   * the OBJECTIVE: the nearest point of the line or allied unit (the defences, the depot's / the town's units,
##     the convoy's trucks: everyone's target) within D_VANGUARD_R;
##   * a few (1 in D_PILOT_LOT[0] with an objective in reach, 1 in D_PILOT_LOT[1] without: the open field) go for
##     the FLIGHT instead: one pilot drawn by its lot from those in reach (spread over the flight, not the nearest)
##     and a spot of its own D_PILOT_SPREAD round it (the flight's ground, not a homing on one machine);
##   * the rest, with no objective in reach, keep with their herd (the formation marching on its own objective).
## Those near a pilot still peel off at it through the attention budget (ATTN_CAP: a Destroyer-class 2-4 a pilot);
## a lot drawn for the flight with no pilot in reach takes the objective. distance INF: nothing (keep with the herd).
const D_PILOT_LOT := [5, 3]
const D_PILOT_SPREAD := Vector2(50.0, 140.0)  # m round its pilot: the least and the most


var _dg_pil := PackedFloat64Array()  # the pilots a Destroyer-class's vanguard may go for: x, z each (_dg_prepare)
var _dg_all := PackedFloat64Array()  # every pilot among the targets (up, down, out of the machine): x, z each
var _dg_unit := PackedFloat64Array()  # the allied units alive (the objective's: THE GENERAL ATTACK): x, z each
var _lp_grid := {}  # Vector2i cell (D_VANGUARD_R square) -> PackedInt32Array of line_pts indices, in order
var _lp_n := -1  # (line_pts' size the grid was built for)


## Tests (--dcharge-log): every Destroyer-class alive in an awake formation within D_ACTIVE_R of a pilot,
## five times a second: still in its formation's mass (the bug: report #24), broken off, charging (winding up
## or running at its prey: "dwu" / "dwl" with a claim on a pilot), creeping in. Every 5 s a DCHARGE line; a
## miss is one in the mass inside (D_ACTIVE_R - 50) m for more than a second. The verdict (each line): PASS
## with no misses and at least one charge seen once any came that close.
static var _dch_log := "--dcharge-log" in OS.get_cmdline_user_args()
var _dch := {"t": 0.0, "near": 0, "mass": 0, "miss": 0, "charging": 0, "creep": 0, "seen": 0, "charges": {}}
var _dch_in := {}  # id -> s in the mass inside the reach


## Set by _activate: some of a formation's mass within a pilot's reach couldn't break off
## (MAX_ACTIVE). Then rounds landing near the local pilot still look in the mass (weapons.gd:
## the MASS_NEAR2 skip assumes everything that close broke off).
var mass_held := false
## Set each tick by update: the local pilot is one the BETA hunt (in targets). Not (a spectator: "prey": false, the HORDE
## scenes' "invulnerable and ignored"): nothing breaks off round them, so the MASS_NEAR2 skip would leave the mass near
## them in reach of no round at all; the Developer 2026-11-15 "i was goin right up close and not hitting them".
var local_hunted := true
## THE ONLOOKER: that spectator's machine is there all the same. A formation's mass has no bodies (body_push looks only at the ones
## broken off), so herds walked through it, Destroyer-class and all, till an A-10 in reach woke them (the Developer 2026-12-14, the
## A-10 DUSTBOWL scene: "a destroyer near me didnt wake and was able to pass through it with no collision before it woke"). So the
## mass within ONLOOKER_R of it breaks off as round any pilot, still not for it: they keep with their herd, or go for the scene's
## own prey; and they're kept broken off till it's ONLOOKER_KEEP further away.
const ONLOOKER_R := 70.0
const ONLOOKER_KEEP := 40.0
const ONLOOKER_UP := 80.0  # m over the ground: higher than this it's in nobody's way
var _onlooker := Vector2.INF  # (INF: none)


## Tests (--swarm-hash=<tick>): the host's whole BETA state at that swarm tick, as one hash (who's alive, broken
## off, where to the centimetre, hp, the active list's order): two runs that should be the same simulation
## (--fixed-fps, the same seed; --swarm-threads=0 against threads) must print the same.
var _hash_at := -1


## --swarm-thread-verify (tests): every threaded scan is done again on this thread and compared, formation by
## formation; SWARM THREAD VERIFY PASS / FAIL at the end (_exit_tree).
var _tverify := "--swarm-thread-verify" in OS.get_cmdline_user_args()
var _tv := [0, 0, 0]  # passes, formations compared, mismatches


## The swarm's per-formation passes on WorkerThreadPool (--swarm-threads=0: all on the main thread, the A/B).
static var threads := not ("--swarm-threads=0" in OS.get_cmdline_user_args())
## THE GAME ACROSS CORES, stage 1 (docs/multicore_plan.md): C++ passes split over threads of the swarm's own.
## On by default: the building push (SwarmCore.sturdy_push_mt). --mt-step: the BETA's step too (SwarmCore.step_mt:
## measured a loss, so off; kept for the A/B). --threads=off: every one of them on the main thread as before (the A/B
## inside one build). --mt-chunks=<n>: the threads a pass is spread over, this one included (half the logical cores, at
## most 6; under 6 logical cores 1: no threads of its own). --swarm-thread-verify: each split pass run again on one thread
## from the same state and compared exactly (SWARM MT VERIFY PASS / FAIL at the end).
static var mt := not ("--threads=off" in OS.get_cmdline_user_args())
static var mt_step := "--mt-step" in OS.get_cmdline_user_args()
static var mt_chunks := _mt_chunks_arg()
var _mt_on := false  # (this swarm: the native passes are split)
var _mt_step := false  # (...the step among them)


static func _mt_chunks_arg() -> int:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--mt-chunks="):
			return clampi(int(a.get_slice("=", 1)), 1, 32)
	var n := OS.get_processor_count()
	return clampi(n / 2, 2, 6) if n >= 6 else 1  # (a 2-core / 4-thread PC keeps its cores for the frame and the render thread)
## THE REFRESH (the Developer 2026-12-13, THE DUSTBOWL FLAT: "you can fly away from them, but other tank class near to you just sit
## idle as the pool of which beta are awake and able to chase you is taken up by the ones you first encountered"; "it needs to
## recheck and refresh the list periodically based on where I am, and what beta are near me"). Both lists follow the pilots:
##   * who breaks off (_activate, every ACTIVATE_EVERY): the nearest first (they went in their formation's order, anywhere
##     inside ACTIVE_R); full, with ones still in the mass (or dormant) within HUMAN_CLOSE_R of a human, the ones
##     standing at their places with no claim that are REFRESH_GAIN further off or more go back into the mass, farthest first, at
##     most REFRESH_MAX a pass, and the near ones break off in their stead (_refresh_active). Never one hunting, mid-attack, on a
##     job (the story's, a shield's, the wall's), a Destroyer- or a Laser-class (their own rules).
##   * who hunts (_attend, every ATTN_EVERY; THE SWAP): a pilot's cap full, a claimant ATTN_SWAP_GAIN further off than a fresh one
##     gives it its place. The gain keeps it from going back and forth.
## The totals are as before (MAX_ACTIVE, HUMAN_RESERVE, ATTN_CAP). --no-refresh: off (the A/B).
static var refresh_on := not "--no-refresh" in OS.get_cmdline_user_args()
const REFRESH_GAIN := 90.0  # m
const REFRESH_NEAR := 45.0  # m: ...less for one right by a human: 1.2 x how far it is, this at the least (2026-12-14, the 5,000 of THE DUSTBOWL FLAT: full, ones 30 m off slept on while others 100 m off held their places)
const REFRESH_MAX := 32  # a pass (each is a few MultiMesh writes, twice: FORGET_MAX's cost)
const REFRESH_HOME := Vector3(6.0, 25.0, 60.0)  # m from its place it may be put back from: near, past 200 m and past ACTIVE_R of a human (it's put there at once)
const ATTN_SWAP_GAIN := 90.0  # m
var _act_hu := PackedFloat64Array()  # per human the BETA hunt: x, z
var _act_near := false  # this pass: the nearest first (refresh_on)
var _act_gn := 0  # ...how many each formation's scan keeps for anyone's places, and for the humans'
var _act_hn := 0
var refreshed := 0  # (tests) how many have gone back for a nearer one
## THE PUT-BACK (the Developer 2026-12-14, the 5,000: "if they are no longer in the awake slot, they disappear"). One going back into
## its mass was put on its own place in it at once, from wherever it stood: 2-3 m off in a packed herd, up to REFRESH_HOME /
## ATTN_REJOIN_R on its way home from a chase, so it blinked out in sight of the pilot. Now it goes back in where it stands (_put_back):
## that's its place (_off; _set_place) while it's in the mass, and the one it came from (_home) is its again once it breaks off
## or is revived. In a herd at rest it keeps the way it faced too, till the herd sets off ("odd", _face_travel). A Destroyer- and a
## Laser-class still go to their own. The clients are sent the place and the way it faces (Net EV_BETA_REJOIN).
static var put_back_on := not "--no-put-back" in OS.get_cmdline_user_args()  # (tests: the A/B, at its own place at once)
var gen_walk := {}  # id -> the tick it's given up at: out of a generator's hole (Swarm.gen_out), it walks to its place before it goes back into the mass
const GEN_WALK_T := 1500  # ticks
var _home := {}  # id -> its own place in its formation, while _off is another
## THE REAL EXTENT (2026-12-14): a formation's "rx" / "rz" are the size it was asked for, and its BETA can stand well outside it: a
## column's Destroyer-class are 24 m of depth each, so sixty trail 1,450 m back from the head of a 520 m column. Whatever asks "can
## any of it be in reach of here" goes by "ext" (the furthest x and z of any of its places) and "er" (the furthest out); by rx / rz
## the tail slept on beside a pilot, and no shell or blast reached it.
var _act_tg := PackedFloat64Array()  # per target: x, z, its reach (ACTIVE_R, more on foot)
var _act_todo := PackedInt32Array()  # the awake formations this pass
## Broken-off individuals within KEEP_R of a human are never left lying dormant (they keep with their herd or hunt,
## on the think-rate LOD and THE GLIDE), and dormant ones a human comes within KEEP_R of wake, while the active
## count is under KEEP_CROWD / WAKE_CROWD of MAX_ACTIVE (crowded: as before, the cap rules).
const KEEP_R := 1000.0
const KEEP_CROWD := 0.8
const WAKE_CROWD := 0.7
## At most this many individuals let go (back into the mass, or dormant) a pass: each is a few MultiMesh writes,
## and the fly-through at 65 m/s left whole herds behind at once (2-3 ms passes on the i5, double on the laptop).
## The rest go 0.2 s later; all of them hundreds of metres from every pilot (ACTIVE_R x 1.3 at least).
const FORGET_MAX := 48
const ACT_PHASE := 4  # ticks between _activate's three parts (wake the dormant, then let go the far ones)
var _act_k := 1000
const WAKE_CELL := 1024.0  # (> every wake radius: ACTIVE_R x 1.6 on foot, D_ACTIVE_R a Destroyer-class's, KEEP_R a human's sight)
var _wake_grid := {}


## THE UNJAM (2026-10-27, the stall watch's Destroyer-class "goal" / "state" in the ljv2 jobs with the bigger waves),
## once a pass, GDScript only (between the steps: the GDScript and C++ steps both see its result, parity unchanged):
##   - an active Destroyer-class pressed (dbk) for over D_UNJAM_T s against a standing one (an anchor: dormant, or in its
##     formation's mass) wakes that one: two charging ones shoulder apart and swing round each other (_separate,
##     _charge's dsw), where one pressed nose-on to a statue swung off and came back onto it, again and again;
##   - a wind-up held over D_WIND_MAX s (turning onto a prey it never squared up to) launches.
const D_UNJAM_T := 3.0
const D_WIND_MAX := 2.0  # (its wind-up is D_WIND_T: a held one is one that never squared up)
var unjams := 0
var _dwu_t := {}  # id -> _herd_t its wind-up was first seen this pass
var _jam_t := {}  # id -> s pressed against a standing one (counted a pass at a time)


static var _unjam_off := "--no-unjam" in OS.get_cmdline_user_args()  # (tests: the A/B)


## WAKE_GRACE: one woken from dormant isn't let go again for this long. Woken by a human's sight (KEEP_R) or a pilot's
## reach and let go four ticks later by its own target's distance, before _activate_destroyers had given it its
## vanguard goal, a Destroyer-class went dormant and awake every pass at the edge of everyone's reach: stood up from
## its rest pose each time, it crouched to wind up afresh at every waking and never launched (the stall watch's
## "state" in ljv2_S_coast_4401 / 4402, 2026-10-27).
const WAKE_GRACE := 3.0
var _woke := {}  # id -> _herd_t it was last woken from dormant


## --glog (diagnostic): every second, each living Grappler-class within GLOG_R of the player:
## its state (mass: still in its formation's body; act: broken off, hunting; dorm: left
## behind), distance, the way it faces against the way it moved since the last line (BACK: more
## than 120 deg off), hp, the hits it took and the damage they did (claw: through the guard);
## and GHOST: the player's rounds that went through a drawn Grappler nothing could hit.
const GLOG_R := 600.0
var _glog_on := OS.get_cmdline_user_args().has("--glog")
var _glog_t := 0.0
var glog_ghosts := 0
var _gshoot_on := OS.get_cmdline_user_args().has("--gshoot")
var _gshoot_t := 0.0
var _gshoot_i := 0


## --tlog (diagnostic): the Tank-class pounce in numbers, a TLOG line every 5 s (running totals):
## wind-ups and their mean crouch, leaps, their mean / top launch speed, latches and misses
## (landed short) with the mean time in the air of each, kills in the air; with --tshoot, ten real
## 36 mm rounds a second from the player's machine at the drawn body (led) of a Tank-class in the
## air 25-400 m off, and how many of those rounds struck one in the air.
var _tlog_on := OS.get_cmdline_user_args().has("--tlog") or OS.get_cmdline_user_args().has("--tshoot")
var _tshoot_on := OS.get_cmdline_user_args().has("--tshoot")
var _tl_t := 0.0  # sim seconds
var _tl_next := 5.0
var _tl_shot := 0.0
var _tl_i := 0
var tl := {"wind": 0, "wind_s": 0.0, "leaps": 0, "v": 0.0, "vmax": 0.0, "latch": 0, "latch_s": 0.0, "miss": 0, "miss_s": 0.0,
	"air_kill": 0, "shots": 0, "air_hits": 0, "apex": 0.0, "latch_w": 0, "c_leaps": 0, "c_air_s": 0.0, "c_lift": 0.0, "tumbles": 0}


## A Destroyer's gallop (the swarm shader's bound): its ground speed in whole m/s and a phase
## offset into INSTANCE_CUSTOM.z, rewritten only when the whole-m/s speed changes. The offset
## is shifted then so the stride carries on smoothly at the new rate (the shader's phase is
## TIME * rate(speed) + offset); each one starts on its own phase so a line doesn't march in step.
## The rest of its motion goes in INSTANCE_CUSTOM.x (< 0 while it's alive: the shader's lean into
## a launch, its skid, its bank into a turn, a flinch), worked out here from its speed and heading
## (the host's own; a client's from the snapshots it moves its puppet by: no extra net fields):
## the acceleration (smoothed, D_MX_A m/s2 a step) and turn rate (1 deg/s a step), and a hit's
## time. x = -(1 + a + 128 t + 8192 h). Rewritten when a step changes by two, or by one with the
## speed or after D_MX_HOLD s (a handful of writes a second at most while it changes).
const D_MX_A := 0.5
const D_MX_A0 := 48  # (a's step for 0 m/s2: -24 .. +39.5)
const D_MX_T0 := 32  # (t's step for 0 deg/s: -32 .. +31)
const D_MX_HOLD := 0.3
const D_FLINCH_AGAIN := 1.1  # s from one light flinch's start before another (a stream of rounds: one at a time, played out)
const D_FLINCH_T := 0.8  # s a hit's flinch lasts (then h goes back to 0: its 12.75 s clock never wraps round into a second one)
const D_STAGGER_T := 1.7  # s the 120 mm's stagger lasts (h + 255: its legs buckle, swarm.gdshader)


## The charge's wind-up (BETA overhaul E, approved as a fair warning): a Destroyer that has stood
## still (or whose formation has: one breaking off a moving stampede charges straight on, as it
## did) holds D_WIND_T s before it launches, head down, crest forward, legs digging in (the swarm
## shader's, from INSTANCE_CUSTOM.z = -2 - beta_t at its start). The clients see it start through
## the attack event (Net.send_beta_swing, code D_WIND_CODE: no new traffic per frame, no protocol
## change: an older client ignores it as a Grappler code for a non-Grappler).
const D_WIND_T := 0.7  # (= swarm.gdshader D_WIND_T)
const D_WIND_V := 2.0  # m/s: slower than this when it goes for its prey, it winds up first
const D_WIND_CODE := 128


## Its charge's acceleration at speed v (m/s2): explosive off the mark (KINDS accel), easing off
## toward accel_top as it nears its top speed.
## --d-old-accel (tests): the old flat 5 m/s2 build-up and speed-only time to contact, the A/B.
static var _d_old := OS.get_cmdline_user_args().has("--d-old-accel")


## Once a tick: the living targets, where they are, and how strongly they draw the BETA (a
## human out of their machine: every BETA nearby turns for them, instinctively; a downed
## machine too), as flat arrays: the step reads these, never the pilot objects' properties
## (sim_pos is a getter). Whether the prey is alive, and its height, are still read live where
## an attack is decided (a bite earlier in the same tick may have killed it).
var _tn := 0
var _tobj: Array = []
var _tpx := PackedFloat64Array()
var _tpz := PackedFloat64Array()
## (THE GAME ACROSS CORES: what the step's worker threads read of a target in place of its object, filled with the rest in
## _cache_targets while the passes are split: its height above the ground, its sim_pos.y, and bits 1: downed, 2: latched on)
var _tagl := PackedFloat64Array()
var _tpy := PackedFloat64Array()
var _tst := PackedByteArray()
var _tw := PackedFloat64Array()  # distance multiplier: lower draws harder
var _twd := PackedFloat64Array()  # ...for a Destroyer (INF: never its target)
var _soft_n := 0  # pilots out of their machines (pods, on foot) among the targets
var _tpil := PackedByteArray()  # 1: a pilot (budgeted: only its claimants hunt it), 0: an allied unit
var _tslot := PackedInt32Array()
## The think-rate LOD's distance multiplier per target (LOD_NEAR / LOD_FAR): 1, or an AI pilot's own
## "lod_k" when no human is near its fight (THE OTHER FLIGHT, scripts/other_wing.gd: 2-3 kilometres off
## every human, the BETA round it think at the rates they would further off; up close, every tick still).
var _tlk := PackedFloat32Array()
var _bpos := PackedVector3Array()  # each formation's position this tick
var _th := PackedFloat32Array()  # Terrain.heights (shared, read-only): the step inlines Terrain.height
var _tflat := PackedFloat32Array()  # Terrain.flat (empty on the corridor)
var _tfarm := PackedFloat32Array()  # Terrain.farm (terrain v2: the micro-relief's farmland)
var _trelief := false  # Terrain.relief_on (terrain v2)
var _road := PackedFloat32Array()  # the zone's road coefficients (Terrain.road_a1..road_x0)
const T_N := 1025  # = Terrain.N, HALF, CELL (checked in _ready)
const T_HALF := 16000.0
const T_CELL := 32000.0 / (T_N - 1)


## SIMULATION LOD (perf pass 3, host): the humans' eyes (main.gd's _ai_lod: every human pilot, this machine's
## camera), every 0.5 s; empty = off. An allied unit's fight (the army's vehicles, the line's exposed units) more
## than EYE_LOD_MID m from all of them counts as further off for the think-rate LOD (its lod_k, as an AI flight's
## from main.gd / OtherWing): the BETA in contact with it still step every tick, the ones closing in at a third
## or a sixth (with that many ticks' time). A pilot's lod_k is its own (an AI machine's from _ai_lod).
const EYE_LOD_MID := 1200.0
const EYE_LOD_FAR := 2600.0
var eyes := PackedVector3Array()


## =============================================================================================
## THE ATTENTION BUDGET (host; docs/beta_attention.md). The Developer, 2026-10-13: "when they are
## charging they should basically ignore the player, since they have an objective elsewhere. One or
## two can break off and target the player if they are grounded etc. ... don't have an entire herd
## all mob a player; some should carry on, a few nearby maybe try to attack".
## A creature's default is its herd's objective: its place in its formation's mass, wherever the
## mission drives that (the line, the outpost, the route: Defences' assaults, the story's marches
## and streams, a free formation's drift) or the ground it holds (a nest, a halted mass). Only one
## holding a CLAIM on a pilot hunts that pilot. Every ATTN_EVERY s (_attend):
##   * each pilot (players, wingmen; not the allied units: anyone may go for those, they are the
##     objective) gets a cap per kind by how exposed it is (ATTN_CAP: out of the machine or downed,
##     grounded and slow, low or slow, fast and low, high), x ATTN_GUARD from a herd at rest
##     (guarding its ground, more of it turns on an intruder), 0 for a kind that can't reach its
##     height (ATTN_REACH). A Destroyer never goes for a pilot out of the machine (as before).
##   * claims are sticky: kept until the pilot gets away (ATTN_LOSE_R) or dies, or it climbs out of
##     the kind's reach; a cap that drops (the pilot climbs, speeds up) lets the farthest go, only
##     ones held ATTN_HOLD s and not mid-leap, mid-swing or down. Swapped for a nearer one only by
##     THE SWAP (ATTN_SWAP_GAIN closer at least).
##   * room under a cap goes to the nearest unclaimed ones within ATTN_PICK_R (the best placed);
##     a Destroyer only if the pilot is ahead of it, within ATTN_D_PATH of its path (or it's standing).
## The rest keep with their herd (_herd_move: back to their place in the mass, moving on with it; a
## Destroyer runs for its place, at most a little over its herd's pace). They still run into a pilot
## in their way: the small ones' ram contact, a Destroyer's trample and crush. Story prey
## (story_prey) and the Laser-class (their own rules) are outside it. One that falls far behind every
## pilot near its place goes back into its mass (_rejoin) instead of lying dormant where it stood.
## Network: nothing new is sent (the snapshots carry where they go). --noattn: off (every one that
## breaks off hunts the nearest, as before); --attnlog: an ATTN line every 2 s (and with --prof).
const ATTN_EVERY := 0.25
const ATTN_SWAP_R := 300.0  # m: a claimant this far off its pilot gives its place up to a fresh one in reach (THE SWAP, swarm_core; nearer, to one ATTN_SWAP_GAIN closer)
var _attn_pil_max := 0  # the most pilots alive at once this mission (THE DEAD'S SHARE, swarm_core)
const ATTN_HOLD := 4.0  # s a claim is held at least before a smaller cap may take it back
const AT_EXPOSED := 0  # out of the machine (a pod, on foot) or downed
const AT_GROUND := 1  # on its legs (under 4 m), under 15 m/s: walking, standing, landed
const AT_LOW := 2  # running on its legs, or hovering / jumping under 30 m below 25 m/s
const AT_FAST := 3  # under 30 m at 25 m/s or more (NOE)
const AT_HIGH := 4  # 30 m up or more (HAF)
const AT_NAME := ["EXPOSED", "GROUND", "LOW", "FAST", "HIGH"]
## Per kind (Tank, Soldier, Grappler, Destroyer), per tier: how many may hunt one pilot. (Retuned
## against QA: docs/beta_attention.md.)
const ATTN_CAP := [[30, 28, 28, 28, 6], [12, 0, 0, 0, 0], [6, 6, 6, 6, 0], [2, 4, 4, 4, 3]]  # (Soldier-class only at the EXPOSED: a pilot out of the machine or downed, the Developer 2026-11-18: "soldier class cant do anything to [a TSF] anyway ... they are more for eating downed pilots, hunting foot humans"; was 12, 8, 8 on its legs / LOW / FAST. FAST as LOW, the Developer 2026-11-18: "it needs raising anyway": NOE past a herd at 700 km/h, Grappler-class beside him ignored him; was [14, 3, 4, 3])  # (2026-10-14: the Developer, "boost the numbers": Tank-class swarm in huge numbers; LOW and FAST raised against the A/B: the Tank-class swarm a machine on the move too, those that can catch it)
## (Destroyer-class: [1, 2, 2, 0, 0] till 2026-11-02, the Developer's #5, "destroyers here not moving": a herd standing
## round its Laser-class kept all but one or two of its Destroyer-class stock-still beside a flight in it, none at all
## for a machine on the move; "More chase me": now 2 / 4 / 4 / 3 / 3, x ATTN_GUARD from a herd at rest. Still none for a
## pilot out of the machine, none above ATTN_REACH; only the Destroyer-class's row changed, MISSION_RULES 3.2's exception.)
## A pilot ON FOOT (out of the machine: a pod, a pilot on foot; not a downed machine), by how well each kind senses a
## human (the Developer 2026-11-18, the lore: "soldier class have the best senses for humans, destroyers barely any ...
## destroyers ignore, grapplers mostly ignore, tank class go for you and soldier class home in on you"): per kind (Tank,
## Soldier, Grappler, Destroyer) how many may hunt them, picked from how far, given up past how far. (Before: the EXPOSED
## caps [30, 12, 6, 0] and each kind's ATTN_PICK_R / ATTN_LOSE_R.) A Grappler-class only one, and only stumbled on.
const FOOT_CAP := [30, 24, 1, 0]
## A landed escape pod is "on foot" too, but FOOT_CAP's 30 Tank-class and 24 Soldier-class all heaped on it (the Developer 2026-11-21,
## HORDE: "still pile on at the pod", "too many eating"): this many of each kind claim it, even from a herd at rest (no ATTN_GUARD).
const POD_CAP := [5, 4, 0, 0]  # (Grappler-class: none, the Developer 2026-11-21: "tanks and soldiers go for it, grapplers dont bother")
const FOOT_PICK_R := [340.0, 540.0, 80.0, 0.0]  # (540: about the wake radius on foot, ACTIVE_R x 1.6)
const FOOT_LOSE_R := [850.0, 1100.0, 200.0, 0.0]
const ATTN_GUARD := [3.0, 3.0, 3.0, 1.5]  # x the cap from a herd at rest (rounded up): guarding its ground, it turns on an intruder harder
const ATTN_MOVING_V := 1.5  # m/s: a formation faster than this is on its way somewhere; slower, at rest
const ATTN_PICK_R := [340.0, 300.0, 340.0, 700.0]  # m: picked from this close (ACTIVE_R: a small group in reach all comes; the cap holds a big one back; a Destroyer-class from D_ACTIVE_R, where it breaks off: 450 till 2026-10-19, report #24)
const ATTN_LOSE_R := [850.0, 650.0, 850.0, 790.0]  # m: the pilot got away (claimants hound a machine that runs: they keep after it this far; a Destroyer-class no further than its charge, D_CHARGE_R: 900 till 2026-10-27, one held a claim at 825 m standing still for good, the stall watch's "goal")
static var ATTN_REACH := [LEAP_RISE_MAX + LATCH_R - BODY_Y, 9.0, 26.4 * float(SIZE_K["grappler"]), 18.0 * float(SIZE_K["destroyer"])]  # m AGL each can get at (a leap's LEAP_RISE_MAX + LATCH_R - BODY_Y: 35.2, the leap test's own sum, the Developer 2026-11-18; a bite W_REACH_AGL, a swing SWING_REACH_AGL, a trample: its height)
## A PILOT RIGHT BESIDE ONE SENT SOMEWHERE ELSE (a player 2026-12-14, THE SEAWALL: "they seem to be aggrod on the shelters before
## switching to me"; the Developer: "they can go for shelters but shouldnt ignore players right next to them"): a story prey
## that `yields` (SeawallSite.Lure) gives way to a pilot within YIELD_R, under the budget's own caps and reach (_attend); once
## he's YIELD_LEAVE_R off or its claim on him is gone, it's back after what it was sent at. --no-yield: off (the A/B).
const YIELD_R := 140.0  # m (SeawallSite._sweep_pass's "in a pilot's face")
const YIELD_LEAVE_R := 260.0  # m
var _yielded := {}  # id -> [what it was sent at, the pilot it turned on]
var _yield_on := not ("--no-yield" in OS.get_cmdline_user_args())
const ATTN_D_PATH := 70.0  # m either side of a Destroyer's heading: "near its path"
const ATTN_BUSY := F_AIR | F_WIND | F_SWING | F_DOWN  # mid-attack: its claim isn't taken back
const ATTN_LEAD := 1.5  # s: keeping with its herd, it aims this far ahead of its place
const ATTN_GAIN := 0.6  # 1/s: how hard it closes on its place
const ATTN_D_HOME := 10.0  # m: a Destroyer this close to its place in a herd at rest stands
const ATTN_D_BRAKE_K := 3.0  # (x its brake: easing off to its herd's pace)
const HERD_SETTLE := [4.0, 3.0, 10.0, 10.0, 4.0]  # m from its place in a standing herd: there (Tank, Soldier, Grappler, Destroyer, Laser)
const ATTN_REJOIN_R := 60.0  # m from its place: far from every pilot, it goes back into its mass
const ATTN_CREEP_STOP := 0.85  # x ATTN_PICK_R: a herd at rest's broken-off ones edge in to this far from their nearest pilot (_herd_move)
const ATTN_CREEP_MAX := 382.0  # m: ...but never stop further off than this (a Destroyer-class picked from 700 m since 2026-10-19 would have stood at 595 m, out of every gun's reach: a stalled hunt, sd_coast_S; 382 = the old 450 x 0.85)
const ATTN_CREEP_V := [5.0, 4.0, 5.0, 7.0]  # m/s: how fast they edge in (Tank, Soldier, Grappler, Destroyer)
const ATTN_REJOIN_MAX := 24  # at most this many go back into their mass a pass (_activate): no hitch when a herd moves off
## A claimant goes in with intent (_behave's "keen"): the fewer that come, the more each one counts.
const ATTN_RUSH := [1.35, 1.3, 1.25, 1.0]  # x its run speed closing on its pilot (Tank, Soldier; the Grappler 1.0 -> 1.25, 135 km/h, the Developer 2026-11-17: "more lethal")
const ATTN_FLANK_R := 40.0  # m: the most it swings out to come in from its own bearing round the pilot
## A Tank-class whose prey is up off the ground (over LEAP_HIGH_AGL) stands off its own distance from the point under it,
## T_RING_MIN..T_RING_MAX by its id, on its own bearing: a ring round him it leaps from, not a heap right under him (the
## Developer 2026-11-18, hovering ~31 m up: "tanks massing all on one spot below me ... not to mass in one spot").
const T_RING_MIN := 10.0
const T_RING_MAX := 26.0
const ATTN_LEAP_D := 82.0  # m: a Tank-class claimant coils for a leap from this far (others 70; the leap reaches 85)
const ATTN_LEAP_RATE := 2.6  # /s: the chance a second it coils, in reach (others 1.2)
const LEAP_NERVE_D := 40.0  # m: the boldest coil from the full reach, the most cautious only from this close (per creature)
const LEAP_EAGER := Vector2(0.25, 1.0)  # x the coil rate, per creature: the hesitant .. the eager
const ATTN_SWING_V := 26.0  # m/s: a Grappler claimant swings at a machine slower than this going past (others 15)
const ATTN_D_TURN_K := 1.6  # a Destroyer claimant swings round this much harder after its prey
const _AK := 1048576.0  # (sort keys: decimetres x _AK + id)
var _attn_on := not OS.get_cmdline_user_args().has("--noattn")
var _attn_log := OS.get_cmdline_user_args().has("--attnlog")
var _attn_t := 0.0
var _attn_log_t := 0.0
var _attn_us := 0
var _attn_n := 0
var _ag := PackedByteArray()  # per formation: 1 at rest (guarding), 0 on its way, 2 at rest and holding its place (b["holds"])
var _acap := PackedInt32Array()  # per target x kind x (on its way, at rest): the cap
var _aheld := PackedInt32Array()
var attn_stats := {}  # (tests / --attnlog) the last logged pass: slot -> [tier, held Tank, Soldier, Grappler, Destroyer]; "herd", "hunt"


## A broken-off Laser-class keeps with its group (bugs 2026-10-25 #5, the Developer: "laser class don't appear to
## ever move, they should try and stick with their groups when possible"): until then one that broke off (a pilot
## within LASER_ACTIVE_R) stood where it broke off for good, its formation marching on without it, and was left
## lying there dormant when the pilots went (never back into its mass: _rejoin_ok left the Laser-class out). Now it
## walks after its place in its formation's mass (as _herd_move's keeping with the herd, at most LASER_FOLLOW_V),
## and stands only while it irradiates (LaserNet's charge or a beam: braced, it fires from where it stands). Its
## walk is drawn from c["lv"] (_laser_write). Returns its move (velocity). Host; the snapshots carry where it is.
const LASER_FOLLOW_V := 9.0  # m/s: a Laser-class scuttling after its group (a herd on the march makes ~7)
const LASER_TURN := 1.2  # rad/s


## The Destroyer's charge. Fast in a straight line, hopeless at turning: it builds up speed
## while the prey is roughly ahead, can only swing its heading a few degrees a second at full
## tilt, and once the prey is off to the side (a sidestep, a hop) it thunders past, bleeds speed
## off slowly, and comes round in a wide arc at a crawl before opening up again. Tramples by
## its real heading. What its contact does to a TSF is DestroyerImpact's (by its closing speed
## and how square on: a shove, knocked flat, or down for good; onto its back: the legs); a machine
## already lying downed in its path is crushed; a pod or a pilot on foot in its path is crushed
## under foot (it never goes after them: _behave). Returns the move (velocity) for this step;
## shoulders other Destroyers apart (c["pos"]).
var _dact: Array = []  # living active Destroyers (rebuilt with _activate)
var _dpup: Array = []  # client: the Destroyers among the puppets (_puppet, each tick; _dact is the host's, empty here)
const D_PUP_LAUNCH := 0.6  # s after its wind-up a guest takes one gathering speed for a charge (a walk setting off isn't one)


## A pod, or a pilot on foot, lying in a Destroyer's path (host, each step it's moving): crushed
## under foot (at D_TRAMPLE_V or more; slower, it caves the pod in partly: LastResort.pod_hit).
## Never sought out (_behave leaves them to the small ones), only not stepped round. One blow
## per pass (c["uf"]: the swarm clock it last trod on someone).
const D_CRUSH_V := 3.0
const D_DOWN_W := 1.5  # a downed TSF draws a Destroyer less than one on its feet (_twd: x its distance)


var _pod_log := OS.get_cmdline_user_args().has("--podlog")


var _dlog := OS.get_cmdline_user_args().has("--dlog")
## --herdlog (tests): each Destroyer's first time within 40 m of its prey (HERDARRIVE) and, as the
## swarm's built, each formation's Destroyer layout (HERD). _herd_t: the host's swarm clock (the
## herd's weave runs on it).
var _herd_log := OS.get_cmdline_user_args().has("--herdlog")
var _herd_t := 0.0


var _wlog := OS.get_cmdline_user_args().has("--pintest") or OS.get_cmdline_user_args().has("--wlog")
var _hiss_t := 0  # (ms) the last pounce hiss: a pack winding up together isn't a wall of noise


# --- A TSF's body against the BETA (host): Soldier-class stomped, Tank-class rammed (_contact,
# from _behave's own reach test: no extra scan), Grappler-class knocked over (knock_g, from
# main.gd _beta_bodies' body_push contact). ---

## Who a target is, for contact (_tm, per target, by _cache_targets): soft (allied units, a pilot
## on foot: the old rules), a TSF on its feet or in the air, a TSF lying downed.
const TM_SOFT := 0
const TM_UP := 1
const TM_DOWN := 2
var _tm := PackedByteArray()
## A TSF's feet reach this far over a small one's back (NOE skims low: its legs hang down).
const RAM_AGL := 2.5
## Soldier-class: their bite on a downed TSF (main.gd / Wingman: x 0.08 s off the hull's
## breach timer, every 1.2 s each): slow peeling at the hatch. A TSF on its feet: nothing.
const WARRIOR_PEEL := 0.75
static var WARRIOR_BITE: float = BetaKinds.num("warrior.attack.bite", 6.0)  # (its bite on anything else in reach: a pilot on foot, an allied unit)
## Tank-class rammed by a TSF, one roll per creature per RAM_CD s of contact, by the impact
## speed v (closing, or 0.6 x the TSF's ground speed if more): crushed with chance
## (v - RAM_V0) / RAM_V1 in RAM_K_MIN..RAM_K_MAX (on the legs, a full run ~13%; a boosted skim ~80%;
## a NOE ram 95%),
## the TSF taking RAM_DMG + RAM_DMG_V x v on the legs and a stagger (main.gd "ram_tank"). A
## survivor grabs on with chance RAM_LATCH at a standstill, falling RAM_LATCH per RAM_LATCH_V m/s
## to RAM_LATCH_MIN; otherwise it's flung aside.
const RAM_V0 := 25.0
const RAM_V1 := 60.0
const RAM_K_MIN := 0.03
const RAM_K_MAX := 0.95
const RAM_LATCH := 0.3
const RAM_LATCH_V := 60.0
const RAM_LATCH_MIN := 0.04
const RAM_CD := 1.2
static var RAM_DMG: float = BetaKinds.num("tank.attack.ram_dmg", 1.0)
static var RAM_DMG_V: float = BetaKinds.num("tank.attack.ram_dmg_v", 0.06)
const RAM_STAGGER := 0.12  # of the TSF's ground speed lost per one it bursts (main.gd, Wingman)
## Grappler-class knocked over: down DOWN_MIN..DOWN_MAX s by the impact (getting up included,
## the shader's last G_RISE), taking DOWN_VULN x damage while it lies there.
const DOWN_MIN := 2.0
const DOWN_MAX := 4.0
const DOWN_VULN := 1.5
var ram_log := OS.get_cmdline_user_args().has("--ramlog")
var _crunch_ms := 0


const LEAP_G := 60.0  # m/s2: its arc falls this hard (a snap across the gap, not a float)
const LEAP_ICPT_V := 40.0  # m/s: a machine faster than this over the ground is leapt at where the leap can meet it (_leap)
const LEAP_ICPT_T := 1.3  # s: (the longest such leap it looks for)


# --- THE AMBUSH (the Developer 2026-11-07: "I just want a slightly better chance of them jumping during NOE low passes,
# they currently arent a threat as long as arent flying snail speed") ---
# A Tank-class coils only within ~80 m and crouches ~0.5 s, so a pass at 150 m/s was gone before it sprang, and its
# leap (84 m/s at most) landed behind. Now a few times a second every pilot flying fast and low (AMB_V, AMB_AGL) looks
# down its track: a Tank-class ahead of it, within AMB_LAT of the line, may coil early (AMB_CHANCE, one roll a pass),
# its crouch timed so it springs as the machine arrives, and it leaps for where the two can meet (_leap's intercept).
# Off to the side or behind, slow flight, walking: the old rule alone. Host only (the swarm's step).
const AMB_EVERY := 0.2  # s between looks
const AMB_V := 50.0  # m/s over the ground: a pass this fast
const AMB_AGL := 25.0  # m: and this low
const AMB_LAT := 20.0  # m either side of its track (15 until 2026-11-11: the Developer, "a tad more of a threat" at NOE)
const AMB_CHANCE := 0.45  # (0.3 until 2026-11-11)
const AMB_GAP := 0.9  # s (1.2 until 2026-11-11): at most one ambusher a machine this often (a pass over a herd: a pounce or two, not a pile)
const AMB_WU := Vector2(0.35, 0.9)  # s: the crouch it may time (shorter: it'd be no tell; longer: it's still too far)
const AMB_ROLL_HOLD := 3.0  # s: one roll a pass
var _amb_t := 0.0
var _amb_on := not OS.get_cmdline_user_args().has("--amb-off")  # (--amb-off: the A/B, the old rule alone)
var _amb_rolled := {}  # id -> _herd_t of its last roll
var _amb_last := {}  # pilot slot -> _herd_t of its last ambusher


const FLUNG_G := 24.0  # (one knocked flying by a mech's legs: a limp tumble, not a spring)


# --- the pounce's weight ---
## A Tank-class leaping onto a TSF hits it: a few tonnes against ~50, so on its own it's FELT (a
## jolt and a slam through the frame, from the side it came) far more than it moves the machine.
## Only a long, fast leap (closing faster than POUNCE_SHOVE_V) shoves it a little, up to
## POUNCE_SHOVE_MAX m/s; several landing together (within POUNCE_STACK_T) add up, and enough of
## them at once (POUNCE_STAGGER m/s of shove between them, or POUNCE_STAGGER_N) stagger it. Never a knockdown by
## itself (the weight of a pile on it is what pins it: PilotMech.pin_chance, main.gd).
const POUNCE_V0 := 11.0  # m/s closing speed: under this it's barely felt
const POUNCE_V1 := 75.0  # a full-speed long leap (the leap is capped at 84 m/s; a short one closes at ~45)
const POUNCE_SHOVE_V := 52.0  # (a leap from 40 m or more)
const POUNCE_SHOVE_MAX := 1.8
const POUNCE_STACK_T := 0.5  # s
const POUNCE_STAGGER := 3.0  # m/s of shove stacked up ...
const POUNCE_STAGGER_N := 4  # ... or this many landing together
var _pounce_stack := {}  # slot -> [msec of the first in this stack, count, shove sum, staggered]
var pounce_log := OS.get_cmdline_user_args().has("--pouncelog") or OS.get_cmdline_user_args().has("--ramlog")


## Where on a TSF a Tank-class holds on (c["part"], an index into this): the part its bites eat
## (main.gd _latch_effects: the owner of the machine applies them) and where the models draw it.
## Each part takes only so many (CLING_CAP): a full one sends the next elsewhere.
const CLING_PARTS := ["torso", "head", "l_arm", "r_arm", "l_leg", "r_leg", "l_jump", "r_jump"]
const CLING_CAP := [4, 1, 2, 2, 2, 2, 2, 2]
const CLING_ROOM := 17  # (CLING_CAP summed)
## A DOWNED machine takes at most this many clinging (the Developer 2026-11-09: "infinite tank class pile on", 32 on one): over it no leap or ram
## latches on, and the Tank-class claim on it is let go (_attend) so they take other prey, or hold off with their herd.
const DOWN_CLING_MAX := 12
## A landed escape pod takes at most this many gnawing at it (the Developer 2026-11-21, HORDE: "still pile on at the pod", "too many
## eating"): the rest get no claim on it (_attend) and hold off or go elsewhere. (LastResort.POD_GNAW is per clinger: the siege is slower.)
const POD_CLING_MAX := 3
## Over this height (m, the block's middle: EjectPod.REST_H as it sits on its airbags) an escape pod is in the air, or in a wingman's
## hand: nothing latches on (the Developer 2026-12-16: "bailed with tanks on me still": leapers met it on its way out, rode it the 90 m
## and were gnawing as it touched down). Once it's down they can come for it as before.
const POD_AIR_AGL := 1.7
## Bodies are laid down at least this far (m, plus the kind's half-size) from a landed pod's middle, never heaped on it (_off_pod).
const POD_CLEAR := 3.5


# --- The new look's animation states (BETA overhaul E, 2026-10-12) ---
## Each machine works these out for itself from where things are, near its own pilot, every
## ANIM_EVERY s, for the swarm shader to draw (never sent: no traffic): a Soldier-class within
## W_REACH_R of a machine reaching for it, its head rearing back and striking (an anim_x code, 0 /
## 1, in its free INSTANCE_CUSTOM.x; the host's bites time the strikes: z = 1 + _bt); a
## Grappler-class braced against a downed machine pinning it, claws hooked into it, hauling at it
## (c["gpin"]: G_PIN_Z in its z, _g_turn). Visual only: where they are, their hits and their bites
## are as before. Off in the old look (--beta-look=old). (The Tank-class's are to come on its
## rebuilt model.)
const ANIM_EVERY := 0.1
const ANIM_R := 160.0
## The Tank-class's gait by how fast it really goes (the Developer 2026-12-05 #1: "beta here walking sideways very fast animation
## but not actually moving barely at all": a creeping one, or a formation's mass drifting at 4 km/h, played its 80 km/h run).
## Stood: its idle (4); under TANK_GAIT_RUN_V: its walk (TL_WALK, swarm.gdshader tank_walk_speed); over it: its run (0).
## Down to the walk again only under TANK_GAIT_RUN_V * TANK_GAIT_BACK (no flicker on the line).
const TL_WALK := 2
const TANK_GAIT_RUN_V := 8.0  # m/s
const TANK_GAIT_BACK := 0.8
## EFFECTS & ANIMATION (CPU) (Game "cpufx", main._apply_quality): the two above as this machine draws them. Visual only.
static var anim_every := ANIM_EVERY
static var anim_r := ANIM_R  # m from this machine's pilot (the near meshes: further off it isn't seen)
const W_REACH_R := 10.0  # m from a machine (on its feet or down) a Soldier-class reaches for it
const W_REACH_AGL := 9.0
static var G_PIN_R := 20.0 * float(SIZE_K["grappler"])  # m centre to centre (G_CONTACT_R 15.5: braced against it, it holds about 12 m off)
const G_PIN_Z := 8.0  # (added to its z on top of G_BRACE_Z: swarm.gdshader)
var _soldier_vat := BetaMeshes.soldier_vat_on()  # (the v2 Soldier-class's baked cycles: its climb and search levels)
var _anim_t := 0.0
var _anim_log := OS.get_cmdline_user_args().has("--animlog")  # (tests: ANIM lines every 2 s)
var _anim_log_t := 0.0
var _anim_tp: Array[Vector3] = []  # this step's targets: x, z, y 1 if down
var _anim_us := 0
var _anim_n := 0


## THE FEEDING spots (EvacPressure.scream_at, every machine: [pos, engine s]): a Soldier- or Tank-class standing within
## FEED_SPOT_R of one that's fresh is drawn eating (the host's own feeders are marked "feed" besides).
static var feed_spots: Array = []
const FEED_SPOT_R := 10.0
static var _feed_anim_test := "--feed-anim-test" in OS.get_cmdline_user_args()  # (tests: every inert Soldier- / Tank-class drawn eating: the beta_lineup)


## --- A formation at a stand (the Developer 2026-10-20, THE CAPTAIN'S WING report #12: "some beta walking in
## place here"; #10's Destroyer-class "walking slowly": an engaged formation halted (ENGAGE_R; slows since 2026-12-06), and every
## creature in its mass kept its walk / run cycle, going nowhere). Every machine, for its own drawing (never
## sent): each awake formation's real ground speed, measured every STILL_EVERY s from where it is (a story
## driver or the line's assault move it by hand, vel 0); under STILL_V m/s its mass stands: the Tank-class
## idle (an anim_x code: swarm.gdshader's TV_IDLE), the Soldier-class stand searching (level 3, as a stalled
## individual does), the Grappler-class braced on guard (G_BRACE_Z), the Destroyer-class standing (z -1);
## moving again, back to their gaits (eased). Only on a change (and every STILL_REFRESH s for the ones that
## came back into the mass since); the broken-off ones are their own (_anim_step, _d_gait, _g_turn).
const STILL_EVERY := 0.5
static var still_every := STILL_EVERY  # (EFFECTS & ANIMATION (CPU): the mass's walk / stand pose, visual only)
const STILL_V := 0.8
const STILL_REFRESH := 2.0
const STILL_MIN := 400  # BETA posed a tick at the least (_still_drain)...
const STILL_TICKS := 90  # ...and enough that all of them are done in this many ticks
var _still_q: Array = []  # the formations waiting for it (their "sp_q": in here; "sp_i": how far along; "sp_f": force the pose)
var _still_qi := 0
var _still_t := 0.0
var _still_rf := 0.0
var still_n := 0  # (tests: formations standing now)
var _still_log := "--stilllog" in OS.get_cmdline_user_args()


# --- Grappler attacks: drawn as a standalone mesh while it swings ---
## Two attacks (the Developer, 2026-10-09).
## The lateral swipe, its common attack: a quick wind-up (one club cocked back out to the side,
## the body twisting away from it), then a wide flat sweep across its front that clips whatever's
## there: the arm on the side it lands (it can take the arm and its gun), the hull's flank and,
## on a full blow, the head; a knock sideways and a stagger. Never a kill from a full-health
## machine. Its reach shrinks with the target's speed across its front (SWIPE_DODGE): a machine
## dodging sideways is caught less easily than one standing still.
## The overhead slam, its power move: it rears up with both clubs high for over a second (it stops
## turning to follow at SLAM_TRACK_END: Alt dodge, a jet step or backing off takes you out of it),
## then brings them down: torso and legs crushed and the machine knocked over, every time; a
## machine already down may be crushed outright. Miss and the clubs are stuck in the dirt: a long
## recovery (SLAM_MISS_END) with its back and flanks open (EXPOSED_MULT). It picks the slam
## SLAM_SHARE of the time, more against a target that's stopped, damaged or down (_pick_attack).
const ATK_SWIPE := 0
const ATK_SLAM := 1
## (sized for the 15 m Grappler-class: it starts an attack on prey within SWING_START_R, below
## SWING_START_AGL; a swipe lands within SWIPE_REACH below SWIPE_REACH_AGL, a slam within
## SLAM_REACH below SLAM_AGL)
## A machine with this many BETA clinging to it is left to them (the Developer 2026-11-03: "a grappler basically sees a
## TSF covered in tank and leaves them to it", "only slam downed TSFs if there is one tank etc"): more pilots eaten alive.
const G_LEAVE_COVERED := 2
static var SWING_START_R := 27.5 * float(SIZE_K["grappler"])  # (26 -> 27.5 with the v3's longer matched blades, 2026-10-16)
static var SWING_START_AGL := 26.4 * float(SIZE_K["grappler"])  # (17.5 until 2026-11-17: up to the leaping high swipe's reach, HSWIPE_JUMP; the C++ swarm's pre-check too)
static var G_LOW_AGL := 17.5 * float(SIZE_K["grappler"])  # (the old SWING_START_AGL: the dash only below this)
static var SWING_REACH_AGL := 20.0 * float(SIZE_K["grappler"])
## The swipe is a level hook now (2026-10-29: the claw ~4.5 .. 8 m up across its front, not chopped down from
## overhead): a machine whose feet are higher than this is over it.
static var SWIPE_REACH_AGL := 9.0 * float(SIZE_K["grappler"])
const SWIPE_WINDUP := 0.50  # (0.4 -> 0.5: the Developer 2026-10-17, "make its fast attack 0.5 seconds")  # (the Developer 2026-10-17: "a quick left or right side swipe ... should telegraph for 0.4": the claw hauled up high and back over its shoulder)
const SWIPE_STRIKE := 0.18
const SWIPE_END := 1.05  # (s, the whole attack: the wind-up's extra 0.1 s added)
## The swipe on the move (the Developer 2026-10-17: "for their quick attack, let them keep moving forward
## (but reduce their speed slightly for this), they should only stop for their bigger windup attack"):
## begun short of its prey it keeps coming on at this through the swipe (the baked swipe_rm / swipe_lm,
## the legs running), up to G_CONTACT_R; the slam always stops.
static var G_SWIPE_V := float(KINDS["grappler"]["speed"]) * 0.9  # (0.75 -> 0.9, 81 -> 97 km/h: the Developer 2026-11-20, "player is fast, they have moved away often before its had a chance")
## The dash (the Developer 2026-10-17: "quite mobile, it has a short range jump / sprint, very short range
## but makes it more unpredictable, give it a 5 second cool down where it can rush forward with a quick
## side swipe attack"): from G_DASH_MIN .. G_DASH_MAX off, now and then (G_DASH_RATE a second), a crouch
## and a bound covering the gap to its prey in G_DASH_T (the baked dash), straight into a moving swipe;
## then G_DASH_CD s before the next.
const ATK_DASH := 2
## The rearing swipe (the Developer 2026-10-29: "another attack that allows for slightly higher up hits, it kinda
## rears up on its back legs and attempts a swipe higher up"): for prey hovering over the hook (feet above
## SWIPE_REACH_AGL, below SWING_START_AGL). It sits back on its hind legs with one claw drawn back high (a longer
## tell than the hook's), hooks across at ~11 .. 20 m, then drops back onto its front legs: the opening on a miss.
## Stood (it doesn't step in); the baked hswipe_r / hswipe_l (tools/blender/grappler_v3.py pose_hswipe).
const ATK_HSWIPE := 3
const HSWIPE_WINDUP := 0.70
const HSWIPE_STRIKE := 0.20
const HSWIPE_END := 1.6
const HSWIPE_CD := 0.8
static var HSWIPE_REACH_AGL := 18.0 * float(SIZE_K["grappler"])  # (the blade's top ~20 m: feet below this, its legs / hull are in the way)
const HSWIPE_SMEAR_UP := 8.5  # m the smear rides above the hook's (the claw ~12 .. 20 m up)
const G_DASH_T := 0.7  # (0.5 -> 0.7 with the v5 leap's landing, grappler_v5.py DASH_T5)
const G_DASH_CD := 3.5  # (5 until 2026-11-17: more agile)
## The leaps (the Developer 2026-11-17: "give them a moderate jump ... a little more agile, faster"; the anime's pounce, the
## body up, legs hanging, claws spread): the dash's bound leaves the ground, G_DASH_JUMP m at its top; the rearing swipe
## springs up off its hind legs, HSWIPE_JUMP m at the blow, its reach up with it. Drawn on the swing mesh (the creature's
## own pos stays on the ground), off the swing's own clock, so a client's is the same.
const G_DASH_JUMP := 8.0
const G_DASH_AIR := Vector2(0.12, 0.52)  # (grappler_v5.py DASH_AIR)  # s into the bound: off the ground, down again
const G_DASH_PITCH := 0.3  # rad nose-up at the top
const HSWIPE_JUMP := 10.0
const HSWIPE_AIR := Vector2(0.45, 1.25)  # s into it: off its hind legs (late in the tell), down again (the blow at ~0.8)
const G_DASH_RATE := 0.9
const G_DASH_TRACK := 5.0  # (rad/s) turning on its prey as it springs
static var G_DASH_MIN := 30.0 * float(SIZE_K["grappler"])
static var G_DASH_MAX := 68.0 * float(SIZE_K["grappler"])
## THE POUNCE (the Developer 2026-11-20: "reworking its charge attack so its longer, but it kind of combines the charge and
## jump so it does a little pounce on you. You have maybe a second as it wrestles you before you get pinned, any melee
## attack, shield block will get it off, as will a dash, but if you dont you get taken into a knock down"). Its dash on a
## TSF (allied vehicles still get the dash): from G_POUNCE_MIN .. G_POUNCE_MAX off, a long quivering crouch (the tell,
## G_POUNCE_TELL), then a bound at where its prey will be, steering after it in the air, to land on it at G_POUNCE_T.
## Close enough (G_POUNCE_CATCH, low enough: G_POUNCE_AGL) and it's on the machine, wrestling it (G_WRESTLE_T): a sword
## stroke, the shield up or a hard dash throws it off (pounce_break; a wingman by chance, G_POUNCE_WM_P), and it's sent
## back, open to a punish (exposed) for G_THROWN_T; held on, it drags the machine down (a knock down, "grappler_pounce").
## Missed, it lands short and skids (G_POUNCE_MISS_T). The baked "pounce" / "wrestle" cycles when the pack has them
## (tools/blender/grappler_v5.py: keep the timings in step), else the dash's and the rearing swipe's.
const ATK_POUNCE := 4
## (the phase changes a client can't decide itself: remote_swing codes, attack * 2 + 1)
const ATK_P_WRESTLE := 5
const ATK_P_THROWN := 6
const ATK_P_MISS := 7
const ATK_P_PINNED := 8
const G_POUNCE_TELL := 0.6
const G_POUNCE_T := 1.6  # (s) the tell and the bound: it comes down on its prey (or not) here
const G_POUNCE_AIR := Vector2(0.6, 1.6)
const G_POUNCE_JUMP := 10.0  # m at the bound's top (drawn as a lift only on the old dash cycle: the baked pounce has its arc)
static var G_POUNCE_MIN := 40.0 * float(SIZE_K["grappler"])
static var G_POUNCE_MAX := 120.0 * float(SIZE_K["grappler"])
const G_POUNCE_AGL := 5.0  # prey's feet below this to be pounced on (and caught). Was 9 (+3 at the catch): it took machines
## hovering in jump mode (the Developer 2026-11-20: "they can move mid air")
const G_POUNCE_LEAD := 0.8  # of its prey's run over the bound it leads it by at the spring
const G_POUNCE_VMAX := 80.0  # m/s through the air (was 130)
const G_POUNCE_STEER := 10.0  # m/s/s it can bend its bound after its prey (was 45: it chased you through the air; now it commits at the spring)
const G_POUNCE_CATCH := 19.0  # m (centre to centre) at the touchdown: on it
const G_WRESTLE_D := 11.0  # m (centre to centre) it holds on at
const G_WRESTLE_T := 1.0  # s to break free
const G_THROWN_T := 1.1  # s thrown off and open (exposed)
const G_THROWN_DIST := 13.0  # m it's sent back
const G_POUNCE_MISS_T := 0.9
const G_POUNCE_WM_P := 0.5  # an AI wingman breaks free this often
static var G_POUNCE_PIN_DMG: float = BetaKinds.num("grappler.attack.pounce_pin", 18.0)  # torso, dragged down
const SWIPE_CD := 0.3  # (s after it, before the next: one in your face is a constant threat)
static var SWIPE_REACH := 30.0 * float(SIZE_K["grappler"])  # (its blades reach ~19 m ahead of its middle, and it lunges; 28 -> 30 with the v3's longer matched blades, the Developer 2026-10-16: "able to melee more easily")
const SWIPE_ARC := 1.35  # (rad) half the sweep's arc either side of its heading at the blow
static var SWIPE_DODGE := 0.19 * float(SIZE_K["grappler"])  # (0.25 -> 0.19, 2026-11-20 balancing)  # m of reach lost per m/s of the target's speed across its front
const SWIPE_STEP := 24.0  # (16 -> 24, 58 -> 86 km/h, 2026-11-20 balancing) (m/s) it steps in after its prey through the swipe
const SWIPE_TRACK := 3.5  # (2.6 -> 3.5, 2026-11-20 balancing) (rad/s) how fast it turns to follow through the wind-up
const SWIPE_GLANCE := 0.92  # past this share of its reach the claw only clips (SWIPE_CLIP of it, no head)
const SWIPE_CLIP := 0.6
static var SWIPE_ARM: float = BetaKinds.num("grappler.attack.swipe_arm", 62.0)  # the arm on the side it lands (PilotMech.PART_MAX 100)
static var SWIPE_TORSO: float = BetaKinds.num("grappler.attack.swipe_torso", 24.0)  # the hull's flank (150)
static var SWIPE_HEAD: float = BetaKinds.num("grappler.attack.swipe_head", 34.0)  # the head / sensor mast (100), on a full blow, SWIPE_HEAD_P of the time
const SWIPE_HEAD_P := 0.6
static var SWIPE_PINTLE: float = BetaKinds.num("grappler.attack.swipe_pintle", 26.0)  # the shoulder pintle on that side (PART_MAX 60): two full blows jam it, three tear it off
static var SLAM_PINTLE: float = BetaKinds.num("grappler.attack.slam_pintle", 18.0)  # each pintle, the clubs coming down across both shoulders
const SWIPE_SHOVE := 9.0  # m/s thrown sideways, the way the club travelled
const SWIPE_STAGGER := 0.4  # of the machine's own ground speed lost
const SLAM_WINDUP := 1.3  # (the Developer 2026-10-17: "a dual more raised up claw smash with a longer telegraph": reared up, both claws high over its head, held)
const SLAM_TRACK_END := 0.85  # (s) it stops turning to follow: the blow is committed
const SLAM_TRACK := 1.2  # (rad/s) until then
const SLAM_STRIKE := 0.2
const SLAM_END := 1.85  # (was 2.0, then 1.65 with a 1.2 s wind-up: the Developer, 2026-10-16 - "too much stationary after the attack"; the recovery after the blow kept)
const SLAM_MISS_END := 3.0  # missed: the clubs stuck in the dirt, the punish window (was 3.8)
const G_SLAM_BAKED := 2.0  # (the baked slam cycle's own length, tools/blender/grappler_v3.py SLAM_T: its recovery is played faster to fit SLAM_END)
const SLAM_CD := 0.4
static var SLAM_REACH := 30.0 * float(SIZE_K["grappler"])  # (28 -> 30: the longer blades)
const SLAM_ARC := 0.6  # (rad) either side of its heading
static var SLAM_AGL := 12.0 * float(SIZE_K["grappler"])
static var SLAM_TORSO: float = BetaKinds.num("grappler.attack.slam_torso", 55.0)  # standing; a machine already down takes SLAM_DOWN_TORSO
static var SLAM_DOWN_TORSO: float = BetaKinds.num("grappler.attack.slam_down_torso", 60.0)
static var SLAM_LEG: float = BetaKinds.num("grappler.attack.slam_leg", 36.0)  # each leg
const SLAM_SHARE := 0.28
const EXPOSED_MULT := 1.6
static var ALLY_SWIPE: float = BetaKinds.num("grappler.attack.ally_swipe", 60.0)  # (allied vehicles / defences: one blow, kind "grappler")
static var ALLY_SLAM: float = BetaKinds.num("grappler.attack.ally_slam", 120.0)
static var SWING_LUNGE := 7.5 * float(SIZE_K["grappler"])
const G_BRACE_Z := 4.0  # (added to the turn signal in INSTANCE_CUSTOM.z: braced, swarm.gdshader)
const G_RUN_Z := 16.0  # (the v2, not braced and hunting its prey: its charge cycle, swarm.gdshader)
const G_SLOT_SETTLE := 5.0  # m: a hunting Grappler this close to its own spot round its prey (its slot) is there: it stands on guard (gst)
## The Grappler-class v2's baked cycles play (BetaMeshes.grappler_vat_on; --grappler-vat=off: no):
## an attack's own mesh plays its swing from them (_do_swing: g_swing), the swarm's the charge
## (G_RUN_Z), its death on the live mesh for its own length (_falling_d).
static var _G_VAT := BetaMeshes.grappler_vat_on()
static var _G_SWING := ([Vat.cycle(BetaMeshes.grappler_vat(), "swipe_r"), Vat.cycle(BetaMeshes.grappler_vat(), "swipe_l"),
	Vat.cycle(BetaMeshes.grappler_vat(), "slam"), Vat.cycle(BetaMeshes.grappler_vat(), "swipe_rm"), Vat.cycle(BetaMeshes.grappler_vat(), "swipe_lm"),
	Vat.cycle(BetaMeshes.grappler_vat(), "dash"), Vat.cycle(BetaMeshes.grappler_vat(), "hswipe_r"),
	Vat.cycle(BetaMeshes.grappler_vat(), "hswipe_l")] if _G_VAT else [-1, -1, -1, -1, -1, -1, -1, -1])
static var _G_POUNCE := Vat.cycle(BetaMeshes.grappler_vat(), "pounce") if _G_VAT else -1
static var _G_WRESTLE := Vat.cycle(BetaMeshes.grappler_vat(), "wrestle") if _G_VAT else -1
static var G_CONTACT_R := 17.0 * float(SIZE_K["grappler"])  # (centre to centre) up against its prey (15.5 -> 17: it braces and swings from G_STAND, not shoved up to ~12 m)
## Where it fights from (the Developer 2026-10-17: "let it attack from 15m" - from the cockpit at ~12 m its
## claws were off the screen): its swipes step in no nearer than this.
const G_STAND := 15.0
## Behind it a second solid circle, G_ABD_C m behind its middle (local +z), G_ABD_R across
## (body_push, trace): the old abdomen; the v2's rear hump and the stalk's root.
static var G_ABD_C := (6.4 if BetaMeshes.grappler_v2_on() else 11.0) * float(SIZE_K["grappler"])  # (the v2's long body: its rear hump and the stalk's root)
static var G_ABD_R := (4.4 if BetaMeshes.grappler_v2_on() else 3.6) * float(SIZE_K["grappler"])
var grapp_log := OS.get_cmdline_user_args().has("--grapplog")
var _swing_mesh: ArrayMesh


## =============================================================================================
## GRAPPLER CLAWS: SHIELDS THAT CAN BE SHOT OFF. The Developer, 2026-10-09: "make Grappler claws a
## bit bullet resistant (can they also be shot off?) ... harder to kill from the front, so their
## claws are a bit like shields, but they aren't on the par of a Destroyer."
## Its two clubs and scythes are held up in front of it in a guard. A round from inside its
## frontal arc (CLAW_ARC_DEG) that meets it out to one side of its middle (CLAW_X0..CLAW_X1
## across, below CLAW_TOP; Swarm.trace's hit_point, the closest approach to its middle) strikes
## that claw: the body takes CLAW_PASS of it (the AP slug CLAW_PASS_AP), the claw all of it
## (CLAW_HP each, c["chl"] / c["chr"], set on the first strike). Through the gap between the
## clubs, from the flanks or behind, a blast, a ram, knocked over or a missed slam's recovery:
## full damage, as before. A claw at 0 breaks off (_claw_off): chitin and gore, the arm cut to a
## stump in the swarm shader (_cl[c["id"]], bit 1 its left, 2 its right: INSTANCE_CUSTOM.x = 0.1 x
## bits, _claw_x; the attack's own mesh: claw_lost). That side's shield goes, and its swipe: it
## swipes with the other club, and slams weaker (CLAW_SLAM_K); with neither it has no blow at all (it
## used to slam with the stumps at the claws' reach, the report 2026-12-21: "invisible claws can kill you"):
## it still comes on and stands in the way. A claw shot off in an attack's wind-up: the blow from it
## doesn't land (_do_swing); both shot off in a pounce: it can't hold on (_do_pounce).
## Its corpse is the variant with that arm gone (_corpse_variant, unmirrored).
## The host decides; a client predicts the share and tells the host which claw (Net EV_HIT's
## claw byte), and the host tells everyone a claw is gone (EV_BETA_CLAW, remote_claw).
## --clawlog: every claw strike (damage in, through, the claw's HP); --clawtest: a scripted
## volley at the nearest Grappler (front centre / front claw / flank, rifle and AP), then the
## right claw shot off (_claw_test; --clawtest=l: the left).
## =============================================================================================
static var CLAW_HP: float = BetaKinds.num("grappler.armour.claw_hp", 12.0)  # each claw (the body: KINDS hp 9; a 36 mm round 0.3)
const CLAW_PASS := 0.3  # share of a round through a claw to the body
const CLAW_PASS_AP := 0.55  # the 120 mm AP slug: partly stopped
## CLAWS PROOF (the Developer 2026-10-27: "make grapplers claws immune to 36mm fire ... more of a threat but doesn't
## make them bullet sponges"): a 36 mm round on a claw does nothing, to the claw or through it (the chips still fly:
## the player sees it stopped). The 120 mm, the blade and blasts still break them; the gap between the clubs, its
## flanks, back and over the top take 36 mm as ever. Zone bit 16 (a client's claw byte carries it to the host).
## RETIRED 2026-10-29 (the Developer: "my grappler balance changes were ASS, they are unkillable now ... remove bullet
## immunity and allow mild shielding"): a 36 mm round on a claw now takes the claw (it's shot off in ~8) and only
## CLAW_PASS_RIFLE through to the body. The bit stays (a client's claw byte).
const HIT_SWORD_BIT := 64  # (a guest's hit request: the blade's, docs/MP_AUDIT.md 2)
const CLAW_RIFLE_BIT := 16
const CLAW_PASS_RIFLE := 0.15  # (2026-10-29 later: "shooting their claw shoots the claw off, without killing the grappler":
# the claw takes the round whole, the body a little, so a claw goes in ~8 rounds well before the body)
const CLAW_OVER_DEG := 30.0  # a round coming down steeper than this clears the guard (onto its back): the claws cover its front
const CLAW_ARC_DEG := 60.0  # either side of its heading: the guard covers its front
static var CLAW_X0 := 2.6 * float(SIZE_K["grappler"])  # across its front: inside this, the gap between the clubs
static var CLAW_X1 := (10.8 if BetaMeshes.grappler_v2_on() else 11.5) * float(SIZE_K["grappler"])  # ...out to the club's far edge (the v2's clubs: 10.7)
static var CLAW_TOP := 15.0 * float(SIZE_K["grappler"])  # above this (from its feet) it's over the guard
const CLAW_SLAM_K := 0.75  # a one-clawed slam's damage
const CLAW_BIT_L := 1
const CLAW_BIT_R := 2
var _ct_on := Array(OS.get_cmdline_user_args()).any(func(a): return String(a).begins_with("--clawtest"))
var _ct_left := OS.get_cmdline_user_args().has("--clawtest=l")  # (the left claw shot off instead)
var claw_log := OS.get_cmdline_user_args().has("--clawlog") or _ct_on


## --clawtest: 3 s after a Grappler is near the player, a scripted volley at the nearest one,
## through the real trace and hit(): rifle rounds at the gap between its clubs, at its claws,
## from its flank; AP slugs the same (these measuring rounds can't break a claw); then rifle into
## its right claw until it breaks (one-clawed, for a look at it). Each test round meets a body of 1000 hp, and its own is put back after (it lives).
var _ct_t := -1.0
var _ct_step := 0
var _ct_c: Dictionary = {}


## Swipe or slam, at prey p (_tobj[ti]).
var _atk_from := Vector3.ZERO  # (the attacker's position, set by the caller of _pick_attack)


const SMEAR_FADE := 0.3  # s the swipe's smear lingers after the blow
const SMEAR_LEAD := 0.12  # s before the blow it starts (the claw on its way through)
const SMEAR_R := Vector2(6.0, 19.0)  # m: the smear's inner and outer edge round its middle (SWIPE_REACH ~28 m with the lunge)
const SMEAR_Y := Vector2(7.0, 6.0)  # m over its feet at the inner and outer edge (the hook comes through near level, 2026-10-29)
var _smear_m: ArrayMesh = null
var _smear_s: ShaderMaterial = null


## A swinging Grappler-class's attack as 12 bits for the flight recorder (FlightRecorder._scan_beta: its
## BETA flags' bits 8+): the attack (2 bits), its club (+1: bit 2), missed (3), begun on the move (4), and
## how far into it (bits 5-11, 0.04 s steps). 0: not swinging. swing_decode undoes it.
const SWING_Q := 0.04


# --- Hit reactions (the Developer, 2026-10-16: "There is no 'report' to the player whilst shooting BETA...
# some kind of reaction to being shot") ---
## Each machine draws them from the hits it knows of (no new traffic): the host every hit, a client its
## own rounds (hit) and the others' rounds its tracers see strike (react, from weapons.gd). A code in the
## instance's INSTANCE_CUSTOM.y while it's on the ground: -(1 + _bt at the hit + 1024 k), k = 1 + s + 3 d
## + 12 g (swarm.gdshader react_get): s how heavy (_react_s), d where it came from (0 ahead, 1 its right,
## 2 behind, 3 its left), g the Grappler-class's guard (0 none, 1 raising its claws, 2 holding them up, 3
## dropping them and lunging back in). The shader plays it: the Tank-class winces, hunches and jerks away
## (a heavy round staggers it back a step), the Soldier-class is jolted (a heavy round bowls it back, the
## 120 mm off its feet), the Laser-class judders, the Grappler-class rears back from a heavy one and,
## under sustained fire, holds its claws up over its face till the fire stops, then drops them and lunges
## back in. (The Destroyer: _d_flinch.) Visual only: where it is, its hp, its claws' shield (_claw_zone)
## and its attacks are untouched. Only within REACT_R of this machine's pilot; no allocation per hit.
const REACT_R := 220.0
const REACT_T := 2.4  # s a finished reaction's code is left before its instance is written clean
const REACT_AGAIN := [0.4, 0.3, 0.45]  # s: a hit no heavier than the one playing restarts it only after this (by its weight; light 0.22 -> 0.4: a machine gun's stream restarted it every few rounds, a jitter)
const G_GUARD_N := 3  # hits within G_GUARD_WIN s (or one heavy one): up go its claws
const G_GUARD_WIN := 0.9
const G_GUARD_HOLD := 0.75  # s after the last hit they come down, and it comes on again
const G_GUARD_UP := 0.38  # s to raise them (swarm.gdshader)
## The claw shield for real (the Developer 2026-10-17: "a claw shield if its being shot at (the claws are
## basically big rocky things) where it covers itself best it can, it can either stop still for better
## protection or advance under fire for less protection (again at slower than full speed)"): the same
## trigger as the guard above, from every hit (the host's: _g_shot); while it's up ("gg") a planted one
## covers its whole front with its claws crossed (its centre too, higher, a wider arc, and less through:
## G_GUARD_PASS), an advancing one (_g_advances: its temperament) its front less well, at G_GUARD_ADV of
## its speed. The claws take what they stop (they break). Dropped G_GUARD_HOLD s after the last hit, or
## when it attacks.
const G_GUARD_ADV := 0.45
const G_GUARD_PASS := 0.5  # (of the claws' own share through: CLAW_PASS) planted behind its crossed claws
const G_GUARD_ARC := 80.0  # (deg) planted: the arc it covers
const G_GUARD_CLAW := 0.1  # (of a round's damage to the claw itself) planted, the rounds on its claws' broad backs
const G_GUARD_CLAW_ADV := 0.3
var _rx: Array = []  # the creatures with a reaction code written (_react_tick clears them)
var _rx_log := OS.get_cmdline_user_args().has("--rxlog")  # (tests: a REACT line per reaction started)


const RX_KEYS := ["rxy", "rxt", "rxs", "rxg", "rxl", "gw0", "gwn", "glast"]


## A Grappler-class hit and still standing (the Developer, 2026-10-16: "Grapplers should take a bit of
## shooting now to kill but I want to see the effect of that"): where the round went in on its hide
## (the trace's hit point is the ray's closest approach to its middle: backed out toward the shooter
## onto the body), a wound - a gush of ichor and lumps of meat thrown out of it - or, on a claw, black
## shards of chitin; and from then on it bleeds as it moves (_g_bleed), more the more it's hurt.
const G_WOUND_STEP := 0.12


## A Destroyer-class opening up as it's hurt (the Developer 2026-11-03: gore under the guns), as the
## Grappler's: every D_WOUND_STEP of its health lost (not every round), a wound blown open where it was hit,
## a gush and a shower of meat and hide out of it toward the shooter, and from then on it bleeds as it
## runs (_g_bleed), harder the more it's hurt. Not off the crest: the shell turned those.
const D_WOUND_STEP := 0.15


## A wounded Grappler-class (or Destroyer-class) leaves a trail: drops run off its body and pool under it as it goes,
## every BLEED_EVERY s, heavier with its wounds (_blv[c["id"]] 0..1).
const BLEED_EVERY := 0.45


const CORPSE_COLOURS_OLD := {"tank": Color(0.62, 0.14, 0.1), "warrior": Color(0.84, 0.76, 0.7), "grappler": Color(0.8, 0.7, 0.6),
	"destroyer": Color(0.42, 0.3, 0.48), "laser": Color(0.82, 0.62, 0.68)}
## The new look's (swarm.gdshader skin_pal: each kind's flesh as the shader draws it).
const CORPSE_COLOURS_NEW := {"tank": Color(0.55, 0.11, 0.1), "warrior": Color(0.74, 0.72, 0.71), "grappler": Color(0.78, 0.7, 0.66),
	"destroyer": Color(0.56, 0.44, 0.28), "laser": Color(0.5, 0.58, 0.4)}
## false: the old look (--beta-look=old, main.gd; the global beta_look 0).
static var new_look := true
var CORPSE_COLOURS: Dictionary:
	get:
		return CORPSE_COLOURS_NEW if new_look else CORPSE_COLOURS_OLD


## Corpse mesh variants (generic plumbing, for any kind listed): instead of the live mesh bent
## into a death pose by the shader, its dead are drawn with prebuilt corpse meshes (flat, parts
## blown off and left out: cheaper than the live mesh), _corpse_meshes(kind, v) for v = 1..n.
## c["mv"] is a creature's mesh variant (absent / 0: the live mesh). A chunk holds one kind and
## one variant (_chunk_key), so a death sets c["mv"] (_corpse_variant) and _place moves the
## creature into its variant's chunk: the shared world-space corpse chunks (_dead_chunks), not
## its formation's; a revival clears it and _place moves it back into its formation's. Corpse chunks use a copy of the kind's material with corpse_kind 4 (the swarm shader's
## prebuilt corpse: it settles into the mesh and drapes it over the ground's slope).
const CORPSE_MESHES := {"tank": BetaMeshes.TANK_DEAD_VARIANTS, "warrior": BetaMeshes.CORPSE_VARIANT_N["warrior"],
	"grappler": BetaMeshes.CORPSE_VARIANT_N["grappler"], "destroyer": BetaMeshes.CORPSE_VARIANT_N["destroyer"],
	"laser": BetaMeshes.CORPSE_VARIANT_N["laser"]}
var _dead_mesh := {}  # kind -> [[near, far] per variant]
## The corpse chunks, shared by every formation: in world space (under _dead_root, at the world
## origin), keyed by _chunk_key(world cell, kind, mv). Corpses never move, so they needn't ride
## with their formation (_repin passes them over) and a corpse field is one chunk per cell, kind
## and variant, however many formations died there. Not in any b["chunks"] (_activate and the
## allies' scans never look through the dead).
var _dead_chunks := {}
var _dead_root: Node3D

## Corpse variants only near the local player (each machine its own): past CORPSE_NEAR_R every
## corpse of a kind is drawn with the kind's one shared corpse mesh (_far_dead, chunk mv MV_FAR):
## one chunk per cell and kind instead of one per variant. Decided per DEAD_CELL bucket of
## corpses (_dead_cells), a few buckets a tick (_rebucket), with hysteresis: a bucket goes near
## inside CORPSE_NEAR_R - CORPSE_HYST and far outside CORPSE_NEAR_R + CORPSE_HYST. c["mv"] stays
## its real variant; c["mf"] marks it drawn far.
const MV_FAR := 15
const CORPSE_NEAR_R := 400.0
const CORPSE_HYST := 60.0
const DEAD_CELL := 160.0
const REBUCKET_PER_TICK := 6
var _far_dead := {}  # kind -> [near, far] meshes of the shared far corpse
var _dead_cells := {}  # Vector2i(DEAD_CELL cell) -> {"list": corpses, "near": bool}
var _dc_keys: Array = []
var _dc_i := 0


## THE BODY CLEAN-UP (the Developer 2026-11-04: "also need a body clean up if it gets excessive"): past CORPSE_CAP corpses on
## the map (--corpse-cap=N), the oldest that lie more than BURY_R from every pilot are taken out of the corpse chunks into a
## never-drawn grave chunk per kind (_bury: the chunk's swap-remove, as _migrate's; a revival brings one back like any
## corpse). A few a tick (BURY_PER_TICK), checked every BURY_EVERY s; each machine its own (corpses are drawing only).
const CORPSE_CAP := 2500
const BURY_R := 900.0  # (600 -> 900 and never ahead of the camera, swarm_damage.corpse_seen: the Developer 2026-11-28)
const BURY_EVERY := 1.0
const BURY_PER_TICK := 60
var _dead_fifo: Array = []
var _graves := {}  # kind -> its never-drawn chunk
var _bury_t := 0.0
var buried_n := 0
var _corpse_cap := CORPSE_CAP

## THE LEFT CORPSES (the Developer's playtest 2026-11-28 #11/#12, "seem to have run out of beta": the recycled waves only took back
## the dead out of everyone's sight, and at THE SEAWALL nearly all of them lie at the wall in front of the flight, so every wave came
## back smaller till there were none): a corpse in sight whose creature a story revive takes back leaves a copy of itself behind, the
## same mesh, transform and pose, in a never-simulated corpse chunk of its own (_left: one per corpse chunk key), drawn as the corpse
## chunks are (each machine its own: the host's revive; a client's corpses are its own and never revived by a recycle). Past LEFT_CAP,
## whole chunks of them, the oldest first, go once nobody can see them (_left_trim).
const LEFT_CAP := 4000
const LEFT_MAX := 12000  # ... and in sight or not, no more than about this many: a new one takes the place of the oldest near it
var _left := {}  # _chunk_key (of LEFT_CELL cells) -> {"mm", "mi", "rect", "n" (instances), "t" (its last addition, ms), "xf", "cd" (our own copy of its instances)}
var left_n := 0
## What they cost to draw (perf 2027-01-01, a player's SEAWALL at POTATO on a Vega 8, 10-13 fps with 3976 of them; 12000 took 4.7 ms of a
## 7.4 ms frame on an RTX 4090, the same at POTATO as at FARTHEST): a chunk's level of detail is picked by its nearest point, so in a CHUNK
## (700 m) the flight hung over, every corpse was drawn in full. Hence cells of their own, a third the size; the far stand-in sooner than
## the living's (_dead_lod_k: flat on the ground, a third as tall) and, below MODEL DETAIL STANDARD, fewer kept (_corpse_k).
## --left-old: as before (A/B).
const LEFT_TRIM_MS := 1000  # between two looks for chunks to drop
var _left_old := OS.get_cmdline_user_args().has("--left-old")
var LEFT_CELL := CHUNK if _left_old else CHUNK / 3.0
var _left_trim_at := 0


## The far stand-in's edge for the left corpses, of the living's: 0.3 at MODEL DETAIL SHORTEST (240 m, 3 pixels there), 0.55 at STANDARD, 1 at FARTHEST.
func _dead_lod_k() -> float:
	return 1.0 if _left_old else clampf(remap(_lod_mid_base, 800.0, 3000.0, 0.3, 1.0), 0.3, 1.0)


## The most left corpses, in sight or not: LEFT_MAX from MODEL DETAIL STANDARD up, 7000 at SHORT, 2000 at SHORTEST.
func _left_max() -> int:
	return LEFT_MAX if _left_old else int(clampf(remap(_lod_mid_base, 800.0, 1600.0, 2000.0, LEFT_MAX), 2000.0, LEFT_MAX))


## How many corpses are kept out of sight (LEFT_CAP) and how far ahead of the camera one counts as seen (SEEN_R), of the full figures: 0.3 at
## MODEL DETAIL SHORTEST, 0.65 at SHORT, all from STANDARD up.
func _corpse_k() -> float:
	return 1.0 if _left_old else clampf(remap(_lod_mid_base, 800.0, 1600.0, 0.3, 1.0), 0.3, 1.0)


## THE TRAMPLED (THE SEAWALL's breach, the Developer 2026-11-08: "have old corpses get trampled and fade into the ground at the breach"): up to n of
## the dead within r of p2 (a rotating look through the corpse list, so it costs the same however many there are) start sinking SINK_WAIT s from now.
const SINK_WAIT := 8.0
const SINK_S := 5.0
const SINK_V := 1.1  # m/s down
const SINK_LOOK := 500
var _sink: Array = []  # [creature, s]
var _sink_i := 0
const _GONE := Transform3D(Basis(Vector3.RIGHT * 0.001, Vector3.UP * 0.001, Vector3.BACK * 0.001), Vector3(0, -50, 0))
var _no_var := OS.get_cmdline_user_args().has("--novariants")  # (tests: the old shader-posed corpses, for A/B)


## [near, far] for corpse variant v (1..CORPSE_MESHES[kind]).
## [near mesh with its mid LOD, far mesh] per kind, variant, LOD on/off, look and LOD key: made once a session (_ready).
static var _corpse_cache := {}


## The other kinds' corpse variants by how they died: [kind][cause] -> the variants that fit
## (0-based: BetaMeshes.corpse_variant; warrior_dead etc. say what each is); "rear": a Destroyer
## shot from behind (its bare back split open) whatever the weapon but a blast. A cause not
## listed or not known: any variant.
const CORPSE_PICK := {
	"warrior": {CAUSE_RIFLE: [0, 3], CAUSE_AP: [1, 3], CAUSE_BLAST: [2], CAUSE_SWORD: [1]},
	"grappler": {CAUSE_RIFLE: [0, 3], CAUSE_AP: [1, 3], CAUSE_BLAST: [2], CAUSE_SWORD: [4]},
	"destroyer": {CAUSE_RIFLE: [0, 3], CAUSE_AP: [0, 1], CAUSE_BLAST: [2], "rear": [1], CAUSE_SWORD: [4]},
	"laser": {CAUSE_RIFLE: [0, 3], CAUSE_AP: [1, 3], CAUSE_BLAST: [2], CAUSE_SWORD: [1]},
}


## How many death poses each kind has (the swarm shader's corpse()).
const CORPSE_POSES := {"tank": 5, "warrior": 5, "grappler": 3, "destroyer": 3, "laser": 2}
## Corpses still toppling into their pose: [creature, beta_t it fell at], oldest first. Each one is
## written settled (z = 0) once, after Swarm's clock has passed its fall, so a corpse can't
## replay its fall when the shader clock wraps (BT_WRAP); (the new look) one still dying on its
## live mesh (c["mvd"]) goes into its corpse mesh then (DEATH_T: the shader's, 1 s), keeping its
## fall's time, and only settles when its dead colour has faded in (_fading, DEAD_FADE_T).
var _falling: Array = []
var _fall_i := 0
## The Blender Destroyer's falls (BetaMeshes.destroyer_vat): its baked death plays on the live
## mesh (swarm.gdshader, from the fall's time) for its own length, longer than the others' DEATH_T,
## so they settle on their own clock: [creature, beta_t it fell at], oldest first, as _falling.
var _falling_d: Array = []
var _fall_di := 0
## The Destroyers' own (the Developer 2026-10-15: they went to their "flesh and ribs" corpse too soon):
## a dead one lies in its death's last pose on its live mesh D_CORPSE_HOLD s before the corpse mesh.
const D_CORPSE_HOLD := 40.0
var _falling_dd: Array = []
var _fall_ddi := 0
## The dead colour's fade (swarm.gdshader dead_k: darkened, dried, the eyes filmed over) runs this
## long from the fall's time; the falls that are over wait in _fading (oldest first, as _falling)
## until it has, then they're written settled (z = 0: fully dead in the shader). The prebuilt
## corpse swap and the far LOD carry the same fall time, so the fade runs on through them.
const DEAD_FADE_T := 5.0
var _fading: Array = []
var _fade_i := 0
var _settle_d := maxf(1.0, maxf(float(BetaMeshes.destroyer_vat().get("info", {}).get("death_t", 0.0)),
	float(BetaMeshes.grappler_vat().get("info", {}).get("death_t", 0.0))) + 0.1)  # (and the Grappler v2's: both 2.5 s)


## THE SHAKE-OFF QUEUE (perf 2026-10-27): a pilot shaking a whole load off (a tough wingman getting up, the hard
## dash, the spin) killed every clinger in one tick, each with its corpse and gore: 12 ms for a dozen. They're off
## the hull and out of the fight at once (not latched, not active, hidden); their deaths go DIE_Q_PER_TICK a tick.
const DIE_Q_PER_TICK := 3
var _die_q: Array = []


# --- network (clients draw the host's BETA) ---

## Snapshots: each client gets the individuals within SNAP_RADIUS of where the host believes it
## is, 20 times a second. Per creature 8 bytes: u16 id, s16 x and z (1/32 m, +-1 km, relative to the
## packet's anchor), u8 yaw, u8 leap height (1/8 m). Every packet is self-contained: a 12-byte
## header (host clock in ms, anchor x/z) and at most SNAP_PER_PACKET creatures (~1,150 B), so
## a lost packet loses only its own creatures, never the whole snapshot.
## Which creatures go in: the SNAP_NEAR nearest every time; the rest only when the client's
## own extrapolation of them (see _extrap) would be off by more than a distance-scaled
## tolerance, or they haven't been refreshed for SNAP_REFRESH s, at most SNAP_FAR_BUDGET per
## snapshot, taken round-robin.
const SNAP_RADIUS := 800.0
const SNAP_NEAR := 72
const SNAP_FAR_BUDGET := 56
const SNAP_PER_PACKET := 140
const SNAP_Q := 32.0
const SNAP_REFRESH := 2.0
const SNAP_MID := 250.0  # others closer than this get first call on the budget
const SNAP_SCAN := 120
const SNAP_BIN := 10.0  # metres per bin of the distance histogram that finds the nearest
## Host, per client slot: what it was last sent of each creature, by id (packed, no dictionary
## per creature): "rf" 6 floats [t1, x1, z1, t0, x0, z0] (t0 -1: only one sample yet), "ri" 2 ints
## [yaw_q, lift_q], "has" 1 once sent; "rr" the round-robin position.
var _snap_state := {}
var _sn := PackedInt32Array()  # per creature: the _snap_seq it was last looked at in
var _snap_hist := PackedInt32Array()
var _snap_cand: Array = []
var _snap_d2 := PackedFloat32Array()
var _snap_seq := 0
# Per-call scratch for _snap_emit (one snapshot is built at a time).
var _sp_packets: Array = []
var _sp_buf: StreamPeerBuffer
var _sp_in := 0
var _sp_rf := PackedFloat64Array()
var _sp_ri := PackedInt32Array()
var _sp_has := PackedByteArray()
var _sp_ms := 0
var _sp_now := 0.0
var _sp_ax := 0.0
var _sp_az := 0.0


# Client: snapshot samples are drawn SNAP_DELAY-ish behind the newest, interpolated between
# the two around the playback clock; past the newest, extrapolated briefly (_extrap).
## THE FORMATIONS' PLACES (a player 2026-12-27, "BETA sync issue"; seen on a stream too): a guest had them twice a second and put
## them straight there, so a herd rolling at 15 m/s hopped 7.5 m each time. Now the host sends the ones on the move every
## PACK_EVERY s (blob_packets), all of them every PACK_FULL sends, and a guest plays them back between samples (_play_packs) on
## the same clock as the BETA that have broken off, so one leaving its mass doesn't jump. --pack-smooth=off (both machines): as before.
const PACK_EVERY := 0.1
const PACK_FULL := 5
const PACK_PER_PACKET := 100
const PACK_RING := 6  # samples kept per formation: [t, x, z] each
const PACK_AHEAD := 0.5  # s: at most this far on past the newest sample
const PACK_JUMP_V := 120.0  # m/s: faster than this between two samples it was put there (recycled, moved): no glide
static var pack_smooth := not "--pack-smooth=off" in OS.get_cmdline_user_args()
var _pk_n := 0  # host: sends so far
var _pk_x := PackedFloat32Array()  # host, by formation: where it was last sent, whether it was moving then, its state then
var _pk_z := PackedFloat32Array()
var _pk_mv := PackedByteArray()
var _pk_st := PackedByteArray()
var _snap_arr := -1.0  # guest: local time (s) the last BETA snapshot came in (none: the formations' packets keep the clock)
var _pk_tick := 0
## THE BROKEN-OFF BETA ON A GUEST (2026-12-27, a player's report: "BETA sync issue"). 4 samples were 150 ms of history at 20 Hz, and
## the playback runs up to 350 ms behind (snap_delay): on a jittery line it fell off the old end and held there. And the ones past
## SNAP_MID were sent only once they'd drifted by a tolerance (1.65 m at 500 m): gaps of 350-700 ms, and a step at each. They now
## have a deadline too (SNAP_DUE). --beta-smooth=off (both machines): as before.
static var beta_smooth := not "--beta-smooth=off" in OS.get_cmdline_user_args()
static var RING := 10 if beta_smooth else 4  # samples kept per creature: [t, x, z, yaw, lift] each
const SNAP_DUE := 0.099  # s: one past SNAP_MID that has moved SNAP_DUE_M since it was last sent goes again after this
const SNAP_DUE_M := 0.12
const SNAP_DUE_N := 40  # at most this many a snapshot (of SNAP_FAR_BUDGET)
var _sp_due := 0
var _hbase := -1  # host ms of the first snapshot: sample times are seconds since then
var _newest_ht := -1.0
var _last_arr := 0.0  # local time (s) the newest snapshot time arrived
var _jit := 0.0  # smoothed arrival jitter (s)
var _interval := 0.05  # smoothed snapshot interval (s)
var snap_delay := 0.1  # how far behind the newest snapshot we draw (s)
var _rclock := -1.0  # the playback clock, in host seconds since _hbase
## How far off it is, worked off a little every tick (2026-12-27): 6% of it at once at each packet was a lurch for a fast BETA,
## most of the jerk left on a guest. --clock-even=off (the guest): as before.
var _rclock_e := 0.0
const RCLOCK_EASE := 0.02  # of what's left, a tick
const RCLOCK_MAX := 0.03  # and never more than this share of the tick: BETA play at 97 to 103% speed at most
static var clock_even := not "--clock-even=off" in OS.get_cmdline_user_args()
var _stale_t := 0.0
var predicted := 0  # kills predicted here / confirmed by the host / taken back (stats)
var confirmed := 0
var revived := 0


## THE LASER-CLASS v2's MOTION (swarm.gdshader's Laser-class block, BetaMeshes.laser): written into its
## instance only when it changes (a handful of Laser-class: checked LASER_ANIM_EVERY s).
##   INSTANCE_CUSTOM.z  -(walking speed, m/s) riding a formation on the move; 0 standing (broken off
##                      from the mass, or its formation halted / engaged): the idle.
##   INSTANCE_CUSTOM.x  the irradiation: -(1 + beta_t at its start) firing (LaserNet: charging at
##                      someone, or a beam just gone: braced, eyes fixed up and flaring);
##                      -(2000 + beta_t when it let go) easing back (the shader, ~0.6 s); then 0.
const LASER_ANIM_EVERY := 0.1
const LASER_FIRE_HOLD := 0.4  # s a charge stays on without LaserNet refreshing it
var _laser_anim_t := 0.0
var _laser_vat := -1


## --netstats on a client: how smoothly the BETA near me move on screen. Per physics tick,
## |change in velocity| of each puppet within 150 m (on the host: of the real ones, for reference); "hitch" = a jump of over 8 m/s in one tick
## (a snap or a stall). Printed every 2 s as "SMOOTH ...".
var _sm_on := OS.get_cmdline_user_args().has("--netstats")
var _sm_t := 0.0
var _sm_n := 0
var _sm_acc := 0.0
var _sm_hitch := 0
var _sm_ext := 0  # puppet-ticks past the newest sample (extrapolated) / all puppet-ticks
var _sm_ext_n := 0
var _sm_short := 0  # puppet-ticks older than all it has with its history full
var _sm_fn := 0  # the ones SNAP_MID to SNAP_RADIUS off: samples, hitches
var _sm_fh := 0


var _blasting := 0.0  # while the bombs fall, deaths skip the gore bursts
var mute_kills := false  # a self-destruct: dozens die at once, the blast is the sound


## =============================================================================================
## THE BROAD FRONT'S DORMANT SECTIONS (LASERJAGD; SortieGen._wave_line). The flanks either side of
## the crossing waves are thousands of BETA standing kilometres along the line: drawn (their
## formation's mass, the shader's idle animation) but asleep: never simulated, stepped, indexed,
## shot at by the guns, or sent over the network (the Developer, 2026-10-11: performance first, "a
## large front, much of it can be background fakery"). A section is promoted (woken: the same
## creatures at the same places, so nothing changes on screen) when any pilot (the player, a remote
## human, an AI wingman; not the allied vehicles) comes within LINE_WAKE_R of its footprint, one
## section per check (time-sliced; waking is a flag, the break-off then goes as ever, ACTIVE_R and
## MAX_ACTIVE): a pilot who strays over the front gets the fight, no free shortcut. Once no pilot has
## been within LINE_SLEEP_R for LINE_SLEEP_T and none of its creatures is hunting (broken off), it
## goes dormant again (sleep_blob; still drawn). Host-authoritative: line_section -> StorySortie ->
## the clients (set_line_awake). The carpet takes a dormant section in bulk (vaporise_groups).
## Log (--prof / --frontlog / --linelog): LINE lines (each promotion and demotion, the pilot's distance).
## =============================================================================================
const LINE_WAKE_R := 1200.0  # m from a pilot to a section's footprint: promoted (ACTIVE_R is 340)
const LINE_SLEEP_R := 2200.0  # every pilot further than this...
const LINE_SLEEP_T := 20.0  # ...for this long (s), and nothing of it hunting: dormant again
const LINE_EVERY := 0.25  # s between checks (at most one promotion per check)
var _line_t := 0.0
var _line_bis := PackedInt32Array()  # the sections' formation indices (found at the first check)
var _line_init := false
var _line_far := {}  # bi -> s every pilot has been past LINE_SLEEP_R (awake sections)
var line_wakes := 0  # (diagnostic) promotions so far
var line_sleeps := 0
var _line_old := OS.get_cmdline_user_args().has("--line-awake")  # (A/B: the flanks awake and simulated throughout, as before; SortieGen._wave_line)
var _line_log := _prof_on or OS.get_cmdline_user_args().has("--frontlog") or OS.get_cmdline_user_args().has("--linelog")


var _tr_best: Dictionary = {}
## (_trace_cell's flat pre-test) the furthest any hit volume reaches from a creature's spot, flat: a Grappler-
## class's abdomen (G_ABD_C + G_ABD_R, ~14 m), the rest less; a Destroyer's boxes (D_BOXES' far corners, ~24 m).
const TRACE_REACH := 16.0
const TRACE_REACH_D := 26.0
var _tr_s0 := -2
var _tr_s1 := -2
var _tr_t := INF
var _tr_a := Vector3.ZERO
var _tr_dir := Vector3.ZERO
## =============================================================================================
## THE SHIELDS (the Developer 2026-10-26: "some BETA act as SHIELDS for their Laser-class packmates"; docs/laserjagd_v2.md
## "THE SCREEN AND THE SHIELDS"). Host only. A small, set number per Laser-class group (shield_spec, the mission's
## data: {"g": Grappler-class bodyguards, "d": Destroyer-class in the wall}; LASERJAGD (NEW): the grade's director
## "shields"), taken from the group's own formation; every other BETA as ever.
##   - The bodyguards stand on an arc round the group's Laser-class on the side of the nearest pilot, each on its own
##     post (SHIELD_GAP m clear of its neighbours and of the Laser-class, by the real bodies: _RADIUS, G_SEP), claws up
##     in the guard all the time on station ("gg" kept up, planted: _claw_zone; "gst": standing on guard): the rounds at
##     the Laser-class meet them (LaserNet.screened's masks, their claws' guard). A pilot inside SHIELD_BREAK m: they
##     break off and attack (gaps open: a reason for the strike to dive in, and for the grind to thin the screen first).
##   - The wall: SHIELD_D_MAX Destroyer-class at most, a ring further out, their crests turned to the nearest pilot (a
##     rifle round off the front glances, the 120 mm goes through by design); inside SHIELD_D_BREAK m, the charge.
##   - The posts follow the threat smoothly (its bearing turns at most SHIELD_TURN rad/s); the shields walk to them at
##     their own pace (_nx_shield: no slide, no jump). The group's Laser-class all dead: the shields go back to the herd.
## _shield_pass (4 a second, with _attend) gives the posts ("sp"); _behave hands a shield on post to _nx_shield (the
## GDScript step and the C++ one alike: a callback, docs/native_swarm.md).
## THE SHIELD AUDIT (every run with shields): two shields, or a shield and a Laser-class, overlapping (closer than their
## bodies) for over SHIELD_OVER_T s, or a shield that can't reach its post (over 12 m off and not 2 m nearer in
## SHIELD_STUCK_T s): FAIL.
## =============================================================================================
const SHIELD_GAP := 8.0
const SHIELD_G_OUT := 40.0  # m: the Grappler-class posts stand this much further off the group than touching it
const SHIELD_BREAK := 150.0
const SHIELD_D_BREAK := 90.0
const SHIELD_D_MAX := 2
const SHIELD_WAKE := 1600.0  # m: a pilot this close to the group and its shields take their posts
const SHIELD_TURN := 0.2
const SHIELD_G_WALK := 0.7  # x its speed: walking to its post
const SHIELD_D_WALK := 0.4
const SHIELD_SETTLE := 3.0
const SHIELD_RESTART := 7.0  # m: a shield stood on post walks again once its post is this far off
const SHIELD_OVER_T := 2.0
const SHIELD_OVER_K := 0.8  # (of the two radii, which take in the splayed legs: closer, the bodies are in each other)
const SHIELD_STUCK_T := 10.0
const SHIELD_STUCK_M := 8.0
const SHIELD_SWAP_MAX := 6
var shield_swaps := 0  # m it may move in SHIELD_STUCK_T and still be stuck
const SHIELD_REJOIN_R := 1500.0  # m from every human: a released shield goes back into its mass
var shield_spec := {}  # {"g": n, "d": n} (a mission's: WaveDirector.setup)
var _shields := {}  # laser blob index -> {"g": [creatures], "d": [creatures], "dir": Vector3, "c": Vector3}
var shield_n := 0  # (logs) shields on post now
var shield_taken := 0  # (logs) creatures given a post so far
var shield_over := {}  # "a:b" -> s overlapping now
var shield_fail: Array = []
var shield_over_worst := 0.0
var _sh_stuck := {}  # id -> [distance to the post, mission time of the last 2 m gain]
var _sh_t := 0.0
static var _sh_log := "--shieldlog" in OS.get_cmdline_user_args()



## THE SCREEN (LaserNet.screened): the body of Laser-class c's screen that takes a round coming from `from`: the living
## broken-off BETA (not on a hull; another Laser-class too, if in front of c: NDIV-2T) nearest the line from c toward `from` within SCREEN_BODY_R of c;
## hit_point set on it. {}: none broken off (the screen's mass takes it).
const SCREEN_BODY_R := 60.0


## Where the last trace() struck what it returned (Vector3.INF if nothing).
var hit_point: Vector3:
	get:
		return _tr_a + _tr_dir * _tr_t if _tr_t < INF else Vector3.INF


## The tall kinds (Grappler-class, Destroyer-class) still in a formation's mass, as trace() sees
## the ones that broke off: a round through one where it's drawn hits it (front / rear, claws,
## crest by its yaw: the mass faces the way it travels, _face_travel). The small kinds stand
## under MASS_H: mass_strike has them where rounds come down. Only formations with tall kinds,
## only the mass index's cells along the segment (MASS_CELL), and the ground height only for
## a body the segment passes near. Sets hit_point as trace() does. skip0 / skip1 as trace's.
const TALL_H := 19.0  # a round higher than this over the ground clears every body in a mass
var _tmpf := [0, 0, 0, 0]  # --prof: us, calls, hits, worst call us (printed with MASS fire)


## The big BETA are solid: the Grappler-class (its profile by height: g_solid_r) and the Destroyer (its
## D_BOXES). A mech of radius r with its feet at p (its body up to p.y + top) that overlaps one is
## pushed out the shortest way: body_push() says whether it hit anything, push_out is the flat push
## and push_c the creature (the deepest, if several). Only the grid cells around p are looked at
## (host: the active individuals; client: the puppets). Over the top of one, it's clear.
var push_out := Vector3.ZERO
var push_c: Dictionary = {}


## THE GRAPPLER-CLASS'S SOLID PROFILE (the Developer 2026-10-25: fast TSFs were stopped dead clipping a Grappler's
## head). Measured off the v2 mesh's rest pose (x SIZE_K): its legs, clubs and body out to KINDS r up to G_BODY_Y; its
## shoulders and the arms held up taper to G_NECK_R by G_NECK_Y; above that only the crown (the head and the stalk,
## G_CROWN_R, G_CROWN_Z behind its middle) to G_CROWN_Y. The abdomen hangs low (G_ABD_*: up to G_BODY_Y only). The
## scythe tips held up over its shoulders are no wall. ry: the mech's feet over the Grappler's (its body only rises
## from there, so the widest part of the Grappler it can meet is at ry); 0: clear of it at that height.
static var G_BODY_Y := 9.0 * float(SIZE_K["grappler"])
static var G_NECK_Y := 11.5 * float(SIZE_K["grappler"])
static var G_NECK_R := 6.0 * float(SIZE_K["grappler"])
static var G_CROWN_R := 3.6 * float(SIZE_K["grappler"])
static var G_CROWN_Z := 2.8 * float(SIZE_K["grappler"])
static var G_CROWN_Y := 15.8 * float(SIZE_K["grappler"])
## Tests (--gcontact=old): the old contact for an A/B (a KINDS r cylinder its full height; main.gd: no deflection;
## Wingman: no lift over them). GTEST must fail with it.
static var G_OLD := OS.get_cmdline_user_args().has("--gcontact=old")
static var G_TOP := float(_HALF_H["grappler"]) * 2.0 - 0.3 if G_OLD else G_CROWN_Y


## NO POP-IN (the Developer 2026-10-25, LASERJAGD coast B: "destroyers appeared out of nowhere here"): a sleeping
## formation is never drawn, and the story's "advance" with a "from" puts it that far out from its target in one
## step: the hold waves 1,100-1,300 m out from the line. A flight that had gone 650 m out from its post to meet the
## last wave (the intercept) had it put down ~450 m off, its Destroyer-class front 190 m off, there in a blink.
## Host: where to put formation b (about to be drawn, or moved by the story) so it comes into sight from afar:
## `at`, or pushed on along `away` (STEP m at a time, at most POP_STEPS) until its near edge is POP_CLEAR m from
## every human pilot. A client: `at` (the host's snapshots place it).
const POP_CLEAR := 1200.0
const POP_STEP := 150.0
const POP_STEPS := 16
var pop_moved := 0  # (tests / logs: formations put further out than asked)
var pop_close := 0  # (tests: formations that came into sight with a human inside POP_CLEAR x POP_FAIL_K of their edge)
const POP_FAIL_K := 0.75
static var _dgoal_check := "--dgoal-check" in OS.get_cmdline_user_args()
static var _dgoal_old := "--dgoal-old" in OS.get_cmdline_user_args()  # (the A/B: the old nearest-pilot goal)
static var _pop_off := "--pop-clear=off" in OS.get_cmdline_user_args()  # (the A/B: no clear_spot)
const DG_PILOT_MAX := 0.35  # (--dgoal-check: at most this share of the Destroyer-class near a human after one)
var _dg_n := PackedInt32Array([0, 0])  # vanguard goals given: the objective, a pilot
var _dg_s := PackedInt32Array([0, 0])  # --dgoal-check samples: Destroyer-class broken off within D_VANGUARD_R of a human, those after a human
var _dg_t := 0.0


## The mass faces the way its formation travels. Its heading is read off the ground it has
## covered (every FACE_STEP m: a roll on the flight bends as they move); a turn of FACE_TURN or
## more turns everyone still in it (each keeps its own small turn off it, c["yj"]). A jump (put
## out to roll in from afar, a tide recycled) isn't travel. Rare, and only what's in the mass:
## a few hundred instance writes, no per-tick cost. Host and clients alike (from the formation's
## position: a client's moves come in its snapshots).
const FACE_STEP := 15.0
const FACE_JUMP := 250.0
const FACE_TURN := 0.14  # rad (8 deg)


## The 32 m grid of individuals is rebuilt every tick, but its cell arrays are kept and
## emptied (no allocation per tick); now and then the whole map is dropped so it can't grow.
var _grid_used: Array = []


var _ggen := 0


## A Tank-class killed in the air (_die, host and clients alike): instead of dropping to the
## ground at once, its body (the live mesh in the swarm shader's cling mode, limp: dark, legs
## curling in, the jaw slack) carries on along its arc, tumbling end over end and falling hard,
## then hits the ground in a puff of dust and is laid down there as an ordinary corpse (its
## corpse variant, the fall into it). At most TUMBLE_MAX at once (a pooled MeshInstance3D each;
## past that it drops where it died, as before). Nothing on the wire: every machine tumbles its
## own from the leap it was drawing (the host's lv, a client's alv off the snapshots).
const TUMBLE_MAX := 10
const TUMBLE_MIN_LIFT := 1.0  # m: lower than this it just drops
const TUMBLE_G := 45.0  # m/s2 (the leap's arc, unpowered and limp)
const TUMBLE_DRAG := 0.55  # its flat speed kept per second (a dead weight, not a spring)
var _tumbles: Array = []  # [c, MeshInstance3D, centre (world), vel, spin axis, spin rad/s, angle, age, yaw, token (c.tb)]
var _tb_n := 0
var _tumble_pool: Array = []
var _tumble_mat: ShaderMaterial
var _tumble_mesh: Mesh


# --- Chunks: a formation's creatures of one kind are drawn in CHUNK x CHUNK cells (formation
# space), each one MultiMesh with tight bounds drawn by two nodes (the near and the low node: see
# _new_chunk), so frustum culling works per cell rather than per formation, and each creature
# gets the level of detail of its own distance (the shader's per-creature band). An
# individual that wanders out of its cell (by CHUNK_SLACK) moves to the cell it's in: its slot
# in the old one is filled by that chunk's last instance (c["ch"], c["mm"], c["idx"]
# are kept up to date). The walk-cycle phase rides in INSTANCE_CUSTOM.w (c["ph"]), not the
# instance index, so moving slots doesn't change it.
const CHUNK := 700.0
const CHUNK_SLACK := 40.0
const CHUNK_PAD := 30.0  # the bounds' allowance for the creatures' size
const KIND_I := {"tank": 0, "warrior": 1, "grappler": 2, "destroyer": 3, "laser": 4}
var _near_mesh := {}
var _far_mesh := {}
var _mats := {}


var stale_slots := 0  # (diagnostic: migrations that found a creature's slot index out of date)


## BETA level of detail by distance (Game.QUALITY beta_near / beta_mid, main.gd). Per creature,
## by its own distance across the ground (swarm.gdshader lod_band): the far stand-in (the crude
## boxes) past `mid_r`, cross-faded over _lod_fade(mid_r) so it never pops. Per chunk (its centre,
## _chunk_lod): the near node (the full mesh, its LODs as the renderer picks them) nearer than
## `near_r`, then the low node (the lowest LOD and the boxes, per creature), then the box node once
## the whole cell is past the fade; whole formations turn to one box MultiMesh past mid_r + their
## reach. With --lod=off there is no mid LOD: full meshes out to mid_r.
const MID_LOD_SHARE := {"tank": 0.3, "warrior": 0.35, "grappler": 0.45, "destroyer": 0.4, "laser": 0.45}  # of the near mesh's triangles
var _lod_near := 1000.0  # (the graphics page's beta_near x the crowd factor: CROWD LOD below)
var _lod_mid := NEAR_RANGE
## The furthest a creature drawn in a chunk is from the chunk's centre across the ground (half the
## diagonal of its rect, CHUNK + its slack, and a little for one about to migrate).
const CHUNK_RH := (CHUNK + 2.0 * CHUNK_SLACK) * 0.7071 + 10.0
## --lod-fade=off: the far stand-in switches per creature without the cross-fade (A/B).
var _lod_fade_on := not "--lod-fade=off" in OS.get_cmdline_user_args()


## CROWD LOD (the Developer, 2026-10-13: the more BETA about, the closer they drop to their lower
## detail; with only a few, they keep it further out). Twice a second: n = the live BETA in the
## chunks within the boxes' furthest reach (beta_mid x CROWD_K.y) of the camera, all round (not only on screen: turning
## the head doesn't change it); the target factor sqrt(CROWD_REF / n) clamped to CROWD_K, held unless
## it moves by more than CROWD_HYST (hysteresis: a fight's ebb and flow doesn't flicker it). The
## factor then eases toward it at CROWD_RATE (log, per second) and is applied in CROWD_STEP steps
## to the renderer's own LODs (the near nodes' lod_bias: full -> mid -> lowest at k x the distance)
## and, when over 1 (a few BETA), to the far stand-ins' edge too (beta_near / beta_mid x k, through
## their own per-creature fade, lod_band: it moves without a pop). Under 1 the edge stays: measured
## (lod_herd_hover, --mstyle-bench crowd_*), bringing the boxes in saves nothing (past ~700 m every
## creature is on its lowest LOD already, about as cheap as a box); the cost in a crowd is the
## creatures near enough for their full and mid meshes. --crowd-lod=off: fixed ranges (A/B);
## --crowd-lod=<k>: a fixed factor (tests); --crowdlog prints each change.
const CROWD_REF := 300.0
const CROWD_K := Vector2(0.6, 1.4)
const CROWD_HYST := 0.12
const CROWD_RATE := 0.25
const CROWD_STEP := 0.02
var _lod_near_base := 1000.0
var _lod_mid_base := NEAR_RANGE
var _crowd_k := 1.0  # applied
var _crowd_ease := 1.0  # easing toward _crowd_target
var _crowd_target := 1.0
var _crowd_t := 0.0
var _crowd_snap := false
var crowd_n := 0  # (diagnostic: the count behind the target)
var _crowd_mode := ""  # "" auto, "off", or a fixed factor
var _crowd_log := "--crowdlog" in OS.get_cmdline_user_args()


## The optical zoom (ZoomView, Z) looks a long way off at x5-x20: what's in its cone is drawn,
## and thinks, as if it were that much nearer (its LOD ranges scaled by the magnification: the
## walking meshes instead of the still boxes; individuals stepped every tick, not every third or
## sixth). Only the formations in the cone, only while the inset is up, re-checked 4x a second;
## everything goes back the moment it closes. mag <= 1: off.
var zoom_mag := 1.0
var zoom_detail := 8000.0  # how far (m) the zoom's magnified LOD may reach (Game.gfx("swarm"), main.gd)
var _zoom_at := Vector3.ZERO  # the zoom camera (world)
var _zoom_fwd := Vector3.FORWARD
var _zoom_cos := 1.0  # cos of the cone's half-angle (the inset's diagonal, with a margin)
var _zoom_t := 0.0
var _zoomed := {}  # blob index -> the LOD scale applied to it
var _zoom_log := "--zoomlog" in OS.get_cmdline_user_args()


## --- The zoom's own individuals (the Developer 2026-10-20, THE CAPTAIN'S WING report #11: "beta herd movement
## being simulated even as I'm zoomed in on them": at x5-x20 a formation a kilometre off was its mass, every
## creature fixed at its place, gliding along as one). Host: while the inset's up, up to ZOOM_PROMOTE_MAX of the
## awake formations' creatures in its cone (within ZOOM_PROMOTE_R, the nearest its middle first) break off as
## individuals (c["zp"]): each keeps with its herd on its own legs (_herd_move: its own steering, spacing, turns
## and stops), stepped every tick while magnified. Kept while they're in the cone (the straggler rule spares
## them); out of it, or the inset closed, they go back to the usual rules and into their mass. Bounded: the
## cap (half online: their snapshots), MAX_ACTIVE's headroom, a look at no more than ZOOM_LOOK of each formation.
const ZOOM_PROMOTE_MAX := 48
const ZOOM_PROMOTE_R := 3000.0
const ZOOM_LOOK := 96
var _zprom: Array = []
var zoom_promoted := 0  # (tests: promoted so far)


# --- Long-range fire into the formation's mass ---
# Rounds fly ~2.4 km, but trace() only sees the individuals that broke off near a pilot. A
# damaging round that comes down low (MASS_H) or lands inside an awake formation's footprint
# strikes the mass there instead: the nearest creature within MASS_R (+ half its body) for a
# 36 mm round, everything within the burst for a shell (the falloff of Allies._mass_hit).
# The formation's offsets never change (a recycled creature comes back to its own), so each
# formation keeps a coarse cell index of them, built the first time a round comes near it.
const MASS_CELL := 16.0
const MASS_R := 3.5  # m from a 36 mm round's impact to a creature's body
const MASS_H := 4.0  # a round this low over the ground is in among the small kinds
## Not within this of the local pilot (squared): there the mass has broken off (ACTIVE_R) and
## trace() has them. Keeps close fighting (rounds landing all around) from looking at all.
const MASS_NEAR2 := 260.0 * 260.0
const MASS_GORE_PER_S := 6.0  # full death bursts a second from fire into the mass (the rest die quietly)
var mass_kills := 0  # (diagnostic: creatures of the mass killed by direct fire, this machine's say)
var _mass_gore := 0.0
var _mass_gore_t := 0
var _mpf := [0, 0, 0, 0, 0]  # --prof: us, calls, struck, window start us, worst call us
var _mtest := 0  # --prof: formations past the padded box, creatures looked at
var mass_struck := 0  # (mass_strike's calls that struck something: --tracer-parity's side effect; a miss changes nothing but _mtest)
var _mscan := 0
var _mbuilt := ""


const MASS_GRID := 512.0
var _mgrid := {}  # Vector2i(MASS_GRID cell) -> indices of the awake formations whose footprint reaches it
var _mrect := PackedFloat32Array()  # per formation: its footprint's x0, x1, z0, z1 (world, padded)
var _mgrid_f := -100


## A TSF's foot come down at `at` (absolute, on the ground: Stomp): those of `kinds` it lands on are
## crushed flat (_crush: the kill to its pilot, the splat and crunch). A walking step: Soldier-class only
## (a Tank-class, 2.8 m in the reference, stands too tall to be stepped on); a landing from a jump: Tank
## and Soldier-class, over reach (m round the ankle). Any machine for its own player (hit() goes to the
## host from a client). Returns how many.
const STOMP_R := 1.3  # m: a walking foot's reach round the ankle (a TSF's foot is ~4 m long)
const STOMP_LAND_R := 2.6  # a landing's: the whole foot slamming down, the weight behind it


# --- Clingers moving round the machine (the Developer 2026-10-15) ---

## Each clinger chews the part it landed on. A machine down (the cockpit crew: LastResort), one that's
## chewed CHEW_STAY s (each its own, between those) leaves its part for a free chest slot (LastResort.TANK_SLOTS
## on the torso) before it's finished; and any whose part is destroyed moves on: to a free chest slot if
## the machine's down, else to another part still there with room (CLING_CAP). Host, once a second per
## machine (main.gd's bite tick). parts: the machine's parts ({}: not known, only the chest moves).
## Returns whether any moved (latched_changed is sent then).
const CHEW_STAY := Vector2(6.0, 12.0)
var _move_log := OS.get_cmdline_user_args().has("--breachlog")
