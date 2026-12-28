class_name AlphaTank
extends Node3D
## THE ALPHA TANK-CLASS (the Developer 2026-11-13): a Tank-class grown huge and wrong - rock pincers for hands, rock plates and
## horns, long shins, a glass head full of organs on a long neck (tools/blender/tank_alpha.py; exported skinned and animated by
## tank_alpha_export.py to assets/beta/alpha/alpha_tank.glb). One creature, drawn and run on its own, like the Fort-class.
##
## Its way of fighting (the Developer: "he should be a sneaky bastard, dash jumping away out of sight whenever the player gets
## their cursor over him, ducking behind cover (e.g. pillars in our cavern boss room), quickly jumping around changing position,
## getting on the ceiling, getting out of the players sight, give him an echoing clicking chatter as a mocking sound effect to
## disorient and scare the player (then he silently repositions and strikes) ... his attacks are hit and run, jump at the
## player, smash with claws, run off whilst they are stunned / slammed. He chips them down with his hit and run"):
##   HIDE     somewhere out of your sight (behind a pillar from you, up on the roof, round behind you), still; now and then it
##            chatters - the clicking, echoing, mocking - and moves on to another hide, closing in
##   EVADE    your aim on it (or a round into it): a dash-jump at once to a hide out of your sight; over and over (EVADE_CD)
##   STRIKE   from a hide, unseen, close enough and its strike ready: a silent leap at where you'll be; it smashes you with the
##            pincers if it reaches you (SMASH_DMG; on the ground you go down, in the air you're thrown), and in the same
##            breath it's gone again, jumping to a hide while you're down (FLEE)
## Where it can be: the floor (DriftCavern.floor_at, else the terrain) and, in THE DRIFT'S CAVERN, its roof (ceil_at: it hangs
## there upside down) and its walls (wall_spot: clinging on side-on, its head turned to you), its hides picked against the
## cavern's pillars (DriftCavern.pillars) as cover from your eye.
## THE FLURRY (the Developer 2026-11-13: "proper animated smashes with his claws, if he targets an arm, pintle, jump unit,
## those take damage and the players TSF judders a bit, if its the torso, the player is slammed hard and maybe thrown, knocked
## down etc"): the leap ends in a two-pincer slam; on a machine still on its feet it often stays a breath for a swipe or two
## (one pincer, wound back with its body and brought across), then it's gone. Each blow goes for a part on the side the pincer
## comes in from: an arm, a pintle, a jump unit (that part's damage, the machine judders, the aim knocked) or the torso
## (slammed: knocked flat or thrown tumbling).
## Rounds: the hit volume a sphere on its body (trace_all, weapons.gd, as the Heavy Laser-class's: its sphere handed to the
## native tracer so rounds through it come back to GDScript). Co-op: the host's, a puppet on a guest (FOR EVERYONE, below).
## A mod's copies of it, out in the open: A MOD'S, at the end.

const SCALE := 1.875  # (the model is built at the Tank-class's model size; the Tank-class is drawn 1.25: half as big again - the Developer 2026-11-13, "scale it down. try 50% larger than the current tank class"; was 2.5, twice it)
const HP := 300.0  # (the 36 mm: 1.5 a round, two guns ~54 a second; the 120 mm 20 a slug)
const SLUG_HIT := 45.0  # a 120 mm slug (not the BETA's one-shot SLUG_DMG): ~7 of them
const BODY_R := 3.45  # m: its hit sphere
const BODY_Y := 3.3  # m: the sphere's centre over its feet (under them, hung from the roof)
const EYE_UP := 15.0  # m: your eye over your machine's feet (the cockpit)
const AIM_SLACK := 1.7  # x its radius: your aim this close to it counts as on it
const VIEW_COS := 0.82  # your view cone (~35 degrees each side): in it, with nothing between, it's seen
const EVADE_CD := 0.75  # s between dodges (it can keep doing it)
const REACT := Vector2(0.0, 0.0)  # s your aim's on it before it goes: none - it's gone the instant your crosshair's on it (the Developer 2026-11-13: "thats how its meant to be, i will tune it later"; 0.25-0.45 gave a good shot a burst)
const SEEN_T := 1.2  # s in plain sight (not aimed at) before it moves
const COUNTER_P := 0.35  # its strike ready when it would dodge: the chance it leaps at you instead
const STRIKE_CD := Vector2(4.5, 8.0)  # s between strikes
const STRIKE_R := 95.0  # m: it leaps at you from this close
const SMASH_R := 9.0  # m: the pincers reach you
const SMASH_DMG := 22.0
const SMASH_SHOVE := 30.0  # m/s (in the air)
const HIDE_MIN := 28.0  # m from you, its hides
const HIDE_MAX := 85.0
const HOP_MAX := 75.0  # m: the furthest single jump
const REPOS_T := Vector2(2.0, 4.0)  # s hidden before it moves on
const CHATTER_T := Vector2(4.0, 9.0)  # s between chatters (only while hidden)
const HEAR_R := 900.0
# (the Developer 2026-11-13: "have him crawl on ceilings, and make him far faster so he can escape, get out of line of sight")
const CRAWL_V := 55.0  # m/s scuttling along the roof (or the floor) to a hide on the same surface
const CRAWL_FAST := 90.0  # (dodging that way)
const CRAWL_MAX := 70.0  # m: further, or another surface, it jumps
const JUMP_V_FAST := 160.0  # m/s: a dodge or an escape
const JUMP_V := 100.0  # a hop to a new hide
const STRIKE_V := 85.0  # its leap at you
# (the Developer 2026-11-13: "his leap is currently a floaty fall, it should be a coiled spring snapping off") The jumps go off
# like a spring: a tight coil first for a strike (COIL_T: crouched, then gone), all the speed at the launch (the way along
# eased out by SNAP: most of it covered in the first moments, easing in to land), a short flat arc.
# (the Developer 2026-11-13: "make his leaps further, maybe in like a 2 or 3 part series, so he hops quickly to get out of
# sight behind cover") Getting away (a dodge, after a strike) it makes for cover up to CHAIN_REACH off, in 2-3 quick hops
# (CHAIN_HOP each, zigzagging), barely touching down between them (CHAIN_TOUCH), the last into cover.
const CHAIN_REACH := 190.0
const CHAIN_HOP := 70.0
const CHAIN_TOUCH := 0.07  # s down between hops
const SCUTTLE_K := 2.8  # its run cycle this much faster crawling ("make his walking scuttle super fast too")
const COIL_T := 0.16  # s crouched before the strike snaps off
const SNAP := 2.6  # the ease-out's power
# (the Developer 2026-11-13: "add some wall perches") the cavern's walls, clung to at this much of the way floor to roof
const WALL_H := Vector2(0.3, 0.65)
const WALL_P := 0.35  # of its hides looked for, this share on the walls
# THE FLURRY (see the top)
const MAUL_P := 0.7  # the slam landed on a machine still standing: the chance it stays for more
const MAUL_N := Vector2i(1, 2)  # swipes after the slam
const STAND_D := 7.5  # m from your feet it stands to swipe
const SW_WIND := 0.14  # s: the pincer wound back (the body turned away with it)
const SW_HIT := 0.08  # s: brought across (the blow lands at its start)
const SW_FOLLOW := 0.07  # s: carried through, held (GPT: "one extra follow-through frame would add weight")
const SW_BACK := 0.25  # s: back to rest (the follow-through in it)
const SW_GAP := 0.05  # s between swipes
const TORSO_P := {"slam": 0.45, "swipe": 0.22, "last": 0.4}  # the chance a blow goes into the torso
const BLOW_DMG := {"arm": 26.0, "pintle": 22.0, "jump": 24.0}
const THROW_V := 22.0  # m/s: slammed in the torso, thrown this hard (on its feet half the time knocked flat instead)

static var all: Array = []
static var chatters := 0  # (its chatters heard: DriftAmbush's "did you hear something")

var m
var hp := HP
var dead := false
var pos := Vector3.ZERO  # its feet; hung from the roof, the point it hangs from
var yaw := 0.0
var ceiling := false
var wall := Vector3.ZERO  # on a wall: its normal (out of the rock); ZERO off the walls
var _face := Vector3.FORWARD  # on a wall: the way it faces along it
var state := "hide"
var _t := 0.0  # s in this state
var _evade_cd := 0.0
var _strike_cd := 3.0
var _repos := 2.0
var _chatter := 2.5
# the jump in progress
var _j_from := Vector3.ZERO
var _j_to := Vector3.ZERO
var _j_t := 0.0
var _j_dur := 0.0
var _j_peak := 0.0
var _j_ceil_from := false
var _j_ceil_to := false
var _j_wall_from := Vector3.ZERO
var _j_wall_to := Vector3.ZERO
var _j_q0 := Quaternion.IDENTITY  # its way up leaving, and arriving (the flip between them)
var _j_q1 := Quaternion.IDENTITY
var _j_c0 := Vector3.ZERO  # its middle leaving, arriving, and now (it turns over round its middle)
var _j_c1 := Vector3.ZERO
var _jc := Vector3.ZERO
var _j_kind := ""  # "evade", "hop", "strike", "flee"
var _j_coil := 0.0  # s still to crouch before it goes
var _chain: Array = []  # the hops still to go: [point, on the roof]
var _smashed := false
var _aim_t := 0.0
var _seen_t := 0.0
var _react := -1.0
# the model
var _model: Node3D
var _anim: AnimationPlayer
var _skel: Skeleton3D
var _stalk2 := -1
var _stalk2_rest := Quaternion.IDENTITY
var _cur_anim := ""
var _arm_bones: Array = []
var _slam_t := -1.0  # s since the strike launched (-1: none): the pincers up over it, then brought down
var _smash_at := -1.0  # (its _slam_t when they struck)
var _sw_t := -1.0  # s into a swipe (-1: none)
var _sw_arm := 0  # 0 its left pincer, 1 its right
var _sw_sgn := 1.0  # (that pincer's side of its body: the way the body turns with it)
var _sw_hit := false
var _sw_next := 0.0
var _maul_n := 0
var _twist := 0.0  # rad: the body turned about its up with a swipe
var _log := "--alphalog" in OS.get_cmdline_user_args()


func _init(main, at: Vector3, face_yaw: float) -> void:
	m = main
	pos = at
	yaw = face_yaw


