class_name HeavyLaser
extends Node3D
## The Heavy Laser-class BETA (重光線級; the Developer 2026-10-18; tools/blender/heavy_laser_v1.py): 21 m of glowing
## sacs on two human legs, one great eye on top, its cooling wings streaming off it, a tail behind. Drawn on its own
## (shaders/heavy_laser.gdshader on its VAT pack, assets/beta/vat/heavy_laser_*, and the far stand-in past FAR_AT),
## as the Fort-class is: a handful on a map, not a herd.
##
## It stands still (turning slowly to face what it's after) and fires its eye's laser:
##   - at anything above the deck (DECK m over the ground) out to RANGE_HIGH - ultra long ranged (the lore: past
##     100 km; the game's terrain and the Earth's curve stop it sooner) - and, lower down, at a TSF within RANGE_LOW
##     (the Developer: "we still want them a threat against TSFs, just not as much as the smaller lower down ones");
##   - only down a clear line of sight over the terrain (sight);
##   - CHARGE_T to charge (its body heaving, the wings flaring, the eye flaring: the cycle "charge"): break its line
##     of sight or get below the deck past its low range before it's done and the shot goes where you were; still
##     in it, burned (you: LastResort.lasered, the cockpit's laser death; a wingman: Wingman.lasered);
##   - then COOLDOWN (45 s, the Developer; the lore's 36) from that shot before the next charge; between, it vents
##     (the cycle "vent") and idles.
## Its beam is the Laser-class's (LaserNet.beam), the same red, only heavier: much thicker, hotter in the core and with
## a deep red halo round it (BEAM_W, BEAM_TINT; the Developer 2026-10-25: "not a purple laser", Muv-Luv's lasers aren't).
## Its hide shrugs off light rounds (HIDE_K for anything under HEAVY_DMG a hit); its eye is the weak spot (EYE_K:
## the rifles count there). BODY_HP; killed, it plays its death and stays where it fell.
## Its charge on you: the red priority brackets on it, HEAVY LASER IRRADIATION and the charge's bar on the HUD
## (draw_hud) and a rising tone.
## Nothing above HEIGHT_CAP over the ground (the lore's ~500 m; the Developer 2026-10-18: "maybe make it like 100
## metres? note to change later after play testing").
## The Type-79 (sword_cut, SwordCqb's cuts): SWORD_DMG a cut anywhere on it, and through its eye it's dead.
## Missions place them ("heavy_lasers": [{"at": "<terrain point>"} | {"x", "z"}], main.gd), in order: idx.
## Online the host decides (charges, shots, hp: authority); it tells the rest by Net fx "hl" (a: (idx, state,
## target slot), b: the aim; state 4 a shot that hit: the victim's own machine burns it). A client's rounds and cuts
## go to the host as fx "hlhit" (a: (idx, damage, eye 1/0)), applied there; a client draws its own hits' flash.

## ITS FIRING FROM MODS (0.7.12): the numbers below read with BetaKinds.num are data/beta_kinds.json's heavy_laser.fire (docs/MODDING.md "The
## lasers"), read once; each fallback is the game's. The deck in the HUD's ceiling and the wing's (deck_cap) is made of the same ones.
static var DECK: float = BetaKinds.num("heavy_laser.fire.ceiling.deck", 30.0)  # m over the ground: above this, it reaches you as far as it can see
static var HEIGHT_CAP: float = maxf(BetaKinds.num("heavy_laser.fire.ceiling.height_cap", 100.0), DECK)  # m over the ground: above this, out of its reach (provisional: playtest)
static var RANGE_HIGH: float = BetaKinds.num("heavy_laser.fire.range", 40000.0)
const LaserTunnels = preload("res://scripts/laser_tunnels.gd")
const RANGE_LOW_GAME := 3000.0
static var RANGE_LOW: float = BetaKinds.num("heavy_laser.fire.low_range", RANGE_LOW_GAME)  # m: under the deck, a TSF this close in its sight is a target too
static var CHARGE_T: float = BetaKinds.num("heavy_laser.fire.charge_s", 4.0)
const FIRE_T := 3.0
const VENT_T := 3.0
static var COOLDOWN: float = BetaKinds.num("heavy_laser.fire.cooldown_s", 45.0)
static var COOL_SPREAD: float = BetaKinds.num("heavy_laser.fire.cooldown_spread_s", 0.0)  # up to this much more, at random (the host's)
static var DROP_T: float = BetaKinds.num("heavy_laser.fire.drop_s", 0.0)  # its charge given up once its target has been out of its sight this long (0 never: it fires where they were)
static var DAMAGE: float = BetaKinds.num("heavy_laser.fire.damage", LaserNet.KILL_DMG)  # on a TSF: from LaserNet.KILL_DMG dead at once, less off its hull (LaserNet.scorch)
static var FIRST_COOL: float = BetaKinds.num("heavy_laser.fire.first_s", 3.0)  # s before it can first charge (a scene's start)
const BEAM_W := 2.6
const BEAM_TINT := Color(1.0, 0.24, 0.08, 0.7)  # (the Laser-class's own red family: was a violet, 0.75 / 0.25 / 1.0)
static var BODY_HP: float = BetaKinds.num("heavy_laser.hp", 600.0)  # (BETA KINDS: data/beta_kinds.json, as the three below)
static var HEAVY_DMG: float = BetaKinds.num("heavy_laser.armour.heavy_dmg", 5.0)  # a hit this hard (the 57 mm, the 120 mm) takes full effect on its hide
static var HIDE_K: float = BetaKinds.num("heavy_laser.armour.hide_k", 0.25)  # of a lighter round's damage on its hide
static var SOAK: Vector2 = BetaKinds.soak_of("heavy_laser")  # (BETA ARMOUR: a mod's flat soak off each hit, _take; not a kill through the eye)
static var EYE_K: float = BetaKinds.num("heavy_laser.armour.eye_k", 5.0)  # x a round's damage in its eye (the weak spot: the 36 mm kills it from close in, ~2 s of both guns on it; the Developer 2026-11-05: "vulnerable in its eye to 36mm ... close range work can get the job done but obviously, risky"; was 2)
const TURN_V := 0.15  # rad/s
const FAR_AT := 2500.0  # m: past this the far stand-in
const EYE_FWD := 2.6  # m in front of the eye's centre: where the beam leaves it
const TORSO := Vector3(0, 13, 0)
const SWORD_DMG := 220.0  # a Type-79 cut on its body (three or so to kill)
const SWORD_EYE_R := 3.4  # m round its eye's centre: a cut through there kills it
## ITS SIGHT (list item 20, a player 2026-12-20: "shoots through terrain and THE SEAWALL"): the ground under its line every
## SIGHT_STEP m (was 40: a crest or a lip between two samples went unseen), only its own LET_EYE m and the target's last LET_END m
## let off (were 40 / 30: it saw out past a lip at its feet, and a crest right in front of you was no cover); THE SEAWALL's
## concrete exactly (SeawallSite.cut); the hard props (hard_block). On what it's after, during the charge, every TRACK_DT s.
const SIGHT_STEP := 20.0
const SIGHT_N := 512
const LET_EYE := 10.0
const LET_END := 12.0
static var NEAR_EYE: float = BetaKinds.num("heavy_laser.fire.sight.near_eye", LET_EYE)  # (its own line's two: the fort-laser and the convoys ask sight() with the game's)
static var NEAR_END: float = BetaKinds.num("heavy_laser.fire.sight.near_target", LET_END)
static var TRACK_DT: float = BetaKinds.num("heavy_laser.fire.sight.look_s", 0.25)
static var GROUND: bool = BetaKinds.num("heavy_laser.fire.sight.ground", 1.0) >= 0.5  # the ground and THE SEAWALL hide you
static var BUILDINGS: bool = BetaKinds.num("heavy_laser.fire.sight.buildings", 1.0) >= 0.5  # the hard props do
static var BODIES: bool = BetaKinds.num("heavy_laser.fire.sight.bodies", 0.0) >= 0.5  # BETA in its line hold its fire (LaserNet.masked_line, the bodies as they are)
## WHOM: a TSF counts as so many times nearer (0: never one of them); those above the deck before the rest; ships at all, and before every TSF.
static var WANT_PLAYERS: float = BetaKinds.num("heavy_laser.fire.targets.players", 1.0)
static var WANT_WING: float = BetaKinds.num("heavy_laser.fire.targets.wing", 1.0)
static var FLYERS_FIRST: bool = BetaKinds.num("heavy_laser.fire.targets.flyers_first", 1.0) >= 0.5
static var SHIPS: bool = BetaKinds.num("heavy_laser.fire.targets.ships", 1.0) >= 0.5
static var SHIPS_FIRST: bool = BetaKinds.num("heavy_laser.fire.targets.ships_first", 0.0) >= 0.5
const ST_CODE := {"idle": 0, "charge": 1, "fire": 2, "vent": 3, "dead": 5}
## THE SHIP KILLER (REFUGEE EXTRACTION by sea, the Developer 2026-10-23: "heavy laser class (ship killers)"): with a
## source of ships (ship_src: scripts/evac_pressure.gd, hl_ships() -> [[i, pos, aboard]], hl_ship_ok(i), hl_ship_pos(i),
## hl_charging(i), hl_spoiled(i), hl_sink(i)), a ship in its sight is the target it wants after a TSF above the deck: a
## slower charge on it (CHARGE_SHIP s: its bar on the HUD, the evacuation's alert), SPOIL of damage into it meanwhile
## spoils the shot (it vents), the hit sinks the ship with everyone aboard, then COOL_SHIP s.
## A ship is a ShipMark (slot SHIP_SLOT + its index on the wire).
static var CHARGE_SHIP: float = BetaKinds.num("heavy_laser.fire.targets.ship_charge_s", 12.0)
const COOL_SHIP_GAME := 160.0
static var COOL_SHIP: float = BetaKinds.num("heavy_laser.fire.targets.ship_cooldown_s", COOL_SHIP_GAME)  # (measured 2026-10-23: at 110 s an unchallenged one sank six of a sortie's eight ships)
static var SPOIL: float = BetaKinds.num("heavy_laser.fire.targets.ship_spoil", 30.0)
const SHIP_SLOT := 1000
static var ship_src: Object = null
## (a mission's "heavy_ship" {"cool", "hits"} (REFUGEE (NEW), the Developer 2026-11-02: "about a 45 second cooldown between
## shots to give players a chance to rescue ships"; 3 hits to sink): main._spawn_heavy_lasers sets them every mission)
static var cool_ship := COOL_SHIP
static var ship_hits := 1
## (a mission's "heavy_ship" "first", OPERATION: BEACHHEAD, the Developer 2026-11-09: "should fire on the ships here rather than me, they
## prioritise targets on threat and complexity": any ship in its sight comes before every TSF, except that one that's been hurting it
## (a hit in the last THREAT_T s) turns it on the nearest TSF it can burn)
static var ships_first := false
const THREAT_T := 15.0
var _hit_t := -100.0  # (the host's: when it last took damage)
## (THE WALL BURNERS, THE SEAWALL's later ones, a "heavy_raise" entry's "wall": ship_src.hl_wall() before ships and TSFs, except that
## one that's been hurting it turns it on the nearest TSF it can burn, as ships_first's)
var wall_first := false
var _rise_t := 0.0  # s left of its coming up out of the surf ("rise": drawn from under the ground, unseen till then)
var _rise_s := 0.0
const RISE_M := 26.0
static var HUNTED_S := _hunted_arg()  # (tests: --hl-hunted=s: every one dead s seconds after it comes up, as if the flight had hunted it down)
var ships_fired := false  # (it has fired on a ship: StorySortie's hunt goes for it)


