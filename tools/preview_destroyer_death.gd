extends SceneTree
## The Destroyer's death and its corpse swap, as the swarm draws them (Swarm._corpse / _settle_list):
## four Destroyers (the corpse variants 0..3) fall at FALL_T; each plays its baked death on the live
## VAT mesh (INSTANCE_CUSTOM (1 + pose, sd, 1 + fall time, ph)), at FALL_T + the settle time
## (Swarm._settle_d: the death's length + 0.1) goes into its prebuilt corpse (BetaMeshes.corpse_variant)
## with the same data, and at FALL_T + DEAD_FADE_T + 0.1 is written settled (z = 0). Saves
## <dir>/<tag>_<t>.png at the times in SHOT_T (just before / after the swap among them).
## Usage: godot --path . --audio-driver Dummy --resolution 1600x900 -s tools/preview_destroyer_death.gd -- <dir> [tag]
## A short windowed run (~12 s) that quits itself; its window never takes focus.

const FALL_T := 1.0
const SHOT_T := [0.9, 1.6, 2.6, 3.4, 3.55, 3.65, 3.8, 5.0, 7.0]
var dir := "shots/ddeath"
var tag := "x"
var mat: ShaderMaterial
var mms: Array = []
var mis: Array = []
var dmat: ShaderMaterial
var corpses: Array = []
var live: ArrayMesh
var t := 0.0
var shot := 0
var settle_t := 2.6
var swapped := false
var settled := false
var cam: Camera3D


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		dir = args[0]
	if args.size() > 1:
		tag = args[1]
	DirAccess.make_dir_recursive_absolute(dir)
	get_root().set_flag(Window.FLAG_NO_FOCUS, true)
	var vat := BetaMeshes.destroyer_vat()
	settle_t = maxf(1.0, float(vat.get("info", {}).get("death_t", 2.5)) + 0.1)
	live = vat["mesh"]
	var root := Node3D.new()
	get_root().add_child(root)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, -30, 0)
	root.add_child(sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.62, 0.68, 0.74)
	env.environment.ambient_light_color = Color(0.55, 0.55, 0.6)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	root.add_child(env)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(2000, 2000)
	ground.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.36, 0.33, 0.28)
	ground.material_override = gm
	root.add_child(ground)
	var src := (load("res://shaders/swarm.gdshader") as Shader).code
	src = src.replace("#include \"res://shaders/height.gdshaderinc\"", "const vec2 origin_xz = vec2(0.0);\nfloat terrain_height(vec2 p) { return 0.0; }")
	var sh := Shader.new()
	sh.code = src
	mat = ShaderMaterial.new()
	mat.shader = sh
	for p in Swarm.SHADER_EXTRA["destroyer"]:
		mat.set_shader_parameter(p, Swarm.SHADER_EXTRA["destroyer"][p])
	mat.set_shader_parameter("leg_height", 2.2)
	mat.set_shader_parameter("body_h", 17.0)
	BetaMeshes.d_vat_material(mat)
	dmat = mat.duplicate() as ShaderMaterial  # (Swarm: the corpse chunks' copy of the kind's material)
	dmat.set_shader_parameter("corpse_kind", 4)
	RenderingServer.global_shader_parameter_set("beta_look", 1.0)
	for v in 4:
		corpses.append(BetaMeshes.corpse_variant("destroyer", v))
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = live
		mm.instance_count = 1
		mm.set_instance_transform(0, Transform3D(Basis(Vector3.UP, 0.5), Vector3(-66.0 + v * 44.0, 0, 0)))
		mm.set_instance_custom_data(0, Color(0.0, 0.0, 0.0, 3.0 + v))
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.material_override = mat
		mi.lod_bias = 1000.0
		root.add_child(mi)
		mms.append(mm)
		mis.append(mi)
	cam = Camera3D.new()
	cam.near = 0.5
	cam.far = 4000.0
	cam.fov = 40.0
	root.add_child(cam)
	cam.current = true
	cam.look_at_from_position(Vector3(0, 70, 150), Vector3(0, 2, 0))


func _process(d: float) -> bool:
	t += d
	RenderingServer.global_shader_parameter_set("beta_t", t)
	for v in 4:
		var mm: MultiMesh = mms[v]
		if t >= FALL_T and not swapped and mm.get_instance_custom_data(0).r < 0.5:
			mm.set_instance_custom_data(0, Color(1.0 + float(v % 3), 0.3 + 0.1 * v, 1.0 + FALL_T, 3.0 + v))
		if t >= FALL_T + settle_t and not swapped:
			mm.mesh = corpses[v]
			(mis[v] as MultiMeshInstance3D).material_override = dmat
		if t >= FALL_T + Swarm.DEAD_FADE_T + 0.1 and not settled:
			var data := mm.get_instance_custom_data(0)
			data.b = 0.0
			mm.set_instance_custom_data(0, data)
	if t >= FALL_T + settle_t:
		swapped = true
	if t >= FALL_T + Swarm.DEAD_FADE_T + 0.1:
		settled = true
	if shot < SHOT_T.size() and t >= float(SHOT_T[shot]):
		get_root().get_texture().get_image().save_png("%s/%s_%05.2f.png" % [dir, tag, t])
		shot += 1
	if shot >= SHOT_T.size():
		print("DEATH shots -> ", dir, " (swap at ", FALL_T + settle_t, " s)")
		quit()
	return false
