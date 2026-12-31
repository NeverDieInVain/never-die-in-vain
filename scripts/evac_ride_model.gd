extends "res://scripts/evac_scooter_model.gd"
## The pilot's rig and two-bone solves are shared with the scooter. All targets
## below are in rig space, so the feet follow the pedals even during a flip.
const Rides = preload("res://scripts/evac_rides.gd")
const HUB := Vector3(0, 0.31, 0.04)
const BARS := Vector3(0, 0.74, -0.37)
const SEAT := Vector3(0, 0.58, 0.06)
var _rubber := _paint("171a23")
var _metal := _paint("b3c4c8", 0.72)
var _frame := _paint("243344", 0.42)
var _accent := _paint("18c4bf", 0.28)
var _red := _paint("dc3525", 0.25)
var _radius: Array[float] = []
var _pedals: Array[Node3D] = []
var _phase := 0.0
var _spray: CPUParticles3D
var _screen: Label3D
var _clock := 0.0
var _hip_rest := Vector3.ZERO

func _init(choice: int) -> void:
	kind = choice


func build(look: Dictionary) -> void:
	name = Rides.IDS[kind]
	set_physics_process(false)
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(rig)
	rig.add_child(deck)
	rig.add_child(fork)
	lamp = _paint("8bffcf", 0.0, 1.2)
	_setup_rider(look)
	rider.position = Vector3.ZERO
	if _sk != null and _sk.find_bone("pelvis") >= 0:
		var hip := _sk.get_bone_global_rest(_sk.find_bone("pelvis"))
		_hip_rest = rig.to_local(_sk.to_global(hip.origin))
	else:
		rider.set("anim", "sit")
	match kind:
		Rides.HOPPER: _ball()
		Rides.BMX: _bike()
		_: _chair(kind == Rides.ELECTRIC)


func _ring(parent: Node3D, radius: float, tube: float, at: Vector3, mat: Material) -> MeshInstance3D:
	var mesh := TorusMesh.new()
	mesh.inner_radius = radius - tube
	mesh.outer_radius = radius + tube
	mesh.rings = 32
	mesh.ring_segments = 8
	return _part(parent, mesh, at, mat)


func _bulb(parent: Node3D, at: Vector3, size: Vector3, mat: Material) -> void:
	var mesh := SphereMesh.new()
	mesh.radial_segments = 28
	mesh.rings = 14
	_part(parent, mesh, at, mat).scale = size


func _wheel(parent: Node3D, at: Vector3, radius: float, tyre: float, rim: Material) -> Node3D:
	var w := Node3D.new()
	parent.add_child(w)
	w.position = at
	wheels.append(w)
	_radius.append(radius)
	_ring(w, radius - tyre, tyre, Vector3.ZERO, _rubber).rotation.z = PI / 2
	_ring(w, radius - 1.8 * tyre, 0.012, Vector3.ZERO, rim).rotation.z = PI / 2
	_cylinder(w, radius * 0.18, 0.095, Vector3.ZERO, _frame)
	for i in 8:
		_box(w, Vector3(0.008, 2 * (radius - tyre * 1.7), 0.008), Vector3.ZERO, _metal).rotation.x = i * PI / 8
	_box(w, Vector3(0.012, 0.049, 0.025), Vector3.UP * radius * 0.62, lamp)
	return w


func _ball() -> void:
	var orange := _paint("ff792d")
	var cream := _paint("fff5cd")
	var ink := _paint("492039")
	var centre := Vector3.UP * 0.39
	_bulb(deck, centre, Vector3.ONE * 0.8, orange)
	_ring(deck, 0.4, 0.009, centre, cream)
	for side: float in [-1, 1]:
		# Moulded ears double as handles.
		var root := Vector3(0.14 * side, 0.66, -0.195)
		_grip = Vector3(0.172, 0.965, -0.305)
		var tip := Vector3(_grip.x * side, _grip.y, _grip.z)
		_bar(deck, root, tip, 0.06, orange)
		_bulb(deck, tip, Vector3(0.095, 0.12, 0.095), cream)
		_bulb(deck, Vector3(side * 0.12, 0.49, -0.362), Vector3(0.079, 0.113, 0.052), ink)
		_bulb(deck, Vector3(side * 0.12, 0.513, -0.384), Vector3.ONE * 0.026, cream)
		_bar(deck, Vector3(0, 0.28, -0.39), Vector3(0.10 * side, 0.32, -0.381), 0.022, ink)
	# A second face grins at the chase camera.
	_bulb(deck, Vector3(0, 0.405, 0.362), Vector3(0.34, 0.29, 0.098), cream)
	_stencil(deck, ":D", Vector3(0, 0.414, 0.416), 0, 0.0036)
	(deck.get_child(-1) as Label3D).modulate = Color("492039")


