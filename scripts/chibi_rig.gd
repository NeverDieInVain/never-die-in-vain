class_name ChibiRig
extends Node3D
## THE CHIBI ON A QUATERNIUS SKELETON (the Developer 2026-10-28: "rig this up with a skeleton and apply the basic
## Quaternius animations: walking, running, sitting"). The pack's own skeleton (assets/quaternius/ual/UAL1_Standard.glb,
## 65 bones) plays its clips, unseen, inside the chibi; every frame the chibi's joints follow it:
##   - each limb (upper arm, forearm, thigh, shin) is AIMED along its bone (the bone's start to the next joint), so the
##     pack's T-pose rest and longer limbs don't matter, only the directions: the chibi's own proportions are kept;
##   - the pelvis, the chest and the head take the bones' rotations from rest (as world rotations);
##   - the hips' height follows the pelvis, scaled to the chibi's hip height (the bob, the drop into a seat).
## The pack faces +Z, the chibi -Z: everything is turned half round Y on the way. Chibi.move / sitting pick the clip:
## Idle, Walk, Jog_Fwd (running), Sitting_Idle, crossfaded. (Chibi look "anim_rig": true; the hand-made poses for the
## old uses (terminal, dance, drill...) stay on the procedural chibi.)

const LIB := "res://assets/quaternius/ual/UAL1_Standard.glb"
const FADE := 0.25
const IDLE_LEGS := 0.9  # (0.65 left her knees bent, the hips behind the feet: still a stoop, 2026-10-28)
# (the Developer 2026-10-28: "the default pose results in a lot of stooping and hunching over"): the pack's clips all
# carry a standing lean (measured, averaged over each clip: pelvis ~5 deg back, chest ~15 deg forward, head ~12 deg
# down, much the same in Idle, Walk, Jog_Fwd and Sitting_Idle), natural on an adult, a hunch under the chibi's big head.
# Taken off as fixed counter-pitches (deg, + = back), so the clips' own motion (sway, bob, swing) stays.
const UPRIGHT_PELVIS := -5.0
const UPRIGHT_CHEST := 18.0  # (15 still read slightly stooped standing, 2026-10-28)
const UPRIGHT_HEAD := 12.0
# (the Developer 2026-10-28: "straighten the jog a bit too"): Jog_Fwd leans further on top of that (measured on the
# chibi: chest ~28 deg, hips ~11 deg, head ~9 deg forward); these extra counter-pitches, faded in with the jog, leave
# it a runner's lean of ~12 deg at the chest.
const JOG_PELVIS := 6.0
const JOG_CHEST := 16.0
const JOG_HEAD := 8.0
# (the Developer 2026-10-28: the standing idle "looks like the avatar is panting or hyperventilating"): the pack's Idle
# breathes fast and deep for a chibi; it plays at IDLE_SPEED and its chest / head / pelvis motion is calmed IDLE_CALM of
# the way towards the clip's average pose (its breathing halved), faded in with the idle.
# (the Developer 2026-10-28: "when she sprints the arms clip through the hair"): the jog pumps the upper arms back and up
# to head height (an adult's swing; the chibi's arms are short and her hair hangs at her shoulders) and flares them out
# from behind: the upper arm pulled JOG_ARMS of the way back towards hanging, faded in with the jog (the forearm keeps
# its own bend)
const JOG_ARMS := 0.45
# (the Developer 2026-10-30: "check shirt and skin clipping through when sat on couch"): Sitting_Idle hangs the arms
# straight down at the sides, an adult's hands on the seat beside the hips; the chibi's hips (the cargo trousers) are
# wider than her shoulders, so the hands sank into them. Seated, the upper arm is splayed out SIT_ARMS (x, in the
# direction's units), faded in with the sit, so the hands rest on the seat beside her.
const SIT_ARMS := 0.38
# (the Developer 2026-10-29: "is the front on stance still slightly leaning, to her right side"): the pack's Idle shifts
# its weight onto one leg; on the chibi, averaged over the clip, the chest rolls ~4.1 deg and the head ~3.3 deg to her
# right, the pelvis ~1.2 deg the other way. Rolled back level while she stands (faded in with the idle; the walk's sway
# stays). Degrees about the chibi's Z, + = towards her left.
const IDLE_ROLL_PELVIS := -1.15
const IDLE_ROLL_CHEST := 4.13
const IDLE_ROLL_HEAD := 3.35
const IDLE_SPEED := 0.45
const IDLE_CALM := 0.8
## The Universal Animation Library 2 (same skeleton; the Developer 2026-10-30: "port them over category at a time"):
## its clips added to the player as "ual2/<name>", loaded once and only when one of them is asked for (20 MB)
const LIB2 := "res://assets/quaternius/ual2/UAL2.glb"
static var _lib2: AnimationLibrary = null
## THE MEN'S RUN (the Developer 2026-11-02: "the male run is too mincing, its ok for females but not males"): Jog_Fwd's
## legs and torso with the arms re-keyed in Blender (tools/blender/run_m.py: a runner's pump, elbows bent, forearms in
## line with the run), played as "m/Run_M" by male bodies instead of Jog_Fwd. Authored as the arms should look, so the
## jog's JOG_ARMS pull towards hanging is left off it (the lean corrections still apply).
const LIB_M := "res://assets/chibi_anim/run_m.glb"
const RUN_M := "m/Run_M"
static var _lib_m: AnimationLibrary = null
var _run := "Jog_Fwd"  # the run this body plays
var _run_tried := false

