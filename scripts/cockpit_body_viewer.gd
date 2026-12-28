extends Node3D
## THE COCKPIT BODY VIEWER (2026-10-31, the Developer: "give me a debug scene to view both easily"): the first-person
## cockpit bodies in their seats side by side: male and female, the default build and the "ref" variant
## (CKVAR=ref, after GPT's proportion sheet). Posed at rest (the seat, arms to the sticks); no hands (the cockpit's
## fingers are CockpitDress's), and the backs are culled for the pilot's eye, so the view from behind shows holes.
## drag: turn   right-drag: tilt   wheel: zoom   1-4: one body   0: all   B: the female's bust
## TEST: -- --cbv-test=DIR  front / oblique / close shots, then quits. --cbv-cam=NAME:SLOT:tx,ty,tz:yaw,pitch,dist
## (repeatable) takes only those shots instead: a close-up at a point on that slot's body (its own coordinates).

const SLOTS := [["male", ""], ["male", "ref"], ["female", ""], ["female", "ref"]]
const GAP := 2.0  # m between the seats (the arms span ~1.6 m)
const BUSTS := [0.45, 0.6, 0.75, 1.0]

var cam: Camera3D
var label: Label
var _yaw := 0.0
var _pitch := 0.25
var _dist := 8.0
var _target := Vector3(0, -0.8, 0)
var _focus := -1
var _bust_i := 1
var _bodies: Array[Node3D] = []
var _slots: Array[Node3D] = []
var _seat_mat: StandardMaterial3D
var _test_dir := ""
var _cams: Array[String] = []


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--cbv-test="):
			_test_dir = a.substr(11)
		elif a.begins_with("--cbv-cam="):
			_cams.append(a.substr(10))
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.32, 0.33, 0.36)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(1, 1, 1)
	env.ambient_light_energy = 0.45
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-35, 160, 0)  # (from the front: the bodies face -z)
	sun.light_energy = 1.2
	add_child(sun)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-20, -40, 0)
	fill.light_energy = 0.4
	add_child(fill)
	_seat_mat = StandardMaterial3D.new()
	var tex := "res://assets/cockpit/seat_albedo.png"
	if ResourceLoader.exists(tex):
		_seat_mat.albedo_texture = load(tex)
	_seat_mat.roughness = 0.8
	for i in SLOTS.size():
		var slot := Node3D.new()
		slot.position = Vector3(_x(i), 0, 0)
		add_child(slot)
		_slots.append(slot)
		_add_seat(slot)
		var t := Label3D.new()
		t.text = "%s  %s" % [String(SLOTS[i][0]).to_upper(), "REF VARIANT" if SLOTS[i][1] != "" else "CURRENT"]
		t.position = Vector3(0, 0.15, 0)
		t.font_size = 40
		t.pixel_size = 0.0022
		t.outline_size = 8
		t.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		slot.add_child(t)
		_bodies.append(null)
	_build_bodies()
	cam = Camera3D.new()
	cam.fov = 35.0
	add_child(cam)
	label = Label.new()
	label.position = Vector2(16, 12)
	label.add_theme_font_size_override("font_size", 20)
	add_child(label)
	_update_label()
	if _test_dir != "":
		_run_test()


func _x(i: int) -> float:  # (left to right as seen from the front, which looks along +z: -x is screen right)
	return -(i - 1.5) * GAP


func _add_seat(slot: Node3D) -> void:
	var path := "res://assets/cockpit/seat.glb"
	if not ResourceLoader.exists(path):
		return
	var sc := (load(path) as PackedScene).instantiate()
	for mi: MeshInstance3D in sc.find_children("*", "MeshInstance3D", true, false):
		var s := MeshInstance3D.new()
		s.mesh = mi.mesh
		s.material_override = _seat_mat
		slot.add_child(s)
	sc.free()


func _build_bodies() -> void:
	for i in SLOTS.size():
		if _bodies[i] != null:
			_bodies[i].queue_free()
		var b := CockpitBody.new()
		CockpitBody.variant = SLOTS[i][1]
		var look := {"body": SLOTS[i][0], "bust": BUSTS[_bust_i]}
		if b.setup(look):
			_slots[i].add_child(b)
			_bodies[i] = b
		else:
			b.free()
			_bodies[i] = null
	CockpitBody.variant = ""


func _update_label() -> void:
	label.text = "COCKPIT BODIES   drag turn   right-drag tilt   wheel zoom   1-4 one body   0 all   B bust (%.2f)" % BUSTS[_bust_i]


func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion:
		var mm := e as InputEventMouseMotion
		if mm.button_mask & MOUSE_BUTTON_MASK_LEFT:
			_yaw -= mm.relative.x * 0.01
		if mm.button_mask & MOUSE_BUTTON_MASK_RIGHT:
			_pitch = clampf(_pitch + mm.relative.y * 0.01, -0.6, 1.4)
	if e is InputEventMouseButton and e.pressed:
		if (e as InputEventMouseButton).button_index == MOUSE_BUTTON_WHEEL_UP:
			_dist = maxf(0.5, _dist * 0.9)
		elif (e as InputEventMouseButton).button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_dist = minf(12.0, _dist / 0.9)
	if e is InputEventKey and e.pressed and not e.echo:
		var k := (e as InputEventKey).keycode
		if k >= KEY_1 and k <= KEY_4:
			_focus_on(k - KEY_1)
		elif k == KEY_0:
			_focus_on(-1)
		elif k == KEY_B:
			_bust_i = (_bust_i + 1) % BUSTS.size()
			_build_bodies()
			_update_label()


func _focus_on(i: int) -> void:
	_focus = i
	if i < 0:
		_target = Vector3(0, -0.8, 0)
		_dist = 8.0
	else:
		_target = Vector3(_x(i), -0.75, -0.2)
		_dist = 1.9


func _process(_dt: float) -> void:
	# (yaw 0: in front of the seats, which face -z)
	var d := Vector3(sin(_yaw) * cos(_pitch), sin(_pitch), -cos(_yaw) * cos(_pitch))
	cam.position = _target + d * _dist
	cam.look_at(_target)


func _shot(name: String) -> void:
	await get_tree().create_timer(0.4).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_test_dir.path_join("cbv_%s.png" % name))


func _run_test() -> void:
	DirAccess.make_dir_recursive_absolute(_test_dir)
	if not _cams.is_empty():
		for c in _cams:
			var f := c.split(":")
			var t := f[2].split_floats(",")
			var o := f[3].split_floats(",")
			_target = Vector3(_x(int(f[1])) + t[0], t[1], t[2])
			_yaw = deg_to_rad(o[0])
			_pitch = deg_to_rad(o[1])
			_dist = o[2]
			await _shot(f[0])
		get_tree().quit()
		return
	await _shot("all")
	_yaw = 0.6
	await _shot("oblique")
	_yaw = 0.0
	_focus_on(3)
	await _shot("female_ref")
	_yaw = 1.1
	await _shot("female_ref_side")
	_yaw = 0.0
	_focus_on(1)
	await _shot("male_ref")
	print("CBV TEST: shots in ", _test_dir)
	get_tree().quit()
