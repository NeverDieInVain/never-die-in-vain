extends SceneTree
## V3's weapon pylons (the Developer 2026-10-14), after art-inbox/v3/mountpylon.webp's sequence: standing,
## unarmed; the right pylon carries the sword (assets/tsf/v3/v3_sword.glb, its bracket on the pins), the
## left a stand-in gun. Stages: stowed, deployed, the hilt presented (the slide forward), the right hand
## on the hilt (the arm's angles searched so the grip meets it), the sword drawn (in the hand, raised; the
## empty pylon folding back), the gun still deployed.
## Usage: godot --path . --resolution 900x900 -s tools/v3_pintle_shots.gd -- <out dir> [bare]
## bare: the pylons alone, no weapons or hand (the Developer): stowed, half, deployed, the slide run forward.
## Out: <dir>/q_<n>.png, side_<n>.png (the stages, rear quarter and side on), anim_NN.png (the sequence).

const STAGES := 5
const ANIM := 60

var out := "."
var bare := false
var m: MechModel
var cam: Camera3D
var frames := 0
var shots: Array = []  # [name, view, stage position (0 .. STAGES - 1, fractional)]
var sword: Node3D
var gun: Node3D
var reach := Vector3.ZERO  # the right arm's (shoulder x, shoulder z, elbow) on the hilt, degrees
var rest_arm := Vector3.ZERO
var rest_fore := 0.0
var drawn := Vector3.ZERO  # the right arm with the sword drawn (searched: the hand in front of the chest)
var grab_q := Quaternion.IDENTITY  # the sword's world turn on the pylon as the hand takes it
const DRAW_AT := Vector3(1.3, 3.0, -2.4)  # (torso frame) where the drawn sword's grip is held
const DRAW_DIR := Vector3(0.1, 0.75, -0.65)  # (torso frame) the drawn blade's direction: up and forward


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	bare = args.size() > 1 and args[1] == "bare"
	var root := Node3D.new()
	get_root().add_child(root)
	var liv: Dictionary = Livery.normalize(Livery.DEFAULT)
	liv["rifle"] = WeaponMeshes.DEFAULT_RIFLE
	m = MechModel.new(Color.WHITE, Color.WHITE, true, liv, 4, "v3")
	m.auto_pose = false
	m.throttle = 0.0
	m.thrust_dir = Vector3.ZERO
	root.add_child(m)
	m.set_unarmed(true)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(400, 400)
	ground.mesh = plane
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.45, 0.47, 0.42)
	ground.material_override = gm
	root.add_child(ground)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, 20, 0)
	root.add_child(sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.6, 0.66, 0.72)
	env.environment.ambient_light_color = Color(0.6, 0.6, 0.65)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	root.add_child(env)
	cam = Camera3D.new()
	cam.fov = 40.0
	root.add_child(cam)
	cam.current = true
	var n := 4 if bare else STAGES
	var stops := [0.0, 0.5, 1.0, 2.0] if bare else [0.0, 1.0, 2.0, 3.0, 4.0]
	for k in n:
		shots.append(["q_%d" % k, "q", stops[k]])
	for k in n:
		shots.append(["side_%d" % k, "side", stops[k]])
	for k in ANIM:
		var u := 0.5 - 0.5 * cos(TAU * k / ANIM)  # (there and back)
		shots.append(["anim_%02d" % k, "q", (2.0 if bare else STAGES - 1.0) * (u if bare else k / float(ANIM - 1))])


func _seat_on(node: Node3D, w: Node3D, xf: Transform3D) -> void:
	if w.get_parent():
		w.get_parent().remove_child(w)
	node.add_child(w)
	w.transform = xf


## The sword on the right pylon's slide: turned so its hilt points forward deployed, the bracket's underside
## on the seat (its pin holes on the pins).
func _sword_on_pylon() -> void:
	var b := Basis(Vector3.UP, PI)
	_seat_on(m.style_state["v3_pint"][1]["slide"], sword, Transform3D(b, MechV3.PINT_SEAT + Vector3(0, -0.12, 0) - b * Vector3(0, -0.82, -0.9)))


## The sword in the right hand: its grip (z 0.85) at the hand's grip point, the blade along the forearm's -z.
func _sword_in_hand() -> void:
	var b := Basis.IDENTITY
	_seat_on(m.forearms[1], sword, Transform3D(b, m._grip - b * Vector3(0, 0, 0.85)))


func _hilt_world() -> Vector3:
	return sword.global_transform * Vector3(0, -0.04, 0.85)


func _hand_world() -> Vector3:
	return m.forearms[1].global_transform * m._grip


func _set_arm(v: Vector3) -> void:
	m.arms[1].rotation_degrees = Vector3(v.x, 0, v.y)
	m.forearms[1].rotation_degrees = Vector3(v.z, 0, 0)


## The right arm's angles putting the hand (its grip point) on a world target: a coarse grid, then refined;
## the elbow only in its natural bend.
func _solve(target: Vector3) -> Vector3:
	var best := Vector3.ZERO
	var bd := INF
	for x in range(-200, 61, 8):
		for z in range(-60, 91, 8):
			for e in range(0, 151, 8):
				_set_arm(Vector3(x, z, e))
				var d := _hand_world().distance_to(target)
				if d < bd:
					bd = d
					best = Vector3(x, z, e)
	for step in [4.0, 2.0, 1.0, 0.5]:
		for _it in 3:
			var c := best
			for dx in [-1, 0, 1]:
				for dz in [-1, 0, 1]:
					for de in [-1, 0, 1]:
						var v: Vector3 = c + Vector3(dx, dz, de) * step
						if v.z < 0.0 or v.z > 150.0:
							continue
						_set_arm(v)
						var d := _hand_world().distance_to(target)
						if d < bd:
							bd = d
							best = v
	print("PYLON SOLVE: arm %s, the hand %.2f m off" % [str(best), bd])
	return best