class ShipMark extends RefCounted:
	var i := 0
	var pos := Vector3.ZERO


static var all: Array[HeavyLaser] = []
var marked := false  # (StrainWatch: confirmed in flight: its brackets at any range)
var _spoil := 0.0
var _pick_t := 0.0
var _track_t := 0.0  # (its charge: the next sight check on what it's after, TRACK_DT)
var _track_ok := false
var _lost_t := 0.0  # s its target has been out of its sight (DROP_T)

var m
var pos := Vector3.ZERO
var yaw := 0.0
var vat := {}
var _cyc := {}
var _len := {}
var _eye := Vector3(-1.4, 18.9, -3.0)
var body: MeshInstance3D
var far_mi: MeshInstance3D
var _mat: ShaderMaterial
var state := "idle"  # idle | charge | fire | vent | dead
var st := 0.0
var cool := FIRST_COOL
var target: Object = null
var aim := Vector3.ZERO  # where the charge is aimed (the target's place, followed while it's in sight)
var hp := BODY_HP
var _hurt := 0.0
var _thud_t := -1.0  # (its hide's last thud: a light round's soaked hit, rate-capped)
var _idle_u := 0.0
var _beep: AudioStreamPlayer
var _beep_t := 0.0
var _log := false
var t := 0.0
var idx := 0  # its place in `all` (the same on every machine: the mission's order)
var _sword_t := -10.0
const HITS_LOG_S := 3.0
var _hits_t := -100.0  # (this pilot's hits on the log: once in HITS_LOG_S at most, _log_hits)
var _hits := {"hide": Vector2.ZERO, "eye": Vector2.ZERO}  # part -> (hits, damage) since the last line
var _hits_new := false
var _my_hit_t := -100.0  # (this machine's pilot's last hit on it: the AWARDS' credit for its death, scripts/awards.gd)


func _init(main, at: Vector3, face_yaw: float) -> void:
	m = main
	pos = at
	yaw = face_yaw
	name = "HeavyLaser"
	_log = "--hllog" in OS.get_cmdline_user_args() or m.shots_dir != ""


static var _warm_keep: Array = []
static var _whoop_wav: AudioStreamWAV


static func _whoop_shared() -> AudioStream:
	# (THE TARGETING TONE, the Developer 2026-12-09 #9 "do new heavy laser targeting sound warning": a recorded threat-warning
	# chirp, repeated faster and higher to the shot (_beep_tick); the synthesized whoop if the file's missing)
	if _whoop_wav == null:
		_whoop_wav = load(TARGETING_SFX) if ResourceLoader.exists(TARGETING_SFX) else _whoop(0.42)
	return _whoop_wav
const TARGETING_SFX := "res://audio/sfx/hl_targeting.wav"


## A mission's held-back Heavy Laser-class (main.gd's _hl_held, up on the story's "heavy_go"): its VAT pack, textures and warning sound read in the
## load, not on the cue's frame (the Developer's 258 ms hitch at T+11:19, THE SEAWALL playtest 2026-11-08).
static func prewarm() -> void:
	Vat.fetch("heavy_laser")  # (Vat's cache keeps it)
	_warm_keep = [load("res://shaders/heavy_laser.gdshader"), load("res://assets/beta/vat/heavy_laser_albedo.res")]
	if ResourceLoader.exists("res://assets/beta/vat/heavy_laser_far_mesh.res"):
		_warm_keep.append(load("res://assets/beta/vat/heavy_laser_far_mesh.res"))
	_far_mat_shared()
	_whoop_shared()


## The far silhouette's material, one for all (a new StandardMaterial3D built its shader on the spot, ~16 ms on "heavy_go"'s
## frame: THE SEAWALL's perf pass 2026-11-28; the built-in materials' shader is dropped with the last material using it).
static var _far_mat: StandardMaterial3D


static func _far_mat_shared() -> StandardMaterial3D:
	if _far_mat == null:
		_far_mat = StandardMaterial3D.new()
		_far_mat.vertex_color_use_as_albedo = true
		_far_mat.roughness = 0.8
	return _far_mat


## For main._warmup: a prewarmed one's mesh and shaders (no textures: the pipelines want the formats).
static func warm_items() -> Array:
	if _warm_keep.is_empty() or Vat.fetch("heavy_laser").is_empty():
		return []
	var mat := ShaderMaterial.new()
	mat.shader = _warm_keep[0]
	var out: Array = [[Vat.fetch("heavy_laser")["mesh"], mat]]
	if _warm_keep.size() > 2:
		out.append([_warm_keep[2], _far_mat_shared()])
	return out


