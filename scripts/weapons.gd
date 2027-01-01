class_name Weapons
extends Node3D
## The pilot's guns: two hand-held arm weapons and two shoulder pintle guns; T swaps which pair
## the mouse buttons fire. Ammunition is finite and the loadout decides the role. Rounds are
## traced against the BETA near the player; heavy shells burst. Wingmen fire through here too.

signal fired(caliber: float)  # 1 = rifle, 2+ = cannon
## The round `fired` is about: its slot ("arms" / "pintles") and gun (0 left, 1 right), set just before
## it's emitted (the pylon Type-87s fire 36 mm too: the arms mustn't kick for them).
var last_slot := ""
var last_gun := -1
signal ammo_low

const LOADOUTS := {
	"STRIKER": {
		"about": "Two 36 mm rifles, two heavy 120 mm pintle autocannons firing armour-piercing slugs that punch through BETA: line them up. Few shells.",
		"arms": [
			{"name": "AR 36mm", "rate": 18.0, "ammo": 4000, "cal": 1.0, "dmg": 1.5, "spread": 0.004, "sound": "rifle"},
			{"name": "AR 36mm", "rate": 18.0, "ammo": 4000, "cal": 1.0, "dmg": 1.5, "spread": 0.004, "sound": "rifle"},
		],
		"pintles": [
			{"name": "AC 120mm", "rate": 2.4, "ammo": 80, "cal": 2.4, "dmg": 20.0, "pen": 1.0, "spread": 0.002, "sound": "ap_cannon"},  # (dmg: AP_DMG)
			{"name": "AC 120mm", "rate": 2.4, "ammo": 80, "cal": 2.4, "dmg": 20.0, "pen": 1.0, "spread": 0.002, "sound": "ap_cannon"},
		],
	},
	"VANGUARD": {
		"about": "Front line generalist: assault rifle and sword, medium pintles.",
		"arms": [
			{"name": "AR 36mm", "rate": 18.0, "ammo": 4000, "cal": 1.0, "dmg": 1.0, "spread": 0.005, "sound": "rifle"},
			{"name": "SWORD", "melee": true},
		],
		"pintles": [
			{"name": "PINTLE 20mm", "rate": 11.0, "ammo": 900, "cal": 0.8, "dmg": 0.6, "spread": 0.008, "sound": "rifle"},
			{"name": "PINTLE 20mm", "rate": 11.0, "ammo": 900, "cal": 0.8, "dmg": 0.6, "spread": 0.008, "sound": "rifle"},
		],
	},
	"GUNNER": {
		"about": "Ranged devastation: two MGs, heavy pintle autoguns. Eats ammo; no melee.",
		"arms": [
			{"name": "MG 36mm", "rate": 26.0, "ammo": 4000, "cal": 1.0, "dmg": 1.0, "spread": 0.01, "sound": "rifle"},
			{"name": "MG 36mm", "rate": 26.0, "ammo": 4000, "cal": 1.0, "dmg": 1.0, "spread": 0.01, "sound": "rifle"},
		],
		"pintles": [
			{"name": "AUTOGUN 57mm", "rate": 5.0, "ammo": 240, "cal": 1.8, "dmg": 4.0, "splash": 5.0, "spread": 0.004, "sound": "cannon"},
			{"name": "AUTOGUN 57mm", "rate": 5.0, "ammo": 240, "cal": 1.8, "dmg": 4.0, "splash": 5.0, "spread": 0.004, "sound": "cannon"},
		],
	},
}

## Box magazines for the 36 mm hand guns (by gun name): one loaded in the gun, the spares on the HIPS (HIP_MAGS a hip),
## not on the gun. A gun not listed here (the pintle cannons) feeds from its own internal store and never reloads.
## THE 1000-ROUND TRIAL (the Developer 2026-11-11: "upping the t87 machine gun to 1000 rounds per magazine, 2 magazines
## carried per hip stowage ... 2 guns in hand is 3k shots per hand, 6k total, if you have just one gun in hand for
## whatever reason, its 1k in the gun, 4k in mags so 5k total").
## 2,000 A MAGAZINE, ONE A HIP (for 0.7.6, 2026-12-15, a player's lore note): two guns 2000 + 1 spare each (8,000 in all), one
## gun, or the long gun in both hands, 2000 + both hips' 2 (6,000). A hand gun's "ammo" (its full load) is set here, not in
## LOADOUTS: MAG x (1 + HIP_MAGS) with both hands on guns, MAG x (1 + 2 x HIP_MAGS) with one (_pool_hip_mags: a sword,
## the shield, the long gun in both hands, a gun let go for the pod carry or lost with its arm; the gone gun's
## loaded magazine goes with it, its hip's spares pass to the gun still in hand).
const MAG_ROUNDS := {"AR 36mm": 2000, "MG 36mm": 2000}
const HIP_MAGS := 1  # spare magazines on each hip (two hips)
## G: the hand guns' other barrel (the Developer 2026-10-15). A rifle type with a "muzzle2" in its
## WeaponMeshes.POINTS (the Type-87: a short 120 mm over the 36 mm) carries ALT_120 as a second profile;
## G swaps every arm gun to it and back (alt_mode). One six-round magazine on top of the gun and no spares
## ("single", the Developer 2026-10-15): R can't reload it, only a resupply refills it (refill_alt).
## THE ELEPHANT GUN (the Developer 2026-10-25: "an ultra heavy slug (non explosive) that just kills the fuck out
## of anything you shoot ... even kill destroyers front on (your ammo is so limited it should be balanced)"): an
## APFSDS dart ("slug"), no burst, no blast, no explosion sound. Every BETA it reaches with energy left dies
## (SLUG_DMG); since 2026-10-27 (the Developer, as the lore has it: "120mm should bounce off the destroyer front head
## shell") NOT through a Destroyer-class's crest: it stops there, harmless (its legs, flank, belly and back still die to
## it). It carries on through the
## small ones in a line (SLUG_COST: five Soldier-class, four Tank-class, two Grapplers) and fully through one
## Destroyer-class; the Fort-class loses a knee or takes a heavy wound (SLUG_FORT_DMG), never one shot. (Was HE
## 2026-10-16..25: a 12 m burst whose explosion, heard at the speed of sound, landed out of step with the hit.)
## The balance is the ammunition: six a gun a sortie, a slow breech (0.8 a second), resupply the only refill.
## 0.7.6 (the Developer 2026-12-15): still the dart, but where it strikes it bursts, seen, heard on that step, and a VERY small blast
## (SlugFx, scripts/slug_fx.gd: BLAST_R, BLAST_DMG; docs/gun_feel.md).
const ALT_120 := {"name": "AC 120mm APFSDS", "rate": 0.8, "ammo": 6, "cal": 2.4, "dmg": 60.0, "pen": 1.0, "slug": true, "spread": 0.0015, "sound": "ap_cannon", "mag": 6, "single": true}
const ALT_KEYS := ["name", "rate", "ammo", "cal", "dmg", "pen", "slug", "spread", "sound", "mag", "left", "spare", "splash", "reload", "single", "gs", "calibre"]
## The slug's rules (the tracer's "slug": ALT_120's, the AI wing's too; another machine's copy is harmless).
const SLUG_DMG := 5000.0  # into any BETA it reaches with energy left: dead whatever its zone, but a Destroyer-class's crest stops it (2026-10-27)
## (SLUG_COST, AP_COST: data/beta_kinds.json's, each kind's armour.slug_cost / armour.ap_cost: BetaKinds, read once as this loads)
static var SLUG_COST: Dictionary = BetaKinds.table("armour.slug_cost", {"warrior": 0.2, "tank": 0.25, "laser": 0.25, "grappler": 0.5, "destroyer": 0.8}, BetaKinds.THRU)  # energy spent going through
const SLUG_MASS_COST := 0.25  # one of a formation's mass (kind unknown there)
const SLUG_FORT_DMG := 300.0  # a Fort-class: a knee shot off (KNEE_HP 120), its hide 150 standing (BODY_HP 1500)
const SLUG_WOOD_COST := 0.3  # through a plywood target (the prologue's range)
## Per slug fired (tests: the SLUG RANGE's check; --aplog): sid -> [[kind, killed, went through, Destroyer zone], ...].
var slug_hits := {}
var slug_rec := false  # (on: slug_hits filled; the SLUG RANGE's check turns it on)
var alt_mode := false
var pintle_alts := [false, false]  # (each pylon gun's own barrel: alt_mode's; under PINTLE AUTO the 36 mm, but for the classes TsfOs is told to use the 120 on: _sync_pintle_barrel)
## THE 120s TAKING TURNS (the Developer 2026-11-21: "with pintles out, your LMB alternates between hand gun and pintle guns 120mm
## but for faster firing, so you dont spend 2 shots in one click which is a waste"): in 120 mode with the pintles out, the 120s on
## one trigger fire ONE round a pull, in turn (hand gun, pylon, hand gun ...); held, the next goes once the gap is up, the gap the
## breech's 1 / rate shared out over the loaded guns (two: 0.625 s, each gun still every 1.25 s). Off: every 120 on the trigger fires.
const ALT_TAKE_TURNS := true
var _alt_gap := PackedFloat32Array([0.0, 0.0])  # s per trigger side till its next 120 may go
var _alt_turn := PackedInt32Array([0, 0])  # per trigger side: the rotation's place
## The most a held burst of 36 mm shakes the cockpit (Cockpit.trauma; it drains 1.5 a second).
const FIRE_SHAKE := 0.4
const FIRE_JOLT := 0.045  # each 36 mm round tops the shake up by at most this (x cal^2)
## The view's kick per round (Cockpit.recoil: the sensor rides back and up and settles; the aim stays where it
## was, so this is feel, not a penalty): [pitch rad, back m] by gun: the hand 36 mm, the pylon 87-P, the
## 57 mm, the 120 mm (a shove).
const VIEW_KICK := {"hand36": Vector2(0.012, 0.08), "mg36": Vector2(0.012, 0.08), "pylon36": Vector2(0.01, 0.07), "ac57": Vector2(0.035, 0.18), "c120": Vector2(0.15, 0.95)}  # (the 120 mm slug: twice the old shove, the elephant gun)
const RELOAD_TIME := 2.8  # seconds: arm down to the hip rack, swap, back up, cock
## The F-4's gun arms (MechV3.jian: the hand Type 87 on each, the Developer 2026-11-11: "a pintle reload lets have it pull and
## retract the gun back into its holster position for a moment (the reload time), before deploying again automatically when
## done"): their rounds in magazines of PYLON_MAG; one runs dry and both arms stow the guns, the magazine changes there, and they
## come back out by themselves. PYLON_RELOAD_TIME counts from the moment it ran dry: out of the fight that long.
const PYLON_MAG := 2000
const PYLON_SPARES := 1  # ("the same again" as the hand guns', 2026-11-11: 2000 loaded + 1 spare, 4000 a gun; 1000 + 2 till 2026-12-16, the Developer: "the pylon guns didnt get upped to 2000 rounds like the hand ones")
const PYLON_RELOAD_TIME := RELOAD_TIME + 2.0 * 0.72  # (the reload, plus the stow and the deploy: MechModel.PINTLE_TRAVEL)
## Reload sound cues: [fraction of RELOAD_TIME it starts at, sound, dB] (see MechModel.reload_weight).
const RELOAD_OWN_DB := -3.0  # (a mod's own reload sound, Equipment "sounds")
const RELOAD_CUES := [[0.18, "mag_release", -4.0], [0.40, "mag_seat", -3.0], [0.72, "rifle_cock", -4.0]]

## --- The 120 mm APFSDS slug ("pen" guns: the pintle cannons, the wing's too) ---
## No burst: a dense penetrator dart that goes through what it hits and on along its line,
## hitting whatever stands behind, until its energy (1.0 at the muzzle) is spent. Each BETA
## it passes through costs it AP_COST of that energy, and each hit does AP_DMG times the
## energy it still had going in (times AP_BIG into the big ones: it dumps everything inside).
## Clean through Soldier- and Tank-class (a column of four or five); through one Grappler with
## not much left; a Destroyer stops it: off the crest from ahead (Swarm.frontal), or buried in
## it from the side or behind (its soft back and legs: the extra damage Swarm.hit gives).
const AP_DMG := 20.0
static var AP_COST: Dictionary = BetaKinds.table("armour.ap_cost", {"warrior": 0.2, "tank": 0.3, "laser": 0.35, "grappler": 0.6, "destroyer": 9.0}, BetaKinds.THRU)
const AP_MASS_COST := 0.34  # one of the formation's mass (Swarm.mass_strike: kind unknown here)
const AP_MIN := 0.12  # spent: it stops in what it last went into
const AP_BIG := 1.25
const AP_R := 1.2  # the slug's trace radius (as the old shell's)
## On the wire (Net.send_shot's splash byte, 255): a slug, not a burst. Remote copies fly the
## same line and use up the same energy, harmlessly (each machine's own rounds settle hits).
const AP_NET := 63.75
const AP_PASS_R := 40.0  # another machine's slug passing this close to the pilot: its crack
const BULLET_SPEED := 1100.0
const RIFLE_DB := 4.0  # other machines' 36 mm at the muzzle (GunAudio: the pilot's own takes, distance-processed; falloff 160 m)
const CANNON_DB := 9.0  # other machines' 120 mm (falloff 200 m)
const COSMETIC_TRACE_R := 1000.0  # remote rounds further off than this don't look for BETA

## Tracer streaks (shaders/tracer.gdshader): each is the round's motion as the camera sees it
## over a short exposure (the views all ride the player, so: velocity minus the player's), so it
## reads as motion and lies along the path on screen; it grows out of the muzzle (never longer
## than the round's age), fades in over its first moments and out at the end of its life.
const EXPOSURE := 0.028  # s: a 36 mm streak ~30 m at 1100 m/s
const SHELL_EXPOSURE := 0.009  # s: a 120 mm shell is a short, fat, glowing slug
const SLUG_EXPOSURE := 0.016  # s: the 120 mm slug's bright streak, ~18 m (_place_streak)
const SPARK_EXPOSURE := 0.03
const FADE_IN := 0.06  # s: dim at the muzzle, full brightness after this
const FADE_OUT := 0.3  # s: dims away over the end of its life
## Glow colours (alpha: the white-hot core's width, a fraction of the glow): own rounds amber,
## AI wingmates' orange-red, other players' rose-red; cannon shells hot yellow-white; sparks.
const TINT_OWN := Color(1.0, 0.6, 0.16, 0.46)
const TINT_WING := Color(1.0, 0.36, 0.1, 0.42)
const TINT_REMOTE := Color(1.0, 0.26, 0.3, 0.36)
const TINT_SHELL := Color(1.0, 0.55, 0.18, 0.5)
const TINT_SLUG := Color(1.0, 0.86, 0.62, 0.78)  # the AP slug: near-white with a wide hard core
const TINT_SPARK := Color(1.0, 0.78, 0.45, 0.6)
const SPARK_R := 700.0  # impact sparks only this close to the player

var loadout_name := "STRIKER"
## The hand guns' shown names come from THE EQUIPMENT REGISTRY (data/equipment/guns: "AC TYPE 87", the Developer
## 2026-10-15; the Type 87 Support: one gun in both hands, LMB fires it, RMB its scope); the loadout's own name ("AR 36mm")
## still keys MAG_ROUNDS.
## The Type 87 Support as a marksman's rifle (the Developer 2026-11-06): the long barrel's faster, flatter round, single
## or auto only, RMB held for the scope (ZoomView.scope_on). Its best group only stood or walking, single shot:
## [_marksman_spread]. The Type 87's rate, a harder round (T87S_DMG): at half the guns and no 120 mm.
const T87S_DMG := 2.5  # (the Developer 2026-12-14: "give the support higher damage per round"; the Type 87's: 1.5. A Tank-class, 2 hp, in one)
const T87S_SPEED := 1400.0
const T87S_REACH := 3200.0  # m: how far its fire control finds the aim point (the others: 900)
const T87S_AUTO := 0.0025  # (the Developer 2026-11-12: the support variant "pretty much sniper tier")
const T87S_SEMI := 0.0015
const T87S_SCOPED := 0.0006
const T87S_AIR_K := 2.0  # (boosting or off the ground: the auto cone, this much wider, single shot or not)
## The Type-87's pintle variant, "AC TYPE 87-P" (P: pintle / pylon), on V3's / the Kagerou's pylons (pintle load "t87", the Developer
## 2026-10-15): its 36 mm, laid on the reticle by the pylon's yoke (MechV3.pose_t87); fed from the slab
## magazine and the drum on top, no reload.
## The 57 mm pylon autocannon (the Developer 2026-10-16): the heavy armour puncher. Armour-piercing slugs
## that go through BETA (pen, the 120 mm AP's rules), a steady heavy cadence, its own drum: no reload.
const AC57_PINTLE := {"name": "AC 57mm AP", "rate": 3.0, "ammo": 120, "cal": 1.8, "dmg": 12.0, "pen": 0.75, "spread": 0.0025, "sound": "ap_cannon"}
## The hand Type 87's rate and damage (the Developer 2026-12-16: "equalise pylon gun stats with hand guns in terms of fire rate", "and
## damage if different"; 14 a second and 1.2 before), and its rounds, loaded and spare, in the one drum (3000 before). The AI wing's too.
const T87_PINTLE := {"name": "AC TYPE 87-P", "rate": 18.0, "ammo": 4000, "cal": 1.0, "dmg": 1.5, "spread": 0.006, "sound": "rifle"}
## What rides the shoulder pintle arms (Livery "pintle"): "cannon" (the loadout's pintle guns), "t87" or
## "empty" (the arms deploy, stow and track the aim with nothing on them: no rounds, no fire; the
## HUD and MFD rows read EMPTY MOUNT). Set before _ready, or through set_pintle_load.
var pintle_load := "cannon"
## THE PYLON GUNS (list item 6, moistbobo's ask): a mod's gun in a pylon's 87-P place, [left, right] ("" the 87-P; Livery "pylon_guns"),
## used only on a side whose load is the 87-P's. Set with pintle_load (main, OpRespawn); its entry: _pylon_mod_entry.
var pylon_guns: Array = ["", ""]
## The Type-79 is out (SwordCqb): both hands on it, the rifles stowed; the triggers are the sword's.
var blade_out := false
var blade_hands := [true, true]  # (the hands on the sword: one-handed, the left's rifle still fires)


## THE PINTLES WITH MELEE (the Developer 2026-10-28 / 29). T deploys them whatever the hands hold:
##   - one hand on a blade or the shield, the other on its gun: BOTH pintles fire on the gun hand's trigger, with it;
##     the melee hand keeps its own button (the block, the cuts);
##   - both hands on melee (shield + sword, a two-handed sword, the fists): the pintles take both triggers and the
##     melee takes no clicks till T folds them away (SwordCqb.pintles_out, ShieldBlock);
##   - ONE GUN IN BOTH HANDS (the Type 87 Support, the AMWS-21 SUPPORT): LMB fires it and both pintles, RMB is only its scope
##     (a player's report, 2026-12-15: its left hand, "holstered" for the one gun, counted as the melee hand, so the pintles
##     fired on the scope's button and not with the gun).
func melee_hand(i: int) -> bool:
	return holstered_arm[i] or i == shield_arm or (blade_out and blade_hands[i])


## A sword out and no gun in the other hand: nothing for R to reload. (R did nothing with ANY sword out, from when the sword always
## took both hands: a gun beside a hand-carried sword, which can't be put away, could never be reloaded. A player, passed on by
## the Developer 2026-12-16.)
func hands_full() -> bool:
	return blade_out and melee_hand(0) and melee_hand(1)


## The gun hand both pintles fire with (one melee hand, one gun hand, pintles out), or -1.
func pintle_hand() -> int:
	if not use_pintles or pintle_auto:  # (PINTLE AUTO: the guns their own, the triggers the hands')
		return -1
	if scope_ready():
		return 0  # (one gun in both hands, or in the one left: its trigger is LMB whichever hand holds it; RMB its scope)
	if melee_hand(0) == melee_hand(1):
		return -1
	return 1 if melee_hand(0) else 0


## Pintles out with both hands on melee: the triggers are the pintles'. Not under PINTLE AUTO (the Developer 2026-11-19:
## "autopilot pintles should be allowed to fire with sword and shield out ... the player can make melee attacks whilst pintles
## auto fire. But if pintles are manual, then the player cant melee attack and uses pintles as its lmb/rmb keys").
func pintles_over_melee() -> bool:
	return use_pintles and not pintle_auto and melee_hand(0) and melee_hand(1)
## The rifles in their hip holsters (SwordCqb: H + LMB / RMB / both): per arm (left, right) nothing in
## that hand to fire; holstered: both.
var holstered_arm := [false, false]
var shield_arm := -1  # the hand the Type-92 is fitted to (ShieldBlock, each tick): it has no rifle at all, -1 none
var shield_melted := false  # (it took a laser strike: the hand's empty)
var holstered := false
const EMPTY_PINTLE := {"name": "EMPTY MOUNT", "melee": true, "empty": true}
var guns := {"arms": [], "pintles": []}  # live copies with "left" ammo and "cool" timers
var use_pintles := false
var a10: A10Guns  # (an "a10" machine: its shoulder rotaries in the pintle slot)
var pauldron: PauldronRack  # (a mod's pauldron missile racks on the player's machine, list item 32; null: none)
var _rack_model: MechModel  # (the machine `pauldron` was fitted for: a new one (restore_mech) fits again)
## THE EXTRA PYLON ARMS (AuxPylons, 0.7.10): a second pair of gun arms the machine's data declares; null: none. aux_mode "auto" (each
## arm its own targets all round, its FCS profile) or "fwd" (out with the pylons, laid on the reticle, on the pylons' triggers): the
## EXTRA PYLONS key (aux_auto). --aux-mode=fwd for a run.
var aux: AuxPylons
var aux_mode := "fwd" if "--aux-mode=fwd" in OS.get_cmdline_user_args() else "auto"
## THE MISSILE FIRE CONTROL (MissileLock, 0.7.10: arm, lock-on and salvo for every missile launcher of a mod's: the racks, a missile
## gun in a hand or on a pylon). Made at a launcher's first press: null (and nothing run) till then.
var missile_lock: MissileLock
var _ml_held := PackedByteArray([0, 0, 0, 0, 0])  # (per launcher, MissileLock.SRC_*: its trigger held last tick)
var _ml_q: Array = [[], [], [], [], []]  # (per launcher: its salvo's targets still to go, each [] (a tap: the reticle's) or a lock)
var _ml_seen := 0  # (the launchers whose trigger was read this tick: the others' seeker dropped)
var _ml_shot: Array = []  # (the target of the missile _shoot is firing now: [] the reticle's)
var _pj: ProjectilePass  # (a mod's projectiles in flight, list item 32: made at the first; null till then)
## Master arm: a SAFE group doesn't fire (its triggers just click). 1 / 2 in the cockpit; both
## ARMED at the start of a sortie. Arms SAFE with the pintles out and ARMED: pintles only.
var safe := {"arms": false, "pintles": false}
var no_arc := false  # pintles can't bear on the aim point (NOE, aiming below the mech)
var player: PilotMech
var cockpit: Cockpit
var fp: FpArms
var model: MechModel  # the player's own external model (pintle recoil/flash, chase-view muzzles)
var sfx: Sfx

const FxPool := preload("res://scripts/fx_pool.gd")
const RifleFx := preload("res://scripts/rifle_fx.gd")
const DefenceFxS := preload("res://scripts/defence_fx.gd")
const MAX_PUFFS := 150
## Impact dust (the tan puffs where rounds strike the ground): few, small, short-lived and fading,
## and never more than MAX_DUST at once (past half of that, every other one is skipped). A long
## gunfight used to fill the air with full-strength 12 m billboards until nothing could be seen.
const MAX_DUST := 36
## Room kept for the guns' own muzzle flashes past MAX_PUFFS (the Developer 2026-11-16: "not enough flash available as all
## guns firing some flash some dont": in a big fight the hits' flashes and dust filled the shared cap and the muzzles were dropped).
const MUZZLE_ROOM := 48
const DUST_GROW := 1.3  # times its size by the end of its life (was 3.5, like the flashes)
## Dispersion (the Developer 2026-10-16: "the 36 mm right now are laser pointers"; more spread, more oomph).
## Each round leaves inside a cone round the aim (a uniform disc: _spread_dir), its half-angle the gun's own
## "spread" for a single aimed round, opening over a held burst ("bloom", 0..1 per gun: each round adds
## 1 / rounds-to-full) towards spread x the full-bloom factor; eased in (bloom squared: the first few rounds
## of a burst stay tight), and closing again at BLOOM_DECAY a second once the gun has been quiet for
## BLOOM_HOLD s (a slow gun: a cycle and a half). By gun kind (gun_kind): [rounds to full bloom, the cone at full bloom (x the gun's own spread)].
## The hand Type 87 (0.004): a single round inside ~1.2 m at 300 m; a held second and a half sprays ~5 m.
const BLOOM := {"long36": Vector2(30.0, 2.0), "hand36": Vector2(24.0, 4.0), "mg36": Vector2(30.0, 2.5), "pylon36": Vector2(20.0, 3.5), "ac57": Vector2(6.0, 2.5), "c120": Vector2(3.0, 1.8)}
const BLOOM_DECAY := 3.0
## The AC Type 87 held two-handed (the Developer 2026-11-12: "the spread for both should be better than 1 h machine gun"): x its
## single-round cone, y its full-bloom factor (a one-handed one's: 1 and BLOOM's 4).
const TWO_HAND_SPREAD := Vector2(0.6, 2.5)
const BLOOM_HOLD := 0.12

var _tracers: Array = []  # {slot, pool, pos, start, vel, life, dmg, splash, mine, by, sc, age, max}
var _sparks: Array = []  # impact sparks (drawn, never traced): {slot, pos, vel, life, max}
## The velocity of the camera the streaks are drawn for (every view rides the player).
var view_vel := Vector3.ZERO
## Where the player's guns were drawn last frame (absolute; main sets it): rounds leave the
## drawn muzzle, moved on to the start of this tick (at speed the frame lags the tick by metres).
var drawn_at := Vector3.INF
## Where the fire control lays the bores: the reticle point less what the TSF's own velocity
## will add over the flight (the rounds inherit it). The first-person rifles point here.
var bore_point := Vector3.ZERO
var _puffs: Array = []  # {slot, pool, at, life, max, size}
var _dust_n := 0  # dust puffs alive now
## Every tracer and puff is an instance in one of four pooled MultiMeshes: no node per round.
var _rifle_pool
var _shell_pool
var _puff_pool
var _flash_pool
var _tracer_mesh: ArrayMesh
var _tracer_mat: ShaderMaterial
var _puff_mat: StandardMaterial3D
var _flash_mat: StandardMaterial3D
var _star_mat: StandardMaterial3D  # the rifles' spiky muzzle blast
var _star_pool
var _puff_mesh: QuadMesh
## PARTICLES FULL (DefenceFx.rich, the Developer 2026-11-11 "battle effects"): the impact dust drawn as billowing, lit puffs
## of assets/fx/smoke_atlas.png that tear apart as they thin, and the hit / muzzle flashes as ragged fireballs that cool
## and fade instead of a flat yellow disc swelling and vanishing. The same pools, the same counts; below FULL the old look.
var _puff_rich: ShaderMaterial
var _flash_rich: ShaderMaterial
var _rich := -1
var _low_warned := false
var fx  # RifleFx: the guns' sound, muzzle light, smoke, spent cases and the blast on the ground
var flesh  # FleshAudio: your rounds landing in BETA flesh, heard
const FleshAudio := preload("res://scripts/flesh_audio.gd")
const SlugFx := preload("res://scripts/slug_fx.gd")
var slug_fx  # SlugFx: the 120 mm's blast at the muzzle and the strike, its sound, its few metres of blast damage (0.7.6)
var _spread_log := OS.get_cmdline_user_args().has("--spreadlog")
var _rifle_n := 0  # player rifle rounds fired (every 3rd tracer burns brighter)
var _snd_ms := {}  # slot -> last distant rifle sound (ms): other machines' guns are rate-limited


func _ready() -> void:
	_tracer_mesh = _streak_mesh()
	_tracer_mat = ShaderMaterial.new()
	_tracer_mat.shader = preload("res://shaders/tracer.gdshader")
	_puff_mesh = QuadMesh.new()
	_puff_mat = _unshaded(Color(0.5, 0.44, 0.36, 0.55))
	_puff_mat.vertex_color_use_as_albedo = true  # (per-puff fade in the instance colour's alpha)
	_puff_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_puff_mat.billboard_keep_scale = true
	_puff_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_puff_mat.albedo_texture = BetaMeshes.soft_dot()
	_flash_mat = _unshaded(Color(1.0, 0.8, 0.4, 0.9))
	_flash_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_flash_mat.billboard_keep_scale = true
	_flash_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_flash_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_flash_mat.albedo_texture = BetaMeshes.soft_dot()
	_rifle_pool = FxPool.new(self, _tracer_mesh, _tracer_mat, 640, true)
	_shell_pool = FxPool.new(self, _tracer_mesh, _tracer_mat, 160, true)
	_puff_pool = FxPool.new(self, _puff_mesh, _puff_mat, MAX_DUST + 2, true)
	_flash_pool = FxPool.new(self, _puff_mesh, _flash_mat, MAX_PUFFS + MUZZLE_ROOM + 2, true)  # (colours: the rich look's fade)
	_puff_rich = DefenceFxS.rich_billboard("blend_mix", 0.0, Color(0.5, 0.44, 0.36, 0.62))
	_flash_rich = DefenceFxS.rich_billboard("blend_add", 1.0, Color(1.0, 0.8, 0.4, 0.95))
	_star_mat = _flash_mat.duplicate()
	_star_mat.albedo_color = Color(1.0, 0.86, 0.55, 1.0)
	_star_mat.albedo_texture = _star_texture()
	_star_pool = FxPool.new(self, _puff_mesh, _star_mat, 48 + MUZZLE_ROOM / 2)
	fx = RifleFx.new()
	add_child(fx)
	flesh = FleshAudio.new()
	add_child(flesh)
	slug_fx = SlugFx.new(self)
	add_child(slug_fx)
	set_loadout(loadout_name)


## THE HAND GUN'S OWN NUMBERS (Equipment.GUN_STATS, its file's): {} for the game's guns, which play by the constants here; a mod's
## gives what it changes. On each hand gun's entry as "gs" (with the 36 mm, whichever barrel is in use: ALT_KEYS); _own the same one.
const NO_STATS := {}
var _own: Dictionary = NO_STATS
## A GUN EACH HAND (list item 40, moistbobo's ask): each hand's gun's own numbers, [left, right] (the hand's entry carries its own as
## "gs" too); _own is the right's, the one gun's that the aim and the selector go by.
var _own_h: Array = [NO_STATS, NO_STATS]


static func reload_time(g: Dictionary) -> float:
	return float((g.get("gs", NO_STATS) as Dictionary).get("reload", RELOAD_TIME))


## Spare magazines a hip for the hand guns (hand i's gun's; -1: the main gun's).
func hip_mags(i := -1) -> int:
	var own: Dictionary = _own if i < 0 else _own_h[clampi(i, 0, 1)]
	return int(own.get("spares", HIP_MAGS))


## How fast the hand gun's round leaves (the lead, the scope's drop marks, the round itself). Two kinds of gun: the right's, or the
## left's once the right's is gone (each round itself flies at its own gun's: _shoot).
func hand_speed() -> float:
	var own: Dictionary = _own_h[0] if _mixed and hand_gun_out(1) and not hand_gun_out(0) else _own
	return float(own.get("speed", T87S_SPEED if marksman() else BULLET_SPEED))


## The hand gun's fire selector positions: all three; one gun in both hands single or auto only; a mod's own. Two guns of two kinds:
## every position either has (each gun its own: hand_mode), a gun that's gone not counted (`fitted`: as the loadout has them, gone or not).
func gun_modes(fitted := false) -> Array:
	if not _mixed:
		return _own.get("modes", LONG_MODES if marksman() else FIRE_MODES)
	var on := [0, 1].filter(func(i): return fitted or not hand_gun_out(i))
	if on.is_empty():
		on = [0, 1]
	return FIRE_MODES.filter(func(m): return on.any(func(i): return m in hand_modes(i)))


## Hand i's own gun's positions.
func hand_modes(i: int) -> Array:
	return (_own_h[i] as Dictionary).get("modes", LONG_MODES if i == 1 and marksman() else FIRE_MODES)


## What hand i's gun fires now: the selector's position, or its own nearest to it (the AI wing's rule: WingmanGuns._selector). A player's
## report, 2026-12-23: two kinds of gun were both held to the positions they share.
const NEAREST := {"AUTO": ["BURST", "SEMI"], "SEMI": ["BURST", "AUTO"], "BURST": ["SEMI", "AUTO"]}


func hand_mode(i: int) -> String:
	if not _mixed:
		return fire_mode
	var ms := hand_modes(i)
	if fire_mode in ms:
		return fire_mode
	for m: String in NEAREST[fire_mode]:
		if m in ms:
			return m
	return String(ms[0])


## The two hands' guns, both still there, are in two modes.
func modes_split() -> bool:
	return _mixed and hand_mode(0) != hand_mode(1) and not hand_gun_out(0) and not hand_gun_out(1)


## The one mode to show when they aren't split: a lone gun's own.
func shown_mode() -> String:
	return hand_mode(0 if _mixed and hand_gun_out(1) and not hand_gun_out(0) else 1)


## The same in words: "AUTO", or each hand's when they differ.
func mode_text() -> String:
	return "L %s / R %s" % [hand_mode(0), hand_mode(1)] if modes_split() else shown_mode()


## The two hands carry guns of two kinds (Livery "rifle_l"), as set_loadout found them.
var _mixed := false


func mixed_guns() -> bool:
	return _mixed


const LONG_MODES := ["AUTO", "SEMI"]
static var _mode_was := ""  # (the position a mod's gun hadn't got: back to it with the next gun that has)


func _fit_mode() -> void:
	var ms := gun_modes(true)
	var own_modes := _own.has("modes") or (_mixed and (_own_h[0] as Dictionary).has("modes"))  # (either hand's gun's own: list item 40)
	if not fire_mode in ms:
		if own_modes and _mode_was == "":
			_mode_was = fire_mode
		fire_mode = String(ms[0])
	elif _mode_was != "" and not own_modes:
		if _mode_was in ms:
			fire_mode = _mode_was
		_mode_was = ""


# Custom flights have multiple live Weapons instances, including the
# machine a pilot just left. Never read another machine's rack or calibre.
var mission_rifle := ""
var mission_rifle_l := ""  # (the left hand's, when that machine's left carries a gun of its own kind: Livery "rifle_l")


## Hand i's gun (0 left, 1 right: A GUN EACH HAND, list item 40); the right's is the one gun for anything that asks for one.
func _rifle_type(i := 1) -> String:
	if mission_rifle != "":
		return mission_rifle_l if i == 0 and mission_rifle_l != "" else mission_rifle
	return WeaponMeshes.player_type(i)


func set_loadout(n: String) -> void:
	loadout_name = n
	_own_h = [Equipment.gun_stats(_rifle_type(0)), Equipment.gun_stats(_rifle_type(1))]
	_own = _own_h[1]
	_mixed = _rifle_type(0) != _rifle_type(1)
	var lo: Dictionary = LOADOUTS[n]
	for slot in ["arms", "pintles"]:
		guns[slot] = []
		for gi in (lo[slot] as Array).size():
			var g: Dictionary = lo[slot][gi]
			var c: Dictionary = g.duplicate()
			c["left"] = int(g.get("ammo", 0))
			c["cool"] = 0.0
			# (THE EQUIPMENT REGISTRY: the hand gun's own name and any stats its file gives, over the loadout's 36 mm entry; each hand its
			# own gun's: list item 40)
			var gt := _rifle_type(clampi(gi, 0, 1))
			var gq: Dictionary = Equipment.gun(gt) if slot == "arms" and not g.get("melee", false) else {}
			var mag := int(MAG_ROUNDS.get(String(g.get("name", "")), 0))
			if mag > 0 and not gq.is_empty() and (gq["stats"] as Dictionary).has("mag"):
				mag = int(gq["stats"]["mag"])
			if mag > 0 and not g.get("melee", false):
				c["mag"] = mag  # rounds per magazine; "left" is what's in the loaded one
				c["ammo"] = mag * (1 + hip_mags(clampi(gi, 0, 1) if slot == "arms" else -1))  # (its own hip's; one gun in hand takes both hips': _pool_hip_mags)
				c["left"] = mini(mag, int(c["ammo"]))
				c["spare"] = maxi(int(c["ammo"]) / mag - 1, 0)  # full magazines on the hip rack
				c["reload"] = 0.0  # seconds into a reload (0: not reloading)
			if not gq.is_empty():
				c["name"] = String(gq["name"])  # (the AC TYPE 87, AMWS-21, TYPE 87 SUPPORT ... or a modded gun's)
				if String(gq.get("calibre", "")) != "":
					c["calibre"] = String(gq["calibre"])  # (its file's own, on the LORE HUD: Equipment._calibre; ALT_KEYS keeps it off the 120 mm)
				var gs: Dictionary = gq["stats"]
				if WeaponMeshes.two_handed(gt):
					c["dmg"] = T87S_DMG  # (the marksman's round; the file's own "dmg" over it)
				for k: String in ["rate", "dmg", "spread", "pen"]:
					if gs.has(k):
						c[k] = gs[k]
				if not gs.is_empty():
					c["gs"] = gs  # (the rest of what its file gives, read where it's used: Equipment.GUN_STATS)
			if slot == "arms" and not g.get("melee", false):
				_fit_mode()
			if slot == "arms" and not g.get("melee", false) and alt_ok(clampi(gi, 0, 1)):  # (the 120 mm on G: only a gun with a "muzzle2")
				var alt: Dictionary = ALT_120.duplicate()
				alt["left"] = int(alt["mag"])
				alt["spare"] = maxi(int(alt["ammo"]) / int(alt["mag"]) - 1, 0)
				alt["reload"] = 0.0
				c["alt"] = alt  # (the barrel not in use; swapped in by toggle_alt)
			var pside := Livery.pylon_side(pintle_load, gi) if slot == "pintles" and pintle_load != "cannon" else ""  # (each pylon on its own: Livery.pylon_sides)
			if pside == "ac57":
				c = AC57_PINTLE.duplicate()
				c["left"] = int(c["ammo"])
				c["cool"] = 0.0
			if pside == "t87":
				var pg := String(pylon_guns[gi]) if gi < 2 else ""
				c = _pylon_t87_entry() if not Equipment.pylon_ok(pg) else _pylon_mod_entry(pg)
			if pside == "sword" or pside == "none":
				c = EMPTY_PINTLE.duplicate()  # (a "melee" entry: never fired, no rounds counted; a sword's slot one day)
				c["left"] = 0
				c["cool"] = 0.0
			guns[slot].append(c)
	_low_warned = false
	_racks_synced = false
	alt_mode = false
	pintle_alts = [false, false]
	_auto_big = [false, false]
	_pool_hip_mags()  # (a sword or a melee entry in the loadout, the long gun in both hands: one gun, both hips)
	if a10 != null:
		a10.fit()


## Arm gun i's gone for the sortie, or was never there: a blade or melee entry in that hand, the Type-92's hand,
## the long gun's unused left entry, the gun let go for the pod carry (MechModel.gun_dropped), its arm shot off.
## (Not a rifle on the hip for a moment: that one's still carried.)
func hand_gun_out(i: int) -> bool:
	var list: Array = guns["arms"]
	if i < 0 or i >= list.size() or (list[i] as Dictionary).get("melee", false):
		return true
	if i == 0 and marksman():
		return true
	if i == shield_arm and not shield_melted:
		return true  # (a lost shield's hand: empty as gun_dropped says, and its own the moment it takes a pylon's gun - shield_arm only
		# catches up next tick, and the take's _pool_hip_mags threw the loaded magazine away: the Developer's playtest 2026-11-21,
		# "unholstering weapon from pintle still broken", "showing as needing reloading now")
	if model != null:
		if bool(model.gun_dropped[i]) or (int(model.hand_sword) & (1 << i)) != 0 or (model.shield_fitted and int(model.shield_side) == i):
			return true
	if player != null and player.part_ratio("l_arm" if i == 0 else "r_arm") <= 0.0:
		return true
	return false


## THE HIP MAGAZINES (MAG_ROUNDS): 2 x HIP_MAGS spares on the hips between the hand guns still
## carried, HIP_MAGS each with two, all of them with one; a gun that's gone (hand_gun_out) keeps none and its full
## load ("ammo") is 0, the rounds in its loaded magazine gone with it. Every tick (idempotent: a restock that refills
## a gone gun's rack is passed straight across, past the hips' room thrown away; an arm repaired gets its share back).
func _pool_hip_mags() -> void:
	var list: Array = guns["arms"]
	var keep: Array = []
	var all: Array = []
	for i in list.size():
		var g: Dictionary = main_barrel(list[i])  # (the 36 mm's magazines, whichever barrel is in use)
		if not g.has("mag") or g.get("single", false):
			continue
		all.append(i)
		if not hand_gun_out(i):
			keep.append(i)
	if keep.is_empty():
		return  # (no gun in hand at all: nothing to pass to)
	var per := hip_mags() * 2 / keep.size()
	var loose := 0
	var changed := false
	for i in all:
		var g: Dictionary = main_barrel(list[i])
		var hp := per
		if _mixed:  # (A GUN EACH HAND, list item 40: two kinds of magazine. Each hip its own gun's: never passed across, a gone gun's
			# loaded one gone with it, its hip's kept there for it (racked on a pylon and taken down again: take))
			hp = hip_mags(i)
		var want := int(g["mag"]) * (1 + hp) if keep.has(i) else 0
		if int(g["ammo"]) != want:
			g["ammo"] = want
			changed = true
		var cap := hp if keep.has(i) or _mixed else 0
		if int(g["spare"]) > cap:
			loose += int(g["spare"]) - cap
			g["spare"] = cap
			changed = true
		if not keep.has(i) and (int(g["left"]) > 0 or float(g["reload"]) > 0.0):
			g["left"] = 0  # (the loaded magazine went with the gun)
			g["reload"] = 0.0
			changed = true
	while loose > 0 and not _mixed:
		var to := -1
		for i in keep:
			var g: Dictionary = main_barrel(list[i])
			if int(g["spare"]) < per and (to < 0 or int(g["spare"]) < int(main_barrel(list[to])["spare"])):
				to = i
		if to < 0:
			break  # (more than the hips hold: a gone gun's restocked rack)
		var gt: Dictionary = main_barrel(list[to])
		gt["spare"] = int(gt["spare"]) + 1
		loose -= 1
	if changed:
		_racks_synced = false
		if _pool_log:
			var s := ""
			for i in all:
				var g: Dictionary = main_barrel(list[i])
				s += " %s %d+%dx%d/%d%s" % ["L" if i == 0 else "R", int(g["left"]), int(g["spare"]), int(g["mag"]), int(g["ammo"]), "" if keep.has(i) else " (gone)"]
			LogBatch.out("HIPMAGS%s" % s)


var _pool_log := OS.get_cmdline_user_args().has("--hipmaglog")


## A pylon Type 87's entry, full: the 87-P's drum, or the F-4's gun arm's magazines (reloaded stowed: _tick_reloads); its 120 mm too.
func _pylon_t87_entry() -> Dictionary:
	var c: Dictionary = T87_PINTLE.duplicate()
	c["left"] = int(c["ammo"])
	c["cool"] = 0.0
	if String((MechV3.ASSETS.get(TsfCustom.base_of(MechModel.player_style()), {}) as Dictionary).get("pylons", "")) == "jian":
		c["mag"] = PYLON_MAG
		c["ammo"] = PYLON_MAG * (1 + PYLON_SPARES)
		c["left"] = mini(PYLON_MAG, int(c["ammo"]))
		c["spare"] = maxi(int(c["ammo"]) / PYLON_MAG - 1, 0)
		c["reload"] = 0.0
	var palt: Dictionary = ALT_120.duplicate()  # (its 120 mm, as the hand guns': G swaps it in)
	palt["left"] = int(palt["mag"])
	palt["spare"] = 0
	palt["reload"] = 0.0
	c["alt"] = palt
	return c


## THE PYLON GUNS (list item 6): a mod's gun on a pylon (Equipment.pylon_ok), full. The 87-P's entry with the gun's own name, calibre and
## numbers (rate, dmg, spread, pen; a two-handed gun's round T87S_DMG unless its file says): its own magazines if its file gives "mag"
## ("spares" of them, else PYLON_SPARES), changed stowed (_tick_pylon_reloads, its own "reload" on top); else the 87-P's drum or the
## F-4's PYLON_MAG ones. Its "gs" as a hand gun's (pellets, projectile, sound, kick, bloom: _shoot); "mod" its id. No 120 mm.
func _pylon_mod_entry(id: String) -> Dictionary:
	var gq := Equipment.gun(id)
	var gs: Dictionary = gq["stats"]
	var c := _pylon_t87_entry()
	c.erase("alt")
	c["name"] = String(gq["name"])
	if String(gq.get("calibre", "")) != "":
		c["calibre"] = String(gq["calibre"])
	if WeaponMeshes.two_handed(id):
		c["dmg"] = T87S_DMG
	for k: String in ["rate", "dmg", "spread", "pen"]:
		if gs.has(k):
			c[k] = gs[k]
	if gs.has("mag"):
		var mag := int(gs["mag"])
		c["mag"] = mag
		c["ammo"] = mag * (1 + int(gs.get("spares", PYLON_SPARES)))
		c["left"] = mini(mag, int(c["ammo"]))
		c["spare"] = maxi(int(c["ammo"]) / mag - 1, 0)
		c["reload"] = 0.0
	c["gs"] = gs
	c["mod"] = id
	return c


## A pylon gun's magazine change, stowed: PYLON_RELOAD_TIME (the reload, the stow and the deploy), a mod's own "reload" in its place.
static func _pylon_reload_time(g: Dictionary) -> float:
	return PYLON_RELOAD_TIME + reload_time(g) - RELOAD_TIME


## THE PYLON HOLSTER (the Developer 2026-11-16: "if I have an empty pintle, but a gun in my hand e.g. type 87, pressing holster will store
## it on the empty pintle rather than the weird thigh invisible holster spot we use now, and same if a gun is in a pintle mount, and a
## hand is empty, we can unholster to that hand to pick up the gun, removing it from the pintle"). H + a click (SwordCqb.toggle_rifles):
## a rifle in that hand and an EMPTY pylon free (its own side's first): the rifle goes up onto it and fires from there as a pylon gun;
## that hand EMPTY and a Type 87 on a pylon (its own side's first): the hand takes it down and it's a hand gun again. The rounds go with
## the gun: the loaded magazine (a pylon gun's drum, or its loaded and spare magazines; a hand takes whole magazines onto its hip, as
## many as the hips hold, and the rest loaded; a pylon's are PYLON_MAG: _split_mags), and the 120 mm's. Only the AC Type 87 family moves: the hand's Type 87 (the
## one-handed rifle) and the pylon's Type 87 (the 87-P on the Kagerou / V3, the hand Type 87 itself in the F-4's gun arm); the 57 mm never
## (the Developer 2026-11-16: obsolete, never hand-held), nor the two-handed guns. Not with the 120 mm selected (G back first).
## MechModel.rack_hand draws it (and every other screen's copy: the fx "rack"); with no pylon to use, the hip holster as before.
func rack_ok(i := 1) -> bool:
	return model != null and MechModel.is_v3(model.style) and MechV3.racks(model) and bool(Equipment.gun(_rifle_type(i)).get("pylon_rack", false)) and player != null and not alt_mode  # (hand i's own gun: list item 40)


## The empty pylon hand i's rifle would go onto (its own side's first), -1 none.
func rack_pylon_for(i: int) -> int:
	if not rack_ok(i) or hand_gun_out(i):
		return -1
	for j in [i, 1 - i]:
		if Livery.pylon_side(pintle_load, j) == "none" and MechV3.pylon_can_take(model, j) and player.part_ratio("l_pintle" if j == 0 else "r_pintle") > 0.0:
			return j
	return -1


## The pylon Type 87 the empty hand i would take (its own side's first), -1 none.
func take_pylon_for(i: int) -> int:
	if not rack_ok(i) or not bool(model.gun_dropped[i]) or (i == shield_arm and not shield_melted) or (int(model.hand_sword) & (1 << i)) != 0:
		return -1
	if player.part_ratio("l_arm" if i == 0 else "r_arm") <= 0.0:
		return -1
	for j in [i, 1 - i]:
		if Livery.pylon_side(pintle_load, j) == "t87" and MechV3.pylon_can_give(model, j):
			return j
	return -1


## Hand i's rifle up onto the empty pylon j (rack_pylon_for).
func rack(i: int, j: int) -> void:
	var g: Dictionary = guns["arms"][i]
	var rounds := int(g.get("left", 0))
	var r120 := int((g["alt"] as Dictionary).get("left", 0)) if g.has("alt") else -1
	guns["pintles"][j] = _pylon_of(rounds, r120)
	_seat_pylon(j)
	pintle_load = Livery.pylon_with(pintle_load, j, "t87")
	pylon_guns[j] = ""  # (the hand's Type 87 there now, never a mod's pylon gun: list item 6)
	model.rack_hand(i, j, true)
	_racks_synced = false
	_pool_hip_mags()  # (the hand's loaded magazine went with the gun; its hip magazines to the other hand)
	Net.send_fx("rack", Vector3(Net.my_slot, i, j), Vector3(1, 0, 0))
	LogBatch.out("RACK the %s hand's Type 87 onto the %s pylon: %d rounds%s" % [["left", "right"][i], ["left", "right"][j], rounds, (", 120 mm %d" % r120) if r120 >= 0 else ""])


## `rounds` as (loaded, full spare magazines of `mag`), at most `room` spares: nothing lost between two sizes of magazine while
## there's room (1500 into 1000s: 500 loaded + 1); no room left: the loaded one as full as it goes.
static func _split_mags(rounds: int, mag: int, room: int) -> Vector2i:
	var spare := clampi((rounds - 1) / mag, 0, maxi(room, 0))
	return Vector2i(mini(rounds - spare * mag, mag), spare)


## A Type 87 on a pylon with `rounds` in it (r120: its 120 mm, -1 as it comes).
func _pylon_of(rounds: int, r120: int) -> Dictionary:
	var c := _pylon_t87_entry()
	if c.has("mag"):
		var sp := _split_mags(rounds, int(c["mag"]), 1 + PYLON_SPARES)
		c["left"] = sp.x
		c["spare"] = sp.y
		c["ammo"] = int(c["mag"]) * (1 + int(c["spare"]))
	else:
		c["left"] = rounds
	if r120 >= 0:
		(c["alt"] as Dictionary)["left"] = r120
	return c


## Hand i's gun with `rounds` and r120 of the 120 mm (-1: as it is): one magazine in it, the rest as whole ones on the hips while
## there's room.
func _fill_hand(i: int, rounds: int, r120: int) -> void:
	var g: Dictionary = guns["arms"][i]
	var m36 := main_barrel(g)
	var mag := int(m36.get("mag", 0))
	if mag > 0:
		# (the hips' room: the other hand's spares sit on both hips while this one's empty)
		var room := 2 * hip_mags()
		for k in (guns["arms"] as Array).size():
			if not hand_gun_out(k) or k == i:
				room -= int(main_barrel(guns["arms"][k]).get("spare", 0))
		if _mixed:
			room = hip_mags(i) - int(m36.get("spare", 0))  # (two kinds of gun: its own hip only, list item 40)
		var sp := _split_mags(rounds, mag, maxi(room, 0))
		m36["left"] = sp.x
		m36["spare"] = int(m36.get("spare", 0)) + sp.y
	else:
		m36["left"] = rounds
	m36["reload"] = 0.0
	if r120 >= 0 and g.has("alt"):
		var m120 := alt_barrel(g)
		m120["left"] = mini(r120, int(m120.get("mag", r120)))


## Pylon j's Type 87 down into the empty hand i (take_pylon_for).
func take(j: int, i: int) -> void:
	var p: Dictionary = guns["pintles"][j]
	var p36 := main_barrel(p)  # (PINTLE AUTO may have it on its 120 mm: TsfOs)
	var rounds := int(p36.get("left", 0)) + int(p36.get("spare", 0)) * int(p36.get("mag", 0))
	var r120 := int(alt_barrel(p).get("left", -1))
	var e: Dictionary = EMPTY_PINTLE.duplicate()
	e["left"] = 0
	e["cool"] = 0.0
	guns["pintles"][j] = e
	_seat_pylon(j)
	pintle_load = Livery.pylon_with(pintle_load, j, "none")
	_fill_hand(i, rounds, r120)
	model.rack_hand(i, j, false)
	_racks_synced = false
	_pool_hip_mags()  # (the hand's rack back: both hips' magazines shared again)
	Net.send_fx("rack", Vector3(Net.my_slot, i, j), Vector3(0, 0, 0))
	LogBatch.out("RACK the %s pylon's Type 87 into the %s hand: %d rounds%s" % [["left", "right"][j], ["left", "right"][i], rounds, (", 120 mm %d" % r120) if r120 >= 0 else ""])


## A Type 87 off a supply container's rack into hand i (Resupply._gear_apply; the model has it already): its own loaded magazine and
## 120 mm, the hips' spares as they were.
func take_rack_rifle(i: int) -> void:
	if i == shield_arm:
		shield_arm = -1
		shield_melted = false
	_pool_hip_mags()  # (a gun in that hand again: its full load, "ammo")
	var g: Dictionary = main_barrel(guns["arms"][i])
	g["left"] = int(g.get("mag", g.get("ammo", 0)))
	g["reload"] = 0.0
	var b := alt_barrel(guns["arms"][i])
	if not b.is_empty():
		b["left"] = int(b["mag"])
		b["reload"] = 0.0
	_racks_synced = false
	_pool_hip_mags()


## Hand i's rifle is in hand j now (the model has it already: RackPanel), its loaded magazine and 120 mm with it.
func move_rifle(i: int, j: int) -> void:
	var a := main_barrel(guns["arms"][i])
	var left := int(a.get("left", 0))
	var alt := alt_barrel(guns["arms"][i])
	var r120 := int(alt.get("left", 0))
	take_rack_rifle(j)
	main_barrel(guns["arms"][j])["left"] = left
	var b := alt_barrel(guns["arms"][j])
	if not b.is_empty():
		b["left"] = r120
	_racks_synced = false


## A gun off the ground is in hand i (GearGround, after take_rack_rifle): the rounds it lay there with.
func hand_rounds(i: int, rounds: int, r120: int) -> void:
	_fill_hand(i, rounds, r120)
	_racks_synced = false
	_pool_hip_mags()


## TWO TYPE 87s CHANGE PLACES (the rack panel; the Developer 2026-12-22: "okay do all 3"), a and b "h0" / "h1" / "p0" / "p1": they're
## the same gun, so it's what's in them that goes across. A pylon's gun carries more than a hand and the hips take: what's over stays
## on the pylon.
func swap_rifles(a: String, b: String) -> void:
	var i := int(a.right(1))
	var j := int(b.right(1))
	if a.left(1) == b.left(1):
		var l: Array = guns["arms" if a.begins_with("h") else "pintles"]
		if a.begins_with("p"):
			var g: Dictionary = l[i]
			l[i] = l[j]
			l[j] = g
			_seat_pylon(i)
			_seat_pylon(j)
		else:
			for f: Callable in [main_barrel, alt_barrel]:
				var x: Dictionary = f.call(l[i])
				var y: Dictionary = f.call(l[j])
				if not x.is_empty() and not y.is_empty():
					var n := [int(x["left"]), float(x.get("reload", 0.0))]
					x["left"] = int(y["left"])
					x["reload"] = float(y.get("reload", 0.0))
					y["left"] = n[0]
					y["reload"] = n[1]
	else:
		if a.begins_with("p"):
			var q := i
			i = j
			j = q
		var h := main_barrel(guns["arms"][i])
		var p: Dictionary = guns["pintles"][j]
		var hr := int(h.get("left", 0))
		var h120 := int(alt_barrel(guns["arms"][i]).get("left", -1))
		var pr := rounds_total(main_barrel(p)) + (int(main_barrel(p).get("mag", 0)) if float(main_barrel(p).get("reload", 0.0)) > 0.0 else 0)
		var p120 := int(alt_barrel(p).get("left", -1))
		var sp0 := int(h.get("spare", 0))
		_fill_hand(i, pr, p120)
		var over := pr - int(h.get("left", 0)) - (int(h.get("spare", 0)) - sp0) * int(h.get("mag", 0))
		guns["pintles"][j] = _pylon_of(hr + maxi(over, 0), h120)
		_seat_pylon(j)
	_racks_synced = false


## Pylon j's Type 87, the rounds only (the model by MechV3.pylon_rifle): a full one put on it (load_pylon), its gun gone (clear_pylon),
## or moved to the other pylon with what's left in it (move_pylon).
func load_pylon(j: int) -> void:
	_set_pylon(j, _pylon_t87_entry(), "t87")


func clear_pylon(j: int) -> void:
	var e: Dictionary = EMPTY_PINTLE.duplicate()
	e["left"] = 0
	e["cool"] = 0.0
	_set_pylon(j, e, "none")


func move_pylon(from: int, to: int) -> void:
	var g: Dictionary = guns["pintles"][from]
	clear_pylon(from)
	_set_pylon(to, g, "t87")


func _set_pylon(j: int, g: Dictionary, what: String) -> void:
	guns["pintles"][j] = g
	_seat_pylon(j)
	pintle_load = Livery.pylon_with(pintle_load, j, what)
	pylon_guns[j] = ""
	_racks_synced = false


## Pylon i carries the AC Type 87-P (i -1: either pylon does).
func pylon_t87(i := -1) -> bool:
	if i < 0:
		return Livery.pylon_has(pintle_load, "t87")
	return Livery.pylon_side(pintle_load, i) == "t87"


## The pintle arms' load (Livery PINTLE_LOADS): refits the loadout's guns.
func set_pintle_load(load: String) -> void:
	if load == pintle_load:
		return
	pintle_load = load
	set_loadout(loadout_name)


## Arm gun g's 36 mm (its main barrel, the side-fed magazines) as a dictionary, whichever barrel is in
## use: resupply restocks it through this (the fields are the gun's own or its "alt" store).
func main_barrel(g: Dictionary) -> Dictionary:
	return g["alt"] if _alt_of(g) and g.has("alt") else g


## Arm gun g's 120 mm (the other barrel, the top magazine) the same way; {} for a gun without one.
func alt_barrel(g: Dictionary) -> Dictionary:
	if not g.has("alt"):
		return {}
	return g if _alt_of(g) else g["alt"]


## Is gun g on its 120 mm now: a pylon gun follows pintle_alts, an arm gun alt_mode.
func _alt_of(g: Dictionary) -> bool:
	for i in (guns["pintles"] as Array).size():
		if is_same(guns["pintles"][i], g):
			return pintle_alts[i]
	return alt_mode


## A restock tops the 120 mm right up (its top magazine and spares), whichever barrel is in use.
func refill_alt() -> void:
	for g: Dictionary in guns["arms"] + guns["pintles"]:
		var b := alt_barrel(g)
		if b.is_empty():
			continue
		b["left"] = int(b["mag"])
		b["spare"] = maxi(int(b["ammo"]) / maxi(int(b["mag"]), 1) - 1, 0)
		b["reload"] = 0.0
	_racks_synced = false


# --- A LESSON NEVER RUNS DRY (Prologue._keep_shooting, Training.update; players on Discord 2026-12-21: the 120 mm spent before its
# lesson, or R pressed early, left the first mission's range with nothing to fire or change) ---

## A hand gun with magazines that can be fired and reloaded, its 36 mm side; {} for one that can't.
func _lesson_gun(i: int) -> Dictionary:
	var g: Dictionary = main_barrel(guns["arms"][i])
	return g if g.has("mag") and int(g["ammo"]) > 0 and gun_ok("arms", i) and not hand_gun_out(i) else {}


## Both hand guns' 36 mm gone (nothing loaded, on the hips or on its way in): filled. True: it was.
func lesson_fill() -> bool:
	var dry: Array = []
	for i in (guns["arms"] as Array).size():
		var g := _lesson_gun(i)
		if g.is_empty():
			continue
		if rounds_total(g) > 0 or float(g["reload"]) > 0.0:
			return false
		dry.append(g)
	for g: Dictionary in dry:
		g["left"] = int(g["mag"])
		g["spare"] = maxi(int(g["ammo"]) / maxi(int(g["mag"]), 1) - 1, 0)
	if not dry.is_empty():
		_racks_synced = false
	return not dry.is_empty()


## Every hand gun's 120 mm gone: filled. True: it was.
func lesson_fill_alt() -> bool:
	var any := false
	for g: Dictionary in guns["arms"]:
		var b := alt_barrel(g)
		if b.is_empty():
			continue
		if rounds_total(b) > 0:
			return false
		any = true
	if any:
		refill_alt()
	return any


## R must be able to change a magazine now: back on the 36 mm, a spare on the hip, and a gun that isn't brim full (R won't
## throw a full one away). True: something had to be put right.
func lesson_reloadable() -> bool:
	if alt_mode:
		toggle_alt()
		return true
	var first := {}
	for i in (guns["arms"] as Array).size():
		var g := _lesson_gun(i)
		if g.is_empty():
			continue
		if float(g["reload"]) > 0.0 or (int(g["spare"]) > 0 and int(g["left"]) < int(g["mag"])):
			return false
		if first.is_empty():
			first = g
	if first.is_empty():
		return false
	first["spare"] = maxi(int(first["spare"]), 1)
	first["left"] = mini(int(first["left"]), int(first["mag"]) - 1)
	_racks_synced = false
	return true


## (tests: --range-dry, Prologue and Training) Everything spent; full: R pressed early (full guns, nothing on the hips).
func lesson_drain(full := false) -> void:
	for g: Dictionary in guns["arms"]:
		var b := main_barrel(g)
		b["spare"] = 0
		b["reload"] = 0.0
		b["left"] = int(b.get("mag", 0)) if full else 0
		var h := alt_barrel(g)
		if not h.is_empty():
			h["left"] = 0


## Is any 120 mm short of full.
func alt_short() -> bool:
	for g: Dictionary in guns["arms"] + guns["pintles"]:
		var b := alt_barrel(g)
		if not b.is_empty() and rounds_total(b) < int(b["ammo"]):
			return true
	return false


## ALT_TAKE_TURNS: one of the trigger side's loaded 120s fires, the next in the rotation that's ready, once the side's gap is up.
## `c`: [slot, i, gun] each (held, loaded, able).
func _take_turn(c: Array, side: int) -> void:
	if c.is_empty() or _alt_gap[side] > 0.0:
		return
	var n := c.size()
	for k in n:
		var e: Array = c[(_alt_turn[side] + k) % n]
		var g: Dictionary = e[2]
		if float(g["cool"]) > 0.0:
			continue
		var per := 1.0 / float(g["rate"])
		g["cool"] = per * 0.95  # (its own breech: a shade under the cycle, so the rotation's jitter never stalls it)
		g["left"] = int(g["left"]) - 1
		_alt_gap[side] = per / n * randf_range(0.95, 1.05)
		_alt_turn[side] = (_alt_turn[side] + k + 1) % n
		if e[0] == "arms":
			_selector_fired(int(e[1]), g)
		_shoot(String(e[0]), int(e[1]), g)
		return


## The hand guns have a second barrel (the player's rifle type has a "muzzle2"); i: hand i's gun (A GUN EACH HAND: only a gun with a
## muzzle2 takes the 120 mm, G leaves the other on its own barrel), -1 either hand's.
func alt_ok(i := -1) -> bool:
	if i < 0:
		return alt_ok(0) or alt_ok(1)
	return WeaponMeshes.info(_rifle_type(i), "muzzle2") != null


## G: every arm gun over to its other barrel and back (a reload under way is dropped). Returns what's
## now in use ("" if there's no other barrel).
func toggle_alt() -> String:
	var any := false
	for g: Dictionary in guns["arms"] + guns["pintles"]:  # (the AC Type 87-Ps' 120 mm too)
		if g.has("alt"):
			any = true
	if not any:
		return ""
	for g: Dictionary in guns["arms"]:
		_swap_barrel(g)
	alt_mode = not alt_mode
	_sync_pintle_barrel()  # (the pylon guns go with it, unless PINTLE AUTO has them: bullets only, the Developer's playtest 2026-11-22)
	_racks_synced = false
	if sfx:
		sfx.play("latch", -10.0, 0.05, 0.0, 1.6)
	return String(guns["arms"][0].get("name", ""))


## Gun g over to its other barrel (a reload under way dropped).
func _swap_barrel(g: Dictionary) -> void:
	if not g.has("alt"):
		return
	var other: Dictionary = g["alt"]
	var mine := {}
	for k in ALT_KEYS:
		if g.has(k):
			mine[k] = g[k]
			g.erase(k)
	for k in other:
		g[k] = other[k]
	if float(mine.get("reload", 0.0)) > 0.0:  # (the magazine on its way in goes back on the rack: it was lost with the reload. A player on 0.7.11, NDIV-97)
		mine["spare"] = int(mine.get("spare", 0)) + 1
	g["reload"] = 0.0
	mine["reload"] = 0.0
	g["alt"] = mine
	g["cool"] = maxf(float(g.get("cool", 0.0)), 0.35)  # (the selector over: a moment before it fires)


## The pylon guns' barrel to match: G's choice by hand, the 36 mm under PINTLE AUTO (the Developer's playtest
## 2026-11-22: "my G shouldnt affect pintles when auto firing mode, that mode should be bullets only").
func _sync_pintle_barrel() -> void:
	for i in 2:
		var want: bool = _auto_big[i] if pintle_auto else alt_mode
		if want == pintle_alts[i]:
			continue
		if i < (guns["pintles"] as Array).size():
			_swap_barrel(guns["pintles"][i])
		pintle_alts[i] = want
		if model:
			model.style_state["t87_alt%d" % i] = want  # (the pylon gun's flash at the 120 mm's mouth: MechV3.pose_t87)
		_racks_synced = false


## Another gun is on pylon j now (or none): pintle_alts by the barrel it really came with, then over to the one it should be on; on PINTLE AUTO
## it starts on the 36 mm. (A fresh one off a supply container's rack with the 120 mm up counted as being on its 120: every swap after
## that went the wrong way, and PINTLE AUTO fired the 120 mm with the rows reading 36. A player's report, 2026-12-23.)
func _seat_pylon(j: int) -> void:
	pintle_alts[j] = bool((guns["pintles"][j] as Dictionary).get("single", false))  # (ALT_120's own mark)
	_auto_big[j] = false
	_auto_big_t[j] = 0.0
	if model:
		model.style_state["t87_alt%d" % j] = pintle_alts[j]
	_sync_pintle_barrel()


## PINTLE AUTO's 120 mm (TsfOs "big": the classes told; none, as standard: the 36 mm only). Pylon gun i's barrel for its target c ({}: none, as
## it is): the 120 mm while it has rounds. Not in the middle of a reload, and not back and forth: BARREL_HOLD s at least on each.
const BARREL_HOLD := 1.5
var _auto_big := [false, false]
var _auto_big_t := [0.0, 0.0]


func pylon_has_120(i: int) -> bool:
	return i < (guns["pintles"] as Array).size() and (guns["pintles"][i] as Dictionary).has("alt")


func _auto_barrel(i: int, c: Dictionary, dt: float) -> void:
	_auto_big_t[i] = maxf(_auto_big_t[i] - dt, 0.0)
	var big: Array = TsfOs.big(i)
	if (big.is_empty() and not _auto_big[i]) or not pylon_has_120(i) or (_auto_big_t[i] > 0.0 and not big.is_empty()):
		return  # (told to stop: at once)
	var g: Dictionary = guns["pintles"][i]
	var want: bool = _auto_big[i] if c.is_empty() else TsfOs.cls(c) in big
	want = want and not big.is_empty() and rounds_total(alt_barrel(g)) > 0
	if want == _auto_big[i] or (float(g.get("reload", 0.0)) > 0.0 and not big.is_empty()):
		return
	_auto_big[i] = want
	_auto_big_t[i] = BARREL_HOLD
	_sync_pintle_barrel()
	LogBatch.out("PINTLE AUTO %s: %s" % ["LR"[i], "120 MM" if want else "36 MM"])


## T: deploy (or stow) the shoulder pintles. Deployed, the triggers fire the arm rifles AND the
## pintle cannons together. (Called from the
## main scene: nodes inside the 3D view's viewport never see keyboard input.)
func toggle() -> void:
	if pintle_auto and use_pintles:
		pintle_auto = false  # (T stows them: PINTLE AUTO off with it)
		_auto_deployed = false
		_auto_clear()
		_sync_pintle_barrel()
		LogBatch.out("PINTLE AUTO OFF (T)")
	if pintle_lock != "" and not use_pintles:
		lock_ms = Time.get_ticks_msec()
		LogBatch.out("WEAPONS T refused: pintles locked SAFE (%s)" % pintle_lock)
		if sfx:
			sfx.play("latch", -14.0, 0.05, 0.0, 2.2)  # (locked out: the selector won't go over)
		return
	use_pintles = not use_pintles
	# Spammed, the mounts just reverse mid-travel: one servo sound at a time (it used to stack into
	# a jet-like roar that the Developer took for Shift boost) and one jolt per real movement.
	var now := Time.get_ticks_msec()
	if cockpit and now - _toggle_ms > 400:
		cockpit.jolt(0.12)
	_toggle_ms = now
	if sfx:
		sfx.play_single("pintle_servo", -3.0, 0.04)  # servo drive, then the lock clunk as the mounts stop


## The arm rifles' fire selector (4 in the cockpit): AUTO (held: the gun's full rate), SEMI (one
## round per pull, at most SEMI_RATE a second per gun) or BURST (BURST_N rounds at the full rate per
## pull). A round is a round whichever: the same _shoot (ballistics, bloom, ammo). Kept across
## sorties (static). The pintle cannons and the AI wing are untouched (the wing fires through
## ai_fire / wingman_fire, never this loop).
const FIRE_MODES := ["AUTO", "SEMI", "BURST"]
const SEMI_RATE := 5.0  # a heavy 36 mm: at most five aimed rounds a second per gun
const BURST_N := 3
const BURST_GAP := 0.22  # s after a burst before the next pull's burst starts
const PULL_KEEP := 0.3  # s a pull made while the gun is still cycling waits to fire (a quick click isn't lost)
static var fire_mode := "AUTO"
var _trig_was := [false, false]  # each arm trigger last tick (pulls are its edges)
var _pull_rounds := PackedInt32Array([0, 0])  # rounds a SEMI / BURST pull still owes
var _pull_age := PackedFloat32Array([0.0, 0.0])


## 4: the next fire-selector position. Returns the new mode (mode_text: each hand's, when they differ).
func cycle_fire_mode() -> String:
	var ms := gun_modes()
	var at := ms.find(fire_mode if fire_mode in ms else shown_mode())
	var was := [hand_mode(0), hand_mode(1)]
	for n in ms.size():
		fire_mode = String(ms[(at + 1 + n) % ms.size()])
		if not _mixed or [hand_mode(0), hand_mode(1)] != was:
			break  # (two kinds of gun: a position that leaves both as they are is passed over, or the press seems dead)
	_mode_was = ""
	_pull_rounds = PackedInt32Array([0, 0])
	if sfx:
		if sfx.has("sw_detent"):
			sfx.play("sw_detent", -11.0, 0.04)  # the selector detent under the thumb (CockpitDress flicks it)
		else:
			sfx.play("latch", -12.0, 0.04, 0.0, 1.35)
	if _shot_log or fx.log_on:
		LogBatch.out("FIREMODE %s ms=%d" % [mode_text(), Time.get_ticks_msec()])
	return mode_text()


## A long gun in both hands (the Type 87 Support, the AMWS-21 SUPPORT) in the player's hands.
func marksman() -> bool:
	return WeaponMeshes.two_handed(_rifle_type())


## The long gun's trigger: 0 LMB (RMB its scope), 1 RMB with a sword in the left hand, whose cut LMB is then (it did both, till
## 2026-12-15).
func long_trigger() -> int:
	return 1 if blade_out and blade_hands[0] and not blade_hands[1] else 0


## RMB is its scope now: the gun in hand (not on a sword, a knife or a holster).
func scope_ready() -> bool:
	return marksman() and model != null and model.left_on_gun() and not melee_hand(1)


func scope_held() -> bool:
	return player != null and player.input_enabled and Input.is_action_pressed("fire_r") and scope_ready()


## Stood or walking on the legs, the machine under the gun: the only way to its best group.
func steady() -> bool:
	return player != null and player.grounded and not player.boosting and player.vel.length() <= player.mv_walk * 1.25


## A long gun's cone now (a mod's own "spread": its auto cone, the single and scoped ones in the Support's proportions).
func _marksman_spread() -> float:
	if _own.has("spread"):
		return float(_own["spread"]) * _long_cone() / T87S_AUTO
	return _long_cone()


func _long_cone() -> float:
	if player.boosting or not player.grounded:
		return T87S_AUTO * T87S_AIR_K
	if fire_mode != "SEMI" or not steady():
		return T87S_AUTO
	return T87S_SCOPED if Game.zoom != null and Game.zoom.scope_on else T87S_SEMI


## What the scope reads: the metres to the aim point, -1 with nothing there.
func aim_range() -> float:
	if player == null:
		return -1.0
	var d := (player.origin() + player.basis() * Vector3(0, lerpf(15.0, 6.5, player.stance), 0)).distance_to(_aim_point)
	return d if d < T87S_REACH - 1.0 else -1.0


## Is arm gun i's trigger asking for a round this tick? `held`: its trigger is down. SEMI / BURST
## count the pulls (a trigger's down edges); AUTO is the trigger itself.
func _selector_wants(i: int, g: Dictionary, held: bool, dt: float) -> bool:
	var pulled: bool = held and not _trig_was[i]
	_trig_was[i] = held
	var fm := hand_mode(i)
	if fm == "AUTO" or not g.has("mag") or paint_mode():
		return held
	if pulled and _pull_rounds[i] <= 0:
		_pull_rounds[i] = 1 if fm == "SEMI" else BURST_N
		_pull_age[i] = 0.0
	if float(g.get("reload", 0.0)) > 0.0 or int(g["left"]) <= 0:
		_pull_rounds[i] = 0  # (a burst cut short by an empty magazine isn't owed after the reload)
	if _pull_rounds[i] > 0:
		_pull_age[i] += dt
		var first: bool = _pull_rounds[i] == (1 if fm == "SEMI" else BURST_N)
		if first and _pull_age[i] > PULL_KEEP:
			_pull_rounds[i] = 0  # (pulled while it was still cycling, long ago: dropped)
	return _pull_rounds[i] > 0


## A round left under the selector: SEMI / BURST pay it off the pull and hold the next pull back.
func _selector_fired(i: int, g: Dictionary) -> void:
	var fm := hand_mode(i)
	if fm == "AUTO" or not g.has("mag") or paint_mode():
		return
	_pull_rounds[i] -= 1
	if fm == "SEMI":
		g["cool"] = maxf(float(g["cool"]), 1.0 / SEMI_RATE * randf_range(0.97, 1.03))
	elif _pull_rounds[i] <= 0:
		g["cool"] = maxf(float(g["cool"]), BURST_GAP)


## THE PYLONS' FIRE MODES (0.7.11, TsfOs: set at the TSF OS console or in the hangar's OS tab; AUTO, the default, is as it always was). On
## the triggers SEMI / BURST count the pulls as the hand guns' selector does; on autofire there are no pulls: SEMI fires single rounds at
## SEMI_RATE while it's on its target, BURST three and a pause. The 120s fire one at a time anyway. 0 / 1 the shoulder pylons, 2 / 3 the
## extra arms (AuxPylons, by their side).
const TsfOs := preload("res://scripts/tsf_os.gd")
const PYLON_BURST_GAP := 0.4  # s between autofire's bursts
var _pyl_was := [false, false, false, false]  # each one's trigger last tick
var _pyl_rounds := PackedInt32Array([0, 0, 0, 0])  # rounds a pull still owes; on autofire, those fired of this burst
var _pyl_age := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
var _pyl_auto := [false, false, false, false]


## Is pylon gun k asking for a round this tick? `held`: its trigger is down, or autofire's on its target (auto_p).
func _pylon_wants(k: int, g: Dictionary, held: bool, auto_p: bool, dt: float) -> bool:
	var m := TsfOs.mode(k)
	var pulled: bool = held and not _pyl_was[k]
	_pyl_was[k] = held
	if auto_p != _pyl_auto[k]:
		_pyl_auto[k] = auto_p
		_pyl_rounds[k] = 0
	if m == "AUTO" or g.get("single", false):
		_pyl_rounds[k] = 0
		return held
	if auto_p:
		return held
	var n := 1 if m == "SEMI" else BURST_N
	if pulled and _pyl_rounds[k] <= 0:
		_pyl_rounds[k] = n
		_pyl_age[k] = 0.0
	if float(g.get("reload", 0.0)) > 0.0 or int(g["left"]) <= 0:
		_pyl_rounds[k] = 0
	if _pyl_rounds[k] > 0:
		_pyl_age[k] += dt
		if _pyl_rounds[k] >= n and _pyl_age[k] > PULL_KEEP:
			_pyl_rounds[k] = 0  # (pulled while it was still cycling, long ago: dropped)
	return _pyl_rounds[k] > 0


## A round left pylon gun k.
func _pylon_fired(k: int, g: Dictionary, auto_p: bool) -> void:
	var m := TsfOs.mode(k)
	if m == "AUTO" or g.get("single", false):
		return
	if m == "SEMI":
		_pyl_rounds[k] = 0
		g["cool"] = maxf(float(g["cool"]), 1.0 / SEMI_RATE * randf_range(0.97, 1.03))
		return
	_pyl_rounds[k] += 1 if auto_p else -1
	if auto_p and _pyl_rounds[k] >= BURST_N:
		_pyl_rounds[k] = 0
		g["cool"] = maxf(float(g["cool"]), PYLON_BURST_GAP * randf_range(0.9, 1.1))
	elif not auto_p and _pyl_rounds[k] <= 0:
		g["cool"] = maxf(float(g["cool"]), BURST_GAP)


var _toggle_ms := -100000  # Time.get_ticks_msec() of the last T
## An override holding the pintles SAFE and deselected ("" = none): its reason, for the HUD
## (Prologue II's paint exercise: "EXERCISE OVERRIDE"). T and 2 can't arm them while it's on.
var pintle_lock := ""
## The same for the arm guns ("" = none): Prologue II's training flight holds them SAFE from the
## load to the end, except for the paint match itself ("NO LIVE ROUNDS"). 1 can't arm them.
var arms_lock := ""
var lock_ms := -100000  # Time.get_ticks_msec() of the last T / 1 / 2 a lock refused (the HUD says why, a moment)
## Marker rounds (Prologue II, scripts/prologue.gd): each arm gun fires this many a second, the
## ball flies this fast (m/s: a visible arc, a little drop), with a pneumatic thump, no casings.
const PAINT_RATE := 2.5
const PAINT_SPEED := 170.0


static func paint_mode() -> bool:
	return Prologue.live != null and (Prologue.live.paint_on or Prologue.live.marker_only)


## 1 / 2: flip a group's guarded safety switch (the pilot's hand goes to it in the cockpit).
func toggle_safety(slot: String) -> void:
	if slot == "pintles" and pintle_lock != "":
		safe["pintles"] = true  # (an override holds them SAFE: Prologue II's exercise)
		lock_ms = Time.get_ticks_msec()
		LogBatch.out("WEAPONS 2 refused: pintles locked SAFE (%s)" % pintle_lock)
		if sfx:
			sfx.play("latch", -14.0, 0.05, 0.0, 2.2)
		return
	if slot == "arms" and arms_lock != "":
		safe["arms"] = true
		lock_ms = Time.get_ticks_msec()
		LogBatch.out("WEAPONS 1 refused: arms locked SAFE (%s)" % arms_lock)
		if sfx:
			sfx.play("latch", -14.0, 0.05, 0.0, 2.2)
		return
	safe[slot] = not safe[slot]
	if sfx:
		sfx.play("latch", -14.0, 0.05, 0.0, 1.6)


## Arms hit by BETA can lose their weapon: a destroyed arm can't fire.
func gun_ok(slot: String, i: int) -> bool:
	if player.downed or player.pinned or player.rise_t > 0.0:  # (pinned under Tank-class: the arms are held down)
		return false
	if slot == "pintles":
		return player.part_ratio("l_pintle" if i == 0 else "r_pintle") > 0.0  # (torn off its mount: nothing to fire)
	return player.part_ratio("l_arm" if i == 0 else "r_arm") > 0.0


# --- damaged pintles (PilotMech l_pintle / r_pintle) ---
# A sound mount lays its gun straight onto the reticle point. JAMMED (under PilotMech.PINTLE_JAM),
# the traverse is wrecked: the bore trails the aim at JAM_SLEW (worse the more it's hurt), only
# within JAM_ARC of where it seized, sticks dead for a moment now and then, and every round leaves
# off a fixed bias with JAM_SPREAD on top: the slugs land off the reticle. Torn off: the stalk
# sparks and buzzes (spark_buzz_loop) and that gun is gone (gun_ok).

const JAM_SLEW := Vector2(14.0, 4.0)  # deg/s the bore can follow: just jammed .. nearly torn off
const JAM_ARC := Vector2(7.0, 2.5)  # deg either side of where it seized (pitch and yaw)
const JAM_STICK_P := Vector2(0.35, 0.8)  # chance per second it sticks dead ...
const JAM_STICK_T := Vector2(0.4, 1.4)  # ... for this long (s)
const JAM_BIAS := Vector2(0.6, 1.5)  # deg: the fixed error each round leaves with
const JAM_SPREAD := 0.012  # added to the gun's spread (radians-ish, as "spread"; the 120 mm's own is 0.002)
var pintle_lag := PackedFloat32Array([0.0, 0.0])  # deg the bore trails the aim point (HUD, tests)
var _pt_ang: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]  # per pintle: bore (pitch, yaw) rad in the hull frame
var _pt_want: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]  # where a sound mount would lay it
var _pt_seize: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]  # the centre of its remaining arc
var _pt_bias: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]
var _pt_stick := PackedFloat32Array([0.0, 0.0])
var _pt_state := PackedInt32Array([0, 0])
var _pt_log_t := 0.0
var _pt_log := OS.get_cmdline_user_args().has("--pintlelog")
var _pt_aim_log := OS.get_cmdline_user_args().has("--ptaimlog")
var _flash_log := OS.get_cmdline_user_args().has("--flashlog")
var _buzz: AudioStreamPlayer  # the torn-off stalk arcing, heard in the cockpit
var _buzz_lvl := 0.0


## The pintle's muzzle for aiming (absolute): the outside model's, else a stand-in over the shoulder.
func _pintle_from(i: int) -> Vector3:
	if a10 != null:
		return a10.muzzle(i) + Game.origin  # (the A-10's rotaries)
	if model and model.is_inside_tree():
		return model.pintle_muzzle(i) + Game.origin
	return player.origin() + player.basis() * Vector3(-2.35 if i == 0 else 2.35, 14.0, -6.0)


## Tests: --pintledmg=l:35@2,r:all@4 (side:damage|all@seconds into the sortie) hurts the
## pintles; --pintlesweep[=seconds] from then deploys the pintles, swings the aim side to side
## and up and down (the hull turning after it) and fires in bursts: the jammed bore trailing.
var _pt_clock := 0.0
var _pt_tests: Array = []  # [side 0/1, damage (-1: all), at]
var _pt_sweep := -1.0


func _pintle_args() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--pintledmg="):
			for s in a.substr(12).split(","):
				var side := 0 if s.to_lower().begins_with("l") else 1
				var amt := s.get_slice(":", 1).get_slice("@", 0)
				_pt_tests.append([side, -1.0 if amt == "all" else float(amt), float(s.get_slice("@", 1)) if s.contains("@") else 1.0])
		elif a == "--pintleauto":  # (tests: PINTLE AUTO on from the start)
			_auto_test = true
		elif a.begins_with("--pintlesweep"):
			_pt_sweep = float(a.get_slice("=", 1)) if a.contains("=") else 2.0


func _pintle_tests(dt: float) -> void:
	if not player.alive or player.phase != "mech":
		return
	_pt_clock += dt
	for k in range(_pt_tests.size() - 1, -1, -1):
		var e: Array = _pt_tests[k]
		if _pt_clock >= float(e[2]):
			var pn: String = PilotMech.PINTLES[int(e[0])]
			var amt: float = float(player.parts[pn]) if float(e[1]) < 0.0 else float(e[1])
			LogBatch.out("PINTLETEST %s -%.0f at %.1f s" % [pn, amt, _pt_clock])
			player.take_damage(pn, amt, "TEST")
			_pt_tests.remove_at(k)
	if _pt_sweep >= 0.0 and _pt_clock >= _pt_sweep:
		var t := _pt_clock - _pt_sweep
		if not use_pintles:
			toggle()
		player.auto["turn"] = sin(t * 0.9) * 0.8
		player.aim_pitch = sin(t * 0.55) * 0.15
		player.auto["fire"] = fmod(t, 2.4) < 1.3 and t > 1.0


var _pt_args_read := false


var _pt_aim_seen := Vector3.INF  # (the aim point last carried, and where it sat in the hull's frame: _pintles_update)
var _pt_aim_rel := Vector3.ZERO


## Each tick: the pintles' state (damage), where each bore lies, the stalk's buzz.
func _pintles_update(dt: float) -> void:
	if not _pt_args_read:
		_pt_args_read = true
		_pintle_args()
	if not _pt_tests.is_empty() or _pt_sweep >= 0.0:
		_pintle_tests(dt)
	if os_start != "" and player.alive and player.phase == "mech" and player.input_enabled and not (guns["pintles"] as Array).is_empty():
		if os_start == "auto" and not pintle_auto:  # (once, as the pilot has the machine: TsfOs; locked, as in a lesson: left stowed)
			toggle_pintle_auto()
		elif os_start == "out" and not use_pintles and pintle_lock == "":
			toggle()
		os_start = ""
	if _auto_test and player.alive and player.phase == "mech" and not (guns["pintles"] as Array).is_empty():
		_auto_test = false
		toggle_pintle_auto()
	_auto_tick(dt)
	player.pintles_fitted = not (guns["pintles"] as Array).is_empty()
	var hb := player.basis()
	var hbi := hb.inverse()
	# (the Developer 2026-10-22, "my machine gun pintles stutter a bit whilst turning": the aim point is found every 3rd
	# tick (update), so while the hull turned each pintle's want swung with it for two ticks and snapped back on the
	# third: a 20 Hz saw in a jammed gun's offset (model.pintle_off, FpArms). Between finds the point rides with the
	# hull, as the view does.)
	if _aim_point != _pt_aim_seen:
		_pt_aim_seen = _aim_point
		_pt_aim_rel = hbi * (_aim_point - player.origin())
	var aim_pt := player.origin() + hb * _pt_aim_rel
	for i in 2:
		var st: int = player.pintle_state(i)
		if st != _pt_state[i]:
			_pintle_changed(i, _pt_state[i], st)
			_pt_state[i] = st
		var l := hbi * ((_auto_pt[i] if pintle_auto and not (_auto_tgt[i] as Dictionary).is_empty() else aim_pt) - _pintle_from(i)).normalized()
		if arm_dir[i] != Vector3.ZERO and not (pintle_auto and not (_auto_tgt[i] as Dictionary).is_empty()):
			l = hbi * (arm_point(i) - _pintle_from(i)).normalized()  # (VR, the Developer 2026-12-06: "make the pintles follow the hand aim points": each pintle on its side's hand; PINTLE AUTO still picks its own)
		var want := Vector2(asin(clampf(l.y, -1.0, 1.0)), atan2(-l.x, -l.z))
		_pt_want[i] = want
		if st != 1:
			_pt_ang[i] = want
			pintle_lag[i] = 0.0
			continue
		var sev := clampf(1.0 - player.part_ratio("l_pintle" if i == 0 else "r_pintle") / PilotMech.PINTLE_JAM, 0.0, 1.0)
		_pt_stick[i] = maxf(_pt_stick[i] - dt, 0.0)
		if _pt_stick[i] <= 0.0 and randf() < lerpf(JAM_STICK_P.x, JAM_STICK_P.y, sev) * dt:
			_pt_stick[i] = randf_range(JAM_STICK_T.x, JAM_STICK_T.y)
			if sfx and player.input_enabled and use_pintles:
				sfx.play("latch", -16.0, 0.1, 0.0, 0.6)  # the drive binding: a dull clack
		if _pt_stick[i] <= 0.0:
			var arc := deg_to_rad(lerpf(JAM_ARC.x, JAM_ARC.y, sev))
			var tgt := Vector2(clampf(want.x, _pt_seize[i].x - arc, _pt_seize[i].x + arc), clampf(want.y, _pt_seize[i].y - arc, _pt_seize[i].y + arc))
			_pt_ang[i] = _pt_ang[i].move_toward(tgt, deg_to_rad(lerpf(JAM_SLEW.x, JAM_SLEW.y, sev)) * dt)
		pintle_lag[i] = rad_to_deg((_pt_ang[i] - want).length())
	# The visible guns: the jammed one's barrel off where the sound one would lay it.
	if model:
		model.pintle_state = PilotMech.pintle_bits_of(player.parts, player.part_hp) if player.pintles_fitted else 0
		if model.tele_cue != 0:
			if sfx and player.input_enabled:  # the barrel's tubes sliding out (or in) and locking
				sfx.play("barrel_tele", -7.0 if model.tele_cue > 0 else -10.0, 0.04, 0.0, 1.0 if model.tele_cue > 0 else 1.15)
			model.tele_cue = 0
		model.quiet_stumps = true  # (the cockpit has its own buzz: _buzz)
		for i in 2:
			model.pintle_off[i] = Vector2(rad_to_deg(_pt_ang[i].x - _pt_want[i].x), rad_to_deg(_pt_ang[i].y - _pt_want[i].y)) if _pt_state[i] == 1 else Vector2.ZERO
	if fp and fp.has_method("pintle_damage"):
		fp.pintle_damage(_pt_state, model.pintle_off if model else [Vector2.ZERO, Vector2.ZERO])
	# The buzz: louder with both gone; it crackles in and out on its own (the loop's gate).
	var lost := int(_pt_state[0] == 2) + int(_pt_state[1] == 2)
	var want_lvl := 0.0 if lost == 0 or not player.alive or player.phase != "mech" else (0.75 if lost == 1 else 1.0)
	_buzz_lvl = move_toward(_buzz_lvl, want_lvl, dt * 2.0)
	if _buzz_lvl > 0.0 and _buzz == null:
		_buzz = AudioStreamPlayer.new()
		_buzz.bus = "World"
		var path := "res://audio/sfx/spark_buzz_loop.wav"
		if ResourceLoader.exists(path):
			_buzz.stream = load(path)
		add_child(_buzz)
	if _buzz:
		if _buzz_lvl <= 0.0:
			if _buzz.playing:
				_buzz.stop()
		else:
			_buzz.volume_db = -17.0 + 20.0 * log(_buzz_lvl) / log(10.0) + randf_range(-1.5, 1.5)
			_buzz.pitch_scale = 1.0 + 0.03 * sin(Time.get_ticks_msec() * 0.0013)
			if not _buzz.playing and _buzz.stream:
				_buzz.play()
	if _pt_log:
		_pt_log_t -= dt
		if _pt_log_t <= 0.0:
			_pt_log_t = 0.5
			LogBatch.out("PINTLE L %s %.0f/60 lag %.1f deg  R %s %.0f/60 lag %.1f deg  buzz %.2f  model %s" % [["ok", "JAMMED", "LOST", "-"][_pt_state[0]], player.parts["l_pintle"], pintle_lag[0],
				["ok", "JAMMED", "LOST", "-"][_pt_state[1]], player.parts["r_pintle"], pintle_lag[1], _buzz_lvl, model.pintle_debug() if model else "-"])


## A pintle got worse (or was repaired): the jam's seizing clunk, the tear as it rips away.
func _pintle_changed(i: int, was: int, now: int) -> void:
	var side := "L" if i == 0 else "R"
	if now == 1:
		_pt_seize[i] = _pt_want[i]  # it seizes about where it was laid
		_pt_ang[i] = _pt_want[i]
		var b := deg_to_rad(randf_range(JAM_BIAS.x, JAM_BIAS.y))
		var a := randf() * TAU
		_pt_bias[i] = Vector2(cos(a), sin(a)) * b
		if sfx:
			sfx.play("metal_twist", -8.0, 0.08, 0.0, 1.3)
		if cockpit:
			cockpit.jolt(0.25)
		LogBatch.out("PINTLE %s: JAMMED" % side)
	elif now == 2 and was >= 0:
		if sfx:
			sfx.play("hull_tear", -2.0, 0.06, 0.0, 1.15)  # the mount tearing out
			sfx.play("metal_twist", -4.0, 0.08, 0.0, 0.85)
		if cockpit:
			cockpit.jolt(0.7)
		LogBatch.out("PINTLE %s: LOST (torn off)" % side)


## The jammed pintle's bore (absolute direction), or the plain aim if it's sound.
func pintle_bore_dir(i: int) -> Vector3:
	var a: Vector2 = _pt_ang[i]
	return player.basis() * (Basis.from_euler(Vector3(a.x, a.y, 0.0)) * Vector3.FORWARD)


## Where pintle i's rounds are going now (absolute), for the HUD's pip: on the reticle point
## when sound, off it when jammed.
func pintle_impact_point(i: int) -> Vector3:
	var from := _pintle_from(i)
	var dir := pintle_bore_dir(i) if _pt_state[i] == 1 else _on_bore(i, (_aim_point - from).normalized())
	return from + dir * from.distance_to(_aim_point)


## The F-4's gun arms (MechV3.build_jian): a round leaves along the barrel as drawn, never more than PYL_OFF_BORE off it (the
## Developer 2026-11-15: "so bullets dont come out the barrels sideways"): with the aim past the gun's arc (MechV3.JIAN_AIM) the
## rounds go where it points, not to the reticle. Other machines' pylons as before.
const PYL_OFF_BORE := deg_to_rad(3.0)
func _on_bore(i: int, aim: Vector3) -> Vector3:
	if model == null or not model.is_inside_tree() or not MechV3.jian(model) or not model.style_state.has("v3_t87"):
		return aim
	if model.lean_comp != Basis.IDENTITY:
		# (JUMP MODE STYLE FOREFRONT: the drawn machine leans into its push and can carry the pylons past their arc; the barrels are laid
		# on the aim through the unleaned frame (MechV3.pose_t87), and the rounds go to the reticle, never held to a barrel the lean
		# threw off: the Developer 2026-11-16, "pintles firing down or weird angles", "going back with S kicks my pylons way up in the
		# sky aim wise", "they seem to change aim with movement keying")
		return aim
	var bore := model.pintle_bore(i)
	var off := aim.angle_to(bore)
	if off > PYL_OFF_BORE and "--pylaimlog" in OS.get_cmdline_user_args():
		LogBatch.out("PYLBORE %d the aim %.1f deg off the barrel: the round along it, %.1f off" % [i, rad_to_deg(off), rad_to_deg(PYL_OFF_BORE)])
	return aim if off <= PYL_OFF_BORE else bore.slerp(aim, PYL_OFF_BORE / off).normalized()


# --- PINTLE AUTO (3; the Developer 2026-11-17: "an auto fire system for the pintles, where they deploy and begin tracking and
# shooting at nearby threats, prioritising based on threat e.g. laser class highest, grapplers, then tanks, destroyers if they have
# a flanking shot") ---
# On, the gun pylons deploy and each picks its own target every AUTO_SCAN s: the highest AUTO_SCORE in its range (nearer
# scores more; a Laser-class irradiating you and anything closing inside AUTO_CLOSE score more again), one it can bear on from
# its own layout or somewhere along overhead -> SIDE -> REAR (MechV3.auto_slot_for, the Developer's Pose Lab saves), with a
# clear line. A Destroyer-class only from its flank or rear (AUTO_FLANK off its nose): its front plate stops 36 mm. A target
# held keeps it unless another scores AUTO_KEEP times more. The two guns split over two targets unless the best is a
# Laser-class. Hard, never a power fantasy: AUTO_REACT s to settle on a new target, the bore slews at AUTO_SLEW, the rounds
# open AUTO_SPREAD wider than laid by hand, and they come from the same pylon ammo. The F-4's forward-layout arms work from the
# overhead layout while it's on (MechV3.auto_home: the cockpit shows them there, FpArms). The triggers don't fire the pintles while
# it's on; T (or 3 again) hands them back. PintleCam shows what it's on (bottom left). Other players see the lay and the arm
# swung round (auto_net, NET_PROTOCOL 95) and the rounds (Net.send_shot). Players only: the AI doesn't run it.
const AUTO_SCAN := 0.25
## (every class since 0.8.1, the Developer 2026-12-31: "pintle gun autopilot needs to be updated to attack all beta types / special beta":
## the Soldier-class last of all; the big ones, which aren't the swarm's, through auto_bigs)
const AUTO_SCORE := {"laser": 100.0, "heavy_laser": 95.0, "reaver": 80.0, "grappler": 60.0, "big": 45.0, "fort": 40.0, "tank": 30.0, "destroyer": 20.0, "warrior": 8.0}
const AUTO_RANGE := {"laser": 1500.0, "heavy_laser": 1200.0, "reaver": 700.0, "grappler": 700.0, "big": 700.0, "fort": 600.0, "tank": 600.0, "destroyer": 700.0, "warrior": 300.0}  # m
const AUTO_CLOSE := 200.0  # m: a Grappler / Tank-class this near and closing on you scores AUTO_CLOSE_BONUS more
const AUTO_CLOSE_BONUS := 30.0
const AUTO_CHARGE_BONUS := 100.0  # the Laser-class irradiating you
const AUTO_FLANK := 60.0  # deg off a Destroyer-class's nose you must be for it to be worth a round
const AUTO_KEEP := 1.5
const AUTO_SPLIT := 0.5  # the second gun takes another target if it scores at least this of the best
const AUTO_REACT := 0.4  # s from a new target to the first round (the lay a long way off it: AUTO_REACT_FULL)
const AUTO_REACT_FULL := 45.0  # deg: a new target nearer the lay than this settles sooner, down to AUTO_REACT_MIN of AUTO_REACT
const AUTO_REACT_MIN := 0.3
const AUTO_REACT_WALK := 6.0  # deg: the next target this near the lay, no settle at all: the burst walks on to it
const AUTO_AHEAD := 0.5  # at speed (AUTO_AHEAD_V), what's ahead scores up to this much more and what's falling behind this much less
const AUTO_AHEAD_V := Vector2(20.0, 100.0)  # m/s: from no lean ahead to the full AUTO_AHEAD
const AUTO_SLEW := 120.0  # deg/s the lay follows its target (90 lost the next target along at speed: 2026-11-17)
const AUTO_ON := 2.0  # deg: the barrel this near its target fires
# (the Developer 2026-11-17: "they also jump around targets a lot, making their camera feed also jump around" / "maybe a bit of
# suppressive fire as well, just spray n pray")
const AUTO_GRACE := 0.6  # s a held target can be out of reach or sight before the gun gives it up (a ridge, the arm's reach)
const AUTO_SPRAY := 8.0  # deg: the barrel this near fires on as it walks on to its target (settling or slewing), rounds thrown wide
var _auto_lost := PackedFloat32Array([0.0, 0.0])  # s the held target hasn't borne
var _cam_gun := 0  # (PintleCam: the gun whose target it's on, kept till that one's gone)
const AUTO_SPREAD := 0.004
const AUTO_LOS_TRIES := 6  # line checks a scan at most (the best first)
var pintle_auto := false
var _auto_deployed := false  # (PINTLE AUTO put the pylons out itself: they go back in when it's turned off)
var _auto_tgt: Array = [{}, {}]
var _auto_slot := PackedFloat32Array([-1.0, -1.0])  # (MechV3.auto_slot_for)
var _auto_pt: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]  # absolute aim point
var _auto_dir: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]  # the lay (world direction), slewing
var _auto_react := PackedFloat32Array([0.0, 0.0])
var _auto_fire := [false, false]
var _auto_scan_t := 0.0
var _auto_log := "--pintleautolog" in OS.get_cmdline_user_args()
var _auto_test := false
var os_start := ""  # (TsfOs: the pylons as a sortie starts, "out" / "auto")
var _auto_why := ["", ""]  # (tests, --pintleautolog: why each gun held its fire this tick)
var _auto_tally := PackedInt32Array([0, 0])  # (tests: rounds PINTLE AUTO fired, rounds of yours that landed)
var _auto_holds := {}  # (tests: gun ticks with a target, by what it did: fire, or why it held)
## PYLON FCS (PylonFcs, 0.7.10): each shoulder pylon's auto fire control profile ([left, right]; the machine's "pylon_fcs", else
## "standard": exactly the AUTO_* numbers above, which stay the game's own and the A-10's rotaries').
var _fcs: Array = []
var _fcs_for: Object = null


func fcs(i: int) -> Dictionary:
	if _fcs.is_empty() or _fcs_for != model:
		_fcs_for = model
		_fcs = PylonFcs.of_machine(String(model.style) if model else "", String(model.custom) if model else "")
	return _fcs[clampi(i, 0, 1)]


## The shoulder pair's scan: the quicker of their two.
func _scan_s() -> float:
	return minf(float(fcs(0)["scan_s"]), float(fcs(1)["scan_s"]))


## 3: PINTLE AUTO on / off. On deploys the gun pintles; off leaves them out, on the triggers again.
## THE EXTRA PYLON ARMS' mode, AUTO <-> FORWARD (the EXTRA PYLONS key); false with no extra arms (a dry click).
func toggle_aux_mode() -> bool:
	if aux == null:
		if sfx:
			sfx.play("latch", -14.0, 0.05, 0.0, 2.2)
		return false
	aux_mode = "fwd" if aux_mode == "auto" else "auto"
	if AuxPylons._log:
		LogBatch.out("AUX MODE %s" % aux_mode.to_upper())
	return true


func toggle_pintle_auto() -> void:
	if not pintle_auto and (pintle_lock != "" or (guns["pintles"] as Array).is_empty()):  # (the A-10's rotaries too: A10Guns.auto_tick, list item 52)
		if sfx:
			sfx.play("latch", -14.0, 0.05, 0.0, 2.2)  # (locked out, or nothing on the pylons to run)
		return
	pintle_auto = not pintle_auto
	if pintle_auto:
		_auto_deployed = not use_pintles  # (they were stowed: PINTLE AUTO deploys them, and stows them again when it's off)
		if not use_pintles:
			toggle()
	if not pintle_auto:
		_auto_clear()
		if _auto_deployed and use_pintles:
			toggle()  # (back as they were before PINTLE AUTO: the Developer 2026-11-19, "if retracted, they should return there")
		_auto_deployed = false
	_sync_pintle_barrel()
	LogBatch.out("PINTLE AUTO %s (pylons %s)" % ["ON" if pintle_auto else "OFF", "out" if use_pintles else "stowed"])


func _auto_clear() -> void:
	for i in 2:
		_auto_tgt[i] = {}
		_auto_slot[i] = MechV3.AUTO_HOME
		_auto_fire[i] = false
		_auto_big[i] = false
		_auto_dir[i] = Vector3.ZERO
		_auto_lost[i] = 0.0
		if a10 != null:
			a10.auto_pt[i] = Vector3.INF
		if model:
			model.pyl_auto_dir[i] = Vector3.ZERO
			model.pyl_slot[i] = MechV3.AUTO_HOME


## PintleCam: the target to show: one gun's, kept on it till that gun's is gone (it flicked between the two guns' by which was
## firing that tick), then the other's.
func auto_cam_target() -> Dictionary:
	if not pintle_auto:
		return {}
	if (_auto_tgt[_cam_gun] as Dictionary).is_empty() and not (_auto_tgt[1 - _cam_gun] as Dictionary).is_empty():
		_cam_gun = 1 - _cam_gun
	return _auto_tgt[_cam_gun]


func auto_firing(i: int) -> bool:
	return pintle_auto and bool(_auto_fire[i])


## NET_PROTOCOL 95 (PilotMech.pack_state): the PINTLE AUTO lays and layouts, so other players see each arm swung round and its gun
## laid on what it's shooting. AUTO_NET values, each a whole number a half float holds exactly (Net.send_state sends halves, exact
## to 2048): per gun its world yaw in quarter degrees (1..1440; 0: none, the guns on the machine's aim as ever) and pitch in degrees
## (0..180), then both layouts in one (each 0 its own, else 1 + u along MechV3.JIAN_CHAIN in JIAN_U_STEPs).
const AUTO_NET := 5
const AUTO_NET_U := 32  # (JIAN_CHAIN's u steps: 4 / JIAN_U_STEP)
func auto_net() -> PackedFloat32Array:
	var o := PackedFloat32Array([0.0, 0.0, 0.0, 0.0, 0.0])
	if not pintle_auto:
		return o
	var ss := 0
	for i in 2:
		var d := _auto_dir[i]
		if d != Vector3.ZERO:
			o[i * 2] = float(1 + posmod(roundi(rad_to_deg(atan2(-d.x, -d.z)) * 4.0), 1440))
			o[i * 2 + 1] = float(clampi(roundi(rad_to_deg(asin(clampf(d.y, -1.0, 1.0)))) + 90, 0, 180))
		var sl: float = model.pyl_slot[i] if model else MechV3.AUTO_HOME  # (where the arm's to be, with or without a target: overhead waiting)
		var s := 0 if sl < 0.0 else 1 + clampi(roundi(sl / MechV3.JIAN_U_STEP), 0, AUTO_NET_U)
		ss = ss * (AUTO_NET_U + 2) + s
	o[4] = float(ss)
	return o


## RemotePilot: gun i's [world direction (ZERO: none), layout] from auto_net's values at `at` (untrusted: bounded, NET_RULES 2).
static func auto_decode(data: PackedFloat32Array, at: int, i: int) -> Array:
	var ss := clampi(roundi(data[at + 4]) if is_finite(data[at + 4]) else 0, 0, (AUTO_NET_U + 2) * (AUTO_NET_U + 2) - 1)
	var s := ss / (AUTO_NET_U + 2) if i == 0 else ss % (AUTO_NET_U + 2)
	var slot := MechV3.AUTO_HOME if s == 0 else float(s - 1) * MechV3.JIAN_U_STEP
	var y := roundi(data[at + i * 2]) if is_finite(data[at + i * 2]) else 0
	if y < 1 or y > 1440:
		return [Vector3.ZERO, slot]
	var p := clampi(roundi(data[at + i * 2 + 1]) if is_finite(data[at + i * 2 + 1]) else 90, 0, 180)
	var yaw := deg_to_rad(float(y - 1) * 0.25)
	var pit := deg_to_rad(float(p) - 90.0)
	return [Vector3(-sin(yaw) * cos(pit), sin(pit), -cos(yaw) * cos(pit)), slot]


## What the pylons' AUTO weighs (the shoulder pair, the extra arms, the A-10's rotaries): the BETA broken off round about, the
## Laser-class, and inside a Hive the tunnels' own within TUN_SCAN_R (they aren't the surface swarm's: Hive review 2026-12-26,
## the pylons sat still with ten biting the legs).
const TUN_SCAN_R := 600.0
static func scan_lists(me: Vector3) -> Array:
	var l: Array = [Game.swarm._active, Game.swarm.lasers, auto_bigs(me)]
	if TunnelSwarm.live != null:
		l.append(TunnelSwarm.live.targets(me, TUN_SCAN_R))
	return l


## The big ones as AUTO's marks: every Heavy Laser-class, Fort-class (the Fort-Laser too), Reaver and mod's big BETA up and alive, each a
## record like a BETA's (Swarm's accessors read its own keys), kept on the creature for its life: "auto" is it, "pos" the point to shoot
## at (big_at). Not MissileLock's record: a missile goes for another knee than the guns.
static func auto_bigs(me: Vector3) -> Array:
	var out: Array = []
	for hl in HeavyLaser.all:
		_auto_big_add(out, hl, "heavy_laser", me)
	for f in FortClass.all:
		_auto_big_add(out, f, "fort", me)
	for r in Reaver.all:
		_auto_big_add(out, r, "reaver", me)
	if not BigCreature.all.is_empty() or not AlphaTank.all.is_empty():
		for b in BigCreature.marks():
			_auto_big_add(out, b, "big", me)
	return out


static func _auto_big_add(out: Array, who, kind: String, me: Vector3) -> void:
	if not is_instance_valid(who):
		return
	if not who.has_meta("auto_rec"):
		who.set_meta("auto_rec", {"kind": kind, "alive": true, "pos": Vector3.ZERO, "yaw": 0.0, "auto": who, "knee": -1})
	var c: Dictionary = who.get_meta("auto_rec")
	if kind == "fort" and who.pos.distance_to(me) < float(PylonFcs.RANGE_MAX):
		c["knee"] = _auto_knee(who, int(c["knee"]), me + Vector3(0, 14, 0))
	big_at(c, me + Vector3(0, 14, 0))
	if c["alive"]:
		out.append(c)


## A big one's record brought up to date: is it still there, and where to shoot it from `eye`: a Heavy Laser-class's eye, a
## Fort-class's knee (its body once it's down), a mod's one's softest part.
static func big_at(c: Dictionary, eye: Vector3) -> Vector3:
	var b = c["auto"]
	if not is_instance_valid(b):
		c["alive"] = false
		return c["pos"]
	match String(c["kind"]):
		"heavy_laser":
			c["alive"] = b.state != "dead"
			c["pos"] = b.eye_world()
		"fort":
			c["alive"] = not b.dead and not b.submerged
			var k := int(c["knee"])
			c["pos"] = b.body_at() if b.down or k < 0 or b.severed & (1 << k) else b.knee_at(k)
		"reaver":
			c["alive"] = not b.dead and not b.show_off
			c["pos"] = b.centre()
		_:
			c["alive"] = BigCreature.markable(b)
			if c["alive"]:
				c["pos"] = BigCreature.soft_at(b, eye)
	return c["pos"]


## The knee the guns go for: the one they're on while it's there and in plain view, else the nearest in view, on the side with the most
## gone first (as the AI wing picks: Wingman._fort_pick). -1: none in view, its body.
static func _auto_knee(f: FortClass, was: int, eye: Vector3) -> int:
	if f.down:
		return -1
	if was >= 0 and _knee_seen(f, was, eye):
		return was
	var best := -1
	var bs := INF
	for k in 8:
		var s := f.knee_at(k).distance_to(eye) - 60.0 * f._n_severed(-1 if k < 4 else 1)
		if s < bs and _knee_seen(f, k, eye):
			bs = s
			best = k
	return best


static func _knee_seen(f: FortClass, k: int, eye: Vector3) -> bool:
	if f.severed & (1 << k):
		return false
	var kp := f.knee_at(k)
	var h := FortClass.trace_all(eye, kp + (kp - eye).normalized() * 3.0)
	return h.size() > 2 and h[2] == f and int((h[0] as Dictionary).get("knee", -1)) == k


static func _auto_aim_pt(c: Dictionary) -> Vector3:
	if c.has("auto"):
		return big_at(c, Game.player.pos + Vector3(0, 14, 0) if Game.player != null else Swarm.bpos(c))
	if c.has("tun"):  # (a tunnels' BETA: its record is brought up to date here, and says its middle)
		if TunnelSwarm.live != null:
			TunnelSwarm.live.refresh(c)
		return c["pos"]
	var k := String(Swarm.bkind(c))
	var h := float((Swarm.KINDS.get(k, {}) as Dictionary).get("h", 3.0))
	return Swarm.bpos(c) + Vector3(0, h * 0.5, 0)


## What a homing round off a pylon goes for: the gun's mark; a big one's as the missiles hold it (MissileLock.big_rec), the Reaver, which
## they can't lock, where it is now.
static func _auto_shot(c: Dictionary) -> Array:
	if not c.has("auto"):
		return [c, Vector3.INF]
	if String(c["kind"]) == "reaver" or not is_instance_valid(c["auto"]):
		return [{}, c["pos"]]
	return [MissileLock.big_rec(c["auto"], c["kind"]), Vector3.INF]


## A creature's PINTLE AUTO score from `me` (0: not a target), on FCS profile p (PylonFcs.score: the rule as it was, its numbers
## the profile's; {}: the left pylon's).
func _auto_score(c: Dictionary, me: Vector3, p: Dictionary = {}) -> float:
	return PylonFcs.score(fcs(0) if p.is_empty() else p, c, me, player.vel)


## Every AUTO_SCAN s: each gun's target. Each tick: the lay slews to it, the arm swings to its layout, and it fires once settled
## and on (the trigger loop in update reads _auto_fire).
func _auto_tick(dt: float) -> void:
	if not pintle_auto:
		return
	if model == null or not model.is_inside_tree() or Game.swarm == null or not player.alive or player.phase != "mech" or player.downed:
		for i in 2:
			_auto_fire[i] = false
		return
	if not use_pintles:  # (stowed by hand: PINTLE AUTO off with them)
		pintle_auto = false
		_auto_deployed = false
		_auto_clear()
		_sync_pintle_barrel()
		return
	if a10 != null:
		a10.auto_tick(dt)  # (the A-10's rotaries: each its own mark ahead or swung behind, the AI A-10's arcs, list item 52)
		return
	var me := player.origin()
	_auto_scan_t -= dt
	# (a target just killed: the next one picked now, not at the next scan, the arm left where it is meanwhile (it had set off home
	# and back): the Developer 2026-11-17, "do they fire semi auto": 3-6 round bursts with up to a second between them, each one a
	# Tank-class down, read as single shots)
	for i in 2:
		var held: Dictionary = _auto_tgt[i]
		if not held.is_empty() and not Swarm.balive_or(held, false):
			_auto_scan_t = 0.0
	if _auto_scan_t <= 0.0:
		_auto_scan_t = _scan_s()
		_auto_scan(me)
	for i in 2:
		var c: Dictionary = _auto_tgt[i]
		_auto_fire[i] = false
		_auto_barrel(i, c if not c.is_empty() and Swarm.balive_or(c, false) else {}, dt)
		if c.is_empty() or not Swarm.balive_or(c, false) or not TsfOs.allows(i, c, me):  # (TsfOs: told to leave it, it stops there and then)
			_auto_tgt[i] = {}
			_auto_dir[i] = Vector3.ZERO
			model.pyl_auto_dir[i] = Vector3.ZERO
			model.pyl_slot[i] = MechV3.auto_home(model, i)  # (waiting overhead)
			continue
		_auto_pt[i] = _auto_aim_pt(c)
		var from := _pintle_from(i)
		var want := (_auto_pt[i] - from).normalized()
		if _auto_dir[i] == Vector3.ZERO:
			_auto_dir[i] = model.pintle_bore(i)
		var ang := _auto_dir[i].angle_to(want)
		var step := deg_to_rad(float(fcs(i)["slew_deg_s"])) * dt
		_auto_dir[i] = want if ang <= step else _auto_dir[i].slerp(want, step / ang).normalized()
		model.pyl_auto_dir[i] = _auto_dir[i]
		model.pyl_slot[i] = _auto_slot[i]
		_auto_react[i] = maxf(_auto_react[i] - dt, 0.0)
		# (the Developer 2026-11-17: "the pintles couldnt really fire at jump mode flight speeds": passing at speed, each target runs
		# round from ahead to the side and behind, and the arm went along its row after it; waiting for it to stop at its layout,
		# the gun held for most of the pass. The barrel on it is the test: it fires as the arm goes along the row (a gun's lay
		# follows it there), not only once it's stopped; never while it's swinging out of a layout or back in, laid level)
		var k := model.pyl_slot_k[i]
		var off := rad_to_deg(model.pintle_bore(i).angle_to(want))
		var spray := off <= float(fcs(i)["fire_deg"])  # (spray n pray: walking on to it, it fires on; settled, it's on it; PYLON FCS: the gun's profile)
		if _auto_react[i] > 0.0 or (k > 0.0 and k < 1.0) or not gun_ok("pintles", i):
			_auto_hold(i, "react" if _auto_react[i] > 0.0 else ("swing" if k > 0.0 and k < 1.0 else "gun"))
			continue
		if not spray:
			if _auto_log:
				_auto_hold(i, "off: slewing" if rad_to_deg(_auto_dir[i].angle_to(want)) > AUTO_ON * 0.5 else ("off: arm moving" if absf(model.pyl_slot_u[i] - maxf(_auto_slot[i], 0.0)) > 0.01 else "off: arc"))
			continue
		if int(iff_scan(from, model.pintle_bore(i), from.distance_to(_auto_pt[i]), player)[0]) == IFF_HOLD:
			_auto_hold(i, "iff")
			continue  # (a friendly in its line)
		_auto_hold(i, "fire" if off <= AUTO_ON else "spray")
		_auto_fire[i] = true


func _auto_hold(i: int, why: String) -> void:
	if _auto_log:
		_auto_why[i] = why
		_auto_holds[why] = int(_auto_holds.get(why, 0)) + 1


func _auto_scan(me: Vector3) -> void:
	var cands: Array = []  # [score, creature]
	for lst in Weapons.scan_lists(me):
		for c: Dictionary in lst:
			if not is_same(lst, Game.swarm.lasers) and not c.has("tun") and String(Swarm.bkind_or(c, "")) == "laser":
				continue  # (the Laser-class from their own list, once)
			var w0 := TsfOs.weigh(0, c, me)
			var w1 := TsfOs.weigh(1, c, me)
			var s0 := _auto_score(c, me, fcs(0)) * w0 if w0 > 0.0 else 0.0  # (PYLON FCS: each gun weighs it on its own profile; TsfOs: the range and targets it's told to keep to, and what goes first)
			var s1 := _auto_score(c, me, fcs(1)) * w1 if w1 > 0.0 else 0.0
			if s0 > 0.0 or s1 > 0.0:
				cands.append([maxf(s0, s1), c, s0, s1])
	cands.sort_custom(func(a, b): return float(a[0]) > float(b[0]))
	cands = TsfOs.fair(cands, 0, func(e, g): return e[2 + g])
	if _auto_log and Engine.get_process_frames() % 60 < 16:  # (tests: what it weighs, about once a second)
		var txt := ""
		for e in cands.slice(0, 6):
			var pt := _auto_aim_pt(e[1])
			txt += "  %s %.0f m %.0f [%.2f/%.2f]" % [String(Swarm.bkind(e[1])), Swarm.bpos(e[1]).distance_to(me), float(e[0]),
				MechV3.auto_slot_for(model, 0, (pt - _pintle_from(0)).normalized()), MechV3.auto_slot_for(model, 1, (pt - _pintle_from(1)).normalized())]
		var mbi := (model.global_basis.orthonormalized() * model.lean_comp.inverse()).inverse()
		for si in 2:
			for sl in [0.0, 1.0, 2.0, 3.0, 4.0]:
				var bl := mbi * MechV3.jian_slot_dir(model, si, sl)
				txt += "  [%s u%.2f bore yaw %.0f pitch %.0f]" % ["LR"[si], sl, rad_to_deg(atan2(-bl.x, -bl.z)), rad_to_deg(asin(clampf(bl.y, -1.0, 1.0)))]
		# (the wire, as Net.send_state sends it, halves: what other players get back against what's here)
		var nv := auto_net()
		var hb := PackedByteArray()
		hb.resize(AUTO_NET * 2)
		for k in AUTO_NET:
			hb.encode_half(k * 2, nv[k])
		var nd := PackedFloat32Array()
		for k in AUTO_NET:
			nd.append(hb.decode_half(k * 2))
		for si in 2:
			var r: Array = auto_decode(nd, 0, si)
			txt += "  [NET %s off %.2f deg slot %.3f/%.3f]" % ["LR"[si], rad_to_deg((r[0] as Vector3).angle_to(_auto_dir[si])) if _auto_dir[si] != Vector3.ZERO and r[0] != Vector3.ZERO else -1.0, float(r[1]), _auto_slot[si]]
		LogBatch.out("PINTLE AUTO SCAN %d (active %d, lasers %d):%s  firing %s %s  u %.2f/%.2f k %.2f/%.2f  speed %.0f km/h alt %.0f m  why [%s] [%s]  rounds fired/landed %s  gun ticks %s" % [cands.size(), Game.swarm._active.size(), Game.swarm.lasers.size(), txt, _auto_fire[0], _auto_fire[1], model.pyl_slot_u[0], model.pyl_slot_u[1], model.pyl_slot_k[0], model.pyl_slot_k[1], player.vel.length() * 3.6, me.y - Terrain.ground_top(me.x, me.z), _auto_why[0], _auto_why[1], str(_auto_tally), str(_auto_holds)])
	var tries := 0
	var picks: Array = [[], []]  # per gun: [score, creature, slot] it can bear on, best first (clear lines only)
	for e in cands.slice(0, 16):  # (the best 16 weighed for a bearing: each a search along the arm's row)
		if tries >= maxi(int(fcs(0)["los_tries"]), int(fcs(1)["los_tries"])) or (picks[0].size() >= 2 and picks[1].size() >= 2):
			break
		var c: Dictionary = e[1]
		var pt := _auto_aim_pt(c)
		var any := false
		var slots := [MechV3.AUTO_NONE, MechV3.AUTO_NONE]
		for i in 2:
			if not gun_ok("pintles", i) or float(e[2 + i]) <= 0.0:
				continue
			slots[i] = MechV3.auto_slot_for(model, i, (pt - _pintle_from(i)).normalized(), _auto_slot[i])
			any = any or slots[i] != MechV3.AUTO_NONE
		if not any:
			continue
		tries += 1
		if not Wingman.los_exact(me + player.basis() * Vector3(0, 14.0, 0), pt):
			continue
		for i in 2:
			if slots[i] != MechV3.AUTO_NONE and _auto_wall_clear(i, pt) and not _auto_lost_in_screen(i, c):
				picks[i].append([float(e[2 + i]), c, slots[i]])
	TsfOs.sort_picks(picks)
	var chosen: Array = [null, null]
	for i in 2:
		var held: Dictionary = _auto_tgt[i]
		var live := not held.is_empty() and bool(Swarm.balive_or(held, false))
		var hp: Array = []  # (the held one, if it still bears: weighed on its own, not only if it made the few above)
		if live:
			for p in picks[i]:
				if is_same(p[1], held):
					hp = p
					break
			if hp.is_empty():
				hp = _auto_bears(i, held, me)
			_auto_lost[i] = 0.0 if not hp.is_empty() else _auto_lost[i] + _scan_s()
		var grace := live and hp.is_empty() and _auto_lost[i] < float(fcs(i)["grace_s"])  # (out of reach a moment: kept, not fired on)
		if (picks[i] as Array).is_empty():
			if not hp.is_empty():
				chosen[i] = hp
			elif grace:
				chosen[i] = [0.0, held, _auto_slot[i]]
			continue
		var best: Array = picks[i][0]
		if not hp.is_empty():  # (keep what it's on unless another is clearly worse to leave alone)
			if float(hp[0]) * float(fcs(i)["keep"]) >= float(best[0]):
				best = hp
		elif grace:
			best = [0.0, held, _auto_slot[i]]
		elif not held.is_empty() and not live and _auto_dir[i] != Vector3.ZERO:
			# (just killed: of those worth it, the one nearest where the gun points, so the burst walks along the group)
			var ba := INF
			for p in picks[i]:
				if float(p[0]) * float(fcs(i)["keep"]) < float(picks[i][0][0]):
					continue
				var a := _auto_dir[i].angle_to((_auto_aim_pt(p[1]) - _pintle_from(i)).normalized())
				if a < ba:
					ba = a
					best = p
		chosen[i] = best
	# (both on the same one: the second takes the next if it's worth it, unless that one is a Laser-class)
	if chosen[0] != null and chosen[1] != null and is_same(chosen[0][1], chosen[1][1]) and String(Swarm.bkind(chosen[0][1])) != "laser":
		for p in picks[1]:
			if not is_same(p[1], chosen[0][1]) and float(p[0]) >= float(chosen[0][0]) * float(fcs(1)["split"]):
				chosen[1] = p
				break
	for i in 2:
		var was: Dictionary = _auto_tgt[i]
		if chosen[i] == null:
			_auto_tgt[i] = {}
			_auto_slot[i] = MechV3.AUTO_HOME
			continue
		if not is_same(was, chosen[i][1]):
			var lay := _auto_dir[i] if _auto_dir[i] != Vector3.ZERO else model.pintle_bore(i)
			var turn := rad_to_deg(lay.angle_to((_auto_aim_pt(chosen[i][1]) - _pintle_from(i)).normalized()))
			_auto_react[i] = PylonFcs.settle(fcs(i), turn, not was.is_empty())  # (the next one along, near the lay: sooner; PYLON FCS: the gun's profile)
			if _auto_log:
				LogBatch.out("PINTLE AUTO %s: %s at %.0f m score %.0f layout %s, settles %.2f s (from %s)" % ["LR"[i], String(Swarm.bkind(chosen[i][1])), Swarm.bpos(chosen[i][1]).distance_to(me), float(chosen[i][0]), ("u %.2f" % float(chosen[i][2])) if float(chosen[i][2]) >= 0.0 else "own", _auto_react[i], "dead" if not was.is_empty() and not Swarm.balive_or(was, false) else ("none" if was.is_empty() else "switch")])
		_auto_tgt[i] = chosen[i][1]
		_auto_slot[i] = chosen[i][2]


## Can gun i bear on creature c now ([score, c, slot]; [] if not): the held target weighed on its own.
func _auto_bears(i: int, c: Dictionary, me: Vector3) -> Array:
	if not gun_ok("pintles", i):
		return []
	var k := TsfOs.weigh(i, c, me)
	var s := _auto_score(c, me, fcs(i)) * k if k > 0.0 else 0.0
	if s <= 0.0:
		return []
	var pt := _auto_aim_pt(c)
	var sl := MechV3.auto_slot_for(model, i, (pt - _pintle_from(i)).normalized(), _auto_slot[i])
	if sl == MechV3.AUTO_NONE or not Wingman.los_exact(me + player.basis() * Vector3(0, 14.0, 0), pt) or not _auto_wall_clear(i, pt) or _auto_lost_in_screen(i, c):
		return []
	return [s, c, sl]


## A Laser-class only its formation's mass screens from gun i: every round at it is taken by THE SCREEN (LaserNet.screened)
## and, with no broken-off body there to take it (Swarm.screen_body), it's gone into the mass, no hit anywhere. Not a
## target for PINTLE AUTO, which would empty its magazine into it (NDIV-2T). Screened by broken-off BETA, another
## Laser-class among them, it still is: its rounds go into the screen and thin it.
func _auto_lost_in_screen(i: int, c: Dictionary) -> bool:
	if c.has("tun"):
		return false  # (no formation down there)
	if String(Swarm.bkind(c)) != "laser" or Game.lasers == null:
		return false
	var from := _pintle_from(i)
	return (Game.lasers as LaserNet).screened(c, from) and Game.swarm.screen_body(c, from).is_empty()


## THE SEAWALL's concrete between gun i and pt (the Developer's playtest 2026-12-05 #8, "pylon auto aim feature (3) seems to aim through
## the wall or try to": los_exact sees the ground and the buildings, not the wall; the rounds stop on it, SeawallSite.round_life).
func _auto_wall_clear(i: int, pt: Vector3) -> bool:
	return SeawallSite.current == null or wall_clear(_pintle_from(i), pt)


## The same for any gun's muzzle: the concrete exactly, as the rounds meet it (2026-12-24: blocks() let a line over its top at the
## land face through its sea face), the last 6 m let off as los_exact's (a BETA up against the face).
static func wall_clear(from: Vector3, pt: Vector3) -> bool:
	if SeawallSite.current == null:
		return true
	var t: float = SeawallSite.current.cut(from, pt)
	return t < 0.0 or from.distance_to(pt) * (1.0 - t) < 6.0


## Pintle states as bits (PilotMech.pintle_bits_of) for the HUD's redraw key.
func pintle_bits() -> int:
	return _pt_state[0] | (_pt_state[1] << 2) if player and player.pintles_fitted else 0


## The chase camera (main.gd; F3 rear / F4 high): live, the guns aim along the ray through its reticle.
var view_cam: Camera3D


## A third-person view is live (the HUD's reticle is drawn through the chase camera: Hud._reticle).
func chase_aim() -> bool:
	return view_cam != null and view_cam.current and view_cam.is_inside_tree() and player != null and player.phase == "mech"


## Where the aim's ray starts (absolute). First person: the cockpit eye. Third person: the chase camera, so what's
## under its reticle is what the guns converge on (the Developer 2026-11-16: the pintles' rounds landed below the
## third-person reticle: the point was traced from the cockpit, and from a camera 30 m up (F4) or off the shoulder the
## thing seen under the reticle wasn't where that ray met the ground or a BETA). Carried with the machine to this tick
## (the camera is drawn where it was, up to a tick behind) and started level with the cockpit: nothing between the
## camera and the machine is aimed at.
func aim_from() -> Vector3:
	var eye := player.origin() + player.basis() * (Vector3(0, lerpf(15.0, 6.5, player.stance), 0) + (cockpit.eye_off if cockpit != null else Vector3.ZERO))
	if not chase_aim():
		return eye
	var d := aim_dir()
	var c := player.pos + (view_cam.global_position + Game.origin - player.render_pos())
	return c + d * maxf((eye - c).dot(d), 0.0)


## The guns seen and heard from the seat: FpArms' arms, or the machine's own (COCKPIT LAYOUT's trial: Cockpit.body).
func _seated() -> bool:
	return fp != null and (fp.is_visible_in_tree() or (cockpit != null and cockpit.body and model != null and model.visible and player.phase == "mech" and not (view_cam != null and view_cam.current)))


## Where the reticle is pointing: the first BETA or ground along the sight line, else 400 m out.
func _find_aim_point(d_over := Vector3.ZERO) -> Vector3:
	var eye := aim_from()
	var d := aim_dir() if d_over == Vector3.ZERO else d_over  # (d_over: VR, a hand's own line)
	var long_gun := marksman()  # (the long gun's fire control sees as far as it shoots)
	# (Z's zoom up: any gun's aim point is found as far as the long gun's. Past 900 m it was a point 600 m out, and in third person, the
	# camera metres off the guns, the rounds crossed the crosshair's line there and were 17 m wide of it at 1600 m.)
	var zoomed: bool = Game.zoom != null and Game.zoom.aiming()
	var reach := T87S_REACH if long_gun or zoomed else 900.0
	_aim_open = false
	if _aim_range_test > 0.0:
		_aim_ground = false
		return eye + d * _aim_range_test
	if SimBout.live != null:
		_aim_ground = false
		return SimBout.live.aim_point(eye, d, T87S_REACH if long_gun else 900.0)
	if TsfFight.live != null:
		var tq := TsfFight.live.aim_point(eye, d)  # (THE TSF FIGHT: one of them under the reticle)
		if tq.is_finite():
			_aim_ground = false
			return tq
	# (THE SEAWALL's concrete under the reticle ends the line as the ground does, 2026-12-24: the guns met, and AIM ASSIST took, a BETA
	# behind it. Not up against the face: a point nearer than 20 m has the guns cross.)
	var wall := INF
	if SeawallSite.current != null:
		var wt: float = SeawallSite.current.cut(eye, eye + d * T87S_REACH)
		if wt * T87S_REACH > 20.0:
			wall = wt * T87S_REACH
			reach = minf(reach, wall)
	if HiveSpireShape.current != null:  # (a Hive's spire the same)
		var ht: float = HiveSpireShape.current.cut(eye, eye + d * T87S_REACH)
		if ht * T87S_REACH > 20.0 and ht * T87S_REACH < wall:
			wall = ht * T87S_REACH
			reach = minf(reach, wall)
	var far_reach := minf(T87S_REACH, wall)
	var hit: Dictionary = Game.swarm.trace(eye, eye + d * reach)
	_aim_assisted = false
	if hit.is_empty() and chase_aim():
		# (third person: a BETA still in its herd's mass too, where it's drawn, as the rounds meet it (_tracer_step): else the
		# reticle over a herd put the guns' point on the ground behind it, and from a camera above the shoulders the rounds
		# struck the BETA below the reticle. First person keeps its own convergence.)
		hit = Game.swarm.trace_mass(eye, eye + d * reach)
	if hit.is_empty() and (Game.aim_level() > 0 or _assist_arg > 0):
		hit = _assist_hit(eye, d, minf(T87S_REACH if long_gun else 900.0, wall))
		_aim_assisted = not hit.is_empty()
		if _aim_assisted and _aim_log and _aim_tick % 30 == 0:
			var bp := Swarm.bpos(hit) - eye
			LogBatch.out("AIM ASSIST %s: a %s %.0f m out, %.2f deg off the reticle" % [Game.AIM_NAMES[maxi(Game.aim_level(), _assist_arg)], String(Swarm.bkind(hit)), bp.length(), rad_to_deg(bp.angle_to(d))])
	# A Fort-class under the reticle (its legs, knees, hide): the guns meet there, not on the ground behind it. It's not in the swarm's
	# trace, so the point lay on the ground (or 600 m out in the air) and a round from a muzzle metres off the sight line crossed the
	# reticle's line only out there, passing beside the leg (the Developer 2026-11-22: "virtually impossible to hit the fort class legs
	# with 120mm ... its so inaccurate"). The nearer of it and the BETA wins.
	# A Heavy Laser-class the same (its eye and hide, HeavyLaser.trace): the rounds passed beside its 2.6 m eye, the one place 36 mm
	# does full damage (player report NDIV-2D on 0.7.8, "can't hit the heavy laser"; the Developer 2026-12-18: "yes fix if it makes
	# sense"). The nearest of the three wins.
	var bd := eye.distance_to(Swarm.bpos(hit)) if not hit.is_empty() else INF
	var big_at := Vector3.INF
	var big_what := ""
	if not FortClass.all.is_empty():
		# (as far as the long gun's reach whatever the zoom, as for the Heavy Laser-class below: past 900 m the point was 600 m out in
		# the air and the rounds went wide of its legs; trace_all's world-space skip spheres keep a long line cheap)
		var fh: Array = FortClass.trace_all(eye, eye + d * far_reach)
		if not fh.is_empty() and eye.distance_to(fh[1]) < bd:
			big_at = fh[1]
			bd = eye.distance_to(big_at)
			big_what = "a Fort-class (%s)" % str((fh[0] as Dictionary).keys())
	if not HeavyLaser.all.is_empty():
		# (as far as the long gun's reach whatever the zoom: past 900 m the point was 600 m out in the air and the rounds from
		# muzzles 5 m off the sight line passed 10 m wide of its eye and hide at 1.6 km, so nothing hit it: list item 20,
		# "invulnerable to 120 mm and 36 mm at any range". A few of them on a map, a sphere test each: cheap)
		var hh: Array = HeavyLaser.trace_all(eye, eye + d * far_reach)
		if not hh.is_empty() and eye.distance_to(hh[2]) < bd:
			big_at = hh[2]
			bd = eye.distance_to(big_at)
			big_what = "a Heavy Laser-class (%s)" % String(hh[1])
	if not Reaver.all.is_empty():
		var rh: Array = Reaver.trace_all(eye, eye + d * far_reach)
		if not rh.is_empty() and eye.distance_to(rh[2]) < bd:
			big_at = rh[2]
			bd = eye.distance_to(big_at)
			big_what = "the Reaver"
	if big_at.is_finite():
		_aim_ground = false
		if _aim_log and _aim_tick % 120 == 0:
			LogBatch.out("AIM on %s %.0f m" % [big_what, bd])
		return big_at
	if _aim_log and _aim_tick % 120 == 0:
		LogBatch.out("AIM on %s" % ("nothing / the ground" if hit.is_empty() else String(Swarm.bkind(hit))))
	_aim_ground = hit.is_empty()
	if not hit.is_empty():
		if Swarm.bkind(hit) == "destroyer":
			return Game.swarm.hit_point  # big enough to aim at its parts: its legs (Swarm.weak_point)
		return Swarm.bpos(hit) + Vector3(0, float(Swarm.KINDS[Swarm.bkind(hit)]["h"]) * 0.5 + float(Swarm.blift_or(hit, 0.0)), 0)
	if Terrain.interior != null:  # (the Hive's tunnels: the guns meet on the BETA or the rock you're looking at)
		var far := eye + d * 900.0
		for k in 36:
			var w: Vector3 = Terrain.interior.ray(eye + d * (25.0 * k), eye + d * (25.0 * (k + 1)))
			if w.is_finite():
				far = w
				break
		if TunnelSwarm.live != null:
			var th: Array = TunnelSwarm.live.trace(eye, far, 0.6)
			if not th.is_empty():
				_aim_ground = false
				return th[1]
		return far
	var q := eye
	for k in 45:
		if 20.0 * (k + 1) > wall:
			return eye + d * wall
		q = eye + d * (20.0 * (k + 1))
		if q.y < Terrain.height(q.x, q.z):
			return q
	if reach > 900.0:
		for k in 39:
			if 900.0 + 60.0 * (k + 1) > wall:
				return eye + d * wall
			q = eye + d * (900.0 + 60.0 * (k + 1))
			if q.y < Terrain.height(q.x, q.z):
				return q
		_aim_open = true
		return eye + d * T87S_REACH
	if wall < INF:
		return eye + d * wall
	if chase_aim():
		var fr := _far_range(eye, d)
		if fr < INF:
			return eye + d * fr
	_aim_open = true
	return eye + d * 600.0


## THIRD PERSON past 900 m, without the zoom: how far along the reticle's line the first BETA or ground is (INF: nothing by
## FAR_TO). The rounds went to a point 600 m out: from the high camera, 30 to 60 m wide of what was under the reticle at 1600 m
## (Ariesyris's report 2026-12-19). Only the range is wanted, the point's always on the reticle's line. A search that long took 1.4 ms
## in a dense herd, so each call (one in 3 ticks) looks along one stretch of it, as far as the ground, and not at all where the
## line's too high over it for any BETA: the whole of it is seen again every 0.2 s.
const FAR_FROM := 900.0
const FAR_LEN := 600.0
const FAR_N := 4
const FAR_CLEAR := 60.0  # m over the ground: nothing in the swarm stands that tall (the Fort-class and the rest have their own traces)
var _far := PackedFloat32Array([INF, INF, INF, INF])  # each stretch's first thing, m along the line
var _far_beta := [false, false, false, false]  # it's a BETA, not the ground
var _far_k := 0
var _far_at := -1000  # the _aim_tick it was last asked


func _far_range(eye: Vector3, d: Vector3) -> float:
	if _aim_tick - _far_at > 15:  # (something nearer was under the reticle a while: what was out there is old)
		_far.fill(INF)
		_far_k = 0
	_far_at = _aim_tick
	var s0 := FAR_FROM + FAR_LEN * _far_k
	var s1 := s0 + FAR_LEN
	var low := INF
	_far[_far_k] = INF
	_far_beta[_far_k] = false
	for i in 11:
		var s := s0 + FAR_LEN * 0.1 * i
		var q := eye + d * s
		var c := q.y - Terrain.height(q.x, q.z)
		low = minf(low, c)
		if c < 0.0:
			_far[_far_k] = s
			s1 = s
			break
	if low < FAR_CLEAR and s1 > s0:
		var a := eye + d * s0
		var b := eye + d * s1
		var hit: Dictionary = Game.swarm.trace(a, b)
		if hit.is_empty():
			hit = Game.swarm.trace_mass(a, b)
		if not hit.is_empty():
			_far[_far_k] = clampf((Swarm.bpos(hit) - eye).dot(d), s0, s1)
			_far_beta[_far_k] = true
	_far_k = (_far_k + 1) % FAR_N
	for k in FAR_N:
		if _far[k] < INF:
			_aim_ground = not _far_beta[k]
			return _far[k]
	return INF


var _aim_open := false  # nothing under the reticle as far as it looks: the aim point's only a point out there, its range means nothing


## The way a round at `speed` leaves `start` for the aim point. Through Z's zoom it's laid up for its fall on the way there, so it meets
## the crosshair at the range of what's under it: it fell 6.5 m in 1600 m, 8 pixels under the crosshair at x5 and 35 at x20 (a player
## 2026-12-17: "seems like the bullet's going where x5 places the crosshair"). Not laid up: without the zoom (3 pixels), through the long
## gun's scope (its marks are for that), marker balls, the simulator's bout, or with nothing under the crosshair to range.
func _lay(start: Vector3, speed: float) -> Vector3:
	var to := _aim_point
	if Game.zoom != null and Game.zoom.aiming() and not _aim_open and not paint_mode() and SimBout.live == null:
		for k in 3:  # (higher is a hair further: it settles at once)
			var t := start.distance_to(to) / maxf(launch((to - start).normalized(), player.vel, speed).length(), 1.0)
			to = _aim_point + Vector3(0, 4.9 * t * t, 0)
	return (to - start).normalized()


## AIM ASSIST (Game.aim_level): nothing under the reticle: the first BETA whose body is within the grade's angle of the sight line
## (0.8 / 1.6 / 3 degrees: about 12 / 25 / 45 pixels at 1080p), found as a
## round that wide would (Swarm.trace's round_r, the line in six stretches, each as wide as the cone is at its middle, never past
## the cap), stopping where the line goes into the ground. The guns converge on it as on one under the reticle; their scatter is
## untouched. Not in the simulator, a TSF fight, the Hive's tunnels or on a Fort-class: those have no part in the swarm's trace.
const ASSIST_DEG := [0.0, 0.8, 1.6, 3.0]
const ASSIST_CAP := [0.0, 4.0, 8.0, 14.0]  # m: the widest it reaches, far out
var _aim_assisted := false  # the aim point is a BETA beside the reticle, not under it
var _aim_range_test := _aim_range_from_args()  # (tests: --aim-range=<m>: something under the reticle at that range, whatever's there)
var _assist_arg := _assist_from_args()  # (tests: --aim-assist=1..3, without touching the saved setting)


static func _aim_range_from_args() -> float:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--aim-range="):
			return maxf(float(a.substr(12)), 0.0)
	return 0.0


static func _assist_from_args() -> int:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--aim-assist="):
			return clampi(int(a.substr(13)), 0, 3)
	return 0


func _assist_hit(eye: Vector3, d: Vector3, reach: float) -> Dictionary:
	var lv := maxi(Game.aim_level(), _assist_arg)
	var k := tan(deg_to_rad(ASSIST_DEG[lv]))
	var s0 := 20.0
	for i in 6:
		var s1 := minf(s0 * 2.0 + 40.0, reach)
		var a := eye + d * s0
		if Terrain.interior == null and a.y < Terrain.height(a.x, a.z):
			break
		var r := minf(k * (s0 + s1) * 0.5, ASSIST_CAP[lv])
		var hit: Dictionary = Game.swarm.trace(a, eye + d * s1, r)
		if hit.is_empty() and chase_aim():
			hit = Game.swarm.trace_mass(a, eye + d * s1, r)
		if not hit.is_empty():
			# (a stretch is as wide as the cone at its middle: held to the cone at the BETA's own range, off its body's edge)
			var to := Swarm.bpos(hit) + Vector3(0, float(Swarm.KINDS[Swarm.bkind(hit)]["h"]) * 0.5, 0) - eye
			var along := to.dot(d)
			if sqrt(maxf(to.length_squared() - along * along, 0.0)) - float(Swarm.KINDS[Swarm.bkind(hit)].get("r", 3.0)) <= minf(k * along, ASSIST_CAP[lv]):
				return hit
		if s1 >= reach:
			break
		s0 = s1
	return {}


## Tests (--aim-assist-test, in a scene with still BETA ahead, e.g. --debug-scene=thru36_range): the sight line swung off the
## nearest BETA's middle by a few angles, each grade asked whether it takes that BETA.
func _assist_test() -> void:
	var c: Dictionary = Game.swarm.nearest_active(player.pos, 1500.0)
	if c.is_empty():
		for bl in Game.swarm.blobs:
			if not bl.get("asleep", false) and not (bl["creatures"] as Array).is_empty():
				c = bl["creatures"][0]
				break
	if c.is_empty():
		LogBatch.out("AIM ASSIST TEST: no BETA")
		return
	var eye := aim_from()
	var mid := Swarm.bpos(c) + Vector3(0, float(Swarm.KINDS[Swarm.bkind(c)]["h"]) * 0.5, 0)
	var d0 := (mid - eye).normalized()
	var was := _assist_arg
	for deg in [0.0, 0.5, 1.2, 2.4, 4.0]:
		var d := d0.rotated(Vector3.UP, deg_to_rad(deg))
		var row := "thin %s" % ("HIT" if not Game.swarm.trace(eye, eye + d * 900.0).is_empty() else "miss")
		for lv in [1, 2, 3]:
			_assist_arg = lv
			var saved_on := Game.aim_on
			Game.aim_on = false
			var h := _assist_hit(eye, d, 900.0)
			Game.aim_on = saved_on
			row += "  %s %s" % [Game.AIM_NAMES[lv], "miss" if h.is_empty() else ("TAKES IT" if is_same(h, c) else "takes another")]
		LogBatch.out("AIM ASSIST TEST %s %.0f m, line %.1f deg off (%.1f m): %s" % [String(Swarm.bkind(c)), eye.distance_to(mid), deg, tan(deg_to_rad(deg)) * eye.distance_to(mid), row])
	_assist_arg = was


var _aim_point := Vector3.ZERO
## VR (scripts/vr_rig.gd): each side's own aim (its arm gun and its pintle), a unit vector in the hull's frame (ZERO: the reticle's, as ever).
var arm_dir: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _arm_rng: Array[float] = [400.0, 400.0]  # m along each side's line to what it's on (found with the reticle's point)


## VR: the point side i's guns meet on: along its hand's line from the cockpit's eye, at what that line is on. The muzzles
## are metres off the eye: fired parallel to the line the rounds ran beside its dot (the Developer 2026-12-06: "hand aim
## points and the actual gun aim path arent precisely following").
func arm_point(i: int) -> Vector3:
	var hb := player.basis()
	return player.origin() + hb * Vector3(0, lerpf(15.0, 6.5, player.stance), 0) + hb * arm_dir[i] * _arm_rng[i]
var _aim_log := "--aimlog" in OS.get_cmdline_user_args()  # (tests: what the reticle's point is on, every 2 s)
var _aim_ground := false  # the aim point is the ground (or empty air), not a BETA
var _aim_tick := 0


# --- IFF fire inhibit ---
# The fire control knows where every friendly TSF is: with one in the line of fire (the aim ray,
# out to IFF_RANGE, or to the ground it meets first) it holds ALL the guns, rifles, cannons and
# pintles, whatever the 1 / 2 safeties say (they aren't touched); the triggers just click. If
# every friendly in the line is swarmed (BETA on the hull, pinned under them) the inhibit is
# lifted: shooting the clingers off is the only help there is.

const IFF_RANGE := 1800.0  # m: the guns' effective range
const IFF_R := 5.0  # m: a TSF's bounding capsule radius (shoulder blocks, arms, the rifles out front)
const LYING_R := 9.5  # m: one lying on its side: a sphere round its middle
const IFF_CLEAR := 0
const IFF_HOLD := 1  # a friendly in the line of fire: everything held
const IFF_OVERRIDE := 2  # only swarmed friendlies in the line: firing allowed
var iff := IFF_CLEAR
var iff_who = null  # the friendly in the line (Wingman / RemotePilot), or null
var iff_us := 0  # total µs spent in the check, and how many checks (tests / --prof)
var iff_n := 0
var iff_held_rounds := 0  # trigger-held ticks the inhibit swallowed (tests)


## The friendlies along a ray: [state, who] with state IFF_CLEAR / IFF_HOLD / IFF_OVERRIDE.
## `me`: the shooter (skipped). Anyone clean in the line holds fire, even behind a swarmed one.
static func iff_scan(eye: Vector3, d: Vector3, limit: float, me) -> Array:
	if SimBout.live != null:
		return [IFF_CLEAR, null]  # (the simulator: the rounds pass through your own side, nothing to hold fire for: note #16)
	var state := IFF_CLEAR
	var who = null
	var p = Game.player
	var n: int = Game.wing.size()
	for k in range(-1, n):
		var w = p if k < 0 else Game.wing[k]
		if w == null or w == me or not w.alive or w.phase != "mech":
			continue
		if w is Wingman and (w as Wingman).puppet is DuelPuppet:
			continue  # (a sparring TSF: the enemy here, not a friendly in the line of fire)
		if TsfFight.is_hostile(w):
			continue  # (THE TSF FIGHT: one of them, not a friendly)
		var at: Vector3 = w.pos
		var lying: bool = w.downed or w.pinned
		var top := 5.0 if lying else LaserNet.body_top(float(w.stance) if "stance" in w else (w.model.stance as float))
		var to := at + Vector3(0, top * 0.5, 0) - eye
		var t := to.dot(d)
		if t < 0.0 or t > limit + IFF_R:
			continue
		# (cheap angular pre-filter: well off the ray, no capsule test)
		var reach := LYING_R if lying else IFF_R + top * 0.5
		if to.length_squared() - t * t > reach * reach:
			continue
		if lying:
			# On its side (pinned, knocked down): 18 m of machine along the ground, any way round.
			if to.length_squared() - t * t > LYING_R * LYING_R:
				continue
		else:
			var cp := Geometry3D.get_closest_points_between_segments(eye, eye + d * limit, at + Vector3(0, minf(IFF_R, top * 0.5), 0), at + Vector3(0, maxf(top - IFF_R * 0.5, top * 0.5), 0))
			if (cp[0] as Vector3).distance_squared_to(cp[1]) > IFF_R * IFF_R:
				continue
		var swarmed: bool = w.pinned or int(w.latched) > 0
		if not swarmed:
			return [IFF_HOLD, w]
		state = IFF_OVERRIDE
		who = w
	return [state, who]


## The player's fire control, every tick: the aim ray against the friendlies.
func _iff_update() -> void:
	var t0 := Time.get_ticks_usec()
	var eye := player.origin() + player.basis() * Vector3(0, lerpf(15.0, 6.5, player.stance), 0)
	var d := aim_dir()
	if (chase_aim() or _aim_assisted) and _aim_point.distance_squared_to(eye) > 1.0:  # (AIM ASSIST: the rounds leave the reticle's line too)
		# THIRD PERSON (the Developer 2026-12-01 #1-2, "the IFF in f4 third person doesnt line up with reticle (friendly fire)",
		# "it goes green up here"): the rounds fly from the machine to the reticle's point (_aim_point, traced from the camera),
		# but this looked along the camera's direction from the cockpit, a parallel line metres under it: a wingmate under the
		# reticle got shot with no inhibit, and aiming above him lit it. The check now runs the rounds' own line.
		d = (_aim_point - eye).normalized()
	var limit := IFF_RANGE
	if _aim_ground:
		limit = minf(limit, eye.distance_to(_aim_point) + 2.0)  # (rounds stop in the ground before a friendly beyond the hill)
	var r: Array = iff_scan(eye, d, limit, player)
	var was := iff
	iff = r[0]
	iff_who = r[1]
	iff_us += Time.get_ticks_usec() - t0
	iff_n += 1
	if was != iff and _iff_log:
		LogBatch.out("IFF %s%s" % [["CLEAR", "HOLD", "OVERRIDE"][iff], "" if iff_who == null else " (%s)" % String(iff_who.callsign)])
	if iff == IFF_HOLD and was != IFF_HOLD and sfx and player.input_enabled 			and (Input.is_action_pressed("fire_l") or Input.is_action_pressed("fire_r")):
		sfx.play("latch", -18.0, 0.05, 0.0, 2.2)  # the fire control cutting in under a held trigger


var _shot_log := OS.get_cmdline_user_args().has("--inputlog")  # tests: every round the player fires, live or marker
var _iff_log := OS.get_cmdline_user_args().has("--ifflog") or OS.get_cmdline_user_args().has("--auto=iff")
var _hold_why := ""  # (tests, --inputlog: the last TRIGGER state printed)


func update(dt: float) -> void:
	var h0 := Hitch.ts()  # (--cpuprof: the parts as weap.* sections)
	_aim_tick += 1
	if _aim_tick == 360 and player and "--aim-assist-test" in OS.get_cmdline_user_args():
		_assist_test()
	if (_own_h[0] as Dictionary).has("sway") or (_own_h[1] as Dictionary).has("sway") or sway != Vector2.ZERO:  # (either hand's gun's: list item 40)
		_sway_tick(dt)
	if player and player.alive and _aim_tick % 3 == 0:
		_aim_point = _find_aim_point()
		for ai in 2:
			if arm_dir[ai] != Vector3.ZERO:
				var was_ground := _aim_ground
				var was_open := _aim_open
				var hb2 := player.basis()
				var eye2: Vector3 = player.origin() + hb2 * Vector3(0, lerpf(15.0, 6.5, player.stance), 0)
				_arm_rng[ai] = clampf(eye2.distance_to(_find_aim_point(hb2 * arm_dir[ai])), 30.0, 2500.0)
				_aim_ground = was_ground
				_aim_open = was_open
	h0 = Hitch.lap2("weap.aim", h0)
	if player and player.alive and (player.downed or player.pinned) and player.input_enabled:
		# Down: the fire-control is dead. The triggers just click.
		for i in 2:
			if Input.is_action_just_pressed("fire_l" if i == 0 else "fire_r") and sfx:
				sfx.play("latch", -20.0, 0.05, 0.0, 2.5)
	if player and player.alive and player.phase == "mech" and not player.downed:
		_tick_reloads(dt)
	if player:
		_pintles_update(dt)
	if a10 == null and model != null and model is MechModel and MechModel.is_a10((model as MechModel).style):
		a10 = A10Guns.new(self)
	if a10 != null and player and player.alive and player.phase == "mech":  # (a pilot's A-10: its Javelin tubes, A10Javelin)
		A10Javelin.tick(model as MechModel, player.slot, player.latched, dt, true)
	if model != _rack_model:
		_rack_model = model
		pauldron = PauldronRack.make(self, model)
		aux = AuxPylons.make(self, model)  # (THE EXTRA PYLON ARMS: a machine that declares them)
		if missile_lock != null:
			missile_lock.reset()
	if pauldron != null and player:
		pauldron.tick(dt, player.alive and player.phase == "mech" and not player.downed and iff != IFF_HOLD)
	for slot in ["arms", "pintles"]:  # (every gun's group closes once it's been quiet a moment: BLOOM)
		for g in guns[slot]:
			var q := float(g.get("quiet", 9.0)) + dt
			g["quiet"] = q
			if q > maxf(BLOOM_HOLD, 1.5 / maxf(float(g.get("rate", 10.0)), 0.5)) and float(g.get("bloom", 0.0)) > 0.0:  # (a slow gun: quiet for a cycle and a half)
				g["bloom"] = maxf(float(g["bloom"]) - dt * BLOOM_DECAY, 0.0)
	if player and player.alive and player.phase == "mech" and not player.downed and (player.input_enabled or player.auto.has("fire")):
		no_arc = PLAYER_NOE_ARC and use_pintles and not pintle_arc()  # the pintles can't bear; the rifles still fire
		_iff_update()
		if iff == IFF_HOLD:
			# IFF: a friendly in the line of fire. Every gun held; the triggers dry-click.
			if player.input_enabled and sfx:
				for i in 2:
					if Input.is_action_just_pressed("fire_l" if i == 0 else "fire_r") and not (i == 1 and scope_ready()):
						sfx.play("latch", -20.0, 0.05, 0.0, 2.5)
			if player.auto.get("fire", false) or (player.input_enabled and (Input.is_action_pressed("fire_l") or (Input.is_action_pressed("fire_r") and not scope_ready()))):
				iff_held_rounds += 1
		# A trigger pulled with everything it would fire on SAFE: a dry click.
		if player.input_enabled and sfx and iff != IFF_HOLD and safe["arms"] and (safe["pintles"] or not use_pintles):
			for i in 2:
				if Input.is_action_just_pressed("fire_l" if i == 0 else "fire_r") and not (i == 1 and scope_ready()):
					sfx.play("latch", -20.0, 0.05, 0.0, 2.5)
		if _shot_log:
			# (tests: why a held trigger isn't firing, on every change: IFF, the pintles' NOE arc, SAFE, a lock)
			var pulled: bool = player.auto.get("fire", false) or (player.input_enabled and (Input.is_action_pressed("fire_l") or Input.is_action_pressed("fire_r")))
			var why := ""
			if pulled:
				why = "IFF" if iff == IFF_HOLD else ("PINTLES OUT OF ARC (NOE)" if no_arc else ("SAFE" if safe["arms"] and (safe["pintles"] or not use_pintles) else "firing"))
			if why != _hold_why:
				_hold_why = why
				LogBatch.out("TRIGGER %s%s" % [why if why != "" else "released", "" if why == "" else " (pintles %s)" % ("out" if use_pintles else "stowed")])
		if a10 != null:
			var pi: bool = player.input_enabled and not (Input.is_action_pressed("holster") or (Game.sword != null and Game.sword.five_held()))
			var af = player.auto.get("fire", false)
			# (its rotaries are its pylon guns, list item 52: each on its side's trigger, both on the gun hand's with a blade or the shield
			# in the other (pintle_hand); PINTLE AUTO's their own, each checked for friendlies in its own line (A10Guns.auto_tick))
			var a10_held := [false, false]
			for i in 2:
				var ti := pintle_hand() if pintle_hand() >= 0 else i
				a10_held[i] = bool(_auto_fire[i]) if pintle_auto else ((pi and Input.is_action_pressed("fire_l" if ti == 0 else "fire_r")) or bool(player.auto.get("fire_l" if ti == 0 else "fire_r", af)))
			a10.tick(dt, a10_held, not safe["pintles"] and (pintle_auto or iff != IFF_HOLD) and pintle_lock == "")
		if aux != null:
			# (THE EXTRA PYLON ARMS: FORWARD on the pylons' triggers, each its side's (pintle_hand); AUTO their own, each round checked
			# for friendlies in its own line (AuxPylons.tick); SAFE on the pylons and a pylon lock hold them both ways)
			var pa: bool = player.input_enabled and not (Input.is_action_pressed("holster") or (Game.sword != null and Game.sword.five_held()))
			var fa = player.auto.get("fire", false)
			var aux_held := [false, false]
			for i in 2:
				var ti := pintle_hand() if pintle_hand() >= 0 else i
				aux_held[i] = (pa and Input.is_action_pressed("fire_l" if ti == 0 else "fire_r")) or bool(player.auto.get("fire_l" if ti == 0 else "fire_r", fa))
			aux.tick(dt, aux_held, not safe["pintles"] and (aux_mode == "auto" or iff != IFF_HOLD) and pintle_lock == "")
		var turns := [[], []]  # per trigger side: the 120s wanting a round this tick (ALT_TAKE_TURNS)
		_ml_seen = 0
		for slot in (["arms"] if a10 != null else (["arms", "pintles"] if use_pintles else ["arms"])):  # (an A-10's hands fire as any TSF's: list item 52)
			var auto_p: bool = slot == "pintles" and pintle_auto
			if (slot == "pintles" and no_arc and not auto_p) or safe[slot] or (iff == IFF_HOLD and not auto_p) or (pintle_lock if slot == "pintles" else arms_lock) != "":
				continue
			var list: Array = guns[slot]
			for i in 2:
				var g: Dictionary = list[i]
				g["cool"] = maxf(float(g["cool"]) - dt, -dt)  # (a tick's remainder carries: rates aren't rounded to whole ticks)
				var ti := i
				if slot == "pintles" and pintle_hand() >= 0:
					ti = pintle_hand()  # (one hand on a blade or the shield, the other on its gun: both pintles on the gun's trigger)
				var held: bool = (player.input_enabled and Input.is_action_pressed("fire_l" if ti == 0 else "fire_r")) or player.auto.get(("fire_l" if ti == 0 else "fire_r"), player.auto.get("fire", false))
				if slot == "arms" and i == 1 and WeaponMeshes.two_handed(_rifle_type()):
					held = (player.input_enabled and Input.is_action_pressed("fire_l" if long_trigger() == 0 else "fire_r")) or player.auto.get("fire_r", player.auto.get("fire", false))  # (one gun in both hands: LMB; RMB's its scope)
				var ml_g := not auto_p and _ml_gun(slot, g)  # (a mod's missile gun on its trigger: held arms the seeker, the release fires a missile a lock)
				if ml_g:
					held = _ml_trigger(slot, i, g, held)
				elif slot == "arms":
					held = _selector_wants(i, g, held, dt)
				elif auto_p:
					held = bool(_auto_fire[i])  # (PINTLE AUTO: the guns their own; the triggers the hands' only)
				if slot == "pintles" and not ml_g:
					held = _pylon_wants(i, g, held, auto_p, dt)  # (their fire mode, TsfOs)
				# (a blade or the shield in a hand holds only that hand's own gun; the pintles: pintle_hand / pintles_over_melee)
				var melee_hold: bool = slot == "arms" and melee_hand(i)
				if ALT_TAKE_TURNS and alt_mode and use_pintles and not auto_p and g.get("single", false) and held and not melee_hold \
						and not (player.input_enabled and (Input.is_action_pressed("holster") or (Game.sword != null and Game.sword.five_held()))) \
						and gun_ok(slot, i) and not g.get("melee", false) and int(g["left"]) > 0 and float(g.get("reload", 0.0)) <= 0.0:
					var side := ti if slot == "pintles" else (long_trigger() if i == 1 and WeaponMeshes.two_handed(_rifle_type()) else i)
					turns[side].append([slot, i, g])  # (the 120s taking turns: fired after the loop)
					continue
				if held and not melee_hold and not (player.input_enabled and (Input.is_action_pressed("holster") or (Game.sword != null and Game.sword.five_held()))) and gun_ok(slot, i) and not g.get("melee", false) and int(g["left"]) > 0 and float(g["cool"]) <= 0.0 and float(g.get("reload", 0.0)) <= 0.0:
					g["cool"] = float(g["cool"]) + 1.0 / (PAINT_RATE if paint_mode() and slot == "arms" else float(g["rate"])) * randf_range(0.95, 1.05)
					g["left"] = int(g["left"]) - 1
					if slot == "arms" and not ml_g:
						_selector_fired(i, g)
					elif slot == "pintles" and not ml_g:
						_pylon_fired(i, g, auto_p)
					if ml_g:
						var mq: Array = _ml_q[(MissileLock.SRC_HAND if slot == "arms" else MissileLock.SRC_PYLON) + i]
						_ml_shot = mq.pop_front() if not mq.is_empty() else []
					_shoot(slot, i, g)
					_ml_shot = []
		for side in 2:
			_alt_gap[side] = maxf(_alt_gap[side] - dt, -dt)
			_take_turn(turns[side], side)
		_ml_drop_unseen()
		if not _low_warned and _ammo_fraction() < TsfOs.warn_ammo:
			_low_warned = true
			ammo_low.emit()
	else:
		iff = IFF_CLEAR
		iff_who = null
		if a10 != null:
			a10.tick(dt, [false, false], false)
		if aux != null:
			aux.tick(dt, [false, false], false)  # (stowed: down, out of the machine, a cutscene)
		if missile_lock != null:
			_ml_seen = 0
			_ml_drop_unseen()
	if missile_lock != null and player:
		missile_lock.tick(dt, player.alive and player.phase == "mech" and not player.downed)
	# Where the pilot hears the guns from: the seat (the cockpit on screen, in the machine) or
	# outside (chase view, on foot, ejected): RifleFx's OwnGun bus and the wing's GunAudio.
	h0 = Hitch.lap2("weap.guns", h0)
	var inside: bool = player != null and player.alive and player.phase == "mech" and _seated()
	fx.set_space(inside)
	if Game.gun_audio:
		Game.gun_audio.inside = inside
	fx.update(dt, _rifle_muzzle)
	h0 = Hitch.lap2("weap.fx", h0)
	flesh.update(dt)
	h0 = Hitch.lap2("weap.flesh", h0)
	view_vel = player.vel if player and player.alive else Vector3.ZERO
	if player:
		var from: Vector3 = player.pos + Vector3(0, 8, 0)
		var dist := from.distance_to(_aim_point)
		var to := (_aim_point - from) / maxf(dist, 0.001)
		bore_point = _aim_point - player.vel * (dist / maxf(launch(to, player.vel, hand_speed()).length(), 1.0))
	_move_tracers(dt)
	if _pj != null:
		_pj.tick(dt)  # (a mod's projectiles, beams and missiles: ProjectilePass)
	_ghost_tick(dt)
	Hitch.lap_s("weap.tracers", h0)


## Player arm rifle i's muzzle (absolute world): the first-person gun's, or the outside model's.
func _rifle_muzzle(i: int) -> Vector3:
	if i >= 2 and a10 != null:  # (the A-10's rotaries, inside or out: they're on the hull either way)
		return a10.muzzle(i - 2) + Game.origin
	if i >= 2:  # (RifleFx's guns 2 / 3: the pylon Type-87s)
		if fp and fp.is_visible_in_tree():
			return fp.muzzle("pintles", i - 2)
		if model and model.is_inside_tree():
			return model.pintle_muzzle(i - 2) + Game.origin
		return player.origin() + player.basis() * Vector3(0, 12, -2)
	if fp and fp.is_visible_in_tree():
		return fp.muzzle("arms", i)
	if model and model.is_inside_tree():
		return model.rifle_muzzle(i) + Game.origin
	return player.origin() + player.basis() * Vector3(0, 8, -4)


func _ammo_fraction() -> float:
	var left := 0.0
	var full := 0.0
	for slot in ["arms", "pintles"]:
		for g in guns[slot]:
			if not g.get("melee", false) and int(g["ammo"]) > 0:  # (a gone hand gun: _pool_hip_mags)
				left += float(rounds_total(g)) / float(g["ammo"])
				full += 1.0
	return left / maxf(full, 1.0)


# --- magazines and reloading ---

var _racks_synced := false


## Every round a gun still has: the loaded magazine plus the full ones on the rack.
static func rounds_total(g: Dictionary) -> int:
	return int(g["left"]) + int(g.get("spare", 0)) * int(g.get("mag", 0))


## How far through its reload a gun is: 0..1, or -1 when it isn't reloading.
static func reload_phase(g: Dictionary) -> float:
	var r := float(g.get("reload", 0.0))
	return r / reload_time(g) if r > 0.0 else -1.0


## Arm gun i's reload progress (0..1, -1 not reloading): the first-person arms and HUD read it.
func arm_reload(i: int) -> float:
	var list: Array = guns["arms"]
	return reload_phase(list[i]) if i < list.size() else -1.0


## Bits for the network: 1 left rifle reloading, 2 right.
func reload_bits() -> int:
	var b := 0
	for i in 2:
		if arm_reload(i) >= 0.0:
			b |= 1 << i
	return b


## Start a reload on arm gun i. A magazine with rounds still in it is dropped, rounds and all.
## Returns the rounds thrown away (-1 if it can't reload now).
func start_reload(i: int, why := "manual") -> int:
	var g: Dictionary = guns["arms"][i]
	if not g.has("mag") or float(g["reload"]) > 0.0 or int(g["spare"]) <= 0 or not gun_ok("arms", i) or hand_gun_out(i):
		return -1
	if why == "manual" and int(g["left"]) >= int(g["mag"]):
		return -1  # already full: nothing to gain
	var lost := int(g["left"])
	g["left"] = 0
	g["spare"] = int(g["spare"]) - 1
	g["reload"] = 0.0001
	g["cue"] = 0
	if model:
		model.start_reload(i, reload_time(g))
	var rs := String((g.get("gs", NO_STATS) as Dictionary).get("snd_reload", ""))
	if rs != "" and sfx:
		sfx.play_takes(Equipment.sound_takes(rs), RELOAD_OWN_DB, 0.03)  # (a mod's own, in place of the three cues: _tick_reloads)
	LogBatch.out("RELOAD %s (%s): dropped %d rounds, %d spare mag(s) left" % ["L" if i == 0 else "R", why, lost, int(g["spare"])])
	return lost


## R: reload the emptier rifle that isn't already reloading (press again for the other, so one
## gun can keep firing through it). The rounds left in the dropped magazine are lost.
func manual_reload() -> int:
	var best := -1
	var list: Array = guns["arms"]
	# An empty rifle with nothing left on its own rack while the other rifle's rack still holds a magazine
	# of the same kind: it's passed across and the empty one reloads (the Developer 2026-10-21, FIREFLIES
	# report #10, "the game did something funny with ammo": R picked the only rifle that had a spare, the
	# left with 216 rounds still in it, and threw them away, while the right stood empty).
	for i in list.size():
		var g: Dictionary = list[i]
		var o := 1 - i
		if o < 0 or o >= list.size() or not g.has("mag") or float(g["reload"]) > 0.0 or int(g["left"]) > 0 or int(g["spare"]) > 0 or not gun_ok("arms", i) or hand_gun_out(i) or (blade_out and melee_hand(i)):
			continue
		var og: Dictionary = list[o]
		if og.has("mag") and int(og["spare"]) > 0 and int(og["mag"]) == int(g["mag"]) and String(og.get("name", "")) == String(g.get("name", "")):
			og["spare"] = int(og["spare"]) - 1
			g["spare"] = int(g["spare"]) + 1
			if model:
				model.set_spares(o, int(og["spare"]))
				model.set_spares(i, int(g["spare"]))
			LogBatch.out("RELOAD %s: a magazine passed across from the %s rack" % ["L" if i == 0 else "R", "right" if o == 1 else "left"])
			return start_reload(i, "cross")
	for i in list.size():
		var g: Dictionary = list[i]
		if not g.has("mag") or float(g["reload"]) > 0.0 or int(g["spare"]) <= 0 or int(g["left"]) >= int(g["mag"]) or not gun_ok("arms", i) or hand_gun_out(i) or (blade_out and melee_hand(i)):  # (a sword out: the gun hand's only, not the rifle on the hip)
			continue
		if best < 0 or int(g["left"]) < int(list[best]["left"]):
			best = i
	if best < 0:
		if sfx:
			sfx.play("latch", -20.0, 0.05, 0.0, 2.5)  # nothing to reload: a dry click
		return -1
	return start_reload(best)


## The F-4's gun arms reloading (PYLON_RELOAD_TIME): main stows the pylons for it (MechModel.pintles_out), the cockpit too.
func pylon_reloading() -> bool:
	for g: Dictionary in guns["pintles"]:
		if g.has("mag") and float(g.get("reload", 0.0)) > 0.0:
			return true
	return false


var _py_log := OS.get_cmdline_user_args().has("--pylonlog")  # (tests: each pylon gun's rounds, rate and damage once a second, your kills)
var _py_log_t := 0.0


func _tick_pylon_reloads(dt: float) -> void:
	if _py_log and player != null:
		_py_log_t -= dt
		if _py_log_t <= 0.0:
			_py_log_t = 1.0
			var s := ""
			for i in (guns["pintles"] as Array).size():
				var g: Dictionary = guns["pintles"][i]
				s += "  %s %s%s %d+%dx%d rate %.1f dmg %.2f spread %.4f cal %.1f%s" % ["L" if i == 0 else "R", g.get("name", "?"), " (%s)" % g["mod"] if g.has("mod") else "", int(g.get("left", 0)),
					int(g.get("spare", 0)), int(g.get("mag", 0)), float(g.get("rate", 0.0)), float(g.get("dmg", 0.0)), float(g.get("spread", 0.0)), float(g.get("cal", 0.0)),
					" RELOADING %.1f / %.1f s" % [float(g["reload"]), _pylon_reload_time(g)] if float(g.get("reload", 0.0)) > 0.0 else ""]
			LogBatch.out("PYLONLOG %s kills %d shots %d" % [s, int((Game.stats.get(player.slot, {}) as Dictionary).get("kills", 0.0)), int((Game.stats.get(player.slot, {}) as Dictionary).get("shots", 0.0))])
	for i in (guns["pintles"] as Array).size():
		var g: Dictionary = guns["pintles"][i]
		if not g.has("mag"):
			continue
		var r := float(g["reload"])
		if r > 0.0:
			r += dt
			if r >= _pylon_reload_time(g):
				r = 0.0
				g["left"] = int(g["mag"])
				LogBatch.out("PYLON RELOAD %s done" % ("L" if i == 0 else "R"))
			g["reload"] = r
		elif int(g["left"]) <= 0 and int(g["spare"]) > 0 and gun_ok("pintles", i):
			g["spare"] = int(g["spare"]) - 1
			g["reload"] = 0.0001
			LogBatch.out("PYLON RELOAD %s: stowing to change the magazine, %d spare" % ["L" if i == 0 else "R", int(g["spare"])])
			if sfx:
				sfx.play_single("pintle_servo", -3.0, 0.04)


## Reload timers and sound cues; a dry magazine waits for R (with the system voice nagging).
func _tick_reloads(dt: float) -> void:
	_tick_pylon_reloads(dt)
	_pool_hip_mags()
	if model and not _racks_synced and model.is_inside_tree():
		_racks_synced = true
		var hips := [0, 0]
		for i in mini(guns["arms"].size(), 2):
			var sp := int(main_barrel(guns["arms"][i]).get("spare", 0))
			hips[i] += mini(sp, hip_mags(i))
			hips[1 - i] += maxi(sp - hip_mags(i), 0)  # (one gun's: the far hip's magazines too)
		for i in 2:
			model.set_spares(i, hips[i])
	for i in guns["arms"].size():
		var g: Dictionary = guns["arms"][i]
		if not g.has("mag"):
			continue
		var r := float(g["reload"])
		if r > 0.0:
			var was := r
			r += dt
			var cue := int(g.get("cue", 0))
			var rt := reload_time(g)
			var own_snd := (g.get("gs", NO_STATS) as Dictionary).has("snd_reload")
			while cue < RELOAD_CUES.size() and r >= float(RELOAD_CUES[cue][0]) * rt:
				if sfx and not own_snd:
					sfx.play(String(RELOAD_CUES[cue][1]), float(RELOAD_CUES[cue][2]), 0.04)
				cue += 1
			g["cue"] = cue
			# The new magazine slamming home, then the bolt going forward: jolts through the cockpit.
			for k in [MechModel.RELOAD_SEAT, MechModel.RELOAD_COCK]:
				if was < k * rt and r >= k * rt:
					if cockpit:
						cockpit.jolt(0.05)
					if fp:
						fp.kick("arms", i, 0.5)
			if r >= rt:
				r = 0.0
				g["left"] = int(g["mag"])
			g["reload"] = r
		elif int(g["left"]) <= 0 and int(g["spare"]) > 0:
			# No automatic reload: the pilot has to hit R (one more thing to juggle under pressure).
			# The machine nags "riroodo... riroodo." every few seconds until they do. Autopilots
			# (tests, the showcase) still reload by themselves.
			if not player.auto.is_empty() and not manual_test:
				start_reload(i, "empty")
			else:
				_sys_voice("sys_reload")
				if player.input_enabled and sfx and Input.is_action_just_pressed("fire_l" if (long_trigger() if marksman() else i) == 0 else "fire_r"):  # (one gun in both hands: LMB)
					sfx.play("latch", -20.0, 0.05, 0.0, 2.5)  # an empty gun: the trigger just clicks


## The TSF's onboard system voice (calm, a little robotic), rate-limited so a dual-rifle dry
## spell doesn't nag twice.
var _sys_voice_t := -100.0
var manual_test := false  # tests (--manualreload): autopilots wait for R like a pilot does


func _sys_voice(name: String) -> void:
	if Game.sys_voice != null:
		Game.sys_voice.say(name, 6.0)  # (SysVoice: the on/off switch, never over a mode callout)
		return
	var now := Time.get_ticks_msec() * 0.001
	if sfx == null or now - _sys_voice_t < 6.0 or not sfx.has(name):
		return
	_sys_voice_t = now
	sfx.play(name, -3.0, 0.0)


## The shoulder pintles can't depress below their mounts. Upright that covers everything
## that matters; in NOE flight the mounts face the sky, so targets below are out of reach
## unless the pilot rolls the mech over and flies inverted.
func pintle_arc() -> bool:
	if not player.noe:
		return true
	return aim_dir().dot(player.basis().y) > PINTLE_NOE_DOT


## The NOE mount rule for YOUR pintles (pintle_arc): off since the Developer's playtest 2026-10-10
## ("you can't hold LMB down to fire them constantly"): in NOE at 30 m the BETA ahead sit 7 degrees and
## more under the hull's plane, so a held trigger stuttered on the line while the drawn barrel (laid on
## the aim since the wing fire-arc work) pointed straight at them. Now a held trigger fires the cannons
## at their rate wherever the reticle is (within PilotMech.AIM_*), as drawn. The AI wing keeps the rule
## (arc_ok). true puts it back.
const PLAYER_NOE_ARC := false


## In NOE the pintles bear only above this (the aim's dot with the hull's up: about 7 degrees under
## the hull's plane).
const PINTLE_NOE_DOT := -0.12


## Can a gun lay its bore along `l` (a unit direction in the hull's frame: -Z ahead, +Y up)? The
## player's own limits (PilotMech.AIM_*: elevation -40..+30, azimuth `yaw_lim` either side) and, in
## NOE, the pintles' mounts (pintle_arc). The AI wing's guns use this (Wingman._shoot).
static func arc_ok(l: Vector3, pintle: bool, noe: bool, yaw_lim: float) -> bool:
	var pitch := asin(clampf(l.y, -1.0, 1.0))
	if pitch < PilotMech.AIM_PITCH_LO or pitch > PilotMech.AIM_PITCH_HI:
		return false
	if absf(atan2(-l.x, -l.z)) > yaw_lim:
		return false
	return not (pintle and noe and l.y <= PINTLE_NOE_DOT)


## A mod's "sway": the hand gun's aim wanders slowly, up to that many degrees, SWAY_STEADY of it stood or walking (steady). (pitch, yaw)
## radians on the aim itself: the reticle, the scope's picture and the rounds all go with it (Hud._reticle, ZoomView.update). Zero for
## the game's guns, with no gun in hand, and in VR (the hand holds that one).
var sway := Vector2.ZERO
var _sway_t := 0.0
var _sway_k := 1.0
const SWAY_STEADY := 0.35


func _sway_tick(dt: float) -> void:
	var deg := maxf(float((_own_h[0] as Dictionary).get("sway", 0.0)), float((_own_h[1] as Dictionary).get("sway", 0.0)))  # (two kinds of gun: the wilder one's)
	if deg <= 0.0 or player == null or not player.alive or (melee_hand(0) and melee_hand(1)) or arm_dir[0] != Vector3.ZERO or arm_dir[1] != Vector3.ZERO:
		sway = Vector2.ZERO
		return
	_sway_t += dt
	_sway_k = move_toward(_sway_k, SWAY_STEADY if steady() else 1.0, dt * 1.5)
	sway = Vector2(sin(_sway_t * 1.9) + 0.35 * sin(_sway_t * 4.3), sin(_sway_t * 1.3 + 1.0) + 0.35 * sin(_sway_t * 3.1)) / 1.35 * deg_to_rad(deg) * _sway_k


func aim_dir() -> Vector3:
	var ba: Vector2 = player.blade_aim() + sway  # (the blade cursor's offset on it: the aim point and BLADE: IN REACH follow it)
	return -(player.basis() * Basis.from_euler(Vector3(ba.x, ba.y, 0.0))).z


## THE SWORD HAND'S GUN (the Developer 2026-12-10: "in 1h gun, the gun cursor needs to follow the gun barrel as the sword attack
## animation plays, as it currently doesnt and bullets shoot sideways out the gun if you slash"): a one-handed sword in one fist,
## a gun in the other, the sword mid-move: the gun the twisting body carries round. Its rounds go along its barrel as drawn and
## the HUD's cursor is put where that points (HUD._reticle). -1: none.
func swing_gun() -> int:
	if model == null or not model.sword_held or not model.sword_one_hand or model.sword2_held or model.shield_fitted:
		return -1
	if model.sword_act == "" or model.sword_act == "guard":
		return -1
	if model.sword_act == "ground" and SwordGround.is_gun_cut(model, model.sword_var):
		return -1  # (the cuts made for it: the gun's arm holds the aim through them)
	var gi := 1 - model.sword_hand
	if gi < 0 or gi >= model.rifles.size() or model.rifles[gi] == null or not model.rifles[gi].is_visible_in_tree():
		return -1
	return gi


func _shoot(slot: String, i: int, g: Dictionary) -> void:
	var cal: float = g["cal"]
	var spread: float = g["spread"]
	var rifle: bool = slot == "arms" and g.has("mag") and cal < 1.5  # the 36 mm hand guns (not their 120 mm: its own blast and report)
	var gk := gun_kind(slot, g)
	var bc: Vector2 = BLOOM[gk]
	var bloom := float(g.get("bloom", 0.0))
	var long_gun := rifle and marksman()
	if long_gun:
		spread = _marksman_spread()
		bc = BLOOM["long36"]  # (the Type 87 Support: a held burst opens far less)
	var gs: Dictionary = g.get("gs", NO_STATS)
	if not gs.is_empty():  # (a mod's own opening)
		bc = Vector2(float(gs.get("bloom_rounds", bc.x)), float(gs.get("bloom", bc.y)))
	if not long_gun and rifle and i == 1 and model != null and model.rifle_two_hand:  # (the AC Type 87 in both hands: tighter than one-handed, TWO_HAND_SPREAD)
		var tk := smoothstep(0.0, 1.0, model.two_hand_k())
		spread *= lerpf(1.0, TWO_HAND_SPREAD.x, tk)
		bc.y = lerpf(bc.y, TWO_HAND_SPREAD.y if not gs.has("bloom") else maxf(bc.y * TWO_HAND_SPREAD.y / BLOOM["hand36"].y, 1.0), tk)
	# (the 120 mm slug: no bloom, every round as tight as the first; the Developer 2026-11-21, "it seemed impossible to aim accurately")
	var slug_aim := bool(g.get("slug", false))
	if not slug_aim:
		spread *= 1.0 + bloom * bloom * (bc.y - 1.0)
		g["bloom"] = minf(bloom + 1.0 / bc.x, 1.0)
	g["quiet"] = 0.0
	var start: Vector3 = player.origin() + player.basis() * Vector3(0, 8, -4)
	# The guns were drawn where the machine was last frame (interpolated, up to a tick behind):
	# carry their muzzles on to where it is at the start of this tick, the moment this round
	# leaves (else at 1000 km/h it would start several metres behind the drawn muzzle).
	var lag := Vector3.ZERO
	if drawn_at.is_finite():
		lag = (player.prev_pos - drawn_at).limit_length(30.0)
	# The pintle muzzle on the outside model: where others see the round leave (and our own
	# start in the chase view, where the first-person guns aren't drawn).
	var ext := start
	var mod_py := slot == "pintles" and g.has("mod")  # (THE PYLON GUNS, list item 6: a mod's gun on that pylon, fired as its hand gun would be)
	var p_alt: bool = slot == "pintles" and pintle_alts[i] and pylon_t87(i) and not mod_py  # (the 87-P's 120 mm barrel)
	if slot == "pintles" and model and model.is_inside_tree():
		ext = model.pintle_muzzle(i, p_alt) + Game.origin + lag
	var auto_s: bool = slot == "pintles" and pintle_auto and not (_auto_tgt[i] as Dictionary).is_empty()
	if auto_s and fp and fp.is_visible_in_tree() and fp.pylon_in_view(i):
		start = fp.muzzle(slot, i) + lag  # (PINTLE AUTO from the seat, the gun in view: out of the barrel drawn there, NDIV-1X)
	elif auto_s:
		start = ext  # (PINTLE AUTO: the gun where it's swung, not the seat's view of it)
	elif fp and fp.is_visible_in_tree():
		start = fp.muzzle(slot, i) + lag
	elif slot == "pintles" and model:
		start = ext
	elif model and model.is_inside_tree() and model.is_visible_in_tree():
		start = model.rifle_muzzle(i, alt_mode) + Game.origin + lag  # chase view: out of the drawn model's rifle
	elif fp:
		start = fp.muzzle(slot, i) + lag
	if p_alt and fp and fp.is_visible_in_tree():
		start = fp.muzzle(slot, i, true) + lag
	if alt_mode and slot == "arms" and fp and fp.is_visible_in_tree():
		start = fp.muzzle(slot, i, true) + lag  # (the 120 mm: its own barrel, over the 36 mm)
	# Every gun converges on whatever is under the reticle (a jammed pintle: where its bore lies).
	var speed := float(gs.get("speed", T87S_SPEED if long_gun else BULLET_SPEED))
	var aim := (_auto_pt[i] - start).normalized() if auto_s else _lay(start, speed)
	if not auto_s and i < 2 and arm_dir[i] != Vector3.ZERO:
		aim = (arm_point(i) - start).normalized()  # (VR: where that side's hand points, arm gun and pintle alike, whatever the hull and the reticle are doing)
	if slot == "arms" and i == swing_gun():
		aim = model.rifle_bore(i)  # (along the barrel, the sword mid-move: swing_gun)
	if auto_s:
		spread += float(fcs(i)["spread"])  # (PYLON FCS: the gun's profile)
	if slot == "pintles":
		var want_aim := aim
		if not slug_aim:  # (the pylon 120s go to the reticle as the hand gun's, never held to a barrel still swinging)
			aim = _on_bore(i, aim)
		if _pt_aim_log:  # (tests: --ptaimlog: each pintle round against the reticle point, the miss there in the hull's frame)
			var rng := start.distance_to(_aim_point)
			var miss := player.basis().inverse() * (start + aim * rng - _aim_point)
			LogBatch.out("PTAIM %d %s range %.0f m  start %s rel eye  off bore-clamp %.2f deg  miss at the point x %+.2f y %+.2f m  bore %.2f deg off the want" % [i, MechV3.jian_mode(model) if model else "-", rng,
				(player.basis().inverse() * (start - (player.origin() + player.basis() * Vector3(0, lerpf(15.0, 6.5, player.stance), 0)))).snapped(Vector3.ONE * 0.01), rad_to_deg(aim.angle_to(want_aim)), miss.x, miss.y, rad_to_deg(want_aim.angle_to(model.pintle_bore(i))) if model else 0.0])
	if slot == "pintles" and _pt_state[i] == 1:
		var a: Vector2 = _pt_ang[i] + _pt_bias[i]
		aim = player.basis() * (Basis.from_euler(Vector3(a.x, a.y, 0.0)) * Vector3.FORWARD)
		spread += JAM_SPREAD
	var dir := _spread_dir(aim, spread)
	if _spread_log:
		LogBatch.out("SPREAD %s %d %s bloom %.2f cone %.2f mrad off %.2f mrad" % [slot, i, gk, bloom, spread * 1000.0, aim.angle_to(dir) * 1000.0])
	var v := launch(dir, player.vel, speed)  # the TSF's own velocity carried; still on the reticle point
	if _spread_log and rifle:
		LogBatch.out("ROUND %s bloom %.4f spread %.7f full %s speed %.1f dmg %.3f pen %.2f rate %.2f mode %s mag %d spare %d ammo %d" % [g["name"], bloom, spread, bc, speed, float(g["dmg"]), float(g.get("pen", 0.0)), float(g["rate"]), hand_mode(i), int(g["mag"]), int(g["spare"]), int(g["ammo"])])
	var paint := paint_mode()
	if paint:
		v = dir * PAINT_SPEED + player.vel  # (a marker ball: slow, it arcs; lead it)
	var pen := float(g.get("pen", 0.0))
	if auto_s and _auto_log:
		_auto_tally[0] += 1
	if auto_s and _auto_log and int(g["left"]) % 8 == 0:  # (tests: where the round passes the target, straight on)
		var rel := _auto_pt[i] - start
		var vh := v.normalized()
		var tc := rel.dot(vh)
		LogBatch.out("PAUTO SHOT %d range %.0f m  passes %.2f m off  bore %.2f deg off the want  aim-clamp %.2f deg  speed %.0f km/h" % [i, rel.length(), (rel - vh * tc).length(), rad_to_deg(model.pintle_bore(i).angle_to(rel.normalized())) if model else -1.0, rad_to_deg(aim.angle_to(rel.normalized())), player.vel.length() * 3.6])
	if _shot_log:
		LogBatch.out("SHOT %s %d %s %s safe arms %s pintles %s locks '%s' / '%s' ms=%d tick=%d" % [slot, i, "MARKER" if paint else "LIVE", hand_mode(i) if slot == "arms" else "-", safe["arms"], safe["pintles"], arms_lock, pintle_lock, Time.get_ticks_msec(), Engine.get_physics_frames()])
	var slug := bool(g.get("slug", false))
	# PELLETS (a mod's shotgun): one round of ammunition, that many projectiles inside the cone, each with the gun's "dmg". The wire
	# carries the one shot, down the cone's middle; the other machines know the gun and open it themselves (remote_shot). One round
	# in the simulator's bout, THE TSF FIGHT and the paint match: they score by the round.
	var pellets := int(gs.get("pellets", 1)) if (rifle or mod_py) and not paint and SimBout.live == null and TsfFight.live == null else 1
	# (list item 32: a mod's gun's "projectile": a plain round only drawn its own way stays here; a shell, a beam, a missile, a round
	# with its own fall, pierce or model goes to ProjectilePass. The simulator's bout, THE TSF FIGHT and the paint match: the round. PvP: its
	# own kind too, ProjectilePass meeting the rivals' machines (PvpMatch.seg_hit, list item 38).)
	var pj: ProjectileKind = gs.get("pj") if (rifle or mod_py) and not paint and SimBout.live == null and TsfFight.live == null else null
	if pj != null and not pj.plain:
		if mod_py:  # (a pylon's: the shot wire's src 3 / 4 (ProjectilePass._pk_of); under PINTLE AUTO a missile homes on the gun's mark, else on its lock, MissileLock)
			projectiles().fire_gun(pj, 3 + i, start, v, aim, spread, speed, float(g["dmg"]), pellets, _auto_shot(_auto_tgt[i]) if auto_s else _ml_shot)
		else:
			projectiles().fire_gun(pj, i, start, v, aim, spread, speed, float(g["dmg"]), pellets, _ml_shot)
	else:
		var tint := pj.tint if pj != null else Color(0, 0, 0, 0)
		for k in pellets - 1:
			_spawn(start, launch(_spread_dir(aim, spread), player.vel, speed), float(g["dmg"]), 0.0, cal, true, player.slot, tint, 2.2, pen)
		_spawn(start, v, float(g["dmg"]), float(g.get("splash", 0.0)), cal, true, player.slot, tint, 2.2, pen, slug)
		if pj != null:
			for k in mini(pellets, _tracers.size()):
				var rd: Dictionary = _tracers[_tracers.size() - 1 - k]
				rd["sc"] = float(rd["sc"]) * pj.tr_w
				rd["tl"] = pj.tr_len
		Net.send_shot(player.slot, ext if slot == "pintles" else start, v if pellets == 1 else launch(aim, player.vel, speed), cal, AP_NET if pen > 0.0 and not rifle else float(g.get("splash", 0.0)))
	Game.add_stat(player.slot, "shots", pellets)  # (by the projectile, as the hits are counted: ACCURACY)
	if _spread_log and not gs.is_empty():
		LogBatch.out("ROUND OWN pellets %d bloom %s kick %.2f sound %s tracers %d" % [pellets, bc, float(gs.get("kick", 1.0)), gs.get("snd_fire", "the game's"), _tracers.size()])
	if rifle:
		_rifle_n += 1
		if pj == null or pj.plain:  # (ProjectilePass's: drawn there)
			_tracers[_tracers.size() - 1]["sc"] = float(_tracers[_tracers.size() - 1]["sc"]) * (1.5 if _rifle_n % 3 == 0 else randf_range(0.95, 1.15))
		if cockpit and not paint:
			cockpit.muzzle_flash(randf_range(1.0, 2.2))  # (a marker gun: no flame, no cockpit flash)
		if not paint:
			fx.player_shot(i, start, hand_mode(i) == "SEMI", dir, Equipment.sound_takes(gs["snd_fire"]) if gs.has("snd_fire") else [])
			fx.ground_blast(i, start, dir, 1.0)
		var pt: Array = []
		var first := fp != null and fp.is_visible_in_tree()  # the full-size first-person rifle
		if first:
			pt = fp.rifle_port(i)
		elif model and model.is_inside_tree():
			pt = model.rifle_port(i)
			pt[0] = pt[0] + Game.origin
		if paint:
			_puff(start + dir * 1.2, _puff_mat, 1.6 if first else 1.0, 0.25, player.vel)  # (the gas: a little grey puff, no flame)
		else:
			if _flash_log and not first and model:  # (tests: --flashlog: the drawn barrel against the round; the flash is drawn along the round)
				LogBatch.out("FLASH arm %d lean %.1f deg  barrel %.2f deg off the round" % [i, rad_to_deg(model.lean_comp.get_euler().length()), rad_to_deg(model.rifle_bore(i).angle_to(dir))])
			if _seated():
				_seat_flash(start, dir, false, player.vel)
			else:
				_rifle_flash(start, dir, 0.85, player.vel)
		if not pt.is_empty() and not paint:
			fx.eject(pt[0], pt[1], pt[2], player.vel, 1.0 if first else 0.6)
	elif slot == "pintles" and pylon_t87(i) and cal < 1.5:  # (the pylon Type-87s: the 36 mm's own flash and sound, as the hand guns')
		if _seated():
			_seat_flash(start, dir, true, player.vel)
		else:
			_rifle_flash(start, dir, 0.85, player.vel)
		fx.player_shot(2 + i, start, TsfOs.mode(i) == "SEMI", dir, Equipment.sound_takes(gs["snd_fire"]) if gs.has("snd_fire") else [])  # (RifleFx's guns 2 / 3: the same takes, a touch deeper; its burst tail, light, heat; a mod's gun its own)
		fx.ground_blast(2 + i, start, dir, 1.0)
		_pylon_case(i, start, dir, 1.0)
	elif pen > 0.0 or cal >= 2.0:  # (the 57 mm and the 120 mm, AP or HE: the big blast, the 57's smaller)
		var big := 1.0 if cal >= 2.0 else 0.7
		_ap_blast(start, dir, (1.0 if fp != null and fp.is_visible_in_tree() else 0.7) * big, player.vel)
		fx.muzzle_puff(start, dir, 3.5 if cal >= 2.0 else 2.0)
		fx.ground_blast(4 + i if slot == "pintles" else i, start, dir, 2.6 if cal >= 2.0 else 1.8)
		if slot == "pintles":
			_pylon_case(i, start, dir, 1.7)
		if slug:
			_sabot(start, dir, player.vel, fp != null and fp.is_visible_in_tree())
			if not SlugFx.old:
				slug_fx.muzzle(start, dir, 1.0 if fp != null and fp.is_visible_in_tree() else 0.85, player.vel, true)
	else:
		_flash(start, cal, player.vel)
	if slot == "pintles" and model:
		model.fire_pintle(i, MechModel.GUN_HEAT_SHOT if cal < 1.5 else MechModel.GUN_HEAT_SLUG)
	if model and not paint:  # (the machine itself takes the blow back: a lean into a burst, a heave on the big guns, the slug rocks it)
		model.impact(0.015 if cal < 1.5 else (0.12 if cal < 2.0 else (0.6 if slug else 0.3)), Vector3((-0.3 if i == 0 else 0.3), 0.0, -1.0))
	last_slot = slot
	last_gun = i
	fired.emit(cal)
	if sfx and paint:
		sfx.play("paint_shot", 1.0, 0.07)  # (the TSF-sized marker: a pneumatic thump and hiss)
	elif sfx and not ((rifle or (slot == "pintles" and pylon_t87(i) and cal < 1.5)) and fx.has_audio):
		if String(g["sound"]) == "ap_cannon" and cal < 2.0 and fx.heavy("ac57", 3.0, cal, i):
			pass  # (the 57 mm: its own report on your guns' bus, louder than the 36, under the 120; tools/make_autocannon.py)
		elif slug and fx.heavy("slug120" if SlugFx.old else SlugFx.REPORT, 6.0, cal, i):
			pass  # (the slug: the biggest report in the game, on this frame: crack, chest thump, the breech's shove, the rolling tail; tools/make_slug120.py)
		elif String(g["sound"]) == "ap_cannon" and fx.heavy("ac120", 4.5, cal, i):
			pass  # (the 120 mm, the loudest: a huge blast, the sub-bass thump, a long rolling thunder)
		elif String(g["sound"]) == "ap_cannon":
			# The 120 mm (the Developer 2026-10-15: "real WALLOP"): the new report (ac120: crack, a
			# concussive boom with a sub-bass layer, the breech's clank, a rolling echo) with the old
			# cannon's boom pitched well down under it for more weight.
			if sfx.has("ac120"):
				sfx.play("ac120", 4.0, 0.05)
				sfx.play("cannon", -3.0, 0.04, 0.0, 0.6)
			else:
				sfx.play("ap_cannon", 5.0, 0.04)
				sfx.play("cannon", 1.0, 0.04, 0.0, 0.72)
		else:
			sfx.play(String(g["sound"]), 0.0 if cal > 1.5 else -1.0)
	var kick := float(gs.get("kick", 1.0))  # (a mod's: the arm's kick, the seat's shake and the view's ride; never the aim)
	if fp:
		fp.kick(slot, i, 0.7 * kick if rifle else (1.4 if slug else 0.35 * cal))
	if cockpit:
		if cal < 1.5:
			# (36 mm: a steady buzz, not a build-up: each round tops the shake up to FIRE_SHAKE at most,
			# so four guns held down settle there instead of climbing to the cap; playtest 2026-10-15)
			cockpit.jolt(clampf(FIRE_SHAKE - cockpit.trauma, 0.0, FIRE_JOLT * cal * cal * kick))
		else:
			cockpit.jolt(0.75 if slug else 0.03 * cal * cal * (2.2 if pen > 0.0 else 1.0))  # (the 120 mm slams the seat; the slug hardest of all)
		var vk: Vector2 = VIEW_KICK.get(gk, VIEW_KICK["hand36"])
		cockpit.recoil(vk.x * kick, vk.y * kick, -1.0 if i == 0 else 1.0)
		if pen > 0.0 and not rifle:
			cockpit.muzzle_flash(4.5 if slug else 3.5)


## THE EXTRA PYLON ARMS (AuxPylons.tick): one round off extra arm j, `from` its muzzle (absolute), along `bore`; the gun's numbers, on AUTO
## its FCS profile's spread on top. Heard and flashed as a pylon gun of its side (RifleFx's guns 2 / 3; the 57 mm's report). A mod gun's
## "projectile" isn't used here (the shot wire's sources are full): its plain round, its pellets.
func shoot_aux(j: int, g: Dictionary, from: Vector3, bore: Vector3, auto_s: bool, prof: Dictionary) -> void:
	var side := int((aux.arms[j] as Dictionary)["side"]) if aux != null and j < aux.arms.size() else clampi(j, 0, 1)
	var gs: Dictionary = g.get("gs", NO_STATS)
	var cal := float(g["cal"])
	var spread := float(g["spread"]) + (float(prof.get("spread", 0.0)) if auto_s else 0.0)
	var lag := Vector3.ZERO
	if drawn_at.is_finite():
		lag = (player.prev_pos - drawn_at).limit_length(30.0)
	var start := from + lag
	var speed := float(gs.get("speed", BULLET_SPEED))
	var dir := _spread_dir(bore, spread)
	var v := launch(dir, player.vel, speed)
	var pen := float(g.get("pen", 0.0))
	var pellets := int(gs.get("pellets", 1)) if SimBout.live == null and TsfFight.live == null else 1
	for k in pellets - 1:
		_spawn(start, launch(_spread_dir(bore, spread), player.vel, speed), float(g["dmg"]), 0.0, cal, true, player.slot, Color(0, 0, 0, 0), 2.2, pen)
	_spawn(start, v, float(g["dmg"]), 0.0, cal, true, player.slot, Color(0, 0, 0, 0), 2.2, pen)
	Net.send_shot(player.slot, start, v if pellets == 1 else launch(bore, player.vel, speed), cal, AP_NET if pen > 0.0 else 0.0)
	Game.add_stat(player.slot, "shots", pellets)
	if cal < 1.5:
		if _seated():
			_seat_flash(start, dir, true, player.vel)
		else:
			_rifle_flash(start, dir, 0.85, player.vel)
		fx.player_shot(2 + side, start, false, dir, Equipment.sound_takes(gs["snd_fire"]) if gs.has("snd_fire") else [])
		fx.ground_blast(2 + side, start, dir, 1.0)
		if sfx and not fx.has_audio:
			sfx.play(String(g.get("sound", "rifle")), -1.0)
	else:
		_ap_blast(start, dir, 0.5, player.vel)
		fx.muzzle_puff(start, dir, 2.0)
		fx.ground_blast(4 + side, start, dir, 1.8)
		if sfx and not fx.heavy("ac57", 3.0, cal, side):
			sfx.play("ap_cannon", 3.0, 0.04)
	if model:
		model.impact(0.01 if cal < 1.5 else 0.08, Vector3((-0.3 if side == 0 else 0.3), 0.0, -1.0))
	fired.emit(cal)
	if cockpit:
		cockpit.jolt(clampf(FIRE_SHAKE - cockpit.trauma, 0.0, FIRE_JOLT * cal * cal * float(gs.get("kick", 1.0)) * 0.6))


## One live round off an A-10 rotary (A10Guns.tick: at speed, BUNDLE rounds' worth): its roar is the gun's loop. `at` (absolute): PINTLE AUTO's
## mark, the round along the barrels on to it (A10Guns.auto_dir); INF: on the reticle.
func shoot_a10(i: int, g: Dictionary, at := Vector3.INF) -> void:
	var lag := Vector3.ZERO
	if drawn_at.is_finite():
		lag = (player.prev_pos - drawn_at).limit_length(30.0)
	var start: Vector3 = a10.muzzle(i) + Game.origin + lag
	var dir := _spread_dir(a10.auto_dir(i, start, at) if at.is_finite() else _lay(start, BULLET_SPEED), float(g["spread"]))
	var v := launch(dir, player.vel, BULLET_SPEED)
	_spawn(start, v, float(g["dmg"]), 0.0, float(g["cal"]), true, player.slot, Color(0, 0, 0, 0), 2.2)
	_tracers[_tracers.size() - 1]["sc"] = float(_tracers[_tracers.size() - 1]["sc"]) * 1.8
	add_ghosts(_tracers[_tracers.size() - 1], mini(_ghost_lv, A10Guns.BUNDLE - 1), 1.0 / A10Guns.RATE)  # (the rounds between the live ones, drawn)
	Net.send_shot(player.slot, start, v, float(g["cal"]), 0.0)
	Game.add_stat(player.slot, "shots", 1)
	_rifle_flash(start, dir, 0.85, player.vel)
	fx.silent_round(2 + i, start, dir)
	fx.ground_blast(2 + i, start, dir, 1.6)
	if model:
		model.impact(0.02, Vector3((-0.3 if i == 0 else 0.3), 0.0, -1.0))
	last_slot = "pintles"
	last_gun = i
	fired.emit(float(g["cal"]))
	if cockpit:
		cockpit.jolt(clampf(FIRE_SHAKE * 1.6 - cockpit.trauma, 0.0, FIRE_JOLT * 1.5))


## A wingman's burst at a target (no ammo bookkeeping; heard from a distance). The rounds
## carry the shooter's velocity (`carry`, else that slot's wingmate's own).
func wingman_fire(from: Vector3, at: Vector3, dmg: float, slot := 2, carry := Vector3.INF) -> void:
	if Wingman._fire_log:
		var dd := from.distance_to(at)
		var los := Wingman.los_exact(from, at)
		Wingman.fire_stats["scripted"] += 1
		if dd > Wingman.RIFLE_R:
			Wingman.fire_stats["s_far"] += 1
		if not los:
			Wingman.fire_stats["s_nolos"] += 1
		LogBatch.out("WINGFIRE scripted slot=%d d=%.0f los=%s" % [slot, dd, "Y" if los else "N"])
	if Wingman._arc_log:
		for w in Game.wing:
			if w is Wingman and int(w.slot) == slot:
				var l: Vector3 = (w as Wingman).hull_basis().inverse() * (at - from).normalized()
				var ok := arc_ok(l, false, w.noe, (w as Wingman).yaw_limit())
				Wingman.arc_stats["scripted"] += 1
				if not ok:
					Wingman.arc_stats["s_out"] += 1
				LogBatch.out("FIREARC scripted %s yaw=%+.0f pitch=%+.0f arc=%s" % [w.callsign, rad_to_deg(atan2(-l.x, -l.z)), rad_to_deg(asin(clampf(l.y, -1.0, 1.0))), "Y" if ok else "N"])
	var dir := (at - from).normalized() + Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * 0.03
	if not carry.is_finite():
		carry = Vector3.ZERO
		for w in Game.wing:
			if "slot" in w and int(w.slot) == slot and "vel" in w:
				carry = w.vel
	var v := launch(dir.normalized(), carry)
	_spawn(from, v, dmg, 0.0, 1.0, false)
	Net.send_shot(slot, from, v, 1.0, 0.0)
	_distant_rifle(slot, from, RIFLE_DB)


## An AI wingman's round: the same gun stats as the player's, real damage. `port`: the rifle's
## [ejection port (absolute), side, bore] for its spent case, if it's a rifle round.
func ai_fire(from: Vector3, dir: Vector3, gun: Dictionary, slot: int, port: Array = [], carry := Vector3.ZERO) -> void:
	var own_gun: bool = gun.has("own")  # (Wingman.rgun: a mod's hand gun, by its own numbers)
	var speed := float(gun.get("speed", BULLET_SPEED)) if own_gun else BULLET_SPEED
	var v := launch(dir, carry, speed)  # (`carry`: the shooter's velocity, which the round inherits)
	var pen := float(gun.get("pen", 0.0))
	var slug := bool(gun.get("slug", false))  # (an AI pilot's 120 mm: the player's rules, its kills its own)
	var pellets := int(gun.get("pellets", 1)) if own_gun else 1
	for k in pellets - 1:
		_spawn(from, launch(_spread_dir(dir, float(gun["spread"])), carry, speed), float(gun["dmg"]), 0.0, float(gun["cal"]), false, slot, Color(0, 0, 0, 0), 2.2, pen)
	_spawn(from, v, float(gun["dmg"]), float(gun.get("splash", 0.0)), float(gun["cal"]), false, slot, Color(0, 0, 0, 0), 2.2, pen, slug)
	Net.send_shot(slot, from, v, float(gun["cal"]), AP_NET if pen > 0.0 and not own_gun else float(gun.get("splash", 0.0)))
	Game.add_stat(slot, "shots", pellets)
	if _spread_log and own_gun:
		LogBatch.out("AIROUND slot %d pellets %d speed %.0f dmg %.2f spread %.4f sound %s" % [slot, pellets, speed, float(gun["dmg"]), float(gun["spread"]), gun.get("snd_fire", "the game's")])
	var heavy := (gun.has("splash") or pen > 0.0) and not own_gun
	var sg := _seat_gun(slot, from) if slug or heavy else []
	var fl: Vector3 = from if sg.is_empty() else sg[0]
	if slug:
		_ap_blast(fl, dir, 0.75, carry)
		_sabot(fl, dir, carry, false)
		if not SlugFx.old:
			slug_fx.muzzle(fl, dir, 0.75, carry, false)
	if heavy:
		_flash(fl, float(gun["cal"]), carry)
		if _rich == 1:
			fx.other_puff(fl, dir, 3.5 if float(gun["cal"]) >= 2.0 else 2.0)  # (the 57 / 120 mm's smoke: rich only)
		if sfx and player:
			if Game.gun_audio:
				Game.gun_audio.play(slot, "slug120" if slug and not SlugFx.old else "cannon", CANNON_DB, from, 200.0)
			else:
				sfx.play("ap_cannon" if pen > 0.0 else "cannon", -6.0, 0.08, from.distance_to(player.pos), 1.0, 200.0)
	else:
		_other_rifle(from, dir, port, carry, slot)
		_distant_rifle(slot, from, RIFLE_DB, String(gun.get("snd_fire", "")))


## Another machine's rifle round where we can see it: the flash, and its case if it's near.
func _other_rifle(from: Vector3, dir: Vector3, port: Array, carry: Vector3, slot: int) -> void:
	var sg := _seat_gun(slot, from)
	if not sg.is_empty():  # (watched from its cockpit: as your own from the seat)
		from = sg[0]
		_seat_flash(from, dir, sg[1], seat_vel)
	else:
		# (Seen from further off than our own: a little bigger than the model's scale so it reads.)
		_rifle_flash(from, dir, 0.75, carry)
	if _rich == 1:
		fx.other_puff(from, dir, 1.0)  # (PARTICLES FULL: the wing's 36 mm smoke too, every few rounds, capped: RifleFx)
	if not port.is_empty() and player and (port[0] as Vector3).distance_squared_to(player.pos) < 300.0 * 300.0 and randf() < 0.6:
		fx.eject(port[0], port[1], port[2], carry, 0.6)


## SPECTATING from a machine's cockpit (Spectate._kit_tick; -1: nobody's): its guns are drawn by the seat's own kit, about twice as far
## ahead of the eye as the hidden model's. A flash at the model's muzzle filled the view (a player's report 2026-12-25, 0.7.11).
var seat_slot := -1
var seat_kit: FpArms = null
var seat_vel := Vector3.ZERO


## The gun a watched machine's round left `from` by, as the seat draws it: [its muzzle, a pylon's]. [] when it's not watched from the seat.
func _seat_gun(slot: int, from: Vector3) -> Array:
	if slot != seat_slot or not is_instance_valid(seat_kit) or not seat_kit.is_visible_in_tree() or not is_instance_valid(seat_kit.watch):
		return []
	var mm := seat_kit.watch
	var at := from - Game.origin
	var best := 0
	var bd := INF
	for g in (4 if mm.pintles_deployed() > 0.5 else 2):  # (0 / 1 the hands, 2 / 3 the pylons)
		var d := at.distance_squared_to(mm.rifle_muzzle(g) if g < 2 else mm.pintle_muzzle(g - 2))
		if d < bd:
			bd = d
			best = g
	if bd > 16.0 and mm.style_state.has("aux"):
		return [from, true]  # (THE EXTRA PYLON ARMS: its own muzzle)
	return [seat_kit.muzzle("arms" if best < 2 else "pintles", best % 2), best >= 2]


## Other machines' rifles heard at a distance: at most ~14 rounds a second each (two guns at full
## rate would otherwise eat the whole sound pool), with the old single-shot takes as a fallback.
## `own`: a mod gun's own report (Equipment, "snd_fire"), else the 36 mm's.
func _distant_rifle(slot: int, from: Vector3, db: float, own := "") -> void:
	if sfx == null or player == null:
		return
	var now := Time.get_ticks_msec()
	if now - int(_snd_ms.get(slot, -1000)) < 70:
		return
	_snd_ms[slot] = now
	if own != "" and Game.gun_audio:
		Game.gun_audio.play(slot, "own:" + own, db, from)
		return
	# A 36 mm rifle is loud: it carries (about -7 dB at 200 m, -16 dB at a kilometre), from where it is.
	if Game.gun_audio and sfx.has("ar_shot"):
		Game.gun_audio.play(slot, "ar_shot", db, from)
	else:
		sfx.play("ar_shot" if sfx.has("ar_shot") else "rifle", db, 0.08, from.distance_to(player.pos), 1.0, 160.0)


## Another machine's shot: drawn and heard here, but harmless (the host settles hits).
## `own`: the numbers of the mod's hand gun it left ({}: the game's). Everyone in the game has the same equipment (Version.wire "eq"),
## so its pellets, its penetration and its sound are worked out here from the one shot on the wire.
func remote_shot(from: Vector3, vel: Vector3, cal: float, splash: float, slot := 0, port: Array = [], own: Dictionary = NO_STATS) -> void:
	if A10Guns.watch.has(slot):
		A10Guns.hear(slot, from)  # (another player's A-10: the rotary it left spins and heats here, RemotePilot)
	if not own.is_empty():
		var n := int(own.get("pellets", 1))
		if n > 1 and player != null and from.distance_squared_to(player.pos) > COSMETIC_TRACE_R * COSMETIC_TRACE_R:
			n = 1  # (a pattern nobody could make out from here)
		var tint := TINT_REMOTE if Net.is_human(slot) else Color(0, 0, 0, 0)
		var cone := float(own.get("spread", LOADOUTS["STRIKER"]["arms"][0]["spread"]))
		for k in n:
			_spawn(from, vel if n == 1 else _spread_dir(vel.normalized(), cone) * vel.length(), 0.0, 0.0, cal, false, 0, tint, 2.2, float(own.get("pen", 0.0)))
		_other_rifle(from, vel.normalized(), port, Vector3.ZERO, slot)
		_distant_rifle(100 + slot, from, RIFLE_DB, String(own.get("snd_fire", "")))
		if _spread_log:
			LogBatch.out("REMOTE ROUND slot %d pellets %d speed %.0f cone %.4f sound %s at %.0f m" % [slot, n, vel.length(), cone, own.get("snd_fire", "the game's"), from.distance_to(player.pos) if player else -1.0])
		return
	var ap := splash >= AP_NET - 0.5  # (Net's splash byte 255: an AP slug, no burst)
	if ap:
		splash = 0.0
	var slug := ap and cal >= 2.0  # (the 120 mm: only the slug is fired at that calibre now)
	_spawn(from, vel, 0.0, splash, cal, false, 0, TINT_REMOTE if Net.is_human(slot) and not ap else Color(0, 0, 0, 0), 2.2, ((1.0 if cal >= 2.0 else float(AC57_PINTLE["pen"])) if ap else 0.0), slug)  # (a slug's copy spends its own energy: it stops where the real one does)
	var sg := _seat_gun(slot, from) if splash > 0.0 or cal >= 1.5 or ap else []
	var fl: Vector3 = from if sg.is_empty() else sg[0]
	var fv := Vector3.ZERO if sg.is_empty() else seat_vel
	if slug and player and from.distance_squared_to(player.pos) < SPARK_R * SPARK_R:
		_ap_blast(fl, vel.normalized(), 0.75, fv)
		_sabot(fl, vel.normalized(), fv, false)
		if not SlugFx.old:
			slug_fx.muzzle(fl, vel.normalized(), 0.75, fv, false)
	if ap:
		splash = 0.01  # (below: flashed and heard as the 120 mm, its near/far takes the AP gun's)
	if splash > 0.0 or cal >= 1.5:
		_flash(fl, cal, fv)
		if sfx and player:
			if Game.gun_audio and splash > 0.0:
				Game.gun_audio.play(100 + slot, "slug120" if slug and not SlugFx.old else "cannon", CANNON_DB, from, 200.0)  # another player's 120 mm
			else:
				sfx.play("cannon" if splash > 0.0 else "rifle", -12.0, 0.08, from.distance_to(player.pos))
	else:
		_other_rifle(from, vel.normalized(), port, Vector3.ZERO, slot)
		_distant_rifle(100 + slot, from, RIFLE_DB)


const CLINGER_LEAD := 5.0
## Does this round hit a BETA clinging to a wingmate or an allied vehicle (a bus)? If so it's knocked off (killed).
func _shoot_clinger(a: Vector3, b: Vector3) -> bool:
	for entry in Game.clingers:
		var pt: Vector3 = entry[1]
		var ab := b - a
		var t := clampf((pt - a).dot(ab) / maxf(ab.length_squared(), 0.001), 0.0, 1.0)
		if (a + ab * t).distance_to(pt) < 3.5:  # (a Tank-class, 3.5 m)
			if Game.gore:
				Game.gore.burst(pt, 1.6, Color(0.62, 0.14, 0.1), 16)
			if Game.swarm.authority:
				Game.swarm.shake_off(int(entry[0]), 1)
			else:
				Net.request_shake(1, int(entry[0]))
			Game.clingers.erase(entry)
			return true
	return false


## The fire control lays the bore so that muzzle velocity plus the shooter's own velocity
## (`carry`, which every round inherits) runs along `dir`: a fixed point under the reticle is
## still hit (sooner flying at it, later flying away), but in the shooter's own frame the
## stream leaves at an angle and hangs back, and curves away behind as it turns: the stream
## of a fighter's gun. Returns the round's world velocity. (Faster sideways than the round:
## just added.)
static func launch(dir: Vector3, carry: Vector3, speed := BULLET_SPEED) -> Vector3:
	var a := dir.dot(carry)
	var disc := a * a - carry.length_squared() + speed * speed
	if disc <= 0.0:
		return dir * speed + carry
	return dir * (a + sqrt(disc))


## A mod's projectiles (list item 32): ProjectilePass, made at the first one fired here or seen from another machine.
func projectiles() -> ProjectilePass:
	if _pj == null:
		_pj = ProjectilePass.new(self)
		add_child(_pj)
	return _pj


## (main._warmup, the mission's first frame) A gun or a rack of a mod's fitted here whose projectile ProjectilePass flies: the pass
## made now, the projectile's model with it, for the warm-up's sweep to draw once. Made at the first shot it cost that tick 33-44 ms
## (the smoke's shader and pool, the beams' material: a salvo's first missile, 2026-12-21). None fitted: nothing made, nothing paid.
## `m`: the player's machine (`model` isn't set yet on the first frame). `others`: the other humans' machines (main's remotes): a
## rival's or a mate's missile drawn here as a copy made the pass on its first sight too.
func warm_projectiles(m: MechModel, others: Array = []) -> void:
	var pks: Array = []
	for slot in ["arms", "pintles"]:
		for g in guns[slot]:
			if slot == "pintles" and not g.has("mod"):
				continue
			var pk = (g.get("gs", NO_STATS) as Dictionary).get("pj")
			if pk is ProjectileKind and not (pk as ProjectileKind).plain and not pks.has(pk):
				pks.append(pk)
	if m != null and m.style_state.has("racks_p"):  # (the racks: as PauldronRack.make finds them)
		var rk = Equipment.item("racks", String(m.livery.get("rack", ""))).get("pj")
		if rk is ProjectileKind and not pks.has(rk):
			pks.append(rk)
	for rp in others:
		if is_instance_valid(rp) and rp.model != null:
			for src in [0, 1, ProjectilePass.SRC_RACK, ProjectilePass.SRC_PYLON, ProjectilePass.SRC_PYLON + 1]:
				var pk := ProjectilePass.kind_of(rp.model.livery, src)
				if pk != null and not pk.plain and not pks.has(pk):
					pks.append(pk)
	if pks.is_empty():
		return
	var t0 := Time.get_ticks_usec()
	var pp := projectiles()
	for pk in pks:
		pp.prepare(pk)
	if "--pjlog" in OS.get_cmdline_user_args():
		LogBatch.out("PJ WARM %d kind(s) of a mod's projectile ready before the first shot, in %.1f ms" % [pks.size(), (Time.get_ticks_usec() - t0) / 1000.0])


## THE MISSILE FIRE CONTROL (MissileLock), made at a launcher's first press.
func missile_lock_get() -> MissileLock:
	if missile_lock == null:
		missile_lock = MissileLock.new(self)
	return missile_lock


## A mod's missile gun, fired by hand (a hand's, or a pylon's off PINTLE AUTO): its trigger goes through MissileLock. Not in the
## paint match, the simulator's bout or THE TSF FIGHT (they fire the game's round: _shoot).
func _ml_gun(slot: String, g: Dictionary) -> bool:
	var pj = (g.get("gs", NO_STATS) as Dictionary).get("pj")
	return pj != null and pj.kind == ProjectileKind.MISSILE and (slot == "arms" or g.has("mod")) and not paint_mode() \
		and SimBout.live == null and TsfFight.live == null


## A missile gun's trigger (MissileLock): pulled, the seeker up (its locks at most: the rounds in its magazine, unless its "lock"
## says); let go, a round a lock, at the gun's rate; let go with no lock (a tap), one round at what the reticle's on, as
## before. True while its salvo has a round to go.
func _ml_trigger(slot: String, i: int, g: Dictionary, pulled: bool) -> bool:
	var src := (MissileLock.SRC_HAND if slot == "arms" else MissileLock.SRC_PYLON) + i
	var q: Array = _ml_q[src]
	if not gun_ok(slot, i) or (slot == "arms" and melee_hand(i)):  # (holstered, a blade or the shield in that hand, its arm gone: nothing armed, nothing owed)
		_ml_held[src] = 0
		q.clear()
		return false
	_ml_seen |= 1 << src
	var was := _ml_held[src] != 0
	_ml_held[src] = 1 if pulled else 0
	if int(g["left"]) <= 0 or float(g.get("reload", 0.0)) > 0.0:
		q.clear()  # (the magazine out mid-salvo: the rest isn't owed after the reload)
	if pulled and not was:
		if q.is_empty() and int(g["left"]) > 0 and float(g.get("reload", 0.0)) <= 0.0:
			var pk: ProjectileKind = g["gs"]["pj"]
			missile_lock_get().press(src, pk, pk.lock, int(g["left"]))
	elif was and not pulled and missile_lock != null and missile_lock.holds(src):
		var locks: Array = missile_lock.release(src)
		q.clear()
		if locks.is_empty():
			q.append([])
		else:
			for k in mini(locks.size(), int(g["left"])):
				q.append(locks[k])
	return not q.is_empty()


## The launchers whose trigger wasn't read this tick (SAFE, IFF, a lock, down): their seeker dropped, their salvo too.
func _ml_drop_unseen() -> void:
	for s in range(1, 5):
		if _ml_seen & (1 << s) == 0:
			_ml_held[s] = 0
			(_ml_q[s] as Array).clear()
	if missile_lock != null:
		missile_lock.keep_only(_ml_seen | ((1 << MissileLock.SRC_RACK) if pauldron != null else 0))


## `tint`: the streak's glow colour (alpha 0: by who fired it). A full pool still flies (and
## hits) the round, just undrawn.
## `pen` > 0: an AP slug with that much energy (no burst: it goes on through what it hits).
## `slug`: the 120 mm APFSDS dart (ALT_120: SLUG_DMG into every BETA it reaches, SLUG_COST to go through).
func _spawn(start: Vector3, vel: Vector3, dmg: float, splash: float, cal: float, mine: bool, by := 0, tint := Color(0, 0, 0, 0), life := 2.2, pen := 0.0, slug := false) -> void:
	var heavy := splash > 0.0 or pen > 0.0
	var paint := Prologue.live != null and Prologue.live.paint_on  # (Prologue II's marker rounds: scripts/prologue.gd)
	if paint and tint.a <= 0.0:
		tint = Prologue.live.tint(by)
	var pool = _shell_pool if heavy else _rifle_pool
	# Not drawn until its first move (a zero-brightness transform): it then grows out of the muzzle.
	var slot: int = pool.take(Transform3D(Basis().scaled(Vector3.ONE * 0.0001), start))
	if slot >= 0:
		if tint.a <= 0.0:
			tint = TINT_SLUG if pen > 0.0 else (TINT_SHELL if heavy else (TINT_OWN if mine else TINT_WING))
		(pool.mm as MultiMesh).set_instance_color(slot, tint)
	# pen: energy left; s0 / s1: the last two BETA it went through (not hit again); n: how many;
	# passed: its crack past the pilot already played (another machine's slug).
	var wat := Vector3.INF  # where it meets THE SEAWALL's concrete or a Hive's spire, if it does (_wall_end)
	if SeawallSite.current != null:
		# (a pilot's round, or another machine's drawn: the concrete exactly; the army's own guns, by 0, by their own line as before)
		var wl: float = SeawallSite.current.round_life(start, vel, life, mine or by > 0 or dmg <= 0.0)  # (THE SEAWALL: rounds stop at the wall, the Developer 2026-11-06: "wall in general ... needs proper collision")
		if wl < life:
			life = wl
			wat = start + vel * wl
	if HiveSpireShape.current != null:  # (a Hive's spire stops every round, the army's too, 2026-12-24)
		var ht: float = HiveSpireShape.current.cut(start, start + vel * life)
		if ht >= 0.0:
			life = maxf(life * ht, 0.02)
			wat = start + vel * life
	_tracers.append({"slot": slot, "pool": pool, "pos": start, "start": start, "vel": vel, "life": life, "max": life, "age": 0.0,
		"dmg": dmg, "splash": splash, "mine": mine, "by": by, "sc": 0.6 + cal * 0.4, "cal": cal, "heavy": heavy,
		"pen": pen, "s0": -1, "s1": -1, "n": 0, "k": 0, "sid": _ap_seq, "passed": mine or pen <= 0.0, "paint": paint, "slug": slug and pen > 0.0, "big": false, "blown": false, "sim": SimBout.live != null, "tsf": TsfFight.live != null,
		"thru": THRU_TANKS if cal < 1.5 and not heavy and not paint else 0})
	if wat.is_finite():
		_tracers[_tracers.size() - 1]["wat"] = wat
	if pen > 0.0:
		_ap_seq += 1


## A round whose life ran out at np: on THE SEAWALL's concrete or a Hive's spire (_spawn's "wat")? Then it strikes it as a building's wall (2026-12-24:
## it only vanished there, up the face), nothing hurt of the wall. False: it ran out in the air.
func _wall_end(t: Dictionary, np: Vector3, v: Vector3) -> bool:
	if not t.has("wat") or float(t["life"]) > 0.0 or np.distance_squared_to(t["wat"]) > 1600.0:  # (an army gun's round: its life cut again, short of it)
		return false
	var dir := v.normalized()
	var at: Vector3 = t["wat"] - dir * 0.5
	if float(t["pen"]) > 0.0 and t["mine"] and not _small_slug(t):
		if not _slug_main(t, at, dir, "building"):
			_slug_flash(at, dir)
		_slug_wallop(at, dir, "building")
		return true
	_impact(at, float(t["splash"]), float(t["dmg"]) if t["mine"] or int(t["by"]) > 0 else 0.0, int(t["by"]))
	_burn_out(at, v, t["heavy"])
	if sfx and float(t["splash"]) > 0.0:
		Game.boom.play_explosion("shell" if float(t["splash"]) >= 10.0 else "small", at)
	elif sfx and t["mine"] and randf() < 0.35:
		sfx.play("ground_hit", -14.0, 0.12, at.distance_to(player.pos))
	return true


## THE 36 mm THROUGH A TANK-CLASS (the Developer 2026-12-14: "for all 36mm guns can they get a bit of punch through vs tank
## class, tankies are small"): a 36 mm round (any gun's, anyone's) goes through THRU_TANKS Tank-class and on, what's left
## of it THRU_TANK_K of its damage; the next BETA it meets, of any kind, stops it. Not the far mass, not the hive's tunnels.
const THRU_TANKS := 1
const THRU_TANK_K := 0.6


## The round into Tank-class `c` at `hp` and out of its far side: the hit as any 36 mm's, then the round marked to go on
## (t["s0"]: not hit again).
func _thru_tank(t: Dictionary, v: Vector3, c: Dictionary, hp: Vector3) -> void:
	var swarm: Swarm = Game.swarm
	var dir := v.normalized()
	var id := int(c["id"])
	var at: Vector3 = Swarm.bpos(c) + Vector3(0, 1.5 + float(Swarm.blift_or(c, 0.0)), 0)
	var alive_was: bool = Swarm.balive(c)
	var ws_was := int(c.get("ws", 0))
	if float(t["dmg"]) > 0.0:
		swarm.hit(c, float(t["dmg"]), dir, int(t["by"]), hp)
	else:
		swarm.react(c, dir, 1.0)  # (another machine's round: the host's to settle)
	if t["mine"] and player:
		flesh.hit("tank", at.distance_to(player.pos), alive_was and not Swarm.balive(c), int(c.get("ws", 0)) != ws_was)
	_impact(at, 0.0, float(t["dmg"]), int(t["by"]))
	if Game.gore:
		Game.gore.spurt(at, dir, 1.0)
	t["thru"] = int(t["thru"]) - 1
	t["dmg"] = float(t["dmg"]) * THRU_TANK_K
	t["s1"] = t["s0"]
	t["s0"] = id


## A round striking a Destroyer inside its crest's frontal arc (Swarm.frontal) glances off
## (Swarm.hit already gives it no damage): sparks where it struck the crest, the round skipping
## away, a ricochet whine. A 120 mm shell doesn't burst: a big flash and spark shower, the
## shell visibly skipping off up and away, and a heavy CLANG. Sounds are rate-limited so a
## full burst doesn't stack them; other machines' rounds get a cheaper version of the cue.
## `at` is where the round struck it (Swarm.hit_point). Low on the legs it goes in (_weak_hit).
func _ricochet(c: Dictionary, v: Vector3, t: Dictionary, at: Vector3) -> bool:
	if Swarm.bkind(c) != "destroyer":
		return false
	var dir := v.normalized()
	if Swarm.d_zone(c, at, dir) != "crest":
		return false  # into a leg, its belly, a flank under the leaves or its bare back: it goes in (v12: off the crest's leaves from any side)
	# Where it struck the shield: sparks there, the round glancing off along its curve.
	var cp := Swarm.crest_point(c, at)
	var crest: Vector3 = cp[0]
	var n: Vector3 = cp[1]
	var heavy: bool = t["heavy"]
	var mine: bool = t["mine"]
	var bounce := dir.bounce(n)
	var now := Time.get_ticks_msec()
	if heavy:
		_puff(crest, _flash_mat, 7.5, 0.14)
		_puff(crest + n * 1.5, _flash_mat, 4.0, 0.3)
		_puff(crest + n * 2.0, _puff_mat, 3.0, 0.6)
		if Game.gore:
			for k in (18 if mine else 7):
				var d := (bounce + n * 0.4 + Vector3(randf_range(-0.7, 0.7), randf_range(0.0, 0.8), randf_range(-0.7, 0.7))).normalized()
				Game.gore.spark(crest, d * randf_range(18.0, 45.0))
		# The shell skipping off, up and to the side (harmless now).
		var side := n.cross(Vector3.UP).normalized() * randf_range(-0.35, 0.35)
		var out := (bounce + Vector3.UP * 0.35 + side).normalized()
		_spawn(crest + out * 2.5, out * v.length() * 0.6, 0.0, 0.0, float(t["sc"]) * 2.5 - 1.5, false, 0, TINT_SHELL, 1.0)
		if sfx and now - _clang_ms > 220:
			_clang_ms = now
			sfx.play("crest_clang" if sfx.has("crest_clang") else "claw_hit", -2.0 if mine else -8.0, 0.08, crest.distance_to(player.pos) if player else 0.0)
	else:
		_puff(crest, _flash_mat, 2.4 if mine else 1.6, 0.07)
		if Game.gore:
			for k in (6 if mine else 2):
				var d := (bounce + Vector3(randf_range(-0.5, 0.5), randf_range(0.0, 0.6), randf_range(-0.5, 0.5))).normalized()
				Game.gore.spark(crest, d * randf_range(15.0, 35.0))
		if mine and randf() < 0.6:  # the round itself glancing away, harmless
			var out := (bounce + Vector3(randf_range(-0.25, 0.25), randf_range(0.0, 0.3), randf_range(-0.25, 0.25))).normalized()
			_spawn(crest + out * 1.5, out * v.length() * 0.55, 0.0, 0.0, 0.0, false, 0, TINT_SPARK, 0.6)
		if sfx and now - _ric_ms > (70 if mine else 160):
			_ric_ms = now
			sfx.play("ricochet" if sfx.has("ricochet") else "claw_hit", -8.0 if mine else -13.0, 0.15, crest.distance_to(player.pos) if player else 0.0)
	if _rlog:
		var rel: Vector3 = at - Swarm.bpos(c)
		LogBatch.out("RICOCHET %s %s at crest (%.1f up, %.1f ahead; struck %.1f up, %.1f across) hp %.1f" % ["120mm" if heavy else "36mm", "mine" if mine else "other",
			crest.y - Swarm.bpos(c).y, (crest - Swarm.bpos(c)).dot(Vector3(-sin(float(Swarm.byaw(c))), 0, -cos(float(Swarm.byaw(c))))),
			rel.y, rel.dot(Vector3(cos(float(Swarm.byaw(c))), 0, -sin(float(Swarm.byaw(c))))), float(Swarm.bhp(c))])
	return true


var _ric_ms := 0
var _clang_ms := 0
var _rlog := OS.get_cmdline_user_args().has("--dlog")


## A round into a Destroyer's soft leg (Swarm.weak_point, extra damage even from ahead): a
## spurt of blood and pale flesh from the leg itself and a wetter, louder hit than the usual
## body hit, so you learn where to aim. `at` is where it entered the hit volume; the spurt
## moves on along the round's line to the legs.
## `leg` false: into its bare back or flanks (Swarm.back_point): the spurt is where it struck.
func _weak_hit(c: Dictionary, v: Vector3, t: Dictionary, at: Vector3, to_leg := true) -> void:
	var dir := v.normalized()
	var yaw := float(Swarm.byaw(c))
	var back := Vector3(sin(yaw), 0, cos(yaw))
	var lz := (at - Swarm.bpos(c)).dot(back)
	var dz := dir.dot(back)
	var leg := at
	if not to_leg:
		pass
	elif lz < -8.2 and dz > 0.2:
		leg = at + dir * (-8.2 - lz) / dz  # on under the frill's flare to the front legs
	elif lz > 6.6 and dz < -0.2:
		leg = at + dir * (6.6 - lz) / dz
	var mine: bool = t["mine"]
	var now := Time.get_ticks_msec()
	if Game.gore:
		Game.gore.spurt(leg, dir)
		Game.gore.spurt(leg, -dir * 0.5 + Vector3.UP * 0.4)  # back out of the wound, toward the shooter
		if t["slug"] and not _small_slug(t):
			# (the 120 mm buried in it: the wound blows open up out of its back or haunch, high enough to read; the
			# Developer 2026-11-03: "120mm in a destroyer back doesnt really read well")
			Game.gore.erupt(leg, -dir if to_leg else Vector3.UP, 2.8 if to_leg else 3.2)
		elif t["heavy"] or (mine and now - _weak_ms > 180):
			Game.gore.burst(leg, 1.4 if t["heavy"] else 0.7, Color(0.52, 0.2, 0.2), 6)
		if not t["heavy"]:
			Game.gore.chip(leg, dir, Color(0.56, 0.44, 0.28), 1.3)  # (meat knocked off it under the guns)
	if sfx and (mine or now - _weak_ms > 200):
		sfx.play("hit_flesh", -3.0 if mine else -9.0, 0.12, leg.distance_to(player.pos) if player else 0.0)
		if mine and now - _weak_ms > 260 and sfx.has("gore"):
			sfx.play("gore", -12.0, 0.15, leg.distance_to(player.pos) if player else 0.0)
	if mine or now - _weak_ms > 200:
		_weak_ms = now
	if float(t["splash"]) > 0.0:
		_impact(leg, float(t["splash"]), float(t["dmg"]), int(t["by"]))
	if _rlog:
		var rel: Vector3 = at - Swarm.bpos(c)
		print(("WEAKPOINT %s %s " + ("leg" if to_leg else "back") + " hit (%.1f up, %.1f across) hp %.1f") % ["120mm" if t["heavy"] else "36mm", "mine" if mine else "other",
			rel.y, rel.dot(Vector3(cos(yaw), 0, -sin(yaw))), float(Swarm.bhp(c))])


var _weak_ms := 0


# --- The AP slug going through ---

var _ap_seq := 0  # slugs fired (APSLUG log ids)
var _ap_hit_ms := 0
var _ap_log := OS.get_cmdline_user_args().has("--aplog") or OS.get_cmdline_user_args().has("--auto=apslug")
## Totals (tests / --aplog): slugs ended, BETA gone through or into, and killed (as this machine saw it).
var ap_stats := {"slugs": 0, "hits": 0, "kills": 0, "through": 0}


## THE 120 mm SLUG through the tunnels' BETA, as _penetrate through the surface's: on from the one (i) it has just killed at `from`,
## each costing it SLUG_COST, all of them on the way to `to`. True: energy left, it flies on. A Destroyer-class's crest stops it.
func _slug_through(t: Dictionary, i: int, from: Vector3, to: Vector3, v: Vector3) -> bool:
	var ts := TunnelSwarm.live
	var dir := v.normalized()
	for k in 8:
		t["n"] = int(t["n"]) + 1
		t["pen"] = float(t["pen"]) - float(SLUG_COST.get(ts.kind_of(i), 0.3))
		if float(t["pen"]) < AP_MIN:
			return false
		if float(t["dmg"]) <= 0.0:
			return true  # (another machine's copy: it kills nobody, so the same one would be met again)
		var nx := ts.trace(from, to, AP_R)
		if nx.is_empty():
			return true
		i = int(nx[0])
		var at: Vector3 = nx[1]
		var turned := ts.hit(i, SLUG_DMG, at, dir, int(t["by"]))
		if Game.gore:
			if turned:
				Game.gore.spark(at, -dir * 30.0)
			else:
				Game.gore.spurt(at, dir, 2.0 if ts.kind_of(i) == "grappler" else 1.0)
		if t["mine"] and player:
			flesh.hit(ts.kind_of(i), at.distance_to(player.pos), not ts.is_alive(i), false)
		if turned:
			return false
	return false


## The slug into `c` (what Swarm.trace just found on this step's segment, ending at `np`), then
## on through whatever stands behind it on the same segment. Each BETA it goes through is
## skipped from then on (t["s0"], ["s1"]: the line is traced again from where it went in).
## Returns true once it's stopped: spent, or in a Destroyer. Nothing allocated.
func _penetrate(t: Dictionary, np: Vector3, v: Vector3, c: Dictionary) -> bool:
	var swarm: Swarm = Game.swarm
	var dir := v.normalized()
	var by := int(t["by"])
	var mine: bool = t["mine"]
	var slug: bool = t.get("slug", false)
	for k in 8:
		var hp := swarm.hit_point  # where the line passes closest to its middle (Destroyer: where it goes in)
		var kind: String = Swarm.bkind(c)
		var e := float(t["pen"])
		var big := kind == "grappler" or kind == "destroyer"
		var dmg := float(t["dmg"]) * e * (AP_BIG if big else 1.0)
		var was := float(Swarm.bhp_or(c, 0.0))
		t["n"] = int(t["n"]) + 1
		if slug:
			# THE 120 mm SLUG: dead whatever it strikes while it has energy (a Destroyer-class head on, through its
			# crest), and on through (SLUG_COST). Past one Destroyer-class what's left of it is a spent dart: the big
			# ones behind take AP_DMG of it, the small ones still die (another machine's copy: dmg 0, the same path).
			var zone := Swarm.d_zone(c, hp, dir) if kind == "destroyer" else ""
			if zone == "crest":
				# THE CREST STOPS IT (the Developer 2026-10-27, as the lore has it: the 120 mm bounces off a Destroyer-class's
				# head shell; still a kill in its legs, flank, belly or back): no damage, the dart stops there, sparks and the clang
				_slug_armour(c, hp, dir)
				_slug_main(t, hp, dir, "armour")
				_pen_note(t, c, 0.0, e, was, hp)
				if slug_rec:
					if not slug_hits.has(int(t["sid"])):
						slug_hits[int(t["sid"])] = []
					slug_hits[int(t["sid"])].append([kind, false, false, zone])
				return true
			var lethal := e >= AP_MIN and not (bool(t["big"]) and big)
			dmg = 0.0 if float(t["dmg"]) <= 0.0 else (SLUG_DMG if lethal else AP_DMG * e * (AP_BIG if big else 1.0))
			if dmg > 0.0:
				swarm.hit(c, dmg, dir, by, hp)
			var left := e - float(SLUG_COST.get(kind, 0.3)) if lethal else 0.0
			var through := left >= AP_MIN
			t["pen"] = left
			t["s1"] = t["s0"]
			t["s0"] = int(c["id"])
			var half := float(Swarm.KINDS[kind]["r"]) * 1.3 if kind == "destroyer" else float(Swarm.KINDS[kind]["h"]) * 0.4
			if kind == "destroyer":
				t["big"] = true
				if zone == "crest":
					_slug_armour(c, hp, dir)  # (the crest's plating bursting where it punched in: chips, sparks, the clang)
			# (the main burst: in the first big one, or the one it stops in; a small one out of the others)
			var burst: bool = (big or not through) and _slug_main(t, hp - dir * minf(half, 2.0), dir, "flesh")
			_slug_wound(hp - dir * minf(half, 2.0), hp + dir * half, dir, kind, mine, through, false, burst)  # (the punch-through spray out of the far side)
			if (zone == "back" or zone == "flank") and Game.gore and not _small_slug(t):
				# (into its back or haunch: the wound blows open up out of it, high enough to read over its back; the
				# Developer 2026-11-03: "120mm in a destroyer back doesnt really read well")
				Game.gore.erupt(hp, Vector3.UP if zone == "back" else -dir, 3.2 if zone == "back" else 2.6)
			if mine and player:
				flesh.hit(kind, hp.distance_to(player.pos), was > 0.0 and not bool(Swarm.balive_or(c, false)), true)
			_pen_note(t, c, dmg, e, was, hp)
			if slug_rec:
				if not slug_hits.has(int(t["sid"])):
					slug_hits[int(t["sid"])] = []
				slug_hits[int(t["sid"])].append([kind, was > 0.0 and not bool(Swarm.balive_or(c, false)), through, zone])
			if not through:
				return true
			var nx: Dictionary = swarm.trace(hp, np, AP_R, int(t["s0"]), int(t["s1"]))
			if nx.is_empty():
				return false
			c = nx
			continue
		if kind == "destroyer":
			# It stops in a Destroyer whichever way: off the crest, or buried in its back or legs.
			if dmg > 0.0:
				swarm.hit(c, dmg, dir, by, hp)
			if Swarm.weak_point(c, hp):
				_weak_hit(c, v, t, hp)
				_slug_in(t, hp, dir, kind, mine)  # (buried in it: the 120 mm's gory wallop, the 57's crack-thud)
			elif Swarm.back_point(c, hp, dir):
				_weak_hit(c, v, t, hp, false)
				_slug_in(t, hp, dir, kind, mine)
			elif _ricochet(c, v, t, hp):
				if mine:
					_slug_armour(c, hp, dir, _small_slug(t))  # (off the crest: it still rocks it, and you hear it)
			else:
				_slug_wound(hp, hp, dir, kind, mine, false, _small_slug(t))  # into a flank under the frill
			t["pen"] = 0.0
			_pen_note(t, c, dmg, e, was, hp)
			return true
		if dmg > 0.0:
			swarm.hit(c, dmg, dir, by, hp)
			if mine and kind == "grappler" and bool(Swarm.balive_or(c, false)):
				swarm.knock_g(c, dir, 2.5)  # (a 120 mm that doesn't kill a Grappler knocks it flat)
		var left := e - float(AP_COST.get(kind, 0.3))
		t["pen"] = left
		t["s1"] = t["s0"]
		t["s0"] = int(c["id"])
		var through := left >= AP_MIN
		# Its body along the line: in a little short of the middle, out beyond it.
		var half := float(Swarm.KINDS[kind]["h"]) * 0.4
		_slug_wound(hp - dir * half, hp + dir * half, dir, kind, mine, through, _small_slug(t))
		if mine and player:
			flesh.hit(kind, hp.distance_to(player.pos), was > 0.0 and not bool(Swarm.balive_or(c, false)), true)
		_pen_note(t, c, dmg, e, was, hp)
		if not through:
			return true
		var nxt: Dictionary = swarm.trace(hp, np, AP_R, int(t["s0"]), int(t["s1"]))
		if nxt.is_empty():
			return false
		c = nxt
	return false


## Tests (--auto=apslug): what one 120 mm round along (from, dir) would do to the BETA as they
## stand now, without doing it. Returns [slug kills, slug hits, old HE shell kills]: the slug
## as _penetrate flies it; the old shell (dmg 14, 15 m burst of 7, fused on the first BETA or
## the ground) as it was before the slugs. Both with the Destroyer's armour and soft spots.
func ap_dry_run(from: Vector3, dir: Vector3, reach := 900.0) -> Array:
	var swarm: Swarm = Game.swarm
	var b := from + dir * reach
	var c: Dictionary = swarm.trace(from, b, AP_R, -1, -1)
	# The old shell: where it burst (the first BETA, else the ground).
	var burst := Vector3.INF
	var first := c
	var first_at := swarm.hit_point
	if not c.is_empty():
		burst = first_at if Swarm.bkind(c) == "destroyer" else Swarm.bpos(c) + Vector3(0, 1.5, 0)
	else:
		for k in 90:
			var q := from + dir * (10.0 * (k + 1))
			if q.y < Terrain.height(q.x, q.z):
				burst = q
				break
	var old := 0
	if burst.is_finite():
		for o in swarm.near(burst, 15.0):
			var dmg := _dry_dmg(o, 7.0, Swarm._blast_dir(o, burst), burst)
			if o == first:
				dmg += _dry_dmg(o, 14.0, dir, first_at)
			if dmg >= float(Swarm.bhp(o)):
				old += 1
		if not first.is_empty() and not swarm.near(burst, 15.0).has(first) and _dry_dmg(first, 21.0, dir, first_at) >= float(Swarm.bhp(first)):
			old += 1  # (a big one whose middle is further than the burst radius)
	# The slug.
	var e := 1.0
	var kills := 0
	var hits := 0
	var s0 := -1
	var s1 := -1
	var guard := 12
	while not c.is_empty() and guard > 0:
		guard -= 1
		var hp := swarm.hit_point
		var kind: String = Swarm.bkind(c)
		var dmg := _dry_dmg(c, AP_DMG * e * (AP_BIG if kind == "grappler" or kind == "destroyer" else 1.0), dir, hp)
		hits += 1
		if dmg >= float(Swarm.bhp(c)):
			kills += 1
		if kind == "destroyer":
			break
		e -= float(AP_COST.get(kind, 0.3))
		if e < AP_MIN:
			break
		s1 = s0
		s0 = int(c["id"])
		c = swarm.trace(hp, b, AP_R, s0, s1)
	return [kills, hits, old]


## Swarm.hit's damage rules, without hitting: the crest stops it from ahead, legs and back take more.
func _dry_dmg(c: Dictionary, dmg: float, from: Vector3, at: Vector3) -> float:
	if Swarm.bkind(c) == "destroyer":
		return float(Swarm.d_damage(c, dmg, from, at, Swarm.CAUSE_AP)[0])
	if Swarm.weak_point(c, at):
		return dmg * Swarm.WEAK_MULT
	if Swarm.back_point(c, at, from):
		return dmg * Swarm.BACK_MULT
	return Swarm._armour(c, dmg, from)


## One BETA hit by a slug: APSLUG log line, totals.
func _pen_note(t: Dictionary, c: Dictionary, dmg: float, e: float, was: float, at: Vector3) -> void:
	ap_stats["hits"] = int(ap_stats["hits"]) + 1
	if float(t["pen"]) >= AP_MIN:
		ap_stats["through"] = int(ap_stats["through"]) + 1
	var dead: bool = not Swarm.balive(c)
	if dead:
		t["k"] = int(t["k"]) + 1
		ap_stats["kills"] = int(ap_stats["kills"]) + 1
	if _ap_log:
		LogBatch.out("APSLUG #%d hit %d: %s dmg %.1f (energy %.2f -> %.2f) hp %.1f -> %s, %s at %.0f m%s" % [int(t["sid"]), int(t["n"]), String(Swarm.bkind(c)), dmg, e,
			maxf(float(t["pen"]), 0.0), was, "dead" if dead else "%.1f" % float(Swarm.bhp_or(c, 0.0)),
			"THROUGH" if float(t["pen"]) >= AP_MIN else "stopped", (at - (t["start"] as Vector3)).length(), "" if t["mine"] else " (not mine)"])


## Tests (the SLUG RANGE, DebugScenes "slugfire"): one 120 mm slug from `from` at `to` as this pilot's own, down the
## real tracer and damage path (no report, no kick). Returns its id (slug_hits' key; filled from now on).
func test_slug(from: Vector3, to: Vector3) -> int:
	slug_rec = true
	var sid := _ap_seq
	_spawn(from, launch((to - from).normalized(), Vector3.ZERO), float(ALT_120["dmg"]), 0.0, float(ALT_120["cal"]), true,
		player.slot if player else 0, Color(0, 0, 0, 0), 2.2, float(ALT_120["pen"]), true)
	return sid


## A slug's end (stopped, into the ground, or out of time): the per-slug log line.
func _ap_end(t: Dictionary) -> void:
	ap_stats["slugs"] = int(ap_stats["slugs"]) + 1
	if _ap_log and int(t["n"]) > 0:
		LogBatch.out("APSLUG #%d end: through/into %d BETA, %d killed, energy left %.2f" % [int(t["sid"]), int(t["n"]), int(t["k"]), maxf(float(t["pen"]), 0.0)])


## The slug's wound: carapace sparks and a spurt of gore back out of the hole where it went in;
## where it comes out (`through`), a tight spray of gore and shards along its line. No flash, no
## fireball: both slugs are AP, nothing explodes (the Developer 2026-10-16). The 120 mm's kinetic wallop
## of gore and its smack (_slug_in); the 57 mm (`small`) a sharp crack-thud going through (ac57_hit) and
## its over-penetration plain to see: a jet of ichor out of the far side. Heard once per step (several
## in a column are one hit).
func _slug_wound(entry: Vector3, exit: Vector3, dir: Vector3, kind: String, mine: bool, through: bool, small := false, burst := false) -> void:
	if player and entry.distance_squared_to(player.pos) < SPARK_R * SPARK_R and Game.gore:
		for k in (4 if mine else 2):
			var d := (-dir * 0.6 + Vector3(randf_range(-0.8, 0.8), randf_range(0.0, 0.9), randf_range(-0.8, 0.8))).normalized()
			Game.gore.spark(entry, d * randf_range(20.0, 45.0))
		Game.gore.punch(entry, exit, dir, through, mine)  # the puff back out, the long exit spray
		if through:
			for k in (3 if mine else 1):
				Game.gore.spark(exit, (dir + Vector3(randf_range(-0.4, 0.4), randf_range(-0.1, 0.4), randf_range(-0.4, 0.4))).normalized() * randf_range(30.0, 60.0))
			if small:  # (the 57 straight through: a jet and a clot of meat out of the far side, a red mist after it)
				Game.gore.spurt(exit, dir, 2.2 if mine else 1.4)
				if mine:
					Game.gore.burst(exit + dir * 1.0, 1.3, Color(0.6, 0.22, 0.18), 10)
				Game.gore.mist(exit + dir * 1.5, 1.6, Color(0.55, 0.12, 0.08, 0.5))
	_slug_in(1.8 if small else 2.4, entry, dir, kind, mine, burst)


## The 57 mm's slug, or the 120 mm's (Weapons' tracer: its calibre).
static func _small_slug(t: Dictionary) -> bool:
	return float(t.get("cal", 2.4)) < 2.0


## A slug into flesh, felt and heard (`t`: its tracer, or just its calibre): the 120 mm's kinetic wallop
## of gore and its smack, your own (_slug_wallop: no fireball); the 57 mm's sharp crack-thud (ac57_hit:
## no smack, no boom). Rate-limited.
## `burst`: the main burst went off here already (_slug_main): no small one as well.
func _slug_in(t, at: Vector3, dir: Vector3, kind: String, mine: bool, burst := false) -> void:
	var small: bool = _small_slug(t) if t is Dictionary else float(t) < 2.0
	if not small and not burst:
		_slug_flash(at, dir)
	if mine and not small:
		_slug_wallop(at, dir, "flesh")
	if sfx and player:
		var now := Time.get_ticks_msec()
		var d2 := at.distance_to(player.pos)
		if (mine and now - _ap_hit_ms > 45) or (not mine and d2 < 400.0 and now - _ap_hit_ms > 120):
			_ap_hit_ms = now
			if small and sfx.has("ac57_hit"):
				sfx.play("ac57_hit", (0.0 if mine else -7.0) + (2.0 if kind == "grappler" else 0.0), 0.08, d2, 1.0, 110.0)
			elif sfx.has("slug120_hit"):
				# The slug landing: the dart's whip-crack arriving and the kinetic thud and crunch of it going in and on
				# through, played on the step it strikes (no blast, nothing delayed: tools/make_slug120.py). Bigger kinds
				# deeper.
				var pk := 0.86 if kind == "destroyer" or kind == "grappler" else 1.0
				sfx.play("slug120_hit", (4.0 if mine else -5.0) + (2.0 if pk < 1.0 else 0.0), 0.05, d2, pk, 200.0)
			else:
				sfx.play("ap_hit" if sfx.has("ap_hit") else "hit_flesh", (-2.0 if mine else -8.0) + (2.0 if kind == "grappler" else 0.0), 0.1, d2, 1.0, 120.0)
				if mine and sfx.has("ac120_hit"):
					sfx.play("ac120_hit", 3.0, 0.08, d2, 1.0, 180.0)  # (the 120's smack going through)


## What a 120 mm slug does to what it hits (the Developer 2026-10-15: no tracer, "a hell of an effect"):
## flesh, a wound blown open and meat through the exit; a tree blasted apart and the ones by it flattened; a
## building wrecked in a shower of shards; the ground, a big crater and a fountain of earth. All kinetic: no
## fireball or blast sound (it's AP: the Developer 2026-10-16). Your own slugs (Props.splash knocks trees and
## buildings down for everyone through the network). The 57 mm has none of this (its own hits: _slug_wound).
## [props splash radius m, its damage, (unused: the old blast's size)]
const WALLOP := {"flesh": [7.0, 260.0, 0.16], "ground": [9.0, 180.0, 0.2], "tree": [11.0, 400.0, 0.22], "building": [13.0, 900.0, 0.32]}
## A slug off a Destroyer's crest (the Developer 2026-10-15: no feedback): a heavy crack of chitin, a
## shower of shell fragments and sparks, a jolt through it (its flinch) even though the shield held.
## `small`: the 57 mm's, a smaller spark-flash (no star: it read as a burst).
func _slug_armour(c: Dictionary, at: Vector3, dir: Vector3, small := false) -> void:
	if not small:
		_puff(at, _star_mat, randf_range(10.0, 13.0), 0.09)
	_puff(at, _flash_mat, randf_range(6.0, 8.0) * (0.5 if small else 1.0), 0.12 * (0.6 if small else 1.0))
	for n in 3:
		_puff(at + Vector3(randf_range(-2, 2), randf_range(0, 3), randf_range(-2, 2)), _puff_mat, randf_range(4.0, 6.0), randf_range(0.6, 1.0))
	if Game.gore:
		Game.gore.burst(at, 1.8, Color(0.62, 0.55, 0.45), 14, false)  # (chips of the crest's plating)
	if Game.swarm and bool(Swarm.balive_or(c, false)):  # (the slug's kill: no flinch on what's already dead)
		Game.swarm._d_flinch(c)
	if sfx and player and sfx.has("ac120_armour"):
		sfx.play("ac120_armour", 2.0, 0.08, at.distance_to(player.pos), 1.0, 160.0)
	if cockpit and player and at.distance_to(player.pos) < 150.0:
		cockpit.jolt(0.06)


## The 120's strike: a small flash where it hits (a white-hot star and a short fireball, about a third
## of the old HE burst), on the frame it lands, with the kinetic cloud below it. false: the cloud alone.
const SLUG_BURST := true


## Any machine's 120 mm striking (its own pilot's and the wing's alike: the Developer 2026-11-17, "shouldnt
## wingmates also flash?"): the SLUG_BURST flash.
func _slug_flash(at: Vector3, dir: Vector3) -> void:
	if not SLUG_BURST:
		return
	if not SlugFx.old:
		slug_fx.through(at, dir)
		return
	_puff(at - dir * 1.0, _star_mat, randf_range(6.0, 8.0), 0.07)
	_puff(at - dir * 0.5 + Vector3(0, 1.0, 0), _flash_mat, randf_range(4.0, 5.5), 0.14)
	_puff(at + Vector3(randf_range(-1.0, 1.0), 2.5, randf_range(-1.0, 1.0)), _flash_mat, randf_range(2.5, 3.5), 0.22)


## THE SLUG'S MAIN BURST (0.7.6, SlugFx.main), once a round: where it stops, or the first big thing it goes into. Its few
## metres of blast go with it, settled only by the machine whose round this is (`dmg` > 0; another machine's copy is 0).
## Every machine's slug shows and sounds it, on the step it lands. False: it has gone off already (or --slugfx=old).
func _slug_main(t: Dictionary, at: Vector3, dir: Vector3, what: String) -> bool:
	if SlugFx.old or t["blown"] or _small_slug(t):
		return false
	t["blown"] = true
	slug_fx.main(at, dir, what, t["mine"])
	if float(t["dmg"]) > 0.0:
		slug_fx.hurt(at, int(t["by"]), t)
	return true


func _slug_wallop(at: Vector3, dir: Vector3, what: String) -> void:
	var w: Array = WALLOP[what]
	if Game.props and what != "flesh":
		Game.props.splash(at, float(w[0]), float(w[1]))
	var gh := Terrain.ground(at)  # (the floor under it in the Hive's tunnels; the terrain elsewhere)
	# (No blast sound: it's an AP slug (the Developer 2026-10-16); since 2026-11-17 a small flash (SLUG_BURST) for the look.
	# Was Bombing.explosion and a white-hot star here. The weight is all kinetic: what it throws up.)
	var col := {"flesh": Color(0.5, 0.06, 0.05), "ground": Color(0.32, 0.26, 0.18), "tree": Color(0.42, 0.32, 0.2), "building": Color(0.5, 0.47, 0.43)}[what] as Color
	for n in 6:  # (the cloud it throws up: blood mist, earth, splinters, brick dust)
		var o := Vector3(randf_range(-3.0, 3.0), randf_range(0.5, 5.0), randf_range(-3.0, 3.0)) + dir * randf_range(0.0, 4.0)
		if what == "flesh":
			if Game.gore and n < 3:
				Game.gore.mist(at + o, randf_range(2.0, 3.2), Color(0.55, 0.1, 0.07, 0.55))
		else:
			_puff(at + o, _puff_mat, randf_range(5.0, 9.0), randf_range(0.6, 1.4))
	if Game.gore and what != "flesh":
		Game.gore.dirt(at, 1.2, 8)  # (clods and chips flung up, as the old blast's)
	if Game.gore:
		match what:
			"flesh":
				Game.gore.burst(at, 3.6, col, 34)
				Game.gore.burst(at + dir * 2.0, 2.4, Color(0.62, 0.26, 0.22), 18)  # (the exit: meat blown on through)
				Game.gore.splat(at, 4.0)
				Game.gore.splat(at + dir * 6.0, 3.0)
			"ground":
				Game.gore.crater(Vector3(at.x, gh, at.z), randf_range(7.0, 9.0))
				Game.gore.dirt_spike(at, dir, true)
				Game.gore.dirt_spike(at, -dir + Vector3.UP, true)
				Game.gore.churn(at, dir, true)
			_:
				Game.gore.burst(at + Vector3(0, 1.5, 0), 2.6, col, 22, false)  # (shards of wood / masonry)
				if at.y - gh < 4.0:
					Game.gore.crater(Vector3(at.x, gh, at.z), 5.0)
	if cockpit and player and at.distance_to(player.pos) < 150.0:
		cockpit.jolt(0.06)


## The slug into the ground: no burst. A spike of earth thrown up along its line, the furrow it
## cuts, sparks off the stones, and the spang of it.
func _slug_ground(t: Dictionary, at: Vector3, v: Vector3) -> void:
	var mine: bool = t["mine"]
	var small := _small_slug(t)
	if not small and not _slug_main(t, at, v.normalized(), "ground"):
		_slug_flash(at, v.normalized())
	if mine and not small:
		_slug_wallop(at, v.normalized(), "ground")
	_burn_out(at, v, true)
	_puff(at + Vector3(0, 1.5, 0), _puff_mat, 3.2, 0.5)
	if Game.gore:
		Game.gore.dirt_spike(at, v, mine)
		Game.gore.churn(at, v, mine)
	if sfx and player:
		var d := at.distance_to(player.pos)
		if mine or d < 250.0:
			sfx.play("ap_ground" if sfx.has("ap_ground") else "ground_hit", -5.0 if mine else -10.0, 0.1, d, 1.0, 90.0)
			if mine and not small and SlugFx.old and sfx.has("ac120_hit"):
				sfx.play("ac120_hit", -3.0, 0.08, d, 0.8, 120.0)  # (the 120's thud into the earth)


## Another machine's slug: its supersonic crack and tearing rush as it goes past the pilot close by.
func _slug_passing(t: Dictionary, p: Vector3, np: Vector3) -> void:
	var head := player.pos + Vector3(0, 12.0, 0)
	var seg := np - p
	var k := clampf((head - p).dot(seg) / maxf(seg.length_squared(), 0.001), 0.0, 1.0)
	var d := (p + seg * k).distance_to(head)
	if d > AP_PASS_R or (t["start"] as Vector3).distance_to(head) < 45.0:
		return  # (not near; or fired from right beside us: its report covers it)
	t["passed"] = true
	if sfx:
		sfx.play("ap_passby" if sfx.has("ap_passby") else "whoosh", -3.0 - d * 0.25, 0.08)


## (--cpuprof) _move_tracers' world tests, us this tick: the tunnels' rock, buildings, trees, the plywood, Fort-class,
## Heavy Laser-class, the army (Misconduct)
const _TRW := ["weap.tr.tunnel", "weap.tr.bld", "weap.tr.tree", "weap.tr.wood", "weap.tr.fort", "weap.tr.hlaser", "weap.tr.army", "weap.tr.hit.dmg", "weap.tr.hit.fx", "weap.tr.splash", "weap.tr.splash.props", "weap.tr.ground"]
var _trw := PackedInt64Array([0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0])


func _trw_lap(k: int, t0: int) -> int:
	var now := Time.get_ticks_usec()
	_trw[k] += now - t0
	return now



## One round's step this tick (round i, its record t): the move, every test, every consequence. Returns true if it's gone
## (removed from _tracers). The GDScript loop runs it for every round; the native pass (TracerCore) for the rounds that
## hit or might hit something. (--tracer-parity: _tq false wherever it does more than fly.)
func _tracer_step(i: int, t: Dictionary, dt: float, swarm: Swarm, hs: bool) -> bool:
	var hq := 0
	if swarm:
		swarm.round_ctx = t  # (its hits count once for ACCURACY: Swarm._hit_stat)
	var p: Vector3 = t["pos"]
	var v: Vector3 = t["vel"]
	v.y -= 9.8 * dt
	var np := p + v * dt
	t["life"] = float(t["life"]) - dt
	t["age"] = float(t["age"]) + dt
	var slot: int = t["slot"]
	if t["sim"] and SimBout.live != null:
		_tq = false
		# THE SIMULATOR'S BOUT: nothing's hurt, the score's kept (SimBout.step_round); the round slows as it flies.
		if SimBout.live.step_round(t, p, np, dt):
			if slot >= 0:
				t["pool"].put(slot)
			_tracers.remove_at(i)
			return true
		t["pos"] = np
		t["vel"] = (t["vel"] as Vector3) + Vector3(0, -9.8 * dt, 0)
		if slot >= 0:
			_place_streak(t["pool"].mm, slot, np, t["vel"], float(t["age"]), float(t["life"]), float(t["sc"]), t["heavy"], false, float(t.get("tl", 1.0)))
		if float(t["life"]) <= 0.0:
			if slot >= 0:
				t["pool"].put(slot)
			_tracers.remove_at(i)
			return true
		return false
	if TsfFight.live != null and t.get("tsf", false) and TsfFight.live.step_round(t, p, np):
		# THE TSF FIGHT (scripts/tsf_fight.gd): it met a machine of the other side (real damage there); else on as any round.
		if slot >= 0:
			t["pool"].put(slot)
		_tracers.remove_at(i)
		return true
	if PvpMatch.live != null and t["mine"] and PvpMatch.live.step_round(t, p, np):
		# PvP in a game operation (scripts/pvp_match.gd): my round met a rival's machine (the host decides the hit); else on.
		if slot >= 0:
			t["pool"].put(slot)
		_tracers.remove_at(i)
		return true
	if t["paint"] and Prologue.live != null:
		_tq = false
		# A marker round: paint on whatever it meets, nothing hurt (Prologue.step_round).
		if Prologue.live.step_round(t, p, np):
			if slot >= 0:
				t["pool"].put(slot)
			_tracers.remove_at(i)
			return true
		t["pos"] = np
		t["vel"] = v
		if slot >= 0:
			_place_streak(t["pool"].mm, slot, np, v, float(t["age"]), float(t["life"]), float(t["sc"]), t["heavy"], false, float(t.get("tl", 1.0)))
		if float(t["life"]) <= 0.0:
			if slot >= 0:
				t["pool"].put(slot)
			_tracers.remove_at(i)
			return true
		return false
	# (5 m on past the step's end: a clinger on a bus sits inside the bus's hit volume (Misconduct.trace_round),
	# a round that meets the bus's skin first in this step must still take the BETA it was laid on)
	if t["mine"] and _shoot_clinger(p, np + v.normalized() * CLINGER_LEAD):
		if slot >= 0:
			t["pool"].put(slot)
		_tracers.remove_at(i)
		return true
	# Rounds have real size: a 36 mm shell is coke-can sized, a 120 mm one bigger still.
	# Another machine's harmless round more than a km off: not worth a trace (it can only
	# stop short on a BETA nobody here can make out).
	var cosmetic: bool = not t["mine"] and float(t["dmg"]) <= 0.0 and player != null \
		and Vector2(np.x - player.pos.x, np.z - player.pos.z).length_squared() > COSMETIC_TRACE_R * COSMETIC_TRACE_R
	var ap := float(t["pen"]) > 0.0
	if swarm:  # (what this round kills dies as: its corpse variant)
		swarm.hit_cause = Swarm.CAUSE_BLAST if float(t["splash"]) > 0.0 else (Swarm.CAUSE_AP if ap else Swarm.CAUSE_RIFLE)
	if ap and not t["passed"] and player:
		_slug_passing(t, p, np)
		if t["passed"]:
			_tq = false
	var target: Dictionary = {}
	var gh := Terrain.height(np.x, np.z)
	if DriftCavern.on:
		var cf := DriftCavern.floor_at(np.x, np.z, np.y)
		if cf > -INF and np.y < DriftCavern.ceil_at(np.x, np.z) + 1.0:
			gh = cf  # (in the drift's cavern: its floor, not the hill over it; out of it into the rock, the hill's: it stops there)
	if swarm and not cosmetic:
		if hs:
			hq = Time.get_ticks_usec()
		if ap:
			target = swarm.trace(p, np, AP_R, int(t["s0"]), int(t["s1"]))
		else:
			target = swarm.trace(p, np, 1.2 if t["heavy"] else 0.6, int(t["s0"]), int(t["s1"]))  # (s0: the Tank-class a 36 mm went through, _thru_tank)
		if hs:
			var hn := Time.get_ticks_usec()
			_tr_us_sw += hn - hq
			hq = hn
		# Nothing broken off in the way: a Grappler- or Destroyer-class still in its formation's
		# mass, where it's drawn? (Only a damaging round low enough to meet one.)
		if target.is_empty() and float(t["dmg"]) > 0.0 and minf(p.y, np.y) < gh + Swarm.TALL_H:
			if ap:
				target = swarm.trace_mass(p, np, AP_R, int(t["s0"]), int(t["s1"]))
			else:
				target = swarm.trace_mass(p, np, 1.2 if t["heavy"] else 0.6, int(t["s0"]), int(t["s1"]))
			if hs:
				_tr_us_ms += Time.get_ticks_usec() - hq
		if not target.is_empty():
			_tq = false
		# (a 36 mm through a Tank-class and on: _thru_tank; what stands behind it on this step's line is the hit below)
		if not ap and int(t["thru"]) > 0 and not target.is_empty() and Swarm.bkind(target) == "tank":
			var php := swarm.hit_point
			_thru_tank(t, v, target, php)
			target = swarm.trace(php, np, 0.6, int(t["s0"]), int(t["s1"]))
	# THE SCREEN (LaserNet.screened, the Developer 2026-10-26): a Laser-class its herd screens from where this round was
	# fired: the screen takes it (a body of it, else its mass), whoever fired it.
	if not target.is_empty() and Swarm.bkind(target) == "laser" and Game.lasers != null and swarm.fall_y(target) <= 0.0 and (Game.lasers as LaserNet).screened(target, t["start"]):
		Game.lasers.screen_hits += 1
		target = swarm.screen_body(target, t["start"])
		if target.is_empty():
			if slot >= 0:
				t["pool"].put(slot)
			_tracers.remove_at(i)
			return true
	if target.is_empty() and t["mine"] and swarm and swarm._glog_on and float(t["dmg"]) > 0.0:
		swarm.glog_ghost(p, np)  # (--glog: through a Grappler nothing could hit?)
	# THE HIVE'S TUNNELS (docs/maps/hive_tunnel_swarm.md): the rock (walls, floors, ceilings, skins) stops a round, not
	# the heightmap far below; the BETA in there (TunnelSwarm) are hit on the way to it.
	var wall_at := Vector3.INF
	var tun_hit: Array = []
	if hs:
		hq = Time.get_ticks_usec()
	if Terrain.interior != null and not cosmetic:
		HiveDefences.ai_round = not bool(t["mine"])
		wall_at = Terrain.interior.ray(p, np, float(t["dmg"]) > 0.0)  # (a real round: it counts on a gate; not another machine's copy, harmless here)
		if TunnelSwarm.live != null and target.is_empty():
			tun_hit = TunnelSwarm.live.trace(p, wall_at if wall_at.is_finite() else np, AP_R if ap else (1.2 if t["heavy"] else 0.6))
	if hs:
		hq = _trw_lap(0, hq)
	if ap and not target.is_empty():
		# The slug: through it and on (Destroyers stop it). Went on through: the rest of this
		# step (buildings, trees, the ground) as if it had hit nothing.
		if _penetrate(t, np, v, target):
			if slot >= 0:
				t["pool"].put(slot)
			_ap_end(t)
			_tracers.remove_at(i)
			return true
		target = {}
	if hs:
		hq = Time.get_ticks_usec()
	var done := false
	# Buildings stop rounds (and the shooter's rounds wreck them). Only low rounds look.
	var bhit: Array = []
	if target.is_empty() and not cosmetic and np.y < gh + Props.tallest and Game.props:
		bhit = Game.props.trace_building(p, np, false)
	if hs:
		hq = _trw_lap(1, hq)
	# Trees: only this machine's damaging rounds, low, within Props.TREE_BUBBLE of the player.
	var thit: Array = []
	var tdx := np.x - player.pos.x if player else 1.0e6
	var tdz := np.z - player.pos.z if player else 0.0
	if target.is_empty() and tdx * tdx + tdz * tdz < Props.tree_bubble2 and float(t["dmg"]) > 0.0 \
			and np.y < gh + Props.TREE_TOP and Game.props:
		thit = Game.props.trace_tree(p, np)
		if not thit.is_empty():
			_tq = false
		if not thit.is_empty() and not bhit.is_empty() and p.distance_squared_to(bhit[1]) < p.distance_squared_to(thit[1]):
			thit = []
	if hs:
		hq = _trw_lap(2, hq)
	# The simulator range's plywood targets (Tutorial 1): splinters, no blood.
	var whit: Array = WoodTargets.live.trace(p, np) if WoodTargets.live != null and target.is_empty() and not cosmetic else []
	if hs:
		hq = _trw_lap(3, hq)
	# A Fort-class (FortClass): its hide stops rounds; its knees are its weak spots.
	var fhit: Array = FortClass.trace_all(p, np) if not FortClass.all.is_empty() and target.is_empty() and not cosmetic else []
	if hs:
		hq = _trw_lap(4, hq)
	# A Heavy Laser-class (HeavyLaser): its hide shrugs off light rounds, its eye doesn't.
	var hlhit: Array = HeavyLaser.trace_all(p, np) if not HeavyLaser.all.is_empty() and target.is_empty() and fhit.is_empty() and not cosmetic else []
	# THE ALPHA TANK-CLASS (AlphaTank): its body.
	var alhit: Array = AlphaTank.trace_all(p, np) if not AlphaTank.all.is_empty() and target.is_empty() and fhit.is_empty() and hlhit.is_empty() and not cosmetic else []
	# THE REAVER (Reaver): its body.
	var rvhit: Array = Reaver.trace_all(p, np) if not Reaver.all.is_empty() and target.is_empty() and fhit.is_empty() and hlhit.is_empty() and alhit.is_empty() and not cosmetic else []
	# A big BETA (BigCreature: BetaBig's tunneler, spitter).
	var bbhit: Array = BigCreature.trace_all(p, np) if not BigCreature.all.is_empty() and target.is_empty() and fhit.is_empty() and hlhit.is_empty() and alhit.is_empty() and rvhit.is_empty() and not cosmetic else []
	if hs:
		hq = _trw_lap(5, hq)
	# My own rounds into a friendly ground unit (the army, the convoy, the refugees: scripts/misconduct.gd).
	var ahit := Vector3.INF
	if target.is_empty() and t["mine"] and float(t["dmg"]) > 0.0 and Misconduct.live != null:
		ahit = Misconduct.live.trace_round(p, np, float(t["dmg"]), float(t["splash"]))
		if ahit.is_finite() and not bhit.is_empty() and p.distance_squared_to(bhit[1]) < p.distance_squared_to(ahit):
			ahit = Vector3.INF  # (the building's in front of them)
	if hs:
		hq = _trw_lap(6, hq)
	if not tun_hit.is_empty():
		# a BETA in the tunnels: flesh, or the Destroyer-class's crest turning the round aside
		var tat: Vector3 = tun_hit[1]
		var glanced := false
		if float(t["dmg"]) > 0.0:
			glanced = TunnelSwarm.live.hit(int(tun_hit[0]), SLUG_DMG if t["slug"] else float(t["dmg"]) * (float(t["pen"]) if ap else 1.0), tat, v.normalized(), int(t["by"]),
					Swarm.CAUSE_BLAST if float(t["splash"]) > 0.0 else (Swarm.CAUSE_AP if ap else Swarm.CAUSE_RIFLE))
		if glanced:
			if Game.gore:
				for _s in 3:
					Game.gore.spark(tat, (-v.normalized() + Vector3(randf_range(-0.6, 0.6), randf_range(0.0, 0.8), randf_range(-0.6, 0.6))) * randf_range(20.0, 45.0))
		else:
			_impact(tat, float(t["splash"]), float(t["dmg"]), int(t["by"]))
			if Game.gore:
				Game.gore.spurt(tat, v.normalized(), 2.0 if TunnelSwarm.live.kind_of(int(tun_hit[0])) == "grappler" else 1.0)
		if t["mine"] and player:
			flesh.hit(TunnelSwarm.live.kind_of(int(tun_hit[0])), tat.distance_to(player.pos), not TunnelSwarm.live.is_alive(int(tun_hit[0])), false)
		if sfx and float(t["splash"]) > 0.0:
			Game.boom.play_explosion("shell" if float(t["splash"]) >= 10.0 else "small", tat)
		done = true
		if t["slug"] and not glanced and _slug_through(t, int(tun_hit[0]), tat, wall_at if wall_at.is_finite() else np, v):
			if wall_at.is_finite():
				_slug_ground(t, wall_at, v)
			else:
				done = false
	elif wall_at.is_finite():
		# the tunnel's rock: as a round into the ground (dust, scorch, the burst), wherever it struck
		if TunnelSwarm.live != null:
			TunnelSwarm.live.rock_hits += 1
		if ap:
			_slug_ground(t, wall_at, v)
		else:
			_impact(wall_at, float(t["splash"]), float(t["dmg"]), int(t["by"]))
			_burn_out(wall_at, v, float(t["splash"]) > 0.0)
			if Game.gore:
				Game.gore.churn(wall_at, v, bool(t["mine"]))
			if sfx and float(t["splash"]) > 0.0:
				Game.boom.play_explosion("shell" if float(t["splash"]) >= 10.0 else "small", wall_at)
			elif sfx and t["mine"] and randf() < 0.35:
				sfx.play("ground_hit", -14.0, 0.12, wall_at.distance_to(player.pos))
		done = true
	elif ahit.is_finite():
		_impact(ahit, float(t["splash"]), float(t["dmg"]), int(t["by"]))
		if Game.gore and float(t["splash"]) <= 0.0:
			Game.gore.churn(ahit, v, true)
		if sfx and float(t["splash"]) > 0.0:
			Game.boom.play_explosion("shell" if float(t["splash"]) >= 10.0 else "small", ahit)
		done = true
	elif not bbhit.is_empty():
		var bbat: Vector3 = bbhit[2]
		(bbhit[0] as BigCreature).hit(String(bbhit[1]), BigCreature.SLUG_HIT if t["slug"] and float(t["dmg"]) > 0.0 else float(t["dmg"]), bbat, v.normalized(), bool(t["mine"]))
		_impact(bbat, float(t["splash"]), 0.0, int(t["by"]))
		if t["mine"] and player:
			flesh.hit("grappler", bbat.distance_to(player.pos), false, false)
		if sfx and float(t["splash"]) > 0.0:
			Game.boom.play_explosion("shell" if float(t["splash"]) >= 10.0 else "small", bbat)
		done = true
	elif not rvhit.is_empty():
		var rat: Vector3 = rvhit[2]
		(rvhit[0] as Reaver).hit(Reaver.SLUG_HIT if t["slug"] and float(t["dmg"]) > 0.0 else float(t["dmg"]), rat, v.normalized(), bool(t["mine"]), String(rvhit[1]))
		_impact(rat, float(t["splash"]), 0.0, int(t["by"]))
		if t["mine"] and player:
			flesh.hit("grappler", rat.distance_to(player.pos), false, false)
	elif not alhit.is_empty():
		var aat: Vector3 = alhit[2]
		(alhit[0] as AlphaTank).hit("body", AlphaTank.SLUG_HIT if t["slug"] and float(t["dmg"]) > 0.0 else float(t["dmg"]), aat, v.normalized(), bool(t["mine"]))
		_impact(aat, float(t["splash"]), 0.0, int(t["by"]))
		if t["mine"] and player:
			flesh.hit("tank", aat.distance_to(player.pos), false, false)
		if sfx and float(t["splash"]) > 0.0:
			Game.boom.play_explosion("shell" if float(t["splash"]) >= 10.0 else "small", aat)
		done = true
	elif not hlhit.is_empty():
		var hat: Vector3 = hlhit[2]
		(hlhit[0] as HeavyLaser).hit(String(hlhit[1]), SLUG_DMG if t["slug"] and float(t["dmg"]) > 0.0 else float(t["dmg"]), hat, v.normalized(), bool(t["mine"]))  # (the slug: dead, eye or hide)
		_impact(hat, float(t["splash"]), 0.0, int(t["by"]))
		if t["slug"]:
			_slug_wound(hat, hat + v.normalized() * 4.0, v.normalized(), "grappler", bool(t["mine"]), false)
		if sfx and float(t["splash"]) > 0.0:  # (anyone's HE is heard: note #9)
			Game.boom.play_explosion("shell" if float(t["splash"]) >= 10.0 else "small", hat)
		done = true
	elif not fhit.is_empty():
		var at: Vector3 = fhit[1]
		(fhit[2] as FortClass).hit(fhit[0], SLUG_FORT_DMG if t["slug"] and float(t["dmg"]) > 0.0 else float(t["dmg"]), at, v.normalized(), bool(t["mine"]))  # (the slug: a knee off, or a heavy wound; never one shot)
		_impact(at, float(t["splash"]), 0.0, int(t["by"]))
		if t["slug"]:
			_slug_wound(at, at + v.normalized() * 3.0, v.normalized(), "grappler", bool(t["mine"]), false)
		if sfx and float(t["splash"]) > 0.0:  # (anyone's HE is heard: note #9)
			Game.boom.play_explosion("shell" if float(t["splash"]) >= 10.0 else "small", at)
		done = true
	elif not whit.is_empty():
		var at: Vector3 = whit[1]
		if float(t["dmg"]) > 0.0:
			WoodTargets.live.hit(whit[0], SLUG_DMG if t["slug"] else float(t["dmg"]), at, v.normalized())
		_impact(at, float(t["splash"]), float(t["dmg"]), int(t["by"]))
		if sfx and float(t["splash"]) > 0.0:  # (anyone's HE is heard: note #9)
			Game.boom.play_explosion("shell" if float(t["splash"]) >= 10.0 else "small", at)
		done = true
		if t["slug"]:  # (the slug through the plywood and on: the boards behind it in its line go too)
			t["pen"] = float(t["pen"]) - SLUG_WOOD_COST
			done = float(t["pen"]) < AP_MIN
			if sfx and t["mine"]:
				sfx.play("ac120_hit", -4.0, 0.08, at.distance_to(player.pos) if player else 0.0, 1.1, 120.0)
	elif not target.is_empty():
		var hp := swarm.hit_point
		var d_leg := Swarm.weak_point(target, hp)
		var at: Vector3 = hp if Swarm.bkind(target) == "destroyer" else Swarm.bpos(target) + Vector3(0, 1.5 + float(Swarm.blift_or(target, 0.0)), 0)
		if Swarm.bkind(target) == "grappler":
			# (on its hide where the round went in, not at its feet: a 17 m creature hid every spurt under its belly)
			var gk := float(Swarm.SIZE_K["grappler"])
			at = hp - v.normalized() * 3.5 * gk
			at.y = clampf(at.y, float(Swarm.bpos(target).y) + 2.0 * gk, float(Swarm.bpos(target).y) + 13.0 * gk)
		var alive_was: bool = Swarm.balive(target)
		var ws_was := int(target.get("ws", 0))
		if hs:
			hq = Time.get_ticks_usec()
		if float(t["dmg"]) > 0.0:
			swarm.hit(target, float(t["dmg"]), v.normalized(), int(t["by"]), hp)
			if _auto_log and t["mine"]:
				_auto_tally[1] += 1  # (tests: rounds landing, with the rounds PINTLE AUTO fired)
		else:
			swarm.react(target, v.normalized(), 20.0 if float(t["sc"]) > 1.5 else 1.0)  # (another machine's round, the host's to settle: its hit reaction here too)
		if hs:
			hq = _trw_lap(7, hq)  # (--cpuprof: weap.tr.hit.dmg the damage (Swarm.hit), weap.tr.hit.fx what's seen and heard of it)
		if t["mine"] and player:  # (your round in flesh: heard, FleshAudio; a kill, a wound opening)
			flesh.hit(String(Swarm.bkind(target)), at.distance_to(player.pos), alive_was and not Swarm.balive(target), int(target.get("ws", 0)) != ws_was)
		if sfx and float(t["splash"]) > 0.0:
			# (an HE shell bursting on a BETA: its boom too. Until 2026-10-19 only the rounds that missed into the
			# ground were heard: the 120 mm's fireballs on the BETA themselves went off in silence, note #9)
			Game.boom.play_explosion("shell" if float(t["splash"]) >= 10.0 else "small", at)
		if d_leg:
			_weak_hit(target, v, t, hp)  # into a Destroyer's leg: flesh, not sparks
		elif Swarm.back_point(target, hp, v.normalized()):
			_weak_hit(target, v, t, hp, false)  # into its bare back
		elif _ricochet(target, v, t, hp):
			pass  # the Destroyer's armoured shield shrugged it off: sparks, no blood, no burst
		else:
			_impact(at, float(t["splash"]), float(t["dmg"]), int(t["by"]))
			if Game.gore:
				Game.gore.spurt(at, v.normalized(), 2.0 if Swarm.bkind(target) == "grappler" else 1.0)
				if float(t["splash"]) <= 0.0:  # (a round tearing a bite out: a lump or two knocked off, the Developer 2026-11-03)
					Game.gore.chip(at, v.normalized(), swarm.CORPSE_COLOURS.get(Swarm.bkind(target), Color(0.6, 0.3, 0.3)), 1.4 if Swarm.bkind(target) == "grappler" else 1.0)
		if hs:
			hq = _trw_lap(8, hq)
		done = true
	elif not thit.is_empty() and ap and t["mine"] and not _small_slug(t):  # (the 57: as a big rifle round, below)
		if not _slug_main(t, thit[1], v.normalized(), "tree"):
			_slug_flash(thit[1], v.normalized())
		_slug_wallop(thit[1], v.normalized(), "tree")
		done = true
	elif not thit.is_empty():
		var at: Vector3 = thit[1]
		if Game.props.shoot_tree(int(thit[0]), float(t["dmg"]), v.normalized(), at, bool(thit[2]), float(t["splash"]) > 0.0):  # (a slug as a big rifle round: through the crowns, into the trunks)
			_impact(at, float(t["splash"]), float(t["dmg"]), int(t["by"]))
			if sfx and float(t["splash"]) > 0.0:  # (anyone's HE is heard: note #9)
				Game.boom.play_explosion("shell" if float(t["splash"]) >= 10.0 else "small", at)
			done = true
	elif not bhit.is_empty() and ap and t["mine"] and not _small_slug(t):
		if not _slug_main(t, bhit[1], v.normalized(), "building"):
			_slug_flash(bhit[1], v.normalized())
		_slug_wallop(bhit[1], v.normalized(), "building")
		done = true
	elif not bhit.is_empty():
		var at: Vector3 = bhit[1]
		if float(t["dmg"]) > 0.0:
			if Game.props.damage(int(bhit[0]), float(t["dmg"]), v.normalized(), at) and t["mine"] and Misconduct.live != null:
				Misconduct.live.buildings_down(at, 1)
		_impact(at, float(t["splash"]), float(t["dmg"]), int(t["by"]))
		_burn_out(at, v, t["heavy"])
		if sfx and float(t["splash"]) > 0.0:
			Game.boom.play_explosion("shell" if float(t["splash"]) >= 10.0 else "small", at)  # (anyone's HE: note #9)
		elif sfx and t["mine"]:
			if ap:
				sfx.play("ap_ground", -4.0, 0.08, at.distance_to(player.pos), 1.0, 90.0)
			elif randf() < 0.3:
				sfx.play("wood_snap", -16.0, 0.2, at.distance_to(player.pos), 1.6)
		done = true
	elif float(t["dmg"]) > 0.0 and np.y < gh + Swarm.MASS_H and swarm and (tdx * tdx + tdz * tdz > Swarm.MASS_NEAR2 or swarm.mass_held or not swarm.local_hunted) \
			and swarm.mass_strike(Vector3(np.x, maxf(np.y, gh + 0.5), np.z), gh, v.normalized(), SLUG_DMG if t["slug"] else float(t["dmg"]) * (0.5 if float(t["splash"]) > 0.0 else (float(t["pen"]) if ap else 1.0)), float(t["splash"]), int(t["by"])) > 0:
		# Down in among the formation's mass, far beyond the individuals trace() sees.
		_tq = false
		var at := Vector3(np.x, maxf(np.y, gh + 1.0), np.z)
		if ap:
			# The slug through one of the mass and on (one strike a step: the next is 18 m on).
			_puff(at, _puff_mat, 3.5, 0.6)
			if Game.gore:
				Game.gore.blood(at, 2.5)
			t["n"] = int(t["n"]) + 1
			t["pen"] = float(t["pen"]) - (SLUG_MASS_COST if t["slug"] else AP_MASS_COST)
			if _ap_log:
				LogBatch.out("APSLUG #%d mass hit %d (energy left %.2f)" % [int(t["sid"]), int(t["n"]), float(t["pen"])])
			done = float(t["pen"]) < AP_MIN
		elif float(t["splash"]) > 0.0:
			_impact(at, float(t["splash"]), float(t["dmg"]), int(t["by"]))  # (any individuals; a client's burst goes to the host, which hits the mass)
			if Game.gore and HE_BURST_FX:
				Game.gore.crater(at, 7.0)
			if sfx:  # (anyone's HE: note #9)
				Game.boom.play_explosion("shell" if float(t["splash"]) >= 10.0 else "small", at)
		else:
			_puff(at, _puff_mat, 4.5, 0.7)  # dust and blood thrown up where it struck (seen from a km off)
			if Game.gore:
				Game.gore.blood(at, 3.0)
		if not ap:
			done = true
	elif np.y < gh or float(t["life"]) <= 0.0:
		if _wall_end(t, np, v):
			pass
		elif np.y < gh + 2.0 and ap:
			_slug_ground(t, Vector3(np.x, gh + 0.5, np.z), v)
		elif np.y < gh + 2.0:
			var at := Vector3(np.x, gh + 1.5, np.z)
			_impact(at, float(t["splash"]), float(t["dmg"]), int(t["by"]))
			_burn_out(at, v, float(t["splash"]) > 0.0)
			if Game.gore:
				if float(t["splash"]) > 0.0 and HE_BURST_FX:  # (off: the HE lands churning the ground as any round)
					Game.gore.crater(at, 7.0)
				else:
					Game.gore.churn(at, v, bool(t["mine"]))
			if sfx and float(t["splash"]) > 0.0:
				Game.boom.play_explosion("shell" if float(t["splash"]) >= 10.0 else "small", at)  # (anyone's HE: note #9)
			elif sfx and t["mine"]:
				if randf() < 0.35:
					sfx.play("ground_hit", -14.0, 0.12, at.distance_to(player.pos))
		done = true
	if done:
		_tq = false
		if t["slug"]:
			# (whatever stopped it that hasn't its own above: a Fort-, Heavy Laser- or Alpha Tank-class, the tunnels' BETA, the
			# formation's mass, the wing's and other players' into trees and buildings; not one that just ran out in the air)
			var stop: Array = [tun_hit[1] if not tun_hit.is_empty() else null, ahit if ahit.is_finite() else null, alhit[2] if not alhit.is_empty() else null, rvhit[2] if not rvhit.is_empty() else null, bbhit[2] if not bbhit.is_empty() else null,
				hlhit[2] if not hlhit.is_empty() else null, fhit[1] if not fhit.is_empty() else null, whit[1] if not whit.is_empty() else null,
				thit[1] if not thit.is_empty() else null, bhit[1] if not bhit.is_empty() else null, np if int(t["n"]) > 0 and float(t["pen"]) < AP_MIN else null]
			for sp in stop:
				if sp != null:
					_slug_main(t, sp, v.normalized(), "building" if not bhit.is_empty() and sp == bhit[1] else "flesh")
					break
		if ap:
			_ap_end(t)
		if slot >= 0:
			t["pool"].put(slot)
		_tracers.remove_at(i)
		return true
	t["pos"] = np
	t["vel"] = v
	if slot >= 0:
		_place_streak(t["pool"].mm, slot, np, v, float(t["age"]), float(t["life"]), float(t["sc"]), t["heavy"], ap and not _small_slug(t), float(t.get("tl", 1.0)))  # (the 57's slug keeps its tracer, on through what it went through)
	return false


## THE NATIVE TRACERS (perf 2026-11-05, docs/perf_audit.md "The tracers' pass in C++"): native/swarm/src/tracer_core.cpp
## (TracerCore, the swarm's GDExtension; tools/build_native.sh) keeps a mirror of every round's flight numbers and, in
## ONE call a tick, flies every round that only flies: gravity, pos / vel / life / age, the swarm's trace and the mass's
## (the SwarmCore's own C++, called directly), every other test's quick reject (the clingers, the slug's crack, the
## buildings' and trees' cells, the Fort-class's and Heavy Laser-class's spheres, the army's grid, the ground), its
## streak. The first round that hits or MIGHT hit anything (or needs any test only the GDScript has) stops it: that
## round runs _tracer_step here, the old per-round code untouched, on the state as the earlier rounds left it, and the
## pass resumes after it (resume): the rounds in the same order, every consequence (damage, gore, sounds, randf) the
## GDScript's own. The Dictionaries stay every round's record (spawns, _penetrate, round_ctx ...) but a round that only
## flew keeps its pos / vel / life / age in the mirror (written back before its next _tracer_step).
## On with the native swarm's trace (Swarm._nx_tr: the host, --swarm=cpp, not --trace=gd / --trace-parity) and the dll
## loaded; --tracers=gd (or --swarm=gd): the GDScript loop. --tracer-parity: the GDScript loop runs and the native pass
## shadows it, round by round, on the same state (no side effects twice): a round it'd have flown alone must come out of
## the GDScript the same (pos, vel, life, age, its streak, the hit cause) having done nothing else; its mirror checked
## against the Dictionaries every round ("TRACER PARITY PASS / FAIL" at exit).
var _trn = null
var _trn_tried := false
var _trn_par := false
var _tq := true  # (--tracer-parity) this round's _tracer_step did nothing but fly
var _ps_xf := Transform3D()  # (--tracer-parity) the last streak _place_streak placed
var _tr_us_sw := 0
var _tr_t0 := 0  # (--cpuprof: weap.tr.pass)
var _tr_us_ms := 0
static var _trn_pn := [0, 0, 0, 0, 0, 0]  # rounds compared, flown alone (predicted), handed to the GDScript, different;
# Terrain.height's port checked, exact
static var _trn_pfirst := ""


func _trn_start() -> void:
	_trn_tried = true
	var args := OS.get_cmdline_user_args()
	_trn_par = "--tracer-parity" in args
	if Swarm.swarm_mode() != "cpp" or "--tracers=gd" in args:
		LogBatch.out("TRACERS: GDScript (--swarm=gd / --tracers=gd)")
		_trn_par = false
		return
	if not ClassDB.class_exists("TracerCore"):
		LogBatch.out("TRACERS: GDScript (the native swarm dll has no TracerCore: tools/build_native.sh)")
		_trn_par = false
		return
	var core = ClassDB.instantiate("TracerCore")
	if not core.bind(_trn_params()):
		LogBatch.out("TRACERS: GDScript (TracerCore.bind failed)")
		_trn_par = false
		return
	_trn = core
	_trn_lean = core.has_method("take_hand") and not ("--tracer-lean-off" in OS.get_cmdline_user_args())
	LogBatch.out("TRACERS: %s" % ("the parity test: the GDScript loop runs, the native pass shadows it" if _trn_par else "the native pass (TracerCore)"))


## TREE DESTRUCTION RANGE (CPU) changed in the sortie (Main._apply_quality, after Props.set_tree_range): the native pass told the new
## Props.tree_bubble2 (bind takes the whole set again: a key left out of it falls back, MASS_KINDS among them).
func tree_range_changed() -> void:
	if _trn != null:
		_trn.bind(_trn_params())


## Everything TracerCore.bind is given.
func _trn_params() -> Dictionary:
	return {"CLINGER_LEAD": CLINGER_LEAD, "COSMETIC_TRACE_R": COSMETIC_TRACE_R, "AP_PASS_R": AP_PASS_R, "AP_R": AP_R,
			"TALL_H": Swarm.TALL_H, "MASS_H": Swarm.MASS_H, "MASS_GRID": Swarm.MASS_GRID, "TALLEST": Props.tallest,
			"TREE_BUBBLE2": Props.tree_bubble2, "TREE_TOP": Props.TREE_TOP, "TREE_CELL": Props.TREE_CELL, "SUB": Props.SUB, "SUB_N": Props.SUB_N, "MC_GRID": Misconduct.GRID,
			"EXPOSURE": EXPOSURE, "SHELL_EXPOSURE": SHELL_EXPOSURE, "SLUG_EXPOSURE": SLUG_EXPOSURE, "FADE_IN": FADE_IN, "FADE_OUT": FADE_OUT,
			"CAUSE_RIFLE": Swarm.CAUSE_RIFLE, "CAUSE_AP": Swarm.CAUSE_AP, "CAUSE_BLAST": Swarm.CAUSE_BLAST,
			"T_N": Terrain.N, "T_HALF": Terrain.HALF, "T_CELL": Terrain.CELL,
			# (perf 2026-11-08: the formation's own cells looked into, read-only, before a round low over its footprint is handed over:
			# 98% of mass_strike's looks struck nothing. --tracer-mass-gd: the footprint alone, as before, the A/B)
			"MASS_R": Swarm.MASS_R, "MASS_CELL": Swarm.MASS_CELL, "MASS_KINDS": _trn_mass_kinds(),
			"MASS_EXACT": not ("--tracer-mass-gd" in OS.get_cmdline_user_args()),
			# (the BETA store's stage 3, 2026-12-07: a round low over a town was handed over for every standing building in its
			# cells, 6 a tick through THE SEAWALL's breach; now only one within 5 cm of a building's own box)
			"PROF": "--tracer-stats" in OS.get_cmdline_user_args()}


## This tick: the native pass (1), its parity shadow (2), or the GDScript loop (0). The native pass needs the native
## swarm's trace; a map or mode with a test it hasn't (the Hive's tunnels, the plywood targets, --glog) runs the loop.
func _trn_mode(swarm: Swarm) -> int:
	if not _trn_tried:
		_trn_start()
	if _trn == null or swarm == null or swarm._nx_tr == null or swarm._tr_par or swarm._prof_on or swarm._glog_on \
			or Terrain.interior != null or WoodTargets.live != null or SimBout.live != null or TsfFight.live != null or (PvpMatch.live != null and PvpMatch.live.gd_pass) or Terrain.N != 1025 or Props._prof_on 			or (_trn_cave_gd and DriftCavern.on and player != null and DriftCavern.inside(player.pos + Vector3(0, 5, 0))):
		return 0
	return 2 if _trn_par else 1


## THE DRIFT'S CAVERN: the native pass knows only the hill's surface over it, so it hands back every round in there (under that surface),
## and _tracer_step flies it over the cavern's own floor (never _tracer_ground: it would end on the hill, in the air). The rest of the
## battle's rounds stay native (perf 2027-01-01: with you in the cavern all of them, the army's outside too, ran the GDScript loop).
## --tracer-cave-gd: as before (A/B).
var _trn_cave_gd := "--tracer-cave-gd" in OS.get_cmdline_user_args()


## The tick's world for the native pass (what can't change while the rounds fly; what can is passed to resume).
## (TracerCore's MASS_KINDS) each kind's height and radius as _mass_round reads them: Swarm.KINDS[kind] h / r.
static func _trn_mass_kinds() -> Dictionary:
	var out := {}
	for k in Swarm.KINDS:
		var info: Dictionary = Swarm.KINDS[k]
		if info.has("h") and info.has("r"):
			out[k] = Vector2(float(info["h"]), float(info["r"]))
	return out


func _trn_ctx(swarm: Swarm) -> Dictionary:
	if not FortClass.all.is_empty():
		FortClass.sk_refresh()  # (the skip spheres this tick, as trace_all's first call would build them: no round moves one)
	var hc := PackedVector3Array()
	var hr := PackedFloat32Array()
	for hl in HeavyLaser.all:
		if not is_instance_valid(hl):
			continue
		# (HeavyLaser.trace's quick reject in world space: 22 m round local (0, 11, 2), by the basis's Frobenius norm
		# (never less than its largest stretch) plus a metre)
		var xf: Transform3D = hl.transform
		hc.append(xf * Vector3(0, 11, 2))
		hr.append(22.0 * sqrt(xf.basis.x.length_squared() + xf.basis.y.length_squared() + xf.basis.z.length_squared()) + 1.0)
	Reaver.spheres(hc, hr)
	BigCreature.spheres(hc, hr)  # (a mod's big BETA: BigCreature.trace_all)
	if not swarm.fall_b.is_empty():
		swarm.fall_spheres(hc, hr)  # (BETA in the air, BetaDrop: a round by one comes back here, for Swarm.trace)
	AlphaTank.spheres(hc, hr)  # (the Alpha's body: rounds through it come back here, AlphaTank.trace_all)
	if PvpMatch.live != null:
		PvpMatch.live.spheres(hc, hr)  # (PvP: a round past a rival's machine comes back here, PvpMatch.step_round)
	var mc = Misconduct.live
	var mc_on: bool = mc != null and mc.on and Game.allies != null
	var props = Game.props
	return {"player": player != null, "pp": player.pos if player else Vector3.ZERO, "view_vel": view_vel, "tracer_w": tracer_w,
		"mm_r": _rifle_pool.mm, "mm_s": _shell_pool.mm, "pool_r": _rifle_pool, "pool_s": _shell_pool, "clingers": Game.clingers,
		"paint": Prologue.live != null or SimBout.is_mission(Game.mission_id), "props": props != null,
		"bld": props._bld_grid if props else {}, "broken": props.broken if props else PackedByteArray(),
		"sub": props._sub if props else {}, "solids": props.tree_solids if props else [],
		"p_yaw": props.prop_yaw if props else PackedFloat32Array(), "p_hx": props.prop_hx if props else PackedFloat32Array(), "p_hz": props.prop_hz if props else PackedFloat32Array(),
		"mc": mc_on, "mc_due": mc_on and mc._t - mc._grid_t > 0.5, "mc_grid": mc._grid if mc_on else {}, "mc_pk": mc._grid_pk if mc_on and not _trn_army_gd else {},
		"fort_n": FortClass.all.size(), "pf": Engine.get_physics_frames(), "pfr": Engine.get_process_frames(),
		"hl_c": hc, "hl_r": hr, "swarm": swarm, "core": swarm._nx_tr, "terrain": Terrain}


func _move_tracers_nx(dt: float, swarm: Swarm, hs: bool) -> void:
	var t0 := Time.get_ticks_usec() if hs else 0
	var us := 0
	var ctx := _trn_ctx(swarm)
	if hs:
		var tc := Time.get_ticks_usec()
		Hitch.add_s("weap.tr.ctx", tc - t0)  # (--cpuprof: the tick's world gathered for the native pass, before any round flies)
		t0 = tc
	var i: int = _trn.begin(_tracers, dt, ctx, FortClass._sk_c, FortClass._sk_r, FortClass._sk_frame, FortClass._ft_tried)
	while i >= 0:
		var c: int = _trn.take_cause()
		if c >= 0:
			swarm.hit_cause = c
		if hs:
			us += Time.get_ticks_usec() - t0
		var gone := false
		var hd: Array = _trn.take_hand() if _trn_lean else []
		var tt: Dictionary = _tracers[i]
		if hd.size() == 6 and int(hd[0]) == 16 and float(tt["pen"]) <= 0.0 and not tt["sim"] and not tt["paint"] \
				and not (DriftCavern.on and DriftCavern.floor_at(hd[1].x, hd[1].z, hd[1].y) > -INF):
			var gq := Time.get_ticks_usec() if hs else 0
			gone = _tracer_ground(i, tt, swarm, hd[1], hd[2], float(hd[3]), float(hd[4]), float(hd[5]))
			if hs:
				_trw_lap(11, gq)  # (--cpuprof: weap.tr.ground, the rounds ended on the ground or by their life)
		else:
			gone = _tracer_step(i, tt, dt, swarm, hs)
		if hs:
			t0 = Time.get_ticks_usec()
		i = _trn.resume(i, gone, FortClass._sk_c, FortClass._sk_r, FortClass._sk_frame, FortClass._ft_tried)
	var cc: int = _trn.take_cause()
	if cc >= 0:
		swarm.hit_cause = cc
	Props.tree_calls += _trn.take_tree_calls()  # (the trees' traces it ran itself: --prof's count)
	if hs:
		Hitch.add_s("weap.tr.native", us + Time.get_ticks_usec() - t0)


## --tracer-parity: the GDScript loop, each round first put to the native pass (predict: what it'd do with it, on the
## same state) and its prediction checked against what the GDScript did (check).
## THE LEAN END (perf 2026-11-08): a round the native pass handed over only for the ground or its life (its "why" 16: every
## test before those cleared, its step worked out: np, v, life, age, the ground's height) finished here without tracing it all
## again in _tracer_step: the same end, the same streak. (An AP round, a simulator's or a marker round: _tracer_step.)
## --tracer-lean-off: every handed-over round through _tracer_step (the A/B).
var _trn_lean := false
var _trn_army_gd := "--tracer-army-gd" in OS.get_cmdline_user_args()  # (the A/B: every round near an army unit handed over, as before 2026-11-22)


func _tracer_ground(i: int, t: Dictionary, swarm: Swarm, np: Vector3, v: Vector3, life: float, age: float, gh: float) -> bool:
	t["life"] = life
	t["age"] = age
	var slot: int = t["slot"]
	if swarm:
		swarm.round_ctx = t  # (as _tracer_step: a burst's hits count for ACCURACY)
		swarm.hit_cause = Swarm.CAUSE_BLAST if float(t["splash"]) > 0.0 else Swarm.CAUSE_RIFLE
	if np.y < gh or life <= 0.0:
		if _wall_end(t, np, v):
			pass
		elif np.y < gh + 2.0:
			var at := Vector3(np.x, gh + 1.5, np.z)
			_impact(at, float(t["splash"]), float(t["dmg"]), int(t["by"]))
			_burn_out(at, v, float(t["splash"]) > 0.0)
			if Game.gore:
				if float(t["splash"]) > 0.0 and HE_BURST_FX:
					Game.gore.crater(at, 7.0)
				else:
					Game.gore.churn(at, v, bool(t["mine"]))
			if sfx and float(t["splash"]) > 0.0:
				Game.boom.play_explosion("shell" if float(t["splash"]) >= 10.0 else "small", at)
			elif sfx and t["mine"]:
				if randf() < 0.35:
					sfx.play("ground_hit", -14.0, 0.12, at.distance_to(player.pos))
		_tq = false
		if slot >= 0:
			t["pool"].put(slot)
		_tracers.remove_at(i)
		return true
	t["pos"] = np
	t["vel"] = v
	if slot >= 0:
		_place_streak(t["pool"].mm, slot, np, v, age, life, float(t["sc"]), t["heavy"], false, float(t.get("tl", 1.0)))
	return false


func _move_tracers_par(dt: float, swarm: Swarm, hs: bool) -> void:
	_trn.par_begin(_tracers, dt, _trn_ctx(swarm))
	var mc = Misconduct.live
	for i in range(_tracers.size() - 1, -1, -1):
		var t: Dictionary = _tracers[i]
		_trn.par_predict(i, FortClass._sk_c, FortClass._sk_r, FortClass._sk_frame, FortClass._ft_tried)
		_tq = true
		var skf := FortClass._sk_frame
		var ftt := FortClass._ft_tried
		var mgf: int = swarm._mgrid_f
		var mcg: float = mc._grid_t if mc != null else 0.0
		var subn: int = Game.props._sub.size() if Game.props else 0
		var trc := Props.tree_calls
		var mt: int = swarm.mass_struck  # (a mass_strike that struck: its miss only counts _mtest, nothing else)
		_ps_xf = Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.INF)
		var gone := _tracer_step(i, t, dt, swarm, hs)
		if skf != FortClass._sk_frame or ftt != FortClass._ft_tried or mgf != swarm._mgrid_f or (mc != null and mcg != mc._grid_t):
			_tq = false  # (a cache built on the way: a side effect)
		if mt != swarm.mass_struck:
			_tq = false  # (mass_strike struck one of a formation's mass)
		if Game.props and subn != Game.props._sub.size():
			_tq = false  # (a tree cell's index built)
		_trn.par_check(i, gone, _tq, swarm.hit_cause, _ps_xf, Props.tree_calls - trc)
	var pn: PackedInt64Array = _trn.par_counts()
	for k in 6:
		_trn_pn[k] = pn[k]
	if _trn_pfirst == "" and pn[3] > 0:
		_trn_pfirst = _trn.par_first()


## (exit) the parity summary, if it ran.
static func trn_parity_line() -> String:
	if _trn_pn[0] == 0:
		return ""
	return "TRACER PARITY %s: %d rounds compared, %d flown by the native pass alone, %d handed to the GDScript, %d different (Terrain.height's port %d / %d exact)%s" % [
		"PASS" if _trn_pn[3] == 0 else "FAIL", _trn_pn[0], _trn_pn[1], _trn_pn[2], _trn_pn[3], _trn_pn[5], _trn_pn[4],
		"" if _trn_pfirst == "" else " (first: %s)" % _trn_pfirst]


func _exit_tree() -> void:
	if _trn_par:
		var line := trn_parity_line()
		LogBatch.out(line if line != "" else "TRACER PARITY FAIL: no rounds compared (the native pass never ran)")
	elif _trn != null and "--tracer-stats" in OS.get_cmdline_user_args():
		var st: PackedInt64Array = _trn.stats()
		LogBatch.out("TRACER STATS: %d round-steps flown by the native pass alone; handed to the GDScript by why (pool/marker, clinger, cosmetic, crack, swarm, mass-height, mass-grid, mass, building, trees, fort-cache, fort, hlaser, army-grid, army, mass-strike, ground/life): %s; its own time, ms (the tick's context, the swarm's trace, the mass's, the buildings', the rest of a round's tests, its streak): %s" % [st[0], st.slice(1, 18), Array(st.slice(18)).map(func(u): return u / 1000)])


func _move_tracers(dt: float) -> void:
	var swarm: Swarm = Game.swarm
	# (--cpuprof: the tick's split, summed over the rounds: weap.tr.swarm (Swarm.trace), weap.tr.mass (trace_mass),
	# weap.tr.world (the tunnels' rock, buildings, trees, the targets, Fort- / Heavy Laser-class, the army); with the
	# native pass weap.tr.native, its own time (these then only the rounds handed to the GDScript))
	var hs := Hitch.on and Hitch.sub
	_tr_t0 = Hitch.ts()
	_tr_us_sw = 0
	_tr_us_ms = 0
	_trw.fill(0)
	var mode := _trn_mode(swarm)
	if mode == 1 and _tracers.is_empty():
		_trn.invalidate()  # (no round in flight: the tick's world isn't gathered for nothing, 20-100 us a tick; the mirror read afresh at the next round)
	elif mode == 1:
		_move_tracers_nx(dt, swarm, hs)
	elif mode == 2:
		_move_tracers_par(dt, swarm, hs)
	else:
		if _trn != null:
			_trn.invalidate()  # (the mirror: read afresh when the native pass runs again)
		for i in range(_tracers.size() - 1, -1, -1):
			_tracer_step(i, _tracers[i], dt, swarm, hs)
	if swarm:
		swarm.round_ctx = null
	var hq := Hitch.ts()  # (--cpuprof: the streaks' own pass, then the sparks and puffs)
	if hs:
		Hitch.add_s("weap.tr.pass", hq - _tr_t0)

	if hs:
		Hitch.add_s("weap.tr.swarm", _tr_us_sw)
		Hitch.add_s("weap.tr.mass", _tr_us_ms)
		for k in _TRW.size():
			Hitch.add_s(_TRW[k], _trw[k])
	_move_sparks(dt)
	_rich_tick()
	var n := _puffs.size()
	var i := 0
	while i < n:
		var f: Dictionary = _puffs[i]
		f["life"] = float(f["life"]) - dt
		if float(f["life"]) <= 0.0:
			f["pool"].put(int(f["slot"]))
			if f["pool"] == _puff_pool:
				_dust_n -= 1
			n -= 1
			_puffs[i] = _puffs[n]  # swap-remove: order doesn't matter
			_puffs.resize(n)
			continue
		var k := 1.0 - float(f["life"]) / float(f["max"])
		var mm: MultiMesh = f["pool"].mm
		if f["pool"] == _puff_pool:
			# Dust: swells a little and thins out to nothing (no pop at the end).
			mm.set_instance_transform(int(f["slot"]), Transform3D(Basis.from_scale(Vector3.ONE * float(f["size"]) * (1.0 + k * (DUST_GROW - 1.0))), f["at"]))
			mm.set_instance_color(int(f["slot"]), Color(1, 1, 1, (1.0 - k) * (1.0 - k)))
		else:
			f["at"] = (f["at"] as Vector3) + (f["vel"] as Vector3) * dt
			if _rich == 1 and f["pool"] == _flash_pool:
				# (rich: a fireball swells less and cools and fades over its life, instead of a disc growing 3.5x and vanishing)
				mm.set_instance_transform(int(f["slot"]), Transform3D(Basis.from_scale(Vector3.ONE * float(f["size"]) * (1.0 + k * 1.2)), f["at"]))
				mm.set_instance_color(int(f["slot"]), Color(1, 1, 1, (1.0 - k) * (1.0 - 0.5 * k)))
			else:
				mm.set_instance_transform(int(f["slot"]), Transform3D(Basis.from_scale(Vector3.ONE * float(f["size"]) * (1.0 + k * 2.5)), f["at"]))
		i += 1
	if hs:
		Hitch.lap_s("weap.tr.puffs", hq)


## One streak's instance (see shaders/tracer.gdshader for the encoding): the head on the round,
## the tail back along its motion relative to the camera over the exposure (no longer than its
## age: it grows out of the muzzle), width and brightness in the basis' lengths.
## `slug`: the AP dart: a short, bright, tight streak (no fade-in: it leaves the muzzle hot).
## Tests: --tracerw=<k> scales every streak's width (the A/B shots for the Developer).
static var tracer_w := _arg_f("--tracerw=", 1.0)


static func _arg_f(key: String, d: float) -> float:
	for a in OS.get_cmdline_user_args():
		if a.begins_with(key):
			return float(a.substr(key.length()))
	return d


## SHOW-ONLY TRACERS (the Developer 2026-11-16: more of the A-10's stream on screen when the frame has room, never fewer than
## before, and no tracer that "hits something but because it's fake nothing happens"). A gatling's live rounds are one in
## BUNDLE (A10Guns; the AI's MECH_NEAR_THIN), each carrying the others' damage; these fill the stream between them: drawn only,
## no hit tests (the costly part), pooled in the rifle pool. Each one FOLLOWS a live round (its leader: the one fired just before
## it, on the same line, a round's gap behind) and stops where that round stopped: the leader's pool slot released
## (FxPool.gen) = it hit or burnt out, so its flown distance is known and the follower ends there too. One with no leader
## (the AI's struck-at-once rounds) ends at its mark (`lim`).
## How many per live round: ghost_level(), by the frame rate against its target (the fps cap, else the screen's refresh): 2 held
## at it (every round of the gatling drawn), 1 slipping, 0 well under (as before). Down quickly, up slowly; never past GHOST_POOL_K of the pool.
const GHOST_POOL_K := 0.7
var _ghosts: Array = []  # {slot, start, vel, sc, tl, wait, age, life, spd, lslot, lgen, la, lim}
var _ghost_lv := 2
var _ghost_cpu := 0.0  # the frame rate it last went by
var _ghost_hold := 0.0  # s the wanted level has differed from the current one
var _ghost_log := "--ghost-log" in OS.get_cmdline_user_args()  # (once a second: the level, the CPU time, how many)
var _ghost_lt := 0.0
var _ghost_force := _ghost_arg()  # (--ghost-level=N: held at N, for measuring)
var _ghost_us := 0
var _ghost_ends := PackedInt32Array([0, 0, 0])  # (--ghost-log: ended by their life, where their leader stopped, at their mark)
var _ghost_burn := int(_arg_s("--cpu-burn=", "0"))
var _ghost_bt := 0.0
var _ghost_tgt := float(_arg_s("--ghost-target=", "0"))
## (perf 2026-11-20) the followers flown and placed natively (GhostCore, native/swarm/src/ghost_core.h): the same flight, ends
## and streaks as the loop below, a few times cheaper with four A-10s' streams in the air. --ghost-gd: the GDScript loop (the A/B);
## a dll without GhostCore: the loop too.
var _gcore = null
var _gcore_tried := false


func _ghost_core():
	if not _gcore_tried:
		_gcore_tried = true
		if ClassDB.class_exists("GhostCore") and not ("--ghost-gd" in OS.get_cmdline_user_args()):
			_gcore = ClassDB.instantiate("GhostCore")
			_gcore.setup(EXPOSURE, FADE_IN, FADE_OUT, tracer_w)
	return _gcore


func _ghost_n() -> int:
	return _gcore.size() if _gcore != null else _ghosts.size()


static func _arg_s(key: String, dflt: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with(key):
			return a.substr(key.length())
	return dflt


static func _ghost_arg() -> int:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--ghost-level="):
			return int(a.substr(14))
	return -1


func ghost_level() -> int:
	return _ghost_lv


## Up to n followers of the live round `t` (a _tracers entry just spawned), `gap` s apart behind it.
func add_ghosts(t: Dictionary, n: int, gap: float) -> void:
	var ls: int = t["slot"]
	if n <= 0 or ls < 0 or t["pool"] != _rifle_pool:
		return
	var gc = _ghost_core()
	if gc != null:
		var spd0 := (t["vel"] as Vector3)
		for k in n:
			gc.add(t["start"], spd0, float(t["sc"]), float(t.get("tl", 1.0)), gap * float(k + 1), float(t["life"]), ls, _rifle_pool.gen[ls], -1.0)
		return
	for k in n:
		_ghosts.append({"slot": -1, "start": t["start"], "vel": t["vel"], "sc": t["sc"], "tl": float(t.get("tl", 1.0)), "wait": gap * float(k + 1),
			"age": 0.0, "life": float(t["life"]), "spd": (t["vel"] as Vector3).length(), "lslot": ls, "lgen": _rifle_pool.gen[ls], "la": 0.0, "lim": -1.0})


## A follower with no live round to follow: flies from `from` at `vel` and ends `lim` m on (its mark), after `wait` s.
func add_ghost_to(from: Vector3, vel: Vector3, lim: float, sc: float, tl: float, wait := 0.0) -> void:
	var gc = _ghost_core()
	if gc != null:
		gc.add(from, vel, sc, tl, wait, 2.2, -1, 0, lim)
		return
	_ghosts.append({"slot": -1, "start": from, "vel": vel, "sc": sc, "tl": tl, "wait": wait, "age": 0.0, "life": 2.2,
		"spd": vel.length(), "lslot": -1, "lgen": 0, "la": 0.0, "lim": lim})


func _ghost_tick(dt: float) -> void:
	if _ghost_burn > 0:  # (--cpu-burn=MS: a pretend heavy scene, MS of busy CPU a tick, from 3 s in, for showing the level drop)
		_ghost_bt += dt
		if _ghost_bt > 3.0:
			var b0 := Time.get_ticks_usec()
			while Time.get_ticks_usec() - b0 < _ghost_burn * 1000:
				pass
	# (Performance's TIME_PROCESS counts the wait for the next frame too (22 ms at a steady 60 fps), so no use as a CPU budget:
	# the frame rate against its target instead. They cost ~0.4 ms a frame with both rotaries' full stream in the air (190 of
	# them, measured 2026-11-16), so: held at the target, every round drawn; slipping, fewer; well under, none (as before))
	var fps := float(Engine.get_frames_per_second())
	var tgt := float(Engine.max_fps) if Engine.max_fps > 0 else DisplayServer.screen_get_refresh_rate()
	if tgt <= 0.0:
		tgt = 60.0
	if _ghost_tgt > 0.0:  # (--ghost-target=FPS: a recording's own rate (the movie writer runs the game slower than real time))
		tgt = _ghost_tgt
	_ghost_cpu = fps
	var want := 2 if fps >= 0.95 * tgt else (1 if fps >= 0.85 * tgt else 0)
	if _ghost_force >= 0:
		want = _ghost_force
	if want == _ghost_lv:
		_ghost_hold = 0.0
	else:
		_ghost_hold += dt
		if _ghost_hold > (0.25 if want < _ghost_lv else 1.5):
			_ghost_lv = want
			_ghost_hold = 0.0
	if _ghost_log:
		_ghost_lt += dt
		if _ghost_lt >= 1.0:
			_ghost_lt = 0.0
			LogBatch.out("GHOSTS level %d, %.0f fps (%d), %d in flight, rifle pool %d used, their step %.3f ms a frame; ended: %d life, %d at the leader, %d at the mark" % [_ghost_lv, _ghost_cpu, Engine.get_frames_per_second(), _ghost_n(), _rifle_pool.used(), _ghost_us / 1000.0 / maxf(Engine.get_frames_per_second(), 1.0), _ghost_ends[0], _ghost_ends[1], _ghost_ends[2]])
			_ghost_us = 0
	if _gcore != null:
		_ghost_tick_nx(dt)
		return
	if _ghosts.is_empty():
		return
	var gt0 := Time.get_ticks_usec() if _ghost_log else 0
	var cap := int(_rifle_pool.mm.instance_count * GHOST_POOL_K)
	for i in range(_ghosts.size() - 1, -1, -1):
		var g: Dictionary = _ghosts[i]
		var ls: int = g["lslot"]
		g["la"] = float(g["la"]) + dt
		if float(g["lim"]) < 0.0 and ls >= 0 and _rifle_pool.gen[ls] != int(g["lgen"]):
			g["lim"] = maxf(float(g["la"]) - dt * 0.5, 0.0) * float(g["spd"])  # (the leader's flown distance when it ended: mid-way through its last step)
		var slot: int = g["slot"]
		if float(g["wait"]) > 0.0:
			g["wait"] = float(g["wait"]) - dt
			if float(g["wait"]) > 0.0:
				continue
		if slot < 0:
			slot = _rifle_pool.take(Transform3D(Basis.from_scale(Vector3.ONE * 0.0001), g["start"])) if _rifle_pool.used() < cap else -1
			if slot < 0:
				_ghosts.remove_at(i)
				continue
			g["slot"] = slot
			(_rifle_pool.mm as MultiMesh).set_instance_color(slot, TINT_OWN)
		var age := float(g["age"]) + dt
		g["age"] = age
		var v0: Vector3 = g["vel"]
		var lim := float(g["lim"])
		if age >= float(g["life"]) or (lim >= 0.0 and age * float(g["spd"]) >= lim):
			if _ghost_log:
				_ghost_ends[0 if age >= float(g["life"]) else (1 if ls >= 0 else 2)] += 1
			_rifle_pool.put(slot)
			_ghosts.remove_at(i)
			continue
		var at: Vector3 = (g["start"] as Vector3) + v0 * age + Vector3(0, -4.9 * age * age, 0)
		var tl := minf(float(g["tl"]), age / minf(age, EXPOSURE))  # (its tail never back past the muzzle: a long-drawn A-10 streak just out of it)
		_place_streak(_rifle_pool.mm, slot, at, v0 + Vector3(0, -9.8 * age, 0), age, float(g["life"]) - age, float(g["sc"]), false, false, tl)
	if _ghost_log:
		_ghost_us += Time.get_ticks_usec() - gt0


## _ghost_tick's loop, natively (GhostCore): the leaders' ends and the waits, then the pool's slots for those out of their wait
## (here: the pool is the GDScript's), then the flight and the streaks; the ended ones' slots back in the pool.
func _ghost_tick_nx(dt: float) -> void:
	if _gcore.size() == 0:
		return
	var gt0 := Time.get_ticks_usec() if _ghost_log else 0
	var need: int = _gcore.ready(dt, _rifle_pool.gen)
	var slots := PackedInt32Array()
	if need > 0:
		var cap := int(_rifle_pool.mm.instance_count * GHOST_POOL_K)
		var mm: MultiMesh = _rifle_pool.mm
		for k in need:
			if _rifle_pool.used() >= cap:
				break
			var slot: int = _rifle_pool.take(Transform3D(Basis.from_scale(Vector3.ONE * 0.0001), Vector3(0, -9999, 0)))
			if slot < 0:
				break
			mm.set_instance_color(slot, TINT_OWN)
			slots.append(slot)
	var ended: PackedInt32Array = _gcore.step(dt, slots, _rifle_pool.mm, view_vel)
	for slot in ended:
		_rifle_pool.put(slot)
	if _ghost_log:
		var e: PackedInt32Array = _gcore.take_ends()
		for k in 3:
			_ghost_ends[k] += e[k]
		_ghost_us += Time.get_ticks_usec() - gt0


## tl: the streak's length times this (a tracer's "tl": the A-10's rounds drawn long, the Developer 2026-11-07 "extend the tracers length to make it
## seem like more are being fired").
func _place_streak(mm: MultiMesh, slot: int, at: Vector3, v: Vector3, age: float, life: float, sc: float, shell: bool, slug := false, tl := 1.0) -> void:
	# (the 120 mm slug: a bright white-hot streak, the dart's tracer burning, hot from the muzzle; was no tracer,
	# the Developer 2026-10-15, until the elephant gun 2026-10-25)
	var tail := (view_vel - v) * minf(age, SLUG_EXPOSURE if slug else (SHELL_EXPOSURE if shell else EXPOSURE)) * tl
	var k := sc * (2.6 if slug else (1.8 if shell else 1.15))
	if age < FADE_IN and not slug:
		k *= 0.3 + 0.7 * age / FADE_IN
	if life < FADE_OUT:
		k *= maxf(life, 0.0) / FADE_OUT
	var w := (2.0 if shell else 1.35) * sc * tracer_w  # (the Developer: "WAY too small", esp. the 120 mm)
	var xf := Transform3D(Basis(Vector3(w, 0, 0), Vector3(0, maxf(k, 0.003), 0), tail), at)
	mm.set_instance_transform(slot, xf)
	if _trn_par:
		_ps_xf = xf  # (--tracer-parity: the streak as placed; a headless MultiMesh keeps no transforms to read back)


## A rifle round's end on something hard: a couple of short-lived sparks burning out where it
## struck (a 120 mm shell a few more). Drawn only, never traced; only near the player.
func _burn_out(at: Vector3, v: Vector3, shell: bool) -> void:
	if player == null or at.distance_squared_to(player.pos) > SPARK_R * SPARK_R:
		return
	var back := -v.normalized()
	for k in (4 if shell else (1 if randf() < 0.5 else 2)):
		var d := (back * 0.5 + Vector3(randf_range(-1, 1), randf_range(0.2, 1.2), randf_range(-1, 1))).normalized()
		var slot: int = _rifle_pool.take(Transform3D(Basis().scaled(Vector3.ONE * 0.0001), at))
		if slot < 0:
			return
		(_rifle_pool.mm as MultiMesh).set_instance_color(slot, TINT_SPARK)
		var life := randf_range(0.08, 0.2) * (1.6 if shell else 1.0)
		_sparks.append({"slot": slot, "pos": at, "vel": d * randf_range(40.0, 110.0), "life": life, "max": life, "sc": 0.5 if shell else 0.35})


func _move_sparks(dt: float) -> void:
	var mm: MultiMesh = _rifle_pool.mm
	var n := _sparks.size()
	var i := 0
	while i < n:
		var s: Dictionary = _sparks[i]
		s["life"] = float(s["life"]) - dt
		if float(s["life"]) <= 0.0:
			_rifle_pool.put(int(s["slot"]))
			n -= 1
			_sparks[i] = _sparks[n]
			_sparks.resize(n)
			continue
		var v: Vector3 = s["vel"]
		v.y -= 9.8 * dt
		v *= 1.0 - 4.0 * dt  # quickly slowed
		s["vel"] = v
		s["pos"] = (s["pos"] as Vector3) + v * dt
		var k := float(s["life"]) / float(s["max"])
		var w: float = s["sc"]
		mm.set_instance_transform(int(s["slot"]), Transform3D(Basis(Vector3(w, 0, 0), Vector3(0, 0.4 + 1.4 * k, 0), (view_vel - v) * SPARK_EXPOSURE), s["pos"]))
		i += 1


static func _streak_mesh() -> ArrayMesh:
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(-1, 0, 0), Vector3(1, 0, 0), Vector3(-1, 0, 1), Vector3(1, 0, 1)])
	arr[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(-1, 0), Vector2(1, 0), Vector2(-1, 1), Vector2(1, 1)])
	arr[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 2, 1, 3])
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


## Where a round lands: dust, and for heavy shells a burst that hurts everything nearby.
## The 120 mm HE's burst LOOK (the Developer 2026-10-19, playtest note #1: "out of sync explosion effect ...
## remove the explosion effect for now"): off, the shell lands as a plain impact (the dust puff, the
## sparks) with its full blast damage and its explosion SOUND (ExplosionAudio) kept. true brings back the
## flash, the smoke ball, the thrown dirt and the scorched crater.
const HE_BURST_FX := false


func _impact(at: Vector3, splash: float, dmg: float, by := 0) -> void:
	if splash > 0.0:
		if HE_BURST_FX:
			_puff(at, _flash_mat, splash * 0.6, 0.25)
			_puff(at, _puff_mat, splash * 0.35, 0.6)
			if Game.gore:
				Game.gore.dirt(at, splash * 0.5, 10)
		else:
			_puff(at, _puff_mat, 2.2, 0.45)  # (as any round's strike: no fireball)
		if dmg > 0.0:
			var sq := Hitch.ts()  # (--cpuprof: weap.tr.splash the burst on the BETA (Swarm.splash_hit), weap.tr.splash.props on the rest)
			if Game.swarm.authority:
				Game.swarm.splash_hit(at, splash, dmg * 0.5, by)  # (from the blast's direction: not through a crest)
			else:
				Net.request_splash(at, splash, dmg * 0.5)
			if sq > 0:
				sq = _trw_lap(9, sq)
			var mine_burst: bool = Game.player != null and by > 0 and by == Game.player.slot and Misconduct.live != null
			if Game.props:
				var down: int = Game.props.splash(at, splash * 1.3, dmg)  # timber buildings (this machine's own rounds only)
				if mine_burst and down > 0:
					Misconduct.live.buildings_down(at, down)
			if mine_burst:
				Misconduct.live.splash_at(at, splash, dmg)  # (a friendly ground unit inside it)
			if PvpMatch.live != null and Game.player != null and by > 0 and by == Game.player.slot:
				PvpMatch.live.splash(at, splash, dmg)  # (PvP: a rival inside my burst; the host decides)
			if WoodTargets.live != null:
				WoodTargets.live.splash(at, splash, dmg * 0.5)
			if TunnelSwarm.live != null:  # (the Hive's tunnels' BETA in the burst)
				TunnelSwarm.live.splash(at, splash, dmg * 0.5, by)
			if sq > 0:
				_trw_lap(10, sq)
	else:
		_puff(at, _puff_mat, 2.2, 0.45)


func _flash(at: Vector3, cal: float, vel := Vector3.ZERO) -> void:
	_puff(at, _flash_mat, 1.5 + cal * 1.2, 0.06, vel)


## A 36 mm round's muzzle flash: a hot core at the muzzle and a jet of flame thrown out ahead
## along the bore, never the same twice; now and then a big bloom (added light stacks brighter).
## `vel`: the gun's own velocity: the flash rides with the muzzle (a fixed flash slides metres
## back off a TSF at NOE speed in its few frames).
## The 120 mm slug leaving (the Developer 2026-10-15, "real WALLOP"): a huge blast thrown out along the
## bore, a white-hot core, the side jets out of the muzzle brake, and a heavy grey cloud that hangs.
func _ap_blast(at: Vector3, dir: Vector3, k: float, vel := Vector3.ZERO) -> void:
	_puff(at + dir * 1.2 * k, _star_mat, randf_range(10.0, 14.0) * k, 0.07, vel)
	_puff(at + dir * 0.5 * k, _flash_mat, randf_range(6.0, 8.0) * k, 0.08, vel)
	_puff(at + dir * randf_range(4.0, 6.0) * k, _flash_mat, randf_range(5.0, 7.0) * k, 0.06, vel)
	var side := dir.cross(Vector3.UP).normalized()
	for sg: float in [-1.0, 1.0]:
		_puff(at + (side * sg * 2.2 - dir * 0.3) * k, _flash_mat, randf_range(3.0, 4.5) * k, 0.06, vel)
	for n in 4:
		var o := dir * randf_range(1.0, 6.0) + Vector3(randf_range(-1.5, 1.5), randf_range(-0.5, 1.5), randf_range(-1.5, 1.5))
		_puff(at + o * k, _puff_mat, randf_range(5.0, 8.0) * k, randf_range(0.9, 1.4), vel * 0.3)


## The slug's sabot coming off at the muzzle: three petals peeling away from the dart's line, glowing from the
## blast (pooled sparks: nothing allocated), and a long jet of flame along the bore. `near`: the pilot's own.
func _sabot(at: Vector3, dir: Vector3, vel: Vector3, near: bool) -> void:
	_puff(at + dir * 9.0, _flash_mat, randf_range(5.0, 7.0) * (1.0 if near else 0.75), 0.06, vel)  # (the jet out along the line)
	if player == null or at.distance_squared_to(player.pos) > SPARK_R * SPARK_R:
		return
	var u := dir.cross(Vector3.UP)
	u = u.normalized() if u.length_squared() > 0.01 else Vector3.RIGHT
	var w := dir.cross(u)
	var a0 := randf() * TAU
	for n in 3:
		var a := a0 + TAU * n / 3.0
		var out := (dir + (u * cos(a) + w * sin(a)) * 0.55).normalized()
		var slot: int = _rifle_pool.take(Transform3D(Basis().scaled(Vector3.ONE * 0.0001), at))
		if slot < 0:
			return
		(_rifle_pool.mm as MultiMesh).set_instance_color(slot, TINT_SLUG)
		var life := randf_range(0.35, 0.5)
		_sparks.append({"slot": slot, "pos": at + dir * 2.0, "vel": vel + out * randf_range(160.0, 220.0), "life": life, "max": life, "sc": 0.9 if near else 0.6})


func _rifle_flash(at: Vector3, dir: Vector3, k: float, vel := Vector3.ZERO) -> void:
	k *= RIFLE_FLASH_K
	_puff(at + dir * 0.9 * k, _star_mat, randf_range(4.5, 7.0) * k, 0.045, vel, true)  # jagged blast
	_puff(at + dir * 0.4 * k, _flash_mat, randf_range(2.2, 3.4) * k, 0.055, vel, true)
	_puff(at + dir * randf_range(2.2, 3.6) * k, _flash_mat, randf_range(1.8, 3.0) * k, 0.045, vel, true)
	var side := dir.cross(Vector3.UP).normalized()
	if side.length_squared() > 0.5 and randf() < 0.5:  # (the brake's side jets, now and then)
		var sg := 1.0 if randf() < 0.5 else -1.0
		_puff(at + (side * sg * 1.1 + dir * 0.3) * k, _flash_mat, randf_range(1.2, 2.0) * k, 0.035, vel, true)
	if randf() < 0.3:
		_puff(at + dir * randf_range(0.8, 1.6) * k, _flash_mat, randf_range(4.5, 6.0) * k, 0.03, vel, true)


## The 36 mm muzzle flash's size (the Developer 2026-10-16: bigger, sell the huge guns).
const RIFLE_FLASH_K := 1.35

## The 36 mm flash from the seat (the Developer 2026-11-11: with all four guns out in the forward sweeper "the flash becomes too
## much to the point you cant see"). Outside it's unchanged. From the seat: the pylon guns, nearest the eye line, flash
## SEAT_PYLON_K of a hand gun's, every SEAT_PYLON_BIG-th round SEAT_PYLON_BIG_K (spaced, as the tracers are); and the flashes
## share one budget: a round within SEAT_CROWD_MS of the last seat flash draws only a small core, so four guns read as four
## guns, not one white-out.
const SEAT_PYLON_K := 0.55
const SEAT_PYLON_BIG := 3
const SEAT_PYLON_BIG_K := 0.85
const SEAT_CROWD_MS := 35
const SEAT_CROWD_K := 0.6
var _seat_flash_ms := -1000
var _seat_pyl_n := 0


func _seat_flash(at: Vector3, dir: Vector3, pylon: bool, vel: Vector3) -> void:
	var now := Time.get_ticks_msec()
	var crowded := now - _seat_flash_ms < SEAT_CROWD_MS
	var k := 1.0
	if pylon:
		_seat_pyl_n += 1
		k = SEAT_PYLON_BIG_K if _seat_pyl_n % SEAT_PYLON_BIG == 0 else SEAT_PYLON_K
	if crowded:  # (another gun flashed a moment ago: just the core)
		k *= SEAT_CROWD_K * RIFLE_FLASH_K
		_puff(at + dir * 0.4 * k, _flash_mat, randf_range(2.2, 3.4) * k, 0.045, vel, true)
		return
	_seat_flash_ms = now
	_rifle_flash(at, dir, k, vel)


## A pylon gun's spent case (the 87-P's 36 mm, the 57 mm's big one): out of the mount's side, outboard.
func _pylon_case(i: int, muzzle: Vector3, dir: Vector3, size: float) -> void:
	var side := dir.cross(Vector3.UP).normalized() * (-1.0 if i == 0 else 1.0)
	if side.length_squared() < 0.5:
		return
	var port := muzzle - dir * (4.0 + 1.5 * size) + side * 0.6
	fx.eject(port, side, dir, player.vel, size if fp != null and fp.is_visible_in_tree() else size * 0.7, size < 1.2)  # (1.7: the 57 mm's, always cased)


## Which bloom / kick profile a gun uses (BLOOM, VIEW_KICK): the hand 36 mm ("mg36" the GUNNER's MG), the
## pylon 87-P, the 57 mm, the 120 mm (the Type 87's HE barrel, the STRIKER's pintle cannons).
static func gun_kind(slot: String, g: Dictionary) -> String:
	var cal := float(g.get("cal", 1.0))
	if cal >= 2.0:
		return "c120"
	if cal >= 1.5:
		return "ac57"
	if slot == "pintles":
		return "pylon36"
	return "mg36" if String(g.get("name", "")) == "MG 36mm" else "hand36"


## A round's direction: uniform over a disc of half-angle `spread` (radians) round `aim`.
static func _spread_dir(aim: Vector3, spread: float) -> Vector3:
	if spread <= 0.0:
		return aim
	var u := aim.cross(Vector3.UP)
	if u.length_squared() < 0.0001:
		u = aim.cross(Vector3.RIGHT)
	u = u.normalized()
	var w := u.cross(aim).normalized()
	var a := randf() * TAU
	var r := spread * sqrt(randf())
	return (aim + (u * cos(a) + w * sin(a)) * r).normalized()


func _puff(at: Vector3, mat: Material, size: float, life: float, vel := Vector3.ZERO, muzzle := false) -> void:
	if _puffs.size() > (MAX_PUFFS + MUZZLE_ROOM if muzzle else MAX_PUFFS):
		return
	var pool = _flash_pool if mat == _flash_mat else (_star_pool if mat == _star_mat else _puff_pool)
	var dust: bool = pool == _puff_pool
	if dust and (_dust_n >= MAX_DUST or (_dust_n > MAX_DUST / 2 and randf() < 0.5)):
		return
	var slot: int = pool.take(Transform3D(Basis.from_scale(Vector3.ONE * size), at))
	if slot < 0:
		return
	if dust:
		_dust_n += 1
	if pool != _star_pool:
		(pool.mm as MultiMesh).set_instance_color(slot, Color(1, 1, 1, 1))
	_puffs.append({"slot": slot, "pool": pool, "at": at, "life": life, "max": life, "size": size, "vel": vel})


## PARTICLES FULL or not (DefenceFx.rich): the dust and flash pools' look, swapped on a change (a frame's check).
func _rich_tick() -> void:
	var r := int(DefenceFxS.rich())
	if r == _rich:
		return
	_rich = r
	_puff_pool.node.material_override = _puff_rich if r == 1 else _puff_mat
	_flash_pool.node.material_override = _flash_rich if r == 1 else _flash_mat
	_tracer_mat.set_shader_parameter("rich", float(r))  # (a thinner hot core in a softer glow: shaders/tracer.gdshader)
	if fx != null:
		fx.set_rich(r == 1)


## A starburst: a hot core with ragged spikes (each spike its own length and width).
static func _star_texture() -> ImageTexture:
	var n := 64
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 36
	var spikes := []
	for k in 7:
		spikes.append([rng.randf() * TAU, rng.randf_range(0.55, 1.0), rng.randf_range(10.0, 26.0)])
	for y in n:
		for x in n:
			var d := Vector2(x + 0.5 - n * 0.5, y + 0.5 - n * 0.5) / (n * 0.5)
			var r := d.length()
			var a := atan2(d.y, d.x)
			var v := exp(-r * r * 9.0)
			for sp in spikes:
				var da := absf(wrapf(a - float(sp[0]), -PI, PI))
				v += exp(-da * da * float(sp[2]) * float(sp[2])) * clampf(1.0 - r / float(sp[1]), 0.0, 1.0)
			v = clampf(v, 0.0, 1.0) * clampf((1.0 - r) * 4.0, 0.0, 1.0)
			img.set_pixel(x, y, Color(1, 1, 1, v))
	return ImageTexture.create_from_image(img)


func _unshaded(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = c
	return m
