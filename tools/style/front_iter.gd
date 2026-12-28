extends SceneTree
## THE FRONT, fast look iteration (graphics layer 1): just the terrain (TerrainView, GROUND PAINTERLY,
## the game's own rings and materials, clear-weather light) from fixed cameras over Kitayama's front
## (THE NAKAMURA LINE, z ~1,600, the enemy north), 1920x1080, MSAA 2x. Windowed (a headless run has no
## GPU), self-quitting, ~10 s. No items (GROUND DETAIL's war items: tools/style/front_shots.sh).
##   godot --path . --audio-driver Dummy --resolution 1920x1080 -s tools/style/front_iter.gd -- --out=DIR --tag=NAME [--front=off] [--views=noe,high]
## Writes DIR/NAME_<view>.png and prints FRONTGPU (the world's GPU ms per view).

const VIEWS := [
	["noe", Vector3(250.0, 20.0, 1760.0), Vector3(250.0, 0.0, 1200.0)],  # our side, NOE, over the trench into no man's land
	["nml", Vector3(-400.0, 18.0, 1300.0), Vector3(-150.0, 0.0, 800.0)],  # out in no man's land, NOE
	["foot", Vector3(150.0, 2.5, 1660.0), Vector3(120.0, 0.0, 1560.0)],  # a pilot on foot behind the trench
	["trench", Vector3(320.0, 45.0, 1720.0), Vector3(300.0, 0.0, 1610.0)],  # looking down on the trench line
	["high", Vector3(500.0, 650.0, 3700.0), Vector3(500.0, 0.0, 1300.0)],  # the band fading into the green country
]

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var out := "."
	var tag := "f"
	var front := true
	var want := []
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.substr(6)
		elif a.begins_with("--tag="): tag = a.substr(6)
		elif a == "--front=off": front = false
		elif a.begins_with("--views="): want = a.substr(8).split(",")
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
	load("res://scripts/front_band.gd").ensure({})  # (at run time: the autoloads are up by then)
	var view = load("res://scripts/terrain_view.gd").new()
	w.add_child(view)
	view.set_ground(1)
	view.set_front(front)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--fbdbg="):
			for m in view._mats_pl:
				m.set_shader_parameter("fb_dbg", int(a.substr(8)))
	view.set_look(Vector3(0.4, 0.75, 0.3), Color(1, 1, 1), 0.0, Color(0.6, 0.64, 0.68))
	var cam := Camera3D.new()
	cam.fov = 70.0
	cam.far = 30000.0
	w.add_child(cam)
	cam.make_current()
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	for v in VIEWS:
		if not want.is_empty() and not String(v[0]) in want:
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
		for i in 90:  # (the pipelines compile in the background: let them)
			await process_frame
		var gpu := 0.0
		for i in 40:
			await process_frame
			gpu += RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid())
		await RenderingServer.frame_post_draw
		var f: String = out.path_join("%s_%s.png" % [tag, v[0]])
		root.get_texture().get_image().save_png(f)
		print("FRONTGPU %s %s %.3f ms" % [tag, v[0], gpu / 40.0])
	quit()