func _ready() -> void:
	if net_id < 0:
		all.push_front(self)  # (the cavern's first: its beats and tests take all[0])
	else:
		all.append(self)
		add_to_group("sword_target")
	var sc: PackedScene = load("res://assets/beta/alpha/alpha_tank.glb")
	_model = sc.instantiate()
	_model.scale = Vector3.ONE * SCALE * size
	_model.rotation.y = PI  # (the GLB faces +Z - its pincers out that way; this node's front is -Z. Was missing till 2026-11-13: it struck backwards)
	add_child(_model)
	_anim = _model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	_skel = _model.find_child("Skeleton3D", true, false) as Skeleton3D
	if _skel:
		_stalk2 = _skel.find_bone("stalk2")
		if _stalk2 >= 0:
			_stalk2_rest = _skel.get_bone_pose_rotation(_stalk2)
	# (the glass head's shell: see-through, glossy; the organs inside show)
	var glass := _model.find_child("alpha_glass", true, false) as MeshInstance3D
	if glass:
		var gm := StandardMaterial3D.new()
		gm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		gm.albedo_color = Color(0.55, 0.08, 0.08, 0.3)
		gm.roughness = 0.08
		gm.metallic_specular = 0.9
		gm.rim_enabled = true
		gm.rim = 0.6
		gm.cull_mode = BaseMaterial3D.CULL_BACK
		glass.material_override = gm
	if tint is Color:
		_paint(tint)
	if _anim:
		_anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL  # (stepped in _process: the slam's arms and the neck go on top)
	if _skel:
		for b in ["upperarm.L", "upperarm.R", "forearm.L", "forearm.R"]:
			_arm_bones.append(_skel.find_bone(b))
	_play("idle")
	_place()
	if net_id < 0 and not puppet and Net.online() and Net.is_host():
		Net.send_sortie_ev("alf", {"spawn": [pos, yaw]})
	if _log:
		LogBatch.out("%s at (%.0f, %.0f, %.0f)" % [_nm(), pos.x, pos.y, pos.z])


func _exit_tree() -> void:
	all.erase(self)


# --- where it can be -------------------------------------------------------------------------------------------------
static func floor_y(x: float, z: float, near_y := INF) -> float:
	var f := DriftCavern.floor_at(x, z, near_y) if DriftCavern.on else -INF
	return f if f > -INF else Terrain.height(x, z)


static func roof_y(x: float, z: float) -> float:
	return DriftCavern.ceil_at(x, z) if DriftCavern.on else -INF


## A place on the cavern's wall beside p, out to one side (sgn: along the cavern's lat), h of the way floor to roof:
## [its feet's point on the rock, the wall's normal]; or [] (no cavern, no wall there, too low a roof).
static func wall_spot(p: Vector3, sgn: float, h: float) -> Array:
	if not DriftCavern.on:
		return []
	var f := DriftCavern._frame(p.x, p.z)
	var c := DriftCavern.cell(f.x, f.y)
	if c.x <= DriftCavern.NO or c.y - c.x < 22.0:
		return []
	var y := c.x + (c.y - c.x) * h  # (model y)
	var lat := f.y
	var last := lat
	var why := 0  # 1: the rock (or the floor rising to it), 2: the roof coming down to it
	for i in 200:
		lat += sgn * 1.5
		var q := DriftCavern.cell(f.x, lat)
		if q.x <= DriftCavern.NO or q.x > y - 1.0:
			why = 1
			break
		if q.y < y + 1.0:
			why = 2
			break
		last = lat
	if why == 0 or absf(last - f.y) < 6.0:
		return []
	var w := DriftCavern._world(f.x, last + sgn * 0.75)
	var n := -Vector3(DriftCavern._side.x, 0.0, DriftCavern._side.y) * sgn
	n = (n + (Vector3.DOWN if why == 2 else Vector3.UP * 0.3) * 0.5).normalized()  # (an overhang faces down a little)
	return [Vector3(w.x, DriftCavern._o.y + y, w.y), n]


## Its way up where it is: the floor's, the roof's (down), a wall's normal.
func _up() -> Vector3:
	if wall != Vector3.ZERO:
		return wall
	return Vector3.DOWN if ceiling else Vector3.UP


static func _up_of(roof: bool, w: Vector3) -> Vector3:
	if w != Vector3.ZERO:
		return w
	return Vector3.DOWN if roof else Vector3.UP


## Its body's middle (the hit sphere's centre).
func centre() -> Vector3:
	if state == "jump" and _j_coil <= 0.0:
		return _jc  # (turning over in the air: round its middle)
	return pos + _up() * body_y


## (tests: the human-like hunter, main.gd "alphahunt") where its middle was `lag` seconds ago - an eye and a hand that follow.
var _hist: Array = []


func lagged_centre(lag: float) -> Vector3:
	var now := Time.get_ticks_msec() * 0.001
	for i in range(_hist.size() - 1, -1, -1):
		if now - float(_hist[i][0]) >= lag:
			return _hist[i][1]
	return centre()


# --- FOR EVERYONE (docs/MP_AUDIT.md 12, the Developer 2026-12-02: "fix all 17 in order"). It was "single player / the host only
# for now": in co-op every machine made its own, the host's never went for a guest and a guest's kill did nothing for the beat.
# Now there is ONE, the host's. It hunts a human (_pr: the nearest alive one, the host's own pilot or another's machine), dodges
# ANY human's aim and hides from all their eyes (_eyes), and its blows on a guest land on that guest's own machine ("alf" blow).
# A guest has a PUPPET (puppet: no mind of its own): made on the host's word, moved by the host's state 15 times a second (the
# leap replayed from its own numbers in between), its sounds the host's; a guest's rounds into it are asked of the host (the "cq"
# event's "ah", Swarm.cq_apply).
class Prey:
	var who = null  # PilotMech (this machine's own) or RemotePilot
	var pos := Vector3.ZERO
	var vel := Vector3.ZERO
	var alive := false
	var grounded := true
	var downed := false
	var aim := Vector3.FORWARD


var _pr := Prey.new()
var _eyes: Array = []  # [eye, aim] of every human who could see it
var puppet := false
var _net_t := 0.0
var _net_pos := Vector3.INF
const NET_HZ := 15.0


static func _human_ok(h) -> bool:
	return h != null and is_instance_valid(h) and bool(h.alive) and h.get("phase") == "mech"


func _humans() -> Array:
	var out: Array = [m.player]
	if Net.online() and Net.is_host() and m.get("remotes") is Dictionary:
		for sl in m.remotes:
			if not DriftAmbush.owns(sl) and not OtherWing.owns(sl) and int(sl) < 9:  # (the humans' slots, not the AI flights' puppets)
				out.append(m.remotes[sl])
	return out


func _aim_of(h) -> Vector3:
	if h == m.player:
		return m.weapons.aim_dir() if m.weapons else m.player.flat_forward()
	var y := float(h.yaw)
	return Vector3(-sin(y), 0.0, -cos(y))


## Each tick (the host's, solo's): who it hunts (kept while they live; else the nearest alive human) and everyone's eyes.
func _prey_update() -> void:
	_eyes = []
	var best = null
	var bd := INF
	for h in _humans():
		if not _human_ok(h):
			continue
		_eyes.append([(h.pos as Vector3) + Vector3(0, EYE_UP, 0), _aim_of(h)])
		var d := (h.pos as Vector3).distance_to(pos)
		if d < bd:
			bd = d
			best = h
	if not _human_ok(_pr.who) or (state == "hide" and best != null and best != _pr.who and bd < (_pr.pos.distance_to(pos)) * 0.6):
		_pr.who = best if best != null else m.player
	var w = _pr.who
	_pr.pos = w.pos
	_pr.vel = w.vel
	_pr.alive = bool(w.alive)
	_pr.grounded = bool(w.grounded)
	_pr.downed = bool(w.downed)
	_pr.aim = _aim_of(w)
	if _eyes.is_empty():
		_eyes.append([_pr.pos + Vector3(0, EYE_UP, 0), _pr.aim])


func _eye() -> Vector3:
	return _pr.pos + Vector3(0, EYE_UP, 0)


func _aim() -> Vector3:
	return _pr.aim


## Nothing between your eye and this point (the cavern's pillars stand between; its roof and walls are what you're in).
static func clear_line(a: Vector3, b: Vector3) -> bool:
	for pl in DriftCavern.pillars:
		var c: Vector3 = pl["at"]
		var r: float = pl["r"]
		var d := Vector2(b.x - a.x, b.z - a.z)
		var l2 := d.length_squared()
		if l2 < 1e-4:
			continue
		var t := clampf(Vector2(c.x - a.x, c.z - a.z).dot(d) / l2, 0.0, 1.0)
		var q := Vector2(a.x, a.z) + d * t
		if q.distance_to(Vector2(c.x, c.z)) < r:
			var y := lerpf(a.y, b.y, t)
			if y > c.y - 2.0 and y < float(pl["top"]) + 2.0:
				return false
	return true


## In anyone's sight: in a human's view cone with nothing between.
func _seen_at(p: Vector3) -> bool:
	for ea in _eyes:
		var e: Vector3 = ea[0]
		var to := p - e
		if to.length() < 1.0:
			return true
		if to.normalized().dot(ea[1] as Vector3) < VIEW_COS:
			continue
		if _clear(e, p):
			return true
	return false


## Your aim on it (the crosshair on or close by), nothing between.
func _aimed_at() -> bool:
	var c := centre()
	for ea in _eyes:
		var e: Vector3 = ea[0]
		var av: Vector3 = ea[1]
		var to := c - e
		var d := to.length()
		var along := to.dot(av)
		if along <= 0.0:
			continue
		var off := (to - av * along).length()
		if off < body_r * AIM_SLACK + d * 0.01 and _clear(e, c):
			return true
	return false