## A clip played instead of the state's (Idle / Walk / Jog_Fwd / Sitting_Idle): a UAL1 name, or "ual2/<name>";
## "" back to the state's. Set with play_clip().
var clip := ""
## Smoking over the clip (ChibiSmoke: the right arm, the cigarette sprite, the smoke); set with set_smoke().
var smoke: ChibiSmoke = null

var sk: Skeleton3D
var ap: AnimationPlayer
var _src: Node3D
var _cur := ""
var _b := {}          # name -> bone index
var _hip_rest := 0.917
var _sit_py := 0.45
var _idle_w := 0.0  # how much the idle's leg easing applies (fades with the crossfade)
var _jog_w := 0.0   # how much the jog's extra straightening applies (likewise)
var _sit_w := 0.0  # (the sit, faded in: SIT_ARMS)
var _frames := 0    # (the first frames: the skeleton not posed by its clip yet, the averages not started)
var _avg := {}      # bone -> its pose rotation, slowly averaged (the idle's calming); "py": the pelvis height likewise
var _flip := Basis(Vector3.UP, PI)  # the pack's +Z front to the chibi's -Z


func _init() -> void:
	_src = (load(LIB) as PackedScene).instantiate()
	add_child(_src)
	for mi in _src.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).visible = false  # (only its skeleton is wanted)
	sk = _src.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	ap = _src.find_child("AnimationPlayer", true, false) as AnimationPlayer
	for n in ["pelvis", "spine_03", "Head", "upperarm_l", "lowerarm_l", "hand_l", "upperarm_r", "lowerarm_r", "hand_r",
			"thigh_l", "calf_l", "foot_l", "thigh_r", "calf_r", "foot_r"]:
		_b[n] = sk.find_bone(n)
	_hip_rest = sk.get_bone_global_rest(_b["pelvis"]).origin.y
	# the seated pelvis height (Sitting_Idle's pelvis track, first key): a room seats the chibi by it (seat_drop)
	var sa := ap.get_animation("Sitting_Idle")
	if sa:
		var t := sa.find_track(NodePath("Armature/Skeleton3D:pelvis"), Animation.TYPE_POSITION_3D)
		if t >= 0:
			_sit_py = (sa.track_get_key_value(t, 0) as Vector3).y
	for n in ["Idle", "Walk", "Jog_Fwd", "Sitting_Idle"]:
		var a := ap.get_animation(n)
		if a:
			a.loop_mode = Animation.LOOP_LINEAR
	_play("Idle")


## The chibi's hip height (its own units) when this rig sits it down.
func sit_hip(c: Chibi) -> float:
	return c._hip_y * _sit_py / _hip_rest


