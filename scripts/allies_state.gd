extends Node3D
## Part of allies.gd, split by layer (tools/split_gd.py; docs/architecture/README.md).
## Layer 1 of 6: every member variable, constant, enum, signal and inner class (Unit, Kit, Ring)
## Holds no behaviour of its own beyond what was moved here verbatim; the finished
## object is allies.gd, which extends the top layer.

signal unit_destroyed(u)

const SLOT_BASE := 100
const DEFS_PATH := "res://data/allies.json"
const MeshLib := preload("res://scripts/ally_meshes.gd")
const CONTACT_R := 700.0  # a formation's edge this close: the unit is prey
const THINK_HZ := 5.0
const STATE_HZ := 5.0
const REFRESH := 2.0
const EVENT_HZ := 10.0
const GRAVITY := 9.8
const BULLET := 1100.0  # Weapons.BULLET_SPEED (traced rounds)
const MAX_PROJ := 160
const SMOKE_N := 3072
const GLOW_N := 384
const CLING_N := 96
const ENGINE_VOICES := 3
const BURN_TIME := 50.0  # a wreck burns this long, then smoulders

class Unit extends RefCounted:
	# The swarm's view of it (see the header).
	var slot := 0
	var pos := Vector3.ZERO
	var sim_pos := Vector3.ZERO
	var vel := Vector3.ZERO
	var agl := 0.0
	var alive := true
	var radius := 4.0
	var mgr  # Allies
	# The vehicle.
	var id := 0
	var type := ""
	var def: Dictionary
	var kit  # Kit
	var ki := 0  # its instance in the kit's MultiMeshes
	var group := -1
	var order := "hold"
	var rk := 1.0  # its group's "range_k": x its direct-fire guns' reach (a line's hull-down tanks firing only at what reaches the wire)
	var yaw := 0.0
	var speed := 0.0
	var top := 0.0
	var up := Vector3.UP
	var level := false  # stands level whatever the ground (the G-05 on its jacks: Resupply._rig_visual)
	var xf := Transform3D.IDENTITY  # hull, world
	var txf := Transform3D.IDENTITY  # turret
	var gxf := Transform3D.IDENTITY  # gun
	var turret := 0.0  # relative to the hull (rad)
	var gun := 0.0  # elevation (rad)
	var want_turret := 0.0
	var want_gun := 0.0
	var tr_rate := 0.7  # turret slew (rad/s)
	var gun_rate := 0.25
	var gmin := -0.14
	var gmax := 0.3
	var trav := TAU  # traverse limit either side (rad)
	var recoil := 0.0
	var hp := 100.0
	var hp_max := 100.0
	var armour := 1.0
	var route := PackedVector3Array()
	var wi := 0
	var road_top := 0.0  # m/s on a road, a custom mission's wheels (the def's "road_speed"; 0: `top` everywhere)
	var on_road := false
	var loop := false
	var dest := Vector3.INF
	var ends := Vector3.INF  # (a group with a "route": this one's own place at its end, whatever it's ordered later: arrived())
	var paused := false  # stopped on its road till it's told to drive (order "stop" / "drive"; a group's "waits")
	var face := 0.0
	var lead: Unit = null  # the one ahead in its column
	var spacing := 30.0
	var fire_at := Vector3.INF
	var rally := Vector3.INF
	var target := -1  # the BETA its main weapon is laid on: its id, -1 none (THE BETA STORE: the id held, not the record: Allies._rec)
	var aim := Vector3.INF  # world point the guns are laid on
	var aim_w := -1  # which weapon laid them
	var cool := PackedFloat32Array()
	var burst := PackedInt32Array()
	var btime := PackedFloat32Array()
	var baim: Array[Vector3] = []  # each weapon's aim point for its burst / salvo
	var salvos := PackedInt32Array()  # salvos / shells fired per weapon (projectile ids)
	var akind := PackedByteArray()  # per weapon: 0 laid on a creature, 1 on an area
	var stopped_t := 0.0
	var held_back := false  # (a group's "held_back": BETA ignore it and it can't be hurt until order(group, "expose"): BEACHHEAD's engineers)
	var latched := 0:  # (its setter: Allies._cl_ids, the vehicles with Tank-class on them; stage 4)
		set(v):
			if (v > 0) != (latched > 0) and mgr != null:
				mgr._cl_mark(id, v > 0)
			latched = v
	var dead_t := -1.0
	var burn_t := 0.0
	var ammo := PackedInt32Array()  # per weapon: rounds left (-1: no limit; its "ammo")
	var walker: Node3D = null  # a WALKER's model (its "scene"; null: drawn by its kit), and its far LOD
	var walker_far: Node3D = null
	var walk_ap: Array[AnimationPlayer] = []  # [near, far]
	var walk_aim: Array[A6Aim] = []
	var mech_spin := 0.0  # (def "mech": _mech_tick; the faster of the two rotaries')
	var mech_spin_g := PackedFloat32Array([0.0, 0.0])  # each rotary's own (0 still .. 1 at speed): only one with work of its own spins up
	var mech_shot_t := PackedFloat32Array([-9.0, -9.0])  # _t of each rotary's last round out (its heat, smoke and roar follow real rounds)
	var mech_hover := 0.0
	var mech_lift := 0.0  # m up over the roofs on its units
	var mech_vy := 0.0  # (< 0: falling, knocked down or dead in the air: _mech_drop)
	var mech_stuck := 0.0  # s up on its units and not getting anywhere
	var mech_sea := false  # (an A-10 over water deeper than MECH_SEA_D: it can't stand there, it hovers)
	var mech_home := Vector3.ZERO
	var mech_leash := MECH_LEASH  # (a group's own "leash": m it may walk up from its post; LASERJAGD - HORDE's line A-10s stay behind the trench)
	var mech_redeploy := false  # (off to a new post: guns cold till it's within MECH_HOVER_D of it: THE SEAWALL's A-10s at the breach)
	var mech_think := 0.0
	var mech_keep := PackedFloat32Array([0.0, 0.0])  # (per rotary, as the sweep below)
	var mech_thick := PackedInt32Array([0, 0])
	var mech_los_id := PackedInt32Array([-1, -1])
	var mech_los_ok := PackedByteArray([0, 0])
	var mt1 := 0.0  # THE RIGHT ROTARY's own lay (yaw, pitch), where it's wanted, and whether its aim is in its arc (_mech_lay2); the left's is turret / gun
	var mg1 := 0.0
	var mwt1 := 0.0
	var mwg1 := 0.0
	var m1_ok := false
	var net_t1 := 0.0  # (a client: the host's lay of the right rotary, from its state)
	var net_g1 := 0.0
	var ev_t := PackedFloat32Array([-100.0, -100.0])  # (a client: when each rotary's last fire event came; quiet a while and it spins down)
	var mech_peel := -1  # (the creature the right rotary peeled off for, last logged)
	var mech_held := 0  # (rounds held: its rotary not on the mark, MECH_HOLD_OFF; the log)
	var mech_mass_hits := 0
	var mech_rear := false  # the rotaries swung down and over, over the shoulder behind it
	var mech_out := false  # the aim is beyond both gun arcs
	var mech_turning := false
	var mech_turn_rear := false  # (turning its back onto the aim, for the guns over the shoulder)
	var mech_wrecked := false  # (a Destroyer at full tilt: down for good, alive but finished)
	var mech_cling := 0  # clingers last put on its model
	var mech_piled := false
	var mech_puff := 0.0
	var mech_tier := 0  # how far it is from this machine's camera: 0 near, 1 past MECH_CHEAP_D (fewer flashes and puffs), 2 past MechModel.lod_far (its silhouette; its rounds thinned: _round_kind)
	var mech_rl_t := 3.0  # s to its next look for a reloading stand (Allies._mech_reload; none in the first seconds: everyone's in)
	var mech_still_t := 0.0  # s it has stood still, unhurt (the pose held after MECH_HOLD_T)
	var mech_posed0 := 0.0  # (its model's posed_t when it last moved: the pose held only after MECH_HOLD_T of real posing since)
	var mech_hp_seen := 0.0
	var mech_log := OS.get_cmdline_user_args().has("--a10-ai-test") or OS.get_cmdline_user_args().has("--a10-ai-log")
	var mech_loop: AudioStreamPlayer
	var mech_wind: AudioStreamPlayer
	var mech_whine: AudioStreamPlayer
	var mech_bus := -1  # its sound's bus (AllyMech<n>: level, low-pass and pan by where it is from the pilot's head, _mech_audio)
	var sw_a := PackedVector3Array([Vector3.INF, Vector3.INF])  # SWEEP (_mech_sweep), per rotary: the line across the group it walks along, a -> b
	var sw_b := PackedVector3Array([Vector3.ZERO, Vector3.ZERO])
	var sw_k := PackedFloat32Array([0.0, 0.0])  # 0..1 along it
	var sw_rate := PackedFloat32Array([0.0, 0.0])  # /s
	var sw_t := PackedFloat32Array([0.0, 0.0])  # s left of this pass
	var sw_mass := PackedByteArray([0, 0])  # (across a formation's mass, not creatures it can see)
	var tk := PackedByteArray()  # per weapon: the kind of creature it's laid on (KIND_I)
	var wcur := PackedInt32Array()  # per weapon: the id of the BETA it's on, -1 none (STICKY: kept while it's good, _target_for; its record: Allies._rec)
	var walk_heat := Vector2.ZERO  # its barrels' heat: the pods, the wrists (A6Livery.set_heat; "heat" on a weapon)
	var heat_sent := Vector2.ZERO
	var fired_t := Vector2(-99.0, -99.0)  # (_t of each barrel set's last real round: the hot halo only shows while it's firing)
	var heat_puff := Vector2.ZERO  # (s to its barrels' next wisp: the pods, the wrists)
	var swim_k := 0.0  # (an amphibious walker: 0 on its feet .. 1 swimming, pitched forward on its jets; _walker_water)
	var under := false  # its torso under the sea: guns silent
	var swim_fx := 0.0
	var leg_hp := Vector2.ZERO  # (a walker with "leg_hp": its legs, left and right; one gone: it falls, downed)
	var downed := false  # (Swarm reads it: a machine lying in the dirt)
	var down_t := -1.0  # s since it began to fall
	var down_side := 1.0  # the side it falls to (+1 its right; 0: onto its back)
	var knocked := false  # (down, not broken: it gets back up after GETUP_S, if it lasts; a leg gone: never)
	var shove_dir := Vector3.ZERO  # (knocked: the way the charge flings it, flat)
	var anim_down := false  # (its model has the knock-down animations: they pose it, not a tilt of the whole model)
	var solid_r := 0.0  # (its body to the BETA: Swarm._solid_push, via Allies.solids)
	var leg_fx_t := 0.0
	var livery: Variant = ""
	var crew0 := 0
	var crew_n := 0
	var troops0 := -1
	var troops_n := 0
	var troops_out := false
	var plain := false  # (no gun, no weapon, no legs: the guns' loop only places it; stage 4, Allies.update)
	var troops_fig := 0  # (the figures made for its squad, whatever troops_n is set to since; stage 4, Allies._crew)
	var troops_vis := 0  # (how many of them are shown now: _show_figure / _hide_figure)
	var dirty := true  # turret / gun moved: re-place them
	var hull_dirty := true  # the hull moved too
	var placed_tick := -1  # the tick it was last re-placed (its crew follow it that tick)
	var near_d := INF  # nearest BETA it has seen (individual or formation edge)
	var los_id := -1  # the creature last checked for a sight line, and the answer
	var los_ok := false
	var deploy := 0.0  # seconds stopped before indirect fire (jacks down)
	var parked := false  # at its place, facing the front: no driving until new orders
	var asleep := false  # OUT OF THE FIGHT (Allies._sleep_tick): not simulated at all till a pilot or the BETA come near
	var tracked := false
	var turn_rate := 0.5
	var accel := 2.0
	var contact_t := -100.0
	var prey_at := Vector3.INF  # (set: hunted only within prey_r of it: REFUGEE (NEW)'s fleeing cars, eaten at the roadblock
	var prey_r := 0.0  # on the cut road, never a lure that drags a whole wave off the town: scripts/civ_traffic.gd)
	var hit_t := -100.0
	var scrape_t := -100.0  # (a walker: when a Destroyer last ran through it without charging it: _walker_scrapes)
	var dhit_t := -100.0  # (... and when one last charged it)
	var dmg_sent := 0.0  # (the wear shown on its armour: _walker_wear)
	var dfx_t := 0.0  # (s to its next spark from a battered body)
	var focus_on := false  # (a walker with "focus": the bearing its torso holds to: _walker_focus)
	var focus_b := 0.0
	var focus_dir := Vector2.ZERO
	var focus_cos := 1.0
	var focus_p := Vector3.INF
	var focus_t := 0.0
	var think_i := 0
	var lod_n := 1  # (host) its drive, guns and placing every lod_n-th tick (Allies.update: SIMULATION LOD)
	var far := false  # drawn with its kit's far LOD (_draw_lod: past FAR_D from the camera)
	var lod_acc := 0.0
	# Client puppet: the last state from the host.
	var snap_pos := Vector3.INF
	var snap_yaw := 0.0
	var snap_speed := 0.0
	var snap_t := 0.0
	var flags := 0
	# Net: what was last sent.
	var sent := PackedInt32Array([-1, -1, -1, -1, -1, -1, -1, -1, -1])
	var sent_t := -100.0

	func ally_hit(part: String, amount: float, kind: String) -> void:
		mgr._hurt(self, amount, kind)

	func ally_latched(count: int) -> void:
		latched = count