# --- the hides -------------------------------------------------------------------------------------------------------
## A place out of your sight, HIDE_MIN..HIDE_MAX from you and within a jump of here (toward you: closer when stalking).
## [point, on the roof, the wall's normal (ZERO: not a wall)]; or [] when none.
func _pick_hide(closer := false, reach := HOP_MAX) -> Array:
	if _open:
		return _pick_open(closer, reach)
	var me: Vector3 = _pr.pos
	# (far off: the hides looked for round a point a jump nearer you, not round you - it closes in)
	var far := Vector2(me.x - pos.x, me.z - pos.z).length() > HIDE_MAX
	var ctr := me
	if far:
		var tw := Vector3(me.x - pos.x, 0, me.z - pos.z).normalized()
		ctr = pos + tw * (HOP_MAX * 0.75)
	var cands: Array = []
	# behind each pillar from you
	for pl in DriftCavern.pillars:
		var c: Vector3 = pl["at"]
		var away := Vector3(c.x - me.x, 0, c.z - me.z)
		if away.length() < 1.0:
			continue
		var at := c + away.normalized() * (float(pl["r"]) + 7.0) + away.normalized().cross(Vector3.UP) * randf_range(-4.0, 4.0)
		at.y = _fl(at.x, at.z, c.y)
		cands.append([at, false, Vector3.ZERO])
	# up on the roof, on the walls, and round about (behind you, off to your sides)
	for i in 14:
		var a := randf() * TAU
		var r := randf_range(HIDE_MIN, maxf(HIDE_MAX, reach * 0.9))
		var at := (ctr + Vector3(cos(a) * r * 0.5, 0, sin(a) * r * 0.5)) if far else (me + Vector3(cos(a) * r, 0, sin(a) * r))
		var ry := _rf(at.x, at.z)
		var roll := randf()
		if DriftCavern.on and roll < WALL_P:
			at.y = _fl(at.x, at.z, me.y)
			var ws := wall_spot(at, 1.0 if randf() < 0.5 else -1.0, randf_range(WALL_H.x, WALL_H.y)) if at.y > -INF else []
			if not ws.is_empty():
				cands.append([ws[0], false, ws[1]])
		elif ry > -INF and roll < WALL_P + (1.0 - WALL_P) * 0.55:
			cands.append([Vector3(at.x, ry, at.z), true, Vector3.ZERO])
		else:
			if DriftCavern.on and not DriftCavern.inside(Vector3(at.x, _fl(at.x, at.z, me.y) + 1.0, at.z)):
				continue
			at.y = _fl(at.x, at.z, me.y)
			cands.append([at, false, Vector3.ZERO])
	var best: Array = []
	var bs := -INF
	for cd in cands:
		var p: Vector3 = cd[0]
		var hop := p.distance_to(pos)
		var dme := Vector2(p.x - me.x, p.z - me.z).length()
		if hop > reach or hop < 10.0 or dme < HIDE_MIN or (dme > maxf(HIDE_MAX, reach * 0.9) and not far):
			continue
		if far and dme > Vector2(me.x - pos.x, me.z - pos.z).length() - 15.0:
			continue  # (far: only hides nearer you)
		var c := p + _up_of(cd[1], cd[2]) * body_y
		var sc := 0.0
		if _seen_at(c):
			sc -= 100.0
		elif not _clear(_eye(), c):
			sc += 25.0  # (behind cover: best of all)
		if cd[1]:
			sc += 15.0  # (the roof: unexpected, and it crawls there)
		elif cd[2] != Vector3.ZERO:
			sc += 13.0  # (a wall: as unexpected)
		sc -= (dme * 0.3) if far else absf(dme - (40.0 if closer else 60.0)) * 0.4
		sc += randf() * 12.0
		if sc > bs:
			bs = sc
			best = cd
	return best


# --- the loop --------------------------------------------------------------------------------------------------------
func _process(dt: float) -> void:
	if withdrawn and not dead:
		if state == "jump":
			_jump(dt)
		_animate(dt)
		_place()
		return
	if puppet:
		_puppet_tick(dt)
		return
	if dead or m == null or m.player == null:
		if _open:
			_settle(dt)
			_place()
		_animate(dt)
		_net_send(dt)
		return
	_prey_update()
	if not awake:
		awake = _human_ok(_pr.who) and pos.distance_to(_pr.pos) < wake_r
		_animate(dt)
		_place()
		_net_send(dt)
		return
	_t += dt
	_evade_cd -= dt
	_strike_cd -= dt
	match state:
		"hide":
			_hide(dt)
		"jump":
			_jump(dt)
		"crawl":
			_crawl(dt)
		"touch":
			if _t >= CHAIN_TOUCH:
				var nx: Array = _chain.pop_front()
				_leap_to(nx[0], nx[1], _j_kind, -1.0, nx[2])
		"maul":
			_maul(dt)
		"land":
			if _t > 0.25:
				_go("hide")
		"circle":
			_circle(dt)
		"hunt":
			_hunt(dt)
	if _open:
		_settle(dt)
	_animate(dt)
	_place()
	_net_send(dt)
	_test_cam()
	_hist.append([Time.get_ticks_msec() * 0.001, centre()])
	if _hist.size() > 60:
		_hist.pop_front()
	if _log and Engine.get_process_frames() % 120 == 0:
		LogBatch.out("%s traced %d, hp %.0f, aim on it %s" % [_nm(), traced, hp, _aimed_at()])


## Tests: --alphacam (the chase view): a camera off to the side watching it and you both.
var _cam_on := "--alphacam" in OS.get_cmdline_user_args()


func _test_cam() -> void:
	if not _cam_on or m.chase_cam == null or self != all[0]:
		return
	if not m.chase:
		m._toggle_chase()
	var me: Vector3 = m.player.pos + Vector3(0, 8, 0)
	var mid := me.lerp(centre(), 0.5)
	var ab := centre() - me
	var side := Vector3(-ab.z, 0, ab.x).normalized()
	var eye := mid + side * maxf(ab.length() * 0.8, 40.0) + Vector3(0, 6, 0)
	if DriftCavern.on:
		var ry := DriftCavern.ceil_at(eye.x, eye.z)
		if ry == -INF or not DriftCavern.inside(Vector3(eye.x, mid.y, eye.z)):
			eye = mid - ab.normalized() * 30.0 + Vector3(0, 10, 0)  # (out of the cavern's side: from behind you instead)
	m.chase_cam.global_position = Game.to_render(eye)
	m.chase_cam.look_at(Game.to_render(mid))
	m.chase_cam.fov = 60.0


func _go(s: String) -> void:
	if hunts and s == "hide":
		s = "hunt"  # (a brawler never hides)
	state = s
	_t = 0.0
	if _log:
		LogBatch.out("%s %s (%s) at %.0f m%s [f%d]" % [_nm(), s, _j_kind, pos.distance_to(_pr.pos), ", on the roof" if ceiling else (", on a wall" if wall != Vector3.ZERO else ""),Engine.get_frames_drawn()])


func _hide(dt: float) -> void:
	if hunts:
		_go("hunt")
		return
	var p := _pr
	if wall != Vector3.ZERO:
		_face = _face.lerp((_eye() - pos).normalized(), clampf(dt * 4.0, 0.0, 1.0)).normalized()  # (its head turned to you along the rock)
	elif not ceiling:
		var to := p.pos - pos
		yaw = lerp_angle(yaw, atan2(-to.x, -to.z), clampf(dt * 4.0, 0.0, 1.0))  # (always facing you)
	_play("idle")
	# Your aim on it: away after a moment; in plain sight: away after longer.
	var aimed := _aimed_at()
	var seen := _seen_at(centre())
	_aim_t = (_aim_t + dt) if aimed else 0.0
	_seen_t = (_seen_t + dt) if seen else 0.0
	if aimed and _react < 0.0:
		_react = randf_range(REACT.x, REACT.y)
	elif not aimed:
		_react = -1.0
	if _evade_cd <= 0.0 and ((aimed and _aim_t >= _react) or _seen_t > SEEN_T):
		# (a good tracker never leaves it unseen: then, now and again, it comes straight at you through your fire instead)
		if _strike_cd <= 0.0 and pos.distance_to(p.pos) < strike_r and p.alive and randf() < COUNTER_P and _can_reach():
			_strike()
		elif _open and not aimed and not _covered and pos.distance_to(p.pos) < maxf(HIDE_MAX, strike_r):
			_go("circle")  # (in plain sight and no cover near)
		else:
			_dodge()
		return
	# The strike: close, ready, your crosshair not on it (best unseen: then sooner).
	var d := pos.distance_to(p.pos)
	if _strike_cd <= (0.0 if not seen else -1.5) and d < strike_r and p.alive and not aimed and _can_reach():
		_strike()
		return
	# The chatter, while it waits.
	_chatter -= dt
	if _chatter <= 0.0:
		_chatter = randf_range(CHATTER_T.x, CHATTER_T.y)
		_snd("alpha_chatter", 2.0, 0.08, d, randf_range(0.85, 1.1), 140.0)
		if net_id < 0:
			chatters += 1
	# On to another hide, closing in.
	_repos -= dt * (2.5 if d > HIDE_MAX else 1.0)
	if _repos <= 0.0:
		_repos = randf_range(REPOS_T.x, REPOS_T.y)
		var h := _pick_hide(true)
		if not h.is_empty():
			_move_to(h[0], h[1], "hop", h[2])


func _dodge() -> void:
	_evade_cd = evade_cd
	_aim_t = 0.0
	_seen_t = 0.0
	_react = -1.0
	if _escape("evade"):
		return
	var h := _pick_hide()
	if h.is_empty():
		# (nowhere unseen in a jump: sideways off your line, as far as it goes)
		var to: Vector3 = _pr.pos - pos
		var side := Vector3(-to.z, 0, to.x).normalized() * (1.0 if randf() < 0.5 else -1.0)
		var at := pos + side * randf_range(25.0, 40.0)
		at.y = _fl(at.x, at.z, pos.y)
		h = [_out(at) if _open else at, false, Vector3.ZERO]
	_move_to(h[0], h[1], "evade", h[2])


## Away to cover up to CHAIN_REACH off: one move if it's near (a crawl or a jump), else 2-3 quick hops zigzagging there.
func _escape(kind: String) -> bool:
	var h := _pick_hide(false, CHAIN_REACH)
	if h.is_empty():
		return false
	var fin: Vector3 = h[0]
	var fc: bool = h[1]
	var fw: Vector3 = h[2]
	var d := fin.distance_to(pos)
	var n := clampi(ceili(d / CHAIN_HOP), 1, 3)
	_chain = []
	if n == 1:
		if _open and kind == "flee":
			_leap_to(fin, false, kind)  # (never a run from under your feet)
		else:
			_move_to(fin, fc, kind, fw)
		return true
	var flat := Vector3(fin.x - pos.x, 0, fin.z - pos.z)
	var side := flat.cross(Vector3.UP).normalized()
	var sgn := 1.0 if randf() < 0.5 else -1.0
	for i in range(1, n):
		var q := pos.lerp(fin, float(i) / n) + side * randf_range(8.0, 16.0) * sgn
		sgn = -sgn
		var roof := ceiling and fc and _rf(q.x, q.z) > -INF
		var fy := pos.y if wall == Vector3.ZERO else _fl(pos.x, pos.z, pos.y - 20.0)  # (off a wall: by the floor under it)
		q.y = _rf(q.x, q.z) if roof else _fl(q.x, q.z, fy)
		if not roof and DriftCavern.on and not DriftCavern.inside(Vector3(q.x, q.y + 2.0, q.z)):
			q = pos.lerp(fin, float(i) / n)  # (the zigzag off into the wall: straight on instead)
			q.y = _fl(q.x, q.z, fy)
		if q.y == -INF:
			_chain = []
			_move_to(fin, fc, kind, fw)  # (no floor for the hop: all the way in one)
			return true
		_chain.append([_out(q) if _open else q, roof, Vector3.ZERO])
	_chain.append([fin, fc, fw])
	var first: Array = _chain.pop_front()
	_leap_to(first[0], first[1], kind, -1.0, first[2])
	return true


