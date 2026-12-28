extends SceneTree
## The Laser-class v2 through the swarm's own shader (its VAT cycles, texture, LODs, corpses, the eyes'
## flare), on flat ground, in one windowed run: close views, the eyes, walking, firing (and its flare at
## range), dying, the corpses, a group, a far crowd (low LOD + far blocks). --laser-vat=off: the rig-0
## leg swing instead. (The same harness as tools/preview_tank_v2.gd.)
## Usage: godot --path . --resolution 1280x720 --audio-driver Dummy -s tools/preview_laser_v2.gd -- <out dir>
##   <out>/<shot>.png; quits itself. PREVIEW_ONLY=<shot>: just that one.
## --bench: then a dense Laser-class crowd (400, 15-400 m, vsync off) drawn v1 (the first overhaul's
## procedural mesh) and v2 (the VAT): BENCH lines, the frame, GPU and CPU render time (ms).

var out := "shots/laser_v2"
var cam: Camera3D
var top: Node3D
var shader: Shader
var shots: Array = []
var si := -1
var wait := 0
var nodes: Array = []
var bt := 0.0
var bench := false
var bi := -1
var bn := 0
var bacc := [0.0, 0.0, 0.0]
const BENCH := ["v1", "v2"]
const B_WARM := 40
const B_N := 240


func _init() -> void:
	for a in OS.get_cmdline_user_args():
		if not a.begins_with("--"):
			out = a
	bench = OS.get_cmdline_user_args().has("--bench")
	DirAccess.make_dir_recursive_absolute(out)
	top = Node3D.new()
	get_root().add_child(top)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, 200, 0)
	top.add_child(sun)
	var sd := Basis.from_euler(sun.rotation).z
	RenderingServer.global_shader_parameter_set("beta_sun", Vector4(sd.x, sd.y, sd.z, 1.0))
	RenderingServer.global_shader_parameter_set("beta_look", 1.0)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.5, 0.52, 0.55)
	env.environment.ambient_light_color = Color(0.55, 0.55, 0.6)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	top.add_child(env)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(3000, 3000)
	ground.mesh = plane
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.36, 0.33, 0.27)
	ground.material_override = gm
	top.add_child(ground)
	cam = Camera3D.new()
	cam.far = 4000.0
	top.add_child(cam)
	cam.current = true
	var src: String = (load("res://shaders/swarm.gdshader") as Shader).code
	src = src.replace("#include \"res://shaders/height.gdshaderinc\"", "uniform vec2 origin_xz;\nfloat terrain_height(vec2 p) { return 0.0; }")
	shader = Shader.new()
	shader.code = src
	shots = [
		["front", Vector3(0, 2.0, -9.0), Vector3(0, 1.8, 0), 50.0, _one.bind(0.0, 0.0), 20],
		["three_q", Vector3(-5.6, 2.9, -6.6), Vector3(0, 1.8, 0), 50.0, _one.bind(0.0, 0.0), 23],
		["eyes", Vector3(-0.7, 3.2, -2.6), Vector3(0, 3.0, -0.2), 50.0, _one.bind(0.0, 0.0), 17],
		["walk", Vector3(-5.6, 2.9, -6.6), Vector3(0, 1.8, 0), 50.0, _one.bind(-4.0, 0.0), 13],
		["fire", Vector3(-4.6, 2.4, -6.6), Vector3(0, 2.2, 0), 50.0, _one.bind(0.0, 1.0), 175],
		["fire_eyes", Vector3(-0.7, 3.4, -2.8), Vector3(0, 3.1, -0.2), 50.0, _one.bind(0.0, 1.0), 175],
		["fire_far", Vector3(0, 6.0, -150.0), Vector3(0, 2.0, 0), 20.0, _one.bind(0.0, 1.0), 175],
		["dying", Vector3(-5.0, 3.0, -6.0), Vector3(0, 1.2, 0.4), 50.0, _dying, 14],
		["corpses", Vector3(0, 8.0, -12.0), Vector3(0, 0, 8.0), 60.0, _corpses, 30],
		["group", Vector3(-3.0, 3.8, -16.0), Vector3(0, 2.0, 6.0), 45.0, _group, 60],
		["crowd_far", Vector3(0, 30.0, -160.0), Vector3(0, 0.0, 120.0), 40.0, _crowd, 10],
	]
	var only := OS.get_environment("PREVIEW_ONLY")
	if only != "":
		shots = shots.filter(func(s): return s[0] == only)


func _mat(dead: bool, v1 := false) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = shader
	m.set_shader_parameter("body_h", 3.6)
	m.set_shader_parameter("leg_height", 0.6)
	m.set_shader_parameter("scuttle_speed", 2.0)
	m.set_shader_parameter("stride_len", 0.2)
	m.set_shader_parameter("skin_kind", 5)
	m.set_shader_parameter("corpse_kind", 4 if dead else 3)
	m.set_shader_parameter("mouth_at", Vector4(0, 0, 0, 0))
	if not v1:
		BetaMeshes.laser_setup(m)
	return m