func _ready() -> void:
	vat = Vat.fetch("heavy_laser")
	if vat.is_empty():
		push_error("HeavyLaser: no VAT pack (assets/beta/vat/heavy_laser_*)")
		return
	var info: Dictionary = vat["info"]
	for i in info["cycles"].size():
		_cyc[String(info["cycles"][i]["name"])] = i
	_len = info.get("len", {})
	var eyes: Array = info.get("eyes", [])
	if not eyes.is_empty():
		_eye = Vector3(float(eyes[0][0]), float(eyes[0][1]), float(eyes[0][2]))
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://shaders/heavy_laser.gdshader")
	_mat.set_shader_parameter("vat_pos", vat["pos"])
	_mat.set_shader_parameter("vat_nrm", vat["nrm"])
	_mat.set_shader_parameter("vat_w", int(info["w"]))
	_mat.set_shader_parameter("vat_rpf", int(info["rpf"]))
	var cyc := []
	for c in info["cycles"]:
		cyc.append(Vector4(float(c["start"]), float(c["frames"]), 1.0 if c["loop"] else 0.0, 0.0))
	while cyc.size() < Vat.MAX_CYCLES:
		cyc.append(Vector4.ZERO)
	_mat.set_shader_parameter("vat_cyc", cyc)
	_mat.set_shader_parameter("albedo_tex", load("res://assets/beta/vat/heavy_laser_albedo.res"))
	body = MeshInstance3D.new()
	body.mesh = vat["mesh"]
	body.material_override = _mat
	body.extra_cull_margin = 8.0
	body.visibility_range_end = FAR_AT
	add_child(body)
	if ResourceLoader.exists("res://assets/beta/vat/heavy_laser_far_mesh.res"):
		far_mi = MeshInstance3D.new()
		far_mi.mesh = load("res://assets/beta/vat/heavy_laser_far_mesh.res")
		far_mi.material_override = _far_mat_shared()
		far_mi.visibility_range_begin = FAR_AT
		add_child(far_mi)
	_beep = AudioStreamPlayer.new()
	_beep.bus = Game.alerts_bus()
	_beep.stream = _whoop_shared()
	_beep.volume_db = -2.0
	add_child(_beep)
	_place()
	idx = all.size()
	all.append(self)
	LogBatch.out("HEAVY LASER-CLASS at %.0f, %.0f" % [pos.x, pos.z])


static func _hunted_arg() -> float:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--hl-hunted="):
			return float(a.get_slice("=", 1))
	return 0.0


## Coming up out of the surf over s seconds (its charge waits on `cool`, as ever).
func rise(s: float) -> void:
	_rise_s = s
	_rise_t = s
	_rise_draw()


func _rise_draw() -> void:
	var y := -RISE_M * smoothstep(0.0, 1.0, _rise_t / maxf(_rise_s, 0.01))
	for mi in [body, far_mi]:
		if mi != null:
			mi.position.y = y


func _place() -> void:
	pos.y = Terrain.height(pos.x, pos.z)
	position = pos
	rotation = Vector3(0, yaw, 0)


func _set_pose(cyc: String, u: float) -> void:
	_mat.set_shader_parameter("cyc_ab", Vector2i(int(_cyc.get(cyc, 0)), int(_cyc.get(cyc, 0))))
	_mat.set_shader_parameter("u_ab", Vector2(u, u))
	_mat.set_shader_parameter("k_ab", 0.0)


## Where the beam leaves the eye (world).
func eye_world() -> Vector3:
	return transform * (_eye + Vector3(0, 0, -EYE_FWD))


# --- the prey ---

static func _ground_of(who: Object) -> Vector3:
	if who is ShipMark and ship_src != null:
		(who as ShipMark).pos = ship_src.hl_ship_pos((who as ShipMark).i)
	return who.get("pos")


func _alive(who: Object) -> bool:
	if who == null or not is_instance_valid(who):
		return false
	if who is ShipMark:
		return ship_src != null and ship_src.hl_ship_ok((who as ShipMark).i)
	if who is PilotMech:
		var p := who as PilotMech
		return p.alive and p.phase == "mech"
	if who is Wingman:
		var w := who as Wingman
		return w.alive and w.phase == "mech" and w.held_by == null and w._end_t < 0.0
	if who is RemotePilot:
		var r := who as RemotePilot
		return r.alive and r.phase == "mech" and Net.is_human(r.slot)
	return false


## Can it burn `who` now: in range (above the deck: far; below it: close) and in sight over the terrain.
func can_hit(who: Object) -> bool:
	if not _alive(who):
		return false
	var g := _ground_of(who)
	var flat := Vector2(g.x - pos.x, g.z - pos.z).length()
	if who is ShipMark:
		var sp := g + Vector3(0, 14, 0)  # (its superstructure over the water)
		return flat < RANGE_HIGH and _clear(eye_world(), sp)
	var agl := over_ground(g)
	if agl > HEIGHT_CAP or flat > (RANGE_HIGH if agl > DECK else RANGE_LOW):
		return false
	# (the Developer 2026-10-27, a playtest death: "deployed chaff and i still got heavy lasered" on the ground 2.6 km
	# out. Its beam is the Laser-class's: a chaff cloud on the line diffuses it (checked again at the shot, so chaff
	# during the charge spoils it), and under THE NEAR FIELD a machine on its legs or skimming is no target past the
	# floor's kill range, as for the Laser-class (LaserNet.floor_at))
	var tgt := g + Vector3(0, 8, 0)
	if Game.chaff != null and Game.chaff.blocks(eye_world(), tgt):
		return false
	var ln = m.lasers if m != null else null
	if ln != null and ln.near_skim_r > 0.0 and agl <= DECK:
		var top := LaserNet.body_top(float(who.get("stance"))) if who.get("stance") != null else 16.0
		if agl < ln.floor_at(g.x, g.z, top):
			return false
	var ey := eye_world()
	if Terrain.interior != null and GROUND and not LaserTunnels.body_seen(ey, g, LaserNet.body_top(float(who.get("stance"))) if who.get("stance") != null else 16.0):
		return false  # (underground: enough of its body in the open, LaserTunnels)
	return _clear(ey, tgt)


## How high feet at g are over what's under them (the Hive's tunnels: the floor there, not the heightmap's bed).
static func over_ground(g: Vector3) -> float:
	return g.y - (Terrain.height(g.x, g.z) if Terrain.interior == null else float(Terrain.interior.floor_at(g + Vector3(0, 2.0, 0))))


## Its own line to `to` (what it's told to mind: GROUND, BUILDINGS, BODIES).
func _clear(ey: Vector3, to: Vector3) -> bool:
	if GROUND and not sight(ey, to, NEAR_EYE, NEAR_END):
		return false
	if BUILDINGS and hard_block(ey, to):
		return false
	return not (BODIES and m != null and m.lasers != null and m.lasers.masked_line(ey, to, -1, true, true))


## A clear line from a to b over the terrain (the Earth's curve in), its ends' own ground let off (LET_EYE, LET_END).
static func sight(a: Vector3, b: Vector3, let_eye := LET_EYE, let_end := LET_END) -> bool:
	if Terrain.interior != null:
		return Terrain.interior.is_free(a) and LaserTunnels.line_open(Terrain.interior, a, b)  # (underground: the rock and the shut gates)
	# (THE SEAWALL's concrete in its line, as LaserNet._wall_cover does for the Laser-class: the Developer's playtest 2026-11-28
	# #17, "did that laser shot respect LOS properly, e.g. I was behind the wall": the Heavy Laser-class burned through 66 m of it.
	# SeawallSite.cut, not blocks(): blocks() let a line under the top at the sea face through when it was over it at the land
	# face, and took one crossing of one wall line: list item 20)
	if SeawallSite.current != null and is_instance_valid(SeawallSite.current) and SeawallSite.current.cut(a, b) >= 0.0:
		return false
	return _ground_t(a, b, let_eye, let_end) < 0.0