func _play(n: String) -> void:
	if n == _cur:
		return
	_cur = n
	# (the blend runs at the player's speed: the idle's slow speed would stretch it, the run's lean lingering, so it's
	# given in the clip's own time)
	var sp := IDLE_SPEED if n == "Idle" else 1.0
	ap.speed_scale = sp
	ap.play(n, FADE * sp)


## Plays any clip of the two libraries ("Interact", "ual2/Idle_FoldArms"), looped or once; "" back to the state's.
func play_clip(n: String, loop := true) -> void:
	if n.begins_with("ual2/") and not ap.has_animation_library("ual2"):
		if _lib2 == null:
			var src: Node = (load(LIB2) as PackedScene).instantiate()
			var p2 := src.find_child("AnimationPlayer", true, false) as AnimationPlayer
			_lib2 = p2.get_animation_library("")
			src.free()
		ap.add_animation_library("ual2", _lib2)
	if n != "" and ap.has_animation(n):
		ap.get_animation(n).loop_mode = Animation.LOOP_LINEAR if loop else Animation.LOOP_NONE
	clip = n if n == "" or ap.has_animation(n) else ""


## "cig" / "cigar": smoking over whatever clip plays (st "lit", or "mouth": an unlit one between the lips, ChibiSmoke's
## stages); "" stops. smoke_finished when one is smoked down.
signal smoke_finished
func set_smoke(k: String, st := "lit", col := Color.WHITE, _item := "") -> void:  # (_item: the VEND name, Set4Hold's)
	if k == "":
		if smoke:
			smoke.queue_free()
			smoke = null
		return
	if smoke == null:
		smoke = ChibiSmoke.new()
		add_child(smoke)
		smoke.finished.connect(func():
			set_smoke("")
			smoke_finished.emit())
	smoke.setup(k, st, col)  # ("can" / "packet": a drink or a snack held the same way, col its colour)


## The men's run added to the player (loaded once, the first time a man runs); stays Jog_Fwd if it's missing.
func _use_run_m() -> void:
	if not ap.has_animation_library("m"):
		if _lib_m == null and ResourceLoader.exists(LIB_M):
			var src: Node = (load(LIB_M) as PackedScene).instantiate()
			var p := src.find_child("AnimationPlayer", true, false) as AnimationPlayer
			if p and p.has_animation_library(""):
				# (exported skeleton only: its tracks address "Skeleton3D:<bone>", the pack's "Armature/Skeleton3D:<bone>")
				_lib_m = p.get_animation_library("").duplicate(true)
				for n in _lib_m.get_animation_list():
					var a := _lib_m.get_animation(n)
					for i in a.get_track_count():
						var tp := String(a.track_get_path(i))
						if tp.begins_with("Skeleton3D:"):
							a.track_set_path(i, NodePath("Armature/" + tp))
			src.free()
		if _lib_m == null:
			return
		ap.add_animation_library("m", _lib_m)
	if ap.has_animation(RUN_M):
		ap.get_animation(RUN_M).loop_mode = Animation.LOOP_LINEAR
		_run = RUN_M


## The clip for the chibi's state, then the chibi's joints set from the skeleton's pose.
func drive(c: Chibi) -> void:
	var m := clampf(c.move, 0.0, 1.0)
	if clip != "":
		_play(clip)
	elif c.sitting:
		_play("Sitting_Idle")
	elif m > 0.75:
		if c._male and not _run_tried:
			_run_tried = true
			_use_run_m()
		_play(_run)
	elif m > 0.05:
		_play("Walk")
	else:
		_play("Idle")
	_idle_w = move_toward(_idle_w, 1.0 if _cur == "Idle" else 0.0, get_process_delta_time() / FADE)
	_frames += 1
	_jog_w = move_toward(_jog_w, 1.0 if _cur == "Jog_Fwd" or _cur == RUN_M else 0.0, get_process_delta_time() / FADE)
	_sit_w = move_toward(_sit_w, 1.0 if _cur == "Sitting_Idle" else 0.0, get_process_delta_time() / FADE)
	_apply(c)
	if smoke:
		smoke.place(c)