class Kit extends RefCounted:
	var parts: Dictionary
	var hull: MultiMesh
	var tur: MultiMesh
	var gun: MultiMesh
	# The far LODs (ally_meshes.gd's "*_far"; null: none, the near mesh is drawn at every range). A vehicle is
	# in one set or the other (Unit.far); the other's instance is HIDDEN.
	var fhull: MultiMesh
	var ftur: MultiMesh
	var fgun: MultiMesh

	func h(far: bool) -> MultiMesh:
		return fhull if far and fhull != null else hull

	func t(far: bool) -> MultiMesh:
		return ftur if far and ftur != null else tur

	func g(far: bool) -> MultiMesh:
		return fgun if far and fgun != null else gun

	func all() -> Array:
		return [hull, tur, gun, fhull, ftur, fgun].filter(func(m): return m != null)
	var cap := 0
	var n := 0
	var ids := PackedInt32Array()  # its vehicles (ids: no reference cycle with Unit.kit)
	var turret_at := Vector3.ZERO
	var gun_at := Vector3.ZERO
	var muzzle := Vector3.ZERO
	var mg_at := Vector3.ZERO


## A write-once ring of billboard instances (ally_puff / ally_glow shaders).
class Ring extends RefCounted:
	var mm: MultiMesh
	var mat: ShaderMaterial
	var i := 0

	func emit(at: Vector3, birth: float, life: float, s0: float, s1: float, col: Color, vel := Vector3.ZERO) -> void:
		# (vel rides in the basis' x column, over the identity's 1: ally_puff carries the puff along with it)
		mm.set_instance_transform(i, Transform3D(Basis(Vector3.RIGHT + vel, Vector3.UP, Vector3.BACK), at))
		mm.set_instance_custom_data(i, Color(birth, life, s0, s1))
		mm.set_instance_color(i, col)
		i = (i + 1) % mm.instance_count


