extends SceneTree
## The TSF armour's surface detail (shaders/mech.gdshader): close-ups and mid range, a few
## liveries, one machine battle-damaged. Add --tsf-detail=off for the plain look (before/after).
## Usage: godot --path . --resolution 1280x720 -s tools/preview_tsf_detail.gd -- <prefix> [style] [--tsf-detail=off]
## Writes <prefix>_close.png (12 m, 3/4 front), <prefix>_back.png (12 m, 3/4 back),
## <prefix>_row.png (four liveries + a damaged one at ~35 m), <prefix>_mid.png (one at ~80 m).

var frames := 0
var out := "shots/tsfdetail"
var cam: Camera3D
var shots := []  # [name, cam from, cam to, fov]


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	var style: String = args[1] if args.size() > 1 and args[1] in MechModel.STYLES else "v1"
	var root := Node3D.new()
	get_root().add_child(root)
	var livs := [Livery.preset("IMPERIAL WHITE"), Livery.preset("UN BLUE"), Livery.preset("DESERT"), Livery.preset("NIGHT OPS"), Livery.preset("RED ACE")]
	for i in livs.size():
		var m := MechModel.new(Color.WHITE, Color.WHITE, true, livs[i], i + 1, style)
		m.position = Vector3((i - 2) * 14.0, 0, 0)
		m.rotation.y = PI  # face the camera (+Z)
		m.throttle = 0.3
		root.add_child(m)
		if i == 4:  # battle-damaged: the torso and left arm hard hit, a leg scuffed
			m.set_damage("torso", 0.25)
			m.set_damage("l_arm", 0.1)
			m.set_damage("r_leg", 0.6)
	var far := MechModel.new(Color.WHITE, Color.WHITE, true, Livery.preset("UN BLUE"), 2, style)
	far.position = Vector3(0, 0, -300)
	far.rotation.y = PI
	root.add_child(far)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(1200, 1200)
	ground.mesh = plane
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.45, 0.47, 0.42)
	ground.material_override = gm
	root.add_child(ground)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-45, 200, 0)
	root.add_child(sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.6, 0.66, 0.72)
	env.environment.ambient_light_color = Color(0.6, 0.6, 0.65)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	root.add_child(env)
	cam = Camera3D.new()
	cam.fov = 60.0
	root.add_child(cam)
	cam.current = true
	shots = [["close", Vector3(-36, 14, 13), Vector3(-28, 10.5, 0), 60.0],
		["back", Vector3(-19, 15, -13), Vector3(-28, 10.5, 0), 60.0],
		["row", Vector3(0, 14, 46), Vector3(0, 9, 0), 75.0],
		["dmg", Vector3(36, 13, 13), Vector3(28, 10, 0), 60.0],
		["mid", Vector3(6, 16, -215), Vector3(0, 9, -300), 50.0]]
	_aim(0)


func _aim(i: int) -> void:
	cam.fov = shots[i][3]
	cam.look_at_from_position(shots[i][1], shots[i][2])


func _process(_d: float) -> bool:
	frames += 1
	var i := frames / 30 - 1
	if frames % 30 == 0 and i >= 0 and i < shots.size():
		get_root().get_texture().get_image().save_png("%s_%s.png" % [out, shots[i][0]])
		if i + 1 < shots.size():
			_aim(i + 1)
		else:
			quit()
	return false