func _gpose(n: String) -> Transform3D:
	return sk.get_bone_global_pose(_b[n])


## A bone's pose rotation from its rest, as a rotation in the chibi's frame.
func _delta(n: String) -> Basis:
	var d := _gpose(n).basis.orthonormalized() * sk.get_bone_global_rest(_b[n]).basis.orthonormalized().inverse()
	return _flip * d * _flip.inverse()


## The direction from bone a to the joint b, in the chibi's frame.
func _dir(a: String, b: String) -> Vector3:
	return (_flip * (_gpose(b).origin - _gpose(a).origin)).normalized()


## The idle's calming: the bone's rotation pulled IDLE_CALM (x the idle's weight) of the way to its slow average
## (a low-pass over ~4 s, so the breathing shrinks and the stance stays).
func _calm(n: String, d: Basis) -> Basis:
	var q := d.get_rotation_quaternion()
	var a: Quaternion = _avg.get(n, q) if _idle_w > 0.99 and _frames > 3 else q  # (the average starts once the idle is fully in: from a sprint it held the run's lean for seconds)
	a = a.slerp(q, minf(1.0, get_process_delta_time() * 0.25))
	_avg[n] = a
	return Basis(q.slerp(a, IDLE_CALM * _idle_w))


func _calm_f(n: String, v: float) -> float:
	var a: float = _avg.get(n, v) if _idle_w > 0.99 and _frames > 3 else v
	a = lerpf(a, v, minf(1.0, get_process_delta_time() * 0.25))
	_avg[n] = a
	return lerpf(v, a, IDLE_CALM * _idle_w)


## The arm's swing behind her capped (her hair hangs there, a flat sprite: anything behind the body draws over it): a
## direction no further back than z_max, and while behind, never pointing upwards (the forearm's fist up at the hair).
static func _back_cap(d: Vector3, z_max: float) -> Vector3:
	if d.z > 0.0:
		d.z = minf(d.z, z_max)
		d.y = minf(d.y, -0.35)
	return d.normalized()


## A pitch about the chibi's side axis (deg, + = leaning back), for the UPRIGHT_* corrections.
## A roll of deg about Z (the idle's sideways lean taken off).
static func _level(deg: float) -> Basis:
	return Basis(Vector3(0, 0, 1), deg_to_rad(deg))


static func _upright(deg: float) -> Basis:
	return Basis(Vector3.RIGHT, deg_to_rad(deg))


## A node's local basis that gives it the world (chibi-frame) basis g under a parent whose world basis is pg.
static func _local(pg: Basis, g: Basis) -> Basis:
	return pg.inverse() * g


## The rotation that turns the chibi limb's rest direction (hanging down, -Y) to d, keeping the limb's own
## forward as near the chibi's forward as it can (no spin round its length).
static func _aim(d: Vector3) -> Basis:
	return Basis(Quaternion(Vector3.DOWN, d))


