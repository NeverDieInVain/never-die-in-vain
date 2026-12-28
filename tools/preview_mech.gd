extends SceneTree
## Renders two MechModels (stance 0 upright, stance 1 NOE) side by side and saves a PNG.
## Usage: godot --path . --resolution 1280x720 -s tools/preview_mech.gd -- out.png [view]
## view: "quarter" (default), "side", "front", "back", "close"
## [mode]: "pintles" = both upright in a livery, left pintles stowed, right deployed;
##         "pintles_noe" = both in the NOE glide, stowed and deployed. [livery preset name]
##         "pintles_fire" = as "pintles", the deployed pair firing (the shot is mid-recoil, 2 frames
##         after a round); "pintles_mid" = the right one caught mid-deploy, its barrel running out.

var frames := 0
var out := "shots/mech_preview.png"
var _b: MechModel
var _mode := ""


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	var view: String = args[1] if args.size() > 1 else "quarter"
	var mode: String = args[2] if args.size() > 2 else ""
	_mode = mode
	var liv: Dictionary = Livery.preset(args[3]) if args.size() > 3 else {}
	var root := Node3D.new()
	get_root().add_child(root)
	var a := MechModel.new(Color(0.84, 0.83, 0.78), Color(0.17, 0.2, 0.28), false, liv, 1)
	a.stance = 0.0
	a.throttle = 0.8
	a.position = Vector3(-10, 0, 0)
	root.add_child(a)
	var b := MechModel.new(Color(0.84, 0.83, 0.78), Color(0.17, 0.2, 0.28), false, liv, 2)
	b.stance = 1.0
	b.throttle = 0.8
	b.position = Vector3(12, 4, 0)
	root.add_child(b)
	_b = b
	if mode.begins_with("pintles"):
		b.pintles_out = true
		if mode == "pintles_noe":
			a.stance = 1.0
			a.position.y = 4.0
		else:
			b.stance = 0.0
			b.position.y = 0.0
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(300, 300)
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
	var cam := Camera3D.new()
	root.add_child(cam)
	match view:
		"side":
			cam.look_at_from_position(Vector3(1, 10, 55), Vector3(1, 8, 0))
		"front":
			cam.look_at_from_position(Vector3(1, 11, -55), Vector3(1, 8, 0))
		"back":
			cam.look_at_from_position(Vector3(1, 12, 55), Vector3(1, 8, 0))
			a.rotation.y = PI
			b.rotation.y = PI
		"close":
			cam.look_at_from_position(Vector3(-22, 15, -20), Vector3(-10, 9, 0))
		"closenoe":
			cam.look_at_from_position(Vector3(32, 15, -14), Vector3(12, 9, 2))
		"backq":
			cam.look_at_from_position(Vector3(30, 16, 30), Vector3(1, 8, 0))
		"bdetail":  # close 3/4 front on the right-hand (b) mech
			cam.look_at_from_position(Vector3(22, 19, -16), Vector3(12, 15, 0))
		"adetail":  # close 3/4 back on the left-hand (a) mech
			cam.look_at_from_position(Vector3(-22, 19, 15), Vector3(-10, 14, 0))
		"sidenear":
			cam.look_at_from_position(Vector3(1, 13, 30), Vector3(1, 11, 0))
		"quarternear":
			cam.look_at_from_position(Vector3(-6, 18, -26), Vector3(1, 11, 0))
		"backnear":
			cam.look_at_from_position(Vector3(14, 19, 26), Vector3(1, 11, 0))
		"pintleq":  # close on b's cannons from the front quarter
			cam.look_at_from_position(Vector3(26, 20, -12), Vector3(12, 15.5, -2))
		"mid":  # a wingman at mid range (inside lod_mid: the barrels animate), narrow lens
			cam.look_at_from_position(Vector3(12 + 70, 30, -100), Vector3(12, 14, 0))
			cam.fov = 14.0
		"far":  # past lod_mid: barrels static (still run out), narrow lens
			cam.look_at_from_position(Vector3(12 + 180, 50, -250), Vector3(12, 14, 0))
			cam.fov = 6.0
		"pintleside":  # b's cannons side-on
			cam.look_at_from_position(Vector3(12, 16, -30), Vector3(12, 15, 0))
		"sideclose":
			cam.look_at_from_position(Vector3(1, 9, 34), Vector3(1, 8, 0))
		_:
			cam.look_at_from_position(Vector3(-16, 14, -32), Vector3(1, 8, 0))
	if view.begins_with("side"):
		a.rotation.y = -PI * 0.5
		b.rotation.y = -PI * 0.5
	cam.current = true


func _process(_d: float) -> bool:
	frames += 1
	if _mode == "pintles_fire" and frames == 58:
		_b.fire_pintle(0)
		_b.fire_pintle(1)
	if _mode == "pintles_mid" and frames == 1:
		_b.pintles_out = false
	if _mode == "pintles_mid" and frames == 54:
		_b.pintles_out = true
		_b.pintle_deploy = Vector2(0.72, 0.0)
	if frames == 60:  # let the stance and the pintle springs settle
		get_root().get_texture().get_image().save_png(out)
		quit()
	return false
