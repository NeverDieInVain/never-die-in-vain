extends Node3D
## THE BOZO VIEWER (2026-10-28, the Developer: "can you import one character into godot"): one BoZo Anime Pack preset
## (built by tools/bozo/bake_preset.py + build_preset.py) standing on a plain grey floor in its rest pose.
## drag: turn   wheel: zoom.   TEST: -- --bv-test=DIR  front / side / back / face shots, then quits.

const MODEL := "res://assets/characters/bozo/jackal.glb"

var cam: Camera3D
var _yaw := 0.0
var _dist := 3.6
var _target := Vector3(0, 0.95, 0)
var _test_dir := ""


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--bv-test="):
			_test_dir = a.substr(10)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.32, 0.33, 0.36)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(1, 1, 1)
	env.ambient_light_energy = 0.5
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, 30, 0)
	sun.light_energy = 1.1
	sun.shadow_enabled = true
	add_child(sun)
	var floor_mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(12, 12)
	floor_mi.mesh = pm
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.42, 0.43, 0.46)
	floor_mi.material_override = fm
	add_child(floor_mi)
	add_child((load(MODEL) as PackedScene).instantiate())
	cam = Camera3D.new()
	cam.fov = 35.0
	add_child(cam)
	var label := Label.new()
	label.position = Vector2(16, 12)
	label.add_theme_font_size_override("font_size", 20)
	label.text = "BoZo: %s      drag turn   wheel zoom" % MODEL.get_file().get_basename()
	add_child(label)
	if _test_dir != "":
		_run_test()


func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion and (e as InputEventMouseMotion).button_mask & MOUSE_BUTTON_MASK_LEFT:
		_yaw -= (e as InputEventMouseMotion).relative.x * 0.01
	if e is InputEventMouseButton and e.pressed:
		if (e as InputEventMouseButton).button_index == MOUSE_BUTTON_WHEEL_UP:
			_dist = maxf(0.6, _dist - 0.3)
		elif (e as InputEventMouseButton).button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_dist = minf(9.0, _dist + 0.3)


func _process(_dt: float) -> void:
	cam.position = _target + Vector3(sin(_yaw), 0.12, cos(_yaw)) * _dist
	cam.look_at(_target)


func _run_test() -> void:
	DirAccess.make_dir_recursive_absolute(_test_dir)
	for shot in [["front", 0.0], ["side", PI * 0.5], ["back", PI]]:
		_yaw = shot[1]
		await get_tree().create_timer(0.4).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(_test_dir.path_join("bv_%s.png" % shot[0]))
	_yaw = 0.0
	_dist = 0.75
	_target = Vector3(0, 1.6, 0)
	await get_tree().create_timer(0.3).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_test_dir.path_join("bv_face.png"))
	print("BV TEST: shots in ", _test_dir)
	get_tree().quit()