func _apply(c: Chibi) -> void:
	if c.hips == null:
		return
	c.body.rotation = Vector3.ZERO
	c.body.position = Vector3.ZERO
	# the hips: the pelvis's rotation, its height scaled to the chibi's own (the bob; seated: the drop)
	var hip_d := _level(IDLE_ROLL_PELVIS * _idle_w) * _upright(UPRIGHT_PELVIS + JOG_PELVIS * _jog_w) * _calm("pelvis", _delta("pelvis"))
	var py := _calm_f("py", _gpose("pelvis").origin.y)
	c.hips.position = Vector3(0, c._hip_y * py / _hip_rest, 0)
	c.hips.basis = hip_d
	var g_hips := hip_d
	# the chest: the upper spine's rotation (the chibi's torso is one piece)
	var g_torso := _level(IDLE_ROLL_CHEST * _idle_w) * _upright(UPRIGHT_CHEST + JOG_CHEST * _jog_w) * _calm("spine_03", _delta("spine_03"))
	c.torso.basis = _local(g_hips, g_torso)
	var g_head := _level(IDLE_ROLL_HEAD * _idle_w) * _upright(UPRIGHT_HEAD + JOG_HEAD * _jog_w) * _calm("Head", _delta("Head"))
	c.head.basis = _local(g_torso, g_head).orthonormalized().scaled(c.head.scale)
	# the limbs, aimed
	for s in ["l", "r"]:
		var arm: Node3D = c.arm_l if s == "l" else c.arm_r
		var elb: Node3D = c.elbow_l if s == "l" else c.elbow_r
		var thigh: Node3D = c.thigh_l if s == "l" else c.thigh_r
		var knee: Node3D = c.knee_l if s == "l" else c.knee_r
		var ua := _dir("upperarm_" + s, "lowerarm_" + s).lerp(Vector3.DOWN, (0.0 if _run == RUN_M else JOG_ARMS) * _jog_w).normalized()
		ua.x += signf(arm.position.x) * SIT_ARMS * _sit_w  # (seated: out past the hips)
		var g_up := _aim(_back_cap(ua.normalized(), 0.3))
		arm.basis = _local(g_torso, g_up)
		var g_fo := _aim(_back_cap(_dir("lowerarm_" + s, "hand_" + s), 0.45))
		elb.basis = _local(g_up, g_fo)
		# (the pack's Idle stands wide, knees out: bowlegged on the chibi; eased IDLE_LEGS of the way back to straight
		# down while idling, as KagariWalk does)
		var calm := IDLE_LEGS * _idle_w
		var g_th := _aim(_dir("thigh_" + s, "calf_" + s).lerp(Vector3.DOWN, calm).normalized())
		thigh.basis = _local(g_hips, g_th)
		var g_sh := _aim(_dir("calf_" + s, "foot_" + s).lerp(Vector3.DOWN, calm).normalized())
		knee.basis = _local(g_th, g_sh)
	if smoke:  # (the right arm to the mouth and back, over the clip's)
		smoke.drive(c, g_torso)
	# (the Developer 2026-10-28: "feet are clipping into the floor slightly": the pack's pelvis drops as its knees
	# bend, but the chibi's eased, straighter legs don't take up that drop: the hips raised until the lowest point
	# of either boot's sole (heel to toe) is back on the floor; standing and moving, not seated)
	if not c.sitting:
		_ground(c)


## The hips lifted so no boot sole is below the floor (y 0 of the chibi): the boots' own lowest vertices (gathered
## once, in each knee's space) carried through the leg's current joints.
var _soles := {}  # knee node -> PackedVector3Array (its mesh's vertices near the bottom of the boot)


func _ground(c: Chibi) -> void:
	var low := 0.0
	for s in ["l", "r"]:
		var thigh: Node3D = c.thigh_l if s == "l" else c.thigh_r
		var knee: Node3D = c.knee_l if s == "l" else c.knee_r
		if not _soles.has(knee):
			_soles[knee] = _sole_points(knee)
		var xf := Transform3D(c.hips.basis, c.hips.position) * Transform3D(thigh.basis, thigh.position) 			* Transform3D(knee.basis, knee.position)
		for v in _soles[knee]:
			low = minf(low, (xf * v).y)
	c.hips.position.y -= low


static func _sole_points(knee: Node3D) -> PackedVector3Array:
	var pts := PackedVector3Array()
	var bottom := 0.0
	var all := PackedVector3Array()
	for mi in knee.find_children("*", "MeshInstance3D", true, false):
		var xf: Transform3D = knee.global_transform.affine_inverse() * (mi as MeshInstance3D).global_transform
		var m: Mesh = (mi as MeshInstance3D).mesh
		for sfc in m.get_surface_count():
			for v in m.surface_get_arrays(sfc)[Mesh.ARRAY_VERTEX]:
				var p: Vector3 = xf * v
				all.append(p)
				bottom = minf(bottom, p.y)
	for p in all:
		if p.y < bottom + 0.03:  # (the sole and the boot's lowest 3 cm: heel, toe, the edge between)
			pts.append(p)
	return pts