## Where (0..1) the line a -> b first goes under the ground (sampled every SIGHT_STEP m, the ends' own ground let off), -1 never.
static func _ground_t(a: Vector3, b: Vector3, let_eye := LET_EYE, let_end := LET_END) -> float:
	var d := Vector2(b.x - a.x, b.z - a.z).length()
	var n := clampi(int(d / SIGHT_STEP), 16, SIGHT_N)
	var bulge := d * d / (2.0 * 6.37e6)
	for k in range(1, n):
		var u := float(k) / n
		var s := u * d
		if s < let_eye or d - s < let_end:
			continue
		var p := a.lerp(b, u)
		var h := Terrain.height(p.x, p.z) + u * (1.0 - u) * bulge
		if h > p.y:
			return u
	return -1.0


## THE HARD PROPS IN ITS LINE (list item 20): what a TSF can't walk through, its beam can't burn through: the standing buildings
## (Props.trace_building), the props' collision boxes (Props.solids: works, hangars, the bridge ...), the Hive's rocks and the
## landmarks' (their hard boxes, HiveRocks / Landmarks). The target's own last LET_END m let off (the roof it stands on). Its
## decision rate only (can_hit: the pick, the charge's TRACK_DT, the shot). Ships' hulls have no collision to ask.
static func hard_block(a: Vector3, b: Vector3) -> bool:
	return _hard_t(a, b) < 2.0


## Where (0..1 of a -> b) the first hard prop is, 2.0 none.
static func _hard_t(a: Vector3, b: Vector3) -> float:
	var pr = Game.props
	if pr == null or not is_instance_valid(pr):
		return 2.0
	var d := a.distance_to(b)
	if d < LET_END + 1.0:
		return 2.0
	var k := 1.0 - LET_END / d
	var e := a.lerp(b, k)
	var best := 2.0
	var bh: Array = pr.trace_building(a, e)
	if not bh.is_empty():
		best = a.distance_to(bh[1]) / d
	var lo := Vector3(minf(a.x, e.x), minf(a.y, e.y), minf(a.z, e.z))
	var sb := AABB(lo, Vector3(maxf(a.x, e.x), maxf(a.y, e.y), maxf(a.z, e.z)) - lo)
	for box: AABB in pr.solids:
		if box.intersects(sb):
			var hp = box.intersects_segment(a, e)
			if hp != null:
				best = minf(best, a.distance_to(hp) / d)
	for src in [pr.hive_rocks, pr.landmarks]:
		if src != null:
			var ot := _obb_t(src, HiveRocks.GRID if src is HiveRocks else Landmarks.CELL, a, e)
			if ot <= 1.0:
				best = minf(best, ot * k)
	return best


## The first of a grid of hard turned boxes (HiveRocks / Landmarks: _ob_c centre, _ob_h half size, _ob_cs / _ob_sn the yaw, _grid of
## `cell` m cells -> their ids; < 0 a landmark's cable span) on the segment a -> b: where (0..1), else 3.0.
## Only the cells the segment crosses (a box is in every cell its footprint touches); a cell whose highest box (kept on the source,
## meta "hl_ctop", the first time it's asked) is under the segment's stretch over that row of cells skipped whole, a box the same.
static func _obb_t(src, cell: float, a: Vector3, b: Vector3) -> float:
	var grid: Dictionary = src._grid
	if grid.is_empty():
		return 3.0
	var oc: PackedVector3Array = src._ob_c
	var oh: PackedVector3Array = src._ob_h
	var ocs: PackedFloat32Array = src._ob_cs
	var osn: PackedFloat32Array = src._ob_sn
	if not src.has_meta("hl_ctop"):
		src.set_meta("hl_ctop", {})
	var ctop: Dictionary = src.get_meta("hl_ctop")
	var dz := b.z - a.z
	var best := 3.0
	for cz in range(floori(minf(a.z, b.z) / cell), floori(maxf(a.z, b.z) / cell) + 1):
		var xa := minf(a.x, b.x)
		var xb := maxf(a.x, b.x)
		var ymin := minf(a.y, b.y)
		if absf(dz) > 1e-6:
			var ta := clampf((cz * cell - a.z) / dz, 0.0, 1.0)
			var tb := clampf(((cz + 1) * cell - a.z) / dz, 0.0, 1.0)
			xa = minf(a.x + (b.x - a.x) * ta, a.x + (b.x - a.x) * tb) - 0.5
			xb = maxf(a.x + (b.x - a.x) * ta, a.x + (b.x - a.x) * tb) + 0.5
			ymin = minf(a.y + (b.y - a.y) * ta, a.y + (b.y - a.y) * tb)
		for cx in range(floori(xa / cell), floori(xb / cell) + 1):
			var gk := Vector2i(cx, cz)
			var ids = grid.get(gk)
			if ids == null:
				continue
			var top = ctop.get(gk)
			if top == null:
				top = -INF
				for id: int in ids:
					if id >= 0:
						top = maxf(top, oc[id].y + oh[id].y)
				ctop[gk] = top
			if float(top) < ymin:
				continue
			for id: int in ids:
				if id < 0:
					continue
				var c := oc[id]
				var h := oh[id]
				if c.y + h.y < ymin:
					continue
				# (the box's own frame, as their collide(): lx = dx cos - dz sin, lz = dx sin + dz cos)
				var cs := ocs[id]
				var sn := osn[id]
				var ax := a.x - c.x
				var az := a.z - c.z
				var bx := b.x - c.x
				var bz := b.z - c.z
				var la := Vector3(ax * cs - az * sn, a.y - c.y, ax * sn + az * cs)
				var lb := Vector3(bx * cs - bz * sn, b.y - c.y, bx * sn + bz * cs)
				var dl := lb - la
				var t0 := 0.0
				var t1 := 1.0
				var miss := false
				for ax3 in 3:
					if absf(dl[ax3]) < 1e-9:
						if absf(la[ax3]) > h[ax3]:
							miss = true
							break
						continue
					var u0 := (-h[ax3] - la[ax3]) / dl[ax3]
					var u1 := (h[ax3] - la[ax3]) / dl[ax3]
					t0 = maxf(t0, minf(u0, u1))
					t1 = minf(t1, maxf(u0, u1))
					if t0 > t1:
						miss = true
						break
				if not miss:
					best = minf(best, t0)
	return best


## Where the beam from `from` toward `to` stops: the first of THE SEAWALL's concrete, the ground and the hard props on the way, else
## `to` (a missed shot's beam drew straight on through the wall or the hill that saved you: list item 20).
static func beam_end(from: Vector3, to: Vector3) -> Vector3:
	var t := 1.0
	if SeawallSite.current != null and is_instance_valid(SeawallSite.current):
		var wc: float = SeawallSite.current.cut(from, to)
		if wc >= 0.0:
			t = wc
	var gt := _ground_t(from, to)
	if gt >= 0.0:
		t = minf(t, gt)
	t = minf(t, _hard_t(from, to))
	return from.lerp(to, t)


func _prey() -> Array:
	var out: Array = []
	if _alive(m.player):
		out.append(m.player)
	for w in Game.wing:
		if (w is Wingman or w is RemotePilot) and _alive(w):
			out.append(w)
	return out


## THE DECK as a ceiling (LaserNet._ceiling's displayed one: the HUD's and the AI wing's, THE NEW STRAINS): the lowest
## world height of a machine's top over (x, z) a confirmed (marked) living Heavy Laser-class can see down to: its deck
## there (DECK over the ground, with a NOE machine's top) where its eye has a clear line to it within RANGE_HIGH; INF
## elsewhere. Its sight's cached on a DECK_CELL m grid per Heavy Laser-class (the ground doesn't move): one trace a
## cell, the first time it's asked.
const DECK_CELL := 120.0
const LOW_AT := [Vector2.ZERO, Vector2(-0.4, -0.4), Vector2(0.4, -0.4), Vector2(-0.4, 0.4), Vector2(0.4, 0.4)]
var _deck_seen := {}  # Vector2i cell -> bool
var _low_seen := {}  # (RANGE_LOW wider than the game's: how low it sees there, m above the ground, INF not under the deck: _low_cap)


