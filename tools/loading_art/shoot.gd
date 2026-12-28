extends Node
## Loading screen art, step 1: real in-game pictures (the Developer 2026-12-12: "generic TSF images in various settings (from
## the game then filtered)"). Plays one of the scenes in tools/loading_art/scenes.json for real and photographs it with a
## camera of its own, in a 2560x1440 picture whatever the window: no HUD, no cockpit, no text. Step 2 is filter.py.
## Windowed (it needs the GPU), self-quitting; tools/loading_art/shoot.sh runs it:
##   godot --path . res://tools/loading_art/shoot.tscn -- --debug-scenes-file=res://tools/loading_art/scenes.json
##         --debug-scene=<id> --la-out=<dir> [--la-shots=a,b]    -> <dir>/<id>_<shot>.png
## A scene's "shots": [{"n": name, "t": s after the mission starts, "rel": "player" (its place and facing now) | "start" (the
## start's, "eye" / "at" heights over the ground there) | "world" | "hangar" (HangarBase's own frame) | "game" (the game's own camera as
## it is, nudged by "eye"), "eye": [right, up, ahead], "at": [right, up, ahead], "fov": deg, "taa": bool (default true: a still scene's
## clouds and edges settle over a few frames; false for anything flying)}]
## No machine shows guns on its back pylons (a scene's "pylons": "empty", and --pintle= after --livery=, which resets it).
## --la-gpu=<frames>: each view then held that long with vsync off and its GPU time printed (a shader's cost, on a still picture).
## "goto": another scene file instead of the mission (the carrier's); its shots are "world".

const SIZE := Vector2i(2560, 1440)

var cfg := {}
var out := ""
var vp: SubViewport
var cam: Camera3D
var t := 0.0
var left: Array = []
var busy := false
var gpu_n := 0
var wall_t0 := Time.get_ticks_msec()


func _ready() -> void:
	var id := ""
	var only: PackedStringArray = []
	var file := "res://tools/loading_art/scenes.json"  # (--la-file=: another scenes file, a map's views: tools/map_shots/)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--debug-scene="):
			id = a.get_slice("=", 1)
		elif a.begins_with("--la-scene="):
			id = a.get_slice("=", 1)
		elif a.begins_with("--la-file="):
			file = a.substr(10)
		elif a.begins_with("--la-out="):
			out = a.substr(9)
		elif a.begins_with("--la-shots="):
			only = a.get_slice("=", 1).split(",")
		elif a.begins_with("--la-gpu="):
			gpu_n = int(a.get_slice("=", 1))
	DirAccess.make_dir_recursive_absolute(out)
	for p in (JSON.parse_string(FileAccess.get_file_as_string(file)) as Dictionary)["presets"]:
		if String(p["id"]) == id:
			cfg = p
	if cfg.is_empty():
		push_error("LOADING ART: no scene " + id)
		get_tree().quit(1)
		return
	for s in cfg["shots"]:
		if only.is_empty() or String(s["n"]) in only:
			left.append(s)
	left.sort_custom(func(a, b): return float(a["t"]) < float(b["t"]))
	_leave.call_deferred()


## This node stays on the root; the game's own scene takes the stage.
func _leave() -> void:
	var tree := get_tree()
	var root := tree.root
	get_parent().remove_child(self)
	root.add_child(self)
	tree.change_scene_to_file(String(cfg.get("goto", "res://main.tscn")))


func _main() -> Node:
	return get_tree().current_scene


func _process(dt: float) -> void:
	var m := _main()
	if Time.get_ticks_msec() - wall_t0 > 400000:
		print("LOADING ART: timed out")
		get_tree().quit(1)
		return
	if m == null or m == self or busy:
		return
	if "mission_t" in m:
		t = float(m.mission_t)
	else:
		t += dt
	if left.is_empty():
		print("LOADING ART: done")
		get_tree().quit()
		return
	if t >= float((left[0] as Dictionary)["t"]):
		busy = true
		_shoot(m, left.pop_front())