var defs := {}
var units: Array = []  # every registered unit (vehicles and others), by slot - SLOT_BASE
var vehicles: Array[Unit] = []  # the vehicles, by id
var asleep_n := 0  # (vehicles OUT OF THE FIGHT right now: --ailodlog)
var groups: Array = []  # {name, units: Array, orders, threat}
var authority := true  # host (or solo): brains and damage
var spectator := false  # (the showcase: the player isn't BETA prey)
var _kits := {}
var _veh_mat: ShaderMaterial
var _t := 0.0  # physics clock (s)
# ONE EACH (the Developer 2026-11-09: "the amphi mechs tend to all fire at the same target wasting ammo when its like 1 soldier"): a unit
# whose def says "one_each": a small BETA (Tank-class, Warrior-class) one of them has its light guns on isn't picked by the others.
const CLAIM_T := 1.5  # s a claim lasts without being renewed
var _claims := {}  # creature id -> [unit id, _t]
var _claim_log := "--a6-ai-log" in OS.get_cmdline_user_args()
var _tick := 0
var _swarm: Swarm

# Crew figures: a slot in both pose MultiMeshes each; one shown, one hidden.
const SquadDraw = preload("res://scripts/squad_draw.gd")
var _squad_draw: SquadDraw
var _crew_mm: Array[MultiMesh] = []
# Only slots 2 and 3 are mounted crew. Their slot indices also seed the uniform shader.
# (on since 2027-01-01: the hidden copies were 265k triangles of THE SEAWALL's 1.6 million at POTATO. --ally-hidden: off, with
# Allies._trim_kits, the A/B)
var _trim_mounted := not ("--ally-hidden" in OS.get_cmdline_user_args())
var _mounted_dirty := true
# Last simulation transforms, including writes in the current tick.
var _figure_xf: Array[Transform3D] = []
var _crew_far := 2  # the far vehicles' crew mesh: 3 the v2 far figure (2: none, the near one)
var _fu := PackedInt32Array()  # owner vehicle id
var _floc := PackedVector3Array()  # local position (hull / turret) or world (troops)
var _fpart := PackedByteArray()  # 0 hull, 1 turret, 2 world (a dismount)
var _fpose := PackedByteArray()  # 0 stand, 2 hatch, 3 sit (the stand mesh, lower)
var _fyaw := PackedFloat32Array()
var _fph := PackedFloat32Array()  # animation phase
var _fshow := PackedByteArray()  # which mesh shows it: 0 stand, 1 stride, 2 crew, 255 hidden
var _falive := PackedByteArray()
var _fgo := PackedVector3Array()  # dismounts: where they're running to
var _fturn := PackedByteArray()  # dismounts: turned (to shoot) since last placed
var HIDDEN := Transform3D(Basis().scaled(Vector3.ONE * 0.0001), Vector3(0, -9999, 0))

