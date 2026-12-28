extends SceneTree
## The BETA's look (swarm.gdshader's beta_look: the 2026-10-12 skin overhaul) before / after: every
## kind close up, a mid-distance herd and a corpse field, each shot twice in the same frame (the
## global beta_look 0, then 1), through the swarm's own shader on flat ground. (A copy of
## preview_beta_detail.gd flipping beta_look instead.) PREVIEW_FRONTLIT=1: the sun behind the camera, on the
## subjects (the wet sheen; the default sun is behind them: the translucency). PREVIEW_ANIM=1: the gait running (the motion: shots catch a moment).
## Usage: godot --path . --resolution 1280x720 --audio-driver Dummy -s tools/preview_beta_look.gd -- <out dir>
##   <out>/<shot>_old.png, <out>/<shot>_new.png; quits itself.
##   PREVIEW_ONLY=<shot name>: just that one.
## (Swarm.KINDS / SHADER_EXTRA: swarm.gd needs the game's autoloads, so a -s tool can't load it.
## Keep these in step.)

const KINDS := {
	"tank": {"h": 3.5, "leg": 0.75, "extra": {"rig": 1, "skin_kind": 1}},
	"warrior": {"h": 2.5, "leg": 1.0, "extra": {"skin_kind": 2, "mouth_at": Vector4(0, 2.32, -0.99, 0.32)}},
	"grappler": {"h": 15.6, "leg": 3.9, "extra": {"rig": 2, "corpse_kind": 1, "detail_m": 5.0, "skin_kind": 3, "mouth_at": Vector4(0, 13.2, -2.6, 2.6)}},
	"destroyer": {"h": 17.0, "leg": BetaMeshes.DESTROYER_LEG_Y, "extra": {"leg_wave": 0.55, "bound": 1.0, "top_speed": 56.0, "corpse_kind": 2, "detail_m": 6.0, "skin_kind": 4, "mouth_at": Vector4(0, 3.7, -16.4, 3.2)}},
	"laser": {"h": 3.0, "leg": 0.6, "extra": {"corpse_kind": 3, "skin_kind": 5, "mouth_at": Vector4(0, 0, 0, 0)}},
}

var out := "shots/beta_look"
var cam: Camera3D
var top: Node3D
var shader: Shader
var shots: Array = []  # [name, cam pos, look at, fov, build Callable]
var si := -1
var wait := 0
var phase := 0  # 0 off, 1 on
var nodes: Array = []


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	DirAccess.make_dir_recursive_absolute(out)
	top = Node3D.new()
	get_root().add_child(top)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, 35, 0) if OS.get_environment("PREVIEW_FRONTLIT") == "" else Vector3(-35, 215, 0)
	top.add_child(sun)
	var sd := Basis.from_euler(sun.rotation).z
	RenderingServer.global_shader_parameter_set("beta_sun", Vector4(sd.x, sd.y, sd.z, 1.0))
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.58, 0.63, 0.68)
	env.environment.ambient_light_color = Color(0.58, 0.58, 0.62)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	top.add_child(env)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(1200, 1200)
	ground.mesh = plane
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.45, 0.42, 0.34)
	ground.material_override = gm
	top.add_child(ground)
	cam = Camera3D.new()
	top.add_child(cam)
	cam.current = true
	var src: String = (load("res://shaders/swarm.gdshader") as Shader).code
	src = src.replace("#include \"res://shaders/height.gdshaderinc\"", "uniform vec2 origin_xz;\nfloat terrain_height(vec2 p) { return 0.0; }")
	shader = Shader.new()
	shader.code = src
	shots = [
		["tank", Vector3(-5.5, 3.2, -7.5), Vector3(0, 1.6, 0), 50.0, _one.bind("tank", BetaMeshes.tank(), 0.6)],
		["tank_face", Vector3(-1.2, 2.2, -4.6), Vector3(0, 1.9, -1.0), 45.0, _one.bind("tank", BetaMeshes.tank(), 0.0)],
		["warrior", Vector3(-2.6, 2.4, -4.2), Vector3(0, 1.3, 0), 50.0, _one.bind("warrior", BetaMeshes.warrior(), 0.6)],
		["grappler", Vector3(-17.0, 12.0, -22.0), Vector3(0, 7.5, -4.0), 50.0, _one.bind("grappler", BetaMeshes.grappler(), 0.0)],
		["grappler_arm", Vector3(-17.0, 13.0, -9.0), Vector3(-5.5, 7.5, -5.0), 45.0, _one.bind("grappler", BetaMeshes.grappler(), 0.0)],
		["destroyer", Vector3(-26.0, 15.0, -34.0), Vector3(0, 8.0, -4.0), 50.0, _one.bind("destroyer", BetaMeshes.destroyer(), 0.0)],
		["laser", Vector3(-3.0, 3.0, -4.5), Vector3(0, 1.8, 0), 50.0, _one.bind("laser", BetaMeshes.laser(), 0.6)],
		["herd", Vector3(0, 9.0, -30.0), Vector3(0, 0, 40.0), 60.0, _herd],
		["corpses", Vector3(0, 10.0, -14.0), Vector3(0, 0, 14.0), 60.0, _corpses],
	]
	var only := OS.get_environment("PREVIEW_ONLY")
	if only != "":
		shots = shots.filter(func(s): return s[0] == only)


