extends Node3D
## Thumbnail cutouts: the F-4J (the game's default kit) and a Laser-class mid-irradiation (braced, eyes up and
## flaring), each alone on a transparent background, from a low front quarter. For YouTube thumbnails.
## Windowed, self-quitting; run as a scene (the models read the Game autoload):
##   godot --path . --resolution 1600x1600 --audio-driver Dummy res://tools/thumb_cutouts.tscn -- <out_dir> [tsf_yaw_deg] [laser_yaw_deg]
## -> <out_dir>/cut_f4.png, <out_dir>/cut_laser.png

var out := "shots/thumb_cutouts"
var frames := 0
var cam: Camera3D
var tsf: MechModel
var laser: MultiMeshInstance3D
var tsf_yaw := -25.0
var laser_yaw := 30.0


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	if args.size() > 1:
		tsf_yaw = float(args[1])
	if args.size() > 2:
		laser_yaw = float(args[2])
	DirAccess.make_dir_recursive_absolute(out)
	get_viewport().transparent_bg = true
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-38, 150, 0)
	sun.light_energy = 1.25
	sun.shadow_enabled = true
	add_child(sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_CLEAR_COLOR
	env.environment.ambient_light_color = Color(0.62, 0.68, 0.78)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_energy = 0.75
	env.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	add_child(env)
	cam = Camera3D.new()
	cam.fov = 30.0
	add_child(cam)
	cam.current = true
	tsf = MechModel.new(Color.WHITE, Color.WHITE, true, Livery.normalize(Livery.DEFAULT), 4, "f4")
	tsf.throttle = 0.0
	tsf.thrust_dir = Vector3.ZERO
	tsf.grounded = true
	tsf.rotation.y = deg_to_rad(tsf_yaw)
	add_child(tsf)
	# The Laser-class as the swarm draws it (its shader, VAT and texture), the terrain taken out.
	var src: String = (load("res://shaders/swarm.gdshader") as Shader).code
	src = src.replace("#include \"res://shaders/height.gdshaderinc\"", "uniform vec2 origin_xz;\nfloat terrain_height(vec2 p) { return 0.0; }")
	var sh := Shader.new()
	sh.code = src
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("scuttle_speed", Swarm.KINDS_MODEL["laser"]["scuttle"])
	m.set_shader_parameter("leg_height", Swarm.KINDS_MODEL["laser"]["leg"])
	m.set_shader_parameter("kind_k", float(Swarm.SIZE_K["laser"]))
	m.set_shader_parameter("stride_len", Swarm.KINDS_MODEL["laser"]["stride"])
	m.set_shader_parameter("body_h", Swarm.KINDS_MODEL["laser"]["h"])
	for sp in Swarm.SHADER_EXTRA["laser"]:
		m.set_shader_parameter(sp, Swarm.SHADER_EXTRA["laser"][sp])
	BetaMeshes.laser_setup(m)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = BetaMeshes.laser()
	mm.instance_count = 1
	mm.set_instance_transform(0, Transform3D(Basis(Vector3.UP, deg_to_rad(laser_yaw)), Vector3.ZERO))
	mm.set_instance_custom_data(0, Color(-(1.0 + 7.0), 0.0, 0.0, 0.37))  # firing since beta_t 7 (held, flaring)
	laser = MultiMeshInstance3D.new()
	laser.multimesh = mm
	laser.material_override = m
	laser.custom_aabb = AABB(Vector3(-10, -2, -10), Vector3(20, 20, 20))
	add_child(laser)
	laser.visible = false


func _process(_d: float) -> void:
	frames += 1
	RenderingServer.global_shader_parameter_set("beta_t", 10.0)
	if frames == 40:
		# the F-4J: a low front quarter, looking up at it
		cam.look_at_from_position(Vector3(0, 3.0, -62), Vector3(0, 10.0, 0))
	if frames == 50:
		get_viewport().get_texture().get_image().save_png(out.path_join("cut_f4.png"))
		tsf.visible = false
		laser.visible = true
		cam.look_at_from_position(Vector3(0, 1.6, -21), Vector3(0, 3.2, 0))
	if frames == 60:
		get_viewport().get_texture().get_image().save_png(out.path_join("cut_laser.png"))
		print("saved ", out)
		get_tree().quit()
