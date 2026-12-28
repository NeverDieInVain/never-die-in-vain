class_name A6Aim
extends SkeletonModifier3D
## The A-6 Intruder's torso twist (the Developer 2026-11-04: AI only, "a slow waddler"): after the walk / idle
## animation, the chest bone (and the arms and the shoulder pods on it) turned by `yaw` and pitched by `pitch` about
## the chest joint, so its guns lay on what it's shooting. Allies drives it (Unit.turret, Unit.gun: scripts/allies.gd).
##
## Its mounts, each laid on its own guns' target on top of the animation and the twist, by at most its own limit (the
## plates are cut from one fused mesh: further and the joint opens), eased in and out over EASE s and swung over to a
## new target rather than snapped:
##  - the arms (the Developer 2026-11-07: "his arms need to be vaguely pointed to what hes firing at because of the
##    wrist mounted gun"): each upper arm swung at the shoulder (`arm_at`), the gun axis the forearm's, ARM_MAX;
##  - the pods (the Developer 2026-11-07: "do his pintles have a little bit of free movement of their own too", "they
##    have their own little pylons the big cannons are sat on so they can be the part that moves"): each pod on its
##    pylon swung at the pylon's foot (`pod_at`), POD_MAX (tools/blender/a6_wadatsumi.py: bones "pod.R" / "pod.L").
## Each mount's muzzles (skeleton space, rest pose) ride its bones: `muzzles_now` / `pod_now` are where they are this
## frame (in `space`'s frame), so the rounds leave the barrels as drawn; bore() / pod_bore() each barrel's axis.

const ARM_MAX := deg_to_rad(25.0)
const POD_MAX := deg_to_rad(12.0)
const EASE := 0.5
const SWING := 5.0  # (1/s: how fast a mount comes over to a new target)


## One mount: a bone swung per side (L, R), the bone whose frame carries the guns, their axis, its limit.
class Mount extends RefCounted:
	var max_a := 0.0
	var at := Vector3.INF  # its target (`space`'s frame); INF: none, eased back to the animation
	var muzzles := PackedVector3Array()  # at rest (skeleton space)
	var now := PackedVector3Array()  # this frame's (`space`'s frame); empty until the first pass
	var guns := PackedVector3Array()  # each side's gun axis this frame (`space`'s frame: L, R)
	var turn := PackedInt32Array()  # the bone swung, per side
	var ref := PackedInt32Array()  # the bone the guns ride, per side
	var gun := PackedVector3Array()  # the guns' axis in each ref bone's frame
	var mz_side := PackedInt32Array()
	var mz_loc := PackedVector3Array()
	var w := 0.0
	var last := Vector3.INF

	func setup(sk: Skeleton3D, turn_name: String, ref_name: String) -> void:
		for s in ["L", "R"]:
			var tb := sk.find_bone(turn_name + "." + s)
			var rb := sk.find_bone(ref_name + "." + s)
			if tb < 0 or rb < 0:
				turn.clear()
				return
			turn.append(tb)
			ref.append(rb)
			gun.append((sk.get_bone_global_rest(rb).basis.inverse() * Vector3(0, 0, 1)).normalized())  # (the model faces +z)
		for p in muzzles:
			var r0 := sk.get_bone_global_rest(ref[0]).origin
			var r1 := sk.get_bone_global_rest(ref[1]).origin
			var side := 0 if signf(p.x) == signf(r0.x) else 1
			if signf(r0.x) == signf(r1.x):
				side = 0 if p.distance_to(r0) < p.distance_to(r1) else 1
			mz_side.append(side)
			mz_loc.append(sk.get_bone_global_rest(ref[side]).affine_inverse() * p)

	func lay(sk: Skeleton3D, sx: Transform3D, delta: float) -> void:
		if turn.is_empty():
			return
		var aiming := at != Vector3.INF and at.is_finite()
		w = move_toward(w, 1.0 if aiming else 0.0, delta / EASE)
		if aiming:
			last = at if last == Vector3.INF or w <= 0.0 else last.lerp(at, 1.0 - exp(-delta * SWING))
		if w > 0.0 and last != Vector3.INF:
			var t := sx.affine_inverse() * last
			for s in 2:
				var tg := sk.get_bone_global_pose(turn[s])
				var cur := (sk.get_bone_global_pose(ref[s]).basis * gun[s]).normalized()
				var want := (t - tg.origin).normalized()
				var ax := cur.cross(want)
				if ax.length_squared() < 1e-8:
					continue
				var ang := minf(cur.angle_to(want), max_a) * smoothstep(0.0, 1.0, w)
				tg.basis = Basis(ax.normalized(), ang) * tg.basis
				sk.set_bone_global_pose(turn[s], tg)
		guns.resize(2)
		for s in 2:
			guns[s] = (sx.basis * (sk.get_bone_global_pose(ref[s]).basis * gun[s])).normalized()
		if not muzzles.is_empty():
			now.resize(mz_loc.size())
			for i in mz_loc.size():
				now[i] = sx * (sk.get_bone_global_pose(ref[mz_side[i]]) * mz_loc[i])

	func bore(i: int) -> Vector3:
		if i < 0 or i >= mz_side.size() or guns.size() < 2:
			return Vector3.ZERO
		return guns[mz_side[i]]


var yaw := 0.0
var pitch := 0.0
var space: Node3D  # the frame the targets and muzzles are in (Allies: world, not the shifted render origin); null: global
var arm := Mount.new()
var pod := Mount.new()
var _bone := -2

# (the arms' mount under the names Allies first used)
var arm_at: Vector3:
	get: return arm.at
	set(v): arm.at = v
var muzzles: PackedVector3Array:
	get: return arm.muzzles
	set(v): arm.muzzles = v
var muzzles_now: PackedVector3Array:
	get: return arm.now
var guns_now: PackedVector3Array:
	get: return arm.guns
var pod_at: Vector3:
	get: return pod.at
	set(v): pod.at = v
var pod_muzzles: PackedVector3Array:
	get: return pod.muzzles
	set(v): pod.muzzles = v
var pod_now: PackedVector3Array:
	get: return pod.now


func _init() -> void:
	arm.max_a = ARM_MAX
	pod.max_a = POD_MAX


func _setup(sk: Skeleton3D) -> void:
	_bone = sk.find_bone("chest")
	arm.setup(sk, "upperarm", "forearm")
	pod.setup(sk, "pod", "pod")


func _process_modification_with_delta(delta: float) -> void:
	var sk := get_skeleton()
	if sk == null:
		return
	if _bone == -2:
		_setup(sk)
	if _bone >= 0 and (yaw != 0.0 or pitch != 0.0):
		var g := sk.get_bone_global_pose(_bone)
		g.basis = Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, -pitch) * g.basis  # (the model faces +z: up is -x turn)
		sk.set_bone_global_pose(_bone, g)
	var sx := _to_space(sk)
	pod.lay(sk, sx, delta)  # (both ride the chest; neither moves the other)
	arm.lay(sk, sx, delta)


## Muzzle i's barrel axis this frame (`space`'s frame), or ZERO before the first pass: the wrists', the pods'.
func bore(i: int) -> Vector3:
	return arm.bore(i)


func pod_bore(i: int) -> Vector3:
	return pod.bore(i)


## The skeleton in `space`'s frame (the world the game's positions are in) or, with none, the scene's.
func _to_space(sk: Skeleton3D) -> Transform3D:
	if space != null and is_instance_valid(space):
		return space.global_transform.affine_inverse() * sk.global_transform
	return sk.global_transform
