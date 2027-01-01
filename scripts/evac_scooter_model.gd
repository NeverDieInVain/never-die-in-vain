extends Node3D
## W.E.E.V. The axles face X, nose -Z. The whole assembly rolls about the
## rider's centre of mass, but a tailwhip swings only the deck and rear wheel.

enum Trick { NONE, BACK, FRONT, LEFT, RIGHT, WHIP }
const DECK := 0.195
const STEM := Vector3(0, 0, -0.43)
const TYRE := 0.155
const AXLE := 0.555
const CENTRE := Vector3(0, 0.88, 0)
var kind := 0
var rig := Node3D.new()
var deck := Node3D.new()
var fork := Node3D.new()
var wheels: Array[Node3D] = []
var rider: Node3D
var lamp: StandardMaterial3D
var _sk: Skeleton3D
var _grip := Vector3(0.214, 1.29, -0.36)
var _lean := 0.0
var _pitch := 0.0
var _spring := 0.0
var _was_air := false
var _skid_v := Vector3.ZERO
var _skid_t := 0.0


func build(look: Dictionary) -> void:
	name = "WEEV"
	set_physics_process(false)
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(rig)
	rig.add_child(deck)
	rig.add_child(fork)
	deck.position = STEM
	fork.position = STEM
	var rubber := _paint("141619")
	var steel := _paint("788076", 0.58)
	var black := _paint("282e29", 0.36)
	var olive := _paint("60663e", 0.15)
	var dark := _paint("393f2b", 0.16)
	var ochre := _paint("c29b46")
	var stop := _paint("b91c0b", 0.0, 1.45)
	lamp = _paint("ffeac4", 0.0, 1.0)
	# Narrow hub motors, twin swing arms and folded sheet guards.
	for s: float in [-1.0, 1.0]:
		var front := s < 0
		var parent := fork if front else deck
		var axle := Vector3(0, TYRE, s * AXLE) - STEM
		var w := Node3D.new()
		parent.add_child(w)
		wheels.append(w)
		w.position = axle
		_cylinder(w, TYRE, 0.086, Vector3.ZERO, rubber)
		_cylinder(w, 0.137, 0.096, Vector3.ZERO, rubber)
		_cylinder(w, 0.105, 0.10, Vector3.ZERO, dark)
		_cylinder(w, 0.088, 0.104, Vector3.ZERO, black)
		for i in 3:
			_box(w, Vector3(0.108, 0.177, 0.012), Vector3.ZERO, steel).rotation.x = i * PI / 3.0
		_cylinder(w, 0.059, 0.114, Vector3.ZERO, olive)
		_cylinder(parent, 0.022, 0.174, axle, steel)
		for x: float in [-0.068, 0.068]:
			var at := axle + Vector3.RIGHT * x
			var anchor := Vector3(x, 0.31, 0) if front else Vector3(x, DECK - 0.058, 0.77)
			_bar(parent, at, anchor, 0.03, black)
			_bar(parent, at.lerp(anchor, 0.11), at.lerp(anchor, 0.63), 0.035, dark)
			if not front:
				_bar(parent, at + Vector3.UP * 0.025, Vector3(x, 0.315, 0.96), 0.018, black)
		# Three bends keep the mudguards close to the tread.
		_box(parent, Vector3(0.122, 0.022, 0.184), axle + Vector3.UP * 0.178, olive)
		for z: float in [-1.0, 1.0]:
			_box(parent, Vector3(0.119, 0.021, 0.107), axle + Vector3(0, 0.145, z * 0.13), dark).rotation.x = z * 0.68
	# Recessed battery, rubber standing pad, exposed rails and a stencilled asset number.
	_box(deck, Vector3(0.198, 0.073, 0.78), Vector3(0, DECK - 0.062, 0.406), dark)
	_box(deck, Vector3(0.219, 0.026, 0.79), Vector3(0, DECK - 0.016, 0.406), rubber)
	for s: float in [-1.0, 1.0]:
		var rail := Vector3(0.105 * s, DECK - 0.052, 0.41)
		_box(deck, Vector3(0.018, 0.062, 0.805), rail, olive)
		_stencil(deck, "WEEV   04", rail + Vector3(0.01 * s, 0, -0.135), s * PI * 0.5, 0.00095)
		for z: float in [0.25, 0.286]:
			_box(deck, Vector3(0.02, 0.06, 0.017), rail + Vector3.BACK * z, ochre).rotation.x = -0.38
		_bar(deck, Vector3(0.082 * s, 0.15, 0.707), Vector3(0.066 * s, 0.326, 0.907), 0.032, olive)
	# Hooded rear marker and a small identification plate.
	_box(deck, Vector3(0.131, 0.053, 0.057), Vector3(0, 0.304, 1.133), black)
	_box(deck, Vector3(0.099, 0.016, 0.01), Vector3(0, 0.307, 1.163), stop)
	_box(deck, Vector3(0.113, 0.071, 0.012), Vector3(0, 0.247, 1.164), olive)
	_stencil(deck, "04", Vector3(0, 0.247, 1.172), 0.0, 0.00145)
	_setup_rider(look)
	# Folding joint and telescoping post. The front wheel and grips steer together.
	var top := Vector3(0, _grip.y, _grip.z) - STEM
	var hinge := Vector3.UP * 0.293
	_bar(fork, Vector3.UP * 0.16, hinge, 0.067, dark)
	_cylinder(fork, 0.054, 0.162, hinge, black)
	_cylinder(fork, 0.022, 0.171, hinge, steel)
	_bar(fork, hinge, top, 0.038, black)
	_bar(fork, hinge, hinge.lerp(top, 0.62), 0.06, olive)
	_bar(fork, hinge.lerp(top, 0.56), hinge.lerp(top, 0.61), 0.067, black)
	_bar(fork, hinge.lerp(top, 0.62), hinge.lerp(top, 0.68), 0.04, steel)
	_box(fork, Vector3(0.546, 0.029, 0.035), top, black)
	for s: float in [-1.0, 1.0]:
		_cylinder(fork, 0.023, 0.136, top + Vector3.RIGHT * _grip.x * s, rubber)
		_bar(fork, top + Vector3(0.145 * s, 0, 0), top + Vector3(0.244 * s, -0.032, -0.055), 0.012, steel)
	_box(fork, Vector3(0.131, 0.081, 0.096), top, dark)
	_box(fork, Vector3(0.105, 0.028, 0.012), top + Vector3.FORWARD * 0.05, lamp)
	_box(fork, Vector3(0.15, 0.018, 0.111), top + Vector3(0, 0.033, -0.014), olive)


