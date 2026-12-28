extends SceneTree
## V3's jump units through their gimbal range (the Developer 2026-10-14): standing, unarmed, the units
## posed by hand from the parked angle (straight down): swung sideways (left .. right, seen from behind)
## and tilted (the top forward .. upright .. the top back, seen side on), a short plume lit on each.
## Usage: godot --path . --resolution 900x900 -s tools/v3_gimbal_shots.gd -- <out dir>
## Out: <dir>/side_<n>.png (the sideways swing, from behind), <dir>/tilt_<n>.png (the tilt, side on).

const SWING := [-25.0, 0.0, 25.0]  # degrees, the nozzles to the mech's left .. right (both units together)
const TILT := [20.0, 0.0, -20.0]  # degrees, the units' tops forward .. upright .. back
const ANIM := 32  # frames per sweep (there and back)

var out := "."
var m: MechModel
var cam: Camera3D
var frames := 0
var shots: Array = []  # [name, kind, degrees]


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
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
	for pp: Dictionary in m.pintle_parts:
		(pp["gun"] as Node3D).visible = false
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(400, 400)
	ground.mesh = plane
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.45, 0.47, 0.42)
	ground.material_override = gm
	root.add_child(ground)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, 20, 0)  # (from behind the camera, which looks at the mech's back)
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
	for k in SWING.size():
		shots.append(["side_%d" % k, "side", SWING[k]])
	for k in TILT.size():
		shots.append(["tilt_%d" % k, "tilt", TILT[k]])
	# and the sweeps for an animation: <dir>/anim_side_NN.png, <dir>/anim_tilt_NN.png
	for k in ANIM:
		var t := sin(TAU * k / ANIM)
		shots.append(["anim_side_%02d" % k, "side", 25.0 * t])
	for k in ANIM:
		var t := sin(TAU * k / ANIM)
		shots.append(["anim_tilt_%02d" % k, "tilt", 20.0 * t])


func _pose_units(kind: String, deg: float) -> void:
	var park := Basis.from_euler(Vector3(deg_to_rad(MechModel.UNIT_PARK_V3), 0, 0))
	for i in 2:
		var b := park
		if kind == "side":
			b = Basis(Vector3(0, 0, 1), deg_to_rad(deg)) * park  # (about the hips' fore-aft axis: the nozzles swing sideways)
		else:
			b = Basis(Vector3(1, 0, 0), deg_to_rad(-deg)) * park  # (about the hips' sideways axis: the top forward / back)
		m.units[i].basis = b
		var fl: Node3D = m.flames[i]
		fl.visible = true
		fl.scale = Vector3(1.0, 4.0, 1.0)
		fl.position = m.unit_nozzle + Vector3(0, 0, 0.1 + 2.0)


func _process(_d: float) -> bool:
	frames += 1
	if frames == 10:
		m.set_process(false)  # (the pose holds; the units are posed by hand from here)
	if frames < 12:
		return false
	var idx := (frames - 12) / 3
	var sub := (frames - 12) % 3
	if idx >= shots.size():
		quit()
		return false
	var s: Array = shots[idx]
	if sub == 0:
		_pose_units(String(s[1]), float(s[2]))
		if String(s[1]) == "side":
			m.rotation.y = 0.0
			cam.look_at_from_position(Vector3(0, 12, 40), Vector3(0, 10, 0))  # (from behind)
		else:
			m.rotation.y = -PI * 0.5  # (side on)
			cam.look_at_from_position(Vector3(0, 12, 40), Vector3(0, 10, 0))
	if sub == 2:
		get_root().get_texture().get_image().save_png(out.path_join("%s.png" % s[0]))
	return false
