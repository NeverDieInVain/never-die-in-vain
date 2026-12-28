class_name Reaver
extends Node3D
## THE REAVER (the Developer 2026-12-22: "a boss beta-TSF, creepy TSF analogue made by the beta"; "a fast agile dude"; "grabs TSFs
## from a modest distance and can slam them about, hold them"). Model, rig, 15 actions and flight by Codex (NDIV - Unreal/
## ReaverFlight); this is it as an enemy: one creature run on its own, as the Alpha Tank-class is.
##
## Moves on ReaverPilot (PilotMech's Jump Mode numbers) and ReaverUnits (the TSFs' jump unit servos). How it fights:
##   CLOSE    boosts in, brakes off its jets, then circles you at CIRCLE m, dashing aside when your aim's on it
##   THE TELL TELL_T s before any attack: its eyes flare, it groans, the HUD warns
##   LUNGE    COIL_T s coiled down, the blade drawn back, creaking up to a peak ("coil", not the tell), then across to you in
##            DASH_T s, the blade landing HIT_T s after it goes, always the same, so it can be learned. Where it goes is fixed LOCK_T s
##            before it goes: a dash then beats it. Missed, or turned aside, it's left open
##   THE CHAIN (the Developer 2026-12-22: "a jumper film type melee attack where he does rapid chain boost dashes forward for momentum ...
##            with slight jinks side to side"): it springs back for room, goes down on its haunches with both arms thrown back (GATHER_T),
##            then HOPS, each quicker than the last and to the other side, stops dead for a blink (PLANT_T, where the dash goes fixed
##            then) and pounces dead straight, with CHAIN_K of the dash's hurt and a shove. Always as long, whatever the distance;
##            blocked as the dash is. It needs both its jump units
##   CLEAVE / SNARE when you're already close
##   BLOCKED  (the Developer 2026-12-22) every blow is a "tsf_sword" with this one's own windows: gun and sword, only a cut started into it
##            (STRIKE: 0.12 s to do it in); two swords, a parry PARRY_DUAL s long; two hands on the one, PARRY_TWO s; later than
##            that, held, the guard still takes most of it. A raised Type-92 facing it takes it all. A parry staggers it
##   LASH     the whip, LASH_R m: it goes for where you were heading at the tell, so a turn or a dash beats it. Caught, you're
##            swung about (PilotMech.throw_tumble, the controls gone), then slammed into the ground or flung.
##            BREAK_DMG into it while it holds you and it lets go
## WHO it goes for (_pick_prey): any pilot or wingmate, a while each. A wingmate it has is its puppet (Wingman.puppet) till it lands.
## The wing shoots it (Wingman._rv_pick), and one who's quick enough hard-dashes off its line (_warn).
## WHAT COMES OFF (PART_HP; the Developer 2026-12-22, "do your 1-6 changes"): the whip arm (no more whip: it comes in with the blade
## more), a jump unit (slower, it lists), both (it can't fly: it runs you down). Shot, cut or blasted; the whip out is a target too.
## Rounds: a capsule and the parts (trace_all, weapons.gd); spheres go to the native tracer. The sword: "sword_target".
## Drawn as ONE skinned mesh (tools/reaver_bake.gd), its bones set from the animated nodes each frame (_skin).
## A MOD'S own (BetaBig, base "reaver"): mod_make, its numbers MOD_NUMS.
## CO-OP, as the Alpha Tank-class: the host's runs it; a guest has a puppet ("rvr": its state NET_HZ, its sounds, a blow or a grab
## on that guest's own machine), and sends its hits, its parry, or that it couldn't be held (Swarm.cq_apply: rh, rp, rf).
## A mission's "reavers": [{"x", "z", "yaw"}] (main_core), --reaver=m (tests: one that far ahead of you). Debug scenes
## "reaver_duel", "reaver_practice", "reaver_wing", "reaver_show". --reaverlog: what it does.

const HP := 900.0  # (36 mm 1.5 a round: ~17 s of both rifles on it; SLUG_HIT a 120 mm slug)
const SLUG_HIT := 45.0
const AI_K := 0.1  # of the AI wing's rounds (the fight's the pilots'; 0.3 till they fought it properly, Wingman._rv_think: three had it dead in 20 s)
const HP_PILOT := 0.6  # more health for each pilot past the first it's up against
const HP_AI := 0.15  # and for each AI wingmate
const CUT_K := 60.0 / SwordCqb.SLASH_DMG  # a heavy cut with the Type-79
const BODY_R := 3.6  # m: its capsule
const BODY_LO := 2.5
const BODY_HI := 18.5
const MID := 10.5  # m over its feet: its middle
const CIRCLE := 44.0
const TELL_T := 0.5
const COIL_T := 0.9
const LOCK_T := 0.14
const DASH_T := 0.13
const HIT_T := 0.21  # (tools/reaver_clips.py POUNCE_HIT: the "pounce" clip's blade is across you then)
const GATHER_T := 1.0
const HOPS := [0.24, 0.20, 0.17, 0.14]  # s each
const JINK := [10.0, 9.0, 7.0, 4.0]  # m aside
const PLANT_T := 0.16
const SURGE_T := 0.75 + PLANT_T  # (the hops, then the plant)
const CHAIN_GAP := 56.0  # m left for the last, straight dash
const CHAIN_R := Vector2(70.0, 290.0)  # (from where the lunge ends: no distance it can't come at you from)
const CHAIN_P := 0.22  # how often from close by, where it has to spring back first
const CHAIN_K := 1.45
const DASH_V := 430.0  # m/s at most
const STRIKE := Vector2(0.06, 0.18)  # s since you started a cut: it meets the blade (all a gun and a sword have)
const PARRY_DUAL := 0.22
const PARRY_TWO := 0.36
const RUN_TOP := 34.0  # m/s it runs at on its legs (ReaverPilot)
const RUN_V := 31.3  # m/s the "run" clip's feet go at (tools/reaver_clips.py)
const ATTACK_CD := Vector2(1.6, 3.2)
const EVADE_CD := Vector2(1.8, 3.6)
const LUNGE_R := 68.0
const CLOSE_R := 24.0
const LASH_R := 55.0
const LASH_MISS := 9.0  # m off where it aimed: the whip misses
const BLOW_R := 19.0  # m from its axis the blade reaches
const DMG := {"lunge": 32.0, "cleave": 38.0, "snare": 26.0}  # (the torso is 150)
const SLAM_DMG := 18.0  # on top of the landing's own (PilotMech._tumble_step)
const WINDOW := {"lunge": Vector2(HIT_T, HIT_T + 0.1), "cleave": Vector2(1.06, 1.55), "snare": Vector2(0.46, 1.0)}  # s: the blade's live
const SPEED := {"cleave": 1.55}
const CLIP := {"lunge": "pounce", "walk": "run"}  # (an action's own clip, where it isn't its name)
const HOLD_T := Vector2(1.3, 2.0)
const BREAK_DMG := 60.0
const SLAM_V := 62.0  # m/s down
const TURN := 2.6  # rad/s
const SKID_V := 36.0  # m/s on the ground: faster than it runs, so it slides, its claws dug in, as a TSF does (PilotMech.skidding, DASH_DECAY)
const LAND_V := 58.0  # m/s it comes down at, coming in: the slide's over by CIRCLE
const LAND_R := 60.0  # m off you it comes down
const PLOUGH_V := 40.0  # m/s left of a dash that met nothing: it ploughs on past
const TOUCH := 12.5  # m between it and a TSF's middle, touching (two TSFs: TsfBodies.NEAR; it's far the bulkier, and leans in)
const RAM_CD := 5.0  # s before running into it rocks it again
const AI_CUT_K := 0.5  # of an AI wingmate's cut
const PART_HP := {"whip": 230.0, "jump_l": 190.0, "jump_r": 190.0}
const PART_BIT := {"whip": 1, "jump_l": 2, "jump_r": 4}
const PART_ROOT := {"whip": "arml", "jump_l": "uarml", "jump_r": "uarmr"}  # its node: all under it goes
const PART_SHARE := 0.5  # of a hit on a part, into its body as well
const LOSS_DMG := 70.0  # a part gone: that much off it
const PREY_T := Vector2(6.0, 12.0)  # s on one machine before it looks round
const PREY_R := 320.0
const NET_HZ := 15.0
const GIB_T := 40.0  # s a torn off part lies there
## What a mod can set (BetaBig; base "reaver"): [least, most, the game's]. attack_cd / evade_cd: the shortest wait, the longest is
## twice it. chain_dmg: the chain's last, straight dash; slam_dmg: the whip's. dash_speed: the lunge's at most. The last five 0 / 1:
## which attacks it has. Not its size: that's in its reach, its rig and its timings.
const MOD_NUMS := {
	"hp": [50.0, 20000.0, HP],
	"cleave_dmg": [0.0, 200.0, DMG["cleave"]], "snare_dmg": [0.0, 200.0, DMG["snare"]], "lunge_dmg": [0.0, 200.0, DMG["lunge"]],
	"chain_dmg": [0.0, 200.0, DMG["lunge"] * CHAIN_K], "slam_dmg": [0.0, 200.0, SLAM_DMG],
	"attack_cd": [0.3, 30.0, ATTACK_CD.x], "evade_cd": [0.3, 60.0, EVADE_CD.x],
	"run_speed": [15.0, 47.0, RUN_TOP], "dash_speed": [100.0, DASH_V, DASH_V],
	"cleave": [0, 1, 1], "snare": [0, 1, 1], "whip": [0, 1, 1], "lunge": [0, 1, 1], "chain": [0, 1, 1],
}
const LOOPS := ["stalk", "flight", "bank_l", "bank_r", "brake", "hold", "boost", "walk", "run"]
const SHOW := [["stalk", 3.0], ["walk", 3.0], ["cleave", 2.7], ["snare", 1.8], ["coil", COIL_T], ["lunge", 1.1], ["gather", GATHER_T], ["surge", SURGE_T], ["lunge", 1.1], ["lash", 1.3]]

static var all: Array = []
static var _next_id := 0

