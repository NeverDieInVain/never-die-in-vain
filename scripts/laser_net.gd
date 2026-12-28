class_name LaserNet
extends Node3D
## The Laser-class: four of them buried at the centre of the main BETA herd (they are swarm
## creatures, Game.swarm.lasers, and can be killed). Every frame each living one traces a real
## sight line to the player over the heightmap and a curved Earth; BETA bodies in between
## block it (Laser-class never fire through other BETA). On top of that they only fire above
## an angle that climbs steeply as you close in: far off the sky is merely dangerous, near
## them nothing can fly. One pass along each line gives the exact height above which that
## Laser can see you: the ceiling the altimeter shows. They ignore anything on the ground.
## Seeing is not shooting: a Laser-class fires only down a line clear of its own kind (the
## friendly-fire check, masked_line / shooter_at, below): the ceiling stays the terrain's.
##
## TWO CEILINGS (the Developer, 2026-10-11):
## - The DISPLAYED ceiling (the HUD's CEIL and OPS / LASER CEILING readout, the ladder, the red
##   sheet, the minimap, and what the AI wing obeys): the standing OPS CEILING (ops_ceiling m over
##   the ground, the machine's top: doctrine for the whole area of operations wherever Laser-class
##   are about) and, below it, the sight lines of the CONFIRMED Laser-class groups (reported by
##   command, spotted within SPOT_R, or given away by a beam): lower with clear sight and closer
##   range, terrain shadows giving cover. The two blend smoothly (a soft minimum, SMOOTH_K wide).
## - The BURN ceiling (where a Laser-class actually charges and fires: the player, the AI wing):
##   a confirmed group's real sight line, and an unconfirmed group's sight line only ABOVE the ops
##   ceiling. So under the displayed ceiling nothing burns you; above the ops ceiling a group nobody
##   has reported can (the surprise), and that beam confirms it (the radio, the HUD, the ceiling drops).
## Neither ever comes lower than CEIL_FLOOR over the ground (the machine's top: a TSF standing or
## walking is never inside it), nor the feet's own FLOOR.
## No Laser-class alive in the whole swarm (asleep ones too): no ceiling at all (the sky is open).

## THE LORE RULES (the Developer 2026-11-18, from the Codex's Diagram 1, "Conceptual Diagram of the Laser Class's
## Firing Range": they "arent really the big threat they are meant to be"). On by default; --lasers=old: the rules above.
##   - no range cap: the sight line over the terrain and the Earth's curve decides (max_range RANGE, far rule off);
##   - the Earth's curve x2 (LORE_EARTH_K: R / 2, every horizon x0.71): on flat ground a walking TSF's torso is
##     in sight to ~14 km, an NOE crouch's to ~11 km (the Codex's real Earth: 22 km for a whole 18 m TSF);
##   - the sight must reach the TORSO (TORSO_K of the machine's top, sight_top), not just a head over the horizon;
##   - no firing envelope (it shoots down off a hill and up close alike) and no floor: a TSF on its feet is a target;
##   - THE LIVING SHIELD, so it isn't hopeless: the friendly-fire check runs the whole line where it's low (not just
##     its two ends), each body clears LORE_MASK_MH round it, and any BETA within LORE_SPLASH of the target (the
##     beam's plasma blast would take it too) holds the fire. Fight in or at the herd: safe. Alone in the open: burned.
static var lore := "--lasers=lore" in OS.get_cmdline_user_args()
const LORE_EARTH_K := 0.5
const TORSO_K := 0.62  # (16 m upright -> ~10 m, the NOE crouch's 6 m -> ~3.7 m)
const LORE_ENV_H := -1.0e9  # (the envelope's floor so far down it never governs: the native sight takes it as ENVELOPE_H)
const LORE_MASK_MH := 8.0
const LORE_SPLASH := 60.0


## The height over the feet a Laser-class's sight has to reach on a machine `top` tall (the lore rules: its torso).
static func sight_top(top: float) -> float:
	return top * TORSO_K if lore else top


const CeilFieldDump = preload("res://scripts/ceil_field_dump.gd")  # (tests: --ceilfield)

## ITS NUMBERS FROM MODS (0.7.12): the ones below read with BetaKinds.num are data/beta_kinds.json's laser.fire (docs/MODDING.md
## "The lasers"), read once as this script loads; each one's fallback here is the game's own. The ceilings, the HUD, the
## hologram, the wing, the carrier and the shots all ask this file, so they all have the same ones. A mission's own
## recharge / charge are times what the mod did to the game's (COOLDOWN_K, CHARGE_K); its own ops ceiling and range stand.

signal strike(site: Vector3)
signal charge_started(group: int)

const EARTH_R := 6.37e6
const RANGE := 40000.0  # (no sight line is ever traced further)
## The Laser-class's effective range (a mission's laser_far "range" stretches it): beyond it a group
## neither shapes any ceiling nor fires. The last RANGE_FADE metres lift its ceiling away smoothly
## (RANGE_FADE_H) rather than cutting it off. 12 km: a group a few km behind the BETA lines still owns
## the sky over the fight where it really has the line of sight; one 15-40 km off doesn't (Story Mission
## 2's Okumura nest, 20.5 km out, is the story's own: its laser_far range is 25 km).
static var EFFECTIVE_RANGE: float = BetaKinds.num("laser.fire.range", 12000.0)
static var RANGE_FADE: float = minf(BetaKinds.num("laser.fire.range_fade", 2000.0), EFFECTIVE_RANGE * 0.9)
const RANGE_FADE_H := 800.0
var max_range := EFFECTIVE_RANGE
const EYE_GAME := 6.0
static var EYE: float = BetaKinds.num("laser.fire.sight.eye", EYE_GAME)  # the Laser-class's eyes: 4 m at 3.6 m tall, x1.5 with its size (Swarm.SIZE_K, the Developer 2026-10-22: 5.5 m). TRIAL: the firing floor (envelope_floor) measures from here, so it sits 2 m higher than before (a little easier to slip under). If playtests find it too hard / weird, put 4.0 back for the firing rule (the beam can still start at 6 m).
static var FLOOR: float = BetaKinds.num("laser.fire.ceiling.floor", 10.0)  # feet this close to the ground are not a target: they prioritise flyers
## The firing envelope: the height above a Laser's eye it can reach at distance D is
## ENVELOPE_H * (1 - exp(-D / ENVELOPE_L)): ~13 m at 100 m, ~55 m at 500 m, ~90 m at 1 km.
static var ENVELOPE_H: float = BetaKinds.num("laser.fire.ceiling.envelope_height", 150.0)
static var ENVELOPE_L: float = BetaKinds.num("laser.fire.ceiling.envelope_length", 1100.0)
## laser.fire.ceiling.envelope 0: no firing envelope at all, only the sight line counts (nor THE NEAR FIELD's and the far rule's).
static var NO_ENVELOPE: bool = BetaKinds.num("laser.fire.ceiling.envelope", 1.0) < 0.5
## THE SQUEEZE (the Developer 2026-11-18: "up close the ceiling was like 50 metres high, super generous"; "I want 1 km
## safe at ground level but jumping a Destroyer at this range is risky"): inside ENV_SQ_FROM the envelope is
## ENV_NEAR_K of the curve, easing back to the full curve by ENV_SQ_TO (the run-in unchanged). Over the Laser's
## ground (eye + 6 m): ~21 m at 500 m, ~30 m at 1 km, ~49 m at 1.5 km, ~86 m at 2 km, ~125 m at 2.5 km, as before
## from 3 km. The native sight takes the same three numbers (LaserSight.bind).
static var ENV_NEAR_K: float = BetaKinds.num("laser.fire.ceiling.near_k", 0.27)
static var ENV_SQ_FROM: float = BetaKinds.num("laser.fire.ceiling.near_from", 1000.0)
static var ENV_SQ_TO: float = maxf(BetaKinds.num("laser.fire.ceiling.near_to", 3000.0), ENV_SQ_FROM + 1.0)
## (The crowd's backs used to be added to the ground under every formation the sight line crossed
## (BETA_WALL, 3.5 m): with the eye only 4 m up, a 1 m bump inside the Laser-class's own herd then cast
## a shadow tens of metres high kilometres away, the herd's edge left a crease and a marching herd
## dragged the whole ceiling with it. The bodies are the shot's business now (masked_line): the
## ceiling is the terrain's.)
## The displayed ceiling (see the top): the ops ceiling, its soft blend with the confirmed dips, the floor.
static var OPS_CEIL: float = BetaKinds.num("laser.fire.ceiling.ops", 100.0)  # m over the ground (the machine's top): the default doctrine ceiling (a mission's "ops_ceiling")
static var CEIL_FLOOR: float = BetaKinds.num("laser.fire.ceiling.floor_top", 20.0)  # m over the ground (the machine's top): never lower (a TSF stands 16 m: +4 m)
static var SMOOTH_K: float = BetaKinds.num("laser.fire.ceiling.blend", 24.0)  # m: the ops ceiling and a dip meet in a curve this wide, never a crease
const SPOT_R := 2500.0  # m: a Laser-class this close to one of ours is spotted (its group confirmed)
## The sight-line trace: TRACE_N samples on every line whatever its length (so the field is continuous:
## no sample appears, vanishes or jumps as you move), denser at both ends (TRACE_BUNCH: the eye's own
## ground and the cover round the target matter most); the ground within NEAR_EYE of the eye and
## NEAR_TGT of the target counts in gradually (it is theirs / yours, not cover), never stepwise.
const TRACE_N := 128
const TRACE_BUNCH := 0.6
static var NEAR_EYE: float = BetaKinds.num("laser.fire.sight.near_eye", 40.0)
static var NEAR_TGT: float = BetaKinds.num("laser.fire.sight.near_target", 30.0)
## laser.fire.sight.ground 0: the ground, the woods, the walls and the spires hide nothing (the lines are traced over a flat, deep field).
static var BUILDINGS: bool = BetaKinds.num("laser.fire.sight.buildings", 1.0) >= 0.5 and BetaKinds.num("laser.fire.sight.ground", 1.0) >= 0.5  # the hard props hide you (LaserSolid)
static var SEES_THROUGH: bool = BetaKinds.num("laser.fire.sight.ground", 1.0) < 0.5
const CHARGE_GAME := 2.5
static var CHARGE_TIME: float = BetaKinds.num("laser.fire.charge_s", CHARGE_GAME)  # seconds of irradiation charge-up before the beam: time to react
static var CHARGE_K: float = CHARGE_TIME / CHARGE_GAME
## The charge once its sight on you is lost: it runs back at LOST_RATE s a second, after GRACE s of holding still (the wing's the same).
static var LOST_RATE: float = BetaKinds.num("laser.fire.lost_rate", 1.5)
static var GRACE: float = BetaKinds.num("laser.fire.grace_s", 0.0)
## A beam on a TSF: from KILL_DMG it's dead at once (the game's); less, that much off its hull (scorch).
const KILL_DMG := 150.0
static var DAMAGE: float = BetaKinds.num("laser.fire.damage", KILL_DMG)
## The firing creature's own animation (Swarm.laser_firing): its eyes reach full flare FIRE_LEAD s
## into the charge (the shader's LV_FLARE_T); a shot with no charge on this machine (a wingman's, a
## shell's, a beam from the host) starts it there, and it stays braced FIRE_AFTER s after the beam.
const FIRE_LEAD := 2.5
const FIRE_AFTER := 1.2
static var BEAM_TIME: float = BetaKinds.num("laser.fire.beam_s", 0.2)  # the beam lances out almost instantly, but you see it coming
const MARGIN_WARN := 10.0
const MARGIN_EXPOSURE := 25.0
const WARN_HYST := 3.0  # m: the warning levels' hysteresis (update_player)
const WARN_HOLD := 0.5  # s: and a warning level holds this long before it steps down
var _lvl_hold := 0.0
const LOOKAHEAD := 0.7  # seconds: warn about the ridge you are about to crest
## After every shot (a TSF, a wingman, an artillery shell) a Laser-class needs this long to charge
## again: until then it can't fire at anything. One number for every shot.
## It still counts in the ceiling while it recharges (the Developer 2026-11-18: "You made their laser ceiling not be
## included in calculations, but then also said they dont fire at targets not in their laser ceiling"): its sight line
## is still where it's safe, so the DISPLAYED ceiling (the HUD, the ladder, the wing's) never jumps up while one
## recharges; only the BURN ceiling (what really fires: shooter_at, the wing's shots) leaves it out (_site_ready).
## The artillery's window stays on the HUD as LASERS RECHARGING (StorySortie, nest_state), not as a lifted ceiling.
const RECHARGE_GAME := 12.0
static var RECHARGE: float = BetaKinds.num("laser.fire.cooldown_s", RECHARGE_GAME)
static var COOLDOWN_K: float = RECHARGE / RECHARGE_GAME
static var COOLDOWN_SPREAD: float = BetaKinds.num("laser.fire.cooldown_spread_s", 0.0)  # up to this much more, a shot's own (_cool: the same on every machine)
static var GROUP_GAP: float = BetaKinds.num("laser.fire.group_gap_s", 0.0)  # after any of a group fires, none of that group fires for this long (_gap_until)
## This mission's own (a sortie's DIFFICULTY grade: "laser": {"recharge", "charge"}, set by Story.setup):
## the recharge after a shot and the charge-up before one. Default: RECHARGE / CHARGE_TIME.
var recharge := RECHARGE
var charge_time := CHARGE_TIME
## THE NEAR FIELD (LASERJAGD - ANIME, the Developer 2026-10-27; docs/laserjagd_anime.md): a mission's "laser_near"
## {"skim_r", "kill_r", "skim_feet"}. Off (skim_r 0) everywhere else. Round every living Laser-class:
##   inside skim_r   the firing envelope is gone (only the terrain's sight line and the bodies hide you) and the floor
##                   comes down to skim_feet: the final approach is on the legs or skimming the surface;
##   inside kill_r   no floor at all: a TSF standing on its feet is a target where the Laser-class can see it.
## Both edges blend (NEAR_EDGE, NEAR_KILL_EDGE) so the ceiling never steps. Chaff, the sight line and the bodies
## (masked_line) still stop the shot as everywhere.
var near_skim_r := 0.0
var near_kill_r := 0.0
var near_skim_feet := 3.0
const NEAR_EDGE := 300.0
const NEAR_KILL_EDGE := 30.0
## POINT BLANK (the Developer 2026-11-18: "from 100 metres they can take a shot IF they have line of sight, and no
## friendlies blocking the shot or close enough to pose a risk"): in every mission, within POINT_BLANK_R of a living
## Laser-class the firing angle (the envelope) and the floor are gone, so a TSF on its feet is a target if the
## sight line reaches it; blended out over POINT_BLANK_EDGE. Further out the old rules stand in for the clutter
## and friendly fire the game doesn't model. The shot still holds for a body in the line (masked_line) or any
## BETA within POINT_BLANK_CROWD of the target (_crowded).
static var POINT_BLANK_R: float = BetaKinds.num("laser.fire.ceiling.point_blank", 100.0)  # (0: no such rule)
const POINT_BLANK_EDGE := 30.0
static var POINT_BLANK_CROWD: float = BetaKinds.num("laser.fire.ceiling.point_blank_crowd", 25.0)
## A shell check (Allies' projectiles): at most this many sight lines traced per shell.
## Shells are burned near their target, not mid-route (the Developer 2026-11-18): only a Laser-class within this
## flat distance of the shell takes it (intercept_shell; the AL rounds too).
static var SHELL_REACH: float = BetaKinds.num("laser.fire.targets.shell_range", 4500.0)  # (which it takes, how often: ORD_RATE)
## "laser should only prioritise artillery shells if no other good targets, a TSF close by should be the bigger
## target" (the Developer 2026-11-18): a charged Laser-class that has a TSF over its burn ceiling with a clear line
## (shooter_at's answer, the player's charge, the other players' machines over its line) is busy with it for
## BUSY_HOLD s: intercept_shell passes it by. (Ships, bombers, the supply container: intercept() as ever.)
static var BUSY_HOLD: float = BetaKinds.num("laser.fire.targets.busy_s", 1.0)
static var TSF_FIRST: bool = BetaKinds.num("laser.fire.targets.tsf_first", 1.0) >= 0.5  # (false: a shell is as good a target as the TSF over its line)
static var SHIPS: bool = BetaKinds.num("laser.fire.targets.ships", 1.0) >= 0.5  # (FleetDamage._lase_one)
var _busy := {}  # Laser-class creature id -> the `now` until which it has a TSF to fire at
const REMOTE_BUSY_SCAN := 0.25  # s between looks at the other players' machines (host: they decide their own shots)
var _remote_busy_t := 0.0

var sites: Array[Vector3] = []  # eye positions of the living Laser-class (recharging ones too: they count in the ceiling)
var _who: Array = []  # the creature behind each site (its record: kill_pressure / laser_cam / weapons still ask for it)
## THE BETA STORE (docs/beta_store_plan.md, stage 3): this file knows a BETA by its ID and reads it from the swarm's
## arrays by that id (_pos, _alive, _yaw, _det, _bl formation, _ki kind); a record is fetched (creatures[id]) only for
## a key that still lives in it (its offset "off", "latched", "lift", "sp", "lam") or to hand to a call that takes one.
var _who_id := PackedInt32Array()  # the id of the creature behind each site
const KIND_OF: Array[String] = ["tank", "warrior", "grappler", "destroyer", "laser"]  # (Swarm.KIND_I's order: the name for a kind index)


## Where BETA `id` stands: its own position if it has broken off, else its place in its formation's mass.
static func _where(sw: Swarm, id: int) -> Vector3:
	if sw._det[id] != 0:
		return sw._pos[id]
	return (sw.blobs[sw._bl[id]]["pos"] as Vector3) + sw._off[id]  # (the array: an accessor call is ~5x a read, perf 2026-12-08)


## BETA `id`'s record ({}: none, or no such id).
static func _rec(id: int) -> Dictionary:
	if id >= TUN_ID:
		return TunnelSwarm.live.laser_rec(id - TUN_ID) if TunnelSwarm.live != null else {}
	var sw = Game.swarm
	return sw.creatures[id] if sw != null and id >= 0 and id < sw.creatures.size() else {}


## UNDERGROUND (scripts/laser_tunnels.gd): on a map with Terrain.interior the rock itself is asked, not the heightmap: every question below
## that goes by a line, a ceiling or a site goes to `_tun` first. Its Laser-class are TunnelSwarm's: TUN_ID + their number there.
const TUN_ID := 1 << 24
const LaserTunnels = preload("res://scripts/laser_tunnels.gd")
var _tun: LaserTunnels = null


func _tun_check() -> void:
	if Terrain.interior == null:
		_tun = null
	elif _tun == null or not is_same(_tun.space, Terrain.interior):
		_tun = LaserTunnels.new(self, Terrain.interior)
		LogBatch.out("LASERS: underground, line of sight through the tunnels")


## A Laser-class irradiating (Swarm.laser_firing), wherever it is.
func _irradiate(id: int, lead: float, hold := Swarm.LASER_FIRE_HOLD) -> void:
	if id >= TUN_ID:
		if TunnelSwarm.live != null:
			TunnelSwarm.live.laser_firing(id - TUN_ID, lead, hold)
	elif id >= 0:
		Game.swarm.laser_firing(Game.swarm.creatures[id], lead, hold)


## A MOD'S OWN LASER-CLASS (BetaClasses, base "laser", its "fire"): what it has of its own, by class (BetaClasses.list's order):
## [charge_s, cooldown_s, cooldown_spread_s, damage, shells, bodies], NAN the Laser-class's; empty: none of its own. Only what's decided one
## Laser-class at a time: the ceiling is one for all of them (every site's line is traced in one native call with one set of numbers).
enum {CF_CHARGE, CF_COOL, CF_SPREAD, CF_DAMAGE, CF_SHELLS, CF_BODIES}
const CF_KEYS := BetaClasses.FIRE  # (in the enum's order)
var _cf: Array[PackedFloat64Array] = []
var _cf_on := false  # this mission has one with numbers of its own


func _cf_setup() -> void:
	_cf.clear()
	_cf_on = false
	for d: Dictionary in BetaClasses.list if BetaClasses.any() else []:
		var a := PackedFloat64Array()
		var f: Dictionary = d["fire"]
		if not f.is_empty():
			for k in CF_KEYS:
				a.append(float(f.get(k, NAN)))
			_cf_on = true
		_cf.append(a)
	_body_any = BODIES < 1.0 or _cf_on


## BETA `id`'s own number `k` (CF_*), else `base`.
func _own(id: int, k: int, base: float) -> float:
	if not _cf_on or id < 0:
		return base
	var cls: PackedByteArray = Game.swarm._cls
	if id >= cls.size() or cls[id] == 0:
		return base
	var a := _cf[cls[id] - 1]
	return base if a.is_empty() or is_nan(a[k]) else a[k]


## Site i's charge, of `base` (the Laser-class's, as the mission has it).
func charge_at(i: int, base: float) -> float:
	if not _cf_on or i < 0 or i >= _who_id.size():
		return base
	return base * (_own(_who_id[i], CF_CHARGE, CHARGE_TIME) / CHARGE_TIME)


## Seconds site i has to have you in sight before it fires (-1: the Laser-class's own).
func charge_need(i := -1) -> float:
	return charge_at(i, charge_time * charge_scale)


## What a beam from site i takes off a TSF's hull (KILL_DMG: dead).
func damage_at(i: int) -> float:
	return _own(_who_id[i] if i >= 0 and i < _who_id.size() else -1, CF_DAMAGE, DAMAGE)


## BETA `id`'s rest after the shot it just fired. The spread: by its id and how many it has fired, so every machine that draws its
## beams has the same.
func _cool(id: int) -> float:
	var s := recharge
	var sp := COOLDOWN_SPREAD
	if _cf_on:
		s *= _own(id, CF_COOL, RECHARGE) / RECHARGE
		sp = _own(id, CF_SPREAD, sp)
	if sp <= 0.0:
		return s
	var n: int = _shot_n.get(id, 0)
	_shot_n[id] = n + 1
	return s + sp * float(hash(Vector2i(id, n)) % 1000) / 1000.0


## BETA `id` fires now: its rest, and its group's gap.
func _shot(id: int, rest := 1.0) -> void:
	_ready_at[id] = now + _cool(id) * rest
	if _ic == 1:
		_ls.ic_ready(id, _ready_at[id])
	if GROUP_GAP > 0.0:
		var bi := int(Game.swarm._bl[id]) if id < TUN_ID else TUN_ID + TunnelSwarm.live.lgroup[id - TUN_ID]
		_gap_until[bi] = now + GROUP_GAP
		if _ic == 1:
			_ls.ic_gap(bi, _gap_until[bi])


var _shot_n := {}  # id -> shots so far (COOLDOWN_SPREAD only)
var _gap_until := {}  # swarm blob index -> the `now` its group may fire again (GROUP_GAP only)