## The lowest it sees under its deck in the cell round (x, z), m above the ground: 0 the ground itself, else the height below the first it
## sees (its middle and near its corners: a slope's top may be seen where its middle isn't).
func _low_cap(x: float, z: float) -> float:
	if not GROUND:
		return 0.0
	var from := 0.0
	for h: float in [8.0, DECK * 0.35, DECK * 0.7, DECK]:
		if h < from:
			continue
		for o: Vector2 in LOW_AT:
			var ox := x + o.x * DECK_CELL
			var oz := z + o.y * DECK_CELL
			if sight(eye_world(), Vector3(ox, Terrain.height(ox, oz) + h + 5.0, oz), NEAR_EYE, NEAR_END):
				return from
		from = h
	return INF


static func deck_cap(x: float, z: float) -> float:
	var best := INF
	if Terrain.interior != null:
		return best
	for hl in all:
		if not is_instance_valid(hl) or not hl.marked or hl.state == "dead":
			continue
		if Vector2(x - hl.pos.x, z - hl.pos.z).length() > RANGE_HIGH:
			continue
		var k := Vector2i(floori(x / DECK_CELL), floori(z / DECK_CELL))
		var seen = hl._deck_seen.get(k)
		if seen == null:
			var cx := (k.x + 0.5) * DECK_CELL
			var cz := (k.y + 0.5) * DECK_CELL
			seen = not GROUND or sight(hl.eye_world(), Vector3(cx, Terrain.height(cx, cz) + DECK + 8.0, cz), NEAR_EYE, NEAR_END)
			hl._deck_seen[k] = seen
		if seen:
			best = minf(best, Terrain.height(x, z) + DECK + 6.0)
		# (a mod's longer reach under the deck: out there where it sees the ground no height is safe, and the ceiling says so. Within the
		# game's own 3 km the HUD's brackets are the warning, as ever)
		if RANGE_LOW > RANGE_LOW_GAME:
			var d := Vector2(x - hl.pos.x, z - hl.pos.z).length()
			if d > RANGE_LOW_GAME and d <= RANGE_LOW:
				var low = hl._low_seen.get(k)
				if low == null:
					low = hl._low_cap((k.x + 0.5) * DECK_CELL, (k.y + 0.5) * DECK_CELL)
					hl._low_seen[k] = low
				best = minf(best, Terrain.height(x, z) + float(low))
	return best


## Online: the host's say (a lone game: this one's).
static func authority() -> bool:
	return not Net.online() or Net.is_host()


static func _slot_of(who: Object) -> int:
	if who is ShipMark:
		return SHIP_SLOT + (who as ShipMark).i
	return int(who.get("slot")) if who != null and is_instance_valid(who) and who.get("slot") != null else -1


func _who(slot: int) -> Object:
	if slot < 0:
		return null
	if slot >= SHIP_SLOT:
		var sm := ShipMark.new()
		sm.i = slot - SHIP_SLOT
		if ship_src != null:
			sm.pos = ship_src.hl_ship_pos(sm.i)
		return sm
	if m.player != null and m.player.slot == slot:
		return m.player
	for w in Game.wing:
		if w != null and is_instance_valid(w) and int(w.get("slot")) == slot:
			return w
	return null


## The host: its state to the rest (state "hit": a shot that burns `target`, on its own machine).
func _tell(state_name: String, hit_slot := -1) -> void:
	if Net.online() and Net.is_host():
		var code: int = 4 if state_name == "hit" else int(ST_CODE.get(state_name, 0))
		Net.send_fx("hl", Vector3(idx, code, hit_slot if hit_slot >= 0 else _slot_of(target)), aim)


## Net fx "hl" / "hlhit" (main.gd _on_fx).
static func on_fx(kind: String, a: Vector3, b: Vector3) -> void:
	var i := int(a.x + 0.5)
	if i < 0 or i >= all.size() or not is_instance_valid(all[i]):
		return
	var hl: HeavyLaser = all[i]
	if kind == "hlhit":
		if authority():
			hl._take(a.y, a.z > 0.5)
		return
	if authority():
		return
	var code := int(a.y + 0.5)
	hl.target = hl._who(int(a.z + 0.5))
	hl.aim = b
	match code:
		1:
			hl._go("charge")
		2:
			hl._remote_fire(false)
		4:
			hl._remote_fire(true)
		3:
			hl._go("vent")
		5:
			if hl.state != "dead":
				hl._die()
		_:
			hl._go("idle")


## A client: the host's shot - the beam drawn here, and burned if it's me it hit.
func _remote_fire(hit: bool) -> void:
	_go("fire")
	var from := eye_world()
	var to := (_ground_of(target) + Vector3(0, 5, 0)) if hit and target != null else aim
	if m.lasers != null:
		m.lasers.beam(from, to, null, false, BEAM_W, BEAM_TINT)
	if hit and target == m.player:
		var tw := create_tween()
		tw.tween_interval(LaserNet.BEAM_TIME)
		tw.tween_callback(func():
			if DAMAGE < LaserNet.KILL_DMG:
				LaserNet.scorch(m.player, from, DAMAGE, true)
			elif Game.get("last_resort") and Game.last_resort:
				Game.last_resort.lasered(from, true))


# --- the frame ---

## (--cpuprof / --hitchlog / the benchmark: its own section, summed over every one of them)
func _process(dt: float) -> void:
	var h0 := Hitch.t()
	_process_body(dt)
	Hitch.lap("heavy_laser", h0)


func _process_body(dt: float) -> void:
	if vat.is_empty():
		return
	t += dt
	st += dt
	cool -= dt
	if _hits_new and t - _hits_t >= HITS_LOG_S:
		_log_hits()
	if HUNTED_S > 0.0 and t >= HUNTED_S and state != "dead" and authority():
		_take(99999.0, true)  # (tests)
	if _rise_t > 0.0:
		_rise_t = maxf(_rise_t - dt, 0.0)
		_rise_draw()
	_hurt = move_toward(_hurt, 0.0, dt * 4.0)
	_mat.set_shader_parameter("hurt", _hurt)
	_idle_u += dt / float(_len.get("idle", 4.0))
	match state:
		"dead":
			_set_pose("death", clampf(st / float(_len.get("death", 3.0)), 0.0, 1.0))
			_mat.set_shader_parameter("charge", 0.0)
			return
		"idle":
			_set_pose("idle", _idle_u)
			_mat.set_shader_parameter("charge", 0.0)
			_pick_t -= dt
			if cool <= 0.0 and authority() and _pick_t <= 0.0:
				_pick_t = 0.4
				_pick()
				if target != null:
					aim = _ground_of(target) + Vector3(0, 14 if target is ShipMark else 8, 0)
					_go("charge")
					_tell("charge")
					if target is ShipMark and ship_src != null:
						ship_src.hl_charging((target as ShipMark).i)
					if is_instance_valid(Game.laser_audio):
						m.sfx.play("tank_hiss", 6.0, 0.05, pos.distance_to(m.player.pos))
		"charge":
			var ct := charge_t()
			_set_pose("charge", st / ct)
			_mat.set_shader_parameter("charge", smoothstep(0.0, ct, st))
			_track_t -= dt
			if _track_t <= 0.0:
				_track_t = TRACK_DT  # (its sight on it every TRACK_DT s, not every frame: list item 20's dearer sight)
				_track_ok = _alive(target) and can_hit(target)
			_lost_t = 0.0 if _track_ok else _lost_t + dt
			if DROP_T > 0.0 and _lost_t >= DROP_T and st < ct and authority():
				if target is ShipMark and ship_src != null:
					ship_src.hl_spoiled((target as ShipMark).i)
				_go("idle")
				target = null
				cool = 2.0
				_tell("idle")
				return
			if _track_ok and _alive(target):
				aim = _ground_of(target) + Vector3(0, 14 if target is ShipMark else 8, 0)  # (tracking it while it can see it)
			_turn_to(aim, dt)
			if m.lasers != null and m.lasers.tell != null and aim != Vector3.ZERO:
				# (its lock: a faint blue hairline from its eye on what it's after, as the charge builds; the Developer 2026-11-04)
				var ey := eye_world()
				m.lasers.tell.lock_line(ey + (aim - ey).normalized() * EYE_FWD, aim, 0.35 + 0.65 * clampf(st / ct, 0.0, 1.0))
			if target is ShipMark and _spoil >= SPOIL and authority():
				# (hurt enough while it charges on a ship: the shot's spoiled, it vents)
				_go("vent")
				cool = 20.0
				_tell("vent")
				if ship_src != null:
					ship_src.hl_spoiled((target as ShipMark).i)
			elif st >= ct and authority():
				_fire()
		"fire":
			_set_pose("fire", st / FIRE_T)
			_mat.set_shader_parameter("charge", 1.0 - 0.6 * smoothstep(0.3, FIRE_T, st))
			if st >= FIRE_T:
				_go("vent")
				_tell("vent")
		"vent":
			_set_pose("vent", st / VENT_T)
			_mat.set_shader_parameter("charge", 0.4 * (1.0 - st / VENT_T))
			if st >= VENT_T:
				_go("idle")
				_tell("idle")
	_beep_tick(dt)