func _solve_reach() -> void:
	for i in 2:
		MechV3.pose_pintle(m, i, 1.0, 1.0 if i == 1 else 0.0)
	_sword_on_pylon()
	grab_q = sword.global_basis.get_rotation_quaternion()
	reach = _solve(_hilt_world())
	drawn = _solve(m.torso.global_transform * DRAW_AT)


## The sword held: its grip at the hand, turned from its pylon angle (k 0) to the drawn angle (k 1).
func _sword_held(k: float) -> void:
	if sword.get_parent() != m.forearms[1]:
		sword.get_parent().remove_child(sword)
		m.forearms[1].add_child(sword)
	var tb := m.torso.global_basis
	var dq := Basis.looking_at((tb * DRAW_DIR).normalized(), tb * Vector3(0, 0, 1)).get_rotation_quaternion()
	var gb := Basis(grab_q.slerp(dq, k))
	sword.global_transform = Transform3D(gb, _hand_world() - gb * Vector3(0, -0.04, 0.85))


## Stage s (0 stowed, 1 deployed, 2 presented, 3 the hand on the hilt, 4 drawn), fractional between.
func _pose(s: float) -> void:
	if bare:
		for i in 2:
			# (bare: the jaws open wide stowed, close to a blade's width as it deploys, and the slide runs)
			MechV3.pose_pintle(m, i, clampf(s, 0.0, 1.0), clampf(s - 1.0, 0.0, 1.0), lerpf(0.45, 0.12, clampf(s, 0.0, 1.0)))
		return
	var t := clampf(s, 0.0, 1.0)
	var pres := clampf(s - 1.0, 0.0, 1.0)
	var reach_k := clampf(s - 2.0, 0.0, 1.0)
	var draw_k := clampf(s - 3.0, 0.0, 1.0)
	MechV3.pose_pintle(m, 0, t, 0.0)
	if s < 3.5:
		_sword_on_pylon()
		MechV3.pose_pintle(m, 1, t, pres)
		_set_arm(rest_arm.lerp(reach, smoothstep(0.0, 1.0, reach_k)) if reach_k > 0.0 else Vector3(rest_arm.x, rest_arm.y, rest_fore))
	else:
		var k := smoothstep(0.0, 1.0, (draw_k - 0.5) * 2.0)
		_set_arm(reach.lerp(drawn, k))
		_sword_held(k)
		MechV3.pose_pintle(m, 1, 1.0 - k, 1.0 - k)  # (the empty pylon folds back)


func _process(_d: float) -> bool:
	frames += 1
	if frames == 10:
		m.set_process(false)  # (the pose holds; posed by hand from here)
		rest_arm = Vector3(m.arms[1].rotation_degrees.x, m.arms[1].rotation_degrees.z, 0)
		rest_fore = m.forearms[1].rotation_degrees.x
		rest_arm.z = rest_fore
	if frames == 10 and not bare:
		sword = (load("res://assets/tsf/v3/v3_sword.glb") as PackedScene).instantiate()
		gun = Node3D.new()
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.3, 0.3, 0.32)
		for spec in [[Vector3(0.7, 0.75, 2.2), Vector3(0, 0.38, 0.1)], [Vector3(0.24, 0.24, 2.8), Vector3(0, 0.5, -2.4)], [Vector3(0.3, 0.12, 1.2), Vector3(0, -0.06, 0)]]:
			var mi := MeshInstance3D.new()
			var bx := BoxMesh.new()
			bx.size = spec[0]
			mi.mesh = bx
			mi.material_override = mat
			mi.position = spec[1]
			gun.add_child(mi)
		_seat_on(m.style_state["v3_pint"][0]["slide"], gun, Transform3D(Basis.IDENTITY, MechV3.PINT_SEAT))
		_sword_on_pylon()
		_solve_reach()
	if frames < 12:
		return false
	var idx := (frames - 12) / 6
	var sub := (frames - 12) % 6
	if idx >= shots.size():
		quit()
		return false
	var s: Array = shots[idx]
	if sub == 0:
		_pose(float(s[2]))
		if String(s[1]) == "q":
			m.rotation.y = deg_to_rad(40.0)  # (the right rear quarter)
			if bare:
				cam.look_at_from_position(Vector3(3, 20, 20), Vector3(0, 15.5, 0))
			else:
				cam.look_at_from_position(Vector3(4, 20, 32), Vector3(0, 14.5, 0))
		else:
			m.rotation.y = -PI * 0.5  # (side on, the right side to the camera)
			if bare:
				cam.look_at_from_position(Vector3(0, 16.5, 24), Vector3(0, 15, 0))
			else:
				cam.look_at_from_position(Vector3(0, 17, 40), Vector3(0, 14, 0))
	if sub == 5:
		get_root().get_texture().get_image().save_png(out.path_join("%s.png" % s[0]))
	return false
