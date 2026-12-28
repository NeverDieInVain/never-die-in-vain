extends SceneTree
## tools/hive_look.py's camera: its look.bin (the mesh file's own layout, unpacked) under the rock shader and the hive's lamp, one picture a camera.

var dir := ""


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--look="):
			dir = a.substr(7)
	_go.call_deferred()


func _go() -> void:
	var f := FileAccess.open(dir + "/look.bin", FileAccess.READ)
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/hive_voxel.gdshader")
	var vt: GDScript = load("res://scripts/voxel_tunnels.gd")
	var k := vt.get_script_constant_map()
	mat.set_shader_parameter(&"albedo_tex", k["VOX_ALBEDO"])
	mat.set_shader_parameter(&"rock_n", k["ROCK_N"])
	var world := Node3D.new()
	root.add_child(world)
	for i in f.get_32():
		var c := Vector3(f.get_float(), f.get_float(), f.get_float())
		f.get_float()
		f.get_32()
		f.get_32()
		var nv := f.get_32()
		var ni := f.get_32()
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = f.get_buffer(nv * 12).to_vector3_array()
		arr[Mesh.ARRAY_NORMAL] = f.get_buffer(nv * 12).to_vector3_array()
		arr[Mesh.ARRAY_CUSTOM0] = f.get_buffer(nv * 4)
		arr[Mesh.ARRAY_INDEX] = f.get_buffer(ni * 4).to_int32_array()
		var am := ArrayMesh.new()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, Mesh.ARRAY_CUSTOM_RGBA8_UNORM << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
		var mi := MeshInstance3D.new()
		mi.mesh = am
		mi.material_override = mat
		mi.position = c
		world.add_child(mi)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color.BLACK
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.5, 0.52, 0.56)
	env.ambient_light_energy = 0.12
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.fog_enabled = true
	env.fog_light_color = Color(0.02, 0.022, 0.03)
	env.fog_density = 0.0011
	var we := WorldEnvironment.new()
	we.environment = env
	world.add_child(we)
	var cam := Camera3D.new()
	cam.fov = 75.0
	cam.far = 4000.0
	world.add_child(cam)
	var lamp := SpotLight3D.new()
	lamp.spot_range = 1300.0
	lamp.spot_angle = 48.0
	lamp.spot_attenuation = 0.75
	lamp.light_energy = 50.0
	lamp.position = Vector3(3.0, 5.0, 0.0)
	cam.add_child(lamp)
	cam.make_current()
	for c in JSON.parse_string(FileAccess.get_file_as_string(dir + "/cams.json")):
		var e := Vector3(c["eye"][0], c["eye"][1], c["eye"][2])
		cam.look_at_from_position(e, Vector3(c["at"][0], c["at"][1], c["at"][2]))
		for q in 6:
			await process_frame
		root.get_texture().get_image().save_png(dir + "/" + String(c["name"]) + ".png")
	quit()