# Projectiles (struct of arrays; _pn live, packed at the front by swap-remove).
var _pn := 0
## Indirect rounds (shells and rockets) over the mission (host): fired, burned by the Laser-class, landed (the fire
## missions' log: StorySortie prints them per barrage).
var ind_fired := 0
var ind_burned := 0
var ind_landed := 0
## --artylog (tests): every 10 s that rounds landed, how many, how near the player and how many in the player's
## sight (the burst's top over the ground between: is a barrage something the pilot can see?), and the burned.
var _arty_log := OS.get_cmdline_user_args().has("--artylog")
var _al_n := 0
var _al_near := 0
var _al_seen := 0
var _al_min := INF
var _al_t := 0.0
var _al_burned0 := 0
var _pp0 := PackedVector3Array()  # launch point
var _pv0 := PackedVector3Array()  # launch velocity
var _pt0 := PackedFloat32Array()  # launch time
var _pT := PackedFloat32Array()  # flight time to the aim point
var _pk := PackedByteArray()  # 0 shell (flat), 1 artillery, 2 rocket, 3 an AL (chaff) shell (AL_K)
var _pdmg := PackedFloat32Array()
var _psp := PackedFloat32Array()  # splash radius
var _pu := PackedInt32Array()  # firing unit
var _ps := PackedInt32Array()  # salvo number * 64 + rocket index
var _pchk := PackedByteArray()  # laser check done
var _ptr := PackedFloat32Array()  # next trail puff
var _pslot := PackedInt32Array()  # instance in the streak / rocket MultiMesh
var _streak_mm: MultiMesh
var _rocket_mm: MultiMesh
## (2026-10-25) The guns' indirect shells in flight: faint streaks (shaders/shell_streak.gdshader), not the yellow
## slugs they were ("yellow nerf darts"); the same slots as _streak_mm's (one or the other draws a round).
var _ishell_mm: MultiMesh
## The heavy rounds' blasts (ShellImpact: 155 mm shells and rockets landing): GPU-animated, written once.
var _hfx: Node3D
var _streak_free := PackedInt32Array()
var _rocket_free := PackedInt32Array()
## THE AL SHELLS (the Developer 2026-10-26, LASERJAGD NEW #2: "the AL chaff appears without the rounds being fired"):
## anti-laser rounds are real shells now, fired from the guns (fire_al), flying as bright streaks (_alshell_mm, their own
## small pool), and the Laser-class shoot at them on the way down (_al_engage: LaserNet.intercept, its recharge, its
## sight lines, the chaff already up in the way). One shot down bursts EARLY where it was hit, a smaller cloud scattered
## wherever that was (short, high, off to the side); one that gets through bursts over its aim point, a whole cloud
## (Chaff.al_cloud). Only clouds that really form over or near a group blind it (Chaff.blocks, height-aware for these),
## so the window (StorySortie.window_state) is what the salvo really did. Capped: AL_MAX shells a salvo, AL_POOL in the air.
const AL_K := 3
const AL_MAX := 16
const AL_POOL := 32
const AL_STAGGER := 5.0  # s: the salvo's shells leave the guns over this long
const AL_BURST_H := 140.0  # m: the fuze's height over the aim point
const AL_LOOK := 0.5  # share of the flight past which the Laser-class have it (coming down at them)
const AL_CHECK := 0.4  # s between their looks at each shell
const AL_ENGAGE_P := 0.3  # a look's chance a charged one takes it (they pick at the sky; some slip through)
var _alshell_mm: MultiMesh
var _al_free := PackedInt32Array()
var _al_q: Array = []  # [fire at (s, _t), unit id, weapon index, the burst point]: the salvo still to leave the guns
var _al_seq := 0
## The AL salvos' tally (the host's): fired, shot down, burst over their aim; every cloud they made (AL AUDIT)
var al_fired := 0
var al_shot := 0
var al_through := 0
var al_clouds := 0
var al_log: Array = []  # [t, "shot" | "through", where, flat m off its aim]
var _smoke: Ring
var _glow: Ring
var _cling_mm: MultiMesh
var _cling_used := 0

# Targeting cache (10 Hz): the swarm's living individuals.
var _ac: Array = []
var _ap := PackedVector3Array()
var _ak := PackedByteArray()
var _ai := PackedInt32Array()  # (the cached ones' ids, by the same index: THE BETA STORE)
var _apk = null  # WINGPICK: the allies' native walks (AllyPick; Allies._apk_start)
var _apk_tried := false
var _edge_rows := PackedFloat64Array()  # (_edge: the awake formations' [x, z, rx, rz], this tick's)
var _edge_tick := -1
var _cprev := PackedVector3Array()  # by creature id: its position at the last cache
var _cvel := PackedVector3Array()
var _cache_t := 0.0
const K_DIRECT := 0
const K_SHELL := 1
const K_INDIRECT := 2
const K_ROCKET := 3
const KIND_I := {"tank": 0, "warrior": 1, "grappler": 2, "destroyer": 3, "laser": 4}
const W_BIG := [1.0, 1.1, 4.0, 3.0, 6.0]  # main guns: the big ones first
const W_SMALL := [1.6, 2.0, 0.6, 0.05, 3.0]  # machine guns: the small ones
const SCAN_N := 56  # individuals looked at per think (a rotating window of the cache)
## STICKY (the Developer 2026-11-04, of the A-6s: "they go apeshit trying to shoot random lone soldiers"): a gun stays
## on its creature while it's alive, unlatched, in range and was in sight; the rotating scan only takes it off for one
## under this share of the distance (each think's window handed it a different small one: it never kept one)
const STICK_K := 0.5
## (the Developer 2026-11-04: "allow some firing into destroyers frills, nobodys perfect"): this share of the picks that
## find a Destroyer's frill facing them take it anyway (the rounds wasted on the armour)
const FRILL_ANYWAY := 0.3
var _bmass := PackedByteArray()  # per formation: 1 while it still has a mass (_refresh_mass)
var _bm_i := 0

var _laser_cd := PackedFloat32Array()

# Audio: engine loops on their own panned buses.
var _eng_players: Array[AudioStreamPlayer] = []
var _eng_bus := PackedInt32Array()
var _eng_unit := PackedInt32Array()
var _eng_streams := {}
var _eng_pick := PackedInt32Array([-1, -1, -1])
var _eng_pd := PackedFloat32Array([INF, INF, INF])
var _audio_t := 0.0
var _mute_audio := OS.get_cmdline_user_args().has("--noallyaudio")  # tests: A/B the allied engines and guns
var _hold_fire := OS.get_cmdline_user_args().has("--allyholdfire")  # tests: nobody fires (let the BETA reach them)

# Net.
var _state_t := 0.0
var _ev_t := 0.0
var _evq := StreamPeerBuffer.new()
const EV_FIRE := 1
const EV_INTERCEPT := 2
const EV_DEAD := 3
const EV_A10RL := 5  # (an A-10's drum change at a stand: unit, the sides as bits; Allies._mech_reload)
const EV_AL := 4  # (NET 84: an AL shell fired: unit, its seq, the burst point; Allies.fire_al)

# --prof
var _prof_on := OS.get_cmdline_user_args().has("--prof")
var _pf_us := 0
var _pf_n := 0
var _pf_worst := 0
var _pf_t := 0.0
var _pf_shots := 0
var _pfs := PackedInt64Array([0, 0, 0, 0, 0, 0])
var _pf_round_us := 0
var _pf_hits := {}  # BETA attacks on allied vehicles by kind, this --prof window


var _gen_contact := {}  # other registered things: [last check time, result]


# ------------------------------------------------------------------------------------------
# Spawning
# ------------------------------------------------------------------------------------------