func _setup_rider(look: Dictionary) -> void:
	rider = Set4Figure.make(look)
	rig.add_child(rider)
	rider.position = Vector3(0, DECK, 0.07)
	_grip.y = DECK + float(rider.get("height")) * 0.65
	if rider is Set4Figure:
		rider.set_process(false)
		rider.s4.ap.stop()
		_sk = rider.s4.model.find_children("*", "Skeleton3D", true, false)[0]
		_sk.reset_bone_poses()
	else:
		rider.set("anim", "ride")


# The pilot has been detached. Let the empty scooter carry on down the
# road, tip onto the handlebar and slide to a stop.
func skid(velocity: Vector3) -> void:
	_skid_v = velocity * 0.74
	_skid_v.y = clampf(_skid_v.y, -7.0, 2.0)
	lamp.emission_energy_multiplier = 0.0
	set_physics_process(true)


func _physics_process(dt: float) -> void:
	_skid_t += dt
	_skid_v.y -= 24.0 * dt
	var at := position + _skid_v * dt
	if Game.props:
		var push: Vector3 = Game.props.collide(at, 0.42, 0.65)
		if push.x != 0.0 or push.z != 0.0:
			at += push
			_skid_v = _skid_v.slide(Vector3(push.x, 0.0, push.z).normalized())
	var roll := smoothstep(0.0, 0.38, _skid_t)
	var floor_y := Terrain.ground(at) + roll * 0.24
	if at.y <= floor_y:
		at.y = floor_y
		_skid_v.y = 0.0
		_skid_v = _skid_v.move_toward(Vector3.ZERO, 14.0 * dt)
	position = at
	rig.position = rig.position.lerp(Vector3.ZERO, minf(1.0, dt * 16.0))
	rig.basis = rig.basis.orthonormalized().slerp(Basis(Vector3.BACK, roll * 1.5), minf(1.0, dt * 14.0))
	rotation.y += dt * minf(2.6, _skid_v.length() * 0.25)
	if _skid_t >= 8.0:
		queue_free()


