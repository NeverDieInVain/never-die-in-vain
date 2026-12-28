extends Node3D
## The Grappler-class's attack cycles as the game draws them (swarm.gdshader on the swing mesh, g_swing:
## the cycle at a phase), stills from the side and from a TSF's cockpit ~12 m off, to check them
## against the Blender renders. Windowed, self-quitting:
##   godot --path . --resolution 900x600 --audio-driver Dummy res://tools/preview_grappler_attacks.tscn -- <out_dir> [cycle,cycle]

var out := "shots/grappler_attacks"
var cycles := ["swipe_r", "swipe_rm", "slam", "dash", "guard"]
var steps := 8
var f := 0
var cam: Camera3D
var mat: ShaderMaterial
var jobs := []


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	if args.size() > 1:
		cycles = Array(args[1].split(","))
	DirAccess.make_dir_recursive_absolute(out)
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/swarm.gdshader")
	var k := "grappler"
	m.set_shader_parameter("scuttle_speed", Swarm.KINDS[k]["scuttle"])
	m.set_shader_parameter("leg_height", Swarm.KINDS_MODEL[k]["leg"])
	m.set_shader_parameter("kind_k", float(Swarm.SIZE_K[k]))
	m.set_shader_parameter("stride_len", Swarm.KINDS_MODEL[k]["stride"])
	m.set_shader_parameter("body_h", Swarm.KINDS_MODEL[k]["h"])
	for sp in Swarm.SHADER_EXTRA.get(k, {}):
		m.set_shader_parameter(sp, Swarm.SHADER_EXTRA[k][sp])
	BetaMeshes.grappler_setup(m)
	m.set_shader_parameter("gait_on", 0.0)
	mat = m
	var mi := MeshInstance3D.new()
	mi.mesh = BetaMeshes.grappler()
	mi.material_override = mat if not OS.get_cmdline_user_args().has("--plain") else StandardMaterial3D.new()
	add_child(mi)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(300, 300)
	ground.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.55, 0.53, 0.48)
	ground.material_override = gm
	add_child(ground)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, -30, 0)
	add_child(sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.7, 0.75, 0.82)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.6, 0.6, 0.65)
	add_child(env)
	cam = Camera3D.new()
	add_child(cam)
	cam.current = true
	var vat := BetaMeshes.grappler_vat()
	for c in cycles:
		var ci := Vat.cycle(vat, c)
		for i in steps:
			for view in ["side", "pilot"]:
				jobs.append([c, ci, float(i) / float(steps - 1), view])


func _process(_d: float) -> void:
	f += 1
	var j := f / 3 - 1
	if j < 0:
		return
	if j >= jobs.size():
		print("saved ", out)
		get_tree().quit()
		return
	var job: Array = jobs[j]
	if f % 3 == 0:
		mat.set_shader_parameter("g_swing", Vector4(float(job[1]), float(job[2]) * (0.999 if job[0] != "guard" else 1.0), 0.0, 0.0))
		if job[3] == "side":
			cam.fov = 40.0
			cam.look_at_from_position(Vector3(-45, 9, -8), Vector3(0, 8, -3))
		else:
			cam.fov = 70.0  # (the cockpit's: a TSF's eye 17 m up, 12 m in front of it)
			cam.look_at_from_position(Vector3(0, 16.5, -24), Vector3(0, 7, 0))
	elif f % 3 == 2:
		get_viewport().get_texture().get_image().save_png(out.path_join("%s_%s_%d.png" % [job[0], job[3], int(round(float(job[2]) * 100))]))
