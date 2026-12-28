extends SceneTree
## ROAD (GROUND PAINTERLY's main road): fixed cameras on Kitayama's main road, just the terrain
## (TerrainView, the game's own rings and materials, clear-weather light), 1920x1080, MSAA 2x.
## Windowed (a headless run has no GPU), self-quitting; keep --quit=... so Game.automated() keeps the
## window in the background.
##   godot --path . --audio-driver Dummy --resolution 1920x1080 -s tools/style/road_bench.gd -- --quit=999 --out=DIR --tag=NAME [--alt=res://x.gdshader] [--reps=N] [--views=low,cockpit]
## Writes DIR/NAME_<view>.png (and DIR/NAME_alt_<view>.png with --alt) and prints
## "ROADGPU <tag> <view> <ms>" per view: the world's GPU ms (the median of the reps' 30-frame blocks). --alt: the same views
## with that shader on the rings instead, interleaved block by block (A, B, A, B ...: the PC is shared,
## so a slow spell hits both), printed as "ROADGPU <tag>_alt <view> <ms>".

const Z0 := 8600.0
# name, (x off the road's centre, height over the road, z off Z0), (target x off, height, z off)
const VIEWS := [
	["low", Vector3(-2.0, 2.6, 0.0), Vector3(-1.0, 0.3, -80.0)],
	["cockpit", Vector3(4.0, 6.0, 0.0), Vector3(4.0, 0.0, -320.0)],
	["high", Vector3(0.0, 30.0, 40.0), Vector3(0.0, 0.0, -90.0)],
	["close", Vector3(3.0, 2.0, 0.0), Vector3(4.5, 0.0, -7.0)],
]

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var out := "."
	var tag := "r"
	var alt := ""
	var reps := 9
	var only: PackedStringArray = []
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.substr(6)
		elif a.begins_with("--tag="): tag = a.substr(6)
		elif a.begins_with("--alt="): alt = a.substr(6)
		elif a.begins_with("--reps="): reps = int(a.substr(7))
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
	view.set_ground(1)
	view.set_look(Vector3(0.4, 0.75, 0.3), Color(1, 1, 1), 0.0, Color(0.6, 0.64, 0.68))
	var shaders: Array = [view.rings[0].material_override.shader]
	if alt != "":
		shaders.append(load(alt))
	var cam := Camera3D.new()
	cam.fov = 70.0
	cam.far = 30000.0
	w.add_child(cam)
	cam.make_current()
	var vp := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	for v in VIEWS:
		if not only.is_empty() and not (v[0] in only):
			continue
		var p: Vector3 = v[1]
		var t: Vector3 = v[2]
		var pz := Z0 + p.z
		var tz := Z0 + t.z
		var px: float = T.road_x(pz) + p.x
		var tx: float = T.road_x(tz) + t.x
		var pos := Vector3(px, T.surface(px, pz) + p.y, pz)
		var at := Vector3(tx, T.surface(tx, tz) + t.y, tz)
		G.origin = Vector3(pos.x, 0.0, pos.z)
		RenderingServer.global_shader_parameter_set("origin_xz", Vector2(pos.x, pos.z))
		view.follow(pos)
		cam.position = G.to_render(pos)
		cam.look_at(G.to_render(at))
		var blocks := [[], []]
		for r in reps:
			for k in shaders.size():
				for mi in view.rings:
					(mi.material_override as ShaderMaterial).shader = shaders[k]
				for i in 8:
					await process_frame
				var gpu := 0.0
				for i in 30:
					await process_frame
					gpu += RenderingServer.viewport_get_measured_render_time_gpu(vp)
				blocks[k].append(gpu / 30.0)
				if r == 0:
					await RenderingServer.frame_post_draw
					var f: String = out.path_join("%s%s_%s.png" % [tag, "_alt" if k == 1 else "", v[0]])
					root.get_texture().get_image().save_png(f)
		for k in shaders.size():
			var b: Array = blocks[k]
			b.sort()
			print("ROADGPU %s%s %s %.3f ms (median of %d blocks, p25 %.3f, min %.3f)" % [tag, "_alt" if k == 1 else "", v[0], b[b.size() / 2], b.size(), b[b.size() / 4], b[0]])
	quit()