var m
var show_off := false  # (the "reaver_show" scene: its actions one after another, no fight)
var hp := HP
var hp_max := HP
# a mod's (mod_make); as they stand, the game's own
var hp0 := HP
var blow_dmg := {"cleave": DMG["cleave"], "snare": DMG["snare"], "lunge": DMG["lunge"], "chain": DMG["lunge"] * CHAIN_K, "slam": SLAM_DMG}
var attack_cd := ATTACK_CD
var evade_cd := EVADE_CD
var dash_v := DASH_V
var can := {"cleave": true, "snare": true, "whip": true, "lunge": true, "chain": true}
var label := "REAVER"
var _tint: Variant = null  # Color
var _modded := false
var _wait := false  # (made while the mission loads: it holds till the sortie's under way)
var _wake_r := 0.0  # m: asleep till a pilot's this close, or it's hurt; 0 awake
var _net_n := 0
var _scaled := false
var dead := false
var pos := Vector3.ZERO
var vel := Vector3.ZERO
var yaw := 0.0
var action := ""  # "" | tell | coil | gather | surge | lunge | cleave | snare | lash | hold | slam | release | evade | stagger
var age := 0.0
var stats := {"tells": 0, "blows": 0, "blows_hit": 0, "lashes": 0, "grabs": 0, "slams": 0, "flings": 0, "evades": 0, "broken": 0, "blocked": 0, "chains": 0}
var only := ""  # (tests, a scene's "attack": always this one)
var net_id := 0
var puppet := false  # a guest's: the host's word moves it
var prey: Object = null  # PilotMech, Wingman or (a guest's machine) RemotePilot
var parts := PART_HP.duplicate()
var lost := 0  # PART_BIT
var _prey_t := 0.0
var _sk: Skeleton3D
var _nodes: Array[Node3D] = []  # by bone
var _off := PackedInt32Array()  # by bone: the part bits it goes with
var _segs := {}  # part -> [from, to] now (world)
var _gibs: Array = []  # [node, vel, axis, spin]
var _drop: Array = []  # wingmates let go of, till they're down: [w, vel, slam]
var _net_t := 0.0
var _net_pos := Vector3.INF
var _net_move := [Vector3.ZERO, false, false]
var _held_slot := -1
var _blow_ms := {}  # slot -> when a blow or a grab was sent there
var _done_t := 0.0
var only_prey := -1  # (tests, a scene's "prey": only this slot's machine)
var _next := ""
var _last := ""
var _same := 0  # the same attack this many times running (two at most)
var _model: Node3D
var _mat: ShaderMaterial
var _anim: AnimationPlayer
var _clip := ""
var _pilot := ReaverPilot.new()
var _units := ReaverUnits.new()
var _whip: Array[Node3D] = []
var _hooks: Array[Node3D] = []
var _restore := {}
var _cd := 2.0
var _evade_cd := 1.5
var _circle := 1.0
var _circle_t := 3.0
var _dash := 0.0
var _dash_v := Vector3.ZERO
var _air := false
var _thrust := 0.0
var _struck := false
var _held := false
var _hold_for := 1.6
var _hold_dmg := 0.0
var _aim := Vector3.ZERO  # where its dash goes, once it's fixed
var _hop := -1
var _side := 1.0
var _stag_t := 0.7  # s it reels (SwordCqb.PARRY_STUN; less when it's only been run into)
var _ram_cd := 0.0
var _spent := false  # (this dash is over, what's left of it ploughed off)
var _heavy := false  # (this dash ends a chain)
var _twist := 0.0  # the legs' turn from the way it faces (it runs one way and watches you)
var _skid := false  # sliding on its claws
var _skid_n := 0
var bumped := {"solid": 0, "prop": 0, "tsf": 0, "skids": 0}  # (tests)
var _foot := 0.0  # the run's place, 0..1 (a foot down at 0 and 0.5)
var _loops: Array[AudioStreamPlayer] = []  # its wings, its breath
var _loop_k := [0.0, 0.0]
static var striking: Reaver = null  # its blow is being dealt now (SwordCqb.defend, ShieldBlock, MeleeAI and ShieldAI ask)
var _anchor := Vector3.ZERO  # what the whip goes for (world, a TSF's middle)
var _grip := 0.0
var _turn_v := 0.0
var _hurt := 0.0
var _glow := 0.0
var _t := 0.0
var _show_i := -1
var _log := "--reaverlog" in OS.get_cmdline_user_args()


func _init(main, at: Vector3, face_yaw: float) -> void:
	m = main
	pos = at
	yaw = face_yaw
	name = "Reaver"


## BetaBig's: one with a mod's numbers. Not on a guest: the host's word makes its puppet there (on_net).
static func mod_make(main, d: Dictionary, at: Vector3, face_yaw: float, _id: int) -> Node3D:
	if held_back() or Net.online() and not Net.is_host():
		return null
	var r := Reaver.new(main, at, face_yaw)
	r._modded = true
	r._wait = true
	r._wake_r = float(d.get("wake_r", 0.0))
	r.label = String(d["name"])
	r._tint = d["tint"]
	r.hp0 = float(d["hp"])
	r.hp = r.hp0
	r.hp_max = r.hp0
	for k in r.parts:
		r.parts[k] = float(r.parts[k]) * (r.hp0 / HP)
	for k in r.blow_dmg:
		r.blow_dmg[k] = float(d[k + "_dmg"])
	for k in r.can:
		r.can[k] = float(d[k]) >= 0.5
	r.attack_cd = Vector2(1.0, 2.0) * float(d["attack_cd"])
	r.evade_cd = Vector2(1.0, 2.0) * float(d["evade_cd"])
	r.dash_v = float(d["dash_speed"])
	r._pilot.run_k = float(d["run_speed"]) / RUN_TOP
	return r


## Its name on the HUD and its colour (a guest's puppet: the host's word, _net_apply).
func _look(what: String, tint: Variant) -> void:
	label = what
	_tint = tint
	if _mat != null and tint is Color:
		_mat.set_shader_parameter("mod_tint", tint)


func _ready() -> void:
	all.append(self)
	if not puppet:
		_next_id += 1
		net_id = _next_id
	add_to_group("sword_target")
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF  # (placed every drawn frame)
	_model = (load("res://assets/beta/reaver/reaver.scn") as PackedScene).instantiate()
	add_child(_model)
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://shaders/reaver.gdshader")
	_mat.set_shader_parameter("shell", load("res://assets/beta/reaver/shell.png"))
	_look(label, _tint)
	_sk = _model.find_child("Bones", true, false)
	(_sk.get_node("Body") as MeshInstance3D).material_override = _mat
	for bi in _sk.get_bone_count():
		var nd: Node3D = _model.find_child(_sk.get_bone_name(bi), true, false)
		_nodes.append(nd)
		var bits := 0
		for k in PART_ROOT:
			var rn: Node = _model.find_child(PART_ROOT[k], true, false)
			if nd == rn or rn.is_ancestor_of(nd):
				bits |= int(PART_BIT[k])
		_off.append(bits)
	_anim = _model.find_child("AnimationPlayer", true, false)
	_anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	for id in LOOPS:
		_anim.get_animation(id).loop_mode = Animation.LOOP_LINEAR
	_place()
	_units.bind(_model)
	for id in ["reaver_air_1", "reaver_breath_1"]:
		var pl := AudioStreamPlayer.new()
		pl.stream = load("res://audio/sfx/%s.mp3" % id)
		(pl.stream as AudioStreamMP3).loop = true
		pl.bus = "World"
		pl.volume_db = -60.0
		add_child(pl)
		Sfx.loop_prime(pl, 6.0)
		_loops.append(pl)
	for i in 12:
		_whip.append(_model.find_child("whip%02d" % i, true, false))
	for i in 3:
		_hooks.append(_model.find_child("hook%d" % i, true, false))
	_say("at (%.0f, %.0f, %.0f), %.0f hp" % [pos.x, pos.y, pos.z, hp])
	if _modded:
		_say("\"%s\" %s, attacks %s, cd %.1f / %.1f s, run %.0f m/s, dash %.0f m/s" % [label, blow_dmg, can.keys().filter(func(k): return can[k]), attack_cd.x, evade_cd.x, RUN_TOP * _pilot.run_k, dash_v])
	if "--reaverprof" in OS.get_cmdline_user_args():
		_prof_on = true
		add_child((load("res://tools/perf/reaver_prof.gd") as GDScript).new())


func _exit_tree() -> void:
	all.erase(self)
	_free_wing()
	for g in _gibs:
		if is_instance_valid(g[0]):
			g[0].queue_free()


func _say(s: String) -> void:
	if _log:
		LogBatch.out("REAVER %.1f %s" % [_t, s])


func centre() -> Vector3:
	return pos + Vector3(0, MID, 0)


func _face() -> Basis:
	return Basis(Vector3.UP, yaw)


func _place() -> void:
	transform = Transform3D(_face(), pos)  # (a child of world_root: world coordinates)


static func _mid(p) -> Vector3:
	return p.pos + Vector3(0, 10.0, 0)


static func _mech_ok(p) -> bool:
	return p != null and is_instance_valid(p) and bool(p.alive) and String(p.phase) == "mech"


static func _tumbling(p) -> bool:
	return p.tumble_t > 0.0 if p is PilotMech else bool(p.pinned)


func _hosting() -> bool:
	return Net.online() and Net.is_host()


## Every machine it can go for: the pilots', and the AI wing's.
func _hunted() -> Array:
	var out: Array = [m.player] if _mech_ok(m.player) else []
	for w in Game.wing:
		if not _mech_ok(w) or w == m.player:
			continue
		if w is Wingman:
			if not w.hostile and w.held_by == null and (w.puppet == null or w.puppet == self):
				out.append(w)
		elif _hosting() and Net.is_human(int(w.slot)):
			out.append(w)
	return out


## Kept PREY_T s while it's up; then whoever's about, a pilot (not an AI) and the nearer ones likelier.
func _pick_prey(dt: float) -> void:
	if not _scaled and _t > 1.0:  # (once: everyone's in by then)
		_scaled = true
		var more := 0.0
		for h in _hunted():
			more += HP_AI if h is Wingman else (HP_PILOT if h != m.player else 0.0)
		hp_max = hp0 * (1.0 + more)
		if hp <= hp0:  # (a scene's own "hp" is left be)
			hp += hp_max - hp0
		_say("against %d: %.0f hp" % [_hunted().size(), hp])
	_prey_t -= dt
	if _held or (_mech_ok(prey) and action != "") or (_mech_ok(prey) and _prey_t > 0.0 and not prey.downed):
		return
	_prey_t = randf_range(PREY_T.x, PREY_T.y)
	var was := prey if is_instance_valid(prey) else null
	var best: Object = null
	var bs := INF
	for h in _hunted():
		if only_prey >= 0 and (Net.my_slot if h == m.player else int(h.slot)) != only_prey:
			continue
		var sc: float = (h.pos as Vector3).distance_to(pos) * randf_range(0.5, 1.5) + (0.0 if not h is Wingman else 70.0) + (4000.0 if h.downed else 0.0)
		if h is Wingman and (h.pos as Vector3).distance_to(pos) > PREY_R:
			sc += 600.0
		if sc < bs:
			bs = sc
			best = h
	prey = best
	if best != was and best != null:
		_say("goes for %s" % _who(best))