func _bike() -> void:
	var rear := Vector3(0, 0.27, 0.48)
	var post := Vector3(0, 0.655, 0.145)
	fork.position = BARS
	_wheel(deck, rear, 0.27, 0.033, _accent)
	_wheel(fork, Vector3(0, 0.27, -0.49) - BARS, 0.27, 0.033, _accent)
	_bar(deck, HUB, post, 0.041, _metal)
	_bar(deck, HUB, BARS, 0.057, _accent)
	_bar(deck, post, BARS, 0.042, _accent)
	_bar(deck, post, post + Vector3(0, 0.065, 0.025), 0.031, _frame)
	_bulb(deck, post + Vector3(0, 0.065, 0.025), Vector3(0.155, 0.069, 0.26), _rubber)
	_cylinder(deck, 0.082, 0.023, HUB + Vector3.RIGHT * 0.075, _frame)
	_bar(fork, Vector3.DOWN * 0.12, Vector3.UP * 0.08, 0.055, _frame)
	_grip = Vector3(0.265, 1.0, -0.37)
	for side: float in [-1, 1]:
		var offset := Vector3.RIGHT * 0.065 * side
		_bar(deck, rear + offset, post, 0.025, _accent)
		_bar(deck, rear + offset, HUB + offset, 0.027, _accent)
		_bar(deck, rear + Vector3(0.08, 0.035 * side, 0), HUB + Vector3(0.08, 0.08 * side, 0), 0.011, _rubber)
		_bar(fork, Vector3(0.065 * side, -0.47, -0.12), Vector3.DOWN * 0.09, 0.035, _frame)
		_bar(fork, Vector3.UP * 0.065, Vector3(0.185 * side, 0.26, 0), 0.026, _metal)
		_cylinder(fork, 0.021, 0.16, Vector3(0.265 * side, 0.26, 0), _rubber)
		var crank := Node3D.new()
		deck.add_child(crank)
		crank.position = HUB + Vector3.RIGHT * 0.105 * side
		_bar(crank, Vector3.ZERO, Vector3.UP * 0.145, 0.023, _metal)
		_box(crank, Vector3(0.097, 0.023, 0.082), Vector3(0.05 * side, 0.145, 0), _accent)
		_pedals.append(crank)
	_cylinder(fork, 0.013, 0.22, Vector3.UP * 0.175, _metal)
	_box(fork, Vector3(0.156, 0.076, 0.02), Vector3(0, 0.16, -0.025), _frame)
	_stencil(fork, "07", Vector3(0, 0.16, -0.039), PI, 0.0012)


func _chair(electric: bool) -> void:
	var trim := _accent if electric else _red
	var pad := _paint("304559" if electric else "332b30")
	_box(deck, Vector3(0.46, 0.09, 0.44), Vector3(0, 0.452, 0), pad)
	_box(deck, Vector3(0.46, 0.52, 0.075), Vector3(0, 0.715, 0.245), pad).rotation.x = 0.13
	_box(deck, Vector3(0.41, 0.042, 0.17), Vector3(0, 0.105, -0.445), _frame)
	for side: float in [-1, 1]:
		var x := side * 0.225
		var axle := Vector3(side * 0.31, 0.313, 0.145)
		var wheel := _wheel(deck, axle, 0.313, 0.04 if electric else 0.022, trim)
		if electric:
			_cylinder(wheel, 0.162, 0.11, Vector3.ZERO, _frame)
			_cylinder(wheel, 0.098, 0.12, Vector3.ZERO, _metal)
		else:
			_ring(wheel, 0.267, 0.014, Vector3.RIGHT * side * 0.049, _metal).rotation.z = PI / 2
		var caster := Vector3(x, 0.088, -0.264)
		_wheel(deck, caster, 0.088, 0.021, _metal)
		var joint := Vector3(x, 0.415, -0.18)
		_bar(deck, caster, joint, 0.042, _metal)
		_bar(deck, joint, Vector3(x, 0.104, -0.425), 0.031, _metal)
		_bar(deck, joint, axle, 0.035, trim)
		_bar(deck, axle, Vector3(x, 0.99, 0.273), 0.037, _metal)
		_bar(deck, Vector3(x, 0.99, 0.27), Vector3(x, 0.99, 0.419), 0.042, _rubber)
		_box(deck, Vector3(0.064, 0.042, 0.45), Vector3(x, 0.704, 0), _frame)
		_bar(deck, joint, Vector3(x, 0.69, -0.135), 0.028, _metal)
		_box(deck, Vector3(0.046, 0.066, 0.025), Vector3(x, 0.565, 0.29), lamp)
	if electric:
		_terminal()
	else:
		_extinguisher()