func _mat(kind: String, dead: bool) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = shader
	m.set_shader_parameter("body_h", KINDS[kind]["h"])
	m.set_shader_parameter("leg_height", KINDS[kind]["leg"])
	if OS.get_environment("PREVIEW_ANIM") == "":
		m.set_shader_parameter("scuttle_speed", 0.0)
		m.set_shader_parameter("gait_on", 0.0)
	else:
		m.set_shader_parameter("scuttle_speed", {"tank": 12.0, "warrior": 13.0, "grappler": 6.5, "destroyer": 9.0, "laser": 2.0}[kind])
		m.set_shader_parameter("stride_len", {"tank": 0.9, "warrior": 0.3, "grappler": 2.2, "destroyer": 1.3, "laser": 0.2}[kind])
	for p in KINDS[kind]["extra"]:
		m.set_shader_parameter(p, KINDS[kind]["extra"][p])
	if dead:
		m.set_shader_parameter("corpse_kind", 4)
	return m


func _mm(mesh: Mesh, mat: Material, xfs: Array, custom: Array) -> void:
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
	top.add_child(mmi)
	nodes.append(mmi)


func _one(kind: String, mesh: Mesh, yaw: float) -> void:
	_mm(mesh, _mat(kind, false), [Transform3D(Basis(Vector3.UP, yaw), Vector3.ZERO)], [Color(0, 0, -1.0 if kind == "destroyer" else 0.0, 3.0)])


func _herd() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var tx := []
	var tc := []
	var wx := []
	var wc := []
	for i in 160:
		var p := Vector3(rng.randf_range(-45, 45), 0, rng.randf_range(0, 110))
		var xf := Transform3D(Basis(Vector3.UP, PI + rng.randf_range(-0.4, 0.4)), p)
		if i % 3 == 0:
			wx.append(xf)
			wc.append(Color(0, 0, 0, float(i)))
		else:
			tx.append(xf)
			tc.append(Color(0, 0, 0, float(i)))
	_mm(BetaMeshes.tank(), _mat("tank", false), tx, tc)
	_mm(BetaMeshes.warrior(), _mat("warrior", false), wx, wc)
	_mm(BetaMeshes.grappler(), _mat("grappler", false), [Transform3D(Basis(Vector3.UP, PI), Vector3(-20, 0, 70)), Transform3D(Basis(Vector3.UP, PI + 0.3), Vector3(25, 0, 85))],
		[Color(0, 0, 0, 1.0), Color(0, 0, 0, 2.0)])


func _corpses() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	var dead := {"tank": [], "warrior": [], "laser": []}
	for k in dead:
		var vs: Array = []
		if k == "tank":
			for v in 4:
				vs.append(BetaMeshes.tank_dead(v + 1))
		else:
			vs = BetaMeshes.corpse_variants(k)
		for v in vs.size():
			var xs := []
			var cs := []
			for i in (7 if k == "tank" else 4):
				xs.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU), Vector3(rng.randf_range(-16, 16), 0, rng.randf_range(2, 40))))
				cs.append(Color(1.0 + float(i % 3), rng.randf(), 0.0, float(i)))
			_mm(vs[v], _mat(k, true), xs, cs)
	var gv: Array = BetaMeshes.corpse_variants("grappler")
	_mm(gv[0], _mat("grappler", true), [Transform3D(Basis(Vector3.UP, 0.7), Vector3(14, 0, 34))], [Color(1, 0.3, 0, 0)])


func _process(_d: float) -> bool:
	if wait > 0:
		wait -= 1
		return false
	if si >= 0:
		var img := get_root().get_texture().get_image()
		var path := out.path_join("%s_%s.png" % [shots[si][0], "new" if phase == 1 else "old"])
		img.save_png(path)
		print("saved ", path)
		if phase == 0:
			phase = 1
			RenderingServer.global_shader_parameter_set("beta_look", 1.0)
			wait = 4
			return false
	si += 1
	if si >= shots.size():
		quit()
		return false
	for n in nodes:
		n.queue_free()
	nodes.clear()
	var s: Array = shots[si]
	(s[4] as Callable).call()
	cam.fov = s[3]
	cam.look_at_from_position(s[1], s[2])
	phase = 0
	RenderingServer.global_shader_parameter_set("beta_look", 0.0)
	wait = 6
	return false
