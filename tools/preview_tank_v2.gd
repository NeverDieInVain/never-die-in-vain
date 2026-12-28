extends SceneTree
## The Tank-class v2 through the swarm's own shader (its VAT cycles, texture, LODs, corpses), on flat
## ground, in one windowed run: close views, the face, the pounce (crouch, air), a clinger eating a
## hull and the breach puppet (cling material, munch 0, jaw held open), a charging herd at NOE height
## (near and the mid LOD), the far blocks, the corpses. --tank-vat=off: the procedural rig instead.
## Usage: godot --path . --resolution 1280x720 --audio-driver Dummy -s tools/preview_tank_v2.gd -- <out dir> [--tank-vat=off]
##   <out>/<shot>.png; quits itself. PREVIEW_ONLY=<shot>: just that one (PREVIEW_ONLY=none: no shots).
## --bench: then a dense charging herd (1200 Tank-class, 15-400 m, NOE height, vsync off) drawn three
## ways: v1 (the first overhaul's procedural mesh and rig: before), v2 (the VAT), v2 with the VAT off
## (the procedural rig on the v2 mesh); BENCH lines: the frame, the GPU's and the CPU's render time (ms).

var out := "shots/tank_v2"
var cam: Camera3D
var top: Node3D
var shader: Shader
var shots: Array = []  # [name, cam pos, look at, fov, build Callable, frames to wait]
var si := -1
var wait := 0
var nodes: Array = []
var bt := 0.0
var bench := false
var bi := -1
var bn := 0
var bacc := [0.0, 0.0, 0.0]
const BENCH := ["v1", "v2", "v2_novat"]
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
	plane.size = Vector2(2000, 2000)
	ground.mesh = plane
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.36, 0.33, 0.27)
	ground.material_override = gm
	top.add_child(ground)
	cam = Camera3D.new()
	cam.far = 3000.0
	top.add_child(cam)
	cam.current = true
	var src: String = (load("res://shaders/swarm.gdshader") as Shader).code
	src = src.replace("#include \"res://shaders/height.gdshaderinc\"", "uniform vec2 origin_xz;\nfloat terrain_height(vec2 p) { return 0.0; }")
	shader = Shader.new()
	shader.code = src
	shots = [
		["front", Vector3(0, 1.7, -8.5), Vector3(0, 1.4, 0), 50.0, _one.bind(0.0, 0.0, 0.0), 20],
		["three_q", Vector3(-5.8, 2.8, -6.8), Vector3(0, 1.3, 0), 50.0, _one.bind(0.0, 0.0, 0.0), 23],
		["side", Vector3(-8.5, 1.8, 0.3), Vector3(0, 1.3, 0.3), 50.0, _one.bind(0.0, 0.0, 0.0), 17],
		["face", Vector3(-0.9, 1.45, -3.9), Vector3(0, 1.25, -0.9), 50.0, _one.bind(0.0, 0.0, 0.0), 21],
		["crouch", Vector3(-5.8, 2.8, -6.8), Vector3(0, 1.0, 0), 50.0, _one.bind(1.0, 0.0, 0.0), 30],
		["air", Vector3(-6.5, 3.0, -7.0), Vector3(0, 2.4, 0), 50.0, _one.bind(-1.8, 1.6, 0.0), 10],
		["cling", Vector3(-4.0, 2.8, -4.5), Vector3(0, 0.6, 0), 50.0, _cling.bind(1.0, -1.0), 37],
		["puppet", Vector3(0.0, 1.4, -3.4), Vector3(0, 1.2, -1.0), 50.0, _cling.bind(0.0, 0.7), 12],
		["herd", Vector3(0, 6.0, -26.0), Vector3(0, 1.0, 40.0), 60.0, _herd.bind(0.0), 15],
		["herd_mid", Vector3(0, 6.0, -26.0), Vector3(0, 1.0, 40.0), 60.0, _herd.bind(-1.0), 15],
		["herd_far", Vector3(0, 30.0, -120.0), Vector3(0, 0.0, 60.0), 40.0, _herd.bind(0.0), 10],
		["corpses", Vector3(0, 9.0, -13.0), Vector3(0, 0, 12.0), 60.0, _corpses, 30],
		["reach", Vector3(0.9, 1.6, -0.6), Vector3(0, 1.2, -2.2), 55.0, _reach, 4],
	]
	var only := OS.get_environment("PREVIEW_ONLY")
	if only == "none":
		shots = []
	elif only != "":
		shots = shots.filter(func(s): return s[0] == only)


func _mat(dead: bool) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = shader
	m.set_shader_parameter("body_h", 3.5)
	m.set_shader_parameter("leg_height", 0.75)
	m.set_shader_parameter("scuttle_speed", 12.0)
	m.set_shader_parameter("stride_len", 0.9)
	m.set_shader_parameter("rig", 1)
	m.set_shader_parameter("skin_kind", 1)
	BetaMeshes.tank_setup(m)
	m.set_shader_parameter("tank_speed", 8.5)
	if dead:
		m.set_shader_parameter("corpse_kind", 4)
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


## One live Tank-class: z (0 running, 1 the wind-up from now, <= -1 in the air), y its height.
func _one(z: float, y: float, _u: float) -> void:
	var zz := z
	if z >= 1.0:
		zz = 1.0 + bt
	_mm(BetaMeshes.tank(), _mat(false), [Transform3D(Basis(), Vector3.ZERO)], [Color(0, y, zz, 3.0)])


