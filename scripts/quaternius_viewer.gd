extends Node3D
## THE QUATERNIUS VIEWER (2026-10-26, the Developer: "just a blank background for now for me to check"): the Universal
## Base Characters (male and female, with hair) on a plain grey floor, playing the Universal Animation Library 1 and 2.
## LEFT / RIGHT: previous / next animation (both figures)   UP / DOWN: the female's / male's hairstyle   drag: turn them
## wheel: zoom.   TEST: -- --qv-test=DIR  shots of a few animations, then quits.

const BODIES := ["res://assets/quaternius/ubc/characters/Superhero_Female_FullBody.gltf", "res://assets/quaternius/ubc/characters/Superhero_Male_FullBody.gltf"]
const HAIRS := ["Hair_Long", "Hair_Buns", "Hair_SimpleParted", "Hair_Buzzed", "Hair_BuzzedFemale", "Hair_Beard", ""]
const LIBS := {"ual1": "res://assets/quaternius/ual/UAL1_Standard.glb", "ual2": "res://assets/quaternius/ual2/UAL2.glb"}

var figs: Array[Node3D] = []
var players: Array[AnimationPlayer] = []
var hair_i := [0, 2]
var anims: PackedStringArray = []
var anim_i := 0
var cam: Camera3D
var label: Label
var _yaw := 0.0
var _dist := 4.2
var _test_dir := ""


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--qv-test="):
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
	var libs := {}
	for k in LIBS:
		var src: Node = (load(LIBS[k]) as PackedScene).instantiate()
		var sap := src.find_child("AnimationPlayer", true, false) as AnimationPlayer
		libs[k] = sap.get_animation_library(sap.get_animation_library_list()[0])
		for n in libs[k].get_animation_list():
			if n != "A_TPose":
				anims.append("%s/%s" % [k, n])
		src.free()
	for i in 2:
		var n: Node3D = (load(BODIES[i]) as PackedScene).instantiate()
		n.position = Vector3(-0.55 + i * 1.1, 0, 0)
		add_child(n)
		var ap := AnimationPlayer.new()
		n.add_child(ap)
		ap.root_node = ap.get_path_to(n)
		for k in libs:
			ap.add_animation_library(k, libs[k])
		figs.append(n)
		players.append(ap)
		_set_hair(i)
	cam = Camera3D.new()
	cam.fov = 35.0
	add_child(cam)
	label = Label.new()
	label.position = Vector2(16, 12)
	label.add_theme_font_size_override("font_size", 20)
	add_child(label)
	anim_i = maxi(anims.find("ual1/Idle"), 0)
	_play()
	if _test_dir != "":
		_run_test()


func _set_hair(i: int) -> void:
	var sk := figs[i].get_node("Armature/Skeleton3D") as Skeleton3D
	var old := sk.get_node_or_null("HairAttach")
	if old:
		old.free()
	var h_name: String = HAIRS[hair_i[i] % HAIRS.size()]
	if h_name == "":
		return
	var ba := BoneAttachment3D.new()  # (the hair is modelled at the rest pose: carried by the head bone)
	ba.name = "HairAttach"
	ba.bone_name = "Head"
	sk.add_child(ba)
	var h: Node3D = (load("res://assets/quaternius/ubc/hair/%s.gltf" % h_name) as PackedScene).instantiate()
	h.transform = sk.get_bone_global_rest(sk.find_bone("Head")).affine_inverse()
	ba.add_child(h)


func _play() -> void:
	var a: String = anims[anim_i]
	for ap in players:
		ap.get_animation(a).loop_mode = Animation.LOOP_LINEAR
		ap.play(a)
	label.text = "%s   (%d / %d)      LEFT/RIGHT animation   UP/DOWN hair (female/male): %s / %s   drag turn   wheel zoom" % [
		a, anim_i + 1, anims.size(), HAIRS[hair_i[0] % HAIRS.size()], HAIRS[hair_i[1] % HAIRS.size()]]


func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed:
		match (e as InputEventKey).keycode:
			KEY_RIGHT: anim_i = (anim_i + 1) % anims.size(); _play()
			KEY_LEFT: anim_i = (anim_i - 1 + anims.size()) % anims.size(); _play()
			KEY_UP: hair_i[0] += 1; _set_hair(0); _play()
			KEY_DOWN: hair_i[1] += 1; _set_hair(1); _play()
	if e is InputEventMouseMotion and (e as InputEventMouseMotion).button_mask & MOUSE_BUTTON_MASK_LEFT:
		_yaw -= (e as InputEventMouseMotion).relative.x * 0.01
	if e is InputEventMouseButton and e.pressed:
		if (e as InputEventMouseButton).button_index == MOUSE_BUTTON_WHEEL_UP:
			_dist = maxf(1.5, _dist - 0.3)
		elif (e as InputEventMouseButton).button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_dist = minf(9.0, _dist + 0.3)


func _process(_dt: float) -> void:
	var t := Vector3(0, 0.95, 0)
	cam.position = t + Vector3(sin(_yaw), 0.18, cos(_yaw)) * _dist
	cam.look_at(t)


func _run_test() -> void:
	DirAccess.make_dir_recursive_absolute(_test_dir)
	for a in ["ual1/Idle", "ual1/Idle_Talking", "ual1/Sitting_Idle", "ual2/Idle_FoldArms", "ual1/Walk"]:
		anim_i = maxi(anims.find(a), 0)
		_play()
		await get_tree().create_timer(0.8).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(_test_dir.path_join("qv_%s.png" % a.replace("/", "_")))
	_yaw = PI * 0.8
	await get_tree().create_timer(0.3).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_test_dir.path_join("qv_back.png"))
	print("QV TEST: shots in ", _test_dir)
	get_tree().quit()