## A beam that doesn't kill (DAMAGE, HeavyLaser.DAMAGE, the fort-laser's laser_dmg, under KILL_DMG): that much off the hull of `who` (this
## machine's pilot, or on the host an AI wingman), unless a raised Type-92 takes it.
static func scorch(who: Object, from: Vector3, dmg: float, heavy := false) -> void:
	if who == null or not is_instance_valid(who):
		return
	if who is Wingman:
		var w := who as Wingman
		if w.alive and w.phase == "mech" and not ((w.shield != null and w.shield.laser_block(from, heavy)) or ShieldBlock.cover_laser(w, w.pos, from, heavy)):
			w.take_damage("torso", dmg, "laser")
		return
	var p := who as PilotMech
	if p == null or not p.alive or p.phase != "mech":
		return
	var m = Game.last_resort.m if Game.last_resort != null else null
	if (m != null and m.shield != null and m.shield.laser_block(from, heavy)) or ShieldBlock.cover_laser(p, p.pos, from, heavy):
		return
	if m != null and p == m.player:
		m.cockpit.jolt(1.2)
		m.hud.white = 0.5
		m.audio.static_burst()
	p.take_damage("torso", dmg, "LASER STRIKE")


var _site_ready := PackedByteArray()  # per site: 1 charged (it can fire), 0 recharging (it sees, it can't shoot)

# Player state, read by the HUD and sound.
var ceiling := INF  # feet height of the DISPLAYED ceiling over the player (the HUD's, the wing's)
var margin := INF
var burn := INF  # feet height above which a Laser-class really sees the player (the BURN ceiling)
var burn_margin := INF
var ceil_src := 0  # what the displayed ceiling over the player is: 0 none, 1 the ops ceiling, 2 a confirmed group's sight (hysteresis)
var ceil_label := 0.0  # its height over the ground (m, the feet: the altimeter's figure), steadied to 5 m (the HUD's OPS / LASER CEILING)
var ops_ceiling := OPS_CEIL  # this mission's ops ceiling (m over the ground, the machine's top)
var ops_held := false  # (a mission's: no ceiling yet, its Laser-class still asleep out of the fight: SeawallSite._ceiling_tick)
var ops_on := false  # (this tick) any Laser-class alive in the swarm: the ceiling exists at all
var confirm_all := true  # every group counts as reported (false: a story's "lasers_secret", till its "lasers_known")
var _confirmed := {}  # swarm blob index -> how ("reported", "spotted", "fired"): groups confirmed one by one
var _site_conf := PackedByteArray()  # per site: 1 its group is confirmed
signal confirmed(blob: int, how: String)
## REVEAL ON FIRE (LASERJAGD and LASERJAGD (NEW), the Developer 2026-10-25: "satellites are tracking ... BETA reveal
## themselves as soon as they start firing"): a story's "lasers_reveal": "fire". The satellites track the wave's area
## (the groups count as reported: the ceiling is as ever), but a group is on the HUD (its marker on the radar, the
## tactical map, the priority diamond, the target designator; the story's "lasers:" / "tracked:" waypoints) only
## once it has fired: at a machine, a shell, a bomber, anything (or a pilot is within REVEAL_CONTACT_R of one: in
## plain sight). The host (solo: this machine) decides and tells the clients (sortie_ev "lreveal", NET_PROTOCOL 80).
var reveal_on_fire := false
var _revealed := {}  # swarm blob index -> how ("fired", "contact")
signal revealed(blob: int, how: String)
const REVEAL_CONTACT_R := 1500.0  # (in plain sight. At 800 m a group never seen firing came up so close in that the kill's waypoint jumped from the area onto it and the lead turned 5-8 g: LASERJAGD (NEW) C kitayama 4102)
var margin_ahead := INF
## The one headroom figure the HUD prints (exposure box, altitude tape): the lower of here and just ahead,
## floored so it never shows more room than there is. INF when neither has a ceiling.
func room_m() -> float:
	var r := minf(margin, margin_ahead)
	return r if is_inf(r) else floorf(r)
var level := 0  # 0 clear, 1 exposure, 2 warning, 3 acquisition
var adv := false  # this tick's level is a story's reported (advisory) ceiling, not a Laser-class's sight (Story._advisory_tick)
var in_sight := false  # a Laser can see this spot: only staying low keeps you alive
var seen_by := -1
var charge := 0.0  # 0..1 how close the Laser that sees you is to firing
var _charge_t := 0.0
var _lost_t := 0.0  # s since a Laser-class last had you (GRACE)
var _charging := false
var tell: LaserTell  # the charge-up tell: its eyes, a ground ring, a glint (scripts/laser_tell.gd; was one big red glow)
var _shot_id := -1  # the Laser-class that fired on you, its id (the tell held at full while the beam goes)
var _shot_at := 0.0
var _firing := false
var _log := OS.get_cmdline_user_args().has("--prof")
var now := 0.0  # seconds, advanced each tick (update_player): the recharge clock
var last_beam_t := -1.0e6  # (now) when any Laser-class beam last went out, at anything (beam())
## The last beam up into the sky at no machine (shells, rockets, bombers), on the recharge clock; every machine
## (beam() draws them all). StorySortie's arty "sl_window": "They're recharging! NOW!" only when the barrage drew
## the fire that has them recharging (the Developer's LASERJAGD notes 2026-10-21 #4: the call came long after the
## barrage, the Laser-class cycling from other shots).
var sky_shot_t := -INF
const SKY_SHOT_AGL := 150.0
var _ready_at := {}  # Laser-class creature id -> the `now` it can fire again (after a shot)
var shots_fired := 0  # (tests, the artillery log) every beam since the start
var _intercept_log := "--interceptlog" in OS.get_cmdline_user_args()
var icpt_why := {}  # (--interceptlog) why the nearest charged Laser-class let a shell by: reason -> count


func _ready() -> void:
	CeilFieldDump.arg()
	_cf_setup()
	_build_cover()
	_solid.any()  # (its index, now and not in the first look)
	if "--cover-test" in OS.get_cmdline_user_args():
		_cover_test()
	if "--blocked-test" in OS.get_cmdline_user_args():
		_blocked_selftest()
	_tun_check()
	_place()
	# The charge-up tell on the Laser-class that has you (and any other irradiating): scripts/laser_tell.gd.
	tell = LaserTell.new()
	add_child(tell)
	_make_refract_pool()


## Operations with several nests of Laser-class: a nest further than CLUSTER_R from the player
## sees the sky as one Laser (a ~200 m cluster several km away has practically the same sight
## lines), so it costs one sight-line trace instead of eight. Nearby, every Laser counts.
var cluster := false
const CLUSTER_R := 3000.0
## Story missions: Laser-class in a formation that is still asleep don't exist yet (the story wakes
## them when it's time), and the story can stretch the charge-up (charge_scale) for a beat.
var ignore_asleep := false
var charge_scale := 1.0
## A story holds the player's warning back a moment (the Laser-class haven't picked them out
## yet): no warning, no charge, while this is set. The wing's scripted shots still go.
var blind := false
var scripted_tell := 0.0  # s left of a story's lock-on (tell): the warning runs whatever the real charge, no real shot at the player meanwhile
var _tell_len := 1.0
## Story missions: when the charge on the player completes, `decoy` (-> a wingman still up in
## the envelope, or null) may take the shot instead, `reprieves` times (scripts/story.gd).
var decoy: Callable
var reprieves := 0
## Far Laser-class (a story's "laser_far", Story Mission 2): a nest tens of kilometres off sees
## the sky over the front only above its own horizon. Beyond far_from metres the firing
## envelope is no longer ENVELOPE_H's curve but the horizon rule: the target must stand at
## least far_elev above the Laser-class's local horizontal, and the curve of the Earth drops
## everything D away by D^2 / 2R below that plane (R = EARTH_R * earth_k: standard refraction
## bends the sight line round the bulge a little, k = 4/3). The bulge in the sight-line trace
## uses the same R. 20 km off: ~24 m of curvature. Defaults: off (every other mission).
var far_from := INF
var far_elev := 0.0
var earth_k := 1.0


func _place() -> void:
	if lore:
		max_range = RANGE  # (THE LORE RULES: over whatever a story set; see the top)
		earth_k = LORE_EARTH_K
		far_from = INF
	if _tun != null:
		_tun.place()
		return
	sites.clear()
	_who.clear()
	_who_id.resize(0)
	_site_conf.resize(0)
	_site_ready.resize(0)
	var me = Game.player if cluster and is_instance_valid(Game.player) else null
	var far_seen := _far_seen
	far_seen.clear()
	var any := false
	var sw: Swarm = Game.swarm
	# (perf 2026-12-24, hundreds of Laser-class: the store's arrays held for the walk, which writes none of them, and what a
	# whole formation shares worked out once for its run of them in the list; the same sites in the same order)
	var alive := sw._alive
	var blob_of := sw._bl
	var det := sw._det
	var at := sw._pos
	var off := sw._off
	var stuns := not sw._blade_stuns.is_empty()
	var sea := SeawallSite.current != null
	var lbi := -1
	var bp := Vector3.ZERO
	var out := false  # (asleep, in a story: not there yet)
	var far := false  # (its nest is one site)
	var conf := 0
	var held := false  # (GROUP_GAP: another of its group has just fired)
	for c in sw.lasers:
		var id: int = c["id"]
		if alive[id] == 0:
			continue
		any = true  # (asleep or recharging, a live Laser-class keeps the ops ceiling standing)
		var bi: int = blob_of[id]
		if bi != lbi:
			lbi = bi
			var b: Dictionary = sw.blobs[bi]
			bp = b["pos"]
			out = ignore_asleep and b.get("asleep", false)
			far = me != null and Vector2(me.pos.x - bp.x, me.pos.z - bp.z).length() > CLUSTER_R + float(b["rx"])
			conf = 1 if blob_confirmed(bi) else 0
			held = GROUP_GAP > 0.0 and now < float(_gap_until.get(bi, -1.0))
		if out:
			continue
		# Recharging after a shot: it still sees (its sight line counts in the ceiling), it can't fire (_site_ready 0;
		# the Developer 2026-11-18: the ceiling jumped up to the ops ceiling while two stood 200 m off, recharging).
		var fi := int(far_seen.get(bi, -1)) if far else -1
		if fi >= 0 and _site_ready[fi] == 1:
			continue  # (its nest's charged one is found)
		var rdy := now >= float(_ready_at.get(id, -1.0)) and not held and not (stuns and sw.blade_stunned(id))
		var w: Vector3 = at[id] if det[id] != 0 else bp + off[id]  # (_where)
		if sea and Terrain.water_depth(w.x, w.z) > 0.2:
			continue  # (the Developer's playtest 2026-11-09: "laser class hsoudlnt fire until out of the water")
		if far:
			# (a far nest is one site: its first charged one stands for it, or the first at all while every one recharges)
			if fi >= 0:
				if rdy:
					sites[fi] = Vector3(w.x, Terrain.base_height(w.x, w.z) + EYE, w.z)
					_who[fi] = c
					_who_id[fi] = id
					_site_ready[fi] = 1
				continue
			far_seen[bi] = sites.size()
		sites.append(Vector3(w.x, Terrain.base_height(w.x, w.z) + EYE, w.z))
		_who.append(c)
		_who_id.append(id)
		_site_conf.append(conf)
		_site_ready.append(1 if rdy else 0)
	# (a charge or a recharge changes the BURN ceiling only: the tracks resample; the displayed one is the same either way)
	var sig := ((sites.size() * 31 + hash(_who_id)) * 31 + hash(_site_conf)) * 31 + hash(_site_ready)
	ops_on = any and not ops_held
	_sites_sig = sig * 7 + roundi(ops_ceiling) + (1 if ops_on else 0)
	_sites_pk = PackedVector3Array(sites)  # (the native sight's copy)


var _far_seen := {}
var _sites_sig := 0


## Is swarm blob `bi`'s Laser-class group confirmed (reported, spotted, or it fired)? A formation
## marked "unreported" (a surprise group) is not reported by command: only spotting or a beam gives it away.
func blob_confirmed(bi: int) -> bool:
	if _confirmed.has(bi):
		return true
	return confirm_all and not bool(Game.swarm.blobs[bi].get("unreported", false))


func site_confirmed(i: int) -> bool:
	return i >= 0 and i < _site_conf.size() and _site_conf[i] == 1


## Site i is charged: it can fire (a recharging one still counts in the ceiling, see RECHARGE).
func site_ready(i: int) -> bool:
	return i >= 0 and i < _site_ready.size() and _site_ready[i] == 1


## A beam at one of our machines (the player, a wingman) gives its group away. (A shell burned out of
## the sky far off doesn't confirm it for the ceiling; with reveal_on_fire it's on the HUD all the same.)
func _confirm_site(i: int) -> void:
	if i >= 0 and i < _who.size() and _who_id[i] < TUN_ID:
		confirm_blob(int(Game.swarm._bl[_who_id[i]]), "fired")
		reveal_blob(int(Game.swarm._bl[_who_id[i]]), "fired")


## Is swarm blob `bi`'s Laser-class group on the HUD? Reveal on fire: once it has fired (or is in plain sight);
## otherwise once it's confirmed (reported, spotted or fired).
func blob_shown(bi: int) -> bool:
	if reveal_on_fire:
		return _revealed.has(bi)
	return blob_confirmed(bi)


func site_shown(i: int) -> bool:
	if i >= 0 and i < _who_id.size() and _who_id[i] >= TUN_ID:
		return bool(_who[i].get("shown", false))  # (underground: once one has had this machine's pilot in sight, or fired)
	if not reveal_on_fire:
		return site_confirmed(i)
	return i >= 0 and i < _who_id.size() and _revealed.has(int(Game.swarm._bl[_who_id[i]]))


func blob_revealed(bi: int) -> bool:
	return _revealed.has(bi)


## A group gives itself away (reveal on fire). The host's (or solo) word; a client's own beams don't count, it
## hears the host's (`from_host`), so every machine marks the same groups and the same waypoint.
func reveal_blob(bi: int, how: String, from_host := false) -> void:
	if not reveal_on_fire or bi < 0 or bi >= Game.swarm.blobs.size():
		return
	if how == "fired" and not _fired_at.has(bi):
		_fired_at[bi] = now  # (the REVEAL AUDIT's own record: when the group first fired, on this machine)
	if _revealed.has(bi):
		return
	if not from_host and Net.online() and not Net.is_host():
		return
	_revealed[bi] = how
	LogBatch.out("LASERREVEAL %.1f group (blob %d) revealed: %s (%d revealed)" % [now, bi, how, _revealed.size()])  # (rare: one line a group)
	if not from_host and Net.online():
		Net.send_sortie_ev("lreveal", {"b": bi, "h": how})
	revealed.emit(bi, how)


## THE REVEAL AUDIT (every run with reveal on fire; REVEAL AUDIT PASS / FAIL at the end, Story._exit_tree): sampled
## twice a second, no living Laser-class group is on the HUD (blob_shown: the radar, the tactical map, the priority
## diamond and the designator all ask it) before it has fired, unless a pilot came within REVEAL_CONTACT_R of it; and
## at least one group was held off the HUD while it hadn't fired.
var _fired_at := {}  # blob -> `now` it first fired
var _ra := {"samples": 0, "hidden": 0, "early": 0, "early_at": ""}


func _reveal_audit_tick() -> void:
	var seen := {}
	var sw: Swarm = Game.swarm
	for c in sw.lasers:
		var id: int = c["id"]
		if sw._alive[id] == 0:
			continue
		var bi: int = sw._bl[id]
		if seen.has(bi) or Game.swarm.blobs[bi].get("asleep", false):
			continue
		seen[bi] = true
		_ra["samples"] = int(_ra["samples"]) + 1
		if not blob_shown(bi):
			_ra["hidden"] = int(_ra["hidden"]) + 1
		elif not _fired_at.has(bi) and not (String(_revealed.get(bi, "")) in ["contact", "satellite"]):  # (THE SATELLITE FIX: shown by the fix, LASERJAGD - ANIME)
			_ra["early"] = int(_ra["early"]) + 1
			if String(_ra["early_at"]) == "":
				_ra["early_at"] = "blob %d at %.1f s" % [bi, now]


func reveal_report() -> String:
	if not reveal_on_fire:
		return ""
	var nf := 0
	var parts: Array = []
	for bi in _revealed:
		if String(_revealed[bi]) == "fired":
			nf += 1
		parts.append("blob %d %s%s" % [bi, _revealed[bi], (" (fired at %.0f s)" % float(_fired_at[bi])) if _fired_at.has(bi) else ""])
	# (PASS: never shown before it fired, and the gate held one back at least. Revealed by its own fire, not only by
	# contact, isn't required here: under the AL clouds a group may never fire before the flight is on it; the QA job
	# lj_reveal_on_fire asks for a "fired" reveal itself.)
	var ok: bool = int(_ra["early"]) == 0 and int(_ra["hidden"]) > 0
	return "REVEAL AUDIT %s: %d groups revealed (%d by their own fire): %s; %d samples, %d with a group held off the HUD (not fired yet), %d shown before firing%s" % [
		"PASS" if ok else "FAIL", _revealed.size(), nf, ", ".join(parts) if not parts.is_empty() else "none", int(_ra["samples"]), int(_ra["hidden"]), int(_ra["early"]),
		(" (first: %s)" % _ra["early_at"]) if String(_ra["early_at"]) != "" else ""]


## (2 Hz, reveal on fire) A pilot of ours within REVEAL_CONTACT_R of a living Laser-class: its group is in plain sight.
func _contact_tick(eyes: Array[Vector3]) -> void:
	var sw: Swarm = Game.swarm
	for c in sw.lasers:
		var id: int = c["id"]
		if sw._alive[id] == 0:
			continue
		var bi: int = sw._bl[id]
		if _revealed.has(bi) or sw.blobs[bi].get("asleep", false):
			continue
		var w3: Vector3 = _where(sw, id)
		for e in eyes:
			if Vector2(e.x - w3.x, e.z - w3.z).length_squared() < REVEAL_CONTACT_R * REVEAL_CONTACT_R:
				reveal_blob(bi, "contact")
				break


## A group confirmed (its Laser-class seen, or one of them fired): from now on it shapes the displayed
## ceiling (and burns under the ops ceiling). `confirmed` tells main.gd (the radio, the HUD).
func confirm_blob(bi: int, how: String) -> void:
	if bi < 0 or bi >= Game.swarm.blobs.size() or blob_confirmed(bi):
		return
	_confirmed[bi] = how
	LogBatch.out("LASERCONFIRM %.1f group (blob %d) confirmed: %s" % [now, bi, how])  # (rare: one line a group)
	confirmed.emit(bi, how)


## (2 Hz) An unconfirmed group with a Laser-class within SPOT_R of any of ours (the player, the wing,
## the other players): spotted.
var _spot_t := 0.0


func _spot_tick(dt: float) -> void:
	_spot_t -= dt
	if _spot_t > 0.0:
		return
	_spot_t = 0.5
	var eyes: Array[Vector3] = []
	if reveal_on_fire and _revealed.size() < Game.swarm.blobs.size():
		var ce: Array[Vector3] = []
		if is_instance_valid(Game.player) and Game.player.alive:
			ce.append(Game.player.pos)
		for w in Game.wing:
			if is_instance_valid(w) and w.alive:
				ce.append(w.pos)
		for r in remote_eyes:
			ce.append(r)
		_contact_tick(ce)
	if reveal_on_fire:
		_reveal_audit_tick()
	var sw: Swarm = Game.swarm
	for c in sw.lasers:
		var id: int = c["id"]
		if sw._alive[id] == 0:
			continue
		var bi: int = sw._bl[id]
		if blob_confirmed(bi) or sw.blobs[bi].get("asleep", false):
			continue
		if eyes.is_empty():
			if is_instance_valid(Game.player) and Game.player.alive:
				eyes.append(Game.player.pos)
			for w in Game.wing:
				if is_instance_valid(w) and w.alive:
					eyes.append(w.pos)
			for r in remote_eyes:
				eyes.append(r)
			if eyes.is_empty():
				return
		var w3: Vector3 = _where(sw, id)
		for e in eyes:
			if Vector2(e.x - w3.x, e.z - w3.z).length_squared() < SPOT_R * SPOT_R:
				confirm_blob(bi, "spotted")
				break


var remote_eyes: Array[Vector3] = []  # (main.gd, each tick) the other players' machines: they spot too


## Highest point at (x, z) that group `i` cannot see (world height of the mech's top): its real
## sight line, confirmed or not (see the top: _ceiling makes the displayed and burn ceilings of it).
## `coarse` > 1 traces that many times fewer samples (scripts/ceiling_holo.gd's picture of the
## ceiling round the player; pinned to the exact figure at the player).
func site_ceiling(i: int, x: float, z: float, coarse := 1.0) -> float:
	return ceiling_from(sites[i], x, z, coarse)


## The same from any Laser-class eye L (one not in `sites`: a shell intercept from a far nest's
## individual Laser-class). The hot loop of the Laser-class: the heightmap lookup is
## Terrain.base_height inlined. Continuous in (x, z) by construction (see TRACE_N): the samples sit
## at fixed fractions of the line, so they slide with you instead of appearing and vanishing (the
## old trace re-cut its samples whenever the distance crossed a step: the ceiling jittered with
## your own motion, and jumped at 6 and 15 km where its step changed).
func ceiling_from(L: Vector3, x: float, z: float, coarse := 1.0, chaff := true) -> float:
	if _tun != null:
		return INF  # (underground there's no height over which it sees you: its line does or doesn't, LaserTunnels)
	if not _ls_tried:
		_ls_start()
	if _ls != null:
		var hts := _ls_hts()
		if hts.size() >= Terrain.N * Terrain.N:
			var r: float = _ls.ceil_one(L, x, z, coarse, hts, _ls_env_now())
			if _ls_par:
				_ls_cmp(r, _ceiling_from_gd(L, x, z, coarse, false), L, x, z)
			if chaff and CHAFF_LIFTS and r != INF and Game.chaff and Game.chaff.blocks(L, Vector3(x, 0.0, z)):
				return INF  # (the chaff, as below: a pure query, after the range test)
			return r
	return _ceiling_from_gd(L, x, z, coarse, chaff)


## THE NATIVE SIGHT (perf 2026-11-05, docs/perf_audit.md "The Laser-class's sight in C++"): ceiling_from's trace (the
## sight line's samples over the heightmap and the woods, the envelope, the range fade) and near_d in C++ (LaserSight,
## native/swarm/src/laser_sight.cpp, the swarm's GDExtension). The chaff, which ceiling is which, the confirmed groups,
## the floor, the masks and the firing stay here. On with the native swarm (Swarm.swarm_mode() "cpp", the default) and the
## dll loaded; --swarm=gd or --laser-sight=gd: the GDScript's (_ceiling_from_gd, the old body). --laser-sight-parity: every
## call runs both and compares the answers exactly (LASER SIGHT PARITY at exit).
var _ls = null
var _ls_tried := false
var _ls_par := false
var _ls_env := PackedFloat64Array([0.0, 0.0, 0.0, 0.0, 0.0, 0.0])
var _sites_pk := PackedVector3Array()  # (sites, packed: rebuilt with them in _place)
static var _ls_pn := [0, 0, 0]  # calls compared, values compared, different
static var _ls_pfirst := ""


