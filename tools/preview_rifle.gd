extends SceneTree
## Renders the rifles close up and saves a PNG, like the design sheet (docs/ref/tsf_rifle_sheet.png).
## Usage: godot --path . --resolution 1600x1000 -s tools/preview_rifle.gd -- out.png [mode]
## mode: "sheet" (default): Type-18A first-person build, orthographic left / right / top / front;
##       "sheetlo": the same for the light (external) build;
##       "hero": 3/4 perspective of the classic, Type-18A detail and Type-18A light, side by side;
##       "rear": 3/4 from behind and above (roughly what the first-person camera sees).

var frames := 0
var out := "shots/rifle_preview.png"


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	var mode: String = args[1] if args.size() > 1 else "sheet"
	var root := Node3D.new()
	get_root().add_child(root)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, 30, 0)
	sun.light_energy = 1.1
	root.add_child(sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.78, 0.79, 0.8)
	env.environment.ambient_light_color = Color(0.7, 0.72, 0.78)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_energy = 0.9
	root.add_child(env)
	var cam := Camera3D.new()
	root.add_child(cam)
	if mode.begins_with("sheet"):
		var hi := mode == "sheet"
		# Each copy turned so the wanted face looks at the camera (+Z), muzzle to the right.
		var views := [
			[Basis(Vector3(0, 0, 1), Vector3(0, 1, 0), Vector3(-1, 0, 0)), Vector3(-1.5, 5.0, 0)],  # left side (+X)
			[Basis(Vector3(0, 0, -1), Vector3(0, 1, 0), Vector3(1, 0, 0)), Vector3(1.5, 0.6, 0)],  # right side (-X)
			[Basis(Vector3(0, -1, 0), Vector3(0, 0, 1), Vector3(-1, 0, 0)), Vector3(1.5, -3.4, 0)],  # top
			[Basis(Vector3(-1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, -1)), Vector3(-5.5, -5.6, 0)],  # front
		]
		for v in views:
			_rifle(root, "type18mk1", hi, Transform3D(v[0], v[1]))
		cam.projection = Camera3D.PROJECTION_ORTHOGONAL
		cam.size = 15.5
		cam.position = Vector3(0, 0, 30)
		sun.rotation_degrees = Vector3(-35, -25, 0)
		print("TYPE-18A MK.I tris: detail %d, light %d" % [_tris(true), _tris(false)])
	elif mode == "hero":
		var yaw := Basis(Vector3.UP, deg_to_rad(-62.0))
		_rifle(root, "type87", true, Transform3D(yaw, Vector3(0, 5.5, 0)))
		_rifle(root, "type18mk1", true, Transform3D(yaw, Vector3(0, 0, 0)))
		_rifle(root, "type18mk1", false, Transform3D(yaw, Vector3(0, -5.5, 0)))
		cam.fov = 40.0
		cam.look_at_from_position(Vector3(-4, 7, 26), Vector3(0, 0.3, 0))
	elif mode == "mech":  # external models: classic (left) and Type-18A (right) in hand
		for i in 2:
			var liv := Livery.normalize(Livery.DEFAULT)
			liv["rifle"] = WeaponMeshes.TYPES[i]
			var m := MechModel.new(Color.WHITE, Color.WHITE, true, liv, 4)
			m.position = Vector3(-8 + i * 16, 0, 0)
			m.rotation.y = deg_to_rad(-35.0)
			root.add_child(m)
		cam.fov = 45.0
		cam.look_at_from_position(Vector3(-6, 14, -30), Vector3(0, 8, 0))
		sun.rotation_degrees = Vector3(-40, 150, 0)
	else:  # rear
		_rifle(root, "type18mk1", true, Transform3D.IDENTITY)
		_rifle(root, "type87", true, Transform3D(Basis(), Vector3(-6, 0, 0)))
		cam.fov = 55.0
		cam.look_at_from_position(Vector3(3.5, 4.0, 7.5), Vector3(-1.5, 0.5, -4))
	cam.current = true


func _tris(detail: bool) -> int:
	WeaponMeshes.t18(detail)
	return int(WeaponMeshes.t18_tris.get(detail, 0))


func _rifle(root: Node3D, type: String, detail: bool, xf: Transform3D) -> void:
	var mi := MeshInstance3D.new()
	WeaponMeshes.dress(mi, type, detail)
	mi.transform = xf
	root.add_child(mi)


func _process(_d: float) -> bool:
	frames += 1
	if frames == 8:
		get_root().get_texture().get_image().save_png(out)
		quit()
	return false