func _asleep() -> bool:
	if _wake_r <= 0.0:
		return false
	for h in _hunted():
		if not h is Wingman and (h.pos as Vector3).distance_to(pos) < _wake_r:
			_wake_r = 0.0
			_say("wakes")
			return false
	return true


func _who(h) -> String:
	return "the player" if h == m.player else (String(h.callsign) if h is Wingman else "slot %d" % int(h.slot))


func _prey_ok() -> bool:
	return _mech_ok(prey)


func _go(a: String) -> void:
	action = a
	age = 0.0
	_struck = false
	_spent = false
	_stag_t = SwordCqb.PARRY_STUN
	if a != "lunge":
		_heavy = false
	_net_t = 0.0  # (co-op: a guest reads its moves by these, so at once)
	_say("%s at %.0f m, %.0f m/s, %.0f hp" % [a if a != "" else "circle", pos.distance_to(prey.pos) if is_instance_valid(prey) else -1.0, vel.length(), hp])


func _snd(sound: String, db: float, pitch := 1.0) -> void:
	if not puppet and _hosting():
		Net.send_sortie_ev("rvr", {"id": net_id, "snd": [sound, db, pitch]})
	_hear(sound, db, pitch)


## THE SOUNDS (the Developer 2026-12-23: "something between "biological construct", menacing and deadly"; no TSF jets): a weapon that
## was grown. A living engine's drone in the air ("reaver_air"), its rumble and plates by you ("reaver_breath"), bone and chitin on
## the ground ("reaver_step"), a pressure punch as it bursts aside ("reaver_burst"), and one voice, a horn growl in a bone chest,
## under its warning, strike, grab and hurt; its death only shell giving way, quiet. Claws ploughing as it slides ("reaver_skid"). The dash's own pair: the coil's strain, rising, cut off dead, then the strike
## ("reaver_coil", "reaver_pounce"). Made by tools/reaver_sfx.py.
func _hear(sound: String, db: float, pitch := 1.0) -> void:
	if m.sfx != null:
		m.sfx.play(sound, db, 0.06, pos.distance_to(m.player.pos), pitch, 120.0)


func _loops_tick(dt: float) -> void:
	var d := pos.distance_to(m.player.pos)
	var go := clampf(vel.length() / 90.0, 0.0, 1.0)
	var want := [0.0 if dead or not _air else 0.45 + 0.55 * maxf(go, clampf(_thrust, 0.0, 1.0)), 0.0 if dead or action in ["coil", "gather"] else (0.45 if _air else 1.0)]
	for i in _loops.size():
		_loop_k[i] = move_toward(float(_loop_k[i]), float(want[i]), dt * (3.0 if i == 0 else 5.0))
		var k: float = _loop_k[i] / (1.0 + d / (110.0 if i == 0 else 45.0))
		if k < 0.02:
			Sfx.loop_off(_loops[i])
			continue
		Sfx.loop_on(_loops[i], 6.0)
		_loops[i].volume_db = linear_to_db(k) + (1.0 if i == 0 else 0.0)
		_loops[i].pitch_scale = 0.9 + 0.35 * go if i == 0 else (1.0 + 0.25 * _glow)


# --- the loop --------------------------------------------------------------------------------------------------------
func _process(delta: float) -> void:
	if m == null or m.player == null or _wait and m.mission_t <= 0.5:
		return
	_wait = false
	var dt := minf(delta, 0.05)
	if dt <= 0.0:
		return
	_t += dt
	age += dt
	_lap("")
	_hurt = move_toward(_hurt, 0.0, dt * 5.0)
	_glow = move_toward(_glow, 1.0 if action == "tell" else ((1.0 if age < COIL_T - LOCK_T else 2.2) if action == "coil" else (1.0 if action == "gather" else (2.2 if action == "surge" and _struck else 0.4 if action == "surge" else 0.0))), dt * (1.4 if action == "coil" and age < COIL_T - LOCK_T else 9.0 if action == "coil" else 5.0))
	_mat.set_shader_parameter("hurt", _hurt)
	_mat.set_shader_parameter("glow", _glow)
	var ground := Terrain.ground(pos)
	ReaverJet.ground_y = ground - Game.origin.y
	_gibs_tick(dt)
	_loops_tick(dt)
	if dead:
		_dead_tick(dt, ground)
		_net_send(dt)
		return
	if puppet:
		_puppet_tick(dt, ground)
		return
	var move := Vector3.ZERO
	var boost := false
	var brake := false
	if show_off:
		_show_tick()
	else:
		_cd -= dt
		_evade_cd -= dt
		_dash -= dt
		if not _asleep():
			_pick_prey(dt)
		var plan := _think(dt, ground)
		move = plan[0]
		boost = plan[1]
		brake = plan[2]
	_was_v = Vector3(vel.x, 0, vel.z)
	_ram_cd -= dt
	vel = _pilot.step(dt, _face(), pos.y - ground, vel, move, _air, boost, brake, _dash > 0.0, _dash_v)
	_skid_step(dt, ground)
	_travel(dt)
	ground = Terrain.ground(pos)
	if pos.y <= ground + 0.08:
		pos.y = ground
		vel.y = maxf(vel.y, 0.0)
	elif not _air:
		pos.y = move_toward(pos.y, ground, 30.0 * dt)
	_thrust = lerpf(_thrust, _pilot.throttle, 1.0 - exp(-dt * 10.0))
	_lap("think")
	_place()
	_animate(dt, move, boost, brake)
	prof_n += 1
	_skid_marks()
	_net_move = [move, boost, brake]
	_net_send(dt)


## Moved on by a frame, in steps no longer than its body, so a dash doesn't skip through anything: out of what's solid and along it
## (Props.collide, as a TSF: PilotMech's and Wingman._solids), a tree, a pole or a house broken as it goes through (as the wing's),
## and never into a TSF: it stops against it. The push apart, both ways, is TsfBodies.
func _travel(dt: float) -> void:
	var go := vel * dt
	var n := clampi(ceili(Vector2(go.x, go.z).length() / 3.0), 1, 12)
	var pr = Game.props
	for i in n:
		var was := pos
		pos += vel * dt / n
		_against(was)
		if pr == null:
			continue
		var push: Vector3 = pr.collide(pos, 4.0, BODY_HI)
		if push == Vector3.ZERO:
			continue
		pos += push
		var nm := push.normalized()
		var into := vel.dot(nm)
		if into < 0.0:
			vel -= nm * into
			if absf(nm.y) < 0.5 and into < -25.0:
				bumped["solid"] += 1
				_say("into something solid at %.0f m/s" % -into)
				if _dash > 0.0:
					_dash = 0.0
					vel *= 0.4  # (its dash ends there)
				_snd("g_slam", 1.0)
	if pr == null or vel.length_squared() < 1.0:
		return
	var way := Vector3(vel.x, 0, vel.z)
	for id in pr.hits(pos, BODY_R, BODY_HI):
		if not pr.sturdy.has(id) and pr.break_prop(id, way.normalized(), way.length()):
			bumped["prop"] += 1
			Net.send_prop_break(Props.net_code(id, way.normalized()))


## From `was` to pos: not through a TSF. It stops where they touch, whatever took it there.
func _against(was: Vector3) -> void:
	var step := Vector2(pos.x - was.x, pos.z - was.z)
	if step.length_squared() < 0.0001:
		return
	for h in _hunted():
		if held_apart(h) or absf(h.pos.y - pos.y) > 15.0:
			continue
		var off := Vector2(pos.x - h.pos.x, pos.z - h.pos.z)
		if off.length_squared() >= TOUCH * TOUCH or step.dot(off) >= 0.0:
			continue  # (clear of it, or on its way out)
		var nm := (Vector2(was.x - h.pos.x, was.z - h.pos.z)).normalized()
		if nm == Vector2.ZERO:
			nm = Vector2(_face().z.x, _face().z.z)
		var at := Vector2(h.pos.x, h.pos.z) + nm * maxf(minf(TOUCH, Vector2(was.x - h.pos.x, was.z - h.pos.z).length()), 0.5)
		pos.x = at.x
		pos.z = at.y
		var into := vel.x * nm.x + vel.z * nm.y
		if into < 0.0:
			vel -= Vector3(nm.x, 0, nm.y) * into
		if _dash > 0.0:
			_dash = 0.0
		bumped["tsf"] += 1


## No shoving between it and that machine now: it has it on its whip, or has just let go of it (TsfBodies too).
func held_apart(h) -> bool:
	if (_held or _held_slot >= 0) and is_same(h, _held_now()):
		return true
	return h is Wingman and (h.puppet == self or h.held_by != null) or _tumbling(h)


## ON THE GROUND FASTER THAN IT RUNS (the Developer 2026-12-23: "make sure it slides like a TSF does when landing"): off its jets it
## slides on its claws, braced, the way it was going, at a TSF's own rate, down to what it's asked for (PilotMech.skidding).
func _skid_step(dt: float, ground: float) -> void:
	var was := _skid
	var low := pos.y - ground < 1.0
	var h := Vector3(vel.x, 0, vel.z)
	if _air or not low or _dash > 0.0 or _held or show_off:
		_skid = false
	elif not _skid and _was_v.length() > SKID_V * _pilot.run_k:
		_skid = true
	if _skid and not was:
		_was_v = _was_v.limit_length(LAND_V + 6.0)  # (down out of a dash: the claws bite, it doesn't slide half a kilometre)
	if _skid:
		var sp := maxf(_was_v.length() - PilotMech.DASH_DECAY * dt, 0.0)
		var want := h  # (what the legs would have it do: ReaverPilot.step, from the speed it had)
		h = _was_v.normalized() * sp
		vel = Vector3(h.x, vel.y, h.z)
		var ask := want - _was_v
		if sp < 3.0 or sp < 30.0 * _pilot.run_k and ask.length() > 0.01 and ask.dot(_was_v) > 0.0:
			_skid = false
	if _skid and not was:
		bumped["skids"] += 1
		_snd("reaver_skid", clampf(_was_v.length() / 12.0 - 3.0, -2.0, 3.0))
		_say("slides at %.0f m/s" % _was_v.length())