func _ls_start() -> void:
	_ls_tried = true
	var args := OS.get_cmdline_user_args()
	_ls_par = "--laser-sight-parity" in args
	if Swarm.swarm_mode() != "cpp" or "--laser-sight=gd" in args:
		LogBatch.out("LASER SIGHT: GDScript (--swarm=gd / --laser-sight=gd)")
		_ls_par = false
		return
	if not ClassDB.class_exists("LaserSight"):
		LogBatch.out("LASER SIGHT: GDScript (the native swarm dll has no LaserSight: tools/build_native.sh)")
		_ls_par = false
		return
	var core = ClassDB.instantiate("LaserSight")
	if not core.bind({"TRACE_N": TRACE_N, "TRACE_BUNCH": TRACE_BUNCH, "NEAR_EYE": NEAR_EYE, "NEAR_TGT": NEAR_TGT, "EARTH_R": EARTH_R,
			"ENVELOPE_H": LORE_ENV_H if lore or NO_ENVELOPE else ENVELOPE_H, "ENVELOPE_L": ENVELOPE_L, "ENV_NEAR_K": 1.0 if lore or NO_ENVELOPE else ENV_NEAR_K, "ENV_SQ_FROM": ENV_SQ_FROM, "ENV_SQ_TO": ENV_SQ_TO, "RANGE_FADE": RANGE_FADE, "RANGE_FADE_H": RANGE_FADE_H, "NEAR_EDGE": NEAR_EDGE,
			"T_N": Terrain.N, "T_HALF": Terrain.HALF, "T_CELL": Terrain.CELL}):
		LogBatch.out("LASER SIGHT: GDScript (LaserSight.bind failed)")
		_ls_par = false
		return
	_ls = core
	LogBatch.out("LASER SIGHT: native%s" % (" (the parity test: both run, compared)" if _ls_par else ""))


## The height field the sight lines trace (the ground and the woods on it: COVER), as ceiling_from picks it.
func _ls_hts() -> PackedFloat32Array:
	if SEES_THROUGH:
		if _deep.size() != Terrain.heights.size():
			_deep.resize(Terrain.heights.size())
			_deep.fill(-1.0e5)
		return _deep
	return _cover if _cover.size() == Terrain.heights.size() else Terrain.heights


var _deep := PackedFloat32Array()  # (SEES_THROUGH: the field with nothing on it)


## The numbers that shape a ceiling, as they are now (any of them can change mid-mission: a story's far rule, the near field).
func _ls_env_now() -> PackedFloat64Array:
	_ls_env[0] = max_range
	_ls_env[1] = earth_k
	_ls_env[2] = INF if NO_ENVELOPE else far_from
	_ls_env[3] = far_elev
	_ls_env[4] = 0.0 if NO_ENVELOPE else near_skim_r
	_ls_env[5] = 0.0 if NO_ENVELOPE else POINT_BLANK_R
	return _ls_env


## Every site's ceiling_from(sites[i], x, z) at once (the chaff applied as ceiling_from applies it); empty: the native
## sight is off (the caller traces site by site).
func _ls_ceils(x: float, z: float) -> PackedFloat64Array:
	if not _ls_tried:
		_ls_start()
	if _ls == null:
		return PackedFloat64Array()
	var hts := _ls_hts()
	if hts.size() < Terrain.N * Terrain.N:
		return PackedFloat64Array()
	if _sites_pk.size() != sites.size():
		_sites_pk = PackedVector3Array(sites)
	var cs: PackedFloat64Array = _ls.ceil_all(_sites_pk, x, z, 1.0, hts, _ls_env_now())
	if _ls_par:
		for i in sites.size():
			_ls_cmp(cs[i], _ceiling_from_gd(sites[i], x, z, 1.0, false), sites[i], x, z)
	if Game.chaff and CHAFF_LIFTS:
		for i in sites.size():
			if cs[i] != INF and Game.chaff.blocks(sites[i], Vector3(x, 0.0, z)):
				cs[i] = INF
	return cs


func _ls_cmp(got: float, want: float, L: Vector3, x: float, z: float) -> void:
	_ls_pn[0] += 1
	_ls_pn[1] += 1
	if not is_same(got, want):
		_ls_pn[2] += 1
		if _ls_pfirst == "":
			_ls_pfirst = "eye %s at (%s, %s): GDScript %s, native %s" % [var_to_str(L), var_to_str(x), var_to_str(z), var_to_str(want), var_to_str(got)]


func _ls_near_cmp(got: float, want: float, x: float, z: float) -> void:
	_ls_pn[1] += 1
	if not is_same(got, want):
		_ls_pn[2] += 1
		if _ls_pfirst == "":
			_ls_pfirst = "near_d at (%s, %s): GDScript %s, native %s" % [var_to_str(x), var_to_str(z), var_to_str(want), var_to_str(got)]


static func ls_parity_line() -> String:
	if _ls_pn[1] == 0:
		return ""
	return "LASER SIGHT PARITY %s: %d sight traces compared, %d values (with near_d), %d different%s" % [
		"PASS" if _ls_pn[2] == 0 else "FAIL", _ls_pn[0], _ls_pn[1], _ls_pn[2], ("; first: " + _ls_pfirst) if _ls_pfirst != "" else ""]


func _exit_tree() -> void:
	if _ic_par:
		LogBatch.out("INTERCEPT PARITY %s: %d picks compared (%d of them a hit), %d different" % ["PASS" if ic_cmp[2] == 0 and ic_cmp[0] > 0 else "FAIL", ic_cmp[0], ic_cmp[1], ic_cmp[2]])
	if _ls_par:
		var line := ls_parity_line()
		LogBatch.out(line if line != "" else "LASER SIGHT PARITY FAIL: nothing compared (the native sight never ran)")


## ceiling_from's GDScript body (the fallback, and the parity test's reference).
func _ceiling_from_gd(L: Vector3, x: float, z: float, coarse := 1.0, chaff := true, envelope_on := true) -> float:
	var lx := L.x
	var lz := L.z
	var ly := L.y
	var dx := x - lx
	var dz := z - lz
	var D := sqrt(dx * dx + dz * dz)
	if D > max_range:
		return INF
	if chaff and CHAFF_LIFTS and Game.chaff and Game.chaff.blocks(L, Vector3(x, 0.0, z)):
		return INF  # the beam would diffuse in the chaff cloud (it still fires, refracted: _chaff_shooter)
	var n := maxi(int(TRACE_N / coarse), 16)
	var nf := float(n)
	var best := -INF
	var bulge_k := D * D / (2.0 * EARTH_R * earth_k)
	var hts := _ls_hts()  # (the ground and the woods on it: COVER)
	var gn: int = Terrain.N
	var half: float = Terrain.HALF
	var cell: float = Terrain.CELL
	var top_i := gn - 1.001
	var bunch := TRACE_BUNCH / TAU
	for k in range(1, n):
		var u := float(k) / nf
		var t := u - bunch * sin(TAU * u)  # (denser toward both ends)
		var s := t * D
		# The eye's own ground and the target's own spot count in gradually.
		var r := minf((s - NEAR_EYE) / NEAR_EYE, (D - s - NEAR_TGT) / NEAR_TGT)
		if r <= 0.0:
			continue
		var px := lx + dx * t
		var pz := lz + dz * t
		var fx := clampf((px + half) / cell, 0.0, top_i)
		var fz := clampf((pz + half) / cell, 0.0, top_i)
		var ix := int(fx)
		var jz := int(fz)
		var tx := fx - ix
		var j := jz * gn + ix
		var h := lerpf(lerpf(hts[j], hts[j + 1], tx), lerpf(hts[j + gn], hts[j + gn + 1], tx), fz - jz) + t * (1.0 - t) * bulge_k
		if r < 1.0:
			h -= (1.0 - r) * 30.0
		var v := (h - ly) / t
		if v > best:
			best = v
	if not envelope_on:
		return ly + best + RANGE_FADE_H * smoothstep(max_range - RANGE_FADE, max_range, D)  # (ORD_ENV false)
	var env := envelope(D)
	if near_skim_r > 0.0 and not NO_ENVELOPE:
		env *= smoothstep(near_skim_r - NEAR_EDGE, near_skim_r, D)  # (THE NEAR FIELD: no envelope close in)
	if POINT_BLANK_R > 0.0 and not NO_ENVELOPE:
		env *= smoothstep(POINT_BLANK_R, POINT_BLANK_R + POINT_BLANK_EDGE, D)  # (POINT BLANK: no firing angle)
	return maxf(ly + best, ly + env) + RANGE_FADE_H * smoothstep(max_range - RANGE_FADE, max_range, D)


## --- COVER: the woods (the Developer's playtest 2026-10-24 #1, "the laser ceiling basically went to nothing despite
## there being tons of trees and other BETA around") ---
## The sight-line trace read the bare heightmap: a wood between a Laser-class and you was no cover at all. Now it reads
## _cover, the heightmap with the canopy on it: built once at load from the zone's standing trees (Props.tree_solids:
## world data, the same on every machine; the front's burnt trunks and stumps, poles and buildings aren't canopy) on a
## COVER_CELL grid: a cell with COVER_FULL or more standing trees is a wood (its trees' mean height x COVER_K over the
## ground), a thinner one counts in proportion from COVER_MIN, a lone tree or a hedgerow is nothing (a line passes it).
## Each terrain vertex takes the mean of its four cells (the field stays continuous: no step as a line crosses a cell
## edge). Both ceilings (the displayed one, the burn one) and every sight line (the shells, the chaff's) see the same
## woods; the trace costs nothing more (the same one read per sample, from this array instead of Terrain.heights).
## Woods knocked down in a fight still count (the canopy as built). BETA bodies are not in the ceiling (they move: the
## old BETA_WALL creased it): a Laser-class with a body of its own kind in its line holds fire (masked_line, below).
## --cover=off: the bare ground (tests, a before / after).
const COVER_CELL_V := 2  # terrain cells a cover cell is (62.5 m)
const COVER_MIN := 1.5  # standing trees in a cell before it counts at all
const COVER_FULL := 4.0  # ...and a wood from here
static var COVER_K: float = BetaKinds.num("laser.fire.sight.trees", 0.85)  # x the trees' mean height: the canopy's top a sight line has to clear
const COVER_TREE_W := 3.5  # m: a standing tree's collider is at least this wide (a burnt trunk's is 1.8-2.8)
const COVER_TREE_H := 8.0
var _cover := PackedFloat32Array()
var cover_cells := 0  # (logs) cover cells with canopy


func _build_cover() -> void:
	_cover = PackedFloat32Array()
	cover_cells = 0
	var pr = Game.props
	if "--cover=off" in OS.get_cmdline_user_args() or pr == null or not ("tree_solids" in pr) or (pr.tree_solids as Array).is_empty():
		_wall_cover()
		_spire_cover()
		return
	var t0 := Time.get_ticks_usec()
	var gn: int = Terrain.N
	var cn := (gn - 1) / COVER_CELL_V
	var cw: float = Terrain.CELL * COVER_CELL_V
	var half: float = Terrain.HALF
	var cnt := PackedFloat32Array()
	cnt.resize(cn * cn)
	var hsum := PackedFloat32Array()
	hsum.resize(cn * cn)
	var boxes: Array = pr.tree_solids
	var kinds: PackedByteArray = pr.prop_kind
	for id in boxes.size():
		var k := kinds[id]
		if k != 0 and k != 1:
			continue  # (Props.KIND_CONIFER / KIND_LEAFY: trees only)
		var bx: AABB = boxes[id]
		if bx.size.x < COVER_TREE_W or bx.size.y < COVER_TREE_H:
			continue
		var cx := int((bx.position.x + bx.size.x * 0.5 + half) / cw)
		var cz := int((bx.position.z + bx.size.z * 0.5 + half) / cw)
		if cx < 0 or cz < 0 or cx >= cn or cz >= cn:
			continue
		var ci := cz * cn + cx
		cnt[ci] += 1.0
		hsum[ci] += bx.size.y - 0.5
	_cover = Terrain.heights.duplicate()
	for ci in cnt.size():
		var c := cnt[ci]
		if c < COVER_MIN:
			continue
		var v := hsum[ci] / c * COVER_K * clampf((c - COVER_MIN) / (COVER_FULL - COVER_MIN), 0.0, 1.0)
		if v <= 0.0:
			continue
		cover_cells += 1
		var cz := ci / cn
		var cx := ci - cz * cn
		# (its 3 x 3 vertices: the middle one all its own, an edge's middle half (the cell beyond has the other
		# half), a corner a quarter: each vertex the mean of the cover cells round it)
		for dz in COVER_CELL_V + 1:
			for dx in COVER_CELL_V + 1:
				var wz := 1.0 if dz > 0 and dz < COVER_CELL_V else 0.5
				var wx := 1.0 if dx > 0 and dx < COVER_CELL_V else 0.5
				var j := (cz * COVER_CELL_V + dz) * gn + cx * COVER_CELL_V + dx
				_cover[j] += v * wz * wx
	LogBatch.out("LASERCOVER the woods on the sight lines: %d of %d cells (%.1f m) with canopy, built in %.0f ms" % [cover_cells, cn * cn, cw, (Time.get_ticks_usec() - t0) / 1000.0])
	_wall_cover()
	_spire_cover()


## THE SEAWALL IN THE SIGHT LINES (2026-11-03: the Laser-class on the beach can't see through 66 m of concrete): every
## standing segment of SeawallSite.current raised in the cover to its walkway (the vertices within its half-width and
## half a cell of its line); a breached one put back to the ground (its "breached" signal), so they see through the hole.
var _wall_j := {}  # segment -> PackedInt32Array of the cover vertices it raised


