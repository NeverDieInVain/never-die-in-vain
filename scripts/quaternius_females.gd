extends Node3D
## THE FEMALE BODIES ROOM (2026-11-01, the Developer bought the Source pack: "put the different female models in a test
## room for me to view"): the three female bodies of Universal Base Characters [Source] (Regular, Superhero, Teen), each
## in the white and the black underwear set (the pack's Light / Dark textures), side by side on a plain grey floor, playing the Universal Animation Library 1 and 2.
## LEFT / RIGHT: animation   UP / DOWN: hairstyle (all six)   1-6: close up on one   0: all   drag: turn   wheel: zoom
## TEST: -- --qf-test=DIR  shots, then quits.

const DIR := "res://assets/quaternius/ubc_src/"
const BODIES := ["Regular", "Superhero", "Teen"]
const HAIRS := ["Hair_Long", "Hair_Bob", "Hair_Ponytail", "Hair_Ponytail_2", "Hair_Buns", "Hair_SimpleParted",
	"Hair_LongDreads", "Hair_Dreads", "Hair_SlickBack", "Hair_BuzzedFemale", "Hair_Mohawk", ""]
const LIBS := {"ual1": "res://assets/quaternius/ual/UAL1_Standard.glb", "ual2": "res://assets/quaternius/ual2/UAL2.glb"}
const GAP := 1.0

var figs: Array[Node3D] = []
var teen: Array[bool] = []
var players: Array[AnimationPlayer] = []
var hair_i := 0
var anims: PackedStringArray = []
var anim_i := 0
var focus := -1
var cam: Camera3D
var label: Label
var _yaw := 0.0
var _dist := 7.5
var _test_dir := ""


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--qf-test="):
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
	pm.size = Vector2(16, 12)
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
	var i := 0
	for b in BODIES:
		for skin in ["Light", "Dark"]:
			var n: Node3D = (load(DIR + "characters/%s_Female_FullBody.gltf" % b) as PackedScene).instantiate()
			n.position = Vector3((i - 2.5) * GAP, 0, 0)
			add_child(n)
			if skin == "Light":
				_light_skin(n, b)
			var ap := AnimationPlayer.new()
			n.add_child(ap)
			ap.root_node = ap.get_path_to(n)
			for k in libs:
				ap.add_animation_library(k, libs[k])
			var tag := Label3D.new()
			tag.text = "%d  %s (%s)" % [i + 1, b, "white set" if skin == "Light" else "black set"]
			tag.position = n.position + Vector3(0, 2.05, 0)
			tag.font_size = 40
			tag.pixel_size = 0.0025
			tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			add_child(tag)
			figs.append(n)
			teen.append(b == "Teen")
			players.append(ap)
			_attach(i, "Eyebrows_Teen" if b == "Teen" else "Eyebrows_Female", "Brows")
			i += 1
	_set_hair()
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
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--qf-faces="):
			_run_faces(a.substr(11))


## The gltfs carry the Dark texture (black underwear); Light (white) is the same UV layout, so only the albedo is swapped.
func _light_skin(n: Node3D, body: String) -> void:
	var tex := load(DIR + "characters/T_%s_Female_Light_BaseColor.png" % body) as Texture2D
	for mi: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
		for s in mi.mesh.get_surface_count():
			var m := mi.get_active_material(s) as StandardMaterial3D
			if m and m.albedo_texture and "Dark_BaseColor" in m.albedo_texture.resource_path:
				m = m.duplicate()
				m.albedo_texture = tex
				mi.set_surface_override_material(s, m)


func _attach(i: int, piece: String, node_name: String) -> void:
	var sk := figs[i].get_node("Armature/Skeleton3D") as Skeleton3D
	var old := sk.get_node_or_null(node_name)
	if old:
		old.free()
	if piece == "":
		return
	var ba := BoneAttachment3D.new()  # (modelled at the rest pose: carried by the head bone)
	ba.name = node_name
	ba.bone_name = "Head"
	sk.add_child(ba)
	var h: Node3D = (load(DIR + "hair/%s.gltf" % piece) as PackedScene).instantiate()
	h.transform = sk.get_bone_global_rest(sk.find_bone("Head")).affine_inverse()
	ba.add_child(h)