## Every group in the mission's "allies" list (call on every machine, in the same order).
## (THE ARMY'S AIM, a mission's "ally_aim" (REFUGEE (NEW), the Developer 2026-11-02: "don't thin out tanks IFVs etc, I want
## it a battle, but you could make them a bit less accurate esp at longer ranges"): {"near": m, "far": m, "spread_x": the
## direct fire's spread multiplier at "far" and beyond (1 at "near"), "shell_scatter": a main gun's shell lands up to
## this share of the range off its mark at "far" (0 at "near")}. None: as before.)
var aim := {}


# --- walkers (a skinned model of its own: the A-6 Intruder TSA) ---

const WALKER_FAR_D := 450.0  # m: its far LOD past this (it's 25 m tall)
static var _empty_mesh: ArrayMesh


# --- THE A-10 TSA as an ally (def "mech": a MechModel of that style, not a skinned glb; docs/a10_tsa_role.md) --------------------------
# (the Developer 2026-11-07: "hook up some targeting and movement AI, it wants to prioritise obliterating swarms if theres the option, it may
# choose to ignore the odd tank class if there are allies nearby capable of dealing with it (saves ammo)".) It holds its ground: faces the
# threat, spins up, and holds the trigger on the thickest BETA in reach. Walks short moves, hovers long ones; with nothing in reach but BETA
# coming, it may walk up to MECH_LEASH m from where it was put, and back when they're gone.
const MECH_LEASH := 180.0
const MECH_CLIMB_V := 30.0  # m/s up onto a deck (THE SEAWALL's walkway) or down off it, on its units
const MECH_CLIMB_LOOK := 3.0  # s ahead it looks for one
const MECH_TURN_STEP := 3.2  # m: a foot's distance from the turn's centre (PilotMech.TURN_STEP_M: this one's hips are wider; 4.5 the old A-10's, 3.2 the kitbash's, legs 1.56 m out)
## ITS LODs (the Developer 2026-11-07: "do a cheapo version that isnt within the players view (e.g. 150m), and then an ultra cheapo for super far ...
## heavily abbreviated firing mechanics to simulate a minigun firing without actually spamming that many rounds", "it will mostly be standing still
## and firing"): standing still and unhurt for MECH_HOLD_T, at any distance, its body isn't posed (MechModel.pose_hold: a TSF standing has no
## idle motion, so nothing shows; only the rotaries lay, swing and spin; a hit, a step or a turn and it's posed again at once); past
## MechModel.lod_far, the silhouette, and of each MECH_THIN rounds one flies, the rest strike where they'd land at once (no round in
## the air, no tracer). Off screen it isn't posed anyway (MechModel's animation LOD).
const MECH_CHEAP_D := 150.0
const MECH_HOLD_T := 1.0  # s standing before the pose is held (the gait settled)
const WALK_FLASH_FAR := 900.0  # (m: the A-6's full muzzle flash out to here: _walker_flash)
const MECH_THIN := 6
static var mech_lod := not OS.get_cmdline_user_args().has("--a10-lod=off")  # (off: always near, to measure what they save)
const MECH_THICK := 3  # BETA in a group: from here it holds the trigger down; below, a second's burst and a pause
const MECH_GROUP_CELL := 135.0  # m: what counts as one group (the Developer 2026-11-09: "prioritise big groups over the odd lone tank class"; the waves are looser than a MECH_CELL now)
const MECH_MASS_MIN := 8  # a formation this big is a swarm; smaller, its creatures are picked off
const MECH_MASS_LOOK := 96  # a formation's creatures looked at for its nearest live ones (_mass_aim)
const MECH_STRAY_R := 650.0  # m: a smaller one still in its mass this close gets a short pass (_stray_aim)
var _a10_test_done := false  # (--a10-ai-test: one by the pilot's machine)
const MECH_HOVER_D := 120.0  # m to go: it gets up on its units
const MECH_EDGE := 3.0  # m: on its legs it stops this short of THE SEAWALL walkway's edge
const MECH_CRUISE_LIFT := 65.0  # m up on a long move, over the city
const MECH_FIRE_LIFT := 4.0  # m: up on its units higher than this, its guns are quiet (the Developer's playtest 2026-11-11: "a10s firing in midair")
const MECH_CLEAR_R := 9.0  # m of open ground round the spot an A-10 sets down on beside a roof (_mech_clear_spot)
const MECH_CLEAR_MAX := 90.0
const MECH_SHOT_WIN := 0.25  # s since a rotary's last round out that it still reads as firing (heat, smoke, the roar)
const MECH_BLD_END := 6.0  # m short of its mark the building test stops (the mark may stand against a wall: Wingman's rule)
const MECH_STUCK_S := 6.0
const MECH_SEA_D := 4.0  # m of water: deeper and it hovers, it can't stand there
const MECH_LOOK := 700  # BETA looked at per think, for the thickest cell
const MECH_CELL := 45.0  # m
const MECH_COVER_R := 450.0  # m: an ally this close can deal with a stray Tank-class
const MECH_CLOSE := 170.0  # m: anything this close it shoots regardless
## The rotaries' arcs (the Developer 2026-11-07: "left and right lateral swivel guns make a little less, and only let it swivel in the forward
## position so it doesnt clip if its down, it clips through the pauldron"): ahead, "traverse" either way and down to MECH_SWIVEL_DOWN; below
## that (swinging over to behind it) square, no swivel at all; behind, only what's within MECH_REAR_TOL of dead astern (it turns its back on it).
const MECH_SWIVEL_DOWN := 60.0  # deg
const MECH_REAR_TOL := 3.0  # deg
const MECH_REAR_TURN := 999.0  # (120 till the Developer's playtest 2026-11-09: "a10s seem to enjoy facing backwards adn firing": always its front now)  # deg off its nose: past this it turns its back on the aim rather than its front
## SWEEPS (the Developer 2026-11-07: "rework the targeting AI so it fires in sweeping spreads across large groups if possible rather than flicking
## between single targets with short bursts"): on a group (MECH_THICK in a cell and up) it lays on one end of the group, side to side as it sees it,
## and walks the stream across to the other end at MECH_SWEEP_V, trigger held, easing at the ends; then it looks again and comes back across
## whatever's there now. A formation's mass the same, MECH_SWEEP_MASS wide. Singles and strays: a short burst each, as before.
const MECH_SWEEP_V := 32.0  # m/s along the line
const MECH_SWEEP_DEG := 18.0  # deg/s at most (close in, the same speed would whip the guns round)
const MECH_SWEEP_MIN := 26.0  # m: a narrower group padded out to this
const MECH_SWEEP_MAX := 170.0
const MECH_SWEEP_R := 80.0  # m round the thickest cell's nearest creature: its group
const MECH_SWEEP_MASS := 90.0  # m
## It opens fire inside this (the Developer's test 2026-11-07: from its full 1.4 km, 900 rounds for one kill on a group that had stopped out
## there): the rounds' scatter grows with range, the band doesn't.
const MECH_OPEN_R := 1000.0
const MECH_BAND_D := 11.0  # m: each round of a sweep anywhere this far short of / beyond its line
const MECH_BAND_W := 4.0  # m: and this far either side along it
## THE BARRELS' LINE (the Developer 2026-11-12: "the A10's firing doesnt respect their gun barrels line of sight properly", "allow them to turn
## faster if necessary but their miniguns should reasonably aim at what they fire"): a round leaves along its rotary as drawn, within
## MECH_CONE of it; one whose mark is further off the barrel than MECH_HOLD_OFF isn't fired at all (a burst going on while the gun or body
## is still coming round: those rounds held, not spent). Before, each round flew straight at its mark wherever the barrels pointed.
const MECH_CONE := 1.2  # deg
const MECH_HOLD_OFF := 6.0  # deg
const MECH_NEAR_THIN := [2, 3]  # one round in this many flies and is drawn near (tier 0) and mid (tier 1); the rest strike at once
const MECH_TRACER_L := 2.6  # its tracers' length, times a rifle round's
## TWO ROTARIES, EACH ITS OWN (the Developer 2026-11-07, "is it plausible to have both cannons target independently since its AI controlled?" -
## "yes"): weapon 0 the left, 1 the right, each with its own aim, sweep and trigger. The left picks as before; the right (_mech_second) peels off
## for a big one close (Grappler, Destroyer's flank: MECH_PEEL_R), else takes a group of its own at least MECH_SPLIT_R from the left's and in its
## arc, else works the left's group with it: the same line the other way and MECH_PAIR_D deeper (two bands crossing), or the left's mark.
const MECH_PEEL_R := 380.0
const MECH_SPLIT_R := 70.0
const MECH_PAIR_D := 16.0
const MECH_NET_IDLE := 1.6  # s: a client's rotary this long without a fire event from the host is quiet (a burst is ~1 s, sustained ones back to back)
## Its sound: the cockpit is its own world (the pilot's head is the listener there), so a 3D player out here is all but silent (the Developer
## 2026-11-07: "the minigun sound isnt working its virtually silent"); plain players on a bus of its own, levelled and panned like the engines.
const MECH_BUSES := 4
const MECH_SND_D := 70.0  # m: the level halves (-6 dB) about every this much further at first