var _was_v := Vector3.ZERO  # (its speed over the ground before this frame's)


## The slide seen: earth thrown up from its claws, and their tracks (SlideMarks).
func _skid_marks() -> void:
	SlideMarks.feed_feet(self, _claws() if _skid else [], vel)
	if not _skid:
		return
	_skid_n += 1
	if Game.gore and _skid_n % 4 == 0:
		var f: Vector3 = _claws()[(_skid_n / 4) % 2]
		Game.gore.dirt(Vector3(f.x, Terrain.ground(f), f.z), 2.2, 7)


func _claws() -> Array:
	return [pos + _face() * Vector3(-3.0, 0, 0), pos + _face() * Vector3(3.0, 0, 0)]


## What it does this frame: [the stick (x right, z ahead), boost, brake].
func _think(dt: float, ground: float) -> Array:
	if not _prey_ok():
		if _held:
			_let_go("")
		if action != "":
			_go("")
		_air = false
		return [Vector3.ZERO, false, false]
	var p = prey
	var to: Vector3 = p.pos - pos
	var flat := Vector3(to.x, 0, to.z)
	var d := flat.length()
	# It turns to you, no faster than TURN: get round it.
	var want := atan2(-to.x, -to.z) if d > 1.0 else yaw
	var rate := TURN * (0.25 if action in ["lunge", "lash", "stagger"] or action in ["coil", "surge"] and _struck else 1.0)
	var was := yaw
	if _held:
		yaw += _circle * 1.5 * dt
	else:
		yaw += clampf(angle_difference(yaw, want), -rate * dt, rate * dt)
	_turn_v = lerpf(_turn_v, angle_difference(was, yaw) / dt, clampf(dt * 12.0, 0.0, 1.0))
	# Up with you, on the legs when you are and it's near.
	var h: float = maxf(p.pos.y - Terrain.ground(p.pos), 0.0)
	_air = _units.left > 0 and (_held or d > LAND_R or h > 6.0 or pos.y - ground > 1.0 and action != "")
	_pilot.hover_alt = clampf(p.pos.y - ground, 6.0, 400.0) if _air and (h > 6.0 or d > 60.0) else (8.0 if _air else 0.08)
	if _held:
		_pilot.hover_alt = 8.0  # (not after the one on its whip: up and up)
	_pilot.overdrive = d > 150.0
	match action:
		"":
			return _circle_you(dt, flat, d)
		"tell":
			if age >= TELL_T:
				_attack(d)
			return [Vector3.ZERO, false, _air]
		"coil":
			if not _struck and age >= COIL_T - LOCK_T:
				_struck = true
				_aim = p.pos + (p.vel as Vector3) * 0.1
				_warn()
			if age >= COIL_T:
				_attack(d)
			return [Vector3.ZERO, false, true]
		"gather":
			if age < 0.42 and d < CHAIN_R.x + 25.0:  # (back, for room)
				_dash = 0.05
				_dash_v = -flat / maxf(d, 1.0) * 150.0
			if age >= GATHER_T:
				if d > CHAIN_R.y + 60.0:
					_done()
				else:
					_hop = -1
					_go("surge")
			return [Vector3.ZERO, false, true]
		"surge":
			return _surge(p, d)
		"lunge", "cleave", "snare":
			_blade(p)
			if action == "stagger":
				return [Vector3.ZERO, false, true]  # (parried)
			if age >= _anim.get_animation(CLIP.get(action, action)).length / float(SPEED.get(action, 1.0)):
				_done()
			elif action != "lunge" and d > TOUCH + 1.0:
				return [Vector3(0, 0, 1), false, false]  # (it walks the blade into you)
			elif action == "lunge" and _dash <= 0.0 and not _skid and age < 0.6:
				if not _spent:
					_spent = true
					var on := Vector3(_dash_v.x, 0, _dash_v.z)
					vel = on.normalized() * minf(on.length(), PLOUGH_V) + Vector3(0, vel.y, 0)
					_skid = pos.y - ground < 1.0
					if _skid:
						bumped["skids"] += 1
						_snd("reaver_skid", 1.0)
				elif d < TOUCH + 1.5 or _struck:
					vel = Vector3(0, vel.y, 0)
			return [Vector3.ZERO, false, false]
		"lash":
			_lash(p)
			return [Vector3.ZERO, false, _air]
		"hold", "slam":
			_swing(dt, p)
			return [Vector3.ZERO, false, _air]
		"evade", "release":
			if action == "evade" and _dash <= 0.0:
				if not _spent:
					_spent = true
					_skid = pos.y - ground < 1.0  # (down off it on its claws)
				vel = Vector3(vel.x, 0, vel.z).limit_length(35.0) + Vector3(0, vel.y, 0)  # (a dash aside, not out of the fight)
			if age >= _anim.get_animation(action).length * 0.8:
				_done()
			return [Vector3.ZERO, false, false]
		"stagger":
			if age >= _stag_t:
				_done()
			return [Vector3.ZERO, false, true]
	return [Vector3.ZERO, false, false]


func _done() -> void:
	_cd = maxf(_cd, randf_range(attack_cd.x, attack_cd.y) * (0.6 if lost & 1 else 1.0))  # (no whip: it comes in more)
	_go("")


func _circle_you(dt: float, flat: Vector3, d: float) -> Array:
	_circle_t -= dt
	if _circle_t <= 0.0:
		_circle_t = randf_range(2.0, 5.0)
		_circle = -_circle
	if _evade_cd <= 0.0 and _units.left > 0 and d < 500.0 and _aimed_at():
		_evade()
		return [Vector3.ZERO, false, false]
	if _skid:
		return [Vector3(_circle, 0, 0), false, false]  # (nothing out of a slide but a dash aside)
	if (_cd <= 0.0 and can["chain"] and _units.left == 2 and not prey.downed and (only == "" or only == "chain") and absf(pos.y - prey.pos.y) < 60.0
			and (d > (CHAIN_R.x if _last != "chain" else CHAIN_R.x + 45.0) and d < CHAIN_R.y or d > CLOSE_R and d < LUNGE_R and (only != "" or not _from_range() or _last != "chain" and randf() < CHAIN_P))):
		_last = "chain"
		_same = 1
		stats["tells"] += 1
		stats["chains"] += 1
		_snd("reaver_tell", 5.0)
		_snd("reaver_coil", 6.0, 0.9)
		_go("gather")
		return [Vector3.ZERO, false, true]
	if _cd <= 0.0 and d < LUNGE_R and absf(pos.y - prey.pos.y) < 45.0 and not prey.downed and _choose(d):
		_same = _same + 1 if _next == _last else 1
		_last = _next
		stats["tells"] += 1
		_snd("reaver_coil" if _next == "lunge" else "reaver_tell", 5.0)
		_go("coil" if _next == "lunge" else "tell")
		return [Vector3.ZERO, false, _air]
	# In fast, then off the jets in time (B's 220 m/s/s), then round you.
	var closing := maxf(vel.dot(flat / maxf(d, 1.0)), 0.0)
	# (down on its claws at LAND_V, LAND_R off you: the slide does the rest)
	if closing * closing - LAND_V * LAND_V > 2.0 * (660.0 if _pilot.overdrive else 220.0) * maxf(d - LAND_R - 4.0, 0.0) and closing > LAND_V:
		return [Vector3.ZERO, false, true]
	if _units.left == 0:
		return [Vector3(_circle * 0.3, 0, 1), false, false]  # (it can't fly: straight at you on its legs)
	if _cd <= 0.0 and (can["cleave"] or can["snare"]) and not _from_range() and not (can["chain"] and _units.left == 2):
		return [Vector3(_circle * 0.3, 0, 1), d > 110.0, false]  # (a mod's, nothing but its blades: in to use them)
	if d > CIRCLE + 25.0:
		return [Vector3(_circle * 0.35, 0, 1), d > (110.0 if _last != "chain" else CHAIN_R.x), false]  # (one that keeps just out of its reach: a chain, then run down)
	return [Vector3(_circle, 0, clampf((d - CIRCLE) / 15.0, -1.0, 1.0)), false, false]


## Its next attack from here (_next). false: a mod's has none that reaches.
func _choose(d: float) -> bool:
	_next = ""
	if d < CLOSE_R and (can["cleave"] or can["snare"]):
		if can["cleave"] and can["snare"]:
			_next = "cleave" if randf() < 0.5 else "snare"
		else:
			_next = "cleave" if can["cleave"] else "snare"
	else:
		var whip: bool = can["whip"] and d < LASH_R - 6.0 and lost & 1 == 0 and not _tumbling(prey)
		if whip and (not can["lunge"] or randf() < 0.55):
			_next = "lash"
		elif can["lunge"]:
			_next = "lunge"
		if whip and can["lunge"] and _next == _last and _same >= 2:
			_next = "lunge" if _next == "lash" else "lash"
	if only != "" and not (only == "lash" and lost & 1):
		_next = only
	return _next != ""


## It still has the lunge or the whip (the game's always has the lunge).
func _from_range() -> bool:
	return can["lunge"] or can["whip"] and lost & 1 == 0


## The chain's hops: each to a point on the line to you, off to one side of it, then the next to the other.
func _surge(p, d: float) -> Array:
	var t := age
	var k := 0
	while k < HOPS.size() and t >= float(HOPS[k]):
		t -= float(HOPS[k])
		k += 1
	if k >= HOPS.size():
		if not _struck:
			_struck = true
			_aim = p.pos + (p.vel as Vector3) * 0.1
			_warn()
		if age >= SURGE_T:
			_heavy = true
			_next = "lunge"
			_attack(d)
		return [Vector3.ZERO, false, true]
	if k != _hop:
		_hop = k
		_side = -_side
		_net_t = 0.0
		var to: Vector3 = p.pos - pos
		var left := 0.0  # (what's still to cover, shared out: the later, the longer)
		for j in range(k, HOPS.size()):
			left += 1.0 + j * 0.45
		var on := to.normalized() * maxf(to.length() - CHAIN_GAP, 0.0) * (1.0 + k * 0.45) / left
		var across := Vector3(-to.z, 0, to.x).normalized() * _side * float(JINK[k])
		if k > 0:
			across *= 1.7  # (over the line and out the other side)
		_dash = float(HOPS[k]) * 0.8
		_dash_v = (on + across) / _dash
		_snd("reaver_burst", 2.0 + k, 0.86 + 0.13 * k)
		if Game.gore and pos.y - Terrain.ground(pos) < 14.0:
			Game.gore.dirt(Vector3(pos.x, Terrain.ground(pos), pos.z), 3.0, 14)
	return [Vector3(_side, 0, 0), false, false]


