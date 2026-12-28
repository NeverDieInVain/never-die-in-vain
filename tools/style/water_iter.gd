extends SceneTree
## WATER look iteration (tools/style/fields_iter.gd's twin): just the terrain and the sea (TerrainView, the
## game's own rings and materials, GROUND PAINTERLY, the clear-weather light) from fixed cameras over a
## zone's sea and rivers. Windowed (a headless run has no GPU), self-quitting.
##   godot --path . --audio-driver Dummy --resolution 1920x1080 --position 1900,600 -s tools/style/water_iter.gd --
##       --out=DIR --tag=NAME [--zone=coast] [--views=a,b] [--water=0|1|2] [--res=sharp|potato] [--nosea]
##       [--movie=VIEW:SECS] (with --write-movie F.avi --fixed-fps 30: the view held, the camera drifting)
##       [--old] (the pictures drawn by the shaders from before WATER v2, see _set_shaders)
##       [--bench=off,q1,q0] (no pictures: per view, the configs interleaved over 10 rounds of 16 frames, the GPU
##       ms each (median, and the 25th percentile), WATERBENCH lines: off = the sea hidden, qN = set_water_quality(N), on = as it is)
## --water: TerrainView.set_water_quality (0 POTATO / LOW's cheap path, 1 the full look; 2: as 1). --res: the
## world view's resolution as the presets (SHARP 2/3 of the window MSAA 2x; POTATO 480x270, no MSAA).
## Writes DIR/NAME_<view>.png and prints WATERGPU (the world's GPU ms per view: 30 frames' mean).

## [name, camera (x, height over the surface, z), look-at (x, height, z)]
const VIEWS := {
	"coast": [
		["noe", Vector3(-1800.0, 18.0, -7300.0), Vector3(-1700.0, 0.0, -9500.0)],
		["glint", Vector3(-2600.0, 30.0, -9800.0), Vector3(-1100.0, 0.0, -8600.0)],
		["high", Vector3(-1200.0, 900.0, -4300.0), Vector3(-2200.0, 0.0, -8800.0)],
		["shore", Vector3(-1800.0, 5.0, -6400.0), Vector3(-1150.0, 0.0, -6720.0)],
		["beach", Vector3(-2600.0, 60.0, -6000.0), Vector3(-1700.0, 0.0, -6700.0)],
		["quay", Vector3(4700.0, 25.0, -3300.0), Vector3(5300.0, 0.0, -3950.0)],
		["river", Vector3(-8995.0, 16.0, -3100.0), Vector3(-8900.0, 0.0, -1400.0)],
		["delta", Vector3(-8000.0, 260.0, -3600.0), Vector3(-9300.0, 0.0, -5600.0)],
		["wake", Vector3(-1610.0, 38.0, -7930.0), Vector3(-1700.0, 0.0, -8260.0)],  # (an evacuation ship under way: Sea.hull)
		["wake_high", Vector3(-1400.0, 260.0, -7700.0), Vector3(-1700.0, 0.0, -8250.0)],
	],
	"kitayama": [
		["river", Vector3(-150.0, 16.0, 5500.0), Vector3(-110.0, 0.0, 4300.0)],
		["river_high", Vector3(-400.0, 260.0, 6100.0), Vector3(-110.0, 0.0, 4300.0)],
	],
}

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var out := "."
	var tag := "w"
	var zone := "coast"
	var only := PackedStringArray()
	var water := 1
	var res := "sharp"
	var nosea := false
	var movie := ""
	var movie_s := 10.0
	var bench := PackedStringArray()
	var old := false  # (--old: the pictures with the shaders from before WATER v2: tools/style/_old_*.gdshader)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.substr(6)
		elif a.begins_with("--tag="): tag = a.substr(6)
		elif a.begins_with("--zone="): zone = a.substr(7)
		elif a.begins_with("--views="): only = a.substr(8).split(",")
		elif a.begins_with("--water="): water = int(a.substr(8))
		elif a.begins_with("--res="): res = a.substr(6)
		elif a == "--nosea": nosea = true
		elif a == "--old": old = true
		elif a.begins_with("--bench="): bench = a.substr(8).split(",")
		elif a.begins_with("--movie="):
			movie = a.substr(8).get_slice(":", 0)
			movie_s = float(a.substr(8).get_slice(":", 1))
	DirAccess.make_dir_recursive_absolute(out)
	var T = root.get_node("Terrain")
	var G = root.get_node("Game")
	T.set_zone(zone)
	if res == "potato":
		root.msaa_3d = Viewport.MSAA_DISABLED
		root.scaling_3d_scale = 0.25
	elif res == "x4":  # (benches: 3840x2160 MSAA 2x, the per-pixel costs magnified ~9x over SHARP, out of the noise)
		root.msaa_3d = Viewport.MSAA_2X
		root.scaling_3d_scale = 2.0
	else:
		root.msaa_3d = Viewport.MSAA_2X
		root.scaling_3d_scale = 2.0 / 3.0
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
	G.world_root = w  # (the sea's _process: the splashes, the ships' wakes)
	view.set_ground(1)
	view.set_look(Vector3(0.4, 0.75, 0.3), Color(1, 1, 1), 0.0, Color(0.6, 0.64, 0.68))
	if view.has_method("set_water_quality"):
		view.set_water_quality(water)
	if old:
		_set_shaders(view, true)
	if nosea and view.sea != null:
		view.sea.visible = false
	var cam := Camera3D.new()
	cam.fov = 70.0
	cam.far = 30000.0
	w.add_child(cam)
	cam.make_current()
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	for v in VIEWS.get(zone, []):
		if movie != "" and String(v[0]) != movie:
			continue
		if movie == "" and not only.is_empty() and not String(v[0]) in only:
			continue
		var p: Vector3 = v[1]
		var t: Vector3 = v[2]
		if zone == "kitayama":  # (the Kitagawa: beside the road, x from road_x)
			p.x = T.road_x(p.z) + 420.0 + p.x
			t.x = T.road_x(t.z) + 420.0 + t.x
		var pos := Vector3(p.x, T.surface(p.x, p.z) + p.y, p.z)
		var at := Vector3(t.x, T.surface(t.x, t.z) + t.y, t.z)
		if movie != "":
			# The view held for movie_s seconds, the camera drifting slowly sideways (the sea's motion, not the camera's, reads).
			var side := (at - pos).cross(Vector3.UP).normalized()
			var n := int(movie_s * 30.0)
			if String(v[0]).begins_with("wake"):
				_ship_start(w)
			for i in n:
				_ship_tick(G)
				var k := float(i) / n
				var cp := pos + side * (k - 0.5) * 24.0
				_place(G, view, cam, cp, at + side * (k - 0.5) * 24.0)
				await process_frame
			quit()
			return
		_place(G, view, cam, pos, at)
		if String(v[0]).begins_with("wake"):
			_ship_start(w)
		for i in 10:
			await process_frame
			_ship_tick(G)
		if not bench.is_empty():
			var acc := {}
			for c in bench:
				acc[c] = []
			for r in 16:
				for c in bench:
					if view.sea != null:
						view.sea.visible = c != "off"
					_set_shaders(view, c == "old")
					if c.begins_with("q") and view.has_method("set_water_quality"):
						view.set_water_quality(float(c.substr(1)))
					for i in 4:
						await process_frame
					for i in 16:
						await process_frame
						(acc[c] as Array).append(RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid()))
			var line := "WATERBENCH %s %s %s" % [tag, res, v[0]]
			for c in bench:
				var a: Array = acc[c]
				a.sort()
				line += "  %s %.3f (p25 %.3f)" % [c, a[a.size() / 2], a[a.size() / 4]]
			print(line)
			continue
		var gpu := 0.0
		for i in 30:
			await process_frame
			_ship_tick(G)
			gpu += RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid())
		await RenderingServer.frame_post_draw
		var f: String = out.path_join("%s_%s.png" % [tag, v[0]])
		root.get_texture().get_image().save_png(f)
		print("WATERGPU %s %s %.3f ms" % [tag, v[0], gpu / 30.0])
	quit()


