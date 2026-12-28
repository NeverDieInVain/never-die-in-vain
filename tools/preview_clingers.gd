extends Node3D
## The Tank-class clingers on the default TSF (the Kagerou), every spot taken, each in its hold
## (MechModel.CLING_AT, BetaMeshes.CLING_*), shot from round it. Windowed, self-quitting:
##   godot --path . --resolution 1280x900 --audio-driver Dummy res://tools/preview_clingers.tscn -- <out_dir> [parts]
## parts: the CLING_PARTS indices to fill (0 torso, 1 head, 2/3 arms, 4/5 legs, 6/7 units), default all.

var out := "shots/clingers"
var f := 0
var cam: Camera3D
var m: MechModel
const VIEWS := [["front", Vector3(-9, 16, -22), Vector3(0, 11, 0)], ["side", Vector3(-24, 12, -2), Vector3(0, 10, 0)],
	["back", Vector3(10, 17, 22), Vector3(0, 11, 0)], ["head", Vector3(-5, 19, -8), Vector3(0, 16.5, 0)],
	["arm", Vector3(-12, 13, -6), Vector3(-4, 12, 0)], ["leg", Vector3(-9, 6, -12), Vector3(-1.5, 6, -1)],
	["unit", Vector3(-10, 12, 8), Vector3(-1.5, 10, 1)]]


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	DirAccess.make_dir_recursive_absolute(out)
	RenderingServer.global_shader_parameter_set("beta_t", 37.3)
	m = MechModel.new(Color.WHITE, Color.WHITE, true, Livery.normalize(Livery.DEFAULT), 4, "k89")
	m.throttle = 0.0
	m.grounded = true
	add_child(m)
	var parts := PackedByteArray()
	var want := [0, 0, 0, 0, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 6, 7, 7]
	if args.size() > 1:
		want = []
		for x in args[1].split(","):
			want.append(int(x))
	for p in want:
		parts.append(p)
	m.set_clingers(parts.size(), parts)
	var g := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(200, 200)
	g.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.45, 0.43, 0.4)
	g.material_override = gm
	add_child(g)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, -35, 0)
	sun.shadow_enabled = true
	add_child(sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.62, 0.68, 0.76)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.55, 0.55, 0.6)
	add_child(env)
	cam = Camera3D.new()
	cam.fov = 40
	add_child(cam)
	cam.current = true


func _process(_d: float) -> void:
	f += 1
	var i := f / 6 - 1
	if f % 6 == 0 and i >= 0 and i < VIEWS.size():
		var v: Array = VIEWS[i]
		cam.look_at_from_position(v[1], v[2])
	elif f % 6 == 5 and i >= 0 and i < VIEWS.size():
		get_viewport().get_texture().get_image().save_png(out.path_join(String(VIEWS[i][0]) + ".png"))
	elif i >= VIEWS.size():
		print("saved ", out)
		get_tree().quit()
