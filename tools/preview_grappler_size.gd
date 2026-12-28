extends Node3D
## A BETA kind (default the Grappler-class) beside the default TSF (the Kagerou) at a given size
## factor, front / side / back through an orthographic camera, a 5 m ruler behind. Windowed, self-quitting:
##   godot --path . --resolution 1400x900 --audio-driver Dummy res://tools/preview_grappler_size.tscn -- <out_dir> [k] [kind]
## k: the kind's size against its model (Swarm.SIZE_K; default the game's).

var out := "shots/grappler_size"
var kind := "grappler"
var k := -1.0
var f := 0
var cam: Camera3D
var g: MeshInstance3D
var m: MechModel
const VIEWS := [["front", 0.0], ["side", -PI * 0.5], ["back", PI]]


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	if args.size() > 2:
		kind = args[2]
	k = float(args[1]) if args.size() > 1 else float(Swarm.SIZE_K[kind])
	DirAccess.make_dir_recursive_absolute(out)
	var vc := StandardMaterial3D.new()
	vc.vertex_color_use_as_albedo = true
	vc.vertex_color_is_srgb = true
	vc.cull_mode = BaseMaterial3D.CULL_DISABLED
	m = MechModel.new(Color.WHITE, Color.WHITE, true, Livery.normalize(Livery.DEFAULT), 4, "k89")
	m.throttle = 0.0
	m.thrust_dir = Vector3.ZERO
	m.grounded = true
	m.position = Vector3(-11, 0, 0)
	add_child(m)
	g = MeshInstance3D.new()
	g.mesh = {"grappler": BetaMeshes.grappler, "destroyer": BetaMeshes.destroyer, "tank": BetaMeshes.tank, "laser": BetaMeshes.laser}[kind].call()
	g.material_override = vc
	g.scale = Vector3.ONE * k
	g.position = Vector3(13.0 + (6.0 if kind == "destroyer" else 0.0), 0, 0)
	add_child(g)
	var rm := StandardMaterial3D.new()
	rm.albedo_color = Color(0.25, 0.3, 0.45)
	rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	for h in range(0, 26, 5):
		var line := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(80, 0.06 if h % 10 else 0.12, 0.06)
		line.mesh = bm
		line.material_override = rm
		line.position = Vector3(0, float(h), -40.0)
		add_child(line)
		var lb := Label3D.new()
		lb.text = "%d m" % h
		lb.font_size = 64
		lb.pixel_size = 0.02
		lb.modulate = Color(0.2, 0.25, 0.4)
		lb.position = Vector3(-27, float(h) + 0.7, -39.0)
		add_child(lb)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(200, 200)
	ground.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.62, 0.6, 0.55)
	ground.material_override = gm
	add_child(ground)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-45, -30, 0)
	add_child(sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.82, 0.84, 0.88)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.65, 0.65, 0.7)
	add_child(env)
	cam = Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 30.0 if kind != "destroyer" else 44.0
	cam.position = Vector3(1.0 + (9.0 if kind == "destroyer" else 0.0), 14, 120)  # (looking down -z at their fronts: the models face +z... turned per view)
	cam.far = 400.0
	add_child(cam)
	cam.current = true
	var lab := Label3D.new()
	lab.text = "%s x%.2f  (%.1f m)" % [kind.to_upper(), k, g.mesh.get_aabb().size.y * k if kind != "destroyer" else 20.15 * k]
	lab.font_size = 96
	lab.pixel_size = 0.03
	lab.modulate = Color(0.1, 0.1, 0.15)
	lab.position = Vector3(1, 25, 0)
	add_child(lab)


func _process(_d: float) -> void:
	f += 1
	var i := f / 8 - 1
	if f % 8 == 0 and i >= 0 and i < VIEWS.size():
		# (the TSF faces -z, the Grappler's mesh -z too: turned to show the camera (+z) their fronts)
		m.rotation.y = PI + float(VIEWS[i][1])
		g.rotation.y = PI + float(VIEWS[i][1])
	elif f % 8 == 7 and i >= 0 and i < VIEWS.size():
		get_viewport().get_texture().get_image().save_png(out.path_join(String(VIEWS[i][0]) + ".png"))
	elif i >= VIEWS.size():
		print("saved ", out)
		get_tree().quit()
