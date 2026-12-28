extends Node3D
## The Alpha Tank-class's strike flip and its swipes, shot on their own from the side (AlphaTank._flip / _slam_arms, the real code):
##   godot --path . --position 1900,600 --resolution 640x480 res://tools/alpha_flip_test.tscn -- --out=<dir> [--from=roof|wall]
## Saves s00.png.. (the leap at its fractions of the way) and sw00.png.. (a left-pincer swipe through its phases). A grey block
## 16 m tall is the TSF it lunges at.

var _a: AlphaTank
var _cam: Camera3D
var _out := ""
var _from := "roof"
var _i := 0
var _wait := 0
const S := [0.0, 0.08, 0.16, 0.24, 0.32, 0.4, 0.5, 0.6, 0.75, 0.9]
const SW := [0.0, 0.07, 0.14, 0.17, 0.2, 0.26, 0.34]


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.substr(6)
		elif a.begins_with("--from="):
			_from = a.substr(7)
	var root := self
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.16, 0.17, 0.19)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.55, 0.55, 0.6)
	root.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-45, 60, 0)
	root.add_child(sun)
	var fl := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(300, 300)
	fl.mesh = pm
	root.add_child(fl)
	var tsf := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(7, 16, 4)
	tsf.mesh = bm
	tsf.position = Vector3(0, 8, -62)
	root.add_child(tsf)
	_a = AlphaTank.new(null, Vector3.ZERO, 0.0)
	root.add_child(_a)
	_a.set_process(false)
	_cam = Camera3D.new()
	root.add_child(_cam)
	_cam.fov = 40.0
	_cam.look_at_from_position(Vector3(62, 24, -24), Vector3(0, 20, -24))


func _setup_leap() -> void:
	_a.state = "jump"
	_a._j_coil = 0.0
	_a._j_kind = "strike"
	_a._j_dur = 1.0
	_a._flip_dir = 1.0
	var to := Vector3(0, 0, -52)
	if _from == "wall":
		var n := Vector3(0, 0, -1)  # (a wall behind it, facing the TSF's way)
		_a.wall = n
		_a._face = Vector3.UP
		_a.pos = Vector3(0, 30, 10)
		_a._j_q0 = AlphaTank._wall_basis(n, Vector3.UP).get_rotation_quaternion()
		_a._j_wall_from = n
		_a._j_ceil_from = false
		_a._j_c0 = _a.pos + n * AlphaTank.BODY_Y
	else:
		_a.ceiling = true
		_a.pos = Vector3(0, 42, 0)
		_a._j_q0 = AlphaTank._basis_on(true, 0.0).get_rotation_quaternion()
		_a._j_wall_from = Vector3.ZERO
		_a._j_ceil_from = true
		_a._j_c0 = _a.pos + Vector3.DOWN * AlphaTank.BODY_Y
	_a._j_q1 = AlphaTank._basis_on(false, 0.0).get_rotation_quaternion()
	_a._j_c1 = to + Vector3.UP * AlphaTank.BODY_Y
	_a._j_wall_to = Vector3.ZERO
	_a._j_ceil_to = false


func _process(_dt: float) -> void:
	if _a._anim == null:
		return
	_wait += 1
	if _wait < 3:
		return
	_a._anim.advance(0.0)
	var n := S.size()
	if _i < n:
		_setup_leap()
		var s: float = S[_i]
		_a._j_t = s
		var e := 1.0 - pow(1.0 - s, AlphaTank.SNAP)
		_a._jc = _a._j_c0.lerp(_a._j_c1, e)
		_a._slam_t = 0.05 + s
		_a._smash_at = -1.0
		_a._slam_arms()
		_a._place()
	else:
		_a.state = "maul"
		_a.ceiling = false
		_a.wall = Vector3.ZERO
		_a.pos = Vector3(0, 0, -52)
		_a.yaw = 0.0
		_a._slam_t = -1.0
		_a._sw_arm = 0
		_a._sw_sgn = signf(_a._local(_a._pincer(0)).x)
		_a._sw_t = SW[_i - n]
		_a._slam_arms()
		_a._place()
		_cam.look_at_from_position(Vector3(16, 9, -40), Vector3(0, 5, -52))
	if _wait % 3 == 0 and _wait > 3:
		var img := get_viewport().get_texture().get_image()
		var nm := ("s%02d" % _i) if _i < n else ("sw%02d" % (_i - n))
		img.save_png(_out + "/" + nm + ".png")
		_i += 1
		if _i >= n + SW.size():
			get_tree().quit()
	return
