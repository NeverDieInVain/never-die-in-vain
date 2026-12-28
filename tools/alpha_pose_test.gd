extends SceneTree
## The Alpha Tank-class's procedural poses, checked on their own (AlphaTank._slam_arms's bone math, the flip's bases):
##   godot --path . --position 1900,600 --resolution 900x700 --script res://tools/alpha_pose_test.gd -- --out=<dir>
## Saves rest.png, slam_up.png (pincers raised), slam_down.png (struck), each from the side.

var _cam: Camera3D
var _model: Node3D
var _anim: AnimationPlayer
var _skel: Skeleton3D
var _out := ""
var _step := 0
var _frames := 0
const SIGN := 1.0
const SHOTS := [["rest", 0.0], ["slam_up", 1.0], ["slam_down", -0.55]]


func _init() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.substr(6)
	var root := Node3D.new()
	get_root().add_child(root)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.12, 0.12, 0.13)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.5, 0.5, 0.55)
	root.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, -30, 0)
	root.add_child(sun)
	_model = (load("res://assets/beta/alpha/alpha_tank.glb") as PackedScene).instantiate()
	root.add_child(_model)
	_anim = _model.find_child("AnimationPlayer", true, false)
	_skel = _model.find_child("Skeleton3D", true, false)
	_anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	_anim.play("idle")
	_cam = Camera3D.new()
	root.add_child(_cam)
	_cam.look_at_from_position(Vector3(-9.0, 3.0, -2.5), Vector3(0, 2.0, -1.0))


func _process(_dt: float) -> bool:
	_frames += 1
	_anim.advance(0.0)
	var up: float = SHOTS[_step][1]
	var bones := ["upperarm.L", "upperarm.R", "forearm.L", "forearm.R"]
	for i in bones.size():
		var bi := _skel.find_bone(bones[i])
		if bi < 0:
			continue
		var upper := i < 2
		var ang := up * (1.25 if upper else 0.7) * SIGN
		var q := _skel.get_bone_pose_rotation(bi)
		_skel.set_bone_pose_rotation(bi, q * Quaternion(Vector3.RIGHT, -ang if upper else ang))
	if _frames % 6 == 0:
		var img := get_root().get_texture().get_image()
		img.save_png(_out + "/" + String(SHOTS[_step][0]) + ".png")
		_step += 1
		if _step >= SHOTS.size():
			return true
	return false
