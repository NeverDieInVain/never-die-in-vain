extends SceneTree
## The Soldier-class v2 through the swarm's own shader (its VAT cycles, texture, LODs, corpses), on flat
## ground, in one windowed run: close views, the head, scuttling, the strike, climbing, searching, dying,
## the corpses, a swarm, a far crowd (low LOD + far blocks), a puppet's gape. --soldier-vat=off: the
## rig-0 gait instead. (The same harness as tools/preview_laser_v2.gd.)
## Usage: godot --path . --resolution 1280x720 --audio-driver Dummy -s tools/preview_soldier_v2.gd -- <out dir>
##   <out>/<shot>.png; quits itself. PREVIEW_ONLY=<shot>: just that one.
## --bench: then a dense Soldier-class crowd (600, 15-400 m, vsync off) drawn old (the pre-overhaul
## builder, the rig-0 gait) and v2 (the VAT): BENCH lines, the frame, GPU and CPU render time (ms).

var out := "shots/soldier_v2"
var cam: Camera3D
var top: Node3D
var shader: Shader
var shots: Array = []
var si := -1
var wait := 0
var nodes: Array = []
var bt := 10.0
var bench := false
var bi := -1
var bn := 0
var bacc := [0.0, 0.0, 0.0]
const BENCH := ["old", "v2"]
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
		["front", Vector3(0, 1.7, -7.6), Vector3(0, 1.35, 0), 50.0, _one.bind(4), 20],
		["three_q", Vector3(-5.0, 2.4, -5.6), Vector3(0, 1.3, 0), 50.0, _one.bind(4), 23],
		["side", Vector3(-7.6, 1.6, 0.0), Vector3(0, 1.35, 0.1), 50.0, _one.bind(4), 20],
		["head", Vector3(-0.8, 2.45, -2.3), Vector3(0, 2.3, -0.5), 50.0, _one.bind(4), 17],
		["run", Vector3(-5.0, 2.4, -5.6), Vector3(0, 1.3, 0), 50.0, _one.bind(0), 13],
		["strike", Vector3(-4.0, 2.4, -4.8), Vector3(0, 1.7, -0.3), 50.0, _one.bind(1), 31],
		["climb", Vector3(-5.6, 2.6, 1.8), Vector3(0, 1.8, -1.0), 45.0, _one.bind(2), 22],
		["dying", Vector3(-4.0, 2.6, -4.6), Vector3(0, 0.8, 0.0), 50.0, _dying, 14],
		["corpses", Vector3(0, 7.0, -10.0), Vector3(0, 0, 6.0), 60.0, _corpses, 30],
		["puppet", Vector3(0.0, 2.25, -2.0), Vector3(0, 2.1, -0.6), 50.0, _puppet, 20],
		["swarm", Vector3(-3.0, 3.4, -12.0), Vector3(0, 1.4, 6.0), 45.0, _group, 60],
		["crowd_far", Vector3(0, 30.0, -160.0), Vector3(0, 0.0, 120.0), 40.0, _crowd, 10],
	]
	var only := OS.get_environment("PREVIEW_ONLY")
	if only != "":
		shots = shots.filter(func(s): return s[0] == only)


func _mat(dead: bool, old := false) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = shader
	m.set_shader_parameter("body_h", 2.8)
	m.set_shader_parameter("leg_height", 0.35)
	m.set_shader_parameter("scuttle_speed", 13.0)
	m.set_shader_parameter("stride_len", 0.3)
	m.set_shader_parameter("skin_kind", 2)
	m.set_shader_parameter("corpse_kind", 4 if dead else 0)
	m.set_shader_parameter("mouth_at", Vector4(0, 1.98, -0.35, 0.3))
	if not old:
		BetaMeshes.soldier_setup(m)
		m.set_shader_parameter("soldier_speed", Swarm.KINDS["warrior"]["speed"])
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


func _code(lv: int) -> float:
	return BetaMeshes.anim_x(lv, lv, bt - 2.0) if lv > 0 else 0.0