func _aimed_at() -> bool:
	if m.weapons == null:
		return false
	var eye: Vector3 = m.player.pos + Vector3(0, 15.0, 0)
	var to := centre() - eye
	var av: Vector3 = m.weapons.aim_dir()
	var along := to.dot(av)
	return along > 0.0 and (to - av * along).length() < BODY_R * 1.5 + along * 0.01


func _evade() -> void:
	_evade_cd = randf_range(evade_cd.x, evade_cd.y)
	_dash = 0.155
	_dash_v = _face().x * (1.0 if randf() < 0.5 else -1.0) * (245.0 if _units.left == 2 else 120.0)
	stats["evades"] += 1
	_snd("reaver_burst", 3.0)
	_go("evade")


func _attack(_d: float) -> void:
	_go(_next)
	if _next == "lash":
		stats["lashes"] += 1
		_anchor = _mid(prey) + (prey.vel as Vector3) * 0.23  # (where you'll be if you just carry on)
		_snd("reaver_whip", 4.0)
		_warn()
		return
	stats["blows"] += 1
	_snd("reaver_blade" if _next != "lunge" else "reaver_pounce", 7.0 if _heavy else 5.0, 0.88 if _heavy else 1.0)
	if _next == "lunge":
		var way: Vector3 = (_aim - pos).normalized()
		if _units.left == 0:
			way = Vector3(way.x, 0, way.z).normalized()
		_dash = DASH_T
		_dash_v = way * clampf((_aim.distance_to(pos) - 12.0) / DASH_T, 0.0, minf([220.0, 300.0, DASH_V][_units.left], dash_v))


## A wingmate it's going for reads it, or doesn't: the quick ones hard-dash across its line.
func _warn() -> void:
	if not prey is Wingman:
		return
	var w: Wingman = prey
	if w.shield != null and w.shield.up or w.melee != null and w.melee.drawn:
		return  # (it means to take it on that: ShieldAI._threat, MeleeAI._threat)
	if w.scripted or w.downed or w.pinned or randf() > w.rv_reads() or not w._hd_ready(true, true):
		return
	var line := Vector3(w.pos.x - pos.x, 0, w.pos.z - pos.z).normalized()
	w._start_hd(Vector3(-line.z, 0, line.x) * w.rv_side(self), "reaver")
	_say("%s dashes off its line" % w.callsign)


## The blade, while it's live: once an attack, in front of it and in reach.
func _blade(p) -> void:
	var w: Vector2 = WINDOW[action]
	if _struck or age < w.x or age > w.y:
		return
	var to: Vector3 = p.pos - pos
	var flat := Vector3(to.x, 0, to.z)
	if flat.length() > BLOW_R or absf(to.y) > 14.0 or flat.normalized().dot(-_face().z) < 0.2 and flat.length() > 5.0:
		return
	if _walled(p):
		return
	_struck = true
	stats["blows_hit"] += 1
	var a := action
	var dmg: float = blow_dmg["chain" if _heavy else a]
	var shove := flat.normalized() * 34.0 if _heavy else Vector3.ZERO
	var part := "torso" if randf() < 0.6 else ("r_arm" if randf() < 0.5 else "l_arm")
	if p == m.player:
		_blow_me(part, dmg, shove)
	elif p is Wingman:
		var was := _armour(p)
		striking = self
		p.take_damage(part, dmg, "tsf_sword")
		striking = null
		if p.alive and not p.scripted and not p._immortal and p.melee != null and is_equal_approx(_armour(p), was):
			_go("stagger")  # (its blade, or its shield, took it whole)
		else:
			_snd("g_swipe_hit", 4.0)
			if shove != Vector3.ZERO and p.alive:
				p.stun(1.4, "swipe", shove * 0.5)
	else:
		_blow_ms[int(p.slot)] = Time.get_ticks_msec()
		Net.send_sortie_ev("rvr", {"id": net_id, "blow": [part, dmg, shove]}, int(p.slot))  # (it lands there: _blow_me)
	_say("%s HIT %s%s" % [a, _who(p), " (parried)" if action == "stagger" else ""])


static func _armour(w) -> float:
	var t := 0.0
	for k in w.parts:
		t += float(w.parts[k])
	return t


## Its blade on this machine's own pilot.
func _blow_me(part: String, dmg: float, shove := Vector3.ZERO) -> void:
	_parried = false
	var guarded: bool = m.sword != null and m.sword.drawn and m.sword.act in ["guard", "parry"]
	striking = self
	if m.sword != null:
		m.sword.duel = self  # (its parry staggers this one: parried_by_player)
	m._on_player_hit(part, dmg, "tsf_sword")
	striking = null
	if m.sword != null:
		m.sword.duel = null
	if shove != Vector3.ZERO and _mech_ok(m.player) and not m.player.downed:  # (the chain's: all that way behind it)
		if _parried or guarded:
			m.player.vel += shove * 0.6
			m.player.jolt.emit(1.4)
		else:
			m.player.throw_tumble(shove + Vector3.UP * 7.0, _circle * 2.0, 0.7, "REAVER")
	if not _parried:
		m.player.jolt.emit(1.2)
		if m.sfx != null:
			m.sfx.play("g_swipe_hit", 4.0, 0.06)


## Your parry met its blade (SwordCqb.defend).
var _parried := false


## A raised Type-92 took it all (ShieldBlock._defend).
func shielded() -> void:
	_parried = true
	stats["blocked"] += 1
	_hear("reaver_clash", 4.0)


## Open: {how long yet, s}: reeling, its blow gone by, or sliding (the wing's guns settle on it, a swordsman comes in: MeleeAI).
func opening() -> float:
	match action:
		"stagger":
			return maxf(_stag_t - age, 0.0)
		"lunge", "cleave", "snare":
			if age > float(WINDOW[action].y):
				return maxf(_anim.get_animation(CLIP.get(action, action)).length / float(SPEED.get(action, 1.0)) - age, 0.0)
	return 0.4 if _skid else 0.0


## An AI wingmate's blade through it (MeleeAI._sweep).
func ai_cut(dmg: float, at: Vector3, way: Vector3) -> void:
	_full = true
	hit(dmg * CUT_K * AI_CUT_K, at, way, false)
	_full = false


## A TSF has run into it hard (TsfBodies._slam): rocked back, out of whatever it was winding up. Not out of a blow under way, nor
## again till it's had time to do something.
func rammed(k: float) -> void:
	if puppet or dead or _ram_cd > 0.0 or not action in ["", "tell", "coil", "evade"]:
		return
	_ram_cd = RAM_CD
	_cd = maxf(_cd, 0.7)
	_go("stagger")
	_stag_t = lerpf(0.35, 0.6, k)
	_say("rammed, k %.2f" % k)


## The next blow on that machine: [id, s to it, "tsf_sword"], or [] (MeleeAI._threat, ShieldAI._threat).
static func incoming(w) -> Array:
	for r in all:
		if not is_instance_valid(r) or r.dead or r.puppet or r.prey != w:
			continue
		var left := INF
		match r.action:
			"coil":
				left = COIL_T - r.age + HIT_T
			"gather":
				left = GATHER_T - r.age + SURGE_T + HIT_T
			"surge":
				left = SURGE_T - r.age + HIT_T
			"tell":
				if r._next in ["cleave", "snare"]:
					left = TELL_T - r.age + float(WINDOW[r._next].x)
			"lunge", "cleave", "snare":
				if not r._struck:
					left = float(WINDOW[r.action].x) - r.age
		if left < 5.0 and left > -0.1:
			return [r.get_instance_id() * 1000 + int(r.stats["tells"]), left, "tsf_sword", r]
	return []


func parried_by_player() -> void:
	_parried = true
	_hear("reaver_clash", 4.0)
	if puppet:
		if Game.swarm != null:
			Game.swarm.cq_send("rp", {"id": net_id})
		return
	_snd("reaver_hurt", 4.0)
	_go("stagger")


# --- the whip --------------------------------------------------------------------------------------------------------
func _lash(p) -> void:
	_grip = smoothstep(0.035, 0.215, age) * (1.0 - smoothstep(0.31, 0.61, age))
	if not _struck and age >= 0.23:
		_struck = true
		if _mid(p).distance_to(_anchor) < LASH_MISS and centre().distance_to(_mid(p)) < LASH_R + 6.0 and not _walled(p):
			if _seize(p):  # (refused: downed, pinned, in the vault's i-frames)
				_held = true
				_grip = 1.0
				_anchor = _mid(p)
				_hold_dmg = 0.0
				_hold_for = randf_range(HOLD_T.x, HOLD_T.y)
				stats["grabs"] += 1
				_snd("reaver_grab", 5.0)
				_go("hold")
				return
	if age > 0.66:
		_done()


## Something solid stands between it and that machine: neither blade nor whip goes through.
func _walled(p) -> bool:
	if Game.props == null:
		return false
	var a := centre()
	var b := _mid(p)
	var n := clampi(ceili(a.distance_to(b) / 5.0), 1, 14)
	for i in range(1, n):
		if Game.props.collide(a.lerp(b, float(i) / n), 0.4, 0.8) != Vector3.ZERO:
			return true
	return false


func _seize(p) -> bool:
	if p == m.player:
		p.throw_tumble(Vector3.UP * 12.0, _circle * 0.9, 0.4, "REAVER")
		return p.tumble_t > 0.0
	if p is Wingman:
		if p.scripted or p.downed or p.pinned or p.story_park or (p.puppet != null and p.puppet != self):
			return false
		p._hd_stop()
		p.puppet = self
		return true
	if p.downed or p.pinned:
		return false
	_blow_ms[int(p.slot)] = Time.get_ticks_msec()
	Net.send_sortie_ev("rvr", {"id": net_id, "grab": _circle}, int(p.slot))  # (its own machine says no with "rf")
	return true