func _place(m: Node, s: Dictionary, v: Array) -> Vector3:
	match String(s.get("rel", "player")):
		"player":
			return Game.to_render(m.player.pos + Basis(Vector3.UP, m.player.yaw) * Vector3(v[0], v[1], -v[2]))
		"start":
			var w := DebugScenes._rel(DebugScenes._anchors["me"], _start_yaw(), [v[0], v[2]])
			w.y = Terrain.height(w.x, w.z) + float(v[1])
			return Game.to_render(w)
		"hangar":
			return Game.to_render(_hangar(m)._w(Vector3(v[0], v[1], v[2])))
	return Vector3(v[0], v[1], v[2])


func _hangar(n: Node) -> HangarBase:
	if n is HangarBase:
		return n
	for c in n.get_children():
		var h := _hangar(c)
		if h != null:
			return h
	return null


func _start_yaw() -> float:
	var st = cfg.get("start", {})
	return float(st.get("yaw", 0.0)) if st is Dictionary else 0.0


func _shoot(m: Node, s: Dictionary) -> void:
	if vp == null:
		vp = SubViewport.new()
		vp.size = SIZE
		vp.msaa_3d = Viewport.MSAA_4X
		vp.positional_shadow_atlas_size = 4096
		add_child(vp)
		cam = Camera3D.new()
		cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		cam.near = 0.3
		cam.far = 24000.0
		vp.add_child(cam)
	var src: Camera3D = m.chase_cam if "chase_cam" in m else get_viewport().get_camera_3d()
	vp.world_3d = src.get_viewport().find_world_3d()
	cam.environment = src.environment
	cam.attributes = src.attributes
	cam.compositor = src.compositor
	cam.cull_mask = src.cull_mask
	cam.current = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	if "hud" in m and m.hud != null:
		m.hud.visible = false
	vp.use_taa = bool(s.get("taa", true))
	for i in int(s.get("settle", 24 if vp.use_taa else 10)):  # (the far detail and the shaders catch up with the new eye)
		if String(s.get("rel", "")) == "game":
			cam.global_transform = src.global_transform
			cam.fov = float(s.get("fov", src.fov))
			if s.has("eye"):
				cam.translate_object_local(Vector3(s["eye"][0], s["eye"][1], -s["eye"][2]))
			await RenderingServer.frame_post_draw
			continue
		cam.fov = float(s.get("fov", 45.0))
		cam.global_position = _place(m, s, s["eye"])
		cam.look_at(_place(m, s, s["at"]))
		if "chase_cam" in m and bool(s.get("lead", true)):  # (the grass, the LODs round the game's own camera)
			m.chase_cam.global_transform = cam.global_transform
		await RenderingServer.frame_post_draw
	if gpu_n > 0:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		Engine.max_fps = 0
		RenderingServer.viewport_set_measure_render_time(vp.get_viewport_rid(), true)
		var ms: Array[float] = []
		for i in gpu_n + 20:
			await RenderingServer.frame_post_draw
			if i >= 20:  # (the first few still come up to speed)
				ms.append(RenderingServer.viewport_get_measured_render_time_gpu(vp.get_viewport_rid()))
		ms.sort()
		print("LOADING ART GPU %s: median %.3f ms  (p10 %.3f  p90 %.3f, %d frames)" % [s["n"], ms[ms.size() / 2], ms[ms.size() / 10], ms[ms.size() * 9 / 10], ms.size()])
	var path := out.path_join("%s_%s.png" % [cfg["id"], s["n"]])
	vp.get_texture().get_image().save_png(path)
	vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	print("LOADING ART: t %.1f -> %s%s" % [t, path, (" player %s yaw %.0f" % [m.player.pos, rad_to_deg(m.player.yaw)]) if "player" in m else ""])
	busy = false