func _set_hair() -> void:
	var h: String = HAIRS[hair_i % HAIRS.size()]
	for i in figs.size():
		_attach(i, h + "_Teen" if h != "" and teen[i] else h, "HairAttach")


func _play() -> void:
	var a: String = anims[anim_i]
	for ap in players:
		ap.get_animation(a).loop_mode = Animation.LOOP_LINEAR
		ap.play(a)
	var h: String = HAIRS[hair_i % HAIRS.size()]
	label.text = "%s   (%d / %d)      hair: %s      LEFT/RIGHT animation   UP/DOWN hair   1-6 close up   0 all   drag turn   wheel zoom" % [
		a, anim_i + 1, anims.size(), h.trim_prefix("Hair_") if h != "" else "none"]


func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed:
		var k := (e as InputEventKey).keycode
		match k:
			KEY_RIGHT: anim_i = (anim_i + 1) % anims.size(); _play()
			KEY_LEFT: anim_i = (anim_i - 1 + anims.size()) % anims.size(); _play()
			KEY_UP: hair_i += 1; _set_hair(); _play()
			KEY_DOWN: hair_i = (hair_i - 1 + HAIRS.size()) % HAIRS.size(); _set_hair(); _play()
			KEY_0: focus = -1; _dist = 7.5
		if k >= KEY_1 and k <= KEY_6:
			focus = k - KEY_1
			_dist = 2.6
	if e is InputEventMouseMotion and (e as InputEventMouseMotion).button_mask & MOUSE_BUTTON_MASK_LEFT:
		_yaw -= (e as InputEventMouseMotion).relative.x * 0.01
	if e is InputEventMouseButton and e.pressed:
		if (e as InputEventMouseButton).button_index == MOUSE_BUTTON_WHEEL_UP:
			_dist = maxf(1.0, _dist - 0.3)
		elif (e as InputEventMouseButton).button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_dist = minf(14.0, _dist + 0.3)


func _process(_dt: float) -> void:
	var t := Vector3(0, 0.95, 0) if focus < 0 else figs[focus].position + Vector3(0, 1.1, 0)
	cam.position = t + Vector3(sin(_yaw), 0.18, cos(_yaw)) * _dist
	cam.look_at(t)


func _shot(name: String) -> void:
	await get_tree().create_timer(0.8).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_test_dir.path_join("qf_%s.png" % name))


## -- --qf-faces=DIR: each face close up (no hair), front and three-quarter, idle paused, then quits.
func _run_faces(dir: String) -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	_test_dir = dir
	label.visible = false
	hair_i = HAIRS.size() - 1
	_set_hair()
	await get_tree().create_timer(0.5).timeout
	for ap in players:
		ap.pause()
	cam.fov = 20.0
	set_process(false)
	for i in [0, 2, 4]:
		var sk := figs[i].get_node("Armature/Skeleton3D") as Skeleton3D
		var head := sk.global_transform * sk.get_bone_global_pose(sk.find_bone("Head"))
		var t := head.origin + Vector3(0, 0.09, 0)
		for v in [["front", 0.0], ["three_quarter", 0.6]]:
			cam.position = t + Vector3(sin(v[1]), 0.0, cos(v[1])) * 0.85
			cam.look_at(t)
			await _shot("face_%s_%s" % [BODIES[i / 2], v[0]])
	get_tree().quit()


func _run_test() -> void:
	DirAccess.make_dir_recursive_absolute(_test_dir)
	await _shot("all_idle")
	hair_i = 1; _set_hair(); _play()
	focus = 5; _dist = 2.6
	await _shot("teen_dark_bob")
	focus = 0
	await _shot("regular_light_bob")
	focus = -1; _dist = 7.5; _yaw = PI * 0.8
	await _shot("all_back")
	print("QF TEST: shots in ", _test_dir)
	get_tree().quit()