var _mech_count := 0
## --a10-cam=back|side|high|front (tests, recording): a camera of its own on the first A-10, over its shoulder looking where it faces.
var _a10_cam: Camera3D = null
var _a10_cam_mode := ""
var _a10_cam_id := -1
var _a10_cam_hide: Array = []


# --- a walker's legs (the Developer 2026-11-04: "destruction mapping, once leg is gone they fall over and are basically
# done for, destroyers can still ram them over and wreck them, grapplers take quite a few hits to bash them but the damage
# crops up, ... one leg can take maybe 7 good swipes? tank can climb on them and slowly damage joints") ---
# Each leg has "leg_hp" (raw blows: a Grappler's full swipe is 60, a slam 120, so 420 is seven good swipes), on top of
# its body's hp. Grappler blows, Warrior bites (half), Tank-class rams and, while they cling, their gnawing at the
# joints (also part to the legs) land on a leg: the weaker one more often than not (they work on the hurt one). A
# Destroyer's charge takes "ram_leg" off a leg as well as its "trample" off the body; once it's down, a charge wrecks it.
# A leg at zero: it falls over onto that side (FALL_T s), lies there with its guns silent and its walk stopped, and
# the BETA finish it (it's still prey: "downed", which the swarm reads). Smoke, then sparks, from a damaged leg's knee.
# Host decides; the clients see the fall from the state's flags (64 downed, 128 to its right).
const FALL_T := 2.4
const A10_DOWN_TRAMPLE := 0.4  # a downed A-10 (tank_proof) takes this times its trample from each Destroyer contact (every 2 s)
const FALL_DEG := 84.0
const GETUP_S := 12.0  # s on its back before a knocked-down walker gets up (RISE_T to rise)
## KNOCKED (the Developer 2026-11-04: "make the knockdown better rather than a slow topple, a high kinetic smash"): the
## charge slams it over in KNOCK_T s (fast from the first instant, not a topple), flings it SHOVE m back (or aside), it
## hits the ground and bounces once (KNOCK_BOUNCE deg back up, settling), sparks and torn plating where the Destroyer
## struck, a blast of dust round its feet, a wall of it where it lands, the crunch of metal, a pilot near it shaken.
const KNOCK_T := 0.75  # (= the knock_back animation's landing)
## The knock-down animations (tools/blender/a6_wadatsumi.py, the Developer 2026-11-04: "give it actual animations and
## rigging on the skeleton to reflect a knockdown", "like a TSF for its own knockdown, joints move and articulate"):
## knock_back (head on), knock_side_l / _r (thrown to its left / right), then lie_back (lying, struggling, a loop);
## getup_back (RISE_T s); fall_l / fall_r (a leg gone: onto that side, for good). A model without them is tilted whole.
const RISE_T := 3.4
const SHOVE := 9.0
const KNOCK_BOUNCE := 10.0
const KNEE := [Vector3(-4.0, 5.8, 0.3), Vector3(4.0, 5.8, 0.3)]  # hull frame: the left, the right knee


## A Destroyer running through a walker it isn't charging (the Developer 2026-11-07: "one destroyer randomly did nothing when it ran
## through the second got him though, add some damage effects for that instance"): only its own prey takes its charge (Swarm._nx_d_hit),
## so one bound for something else went straight through the A-6 untouched. Now it scrapes past: a spray of sparks and torn plating where
## it struck, the crunch, a gouge out of a leg and the body, the pilot near it shaken; no knockdown. Host, at the BETA cache's 10 Hz.
const SCRAPE_R := 2.0  # m past where its body holds a Destroyer off (Swarm._solid_push: its solid_r + 0.7 of the Destroyer's radius)
const SCRAPE_V := 3.0  # m/s: slower, it's just leaning on it
const SCRAPE_HP := 70.0
const SCRAPE_LEG := 90.0
## Its wear: where a battered A-6 spits sparks and smokes (the hull frame: shoulders, chest, hips, forearms).
const WEAR_AT := [Vector3(-6.5, 15.0, 0.0), Vector3(6.5, 15.0, 0.0), Vector3(0.0, 14.0, -2.5), Vector3(-3.5, 9.0, 0.0), Vector3(3.5, 9.0, 0.0), Vector3(-8.0, 9.5, -3.0), Vector3(8.0, 9.5, -3.0)]


