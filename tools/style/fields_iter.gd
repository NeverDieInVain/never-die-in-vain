extends SceneTree
## FARM FIELDS look iteration (tools/style/ground_iter.gd's twin): just the terrain (TerrainView, the
## game's own rings and materials, GROUND PAINTERLY, the clear-weather light) from fixed cameras over
## Kitayama's farmland, 1920x1080 MSAA 2x. Windowed (a headless run has no GPU), self-quitting.
##   godot --path . --audio-driver Dummy --resolution 1920x1080 -s tools/style/fields_iter.gd -- --out=DIR --tag=NAME [--classic] [--fields=off] [--views=a,b]
## Writes DIR/NAME_<view>.png and prints GROUNDGPU (the world's GPU ms per view). No props (the farm
## items need the game: tools/trailer/capture.sh).

const VIEWS := [
	["high", Vector3(2600.0, 650.0, 6800.0), Vector3(400.0, 0.0, 3900.0)],
	["top", Vector3(700.0, 1600.0, 4700.0), Vector3(650.0, 0.0, 3950.0)],
	["noe", Vector3(250.0, 22.0, 5300.0), Vector3(520.0, 0.0, 3900.0)],
	["low", Vector3(1000.0, 70.0, 4500.0), Vector3(560.0, 0.0, 3750.0)],
	["wild", Vector3(-2300.0, 700.0, -3500.0), Vector3(-600.0, 0.0, -6000.0)],
	["foot", Vector3(520.0, 2.0, 4300.0), Vector3(560.0, 0.0, 4200.0)],
	["noe2", Vector3(900.0, 22.0, 100.0), Vector3(200.0, 0.0, -1300.0)],
	["low2", Vector3(1500.0, 130.0, 700.0), Vector3(100.0, 0.0, -1200.0)],
	["noe3", Vector3(2200.0, 22.0, 12600.0), Vector3(1800.0, 0.0, 11000.0)],
]

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var out := "."
	var tag := "g"
	var classic := false
	var only := PackedStringArray()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.substr(6)
		elif a.begins_with("--tag="): tag = a.substr(6)
		elif a == "--classic": classic = true
		elif a.begins_with("--views="): only = a.substr(8).split(",")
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
		if not only.is_empty() and not String(v[0]) in only:
			continue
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
