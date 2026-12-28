extends Node3D
## Knock-down and get-up check: three MechModels side by side, knocked down at 0.5 s ("blow",
## "pin", "crash" by default), the non-lethal ones told to get up at `rise_at`, frames saved.
## Windowed, self-quitting; run as a scene (the models read the Game autoload):
##   godot --path . --resolution 1200x500 --audio-driver Dummy res://tools/preview_down.tscn -- out_dir [view] [kinds] [rise_at]
## view: "side" (default), "quarter", "front", "top" (close_<view>: one machine, framed close); kinds: comma list
## (blow, legs, crash, pounce, swipe, slam, ram, trample), each optionally kind:from (front, back, left, right:
## where the hit came from), e.g. swipe:left, ram:back; kind:from:rise gets up too (a lethal one doesn't).

var dir := "shots/down"
var view := "side"
var kinds: PackedStringArray = ["blow", "pin", "crash"]
var rise_at := 4.0
var mechs: Array[MechModel] = []
var t := 0.0
var _shot := 0
const SHOTS := [0.45, 0.65, 0.85, 1.0, 1.2, 1.5, 2.0, 2.5, 3.0, 3.5, 4.0, 4.3, 4.6, 4.9, 5.2, 5.6, 6.0]


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		dir = args[0]
	if args.size() > 1:
		view = args[1]
	if args.size() > 2:
		kinds = args[2].split(",")
	if args.size() > 3:
		rise_at = float(args[3])
	DirAccess.make_dir_recursive_absolute(dir)
	var root := self
	for i in kinds.size():
		var m := MechModel.new()
		m.auto_pose = false
		m.position = Vector3((i - (kinds.size() - 1) * 0.5) * 22.0, 0, 0)
		root.add_child(m)
		mechs.append(m)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(400, 400)
	ground.mesh = plane
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.45, 0.47, 0.42)
	ground.material_override = gm
	root.add_child(ground)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 150, 0)
	root.add_child(sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.6, 0.66, 0.72)
	env.environment.ambient_light_color = Color(0.6, 0.6, 0.65)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	root.add_child(env)
	var cam := Camera3D.new()
	cam.fov = 45.0
	root.add_child(cam)
	var close := view.begins_with("close_")  # close_side / close_quarter / close_front
	view = view.trim_prefix("close_")
	match view:
		"front":
			cam.look_at_from_position(Vector3(0, 12, -70), Vector3(0, 5, 0))
		"quarter":
			cam.look_at_from_position(Vector3(-40, 22, -55), Vector3(0, 5, 0))
		"top":
			cam.look_at_from_position(Vector3(0, 75, 22), Vector3(0, 2, 0))
		_:
			for m in mechs:
				m.rotation.y = -PI * 0.5
			cam.look_at_from_position(Vector3(0, 12, 70), Vector3(0, 5, 0))
	if close:  # one machine, framed close
		cam.position = Vector3(0, 4, 0) + (cam.position - Vector3(0, 5, 0)) * 0.42
	cam.current = true


func _process(_d: float) -> void:
	var dt := 1.0 / 60.0
	t += dt
	for i in mechs.size():
		var m := mechs[i]
		if t >= 0.5 and not m.fallen and t < rise_at:
			# kind[:from]: from = front (default), back, left or right (where the hit came from)
			var kd := kinds[i].get_slice(":", 0)
			var fr := kinds[i].get_slice(":", 1) if ":" in kinds[i] else "front"
			var fv: Vector3 = {"front": Vector3(0, 0, -1), "back": Vector3(0, 0, 1), "left": Vector3(-1, 0, 0), "right": Vector3(1, 0, 0)}.get(fr, Vector3(0, 0, -1))
			m.knock_down(kd, fv, not kinds[i].ends_with(":rise"))  # (kind:from:rise gets up too)
		if t >= rise_at and m.fallen and not m.down_lethal:
			m.fallen = false
	if _shot < SHOTS.size() and t >= float(SHOTS[_shot]):
		get_viewport().get_texture().get_image().save_png("%s/%s_%02d_%.2f.png" % [dir, view, _shot, t])
		_shot += 1
	if _shot >= SHOTS.size():
		get_tree().quit()