## The wake views: one of the evacuation's ships (Evac._ship_mesh) steaming north (-z) at 7 m/s, its wake from
## Sea.hull as in the game.
var _ship: Node3D
var _ship_p := Vector3(-1700.0, 0.0, -8150.0)
var _ship_t := 0


func _ship_start(w: Node3D) -> void:
	if _ship == null:
		_ship = load("res://scripts/evac.gd").new()._ship_mesh(0)
		w.add_child(_ship)
		load("res://scripts/sea.gd").hull(_ship, 6.8, 37.0)
	_ship_t = Time.get_ticks_msec()


func _ship_tick(G) -> void:
	if _ship == null:
		return
	var now := Time.get_ticks_msec()
	_ship_p.z -= 7.0 * (now - _ship_t) / 1000.0
	_ship_t = now
	_ship.position = G.to_render(_ship_p)


## --bench's "old": the sea's rings and the painted ground drawn by copies of the shaders before WATER v2
## (tools/style/_old_sea.gdshader, _old_terrain_pl.gdshader: `git show <rev>:shaders/... > ...`, not committed).
var _shaders := {}
func _set_shaders(view, old: bool) -> void:
	if _shaders.is_empty():
		_shaders["sea_new"] = load("res://shaders/sea.gdshader")
		_shaders["pl_new"] = load("res://shaders/terrain_pl.gdshader")
		if ResourceLoader.exists("res://tools/style/_old_sea.gdshader"):
			_shaders["sea_old"] = load("res://tools/style/_old_sea.gdshader")
			_shaders["pl_old"] = load("res://tools/style/_old_terrain_pl.gdshader")
	if not _shaders.has("sea_old"):
		return
	if view.sea != null:
		for mi in view.sea.rings:
			(mi.material_override as ShaderMaterial).shader = _shaders["sea_old" if old else "sea_new"]
	for m in view._mats_pl:
		m.shader = _shaders["pl_old" if old else "pl_new"]


func _place(G, view, cam: Camera3D, pos: Vector3, at: Vector3) -> void:
	G.origin = Vector3(pos.x, 0.0, pos.z)
	RenderingServer.global_shader_parameter_set("origin_xz", Vector2(pos.x, pos.z))
	view.follow(pos)
	cam.position = G.to_render(pos)
	cam.look_at(G.to_render(at))