func _strike() -> void:
	_chain = []
	_slam_t = 0.0
	_smash_at = -1.0
	var p := _pr
	_strike_cd = randf_range(strike_cd.x, strike_cd.y)
	_smashed = false
	if _open:
		if not _strike_open():
			_slam_t = -1.0
			_strike_cd = 1.0
			if state != "circle" and state != "hunt":
				_go("hide")
		return
	var d := pos.distance_to(p.pos)
	var dur := clampf(d / STRIKE_V, 0.35, 1.1)
	var at := p.pos + Vector3(p.vel.x, 0, p.vel.z) * dur  # (where you'll be)
	at.y = _fl(at.x, at.z, p.pos.y)
	_leap_to(at, false, "strike", dur)


## To a hide: along the same surface and near, it crawls there (the roof: hanging on, scuttling); else it jumps (to and
## from the walls always).
func _move_to(to: Vector3, to_ceiling: bool, kind: String, to_wall := Vector3.ZERO) -> void:
	if to_wall == Vector3.ZERO and wall == Vector3.ZERO and to_ceiling == ceiling \
			and Vector2(to.x - pos.x, to.z - pos.z).length() < CRAWL_MAX and _crawl_clear(to):
		_j_to = to
		_j_kind = kind
		_play("run")
		_scrabble()
		_go("crawl")
		return
	_leap_to(to, to_ceiling, kind, -1.0, to_wall)


## THE SCRABBLE (the Developer 2026-11-13: "give him scrabbling sounds when hes scuttling around quickly", "but echoey in
## the cavern"): its talons racing over the rock (alpha_scrabble: ElevenLabs, a cave echo baked in, Gemini-checked), louder
## dodging; again every couple of seconds while it keeps going.
var _scr_next := 0.0


func _scrabble() -> void:
	_scr_next = (_t if state == "crawl" else 0.0) + randf_range(1.8, 2.4)
	_snd("alpha_scrabble", 0.0 if _j_kind == "evade" else -4.0, 0.12, pos.distance_to(m.player.pos), randf_range(0.92, 1.12), 110.0)


## The way along the surface to `to` there all the way (the roof over it, nothing to cross).
func _crawl_clear(to: Vector3) -> bool:
	if _open:
		for i in range(1, 9):
			if not _ok(pos.lerp(to, i / 8.0)):
				return false
		return true
	if not ceiling:
		return not DriftCavern.on or DriftCavern.inside(Vector3(to.x, to.y + 2.0, to.z))
	for i in range(1, 6):
		var q := pos.lerp(to, i / 5.0)
		if _rf(q.x, q.z) == -INF:
			return false
	return true


func _crawl(dt: float) -> void:
	var to := Vector3(_j_to.x - pos.x, 0, _j_to.z - pos.z)
	var d := to.length()
	var v := (CRAWL_FAST if _j_kind == "evade" else CRAWL_V) * _k
	if d < 1.0 or _t > 3.0:
		_go("hide")
		return
	var step := to / d * minf(v * dt, d)
	var nx := pos.x + step.x
	var nz := pos.z + step.z
	var ny := _rf(nx, nz) if ceiling else _fl(nx, nz, pos.y)
	if ny == -INF:
		_leap_to(_j_to, ceiling, _j_kind)  # (the roof runs out: across the gap)
		return
	pos = Vector3(nx, ny, nz)
	yaw = lerp_angle(yaw, atan2(-to.x, -to.z), clampf(dt * 10.0, 0.0, 1.0))
	if _t >= _scr_next:
		_scrabble()
	# your aim on it as it goes: off the surface at once
	if _j_kind != "evade" and _evade_cd <= 0.0 and _aimed_at():
		_dodge()


## A jump from here to `to` (on the roof: hanging from it; to_wall: clinging to the wall there), its own time; evading,
## fast and flat. It turns over in the air from its way up here to the one there (THE FLIP, _place).
func _leap_to(to: Vector3, to_ceiling: bool, kind: String, dur := -1.0, to_wall := Vector3.ZERO) -> void:
	_j_c0 = centre()
	_j_q0 = _rest_basis().get_rotation_quaternion()
	_j_from = pos
	_j_to = to
	_j_ceil_from = ceiling
	_j_ceil_to = to_ceiling and to_wall == Vector3.ZERO
	_j_wall_from = wall
	_j_wall_to = to_wall
	_j_kind = kind
	_flip_dir = 1.0 if randf() < 0.5 else -1.0
	_j_c1 = to + _up_of(_j_ceil_to, to_wall) * body_y
	var dir := to - pos
	var ty := yaw if Vector2(dir.x, dir.z).length() < 1.0 else atan2(-dir.x, -dir.z)
	if kind == "strike":
		var tp: Vector3 = _pr.pos - to
		if Vector2(tp.x, tp.z).length() > 1.0:
			ty = atan2(-tp.x, -tp.z)
	if to_wall != Vector3.ZERO:
		_j_q1 = _wall_basis(to_wall, _eye() - to).get_rotation_quaternion()
	else:
		_j_q1 = _basis_on(_j_ceil_to, ty).get_rotation_quaternion()
	var dist := to.distance_to(pos)
	if dur < 0.0:
		dur = clampf(dist / (JUMP_V_FAST if kind == "evade" or kind == "flee" else JUMP_V) / _k, 0.18, 0.9 * maxf(1.0, 1.0 / _k))
	_j_dur = dur
	var flat := not (_j_ceil_to or ceiling or to_wall != Vector3.ZERO or wall != Vector3.ZERO)
	_j_peak = 0.0 if not flat else clampf(dist * 0.07, 1.5, 8.0) * (0.5 if kind == "evade" or kind == "flee" else 1.0)  # (flat: a snap, not a lob)
	if _open:
		_j_peak = maxf(maxf(_j_peak, _peak_want), _clear_peak(pos, to))
		_peak_want = 0.0
	_j_t = 0.0
	_j_coil = COIL_T if kind == "strike" else 0.0
	_play("crouch" if _j_coil > 0.0 else "air")
	if kind == "evade" or kind == "flee":
		_snd("alpha_skitter", -2.0, 0.1, pos.distance_to(m.player.pos), 1.0, 90.0)
	_go("jump")


func _jump(dt: float) -> void:
	if _j_coil > 0.0:
		_j_coil -= dt  # (coiled: down and still, then gone)
		if _j_coil <= 0.0:
			_play("air")
		return
	_j_t += dt
	var s := clampf(_j_t / _j_dur, 0.0, 1.0)
	var e := 1.0 - pow(1.0 - s, SNAP)  # (snapped off: the way along front-loaded)
	var arc := _j_peak * 4.0 * e * (1.0 - e)
	var p := _j_from.lerp(_j_to, e)
	p.y += arc
	var was := _jc
	_jc = _j_c0.lerp(_j_c1, e) + Vector3(0, arc, 0)
	if _open:
		var g := Terrain.height(p.x, p.z)
		p.y = maxf(p.y, g)
		_jc.y = maxf(_jc.y, g + body_y)
		if _j_t <= dt:
			was = _jc
	var to := _j_to - _j_from
	if Vector2(to.x, to.z).length() > 1.0:
		yaw = atan2(-to.x, -to.z)
	if _j_kind == "strike":
		var tp: Vector3 = _pr.pos - p
		if Vector2(tp.x, tp.z).length() > 1.0:
			yaw = atan2(-tp.x, -tp.z)  # (lunging: its face on you)
	pos = p
	var past := s > (0.25 if _j_kind == "strike" else 0.5)
	ceiling = _j_ceil_to if past else _j_ceil_from
	wall = _j_wall_to if past else _j_wall_from
	# The strike: the pincers reach you on the way.
	if puppet:  # (a guest's: the leap replayed, nothing decided; the host's next word says what came of it)
		if s >= 1.0:
			ceiling = _j_ceil_to
			wall = _j_wall_to
			pos = _j_to
		return
	if _j_kind == "strike" and not _smashed and _pr.alive:
		var pc: Vector3 = _pr.pos + Vector3(0, 7.0, 0)
		if size < 1.0:
			pc.y = _pr.pos.y + maxf(7.0 * size, 4.0)
		if (Geometry3D.get_closest_point_to_segment(pc, was, _jc) if _open else _jc).distance_to(pc) < smash_r:
			_smash()
			if state != "jump":
				return  # (stayed for the flurry)
	if s >= 1.0:
		ceiling = _j_ceil_to
		wall = _j_wall_to
		pos = _j_to
		if wall != Vector3.ZERO:
			_face = -Basis(_j_q1).z
		_play("land")
		if _j_kind == "strike":
			# hit or missed: gone again at once, while you're down
			if not hunts and _escape("flee"):
				return
		if not _chain.is_empty():
			_go("touch")  # (down for a blink, then the next hop)
			return
		_go("land")


## The leap's end: both pincers down on you. On a machine still on its feet it often stays for a swipe or two (THE FLURRY).
func _smash() -> void:
	_smashed = true
	_smash_at = maxf(_slam_t, 0.0)
	var p := _pr
	var floored := _blow(2, TORSO_P["slam"])
	if not floored and p.alive and p.grounded and not p.downed and (randf() < MAUL_P or hunts):
		_maul_n = randi_range(MAUL_N.x, MAUL_N.y)
		_sw_next = 0.22  # (the slam's pincers back up first)
		ceiling = false
		wall = Vector3.ZERO
		_chain = []
		_play("idle")
		_go("maul")


## THE FLURRY: stood at your machine's front, a pincer at a time, then gone.
func _maul(dt: float) -> void:
	var p := _pr
	var to := p.pos - pos
	to.y = 0.0
	if not p.alive or p.downed or to.length() > smash_r * 2.5 or _t > 2.5:
		_flee()
		return
	var spot := p.pos - to.normalized() * stand_d
	spot.y = _fl(spot.x, spot.z, p.pos.y)
	if _open:
		spot = _out(spot)
	if spot.y > -INF:
		pos = pos.lerp(spot, clampf(dt * 14.0, 0.0, 1.0))
	yaw = lerp_angle(yaw, atan2(-to.x, -to.z), clampf(dt * 12.0, 0.0, 1.0))
	if _sw_t < 0.0:
		if _maul_n <= 0:
			_flee()
			return
		if _t >= _sw_next:
			_sw_arm = 1 - _sw_arm if _t > 0.3 else randi() % 2
			_sw_sgn = signf((_local(_pincer(_sw_arm))).x) if _skel else 1.0
			if _sw_sgn == 0.0:
				_sw_sgn = 1.0
			_sw_t = 0.0
			_sw_hit = false
			_snd("alpha_skitter", -4.0, 0.1, 0.0, 1.4, 60.0)
	elif not _sw_hit and _sw_t >= SW_WIND:
		_sw_hit = true
		_maul_n -= 1
		_sw_next = _t + SW_HIT + SW_BACK + SW_GAP - 0.1
		if _blow(_sw_arm, TORSO_P["last"] if _maul_n <= 0 else TORSO_P["swipe"]):
			_maul_n = 0  # (slammed away: it's done)