## Its charge's length: a ship takes longer (the window to spoil it).
func charge_t() -> float:
	return CHARGE_SHIP if target is ShipMark else CHARGE_T


func _go(s: String) -> void:
	state = s
	st = 0.0
	_spoil = 0.0
	_track_t = 0.0
	_lost_t = 0.0
	if s == "charge" and target is Wingman and target.alive and authority():
		target._xcall_t = target._t
		target._say("st_sj_%s_kp_laser" % target.callsign, 0.0, true)  # (its charge on her: her warning call; THE FAIR DEATH AUDIT)
	if _log:
		LogBatch.out("HEAVY LASER %s at %.2f s (target %s)" % [s, t, _name(target)])


static func _name(who: Object) -> String:
	if who is PilotMech:
		return "ME"
	if who is Wingman:
		return (who as Wingman).callsign
	return "-"


const HIGH_FIRST := 100000.0  # (_pick's scores: m)
const THREAT_FIRST := 1000000.0


## The one it charges at: the nearest it can hit, those above the deck first.
func _pick() -> void:
	# (scored first, then asked best first, down to the first it can hit: can_hit's sight is the cost, 8 ms with every ship and TSF
	# asked, perf 2026-12-22)
	var cands := []  # [score, order, who]
	var wall: bool = wall_first and ship_src != null and ship_src.has_method("hl_wall")
	var ships_1st := ships_first or SHIPS_FIRST or wall
	var threat := ships_1st and t - _hit_t < THREAT_T
	for who in _prey():
		if not _alive(who):
			continue
		var want := WANT_WING if who is Wingman else WANT_PLAYERS
		if want <= 0.0:
			continue
		var g := _ground_of(who)
		var score := Vector2(g.x - pos.x, g.z - pos.z).length() / want - (HIGH_FIRST if FLYERS_FIRST and over_ground(g) > DECK else 0.0) - (THREAT_FIRST if threat else 0.0)
		cands.append([score, cands.size(), who])
	if ship_src != null and SHIPS:
		# The ships (by sea): after a TSF above the deck, the one with the most aboard it can see.
		for e in ship_src.hl_ships():
			var sm := ShipMark.new()
			sm.i = int(e[0])
			sm.pos = e[1]
			var score := -50000.0 - float(e[2]) - (200000.0 if ships_1st or (e.size() > 3 and bool(e[3])) else 0.0)  # (e[3]: before anyone, a TSF in the air too: THE SEAWALL's A-10s)
			cands.append([score, cands.size(), sm])
		if wall:
			for e in ship_src.hl_wall():
				var sm := ShipMark.new()
				sm.i = int(e[0])
				sm.pos = e[1]
				cands.append([-500000.0 - float(e[2]), cands.size(), sm])
	cands.sort_custom(func(a, b): return a[0] < b[0] or (a[0] == b[0] and a[1] < b[1]))  # (level: the first asked, as before)
	target = null
	for c in cands:
		if can_hit(c[2]):
			target = c[2]
			break


func _turn_to(at: Vector3, dt: float) -> void:
	var fwd := Basis(Vector3.UP, yaw) * Vector3.FORWARD
	var flat := Vector3(at.x - pos.x, 0, at.z - pos.z)
	if flat.length() < 1.0:
		return
	yaw += clampf(fwd.signed_angle_to(flat, Vector3.UP), -TURN_V * dt, TURN_V * dt)
	rotation = Vector3(0, yaw, 0)


## The shot: down the line to where it aimed; whoever's still there in its sight is burned.
func _fire() -> void:
	_go("fire")
	cool = COOLDOWN if COOL_SPREAD <= 0.0 else COOLDOWN + randf() * COOL_SPREAD
	var from := eye_world()
	var hit := _alive(target) and can_hit(target)
	var to: Vector3 = (_ground_of(target) + Vector3(0, 5, 0)) if hit else aim
	if not hit:
		to = beam_end(from, from + (aim - from).normalized() * minf(from.distance_to(aim) * 1.3, RANGE_HIGH))
		aim = to  # (the clients draw a miss to aim: _remote_fire)
	if m.lasers != null:
		m.lasers.beam(from, to, target if hit and target is Wingman else null, false, BEAM_W, BEAM_TINT)
	_tell("hit" if hit else "fire")
	if _log:
		LogBatch.out("HEAVY LASER fires at %s: %s (%.0f m)" % [_name(target), "HIT" if hit else "missed (out of sight / below)", from.distance_to(to)])
	if not hit:
		return
	var tw := create_tween()
	tw.tween_interval(LaserNet.BEAM_TIME)
	var who: Object = target
	if who is ShipMark:
		cool = cool_ship
		ships_fired = true
	tw.tween_callback(func():
		if not is_instance_valid(who):
			return
		if who is ShipMark:
			if ship_src != null:
				if ship_src.has_method("hl_hit"):
					ship_src.hl_hit((who as ShipMark).i, ship_hits)  # (ship_hits of them sink it, everyone aboard)
				else:
					ship_src.hl_sink((who as ShipMark).i)
			return
		if DAMAGE < LaserNet.KILL_DMG and (who is PilotMech or who is Wingman):
			LaserNet.scorch(who, from, DAMAGE, true)
		elif who is PilotMech:
			if Game.get("last_resort") and Game.last_resort:
				Game.last_resort.lasered(from, true)
			else:
				(who as PilotMech).kill("LASER STRIKE")
		elif who is Wingman:
			(who as Wingman).lasered(from, true))  # (a remote human: burned on their own machine, fx "hl" 4)


# --- damage ---

## A round's segment a..b against its eye and hide: [self, what, point] or [].
func trace(a: Vector3, b: Vector3) -> Array:
	if state == "dead":
		return []
	var xi := transform.affine_inverse()
	var la := xi * a
	var lb := xi * b
	if Geometry3D.get_closest_point_to_segment(Vector3(0, 11, 2), la, lb).distance_to(Vector3(0, 11, 2)) > 22.0:
		return []
	var best := INF
	var what := ""
	var seg := la.distance_to(lb)
	for sh in [["eye", _eye, 2.6], ["hide", Vector3(0, 12.3, 1.0), 6.6], ["hide", Vector3(0, 17.0, 0.0), 4.2], ["hide", Vector3(3.5, 17.0, 8.0), 3.0]]:
		var r := Geometry3D.segment_intersects_sphere(la, lb, sh[1], sh[2])
		if not r.is_empty() and la.distance_to(r[0]) < best:
			best = la.distance_to(r[0])
			what = sh[0]
	for s in [1.0, -1.0]:
		var cp := Geometry3D.get_closest_points_between_segments(la, lb, Vector3(s, 7.0, 0.8), Vector3(s * 1.2, 0.3, 0.3))
		if cp[0].distance_to(cp[1]) < 1.3 and la.distance_to(cp[0]) < best:
			best = la.distance_to(cp[0])
			what = "hide"
	if what == "" or best > seg:
		return []
	return [self, what, a.lerp(b, best / maxf(seg, 1e-5))]