## One live Soldier-class at anim level lv (0 moving, 1 strike, 2 climb, 3 search).
func _one(lv: int) -> void:
	_mm(BetaMeshes.warrior(), _mat(false), [Transform3D(Basis(), Vector3.ZERO)], [Color(_code(lv), 0, 0, 2.0)])
	if lv == 2:
		var hull := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(6.0, 2.9, 2.4)
		hull.mesh = bm
		hull.position = Vector3(0, 1.45, -2.45)
		top.add_child(hull)
		nodes.append(hull)


func _dying() -> void:
	_mm(BetaMeshes.warrior(), _mat(false), [Transform3D(Basis(), Vector3.ZERO)], [Color(1.0, 0.3, 1.0 + bt - 0.6, 2.0)])


func _corpses() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	for v in 4:
		var xs := []
		var cs := []
		for i in 2:
			xs.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU), Vector3(-7.5 + v * 5 + rng.randf_range(-0.5, 0.5), 0, 2 + i * 6)))
			cs.append(Color(1.0, rng.randf(), 0.0, float(i)))
		_mm(BetaMeshes.corpse_variant("warrior", v), _mat(true), xs, cs)


func _puppet() -> void:
	var m := _mat(false)
	m.set_shader_parameter("w_puppet", 1.0)
	m.set_shader_parameter("w_gape", 0.9)
	_mm(BetaMeshes.warrior(), m, [Transform3D(Basis(), Vector3.ZERO)], [Color(0, 0, 0, 1.0)])


## A swarm: most scuttling, some shambling, some reaching and biting, a couple searching.
func _group() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var xs := []
	var cs := []
	for i in 14:
		xs.append(Transform3D(Basis(Vector3.UP, PI + rng.randf_range(-0.5, 0.5)), Vector3(rng.randf_range(-8, 8), 0, rng.randf_range(0, 16))))
		var lv := 1 if i % 5 == 1 else (3 if i % 6 == 2 else 0)
		cs.append(Color(_code(lv), 0, 0, float(i)))
	_mm(MeshLod.with_mid(BetaMeshes.warrior(), 0.35, 0.35), _mat(false), xs, cs)


func _crowd() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var tx := []
	var tc := []
	for i in 120:
		tx.append(Transform3D(Basis(Vector3.UP, PI + rng.randf_range(-0.3, 0.3)), Vector3(rng.randf_range(-60, 60), 0, rng.randf_range(0, 200))))
		tc.append(Color(0, 0, 0, float(i)))
	_mm(MeshLod.with_mid(BetaMeshes.warrior(), 0.35, 0.35), _mat(false), tx, tc, 0.0001)
	var fx := []
	var fc := []
	for i in 200:
		fx.append(Transform3D(Basis(Vector3.UP, PI), Vector3(rng.randf_range(-200, 200), 0, rng.randf_range(260, 900))))
		fc.append(Color(0, 0, 0, float(i)))
	_mm(BetaMeshes.soldier_far(), _mat(false), fx, fc)


func _bench_build(kind: String) -> void:
	for n in nodes:
		n.queue_free()
	nodes.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var near := []
	var nc := []
	for i in 600:
		var z := 15.0 + pow(rng.randf(), 1.6) * 385.0
		near.append(Transform3D(Basis(Vector3.UP, PI + rng.randf_range(-0.3, 0.3)), Vector3(rng.randf_range(-0.6, 0.6) * (40.0 + z), 0, z)))
		nc.append(Color(_code(1) if i % 10 == 0 else 0.0, 0, 0, float(i)))
	var mesh: Mesh
	if kind == "old":
		mesh = MeshLod.with_mid(load("res://scripts/beta_meshes_old.gd").warrior(), 0.35, 0.35)
	else:
		mesh = MeshLod.with_mid(BetaMeshes.warrior(), 0.35, 0.35)
	_mm(mesh, _mat(false, kind == "old"), near, nc)
	cam.fov = 60.0
	cam.look_at_from_position(Vector3(0, 6.0, -10.0), Vector3(0, 2.0, 80.0))


func _bench_step() -> bool:
	if bi < 0 or bn >= B_WARM + B_N:
		if bi >= 0:
			print("BENCH %s: frame %.2f ms, gpu %.2f ms, cpu %.2f ms (600 Soldier-class, %d frames)" % [BENCH[bi], bacc[0] / B_N * 1000.0, bacc[1] / B_N, bacc[2] / B_N, B_N])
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
