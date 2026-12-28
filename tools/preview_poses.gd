extends SceneTree
## Renders the flight postures side by side, like docs/ref/tsf_flight_poses.png, and saves a PNG:
## upright (jump), NOE attack glide, NOE flat out (dive flavour), flare / brake, banked turn.
## Usage: godot --path . --resolution 1600x600 -s tools/preview_poses.gd -- out.png [view] [only] [--noepose=glide|ski|skate] [--tsf=v2]
## view: "front" (default, a 3/4 front like the sheet), "sheet" (docs/art/flight_poses_ref.webp's angles), "side", "back", "top"
## only: 0..4 renders just that pose, close up.

var frames := 0
var out := "shots/poses.png"
var mechs: Array[MechModel] = []
# [stance, dive, flare, bank (rad), leg swing (deg), thrust_dir]
const POSES := [[0.0, 0.0, 0.0, 0.0, 0.0, Vector3(0, 1, 0)], [1.0, 0.0, 0.0, 0.0, 0.0, Vector3(0, 0.25, -1)],
	[1.0, 1.0, 0.0, 0.0, 0.0, Vector3(0, 0.25, -2)], [1.0, 0.0, 1.0, 0.0, 0.0, Vector3(0, 0.25, 1.2)],
	[1.0, 0.0, 0.0, 0.4, 12.0, Vector3(-0.7, 0.25, -1)]]


func _init() -> void:
	var args: Array = []  # (flags like --noepose=ski / --tsf=v2 are MechModel's, not positional)
	for a in OS.get_cmdline_user_args():
		if not a.begins_with("--"):
			args.append(a)
	if args.size() > 0:
		out = args[0]
	var view: String = args[1] if args.size() > 1 else "front"
	var only := int(args[2]) if args.size() > 2 else -1
	var root := Node3D.new()
	get_root().add_child(root)
	for i in POSES.size():
		if only >= 0 and i != only:
			continue
		var pz: Array = POSES[i]
		var m := MechModel.new()
		m.auto_pose = false
		m.stance = pz[0]
		m.dive = Vector2(pz[1], 0)
		m.flare = Vector2(pz[2], 0)
		m.bank = Vector2(pz[3], 0)
		m.swing = Vector2(pz[4], 0)
		m.thrust_dir = pz[5]
		m.throttle = 0.8
		m.position = Vector3((i - 2.0) * 24.0 if only < 0 else 0.0, 6, 0)
		root.add_child(m)
		mechs.append(m)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, 150, 0)
	root.add_child(sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.55, 0.62, 0.72)
	env.environment.ambient_light_color = Color(0.65, 0.65, 0.7)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	root.add_child(env)
	var cam := Camera3D.new()
	root.add_child(cam)
	var d := 125.0 if only < 0 else 36.0
	var c := Vector3(0, 13, 0)
	match view:
		"side":
			for m in mechs:
				m.rotation.y = -PI * 0.5  # facing screen right
			cam.look_at_from_position(c + Vector3(0, 0, d), c)
		"back":
			cam.look_at_from_position(c + Vector3(d * 0.35, d * 0.15, d), c)
		"top":
			cam.look_at_from_position(c + Vector3(0, d, d * 0.3), c)
		"sheet":
			# docs/art/flight_poses_ref.webp's angles: the hover head-on, the glide and dive turned
			# well to the screen's right (flying across), the flare a little.
			var yaws := [0.0, 62.0, 62.0, -25.0, -40.0]
			for k in mechs.size():
				var pi_k := only if only >= 0 else k
				mechs[k].rotation.y = deg_to_rad(yaws[pi_k])
				mechs[k].position.x = -mechs[k].position.x
			cam.look_at_from_position(c + Vector3(0, d * 0.12, -d), c)
		_:
			# The sheet's angle: mechs face the camera, turned a little to their right.
			for m in mechs:
				m.rotation.y = deg_to_rad(-35.0)
				m.position.x = -m.position.x  # the camera looks along +Z: keep the sheet's left-to-right order
			cam.look_at_from_position(c + Vector3(0, d * 0.05, -d), c)
	cam.fov = 40.0
	cam.current = true


func _process(_d: float) -> bool:
	frames += 1
	if frames == 60:  # let the eased stance settle
		get_root().get_texture().get_image().save_png(out)
		quit()
	return false