## The nearest of them all on a round's segment: [one, what, point] or [].
static func trace_all(a: Vector3, b: Vector3) -> Array:
	var best: Array = []
	var bd := INF
	for hl in all:
		if not is_instance_valid(hl):
			continue
		var r := hl.trace(a, b)
		if not r.is_empty() and a.distance_to(r[2]) < bd:
			bd = a.distance_to(r[2])
			best = r
	return best


func hit(what: String, dmg: float, at: Vector3, dir: Vector3, mine := true) -> void:
	if state == "dead" or dmg <= 0.0:
		return
	if mine:
		_my_hit_t = t
	var d := dmg * (EYE_K if what == "eye" else (1.0 if dmg >= HEAVY_DMG else HIDE_K))
	var soaked := what == "hide" and dmg < HEAVY_DMG
	_hurt = maxf(_hurt, 0.5 if what == "eye" else (0.1 if soaked else 0.25))
	if soaked:
		# (THE HIDE SOAKS IT, the Developer 2026-11-05: "not sparks and ricochets but some kind of thudding / resistive
		# effect suggesting its not getting through": a dull dark puff off the hide every hit, a low muffled thud)
		if t - _thud_t > 0.07:
			_thud_t = t
			if Game.gore:
				Game.gore.burst(at - dir * 0.6, 0.35, Color(0.22, 0.05, 0.04), 2, false)
				Game.gore.dust(at - dir * 0.8, 0.5)
			if mine:
				m.sfx.play("flesh_hit", -9.0, 0.08, at.distance_to(m.player.pos), 0.45)
	elif Game.gore and randf() < (0.6 if what == "eye" else 0.3):
		Game.gore.burst(at - dir * 1.5, 0.9 if what == "eye" else 0.6, Color(0.55, 0.85, 0.2) if what == "eye" else Color(0.5, 0.08, 0.06), 4, false)
	var hp0 := hp
	if authority():
		_take(d, false)
		d = hp0 - hp  # (what the armour let through)
	elif mine:
		Net.send_fx("hlhit", Vector3(idx, d, 0), at)  # (the host's to apply)
	if mine:
		_hits[what] += Vector2(1.0, d)
		_hits_new = true


## This pilot's hits since the last line (a player called it invincible, and the log couldn't show whether they hit it).
func _log_hits() -> void:
	_hits_t = t
	_hits_new = false
	var said := PackedStringArray()
	for part in _hits:
		if _hits[part].x > 0.0:
			said.append("%s x%d, %.1f damage" % [part, int(_hits[part].x), _hits[part].y])
			_hits[part] = Vector2.ZERO
	LogBatch.out("HEAVY LASER %d hit by this pilot: %s, HP %s" % [idx, ", ".join(said),
		"%.0f of %.0f" % [maxf(hp, 0.0), BODY_HP] if authority() else "kept by the host"])


## Damage counted (the host's): dead at 0 (kill: a cut through the eye).
func _take(d: float, kill: bool) -> void:
	if state == "dead":
		return
	if not kill:
		d = BetaKinds.soaked(d, SOAK)
	hp -= d
	_hit_t = t
	if state == "charge":
		_spoil += d  # (a charge on a ship: hurt it enough meanwhile and the shot's spoiled)
	if kill or hp <= 0.0:
		_die()
		_tell("dead")


## The Type-79's cut (SwordCqb._cut / _cut2: its blade hilt -> tip now and last tick) against them all: through an
## eye it's dead; on its body SWORD_DMG (one hit a swing). True if it met one.
static func sword_cut_all(h0: Vector3, t0: Vector3, h1: Vector3, t1: Vector3, kill := false) -> bool:
	var met := false
	for hl in all:
		if is_instance_valid(hl) and hl.state != "dead" and hl.t - hl._sword_t > 0.6:
			met = hl._sword_cut(h0, t0, h1, t1, kill) or met
	return met


## kill: NOE's blade moves (SwordCqb.KILL_ACTS): anywhere on it, dead.
func _sword_cut(h0: Vector3, t0: Vector3, h1: Vector3, t1: Vector3, kill := false) -> bool:
	var xi := transform.affine_inverse()
	var eye_hit := false
	var body_hit := false
	for k in 4:
		var f := float(k) / 3.0
		var a := xi * h1.lerp(h0, f)
		var b := xi * t1.lerp(t0, f)
		if Geometry3D.get_closest_point_to_segment(_eye, a, b).distance_to(_eye) < SWORD_EYE_R:
			eye_hit = true
			break
		for c in [[Vector3(0, 12.3, 1.0), 7.2], [Vector3(0, 17.0, 0.0), 4.8]]:
			if Geometry3D.get_closest_point_to_segment(c[0], a, b).distance_to(c[0]) < float(c[1]):
				body_hit = true
	if not eye_hit and not body_hit:
		return false
	_sword_t = t
	_my_hit_t = t
	var at := eye_world() if eye_hit else transform * Vector3(0, 12, 1)
	_hurt = 1.0
	m.sfx.play("sword_cut", 8.0, 0.05)
	m.sfx.play("gore", 6.0 if eye_hit else 2.0, 0.05)
	if Game.gore:
		Game.gore.burst(at, 3.0 if eye_hit else 1.8, Color(0.55, 0.85, 0.2) if eye_hit else Color(0.5, 0.08, 0.06), 30 if eye_hit else 14, false)
	if _log:
		LogBatch.out("HEAVY LASER cut %s" % ("THROUGH THE EYE" if eye_hit else "on the body"))
	if authority():
		_take(SWORD_DMG, eye_hit or kill)
	else:
		Net.send_fx("hlhit", Vector3(idx, SWORD_DMG, 1.0 if eye_hit or kill else 0.0), at)
	return true


static func splash_all(at: Vector3, radius: float, dmg: float) -> void:
	for hl in all:
		if is_instance_valid(hl) and hl.state != "dead":
			var c: Vector3 = hl.transform * Vector3(0, 12, 1)
			var d := c.distance_to(at) - 7.0
			if d < radius:
				hl.hit("hide", dmg * clampf(1.0 - d / radius, 0.2, 1.0), c, (c - at).normalized(), false)


## THE PLUNGE's kill zone (SwordCqb.PLUNGE_KILL_R): its body inside the upright cylinder r round `at`: dead, as a blade kill.
static func plunge_kill_all(at: Vector3, r: float, top: float) -> bool:
	var met := false
	for hl in all:
		if is_instance_valid(hl) and hl.state != "dead":
			var c: Vector3 = hl.transform * Vector3(0, 12, 1)
			if c.y - 12.0 > at.y + top or Vector2(c.x - at.x, c.z - at.z).length() > r + 7.2:
				continue
			met = true
			hl._sword_t = hl.t
			hl._my_hit_t = hl.t
			if authority():
				hl._take(SWORD_DMG, true)
			else:
				Net.send_fx("hlhit", Vector3(hl.idx, SWORD_DMG, 1.0), c)
	return met


## THE SELF-DESTRUCT (list item 55, the Developer 2026-12-21: "kill it outright"): a TSF's self-destruct (LastResort.blast, the big
## one) kills every one whose body is within radius + BLAST_SIZE of it. Every machine runs it on the blast: mine (this machine's pilot
## set it off) marks it theirs for the AWARDS (_die, within 1.5 s); the host kills it (_take: its death to the rest as ever, "hl"
## code 5). Returns how many it reached.
const BLAST_SIZE := 10.0  # m: its body round its middle (12 m up)


