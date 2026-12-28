extends SceneTree
## Turnaround of TSF liveries: a row of liveried MechModels (presets, the AI wingmates', one
## with parts blown off), rendered from the front and then from the back.
## Usage: godot --path . --resolution 2400x800 -s tools/preview_livery.gd -- shots/livery
## Writes <prefix>_front.png, <prefix>_back.png and <prefix>_close.png.

var frames := 0
var out := "shots/livery"
var mechs: Array[MechModel] = []
var cam: Camera3D


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	var root := Node3D.new()
	get_root().add_child(root)
	var livs := [Livery.preset("IMPERIAL WHITE"), Livery.preset("UN BLUE"), Livery.preset("DESERT"), Livery.preset("NIGHT OPS"),
		Livery.preset("RED ACE"), Livery.preset("ROYAL GUARD"), Livery.preset("FROG WING"), Livery.ai(1), Livery.ai(2), Livery.ai(3)]
	var red_ace_broken := Livery.preset("RED ACE")
	livs.append(red_ace_broken)
	for i in livs.size():
		var m := MechModel.new(Color.WHITE, Color.WHITE, true, livs[i], [4, 3, 2, 1][i % 4])
		m.position = Vector3((i - (livs.size() - 1) * 0.5) * 11.0, 0, 0)
		m.rotation.y = PI  # face the camera (+Z)
		root.add_child(m)
		mechs.append(m)
	mechs[mechs.size() - 1].broken = (1 << 2) | (1 << 5) | (1 << 7)  # left arm, right leg, right jump unit gone
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(400, 300)
	ground.mesh = plane
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.45, 0.47, 0.42)
	ground.material_override = gm
	root.add_child(ground)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, 20, 0)
	root.add_child(sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.6, 0.66, 0.72)
	env.environment.ambient_light_color = Color(0.7, 0.7, 0.75)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	root.add_child(env)
	cam = Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 42.0
	root.add_child(cam)
	cam.look_at_from_position(Vector3(0, 16, 60), Vector3(0, 9, 0))
	cam.current = true


func _process(_d: float) -> bool:
	frames += 1
	if frames == 5:
		get_root().get_texture().get_image().save_png(out + "_front.png")
		for m in mechs:
			m.rotation.y = 0.0
	elif frames == 10:
		get_root().get_texture().get_image().save_png(out + "_back.png")
		for m in mechs:
			m.rotation.y = PI * 0.8
		cam.projection = Camera3D.PROJECTION_PERSPECTIVE
		cam.look_at_from_position(Vector3(mechs[4].position.x + 6, 15, 26), mechs[4].position + Vector3(0, 10, 0))
	elif frames == 15:
		get_root().get_texture().get_image().save_png(out + "_close.png")
		quit()
	return false