static func _stencil(parent: Node3D, text: String, at: Vector3, yaw: float, pixel: float) -> void:
	var mark := Label3D.new()
	mark.text = text
	mark.font_size = 48
	mark.outline_size = 0
	mark.modulate = Color("d6d5b2")
	mark.pixel_size = pixel
	mark.position = at
	mark.rotation.y = yaw
	mark.shaded = true
	mark.visibility_range_end = 14.0
	parent.add_child(mark)


func pose(dt: float, speed: float, steer: float, slope: float, air: bool, boost: bool, trick: int, progress: float, slide := 0.0) -> void:
	var k := 1.0 - exp(-12.0 * dt)
	# Countersteer as the rear steps out. Keep the pilot's hands on the turned grips.
	var steering := lerpf(-steer * 0.19, slide * 0.32, absf(slide)) if not air else 0.0
	fork.rotation.y = lerpf(fork.rotation.y, steering, k)
	var lean := -steer * clampf(speed * 0.024, -0.42, 0.42) - slide * 0.17
	_lean = lerpf(_lean, lean, k)
	_pitch = lerpf(_pitch, 0.0 if air else slope, k)
	_spring = 1.0 if _was_air and not air else move_toward(_spring, 0.0, dt * 4.0)
	_was_air = air
	var u := smoothstep(0.0, 1.0, progress)
	var turn := TAU * u
	var tuck := sin(PI * progress) if trick != Trick.NONE else 0.0
	var flip := 0.0
	var spin := 0.0
	match trick:
		Trick.BACK: flip = turn
		Trick.FRONT: flip = -turn
		Trick.LEFT: spin = turn
		Trick.RIGHT: spin = -turn
	var base := Basis(Vector3.RIGHT, _pitch) * Basis(Vector3.BACK, _lean)
	rig.basis = base * Basis(Vector3.UP, spin) * Basis(Vector3.RIGHT, flip)
	rig.position = base * CENTRE - rig.basis * CENTRE
	deck.rotation.y = turn if trick == Trick.WHIP else 0.0
	for w in wheels:
		w.rotate_x(-speed * dt / TYRE)
	lamp.emission_energy_multiplier = 1.7 if boost else 0.65
	if _sk != null:
		_stance(0.06 + 0.075 * absf(slide) + 0.08 * _spring + 0.065 * tuck, tuck if trick == Trick.WHIP else 0.0)


