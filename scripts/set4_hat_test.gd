extends Node3D
## Hats on every set 4 hairstyle (Set4Hat): one row of heads, the hat on each (hat hair where the style needs it), the
## shot saved and quit. -- <png> <hat or eyewear id | none> [--male] [--side] [--back] [--outfit=casual|hardsuit|uniform] [--iso]


func _ready() -> void:
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.32, 0.3, 0.28)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.8, 0.8, 0.85)
	env.environment.ambient_light_energy = 0.7
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-35, 15, 0)
	add_child(sun)
	var args := OS.get_cmdline_user_args()
	var hat := String(args[1]) if args.size() > 1 else "none"
	var male := "--male" in args
	var outfit := "casual"
	for a in args:
		if a.begins_with("--outfit="):
			outfit = a.substr(9)
	var styles: Array = Set4Pilot.hairs(male)
	var turn := deg_to_rad(-25.0)
	if "--side" in args:
		turn = deg_to_rad(-90.0)
	elif "--back" in args:
		turn = deg_to_rad(155.0)
	var top := 0.0
	for i in styles.size():
		var look := {"body": "male" if male else "female", "set4_hair": styles[i]}
		if hat != "none":
			look["cos"] = {"eyes": hat} if hat.begins_with("eye_") else {"head": hat}
		look["set4"] = Set4Pilot.path_for(look, outfit)
		if "--iso" in args:  # (as the lobby and the wardrobe build it: ChibiLobby.iso_look)
			look["skin"] = 1
			look = load("res://scripts/chibi_lobby.gd").iso_look(look, outfit)
		var h := Node3D.new()
		h.position = Vector3(i * 0.45, 0, 0)
		h.scale = Vector3.ONE * Set4Pilot.LOBBY_SCALE
		h.rotation.y = PI + turn
		add_child(h)
		var c := Chibi.new()
		h.add_child(c)
		c.setup(look)
		if i == 0 and hat != "none":
			print("HATFIT %s priced %d owned-able %s fit %s" % [hat, Cosmetics.price(hat), not Cosmetics.item(hat).is_empty(), Set4Hat.fit_of(Cosmetics.item(hat))])
		print("HATTEST %s %s -> %s cos %s" % [styles[i], hat, String(look["set4"]).get_file(), look.get("cos", "-")])
	await get_tree().process_frame
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	add_child(cam)
	var mid := (styles.size() - 1) * 0.45 * 0.5
	var hy := 1.30  # (her head, in the holder: 1.437 tall)
	cam.size = 0.56  # (run it 300 px a head wide, 380 high)
	cam.look_at_from_position(Vector3(mid, hy, 10.0), Vector3(mid, hy, 0.0))
	await get_tree().create_timer(0.8).timeout
	await RenderingServer.frame_post_draw
	if not args.is_empty():
		get_viewport().get_texture().get_image().save_png(args[0])
	get_tree().quit()
