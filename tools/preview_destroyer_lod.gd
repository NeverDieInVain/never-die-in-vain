extends SceneTree
## The Blender Destroyer's levels of detail side by side (Vat.lod_mesh: full, mid, low; then its
## far block), galloping through the swarm shader with its VAT. A windowed run of a few seconds.
## Usage: godot --path . --resolution 1280x720 -s tools/preview_destroyer_lod.gd -- <out.png> [speed m/s]

var frames := 0
var out := "shots/destroyer_lod.png"
var mms: Array = []
var t := 0.0


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	var spd := float(args[1]) if args.size() > 1 else 44.0
	var vat := BetaMeshes.destroyer_vat()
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
	var params := {"leg_height": 2.2, "bound": 1.0, "top_speed": 56.0, "corpse_kind": 2, "detail_m": 6.0, "skin_kind": 4, "body_h": 17.0}
	for p in params:
		mat.set_shader_parameter(p, params[p])
	BetaMeshes.d_vat_material(mat)
	var meshes := [Vat.lod_mesh(vat, 0), Vat.lod_mesh(vat, 1), Vat.lod_mesh(vat, 2), BetaMeshes.destroyer_far()]
	var q := int(roundf(spd))
	for i in meshes.size():
		if meshes[i] == null:
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = meshes[i]
		mm.instance_count = 1
		mm.set_instance_transform(0, Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3((i - 1.5) * 52.0, 0, 0)))
		mm.set_instance_custom_data(0, Color(-1.0 - float(48 + 128 * 32), 0.0, float(q) * 8.0 + 1.0, 3.0))
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.material_override = mat
		mi.lod_bias = 1000.0  # (each drawn as itself: no automatic LOD on top)
		root.add_child(mi)
		var sa := (meshes[i] as ArrayMesh).surface_get_arrays(0)
		var tri: int = (sa[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3 if sa[Mesh.ARRAY_INDEX] != null else (sa[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
		print("LOD %d: %d tris" % [i, tri])
	var cam := Camera3D.new()
	cam.fov = 40.0
	root.add_child(cam)
	cam.look_at_from_position(Vector3(0, 40, -150), Vector3(0, 6, 0))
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
