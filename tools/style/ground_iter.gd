extends SceneTree
## Fast ground look iteration (graphics layer 1): just the terrain (TerrainView, the game's own rings,
## materials and light: the clear-weather look weather.gd gives it) from fixed cameras on Kitayama's
## test patch, at 1920x1080 with MSAA 2x. Windowed (a headless run has no GPU), self-quitting, ~5 s.
##   godot --path . --audio-driver Dummy --resolution 1920x1080 -s tools/style/ground_iter.gd -- --out=DIR --tag=NAME [--classic]
## Writes DIR/NAME_low.png (15 m up, the reference's framing), NAME_foot.png (a pilot on foot),
## NAME_over.png (120 m up, the patch's spread) and prints GROUNDGPU (the world's GPU ms per view).

const VIEWS := [
	["low", Vector3(-500.0, 15.0, 10120.0), Vector3(-500.0, 0.0, 9900.0)],
	["foot", Vector3(-470.0, 1.8, 10000.0), Vector3(-480.0, 0.0, 9960.0)],
	["over", Vector3(-500.0, 120.0, 10250.0), Vector3(-500.0, 0.0, 9800.0)],
]

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var out := "."
	var tag := "g"
	var classic := false
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.substr(6)
		elif a.begins_with("--tag="): tag = a.substr(6)
		elif a == "--classic": classic = true
	DirAccess.make_dir_recursive_absolute(out)
	var T = root.get_node("Terrain")
	var G = root.get_node("Game")
	T.set_zone("kitayama")
	root.msaa_3d = Viewport.MSAA_2X
	var w := Node3D.new()
	root.add_child(w)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	var sky := Sky.new()
	var ps := ProceduralSkyMaterial.new()
	ps.sky_top_color = Color(0.32, 0.5, 0.82)
	ps.sky_horizon_color = Color(0.72, 0.8, 0.88)
	ps.ground_horizon_color = Color(0.72, 0.8, 0.88)
	sky.sky_material = ps
	e.background_mode = Environment.BG_SKY
	e.sky = sky
	e.fog_enabled = true
	e.fog_light_color = Color(0.7, 0.76, 0.84)
	e.fog_density = 0.00008
	env.environment = e
	w.add_child(env)
	var view = load("res://scripts/terrain_view.gd").new()
	w.add_child(view)
	view.set_ground(0 if classic else 1)
	view.set_look(Vector3(0.4, 0.75, 0.3), Color(1, 1, 1), 0.0, Color(0.6, 0.64, 0.68))
	var cam := Camera3D.new()
	cam.fov = 70.0
	cam.far = 30000.0
	w.add_child(cam)
	cam.make_current()
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	for v in VIEWS:
		var p: Vector3 = v[1]
		var t: Vector3 = v[2]
		var pos := Vector3(p.x, T.surface(p.x, p.z) + p.y, p.z)
		var at := Vector3(t.x, T.surface(t.x, t.z) + t.y, t.z)
		G.origin = Vector3(pos.x, 0.0, pos.z)
		RenderingServer.global_shader_parameter_set("origin_xz", Vector2(pos.x, pos.z))
		view.follow(pos)
		cam.position = G.to_render(pos)
		cam.look_at(G.to_render(at))
		for i in 8:
			await process_frame
		var gpu := 0.0
		for i in 20:
			await process_frame
			gpu += RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid())
		await RenderingServer.frame_post_draw
		var f: String = out.path_join("%s_%s.png" % [tag, v[0]])
		root.get_texture().get_image().save_png(f)
		print("GROUNDGPU %s %s %.3f ms" % [tag, v[0], gpu / 20.0])
	quit()