static func blast_kill_all(at: Vector3, radius: float, mine: bool) -> int:
	var n := 0
	for hl in all:
		if not is_instance_valid(hl) or hl.state == "dead":
			continue
		var c: Vector3 = hl.transform * Vector3(0, 12, 1)
		if c.distance_to(at) > radius + BLAST_SIZE:
			continue
		n += 1
		if mine:
			hl._my_hit_t = hl.t
		if authority():
			hl._hurt = 1.0
			LogBatch.out("HEAVY LASER %d caught in a self-destruct %.0f m off: dead%s" % [hl.idx, c.distance_to(at), " (this pilot's: the AWARDS' credit)" if mine else ""])
			hl._take(hl.hp + 1.0, true)
	return n


func _die() -> void:
	if t - _my_hit_t < 1.5 and not Game.debug_flight:
		Awards.note("heavy_laser")  # (killed by this machine's pilot's round or blade: the AWARDS, scripts/awards.gd)
	_go("dead")
	m.hud.kills += 1
	m.hud.toast("HEAVY LASER-CLASS DESTROYED", 3.5)
	m.sfx.play("g_groan", 14.0, 0.05, pos.distance_to(m.player.pos))
	if Game.gore:
		Game.gore.burst(eye_world(), 3.0, Color(0.55, 0.85, 0.2), 30, false)


# --- the warning ---

func _charging_me() -> bool:
	return state == "charge" and target == m.player


func _beep_tick(dt: float) -> void:
	if not _charging_me():
		return
	_beep_t -= dt
	if _beep_t <= 0.0:
		# (THE ALARM, the Developer 2026-11-08: "add a better HL warning rather than just the beep beep beep": a rising two-tone whoop, faster to the shot)
		var k := st / CHARGE_T
		_beep_t = lerpf(0.46, 0.2, k)
		_beep.pitch_scale = 1.0 + 0.35 * k
		_beep.play()
		if m.has_signal("hl_jolt"):
			m.emit_signal("hl_jolt")


## On the HUD (Hud._priority_targets' pass): the red brackets on it while it's charging at you or within
## 3 km; its charge at you: HEAVY LASER IRRADIATION and the charge's bar.
static func draw_all(ci: CanvasItem, f: Font, w: float, h: float) -> void:
	for hl in all:
		if is_instance_valid(hl):
			hl._draw_hud(ci, f, w, h)


func _draw_hud(ci: CanvasItem, f: Font, w: float, h: float) -> void:
	if state == "dead" or not m.player.alive:
		return
	var dist := eye_world().distance_to(m.player.pos)
	var me := _charging_me()
	var on_ship := state == "charge" and target is ShipMark
	if not me and dist > 3000.0 and not marked and not on_ship:
		return
	# (charging on a ship: no banner across the view any more, the Developer 2026-12-09 #10: "removing the verbose warning ... just
	# have it as a heads up notification highlighting the HL class": the toast says it once (FleetDamage / EvacPressure), and the
	# Heavy Laser-class itself is marked: its brackets on screen, the edge arrow off it, as when it's on you)
	var hud: Hud = m.hud
	var red := Color(1.0, 0.18, 0.15)
	var pulse := 0.5 + 0.5 * sin(t * (16.0 if me else 8.0))
	var q := hud._proj(eye_world())
	var label := "HEAVY LASER  %s" % ("%d m" % roundi(dist) if dist < 1000.0 else "%.1f km" % (dist / 1000.0))
	if q.z > 0.0 and Rect2(20, 20, w - 40, h - 40).has_point(Vector2(q.x, q.y)):
		var s := Vector2(q.x, q.y)
		var r := clampf(9000.0 / maxf(dist, 1.0), 18.0, 48.0)
		var spin := t * (5.0 if me else 2.5)
		for i in 4:
			var a := spin + i * TAU / 4.0
			var c := s + Vector2(cos(a), sin(a)) * r
			var u := Vector2(cos(a + 2.4), sin(a + 2.4)) * r * 0.45
			var v := Vector2(cos(a - 2.4), sin(a - 2.4)) * r * 0.45
			ci.draw_polyline(PackedVector2Array([c + u, c, c + v]), red, 2.5)
		ci.draw_circle(s, 3.5, Color(red, pulse))
		ci.draw_string(f, s + Vector2(-80, r + 18), Lang.t(label), HORIZONTAL_ALIGNMENT_CENTER, 160, 14, red)
	elif me or on_ship:
		var cc := Vector2(w * 0.5, h * 0.5)
		var d := (Vector2(q.x, q.y) - cc) if q.z > 0.0 else Vector2(q.x, q.y)
		d = d.normalized() if d.length() > 0.001 else Vector2.RIGHT
		var e := cc + d * minf(w * 0.5 - 50.0, (h * 0.5 - 50.0) / maxf(absf(d.y), 0.01)) if absf(d.y) > 0.01 else cc + d * (w * 0.5 - 50.0)
		e.x = clampf(e.x, 50.0, w - 50.0)
		e.y = clampf(e.y, 50.0, h - 50.0)
		var n := d.orthogonal()
		ci.draw_colored_polygon(PackedVector2Array([e + d * 18.0, e - d * 9.0 + n * 11.0, e - d * 9.0 - n * 11.0]), Color(red, 0.5 + 0.5 * pulse))
		ci.draw_string(f, e - d * 32.0 + Vector2(-70, 5), Lang.t(label), HORIZONTAL_ALIGNMENT_CENTER, 140, 12, red)
	if me:
		# the whole view's edge burning red with the charge, thicker and faster to the shot
		var ke := clampf(st / CHARGE_T, 0.0, 1.0)
		var bt := lerpf(14.0, 46.0, ke)
		var ec := Color(red, (0.28 + 0.42 * ke) * (0.55 + 0.45 * pulse))
		ci.draw_rect(Rect2(0.0, 0.0, w, bt), ec)
		ci.draw_rect(Rect2(0.0, h - bt, w, bt), ec)
		ci.draw_rect(Rect2(0.0, bt, bt, h - bt * 2.0), ec)
		ci.draw_rect(Rect2(w - bt, bt, bt, h - bt * 2.0), ec)
		var msg := "⚠ HEAVY LASER ON YOU  重光線級照射  GET BEHIND COVER"
		var fs := 34
		var tw := f.get_string_size(Lang.t(msg), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		ci.draw_rect(Rect2((w - tw) * 0.5 - 16.0, h * 0.24 - 40.0, tw + 32.0, 54.0), Color(0.0, 0.0, 0.0, 0.55))
		ci.draw_string(f, Vector2((w - tw) * 0.5, h * 0.24), Lang.t(msg), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(red, 0.75 + 0.25 * pulse))
		var bw := 360.0
		var k := clampf(st / CHARGE_T, 0.0, 1.0)
		ci.draw_rect(Rect2((w - bw) * 0.5, h * 0.24 + 10.0, bw, 8.0), Color(red, 0.25))
		ci.draw_rect(Rect2((w - bw) * 0.5, h * 0.24 + 10.0, bw * k, 8.0), red)


## A rising alarm whoop: a sweep with a second voice a fifth up, hard-edged enough to cut through the guns.
static func _whoop(secs: float) -> AudioStreamWAV:
	var rate := 22050
	var n := int(rate * secs)
	var data := PackedByteArray()
	data.resize(n * 2)
	var ph := 0.0
	for i in n:
		var u := float(i) / float(n)
		ph += TAU * lerpf(520.0, 1350.0, u) / float(rate)
		var env := minf(1.0, minf(float(i) / 80.0, float(n - i) / 300.0))
		var v := clampf(sin(ph) * 1.6, -1.0, 1.0) * 0.5 + clampf(sin(ph * 1.5) * 1.6, -1.0, 1.0) * 0.3
		data.encode_s16(i * 2, int(clampf(v * env, -1.0, 1.0) * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.data = data
	return wav


static func _tone(hz: float, secs: float) -> AudioStreamWAV:
	var rate := 22050
	var n := int(rate * secs)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		var env := minf(1.0, minf(float(i) / 60.0, float(n - i) / 200.0))
		data.encode_s16(i * 2, int(clampf(sin(TAU * hz * float(i) / rate) * env * 0.6, -1.0, 1.0) * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.data = data
	return wav


func _exit_tree() -> void:
	all.erase(self)