# Solve the elbows and knees in skeleton space. Hold both grips even as the
# knees absorb a landing. On a whip, lift the boots out of the deck's path.
func _stance(bend: float, lift: float) -> void:
	var xf := _sk.global_transform.affine_inverse() * rig.global_transform
	var hip := _sk.find_bone("pelvis")
	var spine := _sk.find_bone("spine_01")
	if hip < 0 or spine < 0:
		return
	_sk.set_bone_pose_position(hip, _sk.get_bone_rest(hip).origin + xf.basis * Vector3.DOWN * bend)
	_tilt(spine, xf.basis, -0.23 - bend)
	_tilt(_sk.find_bone("Head"), xf.basis, 0.23 + bend)
	for side: float in [-1.0, 1.0]:
		var suffix := "_l" if side < 0 else "_r"
		var foot := Vector3(side * (0.05 + 0.12 * lift), DECK + 0.105 + 0.27 * lift, 0.075 + side * 0.143)
		var grip := Vector3(side * _grip.x, _grip.y - 0.024, _grip.z + 0.064)
		var wrist := fork.transform * (grip - STEM)
		_limb("thigh" + suffix, "calf" + suffix, "foot" + suffix, xf * foot, xf.basis * Vector3.FORWARD)
		_limb("upperarm" + suffix, "lowerarm" + suffix, "hand" + suffix, xf * wrist, xf.basis * Vector3(side * 0.55, -1, 0))


func _tilt(i: int, space: Basis, angle: float) -> void:
	if i < 0:
		return
	var rest := _sk.get_bone_rest(i).basis
	var axis := (_sk.get_bone_global_rest(i).basis.inverse() * space.x).normalized()
	_sk.set_bone_pose_rotation(i, rest.get_rotation_quaternion() * Quaternion(axis, angle))


func _limb(a: String, b: String, c: String, to: Vector3, pole: Vector3) -> void:
	var i := _sk.find_bone(a)
	var j := _sk.find_bone(b)
	var h := _sk.find_bone(c)
	if mini(i, mini(j, h)) < 0:
		return
	var start := _sk.get_bone_global_pose(i).origin
	var l1 := _sk.get_bone_rest(j).origin.length()
	var l2 := _sk.get_bone_rest(h).origin.length()
	var d := clampf(start.distance_to(to), absf(l1 - l2) + 0.0001, l1 + l2)
	var along := (l1 * l1 + d * d - l2 * l2) / (2.0 * d)
	var dir := start.direction_to(to)
	var joint := start + dir * along + pole.slide(dir).normalized() * sqrt(maxf(0.0, l1 * l1 - along * along))
	_aim(i, j, joint)
	_aim(j, h, to)
	if c.begins_with("foot"):
		var ankle := _sk.get_bone_global_pose(h)
		ankle.basis = _sk.get_bone_global_rest(h).basis
		_sk.set_bone_global_pose(h, ankle)


func _aim(i: int, child: int, target: Vector3) -> void:
	var pose_xf := _sk.get_bone_global_pose(i)
	var rest := _sk.get_bone_global_rest(i).basis
	var src := rest * _sk.get_bone_rest(child).origin
	pose_xf.basis = Basis(Quaternion(src.normalized(), pose_xf.origin.direction_to(target))) * rest
	_sk.set_bone_global_pose(i, pose_xf)


static func _paint(hex: String, metal := 0.0, glow := 0.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(hex)
	mat.metallic = metal
	mat.roughness = 0.57
	mat.emission_enabled = glow > 0
	mat.emission = mat.albedo_color
	mat.emission_energy_multiplier = glow
	return mat


static func _part(parent: Node3D, mesh: PrimitiveMesh, at: Vector3, mat: Material) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	mesh.material = mat
	part.mesh = mesh
	part.position = at
	parent.add_child(part)
	return part


static func _box(parent: Node3D, size: Vector3, at: Vector3, mat: Material) -> MeshInstance3D:
	var box := BoxMesh.new()
	box.size = size
	return _part(parent, box, at, mat)


static func _bar(parent: Node3D, a: Vector3, b: Vector3, width: float, mat: Material) -> void:
	var bar := _box(parent, Vector3(width, a.distance_to(b), width), (a + b) * 0.5, mat)
	bar.quaternion = Quaternion(Vector3.UP, a.direction_to(b))


static func _cylinder(parent: Node3D, r: float, length: float, at: Vector3, mat: Material) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = r
	mesh.bottom_radius = r
	mesh.height = length
	mesh.radial_segments = 18
	mesh.rings = 0
	_part(parent, mesh, at, mat).rotation.z = PI * 0.5
