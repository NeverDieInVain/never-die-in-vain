extends Node3D
## The lore cockpit whole and solid, from the pilot's eye, in the cockpit's own light, no HUD: a thumbnail's plate (the Developer
## 2026-12-14). Windowed, quits itself:
##   Godot --path . tools/thumb_lore_cockpit.tscn -- --out=DIR [--name=N] [--fov=80] [--pitch=-14] [--eye=x,y,z]

var vp: SubViewport
var frames := 0
var out := ""
var nm := "cockpit"


func _ready() -> void:
	var fov := 80.0
	var pitch := -14.0
	var eye := Vector3(0, 0, 0)
	for a in OS.get_cmdline_user_args():
		var v := a.get_slice("=", 1)
		if a.begins_with("--out="):
			out = v
		elif a.begins_with("--name="):
			nm = v
		elif a.begins_with("--fov="):
			fov = float(v)
		elif a.begins_with("--pitch="):
			pitch = float(v)
		elif a.begins_with("--eye="):
			var p := v.split_floats(",")
			eye = Vector3(p[0], p[1], p[2])
	vp = SubViewport.new()
	vp.size = Vector2i(1920, 1080)
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_8X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.01, 0.012, 0.02)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.32, 0.36, 0.44)
	env.environment.ambient_light_energy = 0.7
	env.environment.glow_enabled = true
	env.environment.glow_intensity = 0.5
	vp.add_child(env)
	var light := OmniLight3D.new()
	light.position = Vector3(0, 0.5, 0.1)
	light.omni_range = 4.0
	light.light_color = Color(0.7, 0.8, 1.0)
	light.light_energy = 0.6
	vp.add_child(light)
	var root := Node3D.new()
	root.position.z = -CockpitLore.EYE_Z
	vp.add_child(root)
	var seat := CockpitLore._meshes(CockpitLore.BLOCK)
	for k: String in seat:
		var t := "lore_block" if k == "block" else "lore_" + k
		CockpitLore._add(root, seat[k], _solid(CockpitLore._ghost(1.0, t + "_albedo.png", t + "_normal.png")))
	var room := CockpitLore._meshes(CockpitLore.MODULE)
	for k: String in room:
		if k == "glass":
			continue
		var m := CockpitLore._ghost(1.0, "lore_module_albedo.png") if k == "module" else CockpitLore._ghost(1.0, "", "", true)
		if k == "glow":
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		CockpitLore._add(root, room[k], _solid(m))
	root.add_child((load(CockpitLore.BODY) as PackedScene).instantiate())
	var cam := Camera3D.new()
	cam.fov = fov
	cam.near = 0.02
	cam.position = eye
	cam.rotation_degrees.x = pitch
	vp.add_child(cam)
	cam.current = true


func _solid(m: StandardMaterial3D) -> StandardMaterial3D:
	m.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
	return m


func _process(_dt: float) -> void:
	frames += 1
	if frames == 40:
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		vp.get_texture().get_image().save_png(out.path_join(nm + ".png"))
		print("saved ", nm)
		get_tree().quit()