func _wall_cover() -> void:
	var sw = SeawallSite.current
	if sw == null or sw.seg_a.is_empty():
		return
	if _cover.size() != Terrain.heights.size():
		_cover = Terrain.heights.duplicate()
	var gn: int = Terrain.N
	var cell: float = Terrain.CELL
	var half: float = Terrain.HALF
	var reach: float = sw._hw + cell * 0.5
	var n := 0
	for i in sw.seg_a.size():
		var a: Vector2 = sw.seg_a[i]
		var b: Vector2 = sw.seg_b[i]
		var bb := Rect2(a, Vector2.ZERO).expand(b).grow(reach)
		var js := PackedInt32Array()
		for gz in range(maxi(int((bb.position.y + half) / cell), 0), mini(int((bb.end.y + half) / cell) + 1, gn - 1) + 1):
			for gx in range(maxi(int((bb.position.x + half) / cell), 0), mini(int((bb.end.x + half) / cell) + 1, gn - 1) + 1):
				var p := Vector2(-half + gx * cell, -half + gz * cell)
				var ab := b - a
				var t := clampf((p - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
				if p.distance_to(a + ab * t) <= reach:
					var j := gz * gn + gx
					if _cover[j] < sw._top:
						_cover[j] = sw._top
						n += 1
					js.append(j)  # (its neighbours' too: a breach is open to its edges, and what still stands there is LaserSolid's)
		_wall_j[i] = js
		if sw.seg_broken[i] != 0:
			_wall_open(i)
	if not sw.breached.is_connected(_on_wall_breached):
		sw.breached.connect(_on_wall_breached)
	LogBatch.out("LASERCOVER the seawall in the sight lines: %d segments, %d vertices raised to %.0f m" % [sw.seg_a.size(), n, sw._top])


## A HIVE'S SPIRE IN THE SIGHT LINES (the Developer 2026-12-24: "hive spires ... LOS blocking"): the terrain's vertices under it raised
## in the cover to where it's solid (HiveSpireShape.column). The ground's own core stands 100-450 m inside its faces: a Laser-class saw,
## and shot, through the rock round it. The ceiling, its warning and the shot all read the cover, the native sight too.
func _spire_cover() -> void:
	var sp := HiveSpireShape.current
	if sp == null:
		return
	var t0 := Time.get_ticks_usec()
	if _cover.size() != Terrain.heights.size():
		_cover = Terrain.heights.duplicate()
	var gn: int = Terrain.N
	var cell: float = Terrain.CELL
	var half: float = Terrain.HALF
	var n := 0
	for gz in range(maxi(ceili((sp.c.z - sp.reach + half) / cell), 0), mini(floori((sp.c.z + sp.reach + half) / cell), gn - 1) + 1):
		for gx in range(maxi(ceili((sp.c.x - sp.reach + half) / cell), 0), mini(floori((sp.c.x + sp.reach + half) / cell), gn - 1) + 1):
			var j := gz * gn + gx
			var y := sp.column(-half + gx * cell, -half + gz * cell, Terrain.heights[j])
			if y > _cover[j]:
				_cover[j] = y
				n += 1
	LogBatch.out("LASERCOVER the hive's spire in the sight lines: %d vertices raised, in %.0f ms" % [n, (Time.get_ticks_usec() - t0) / 1000.0])


func _on_wall_breached(i: int, _at: Vector3) -> void:
	_wall_open(i)


func _wall_open(i: int) -> void:
	for j in _wall_j.get(i, PackedInt32Array()):
		_cover[j] = Terrain.heights[j]


## (tests: --cover-test) COVERTEST: at up to 40 woods across the zone, a Laser-class eye 1.2 km off on the open side and a
## target 250 m beyond the wood: its ceiling with the canopy against the bare ground (the wood must lift it), and the
## trace's cost both ways (the woods must cost nothing: the same reads).
func _cover_test() -> void:
	if _cover.is_empty():
		LogBatch.out("COVERTEST FAIL: no woods were built (no trees in this zone?)")
		return
	var gn: int = Terrain.N
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var lifted := 0
	var tried := 0
	var gain := 0.0
	var us_c := 0
	var us_b := 0
	var keep := _cover
	var k := 0
	while tried < 40 and k < 200000:
		k += 1
		var j := rng.randi_range(gn + 1, gn * (gn - 1) - 2)
		if _cover[j] - Terrain.heights[j] < 8.0:
			continue
		var x: float = -Terrain.HALF + (j % gn) * Terrain.CELL
		var z: float = -Terrain.HALF + (j / gn) * Terrain.CELL
		var a := rng.randf() * TAU
		var dir := Vector3(cos(a), 0, sin(a))
		var eye := Vector3(x, 0, z) - dir * 1200.0
		eye.y = Terrain.base_height(eye.x, eye.z) + EYE
		var tgt := Vector3(x, 0, z) + dir * 250.0
		if not Terrain.in_bounds(eye.x, eye.z) or not Terrain.in_bounds(tgt.x, tgt.z):
			continue
		tried += 1
		var with_c := 0.0
		var bare := 0.0
		for rep in 4:  # (alternating, each timed: neither pays the other's first look)
			var t0 := Time.get_ticks_usec()
			if rep % 2 == 0:
				with_c = ceiling_from(eye, tgt.x, tgt.z, 1.0, false)
				us_c += Time.get_ticks_usec() - t0
			else:
				_cover = PackedFloat32Array()
				t0 = Time.get_ticks_usec()
				bare = ceiling_from(eye, tgt.x, tgt.z, 1.0, false)
				us_b += Time.get_ticks_usec() - t0
				_cover = keep
		if with_c > bare + 1.0:
			lifted += 1
			gain += with_c - bare
	us_c /= 2
	us_b /= 2
	var ok := tried >= 10 and lifted >= tried / 4 and us_c <= us_b * 1.3 + 40 * tried
	LogBatch.out("COVERTEST %s: %d woods tried, the ceiling behind %d of them lifted (by %.0f m on average); a trace %.1f us with the woods, %.1f us bare" % [
		"PASS" if ok else "FAIL", tried, lifted, gain / maxf(lifted, 1), us_c / maxf(tried, 1.0), us_b / maxf(tried, 1.0)])


## The firing envelope's floor: how far over a Laser-class's eye a target D m away must be before it
## fires (ENVELOPE_H's curve), easing (far_from x 0.6 .. 1.4) into the far horizon rule where a
## mission has one: the old switch at far_from dropped the ceiling ~130 m in one step on a ring 8 km out.
func envelope(D: float) -> float:
	var e := LORE_ENV_H * (1.0 - exp(-D / ENVELOPE_L)) if lore or NO_ENVELOPE else curve(D)
	if is_inf(far_from) or NO_ENVELOPE:
		return e
	var hor := D * tan(far_elev) + D * D / (2.0 * EARTH_R * earth_k)
	return lerpf(e, hor, smoothstep(far_from * 0.6, far_from * 1.4, D))


## The firing envelope's curve at D (THE SQUEEZE in it), with no far rule: the old rules' (lore_graphic draws it too).
static func curve(D: float) -> float:
	return ENVELOPE_H * (1.0 - exp(-D / ENVELOPE_L)) * lerpf(ENV_NEAR_K, 1.0, smoothstep(ENV_SQ_FROM, ENV_SQ_TO, D))


## The soft minimum of a and b (SMOOTH_K wide): never above either, no crease where they cross.
static func smin(a: float, b: float, k := SMOOTH_K) -> float:
	if is_inf(b):
		return a
	if is_inf(a):
		return b
	var h := maxf(k - absf(a - b), 0.0) / k
	return minf(a, b) - h * h * k * 0.25


## Feet this close to the ground are never a target (FLOOR), nor a machine whose top is within
## CEIL_FLOOR of it: the floor of both ceilings, metres over the ground, for a machine `top` tall.
static func floor_feet(top: float) -> float:
	if lore:
		return -1.0  # (THE LORE RULES: on its feet it's a target too)
	return maxf(FLOOR, CEIL_FLOOR - top)


## THE NEAR FIELD: the distance (flat) from (x, z) to the nearest living Laser-class's site (INF: none).
func near_d(x: float, z: float) -> float:
	if not _ls_tried:
		_ls_start()
	if _ls != null:
		if _sites_pk.size() != sites.size():
			_sites_pk = PackedVector3Array(sites)
		var r: float = _ls.near_d(_sites_pk, x, z)
		if _ls_par:
			_ls_near_cmp(r, _near_d_gd(x, z), x, z)
		return r
	return _near_d_gd(x, z)


func _near_d_gd(x: float, z: float) -> float:
	var d2 := INF
	for s in sites:
		d2 = minf(d2, (s.x - x) * (s.x - x) + (s.z - z) * (s.z - z))
	return sqrt(d2)


## THE NEAR FIELD is on and (x, z) is inside it (within near_skim_r of a living Laser-class): the approach is on the
## legs or skimming, so standing in a herd here is the doctrine, not a mistake (the audits, the AI's grind).
func in_near(x: float, z: float) -> bool:
	return near_skim_r > 0.0 and not sites.is_empty() and near_d(x, z) < near_skim_r


## The floor at (x, z): floor_feet, or under THE NEAR FIELD lower round a living Laser-class (skim_feet inside
## near_skim_r, -1 inside near_kill_r: the feet on the ground are a target).
func floor_at(x: float, z: float, top: float) -> float:
	var base := floor_feet(top)
	if sites.is_empty() or _tun != null:
		return base
	var d := near_d(x, z)
	if POINT_BLANK_R > 0.0:
		base = lerpf(-1.0, base, smoothstep(POINT_BLANK_R, POINT_BLANK_R + POINT_BLANK_EDGE, d))  # (POINT BLANK: no floor)
	if near_skim_r <= 0.0 or d >= near_skim_r:
		return base
	var skim := lerpf(near_skim_feet, base, smoothstep(near_skim_r - NEAR_EDGE, near_skim_r, d))
	return lerpf(-1.0, skim, smoothstep(near_kill_r, near_kill_r + NEAR_KILL_EDGE, d))


var _cw := -1  # the site behind the last _ceiling() call's BURN ceiling
var _cs := INF  # ... its DISPLAYED ceiling (world height of the machine's top)
var _csw := -1  # ... the confirmed site behind the displayed one (-1: the ops ceiling governs there)


## Both ceilings at (x, z) (world heights of the machine's top), one trace per site: returns the
## burn ceiling (its site in _cw); the displayed one is left in _cs (its confirmed site in _csw).
func _ceiling(x: float, z: float) -> float:
	_cw = -1
	_csw = -1
	_cs = INF
	if _tun != null:
		return INF
	# (THE NEW STRAINS: a confirmed Heavy Laser-class's deck where it can see: the displayed ceiling, the one the AI
	# wing keeps under, comes down to it there; its own burn rule is its own, scripts/heavy_laser.gd)
	var hc := HeavyLaser.deck_cap(x, z) if not HeavyLaser.all.is_empty() else INF
	if not ops_on:
		_cs = hc
		return INF
	var opsw := Terrain.height(x, z) + ops_ceiling
	var hc0 := Hitch.ts()
	var b := INF
	var cmin := INF
	var cs := _ls_ceils(x, z)  # (the native sight: every site's at once; empty: one by one here)
	var nat := cs.size() == sites.size() and not sites.is_empty()
	for i in sites.size():
		var s: float = cs[i] if nat else site_ceiling(i, x, z)
		# (the displayed ceiling counts every Laser-class that sees, charged or recharging; the burn ceiling only the
		# charged: a recharging one can't fire. The Developer 2026-11-18, see RECHARGE)
		var rdy := _site_ready[i] == 1
		if _site_conf[i] == 1:
			if s < cmin:
				cmin = s
				_csw = i
			if rdy and s < b:
				b = s
				_cw = i
		elif rdy:
			var u := maxf(s, opsw)  # (an unreported group: nothing under the ops ceiling)
			if u < b:
				b = u
				_cw = i
	Hitch.lap_s("ln.ceil", hc0)
	_cs = smin(opsw, cmin)
	if cmin > opsw + SMOOTH_K:
		_csw = -1
	if hc < _cs:
		_cs = hc
		_csw = -1
	return b


## [burn, burn site, displayed, displayed site] at (x, z) (the machine's top, world heights).
func ceiling_at(x: float, z: float) -> Array:
	var c := _ceiling(x, z)
	return [c, _cw, _cs, _csw]


## Height of the mech's highest point above its feet: upright ~16 m, NOE posture ~6 m.
static func body_top(stance: float) -> float:
	return lerpf(16.0, 6.0, stance)


## How high a mech's feet can be at (x, z) under the DISPLAYED ceiling (what the HUD shows and the
## AI wing obeys). Returns [feet, confirmed site (-1: the ops ceiling), in_sight]: in_sight means a
## confirmed group's sight comes down to the floor here (only hugging the ground hides you).
func feet_ceiling(x: float, z: float, top: float, ground := NAN) -> Array:
	var r := feet_both(x, z, top, ground)
	return [r[0], r[1], r[2]]


## The BURN ceiling's feet at (x, z): [feet, site whose sight it is (-1: none)].
func feet_burn(x: float, z: float, top: float, ground := NAN) -> Array:
	var r := feet_both(x, z, top, ground)
	return [r[3], r[4]]


## Both: [displayed feet, its confirmed site, in_sight, burn feet, burn site] (one trace per site).
func feet_both(x: float, z: float, top: float, ground := NAN) -> Array:
	var b := _ceiling(x, z)
	if is_nan(ground):
		ground = Terrain.height(x, z)
	var fl := ground + floor_at(x, z, top)
	var st := sight_top(top)
	var los := _cs - st
	return [maxf(los, fl), _csw, _csw >= 0 and los < fl, maxf(b - st, fl), _cw]


## The same for a machine with its feet at `pos` (`slot` whose), which underground is all that can be asked (LaserTunnels.wing).
func feet_at(pos: Vector3, top: float, slot: int) -> Array:
	return _tun.wing(pos, top, slot) if _tun != null else feet_both(pos.x, pos.z, top)


## Debug: the ceiling (metres above ground, NOE posture) along the highway.
func probe() -> void:
	var line := ""
	var t0 := Time.get_ticks_usec()
	for z in [13500, 10000, 6000, 2000, -2000, -5000, -7000, -8500]:
		var x := Terrain.road_x(z)
		line += "z%d:%d  " % [z, roundi(feet_ceiling(x, z, body_top(1.0))[0] - Terrain.height(x, z))]
	print(line)
	LogBatch.out("cost per ceiling: %.2f ms" % ((Time.get_ticks_usec() - t0) / 8000.0))


## The player's ceiling is sampled PLAYER_HZ times a second and the look-ahead AHEAD_HZ, each
## at where the mech will be by the next sample; in between, the value is interpolated along
## the segment between the last two samples (by where the mech is on it). A new sample is taken
## at once when the Laser-class change (one dies, a nest merges) or the mech leaves the segment.
const PLAYER_HZ := 20.0
const AHEAD_HZ := 10.0
const TRACK_SLACK := 25.0  # metres off the sampled segment before it's resampled now


class Track:
	var ax := 0.0
	var az := 0.0
	var ac := INF
	var aw := -1
	var a_s := INF
	var asw := -1
	var bx := 0.0
	var bz := 0.0
	var bc := INF
	var bw := -1
	var b_s := INF
	var bsw := -1
	var t := 0.0  # seconds until the next sample
	var sig := -1
	var fresh := false
	var who := -1  # the site behind the last value()'s burn ceiling
	var sval := INF  # the last value()'s displayed ceiling
	var swho := -1  # its confirmed site (-1: the ops ceiling)

	func push(x: float, z: float, c: float, w: int, s: float, sw: int) -> void:
		if fresh:
			ax = bx
			az = bz
			ac = bc
			aw = bw
			a_s = b_s
			asw = bsw
		else:
			ax = x
			az = z
			ac = c
			aw = w
			a_s = s
			asw = sw
			fresh = true
		bx = x
		bz = z
		bc = c
		bw = w
		b_s = s
		bsw = sw

	## Squared distance from (x, z) to the segment, and the interpolated value in `value`.
	func off2(x: float, z: float) -> float:
		var sx := bx - ax
		var sz := bz - az
		var l2 := sx * sx + sz * sz
		var k := 1.0 if l2 < 0.01 else clampf(((x - ax) * sx + (z - az) * sz) / l2, 0.0, 1.0)
		var ex := ax + sx * k - x
		var ez := az + sz * k - z
		_k = k
		return ex * ex + ez * ez

	var _k := 1.0

	## The burn ceiling (who: its site); the displayed one in sval (swho).
	func value() -> float:
		who = aw if _k < 0.5 else bw
		swho = asw if _k < 0.5 else bsw
		sval = (a_s if _k < 0.5 else b_s) if is_inf(a_s) or is_inf(b_s) else lerpf(a_s, b_s, _k)
		if is_inf(ac) or is_inf(bc):
			return ac if _k < 0.5 else bc
		return lerpf(ac, bc, _k)


var _track := Track.new()
var _track_ahead := Track.new()
## --lasercheck: also work out the exact ceiling every tick and print how far the interpolated
## one strays (2 s windows): "LASERCHECK ..."
var _check := OS.get_cmdline_user_args().has("--lasercheck")
var _ck := [0, 0.0, 0.0, 0, 0, 0.0]  # ticks, sum |err|, max |err|, seen-state flips, group flips, time


func _check_sample(p: PilotMech, raw: float, who: int, top: float, ground: float, dt: float) -> void:
	var exact := _ceiling(p.pos.x, p.pos.z)
	if is_inf(exact) != is_inf(raw):
		_ck[3] += 1 if (minf(exact, raw) - top - p.pos.y < 0.0) else 0
	elif not is_inf(exact):
		var e := absf(exact - raw)
		_ck[1] += e
		_ck[2] = maxf(_ck[2], e)
		var near := absf(exact - top - p.pos.y) < 60.0  # only where it could matter
		var fl := ground + floor_at(p.pos.x, p.pos.z, top)
		if near and ((maxf(exact - top, fl) - p.pos.y < 0.0) != (maxf(raw - top, fl) - p.pos.y < 0.0)):
			_ck[3] += 1
	if _cw != who and not is_inf(exact):
		_ck[4] += 1
	_ck[0] += 1
	_ck[5] += dt
	if _ck[5] >= 2.0:
		LogBatch.out("LASERCHECK ticks %d  mean|err| %.2f m  max %.2f m  seen flips %d  group flips %d" % [_ck[0], _ck[1] / maxf(_ck[0], 1), _ck[2], _ck[3], _ck[4]])
		_ck = [0, 0.0, 0.0, 0, 0, 0.0]


## The raw ceiling (world height of the mech's top) at (x, z) from a track: resampled at
## `hz` at (x, z) + (vx, vz) / hz, interpolated in between. The group is left in tr.who.
func _tracked(tr: Track, x: float, z: float, vx: float, vz: float, hz: float, dt: float) -> float:
	tr.t -= dt
	var stale := tr.t <= 0.0 or tr.sig != _sites_sig or not tr.fresh
	if not stale and tr.off2(x, z) > TRACK_SLACK * TRACK_SLACK:
		stale = true
	if stale:
		if tr.sig != _sites_sig or not tr.fresh or tr.off2(x, z) > TRACK_SLACK * TRACK_SLACK:
			# Starting over: the value here, now, as the segment's start.
			tr.fresh = false
			tr.push(x, z, _ceiling(x, z), _cw, _cs, _csw)
		tr.sig = _sites_sig
		tr.t = 1.0 / hz
		var nx := x + vx / hz
		var nz := z + vz / hz
		tr.push(nx, nz, _ceiling(nx, nz), _cw, _cs, _csw)
		tr.off2(x, z)
	return tr.value()


## --ceillog: once a second, the player's ceiling and the Laser-class behind it (CEILLOG lines).
var _ceil_log := OS.get_cmdline_user_args().has("--ceillog")
var _ceil_log_t := 0.0


func _print_ceil(p: PilotMech, raw: float, who: int, top: float, ground: float) -> void:
	var s := "CEILLOG t %.0f pos (%.0f, %.0f, %.0f) agl %.1f ground_h %.1f gnd %.1f  ceil_agl %.1f margin %.1f los_agl %.1f  sites %d who %d" % [
		Time.get_ticks_msec() / 1000.0, p.pos.x, p.pos.y, p.pos.z, p.agl, p.ground_h, ground, ceiling - p.ground_h, margin, raw - top - p.ground_h, sites.size(), who]
	if who >= 0 and who < sites.size():
		var L := sites[who]
		s += "  site (%.0f, %.1f, %.0f) D %.0f terr %.1f base %.1f" % [L.x, L.y, L.z, Vector2(L.x - p.pos.x, L.z - p.pos.z).length(), Terrain.height(L.x, L.z), Terrain.base_height(L.x, L.z)]
	print(s)


var _ceil_grid_t := 0.0


## --ceillog, every 30 s: the NOE ceiling (m over the ground, the HUD's figure + the posture) on a
## 13 x 13 grid 250 m apart round the player, and each cell's nearest Laser-class (km).
func _print_grid(p: PilotMech) -> void:
	LogBatch.out("CEILGRID round (%.0f, %.0f), %d sites: ceiling m AGL (NOE) / nearest Laser-class km / ground over its feet m" % [p.pos.x, p.pos.z, sites.size()])
	for j in range(-6, 7):
		var row := ""
		for i in range(-6, 7):
			var x := p.pos.x + i * 250.0
			var z := p.pos.z + j * 250.0
			var g := Terrain.height(x, z)
			var f: Array = feet_ceiling(x, z, body_top(1.0), g)
			var near := INF
			var rel := 0.0
			for s in sites:
				var d := Vector2(s.x - x, s.z - z).length()
				if d < near:
					near = d
					rel = g - (s.y - EYE)
			row += " %4s/%3.1f/%+4d" % ["inf" if is_inf(float(f[0])) else str(roundi(float(f[0]) - g)), near / 1000.0, roundi(rel)]
		LogBatch.out("CEILGRID " + row)


var mute := false  # the BETA lineup (debug scene): the Laser-class stand there, with no ceiling, sight or fire


## UNDER ROCK (the Developer 2026-12-14, the drift's cavern: "I think laser ceiling still shows inside it"): the ceiling is
## worked out from the land's height, the hill's top, so down in the cavern under it the HUD read LASER EXPOSURE and the
## wing called you down. In there no Laser-class sees you: no ceiling, no warning, no charge. ROOF_HOLD s more after
## the last tick inside (against a wall the cavern's grid can miss a tick).
const ROOF_HOLD := 0.3
var _roof_t := 0.0


func _roofed(p: PilotMech, dt: float) -> bool:
	if not DriftCavern.on:
		return false
	_roof_t = ROOF_HOLD if DriftCavern.inside(p.pos) else maxf(_roof_t - dt, 0.0)
	return _roof_t > 0.0


func update_player(p: PilotMech, dt: float) -> void:
	if scripted_tell > 0.0:
		scripted_tell -= dt
		charge = clampf(1.0 - scripted_tell / _tell_len, 0.05, 0.97) if p.alive else 0.0
		return
	now += dt
	if mute:
		return
	_tun_check()
	_mask_budget = MASK_BUDGET
	_solid_left = SOLID_BUDGET
	_solid_on = _tun == null and _solid.any()
	_place()
	_spot_tick(dt)
	if not tech_srcs.is_empty() and TECH_ON and Net.is_host() and _tun == null:
		_tech_tick(dt)
	if Net.online() and Net.is_host():
		if _tun != null:
			_tun.remotes(dt)
		else:
			_remote_busy_tick(dt)  # (the shells are the host's: intercept_shell)
	var top := body_top(p.stance)
	var st := sight_top(top)  # (THE LORE RULES: the torso; else the top)
	var ground := p.ground_h
	var fl := 0.0
	var raw := INF
	var who := -1
	var shown := INF
	var seen_here := false
	var seen_ahead := false
	var roofed := false
	if _tun != null:
		who = _tun.player(p)
		fl = floor_feet(top)
		seen_here = who >= 0
	else:
		# The ground-hug band is measured from the same ground the terrain-follow assist flies over.
		ground = maxf(p.ground_h, p.ground_ahead())
		fl = floor_at(p.pos.x, p.pos.z, top)
		raw = _tracked(_track, p.pos.x, p.pos.z, p.vel.x, p.vel.z, PLAYER_HZ, dt)
		who = _track.who
		shown = _track.sval
		if _check:
			_check_sample(p, raw, who, st, ground, dt)
		# The displayed ceiling (the HUD, the warnings) and the burn ceiling (what fires), see the top.
		var los := shown - st
		ceiling = maxf(los, ground + fl)
		seen_here = _track.swho >= 0 and los < ground + fl
		margin = ceiling - p.pos.y
		burn = maxf(raw - st, ground + fl)
		burn_margin = burn - p.pos.y
		_label_tick(p, shown)
		# Where we'll be shortly, holding this height over the ground: catches cresting a ridge.
		var q := p.pos + Vector3(p.vel.x, 0, p.vel.z) * LOOKAHEAD
		var q_ground := Terrain.height(q.x, q.z)
		_tracked(_track_ahead, q.x, q.z, p.vel.x, p.vel.z, AHEAD_HZ, dt)
		var los_ahead := _track_ahead.sval - st
		seen_ahead = _track_ahead.swho >= 0 and los_ahead < q_ground + fl
		margin_ahead = maxf(los_ahead, q_ground + fl) - (q_ground + p.agl + maxf(p.vel.y, 0.0) * LOOKAHEAD)
		roofed = _roofed(p, dt)
		if roofed or (DriftCavern.on and DriftCavern.floor_at(q.x, q.z, p.pos.y) > -INF):
			margin_ahead = INF  # (in there shortly: under the rock, not over the hill)
			seen_ahead = false
		if roofed:
			ceiling = INF
			margin = INF
			burn = INF
			burn_margin = INF
			seen_here = false
			ceil_src = 0
	if _ceil_log:
		_ceil_log_t -= dt
		if _ceil_log_t <= 0.0:
			_ceil_log_t = 1.0
			_print_ceil(p, raw, who, top, ground)
			_ceil_grid_t -= 1.0
			if _ceil_grid_t <= 0.0:
				_ceil_grid_t = 30.0
				_print_grid(p)
	if CeilFieldDump.on():
		CeilFieldDump.tick(self, p, now)
	if _firing and p.alive and now - _shot_at > BEAM_TIME + FIRE_AFTER and not _dying():
		_survived()
	if not p.alive or _firing or p.phase != "mech" or blind:
		charge = 0.0 if not _firing else charge
		level = 0
		masked = false
		adv = false
		if not _firing:
			_aim_release()
		if blind:
			_charge_t = 0.0
			_charging = false
			seen_by = -1
			in_sight = false
		tell.tick(dt, _rec(_shot_id) if _firing and now - _shot_at < FIRE_AFTER else {}, 1.0, false)  # (the flash a moment after the beam, then gone)
		return
	if seen_by >= sites.size():
		seen_by = -1
		_charge_t = 0.0
	# Above the BURN ceiling: the Laser-class that sees you shoots only down a line clear of BETA
	# (shooter_at: that one, another that sees you clear, or none: masked).
	var shooter := shooter_at(p.pos, top, who, p.slot) if burn_margin < 0.0 and who >= 0 else -1
	masked = burn_margin < 0.0 and who >= 0 and shooter < 0
	var walled := masked and by_solid  # (a building or a wall, not BETA: it has lost you, as behind a hill)
	# Clear of every unchaffed line: one the chaff alone saves you from still charges and fires, into the
	# cloud (REFRACTED, _refract): you see the chaff save you (the Developer 2026-10-22).
	chaffed = false
	chaff_cover = 0.0
	if not CHAFF_LIFTS:
		chaffed = shooter >= 0 and Game.chaff != null and Game.chaff.blocks(sites[shooter], p.pos + Vector3(0, 5, 0))
		if chaffed:
			var ce: Dictionary = Game.chaff.entry(sites[shooter], p.pos + Vector3(0, 5, 0))
			chaff_cover = Game.chaff.deflect(ce["cl"]) if not ce.is_empty() else 0.0
	elif shooter < 0 and not masked and not roofed:
		shooter = _mark_busy(_chaff_shooter(p, st, ground + fl, dt))  # (it'll fire into the cloud: you're its target)
		chaffed = shooter >= 0
	if shooter >= 0 or (masked and not walled):
		_lost_t = 0.0
	_blocked_tick(dt, shooter)
	if _mask_log:
		_mask_report(p, dt)
	if walled:
		# Over their line, a building or a wall in front of you: the HUD's LOS BLOCKED, and the charge runs off as behind a hill.
		level = 2
		in_sight = true
		_aim_release()
		_charging = false
		_lost_t += dt
		if _lost_t > GRACE:
			_charge_t = maxf(_charge_t - dt * LOST_RATE, 0.0)
		if _charge_t <= 0.0:
			seen_by = -1
	elif masked:
		# Masked by their own kind: it holds fire, its eye still on you (the charge bleeds off
		# slowly: break cover and the beam comes almost at once). The HUD: MASKED BY BETA.
		level = 2
		in_sight = true
		if seen_by < 0:
			seen_by = who
		_aim(seen_by, p.pos + Vector3(0, 5, 0), dt)  # (THE EYE CONE: it keeps turning to you)
		_charge_t = maxf(_charge_t - dt * MASK_BLEED, 0.0)
		if _charge_t <= 0.0:
			_charging = false
	elif shooter >= 0:
		# Seen: the Laser turns its eye on you (THE EYE CONE), then starts charging. Drop back under its line,
		# or get out of its cone (flank it faster than it turns) and the charge bleeds off.
		level = 3
		seen_by = shooter
		if _aim(seen_by, p.pos + Vector3(0, 5, 0), dt):
			if not _charging:
				_charging = true
				charge_started.emit(seen_by)
				if _log:
					LogBatch.out("LASER charge group %d at %.2f s (ticks %d)" % [seen_by, Time.get_ticks_msec() / 1000.0, Engine.get_physics_frames()])
			_charge_t += dt
		else:
			_charging = false
			_charge_t = maxf(_charge_t - dt * LOST_RATE, 0.0)
	else:
		_aim_release()
		_charging = false
		_lost_t += dt
		if _lost_t > GRACE:
			_charge_t = maxf(_charge_t - dt * LOST_RATE, 0.0)
		if _charge_t <= 0.0:
			seen_by = -1
		var m := minf(margin, margin_ahead)
		in_sight = seen_here or seen_ahead
		# Under their sight line (in_sight): a steady caution, the red warning only near the top.
		# Each step down needs WARN_HYST m more room than the step up (no caution / warning stutter
		# while you hold height just under a threshold).
		# A step down also waits WARN_HOLD s (a hop or a ridge's crest swings the margin fast); up is at once.
		var prev := level
		var w2 := (2.5 if in_sight else MARGIN_WARN) + (WARN_HYST if prev >= 2 else 0.0)
		var w1 := MARGIN_EXPOSURE + (WARN_HYST if prev >= 1 else 0.0)
		var want := 2 if m < w2 else (1 if in_sight or m < w1 else 0)
		if want >= prev or prev > 2:
			level = want
			_lvl_hold = 0.0
		else:
			_lvl_hold += dt
			if _lvl_hold >= WARN_HOLD:
				level = want
				_lvl_hold = 0.0
	# (the warning is the ops ceiling's, not a confirmed group's sight: nothing to designate)
	adv = level > 0 and not masked and shooter < 0 and _track.swho < 0 and _tun == null
	var need := charge_need(seen_by)
	charge = clampf(_charge_t / need, 0.0, 1.0)
	if charge > 0.0 and seen_by >= 0 and seen_by < _who.size():
		# The one charging on you, on its own body (the swarm shader's irradiation: braced, eyes fixed
		# and flaring as the charge builds; Swarm.laser_firing): timed from where the charge is.
		_irradiate(_who_id[seen_by], _charge_t * FIRE_LEAD / maxf(need, 0.01))
	tell.tick(dt, _who[seen_by] if charge > 0.0 and seen_by >= 0 and seen_by < _who.size() else {}, charge, (masked and not walled) or chaffed)
	if charge >= 1.0 and not masked and site_ready(seen_by):  # (a recharging one never fires: it shot something else meanwhile)
		if site_masked(seen_by, p.pos + Vector3(0, 5, 0), p.slot, true):
			masked = true  # (the last look before the shot: BETA came into the line; held)
			level = 2
			return
		if chaffed and Game.chaff:
			var e: Dictionary = Game.chaff.entry(sites[seen_by], p.pos + Vector3(0, 5, 0))
			if not e.is_empty() and randf() >= Game.chaff.deflect(e["cl"]):
				LogBatch.out("LASERREFRACT %.1f a beam through thinning chaff (deflection %.0f %%): it went through" % [now, 100.0 * Game.chaff.deflect(e["cl"])])
				e = {}  # (the thinning cloud didn't turn it: the shot goes on as any other)
			if not e.is_empty():
				if randf() < CHAFF_LIMB:
					_chaff_wing_player(p)  # (scattered, but a ray still finds a limb)
				_refract(p, e["at"])
				return
			# (the cloud thinned out of the line in the last moment: the beam goes through)
		if reprieves > 0 and decoy.is_valid():
			# A story's reprieve: the beam goes to another exposed machine this time (no word
			# of it anywhere), and the charge on you starts over.
			var w = decoy.call()
			if w != null:
				reprieves -= 1
				fire_at_wingman(w, seen_by)
				_charge_t = 0.0
				return
		_fire(p)


## Site i's own BURN ceiling at (x, z) (the machine's top): its sight line, and for a group nobody
## has reported, never under the ops ceiling.
func site_burn(i: int, x: float, z: float) -> float:
	var hb := Hitch.ts()
	var s := site_ceiling(i, x, z)
	Hitch.lap_s("ln.burn", hb)
	if site_confirmed(i):
		return s
	return maxf(s, Terrain.height(x, z) + ops_ceiling)


## The HUD's ceiling readout: which ceiling it is (ceil_src, with a few metres of hysteresis so it
## doesn't flicker where a dip meets the ops ceiling) and its height over the ground (ceil_label,
## steadied: moved in 5 m steps, and only once the figure is 3.5 m off it).
func _label_tick(p: PilotMech, shown: float) -> void:
	if not ops_on or is_inf(ceiling):
		ceil_src = 0
		return
	var below_ops := Terrain.height(p.pos.x, p.pos.z) + ops_ceiling - shown
	if ceil_src != 2 and _track.swho >= 0 and below_ops > 6.0:
		ceil_src = 2
	elif ceil_src != 1 and (_track.swho < 0 or below_ops < 2.0):
		ceil_src = 1
	var v := ceiling - p.ground_h
	if ceil_src == 0 or absf(v - ceil_label) > 3.5:
		ceil_label = snappedf(v, 5.0)


## LOS BLOCKED, steadied for the HUD and the beep (alarm()): above the burn ceiling, every line onto
## you masked by BETA (blocked) or one clear (exposed). The raw answer can flip tick to tick on a ridge
## line or through a crowd's edge: it takes BLOCK_IN s masked to call it blocked and EXPOSE_IN s clear
## to call it exposed again (the danger: quickly), counted leakily (a tick of the current answer takes
## back half a tick), so a flicker that's mostly exposed still reads exposed; the first look on going
## over decides at once.
const BLOCK_IN := 0.3
const EXPOSE_IN := 0.12
var los_blocked := false
var _blk_hold := 0.0
var _was_over := false


func _blocked_tick(dt: float, shooter: int) -> void:
	var over := masked or shooter >= 0
	var blk := masked or (chaffed and CHAFF_LIFTS)  # (a line only the chaff stops: BLOCKED, the slow beep; not since 2026-11-11)
	if not over:
		_was_over = false
		_blk_hold = 0.0
		return
	if not _was_over:
		_was_over = true
		los_blocked = blk
		_blk_hold = 0.0
		return
	if blk == los_blocked:
		_blk_hold = maxf(_blk_hold - dt * 0.5, 0.0)  # (leaky: a flicker that's mostly the other answer still gets there)
		return
	_blk_hold += dt
	if _blk_hold >= (BLOCK_IN if blk else EXPOSE_IN):
		los_blocked = blk
		_blk_hold = 0.0


## (tests: --blocked-test) The steadied LOS BLOCKED against a raw answer that flickers, at 60 Hz:
## going over the ceiling masked, a ridge line (masked / clear every other tick, then every 3rd),
## held masked, out into the clear, flickering again, back under. BLOCKEDTEST lines: each change of
## the alarm the HUD and the beep give, and how many there were against the raw answer's.
func _blocked_selftest() -> void:
	var dt := 1.0 / 60.0
	var seq := []  # [ticks, pattern]: "u" under, "m" masked, "x" exposed, "mx" alternate, "mmx" 2:1
	seq = [[30, "u"], [60, "m"], [60, "mx"], [60, "mmx"], [60, "m"], [60, "x"], [60, "mx"], [30, "xxm"], [30, "u"]]
	var t := 0.0
	var prev := -1
	var raw_prev := -1
	var raw_changes := 0
	var changes := 0
	for st in seq:
		var pat: String = st[1]
		for k in int(st[0]):
			var ch := pat[k % pat.length()]
			masked = ch == "m"
			level = 0 if ch == "u" else (2 if ch == "m" else 3)
			_blocked_tick(dt, 0 if ch == "x" else -1)
			t += dt
			var raw := 0 if ch == "u" else (3 if ch == "m" else 4)
			if raw != raw_prev:
				raw_changes += 1 if raw_prev >= 0 else 0
				raw_prev = raw
			var a := alarm()
			if a != prev:
				changes += 1 if prev >= 0 else 0
				LogBatch.out("BLOCKEDTEST %.2f s  (%s)  alarm %d %s" % [t, pat, a, ["clear", "caution", "warning", "BLOCKED (slow beep)", "EXPOSED (fast beep)"][a]])
				prev = a
	LogBatch.out("BLOCKEDTEST raw answer changed %d times, the alarm %d times" % [raw_changes, changes])
	masked = false
	level = 0
	los_blocked = false
	_was_over = false


## The laser alarm the HUD box and the cockpit beep both show: 0 clear, 1 caution, 2 warning,
## 3 over the ceiling with every line BLOCKED (a slower beep), 4 over it and EXPOSED (the fast one).
func alarm() -> int:
	if level >= 3 or (level == 2 and (masked or _was_over)):
		return 3 if los_blocked else 4
	return level


## Where site i's beam leaves from: its Laser-class's real eyes (LaserTell.eye_of), not the firing rule's EYE over
## its middle (the ceiling trial's 6 m: the Developer 2026-11-04, "the beam doesnt come from its eye").
func eye_at(i: int) -> Vector3:
	if i >= 0 and i < _who.size() and _who_id[i] >= TUN_ID:
		return LaserTell.eye_of(_who[i])
	if i >= 0 and i < _who.size() and Game.swarm._alive[_who_id[i]] != 0:
		return LaserTell.eye_of(_who[i])
	return sites[i] - Vector3(0, EYE - LaserTell.eye_height(), 0)


## THE EYE CONE (the Developer 2026-11-18: "a forward facing cone out of their eye, that they need to turn to lock onto
## you, and they aren't THAT fast at turning, so flanking them is possible"): the Laser-class that sees the player turns
## its body on the spot (c["lam"]: Swarm._laser_follow / the native laser_follow stop its walk) at AIM_TURN, and only
## charges while the player is within AIM_CONE of where its body faces (the store's _yaw: what you see is what it sees). Let go
## (out of its sight, or another one has you) and it walks on, turning from where it ended up. The wing's shots don't
## use it (yet).
static var AIM_CONE: float = deg_to_rad(BetaKinds.num("laser.fire.cone", 25.0))  # half-angle
static var AIM_TURN: float = deg_to_rad(BetaKinds.num("laser.fire.turn", 35.0))  # rad/s: a full about-turn ~5 s, then the charge
var _aim_id := -1  # the one turning on the player, its id (-1: none)
var aim_off := 0.0  # rad: how far off its cone's middle the player was, last frame (logs, HUD)


## Turn site i's eye toward `at`; whether `at` is in its cone now.
func _aim(i: int, at: Vector3, dt: float) -> bool:
	if i < 0 or i >= _who.size():
		return true
	var sw: Swarm = Game.swarm
	if sw == null:
		return true
	var id: int = _who_id[i]
	var c: Dictionary = _who[i]  # (its "lam" flag and its offset: the record's still)
	if id >= TUN_ID:
		if id != _aim_id:
			_aim_release()
			_aim_id = id
		aim_off = TunnelSwarm.live.laser_turn(id - TUN_ID, at, AIM_TURN * dt)
		c["shown"] = true
		return aim_off <= AIM_CONE
	var g: float = sw._yaw[id]
	var eye := sites[i]
	var want := atan2(-(at.x - eye.x), -(at.z - eye.z))
	if id != _aim_id:
		_aim_release()
		_aim_id = id
		if _mask_log:
			LogBatch.out("LASERAIM %.1f site %d turns on the player: %.0f deg off its eye" % [now, i, rad_to_deg(absf(angle_difference(g, want)))])
	g += clampf(angle_difference(g, want), -AIM_TURN * dt, AIM_TURN * dt)
	c["lam"] = true
	if absf(angle_difference(sw._yaw[id], g)) > 0.002:
		sw._yaw[id] = g
		if sw._det[id] == 0:
			var bp: Vector3 = sw.blobs[sw._bl[id]]["pos"]
			var off: Vector3 = Swarm.boff(c)
			sw._pos[id] = Vector3(bp.x + off.x, sw._pos[id].y, bp.z + off.z)
		sw._place(c)
	aim_off = absf(angle_difference(g, want))
	return aim_off <= AIM_CONE


func _aim_release() -> void:
	var c := _rec(_aim_id)
	if not c.is_empty():
		c.erase("lam")
	_aim_id = -1


## The beam hits: half a scream, then the TSF goes up (LastResort.lasered).
func _fire(p: PilotMech) -> void:
	_firing = true
	_shot_id = _who_id[seen_by] if seen_by >= 0 and seen_by < _who_id.size() else -1
	_shot_at = now
	if _log:
		LogBatch.out("LASER fire group %d (ticks %d)" % [seen_by, Engine.get_physics_frames()])
	var site := eye_at(seen_by)
	var target := p.pos + (_solid.aim_up(site, p.pos, body_top(p.stance)) if _tun == null else _tun.aim_up(site, p.pos, body_top(p.stance)) - p.pos)
	var dmg := _own(_shot_id, CF_DAMAGE, DAMAGE)
	_confirm_site(seen_by)
	if _mask_log:
		LogBatch.out("LASERSHOT %.1f at the player (slot %d), %.0f m from the Laser-class, agl %.0f" % [now, p.slot, Vector2(site.x - p.pos.x, site.z - p.pos.z).length(), p.agl])
	beam(site, target)
	Net.send_fx("beam", site, target)
	var tw := create_tween()
	tw.tween_interval(BEAM_TIME)
	tw.tween_callback(strike.emit.bind(site))
	tw.tween_callback(func():
		if dmg < KILL_DMG:
			scorch(p, site, dmg)
		elif Game.get("last_resort") and Game.last_resort:
			Game.last_resort.lasered(site)
		else:
			p.kill("LASER STRIKE"))


func _dying() -> bool:
	return Game.get("last_resort") != null and Game.last_resort != null and Game.last_resort._death_t >= 0.0


## The shot landed and the pilot lived (a raised Type-92 melted, a wingman's shield covered, the self-destruct
## armed, a story knock): the shot's over. Without this `_firing` stayed set for the rest of the sortie: no
## Laser-class targeted the player again, and the charge sat at full (the cockpit's charge tone, the HUD's red
## pulse) (the Developer 2026-11-19: "im immune to laser ceiling", "there i a ringing"). The Laser-class that
## fired recharges as any other (_confirm_site).
func _survived() -> void:
	_firing = false
	_shot_id = -1
	_charge_t = 0.0
	_charging = false
	charge = 0.0
	seen_by = -1
	_aim_release()
	if _log or _mask_log:
		LogBatch.out("LASER shot survived at %.1f: the net's back on the player" % now)


## An AI wingman climbed into the envelope (panic): the Laser-class `group` burns them down.
## A story's lock-on (the cue laser_tell): the player's warning and its sound for `secs`, then the real thing takes over.
func lock_tell(secs: float) -> void:
	scripted_tell = secs
	_tell_len = maxf(secs, 0.1)
	if not sites.is_empty():
		charge_started.emit(0)


## The site nearest a point, or -1.
func nearest_site(at: Vector3) -> int:
	var best := -1
	var bd := INF
	for i in sites.size():
		var d := Vector2(sites[i].x - at.x, sites[i].z - at.z).length_squared()
		if d < bd:
			bd = d
			best = i
	return best


## hold: the late shot looks down its line again first, and holds for BETA in it (Wingman._exposure, THE HOLD).
## sure: a story's own scripted laser death (StoryDeaths._kill): no chaff turns it, no shield takes it, and the late shot
## comes whatever its Laser-class has done or had done to it meanwhile (players 2026-12-24 saved Hotaru-1 with chaff).
func fire_at_wingman(w, group: int, hold := false, sure := false) -> void:
	if group < 0 or group >= sites.size() or not w.alive or w._end_t >= 0.0:
		return  # (already burning: no second beam chasing the falling hulk)
	if w is Wingman and w._t - w._xcall_t > Wingman.XCALL_T:
		# (THE FAIR DEATH AUDIT: no laser death without a warning call before it. A shot that comes with none, a story's
		# reprieve handing the player's shot to a wingman, the pop-up's: her call now, the shot WARN_LATE s after it)
		w._xcall_t = w._t
		w._say("st_sj_%s_kp_laser" % w.callsign, 0.0, true)  # (through the flight's spam gate: this one's before a shot)
		var tw0 := create_tween()
		tw0.tween_interval(WARN_LATE)
		if sure:
			var eye := eye_at(group)  # (where it is now: dead by then, the beam still comes from there)
			tw0.tween_callback(func():
				if is_instance_valid(w) and w.alive and w._end_t < 0.0:
					_beam_wingman(w, nearest_site(eye), eye, true))
			return
		var id := _who_id[group]
		tw0.tween_callback(func():
			# (that Laser-class, wherever it is in the list by now: its number may be another's, which never had a line to her)
			var g := _who_id.find(id)
			if is_instance_valid(w) and w.alive and g >= 0 and site_ready(g):  # (it fired at something else meanwhile: recharging, no shot)
				if hold and (not _over_line(g, w) or site_masked(g, w.pos + Vector3(0, 5, 0), w.slot, true)):
					return  # (she got down out of its sight on the call, or BETA came into the line: held, her charge starts over)
				fire_at_wingman(w, g, hold))
		return
	var site := eye_at(group)
	if not CHAFF_LIFTS and Game.chaff != null and not sure:
		var ce: Dictionary = Game.chaff.entry(site, w.pos + Vector3(0, 5, 0))
		if not ce.is_empty() and randf() >= Game.chaff.deflect(ce["cl"]):
			ce = {}  # (a thinning cloud that didn't turn it: the shot goes through, Chaff THE TAIL-OFF)
		if not ce.is_empty():
			_confirm_site(group)
			refract_fx(site, ce["at"])
			Net.send_fx("refract", site, ce["at"])
			var lost := chaff_limb(w) if randf() < CHAFF_LIMB else ""
			LogBatch.out("LASERREFRACT %.1f a beam at wingman %s into the chaff: %s" % [now, str(w.get("callsign")), ("a ray took her " + lost) if lost != "" else "missed"])
			return
	_beam_wingman(w, group, site, sure)


## Is she still over site i's sight line (and the floor it never fires under), as her exposure had her?
func _over_line(i: int, w) -> bool:
	if _tun != null:
		return true  # (underground: site_masked's last look asks the rock)
	var top := body_top(w.model.stance)
	return w.pos.y > maxf(site_burn(i, w.pos.x, w.pos.z) - sight_top(top), Terrain.height(w.pos.x, w.pos.z) + floor_at(w.pos.x, w.pos.z, top))


## The shot itself, from `site` (fire_at_wingman).
func _beam_wingman(w, group: int, site: Vector3, sure: bool) -> void:
	# (aimed where it'll be when the beam gets there, and it stays on the machine: a climbing
	# wingman moves tens of metres while it lances out and burns: the Developer saw it miss)
	var target: Vector3 = w.pos + Vector3(0, 5, 0) + w.vel * BEAM_TIME
	if w is Wingman:
		var wt := body_top(w.model.stance)
		_beam_up = _solid.aim_up(site, w.pos, wt) if _tun == null else _tun.aim_up(site, w.pos, wt) - w.pos
		target += _beam_up - Vector3(0, 5, 0)
	_confirm_site(group)
	if _mask_log:
		LogBatch.out("LASERSHOT %.1f at wingman %s, %.0f m from the Laser-class, agl %.0f" % [now, str(w.get("callsign")), Vector2(site.x - w.pos.x, site.z - w.pos.z).length(), float(w.get("agl"))])
	beam(site, target, w)
	_beam_up = Vector3(0, 5, 0)
	Net.send_fx("beam", site, target)
	var tw := create_tween()
	tw.tween_interval(BEAM_TIME)
	var dmg := damage_at(group)
	if dmg < KILL_DMG and not sure and w is Wingman:
		tw.tween_callback(func(): scorch(w, site, dmg))
		return
	tw.tween_callback(w.lasered.bind(site, false, sure))


const WARN_LATE := 1.5  # s from a late warning call to the shot (fire_at_wingman)


## --- CHAFF AS BEAM DIVERGENCE (the Developer 2026-11-11: "a laserclass can still see and target the player, its
## literally just the beam divergence caused as a result of the metal cloud in the air"; "the shots are refracted and
## probably miss entirely, or wing you by taking off a limb"; "not a full safety blanket, you can fight higher
## relatively safely but still risk errant laser shots, or fight lower and be safe from lasers but deal with
## grapplers"). The chaff no longer lifts any ceiling (CHAFF_LIFTS): the HUD's and the wing's ceilings are the real
## sight lines. A Laser-class with a line onto you through a cloud still charges and fires (the warning, the charge);
## the beam refracts at the cloud (_refract), and CHAFF_LIMB of the time a scattered ray takes an arm, a leg or a jump unit. Never
## the machine. The same for the wing (fire_at_wingman, KillPressure._resolve). The shells' and the Heavy Laser's own
## chaff tests are unchanged.
const CHAFF_LIFTS := false
var chaff_cover := 0.0  # (this tick) the deflection chance of the cloud on the charging Laser-class's line (the HUD)
const CHAFF_LIMB := 0.15


## A scattered ray's limb: a random arm, leg or jump unit still on the machine (its name; "" none left). A Wingman or
## the player. (Jump units since 2026-11-11, the Developer: "add the chance for the shot to hit jump unit, thats only fair".)
func chaff_limb(w) -> String:
	var opts: Array = []
	for k in ["l_arm", "r_arm", "l_leg", "r_leg", "l_jump", "r_jump"]:
		if w.parts.has(k) and float(w.parts[k]) > 0.0:
			opts.append(k)
	if opts.is_empty():
		return ""
	var part := String(opts[randi() % opts.size()])
	if w is PilotMech:
		w.take_damage(part, float(w.parts[part]), "LASER (CHAFF)")
		if part.ends_with("_leg") and float(w.parts[part]) > 0.0 and w.alive:
			w.take_damage(part, float(w.parts[part]), "LASER (CHAFF)")  # (a sound leg holds at its floor: the second blow takes it)
	else:
		w.parts[part] = 0.0
		w._part_lost(part)
		BarkContext.note_hit(w)
	return part


func _chaff_wing_player(p: PilotMech) -> void:
	var lost := chaff_limb(p)
	LogBatch.out("LASERREFRACT %.1f a scattered ray took the pilot's %s (slot %d)" % [now, lost if lost != "" else "nothing", p.slot])


## --- CHAFF REFRACTION (the Developer 2026-10-22: "you can have it still fire but the shot gets refracted
## away or something") ---
## A Laser-class whose sight line onto you only the chaff stops (by the unchaffed rule it would fire: over
## its burn ceiling, its line clear of BETA) still charges (the tell as ever, its ring dashed) and fires: the
## beam ends where it meets the cloud (Chaff.entry) in a bloom, splinters into a few weak scattered rays,
## sparks and the cloud's flakes flaring round it (Chaff.flash). No damage to anyone; it recharges as after
## any shot (beam() marks it), so the cloud is never machine-gunned: one charge, one shot, RECHARGE after.
## Each machine decides for its own pilot (as the real shots) and sends "refract" (the site, the end); the
## scatter's seed is the end point (the same rays everywhere).
## Cost: nothing without a cloud; with one, every CHAFF_SCAN s a 2D test per site (Chaff.blocks) and at most
## CHAFF_TRACES unchaffed sight lines (the ones the cloud blocks, turn and turn about); the FX pooled.
const CHAFF_SCAN := 0.2
const CHAFF_TRACES := 6
var chaffed := false  # (this tick) the Laser-class charging on you is one only the chaff stops
var refracts := 0  # (tests) refracted shots on this machine's pilot
var refracts_drawn := 0  # (tests) refracted shots drawn here (yours, and the others' over the network)
var _chaff_t := 0.0
var _chaff_who := -1  # the site found by the last scan (-1 none), and its creature's id
var _chaff_id := -1
var _chaff_sig := 0
var _chaff_rot := 0


## The site that would fire on you but for the chaff (see above), or -1. `fl_y`: the burn ceiling's floor
## here (world height of the feet).
func _chaff_shooter(p: PilotMech, top: float, fl_y: float, dt: float) -> int:
	var ch = Game.chaff
	if ch == null or ch.clouds.is_empty() or sites.is_empty():
		_chaff_who = -1
		return -1
	_chaff_t -= dt
	if _chaff_t > 0.0:
		if _chaff_who >= 0 and _chaff_sig != _sites_sig:
			# (the sites changed: the same Laser-class, wherever it is in the list now)
			_chaff_sig = _sites_sig
			var at := -1
			for i in _who_id.size():
				if _who_id[i] == _chaff_id:
					at = i
					break
			_chaff_who = at if site_ready(at) else -1  # (recharging now: it can't fire, the next scan finds another)
		return _chaff_who
	_chaff_t = CHAFF_SCAN
	_chaff_sig = _sites_sig
	var target := p.pos + Vector3(0, 5, 0)
	var opsw := Terrain.height(p.pos.x, p.pos.z) + ops_ceiling
	var n := sites.size()
	var first := -1  # (the one already charging on you looked at first)
	if seen_by >= 0 and seen_by < n and _chaff_who == seen_by:
		first = seen_by
	var traced := 0
	_chaff_who = -1
	for k in n + 1:
		var i := first if k == 0 else (_chaff_rot + k - 1) % n
		if i < 0 or (k > 0 and i == first) or not site_ready(i):
			continue  # (a recharging one: it can't fire, into the cloud or anywhere)
		if not ch.blocks(sites[i], p.pos):
			continue  # (a line the cloud doesn't stop: the ordinary rule's)
		if traced >= CHAFF_TRACES:
			break
		traced += 1
		var s := ceiling_from(sites[i], p.pos.x, p.pos.z, 1.0, false)
		if _site_conf[i] == 0:
			s = maxf(s, opsw)  # (an unreported group: nothing under the ops ceiling)
		if p.pos.y <= maxf(s - top, fl_y):
			continue
		if site_masked(i, target, p.slot):
			continue
		_chaff_who = i
		_chaff_id = _who_id[i]
		return i
	_chaff_rot = (_chaff_rot + maxi(traced, 1)) % maxi(n, 1)
	return -1


## The charge on you completed into the chaff: the beam refracts at `end` (the cloud's edge on its line).
func _refract(p: PilotMech, end: Vector3) -> void:
	var site := eye_at(seen_by)
	_confirm_site(seen_by)  # (a beam was seen: its group is given away all the same)
	refracts += 1
	LogBatch.out("LASERREFRACT %.1f a beam into the chaff: %.0f m from the Laser-class, %.0f m short of the pilot (slot %d)" % [
		now, site.distance_to(end), end.distance_to(p.pos), p.slot])
	refract_fx(site, end)
	Net.send_fx("refract", site, end)
	_charge_t = 0.0
	_charging = false
	charge = 0.0
	seen_by = -1
	chaffed = false
	_chaff_who = -1
	_chaff_t = 0.0


## Draw a refracted shot (this machine's, or one arriving over the network): the beam from the site to the
## cloud's edge (beam(): its sound, the recharge, the replays), then the burst there.
func refract_fx(site: Vector3, end: Vector3) -> void:
	var sky := sky_shot_t
	beam(site, end)
	sky_shot_t = sky  # (not a shot at the sky: StorySortie's "they're recharging" call is the barrage's)
	refracts_drawn += 1
	if _refract_pool.is_empty():
		return
	var fx: RefractFx = null
	for f in _refract_pool:
		if not f.busy:
			fx = f
			break
	if fx == null:
		fx = _refract_pool[_refract_next % _refract_pool.size()]  # (all busy: one again, round the pool)
		_refract_next += 1
	fx.start(end, (end - site).normalized(), hash(Vector3i(end.round())))


var _refract_pool: Array[RefractFx] = []
var _refract_next := 0
const REFRACT_POOL := 3


func _make_refract_pool() -> void:
	if _beam_res.is_empty():
		_beam_res = _make_beam_res()
	for k in REFRACT_POOL:
		var f := RefractFx.new(_beam_res)
		add_child(f)
		_refract_pool.append(f)


## One refracted shot's burst, pooled (made at load: the Warmup sees it): a bloom where the beam meets the
## cloud, RAYS weak rays splintering off (the beam's own shared cylinder and materials, thin), sparks (one
## GPUParticles3D shot), the cloud's flakes lit round it (Chaff.flash), a crackle (spark_burst).
class RefractFx extends Node3D:
	const RAYS := 9
	const LIFE := 1.1
	var busy := false
	var _t := 0.0
	var _at := Vector3.ZERO
	var _flashed := false
	var _bloom: MeshInstance3D
	var _rays: Array[MeshInstance3D] = []
	var _ray_d: Array[Vector3] = []
	var _ray_l := PackedFloat32Array()
	var _ray_w := PackedFloat32Array()
	var _sparks: GPUParticles3D
	static var _bloom_mat: StandardMaterial3D

	func _init(res: Array) -> void:
		name = "RefractFx"
		visible = false
		set_process(false)
		if _bloom_mat == null:
			var g := Gradient.new()
			g.set_color(0, Color(1.0, 0.95, 0.85, 1.0))
			g.set_color(1, Color(1.0, 0.15, 0.05, 0.0))
			g.add_point(0.25, Color(1.0, 0.55, 0.3, 0.75))
			var tex := GradientTexture2D.new()
			tex.gradient = g
			tex.fill = GradientTexture2D.FILL_RADIAL
			tex.fill_from = Vector2(0.5, 0.5)
			tex.fill_to = Vector2(1.0, 0.5)
			tex.width = 64
			tex.height = 64
			_bloom_mat = StandardMaterial3D.new()
			_bloom_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			_bloom_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			_bloom_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			_bloom_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
			_bloom_mat.billboard_keep_scale = true  # (the node's scale is the bloom's size)
			_bloom_mat.albedo_texture = tex
			_bloom_mat.disable_fog = true
		_bloom = MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(1, 1)
		_bloom.mesh = q
		_bloom.material_override = _bloom_mat
		_bloom.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_bloom)
		for k in RAYS:
			var r := MeshInstance3D.new()
			var layer: Array = res[1] if k % 3 != 2 else res[0]  # (mostly the white-hot core, a few the red glow)
			r.mesh = layer[0]
			r.material_override = layer[1]
			r.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(r)
			_rays.append(r)
			_ray_d.append(Vector3.UP)
		_ray_l.resize(RAYS)
		_ray_w.resize(RAYS)
		_sparks = GPUParticles3D.new()
		_sparks.amount = 140
		_sparks.lifetime = 0.9
		_sparks.one_shot = true
		_sparks.explosiveness = 0.92
		_sparks.emitting = false
		_sparks.local_coords = false
		_sparks.visibility_aabb = AABB(Vector3(-150, -150, -150), Vector3(300, 300, 300))
		var pm := ParticleProcessMaterial.new()
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		pm.emission_sphere_radius = 6.0
		pm.direction = Vector3(0, 0, -1)
		pm.spread = 75.0
		pm.initial_velocity_min = 25.0
		pm.initial_velocity_max = 150.0
		pm.gravity = Vector3(0, -6.0, 0)
		pm.damping_min = 40.0
		pm.damping_max = 90.0
		pm.scale_min = 0.8
		pm.scale_max = 2.6
		var ramp := Gradient.new()
		ramp.set_color(0, Color(1.0, 0.95, 0.8, 1.0))
		ramp.set_color(1, Color(1.0, 0.2, 0.05, 0.0))
		var rt := GradientTexture1D.new()
		rt.gradient = ramp
		pm.color_ramp = rt
		_sparks.process_material = pm
		var sq := QuadMesh.new()
		sq.size = Vector2(3.0, 3.0)
		var sm := StandardMaterial3D.new()
		sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		sm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		sm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		sm.vertex_color_use_as_albedo = true
		sm.albedo_texture = _bloom_mat.albedo_texture
		sm.disable_fog = true
		sq.material = sm
		_sparks.draw_pass_1 = sq
		add_child(_sparks)

	## The burst at `at`, the beam coming in along `dir`; `seed` picks the rays (the same on every machine).
	func start(at: Vector3, dir: Vector3, seed: int) -> void:
		busy = true
		visible = true
		set_process(true)
		_at = at
		_t = -LaserNet.BEAM_TIME  # (it waits for the beam to get there)
		_flashed = false
		position = at
		var rng := RandomNumberGenerator.new()
		rng.seed = seed
		for k in RAYS:
			# Splintered off mostly onward and sideways (refracted, not reflected back), a few anywhere.
			var rnd := Vector3(rng.randfn(), rng.randfn(), rng.randfn()).normalized()
			_ray_d[k] = (dir * (0.9 if k % 4 != 3 else -0.2) + rnd).normalized()
			_ray_l[k] = rng.randf_range(45.0, 170.0)
			_ray_w[k] = rng.randf_range(0.35, 0.8)
			_rays[k].visible = false
		_bloom.visible = false
		(_sparks.process_material as ParticleProcessMaterial).direction = dir
		_sparks.emitting = false

	func _process(dt: float) -> void:
		_t += dt
		if _t < 0.0:
			return
		if not _flashed:
			_flashed = true
			_sparks.restart()
			if Game.chaff:
				Game.chaff.flash(_at)
			if Game.sfx and is_instance_valid(Game.player):
				Game.sfx.play("spark_burst", 4.0, 0.15, _at.distance_to(Game.player.pos), 0.8, 220.0)  # (the crackle in the mist)
		# The bloom: up hard, then fading (a flash where the beam hit the cloud).
		var b := clampf(_t / 0.05, 0.0, 1.0) * (1.0 - smoothstep(0.1, 0.9, _t))
		_bloom.scale = Vector3.ONE * (60.0 + 70.0 * clampf(_t / 0.3, 0.0, 1.0)) * maxf(b, 0.001)
		_bloom.visible = b > 0.01
		# The rays: lancing out in a tenth of a second, then thinning away (as the beam does).
		var grow := clampf(_t / 0.12, 0.0, 1.0)
		var thin := 1.0 - smoothstep(0.15, 0.7, _t)
		for k in RAYS:
			var r := _rays[k]
			if thin <= 0.01:
				r.visible = false
				continue
			var d: Vector3 = _ray_d[k]
			var l := maxf(_ray_l[k] * grow, 0.01)
			var w := _ray_w[k] * thin
			var x := d.cross(Vector3.UP if absf(d.y) < 0.95 else Vector3.RIGHT).normalized()
			var z := x.cross(d)
			r.transform = Transform3D(Basis(x * w, d * l, z * w), d * (l * 0.5))
			r.visible = true
		if _t >= LIFE:
			busy = false
			visible = false
			set_process(false)


var _beam_up := Vector3(0, 5, 0)  # where on the machine it follows beam() holds (underground: a part of it in the open)


## A Laser-class has fired: it recharges (RECHARGE s). Marked here on every machine: the host's shots
## and the beams it sends (Net "beam" fx) both draw through beam().
func _fired_near(site: Vector3) -> void:
	if _tun != null:
		var ti := TunnelSwarm.live.laser_near(site, 30.0) if TunnelSwarm.live != null else -1
		if ti >= 0:
			_shot(TUN_ID + ti)
			_irradiate(TUN_ID + ti, FIRE_LEAD, FIRE_AFTER)
			TunnelSwarm.live.laser_rec(ti)["shown"] = true
		shots_fired += 1
		return
	var sw: Swarm = Game.swarm
	var best := -1  # (its id)
	var bd := 900.0  # (30 m)
	for c in sw.lasers:
		var id: int = c["id"]
		if sw._alive[id] == 0:
			continue
		var w: Vector3 = _where(sw, id)
		var d := Vector2(w.x - site.x, w.z - site.z).length_squared()
		if d < bd and not recharging_id(id) and not sw.blade_stunned(id):
			bd = d
			best = id
	if best < 0:
		# (a far nest seen as one site: its ready Laser-class nearest the site fired)
		bd = INF
		for c in sw.lasers:
			var id: int = c["id"]
			if sw._alive[id] == 0 or recharging_id(id) or sw.blade_stunned(id):
				continue
			var w: Vector3 = (sw.blobs[sw._bl[id]]["pos"] as Vector3) + Swarm.boff(c)
			var d := Vector2(w.x - site.x, w.z - site.z).length_squared()
			if d < bd:
				bd = d
				best = id
		if bd > 400.0 * 400.0:
			best = -1
	if best >= 0:
		_shot(best)
		sw.laser_firing(sw.creatures[best], FIRE_LEAD, FIRE_AFTER)  # (braced, the eyes flaring, a moment after the beam)
		reveal_blob(int(sw._bl[best]), "fired")  # (reveal on fire: whatever it fired at)
	shots_fired += 1
	if _intercept_log:
		LogBatch.out("LASERFIRE %.1f a beam from (%.0f, %.0f): Laser-class #%d recharging" % [now, site.x, site.z, best])


## --- Friendly fire: a Laser-class never fires through (or close past) its own kind ---
## The ceiling (CEIL, the hologram, NOE "in sight", the wing's obedience) stays the terrain's: it
## is where a Laser-class CAN see you. Whether it then SHOOTS is this check, made on its actual
## line to the aim point: a BETA body in the beam's path (its radius + MASK_MH across, its height
## + MASK_MV up), or one in contact with the target (within its radius + MASK_SPLASH of the aim
## point: a Tank-class leaping at you, a Grappler-class rearing beside you), and it holds fire.
## Only the beam's two ends are looked at (MASK_END metres from the Laser-class and back from the
## target, where the beam is low enough for BETA to be in it): a herd far off under the middle of
## the line never makes the high sky safe. Bodies: the swarm's individuals (its 32 m grid) and each
## formation's mass (its creatures indexed once by their fixed offsets, _blob_index).
const MASK_MH := 3.0
const MASK_MV := 3.0
const MASK_SPLASH := 8.0
## (laser.fire.sight: its own shot's margin round a body, up and across, and how near the target one holds the fire. THE SCREEN (front), the rounds
## at it, keeps the three above. bodies: the share of them that hold for BETA in the way at all, by their ids: _shoots_through)
static var BODY_M: float = BetaKinds.num("laser.fire.sight.bodies_margin", MASK_MH)
static var BODY_NEAR: float = BetaKinds.num("laser.fire.sight.bodies_contact", MASK_SPLASH)
static var BODIES: float = BetaKinds.num("laser.fire.sight.bodies", 1.0)
static var BODY_WIDE: float = maxf(maxf(BODY_M - MASK_MH, BODY_NEAR - MASK_SPLASH), 0.0)  # looked in that much wider for it
var _body_any := false
static var MASK_END: float = BetaKinds.num("laser.fire.sight.bodies_ends", 320.0)
const MASK_STEP := 16.0
const MASK_REACH := 24.0  # cells looked in round each sample (>= MASK_STEP / 2 + the widest body + MASK_MH)
const MASK_TOP := 30.0  # the beam this high over the ground (and not at the target): nothing of theirs up there
const MASK_TTL := 0.2  # s an answer is kept (per Laser-class per target; refreshed sooner if the target moves 6 m)
const MASK_BUDGET := 4  # fresh checks per tick at most (past it, the cached answer, or none yet: taken as masked till a later tick); the final check before a shot is always fresh
## While every line that sees you is masked, the charge on you holds (bleeding off at this share of
## the normal rate): the Laser-class keeps its eye on you, and breaking cover it fires almost at once.
static var MASK_BLEED: float = BetaKinds.num("laser.fire.masked_rate", 0.35)
const _GRID := 32.0  # Swarm's grid of individuals (Swarm._gput)

var masked := false  # HUD: above the ceiling, but every Laser-class line onto you passes through BETA
var mask_checks := 0  # (perf: --masklog) fresh line checks since the start, their total and worst cost
var mask_us := 0
var mask_worst := 0
var _mask_budget := MASK_BUDGET
var _mask_cache := {}  # key -> [expiry (now), masked, target]
var _shoot_cache := {}  # slot -> [expiry, pos, shooter]
var _blob_ix := {}  # blob index -> [creature count, {Vector2i: Array}]
var _mask_log := "--masklog" in OS.get_cmdline_user_args()
var _no_mask := "--nomask" in OS.get_cmdline_user_args()  # (tests: the old rule, for a before/after comparison)
var _mask_log_t := 0.0
var _mask_was := false
var mask_by := ""  # (logs) the kind that blocked the last masked line
var _kclear: Array = []  # by kind index (Swarm.KIND_I) -> [r + MASK_MH, h + MASK_MV, r + MASK_SPLASH, h / 2]
var _kclear_f: Array = []  # (its own shot: r + BODY_M, h + BODY_M, r + BODY_NEAR, h / 2)
var _kclear_l: Array = []  # (THE LORE RULES: r + LORE_MASK_MH)
var crowd_holds := 0  # (logs) shots held for BETA round the target (_crowded)


## Does BETA mask the beam from `eye` to `target`? `self_id`: the Laser-class firing (not its own block).
## `tight`: the bodies as they are, without the MASK_MH / MASK_MV margins (a shell high in the sky: see
## intercept).
## fire: a Laser-class's own shot (not a round at it): THE SHIELDS on post don't block it (the Developer 2026-10-27:
## "laser class are getting blocked a lot by their own shielding beta": crouched in their guard, they're its screen
## against rounds, not a wall in its own line of fire). screened() (rounds at a Laser-class) still counts them.
## front: only a body standing in front of the eye, toward `target`, masks it (THE SCREEN: screened()).
func masked_line(eye: Vector3, target: Vector3, self_id := -1, tight := false, fire := false, front := false) -> bool:
	if _no_mask or (fire and _body_any and _shoots_through(self_id)):
		return false
	var t0 := Time.get_ticks_usec()
	var r := _masked_line(eye, target, self_id, tight, fire, front)
	var us := Time.get_ticks_usec() - t0
	mask_checks += 1
	mask_us += us
	mask_worst = maxi(mask_worst, us)
	return r


## Does BETA `id` fire whatever of its own kind is in the way (laser.fire.sight.bodies, or its class's)? The same ones every time, on every machine.
func _shoots_through(id: int) -> bool:
	if id < 0:
		return false
	var k := _own(id, CF_BODIES, BODIES)
	return k < 1.0 and float(id * 7919 % 1000) >= k * 1000.0


func _masked_line(eye: Vector3, target: Vector3, self_id: int, tight := false, fire := false, front := false) -> bool:
	if _tun != null:
		return _tun.masked(eye, target, self_id, tight)
	var sw = Game.swarm
	if sw == null:
		return false
	if _kclear.is_empty():
		for k: String in KIND_OF:
			var kr := float(Swarm.KINDS[k]["r"])
			var kh := float(Swarm.KINDS[k]["h"])
			_kclear.append([kr + MASK_MH, kh + MASK_MV, kr + MASK_SPLASH, kh * 0.5])
			_kclear_f.append([kr + BODY_M, kh + BODY_M, kr + BODY_NEAR, kh * 0.5])
			_kclear_l.append([kr + LORE_MASK_MH, kh + MASK_MV, kr + MASK_SPLASH, kh * 0.5])
	# THE LORE RULES (the living shield, see the top): its own shot (not a round's screen, not a shell's: tight) looks
	# down the whole line, with the wider clearance, and holds for any BETA round the target.
	var whole := lore and not tight
	if whole and _crowded(target, self_id, fire):
		return true
	# POINT BLANK (see the top): a shot this close also holds for any BETA close round the target.
	if not lore and not tight and POINT_BLANK_R > 0.0 and Vector2(target.x - eye.x, target.z - eye.z).length() < POINT_BLANK_R + POINT_BLANK_EDGE \
			and _crowded(target, self_id, fire, POINT_BLANK_CROWD):
		return true
	var dx := target.x - eye.x
	var dz := target.z - eye.z
	var D := sqrt(dx * dx + dz * dz)
	if D < 1.0:
		return false
	var ux := dx / D
	var uz := dz / D
	# The formations whose mass could be under either end of the line.
	var blobs: Array = sw.blobs
	var near_b: Array = []
	for bi in blobs.size():
		var b: Dictionary = blobs[bi]
		if b.get("asleep", false) or (b["creatures"] as Array).is_empty():
			continue
		var bp: Vector3 = b["pos"]
		var s := clampf((bp.x - eye.x) * ux + (bp.z - eye.z) * uz, 0.0, D)
		if not whole and s > MASK_END + 60.0 and s < D - MASK_END - 60.0:
			# (its centre is under the middle: is any of it under the ends?)
			var reach := maxf(float(b["rx"]), float(b["rz"])) + 40.0
			var e0 := Vector2(bp.x - eye.x, bp.z - eye.z).length()
			var e1 := Vector2(bp.x - target.x, bp.z - target.z).length()
			if e0 > reach + MASK_END and e1 > reach + MASK_END:
				continue
		var ex := eye.x + ux * s - bp.x
		var ez := eye.z + uz * s - bp.z
		if ex * ex + ez * ez < pow(maxf(float(b["rx"]), float(b["rz"])) + 40.0, 2.0):
			near_b.append(bi)
	var grid: Dictionary = sw._grid
	# (THE BETA STORE: each body's row by its id, straight from the store's arrays)
	var alv: PackedByteArray = sw._alive
	var det: PackedByteArray = sw._det
	var pos: PackedVector3Array = sw._pos
	var kis: PackedByteArray = sw._ki
	var seen := {}
	var a_end := D if whole else minf(D, MASK_END)
	var b_start := maxf(D - MASK_END, a_end)
	var wide := 0.0 if front else BODY_WIDE
	var reach := MASK_REACH + (LORE_MASK_MH - MASK_MH if whole else 0.0) + wide
	var lat := 20.0 + (LORE_MASK_MH - MASK_MH if whole else 0.0) + wide  # (nowhere near the line past this)
	var s := MASK_STEP * 0.5
	while s < D + MASK_STEP * 0.5:
		if s > a_end and s < b_start:
			s = b_start + MASK_STEP * 0.5
			continue
		var sc := minf(s, D)
		s += MASK_STEP
		var px := eye.x + ux * sc
		var pz := eye.z + uz * sc
		var g: float = Terrain.base_height(px, pz)  # (the detail ripple is inside the margins)
		var by := lerpf(eye.y, target.y, sc / D)
		if by - g > MASK_TOP and D - sc > MASK_SPLASH + 12.0 + wide:
			continue
		var x0 := floori((px - reach) / _GRID)
		var x1 := floori((px + reach) / _GRID)
		var z0 := floori((pz - reach) / _GRID)
		var z1 := floori((pz + reach) / _GRID)
		# The individuals (on the ground, or in the air: a leap's lift).
		for cx in range(x0, x1 + 1):
			for cz in range(z0, z1 + 1):
				var key := (cx & 0xFFFF) | ((cz & 0xFFFF) << 16)
				if seen.has(key):
					continue
				seen[key] = true
				var cell = grid.get(Vector2i(cx, cz))
				if cell == null:
					continue
				for c: Dictionary in cell:
					var id: int = c["id"]
					if alv[id] == 0 or id == self_id:
						continue
					var cp: Vector3 = pos[id]
					if absf((cp.x - eye.x) * uz - (cp.z - eye.z) * ux) > lat:
						continue  # (nowhere near the line: no call)
					if Swarm.blatched(c):
						continue
					if fire and (Swarm.bsp(c) != null):
						continue  # (a shield on post: not in its Laser-class's own line of fire)
					if _blocks(cp.x, cp.y + float(Swarm.blift_or(c, 0.0)), cp.z, kis[id], eye, target, D, ux, uz, tight, front):
						return true
		# The formations' mass (standing on the ground at their place in it).
		for bi: int in near_b:
			var b: Dictionary = blobs[bi]
			var bp: Vector3 = b["pos"]
			var lx := px - bp.x
			var lz := pz - bp.z
			var qx := lx / (float(b["rx"]) + 40.0)
			var qz := lz / (float(b["rz"]) + 40.0)
			if qx * qx + qz * qz > 1.0:
				continue
			var ix: Dictionary = _blob_index(bi, b)
			var lx0 := floori((lx - reach) / _GRID)
			var lx1 := floori((lx + reach) / _GRID)
			var lz0 := floori((lz - reach) / _GRID)
			var lz1 := floori((lz + reach) / _GRID)
			for cx in range(lx0, lx1 + 1):
				for cz in range(lz0, lz1 + 1):
					var key: int = (cx & 0xFFFF) | ((cz & 0xFFFF) << 16) | ((bi + 1) << 32)
					if seen.has(key):
						continue
					seen[key] = true
					var cell = ix.get(Vector2i(cx, cz))
					if cell == null:
						continue
					for id: int in (cell as PackedInt32Array):
						if alv[id] == 0 or det[id] != 0 or id == self_id:
							continue
						var off: Vector3 = sw._off[id]
						if absf((bp.x + off.x - eye.x) * uz - (bp.z + off.z - eye.z) * ux) > lat:
							continue
						if _blocks(bp.x + off.x, g, bp.z + off.z, kis[id], eye, target, D, ux, uz, tight, front):
							return true
	return false


## --- THE SCREEN (the Developer 2026-10-26, LASERJAGD (NEW) "trivially easy": two rookies and a veteran killed every
## Laser-class "from a safe distance"): the herd's bodies block a TSF's rounds at a Laser-class the same way they block
## its beam (above: BETA never shoot through BETA; now two-way). screened(c, from): is the line from Laser-class c's eye
## to `from` (a round's muzzle, a wingman's eye) masked by the BETA round it (its own kind too, the mass and the broken
## off: masked_line, tight: the bodies as they are; front: only those in front of its eye, NDIV-2T)? Closer than SCREEN_NEAR m
## it never is (on top of it, over the gaps).
## Weapons (the one shared hit path: the player's rounds, the wing's, everyone's) puts a screened Laser-class's round into
## a body of the screen (Swarm.screen_body) or the screen's mass; the AI (Wingman._pick_target) doesn't pick a screened
## one: from the stand-off the wing hits the screen, the grind thins it and pushes in, the strike passes over it.
## Kept SCREEN_TTL s per Laser-class and 24 m cell of `from`. --screen=off: the old rule (tests: the before).
const SCREEN_NEAR := 90.0
const SCREEN_TTL := 0.4
var screen_checks := 0
var screen_hits := 0  # rounds a screen took (this machine's tracers)
var screen_skips := 0  # AI picks passed over for a screened Laser-class
var _scr := {}
static var _screen_off := "--screen=off" in OS.get_cmdline_user_args()


func screened(c: Dictionary, from: Vector3) -> bool:
	if _screen_off or _no_mask or not Swarm.balive_or(c, false):
		return false
	var cp: Vector3 = Swarm.bpos(c)
	if Vector2(cp.x - from.x, cp.z - from.z).length() < SCREEN_NEAR:
		return false
	var key := Vector3i(int(c["id"]), floori(from.x / 24.0), floori(from.z / 24.0))
	var e = _scr.get(key)
	if e != null and now < float(e[0]):
		return e[1]
	if _scr.size() > 600:
		_scr.clear()
	screen_checks += 1
	var eye := cp + Vector3(0, float(Swarm.KINDS["laser"]["h"]) * 0.85 + float(Swarm.blift_or(c, 0.0)), 0)
	var r := masked_line(eye, from, int(c["id"]), true, false, true)
	_scr[key] = [now + SCREEN_TTL, r]
	return r


## THE LIVING SHIELD (the lore rules): any BETA within LORE_SPLASH of the target (to its body's middle, in 3D: one under
## a machine high overhead doesn't count): the beam's plasma blast would take it too, so it holds. The same bodies
## the line check counts (not the one firing, not one latched on, not a shield on post for its own shot).
func _crowded(target: Vector3, self_id: int, fire: bool, r := LORE_SPLASH) -> bool:
	var sw = Game.swarm
	var r2 := r * r
	var grid: Dictionary = sw._grid
	var alv: PackedByteArray = sw._alive
	var det: PackedByteArray = sw._det
	var pos: PackedVector3Array = sw._pos
	var kis: PackedByteArray = sw._ki
	for cx in range(floori((target.x - r) / _GRID), floori((target.x + r) / _GRID) + 1):
		for cz in range(floori((target.z - r) / _GRID), floori((target.z + r) / _GRID) + 1):
			var cell = grid.get(Vector2i(cx, cz))
			if cell == null:
				continue
			for c: Dictionary in cell:
				var id: int = c["id"]
				if alv[id] == 0 or id == self_id or Swarm.blatched(c):
					continue
				if fire and (Swarm.bsp(c) != null):
					continue
				var cp: Vector3 = pos[id]
				var dy := target.y - (cp.y + float(Swarm.blift_or(c, 0.0)) + float(_kclear[kis[id]][3]))
				if (cp.x - target.x) * (cp.x - target.x) + dy * dy + (cp.z - target.z) * (cp.z - target.z) < r2:
					mask_by = "%s (round the target)" % KIND_OF[kis[id]]
					crowd_holds += 1
					return true
	var blobs: Array = sw.blobs
	for bi in blobs.size():
		var b: Dictionary = blobs[bi]
		if b.get("asleep", false) or (b["creatures"] as Array).is_empty():
			continue
		var bp: Vector3 = b["pos"]
		var lx := target.x - bp.x
		var lz := target.z - bp.z
		var qx := lx / (float(b["rx"]) + 40.0 + r)
		var qz := lz / (float(b["rz"]) + 40.0 + r)
		if qx * qx + qz * qz > 1.0:
			continue
		var ix: Dictionary = _blob_index(bi, b)
		for cx in range(floori((lx - r) / _GRID), floori((lx + r) / _GRID) + 1):
			for cz in range(floori((lz - r) / _GRID), floori((lz + r) / _GRID) + 1):
				var cell = ix.get(Vector2i(cx, cz))
				if cell == null:
					continue
				for id: int in (cell as PackedInt32Array):
					if alv[id] == 0 or det[id] != 0 or id == self_id:
						continue
					var off: Vector3 = sw._off[id]
					var wx := bp.x + off.x
					var wz := bp.z + off.z
					var dy := target.y - (Terrain.base_height(wx, wz) + float(_kclear[kis[id]][3]))
					if (wx - target.x) * (wx - target.x) + dy * dy + (wz - target.z) * (wz - target.z) < r2:
						mask_by = "%s (round the target)" % KIND_OF[kis[id]]
						crowd_holds += 1
						return true
	return false


## One body (feet at (bx, by, bz)) against the beam: in its path, or in contact with the target.
func _blocks(bx: float, by: float, bz: float, ki: int, eye: Vector3, target: Vector3, D: float, ux: float, uz: float, tight := false, front := false) -> bool:
	var k: Array = (_kclear_l if lore and not tight else (_kclear if front else _kclear_f))[ki]
	var mg := MASK_MH if front else BODY_M
	var s := (bx - eye.x) * ux + (bz - eye.z) * uz
	if front and s <= 0.0:
		return false  # (THE SCREEN: beside or behind the eye isn't between it and the shooter; clamped to the eye it was, NDIV-2T)
	s = clampf(s, 0.0, D)
	var ex := eye.x + ux * s - bx
	var ez := eye.z + uz * s - bz
	var r: float = float(k[0]) - (mg if tight else 0.0)
	if ex * ex + ez * ez < r * r:
		var y := lerpf(eye.y, target.y, s / D)
		if y < by + float(k[1]) - (mg if tight else 0.0) and y > by - (0.0 if tight else mg):
			mask_by = KIND_OF[ki]
			return true
	var tx := target.x - bx
	var ty := target.y - (by + float(k[3]))
	var tz := target.z - bz
	var sp: float = k[2]
	if tx * tx + ty * ty + tz * tz < sp * sp:
		mask_by = KIND_OF[ki] + " (contact)"
		return true
	return false


## A formation's creatures by the 32 m cell of their (fixed) offset in it: built once, again only if
## it gains creatures. Who is dead or broken off is checked at the query. Each cell: a PackedInt32Array of ids (their
## offsets read live from the store's _off at the query, as the records' were).
func _blob_index(bi: int, b: Dictionary) -> Dictionary:
	var list: Array = b["creatures"]
	var e = _blob_ix.get(bi)
	if e != null and int(e[0]) == list.size() and e[2] == b:
		return e[1]
	var ix := {}
	for c in list:
		var id: int = c["id"]
		var off: Vector3 = Game.swarm._off[id]
		var key := Vector2i(floori(off.x / _GRID), floori(off.z / _GRID))
		var cell: PackedInt32Array = ix.get(key, PackedInt32Array())
		cell.append(id)
		ix[key] = cell
	_blob_ix[bi] = [list.size(), ix, b]
	return ix


## The same, kept MASK_TTL s per (key) Laser-class and target (fresh if the target moved 6 m, or
## `force`: the last word before a shot). Past MASK_BUDGET fresh checks this tick, the last answer.
func _masked_cached(key: int, eye: Vector3, target: Vector3, self_id: int, force := false) -> bool:
	var e = _mask_cache.get(key)
	if not force:
		if e != null and now < float(e[0]) and (e[2] as Vector3).distance_squared_to(target) < 36.0:
			return e[1]
		if _mask_budget <= 0:
			return e[1] if e != null else true
	_mask_budget -= 1
	if _mask_cache.size() > 512:
		_mask_cache.clear()
	var hm := Hitch.ts()
	var r := masked_line(eye, target, self_id, false, true)
	Hitch.lap_s("ln.mask", hm)
	_mask_cache[key] = [now + MASK_TTL, r, target]
	return r


## Is site i's line onto `target` (a machine's feet + 5 m) stopped, by BETA or by a building? (slot: whose machine, for the cache)
func site_masked(i: int, target: Vector3, slot: int, force := false) -> bool:
	return _stopped(i, target, slot, force) != CLEAR


## BUILDINGS AND WALLS in the line (scripts/laser_solid.gd: what counts, when a body is hidden).
const LaserSolid = preload("res://scripts/laser_solid.gd")
const SOLID_TTL := 0.2  # s an answer's kept (or until the target has moved 6 m)
const SOLID_BUDGET := 16  # lines a tick in all, for new answers; past that the last answer stands
const CLEAR := 0
const BY_BETA := 1
const BY_SOLID := 2
var by_solid := false  # shooter_at's last -1: it was a building or a wall
var _solid := LaserSolid.new()
var _solid_on := false  # (this tick: anything here to hide behind)
var _solid_cache := {}  # Laser-class * 16 + slot -> [until, hidden, target]
var _solid_left := 0
var _solid_ran := false  # an answer was put off (the budget)
var _tops := {}  # slot -> how tall its machine stands now
var _scan_from := {}  # slot -> where shooter_at's look at every site goes on
var solid_us := 0
var solid_looks := 0


func _stopped(i: int, target: Vector3, slot: int, force := false) -> int:
	if i < 0 or i >= sites.size():
		return CLEAR
	var id := _who_id[i]
	if force and _tun != null and _tun.gone(i, slot, target - Vector3(0, 5, 0)):
		return BY_BETA  # (the last look: rock came into the line)
	if _solid_on and _solid_cached(id * 16 + slot, sites[i], target, slot, force):
		mask_by = "building"
		return BY_SOLID  # (first: it costs less than the look through the BETA)
	return BY_BETA if _masked_cached(id * 16 + slot, sites[i], target, id, force) else CLEAR


func _solid_cached(key: int, eye: Vector3, target: Vector3, slot: int, force := false) -> bool:
	var e = _solid_cache.get(key)
	if not force:
		if e != null and now < float(e[0]) and (e[2] as Vector3).distance_squared_to(target) < 36.0:
			return e[1]
		if _solid_left <= 0:
			_solid_ran = true
			return e[1] if e != null else true
	if _solid_cache.size() > 1024:
		_solid_cache.clear()
	var t0 := Time.get_ticks_usec()
	var l0 := _solid.lines
	var r := _solid.hidden(eye, target - Vector3(0, 5, 0), float(_tops.get(slot, 16.0)), e != null and not e[1] and now < float(e[0]) + 1.0)
	_solid_left -= _solid.lines - l0
	solid_looks += 1
	solid_us += Time.get_ticks_usec() - t0
	_solid_cache[key] = [now + SOLID_TTL, r, target]
	return r


const SHOOT_ONE := 6  # shooter_at: this many sites traced one by one before the rest are traced at once

## Which Laser-class has a clear shot at a machine whose feet are at `pos` (its top `top` m over
## them), given `who`, the site whose terrain sight line sees it: `who` itself if its line is clear,
## else another site that sees it with a clear line, else -1 (every line onto it runs through BETA).
## Only a charged one (site_ready): a recharging one sees, it can't fire. Whichever it answers is busy with that
## machine (_busy: it lets the shells by, intercept_shell).
func shooter_at(pos: Vector3, top: float, who: int, slot: int) -> int:
	if who < 0 or who >= sites.size():
		return -1
	by_solid = false
	if _tun != null:
		return _tun.shooter(pos, top, slot)
	_tops[slot] = top
	top = sight_top(top)
	var target := pos + Vector3(0, 5, 0)
	var why := -1
	if site_ready(who):
		why = _stopped(who, target, slot)
		if why == CLEAR:
			return _mark_busy(who)
	var e = _shoot_cache.get(slot)
	if e != null and now < float(e[0]) and (e[1] as Vector3).distance_squared_to(pos) < 36.0 and int(e[3]) == _sites_sig:
		var c := int(e[2])
		if c < sites.size() and (c < 0 or (site_ready(c) and not site_masked(c, target, slot))):
			by_solid = c < 0 and (why == BY_SOLID or (why < 0 and bool(e[4])))
			return _mark_busy(c)
	var best := -1
	var solids := 0
	var bodies := 0
	var from := int(_scan_from.get(slot, 0)) if _solid_on else 0  # (where the budget ran out last time; else from the first)
	var put_off := -1
	if from >= sites.size():
		from = 0
	var one := SHOOT_ONE  # (the first few one by one, most looks end there; then the native sight's every site at once)
	var cs := PackedFloat64Array()
	var opsw := NAN
	for si in sites.size():
		var i := si + from
		if i >= sites.size():
			i -= sites.size()
		if i == who or _site_ready[i] == 0:
			continue  # (recharging)
		if one == 0 and cs.is_empty():
			cs = _ls_ceils(pos.x, pos.z)
			if cs.size() != sites.size():
				one = sites.size()  # (no native sight: one by one to the end)
		var s := 0.0
		if one > 0:
			one -= 1
			s = site_burn(i, pos.x, pos.z)
		else:
			s = cs[i]
			if _site_conf[i] == 0:  # (site_burn's rule for a group nobody has reported)
				if is_nan(opsw):
					opsw = Terrain.height(pos.x, pos.z) + ops_ceiling
				s = maxf(s, opsw)
		if s - top >= pos.y:
			continue  # (this one can't see it, or it's unreported and this is under the ops ceiling)
		_solid_ran = false
		var st := _stopped(i, target, slot)
		if _solid_ran and put_off < 0:
			put_off = i
		if st == CLEAR:
			best = i
			break
		solids += 1 if st == BY_SOLID else 0
		bodies += 1 if st == BY_BETA else 0
	if _solid_on:  # (nothing in any of their lines: from the first again, as ever)
		_scan_from[slot] = 0 if solids == 0 and put_off < 0 else (best if best >= 0 else maxi(put_off, 0))
	by_solid = best < 0 and (why == BY_SOLID or (why < 0 and solids > 0 and bodies == 0))
	# (some not looked at yet: on with them next tick)
	_shoot_cache[slot] = [now + (MASK_TTL if best >= 0 or put_off < 0 else 0.0), pos, best, _sites_sig, by_solid]
	return _mark_busy(best)


## Site i (if any) has a TSF to fire at: it lets the shells by for BUSY_HOLD s (intercept_shell). Returns i.
func _mark_busy(i: int) -> int:
	if i >= 0 and i < _who_id.size():
		_busy[_who_id[i]] = now + BUSY_HOLD
		if _ic == 1:
			_ls.ic_busy(_who_id[i], now + BUSY_HOLD)
	return i


## (host) The other players' machines: each decides its own shot on its own machine, so the host marks the Laser-class
## whose burn ceiling one is over (NOE top: only a machine plainly over its line) busy too, every REMOTE_BUSY_SCAN s.
func _remote_busy_tick(dt: float) -> void:
	_remote_busy_t -= dt
	if _remote_busy_t > 0.0 or remote_eyes.is_empty() or sites.is_empty():
		return
	_remote_busy_t = REMOTE_BUSY_SCAN
	var st := sight_top(body_top(1.0))
	var k := 0
	for r in remote_eyes:
		k += 1
		var b := _ceiling(r.x, r.z)
		if _cw >= 0 and r.y + st > b and r.y > Terrain.height(r.x, r.z) + floor_at(r.x, r.z, body_top(1.0)) \
				and not (_solid_on and _solid_cached(_who_id[_cw] * 16 + 8 + k % 8, sites[_cw], r + Vector3(0, 5, 0), -1)):
			_mark_busy(_cw)


func _mask_report(p: PilotMech, dt: float) -> void:
	if masked != _mask_was:
		_mask_was = masked
		LogBatch.out("LASERMASK %.1f %s  (pos %.0f, %.0f, %.0f agl %.0f, charge %.2f, by %s)" % [now, "MASKED" if masked else "clear", p.pos.x, p.pos.y, p.pos.z, p.agl, charge, mask_by])
	_mask_log_t -= dt
	if _mask_log_t <= 0.0:
		_mask_log_t = 2.0
		if not sites.is_empty() and OS.get_cmdline_user_args().has("--maskbench"):
			var tb := Time.get_ticks_usec()
			for _i in 200:
				_masked_line(sites[0], p.pos + Vector3(0, 5, 0), _who_id[0], false, true)
			var tm := Time.get_ticks_usec()
			for _i in 200:
				Terrain.base_height(p.pos.x + _i, p.pos.z)
			var te := Time.get_ticks_usec()
			var sd := {}
			for _i in 200:
				var _k := sd.has(_i)
				sd[_i] = true
			LogBatch.out("MASKBENCH line %.1f us, base_height %.2f us, dict %.2f us" % [(tm - tb) / 200.0, (te - tm) / 200.0, (Time.get_ticks_usec() - te) / 200.0])
		LogBatch.out("LASERMASK cost: %d checks, mean %.0f us, worst %d us, %.2f ms total; level %d margin %.0f masked %s shots %d" % [
			mask_checks, mask_us / maxf(mask_checks, 1.0), mask_worst, mask_us / 1000.0, level, minf(margin, 9999.0), masked, shots_fired])


## --- THE LASER-CLASS ON OUR MACHINES (lore: the BETA's Laser-class go for advanced technology; the Developer 2026-11-04:
## "laser class can fire on these as per lore (they target advanced tech)", "as long as its LOS") ---
## Installations on the ground (radar and relay masts, gun batteries: SeawallTowers) register a TECH SOURCE here:
##   tech_n() -> int, tech_ok(k) -> bool, tech_top(k) -> Vector3 (its top, world), tech_base(k) -> float (its foot's
##   height), tech_hit(k, eye, at) (one beam on it: the source keeps its own hits to kill, its wreck and its fire).
## Every TECH_TICK s (the host's, from update_player) TECH_SITES live, charged Laser-class sites are looked at in turn
## (the recharging ones aren't in `sites`). A site whose GROUP's gap has run (tech_gap s a group, the first TECH_FIRST
## after it's first seen: a group fires on our machines at that rate however many Laser-class it has, so a herd can't
## erase a ridge in a minute) and that isn't charging on the player looks at up to TECH_TRACES of the targets in range
## (a cursor that walks round them, so every one is looked at in turn): the first whose top it SEES (top above
## site_ceiling: the terrain and the woods, the wall's standing segments, its firing floor, the chaff), with no BETA in
## the beam's way (masked_line), it fires on: the beam (beam(): that Laser-class recharges as after any shot, so one
## busy on a mast isn't on you), aimed as low on it as it sees, and the source takes the hit. No allocation per tick.
## --tech-gap=s: the groups' gap fixed at s (tests).
static var tech_srcs: Array = []
const TECH_TICK := 0.5
static var TECH_GAP: Vector2 = Vector2(BetaKinds.num("laser.fire.targets.installation_gap_min", 12.0), BetaKinds.num("laser.fire.targets.installation_gap_max", 20.0))
static var TECH_ON: bool = BetaKinds.num("laser.fire.targets.installations", 1.0) >= 0.5
const TECH_FIRST := Vector2(3.0, 8.0)
const TECH_SITES := 3
const TECH_TRACES := 4
var tech_gap := TECH_GAP
var tech_shots := 0  # (tests) beams on our installations since the start
var _tech_t := 0.0
var _tech_site := 0
var _tech_cur := 0
var _tech_next := {}  # swarm blob index -> `now` its group may fire on an installation again
var _tech_init := false


func _tech_tick(dt: float) -> void:
	_tech_t -= dt
	if _tech_t > 0.0:
		return
	_tech_t = TECH_TICK
	if not _tech_init:
		_tech_init = true
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--tech-gap="):
				var g := float(a.get_slice("=", 1))
				tech_gap = Vector2(g, g)
	if sites.is_empty():
		return
	var total := 0
	for src in tech_srcs:
		total += int(src.tech_n())
	if total == 0:
		return
	for _n in mini(TECH_SITES, sites.size()):
		_tech_site = (_tech_site + 1) % sites.size()
		var i := _tech_site
		if not site_ready(i):
			continue  # (recharging: in the ceiling, not firing. The Developer 2026-11-18)
		var bi := int(Game.swarm._bl[_who_id[i]])
		var nx = _tech_next.get(bi)
		if nx == null:
			_tech_next[bi] = now + randf_range(TECH_FIRST.x, TECH_FIRST.y)
			continue
		if now < float(nx) or (_charging and seen_by == i):
			continue
		var eye: Vector3 = sites[i]
		var traced := 0
		for _m in total:
			if traced >= TECH_TRACES:
				break
			_tech_cur = (_tech_cur + 1) % total
			var src = null
			var k := _tech_cur
			for s in tech_srcs:
				var n := int(s.tech_n())
				if k < n:
					src = s
					break
				k -= n
			if src == null or not src.tech_ok(k):
				continue
			var top: Vector3 = src.tech_top(k)
			if Vector2(top.x - eye.x, top.z - eye.z).length() > max_range:
				continue
			traced += 1
			var cl := site_ceiling(i, top.x, top.z)
			if top.y <= cl + 1.0:
				continue  # (no sight line: behind the ridge, the wall, the woods, or under its floor)
			var base: float = src.tech_base(k)
			var at := Vector3(top.x, clampf(maxf(cl + 3.0, lerpf(base, top.y, 0.55)), base, top.y), top.z)
			if masked_line(eye, at, _who_id[i], true, true) or (_solid_on and _solid.blocked(eye, at, LaserSolid.LET_WORK)):
				continue
			_tech_next[bi] = now + randf_range(tech_gap.x, tech_gap.y)
			tech_shots += 1
			var from := eye_at(i)  # (drawn from its eyes)
			beam(from, at)
			Net.send_fx("beam", from, at)
			src.tech_hit(k, eye, at)
			break


## Is this Laser-class recharging (it fired within RECHARGE s)?
func recharging(c: Dictionary) -> bool:
	return now < float(_ready_at.get(c["id"], -1.0))


## The same by its id.
func recharging_id(id: int) -> bool:
	return now < float(_ready_at.get(id, -1.0))


## Living Laser-class of a swarm nest group: [alive, recharging].
func nest_state(nest: int) -> Array:
	var n := 0
	var r := 0
	var sw: Swarm = Game.swarm
	for c in sw.lasers:
		var id: int = c["id"]
		if sw._alive[id] != 0 and int(sw.blobs[sw._bl[id]].get("nest", -1)) == nest:
			n += 1
			if recharging_id(id):
				r += 1
	n += Game.swarm.late_pending(nest)  # (THE LATE LASER-CLASS still to come: the group isn't done)
	return [n, r]


## An artillery shell or rocket (Allies' projectiles, the AL rounds, the fleet's bombardment; host), checked late in
## its flight (the Developer 2026-11-18: near its target, not mid-route): only a charged Laser-class within SHELL_REACH
## of it, and not one with a TSF to fire at (_busy: "a TSF close by should be the bigger target").
func intercept_shell(p: Vector3, ord := ORD_SHELL) -> bool:
	return intercept(p, SHELL_REACH, true, ord)


## THE ORDNANCE: what the Laser-class shoot down besides TSFs (a ship is ORD_NONE: no ordnance), and a mod's numbers for it
## (laser.fire.ordnance; each sort's rate x targets.shells: how often a look at one is a try, 1 always). The game's own guided missiles:
## none; a mod's launchers' (ProjectilePass) are let by unless a mod says otherwise.
enum {ORD_NONE = -1, ORD_SHELL, ORD_ROCKET, ORD_CHAFF, ORD_CONTAINER, ORD_MISSILE}
static var ORD_RATE: PackedFloat64Array = PackedFloat64Array([BetaKinds.num("laser.fire.targets.shells", 1.0),
	BetaKinds.num("laser.fire.ordnance.rockets", 1.0), BetaKinds.num("laser.fire.ordnance.chaff_shells", 1.0),
	BetaKinds.num("laser.fire.ordnance.containers", 1.0), BetaKinds.num("laser.fire.ordnance.missiles", 0.0)])
static var ORD_REST: float = BetaKinds.num("laser.fire.ordnance.rest", 1.0)  # x its rest after a shot at one
static var ORD_LOW: float = BetaKinds.num("laser.fire.ordnance.low", 0.0)  # m over the ground: none lower is fired at
static var ORD_ENV: bool = BetaKinds.num("laser.fire.ordnance.envelope", 1.0) >= 0.5  # the firing envelope counts for it as for a TSF
static var ORD_BODIES: bool = BetaKinds.num("laser.fire.ordnance.bodies", 1.0) >= 0.5  # BETA in the way hold the fire
static var INTERCEPT_TRACES: int = roundi(BetaKinds.num("laser.fire.ordnance.tries", 4.0))  # sight lines at most, a look


## Does a look at this sort try at all (its rate, `r`)? No die is thrown for always or never.
static func _roll(r: float) -> bool:
	return r >= 1.0 or (r > 0.0 and randf() < r)


## A shell (or rocket) over the Laser-class (Allies' projectiles, host): the nearest charged Laser-class
## that can see it with a clear line (no BETA in it: masked_line) burns it down (and must recharge); none can: it flies on. Each Laser-class is its own
## gun here (a far nest isn't one site), at most INTERCEPT_TRACES sight lines per shell.
## `reach`: only Laser-class within this flat distance of it (and max_range); `spare_busy`: it's a shell, and one busy with a TSF
## (_busy) lets it by. A shell: intercept_shell. `ord`: which sort (ORD_*).
## WHICH ONE is worked out in C++ (LaserSight.ic_pick, the host's; perf 2026-12-24) or here (_pick_gd: no dll, a guest, --intercept=gd): the
## same answer; --intercept-parity asks both and compares (INTERCEPT PARITY).
func intercept(p: Vector3, reach := INF, spare_busy := false, ord := ORD_NONE) -> bool:
	if ord == ORD_NONE and spare_busy:
		ord = ORD_SHELL
	var open := true
	if ord >= 0:
		if ord != ORD_SHELL and not _roll(ORD_RATE[ord]):
			return false
		open = _roll(ORD_RATE[ORD_SHELL])
		if not open and not _cf_on:
			return false
		if ORD_LOW > 0.0 and p.y - (Terrain.base_height(p.x, p.z) if _tun == null else _tun.floor_y(p)) < ORD_LOW:
			return false
	var r := minf(max_range, reach)
	var fl := (IC_ASLEEP if ignore_asleep else 0) | (IC_BUSY if spare_busy and TSF_FIRST else 0) | (IC_OPEN if open else 0) \
		| (IC_NO_MASK if _no_mask or (ord >= 0 and not ORD_BODIES) else 0) | (IC_NO_ENV if ord >= 0 and not ORD_ENV else 0) | (IC_LOG if _intercept_log or _ic_par else 0)
	var cid := _pick(p, r, fl)
	if _intercept_log:
		_ic_note(r)
	if cid < 0:
		return false
	var sw: Swarm = Game.swarm
	_shot(cid, ORD_REST if ord >= 0 else 1.0)
	_irradiate(cid, FIRE_LEAD, FIRE_AFTER)  # (its eyes flare with the shot)
	if cid < TUN_ID:
		reveal_blob(int(sw._bl[cid]), "fired")  # (reveal on fire: a shell burned gives its group away)
	if _intercept_log and cid < TUN_ID:
		var cw := _where(sw, cid)
		LogBatch.out("INTERCEPT %.1f Laser-class #%d (%.0f m off) burns a shell at %.0f m (%d recharging)" % [now, cid, Vector2(cw.x - p.x, cw.z - p.z).length(), p.y, _ready_at.keys().filter(func(id): return now < float(_ready_at[id])).size()])
	var from := LaserTell.eye_of(_rec(cid))  # (drawn from its eyes; the rule above used the firing eye)
	beam(from, p, null, false)
	Net.send_fx("beam", from, p)
	return true


const IC_ASLEEP := 1  # (LaserSight's own: a formation asleep isn't there)
const IC_BUSY := 2  # one busy with a TSF lets it by
const IC_OPEN := 4  # those with no say of their own take it (_own CF_SHELLS)
const IC_NO_MASK := 8
const IC_NO_ENV := 16
const IC_LOG := 32  # count them all
## The last pick's: which of the nearest, how many there were; those within reach left out: busy, recharging, asleep; of the nearest: below its
## sight line, masked by BETA.
var _ic_rep := PackedInt32Array([-1, 0, 0, 0, 0, 0, 0])
var _ic := 0  # the native pick: 0 not asked yet, 1 on, -1 off
var _ic_par := "--intercept-parity" in OS.get_cmdline_user_args()
var _ic_sw = null  # whose Laser-class it has, and how many
var _ic_n := -1
var _ic_cf := false
var ic_cmp := [0, 0, 0]  # (--intercept-parity: picks compared, of them a hit, different)


func _ic_start() -> void:
	_ic = -1
	if not _ls_tried:
		_ls_start()
	if _ls == null or "--intercept=gd" in OS.get_cmdline_user_args():
		LogBatch.out("LASER INTERCEPT: GDScript")
		return
	if not _ls.has_method("ic_bind"):
		LogBatch.out("LASER INTERCEPT: GDScript (the native swarm dll has no ic_bind: tools/build_native.sh)")
		return
	var kr := PackedFloat64Array()
	var kh := PackedFloat64Array()
	for k: String in KIND_OF:
		kr.append(float(Swarm.KINDS[k]["r"]))
		kh.append(float(Swarm.KINDS[k]["h"]))
	if _ls.ic_bind({"TRIES": INTERCEPT_TRACES, "EYE": EYE, "MASK_TOP": MASK_TOP, "MASK_END": MASK_END, "MASK_STEP": MASK_STEP, "MASK_REACH": MASK_REACH,
			"WIDE": BODY_WIDE, "CONTACT": BODY_NEAR, "MARGIN": BODY_M, "KR": kr, "KH": kh, "LATCHED": Swarm.F_LATCHED, "SP": Swarm.X_SP}):
		_ic = 1
	LogBatch.out("LASER INTERCEPT: %s" % ("native" if _ic == 1 else "GDScript (ic_bind failed)") + (" (the parity test: both run, compared)" if _ic_par else ""))


## The native pick's list of the Laser-class, given again when it has grown (or a test cleared the rests: _ic_n = -1).
func _ic_list(sw: Swarm) -> void:
	_ic_sw = sw
	_ic_n = sw.lasers.size()
	var ids := PackedInt32Array()
	var own := PackedByteArray()
	var thru := PackedByteArray()
	for c in sw.lasers:
		var id: int = c["id"]
		ids.append(id)
		var o := _own(id, CF_SHELLS, NAN)
		own.append(2 if is_nan(o) else (1 if o >= 0.5 else 0))
		thru.append(1 if _body_any and _shoots_through(id) else 0)
	_ls.ic_list(sw, ids, own, thru)  # (first: a new swarm's drops every rest it had)
	for id in ids:
		_ls.ic_ready(id, float(_ready_at.get(id, -1.0)))
		_ls.ic_busy(id, float(_busy.get(id, -1.0)))
	for bi: int in _gap_until:
		_ls.ic_gap(bi, float(_gap_until[bi]))


## The Laser-class that burns what's at `p` (its id; -1: none), of those within `r` m flat; `fl`: IC_*. Changes nothing.
func _pick(p: Vector3, r: float, fl: int) -> int:
	if _tun != null:
		return _tun.pick(p, r, fl)
	var sw: Swarm = Game.swarm
	if _ic == 0:
		_ic_start()
	if _ic != 1 or not sw.authority or sw._gin.size() < sw._alive.size():
		return _pick_gd(p, r, fl)
	if _ic_sw != sw or _ic_n != sw.lasers.size():
		_ic_list(sw)
	var stun := PackedInt32Array()
	for id: int in sw._blade_stuns:
		if sw.blade_stunned(id):
			stun.append(id)
	var wet := PackedByteArray()
	if SeawallSite.current != null:
		for c in sw.lasers:
			var w := _where(sw, c["id"])
			wet.append(1 if sw._alive[c["id"]] != 0 and Vector2(w.x - p.x, w.z - p.z).length() < r and Terrain.water_depth(w.x, w.z) > 0.2 else 0)
	var chaff = Game.chaff if Game.chaff != null and not (Game.chaff.clouds as Array).is_empty() else null
	var solid := _solid.any()
	var from := 0
	var hazed := 0
	var id := -1
	while true:
		id = _ls.ic_pick(p, r, now, fl, from, wet, stun, _ls_hts(), Terrain.heights, _ls_env_now())
		if id == -2:
			return _pick_gd(p, r, fl)  # (it couldn't: the script's)
		if id < 0 or (chaff == null and not solid):
			break
		var w := _where(sw, id)
		var eye := Vector3(w.x, Terrain.base_height(w.x, w.z) + EYE, w.z)
		if not (chaff != null and chaff.blocks(eye, p)) and not (solid and _solid.blocked(eye, p, LaserSolid.LET_WORK)):
			break
		hazed += 1
		from = _ls.ic_report()[0] + 1
	if fl & IC_LOG:
		_ic_rep = _ls.ic_report()
		_ic_rep[5] += hazed
	if _ic_par:
		var rep := _ic_rep
		var g := _pick_gd(p, r, fl)
		ic_cmp[0] += 1
		ic_cmp[1] += 1 if id >= 0 else 0
		if g != id or (chaff == null and not solid and rep != _ic_rep):
			ic_cmp[2] += 1
			if ic_cmp[2] <= 20:
				LogBatch.out("INTERCEPT PARITY differs at %s: native %d %s, script %d %s" % [p, id, rep, g, _ic_rep])
	return id


## The same in GDScript.
func _pick_gd(p: Vector3, r: float, fl: int) -> int:
	var cd := PackedFloat64Array()  # the nearest INTERCEPT_TRACES charged ones, nearest first: how far,
	var cid_of := PackedInt32Array()  # ... and which (no list of all of them to sort: perf 2026-12-24)
	var full := fl & IC_LOG != 0  # (--interceptlog: why the ones within reach were left out)
	var skip_asleep := fl & IC_ASLEEP != 0
	var skip_busy := fl & IC_BUSY != 0
	var open := 1.0 if fl & IC_OPEN else 0.0
	var busy_n := 0
	var rest_n := 0
	var sleep_n := 0
	var sw: Swarm = Game.swarm
	var alive := sw._alive
	var blob_of := sw._bl
	var det := sw._det
	var at := sw._pos
	var off := sw._off
	var lbi := -1
	var bp := Vector3.ZERO
	var asleep := false
	var held := false  # (GROUP_GAP)
	for c in sw.lasers:
		var id: int = c["id"]
		if alive[id] == 0:
			continue
		var bi: int = blob_of[id]
		if bi != lbi:
			lbi = bi
			var b: Dictionary = sw.blobs[bi]
			bp = b["pos"]
			asleep = skip_asleep and b.get("asleep", false)
			held = GROUP_GAP > 0.0 and now < float(_gap_until.get(bi, -1.0))
		var w: Vector3 = at[id] if det[id] != 0 else bp + off[id]  # (_where)
		var d := Vector2(w.x - p.x, w.z - p.z).length()
		if d >= r or (cd.size() == INTERCEPT_TRACES and d >= cd[INTERCEPT_TRACES - 1] and not full):
			continue  # (out of reach, or as many nearer ones already)
		if held or recharging_id(id) or sw.blade_stunned(id):
			rest_n += 1
			continue
		if asleep:
			sleep_n += 1
			continue
		if SeawallSite.current != null and Terrain.water_depth(w.x, w.z) > 0.2:
			continue  # (still in the water: THE SEAWALL)
		if (_own(id, CF_SHELLS, open) if _cf_on else open) < 0.5:
			continue  # (a mod's: it lets shells by)
		if skip_busy and now < float(_busy.get(id, -1.0)):
			busy_n += 1  # (a TSF over its line: the bigger target, the Developer 2026-11-18)
			continue
		var k := cd.size()
		while k > 0 and cd[k - 1] > d:
			k -= 1
		if k < INTERCEPT_TRACES:
			cd.insert(k, d)
			cid_of.insert(k, id)
			if cd.size() > INTERCEPT_TRACES:
				cd.resize(INTERCEPT_TRACES)
				cid_of.resize(INTERCEPT_TRACES)
	var solid := _solid.any()
	var under_n := 0
	var masked_n := 0
	var got := -1
	for k in cd.size():
		var cid := cid_of[k]  # (its id)
		var w := _where(sw, cid)
		var eye := Vector3(w.x, Terrain.base_height(w.x, w.z) + EYE, w.z)
		# Its own escort beside it never masks a shell high in the sky (`tight`: a body masks only what
		# truly passes through it). With the margins round every body (MASK_MH / MASK_MV: they keep a
		# pilot fighting among the BETA from being shot through them) the Tank-class standing a few
		# metres from a Laser-class counted as in the beam's path at the Laser-class's own eye height:
		# from 2026-10-10 (70ad3474) a fire mission's shells were "masked" 170 times in 175 looks and a
		# barrage drew 2-6 beams instead of the sky lighting up (2026-10-19, --interceptlog / --artylog).
		# (the chaff: the very line up to the shell through a cloud, its height counted for the AL rounds' high ones
		# (Chaff.blocks): one burst over a group blinds it to what comes after; one shot down high and short doesn't)
		var line := _ceiling_from_gd(eye, p.x, p.z, 1.0, false, false) if fl & IC_NO_ENV else ceiling_from(eye, p.x, p.z, 1.0, false)
		if p.y <= line or (Game.chaff != null and Game.chaff.blocks(eye, p)):
			under_n += 1
		elif not (fl & IC_NO_MASK) and masked_line(eye, p, cid, true, true):
			masked_n += 1
		elif solid and _solid.blocked(eye, p, LaserSolid.LET_WORK):
			under_n += 1  # (a building or a wall in the line)
		else:
			got = k
			break
	_ic_rep = PackedInt32Array([got, cd.size(), busy_n, rest_n, sleep_n, under_n, masked_n])
	return cid_of[got] if got >= 0 else -1


## (--interceptlog) Why each of the nearest charged Laser-class didn't burn it, counted (the ARTY lines).
func _ic_note(r: float) -> void:
	var add := func(why: String, n: int) -> void:
		if n > 0:
			icpt_why[why] = int(icpt_why.get(why, 0)) + n
	if _ic_rep[1] == 0:
		var near_n := {}
		if _ic_rep[3] > 0:
			near_n["recharging"] = _ic_rep[3]
		if _ic_rep[4] > 0:
			near_n["asleep"] = _ic_rep[4]
		add.call("all in reach busy with a TSF" if _ic_rep[2] > 0 else ("none charged in range" + (" " + str(near_n) if not near_n.is_empty() else " (none within %.0f m)" % r)), 1)
	add.call("below its sight line (terrain)", _ic_rep[5])
	add.call("masked by BETA", _ic_rep[6])


## Draw a beam from a Laser-class to a target: it lances out, holds a moment, then is gone.
## track: a machine (anything with `pos`) the beam stays on while it burns (it went up in it).
## mark: the Laser-class nearest `site` recharges (false: the caller already marked which one).
## For Warmup: the beam layers every shot shares (_beam_res).
static func warm_items() -> Array:
	if _beam_res.is_empty():
		_beam_res = _make_beam_res()
	if _fine_res.is_empty():
		_fine_res = _make_fine_res()
	return [[_beam_res[0][0], _beam_res[0][1], false], [_beam_res[1][0], _beam_res[1][1], false],
		[_fine_res[0][0], _fine_res[0][1], false], [_fine_res[1][0], _fine_res[1][1], false]] + HeatHaze.warm_items()


## The beam's two layers (the red glow and the white-hot core): [cylinder, material] each, made
## once and shared by every beam (a barrage burns dozens of shells a second: no mesh or material
## built per shot).
static var _beam_res: Array = []


static func _make_beam_res() -> Array:
	var out := []
	for layer in [[2.2, Color(1.0, 0.1, 0.05, 0.45)], [0.9, Color(1.0, 0.75, 0.7, 1.0)]]:
		var cyl := CylinderMesh.new()
		cyl.top_radius = layer[0]
		cyl.bottom_radius = layer[0]
		cyl.height = 1.0
		cyl.radial_segments = 6
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		mat.albedo_color = layer[1]
		mat.disable_fog = true
		out.append([cyl, mat])
	return out


## The Laser-class's own beam (the Developer 2026-11-04: "a more refined beam ... so its not quite so chunky,
## looks like it could come out of their eye"): eye-sized, a white-hot core in a thin red glow, held to a
## hairline on screen at any range (shaders/laser_beam.gdshader). The heavy layers above stay the Heavy
## Laser-class's (a width or a tint) and the chaff's refracted rays'.
static var _fine_res: Array = []
const FINE := [[0.55, 3.0, Color(1.0, 0.12, 0.05, 0.5)], [0.16, 1.3, Color(1.0, 0.82, 0.75, 1.0)]]  # [radius m, at least px, colour]


static func _make_fine_res() -> Array:
	var out := []
	var sh := load("res://shaders/laser_beam.gdshader") as Shader
	for layer in FINE:
		var cyl := CylinderMesh.new()
		cyl.top_radius = 1.0
		cyl.bottom_radius = 1.0
		cyl.height = 1.0
		cyl.radial_segments = 8
		cyl.rings = 0
		var mat := ShaderMaterial.new()
		mat.shader = sh
		mat.set_shader_parameter("radius_m", layer[0])
		mat.set_shader_parameter("min_px", layer[1])
		mat.set_shader_parameter("colour", layer[2])
		out.append([cyl, mat])
	return out


## width: the beam's thickness (1 the Laser-class's: its fine beam, _fine_res); tint: a colour worked into it (a: how much: the Heavy
## Laser-class's deeper red over the core, HeavyLaser), with an extra halo of it round the outside.
func beam(site: Vector3, target: Vector3, track = null, mark := true, width := 1.0, tint := Color(0, 0, 0, 0)) -> void:
	FlightRecorder.note(FlightRecorder.EV_BEAM, site, target)  # (every machine draws its beams here: the replays have them)
	last_beam_t = now  # (THE BARK CONTEXT: "laser_fired", BarkContext.laser_fired_ago)
	if track == null and _tun == null and target.y - Terrain.height(target.x, target.z) > SKY_SHOT_AGL:
		sky_shot_t = now  # (a beam up into the sky at no machine: a shell, a rocket, a bomber: StorySortie's window call)
	if mark:
		_fired_near(site)
	else:
		shots_fired += 1
	if is_instance_valid(Game.laser_audio):
		Game.laser_audio.beam(site, target)  # BWAAAA (LaserAudio)
	var length := site.distance_to(target)
	var pivot := Node3D.new()
	var y := (target - site).normalized()
	var x := y.cross(Vector3.UP).normalized()
	pivot.transform = Transform3D(Basis(x, y, x.cross(y)), site)
	pivot.scale = Vector3(1, 0.001, 1)
	add_child(pivot)
	if _beam_res.is_empty():
		_beam_res = _make_beam_res()
	var layers: Array = _beam_res
	if tint.a <= 0.0 and width == 1.0:
		if _fine_res.is_empty():
			_fine_res = _make_fine_res()
		layers = _fine_res
	elif tint.a > 0.0:
		layers = []
		for layer in _beam_res:
			var m2 := (layer[1] as StandardMaterial3D).duplicate() as StandardMaterial3D
			var c: Color = m2.albedo_color
			m2.albedo_color = Color(c.lerp(tint, tint.a * 0.6), c.a)
			layers.append([layer[0], m2])
		var halo := CylinderMesh.new()
		halo.top_radius = 3.6
		halo.bottom_radius = 3.6
		halo.height = 1.0
		halo.radial_segments = 6
		var hm := (_beam_res[0][1] as StandardMaterial3D).duplicate() as StandardMaterial3D
		hm.albedo_color = Color(tint.r, tint.g, tint.b, 0.22 * tint.a)
		layers.append([halo, hm])
	if HeatHaze.on():
		layers = layers + [HeatHaze.beam_layer()]  # (HEAT HAZE: the air shimmering round it while it burns, fading as it thins)
	for layer in layers:
		var beam := MeshInstance3D.new()
		beam.mesh = layer[0]
		beam.position = Vector3(0, 0.5, 0)
		beam.material_override = layer[1]
		beam.scale = Vector3(width, 1.0, width)
		pivot.add_child(beam)
	var tw := create_tween()
	if track != null:
		# Held on the machine through the lance-out and the burn: re-aimed and re-lengthened every
		# frame (this owns the beam's length; the tween only its width).
		var t0 := Time.get_ticks_msec()
		var up := _beam_up
		var stay := func(_k: float) -> void:
			if not is_instance_valid(pivot) or not is_instance_valid(track):
				return
			var tp: Vector3 = track.pos + up
			var yy := (tp - site).normalized()
			var xx := yy.cross(Vector3.UP).normalized()
			var sc := pivot.scale
			var grow := clampf((Time.get_ticks_msec() - t0) / (BEAM_TIME * 1000.0), 0.0, 1.0)
			pivot.transform = Transform3D(Basis(xx, yy, xx.cross(yy)), site)
			pivot.scale = Vector3(sc.x, maxf(site.distance_to(tp) * grow, 0.001), sc.z)
		pivot.scale = Vector3(1, 0.001, 1)
		var tt := create_tween()
		tt.tween_method(stay, 0.0, 1.0, BEAM_TIME + 0.85)
		tw.tween_interval(BEAM_TIME + 0.35)
		tw.tween_property(pivot, "scale:x", 0.05, 0.5).set_ease(Tween.EASE_IN)
		tw.parallel().tween_property(pivot, "scale:z", 0.05, 0.5).set_ease(Tween.EASE_IN)
	else:
		tw.tween_property(pivot, "scale", Vector3(1, length, 1), BEAM_TIME)
		tw.tween_interval(0.35)  # it burns where it struck (it doesn't follow the falling machine)...
		tw.tween_property(pivot, "scale", Vector3(0.05, length, 0.05), 0.5).set_ease(Tween.EASE_IN)  # ...then thins and fades out
	tw.tween_callback(pivot.queue_free)