func _flee() -> void:
	if hunts:
		_go("hunt")
		return
	if not _escape("flee"):
		_dodge()
	if state == "maul":
		_go("hide")


## One blow on your machine from a pincer (arm 0 its left, 1 its right, 2 both: the slam), into the part on the side it comes
## in from: an arm, a pintle, a jump unit (that part's damage; the machine judders, the aim knocked) or, torso_p of the time,
## the torso (slammed: on its feet knocked flat or thrown, in the air thrown tumbling). True when it went into the torso.
func _blow(arm: int, torso_p: float) -> bool:
	var torso_roll := randf() < torso_p
	if _pr.who != null and _pr.who != m.player and Net.online():
		Net.send_sortie_ev("alf", {"id": net_id, "blow": [arm, torso_roll]}, int(_pr.who.slot))  # (another human's machine: the blow lands there, _blow_me)
		if _log:
			LogBatch.out("%s BLOW %s on slot %d (theirs to take): %s" % [_nm(), ["left pincer", "right pincer", "slam"][arm], int(_pr.who.slot), "the torso" if torso_roll else "a limb"])
		return torso_roll
	return _blow_me(arm, torso_roll)


## The blow on this machine's own pilot (the host's or solo's from _blow; a guest's on the host's word).
func _blow_me(arm: int, torso_roll: bool) -> bool:
	var p: PilotMech = m.player
	var away := p.pos - pos
	away.y = 0.0
	away = away.normalized() if away.length() > 0.5 else -p.flat_forward()
	var sd := "l" if randf() < 0.5 else "r"
	if arm < 2 and _skel:
		sd = "r" if (p.basis().inverse() * (_pincer(arm) - p.pos)).x > 0.0 else "l"
	var part := "torso"
	if not torso_roll:
		var opts := [sd + "_arm", sd + "_jump"]
		if p.pintles_fitted and float(p.parts.get(sd + "_pintle", 0.0)) > 0.0:
			opts.append(sd + "_pintle")
		part = opts[randi() % opts.size()]
	var torso := part == "torso"
	var dmg: float = smash_dmg if torso else float(BLOW_DMG[part.substr(2)]) * _bk
	p.note_hit(mod_name + ": " + String(PilotMech.PART_NAMES.get(part, part)))
	m._on_player_hit(part, dmg, "alpha")  # (damage first: a downed machine's blows go to the hatch)
	var local := p.basis().inverse() * (p.pos + Vector3(0, 8.0, 0) - centre()).normalized()
	var cp = Game.weapons.cockpit if Game.weapons != null else null
	var shake: float = Game.settings.get("shake", 1.0)
	if Game.weapons != null and Game.weapons.model != null:
		Game.weapons.model.impact(1.0 if torso else 0.7, -local)
	if torso:
		if cp != null:
			cp.head_vel += local * 2.2 * shake
		if p.grounded and randf() < 0.5:
			p.knock_down(mod_name, "", away * 16.0)
		else:
			p.throw_tumble(away * (THROW_V if p.grounded else SMASH_SHOVE) + Vector3.UP * (10.0 if p.grounded else 6.0),
				randf_range(2.2, 3.4) * (1.0 if randf() < 0.5 else -1.0), 1.1, mod_name)
		p.jolt.emit(2.4)
		if m.hud:
			m.hud.white = maxf(m.hud.white, 0.35)
		m.sfx.play("g_slam_hit", 5.0, 0.06)
		m.sfx.play("hull_tear", 1.0, 0.08)
	else:
		# THE JUDDER: the frame rocked, the view thrown, the aim knocked off a little
		if cp != null:
			cp.head_vel += local * 1.1 * shake
		p.jolt.emit(1.2)
		if not p.downed:
			p.vel += away * 6.0
			var kick := randf_range(0.04, 0.08) * (1.0 if sd == "l" else -1.0)
			p.yaw += kick
			p.yaw_target += kick
			p.aim_pitch += randf_range(-0.05, 0.05)
		m.sfx.play("g_swipe_hit", 3.0, 0.06)
	if _log:
		LogBatch.out("%s BLOW %s: %s %.0f%s" % [_nm(), ["left pincer", "right pincer", "slam"][arm], part, dmg,
			(" (%s)" % ("down" if p.downed else "thrown")) if torso else ""])
	return torso


## A pincer's tip now (world), and a world point in its own frame.
func _pincer(arm: int) -> Vector3:
	var bi: int = _arm_bones[2 + arm] if _arm_bones.size() > 2 + arm else -1
	if bi < 0:
		return centre()
	var g := _skel.global_transform * _skel.get_bone_global_pose(bi).origin
	return transform * (global_transform.affine_inverse() * g)


func _local(w: Vector3) -> Vector3:
	return transform.affine_inverse() * w


# --- drawing ---------------------------------------------------------------------------------------------------------
func _place() -> void:
	var b := _rest_basis()
	if state == "jump" and _j_coil <= 0.0 and _j_dur > 0.0:
		var s := clampf(_j_t / _j_dur, 0.0, 1.0)
		var floor_hop := _j_wall_from == Vector3.ZERO and _j_wall_to == Vector3.ZERO and not _j_ceil_from and not _j_ceil_to
		if floor_hop:
			b = _basis_on(false, yaw) * Basis(Vector3.RIGHT, -0.55 * sin(PI * s))  # (floor to floor: a tuck forward and out of it)
		else:
			b = _flip(s)
		transform = Transform3D(b, _jc - b.y * body_y)  # (turning round its middle)
		return
	if _twist != 0.0:
		b = Basis(b.y.normalized(), _twist) * b
	if _open and not dead:
		b = Basis(Quaternion(Vector3.UP, _tilt)) * b
	transform = Transform3D(b, pos)  # (a child of world_root: world coordinates)


## THE FLIP (the Developer 2026-11-13: "a proper flip animation when it leaps from a ceiling, vertical wall etc"; "if hes on
## the ceiling, he flips mid air as he lunges at the TSF so he lands not upside down"; "he hits the mech backwards after a
## clumsy mid air roll over needs a better animation"): off the roof or a wall its nose swings onto the way it's going at
## once - head first, pincers leading - and it twists about that line, one clean half-roll, to come out the right way up
## (a strike: upright and facing you by halfway, the pincers up for the slam); then the nose onto where it lands facing.
func _flip(s: float) -> Basis:
	var b0 := Basis(_j_q0)
	var b1 := Basis(_j_q1)
	var strike := _j_kind == "strike"
	var go := _j_c1 - _j_c0
	go = go.normalized() if go.length() > 0.5 else -b1.z
	if strike:
		go = (go + Vector3.UP * maxf(-go.y, 0.0) * 0.6).normalized()  # (diving at you: the nose flatter than the drop, on you)
	var f0 := -b0.z
	var f1 := -b1.z
	var k_in := smoothstep(0.0, 0.18 if strike else 0.25, s)
	var k_out := smoothstep(0.4 if strike else 0.6, 0.62 if strike else 1.0, s)
	var fwd := _nlerp(_nlerp(f0, go, k_in), f1, k_out)
	# the twist: its up taken from where it left to where it lands, round the nose (the one way, never back and forth)
	var u0 := (b0.y - fwd * b0.y.dot(fwd))
	var u1 := (b1.y - fwd * b1.y.dot(fwd))
	if u0.length() < 0.05:
		u0 = fwd.cross(Vector3.RIGHT)
	if u1.length() < 0.05:
		u1 = Vector3.UP - fwd * fwd.y
	u0 = u0.normalized()
	u1 = u1.normalized()
	var ang := u0.signed_angle_to(u1, fwd)
	if absf(absf(ang) - PI) < 0.35:
		ang = PI * _flip_dir  # (a half-roll: always the same way through a jump)
	var k_tw := smoothstep(0.04, 0.42 if strike else 0.7, s)
	var up := u0.rotated(fwd, ang * k_tw)
	return Basis.looking_at(fwd, up)


var _flip_dir := 1.0


static func _nlerp(a: Vector3, b: Vector3, k: float) -> Vector3:
	var v := a.lerp(b, k)
	return v.normalized() if v.length() > 0.01 else b


## Its way up where it is: on the floor, upright; on the roof, hung upside down; on a wall, side-on to the rock.
func _rest_basis() -> Basis:
	if wall != Vector3.ZERO:
		return _wall_basis(wall, _face)
	return _basis_on(ceiling, yaw)


static func _basis_on(roof: bool, y: float) -> Basis:
	if roof:
		return Basis(Vector3.FORWARD, PI) * Basis(Vector3.UP, -y)
	return Basis(Vector3.UP, y)


## On a wall (normal n), its belly to the rock, its head along it toward `face` as near as the wall lets it.
static func _wall_basis(n: Vector3, face: Vector3) -> Basis:
	var f := face - n * face.dot(n)
	if f.length() < 0.05:
		f = Vector3.UP - n * n.y
	if f.length() < 0.05:
		f = Vector3.FORWARD
	return Basis.looking_at(f.normalized(), n)


func _play(n: String) -> void:
	if _anim == null or _cur_anim == n or not _anim.has_animation(n):
		return
	_cur_anim = n
	_anim.play(n, 0.12)


## The cycle stepped, then on top of it: the pincers' slam, the neck's sway.
func _animate(dt: float) -> void:
	if _anim:
		_anim.advance(dt * (SCUTTLE_K if state == "crawl" or state == "circle" or state == "hunt" else 1.0) * (_k if _open else 1.0))
	if _slam_t >= 0.0:
		_slam_t += dt
	if _sw_t >= 0.0:
		_sw_t += dt
	_slam_arms()
	_sway(dt)


