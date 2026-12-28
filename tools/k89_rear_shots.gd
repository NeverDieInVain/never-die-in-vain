extends Node3D
## The Kagerou from behind, unarmed, in a plain grey studio, for the cockpit-eject design (where the
## block would leave through the back). A scene, so the Game autoload is there (MechModel needs it).
##   godot --path . --resolution 1100x1100 --position 1900,600 --audio-driver Dummy res://tools/k89_rear_shots.tscn -- <out dir>
## Out: <dir>/rear_full.png, rear_quarter_high.png, rear_torso_close.png, side.png. Quits by itself.

const SHOTS := [
	["rear_full", Vector3(0, 11, 30), Vector3(0, 9.5, 0), 45.0],
	["rear_quarter_high", Vector3(-13, 19, 15), Vector3(0, 12, 0), 45.0],
	["rear_torso_close", Vector3(0, 13.5, 9.5), Vector3(0, 12.5, 0), 50.0],
	["side", Vector3(-26, 11, 0), Vector3(0, 9.5, 0), 45.0],
]

var out := "."
var cam: Camera3D
var frames := 0


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	var m := MechModel.new(Color.WHITE, Color.WHITE, true, Livery.normalize(Livery.DEFAULT), 4, "k89")
	m.throttle = 0.0
	m.thrust_dir = Vector3.ZERO
	m.grounded = true
	add_child(m)
	m.set_unarmed(true)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(400, 400)
	ground.mesh = plane
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.5, 0.5, 0.5)
	ground.material_override = gm
	add_child(ground)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 145, 0)
	sun.shadow_enabled = true
	add_child(sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.6, 0.6, 0.62)
	env.environment.ambient_light_color = Color(0.62, 0.62, 0.66)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	add_child(env)
	cam = Camera3D.new()
	add_child(cam)
	cam.current = true


func _process(_d: float) -> void:
	frames += 1
	if frames < 30:
		return
	var idx := (frames - 30) / 6
	if idx >= SHOTS.size():
		get_tree().quit()
		return
	var s: Array = SHOTS[idx]
	if (frames - 30) % 6 == 0:
		cam.fov = float(s[3])
		cam.look_at_from_position(s[1], s[2])
	if (frames - 30) % 6 == 5:
		get_viewport().get_texture().get_image().save_png(out.path_join("%s.png" % s[0]))
		print("saved ", s[0])
