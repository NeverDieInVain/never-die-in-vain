extends SceneTree
## The Kagerou standing, unarmed, in a plain grey studio: close shots for judging its surface (the bake,
## the materials, the GPT surface textures). Stands alone (no grey room). A/B: pass --k89-surf=off or
## --k89-bake=off after "--" for the same shots without them.
## Usage: godot --path . --resolution 900x900 -s tools/k89_look_shots.gd -- <out dir> [livery preset]
## Out: <dir>/look_quarter.png, look_rear.png, look_legs.png

const SHOTS := [["look_quarter", Vector3(-7, 13, -8), Vector3(0, 11, 0)], ["look_rear", Vector3(0, 12, 11), Vector3(0, 11, 0)],
	["look_legs", Vector3(-7, 5, -8), Vector3(0, 4, 0)]]

var out := "."
var m: MechModel
var cam: Camera3D
var frames := 0


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	var liv: Dictionary = Livery.normalize(Livery.DEFAULT)
	if args.size() > 1 and not String(args[1]).begins_with("--"):
		liv = Livery.preset(args[1])
	var root := Node3D.new()
	get_root().add_child(root)
	m = MechModel.new(Color.WHITE, Color.WHITE, true, liv, 4, "k89")
	m.throttle = 0.0
	m.thrust_dir = Vector3.ZERO
	m.grounded = true
	root.add_child(m)
	m.set_unarmed(true)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(400, 400)
	ground.mesh = plane
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.5, 0.5, 0.5)
	ground.material_override = gm
	root.add_child(ground)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, -35, 0)
	sun.shadow_enabled = true
	root.add_child(sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.6, 0.6, 0.62)
	env.environment.ambient_light_color = Color(0.62, 0.62, 0.66)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	root.add_child(env)
	cam = Camera3D.new()
	cam.fov = 45.0
	root.add_child(cam)
	cam.current = true


func _process(_d: float) -> bool:
	frames += 1
	var idx := (frames - 30) / 6
	if frames < 30:
		return false
	if idx >= SHOTS.size():
		quit()
		return false
	var s: Array = SHOTS[idx]
	if (frames - 30) % 6 == 0:
		cam.look_at_from_position(s[1], s[2])
	if (frames - 30) % 6 == 5:
		get_root().get_texture().get_image().save_png(out.path_join("%s.png" % s[0]))
	return false