## THE SLAM (the Developer 2026-11-13: "an animation for where it slams into the TSF with its pincers"): from the launch the
## pincers come up and back over its head; at the smash they're brought down hard (0.12 s), then ease back (0.4 s).
## A SWIPE (THE FLURRY): one pincer wound up and back, the body turned away with it (SW_WIND), then brought across and down
## hard with the body swung through (SW_HIT), then back (SW_BACK).
func _slam_arms() -> void:
	_twist = 0.0
	if _skel == null or _arm_bones.is_empty() or (_slam_t < 0.0 and _sw_t < 0.0):
		return
	var ups := [0.0, 0.0]
	if _slam_t >= 0.0:
		var up := 0.0
		if _smash_at < 0.0:
			up = smoothstep(0.0, COIL_T + 0.15, _slam_t)  # (raised through the coil and the flight)
			if _slam_t > 2.0:
				_slam_t = -1.0  # (missed: let them down)
				up = 0.0
		else:
			var u := _slam_t - _smash_at
			if u < 0.12:
				up = lerpf(1.0, -0.55, u / 0.12)  # (down, hard, past the rest)
			elif u < 0.52:
				up = lerpf(-0.55, 0.0, smoothstep(0.12, 0.52, u))
			else:
				_slam_t = -1.0
		ups = [up, up]
	if _sw_t >= 0.0:
		var t := _sw_t
		var a := 0.0
		if t < SW_WIND:
			var k := smoothstep(0.0, SW_WIND, t)
			a = 1.15 * k
			_twist = -0.45 * k * _sw_sgn
		elif t < SW_WIND + SW_HIT:
			var k := (t - SW_WIND) / SW_HIT
			a = lerpf(1.15, -0.6, k)
			_twist = lerpf(-0.45, 0.4, k) * _sw_sgn
		elif t < SW_WIND + SW_HIT + SW_FOLLOW:
			a = -0.6 - 0.1 * sin(PI * (t - SW_WIND - SW_HIT) / SW_FOLLOW)  # (the follow-through: the weight carried on, held)
			_twist = (0.4 + 0.08 * sin(PI * (t - SW_WIND - SW_HIT) / SW_FOLLOW)) * _sw_sgn
		elif t < SW_WIND + SW_HIT + SW_BACK:
			var k := smoothstep(SW_WIND + SW_HIT + SW_FOLLOW, SW_WIND + SW_HIT + SW_BACK, t)
			a = lerpf(-0.6, 0.0, k)
			_twist = lerpf(0.4, 0.0, k) * _sw_sgn
		else:
			_sw_t = -1.0
		ups[_sw_arm] = a
		ups[1 - _sw_arm] = minf(ups[1 - _sw_arm], 0.0) - 0.15 * absf(a)  # (the other pincer drawn in, low)
	for i in _arm_bones.size():
		var bi: int = _arm_bones[i]
		if bi < 0:
			continue
		var upper := i < 2
		var ang: float = float(ups[i % 2]) * (1.25 if upper else 0.7) * SLAM_SIGN
		var q := _skel.get_bone_pose_rotation(bi)
		_skel.set_bone_pose_rotation(bi, q * Quaternion(Vector3.RIGHT, -ang if upper else ang))


const SLAM_SIGN := 1.0  # (the arms' local axis: which way is up)


## The long neck sways (the bulb on it), its own slow motion over whatever the body does.
func _sway(_dt: float) -> void:
	if _skel == null or _stalk2 < 0:
		return
	var t := Time.get_ticks_msec() * 0.001
	var ax := 0.09 * sin(TAU * 0.23 * t) + 0.035 * sin(TAU * 0.53 * t + 1.3)
	var az := 0.08 * sin(TAU * 0.18 * t + 0.7) + 0.03 * sin(TAU * 0.44 * t)
	_skel.set_bone_pose_rotation(_stalk2, _stalk2_rest * Quaternion.from_euler(Vector3(ax, 0.0, az)))


func _snd(sound: String, db: float, spread: float, d: float, pitch := 1.0, falloff := 60.0) -> void:
	if not puppet and Net.online() and Net.is_host():
		Net.send_sortie_ev("alf", {"id": net_id, "snd": [sound, db, spread, pitch, falloff, sound == "alpha_chatter" and state == "hide"]})
	if d > HEAR_R or m.sfx == null:
		return
	m.sfx.play(sound, db, spread, d, pitch * pow(size, -0.3), falloff)  # (a bigger one deeper)


# --- the host's word, and a guest's puppet ---------------------------------------------------------------------------------------
func _net_state() -> Array:
	return [pos, yaw, ceiling, wall, _face, state, _cur_anim, _j_from, _j_to, _j_t, _j_dur, _j_peak, _j_coil, _j_c0, _j_c1, _j_q0, _j_q1,
		_flip_dir, _j_ceil_from, _j_ceil_to, _j_wall_from, _j_wall_to, _j_kind, _slam_t, _smash_at, _sw_t, _sw_arm, _sw_sgn, hp, dead, withdrawn]


func _net_send(dt: float) -> void:
	if puppet or not Net.online() or not Net.is_host():
		return
	_net_t -= dt
	if _net_t > 0.0:
		return
	_net_t = 1.0 / NET_HZ
	Net.send_sortie_ev("alf", {"id": net_id, "st": _net_state()})


func _net_apply(a: Array) -> void:
	if a.size() < 31:
		return
	var was_dead := dead
	var jumping: bool = String(a[5]) == "jump"
	if jumping or _net_pos == Vector3.INF:
		pos = a[0]
	_net_pos = a[0]
	yaw = a[1]
	ceiling = a[2]
	wall = a[3]
	_face = a[4]
	if state != String(a[5]):
		_t = 0.0
	state = a[5]
	_play(String(a[6]))
	_j_from = a[7]
	_j_to = a[8]
	_j_t = a[9]
	_j_dur = maxf(float(a[10]), 0.01)
	_j_peak = a[11]
	_j_coil = a[12]
	_j_c0 = a[13]
	_j_c1 = a[14]
	_j_q0 = a[15]
	_j_q1 = a[16]
	_flip_dir = a[17]
	_j_ceil_from = a[18]
	_j_ceil_to = a[19]
	_j_wall_from = a[20]
	_j_wall_to = a[21]
	_j_kind = a[22]
	_slam_t = a[23]
	_smash_at = a[24]
	_sw_t = a[25]
	_sw_arm = a[26]
	_sw_sgn = a[27]
	hp = a[28]
	if bool(a[29]) and not was_dead:
		_die()
	if bool(a[30]) and not withdrawn:
		withdrawn = true
		get_tree().create_timer(1.3).timeout.connect(queue_free)


func _puppet_tick(dt: float) -> void:
	_t += dt
	if not dead:
		if state == "jump":
			_jump(dt)
		elif _net_pos != Vector3.INF:
			pos = pos.lerp(_net_pos, clampf(dt * 14.0, 0.0, 1.0))
	if _open:
		_settle(dt)
	_animate(dt)
	_place()


## A guest: the host's word about its Alpha ("alf": made, its state, a sound, a blow on me). main_net's sortie events.
static func on_net(main, d: Dictionary) -> void:
	var a := by_id(int(d.get("id", -1)))
	if d.has("spawn"):
		if a == null:
			var sp: Array = d["spawn"]
			var al := AlphaTank.new(main, sp[0], float(sp[1]))
			al.puppet = true
			main.world_root.add_child(al)
			LogBatch.out("ALPHA puppet made on the host's word at (%.0f, %.0f, %.0f)" % [(sp[0] as Vector3).x, (sp[0] as Vector3).y, (sp[0] as Vector3).z])
		return
	if a == null or not a.puppet:
		return
	if d.has("st"):
		a._net_apply(d["st"])
	elif d.has("snd"):
		var sn: Array = d["snd"]
		if main.player != null:
			a._snd(String(sn[0]), float(sn[1]), float(sn[2]), a.pos.distance_to(main.player.pos), float(sn[3]), float(sn[4]))
		if sn.size() > 5 and bool(sn[5]) and a.net_id < 0:
			chatters += 1
	elif d.has("blow") and main.player != null and main.player.alive:
		var bl: Array = d["blow"]
		a._blow_me(int(bl[0]), bool(bl[1]))


# --- rounds ----------------------------------------------------------------------------------------------------------
## The first Alpha a round from a to b goes into: [it, "body", the point], or [].
static var traced := 0  # (tests: rounds traced against it)


static func trace_all(a: Vector3, b: Vector3) -> Array:
	traced += 1
	var best: Array = []
	var bt := INF
	for al in all:
		if not is_instance_valid(al) or al.dead or al.withdrawn:
			continue
		var c: Vector3 = al.centre()
		var d := b - a
		var l2 := d.length_squared()
		if l2 < 1e-8:
			continue
		var t := clampf((c - a).dot(d) / l2, 0.0, 1.0)
		var q := a + d * t
		if q.distance_to(c) < al.body_r and t < bt:
			bt = t
			best = [al, "body", q]
	return best


## The native tracer's hand-back spheres (weapons.gd _trn_ctx): a round through one comes back to GDScript to be traced.
static func spheres(hc: PackedVector3Array, hr: PackedFloat32Array) -> void:
	for al in all:
		if is_instance_valid(al) and not al.dead and not al.withdrawn:
			hc.append(al.centre())
			hr.append(al.body_r + 2.0)


func hit(_part: String, dmg: float, at: Vector3, dir: Vector3, mine: bool) -> void:
	if dead or dmg <= 0.0:
		return
	if puppet:  # (a guest's round into it: the host's to take)
		if mine and Game.swarm != null:
			Game.swarm.cq_send("ah", {"id": net_id, "dmg": dmg, "at": at, "dir": dir})
		if Game.gore:
			Game.gore.spurt(at, dir, 2.0)
		return
	hp -= dmg
	awake = true
	if Game.gore:
		Game.gore.spurt(at, dir, 2.0)
	if hp <= 0.0:
		_die()
		return
	# hit: away at once (it never stands and takes it)
	if mine and not hunts and state != "jump" and _evade_cd <= 0.2:
		_dodge()
	if _log:
		LogBatch.out("%s HIT %.1f, %.0f left" % [_nm(), dmg, hp])


## The host: a guest's round into it (Swarm.cq_apply's "ah").
static func guest_hit(d: Dictionary) -> bool:
	var a := by_id(int(d.get("id", -1)))
	if a == null or a.puppet:
		return false
	var at = d.get("at")
	var dir = d.get("dir")
	a.hit("body", clampf(float(d.get("dmg", 0.0)), 0.0, CUT_MAX if a._open else SLUG_HIT), at if at is Vector3 else a.centre(), dir if dir is Vector3 else Vector3.FORWARD, true)
	return true


## Gone deeper (DriftAmbush: the fight's gone on long enough): one last chatter, a leap into the dark at the cavern's far
## end, and it's gone.
func withdraw() -> void:
	if dead or withdrawn:
		return
	_snd("alpha_chatter", 4.0, 0.05, pos.distance_to(m.player.pos), 0.8, 160.0)
	var at := DriftCavern._wp(DriftCavern.back() - 10.0, 0.0, 0.0) if DriftCavern.on else pos
	if DriftCavern.on:
		at.y = _fl(at.x, at.z, at.y + 20.0)
	_leap_to(at, false, "flee", 1.2)
	withdrawn = true  # (out of the fight: no more rounds into it, nothing more from it)
	get_tree().create_timer(1.3).timeout.connect(queue_free)


var withdrawn := false