## It has you: swung round it on the whip, then the slam or the fling. (Where you go is _physics_process's.)
func _swing(dt: float, p) -> void:
	if not _held:
		_done()
		return
	_grip = 1.0
	var f := Transform3D(_face(), pos)
	var want := f * Vector3(-11.0 + clampf(_turn_v * 4.4, -12.0, 12.0), 15.0 + sin(_t * 3.0), -21.0)
	if action == "slam":
		want = f * Vector3(-5.0, 16.0 + 14.0 * sin(minf(1.0, age / 0.41) * PI), -17.0)
	_anchor = _anchor.lerp(want, 1.0 - exp(-dt * (22.0 if action == "slam" else 10.0)))
	_anchor.y = maxf(_anchor.y, Terrain.ground(_anchor) + 14.0)
	if action == "hold" and _hold_dmg >= BREAK_DMG:
		stats["broken"] += 1
		_let_go("")
		_go("stagger")
	elif action == "hold" and age >= _hold_for:
		if randf() < 0.6:
			_go("slam")
		else:
			_let_go("fling")
			_go("release")
	elif action == "slam" and age > 0.36:
		_let_go("slam")
		_done()


func _let_go(how: String) -> void:
	_held = false
	var p = prey
	if how != "":
		stats["slams" if how == "slam" else "flings"] += 1
		_snd("reaver_blade", 5.0, 0.7)
	_say("LET GO of %s (%s)" % [_who(p) if is_instance_valid(p) else "nobody", how if how != "" else "broken off"])
	if not _mech_ok(p):
		_free_wing()
		return
	var v := Vector3.ZERO
	match how:
		"slam":
			v = -_face().z * 20.0 + Vector3.DOWN * SLAM_V
		"fling":
			v = -_face().z * 58.0 + _face().x * _turn_v * -14.0 + Vector3.UP * 14.0
	if p == m.player:
		_loose_me(how, v, _circle, blow_dmg["slam"])
	elif p is Wingman:
		_drop.append([p, v if how != "" else p.vel as Vector3, how])
	else:
		_blow_ms[int(p.slot)] = Time.get_ticks_msec()
		Net.send_sortie_ev("rvr", {"id": net_id, "loose": [how, v, _circle, blow_dmg["slam"]]}, int(p.slot))


## Let go of this machine's own pilot, tumbling: PilotMech._tumble_step has the landing, and its damage.
func _loose_me(how: String, v: Vector3, spin: float, dmg: float) -> void:
	var p: PilotMech = m.player
	match how:
		"slam":
			p.vel = v
			m._on_player_hit("torso", dmg, "tsf_grab")
			p.tumble_t = 3.0
		"fling":
			p.vel = v
			p.tumble_t = 1.4
			p._tum_rv = spin * 4.0
		_:
			p.tumble_t = minf(p.tumble_t, 0.1)


# --- a wingmate in its grip (Wingman.puppet) ---------------------------------------------------------------------------
func drives(_w) -> bool:
	return not dead or not _drop.is_empty()


func drive(w, dt: float) -> void:
	var how := ""
	var loose: Array = []
	for e in _drop:
		if e[0] == w:
			loose = e
			how = e[2]
	if loose.is_empty():
		if not _held or prey != w:
			_free_one(w)
			return
		w.vel = ((_anchor - Vector3(0, 10.0, 0) - w.pos) * 9.0).limit_length(95.0)
	else:
		w.vel = (loose[1] as Vector3) + Vector3.DOWN * PilotMech.G * dt
		loose[1] = w.vel
	w.pos += w.vel * dt
	var g := Terrain.ground(w.pos)
	var down: bool = w.pos.y <= g
	w.pos.y = maxf(w.pos.y, g)
	w.agl = w.pos.y - g
	w.noe = false
	if w.model != null:
		w.model.throttle = 0.0
		w.model.thrust_dir = Vector3.ZERO
	w.position = w.pos
	w.basis = Basis(Vector3.UP, w.yaw) * Basis(Vector3.BACK, sin(_t * 2.6) * 0.5) * Basis(Vector3.RIGHT, 0.35 + sin(_t * 3.4) * 0.3)
	if loose.is_empty():
		return
	if down:
		var fall := -(w.vel as Vector3).y
		_free_one(w)
		w.vel = Vector3.ZERO
		var k := clampf(fall / 30.0, 0.0, 1.0)
		if k > 0.3:
			w.take_damage("l_leg", 12.0 * k, "tsf_grab")
			w.take_damage("r_leg", 12.0 * k, "tsf_grab")
			w.take_damage("torso", 14.0 * k + (float(blow_dmg["slam"]) if how == "slam" else 0.0), "tsf_grab")
			if w.alive:
				w.stun(lerpf(1.6, 3.2, k), "swipe", _face().z * -4.0)
			_snd("g_slam", 5.0)
			if Game.gore:
				Game.gore.dirt(w.pos, 3.0, 20)
		_say("%s DOWN at %.0f m/s (%s)" % [w.callsign, fall, how if how != "" else "dropped"])
	elif how != "slam" and (loose[1] as Vector3).y < -12.0 and w.agl > 14.0:
		_free_one(w)  # (still in the air: its units catch it)
		_say("%s catches itself, %.0f m up" % [w.callsign, w.agl])


func _free_one(w) -> void:
	for e in _drop.duplicate():
		if e[0] == w:
			_drop.erase(e)
	if is_instance_valid(w) and w.puppet == self:
		w.puppet = null
		w.basis = Basis(Vector3.UP, w.yaw)


func _free_wing() -> void:
	_drop.clear()
	for w in Game.wing:
		if is_instance_valid(w) and w is Wingman and w.puppet == self:
			_free_one(w)


## Held: your machine drawn along after the whip's end, tumbling (PilotMech._tumble_step moves it by its velocity).
func _physics_process(_dt: float) -> void:
	var p = m.player
	if dead or not _mech_ok(p) or not (_held_slot == Net.my_slot and _grabbed_me if puppet else _held and prey == p):
		return
	p.tumble_t = 0.3
	p._tum_why = "REAVER"
	p.grounded = false
	p.vel = ((_anchor - Vector3(0, 10.0, 0) - p.pos) * 9.0).limit_length(95.0)


## Who's on the end of the whip, on this machine.
func _held_now() -> Object:
	if not puppet:
		return prey if _held and is_instance_valid(prey) else null
	if _held_slot < 0:
		return null
	return m.player if _held_slot == Net.my_slot else m.remotes.get(_held_slot)


## The whip and its hooks stretched to _anchor, by _grip (Codex's solver, range.gd solve_whip).
func _solve_whip() -> void:
	if _grip < 0.001:
		return
	for link in _whip + _hooks:
		_restore[link] = link.transform
	var goal := Game.to_render(_anchor)
	var h = _held_now()
	if h != null:
		goal = Game.to_render((h.render_pos() if h is PilotMech else h.pos) + Vector3(0, 10.0, 0))
	var start := _whip[0].global_position
	var tip := _hooks[0].global_position
	var stop := goal - (goal - start).normalized() * 2.35
	stop = start + (stop - start).limit_length(LASH_R)
	var end := tip.lerp(stop, _grip)
	var fx := _face().x
	var pts: Array[Vector3] = []
	for i in 13:
		var k := i / 12.0
		var curve := sin(PI * k) * (fx * (-1.6 + _turn_v * 0.57) + Vector3.UP * (1.6 + sin(_t * 8.0) * 0.6))
		var natural := _whip[i].global_position if i < 12 else tip
		pts.append(natural.lerp(start.lerp(stop, k) + curve, _grip))
	var orient := Basis.IDENTITY
	for i in 12:
		var dl := pts[i + 1] - pts[i]
		if dl.length() < 0.001:
			dl = Vector3.DOWN * 0.01
		orient = Basis(Quaternion(Vector3.DOWN, dl.normalized()))
		_whip[i].global_transform = Transform3D(orient.scaled_local(Vector3(1, dl.length() / 1.62, 1)), pts[i])
	for i in 3:
		var aim := orient * Basis(Vector3.UP, -TAU * i / 3.0) * Basis(Vector3.BACK, deg_to_rad(-3.0 if h != null else 13.0))
		var lb := _hooks[i].basis
		var nat := _whip[-1].global_basis.orthonormalized() * lb.orthonormalized()
		_hooks[i].global_transform = Transform3D(nat.slerp(aim, _grip).scaled(Vector3.ONE * lerpf(lb.get_scale().x, 1.0, _grip)), end)


# --- drawing ---------------------------------------------------------------------------------------------------------
func _animate(dt: float, move: Vector3, boost: bool, brake: bool) -> void:
	for link in _restore:
		link.transform = _restore[link]
	_restore.clear()
	var clip := action
	if dead:
		clip = "death" if _done_t > 0.0 else "stagger"
	elif clip == "" or clip == "tell":
		if _air:
			clip = "brake" if brake else ("bank_l" if move.x < -0.6 else ("bank_r" if move.x > 0.6 else ("boost" if boost else "flight")))
		else:
			clip = "coil" if _skid else ("walk" if Vector2(vel.x, vel.z).length() > 3.0 else "stalk")  # (sliding: down on its haunches, braced)
	clip = CLIP.get(clip, clip)
	if clip != _clip:
		_anim.play(clip, 0.03 if clip == "pounce" else (0.095 if action != "" else 0.16), _anim.get_animation(clip).length / SwordCqb.PARRY_STUN if clip == "stagger" else float(SPEED.get(clip, 1.0)))
		_clip = clip
	_lap("place")
	_run(dt, clip == "run")
	_lap("clip")
	var list := (0.13 if lost & 6 == 2 else (-0.13 if lost & 6 == 4 else 0.0)) if _air and not dead else 0.0  # (a unit gone: it hangs off the other)
	_model.rotation.z = lerpf(_model.rotation.z, list + (-move.x * 0.19 if _air and _held_now() == null else 0.0), 1.0 - exp(-dt * 8.0))
	if not (action in ["lash", "hold", "slam"]):
		_grip = move_toward(_grip, 0.0, dt * 4.5)
	var gait := clampf(vel.length() / 25.0, 0.0, 1.0) if clip == "run" else 0.0
	if dead:
		_units.cut(dt)
	else:
		_units.drive(dt, _pilot.command, _thrust, _air, gait, _restore)
	_lap("units")
	_solve_whip()
	_lap("whip")
	_skin()
	_lap("skin")


