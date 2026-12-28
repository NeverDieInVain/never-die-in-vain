extends SceneTree
## QUICK SETUP's pictures (scripts/quick_setup.gd), from the game as it is now: tools/setup_shots.sh runs this. SETUP_OUT: the folder;
## SETUP_SET: "cockpit_classic" / "cockpit_lore" (that cockpit alone, no HUD) or "hud" (STANDARD and LORE at every HUD SIZE).

const SIZE := Vector2i(1000, 562)
var out := OS.get_environment("SETUP_OUT")
var what := OS.get_environment("SETUP_SET")
var t := 0.0
var started := false


func _initialize() -> void:
	change_scene_to_file.call_deferred("res://menu.tscn")
	physics_frame.connect(_tick)


func _tick() -> void:
	var m = current_scene
	if m == null or not ("player" in m) or m.player == null or m.get("hud") == null or m.hud.p == null:
		return
	t += 1.0 / Engine.physics_ticks_per_second
	if t > 8.0 and not started:
		started = true
		_run(m)


func _wait(n: int) -> void:
	for i in n:
		await process_frame


func _grab(file: String) -> void:
	await RenderingServer.frame_post_draw
	var im := root.get_texture().get_image()
	print("SETUP SHOT %s from %dx%d" % [file, im.get_width(), im.get_height()])
	im.resize(SIZE.x, SIZE.y, Image.INTERPOLATE_LANCZOS)
	im.save_jpg(out.path_join(file + ".jpg"), 0.9)


func _run(m) -> void:
	var game = root.get_node("Game")
	for n in root.find_children("*", "CanvasLayer", true, false):  # (the FPS counter, the debug scene's tag)
		var src := String(n.get_script().resource_path) if n.get_script() != null else ""
		if src.ends_with("fps_counter.gd") or (n.get_parent() != null and String(n.get_parent().name) == "DebugScene"):
			n.visible = false
			n.process_mode = Node.PROCESS_MODE_DISABLED
	if what != "hud":
		await _wait(5)
		await _grab(what)
		quit()
		return
	var scale = load("res://scripts/ui_scale.gd")
	for style in ["standard", "lore"]:
		game.gfx_sel["hudstyle"] = style
		for pct in scale.SIZES:
			scale.size = pct
			scale.refresh(self)
			await _wait(40)
			await _grab("hud_%s_%d" % [style, pct])
	quit()