## Tests: --a6scrape=s forces a scrape on the first A-6 at s seconds (a Destroyer at 14 m/s past its right side); --a6hurt=f
## starts every A-6 that fraction hurt (its wear and sparks).
var _scrape_test := float(Array(OS.get_cmdline_user_args()).filter(func(a): return a.begins_with("--a6scrape=")).map(func(a): return a.substr(11)).front() if Array(OS.get_cmdline_user_args()).any(func(a): return a.begins_with("--a6scrape=")) else "-1")
var _hurt_test := float(Array(OS.get_cmdline_user_args()).filter(func(a): return a.begins_with("--a6hurt=")).map(func(a): return a.substr(9)).front() if Array(OS.get_cmdline_user_args()).any(func(a): return a.begins_with("--a6hurt=")) else "-1")


## The walkers' bodies to the swarm (x, z, radius: Swarm._solid_push), rebuilt every tick by update().
var solids := PackedVector3Array()


## SIMULATION LOD (perf pass 3, host; main.gd's _ai_lod has the why): a vehicle more than Swarm.EYE_LOD_MID m
## from every human's eye drives, lays its guns, fires and is placed every 2nd tick (past EYE_LOD_FAR every 3rd;
## in contact never coarser than every 2nd) with that many ticks' time: the same rates, coarser steps. Its
## brain keeps THINK_HZ. Latched on: every tick. Off when the swarm has no eyes (--ai-lod-off, clients).
## LOD_NEAR (perf 2026-11-08, THE SEAWALL's 85 vehicles all inside EYE_LOD_MID of the wall): past LOD_NEAR m every 2nd
## tick too (a unit in the zoom's view reckoned at its distance over the magnification: no 30 Hz judder in the scope).
const LOD_NEAR := 250.0  # (400 till the perf pass 2026-12-05: THE SEAWALL's ~55 units, ally.drive 0.54 ms a tick)
## OUT OF THE FIGHT (the Developer 2026-11-27: "can you drop them out but if we did wander that way and get witin a few km, they are
## simulated again?"): a ground vehicle holding its place with every pilot SLEEP_R m or more off and no BETA formation within
## SLEEP_BETA m of it isn't simulated (no brain, no drive, no guns, no placing): it still stands there, drawn, and can be hit.
## Looked at twice a second: a pilot inside WAKE_R, or BETA inside SLEEP_BETA, and it's live again on the next look.
const SLEEP_R := 4500.0
const WAKE_R := 4000.0
const SLEEP_BETA := 3000.0
var _lod_t := 0.0
## STAGE 4 (docs/multicore_plan.md section 7): the allies' cheaper walks. Each has its own switch back to the old code
## (--ally-targets=old, --ally-crew=old, --ally-cling=old, --ally-solids=old; --ally-old: every one) and --ally-parity
## runs the old walk beside the new one every tick and compares what each would do, exactly (ALLY PARITY at exit:
## Allies.parity_line, main.gd).
##   targets  swarm_targets walks the registry's living entries by their kind (_tg_list), not every slot: by the breach
##            a third to a half of the slots are crowds long gone (null), and each of the rest paid an `is` and an `in`.
##   crew     _crew walks the vehicles and, of each one's figures, only those due this tick, not every figure.
##   cling    _clingers and clinger_points walk the A-10s and the vehicles with Tank-class on them (_cl_ids), not all.
##   solids   the walkers' solids from the list of the vehicles that have one (_solid_ids), not all.
##   loop     update()'s two loops walk _act, the vehicles with anything to do (alive and awake, or a wreck still
##            burning or smouldering), not every vehicle; a parked one's _drive is its one line, inline; a vehicle
##            with no gun, no weapon and no legs (a bus, a car, a truck: _plain) skips the guns' calls.
var _s4_old := "--ally-old" in OS.get_cmdline_user_args()
var _tg_new := not (_s4_old or "--ally-targets=old" in OS.get_cmdline_user_args())
var _crew_new := not (_s4_old or "--ally-crew=old" in OS.get_cmdline_user_args())
var _cl_new := not (_s4_old or "--ally-cling=old" in OS.get_cmdline_user_args())
var _so_new := not (_s4_old or "--ally-solids=old" in OS.get_cmdline_user_args())
var _lp_new := not (_s4_old or "--ally-loop=old" in OS.get_cmdline_user_args())
var _act: Array[Unit] = []  # (loop) the vehicles update()'s loops have anything to do for, by id
var _act_dirty := true  # (a vehicle added, destroyed, asleep or awake, a wreck gone cold: _act made again at the next tick)
var _par := "--ally-parity" in OS.get_cmdline_user_args()
const PAR_NAMES := ["targets", "crew", "cling", "solids", "loop", "parked", "plain"]
var _par_n := PackedInt64Array([0, 0, 0, 0, 0, 0, 0])  # (--ally-parity) per part: compared, different
var _par_bad := PackedInt64Array([0, 0, 0, 0, 0, 0, 0])
var _par_first := ""
var _tg_gen := 0  # (the registry changed: register / unregister)
var _tg_seen := -1
var _tg_list: Array = []  # the registry's entries still there, in slot order...
var _tg_kind := PackedByteArray()  # ...and each one's kind: 0 a vehicle (Unit), 3 a Defences.DefUnit, 4 a SeawallSite.WallUnit, 1 another with `exposed`, 2 any other
var _cl_ids := PackedInt32Array()  # the vehicles with Tank-class on them, by id, ascending (Unit.latched's setter)
var _mech_ids := PackedInt32Array()  # the A-10s (a def with "mech"), by id, ascending
var _solid_ids := PackedInt32Array()  # the vehicles with a solid_r, by id, ascending
## --ally-census (tests): who the allies' tick is spent on (Allies._census_tick; stage 4 of docs/multicore_plan.md).
var _census := "--ally-census" in OS.get_cmdline_user_args()
var _cen_us := {}  # type -> [us think, move, parked, guns, then each one's calls]
var _cen_n := 0
var _cen_t := 0.0
var _cen_fig := 0


# The last _scan: the best individual by size (main guns) and by number (machine guns), and
# their distances; index into the cache, -1 for none.
var _sc_big := -1
var _sc_big_d := INF
var _sc_small := -1
var _sc_small_d := INF
var _sc_heavy := -1  # (the best of the big kinds only: Grappler, Destroyer, Laser; "prefer": "heavy")
var _sc_heavy_d := INF