func _terminal() -> void:
	_box(deck, Vector3(0.421, 0.237, 0.397), Vector3(0, 0.279, 0.025), _frame)
	_bar(deck, Vector3(0, 0.76, 0.294), Vector3(0, 1.22, 0.324), 0.044, _metal)
	_bulb(deck, Vector3(0, 1.185, 0.31), Vector3(0.34, 0.24, 0.126), _rubber)
	_bar(deck, Vector3(0.224, 0.705, -0.19), Vector3(0.224, 0.782, -0.19), 0.018, _metal)
	_bulb(deck, Vector3(0.224, 0.782, -0.19), Vector3.ONE * 0.053, _rubber)
	_bar(deck, Vector3(-0.22, 0.7, -0.22), Vector3(-0.25, 0.956, -0.376), 0.027, _metal)
	_box(deck, Vector3(0.274, 0.166, 0.08), Vector3(-0.25, 0.98, -0.376), _metal)
	_box(deck, Vector3(0.238, 0.113, 0.01), Vector3(-0.25, 0.98, -0.33), _rubber)
	_box(deck, Vector3(0.37, 0.175, 0.085), Vector3(0, 0.78, 0.335), _frame)
	for i in 9:
		_box(deck, Vector3(0.012, 0.097, 0.014), Vector3(-0.129 + i * 0.022, 0.78, 0.376), _rubber)
	_box(deck, Vector3(0.036, 0.016, 0.014), Vector3(0.125, 0.792, 0.38), lamp)
	_screen = Label3D.new()
	_screen.font_size = 32
	_screen.pixel_size = 0.00135
	_screen.modulate = Color("92ffb6")
	_screen.position = Vector3(-0.25, 0.98, -0.319)
	deck.add_child(_screen)


func _extinguisher() -> void:
	var tank := Node3D.new()
	deck.add_child(tank)
	tank.position = Vector3(0, 0.69, 0.395)
	tank.rotation.z = PI / 2
	_cylinder(tank, 0.104, 0.416, Vector3.ZERO, _red)
	_bulb(tank, Vector3.RIGHT * 0.19, Vector3(0.147, 0.206, 0.206), _red)
	_cylinder(tank, 0.106, 0.135, Vector3.ZERO, _paint("f5ebd6"))
	for side: float in [-1, 1]:
		_cylinder(tank, 0.111, 0.031, Vector3.RIGHT * side * 0.153, _frame)
	_stencil(deck, "CO₂", Vector3(0, 0.69, 0.504), 0, 0.00115)
	_bar(deck, Vector3(0, 0.9, 0.395), Vector3(0, 1.0, 0.395), 0.046, _metal)
	_bar(deck, Vector3(-0.06, 1, 0.395), Vector3(0.12, 0.98, 0.395), 0.024, _red)
	_bar(deck, Vector3(0, 0.954, 0.395), Vector3(0, 0.865, 0.63), 0.069, _rubber)
	_spray = CPUParticles3D.new()
	# At 43 m/s the nozzle travels farther than a puff's width per frame.
	# Keep the short jet attached through hard turns and rolls.
	_spray.local_coords = true
	_spray.emitting = false
	_spray.amount = 64
	_spray.lifetime = 0.18
	_spray.position = Vector3(0, 0.864, 0.63)
	_spray.direction = Vector3(0, -0.37, 1)
	_spray.spread = 14
	_spray.gravity = Vector3(0, -3, 0)
	_spray.initial_velocity_min = 10.0
	_spray.initial_velocity_max = 20.0
	_spray.scale_amount_min = 0.4
	_spray.scale_amount_max = 1.5
	var fade := Gradient.new()
	fade.colors = PackedColorArray([Color(1, 1, 1, 0.66), Color(0.79, 0.91, 1, 0)])
	_spray.color_ramp = fade
	var mist := QuadMesh.new()
	mist.size = Vector2.ONE * 0.48
	var softness := GradientTexture2D.new()
	softness.fill = GradientTexture2D.FILL_RADIAL
	softness.fill_from = Vector2(0.5, 0.5)
	softness.fill_to = Vector2(1, 0.5)
	softness.gradient = Gradient.new()
	softness.gradient.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0)])
	var white := _paint("c6dce1")
	white.albedo_texture = softness
	white.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	white.vertex_color_use_as_albedo = true
	white.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_spray.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mist.material = white
	_spray.mesh = mist
	deck.add_child(_spray)


func skid(velocity: Vector3) -> void:
	if _spray:
		_spray.emitting = false
	super.skid(velocity)

