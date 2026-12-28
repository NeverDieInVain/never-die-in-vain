extends SceneTree
## Ankle check: TSF v1 (left) and v2 (right), legs held in the poses that stress the ankle
## (gait extremes, landing crouch, flight trail, kneel, slope roll), close up on the left ankle,
## from the side and a 3/4 front. Saves <dir>/<pose>_<view>.png per pose, then quits.
## Usage: godot --path . --resolution 900x600 --audio-driver Dummy -s tools/preview_ankle.gd -- shots/ankle [mid]
## mid: the renderer forced onto the parts' mid LOD (as seen past ~lod_mid).

var dir := "shots/ankle"
var mechs: Array[MechModel] = []
var cam: Camera3D
var frames := 0
var _i := 0
# name: [thigh, knee, foot pitch (rel. the shin, + toe up), foot roll] in degrees
const POSES := [["stand", 0.0, 0.0, 0.0, 0.0], ["heel_strike", 28.0, -8.0, 38.0, 0.0],
	["toe_off", -22.0, -30.0, -52.0, 0.0], ["land_crouch", 72.0, -112.0, 40.0, 0.0],
	["flight_trail", -10.0, -40.0, -70.0, 0.0], ["kneel", 10.0, -100.0, -88.0, 0.0],
	["slope_roll", 10.0, -20.0, 18.0, 26.0], ["toe_up_max", 30.0, -60.0, 60.0, 0.0]]
const VIEWS := ["side", "front34"]


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		dir = args[0]
	DirAccess.make_dir_recursive_absolute(dir)
	if args.size() > 1 and args[1] == "mid":
		get_root().mesh_lod_threshold = 100000.0
	var root := Node3D.new()
	get_root().add_child(root)
	var liv: Dictionary = Livery.normalize(Livery.DEFAULT)
	for i in 2:
		var m := MechModel.new(Color.WHITE, Color.WHITE, true, liv, 4, "v1" if i == 0 else "v2")
		m.auto_pose = false
		m.position = Vector3(0, 0, -5.0 if i == 0 else 5.0)  # v1 on the left (camera on -X)
		root.add_child(m)
		mechs.append(m)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, -120, 0)
	root.add_child(sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.85, 0.9, 0.95)
	env.environment.ambient_light_color = Color(0.6, 0.6, 0.65)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	root.add_child(env)
	cam = Camera3D.new()
	cam.fov = 40.0
	root.add_child(cam)
	cam.current = true


func _pose(p: Array) -> void:
	for m in mechs:
		m.set_process(false)
		m.hips.position.y = 12.0
		m.hips.rotation = Vector3.ZERO
		for k in 2:
			m.legs[k].rotation = Vector3(deg_to_rad(p[1]), 0, 0)
			m.shins[k].rotation = Vector3(deg_to_rad(p[2]), 0, 0)
			m.feet[k].rotation = Vector3(deg_to_rad(p[3]), 0, deg_to_rad(p[4]))
		m.sync_style_pose()  # (t89n: its skinned body follows the pivots set by hand)


func _process(_d: float) -> bool:
	frames += 1
	if frames < 10:
		return false
	var pi_ := _i / VIEWS.size()
	if pi_ >= POSES.size():
		quit()
		return false
	var p: Array = POSES[pi_]
	var view: String = VIEWS[_i % VIEWS.size()]
	var ph := (frames - 10) % 10
	if ph == 0:
		_pose(p)
	elif ph == 2:
		var c := (mechs[0].feet[0].global_position + mechs[1].feet[0].global_position) * 0.5
		if view == "side":
			cam.look_at_from_position(c + Vector3(-17, 1.0, 0), c + Vector3(0, 0.2, 0))
		else:
			cam.look_at_from_position(c + Vector3(-12, 3.5, -11), c + Vector3(0, 0.2, 0))
	elif ph == 9:
		get_root().get_texture().get_image().save_png("%s/%s_%s.png" % [dir, p[0], view])
		_i += 1
	return false