func _mm(mesh: Mesh, mat: Material, xfs: Array, custom: Array, lod_bias := 1.0) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = xfs.size()
	for i in xfs.size():
		mm.set_instance_transform(i, xfs[i])
		mm.set_instance_custom_data(i, custom[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.lod_bias = lod_bias
	top.add_child(mmi)
	nodes.append(mmi)


## One live Laser-class: z -(walking speed) or 0; fire 1: irradiating from now.
func _one(z: float, fire: float) -> void:
	var x := -(1.0 + bt) if fire > 0.5 else 0.0
	_mm(BetaMeshes.laser(), _mat(false), [Transform3D(Basis(), Vector3.ZERO)], [Color(x, 0, z, 3.0)])


func _dying() -> void:
	_mm(BetaMeshes.laser(), _mat(false), [Transform3D(Basis(), Vector3.ZERO)], [Color(1.0, 0.3, 1.0 + bt, 3.0)])


func _corpses() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	for v in 4:
		var xs := []
		var cs := []
		for i in 2:
			xs.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU), Vector3(-9 + v * 6 + rng.randf_range(-0.5, 0.5), 0, 3 + i * 7)))
			cs.append(Color(1.0, rng.randf(), 0.0, float(i)))
		_mm(BetaMeshes.corpse_variant("laser", v), _mat(true), xs, cs)


## A group: some standing, some walking, two firing.
func _group() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var xs := []
	var cs := []
	for i in 9:
		xs.append(Transform3D(Basis(Vector3.UP, PI + rng.randf_range(-0.4, 0.4)), Vector3(rng.randf_range(-9, 9), 0, rng.randf_range(0, 14))))
		var x := -(1.0 + bt) if i % 4 == 1 else 0.0
		cs.append(Color(x, 0, -4.0 if i % 3 == 0 else 0.0, float(i)))
	_mm(BetaMeshes.laser(), _mat(false), xs, cs)


func _crowd() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var tx := []
	var tc := []
	for i in 80:
		tx.append(Transform3D(Basis(Vector3.UP, PI + rng.randf_range(-0.3, 0.3)), Vector3(rng.randf_range(-60, 60), 0, rng.randf_range(0, 200))))
		tc.append(Color(-(1.0 + bt) if i % 7 == 0 else 0.0, 0, -4.0, float(i)))
	_mm(MeshLod.with_mid(BetaMeshes.laser(), 0.45, 0.6), _mat(false), tx, tc, 0.0001)
	var fx := []
	var fc := []
	for i in 120:
		fx.append(Transform3D(Basis(Vector3.UP, PI), Vector3(rng.randf_range(-200, 200), 0, rng.randf_range(260, 900))))
		fc.append(Color(-(1.0 + bt) if i % 9 == 0 else 0.0, 0, 0, float(i)))
	_mm(BetaMeshes.laser_far(), _mat(false), fx, fc)


func _bench_build(kind: String) -> void:
	for n in nodes:
		n.queue_free()
	nodes.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var near := []
	var nc := []
	for i in 400:
		var z := 15.0 + pow(rng.randf(), 1.6) * 385.0
		near.append(Transform3D(Basis(Vector3.UP, PI + rng.randf_range(-0.3, 0.3)), Vector3(rng.randf_range(-0.6, 0.6) * (40.0 + z), 0, z)))
		nc.append(Color(-(1.0 + bt) if i % 10 == 0 else 0.0, 0, -4.0 if i % 2 == 0 else 0.0, float(i)))
	var mesh: Mesh
	if kind == "v1":
		mesh = MeshLod.with_mid(BetaMeshes.laser_v1(), 0.45, 0.6)
	else:
		mesh = MeshLod.with_mid(BetaMeshes.laser(), 0.45, 0.6)
	_mm(mesh, _mat(false, kind == "v1"), near, nc)
	cam.fov = 60.0
	cam.look_at_from_position(Vector3(0, 6.0, -10.0), Vector3(0, 2.0, 80.0))


func _bench_step() -> bool:
	if bi < 0 or bn >= B_WARM + B_N:
		if bi >= 0:
			print("BENCH %s: frame %.2f ms, gpu %.2f ms, cpu %.2f ms (400 Laser-class, %d frames)" % [BENCH[bi], bacc[0] / B_N * 1000.0, bacc[1] / B_N, bacc[2] / B_N, B_N])
		bi += 1
		if bi >= BENCH.size():
			return true
		_bench_build(BENCH[bi])
		bn = 0
		bacc = [0.0, 0.0, 0.0]
		return false
	bn += 1
	if bn > B_WARM:
		var vp := get_root().get_viewport_rid()
		bacc[0] += _last_d
		bacc[1] += RenderingServer.viewport_get_measured_render_time_gpu(vp)
		bacc[2] += RenderingServer.viewport_get_measured_render_time_cpu(vp)
	return false


var _last_d := 0.0


func _process(d: float) -> bool:
	bt += d
	_last_d = d
	RenderingServer.global_shader_parameter_set("beta_t", bt)
	if si >= shots.size() and bench:
		if bi < 0:
			DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
			RenderingServer.viewport_set_measure_render_time(get_root().get_viewport_rid(), true)
		if _bench_step():
			quit()
		return false
	if wait > 0:
		wait -= 1
		return false
	if si >= 0:
		var img := get_root().get_texture().get_image()
		var path := out.path_join("%s.png" % shots[si][0])
		img.save_png(path)
		print("saved ", path)
	si += 1
	if si >= shots.size():
		if not bench:
			quit()
		return false
	for n in nodes:
		n.queue_free()
	nodes.clear()
	var s: Array = shots[si]
	(s[4] as Callable).call()
	cam.fov = s[3]
	cam.look_at_from_position(s[1], s[2])
	wait = int(s[5])
	return false