## A clinger on a hull (a slab whose top is at y = 0): munch 1 eating, 0 the breach puppet (jaw_set).
func _cling(munch: float, jaw: float) -> void:
	var hull := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(6, 1, 6)
	hull.mesh = bm
	hull.position = Vector3(0, -0.5, 0)
	var hm := StandardMaterial3D.new()
	hm.albedo_color = Color(0.35, 0.38, 0.33)
	hull.material_override = hm
	top.add_child(hull)
	nodes.append(hull)
	var mi := MeshInstance3D.new()
	mi.mesh = BetaMeshes.tank()
	var m := BetaMeshes.cling_material()
	m.set_shader_parameter("munch", munch)
	m.set_shader_parameter("jaw_set", jaw)
	mi.material_override = m
	mi.position = Vector3(0, 0.85 if munch > 0.5 else 0.0, 0)  # (the clinger's hull at mesh y -0.85)
	top.add_child(mi)
	nodes.append(mi)


## HatchCam's reaching arm (BetaMeshes.tank_reach): the forearm from a shoulder off to the left to
## the hand reaching toward the camera, fingers half curled.
func _reach() -> void:
	if not ResourceLoader.exists(BetaMeshes.TANK2_HAND + "palm_mesh.res"):
		return
	var parts := BetaMeshes.tank_reach()
	var reach: Node3D = parts[0]
	var hand: Node3D = parts[1]
	top.add_child(reach)
	top.add_child(hand)
	nodes.append(reach)
	nodes.append(hand)
	var sh := Vector3(-1.2, 1.0, -3.4)
	var at := Vector3(0.0, 1.2, -1.9)
	var b := Basis.looking_at((at - sh).normalized(), Vector3.UP)
	reach.transform = Transform3D(b, sh)
	reach.scale = Vector3(1, 1, (at - sh).length())
	hand.transform = Transform3D(b * Basis(Vector3.RIGHT, 0.75) * Basis(Vector3.BACK, 0.4), at)
	for f in hand.get_children():
		if not (f is MeshInstance3D):
			(f as Node3D).rotation.x = -1.3 * 0.35


func _herd(bias: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var tx := []
	var tc := []
	for i in 90:
		var p := Vector3(rng.randf_range(-40, 40), 0, rng.randf_range(0, 120))
		tx.append(Transform3D(Basis(Vector3.UP, PI + rng.randf_range(-0.3, 0.3)), p))
		tc.append(Color(0, 0, 0, float(i)))
	var mesh: Mesh = BetaMeshes.tank()
	if bias < 0.0:
		mesh = MeshLod.with_mid(mesh, 0.3, 0.75)
	_mm(mesh, _mat(false), tx, tc, 0.0001 if bias < 0.0 else 1.0)
	# (and the far blocks out past them)
	var fx := []
	var fc := []
	for i in 200:
		fx.append(Transform3D(Basis(Vector3.UP, PI + rng.randf_range(-0.3, 0.3)), Vector3(rng.randf_range(-120, 120), 0, rng.randf_range(200, 600))))
		fc.append(Color(0, 0, 0, float(i)))
	_mm(BetaMeshes.tank_far(), _mat(false), fx, fc)


func _corpses() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	for v in 4:
		var xs := []
		var cs := []
		for i in 3:
			xs.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU), Vector3(-12 + v * 8 + rng.randf_range(-1, 1), 0, 4 + i * 8)))
			cs.append(Color(1.0 + float(i % 3), rng.randf(), 0.0, float(i)))
		_mm(BetaMeshes.tank_dead(v + 1), _mat(true), xs, cs)


func _bench_build(kind: String) -> void:
	for n in nodes:
		n.queue_free()
	nodes.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var near := []
	var nc := []
	var far := []
	var fc := []
	for i in 1200:
		var z := 15.0 + pow(rng.randf(), 1.6) * 385.0
		var xf := Transform3D(Basis(Vector3.UP, PI + rng.randf_range(-0.3, 0.3)), Vector3(rng.randf_range(-0.6, 0.6) * (40.0 + z), 0, z))
		near.append(xf)
		nc.append(Color(0, 0, 0, float(i)))
	for i in 1500:
		far.append(Transform3D(Basis(Vector3.UP, PI), Vector3(rng.randf_range(-500, 500), 0, rng.randf_range(420, 1400))))
		fc.append(Color(0, 0, 0, float(i)))
	var m := _mat(false)
	var mesh: Mesh
	if kind == "v1":
		m = ShaderMaterial.new()
		m.shader = shader
		m.set_shader_parameter("body_h", 3.5)
		m.set_shader_parameter("leg_height", 0.75)
		m.set_shader_parameter("scuttle_speed", 12.0)
		m.set_shader_parameter("stride_len", 0.9)
		m.set_shader_parameter("rig", 1)
		m.set_shader_parameter("skin_kind", 1)
		mesh = MeshLod.with_mid(BetaMeshes.tank_v1(), 0.3, 0.75)
	else:
		if kind == "v2_novat":
			m.set_shader_parameter("vat_on", 0.0)
		mesh = MeshLod.with_mid(BetaMeshes.tank(), 0.3, 0.75)
	_mm(mesh, m, near, nc)
	_mm(BetaMeshes.tank_far(), m, far, fc)
	cam.fov = 60.0
	cam.look_at_from_position(Vector3(0, 6.0, -10.0), Vector3(0, 2.0, 80.0))


func _bench_step() -> bool:
	if bi < 0 or bn >= B_WARM + B_N:
		if bi >= 0:
			print("BENCH %s: frame %.2f ms, gpu %.2f ms, cpu %.2f ms (1200 near + 1500 far, %d frames)" % [BENCH[bi], bacc[0] / B_N * 1000.0, bacc[1] / B_N, bacc[2] / B_N, B_N])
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