## THE A-6's FOCUS (the Developer 2026-11-07: "give it some AI improvements so it doesnt spend ages wandering trying to track one lone target"):
## the torso followed whatever its pods (or wrists) had picked, anywhere in its traverse, at 14 deg/s, so one stray Grappler off to a side
## dragged the whole upper body (and the wrists' 35-degree arc) off the wave. Now, once a second, it scores every BETA in reach by bearing:
## its kind's threat (FOCUS_W), more the closer (and four times inside FOCUS_CLOSE m: a big one closing still wins), summed in FOCUS_BIN
## sectors over its traverse, each with half its neighbours'; it settles on the best and holds it until another scores FOCUS_SWITCH times
## more. Its guns pick only within the def's "focus" degrees of that bearing (_scan, _target_for); with nothing to shoot, it faces it.
const FOCUS_W := [1.0, 1.5, 4.0, 6.0, 5.0]  # (KIND_I: tank, warrior, grappler, destroyer, laser)
const FOCUS_BIN := 15.0
const FOCUS_SWITCH := 1.5
const FOCUS_CLOSE := 200.0


## (perf pass 3) At most this many shells / rockets land a tick (each lands where it fell, a tick or two late):
## a battery's salvo arriving together was 3-5 ms in one tick (the blasts, craters, the swarm's and the
## buildings' damage). Direct-fire rounds aren't held.
const IMPACT_BUDGET := 3


const THROW_N := 3  # Tank-class a heavy round near the camera flings (of the ones it kills)


## DRAW LOD: a vehicle past FAR_D from the camera (the zoom inset's magnification counted) is drawn with its
## kit's far meshes (ally_meshes.gd's "*_far": the main masses, a third of the triangles); checked a few times a
## second, every machine (presentation only). A swap hides it in one set and writes its last transforms into the
## other.
const FAR_D := 280.0
const FAR_HYST := 40.0
var _dlod_t := 0.0


## Place the crew: commanders bob and look about in their hatches (and duck at a shot), drivers
## jolt over the ground, gun crews heave shells and cover their ears; dismounts run and kneel.
## EFFECTS & ANIMATION (CPU): ticks between a still crew's own small motions close up (twice that past 700 m);
## 3 as before, POTATO 6. Presentation only: the crews' figures, nothing they do.
static var crew_every := 3


var _ov_r2 := PackedFloat32Array()  # (each kind's body radius, squared: _overrun)


# --- Tank-class clinging on (drawn here: the swarm hides them while they're latched) ---

const CLING_SPOTS := [Vector3(0.9, 1.0, -0.6), Vector3(-0.9, 1.0, 0.5), Vector3(0.2, 1.1, 1.3), Vector3(-0.5, 1.05, -1.4),
	Vector3(1.0, 0.7, 1.2), Vector3(-1.0, 0.75, -0.2)]
var _gnaw_t := 0.0


## THE DRUM CHANGE (the Developer 2026-11-08; A10Reload, A10Rack): standing at a stand with a rotary under MECH_RL_LOW of its drum, that
## side's drum changed there (both, one after the other, if both are low and the stand has them); each side full again as its new drum
## seats. It turns to face the stand and holds still meanwhile (its guns still fire on what comes). Never without a stand: it carries no
## spare. The host decides; a client starts the same change on EV_A10RL.
const MECH_RL_LOW := 0.25


## Has update() anything to do for this vehicle (stage 4, _act)? Alive and awake: its brain, its drive, its guns. Dead:
## _wreck_tick, while it burns and smoulders (BURN_TIME + 120 s) and, an A-10's, for good (its model held still). A wreck
## past that only counted its clocks up, which nothing reads from there on.
func _act_has(u: Unit) -> bool:
	if u.alive:
		return not (authority and u.asleep)
	return (u.dead_t >= 0.0 and u.dead_t < BURN_TIME + 120.0) or (u.walker != null and u.def.has("mech"))


func _act_rebuild() -> void:
	_act_dirty = false
	_act.clear()
	for u in vehicles:
		if _act_has(u):
			_act.append(u)


## --ally-parity: _act against every vehicle's own test, this tick.
func _act_check() -> void:
	var k := 0
	var same := true
	for u in vehicles:
		if _act_has(u):
			if k >= _act.size() or _act[k] != u:
				same = false
				break
			k += 1
	_par_note(4, same and k == _act.size(), "the list has %d, vehicle %d differs" % [_act.size(), k])


## --ally-parity: one compare of an old walk against its new one (allies_state.gd PAR_NAMES).
func _par_note(part: int, same: bool, what: String) -> void:
	_par_n[part] += 1
	if not same:
		_par_bad[part] += 1
		if _par_first == "":
			_par_first = "%s at tick %d (%.1f s): %s" % [PAR_NAMES[part], _tick, _t, what]


## --ally-parity's line at exit (main.gd). "" when nothing was compared.
func parity_line() -> String:
	var n := 0
	var bad := 0
	var parts := PackedStringArray()
	for i in PAR_NAMES.size():
		n += _par_n[i]
		bad += _par_bad[i]
		parts.append("%s %d" % [PAR_NAMES[i], _par_n[i]])
	if n == 0:
		return ""
	return "ALLY PARITY %s: compared %s; %d different%s" % ["PASS" if bad == 0 else "FAIL", ", ".join(parts), bad, "" if _par_first == "" else " (first: %s)" % _par_first]


## WINGPICK (THE BETA STORE, stage 3): the allied units' per-BETA walks (this cache, _scan's window, _edge, the A-10's
## _mech_target walk and _mass_aim's two) in C++ (AllyPick, native/swarm/src/wing_pick.cpp). On with the native swarm;
## --swarm=gd: the GDScript's walks.
func _apk_start() -> void:
	_apk_tried = true
	if Swarm.swarm_mode() != "cpp" or not ClassDB.class_exists("AllyPick"):
		return
	var core = ClassDB.instantiate("AllyPick")
	if not core.bind(PackedFloat64Array(W_BIG), PackedFloat64Array(W_SMALL), CLAIM_T, MECH_CELL, MECH_GROUP_CELL, cos(deg_to_rad(Swarm.CREST_ARC_DEG))):
		return
	_apk = core


## A BETA's record by its id ({}: none). What a unit holds across ticks is the id (THE BETA STORE): never reused, and
## its record stays where it was once it's dead, so the id reads as the record did.
func _rec(id: int) -> Dictionary:
	if id < 0 or _swarm == null or id >= _swarm.creatures.size():
		return {}
	return _swarm.creatures[id]
