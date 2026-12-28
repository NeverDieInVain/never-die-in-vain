extends SceneTree
## The Grappler-class's levels of detail side by side, left to right on screen (Vat.lod_mesh: the full
## mesh and each LOD; then its far stand-in), idling through the swarm shader with its VAT, as tools/preview_destroyer_lod.gd. A
## windowed run of a few seconds. LOD_DIST: the camera's distance (m, default 150: past the texture's
## fade, as the LODs are seen in the game); LOD_SPACING: between them (default 34 m).
## Usage: godot --path . --resolution 1280x720 -s tools/preview_grappler_lod.gd -- <out.png>

var frames := 0
var out := "shots/grappler_lod.png"
var t := 0.0


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	var dist := float(OS.get_environment("LOD_DIST")) if OS.get_environment("LOD_DIST") != "" else 110.0
	var gap := float(OS.get_environment("LOD_SPACING")) if OS.get_environment("LOD_SPACING") != "" else 27.0
	var vat := BetaMeshes.grappler_vat()
	var root := Node3D.new()
	get_root().add_child(root)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 30, 0)
	root.add_child(sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.6, 0.66, 0.72)
	env.environment.ambient_light_color = Color(0.6, 0.6, 0.65)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	root.add_child(env)
	var src := (load("res://shaders/swarm.gdshader") as Shader).code
	src = src.replace("#include \"res://shaders/height.gdshaderinc\"", "const vec2 origin_xz = vec2(0.0);\nfloat terrain_height(vec2 p) { return 0.0; }")
	var sh := Shader.new()
	sh.code = src
	var mat := ShaderMaterial.new()
	mat.shader = sh
	var params := {"rig": 2, "corpse_kind": 1, "detail_m": 5.0, "skin_kind": 3, "leg_height": 3.9, "body_h": 15.6}
	for p in params:
		mat.set_shader_parameter(p, params[p])
	BetaMeshes.grappler_setup(mat)
	var meshes := []
	for l in 8:
		var lm := Vat.lod_mesh(vat, l)
		if lm == null:
			break
		meshes.append(lm)
	meshes.append(BetaMeshes.grappler_far())
	for i in meshes.size():
		if meshes[i] == null:
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = meshes[i]
		mm.instance_count = 1
		mm.set_instance_transform(0, Transform3D(Basis(Vector3.UP, PI + 0.6), Vector3((0.5 * (meshes.size() - 1) - i) * gap, 0, 0)))
		mm.set_instance_custom_data(0, Color(0.0, 0.0, 0.0, 3.0 + i))
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.material_override = mat
		mi.lod_bias = 1000.0  # (each drawn as itself: no automatic LOD on top)
		root.add_child(mi)
		print("LOD %d: %d tris" % [i, (meshes[i] as ArrayMesh).get_faces().size() / 3])
	var cam := Camera3D.new()
	cam.fov = 40.0
	root.add_child(cam)
	cam.look_at_from_position(Vector3(0, dist * 0.25, -dist), Vector3(0, 6, 0))
	cam.current = true


func _process(d: float) -> bool:
	t += d
	RenderingServer.global_shader_parameter_set("beta_t", t)
	frames += 1
	if frames == 40:
		get_root().get_texture().get_image().save_png(out)
		print("saved ", out)
		quit()
	return false
