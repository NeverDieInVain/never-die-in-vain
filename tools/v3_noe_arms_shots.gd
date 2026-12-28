extends SceneTree
## V3 in the NOE glide at the aim's extremes (the Developer 2026-10-14: in the F3 front chase view the arms
## sometimes angle into the body at max aim): a grid of aim pitch x yaw, the arms on the keyframed tuck
## (not firing) and up on the aim (firing), seen from the front chase camera's place.
## Usage: godot --path . --resolution 700x700 -s tools/v3_noe_arms_shots.gd -- <out dir> [front|quarter|side|top]
## Out: <dir>/<tuck|fire>_p<pitch>_y<yaw>.png

const PITCH := [-40.0, 0.0, 30.0]  # degrees (MechModel clamps the aim to -40 .. 30)
const YAW := [-60.0, 0.0, 60.0]  # degrees (clamped to +-60)

var out := "."
var view := "front"
var m: MechModel
var cam: Camera3D
var frames := 0
var shots: Array = []  # [name, arms_up, pitch, yaw]


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	if args.size() > 1:
		view = args[1]
	var root := Node3D.new()
	get_root().add_child(root)
	var liv: Dictionary = Livery.normalize(Livery.DEFAULT)
	liv["rifle"] = WeaponMeshes.DEFAULT_RIFLE
	m = MechModel.new(Color.WHITE, Color.WHITE, true, liv, 4, "v3")
	m.stance = 1.0
	m.throttle = 0.6
	m.grounded = false
	m.thrust_dir = Vector3(0, 0.25, -1.0)
	m.position = Vector3(0, 6, 0)
	root.add_child(m)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, 160, 0)
	root.add_child(sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.6, 0.66, 0.72)
	env.environment.ambient_light_color = Color(0.6, 0.6, 0.65)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	root.add_child(env)
	cam = Camera3D.new()
	cam.fov = 50.0
	root.add_child(cam)
	cam.current = true
	# (the front chase: player.render_basis() * (0, 5, -30), looking back at the machine)
	if view == "front":
		cam.look_at_from_position(m.position + Vector3(0, 5, -30), m.position + Vector3(0, 7, 0))
	elif view == "side":
		cam.look_at_from_position(m.position + Vector3(-30, 7, 0), m.position + Vector3(0, 7, 0))
	elif view == "top":
		cam.look_at_from_position(m.position + Vector3(0, 34, 0.1), m.position + Vector3(0, 7, 0))
	else:
		cam.look_at_from_position(m.position + Vector3(-22, 6, -20), m.position + Vector3(0, 7, 0))
	for up in [0.0, 1.0]:
		for p in PITCH:
			for y in YAW:
				shots.append(["%s_p%d_y%d" % ["tuck" if up == 0.0 else "fire", int(p), int(y)], up, p, y])


func _process(_d: float) -> bool:
	frames += 1
	var idx := frames / 40
	var sub := frames % 40
	if idx >= shots.size():
		quit()
		return false
	var s: Array = shots[idx]
	m.arms_up = float(s[1])
	m.aim = Vector2(deg_to_rad(float(s[2])), deg_to_rad(float(s[3])))
	if sub == 39:
		get_root().get_texture().get_image().save_png(out.path_join("%s.png" % s[0]))
	return false