func _die() -> void:
	dead = true
	state = "dead"
	_sw_t = -1.0
	_slam_t = -1.0
	if ceiling or wall != Vector3.ZERO:
		var drop := pos + wall * (BODY_Y + 2.0)
		ceiling = false
		wall = Vector3.ZERO
		var fy := _fl(drop.x, drop.z, pos.y - 30.0)
		pos = Vector3(drop.x, fy if fy > -INF else pos.y, drop.z)
		_place()
	_play("death")
	if net_id >= 0:
		remove_from_group("sword_target")
		print("BIG BETA: %s #%d dead" % [mod_id, net_id])
	_snd("alpha_chatter", 6.0, 0.02, pos.distance_to(m.player.pos), 0.6, 140.0)
	if _log:
		LogBatch.out("%s DEAD" % _nm())


# --- A MOD'S (BetaBig, base "alpha"; the example "aberrant", the Developer 2026-12-23: "option for 'aberrants', we already did an
# alpha tank class which was bigger and looked like a grappler, include him as an example") --------------------------------------
# The same creature with its numbers changed, out in the open (_open: the ground, buildings and hills, never the cavern's rock):
#   HIDE     behind a building or a hill near you; none near: it CIRCLES you at a distance, and strikes from there
#   STRIKE   as in the cavern; you up in the air (as high as LEAP_UP): a leap through you, down on the far side
#   HUNT     (hunts 1) no hiding, no dodging: it runs at you, leaps, swipes till you're down, and comes again
# Every machine makes its own at the same place in the mission's list (net_id); a guest's is a puppet from the start.
const MOD_NUMS := {
	"hp": [50, 20000, 300],
	"cut_dmg": [0, 5000, 60],  # what a heavy cut takes; a quick one, a stab or a fist its part of that
	"size": [0.5, 4, 1],  # x the model, its hit sphere, its reach
	"strike_r": [30, 300, 95],  # m: it leaps at you from this close
	"strike_cd_min": [0.5, 60, 4.5],  # s between strikes
	"strike_cd_max": [0.5, 60, 8],
	"smash_dmg": [0, 200, 22],  # its slam into the torso; its other blows go up and down with it
	"evade_cd": [0.2, 60, 0.75],  # s between dodges
	"jump_v": [30, 250, 100],  # m/s: a hop; its dodge, leap at you and run go up and down with it
	"hunts": [0, 1, 0],  # 0 hit and run, 1 keeps coming
}
const LEAP_UP := 45.0  # m over the ground: the highest it goes for you (x its size, up to 1.5)
const PEAK_MAX := 60.0  # m: the highest it jumps to clear what's in the way
const CUT_MAX := 200.0  # the most a guest's one hit can do

var net_id := -1  # -1: the cavern's own
var mod_id := ""
var mod_name := "ALPHA TANK-CLASS"
var tint = null
var size := 1.0
var hunts := false
var wake_r := 0.0
var awake := true
var _open := false
var _k := 1.0  # its speeds against the cavern's (jump_v)
var _bk := 1.0  # its blows (smash_dmg)
var cut_dmg := 60.0
var body_r := BODY_R
var body_y := BODY_Y
var smash_r := SMASH_R
var stand_d := STAND_D
var strike_r := STRIKE_R
var strike_cd := STRIKE_CD
var smash_dmg := SMASH_DMG
var evade_cd := EVADE_CD
var jump_v := JUMP_V
var _covered := false  # the hide last picked has something between it and you
var _circ := 1.0  # the way round it circles
var _turned := 0.0  # s since it last turned back
var _peak_want := 0.0
var _no_hide := 0  # picks in a row that found nothing
var _fall_v := 0.0
var _tilt := Vector3.UP  # the ground's slope under it
var _said_low := false


static func mod_make(main, d: Dictionary, at: Vector3, face_yaw: float, id: int) -> Node3D:
	var a := AlphaTank.new(main, at, face_yaw)
	a.net_id = id
	a._open = true
	a.mod_id = String(d["id"])
	a.mod_name = String(d["name"])
	a.tint = d.get("tint")
	a.hp = float(d["hp"])
	a.size = float(d["size"])
	a.body_r = BODY_R * a.size
	a.body_y = BODY_Y * a.size
	a.smash_r = SMASH_R * maxf(a.size, 0.8)
	a.stand_d = STAND_D * a.size
	a.strike_r = float(d["strike_r"])
	a.strike_cd = Vector2(float(d["strike_cd_min"]), maxf(float(d["strike_cd_min"]), float(d["strike_cd_max"])))
	a.smash_dmg = float(d["smash_dmg"])
	a.cut_dmg = float(d["cut_dmg"])
	a._bk = a.smash_dmg / SMASH_DMG
	a.evade_cd = float(d["evade_cd"])
	a.jump_v = float(d["jump_v"])
	a._k = a.jump_v / JUMP_V
	a.hunts = float(d["hunts"]) >= 0.5
	a.wake_r = float(d.get("wake_r", 0.0))
	a.awake = a.wake_r <= 0.0
	a.puppet = Net.online() and not Net.is_host()
	a.pos.y = a._fl(at.x, at.z, at.y)
	return a


static func by_id(id: int) -> AlphaTank:
	for a in all:
		if is_instance_valid(a) and a.net_id == id:
			return a
	return null


## The nearest one alive, null none (tests: --auto=alphahunt).
static func nearest(p: Vector3) -> AlphaTank:
	var best: AlphaTank = null
	for a in all:
		if is_instance_valid(a) and not a.dead and (best == null or a.pos.distance_to(p) < best.pos.distance_to(p)):
			best = a
	return best


## Its name in the log: the cavern's plain, a mod's with its number.
func _nm() -> String:
	return "ALPHA" if net_id < 0 else "ALPHA#%d" % net_id


## The floor under it: the cavern's (floor_y), or a mod's in the open: the ground, a city's streets, a deck; over deep water
## it swims.
func _fl(x: float, z: float, near_y := INF) -> float:
	if not _open:
		return floor_y(x, z, near_y)
	var ny := near_y if near_y < 1.0e6 else pos.y
	if Terrain.interior != null:
		return Terrain.ground(Vector3(x, ny + 2.0, z))
	var g := maxf(Terrain.height(x, z), CityGrade.top(x, z))
	if Terrain.has_sea():
		g = maxf(g, Terrain.sea_level - body_y)
	if Terrain.deck != null:
		g = maxf(g, Terrain.deck.top_at(x, z, ny))
	return g


func _rf(x: float, z: float) -> float:
	return -INF if _open else roof_y(x, z)


## Nothing between a and b: the cavern's pillars, or in the open the ground and the buildings.
func _clear(a: Vector3, b: Vector3) -> bool:
	if not _open:
		return clear_line(a, b)
	var n := clampi(int(a.distance_to(b) / 7.0), 2, 40)
	for i in range(1, n):
		var q := a.lerp(b, float(i) / n)
		if q.y < Terrain.height(q.x, q.z):
			return false
	var pr = Props.roof_src
	return pr == null or pr.trace_building(a, b).is_empty()


## Out of a building p is in.
func _out(p: Vector3) -> Vector3:
	var pr = Props.roof_src
	if pr == null:
		return p
	for i in 3:
		var d: Vector3 = pr.house_push(p + Vector3.UP, body_r * 0.8)
		if d == Vector3.ZERO:
			break
		p += d
	p.y = _fl(p.x, p.z, p.y)
	return p


## It can stand here: in the map, no deep water, no cliff, no building.
func _ok(p: Vector3) -> bool:
	if not Terrain.in_bounds(p.x, p.z) or Terrain.water_depth(p.x, p.z) > body_y or Terrain.normal(p.x, p.z).y < 0.6:
		return false
	var pr = Props.roof_src
	return pr == null or pr.house_push(p + Vector3.UP, body_r * 0.8) == Vector3.ZERO


## How high over the straight line a jump must arc to clear the ground and the buildings on the way.
func _clear_peak(from: Vector3, to: Vector3) -> float:
	var pk := 0.0
	for i in range(1, 12):
		var e := i / 12.0
		var q := from.lerp(to, e)
		pk = maxf(pk, (Terrain.height(q.x, q.z) + 1.0 - q.y) / (4.0 * e * (1.0 - e)))
	var pr = Props.roof_src
	if pr != null:
		var ab := Vector2(to.x - from.x, to.z - from.z)
		for id in pr.houses_on_segment(from, to, minf(from.y, to.y) - 20.0, body_r):
			var box: AABB = pr.tree_solids[id]
			var c := box.get_center()
			var e := clampf(Vector2(c.x - from.x, c.z - from.z).dot(ab) / maxf(ab.length_squared(), 1.0), 0.12, 0.88)
			var q := from.lerp(to, e)
			if Vector2(q.x - c.x, q.z - c.z).length() < Vector2(box.size.x, box.size.z).length() * 0.5 + body_r:
				pk = maxf(pk, (box.end.y + 1.0 - q.y) / (4.0 * e * (1.0 - e)))
	return minf(pk, PEAK_MAX)


## _pick_hide in the open: behind the buildings near you, and places round about (a hill between, or behind your back).
func _pick_open(closer: bool, reach: float) -> Array:
	var me: Vector3 = _pr.pos
	var near := HIDE_MIN * maxf(size, 1.0)
	var most := maxf(near + 20.0, minf(maxf(HIDE_MAX, reach * 0.9), strike_r * 1.6))
	var dm := Vector2(me.x - pos.x, me.z - pos.z).length()
	var far := dm > maxf(HIDE_MAX, strike_r)
	var ctr := me
	if far:
		ctr = pos + Vector3(me.x - pos.x, 0, me.z - pos.z).normalized() * (HOP_MAX * 0.75)
	var cands: Array = []
	var pr = Props.roof_src
	if pr != null:
		var ids: PackedInt32Array = pr.houses_on_segment(ctr, ctr, Terrain.height(ctr.x, ctr.z) - 30.0, minf(most, 90.0))
		for i in mini(ids.size(), 12):
			var box: AABB = pr.tree_solids[ids[randi() % ids.size()]]
			var c := box.get_center()
			var aw := Vector3(c.x - me.x, 0, c.z - me.z).normalized()
			if aw == Vector3.ZERO:
				continue
			var ext := minf(box.size.x * 0.5 / maxf(absf(aw.x), 0.01), box.size.z * 0.5 / maxf(absf(aw.z), 0.01))
			cands.append(Vector3(c.x, 0, c.z) + aw * (ext + body_r + 1.5))
	for i in 18:
		var a := randf() * TAU
		var r := randf_range(near, most) * (0.5 if far else 1.0)
		cands.append(ctr + Vector3(cos(a) * r, 0, sin(a) * r))
	var want := minf(40.0 if closer else 60.0, strike_r * 0.8) * maxf(size, 1.0)
	var eye := _eye()
	var best: Array = []
	var bs := -INF
	for p: Vector3 in cands:
		p.y = _fl(p.x, p.z, pos.y)
		var hop := p.distance_to(pos)
		var dme := Vector2(p.x - me.x, p.z - me.z).length()
		if hop > reach or hop < 10.0 or dme < near or (far and dme > dm - 15.0) or (not far and dme > most) or not _ok(p):
			continue
		var c := p + Vector3.UP * body_y
		var sc := randf() * 12.0 - ((dme * 0.3) if far else absf(dme - want) * 0.4)
		var cov := not _clear(eye, c)
		if cov:
			sc += 25.0
		if _seen_at(c):
			sc -= 100.0
		for o in all:
			if o != self and is_instance_valid(o) and not o.dead and (o.pos as Vector3).distance_to(p) < (body_r + o.body_r) * 2.5:
				sc -= 60.0  # (another one there)
		if sc > bs:
			bs = sc
			best = [p, false, Vector3.ZERO]
			_covered = cov
	_no_hide = 0 if not best.is_empty() else _no_hide + 1
	if best.is_empty() and _no_hide >= 3:
		# (nowhere it can stand: over whatever it is, toward you)
		_no_hide = 0
		_covered = false
		var p := _out(pos + Vector3(me.x - pos.x, 0, me.z - pos.z).normalized().rotated(Vector3.UP, randf_range(-0.6, 0.6)) * minf(reach * 0.8, maxf(dm - near, 15.0)))
		best = [p, false, Vector3.ZERO]
	return best


