extends Node3D
## The A-6 Intruder TSA (Japan: Type-81 Wadatsumi) (assets/units/a6/a6_wadatsumi.glb, tools/blender/a6_wadatsumi.py) on a grey floor, playing
## its walk (or --a6anim=idle), in a livery (--a6livery=<preset>: A6Livery.PRESETS), turned --a6yaw=<deg>, its barrels hot --a6heat=<pods>,<wrists>, its arms laid on a point --a6armat=x,y,z (A6Aim), the camera in front (or --a6cam=x,y,z@tx,ty,tz). Run with --write-movie for a capture:
## godot --path . --write-movie out.png --fixed-fps 30 res://tools/a6_preview.tscn -- --a6anim=walk


func _ready() -> void:
	var anim := "walk"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--a6anim="):
			anim = a.substr(9)
	var m := (load("res://assets/units/a6/a6_wadatsumi.glb") as PackedScene).instantiate()
	add_child(m)
	var liv := A6Livery.DEFAULT
	var yaw := 0.0
	var heat := Vector2.ZERO
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--a6livery="):
			liv = a.substr(11)
		elif a.begins_with("--a6yaw="):
			yaw = float(a.substr(8))
		elif a.begins_with("--a6heat="):  # (pods,wrists 0-1: the barrels' heat)
			var hv := a.substr(9).split_floats(",")
			heat = Vector2(hv[0], hv[1] if hv.size() > 1 else hv[0])
	A6Livery.apply(m, liv)
	A6Livery.set_heat(m, heat.x, heat.y)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--a6dmg="):  # (its wear 0-1: A6Livery.set_damage)
			A6Livery.set_damage(m, float(a.substr(8)))
	m.rotation_degrees.y = yaw
	var ap := m.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if ap:
		print("A6 ANIMS: ", ap.get_animation_list())
		ap.get_animation(anim).loop_mode = Animation.LOOP_LINEAR
		ap.play(anim)
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--a6rate="):  # (the game's pace: its speed / "walk_speed", e.g. 3.5 / 5 = 0.7)
				ap.speed_scale = float(a.substr(9))
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--a6armat="):  # (the arms laid on this world point, as on the wrist guns' target: A6Aim)
			var t := a.substr(10).split_floats(",")
			var aim := A6Aim.new()
			aim.arm_at = Vector3(t[0], t[1], t[2])
			aim.pod_at = aim.arm_at  # (and the pods on their pylons)
			(m.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D).add_child(aim)
			var dot := MeshInstance3D.new()
			var sm := SphereMesh.new()
			sm.radius = 1.0
			sm.height = 2.0
			dot.mesh = sm
			dot.position = aim.arm_at
			add_child(dot)
	var floor_ := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(600, 600)
	floor_.mesh = pm
	add_child(floor_)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, 160, 0)  # (the front lit)
	add_child(sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.55, 0.57, 0.6)
	env.environment.ambient_light_color = Color(0.6, 0.6, 0.65)
	env.environment.ambient_light_energy = 0.8
	add_child(env)
	var cam := Camera3D.new()
	cam.fov = 40.0
	add_child(cam)
	cam.look_at_from_position(Vector3(0, 13, -62), Vector3(0, 12, 0))  # (in front: the model turned by --a6yaw)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--a6cam="):
			var pq := a.substr(8).split("@")
			var p0 := pq[0].split_floats(",")
			var p1 := pq[1].split_floats(",")
			cam.look_at_from_position(Vector3(p0[0], p0[1], p0[2]), Vector3(p1[0], p1[1], p1[2]))
	cam.current = true
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--a6f4="):  # (the F-4 Gekishin standing this far to the A-6's side, for size: MechModel "f4")
			var fl: Dictionary = Livery.normalize(Livery.DEFAULT)
			fl["pintle"] = "bare"  # (nothing on its back pylons: the size, not the kit)
			var f4 := MechModel.new(Color.WHITE, Color.WHITE, true, fl, 4, "f4")
			f4.throttle = 0.0
			f4.thrust_dir = Vector3.ZERO
			f4.grounded = true
			add_child(f4)
			f4.set_unarmed(true)
			f4.position = Vector3(float(a.substr(7)), 0, 0)
			f4.rotation_degrees.y = yaw  # (facing the camera, as the A-6)
		elif a.begins_with("--a6orbit="):  # (deg/s: the camera circles the scene's middle)
			_orbit = float(a.substr(10))
			_cam = cam


var _orbit := 0.0
var _cam: Camera3D
var _t := 0.0


func _process(d: float) -> void:
	if _cam == null:
		return
	_t += d
	var mid := Vector3(-8, 11, 0)
	var r := Vector2(_cam.position.x - mid.x, _cam.position.z).length() if _t <= d else _r
	if _t <= d:
		_r = r
		_a0 = atan2(_cam.position.z, _cam.position.x - mid.x)
		_h = _cam.position.y
	var ang := _a0 + deg_to_rad(_orbit) * _t
	_cam.look_at_from_position(mid + Vector3(cos(ang) * _r, _h - mid.y, sin(ang) * _r), mid)


var _r := 0.0
var _a0 := 0.0
var _h := 0.0