func pose(dt: float, speed: float, steer: float, slope: float, air: bool, boost: bool, trick: int, progress: float, slide := 0.0) -> void:
	var k := 1.0 - exp(-14.0 * dt)
	var bike := kind == Rides.BMX
	var ball := kind == Rides.HOPPER
	var manual := kind == Rides.MANUAL
	var electric := kind == Rides.ELECTRIC
	var amount := sin(PI * progress) if trick != Trick.NONE else 0.0
	var special := amount if trick == Trick.WHIP else 0.0
	var angle := TAU * smoothstep(0.0, 1.0, progress)
	var flip := angle if trick == Trick.BACK else (-angle if trick == Trick.FRONT else 0.0)
	var spin := angle if trick == Trick.LEFT else (-angle if trick == Trick.RIGHT else 0.0)
	_lean = lerpf(_lean, -steer * clampf(speed * 0.021, -0.4, 0.4) * (1.0 if bike else 0.28), k)
	_pitch = lerpf(_pitch, 0.0 if air else slope, k)
	_spring = 1.0 if _was_air and not air else move_toward(_spring, 0.0, dt * 6.0)
	_was_air = air
	var base := Basis(Vector3.RIGHT, _pitch) * Basis(Vector3.BACK, _lean)
	rig.basis = base * Basis(Vector3.BACK if manual else Vector3.UP, spin) * Basis(Vector3.RIGHT, flip)
	rig.position = base * CENTRE - rig.basis * CENTRE
	for i in wheels.size():
		wheels[i].rotate_x(-speed * dt / _radius[i])
	var hip := SEAT
	var tilt := 0.14 if electric else -0.09
	if ball:
		deck.scale = Vector3(1.0 + _spring * 0.12, 1.0 - _spring * 0.22, 1.0 + _spring * 0.12)
		hip = Vector3(0, 0.85 - _spring * 0.168 - 0.05 * amount, 0.025)
		tilt = -0.24 - _spring * 0.22
	elif bike:
		fork.rotation.y = angle if trick == Trick.WHIP else (-0.22 * steer + slide * 0.35 if not air else 0.0)
		if not air:
			_phase = fmod(_phase - clampf(speed * 0.82, -6.0, 13.0) * dt, TAU)
		for i in 2:
			_pedals[i].rotation.x = _phase + PI * i
			_pedals[i].get_child(1).rotation.x = -_pedals[i].rotation.x
		hip = Vector3(0, 0.825 + (0.043 if boost else 0.0) + 0.014 * cos(_phase * 2) - 0.055 * _spring, 0.126)
		tilt = -0.57 - (0.12 if boost else 0.0) - 0.11 * amount
	elif manual:
		_spray.emitting = boost
		if not air and not boost:
			_phase = fmod(_phase + speed * dt * 2.1, TAU)
		tilt = 0.11 if boost else -0.115 + 0.075 * cos(_phase)
	else:
		_clock = fmod(_clock + dt, 5.67933)
		var words := ["OH", "GOD", "I HAVE", "TO", "GET OUT", "OF HERE", "_"]
		_screen.text = words[[0.64, 1.13, 1.85, 2.4, 3.2, 4.1].bsearch(_clock)]
		lamp.emission_energy_multiplier = 1.6 if _clock < 4.1 and sin(_clock * 37.0) > 0.0 else 0.18
	if _sk == null:
		rider.position = hip - Vector3.UP * 0.51
		return
	rider.position = hip - _hip_rest
	var xf := _sk.global_transform.affine_inverse() * rig.global_transform
	_tilt(_sk.find_bone("spine_01"), xf.basis, tilt)
	_tilt(_sk.find_bone("Head"), xf.basis, -tilt - (0.13 if electric else 0.0))
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var suffix := "_l" if i == 0 else "_r"
		var foot := Vector3(side * 0.129, 0.207, -0.373)
		var hand := Vector3(side * 0.224, 0.779, -0.145)
		var knee := Vector3.FORWARD
		if bike:
			foot = _pedals[i].transform * Vector3(0.05 * side, 0.145, 0) + Vector3(0, 0.101, 0.055)
			hand = fork.transform * Vector3(side * _grip.x, 0.26, 0.05)
			hand = hand.lerp(Vector3(0.40 * side, 1.16, -0.22), smoothstep(0.0, 0.48, special))
		elif ball:
			foot = Vector3(side * (0.48 + special * 0.215), 0.375 + 0.21 * amount, -0.168)
			knee = Vector3(side * 1.15, 0.7, -1)
			hand = deck.transform * Vector3(side * _grip.x, _grip.y, _grip.z + 0.04)
			hand = hand.lerp(Vector3(0.72 * side, 1.62, 0), special)
		elif manual:
			hand = Vector3(0.348 * side, 0.605 + 0.056 * cos(_phase), 0.12 - 0.225 * sin(_phase))
			if boost or air:
				hand = Vector3(side * 0.23, 0.76, -0.12)
			hand = hand.lerp(Vector3(side * 0.47, 1.39, 0.08), special)
		_limb("thigh" + suffix, "calf" + suffix, "foot" + suffix, xf * foot, xf.basis * knee)
		_limb("upperarm" + suffix, "lowerarm" + suffix, "hand" + suffix, xf * hand, xf.basis * Vector3(side * 0.7, -1, 0.5))
