extends Node3D
## THE FAR POSE beside today's, on screen: one machine twice, moved alike, DIST m off, the size a 1440p screen shows it
## (a 1280 x 720 piece of it). Left as now (posed every PER-th frame, crude), right from the table. Fades in and out of the full
## pose at the start of each move's second half (as a zoom would), so the change-over is seen too.
##   godot --path . --position 1900,600 --write-movie <out.avi> --fixed-fps 60 res://tools/far_pose_clip.tscn -- [style] [--dist=100]

const MOVES := [
	["STANDING", Vector3.ZERO, 0.0, 0.3, true, 0.0],
	["WALKING", Vector3(0, 0, 10), 0.0, 0.35, true, 0.0],
	["RUNNING", Vector3(0, 0, 25), 0.0, 0.42, true, 0.0],
	["RUNNING SIDEWAYS", Vector3(25, 0, 0), 0.0, 0.42, true, 0.0],
	["WALKING, DIAGONAL", Vector3(7, 0, 7), 0.0, 0.35, true, 0.0],
	["HOVERING", Vector3.ZERO, 0.0, 0.5, false, 0.0],
	["JUMP MODE, FORWARD", Vector3(0, 0, 60), 0.0, 0.7, false, 0.0],
	["NOE", Vector3(0, 0, 90), 1.0, 0.75, false, 0.0],
]
const LEN := 4.0
const PER := 3
const VIEW := 0.55  # the camera ahead of them and to the side (rad)
var ms: Array[MechModel] = []
var _t := 0.0
var _n := 0
var _lab: Label
var _cam: Camera3D
var _dist := 100.0


func _ready() -> void:
	var st := "f4"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--dist="):
			_dist = float(a.substr(7))
		elif not a.begins_with("--"):
			st = a
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.55, 0.6, 0.66)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.7, 0.74, 0.8)
	env.ambient_light_energy = 0.6
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42, 35, 0)
	add_child(sun)
	var liv := Livery.normalize(Livery.DEFAULT)
	liv["rifle"] = WeaponMeshes.DEFAULT_RIFLE
	for k in 2:
		var m := MechModel.new(Color.WHITE, Color.WHITE, true, liv, 1, st)
		add_child(m)
		m.set_process(false)
		m.position = Vector3(-cos(VIEW), 0, sin(VIEW)) * (-15.0 if k == 0 else 15.0)  # (left and right of the picture)
		ms.append(m)
	FarPose.table_for(ms[1])
	_cam = Camera3D.new()
	add_child(_cam)
	_cam.far = 2000.0
	_cam.fov = rad_to_deg(2.0 * atan(36.0 / 100.0))  # (720 rows of a 1440p screen)
	_cam.current = true
	var cl := CanvasLayer.new()
	add_child(cl)
	_lab = Label.new()
	_lab.position = Vector2(20, 12)
	_lab.add_theme_font_size_override("font_size", 20)
	cl.add_child(_lab)
	for k in 2:
		var l := Label.new()
		l.text = "NOW" if k == 0 else "BAKED"
		l.position = Vector2(450 if k == 0 else 770, 560)
		l.add_theme_font_size_override("font_size", 22)
		cl.add_child(l)


func _process(dt: float) -> void:
	var i := int(_t / LEN)
	if i >= MOVES.size():
		get_tree().quit()
		return
	var mv: Array = MOVES[i]
	var u := fmod(_t, LEN)
	_t += dt
	_n += 1
	var v: Vector3 = mv[1]
	var step := Vector3(v.x, v.y, -v.z) * dt
	for k in 2:
		var m := ms[k]
		m.stance = move_toward(m.stance, mv[2], dt * 2.5)
		m.throttle = mv[3]
		m.grounded = mv[4]
		m.position += step
		m.position.y = move_toward(m.position.y, 0.0 if m.grounded else 10.0, dt * 20.0)
		m.aim = Vector2(sin(_t * 0.9) * 0.15, sin(_t * 0.7) * 0.5)
		m.arms_up = 1.0
		m.thrust_dir = Vector3(0, 0.37, 0)
		if m.grounded:
			m.stride += Vector2(v.x, v.z).length() * dt / 7.0
		m._anim_px = 1e9 if u > LEN * 0.5 and u < LEN * 0.5 + 0.4 else 50.0
	if _n % PER == 0:
		var pd := dt * PER
		ms[0]._crude = true
		ms[0]._plain = true
		ms[0]._pose(pd)
		if not FarPose.run(ms[1], pd):
			ms[1]._pose(pd)
			FarPose.after_full(ms[1], pd)
	var mid := (ms[0].position + ms[1].position) * 0.5
	mid.y = 9.0
	var a := VIEW
	_cam.position = mid + Vector3(-sin(a) * _dist, 6.0, -cos(a) * _dist)
	_cam.look_at(mid + Vector3(0, 3, 0))
	_lab.text = "%s   %d m at 1440p" % [mv[0], int(_dist)]