## The clip on by a frame. Running: at the ground's own speed, the legs turned the way it goes while the rest of it watches you
## (backwards past TWIST_BACK), a step heard and dirt up as each foot comes down.
const TWIST_BACK := 1.9
func _run(dt: float, on: bool) -> void:
	var want := 0.0
	var k := 1.0
	if on:
		var lv := _face().inverse() * vel
		k = clampf(Vector2(lv.x, lv.z).length() / RUN_V, 0.45, 1.5) if not show_off else 1.0
		want = atan2(-lv.x, -lv.z) if not show_off else 0.0
		if absf(want) > TWIST_BACK:
			want -= PI * signf(want)
			k = -k
	_twist = lerpf(_twist, clampf(want, -1.4, 1.4), 1.0 - exp(-dt * 9.0))
	_anim.advance(dt * k if on else dt)
	if absf(_twist) > 0.01:
		var hips := _node("hips")
		var torso := _node("torso")
		var was := hips.basis
		hips.basis = Basis(Vector3.UP, _twist) * was
		torso.basis = was.inverse() * Basis(Vector3.UP, -_twist * 0.92) * was * torso.basis
	if on:
		var was_at := _foot
		_foot = fposmod(_anim.current_animation_position / _anim.get_animation("run").length, 1.0)
		if (was_at < 0.5) != (_foot < 0.5):
			_hear("reaver_step", 1.0)
			if Game.gore:
				Game.gore.dirt(pos + _face().x * (2.6 if _foot >= 0.5 else -2.6), 1.6, 5)


## The one mesh's bones on the animated nodes; what's come off is nowhere. And where the parts are, for the rounds.
func _skin() -> void:
	var inv := _sk.global_transform.affine_inverse()
	for bi in _nodes.size():
		if _off[bi] & lost == 0:
			_sk.set_bone_pose(bi, inv * _nodes[bi].global_transform)
		elif _hid != lost:
			_sk.set_bone_pose(bi, Transform3D(Basis.from_scale(Vector3.ONE * 0.001), Vector3(0, MID, 0)))
	_hid = lost
	var w := transform * global_transform.affine_inverse()
	_segs.clear()
	if lost & 1 == 0:
		_segs["whip"] = [w * _node("arml").global_position, w * _node("handl").global_position]
		if _grip > 0.3:
			_segs["whip2"] = [_segs["whip"][1], w * _hooks[0].global_position]
	for i in 2:
		if lost & (2 << i) == 0:
			_segs["jump_r" if i else "jump_l"] = [w * _units.pods[i].global_position, w * _units.sockets[i].global_position]


var _hid := 0  # (the parts gone whose bones are already nowhere)
var _by_name := {}
# --reaverprof (tools/perf/reaver_prof.gd): what each part of its frame takes
var prof := {}
var prof_n := 0
var _prof_on := false
var _prof_t := 0


func _lap(k: String) -> void:
	if _prof_on:
		var now := Time.get_ticks_usec()
		if k != "":
			prof[k] = int(prof.get(k, 0)) + now - _prof_t
		_prof_t = now


func _node(n: String) -> Node3D:
	if not _by_name.has(n):
		_by_name[n] = _model.find_child(n, true, false)
	return _by_name[n]


func _show_tick() -> void:
	if _show_i < 0 or age >= float(SHOW[_show_i][1]):
		_show_i = (_show_i + 1) % SHOW.size()
		_go(String(SHOW[_show_i][0]))
	if action == "lash":
		_anchor = pos + _face() * Vector3(-4.0, 12.0, -LASH_R)
		_grip = smoothstep(0.035, 0.215, age) * (1.0 - smoothstep(0.31, 0.61, age))


# --- hurt ------------------------------------------------------------------------------------------------------------
static func trace_all(a: Vector3, b: Vector3) -> Array:
	var best: Array = []
	var bd := INF
	for r in all:
		if not is_instance_valid(r) or r.dead:
			continue
		if Geometry3D.get_closest_point_to_segment(r.centre(), a, b).distance_to(r.centre()) > LASH_R + 12.0:
			continue
		for k in r._segs:
			var c := Geometry3D.get_closest_points_between_segments(a, b, r._segs[k][0], r._segs[k][1])
			var d := a.distance_to(c[0])
			if c[0].distance_to(c[1]) < (1.9 if k != "whip2" else 1.4) and d < bd:
				bd = d
				best = [r, "whip" if k == "whip2" else k, c[0]]
		var q := Geometry3D.get_closest_points_between_segments(a, b, r.pos + Vector3(0, BODY_LO, 0), r.pos + Vector3(0, BODY_HI, 0))
		if q[0].distance_to(q[1]) < BODY_R and a.distance_to(q[0]) < bd:
			bd = a.distance_to(q[0])
			best = [r, "", q[0]]
	return best


## The native tracer's hand-back spheres (weapons.gd _trn_ctx).
static func spheres(hc: PackedVector3Array, hr: PackedFloat32Array) -> void:
	for r in all:
		if is_instance_valid(r) and not r.dead:
			hc.append(r.centre())
			hr.append((BODY_HI - BODY_LO) * 0.5 + BODY_R + 8.0)  # (it moves up to 4 m a tick)
			if r._segs.has("whip2"):
				for k in 4:
					hc.append((r._segs["whip2"][0] as Vector3).lerp(r._segs["whip2"][1], (k + 0.5) / 4.0))
					hr.append(10.0)


static func splash_all(at: Vector3, radius: float, dmg: float) -> void:
	for r in all.duplicate():
		if is_instance_valid(r) and not r.dead and r.centre().distance_to(at) < radius + 8.0:
			var near := ""
			for k in PART_BIT:
				if r._segs.has(k) and Geometry3D.get_closest_point_to_segment(at, r._segs[k][0], r._segs[k][1]).distance_to(at) < minf(radius, 5.0):
					near = k
			_full = true
			r.hit(minf(dmg, SLUG_HIT), r.centre(), (r.centre() - at).normalized(), false, near)
			_full = false


static var _full := false  # (a blast, or a guest's own: not an AI's round)


func hit(dmg: float, at: Vector3, dir: Vector3, mine: bool, part := "") -> void:
	if dead or show_off or dmg <= 0.0:
		return
	_hurt = 1.0
	if Game.gore:
		Game.gore.spurt(at, dir, 2.0)
	if mine and Game.swarm != null:
		Game.swarm.mark_hit_ms = Time.get_ticks_msec()
		Game.swarm.mark_glance = false
	if puppet:  # (a guest's round or blade: the host's to take)
		if mine and Game.swarm != null:
			Game.swarm.cq_send("rh", {"id": net_id, "dmg": dmg, "at": at, "dir": dir, "p": part})
		return
	_wake_r = 0.0
	if not mine and not _full:
		dmg *= AI_K
	if _held:
		_hold_dmg += dmg
	if parts.has(part) and lost & int(PART_BIT[part]) == 0:
		parts[part] = float(parts[part]) - dmg
		hp -= dmg * PART_SHARE
		if float(parts[part]) <= 0.0:
			hp = maxf(hp - LOSS_DMG * (hp0 / HP), 1.0)
			_lose(part)
	else:
		hp -= dmg
	if hp <= 0.0:
		_die()
		if mine and Game.swarm != null:
			Game.swarm.mark_kill_ms = Time.get_ticks_msec()


## A part torn off: it falls away, and it's staggered.
func _lose(part: String) -> void:
	var bit := int(PART_BIT[part])
	if lost & bit:
		return
	_shed(bit)
	lost |= bit
	_units.gone[0] = lost & 2 != 0
	_units.gone[1] = lost & 4 != 0
	_units.left = 2 - int(_units.gone[0]) - int(_units.gone[1])
	_pilot.jets = _units.left
	if puppet:
		return
	_say("LOST %s, %.0f hp" % [part, hp])
	_snd("reaver_tear", 6.0)
	_snd("reaver_hurt", 4.0)
	if _held:
		stats["broken"] += 1
		_let_go("")
	_dash = 0.0
	_go("stagger")


func _shed(bit: int) -> void:
	var g: Skeleton3D = _sk.duplicate()
	var mid := Vector3.ZERO
	var n := 0
	for bi in _nodes.size():
		if _off[bi] & bit:
			mid += _nodes[bi].global_position
			n += 1
	mid /= maxf(n, 1.0)
	var back := Transform3D(Basis.IDENTITY, -mid)
	for bi in _nodes.size():
		g.set_bone_pose(bi, back * _nodes[bi].global_transform if _off[bi] & bit else Transform3D(Basis.from_scale(Vector3.ONE * 0.001), Vector3.ZERO))
	(g.get_node("Body") as MeshInstance3D).material_override = _mat
	m.world_root.add_child(g)
	g.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	g.global_transform = Transform3D(Basis.IDENTITY, mid)
	var out := (mid - Game.to_render(centre())).normalized()
	_gibs.append([g, vel * 0.5 + out * 9.0 + Vector3.UP * 8.0, Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)).normalized(), randf_range(1.5, 3.5), 0.0])
	if Game.gore:
		Game.gore.burst(centre() + out * 4.0, 2.0, Color(0.55, 0.12, 0.16), 14)


func _gibs_tick(dt: float) -> void:
	for g in _gibs.duplicate():
		if not is_instance_valid(g[0]):  # (before it's typed: a freed one can't be)
			_gibs.erase(g)
			continue
		var n: Node3D = g[0]
		g[4] += dt
		if g[4] > GIB_T:
			_gibs.erase(g)
			n.queue_free()
			continue
		if g[3] <= 0.0:
			continue
		g[1] += Vector3.DOWN * 18.0 * dt
		n.position += g[1] * dt
		n.basis = Basis(g[2] as Vector3, float(g[3]) * dt) * n.basis
		var floor_y := Terrain.ground(n.position) + 1.3
		if n.position.y < floor_y:
			n.position.y = floor_y
			g[3] = 0.0
			if m.sfx != null:
				m.sfx.play("trample", 0.0, 0.05, n.position.distance_to(m.player.pos))


func sword_test(b: PackedVector3Array, a: PackedVector3Array) -> Dictionary:
	if dead:
		return {}
	var at := MeleeAI._vs_body(b, a, pos)
	if at.is_finite():
		var near := ""
		var bd := 3.5
		for k in PART_BIT:
			if _segs.has(k):
				var d := Geometry3D.get_closest_point_to_segment(at, _segs[k][0], _segs[k][1]).distance_to(at)
				if d < bd:
					bd = d
					near = k
		return {"part": near, "at": at}
	for k in _segs:
		for i in 2:
			var c := Geometry3D.get_closest_points_between_segments(b[i], b[i + 1], _segs[k][0], _segs[k][1])
			if c[0].distance_to(c[1]) < 1.8:
				return {"part": "whip" if k == "whip2" else k, "at": c[0]}
	return {}