## It can get at you: you're not too high over the ground.
func _can_reach() -> bool:
	return not _open or _pr.pos.y - _fl(_pr.pos.x, _pr.pos.z, _pr.pos.y) < LEAP_UP * clampf(size, 0.7, 1.5)


## The leap at you in the open. On the ground: at where you'll be. In the air: an arc through you, down beyond you. False: nowhere to land.
func _strike_open() -> bool:
	var p := _pr
	var v := STRIKE_V * _k
	var slow := maxf(1.0, 1.0 / _k)
	var d := Vector2(p.pos.x - pos.x, p.pos.z - pos.z).length()
	var up := p.pos.y - _fl(p.pos.x, p.pos.z, p.pos.y)
	_peak_want = 0.0
	if up < 5.0 * maxf(size, 1.0):
		var dur := clampf(d / v, 0.35, 1.1 * slow)
		var at := p.pos + Vector3(p.vel.x, 0, p.vel.z) * dur
		at = _out(at - Vector3(at.x - pos.x, 0, at.z - pos.z).limit_length(stand_d * 0.8))  # (down in front of you, not on you)
		at.y = _fl(at.x, at.z, p.pos.y)
		_leap_to(at, false, "strike", dur)
		return true
	for f: float in [2.0, 1.6, 1.3]:
		var e := 1.0 / f
		var s := 1.0 - pow(1.0 - e, 1.0 / SNAP)
		var dur := clampf(d * f / v, 0.6, 1.8 * slow)
		var hit_at := p.pos + p.vel * (COIL_T + s * dur)
		var to := pos + Vector3(hit_at.x - pos.x, 0, hit_at.z - pos.z) * f
		to.y = _fl(to.x, to.z, p.pos.y)
		if not _ok(to):
			continue
		_peak_want = maxf((hit_at.y + 7.0 - body_y - lerpf(pos.y, to.y, e)) / (4.0 * e * (1.0 - e)), 0.0)
		_leap_to(to, false, "strike", dur)
		return true
	return false


## No cover near: round you at a distance, turning back at what it can't cross, till its strike's ready.
func _circle(dt: float) -> void:
	var p := _pr
	var to := Vector3(p.pos.x - pos.x, 0, p.pos.z - pos.z)
	var d := maxf(to.length(), 0.1)
	to /= d
	_strike_cd = minf(_strike_cd, strike_cd.y)
	var aimed := _aimed_at()
	if aimed and _evade_cd <= 0.0:
		_dodge()
		return
	if _strike_cd <= (-1.0 if aimed else 0.0) and d < strike_r and p.alive and _can_reach():
		_strike()
		return
	_chatter -= dt
	if _chatter <= 0.0:
		_chatter = randf_range(CHATTER_T.x, CHATTER_T.y)
		_snd("alpha_chatter", 2.0, 0.08, d, randf_range(0.85, 1.1), 140.0)
	var want := clampf(strike_r * 0.75, HIDE_MIN * maxf(size, 1.0), 120.0)
	var dir := (to.cross(Vector3.UP) * _circ + to * clampf((d - want) / 30.0, -1.0, 2.0)).normalized()
	_turned += dt
	if not _step(dir, CRAWL_V * _k, dt):
		_circ = -_circ
		if _turned < 1.0:  # (shut in both ways: over it)
			var h := _pick_open(true, HOP_MAX)
			if not h.is_empty():
				_leap_to(h[0], false, "hop")
		_turned = 0.0
		return
	if _t > 4.0:
		var h := _pick_open(true, HOP_MAX)
		if _covered and not h.is_empty():
			_move_to(h[0], false, "hop")
		else:
			_t = 0.0


## HUNT: straight at you. What it can't run over it goes round, or jumps.
func _hunt(dt: float) -> void:
	var p := _pr
	var to := Vector3(p.pos.x - pos.x, 0, p.pos.z - pos.z)
	var d := to.length()
	if not p.alive or d < 0.1:
		_play("idle")
		return
	to /= d
	_chatter -= dt
	if _chatter <= 0.0:
		_chatter = randf_range(CHATTER_T.x, CHATTER_T.y)
		_snd("alpha_chatter", 2.0, 0.08, d, randf_range(0.85, 1.1), 140.0)
	if _strike_cd <= 0.0 and d < strike_r and _can_reach():
		if d < smash_r and p.grounded and not p.downed:
			_strike_cd = randf_range(strike_cd.x, strike_cd.y)
			_maul_n = randi_range(2, 3)
			_sw_next = 0.0
			_play("idle")
			_go("maul")
		else:
			_strike()
		return
	if d < stand_d * 1.3:
		_play("idle")
		yaw = lerp_angle(yaw, atan2(-to.x, -to.z), clampf(dt * 6.0, 0.0, 1.0))
		return
	for a: float in [0.0, 0.5, -0.5, 1.0, -1.0]:
		if _step(to.rotated(Vector3.UP, a * _circ), CRAWL_V * _k, dt):
			return
	for l: float in [30.0, 45.0, 60.0, 75.0]:
		var q := pos + to * l
		q.y = _fl(q.x, q.z, pos.y)
		if l < d and _ok(q):
			_leap_to(q, false, "hop")
			return
	_leap_to(_out(pos + to * minf(d, 60.0)), false, "hop")


## One step's run along the ground; false (not taken) when it can't go that way.
func _step(dir: Vector3, v: float, dt: float) -> bool:
	if not _ok(pos + dir * (body_r + maxf(v * dt, 2.0))):
		return false
	pos += dir * v * dt
	pos.y = _fl(pos.x, pos.z, pos.y)
	yaw = lerp_angle(yaw, atan2(-dir.x, -dir.z), clampf(dt * 10.0, 0.0, 1.0))
	_play("run")
	if _t >= _scr_next or _scr_next > _t + 3.0:
		_scr_next = _t + randf_range(1.8, 2.4)
		_snd("alpha_scrabble", -4.0, 0.12, pos.distance_to(m.player.pos), randf_range(0.92, 1.12), 110.0)
	return true


## Every tick in the open: never in a building or under the ground, two never in one place; dead, it falls.
func _settle(dt: float) -> void:
	if dead:
		var g := _fl(pos.x, pos.z, pos.y)
		_fall_v = _fall_v + 22.0 * dt if pos.y > g else 0.0
		pos.y = maxf(pos.y - _fall_v * dt, g)
	elif state != "jump" and not puppet:
		for o in all:
			if o != self and is_instance_valid(o) and not o.dead and o.state != "jump":
				var ap: Vector3 = pos - o.pos
				ap.y = 0.0
				var gap: float = (body_r + o.body_r) - ap.length()
				if gap > 0.0:
					pos += (ap.normalized() if ap.length() > 0.1 else Vector3.RIGHT) * minf(gap, dt * 20.0)
		pos = _out(pos)
	_tilt = _tilt.lerp(Terrain.normal(pos.x, pos.z) if state != "jump" else Vector3.UP, clampf(dt * 8.0, 0.0, 1.0)).normalized()
	if _log and not _said_low and pos.y < Terrain.height(pos.x, pos.z) - 0.5:
		_said_low = true
		LogBatch.out("%s UNDER THE GROUND (%s) at (%.0f, %.1f, %.0f)" % [_nm(), state, pos.x, pos.y, pos.z])


## Its colour on copies of its own materials (another one's stay as they are).
func _paint(c: Color) -> void:
	for mi: MeshInstance3D in _model.find_children("*", "MeshInstance3D", true, false):
		if mi.name == "alpha_glass":
			continue
		for i in mi.mesh.get_surface_count():
			var mt := mi.get_active_material(i)
			if mt is BaseMaterial3D:
				var own := mt.duplicate() as BaseMaterial3D
				own.albedo_color = Color(own.albedo_color.r * c.r, own.albedo_color.g * c.g, own.albedo_color.b * c.b, own.albedo_color.a)
				mi.set_surface_override_material(i, own)


## A burst near a mod's one (Swarm.splash_hit, the host's). The cavern's takes none, as before.
static func splash_all(at: Vector3, radius: float, dmg: float) -> void:
	for a in all.duplicate():
		if is_instance_valid(a) and a._open and not a.puppet and not a.dead:
			var g := maxf(at.distance_to(a.centre()) - a.body_r, 0.0)
			if g < radius:
				a.hit("body", dmg * (1.0 - 0.6 * g / maxf(radius, 0.1)), at, (a.centre() - at).normalized(), false)


# (a mod's: blades, knives and fists find it in the "sword_target" group)
func sword_test(b: PackedVector3Array, _a: PackedVector3Array) -> Dictionary:
	if dead or withdrawn:
		return {}
	var c := centre()
	for i in b.size() - 1:
		var q := Geometry3D.get_closest_point_to_segment(c, b[i], b[i + 1])
		if q.distance_to(c) < body_r + 0.5:
			return {"part": "body", "at": q}
	return {}


func sword_hit(h: Dictionary, way: Vector3, dmg: float, _by, _what := "cut") -> String:
	hit("body", dmg / SwordCqb.SLASH_DMG * cut_dmg, h["at"], way.normalized(), true)
	return "%s %s" % [mod_name, "DOWN" if dead else "HIT"]
