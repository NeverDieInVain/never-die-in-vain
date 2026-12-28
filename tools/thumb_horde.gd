extends Node3D
## Thumbnail cutout: a BETA horde charging the camera (Tank-class, Grapplers, Destroyers, a few Laser-class at the back),
## drawn as the swarm draws them (their shaders, VATs and textures, the terrain taken out), on a transparent background.
## Windowed, self-quitting; run as a scene (the models read the Game autoload):
##   godot --path . --resolution 2560x1440 --audio-driver Dummy res://tools/thumb_horde.tscn -- <out_dir> [yaw_deg] [seed]
## -> <out_dir>/cut_horde.png

var out := "shots/thumb_cutouts"
var frames := 0
var cam: Camera3D
var yaw := 180.0
var rng := RandomNumberGenerator.new()


func _mat(k: String) -> ShaderMaterial:
	var src: String = (load("res://shaders/swarm.gdshader") as Shader).code
	src = src.replace("#include \"res://shaders/height.gdshaderinc\"", "uniform vec2 origin_xz;\nfloat terrain_height(vec2 p) { return 0.0; }")
	var sh := Shader.new()
	sh.code = src
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("scuttle_speed", Swarm.KINDS[k]["scuttle"])
	m.set_shader_parameter("leg_height", Swarm.KINDS_MODEL[k]["leg"])
	m.set_shader_parameter("kind_k", float(Swarm.SIZE_K.get(k, 1.0)))
	m.set_shader_parameter("stride_len", Swarm.KINDS_MODEL[k]["stride"])
	m.set_shader_parameter("body_h", Swarm.KINDS_MODEL[k]["h"])
	for sp in Swarm.SHADER_EXTRA.get(k, {}):
		m.set_shader_parameter(sp, Swarm.SHADER_EXTRA[k][sp])
	match k:
		"tank":
			BetaMeshes.tank_setup(m)
			m.set_shader_parameter("tank_speed", Swarm.KINDS[k]["speed"])
		"destroyer":
			BetaMeshes.d_vat_material(m)
		"laser":
			BetaMeshes.laser_setup(m)
		"grappler":
			BetaMeshes.grappler_setup(m)
	return m


## n of a kind scattered over the wedge in front of the camera, z0..z1 m away, each with its custom data.
func _kind(k: String, mesh: Mesh, n: int, z0: float, z1: float, spread: float, custom: Callable) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = n
	for i in n:
		var z := rng.randf_range(z0, z1)
		var x := rng.randf_range(-1.0, 1.0) * (spread + z * 0.75)
		var b := Basis(Vector3.UP, deg_to_rad(yaw + rng.randf_range(-14.0, 14.0)))
		mm.set_instance_transform(i, Transform3D(b, Vector3(x, 0, z)))
		mm.set_instance_custom_data(i, custom.call(i))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = _mat(k)
	mi.custom_aabb = AABB(Vector3(-400, -10, -10), Vector3(800, 80, 500))
	add_child(mi)


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	if args.size() > 1:
		yaw = float(args[1])
	rng.seed = int(args[2]) if args.size() > 2 else 77
	DirAccess.make_dir_recursive_absolute(out)
	get_viewport().transparent_bg = true
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-34, 160, 0)
	sun.light_energy = 1.0
	sun.shadow_enabled = true
	add_child(sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_CLEAR_COLOR
	env.environment.ambient_light_color = Color(0.6, 0.66, 0.74)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_energy = 0.85
	env.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	add_child(env)
	cam = Camera3D.new()
	cam.fov = 44.0
	cam.far = 2000.0
	add_child(cam)
	cam.current = true
	# (custom data as Swarm writes it alive: w the seed; a Destroyer's z its gallop clock, x its packed gait)
	_kind("tank", BetaMeshes.tank(), 520, 12.0, 320.0, 4.0, func(i): return Color(0, 0, 0, rng.randf()))
	_kind("grappler", BetaMeshes.grappler(), 22, 45.0, 300.0, 6.0, func(i): return Color(0, 0, 0, rng.randf()))
	_kind("destroyer", BetaMeshes.destroyer(), 9, 70.0, 300.0, 8.0, func(i): return Color(-1.0, 0, 30.0 * 8.0 + rng.randf() * 7.0, rng.randf()))
	_kind("laser", BetaMeshes.laser(), 8, 300.0, 380.0, 40.0, func(i): return Color(0, 0, 0, rng.randf()))


func _process(_d: float) -> void:
	frames += 1
	RenderingServer.global_shader_parameter_set("beta_t", 10.0 + frames / 60.0)
	if frames == 40:
		cam.look_at_from_position(Vector3(0, 16.0, -12.0), Vector3(0, 0.0, 110.0))
	if frames == 52:
		get_viewport().get_texture().get_image().save_png(out.path_join("cut_horde.png"))
		print("saved ", out)
		get_tree().quit()