func sword_hit(h: Dictionary, way: Vector3, dmg: float, _by, _what := "cut") -> String:
	hit(dmg * CUT_K, h.get("at", centre()), way.normalized(), true, String(h.get("part", "")))
	return label + " DOWN" if dead else "%s HIT   %.0f / %.0f" % [label, maxf(hp, 0.0), hp_max]


func _die() -> void:
	if _held:
		_let_go("")
	dead = true
	_held_slot = -1
	_grip = 0.0
	age = 0.0
	remove_from_group("sword_target")
	if Game.gore:
		Game.gore.burst(centre(), 3.0, Color(0.55, 0.12, 0.16), 24)
	_snd("reaver_death", 3.0)
	_say("DEAD %s" % JSON.stringify(stats))


## Its jets out, it drops; then the death clip: to its knees, and over on its face.
func _dead_tick(dt: float, ground: float) -> void:
	vel = vel.move_toward(Vector3(0, vel.y, 0), dt * 40.0)
	vel.y -= 22.0 * dt
	pos += vel * dt
	if pos.y <= ground:
		if vel.y < -4.0:
			_snd("g_slam", 3.0)
		pos.y = ground
		vel = Vector3.ZERO
		if _done_t < 2.2 and _done_t + dt >= 2.2:
			_snd("g_slam", 4.0)  # (down on its face)
			if Game.gore:
				Game.gore.dirt(pos - _face().z * 6.0, 4.0, 24)
		_done_t += dt
	_mat.set_shader_parameter("dead", clampf(_done_t / 3.0, 0.0, 1.0))
	if _done_t < 4.0:
		_place()
		_animate(dt, Vector3.ZERO, false, false)


# --- the HUD ---------------------------------------------------------------------------------------------------------
## Red corners round it, how far, its health; the corners thicken and brighten through the tell.
static func draw_all(ci: CanvasItem, f: Font, w: float, h: float) -> void:
	for r in all:
		if is_instance_valid(r) and not r.dead and not r.show_off:
			r._draw_hud(ci, f, w, h)


func _draw_hud(ci: CanvasItem, f: Font, _w: float, _h: float) -> void:
	var top: Vector3 = m.hud._proj(pos + Vector3(0, 21.0, 0))
	var bot: Vector3 = m.hud._proj(pos)
	if top.z <= 0.0 or bot.z <= 0.0:
		return
	var red := Color(1.0, 0.18, 0.15, 0.6 + 0.4 * _glow)
	var r := maxf(absf(bot.y - top.y) * 0.5, 9.0)
	var c := Vector2((top.x + bot.x) * 0.5, (top.y + bot.y) * 0.5)
	var wide := 4.0 if action in ["tell", "coil", "gather", "surge"] else 2.0
	for s in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		var k: Vector2 = c + s * r
		ci.draw_polyline(PackedVector2Array([k - Vector2(s.x * r * 0.35, 0), k, k - Vector2(0, s.y * r * 0.35)]), red, wide)
	ci.draw_string(f, c + Vector2(-80, r + 18), "%s  %d m" % [label, roundi(pos.distance_to(m.player.pos))], HORIZONTAL_ALIGNMENT_CENTER, 160, 14, red)
	ci.draw_rect(Rect2(c.x - 40, r + c.y + 24, 80.0 * clampf(hp / hp_max, 0.0, 1.0), 3), red)


# --- co-op -------------------------------------------------------------------------------------------------------------
func _net_send(dt: float) -> void:
	if puppet or not _hosting() or _done_t > 6.0:
		return
	_net_t -= dt
	if _net_t > 0.0:
		return
	_net_t = 1.0 / NET_HZ
	var hs := -1
	if _held and is_instance_valid(prey):
		hs = Net.my_slot if prey == m.player else int(prey.slot)
	var st := [pos, vel, yaw, action, age, _anchor, hs, lost, hp, _air, _net_move[0], _net_move[1], _net_move[2], dead, hp_max, _skid]
	if _modded and _net_n % int(NET_HZ) == 0:  # (its name and colour, once a second: a guest who came late needs them too)
		st.append([label, _tint])
	_net_n += 1
	Net.send_sortie_ev("rvr", {"id": net_id, "st": st})


var _grabbed_me := false


## In builds from 0.7.12, for modders to copy (the Developer 2026-12-23: "Let modders have it"; held out till then, 2026-12-22: "keep it out
## of the next build for now iom still working on it"). It's in none of the game's own missions, nor in the update notes.
## To take it out again: IN_BUILDS false, and "assets/beta/reaver/*, audio/sfx/reaver_*" into export_presets.cfg's exclude_filter.
## --reaver-as-build: a run as a build without it.
const IN_BUILDS := true


static func held_back() -> bool:
	return not IN_BUILDS and OS.has_feature("template") or "--reaver-as-build" in OS.get_cmdline_user_args()


## A guest: the host's word ("rvr"). The state makes the puppet the first time, so a guest who came late has it too.
static func on_net(main, d: Dictionary) -> void:
	if held_back():
		return
	var r: Reaver = null
	var id := int(d.get("id", 0))
	for q in all:
		if is_instance_valid(q) and q.puppet and q.net_id == id:
			r = q
	if d.has("st"):
		var a: Array = d["st"]
		if a.size() < 15 or not a[0] is Vector3 or not (a[0] as Vector3).is_finite():
			return
		if r == null:
			r = Reaver.new(main, a[0], float(a[2]))
			r.puppet = true
			r.net_id = id
			main.world_root.add_child(r)
			LogBatch.out("REAVER puppet %d made on the host's word" % id)
		r._net_apply(a)
		return
	if r == null or main.player == null:
		return
	if d.has("snd"):
		var sn: Array = d["snd"]
		r._snd(String(sn[0]), float(sn[1]), float(sn[2]))
	elif not main.player.alive:
		return
	elif d.has("blow"):
		r._blow_me(String(d["blow"][0]), float(d["blow"][1]), d["blow"][2] if d["blow"].size() > 2 and d["blow"][2] is Vector3 else Vector3.ZERO)
		if "--reaverpoke" in OS.get_cmdline_user_args():  # (tests: a guest's parry, and its rounds on a part)
			r.parried_by_player()
			r.hit(100.0, r.centre(), Vector3.UP, true, "whip")
	elif d.has("grab"):
		main.player.throw_tumble(Vector3.UP * 12.0, float(d["grab"]) * 0.9, 0.6, "REAVER")
		r._grabbed_me = main.player.tumble_t > 0.0
		r._say("GRABBED me: %s" % r._grabbed_me)
		if not r._grabbed_me and Game.swarm != null:
			Game.swarm.cq_send("rf", {"id": id})
	elif d.has("loose"):
		if r._grabbed_me:
			r._loose_me(String(d["loose"][0]), d["loose"][1], float(d["loose"][2]), float(d["loose"][3]) if d["loose"].size() > 3 else SLAM_DMG)
		r._say("LET ME GO (%s)" % String(d["loose"][0]))
		r._grabbed_me = false
		r._held_slot = -1


func _net_apply(a: Array) -> void:
	_net_pos = a[0]
	vel = a[1]
	yaw = lerp_angle(yaw, float(a[2]), 0.5)
	if action != String(a[3]):
		action = String(a[3])
		_say("(puppet) %s" % action)
		age = float(a[4])
	_net_yaw = float(a[2])
	_net_anchor = a[5]
	if _held_slot < 0:
		_anchor = _net_anchor
	_held_slot = int(a[6])
	for k in PART_BIT:
		if int(a[7]) & int(PART_BIT[k]):
			_lose(k)
	hp = float(a[8])
	hp_max = maxf(float(a[14]), 1.0)
	_air = bool(a[9])
	_net_move = [a[10], bool(a[11]), bool(a[12])]
	_skid = a.size() > 15 and bool(a[15])
	if a.size() > 16 and a[16] is Array and a[16].size() == 2 and not _modded:
		_modded = true
		_look(String(a[16][0]).left(BetaBig.NAME_MAX), a[16][1])
		_say("(puppet) is \"%s\", tint %s, %.0f hp" % [label, _tint, float(a[14])])
	if bool(a[13]) and not dead:
		_die()


var _net_yaw := 0.0
var _net_anchor := Vector3.ZERO


func _puppet_tick(dt: float, ground: float) -> void:
	pos += vel * dt
	_net_pos += vel * dt
	pos = pos.lerp(_net_pos, clampf(dt * 10.0, 0.0, 1.0)) if pos.distance_to(_net_pos) < 60.0 else _net_pos
	yaw = lerp_angle(yaw, _net_yaw, clampf(dt * 12.0, 0.0, 1.0))
	_anchor = _anchor.lerp(_net_anchor, clampf(dt * 18.0, 0.0, 1.0))
	if action == "lash":
		_grip = smoothstep(0.035, 0.215, age) * (1.0 - smoothstep(0.31, 0.61, age))
	elif _held_slot >= 0:
		_grip = 1.0
	if _held_slot != Net.my_slot and action != "lash":
		_grabbed_me = false
	_pilot.step(dt, _face(), pos.y - ground, vel, _net_move[0], _air, _net_move[1], _net_move[2], action == "lunge" and age < DASH_T, vel)
	_thrust = lerpf(_thrust, _pilot.throttle, 1.0 - exp(-dt * 10.0))
	_place()
	_animate(dt, _net_move[0], _net_move[1], _net_move[2])
	_skid_marks()


## The host: a guest's hit ("rh"), its parry ("rp"), or that it couldn't be held ("rf") (Swarm.cq_apply).
static func guest_op(slot: int, op: String, d: Dictionary) -> bool:
	for r in all:
		if not is_instance_valid(r) or r.puppet or r.dead or r.net_id != int(d.get("id", -1)):
			continue
		if op == "rh":
			var at = d.get("at")
			var dir = d.get("dir")
			var dm := float(d.get("dmg", 0.0))
			if not is_finite(dm):
				return false
			_full = true
			r.hit(clampf(dm, 0.0, 120.0), at if at is Vector3 and at.is_finite() else r.centre(), dir if dir is Vector3 and dir.is_finite() else Vector3.FORWARD, false, String(d.get("p", "")).left(8))
			_full = false
			return true
		if Time.get_ticks_msec() - int(r._blow_ms.get(slot, -100000)) > 1500:
			return false  # (nothing of its on that pilot just now)
		if op == "rp":
			r.parried_by_player()
		elif r._held and is_instance_valid(r.prey) and r.prey is RemotePilot and int(r.prey.slot) == slot:
			r._held = false
			r._done()
		return true
	return false
